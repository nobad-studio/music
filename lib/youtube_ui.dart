part of 'main.dart';

extension _YouTubeUi on _HomeState {
  /// Whether songs without a full stream play as full songs from YouTube.
  bool get fullSongs => YouTubeBox.supported && db?.get('fullSongs') != 'false';

  /// Whether [t] can only play as a 30-second preview here.
  bool previewOnly(Data t) =>
      t['path'] is! String &&
      t['stream'] == null &&
      (!fullSongs || t['ytBlocked'] == true);

  /// How [t] plays in this app, as a small label.
  PlayBadge playBadge(Data t, {bool solid = false, bool compact = false}) {
    if (t['kind'] == 'album') {
      return PlayBadge(
        'Album',
        AppPalette.bone,
        icon: Icons.album_rounded,
        solid: solid,
        compact: compact,
      );
    }
    if (t['path'] is String) {
      return PlayBadge(
        'On this device',
        const Color(0xffa78bfa),
        icon: Icons.download_done_rounded,
        solid: solid,
        compact: compact,
      );
    }
    if (t['stream'] != null) {
      return PlayBadge(
        'Full track',
        const Color(0xff34d399),
        icon: Icons.graphic_eq_rounded,
        solid: solid,
        compact: compact,
      );
    }
    if (!previewOnly(t)) {
      return PlayBadge(
        'YouTube',
        const Color(0xffff4d4d),
        icon: Icons.play_arrow_rounded,
        solid: solid,
        compact: compact,
      );
    }
    return PlayBadge(
      'Preview',
      const Color(0xffb0b0b0),
      icon: Icons.timer_outlined,
      solid: solid,
      compact: compact,
    );
  }

  /// Videos for [t] that may play here, best first: from your history, the
  /// API key (embeddable only), or the public search page.
  Future<List<String>> videosFor(Data t) async {
    final cached = t['ytIds'];
    if (cached is List && cached.isNotEmpty) return cached.cast<String>();
    final ids = <String>[];
    final known = youtubeWatchUrl('${t['sourceId'] ?? ''}')
        ?.queryParameters['v'];
    if (known != null) ids.add(known);
    final key = await Vault.read('youtube');
    final found = await Future.wait([
      if (key != null && key.isNotEmpty)
        videos(key, '${t['artist']} ${t['title']} official video')
            .then((r) => [for (final v in r) '${v['video']}'])
            .catchError((Object _) => <String>[]),
      if (online)
        findYouTubeVideos(
          '${t['artist']}',
          '${t['title']}',
        ).catchError((Object _) => <String>[]),
    ]);
    // Interleave API and page results so one blocked source can't fill
    // the whole list.
    for (var i = 0; i < 12; i++) {
      for (final list in found) {
        if (i < list.length && !ids.contains(list[i])) ids.add(list[i]);
      }
    }
    final picked = ids.take(8).toList();
    t['ytIds'] = picked;
    return picked;
  }

  /// Plays [t] as a full song with YouTube's own player inside the app.
  /// Returns false when no playable video was found.
  Future<bool> playYouTube(Data t, {bool quiet = false}) async {
    final ids = await videosFor(t);
    if (!mounted) return false;
    if (ids.isEmpty) {
      if (!quiet) message('No YouTube video can play ${t['title']} here.');
      return false;
    }
    showYouTube(t, ids.first);
    return true;
  }

  /// Moves to the next video for the song, or to the in-app preview when
  /// none of them will play here.
  void ytTryNext() {
    final t = ytTrack;
    final ids = (t?['ytIds'] as List?)?.cast<String>() ?? const [];
    final at = ids.indexOf(ytVideo ?? '');
    if (t != null && at >= 0 && at + 1 < ids.length) {
      ytClock.value = const [0, 0, 0];
      redraw(() => ytVideo = ids[at + 1]);
      _armWatchdog();
      return;
    }
    closeYouTube();
    if (t != null) {
      t['ytBlocked'] = true;
      message(
        'YouTube won\'t play ${t['title']} inside apps. Playing a preview.',
      );
      playHere(t);
    }
  }

  void _armWatchdog() {
    ytWatchdog?.cancel();
    final video = ytVideo;
    ytWatchdog = Timer(const Duration(seconds: 15), () {
      if (mounted && ytVideo == video && ytClock.value[0] < 1) ytTryNext();
    });
  }

