import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_format.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/providers/im_providers.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/providers/auth.provider.dart';
import 'package:immich_mobile/providers/infrastructure/readonly_mode.provider.dart';
import 'package:immich_mobile/providers/infrastructure/settings.provider.dart';
import 'package:immich_mobile/providers/user.provider.dart';
import 'package:immich_mobile/providers/websocket.provider.dart';
import 'package:immich_mobile/routing/router.dart';
import 'package:package_info_plus/package_info_plus.dart';

@immutable
class ImUserSummary {
  const ImUserSummary({
    required this.name,
    required this.email,
    required this.moments,
    this.usedBytes = 0,
    this.quotaBytes = 0,
  });

  final String name;
  final String email;
  final int moments;
  final int usedBytes;
  final int quotaBytes;

  bool get hasQuota => quotaBytes > 0;
}

/// 设置页的纯 UI：账户、外观、几扇门、存储与关于。所有动作由外部注入。
class ImSettingsScreen extends StatelessWidget {
  const ImSettingsScreen({
    super.key,
    required this.user,
    required this.themeMode,
    required this.onThemeChanged,
    this.version,
    this.onBack,
    this.onOpenBackup,
    this.onOpenNotifications,
    this.onOpenLanguage,
    this.onOpenMore,
    this.onSignOut,
  });

  final ImUserSummary user;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;
  final String? version;
  final VoidCallback? onBack;
  final VoidCallback? onOpenBackup;
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onOpenLanguage;
  final VoidCallback? onOpenMore;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPage(
      title: strings('settings.title'),
      eyebrow: 'iMEMORY · SETTINGS',
      onBack: onBack,
      padding: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, 120),
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        children: [
          _ProfileCard(user: user),
          const SizedBox(height: ImSpace.xl),
          Text(strings('settings.appearance').toUpperCase(), style: ImType.eyebrow.copyWith(color: colors.inkFaint)),
          const SizedBox(height: ImSpace.sm),
          ImPaper(
            padding: const EdgeInsets.all(ImSpace.sm),
            child: _ThemeSegment(mode: themeMode, onChanged: onThemeChanged),
          ),
          const SizedBox(height: ImSpace.xl),
          ImPaper(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                if (onOpenBackup != null) ...[
                  _SettingRow(
                    icon: ImGlyph.cloud,
                    title: strings('settings.backup'),
                    subtitle: strings('settings.backupCaption'),
                    onTap: onOpenBackup,
                  ),
                  const _RowDivider(),
                ],
                _SettingRow(
                  icon: ImGlyph.bell,
                  title: strings('settings.notifications'),
                  subtitle: strings('settings.notificationsCaption'),
                  onTap: onOpenNotifications,
                ),
                const _RowDivider(),
                _SettingRow(icon: ImGlyph.globe, title: strings('settings.language'), onTap: onOpenLanguage),
                const _RowDivider(),
                _SettingRow(icon: ImGlyph.leaf, title: strings('settings.more'), onTap: onOpenMore),
              ],
            ),
          ),
          if (user.hasQuota) ...[const SizedBox(height: ImSpace.xl), _StorageCard(user: user)],
          const SizedBox(height: ImSpace.xl),
          ImPaper(
            padding: const EdgeInsets.all(ImSpace.lg),
            color: colors.sageWash.withValues(alpha: 0.55),
            border: false,
            shadow: false,
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: colors.sage, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: ImIcon(ImGlyph.sun, size: 20, color: colors.onSage, strokeWidth: 1.5),
                ),
                const SizedBox(width: ImSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('iMemory', style: ImType.title.copyWith(color: colors.ink, fontSize: 17)),
                      const SizedBox(height: 2),
                      Text(strings('app.tagline'), style: ImType.caption.copyWith(color: colors.inkSoft, fontSize: 10)),
                    ],
                  ),
                ),
                if (version != null)
                  Text('v$version', style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 9.5)),
              ],
            ),
          ),
          const SizedBox(height: ImSpace.xxl),
          Center(
            child: TextButton(
              onPressed: onSignOut == null ? null : () => _confirmSignOut(context),
              style: TextButton.styleFrom(foregroundColor: colors.terracottaDeep),
              child: Text(strings('settings.signOut'), style: ImType.label.copyWith(color: colors.terracottaDeep)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final strings = ImStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings('settings.signOut')),
        content: Text(strings('settings.signOutBody')),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(strings('settings.cancel'))),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: context.im.terracottaDeep),
            child: Text(strings('settings.signOut')),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      onSignOut?.call();
    }
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.user});

  final ImUserSummary user;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPaper(
      padding: const EdgeInsets.all(ImSpace.xl),
      child: Row(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [colors.sage, colors.sageDeep],
              ),
              border: Border.all(color: colors.surface, width: 2.5),
              boxShadow: [
                BoxShadow(color: colors.shadow.withValues(alpha: 0.4), blurRadius: 16, offset: const Offset(0, 8)),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              user.name.isEmpty ? 'iM' : user.name.characters.first,
              style: ImType.title.copyWith(color: colors.onSage, fontSize: 26),
            ),
          ),
          const SizedBox(width: ImSpace.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name.isEmpty ? strings('settings.account') : user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ImType.title.copyWith(color: colors.ink, fontSize: 21),
                ),
                const SizedBox(height: 3),
                Text(
                  user.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 10),
                ),
                const SizedBox(height: ImSpace.sm),
                Text(
                  strings('settings.kept', args: {'n': user.moments}),
                  style: ImType.caption.copyWith(color: colors.sageDeep, fontSize: 10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeSegment extends StatelessWidget {
  const _ThemeSegment({required this.mode, required this.onChanged});

  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final entries = [
      (ThemeMode.light, strings('settings.light'), ImGlyph.sun),
      (ThemeMode.dark, strings('settings.dark'), ImGlyph.moon),
      (ThemeMode.system, strings('settings.system'), ImGlyph.contrast),
    ];
    return Row(
      children: [
        for (final entry in entries)
          Expanded(
            child: ImPress(
              onTap: () => onChanged(entry.$1),
              borderRadius: ImRadius.brMd,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.all(2),
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: mode == entry.$1 ? colors.sage : Colors.transparent,
                  borderRadius: BorderRadius.circular(ImRadius.md - 2),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ImIcon(
                      entry.$3,
                      size: 18,
                      color: mode == entry.$1 ? colors.onSage : colors.inkFaint,
                      strokeWidth: 1.5,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.$2,
                      style: ImType.caption.copyWith(
                        color: mode == entry.$1 ? colors.onSage : colors.inkSoft,
                        fontSize: 10,
                        fontWeight: mode == entry.$1 ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({required this.icon, required this.title, this.subtitle, this.onTap});

  final ImGlyph icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return ImPress(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: ImSpace.lg, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: colors.sageWash.withValues(alpha: 0.8), shape: BoxShape.circle),
              alignment: Alignment.center,
              child: ImIcon(icon, size: 18, color: colors.sageDeep, strokeWidth: 1.6),
            ),
            const SizedBox(width: ImSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: ImType.body.copyWith(color: colors.ink, fontSize: 14.5)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(subtitle!, style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 9.5)),
                  ],
                ],
              ),
            ),
            ImIcon(ImGlyph.chevronRight, size: 14, color: colors.inkFaint),
          ],
        ),
      ),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 66, right: ImSpace.lg),
      child: Divider(color: context.im.line.withValues(alpha: 0.7), height: 0.8),
    );
  }
}

