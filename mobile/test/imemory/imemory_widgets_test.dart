import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:immich_mobile/imemory/design/im_theme.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/pages/albums/im_albums_page.dart';
import 'package:immich_mobile/imemory/pages/home/im_home_page.dart';
import 'package:immich_mobile/imemory/pages/library/im_library_page.dart';
import 'package:immich_mobile/imemory/pages/shell/im_shell_page.dart';
import 'package:immich_mobile/imemory/pages/viewer/im_viewer_page.dart';
import 'package:immich_mobile/imemory/widgets/im_nav.dart';

import 'showcase/sample_data.dart';

void main() {
  const locale = Locale('zh');

  ImShellActions actions() => ImShellActions(
    openLibrary: () {},
    openSearch: () {},
    openAlbums: () {},
    openLibraryHub: () {},
    openPeople: () {},
    openFavorites: () {},
    openSettings: () {},
    openPhoto: (_, _) {},
    openMemory: (_) {},
    setUpBackup: () {},
  );

  Widget host(Widget child, {bool reduceMotion = false}) {
    return MediaQuery(
      data: MediaQueryData(size: const Size(390, 844), disableAnimations: reduceMotion),
      child: MaterialApp(
        theme: ImTheme.light(locale: locale),
        locale: locale,
        supportedLocales: const [locale],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: child,
      ),
    );
  }

  testWidgets('点击光圈会挂载菜单面板，系统返回会先关菜单', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(host(ImShellScreen(data: sampleHomeData(), actions: actions())));
    await tester.pump();

    expect(find.text('去往'), findsNothing);

    await tester.tap(find.byType(ImNavOrb));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // 回归：菜单曾在动画第一帧没有挂载，用户只看到首页缩小、菜单不出现。
    expect(find.text('去往'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('去往'), findsNothing);
  });

  testWidgets('开启减少动态效果时菜单仍然可以打开', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(host(ImShellScreen(data: sampleHomeData(), actions: actions()), reduceMotion: true));
    await tester.pump();

    await tester.tap(find.byType(ImNavOrb));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('去往'), findsOneWidget);
  });

  testWidgets('相册的加载态使用真实 spinner 不会在 initState 触发断言', (tester) async {
    await tester.pumpWidget(host(const ImAlbumsPage(albums: [], loading: true)));
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
  });

  testWidgets('收藏为空时只提示还没有收藏，不引导去设置备份', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      host(
        ImLibraryPage(
          previewData: const ImLibraryData.empty(),
          initialFilter: ImLibraryFilter.favorites,
          onSetUpBackup: () {},
        ),
      ),
    );
    await tester.pump();

    // 回归：收藏查询为空只说明没收藏，不代表图库没备份；空态文案与行动都必须跟着 scope 走。
    expect(find.text('还没有收藏'), findsOneWidget);
    expect(find.text('去设置备份'), findsNothing);
  });

  testWidgets('查看器会跟随搜索结果移除已隐藏的照片', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final photos = [
      for (final id in ['a', 'b', 'c']) ImPhotoRef(id: id, createdAt: DateTime(2024)),
    ];
    final live = ValueNotifier<List<ImPhotoRef>>(photos);
    addTearDown(live.dispose);

    await tester.pumpWidget(host(ImViewerPage(photos: photos, initialIndex: 1, livePhotos: live)));
    await tester.pump();
    expect(find.text('2 / 3'), findsOneWidget);

    live.value = [photos[0], photos[2]];
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // 回归：从搜索进入查看器后，照片被锁定 / 删除不能还能横滑到；当前照片消失时落到相邻一张。
    expect(find.text('2 / 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('横屏高度不足时收起最近照片条，主视觉不被挤压', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      host(
        ImHomePage(
          data: sampleHomeData(),
          loading: false,
          onOpenMenu: () {},
          onOpenSettings: () {},
          onOpenLibrary: () {},
          onOpenSearch: () {},
          onOpenPhoto: (_, _) {},
          onOpenMemory: (_) {},
          onSetUpBackup: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 回归：横屏时最近照片条会把中间的照片压到 0 高度；空间不足先收起它。
    expect(find.text('最近拾起'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('相册详情首屏失败时显示重试入口', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var retried = false;
    await tester.pumpWidget(
      host(
        ImAlbumDetailPage(
          album: const ImAlbumRef(id: 'a', name: '夏天', photoCount: 12),
          photos: const [],
          loadFailed: true,
          onRetry: () => retried = true,
        ),
      ),
    );
    await tester.pump();

    // 回归：首屏超时曾直接显示空相册，没有重试入口。
    expect(find.text('重试'), findsOneWidget);
    await tester.tap(find.text('重试'));
    expect(retried, isTrue);
  });
}
