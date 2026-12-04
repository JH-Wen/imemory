import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_format.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/pages/hub/im_features_page.dart';
import 'package:immich_mobile/imemory/pages/language/im_language_page.dart';
import 'package:immich_mobile/imemory/pages/settings/im_settings_sub_page.dart';
import 'package:immich_mobile/imemory/providers/im_providers.dart';
import 'package:immich_mobile/imemory/providers/im_theme_providers.dart';
import 'package:immich_mobile/imemory/routing/im_navigation.dart';
import 'package:immich_mobile/imemory/widgets/im_controls.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/infrastructure/repositories/settings.repository.dart';
import 'package:immich_mobile/pages/common/settings.page.dart' show SettingSection;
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
      child: ImScrollFade(
        leading: 16,
        trailing: 0,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, 120),
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          children: [
            _ProfileCard(user: user),
            const SizedBox(height: ImSpace.xxl),
            _SectionLabel(text: strings('settings.appearance')),
            const SizedBox(height: ImSpace.sm),
            ImPaper(
              padding: const EdgeInsets.all(6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ImSegmented<ThemeMode>(
                    value: themeMode,
                    onChanged: onThemeChanged,
                    segments: [
                      ImSegment(value: ThemeMode.light, label: strings('settings.lightShort'), icon: ImGlyph.sun),
                      ImSegment(value: ThemeMode.dark, label: strings('settings.darkShort'), icon: ImGlyph.moon),
                      ImSegment(
                        value: ThemeMode.system,
                        label: strings('settings.systemShort'),
                        icon: ImGlyph.contrast,
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(ImSpace.md, 10, ImSpace.md, 6),
                    child: Text(
                      strings('settings.appearanceCaption'),
                      style: ImType.caption.copyWith(color: colors.inkFaint),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: ImSpace.xl),
            _SectionLabel(text: strings('settings.account')),
            const SizedBox(height: ImSpace.sm),
            ImPaper(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  if (onOpenBackup != null) ...[
                    ImActionRow(
                      icon: ImGlyph.cloud,
                      title: strings('settings.backup'),
                      subtitle: strings('settings.backupCaption'),
                      onTap: onOpenBackup,
                    ),
                    const ImRowDivider(),
                  ],
                  ImActionRow(
                    icon: ImGlyph.bell,
                    title: strings('settings.notifications'),
                    subtitle: strings('settings.notificationsCaption'),
                    onTap: onOpenNotifications,
                  ),
                  const ImRowDivider(),
                  ImActionRow(icon: ImGlyph.globe, title: strings('settings.language'), onTap: onOpenLanguage),
                  const ImRowDivider(),
                  ImActionRow(icon: ImGlyph.grid, title: strings('settings.more'), onTap: onOpenMore),
                ],
              ),
            ),
            const SizedBox(height: ImSpace.xxl),
            _AboutCard(version: version),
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
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(strings('common.cancel'))),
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(text.toUpperCase(), style: ImType.eyebrow.copyWith(color: context.im.inkFaint, fontSize: 9.5)),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.user});

  final ImUserSummary user;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final ratio = user.hasQuota ? (user.usedBytes / user.quotaBytes).clamp(0.0, 1.0) : 0.0;
    return ImPaper(
      padding: const EdgeInsets.all(ImSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [colors.sage, colors.sageDeep],
                  ),
                  border: Border.all(color: colors.surface, width: 2.2),
                ),
                alignment: Alignment.center,
                child: Text(
                  user.name.isEmpty ? 'iM' : user.name.characters.first,
                  style: ImType.title.copyWith(color: colors.onSage, fontSize: 24),
                ),
              ),
              const SizedBox(width: ImSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      user.name.isEmpty ? strings('settings.account') : user.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ImType.title.copyWith(color: colors.ink, fontSize: 23),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: ImSpace.lg),
          Divider(color: colors.line.withValues(alpha: 0.7), height: 0.8),
          const SizedBox(height: ImSpace.md),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  value: imCount(user.moments),
                  label: strings('settings.momentsLabel'),
                  align: CrossAxisAlignment.start,
                ),
              ),
              Container(width: 0.8, height: 34, color: colors.line.withValues(alpha: 0.7)),
              Expanded(
                child: _Stat(
                  value: user.hasQuota ? imBytes(user.usedBytes) : '—',
                  label: user.hasQuota
                      ? strings('settings.usedOf', args: {'total': imBytes(user.quotaBytes)})
                      : strings('settings.storage'),
                  align: CrossAxisAlignment.end,
                ),
              ),
            ],
          ),
          if (user.hasQuota) ...[
            const SizedBox(height: ImSpace.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(ImRadius.pill),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 4,
                backgroundColor: colors.surfaceMuted,
                valueColor: AlwaysStoppedAnimation(ratio > 0.9 ? colors.terracotta : colors.sage),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.align = CrossAxisAlignment.start});

  final String value;
  final String label;
  final CrossAxisAlignment align;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Column(
      crossAxisAlignment: align,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: ImType.numeralSmall.copyWith(color: colors.ink, fontSize: 21)),
        const SizedBox(height: 3),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: align == CrossAxisAlignment.end ? TextAlign.right : TextAlign.left,
          style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 9.5),
        ),
      ],
    );
  }
}

