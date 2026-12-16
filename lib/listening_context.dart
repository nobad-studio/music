import 'dart:convert';
import 'dart:math';

import 'agent.dart';
import 'store.dart';

const listeningModes = [
  'Focus',
  'Workout',
  'Road Trip',
  'Party',
  'Sleep',
  'Throwback',
];

class ListeningContext {
  final String name;
  final Map<String, double> affinities;
  const ListeningContext(this.name, this.affinities);

  double score(Data track) {
    final artist = affinities['a:${clean(track['artist'])}'] ?? 0;
    final genre =
        affinities['g:${clean((track['genre'] ?? '').toString())}'] ?? 0;
    return (atan(artist) * .32 + atan(genre) * .20).toDouble();
  }
}

ListeningContext? inferListeningContext(Store store, {DateTime? now}) {
  final clock = now ?? DateTime.now();
  final rows = store.db.select(
    """SELECT timestamp,context,artist,metadata,action
 FROM events JOIN tracks USING(track_id)
 WHERE events.source<>'synth' AND action IN ('played30','earlySkip')
 AND timestamp>=? AND json_valid(context)
 ORDER BY timestamp DESC LIMIT 400""",
    [clock.subtract(const Duration(days: 45)).millisecondsSinceEpoch],
  );
  final profiles = <String, Map<String, double>>{};
  final confidence = <String, double>{};
  final counts = <String, int>{};
  for (final row in rows) {
    final context = jsonDecode(row['context']);
    if (context is! Map || !listeningModes.contains(context['mode'])) continue;
    final mode = context['mode'] as String;
    final timestamp = DateTime.fromMillisecondsSinceEpoch(row['timestamp']);
    final h = (clock.hour - timestamp.hour).abs();
    final hourDistance = min(h, 24 - h);
    final days = clock.difference(timestamp).inHours / 24;
    final weight = exp(-days / 20) * exp(-hourDistance / 2.8);
    final liked = row['action'] == 'played30';
    final track = jsonDecode(row['metadata']);
    if (track is! Map) continue;
    confidence.update(
      mode,
      (v) => v + weight * (liked ? 1 : -.35),
      ifAbsent: () => weight * (liked ? 1 : -.35),
    );
    if (liked) counts.update(mode, (v) => v + 1, ifAbsent: () => 1);
    final profile = profiles.putIfAbsent(mode, () => {});
    for (final key in [
      'a:${clean(row['artist'])}',
      'g:${clean((track['genre'] ?? '').toString())}',
    ]) {
      if (key.length <= 2) continue;
      profile.update(
        key,
        (v) => v + weight * (liked ? 1 : -.75),
        ifAbsent: () => weight * (liked ? 1 : -.75),
      );
    }
  }
  final ranked =
      confidence.keys
          .where(
            (mode) => (counts[mode] ?? 0) >= 4 && (confidence[mode] ?? 0) > 1,
          )
          .toList()
        ..sort((a, b) => confidence[b]!.compareTo(confidence[a]!));
  if (ranked.isEmpty) return null;
  final mode = ranked.first;
  return ListeningContext(mode, profiles[mode]!);
}
