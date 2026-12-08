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
      { city: 'Nanxi', name: '南溪' },
      { city: 'Tokyo', name: '东京' },
    ]);
  });

  it('keeps original names for unsupported languages', () => {
    const result = buildImemoryFootprint('me', [cluster({})], new Map([[0, place({})]]), names, null);
    expect(result.regions[0].name).toBe('Tokyo');
    expect(result.places).toEqual([{ city: 'Tokyo', name: 'Tokyo' }]);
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
    mocks.map.getImemoryCityClusters.mockResolvedValue([cluster({ ownerId: auth.user.id })]);
    mocks.map.matchImemoryPlaces.mockResolvedValue([place({ index: 0 })]);
    mocks.map.getImemoryPlaceNames.mockReturnValue(names);

    const result = await sut.getFootprint(auth, { language: 'ja' });

    expect(mocks.map.getImemoryCityClusters).toHaveBeenCalledWith([auth.user.id, partner.sharedById]);
    expect(result.regions[0]).toMatchObject({ key: 'JP.40', name: '東京都', count: 10 });
    expect(result.places).toEqual([{ city: 'Tokyo', name: '東京' }]);
  });
});
