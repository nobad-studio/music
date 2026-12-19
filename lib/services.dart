import 'dart:io';
import 'dart:convert';

import 'agent.dart';

Future<Data> getData(Uri uri, {Map<String, String> headers = const {}}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.getUrl(uri);
    req.followRedirects = false;
    headers.forEach(req.headers.set);
    final res = await req.close().timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw HttpException('Status ${res.statusCode}');
    return jsonDecode(
      await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15)),
    );
  } finally {
    client.close(force: true);
  }
}

Future<List<Data>> discover(String term, {String? cc}) async {
  final data = await getData(
    Uri.https('itunes.apple.com', '/search', {
      'term': term,
      'entity': 'song',
      'limit': '40',
      'country': ?cc,
    }),
  );
  return [
    for (final t in data['results'])
      if (t['artistName'] != null && t['trackName'] != null)
        {
          ...song(t['artistName'], t['trackName'], t['primaryGenreName'] ?? ''),
          'apple': t['trackViewUrl'],
          'artwork': t['artworkUrl100'],
          'album': t['collectionName'],
          if (t['previewUrl'] is String) 'preview': t['previewUrl'],
          if (t['trackTimeMillis'] is num)
            'seconds': (t['trackTimeMillis'] as num) / 1000,
          'source': 'Apple Music',
        },
  ];
}

Future<List<Data>> videos(String key, String term) async {
  final data = await getData(
    Uri.https('www.googleapis.com', '/youtube/v3/search', {
      'part': 'snippet',
      'type': 'video',
      'videoCategoryId': '10',
      'videoEmbeddable': 'true',
      'maxResults': '8',
      'q': term,
    }),
    headers: {'X-Goog-Api-Key': key},
  );
  return [
    for (final v in data['items'])
      {'title': v['snippet']['title'], 'video': v['id']['videoId']},
  ];
}

Future<String> spotify(String token) async {
  final me = await getData(
    Uri.https('api.spotify.com', '/v1/me'),
    headers: {'Authorization': 'Bearer $token'},
  );
  return me['display_name'] ?? me['id'];
}

Future<Agent> importBatch(List<String> files) async {
  final batch = Agent();
  for (final path in files) {
    batch.ingest(await File(path).readAsString());
  }
  return batch;
}
