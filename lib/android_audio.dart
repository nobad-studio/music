import 'package:audio_service/audio_service.dart';

import 'agent.dart';
import 'brand.dart';

class AndroidAudio extends BaseAudioHandler {
  static AndroidAudio? instance;

  static Future<void> configure() async {
    instance = await AudioService.init(
      builder: AndroidAudio.new,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.example.crate.playback',
        androidNotificationChannelName: '$musicName playback',
        androidNotificationIcon: 'drawable/nevaro_notification',
        androidStopForegroundOnPause: false,
      ),
    );
  }

  Future<void> Function()? resume, suspend, next, previous, stopSession;
  Future<void> Function(Duration)? seekTo;
  Future<void> Function(Data)? playTrack;
  List<Data> Function()? library;
  bool Function()? carLibraryEnabled;

  static MediaItem item(Data track, [Duration? duration]) => MediaItem(
    id: id(track),
    title: track['title'],
    artist: track['artist'],
    duration: duration,
    playable: true,
  );

  void update(
    Data track,
    Duration position,
    Duration duration,
    bool playing,
    double speed,
    List<Data> upcoming,
  ) {
    final current = item(track, duration);
    if (mediaItem.value?.id != current.id ||
        mediaItem.value?.duration != duration) {
      mediaItem.add(current);
    }
    final ids = upcoming.map(id).join('|');
    if (queue.value.skip(1).map((v) => v.id).join('|') != ids ||
        queue.value.firstOrNull?.id != current.id) {
      queue.add([current, ...upcoming.map(item)]);
    }
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: AudioProcessingState.ready,
        playing: playing,
        updatePosition: position,
        speed: speed,
        queueIndex: 0,
      ),
    );
  }

  @override
  Future<List<MediaItem>> getChildren(
    String parentMediaId, [
    Map<String, dynamic>? options,
  ]) async {
    if (parentMediaId != AudioService.browsableRootId ||
        carLibraryEnabled?.call() != true) {
      return [];
    }
    return (library?.call() ?? const <Data>[]).take(150).map(item).toList();
  }

  @override
  Future<void> playFromMediaId(
    String mediaId, [
    Map<String, dynamic>? extras,
  ]) async {
    if (carLibraryEnabled?.call() != true) return;
    final matched = library?.call().where((t) => id(t) == mediaId).firstOrNull;
    if (matched != null) await playTrack?.call(matched);
  }

  @override
  Future<void> play() async => resume?.call();
  @override
  Future<void> pause() async => suspend?.call();
  @override
  Future<void> skipToNext() async => next?.call();
  @override
  Future<void> skipToPrevious() async => previous?.call();
  @override
  Future<void> seek(Duration position) async => seekTo?.call(position);
  @override
  Future<void> stop() async {
    await stopSession?.call();
    clear();
  }

  void clear() {
    playbackState.add(PlaybackState());
    queue.add([]);
    mediaItem.add(null);
  }
}
