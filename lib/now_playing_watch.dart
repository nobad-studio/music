import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'agent.dart';

/// Apps whose playback counts as listening: browsers and music players.
/// Matched against the Windows media session's app id.
const _listenApps = [
  'chrome',
  'msedge',
  'brave',
  'firefox',
  '308046b0af4a39cb', // Firefox's app id
  'opera',
  'vivaldi',
  'arc',
  'spotify',
  'applemusic',
  'youtube',
  'deezer',
  'tidal',
  'amazonmusic',
];

/// Turns a browser tab's media info into artist and title. YouTube often
/// reports the channel as artist and "Artist - Song (Official Video)" as
/// title; both shapes are handled. Returns null for things that are not songs.
(String, String)? cleanNowPlaying(String artist, String title) {
  var a = artist.trim().replaceFirst(RegExp(r'\s*-\s*Topic$'), '');
  var t = title
      .trim()
      .replaceAll(
        RegExp(
          r'\s*[\[(](official|lyric|lyrics|audio|music video|video song|full|visuali[sz]er|hd|4k|live)[^\])]*[\])]',
          caseSensitive: false,
        ),
        '',
      )
      .replaceFirst(RegExp(r'\s*\|.*$'), '')
      .trim();
  final parts = t.split(RegExp(r'\s+[-–—]\s+'));
  if (parts.length >= 2) {
    // "Artist - Song" in the title wins over a channel name.
    a = parts.first.trim();
    t = parts.sublist(1).join(' - ').trim();
  }
  a = a.replaceFirst(RegExp(r'VEVO$', caseSensitive: false), '').trim();
  if (a.isEmpty || t.isEmpty || clean(a).isEmpty || clean(t).isEmpty) {
    return null;
  }
  if (t.length > 120 || a.length > 80) return null;
  return (a, t);
}

/// Watches what browsers and music apps play on Windows and reports each
/// song once it has played for about 30 seconds.
class NowPlayingWatch {
  static const _channel = MethodChannel('aura/sessions');
  final void Function(Data song, String app) onListen;
  Timer? _timer;
  String? _current;
  DateTime? _since;
  final _logged = <String>{};

  NowPlayingWatch(this.onListen);

  static bool get supported => Platform.isWindows;

  void start() {
    if (!supported || _timer != null) return;
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _poll());
    _poll();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _poll() async {
    List? items;
    try {
      items = await _channel.invokeMethod<List>('playing');
    } catch (_) {
      return;
    }
    Map? pick;
    for (final i in items ?? const []) {
      if (i is! Map) continue;
      final app = '${i['app']}'.toLowerCase();
      if (app.contains('nobad')) continue;
      if (_listenApps.any(app.contains)) {
        pick = i;
        break;
      }
    }
    if (pick == null) {
      _current = null;
      return;
    }
    final found = cleanNowPlaying('${pick['artist']}', '${pick['title']}');
    if (found == null) return;
    final key = '${found.$1}|${found.$2}'.toLowerCase();
    if (key != _current) {
      _current = key;
      _since = DateTime.now();
      return;
    }
    if (DateTime.now().difference(_since!) >= const Duration(seconds: 28) &&
        _logged.add('$key|${_since!.millisecondsSinceEpoch}')) {
      onListen({
        ...song(found.$1, found.$2),
        if ('${pick['album']}'.isNotEmpty) 'album': pick['album'],
      }, '${pick['app']}');
    }
  }
}
