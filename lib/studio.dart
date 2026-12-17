import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show ScrollDirection;

import 'dart:async';

import 'package:flutter/services.dart';

import 'dart:io';
import 'dart:math';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

import 'agent.dart';
import 'android_audio.dart';
import 'lyrics.dart';
import 'lyric_calibration.dart';
import 'musicbrainz.dart';
import 'store.dart';

import 'package:flutter/foundation.dart' show compute;

import 'glass.dart';
import 'live_cover.dart';
import 'tags.dart';

part 'deck.dart';
part 'immersive.dart';

String? preparedStem(Data track, String kind) {
  final saved = track[kind == 'vocals' ? 'stemVocals' : 'stemBacking'];
  if (saved is String && File(saved).existsSync()) return saved;
  final path = track['path'];
  if (path is! String) return null;
  final file = File(path);
  final name = file.uri.pathSegments.last.replaceFirst(RegExp(r'\.[^.]+$'), '');
  final candidate = '${file.parent.path}/stems/htdemucs/$name/$kind.wav';
  return File(candidate).existsSync() ? candidate : null;
}

Future<String> storeAndroidAudio(XFile source, Directory support) async {
  final name = source.name.split(RegExp(r'[/\\]')).last;
  if (name.isEmpty || name == '.' || name == '..') {
    throw const FormatException('Invalid audio filename');
  }
  final temporary = await support.createTemp('audio-import-');
  try {
    final staged = File('${temporary.path}/audio');
    await source.saveTo(staged.path);
    final digest = await sha256.bind(staged.openRead()).first;
    final legacy = File('${support.path}/$name');
    if (await legacy.exists() &&
        await sha256.bind(legacy.openRead()).first == digest) {
      return legacy.path;
    }
    final folder = Directory('${support.path}/audio/$digest');
    await folder.create(recursive: true);
    final destination = File('${folder.path}/$name');
    if (!await destination.exists()) await staged.rename(destination.path);
    return destination.path;
  } finally {
    await temporary.delete(recursive: true);
  }
}

const modes = [
  'Discovery',
  'Focus',
  'Workout',
  'Road Trip',
  'Party',
  'Sleep',
  'Throwback',
];
List<Data> planSet(
  List<Data> pool,
  Data? current,
  String mode,
  Set<String> recent,
) {
  final remaining = pool
      .where(
        (t) => t['path'] != current?['path'] && !recent.contains(t['path']),
      )
      .toList();
  final arc = switch (mode) {
    'Sleep' => [.35, .3, .25, .2, .1],
    'Workout' || 'Party' => [.55, .75, .9, 1.0, .65],
    'Focus' => [.3, .42, .45, .39, .33],
    'Road Trip' => [.48, .6, .76, .69, .54],
    'Throwback' => [.32, .51, .71, .59, .38],
    _ => [.4, .6, .8, .95, .45],
  };
  final queue = <Data>[];
  Data? prev = current;
  for (final level in arc) {
    if (remaining.isEmpty) break;
    double cost(Data t) {
      final bpm = t['bpm'] ?? 100;
      final delta = (bpm - (prev?['bpm'] ?? bpm)).abs();
      final key = t['camelot']?.toString(), last = prev?['camelot']?.toString();
      var penalty = 0.0;
      if (mode == 'Throwback') {
        final year = int.tryParse(
          (t['year'] ?? '').toString().split('-').first,
        );
        if (year != null) penalty += (year - 1995).clamp(-20, 30) * .012;
      }
      if (mode == 'Focus' && t['embedded'] != null) penalty += .4;
      if (key != null && last != null && key != last) {
        final d =
            ((int.tryParse(key.substring(0, key.length - 1)) ?? 0) -
                    (int.tryParse(last.substring(0, last.length - 1)) ?? 0))
                .abs();
        if (d > 1 && d != 11) penalty = .22;
      }
      final deep = prev?['clap'] is List && t['clap'] is List;
      final field = deep ? 'clap' : 'embedding';
      final x = prev?[field], y = t[field];
      if (x is List &&
          y is List &&
          x.length == y.length &&
          x.isNotEmpty &&
          x.length <= 2048) {
        double dot = 0;
        for (int i = 0; i < x.length; i++) {
          dot += (x[i] as num) * (y[i] as num);
        }
        penalty += (1 - dot) * .6;
      }
      return ((t['energy'] ?? .5) - level).abs() +
          min(1, delta / 60) * .3 +
          penalty +
          (prev?['artist'] == t['artist'] ? .2 : 0);
    }

    remaining.sort((a, b) => cost(a).compareTo(cost(b)));
    prev = remaining.removeAt(0);
    queue.add(prev);
  }
  return queue;
}

class Studio extends StatefulWidget {
  final Store? store;
  final void Function(Data, bool) rate;
  final Agent agent;
  final ValueNotifier<int> playback;
  final VoidCallback collapse;
  const Studio(
    this.store,
    this.rate,
    this.agent,
    this.playback,
    this.collapse, {
    super.key,
  });
  @override
  State<Studio> createState() => StudioState();
}

class StudioState extends State<Studio> {
  static const media = MethodChannel('aura/media');
  @override
  void initState() {
    super.initState();
    final background = AndroidAudio.instance;
    if (background != null) {
      background.resume = () async {
        if (mounted && deck?.state.playing != true) await toggle();
      };
      background.suspend = () async {
        if (mounted && deck?.state.playing == true) await toggle();
      };
      background.next = skip;
      background.previous = () async => previous();
      background.seekTo = (d) async => deck?.seek(d);
      background.stopSession = () async {
        stop();
        changed();
      };
      background.playTrack = (track) => play(track);
      background.library = () => songs;
      background.carLibraryEnabled = () => store?.get('carLibrary') == 'true';
    }
    media.setMethodCallHandler((call) async {
      if (!mounted) return;
      switch (call.method) {
        case 'previous':
          previous();
          break;
        case 'next':
          skip();
          break;
        case 'toggle':
          await toggle();
          break;
        case 'play':
          if (deck?.state.playing != true) await toggle();
          break;
        case 'pause':
          if (deck?.state.playing == true) await toggle();
          break;
        case 'seek':
          await deck?.seek(Duration(milliseconds: call.arguments as int));
          break;
      }
    });
  }

