import 'dart:convert';
import 'dart:io';

import 'agent.dart';
import 'services.dart';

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
