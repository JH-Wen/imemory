import {
  addAssetsToAlbum,
  addUsersToAlbum,
  AlbumUserRole,
  createAlbum,
  removeAssetFromAlbum,
  removeUserFromAlbum,
  searchUsers,
  updateAlbumInfo,
} from '@immich/sdk';
import { ToolError } from 'src/api.js';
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

const shareTarget = z.object({
  userId: z.uuid(),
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
      const { duplicate: alreadyInAlbum = [], ...otherFailures } = failed;
      return { added: succeeded, alreadyInAlbum: alreadyInAlbum.length, failed: otherFailures };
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
        ? users.filter((user) => user.name.toLowerCase().includes(needle) || user.email.toLowerCase().includes(needle))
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
        'Give other users access to one of your albums. Role viewer can only look; editor can also add photos. ' +
        'Use explicit user IDs from search_users; if several users match a name, ask which one is meant.',
      input: {
        albumId: z.uuid(),
        users: z.array(shareTarget).min(1).max(20),
      },
      annotations: WRITE,
    },
    async ({ albumId, users }, api) => {
      const album = await addUsersToAlbum(
        { id: albumId, addUsersDto: { albumUsers: users.map(({ userId, role }) => ({ userId, role })) } },
        api.opts,
      );
      return { album: summarizeAlbum(album, api, await currentUserId(api)) };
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
