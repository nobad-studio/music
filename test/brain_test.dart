import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nobad_music/brain.dart';

void main() {
  final tok = WordPiece(
    [
      '[PAD]',
      '[UNK]',
      '[CLS]',
      '[SEP]',
      'rain',
      '##y',
      'night',
      'song',
      '##s',
      ',',
      'cafe',
    ].join('\n'),
  );
  test('basic split lowercases, drops accents, splits punctuation', () {
    expect(WordPiece.basic('Rainy NIGHT, Café'), [
      'rainy',
      'night',
      ',',
      'cafe',
    ]);
  });
  test('wordpiece encodes with CLS/SEP and subwords', () {
    expect(tok.encode('Rainy night songs'), [2, 4, 5, 6, 7, 8, 3]);
    expect(tok.encode('zzz'), [2, 1, 3]);
    expect(tok.encode('night ' * 100, max: 8).length, 8);
  });
  test('cosine of unit vectors', () {
    final a = Float32List.fromList([1, 0]), b = Float32List.fromList([0, 1]);
    expect(cosine(a, a), 1);
    expect(cosine(a, b), 0);
  });
}
