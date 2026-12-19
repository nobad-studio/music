import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

abstract final class AppTheme {
  static ThemeData get dark => _build(Brightness.dark);
  static ThemeData get light => _build(Brightness.light);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final surface = isDark ? AppPalette.darkSurface0 : AppPalette.lightSurface0;
    final text = isDark ? AppPalette.bone : AppPalette.lightNeutral[10];
    final accent = isDark ? AppPalette.darkAccent : AppPalette.lightAccent;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: brightness,
          surface: surface,
        ).copyWith(
          primary: accent,
          onPrimary: isDark ? AppPalette.darkNeutral[1] : Colors.white,
          secondary: isDark
              ? AppPalette.darkSecondary
              : AppPalette.lightSecondary,
          error: isDark ? AppPalette.darkError : AppPalette.lightError,
          surface: surface,
          onSurface: text,
          onSurfaceVariant: isDark
              ? AppPalette.ash
              : AppPalette.lightNeutral[7],
          surfaceContainerLowest: isDark
              ? AppPalette.darkNeutral[0]
              : AppPalette.lightNeutral[0],
          surfaceContainerLow: isDark
              ? AppPalette.darkSurface1
              : AppPalette.lightSurface1,
          surfaceContainer: isDark
              ? AppPalette.darkSurface2
              : AppPalette.lightSurface2,
          surfaceContainerHigh: isDark
              ? AppPalette.darkSurface3
              : AppPalette.lightSurface3,
          surfaceContainerHighest: isDark
              ? AppPalette.darkNeutral[4]
              : AppPalette.lightNeutral[4],
        );
    final textTheme = TextTheme(
      displayLarge: AppType.display,
      headlineLarge: AppType.titleLarge,
      headlineMedium: AppType.title,
      titleLarge: AppType.titleSmall,
      bodyLarge: AppType.body,
      bodyMedium: AppType.body,
      bodySmall: AppType.caption,
      labelLarge: AppType.bodyStrong,
      labelMedium: AppType.caption,
      labelSmall: AppType.overline,
    );
    // Buttons are pills; cards and sheets use the larger curves.
    const shape = StadiumBorder();

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: surface,
      canvasColor: surface,
      fontFamily: AppType.uiFamily,
      fontFamilyFallback: AppType.scriptFallbacks,
      textTheme: textTheme,
      iconTheme: IconThemeData(color: text.withValues(alpha: .72), size: 20),
      dividerColor: scheme.onSurface.withValues(alpha: .1),
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: text,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: AppType.titleSmall.copyWith(color: text),
      ),
      cardTheme: CardThemeData(
        color: isDark ? AppPalette.darkSurface1 : AppPalette.lightSurface1,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: shape,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppPalette.darkSurface1 : AppPalette.lightSurface1,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          borderSide: BorderSide(
            color: scheme.onSurface.withValues(alpha: .12),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: shape,
          textStyle: AppType.bodyStrong,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: shape,
          side: BorderSide(color: scheme.onSurface.withValues(alpha: .18)),
          textStyle: AppType.bodyStrong,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape: shape,
          textStyle: AppType.bodyStrong,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(32),
          padding: const EdgeInsets.all(6),
          shape: shape,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark
            ? AppPalette.darkSurface1
            : AppPalette.lightSurface1,
        selectedColor: accent.withValues(alpha: .18),
        side: BorderSide(color: scheme.onSurface.withValues(alpha: .12)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.chip),
        ),
        labelStyle: AppType.caption.copyWith(color: text),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        activeTrackColor: accent,
        inactiveTrackColor: scheme.onSurface.withValues(alpha: .22),
        thumbColor: accent,
        overlayColor: accent.withValues(alpha: .12),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 3),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: surface,
        selectedIconTheme: IconThemeData(color: accent, size: 20),
        unselectedIconTheme: IconThemeData(
          color: scheme.onSurface.withValues(alpha: .65),
          size: 20,
        ),
        selectedLabelTextStyle: AppType.caption.copyWith(
          color: scheme.onSurface,
        ),
        unselectedLabelTextStyle: AppType.caption.copyWith(
          color: scheme.onSurface.withValues(alpha: .65),
        ),
      ),
      // Overlays share the liquid glass look: smoked, rounded, with a thin
      // bright rim, and they float clear of the player bar.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 10,
        backgroundColor: isDark
            ? const Color(0xf0161414)
            : AppPalette.lightNeutral[9],
        contentTextStyle: AppType.body.copyWith(color: Colors.white),
        actionTextColor: AppPalette.brandOrange,
        showCloseIcon: true,
        closeIconColor: Colors.white70,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(
            color: Colors.white.withValues(alpha: isDark ? .14 : .5),
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 450),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xf0161414) : AppPalette.lightNeutral[9],
          borderRadius: BorderRadius.circular(AppRadius.round),
          border: Border.all(color: Colors.white.withValues(alpha: .12)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        textStyle: AppType.caption.copyWith(color: Colors.white),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark
            ? const Color(0xf2141212)
            : surface.withValues(alpha: .96),
        modalBackgroundColor: isDark
            ? const Color(0xf2141212)
            : surface.withValues(alpha: .96),
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: Colors.white.withValues(alpha: .3),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.island),
          ),
          side: BorderSide(
            color: Colors.white.withValues(alpha: isDark ? .14 : .5),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark
            ? const Color(0xf5161414)
            : AppPalette.lightSurface1,
        elevation: 24,
        shadowColor: Colors.black,
        barrierColor: Colors.black.withValues(alpha: .55),
        titleTextStyle: AppType.title.copyWith(
          color: text,
          fontWeight: FontWeight.w800,
          fontSize: 22,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.island),
          side: BorderSide(
            color: Colors.white.withValues(alpha: isDark ? .14 : .5),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? const Color(0xf5181616) : AppPalette.lightSurface3,
        elevation: 16,
        shadowColor: Colors.black,
        menuPadding: const EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(
            color: Colors.white.withValues(alpha: isDark ? .14 : .5),
          ),
        ),
        textStyle: AppType.body.copyWith(color: text),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(
            isDark ? const Color(0xf5181616) : AppPalette.lightSurface3,
          ),
          elevation: const WidgetStatePropertyAll(16),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.card),
              side: BorderSide(
                color: Colors.white.withValues(alpha: isDark ? .14 : .5),
              ),
            ),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(StadiumBorder()),
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? AppPalette.brandOrange
                : null,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.black : null,
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.selected) ? AppPalette.brandOrange : null,
        ),
      ),
    );
  }
}
