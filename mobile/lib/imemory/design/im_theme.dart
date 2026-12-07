import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:immich_mobile/imemory/design/im_colors.dart';
import 'package:immich_mobile/imemory/design/im_spacing.dart';
import 'package:immich_mobile/imemory/design/im_typography.dart';
import 'package:immich_mobile/imemory/widgets/im_icon.dart';

/// iMemory 的 ThemeData。
///
/// 只在 `main.dart` 里替换掉上游的 `getThemeData`，不动上游主题文件：这样所有上游页面
/// （设置子页、备份、地图等）自动继承新的暖纸色与字体，新 UI 也不必自己造一套
/// `Theme`。Material 组件的细节（弹窗、输入框、SnackBar）都收在这里，页面里不再
/// 逐个覆写。
///
/// 浅色与深色是同一套语义、两套取值：深色不是反色，品牌色提亮、纸面变暖黑、
/// 阴影换成更淡的黑色，保证两边的层级读起来一致。
abstract final class ImTheme {
  static ThemeData light({Locale? locale}) => build(ImColors.light, Brightness.light);

  static ThemeData dark({Locale? locale}) => build(ImColors.dark, Brightness.dark);

  /// 深浅色共用一套组件配方；差别只在 [colors] 与 [brightness]。
  static ThemeData build(ImColors colors, Brightness brightness) {
    final scheme = _scheme(colors, brightness);
    final baseText = _textTheme(colors);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.canvas,
      canvasColor: colors.canvas,
      cardColor: colors.surface,
      dividerColor: colors.line,
      disabledColor: colors.inkFaint.withValues(alpha: 0.45),
      shadowColor: colors.shadow,
      fontFamily: ImType.sansFamily,
      textTheme: baseText,
      primaryTextTheme: baseText,
      iconTheme: IconThemeData(color: colors.inkSoft, size: 22),
      primaryIconTheme: IconThemeData(color: colors.inkSoft),
      dividerTheme: DividerThemeData(color: colors.line, thickness: 0.8, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: colors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        // 与 ImPageHeader 同一套比例：圆形返回键 + 紧挨着的衬线标题，标题不再居中漂在中间。
        leadingWidth: 60,
        titleSpacing: ImSpace.xs,
        titleTextStyle: ImType.title.copyWith(color: colors.ink, fontSize: 21),
        iconTheme: IconThemeData(color: colors.ink, size: 22),
        actionsIconTheme: IconThemeData(color: colors.ink, size: 22),
        systemOverlayStyle: systemOverlay(colors),
      ),
      // 上游页面（文件夹、同步状态、日志、共享链接编辑等）的返回 / 关闭键换成与新页头一样的
      // 圆形纸按钮，不再出现 Material 的粗箭头。
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) => _ImRoundIcon(colors: colors, glyph: ImGlyph.chevronLeft),
        closeButtonIconBuilder: (_) => _ImRoundIcon(colors: colors, glyph: ImGlyph.close),
      ),
      splashFactory: InkSparkle.splashFactory,
      splashColor: colors.sage.withValues(alpha: 0.10),
      highlightColor: colors.sage.withValues(alpha: 0.06),
      hoverColor: colors.sage.withValues(alpha: 0.06),
      focusColor: colors.sage.withValues(alpha: 0.12),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        hintStyle: ImType.body.copyWith(color: colors.inkFaint),
        labelStyle: ImType.bodySmall.copyWith(color: colors.inkSoft),
        floatingLabelStyle: ImType.bodySmall.copyWith(color: colors.sageDeep),
        helperStyle: ImType.caption.copyWith(color: colors.inkFaint),
        errorStyle: ImType.caption.copyWith(color: colors.terracottaDeep),
        prefixIconColor: colors.inkFaint,
        suffixIconColor: colors.inkFaint,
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
          minimumSize: const Size(44, 46),
          textStyle: ImType.label.copyWith(fontWeight: FontWeight.w600),
          shape: const RoundedRectangleBorder(borderRadius: ImRadius.brPill),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colors.surface,
          foregroundColor: colors.ink,
          elevation: 0,
          shadowColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: ImSpace.xxl, vertical: ImSpace.lg),
          minimumSize: const Size(44, 46),
          textStyle: ImType.label,
          shape: const RoundedRectangleBorder(borderRadius: ImRadius.brPill),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.ink,
          side: BorderSide(color: colors.line),
          padding: const EdgeInsets.symmetric(horizontal: ImSpace.xxl, vertical: ImSpace.lg),
          minimumSize: const Size(44, 46),
          textStyle: ImType.label,
          shape: const RoundedRectangleBorder(borderRadius: ImRadius.brPill),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.sageDeep,
          minimumSize: const Size(44, 36),
          textStyle: ImType.label,
          shape: const RoundedRectangleBorder(borderRadius: ImRadius.brPill),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: colors.inkSoft,
          highlightColor: colors.sage.withValues(alpha: 0.10),
          shape: const RoundedRectangleBorder(borderRadius: ImRadius.brPill),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.sage,
        foregroundColor: colors.onSage,
        elevation: 0,
        highlightElevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: ImRadius.brPill),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.ink,
        contentTextStyle: ImType.bodySmall.copyWith(color: colors.canvas),
        actionTextColor: colors.sageWash,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: ImRadius.brMd),
        insetPadding: const EdgeInsets.fromLTRB(ImSpace.page, 0, ImSpace.page, ImSpace.xxl),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: colors.surface,
        modalBarrierColor: colors.overlay,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(ImRadius.xl))),
        showDragHandle: true,
        dragHandleColor: colors.line,
        dragHandleSize: const Size(38, 4),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: ImRadius.brLg),
        titleTextStyle: ImType.title.copyWith(color: colors.ink),
        contentTextStyle: ImType.body.copyWith(color: colors.inkSoft),
        barrierColor: colors.overlay,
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
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(colors.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(0),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: ImRadius.brMd,
              side: BorderSide(color: colors.line, width: 0.8),
            ),
          ),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: ImType.body,
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(colors.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: ImRadius.brMd,
              side: BorderSide(color: colors.line, width: 0.8),
            ),
          ),
        ),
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
        checkmarkColor: colors.onSage,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.inkSoft,
        textColor: colors.ink,
        titleTextStyle: ImType.body.copyWith(color: colors.ink, fontWeight: FontWeight.w500),
        subtitleTextStyle: ImType.bodySmall.copyWith(color: colors.inkFaint),
        leadingAndTrailingTextStyle: ImType.label.copyWith(color: colors.inkFaint),
        contentPadding: const EdgeInsets.symmetric(horizontal: ImSpace.lg, vertical: ImSpace.xs),
        minVerticalPadding: ImSpace.sm,
        shape: const RoundedRectangleBorder(borderRadius: ImRadius.brMd),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.sage,
        linearTrackColor: colors.surfaceMuted,
        circularTrackColor: colors.surfaceMuted,
        refreshBackgroundColor: colors.surface,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? colors.onSage : colors.surface,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? colors.sage : colors.surfaceMuted,
        ),
        trackOutlineColor: WidgetStatePropertyAll(colors.line),
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? colors.sage : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(colors.onSage),
        side: BorderSide(color: colors.inkFaint, width: 1.2),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(5))),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? colors.sage : colors.inkFaint,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: colors.sage,
        inactiveTrackColor: colors.surfaceMuted,
        thumbColor: colors.sage,
        overlayColor: colors.sage.withValues(alpha: 0.12),
        valueIndicatorColor: colors.ink,
        valueIndicatorTextStyle: ImType.caption.copyWith(color: colors.canvas),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected) ? colors.sage : colors.surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected) ? colors.onSage : colors.inkSoft,
          ),
          side: WidgetStatePropertyAll(BorderSide(color: colors.line, width: 0.8)),
          textStyle: const WidgetStatePropertyAll(ImType.label),
          shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: ImRadius.brPill)),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: colors.ink,
        unselectedLabelColor: colors.inkFaint,
        indicatorColor: colors.sage,
        dividerColor: colors.line,
        labelStyle: ImType.label.copyWith(fontWeight: FontWeight.w600),
        unselectedLabelStyle: ImType.label,
        indicatorSize: TabBarIndicatorSize.label,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colors.sageWash,
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(color: states.contains(WidgetState.selected) ? colors.sageDeep : colors.inkFaint),
        ),
        labelTextStyle: WidgetStatePropertyAll(ImType.caption.copyWith(color: colors.inkSoft)),
      ),
      bottomAppBarTheme: BottomAppBarThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: colors.surface,
        selectedItemColor: colors.sageDeep,
        unselectedItemColor: colors.inkFaint,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: colors.ink, borderRadius: ImRadius.brXs),
        textStyle: ImType.caption.copyWith(color: colors.canvas),
        waitDuration: const Duration(milliseconds: 400),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(colors.inkFaint.withValues(alpha: 0.35)),
        radius: const Radius.circular(ImRadius.pill),
        thickness: const WidgetStatePropertyAll(3),
        crossAxisMargin: 2,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.sage,
        selectionColor: colors.sage.withValues(alpha: 0.24),
        selectionHandleColor: colors.sage,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: colors.sageWash,
        headerForegroundColor: colors.ink,
        dayForegroundColor: WidgetStatePropertyAll(colors.ink),
        todayForegroundColor: WidgetStatePropertyAll(colors.sageDeep),
        rangeSelectionBackgroundColor: colors.sageWash,
        shape: const RoundedRectangleBorder(borderRadius: ImRadius.brLg),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: colors.surface,
        dialBackgroundColor: colors.surfaceMuted,
        hourMinuteColor: colors.surfaceMuted,
        hourMinuteTextColor: colors.ink,
        dialHandColor: colors.sage,
        entryModeIconColor: colors.inkFaint,
        shape: const RoundedRectangleBorder(borderRadius: ImRadius.brLg),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: colors.canvas,
        surfaceTintColor: Colors.transparent,
        scrimColor: colors.overlay,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(right: Radius.circular(ImRadius.xxl)),
        ),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        iconColor: colors.inkSoft,
        collapsedIconColor: colors.inkFaint,
        textColor: colors.ink,
        collapsedTextColor: colors.ink,
        backgroundColor: Colors.transparent,
        collapsedBackgroundColor: Colors.transparent,
        shape: const Border(),
        collapsedShape: const Border(),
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
      // 深色下不做「反色」：纸面仍暖，品牌色提亮，描边更深。
      extensions: [colors],
      visualDensity: VisualDensity.standard,
    );
  }

  /// 状态栏 / 导航栏图标与背景。所有页面共用，深浅色自动翻转。
  static SystemUiOverlayStyle systemOverlay(ImColors colors) {
    final dark = colors.brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarContrastEnforced: false,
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
      surfaceDim: colors.canvasDeep,
      surfaceBright: colors.surface,
      surfaceContainerLowest: colors.canvas,
      surfaceContainerLow: colors.surface,
      surfaceContainer: colors.canvasDeep,
      surfaceContainerHigh: colors.surfaceMuted,
      surfaceContainerHighest: colors.surfaceMuted,
      outline: colors.line,
      outlineVariant: colors.line,
      error: colors.terracottaDeep,
      onError: colors.onTerracotta,
      errorContainer: colors.terracottaWash,
      onErrorContainer: colors.terracottaDeep,
      shadow: colors.shadow,
      scrim: colors.overlay,
      inverseSurface: colors.ink,
      onInverseSurface: colors.canvas,
      inversePrimary: colors.sageWash,
      surfaceTint: Colors.transparent,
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
      labelSmall: ImType.caption.copyWith(color: colors.inkFaint),
    );
  }
}

