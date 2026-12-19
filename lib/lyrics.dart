import 'dart:convert';
import 'dart:io';

import 'agent.dart';
import 'services.dart';
import 'discovery.dart' show fetchJson;

class Line {
  final int ms;
  final String text;
  final List<(int, String)> words;
  Line(this.ms, this.text, this.words);
}

final _stamp = RegExp(r'\[(\d+):(\d{2})(?:[.:](\d{1,3}))?\]');
final _word = RegExp(r'<(\d+):(\d{2})(?:[.:](\d{1,3}))?>([^<]*)');
int _time(Match m) =>
    int.parse(m[1]!) * 60000 +
    int.parse(m[2]!) * 1000 +
    int.parse((m[3] ?? '').padRight(3, '0'));
List<Line> parseLyrics(String body) {
  final lines = <Line>[];
  final offset =
      int.tryParse(
        RegExp(r'\[offset:([+-]?\d+)\]').firstMatch(body)?[1] ?? '',
      ) ??
      0;
  for (final raw in const LineSplitter().convert(body)) {
    final times = _stamp.allMatches(raw);
    if (times.isEmpty) {
      if (raw.trim().isNotEmpty && !RegExp(r'^\[\w+:').hasMatch(raw)) {
        lines.add(Line(-1, raw, []));
      }
      continue;
    }
    final text = raw.replaceAll(_stamp, '').trim();
    final words = [
      for (final w in _word.allMatches(text)) (_time(w) - offset, w[4]!),
    ];
    for (final m in times) {
      lines.add(
        Line(
          _time(m) - offset,
          words.isEmpty ? text : words.map((w) => w.$2).join(),
          words,
        ),
      );
    }
  }
  if (lines.any((l) => l.ms >= 0)) {
    lines.removeWhere((l) => l.ms == -1);
    lines.sort((a, b) => a.ms.compareTo(b.ms));
  }
  return lines;
}

Future<String?> sidecar(String path) async {
  final f = File(path.replaceFirst(RegExp(r'\.[^.]+$'), '.lrc'));
  if (await f.exists() && await f.length() < 2000000) return f.readAsString();
  return null;
}

Future<String> fetchText(Data t, int seconds) async {
  final r = await getData(
    Uri.https('lrclib.net', '/api/get', {
      'artist_name': t['artist'],
      'track_name': t['title'],
      'duration': '$seconds',
    }),
    headers: {'User-Agent': 'NOBAD Music/1.0 (personal music player)'},
  );
  if (clean(r['artistName']) != clean(t['artist']) ||
      clean(r['trackName']) != clean(t['title']) ||
      ((r['duration'] as num) - seconds).abs() > 3) {
    throw StateError('Edition mismatch');
  }
  return r['syncedLyrics'] ?? r['plainLyrics'] ?? '';
}

String _norm(String s) => clean(
  s
      .replaceAll(
        RegExp(
          r'\s*[\(\[][^)\]]*(feat|ft\.|with|remaster|live|version|edit|from|mix|prod)[^)\]]*[\)\]]',
          caseSensitive: false,
        ),
        '',
      )
      .replaceAll(
        RegExp(
          r'\s+-\s+.*(remaster|version|edit|live|mix|mono|stereo).*$',
          caseSensitive: false,
        ),
        '',
      ),
);

String _mainArtist(String a) => a
    .split(
      RegExp(
        r'\s*(,|&| x | feat\.?| ft\.?| and | with )\s*',
        caseSensitive: false,
      ),
    )
    .first
    .trim();

/// Online lookups stay off under `flutter test`.
final lyricsOnline = !Platform.environment.containsKey('FLUTTER_TEST');

/// Spreads plain lyrics over the song so they scroll and fill as it plays.
/// Longer lines get more time; blank lines between verses become short
/// pauses. The intro and outro are left unsung.
String autoTime(String plain, int ms) {
  final rows = const LineSplitter().convert(plain.trim());
  final sung = rows.where((r) => r.trim().isNotEmpty).length;
  if (sung == 0) return plain;
  final total = ms > 0 ? ms : sung * 3600;
  final start = (total * .07).clamp(3000, 16000).toInt();
  final end = (total * .95).toInt();
  double weight(String r) =>
      r.trim().isEmpty ? 9 : 6 + r.trim().length.toDouble();
  final sum = rows.fold<double>(0, (a, r) => a + weight(r));
  final out = StringBuffer();
  var at = start.toDouble();
  for (final r in rows) {
    if (r.trim().isNotEmpty) {
      final t = at.round();
      final mm = (t ~/ 60000).toString().padLeft(2, '0');
      final ss = ((t % 60000) / 1000).toStringAsFixed(2).padLeft(5, '0');
      out.writeln('[$mm:$ss]${r.trim()}');
    }
    at += weight(r) / sum * (end - start);
  }
  return out.toString();
}

/// Finds lyrics for any song on LRCLIB. Returns the LRC body and where it
/// came from, or null. Synced lyrics win; plain lyrics are auto-timed.
Future<(String, String)?> findLyrics(Data t, int seconds) async {
  final artist = '${t['artist'] ?? ''}', title = '${t['title'] ?? ''}';
  if (artist.isEmpty || title.isEmpty) return null;
  final candidates = <Map>[];
  if (seconds > 0) {
    try {
      final r = await fetchJson(
        Uri.https('lrclib.net', '/api/get', {
          'artist_name': artist,
          'track_name': title,
          'duration': '$seconds',
        }),
      );
      if (r is Map) candidates.add(r);
    } catch (_) {}
  }
  if (!candidates.any((c) => c['syncedLyrics'] is String)) {
    for (final q in [
      {'track_name': _norm(title), 'artist_name': _mainArtist(artist)},
      {'q': '${_mainArtist(artist)} ${_norm(title)}'},
    ]) {
      try {
        final r = await fetchJson(Uri.https('lrclib.net', '/api/search', q));
        if (r is List) candidates.addAll(r.whereType<Map>().take(20));
      } catch (_) {}
      if (candidates.any((c) => c['syncedLyrics'] is String)) break;
    }
  }
  final wantTitle = _norm(title), wantArtist = clean(_mainArtist(artist));
  double score(Map c) {
    final ct = _norm('${c['trackName'] ?? ''}');
    final ca = clean('${c['artistName'] ?? ''}');
    if (c['instrumental'] == true) return -1;
    var s = 0.0;
    if (ct == wantTitle) {
      s += 4;
    } else if (ct.contains(wantTitle) || wantTitle.contains(ct)) {
      s += 2;
    } else {
      return -1;
    }
    if (ca.contains(wantArtist) || wantArtist.contains(ca)) {
      s += 3;
    } else {
      s -= 2;
    }
    final d = c['duration'];
    if (seconds > 0 && d is num) {
      final diff = (d - seconds).abs();
      if (diff > 12) return -1;
      s += diff <= 2 ? 2 : 1;
    }
    if (c['syncedLyrics'] is String) s += 3;
    return s;
  }

  candidates.sort((a, b) => score(b).compareTo(score(a)));
  final best = candidates.where((c) => score(c) > 2).firstOrNull;
  if (best == null) return null;
  final synced = best['syncedLyrics'];
  if (synced is String && synced.trim().isNotEmpty) return (synced, 'LRCLIB');
  final plain = best['plainLyrics'];
  if (plain is String && plain.trim().isNotEmpty) {
    final d = best['duration'] is num
        ? (best['duration'] as num) * 1000
        : seconds * 1000;
    return (autoTime(plain, d.round()), 'LRCLIB, auto-timed');
  }
  return null;
}
