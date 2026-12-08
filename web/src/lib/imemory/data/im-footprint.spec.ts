import {
  FOOTPRINT_MAX_CITIES,
  NODE,
  NODE_TOP,
  ORDER_TOLERANCE,
  compactCount,
  footprintPlan,
  footprintSound,
  footprintStops,
  footprintWeight,
  nodeWidth,
  type FootprintCity,
} from '#lib/imemory/data/im-footprint.ts';

const city = (name: string, latitude: number, longitude: number, count = 1, firstSeen = 0): FootprintCity => ({
  key: name,
  places: [{ city: name, name, count }],
  name,
  latitude,
  longitude,
  count,
  firstSeen,
});

// 用「每个字符按字号的 0.6 倍」近似浏览器的测量。
const measure = (text: string, _weight: number, px: number) => text.length * px * 0.6;

/** 互不重叠、不出画布，任意两地南北 / 东西的先后与真实一致（差得很少的不计）。 */
const expectSound = (cities: FootprintCity[], width: number, base: number, widths: number[]) => {
  const { height, positions } = footprintPlan(cities, width, base, widths);
  expect(height).toBeGreaterThanOrEqual(base);
  expect(footprintSound(cities, positions, widths)).toBe(true);
  for (const [i, p] of positions.entries()) {
    expect(p.x - widths[i] / 2).toBeGreaterThanOrEqual(-0.5);
    expect(p.x + widths[i] / 2).toBeLessThanOrEqual(width + 0.5);
    expect(p.y - NODE_TOP).toBeGreaterThanOrEqual(0);
    expect(p.y - NODE_TOP + NODE.height).toBeLessThanOrEqual(height + 0.5);
  }
  for (let i = 0; i < cities.length; i++) {
    for (let j = 0; j < cities.length; j++) {
      if (cities[i].latitude - cities[j].latitude >= ORDER_TOLERANCE) {
        expect(positions[i].y, `${cities[i].name} 应不低于 ${cities[j].name}`).toBeLessThanOrEqual(positions[j].y);
      }
      if (cities[j].longitude - cities[i].longitude >= ORDER_TOLERANCE) {
        expect(positions[i].x, `${cities[i].name} 应在 ${cities[j].name} 西边`).toBeLessThan(positions[j].x);
      }
    }
  }
  return { height, positions };
};

