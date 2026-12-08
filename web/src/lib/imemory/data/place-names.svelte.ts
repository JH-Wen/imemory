// 地点的显示名与所属区域（照片里记录的城市名 → 按界面语言本地化的名字 / 都道府县、地级市），
// 由足迹组件从服务端取到后写入，地点列表、地点搜索与「按地区分组」读它。取不到时为空，各处显示原名、不分组。
export type PlaceRegion = { key: string; name: string };

class ImPlaceNames {
  #names = $state(new Map<string, string>());
  #regions = $state(new Map<string, PlaceRegion>());

  set(entries: Array<{ city: string; name: string; regionKey?: string; regionName?: string }>) {
    this.#names = new Map(entries.map(({ city, name }) => [city, name]));
    this.#regions = new Map(
      entries.flatMap(({ city, regionKey, regionName }) =>
        regionKey && regionName ? [[city, { key: regionKey, name: regionName }] as const] : [],
      ),
    );
  }

  label(city: string | null | undefined): string {
    if (!city) {
      return '';
    }
    return this.#names.get(city) ?? city;
  }

  region(city: string | null | undefined): PlaceRegion | undefined {
    return city ? this.#regions.get(city) : undefined;
  }
}

export const imPlaceNames = new ImPlaceNames();
