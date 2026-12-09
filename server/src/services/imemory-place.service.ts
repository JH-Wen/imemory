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
// 城市名 → geodata 地点：同名地点很多（四川、浙江各有一个 Nanxi，广东佛山、江门各有一个 Hecheng），
// 所以照片先按约 5 km 的小格分组，每格按自己的平均坐标找 100 km 内同名、且一级行政区与照片记录一致的最近地点，
// 再按匹配到的地点汇总（MapRepository.getImemoryPlaceClusters；100 km 内找不到时放宽到全表）。
// 一个城市名因此可能对应几组（各自匹配到不同地点）。找不到对应地点时退回原名、不做聚合。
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

// 一个原名下各译名的照片数（同名的几个地点译名可能不同），显示时取总数最多的那个。
type NameTally = { count: number; names: Map<string, number> };

const tally = (into: Map<string, NameTally>, city: string, name: string, count: number) => {
  const entry = into.get(city) ?? { count: 0, names: new Map<string, number>() };
  entry.count += count;
  entry.names.set(name, (entry.names.get(name) ?? 0) + count);
  into.set(city, entry);
};

const topName = ({ names }: NameTally) => {
  let best = '';
  let most = -1;
  for (const [name, count] of names) {
    if (!(count > most || (count === most && name < best))) {
      continue;
    }

    best = name;
    most = count;
  }
  return best;
};

// 一个原名在各区域里的照片数与译名（同名的几个地点可能属于不同区域、译名也不同）。地点列表先取照片最多的区域，
// 再取这个区域里照片最多的译名，区域和译名一定出自同一批地点，不会把东京的译名配上爱知的区域。
type RegionTally = Map<string, { name: string; tally: NameTally }>;

const tallyRegion = (into: Map<string, RegionTally>, city: string, region: Region, display: string, count: number) => {
  const regions = into.get(city) ?? new Map<string, { name: string; tally: NameTally }>();
  const entry = regions.get(region.key) ?? { name: region.name, tally: { count: 0, names: new Map<string, number>() } };
  entry.tally.count += count;
  entry.tally.names.set(display, (entry.tally.names.get(display) ?? 0) + count);
  regions.set(region.key, entry);
  into.set(city, regions);
};

const topRegion = (regions: RegionTally) => {
  let best: { key: string; name: string; tally: NameTally } | undefined;
  for (const [key, { name, tally: counted }] of regions) {
    if (best && !(counted.count > best.tally.count || (counted.count === best.tally.count && key < best.key))) {
      continue;
    }

    best = { key, name, tally: counted };
  }
  return best!;
};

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
      places: Map<string, NameTally>;
    }
  >();
  // 同一个城市名可能对应多个地点（港区的 Minato 与和歌山的 Minato）。地点列表按原名分组，用照片总数最多的那个译名；
  // 足迹区域里的成员各用自己匹配到的译名（区域本身已经按匹配结果分开）。
  // 地点列表还按区域分组（同一个都道府县 / 地级市的放在一起），区域的规则与足迹一致、也含伙伴的城市。
  const listRegions = new Map<string, RegionTally>();

  for (const [index, cluster] of clusters.entries()) {
    const place = matches.get(index);
    const display = cityName(cluster.city, place, names);
    const region = imemoryRegionOf(cluster.city, place, names);
    tallyRegion(listRegions, cluster.city, region, display, cluster.count);
    if (cluster.ownerId !== ownerId) {
      continue;
    }

    const entry = regions.get(region.key) ?? {
      name: region.name,
      latSum: 0,
      lonSum: 0,
      count: 0,
      firstSeen: cluster.firstSeen,
      places: new Map<string, NameTally>(),
    };
    entry.latSum += cluster.latitude * cluster.count;
    entry.lonSum += cluster.longitude * cluster.count;
    entry.count += cluster.count;
    if (cluster.firstSeen < entry.firstSeen) {
      entry.firstSeen = cluster.firstSeen;
    }
    tally(entry.places, cluster.city, display, cluster.count);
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
        .map(([city, member]) => ({ city, name: topName(member), count: member.count }))
        .sort((a, b) => b.count - a.count || a.city.localeCompare(b.city)),
    }))
    .sort((a, b) => a.firstSeen.localeCompare(b.firstSeen) || a.key.localeCompare(b.key));

  const places: ImemoryPlaceNameDto[] = [...listRegions]
    .map(([city, regionsOfCity]) => {
      const region = topRegion(regionsOfCity);
      return { city, name: topName(region.tally), regionKey: region.key, regionName: region.name };
    })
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
    const { clusters, matches: matched } = await this.mapRepository.getImemoryPlaceClusters([
      auth.user.id,
      ...partnerIds,
    ]);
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
