import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'agent.dart';
import 'store.dart';

const _audioLimit = 128 * 1024 * 1024;
const _formats = {'aac', 'flac', 'm4a', 'mp3', 'ogg', 'opus', 'wav'};
final _digest = RegExp(r'^[a-f0-9]{64}$');

Future<({int uploaded, int downloaded, int lyrics, int skipped})>
syncPersonalLibrary(
  Store store,
  Uri gateway,
  String token,
  Directory support,
  Future<Data> Function(Uri url, Data body, [String? token]) post,
) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  final prefix = 'libraryReplica:${gateway.origin}';
  final cursorKey = '$prefix:cursor';
  final local = <String, String>{};
  final changes = <Data>[];
  var uploaded = 0, downloaded = 0, lyrics = 0, skipped = 0;

  Future<HttpClientRequest> blob(String method, String digest) async {
    final request = await client.openUrl(
      method,
      gateway.resolve('/library/blob/$digest'),
    );
    request.followRedirects = false;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    return request;
  }

  Future<void> upload(File file, _AudioReplica audio) async {
    final probe = await (await blob(
      'HEAD',
      audio.digest,
    )).close().timeout(const Duration(seconds: 25));
    await probe.drain<void>().timeout(const Duration(seconds: 25));
    if (probe.statusCode == HttpStatus.ok) return;
    if (probe.statusCode != HttpStatus.notFound) {
      throw HttpException('Gateway file access failed (${probe.statusCode})');
    }
    final request = await blob('PUT', audio.digest);
    request.contentLength = audio.size;
    request.headers.contentType = ContentType.binary;
    await request.addStream(
      file.openRead().timeout(const Duration(seconds: 40)),
    );
    final response = await request.close().timeout(const Duration(seconds: 60));
    await response.drain<void>().timeout(const Duration(seconds: 25));
    if (response.statusCode != HttpStatus.created &&
        response.statusCode != HttpStatus.noContent) {
      throw HttpException(
        'Gateway file upload failed (${response.statusCode})',
      );
    }
    uploaded++;
  }

  Future<void> download(Data change) async {
    final audio = _AudioReplica.fromJson(change);
    if (local.containsKey(audio.digest)) return;
    final folder = Directory('${support.path}/synced-audio/${audio.digest}');
    await folder.create(recursive: true);
    final safeName = audio.name.replaceAll(
      RegExp(r'[<>:"/\\|?*\x00-\x1f]'),
      '_',
    );
    final file = File('${folder.path}/track-$safeName.${audio.format}');
    if (!await file.exists() || !await _matches(file, audio)) {
      final temp = await folder.createTemp('.partial-');
      try {
        final partial = File('${temp.path}/download');
        final response = await (await blob(
          'GET',
          audio.digest,
        )).close().timeout(const Duration(seconds: 25));
        if (response.statusCode != HttpStatus.ok ||
            response.contentLength != audio.size) {
          await response.drain<void>().timeout(const Duration(seconds: 25));
          throw const HttpException(
            'Gateway file size or response did not match',
          );
        }
        var bytes = 0;
        final input = response.timeout(const Duration(seconds: 40)).map((
          chunk,
        ) {
          bytes += chunk.length;
          if (bytes > audio.size) {
            throw const FormatException('Gateway file is too large');
          }
          return chunk;
        });
        await input.pipe(partial.openWrite());
        if (!await _matches(partial, audio)) {
          throw const FormatException('Gateway file checksum failed');
        }
        if (await file.exists()) await file.delete();
        await partial.rename(file.path);
      } finally {
        await temp.delete(recursive: true);
      }
      downloaded++;
    }
    store.add({
      ...song(change['artist'], change['title']),
      'source': 'file',
      'path': file.path,
    });
    local[audio.digest] = file.path;
  }

  Future<bool> exchange(int cursor, List<Data> outgoing) async {
    final packet = await post(gateway.resolve('/library/sync'), {
      'after': cursor,
      'changes': outgoing,
    }, token);
    final incoming = (packet['changes'] as List).cast<Data>();
    for (final row in incoming) {
      if (row['kind'] == 'audio') {
        await download(row);
      } else if (row['kind'] == 'lyrics') {
        store.mergeLyrics(row);
        lyrics++;
      }
    }
    store.put(cursorKey, (packet['cursor'] as int).toString());
    for (final item in outgoing) {
      store.put('$prefix:sent:${item['revision']}', 'yes');
    }
    return incoming.length == 16;
  }

  try {
    for (final track in store.local()) {
      final file = File(track['path']);
      final stat = await file.stat();
      final name = file.uri.pathSegments.last;
      final format = name.split('.').last.toLowerCase();
      if (stat.type != FileSystemEntityType.file ||
          stat.size <= 0 ||
          stat.size > _audioLimit ||
          !_formats.contains(format) ||
          name.length > 240 ||
          track['artist'].isEmpty ||
          track['title'].isEmpty) {
        skipped++;
        continue;
      }
      final cacheKey = 'libraryHash:${file.path}';
      final signature = '${stat.size}:${stat.modified.microsecondsSinceEpoch}';
      final cached = store.get(cacheKey)?.split('|');
      final digest = cached?.first == signature
          ? cached!.last
          : (await sha256.bind(file.openRead()).first).toString();
      store.put(cacheKey, '$signature|$digest');
      if (local.containsKey(digest)) continue;
      local[digest] = file.path;
      final change = {
        'kind': 'audio',
        'sha256': digest,
        'name': name,
        'format': format,
        'artist': track['artist'],
        'title': track['title'],
        'size': stat.size,
        'edited': stat.modified.millisecondsSinceEpoch.clamp(
          0,
          253402300799999,
        ),
      };
      final revision = sha256
          .convert(utf8.encode(jsonEncode(change)))
          .toString();
      if (store.get('$prefix:sent:$revision') == 'yes') continue;
      if (file.path.contains(
        '${Platform.pathSeparator}synced-audio${Platform.pathSeparator}',
      )) {
        continue;
      }
      await upload(file, _AudioReplica(digest, format, name, stat.size));
      changes.add({...change, 'revision': revision});
    }

    for (final current in store.lyricChanges()) {
      final text = current['text'] as String?;
      if (text != null &&
          (text.isEmpty || utf8.encode(text).length > 64 * 1024)) {
        skipped++;
      } else if (store.get('$prefix:sent:${current['revision']}') != 'yes') {
        changes.add(current);
      }
    }
    var more = true;
    for (var index = 0; index < changes.length || more; index += 16) {
      final cursor = int.parse(store.get(cursorKey) ?? '0');
      more = await exchange(cursor, changes.skip(index).take(16).toList());
    }
    return (
      uploaded: uploaded,
      downloaded: downloaded,
      lyrics: lyrics,
      skipped: skipped,
    );
  } finally {
    client.close(force: true);
  }
}

Future<bool> _matches(File file, _AudioReplica info) async =>
    await file.length() == info.size &&
    (await sha256.bind(file.openRead()).first).toString() == info.digest;

class _AudioReplica {
  final String digest, format, name;
  final int size;
  _AudioReplica(this.digest, this.format, this.name, this.size);

  factory _AudioReplica.fromJson(Data row) {
    final digest = row['sha256'], format = row['format'];
    final name = row['name'], size = row['size'];
    if (digest is! String ||
        !_digest.hasMatch(digest) ||
        format is! String ||
        !_formats.contains(format) ||
        name is! String ||
        name.isEmpty ||
        name.length > 255 ||
        size is! int ||
        size <= 0 ||
        size > _audioLimit ||
        row['artist'] is! String ||
        row['title'] is! String) {
      throw const FormatException('Invalid gateway audio metadata');
    }
    return _AudioReplica(digest, format, name, size);
  }
}
