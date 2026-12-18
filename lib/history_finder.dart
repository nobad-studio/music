import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

/// Where exported listening history usually lands on a desktop.
List<Directory> historyFolders() {
  final home =
      Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
  if (home == null || Platform.isAndroid || Platform.isIOS) return const [];
  return [
    for (final name in ['Downloads', 'Documents', 'Desktop'])
      Directory('$home${Platform.pathSeparator}$name'),
  ];
}

final _exportName = RegExp(
  r'^(StreamingHistory\d*|StreamingHistory_music_\d+|Streaming_History_Audio_.+|watch-history)\.json$',
  caseSensitive: false,
);

/// Which service a history export file came from.
String exportService(String path) =>
    path.toLowerCase().contains('watch-history') ? 'YouTube' : 'Spotify';

/// Finds Spotify and YouTube (Google Takeout) history exports in Downloads,
/// Documents and Desktop, up to three folders deep. Only file names are
/// matched; nothing is read until the listener chooses to import.
Future<List<File>> findHistoryExports({int depth = 3}) async {
  final found = <File>[];
  Future<void> walk(Directory dir, int level) async {
    if (level > depth || found.length >= 40) return;
    try {
      await for (final e in dir.list(followLinks: false)) {
        final name =
            e.uri.pathSegments.where((x) => x.isNotEmpty).lastOrNull ?? '';
        if (e is File && _exportName.hasMatch(name)) {
          if (await e.length() <= 64 * 1024 * 1024) found.add(e);
        } else if (e is Directory &&
            !name.startsWith('.') &&
            name.toLowerCase() != 'node_modules') {
          await walk(e, level + 1);
        }
      }
    } catch (_) {
      // Folders we cannot read are skipped.
    }
  }

  for (final d in historyFolders()) {
    if (await d.exists()) await walk(d, 0);
  }
  return found;
}

/// A stable key for a file version, so the same export is offered once.
Future<String> exportKey(File f) async =>
    '${f.path}|${(await f.lastModified()).millisecondsSinceEpoch}';

/// Keeps a dated copy of the listening database in
/// Documents/NOBAD Music/Backups, at most one a day, and the newest seven.
/// Returns the backup path when one was written.
Future<String?> backupHistory(Database db) async {
  final home =
      Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
  if (home == null || Platform.isAndroid || Platform.isIOS) return null;
  final sep = Platform.pathSeparator;
  final dir = Directory('$home${sep}Documents${sep}NOBAD Music${sep}Backups');
  await dir.create(recursive: true);
  final day = DateTime.now().toIso8601String().substring(0, 10);
  final target = File('${dir.path}${sep}history-$day.db');
  if (await target.exists()) return null;
  // VACUUM INTO writes a consistent copy while the database stays open.
  db.execute('VACUUM INTO ?', [target.path]);
  final copies =
      (await dir.list().toList())
          .whereType<File>()
          .where(
            (f) => RegExp(r'history-\d{4}-\d{2}-\d{2}\.db$').hasMatch(f.path),
          )
          .toList()
        ..sort((a, b) => b.path.compareTo(a.path));
  for (final old in copies.skip(7)) {
    await old.delete();
  }
  return target.path;
}
