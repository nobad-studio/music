import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import 'agent.dart';

const schema = '''
CREATE TABLE config(k TEXT PRIMARY KEY,v TEXT NOT NULL);
CREATE TABLE tracks(track_id TEXT PRIMARY KEY,artist TEXT,title TEXT,metadata TEXT NOT NULL);
CREATE TABLE source_map(source TEXT,source_id TEXT,canonical_id TEXT REFERENCES tracks(track_id),PRIMARY KEY(source,source_id));
CREATE TABLE events(event_id TEXT PRIMARY KEY,track_id TEXT REFERENCES tracks(track_id),source TEXT,timestamp INTEGER,action TEXT,seconds_listened REAL,context TEXT);
CREATE INDEX by_time ON events(timestamp);
CREATE TABLE feedback(track_id TEXT PRIMARY KEY REFERENCES tracks(track_id),payload TEXT);
CREATE TABLE lyrics(track_id TEXT PRIMARY KEY,body TEXT,offset INTEGER DEFAULT 0,provider TEXT);
CREATE TABLE library(path TEXT PRIMARY KEY,track_id TEXT REFERENCES tracks(track_id),payload TEXT);
CREATE TABLE recommendations(batch TEXT,track_id TEXT,arm TEXT,score REAL,outcome TEXT,ts INTEGER,PRIMARY KEY(batch,track_id));
CREATE TABLE models(version INTEGER PRIMARY KEY,created INTEGER,parameters TEXT,metric REAL,status TEXT);
CREATE TABLE playlists(name TEXT,track_id TEXT,position INTEGER,PRIMARY KEY(name,track_id));
PRAGMA user_version=1;
''';

