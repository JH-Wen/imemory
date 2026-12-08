// 「足迹」星图的数据与布局（与移动端 lib/imemory/widgets/im_footprint_map.dart 同一套规则）。
//
// 数据来自服务端 /imemory/places/footprint：已经按区域聚合（日本按都道府县、中国按地级市、其他国家按地点），
// 名字已按界面语言本地化。这里只负责摆位置：北在上、东在右，任意两地南北 / 东西的先后与真实一致
// （规则见 footprintPlan）。每个节点的宽度按名字实际量出来，长名字不再被截断。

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

/** 纬度 / 经度差小于这个值（度）时不要求南北 / 东西先后：两地几乎同一条纬线 / 经线上，谁先谁后都说得过去。 */
export const ORDER_TOLERANCE = 0.1;

/** 0–1 的位置：一半按真实坐标线性缩放，一半按名次均匀铺开。只按坐标，扎堆的城市（关东几个县 + 远处的上海）会挤成一团；只按名次又丢了远近。 */
function blend(values: number[]): number[] {
  const low = Math.min(...values);
  const span = Math.max(...values) - low;
  const order = values.map((_, i) => i).sort((a, b) => values[a] - values[b]);
  const ranks: number[] = [];
  for (let start = 0; start < order.length;) {
    let end = start;
    while (end + 1 < order.length && values[order[end + 1]] === values[order[start]]) {
      end++;
    }
    for (let k = start; k <= end; k++) {
      ranks[order[k]] = (start + end) / 2;
    }
    start = end + 1;
  }
  return values.map((value, i) => {
    const linear = span < 1e-9 ? 0.5 : (value - low) / span;
    const rank = values.length === 1 ? 0.5 : ranks[i] / (values.length - 1);
    return (linear + rank) / 2;
  });
}

/** 同一行里两地纬度差至少这么多、彼此又不到 1.5 度远（离得近、南北关系一眼就看得出）时，算「该分行却没分」。 */
const NEAR_LATITUDE = 0.15;
/** 「该分行却没分」的罚分上限：正南正北的一对（埼玉与东京）罚满，越偏东西罚得越少。 */
const SAME_ROW_PENALTY = 3;
/** 偏离目标行的罚分：按 0–1 的高度算，偏到另一头罚这么多。 */
const TARGET_WEIGHT = 4;
/** 比画布本来的行数每多一行的代价：方位明显更对时才值得把画布加高。 */
const EXTRA_ROW_COST = 2;
// 搜索步数：每试一种行数最多走 ROW_BUDGET 步，一次布局总共最多 SEARCH_BUDGET 步。正常的足迹五六百步就够；
// 每种行数各有份额，是为了不让一种注定排不下的行数把预算用光、连后面排得下的行数都试不了。
const ROW_BUDGET = 1500;
const SEARCH_BUDGET = 12_000;

type Frame = { width: number; top: number; bottom: number; rows: number };

const frameOf = (width: number, height: number): Frame => {
  const top = NODE_TOP + 4;
  const bottom = Math.max(top, height - (NODE.height - NODE_TOP) - 2);
  return { width, top, bottom, rows: Math.max(1, Math.floor((bottom - top) / NODE.height + 1e-9) + 1) };
};

// 给定一部分城市（members）的行号，按经度顺序排横坐标：同一行的互不重叠，不同行但经度差够大的东边那座在右；
// 在这些约束下尽量贴近目标 tx。排不下时返回 null。
function placeColumns(
  cities: FootprintCity[],
  w: number[],
  rows: number[],
  members: number[],
  tx: number[],
  width: number,
): number[] | null {
  const order = [...members].sort((a, b) => cities[a].longitude - cities[b].longitude || a - b);
  const gap = (i: number, j: number) => {
    if (rows[i] === rows[j]) {
      return (w[i] + w[j]) / 2;
    }
    return cities[j].longitude - cities[i].longitude >= ORDER_TOLERANCE ? 1 : -Infinity;
  };
  const m = order.length;
  const lo: number[] = [];
  for (let k = 0; k < m; k++) {
    let value = w[order[k]] / 2 + 6;
    for (let p = 0; p < k; p++) {
      value = Math.max(value, lo[p] + gap(order[p], order[k]));
    }
    lo[k] = value;
  }
  const hi: number[] = [];
  for (let k = m - 1; k >= 0; k--) {
    let value = width - w[order[k]] / 2 - 6;
    for (let q = k + 1; q < m; q++) {
      value = Math.min(value, hi[q] - gap(order[k], order[q]));
    }
    if (value < lo[k] - 1e-6) {
      return null;
    }
    hi[k] = value;
  }
  const x: number[] = [];
  const placed: number[] = [];
  for (let k = 0; k < m; k++) {
    let floor = lo[k];
    for (let p = 0; p < k; p++) {
      floor = Math.max(floor, placed[p] + gap(order[p], order[k]));
    }
    placed[k] = Math.min(hi[k], Math.max(floor, tx[order[k]]));
    x[order[k]] = placed[k];
  }
  return x;
}

