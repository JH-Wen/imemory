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

  /// 列表滚动区域顶部 / 底部的羽化高度。滚动到边缘时用它把截断藏进背景。
  static const double fade = 24;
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
///
/// 阴影只负责「这张纸比背景高一层」，不制造戏剧性。纸本身已有描边与高光，
/// 阴影再重就会变成一眼可见的投影，让一整屏卡片像浮在空中。
abstract final class ImShadow {
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0B503F28), blurRadius: 18, spreadRadius: -8, offset: Offset(0, 6)),
    BoxShadow(color: Color(0x06503F28), blurRadius: 3, offset: Offset(0, 1)),
  ];

  static const List<BoxShadow> float = [
    BoxShadow(color: Color(0x12503F28), blurRadius: 22, spreadRadius: -8, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x08503F28), blurRadius: 4, offset: Offset(0, 1)),
  ];

  static const List<BoxShadow> print = [
    BoxShadow(color: Color(0x10503F28), blurRadius: 12, spreadRadius: -5, offset: Offset(0, 5)),
    BoxShadow(color: Color(0x0A503F28), blurRadius: 3, offset: Offset(0, 1)),
  ];

  static const List<BoxShadow> none = [];

  /// 按当前主题的阴影色生成一组卡片阴影。
  ///
  /// [shadow] 本身已带透明度（浅色约 15%，深色约 40%），这里只按比例**缩小**它：
  /// 以前写成 `withValues(alpha: 0.34)`，等于把透明度直接改成 34%，卡片阴影比设计重了一倍多。
  /// 卡片靠描边分层，阴影只留一圈若有若无的软影。
  static List<BoxShadow> warm(Color shadow, {Brightness brightness = Brightness.light}) => [
    BoxShadow(color: shadow.fade(0.42), blurRadius: 18, spreadRadius: -8, offset: const Offset(0, 6)),
    BoxShadow(color: shadow.fade(0.22), blurRadius: 3, offset: const Offset(0, 1)),
  ];

  /// 浮起物（光圈、主照片、底部按钮）比普通卡片多一层，但仍然克制。
  static List<BoxShadow> lifted(Color shadow, {Brightness brightness = Brightness.light}) => [
    BoxShadow(color: shadow.fade(0.7), blurRadius: 24, spreadRadius: -8, offset: const Offset(0, 10)),
    BoxShadow(color: shadow.fade(0.25), blurRadius: 4, offset: const Offset(0, 1)),
  ];
}

extension ImShadowFade on Color {
  /// 按比例降低透明度（而不是把透明度改成某个绝对值），用于从阴影 token 派生更淡的一层。
  Color fade(double factor) => withValues(alpha: a * factor);
}
