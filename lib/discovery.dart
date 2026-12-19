import 'dart:convert';
import 'dart:io';
import 'dart:math' show max;

import 'agent.dart';

/// Free, keyless music sources used for discovery and in-app playback.
///
/// Every track returned here is a normal [Data] song with extra keys:
/// - `stream`: a full-length audio URL the built-in player can open (Audius).
/// - `preview`: a 30-second audio clip URL (Apple Music, Deezer).
/// - `source`: the service name shown on the player.
/// - `artwork`, `album`, `link`: display details and the source page.

const _appName = 'NOBAD_MUSIC';
const _agent = 'NOBAD Music/1.0 (personal music player)';

Future<String> fetchText(
  Uri uri, {
  Duration timeout = const Duration(seconds: 12),
  Map<String, String> headers = const {},
}) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..userAgent = _agent;
  try {
    final req = await client.getUrl(uri);
    req.followRedirects = true;
    req.maxRedirects = 3;
    headers.forEach(req.headers.set);
    final res = await req.close().timeout(timeout);
    if (res.statusCode != 200) throw HttpException('Status ${res.statusCode}');
    // Responses are capped so a broken feed cannot exhaust memory.
    final bytes = <int>[];
    await for (final chunk in res.timeout(timeout)) {
      bytes.addAll(chunk);
      if (bytes.length > 4 * 1024 * 1024) {
        throw const HttpException('Response too large');
      }
    }
    return utf8.decode(bytes, allowMalformed: true);
  } finally {
    client.close(force: true);
  }
}

Future<dynamic> fetchJson(
  Uri uri, {
  Map<String, String> headers = const {},
}) async => jsonDecode(await fetchText(uri, headers: headers));

String? _https(Object? v) {
  final u = Uri.tryParse(v?.toString() ?? '');
  return u != null && u.scheme == 'https' && u.host.isNotEmpty
      ? u.toString()
      : null;
}

/// Countries offered for regional charts.
const regions = {
  'us': 'United States',
  'gb': 'United Kingdom',
  'in': 'India',
  'br': 'Brazil',
  'mx': 'Mexico',
  'jp': 'Japan',
  'kr': 'South Korea',
  'de': 'Germany',
  'fr': 'France',
  'es': 'Spain',
  'ng': 'Nigeria',
  'za': 'South Africa',
  'au': 'Australia',
  'ca': 'Canada',
  'id': 'Indonesia',
  'ph': 'Philippines',
  'tr': 'Türkiye',
  'ae': 'United Arab Emirates',
};

/// The listener's region from the system locale, defaulting to the US.
/// Your country for charts: the system locale when it names one we know,
/// otherwise the time zone (Windows often says en-US everywhere).
String localRegion() {
  final parts = Platform.localeName.split(RegExp(r'[_\-.]'));
  final cc = parts.length > 1 ? parts[1].toLowerCase() : '';
  final zone = regionForZone(DateTime.now().timeZoneName);
  if (zone != null && zone != cc) return zone;
  return regions.containsKey(cc) ? cc : 'us';
}

/// Maps Windows and IANA time zone names to a chart region.
String? regionForZone(String zone) {
  final z = zone.toLowerCase();
  const map = {
    'india': 'in',
    'kolkata': 'in',
    'calcutta': 'in',
    'ist': 'in',
    'gmt standard': 'gb',
    'london': 'gb',
    'bst': 'gb',
    'tokyo': 'jp',
    'jst': 'jp',
    'korea': 'kr',
    'seoul': 'kr',
    'kst': 'kr',
    'e. south america': 'br',
    'sao paulo': 'br',
    'brt': 'br',
    'central standard time (mexico)': 'mx',
    'mexico': 'mx',
    'w. europe': 'de',
    'berlin': 'de',
    'romance': 'fr',
    'paris': 'fr',
    'madrid': 'es',
    'w. central africa': 'ng',
    'lagos': 'ng',
    'south africa': 'za',
    'johannesburg': 'za',
    'aus ': 'au',
    'sydney': 'au',
    'se asia': 'id',
    'jakarta': 'id',
    'manila': 'ph',
    'singapore standard': 'ph',
    'turkey': 'tr',
    'istanbul': 'tr',
    'arabian': 'ae',
    'dubai': 'ae',
  };
  for (final e in map.entries) {
    if (z.contains(e.key)) return e.value;
  }
  return null;
}

