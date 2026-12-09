import type { ImemoryCityCluster, ImemoryMatchedPlace } from 'src/repositories/map.repository.js';
import {
  ImemoryPlaceService,
  buildImemoryFootprint,
  imemoryNameLanguage,
  imemoryRegionOf,
} from 'src/services/imemory-place.service.js';
import { AuthFactory } from 'test/factories/auth.factory.js';
import { PartnerFactory } from 'test/factories/partner.factory.js';
import { getForPartner } from 'test/mappers.js';
import { ServiceMocks, newTestService } from 'test/utils.js';

const names = {
  zh: { 'JP.40': '东京都', 'CN.32.5115': '宜宾', '1850147': '东京', '1799686': '南溪', '2988507': '巴黎' },
  ja: { 'JP.40': '東京都', 'CN.32.5115': '宜宾', '1850147': '東京', '1799686': '南溪', '2988507': 'パリ' },
};

const cluster = (overrides: Partial<ImemoryCityCluster>): ImemoryCityCluster => ({
  ownerId: 'me',
  city: 'Tokyo',
  state: 'Tokyo',
  country: 'Japan',
  latitude: 35.68,
  longitude: 139.69,
  count: 10,
  firstSeen: new Date('2020-01-01T00:00:00.000Z'),
  ...overrides,
});

const place = (overrides: Partial<ImemoryMatchedPlace>): ImemoryMatchedPlace => ({
  index: 0,
  id: 1_850_147,
  countryCode: 'JP',
  admin1Code: '40',
  admin2Code: null,
  admin1Name: 'Tokyo',
  admin2Name: null,
  ...overrides,
});

describe('imemoryNameLanguage', () => {
  it('maps Chinese and Japanese locales and keeps others original', () => {
    expect(imemoryNameLanguage('zh-CN')).toBe('zh');
    expect(imemoryNameLanguage('zh_Hans')).toBe('zh');
    expect(imemoryNameLanguage('ja')).toBe('ja');
    expect(imemoryNameLanguage('en-US')).toBeNull();
    expect(imemoryNameLanguage()).toBeNull();
  });
});

describe('imemoryRegionOf', () => {
  it('groups Japan by prefecture', () => {
    expect(imemoryRegionOf('Minato', place({ id: 1 }), names.zh)).toEqual({ key: 'JP.40', name: '东京都' });
  });

  it('groups China by prefecture-level city, including municipalities', () => {
    const nanxi = place({
      id: 1_799_686,
      countryCode: 'CN',
      admin1Code: '32',
      admin2Code: '5115',
      admin2Name: 'Yibin Shi',
    });
    expect(imemoryRegionOf('Nanxi', nanxi, names.zh)).toEqual({ key: 'CN.32.5115', name: '宜宾' });
  });

  it('keeps other countries as the place itself, localized when possible', () => {
    const paris = place({ id: 2_988_507, countryCode: 'FR', admin1Code: '11', admin1Name: 'Île-de-France' });
    expect(imemoryRegionOf('Paris', paris, names.ja)).toEqual({ key: 'place:2988507', name: 'パリ' });
  });

  it('falls back to English admin names without a translation, and to the raw city without a match', () => {
    expect(imemoryRegionOf('Minato', place({}), null)).toEqual({ key: 'JP.40', name: 'Tokyo' });
    const noAdmin2 = place({ countryCode: 'CN', admin1Code: '32', admin2Code: null });
    expect(imemoryRegionOf('Somewhere', noAdmin2, names.zh)).toEqual({ key: 'place:1850147', name: '东京' });
    expect(imemoryRegionOf('Nowhere', undefined, names.zh)).toEqual({ key: 'city:Nowhere', name: 'Nowhere' });
  });
});

