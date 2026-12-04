import 'dart:async';
import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/domain/models/album/local_album.model.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_format.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/providers/im_backup_providers.dart';
import 'package:immich_mobile/imemory/widgets/im_controls.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_motion_widgets.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/providers/background_sync.provider.dart';
import 'package:immich_mobile/providers/backup/backup.provider.dart';
import 'package:immich_mobile/providers/backup/backup_album.provider.dart';
import 'package:immich_mobile/providers/infrastructure/settings.provider.dart';
import 'package:immich_mobile/providers/permission.provider.dart';
import 'package:immich_mobile/providers/user.provider.dart';
import 'package:immich_mobile/routing/router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// 备份页的纯 UI。
///
/// 焦点只有一枚：中间那圈进度。总数、已备份、待备份是三枚并列的数字，
/// 状态一行字 + 同尺寸的图标说清楚「在做什么」。权限与高级选项默认折叠，
/// 想管的时候再展开。
class ImBackupScreen extends StatelessWidget {
  const ImBackupScreen({
    super.key,
    required this.summary,
    this.uploads = const [],
    this.selectedAlbums = 0,
    this.notificationGranted = true,
    this.batteryGranted = true,
    this.showPermissions = false,
    this.permissionsOpen = false,
    this.busy = false,
    this.active = false,
    this.onBack,
    this.onOpenOptions,
    this.onOpenAlbums,
    this.onOpenUploads,
    this.onTogglePermissions,
    this.onStart,
    this.onStop,
    this.onEnable,
    this.onToggleAutoBackup,
    this.onOpenRemainder,
    this.onNotification,
    this.onBattery,
  });

  final ImBackupSummary summary;
  final List<ImBackupUpload> uploads;
  final int selectedAlbums;
  final bool notificationGranted;
  final bool batteryGranted;
  final bool showPermissions;
  final bool permissionsOpen;
  final bool busy;

  /// 批次已经发起（可能还没收到第一帧进度）。
  final bool active;
  final VoidCallback? onBack;
  final VoidCallback? onOpenOptions;
  final VoidCallback? onOpenAlbums;
  final VoidCallback? onOpenUploads;
  final VoidCallback? onTogglePermissions;
  final VoidCallback? onStart;
  final VoidCallback? onStop;
  final VoidCallback? onEnable;
  final ValueChanged<bool>? onToggleAutoBackup;
  final VoidCallback? onOpenRemainder;
  final VoidCallback? onNotification;
  final VoidCallback? onBattery;