class _AboutCard extends StatelessWidget {
  const _AboutCard({this.version});

  final String? version;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    return ImPaper(
      padding: const EdgeInsets.all(ImSpace.lg),
      color: colors.sageWash.withValues(alpha: colors.brightness == Brightness.dark ? 0.65 : 0.55),
      border: false,
      shadow: false,
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: colors.sage, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: ImIcon(ImGlyph.aperture, size: 21, color: colors.onSage, strokeWidth: 1.5),
          ),
          const SizedBox(width: ImSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('iMemory', style: ImType.title.copyWith(color: colors.ink, fontSize: 17)),
                const SizedBox(height: 2),
                Text(strings('app.tagline'), style: ImType.caption.copyWith(color: colors.inkSoft, fontSize: 9.5)),
              ],
            ),
          ),
          if (version != null) Text('v$version', style: ImType.caption.copyWith(color: colors.inkFaint, fontSize: 9.5)),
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

  /// 主题写库必须串行：快速连点两次时，后一笔不能在前一笔更新缓存前被「相同值」提前返回。
  Future<void> _themeWrite = Future<void>.value();
  int _themeGeneration = 0;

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
    final configMode = ref.watch(appConfigProvider).theme.mode;
    final themeMode = ref.watch(imThemeModePreviewProvider) ?? configMode;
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
      onThemeChanged: _changeTheme,
      onOpenBackup: readOnly ? null : () => unawaited(context.pushRoute(const BackupRoute())),
      onOpenNotifications: () =>
          unawaited(openIm(context, const ImSettingsSubPage(section: SettingSection.notifications))),
      onOpenLanguage: () => unawaited(openIm(context, const ImLanguagePage())),
      onOpenMore: () => unawaited(openIm(context, const ImFeaturesPage())),
      onSignOut: () => unawaited(_signOut()),
    );
  }

  void _changeTheme(ThemeMode mode) {
    final current = ref.read(imThemeModePreviewProvider) ?? ref.read(appConfigProvider).theme.mode;
    if (current == mode) {
      return;
    }
    ref.read(imThemeModePreviewProvider.notifier).preview(mode);
    // 页面可能在队列里下一笔开始前就销毁；先取仓库实例，写入不再触碰 ref。
    final settings = ref.read(settingsProvider);
    final generation = ++_themeGeneration;
    _themeWrite = _themeWrite.then((_) => _writeTheme(settings, mode, generation));
  }

  Future<void> _writeTheme(SettingsRepository settings, ThemeMode mode, int generation) async {
    try {
      await settings.write(.themeMode, mode);
      // 给数据库流一点时间回流；如果持久化值已经是这个模式，就让预览退场。
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (mounted && generation == _themeGeneration) {
        ref.read(imThemeModePreviewProvider.notifier).settle(mode);
      }
    } catch (_) {
      // 写入失败时不能让界面停在配置之外；只有最后一次选择失败才撤掉预览。
      if (mounted && generation == _themeGeneration) {
        ref.read(imThemeModePreviewProvider.notifier).reset();
      }
    }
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
