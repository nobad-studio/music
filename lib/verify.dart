import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'store.dart';
import 'studio.dart';
import 'agent.dart';
import 'sessions.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final result = File(
    '${File(Platform.resolvedExecutable).parent.path}/native-check.txt',
  );
  try {
    const channel = MethodChannel('aura/vault');
    final raw = Uint8List.fromList([1, 2, 3, 4]);
    final enc = await channel.invokeMethod<Uint8List>('seal', raw);
    final dec = await channel.invokeMethod<Uint8List>('open', enc);
    if (enc!.length <= 4 || dec.toString() != raw.toString()) {
      throw StateError('vault');
    }
    final store = Store(sqlite3.openInMemory());
    store.load();
    store.db.close();
    MediaKit.ensureInitialized();
    final key = GlobalKey<StudioState>();
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Studio(
            null,
            (_, like) {},
            Agent(),
            ValueNotifier(0),
            () {},
            key: key,
          ),
        ),
      ),
    );
    await WidgetsBinding.instance.endOfFrame;
    final s = key.currentState!;
    s.gain = 0;
    final temp = await Directory.systemTemp.createTemp('aura-native-test');
    final tracks = List<Data>.generate(4, (i) {
      final path = '${temp.path}/track-$i.wav';
      return {
        ...sessions[i],
        'path': path,
        'source': 'file',
        'peaks': compose((path, i)),
      };
    });
    s.songs.addAll(tracks);
    s.handoff.addAll(tracks.skip(1).map(id));

    await s.play(tracks[0]);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    if (s.position < 200) {
      throw StateError('Playback clock not advancing: ${s.note}');
    }
    await s.toggle();
    if (s.deck!.state.playing) throw StateError('Pause');
    await s.seekFraction(.35);
    await s.toggle();
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (s.position < 25000) throw StateError('Seek');
    s.fx.eq = [...SoundFx.presets['Warm']!];
    await s.applySound(s.deck!);
    s.crossfade = 1;
    await s.play(tracks[1], fade: true);
    if (s.now != tracks[1] || s.old != null) throw StateError('Crossfade');
    final blending = s.play(tracks[2], fade: true);
    for (var i = 0; s.old == null && i < 150; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (s.old == null) throw StateError('No active fade');
    await s.skip();
    await blending;
    for (var i = 0; s.loading && i < 150; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (s.now != tracks[3] || s.old != null) {
      throw StateError('Skip during transition: ${s.note} ${s.now?['title']}');
    }
    s.stop();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await temp.delete(recursive: true);
    await result.writeAsString(
      'PASS · DPAPI, SQLite, synthesis, muted playback, pause, seek, crossfade and mid-fade skip',
    );
  } catch (e, stack) {
    await result.writeAsString('$e\n$stack');
  }
  exit(0);
}
