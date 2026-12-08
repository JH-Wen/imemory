// 「足迹」星图的数据与布局（与移动端 lib/imemory/widgets/im_footprint_map.dart 同一套规则）。
//
// 数据来自服务端 /imemory/places/footprint：已经按区域聚合（日本按都道府县、中国按地级市、其他国家按地点），
// 名字已按界面语言本地化。这里只负责摆位置：等距圆柱投影（北上东右）→ 两两推开 → 仍压着的挪到最近空处 →
// 还不行就整组落到不重叠的格位。每个节点的宽度按名字实际量出来，长名字不再被截断。

export type FootprintMember = { city: string; name: string; count: number };

export type FootprintCity = {
  key: string;
  name: string;
  latitude: number;
  longitude: number;
  count: number;
  firstSeen: number;
  places: FootprintMember[];
};

/** 星图最多摆几座城市：超出的按照片少的先让出去，标题里的城市数仍然数全部。 */
export const FOOTPRINT_MAX_CITIES = 10;

/** 一座城市占的那一块（邮戳 + 底下的名字）的默认尺寸；宽度实际按名字量（nodeWidth）。圆心在顶边往下 NODE_TOP 处。 */
export const NODE = { width: 78, height: 46 };

/** 节点宽度：「名字 + 张数」的实际宽度加内边距，限制在 56–140 之间。measure(text, weight, px) 由调用方提供（浏览器里用 canvas 量）。 */
export function nodeWidth(
  name: string,
  count: number,
  measure: (text: string, weight: number, px: number) => number,
): number {
  const label = measure(name, 700, 11);
  const number = measure(compactCount(count), 400, 9.5);
  return Math.min(140, Math.max(56, label + 3 + number + 14));
}
export const NODE_TOP = 12;

/** 画布高度：默认 base；窄屏上长名字多、按最宽的名字排格位都排不下时加高（加到格位够为止），保证布局第 4 步能把节点摆开。 */
export function footprintHeight(widths: number[], width: number, base: number): number {
  if (widths.length === 0) {
    return base;
  }
  const columns = Math.max(1, Math.floor((width - 12) / Math.max(...widths)));
  return Math.max(base, Math.ceil(widths.length / columns) * NODE.height + 6);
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

const nodeRect = (at: Point, width: number) => ({
  left: at.x - width / 2,
  top: at.y - NODE_TOP,
  right: at.x + width / 2,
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

/** 把城市摆进 width×height 的画布，返回每座城市邮戳的圆心（与 cities 一一对应）。widths 是各节点实际宽度。 */
export function footprintLayout(cities: FootprintCity[], width: number, height: number, widths?: number[]): Point[] {
  if (cities.length === 0) {
    return [];
  }
  const w = widths ?? cities.map(() => NODE.width);
  const widest = Math.max(...w);
  const leftOf = (i: number) => w[i] / 2 + 6;
  const rightOf = (i: number) => Math.max(leftOf(i), width - w[i] / 2 - 6);
  const meanLat = cities.reduce((sum, city) => sum + city.latitude, 0) / cities.length;
  const squeeze = Math.min(1, Math.max(0.2, Math.abs(Math.cos((meanLat * Math.PI) / 180))));
  const projected = cities.map((city) => ({ x: city.longitude * squeeze, y: -city.latitude }));
  const minX = Math.min(...projected.map((p) => p.x));
  const maxX = Math.max(...projected.map((p) => p.x));
  const minY = Math.min(...projected.map((p) => p.y));
  const maxY = Math.max(...projected.map((p) => p.y));

  const left = widest / 2 + 6;
  const right = Math.max(left, width - widest / 2 - 6);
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
  const clamp = (p: Point, i: number) => ({
    x: Math.min(rightOf(i), Math.max(leftOf(i), p.x)),
    y: Math.min(bottom, Math.max(top, p.y)),
  });

  // 2. 两两推开（往重叠少的方向各让一半），最多 160 轮。
  for (let round = 0; round < 160; round++) {
    let moved = false;
    for (let i = 0; i < positions.length; i++) {
      for (let j = i + 1; j < positions.length; j++) {
        const dx = positions[j].x - positions[i].x;
        const dy = positions[j].y - positions[i].y;
        const pairWidth = (w[i] + w[j]) / 2;
        const overlapX = pairWidth - Math.abs(dx);
        const overlapY = NODE.height - Math.abs(dy);
        if (overlapX <= 0 || overlapY <= 0) {
          continue;
        }
        moved = true;
        if (overlapX / pairWidth < overlapY / NODE.height) {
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
      positions[i] = clamp(positions[i], i);
    }
    if (!moved) {
      break;
    }
  }

  // 3. 还压着的按顺序挪到最近的空处（每隔 6px 一个候选点）。
  const lattice: Point[] = [];
  for (let y = top; y <= bottom; y += 6) {
    for (let x = 6; x <= width - 6; x += 6) {
      lattice.push({ x, y });
    }
  }
  const taken: ReturnType<typeof nodeRect>[] = [];
  const free = (at: Point, i: number) =>
    at.x >= leftOf(i) &&
    at.x <= rightOf(i) &&
    taken.every((other) => !overlaps(other, deflate(nodeRect(at, w[i]), 0.5)));
  let crowded = false;
  for (let i = 0; i < positions.length; i++) {
    if (!free(positions[i], i)) {
      let nearest: Point | undefined;
      let best = Infinity;
      for (const at of lattice) {
        const distance = (at.x - positions[i].x) ** 2 + (at.y - positions[i].y) ** 2;
        if (!(distance < best && free(at, i))) {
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
    taken.push(nodeRect(positions[i], w[i]));
  }
  if (!crowded) {
    return positions;
  }

  // 4. 空处被切碎时整组落进不重叠的格位（格距不小于一块邮戳），按投影位置从上到下依次找最近的空格。
  const columns = Math.max(1, Math.floor((right - left) / widest) + 1);
  const rows = Math.max(1, Math.floor((bottom - top) / NODE.height) + 1);
  const order = positions
    .map((_, i) => i)
    .sort((a, b) => projected[a].y - projected[b].y || projected[a].x - projected[b].x);
  if (columns * rows < positions.length) {
    // 5. 格位不够（调用方没有按 footprintHeight 加高画布）时，按各自宽度一行一行排、每行居中，至少不压在一起。
    const lines: number[][] = [[]];
    let used = 0;
    for (const i of order) {
      if (lines.at(-1)!.length > 0 && used + w[i] > width - 12) {
        lines.push([]);
        used = 0;
      }
      lines.at(-1)!.push(i);
      used += w[i];
    }
    const flowed = [...positions];
    for (const [r, line] of lines.entries()) {
      const lineWidth = line.reduce((sum, i) => sum + w[i], 0);
      let x = Math.max(6, (width - lineWidth) / 2);
      for (const i of line) {
        flowed[i] = { x: x + w[i] / 2, y: top + r * NODE.height };
        x += w[i];
      }
    }
    return flowed;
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
  const usedSlots = new Set<number>();
  const snapped = [...positions];
  for (const i of order) {
    let bestSlot = -1;
    let best = Infinity;
    for (const [k, slot] of slots.entries()) {
      if (usedSlots.has(k)) {
        continue;
      }
      const distance = (slot.x - positions[i].x) ** 2 + (slot.y - positions[i].y) ** 2;
      if (!(distance < best)) {
        continue;
      }

      best = distance;
      bestSlot = k;
    }
    usedSlots.add(bestSlot);
    snapped[i] = slots[bestSlot];
  }
  return snapped;
}