// 在 rows 行里给每座城市挑一行：明显偏北的城市不能在更低的行，每行排得下（placeColumns），
// 代价是离目标行（ty）的距离平方，加上邻近两地南北差得多却挤在同一行的罚分。分支定界，找不到返回 null。
function planRows(
  cities: FootprintCity[],
  w: number[],
  tx: number[],
  ty: number[],
  width: number,
  rows: number,
  budget: { steps: number },
) {
  const n = cities.length;
  const order = cities
    .map((_, i) => i)
    .sort((a, b) => cities[b].latitude - cities[a].latitude || cities[a].longitude - cities[b].longitude || a - b);
  const assigned = Array.from({ length: n }, () => -1);
  const used = Array.from({ length: rows }, () => 0);
  let best: number[] | null = null;
  let bestCost = Infinity;

  const visit = (k: number, cost: number) => {
    if (--budget.steps < 0 || cost >= bestCost) {
      return;
    }
    if (k === n) {
      best = [...assigned];
      bestCost = cost;
      return;
    }
    const i = order[k];
    let floor = 0;
    for (const j of order.slice(0, k)) {
      if (cities[j].latitude - cities[i].latitude >= ORDER_TOLERANCE) {
        floor = Math.max(floor, assigned[j]);
      }
    }
    const target = ty[i] * (rows - 1);
    const choices = Array.from({ length: rows - floor }, (_, r) => r + floor).sort(
      (a, b) => Math.abs(a - target) - Math.abs(b - target) || a - b,
    );
    const away = (r: number) => (rows === 1 ? 0 : TARGET_WEIGHT * (r / (rows - 1) - ty[i]) ** 2);
    for (const r of choices) {
      if (used[r] + w[i] > width - 12) {
        continue;
      }
      let penalty = 0;
      for (const j of order.slice(0, k)) {
        if (assigned[j] === r) {
          penalty += sameRowPenalty(cities[i], cities[j]);
        }
      }
      assigned[i] = r;
      if (placeColumns(cities, w, assigned, order.slice(0, k + 1), tx, width)) {
        used[r] += w[i];
        visit(k + 1, cost + away(r) + penalty);
        used[r] -= w[i];
      }
      assigned[i] = -1;
    }
  };
  visit(0, 0);
  return best ? { plan: best as number[], cost: bestCost } : null;
}

const sameRowPenalty = (a: FootprintCity, b: FootprintCity) => {
  const dLat = Math.abs(a.latitude - b.latitude);
  const dLon = Math.abs(a.longitude - b.longitude) * Math.cos((((a.latitude + b.latitude) / 2) * Math.PI) / 180);
  if (dLat < NEAR_LATITUDE || Math.hypot(dLat, dLon) >= 1.5) {
    return 0;
  }
  return (SAME_ROW_PENALTY * dLat) / (dLat + dLon);
};

/** 目标位置：横向按经度、纵向按纬度各自 blend 到 0–1。 */
const targetsOf = (cities: FootprintCity[], w: number[], width: number) => {
  const widest = Math.max(...w);
  const left = widest / 2 + 6;
  const right = Math.max(left, width - widest / 2 - 6);
  return {
    tx: blend(cities.map((city) => city.longitude)).map((u) => left + u * (right - left)),
    ty: blend(cities.map((city) => -city.latitude)),
  };
};

// 定行数并给每座城市挑行：从画布放得下的行数（不够就加到刚好可行）起，再试多一两行，按「行内代价 + 多出的行」
// 取最小的。结果只取决于宽度和默认高度 base，所以高度和位置要一起算（footprintPlan）。
function solve(cities: FootprintCity[], w: number[], width: number, base: number) {
  const { tx, ty } = targetsOf(cities, w, width);
  const baseRows = frameOf(width, base).rows;
  let left = SEARCH_BUDGET;
  // 一行最多放得下几座：最窄的几个标签挨着排。行数 × 这个数都装不下所有城市的，不用搜就知道无解。
  const perRow = Math.max(1, fitInRow(w, width));
  const attempt = (rows: number) => {
    if (rows * perRow < cities.length || left <= 0) {
      return null;
    }
    const budget = { steps: Math.min(ROW_BUDGET, left) };
    const start = budget.steps;
    const result = planRows(cities, w, tx, ty, width, rows, budget);
    left -= start - Math.max(0, budget.steps);
    return result;
  };
  let first = baseRows;
  let found = attempt(first);
  while (!found && first < cities.length) {
    first++;
    found = attempt(first);
  }
  let best = { rows: first, plan: found?.plan ?? stair(cities), total: Infinity };
  if (found) {
    best.total = found.cost + EXTRA_ROW_COST * (first - baseRows);
  }
  for (let rows = first + 1; rows <= Math.min(cities.length, first + 2); rows++) {
    const option = attempt(rows);
    const total = option ? option.cost + EXTRA_ROW_COST * (rows - baseRows) : Infinity;
    if (total < best.total) {
      best = { rows, plan: option!.plan, total };
    }
  }
  return { rows: best.rows, plan: best.plan, tx };
}

