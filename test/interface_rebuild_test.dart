import 'package:nobad_music/agent.dart';
import 'package:nobad_music/main.dart';
import 'package:nobad_music/design/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final width in [360.0, 800.0, 1280.0]) {
    testWidgets('compact shell and transport at ${width.toInt()}px', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 850);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(NobadMusicApp(Agent()));
      await tester.pumpAndSettle();
      final editorial = find.byKey(const ValueKey('browse-start'));
      expect(editorial, findsOneWidget);
      expect(
        tester.getSize(editorial).height,
        lessThanOrEqualTo(width < 720 ? 112 : 80),
      );
      expect(find.byKey(const ValueKey('discover-editorial')), findsNothing);
      expect(
        Theme.of(tester.element(editorial)).colorScheme.surface,
        AppPalette.darkSurface0, // Design spec: page #000000, cards #121212.
      );
      final transport = find.byKey(const ValueKey('desktop-transport'));
      if (width >= 720) {
        expect(transport, findsOneWidget);
        expect(tester.getSize(transport).width, greaterThan(width - 40));
        final idle = find.descendant(
          of: transport,
          matching: find.text('Nothing playing'),
        );
        expect(idle, findsOneWidget);
        await tester.tap(idle);
        await tester.pumpAndSettle();
        expect(find.text('Back to music'), findsOneWidget);
        // DJ shows the full player, so the bar steps aside there.
        expect(transport, findsNothing);
      } else {
        expect(transport, findsNothing);
        expect(find.byKey(const ValueKey('music-nav-1')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('music-nav-4')));
        await tester.pumpAndSettle();
        expect(find.text('Back to music'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
    testWidgets('first visible browse row is compact at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 780);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final a = Agent();
      for (var i = 0; i < 6; i++) {
        final t = song('Fixture Artist $i', 'Fixture Track $i');
        a.web[id(t)] = t;
      }
      await tester.pumpWidget(NobadMusicApp(a));
      await tester.pumpAndSettle();
      final row = find.byKey(ValueKey(id(a.mix().first))).first;
      expect(row, findsOneWidget);
      expect(tester.getTopLeft(row).dy, lessThan(180));
      expect(
        tester.getSize(row).height,
        lessThanOrEqualTo(56), // Design spec: 56 px rows at default scale.
      );
      expect(tester.takeException(), isNull);
    });
    testWidgets('distinct search, home and library flow at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 780);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final a = Agent();
      final t = song('Fixture Artist', 'Distinct Track');
      a.web[id(t)] = t;
      await tester.pumpWidget(NobadMusicApp(a));
      await tester.pumpAndSettle();
      final wide = width >= 720;
      await tester.tap(
        find.byKey(ValueKey(wide ? 'nav-Search' : 'music-nav-5')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Search songs, artists or albums'), findsOneWidget);
      final input = find.byKey(const ValueKey('music-search-field'));
      await tester.enterText(input, 'missing');
      await tester.pumpAndSettle();
      expect(find.text('No matching tracks'), findsOneWidget);
      await tester.enterText(input, 'Distinct Track');
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey(id(t))), findsOneWidget);
      await tester.tap(
        find.byKey(ValueKey(wide ? 'nav-Your Library' : 'music-nav-1')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Export likes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
