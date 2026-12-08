// iMemory：地点的本地化名称与「足迹」聚合。
//
// immich 的反向地理编码把 GeoNames `cities500` 的 `name`（罗马字 / 拼音）写进照片的城市字段，而且粒度是
// 人口 500 以上的任何地点（东京的各个区、四川的各个镇）。这里不改照片里存的值（官方 App 仍然读它），
// 只在 iMemory 的界面上：
// - 把每个城市名换成中 / 日文（对照表 server/imemory/place-names.json.gz，由 tool/imemory_place_names.py 从
//   GeoNames alternateNamesV2 生成）；
// - 把足迹聚合到「城市」一级：日本按都道府县（admin1），中国按地级市（admin2，直辖市在 admin2 下只有自己），
//   其他国家保持原来的地点。
//
// 城市名 → geodata 地点：同名地点很多（四川、浙江各有一个 Nanxi），按这组照片的平均坐标找最近、且一级行政区
// 与照片记录一致的那一条（MapRepository.matchImemoryPlaces，先在 100 km 内找，找不到再放宽到全表）。
// 照片在汇总时除了按城市名，还按半度经纬格分组，同省里两个同名地点（广东的两个 Longtan）各自匹配、各归各的地级市。
// 找不到对应地点时退回原名、不做聚合。
import { Injectable } from '@nestjs/common';
import { AuthDto } from 'src/dtos/auth.dto.js';
import {
  ImemoryFootprintQueryDto,
  ImemoryFootprintRegionDto,
  ImemoryFootprintResponseDto,
  ImemoryPlaceNameDto,
} from 'src/dtos/imemory-place.dto.js';
import type { ImemoryCityCluster, ImemoryMatchedPlace, ImemoryPlaceNames } from 'src/repositories/map.repository.js';
import { BaseService } from 'src/services/base.service.js';
import { getMyPartnerIds } from 'src/utils/asset.util.js';

export type ImemoryNameLanguage = 'zh' | 'ja';

/** 界面语言 → 对照表里的语言；其他语言（含英文）保留原名。 */
export const imemoryNameLanguage = (language?: string): ImemoryNameLanguage | null => {
  const code = language?.toLowerCase().replaceAll('_', '-') ?? '';
  if (code.startsWith('zh')) {
    return 'zh';
  }
  if (code.startsWith('ja')) {
    return 'ja';
  }
  return null;
};

type Region = { key: string; name: string };

/** 这个城市在足迹里归到哪一块：日本 → 都道府县，中国 → 地级市，其他 → 地点本身。 */
export const imemoryRegionOf = (
  city: string,
  place: ImemoryMatchedPlace | undefined,
  names: Record<string, string> | null,
): Region => {
  const localized = (key: string, fallback: string) => names?.[key] ?? fallback;
  if (place?.countryCode === 'JP' && place.admin1Code) {
    const key = `JP.${place.admin1Code}`;
    return { key, name: localized(key, place.admin1Name ?? city) };
  }
  if (place?.countryCode === 'CN' && place.admin1Code && place.admin2Code) {
    const key = `CN.${place.admin1Code}.${place.admin2Code}`;
    return { key, name: localized(key, place.admin2Name ?? city) };
  }
  if (place) {
    return { key: `place:${place.id}`, name: localized(String(place.id), city) };
  }
  return { key: `city:${city}`, name: city };
};

/** 一个城市的显示名：对照表里有就用，没有保留原名。 */
const cityName = (city: string, place: ImemoryMatchedPlace | undefined, names: Record<string, string> | null) =>
  (place && names?.[String(place.id)]) || city;

