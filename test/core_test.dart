import 'package:nobad_music/agent.dart';
import 'package:nobad_music/store.dart';
import 'package:nobad_music/evolution.dart';
import 'package:nobad_music/studio.dart';
import 'package:nobad_music/lyrics.dart';
import 'package:nobad_music/tools.dart';
import 'package:nobad_music/footprint.dart';
import 'package:nobad_music/musicbrainz.dart';
import 'package:nobad_music/listenbrainz.dart';
import 'package:nobad_music/listening_context.dart';
import 'package:nobad_music/lyric_calibration.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'ListenBrainz imports usable listens and ignores malformed metadata',
    () {
      final agent = decodeListenBrainz({
        'payload': {
          'listens': [
            {
              'listened_at': 1700000000,
              'track_metadata': {'artist_name': 'Artist', 'track_name': 'Song'},
            },
            {
              'listened_at': 1700000300,
              'track_metadata': {'artist_name': 'Artist', 'track_name': 'Song'},
            },
            {
              'listened_at': -1,
              'track_metadata': {'artist_name': 'Old', 'track_name': 'Skip'},
            },
          ],
        },
      });
      expect(agent.history.values.single['count'], 2);
      expect(agent.sites, contains('listenbrainz.org'));
    },
  );
  test('Context requires sufficient local play history and adjusts artist affinity', () {
    final store = Store(sqlite3.openInMemory());
    addTearDown(store.db.close);
    final track = song('Ambient Artist', 'Ambient track', 'Ambient');
    expect(inferListeningContext(store), isNull);
    for (var i = 0; i < 5; i++) {
      store.event(track, 'played30', seconds: 30, mode: 'Focus');
    }
    final mode = inferListeningContext(store)!;
    expect(mode.name, 'Focus');
    expect(
      mode.score(track),
      greaterThan(mode.score(song('Unknown', 'Unknown'))),
    );
  });
  test('Fingerprint comparison tolerates small displacement', () {
    final fingerprint = List.generate(80, (i) => i * 1299721);
    final shifted = [0, 0, 0, ...fingerprint];
    expect(fingerprintSimilarity(fingerprint, shifted), 1);
    expect(fingerprintSimilarity(fingerprint, [1, 2]), isNull);
  });
  test('Timed lyric correction rejects time-stretched references', () {
    final base = List.generate(
      6,
      (i) => Line(i * 6000 + 1000, 'Unique phrase number $i', []),
    );
    final reference = List.generate(
      6,
      (i) => Line(i * 6000 + 300, 'Unique phrase number $i', []),
    );
    final stretched = List.generate(
      6,
      (i) => Line(i * 5500 + 300, 'Unique phrase number $i', []),
    );
    expect(calibratedOffset(base, reference), 700);
    expect(calibratedOffset(base, stretched), isNull);
  });
  test(
    'MusicBrainz parsing exposes recording editions and rejects invalid IDs',
    () {
      final r = MusicBrainz.decodeRecordings({
        'recordings': [
          {'id': 'fake', 'title': 'Fake'},
          {
            'id': '00000000-0000-0000-0000-000000000001',
            'title': 'Song',
            'length': 192001,
            'disambiguation': 'live',
            'artist-credit': [
              {'name': 'A', 'joinphrase': ' feat. '},
              {'name': 'B'},
            ],
          },
        ],
      });
      expect(r.single.artist, 'A feat. B');
      expect(r.single.edition, 'live');
      expect(r.single.milliseconds, 192001);
    },
  );
  test('Playlist sync applies additions and removals in timestamp order', () {
    final store = Store(sqlite3.openInMemory());
    addTearDown(store.db.close);
    Data event(int sequence, String action) => {
      'event_id': 'pl$sequence',
      'source': 'file',
      'timestamp': sequence,
      'action': action,
      'seconds_listened': 0,
      'context': '{"playlist":"Road"}',
      'artist': 'A',
      'title': 'Song',
    };
    store.tx(
      () => store.mergeRemoteEvents([
        event(3, 'playlistAdd'),
        event(2, 'playlistRemove'),
      ]),
    );
    expect(store.playlist('Road').single['title'], 'Song');
    store.tx(() => store.mergeRemoteEvents([event(4, 'playlistRemove')]));
    expect(store.playlist('Road'), isEmpty);
    store.editPlaylistBatch('Road', [song('A', 'One'), song('A', 'Two')]);
    expect(store.playlist('Road'), hasLength(2));
  });
  test('Held-out model evaluation and rollback', () {
    final a = Agent(), store = Store(sqlite3.openInMemory());
    addTearDown(store.db.close);
    for (int i = 0; i < 80; i++) {
      store.event(
        song(i.isEven ? 'A' : 'B', 'Track $i'),
        i.isEven ? 'like' : 'skip',
      );
    }
    final result = replay(examples(store));
    expect(result['n'], 16);
    install(store, a, result);
    expect(a.model, isNotEmpty);
    install(store, a, result);
    rollback(store, a);
    expect(store.get('audit'), contains('Restored'));
    expect(
      predict(a.model, song('A', 'Track'), DateTime.now().hour),
      greaterThan(.5),
    );
  });
  test('Footprint retains only allow-listed domains and ignores passwords and mail body', () {
    expect(
      loginDomains(
        'name,url,username,password\n"Music, Ltd",https://open.spotify.com/account,test,secret\nOther,https://spotify.com.example/,x,y',
      ),
      {'spotify.com'},
    );
    expect(
      mailDomains(
        'From: YouTube <notice@music.youtube.com>\nSubject: Test\n\nFrom: <faked@soundcloud.com>',
      ),
      {'youtube.com'},
    );
  });
  test('Synced ratings converge with skips and undo arriving out of order', () {
    final store = Store(sqlite3.openInMemory());
    addTearDown(store.db.close);
    Data e(int n, String action) => {
      'event_id': 'event$n',
      'source': 'file',
      'timestamp': n,
      'action': action,
      'seconds_listened': 0,
      'context': '{}',
      'artist': 'Artist',
      'title': 'Track',
    };
    store.tx(() => store.mergeRemoteEvents([e(2, 'skip'), e(1, 'like')]));
    expect(store.load().votes.values.single['like'], false);
    store.tx(() => store.mergeRemoteEvents([e(3, 'undo'), e(2, 'skip')]));
    expect(store.load().votes, isEmpty);
  });
  test(
    'Deployment restores the previous scorer when new outcomes show regression',
    () {
      final store = Store(sqlite3.openInMemory());
      addTearDown(store.db.close);
      final agent = Agent();
      install(store, agent, {
        'base': {'a:artist': 8},
        'shadow': {},
        'slow': 0.1,
        'fast': 0.4,
        'n': 20,
      });
      install(store, agent, {
        'base': {},
        'shadow': {'a:artist': -8},
        'slow': 0.4,
        'fast': 0.1,
        'n': 20,
      });
      final track = song('Artist', 'Track');
      for (var i = 0; i < 20; i++) {
        store.event(track, 'played30');
      }
      expect(reviewDeployment(store, agent), true);
      expect(agent.model['a:artist'], 8);
      expect(reviewDeployment(store, agent), false);
    },
  );
  test('Known noisy suffix and two-skip artist filter', () {
    expect(
      id(song('Artist', 'Song (Official Video)')),
      id(song('Artist', 'Song')),
    );
    final a = Agent();
    for (int i = 0; i < 2; i++) {
      a.votes['test$i'] = {...song('Bonobo', 'Skip $i'), 'like': false};
    }
    final candidate = song('Bonobo', 'Candidate');
    a.web[id(candidate)] = candidate;
    expect(a.mix().any((v) => v['artist'] == 'Bonobo'), false);
  });

  test('durable profile, alias resolution and report', () {
    final db = Store(sqlite3.openInMemory());
    addTearDown(db.db.close);
    final a = Agent()..ingest('[{"artist":"A","title":"Track"}]');
    final t = {...song('A', 'Song'), 'mbid': 'x', 'isrc': 'y'};
    expect(db.register(t), 'mbid:x');
    expect(db.register({...song('A', 'New title'), 'isrc': 'y'}), 'mbid:x');
    db.save(a, imported: true);
    expect(db.load().history.length, 1);
    db.logMix(a.mix(), 0);
    db.event(t, 'played30');
    expect(db.report(), contains('100%'));
    db.clear();
    expect(db.load().history, isEmpty);
  });
  test('LRC and word times', () {
    final lines = parseLyrics(
      '[offset:50]\n[00:02.50]<00:02.50>one <00:03.00>two\n[00:06][00:08]repeat',
    );
    expect(lines.length, 3);
    expect(lines.first.ms, 2450);
    expect(lines.first.words.last.$1, 2950);
    expect(parseLyrics('a\nb').length, 2);
  });
  test('DJ plan excludes recent and current songs', () {
    final songs = List.generate(
      9,
      (i) => {...song('a', 't$i'), 'path': 'p$i', 'energy': i / 10},
    );
    final q = planSet(songs, songs.first, 'Workout', {'p3'});
    expect(q.length, 5);
    expect(q.any((s) => ['p0', 'p3'].contains(s['path'])), false);
  });
  test('Conductor rejects arbitrary commands', () async {
    expect(
      () => validateTool({'tool': 'shell', 'query': 'run'}),
      throwsFormatException,
    );
    expect((await routeCommand('DJ workout', 'Rules'))['query'], 'Workout');
  });
}
