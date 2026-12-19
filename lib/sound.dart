part of 'studio.dart';

/// Open audio effects built from FFmpeg filters inside the player (libmpv).
/// Nothing here is Dolby Atmos, which is proprietary; spatial modes use open
/// stereo widening, crossfeed, echo and panning filters.
class SoundFx {
  static const bands = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
  static const presets = <String, List<double>>{
    'Flat': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    'Warm': [3, 3, 2, 1, 0, 0, -1, -1, -1.5, -2],
    'Vocal': [-2, -1, 0, 1, 2, 3, 3, 2, 0, -1],
    'Bright': [-1, -1, 0, 0, 0, 1, 2, 3, 4, 4],
    'Deep bass': [6, 5, 4, 2, 0, 0, 0, 0, 0, 0],
    'Rock': [4, 3, 2, 0, -1, -1, 1, 2, 3, 3],
    'Electronic': [5, 4, 1, 0, -2, 1, 0, 1, 4, 5],
    'Hip-hop': [5, 4, 2, 1, -1, -1, 1, 0, 1, 2],
    'Acoustic': [2, 2, 1, 1, 1, 0, 1, 2, 2, 1],
    'Lo-fi': [2, 2, 1, 0, 0, -1, -2, -4, -6, -8],
    'Podcast': [-4, -2, 0, 2, 3, 3, 2, 0, -2, -4],
  };
  static const spatialModes = {
    'Off': ('Stereo as recorded', Icons.speaker_rounded),
    'Wide': ('Pushes the stereo image outward', Icons.open_in_full_rounded),
    'Headphone surround': (
      'Crossfeed and width for a room-like sound in headphones',
      Icons.headphones_rounded,
    ),
    'Concert hall': (
      'Early reflections of a large room',
      Icons.stadium_rounded,
    ),
    '8D': ('Sound circles slowly around your head', Icons.threesixty_rounded),
  };
  static const vibes = {'Normal': 1.0, 'Slowed': .85, 'Nightcore': 1.25};

  List<double> eq = List.filled(10, 0);
  String preset = 'Flat', spatial = 'Off', vibe = 'Normal';
  double bass = 0;
  bool level = false, crystal = false, night = false, mono = false;

  SoundFx();

  factory SoundFx.fromJson(String? raw) {
    final fx = SoundFx();
    if (raw == null) return fx;
    try {
      final d = jsonDecode(raw) as Map;
      final e = (d['eq'] as List?)?.map((x) => (x as num).toDouble()).toList();
      if (e != null && e.length == 10) fx.eq = e;
      fx.preset = d['preset'] ?? 'Flat';
      fx.spatial = spatialModes.containsKey(d['spatial'])
          ? d['spatial']
          : 'Off';
      fx.vibe = vibes.containsKey(d['vibe']) ? d['vibe'] : 'Normal';
      fx.bass = (d['bass'] as num?)?.toDouble() ?? 0;
      fx.level = d['level'] == true;
      fx.crystal = d['crystal'] == true;
      fx.night = d['night'] == true;
      fx.mono = d['mono'] == true;
    } catch (_) {}
    return fx;
  }

  String toJson() => jsonEncode({
    'eq': eq,
    'preset': preset,
    'spatial': spatial,
    'vibe': vibe,
    'bass': bass,
    'level': level,
    'crystal': crystal,
    'night': night,
    'mono': mono,
  });

  bool get active =>
      eq.any((g) => g != 0) ||
      spatial != 'Off' ||
      vibe != 'Normal' ||
      bass > 0 ||
      level ||
      crystal ||
      night ||
      mono;

  /// The mpv `af` chain. [full] false keeps only the EQ, as a fallback for
  /// builds missing an optional filter.
  String chain({bool full = true}) {
    final f = <String>[
      for (final (i, g) in eq.indexed)
        if (g != 0) 'equalizer=f=${bands[i]}:t=o:w=1:g=${g.toStringAsFixed(1)}',
      if (full) ...[
        if (bass > 0) 'bass=g=${bass.toStringAsFixed(1)}:f=100',
        if (mono) 'pan=stereo|c0=.5*c0+.5*c1|c1=.5*c0+.5*c1',
        switch (spatial) {
          'Wide' => 'extrastereo=m=1.8',
          'Headphone surround' =>
            'stereowiden=delay=18:feedback=0.25:crossfeed=0.35:drymix=0.8',
          'Concert hall' => 'aecho=0.8:0.75:45|70:0.22|0.15',
          '8D' => 'apulsator=hz=0.08:amount=0.85',
          _ => '',
        },
        if (vibe == 'Slowed') 'aecho=0.8:0.6:60:0.25',
        if (crystal) 'crystalizer=i=1.6',
        if (night)
          'acompressor=threshold=0.08:ratio=4:attack=10:release=200:makeup=2.5',
        if (level) 'dynaudnorm=f=250:g=15',
      ],
    ].where((x) => x.isNotEmpty).toList();
    if (f.isEmpty) return '';
    // A limiter keeps boosted settings from clipping.
    return 'lavfi=[${[...f, 'alimiter=limit=0.95'].join(',')}]';
  }
}