  Object? _desktopMediaSignature;
  Object? _widgetMediaSignature;
  static const androidWidget = MethodChannel('aura/widget');
  static const desktop = MethodChannel('aura/desktop');

  void publish() {
    final track = now;
    if (track == null) return;
    final playing = deck?.state.playing ?? false;
    final signature = (track['title'], track['artist'], playing);
    if (Platform.isWindows && _desktopMediaSignature != signature) {
      _desktopMediaSignature = signature;
      unawaited(
        desktop
            .invokeMethod<void>('updateMedia', {
              'title': track['title'],
              'artist': track['artist'],
              'playing': playing,
            })
            .catchError((Object _) {}),
      );
    }
    if (Platform.isAndroid && _widgetMediaSignature != signature) {
      _widgetMediaSignature = signature;
      unawaited(
        androidWidget
            .invokeMethod<void>('update', {
              'title': track['title'],
              'artist': track['artist'],
              'playing': playing,
            })
            .catchError((Object _) {}),
      );
    }
    AndroidAudio.instance?.update(
      track,
      Duration(milliseconds: position),
      Duration(milliseconds: duration),
      deck?.state.playing ?? false,
      deck?.state.rate ?? 1,
      queue,
    );
  }

  late List<Data> songs = widget.store?.local() ?? [];
  void refreshSyncedLibrary() {
    final known = songs.map((track) => track['path']).toSet();
    songs.addAll(
      (store?.local() ?? []).where((track) => known.add(track['path'])),
    );
    resetPlan();
    if (now != null) unawaited(getLyrics(false));
    changed();
  }

  Data? now;
  Player? deck, old;
  Timer? clock, sleep;
  final recent = <String>{};
  String mode = 'Discovery', note = '', body = '', provider = '';
  int position = 0, duration = 0, offset = 0, revision = 0;
  bool hit = false, auto = true, loading = false;
  double gain = 65, speed = 1;
  int requestId = 0;
  bool repeat = false, shuffle = false, beatSync = true;
  int crossfade = 4;
  String host = 'Silent';
  Future<void> announce(Data t) async {
    if (host == 'Silent' || gain == 0) return;
    final title = "${t['title']} by ${t['artist']}";
    final detail = [
      if (t['album'] != null) "from ${t['album']}",
      if (t['year'] != null) "released in ${t['year']}",
      if (t['bpm'] != null) "at ${t['bpm']} beats per minute",
    ].join(', ');
    try {
      await const MethodChannel('aura/host').invokeMethod<void>(
        'announce',
        host == 'Radio' ? 'Up next, $title. $detail' : title,
      );
    } catch (_) {
      tell('No local voice available.');
    }
  }

  String eq = 'Flat';
  final previousSongs = <Data>[];
  final order = <String>[];
  Data? get selection => now ?? songs.firstOrNull;
  List<Data> get previewQueue => now == null ? songs.take(5).toList() : queue;
  void changed() {
    if (mounted) {
      setState(() {});
      widget.playback.value++;
    }
  }

  void volume(double v) {
    gain = v;
    deck?.setVolume(v);
    changed();
  }

  void toggleRepeat() {
    repeat = !repeat;
    changed();
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    order.clear();
    if (shuffle) {
      order.addAll(songs.map(id).toList()..shuffle());
    }
    changed();
  }

  void favorite() {
    final t = now;
    if (t == null) return;
    if (widget.agent.votes[id(t)]?['like'] == true) {
      widget.agent.votes.remove(id(t));
      store?.event(t, 'undo');
      store?.save(widget.agent);
    } else {
      widget.rate(t, true);
    }
    changed();
  }

  Future<void> toggle() async {
    if (now == null) {
      final track = selection;
      if (track != null) await play(track);
      return;
    }
    if (deck!.state.completed) {
      await deck!.seek(Duration.zero);
    }
    if (old != null) {
      final outgoing = old;
      old = null;
      await endStems();
      await outgoing!.dispose();
      loading = false;
      await deck!.setVolume(gain);
    }
    await deck!.playOrPause();
    changed();
  }

  Future<void> seekFraction(double fraction) async {
    if (now == null) {
      final track = selection;
      if (track != null) await play(track);
    }
    final total = max(duration, deck?.state.duration.inMilliseconds ?? 0);
    if (total > 0) {
      if (old != null) {
        final outgoing = old;
        old = null;
        await endStems();
        await outgoing?.dispose();
        await deck?.setVolume(gain);
      }
      await deck?.seek(Duration(milliseconds: (total * fraction).round()));
    }
  }

  Future<void> skip() async {
    if (loading && old != null) {
      final outgoing = old;
      old = null;
      await endStems();
      await outgoing?.dispose();
      loading = false;
      deck?.setVolume(gain);
    }
    final q = previewQueue;
    if (q.isNotEmpty) {
      await play(q.first);
    } else if (now != null) {
      deck?.seek(Duration.zero);
    }
  }

  void previous() {
    if (previousSongs.isNotEmpty) {
      play(previousSongs.removeLast(), back: true);
    } else if (now != null) {
      deck?.seek(Duration.zero);
    }
  }

  static const filters = {
    'Flat': '',
    'Warm': 'lavfi=[bass=g=4:f=130,treble=g=-1.5]',
    'Vocal': 'lavfi=[equalizer=f=2500:t=q:w=1:g=3]',
    'Bright': 'lavfi=[treble=g=3:f=5500]',
    'Deep bass': 'lavfi=[bass=g=6:f=90,alimiter=limit=0.96]',
  };
  Future<void> applySound(Player p) async {
    await p.setRate(speed);
    if (p.platform is NativePlayer) {
      try {
        await (p.platform as NativePlayer).setProperty('af', filters[eq]!);
      } catch (_) {
        tell('Audio filter unavailable on this device.');
      }
    }
  }

