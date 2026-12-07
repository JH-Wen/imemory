import 'package:background_downloader/background_downloader.dart' show TaskStatus;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/constants/enums.dart';
import 'package:immich_mobile/domain/models/log.model.dart';
import 'package:immich_mobile/domain/services/timeline.service.dart';
import 'package:immich_mobile/imemory/data/im_footprint.dart';
import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/pages/albums/im_albums_page.dart';
import 'package:immich_mobile/imemory/pages/albums/im_create_album_page.dart';
import 'package:immich_mobile/imemory/pages/albums/im_local_albums_page.dart';
import 'package:immich_mobile/imemory/pages/backup/im_backup_page.dart';
import 'package:immich_mobile/imemory/pages/collections/im_trash_page.dart';
import 'package:immich_mobile/imemory/pages/folders/im_folder_page.dart';
import 'package:immich_mobile/imemory/pages/language/im_language_page.dart';
import 'package:immich_mobile/imemory/pages/library/im_library_page.dart';
import 'package:immich_mobile/imemory/pages/locked/im_pin_auth_page.dart';
import 'package:immich_mobile/imemory/pages/login/im_login_page.dart';
import 'package:immich_mobile/imemory/pages/login/im_welcome_page.dart';
import 'package:immich_mobile/imemory/pages/memories/im_memory_list_page.dart';
import 'package:immich_mobile/imemory/pages/people/im_people_page.dart';
import 'package:immich_mobile/imemory/pages/places/im_places_page.dart';
import 'package:immich_mobile/imemory/pages/search/im_search_page.dart';
import 'package:immich_mobile/imemory/pages/settings/im_notifications_page.dart';
import 'package:immich_mobile/imemory/pages/settings/im_settings_page.dart';
import 'package:immich_mobile/imemory/pages/sharing/im_partners_page.dart';
import 'package:immich_mobile/imemory/pages/sharing/im_shared_links_page.dart';
import 'package:immich_mobile/imemory/pages/shell/im_shell_page.dart';
import 'package:immich_mobile/imemory/pages/system/im_system_pages.dart';
import 'package:immich_mobile/imemory/pages/viewer/im_viewer_page.dart';
import 'package:immich_mobile/imemory/widgets/im_date_picker.dart';
import 'package:immich_mobile/imemory/widgets/im_paper.dart';
import 'package:immich_mobile/imemory/widgets/im_photo.dart';
import 'package:immich_mobile/imemory/widgets/im_timeline_header.dart';
import 'package:immich_mobile/models/auth/biometric_status.model.dart';
import 'package:immich_mobile/models/download/download_state.model.dart';
import 'package:immich_mobile/models/folder/recursive_folder.model.dart';
import 'package:immich_mobile/models/folder/root_folder.model.dart';
import 'package:immich_mobile/providers/asset_viewer/download.provider.dart';
import 'package:immich_mobile/providers/infrastructure/timeline.provider.dart';
import 'package:immich_mobile/providers/local_auth.provider.dart';
import 'package:immich_mobile/providers/server_info.provider.dart';
import 'package:immich_mobile/services/download.service.dart';
import 'package:immich_mobile/services/folder.service.dart';
import 'package:immich_mobile/services/local_auth.service.dart';
import 'package:immich_mobile/services/secure_storage.service.dart';
import 'package:immich_mobile/services/server_info.service.dart';
import 'package:mocktail/mocktail.dart';

import 'harness.dart';
import 'sample_data.dart';

