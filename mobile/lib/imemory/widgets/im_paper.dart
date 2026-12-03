import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';

/// 纸张卡片：表面色 + 极细描边 + 暖阴影 + 顶部一道高光。
class ImPaper extends StatelessWidget {
  const ImPaper({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(ImSpace.lg),
    this.radius = ImRadius.lg,
    this.color,
    this.border = true,
    this.shadow = true,
    this.clip = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final bool border;
  final bool shadow;
  final bool clip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? colors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: border ? Border.all(color: colors.line.withValues(alpha: 0.75), width: 0.8) : null,
        boxShadow: shadow ? ImShadow.warm(colors.shadow) : null,
      ),
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      child: child,
    );
    if (onTap == null) {
      return content;
    }
    return GestureDetector(onTap: onTap, behavior: HitTestBehavior.opaque, child: content);
  }
}

/// 页面背景：暖纸底 + 两团很淡的光晕 + 一层纸纹。
///
/// 光晕的位置和颜色按「光从左上角来」固定，不随页面变；新页面加入时背景仍然连续，
/// 用户不会觉得换了一个 App。纸纹是程序画出来的，不占安装包体积。
class ImWash extends StatelessWidget {
  const ImWash({super.key, this.child, this.accent = ImWashAccent.sage, this.texture = true});

  final Widget? child;
  final ImWashAccent accent;
  final bool texture;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final accentColor = switch (accent) {
      ImWashAccent.sage => colors.sageWash,
      ImWashAccent.terracotta => colors.terracottaWash,
      ImWashAccent.gold => colors.goldWash,
    };
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: colors.canvas),
        Positioned(
          top: -140,
          left: -100,
          child: _Glow(
            color: accentColor.withValues(alpha: colors.brightness == Brightness.dark ? 0.30 : 0.85),
            size: 420,
          ),
        ),
        Positioned(
          bottom: -180,
          right: -140,
          child: _Glow(
            color: colors.goldWash.withValues(alpha: colors.brightness == Brightness.dark ? 0.18 : 0.55),
            size: 460,
          ),
        ),
        if (texture)
          const Positioned.fill(
            child: IgnorePointer(child: CustomPaint(painter: _PaperGrainPainter())),
          ),
        if (child != null) Positioned.fill(child: child!),
      ],
    );
  }
}

enum ImWashAccent { sage, terracotta, gold }

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}

class _PaperGrainPainter extends CustomPainter {
  const _PaperGrainPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(20261204);
    final paint = Paint()..color = const Color(0x14503F28);
    final count = (size.width * size.height / 2600).clamp(120, 900).toInt();
    for (var i = 0; i < count; i++) {
      final dx = random.nextDouble() * size.width;
      final dy = random.nextDouble() * size.height;
      final radius = random.nextDouble() * 0.8 + 0.25;
      canvas.drawCircle(Offset(dx, dy), radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PaperGrainPainter oldDelegate) => false;
}