  @override
  Widget build(BuildContext context) {
    final strings = ImStrings.of(context);
    return ImPage(
      title: strings('backup.title'),
      eyebrow: 'iMEMORY · BACKUP',
      onBack: onBack,
      padding: false,
      actions: [
        if (onOpenOptions != null)
          ImCircleButton(
            icon: const ImIcon(ImGlyph.more, size: 19),
            onTap: onOpenOptions,
            semanticLabel: strings('backup.options'),
          ),
      ],
      child: ImScrollFade(
        leading: 10,
        trailing: 0,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, 120),
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          children: [
            _HeroCard(
              summary: summary,
              busy: busy,
              active: active,
              onStart: onStart,
              onStop: onStop,
              onEnable: onEnable,
              onToggleAutoBackup: onToggleAutoBackup,
              onOpenRemainder: onOpenRemainder,
            ),
            if (summary.error) ...[
              const SizedBox(height: ImSpace.lg),
              _ErrorCard(message: strings('backup.errorSync')),
            ],
            if (uploads.isNotEmpty) ...[
              const SizedBox(height: ImSpace.lg),
              _UploadsCard(uploads: uploads, onOpen: onOpenUploads),
            ],
            const SizedBox(height: ImSpace.lg),
            ImPaper(
              padding: EdgeInsets.zero,
              child: ImActionRow(
                icon: ImGlyph.photo,
                title: strings('backup.albums'),
                subtitle: selectedAlbums == 0
                    ? strings('backup.noSelection')
                    : strings('backup.albumCount', args: {'n': selectedAlbums}),
                onTap: onOpenAlbums,
                trailing: ImStatusPill(
                  icon: selectedAlbums == 0 ? ImGlyph.plus : ImGlyph.check,
                  label: selectedAlbums == 0 ? strings('backup.chooseAlbums') : '$selectedAlbums',
                  color: selectedAlbums == 0 ? context.im.inkSoft : context.im.sageDeep,
                ),
              ),
            ),
            if (showPermissions) ...[
              const SizedBox(height: ImSpace.lg),
              _PermissionsCard(
                open: permissionsOpen,
                notificationGranted: notificationGranted,
                batteryGranted: batteryGranted,
                onToggle: onTogglePermissions,
                onNotification: onNotification,
                onBattery: onBattery,
              ),
            ],
            if (onOpenUploads != null) ...[
              const SizedBox(height: ImSpace.md),
              Center(
                child: TextButton.icon(
                  onPressed: onOpenUploads,
                  icon: ImIcon(ImGlyph.info, size: 15, color: context.im.inkSoft),
                  label: Text(strings('backup.viewUploads')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.summary,
    required this.busy,
    required this.active,
    this.onStart,
    this.onStop,
    this.onEnable,
    this.onToggleAutoBackup,
    this.onOpenRemainder,
  });

  final ImBackupSummary summary;
  final bool busy;

  /// 批次已经发起（可能还没收到第一帧进度）。
  final bool active;
  final VoidCallback? onStart;
  final VoidCallback? onStop;
  final VoidCallback? onEnable;
  final ValueChanged<bool>? onToggleAutoBackup;
  final VoidCallback? onOpenRemainder;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final percent = summary.total <= 0 ? 0 : (summary.ratio * 100).round();
    final running = active || summary.uploading > 0 || summary.syncing;

    final (statusIcon, statusText) = _status(strings, running);
    final action = _action(context, strings);

    return ImPaper(
      padding: const EdgeInsets.fromLTRB(ImSpace.xl, ImSpace.xl, ImSpace.xl, ImSpace.xl),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy || running || summary.processing > 0)
                SizedBox(
                  width: 15,
                  height: 15,
                  child: ImSpinner(size: 15, color: summary.error ? colors.terracotta : colors.sageDeep),
                )
              else
                ImIcon(
                  statusIcon,
                  size: 15,
                  color: summary.error ? colors.terracottaDeep : colors.sageDeep,
                  strokeWidth: 1.7,
                ),
              const SizedBox(width: ImSpace.sm),
              Flexible(
                child: Text(
                  statusText,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  style: ImType.bodySmall.copyWith(
                    color: summary.error ? colors.terracottaDeep : colors.inkSoft,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: ImSpace.xl),
          ImProgressRing(
            value: summary.isComplete ? 1 : summary.ratio,
            size: 152,
            stroke: 8,
            color: summary.error ? colors.terracotta : colors.sage,
            semanticLabel: strings('backup.title'),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  summary.total <= 0 ? '—' : '$percent',
                  style: ImType.numeral.copyWith(color: colors.ink, fontSize: 42, height: 1),
                ),
                const SizedBox(height: 4),
                Text(
                  summary.isComplete ? strings('backup.done') : '%',
                  style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 10),
                ),
              ],
            ),
          ),
          const SizedBox(height: ImSpace.xl),
          Row(
            children: [
              Expanded(
                child: _Count(value: imCount(summary.total), label: strings('backup.total')),
              ),
              const _CountDivider(),
              Expanded(
                child: _Count(value: imCount(summary.backedUp), label: strings('backup.done')),
              ),
              const _CountDivider(),
              Expanded(
                child: _Count(value: imCount(summary.remaining), label: strings('backup.left')),
              ),
            ],
          ),
          if (summary.failed > 0) ...[
            const SizedBox(height: ImSpace.md),
            Text(
              strings('backup.failed', args: {'n': summary.failed}),
              style: ImType.caption.copyWith(color: colors.terracottaDeep),
            ),
          ],
          const SizedBox(height: ImSpace.xxl),
          SizedBox(width: double.infinity, child: action),
          if (onToggleAutoBackup != null) ...[
            const SizedBox(height: ImSpace.sm),
            Row(
              children: [
                ImIcon(ImGlyph.cloud, size: 15, color: colors.inkFaint),
                const SizedBox(width: ImSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(strings('backup.auto'), style: ImType.bodySmall.copyWith(color: colors.ink, fontSize: 13)),
                      const SizedBox(height: 1),
                      Text(
                        strings('backup.autoCaption'),
                        style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 9.5),
                      ),
                    ],
                  ),
                ),
                Switch(value: summary.enabled, onChanged: onToggleAutoBackup),
              ],
            ),
          ],
          if (summary.remaining > 0 && onOpenRemainder != null)
            Center(
              child: TextButton.icon(
                onPressed: onOpenRemainder,
                icon: ImIcon(ImGlyph.photo, size: 15, color: colors.inkSoft),
                label: Text(strings('backup.viewRemaining')),
              ),
            ),
        ],
      ),
    );
  }

  (ImGlyph, String) _status(ImStrings strings, bool running) {
    if (!summary.enabled) {
      return (ImGlyph.pause, strings('backup.off'));
    }
    if (summary.error) {
      return (ImGlyph.refresh, strings('backup.errorSync'));
    }
    if (summary.uploading > 0 || active) {
      return (
        ImGlyph.cloud,
        strings('backup.uploading', args: {'done': imCount(summary.backedUp), 'total': imCount(summary.total)}),
      );
    }
    if (summary.processing > 0) {
      return (ImGlyph.clock, strings('backup.preparingCount', args: {'n': summary.processing}));
    }
    if (running) {
      return (ImGlyph.refresh, strings('backup.checking'));
    }
    if (summary.failed > 0) {
      return (ImGlyph.refresh, strings('backup.failed', args: {'n': summary.failed}));
    }
    if (summary.isComplete) {
      return (ImGlyph.check, strings('backup.complete', args: {'n': imCount(summary.total)}));
    }
    if (summary.hasData && summary.remaining > 0) {
      return (ImGlyph.cloud, strings('backup.remaining', args: {'n': imCount(summary.remaining)}));
    }
    return (ImGlyph.cloud, strings('backup.unknown'));
  }

  Widget _action(BuildContext context, ImStrings strings) {
    final colors = context.im;
    if (!summary.enabled) {
      return FilledButton.icon(
        onPressed: busy ? null : onEnable,
        icon: ImIcon(ImGlyph.play, size: 15, color: colors.onSage),
        label: Text(strings('backup.enable')),
      );
    }
    if (active || summary.uploading > 0 || summary.syncing) {
      // 批次一旦发起就提供暂停；不能等第一帧上传进度，否则准备大文件期间再点会重启整批。
      return OutlinedButton.icon(
        onPressed: onStop,
        icon: ImIcon(ImGlyph.pause, size: 15, color: colors.inkSoft),
        label: Text(strings('backup.stop')),
      );
    }
    if (summary.hasData && summary.remaining == 0 && summary.processing == 0) {
      return FilledButton.icon(
        onPressed: null,
        icon: ImIcon(ImGlyph.check, size: 15, color: colors.inkFaint),
        label: Text(strings('backup.allDone')),
      );
    }
    return FilledButton.icon(
      onPressed: busy ? null : onStart,
      icon: ImIcon(ImGlyph.play, size: 15, color: colors.onSage),
      label: Text(strings('backup.start')),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: ImType.numeralSmall.copyWith(color: colors.ink, fontSize: 20)),
        const SizedBox(height: 3),
        Text(label, style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 9.5)),
      ],
    );
  }
}

