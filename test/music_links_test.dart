import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nobad_music/agent.dart';
import 'package:nobad_music/discovery.dart';
import 'package:nobad_music/playback_links.dart';
import 'package:nobad_music/now_playing_watch.dart';
import 'package:nobad_music/lyrics.dart';

void main() {
  test('only music, music news and setup pages may open', () {
    expect(allowedLink(Uri.parse('https://open.spotify.com/track/x')), isTrue);
    expect(
      allowedLink(Uri.parse('https://music.youtube.com/watch?v=a')),
      isTrue,
    );
    expect(
      allowedLink(Uri.parse('https://artist.bandcamp.com/track/a')),
      isTrue,
    );
    expect(allowedLink(Uri.parse('https://www.billboard.com/music/x')), isTrue);
    expect(allowedLink(Uri.parse('https://example.com/')), isFalse);
    expect(allowedLink(Uri.parse('http://open.spotify.com/track/x')), isFalse);
    expect(
      allowedLink(Uri.parse('https://evil.com.spotify.example/')),
      isFalse,
    );
    expect(allowedLink(Uri.parse('https://u:p@open.spotify.com/')), isFalse);
  });

  test('song pages are read from more services, other pages are dropped', () {
    final a = Agent()
      ..ingest(
        jsonEncode([
          {
            'url': 'https://music.apple.com/in/song/kesariya/1621',
            'title': 'Kesariya by Arijit Singh on Apple Music',
          },
          {
            'url': 'https://soundcloud.com/artist/night-drive',
            'title': 'Stream Night Drive by Lumen | Listen online for free on SoundCloud',
          },
          {
            'url': 'https://lumen.bandcamp.com/track/glow',
            'title': 'Glow | Lumen',
          },
          {'url': 'https://soundcloud.com/discover', 'title': 'Discover'},
          {'url': 'https://www.youtube.com/@channel', 'title': 'Channel'},
          {
            'url': 'https://www.youtube.com/watch?v=abcdefghijk',
            'title': 'How to cook rice - YouTube',
          },
        ]),
      );
    final names = a.history.values.map((t) => '${t['artist']}|${t['title']}');
    expect(
      names,
      unorderedEquals([
        'Arijit Singh|Kesariya',
        'Lumen|Night Drive',
        'Lumen|Glow',
      ]),
    );
  });

  test('music news RSS becomes headlines with dates', () {
    const xml = '''<rss><channel>
<item><title><![CDATA[New album &amp; tour]]></title>
<link>https://www.nme.com/news/music/a</link>
<pubDate>Wed, 16 Dec 2026 10:00:00 +0000</pubDate>
<description><![CDATA[<p>Big news</p>]]></description></item>
<item><title>No link</title></item>
</channel></rss>''';
    final items = parseRss(xml, 'NME');
    expect(items, hasLength(1));
    expect(items.first['title'], 'New album & tour');
    expect(items.first['summary'], 'Big news');
    expect(items.first['time'], greaterThan(0));
  });

  test('browser media titles become clean songs', () {
    expect(
      cleanNowPlaying(
        'ArijitSinghVEVO',
        'Arijit Singh - Kesariya (Official Video)',
      ),
      ('Arijit Singh', 'Kesariya'),
    );
    expect(cleanNowPlaying('Lumen - Topic', 'Glow'), ('Lumen', 'Glow'));
    expect(cleanNowPlaying('', ''), isNull);
  });

  test('plain lyrics get spread over the song', () {
    final lrc = autoTime('one\ntwo\n\nthree', 180000);
    final stamps = RegExp(r'\[(\d+):(\d{2})\.(\d{2})\]')
        .allMatches(lrc)
        .toList();
    expect(stamps, hasLength(3));
    int ms(Match m) => int.parse(m[1]!) * 60000 + int.parse(m[2]!) * 1000;
    expect(ms(stamps[0]), greaterThan(3000));
    expect(ms(stamps[2]), lessThan(180000));
    expect(ms(stamps[1]), greaterThan(ms(stamps[0])));
  });
}
