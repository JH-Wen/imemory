import {
  AssetOrder,
  AssetTypeEnum,
  AssetVisibility,
  getAlbumInfo,
  getAllAlbums,
  getAllPeople,
  getAllTags,
  getAssetInfo,
  getMyUser,
  searchAssets,
  SearchOrderField,
  searchPerson,
  searchSmart,
  type SearchFilter,
} from '@immich/sdk';
import { ToolError } from 'src/api.js';
import { localTime, summarizeAlbum, summarizeAsset } from 'src/format.js';
import { defineTool, READ, type ToolContext } from 'src/tools/context.js';
import { z } from 'zod';

const dateInput = z
  .string()
  .regex(/^\d{4}-\d{2}-\d{2}(T.*)?$/, 'Use YYYY-MM-DD or a full ISO 8601 datetime')
  .describe('YYYY-MM-DD (UTC midnight) or ISO 8601 datetime');

export const filterInput = {
  takenAfter: dateInput.optional().describe('Taken at or after this time (inclusive). YYYY-MM-DD or ISO datetime'),
  takenBefore: dateInput
    .optional()
    .describe(
      'Taken before this time (exclusive). For all of August 2025 use takenAfter=2025-08-01, takenBefore=2025-09-01',
    ),
  city: z.string().min(1).optional().describe('Exact city name as stored in EXIF / reverse geocoding'),
  country: z.string().min(1).optional().describe('Exact country name'),
  personIds: z.array(z.uuid()).min(1).optional().describe('Every listed person must appear (IDs from find_people)'),
  albumIds: z.array(z.uuid()).min(1).optional().describe('In any of these albums'),
  tagIds: z.array(z.uuid()).min(1).optional().describe('Has all of these tags (IDs from list_tags)'),
  type: z.enum([AssetTypeEnum.Image, AssetTypeEnum.Video]).optional(),
  favorite: z.boolean().optional(),
  visibility: z
    .enum([AssetVisibility.Timeline, AssetVisibility.Archive])
    .optional()
    .describe('timeline = normal photos, archive = archived. Omit for both'),
  minRating: z.number().int().min(1).max(5).optional(),
  cameraMake: z.string().min(1).optional(),
  cameraModel: z.string().min(1).optional(),
  inTrash: z
    .boolean()
    .default(false)
    .describe(
      'false (default) = photos not in the trash; true = only photos in the trash, e.g. to find IDs for restore_assets',
    ),
};

type FilterArgs = Partial<{
  takenAfter: string;
  takenBefore: string;
  city: string;
  country: string;
  personIds: string[];
  albumIds: string[];
  tagIds: string[];
  type: AssetTypeEnum.Image | AssetTypeEnum.Video;
  favorite: boolean;
  visibility: AssetVisibility.Timeline | AssetVisibility.Archive;
  minRating: number;
  cameraMake: string;
  cameraModel: string;
  fileName: string;
  description: string;
  text: string;
  inTrash: boolean;
}>;

/** 服务端把 like 的值直接拼进 ILIKE '%…%'，用户输入里的 % 和 _ 会变成通配符，必须转义（反斜杠是 PostgreSQL 的默认转义符） */
// 服务端还会先对两边做 f_unaccent()。按数据库里的 unaccent 规则逐字核对过（v3.4.2 的 postgres 镜像，
// 全部 Unicode 码位），会被折叠成 LIKE 元字符的只有下面 6 个；只改写它们，其他字符原样保留
// （整段 NFKC 会把 ① 改成 1，反而搜不到字面完全匹配的文件名）。
const FOLDS_TO_LIKE_META: Record<string, string> = {
  '∖': '\\',
  '﹨': '\\',
  '﹪': '%',
  '％': '%',
  '＼': '\\',
  '＿': '_',
};
export const escapeLike = (value: string) =>
  value.replaceAll(/[\\%_∖﹨﹪％＼＿]/g, (char) => `\\${FOLDS_TO_LIKE_META[char] ?? char}`);

// f_unaccent 会把这 106 个码位删成空串（U+0300–0362、U+20DD–20E0、U+20E2–20E4，同样逐字核对过，
// 补充平面没有）；只由它们组成的查询到了服务端就是空的「包含」，会匹配整库，必须在发请求前拒绝。
// 只认这张精确的表：其他附加符号（如日文的组合浊点 U+3099）服务端能按字面匹配，不能误拒。
const DELETED_BY_UNACCENT = /[̀-͢⃝-⃠⃢-⃤]/g;
const requireSearchableText = (field: string, value: string) => {
  if (value.replaceAll(DELETED_BY_UNACCENT, '').length === 0) {
    throw new ToolError(`${field} contains no searchable characters (only combining marks); nothing was searched`);
  }
  return value;
};

