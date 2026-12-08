import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/data/im_footprint.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';

/// 星图最多摆几座城市：再多就挤成一团。超出的按照片少的先让出去，标题里的城市数仍然数全部。
const int imFootprintMaxCities = 10;

/// 一座城市在星图上占的那一块（邮戳 + 底下的城市名），排位置时按它算。
/// 高度按标签最大 1.2 倍字号量出：圆点区 24 + 间距 2 + 垫底的城市名约 20。
const Size _node = Size(70, 46);

/// 邮戳圆心到这一块顶边的距离（圆点区的一半）。这一块不以圆心为中心：名字在圆点下面。
const double _nodeTop = 12;

/// 星图里城市名的最大字号倍数。画布高度固定，字再大就装不下；正文其他地方仍跟随系统字号。
const double _labelMaxScale = 1.2;

/// 星图画布的高。
const double _canvasHeight = 196;

/// 足迹星图：去过的城市按真实方位摆在一张旧地图纸上，虚线按第一次到访的先后把它们连起来。
///
/// 只是示意——南北、东西的先后都对，但距离不按比例（扎堆的城市会被拉开），想看准确位置点进完整地图。
/// 点某座城市进入那座城市的照片。不到两座城市时不显示（一枚邮戳说明不了什么）。
class ImFootprintMap extends StatefulWidget {
  const ImFootprintMap({super.key, required this.cities, this.onOpenRegion, this.onOpenMap});

  /// 按第一次到访的先后排好的城市。
  final List<ImFootprintCity> cities;

  /// 点某个区域：区域里只有一个地点时直接打开，多个时由调用方给出选择。
  final ValueChanged<ImFootprintCity>? onOpenRegion;
  final VoidCallback? onOpenMap;

  @override
  State<ImFootprintMap> createState() => _ImFootprintMapState();
}

