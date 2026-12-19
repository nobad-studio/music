import 'agent.dart';
import 'discovery.dart' show fetchJson;

/// Read-only YouTube Data API calls for the signed-in listener.
/// Scope needed: youtube.readonly.

Future<dynamic> _get(String token, String path, Map<String, String> q) =>
    fetchJson(
      Uri.https('www.googleapis.com', '/youtube/v3$path', q),
      headers: {'Authorization': 'Bearer $token'},
    );

final _noise = RegExp(
  r'\s*[\(\[][^\)\]]*(official|video|audio|lyric|visuali[sz]er|hd|4k|mv|full song|music)[^\)\]]*[\)\]]',
  caseSensitive: false,
);

/// Artist and title from a YouTube video. "Artist - Topic" channels carry
/// the artist; otherwise titles like "Artist - Song (Official Video)" are
/// split, and the channel name is the fallback artist.
(String, String) songFromVideo(String title, String channel) {
  var t = title.replaceAll(_noise, '').replaceAll(RegExp(r'\s+'), ' ').trim();
  final topic = RegExp(r'^(.*) - Topic$').firstMatch(channel);
  if (topic != null) return (topic[1]!.trim(), t);
  final dash = RegExp(r'\s+[-–—|]\s+').firstMatch(t);
  if (dash != null) {
    final a = t.substring(0, dash.start).trim();
    final s = t.substring(dash.end).trim();
    if (a.isNotEmpty && s.isNotEmpty) return (a, s);
  }
  final artist = channel
      .replaceAll(RegExp(r'VEVO$', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s*(official|music)\s*$', caseSensitive: false), '')
      .trim();
  return (artist.isEmpty ? channel : artist, t);
}

/// Seconds in an ISO 8601 duration such as PT3M54S.
int? isoSeconds(String? d) {
  final m = RegExp(r'^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$')
      .firstMatch(d ?? '');
  if (m == null) return null;
  int n(int i) => int.tryParse(m[i] ?? '') ?? 0;
  return n(1) * 3600 + n(2) * 60 + n(3);
}

String? _thumb(Map? snippet) {
  final t = snippet?['thumbnails'];
  if (t is! Map) return null;
  for (final k in ['high', 'medium', 'default']) {
    final url = t[k]?['url'];
    if (url is String && url.startsWith('https://')) return url;
  }
  return null;
}

Data? _video(String? videoId, Map? snippet, [Map? details]) {
  if (videoId == null || snippet == null || snippet['title'] is! String) {
    return null;
  }
  final title = snippet['title'] as String;
  if (title == 'Private video' || title == 'Deleted video') return null;
  final channel =
      '${snippet['videoOwnerChannelTitle'] ?? snippet['channelTitle'] ?? ''}';
  final (artist, name) = songFromVideo(title, channel);
  return {
    ...song(artist, name),
    'ytIds': [videoId],
    'artwork': ?_thumb(snippet),
    'seconds': ?isoSeconds(details?['duration']),
    'link': 'https://www.youtube.com/watch?v=$videoId',
    'source': 'YouTube',
  };
}

/// Your channel's name, or null when the account has no channel.
Future<String?> youtubeName(String token) async {
  final r = await _get(token, '/channels', {'part': 'snippet', 'mine': 'true'});
  final items = r['items'] as List?;
  return items?.firstOrNull?['snippet']?['title'] as String?;
}

/// Music videos you liked on YouTube or YouTube Music, newest first.
Future<List<Data>> youtubeLikedMusic(String token, {int max = 300}) async {
  final out = <Data>[];
  String? page;
  do {
    final r = await _get(token, '/videos', {
      'part': 'snippet,contentDetails',
      'myRating': 'like',
      'maxResults': '50',
      'pageToken': ?page,
    });
    for (final v in (r['items'] as List? ?? const []).whereType<Map>()) {
      final snippet = v['snippet'] as Map?;
      final music =
          snippet?['categoryId'] == '10' ||
          '${snippet?['channelTitle']}'.endsWith(' - Topic');
      if (!music) continue;
      if (_video(v['id'] as String?, snippet, v['contentDetails'] as Map?)
          case final t?) {
        out.add(t);
      }
    }
    page = r['nextPageToken'] as String?;
  } while (page != null && out.length < max);
  return out;
}

/// Your own playlists, each with up to [perList] songs.
Future<List<(String, List<Data>)>> youtubePlaylists(
  String token, {
  int lists = 8,
  int perList = 50,
}) async {
  final r = await _get(token, '/playlists', {
    'part': 'snippet,contentDetails',
    'mine': 'true',
    'maxResults': '$lists',
  });
  final out = <(String, List<Data>)>[];
  for (final p in (r['items'] as List? ?? const []).whereType<Map>()) {
    final name = p['snippet']?['title'];
    if (name is! String || p['id'] is! String) continue;
    final items = await _get(token, '/playlistItems', {
      'part': 'snippet',
      'playlistId': p['id'],
      'maxResults': '$perList',
    }).catchError((Object _) => const {});
    final songs = [
      for (final i in (items['items'] as List? ?? const []).whereType<Map>())
        ?_video(
          i['snippet']?['resourceId']?['videoId'] as String?,
          i['snippet'] as Map?,
        ),
    ];
    if (songs.isNotEmpty) out.add((name, songs));
  }
  return out;
}
