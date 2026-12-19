part of 'studio.dart';

Duration _motion(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: ms);

class _Sleeve extends StatelessWidget {
  final Data track;
  final bool playing;
  const _Sleeve(this.track, this.playing);
  @override
  Widget build(BuildContext context) {
    if (artworkProvider(track) != null) return LiveCover(track, playing);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Image.asset(
        'assets/stage.png',
        fit: BoxFit.cover,
        alignment: const Alignment(.82, 0),
        excludeFromSemantics: true,
      ),
    );
  }
}

class _ListeningRoom extends StatefulWidget {
  final StudioState studio;
  final bool lyrics;
  const _ListeningRoom(this.studio, this.lyrics);
  @override
  State<_ListeningRoom> createState() => _ListeningRoomState();
}

class _ListeningRoomState extends State<_ListeningRoom> {
  late bool lyrics = widget.lyrics;
  double? scrub;
  StudioState get studio => widget.studio;
  void close() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: studio.widget.playback,
    builder: (context, _, _) {
      final s = studio;
      final track = s.selection;
      if (track == null || !s.mounted) {
        return Material(
          child: Center(
            child: TextButton(
              onPressed: close,
              child: const Text('Back to music'),
            ),
          ),
        );
      }
      final playing = s.deck?.state.playing == true;
      final size = MediaQuery.sizeOf(context);
      final wide = size.width >= 800 && size.height >= 460;
      final compact = size.height < 600;
      final controls = _transport(context, playing, wide, compact);
      final cover = GestureDetector(
        onHorizontalDragEnd: (e) {
          final speed = e.primaryVelocity ?? 0;
          if (speed > 240) s.previous();
          if (speed < -240) s.skip();
        },
        onVerticalDragEnd: (e) {
          if ((e.primaryVelocity ?? 0) > 320) close();
        },
        child: Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: AnimatedScale(
              scale: playing ? 1 : .975,
              duration: _motion(context, 360),
              curve: Curves.easeOutCubic,
              child: AnimatedSwitcher(
                duration: _motion(context, 330),
                child: SizedBox.expand(
                  key: ValueKey(track['path']),
                  child: _Sleeve(track, playing),
                ),
              ),
            ),
          ),
        ),
      );
      final words = Column(
        children: [
          if (s.now != null) _LyricActions(s),
          if (s.lines.isEmpty)
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Text(
                    s.now == null
                        ? 'Start playback to load lyrics.'
                        : s.note.isNotEmpty
                        ? s.note
                        : 'Attach a lyrics file or search LRCLIB for this recording.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            )
          else
            Expanded(child: _LyricScroll(s, key: ValueKey(s.revision))),
        ],
      );
      final details = Row(
        children: [
          if (lyrics && !wide) ...[
            SizedBox.square(dimension: 42, child: TrackArtwork(track)),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  track['title'],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: wide ? 24 : 20,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.35,
                  ),
                ),
                Text(
                  track['artist'],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, color: shade(context, .74)),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Favorite',
            onPressed: s.now == null ? null : s.favorite,
            icon: Icon(
              s.widget.agent.votes[id(track)]?['like'] == true
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
            ),
          ),
        ],
      );
      final output = Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        padding: EdgeInsets.all(compact ? 8 : 12),
        child: controls,
      );
      final info = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          details,
          SizedBox(height: compact ? 6 : 16),
          output,
        ],
      );
      final panel = AnimatedSwitcher(
        duration: _motion(context, 300),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        child: KeyedSubtree(
          key: ValueKey(lyrics),
          child: lyrics ? words : cover,
        ),
      );
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): close,
          const SingleActivator(LogicalKeyboardKey.space): s.toggle,
          const SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
              s.skip,
          const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
              s.previous,
        },
        child: Focus(
          autofocus: true,
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            child: AnimatedContainer(
              duration: _motion(context, 220),
              color: Theme.of(context).colorScheme.surface,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (artworkProvider(track) != null &&
                      !FrostedMode.of(context) &&
                      !MediaQuery.highContrastOf(context))
                    Positioned.fill(
                      child: IgnorePointer(
                        child: RepaintBoundary(
                          child: Opacity(
                            opacity: dark(context) ? .07 : .04,
                            child: ImageFiltered(
                              imageFilter: ui.ImageFilter.blur(
                                sigmaX: 24,
                                sigmaY: 24,
                              ),
                              child: Image(
                                image: ResizeImage.resizeIfNeeded(
                                  160,
                                  null,
                                  artworkProvider(track)!,
                                ),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  SafeArea(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1320),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: wide ? 42 : 16,
                            vertical: compact ? 4 : 12,
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  IconButton(
                                    tooltip: 'Minimize player',
                                    onPressed: close,
                                    icon: const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 30,
                                    ),
                                  ),
                                  const SizedBox(width: 42),
                                  Expanded(
                                    child: Center(
                                      child: Text(
                                        lyrics ? 'Lyrics' : 'Now playing',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: lyrics
                                        ? 'Show artwork'
                                        : 'Show lyrics',
                                    isSelected: lyrics,
                                    onPressed: () =>
                                        setState(() => lyrics = !lyrics),
                                    icon: Icon(
                                      lyrics
                                          ? Icons.album_outlined
                                          : Icons.lyrics_outlined,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Sound controls',
                                    onPressed: s.soundControls,
                                    icon: const Icon(Icons.tune_rounded),
                                  ),
                                ],
                              ),
                              SizedBox(height: compact ? 4 : 14),
                              Expanded(
                                child: LayoutBuilder(
                                  builder: (context, box) {
                                    if (wide) {
                                      return Row(
                                        children: [
                                          Expanded(
                                            flex: 5,
                                            child: Padding(
                                              padding: const EdgeInsets.all(16),
                                              child: cover,
                                            ),
                                          ),
                                          const SizedBox(width: 36),
                                          Expanded(
                                            flex: 6,
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                if (lyrics)
                                                  Expanded(
                                                    child:
                                                        TweenAnimationBuilder<
                                                          double
                                                        >(
                                                          tween: Tween(
                                                            begin: 0,
                                                            end: 1,
                                                          ),
                                                          duration: _motion(
                                                            context,
                                                            325,
                                                          ),
                                                          curve: Curves
                                                              .easeOutCubic,
                                                          builder:
                                                              (
                                                                _,
                                                                value,
                                                                child,
                                                              ) => Opacity(
                                                                opacity: value,
                                                                child: Transform.translate(
                                                                  offset: Offset(
                                                                    0,
                                                                    20 *
                                                                        (1 -
                                                                            value),
                                                                  ),
                                                                  child: child,
                                                                ),
                                                              ),
                                                          child: words,
                                                        ),
                                                  ),
                                                if (lyrics)
                                                  const SizedBox(height: 16),
                                                Flexible(
                                                  fit: FlexFit.loose,
                                                  child: SingleChildScrollView(
                                                    child: info,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      );
                                    }
                                    final short =
                                        box.maxHeight < 440 ||
                                        MediaQuery.textScalerOf(context)
                                                .scale(16) >
                                            22;
                                    if (short) {
                                      return ListView(
                                        children: [
                                          SizedBox(
                                            height: max(
                                              230,
                                              box.maxHeight * .64,
                                            ),
                                            child: panel,
                                          ),
                                          const SizedBox(height: 10),
                                          info,
                                        ],
                                      );
                                    }
                                    return Column(
                                      children: [
                                        Expanded(child: panel),
                                        const SizedBox(height: 18),
                                        info,
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _transport(
    BuildContext context,
    bool playing,
    bool wide,
    bool compact,
  ) {
    final s = studio;
    final duration = s.duration;
    final fraction =
        scrub ?? (duration > 0 ? (s.position / duration).clamp(0.0, 1.0) : 0.0);
    final elapsed = (duration * fraction).round();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            double ratio(double x) => (x / box.maxWidth).clamp(0.0, 1.0);
            return Semantics(
              label: 'Track position',
              value: s.time(elapsed),
              increasedValue: s.time(
                (duration * (fraction + .05).clamp(0, 1)).round(),
              ),
              decreasedValue: s.time(
                (duration * (fraction - .05).clamp(0, 1)).round(),
              ),
              slider: true,
              onIncrease: () => s.seekFraction((fraction + .05).clamp(0, 1)),
              onDecrease: () => s.seekFraction((fraction - .05).clamp(0, 1)),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (e) => s.seekFraction(ratio(e.localPosition.dx)),
                  onHorizontalDragUpdate: (e) =>
                      setState(() => scrub = ratio(e.localPosition.dx)),
                  onHorizontalDragCancel: () => setState(() => scrub = null),
                  onHorizontalDragEnd: (_) {
                    if (scrub != null) s.seekFraction(scrub!);
                    setState(() => scrub = null);
                  },
                  child: CustomPaint(
                    size: Size(box.maxWidth, compact ? 26 : 38),
                    painter: Trace(
                      fraction,
                      s.selection?['peaks'],
                      artOf(s.selection!),
                      shade(context, .96),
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
            for (final ms in [elapsed, duration])
              Text(
                s.time(ms),
                style: TextStyle(
                  color: shade(context, .72),
                  fontSize: 12,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              IconButton(
                tooltip: 'Shuffle',
                isSelected: s.shuffle,
                onPressed: s.toggleShuffle,
                icon: Icon(
                  Icons.shuffle_rounded,
                  color: s.shuffle
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
              ),
              IconButton(
                tooltip: 'Previous',
                onPressed: s.previous,
                icon: const Icon(Icons.skip_previous_rounded, size: 34),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: shade(context, 1),
                    foregroundColor: dark(context)
                        ? Colors.black
                        : Colors.white,
                    minimumSize: const Size.square(62),
                  ),
                  tooltip: playing ? 'Pause' : 'Play',
                  onPressed: s.toggle,
                  icon: Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 38,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next',
                onPressed: s.skip,
                icon: const Icon(Icons.skip_next_rounded, size: 34),
              ),
              IconButton(
                tooltip: 'Repeat one',
                onPressed: s.toggleRepeat,
                icon: Icon(
                  s.repeat ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                  color: s.repeat
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
              ),
            ],
          ),
        ),
        if (wide)
          Row(
            children: [
              IconButton(
                tooltip: 'Mute',
                onPressed: () => s.volume(s.gain == 0 ? 65 : 0),
                icon: Icon(
                  s.gain == 0
                      ? Icons.volume_off_rounded
                      : Icons.volume_down_rounded,
                ),
              ),
              Expanded(
                child: Slider(
                  value: s.gain.clamp(0, 100),
                  max: 100,
                  onChanged: s.volume,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _LyricActions extends StatelessWidget {
  final StudioState studio;
  const _LyricActions(this.studio);
  @override
  Widget build(BuildContext context) {
    final s = studio;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.center,
      children: [
        IconButton(
          tooltip: 'Attach lyrics',
          onPressed: s.attachLyrics,
          icon: const Icon(Icons.note_add_outlined),
        ),
        TextButton(
          onPressed: s.duration > 0
              ? () async {
                  await s.getLyrics(true);
                  if (s.mounted) s.changed();
                }
              : null,
          child: const Text('LRCLIB ↗'),
        ),
        if (s.lines.any((l) => l.ms >= 0)) ...[
          IconButton(
            tooltip: 'Earlier by 50 ms',
            onPressed: () => s.setLyricsOffset(s.offset - 50),
            icon: const Icon(Icons.remove_rounded),
          ),
          Text('${s.offset} ms', style: const TextStyle(fontSize: 13)),
          IconButton(
            tooltip: 'Later by 50 ms',
            onPressed: () => s.setLyricsOffset(s.offset + 50),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ],
    );
  }
}

class _LyricScroll extends StatefulWidget {
  final StudioState studio;
  const _LyricScroll(this.studio, {super.key});
  @override
  State<_LyricScroll> createState() => _LyricScrollState();
}

class _LyricScrollState extends State<_LyricScroll> {
  final scroll = ScrollController();
  final currentKey = GlobalKey();
  bool follow = true;
  int previous = -2;
  Size? viewport;
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  /// Lines without word timing still fill left to right as they are sung:
  /// the sweep follows the time until the next line.
  Widget _sweep(BuildContext context, StudioState s, int i, String text) {
    final lines = s.lines;
    final start = lines[i].ms;
    final end = i + 1 < lines.length && lines[i + 1].ms > start
        ? lines[i + 1].ms
        : start + 4000;
    final t = ((s.position + s.offset - start) / max(1, end - start)).clamp(
      0.0,
      1.0,
    );
    if (MediaQuery.disableAnimationsOf(context)) return Text(text);
    final lit = shade(context, 1), dim = shade(context, .5);
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => LinearGradient(
        colors: [lit, lit, dim, dim],
        stops: [0, t, (t + .04).clamp(0, 1), 1],
      ).createShader(r),
      child: Text(text),
    );
  }

  void centerCurrent() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !follow || !scroll.hasClients) return;
      final current = currentKey.currentContext?.findRenderObject();
      if (current == null || !current.attached) return;
      scroll.position.ensureVisible(
        current,
        alignment: .4,
        duration: _motion(context, 340),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.studio;
    final active = s.active;
    final lines = s.lines;
    return LayoutBuilder(
      builder: (context, box) {
        if (active != previous || viewport != box.biggest) {
          previous = active;
          viewport = box.biggest;
          if (active >= 0 && follow) centerCurrent();
        }
        final timed = active >= 0;
        final font = box.maxWidth >= 460 ? 32.0 : 26.0;
        Widget row(int i) {
          final line = lines[i];
          final highlighted = active == i;
          return AnimatedScale(
            key: highlighted ? currentKey : null,
            scale: highlighted || !timed ? 1 : .96,
            alignment: Alignment.centerLeft,
            duration: _motion(context, 260),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              // Long-press keeps a line: it is copied to share anywhere.
              onLongPress: line.text.isEmpty
                  ? null
                  : () {
                      Clipboard.setData(
                        ClipboardData(
                          text:
                              '"${line.text}"\n${s.now?['artist'] ?? ''} – ${s.now?['title'] ?? ''}',
                        ),
                      );
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        const SnackBar(content: Text('Lyric copied')),
                      );
                    },
              onTap: line.ms < 0
                  ? null
                  : () {
                      setState(() => follow = true);
                      s.deck?.seek(
                        Duration(milliseconds: max(0, line.ms - s.offset)),
                      );
                      centerCurrent();
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 11,
                  horizontal: 8,
                ),
                child: AnimatedDefaultTextStyle(
                  duration: _motion(context, 220),
                  style: Theme.of(context).textTheme.headlineSmall!.copyWith(
                    fontSize: highlighted ? font : font * .72,
                    height: 1.25,
                    letterSpacing: -.25,
                    fontWeight: FontWeight.w700,
                    color: shade(
                      context,
                      highlighted || !timed
                          ? 1
                          : MediaQuery.highContrastOf(context)
                          ? .85
                          : .4,
                    ),
                  ),
                  child: highlighted && line.words.isNotEmpty
                      ? Text.rich(
                          TextSpan(
                            children: [
                              for (final word in line.words)
                                TextSpan(
                                  text: word.$2,
                                  style: TextStyle(
                                    color: word.$1 <= s.position + s.offset
                                        ? shade(context, 1)
                                        : shade(context, .54),
                                  ),
                                ),
                            ],
                          ),
                        )
                      : highlighted && line.ms >= 0
                      ? _sweep(
                          context,
                          s,
                          i,
                          line.text.isEmpty ? '♪' : line.text,
                        )
                      : Text(line.text.isEmpty ? '♪' : line.text),
                ),
              ),
            ),
          );
        }

        return Stack(
          children: [
            Positioned.fill(
              child: NotificationListener<UserScrollNotification>(
                onNotification: (event) {
                  if (event.direction != ScrollDirection.idle &&
                      follow &&
                      timed) {
                    setState(() => follow = false);
                  }
                  return false;
                },
                child: SingleChildScrollView(
                  controller: scroll,
                  padding: EdgeInsets.only(
                    top: timed ? box.maxHeight * .32 : 6,
                    bottom: box.maxHeight * .5,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [for (var i = 0; i < lines.length; i++) row(i)],
                  ),
                ),
              ),
            ),
            if (!follow && timed)
              Align(
                alignment: Alignment.bottomCenter,
                child: FilledButton.tonalIcon(
                  onPressed: () {
                    setState(() => follow = true);
                    centerCurrent();
                  },
                  icon: const Icon(Icons.my_location_rounded, size: 16),
                  label: const Text('Follow lyrics'),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Synced lyrics that follow playback; used by the Now playing panel.
class LyricsPane extends StatelessWidget {
  final StudioState studio;
  const LyricsPane(this.studio, {super.key});
  @override
  Widget build(BuildContext context) => _LyricScroll(studio);
}