// ───────────────────────── Apple Music ─────────────────────────

Data _apple(Data t, String cc) => {
  ...song(t['artistName'], t['trackName'], t['primaryGenreName'] ?? ''),
  'preview': ?_https(t['previewUrl']),
  if (_https(t['artworkUrl100']) case final a?)
    'artwork': a.replaceFirst('100x100bb', '400x400bb'),
  'apple': ?_https(t['trackViewUrl']),
  'album': t['collectionName'],
  if (t['trackTimeMillis'] is num)
    'seconds': (t['trackTimeMillis'] as num) / 1000,
  'source': 'Apple Music',
  'region': cc,
};

/// Song search with 30-second previews. Used for search and autocomplete.
Future<List<Data>> appleSearch(
  String term, {
  int limit = 25,
  String cc = 'us',
}) async {
  final data = await fetchJson(
    Uri.https('itunes.apple.com', '/search', {
      'term': term,
      'entity': 'song',
      'limit': '$limit',
      'country': cc,
    }),
  );
  return [
    for (final t in data['results'] as List)
      if (t is Map && t['artistName'] is String && t['trackName'] is String)
        _apple(Data.from(t), cc),
  ];
}

/// The most played songs in one country on Apple Music, with previews.
Future<List<Data>> appleTop(String cc, {int limit = 30}) async {
  final feed = await fetchJson(
    Uri.https(
      'rss.marketingtools.apple.com',
      '/api/v2/$cc/music/most-played/$limit/songs.json',
    ),
  );
  final rows = (feed['feed']['results'] as List).whereType<Map>().toList();
  final ids = rows.map((r) => r['id']).whereType<String>().toList();
  final previews = <String, Data>{};
  if (ids.isNotEmpty) {
    try {
      final look = await fetchJson(
        Uri.https('itunes.apple.com', '/lookup', {
          'id': ids.join(','),
          'country': cc,
        }),
      );
      for (final t in look['results'] as List) {
        if (t is Map && t['trackId'] != null) {
          previews['${t['trackId']}'] = Data.from(t);
        }
      }
    } catch (_) {
      // The chart still shows; tracks then resolve a preview on play.
    }
  }
  return [
    for (final (i, r) in rows.indexed)
      if (r['artistName'] is String && r['name'] is String)
        {
          ...song(
            r['artistName'],
            r['name'],
            ((r['genres'] as List?)?.firstOrNull as Map?)?['name'] ?? '',
          ),
          if (previews[r['id']] case final p?) ...{
            'preview': ?_https(p['previewUrl']),
            'album': p['collectionName'],
            if (p['trackTimeMillis'] is num)
              'seconds': (p['trackTimeMillis'] as num) / 1000,
          },
          if (_https(r['artworkUrl100']) case final a?)
            'artwork': a.replaceFirst('100x100bb', '400x400bb'),
          'apple': ?_https(r['url']),
          'source': 'Apple Music',
          'rank': i + 1,
          'region': cc,
        },
  ];
}

/// Finds a 30-second preview for any song by artist and title.
Future<Data?> applePreview(Data t, {String cc = 'us'}) async {
  final hits = await appleSearch(
    '${t['artist']} ${t['title']}',
    limit: 5,
    cc: cc,
  );
  final key = id(t);
  return hits.where((h) => id(h) == key && h['preview'] != null).firstOrNull ??
      hits.where((h) => h['preview'] != null).firstOrNull;
}

// ───────────────────────── Deezer ─────────────────────────

Data _deezer(Map t) => {
  ...song(t['artist']?['name'] ?? '', t['title_short'] ?? t['title'] ?? ''),
  'preview': ?_https(t['preview']),
  'artwork': ?_https(t['album']?['cover_medium']),
  'album': t['album']?['title'],
  if (t['duration'] is num) 'seconds': t['duration'],
  'link': ?_https(t['link']),
  'source': 'Deezer',
};

/// Today's worldwide chart, with 30-second previews.
Future<List<Data>> deezerChart({int limit = 30}) async {
  final data = await fetchJson(
    Uri.https('api.deezer.com', '/chart/0/tracks', {'limit': '$limit'}),
  );
  return [
    for (final (i, t) in (data['data'] as List).whereType<Map>().indexed)
      {..._deezer(t), 'rank': i + 1},
  ];
}

