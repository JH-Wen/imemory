import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:background_downloader/background_downloader.dart' show TaskStatus;
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/domain/models/log.model.dart';
import 'package:immich_mobile/domain/services/log.service.dart';
import 'package:immich_mobile/extensions/datetime_extensions.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/imemory/widgets/im_sheet.dart';
import 'package:immich_mobile/providers/asset_viewer/download.provider.dart';
import 'package:immich_mobile/routing/router.dart';
import 'package:immich_mobile/services/immich_logger.service.dart';
import 'package:immich_mobile/widgets/settings/beta_sync_settings/sync_status_and_actions.dart';
import 'package:intl/intl.dart';

/// 同步状态：内容仍是上游的统计与操作，外壳换成 iMemory 页头。返回时带 `true`，与上游一致。
class ImSyncStatusPage extends StatelessWidget {
  const ImSyncStatusPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ImPage(
      title: ImStrings.of(context)('system.sync'),
      eyebrow: 'iMemory · System',
      onBack: () => unawaited(context.maybePop(true)),
      child: const SyncStatusAndActions(),
    );
  }
}

/// 下载队列：每个任务仍用上游的进度行；没有任务时给一个空状态，右上角一键全部取消。
class ImDownloadsPage extends ConsumerWidget {
  const ImDownloadsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ImStrings.of(context);
    final tasks = ref.watch(downloadStateProvider.select((state) => state.taskProgress)).entries.toList();

    void cancel(String id) => unawaited(ref.read(downloadStateProvider.notifier).cancelDownload(id));

    return ImPage(
      title: strings('system.downloads'),
      eyebrow: 'iMemory · System',
      subtitle: tasks.isEmpty ? null : '${tasks.length}',
      actions: [
        if (tasks.isNotEmpty)
          ImCircleButton(
            icon: const ImIcon(ImGlyph.close, size: 17),
            onTap: () => tasks.map((task) => task.key).forEach(cancel),
            semanticLabel: strings('system.cancelAll'),
          ),
      ],
      child: tasks.isEmpty
          ? ImEmptyState(icon: ImGlyph.download, title: strings('system.noDownloads'))
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, 120),
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const SizedBox(height: ImSpace.sm),
              itemBuilder: (context, index) {
                final task = tasks[index];
                return _DownloadRow(
                  fileName: task.value.fileName,
                  progress: task.value.progress,
                  status: task.value.status,
                  onCancel: () => cancel(task.key),
                );
              },
            ),
    );
  }
}

/// 一个下载任务：文件字形、文件名、状态与一条细进度条；完成后右侧变成对勾。
class _DownloadRow extends StatelessWidget {
  const _DownloadRow({required this.fileName, required this.progress, required this.status, this.onCancel});