/** 宽松的「包含」判断：NFKC + 去掉附加符号 + 小写，近似服务端 f_unaccent + ILIKE 的语义 */
const looseText = (value: string) => value.normalize('NFKC').normalize('NFD').replaceAll(/\p{M}/gu, '').toLowerCase();
export const doesContainLoosely = (haystack: string | null | undefined, needle: string) =>
  !!haystack && looseText(haystack).includes(looseText(needle));

export const toIsoDateTime = (value: string) => {
  const input = /^\d{4}-\d{2}-\d{2}$/.test(value) ? `${value}T00:00:00.000Z` : value;
  const date = new Date(input);
  if (Number.isNaN(date.getTime())) {
    throw new ToolError(`Invalid date: ${value}`);
  }
  return date.toISOString();
};

/** 把工具参数翻译成服务端的结构化 SearchFilter（v3.2 起的新形态，不混用已弃用的平铺字段） */
export const buildFilter = (args: FilterArgs): SearchFilter => {
  // 结构化搜索默认不排除回收站、只排除锁定项，所以这里显式给出与网页时间线一致的默认范围：
  // 不在回收站、可见性为时间线或归档（排除 Live Photo 的隐藏视频部分）
  const filter: SearchFilter = {
    // 服务端的可空日期过滤用 null 表示「没有删除时间」，这里不能换成 undefined
    // eslint-disable-next-line unicorn/no-null
    trashedAt: args.inTrash ? { ne: null } : { eq: null },
    visibility: args.visibility ? { eq: args.visibility } : { in: [AssetVisibility.Timeline, AssetVisibility.Archive] },
  };
  if (args.takenAfter || args.takenBefore) {
    filter.takenAt = {
      ...(args.takenAfter && { gte: toIsoDateTime(args.takenAfter) }),
      ...(args.takenBefore && { lt: toIsoDateTime(args.takenBefore) }),
    };
  }
  if (args.city) {
    filter.city = { eq: args.city };
  }
  if (args.country) {
    filter.country = { eq: args.country };
  }
  if (args.personIds) {
    filter.personIds = { all: args.personIds };
  }
  if (args.albumIds) {
    filter.albumIds = { any: args.albumIds };
  }
  if (args.tagIds) {
    filter.tagIds = { all: args.tagIds };
  }
  if (args.type) {
    filter.type = { eq: args.type };
  }
  if (args.favorite !== undefined) {
    filter.isFavorite = { eq: args.favorite };
  }
  if (args.minRating) {
    filter.rating = { gte: args.minRating };
  }
  if (args.cameraMake) {
    filter.make = { eq: args.cameraMake };
  }
  if (args.cameraModel) {
    filter.model = { eq: args.cameraModel };
  }
  if (args.fileName) {
    filter.originalFileName = { like: escapeLike(requireSearchableText('fileName', args.fileName)) };
  }
  if (args.description) {
    filter.description = { like: escapeLike(requireSearchableText('description', args.description)) };
  }
  if (args.text) {
    filter.ocr = { matches: args.text };
  }
  return filter;
};