/// Albums out in the last six weeks that are charting in one country,
/// newest first. Built from Apple Music's regional album chart.
Future<List<Data>> newReleases(String cc, {int days = 42}) async {
  final feed = await fetchJson(
    Uri.https(
      'rss.marketingtools.apple.com',
      '/api/v2/$cc/music/most-played/100/albums.json',
    ),
  );
  final since = DateTime.now().subtract(Duration(days: days));
  final out = <Data>[];
  for (final r in (feed['feed']['results'] as List).whereType<Map>()) {
    final date = DateTime.tryParse(r['releaseDate']?.toString() ?? '');
    if (date == null || date.isBefore(since)) continue;
    if (r['artistName'] is! String || r['name'] is! String) continue;
    out.add({
      ...song(r['artistName'], r['name']),
      'album': r['name'],
      'kind': 'album',
      'released': r['releaseDate'],
      if (_https(r['artworkUrl100']) case final a?)
        'artwork': a.replaceFirst('100x100bb', '400x400bb'),
      'apple': ?_https(r['url']),
      'source': 'Apple Music',
      'region': cc,
    });
  }
  out.sort((a, b) => '${b['released']}'.compareTo('${a['released']}'));
  return out;
}

// ───────────────────────── Audius ─────────────────────────

String? _audiusHost;

/// Audius publishes a list of healthy API hosts; pick one and remember it.
Future<String> audiusHost() async {
  if (_audiusHost != null) return _audiusHost!;
  final data = await fetchJson(Uri.https('api.audius.co', '/'));
  final hosts = (data['data'] as List).whereType<String>().toList();
  if (hosts.isEmpty) throw const HttpException('No Audius host');
  return _audiusHost = hosts.first;
}

Data _audius(String host, Map t) {
  final idText = t['id']?.toString() ?? '';
  return {
    ...song(t['user']?['name'] ?? '', t['title'] ?? '', t['genre'] ?? ''),
    'stream':
        '$host/v1/tracks/${Uri.encodeComponent(idText)}/stream?app_name=$_appName',
    'artwork': ?_https(t['artwork']?['480x480'] ?? t['artwork']?['150x150']),
    if (t['duration'] is num) 'seconds': t['duration'],
    if (t['permalink'] is String) 'link': 'https://audius.co${t['permalink']}',
    'source': 'Audius',
  };
}

/// Full-length tracks trending on Audius, an open music network.
Future<List<Data>> audiusTrending({String time = 'week', String? genre}) async {
  final host = await audiusHost();
  final data = await fetchJson(
    Uri.parse('$host/v1/tracks/trending').replace(
      queryParameters: {'app_name': _appName, 'time': time, 'genre': ?genre},
    ),
  );
  return [
    for (final t in (data['data'] as List).whereType<Map>().take(30))
      _audius(host, t),
  ];
}

/// Full-length tracks on Audius that match a search.
Future<List<Data>> audiusSearch(String q) async {
  final host = await audiusHost();
  final data = await fetchJson(
    Uri.parse('$host/v1/tracks/search')
        .replace(queryParameters: {'app_name': _appName, 'query': q}),
  );
  return [
    for (final t in (data['data'] as List).whereType<Map>().take(20))
      _audius(host, t),
  ];
}

/// The best in-app way to hear [t]: a full track when an exact match is on
/// Audius, otherwise a 30-second preview. Null when neither exists.
Future<Data?> resolvePlayable(Data t, {String cc = 'us'}) async {
  if (t['stream'] is String || t['preview'] is String) return t;
  final key = id(t);
  try {
    final full = await audiusSearch('${t['artist']} ${t['title']}');
    final exact = full.where((h) => id(h) == key).firstOrNull;
    if (exact != null) {
      return {...t, ...exact, 'title': t['title'], 'artist': t['artist']};
    }
  } catch (_) {}
  try {
    final clip = await applePreview(t, cc: cc);
    if (clip != null) {
      return {
        ...t,
        'preview': clip['preview'],
        'artwork': t['artwork'] ?? clip['artwork'],
        'album': t['album'] ?? clip['album'],
        'source': 'Apple Music',
      };
    }
  } catch (_) {}
  return null;
}

// ───────────────────────── News ─────────────────────────

