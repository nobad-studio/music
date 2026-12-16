import 'dart:convert';
import 'dart:io';

/// Account evidence from explicitly selected exports. Only domains survive import.
const musicDomains = {
  'spotify.com',
  'youtube.com',
  'last.fm',
  'listenbrainz.org',
  'soundcloud.com',
  'bandcamp.com',
  'music.apple.com',
  'music.amazon.com',
  'tidal.com',
  'deezer.com',
  'jiosaavn.com',
  'boomplay.com',
  'audiomack.com',
};

String? musicDomain(String host) {
  final h = host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
  return musicDomains.where((d) => h == d || h.endsWith('.$d')).firstOrNull;
}

Iterable<List<String>> csvRows(String input) sync* {
  final value = StringBuffer();
  var row = <String>[];
  var quoted = false;
  for (var i = 0; i < input.length; i++) {
    final c = input[i];
    if (c == '"') {
      if (quoted && i + 1 < input.length && input[i + 1] == '"') {
        value.write('"');
        i++;
      } else if (quoted || value.isEmpty) {
        quoted = !quoted;
      } else {
        value.write(c);
      }
    } else if (!quoted && (c == ',' || c == '\r' || c == '\n')) {
      row.add(value.toString());
      value.clear();
      if (c != ',') {
        if (c == '\r' && i + 1 < input.length && input[i + 1] == '\n') i++;
        yield row;
        row = [];
      }
    } else {
      value.write(c);
    }
  }
  if (quoted) throw const FormatException('Incomplete CSV row');
  if (value.isNotEmpty || row.isNotEmpty) yield [...row, value.toString()];
}

Set<String> loginDomains(String csv) {
  final records = csvRows(csv.replaceFirst('\uFEFF', '')).iterator;
  if (!records.moveNext()) return {};
  final index = records.current.indexWhere(
    (k) => const {
      'url',
      'origin',
      'website',
      'login_uri',
    }.contains(k.trim().toLowerCase()),
  );
  if (index < 0) {
    throw const FormatException('CSV requires a website or URL column');
  }
  final domains = <String>{};
  while (records.moveNext()) {
    final row = records.current;
    if (row.length <= index) continue;
    final uri = Uri.tryParse(row[index].trim());
    if (uri == null || !{'https', 'http'}.contains(uri.scheme)) continue;
    final domain = musicDomain(uri.host);
    if (domain != null) domains.add(domain);
  }
  return domains;
}

Set<String> mailDomains(String eml) {
  // Inspect only the outer From header. Body, recipients and attachments are ignored.
  final headers = eml.split(RegExp(r'\r?\n\r?\n')).first;
  final from = RegExp(
    r'^from:[^\r\n]*(?:\r?\n[ \t]+[^\r\n]*)*',
    caseSensitive: false,
    multiLine: true,
  ).firstMatch(headers)?.group(0);
  if (from == null) return {};
  return {
    for (final match in RegExp(r'@([a-zA-Z0-9.-]+)').allMatches(from))
      if (musicDomain(match[1]!) case final String domain) domain,
  };
}

Future<List<String>> readFootprint((String, String) input) async {
  final file = File(input.$1);
  if (await file.length() > 16 * 1024 * 1024) {
    throw const FormatException('Export exceeds 16 MB');
  }
  final raw = utf8.decode(await file.readAsBytes(), allowMalformed: true);
  final result = input.$2 == 'login' ? loginDomains(raw) : mailDomains(raw);
  return result.toList()..sort();
}