export const registerSearchTools = (ctx: ToolContext) => {
  defineTool(
    ctx,
    'search',
    'search_smart',
    {
      title: 'Smart search photos',
      description:
        'Semantic (CLIP) search by what is in the photo, e.g. "fireworks by the sea" or "猫在沙发上". Works in Chinese, Japanese and English. ' +
        'Returns only the top-N most relevant matches (no pagination): it is NOT a complete list. ' +
        'To act on every photo matching exact conditions (date, place, file name...), use search_metadata instead.',
      input: {
        query: z.string().min(1).describe('Natural language description of the photo content'),
        limit: z.number().int().min(1).max(100).default(25),
        ...filterInput,
      },
      annotations: READ,
      listKey: 'items',
    },
    async ({ query, limit, ...filters }, api) => {
      const { assets } = await searchSmart(
        { smartSearchDto: { query, size: limit, withExif: true, filter: buildFilter(filters) } },
        api.opts,
      );
      return {
        kind: 'top-n',
        note: 'Ranked by relevance; only the best matches are returned, not every matching photo.',
        count: assets.items.length,
        items: assets.items.map((asset) => summarizeAsset(asset, api)),
      };
    },
  );

  defineTool(
    ctx,
    'search',
    'search_metadata',
    {
      title: 'Search photos by metadata',
      description:
        'Exact / pattern search over metadata: capture date, place, people, albums, tags, camera, file name, description and OCR text. ' +
        'Results are paginated: when nextCursor is returned, call again with it to get the next page; keep going until nextCursor is absent to get every match.',
      input: {
        ...filterInput,
        fileName: z.string().min(1).optional().describe('File name contains (case-insensitive)'),
        description: z.string().min(1).optional().describe('Description contains (case-insensitive)'),
        text: z.string().min(1).optional().describe('Text visible in the photo (OCR, fuzzy match)'),
        order: z.enum(['newest', 'oldest']).default('newest'),
        limit: z.number().int().min(1).max(200).default(50),
        cursor: z.string().min(1).optional().describe('nextCursor from the previous page'),
      },
      annotations: READ,
      listKey: 'items',
      paginated: true,
    },
    async ({ order, limit, cursor, ...filters }, api) => {
      const { assets } = await searchAssets(
        {
          metadataSearchDto: {
            filter: buildFilter(filters),
            orderBy: {
              field: SearchOrderField.FileCreatedAt,
              direction: order === 'oldest' ? AssetOrder.Asc : AssetOrder.Desc,
            },
            size: limit,
            cursor,
            withExif: true,
          },
        },
        api.opts,
      );
      // 纵深防御：服务端的 unaccent 若把别的字符也折叠成了通配符，结果里会混进不含这段文字的照片；
      // 这里再按字面核对一遍，宁可少给也不让批量操作扩大到无关照片
      const items = assets.items.filter(
        (asset) =>
          (!filters.fileName || doesContainLoosely(asset.originalFileName, filters.fileName)) &&
          (!filters.description || doesContainLoosely(asset.exifInfo?.description, filters.description)),
      );
      const dropped = assets.items.length - items.length;
      return {
        count: items.length,
        items: items.map((asset) => summarizeAsset(asset, api)),
        droppedNonMatching: dropped > 0 ? dropped : undefined,
        nextCursor: assets.nextCursor ?? undefined,
        complete: !assets.nextCursor,
      };
    },
  );

  defineTool(
    ctx,
    'search',
    'get_asset',
    {
      title: 'Get photo details',
      description:
        'Full details of one photo or video: EXIF (camera, GPS, time zone), people, tags, description, and optionally the albums it is in.',
      input: {
        id: z.uuid(),
        includeAlbums: z.boolean().default(false).describe('Also list the albums containing it (extra request)'),
      },
      annotations: READ,
    },
    async ({ id, includeAlbums }, api) => {
      const asset = await getAssetInfo({ id }, api.opts);
      const exif = asset.exifInfo ?? {};
      const result: Record<string, unknown> = {
        ...summarizeAsset(asset, api),
        description: exif.description || undefined,
        takenAtUtc: asset.fileCreatedAt,
        timeZone: exif.timeZone ?? undefined,
        size: asset.width && asset.height ? `${asset.width}x${asset.height}` : undefined,
        fileSizeBytes: exif.fileSizeInByte ?? undefined,
        duration: asset.duration ?? undefined,
        camera: [exif.make, exif.model].filter(Boolean).join(' ') || undefined,
        lens: exif.lensModel ?? undefined,
        exposure: {
          fNumber: exif.fNumber ?? undefined,
          exposureTime: exif.exposureTime ?? undefined,
          iso: exif.iso ?? undefined,
          focalLength: exif.focalLength ?? undefined,
        },
        location:
          exif.latitude == undefined || exif.longitude == undefined
            ? undefined
            : { latitude: exif.latitude, longitude: exif.longitude, state: exif.state ?? undefined },
        people: asset.people?.map((person) => ({ id: person.id, name: person.name || undefined })),
        tags: asset.tags?.map((tag) => ({ id: tag.id, name: tag.value })),
        livePhotoVideoId: asset.livePhotoVideoId ?? undefined,
        updatedAt: asset.updatedAt,
      };
      if (includeAlbums) {
        try {
          const albums = await getAllAlbums({ assetId: id }, api.opts);
          result.albums = albums.map((album) => ({ id: album.id, name: album.albumName }));
        } catch {
          result.albums = 'unavailable (the API key may lack album.read)';
        }
      }
      return result;
    },
  );

  defineTool(
    ctx,
    'search',
    'find_people',
    {
      title: 'Find people',
      description:
        'List recognized people (face clusters), or search them by name. Use the returned IDs in personIds filters.',
      input: {
        name: z.string().min(1).optional().describe('Name to search for; omit to list named people'),
        includeUnnamed: z.boolean().default(false).describe('When listing, also include people without a name'),
        limit: z.number().int().min(1).max(500).default(100),
      },
      annotations: READ,
      listKey: 'people',
    },
    async ({ name, includeUnnamed, limit }, api) => {
      let people;
      if (name) {
        people = await searchPerson({ name, withHidden: false }, api.opts);
      } else {
        const response = await getAllPeople({ withHidden: false, size: 1000 }, api.opts);
        people = response.people;
      }
      const filtered = people.filter((person) => name || includeUnnamed || person.name);
      return {
        count: Math.min(filtered.length, limit),
        people: filtered.slice(0, limit).map((person) => ({
          id: person.id,
          name: person.name || undefined,
          birthDate: person.birthDate ?? undefined,
          favorite: person.isFavorite || undefined,
        })),
      };
    },
  );

  defineTool(
    ctx,
    'search',
    'list_tags',
    {
      title: 'List tags',
      description: 'All tags (hierarchical names like "Travel/Japan") with their IDs.',
      input: {},
      annotations: READ,
      listKey: 'tags',
    },
    async (_args, api) => {
      const tags = await getAllTags(api.opts);
      return { count: tags.length, tags: tags.map((tag) => ({ id: tag.id, name: tag.value })) };
    },
  );

  defineTool(
    ctx,
    'search',
    'list_albums',
    {
      title: 'List albums',
      description: 'Albums you own or that are shared with you, with photo counts, members and date range.',
      input: {
        name: z.string().min(1).optional().describe('Only albums whose name contains this text'),
        scope: z.enum(['all', 'owned', 'shared']).default('all'),
      },
      annotations: READ,
      listKey: 'albums',
    },
    async ({ name, scope }, api) => {
      const albums = await getAllAlbums(
        { isOwned: scope === 'owned' ? true : undefined, isShared: scope === 'shared' ? true : undefined },
        api.opts,
      );
      const needle = name?.toLowerCase();
      const userId = await currentUserId(api);
      const matched = needle ? albums.filter((album) => album.albumName.toLowerCase().includes(needle)) : albums;
      return { count: matched.length, albums: matched.map((album) => summarizeAlbum(album, api, userId)) };
    },
  );

  defineTool(
    ctx,
    'search',
    'get_album',
    {
      title: 'Get album',
      description:
        'Album details plus its photos (paginated, newest first). Use cursor from the previous call to get more photos.',
      input: {
        id: z.uuid(),
        limit: z.number().int().min(0).max(200).default(50).describe('Photos to return; 0 for details only'),
        cursor: z.string().min(1).optional(),
      },
      annotations: READ,
      listKey: 'items',
      paginated: true,
    },
    async ({ id, limit, cursor }, api) => {
      const album = await getAlbumInfo({ id }, api.opts);
      const userId = await currentUserId(api);
      const result: Record<string, unknown> = {
        album: { ...summarizeAlbum(album, api, userId), createdAt: localTime(album.createdAt) },
      };
      if (limit > 0) {
        // 与相册的 assetCount 同一口径：不含回收站与隐藏资源
        const { assets } = await searchAssets(
          { metadataSearchDto: { filter: buildFilter({ albumIds: [id] }), size: limit, cursor, withExif: true } },
          api.opts,
        );
        result.items = assets.items.map((asset) => summarizeAsset(asset, api));
        result.nextCursor = assets.nextCursor ?? undefined;
        result.complete = !assets.nextCursor;
      }
      return result;
    },
  );
};

// 当前用户 ID 用来判断相册是不是自己的；key 没有 user.read 时返回 undefined，不影响主流程。
// 只缓存成功的结果，临时网络错误下次还会重试。
const userIdCache = new Map<string, string>();
export const currentUserId = async (api: { apiKey: string; opts: Parameters<typeof getMyUser>[0] }) => {
  const cached = userIdCache.get(api.apiKey);
  if (cached) {
    return cached;
  }
  try {
    const user = await getMyUser(api.opts);
    userIdCache.set(api.apiKey, user.id);
    return user.id;
  } catch {
    return;
  }
};
