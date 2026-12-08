import { AssetVisibility, tagAssets, untagAssets, updateAssets, upsertTags } from '@immich/sdk';
import { describeError, ToolError } from 'src/api.js';
import { defineTool, idList, summarizeBulk, type ToolContext, WRITE_IDEMPOTENT } from 'src/tools/context.js';
import { z } from 'zod';

const MAX_IDS = 500;

const tagNames = z
  .array(z.string().trim().min(1).max(200))
  .min(1)
  .max(20)
  .describe('Tag names; use "/" for hierarchy, e.g. "Travel/Japan". Missing tags are created');

export const registerOrganizeTools = (ctx: ToolContext) => {
  defineTool(
    ctx,
    'organize',
    'update_assets',
    {
      title: 'Update photos',
      description:
        'Change favorite, archive state, rating, description, capture time or location of photos. Only the fields you pass are changed. ' +
        'Description can only be set for one photo at a time. Capture time must include an explicit UTC offset.',
      input: {
        ids: idList(MAX_IDS),
        favorite: z.boolean().optional(),
        archived: z.boolean().optional().describe('true = move to archive, false = back to the timeline'),
        rating: z
          .number()
          .int()
          .min(-1)
          .max(5)
          .refine((value) => value !== 0, 'Use 1-5 for stars, -1 for rejected, or null to clear')
          .nullable()
          .optional()
          .describe('1-5 stars, -1 = rejected, null = clear'),
        description: z
          .string()
          .max(5000)
          .optional()
          .describe('Only allowed when exactly one ID is given; "" clears it'),
        takenAt: z
          .string()
          .regex(
            /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?([+-]\d{2}:\d{2}|Z)$/,
            'Use ISO 8601 with an explicit offset, e.g. 2025-08-12T19:30:00+09:00',
          )
          .optional()
          .describe('New capture time with UTC offset, e.g. 2025-08-12T19:30:00+09:00'),
        latitude: z.number().min(-90).max(90).optional(),
        longitude: z.number().min(-180).max(180).optional(),
      },
      annotations: WRITE_IDEMPOTENT,
    },
    async ({ ids, favorite, archived, rating, description, takenAt, latitude, longitude }, api) => {
      if (description !== undefined && ids.length !== 1) {
        throw new ToolError('description can only be set on a single photo at a time');
      }
      if ((latitude === undefined) !== (longitude === undefined)) {
        throw new ToolError('latitude and longitude must be given together');
      }
      const changes = {
        isFavorite: favorite,
        visibility: archived === undefined ? undefined : archived ? AssetVisibility.Archive : AssetVisibility.Timeline,
        rating,
        description,
        dateTimeOriginal: takenAt,
        latitude,
        longitude,
      };
      const changed = Object.entries(changes)
        .filter(([, value]) => value !== undefined)
        .map(([key]) => key);
      if (changed.length === 0) {
        throw new ToolError('Nothing to change: pass at least one field');
      }
      await updateAssets({ assetBulkUpdateDto: { ids, ...changes } }, api.opts);
      return { updated: ids.length, changed };
    },
  );

  defineTool(
    ctx,
    'organize',
    'tag_assets',
    {
      title: 'Tag photos',
      description: 'Add tags to photos, creating the tags if they do not exist yet.',
      input: { ids: idList(MAX_IDS), tags: tagNames },
      annotations: WRITE_IDEMPOTENT,
    },
    async ({ ids, tags }, api) => {
      const upserted = await upsertTags({ tagUpsertDto: { tags } }, api.opts);
      // 逐个标签调用，拿到每张照片的结果：区分「新打上」「本来就有」和「无权限」，
      // 批量接口只返回关联数，无法区分后两者
      // 一个标签失败不影响其他标签：打标签是幂等的，agent 可以只对失败的标签重试
      const results = [];
      for (const tag of upserted) {
        try {
          const items = await tagAssets({ id: tag.id, bulkIdsDto: { ids } }, api.opts);
          const { succeeded, failed } = summarizeBulk(items);
          const { duplicate, ...otherFailures } = failed;
          results.push({
            id: tag.id,
            name: tag.value,
            tagged: succeeded,
            alreadyTagged: duplicate?.count ?? 0,
            failed: Object.keys(otherFailures).length > 0 ? otherFailures : undefined,
          });
        } catch (error) {
          const { message, retryable } = describeError(error);
          results.push({ id: tag.id, name: tag.value, error: message, retryable });
        }
      }
      // 请求本身失败的标签，以及有逐项失败（duplicate 以外）的标签，都算「有问题」
      const tagsWithErrors = results.filter((item) => 'error' in item || item.failed).length;
      return { tags: results, tagsWithErrors: tagsWithErrors || undefined };
    },
  );

  defineTool(
    ctx,
    'organize',
    'untag_assets',
    {
      title: 'Remove a tag from photos',
      description: 'Remove one tag (by ID from list_tags) from photos. The tag itself is kept.',
      input: { tagId: z.uuid(), ids: idList(MAX_IDS) },
      annotations: WRITE_IDEMPOTENT,
    },
    async ({ tagId, ids }, api) => {
      const results = await untagAssets({ id: tagId, bulkIdsDto: { ids } }, api.opts);
      return summarizeBulk(results);
    },
  );
};
