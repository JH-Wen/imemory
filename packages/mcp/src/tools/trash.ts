import { deleteAssets, getUserConfig, restoreAssets } from '@immich/sdk';
import { ToolError } from 'src/api.js';
import { defineTool, DESTRUCTIVE, idList, type ToolContext, WRITE_IDEMPOTENT } from 'src/tools/context.js';

const MAX_IDS = 200;

export const registerTrashTools = (ctx: ToolContext) => {
  defineTool(
    ctx,
    'trash',
    'trash_assets',
    {
      title: 'Move photos to trash',
      description:
        'Move photos to the trash. They can be restored with restore_assets until the server empties the trash after its retention period. ' +
        'Refuses to run when the server has the trash disabled (deletion would be permanent). There is no permanent delete tool.',
      input: { ids: idList(MAX_IDS) },
      annotations: DESTRUCTIVE,
    },
    async ({ ids }, api) => {
      // 回收站关闭或保留 0 天时，服务端的清理任务会立刻永久删除，所以必须先确认
      let trash: unknown;
      try {
        ({ trash } = await getUserConfig(api.opts));
      } catch (error) {
        throw new ToolError(
          `Cannot verify the trash settings, so nothing was deleted (${error instanceof Error ? error.message : String(error)}). ` +
            'The API key needs the userConfig.read permission.',
        );
      }
      // SDK 的类型不校验响应体：字段缺失或类型不对时一律当作「无法确认」，宁可拒绝也不冒永久删除的风险
      const { enabled, days } = (trash ?? {}) as { enabled?: unknown; days?: unknown };
      if (enabled !== true || typeof days !== 'number' || !Number.isSafeInteger(days) || days <= 0) {
        throw new ToolError(
          'The trash is disabled on this server, so deleting would be permanent. Nothing was deleted; enable the trash in the admin settings first.',
        );
      }
      await deleteAssets({ assetBulkDeleteDto: { ids, force: false } }, api.opts);
      return {
        trashed: ids.length,
        restorableForDays: days,
        note: 'Use restore_assets with the same IDs to undo.',
      };
    },
  );

  defineTool(
    ctx,
    'trash',
    'restore_assets',
    {
      title: 'Restore photos from trash',
      description: 'Restore trashed photos back to the library.',
      input: { ids: idList(MAX_IDS) },
      annotations: WRITE_IDEMPOTENT,
    },
    async ({ ids }, api) => {
      const { count } = await restoreAssets({ bulkIdsDto: { ids } }, api.opts);
      return { restored: count };
    },
  );
};
