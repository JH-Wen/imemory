import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';

@immutable
class ImSegment<T> {
  const ImSegment({required this.value, required this.label, required this.icon});

  final T value;
  final String label;
  final ImGlyph icon;
}

/// 等宽分段选择器：一枚会滑动的实心滑块，图标与文字水平排列。
///
/// 每一段都由 [Expanded] 强制撑满 1/n 宽；滑块用 [AnimatedPositioned] 在段之间移动，
/// 而不是让选中态自己缩成一小块。切换时只动位置与颜色，不重排文字，避免标签抖动。
class ImSegmented<T> extends StatelessWidget {
  const ImSegmented({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.height = 48,
  });

  final List<ImSegment<T>> segments;
  final T value;
  final ValueChanged<T> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final reduce = ImMotion.reduced(context);
    final index = segments.indexWhere((segment) => segment.value == value);
    final selected = index < 0 ? 0 : index;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Stack 在内边距 4 之后，滑块只能用去掉左右内边距的内宽。
        final segmentWidth = (constraints.maxWidth - 8) / segments.length;
        return Container(
          height: height,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: colors.surfaceMuted.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(ImRadius.md),
            border: Border.all(color: colors.line.withValues(alpha: 0.7), width: 0.8),
          ),
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: reduce ? Duration.zero : ImMotion.fast,
                curve: ImMotion.enter,
                left: selected * segmentWidth,
                top: 0,
                bottom: 0,
                width: segmentWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.sage,
                    borderRadius: BorderRadius.circular(ImRadius.md - 5),
                    boxShadow: [
                      BoxShadow(
                        color: colors.shadow.withValues(alpha: 0.30),
                        blurRadius: 10,
                        spreadRadius: -4,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (final segment in segments)
                    Expanded(
                      child: ImPress(
                        onTap: () => onChanged(segment.value),
                        borderRadius: BorderRadius.circular(ImRadius.md - 5),
                        pressedScale: 0.98,
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ImIcon(
                                segment.icon,
                                size: 15,
                                color: segment.value == value ? colors.onSage : colors.inkFaint,
                                strokeWidth: 1.6,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  segment.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: ImType.label.copyWith(
                                    color: segment.value == value ? colors.onSage : colors.inkSoft,
                                    fontWeight: segment.value == value ? FontWeight.w600 : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 一圈会从 12 点方向长出来的进度环。中间可以放任意内容（数字、图标）。
class ImProgressRing extends StatelessWidget {
  const ImProgressRing({
    super.key,
    required this.value,
    required this.child,
    this.size = 128,
    this.stroke = 7,
    this.color,
    this.trackColor,
    this.semanticLabel,
  });

  final double value;
  final Widget child;
  final double size;
  final double stroke;
  final Color? color;
  final Color? trackColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final reduce = ImMotion.reduced(context);
    return Semantics(
      label: semanticLabel,
      value: '${(value.clamp(0, 1) * 100).round()}%',
      child: SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
          duration: reduce ? Duration.zero : ImMotion.slow,
          curve: ImMotion.enter,
          builder: (context, animated, child) => CustomPaint(
            painter: _RingPainter(
              value: animated,
              stroke: stroke,
              color: color ?? colors.sage,
              track: trackColor ?? colors.surfaceMuted,
            ),
            child: child,
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.value, required this.stroke, required this.color, required this.track});

  final double value;
  final double stroke;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - stroke / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, base);
    if (value <= 0) {
      return;
    }
    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value, false, arc);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.value != value || old.color != color || old.track != track || old.stroke != stroke;
}

/// 一枚紧凑的状态胶囊：小图标 + 一句话。用于「正在备份」「已完成」「已暂停」。
class ImStatusPill extends StatelessWidget {
  const ImStatusPill({
    super.key,
    required this.icon,
    required this.label,
    this.color,
    this.background,
    this.onTap,
    this.trailing,
  });

  final ImGlyph icon;
  final String label;
  final Color? color;
  final Color? background;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final foreground = color ?? colors.sageDeep;
    return ImPress(
      onTap: onTap,
      borderRadius: ImRadius.brPill,
      haptic: onTap != null,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
        decoration: BoxDecoration(
          color: background ?? colors.sageWash.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(ImRadius.pill),
          border: Border.all(color: foreground.withValues(alpha: 0.16), width: 0.7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ImIcon(icon, size: 13, color: foreground, strokeWidth: 1.7),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ImType.caption.copyWith(color: foreground, fontSize: 10.5, letterSpacing: 0.1),
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 6), trailing!],
          ],
        ),
      ),
    );
  }
}

/// 设置页 / 备份页共用的一行：纸白圆图标 + 标题 + 说明 + 右侧动作。
class ImActionRow extends StatelessWidget {
  const ImActionRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.showChevron = true,
    this.tint,
    this.padding = const EdgeInsets.symmetric(horizontal: ImSpace.lg, vertical: 13),
  });

  final ImGlyph icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showChevron;
  final Color? tint;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final foreground = tint ?? colors.sageDeep;
    return ImPress(
      onTap: onTap,
      borderRadius: BorderRadius.circular(ImRadius.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: padding,
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: (tint ?? colors.sage).withValues(alpha: 0.10), shape: BoxShape.circle),
                alignment: Alignment.center,
                child: ImIcon(icon, size: 18, color: foreground, strokeWidth: 1.6),
              ),
              const SizedBox(width: ImSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ImType.body.copyWith(color: colors.ink, fontSize: 14.5, fontWeight: FontWeight.w500),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 10.5),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: ImSpace.md), trailing!],
              if (showChevron && trailing == null)
                ImIcon(ImGlyph.chevronRight, size: 15, color: colors.inkFaint.withValues(alpha: 0.85)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 一组行之间的细分割线，左侧从图标右侧开始，避免把圆图标切断。
class ImRowDivider extends StatelessWidget {
  const ImRowDivider({super.key, this.inset = 66});

  final double inset;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: inset, right: ImSpace.lg),
      child: Divider(color: context.im.line.withValues(alpha: 0.7), height: 0.8),
    );
  }
}
