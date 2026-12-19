part of 'main.dart';

extension _Browse on _HomeState {
  Widget hero(bool wide) {
    final personal = a.plan().isNotEmpty;
    final hasFiles = studio.currentState?.songs.isNotEmpty == true;
    return Container(
      // Clear space from the shelf above so the card never tucks under it.
      margin: const EdgeInsets.only(top: 28, bottom: 8),
      padding: const EdgeInsets.all(AppSpacing.x4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppPalette.brandOrange.withValues(alpha: .2),
            Colors.white.withValues(alpha: .03),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: .1)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  personal ? 'Made for you' : 'Discover',
                  style: AppType.overline.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.x1),
                Text(
                  personal ? 'A good place to start' : 'Find your next repeat',
                  style: AppType.titleLarge.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: AppSpacing.x1),
                Text(
                  personal
                      ? 'A mix shaped by what you have been listening to.'
                      : 'Search the catalog or explore a mood.',
                  style: AppType.body.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.x3),
          FilledButton.icon(
            onPressed: busy ? null : () => personal ? dig() : catalogDialog(),
            icon: Icon(
              personal ? Icons.auto_awesome_rounded : Icons.search_rounded,
              size: 18,
            ),
            label: Text(personal ? 'Smart dig' : 'Search catalog'),
          ),
          if (wide && hasFiles) ...[
            const SizedBox(width: AppSpacing.x2),
            IconButton(
              tooltip: 'Mix my library',
              onPressed: () => studio.currentState?.startRadio('Discovery'),
              icon: const Icon(Icons.shuffle_rounded),
            ),
          ],
        ],
      ),
    );
  }

  Widget recordShelf(String label, List<Data> tracks, {bool local = false}) {
    final width = MediaQuery.sizeOf(context).width >= 1100 ? 160.0 : 140.0;
    return Column(
      children: [
        section(
          label,
          TextButton(
            onPressed: () {
              filter = 0;
              go(local ? 4 : 1);
            },
            child: const Text('Show all'),
          ),
        ),
        SizedBox(
          height: width + 74,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: tracks.length > 16 ? 16 : tracks.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, index) {
              final track = tracks[index];
              return SizedBox(
                width: width,
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  onTap: () {
                    final file = studio.currentState?.songs
                        .where((s) => id(s) == id(track))
                        .firstOrNull;
                    if (local || file != null) {
                      studio.currentState?.play(local ? track : file!);
                    } else {
                      dig("${track['artist']} ${track['title']}");
                    }
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox.square(
                        dimension: width,
                        child: TrackArtwork(track, radius: AppRadius.artwork),
                      ),
                      const SizedBox(height: AppSpacing.x2),
                      Text(
                        track['title'],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodyStrong,
                      ),
                      Text(
                        track['artist'],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget stationShelf(bool wide) {
    const stations = [
      ('Focus', Icons.headphones_rounded, 'ambient focus instrumental'),
      ('Workout', Icons.bolt_rounded, 'workout dance'),
      ('Road Trip', Icons.route_outlined, 'road trip indie rock'),
      ('Sleep', Icons.bedtime_outlined, 'sleep ambient'),
      ('Throwback', Icons.history_rounded, 'throwback classics'),
      ('Party', Icons.equalizer_rounded, 'party dance hits'),
    ];
    final local = studio.currentState?.songs.isNotEmpty == true;
    return Column(
      children: [
        section(
          local ? 'Your radio' : 'Browse by mood',
          TextButton(
            onPressed: busy ? null : importFiles,
            child: const Text('Import history'),
          ),
        ),
        LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth >= 740
                ? 3
                : box.maxWidth < 310
                ? 1
                : 2;
            return Wrap(
              spacing: AppSpacing.x2,
              runSpacing: AppSpacing.x2,
              children: [
                for (final station in stations)
                  SizedBox(
                    width: (box.maxWidth - 10 * (columns - 1)) / columns,
                    child: Material(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        onTap: busy
                            ? null
                            : () {
                                if (local) {
                                  studio.currentState?.startRadio(station.$1);
                                } else {
                                  dig(station.$3);
                                }
                              },
                        child: SizedBox(
                          height: 48,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Row(
                              children: [
                                Icon(
                                  station.$2,
                                  size: 18,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                                const SizedBox(width: AppSpacing.x2),
                                Expanded(
                                  child: Text(
                                    station.$1,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                if (wide)
                                  Icon(
                                    local
                                        ? Icons.play_arrow_rounded
                                        : Icons.arrow_outward_rounded,
                                    size: 16,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget mini(bool wide) => ValueListenableBuilder<int>(
    valueListenable: playback,
    builder: (context, _, child) {
      final state = studio.currentState;
      final track = state?.now;
      if (track == null || state == null) {
        // Wide layouts keep the transport in place so it never jumps in.
        if (!wide) return const SizedBox.shrink();
        return Padding(
          key: const ValueKey('desktop-transport'),
          padding: const EdgeInsets.only(top: AppSpacing.x2),
          child: Glass(
            radius: AppRadius.card,
            opacity: .62,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.card),
              onTap: () => go(4),
              child: SizedBox(
                height: 40,
                child: Row(
                  children: [
                    Icon(
                      Icons.music_note_rounded,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.x2),
                    Text('Nothing playing', style: AppType.bodyStrong),
                    const SizedBox(width: AppSpacing.x2),
                    Flexible(
                      child: Text(
                        'Open DJ to add audio or pick a track',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      final liked = a.votes[id(track)]?['like'] == true;
      final likeButton = IconButton(
        tooltip: liked ? 'Unlike song' : 'Like song',
        onPressed: state.favorite,
        isSelected: liked,
        icon: const Icon(Icons.favorite_border_rounded),
        selectedIcon: Icon(
          Icons.favorite_rounded,
          color: Theme.of(context).colorScheme.primary,
        ),
      );
      final progress = state.duration > 0
          ? (state.position / state.duration).clamp(0.0, 1.0)
          : 0.0;
      final playing = state.deck?.state.playing == true;
      final desktop = MediaQuery.sizeOf(context).width >= 1100;
      final artworkSize = desktop ? 56.0 : 40.0;
      return Padding(
        key: wide ? const ValueKey('desktop-transport') : null,
        padding: const EdgeInsets.only(top: AppSpacing.x2),
        child: Glass(
          radius: AppRadius.card,
          opacity: .62,
          padding: EdgeInsets.symmetric(
            horizontal: desktop ? 12 : 8,
            vertical: desktop ? 12 : 7,
          ),
          child: desktop
              ? SizedBox(
                  height: 56,
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Row(
                          children: [
                            SizedBox.square(
                              dimension: artworkSize,
                              child: TrackArtwork(
                                track,
                                radius: AppRadius.artwork,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.x2),
                            Expanded(
                              child: InkWell(
                                onTap: state.openPlayer,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      track['title'],
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.bodyStrong,
                                    ),
                                    Text(
                                      track['artist'],
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.caption.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            likeButton,
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 5,
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Previous',
                              onPressed: state.previous,
                              icon: const Icon(Icons.skip_previous_rounded),
                            ),
                            IconButton.filled(
                              tooltip: playing ? 'Pause' : 'Play',
                              onPressed: state.toggle,
                              icon: Icon(
                                playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Next',
                              onPressed: state.skip,
                              icon: const Icon(Icons.skip_next_rounded),
                            ),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 4,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 3,
                                  ),
                                ),
                                child: Slider(
                                  value: progress,
                                  onChanged: state.seekFraction,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Mute or restore volume',
                        onPressed: () => state.volume(state.gain > 0 ? 0 : 65),
                        icon: Icon(
                          state.gain > 0
                              ? Icons.volume_up_rounded
                              : Icons.volume_off_rounded,
                        ),
                      ),
                      SizedBox(
                        width: 88,
                        child: Slider(
                          value: state.gain.clamp(0.0, 100.0),
                          max: 100,
                          onChanged: state.volume,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Open queue',
                        onPressed: () {
                          state.showQueue();
                          go(4);
                        },
                        icon: const Icon(Icons.queue_music_rounded),
                      ),
                      IconButton(
                        tooltip: 'Open lyrics',
                        onPressed: () => state.openPlayer(lyrics: true),
                        icon: const Icon(Icons.lyrics_outlined),
                      ),
                    ],
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        SizedBox.square(
                          dimension: artworkSize,
                          child: TrackArtwork(track, radius: AppRadius.artwork),
                        ),
                        const SizedBox(width: AppSpacing.x2),
                        Expanded(
                          child: InkWell(
                            onTap: state.openPlayer,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track['title'],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.bodyStrong,
                                ),
                                Text(
                                  track['artist'],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.caption.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        likeButton,
                        IconButton(
                          tooltip: playing ? 'Pause' : 'Play',
                          onPressed: state.toggle,
                          icon: Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Next',
                          onPressed: state.skip,
                          icon: const Icon(Icons.skip_next_rounded),
                        ),
                        if (wide)
                          IconButton(
                            tooltip: 'Open queue',
                            onPressed: () {
                              state.showQueue();
                              go(4);
                            },
                            icon: const Icon(Icons.queue_music_rounded),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(1),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 2,
                        semanticsLabel: 'Playback progress',
                      ),
                    ),
                  ],
                ),
        ),
      );
    },
  );
}
