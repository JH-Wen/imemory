import { constants, type Stats } from 'node:fs';
import { lstat, open, opendir, realpath, stat } from 'node:fs/promises';
import path from 'node:path';
import { isInsideRoots } from 'src/config.js';

// 系统目录：即使 includeHidden 也不进去
const SYSTEM_DIRS = new Set(['$recycle.bin', 'system volume information', '@eadir', '#recycle', '.trash']);

export interface ScanOptions {
  roots: string[];
  recursive: boolean;
  includeHidden: boolean;
  /** 小写、带点的扩展名，如 .jpg */
  extensions: Set<string>;
  signal?: AbortSignal;
}

export interface ScanStats {
  /** 不是支持的照片 / 视频格式而跳过的文件（不含 .xmp 附属文件） */
  ignored: number;
  /** 解析后位于导入根目录之外而跳过的条目（符号链接 / junction 指向外面） */
  outsideRoots: number;
  /** 没有读取权限等原因无法访问的目录 / 文件 */
  unreadable: number;
  /** unreadable 的路径与原因样本（有上限），让 agent 知道该去修哪里 */
  unreadablePaths: Array<{ path: string; reason: string }>;
}

const MAX_UNREADABLE_SAMPLES = 20;

const errorCode = (error: unknown) => (error as { code?: string } | undefined)?.code ?? String(error);

export const recordUnreadable = (stats: ScanStats, target: string, error: unknown) => {
  stats.unreadable++;
  if (stats.unreadablePaths.length < MAX_UNREADABLE_SAMPLES) {
    stats.unreadablePaths.push({ path: target, reason: errorCode(error) });
  }
};

const realpathNative = (value: string) => realpath(value);

export const statOrUndefined = async (file: string): Promise<Stats | undefined> => {
  try {
    return await stat(file);
  } catch {
    return;
  }
};

const isHiddenName = (name: string) => name.startsWith('.');

export const extensionOf = (file: string) => path.extname(file).toLowerCase();

/**
校验用户给的路径：必须是绝对路径、真实存在、解析后（跟随 junction / 符号链接）位于导入根目录内。
返回解析后的真实路径。
*/
export const resolveInputPath = async (input: string, roots: string[]) => {
  if (!path.isAbsolute(input)) {
    throw new Error(`Not an absolute path: ${input}`);
  }
  let resolved: string;
  try {
    resolved = await realpathNative(input);
  } catch {
    throw new Error(`Path does not exist or is not readable: ${input}`);
  }
  if (!isInsideRoots(resolved, roots)) {
    throw new Error(`Path is outside the allowed import roots: ${input}`);
  }
  return resolved;
};

/**
流式遍历：逐个产出位于导入根目录内、扩展名受支持的文件真实路径。
不跟随指向目录的符号链接 / junction（避免环路和越界）；指向文件的链接解析后仍须在根目录内。
*/
export async function* scanFiles(inputs: string[], options: ScanOptions, stats: ScanStats): AsyncGenerator<string> {
  // 只有多个输入路径时才可能重叠，单个目录不必为每个文件保留一份路径（几万张照片时省内存）
  const seen = inputs.length > 1 ? new Set<string>() : undefined;

  const isAccepted = (file: string) => {
    const ext = extensionOf(file);
    if (options.extensions.has(ext)) {
      return true;
    }
    if (ext !== '.xmp') {
      stats.ignored++;
    }
    return false;
  };

  async function* walk(dir: string): AsyncGenerator<string> {
    let handle;
    try {
      handle = await opendir(dir);
    } catch (error) {
      recordUnreadable(stats, dir, error);
      return;
    }
    for await (const entry of handle) {
      if (options.signal?.aborted) {
        return;
      }
      if (!options.includeHidden && isHiddenName(entry.name)) {
        continue;
      }
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        if (options.recursive && !SYSTEM_DIRS.has(entry.name.toLowerCase())) {
          yield* walk(full);
        }
      } else if (entry.isSymbolicLink()) {
        let target: string;
        try {
          target = await realpathNative(full);
        } catch (error) {
          recordUnreadable(stats, full, error);
          continue;
        }
        if (!isInsideRoots(target, options.roots)) {
          stats.outsideRoots++;
          continue;
        }
        const info = await statOrUndefined(target);
        if (info?.isFile() && isAccepted(target)) {
          yield target;
        }
      } else if (entry.isFile() && isAccepted(full)) {
        yield full;
      }
    }
  }

  for (const input of inputs) {
    let info: Stats;
    try {
      info = await stat(input);
    } catch (error) {
      recordUnreadable(stats, input, error);
      continue;
    }
    const files = info.isDirectory()
      ? walk(input)
      : (async function* () {
          if (isAccepted(input)) {
            yield input;
          }
        })();
    for await (const file of files) {
      // 同一文件可能经由多个输入路径到达，只处理一次（路径都是 realpath 后的规范形式，逐字比较即可）
      if (seen?.has(file)) {
        continue;
      }
      seen?.add(file);
      yield file;
    }
  }
}

export type SidecarResult = { path?: string; error?: string };

/**
与服务端的优先级一致：photo.jpg.xmp 优先，其次 photo.xmp；附属文件也必须在根目录内。
「没有 sidecar」和「有目录项但读不到 / 指向根目录外」要分开：后者若当成没有，主文件照传之后
就会被查重跳过，修好 sidecar 再重跑也补不回元数据，所以返回 error 让调用方把这张照片记为失败、留到重跑。
*/
export const findSidecar = async (file: string, roots: string[]): Promise<SidecarResult> => {
  const parsed = path.parse(file);
  for (const candidate of [`${file}.xmp`, path.join(parsed.dir, `${parsed.name}.xmp`)]) {
    // 只有「确实不存在」才试下一个候选；权限、I/O 错误说明目录项可能在，必须报出来
    try {
      await lstat(candidate);
    } catch (error) {
      const code = errorCode(error);
      if (code === 'ENOENT' || code === 'ENOTDIR') {
        continue;
      }
      return { error: `sidecar ${path.basename(candidate)} cannot be checked (${code})` };
    }
    let resolved: string;
    try {
      resolved = await realpathNative(candidate);
    } catch {
      return { error: `sidecar ${path.basename(candidate)} exists but cannot be read` };
    }
    if (!isInsideRoots(resolved, roots)) {
      return { error: `sidecar ${path.basename(candidate)} points outside the import roots` };
    }
    // 路径能解析不代表能读（ACL 可以只拒绝读内容）：真打开一次，预演和正式上传才会得出同样的结论。
    // 打开前先确认是普通文件：Linux 上没有写端的命名管道（FIFO）会让 open 永远等下去，导入就卡死、取消也没用；
    // POSIX 上再加 O_NONBLOCK 兜底（检查与打开之间被换成 FIFO 也不会阻塞），打开后用句柄再核对一次类型。
    try {
      const before = await stat(resolved);
      if (!before.isFile()) {
        return { error: `sidecar ${path.basename(candidate)} is not a regular file` };
      }
      const handle = await open(
        resolved,
        process.platform === 'win32' ? constants.O_RDONLY : constants.O_RDONLY | constants.O_NONBLOCK,
      );
      let info;
      try {
        info = await handle.stat();
      } finally {
        await handle.close();
      }
      if (!info.isFile()) {
        return { error: `sidecar ${path.basename(candidate)} is not a regular file` };
      }
    } catch (error) {
      return { error: `sidecar ${path.basename(candidate)} cannot be read (${errorCode(error)})` };
    }
    return { path: resolved };
  }
  return {};
};
