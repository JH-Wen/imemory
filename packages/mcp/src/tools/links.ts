import {
  createSharedLink,
  getAllSharedLinks,
  getServerConfig,
  removeSharedLink,
  type SharedLinkResponseDto,
  SharedLinkType,
} from '@immich/sdk';
import { type Api, ToolError } from 'src/api.js';
import { defineTool, DESTRUCTIVE, READ, type ToolContext, WRITE } from 'src/tools/context.js';
import { z } from 'zod';

const DAY_MS = 24 * 60 * 60 * 1000;

/** 列表里只给描述信息，不回 key / password（它们就是访问凭证） */
export const describeLink = (link: SharedLinkResponseDto) => ({
  id: link.id,
  target: link.album
    ? { album: { id: link.album.id, name: link.album.albumName } }
    : { assetCount: link.assets.length },
  description: link.description ?? undefined,
  expiresAt: link.expiresAt,
  passwordProtected: !!link.password,
  allowDownload: link.allowDownload,
  allowUpload: link.allowUpload,
  showMetadata: link.showMetadata,
  createdAt: link.createdAt,
});

// 与网页端一致：配置了 externalDomain 就用它，否则用 IMMICH_URL 对应的网页地址
const shareBase = async (api: Api) => {
  try {
    const { externalDomain } = await getServerConfig(api.opts);
    if (externalDomain) {
      return externalDomain.replace(/\/+$/, '');
    }
  } catch {
    // 拿不到配置时退回 webBase
  }
  return api.webBase;
};

export const registerLinkTools = (ctx: ToolContext) => {
  defineTool(
    ctx,
    'links',
    'create_shared_link',
    {
      title: 'Create public share link',
      description:
        'Create a public link (anyone with the URL can view) to an album or to specific photos. ' +
        'Defaults are conservative: expires in 7 days, no upload, no download, metadata (EXIF/location) hidden. ' +
        'The URL is returned only once; treat it as a secret and only share it where the user asked.',
      input: {
        albumId: z.uuid().optional(),
        assetIds: z.array(z.uuid()).min(1).max(500).optional(),
        expiresInDays: z.number().int().min(1).max(365).default(7),
        allowDownload: z.boolean().default(false).describe('Requires showMetadata=true'),
        showMetadata: z.boolean().default(false).describe('Show EXIF data such as location and camera'),
        password: z.string().min(4).max(200).optional(),
        description: z.string().max(500).optional(),
      },
      annotations: WRITE,
    },
    async ({ albumId, assetIds, expiresInDays, allowDownload, showMetadata, password, description }, api) => {
      if (!!albumId === !!assetIds) {
        throw new ToolError('Pass exactly one of albumId or assetIds');
      }
      // 服务端在隐藏元数据时会强制关闭下载；这里直接拒绝矛盾的组合，避免 agent 以为开了下载
      if (allowDownload && !showMetadata) {
        throw new ToolError('allowDownload requires showMetadata=true (downloads include the original metadata)');
      }
      const link = await createSharedLink(
        {
          sharedLinkCreateDto: {
            type: albumId ? SharedLinkType.Album : SharedLinkType.Individual,
            albumId,
            assetIds,
            expiresAt: new Date(Date.now() + expiresInDays * DAY_MS).toISOString(),
            allowUpload: false,
            allowDownload,
            showMetadata,
            password,
            description,
          },
        },
        api.opts,
      );
      const base = await shareBase(api);
      const path = link.slug ? `/s/${encodeURIComponent(link.slug)}` : `/share/${link.key}`;
      return { url: `${base}${path}`, ...describeLink(link) };
    },
  );

  defineTool(
    ctx,
    'links',
    'list_shared_links',
    {
      title: 'List public share links',
      description: 'Your public share links with their target, expiry and options (URLs are not shown).',
      input: { albumId: z.uuid().optional() },
      annotations: READ,
      listKey: 'links',
    },
    async ({ albumId }, api) => {
      const links = await getAllSharedLinks({ albumId }, api.opts);
      return { count: links.length, links: links.map((link) => describeLink(link)) };
    },
  );

  defineTool(
    ctx,
    'links',
    'delete_shared_link',
    {
      title: 'Revoke public share link',
      description: 'Revoke a public share link so its URL stops working. The album / photos are not affected.',
      input: { id: z.uuid() },
      annotations: DESTRUCTIVE,
    },
    async ({ id }, api) => {
      await removeSharedLink({ id }, api.opts);
      return { revoked: id };
    },
  );
};