/// Draws the EQ as a smooth glowing curve over the band sliders.
class _EqCurve extends CustomPainter {
  final List<double> gains;
  _EqCurve(this.gains);
  @override
  void paint(Canvas canvas, Size size) {
    final n = gains.length;
    Offset at(int i) => Offset(
      size.width * (i + .5) / n,
      size.height / 2 - gains[i] / 12 * size.height / 2 * .9,
    );
    final path = Path()..moveTo(0, at(0).dy);
    path.lineTo(at(0).dx, at(0).dy);
    for (var i = 0; i < n - 1; i++) {
      final a = at(i), b = at(i + 1);
      final mid = (a.dx + b.dx) / 2;
      path.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    path.lineTo(size.width, at(n - 1).dy);
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppPalette.brandOrange.withValues(alpha: .35),
            AppPalette.brandOrange.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = AppPalette.brandOrange
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 2),
    );
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      Paint()..color = Colors.white.withValues(alpha: .1),
    );
  }

  @override
  bool shouldRepaint(_EqCurve old) => true;
}

extension SoundPanel on StudioState {
  void saveFx() => store?.put('sound', fx.toJson());

  Future<void> applySound(Player p) async {
    final rate = speed * (SoundFx.vibes[fx.vibe] ?? 1);
    await p.setRate(rate);
    if (p.platform is! NativePlayer) return;
    final native = p.platform as NativePlayer;
    try {
      // Slowed and Nightcore shift pitch with speed, like the originals.
      await native.setProperty(
        'audio-pitch-correction',
        fx.vibe == 'Normal' ? 'yes' : 'no',
      );
      await native.setProperty('af', fx.chain());
    } catch (_) {
      try {
        await native.setProperty('af', fx.chain(full: false));
        tell('Some effects are not available on this device; EQ is on.');
      } catch (_) {
        tell('Audio effects are not available on this device.');
      }
    }
  }

  void _apply() {
    saveFx();
    if (deck != null) unawaited(applySound(deck!));
    changed();
  }