/// Music news publishers whose public RSS feeds are read for headlines.
const newsFeeds = {
  'Billboard': 'https://www.billboard.com/feed/',
  'NME': 'https://www.nme.com/news/music/feed',
  'Pitchfork': 'https://pitchfork.com/feed/feed-news/rss',
  'Rolling Stone': 'https://www.rollingstone.com/music/music-news/feed/',
};

String _unescape(String s) => s
    .replaceAll(RegExp(r'<!\[CDATA\[|\]\]>'), '')
    .replaceAll(RegExp(r'<[^>]+>'), '')
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#039;', "'")
    .replaceAll('&#39;', "'")
    .replaceAll('&#8217;', '’')
    .replaceAll('&#8216;', '‘')
    .replaceAll('&#8220;', '“')
    .replaceAll('&#8221;', '”')
    .replaceAll('&#8211;', '–')
    .replaceAll('&#8212;', '—')
    .replaceAllMapped(RegExp(r'&#(x?)([0-9a-fA-F]+);'), (m) {
      final code = int.tryParse(m[2]!, radix: m[1]!.isEmpty ? 10 : 16);
      return code == null || code > 0x10ffff
          ? ''
          : String.fromCharCode(code == 160 ? 32 : code);
    })
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Reads RSS items into headline, link, date and a short summary.
List<Data> parseRss(String xml, String publisher) {
  String? tag(String item, String name) =>
      RegExp('<$name[^>]*>([\\s\\S]*?)</$name>').firstMatch(item)?.group(1);
  final items = <Data>[];
  for (final m in RegExp(r'<item[\s>][\s\S]*?</item>').allMatches(xml)) {
    final item = m.group(0)!;
    final title = _unescape(tag(item, 'title') ?? '');
    final link = _https(_unescape(tag(item, 'link') ?? ''));
    if (title.isEmpty || link == null) continue;
    var summary = _unescape(tag(item, 'description') ?? '');
    if (summary.length > 220) summary = '${summary.substring(0, 217)}…';
    var time = 0;
    try {
      time = HttpDate.parse(
        (tag(item, 'pubDate') ?? '').trim().replaceAll(
          RegExp(r'\s+(?:[+-]\d{4}|[A-Z]{3,4})$'),
          ' GMT',
        ),
      ).millisecondsSinceEpoch;
    } catch (_) {}
    items.add({
      'title': title,
      'link': link,
      'publisher': publisher,
      'summary': summary,
      'time': time,
    });
  }
  return items;
}

/// Latest headlines from all feeds, newest first. Feeds that fail are skipped.
Future<List<Data>> musicNews() async {
  final all = await Future.wait([
    for (final e in newsFeeds.entries)
      fetchText(Uri.parse(e.value))
          .then((x) => parseRss(x, e.key))
          .catchError((_) => <Data>[]),
  ]);
  final items = all.expand((x) => x).toList()
    ..sort((a, b) => (b['time'] as int).compareTo(a['time'] as int));
  return items.take(30).toList();
}

// ───────────────────────── Artists and albums ─────────────────────────

/// The first credited artist of a track, e.g. "A & B feat. C" → "A".
String mainArtist(String a) => a
    .split(
      RegExp(
        r'\s*(,|&| x | feat\.?| ft\.?| and | with )\s*',
        caseSensitive: false,
      ),
    )
    .first
    .trim();

/// A short artist profile: photo and fan count from Deezer, biography from
/// Wikipedia. Fields that cannot be found are left out.
Future<Data> artistInfo(String name) async {
  final info = <String, dynamic>{'name': name};
  await Future.wait([
    fetchJson(
          Uri.https('api.deezer.com', '/search/artist', {
            'q': name,
            'limit': '3',
          }),
        )
        .then((r) {
          final hit = (r['data'] as List?)
              ?.whereType<Map>()
              .where((a) => clean('${a['name']}') == clean(name))
              .firstOrNull;
          if (hit == null) return;
          final img = _https(hit['picture_xl'] ?? hit['picture_big']);
          if (img != null) info['image'] = img;
          if (hit['nb_fan'] is num) info['fans'] = hit['nb_fan'];
          if (hit['nb_album'] is num) info['albums'] = hit['nb_album'];
        })
        .catchError((Object _) {}),
    fetchJson(
          Uri.https(
            'en.wikipedia.org',
            '/api/rest_v1/page/summary/${Uri.encodeComponent(name.replaceAll(' ', '_'))}',
          ),
        )
        .then((r) {
          // Only keep pages that are about a musician or band.
          final about = '${r['description'] ?? ''} ${r['extract'] ?? ''}'
              .toLowerCase();
          if (r['type'] != 'standard' ||
              !RegExp(
                r'singer|rapper|musician|band|composer|producer|dj|songwriter|group|artist',
              ).hasMatch(about)) {
            return;
          }
          info['bio'] = r['extract'];
          info['about'] = r['description'];
          info['image'] ??= _https(r['thumbnail']?['source']);
          final wiki = _https(r['content_urls']?['desktop']?['page']);
          if (wiki != null) info['wiki'] = wiki;
        })
        .catchError((Object _) {}),
  ]);
  return info;
}

