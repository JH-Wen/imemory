import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/imemory/design/im_theme.dart';
import 'package:immich_mobile/providers/infrastructure/readonly_mode.provider.dart';
import 'package:intl/date_symbol_data_local.dart';

const Size imShotSize = Size(390, 844);
// 2x 足够看清细节，仓库里的 18 张截图从 29MB 降到十几 MB；真机渲染不受影响。
const double imShotDpr = 2;
const String imShotDir = '../docs/imemory/design/screenshots/mobile';

final GlobalKey imShotKey = GlobalKey();

class _ReadOnlyOff extends ReadOnlyModeNotifier {
  @override
  bool build() => false;
}

Future<void> loadImemoryFonts() async {
  Future<void> load(String family, String path) async {
    final bytes = await File(path).readAsBytes();
    final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  await load('ImSerif', 'assets/imemory/fonts/Fraunces.ttf');
  await load('ImSerifSC', 'assets/imemory/fonts/ImSerifSC-subset.ttf');
  await load('ImSansSC', 'assets/imemory/fonts/ImSansSC-subset.ttf');
  await load('GoogleSans', 'fonts/GoogleSans/GoogleSans-Regular.ttf');
  await load('GoogleSans-Medium', 'fonts/GoogleSans/GoogleSans-Medium.ttf');
  await load('GoogleSans-SemiBold', 'fonts/GoogleSans/GoogleSans-SemiBold.ttf');
  await load('GoogleSans-Bold', 'fonts/GoogleSans/GoogleSans-Bold.ttf');
  await load('GoogleSansCode', 'fonts/GoogleSansCode/GoogleSansCode-Regular.ttf');
}

/// 把一棵页面树放进和真机一致的画布：390×844、DPR 2、有状态栏/底部安全区，
/// 再编码成 PNG。所有截图都经过这里，保证尺寸、字体、主题一致。
Future<void> captureImShot(
  WidgetTester tester,
  String name,
  Widget child, {
  Size size = imShotSize,
  bool dark = false,
  double textScale = 1,
  Locale locale = const Locale('zh'),
  Duration settle = const Duration(milliseconds: 900),
  List<Override> overrides = const [],
}) async {
  await tester.binding.setSurfaceSize(size);
  tester.view.devicePixelRatio = imShotDpr;
  tester.view.physicalSize = size * imShotDpr;

  await tester.pumpWidget(
    ProviderScope(
      overrides: [readonlyModeProvider.overrideWith(_ReadOnlyOff.new), ...overrides],
      child: RepaintBoundary(
        key: imShotKey,
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            devicePixelRatio: imShotDpr,
            padding: const EdgeInsets.only(top: 47, bottom: 34),
            viewPadding: const EdgeInsets.only(top: 47, bottom: 34),
            textScaler: TextScaler.linear(textScale),
          ),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'iMemory',
            theme: dark ? ImTheme.dark(locale: locale) : ImTheme.light(locale: locale),
            locale: locale,
            supportedLocales: const [Locale('zh'), Locale('en'), Locale('ja')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: child,
          ),
        ),
      ),
    ),
  );

  await tester.pump();
  await tester.pump(settle);
  final exception = tester.takeException();
  if (exception != null) {
    throw TestFailure('iMemory screenshot "$name" failed: $exception');
  }
  // 图片解码走真实的 event loop；假时钟下有些照片会停在占位色。
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 700)));
  await tester.pump(const Duration(milliseconds: 120));

  final boundary = imShotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: imShotDpr);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$imShotDir/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
    image.dispose();
  });
  await tester.binding.setSurfaceSize(null);
}

Future<void> setUpImShots() async {
  await initializeDateFormatting('zh');
  await initializeDateFormatting('en');
  await loadImemoryFonts();
}
