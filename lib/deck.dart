part of 'studio.dart';

class NowDeck extends StatelessWidget {
  final StudioState? player;
  final VoidCallback expand;
  final bool full;
  const NowDeck(this.player, this.expand, {this.full = false, super.key});
  @override
  Widget build(BuildContext c) {
    final s = player;
    final t = s?.selection;
    if (t == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(c).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppRadius.sheet),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.graphic_eq_rounded,
              size: 22,
              color: Theme.of(c).colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text('Your DJ', style: AppType.title),
            const SizedBox(height: 6),
            Text(
              'Add music files and the DJ mixes them with smooth crossfades. Songs you pick from charts and search play here too.',
              style: AppType.body.copyWith(
                color: Theme.of(c).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: s?.files,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add audio'),
            ),
            if (full)
              TextButton(onPressed: expand, child: const Text('Back to music')),
          ],
        ),
      );
    }
    final art = artOf(t);
    final isPlaying = s?.deck?.state.playing ?? false;
    final liked = s?.widget.agent.votes[id(t)]?['like'] == true;
    final d = s?.duration ?? 0;
    final pos = s?.position ?? 0;
    final active = Theme.of(c).colorScheme.primary;

    final total = d > 0 ? d : ((t['seconds'] ?? 0) * 1000).toInt();
    final title = Text(
      t['title'],
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppType.title,
    );
    // The deck takes on the colour of the record that is playing.
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(c)
          ? Duration.zero
          : const Duration(milliseconds: 700),
      curve: Curves.easeInOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        border: Border.all(color: Colors.white.withValues(alpha: .07)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            tints[art % tints.length].withValues(alpha: .34),
            Theme.of(c).colorScheme.surfaceContainerLow,
          ],
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.graphic_eq_rounded, size: 18, color: active),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s?.now == null ? 'Ready to play' : 'Now playing',
                  style: AppType.bodyStrong,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: full ? 'Back to music' : 'Expand player',
                onPressed: expand,
                icon: Icon(
                  full
                      ? Icons.close_fullscreen_rounded
                      : Icons.open_in_full_rounded,
                  size: 17,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: full
                    ? (MediaQuery.sizeOf(c).width * .88).clamp(
                        180.0,
                        (MediaQuery.sizeOf(c).height - 420).clamp(180.0, 390.0),
                      )
                    : 290,
              ),
              child: AspectRatio(
                aspectRatio: 1,
                child: GestureDetector(
                  onTap: s?.openPlayer,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.artwork),
                    child: AnimatedSwitcher(
                      duration: MediaQuery.disableAnimationsOf(c)
                          ? Duration.zero
                          : AppMotion.page,
                      child: SizedBox.expand(
                        key: ValueKey(t['path']),
                        child: _Sleeve(t, isPlaying),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title,
                    const SizedBox(height: 2),
                    Text(
                      t['artist'],
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        color: Theme.of(c).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: liked ? 'Unlike song' : 'Like song',
                onPressed: s?.now == null ? null : () => s?.favorite(),
                icon: Icon(
                  liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_outline_rounded,
                  color: liked ? const Color(0xffff849c) : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          LayoutBuilder(
            builder: (_, box) {
              void seek(double x) =>
                  s?.seekFraction((x / box.maxWidth).clamp(0, 1));
              return Semantics(
                label: 'Seek',
                slider: true,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (e) => seek(e.localPosition.dx),
                    onHorizontalDragUpdate: (e) => seek(e.localPosition.dx),
                    child: CustomPaint(
                      size: Size(box.maxWidth, 36),
                      painter: Trace(
                        total > 0 ? pos / total : 0,
                        t['peaks'],
                        art,
                        active,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final n in [pos, total])
                Text(
                  '${n ~/ 60000}:${((n ~/ 1000) % 60).toString().padLeft(2, '0')}',
                  style: AppType.numeric.copyWith(
                    fontSize: 12,
                    color: Theme.of(c).colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'Shuffle',
                  onPressed: () => s?.toggleShuffle(),
                  icon: Icon(
                    Icons.shuffle_rounded,
                    size: 19,
                    color: s?.shuffle == true
                        ? Theme.of(c).colorScheme.primary
                        : shade(c, .62),
                  ),
                ),
                IconButton(
                  tooltip: 'Previous',
                  onPressed: () => s?.previous(),
                  icon: const Icon(Icons.skip_previous_rounded, size: 31),
                ),
                const SizedBox(width: 5),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xff191420),
                    minimumSize: Size.square(full ? 64 : 48),
                  ),
                  tooltip: isPlaying ? 'Pause' : 'Play',
                  onPressed: s?.loading == true ? null : () => s?.toggle(),
                  icon: s?.loading == true
                      ? const SizedBox.square(
                          dimension: 19,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 35,
                        ),
                ),
                const SizedBox(width: 5),
                IconButton(
                  tooltip: 'Next',
                  onPressed: () => s?.skip(),
                  icon: const Icon(Icons.skip_next_rounded, size: 31),
                ),
                IconButton(
                  tooltip: 'Repeat one',
                  onPressed: () => s?.toggleRepeat(),
                  icon: Icon(
                    s?.repeat == true
                        ? Icons.repeat_one_rounded
                        : Icons.repeat_rounded,
                    size: 19,
                    color: s?.repeat == true
                        ? Theme.of(c).colorScheme.primary
                        : shade(c, .62),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              IconButton(
                tooltip: 'Mute',
                visualDensity: VisualDensity.compact,
                onPressed: () => s?.volume(s.gain == 0 ? 65 : 0),
                icon: Icon(
                  (s?.gain ?? 0) == 0
                      ? Icons.volume_off_outlined
                      : Icons.volume_down_rounded,
                  size: 21,
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(c).copyWith(
                    trackHeight: 3,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 5,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 9,
                    ),
                  ),
                  child: Slider(
                    activeColor: active,
                    max: 100,
                    value: s?.gain ?? 65,
                    onChanged: (v) => s?.volume(v),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Sound controls',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.tune_rounded, size: 21),
                onPressed: () => s?.soundControls(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: s!.now == null
                      ? null
                      : () => s.openPlayer(lyrics: true),
                  icon: const Icon(Icons.lyrics_outlined, size: 18),
                  label: const Text('Lyrics'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: s.showQueue,
                  icon: const Icon(Icons.queue_music_rounded, size: 18),
                  label: const Text('Queue'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Full screen player',
                onPressed: s.openPlayer,
                icon: const Icon(Icons.open_in_full_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