/// An artist's most played songs on Deezer, most popular first.
Future<List<Data>> artistTopSongs(String name, {int limit = 20}) async {
  final found = await fetchJson(
    Uri.https('api.deezer.com', '/search/artist', {'q': name, 'limit': '5'}),
  );
  final hits = (found['data'] as List?)?.whereType<Map>().toList() ?? const [];
  final hit =
      hits.where((a) => clean('${a['name']}') == clean(name)).firstOrNull ??
      hits.firstOrNull;
  if (hit == null || hit['id'] == null) return const [];
  final data = await fetchJson(
    Uri.https('api.deezer.com', '/artist/${hit['id']}/top', {
      'limit': '$limit',
    }),
  );
  return [
    for (final (i, t)
        in ((data['data'] as List?) ?? const []).whereType<Map>().indexed)
      {..._deezer(t), 'rank': i + 1},
  ];
}

/// An artist's newest songs in [cc], latest release first.
Future<List<Data>> artistLatestSongs(String name, {String cc = 'us'}) async {
  final data = await fetchJson(
    Uri.https('itunes.apple.com', '/search', {
      'term': name,
      'entity': 'song',
      'attribute': 'artistTerm',
      'limit': '100',
      'country': cc,
    }),
  );
  final want = clean(name);
  final seen = <String>{};
  final rows = <(String, Data)>[];
  for (final t in (data['results'] as List?) ?? const []) {
    if (t is! Map || t['artistName'] is! String || t['trackName'] is! String) {
      continue;
    }
    if (!clean(t['artistName']).contains(want)) continue;
    final x = _apple(Data.from(t), cc);
    if (!seen.add(id(x))) continue;
    final date = '${t['releaseDate'] ?? ''}';
    if (date.length >= 10) x['released'] = date.substring(0, 10);
    rows.add((date, x));
  }
  rows.sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final r in rows.take(24)) r.$2];
}

/// Albums and singles matching a search, newest first.
Future<List<Data>> appleAlbums(String term, {String cc = 'us'}) async {
  final data = await fetchJson(
    Uri.https('itunes.apple.com', '/search', {
      'term': term,
      'entity': 'album',
      'limit': '20',
      'country': cc,
    }),
  );
  final out = [
    for (final a in (data['results'] as List).whereType<Map>())
      if (a['artistName'] is String && a['collectionName'] is String)
        {
          ...song(a['artistName'], a['collectionName']),
          'album': a['collectionName'],
          'kind': 'album',
          if (_https(a['artworkUrl100']) case final x?)
            'artwork': x.replaceFirst('100x100bb', '400x400bb'),
          if (a['releaseDate'] is String)
            'released': (a['releaseDate'] as String).substring(0, 10),
          'source': 'Apple Music',
        },
  ];
  out.sort((a, b) => '${b['released']}'.compareTo('${a['released']}'));
  return out;
}

/// YouTube videos for a song, found without an API key by reading the
/// public search page: the official video first, then official audio.
Future<List<String>> findYouTubeVideos(String artist, String title) async {
  // Official uploads first; lyric and plain uploads are the ones labels
  // rarely block from playing inside other apps.
  final pages = await Future.wait([
    for (final kind in ['official video', 'official audio', 'lyrics', 'audio'])
      fetchText(
        Uri.https('www.youtube.com', '/results', {
          'search_query': '$artist $title $kind',
          'sp': 'EgIQAQ==', // videos only
        }),
        headers: {'Accept-Language': 'en-US,en;q=0.8'},
      ).catchError((Object _) => ''),
  ]);
  final ids = <String>[];
  for (final html in pages) {
    for (final m in RegExp(
      r'"videoRenderer":\{"videoId":"([\w-]{11})"',
    ).allMatches(html).take(3)) {
      if (!ids.contains(m[1])) ids.add(m[1]!);
    }
  }
  return ids;
}

