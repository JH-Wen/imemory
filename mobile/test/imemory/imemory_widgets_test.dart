import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:immich_mobile/imemory/design/im_theme.dart';
import 'package:immich_mobile/imemory/pages/albums/im_albums_page.dart';
import 'package:immich_mobile/imemory/pages/shell/im_shell_page.dart';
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
}