class _StorageCard extends StatelessWidget {
  const _StorageCard({required this.user});

  final ImUserSummary user;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final ratio = (user.usedBytes / user.quotaBytes).clamp(0.0, 1.0);
    return ImPaper(
      padding: const EdgeInsets.all(ImSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(strings('settings.storage'), style: ImType.headline.copyWith(color: colors.ink, fontSize: 14)),
              const Spacer(),
              Text(
                strings('settings.used', args: {'used': imBytes(user.usedBytes), 'total': imBytes(user.quotaBytes)}),
                style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 9.5),
              ),
            ],
          ),
          const SizedBox(height: ImSpace.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(ImRadius.pill),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              backgroundColor: colors.surfaceMuted,
              valueColor: AlwaysStoppedAnimation(ratio > 0.9 ? colors.terracotta : colors.sage),
            ),
          ),
        ],
      ),
    );
  }
}

/// 生产环境的设置页：读当前用户、主题与计数，把动作接到真实路由。
class ImSettingsPage extends ConsumerStatefulWidget {
  const ImSettingsPage({super.key});

  @override
  ConsumerState<ImSettingsPage> createState() => _ImSettingsPageState();
}

class _ImSettingsPageState extends ConsumerState<ImSettingsPage> {
  String? _version;

  @override
  void initState() {
    super.initState();
    unawaited(_loadVersion());
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _version = info.version);
      }
    } catch (_) {
      // 版本号拿不到不影响设置页。
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final themeMode = ref.watch(appConfigProvider.select((config) => config.theme.mode));
    final moments = ref.watch(imHomeProvider).valueOrNull?.totalPhotos ?? 0;
    final readOnly = ref.watch(readonlyModeProvider);

    return ImSettingsScreen(
      user: ImUserSummary(
        name: user?.name ?? '',
        email: user?.email ?? '',
        moments: moments,
        usedBytes: user?.quotaUsageInBytes ?? 0,
        quotaBytes: user?.quotaSizeInBytes ?? 0,
      ),
      themeMode: themeMode,
      version: _version,
      onThemeChanged: (mode) => unawaited(ref.read(settingsProvider).write(.themeMode, mode)),
      onOpenBackup: readOnly ? null : () => unawaited(context.pushRoute(const BackupRoute())),
      onOpenNotifications: () => unawaited(context.pushRoute(const SettingsRoute())),
      onOpenLanguage: () => unawaited(context.pushRoute(const SettingsRoute())),
      onOpenMore: () => unawaited(context.pushRoute(const SettingsRoute())),
      onSignOut: () => unawaited(_signOut()),
    );
  }

  Future<void> _signOut() async {
    // 注销请求等待期间用户可能按返回离开设置页；先取应用级路由器，
    // 完成后的跳转不依赖页面是否还挂载，否则会停在一个已注销的首页。
    final router = context.router;
    final auth = ref.read(authProvider.notifier);
    final websocket = ref.read(websocketProvider.notifier);
    await auth.logout();
    // 上游 TabShell 退出时会断开 socket；不然后面在同一进程换账号登录，
    // connect() 会因旧 socket 仍是 active 而直接返回。先取 notifier，避免页面销毁后读 ref。
    websocket.disconnect();
    unawaited(router.replaceAll([const LoginRoute()]));
  }
}
