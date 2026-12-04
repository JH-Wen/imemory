import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

/// 生成 iMemory 的启动图标与启动页位图。
///
/// 运行：`flutter test test/imemory/showcase/icon.dart`
/// 结果直接写进 android res 与 iOS AppIcon；图标全部由代码绘制，和 App 内的
/// 光圈图形保持同一条视觉线索（鼠尾草绿环 + 陶土色圆点）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final res = Directory('android/app/src/main/res');

  test('launcher icons', () async {
    const sizes = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
    for (final entry in sizes.entries) {
      final bytes = await _png(entry.value, icon: true);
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
        file.writeAsBytesSync(await _png(size, icon: true));
      }
    }
  });

  test('splash', () async {
    const sizes = {'mdpi': 128, 'hdpi': 192, 'xhdpi': 256, 'xxhdpi': 384, 'xxxhdpi': 512};
    for (final entry in sizes.entries) {
      final bytes = await _png(entry.value, icon: false);
      File('${res.path}/drawable-${entry.key}/splash.png').writeAsBytesSync(bytes);
      // Android 12 起系统启动画面读的是 android12splash，而不是 launch_background。
      File('${res.path}/drawable-${entry.key}/android12splash.png').writeAsBytesSync(bytes);
      File('${res.path}/drawable-night-${entry.key}/android12splash.png').writeAsBytesSync(bytes);
    }
    for (final density in ['', '-night', '-v21', '-night-v21']) {
      File('${res.path}/drawable$density/background.png').writeAsBytesSync(await _solid(4, const ui.Color(0xFFF4EFE6)));
    }
  });
}

Future<List<int>> _solid(int size, ui.Color color) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()), ui.Paint()..color = color);
  final image = await recorder.endRecording().toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

Future<List<int>> _png(int size, {required bool icon}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final s = size.toDouble();
  const cream = ui.Color(0xFFF4EFE6);
  const sage = ui.Color(0xFF3E5C4B);
  const terracotta = ui.Color(0xFFB4643C);

  canvas.drawRect(ui.Rect.fromLTWH(0, 0, s, s), ui.Paint()..color = cream);

  final center = ui.Offset(s / 2, s / 2);
  final radius = s * (icon ? 0.27 : 0.30);
  final stroke = s * (icon ? 0.055 : 0.038);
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
  canvas.drawCircle(center, s * (icon ? 0.052 : 0.036), ui.Paint()..color = terracotta);

  final image = await recorder.endRecording().toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}