// 把「本人的」城市汇总聚合成足迹区域，再给地点列表里的每个城市（含时间线伙伴的）一个显示名。
// 纯函数，便于单元测试。
export const buildImemoryFootprint = (
  ownerId: string,
  clusters: ImemoryCityCluster[],
  matches: Map<number, ImemoryMatchedPlace>,
  placeNames: ImemoryPlaceNames,
  language: ImemoryNameLanguage | null,
): ImemoryFootprintResponseDto => {
  const names = language ? placeNames[language] : null;
  const regions = new Map<
    string,
    {
      name: string;
      latSum: number;
      lonSum: number;
      count: number;
      firstSeen: Date;
      places: Map<string, { name: string; count: number; best: number }>;
    }
  >();
  // 同一个城市名可能对应多个地点（港区的 Minato 与和歌山的 Minato）。地点列表按原名分组，用张数最多的那个译名；
  // 足迹区域里的成员各用自己匹配到的译名（区域本身已经按匹配结果分开）。
  const listNames = new Map<string, { name: string; count: number }>();

  for (const [index, cluster] of clusters.entries()) {
    const place = matches.get(index);
    const display = cityName(cluster.city, place, names);
    const known = listNames.get(cluster.city);
    if (!known || cluster.count > known.count) {
      listNames.set(cluster.city, { name: display, count: cluster.count });
    }
    if (cluster.ownerId !== ownerId) {
      continue;
    }

    const region = imemoryRegionOf(cluster.city, place, names);
    const entry = regions.get(region.key) ?? {
      name: region.name,
      latSum: 0,
      lonSum: 0,
      count: 0,
      firstSeen: cluster.firstSeen,
      places: new Map<string, { name: string; count: number; best: number }>(),
    };
    entry.latSum += cluster.latitude * cluster.count;
    entry.lonSum += cluster.longitude * cluster.count;
    entry.count += cluster.count;
    if (cluster.firstSeen < entry.firstSeen) {
      entry.firstSeen = cluster.firstSeen;
    }
    // 同一地点的照片可能按坐标分成几组（见 getImemoryCityClusters），合并时取张数最多那组的译名。
    const member = entry.places.get(cluster.city) ?? { name: display, count: 0, best: 0 };
    member.count += cluster.count;
    if (cluster.count > member.best) {
      member.best = cluster.count;
      member.name = display;
    }
    entry.places.set(cluster.city, member);
    regions.set(region.key, entry);
  }

  const result: ImemoryFootprintRegionDto[] = [...regions]
    .map(([key, entry]) => ({
      key,
      name: entry.name,
      latitude: entry.latSum / entry.count,
      longitude: entry.lonSum / entry.count,
      count: entry.count,
      firstSeen: new Date(entry.firstSeen).toISOString(),
      places: [...entry.places]
        .map(([city, member]) => ({ city, name: member.name, count: member.count }))
        .sort((a, b) => b.count - a.count || a.city.localeCompare(b.city)),
    }))
    .sort((a, b) => a.firstSeen.localeCompare(b.firstSeen) || a.key.localeCompare(b.key));

  const places: ImemoryPlaceNameDto[] = [...listNames]
    .map(([city, { name }]) => ({ city, name }))
    .sort((a, b) => a.city.localeCompare(b.city));

  return { regions: result, places };
};

@Injectable()
export class ImemoryPlaceService extends BaseService {
  async getFootprint(auth: AuthDto, dto: ImemoryFootprintQueryDto): Promise<ImemoryFootprintResponseDto> {
    // 足迹只算本人；地点列表的显示名要覆盖网页端地点列表的范围（本人 + 加入时间线的伙伴）。
    const partnerIds = await getMyPartnerIds({
      userId: auth.user.id,
      repository: this.partnerRepository,
      timelineEnabled: true,
    });
    const clusters = await this.mapRepository.getImemoryCityClusters([auth.user.id, ...partnerIds]);
    const matched = await this.mapRepository.matchImemoryPlaces(clusters);
    const matches = new Map(matched.map((place) => [place.index, place]));
    return buildImemoryFootprint(
      auth.user.id,
      clusters,
      matches,
      this.mapRepository.getImemoryPlaceNames(),
      imemoryNameLanguage(dto.language),
    );
  }
}
