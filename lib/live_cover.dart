import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'agent.dart';
import 'glass.dart';

class LiveCover extends StatefulWidget {
  final Data track;
  final bool playing;
  const LiveCover(this.track, this.playing, {super.key});
  @override
  State<LiveCover> createState() => _LiveCoverState();
}

class _LiveCoverState extends State<LiveCover>
    with SingleTickerProviderStateMixin {
  static Future<ui.FragmentProgram>? _program;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageProvider? _cover;
  ImageInfo? _frame;
  ui.FragmentShader? _shader;
  late final AnimationController _light = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant LiveCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    _refresh();
  }

  void _refresh() {
    final source = artworkProvider(widget.track);
    final canRender =
        !MediaQuery.highContrastOf(context) && !FrostedMode.of(context);
    if (source != _cover || (!canRender && _stream != null)) {
      _stream?.removeListener(_listener!);
      _stream = null;
      _frame?.dispose();
      _frame = null;
      _cover = source;
    }
    if (canRender && source != null && _stream == null) {
      _listen(source);
    }
    if (canRender &&
        widget.playing &&
        !MediaQuery.disableAnimationsOf(context) &&
        _shader != null &&
        _frame != null) {
      if (!_light.isAnimating) _light.repeat();
    } else {
      _light.stop();
    }
  }

  void _listen(ImageProvider source) {
    final stream = source.resolve(createLocalImageConfiguration(context));
    _listener = ImageStreamListener((frame, sync) async {
      try {
        final program = await (_program ??= ui.FragmentProgram.fromAsset(
          'assets/cover_glass.frag',
        ));
        if (!mounted || _stream != stream) {
          frame.dispose();
          return;
        }
        setState(() {
          _frame?.dispose();
          _frame = frame;
          _shader ??= program.fragmentShader();
          _shader!.setImageSampler(0, frame.image);
        });
        _refresh();
      } catch (_) {
        frame.dispose();
      }
    }, onError: (Object error, StackTrace? stack) {});
    _stream = stream;
    stream.addListener(_listener!);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener!);
    _frame?.dispose();
    _shader?.dispose();
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _frame?.image, shader = _shader;
    if (image == null ||
        shader == null ||
        MediaQuery.highContrastOf(context) ||
        FrostedMode.of(context)) {
      return TrackArtwork(widget.track, radius: 21);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(21),
      child: RepaintBoundary(
        child: CustomPaint(painter: _CoverPainter(image, shader, _light)),
      ),
    );
  }
}

class _CoverPainter extends CustomPainter {
  final ui.Image image;
  final ui.FragmentShader shader;
  final Animation<double> light;
  _CoverPainter(this.image, this.shader, this.light) : super(repaint: light);
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final relativeAspect =
        (size.width / size.height) / (image.width / image.height);
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);
    shader.setFloat(2, math.min(1, relativeAspect));
    shader.setFloat(3, math.min(1, 1 / relativeAspect));
    shader.setFloat(4, light.value * math.pi * 2);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_CoverPainter old) =>
      old.image != image || old.shader != shader;
}
