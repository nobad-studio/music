import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

abstract final class AppTheme {
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final surface = isDark ? AppPalette.darkSurface0 : AppPalette.lightSurface0;
    final text = isDark
        ? AppPalette.darkNeutral[10]
        : AppPalette.lightNeutral[10];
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
          outlineVariant: Colors.white.withValues(alpha: .08),
          surfaceTint: Colors.transparent,
          onSurface: text,
          onSurfaceVariant: isDark
              ? AppPalette.darkNeutral[8]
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
              ? AppPalette.darkNeutral[5]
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
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.card),
    );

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
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark
            ? AppPalette.darkSurface3
            : AppPalette.lightNeutral[9],
        contentTextStyle: AppType.body.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          color: isDark ? AppPalette.darkSurface3 : AppPalette.lightNeutral[9],
          borderRadius: BorderRadius.circular(AppRadius.chip),
        ),
        textStyle: AppType.caption.copyWith(color: Colors.white),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface.withValues(alpha: .92),
        modalBackgroundColor: surface.withValues(alpha: .92),
        elevation: 0,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark
            ? AppPalette.darkSurface1
            : AppPalette.lightSurface1,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sheet),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? AppPalette.darkSurface3 : AppPalette.lightSurface3,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        textStyle: AppType.body.copyWith(color: text),
      ),
    );
  }
}
