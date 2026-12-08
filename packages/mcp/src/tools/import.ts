import { ToolError } from 'src/api.js';
import { describeJob } from 'src/import/manager.js';
import { defineTool, READ, type ToolContext, WRITE } from 'src/tools/context.js';
import { z } from 'zod';

// import_local 最多等这么久：小批量通常已经完成，直接返回结果；否则返回 jobId 让 agent 轮询
const INITIAL_WAIT_MS = 2000;

export const registerImportTools = (ctx: ToolContext) => {
  const roots = ctx.config.importRoots;

  defineTool(
    ctx,
    'import',
    'import_local',
    {
      title: 'Import local photos',
      description:
        'Upload photos and videos from folders or files on this computer into iMemory, optionally into an album. ' +
        `Only paths inside these import roots are allowed: ${roots.join(', ')}. ` +
        'Files already in the library are detected by content (SHA-1) and skipped, so re-running the same import is safe and completes anything that failed. ' +
        'Runs in the background: if the result says status=running, poll import_status with the jobId. Use dryRun=true first to see what would happen.',
      input: {
        paths: z.array(z.string().min(1)).min(1).max(50).describe('Absolute paths of folders or files'),
        recursive: z.boolean().default(true).describe('Include sub-folders'),
        includeHidden: z
          .boolean()
          .default(false)
          .describe('Include hidden files and folders (names starting with ".")'),
        albumId: z.uuid().optional().describe('Add imported photos to this album'),
        albumName: z
          .string()
          .trim()
          .min(1)
          .max(200)
          .optional()
          .describe('Add to your (unshared) album with exactly this name, creating it if needed'),
        dryRun: z.boolean().default(false).describe('Only scan and check duplicates; upload nothing, create nothing'),
      },
      annotations: WRITE,
    },
    async (args, api, extra) => {
      const { job, reused } = await ctx.imports.start(api, args);
      // 等一小会儿；请求被取消（客户端中止）时立即返回
      await Promise.race([
        job.done,
        new Promise((resolve) => setTimeout(resolve, INITIAL_WAIT_MS)),
        new Promise((resolve) => extra.signal.addEventListener('abort', resolve)),
      ]);
      return {
        ...describeJob(job, api),
        ...(reused && { note: 'The same import was already running; returning its status.' }),
      };
    },
  );

  defineTool(
    ctx,
    'import',
    'import_status',
    {
      title: 'Import status',
      description:
        'Progress or final result of an import started with import_local. Without jobId, shows the running or most recent import.',
      input: { jobId: z.uuid().optional() },
      annotations: READ,
    },
    async ({ jobId }, api) => {
      const job = ctx.imports.get(jobId);
      if (!job) {
        throw new ToolError(jobId ? `No import job ${jobId} (jobs are kept in memory only)` : 'No imports yet');
      }
      return describeJob(job, api);
    },
  );

  defineTool(
    ctx,
    'import',
    'cancel_import',
    {
      title: 'Cancel import',
      description: 'Stop a running import. Files already uploaded stay in the library.',
      input: { jobId: z.uuid() },
      annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: true },
    },
    async ({ jobId }, api) => {
      const job = ctx.imports.cancel(jobId);
      await Promise.race([job.done, new Promise((resolve) => setTimeout(resolve, INITIAL_WAIT_MS))]);
      return describeJob(job, api);
    },
  );
};
