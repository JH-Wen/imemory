import 'package:flutter/material.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';

/// iMemory 的 ThemeData。
///
/// 只在 `main.dart` 里替换掉上游的 `getThemeData`，不动上游主题文件：这样所有上游页面
/// （设置子页、备份、地图等）自动继承新的暖纸色与字体，新 UI 也不必自己造一套
/// `Theme`。Material 组件的细节（弹窗、输入框、SnackBar）都收在这里，页面里不再
/// 逐个覆写。
abstract final class ImTheme {
  static ThemeData light({Locale? locale}) => _build(ImColors.light, Brightness.light);

  static ThemeData dark({Locale? locale}) => _build(ImColors.dark, Brightness.dark);

  static ThemeData _build(ImColors colors, Brightness brightness) {
    final scheme = _scheme(colors, brightness);
    final baseText = _textTheme(colors);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.canvas,
      canvasColor: colors.canvas,
      fontFamily: ImType.sansFamily,
      textTheme: baseText,
      primaryTextTheme: baseText,
      iconTheme: IconThemeData(color: colors.inkSoft, size: 22),
      dividerTheme: DividerThemeData(color: colors.line, thickness: 0.8, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: colors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: baseText.titleLarge?.copyWith(color: colors.ink),
        iconTheme: IconThemeData(color: colors.ink),
      ),
      splashFactory: InkRipple.splashFactory,
      splashColor: colors.sage.withValues(alpha: 0.10),
      highlightColor: colors.sage.withValues(alpha: 0.06),
      hoverColor: colors.sage.withValues(alpha: 0.06),
      focusColor: colors.sage.withValues(alpha: 0.12),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        hintStyle: ImType.body.copyWith(color: colors.inkFaint),
        labelStyle: ImType.bodySmall.copyWith(color: colors.inkSoft),
        contentPadding: const EdgeInsets.symmetric(horizontal: ImSpace.lg, vertical: ImSpace.lg),
        border: OutlineInputBorder(
          borderRadius: ImRadius.brMd,
          borderSide: BorderSide(color: colors.line, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: ImRadius.brMd,
          borderSide: BorderSide(color: colors.line, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: ImRadius.brMd,
          borderSide: BorderSide(color: colors.sage, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: ImRadius.brMd,
          borderSide: BorderSide(color: colors.terracotta, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: ImRadius.brMd,
          borderSide: BorderSide(color: colors.terracotta, width: 1.4),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.sage,
          foregroundColor: colors.onSage,
          disabledBackgroundColor: colors.surfaceMuted,
          disabledForegroundColor: colors.inkFaint,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: ImSpace.xxl, vertical: ImSpace.lg),
          textStyle: ImType.label.copyWith(fontWeight: FontWeight.w600),
          shape: const RoundedRectangleBorder(borderRadius: ImRadius.brPill),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.ink,
          side: BorderSide(color: colors.line),
          padding: const EdgeInsets.symmetric(horizontal: ImSpace.xxl, vertical: ImSpace.lg),
          textStyle: ImType.label,
          shape: const RoundedRectangleBorder(borderRadius: ImRadius.brPill),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.sageDeep,
          textStyle: ImType.label,
          shape: const RoundedRectangleBorder(borderRadius: ImRadius.brPill),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.ink,
        contentTextStyle: ImType.bodySmall.copyWith(color: colors.canvas),
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: ImRadius.brMd),
        insetPadding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.xxl),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: colors.surface,
        modalBarrierColor: colors.overlay,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(ImRadius.xxl))),
        showDragHandle: true,
        dragHandleColor: colors.line,
        dragHandleSize: const Size(38, 4),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: ImRadius.brLg),
        titleTextStyle: ImType.title.copyWith(color: colors.ink),
        contentTextStyle: ImType.body.copyWith(color: colors.inkSoft),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: ImRadius.brMd,
          side: BorderSide(color: colors.line, width: 0.8),
        ),
        textStyle: ImType.body,
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: ImRadius.brLg,
          side: BorderSide(color: colors.line, width: 0.8),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.surface,
        selectedColor: colors.sage,
        disabledColor: colors.surfaceMuted,
        side: BorderSide(color: colors.line, width: 0.8),
        shape: const RoundedRectangleBorder(borderRadius: ImRadius.brPill),
        labelStyle: ImType.label.copyWith(color: colors.inkSoft),
        secondaryLabelStyle: ImType.label.copyWith(color: colors.onSage),
        padding: const EdgeInsets.symmetric(horizontal: ImSpace.md, vertical: ImSpace.sm),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.inkSoft,
        textColor: colors.ink,
        titleTextStyle: ImType.body.copyWith(color: colors.ink),
        subtitleTextStyle: ImType.caption.copyWith(color: colors.inkFaint),
        contentPadding: const EdgeInsets.symmetric(horizontal: ImSpace.lg, vertical: ImSpace.xs),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.sage,
        linearTrackColor: colors.surfaceMuted,
        circularTrackColor: colors.surfaceMuted,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? colors.onSage : colors.surface,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? colors.sage : colors.surfaceMuted,
        ),
        trackOutlineColor: WidgetStatePropertyAll(colors.line),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _ImPageTransitionBuilder(),
          TargetPlatform.iOS: _ImPageTransitionBuilder(),
          TargetPlatform.macOS: _ImPageTransitionBuilder(),
          TargetPlatform.windows: _ImPageTransitionBuilder(),
          TargetPlatform.linux: _ImPageTransitionBuilder(),
        },
      ),
      extensions: [colors],
    );
  }

  static ColorScheme _scheme(ImColors colors, Brightness brightness) {
    final seed = ColorScheme.fromSeed(seedColor: colors.sage, brightness: brightness);
    return seed.copyWith(
      primary: colors.sage,
      onPrimary: colors.onSage,
      primaryContainer: colors.sageWash,
      onPrimaryContainer: colors.sageDeep,
      secondary: colors.terracotta,
      onSecondary: colors.onTerracotta,
      secondaryContainer: colors.terracottaWash,
      onSecondaryContainer: colors.terracottaDeep,
      tertiary: colors.gold,
      onTertiary: colors.onSage,
      tertiaryContainer: colors.goldWash,
      onTertiaryContainer: colors.terracottaDeep,
      surface: colors.canvas,
      onSurface: colors.ink,
      onSurfaceVariant: colors.inkSoft,
      surfaceContainerLowest: colors.surface,
      surfaceContainerLow: colors.surface,
      surfaceContainer: colors.canvasDeep,
      surfaceContainerHigh: colors.surfaceMuted,
      surfaceContainerHighest: colors.surfaceMuted,
      outline: colors.line,
      outlineVariant: colors.line,
      error: colors.terracottaDeep,
      errorContainer: colors.terracottaWash,
      onError: colors.onTerracotta,
      onErrorContainer: colors.terracottaDeep,
      shadow: colors.shadow,
      scrim: colors.overlay,
      inverseSurface: colors.ink,
      onInverseSurface: colors.canvas,
      inversePrimary: colors.sageWash,
    );
  }

  static TextTheme _textTheme(ImColors colors) {
    return TextTheme(
      displayLarge: ImType.hero.copyWith(color: colors.ink),
      displayMedium: ImType.display.copyWith(color: colors.ink),
      displaySmall: ImType.title.copyWith(color: colors.ink),
      headlineLarge: ImType.display.copyWith(color: colors.ink),
      headlineMedium: ImType.title.copyWith(color: colors.ink),
      headlineSmall: ImType.headline.copyWith(color: colors.ink),
      titleLarge: ImType.title.copyWith(color: colors.ink),
      titleMedium: ImType.headline.copyWith(color: colors.ink),
      titleSmall: ImType.label.copyWith(color: colors.ink),
      bodyLarge: ImType.body.copyWith(color: colors.ink),
      bodyMedium: ImType.bodySmall.copyWith(color: colors.inkSoft),
      bodySmall: ImType.caption.copyWith(color: colors.inkFaint),
      labelLarge: ImType.label.copyWith(color: colors.ink),
      labelMedium: ImType.label.copyWith(color: colors.inkSoft),
      labelSmall: ImType.eyebrow.copyWith(color: colors.inkFaint),
    );
  }
}

/// 页面进入：纸被轻轻放下——淡入 + 上移 10px + 从 0.992 放大。退出更快、更淡。
class _ImPageTransitionBuilder extends PageTransitionsBuilder {
  const _ImPageTransitionBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return child;
    }
    final curved = CurvedAnimation(
      parent: animation,
      curve: const Cubic(0.18, 0.82, 0.22, 1),
      reverseCurve: const Cubic(0.55, 0, 0.85, 0.35),
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.025), end: Offset.zero).animate(curved),
        child: ScaleTransition(scale: Tween<double>(begin: 0.992, end: 1).animate(curved), child: child),
      ),
    );
  }
}
