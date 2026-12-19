import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:webview_windows/webview_windows.dart';

final _videoId = RegExp(r'^[a-zA-Z0-9_-]{11}$');

/// Serves the page that hosts YouTube's official IFrame player. A loopback
/// origin is what the embed expects; nothing is reachable from outside.
class _PlayerHost {
  static HttpServer? _server;

  static Future<Uri> page(String videoId) async {
    _server ??= await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      ..listen(_serve);
    return Uri.http('127.0.0.1:${_server!.port}', '/yt', {'v': videoId});
  }

  static Future<void> _serve(HttpRequest r) async {
    final id = r.uri.queryParameters['v'] ?? '';
    if (r.method != 'GET' || r.uri.path != '/yt' || !_videoId.hasMatch(id)) {
      r.response.statusCode = 404;
      await r.response.close();
      return;
    }
    r.response.headers.contentType = ContentType.html;
    r.response.headers.set(
      'Referrer-Policy',
      'strict-origin-when-cross-origin',
    );
    r.response.write(_html(id));
    await r.response.close();
  }

  static String _html(String id) =>
      '''<!doctype html>
<html><head><meta charset="utf-8">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>html,body{margin:0;height:100%;background:#000;overflow:hidden}#p{width:100%;height:100%}</style>
</head><body><div id="p"></div>
<script src="https://www.youtube.com/iframe_api"></script>
<script>
var player;
function post(m){try{window.chrome.webview.postMessage(m)}catch(e){}}
function onYouTubeIframeAPIReady(){
  player=new YT.Player('p',{videoId:${jsonEncode(id)},
    playerVars:{autoplay:1,playsinline:1,rel:0,origin:location.origin},
    events:{
      onReady:function(e){e.target.playVideo();},
      onStateChange:function(e){post({t:'state',s:e.data});},
      onError:function(e){post({t:'error',c:e.data});}
    }});
  setInterval(function(){
    if(player&&player.getCurrentTime){post({t:'time',p:player.getCurrentTime(),d:player.getDuration()});}
  },500);
}
</script></body></html>''';
}

/// YouTube's own embedded player inside the app (Windows, via WebView2).
/// Reports progress and when the video ends, so the queue can continue.
class YouTubeBox extends StatefulWidget {
  final String videoId;
  final VoidCallback onEnded;
  final void Function(int code) onError;
  final void Function(double position, double duration)? onTime;
  final void Function(bool playing)? onPlaying;
  const YouTubeBox({
    this.onPlaying,
    required this.videoId,
    required this.onEnded,
    required this.onError,
    this.onTime,
    super.key,
  });

  static bool get supported => Platform.isWindows;

  @override
  State<YouTubeBox> createState() => YouTubeBoxState();
}

class YouTubeBoxState extends State<YouTubeBox> {
  final controller = WebviewController();
  StreamSubscription? _messages;
  bool ready = false, failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  static Future<void>? _environment;

  Future<void> _start() async {
    try {
      // Let the embedded player start the song without an extra click.
      _environment ??= WebviewController.initializeEnvironment(
        additionalArguments: '--autoplay-policy=no-user-gesture-required',
      ).catchError((Object _) {});
      await _environment;
      await controller.initialize();
      await controller.setBackgroundColor(Colors.black);
      await controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
      _messages = controller.webMessage.listen(_onMessage);
      await controller.loadUrl('${await _PlayerHost.page(widget.videoId)}');
      if (mounted) setState(() => ready = true);
    } catch (_) {
      if (mounted) setState(() => failed = true);
      widget.onError(-1);
    }
  }

  void _onMessage(dynamic m) {
    if (m is! Map) return;
    switch (m['t']) {
      case 'state' when m['s'] == 0:
        widget.onPlaying?.call(false);
        widget.onEnded();
      case 'state' when m['s'] == 1:
        widget.onPlaying?.call(true);
      case 'state' when m['s'] == 2:
        widget.onPlaying?.call(false);
      case 'error':
        widget.onError((m['c'] as num?)?.toInt() ?? -1);
      case 'time':
        final p = m['p'], d = m['d'];
        if (p is num && d is num) {
          widget.onTime?.call(p.toDouble(), d.toDouble());
        }
    }
  }

  @override
  void didUpdateWidget(YouTubeBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoId != widget.videoId && ready) {
      _PlayerHost.page(widget.videoId).then((u) => controller.loadUrl('$u'));
    }
  }

  Future<void> pause() =>
      controller.executeScript('player&&player.pauseVideo()');
  Future<void> resume() =>
      controller.executeScript('player&&player.playVideo()');
  Future<void> seek(double seconds) => controller.executeScript(
    'player&&player.seekTo(${seconds.toStringAsFixed(1)},true)',
  );

  @override
  void dispose() {
    _messages?.cancel();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (failed) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(child: Text('The video player could not start.')),
      );
    }
    if (!ready) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Webview(controller);
  }
}
