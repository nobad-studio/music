import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';

import 'package:material_ui/material_ui.dart';

import 'agent.dart';

const tints = [
  Color(0xffc594ed),
  Color(0xfff182ae),
  Color(0xff77c8fa),
  Color(0xffffb377),
  Color(0xffb0a1ff),
  Color(0xff73dbce),
];
int artOf(Data t) => t['art'] ?? (id(t).hashCode % 5 + 1);
bool dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color shade(BuildContext c, double alpha) =>
    (dark(c) ? Colors.white : const Color(0xff17102f)).withValues(alpha: alpha);

class FrostedMode extends InheritedWidget {
  final bool active;
  const FrostedMode(this.active, {required super.child, super.key});
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FrostedMode>()?.active ??
      false;
  @override
  bool updateShouldNotify(FrostedMode oldWidget) => active != oldWidget.active;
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
  Widget build(BuildContext context) =>
      FrostedMode(_frosted, child: widget.child);
}

class Glass extends StatelessWidget {
  final Widget child;
  final double radius, opacity, blur;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  const Glass({
    super.key,
    required this.child,
    this.radius = 26,
    this.opacity = .08,
    this.blur = 22,
    this.padding = EdgeInsets.zero,
    this.tint,
  });
  @override
  Widget build(BuildContext c) {
    final contrast = MediaQuery.highContrastOf(c),
        base = dark(c) ? Colors.white : const Color(0xfffcfaff);
    final frosted = FrostedMode.of(c);
    final r = BorderRadius.circular(radius);
    final body = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            (tint ?? base).withValues(alpha: opacity + (dark(c) ? 0.075 : .45)),
            base.withValues(alpha: opacity + (dark(c) ? 0 : .26)),
            base.withValues(alpha: opacity + .035),
          ],
        ),
        border: Border.all(color: shade(c, contrast ? 0.42 : .115)),
      ),
      child: Padding(padding: padding, child: child),
    );
    return ClipRRect(
      borderRadius: r,
      child: blur == 0 || contrast || frosted
          ? body
          : BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: body,
            ),
    );
  }
}

class Atmosphere extends StatelessWidget {
  final int art;
  const Atmosphere(this.art, {super.key});
  @override
  Widget build(BuildContext c) => AnimatedContainer(
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(c) ? 0 : 750,
    ),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark(c)
            ? [
                const Color(0xff191829),
                const Color(0xff11101f),
                const Color(0xff0d101a),
              ]
            : [
                const Color(0xffefebff),
                const Color(0xfff9f5fa),
                const Color(0xffd2e2f8),
              ],
      ),
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        for (final spot in [
          (const Alignment(.95, -.8), tints[art]),
          (const Alignment(-1, -1), const Color(0xff7451c6)),
          (const Alignment(.45, 1.35), const Color(0xff3767ac)),
        ])
          AnimatedContainer(
            duration: const Duration(milliseconds: 720),
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: spot.$1,
                radius: .91,
                colors: [
                  spot.$2.withValues(alpha: dark(c) ? 0.29 : .20),
                  spot.$2.withValues(alpha: 0),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class Bars extends StatelessWidget {
  final bool active;
  final double size;
  const Bars({super.key, this.active = true, this.size = 23});
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: ShaderMask(
      shaderCallback: (rect) => const LinearGradient(
        colors: [Color(0xffb3ffff), Color(0xffc4a5ff), Color(0xffffaad7)],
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
        scale: hover && !MediaQuery.disableAnimationsOf(context) ? 1.028 : 1,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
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

ImageProvider? artworkProvider(Data track) {
  final file = track['cover'];
  if (file is String) return FileImage(File(file));
  final remote = Uri.tryParse(track['artwork']?.toString() ?? '');
  if (remote != null &&
      remote.scheme == 'https' &&
      remote.host.endsWith('.mzstatic.com')) {
    return NetworkImage(remote.toString());
  }
  return null;
}

class TrackArtwork extends StatelessWidget {
  final Data track;
  final double radius;
  const TrackArtwork(this.track, {this.radius = 9, super.key});
  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: shade(context, .08),
      child: Center(
        child: Icon(Icons.music_note_rounded, color: shade(context, .50)),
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
              errorBuilder: (_, error, trace) => fallback,
            ),
    );
  }
}
