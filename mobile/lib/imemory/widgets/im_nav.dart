import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_photo.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';

/// 首页右下角那颗「记忆光圈」。它是整个 App 唯一的常驻导航入口。
class ImNavOrb extends StatelessWidget {
  const ImNavOrb({super.key, required this.onTap, this.hasMemory = true, this.label, this.diameter = 58});

  final VoidCallback onTap;
  final bool hasMemory;
  final String? label;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Semantics(
      button: true,
      label: label ?? 'Menu',
      child: SizedBox(
        width: diameter + 24,
        height: diameter + 24,
        child: Stack(
          alignment: Alignment.center,
          children: [
            ImBreath(
              scale: 1.16,
              opacity: 0.5,
              child: Container(
                width: diameter + 16,
                height: diameter + 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [colors.sage.withValues(alpha: 0.30), colors.sage.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
            ImPress(
              onTap: onTap,
              borderRadius: ImRadius.brPill,
              pressedScale: 0.92,
              child: Container(
                width: diameter,
                height: diameter,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [colors.sage, colors.sageDeep],
                  ),
                  border: Border.all(color: colors.highlight.withValues(alpha: 0.35), width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: colors.shadow.withValues(alpha: 0.55),
                      blurRadius: 26,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: ImIcon(ImGlyph.aperture, size: diameter * 0.46, color: colors.onSage, strokeWidth: 1.5),
              ),
            ),
            if (hasMemory)
              Positioned(
                right: 12,
                top: 10,
                child: ImBreath(
                  scale: 1.35,
                  opacity: 0.7,
                  period: const Duration(milliseconds: 2600),
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(color: colors.gold, shape: BoxShape.circle),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

@immutable
class ImMenuEntry {
  const ImMenuEntry({required this.icon, required this.label, required this.caption, required this.onTap, this.count});

  final ImGlyph icon;
  final String label;
  final String caption;
  final int? count;
  final VoidCallback onTap;
}

/// 展开后的整块菜单。它从右侧滑入，首页在背后缩小、模糊，用户的注意力只落在菜单上。
class ImMenuPanel extends StatelessWidget {
  const ImMenuPanel({
    super.key,
    required this.progress,
    required this.entries,
    required this.onClose,
    required this.title,
    required this.subtitle,
    this.footer,
    this.wordmark = 'iMemory',
  });

  final Animation<double> progress;
  final List<ImMenuEntry> entries;
  final VoidCallback onClose;
  final String title;
  final String subtitle;
  final Widget? footer;
  final String wordmark;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    // 菜单从 6 项增加到 7 项后，常规行距会把最后一项挤到页脚下面。
    final compact = entries.length > 6;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth * 0.88).clamp(280.0, 380.0);
        return AnimatedBuilder(
          animation: progress,
          builder: (context, _) {
            final t = Curves.easeOutCubic.transform(progress.value.clamp(0, 1));
            return Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    onTap: onClose,
                    behavior: HitTestBehavior.opaque,
                    child: ColoredBox(color: colors.overlay.withValues(alpha: colors.overlay.a * t * 0.9)),
                  ),
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  bottom: 0,
                  width: width,
                  child: Transform.translate(
                    offset: Offset(width * (1 - t) * 0.35, 0),
                    child: Opacity(
                      opacity: t,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.horizontal(left: Radius.circular(ImRadius.xxl)),
                        child: ImWash(
                          accent: ImWashAccent.terracotta,
                          child: Material(
                            color: colors.canvas.withValues(alpha: 0.72),
                            child: SafeArea(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(ImSpace.xxl, ImSpace.sm, ImSpace.xxl, ImSpace.xxl),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          wordmark,
                                          style: ImType.title.copyWith(
                                            color: colors.ink,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: -0.3,
                                          ),
                                        ),
                                        const SizedBox(width: ImSpace.sm),
                                        ImScribble(width: 30, height: 10, color: colors.terracotta),
                                        const Spacer(),
                                        ImCircleButton(
                                          icon: const ImIcon(ImGlyph.close, size: 17),
                                          onTap: onClose,
                                          size: 44,
                                          semanticLabel: strings('common.close'),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: compact ? ImSpace.md : ImSpace.xl),
                                    Text(title, style: ImType.hero.copyWith(color: colors.ink)),
                                    const SizedBox(height: ImSpace.xs),
                                    Text(subtitle, style: ImType.bodySmall.copyWith(color: colors.inkFaint)),
                                    SizedBox(height: compact ? ImSpace.sm : ImSpace.lg),
                                    Expanded(
                                      child: ListView.separated(
                                        padding: EdgeInsets.zero,
                                        physics: const BouncingScrollPhysics(),
                                        itemCount: entries.length,
                                        separatorBuilder: (_, _) => Padding(
                                          padding: EdgeInsets.symmetric(vertical: compact ? 0.5 : 2),
                                          child: ImRule(color: colors.line.withValues(alpha: 0.65)),
                                        ),
                                        itemBuilder: (context, index) => _MenuRow(
                                          entry: entries[index],
                                          index: index,
                                          progress: progress,
                                          compact: compact,
                                        ),
                                      ),
                                    ),
                                    if (footer != null) ...[const SizedBox(height: ImSpace.sm), footer!],
                                    const SizedBox(height: ImSpace.md),
                                    Row(
                                      children: [
                                        Container(
                                          width: 5,
                                          height: 5,
                                          decoration: BoxDecoration(color: colors.gold, shape: BoxShape.circle),
                                        ),
                                        const SizedBox(width: ImSpace.sm),
                                        Text(
                                          'iMEMORY',
                                          style: ImType.eyebrow.copyWith(color: colors.inkFaint, fontSize: 9),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.entry, required this.index, required this.progress, this.compact = false});

  final ImMenuEntry entry;
  final int index;
  final Animation<double> progress;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final child = ImPress(
      onTap: entry.onTap,
      borderRadius: ImRadius.brMd,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 6 : 10),
        child: Row(
          children: [
            Container(
              width: compact ? 42 : 46,
              height: compact ? 42 : 46,
              decoration: BoxDecoration(
                color: colors.surface.withValues(alpha: 0.8),
                shape: BoxShape.circle,
                border: Border.all(color: colors.line.withValues(alpha: 0.7), width: 0.8),
              ),
              alignment: Alignment.center,
              child: ImIcon(entry.icon, size: compact ? 19 : 21, color: colors.sageDeep, strokeWidth: 1.6),
            ),
            const SizedBox(width: ImSpace.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(entry.label, style: ImType.title.copyWith(color: colors.ink)),
                      if (entry.count != null) ...[
                        const SizedBox(width: ImSpace.sm),
                        Text('${entry.count}', style: ImType.caption.copyWith(color: colors.inkFaint)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    entry.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ImType.caption.copyWith(color: colors.inkFaint),
                  ),
                ],
              ),
            ),
            ImIcon(ImGlyph.chevronRight, size: 16, color: colors.inkFaint.withValues(alpha: 0.8)),
          ],
        ),
      ),
    );
    if (ImMotion.reduced(context)) {
      return child;
    }
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final start = (0.18 + index * 0.07).clamp(0.0, 0.65);
        final t = ((progress.value - start) / 0.55).clamp(0.0, 1.0);
        final curved = Curves.easeOutCubic.transform(t);
        return Opacity(
          opacity: curved,
          child: Transform.translate(offset: Offset(18 * (1 - curved), 0), child: child),
        );
      },
      child: child,
    );
  }
}

/// 首页背后的「让位」效果：菜单打开时内容缩小、变暗、轻微模糊。
class ImBackdropFocus extends StatelessWidget {
  const ImBackdropFocus({super.key, required this.progress, required this.child});

  final Animation<double> progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(progress.value.clamp(0, 1));
        final reduced = ImMotion.reduced(context);
        if (reduced) {
          // 「减少动态效果」下不做缩放 / 平移 / 模糊，只保留一层很淡的遮罩表明层级变化。
          return Stack(
            fit: StackFit.expand,
            children: [
              child!,
              if (t > 0.01) ColoredBox(color: context.im.overlay.withValues(alpha: 0.12 * t)),
            ],
          );
        }
        return Transform.scale(
          scale: 1 - 0.055 * t,
          child: Transform.translate(
            offset: Offset(-18 * t, 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(ImRadius.xxl * t),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  child!,
                  if (t > 0.01)
                    BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 8 * t, sigmaY: 8 * t),
                      child: ColoredBox(color: context.im.overlay.withValues(alpha: 0.18 * t)),
                    ),
                ],
              ),
            ),
          ),
        );
      },
      child: child,
    );
  }
}

/// 菜单底部的一张「最近一帧」：让展开后的页面不只是一列入口，还能看到最近的日子。
class ImMenuFooterPhoto extends StatelessWidget {
  const ImMenuFooterPhoto({super.key, required this.photo, required this.label, required this.caption, this.onTap});

  final ImPhotoRef photo;
  final String label;
  final String caption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        height: 96,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(ImRadius.lg),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ImPhoto(photo: photo, radius: 0, showVideoBadge: false),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Color(0xB316120C), Color(0x3316120C), Color(0x0016120C)],
                  ),
                ),
              ),
              Positioned(
                left: ImSpace.lg,
                bottom: ImSpace.lg,
                right: ImSpace.xxl,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label.toUpperCase(),
                      style: ImType.eyebrow.copyWith(color: const Color(0xB3FFF9EE), fontSize: 8.5),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ImType.title.copyWith(color: const Color(0xFFFFFBF3), fontSize: 17),
                    ),
                  ],
                ),
              ),
              Positioned(
                right: ImSpace.md,
                top: ImSpace.md,
                child: ImIcon(ImGlyph.sparkle, size: 14, color: colors.gold),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
