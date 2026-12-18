import 'agent.dart';
import 'discovery.dart';

/// Read-only Spotify Web API calls for the signed-in listener.
/// Scopes needed: user-top-read, user-read-recently-played, user-library-read.

Future<dynamic> _get(String token, String path, [Map<String, String>? q]) =>
    fetchJson(
      Uri.https('api.spotify.com', '/v1$path', q),
      headers: {'Authorization': 'Bearer $token'},
    );

String? _img(Map? album) {
  final images = album?['images'];
  if (images is! List || images.isEmpty) return null;
  // Medium size (about 300px) is enough for cards.
  final pick = images.length > 1 ? images[1] : images.first;
  final url = pick is Map ? pick['url'] : null;
  return url is String && url.startsWith('https://') ? url : null;
}

Data? _track(Map? t) {
  if (t == null || t['name'] is! String) return null;
  final artists = (t['artists'] as List?)?.whereType<Map>().toList() ?? [];
  if (artists.isEmpty) return null;
  return {
    ...song(artists.map((a) => a['name']).join(', '), t['name']),
    'album': t['album']?['name'],
    'artwork': ?_img(t['album']),
    if (t['duration_ms'] is num) 'seconds': (t['duration_ms'] as num) / 1000,
    if (t['id'] is String) 'sourceId': t['id'],
    if (t['external_urls']?['spotify'] is String)
      'link': t['external_urls']['spotify'],
    'source': 'Spotify',
  };
}

/// Your most played tracks over about four weeks, six months or all time.
Future<List<Data>> spotifyTop(
  String token, {
  String range = 'medium_term',
}) async {
  final r = await _get(token, '/me/top/tracks', {
    'limit': '50',
    'time_range': range,
  });
  return [for (final t in (r['items'] as List).whereType<Map>()) ?_track(t)];
}

/// The last 50 tracks you played on Spotify, newest first, with play times.
Future<List<Data>> spotifyRecent(String token) async {
  final r = await _get(token, '/me/player/recently-played', {'limit': '50'});
  return [
    for (final i in (r['items'] as List).whereType<Map>())
      if (_track(i['track']) case final t?) {...t, 'playedAt': i['played_at']},
  ];
}

/// Your Liked Songs on Spotify, up to [max] tracks.
Future<List<Data>> spotifyLiked(String token, {int max = 300}) async {
  final out = <Data>[];
  for (var offset = 0; offset < max; offset += 50) {
    final r = await _get(token, '/me/tracks', {
      'limit': '50',
      'offset': '$offset',
    });
    final items = (r['items'] as List).whereType<Map>().toList();
    for (final i in items) {
      if (_track(i['track']) case final t?) out.add(t);
    }
    if (items.length < 50) break;
  }
  return out;
}

/// New album releases on Spotify in one country.
Future<List<Data>> spotifyNewReleases(String token, String cc) async {
  final r = await _get(token, '/browse/new-releases', {
    'limit': '30',
    'country': cc.toUpperCase(),
  });
  return [
    for (final a in (r['albums']?['items'] as List? ?? []).whereType<Map>())
      if ((a['artists'] as List?)?.firstOrNull?['name'] is String &&
          a['name'] is String)
        {
          ...song(a['artists'][0]['name'], a['name']),
          'album': a['name'],
          'kind': 'album',
          'artwork': ?_img(a),
          if (a['release_date'] is String) 'released': a['release_date'],
          if (a['external_urls']?['spotify'] is String)
            'link': a['external_urls']['spotify'],
          'source': 'Spotify',
        },
  ];
}
