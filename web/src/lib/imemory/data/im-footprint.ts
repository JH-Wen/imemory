// 「足迹」星图的数据与布局（与移动端 lib/imemory/widgets/im_footprint_map.dart 同一套规则）。
//
// 数据：地图标记（每张有坐标的照片一条，带城市）按城市汇总出平均坐标与张数；第一次到访的先后
// 借用地点页每座城市的代表照片的拍摄时间——网页端没有按城市取最早时间的接口，这里只是
// 用来给虚线排个大致的先后，不影响位置与张数。
// 布局：等距圆柱投影（北上东右）→ 两两推开 → 仍压着的挪到最近空处 → 还不行就整组落到不重叠的格位。

export type FootprintCity = {
  name: string;
  latitude: number;
  longitude: number;
  count: number;
  firstSeen: number;
};

export type FootprintMarker = { city: string | null; lat: number; lon: number };

export type FootprintPlace = { city: string; takenAt?: string | null };

/** 星图最多摆几座城市：超出的按照片少的先让出去，标题里的城市数仍然数全部。 */
export const FOOTPRINT_MAX_CITIES = 10;

/** 一座城市占的那一块（邮戳 + 底下的名字）。圆心在顶边往下 NODE_TOP 处。 */
export const NODE = { width: 78, height: 46 };
export const NODE_TOP = 12;

/** 按城市汇总标记；(0,0) 是相机没定位时的默认值，不算去过。按第一次到访先后排序。 */
export function summarizeFootprint(markers: FootprintMarker[], places: FootprintPlace[]): FootprintCity[] {
  const firstSeen = new Map<string, number>();
  for (const place of places) {
    const time = place.takenAt ? Date.parse(place.takenAt) : NaN;
    if (!Number.isNaN(time)) {
      firstSeen.set(place.city, Math.min(firstSeen.get(place.city) ?? time, time));
    }
  }

  const sums = new Map<string, { lat: number; lon: number; count: number }>();
  for (const marker of markers) {
    if (!marker.city || (marker.lat === 0 && marker.lon === 0)) {
      continue;
    }
    const sum = sums.get(marker.city) ?? { lat: 0, lon: 0, count: 0 };
    sum.lat += marker.lat;
    sum.lon += marker.lon;
    sum.count += 1;
    sums.set(marker.city, sum);
  }

  return [...sums]
    .map(([name, sum]) => ({
      name,
      latitude: sum.lat / sum.count,
      longitude: sum.lon / sum.count,
      count: sum.count,
      firstSeen: firstSeen.get(name) ?? Number.MAX_SAFE_INTEGER,
    }))
    .sort((a, b) => a.firstSeen - b.firstSeen || a.name.localeCompare(b.name));
}

/** 超过上限时保留照片多的城市，顺序仍按到访先后。 */
export function footprintStops(cities: FootprintCity[]): FootprintCity[] {
  if (cities.length <= FOOTPRINT_MAX_CITIES) {
    return cities;
  }
  const kept = new Set([...cities].sort((a, b) => b.count - a.count).slice(0, FOOTPRINT_MAX_CITIES));
  return cities.filter((city) => kept.has(city));
}

/** 0–1 的规模权重：按在场城市最少到最多的对数区间归一（否则 95 张和 1840 张几乎一样大）。 */
export function footprintWeight(count: number, stops: FootprintCity[]): number {
  const logs = stops.map((city) => Math.log(city.count + 1));
  const low = Math.min(...logs);
  const high = Math.max(...logs);
  if (high - low < 1e-9) {
    return 0.5;
  }
  return Math.min(1, Math.max(0, (Math.log(count + 1) - low) / (high - low)));
}

/** 邮戳上的张数：1000 以上写成 1.8k、1 万以上写成 12k。 */
export function compactCount(count: number): string {
  if (count < 1000) {
    return String(count);
  }
  if (count < 10_000) {
    return `${Math.round(count / 100) / 10}k`;
  }
  return `${Math.round(count / 1000)}k`;
}

type Point = { x: number; y: number };

const nodeRect = (at: Point) => ({
  left: at.x - NODE.width / 2,
  top: at.y - NODE_TOP,
  right: at.x + NODE.width / 2,
  bottom: at.y - NODE_TOP + NODE.height,
});

const overlaps = (a: ReturnType<typeof nodeRect>, b: ReturnType<typeof nodeRect>) =>
  a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom;

const deflate = (rect: ReturnType<typeof nodeRect>, by: number) => ({
  left: rect.left + by,
  top: rect.top + by,
  right: rect.right - by,
  bottom: rect.bottom - by,
});

