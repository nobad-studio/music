import 'package:nobad_music/agent.dart';
import 'package:nobad_music/local_playlist_panel.dart';
import 'package:nobad_music/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  testWidgets('Narrow Library creates a real playlist and starts local audio', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    final store = Store(db);
    final local = {...song('Test Artist', 'Local Cut'), 'path': 'fixture.wav'};
    Data? played;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              LocalPlaylistPanel(
                store: store,
                localTracks: [local],
                onPlay: (track) => played = track,
                onFind: (_) {},
                onExport: (_) {},
                onChanged: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Create playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Evening Mix');
    await tester.tap(find.text('Local Cut'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(store.playlistNames(), ['Evening Mix']);
    expect(store.playlist('Evening Mix').single['title'], 'Local Cut');
    await tester.tap(find.text('Play first local track'));
    expect(played?['path'], 'fixture.wav');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Metadata-only playlist track opens catalog, not a fake file', (
    tester,
  ) async {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    final store = Store(db)
      ..editPlaylist('Imported', song('Artist', 'Online Track'), add: true);
    Data? discovered;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              LocalPlaylistPanel(
                store: store,
                localTracks: [],
                onPlay: (_) => fail('Metadata is not a local file'),
                onFind: (track) => discovered = track,
                onExport: (_) {},
                onChanged: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Online Track'));
    expect(discovered?['title'], 'Online Track');
  });
}
