import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_motion.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';

/// 统一的按压反馈：按下缩到 [pressedScale]，松手弹回；可选轻触感。
///
/// 它不参与手势竞争——滚动列表里的轻点会被系统取消，缩一下随即弹回，不会卡在
/// 「按下」状态。系统开了「减少动态效果」时只保留触感，不缩放。
class ImPress extends StatefulWidget {
  const ImPress({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.97,
    this.enabled = true,
    this.haptic = true,
    this.behavior = HitTestBehavior.opaque,
    this.borderRadius,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;
  final bool enabled;
  final bool haptic;
  final HitTestBehavior behavior;
  final BorderRadius? borderRadius;

  @override
  State<ImPress> createState() => _ImPressState();
}

class _ImPressState extends State<ImPress> {
  bool _pressed = false;
  bool _focused = false;

  void _setPressed(bool value) {
    if (_pressed == value || !widget.enabled || (widget.onTap == null && widget.onLongPress == null)) {
      return;
    }
    setState(() => _pressed = value);
  }

  void _activate() {
    if (!widget.enabled) {
      return;
    }
    if (widget.haptic) {
      unawaited(HapticFeedback.selectionClick());
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = ImMotion.reduced(context);
    final interactive = widget.enabled && (widget.onTap != null || widget.onLongPress != null);
    final child = AnimatedScale(
      scale: _pressed && !reduce ? widget.pressedScale : 1,
      duration: _pressed ? ImMotion.instant : ImMotion.fast,
      curve: _pressed ? ImMotion.exit : ImMotion.spring,
      child: widget.child,
    );

    return Semantics(
      button: widget.onTap != null,
      enabled: interactive,
      child: FocusableActionDetector(
        enabled: interactive,
        // 外接键盘 / 屏幕阅读器可以用 Tab + Enter/Space 激活；鼠标点击仍然走手势。
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        child: Stack(
          children: [
            GestureDetector(
              behavior: widget.behavior,
              onTapDown: (_) => _setPressed(true),
              onTapUp: (_) => _setPressed(false),
              onTapCancel: () => _setPressed(false),
              onTap: interactive
                  ? () {
                      if (widget.haptic) {
                        unawaited(HapticFeedback.selectionClick());
                      }
                      widget.onTap?.call();
                    }
                  : null,
              onLongPress: interactive
                  ? () {
                      if (widget.haptic) {
                        unawaited(HapticFeedback.mediumImpact());
                      }
                      widget.onLongPress?.call();
                    }
                  : null,
              child: child,
            ),
            if (_focused)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: widget.borderRadius ?? BorderRadius.circular(ImRadius.sm),
                      border: Border.all(color: context.im.sage, width: 2),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 圆形图标按钮：纸面底 + 细描边；用于返回、更多、关闭。
class ImCircleButton extends StatelessWidget {
  const ImCircleButton({
    super.key,
    required this.icon,
    this.onTap,
    this.size = 42,
    this.background,
    this.foreground,
    this.semanticLabel,
    this.border = true,
  });

  final Widget icon;
  final VoidCallback? onTap;
  final double size;
  final Color? background;
  final Color? foreground;
  final String? semanticLabel;
  final bool border;

  @override
  Widget build(BuildContext context) {
    final colors = context.im;
    final hit = size < 44 ? 44.0 : size;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: ImPress(
        onTap: onTap,
        borderRadius: ImRadius.brPill,
        child: SizedBox.square(
          dimension: hit,
          child: Center(
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: background ?? colors.surface.withValues(alpha: 0.86),
                shape: BoxShape.circle,
                border: border ? Border.all(color: colors.line.withValues(alpha: 0.8), width: 0.8) : null,
                boxShadow: [
                  BoxShadow(color: colors.shadow.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6)),
                ],
              ),
              alignment: Alignment.center,
              child: IconTheme(
                data: IconThemeData(color: foreground ?? colors.ink, size: 20),
                child: icon,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
