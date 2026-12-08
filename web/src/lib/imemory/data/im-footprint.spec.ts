import {
  FOOTPRINT_MAX_CITIES,
  NODE,
  NODE_TOP,
  compactCount,
  footprintHeight,
  footprintLayout,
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

const expectApart = (cities: FootprintCity[], width: number, height: number) => {
  const positions = footprintLayout(cities, width, height);
  for (let i = 0; i < positions.length; i++) {
    for (let j = i + 1; j < positions.length; j++) {
      const apart =
        Math.abs(positions[j].x - positions[i].x) >= NODE.width - 1 ||
        Math.abs(positions[j].y - positions[i].y) >= NODE.height - 1;
      expect(apart, `${cities[i].name} 与 ${cities[j].name} 的邮戳压在一起`).toBe(true);
    }
  }
  return positions;
};

describe('footprintLayout', () => {
  it('北在上、东在右', () => {
    const [shanghai, sapporo] = footprintLayout([city('上海', 31.2, 121.4), city('札幌', 43, 141.3)], 600, 240);
    expect(sapporo.y).toBeLessThan(shanghai.y);
    expect(sapporo.x).toBeGreaterThan(shanghai.x);
  });

  it('扎堆与分布全球的 10 座城市都互不重叠，名字留在画布里', () => {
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
    for (const [width, height] of [
      [350, 220],
      [640, 240],
    ]) {
      for (const cities of [kanto, world]) {
        const positions = expectApart(cities, width, height);
        for (const p of positions) {
          expect(p.y - NODE_TOP + NODE.height).toBeLessThanOrEqual(height);
          expect(p.x).toBeGreaterThanOrEqual(0);
          expect(p.x).toBeLessThanOrEqual(width);
        }
      }
    }
  });

  it('同一个点的城市也能摆开而不是除零', () => {
    const [a, b] = footprintLayout([city('A', 10, 10), city('B', 10, 10)], 400, 240);
    expect(Number.isFinite(a.x) && Number.isFinite(b.y)).toBe(true);
    expect(Math.hypot(a.x - b.x, a.y - b.y)).toBeGreaterThan(0);
  });
});

describe('节点宽度', () => {
  // 用「每个字符按字号的 0.6 倍」近似浏览器的测量。
  const measure = (text: string, _weight: number, px: number) => text.length * px * 0.6;

  it('短名字不占多余地方，长的罗马字地名放得下但有上限', () => {
    expect(nodeWidth('东京', 1303, measure)).toBe(56);
    expect(nodeWidth('Aizu-Wakamatsu', 327, measure)).toBeGreaterThan(NODE.width);
    expect(nodeWidth('A very very long romanized place name', 1, measure)).toBe(140);
  });

  it('按各自宽度摆放时互不重叠且不出画布', () => {
    const cities = [
      city('Aizu-Wakamatsu', 37.49, 139.93, 327),
      city('东京都', 35.68, 139.69, 1303),
      city('埼玉县', 35.86, 139.65, 304),
      city('神奈川县', 35.44, 139.64, 279),
      city('千叶县', 35.61, 140.12, 347),
      city('Kanda-awajichō', 35.69, 139.77, 12),
    ];
    const widths = cities.map((c) => nodeWidth(c.name, c.count, measure));
    const positions = footprintLayout(cities, 350, 240, widths);
    for (let i = 0; i < positions.length; i++) {
      expect(positions[i].x - widths[i] / 2).toBeGreaterThanOrEqual(0);
      expect(positions[i].x + widths[i] / 2).toBeLessThanOrEqual(350);
      for (let j = i + 1; j < positions.length; j++) {
        const apart =
          Math.abs(positions[j].x - positions[i].x) >= (widths[i] + widths[j]) / 2 - 1 ||
          Math.abs(positions[j].y - positions[i].y) >= NODE.height - 1;
        expect(apart, `${cities[i].name} 与 ${cities[j].name} 压在一起`).toBe(true);
      }
    }
  });
});

describe('窄屏加高', () => {
  it('一排长名字时画布加高，节点仍互不重叠', () => {
    // 回归：格位按最宽的名字算不够时，曾直接返回仍然压着的位置（350×196、宽 120 时有 4 对重叠）。
    const cities = (
      [
        [31.23, 121.47],
        [35.68, 139.69],
        [35.44, 139.64],
        [35.61, 140.12],
        [35.86, 139.65],
        [37.75, 140.47],
        [34.69, 135.5],
        [29.27, 117.21],
        [30.27, 120.15],
        [34.98, 138.38],
      ] as const
    ).map(([lat, lon]) => city(String(lat), lat, lon, 10));
    for (const [width, label] of [
      [350, 120],
      [275, 140],
      [240, 132],
    ]) {
      const widths = cities.map(() => label);
      const height = footprintHeight(widths, width, 196);
      expect(height).toBeGreaterThan(196);
      const positions = footprintLayout(cities, width, height, widths);
      for (let i = 0; i < positions.length; i++) {
        expect(positions[i].y - NODE_TOP + NODE.height).toBeLessThanOrEqual(height);
        for (let j = i + 1; j < positions.length; j++) {
          const apart =
            Math.abs(positions[j].x - positions[i].x) >= label - 1 ||
            Math.abs(positions[j].y - positions[i].y) >= NODE.height - 1;
          expect(apart, `${width}×${label}: ${cities[i].name} 与 ${cities[j].name} 压在一起`).toBe(true);
        }
      }
    }
    expect(footprintHeight([70, 70, 70, 70], 350, 196)).toBe(196);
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
