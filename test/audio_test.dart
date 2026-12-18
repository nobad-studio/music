import 'dart:io';
import 'dart:typed_data';

import 'package:nobad_music/sessions.dart';
import 'package:nobad_music/studio.dart';
import 'package:nobad_music/tags.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Android audio imports preserve distinct files with the same name',
    () async {
      final root = await Directory.systemTemp.createTemp('aura-import-');
      addTearDown(() => root.delete(recursive: true));
      final legacy = await File('${root.path}/track.mp3')
          .writeAsBytes([1, 2, 3]);
      final original = XFile(legacy.path);
      final picked = await Directory('${root.path}/picked').create();
      final otherFile = await File('${picked.path}/track.mp3')
          .writeAsBytes([4, 5, 6]);
      final other = XFile(otherFile.path);

      expect(await storeAndroidAudio(original, root), legacy.path);
      final distinct = await storeAndroidAudio(other, root);
      expect(distinct, isNot(legacy.path));
      expect(await storeAndroidAudio(other, root), distinct);
      expect(await legacy.readAsBytes(), [1, 2, 3]);
      expect(await File(distinct).readAsBytes(), [4, 5, 6]);
    },
  );

  test('On-device arrangements have stereo PCM data, varied amplitude and valid timing', () {
    final dir = Directory.systemTemp.createTempSync('aura-pcm');
    addTearDown(() => dir.deleteSync(recursive: true));
    final out = File('${dir.path}/song.wav');
    for (int i = 0; i < sessions.length; i++) {
      final peaks = compose((out.path, i));
      expect(peaks, hasLength(96));
      expect(peaks.toSet().length, greaterThan(70));
      final data = out.readAsBytesSync().buffer.asByteData();
      expect(data.getUint16(22, Endian.little), 2);
      expect(data.getUint32(24, Endian.little), 24000);
      expect(
        data.getUint32(40, Endian.little) / 96000,
        closeTo(sessions[i]['seconds'], .51),
      );
    }
  });
  test('Read ID3v2.3 title and unsynced lyrics', () {
    final dir = Directory.systemTemp.createTempSync('aura-tags');
    addTearDown(() => dir.deleteSync(recursive: true));
    final t = File('${dir.path}/track.mp3');
    List<int> frame(String type, List<int> bytes) => [
      ...type.codeUnits,
      0,
      0,
      0,
      bytes.length,
      0,
      0,
      ...bytes,
    ];
    final frames = [
      ...frame('TIT2', [3, ...'Forest'.codeUnits]),
      ...frame('USLT', [3, 101, 110, 103, 0, ...'Testing'.codeUnits]),
    ];
    t.writeAsBytesSync([
      73,
      68,
      51,
      3,
      0,
      0,
      0,
      0,
      0,
      frames.length,
      ...frames,
    ]);
    final info = readTags((t.path, dir.path));
    expect(info['title'], 'Forest');
    expect(info['embedded'], 'Testing');
  });
}
