import 'package:flutter/material.dart';

/// 字号、字距与字族的唯一来源。
///
/// 中文标题走衬线（[serifFamily]，内嵌的 Noto Serif SC 子集），拉丁字母与数字先落到
/// Fraunces 再回退到中文衬线——同一个标题里「2023」和「年的夏天」会自然衔接。
/// 正文一律用无衬线（[sansFamily]，沿用上游打包的 GoogleSans + 系统 CJK），
/// 保证小字号的可读性。字号只有下面这几档，页面里不要临时写 `fontSize:`。
abstract final class ImType {
  static const String serifFamily = 'ImSerif';
  static const String serifChineseFamily = 'ImSerifSC';
  static const String sansFamily = 'GoogleSans';
  static const String sansChineseFamily = 'ImSansSC';

  static const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

  /// 大标题：首页金句、登录页标语。
  static const TextStyle hero = TextStyle(
    fontFamily: serifFamily,
    fontFamilyFallback: [serifChineseFamily, 'Noto Serif CJK SC', 'serif'],
    fontSize: 32,
    height: 1.18,
    letterSpacing: -0.4,
    fontWeight: FontWeight.w500,
    fontVariations: [FontVariation('wght', 520), FontVariation('opsz', 72), FontVariation('SOFT', 30)],
  );

  /// 页面标题。
  static const TextStyle display = TextStyle(
    fontFamily: serifFamily,
    fontFamilyFallback: [serifChineseFamily, 'Noto Serif CJK SC', 'serif'],
    fontSize: 26,
    height: 1.2,
    letterSpacing: -0.2,
    fontWeight: FontWeight.w500,
    fontVariations: [FontVariation('wght', 540), FontVariation('opsz', 48), FontVariation('SOFT', 30)],
  );

  /// 卡片标题、列表主行。
  static const TextStyle title = TextStyle(
    fontFamily: serifFamily,
    fontFamilyFallback: [serifChineseFamily, 'Noto Serif CJK SC', 'serif'],
    fontSize: 20,
    height: 1.25,
    letterSpacing: 0,
    fontWeight: FontWeight.w500,
    fontVariations: [FontVariation('wght', 540), FontVariation('opsz', 24), FontVariation('SOFT', 30)],
  );

  /// 分组标题。
  static const TextStyle headline = TextStyle(
    fontFamily: sansFamily,
    fontFamilyFallback: [sansChineseFamily],
    fontSize: 16,
    height: 1.3,
    letterSpacing: 0.1,
    fontWeight: FontWeight.w600,
  );

  /// 正文。
  static const TextStyle body = TextStyle(
    fontFamily: sansFamily,
    fontFamilyFallback: [sansChineseFamily],
    fontSize: 15,
    height: 1.5,
    letterSpacing: 0.1,
    fontWeight: FontWeight.w400,
  );

  /// 次要正文。
  static const TextStyle bodySmall = TextStyle(
    fontFamily: sansFamily,
    fontFamilyFallback: [sansChineseFamily],
    fontSize: 13.5,
    height: 1.45,
    letterSpacing: 0.1,
    fontWeight: FontWeight.w400,
  );

  /// 按钮、标签。
  static const TextStyle label = TextStyle(
    fontFamily: sansFamily,
    fontFamilyFallback: [sansChineseFamily],
    fontSize: 13,
    height: 1.25,
    letterSpacing: 0.2,
    fontWeight: FontWeight.w500,
  );

  /// 日期、单位、说明。
  static const TextStyle caption = TextStyle(
    fontFamily: sansFamily,
    fontFamilyFallback: [sansChineseFamily],
    fontSize: 11.5,
    height: 1.35,
    letterSpacing: 0.35,
    fontWeight: FontWeight.w400,
  );

  /// 全大写的小字（英文 eyebrow）。
  static const TextStyle eyebrow = TextStyle(
    fontFamily: serifFamily,
    fontFamilyFallback: [serifChineseFamily, 'Noto Serif CJK SC', 'serif'],
    fontSize: 10.5,
    height: 1.2,
    letterSpacing: 2.2,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600), FontVariation('opsz', 12)],
  );

  /// 大数字（照片计数、年份）。
  static const TextStyle numeral = TextStyle(
    fontFamily: serifFamily,
    fontSize: 34,
    height: 1,
    letterSpacing: -0.5,
    fontWeight: FontWeight.w500,
    fontFeatures: _tabular,
    fontVariations: [FontVariation('wght', 500), FontVariation('opsz', 72)],
  );

  /// 中部数字，用于卡片上的计数。
  static const TextStyle numeralSmall = TextStyle(
    fontFamily: serifFamily,
    fontSize: 22,
    height: 1,
    letterSpacing: -0.2,
    fontWeight: FontWeight.w500,
    fontFeatures: _tabular,
    fontVariations: [FontVariation('wght', 520), FontVariation('opsz', 36)],
  );
}

extension ImTypeX on BuildContext {
  /// 当前主题的墨色，省掉每次 `Theme.of(context).colorScheme.onSurface`。
  Color get imInk => Theme.of(this).colorScheme.onSurface;
}