  final String fileName;
  final double progress;
  final TaskStatus status;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final done = status == TaskStatus.complete;
    final failed = status == TaskStatus.failed || status == TaskStatus.notFound;
    final video = RegExp(r'\.(mov|mp4|m4v|avi|mkv|webm)$', caseSensitive: false).hasMatch(fileName);
    final tint = failed ? colors.terracottaDeep : (done ? colors.sageDeep : colors.ink);
    final label = switch (status) {
      TaskStatus.running => strings('download.running'),
      TaskStatus.complete => strings('download.done'),
      TaskStatus.failed || TaskStatus.notFound => strings('download.failed'),
      TaskStatus.canceled => strings('download.canceled'),
      TaskStatus.paused => strings('download.paused'),
      TaskStatus.enqueued || TaskStatus.waitingToRetry => strings('download.waiting'),
    };
    return ImPaper(
      padding: const EdgeInsets.fromLTRB(ImSpace.md, ImSpace.md, ImSpace.sm, ImSpace.md),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: failed ? colors.terracottaWash : colors.sageWash,
              borderRadius: BorderRadius.circular(ImRadius.sm),
            ),
            alignment: Alignment.center,
            child: ImIcon(video ? ImGlyph.video : ImGlyph.photo, size: 19, color: tint),
          ),
          const SizedBox(width: ImSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ImType.bodySmall.copyWith(color: colors.ink, fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: ImSpace.sm),
                    Text(
                      done ? label : '$label · ${(progress * 100).round()}%',
                      style: ImType.caption.copyWith(color: tint, fontSize: 10.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: ImSpace.sm),
                ClipRRect(
                  borderRadius: ImRadius.brPill,
                  child: LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0),
                    minHeight: 4,
                    backgroundColor: colors.surfaceMuted,
                    color: failed ? colors.terracotta : colors.sage,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: ImSpace.xs),
          Semantics(
            button: true,
            label: strings('common.cancel'),
            child: ImPress(
              // 与上游一致：完成的那一行点对勾就从列表里移除，不必用「全部取消」连带进行中的任务。
              onTap: onCancel,
              borderRadius: ImRadius.brPill,
              child: SizedBox.square(
                dimension: 44,
                child: Center(
                  child: ImIcon(
                    done ? ImGlyph.check : ImGlyph.close,
                    size: 16,
                    color: done ? colors.sageDeep : colors.inkSoft,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 应用日志：一行一条，左侧色点表示级别；右上角清空与分享。
class ImAppLogPage extends HookWidget {
  const ImAppLogPage({super.key});

  @override
  Widget build(BuildContext context) {
    final logger = LogService.I;
    final reload = useState(false);
    final messages = useFuture(useMemoized(logger.getMessages, [reload.value]));
    return ImAppLogScreen(
      messages: messages.data ?? const [],
      loading: messages.connectionState != ConnectionState.done && messages.data == null,
      onClear: () {
        unawaited(logger.clearLogs());
        reload.value = !reload.value;
      },
      onShare: (iconContext) => unawaited(ImmichLogger.shareLogs(iconContext)),
      onOpen: (message) => unawaited(context.pushRoute(AppLogDetailRoute(logMessage: message))),
    );
  }
}

/// 日志页的纯 UI，截图与测试直接实例化。
class ImAppLogScreen extends StatelessWidget {
  const ImAppLogScreen({
    super.key,
    required this.messages,
    this.loading = false,
    this.onClear,
    this.onShare,
    this.onOpen,
    this.onBack,
  });

  final List<LogMessage> messages;
  final bool loading;
  final VoidCallback? onClear;

  /// 分享需要按钮自己的 context 来定位系统分享面板（iPad）。
  final ValueChanged<BuildContext>? onShare;
  final ValueChanged<LogMessage>? onOpen;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);
    return ImPage(
      title: strings('system.logs'),
      eyebrow: 'iMemory · System',
      subtitle: messages.isEmpty ? null : '${messages.length}',
      onBack: onBack,
      actions: [
        ImCircleButton(
          icon: const ImIcon(ImGlyph.trash, size: 17),
          onTap: onClear,
          semanticLabel: strings('system.clearLogs'),
        ),
        Builder(
          builder: (iconContext) => ImCircleButton(
            icon: const ImIcon(ImGlyph.share, size: 17),
            onTap: onShare == null ? null : () => onShare!(iconContext),
            semanticLabel: strings('system.shareLogs'),
          ),
        ),
      ],
      child: loading
          ? const Center(child: ImSpinner())
          : messages.isEmpty
          ? ImEmptyState(icon: ImGlyph.info, title: strings('system.noLogs'))
          : ImScrollFade(
              leading: 12,
              trailing: 0,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, 120),
                itemCount: messages.length,
                separatorBuilder: (_, _) => const SizedBox(height: ImSpace.sm),
                itemBuilder: (context, index) =>
                    _LogRow(message: messages[index], onTap: onOpen == null ? null : () => onOpen!(messages[index])),
              ),
            ),
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.message, this.onTap});

  final LogMessage message;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final (tint, wash) = switch (message.level) {
      LogLevel.severe || LogLevel.shout => (colors.terracottaDeep, colors.terracottaWash),
      LogLevel.warning => (colors.gold, colors.goldWash),
      LogLevel.info => (colors.sage, colors.surface),
      _ => (colors.inkFaint, colors.surface),
    };
    final lines = message.message.split('\n');
    final text = lines.length > 4 ? '${lines.take(4).join('\n')} …' : message.message;
    return ImPress(
      onTap: onTap,
      pressedScale: 0.99,
      borderRadius: BorderRadius.circular(ImRadius.md),
      child: Container(
        padding: const EdgeInsets.fromLTRB(ImSpace.md, ImSpace.md, ImSpace.md, ImSpace.md),
        decoration: BoxDecoration(
          color: wash.withValues(alpha: wash == colors.surface ? 0.9 : 0.7),
          borderRadius: BorderRadius.circular(ImRadius.md),
          border: Border.all(color: colors.line.withValues(alpha: 0.7), width: 0.8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
              ),
            ),
            const SizedBox(width: ImSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: ImType.caption.copyWith(color: colors.ink, fontFamily: 'GoogleSansCode', fontSize: 12),
                  ),
                  const SizedBox(height: ImSpace.xs),
                  Text(
                    '${DateFormat('HH:mm:ss.SSS', resolvedDateTimeLocale()).format(message.createdAt)} · ${message.logger ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: ImSpace.sm),
            ImIcon(ImGlyph.chevronRight, size: 14, color: colors.inkFaint),
          ],
        ),
      ),
    );
  }
}
