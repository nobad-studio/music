import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nobad_music/design/tokens.dart';

void main() {
  group('theme accent contrast', () {
    test('dark accent meets WCAG AA on the dark page surface', () {
      expect(
        _contrastRatio(AppPalette.darkAccent, AppPalette.darkSurface0),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('dark accent is the shared NOBAD orange', () {
      expect(AppPalette.darkAccent, AppPalette.brandOrange);
      expect(AppPalette.brandOrange, const Color(0xffff4d00));
    });

    test('charcoal labels on orange controls meet WCAG AA', () {
      expect(
        _contrastRatio(AppPalette.darkNeutral[1], AppPalette.brandOrange),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('light accent meets WCAG AA on the light page surface', () {
      expect(
        _contrastRatio(AppPalette.lightAccent, AppPalette.lightSurface0),
        greaterThanOrEqualTo(4.5),
      );
    });
  });
}

double _contrastRatio(Color foreground, Color background) {
  final luminance = [
    foreground.computeLuminance(),
    background.computeLuminance(),
  ]..sort();
  return (luminance[1] + .05) / (luminance[0] + .05);
}
