import {
  addAssetsToAlbum,
  addUsersToAlbum,
  AlbumUserRole,
  createAlbum,
  getAlbumInfo,
  removeAssetFromAlbum,
  removeUserFromAlbum,
  searchUsers,
  updateAlbumInfo,
  updateAlbumUser,
} from '@immich/sdk';
import { describeError, ToolError } from 'src/api.js';
import { summarizeAlbum } from 'src/format.js';
import {
  defineTool,
  DESTRUCTIVE,
  idList,
  summarizeBulk,
  type ToolContext,
  WRITE,
  WRITE_IDEMPOTENT,
} from 'src/tools/context.js';
import { currentUserId } from 'src/tools/search.js';
import { z } from 'zod';

const MAX_IDS = 1000;

// UUID 统一成小写：去重、写前查成员、写后核对都按字符串比较，大小写不一致会把已授权的用户报成失败
const shareTarget = z.object({
  userId: z.uuid().transform((value) => value.toLowerCase()),
  role: z.enum([AlbumUserRole.Viewer, AlbumUserRole.Editor]).default(AlbumUserRole.Viewer),
});

export const registerAlbumTools = (ctx: ToolContext) => {
  defineTool(
    ctx,
    'albums',
    'create_album',
    {
      title: 'Create album',
      description:
        'Create a new album, optionally with photos. Not idempotent: if a call times out, check list_albums before retrying so you do not create a duplicate.',
      input: {
        name: z.string().trim().min(1).max(200),
        description: z.string().max(5000).optional(),
        assetIds: z.array(z.uuid()).max(MAX_IDS).optional(),
      },
      annotations: WRITE,
    },
    async ({ name, description, assetIds }, api) => {
      const album = await createAlbum({ createAlbumDto: { albumName: name, description, assetIds } }, api.opts);
      return { created: summarizeAlbum(album, api, await currentUserId(api)) };
    },
  );

  defineTool(
    ctx,
    'albums',
    'update_album',
    {
      title: 'Rename or describe album',
      description:
        'Change an album name and/or description. Omitted fields stay as they are; description "" clears it.',
      input: {
        id: z.uuid(),
        name: z.string().trim().min(1).max(200).optional(),
        description: z.string().max(5000).optional(),
      },
      annotations: WRITE_IDEMPOTENT,
    },
    async ({ id, name, description }, api) => {
      if (name === undefined && description === undefined) {
        throw new ToolError('Nothing to change: pass name and/or description');
      }
      const album = await updateAlbumInfo({ id, updateAlbumDto: { albumName: name, description } }, api.opts);
      return { updated: summarizeAlbum(album, api, await currentUserId(api)) };
    },
  );

  defineTool(
    ctx,
    'albums',
    'album_add_assets',
    {
      title: 'Add photos to album',
      description: 'Add photos to an album. Photos already in the album are reported, not duplicated.',
      input: { albumId: z.uuid(), ids: idList(MAX_IDS) },
      annotations: WRITE_IDEMPOTENT,
    },
    async ({ albumId, ids }, api) => {
      const results = await addAssetsToAlbum({ id: albumId, bulkIdsDto: { ids } }, api.opts);
      const { succeeded, failed } = summarizeBulk(results);
      const { duplicate, ...otherFailures } = failed;
      return { added: succeeded, alreadyInAlbum: duplicate?.count ?? 0, failed: otherFailures };
    },
  );

  defineTool(
    ctx,
    'albums',
    'album_remove_assets',
    {
      title: 'Remove photos from album',
      description:
        'Take photos out of an album. The photos themselves stay in the library (this is NOT deleting; use trash_assets for that).',
      input: { albumId: z.uuid(), ids: idList(MAX_IDS) },
      annotations: { ...WRITE_IDEMPOTENT, destructiveHint: false },
    },
    async ({ albumId, ids }, api) => {
      const results = await removeAssetFromAlbum({ id: albumId, bulkIdsDto: { ids } }, api.opts);
      const { succeeded, failed } = summarizeBulk(results);
      return { removed: succeeded, failed };
    },
  );
};

