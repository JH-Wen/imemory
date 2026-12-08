import { isHttpError, isMalformedResponseError, jsonOnly, searchSmart } from '@immich/sdk';
import type { CallToolResult } from '@modelcontextprotocol/sdk/types.js';
import type { Config } from 'src/config.js';

export type RequestOpts = NonNullable<Parameters<typeof searchSmart>[1]>;

const DEFAULT_TIMEOUT_MS = 60_000;

/** 给 agent 看的、已经整理好措辞的错误；不会再被包装成「意外错误」 */
export class ToolError extends Error {
  constructor(
    message: string,
    readonly isRetryable = false,
  ) {
    super(message);
  }
}

export interface Api {
  apiBase: string;
  webBase: string;
  apiKey: string;
  /** 每次 SDK 调用都显式传这份 opts，不碰 @immich/sdk 的全局 defaults */
  opts: RequestOpts;
  /** 同一份 opts，但请求随 signal 一起取消（后台导入任务用，cancel_import 能中止进行中的请求） */
  withSignal: (signal: AbortSignal) => RequestOpts;
  /** 原始 fetch（上传 multipart 时用），同样固定目标、不跟随重定向 */
  fetch: typeof fetch;
  assetUrl: (id: string) => string;
  albumUrl: (id: string) => string;
}

export const createApi = (config: Config, baseFetch: typeof fetch = fetch): Api | undefined => {
  if (!config.apiBase || !config.webBase || !config.apiKey) {
    return undefined;
  }
  const { apiBase, webBase, apiKey } = config;

  // 不跟随重定向：避免 x-api-key 被带去别的源；没有指定 signal 的请求加默认超时
  const guardedFetch: typeof fetch = (input, init) =>
    baseFetch(input, {
      ...init,
      redirect: 'error',
      signal: init?.signal ?? AbortSignal.timeout(DEFAULT_TIMEOUT_MS),
    });

  const opts: RequestOpts = { baseUrl: apiBase, headers: { 'x-api-key': apiKey }, fetch: jsonOnly(guardedFetch) };

  return {
    apiBase,
    webBase,
    apiKey,
    opts,
    withSignal: (signal) => ({ ...opts, signal: AbortSignal.any([signal, AbortSignal.timeout(DEFAULT_TIMEOUT_MS)]) }),
    fetch: guardedFetch,
    assetUrl: (id) => `${webBase}/photos/${id}`,
    albumUrl: (id) => `${webBase}/albums/${id}`,
  };
};

const messageFromData = (data: unknown): string | undefined => {
  if (!data) {
    return undefined;
  }
  if (typeof data === 'string') {
    return data.slice(0, 500);
  }
  if (typeof data === 'object' && 'message' in data) {
    const { message } = data as { message: unknown };
    if (Array.isArray(message)) {
      return message.join('; ');
    }
    if (typeof message === 'string') {
      return message;
    }
  }
  return undefined;
};

export const describeError = (error: unknown): { message: string; retryable: boolean; status?: number } => {
  if (error instanceof ToolError) {
    return { message: error.message, retryable: error.isRetryable };
  }

  if (isHttpError(error)) {
    const status = error.status;
    const detail = messageFromData(error.data) ?? 'no details';
    let message = `Server responded ${status}: ${detail}`;
    if (status === 401) {
      message += '. The API key is invalid or was revoked; create a new one in iMemory (Account settings → API keys).';
    } else if (status === 403 && /missing required permission/i.test(detail)) {
      message += '. Add this permission to the API key in iMemory (Account settings → API keys), then retry.';
    }
    return { message, retryable: status === 429 || status >= 500, status };
  }

  if (isMalformedResponseError(error)) {
    return {
      message: `${error.message}. Check that IMMICH_URL points at iMemory and that no proxy or login page answers instead.`,
      retryable: false,
    };
  }

  if (error instanceof Error) {
    if (error.name === 'TimeoutError' || error.name === 'AbortError') {
      return { message: 'The request to iMemory timed out', retryable: true };
    }
    const cause = (error as { cause?: { code?: string; message?: string } }).cause;
    if (error instanceof TypeError && /fetch failed/i.test(error.message)) {
      const reason = cause?.code ?? cause?.message ?? 'network error';
      return { message: `Cannot reach iMemory (${reason}). Check IMMICH_URL and the network.`, retryable: true };
    }
    return { message: error.message, retryable: false };
  }

  return { message: String(error), retryable: false };
};

export const errorResult = (action: string, error: unknown): CallToolResult => {
  const { message, retryable, status } = describeError(error);
  const payload = { error: { action, message, retryable, ...(status && { status }) } };
  return { isError: true, content: [{ type: 'text', text: JSON.stringify(payload, undefined, 2) }] };
};
