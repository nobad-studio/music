import 'dart:convert';
import 'dart:io';

import 'package:nobad_music/agent.dart';
import 'package:nobad_music/library_sync.dart';
import 'package:nobad_music/playback_links.dart';
import 'package:nobad_music/store.dart';
import 'package:nobad_music/tools.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('paired clients transfer verified audio and lyric changes through the gateway', () async {
    final directory = await Directory.systemTemp.createTemp('nobad-gateway-');
    addTearDown(() => directory.delete(recursive: true));
    final gateway = await Process.start(
      'python',
      [
        '-u',
        '-c',
        'from werkzeug.serving import make_server\n'
            'from server import app, issue\n'
            'http = make_server("127.0.0.1", 0, app)\n'
            'print(http.server_port, issue("windows"), issue("phone"), flush=True)\n'
            'http.serve_forever()',
      ],
      workingDirectory: 'gateway',
      environment: {'AURA_HOME': directory.path},
    );
    addTearDown(() async {
      gateway.kill();
      await gateway.exitCode;
    });
    final stderr = gateway.stderr.transform(utf8.decoder).listen((_) {});
    addTearDown(stderr.cancel);
    final session = await gateway.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first
        .timeout(const Duration(seconds: 10));
    final parts = session.split(' ');
    final address = Uri.parse('http://127.0.0.1:${parts[0]}');
    final windows = Store(sqlite3.openInMemory());
    final phone = Store(sqlite3.openInMemory());
    addTearDown(windows.db.close);
    addTearDown(phone.db.close);
    final phoneFolder = await Directory('${directory.path}/phone').create();
    final windowsFile = await File('${directory.path}/first.wav')
        .writeAsBytes([17, 24, 105]);
    final track = {
      ...song('First artist', 'First song'),
      'path': windowsFile.path,
    };
    windows.add(track);
    windows.saveLyrics(track, 'Original line', 75, 'Sidecar');
    windows.event(track, 'like');
    windows.editPlaylist('Late Mix', track, add: true);
    await syncHistory(windows, address, parts[1]);
    await syncHistory(phone, address, parts[2]);
    expect(phone.load().votes[id(track)]?['like'], true);
    expect(phone.playlist('Late Mix').single['title'], 'First song');
    final upload = await syncPersonalLibrary(
      windows,
      address,
      parts[1],
      directory,
      send,
    );
    expect(upload.uploaded, 1);
    final pull = await syncPersonalLibrary(
      phone,
      address,
      parts[2],
      phoneFolder,
      send,
    );
    expect(pull.downloaded, 1);
    expect(await File(phone.local().single['path']).readAsBytes(), [
      17,
      24,
      105,
    ]);
    expect(phone.lyricsFor(track)?['offset'], 75);
    await send(address.resolve('/handoff'), {
      'tracks': [id(track)],
      'position': 1200,
    }, parts[1]);
    final handoff = await send(address.resolve('/resume'), {}, parts[2]);
    expect(handoff['tracks'], [id(phone.local().single)]);
    expect(handoff['position'], 1200);
    phone.saveLyrics(track, 'Edited on the phone', 125, 'Sidecar');
    final retry = await syncPersonalLibrary(
      phone,
      address,
      parts[2],
      phoneFolder,
      send,
    );
    expect(retry.uploaded, 0);
    expect(retry.downloaded, 0);
    expect(phone.local().length, 1);
    await syncPersonalLibrary(windows, address, parts[1], directory, send);
    expect(windows.lyricsFor(track)?['body'], 'Edited on the phone');
  });

  test('provider links resolve exact media and reject lookalike hosts', () {
    const spotify = '4uLU6hMCjMI75M1A2tKUQC';
    const youtube = 'dQw4w9WgXcQ';
    expect(spotifyTrackUrl('spotify:track:$spotify')?.path, '/track/$spotify');
    expect(
      spotifyTrackUrl('https://open.spotify.com.evil.test/track/$spotify'),
      isNull,
    );
    expect(
      youtubeWatchUrl('https://youtu.be/$youtube')?.queryParameters['v'],
      youtube,
    );
    expect(
      youtubeWatchUrl('https://www.youtube.com.evil.test/watch?v=$youtube'),
      isNull,
    );
  });

  test('an existing lyric cache survives reopening and replicas apply edits and deletes', () {
    final db = sqlite3.openInMemory();
    final legacy = Store(db);
    final track = song('A', 'T');
    final key = legacy.register(track);
    db.execute('INSERT INTO lyrics VALUES(?,?,?,?)', [
      key,
      '[00:01] First',
      50,
      'Sidecar',
    ]);
    final upgraded = Store(db);
    addTearDown(db.close);
    final remote = Store(sqlite3.openInMemory());
    addTearDown(remote.db.close);
    expect(upgraded.lyricsFor(track)?['offset'], 50);

    final first = upgraded.lyricChanges().single;
    remote.mergeLyrics(first);
    expect(remote.lyricsFor(track)?['body'], '[00:01] First');
    remote.saveLyrics(track, '[00:01] Edit', 100, 'Local');
    upgraded.mergeLyrics(remote.lyricChanges().single);
    expect(upgraded.lyricsFor(track)?['offset'], 100);
    upgraded.saveLyrics(track, null, 0, 'Recording changed');
    remote.mergeLyrics(upgraded.lyricChanges().single);
    remote.mergeLyrics(first);
    expect(remote.lyricsFor(track), isNull);
  });
}
