import { realpathSync } from 'node:fs';
import path from 'node:path';

// 工具按组注册。links（公开共享链接）默认不启用：链接一旦创建，带访问凭证的 URL
// 就进入了 agent 会话，撤销也收不回已经泄露的内容，所以要在 TOOLSETS 里显式打开。
export const TOOLSETS = ['search', 'view', 'organize', 'albums', 'share', 'links', 'trash', 'import'] as const;
export type Toolset = (typeof TOOLSETS)[number];

const DEFAULT_TOOLSETS: Toolset[] = ['search', 'view', 'organize', 'albums', 'share', 'trash', 'import'];
const READONLY_TOOLSETS = new Set<Toolset>(['search', 'view']);

export interface Config {
  /** 例如 http://nas:2283/api；配置错误时为 undefined，工具调用时再报 configError */
  apiBase?: string;
  /** 网页地址，用来生成照片链接，例如 http://nas:2283 */
  webBase?: string;
  apiKey?: string;
  configError?: string;
  readonly: boolean;
  toolsets: Set<Toolset>;
  /** 已解析成真实路径的导入根目录 */
  importRoots: string[];
  warnings: string[];
}

type Env = Record<string, string | undefined>;

const isTruthy = (value?: string) => !!value && ['1', 'true', 'yes', 'on'].includes(value.trim().toLowerCase());

export const normalizeUrl = (input: string): { apiBase: string; webBase: string } => {
  const url = new URL(input.trim());
  if (url.protocol !== 'http:' && url.protocol !== 'https:') {
    throw new Error(`IMMICH_URL must use http or https, got ${url.protocol}`);
  }
  url.search = '';
  url.hash = '';
  // 去掉末尾的 / 与 /api，保留反向代理的路径前缀（如 https://host/immich）
  let pathname = url.pathname.replace(/\/+$/, '');
  if (pathname.endsWith('/api')) {
    pathname = pathname.slice(0, -4);
  }
  const webBase = `${url.origin}${pathname}`;
  return { webBase, apiBase: `${webBase}/api` };
};

const parseToolsets = (value: string | undefined, warnings: string[]): Set<Toolset> => {
  if (!value?.trim()) {
    return new Set(DEFAULT_TOOLSETS);
  }
  const result = new Set<Toolset>();
  for (const raw of value.split(',')) {
    const name = raw.trim().toLowerCase();
    if (!name) {
      continue;
    }
    if (name === 'all') {
      for (const toolset of TOOLSETS) {
        result.add(toolset);
      }
    } else if ((TOOLSETS as readonly string[]).includes(name)) {
      result.add(name as Toolset);
    } else {
      warnings.push(`Unknown toolset "${name}" in IMEMORY_MCP_TOOLSETS (known: ${TOOLSETS.join(', ')})`);
    }
  }
  return result;
};

const parseImportRoots = (value: string | undefined, warnings: string[]): string[] => {
  if (!value?.trim()) {
    return [];
  }
  const roots: string[] = [];
  // Windows 上用 ;（与 PATH 相同），其他系统用 :；换行也可以
  for (const raw of value.split(new RegExp(String.raw`[${path.delimiter === ';' ? ';' : ':'}\n]`))) {
    const root = raw.trim();
    if (!root) {
      continue;
    }
    if (!path.isAbsolute(root)) {
      warnings.push(`Ignoring import root "${root}": must be an absolute path`);
      continue;
    }
    try {
      roots.push(realpathSync.native(root));
    } catch {
      warnings.push(`Ignoring import root "${root}": not accessible`);
    }
  }
  return roots;
};

export const loadConfig = (env: Env = process.env): Config => {
  const warnings: string[] = [];
  const isReadonly = isTruthy(env.IMEMORY_MCP_READONLY);
  let toolsets = parseToolsets(env.IMEMORY_MCP_TOOLSETS, warnings);
  if (isReadonly) {
    toolsets = toolsets.intersection(READONLY_TOOLSETS);
  }

  const importRoots = parseImportRoots(env.IMEMORY_MCP_IMPORT_ROOTS, warnings);
  if (toolsets.has('import') && importRoots.length === 0) {
    toolsets.delete('import');
    if (!isReadonly && env.IMEMORY_MCP_TOOLSETS?.includes('import')) {
      warnings.push('Import tools are disabled because IMEMORY_MCP_IMPORT_ROOTS is not set');
    }
  }

  const config: Config = { readonly: isReadonly, toolsets, importRoots, warnings };

  const rawUrl = env.IMMICH_URL?.trim();
  const apiKey = env.IMMICH_API_KEY?.trim();
  if (!rawUrl || !apiKey) {
    config.configError = 'IMMICH_URL and IMMICH_API_KEY must be set in the MCP server environment';
    return config;
  }

  try {
    Object.assign(config, normalizeUrl(rawUrl), { apiKey });
  } catch (error) {
    config.configError = `Invalid IMMICH_URL: ${error instanceof Error ? error.message : String(error)}`;
  }

  return config;
};

/** 真实路径是否位于某个导入根目录之内（大小写按平台处理，防止同前缀目录如 D:\Photos2 越界） */
const normalizeCase = (value: string) => (process.platform === 'win32' ? value.toLowerCase() : value);

export const isInsideRoots = (realPath: string, roots: string[]) => {
  const target = normalizeCase(realPath);
  return roots.some((root) => {
    const base = normalizeCase(root);
    if (target === base) {
      return true;
    }
    const withSeparator = base.endsWith(path.sep) ? base : base + path.sep;
    return target.startsWith(withSeparator);
  });
};
