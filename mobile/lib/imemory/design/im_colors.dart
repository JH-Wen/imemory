import 'package:flutter/material.dart';

/// iMemory 的色彩 token。
///
/// 一套颜色只讲一件事：**光落在旧纸上**。底色是暖白纸，墨色偏褐而不是纯黑，
/// 主色是晒过太阳的鼠尾草绿，点缀是陶土与暖金。所有颜色都成对使用：
/// 一个浓色 + 一个同族的淡色（`*Wash`），浓色只负责文字/图标，淡色只负责底。
/// 不在页面里直接写 `Color(0x...)`——需要新颜色时先在这里加一个语义名。
@immutable
class ImColors extends ThemeExtension<ImColors> {
  const ImColors({
    required this.brightness,
    required this.canvas,
    required this.canvasDeep,
    required this.surface,
    required this.surfaceMuted,
    required this.ink,
    required this.inkSoft,
    required this.inkFaint,
    required this.line,
    required this.sage,
    required this.sageDeep,
    required this.sageWash,
    required this.terracotta,
    required this.terracottaDeep,
    required this.terracottaWash,
    required this.gold,
    required this.goldWash,
    required this.overlay,
    required this.viewer,
    required this.onSage,
    required this.onTerracotta,
    required this.shadow,
    required this.highlight,
  });

  final Brightness brightness;

  /// 页面底色，暖白纸。
  final Color canvas;

  /// 比页面更深一档的纸，用于分区、输入框底。
  final Color canvasDeep;

  /// 卡片/浮层的纸面。
  final Color surface;

  /// 卡片内再低一档的底（chip、骨架）。
  final Color surfaceMuted;

  /// 主墨色，带一点褐。
  final Color ink;

  /// 次级文字。
  final Color inkSoft;

  /// 注释、日期、单位等弱信息。
  final Color inkFaint;

  /// 细线、描边。
  final Color line;

  /// 品牌色：鼠尾草绿。
  final Color sage;

  /// 深一档的品牌色，用于小字前景。
  final Color sageDeep;

  /// 品牌色的淡底。
  final Color sageWash;

  /// 点缀：陶土。
  final Color terracotta;

  /// 深陶土，用于小字前景。
  final Color terracottaDeep;

  /// 陶土淡底。
  final Color terracottaWash;

  /// 纪念日、金句的暖金。
  final Color gold;

  /// 暖金淡底。
  final Color goldWash;

  /// 模态遮罩。
  final Color overlay;

  /// 查看器背景（比纸更深，让照片自己发光）。
  final Color viewer;

  final Color onSage;
  final Color onTerracotta;

  /// 阴影色，带暖色而不是纯黑。
  final Color shadow;

  /// 纸面高光（顶部 0.5px 内描边）。
  final Color highlight;

  static const ImColors light = ImColors(
    brightness: Brightness.light,
    canvas: Color(0xFFFAF7F1),
    canvasDeep: Color(0xFFF2ECE1),
    surface: Color(0xFFFFFDF8),
    surfaceMuted: Color(0xFFF5EFE4),
    ink: Color(0xFF2B2822),
    inkSoft: Color(0xFF5C564C),
    inkFaint: Color(0xFF6F675B),
    line: Color(0xFFE7DFD2),
    sage: Color(0xFF5D7A69),
    sageDeep: Color(0xFF3D5447),
    sageWash: Color(0xFFE6EEE6),
    terracotta: Color(0xFFB96A52),
    terracottaDeep: Color(0xFF8C4A35),
    terracottaWash: Color(0xFFF7E4DB),
    gold: Color(0xFFC08A43),
    goldWash: Color(0xFFF6E9D3),
    overlay: Color(0xB32B241A),
    viewer: Color(0xFF17140F),
    onSage: Color(0xFFFFFDF8),
    onTerracotta: Color(0xFFFFFDF8),
    shadow: Color(0x264A3B26),
    highlight: Color(0x99FFFFFF),
  );

