import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_theme.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/pages/albums/im_albums_page.dart';
import 'package:immich_mobile/imemory/pages/backup/im_backup_page.dart';
import 'package:immich_mobile/imemory/pages/home/im_home_page.dart';
import 'package:immich_mobile/imemory/pages/library/im_library_page.dart';
import 'package:immich_mobile/imemory/pages/settings/im_settings_page.dart';
import 'package:immich_mobile/imemory/pages/shell/im_shell_page.dart';
import 'package:immich_mobile/imemory/pages/viewer/im_viewer_page.dart';
import 'package:immich_mobile/imemory/providers/im_providers.dart';
import 'package:immich_mobile/imemory/providers/im_theme_providers.dart';
import 'package:immich_mobile/imemory/widgets/im_backup_status.dart';
import 'package:immich_mobile/imemory/widgets/im_controls.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';
import 'package:immich_mobile/imemory/widgets/im_nav.dart';
import 'package:immich_mobile/providers/infrastructure/readonly_mode.provider.dart';
import 'package:immich_ui/immich_ui.dart' show ImmichThemeProvider;

import 'showcase/sample_data.dart';

class _ReadOnlyOff extends ReadOnlyModeNotifier {
  @override
  bool build() => false;
}

void main() {
  const locale = Locale('zh');

  // 1×1 透明 PNG。带 remoteId 的照片在测试里也要给一张演示图，否则 [ImPhoto]
  // 会去取生产缩略图，进而依赖没初始化的 Store。
  final pixel = MemoryImage(
    base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='),
  );

  ImShellActions actions() => ImShellActions(
    openLibrary: () {},
    openSearch: () {},
    openAlbums: () {},
    openPeople: () {},
    openFavorites: () {},
    openFeatures: () {},
    openSettings: () {},
    openPhoto: (_, _) {},
    openMemory: (_) {},
    setUpBackup: () {},
  );

  Widget host(Widget child, {bool reduceMotion = false, List<Override> overrides = const []}) {
    return ProviderScope(
      // 只读判断依赖本地设置；测试里固定为关闭，避免每个用例都去初始化 Store。
      overrides: [readonlyModeProvider.overrideWith(_ReadOnlyOff.new), ...overrides],
      child: MediaQuery(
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

  testWidgets('菜单可以向右拖回关闭', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(host(ImShellScreen(data: sampleHomeData(), actions: actions(), initialMenuOpen: true)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('去往'), findsOneWidget);

    // 回归：菜单只能点右上角关闭；向右拖动应当跟手收起。
    await tester.drag(find.byType(ImMenuPanel), const Offset(320, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('去往'), findsNothing);
  });

  testWidgets('外观分段控件等宽排列并回调所选模式', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    ThemeMode? changed;
    await tester.pumpWidget(
      host(
        ImSettingsScreen(
          user: sampleSettingsUser(),
          themeMode: ThemeMode.light,
          onThemeChanged: (mode) => changed = mode,
          onBack: () {},
        ),
      ),
    );
    await tester.pump();

    // 回归：选中态曾缩成一条窄胶囊；滑块宽度必须是三等分之一。
    final segmented = find.byType(ImSegmented<ThemeMode>);
    final width = tester.getSize(segmented).width;
    final thumb = tester.getSize(find.byType(AnimatedPositioned).first).width;
    expect(thumb, closeTo((width - 8) / 3, 1.5));

    await tester.tap(find.text('深色'));
    expect(changed, ThemeMode.dark);
  });

  testWidgets('首页显示备份状态并可进入备份页', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var opened = false;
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
          onOpenBackup: () => opened = true,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('还有 182 张待备份'), findsOneWidget);
    await tester.tap(find.text('还有 182 张待备份'));
    await tester.pump();
    expect(opened, isTrue);
  });

  testWidgets('首页只在还有照片没备份时显示备份状态', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Future<void> pumpHome(ImBackupSummary backup) async {
      await tester.pumpWidget(
        host(
          ImHomePage(
            data: sampleHomeData().copyWith(backup: backup),
            loading: false,
            onOpenMenu: () {},
            onOpenSettings: () {},
            onOpenLibrary: () {},
            onOpenSearch: () {},
            onOpenPhoto: (_, _) {},
            onOpenMemory: (_) {},
            onOpenBackup: () {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    ImBackupSummary summary({required int remaining, bool enabled = true}) => ImBackupSummary(
      enabled: enabled,
      total: 1284,
      backedUp: 1284 - remaining,
      remaining: remaining,
      processing: 0,
      uploading: 0,
      syncing: false,
      failed: 0,
    );

    // 全部备份完成：不显示「全部 N 张已备份」。
    await pumpHome(summary(remaining: 0));
    expect(find.byType(ImBackupStrip), findsNothing);

    // 自动备份关闭：即使还有照片没备份，首页也不显示「自动备份已关闭」。
    await pumpHome(summary(remaining: 3, enabled: false));
    expect(find.byType(ImBackupStrip), findsNothing);

    // 又有照片没备份：重新出现。
    await pumpHome(summary(remaining: 3));
    expect(find.text('还有 3 张待备份'), findsOneWidget);
  });

  testWidgets('备份上传中可以暂停，也能关闭自动备份', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var stopped = false;
    bool? auto;
    await tester.pumpWidget(
      host(
        ImBackupScreen(
          summary: sampleBackup(uploading: 2),
          uploads: sampleUploads(),
          selectedAlbums: 2,
          onBack: () {},
          onStop: () => stopped = true,
          onToggleAutoBackup: (value) => auto = value,
          onStart: () {},
          onEnable: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 回归：startForegroundBackup 要等整批上传，不能 await 到按钮一直禁用。
    expect(find.text('暂停备份'), findsOneWidget);
    await tester.tap(find.text('暂停备份'));
    expect(stopped, isTrue);

    // 回归：新页面曾经只能开启自动备份，没有关闭入口。
    await tester.tap(find.byType(Switch));
    expect(auto, isFalse);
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

  testWidgets('查看器在可见性核验完成前不显示大图', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final photos = [ImPhotoRef(id: 'a', remoteId: 'a', image: pixel, createdAt: DateTime(2024))];
    final gate = StreamController<Set<String>>();
    addTearDown(gate.close);

    await tester.pumpWidget(
      host(
        ImLiveViewer(photos: photos, initialIndex: 0),
        overrides: [imHiddenAssetIdsProvider.overrideWith((ref, key) => gate.stream)],
      ),
    );
    await tester.pump();

    // 回归：首次核验完成前，可能已经被锁定的旧资产不能先被画出来。
    expect(find.byType(ImViewerPage), findsNothing);

    gate.add(const <String>{});
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(ImViewerPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('搜索查看器跟随实时列表增长而不是打开时的快照', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final first = ImPhotoRef(id: 'a', remoteId: 'a', image: pixel, createdAt: DateTime(2024));
    final live = ValueNotifier<List<ImPhotoRef>>([first]);
    addTearDown(live.dispose);

    await tester.pumpWidget(
      host(
        ImLiveViewer(photos: [first], initialIndex: 0, livePhotos: live),
        overrides: [imHiddenAssetIdsProvider.overrideWith((ref, key) => Stream.value(const <String>{}))],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1 / 1'), findsOneWidget);

    live.value = [first, ImPhotoRef(id: 'b', remoteId: 'b', image: pixel, createdAt: DateTime(2024))];
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 回归：生产入口曾只监听打开时的快照，恢复后的照片不会回到查看器。
    expect(find.text('1 / 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('查看器会移除已被锁定或删除的远端照片', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final photos = [
      ImPhotoRef(id: 'a', remoteId: 'a', image: pixel, createdAt: DateTime(2024)),
      ImPhotoRef(id: 'b', remoteId: 'b', image: pixel, createdAt: DateTime(2024)),
    ];

    await tester.pumpWidget(
      host(
        ImLiveViewer(photos: photos, initialIndex: 1),
        overrides: [
          imHiddenAssetIdsProvider.overrideWith((ref, key) => Stream.value(const <String>{'b'})),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 回归：b 被隐藏后查看器只剩 a，不能还能滑到 b。
    expect(find.text('1 / 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('核验成功后再失败会显示重试而不是继续展示旧照片', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final photos = [ImPhotoRef(id: 'a', remoteId: 'a', image: pixel, createdAt: DateTime(2024))];
    final gate = StreamController<Set<String>>();
    addTearDown(gate.close);

    await tester.pumpWidget(
      host(ImLiveViewer(photos: photos), overrides: [imHiddenAssetIdsProvider.overrideWith((ref, key) => gate.stream)]),
    );
    await tester.pump();
    gate.add(const <String>{});
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ImViewerPage), findsOneWidget);

    gate.addError(StateError('visibility failed'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 回归：Riverpod 2 在 AsyncError 里保留上一次成功值，不能把它当成仍然可见。
    expect(find.byType(ImViewerPage), findsNothing);
    expect(find.text('重试'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('核验失败后重试发现全部不可见时关闭查看器', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final photos = [ImPhotoRef(id: 'a', remoteId: 'a', image: pixel, createdAt: DateTime(2024))];
    final gate = StreamController<Set<String>>();
    addTearDown(gate.close);
    var closed = false;
    var attempt = 0;

    await tester.pumpWidget(
      host(
        ImLiveViewer(photos: photos, onClose: () => closed = true),
        overrides: [
          imHiddenAssetIdsProvider.overrideWith((ref, key) {
            attempt++;
            // 第一次订阅先成功再报错；重试时整批已不可见。
            return attempt == 1 ? gate.stream : Stream.value(const <String>{'a'});
          }),
        ],
      ),
    );
    await tester.pump();
    gate.add(const <String>{});
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ImViewerPage), findsOneWidget);

    gate.addError(StateError('visibility failed'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('重试'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 回归：失败占位卸载过查看器，重试拿到空列表时曾新建空页面而留下空白路由。
    expect(closed, isTrue);
    expect(find.byType(ImViewerPage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('首帧核验发现全部不可见时关闭查看器而不是留空白页', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final photos = [ImPhotoRef(id: 'a', remoteId: 'a', image: pixel, createdAt: DateTime(2024))];
    var closed = false;

    await tester.pumpWidget(
      host(
        ImLiveViewer(photos: photos, onClose: () => closed = true),
        overrides: [
          imHiddenAssetIdsProvider.overrideWith((ref, key) => Stream.value(const <String>{'a'})),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 回归：空列表曾渲染成 SizedBox，路由留在深色空白页上。
    expect(closed, isTrue);
    expect(find.byType(ImViewerPage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('实时列表增长时停在当前照片而不是回到打开的那张', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final a = ImPhotoRef(id: 'a', remoteId: 'a', image: pixel, createdAt: DateTime(2024));
    final b = ImPhotoRef(id: 'b', remoteId: 'b', image: pixel, createdAt: DateTime(2024));
    final c = ImPhotoRef(id: 'c', remoteId: 'c', image: pixel, createdAt: DateTime(2024));
    final live = ValueNotifier<List<ImPhotoRef>>([a, b]);
    addTearDown(live.dispose);

    await tester.pumpWidget(
      host(
        ImLiveViewer(photos: [a, b], initialIndex: 1, livePhotos: live),
        overrides: [imHiddenAssetIdsProvider.overrideWith((ref, key) => Stream.value(const <String>{}))],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2 / 2'), findsOneWidget);

    live.value = [a, b, c];
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 回归：列表变化曾换掉 provider key，等待期间销毁查看器，把用户送回打开时的照片。
    expect(find.text('2 / 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('搜索入口沿用搜索自己的缺行与归档规则', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    ImVisibilityKey? seen;
    final photos = [ImPhotoRef(id: 'a', remoteId: 'a', image: pixel, createdAt: DateTime(2024))];

    await tester.pumpWidget(
      host(
        ImLiveViewer(photos: photos, missingIsHidden: false, includeArchive: false),
        overrides: [
          imHiddenAssetIdsProvider.overrideWith((ref, key) {
            seen = key;
            return Stream.value(const <String>{});
          }),
        ],
      ),
    );
    await tester.pump();

    // 回归：搜索列表保留尚未同步的照片，查看器却按时间线规则再次过滤，导致点了打不开。
    expect(seen?.missingIsHidden, isFalse);
    expect(seen?.includeArchive, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('本地照片被系统相册删除后会从查看器撤下', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final photos = [
      ImPhotoRef(id: 'l1', image: pixel, createdAt: DateTime(2024)),
      ImPhotoRef(id: 'l2', image: pixel, createdAt: DateTime(2024)),
    ];

    await tester.pumpWidget(
      host(
        ImLiveViewer(photos: photos, initialIndex: 0),
        overrides: [
          imHiddenLocalAssetIdsProvider.overrideWith((ref, key) => Stream.value(const <String>{'l1'})),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 回归：纯本地照片只跳过远端查询，本地行消失后查看器仍停在旧图。
    expect(find.text('1 / 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('状态纸签在窄屏长名称下省略而不是横向溢出', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      host(
        const Center(
          child: SizedBox(
            width: 240,
            child: ImStatusPill(icon: ImGlyph.users, label: '这是一个非常非常长的相册名称，长到不可能塞进一行纸签里', trailing: Text('12')),
          ),
        ),
      ),
    );

    // 回归：曾经只给 Text 加 ellipsis，但 Row 给的宽度无界，长名称直接把纸签撑破。
    expect(tester.takeException(), isNull);
    expect(find.byType(ImStatusPill), findsOneWidget);
  });

  test('主题预览只在持久化值追上时退场', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(imThemeModePreviewProvider.notifier);

    notifier.preview(ThemeMode.dark);
    expect(container.read(imThemeModePreviewProvider), ThemeMode.dark);

    // 回归：上一次写入的旧值回流时不能把刚选的深色撤掉。
    notifier.settle(ThemeMode.light);
    expect(container.read(imThemeModePreviewProvider), ThemeMode.dark);

    notifier.settle(ThemeMode.dark);
    expect(container.read(imThemeModePreviewProvider), isNull);
  });
  testWidgets('上游主题外壳之下仍拿得到深色调色板', (tester) async {
    // 回归：ImmichThemeProvider 用 copyWith(extensions: ...) 整体替换扩展，
    // 新 UI 在深色模式下一直画浅色纸面，切换外观看起来毫无变化。
    ImColors? scoped;
    ImColors? fallback;
    await tester.pumpWidget(
      MaterialApp(
        theme: ImTheme.light(),
        darkTheme: ImTheme.dark(),
        themeMode: ThemeMode.dark,
        builder: (context, child) => ImmichThemeProvider(
          colorScheme: Theme.of(context).colorScheme,
          child: Column(
            children: [
              Builder(
                builder: (context) {
                  fallback = context.im;
                  return const SizedBox.shrink();
                },
              ),
              Expanded(
                child: ImThemeScope(colors: context.im, child: child!),
              ),
            ],
          ),
        ),
        home: Builder(
          builder: (context) {
            scoped = context.im;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(scoped?.brightness, Brightness.dark);
    expect(scoped?.canvas, ImColors.dark.canvas);
    // 没有 ImThemeScope 时也要按亮度回落，而不是固定浅色。
    expect(fallback?.brightness, Brightness.dark);
  });
}
