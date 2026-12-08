// 地点的显示名（照片里记录的城市名 → 按界面语言本地化的名字），由足迹组件从服务端取到后写入，
// 地点列表与地点搜索读它。取不到时为空，各处显示原名。
class ImPlaceNames {
  #names = $state(new Map<string, string>());

  set(entries: Array<{ city: string; name: string }>) {
    this.#names = new Map(entries.map(({ city, name }) => [city, name]));
  }

  label(city: string | null | undefined): string {
    if (!city) {
      return '';
    }
    return this.#names.get(city) ?? city;
  }
}

export const imPlaceNames = new ImPlaceNames();