describe('footprintPlan', () => {
  it('北在上、东在右', () => {
    const { positions } = footprintPlan([city('上海', 31.2, 121.4), city('札幌', 43, 141.3)], 600, 240);
    const [shanghai, sapporo] = positions;
    expect(sapporo.y).toBeLessThan(shanghai.y);
    expect(sapporo.x).toBeGreaterThan(shanghai.x);
  });

  it('回归：关东几个县 + 大阪 + 上海、景德镇，手机和网页宽度下方位都对', () => {
    // 曾经埼玉画到东京下面、福岛画到千叶下面：上海 / 景德镇把经度拉得很开，关东挤成一团后被推乱。
    const cities = [
      city('东京都', 35.68, 139.7, 1303),
      city('千叶县', 35.6, 140.1, 347),
      city('新潟县', 37, 138.8, 178),
      city('群马县', 36.6, 138.9, 184),
      city('福岛县', 37.5, 139.9, 327),
      city('大阪府', 34.69, 135.5, 324),
      city('埼玉县', 35.86, 139.65, 305),
      city('神奈川县', 35.44, 139.6, 279),
      city('上海市', 31.2, 121.5, 309),
      city('景德镇', 29.3, 117.2, 341),
    ];
    const widths = cities.map((c) => nodeWidth(c.name, c.count, measure));
    for (const [width, base] of [
      [300, 196],
      [330, 196],
      [640, 240],
    ]) {
      const { height, positions } = expectSound(cities, width, base, widths);
      const at = (name: string) => positions[cities.findIndex((c) => c.name === name)];
      expect(at('埼玉县').y).toBeLessThan(at('东京都').y);
      expect(at('神奈川县').y).toBeGreaterThan(at('东京都').y);
      expect(at('千叶县').x).toBeGreaterThan(at('东京都').x);
      expect(at('大阪府').x).toBeLessThan(at('东京都').x);
      expect(at('新潟县').y).toBeLessThan(at('埼玉县').y);
      expect(at('福岛县').y).toBeLessThan(at('千叶县').y);
      // 最多加一行：方位对了，画布也不至于拉得很长
      expect(height).toBeLessThanOrEqual(base + NODE.height);
    }
  });

  it('扎堆与分布全球的城市、窄屏长名字都互不重叠且方位对', () => {
    const kanto = [
      city('东京', 35.68, 139.69),
      city('千叶', 35.61, 140.12),
      city('横滨', 35.44, 139.64),
      city('埼玉', 35.86, 139.65),
      city('镰仓', 35.32, 139.55),
      city('大阪', 34.69, 135.5),
      city('京都', 35.01, 135.77),
      city('神户', 34.69, 135.2),
      city('奈良', 34.69, 135.8),
      city('巴黎', 48.86, 2.35),
    ];
    const world = [
      city('柏林', 52.52, 13.4),
      city('奈良', 34.69, 135.8),
      city('纽约', 40.71, -74.01),
      city('米兰', 45.46, 9.19),
      city('横滨', 35.44, 139.64),
      city('东京', 35.68, 139.69),
      city('伦敦', 51.51, -0.13),
      city('洛杉矶', 34.05, -118.24),
      city('西雅图', 47.61, -122.33),
      city('上海', 31.23, 121.47),
    ];
    for (const cities of [kanto, world]) {
      for (const [width, base, label] of [
        [350, 196, 78],
        [640, 240, 78],
        [275, 196, 140],
        [240, 196, 132],
      ]) {
        expectSound(
          cities,
          width,
          base,
          cities.map(() => label),
        );
      }
    }
  });

  it('同一个点的城市也能摆开', () => {
    const { positions } = footprintPlan([city('A', 10, 10), city('B', 10, 10)], 400, 240);
    const [a, b] = positions;
    expect(Number.isFinite(a.x) && Number.isFinite(b.y)).toBe(true);
    expect(Math.abs(a.x - b.x) >= NODE.width - 1 || Math.abs(a.y - b.y) >= NODE.height - 1).toBe(true);
  });

  it('回归：画布比两个标签还窄时不抛错，标签（必要时收窄）不出画布', () => {
    // 152 宽、两个 140 宽的标签：两个圆心都只能在 76，跨行的东西先后也放不下，曾在读横坐标时抛错；
    // 142 宽时标签比可用宽度还宽，曾越出右边界 4px。
    const cities = [city('A', 35, 139), city('B', 35.5, 140)];
    for (const width of [152, 142, 100]) {
      const { positions, widths } = footprintPlan(cities, width, 196, [140, 140]);
      for (const [i, p] of positions.entries()) {
        expect(Number.isFinite(p.x) && Number.isFinite(p.y)).toBe(true);
        expect(p.x - widths[i] / 2, String(width)).toBeGreaterThanOrEqual(5.5);
        expect(p.x + widths[i] / 2, String(width)).toBeLessThanOrEqual(width - 5.5);
      }
    }
  });

  it('回归：注定排不下的行数不会用光预算，后面排得下的行数照样找得到', () => {
    // 350×196、十个 100 宽标签：4 行搜满预算后，曾连 5 行的可行方案都没机会试，退成一城一行（466 高）。
    const cities = Array.from({ length: FOOTPRINT_MAX_CITIES }, (_, i) =>
      city(`c${i}`, 35 + 0.025 * i, 139 + 0.22 * i),
    );
    const widths = cities.map(() => 100);
    const { height } = expectSound(cities, 350, 196, widths);
    expect(height).toBeLessThanOrEqual(196 + NODE.height);
  });

  it('回归：一行明显只放得下一个时不白搜，很快算完', () => {
    // 275 宽、十个 132 宽的标签：每行只能放一个。曾在注定无解的行数上搜满预算，单次 24–34ms。
    const cities = Array.from({ length: FOOTPRINT_MAX_CITIES }, (_, i) => city(`c${i}`, 35 + i * 0.005, 139 + i * 0.3));
    const widths = cities.map(() => 132);
    footprintPlan(cities, 275, 196, widths);
    const started = performance.now();
    for (let k = 0; k < 20; k++) {
      footprintPlan(cities, 275, 196, widths);
    }
    expect((performance.now() - started) / 20).toBeLessThan(5);
    expectSound(cities, 275, 196, widths);
  });

  it('放得下时保持默认高度', () => {
    const cities = [city('上海', 31.2, 121.4), city('札幌', 43, 141.3), city('大阪', 34.69, 135.5)];
    expect(footprintPlan(cities, 350, 196).height).toBe(196);
  });

  it('十座城市叠在一点上也很快算完', () => {
    const cities = Array.from({ length: FOOTPRINT_MAX_CITIES }, (_, i) => city(`c${i}`, 35, 139));
    const started = performance.now();
    expectSound(
      cities,
      240,
      196,
      cities.map(() => 90),
    );
    expect(performance.now() - started).toBeLessThan(1000);
  });
});

describe('节点宽度', () => {
  it('短名字不占多余地方，长的罗马字地名放得下但有上限', () => {
    expect(nodeWidth('东京', 1303, measure)).toBe(56);
    expect(nodeWidth('Aizu-Wakamatsu', 327, measure)).toBeGreaterThan(NODE.width);
    expect(nodeWidth('A very very long romanized place name', 1, measure)).toBe(140);
  });

  it('按各自宽度摆放时互不重叠、方位对且不出画布', () => {
    const cities = [
      city('Aizu-Wakamatsu', 37.49, 139.93, 327),
      city('东京都', 35.68, 139.69, 1303),
      city('埼玉县', 35.86, 139.65, 304),
      city('神奈川县', 35.44, 139.64, 279),
      city('千叶县', 35.61, 140.12, 347),
      city('Kanda-awajichō', 35.69, 139.77, 12),
    ];
    expectSound(
      cities,
      350,
      240,
      cities.map((c) => nodeWidth(c.name, c.count, measure)),
    );
  });
});

describe('规模与数字', () => {
  it('超过上限时保留照片多的城市，顺序仍按到访先后', () => {
    const cities = Array.from({ length: FOOTPRINT_MAX_CITIES + 3 }, (_, i) => city(`c${i}`, i, i, i, i));
    const stops = footprintStops(cities);
    expect(stops).toHaveLength(FOOTPRINT_MAX_CITIES);
    expect(stops[0].name).toBe('c3');
  });

  it('规模权重按在场城市的最少到最多归一', () => {
    const stops = [city('a', 0, 0, 95), city('b', 0, 0, 412), city('c', 0, 0, 1840)];
    expect(footprintWeight(95, stops)).toBe(0);
    expect(footprintWeight(1840, stops)).toBe(1);
    expect(footprintWeight(5, [city('x', 0, 0, 5), city('y', 0, 0, 5)])).toBe(0.5);
  });

  it('张数保持两三个字符宽', () => {
    expect(compactCount(412)).toBe('412');
    expect(compactCount(1000)).toBe('1k');
    expect(compactCount(1840)).toBe('1.8k');
    expect(compactCount(12_345)).toBe('12k');
  });
});
