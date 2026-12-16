import 'dart:convert';

import 'agent.dart';
import 'services.dart';

Future<Agent> recentListenBrainz(String username) async {
  final name = username.trim();
  if (name.isEmpty || name.length > 100 || name.contains(RegExp(r'[/\s?#]'))) {
    throw const FormatException('Enter a valid ListenBrainz username');
  }
  final uri = Uri(
    scheme: 'https',
    host: 'api.listenbrainz.org',
    pathSegments: ['1', 'user', name, 'listens'],
    queryParameters: {'count': '100'},
  );
  return decodeListenBrainz(await getData(uri));
}

Agent decodeListenBrainz(Data response) {
  final payload = response['payload'];
  final listens = payload is Map ? payload['listens'] : null;
  if (listens is! List) throw const FormatException('Missing listens');
  final rows = <Data>[];
  for (final listen in listens.take(100)) {
    if (listen is! Map) continue;
    final item = listen['track_metadata'], stamp = listen['listened_at'];
    if (item is! Map || stamp is! int || stamp <= 0 || stamp > 253402300799) {
      continue;
    }
    final mapping = item['mbid_mapping'];
    final mbid = mapping is Map ? mapping['recording_mbid'] : null;
    rows.add({
      'artist': item['artist_name'],
      'title': item['track_name'],
      'ts': DateTime.fromMillisecondsSinceEpoch(
        stamp * 1000,
        isUtc: true,
      ).toIso8601String(),
      if (mbid is String &&
          RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$').hasMatch(mbid))
        'mbid': mbid,
    });
  }
  final batch = Agent()..ingest(jsonEncode(rows));
  if (batch.history.isNotEmpty) batch.sites.add('listenbrainz.org');
  return batch;
}
