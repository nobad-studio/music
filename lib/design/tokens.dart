import 'package:material_ui/material_ui.dart';

abstract final class AppSpacing {
  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x5 = 20;
  static const double x6 = 24;
  static const double x8 = 32;
  static const double x12 = 48;
}

abstract final class AppRadius {
  // Curvy by design: radius grows with the size of the surface.
  static const double chip = 999; // pills
  static const double artwork = 10;
  static const double tile = 14;
  static const double card = 16;
  static const double sheet = 24;
  static const double island = 24; // floating glass panels
  static const double dock = 28; // the player dock
  static const double round = 999;
}

abstract final class AppMotion {
  static const Duration interaction = Duration(milliseconds: 120);
  static const Duration state = Duration(milliseconds: 220);
  static const Duration page = Duration(milliseconds: 360);
  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;
}

abstract final class AppPalette {
  static const List<Color> darkNeutral = [
    Color(0xff000000),
    Color(0xff121212),
    Color(0xff1a1a1a),
    Color(0xff242424),
    Color(0xff2e2e2e),
    Color(0xff444444),
    Color(0xff666666),
    Color(0xff8a8a8a),
    Color(0xffb3b3b3),
    Color(0xffd8d8d8),
    Color(0xffffffff),
  ];

  static const List<Color> lightNeutral = [
    Color(0xffffffff),
    Color(0xfff7f8f8),
    Color(0xfff0f2f2),
    Color(0xffe7eaeb),
    Color(0xffd9dee0),
    Color(0xffc5cccf),
    Color(0xff9ca6aa),
    Color(0xff737f84),
    Color(0xff4c595e),
    Color(0xff2f3a3f),
    Color(0xff161d20),
  ];

  static const darkSurface0 = Color(0xff000000);
  static const darkSurface1 = Color(0xff121212);
  static const darkSurface2 = Color(0xff1a1a1a);
  static const darkSurface3 = Color(0xff242424);
  static const lightSurface0 = Color(0xfff6f5f2);
  static const lightSurface1 = Color(0xfff0f2f2);
  static const lightSurface2 = Color(0xffe7eaeb);
  static const lightSurface3 = Color(0xffd9dee0);

  /// Warm white for primary text and Ash for secondary text.
  static const bone = Color(0xfff4f1ec);
  static const ash = Color(0xffa39e99);

  /// Smoked glass base for floating islands.
  static const smoke = Color(0xff161414);

  /// The one NOBAD orange shared by every NOBAD product.
  static const brandOrange = Color(0xffff4d00);
  static const darkAccent = brandOrange;
  static const lightAccent = Color(0xffa63412);
  static const darkSecondary = Color(0xffb3b3b3);
  static const lightSecondary = Color(0xff5d4a9a);
  static const darkSuccess = Color(0xff7ae0bc);
  static const lightSuccess = Color(0xff167a67);
  static const darkWarning = Color(0xfff0c36a);
  static const lightWarning = Color(0xff805500);
  static const darkError = Color(0xffff8d87);
  static const lightError = Color(0xffa3312a);
  static const darkInfo = Color(0xff8fb9ff);
  static const lightInfo = Color(0xff315d9b);
}

abstract final class AppGlass {
  static const double blur = 24;
  static const double tintMin = .55;
  static const double tintMax = .72;
  static const double borderOpacityMin = .08;
  static const double borderOpacityMax = .12;
}

abstract final class AppType {
  static const String uiFamily = 'Inter';
  static const String displayFamily = 'Manrope';
  static const List<String> scriptFallbacks = [
    'Noto Sans Devanagari',
    'Noto Sans Gurmukhi',
    'Noto Sans JP',
    'Noto Sans KR',
  ];

  static const display = TextStyle(
    fontFamily: displayFamily,
    fontSize: 32,
    height: 38 / 32,
    fontWeight: FontWeight.w700,
    letterSpacing: -.6,
  );
  static const titleLarge = TextStyle(
    fontFamily: displayFamily,
    fontSize: 24,
    height: 30 / 24,
    fontWeight: FontWeight.w700,
    letterSpacing: -.4,
  );
  static const title = TextStyle(
    fontFamily: uiFamily,
    fontSize: 20,
    height: 26 / 20,
    fontWeight: FontWeight.w600,
    letterSpacing: -.3,
  );
  static const titleSmall = TextStyle(
    fontFamily: uiFamily,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w600,
    letterSpacing: -.1,
  );
  static const body = TextStyle(
    fontFamily: uiFamily,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
  );
  static const bodyStrong = TextStyle(
    fontFamily: uiFamily,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w600,
  );
  static const caption = TextStyle(
    fontFamily: uiFamily,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w400,
    letterSpacing: .1,
  );
  static const overline = TextStyle(
    fontFamily: uiFamily,
    fontSize: 11,
    height: 14 / 11,
    fontWeight: FontWeight.w600,
    letterSpacing: .8,
  );
  static const numeric = TextStyle(
    fontFamily: uiFamily,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}