/// 生成设计验收截图。文件名不以 `_test.dart` 结尾，所以常规 `flutter test` 不会收它。
/// 运行：`flutter test test/imemory/showcase/shots.dart`
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    debugDisableShadows = false;
    await setUpImShots();
    registerFallbackValue(SortOrder.asc);
    registerFallbackValue(const RootFolder(path: '/', subfolders: []));
  });

  tearDownAll(() => debugDisableShadows = true);

  ImShellActions actions() {
    return ImShellActions(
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
      albumCount: 12,
      peopleCount: 38,
    );
  }

  testWidgets('home', (tester) async {
    await captureImShot(tester, '01-home', ImShellScreen(data: sampleHomeData(), actions: actions()));
  });

  testWidgets('menu', (tester) async {
    await captureImShot(
      tester,
      '02-menu',
      ImShellScreen(data: sampleHomeData(), actions: actions(), initialMenuOpen: true),
    );
  });

  testWidgets('home dark', (tester) async {
    await captureImShot(tester, '03-home-dark', ImShellScreen(data: sampleHomeData(), actions: actions()), dark: true);
  });

  testWidgets('home loading', (tester) async {
    await captureImShot(
      tester,
      '04-home-loading',
      ImShellScreen(data: const ImHomeData.empty(), actions: actions(), loading: true),
    );
  });

  testWidgets('home empty', (tester) async {
    await captureImShot(tester, '05-home-empty', ImShellScreen(data: const ImHomeData.empty(), actions: actions()));
  });

  testWidgets('library', (tester) async {
    await captureImShot(
      tester,
      '06-library',
      ImLibraryPage(previewData: sampleLibraryData(), onOpenPhotos: (_, _, {includeArchive = false}) {}),
    );
  });

  testWidgets('library empty', (tester) async {
    await captureImShot(tester, '07-library-empty', const ImLibraryPage(previewData: ImLibraryData.empty()));
  });

  testWidgets('viewer', (tester) async {
    await captureImShot(
      tester,
      '08-viewer',
      ImViewerPage(photos: sampleAlbumPhotos('seaside'), initialIndex: 1, onClose: () {}),
    );
  });

  testWidgets('albums', (tester) async {
    await captureImShot(tester, '09-albums', ImAlbumsPage(albums: sampleAlbums()));
  });

  testWidgets('album detail', (tester) async {
    final album = sampleAlbums().first;
    await captureImShot(
      tester,
      '10-album',
      ImAlbumDetailPage(album: album, photos: sampleAlbumPhotos('seaside'), onAddPhotos: () {}, onOpenOptions: () {}),
    );
  });

  testWidgets('people', (tester) async {
    await captureImShot(tester, '11-people', ImPeoplePage(people: samplePeople()));
  });

  testWidgets('person', (tester) async {
    final person = samplePeople()[2];
    await captureImShot(tester, '12-person', ImPersonDetailPage(person: person, photos: sampleAlbumPhotos('flowers')));
  });

  testWidgets('search', (tester) async {
    await captureImShot(tester, '13-search', const ImSearchPage());
  });

  testWidgets('search results', (tester) async {
    await captureImShot(
      tester,
      '14-search-results',
      ImSearchPage(previewQuery: '海边', previewResults: sampleAlbumPhotos('seaside')),
    );
  });

  testWidgets('settings', (tester) async {
    await captureImShot(
      tester,
      '15-settings',
      ImSettingsScreen(
        user: sampleSettingsUser(),
        themeMode: ThemeMode.light,
        onThemeChanged: (_) {},
        version: '3.4.2',
        onBack: () {},
        onOpenBackup: () {},
        onOpenLanguage: () {},
      ),
    );
  });

  testWidgets('settings dark', (tester) async {
    await captureImShot(
      tester,
      '19-settings-dark',
      ImSettingsScreen(
        user: sampleSettingsUser(),
        themeMode: ThemeMode.dark,
        onThemeChanged: (_) {},
        version: '3.4.2',
        onBack: () {},
        onOpenBackup: () {},
        onOpenLanguage: () {},
      ),
      dark: true,
    );
  });

  testWidgets('menu dark', (tester) async {
    await captureImShot(
      tester,
      '20-menu-dark',
      ImShellScreen(data: sampleHomeData(), actions: actions(), initialMenuOpen: true),
      dark: true,
    );
  });

  testWidgets('backup', (tester) async {
    await captureImShot(
      tester,
      '21-backup',
      ImBackupScreen(
        summary: sampleBackup(uploading: 3),
        uploads: sampleUploads(),
        selectedAlbums: 2,
        notificationGranted: false,
        batteryGranted: true,
        showPermissions: true,
        onBack: () {},
        onOpenOptions: () {},
        onOpenAlbums: () {},
        onOpenUploads: () {},
        onTogglePermissions: () {},
        onStart: () {},
        onStop: () {},
        onToggleAutoBackup: (_) {},
        onOpenRemainder: () {},
      ),
    );
  });

  testWidgets('backup dark', (tester) async {
    await captureImShot(
      tester,
      '22-backup-dark',
      ImBackupScreen(
        summary: sampleBackup(uploading: 3),
        uploads: sampleUploads(),
        selectedAlbums: 2,
        notificationGranted: true,
        batteryGranted: true,
        showPermissions: true,
        onBack: () {},
        onOpenOptions: () {},
        onOpenAlbums: () {},
        onOpenUploads: () {},
        onTogglePermissions: () {},
        onStart: () {},
        onStop: () {},
        onToggleAutoBackup: (_) {},
        onOpenRemainder: () {},
      ),
      dark: true,
    );
  });

  testWidgets('backup preparing', (tester) async {
    await captureImShot(
      tester,
      '23-backup-preparing',
      ImBackupScreen(
        summary: sampleBackup(syncing: true, processing: 12),
        selectedAlbums: 2,
        onBack: () {},
        onOpenOptions: () {},
        onOpenAlbums: () {},
        onOpenUploads: () {},
        onTogglePermissions: () {},
        onStart: () {},
        onStop: () {},
      ),
    );
  });

  testWidgets('language', (tester) async {
    await captureImShot(
      tester,
      '24-language',
      ImLanguageScreen(options: sampleLanguages(), query: '', onQueryChanged: (_) {}, onSelect: (_) {}, onBack: () {}),
    );
  });

  testWidgets('language dark', (tester) async {
    await captureImShot(
      tester,
      '25-language-dark',
      ImLanguageScreen(options: sampleLanguages(), query: '', onQueryChanged: (_) {}, onSelect: (_) {}, onBack: () {}),
      dark: true,
    );
  });

  testWidgets('create album', (tester) async {
    await captureImShot(tester, '26-create-album', const ImCreateAlbumPage());
  });

  testWidgets('create album dark', (tester) async {
    await captureImShot(tester, '27-create-album-dark', const ImCreateAlbumPage(), dark: true);
  });

  testWidgets('welcome', (tester) async {
    await captureImShot(tester, '16-welcome', const ImWelcomeScreen());
  });

  testWidgets('welcome second', (tester) async {
    await captureImShot(tester, '17-welcome-second', const ImWelcomeScreen(initialPage: 1));
  });

  testWidgets('login', (tester) async {
    await captureImShot(
      tester,
      '18-login',
      ImLoginScreen(
        initialServer: 'https://photos.example.com',
        version: '3.4.2',
        onSubmit: (_, _, _) {},
        onAdvanced: () {},
        onLogs: () {},
      ),
    );
  });

  // ---- 二级页面（第三轮）----

  testWidgets('date picker', (tester) async {
    await captureImShot(tester, '28-date-picker', const _PickerStage());
  });

  testWidgets('date picker dark', (tester) async {
    await captureImShot(tester, '29-date-picker-dark', const _PickerStage(), dark: true);
  });

  testWidgets('notifications', (tester) async {
    await captureImShot(tester, '30-notifications', ImNotificationsScreen(enabled: true, onBack: () {}));
  });

  testWidgets('notifications off dark', (tester) async {
    await captureImShot(
      tester,
      '31-notifications-off-dark',
      ImNotificationsScreen(enabled: false, onBack: () {}),
      dark: true,
    );
  });

  List<ImPlace> places() => [
    for (final (name, photo) in [
      ('京都', 'forest'),
      ('冲绳', 'seaside'),
      ('北海道', 'lake'),
      ('上海', 'coffee'),
      ('杭州', 'flowers'),
      ('大阪', 'picnic'),
    ])
      ImPlace(name: name, cover: samplePhoto(photo)),
  ];

  List<ImFootprintCity> footprint() => [
    ImFootprintCity(name: '上海', latitude: 31.23, longitude: 121.47, count: 1840, firstSeen: DateTime(2016, 3, 2)),
    ImFootprintCity(name: '杭州', latitude: 30.27, longitude: 120.15, count: 320, firstSeen: DateTime(2017, 4, 9)),
    ImFootprintCity(name: '京都', latitude: 35.01, longitude: 135.77, count: 412, firstSeen: DateTime(2019, 11, 20)),
    ImFootprintCity(name: '大阪', latitude: 34.69, longitude: 135.50, count: 158, firstSeen: DateTime(2019, 11, 23)),
    ImFootprintCity(name: '北海道', latitude: 43.06, longitude: 141.35, count: 260, firstSeen: DateTime(2022, 2, 5)),
    ImFootprintCity(name: '冲绳', latitude: 26.21, longitude: 127.68, count: 190, firstSeen: DateTime(2024, 7, 14)),
    ImFootprintCity(name: '成都', latitude: 30.57, longitude: 104.07, count: 95, firstSeen: DateTime(2025, 5, 1)),
  ];

  testWidgets('places', (tester) async {
    await captureImShot(
      tester,
      '32-places',
      ImPlacesScreen(places: places(), map: const _MapStub(), footprint: footprint(), onBack: () {}),
    );
  });

  testWidgets('places dark', (tester) async {
    await captureImShot(
      tester,
      '33-places-dark',
      ImPlacesScreen(places: places(), map: const _MapStub(), footprint: footprint(), onBack: () {}),
      dark: true,
    );
  });

  List<Override> pinOverrides() {
    final service = _MockLocalAuth();
    when(
      service.getStatus,
    ).thenAnswer((_) async => const BiometricStatus(availableBiometrics: [], canAuthenticate: true));
    return [localAuthProvider.overrideWith((ref) => LocalAuthNotifier(service, _MockSecureStorage()))];
  }

  testWidgets('pin', (tester) async {
    await captureImShot(tester, '34-pin', const ImPinAuthPage(), overrides: pinOverrides());
  });

  testWidgets('pin create dark', (tester) async {
    await captureImShot(
      tester,
      '35-pin-create-dark',
      const ImPinAuthPage(createPinCode: true),
      overrides: pinOverrides(),
      dark: true,
    );
  });

  List<Override> timelineOverrides() => [
    timelineServiceProvider.overrideWith(
      (ref) => TimelineService((
        assetSource: (_, _) async => const [],
        bucketSource: () => Stream.value(const []),
        origin: TimelineOrigin.main,
      )),
    ),
  ];

  testWidgets('timeline header', (tester) async {
    await captureImShot(tester, '36-timeline-header', const _TimelineStage(), overrides: timelineOverrides());
  });

  testWidgets('timeline header dark', (tester) async {
    await captureImShot(
      tester,
      '37-timeline-header-dark',
      const _TimelineStage(),
      overrides: timelineOverrides(),
      dark: true,
    );
  });

  // ---- 二级页面（第四轮）----

  List<ImSharedLinkRef> links() {
    final now = DateTime.now();
    return [
      ImSharedLinkRef(
        id: '1',
        title: '海边与远方',
        description: '给爸妈看的夏天',
        cover: samplePhoto('seaside'),
        expiresAt: now.add(const Duration(days: 6, hours: 2)),
        allowDownload: true,
        showMetadata: true,
      ),
      ImSharedLinkRef(id: '2', title: '猫的日子', cover: samplePhoto('cat'), allowUpload: true, allowDownload: true),
      ImSharedLinkRef(
        id: '3',
        title: '',
        isAlbum: false,
        cover: samplePhoto('birthday'),
        expiresAt: now.subtract(const Duration(days: 2)),
      ),
      const ImSharedLinkRef(id: '4', title: '2024 的冬天'),
    ];
  }

  testWidgets('shared links', (tester) async {
    await captureImShot(tester, '38-shared-links', ImSharedLinksScreen(links: links(), onBack: () {}));
  });

  testWidgets('shared links dark', (tester) async {
    await captureImShot(tester, '39-shared-links-dark', ImSharedLinksScreen(links: links(), onBack: () {}), dark: true);
  });

  const partners = [
    ImPartnerRef(id: '1', name: '小雨', email: 'xiaoyu@wengreen.local'),
    ImPartnerRef(id: '2', name: 'Mom', email: 'mom@wengreen.local'),
  ];

  testWidgets('partners', (tester) async {
    await captureImShot(tester, '40-partners', ImPartnersScreen(partners: partners, onAdd: () {}, onBack: () {}));
  });

  testWidgets('partners empty dark', (tester) async {
    await captureImShot(
      tester,
      '41-partners-empty-dark',
      ImPartnersScreen(partners: const [], onAdd: () {}, onBack: () {}),
      dark: true,
    );
  });

  List<ImMemoryCardRef> memories() => [
    ImMemoryCardRef(title: '2025年12月7日', cover: samplePhoto('lake'), count: 12, saved: true),
    ImMemoryCardRef(title: '2024年12月7日', cover: samplePhoto('picnic'), count: 8),
    ImMemoryCardRef(title: '小雨的生日', cover: samplePhoto('birthday'), count: 23, birthday: true),
    ImMemoryCardRef(title: '2022年12月7日', cover: samplePhoto('rain'), count: 5),
  ];

  testWidgets('memories', (tester) async {
    await captureImShot(tester, '42-memories', ImMemoryListScreen(memories: memories(), onBack: () {}));
  });

  testWidgets('memories dark', (tester) async {
    await captureImShot(
      tester,
      '43-memories-dark',
      ImMemoryListScreen(memories: memories(), onBack: () {}),
      dark: true,
    );
  });

  testWidgets('device albums', (tester) async {
    final covers = {'1': 'cat', '2': 'coffee', '3': 'forest', '4': 'flowers'};
    await captureImShot(
      tester,
      '44-device-albums',
      ImLocalAlbumsScreen(
        albums: const [
          ImDeviceAlbumRef(id: '1', name: 'Camera', count: 1284),
          ImDeviceAlbumRef(id: '2', name: 'Screenshots', count: 96),
          ImDeviceAlbumRef(id: '3', name: 'WeChat', count: 412),
          ImDeviceAlbumRef(id: '4', name: 'Download', count: 37),
        ],
        coverBuilder: (album) => Image(image: sampleImage(covers[album.id]!), fit: BoxFit.cover),
        onBack: () {},
      ),
    );
  });

  testWidgets('upstream app bar', (tester) async {
    await captureImShot(
      tester,
      '45-upstream-app-bar',
      Scaffold(
        appBar: AppBar(leading: const BackButton(), title: const Text('共享链接设置')),
        body: const ListTile(title: Text('上游页面的返回键与标题')),
      ),
    );
  });

  // ---- 二级页面总览补图 ----

  testWidgets('trash', (tester) async {
    await captureImShot(
      tester,
      '46-trash',
      const _TimelineStage(title: '回收站', eyebrow: 'iMemory · Trash', notice: ImTrashNotice()),
      overrides: [
        ...timelineOverrides(),
        serverInfoProvider.overrideWith((ref) => ServerInfoNotifier(_MockServerInfo())),
      ],
    );
  });

  testWidgets('archive', (tester) async {
    await captureImShot(
      tester,
      '47-archive-dark',
      const _TimelineStage(title: '归档', eyebrow: 'iMemory · Archive'),
      overrides: timelineOverrides(),
      dark: true,
    );
  });

  testWidgets('folders', (tester) async {
    final service = _MockFolderService();
    when(() => service.getFolderStructure(any())).thenAnswer(
      (_) async => const RootFolder(
        path: '/',
        subfolders: [
          RecursiveFolder(
            name: 'Camera',
            path: '/',
            subfolders: [RecursiveFolder(name: '2025', path: '/Camera', subfolders: [])],
          ),
          RecursiveFolder(name: 'Pictures', path: '/', subfolders: []),
          RecursiveFolder(
            name: '家人共享',
            path: '/',
            subfolders: [
              RecursiveFolder(name: 'a', path: '/家人共享', subfolders: []),
              RecursiveFolder(name: 'b', path: '/家人共享', subfolders: []),
            ],
          ),
          RecursiveFolder(name: 'Screenshots', path: '/', subfolders: []),
        ],
      ),
    );
    when(() => service.getFolderAssets(any(), any())).thenAnswer((_) async => const []);
    await captureImShot(
      tester,
      '48-folders',
      const ImFolderPage(),
      overrides: [folderServiceProvider.overrideWithValue(service)],
    );
  });

  testWidgets('logs', (tester) async {
    final now = DateTime(2026, 12, 7, 21, 14, 3);
    LogMessage log(String message, LogLevel level, String logger, int seconds) => LogMessage(
      message: message,
      level: level,
      createdAt: now.subtract(Duration(seconds: seconds)),
      logger: logger,
    );
    await captureImShot(
      tester,
      '49-logs',
      ImAppLogScreen(
        messages: [
          log('Backup finished: 12 uploaded, 0 failed', LogLevel.info, 'BackupService', 4),
          log('Slow response from /api/sync/stream (2.4s)', LogLevel.warning, 'SyncStreamService', 40),
          log(
            'Upload failed for IMG_2041.HEIC\nSocketException: Connection reset by peer',
            LogLevel.severe,
            'UploadService',
            95,
          ),
          log('Websocket connected', LogLevel.info, 'WebsocketNotifier', 180),
          log('Thumbnail cache trimmed to 512 MB', LogLevel.fine, 'CacheManager', 600),
        ],
        onBack: () {},
      ),
    );
  });

  testWidgets('downloads', (tester) async {
    await captureImShot(
      tester,
      '50-downloads',
      const ImDownloadsPage(),
      overrides: [downloadStateProvider.overrideWith((ref) => _FakeDownloads(_MockDownloadService()))],
    );
  });

  testWidgets('places locating', (tester) async {
    await captureImShot(
      tester,
      '51-places-locating',
      ImPlacesScreen(places: places(), mapLocating: true, onBack: () {}),
    );
  });

  testWidgets('places footprint', (tester) async {
    await captureImShot(
      tester,
      '52-places-footprint',
      ImPlacesScreen(places: places(), map: const _MapStub(), footprint: footprint(), onBack: () {}),
      size: const Size(390, 1240),
    );
  });

  testWidgets('places footprint dark', (tester) async {
    await captureImShot(
      tester,
      '53-places-footprint-dark',
      ImPlacesScreen(places: places(), map: const _MapStub(), footprint: footprint(), onBack: () {}),
      size: const Size(390, 1240),
      dark: true,
    );
  });
}

