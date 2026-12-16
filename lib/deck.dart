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
      return Glass(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.graphic_eq_rounded, size: 25),
            const SizedBox(height: 18),
            const Text(
              'Your player',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text('Add music files to play them here.'),
            const SizedBox(height: 16),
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
    final active = dark(c) ? Colors.white : const Color(0xff34254d);
    final q = s?.previewQueue ?? [];
    final total = d > 0 ? d : ((t['seconds'] ?? 0) * 1000).toInt();
    final title = Text(
      t['title'],
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: full ? 27 : 21,
        fontWeight: FontWeight.w700,
        letterSpacing: -.7,
      ),
    );
    return Glass(
      radius: 28,
      opacity: dark(c) ? 0.065 : .20,
      tint: tints[art],
      padding: EdgeInsets.all(full ? 24 : 19),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.graphic_eq_rounded,
                size: 18,
                color: dark(c) ? tints[art] : active,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  s?.now == null ? 'Ready to play' : 'Now playing',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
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
          const SizedBox(height: 12),
          Align(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: full
                    ? (MediaQuery.sizeOf(c).height - 413).clamp(190.0, 390.0)
                    : 290,
              ),
              child: AspectRatio(
                aspectRatio: 1,
                child: GestureDetector(
                  onTap: expand,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 640),
                    decoration: BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: tints[art].withValues(
                            alpha: isPlaying ? 0.35 : .20,
                          ),
                          blurRadius: 40,
                          offset: const Offset(0, 10),
                        ),
                      ],
                      borderRadius: BorderRadius.circular(21),
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 460),
                      child: SizedBox.expand(
                        key: ValueKey(t['path']),
                        child: LiveCover(t, isPlaying),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 19),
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
                      style: TextStyle(color: shade(c, .66), fontSize: 14),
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
                  style: TextStyle(fontSize: 11, color: shade(c, .65)),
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
                    minimumSize: const Size.square(58),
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
          if (!full) ...[
            Divider(color: shade(c, .11), height: 25),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Up next',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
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
                  dimension: 40,
                  child: TrackArtwork(v, radius: 9),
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
    );
  }
}
