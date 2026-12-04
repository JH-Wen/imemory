import 'package:flutter/material.dart';

/// 动效 token。
///
/// 整个 App 只允许三种节奏：
/// - [fast]：按压、开关、颜色变化，用户不该等；
/// - [base]：页面/面板进入，能看清「从哪儿来」；
/// - [slow]：首页大图的呼吸、引导页，只用于背景，不用于交互结果。
///
/// 曲线也统一：[enter] 前段快后段稳，像纸被放下；[exit] 前段稳后段快；
/// [spring] 只给「弹出来」的菜单和卡片，不要给文字。
abstract final class ImMotion {
  static const Duration instant = Duration(milliseconds: 90);
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration base = Duration(milliseconds: 280);
  static const Duration slow = Duration(milliseconds: 560);
  static const Duration breath = Duration(milliseconds: 4200);

  static const Curve enter = Cubic(0.18, 0.82, 0.22, 1);
  static const Curve exit = Cubic(0.55, 0, 0.85, 0.35);
  static const Curve spring = Cubic(0.34, 1.42, 0.58, 1);
  static const Curve gentle = Curves.easeOutCubic;

  /// 列表错峰进入的间隔。
  static const Duration stagger = Duration(milliseconds: 55);

  /// 系统开启「减少动态效果」时，所有装饰性动画都应停在这一档。
  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// 给 `AnimatedContainer` 之类的标准时长，尊重系统的减少动态效果设置。
  static Duration resolve(BuildContext context, Duration duration) => reduced(context) ? Duration.zero : duration;
}
