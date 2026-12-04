import { authManager } from '#lib/managers/auth-manager.svelte.ts';
import { getAssetMediaUrl } from '#lib/utils.ts';
import {
  AssetMediaSize,
  AssetOrder,
  getAssetStatistics,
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
  const buckets = await getTimeBuckets({ ...authManager.params, order: AssetOrder.Desc });
  const assets: ImHomeAsset[] = [];

  for (const bucket of buckets) {
    if (assets.length >= limit) {
      break;
    }

    const response = await getTimeBucket({
      ...authManager.params,
      timeBucket: bucket.timeBucket,
      order: AssetOrder.Desc,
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

export { toHomeAsset };
