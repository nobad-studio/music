import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';

import 'package:material_ui/material_ui.dart';

import 'agent.dart';
import 'discovery.dart' show appleSearch;
import 'design/tokens.dart';

const tints = [
  Color(0xffa995c7),
  Color(0xffbd879b),
  Color(0xff789eb0),
  Color(0xffb49273),
  Color(0xff9189bb),
  Color(0xff72a69b),
];

enum AppMaterialMode { glass, tinted, solid }

final appMaterialMode = ValueNotifier(AppMaterialMode.glass);

int artOf(Data t) => t['art'] ?? (id(t).hashCode % 5 + 1);
bool dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color shade(BuildContext c, double alpha) =>
    (dark(c) ? Colors.white : const Color(0xff17102f)).withValues(alpha: alpha);

class FrostedMode extends InheritedWidget {
  final bool active;
  final AppMaterialMode mode;
  const FrostedMode(
    this.active, {
    required this.mode,
    required super.child,
    super.key,
  });
  static bool of(BuildContext context) =>
      (context.dependOnInheritedWidgetOfExactType<FrostedMode>()?.active ??
          false) ||
      modeOf(context) == AppMaterialMode.solid;
  static AppMaterialMode modeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FrostedMode>()?.mode ??
      AppMaterialMode.glass;
  @override
  bool updateShouldNotify(FrostedMode oldWidget) =>
      active != oldWidget.active || mode != oldWidget.mode;
}

class GlassPerformance extends StatefulWidget {
  final Widget child;
  const GlassPerformance({required this.child, super.key});
  @override
  State<GlassPerformance> createState() => _GlassPerformanceState();
}

class _GlassPerformanceState extends State<GlassPerformance> {
  bool _frosted = false;
  int _slow = 0, _fast = 0;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      SchedulerBinding.instance.addTimingsCallback(_measure);
    }
  }

  void _measure(List<ui.FrameTiming> frames) {
    for (final frame in frames) {
      final costly =
          frame.buildDuration.inMicroseconds > 16667 ||
          frame.rasterDuration.inMicroseconds > 16667;
      if (costly) {
        _slow++;
        _fast = 0;
      } else {
        _slow = math.max(0, _slow - 1);
        _fast++;
      }
    }
    if (!mounted) return;
    if (!_frosted && _slow >= 10) {
      setState(() => _frosted = true);
    }
    if (_frosted && _fast >= 180) {
      setState(() => _frosted = false);
    }
  }

  @override
  void dispose() {
    if (Platform.isAndroid) {
      SchedulerBinding.instance.removeTimingsCallback(_measure);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppMaterialMode>(
    valueListenable: appMaterialMode,
    child: widget.child,
    builder: (context, mode, child) =>
        FrostedMode(_frosted, mode: mode, child: child!),
  );
}

class Glass extends StatelessWidget {
  final Widget child;
  final double radius, opacity, blur;
  final EdgeInsetsGeometry padding;
  final Color? tint;

  /// See-through: the tint is not flattened onto the page surface, so the
  /// aura behind shows. High contrast still gets an opaque surface.
  final bool clear;
  const Glass({
    super.key,
    required this.child,
    this.clear = false,
    this.radius = AppRadius.card,
    this.opacity = .62,
    this.blur = AppGlass.blur,
    this.padding = EdgeInsets.zero,
    this.tint,
  });
  @override
  Widget build(BuildContext c) {
    final contrast = MediaQuery.highContrastOf(c);
    final surface = Theme.of(c).colorScheme.surface;
    final base =
        tint ??
        (dark(c) ? AppPalette.darkSurface3 : AppPalette.lightNeutral[4]);
    final frosted = FrostedMode.of(c);
    final r = BorderRadius.circular(radius);
    final liquid = clear && !contrast;
    final body = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        color: liquid
            ? base.withValues(alpha: opacity)
            : Color.alphaBlend(
                base.withValues(
                  alpha: opacity.clamp(AppGlass.tintMin, AppGlass.tintMax),
                ),
                surface,
              ),
        border: liquid
            ? null
            : Border.all(
                color: shade(
                  c,
                  contrast
                      ? .42
                      : (AppGlass.borderOpacityMin +
                                AppGlass.borderOpacityMax) /
                            2,
                ),
              ),
      ),
      child: Stack(
        children: [
          // Liquid glass: a soft sheen falls from the top-left, as light
          // would on a curved pane of water.
          if (liquid)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: r,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: const Alignment(.4, .4),
                      colors: [
                        Colors.white.withValues(alpha: .09),
                        Colors.white.withValues(alpha: .02),
                        Colors.white.withValues(alpha: 0),
                      ],
                      stops: const [0, .35, 1],
                    ),
                  ),
                ),
              ),
            ),
          // Rows inside keep their ink ripples above the tint.
          Material(
            type: MaterialType.transparency,
            child: Padding(padding: padding, child: child),
          ),
          if (liquid)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _LiquidEdge(radius)),
              ),
            )
          else
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 1,
              child: ColoredBox(color: Colors.white.withValues(alpha: .1)),
            ),
        ],
      ),
    );
    // Saturating what is behind makes colour bleed through like real glass.
    final filter = liquid
        ? ui.ImageFilter.compose(
            outer: const ColorFilter.matrix(_saturate),
            inner: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          )
        : ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur);
    return ClipRRect(
      borderRadius: r,
      child: blur == 0 || contrast || frosted
          ? body
          : BackdropFilter(filter: filter, child: body),
    );
  }
}

