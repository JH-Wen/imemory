import { AssetMediaStatus } from '@immich/sdk';
import { createHash, randomUUID } from 'node:crypto';
import { createReadStream, type Stats } from 'node:fs';
import { stat } from 'node:fs/promises';
import path from 'node:path';
import type { Api } from 'src/api.js';

// 不设总时长上限（几十 GB 的视频在慢网络上要传几个小时），只在「卡住」时放弃：
// 连续这么久没有送出任何数据、或文件送完后服务端这么久没有回应，就判为可重试的失败
const STALL_TIMEOUT_MS = 5 * 60 * 1000;
const CHUNK_SIZE = 1024 * 1024;
const UUID_PATTERN = /^[\da-f]{8}-[\da-f]{4}-[\da-f]{4}-[\da-f]{4}-[\da-f]{12}$/i;

export const sha1File = (file: string, signal?: AbortSignal) =>
  new Promise<string>((resolve, reject) => {
    const hash = createHash('sha1');
    const stream = createReadStream(file, { signal });
    stream.on('error', reject);
    stream.on('data', (chunk) => hash.update(chunk));
    stream.on('end', () => resolve(hash.digest('hex')));
  });

/** 上传失败的分类：fatal 表示继续上传其他文件也没有意义（鉴权、配额），整个任务应停下 */
export class UploadError extends Error {
  constructor(
    message: string,
    readonly kind: 'retryable' | 'file' | 'fatal',
  ) {
    super(message);
  }
}

const classify = (status: number, message: string): UploadError['kind'] => {
  if (status === 401 || status === 403 || /quota/i.test(message)) {
    return 'fatal';
  }
  return status === 429 || status >= 500 ? 'retryable' : 'file';
};

export interface UploadInput {
  file: string;
  stats: Stats;
  sidecar?: string;
  signal: AbortSignal;
}

interface Part {
  name: string;
  value: string | { file: string; size: number; mtimeMs: number };
}

const encoder = new TextEncoder();

// 文件名放进 Content-Disposition 的引号里，按 WHATWG FormData 的做法转义引号与换行
const quoteName = (name: string) => name.replaceAll('"', '%22').replaceAll('\r', '%0D').replaceAll('\n', '%0A');

/**
自己拼 multipart 请求体，从磁盘按块边读边发，Content-Length 预先算好。
不用 FormData + fs.openAsBlob：Node 22 的 openAsBlob 在超过 4 GiB 的文件上会把大小按 2^32 取模，
长视频会只上传开头一截，而服务端不校验完整性，截断的视频会被当成正常文件入库。
*/
const multipartBody = (parts: Part[], onProgress: () => void) => {
  const boundary = `----imemory-mcp-${randomUUID()}`;
  const heads = parts.map(({ name, value }, index) => {
    const disposition =
      typeof value === 'string'
        ? `form-data; name="${name}"`
        : `form-data; name="${name}"; filename="${quoteName(path.basename(value.file))}"\r\nContent-Type: application/octet-stream`;
    return encoder.encode(`${index === 0 ? '' : '\r\n'}--${boundary}\r\nContent-Disposition: ${disposition}\r\n\r\n`);
  });
  const values = parts.map(({ value }) => (typeof value === 'string' ? encoder.encode(value) : value));
  const tail = encoder.encode(`\r\n--${boundary}--\r\n`);
  const length = values.reduce<number>(
    (sum, value, index) =>
      sum + heads[index].byteLength + (value instanceof Uint8Array ? value.byteLength : value.size),
    tail.byteLength,
  );

  async function* chunks(signal: AbortSignal) {
    for (const [index, value] of values.entries()) {
      yield heads[index];
      if (value instanceof Uint8Array) {
        yield value;
        continue;
      }
      const name = path.basename(value.file);
      let sent = 0;
      if (value.size > 0) {
        try {
          const stream = createReadStream(value.file, { end: value.size - 1, highWaterMark: CHUNK_SIZE, signal });
          for await (const chunk of stream as AsyncIterable<Buffer>) {
            sent += chunk.byteLength;
            yield new Uint8Array(chunk.buffer, chunk.byteOffset, chunk.byteLength);
          }
        } catch (error) {
          if (signal.aborted) {
            throw error;
          }
          // 本地读盘失败（文件被删、没有权限）是这个文件的问题，重试也不会好
          const code = (error as { code?: string }).code ?? (error as Error).message;
          throw new UploadError(`cannot read ${name} (${code})`, 'file');
        }
      }
      // 读完后、发出下一个分隔符之前再核对一次：文件在上传途中被截短、追加（比如还在复制中）或改写，
      // 发出去的就不是完整内容。此时中断请求，服务端收不到结束分隔符，不会入库
      let after: Stats | undefined;
      try {
        after = await stat(value.file);
      } catch {
        // 读完后文件不见了，同样按「被改动」处理
      }
      if (sent !== value.size || after?.size !== value.size || after.mtimeMs !== value.mtimeMs) {
        throw new UploadError(`${name} changed while it was being uploaded`, 'file');
      }
    }
    yield tail;
  }

  const stream = (signal: AbortSignal) => {
    const iterator = chunks(signal);
    return new ReadableStream<Uint8Array>({
      async pull(controller) {
        const { value, done } = await iterator.next();
        onProgress();
        if (done) {
          controller.close();
        } else {
          controller.enqueue(value);
        }
      },
      async cancel() {
        await iterator.return(undefined);
      },
    });
  };

  return { contentType: `multipart/form-data; boundary=${boundary}`, length, stream };
};

