import 'package:nobad_music/agent.dart';
import 'package:nobad_music/main.dart';
import 'package:nobad_music/studio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final width in [360.0, 800.0, 1280.0]) {
    testWidgets(
      'transport opens player and lyrics at $width without losing track',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 800);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(NobadMusicApp(Agent()));
        await tester.pumpAndSettle();

        final studio = tester.state<StudioState>(
          find.byType(Studio, skipOffstage: false),
        );
        final track = {
          ...song('Fixture artist', 'Evening Drive'),
          'path': 'one.wav',
        };
        studio.songs.addAll([
          track,
          {...song('Fixture artist', 'Up next fixture'), 'path': 'two.wav'},
        ]);
        studio.now = track;
        studio.duration = 120000;
        studio.position = 17000;
        await studio.setLyrics(
          '[00:01.00]We start here\n[00:15.00]Second line',
          'Fixture',
          studio.revision,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Evening Drive').last);
        await tester.pumpAndSettle();
        expect(find.byTooltip('Minimize player'), findsOneWidget);
        await tester.tap(find.byTooltip('Show lyrics'));
        await tester.pumpAndSettle();
        expect(find.text('Second line'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Minimize player'));
        await tester.pumpAndSettle();

        final nav = width >= 720 ? 'nav-Search' : 'music-nav-5';
        await tester.tap(find.byKey(ValueKey(nav)));
        await tester.pumpAndSettle();
        expect(find.text('Evening Drive'), findsWidgets);
        await tester.tap(find.text('Focus'));
        await tester.pumpAndSettle();
        expect(find.text('ambient focus instrumental'), findsOneWidget);
        if (width >= 600) {
          // Phones reach the queue from DJ; wider transports have a button.
          await tester.tap(find.byTooltip('Open queue'));
          await tester.pumpAndSettle();
          expect(find.text('Up next fixture'), findsWidgets);
        }
        expect(identical(studio.now, track), isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
