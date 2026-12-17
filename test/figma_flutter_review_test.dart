import 'package:crate/agent.dart';
import 'package:crate/glass.dart';
import 'package:crate/main.dart';
import 'package:crate/studio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Ctrl+K opens search and desktop settings persist solid appearance',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(Crate(Agent()));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('music-search-field')),
      );
      expect(field.focusNode?.hasFocus, isTrue);
      await tester.tap(find.byKey(const ValueKey('nav-Settings')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Solid'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FrostedMode>(find.byType(FrostedMode)).material,
        MusicMaterial.solid,
      );
      await tester.tap(find.text('Connections').last);
      await tester.pumpAndSettle();
      expect(find.text('Audio output'), findsOneWidget);
      expect(find.textContaining('Uses the system default'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Queue menu reorders actual next track without restarting playback',
    (tester) async {
      await tester.pumpWidget(Crate(Agent()));
      await tester.pumpAndSettle();
      final studio = tester.state<StudioState>(
        find.byType(Studio, skipOffstage: false),
      );
      final now = {...song('Artist', 'Current'), 'path': 'now.wav'};
      studio.songs.addAll([
        now,
        {...song('Artist', 'Other one'), 'path': 'one.wav'},
        {...song('Artist', 'Other two'), 'path': 'two.wav'},
      ]);
      studio.now = now;
      final expected = studio.queue[1];
      studio.openQueue();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip("Move ${expected['title']}"));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move up'));
      await tester.pumpAndSettle();
      expect(studio.queue.first['path'], expected['path']);
      expect(studio.now, same(now));
      expect(tester.takeException(), isNull);
    },
  );
}
