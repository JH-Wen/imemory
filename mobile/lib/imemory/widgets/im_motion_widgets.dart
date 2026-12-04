import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';

/// 首帧的错峰进入：淡入 + 上移 10px + 轻微缩放。`index` 越大等得越久。
///
/// 只用于「一屏里能一起看到」的少量元素（标题、主卡、底栏），长列表不要每行都用——
/// 滚动时的重复动画会让人晕。
class ImReveal extends StatefulWidget {
  const ImReveal({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = 12,
    this.duration = ImMotion.base,
    this.enabled = true,
  });

  final Widget child;
  final int index;
  final double offset;
  final Duration duration;
  final bool enabled;

  @override
  State<ImReveal> createState() => _ImRevealState();
}

class _ImRevealState extends State<ImReveal> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    final curve = CurvedAnimation(parent: _controller, curve: ImMotion.enter);
    _fade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0, 0.85, curve: Curves.easeOut),
    );
    _slide = Tween<Offset>(begin: Offset(0, widget.offset / 100), end: Offset.zero).animate(curve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 不能在 initState 里读 MediaQuery（会触发 inherited dependency 断言）。
    if (!_started) {
      _started = true;
      unawaited(_start());
    }
  }

  var _started = false;

  Future<void> _start() async {
    if (!widget.enabled || ImMotion.reduced(context)) {
      _controller.value = 1;
      return;
    }
    // 长列表里 index 可能是几百：延迟只按前 8 个错峰，避免滚到深处时卡片空白几十秒。
    await Future<void>.delayed(ImMotion.stagger * math.min(widget.index, 8));
    if (mounted) {
      await _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || ImMotion.reduced(context)) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

/// 很慢的呼吸：首页的主视觉、悬浮按钮背后的光。只在「静止但仍然活着」的地方用。
class ImBreath extends StatefulWidget {
  const ImBreath({
    super.key,
    required this.child,
    this.scale = 1.025,
    this.opacity = 0.92,
    this.period = ImMotion.breath,
    this.enabled = true,
  });

  final Widget child;
  final double scale;
  final double opacity;
  final Duration period;
  final bool enabled;

  @override
  State<ImBreath> createState() => _ImBreathState();
}

class _ImBreathState extends State<ImBreath> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.period);
    if (widget.enabled) {
      _controller.repeat(reverse: true);
    } else {
      _controller.value = 0.5;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ImMotion.reduced(context)) {
      _controller.stop();
      _controller.value = 0.5;
    } else if (widget.enabled && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return widget.child;
    }
    final curved = CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine);
    return AnimatedBuilder(
      animation: curved,
      builder: (context, child) {
        final t = curved.value;
        return Opacity(
          opacity: 1 - (1 - widget.opacity) * t,
          child: Transform.scale(scale: 1 + (widget.scale - 1) * t, child: child),
        );
      },
      child: widget.child,
    );
  }
}

/// 暖色 shimmer：骨架屏不闪灰白，而是像光从纸上缓缓移过。
class ImShimmer extends StatefulWidget {
  const ImShimmer({super.key, required this.child, this.enabled = true, this.radius = 18});

  final Widget child;
  final bool enabled;
  final double radius;

  @override
  State<ImShimmer> createState() => _ImShimmerState();
}

class _ImShimmerState extends State<ImShimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));
    if (widget.enabled) {
      _controller.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ImMotion.reduced(context) && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0.25;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final base = colors.surfaceMuted;
    final highlight = colors.surface;
    if (!widget.enabled) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: ColoredBox(color: base, child: widget.child),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-1.4 + t * 2.8, -0.4),
                end: Alignment(-0.4 + t * 2.8, 0.4),
                colors: [base, highlight, base],
                stops: const [0.25, 0.5, 0.75],
              ),
            ),
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// 一根会「长出来」的线，用于分组标题。减少动态效果时直接是完整长度。
class ImRule extends StatelessWidget {
  const ImRule({super.key, this.width, this.color});

  final double? width;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Container(
      width: width,
      height: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [color ?? colors.line, (color ?? colors.line).withValues(alpha: 0)]),
      ),
    );
  }
}

/// 装饰用的手绘弧线，放在空状态/标题旁边，给版面一点「画过」的痕迹。
class ImScribble extends StatelessWidget {
  const ImScribble({super.key, this.width = 56, this.height = 14, this.color, this.flip = false});

  final double width;
  final double height;
  final Color? color;
  final bool flip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(painter: _ScribblePainter(color ?? context.im.gold, flip)),
    );
  }
}

class _ScribblePainter extends CustomPainter {
  const _ScribblePainter(this.color, this.flip);

  final Color color;
  final bool flip;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    final path = Path();
    if (flip) {
      path
        ..moveTo(size.width, size.height * 0.25)
        ..cubicTo(size.width * 0.62, size.height * 0.95, size.width * 0.25, size.height * 0.05, 0, size.height * 0.7);
    } else {
      path
        ..moveTo(0, size.height * 0.75)
        ..cubicTo(
          size.width * 0.25,
          size.height * 0.05,
          size.width * 0.62,
          size.height * 0.95,
          size.width,
          size.height * 0.3,
        );
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ScribblePainter oldDelegate) => oldDelegate.color != color || oldDelegate.flip != flip;
}

/// 小圆点脉冲：首页「近七日」、查看器页码。
class ImPulseDots extends StatelessWidget {
  const ImPulseDots({
    super.key,
    required this.values,
    this.size = 6,
    this.spacing = 6,
    this.activeColor,
    this.inactiveColor,
  });

  final List<bool> values;
  final double size;
  final double spacing;
  final Color? activeColor;
  final Color? inactiveColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < values.length; i++) ...[
          AnimatedContainer(
            duration: const Duration(milliseconds: 320),
            curve: ImMotion.enter,
            width: values[i] ? size * 2.1 : size,
            height: size,
            decoration: BoxDecoration(
              color: values[i]
                  ? (activeColor ?? colors.gold)
                  : (inactiveColor ?? colors.inkFaint).withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(size),
            ),
          ),
          if (i != values.length - 1) SizedBox(width: spacing),
        ],
      ],
    );
  }
}

/// 四个角的小刻度，给「照片正在被装载」一个比转圈更安静的记号。
class ImSpinner extends StatefulWidget {
  const ImSpinner({super.key, this.size = 18, this.color});

  final double size;
  final Color? color;

  @override
  State<ImSpinner> createState() => _ImSpinnerState();
}

class _ImSpinnerState extends State<ImSpinner> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  var _reduced = false;
  var _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
    // MediaQuery 不能在 initState 里读（会登记 inherited dependency），放到 didChangeDependencies。
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = ImMotion.reduced(context);
    if (_initialized && reduced == _reduced) {
      return;
    }
    _initialized = true;
    _reduced = reduced;
    if (reduced) {
      _controller.stop();
      _controller.value = 0.75;
    } else {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _SpinnerPainter(
              progress: ImMotion.reduced(context) ? 0.75 : _controller.value,
              color: widget.color ?? context.im.sage,
            ),
          );
        },
      ),
    );
  }
}

class _SpinnerPainter extends CustomPainter {
  const _SpinnerPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 1.4;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final start = progress * math.pi * 2 - math.pi / 2;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), start, math.pi * 1.25, false, paint);
  }

  @override
  bool shouldRepaint(covariant _SpinnerPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