  Future<void> soundControls() {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    Widget body(BuildContext ctx, StateSetter refresh) {
      final scheme = Theme.of(ctx).colorScheme;
      void set(VoidCallback f) {
        refresh(f);
        _apply();
      }

      Widget heading(String t, [String? sub]) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t, style: AppType.title.copyWith(fontWeight: FontWeight.w800)),
            if (sub != null)
              Text(
                sub,
                style: AppType.caption.copyWith(color: scheme.onSurfaceVariant),
              ),
          ],
        ),
      );

      Widget toggle(
        String title,
        String sub,
        IconData icon,
        bool v,
        ValueChanged<bool> on,
      ) => AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.tile),
          color: v
              ? AppPalette.brandOrange.withValues(alpha: .14)
              : scheme.onSurface.withValues(alpha: .05),
          border: Border.all(
            color: v
                ? AppPalette.brandOrange.withValues(alpha: .5)
                : scheme.onSurface.withValues(alpha: .06),
          ),
        ),
        child: SwitchListTile(
          secondary: Icon(icon, color: v ? AppPalette.brandOrange : null),
          title: Text(title, style: AppType.bodyStrong),
          subtitle: Text(sub, style: AppType.caption),
          value: v,
          onChanged: on,
        ),
      );

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.graphic_eq_rounded,
                color: AppPalette.brandOrange,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Sound',
                  style: AppType.display.copyWith(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => set(() {
                  fx = SoundFx();
                  speed = 1;
                }),
                child: const Text('Reset'),
              ),
            ],
          ),
          heading('Equalizer', 'Pick a preset or drag any band'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 8,
              children: [
                for (final name in SoundFx.presets.keys)
                  ChoiceChip(
                    label: Text(name),
                    selected: fx.preset == name,
                    showCheckmark: false,
                    onSelected: (_) => set(() {
                      fx.preset = name;
                      fx.eq = [...SoundFx.presets[name]!];
                    }),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            height: 210,
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.card),
              color: Colors.black.withValues(alpha: .28),
              border: Border.all(color: Colors.white.withValues(alpha: .07)),
            ),
            child: Column(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: const Duration(milliseconds: 300),
                          key: ValueKey(fx.eq.join()),
                          builder: (_, _, _) =>
                              CustomPaint(painter: _EqCurve(fx.eq)),
                        ),
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < 10; i++)
                            Expanded(
                              child: RotatedBox(
                                quarterTurns: 3,
                                child: SliderTheme(
                                  data: SliderTheme.of(ctx).copyWith(
                                    trackHeight: 2,
                                    activeTrackColor: Colors.transparent,
                                    inactiveTrackColor: Colors.white.withValues(
                                      alpha: .08,
                                    ),
                                    thumbColor: AppPalette.bone,
                                    thumbShape: const RoundSliderThumbShape(
                                      enabledThumbRadius: 6,
                                    ),
                                  ),
                                  child: Slider(
                                    min: -12,
                                    max: 12,
                                    value: fx.eq[i],
                                    semanticFormatterCallback: (v) =>
                                        '${SoundFx.bands[i]} hertz ${v.toStringAsFixed(1)} decibels',
                                    onChanged: (v) => refresh(() {
                                      fx.eq[i] = (v * 2).round() / 2;
                                      fx.preset = 'Custom';
                                    }),
                                    onChangeEnd: (_) => _apply(),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    for (final b in SoundFx.bands)
                      Expanded(
                        child: Text(
                          b >= 1000 ? '${b ~/ 1000}k' : '$b',
                          textAlign: TextAlign.center,
                          style: AppType.caption.copyWith(
                            fontSize: 11,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          heading(
            'Spatial',
            'Open-source spatial effects for speakers and headphones',
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final e in SoundFx.spatialModes.entries)
                SizedBox(
                  width: 150,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.tile),
                    onTap: () => set(() => fx.spatial = e.key),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      height: 112,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.tile),
                        gradient: fx.spatial == e.key
                            ? const LinearGradient(
                                colors: [
                                  AppPalette.brandOrange,
                                  Color(0xff7a2a8c),
                                ],
                              )
                            : null,
                        color: fx.spatial == e.key
                            ? null
                            : scheme.onSurface.withValues(alpha: .06),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(e.value.$2, color: Colors.white),
                          const Spacer(),
                          Text(e.key, style: AppType.bodyStrong),
                          Text(
                            e.value.$1,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.caption.copyWith(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          heading('Bass boost · ${fx.bass.round()} dB'),
          Slider(
            max: 12,
            divisions: 12,
            value: fx.bass,
            onChanged: (v) => refresh(() => fx.bass = v),
            onChangeEnd: (_) => _apply(),
          ),
          heading('Enhance'),
          toggle(
            'Loudness leveller',
            'Keeps every song at a similar volume',
            Icons.equalizer_rounded,
            fx.level,
            (v) => set(() => fx.level = v),
          ),
          toggle(
            'Crystalizer',
            'Adds clarity and sparkle to compressed audio',
            Icons.auto_awesome_rounded,
            fx.crystal,
            (v) => set(() => fx.crystal = v),
          ),
          toggle(
            'Night mode',
            'Softens loud peaks so you can listen quietly',
            Icons.nightlight_round,
            fx.night,
            (v) => set(() => fx.night = v),
          ),
          toggle(
            'Mono',
            'Both ears hear the full mix',
            Icons.hearing_rounded,
            fx.mono,
            (v) => set(() => fx.mono = v),
          ),
          heading('Vibe and speed'),
          SegmentedButton<String>(
            segments: [
              for (final v in SoundFx.vibes.keys)
                ButtonSegment(value: v, label: Text(v)),
            ],
            selected: {fx.vibe},
            onSelectionChanged: (s) => set(() => fx.vibe = s.first),
          ),
          const SizedBox(height: 8),
          Text('Playback speed · ${speed.toStringAsFixed(2)}×'),
          Slider(
            min: .75,
            max: 1.5,
            divisions: 15,
            value: speed,
            onChanged: (v) => refresh(() => speed = v),
            onChangeEnd: (_) => _apply(),
          ),
          heading('DJ'),
          Text('Crossfade · $crossfade seconds'),
          Slider(
            min: 0,
            max: 10,
            divisions: 10,
            value: crossfade.toDouble(),
            onChanged: (v) => refresh(() => crossfade = v.round()),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final label in ['Silent', 'Title', 'Radio'])
                ChoiceChip(
                  label: Text('Voice: $label'),
                  selected: host == label,
                  onSelected: (_) => refresh(() => host = label),
                ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Match close tempos'),
            subtitle: const Text('Uses BPM and beat markers when available'),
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
                : (v) => refresh(() => store!.put('liveStems', v.toString())),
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
      );
    }

    Widget sheet(BuildContext ctx) => StatefulBuilder(
      builder: (ctx, refresh) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
        child: body(ctx, refresh),
      ),
    );

    if (wide) {
      // On desktop the panel slides in from the right as smoked glass.
      return showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Close sound',
        barrierColor: Colors.black.withValues(alpha: .35),
        transitionDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 320),
        pageBuilder: (ctx, _, _) => Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: 480,
              child: Glass(
                radius: AppRadius.island,
                tint: AppPalette.smoke,
                opacity: .82,
                clear: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: sheet(ctx),
                  ),
                ),
              ),
            ),
          ),
        ),
        transitionBuilder: (ctx, anim, _, child) => SlideTransition(
          position: Tween(
            begin: const Offset(.25, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: FadeTransition(opacity: anim, child: child),
        ),
      );
    }
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * .88,
          ),
          child: sheet(ctx),
        ),
      ),
    );
  }
}
