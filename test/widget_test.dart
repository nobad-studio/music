import 'dart:convert';

import 'package:nobad_music/main.dart';
import 'package:nobad_music/agent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Import, deduplication, privacy and persistence', () {
    final batch = Agent()
      ..ingest(
        jsonEncode([
          {'artistName': 'Bonobo', 'trackName': 'Kerala', 'msPlayed': 45000},
          {'artistName': 'Bonobo', 'trackName': 'Kerala', 'msPlayed': 60000},
          {
            'artistName': 'Frank Ocean',
            'trackName': 'Nights',
            'msPlayed': 1000,
          },
          {'url': 'https://other.com/private', 'title': 'Secret'},
          {
            'titleUrl': 'https://www.youtube.com/watch?v=1',
            'title': 'Watched Musician - Title (Official Audio)',
          },
        ]),
      );
    final a = Agent()
      ..merge(batch)
      ..merge(batch);
    expect(a.history.length, 2);
    expect(a.history.values.first['count'], 2);
    expect(jsonEncode(a.save()), isNot(contains('Secret')));
    final b = Agent(jsonDecode(jsonEncode(a.save())));
    expect(b.plan(), contains('Bonobo'));
    expect(b.mix().any((t) => t['title'] == 'Kerala'), false);
  });
  test('Learning changes strategy and hides already rated tracks', () {
    final a = Agent();
    final track = song('Artist', 'Track');
    a.web[id(track)] = track;
    final t = a.mix().first;
    a.votes[id(t)] = {...t, 'like': true};
    expect(a.plan(), contains(t['artist']));
    expect(a.mix().any((s) => id(s) == id(t)), false);
    final score = a.priority('Explore');
    a.votes[id(t)]!['like'] = false;
    expect(a.plan(), isEmpty);
    expect(a.priority('Explore'), lessThan(score));
  });
  testWidgets('A new library has no demo tracks and offers real entry points', (
    tester,
  ) async {
    final agent = Agent();
    await tester.pumpWidget(NobadMusicApp(agent));
    await tester.pumpAndSettle();
    expect(agent.mix(), isEmpty);
    expect(find.text('Find music'), findsOneWidget);
    expect(find.text('NOBAD Sessions'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('nav-DJ')));
    await tester.pumpAndSettle();
    expect(find.text('Your DJ'), findsOneWidget);
    expect(find.byTooltip('Play'), findsNothing);
  });
  for (final width in [320.0, 390.0, 768.0, 1100.0, 1280.0]) {
    testWidgets('Responsive layout $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 850);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final a = Agent();
      final track = song('Fixture Artist', 'Fixture Track');
      a.web[id(track)] = track;
      await tester.pumpWidget(NobadMusicApp(a));
      expect(find.text('Made for you'), findsOneWidget);
      await tester.pumpAndSettle();
      final like = find.byTooltip('Like').first;
      await tester.ensureVisible(like);
      await tester.pumpAndSettle();
      await tester.tap(like);
      await tester.pump();
      expect(a.votes.length, 1);
      for (final (page, label) in [
        (2, 'Taste & insights'),
        (3, 'Sources'),
        (4, 'DJ'),
        (6, 'Settings'),
        (7, 'Connections'),
        (1, 'Your Library'),
      ]) {
        if (width >= 600) {
          await tester.tap(find.byKey(ValueKey('nav-$label')));
        } else if (page == 2 || page == 3 || page >= 6) {
          await tester.tap(find.byTooltip('More'));
          await tester.pumpAndSettle();
          await tester.tap(
            find.text(switch (page) {
              2 => 'Taste & insights',
              3 => 'Sources',
              6 => 'Settings',
              _ => 'Connections',
            }).last,
          );
        } else {
          await tester.tap(
            find.byKey(ValueKey('music-nav-${page == 0 ? '0' : page}')),
          );
        }
        await tester.pumpAndSettle();
        if (label == 'DJ') {
          expect(find.text('Your DJ'), findsOneWidget);
        }
        if (label == 'Settings') {
          expect(find.text('Appearance & accessibility'), findsOneWidget);
        }
        if (label == 'Connections') {
          expect(find.text('Connect Spotify'), findsOneWidget);
          expect(find.text('YouTube Data API key'), findsOneWidget);
        }
      }
      await tester.tap(find.byTooltip('Undo rating').first);
      await tester.pumpAndSettle();
      expect(a.votes, isEmpty);
    });
  }
}
