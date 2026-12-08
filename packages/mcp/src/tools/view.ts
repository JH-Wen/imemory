import type { CallToolResult } from '@modelcontextprotocol/sdk/types.js';
import { type Api, describeError, ToolError } from 'src/api.js';
import { defineTool, READ, type ToolContext } from 'src/tools/context.js';
import { z } from 'zod';

// 单张图片的字节上限：缩略图约几十 KB、预览图通常 < 1 MB；超过就拒绝，免得撑爆 agent 上下文
const MAX_IMAGE_BYTES = { thumbnail: 1024 * 1024, preview: 3 * 1024 * 1024 };
// 一次调用里所有图片 base64 后的总字节预算，留足余量低于 MCP 客户端单条消息的默认上限
const MAX_TOTAL_ENCODED_BYTES = 6 * 1024 * 1024;
const IMAGE_TYPES = new Set(['image/jpeg', 'image/webp', 'image/png']);

/** 读响应体时就限制字节数，而不是全部读进内存后再检查 */
export const readLimited = async (response: Response, maxBytes: number): Promise<Uint8Array> => {
  const declared = Number(response.headers.get('content-length'));
  if (Number.isFinite(declared) && declared > maxBytes) {
    throw new ToolError(`Image is too large (${declared} bytes, limit ${maxBytes})`);
  }
  if (!response.body) {
    return new Uint8Array();
  }
  const chunks: Uint8Array[] = [];
  let total = 0;
  const reader = response.body.getReader();
  for (;;) {
    const { done, value } = await reader.read();
    if (done) {
      break;
    }
    total += value.byteLength;
    if (total > maxBytes) {
      await reader.cancel();
      throw new ToolError(`Image is too large (over ${maxBytes} bytes)`);
    }
    chunks.push(value);
  }
  const bytes = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return bytes;
};

const fetchImage = async (api: Api, id: string, size: 'thumbnail' | 'preview') => {
  const url = `${api.apiBase}/assets/${encodeURIComponent(id)}/thumbnail?size=${size}&edited=true`;
  const response = await api.fetch(url, { headers: { 'x-api-key': api.apiKey, accept: 'image/*' } });
  if (!response.ok) {
    let text = '';
    try {
      text = await response.text();
    } catch {
      // 读不到响应体就只报状态码
    }
    let message = text.slice(0, 300);
    try {
      message = (JSON.parse(text) as { message?: string }).message ?? message;
    } catch {
      // 不是 JSON，直接用文本
    }
    if (response.status === 404) {
      throw new ToolError(`No ${size} yet for ${id} (it may still be processing); retry later`, true);
    }
    throw new ToolError(`Server responded ${response.status}: ${message}`, response.status >= 500);
  }
  const mimeType = (response.headers.get('content-type') ?? '').split(';', 1)[0].trim();
  if (!IMAGE_TYPES.has(mimeType)) {
    await response.body?.cancel();
    throw new ToolError(`Unexpected content type "${mimeType}" for ${id}`);
  }
  const bytes = await readLimited(response, MAX_IMAGE_BYTES[size]);
  return { mimeType, data: Buffer.from(bytes).toString('base64') };
};

export const registerViewTools = (ctx: ToolContext) => {
  defineTool(
    ctx,
    'view',
    'view_assets',
    {
      title: 'View photos',
      description:
        'Look at photos: returns small images you can see, so you can judge content or quality before acting. ' +
        'Default is a ~250px thumbnail; use size=preview (~1440px) only when detail matters. Videos show their poster frame. ' +
        'The images are sent to the model, so only view what the task needs.',
      input: {
        ids: z.array(z.uuid()).min(1).max(8).describe('Asset IDs to view (at most 8)'),
        size: z.enum(['thumbnail', 'preview']).default('thumbnail'),
      },
      annotations: READ,
    },
    async ({ ids, size }, api): Promise<CallToolResult> => {
      const content: CallToolResult['content'] = [];
      let failures = 0;
      let encodedBytes = 0;
      const notSent: string[] = [];
      for (const id of ids) {
        // 整条 stdio 消息有上限（MCP 客户端默认约 10 MiB）；到预算就停，剩下的让 agent 另行请求，而不是让连接断掉
        if (encodedBytes >= MAX_TOTAL_ENCODED_BYTES) {
          notSent.push(id);
          continue;
        }
        try {
          const image = await fetchImage(api, id, size);
          if (encodedBytes + image.data.length > MAX_TOTAL_ENCODED_BYTES && content.length > 0) {
            notSent.push(id);
            continue;
          }
          encodedBytes += image.data.length;
          content.push({ type: 'text', text: `${id} (${api.assetUrl(id)})` }, { type: 'image', ...image });
        } catch (error) {
          failures++;
          content.push({ type: 'text', text: `${id}: ${describeError(error).message}` });
        }
      }
      if (notSent.length > 0) {
        content.push({
          type: 'text',
          text: `Not sent to stay within the message size limit: ${notSent.join(', ')}. Request them in another call (or use size=thumbnail).`,
        });
      }
      return { content, isError: failures === ids.length ? true : undefined };
    },
  );
};