const _saturate = <double>[
  1.45, -.38, -.07, 0, 0, //
  -.12, 1.19, -.07, 0, 0, //
  -.12, -.38, 1.5, 0, 0, //
  0, 0, 0, 1, 0,
];

/// A rim of light: bright where light hits (top-left and bottom-right),
/// nearly clear on the other edges.
class _LiquidEdge extends CustomPainter {
  final double radius;
  _LiquidEdge(this.radius);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(.75);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .38),
            Colors.white.withValues(alpha: .06),
            Colors.white.withValues(alpha: .04),
            Colors.white.withValues(alpha: .2),
          ],
          stops: const [0, .3, .7, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_LiquidEdge old) => old.radius != radius;
}

class Atmosphere extends StatelessWidget {
  final int art;
  const Atmosphere(this.art, {super.key});
  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final tint = tints[art % tints.length];
    final mode = FrostedMode.modeOf(context);
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.state,
      color: mode == AppMaterialMode.tinted
          ? Color.alphaBlend(tint.withValues(alpha: .025), surface)
          : surface,
    );
  }
}

class Bars extends StatelessWidget {
  final bool active;
  final double size;
  const Bars({super.key, this.active = true, this.size = 23});
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: ShaderMask(
      shaderCallback: (rect) => LinearGradient(
        colors: [
          Theme.of(context).colorScheme.primary,
          Theme.of(context).colorScheme.primary,
        ],
      ).createShader(rect),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (int i = 0; i < 7; i++)
            Container(
              width: size * .093,
              height: size * [.27, .62, .93, .53, 1, .72, .34][i],
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(7),
              ),
            ),
        ],
      ),
    ),
  );
}

class TileHover extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const TileHover({super.key, required this.child, required this.onTap});
  @override
  State<TileHover> createState() => _Hover();
}

class _Hover extends State<TileHover> {
  bool hover = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => hover = true),
    onExit: (_) => setState(() => hover = false),
    child: GestureDetector(
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: hover && !MediaQuery.disableAnimationsOf(context) ? 1.01 : 1,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    ),
  );
}

class Trace extends CustomPainter {
  final double fraction;
  final List? peaks;
  final int art;
  final Color color;
  Trace(this.fraction, this.peaks, this.art, this.color);
  @override
  void paint(Canvas c, Size size) {
    final p = Paint()
      ..strokeWidth = 2.35
      ..strokeCap = StrokeCap.round;
    final n = (size.width / 4).floor();
    if (peaks == null || peaks!.isEmpty) {
      final mid = size.height / 2;
      final played = size.width * fraction.clamp(0.0, 1.0);
      c.drawLine(
        Offset(0, mid),
        Offset(size.width, mid),
        p..color = color.withValues(alpha: .3),
      );
      if (played > 0) {
        c.drawLine(Offset(0, mid), Offset(played, mid), p..color = color);
      }
      c.drawCircle(Offset(played, mid), 3.5, p..color = color);
      return;
    }
    for (int i = 0; i < n; i++) {
      final u = (i + .5) / n;
      final strength = (peaks![(peaks!.length * u).floor()] as num).toDouble();
      final h = math.max(1.0, strength * size.height * .47);
      final x = u * size.width;
      c.drawLine(
        Offset(x, size.height / 2 - h),
        Offset(x, size.height / 2 + h),
        p..color = color.withValues(alpha: u <= fraction ? 1 : .36),
      );
    }
  }

