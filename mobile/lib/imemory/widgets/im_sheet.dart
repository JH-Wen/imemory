import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';

/// 纸面底部面板。与菜单同一套语言：圆角、纸白、顶部一枚短拖拽条。
Future<T?> showImSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useRootNavigator = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useRootNavigator: useRootNavigator,
    backgroundColor: Colors.transparent,
    barrierColor: context.im.overlay,
    builder: (sheetContext) => ImSheetBody(child: builder(sheetContext)),
  );
}

class ImSheetBody extends StatelessWidget {
  const ImSheetBody({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.xxl),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: ImWash(
          accent: ImWashAccent.gold,
          texture: false,
          child: Padding(
            padding: padding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: ImSpace.lg),
                    decoration: BoxDecoration(
                      color: context.im.line,
                      borderRadius: BorderRadius.circular(ImRadius.pill),
                    ),
                  ),
                ),
                // 键盘弹起后可用高度变小，内容放进 Flexible，里面可滚动的面板才能收缩而不是溢出。
                Flexible(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// iMemory 的确认 / 说明弹窗：顶部一枚圆图标，标题与正文分层，动作按钮右对齐。
Future<bool> showImConfirm({
  required BuildContext context,
  required String title,
  String? body,
  String? confirmLabel,
  String? cancelLabel,
  ImGlyph icon = ImGlyph.info,
  bool destructive = false,
}) async {
  final strings = ImStrings.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final colors = dialogContext.im;
      final foreground = destructive ? colors.terracottaDeep : colors.sageDeep;
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: ImSpace.xxl),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(ImSpace.xxl, ImSpace.xxl, ImSpace.xxl, ImSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: foreground.withValues(alpha: 0.12), shape: BoxShape.circle),
                alignment: Alignment.center,
                child: ImIcon(icon, size: 21, color: foreground, strokeWidth: 1.6),
              ),
              const SizedBox(height: ImSpace.lg),
              Text(title, style: ImType.title.copyWith(color: colors.ink)),
              if (body != null) ...[
                const SizedBox(height: ImSpace.sm),
                Text(body, style: ImType.bodySmall.copyWith(color: colors.inkSoft)),
              ],
              const SizedBox(height: ImSpace.xxl),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: Text(cancelLabel ?? strings('common.cancel')),
                  ),
                  const SizedBox(width: ImSpace.sm),
                  FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    style: destructive ? FilledButton.styleFrom(backgroundColor: colors.terracottaDeep) : null,
                    child: Text(confirmLabel ?? strings('common.confirm')),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  return result ?? false;
}

/// 一个用图标、标题和一句说明构成的空状态；需要行动时在下面给一个按钮。
class ImEmptyState extends StatelessWidget {
  const ImEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final ImGlyph icon;
  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: ImSpace.xxxl, vertical: compact ? ImSpace.xl : ImSpace.huge),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 56 : 68,
            height: compact ? 56 : 68,
            decoration: BoxDecoration(color: colors.sageWash.withValues(alpha: 0.7), shape: BoxShape.circle),
            alignment: Alignment.center,
            child: ImIcon(icon, size: compact ? 24 : 28, color: colors.sageDeep, strokeWidth: 1.4),
          ),
          const SizedBox(height: ImSpace.lg),
          Text(
            title,
            textAlign: TextAlign.center,
            style: ImType.title.copyWith(color: colors.ink, fontSize: 18),
          ),
          if (body != null) ...[
            const SizedBox(height: ImSpace.xs),
            Text(
              body!,
              textAlign: TextAlign.center,
              style: ImType.bodySmall.copyWith(color: colors.inkFaint),
            ),
          ],
          if (onAction != null && actionLabel != null) ...[
            const SizedBox(height: ImSpace.xl),
            FilledButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

/// 弹窗 / 面板顶部的小标题，配合 [ImSheetBody] 使用。
class ImSheetHeader extends StatelessWidget {
  const ImSheetHeader({super.key, required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Padding(
      padding: const EdgeInsets.only(bottom: ImSpace.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: ImType.title.copyWith(color: colors.ink)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: ImType.bodySmall.copyWith(color: colors.inkFaint)),
                ],
              ],
            ),
          ),
          if (trailing != null)
            trailing!
          else
            ImCircleButton(
              icon: const ImIcon(ImGlyph.close, size: 17),
              size: 36,
              onTap: () => Navigator.of(context).maybePop(),
            ),
        ],
      ),
    );
  }
}
