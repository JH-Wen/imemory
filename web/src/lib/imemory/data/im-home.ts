import { authManager } from '#lib/managers/auth-manager.svelte.ts';
import { getAssetMediaUrl } from '#lib/utils.ts';
import {
  AssetMediaSize,
  AssetOrder,
  AssetVisibility,
  getAssetStatistics,
  getMyCalendarHeatmap,
  getTimeBucket,
  getTimeBuckets,
  type AssetResponseDto,
} from '@immich/sdk';

/** 首页只需要看，不需要编辑；这里是一帧照片的最小投影。 */
export type ImHomeAsset = {
  id: string;
  thumbnail: string;
  preview: string;
  isImage: boolean;
  isFavorite: boolean;
  fileCreatedAt: string;
  ratio: number;
};

export type ImHomeStats = {
  total: number;
  favorites: number;
};

export type ImHomePulse = {
  key: string;
  count: number;
};

const toHomeAsset = (asset: AssetResponseDto): ImHomeAsset => ({
  id: asset.id,
  thumbnail: getAssetMediaUrl({ id: asset.id, size: AssetMediaSize.Thumbnail, cacheKey: asset.thumbhash }),
  preview: getAssetMediaUrl({ id: asset.id, size: AssetMediaSize.Preview, cacheKey: asset.thumbhash }),
  isImage: asset.type === 'IMAGE',
  isFavorite: asset.isFavorite,
  fileCreatedAt: asset.fileCreatedAt,
  ratio:
    asset.exifInfo?.exifImageWidth && asset.exifInfo.exifImageHeight
      ? asset.exifInfo.exifImageWidth / asset.exifInfo.exifImageHeight
      : 1,
});

/**
最近的若干帧。时间线接口一次只给一个月，所以从最近的月份桶开始向前翻，
拿够数量就停；首页不需要完整时间线，也不需要分页游标。
*/
export async function loadRecentAssets(limit = 24): Promise<ImHomeAsset[]> {
  const buckets = await getTimeBuckets({
    ...authManager.params,
    order: AssetOrder.Desc,
    visibility: AssetVisibility.Timeline,
  });
  const assets: ImHomeAsset[] = [];

  for (const bucket of buckets) {
    if (assets.length >= limit) {
      break;
    }

    const response = await getTimeBucket({
      ...authManager.params,
      timeBucket: bucket.timeBucket,
      order: AssetOrder.Desc,
      visibility: AssetVisibility.Timeline,
    });

    for (let index = 0; index < response.id.length && assets.length < limit; index++) {
      assets.push({
        id: response.id[index],
        thumbnail: getAssetMediaUrl({
          id: response.id[index],
          size: AssetMediaSize.Thumbnail,
          cacheKey: response.thumbhash[index],
        }),
        preview: getAssetMediaUrl({
          id: response.id[index],
          size: AssetMediaSize.Preview,
          cacheKey: response.thumbhash[index],
        }),
        isImage: response.isImage[index],
        isFavorite: response.isFavorite[index],
        fileCreatedAt: response.fileCreatedAt[index],
        ratio: response.ratio[index] || 1,
      });
    }
  }

  return assets;
}

export async function loadHomeStats(): Promise<ImHomeStats> {
  const [all, favorites] = await Promise.all([getAssetStatistics({}), getAssetStatistics({ isFavorite: true })]);

  return { total: all.total, favorites: favorites.total };
}

/**
最近七天的上传量。首页只取了 36 张照片，用它统计会把繁忙的一天截断，
所以改走日历热力图接口拿准确计数。
*/
export async function loadWeekPulse(): Promise<ImHomePulse[]> {
  const today = new Date();
  const start = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), today.getUTCDate() - 6));
  const iso = (date: Date) => date.toISOString().slice(0, 10);
  const response = await getMyCalendarHeatmap({ $from: iso(start), to: iso(today) });
  const counts = new Map(response.series.map((entry) => [entry.date.slice(0, 10), entry.count]));

  return Array.from({ length: 7 }, (_, index) => {
    const date = new Date(start);
    date.setUTCDate(start.getUTCDate() + index);
    const key = iso(date);
    return { key, count: counts.get(key) ?? 0 };
  });
}

export { toHomeAsset };
