import {
  addAssetsToAlbum,
  AssetMediaStatus,
  AssetRejectReason,
  AssetUploadAction,
  checkBulkUpload,
  createAlbum,
  getAlbumInfo,
  getAllAlbums,
  getSupportedMediaTypes,
  type AlbumResponseDto,
} from '@immich/sdk';
import { randomUUID } from 'node:crypto';
import { stat } from 'node:fs/promises';
import { describeError, ToolError, type Api } from 'src/api.js';
import { findSidecar, resolveInputPath, scanFiles, statOrUndefined, type ScanStats } from 'src/import/scan.js';
import { sha1File, UploadError, uploadFile } from 'src/import/upload.js';

// 每批先 hash、查重，再上传；批与批之间串行，扫描自然被背压，内存只保留一批的数据
const BATCH_SIZE = 500;
const HASH_CONCURRENCY = 4;
const UPLOAD_CONCURRENCY = 2;
const ALBUM_CHUNK = 1000;
const MAX_FAILURE_SAMPLES = 20;
const MAX_FINISHED_JOBS = 20;
const FINISHED_JOB_TTL_MS = 24 * 60 * 60 * 1000;
const RETRY_DELAYS_MS = [1000, 4000];

export interface ImportRequest {
  paths: string[];
  recursive: boolean;
  includeHidden: boolean;
  albumId?: string;
  albumName?: string;
  dryRun: boolean;
}

type Phase = 'scanning' | 'done' | 'failed' | 'cancelled';

interface AlbumTarget {
  id?: string;
  name: string;
  /** 按名字没找到，需要在有照片可加时再创建 */
  pendingCreate: boolean;
  created: boolean;
}

export interface ImportCounts {
  /** 扫描到的受支持文件 */
  found: number;
  bytesFound: number;
  /** 新上传成功 */
  uploaded: number;
  /** 库里已有同内容（含外部库），未重复上传 */
  alreadyInLibrary: number;
  /** 库里已有、但在回收站里：不恢复、不加入相册 */
  inTrash: number;
  /** dryRun 时：会被上传的文件数 */
  wouldUpload: number;
  failed: number;
  addedToAlbum: number;
  alreadyInAlbum: number;
  albumFailed: number;
}

export interface ImportJob {
  id: string;
  key: string;
  request: ImportRequest;
  phase: Phase;
  startedAt: string;
  finishedAt?: string;
  counts: ImportCounts;
  scan: ScanStats;
  album?: AlbumTarget;
  failures: Array<{ file: string; reason: string }>;
  /** 与回收站里的照片内容相同的本地文件（有上限的样本），给 agent 用 restore_assets 恢复 */
  trashedMatches: Array<{ file: string; assetId: string }>;
  /** 没能加入相册的资产（有上限的样本） */
  albumFailures: Array<{ assetId: string; reason: string }>;
  error?: string;
  abort: AbortController;
  done: Promise<void>;
}

const emptyCounts = (): ImportCounts => ({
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
});

const sleep = (ms: number, signal: AbortSignal) =>
  new Promise<void>((resolve) => {
    const timer = setTimeout(resolve, ms);
    signal.addEventListener('abort', () => {
      clearTimeout(timer);
      resolve();
    });
  });

/** 有限并发地对 items 执行 worker，保持顺序无关 */
const runPool = async <T>(items: T[], concurrency: number, worker: (item: T) => Promise<void>) => {
  let index = 0;
  const lanes = Array.from({ length: Math.min(concurrency, items.length) }, async () => {
    while (index < items.length) {
      const item = items[index++];
      await worker(item);
    }
  });
  await Promise.all(lanes);
};

export class ImportManager {
  private jobs = new Map<string, ImportJob>();
  // start 的预检是异步的；串行化，保证「检查有没有正在跑的任务」与「登记新任务」之间不会插进另一个 start
  private startChain: Promise<void> = Promise.resolve();

  constructor(private readonly roots: string[]) {}

  get(id?: string): ImportJob | undefined {
    return id ? this.jobs.get(id) : (this.active() ?? this.jobs.values().toArray().at(-1));
  }

  active(): ImportJob | undefined {
    return this.jobs.values().find((job) => job.phase === 'scanning');
  }

