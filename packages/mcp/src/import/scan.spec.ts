// 文件系统的权限 / I/O 错误在 Windows 上很难真实制造，这里用 mock 的 node:fs/promises 注入。
import { mkdirSync, mkdtempSync, realpathSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { describeJob, type ImportJob } from 'src/import/manager.js';
import { findSidecar, scanFiles, type ScanStats } from 'src/import/scan.js';

const failures = vi.hoisted(() => ({ lstat: new Set<string>(), opendir: new Set<string>() }));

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