  Future<void> soundControls() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SingleChildScrollView(
      child: StatefulBuilder(
        builder: (ctx, refresh) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(25, 0, 25, 30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sound controls',
                  style: Theme.of(ctx).textTheme.headlineSmall,
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final name in filters.keys)
                      ChoiceChip(
                        label: Text(name),
                        selected: eq == name,
                        onSelected: (_) {
                          refresh(() => eq = name);
                          if (deck != null) applySound(deck!);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Playback speed  ·  ${speed.toStringAsFixed(2)}×'),
                Slider(
                  min: .75,
                  max: 1.5,
                  divisions: 15,
                  value: speed,
                  onChanged: (v) {
                    refresh(() => speed = v);
                    deck?.setRate(v);
                  },
                ),
                const Text('DJ voice'),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final label in ['Silent', 'Title', 'Radio'])
                      ChoiceChip(
                        label: Text(label),
                        selected: host == label,
                        onSelected: (_) => refresh(() => host = label),
                      ),
                  ],
                ),
                Text('Crossfade · $crossfade seconds'),
                Slider(
                  min: 0,
                  max: 10,
                  divisions: 10,
                  value: crossfade.toDouble(),
                  onChanged: (v) => refresh(() => crossfade = v.round()),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Match close tempos'),
                  subtitle: const Text(
                    'Uses BPM and beat markers when available',
                  ),
                  value: beatSync,
                  onChanged: (v) => refresh(() => beatSync = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Live stem transitions'),
                  subtitle: const Text(
                    'Blend vocals into the next backing track when both stems are ready',
                  ),
                  value: store?.get('liveStems') == 'true',
                  onChanged: store == null
                      ? null
                      : (v) => refresh(
                          () => store!.put('liveStems', v.toString()),
                        ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto DJ'),
                  subtitle: const Text('Plan the next track and crossfade'),
                  value: auto,
                  onChanged: (v) {
                    refresh(() => auto = v);
                    changed();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  List<Line> lines = [];
  Store? get store => widget.store;
  int section = 0;
  final ballots = <String, String>{};
  void showQueue() {
    setState(() => section = 0);
  }

  List<Data> sortedQueue = [];
  String _queueKey = '';
  void resetPlan() {
    _queueKey = '';
  }

  final handoff = <String>[];
  final _manualNext = <String>[];

  List<Data> get queue {
    final automatic = _automaticQueue;
    if (_manualNext.isEmpty) return automatic;
    final available = {
      for (final t in songs)
        if (t != now &&
            t['path'] is String &&
            widget.agent.votes[id(t)]?['like'] != false)
          t['path'] as String: t,
    };
    final prioritized = [
      for (final path in _manualNext)
        if (available.containsKey(path)) available[path]!,
    ];
    return [
      ...prioritized,
      ...automatic.where((t) => !prioritized.contains(t)),
    ].take(5).toList();
  }

  List<Data> get _automaticQueue {
    final all = songs;
    if (shuffle && order.isNotEmpty) {
      final picks =
          all.where((t) => t != now && !recent.contains(t['path'])).toList()
            ..sort(
              (a, b) => order.indexOf(id(a)).compareTo(order.indexOf(id(b))),
            );
      if (picks.isNotEmpty) return picks.take(5).toList();
    }
    final pool = songs
        .where((t) => widget.agent.votes[id(t)]?['like'] != false)
        .toList();
    final signature =
        '${now?['path']}|$mode|${pool.length}|${recent.length}|${widget.agent.votes.length}';
    if (_queueKey != signature) {
      sortedQueue = planSet(pool, now, mode, recent);
      _queueKey = signature;
    }
    final plan = sortedQueue;
    if (mode == 'Party' && ballots.isNotEmpty) {
      final voted = pool
          .where((v) => ballots.containsValue(id(v)) && v != now)
          .toList();
      int votes(Data t) => ballots.values.where((k) => k == id(t)).length;
      voted.sort((a, b) => votes(b).compareTo(votes(a)));
      return [
        ...voted,
        ...plan.where((t) => !voted.contains(t)),
      ].take(5).toList();
    }
    if (handoff.isEmpty) return plan;
    final priority = [
      for (final k in handoff)
        for (final t in songs)
          if (id(t) == k && now != t) t,
    ];
    return [
      ...priority,
      ...plan.where((t) => !priority.contains(t)),
    ].take(5).toList();
  }

  void updateAnalysis(Data t, Data result) {
    resetPlan();
    final comparison = fingerprintSimilarity(
      t['chromaprint'],
      result['chromaprint'],
    );
    for (final field in [
      'embedding',
      'clap',
      'peaks',
      'energy',
      'bpm',
      'camelot',
      'beat_ms',
      'phrase_ms',
      'chromaprint',
    ]) {
      if (result[field] != null) t[field] = result[field];
    }
    store?.add(t);
    if (comparison != null && comparison < .68) {
      store?.saveLyrics(t, null, 0, 'Recording changed');
      if (now == t) {
        lines = [];
        body = '';
        offset = 0;
        provider = '';
      }
      tell(
        'The recording fingerprint changed. Cached lyrics were cleared for a new match.',
      );
    }
    if (mounted) changed();
  }

  int get active =>
      lines.lastIndexWhere((l) => l.ms >= 0 && l.ms <= position + offset);
  void tell(String s) {
    if (mounted) setState(() => note = s);
  }

  void reset() {
    widget.playback.value++;
    note = provider = '';
    stop();
    setState(() => songs = []);
  }

  void setMode(String m) => setState(() {
    handoff.clear();
    _manualNext.clear();
    mode = m;
  });
  void stop() {
    AndroidAudio.instance?.clear();
    if (_widgetMediaSignature != null) {
      _widgetMediaSignature = null;
      unawaited(
        androidWidget.invokeMethod<void>('clear').catchError((Object _) {}),
      );
    }
    if (Platform.isWindows && _desktopMediaSignature != null) {
      _desktopMediaSignature = null;
      unawaited(
        desktop.invokeMethod<void>('clearMedia').catchError((Object _) {}),
      );
    }
    revision++;
    clock?.cancel();
    sleep?.cancel();
    deck?.dispose();
    old?.dispose();
    unawaited(endStems());
    deck = old = null;
    now = null;
    lines = [];
    body = '';
    recent.clear();
    handoff.clear();
    _manualNext.clear();
    previousSongs.clear();
    ballots.clear();
    loading = false;
  }

  @override
  void dispose() {
    media.setMethodCallHandler(null);
    final background = AndroidAudio.instance;
    if (background != null) {
      background.resume = background.suspend = background.next =
          background.previous = background.stopSession = null;
      background.library = null;
      background.playTrack = null;
      background.seekTo = null;
      background.carLibraryEnabled = null;
    }
    stop();
    super.dispose();
  }

  Future<void> files() async {
    try {
      final picks = await openFiles(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Audio',
            extensions: ['mp3', 'flac', 'wav', 'ogg', 'm4a', 'opus', 'aac'],
            mimeTypes: ['audio/*'],
          ),
        ],
      );
      for (final x in picks) {
        var path = x.path;
        if (Platform.isAndroid) {
          path = await storeAndroidAudio(
            x,
            await getApplicationSupportDirectory(),
          );
        }
        if (songs.any((s) => s['path'] == path)) continue;
        final parts = x.name.replaceFirst(RegExp(r'\.[^.]+$'), '').split(' - ');
        final artist = parts.length > 1 ? parts.removeAt(0) : 'Unknown artist';
        final t = {
          ...song(artist, parts.join(' - ')),
          'path': path,
          'source': 'file',
        };
        if (path.toLowerCase().endsWith('.mp3')) {
          final dir = await getApplicationSupportDirectory();
          try {
            t.addAll(await compute(readTags, (path, dir.path)));
          } catch (_) {}
        }
        for (final image in ['cover.jpg', 'folder.jpg', 'cover.png']) {
          final f = File('${File(path).parent.path}/$image');
          if (!t.containsKey('cover') && await f.exists()) t['cover'] = f.path;
        }
        final analysis = File('$path.aura.json');
        if (await analysis.exists()) {
          final data = jsonDecode(await analysis.readAsString());
          for (final k in [
            'peaks',
            'clap',
            'beat_ms',
            'phrase_ms',
            'chromaprint',
            'embedding',
            'bpm',
            'energy',
            'camelot',
            'artist',
            'title',
            'genre',
            'mbid',
            'isrc',
          ]) {
            if (data[k] != null) t[k] = data[k];
          }
        }
        resetPlan();
        songs.add(t);
        store?.add(t);
      }
      section = 1;
      tell('${songs.length} tracks on device');
      widget.playback.value++;
    } catch (_) {
      tell('Could not read one of the selected files.');
    }
  }

  Future<void> setLyrics(String raw, String from, int rev) async {
    if (rev != revision || now == null || !mounted) return;
    setState(() {
      body = raw;
      provider = from;
      lines = parseLyrics(raw);
    });
    store?.saveLyrics(now!, raw, offset, from);
    widget.playback.value++;
  }

  int? estimateLyricsOffset(String reference) =>
      calibratedOffset(lines, parseLyrics(reference));

  Future<void> setLyricsOffset(int value) async {
    if (now == null || body.isEmpty) return;
    offset = value;
    await setLyrics(body, provider, revision);
  }

  Future<void> getLyrics(bool web) async {
    final rev = revision, t = now!;
    try {
      if (web) {
        final raw = await fetchText(t, duration ~/ 1000);
        if (raw.isEmpty) throw StateError('No lyrics');
        await setLyrics(raw, 'LRCLIB', rev);
      } else {
        final cached = store?.lyricsFor(t);
        offset = cached?['offset'] ?? 0;
        if (cached != null) {
          await setLyrics(cached['body'], cached['provider'], rev);
          return;
        }
        if (t['embedded'] != null) {
          await setLyrics(t['embedded'], 'Embedded', rev);
          return;
        }

        final local = await sidecar(t['path']);
        if (local != null) await setLyrics(local, 'Sidecar', rev);
      }
    } catch (_) {
      if (rev == revision) {
        tell('No verified lyrics. Attach an LRC or text file.');
      }
    }
  }

  void finish() {
    if (now != null && !hit && position < 30000) {
      store?.event(now!, 'earlySkip', seconds: position / 1000, mode: mode);
    }
  }

  Future<void> play(
    Data t, {
    bool fade = false,
    int at = 0,
    bool back = false,
  }) async {
    if (loading) return;
    final request = ++requestId;
    loading = true;
    changed();
    var rev = revision;
    try {
      final path = t['path'] as String;
      if (!mounted || rev != revision) return;
      if (!await File(path).exists()) {
        recent.add(t['path']);
        auto = false;
        tell('Missing file. Auto DJ paused.');
        return;
      }
      final outgoingTrack = now;
      final next = Player();
      try {
        await next.setVolume(fade ? 0 : gain);
        await next.open(Media(Uri.file(path).toString()), play: false);
        if (rev != revision) {
          await next.dispose();
          return;
        }
        if (speed != 1 || eq != 'Flat') await applySound(next);
        if (fade &&
            beatSync &&
            now?['bpm'] is num &&
            t['bpm'] is num &&
            t['bpm'] > 0) {
          final ratio = now!['bpm'] / t['bpm'];
          if ((ratio - 1).abs() < .10) {
            await next.setRate(speed * ratio);
            final beat = 60000 / now!['bpm'];
            final phase =
                (deck!.state.position.inMilliseconds - (now?['beat_ms'] ?? 0)) %
                beat;
            at = ((t['beat_ms'] ?? 0) + phase * ratio).round();
          }
        }
        if (at > 0) await next.seek(Duration(milliseconds: at));
        await next.play();
      } catch (_) {
        await next.dispose();
        rethrow;
      }
      if (rev != revision) {
        await next.dispose();
        return;
      }
      rev = ++revision;
      clock?.cancel();
      finish();
      old = deck;
      deck = next;
      if (!fade) {
        await old?.dispose();
        old = null;
      }
      if (rev != revision) return;
      if (now != null && !back && now != t) {
        previousSongs.add(now!);
        if (previousSongs.length > 50) previousSongs.removeAt(0);
      }
      if (now != null) recent.add(now!['path']);
      if (recent.length >= max(1, songs.length - 1)) recent.clear();
      ballots.removeWhere((k, v) => v == id(t));
      handoff.remove(id(t));
      _manualNext.remove(t['path']);
      now = t;
      hit = false;
      position = duration = offset = 0;
      body = provider = note = '';
      lines = [];
      store?.event(t, 'start', mode: mode);
      unawaited(announce(t));
      unawaited(getLyrics(false));
      var heard = 0, previous = 0;
      final blendMs = crossfade * 1000;

      widget.playback.value++;
      clock = Timer.periodic(const Duration(milliseconds: 200), (timer) {
        if (!mounted || rev != revision) return;
        final s = next.state;
        widget.playback.value++;
        position = s.position.inMilliseconds;
        duration = s.duration.inMilliseconds;
        if (timer.tick % 5 == 1) publish();
        if (s.playing && position > previous && position - previous < 1200) {
          heard += position - previous;
        }
        previous = position;
        if (!hit && heard >= 30000) {
          hit = true;
          store?.event(t, 'played30', seconds: heard / 1000, mode: mode);
        }
        if (repeat && s.completed && !loading) {
          next.seek(Duration.zero).then((_) => next.play());
        }
        if (!repeat &&
            auto &&
            !loading &&
            duration > 0 &&
            ((s.playing &&
                    duration > 12000 &&
                    duration - position < blendMs * speed) ||
                s.completed)) {
          final q = queue;
          if (q.isNotEmpty) unawaited(play(q.first, fade: !s.completed));
        }
        setState(() {});
      });
      if (fade && old != null) {
        final outgoing = old!;
        final stems = outgoingTrack == null || store?.get('liveStems') != 'true'
            ? null
            : await prepareLiveStems(outgoingTrack, t, outgoing, next, rev);
        for (var i = 1; i <= 40; i++) {
          if (rev != revision || old == null) return;
          final phase = i * pi / 80;
          if (stems == null) {
            await next.setVolume(gain * sin(phase));
            await old?.setVolume(gain * cos(phase));
          } else {
            final vocal = (i / 10).clamp(0, 1);
            final full = ((i - 30) / 10).clamp(0, 1);
            await next.setVolume(gain * sin(phase) * full);
            await old?.setVolume(gain * cos(phase) * (1 - vocal));
            if (old == null || rev != revision) return;
            await stems.$1.setVolume(gain * cos(phase) * vocal);
            await stems.$2.setVolume(gain * sin(phase) * (1 - full));
          }
          await Future<void>.delayed(
            Duration(milliseconds: max(12, (blendMs / 42).round())),
          );
        }
        if (rev != revision) return;
        await endStems();
        final from = next.state.rate;
        if ((from - speed).abs() > .001) unawaited(relaxTempo(next, rev, from));
        await old?.dispose();
        old = null;
      }
    } catch (_) {
      if (request != requestId || !mounted) return;
      final outgoing = old;
      old = null;
      await endStems();
      await outgoing?.dispose();
      await deck?.setVolume(gain);
      auto = false;
      tell('Playback failed. Check the file and audio output.');
    } finally {
      if (rev == revision && request == requestId) {
        loading = false;
        changed();
      }
    }
  }

  final livePlayers = <Player>[];

  Future<void> endStems() async {
    final players = List<Player>.of(livePlayers);
    livePlayers.clear();
    await Future.wait(players.map((p) => p.dispose()));
  }

  Future<(Player, Player)?> prepareLiveStems(
    Data outgoingTrack,
    Data incomingTrack,
    Player outgoing,
    Player incoming,
    int rev,
  ) async {
    final vocals = preparedStem(outgoingTrack, 'vocals');
    final backing = preparedStem(incomingTrack, 'no_vocals');
    if (vocals == null || backing == null) return null;
    final a = Player(), b = Player();
    try {
      Future<void> load(Player player, String path, Player original) async {
        await player.setVolume(0);
        await player.open(Media(Uri.file(path).toString()), play: false);
        await applySound(player);
        await player.setRate(original.state.rate);
      }

      await Future.wait([
        load(a, vocals, outgoing),
        load(b, backing, incoming),
      ]);
      if (rev == revision && old == outgoing) {
        await Future.wait([
          a.seek(outgoing.state.position),
          b.seek(incoming.state.position),
        ]);
        if (rev == revision && old == outgoing) {
          await Future.wait([a.play(), b.play()]);
          if (rev == revision && old == outgoing) {
            livePlayers.addAll([a, b]);
            return (a, b);
          }
        }
      }
    } catch (_) {
      // The standard crossfade remains available when a stem cannot open.
    }
    await Future.wait([a.dispose(), b.dispose()]);
    return null;
  }

  Future<void> attachStem(Data track, String kind) async {
    try {
      final pick = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'WAV stem',
            extensions: ['wav'],
            mimeTypes: ['audio/wav', 'audio/x-wav'],
          ),
        ],
      );
      if (pick == null || !mounted) return;
      final path = Platform.isAndroid
          ? await storeAndroidAudio(
              pick,
              await getApplicationSupportDirectory(),
            )
          : pick.path;
      if (!mounted) return;
      track[kind] = path;
      store?.add(track);
      tell('Saved stem for ${track['title']}.');
    } catch (_) {
      tell('Could not open the selected stem.');
    }
  }

