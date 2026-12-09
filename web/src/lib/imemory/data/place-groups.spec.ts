import { ALL_PLACES_GROUP, OTHER_PLACES_GROUP, groupPlacesByRegion } from '#lib/imemory/data/place-groups.ts';

type Place = { city: string; region?: { key: string; name: string } };
const place = (city: string, key?: string, name?: string): Place => ({
  city,
  region: key ? { key, name: name ?? key } : undefined,
});
const labels = { all: '地点', others: '其他地方' };
const shape = (places: Place[]) =>
  groupPlacesByRegion(places, (p) => p.region, labels).map((g) => [
    g.id,
    g.name,
    g.places.map((p) => p.city).join(','),
  ]);

describe('groupPlacesByRegion', () => {
  it('同一区域放在一组，组按地点数从多到少，单张卡的区域收进「其他地方」', () => {
    const places = [
      place('Aizu-Wakamatsu', 'JP.08', '福岛县'),
      place('Minato', 'JP.40', '东京都'),
      place('Atsugi', 'JP.19', '神奈川县'),
      place('Kanda', 'JP.40', '东京都'),
      place('Kitakata', 'JP.08', '福岛县'),
      place('Shinjuku', 'JP.40', '东京都'),
      place('Atlantis'),
    ];
    expect(shape(places)).toEqual([
      ['JP.40', '东京都', 'Minato,Kanda,Shinjuku'],
      ['JP.08', '福岛县', 'Aizu-Wakamatsu,Kitakata'],
      [OTHER_PLACES_GROUP, '其他地方', 'Atsugi,Atlantis'],
    ]);
  });

  it('凑不出两个地点的区域、或离线没有区域时整面墙一组，组 id 不随语言变', () => {
    // 回归：曾用翻译后的「地点」当 id，折叠后切换语言，这一组又自己展开了。
    expect(shape([place('a', 'A'), place('b', 'B')])).toEqual([[ALL_PLACES_GROUP, '地点', 'a,b']]);
    expect(shape([place('a'), place('b')])).toEqual([[ALL_PLACES_GROUP, '地点', 'a,b']]);
  });
});