/** 把城市摆进 width×height 的画布，返回每座城市邮戳的圆心（与 cities 一一对应）。 */
export function footprintLayout(cities: FootprintCity[], width: number, height: number): Point[] {
  if (cities.length === 0) {
    return [];
  }
  const meanLat = cities.reduce((sum, city) => sum + city.latitude, 0) / cities.length;
  const squeeze = Math.min(1, Math.max(0.2, Math.abs(Math.cos((meanLat * Math.PI) / 180))));
  const projected = cities.map((city) => ({ x: city.longitude * squeeze, y: -city.latitude }));
  const minX = Math.min(...projected.map((p) => p.x));
  const maxX = Math.max(...projected.map((p) => p.x));
  const minY = Math.min(...projected.map((p) => p.y));
  const maxY = Math.max(...projected.map((p) => p.y));

  const left = NODE.width / 2 + 6;
  const right = Math.max(left, width - NODE.width / 2 - 6);
  const top = NODE_TOP + 4;
  const bottom = Math.max(top, height - (NODE.height - NODE_TOP) - 2);
  const spanX = maxX - minX;
  const spanY = maxY - minY;
  const scale = Math.min(
    spanX < 1e-9 ? Infinity : (right - left) / spanX,
    spanY < 1e-9 ? Infinity : (bottom - top) / spanY,
  );
  const effective = Number.isFinite(scale) ? scale : 1;
  const offsetX = left + (right - left - spanX * effective) / 2;
  const offsetY = top + (bottom - top - spanY * effective) / 2;
  const positions = projected.map((p) => ({
    x: offsetX + (p.x - minX) * effective,
    y: offsetY + (p.y - minY) * effective,
  }));
  const clamp = (p: Point) => ({ x: Math.min(right, Math.max(left, p.x)), y: Math.min(bottom, Math.max(top, p.y)) });

  // 2. 两两推开（往重叠少的方向各让一半），最多 160 轮。
  for (let round = 0; round < 160; round++) {
    let moved = false;
    for (let i = 0; i < positions.length; i++) {
      for (let j = i + 1; j < positions.length; j++) {
        const dx = positions[j].x - positions[i].x;
        const dy = positions[j].y - positions[i].y;
        const overlapX = NODE.width - Math.abs(dx);
        const overlapY = NODE.height - Math.abs(dy);
        if (overlapX <= 0 || overlapY <= 0) {
          continue;
        }
        moved = true;
        if (overlapX / NODE.width < overlapY / NODE.height) {
          const sign = dx > 0 || (dx === 0 && j % 2 === 0) ? 1 : -1;
          positions[i].x -= (sign * overlapX) / 2;
          positions[j].x += (sign * overlapX) / 2;
        } else {
          const sign = dy > 0 || (dy === 0 && j % 2 === 0) ? 1 : -1;
          positions[i].y -= (sign * overlapY) / 2;
          positions[j].y += (sign * overlapY) / 2;
        }
      }
    }
    for (let i = 0; i < positions.length; i++) {
      positions[i] = clamp(positions[i]);
    }
    if (!moved) {
      break;
    }
  }

  // 3. 还压着的按顺序挪到最近的空处（每隔 6px 一个候选点）。
  const lattice: Point[] = [];
  for (let y = top; y <= bottom; y += 6) {
    for (let x = left; x <= right; x += 6) {
      lattice.push({ x, y });
    }
  }
  const taken: ReturnType<typeof nodeRect>[] = [];
  const free = (at: Point) => taken.every((other) => !overlaps(other, deflate(nodeRect(at), 0.5)));
  let crowded = false;
  for (let i = 0; i < positions.length; i++) {
    if (!free(positions[i])) {
      let nearest: Point | undefined;
      let best = Infinity;
      for (const at of lattice) {
        const distance = (at.x - positions[i].x) ** 2 + (at.y - positions[i].y) ** 2;
        if (!(distance < best && free(at))) {
          continue;
        }

        nearest = at;
        best = distance;
      }
      if (nearest) {
        positions[i] = nearest;
      } else {
        crowded = true;
      }
    }
    taken.push(nodeRect(positions[i]));
  }
  if (!crowded) {
    return positions;
  }

  // 4. 空处被切碎时整组落进不重叠的格位（格距不小于一块邮戳），按投影位置从上到下依次找最近的空格。
  const columns = Math.max(1, Math.floor((right - left) / NODE.width) + 1);
  const rows = Math.max(1, Math.floor((bottom - top) / NODE.height) + 1);
  if (columns * rows < positions.length) {
    return positions;
  }
  const slots: Point[] = [];
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < columns; c++) {
      slots.push({
        x: columns === 1 ? (left + right) / 2 : left + ((right - left) * c) / (columns - 1),
        y: rows === 1 ? (top + bottom) / 2 : top + ((bottom - top) * r) / (rows - 1),
      });
    }
  }
  const order = positions
    .map((_, i) => i)
    .sort((a, b) => projected[a].y - projected[b].y || projected[a].x - projected[b].x);
  const used = new Set<number>();
  const snapped = [...positions];
  for (const i of order) {
    let bestSlot = -1;
    let best = Infinity;
    for (const [k, slot] of slots.entries()) {
      if (used.has(k)) {
        continue;
      }
      const distance = (slot.x - positions[i].x) ** 2 + (slot.y - positions[i].y) ** 2;
      if (!(distance < best)) {
        continue;
      }

      best = distance;
      bestSlot = k;
    }
    used.add(bestSlot);
    snapped[i] = slots[bestSlot];
  }
  return snapped;
}
