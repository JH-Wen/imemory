import 'dart:math' as math;

import 'package:flutter/material.dart';

/// iMemory 的手绘图标族。
///
/// 全部图标共用一个 24×24 的画布、1.7 的描边、圆头圆角，线条允许一点点不对称——
/// 目标是「铅笔在纸上画出来的记号」，而不是 Material 的几何图标。图标以
/// [CustomPainter] 绘制：可随手着色、可做描边动画、不必为每个尺寸准备资源。
enum ImGlyph {
  sun,
  albums,
  faces,
  lens,
  bookmark,
  leaf,
  chevronRight,
  chevronLeft,
  chevronDown,
  close,
  plus,
  minus,
  share,
  info,
  heart,
  heartFilled,
  trash,
  download,
  play,
  pause,
  sparkle,
  check,
  calendar,
  pin,
  more,
  cloud,
  lock,
  edit,
  grid,
  photo,
  video,
  clock,
  folder,
  users,
  aperture,
  scan,
  globe,
  bell,
  moon,
  contrast,
  arrowUpRight,
  refresh,
  link,
  copy,
  phone,
}

class ImIcon extends StatelessWidget {
  const ImIcon(this.glyph, {super.key, this.size = 22, this.color, this.strokeWidth = 1.7, this.semanticLabel});

  final ImGlyph glyph;
  final double size;
  final Color? color;
  final double strokeWidth;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;
    return Semantics(
      label: semanticLabel,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _ImIconPainter(glyph: glyph, color: resolved, strokeWidth: strokeWidth),
        ),
      ),
    );
  }
}

class _ImIconPainter extends CustomPainter {
  const _ImIconPainter({required this.glyph, required this.color, required this.strokeWidth});