class _MockLocalAuth extends Mock implements LocalAuthService {}

class _MockServerInfo extends Mock implements ServerInfoService {}

class _MockFolderService extends Mock implements FolderService {}

class _MockDownloadService extends Mock implements DownloadService {}

class _FakeDownloads extends DownloadStateNotifier {
  _FakeDownloads(super.service) {
    state = const DownloadState(
      downloadStatus: TaskStatus.running,
      showProgress: true,
      taskProgress: {
        'a': DownloadInfo(fileName: 'IMG_2041.HEIC', progress: 0.72, status: TaskStatus.running),
        'b': DownloadInfo(fileName: 'VID_0815.MOV', progress: 0.18, status: TaskStatus.running),
        'c': DownloadInfo(fileName: 'IMG_1999.JPG', progress: 1, status: TaskStatus.complete),
      },
    );
  }
}

class _MockSecureStorage extends Mock implements SecureStorageService {}

/// 日期选择器摆在搜索页上方的样子：纸面背景 + 遮罩 + 台历。
class _PickerStage extends StatelessWidget {
  const _PickerStage();

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Stack(
      fit: StackFit.expand,
      children: [
        const ImWash(),
        ColoredBox(color: colors.overlay),
        SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: ImDateRangePicker(
                today: DateTime(2026, 12, 7),
                lastDate: DateTime(2026, 12, 7),
                initialRange: DateTimeRange(start: DateTime(2026, 12, 1), end: DateTime(2026, 12, 5)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 地图在测试里起不来，用一张手绘纸地图代替。
class _MapStub extends StatelessWidget {
  const _MapStub();

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return CustomPaint(
      painter: _MapPainter(land: colors.canvasDeep, water: colors.sageWash, line: colors.line),
    );
  }
}

class _MapPainter extends CustomPainter {
  const _MapPainter({required this.land, required this.water, required this.line});

  final Color land;
  final Color water;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = water);
    final coast = Path()
      ..moveTo(size.width * 0.35, 0)
      ..cubicTo(
        size.width * 0.5,
        size.height * 0.3,
        size.width * 0.3,
        size.height * 0.6,
        size.width * 0.55,
        size.height,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(coast, Paint()..color = land);
    final grid = Paint()
      ..color = line
      ..strokeWidth = 0.6;
    for (var x = 0.0; x < size.width; x += 36) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = 0.0; y < size.height; y += 36) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter oldDelegate) => false;
}

/// 上游时间线页的页头：iMemory 扉页 + 一片照片网格。
class _TimelineStage extends StatelessWidget {
  const _TimelineStage({this.title = '收藏', this.eyebrow = 'iMemory · Favorites', this.notice});

  final String title;
  final String eyebrow;
  final Widget? notice;

  @override
  Widget build(BuildContext context) {
    final photos = sampleLibraryData().groups.expand((group) => group.photos).toList();
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          ImTimelineHeader(title: title, eyebrow: eyebrow),
          if (notice != null) SliverToBoxAdapter(child: notice),
          SliverPadding(
            padding: const EdgeInsets.only(top: 8),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 2,
                crossAxisSpacing: 2,
              ),
              itemCount: photos.length,
              itemBuilder: (context, index) => ImPhoto(photo: photos[index], radius: 0, hero: false),
            ),
          ),
        ],
      ),
    );
  }
}
