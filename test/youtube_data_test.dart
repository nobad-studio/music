import 'package:flutter_test/flutter_test.dart';
import 'package:nobad_music/youtube_data.dart';

void main() {
  test('Topic channels give the artist', () {
    expect(songFromVideo('Kesariya', 'Arijit Singh - Topic'), (
      'Arijit Singh',
      'Kesariya',
    ));
  });
  test('Artist - Title videos are split and cleaned', () {
    expect(
      songFromVideo('Karan Aujla - Softly (Official Video)', 'Karan Aujla'),
      ('Karan Aujla', 'Softly'),
    );
  });
  test('Channel is the fallback artist', () {
    expect(songFromVideo('Blinding Lights [Official Audio]', 'TheWeekndVEVO'), (
      'TheWeeknd',
      'Blinding Lights',
    ));
  });
  test('ISO durations', () {
    expect(isoSeconds('PT3M54S'), 234);
    expect(isoSeconds('PT1H2S'), 3602);
    expect(isoSeconds('nope'), isNull);
  });
}