  cancel(id: string) {
    const job = this.jobs.get(id);
    if (!job) {
      throw new ToolError(`No import job ${id}`);
    }
    if (job.phase === 'scanning') {
      job.abort.abort();
    }
    return job;
  }

  /** 校验参数、解析相册，然后在后台启动任务；同样的请求正在运行时直接返回那个任务 */
  async start(api: Api, request: ImportRequest): Promise<{ job: ImportJob; reused: boolean }> {
    const previous = this.startChain;
    let release!: () => void;
    this.startChain = new Promise<void>((resolve) => (release = resolve));
    try {
      await previous;
      return await this.startExclusive(api, request);
    } finally {
      release();
    }
  }

  private async startExclusive(api: Api, request: ImportRequest): Promise<{ job: ImportJob; reused: boolean }> {
    this.prune();

    if (request.albumId && request.albumName) {
      throw new ToolError('Pass either albumId or albumName, not both');
    }

    const resolved: string[] = [];
    const problems: string[] = [];
    for (const input of request.paths) {
      try {
        resolved.push(await resolveInputPath(input, this.roots));
      } catch (error) {
        problems.push(error instanceof Error ? error.message : String(error));
      }
    }
    if (problems.length > 0) {
      throw new ToolError(`${problems.join('\n')}\nAllowed import roots: ${this.roots.join(', ')}`);
    }

    const key = JSON.stringify({
      paths: resolved.toSorted(),
      recursive: request.recursive,
      includeHidden: request.includeHidden,
      albumId: request.albumId,
      albumName: request.albumName,
      dryRun: request.dryRun,
    });

    const running = this.active();
    if (running) {
      if (running.key === key) {
        return { job: running, reused: true };
      }
      throw new ToolError(
        `Another import (${running.id}) is still running. Check it with import_status or stop it with cancel_import first.`,
      );
    }

    const album = await this.resolveAlbum(api, request);
    const { image, video } = await getSupportedMediaTypes(api.opts);
    const extensions = new Set([...image, ...video].map((ext) => ext.toLowerCase()));

    const job: ImportJob = {
      id: randomUUID(),
      key,
      request,
      phase: 'scanning',
      startedAt: new Date().toISOString(),
      counts: emptyCounts(),
      scan: { ignored: 0, outsideRoots: 0, unreadable: 0, unreadablePaths: [] },
      album,
      failures: [],
      trashedMatches: [],
      albumFailures: [],
      abort: new AbortController(),
      done: Promise.resolve(),
    };
    this.jobs.set(job.id, job);
    job.done = this.run(api, job, resolved, extensions);
    return { job, reused: false };
  }

  private prune() {
    const now = Date.now();
    const finished = this.jobs
      .values()
      .filter((job) => job.phase !== 'scanning')
      .toArray();
    for (const job of finished) {
      if (job.finishedAt && now - Date.parse(job.finishedAt) > FINISHED_JOB_TTL_MS) {
        this.jobs.delete(job.id);
      }
    }
    const remaining = this.jobs
      .values()
      .filter((job) => job.phase !== 'scanning')
      .toArray();
    for (const job of remaining.slice(0, Math.max(0, remaining.length - MAX_FINISHED_JOBS))) {
      this.jobs.delete(job.id);
    }
  }

  /**
  albumId 优先；albumName 只匹配「自己拥有、未共享」的同名相册，避免把本地照片意外放进共享相册。
  找不到时标记为待创建（有照片可加时才建，dryRun 不建）。
  */
  private async resolveAlbum(api: Api, request: ImportRequest): Promise<AlbumTarget | undefined> {
    if (request.albumId) {
      const album = await getAlbumInfo({ id: request.albumId }, api.opts);
      return { id: album.id, name: album.albumName, pendingCreate: false, created: false };
    }
    if (!request.albumName) {
      return undefined;
    }
    const name = request.albumName.trim();
    const owned = await getAllAlbums({ isOwned: true }, api.opts);
    const matches = owned.filter((album) => album.albumName === name);
    if (matches.length > 1) {
      throw new ToolError(
        `Several of your albums are named "${name}": ${matches.map((album) => album.id).join(', ')}. Pass albumId to choose one.`,
      );
    }
    const [match] = matches;
    if (match?.shared) {
      throw new ToolError(
        `Your album "${name}" (${match.id}) is shared with other people. Pass albumId explicitly to confirm adding imported photos to it.`,
      );
    }
    return match
      ? { id: match.id, name, pendingCreate: false, created: false }
      : { name, pendingCreate: true, created: false };
  }

