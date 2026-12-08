// 文件系统的权限 / I/O 错误在 Windows 上很难真实制造，这里用 mock 的 node:fs/promises 注入。
import { mkdirSync, mkdtempSync, realpathSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { createApi } from 'src/api.js';
import { describeJob, type ImportJob, ImportManager } from 'src/import/manager.js';
import { findSidecar, scanFiles, type ScanStats } from 'src/import/scan.js';
import { FakeImmich, testConfig } from 'src/test-utils.js';

const failures = vi.hoisted(() => ({
  lstat: new Set<string>(),
  opendir: new Set<string>(),
  open: new Set<string>(),
  notFile: new Set<string>(),
  opened: [] as string[],
  onStat: undefined as undefined | ((target: string) => void),
}));

vi.mock('node:fs/promises', async (importOriginal) => {
  const actual = await importOriginal<typeof import('node:fs/promises')>();
  const fail = (target: string) =>
    Object.assign(new Error(`EACCES: permission denied, '${target}'`), { code: 'EACCES' });
  return {
    ...actual,
    lstat: (target: string, ...rest: never[]) =>
      failures.lstat.has(target) ? Promise.reject(fail(target)) : actual.lstat(target, ...rest),
    opendir: (target: string, ...rest: never[]) =>
      failures.opendir.has(target) ? Promise.reject(fail(target)) : actual.opendir(target, ...rest),
    open: (target: string, ...rest: never[]) => {
      failures.opened.push(target);
      return failures.open.has(target) ? Promise.reject(fail(target)) : actual.open(target, ...rest);
    },
    stat: async (target: string, ...rest: never[]) => {
      failures.onStat?.(target);
      const info = await actual.stat(target, ...rest);
      // 模拟 Linux 上的命名管道（FIFO）等非普通文件：Windows 上建不出 FIFO
      return failures.notFile.has(target) ? Object.assign(info, { isFile: () => false }) : info;
    },
  };
});

const makeRoot = () => realpathSync.native(mkdtempSync(path.join(tmpdir(), 'imemory-scan-')));
const emptyStats = (): ScanStats => ({ ignored: 0, outsideRoots: 0, unreadable: 0, unreadablePaths: [] });

describe('findSidecar', () => {
  it('reports a sidecar it cannot check (EACCES) instead of treating it as missing (a re-run could not add it later)', async () => {
    const root = makeRoot();
    const photo = path.join(root, 'a.jpg');
    writeFileSync(photo, 'x');
    failures.lstat.add(`${photo}.xmp`);
    expect(await findSidecar(photo, [root])).toEqual({
      error: expect.stringMatching(/a\.jpg\.xmp cannot be checked \(EACCES\)/),
    });
  });

  it('reports a sidecar whose path resolves but whose content cannot be opened (ACL denies read)', async () => {
    const root = makeRoot();
    const photo = path.join(root, 'c.jpg');
    writeFileSync(photo, 'x');
    writeFileSync(`${photo}.xmp`, '<xmp/>');
    failures.open.add(`${photo}.xmp`);
    expect(await findSidecar(photo, [root])).toEqual({ error: expect.stringMatching(/cannot be read \(EACCES\)/) });
  });

  it('reports a sidecar that is a folder rather than a file', async () => {
    const root = makeRoot();
    const photo = path.join(root, 'd.jpg');
    writeFileSync(photo, 'x');
    mkdirSync(`${photo}.xmp`);
    expect(await findSidecar(photo, [root])).toEqual({ error: expect.stringMatching(/not a regular file/) });
  });

  it('never opens a sidecar that is not a regular file (a FIFO without a writer would block open forever)', async () => {
    const root = makeRoot();
    const photo = path.join(root, 'e.jpg');
    writeFileSync(photo, 'x');
    writeFileSync(`${photo}.xmp`, '<xmp/>');
    failures.notFile.add(`${photo}.xmp`);
    expect(await findSidecar(photo, [root])).toEqual({ error: expect.stringMatching(/not a regular file/) });
    expect(failures.opened).not.toContain(`${photo}.xmp`);
  });

  it('treats a sidecar that does not exist as no sidecar', async () => {
    const root = makeRoot();
    const photo = path.join(root, 'b.jpg');
    writeFileSync(photo, 'x');
    expect(await findSidecar(photo, [root])).toEqual({});
  });
});

describe('scanFiles', () => {
  it('records unreadable folders with their path and reason', async () => {
    const root = makeRoot();
    const locked = path.join(root, 'locked');
    mkdirSync(locked);
    writeFileSync(path.join(root, 'ok.jpg'), 'x');
    failures.opendir.add(locked);
    const stats = emptyStats();
    const files = await Array.fromAsync(
      scanFiles([root], { roots: [root], recursive: true, includeHidden: false, extensions: new Set(['.jpg']) }, stats),
    );
    expect(files).toEqual([path.join(root, 'ok.jpg')]);
    expect(stats.unreadablePaths).toEqual([{ path: locked, reason: 'EACCES' }]);
  });
});

describe('dry run cancellation', () => {
  it('stops checking (and counting) the rest of the batch as soon as it is cancelled', async () => {
    const root = makeRoot();
    for (let index = 0; index < 5; index++) {
      writeFileSync(path.join(root, `p${index}.jpg`), `photo-${index}`);
    }
    const fake = new FakeImmich()
      .on('GET', /^\/server\/media-types$/, () => ({ image: ['.jpg'], video: [], sidecar: ['.xmp'] }))
      .on('POST', /^\/assets\/bulk-upload-check$/, ({ body }) => ({
        results: (body as { assets: Array<{ id: string }> }).assets.map(({ id }) => ({ id, action: 'accept' })),
      }));
    const api = createApi(testConfig(), fake.fetch)!;
    const manager = new ImportManager([root]);
    // 第一次 stat 是 hash 前，第二次是预演里的本地检查：在第一个文件的本地检查时取消
    const seen = new Map<string, number>();
    let jobId = '';
    failures.onStat = (target) => {
      const count = (seen.get(target) ?? 0) + 1;
      seen.set(target, count);
      if (count === 2 && jobId) {
        manager.cancel(jobId);
      }
    };
    try {
      const { job } = await manager.start(api, { paths: [root], recursive: true, includeHidden: false, dryRun: true });
      jobId = job.id;
      await job.done;
      expect(job.phase).toBe('cancelled');
      // 取消发生在第一张的本地检查中：这一张不能再计入，其余四张也不能再做本地检查
      expect(job.counts.wouldUpload).toBe(0);
      expect(
        seen
          .values()
          .filter((count) => count >= 2)
          .toArray(),
      ).toHaveLength(1);
    } finally {
      failures.onStat = undefined;
    }
  });
});

describe('describeJob', () => {
  it('does not report a run as plainly done when some folders could not be read', () => {
    const job = {
      id: 'job',
      key: 'k',
      request: { paths: [], recursive: true, includeHidden: false, dryRun: false },
      phase: 'done',
      startedAt: '',
      finishedAt: '',
      counts: {
        found: 0,
        bytesFound: 0,
        uploaded: 0,
        alreadyInLibrary: 0,
        inTrash: 0,
        wouldUpload: 0,
        failed: 0,
        addedToAlbum: 0,
        alreadyInAlbum: 0,
        albumFailed: 0,
      },
      scan: { ignored: 0, outsideRoots: 0, unreadable: 1, unreadablePaths: [{ path: 'D:/x', reason: 'EACCES' }] },
      failures: [],
      trashedMatches: [],
      albumFailures: [],
      abort: new AbortController(),
      done: Promise.resolve(),
    } as ImportJob;
    const described = describeJob(job);
    expect(described.status).toBe('done_with_errors');
    expect(described.counts.unreadablePaths).toEqual([{ path: 'D:/x', reason: 'EACCES' }]);
    expect(described.notes.join(' ')).toMatch(/again/);
  });
});
