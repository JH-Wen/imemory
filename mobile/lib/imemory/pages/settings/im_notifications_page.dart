import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_sheet.dart';
import 'package:immich_mobile/providers/permission.provider.dart';
import 'package:permission_handler/permission_handler.dart';

/// 通知设置。
///
/// 上游这一页只有一行「已启用通知」加一个按钮，套在新外壳里文字发灰、看不清；
/// 这里换成一枚状态徽章 + 一句说明 + 一个动作，开 / 关两种状态用颜色和图标区分。
class ImNotificationsPage extends ConsumerWidget {
  const ImNotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(notificationPermissionProvider);
    return ImNotificationsScreen(
      enabled: status == PermissionStatus.granted,
      onEnable: () => unawaited(_enable(context, ref)),
      onOpenSettings: () => unawaited(openAppSettings()),
    );
  }

  Future<void> _enable(BuildContext context, WidgetRef ref) async {
    final permission = await ref.read(notificationPermissionProvider.notifier).requestNotificationPermission();
    if (permission != PermissionStatus.permanentlyDenied || !context.mounted) {
      return;
    }
    // 永久拒绝后系统不会再弹窗，只能去系统设置里手动打开。
    final strings = ImStrings.of(context);
    final open = await showImConfirm(
      context: context,
      title: strings('notify.off'),
      body: strings('notify.deniedBody'),
      confirmLabel: strings('notify.openSettings'),
      icon: ImGlyph.bell,
    );
    if (open) {
      await openAppSettings();
    }
  }
}

/// 纯 UI，截图与测试直接实例化。
class ImNotificationsScreen extends StatelessWidget {
  const ImNotificationsScreen({super.key, required this.enabled, this.onEnable, this.onOpenSettings, this.onBack});

  final bool enabled;
  final VoidCallback? onEnable;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final strings = ImStrings.of(context);
    final tint = enabled ? colors.sage : colors.terracotta;
    final tintDeep = enabled ? colors.sageDeep : colors.terracottaDeep;
    final wash = enabled ? colors.sageWash : colors.terracottaWash;

    return ImPage(
      title: strings('notify.title'),
      eyebrow: 'iMemory · Settings',
      onBack: onBack,
      padding: true,
      child: ListView(
        padding: const EdgeInsets.only(top: ImSpace.sm, bottom: 120),
        children: [
          ImPaper(
            padding: const EdgeInsets.fromLTRB(ImSpace.xl, ImSpace.xl, ImSpace.xl, ImSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AnimatedContainer(
                      duration: ImMotion.resolve(context, ImMotion.base),
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: wash,
                        shape: BoxShape.circle,
                        border: Border.all(color: tint.withValues(alpha: 0.25), width: 0.8),
                      ),
                      alignment: Alignment.center,
                      child: ImIcon(ImGlyph.bell, size: 24, color: tintDeep, strokeWidth: 1.6),
                    ),
                    const SizedBox(width: ImSpace.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strings(enabled ? 'notify.on' : 'notify.off'),
                            style: ImType.title.copyWith(color: colors.ink, fontSize: 19),
                          ),
                          const SizedBox(height: ImSpace.xs),
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                strings(enabled ? 'notify.onTag' : 'notify.offTag'),
                                style: ImType.caption.copyWith(color: tintDeep, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: ImSpace.lg),
                Text(
                  strings(enabled ? 'notify.onBody' : 'notify.offBody'),
                  style: ImType.bodySmall.copyWith(color: colors.inkSoft, height: 1.55),
                ),
                const SizedBox(height: ImSpace.lg),
                Align(
                  alignment: Alignment.centerRight,
                  child: enabled
                      ? OutlinedButton.icon(
                          onPressed: onOpenSettings,
                          icon: const ImIcon(ImGlyph.arrowUpRight, size: 15),
                          label: Text(strings('notify.openSettings')),
                        )
                      : FilledButton.icon(
                          onPressed: onEnable,
                          icon: const ImIcon(ImGlyph.bell, size: 15),
                          label: Text(strings('notify.enable')),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: ImSpace.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: ImSpace.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: ImIcon(ImGlyph.cloud, size: 15, color: colors.inkFaint),
                ),
                const SizedBox(width: ImSpace.sm),
                Expanded(
                  child: Text(
                    strings('notify.note'),
                    style: ImType.caption.copyWith(color: colors.inkFaint, height: 1.5),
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
