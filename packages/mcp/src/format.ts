import type { AlbumResponseDto, AssetResponseDto } from '@immich/sdk';
import type { CallToolResult } from '@modelcontextprotocol/sdk/types.js';
import type { Api } from 'src/api.js';

// 单次返回给 agent 的文本上限（字符数）。列表超出时从尾部截断并标记 truncated，
// 防止一次调用撑爆 agent 的上下文。
export const MAX_TEXT_CHARS = 60_000;

const stripEmpty = <T extends Record<string, unknown>>(value: T): T => {
  for (const key of Object.keys(value)) {
    if (value[key] === undefined || value[key] === null) {
      delete value[key];
    }
  }
  return value;
};

/** localDateTime 是拍摄地的「墙上时间」，服务端用 Z 结尾存，去掉 Z 免得被当成 UTC */
export const localTime = (value?: string | null) => value?.replace(/(\.000)?Z$/, '');

export const summarizeAsset = (asset: AssetResponseDto, api: Api) =>
  stripEmpty({
    id: asset.id,
    fileName: asset.originalFileName,
    type: asset.type,
    takenAt: localTime(asset.localDateTime),
    city: asset.exifInfo?.city,
    country: asset.exifInfo?.country,
    favorite: asset.isFavorite || undefined,
    archived: asset.visibility === 'archive' || undefined,
    trashed: asset.isTrashed || undefined,
    rating: asset.exifInfo?.rating ?? undefined,
    url: api.assetUrl(asset.id),
  });

/** 相册所有者在 albumUsers 里以 role=owner 出现 */
export const albumOwner = (album: AlbumResponseDto) => album.albumUsers.find((member) => member.role === 'owner')?.user;

export const summarizeAlbum = (album: AlbumResponseDto, api: Api, currentUserId?: string) =>
  stripEmpty({
    id: album.id,
    name: album.albumName,
    description: album.description || undefined,
    assetCount: album.assetCount,
    owner: albumOwner(album)?.name,
    ownedByMe: currentUserId ? albumOwner(album)?.id === currentUserId : undefined,
    shared: album.shared,
    hasSharedLink: album.hasSharedLink || undefined,
    members: album.albumUsers
      .filter((member) => member.role !== 'owner')
      .map((member) => ({ userId: member.user.id, name: member.user.name, role: member.role })),
    startDate: localTime(album.startDate),
    endDate: localTime(album.endDate),
    url: api.albumUrl(album.id),
  });

export const textResult = (text: string): CallToolResult => ({ content: [{ type: 'text', text }] });

/**
把结果序列化成 JSON 文本。若 payload 里有 listKey 指定的数组且超出上限，就从尾部丢弃元素，
并写明 truncated / returned，让 agent 知道还有没给出来的部分。
分页结果（paginated）不能截断：服务端的 nextCursor 指向整页之后，丢掉的尾部条目再也翻不到，
所以改为返回错误，让 agent 用同一个 cursor、更小的 limit 重取这一页。
*/
export const jsonResult = (
  payload: Record<string, unknown>,
  listKey?: string,
  { paginated = false }: { paginated?: boolean } = {},
): CallToolResult => {
  let text = JSON.stringify(payload);
  if (text.length <= MAX_TEXT_CHARS || !listKey || !Array.isArray(payload[listKey])) {
    return textResult(text);
  }

  const items = payload[listKey] as unknown[];
  if (paginated && items.length <= 1) {
    // 页大小已经是 1 仍超限（例如相册描述 / 成员本身就很大），原样重试不会有进展，返回终止错误
    return {
      isError: true,
      content: [
        {
          type: 'text',
          text: JSON.stringify({
            error: { message: 'The result is too large to return even with limit=1.', retryable: false },
          }),
        },
      ],
    };
  }
  if (paginated) {
    const suggested = Math.max(1, Math.floor((items.length * MAX_TEXT_CHARS) / text.length / 1.25));
    return {
      isError: true,
      content: [
        {
          type: 'text',
          text: JSON.stringify({
            error: {
              message: `This page (${items.length} items) is too large to return without dropping items. Call again with the same cursor and limit=${suggested}.`,
              retryable: true,
              suggestedLimit: suggested,
            },
          }),
        },
      ],
    };
  }

  let keep = items.length;
  while (keep > 0) {
    keep = Math.floor(keep * 0.8);
    const trimmed = {
      ...payload,
      [listKey]: items.slice(0, keep),
      truncated: true,
      returned: keep,
      note: `Output was too large; only the first ${keep} of ${items.length} items are shown. Request a smaller limit or narrow the filters.`,
    };
    text = JSON.stringify(trimmed);
    if (text.length <= MAX_TEXT_CHARS) {
      return textResult(text);
    }
  }
  return textResult(JSON.stringify({ truncated: true, note: 'Output was too large to return.' }));
};
