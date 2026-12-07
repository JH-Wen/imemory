import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';

/// 二级页面的统一骨架：暖纸背景 + 安全区 + 自定义页头 + 内容。
///
/// 页头只有三样东西：一个圆形返回键、一个衬线大标题、最多两个动作。不要在这里塞
/// 搜索框或过滤器——需要时它们属于页面内容的第一行，跟着内容一起滚。
class ImPage extends StatelessWidget {
  const ImPage({
    super.key,
    required this.title,
    required this.child,
    this.eyebrow,
    this.subtitle,
    this.actions = const [],
    this.onBack,
    this.showBack = true,
    this.accent = ImWashAccent.sage,
    this.texture = true,
    this.padding = false,
    this.bottomBar,
  });

  final String title;
  final Widget child;
  final String? eyebrow;
  final String? subtitle;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final bool showBack;
  final ImWashAccent accent;
  final bool texture;

  /// 是否给内容加统一页边距；网格类页面自己控制留白时设为 false。
  final bool padding;
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ImPageHeader(
          title: title,
          eyebrow: eyebrow,
          subtitle: subtitle,
          actions: actions,
          onBack: onBack ?? (Navigator.of(context).canPop() ? () => Navigator.of(context).maybePop() : null),
          showBack: showBack,
        ),
        Expanded(
          child: padding
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: ImSpace.page),
                  child: child,
                )
              : child,
        ),
        ?bottomBar,
      ],
    );

    return ImWash(
      accent: accent,
      texture: texture,
      child: SafeArea(
        bottom: false,
        child: Scaffold(backgroundColor: Colors.transparent, body: content),
      ),
    );
  }
}

class ImPageHeader extends StatelessWidget {
  const ImPageHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.actions = const [],
    this.onBack,
    this.showBack = true,
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    // 一行排完：返回键、标题、右侧的计数 / 动作。以前返回键独占一行、标题再换行放大，
    // 左上角堆了三层，右上角整片空着；现在标题紧挨返回键，右侧由计数纸签或动作收口。
    return Padding(
      padding: EdgeInsets.fromLTRB(showBack ? ImSpace.lg : ImSpace.page, ImSpace.sm, ImSpace.lg, ImSpace.md),
      // 最小高度而不是固定高度：系统放大字体时眉题 + 标题可以把页头撑高，而不是溢出。
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            if (showBack) ...[
              ImCircleButton(
                icon: const ImIcon(ImGlyph.chevronLeft, size: 19),
                onTap: onBack,
                size: 40,
                semanticLabel: strings('common.back'),
              ),
              const SizedBox(width: ImSpace.sm),
            ],
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (eyebrow != null)
                    Text(
                      eyebrow!.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ImType.eyebrow.copyWith(color: colors.inkFaint, fontSize: 9, letterSpacing: 2),
                    ),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ImType.display.copyWith(color: colors.ink, fontSize: 23, height: 1.2),
                  ),
                ],
              ),
            ),
            if (subtitle != null) ...[const SizedBox(width: ImSpace.sm), ImHeaderTag(text: subtitle!)],
            for (final action in actions) ...[const SizedBox(width: ImSpace.xs), action],
          ],
        ),
      ),
    );
  }
}

/// 页头右侧的小纸签：计数、当前语言之类的一句话状态。
class ImHeaderTag extends StatelessWidget {
  const ImHeaderTag({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return ConstrainedBox(
      // 长文案不能挤掉标题；超出一行就省略。
      constraints: const BoxConstraints(maxWidth: 120),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(color: colors.sageWash.withValues(alpha: 0.7), borderRadius: ImRadius.brPill),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: ImType.caption.copyWith(color: colors.sageDeep, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// 一个「有没有拍过照」的日期脉冲，放在首页底栏。
class ImDayPulse extends StatelessWidget {
  const ImDayPulse({super.key, required this.values, this.label});

  final List<bool> values;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(label!.toUpperCase(), style: ImType.eyebrow.copyWith(color: colors.inkFaint, fontSize: 9)),
          const SizedBox(height: ImSpace.sm),
        ],
        ImPulseDots(
          values: values,
          size: 5.5,
          spacing: 5,
          activeColor: colors.terracotta,
          inactiveColor: colors.inkFaint,
        ),
      ],
    );
  }
}

/// 纸签：一条细横线 + 标题 + 右侧的小动作。用于「最近拾起」这类分组。
class ImSectionLabel extends StatelessWidget {
  const ImSectionLabel({super.key, required this.title, this.trailing, this.count});

  final String title;
  final Widget? trailing;
  final String? count;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(title, style: ImType.headline.copyWith(color: colors.ink, fontSize: 15)),
        if (count != null) ...[
          const SizedBox(width: ImSpace.sm),
          Text(count!, style: ImType.caption.copyWith(color: colors.inkFaint)),
        ],
        const SizedBox(width: ImSpace.md),
        const Expanded(child: ImRule()),
        if (trailing != null) ...[const SizedBox(width: ImSpace.sm), trailing!],
      ],
    );
  }
}

/// 首屏读取失败时的统一提示：一个图标、一句说明、一个重试按钮。
/// 时光流与相册 / 人物详情共用，避免把数据库故障画成空态。
class ImRetryState extends StatelessWidget {
  const ImRetryState({super.key, required this.onRetry, this.padding = const EdgeInsets.all(ImSpace.huge)});

  final VoidCallback onRetry;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return Padding(
      padding: padding,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ImIcon(ImGlyph.refresh, size: 30, color: colors.inkFaint),
          const SizedBox(height: ImSpace.lg),
          Text(
            strings('common.failed'),
            textAlign: TextAlign.center,
            style: ImType.bodySmall.copyWith(color: colors.inkSoft),
          ),
          const SizedBox(height: ImSpace.lg),
          FilledButton(onPressed: onRetry, child: Text(strings('common.retry'))),
        ],
      ),
    );
  }
}