const fitInRow = (w: number[], width: number) => {
  let used = 0;
  let count = 0;
  for (const value of [...w].sort((a, b) => a - b)) {
    if (used + value > width - 12) {
      break;
    }
    used += value;
    count++;
  }
  return count;
};

// 一城一行、按纬度从北到南：只在搜索步数用完、或怎么排都排不下时兜底。
const stair = (cities: FootprintCity[]) => {
  const order = cities.map((_, i) => i).sort((a, b) => cities[b].latitude - cities[a].latitude || a - b);
  const rows: number[] = [];
  for (const [r, i] of order.entries()) {
    rows[i] = r;
  }
  return rows;
};

// 星图的高度与每座城市邮戳的圆心（与 cities 一一对应）。widths 是各节点实际宽度，base 是默认高度。
//
// 方位要对：北在上、东在右，任意两地南北 / 东西的先后与真实一致（差得很少的除外，见 ORDER_TOLERANCE），
// 而且互不重叠。画布按节点高度分成几行：先给每座城市挑一行（planRows），再在行里按经度排横坐标
// （placeColumns）。行数不够时把画布加高，每多一行加一个节点高。
export function footprintPlan(
  cities: FootprintCity[],
  width: number,
  base: number,
  widths?: number[],
): { height: number; positions: Point[]; widths: number[] } {
  if (cities.length === 0) {
    return { height: base, positions: [], widths: [] };
  }
  // 比画布（减去两侧留白）还宽的标签收窄到画布宽：布局和渲染都用这个宽度（返回的 widths），名字过长时由渲染截断
  const w = (widths ?? cities.map(() => NODE.width)).map((value) => Math.min(value, Math.max(1, width - 12)));
  const { rows, plan, tx } = solve(cities, w, width, base);
  const height = rows <= frameOf(width, base).rows ? base : rows * NODE.height + 6;
  const frame = frameOf(width, height);
  const step = rows === 1 ? 0 : (frame.bottom - frame.top) / (rows - 1);
  // 画布窄到标签挤不开时（比两个标签还窄）先后关系放不下，各自按目标位置夹在画布里（标签已收窄到放得下）
  const xs =
    placeColumns(
      cities,
      w,
      plan,
      cities.map((_, i) => i),
      tx,
      width,
    ) ?? tx.map((x, i) => Math.min(Math.max(w[i] / 2 + 6, width - w[i] / 2 - 6), Math.max(w[i] / 2 + 6, x)));
  return {
    height,
    widths: w,
    positions: cities.map((_, i) => ({
      x: xs[i],
      y: rows === 1 ? (frame.top + frame.bottom) / 2 : frame.top + plan[i] * step,
    })),
  };
}

/** 互不重叠，且南北 / 东西的先后与真实一致（差得很少的不计）。测试用。 */
export function footprintSound(cities: FootprintCity[], positions: Point[], widths: number[]): boolean {
  for (let i = 0; i < positions.length; i++) {
    for (let j = i + 1; j < positions.length; j++) {
      const dx = positions[j].x - positions[i].x;
      const dy = positions[j].y - positions[i].y;
      if (Math.abs(dx) < (widths[i] + widths[j]) / 2 - 0.5 && Math.abs(dy) < NODE.height - 0.5) {
        return false;
      }
      const dLat = cities[i].latitude - cities[j].latitude;
      const dLon = cities[j].longitude - cities[i].longitude;
      if ((dLat >= ORDER_TOLERANCE && dy < 0) || (dLat <= -ORDER_TOLERANCE && dy > 0)) {
        return false;
      }
      if ((dLon >= ORDER_TOLERANCE && dx <= 0) || (dLon <= -ORDER_TOLERANCE && dx >= 0)) {
        return false;
      }
    }
  }
  return true;
}
