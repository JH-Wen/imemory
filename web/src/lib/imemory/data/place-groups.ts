// 地点墙「按地区分组」（与移动端 lib/imemory/pages/places/im_places_page.dart 的 imGroupPlaces 同一套规则）：
// 同一区域（东京都的各个区）的放在一组，组按地点数从多到少排；只有一个地点的区域都收进最后的「其他地方」，
// 免得满屏都是只有一张卡的小组。没有一个区域凑得出两个地点时（包括离线、取不到区域时）整面墙一组。组内保持原顺序。
import type { PlaceRegion } from '#lib/imemory/data/place-names.svelte.ts';

export type PlaceGroup<T> = { id: string; name: string; places: T[] };

export const OTHER_PLACES_GROUP = 'imemory:other-places';
// 不分组时整面墙一组：固定 id，折叠状态不随界面语言变。
export const ALL_PLACES_GROUP = 'imemory:all-places';

export function groupPlacesByRegion<T>(
  places: T[],
  regionOf: (place: T) => PlaceRegion | undefined,
  labels: { all: string; others: string },
): PlaceGroup<T>[] {
  const groups = new Map<string, PlaceGroup<T>>();
  const rest = new Set<T>();
  for (const place of places) {
    const region = regionOf(place);
    if (!region) {
      rest.add(place);
      continue;
    }
    const group = groups.get(region.key) ?? { id: region.key, name: region.name, places: [] };
    group.places.push(place);
    groups.set(region.key, group);
  }
  const sections: PlaceGroup<T>[] = [];
  for (const group of groups.values()) {
    if (group.places.length < 2) {
      for (const place of group.places) {
        rest.add(place);
      }
      continue;
    }
    sections.push(group);
  }
  if (sections.length === 0) {
    return [{ id: ALL_PLACES_GROUP, name: labels.all, places }];
  }
  sections.sort((a, b) => b.places.length - a.places.length || a.name.localeCompare(b.name));
  if (rest.size > 0) {
    sections.push({ id: OTHER_PLACES_GROUP, name: labels.others, places: places.filter((place) => rest.has(place)) });
  }
  return sections;
}
