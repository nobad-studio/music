import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'agent.dart';

int _int(Uint8List b, int i, {bool sync = false}) => List.generate(
  4,
  (j) => b[i + j],
).fold<int>(0, (n, v) => n * (sync ? 128 : 256) + v);
String _text(int encoding, List<int> bytes) {
  if (encoding == 0) return latin1.decode(bytes).replaceAll('\x00', '').trim();
  if (encoding == 3) {
    return utf8
        .decode(bytes, allowMalformed: true)
        .replaceAll('\x00', '')
        .trim();
  }
  final little = bytes.isNotEmpty && bytes.first == 255;
  final units = <int>[];
  for (int j = 0; j + 1 < bytes.length; j += 2) {
    final v = little
        ? bytes[j] + 256 * bytes[j + 1]
        : bytes[j] * 256 + bytes[j + 1];
    if (v != 0 && v != 0xfeff) units.add(v);
  }
  return String.fromCharCodes(units).trim();
}

Data readTags((String, String) args) {
  final path = args.$1,
      file = File(path).openSync(),
      result = <String, dynamic>{};
  try {
    final h = file.readSync(10);
    if (h.length != 10 ||
        ascii.decode(h.sublist(0, 3), allowInvalid: true) != 'ID3' ||
        ![3, 4].contains(h[3]) ||
        (h[5] & 0xc0) != 0) {
      return result;
    }
    final size = _int(h, 6, sync: true);
    if (size > 16000000) return result;
    final b = file.readSync(size);
    for (int i = 0; i + 10 <= b.length;) {
      final key = ascii.decode(b.sublist(i, i + 4), allowInvalid: true);
      final n = _int(b, i + 4, sync: h[3] == 4);
      i += 10;
      if (n < 1 || i + n > b.length) break;
      final value = Uint8List.sublistView(b, i, i + n);
      i += n;
      final field = {
        'TIT2': 'title',
        'TPE1': 'artist',
        'TALB': 'album',
        'TCON': 'genre',
        'TSRC': 'isrc',
        'TYER': 'year',
        'TDRC': 'year',
      }[key];
      if (field != null) {
        final text = _text(value.first, value.sublist(1));
        if (text.isNotEmpty && text.length < 512) result[field] = text;
      } else if (key == 'APIC' || key == 'USLT') {
        var start = key == 'APIC' ? value.indexOf(0, 1) + 2 : 4;
        final stride = [1, 2].contains(value[0]) ? 2 : 1;
        while (start + stride <= n &&
            (value[start] != 0 || (stride == 2 && value[start + 1] != 0))) {
          start += stride;
        }
        start += stride;
        if (start >= n) continue;
        if (key == 'APIC' && [137, 255].contains(value[start])) {
          final bytes = value.sublist(start);
          final dest = File(
            '${args.$2}/aura-cover-${sha256.convert(bytes)}.img',
          );
          if (!dest.existsSync()) dest.writeAsBytesSync(bytes);
          result['cover'] = dest.path;
        } else if (key == 'USLT') {
          result['embedded'] = _text(value[0], value.sublist(start));
        }
      }
    }
    return result;
  } finally {
    file.closeSync();
  }
}