class _ImFootprintMapState extends State<ImFootprintMap> with SingleTickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(vsync: this, duration: ImMotion.slow * 2);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ImMotion.reduced(context)) {
      _reveal.value = 1;
    } else if (_reveal.status == AnimationStatus.dismissed) {
      _reveal.forward();
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final stops = imFootprintStops(widget.cities);
    if (stops.length < 2) {
      return const SizedBox.shrink();
    }
    final total = widget.cities.fold<int>(0, (sum, city) => sum + city.count);

    return ImPaper(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(ImSpace.lg, ImSpace.md, ImSpace.sm, 0),
            child: Row(
              children: [
                Text(strings('footprint.title'), style: ImType.title.copyWith(color: colors.ink, fontSize: 17)),
                const SizedBox(width: ImSpace.sm),
                Expanded(
                  child: Text(
                    strings('footprint.summary', args: {'cities': widget.cities.length, 'photos': total}),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ImType.caption.copyWith(color: colors.inkFaint),
                  ),
                ),
                ImPress(
                  onTap: widget.onOpenMap,
                  borderRadius: ImRadius.brPill,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: ImSpace.sm, vertical: ImSpace.sm),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          strings('footprint.openMap'),
                          style: ImType.caption.copyWith(color: colors.sageDeep, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 2),
                        ImIcon(ImGlyph.arrowUpRight, size: 13, color: colors.sageDeep),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: _labelMaxScale,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scaler = MediaQuery.textScalerOf(context);
                final measured = [for (final stop in stops) imFootprintNodeWidth(stop.name, stop.count, scaler)];
                // 高度与位置一起算：窄屏上要多分几行才能把南北关系摆对时，画布会加高。
                final plan = imFootprintPlan(stops, constraints.maxWidth, _canvasHeight, widths: measured);
                final positions = plan.positions;
                // 画布比名字还窄时布局会把标签收窄，渲染用同一个宽度
                final widths = plan.widths;
                return SizedBox(
                  height: plan.height,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onOpenMap,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _ChartPainter(
                              positions: positions,
                              reveal: _reveal,
                              grid: colors.line.withValues(alpha: 0.55),
                              arc: colors.terracotta.withValues(alpha: 0.75),
                              ink: colors.inkFaint,
                            ),
                          ),
                        ),
                        for (var i = 0; i < stops.length; i++)
                          Positioned(
                            left: positions[i].dx - widths[i] / 2,
                            top: positions[i].dy - _nodeTop,
                            width: widths[i],
                            child: _Stamp(
                              city: stops[i],
                              weight: imFootprintWeight(stops[i].count, stops),
                              first: i == 0,
                              reveal: _reveal,
                              order: i / stops.length,
                              onTap: widget.onOpenRegion == null ? null : () => widget.onOpenRegion!(stops[i]),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 星图上摆哪几座：不超过 [imFootprintMaxCities] 时全摆；超了留照片多的，再按到访先后排回去。
List<ImFootprintCity> imFootprintStops(List<ImFootprintCity> cities) {
  if (cities.length <= imFootprintMaxCities) {
    return cities;
  }
  final kept = ([...cities]..sort((a, b) => b.count.compareTo(a.count))).take(imFootprintMaxCities).toSet();
  return cities.where(kept.contains).toList(growable: false);
}

/// 纬度 / 经度差小于这个值（度）时不要求南北 / 东西先后：两地几乎在同一条纬线 / 经线上，谁先谁后都说得过去。
const double imFootprintOrderTolerance = 0.1;

/// 同一行里两地纬度差至少这么多、彼此又不到 1.5 度远（离得近、南北关系一眼就看得出）时，算「该分行却没分」。
const double _nearLatitude = 0.15;

/// 「该分行却没分」的罚分上限：正南正北的一对（埼玉与东京）罚满，越偏东西罚得越少。
const double _sameRowPenalty = 3;

/// 偏离目标行的罚分：按 0–1 的高度算，偏到另一头罚这么多。
const double _targetWeight = 4;

/// 比画布本来的行数每多一行的代价：方位明显更对时才值得把画布加高。
const double _extraRowCost = 2;

/// 搜索步数：每试一种行数最多走 [_rowBudget] 步，一次布局总共最多 [_searchBudget] 步。正常的足迹五六百步就够；
/// 每种行数各有份额，是为了不让一种注定排不下的行数把预算用光、连后面排得下的行数都试不了。
const int _rowBudget = 1500;
const int _searchBudget = 12000;

/// 星图的高度与每座城市邮戳的圆心。
typedef ImFootprintPlan = ({double height, List<Offset> positions, List<double> widths});

/// 星图的高度与每座城市邮戳的圆心（与 [cities] 一一对应）。[base] 是默认高度。
///
/// 方位要对：北在上、东在右，任意两地南北 / 东西的先后与真实一致（差得很少的除外，见
/// [imFootprintOrderTolerance]），而且互不重叠。画布按节点高度分成几行：先给每座城市挑一行
/// （[_planRows]），再在行里按经度排横坐标（[_placeColumns]）。行数不够时把画布加高，每多一行加一个节点高。
/// 与网页端 web/src/lib/imemory/data/im-footprint.ts 的 footprintPlan 同一套规则。
///
/// [widths] 是每个节点的实际宽度（按名字量出来的，见 [imFootprintNodeWidth]）；不传时都按默认宽度。
ImFootprintPlan imFootprintPlan(List<ImFootprintCity> cities, double width, double base, {List<double>? widths}) {
  if (cities.isEmpty) {
    return (height: base, positions: const <Offset>[], widths: const <double>[]);
  }
  // 比画布（减去两侧留白）还宽的标签收窄到画布宽：布局和渲染都用这个宽度（返回的 widths），名字过长时由渲染截断。
  final w = [
    for (final value in widths ?? List<double>.filled(cities.length, _node.width))
      math.min(value, math.max(1.0, width - 12)),
  ];
  final solved = _solve(cities, w, width, base);
  final rows = solved.rows;
  final height = rows <= _Frame.of(base).rows ? base : rows * _node.height + 6;
  final frame = _Frame.of(height);
  final step = rows == 1 ? 0.0 : (frame.bottom - frame.top) / (rows - 1);
  // 画布窄到标签挤不开时（比两个标签还窄）先后关系放不下，各自按目标位置夹在画布里（标签已收窄到放得下）
  final xs =
      _placeColumns(cities, w, solved.plan, [for (var i = 0; i < cities.length; i++) i], solved.tx, width) ??
      [
        for (var i = 0; i < cities.length; i++)
          solved.tx[i].clamp(w[i] / 2 + 6, math.max(w[i] / 2 + 6, width - w[i] / 2 - 6)).toDouble(),
      ];
  return (
    height: height,
    widths: w,
    positions: [
      for (var i = 0; i < cities.length; i++)
        Offset(xs[i]!, rows == 1 ? (frame.top + frame.bottom) / 2 : frame.top + solved.plan[i] * step),
    ],
  );
}

/// 互不重叠，且南北 / 东西的先后与真实一致（差得很少的不计）。测试用。
@visibleForTesting
bool imFootprintSound(List<ImFootprintCity> cities, List<Offset> positions, List<double> widths) {
  for (var i = 0; i < positions.length; i++) {
    for (var j = i + 1; j < positions.length; j++) {
      final delta = positions[j] - positions[i];
      if (delta.dx.abs() < (widths[i] + widths[j]) / 2 - 0.5 && delta.dy.abs() < _node.height - 0.5) {
        return false;
      }
      final dLat = cities[i].latitude - cities[j].latitude;
      final dLon = cities[j].longitude - cities[i].longitude;
      if ((dLat >= imFootprintOrderTolerance && delta.dy < 0) || (dLat <= -imFootprintOrderTolerance && delta.dy > 0)) {
        return false;
      }
      if ((dLon >= imFootprintOrderTolerance && delta.dx <= 0) ||
          (dLon <= -imFootprintOrderTolerance && delta.dx >= 0)) {
        return false;
      }
    }
  }
  return true;
}

class _Frame {
  const _Frame(this.top, this.bottom, this.rows);

  factory _Frame.of(double height) {
    const top = _nodeTop + 4;
    final bottom = math.max(top, height - (_node.height - _nodeTop) - 2);
    return _Frame(top, bottom, math.max(1, ((bottom - top) / _node.height + 1e-9).floor() + 1));
  }

  final double top;
  final double bottom;
  final int rows;
}

/// 0–1 的位置：一半按真实坐标线性缩放，一半按名次均匀铺开。只按坐标，扎堆的城市（关东几个县 + 远处的上海）
/// 会挤成一团；只按名次又丢了远近。
List<double> _blend(List<double> values) {
  final low = values.reduce(math.min);
  final span = values.reduce(math.max) - low;
  final order = List<int>.generate(values.length, (i) => i)..sort((a, b) => values[a].compareTo(values[b]));
  final ranks = List<double>.filled(values.length, 0);
  for (var start = 0; start < order.length;) {
    var end = start;
    while (end + 1 < order.length && values[order[end + 1]] == values[order[start]]) {
      end++;
    }
    for (var k = start; k <= end; k++) {
      ranks[order[k]] = (start + end) / 2;
    }
    start = end + 1;
  }
  return [
    for (var i = 0; i < values.length; i++)
      ((span < 1e-9 ? 0.5 : (values[i] - low) / span) + (values.length == 1 ? 0.5 : ranks[i] / (values.length - 1))) /
          2,
  ];
}

/// 给定一部分城市（[members]）的行号，按经度顺序排横坐标：同一行的互不重叠，不同行但经度差够大的东边那座在右；
/// 在这些约束下尽量贴近目标 [tx]。排不下时返回 null。
List<double?>? _placeColumns(
  List<ImFootprintCity> cities,
  List<double> w,
  List<int> rows,
  List<int> members,
  List<double> tx,
  double width,
) {
  final order = [...members]
    ..sort((a, b) {
      final byLon = cities[a].longitude.compareTo(cities[b].longitude);
      return byLon != 0 ? byLon : a.compareTo(b);
    });
  double gap(int i, int j) {
    if (rows[i] == rows[j]) {
      return (w[i] + w[j]) / 2;
    }
    return cities[j].longitude - cities[i].longitude >= imFootprintOrderTolerance ? 1 : double.negativeInfinity;
  }

  final m = order.length;
  final lo = List<double>.filled(m, 0);
  for (var k = 0; k < m; k++) {
    var value = w[order[k]] / 2 + 6;
    for (var p = 0; p < k; p++) {
      value = math.max(value, lo[p] + gap(order[p], order[k]));
    }
    lo[k] = value;
  }
  final hi = List<double>.filled(m, 0);
  for (var k = m - 1; k >= 0; k--) {
    var value = width - w[order[k]] / 2 - 6;
    for (var q = k + 1; q < m; q++) {
      value = math.min(value, hi[q] - gap(order[k], order[q]));
    }
    if (value < lo[k] - 1e-6) {
      return null;
    }
    hi[k] = value;
  }
  final x = List<double?>.filled(cities.length, null);
  final placed = List<double>.filled(m, 0);
  for (var k = 0; k < m; k++) {
    var floor = lo[k];
    for (var p = 0; p < k; p++) {
      floor = math.max(floor, placed[p] + gap(order[p], order[k]));
    }
    placed[k] = math.min(hi[k], math.max(floor, tx[order[k]]));
    x[order[k]] = placed[k];
  }
  return x;
}

double _sameRowCost(ImFootprintCity a, ImFootprintCity b) {
  final dLat = (a.latitude - b.latitude).abs();
  final dLon = (a.longitude - b.longitude).abs() * math.cos((a.latitude + b.latitude) / 2 * math.pi / 180);
  if (dLat < _nearLatitude || math.sqrt(dLat * dLat + dLon * dLon) >= 1.5) {
    return 0;
  }
  return _sameRowPenalty * dLat / (dLat + dLon);
}

class _Budget {
  _Budget(this.steps);

  int steps;
}

/// 在 [rows] 行里给每座城市挑一行：明显偏北的城市不能在更低的行，每行排得下（[_placeColumns]），
/// 代价是离目标行（[ty]）的距离，加上邻近两地南北差得多却挤在同一行的罚分。分支定界，找不到返回 null。
({List<int> plan, double cost})? _planRows(
  List<ImFootprintCity> cities,
  List<double> w,
  List<double> tx,
  List<double> ty,
  double width,
  int rows,
  _Budget budget,
) {
  final n = cities.length;
  final order = List<int>.generate(n, (i) => i)
    ..sort((a, b) {
      final byLat = cities[b].latitude.compareTo(cities[a].latitude);
      if (byLat != 0) {
        return byLat;
      }
      final byLon = cities[a].longitude.compareTo(cities[b].longitude);
      return byLon != 0 ? byLon : a.compareTo(b);
    });
  final assigned = List<int>.filled(n, -1);
  final used = List<double>.filled(rows, 0);
  List<int>? best;
  var bestCost = double.infinity;

  void visit(int k, double cost) {
    if (--budget.steps < 0 || cost >= bestCost) {
      return;
    }
    if (k == n) {
      best = [...assigned];
      bestCost = cost;
      return;
    }
    final i = order[k];
    var floor = 0;
    for (final j in order.take(k)) {
      if (cities[j].latitude - cities[i].latitude >= imFootprintOrderTolerance) {
        floor = math.max(floor, assigned[j]);
      }
    }
    final target = ty[i] * (rows - 1);
    final choices = [for (var r = floor; r < rows; r++) r]
      ..sort((a, b) {
        final byDistance = (a - target).abs().compareTo((b - target).abs());
        return byDistance != 0 ? byDistance : a.compareTo(b);
      });
    for (final r in choices) {
      if (used[r] + w[i] > width - 12) {
        continue;
      }
      var penalty = 0.0;
      for (final j in order.take(k)) {
        if (assigned[j] == r) {
          penalty += _sameRowCost(cities[i], cities[j]);
        }
      }
      final away = rows == 1 ? 0.0 : _targetWeight * math.pow(r / (rows - 1) - ty[i], 2);
      assigned[i] = r;
      if (_placeColumns(cities, w, assigned, order.take(k + 1).toList(), tx, width) != null) {
        used[r] += w[i];
        visit(k + 1, cost + away + penalty);
        used[r] -= w[i];
      }
      assigned[i] = -1;
    }
  }

  visit(0, 0);
  final plan = best;
  return plan == null ? null : (plan: plan, cost: bestCost);
}

int _fitInRow(List<double> w, double width) {
  var used = 0.0;
  var count = 0;
  for (final value in [...w]..sort()) {
    if (used + value > width - 12) {
      break;
    }
    used += value;
    count++;
  }
  return count;
}

/// 一城一行、按纬度从北到南：只在搜索步数用完、或怎么排都排不下时兜底。
List<int> _stair(List<ImFootprintCity> cities) {
  final order = List<int>.generate(cities.length, (i) => i)
    ..sort((a, b) {
      final byLat = cities[b].latitude.compareTo(cities[a].latitude);
      return byLat != 0 ? byLat : a.compareTo(b);
    });
  final rows = List<int>.filled(cities.length, 0);
  for (var r = 0; r < order.length; r++) {
    rows[order[r]] = r;
  }
  return rows;
}

/// 定行数并给每座城市挑行：从画布放得下的行数（不够就加到刚好可行）起，再试多一两行，
/// 按「行内代价 + 多出的行」取最小的。结果只取决于宽度和默认高度。
({int rows, List<int> plan, List<double> tx}) _solve(
  List<ImFootprintCity> cities,
  List<double> w,
  double width,
  double base,
) {
  final widest = w.reduce(math.max);
  final left = widest / 2 + 6;
  final right = math.max(left, width - widest / 2 - 6);
  final tx = [
    for (final u in _blend([for (final c in cities) c.longitude])) left + u * (right - left),
  ];
  final ty = _blend([for (final c in cities) -c.latitude]);
  final baseRows = _Frame.of(base).rows;
  var remaining = _searchBudget;
  // 一行最多放得下几座：最窄的几个标签挨着排。行数 × 这个数都装不下所有城市的，不用搜就知道无解。
  final perRow = math.max(1, _fitInRow(w, width));
  ({List<int> plan, double cost})? attempt(int rows) {
    if (rows * perRow < cities.length || remaining <= 0) {
      return null;
    }
    final budget = _Budget(math.min(_rowBudget, remaining));
    final start = budget.steps;
    final result = _planRows(cities, w, tx, ty, width, rows, budget);
    remaining -= start - math.max(0, budget.steps);
    return result;
  }

  var first = baseRows;
  var found = attempt(first);
  while (found == null && first < cities.length) {
    first++;
    found = attempt(first);
  }
  var bestRows = first;
  var bestPlan = found?.plan ?? _stair(cities);
  var bestTotal = found == null ? double.infinity : found.cost + _extraRowCost * (first - baseRows);
  for (var rows = first + 1; rows <= math.min(cities.length, first + 2); rows++) {
    final option = attempt(rows);
    if (option == null) {
      continue;
    }
    final total = option.cost + _extraRowCost * (rows - baseRows);
    if (total < bestTotal) {
      bestRows = rows;
      bestPlan = option.plan;
      bestTotal = total;
    }
  }
  return (rows: bestRows, plan: bestPlan, tx: tx);
}

/// 一个节点的宽度：按「名字 + 张数」实际量出来，限制在 56–132 之间。名字短的不占多余地方，
/// 长的（罗马字地名）尽量显示全，只有超过上限才省略。
double imFootprintNodeWidth(String name, int count, TextScaler scaler) {
  TextPainter measure(String text, TextStyle style) => TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();
  final label = measure(name, ImType.caption.copyWith(fontSize: 10.5, fontWeight: FontWeight.w700)).width;
  final number = measure(imCompactCount(count), ImType.caption.copyWith(fontSize: 9)).width;
  return (label + 3 + number + 12).clamp(56.0, 132.0);
}

/// 底纸：经纬网点线、虚线航迹（按到访先后，随入场动画画出来）和右下角的指北针。
class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.positions,
    required this.reveal,
    required this.grid,
    required this.arc,
    required this.ink,
  }) : super(repaint: reveal);

  final List<Offset> positions;
  final Animation<double> reveal;
  final Color grid;
  final Color arc;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()..color = grid;
    for (var y = 20.0; y < size.height; y += 28) {
      for (var x = 8.0; x < size.width; x += 7) {
        canvas.drawCircle(Offset(x, y), 0.6, dot);
      }
    }
    for (var x = 28.0; x < size.width; x += 56) {
      for (var y = 6.0; y < size.height; y += 7) {
        canvas.drawCircle(Offset(x, y), 0.6, dot);
      }
    }

    final stroke = Paint()
      ..color = arc
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    final segments = positions.length - 1;
    final progress = Curves.easeInOut.transform(reveal.value) * segments;
    for (var i = 0; i < segments; i++) {
      final local = (progress - i).clamp(0.0, 1.0);
      if (local <= 0) {
        break;
      }
      final from = positions[i];
      final to = positions[i + 1];
      final mid = Offset.lerp(from, to, 0.5)!;
      final normal = Offset(-(to.dy - from.dy), to.dx - from.dx);
      final length = normal.distance;
      // 航迹向上拱一点，像飞过去的弧线；两站挨得很近时几乎是直线。
      final bend = length == 0 ? Offset.zero : normal / length * math.min(28, length * 0.22) * (normal.dy < 0 ? 1 : -1);
      final path = Path()
        ..moveTo(from.dx, from.dy)
        ..quadraticBezierTo(mid.dx + bend.dx, mid.dy + bend.dy, to.dx, to.dy);
      for (final metric in path.computeMetrics()) {
        // 两端各让出邮戳的半径，虚线从邮戳边上出发，不压住圆点和城市名。
        const inset = 11.0;
        if (metric.length <= inset * 2) {
          continue;
        }
        final end = inset + (metric.length - inset * 2) * local;
        for (var d = inset; d < end; d += 7) {
          canvas.drawPath(metric.extractPath(d, math.min(d + 3.5, end)), stroke);
        }
      }
    }

    // 指北针：一根细针 + N。
    final compass = Offset(size.width - 18, size.height - 22);
    final needle = Path()
      ..moveTo(compass.dx, compass.dy - 9)
      ..lineTo(compass.dx + 3, compass.dy + 3)
      ..lineTo(compass.dx, compass.dy + 1)
      ..lineTo(compass.dx - 3, compass.dy + 3)
      ..close();
    canvas.drawPath(needle, Paint()..color = ink.withValues(alpha: 0.7));
    final letter = TextPainter(
      text: TextSpan(
        text: 'N',
        style: TextStyle(fontFamily: ImType.serifFamily, fontSize: 9, color: ink, fontWeight: FontWeight.w700),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    letter.paint(canvas, Offset(compass.dx - letter.width / 2, compass.dy - 21));
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) =>
      oldDelegate.positions != positions || oldDelegate.grid != grid || oldDelegate.arc != arc;
}

/// 一枚邮戳：圆点大小与填色深浅随这座城市的照片数（对数）变化，名字后面跟一个紧凑的张数；
/// 第一站是暖金色，其余是鼠尾草绿。
class _Stamp extends StatelessWidget {
  const _Stamp({
    required this.city,
    required this.weight,
    required this.first,
    required this.reveal,
    required this.order,
    this.onTap,
  });

  final ImFootprintCity city;

  /// 0–1，照片越多越大。
  final double weight;
  final bool first;
  final Animation<double> reveal;

  /// 0–1，入场时按到访先后依次落下。
  final double order;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final tint = first ? colors.gold : colors.sage;
    final wash = first ? colors.goldWash : colors.sageWash;
    // 照片规模用三种轻量的方式一起表达：圆点大小、填色深浅、名字后面一个淡淡的数字。
    final diameter = 11 + 13 * weight;
    final fill = Color.lerp(wash, tint, 0.08 + 0.6 * weight)!;
    final core = first ? colors.terracottaDeep : colors.sageDeep;
    return AnimatedBuilder(
      animation: reveal,
      builder: (context, child) {
        final t = ((reveal.value - order * 0.6) / 0.4).clamp(0.0, 1.0);
        final eased = Curves.easeOutBack.transform(t);
        return Opacity(
          opacity: t,
          child: Transform.scale(scale: 0.6 + 0.4 * eased, alignment: Alignment.topCenter, child: child),
        );
      },
      child: Semantics(
        button: onTap != null,
        label: '${city.name} ${city.count}',
        child: ImPress(
          onTap: onTap,
          pressedScale: 0.92,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 24,
                child: Center(
                  child: Container(
                    width: diameter,
                    height: diameter,
                    decoration: BoxDecoration(
                      color: fill,
                      shape: BoxShape.circle,
                      border: Border.all(color: tint, width: 1.4),
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: diameter * 0.34,
                      height: diameter * 0.34,
                      decoration: BoxDecoration(color: core, shape: BoxShape.circle),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              // 城市名垫一小块纸色，航迹从它背后穿过时字仍然清楚。
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        city.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ImType.caption.copyWith(
                          color: colors.ink,
                          fontSize: 10.5,
                          fontWeight: first ? FontWeight.w700 : FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 3),
                    // 数字跟在名字后面同一行，字小、颜色淡，不再多占一行；名字太长时省略的是名字。
                    Text(
                      imCompactCount(city.count),
                      style: ImType.caption.copyWith(
                        color: colors.inkFaint,
                        fontSize: 9,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 这座城市的照片规模在星图里的相对权重（0–1）：按在场城市里最少到最多的对数区间归一，
/// 而不是除以最大值——否则 95 张和 1840 张的圆点几乎一样大。只有一种规模时都取中间值。
double imFootprintWeight(int count, List<ImFootprintCity> stops) {
  final logs = stops.map((city) => math.log(city.count + 1));
  final low = logs.reduce(math.min);
  final high = logs.reduce(math.max);
  if (high - low < 1e-9) {
    return 0.5;
  }
  return ((math.log(count + 1) - low) / (high - low)).clamp(0.0, 1.0);
}

/// 邮戳上的张数：1000 以上写成 1.2k、1 万以上写成 12k，保持两三个字符宽。
String imCompactCount(int count) {
  if (count < 1000) {
    return '$count';
  }
  if (count < 10000) {
    final value = (count / 100).round() / 10;
    return '${value == value.roundToDouble() ? value.toInt() : value}k';
  }
  return '${(count / 1000).round()}k';
}