  @override
  bool shouldRepaint(Trace old) =>
      old.fraction != fraction ||
      old.peaks != peaks ||
      old.art != art ||
      old.color != color;
}

/// Image hosts of the music services the app reads from.
const _artHosts = [
  'mzstatic.com',
  'dzcdn.net',
  'audius.co',
  'ytimg.com',
  'scdn.co',
  'sndcdn.com',
  'coverartarchive.org',
  'archive.org',
  'bcbits.com',
  'wikimedia.org',
];

ImageProvider? artworkProvider(Data track) {
  final file = track['cover'];
  if (file is String) return FileImage(File(file));
  final found = _artFound[_artKey(track)];
  final remote = Uri.tryParse(track['artwork']?.toString() ?? found ?? '');
  if (remote != null &&
      remote.scheme == 'https' &&
      remote.host.isNotEmpty &&
      // Covers from a service we fetched (e.g. Audius nodes) or a known CDN.
      (track['source'] != null ||
          found != null ||
          _artHosts.any(
            (h) => remote.host == h || remote.host.endsWith('.$h'),
          ))) {
    return NetworkImage(remote.toString());
  }
  return null;
}

String _artKey(Data t) => '${t['artist']}|${t['title']}'.toLowerCase();
final _artFound = <String, String?>{};
final _artTried = <String>{};
Future<void> _artQueue = Future.value();

/// Online cover lookups stay off under `flutter test`.
final artworkLookup = !Platform.environment.containsKey('FLUTTER_TEST');

/// Looks up a missing cover on Apple Music, one request at a time so the
/// service is not flooded when a long list scrolls by.
Future<void> _findCover(Data t) {
  final key = _artKey(t);
  if (!_artTried.add(key)) return Future.value();
  return _artQueue = _artQueue.then((_) async {
    try {
      final hits = await appleSearch('${t['artist']} ${t['title']}', limit: 4);
      final match =
          hits.where((h) => id(h) == id(t)).firstOrNull ??
          hits
              .where((h) => clean(h['artist']) == clean(t['artist']))
              .firstOrNull;
      _artFound[key] = match?['artwork'];
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 250));
  });
}

class TrackArtwork extends StatefulWidget {
  final Data track;
  final double radius;
  const TrackArtwork(this.track, {this.radius = 9, super.key});
  @override
  State<TrackArtwork> createState() => _TrackArtworkState();
}

class _TrackArtworkState extends State<TrackArtwork> {
  Data get track => widget.track;
  double get radius => widget.radius;

  @override
  void initState() {
    super.initState();
    _maybeFind();
  }

  @override
  void didUpdateWidget(TrackArtwork old) {
    super.didUpdateWidget(old);
    if (_artKey(old.track) != _artKey(track)) _maybeFind();
  }

  void _maybeFind() {
    if (!artworkLookup ||
        artworkProvider(track) != null ||
        '${track['artist'] ?? ''}'.isEmpty ||
        '${track['title'] ?? ''}'.isEmpty ||
        _artTried.contains(_artKey(track))) {
      return;
    }
    _findCover(track).then((_) {
      if (mounted && _artFound[_artKey(track)] != null) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final hash = _stableHash('${track['artist']}|${track['title']}');
    final colors = [
      const Color(0xff283a38),
      const Color(0xff3a3444),
      const Color(0xff45372e),
      const Color(0xff293844),
      const Color(0xff44343a),
    ];
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors[hash % colors.length],
            Theme.of(context).colorScheme.surfaceContainerHighest,
          ],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.graphic_eq_rounded,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .7),
          size: 20,
        ),
      ),
    );
    final artwork = artworkProvider(track);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: artwork == null
          ? fallback
          : Image(
              image: artwork,
              fit: BoxFit.cover,
              frameBuilder: (context, child, frame, synchronous) {
                if (synchronous) return child;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    fallback,
                    AnimatedOpacity(
                      opacity: frame == null ? 0 : 1,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : AppMotion.state,
                      curve: AppMotion.enter,
                      child: child,
                    ),
                  ],
                );
              },
              errorBuilder: (_, error, trace) => fallback,
            ),
    );
  }
}

