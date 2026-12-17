// 测试用的假 iMemory 服务端与 MCP 客户端。只在 *.spec.ts 里使用，不会被打进产物。
import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { InMemoryTransport } from '@modelcontextprotocol/sdk/inMemory.js';
import type { CallToolResult } from '@modelcontextprotocol/sdk/types.js';
import { type Config, loadConfig } from 'src/config.js';
import { createServer } from 'src/server.js';

export interface FakeRequest {
  method: string;
  path: string;
  query: URLSearchParams;
  body: unknown;
  form?: FormData;
}

type Reply = unknown | { status?: number; body?: unknown; headers?: Record<string, string>; raw?: BodyInit };
type Handler = (request: FakeRequest) => Reply | Promise<Reply>;

const isReply = (value: unknown): value is { status?: number; body?: unknown; raw?: BodyInit } =>
  !!value && typeof value === 'object' && ('status' in value || 'raw' in value);

export class FakeImmich {
  static readonly NEXT = Symbol('next route');
  readonly calls: FakeRequest[] = [];
  private routes: Array<{ method: string; pattern: RegExp; handler: Handler }> = [];

  on(method: string, pattern: RegExp, handler: Handler) {
    // 后注册的优先，方便在单个用例里覆盖默认行为
    this.routes.unshift({ method, pattern, handler });
    return this;
  }

  callsTo(method: string, pattern: RegExp) {
    return this.calls.filter((call) => call.method === method && pattern.test(call.path));
  }

  fetch: typeof fetch = async (input, init) => {
    const url = new URL(typeof input === 'string' ? input : input instanceof URL ? input.href : input.url);
    const method = (init?.method ?? 'GET').toUpperCase();
    const path = url.pathname.replace(/^\/api/, '');
    let body: unknown;
    let form: FormData | undefined;
    const contentType = new Headers(init?.headers).get('content-type') ?? '';
    if (init?.body instanceof FormData) {
      form = init.body;
    } else if (init?.body instanceof ReadableStream && contentType.startsWith('multipart/form-data')) {
      // 上传是自己拼的流式 multipart：按真实服务端的方式解析，顺带校验 Content-Length 与实际长度一致
      const bytes = new Uint8Array(await new Response(init.body).arrayBuffer());
      const declared = new Headers(init.headers).get('content-length');
      if (declared !== null && Number(declared) !== bytes.byteLength) {
        throw new TypeError(`content-length ${declared} does not match the ${bytes.byteLength}-byte body`);
      }
      form = await new Response(bytes, { headers: { 'content-type': contentType } }).formData();
    } else if (typeof init?.body === 'string') {
      body = JSON.parse(init.body);
    }
    const request: FakeRequest = { method, path, query: url.searchParams, body, form };
    this.calls.push(request);

    // 匹配的路由按注册的反序依次尝试；返回 FakeImmich.NEXT 表示交给下一个（用来只在前几次注入故障）
    let reply: unknown = FakeImmich.NEXT;
    for (const route of this.routes) {
      if (route.method !== method || !route.pattern.test(path)) {
        continue;
      }
      reply = await route.handler(request);
      if (reply !== FakeImmich.NEXT) {
        break;
      }
    }
    if (reply === FakeImmich.NEXT) {
      return Response.json({ message: `No fake route for ${method} ${path}`, statusCode: 404 }, { status: 404 });
    }
    if (isReply(reply)) {
      if (reply.raw !== undefined) {
        return new Response(reply.raw, {
          status: reply.status ?? 200,
          headers: (reply as { headers?: HeadersInit }).headers,
        });
      }
      return Response.json(reply.body ?? {}, { status: reply.status ?? 200 });
    }
    return reply === undefined ? new Response(undefined, { status: 204 }) : Response.json(reply);
  };
}

export const testConfig = (env: Record<string, string | undefined> = {}): Config =>
  loadConfig({ IMMICH_URL: 'http://nas.test:2283', IMMICH_API_KEY: 'test-key', ...env });

export const connect = async (config: Config, fake: FakeImmich) => {
  const { server, ctx } = createServer(config, fake.fetch);
  const [clientTransport, serverTransport] = InMemoryTransport.createLinkedPair();
  const client = new Client({ name: 'test', version: '1.0.0' });
  await Promise.all([server.connect(serverTransport), client.connect(clientTransport)]);

  const call = async (name: string, args: Record<string, unknown> = {}) => {
    const result = (await client.callTool({ name, arguments: args })) as CallToolResult;
    const text = result.content.find((item) => item.type === 'text');
    let json: any;
    if (text?.type === 'text') {
      try {
        json = JSON.parse(text.text);
      } catch {
        json = undefined;
      }
    }
    return { result, json, isError: !!result.isError };
  };

  return { client, ctx, call, close: () => client.close() };
};

export const asset = (id: string, overrides: Record<string, unknown> = {}) => ({
  id,
  originalFileName: `${id}.jpg`,
  type: 'IMAGE',
  localDateTime: '2025-08-12T19:30:00.000Z',
  fileCreatedAt: '2025-08-12T10:30:00.000Z',
  isFavorite: false,
  isTrashed: false,
  visibility: 'timeline',
  exifInfo: { city: 'Kyoto', country: 'Japan', latitude: 35, longitude: 135, make: 'Sony', model: 'A7' },
  ...overrides,
});

export const UUID = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