/**
multipart 上传一个文件。两个文件部件都带真实文件名（服务端按扩展名判断媒体类型），
拍摄时间以文件 mtime 作为回退值，真正的拍摄时间由服务端从 EXIF 提取。
文件大小没有上限：请求体是流式读出的，超时只看是否卡住（见 STALL_TIMEOUT_MS）。
*/
export const uploadFile = async (api: Api, { file, stats, sidecar, signal }: UploadInput) => {
  const mtime = stats.mtime.toISOString();
  const parts: Part[] = [
    { name: 'fileCreatedAt', value: mtime },
    { name: 'fileModifiedAt', value: mtime },
    { name: 'assetData', value: { file, size: stats.size, mtimeMs: stats.mtimeMs } },
  ];
  if (sidecar) {
    const { size, mtimeMs } = await stat(sidecar);
    parts.push({ name: 'sidecarData', value: { file: sidecar, size, mtimeMs } });
  }

  // undici 在 fetch 已返回或抛错后（服务端提前回 401、连接断开）仍可能继续拉取请求体。
  // 收到响应头就意味着请求体已经没用了（成功时服务端早已读完，失败时不该再传），
  // 所以此时、以及上传结束时都用 bodyDone 停掉读盘；之后迟到的读盘进度也不再刷新卡住计时器，
  // 响应体是否卡住单独计时
  const bodyDone = new AbortController();
  const stalled = new AbortController();
  let timer: NodeJS.Timeout | undefined;
  const kick = () => {
    clearTimeout(timer);
    timer = setTimeout(() => stalled.abort(), STALL_TIMEOUT_MS);
  };
  const requestSignal = AbortSignal.any([signal, stalled.signal]);
  const multipart = multipartBody(parts, () => {
    if (!bodyDone.signal.aborted) {
      kick();
    }
  });

  // 先拿到状态码，再读响应体。响应体读到一半断流时，按状态码分类：
  // 成功状态（上传可能已入库）→ 可重试，服务端会按内容查重回 duplicate，不会重复入库；
  // 失败状态保持原本的类别（401/403 仍要停下整个任务，415 仍是这个文件的问题），不能都变成「网络错误」
  let response: Response;
  let text: string;
  try {
    try {
      kick();
      response = await api.fetch(`${api.apiBase}/assets`, {
        method: 'POST',
        headers: {
          'x-api-key': api.apiKey,
          accept: 'application/json',
          'content-type': multipart.contentType,
          'content-length': String(multipart.length),
        },
        body: multipart.stream(AbortSignal.any([requestSignal, bodyDone.signal])),
        duplex: 'half',
        signal: requestSignal,
      } as RequestInit);
    } catch (error) {
      if (signal.aborted) {
        throw error;
      }
      if (stalled.signal.aborted) {
        throw new UploadError(`upload stalled (no progress for ${STALL_TIMEOUT_MS / 60_000} minutes)`, 'retryable');
      }
      // 请求体里抛出的 UploadError（文件被改动、读不到）：undici 放在 cause 里，其他 fetch 实现可能原样抛出
      const cause = error instanceof UploadError ? error : (error as { cause?: unknown }).cause;
      if (cause instanceof UploadError) {
        throw cause;
      }
      const code = (cause as { code?: string } | undefined)?.code;
      throw new UploadError(`network error${code ? ` (${code})` : ''}`, 'retryable');
    }

    bodyDone.abort();
    const isSuccess = response.status === 200 || response.status === 201;
    try {
      kick();
      text = await response.text();
    } catch (error) {
      if (signal.aborted) {
        throw error;
      }
      if (isSuccess) {
        throw new UploadError('connection dropped before the upload receipt arrived', 'retryable');
      }
      throw new UploadError(`HTTP ${response.status} (response body lost)`, classify(response.status, ''));
    }
  } finally {
    bodyDone.abort();
    clearTimeout(timer);
  }

  if (response.status !== 200 && response.status !== 201) {
    let message = text.slice(0, 300);
    try {
      const parsed = JSON.parse(text) as { message?: string | string[] };
      message = Array.isArray(parsed.message) ? parsed.message.join('; ') : (parsed.message ?? message);
    } catch {
      // 非 JSON 响应，保留原文片段
    }
    throw new UploadError(`HTTP ${response.status}: ${message}`, classify(response.status, message));
  }

  // 没有有效回执（UUID 形式的 id + 已知状态）就不能算成功：记为可重试，重跑时靠查重对账
  let body: { id?: unknown; status?: unknown } | undefined;
  try {
    body = JSON.parse(text) as typeof body;
  } catch {
    body = undefined;
  }
  const isKnownStatus = body?.status === AssetMediaStatus.Created || body?.status === AssetMediaStatus.Duplicate;
  if (typeof body?.id !== 'string' || !UUID_PATTERN.test(body.id) || !isKnownStatus) {
    throw new UploadError(
      `server accepted the upload but returned no valid receipt: ${text.slice(0, 200)}`,
      'retryable',
    );
  }
  return { id: body.id, status: body.status as AssetMediaStatus };
};