  private async run(api: Api, job: ImportJob, paths: string[], extensions: Set<string>) {
    const { signal } = job.abort;
    try {
      let batch: string[] = [];
      for await (const file of scanFiles(
        paths,
        {
          roots: this.roots,
          recursive: job.request.recursive,
          includeHidden: job.request.includeHidden,
          extensions,
          signal,
        },
        job.scan,
      )) {
        batch.push(file);
        if (batch.length >= BATCH_SIZE) {
          await this.processBatch(api, job, batch);
          batch = [];
        }
        if (signal.aborted) {
          break;
        }
      }
      if (batch.length > 0 && !signal.aborted) {
        await this.processBatch(api, job, batch);
      }
      job.phase = signal.aborted ? 'cancelled' : 'done';
    } catch (error) {
      if (signal.aborted) {
        job.phase = 'cancelled';
      } else {
        job.phase = 'failed';
        job.error = error instanceof UploadError ? error.message : describeError(error).message;
      }
    } finally {
      job.finishedAt = new Date().toISOString();
    }
  }

  private recordFailure(job: ImportJob, file: string, reason: string) {
    job.counts.failed++;
    if (job.failures.length < MAX_FAILURE_SAMPLES) {
      job.failures.push({ file, reason });
    }
  }

  private async processBatch(api: Api, job: ImportJob, files: string[]) {
    const { signal } = job.abort;

    // 1. stat + hash（有限并发）。记录 hash 时的 size / mtime，上传前比对，变了就判失败让用户重跑
    const hashed: Array<{ file: string; checksum: string; size: number; mtimeMs: number }> = [];
    await runPool(files, HASH_CONCURRENCY, async (file) => {
      if (signal.aborted) {
        return;
      }
      try {
        const info = await stat(file);
        const checksum = await sha1File(file, signal);
        hashed.push({ file, checksum, size: info.size, mtimeMs: info.mtimeMs });
        job.counts.found++;
        job.counts.bytesFound += info.size;
      } catch (error) {
        if (!signal.aborted) {
          this.recordFailure(job, file, `cannot read: ${error instanceof Error ? error.message : String(error)}`);
        }
      }
    });
    if (signal.aborted || hashed.length === 0) {
      return;
    }

    // 2. 批量查重：用序号当临时 ID，不把本机路径发给服务端
    const { results } = await checkBulkUpload(
      {
        assetBulkUploadCheckDto: {
          assets: hashed.map((item, index) => ({ id: String(index), checksum: item.checksum })),
        },
      },
      api.withSignal(signal),
    );
    const toUpload: typeof hashed = [];
    const albumCandidates: string[] = [];
    const answered = new Set<number>();
    for (const result of results) {
      const index = Number(result.id);
      const item = hashed[index];
      if (!item || answered.has(index)) {
        continue;
      }
      answered.add(index);
      if (result.action === AssetUploadAction.Accept) {
        toUpload.push(item);
      } else if (result.reason === AssetRejectReason.Duplicate && result.assetId) {
        if (result.isTrashed) {
          job.counts.inTrash++;
          if (job.trashedMatches.length < MAX_FAILURE_SAMPLES) {
            job.trashedMatches.push({ file: item.file, assetId: result.assetId });
          }
        } else {
          job.counts.alreadyInLibrary++;
          albumCandidates.push(result.assetId);
        }
      } else {
        this.recordFailure(job, item.file, `rejected by server: ${result.reason ?? 'unknown reason'}`);
      }
    }
    for (const [index, item] of hashed.entries()) {
      if (!answered.has(index)) {
        this.recordFailure(job, item.file, 'server did not answer the duplicate check for this file');
      }
    }

    if (job.request.dryRun) {
      // 预演也做与正式上传相同的本地检查（文件未变、sidecar 可读且在根目录内），预测才与实际一致
      for (const item of toUpload) {
        if (signal.aborted) {
          return;
        }
        const checked = await this.checkLocal(job, item);
        if (checked && !signal.aborted) {
          job.counts.wouldUpload++;
        }
      }
      return;
    }

    // 3. 上传（有限并发，瞬时错误有限次退避重试，鉴权 / 配额错误停止整个任务）
    let fatal: UploadError | undefined;
    await runPool(toUpload, UPLOAD_CONCURRENCY, async (item) => {
      if (signal.aborted || fatal) {
        return;
      }
      const checked = await this.checkLocal(job, item);
      if (!checked) {
        return;
      }
      for (let attempt = 0; ; attempt++) {
        try {
          const response = await uploadFile(api, { file: item.file, ...checked, signal });
          if (response.status === AssetMediaStatus.Duplicate) {
            job.counts.alreadyInLibrary++;
          } else {
            job.counts.uploaded++;
          }
          albumCandidates.push(response.id);
          return;
        } catch (error) {
          if (signal.aborted) {
            return;
          }
          if (error instanceof UploadError && error.kind === 'retryable' && attempt < RETRY_DELAYS_MS.length) {
            await sleep(RETRY_DELAYS_MS[attempt], signal);
            continue;
          }
          if (error instanceof UploadError && error.kind === 'fatal') {
            fatal = error;
          }
          this.recordFailure(job, item.file, error instanceof Error ? error.message : String(error));
          return;
        }
      }
    });

    // 4. 入相册：新上传的与库里已有（不在回收站）的都补做，重跑时可以补齐相册
    if (job.album && albumCandidates.length > 0 && !signal.aborted) {
      await this.addToAlbum(api, job, job.album, albumCandidates);
    }

    if (fatal) {
      throw fatal;
    }
  }

