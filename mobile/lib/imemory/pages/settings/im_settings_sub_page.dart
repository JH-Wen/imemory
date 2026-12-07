import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/imemory/pages/language/im_language_page.dart';
import 'package:immich_mobile/imemory/pages/settings/im_notifications_page.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/pages/common/settings.page.dart' show SettingSection;

/// 上游设置分区的统一外壳。
///
/// 分区内容（开关、滑块、列表）仍由上游组件负责，避免重写每一项设置的读写逻辑；
/// 外壳换成 iMemory 的页头、纸色背景和滚动羽化，这样「通知 / 网络 / 时间线 /
/// 查看器 / 通行密钥 / 释放空间」不再是另一套 immich 界面。
class ImSettingsSubPage extends ConsumerWidget {
  const ImSettingsSubPage({super.key, required this.section});

  final SettingSection section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (section == SettingSection.languages) {
      return const ImLanguagePage();
    }
    if (section == SettingSection.notifications) {
      return const ImNotificationsPage();
    }
    return ImPage(
      title: section.title(context.t),
      eyebrow: 'iMemory · Settings',
      padding: false,
      child: ImScrollFade(leading: 10, trailing: 0, child: SafeArea(top: false, child: section.widget)),
    );
  }
}
