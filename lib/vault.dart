import 'dart:io';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class Vault {
  static const channel = MethodChannel('aura/vault');
  static const labels = {
    'youtube': 'YouTube Data API key',
    'spotify': 'Spotify access token',
    'lastfm': 'Last.fm API key',
    'gateway': 'Personal gateway token',
    'llm': 'Cloud model API key',
  };
  static const internal = {'spotifySession', 'googleSession'};
  static Future<File> file(String key) async {
    if (!labels.containsKey(key) && !internal.contains(key)) {
      throw ArgumentError();
    }
    return File('${(await getApplicationSupportDirectory()).path}/$key.aura');
  }

  static Future<void> write(String key, String value) async {
    final f = await file(key);
    if (value.isEmpty) {
      if (await f.exists()) await f.delete();
      return;
    }
    final protected = await channel.invokeMethod<Uint8List>(
      'seal',
      Uint8List.fromList(const Utf8Encoder().convert(value)),
    );
    if (protected == null) throw StateError('Device encryption unavailable');
    final pending = File('${f.path}.tmp');
    await pending.writeAsBytes(protected, flush: true);
    await pending.rename(f.path);
  }

  static Future<String?> read(String key) async {
    final f = await file(key);
    if (!await f.exists()) return null;
    final bytes = await channel.invokeMethod<Uint8List>(
      'open',
      await f.readAsBytes(),
    );
    return const Utf8Decoder().convert(bytes!);
  }
}