describe('buildImemoryFootprint', () => {
  it('merges wards into the prefecture with weighted coordinates, total count and earliest date', () => {
    const clusters = [
      cluster({ city: 'Minato', latitude: 35.6, longitude: 139.7, count: 30, firstSeen: new Date('2021-05-01') }),
      cluster({ city: 'Kanda', latitude: 35.7, longitude: 139.8, count: 10, firstSeen: new Date('2019-03-01') }),
    ];
    const matches = new Map([
      [0, place({ index: 0, id: 1 })],
      [1, place({ index: 1, id: 2 })],
    ]);

    const { regions } = buildImemoryFootprint('me', clusters, matches, names, 'zh');

    expect(regions).toHaveLength(1);
    expect(regions[0]).toMatchObject({ key: 'JP.40', name: '东京都', count: 40 });
    expect(regions[0].latitude).toBeCloseTo((35.6 * 30 + 35.7 * 10) / 40);
    expect(regions[0].firstSeen).toBe(new Date('2019-03-01').toISOString());
    expect(regions[0].places.map((p) => p.city)).toEqual(['Minato', 'Kanda']);
  });

  it('only counts own assets in the footprint but names every city in the places list', () => {
    const clusters = [
      cluster({ city: 'Tokyo', count: 5 }),
      cluster({ ownerId: 'partner', city: 'Nanxi', state: 'Sichuan', country: 'China', count: 7 }),
    ];
    const matches = new Map([
      [0, place({ index: 0 })],
      [1, place({ index: 1, id: 1_799_686, countryCode: 'CN', admin1Code: '32', admin2Code: '5115' })],
    ]);

    const result = buildImemoryFootprint('me', clusters, matches, names, 'zh');

    expect(result.regions.map((r) => r.key)).toEqual(['JP.40']);
    expect(result.places).toEqual([
      { city: 'Nanxi', name: '南溪', regionKey: 'CN.32.5115', regionName: '宜宾' },
      { city: 'Tokyo', name: '东京', regionKey: 'JP.40', regionName: '东京都' },
    ]);
  });

  it('splits same-named places of one province into their own prefecture-level cities', () => {
    const names2 = { zh: { 'CN.30.4413': '惠州', 'CN.30.4452': '揭阳', '11': '龙潭', '12': '龙潭' }, ja: {} };
    const clusters = [
      cluster({ city: 'Longtan', state: 'Guangdong', country: 'China', count: 4, latitude: 23.1, longitude: 114.4 }),
      cluster({ city: 'Longtan', state: 'Guangdong', country: 'China', count: 6, latitude: 23.5, longitude: 116.3 }),
    ];
    const matches = new Map([
      [0, place({ index: 0, id: 11, countryCode: 'CN', admin1Code: '30', admin2Code: '4413' })],
      [1, place({ index: 1, id: 12, countryCode: 'CN', admin1Code: '30', admin2Code: '4452' })],
    ]);

    const { regions } = buildImemoryFootprint('me', clusters, matches, names2, 'zh');

    expect(regions.map((r) => [r.name, r.count])).toEqual([
      ['惠州', 4],
      ['揭阳', 6],
    ]);
  });

  it('names region members by their own match, not by a same-named place of a partner', () => {
    const clusters = [
      cluster({ city: 'Minato', count: 3 }),
      cluster({ ownerId: 'partner', city: 'Minato', state: 'Wakayama', count: 50 }),
    ];
    const zh = { zh: { ...names.zh, '21': '港区', '22': '湊' }, ja: {} };
    const matches = new Map([
      [0, place({ index: 0, id: 21 })],
      [1, place({ index: 1, id: 22, admin1Code: '43', admin1Name: 'Wakayama' })],
    ]);

    const result = buildImemoryFootprint('me', clusters, matches, zh, 'zh');

    expect(result.regions[0].places).toEqual([{ city: 'Minato', name: '港区', count: 3 }]);
    expect(result.places).toEqual([{ city: 'Minato', name: '湊', regionKey: 'JP.43', regionName: 'Wakayama' }]);
  });

  it('names a place in the list by the translation with the most photos in total', () => {
    const zh = { zh: { '31': '甲', '32': '乙' }, ja: {} };
    const clusters = [
      cluster({ city: 'Same', count: 6 }),
      cluster({ city: 'Same', count: 6, latitude: 36 }),
      cluster({ ownerId: 'partner', city: 'Same', count: 10, state: 'Other' }),
    ];
    const matches = new Map([
      [0, place({ index: 0, id: 31 })],
      [1, place({ index: 1, id: 31 })],
      [2, place({ index: 2, id: 32, admin1Code: '01' })],
    ]);

    const result = buildImemoryFootprint('me', clusters, matches, zh, 'zh');

    expect(result.places).toEqual([{ city: 'Same', name: '甲', regionKey: 'JP.40', regionName: 'Tokyo' }]);
    expect(result.regions[0].places).toEqual([{ city: 'Same', name: '甲', count: 12 }]);
  });

  it('takes the list name from the region it is grouped into, even when the counts tie', () => {
    // 回归：译名与区域曾分别计票、平票时各按自己的顺序挑，东京的译名配上了爱知的区域。
    const tie = { zh: { 'JP.01': '爱知县', 'JP.40': '东京都', '41': 'Alpha', '42': 'Beta' }, ja: {} };
    const clusters = [cluster({ city: 'Same', count: 5 }), cluster({ city: 'Same', count: 5, state: 'Aichi' })];
    const matches = new Map([
      [0, place({ index: 0, id: 41 })],
      [1, place({ index: 1, id: 42, admin1Code: '01', admin1Name: 'Aichi' })],
    ]);

    const { places } = buildImemoryFootprint('me', clusters, matches, tie, 'zh');

    expect(places).toEqual([{ city: 'Same', name: 'Beta', regionKey: 'JP.01', regionName: '爱知县' }]);
  });

  it('keeps original names for unsupported languages', () => {
    const result = buildImemoryFootprint('me', [cluster({})], new Map([[0, place({})]]), names, null);
    expect(result.regions[0].name).toBe('Tokyo');
    expect(result.places).toEqual([{ city: 'Tokyo', name: 'Tokyo', regionKey: 'JP.40', regionName: 'Tokyo' }]);
  });

  it('groups the places list by region, falling back to the city itself without a match', () => {
    const clusters = [
      cluster({ city: 'Minato', count: 3 }),
      cluster({ city: 'Kanda', count: 2 }),
      cluster({ ownerId: 'partner', city: 'Paris', state: 'Ile-de-France', country: 'France', count: 4 }),
      cluster({ city: 'Atlantis', state: null, country: null, count: 1 }),
    ];
    const matches = new Map([
      [0, place({ index: 0, id: 1 })],
      [1, place({ index: 1, id: 2 })],
      [2, place({ index: 2, id: 2_988_507, countryCode: 'FR', admin1Code: '11', admin1Name: 'Ile-de-France' })],
    ]);

    const { places } = buildImemoryFootprint('me', clusters, matches, names, 'zh');

    expect(places.map((p) => [p.city, p.regionKey, p.regionName])).toEqual([
      ['Atlantis', 'city:Atlantis', 'Atlantis'],
      ['Kanda', 'JP.40', '东京都'],
      ['Minato', 'JP.40', '东京都'],
      ['Paris', 'place:2988507', '巴黎'],
    ]);
  });

  it('orders regions by their first visit', () => {
    const clusters = [
      cluster({ city: 'Paris', count: 1, firstSeen: new Date('2023-01-01') }),
      cluster({ city: 'Tokyo', count: 1, firstSeen: new Date('2018-01-01') }),
    ];
    const matches = new Map([
      [0, place({ index: 0, id: 2_988_507, countryCode: 'FR', admin1Code: '11' })],
      [1, place({ index: 1 })],
    ]);
    const { regions } = buildImemoryFootprint('me', clusters, matches, names, 'zh');
    expect(regions.map((r) => r.name)).toEqual(['东京都', '巴黎']);
  });
});

describe(ImemoryPlaceService.name, () => {
  let sut: ImemoryPlaceService;
  let mocks: ServiceMocks;

  beforeEach(() => {
    ({ sut, mocks } = newTestService(ImemoryPlaceService));
  });

  it('queries own and timeline partner assets and localizes with the requested language', async () => {
    const auth = AuthFactory.create();
    const partner = PartnerFactory.create({ sharedWithId: auth.user.id });
    mocks.partner.getAll.mockResolvedValue([getForPartner(partner)]);
    mocks.map.getImemoryPlaceClusters.mockResolvedValue({
      clusters: [cluster({ ownerId: auth.user.id })],
      matches: [place({ index: 0 })],
    });
    mocks.map.getImemoryPlaceNames.mockReturnValue(names);

    const result = await sut.getFootprint(auth, { language: 'ja' });

    expect(mocks.map.getImemoryPlaceClusters).toHaveBeenCalledWith([auth.user.id, partner.sharedById]);
    expect(result.regions[0]).toMatchObject({ key: 'JP.40', name: '東京都', count: 10 });
    expect(result.places).toEqual([{ city: 'Tokyo', name: '東京', regionKey: 'JP.40', regionName: '東京都' }]);
  });
});
