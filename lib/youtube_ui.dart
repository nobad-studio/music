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
    if (key != null && key.isNotEmpty) {
      try {
        for (final v in await videos(
          key,
          '${t['artist']} ${t['title']} official video',
        )) {
          final id = v['video'] as String?;
          if (id != null && !ids.contains(id)) ids.add(id);
        }
      } catch (_) {}
    }
    if (ids.length < 2 && online) {
      try {
        for (final id in await findYouTubeVideos(
          '${t['artist']}',
          '${t['title']}',
        )) {
          if (!ids.contains(id)) ids.add(id);
        }
      } catch (_) {}
    }
    // Drop videos whose owner blocks playing them outside YouTube.
    final open = <String>[];
    for (final id in ids.take(6)) {
      if (await youTubeEmbeddable(id)) open.add(id);
      if (open.length >= 3) break;
    }
    t['ytIds'] = open;
    return open;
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

  void showYouTube(Data t, String video) {
    // One thing plays at a time: the music player pauses for the video.
    final deck = studio.currentState?.deck;
    if (deck?.state.playing == true) studio.currentState?.toggle();
    ytClock.value = const [0, 0, 0];
    redraw(() {
      ytTrack = t;
      ytVideo = video;
    });
  }

  void closeYouTube() {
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
          final now = ytClock.value;
          ytClock.value = [now[0], now[1], on ? 1 : 0];
        },
        onEnded: ytNext,
        onError: (code) {
          // Blocked here: try the next video, then the in-app preview.
          final t = ytTrack;
          final ids = (t?['ytIds'] as List?)?.cast<String>() ?? const [];
          final at = ids.indexOf(ytVideo ?? '');
          if (t != null && at >= 0 && at + 1 < ids.length) {
            redraw(() => ytVideo = ids[at + 1]);
            return;
          }
          closeYouTube();
          if (t != null) {
            t['ytBlocked'] = true;
            message(
              'YouTube doesn\'t allow this song here. Playing a preview.',
            );
            playHere(t);
          }
        },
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