  /**
  上传前的本地检查，预演与正式上传共用。不通过时记为失败并返回 undefined。
  - 文件在 hash 之后变了或不见了：内容与查重结果对不上，留给重跑
  - sidecar 存在却读不到 / 越界：不上传主文件，否则主文件入库后会被查重跳过，修好 sidecar 再重跑也补不回元数据
  */
  private async checkLocal(job: ImportJob, item: { file: string; size: number; mtimeMs: number }) {
    const info = await statOrUndefined(item.file);
    if (!info || info.size !== item.size || info.mtimeMs !== item.mtimeMs) {
      this.recordFailure(job, item.file, 'file changed or disappeared during import; run the import again');
      return;
    }
    const sidecar = await findSidecar(item.file, this.roots);
    if (sidecar.error) {
      this.recordFailure(job, item.file, `${sidecar.error}; fix it and run the import again`);
      return;
    }
    return { stats: info, sidecar: sidecar.path };
  }

  private async ensureAlbum(api: Api, target: AlbumTarget, signal: AbortSignal): Promise<string> {
    if (target.id) {
      return target.id;
    }
    let album: AlbumResponseDto;
    try {
      album = await createAlbum({ createAlbumDto: { albumName: target.name } }, api.withSignal(signal));
    } catch (error) {
      // 创建请求的响应丢失时，相册可能其实已经建好：先按名字查回，确认唯一才继续
      let owned: AlbumResponseDto[];
      try {
        owned = await getAllAlbums({ isOwned: true }, api.withSignal(signal));
      } catch {
        throw error;
      }
      const matches = owned.filter((item) => item.albumName === target.name && !item.shared);
      if (matches.length !== 1) {
        throw error;
      }
      album = matches[0];
    }
    target.id = album.id;
    target.pendingCreate = false;
    target.created = true;
    return album.id;
  }