  Future<void> relaxTempo(Player player, int rev, double from) async {
    for (int i = 1; i <= 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 160));
      if (!mounted || rev != revision) return;
      await player.setRate(from + (speed - from) * i / 30);
    }
  }

  void timer(int minutes) {
    sleep?.cancel();
    if (minutes == 0) {
      tell('Sleep timer off');
      return;
    }
    tell('Fading out in $minutes minutes');
    sleep = Timer(Duration(minutes: minutes), () async {
      for (int i = 30; i >= 0 && mounted; i--) {
        await deck?.setVolume(gain * i / 30);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      await deck?.pause();
      await deck?.setVolume(gain);
      tell('Sleep timer finished');
    });
  }

  Future<void> startRadio(String station) async {
    final favorites = widget.agent.votes;
    final pool = songs
        .where((t) => favorites[id(t)]?['like'] != false)
        .toList();
    if (pool.isEmpty) {
      tell('Add a local track to start radio.');
      return;
    }
    repeat = false;
    shuffle = false;
    auto = true;
    setMode(station);
    final preferred = pool
        .where((t) => favorites[id(t)]?['like'] == true)
        .toList();
    final planned = planSet(
      preferred.isEmpty ? pool : preferred,
      null,
      station,
      {},
    );
    final first = planned.firstOrNull ?? pool.first;
    await play(first);
    if (mounted && now == first) tell('$station radio · local library');
  }

  double? similarity(Data a, Data b) {
    final field = a['clap'] is List && b['clap'] is List ? 'clap' : 'embedding';
    final x = a[field], y = b[field];
    if (x is! List ||
        y is! List ||
        x.length != y.length ||
        x.isEmpty ||
        x.length > 2048) {
      return null;
    }
    double dot = 0, left = 0, right = 0;
    for (var i = 0; i < x.length; i++) {
      final u = x[i], v = y[i];
      if (u is! num || v is! num || !u.isFinite || !v.isFinite) return null;
      dot += u * v;
      left += u * u;
      right += v * v;
    }
    return left == 0 || right == 0
        ? null
        : (dot / sqrt(left * right)).clamp(-1, 1).toDouble();
  }

  void similarLocal(Data track) {
    final matches = <({Data track, double score})>[];
    for (final candidate in songs) {
      if (candidate == track ||
          widget.agent.votes[id(candidate)]?['like'] == false) {
        continue;
      }
      final match = similarity(track, candidate);
      if (match != null) matches.add((track: candidate, score: match));
    }
    matches.sort((a, b) => b.score.compareTo(a.score));
    showDialog<void>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text('Sounds like ${track["title"]}'),
        children: matches.isEmpty
            ? const [
                Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'Analyze this track and another local file from Sources to compare their audio.',
                  ),
                ),
              ]
            : [
                for (final match in matches.take(10))
                  SimpleDialogOption(
                    onPressed: () {
                      Navigator.pop(c);
                      play(match.track);
                    },
                    child: Text(
                      '${match.track["title"]} · ${match.track["artist"]}',
                    ),
                  ),
              ],
      ),
    );
  }

  Future<void> showRecordingCredits(Data track) async {
    final id = track['mbid'];
    if (id is! String) return;
    try {
      final credits = await MusicBrainz().credits(id);
      if (!mounted) return;
      if (credits.isEmpty) {
        tell(
          'MusicBrainz has no linked credits or samples for this recording.',
        );
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (c) => SimpleDialog(
          title: Text('Credits for ${track['title']}'),
          children: [
            for (final (role, person) in credits)
              ListTile(title: Text(person), subtitle: Text(role)),
          ],
        ),
      );
    } catch (_) {
      if (mounted) tell('Recording credits are unavailable. Try again later.');
    }
  }

  Future<void> matchRecording(Data track) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Find a MusicBrainz recording'),
        content: Text(
          'Look up ${track['artist']} and ${track['title']} using its metadata.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Look up'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    tell('Looking up recording editions…');
    try {
      final matches = await MusicBrainz().match(track);
      if (!mounted) return;
      if (matches.isEmpty) {
        tell('No MusicBrainz recording matched.');
        return;
      }
      final chosen = await showDialog<Recording>(
        context: context,
        builder: (c) => SimpleDialog(
          title: const Text('Choose the recording edition'),
          children: [
            for (final result in matches)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(c, result),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    [
                      result.title,
                      result.artist,
                      result.edition,
                      if (result.milliseconds != null)
                        time(result.milliseconds!),
                    ].where((v) => v.isNotEmpty).join(' · '),
                  ),
                ),
              ),
          ],
        ),
      );
      if (!mounted) return;
      if (chosen == null) {
        tell('Recording unchanged');
        return;
      }
      track['mbid'] = chosen.mbid;
      store?.add(track);
      tell('Linked to MusicBrainz · ${chosen.title}');
    } catch (_) {
      if (mounted) tell('MusicBrainz lookup failed. Try again later.');
    }
  }

  Future<void> fix(Data t) async {
    String artist = t['artist'], title = t['title'];
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Fix the match'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: artist,
              onChanged: (s) => artist = s,
              decoration: const InputDecoration(labelText: 'Artist'),
            ),
            TextFormField(
              initialValue: title,
              onChanged: (s) => title = s,
              decoration: const InputDecoration(labelText: 'Song'),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true || artist.trim().isEmpty || title.trim().isEmpty) return;
    store?.db.execute(
      "DELETE FROM source_map WHERE source='file' AND source_id=?",
      [t['path']],
    );
    t['title'] = title.trim();
    t['artist'] = artist.trim();
    store?.add(t);
    if (now == t) {
      lines = [];
      body = '';
      await getLyrics(false);
    }
    if (mounted) setState(() {});
  }

  String time(int ms) =>
      '${ms ~/ 60000}:${((ms ~/ 1000) % 60).toString().padLeft(2, '0')}';
  Future<void> attachLyrics() async {
    if (now == null) return;
    final rev = revision;
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Lyrics',
            extensions: ['lrc', 'txt'],
            mimeTypes: [
              'text/plain',
              'application/x-subrip',
              'application/x-lrc',
            ],
          ),
        ],
      );
      if (file == null || !mounted || rev != revision) return;
      if (await file.length() > 2000000) throw const FormatException();
      final raw = await file.readAsString();
      if (parseLyrics(raw).isEmpty) throw const FormatException();
      if (!mounted || rev != revision) return;
      offset = 0;
      await setLyrics(raw, 'File', rev);
    } catch (_) {
      if (mounted && rev == revision) {
        tell('Choose a readable LRC or plain text file under 2 MB.');
      }
    }
  }

  void _moveQueuedTrack(List<Data> visible, int from, int to, int expected) {
    if (revision != expected ||
        from == to ||
        from < 0 ||
        to < 0 ||
        from >= visible.length ||
        to >= visible.length) {
      return;
    }
    final current = queue;
    if (current.length != visible.length ||
        List.generate(
          current.length,
          (i) => current[i]['path'] == visible[i]['path'],
        ).contains(false)) {
      return;
    }
    final updated = [for (final t in visible) t['path']];
    if (updated.any((v) => v is! String)) return;
    final item = updated.removeAt(from);
    updated.insert(to, item);
    _manualNext
      ..clear()
      ..addAll(updated.cast<String>());
    changed();
  }

  void openQueue() {
    if (now == null) return;
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => ValueListenableBuilder<int>(
        valueListenable: widget.playback,
        builder: (_, _, _) {
          final upcoming = mounted && now != null ? queue.toList() : <Data>[];
          final currentRevision = revision;
          void move(int from, int to) =>
              _moveQueuedTrack(upcoming, from, to, currentRevision);
          return AlertDialog(
            title: const Text('Play queue'),
            content: SizedBox(
              width: 420,
              height: upcoming.isEmpty
                  ? null
                  : min(340.0, MediaQuery.sizeOf(dialogContext).height * .46),
              child: upcoming.isEmpty
                  ? const Text(
                      'Nothing queued. Add more local tracks to continue.',
                    )
                  : ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      itemCount: upcoming.length,
                      onReorderItem: move,
                      itemBuilder: (_, index) {
                        final track = upcoming[index];
                        return ListTile(
                          key: ValueKey((track['path'], id(track))),
                          leading: SizedBox.square(
                            dimension: 36,
                            child: TrackArtwork(track),
                          ),
                          title: Text(
                            track['title'],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            track['artist'],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              PopupMenuButton<int>(
                                tooltip: 'Move ${track['title']}',
                                onSelected: (destination) =>
                                    move(index, destination),
                                itemBuilder: (_) => [
                                  if (index > 0)
                                    PopupMenuItem(
                                      value: index - 1,
                                      child: const Text('Move up'),
                                    ),
                                  if (index + 1 < upcoming.length)
                                    PopupMenuItem(
                                      value: index + 1,
                                      child: const Text('Move down'),
                                    ),
                                  if (upcoming.length == 1)
                                    const PopupMenuItem(
                                      enabled: false,
                                      child: Text('Only one track queued'),
                                    ),
                                ],
                              ),
                              if (upcoming.length > 1)
                                ReorderableDragStartListener(
                                  index: index,
                                  child: const Padding(
                                    padding: EdgeInsets.all(7),
                                    child: Icon(Icons.drag_handle_rounded),
                                  ),
                                ),
                            ],
                          ),
                          onTap: () {
                            Navigator.of(dialogContext).pop();
                            if (mounted && revision == currentRevision) {
                              play(track);
                            }
                          },
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }

  void openPlayer({bool lyrics = false}) {
    if (selection == null) return;
    final reduce = MediaQuery.disableAnimationsOf(context);
    showGeneralDialog<void>(
      context: context,
      barrierLabel: 'Close player',
      barrierColor: Colors.black54,
      transitionDuration: reduce
          ? Duration.zero
          : const Duration(milliseconds: 390),
      transitionBuilder: (_, animation, _, child) {
        final motion = animation.drive(CurveTween(curve: Curves.easeOutCubic));
        return FadeTransition(
          opacity: motion,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .22),
              end: Offset.zero,
            ).animate(motion),
            child: ScaleTransition(
              scale: Tween(begin: .86, end: 1.0).animate(motion),
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
        );
      },
      pageBuilder: (_, _, _) => _ListeningRoom(this, lyrics),
    );
  }

  Widget lyric(int i) {
    final l = lines[i];
    final current = i == active;
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: l.ms < 0
          ? null
          : () => deck?.seek(Duration(milliseconds: max(0, l.ms - offset))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
        child: Text.rich(
          TextSpan(
            children: current && l.words.isNotEmpty
                ? [
                    for (final w in l.words)
                      TextSpan(
                        text: w.$2,
                        style: TextStyle(
                          color: w.$1 <= position + offset
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                  ]
                : [TextSpan(text: l.text)],
          ),
          style: TextStyle(
            fontSize: current ? 20 : 15,
            height: 1.25,
            color: current ? scheme.onSurface : scheme.onSurfaceVariant,
            fontWeight: current ? FontWeight.w800 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final index = active;
    final q = previewQueue;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final controls = <Widget>[
      Text('Session', style: theme.textTheme.titleMedium),
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        runSpacing: 3,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.icon(
            onPressed: files,
            icon: const Icon(Icons.library_music),
            label: const Text('Add audio'),
          ),
          DropdownButton<String>(
            value: mode,
            items: [
              for (final m in modes) DropdownMenuItem(value: m, child: Text(m)),
            ],
            onChanged: (v) => setMode(v!),
          ),
          FilterChip(
            label: const Text('Auto DJ'),
            selected: auto,
            onSelected: (v) => setState(() => auto = v),
          ),
          PopupMenuButton<int>(
            tooltip: 'Sleep timer',
            onSelected: timer,
            itemBuilder: (_) => [
              for (final m in [0, 15, 30, 60])
                PopupMenuItem(
                  value: m,
                  child: Text(m == 0 ? 'Off' : '$m minutes'),
                ),
            ],
            icon: const Icon(Icons.bedtime_outlined),
          ),
        ],
      ),
      if (note != '') Text(note),
      if (mode == 'Party')
        Text('Tap a ballot to vote · ${ballots.length} guest votes'),
      const SizedBox(height: 4),
      Wrap(
        spacing: 6,
        children: [
          for (int i = 0; i < 3; i++)
            ChoiceChip(
              showCheckmark: false,
              label: Text(['Queue', 'Files', 'Lyrics'][i]),
              selected: section == i,
              onSelected: (_) => setState(() => section = i),
            ),
        ],
      ),
      const SizedBox(height: 6),
      if (section == 0) ...[
        Text('Up next', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        if (q.isEmpty) const Text('Choose another track or add more files.'),
        for (final t in q)
          ListTile(
            dense: true,
            minTileHeight: 48,
            contentPadding: EdgeInsets.zero,
            leading: SizedBox.square(
              dimension: 34,
              child: TrackArtwork(t, radius: 5),
            ),
            title: Text(
              t['title'],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              t['artist'],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => play(t),
            trailing: const Icon(Icons.play_arrow_rounded),
          ),
        if (previousSongs.isNotEmpty) ...[
          const Divider(),
          Text(
            'Recently played',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final t in previousSongs.reversed.take(4))
            ListTile(
              leading: const Icon(Icons.history),
              onTap: () => play(t),
              title: Text(t['title']),
            ),
        ],
      ],
      if (section == 2) ...[
        Text('Lyrics', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        if (now == null)
          Text(
            'Play a track to see its lyrics.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
      ],
      if (section == 2 && now != null) ...[
        if (lines.isEmpty)
          const Text(
            'Add a local text file or search LRCLIB for a timed match.',
          ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton(
              onPressed: attachLyrics,
              child: const Text('Attach lyrics'),
            ),
            TextButton(
              onPressed: duration > 0 ? () => getLyrics(true) : null,
              child: const Text('Find timed lyrics'),
            ),
            for (final step in [-50, 50])
              IconButton(
                tooltip: '$step ms',
                onPressed: () {
                  offset += step;
                  setLyrics(body, provider, revision);
                },
                icon: Icon(step < 0 ? Icons.remove : Icons.add),
              ),
            Text('$offset ms · $provider'),
          ],
        ),
        for (
          int i = max(0, index - 1);
          i < min(lines.length, max(5, index + 4));
          i++
        )
          lyric(i),
        TextButton(
          onPressed: () => openPlayer(lyrics: true),
          child: const Text('Full lyrics'),
        ),
      ],
      if (section == 1) ...[
        if (songs.isNotEmpty)
          Text(
            'Your audio · ${songs.length}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        if (songs.isEmpty) const Text('Add audio files to build your library.'),
        for (final t in songs)
          ListTile(
            leading: IconButton(
              tooltip: 'Vote in Party mode',
              icon: Icon(
                mode == 'Party' ? Icons.how_to_vote : Icons.play_circle,
              ),
              onPressed: () async {
                if (mode != 'Party') {
                  play(t);
                  return;
                }
                String name = '';
                final voter = await showDialog<String>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('One active vote per name'),
                    content: TextField(onChanged: (v) => name = v),
                    actions: [
                      FilledButton(
                        onPressed: () => Navigator.pop(c, clean(name)),
                        child: const Text('Vote'),
                      ),
                    ],
                  ),
                );
                if (voter != null && voter.isNotEmpty) {
                  setState(() => ballots[voter] = id(t));
                }
              },
            ),
            onTap: () => play(t),
            title: Text(t['title']),
            subtitle: Text(
              '${t['artist']}  ${t['bpm'] ?? ''} ${t['camelot'] ?? ''}',
            ),
            trailing: PopupMenuButton<String>(
              tooltip: 'Track actions',
              onSelected: (action) {
                if (action == 'credits') {
                  showRecordingCredits(t);
                } else if (action == 'musicbrainz') {
                  matchRecording(t);
                } else if (action == 'match') {
                  fix(t);
                } else if (action == 'stemVocals' || action == 'stemBacking') {
                  attachStem(t, action);
                } else {
                  similarLocal(t);
                }
              },
              itemBuilder: (_) => [
                if (t['mbid'] != null)
                  const PopupMenuItem(
                    value: 'credits',
                    child: Text('Recording credits and samples'),
                  ),
                const PopupMenuItem(
                  value: 'match',
                  child: Text('Fix the match'),
                ),
                PopupMenuItem(
                  value: 'musicbrainz',
                  child: Text('Match with MusicBrainz'),
                ),
                PopupMenuItem(
                  value: 'similar',
                  child: Text('Find similar local audio'),
                ),
                const PopupMenuItem(
                  value: 'stemVocals',
                  child: Text('Attach isolated vocals WAV'),
                ),
                const PopupMenuItem(
                  value: 'stemBacking',
                  child: Text('Attach backing stem WAV'),
                ),
              ],
            ),
          ),

        const SizedBox(height: 16),
      ],
    ];
    return LayoutBuilder(
      builder: (_, box) {
        final wide = box.maxWidth >= 800;
        final main = NowDeck(
          this,
          widget.collapse,
          full: true,
          artExtent: wide ? 232 : 168,
        );
        if (!wide) {
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [main, const Divider(height: 16), ...controls],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 10, child: SingleChildScrollView(child: main)),
            const SizedBox(width: 12),
            Expanded(
              flex: 13,
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 4, 8, 12),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: scheme.outlineVariant),
                  ),
                ),
                child: ListView(children: controls),
              ),
            ),
          ],
        );
      },
    );
  }
}
