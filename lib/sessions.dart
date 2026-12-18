import 'dart:io';
import 'dart:typed_data';
import 'dart:math';

import 'agent.dart';

const names = [
  'Violet Hour',
  'Velvet Bloom',
  'Blue Current',
  'Golden Drive',
  'Liquid Light',
  'Still Pines',
];
const styles = [
  'Dream pop',
  'Neo soul',
  'Deep house',
  'Synthwave',
  'Electronic',
  'Ambient',
];
const tempos = [88, 78, 116, 100, 124, 68];
const beats = 128;
final sessions = List<Data>.generate(
  6,
  (i) => {
    ...song('NOBAD Sessions', names[i], styles[i]),
    'source': 'synth',
    'art': i,
    'bpm': tempos[i],
    'energy': [.35, .42, .74, .68, .87, .16][i],
    'path': 'session-$i',
    'seconds': (beats * 60 / tempos[i]).round(),
  },
);

// Offline stereo sequencer. All voices are synthesized on this device.
List<double> compose((String, int) request) {
  final (path, index) = request;
  const hz = 24000;
  final beat = 60 / tempos[index], n = (beat * beats * hz).round();
  final out = Float32List(n * 2), rng = Random(index * 373 + 91);
  final root = [45, 42, 43, 40, 41, 38][index];
  final changes = [
    [0, -4, 3, -2],
    [0, 5, 3, -2],
    [0, 3, -4, -2],
    [0, -2, -4, 3],
    [0, -4, -2, 5],
    [0, 5, -2, 3],
  ][index];
  final notes = [0, 3, 7, 10, 14, 15, 19];
  void voice(
    double start,
    double length,
    int pitch,
    int kind,
    double amp,
    double pan,
  ) {
    final at = (start * hz * beat).round(),
        len = min(n - at, (length * hz * beat).round());
    final phase = 2 * pi * 440 * pow(2, (pitch - 69) / 12) / hz;
    final left = amp * sqrt(1 - pan), right = amp * sqrt(1 + pan);
    var last = 0.0;
    for (int j = 0; j < len; j++) {
      final t = j / hz;
      double v;
      switch (kind) {
        case 0:
          v =
              (sin(phase * j) +
                  .46 * sin(phase * j * 1.003) +
                  .22 * sin(2 * phase * j)) *
              min(1, t * 4) *
              exp(-.65 * t);
          break;
        case 1:
          v = sin(2 * pi * (48 * t + 2.75 * (1 - exp(-42 * t)))) * exp(-13 * t);
          break;
        case 2:
          final noise = rng.nextDouble() - .5;
          v = (noise - last) * exp(-38 * t);
          last = noise;
          break;
        case 3:
          v =
              (sin(phase * j) + .3 * sin(2 * phase * j)) *
              min(1, t * 55) *
              exp(-2.4 * t);
          break;
        default:
          v =
              (sin(phase * j + .45 * exp(-6 * t) * sin(phase * j * 2)) +
                  .19 * sin(phase * j * 3)) *
              exp(-4.7 * t) *
              min(1, t * 180);
      }
      v *= min(1, (len - j) / 400);
      out[2 * (at + j)] += v * left;
      out[2 * (at + j) + 1] += v * right;
    }
  }

  for (int bar = 0; bar < beats ~/ 4; bar++) {
    final b = bar * 4.0, step = changes[bar % 4], p = root + step;
    final major = step != 0 && step != 5;
    final chord = [0, major ? 4 : 3, 7, major ? 11 : 10, 14];
    for (int i = 0; i < 4; i++) {
      voice(b + i * .035, 5.8, p + 12 + chord[i], 0, .058, (i - 1.5) * .4);
    }
    final drop = bar >= 4 && bar < 30 && bar != 15 && index != 5;
    voice(b, 2.8, p - 12, 3, .215, 0);
    if (drop) {
      voice(b + 2.5, 1.5, p - 12, 3, .19, 0);
      for (int j = 0; j < 4; j++) {
        if (j.isEven || index == 2 || index == 4) {
          voice(b + j, .62, 0, 1, .36, 0);
        }
        if (j.isOdd) voice(b + j, .26, 0, 2, .15, 0);
        voice(b + j + .52, .24, 0, 2, .065, j.isEven ? .45 : -.45);
      }
    }
    final pattern = [0, 2, 4, 3, 1, 2, 5, 4];
    for (int j = 0; j < 8; j++) {
      if (j.isOdd && rng.nextDouble() < .58 || index == 5 && j.isOdd) continue;
      final pitch =
          root +
          24 +
          notes[pattern[(j + index + (bar % 4) * 2 + (bar ~/ 8)) % 8]];
      voice(b + j * .5, 1.52, pitch, 4, .093, j.isEven ? -.32 : .32);
    }
  }
  final data = ByteData(n * 4 + 44);
  void label(int at, String text) {
    for (int i = 0; i < text.length; i++) {
      data.setUint8(at + i, text.codeUnitAt(i));
    }
  }

  void u32(int at, int v) => data.setUint32(at, v, Endian.little);
  void u16(int at, int v) => data.setUint16(at, v, Endian.little);
  label(0, 'RIFF');
  u32(4, n * 4 + 36);
  label(8, 'WAVEfmt ');
  u32(16, 16);
  u16(20, 1);
  u16(22, 2);
  u32(24, hz);
  u32(28, hz * 4);
  u16(32, 4);
  u16(34, 16);
  label(36, 'data');
  u32(40, n * 4);
  final delay = (hz * beat * .75).round() * 2, peaks = List.filled(96, 0.0);
  for (int i = 0; i < out.length; i++) {
    if (i >= delay) out[i] += .21 * out[(i - delay) ^ 1];
    final v =
        out[i] * min(1, i / (hz * .8)) * min(1, (out.length - i) / (hz * 4));
    final k = i * 96 ~/ out.length;
    peaks[k] = max(peaks[k], v.abs());
    data.setInt16(44 + i * 2, (v.clamp(-1, 1) * 30500).round(), Endian.little);
  }
  File(path).writeAsBytesSync(data.buffer.asUint8List(), flush: true);
  return peaks;
}
