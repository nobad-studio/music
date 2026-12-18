part of 'main.dart';

extension _YouTubeUi on _HomeState {
  /// Plays [t] as a YouTube video inside the app. Uses the video from your
  /// YouTube history when known, otherwise searches with your API key.
  Future<void> playYouTube(Data t) async {
    var video = youtubeWatchUrl('${t['sourceId'] ?? ''}')?.queryParameters['v'];
    if (video == null) {
      final key = await credential('youtube');
      if (!mounted) return;
      if (key == null || key.isEmpty) {
        final go7 = await confirm(
          'Connect YouTube',
          'To find videos, add a free YouTube Data API key in Connections. '
              'Videos then play here with YouTube\'s own player.',
          'Open Connections',
        );
        if (go7) go(7);
        return;
      }
      try {
        final items = await videos(
          key,
          '${t['artist']} ${t['title']} official audio',
        );
        video = items.firstOrNull?['video'];
      } catch (_) {}
    }
    if (!mounted) return;
    if (video == null) {
      message('No YouTube video found for ${t['title']}.');
      return;
    }
    showYouTube(t, video);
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
                    // 101 and 150: the owner does not allow playback elsewhere.
                    final link = youtubeWatchUrl(ytVideo ?? '');
                    closeYouTube();
                    message(
                      code == 101 || code == 150
                          ? 'This video can only play on YouTube.'
                          : 'The video could not play here.',
                    );
                    if ((code == 101 || code == 150) && link != null) {
                      open(link);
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