export const registerShareTools = (ctx: ToolContext) => {
  defineTool(
    ctx,
    'share',
    'search_users',
    {
      title: 'Find users to share with',
      description: 'Find other users on this iMemory server by name or email, to get the userId needed for sharing.',
      input: { query: z.string().trim().min(1).optional().describe('Part of the name or email; omit to list all') },
      annotations: { readOnlyHint: true, destructiveHint: false, idempotentHint: true },
      listKey: 'users',
    },
    async ({ query }, api) => {
      const users = await searchUsers(api.opts);
      const needle = query?.toLowerCase();
      const matched = needle
        ? users.filter((user) => user.name?.toLowerCase().includes(needle) || user.email.toLowerCase().includes(needle))
        : users;
      return {
        count: matched.length,
        users: matched.slice(0, 50).map((user) => ({ id: user.id, name: user.name, email: user.email })),
      };
    },
  );

  defineTool(
    ctx,
    'share',
    'album_share_users',
    {
      title: 'Share album with users',
      description:
        'Give other users access to one of your albums, or change their role. Role viewer can only look; editor can also add photos. ' +
        'Use explicit user IDs from search_users; if several users match a name, ask which one is meant. ' +
        'Each user gets their own result (added / roleChanged / unchanged / failed), so a partial failure tells you exactly who has access.',
      input: {
        albumId: z.uuid(),
        users: z.array(shareTarget).min(1).max(20),
      },
      annotations: WRITE,
    },
    async ({ albumId, users }, api) => {
      // 同一用户出现两次时，第二次会按调用开始时的成员表判断，可能留下更高的权限；直接拒绝
      const userIds = users.map((user) => user.userId);
      if (new Set(userIds).size !== userIds.length) {
        throw new ToolError('Each user may appear only once per call; nothing was changed');
      }

      // 服务端的批量添加会跳过已是成员的用户（角色不变），中途遇到无效用户又会整体报错但前面的已生效；
      // 所以逐个处理：已是成员且角色不同就改角色，并给每个用户单独的结果
      const before = await getAlbumInfo({ id: albumId }, api.opts);
      const results: Array<{ userId: string; role: string; result: string; error?: string }> = [];
      for (const { userId, role } of users) {
        const existing = before.albumUsers.find((member) => member.user.id.toLowerCase() === userId);
        try {
          if (existing?.role === role) {
            results.push({ userId, role, result: 'unchanged' });
          } else if (existing) {
            await updateAlbumUser({ id: albumId, userId, updateAlbumUserDto: { role } }, api.opts);
            results.push({ userId, role, result: `roleChanged (was ${existing.role})` });
          } else {
            await addUsersToAlbum({ id: albumId, addUsersDto: { albumUsers: [{ userId, role }] } }, api.opts);
            results.push({ userId, role, result: 'added' });
          }
        } catch (error) {
          results.push({ userId, role, result: 'failed', error: describeError(error).message });
        }
      }

      // 最后读一次实际成员核对：写请求报错但其实已生效（响应丢失）时以实际为准；读不到就明说哪些待确认
      let album;
      try {
        album = await getAlbumInfo({ id: albumId }, api.opts);
      } catch (error) {
        return {
          results,
          failed: results.filter((item) => item.result === 'failed').length,
          unverified: `Could not re-read the album to confirm (${describeError(error).message}); call get_album to check the members.`,
        };
      }
      for (const item of results) {
        const actual = album.albumUsers.find((member) => member.user.id.toLowerCase() === item.userId)?.role;
        if (item.result === 'failed' && actual === item.role) {
          item.result = 'applied (confirmed after the request reported an error)';
          delete item.error;
        } else if (item.result !== 'failed' && actual !== item.role) {
          item.result = 'failed';
          item.error = `server reports role ${actual ?? 'none'} after the change`;
        }
      }
      return {
        results,
        failed: results.filter((item) => item.result === 'failed').length,
        album: summarizeAlbum(album, api, await currentUserId(api)),
      };
    },
  );

  defineTool(
    ctx,
    'share',
    'album_unshare_user',
    {
      title: 'Stop sharing album with a user',
      description: 'Remove a user from an album you own, so they lose access to it.',
      input: { albumId: z.uuid(), userId: z.uuid() },
      annotations: DESTRUCTIVE,
    },
    async ({ albumId, userId }, api) => {
      await removeUserFromAlbum({ id: albumId, userId }, api.opts);
      return { removed: userId, albumId };
    },
  );
};
