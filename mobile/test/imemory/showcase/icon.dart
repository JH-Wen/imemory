import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

/// 生成 iMemory 的启动图标与启动页位图。
///
/// 运行：`flutter test test/imemory/showcase/icon.dart`
///
/// 三种画布分开处理，避免「同一个方形图被系统裁成各种形状」：
/// - **自适应图标前景**（`drawable/ic_launcher_foreground.xml`，矢量，手写）：
///   108dp 画布，光圈外径 54dp，落在 66dp 的安全圆内，任何图标形状都不会裁到。
/// - **旧版启动图标**（`mipmap-*/ic_launcher.png`）：自己画圆角方块，老系统不裁也能看。
/// - **启动页**（`splash.png` / `android12splash.png`）：透明底，只留光圈；
///   背景色由 `launch_background.xml` / `windowSplashScreenBackground` 提供，
///   不再出现一块硬边米色方块。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final res = Directory('android/app/src/main/res');

  test('launcher icons', () async {
    const sizes = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
    for (final entry in sizes.entries) {
      final bytes = await _png(entry.value, kind: _IconKind.legacy);
      File('${res.path}/mipmap-${entry.key}/ic_launcher.png').writeAsBytesSync(bytes);
    }

    final ios = Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset');
    if (ios.existsSync()) {
      for (final file in ios.listSync().whereType<File>()) {
        final match = RegExp(r'^(\d+)\.png$').firstMatch(file.uri.pathSegments.last);
        if (match == null) {
          continue;
        }
        final size = int.parse(match.group(1)!);
        file.writeAsBytesSync(await _png(size, kind: _IconKind.ios));
      }
    }
  });

  test('splash', () async {
    const sizes = {'mdpi': 128, 'hdpi': 192, 'xhdpi': 256, 'xxhdpi': 384, 'xxxhdpi': 512};
    for (final entry in sizes.entries) {
      final bytes = await _png(entry.value, kind: _IconKind.splash);
      File('${res.path}/drawable-${entry.key}/splash.png').writeAsBytesSync(bytes);
      // Android 12 起系统启动画面读的是 android12splash，而不是 launch_background。
      // 透明底，系统会把它裁成圆形；光圈直径约画布的 60%，留足安全边。
      File('${res.path}/drawable-${entry.key}/android12splash.png').writeAsBytesSync(bytes);
      File('${res.path}/drawable-night-${entry.key}/android12splash.png').writeAsBytesSync(bytes);
    }
    for (final density in ['', '-night', '-v21', '-night-v21']) {
      File('${res.path}/drawable$density/background.png').writeAsBytesSync(await _solid(4, const ui.Color(0xFFF4EFE6)));
    }
  });

  test('ios launch screen', () async {
    final launch = Directory('ios/Runner/Assets.xcassets/LaunchImage.imageset');
    if (launch.existsSync()) {
      // LaunchImage 同时被 Widget Extension 使用，固有尺寸必须保持上游的 80pt；
      // 改大后小组件的加载 / 错误文案会被挤出可视区。
      const widgetImages = {'LaunchImage.png': 80, 'LaunchImage@2x.png': 160, 'LaunchImage@3x.png': 240};
      for (final entry in widgetImages.entries) {
        File('${launch.path}/${entry.key}').writeAsBytesSync(await _png(entry.value, kind: _IconKind.splash));
      }
    }
    final mark = Directory('ios/Runner/Assets.xcassets/LaunchMark.imageset');
    if (mark.existsSync()) {
      // 启动页单独用一张大图，不再和小组件共享 80pt 的资源。
      const splashImages = {'LaunchMark.png': 320, 'LaunchMark@2x.png': 640, 'LaunchMark@3x.png': 960};
      for (final entry in splashImages.entries) {
        File('${mark.path}/${entry.key}').writeAsBytesSync(await _png(entry.value, kind: _IconKind.splash));
      }
    }
    final background = Directory('ios/Runner/Assets.xcassets/LaunchBackground.imageset');
    if (background.existsSync()) {
      File('${background.path}/background.png').writeAsBytesSync(await _solid(1, const ui.Color(0xFFF4EFE6)));
      File('${background.path}/darkbackground.png').writeAsBytesSync(await _solid(1, const ui.Color(0xFF14120F)));
    }
  });
}

enum _IconKind { legacy, ios, splash }

Future<List<int>> _solid(int size, ui.Color color) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()), ui.Paint()..color = color);
  final image = await recorder.endRecording().toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

Future<List<int>> _png(int size, {required _IconKind kind}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final s = size.toDouble();
  const cream = ui.Color(0xFFF4EFE6);
  const sage = ui.Color(0xFF3E5C4B);
  const terracotta = ui.Color(0xFFB4643C);

  switch (kind) {
    case _IconKind.legacy:
      // 旧系统不套用自适应图标遮罩：自己画一枚圆角方块。
      final rect = ui.RRect.fromRectAndRadius(ui.Rect.fromLTWH(0, 0, s, s), ui.Radius.circular(s * 0.22));
      canvas.drawRRect(rect, ui.Paint()..color = cream);
    case _IconKind.ios:
      // iOS 会自己裁圆角，源图必须是满幅方形，四角不要透明。
      canvas.drawRect(ui.Rect.fromLTWH(0, 0, s, s), ui.Paint()..color = cream);
    case _IconKind.splash:
      // 透明底；背景由启动主题提供。
      break;
  }

  final center = ui.Offset(s / 2, s / 2);
  final radius =
      s *
      switch (kind) {
        // 自适应图标的旧版兜底：留出约 22% 的边距，裁圆 / 裁方都不会切到环。
        _IconKind.legacy => 0.25,
        _IconKind.ios => 0.24,
        _IconKind.splash => 0.30,
      };
  final stroke = s * (kind == _IconKind.splash ? 0.045 : 0.055);
  canvas.drawCircle(
    center,
    radius,
    ui.Paint()
      ..color = sage
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = stroke,
  );
  final blade = ui.Paint()
    ..color = sage
    ..style = ui.PaintingStyle.stroke
    ..strokeWidth = stroke * 0.72
    ..strokeCap = ui.StrokeCap.round;
  for (var i = 0; i < 6; i++) {
    final angle = i * math.pi / 3 - math.pi / 2;
    final inner = center + ui.Offset(math.cos(angle), math.sin(angle)) * radius * 0.22;
    final outer = center + ui.Offset(math.cos(angle), math.sin(angle)) * radius * 0.97;
    canvas.drawLine(inner, outer, blade);
  }
  canvas.drawCircle(center, s * (kind == _IconKind.splash ? 0.042 : 0.052), ui.Paint()..color = terracotta);

  final image = await recorder.endRecording().toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}
