import 'package:crate/agent.dart';
import 'package:crate/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final width in [360.0, 800.0, 1280.0]) {
    testWidgets('editorial shell and transport at ${width.toInt()}px', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 850);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(Crate(Agent()));
      await tester.pumpAndSettle();
      final editorial = find.byKey(const ValueKey('discover-editorial'));
      expect(editorial, findsOneWidget);
      expect(
        Theme.of(tester.element(editorial)).colorScheme.surface,
        const Color(0xff121212),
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
        expect(transport, findsOneWidget);
      } else {
        expect(transport, findsNothing);
        expect(find.byKey(const ValueKey('music-nav-1')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('music-nav-4')));
        await tester.pumpAndSettle();
        expect(find.text('Back to music'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
