part of 'studio.dart';

class NowDeck extends StatelessWidget {
  final StudioState? player;
  final VoidCallback expand;
  final bool full;
  final double? artExtent;
  const NowDeck(
    this.player,
    this.expand, {
    this.full = false,
    this.artExtent,
    super.key,
  });
  @override
  Widget build(BuildContext c) {
    final s = player;
    final t = s?.selection;
    final scheme = Theme.of(c).colorScheme;
    final accent = scheme.primary;
    final quiet = scheme.onSurfaceVariant;
    final surface = scheme.surface;
    if (t == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.graphic_eq_rounded, size: 20, color: accent),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Nothing playing',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Add a track to start listening.',
              style: TextStyle(color: quiet, fontSize: 13),
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: s?.files,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add audio'),
                ),
                if (full)
                  TextButton(
                    onPressed: expand,
                    child: const Text('Back to music'),
                  ),
              ],
            ),
          ],
        ),
      );
    }
    final art = artOf(t);
    final isPlaying = s?.deck?.state.playing ?? false;
    final liked = s?.widget.agent.votes[id(t)]?['like'] == true;
    final d = s?.duration ?? 0;
    final pos = s?.position ?? 0;
    final active = scheme.onSurface;
    final q = s?.previewQueue ?? [];
    final total = d > 0 ? d : ((t['seconds'] ?? 0) * 1000).toInt();
    final title = Text(
      t['title'],
      maxLines: full ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: full ? 20 : 16,
        fontWeight: FontWeight.w700,
        letterSpacing: -.25,
      ),
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(c);
    return Material(
      color: full ? Colors.transparent : surface,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: full ? 0 : 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.graphic_eq_rounded, size: 18, color: accent),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    s?.now == null ? 'READY TO PLAY' : 'NOW PLAYING',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                      letterSpacing: 1,
                    ),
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
            const SizedBox(height: 2),
            Align(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: artExtent ?? (full ? 168 : 112),
                ),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: GestureDetector(
                    onTap: s?.openPlayer,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(full ? 10 : 7),
                      child: AnimatedSwitcher(
                        duration: reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        child: SizedBox.expand(
                          key: ValueKey(t['path']),
                          child: LiveCover(t, isPlaying && !reduceMotion),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      title,
                      const SizedBox(height: 3),
                      Text(
                        t['artist'],
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: quiet, fontSize: 14),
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
                    color: liked ? accent : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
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
                    style: TextStyle(fontSize: 11, color: shade(c, .65)),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (_, box) {
                final transportStyle = IconButton.styleFrom(
                  fixedSize: const Size.square(48),
                  tapTargetSize: MaterialTapTargetSize.padded,
                  visualDensity: VisualDensity.standard,
                );
                final buttons = <Widget>[
                  IconButton(
                    style: transportStyle,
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
                    style: transportStyle,
                    tooltip: 'Previous',
                    onPressed: () => s?.previous(),
                    icon: const Icon(Icons.skip_previous_rounded, size: 24),
                  ),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: active,
                      foregroundColor: surface,
                      fixedSize: const Size.square(48),
                      tapTargetSize: MaterialTapTargetSize.padded,
                      visualDensity: VisualDensity.standard,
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
                            size: 27,
                          ),
                  ),
                  IconButton(
                    style: transportStyle,
                    tooltip: 'Next',
                    onPressed: () => s?.skip(),
                    icon: const Icon(Icons.skip_next_rounded, size: 24),
                  ),
                  IconButton(
                    style: transportStyle,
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
                ];
                if (box.maxWidth < 240) {
                  return Wrap(
                    alignment: WrapAlignment.center,
                    children: buttons,
                  );
                }
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: buttons,
                );
              },
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                IconButton(
                  tooltip: 'Mute',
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
                  icon: const Icon(Icons.tune_rounded, size: 19),
                  onPressed: () => s?.soundControls(),
                ),
              ],
            ),
            if (!full) ...[
              Divider(color: shade(c, .11), height: 13),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Up next',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      s?.showQueue();
                      expand();
                    },
                    child: const Text('Queue'),
                  ),
                ],
              ),
              for (final v in q.take(4))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: SizedBox.square(
                    dimension: 32,
                    child: TrackArtwork(v, radius: 5),
                  ),
                  title: Text(
                    v['title'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    v['artist'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => s?.play(v),
                  trailing: const Icon(Icons.play_arrow_rounded, size: 17),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
