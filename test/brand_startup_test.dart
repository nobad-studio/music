import 'package:nobad_music/brand.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('NOBAD startup uses the dedicated dark wordmark', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MusicStartup());
    await tester.pumpAndSettle();
    final image = tester.widget<Image>(find.byType(Image));
    expect(
      (image.image as AssetImage).assetName,
      'assets/brand/nobad-logo-light.png',
    );
    expect(find.text('Opening your library'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Startup failure is readable rather than an endless loading screen',
    (tester) async {
      await tester.pumpWidget(const MusicStartup(failed: true));
      await tester.pumpAndSettle();
      expect(find.textContaining('Couldn’t open your library'), findsOneWidget);
      expect(find.text('Opening your library'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
