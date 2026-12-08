import type { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import type { RequestHandlerExtra } from '@modelcontextprotocol/sdk/shared/protocol.js';
import type {
  CallToolResult,
  ServerNotification,
  ServerRequest,
  ToolAnnotations,
} from '@modelcontextprotocol/sdk/types.js';
import { Api, errorResult, ToolError } from 'src/api.js';
import type { Config, Toolset } from 'src/config.js';
import { jsonResult } from 'src/format.js';
import type { ImportManager } from 'src/import/manager.js';
import { z } from 'zod';

export type Extra = RequestHandlerExtra<ServerRequest, ServerNotification>;

export interface ToolContext {
  server: McpServer;
  config: Config;
  api?: Api;
  imports: ImportManager;
  /** 注册过的工具名（whoami 用来告诉 agent 当前能调用什么） */
  registered: Map<string, Toolset | 'core'>;
}

export const requireApi = (ctx: ToolContext): Api => {
  if (!ctx.api) {
    throw new ToolError(ctx.config.configError ?? 'iMemory connection is not configured');
  }
  return ctx.api;
};

type Shape = z.ZodRawShape;
type HandlerResult = CallToolResult | Record<string, unknown>;

export interface ToolSpec<S extends Shape> {
  title: string;
  description: string;
  input: S;
  annotations: ToolAnnotations;
  /** 返回值若是普通对象，会用 jsonResult 序列化；listKey 指定可以被截断的数组字段 */
  listKey?: string;
  /** listKey 是服务端分页的一页：超限时不能截断（否则会漏掉条目），改为让 agent 用更小的 limit 重取 */
  paginated?: boolean;
}

const isCallToolResult = (value: HandlerResult): value is CallToolResult =>
  Array.isArray((value as CallToolResult).content);

export const defineTool = <S extends Shape>(
  ctx: ToolContext,
  toolset: Toolset | 'core',
  name: string,
  spec: ToolSpec<S>,
  handler: (args: z.infer<z.ZodObject<S>>, api: Api, extra: Extra) => Promise<HandlerResult>,
) => {
  ctx.registered.set(name, toolset);
  // 工具名固定为 imemory 自己的英文名；所有异常都转成 isError 结果，不让异常冒到协议层
  ctx.server.registerTool(
    name,
    {
      title: spec.title,
      description: spec.description,
      inputSchema: spec.input,
      annotations: { title: spec.title, openWorldHint: false, ...spec.annotations },
    },
    (async (args: z.infer<z.ZodObject<S>>, extra: Extra) => {
      try {
        const result = await handler(args, requireApi(ctx), extra);
        return isCallToolResult(result) ? result : jsonResult(result, spec.listKey, { paginated: spec.paginated });
      } catch (error) {
        return errorResult(name, error);
      }
    }) as never,
  );
};

// 常用的参数类型
export const uuid = () => z.uuid();
export const idList = (max: number, what = 'asset') =>
  z.array(z.uuid()).min(1).max(max).describe(`${what} IDs (at most ${max} per call)`);

export const READ: ToolAnnotations = { readOnlyHint: true, destructiveHint: false, idempotentHint: true };
export const WRITE_IDEMPOTENT: ToolAnnotations = { readOnlyHint: false, destructiveHint: false, idempotentHint: true };
export const WRITE: ToolAnnotations = { readOnlyHint: false, destructiveHint: false, idempotentHint: false };
export const DESTRUCTIVE: ToolAnnotations = { readOnlyHint: false, destructiveHint: true, idempotentHint: true };

/** 统计批量接口逐项结果，区分成功 / 已存在 / 无权限等 */
// 每个失败原因只列出有限个 ID 样本（附总数），批量操作上千张时结果也不会撑爆上下文
const MAX_ID_SAMPLES = 20;

export interface BulkFailure {
  count: number;
  ids: string[];
}

export const summarizeBulk = (results: Array<{ id: string; success: boolean; error?: string }>) => {
  let succeeded = 0;
  const failed: Record<string, BulkFailure> = {};
  for (const item of results) {
    if (item.success) {
      succeeded++;
      continue;
    }
    const entry = (failed[item.error ?? 'unknown'] ??= { count: 0, ids: [] });
    entry.count++;
    if (entry.ids.length < MAX_ID_SAMPLES) {
      entry.ids.push(item.id);
    }
  }
  return { succeeded, failed };
};