  private async addToAlbum(api: Api, job: ImportJob, target: AlbumTarget, assetIds: string[]) {
    const { signal } = job.abort;
    let albumId: string;
    try {
      albumId = await this.ensureAlbum(api, target, signal);
    } catch (error) {
      const reason = `could not create album "${target.name}": ${describeError(error).message}`;
      for (const assetId of assetIds) {
        this.recordAlbumFailure(job, assetId, reason);
      }
      return;
    }
    for (let start = 0; start < assetIds.length; start += ALBUM_CHUNK) {
      const chunk = assetIds.slice(start, start + ALBUM_CHUNK);
      try {
        const results = await addAssetsToAlbum({ id: albumId, bulkIdsDto: { ids: chunk } }, api.withSignal(signal));
        for (const result of results) {
          if (result.success) {
            job.counts.addedToAlbum++;
          } else if (result.error === 'duplicate') {
            job.counts.alreadyInAlbum++;
          } else {
            this.recordAlbumFailure(job, result.id, result.error ?? 'unknown');
          }
        }
      } catch (error) {
        const reason = describeError(error).message;
        for (const assetId of chunk) {
          this.recordAlbumFailure(job, assetId, reason);
        }
      }
    }
  }

  private recordAlbumFailure(job: ImportJob, assetId: string, reason: string) {
    job.counts.albumFailed++;
    if (job.albumFailures.length < MAX_FAILURE_SAMPLES) {
      job.albumFailures.push({ assetId, reason });
    }
  }
}

/** 给 agent 看的任务状态 */
export const describeJob = (job: ImportJob, api?: Api) => {
  const { counts, scan, album } = job;
  const isFinished = job.phase !== 'scanning';
  const hasErrors = counts.failed > 0 || counts.albumFailed > 0 || scan.unreadable > 0;
  let status: string = job.phase;
  if (job.phase === 'scanning') {
    status = 'running';
  } else if (job.phase === 'done' && hasErrors) {
    status = 'done_with_errors';
  }
  // dryRun 时只有确实有照片要入册才会建相册（全在回收站、空目录都不会建）
  const albumCandidates = counts.wouldUpload + counts.alreadyInLibrary;
  return {
    jobId: job.id,
    status,
    dryRun: job.request.dryRun || undefined,
    startedAt: job.startedAt,
    finishedAt: job.finishedAt,
    counts: {
      found: counts.found,
      bytesFound: counts.bytesFound,
      ...(job.request.dryRun ? { wouldUpload: counts.wouldUpload } : { uploaded: counts.uploaded }),
      alreadyInLibrary: counts.alreadyInLibrary,
      inTrash: counts.inTrash || undefined,
      failed: counts.failed,
      ignoredNonMedia: scan.ignored || undefined,
      skippedOutsideRoots: scan.outsideRoots || undefined,
      unreadable: scan.unreadable || undefined,
      unreadablePaths: scan.unreadablePaths.length > 0 ? scan.unreadablePaths : undefined,
    },
    album: album
      ? {
          id: album.id,
          name: album.name,
          created: album.created || undefined,
          willBeCreated: job.request.dryRun && album.pendingCreate && albumCandidates > 0 ? true : undefined,
          url: album.id && api ? api.albumUrl(album.id) : undefined,
          added: counts.addedToAlbum,
          alreadyInAlbum: counts.alreadyInAlbum,
          failed: counts.albumFailed || undefined,
          failures: job.albumFailures.length > 0 ? job.albumFailures : undefined,
        }
      : undefined,
    failures: job.failures.length > 0 ? job.failures : undefined,
    moreFailures: counts.failed > job.failures.length ? counts.failed - job.failures.length : undefined,
    trashedMatches: job.trashedMatches.length > 0 ? job.trashedMatches : undefined,
    error: job.error,
    notes: [
      ...(counts.inTrash > 0
        ? [
            'Some files match photos that are in the trash; they were not re-uploaded or added to the album. ' +
              'trashedMatches lists their asset IDs: restore them with restore_assets, then run the same import again to add them to the album.',
          ]
        : []),
      ...(counts.albumFailed > 0
        ? [
            'Some photos are in the library but could not be added to the album (see album.failures). Fix the cause (e.g. album permission), then run the same import again.',
          ]
        : []),
      ...(isFinished && (hasErrors || job.phase !== 'done')
        ? [
            'Running the same import again is safe: files already in the library are skipped and album membership is completed.',
          ]
        : []),
      ...(isFinished && counts.alreadyInLibrary > 0
        ? ['Files already in the library were not re-uploaded, so changes to their .xmp sidecars were not imported.']
        : []),
    ],
  };
};
