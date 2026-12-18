import 'package:flutter_test/flutter_test.dart';
import 'package:nobad_music/agent.dart';
import 'package:nobad_music/discovery.dart';

void main() {
  test('the original song outranks remixes, covers and kids versions', () {
    final ranked = rankSongs('blinding lights', [
      song('The Weeknd & ROSALÍA', 'Blinding Lights (Remix)'),
      song('Teddy Swims', 'Blinding Lights'),
      song('KIDZ BOP Kids', 'Blinding Lights'),
      song('The Weeknd', 'Blinding Lights'),
    ]);
    expect(ranked.last['artist'], isNot('Teddy Swims'));
    expect(ranked.first['title'], 'Blinding Lights');
    expect(ranked.first['artist'], isNot('KIDZ BOP Kids'));
  });
  test('artist words pick the right original', () {
    final ranked = rankSongs('blinding lights the weeknd', [
      song('The Weeknd & ROSALÍA', 'Blinding Lights (Remix)'),
      song('Teddy Swims', 'Blinding Lights'),
      song('The Weeknd', 'Blinding Lights'),
    ]);
    expect(ranked.first['artist'], 'The Weeknd');
  });
  test('asking for a remix keeps remixes', () {
    final ranked = rankSongs('blinding lights remix', [
      song('The Weeknd', 'Blinding Lights'),
      song('The Weeknd & ROSALÍA', 'Blinding Lights (Remix)'),
    ]);
    expect(ranked.first['title'], 'Blinding Lights (Remix)');
  });
}