class _CountDivider extends StatelessWidget {
  const _CountDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 0.8, height: 30, color: context.im.line.withValues(alpha: 0.7));
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return ImPaper(
      padding: const EdgeInsets.all(ImSpace.lg),
      color: colors.terracottaWash.withValues(alpha: colors.brightness == Brightness.dark ? 0.55 : 0.75),
      border: false,
      shadow: false,
      child: Row(
        children: [
          ImIcon(ImGlyph.refresh, size: 18, color: colors.terracottaDeep),
          const SizedBox(width: ImSpace.md),
          Expanded(
            child: Text(message, style: ImType.bodySmall.copyWith(color: colors.terracottaDeep, height: 1.45)),
          ),
        ],
      ),
    );
  }
}

class _UploadsCard extends StatelessWidget {
  const _UploadsCard({required this.uploads, this.onOpen});

  final List<ImBackupUpload> uploads;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPaper(
      padding: const EdgeInsets.all(ImSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(strings('backup.current'), style: ImType.headline.copyWith(color: colors.ink, fontSize: 13.5)),
              const Spacer(),
              if (onOpen != null)
                ImPress(
                  onTap: onOpen,
                  borderRadius: ImRadius.brPill,
                  child: Text(strings('common.seeAll'), style: ImType.caption.copyWith(color: colors.sageDeep)),
                ),
            ],
          ),
          const SizedBox(height: ImSpace.md),
          for (final upload in uploads.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: ImSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          upload.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ImType.bodySmall.copyWith(color: colors.ink, fontSize: 12.5),
                        ),
                      ),
                      const SizedBox(width: ImSpace.sm),
                      Text(upload.speed, style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 9.5)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(ImRadius.pill),
                    child: LinearProgressIndicator(
                      value: upload.failed ? 1 : upload.progress.clamp(0.0, 1.0),
                      minHeight: 4,
                      backgroundColor: colors.surfaceMuted,
                      valueColor: AlwaysStoppedAnimation(upload.failed ? colors.terracotta : colors.sage),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PermissionsCard extends StatelessWidget {
  const _PermissionsCard({
    required this.open,
    required this.notificationGranted,
    required this.batteryGranted,
    this.onToggle,
    this.onNotification,
    this.onBattery,
  });

  final bool open;
  final bool notificationGranted;
  final bool batteryGranted;
  final VoidCallback? onToggle;
  final VoidCallback? onNotification;
  final VoidCallback? onBattery;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPaper(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ImActionRow(
            icon: ImGlyph.lock,
            title: strings('backup.permissions'),
            subtitle: open ? null : strings('backup.permissionNote'),
            onTap: onToggle,
            showChevron: false,
            trailing: AnimatedRotation(
              turns: open ? 0.5 : 0,
              duration: ImMotion.resolve(context, ImMotion.fast),
              child: ImIcon(ImGlyph.chevronDown, size: 15, color: colors.inkFaint),
            ),
          ),
          AnimatedSize(
            duration: ImMotion.resolve(context, ImMotion.base),
            curve: ImMotion.enter,
            alignment: Alignment.topCenter,
            child: !open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(ImSpace.lg, 0, ImSpace.lg, ImSpace.md),
                    child: Column(
                      children: [
                        _PermissionRow(
                          icon: ImGlyph.bell,
                          title: strings('backup.notification'),
                          granted: notificationGranted,
                          onTap: onNotification,
                        ),
                        const SizedBox(height: ImSpace.sm),
                        _PermissionRow(
                          icon: ImGlyph.cloud,
                          title: strings('backup.battery'),
                          granted: batteryGranted,
                          onTap: onBattery,
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({required this.icon, required this.title, required this.granted, this.onTap});

  final ImGlyph icon;
  final String title;
  final bool granted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPress(
      onTap: granted ? null : onTap,
      borderRadius: BorderRadius.circular(ImRadius.md),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: ImSpace.md, vertical: ImSpace.sm),
        decoration: BoxDecoration(
          color: colors.surfaceMuted.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(ImRadius.md),
        ),
        child: Row(
          children: [
            ImIcon(icon, size: 16, color: granted ? colors.sageDeep : colors.inkSoft),
            const SizedBox(width: ImSpace.sm),
            Expanded(
              child: Text(title, style: ImType.bodySmall.copyWith(color: colors.ink, fontSize: 13)),
            ),
            if (granted)
              ImStatusPill(
                icon: ImGlyph.check,
                label: strings('backup.allowed'),
                color: colors.sageDeep,
                background: colors.sageWash,
              )
            else ...[
              ImStatusPill(
                icon: ImGlyph.close,
                label: strings('backup.denied'),
                color: colors.inkFaint,
                background: colors.surface,
              ),
              const SizedBox(width: ImSpace.sm),
              Text(strings('backup.openSettings'), style: ImType.caption.copyWith(color: colors.sageDeep)),
            ],
          ],
        ),
      ),
    );
  }
}

/// 生产环境的备份页：读上游 provider、驱动真实的上传，并把动作接到路由。
class ImBackupPage extends ConsumerStatefulWidget {
  const ImBackupPage({super.key});

  @override
  ConsumerState<ImBackupPage> createState() => _ImBackupPageState();
}

class _ImBackupPageState extends ConsumerState<ImBackupPage> with WidgetsBindingObserver {
  bool _busy = false;

  /// 每次开始都会领一个 token；暂停 / 关闭自动备份时让它失效。
  /// 「开始」要等一次远端同步，用户在这段时间里按下暂停，同步回来后就不能再上传。
  int _startToken = 0;
  bool _permissionsOpen = false;
  bool? _syncSuccess;
  Timer? _poll;
  int _syncEpoch = 0;
  int _idleTicks = 0;
  bool _active = false;
  bool _refreshing = false;
  bool _wasProcessing = false;
  bool _startQueued = false;

  /// 开关的本地意图。写库是异步的，关掉后配置快照还会短暂为 true；
  /// 排队的回调必须看这个值，才不会在写库完成前把上传重新拉起来。
  bool _autoBackupEnabled = true;
  Future<bool>? _syncFuture;

  @override
  void initState() {
    super.initState();
    unawaited(WakelockPlus.enable());
    _autoBackupEnabled = ref.read(appConfigProvider).backup.enabled;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_initialize()));
    // 计数只在 getBackupStatus 时回写；页面前台时每两秒补一次，哈希 / 上传结束能及时反映。
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _pollTick());
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(WakelockPlus.disable());
    super.dispose();
  }

  Future<void> _refreshCounts() async {
    if (!mounted || _refreshing) {
      return;
    }
    final user = ref.read(currentUserProvider);
    if (user == null) {
      return;
    }
    _refreshing = true;
    try {
      await ref.read(backupProvider.notifier).getBackupStatus(user.id);
    } catch (_) {
      // 页面前台轮询失败不打扰用户；下一轮再试。
    } finally {
      _refreshing = false;
    }
  }

  /// 上传期间 provider 自己按成功回调更新，轮询会用尚未同步的本地表覆盖它，
  /// 让进度看起来倒退；所以上传 / 同步时只补哈希计数。空闲时每 10 秒对一次账：
  /// 最后一张的 WebSocket 落库可能晚于任何固定延时，只有持续对账能收敛。
  void _pollTick() {
    if (!mounted) {
      return;
    }
    final state = ref.read(backupProvider);
    final processing = state.processingCount > 0;
    // 失败项会一直留在 uploadItems 里，不能当成「还在上传」；准备大文件时 uploadItems
    // 又可能短暂为空，所以还要看本页的 active 标志。
    final uploading = state.uploadItems.values.any((item) => item.isFailed != true);
    final running = ref.read(imBackupRunProvider) > 0;
    if (uploading || state.isSyncing || _active || running) {
      _wasProcessing = processing;
      _idleTicks = 0;
      return;
    }
    if (processing) {
      _wasProcessing = true;
      _idleTicks = 0;
      unawaited(_refreshCounts());
      return;
    }
    if (_wasProcessing) {
      _wasProcessing = false;
      _idleTicks = 0;
      unawaited(_refreshCounts());
      return;
    }
    _idleTicks++;
    if (_idleTicks >= 5) {
      _idleTicks = 0;
      unawaited(_refreshCounts());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (Platform.isAndroid && state == AppLifecycleState.resumed && mounted) {
      unawaited(ref.read(notificationPermissionProvider.notifier).getNotificationPermission());
      unawaited(ref.read(batteryOptimizationProvider.notifier).getBatteryOptimizationPermission());
    }
  }

  Future<void> _initialize() async {
    final user = ref.read(currentUserProvider);
    if (user == null) {
      return;
    }
    final notifier = ref.read(backupProvider.notifier);
    await notifier.getBackupStatus(user.id);
    if (!mounted) {
      return;
    }
    // 进页面的同步和用户点「开始」触发的同步共用同一个 Future；否则两边会同时拉一次远端。
    final epoch = _syncEpoch;
    final synced = await _ensureSynced();
    if (!mounted || epoch != _syncEpoch) {
      return;
    }
    _syncSuccess = synced;
    await notifier.getBackupStatus(user.id);
  }

  Future<bool> _ensureSynced() {
    final pending = _syncFuture;
    if (pending != null) {
      return pending;
    }
    final future = _performSync();
    _syncFuture = future;
    unawaited(
      future.whenComplete(() {
        // 暂停会把 _syncFuture 置空；旧 Future 完成时不能清掉新同步的引用。
        if (identical(_syncFuture, future)) {
          _syncFuture = null;
        }
      }),
    );
    return future;
  }

  Future<bool> _performSync() async {
    final notifier = ref.read(backupProvider.notifier);
    final epoch = _syncEpoch;
    notifier.updateSyncing(true);
    try {
      return await ref.read(backgroundSyncProvider).syncRemote();
    } finally {
      // 暂停后新同步已经接管时，旧同步不能把它的 syncing 标记清掉。
      if (epoch == _syncEpoch) {
        notifier.updateSyncing(false);
      }
    }
  }

  Future<void> _start() async {
    if (_busy) {
      // 关闭后立刻再开时，前一次「开始」还在同步；等它退出后自动补跑。
      _startQueued = true;
      return;
    }
    final token = ++_startToken;
    final stopSignal = ref.read(imBackupStopSignalProvider);
    final syncEpoch = _syncEpoch;
    final user = ref.read(currentUserProvider);
    if (user == null) {
      return;
    }
    setState(() => _busy = true);
    final notifier = ref.read(backupProvider.notifier);
    try {
      if (_syncSuccess != true) {
        final synced = await _ensureSynced();
        // 暂停 / 改相册会推进 epoch；旧同步的结果不能再写回。
        if (token != _startToken || syncEpoch != _syncEpoch) {
          return;
        }
        _syncSuccess = synced;
      }
      if (!mounted) {
        return;
      }
      await notifier.getBackupStatus(user.id);
      if (!mounted) {
        return;
      }
      // 等待同步期间用户可能已经暂停或关掉自动备份；这时不能再开始上传。
      if (token != _startToken ||
          syncEpoch != _syncEpoch ||
          stopSignal != ref.read(imBackupStopSignalProvider) ||
          _syncSuccess != true ||
          !_autoBackupEnabled ||
          !ref.read(appConfigProvider).backup.enabled) {
        return;
      }
      setState(() => _active = true);
      ref.read(imBackupRunProvider.notifier).begin();
      // startForegroundBackup 要等整批上传结束才完成；不能 await，否则按钮一直禁用。
      unawaited(
        notifier
            .startForegroundBackup(user.id)
            .whenComplete(() {
              // 暂停后立刻重新开始时，旧批次不能把新批次的 active 清掉。
              ref.read(imBackupRunProvider.notifier).end();
              if (mounted && token == _startToken) {
                setState(() => _active = false);
              }
            })
            .catchError((Object error, StackTrace stack) {
              debugPrint('imemory: foreground backup failed: $error');
            }),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
      if (_startQueued) {
        _startQueued = false;
        if (mounted) {
          unawaited(_start());
        }
      }
    }
  }

  void _stop() {
    _startToken++;
    _startQueued = false;
    _syncEpoch++;
    // 在途同步作废；下次开始必须重新同步，不能复用暂停前的 Future。
    _syncFuture = null;
    // 让备份相册页排队中的「同步完成后重新开始」也一起失效。
    ref.read(imBackupStopSignalProvider.notifier).bump();
    ref.read(imBackupRunProvider.notifier).end();
    // 恢复时必须重新同步；暂停期间别的设备可能已经改过远端。
    _syncSuccess = null;
    if (mounted) {
      setState(() => _active = false);
    }
    final notifier = ref.read(backupProvider.notifier);
    notifier.updateSyncing(false);
    notifier.stopForegroundBackup(reason: 'paused from backup page');
  }

  Future<void> _enable() async {
    final settings = ref.read(settingsProvider);
    _autoBackupEnabled = true;
    await settings.write(.backupEnabled, true);
    if (!mounted) {
      return;
    }
    await _start();
  }

  Future<void> _toggleAutoBackup(bool value) async {
    final settings = ref.read(settingsProvider);
    _autoBackupEnabled = value;
    // 关闭要立刻生效：写库还没完成时用户就可能离页，之后不能再依赖 mounted 去停批次。
    if (!value) {
      _stop();
    }
    await settings.write(.backupEnabled, value);
    if (value && mounted) {
      await _start();
    }
  }

  Future<void> _requestNotification() async {
    final status = await ref.read(notificationPermissionProvider.notifier).requestNotificationPermission();
    if (status == PermissionStatus.permanentlyDenied) {
      await openAppSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(imBackupStopSignalProvider, (previous, next) {
      if (previous == next) {
        return;
      }
      // 相册页触发的停止 / 重启也让本页的同步缓存作废，下一次「开始」必须重新同步。
      _syncEpoch++;
      _syncSuccess = null;
      if (mounted && _active) {
        setState(() => _active = false);
      }
    });
    // 设置也可能被别处改写（例如从「更多」返回）；持久化值回流时同步镜像。
    ref.listen(appConfigProvider.select((config) => config.backup.enabled), (_, next) {
      _autoBackupEnabled = next;
    });
    final state = ref.watch(backupProvider);
    final summary = ref.watch(imBackupSummaryProvider);
    final config = ref.watch(appConfigProvider);
    final configured = config.backup.enabled;
    final albums = ref.watch(backupAlbumProvider);
    final selected = albums.where((album) => album.backupSelection == BackupSelection.selected).length;
    final notification = ref.watch(notificationPermissionProvider);
    final battery = ref.watch(batteryOptimizationProvider).valueOrNull;

    return ImBackupScreen(
      summary: summary.copyWithEnabled(configured),
      uploads: state.uploadItems.values
          .map(
            (item) => ImBackupUpload(
              name: item.filename,
              progress: item.progress,
              speed: item.networkSpeedAsString,
              failed: item.isFailed == true,
            ),
          )
          .toList(growable: false),
      selectedAlbums: selected,
      notificationGranted: notification == PermissionStatus.granted,
      batteryGranted: battery == PermissionStatus.granted,
      showPermissions: Platform.isAndroid && configured,
      permissionsOpen: _permissionsOpen,
      busy: _busy,
      active: _active || ref.watch(imBackupRunProvider) > 0,
      onBack: () => Navigator.of(context).maybePop(),
      onOpenOptions: () => unawaited(context.pushRoute(const BackupOptionsRoute())),
      onOpenAlbums: () => unawaited(context.pushRoute(const BackupAlbumSelectionRoute())),
      onOpenUploads: () => unawaited(context.pushRoute(const UploadDetailRoute())),
      onTogglePermissions: () => setState(() => _permissionsOpen = !_permissionsOpen),
      onStart: () => unawaited(_start()),
      onStop: _stop,
      onEnable: () => unawaited(_enable()),
      onToggleAutoBackup: (value) => unawaited(_toggleAutoBackup(value)),
      onOpenRemainder: () => unawaited(context.pushRoute(const BackupAssetDetailRoute())),
      onNotification: () => unawaited(_requestNotification()),
      onBattery: () => unawaited(openAppSettings()),
    );
  }
}

extension on ImBackupSummary {
  ImBackupSummary copyWithEnabled(bool enabled) {
    return ImBackupSummary(
      enabled: enabled,
      total: total,
      backedUp: backedUp,
      remaining: remaining,
      processing: processing,
      uploading: uploading,
      syncing: syncing,
      failed: failed,
      currentName: currentName,
      currentProgress: currentProgress,
      error: error,
    );
  }
}
