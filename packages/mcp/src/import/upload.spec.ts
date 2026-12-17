import { randomBytes } from 'node:crypto';
import { appendFileSync, mkdtempSync, type ReadStream, rmSync, statSync, truncateSync, writeFileSync } from 'node:fs';
import { createServer, type IncomingMessage, type Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { type Api, createApi } from 'src/api.js';
import { UploadError, uploadFile } from 'src/import/upload.js';
import { FakeImmich, testConfig, UUID } from 'src/test-utils.js';

// 记下上传打开的每个读盘流，用来直接断言「请求结束后不再读盘」
const readStreams = vi.hoisted(() => [] as ReadStream[]);
vi.mock('node:fs', async (importOriginal) => {
  const actual = await importOriginal<typeof import('node:fs')>();
  return {
    ...actual,
    createReadStream: (...args: Parameters<typeof actual.createReadStream>) => {
      const stream = actual.createReadStream(...args);
      readStreams.push(stream);
      return stream;
    },
  };
});

// 用真实的 HTTP 服务端（而不是假 fetch）验证：请求体真的经由 undici 流式发出，长度与内容逐字节一致
interface Received {
  headers: IncomingMessage['headers'];
  bytes: number;
  form: FormData;
}

let server: Server;
let api: Api;
let received: Received[];
let dir: string;
// early401：不读请求体就回 401（鉴权失败时服务端提前响应）；drop：直接断开连接（网络中断）；
// slow401：先发出 401 的响应头，但照常收请求体，直到请求体收完或被客户端放弃才结束响应（异常的代理）
let mode: 'normal' | 'early401' | 'drop' | 'slow401';

beforeAll(async () => {
  server = createServer(async (request, response) => {
    if (mode === 'early401') {
      response.writeHead(401, { 'content-type': 'application/json' });
      response.end(JSON.stringify({ message: 'Invalid API key' }));
      return;
    }
    if (mode === 'drop') {
      request.socket.destroy();
      return;
    }
    if (mode === 'slow401') {
      response.writeHead(401, { 'content-type': 'application/json' });
      response.flushHeaders();
      request.resume();
      const finish = () => response.end(JSON.stringify({ message: 'Invalid API key' }));
      request.on('end', finish);
      request.on('close', finish);
      return;
    }
    const chunks: Buffer[] = [];
    try {
      for await (const chunk of request) {
        chunks.push(chunk as Buffer);
      }
    } catch {
      // 客户端中途放弃（文件被截短的用例），没有响应可回
      return;
    }
    const body = Buffer.concat(chunks);
    const form = await new Response(body, { headers: { 'content-type': request.headers['content-type']! } }).formData();
    received.push({ headers: request.headers, bytes: body.byteLength, form });
    response.writeHead(201, { 'content-type': 'application/json' });
    response.end(JSON.stringify({ id: UUID(1), status: 'created' }));
  });
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address() as AddressInfo;
  api = createApi(testConfig({ IMMICH_URL: `http://127.0.0.1:${port}` }))!;
  dir = mkdtempSync(path.join(tmpdir(), 'imemory-upload-'));
});

afterAll(async () => {
  server.closeAllConnections();
  await new Promise<void>((resolve) => server.close(() => resolve()));
  rmSync(dir, { recursive: true, force: true });
});

beforeEach(() => {
  received = [];
  readStreams.length = 0;
  mode = 'normal';
});

const failure = async (promise: Promise<unknown>) => {
  try {
    await promise;
  } catch (error) {
    return error;
  }
  throw new Error('expected the upload to fail');
};

const write = (name: string, content: Buffer | string) => {
  const file = path.join(dir, name);
  writeFileSync(file, content);
  return file;
};

describe('uploadFile', () => {
  it('streams a multi-chunk file byte for byte with an exact Content-Length', async () => {
    const content = randomBytes(3 * 1024 * 1024 + 123);
    const file = write('長い video #1.mov', content);
    const sidecar = write('長い video #1.mov.xmp', '<xmp/>');

    const result = await uploadFile(api, {
      file,
      stats: statSync(file),
      sidecar,
      signal: new AbortController().signal,
    });

    expect(result).toEqual({ id: UUID(1), status: 'created' });
    const [{ headers, bytes, form }] = received;
    expect(Number(headers['content-length'])).toBe(bytes);
    expect(headers['transfer-encoding']).toBeUndefined();
    expect(headers['x-api-key']).toBe('test-key');
    const asset = form.get('assetData') as File;
    expect(asset.name).toBe('長い video #1.mov');
    expect(Buffer.from(await asset.arrayBuffer()).equals(content)).toBe(true);
    expect(await (form.get('sidecarData') as File).text()).toBe('<xmp/>');
    expect(form.get('fileCreatedAt')).toBe(statSync(file).mtime.toISOString());
  });

  it('uploads an empty file', async () => {
    const file = write('empty.jpg', '');
    await uploadFile(api, { file, stats: statSync(file), signal: new AbortController().signal });
    expect((received[0].form.get('assetData') as File).size).toBe(0);
  });

  it('fails the file (without retry) when it shrinks after it was checked', async () => {
    const file = write('shrinks.mov', randomBytes(2 * 1024 * 1024));
    const stats = statSync(file);
    truncateSync(file, 1024);

    const error = await failure(uploadFile(api, { file, stats, signal: new AbortController().signal }));
    expect(error).toBeInstanceOf(UploadError);
    expect(error).toMatchObject({
      kind: 'file',
      message: expect.stringMatching(/changed while it was being uploaded/),
    });
  });

  // undici 把请求体里抛出的错误放在 cause 里，别的 fetch 实现（例如测试用的 FakeImmich）会原样抛出：两种都要保留 file 分类
  it('keeps the file classification when the fetch implementation rethrows the body error directly', async () => {
    const file = write('shrinks-fake.mov', randomBytes(1024));
    const stats = statSync(file);
    truncateSync(file, 10);

    const fakeApi = createApi(testConfig(), new FakeImmich().fetch)!;
    const error = await failure(uploadFile(fakeApi, { file, stats, signal: new AbortController().signal }));
    expect(error).toMatchObject({
      kind: 'file',
      message: expect.stringMatching(/changed while it was being uploaded/),
    });
  });

  // 只按检查时的长度读，追加的部分会被悄悄丢掉：截断的视频不能被当成完整文件入库
  it('aborts the request when the file grows after it was checked (still being copied)', async () => {
    const file = write('grows.mov', randomBytes(2 * 1024 * 1024));
    const stats = statSync(file);
    appendFileSync(file, randomBytes(1024));

    const error = await failure(uploadFile(api, { file, stats, signal: new AbortController().signal }));
    expect(error).toMatchObject({
      kind: 'file',
      message: expect.stringMatching(/changed while it was being uploaded/),
    });
    expect(received).toHaveLength(0);
  });

  // 本地读盘失败重试也不会好，不能被当成网络错误反复重传
  it('treats a file that disappeared before upload as a file error, not a network error', async () => {
    const file = write('gone.mov', randomBytes(1024));
    const stats = statSync(file);
    rmSync(file);

    const error = await failure(uploadFile(api, { file, stats, signal: new AbortController().signal }));
    expect(error).toMatchObject({ kind: 'file', message: expect.stringMatching(/cannot read gone\.mov \(ENOENT\)/) });
  });

  // 服务端提前回 401 或连接断开后，undici 仍会继续拉取请求体：上传一结束就要停止读盘，
  // 迟到的读盘进度也不能再建一个 5 分钟的卡住计时器（几十 GB 的视频会在后台被整个读一遍）。
  // 两件事分开断言，免得其中一个保护掩盖另一个的回归
  it.each([
    { mode: 'early401' as const, kind: 'fatal' },
    { mode: 'drop' as const, kind: 'retryable' },
    // 响应头已经说明失败、响应体却迟迟不结束：此时就要停止上传，不能把整个文件传完
    { mode: 'slow401' as const, kind: 'fatal' },
  ])('stops reading and leaves no stall timer when the request ends early ($mode)', async ({ mode: next, kind }) => {
    const size = 64 * 1024 * 1024;
    const file = write(`early-${next}.mov`, randomBytes(size));
    mode = next;
    // 每读出一块都会重设卡住计时器，所以上传结束后不应再出现 5 分钟的 setTimeout
    const setTimer = vi.spyOn(globalThis, 'setTimeout');
    try {
      const error = await failure(
        uploadFile(api, { file, stats: statSync(file), signal: new AbortController().signal }),
      );
      expect(error).toMatchObject({ kind });
      const settledAt = setTimer.mock.calls.length;
      await new Promise((resolve) => setTimeout(resolve, 300));
      expect(setTimer.mock.calls.slice(settledAt).filter(([, ms]) => ms === 5 * 60 * 1000)).toHaveLength(0);
    } finally {
      setTimer.mockRestore();
    }
    const [stream] = readStreams;
    expect(stream.destroyed).toBe(true);
    expect(stream.bytesRead).toBeLessThan(size);
  });
});