/// False when the owner turned off playing the video on other sites.
Future<bool> youTubeEmbeddable(String video) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final req = await client.getUrl(
      Uri.https('www.youtube.com', '/oembed', {
        'url': 'https://www.youtube.com/watch?v=$video',
        'format': 'json',
      }),
    );
    final res = await req.close().timeout(const Duration(seconds: 8));
    await res.drain<void>();
    return res.statusCode == 200;
  } catch (_) {
    return true; // Unknown: let the player try.
  } finally {
    client.close(force: true);
  }
}

/// Orders catalog songs the way people mean a search: the original song
/// whose title and artist match the words first; remixes, live takes,
/// covers, karaoke and kids versions after.
List<Data> rankSongs(String query, List<Data> songs) {
  final words = clean(query).split(' ').where((w) => w.isNotEmpty).toSet();
  const alt =
      r'remix|live|cover|karaoke|instrumental|acoustic|version|sped up|slowed|kidz|kids|tribute|8d|edit|mix\b|reprise|demo';
  final altRe = RegExp(alt);
  double score(Data t, int at) {
    final title = clean('${t['title']}');
    final base = clean(
      '${t['title']}'.replaceAll(RegExp(r'[(\[].*?[)\]]'), ''),
    );
    final artist = clean('${t['artist']}');
    var s = -at * .05; // keep the catalog's own order as a tie-break
    final titleWords = base.split(' ').toSet();
    final hit = titleWords.where(words.contains).length;
    s += hit / max(1, titleWords.length) * 3;
    if (words.isNotEmpty && base.isNotEmpty && clean(query).contains(base)) {
      s += 2;
    }
    s += artist.split(' ').where(words.contains).length * .8;
    final asked = altRe.hasMatch(clean(query));
    if (!asked && altRe.hasMatch('$title $artist')) s -= 3;
    if (asked) {
      for (final m in altRe.allMatches(clean(query))) {
        if (title.contains(m[0]!)) s += 2;
      }
    }
    return s;
  }

  final scored = [for (final (i, t) in songs.indexed) (t, score(t, i))]
    ..sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final e in scored) e.$1];
}

/// Extra shelves people expect in each region: (title, subtitle, search).
const regionMixes = <String, List<(String, String, String)>>{
  'in': [
    (
      'Bollywood hits',
      'The film songs everyone is playing',
      'bollywood hits 2025',
    ),
    (
      'Punjabi bangers',
      'Karan Aujla, Diljit, AP Dhillon and more',
      'punjabi hits',
    ),
    ('Mashups', 'Bollywood and Punjabi mashups', 'bollywood mashup'),
    (
      'Romantic Hindi',
      'Arijit, Jubin, Shreya and friends',
      'arijit singh romantic',
    ),
    (
      'Indian indie',
      'Prateek Kuhad, Anuv Jain, The Local Train',
      'anuv jain prateek kuhad',
    ),
    ('Desi hip-hop', 'DIVINE, Seedhe Maut, KR\$NA', 'desi hip hop divine'),
    (
      'South hits',
      'Tamil, Telugu and Malayalam favourites',
      'anirudh tamil hits',
    ),
    (
      'Lo-fi Bollywood',
      'Slowed and reverb for late nights',
      'lofi bollywood slowed reverb',
    ),
  ],
  'kr': [
    ('K-pop now', 'Today\'s biggest idols', 'kpop hits'),
    ('K-R&B', 'Smooth Korean R&B', 'korean r&b'),
  ],
  'br': [
    ('Funk & sertanejo', 'Brazil\'s party anthems', 'funk brasileiro'),
    ('MPB', 'Música popular brasileira', 'mpb'),
  ],
  'mx': [('Regional mexicano', 'Corridos and banda', 'corridos tumbados')],
  'ng': [('Afrobeats', 'Lagos to the world', 'afrobeats hits')],
  'jp': [('J-pop & anime', 'Japan\'s favourites', 'j-pop anime')],
};

/// Region shelves, or a couple of global ones when we have none.
List<(String, String, String)> mixesFor(String cc) =>
    regionMixes[cc] ??
    const [
      ('Pop right now', 'Big songs this week', 'pop hits'),
      ('Chill', 'Easy listening', 'chill hits'),
    ];
