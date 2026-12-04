import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/data/store.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_strings.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/pages/settings/im_settings_sub_page.dart';
import 'package:immich_mobile/imemory/routing/im_navigation.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_page.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_press.dart';
import 'package:immich_mobile/imemory/widgets/im_scroll_fade.dart';
import 'package:immich_mobile/pages/common/settings.page.dart' show SettingSection;
import 'package:immich_mobile/presentation/pages/dev/main_timeline.page.dart';
import 'package:immich_mobile/presentation/pages/search/search.page.dart';
import 'package:immich_mobile/providers/infrastructure/readonly_mode.provider.dart';
import 'package:immich_mobile/providers/server_info.provider.dart';
import 'package:immich_mobile/routing/router.dart';

/// 上游功能的总入口。
///
/// 新导航只保留「首页 + 光圈菜单」，但上游的每一个页面仍然必须可达。
/// 这里按用途分组，直接打开上游路由（以及上游设置里的各个分区），
/// 不为每个功能重新实现一套，也不保留点击无反应的占位入口。
class ImFeaturesPage extends ConsumerWidget {
  const ImFeaturesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ImStrings.of(context);
    final trash = ref.watch(serverInfoProvider.select((state) => state.serverFeatures.trash));
    final readOnly = ref.watch(readonlyModeProvider);
    // 上游设置只在通行密钥可用时才显示这个分区；未启用时不要给一个点了必然失败的入口。
    final passkeys = ref.watch(Store.passkeys.enabled()).valueOrNull ?? false;
    return ImPage(
      title: strings('features.title'),
      eyebrow: 'iMEMORY · MORE',
      subtitle: strings('features.subtitle'),
      padding: false,
      child: ImScrollFade(
        leading: 8,
        trailing: 0,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.huge),
          children: [
            _Group(
              title: strings('features.organize'),
              rows: [
                _Row(
                  glyph: ImGlyph.bookmark,
                  label: strings('features.favorites'),
                  onTap: () => context.pushRoute(const FavoriteRoute()),
                ),
                _Row(
                  glyph: ImGlyph.folder,
                  label: strings('features.archive'),
                  onTap: () => context.pushRoute(const ArchiveRoute()),
                ),
                if (trash && !readOnly)
                  _Row(
                    glyph: ImGlyph.trash,
                    label: strings('features.trash'),
                    onTap: () => context.pushRoute(const TrashRoute()),
                  ),
                _Row(
                  glyph: ImGlyph.lock,
                  label: strings('features.locked'),
                  onTap: () => context.pushRoute(const LockedFolderRoute()),
                ),
                _Row(
                  glyph: ImGlyph.lens,
                  label: strings('features.searchFilters'),
                  // SearchRoute 是 TabShell 的子路由，推不进独立页面；直接承载上游 SearchPage。
                  onTap: () => unawaited(openIm(context, const SearchPage())),
                ),
              ],
            ),
            _Group(
              title: strings('features.shared'),
              rows: [
                if (!readOnly)
                  _Row(
                    glyph: ImGlyph.users,
                    label: strings('features.sharedLinks'),
                    onTap: () => context.pushRoute(const SharedLinkRoute()),
                  ),
                if (!readOnly)
                  _Row(
                    glyph: ImGlyph.faces,
                    label: strings('features.partner'),
                    onTap: () => context.pushRoute(const PartnerRoute()),
                  ),
              ],
            ),
            _Group(
              title: strings('features.places'),
              rows: [
                _Row(
                  glyph: ImGlyph.pin,
                  label: strings('features.placesLabel'),
                  onTap: () => context.pushRoute(PlaceRoute(currentLocation: null)),
                ),
                _Row(glyph: ImGlyph.globe, label: strings('features.map'), onTap: () => context.pushRoute(MapRoute())),
                _Row(
                  glyph: ImGlyph.sparkle,
                  label: strings('features.memories'),
                  onTap: () => context.pushRoute(const MemoryListRoute()),
                ),
                _Row(
                  glyph: ImGlyph.clock,
                  label: strings('features.recentlyAdded'),
                  onTap: () => context.pushRoute(const RecentlyAddedRoute()),
                ),
                _Row(
                  glyph: ImGlyph.calendar,
                  label: strings('features.recentlyTaken'),
                  onTap: () => context.pushRoute(const RecentlyTakenRoute()),
                ),
              ],
            ),
            _Group(
              title: strings('features.device'),
              rows: [
                if (!readOnly)
                  _Row(
                    glyph: ImGlyph.grid,
                    label: strings('features.library'),
                    // 上游时间线自带上传入口与多选工具条；嵌成独立页面，功能不再依赖 TabShell。
                    onTap: () => unawaited(openIm(context, const MainTimelinePage())),
                  ),
                _Row(
                  glyph: ImGlyph.folder,
                  label: strings('features.folders'),
                  onTap: () => context.pushRoute(FolderRoute()),
                ),
                _Row(
                  glyph: ImGlyph.albums,
                  label: strings('features.localAlbums'),
                  onTap: () => context.pushRoute(const LocalAlbumsRoute()),
                ),
                if (!readOnly) ...[
                  _Row(
                    glyph: ImGlyph.cloud,
                    label: strings('features.backup'),
                    onTap: () => context.pushRoute(const BackupRoute()),
                  ),
                  _Row(
                    glyph: ImGlyph.photo,
                    label: strings('features.backupAlbums'),
                    onTap: () => context.pushRoute(const BackupAlbumSelectionRoute()),
                  ),
                ],
                _Row(
                  glyph: ImGlyph.refresh,
                  label: strings('features.sync'),
                  onTap: () => context.pushRoute(const SyncStatusRoute()),
                ),
                _Row(
                  glyph: ImGlyph.download,
                  label: strings('features.downloads'),
                  onTap: () => context.pushRoute(const DownloadInfoRoute()),
                ),
                if (!readOnly)
                  _Row(
                    glyph: ImGlyph.minus,
                    label: strings('features.freeUp'),
                    onTap: () => openIm(context, const ImSettingsSubPage(section: SettingSection.freeUpSpace)),
                  ),
              ],
            ),
            _Group(
              title: strings('features.system'),
              rows: [
                _Row(
                  glyph: ImGlyph.leaf,
                  label: strings('features.advanced'),
                  onTap: () => openIm(context, const ImSettingsSubPage(section: SettingSection.advanced)),
                ),
                _Row(
                  glyph: ImGlyph.globe,
                  label: strings('features.networking'),
                  onTap: () => openIm(context, const ImSettingsSubPage(section: SettingSection.networking)),
                ),
                _Row(
                  glyph: ImGlyph.bell,
                  label: strings('features.notifications'),
                  onTap: () => openIm(context, const ImSettingsSubPage(section: SettingSection.notifications)),
                ),
                _Row(
                  glyph: ImGlyph.globe,
                  label: strings('features.language'),
                  onTap: () => openIm(context, const ImSettingsSubPage(section: SettingSection.languages)),
                ),
                _Row(
                  glyph: ImGlyph.grid,
                  label: strings('features.timeline'),
                  onTap: () => openIm(context, const ImSettingsSubPage(section: SettingSection.timeline)),
                ),
                _Row(
                  glyph: ImGlyph.aperture,
                  label: strings('features.viewer'),
                  onTap: () => openIm(context, const ImSettingsSubPage(section: SettingSection.assetViewer)),
                ),
                if (passkeys)
                  _Row(
                    glyph: ImGlyph.lock,
                    label: strings('features.passkeys'),
                    onTap: () => openIm(context, const ImSettingsSubPage(section: SettingSection.passkeys)),
                  ),
                _Row(
                  glyph: ImGlyph.more,
                  label: strings('features.headers'),
                  onTap: () => context.pushRoute(const HeaderSettingsRoute()),
                ),
                _Row(
                  glyph: ImGlyph.scan,
                  label: strings('features.logs'),
                  onTap: () => context.pushRoute(const AppLogRoute()),
                ),
              ],
            ),
            ImPaper(
              padding: const EdgeInsets.all(ImSpace.lg),
              child: Text(strings('features.paletteNote'), style: ImType.bodySmall.copyWith(color: context.im.inkSoft)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.rows});

  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Padding(
      padding: const EdgeInsets.only(bottom: ImSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: ImSpace.sm),
            child: ImSectionLabel(title: title),
          ),
          ImPaper(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Divider(height: 0.6, thickness: 0.6, color: colors.line.withValues(alpha: 0.6)),
                  rows[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.glyph, required this.label, required this.onTap});

  final ImGlyph glyph;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return ImPress(
      onTap: onTap,
      borderRadius: BorderRadius.circular(ImRadius.lg),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: ImSpace.lg, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: colors.sageWash, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: ImIcon(glyph, size: 17, color: colors.sageDeep),
            ),
            const SizedBox(width: ImSpace.md),
            Expanded(
              child: Text(label, style: ImType.body.copyWith(color: colors.ink)),
            ),
            ImIcon(ImGlyph.chevronRight, size: 16, color: colors.inkFaint),
          ],
        ),
      ),
    );
  }
}
