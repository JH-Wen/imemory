import { AssetMediaStatus } from '@immich/sdk';
import { createHash } from 'node:crypto';
import { createReadStream, openAsBlob, type Stats } from 'node:fs';
import path from 'node:path';
import type { Api } from 'src/api.js';

// 单个文件上传的超时：大视频走局域网也可能要几分钟
const UPLOAD_TIMEOUT_MS = 30 * 60 * 1000;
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

/**
multipart 上传一个文件。两个文件部件都带真实文件名（服务端按扩展名判断媒体类型），
拍摄时间以文件 mtime 作为回退值，真正的拍摄时间由服务端从 EXIF 提取。
*/
export const uploadFile = async (api: Api, { file, stats, sidecar, signal }: UploadInput) => {
  const form = new FormData();
  const mtime = stats.mtime.toISOString();
  form.append('fileCreatedAt', mtime);
  form.append('fileModifiedAt', mtime);
  form.append('assetData', await openAsBlob(file), path.basename(file));
  if (sidecar) {
    form.append('sidecarData', await openAsBlob(sidecar), path.basename(sidecar));
  }

  // 先拿到状态码，再读响应体。响应体读到一半断流时，按状态码分类：
  // 成功状态（上传可能已入库）→ 可重试，服务端会按内容查重回 duplicate，不会重复入库；
  // 失败状态保持原本的类别（401/403 仍要停下整个任务，415 仍是这个文件的问题），不能都变成「网络错误」
  let response: Response;
  try {
    response = await api.fetch(`${api.apiBase}/assets`, {
      method: 'POST',
      headers: { 'x-api-key': api.apiKey, accept: 'application/json' },
      body: form,
      signal: AbortSignal.any([signal, AbortSignal.timeout(UPLOAD_TIMEOUT_MS)]),
    });
  } catch (error) {
    if (signal.aborted) {
      throw error;
    }
    const cause = (error as { cause?: { code?: string } }).cause?.code;
    throw new UploadError(`network error${cause ? ` (${cause})` : ''}`, 'retryable');
  }

  const isSuccess = response.status === 200 || response.status === 201;
  let text: string;
  try {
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

  if (!isSuccess) {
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
