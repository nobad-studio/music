part of 'main.dart';

extension _YouTubeUi on _HomeState {
  /// Whether songs without a full stream play as full songs from YouTube.
  bool get fullSongs => YouTubeBox.supported && db?.get('fullSongs') != 'false';

  /// The YouTube video id for [t]: from history, your API key, or the
  /// public search page. Remembered on the track once found.
  Future<String?> videoFor(Data t) async {
    final known =
        t['ytId'] as String? ??
        youtubeWatchUrl('${t['sourceId'] ?? ''}')?.queryParameters['v'];
    if (known != null) return known;
    String? video;
    final key = await Vault.read('youtube');
    if (key != null && key.isNotEmpty) {
      try {
        final items = await videos(
          key,
          '${t['artist']} ${t['title']} official video',
        );
        video = items.firstOrNull?['video'];
      } catch (_) {}
    }
    if (video == null && online) {
      try {
        video = await findYouTubeVideo('${t['artist']}', '${t['title']}');
      } catch (_) {}
    }
    if (video != null) t['ytId'] = video;
    return video;
  }

  /// Plays [t] as a full song with YouTube's own player inside the app.
  /// Returns false when no video was found.
  Future<bool> playYouTube(Data t, {bool quiet = false}) async {
    final video = await videoFor(t);
    if (!mounted) return false;
    if (video == null) {
      if (!quiet) message('No YouTube video found for ${t['title']}.');
      return false;
    }
    showYouTube(t, video);
    return true;
  }

  void showYouTube(Data t, String video) {
    // One thing plays at a time: the music player pauses for the video.
    final deck = studio.currentState?.deck;
    if (deck?.state.playing == true) studio.currentState?.toggle();
    redraw(() {
      ytTrack = t;
      ytVideo = video;
    });
  }

  void closeYouTube() => redraw(() {
    ytTrack = null;
    ytVideo = null;
  });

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
        width: wide ? 440 : 320,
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
              AspectRatio(
                aspectRatio: 16 / 9,
                child: YouTubeBox(
                  key: ytKey,
                  videoId: ytVideo!,
                  onEnded: () {
                    final next = studio.currentState?.upcoming.firstOrNull;
                    closeYouTube();
                    if (next != null) playHere(next);
                  },
                  onError: (code) {
                    // 101 and 150: the owner blocks playback outside YouTube.
                    // Fall back to the in-app player instead of the browser.
                    final t = ytTrack;
                    closeYouTube();
                    if (t != null) {
                      t['ytBlocked'] = true;
                      playHere(t);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