  final ImGlyph glyph;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    _draw(canvas, stroke, fill);
    canvas.restore();
  }

  void _draw(Canvas canvas, Paint stroke, Paint fill) {
    switch (glyph) {
      case ImGlyph.sun:
        canvas.drawCircle(const Offset(12, 12), 4.1, stroke);
        for (var i = 0; i < 8; i++) {
          final angle = i * math.pi / 4;
          final inner = Offset(12 + math.cos(angle) * 6.5, 12 + math.sin(angle) * 6.5);
          final outer = Offset(12 + math.cos(angle) * 9.1, 12 + math.sin(angle) * 9.1);
          canvas.drawLine(inner, outer, stroke);
        }
      case ImGlyph.albums:
        canvas.drawPath(
          Path()
            ..moveTo(8.2, 4.2)
            ..lineTo(16.4, 4.2)
            ..quadraticBezierTo(18.4, 4.2, 18.4, 6.2)
            ..lineTo(18.4, 14.4),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(5.4, 7.3)
            ..lineTo(14.2, 7.3)
            ..quadraticBezierTo(16.2, 7.3, 16.2, 9.3)
            ..lineTo(16.2, 18.6),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(3, 10.2, 11.6, 9.6), const Radius.circular(2.4)),
          stroke,
        );
        canvas.drawLine(const Offset(5.8, 16.8), const Offset(11.8, 16.8), stroke);
      case ImGlyph.faces:
      case ImGlyph.users:
        canvas.drawCircle(const Offset(10, 8.8), 3.5, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(4.2, 20)
            ..cubicTo(4.2, 15.8, 6.8, 13.4, 10.2, 13.4)
            ..cubicTo(13.6, 13.4, 16.2, 15.8, 16.2, 20),
          stroke,
        );
        canvas.drawCircle(const Offset(17.4, 10.2), 2.5, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(16.6, 14.2)
            ..cubicTo(18, 13.7, 19.2, 14.6, 19.7, 15.8)
            ..quadraticBezierTo(20.3, 17.4, 20.3, 19.2),
          stroke,
        );
      case ImGlyph.lens:
        canvas.drawCircle(const Offset(10.4, 10.4), 6.1, stroke);
        canvas.drawLine(const Offset(15.1, 15.1), const Offset(20.2, 20.2), stroke);
        canvas.drawLine(const Offset(7.6, 9.2), const Offset(12.4, 9.2), stroke);
      case ImGlyph.bookmark:
        canvas.drawPath(
          Path()
            ..moveTo(6.2, 4.4)
            ..lineTo(17.8, 4.4)
            ..lineTo(17.8, 20.2)
            ..lineTo(12, 16.1)
            ..lineTo(6.2, 20.2)
            ..close(),
          stroke,
        );
      case ImGlyph.leaf:
        canvas.drawPath(
          Path()
            ..moveTo(4.8, 19.4)
            ..cubicTo(4.8, 10.2, 11.2, 4.8, 20.2, 4.8)
            ..cubicTo(20.2, 13.8, 14.8, 20.2, 5.6, 19.4)
            ..close(),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(5.4, 19)
            ..cubicTo(9.2, 13.6, 12.8, 10.2, 17.2, 7.8),
          stroke,
        );
      case ImGlyph.chevronRight:
        canvas.drawPath(
          Path()
            ..moveTo(9.2, 5)
            ..lineTo(16, 12)
            ..lineTo(9.2, 19),
          stroke,
        );
      case ImGlyph.chevronLeft:
        canvas.drawPath(
          Path()
            ..moveTo(14.8, 5)
            ..lineTo(8, 12)
            ..lineTo(14.8, 19),
          stroke,
        );
      case ImGlyph.chevronDown:
        canvas.drawPath(
          Path()
            ..moveTo(5.4, 9.2)
            ..lineTo(12, 15.8)
            ..lineTo(18.6, 9.2),
          stroke,
        );
      case ImGlyph.close:
        canvas.drawLine(const Offset(6.2, 6.2), const Offset(17.8, 17.8), stroke);
        canvas.drawLine(const Offset(17.8, 6.2), const Offset(6.2, 17.8), stroke);
      case ImGlyph.plus:
        canvas.drawLine(const Offset(12, 5), const Offset(12, 19), stroke);
        canvas.drawLine(const Offset(5, 12), const Offset(19, 12), stroke);
      case ImGlyph.minus:
        canvas.drawLine(const Offset(5, 12), const Offset(19, 12), stroke);
      case ImGlyph.share:
        canvas.drawCircle(const Offset(6.2, 12), 2.3, stroke);
        canvas.drawCircle(const Offset(17.4, 6.4), 2.3, stroke);
        canvas.drawCircle(const Offset(17.4, 17.6), 2.3, stroke);
        canvas.drawLine(const Offset(8.3, 10.9), const Offset(15.3, 7.5), stroke);
        canvas.drawLine(const Offset(8.3, 13.1), const Offset(15.3, 16.5), stroke);
      case ImGlyph.info:
        canvas.drawCircle(const Offset(12, 12), 8.2, stroke);
        canvas.drawLine(const Offset(12, 11), const Offset(12, 16.6), stroke);
        canvas.drawCircle(const Offset(12, 7.7), 0.95, fill);
      case ImGlyph.heart:
        canvas.drawPath(_heartPath(), stroke);
      case ImGlyph.heartFilled:
        canvas.drawPath(_heartPath(), fill);
      case ImGlyph.trash:
        canvas.drawLine(const Offset(4.6, 7.2), const Offset(19.4, 7.2), stroke);
        canvas.drawPath(
          Path()
            ..moveTo(9.2, 7)
            ..lineTo(9.2, 4.9)
            ..lineTo(14.8, 4.9)
            ..lineTo(14.8, 7),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(6.6, 7.4)
            ..lineTo(7.6, 19.2)
            ..lineTo(16.4, 19.2)
            ..lineTo(17.4, 7.4),
          stroke,
        );
        canvas.drawLine(const Offset(10.4, 10.6), const Offset(10.7, 16), stroke);
        canvas.drawLine(const Offset(13.6, 10.6), const Offset(13.3, 16), stroke);
      case ImGlyph.download:
        canvas.drawLine(const Offset(12, 4.2), const Offset(12, 14.8), stroke);
        canvas.drawPath(
          Path()
            ..moveTo(7.6, 10.6)
            ..lineTo(12, 15)
            ..lineTo(16.4, 10.6),
          stroke,
        );
        canvas.drawLine(const Offset(5, 18.6), const Offset(19, 18.6), stroke);
      case ImGlyph.play:
        canvas.drawPath(
          Path()
            ..moveTo(9, 5.8)
            ..lineTo(19.2, 12)
            ..lineTo(9, 18.2)
            ..close(),
          fill,
        );
      case ImGlyph.pause:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(8.2, 5.8, 2.6, 12.4), const Radius.circular(1.3)),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(13.2, 5.8, 2.6, 12.4), const Radius.circular(1.3)),
          fill,
        );
      case ImGlyph.sparkle:
        canvas.drawPath(
          Path()
            ..moveTo(11.4, 3.2)
            ..cubicTo(12.3, 8.6, 13.6, 9.9, 19, 10.8)
            ..cubicTo(13.6, 11.7, 12.3, 13, 11.4, 18.4)
            ..cubicTo(10.5, 13, 9.2, 11.7, 3.8, 10.8)
            ..cubicTo(9.2, 9.9, 10.5, 8.6, 11.4, 3.2)
            ..close(),
          fill,
        );
        canvas.drawCircle(const Offset(18.3, 17.6), 1.3, fill);
      case ImGlyph.check:
        canvas.drawPath(
          Path()
            ..moveTo(4.8, 12.6)
            ..lineTo(9.8, 17.4)
            ..lineTo(19.4, 6.8),
          stroke,
        );
      case ImGlyph.calendar:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(4, 6, 16, 14), const Radius.circular(2.6)),
          stroke,
        );
        canvas.drawLine(const Offset(4, 10), const Offset(20, 10), stroke);
        canvas.drawLine(const Offset(8.4, 3.6), const Offset(8.4, 7.6), stroke);
        canvas.drawLine(const Offset(15.6, 3.6), const Offset(15.6, 7.6), stroke);
        canvas.drawCircle(const Offset(8.6, 13.8), 0.95, fill);
        canvas.drawCircle(const Offset(12, 13.8), 0.95, fill);
        canvas.drawCircle(const Offset(15.4, 13.8), 0.95, fill);
        canvas.drawCircle(const Offset(8.6, 17), 0.95, fill);
        canvas.drawCircle(const Offset(12, 17), 0.95, fill);
      case ImGlyph.pin:
        canvas.drawPath(
          Path()
            ..moveTo(12, 21)
            ..cubicTo(12, 21, 5.2, 14.8, 5.2, 9.8)
            ..cubicTo(5.2, 6.1, 8.2, 3.2, 12, 3.2)
            ..cubicTo(15.8, 3.2, 18.8, 6.1, 18.8, 9.8)
            ..cubicTo(18.8, 14.8, 12, 21, 12, 21)
            ..close(),
          stroke,
        );
        canvas.drawCircle(const Offset(12, 9.7), 2.4, stroke);
      case ImGlyph.more:
        canvas.drawCircle(const Offset(5.8, 12), 1.45, fill);
        canvas.drawCircle(const Offset(12, 12), 1.45, fill);
        canvas.drawCircle(const Offset(18.2, 12), 1.45, fill);
      case ImGlyph.cloud:
        canvas.drawPath(
          Path()
            ..moveTo(7.2, 18.2)
            ..lineTo(16.8, 18.2)
            ..cubicTo(19.2, 18.2, 20.6, 16.6, 20.6, 14.6)
            ..cubicTo(20.6, 12.6, 19.2, 11, 17.2, 10.9)
            ..cubicTo(16.6, 7.9, 14.2, 5.8, 11.1, 5.8)
            ..cubicTo(7.7, 5.8, 5, 8.4, 5, 11.6)
            ..cubicTo(3.6, 12.2, 3, 13.2, 3, 14.6)
            ..cubicTo(3, 16.7, 4.7, 18.2, 7.2, 18.2)
            ..close(),
          stroke,
        );
      case ImGlyph.lock:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(5.2, 10.4, 13.6, 9.6), const Radius.circular(2.6)),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(8.4, 10.2)
            ..lineTo(8.4, 8)
            ..cubicTo(8.4, 5.9, 10, 4.2, 12, 4.2)
            ..cubicTo(14, 4.2, 15.6, 5.9, 15.6, 8)
            ..lineTo(15.6, 10.2),
          stroke,
        );
        canvas.drawCircle(const Offset(12, 15), 1.1, fill);
      case ImGlyph.edit:
        canvas.drawPath(
          Path()
            ..moveTo(4.6, 19.4)
            ..lineTo(5.6, 15)
            ..lineTo(15.2, 5.4)
            ..quadraticBezierTo(16.6, 4, 18, 5.4)
            ..quadraticBezierTo(19.4, 6.8, 18, 8.2)
            ..lineTo(8.4, 17.8)
            ..close(),
          stroke,
        );
        canvas.drawLine(const Offset(13.6, 7), const Offset(17, 10.4), stroke);
      case ImGlyph.grid:
        for (final rect in const [
          Rect.fromLTWH(3.6, 3.6, 7.2, 7.2),
          Rect.fromLTWH(13.2, 3.6, 7.2, 7.2),
          Rect.fromLTWH(3.6, 13.2, 7.2, 7.2),
          Rect.fromLTWH(13.2, 13.2, 7.2, 7.2),
        ]) {
          canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(1.8)), stroke);
        }
      case ImGlyph.photo:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(3.4, 5, 17.2, 14), const Radius.circular(2.6)),
          stroke,
        );
        canvas.drawCircle(const Offset(8.5, 10), 1.55, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(4.4, 17.4)
            ..lineTo(9.2, 12.6)
            ..lineTo(12.6, 16)
            ..lineTo(15.2, 13.4)
            ..lineTo(19.8, 18),
          stroke,
        );
      case ImGlyph.video:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(3.4, 6, 13, 12), const Radius.circular(2.6)),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(16.4, 10)
            ..lineTo(20.6, 7.4)
            ..lineTo(20.6, 16.6)
            ..lineTo(16.4, 14)
            ..close(),
          stroke,
        );
      case ImGlyph.clock:
        canvas.drawCircle(const Offset(12, 12), 8.2, stroke);
        canvas.drawLine(const Offset(12, 7), const Offset(12, 12.4), stroke);
        canvas.drawLine(const Offset(12, 12.4), const Offset(15.6, 14.6), stroke);
      case ImGlyph.folder:
        canvas.drawPath(
          Path()
            ..moveTo(3.4, 9.4)
            ..lineTo(3.4, 7.4)
            ..quadraticBezierTo(3.4, 5.4, 5.4, 5.4)
            ..lineTo(9.2, 5.4)
            ..lineTo(11.4, 8)
            ..lineTo(18.6, 8)
            ..quadraticBezierTo(20.6, 8, 20.6, 10)
            ..lineTo(20.6, 17)
            ..quadraticBezierTo(20.6, 19, 18.6, 19)
            ..lineTo(5.4, 19)
            ..quadraticBezierTo(3.4, 19, 3.4, 17)
            ..close(),
          stroke,
        );
      case ImGlyph.aperture:
        canvas.drawCircle(const Offset(12, 12), 8.4, stroke);
        for (var i = 0; i < 6; i++) {
          final a = i * math.pi / 3;
          final p1 = Offset(12 + math.cos(a) * 8.4, 12 + math.sin(a) * 8.4);
          final p2 = Offset(12 + math.cos(a + 2.1) * 3.6, 12 + math.sin(a + 2.1) * 3.6);
          canvas.drawLine(p1, p2, stroke);
        }
        canvas.drawCircle(const Offset(12, 12), 2.2, stroke);
      case ImGlyph.scan:
        for (final path in [
          Path()
            ..moveTo(4, 9)
            ..lineTo(4, 5.6)
            ..quadraticBezierTo(4, 4, 5.6, 4)
            ..lineTo(9, 4),
          Path()
            ..moveTo(15, 4)
            ..lineTo(18.4, 4)
            ..quadraticBezierTo(20, 4, 20, 5.6)
            ..lineTo(20, 9),
          Path()
            ..moveTo(20, 15)
            ..lineTo(20, 18.4)
            ..quadraticBezierTo(20, 20, 18.4, 20)
            ..lineTo(15, 20),
          Path()
            ..moveTo(9, 20)
            ..lineTo(5.6, 20)
            ..quadraticBezierTo(4, 20, 4, 18.4)
            ..lineTo(4, 15),
        ]) {
          canvas.drawPath(path, stroke);
        }
      case ImGlyph.globe:
        canvas.drawCircle(const Offset(12, 12), 8.4, stroke);
        canvas.drawOval(const Rect.fromLTRB(7.2, 3.6, 16.8, 20.4), stroke);
        canvas.drawLine(const Offset(3.8, 12), const Offset(20.2, 12), stroke);
        canvas.drawArc(const Rect.fromLTRB(5.4, 5.6, 18.6, 18.4), -0.9, 1.8, false, stroke);
      case ImGlyph.bell:
        canvas.drawPath(
          Path()
            ..moveTo(5.4, 17.2)
            ..lineTo(18.6, 17.2)
            ..cubicTo(17.4, 15.8, 17.2, 14.4, 17.2, 11.4)
            ..cubicTo(17.2, 8.2, 15, 5.8, 12, 5.8)
            ..cubicTo(9, 5.8, 6.8, 8.2, 6.8, 11.4)
            ..cubicTo(6.8, 14.4, 6.6, 15.8, 5.4, 17.2)
            ..close(),
          stroke,
        );
        canvas.drawLine(const Offset(10, 19.6), const Offset(14, 19.6), stroke);
        canvas.drawLine(const Offset(12, 3.4), const Offset(12, 4.4), stroke);
      case ImGlyph.moon:
        canvas.drawPath(
          Path()
            ..moveTo(20.2, 14.6)
            ..cubicTo(19.1, 15.2, 17.8, 15.6, 16.4, 15.6)
            ..cubicTo(12.1, 15.6, 8.6, 12.1, 8.6, 7.8)
            ..cubicTo(8.6, 6.5, 8.9, 5.3, 9.5, 4.2)
            ..cubicTo(5.6, 5.4, 3.2, 8.9, 3.2, 12.6)
            ..cubicTo(3.2, 17.5, 7.1, 21.4, 12, 21.4)
            ..cubicTo(15.4, 21.4, 18.2, 19.6, 20.2, 14.6)
            ..close(),
          stroke,
        );
      case ImGlyph.contrast:
        canvas.drawCircle(const Offset(12, 12), 8.4, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(12, 3.6)
            ..lineTo(12, 20.4)
            ..arcTo(Rect.fromCircle(center: const Offset(12, 12), radius: 8.4), 1.5708, -3.1416, false)
            ..close(),
          fill,
        );
      case ImGlyph.arrowUpRight:
        canvas.drawLine(const Offset(6.6, 17.4), const Offset(17.4, 6.6), stroke);
        canvas.drawPath(
          Path()
            ..moveTo(9.2, 6.6)
            ..lineTo(17.4, 6.6)
            ..lineTo(17.4, 14.8),
          stroke,
        );
      case ImGlyph.refresh:
        canvas.drawArc(const Rect.fromLTWH(4, 4, 16, 16), -math.pi * 0.35, math.pi * 1.55, false, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(18.6, 4.4)
            ..lineTo(19, 9.4)
            ..lineTo(14.2, 8.2),
          stroke,
        );
      case ImGlyph.link:
        canvas.save();
        canvas.translate(12, 12);
        canvas.rotate(-math.pi / 4);
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(-9.5, -3.4, 10.5, 6.8), const Radius.circular(3.4)),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(-1, -3.4, 10.5, 6.8), const Radius.circular(3.4)),
          stroke,
        );
        canvas.restore();
      case ImGlyph.copy:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(8.5, 8.5, 11, 11), const Radius.circular(2.6)),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(15.5, 5.8)
            ..lineTo(15.5, 5.6)
            ..arcToPoint(const Offset(13.4, 4.5), radius: const Radius.circular(2.2), clockwise: false)
            ..lineTo(6.6, 4.5)
            ..arcToPoint(const Offset(4.5, 6.6), radius: const Radius.circular(2.2), clockwise: false)
            ..lineTo(4.5, 13.4)
            ..arcToPoint(const Offset(5.8, 15.5), radius: const Radius.circular(2.2), clockwise: false),
          stroke,
        );
      case ImGlyph.phone:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(6.5, 3, 11, 18), const Radius.circular(2.8)),
          stroke,
        );
        canvas.drawLine(const Offset(10.6, 17.8), const Offset(13.4, 17.8), stroke);
    }
  }

  Path _heartPath() {
    return Path()
      ..moveTo(12, 20)
      ..cubicTo(6.4, 16.1, 3.4, 12.8, 3.4, 9.4)
      ..cubicTo(3.4, 6.8, 5.4, 4.8, 7.9, 4.8)
      ..cubicTo(9.6, 4.8, 11.1, 5.8, 12, 7.3)
      ..cubicTo(12.9, 5.8, 14.4, 4.8, 16.1, 4.8)
      ..cubicTo(18.6, 4.8, 20.6, 6.8, 20.6, 9.4)
      ..cubicTo(20.6, 12.8, 17.6, 16.1, 12, 20)
      ..close();
  }

  @override
  bool shouldRepaint(covariant _ImIconPainter oldDelegate) {
    return oldDelegate.glyph != glyph || oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
  }
}