/// 上游 AppBar 的返回 / 关闭键：一枚 36px 的纸色圆钮，和 [ImPageHeader] 的返回键同一造型。
class _ImRoundIcon extends StatelessWidget {
  const _ImRoundIcon({required this.colors, required this.glyph});

  final ImColors colors;
  final ImGlyph glyph;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.86),
        shape: BoxShape.circle,
        border: Border.all(color: colors.line.withValues(alpha: 0.8), width: 0.8),
      ),
      alignment: Alignment.center,
      child: ImIcon(glyph, size: glyph == ImGlyph.close ? 16 : 18, color: colors.ink),
    );
  }
}

/// 把 [ImColors] 放回主题。
///
/// 上游的 `ImmichThemeProvider` 用 `ThemeData.copyWith(extensions: [ImmichColors])` 重建主题，
/// `extensions` 是整体替换而不是合并，于是它下面的所有页面都拿不到 [ImColors]，深色模式下
/// 新 UI 仍画浅色纸面、上游组件却已是浅色字，通知页之类的文字几乎看不见。这里拿外层（已经随
/// `themeAnimation` 插值的）调色板再合并回去，深浅切换的过渡也保持连续。
class ImThemeScope extends StatelessWidget {
  const ImThemeScope({super.key, required this.colors, required this.child});

  final ImColors colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (identical(theme.extension<ImColors>(), colors)) {
      return child;
    }
    return Theme(
      data: theme.copyWith(extensions: [...theme.extensions.values, colors]),
      child: child,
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