  void showYouTube(Data t, String video) {
    // One thing plays at a time: the music player pauses for the video.
    final deck = studio.currentState?.deck;
    if (deck?.state.playing == true) studio.currentState?.toggle();
    ytClock.value = const [0, 0, 0];
    // Songs with no cover borrow the video's thumbnail.
    if (t['artwork'] == null && t['cover'] == null) {
      t['artwork'] = 'https://i.ytimg.com/vi/$video/hqdefault.jpg';
    }
    redraw(() {
      ytTrack = t;
      ytVideo = video;
    });
    _armWatchdog();
  }

  void closeYouTube() {
    ytWatchdog?.cancel();
    ytClock.value = const [0, 0, 0];
    redraw(() {
      ytTrack = null;
      ytVideo = null;
    });
  }

  bool get ytPlaying => ytClock.value[2] == 1;
  void ytToggle() =>
      ytPlaying ? ytKey.currentState?.pause() : ytKey.currentState?.resume();
  void ytSeekFraction(double f) {
    final d = ytClock.value[1].toDouble();
    if (d > 0) ytKey.currentState?.seek(d * f);
  }

  void ytNext() {
    final next = studio.currentState?.upcoming.firstOrNull;
    closeYouTube();
    if (next != null) playHere(next);
  }

  /// YouTube's player itself. Lives in the Now playing panel, or in a small
  /// card when that panel is hidden; the player bar controls it.
  Widget ytPlayer() => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadius.card),
    child: AspectRatio(
      aspectRatio: 16 / 9,
      child: YouTubeBox(
        key: ytKey,
        videoId: ytVideo!,
        onTime: (p, d) {
          final now = ytClock.value;
          if ((p - now[0]).abs() >= .45 || d != now[1]) {
            ytClock.value = [p, d, now[2]];
          }
        },
        onPlaying: (on) {
          if (on) {
            ytWatchdog?.cancel();
            if (loadingTrack != null) redraw(() => loadingTrack = null);
          }
          final now = ytClock.value;
          ytClock.value = [now[0], now[1], on ? 1 : 0];
        },
        onEnded: ytNext,
        onError: (_) => ytTryNext(),
      ),
    ),
  );

  /// A floating glass card with the video, above the player bar.
  Widget youTubeCard() {
    final t = ytTrack!;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return TweenAnimationBuilder<double>(
      key: ValueKey(ytVideo),
      tween: Tween(begin: 0, end: 1),
      duration: _ms(context, 320),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, 24 * (1 - v)),
          child: child,
        ),
      ),
      child: SizedBox(
        width: wide ? 360 : 300,
        child: Glass(
          radius: AppRadius.sheet,
          tint: AppPalette.smoke,
          opacity: .85,
          clear: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
                child: Row(
                  children: [
                    const Icon(
                      Icons.smart_display_rounded,
                      color: Color(0xffff3d3d),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${t['title']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodyStrong,
                          ),
                          Text(
                            '${t['artist'] ?? ''} · YouTube'.replaceFirst(
                              RegExp(r'^ · '),
                              '',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.caption,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close video',
                      onPressed: closeYouTube,
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: ytPlayer(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Synced lyrics for the YouTube player. They follow the video's clock,
/// scroll the current line into view, and pause following while you scroll.
class _YtLyrics extends StatefulWidget {
  final Data track;
  final ValueNotifier<List<num>> clock;
  final void Function(double seconds) onSeek;
  const _YtLyrics({
    required this.track,
    required this.clock,
    required this.onSeek,
  });
  @override
  State<_YtLyrics> createState() => _YtLyricsState();
}

class _YtLyricsState extends State<_YtLyrics> {
  final scroll = ScrollController();
  final keys = <int, GlobalKey>{};
  List<Line> lines = const [];
  String? source;
  bool loading = true, follow = true;
  int active = -1;

  /// Shifts the lyrics against the video, in ms; videos often open with an
  /// intro the audio-only lyrics don't have.
  int shift = 0;

  @override
  void initState() {
    super.initState();
    widget.clock.addListener(_tick);
    _load();
  }

  @override
  void didUpdateWidget(_YtLyrics old) {
    super.didUpdateWidget(old);
    if (old.clock != widget.clock) {
      old.clock.removeListener(_tick);
      widget.clock.addListener(_tick);
    }
    if (id(old.track) != id(widget.track)) {
      setState(() {
        lines = const [];
        loading = true;
        follow = true;
        active = -1;
        shift = 0;
      });
      _load();
    }
  }

  @override
  void dispose() {
    widget.clock.removeListener(_tick);
    scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final t = widget.track;
    final cached = t['ytLyrics'];
    if (cached is String) return _show(cached, t['ytLyricsFrom']);
    var seconds = t['seconds'] is num ? (t['seconds'] as num).round() : 0;
    // The video's own length, once known, picks the right lyrics.
    for (var i = 0; seconds == 0 && i < 20 && mounted; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      seconds = widget.clock.value[1].round();
    }
    final found = await findLyrics(t, seconds).catchError((_) => null);
    if (!mounted || id(t) != id(widget.track)) return;
    if (found == null) {
      setState(() => loading = false);
      return;
    }
    t['ytLyrics'] = found.$1;
    t['ytLyricsFrom'] = found.$2;
    _show(found.$1, found.$2);
  }

  void _show(String raw, Object? from) {
    if (!mounted) return;
    setState(() {
      lines = parseLyrics(raw);
      source = from?.toString();
      loading = false;
    });
    _tick();
  }

  void _tick() {
    if (!mounted || lines.isEmpty) return;
    final ms = (widget.clock.value[0] * 1000).round() - shift;
    final now = lines.lastIndexWhere((l) => l.ms >= 0 && l.ms <= ms);
    if (now == active) return;
    setState(() => active = now);
    if (follow) _center();
  }

  void _center() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = keys[active]?.currentContext?.findRenderObject();
      if (!mounted || box == null || !box.attached || !scroll.hasClients) {
        return;
      }
      scroll.position.ensureVisible(
        box,
        alignment: .4,
        duration: _ms(context, 340),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (loading) {
      return const Center(
        child: SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (lines.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          'No lyrics found for this song.',
          style: AppType.body.copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }
    final timed = lines.any((l) => l.ms >= 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: NotificationListener<UserScrollNotification>(
            // Scrolling by hand stops following until you ask for it back.
            onNotification: (n) {
              if (follow && n.direction != ScrollDirection.idle) {
                setState(() => follow = false);
              }
              return false;
            },
            child: ListView.builder(
              controller: scroll,
              padding: const EdgeInsets.symmetric(vertical: 24),
              itemCount: lines.length,
              itemBuilder: (context, i) {
                final line = lines[i];
                final on = i == active;
                return InkWell(
                  key: keys.putIfAbsent(i, GlobalKey.new),
                  borderRadius: BorderRadius.circular(10),
                  onTap: line.ms < 0
                      ? null
                      : () {
                          setState(() => follow = true);
                          widget.onSeek(max(0, line.ms + shift) / 1000);
                        },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 7,
                      horizontal: 6,
                    ),
                    child: AnimatedDefaultTextStyle(
                      duration: _ms(context, 220),
                      style: AppType.title.copyWith(
                        fontSize: on ? 22 : 17,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: shade(
                          context,
                          on || !timed
                              ? 1
                              : i < active
                              ? .38
                              : .55,
                        ),
                      ),
                      child: Text(line.text.isEmpty ? '♪' : line.text),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                timed
                    ? 'Synced · ${source ?? 'lyrics'}'
                    : 'Not synced · ${source ?? 'lyrics'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.caption.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
            if (timed) ...[
              IconButton(
                tooltip: 'Lyrics earlier',
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  shift -= 500;
                  active = -2;
                  _tick();
                },
                icon: const Icon(Icons.remove_rounded, size: 18),
              ),
              Text(
                '${shift >= 0 ? '+' : ''}${(shift / 1000).toStringAsFixed(1)}s',
                style: AppType.caption,
              ),
              IconButton(
                tooltip: 'Lyrics later',
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  shift += 500;
                  active = -2;
                  _tick();
                },
                icon: const Icon(Icons.add_rounded, size: 18),
              ),
            ],
            if (!follow && timed)
              TextButton.icon(
                onPressed: () {
                  setState(() => follow = true);
                  _center();
                },
                icon: const Icon(Icons.my_location_rounded, size: 16),
                label: const Text('Follow'),
              ),
          ],
        ),
      ],
    );
  }
}
