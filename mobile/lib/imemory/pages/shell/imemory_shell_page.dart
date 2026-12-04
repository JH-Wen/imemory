import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/pages/hub/im_features_page.dart';
import 'package:immich_mobile/imemory/pages/library/im_library_page.dart';
import 'package:immich_mobile/imemory/pages/settings/im_settings_page.dart';
import 'package:immich_mobile/imemory/pages/shell/im_shell_page.dart';
import 'package:immich_mobile/imemory/providers/im_backup_providers.dart';
import 'package:immich_mobile/imemory/providers/im_providers.dart';
import 'package:immich_mobile/imemory/routing/im_navigation.dart';
import 'package:immich_mobile/imemory/routing/im_pages.dart';
import 'package:immich_mobile/providers/infrastructure/readonly_mode.provider.dart';
import 'package:immich_mobile/routing/router.dart';

/// 生产环境的根页面：把 iMemory 的首页接到上游数据与路由上。
class ImemoryShellPage extends ConsumerWidget {
  const ImemoryShellPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(imHomeProvider);
    final readOnly = ref.watch(readonlyModeProvider);
    final backup = ref.watch(imBackupSummaryProvider);
    final data = (home.valueOrNull ?? const ImHomeData.empty()).copyWith(backup: readOnly ? null : backup);

    return ImShellScreen(
      data: data,
      loading: home.isLoading && !home.hasValue,
      readOnly: readOnly,
      actions: ImShellActions(
        openLibrary: () => unawaited(openIm(context, const ImemoryLibraryPage())),
        openSearch: () => unawaited(openIm(context, const ImemorySearchPage())),
        openAlbums: () => unawaited(openIm(context, const ImemoryAlbumsPage())),
        openPeople: () => unawaited(openIm(context, const ImemoryPeoplePage())),
        openFavorites: () =>
            unawaited(openIm(context, const ImemoryLibraryPage(initialFilter: ImLibraryFilter.favorites))),
        openFeatures: () => unawaited(openIm(context, const ImFeaturesPage())),
        openSettings: () => unawaited(openIm(context, const ImSettingsPage())),
        openPhoto: (photos, index) => unawaited(openImViewer(context, photos, index, includeArchive: false)),
        openMemory: (memory) => unawaited(openImViewer(context, memory.photos, 0, includeArchive: false)),
        setUpBackup: readOnly ? null : () => unawaited(context.pushRoute(const BackupRoute())),
      ),
    );
  }
}
