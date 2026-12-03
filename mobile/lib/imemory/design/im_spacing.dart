import 'package:flutter/material.dart';

/// 间距只用这几档（4 的倍数）。页面里不写魔法数字，需要新档位先在这里加。
abstract final class ImSpace {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 40;
  static const double giant = 56;

  /// 页面左右留白。
  static const double page = 20;
}

/// 圆角：小控件到整页卡片。
abstract final class ImRadius {
  static const double xs = 10;
  static const double sm = 14;
  static const double md = 18;
  static const double lg = 24;
  static const double xl = 30;
  static const double xxl = 38;
  static const double pill = 999;

  static const BorderRadius brXs = BorderRadius.all(Radius.circular(xs));
  static const BorderRadius brSm = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius brMd = BorderRadius.all(Radius.circular(md));
  static const BorderRadius brLg = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius brXl = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius brXxl = BorderRadius.all(Radius.circular(xxl));
  static const BorderRadius brPill = BorderRadius.all(Radius.circular(pill));
}

/// 纸面阴影：暖色、低透明、大扩散，读起来像物件被光从侧面照出的一圈软影。
/// 不用纯黑——纯黑叠在暖白纸上会发脏。
abstract final class ImShadow {
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x14503F28), blurRadius: 34, spreadRadius: -8, offset: Offset(0, 18)),
    BoxShadow(color: Color(0x0A503F28), blurRadius: 8, offset: Offset(0, 2)),
  ];

  static const List<BoxShadow> float = [
    BoxShadow(color: Color(0x24503F28), blurRadius: 30, spreadRadius: -6, offset: Offset(0, 14)),
    BoxShadow(color: Color(0x0F503F28), blurRadius: 6, offset: Offset(0, 2)),
  ];

  static const List<BoxShadow> print = [
    BoxShadow(color: Color(0x26503F28), blurRadius: 18, spreadRadius: -4, offset: Offset(0, 10)),
    BoxShadow(color: Color(0x14503F28), blurRadius: 4, offset: Offset(0, 1)),
  ];

  static const List<BoxShadow> none = [];

  /// 按当前主题的暖阴影色生成一组卡片阴影。
  static List<BoxShadow> warm(Color shadow) => [
    BoxShadow(color: shadow.withValues(alpha: 0.55), blurRadius: 30, spreadRadius: -8, offset: const Offset(0, 14)),
    BoxShadow(color: shadow.withValues(alpha: 0.18), blurRadius: 6, offset: const Offset(0, 2)),
  ];
}
