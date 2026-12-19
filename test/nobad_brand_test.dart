import 'package:nobad_music/brand.dart';
import 'package:nobad_music/design/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'NOBAD Music wordmark and compact layouts use the official mark',
    (tester) async {
      for (final dark in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.dark : AppTheme.light,
            themeAnimationDuration: Duration.zero,
            home: const Scaffold(
              body: Column(
                children: [BrandMark(width: 150), BrandMark(width: 48)],
              ),
            ),
          ),
        );
        expect(find.text('NOBAD Music'), findsOneWidget);
        expect(find.byType(Image), findsNWidgets(2));
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Startup shows NOBAD Music and reports a library failure', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MusicStartup());
    expect(find.bySemanticsLabel('NOBAD Music'), findsOneWidget);
    expect(find.text('Opening your library'), findsOneWidget);
    await tester.pumpWidget(const MusicStartup(failed: true));
    expect(find.textContaining('Couldn’t open your library'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
