import 'dart:convert';
import 'dart:math';

import 'evolution.dart' show predict;
import 'listening_context.dart';

typedef Data = Map<String, dynamic>;
String clean(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')
    .trim();
String titleKey(String text) => clean(
  text.replaceAll(
    RegExp(
      r'[\[(](?:official(?: music)?(?: video| audio)?|hd|lyrics?|audio|music video)[\])]',
      caseSensitive: false,
    ),
    '',
  ),
);
String id(Data t) => '${clean(t["artist"])}|${titleKey(t["title"])}';
Data song(String artist, String title, [String genre = '', String tags = '']) =>
    {
      'artist': artist.trim(),
      'title': title.trim(),
      'genre': genre,
      'tags': tags,
    };

class Agent {
  ListeningContext? listeningContext;
  final Map<String, Data> history = {}, votes = {}, web = {};
  final sites = <String>{};
  int round = 0;
  double explore = .18;
  Data model = {};
  final skipped = <String, int>{};
  Data save() => {
    'history': history,
    'votes': votes,
    'sites': sites.toList(),
    'round': round,
    'explore': explore,
  };
  Agent([Data? d]) {
    if (d == null) return;
    history.addAll(Map<String, Data>.from(d['history']));
    votes.addAll(Map<String, Data>.from(d['votes']));
    sites.addAll(List<String>.from(d['sites']));
    round = d['round'];
    explore = d['explore'];
  }
  void ingest(String raw) {
    final data = jsonDecode(raw);
    final rows = data is List
        ? data
        : data['Browser History'] ?? data['tracks'] ?? data['history'] ?? [];
    for (final r in rows) {
      if (r is! Data) continue;
      var a =
          r['artistName'] ??
          r['master_metadata_album_artist_name'] ??
          r['artist'];
      var t = r['trackName'] ?? r['master_metadata_track_name'] ?? r['title'];
      if (r['url'] != null || r['titleUrl'] != null) {
        final u = Uri.tryParse((r['url'] ?? r['titleUrl']).toString());
        if (u == null) continue;
        final host = u.host.replaceFirst(RegExp(r'^www\.'), '');
        if (!{
              'youtube.com',
              'music.youtube.com',
              'm.youtube.com',
              'open.spotify.com',
              'soundcloud.com',
              'music.apple.com',
              'bandcamp.com',
              'jiosaavn.com',
              'music.amazon.com',
            }.contains(host) &&
            !host.endsWith('.bandcamp.com')) {
          continue;
        }
        sites.add(host);
        if (t is! String) continue;
        if (host == 'open.spotify.com' && u.path.contains('/track/')) {
          final parts = t.split(RegExp(r'\s+(?:•|[-–]|by)\s+'));
          if (parts.length < 2 || parts[1] == 'Spotify') continue;
          t = parts.first;
          a = parts[1];
        } else if (host.endsWith('youtube.com') && u.path == '/watch') {
          final sub = r['subtitles'];
          final channel = sub is List && sub.isNotEmpty && sub.first is Map
              ? sub.first['name']?.toString() ?? ''
              : '';
          if (host != 'music.youtube.com' &&
              !channel.endsWith(' - Topic') &&
              !RegExp(
                r'official (music )?(video|audio)|lyrics?|video song|full (song|video)|visuali[sz]er|\(audio\)',
                caseSensitive: false,
              ).hasMatch(t)) {
            continue;
          }
          final parts = t
              .replaceFirst(RegExp(r'^Watched '), '')
              .replaceFirst(RegExp(r' - YouTube( Music)?$'), '')
              .replaceAll(
                RegExp(
                  r'[\[(](official|lyric|audio|music video|video song|full|visuali[sz]er|hd|4k)[^\])]*[\])]',
                  caseSensitive: false,
                ),
                '',
              )
              .split(RegExp(r'\s+[-–—]\s+'));
          a = parts.length > 1
              ? parts.removeAt(0)
              : channel.replaceFirst(' - Topic', '');
          t = parts.join(' - ');
        } else if (songPage(host, u.path, t) case (final artist, final title)) {
          a = artist;
          t = title;
        } else {
          // Not a song page: profiles, home pages and searches are ignored.
          continue;
        }
      } else if (r['artistName'] != null ||
          r['master_metadata_album_artist_name'] != null) {
        sites.add('Spotify export');
      }
      final ms = r['msPlayed'] ?? r['ms_played'];
      if (ms is num && ms < 30000) continue;
      if (a is! String ||
          t is! String ||
          clean(a).isEmpty ||
          clean(t).isEmpty) {
        continue;
      }
      final s = song(a, t, r['genre']?.toString() ?? ''), k = id(s);
      final date =
          DateTime.tryParse((r['ts'] ?? r['time'] ?? r['endTime']).toString())
              ?.millisecondsSinceEpoch ??
          0;
      history[k] = {
        ...s,
        for (final key in ['mbid', 'isrc', 'sourceId'])
          if (r[key] is String) key: r[key],
        if (r['spotify_track_uri'] is String)
          'sourceId': r['spotify_track_uri'],
        if (r['spotify_track_uri'] is String) 'source': 'spotify-export',
        'count': (history[k]?['count'] ?? 0) + 1,
        'date': max<int>(date, history[k]?['date'] ?? 0),
      };
    }
  }

  void merge(Agent batch) {
    sites.addAll(batch.sites);
    batch.history.forEach((k, s) {
      final old = history[k];
      history[k] = {
        ...s,
        'count': max<int>(s['count'], old?['count'] ?? 0),
        'date': max<int>(s['date'], old?['date'] ?? 0),
      };
    });
  }

  static const strategies = ['Artist', 'Style', 'Explore'];
  final weights = <String, double>{};
  final results = <String, List<int>>{};
  Iterable<String> features(Data t) sync* {
    yield 'a:${clean(t['artist'])}';
    if (t['genre'] != '') yield 'g:${clean(t['genre'])}';
    if (t['tags'] != '') {
      for (final v in t['tags'].split(' ')) {
        yield 't:$v';
      }
    }
  }

  void learn() {
    weights.clear();
    skipped.clear();
    for (final arm in strategies) {
      results[arm] = [0, 0];
    }
    void update(Data t, double signal) {
      for (final f in features(t)) {
        weights[f] =
            (weights[f] ?? 0) + signal * (f.startsWith('a:') ? 1 : .32);
      }
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    for (final t in history.values) {
      final age = t['date'] == 0 ? 90 : max(0, now - t['date']) / 86400000;
      update(t, log(1 + t['count']) * (.3 + .7 * exp(-age / 120)));
    }
    for (final t in votes.values) {
      update(t, t['like'] ? 3 : -3);
      if (!t['like']) {
        skipped.update(clean(t['artist']), (v) => v + 1, ifAbsent: () => 1);
      }
      final record = results[t['arm']];
      if (record != null) {
        record[t['like'] ? 0 : 1]++;
      }
    }
  }

  double priority(String arm) {
    final r = results[arm]!, n = r[0] + r[1];
    return (1 + r[0]) / (2 + n) +
        explore * sqrt(log(votes.length + 2) / (1 + n));
  }

  List<String> plan() {
    learn();
    final terms = <String, double>{};
    for (final t in [...history.values, ...votes.values]) {
      final artist = t['artist'], genre = t['genre'];
      terms[artist] = (weights['a:${clean(artist)}'] ?? 0) * priority('Artist');
      if (genre != '') {
        terms[genre] = (weights['g:${clean(genre)}'] ?? 0) * priority('Style');
      }
    }
    return (terms.keys.where((s) => terms[s]! > 0).toList()
          ..sort((a, b) => terms[b]!.compareTo(terms[a]!)))
        .take(3)
        .toList();
  }

  List<Data> mix() {
    learn();
    final rng = Random(
      round + DateTime.now().toUtc().millisecondsSinceEpoch ~/ 86400000,
    );
    final list = <Data>[];
    for (final e in web.entries) {
      if (history.containsKey(e.key) || votes.containsKey(e.key)) continue;
      final t = e.value, f = features(t).toList();
      if ((skipped[clean(t['artist'])] ?? 0) >= 2 ||
          RegExp(
            r'\b(nightcore|8d audio|low quality)\b',
            caseSensitive: false,
          ).hasMatch(t['title'])) {
        continue;
      }
      final artist = weights[f.first] ?? 0;
      final style = f.skip(1).fold<double>(0, (a, k) => a + (weights[k] ?? 0));
      final arm = artist > 0
          ? 'Artist'
          : style > 0
          ? 'Style'
          : 'Explore';
      final score =
          priority(arm) +
          (listeningContext?.score(t) ?? 0) +
          (predict(model, t, DateTime.now().hour) - .5) * 1.4 +
          (.85 - explore * .65) * (atan(artist) + atan(style) * .65) +
          rng.nextDouble() * (.15 + explore * 1.8) +
          (web.containsKey(e.key) ? 0.28 : 0);
      final contextual = (listeningContext?.score(t) ?? 0) > .2;
      final why = contextual
          ? 'Fits recent ${listeningContext!.name} listening at this hour.'
          : switch (arm) {
              'Artist' => 'You have liked or played ${t['artist']}.',
              'Style' => 'Matches your ${t['genre']} or related tags.',
              'Explore' => 'An unfamiliar artist or style to broaden your mix.',
              _ => '',
            };
      list.add({...t, 'arm': arm, 'score': score, 'why': why});
    }
    list.sort((a, b) => b['score'].compareTo(a['score']));
    final artists = <String>{}, later = <Data>[];
    list.removeWhere((t) {
      if (artists.add(clean(t['artist']))) return false;
      later.add(t);
      return true;
    });
    list.addAll(later);
    final r = results['Explore']!;
    final quota = .15 + .05 * (1 + r[0]) / (2 + r[0] + r[1]);
    final fresh = list.where((v) => v['arm'] == 'Explore').toList();
    final known = list.where((v) => v['arm'] != 'Explore').toList();
    if (fresh.isEmpty || known.isEmpty) return list;
    final out = <Data>[];
    while (known.isNotEmpty && fresh.isNotEmpty) {
      out.add(
        ((out.length + 1) * quota).floor() > (out.length * quota).floor()
            ? fresh.removeAt(0)
            : known.removeAt(0),
      );
    }
    return out
      ..addAll(known)
      ..addAll(fresh);
  }
}

/// Reads artist and title from a song page's address and tab title on
/// Apple Music, SoundCloud, Bandcamp and JioSaavn. Null for any other page.
(String, String)? songPage(String host, String path, String title) {
  final segs = path.split('/').where((x) => x.isNotEmpty).toList();
  String tidy(String x) => x.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (host == 'music.apple.com' && segs.contains('song')) {
    // "Title by Artist on Apple Music" or "Title - Song by Artist - Apple Music"
    final m = RegExp(
      r'^(.+?)(?:\s+-\s+Song)?\s+by\s+(.+?)(?:\s+(?:on|-)\s+Apple Music)?$',
    ).firstMatch(title);
    return m == null ? null : (tidy(m[2]!), tidy(m[1]!));
  }
  if (host == 'soundcloud.com' &&
      segs.length == 2 &&
      !const {
        'discover',
        'search',
        'you',
        'stream',
        'upload',
      }.contains(segs[0])) {
    // "Stream Title by Artist | Listen online for free on SoundCloud"
    final m = RegExp(r'^(?:Stream\s+)?(.+?)\s+by\s+(.+?)\s*\|')
        .firstMatch(title);
    return m == null ? null : (tidy(m[2]!), tidy(m[1]!));
  }
  if (host.endsWith('bandcamp.com') && segs.length == 2 && segs[0] == 'track') {
    // "Title | Artist"
    final parts = title.split(' | ');
    return parts.length >= 2 ? (tidy(parts[1]), tidy(parts[0])) : null;
  }
  if (host == 'jiosaavn.com' && segs.isNotEmpty && segs[0] == 'song') {
    // "Title - Song Download from Album @ JioSaavn" carries no artist; the
    // album stands in so the play is still counted.
    final m = RegExp(r'^(.+?)\s+-\s+Song Download from (.+?)\s+@')
        .firstMatch(title);
    return m == null ? null : (tidy(m[2]!), tidy(m[1]!));
  }
  return null;
}
