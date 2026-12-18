import 'agent.dart';
import 'services.dart';

class Recording {
  final String mbid, title, artist, edition;
  final int? milliseconds;
  const Recording(
    this.mbid,
    this.title,
    this.artist,
    this.edition,
    this.milliseconds,
  );
}

class MusicBrainz {
  static DateTime? _last;
  static String _phrase(String value) => '"${clean(value)}"';

  Future<List<Recording>> match(Data track) async {
    final now = DateTime.now();
    if (_last != null && now.difference(_last!) < const Duration(seconds: 1)) {
      throw StateError('Wait a moment before searching again.');
    }
    _last = now;
    final isrc = (track['isrc'] ?? '').toString().replaceAll('-', '');
    final query = RegExp(r'^[a-zA-Z]{2}[a-zA-Z0-9]{3}[0-9]{7}$').hasMatch(isrc)
        ? 'isrc:$isrc'
        : 'recording:${_phrase(track['title'])} AND artist:${_phrase(track['artist'])}';
    final response = await getData(
      Uri.https('musicbrainz.org', '/ws/2/recording', {
        'fmt': 'json',
        'limit': '8',
        'query': query,
      }),
      headers: {'User-Agent': 'NOBAD Music/1.0 (personal music library)'},
    );
    return decodeRecordings(response);
  }

  Future<List<(String, String)>> credits(String mbid) async {
    if (!RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$')
        .hasMatch(mbid)) {
      return [];
    }
    final now = DateTime.now();
    if (_last != null && now.difference(_last!) < const Duration(seconds: 1)) {
      throw StateError('Wait a moment before searching again.');
    }
    _last = now;
    final response = await getData(
      Uri.https('musicbrainz.org', '/ws/2/recording/$mbid', {
        'fmt': 'json',
        'inc': 'artist-rels+recording-rels+label-rels',
      }),
      headers: {'User-Agent': 'NOBAD Music/1.0 (personal music library)'},
    );
    return [
      for (final row in (response['relations'] as List? ?? []).whereType<Map>())
        if (_name(row) case final String name)
          ((row['type'] ?? row['target-type']).toString(), name),
    ].take(60).toList();
  }

  String? _name(Map relation) {
    final data = relation[relation['target-type']];
    if (data is! Map) return null;
    final value = data['name'] ?? data['title'];
    return value is String && value.isNotEmpty ? value : null;
  }

  static List<Recording> decodeRecordings(Data response) {
    final rows = response['recordings'];
    if (rows is! List) return [];
    final matches = <Recording>[];
    for (final value in rows) {
      if (value is! Map) continue;
      final title = value['title'];
      final mbid = value['id'];
      final credit = value['artist-credit'];
      if (title is! String ||
          mbid is! String ||
          credit is! List ||
          !RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$')
              .hasMatch(mbid)) {
        continue;
      }
      final artist = credit
          .whereType<Map>()
          .map((c) => '${c['name'] ?? ''}${c['joinphrase'] ?? ''}')
          .join();
      if (artist.trim().isEmpty) continue;
      final release = value['first-release-date'] ?? '';
      final qualifier = value['disambiguation'] ?? '';
      matches.add(
        Recording(
          mbid,
          title,
          artist,
          [
            release,
            qualifier,
          ].where((v) => v.toString().isNotEmpty).join(' · '),
          value['length'] is int ? value['length'] : null,
        ),
      );
    }
    return matches;
  }
}
