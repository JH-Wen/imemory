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

/// 一座城市在星图上占的那一块（邮戳 + 底下的城市名），互相推开时按它算。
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
/// 只是预览——方位是大致的（挨得近的两座会被推开并排），想看准确位置点进完整地图。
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
                final widths = [for (final stop in stops) imFootprintNodeWidth(stop.name, stop.count, scaler)];
                final size = Size(constraints.maxWidth, imFootprintHeight(widths, constraints.maxWidth, _canvasHeight));
                final positions = imFootprintLayout(stops, size, widths: widths);
                return SizedBox(
                  height: size.height,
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

/// 画布高度：默认 [base]；窄屏上长名字多、按最宽的名字排格位都排不下时加高（加到格位够为止），
/// 保证 [imFootprintLayout] 的第 4 步一定能把邮戳摆开。
double imFootprintHeight(List<double> widths, double width, double base) {
  if (widths.isEmpty) {
    return base;
  }
  final widest = widths.reduce(math.max);
  final columns = math.max(1, ((width - 12) / widest).floor());
  final rows = (widths.length / columns).ceil();
  return math.max(base, rows * _node.height + 6);
}

/// 星图上摆哪几座：不超过 [imFootprintMaxCities] 时全摆；超了留照片多的，再按到访先后排回去。
List<ImFootprintCity> imFootprintStops(List<ImFootprintCity> cities) {
  if (cities.length <= imFootprintMaxCities) {
    return cities;
  }
  final kept = ([...cities]..sort((a, b) => b.count.compareTo(a.count))).take(imFootprintMaxCities).toSet();
  return cities.where(kept.contains).toList(growable: false);
}

/// 把城市摆进 [size] 这块画布，返回每座城市邮戳的圆心（与 [cities] 一一对应）。
///
/// 1. 等距圆柱投影：经度乘以这些城市平均纬度的余弦，北在上，缩放到画布并在两个方向上居中；
/// 2. 互相压着的两两推开（往重叠少的方向各让一半），推出界的收回来，最多 160 轮；
/// 3. 还压着的挪到最近的空处。
/// 推开后方位只是大致的，所以界面上称为「预览」。
///
/// [widths] 是每个节点的实际宽度（按名字量出来的，见 [imFootprintNodeWidth]）；不传时都按默认宽度。
@visibleForTesting
List<Offset> imFootprintLayout(List<ImFootprintCity> cities, Size size, {List<double>? widths}) {
  if (cities.isEmpty) {
    return const [];
  }
  final w = widths ?? List<double>.filled(cities.length, _node.width);
  final widest = w.reduce(math.max);
  double leftOf(int i) => w[i] / 2 + 6;
  double rightOf(int i) => math.max(leftOf(i), size.width - w[i] / 2 - 6);
  final meanLat = cities.map((city) => city.latitude).reduce((a, b) => a + b) / cities.length;
  final squeeze = math.cos(meanLat * math.pi / 180).abs().clamp(0.2, 1.0);
  final projected = [for (final city in cities) Offset(city.longitude * squeeze, -city.latitude)];
  final minX = projected.map((p) => p.dx).reduce(math.min);
  final maxX = projected.map((p) => p.dx).reduce(math.max);
  final minY = projected.map((p) => p.dy).reduce(math.min);
  final maxY = projected.map((p) => p.dy).reduce(math.max);

  final left = widest / 2 + 6;
  final right = math.max(left, size.width - widest / 2 - 6);
  const top = _nodeTop + 4;
  final bottom = math.max(top, size.height - (_node.height - _nodeTop) - 2);
  final spanX = maxX - minX;
  final spanY = maxY - minY;
  final scale = math.min(
    spanX < 1e-9 ? double.infinity : (right - left) / spanX,
    spanY < 1e-9 ? double.infinity : (bottom - top) / spanY,
  );
  final effective = scale.isFinite ? scale : 1.0;
  final offsetX = left + ((right - left) - spanX * effective) / 2;
  final offsetY = top + ((bottom - top) - spanY * effective) / 2;
  final positions = [
    for (final p in projected) Offset(offsetX + (p.dx - minX) * effective, offsetY + (p.dy - minY) * effective),
  ];

  for (var round = 0; round < 160; round++) {
    var moved = false;
    for (var i = 0; i < positions.length; i++) {
      for (var j = i + 1; j < positions.length; j++) {
        final delta = positions[j] - positions[i];
        final pairWidth = (w[i] + w[j]) / 2;
        final overlapX = pairWidth - delta.dx.abs();
        final overlapY = _node.height - delta.dy.abs();
        if (overlapX <= 0 || overlapY <= 0) {
          continue;
        }
        moved = true;
        // 完全叠在一点上时按下标定方向，结果稳定、不随机抖动。
        if (overlapX / pairWidth < overlapY / _node.height) {
          final sign = delta.dx > 0 || (delta.dx == 0 && j.isEven) ? 1.0 : -1.0;
          positions[i] = positions[i].translate(-sign * overlapX / 2, 0);
          positions[j] = positions[j].translate(sign * overlapX / 2, 0);
        } else {
          final sign = delta.dy > 0 || (delta.dy == 0 && j.isEven) ? 1.0 : -1.0;
          positions[i] = positions[i].translate(0, -sign * overlapY / 2);
          positions[j] = positions[j].translate(0, sign * overlapY / 2);
        }
      }
    }
    for (var i = 0; i < positions.length; i++) {
      positions[i] = Offset(positions[i].dx.clamp(leftOf(i), rightOf(i)), positions[i].dy.clamp(top, bottom));
    }
    if (!moved) {
      break;
    }
  }

  // 3. 城市扎堆在一角时（关东、关西 + 一座远方城市）两两推开推不干净：还压着的按顺序挪到
  //    离它最近的空处（画布上每隔 6 像素一个候选点）。实在没有空处才保留原位。
  final lattice = [
    for (var y = top; y <= bottom; y += 6)
      for (var x = 6.0; x <= size.width - 6; x += 6) Offset(x, y),
  ];
  final taken = <Rect>[];
  bool free(Offset at, int i) {
    if (at.dx < leftOf(i) || at.dx > rightOf(i)) {
      return false;
    }
    final node = _nodeAt(at, w[i]).deflate(0.5);
    return !taken.any((other) => other.overlaps(node));
  }

  var crowded = false;
  for (var i = 0; i < positions.length; i++) {
    if (!free(positions[i], i)) {
      Offset? nearest;
      var best = double.infinity;
      for (final at in lattice) {
        final distance = (at - positions[i]).distanceSquared;
        if (distance < best && free(at, i)) {
          nearest = at;
          best = distance;
        }
      }
      if (nearest != null) {
        positions[i] = nearest;
      } else {
        crowded = true;
      }
    }
    taken.add(_nodeAt(positions[i], w[i]));
  }
  if (!crowded) {
    return positions;
  }

  // 4. 先放好的城市把空处切碎了（第三步按顺序贪心，前面的不会再挪）：整组改用不重叠的格位。
  //    格子间距不小于一块邮戳，所以只要格位够就一定不压；城市按投影位置从上到下、从左到右
  //    依次落进离它最近的空格，方位关系大致保留。格位不够时见第 5 步。
  final columns = math.max(1, ((right - left) / widest).floor() + 1);
  final rows = math.max(1, ((bottom - top) / _node.height).floor() + 1);
  final order = List<int>.generate(positions.length, (i) => i)
    ..sort((a, b) {
      final byY = projected[a].dy.compareTo(projected[b].dy);
      return byY != 0 ? byY : projected[a].dx.compareTo(projected[b].dx);
    });
  if (columns * rows < positions.length) {
    // 5. 按最宽的名字算格位不够时，按各自宽度一行一行排（从上到下、从左到右），每行居中。
    //    只在调用方没有按 [imFootprintHeight] 加高画布时才会走到。
    final flowed = List<Offset>.of(positions);
    final lines = <List<int>>[[]];
    var used = 0.0;
    for (final i in order) {
      if (lines.last.isNotEmpty && used + w[i] > size.width - 12) {
        lines.add([]);
        used = 0;
      }
      lines.last.add(i);
      used += w[i];
    }
    for (var r = 0; r < lines.length; r++) {
      final lineWidth = lines[r].fold(0.0, (sum, i) => sum + w[i]);
      var x = math.max(6.0, (size.width - lineWidth) / 2);
      for (final i in lines[r]) {
        flowed[i] = Offset(x + w[i] / 2, top + r * _node.height);
        x += w[i];
      }
    }
    return flowed;
  }
  final slots = [
    for (var r = 0; r < rows; r++)
      for (var c = 0; c < columns; c++)
        Offset(
          columns == 1 ? (left + right) / 2 : left + (right - left) * c / (columns - 1),
          rows == 1 ? (top + bottom) / 2 : top + (bottom - top) * r / (rows - 1),
        ),
  ];
  final used = <int>{};
  final snapped = List<Offset>.of(positions);
  for (final i in order) {
    var bestSlot = -1;
    var best = double.infinity;
    for (var k = 0; k < slots.length; k++) {
      if (used.contains(k)) {
        continue;
      }
      final distance = (slots[k] - positions[i]).distanceSquared;
      if (distance < best) {
        best = distance;
        bestSlot = k;
      }
    }
    used.add(bestSlot);
    snapped[i] = slots[bestSlot];
  }
  return snapped;
}

/// 一座城市占的那一块：圆心在顶边往下 [_nodeTop] 处，名字在圆点下方。
Rect _nodeAt(Offset at, double width) => Rect.fromLTWH(at.dx - width / 2, at.dy - _nodeTop, width, _node.height);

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