  static const ImColors dark = ImColors(
    brightness: Brightness.dark,
    canvas: Color(0xFF14130F),
    canvasDeep: Color(0xFF1C1A16),
    surface: Color(0xFF211F1A),
    surfaceMuted: Color(0xFF2A2721),
    ink: Color(0xFFF2EBDD),
    inkSoft: Color(0xFFBDB4A4),
    inkFaint: Color(0xFF9A9183),
    line: Color(0xFF373229),
    sage: Color(0xFFA3C0AC),
    sageDeep: Color(0xFFC9DBCD),
    sageWash: Color(0xFF23302A),
    terracotta: Color(0xFFD99A82),
    terracottaDeep: Color(0xFFF0C2B0),
    terracottaWash: Color(0xFF35241D),
    gold: Color(0xFFE0B675),
    goldWash: Color(0xFF33291B),
    overlay: Color(0xC716140F),
    viewer: Color(0xFF0D0C0A),
    onSage: Color(0xFF14201A),
    onTerracotta: Color(0xFF2A130D),
    shadow: Color(0x66000000),
    highlight: Color(0x14FFFFFF),
  );

  @override
  ImColors copyWith({
    Brightness? brightness,
    Color? canvas,
    Color? canvasDeep,
    Color? surface,
    Color? surfaceMuted,
    Color? ink,
    Color? inkSoft,
    Color? inkFaint,
    Color? line,
    Color? sage,
    Color? sageDeep,
    Color? sageWash,
    Color? terracotta,
    Color? terracottaDeep,
    Color? terracottaWash,
    Color? gold,
    Color? goldWash,
    Color? overlay,
    Color? viewer,
    Color? onSage,
    Color? onTerracotta,
    Color? shadow,
    Color? highlight,
  }) {
    return ImColors(
      brightness: brightness ?? this.brightness,
      canvas: canvas ?? this.canvas,
      canvasDeep: canvasDeep ?? this.canvasDeep,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      ink: ink ?? this.ink,
      inkSoft: inkSoft ?? this.inkSoft,
      inkFaint: inkFaint ?? this.inkFaint,
      line: line ?? this.line,
      sage: sage ?? this.sage,
      sageDeep: sageDeep ?? this.sageDeep,
      sageWash: sageWash ?? this.sageWash,
      terracotta: terracotta ?? this.terracotta,
      terracottaDeep: terracottaDeep ?? this.terracottaDeep,
      terracottaWash: terracottaWash ?? this.terracottaWash,
      gold: gold ?? this.gold,
      goldWash: goldWash ?? this.goldWash,
      overlay: overlay ?? this.overlay,
      viewer: viewer ?? this.viewer,
      onSage: onSage ?? this.onSage,
      onTerracotta: onTerracotta ?? this.onTerracotta,
      shadow: shadow ?? this.shadow,
      highlight: highlight ?? this.highlight,
    );
  }

  @override
  ImColors lerp(covariant ImColors? other, double t) {
    if (other == null) {
      return this;
    }
    return ImColors(
      brightness: t < 0.5 ? brightness : other.brightness,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      canvasDeep: Color.lerp(canvasDeep, other.canvasDeep, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkSoft: Color.lerp(inkSoft, other.inkSoft, t)!,
      inkFaint: Color.lerp(inkFaint, other.inkFaint, t)!,
      line: Color.lerp(line, other.line, t)!,
      sage: Color.lerp(sage, other.sage, t)!,
      sageDeep: Color.lerp(sageDeep, other.sageDeep, t)!,
      sageWash: Color.lerp(sageWash, other.sageWash, t)!,
      terracotta: Color.lerp(terracotta, other.terracotta, t)!,
      terracottaDeep: Color.lerp(terracottaDeep, other.terracottaDeep, t)!,
      terracottaWash: Color.lerp(terracottaWash, other.terracottaWash, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      goldWash: Color.lerp(goldWash, other.goldWash, t)!,
      overlay: Color.lerp(overlay, other.overlay, t)!,
      viewer: Color.lerp(viewer, other.viewer, t)!,
      onSage: Color.lerp(onSage, other.onSage, t)!,
      onTerracotta: Color.lerp(onTerracotta, other.onTerracotta, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      highlight: Color.lerp(highlight, other.highlight, t)!,
    );
  }
}

extension ImColorsX on BuildContext {
  /// 当前主题下的 iMemory 调色板。
  ///
  /// 中间若有别的组件用 `copyWith(extensions: ...)` 重建了主题（上游的 `ImmichThemeProvider`
  /// 就会这样做），扩展会丢；这时按主题亮度回落，至少不会在深色模式里画出浅色纸面。
  ImColors get im {
    final theme = Theme.of(this);
    return theme.extension<ImColors>() ?? (theme.brightness == Brightness.dark ? ImColors.dark : ImColors.light);
  }
}
