import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:immich_mobile/imemory/models/im_models.dart';
import 'package:immich_mobile/imemory/pages/albums/im_albums_page.dart';
import 'package:immich_mobile/imemory/pages/library/im_library_page.dart';
import 'package:immich_mobile/imemory/pages/login/im_login_page.dart';
import 'package:immich_mobile/imemory/pages/login/im_welcome_page.dart';
import 'package:immich_mobile/imemory/pages/people/im_people_page.dart';
import 'package:immich_mobile/imemory/pages/search/im_search_page.dart';
import 'package:immich_mobile/imemory/pages/settings/im_settings_page.dart';
import 'package:immich_mobile/imemory/pages/shell/im_shell_page.dart';
import 'package:immich_mobile/imemory/pages/viewer/im_viewer_page.dart';

import 'harness.dart';
import 'sample_data.dart';

/// 生成设计验收截图。文件名不以 `_test.dart` 结尾，所以常规 `flutter test` 不会收它。
/// 运行：`flutter test test/imemory/showcase/shots.dart`
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    debugDisableShadows = false;
    await setUpImShots();
  });

  tearDownAll(() => debugDisableShadows = true);

  ImShellActions actions() {
    return ImShellActions(
      openLibrary: () {},
      openSearch: () {},
      openAlbums: () {},
      openLibraryHub: () {},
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
      ImAlbumDetailPage(album: album, photos: sampleAlbumPhotos('seaside'), onAddPhotos: () {}),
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
      ),
    );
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
}
