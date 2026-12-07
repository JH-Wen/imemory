import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_sheet.dart';
import 'package:immich_mobile/imemory/widgets/im_timeline_header.dart';
import 'package:immich_mobile/presentation/widgets/bottom_sheet/trash_bottom_sheet.widget.dart';
import 'package:immich_mobile/presentation/widgets/timeline/timeline.widget.dart';
import 'package:immich_mobile/providers/infrastructure/action.provider.dart';
import 'package:immich_mobile/providers/infrastructure/timeline.provider.dart';
import 'package:immich_mobile/providers/server_info.provider.dart';
import 'package:immich_mobile/providers/user.provider.dart';

/// 回收站。
///
/// 上游把「清空 / 全部恢复」藏在右上角的三点菜单里，保留天数是一行小字；这里把它们
/// 收进时间线顶上的一张纸签：一枚沙漏、一句保留天数、两个直接可点的动作。
/// 照片网格、多选与底部操作栏仍然是上游的 `Timeline`。
class ImTrashPage extends StatelessWidget {
  const ImTrashPage({super.key});

  /// 纸签所在 sliver 的高度（含上下留白），供时间线计算滚动条吸附偏移。
  static const double _noticeExtent = 132;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [
        timelineServiceProvider.overrideWith((ref) {
          final user = ref.watch(currentUserProvider);
          if (user == null) {
            throw Exception('User must be logged in to access trash');
          }

          final timelineService = ref.watch(timelineFactoryProvider).trash(user.id);
          ref.onDispose(timelineService.dispose);
          return timelineService;
        }),
      ],
      child: Timeline(
        appBar: ImTimelineHeader(title: ImStrings.of(context)('trash.title'), eyebrow: 'iMemory · Trash'),
        topSliverWidgetHeight: _noticeExtent,
        topSliverWidget: const SliverToBoxAdapter(child: ImTrashNotice()),
        bottomSheet: const TrashBottomBar(),
      ),
    );
  }
}

/// 回收站顶部的纸签：保留天数 + 全部恢复 / 清空。
class ImTrashNotice extends ConsumerWidget {
  const ImTrashNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final days = ref.watch(serverInfoProvider.select((v) => v.serverConfig.trashDays));
    final empty = ref.watch(timelineServiceProvider.select((service) => service.totalAssets)) == 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(ImSpace.page, ImSpace.md, ImSpace.page, ImSpace.lg),
      child: Container(
        padding: const EdgeInsets.fromLTRB(ImSpace.lg, ImSpace.md, ImSpace.md, ImSpace.md),
        decoration: BoxDecoration(
          color: colors.terracottaWash.withValues(alpha: colors.brightness == Brightness.dark ? 0.6 : 0.7),
          borderRadius: BorderRadius.circular(ImRadius.lg),
          border: Border.all(color: colors.terracotta.withValues(alpha: 0.18), width: 0.8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ImIcon(ImGlyph.clock, size: 18, color: colors.terracottaDeep, strokeWidth: 1.6),
                const SizedBox(width: ImSpace.sm),
                Expanded(
                  child: Text(
                    strings('trash.notice', args: {'n': days}),
                    style: ImType.bodySmall.copyWith(color: colors.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ImSpace.md),
            Row(
              children: [
                Expanded(
                  child: _NoticeAction(
                    glyph: ImGlyph.refresh,
                    label: strings('trash.restoreAll'),
                    onTap: empty ? null : () => unawaited(_restoreAll(context, ref)),
                  ),
                ),
                const SizedBox(width: ImSpace.sm),
                Expanded(
                  child: _NoticeAction(
                    glyph: ImGlyph.trash,
                    label: strings('trash.empty'),
                    destructive: true,
                    onTap: empty ? null : () => unawaited(_emptyTrash(context, ref)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _restoreAll(BuildContext context, WidgetRef ref) async {
    final strings = ImStrings.of(context);
    final ok = await showImConfirm(
      context: context,
      title: strings('trash.restoreAll'),
      body: strings('trash.restoreConfirm'),
      icon: ImGlyph.refresh,
    );
    if (!ok || !context.mounted) {
      return;
    }
    await _run(context, ref, ref.read(actionProvider.notifier).restoreAllTrash, 'trash.restored');
  }

  Future<void> _emptyTrash(BuildContext context, WidgetRef ref) async {
    final strings = ImStrings.of(context);
    final ok = await showImConfirm(
      context: context,
      title: strings('trash.empty'),
      body: strings('trash.emptyConfirm'),
      icon: ImGlyph.trash,
      destructive: true,
    );
    if (!ok || !context.mounted) {
      return;
    }
    await _run(context, ref, ref.read(actionProvider.notifier).emptyTrash, 'trash.emptied');
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<ActionResult> Function(String userId) action,
    String successKey,
  ) async {
    final user = ref.read(currentUserProvider);
    if (user == null) {
      return;
    }
    final strings = ImStrings.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final result = await action(user.id);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(result.success ? strings(successKey, args: {'n': result.count}) : strings('common.failed')),
      ),
    );
  }
}

class _NoticeAction extends StatelessWidget {
  const _NoticeAction({required this.glyph, required this.label, this.onTap, this.destructive = false});

  final ImGlyph glyph;
  final String label;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final foreground = destructive ? colors.terracottaDeep : colors.ink;
    return Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: ImPress(
        onTap: onTap,
        borderRadius: ImRadius.brPill,
        child: Container(
          height: 40,
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: 0.9),
            borderRadius: ImRadius.brPill,
            border: Border.all(color: colors.line.withValues(alpha: 0.8), width: 0.8),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ImIcon(glyph, size: 15, color: foreground, strokeWidth: 1.6),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ImType.label.copyWith(color: foreground, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