int _stableHash(String value) {
  var hash = 0x811c9dc5;
  for (final unit in value.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash;
}

/// The ambient light behind the glass. Its colours come from the current
/// album art and drift to the next track's colours when the track changes.
/// It only animates on that change, so idle playback costs nothing.
class Aura extends StatefulWidget {
  final Data? track;
  const Aura(this.track, {super.key});
  @override
  State<Aura> createState() => _AuraState();
}

class _AuraState extends State<Aura> {
  static final _cache = <String, (Color, Color)>{};
  static const _idle = (AppPalette.brandOrange, Color(0xff4a1f5c));
  (Color, Color) colors = _idle;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(Aura old) {
    super.didUpdateWidget(old);
    final before = old.track == null ? null : id(old.track!);
    final after = widget.track == null ? null : id(widget.track!);
    if (before != after) _resolve();
  }

  Future<void> _resolve() async {
    final track = widget.track;
    if (track == null) {
      setState(() => colors = _idle);
      return;
    }
    final key = id(track);
    final cached = _cache[key];
    if (cached != null) {
      setState(() => colors = cached);
      return;
    }
    // Instant fallback from the track's tint, then the real artwork colours.
    final tint = tints[artOf(track) % tints.length];
    setState(() => colors = (tint, AppPalette.brandOrange));
    final provider = artworkProvider(track);
    if (provider == null) return;
    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: provider,
        brightness: Brightness.dark,
      );
      final found = (scheme.primary, scheme.tertiary);
      _cache[key] = found;
      if (mounted && widget.track != null && id(widget.track!) == key) {
        setState(() => colors = found);
      }
    } catch (_) {
      // Unreadable artwork keeps the tint fallback.
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = FrostedMode.modeOf(context);
    final surface = Theme.of(context).colorScheme.surface;
    if (mode == AppMaterialMode.solid || MediaQuery.highContrastOf(context)) {
      return ColoredBox(color: surface);
    }
    final still = MediaQuery.disableAnimationsOf(context);
    final duration = still ? Duration.zero : const Duration(milliseconds: 1400);
    // Each track places its light slightly differently.
    final seed = widget.track == null ? 0 : id(widget.track!).hashCode;
    final x = ((seed % 7) - 3) / 6, y = (((seed ~/ 7) % 5) - 2) / 5;
    Widget glow(Color c, Alignment at, double radius, double alpha) =>
        AnimatedContainer(
          duration: duration,
          curve: Curves.easeInOutCubic,
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: at,
              radius: radius,
              colors: [
                c.withValues(alpha: alpha),
                c.withValues(alpha: 0),
              ],
            ),
          ),
        );
    return ColoredBox(
      color: surface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          glow(colors.$1, Alignment(-.7 + x * .4, -.9 + y * .3), 1.1, .30),
          glow(colors.$2, Alignment(.8 - x * .3, .9 - y * .3), 1.0, .22),
        ],
      ),
    );
  }
}

/// A small pill saying how a song plays here: Full track, YouTube,
/// Preview, On this device or Album.
class PlayBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final bool solid, compact;
  const PlayBadge(
    this.label,
    this.color, {
    this.icon,
    this.solid = false,
    this.compact = false,
    super.key,
  });
  @override
  Widget build(BuildContext context) => compact
      ? Tooltip(
          message: label,
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              color: color.withValues(alpha: .16),
              border: Border.all(color: color.withValues(alpha: .5)),
            ),
            child: Icon(icon ?? Icons.circle, size: 11, color: color),
          ),
        )
      : Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            color: solid
                ? Colors.black.withValues(alpha: .66)
                : color.withValues(alpha: .14),
            border: Border.all(color: color.withValues(alpha: .5)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 11, color: color),
                const SizedBox(width: 3),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .2,
                  height: 1.3,
                  color: Color.lerp(color, Colors.white, .45),
                ),
              ),
            ],
          ),
        );
}
