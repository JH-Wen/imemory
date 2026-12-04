import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_spacing.dart';

/// 给滚动区域的两端做羽化。
///
/// 一串照片 / 列表滚到页头或底栏下方时，如果直接裁掉，会在连续的纸色背景上留下一条
/// 很硬的截断线。这里用 [ShaderMask] 把「还有内容被挡住的那一侧」渐隐到透明，
/// 露出页面本身的底色和纸纹，看起来像纸被轻轻卷进页边。
///
/// 只在真的有内容被遮住时才羽化：滚到顶时顶部不淡，滚到底时底部不淡，
/// 否则第一条内容会莫名其妙地缺一角。
class ImScrollFade extends StatefulWidget {
  const ImScrollFade({
    super.key,
    required this.child,
    this.axis = Axis.vertical,
    this.leading = ImSpace.fade,
    this.trailing = ImSpace.fade,
  });

  final Widget child;
  final Axis axis;

  /// 起始端（垂直为顶部、水平为左侧）羽化高度。
  final double leading;

  /// 结束端（垂直为底部、水平为右侧）羽化高度。
  final double trailing;

  @override
  State<ImScrollFade> createState() => _ImScrollFadeState();
}

class _ImScrollFadeState extends State<ImScrollFade> {
  var _fadeLeading = false;
  var _fadeTrailing = false;

  bool _sync(ScrollMetrics metrics) {
    final leading = metrics.pixels > 0.5;
    final trailing = metrics.extentAfter > 0.5;
    if (leading == _fadeLeading && trailing == _fadeTrailing) {
      return false;
    }
    setState(() {
      _fadeLeading = leading;
      _fadeTrailing = trailing;
    });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        // 只看自己这一层、同一方向的滚动；嵌套列表的指标不能替外层决定遮罩。
        if (notification.depth == 0 && notification.metrics.axis == widget.axis) {
          _sync(notification.metrics);
        }
        return false;
      },
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 && notification.metrics.axis == widget.axis) {
            _sync(notification.metrics);
          }
          return false;
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final extent = widget.axis == Axis.vertical ? constraints.maxHeight : constraints.maxWidth;
            final leading = widget.leading.clamp(0.0, extent / 2);
            final trailing = widget.trailing.clamp(0.0, extent / 2);
            if (extent <= 0) {
              // 高度被键盘 / 分屏短暂挤到零时也不更换父节点类型，恢复后 Scrollable 不会被重建。
              return ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => const LinearGradient(colors: [Colors.white, Colors.white]).createShader(rect),
                child: widget.child,
              );
            }

            final a = leading / extent;
            final b = 1 - trailing / extent;
            const white = Colors.white;
            final clear = Colors.white.withValues(alpha: 0);
            final stops = <double>[];
            final colors = <Color>[];
            if (_fadeLeading && a > 0) {
              stops
                ..add(0)
                ..add(a);
              colors
                ..add(clear)
                ..add(white);
            } else {
              stops.add(0);
              colors.add(white);
            }
            if (_fadeTrailing && b < 1 && b > stops.last) {
              stops
                ..add(b)
                ..add(1);
              colors
                ..add(white)
                ..add(clear);
            } else if (stops.last < 1) {
              stops.add(1);
              colors.add(white);
            }
            // 始终返回 ShaderMask：在「内容不足一屏」和「可滚动」之间切换时
            // 不能更换父节点类型，否则下面的 Scrollable 会被重建，拖动与输入焦点都会断。
            if (colors.length < 2) {
              colors
                ..clear()
                ..addAll([white, white]);
              stops
                ..clear()
                ..addAll([0, 1]);
            }

            return ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => LinearGradient(
                begin: widget.axis == Axis.vertical ? Alignment.topCenter : Alignment.centerLeft,
                end: widget.axis == Axis.vertical ? Alignment.bottomCenter : Alignment.centerRight,
                colors: colors,
                stops: stops,
              ).createShader(rect),
              child: widget.child,
            );
          },
        ),
      ),
    );
  }
}