class Store {
  final Database db;
  Store(this.db) {
    db.execute(
      'PRAGMA foreign_keys=ON;PRAGMA busy_timeout=5000; PRAGMA secure_delete=ON;',
    );
    if (db.userVersion > 1) throw StateError('Newer library format');
    if (db.userVersion == 0) tx(() => db.execute(schema));
  }
  void tx(void Function() fn) {
    db.execute('BEGIN IMMEDIATE');
    try {
      fn();
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  String? get(String k) =>
      db.select('SELECT v FROM config WHERE k=?', [k]).firstOrNull?['v'];
  void put(String k, String v) =>
      db.execute('INSERT OR REPLACE INTO config VALUES(?,?)', [k, v]);

  Data? lyricsFor(Data track) {
    final key = register(track);
    return db.select(
      'SELECT body,offset,provider FROM lyrics WHERE track_id IN (?,?) ORDER BY track_id=? DESC LIMIT 1',
      [key, id(track), key],
    ).firstOrNull;
  }

  Data _lyricChange(
    Data track,
    String? text,
    int offset,
    String source,
    int edited,
  ) {
    final row = {
      'kind': 'lyrics',
      'key': id(track),
      'artist': track['artist'],
      'title': track['title'],
      'text': text,
      'offset': offset,
      'source': source,
      'edited': edited,
    };
    return {
      ...row,
      'revision': sha256.convert(utf8.encode(jsonEncode(row))).toString(),
    };
  }

  void saveLyrics(Data track, String? text, int offset, String source) {
    tx(() {
      final key = register(track);
      final current = lyricsFor(track);
      if ((text == null && current == null) ||
          (current?['body'] == text &&
              current?['offset'] == offset &&
              current?['provider'] == source)) {
        return;
      }
      final configKey = 'replica/lyrics/${id(track)}';
      final previous = jsonDecode(get(configKey) ?? '{}') as Data;
      final now = max(
        DateTime.now().millisecondsSinceEpoch,
        (previous['edited'] as int? ?? 0) + 1,
      );
      _applyLyrics(key, _lyricChange(track, text, offset, source, now));
    });
  }

  void _applyLyrics(String canonical, Data change) {
    final key = change['key'] as String;
    db.execute('DELETE FROM lyrics WHERE track_id IN (?,?)', [canonical, key]);
    if (change['text'] != null) {
      db.execute('INSERT INTO lyrics VALUES(?,?,?,?)', [
        canonical,
        change['text'],
        change['offset'],
        change['source'],
      ]);
    }
    put('replica/lyrics/$key', jsonEncode(change));
  }

  Iterable<Data> lyricChanges() sync* {
    final tracked = <String>{};
    for (final row in db.select(
      "SELECT v FROM config WHERE k LIKE 'replica/lyrics/%'",
    )) {
      final change = jsonDecode(row['v']) as Data;
      tracked.add(change['key']);
      yield change;
    }
    for (final row in db.select(
      'SELECT body,offset,provider,artist,title FROM lyrics JOIN tracks USING(track_id)',
    )) {
      if (tracked.add(id(row))) {
        yield _lyricChange(
          row,
          row['body'],
          row['offset'] ?? 0,
          row['provider'] ?? 'Cached lyrics',
          0,
        );
      }
    }
  }

  void mergeLyrics(Data change) {
    if (change['artist'] is! String ||
        change['title'] is! String ||
        change['key'] != id(change) ||
        change['edited'] is! int ||
        change['revision'] is! String ||
        change['source'] is! String ||
        change['offset'] is! int ||
        (change['text'] != null && change['text'] is! String)) {
      throw const FormatException('Invalid gateway lyrics');
    }
    tx(() {
      final previous =
          jsonDecode(get('replica/lyrics/${id(change)}') ?? '{}') as Data;
      final edited = previous['edited'] as int? ?? -1;
      if (change['edited'] < edited ||
          (change['edited'] == edited &&
              (change['revision'] as String).compareTo(previous['revision']) <=
                  0)) {
        return;
      }
      _applyLyrics(register(song(change['artist'], change['title'])), change);
    });
  }

  Agent load() {
    final a = Agent();
    a.sites.addAll(List<String>.from(jsonDecode(get('sites') ?? '[]')));
    a.explore = double.parse(get('explore') ?? '0.18');
    a.round = int.parse(get('round') ?? '0');
    for (final row in db.select(
      'SELECT metadata FROM tracks WHERE json_extract(metadata,\'\$.count\') IS NOT NULL',
    )) {
      final t = jsonDecode(row['metadata']);
      a.history[id(t)] = t;
    }
    for (final row in db.select('SELECT payload FROM feedback')) {
      final t = jsonDecode(row['payload']);
      if (t['source'] != 'synth') a.votes[id(t)] = t;
    }
    return a;
  }

  String register(Data t) {
    final source = t['source'] ?? 'local',
        sid = t['sourceId'] ?? t['path'] ?? id(t);
    final ids = <String>[
      if (t['mbid'] != null && t['mbid'] != '') 'mbid:${t['mbid']}',
      if (t['isrc'] != null && t['isrc'] != '') 'isrc:${t['isrc']}',
      id(t),
    ];
    final existing = db.select(
      'SELECT canonical_id FROM source_map WHERE source=? AND source_id=?',
      [source, sid],
    ).firstOrNull?['canonical_id'];
    String key = existing ?? ids.first;
    if (existing == null) {
      for (final alias in ids) {
        final match = db.select(
          "SELECT canonical_id FROM source_map WHERE source='alias' AND source_id=?",
          [alias],
        ).firstOrNull;
        if (match != null) {
          key = match['canonical_id'];
          break;
        }
      }
    }
    db.execute('INSERT OR IGNORE INTO tracks VALUES(?,?,?,?)', [
      key,
      t['artist'],
      t['title'],
      jsonEncode(t),
    ]);
    if (t['count'] != null) {
      db.execute('UPDATE tracks SET metadata=? WHERE track_id=?', [
        jsonEncode(t),
        key,
      ]);
    }
    for (final alias in ids) {
      db.execute('INSERT OR IGNORE INTO source_map VALUES(?,?,?)', [
        'alias',
        alias,
        key,
      ]);
    }
    db.execute('INSERT OR IGNORE INTO source_map VALUES(?,?,?)', [
      source,
      sid,
      key,
    ]);
    return key;
  }

  void save(Agent a, {bool imported = false}) => tx(() {
    put('round', a.round.toString());
    put('explore', a.explore.toString());
    put('sites', jsonEncode(a.sites.toList()));
    if (imported) {
      for (final t in a.history.values) {
        register(t);
      }
    }
    db.execute('DELETE FROM feedback');
    for (final t in a.votes.values) {
      db.execute('INSERT OR REPLACE INTO feedback VALUES(?,?)', [
        register(t),
        jsonEncode(t),
      ]);
    }
  });
  void event(
    Data t,
    String action, {
    double seconds = 0,
    String mode = 'Discover',
    String? playlist,
  }) {
    final key = register(t), now = DateTime.now();
    final uuid = base64Url.encode(
      List.generate(16, (_) => Random.secure().nextInt(256)),
    );
    db.execute('INSERT INTO events VALUES(?,?,?,?,?,?,?)', [
      uuid,
      key,
      t['source'] ?? 'local',
      now.millisecondsSinceEpoch,
      action,
      seconds,
      jsonEncode({
        'mode': mode,
        'hour': now.hour,
        'device': Platform.operatingSystem,
        'playlist': ?playlist,
      }),
    ]);
    if (playlist != null) return;
    db.execute(
      'UPDATE recommendations SET outcome=? WHERE track_id=? AND ts=(SELECT max(ts) FROM recommendations WHERE track_id=?)',
      [action, id(t), id(t)],
    );
  }

  /// Materialize the last observed rating per track after merging the event log.
  /// Timestamp and event ID give devices the same conflict resolution order.
  void mergeRemoteEvents(List<Data> events) {
    final affected = <String, Data>{};
    final changedLists = <(String, String)>{};
    for (final e in events) {
      final track = song(e['artist'], e['title']);
      final key = register(track);
      db.execute('INSERT OR IGNORE INTO events VALUES(?,?,?,?,?,?,?)', [
        e['event_id'],
        key,
        e['source'],
        e['timestamp'],
        e['action'],
        e['seconds_listened'],
        e['context'],
      ]);
      if (const {'playlistAdd', 'playlistRemove'}.contains(e['action'])) {
        final list = (jsonDecode(e['context']) as Map)['playlist'];
        if (list is String && validPlaylist(list)) {
          changedLists.add((key, list));
        }
      }
      if (const {'like', 'skip', 'undo'}.contains(e['action'])) {
        affected[key] = track;
      }
    }
    for (final (track, name) in changedLists) {
      final last = db.select(
        "SELECT action,timestamp FROM events WHERE track_id=? AND action IN ('playlistAdd','playlistRemove') AND json_valid(context) AND json_extract(context,'\$.playlist')=? ORDER BY timestamp DESC,event_id DESC LIMIT 1",
        [track, name],
      ).first;
      if (last['action'] == 'playlistAdd') {
        db.execute('INSERT OR REPLACE INTO playlists VALUES(?,?,?)', [
          name,
          track,
          last['timestamp'],
        ]);
      } else {
        db.execute('DELETE FROM playlists WHERE name=? AND track_id=?', [
          name,
          track,
        ]);
      }
    }
    for (final entry in affected.entries) {
      final latest = db.select(
        "SELECT action FROM events WHERE track_id=? AND action IN ('like','skip','undo') ORDER BY timestamp DESC,event_id DESC LIMIT 1",
        [entry.key],
      ).first;
      if (latest['action'] == 'undo') {
        db.execute('DELETE FROM feedback WHERE track_id=?', [entry.key]);
      } else {
        final existing = db.select(
          'SELECT payload FROM feedback WHERE track_id=?',
          [entry.key],
        ).firstOrNull;
        final track = existing == null
            ? entry.value
            : jsonDecode(existing['payload']) as Data;
        db.execute('INSERT OR REPLACE INTO feedback VALUES(?,?)', [
          entry.key,
          jsonEncode({...track, 'like': latest['action'] == 'like'}),
        ]);
      }
    }
  }

  void logMix(List<Data> tracks, int round) {
    final day = DateTime.now().millisecondsSinceEpoch ~/ 86400000;
    tx(() {
      for (final t in tracks) {
        db.execute(
          'INSERT OR IGNORE INTO recommendations VALUES(?,?,?,?,NULL,?)',
          [
            '$day-$round',
            id(t),
            t['arm'],
            t['score'],
            DateTime.now().millisecondsSinceEpoch,
          ],
        );
      }
    });
  }

  List<Data> local() => [
    for (final r in db.select('SELECT payload FROM library ORDER BY rowid'))
      jsonDecode(r['payload']),
  ];
  void add(Data t) => db.execute(
    'INSERT OR REPLACE INTO library VALUES(?,?,?)',
    [t['path'], register(t), jsonEncode(t)],
  );
  void clear() => tx(() {
    for (final table in [
      'playlists',
      'models',
      'recommendations',
      'library',
      'lyrics',
      'feedback',
      'events',
      'source_map',
      'tracks',
      'config',
    ]) {
      db.execute('DELETE FROM $table');
    }
  });
  static bool validPlaylist(String name) =>
      name.trim() == name &&
      name.isNotEmpty &&
      name.length <= 64 &&
      !name.contains(RegExp(r'[\r\n]'));
  void bookmark(Data t) => editPlaylist('Favorites', t, add: true);

  void editPlaylist(String name, Data track, {required bool add}) {
    if (!validPlaylist(name)) {
      throw const FormatException('Invalid playlist name');
    }
    tx(() => _editPlaylist(name, track, add));
  }

  void editPlaylistBatch(String name, List<Data> tracks) {
    if (!validPlaylist(name)) {
      throw const FormatException('Invalid playlist name');
    }
    tx(() {
      for (final track in tracks) {
        _editPlaylist(name, track, true);
      }
    });
  }

  void _editPlaylist(String name, Data track, bool add) {
    final key = register(track);
    event(track, add ? 'playlistAdd' : 'playlistRemove', playlist: name);
    if (add) {
      db.execute('INSERT OR REPLACE INTO playlists VALUES(?,?,?)', [
        name,
        key,
        DateTime.now().millisecondsSinceEpoch,
      ]);
    } else {
      db.execute('DELETE FROM playlists WHERE name=? AND track_id=?', [
        name,
        key,
      ]);
    }
  }

  List<String> playlistNames() => db
      .select(
        'SELECT DISTINCT name FROM playlists ORDER BY name COLLATE NOCASE',
      )
      .map((r) => r['name'] as String)
      .toList();
  List<Data> playlist(String name) => [
    for (final row in db.select(
      'SELECT artist,title FROM playlists JOIN tracks USING(track_id) WHERE name=? ORDER BY position,track_id',
      [name],
    ))
      song(row['artist'], row['title']),
  ];

  String report() {
    final since = DateTime.now()
        .subtract(const Duration(days: 7))
        .millisecondsSinceEpoch;
    final r = db.select(
      "SELECT count(*) n, sum(action='played30') wins FROM events WHERE source<>'synth' AND timestamp>=? AND action IN ('played30','earlySkip')",
      [since],
    ).first;
    final n = r['n'] as int;
    final top = db.select(
      "SELECT artist,count(*) n FROM events JOIN tracks USING(track_id) WHERE source<>'synth' AND timestamp>=? AND action IN ('like','played30') GROUP BY artist ORDER BY n DESC LIMIT 4",
      [since],
    );
    final rated = db.select(
      "SELECT count(*) n FROM recommendations WHERE ts>=? AND outcome IS NOT NULL",
      [since],
    ).first['n'];
    return '${n == 0 ? 'No resolved plays yet' : '${(100 * r['wins'] / n).round()}% reached 30 seconds · $n resolved plays'}\n$rated recommendations with feedback\n${top.map((r) => r['artist']).join(' · ')}';
  }
}

Agent browserSnapshot(String path) {
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    db.execute('PRAGMA trusted_schema=OFF; PRAGMA query_only=ON;');
    final a = Agent();
    for (final row in db.select(
      "SELECT url,title FROM urls WHERE url LIKE 'https://%' AND (url LIKE '%youtube.com/%' OR url LIKE '%spotify.com/%' OR url LIKE '%soundcloud.com/%' OR url LIKE '%music.apple.com/%' OR url LIKE '%bandcamp.com/%' OR url LIKE '%jiosaavn.com/%' OR url LIKE '%music.amazon.com/%')",
    )) {
      a.ingest(
        jsonEncode([
          {'url': row['url'], 'title': row['title']},
        ]),
      );
    }
    return a;
  } finally {
    db.close();
  }
}
