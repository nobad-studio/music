import 'dart:math';
import 'dart:convert';

import 'agent.dart';
import 'store.dart';

List<String> signals(Data t, int hour) {
  final a = clean(t['artist']), g = clean(t['genre']);
  final slot = hour ~/ 4;
  return [
    'a:$a',
    'a:$a:$slot',
    if (g.isNotEmpty) ...['g:$g', 'g:$g:$slot'],
    for (final tag in (t['tags'] ?? '').toString().split(' '))
      if (tag.isNotEmpty) 'tag:$tag',
  ];
}

double predict(Data model, Data t, int hour) {
  final x = signals(t, hour);
  final z = x.fold<double>(0, (s, k) => s + (model[k] ?? 0)) / sqrt(x.length);
  return 1 / (1 + exp(-z.clamp(-18, 18)));
}

Data replay(
  List<Data> records, {
  Data current = const {},
  bool hasCurrent = false,
}) {
  final split = (records.length * .8).floor();
  final base = <String, dynamic>{}, shadow = <String, dynamic>{};
  double slow = 0, fast = 0, existing = 0;
  for (var i = 0; i < records.length; i++) {
    final e = records[i], t = e['song'] as Data;
    final hour = e['hour'] as int;
    final target = e['success'] == true ? 1.0 : 0.0;
    final a = predict(base, t, hour), b = predict(shadow, t, hour);
    if (i >= split) {
      slow += pow(target - a, 2);
      fast += pow(target - b, 2);
      existing += pow(target - predict(current, t, hour), 2);
      continue;
    }
    for (final f in signals(t, hour)) {
      base[f] = (base[f] ?? 0) + .18 * (target - a);
      shadow[f] = (shadow[f] ?? 0) * .97 + .5 * (target - b);
    }
  }
  final n = max(1, records.length - split);
  return {
    'base': base,
    'shadow': shadow,
    'slow': slow / n,
    'fast': fast / n,
    'n': records.length - split,
    if (hasCurrent) 'current': existing / n,
  };
}

List<Data> examples(Store store) {
  final rows = store.db.select(
    """SELECT action,context,metadata,timestamp FROM events JOIN tracks USING(track_id)
 WHERE events.source<>'synth' AND action IN ('played30','earlySkip','like','skip') ORDER BY timestamp DESC, events.rowid DESC LIMIT 5000""",
  );
  return [
    for (final r in rows.reversed)
      {
        'song': jsonDecode(r['metadata']),
        'hour':
            ((jsonDecode(r['context']) as Map)['hour'] as int?) ??
            DateTime.fromMillisecondsSinceEpoch(r['timestamp']).hour,
        'success': ['played30', 'like'].contains(r['action']),
      },
  ];
}

void install(Store store, Agent a, Data scores) {
  final active = store.get('active') ?? 'base';
  final currentScore = scores['current'] as double?;
  final candidateError = min<double>(scores['fast'], scores['slow']);
  if (currentScore != null &&
      (scores['n'] < 10 || candidateError + .005 >= currentScore)) {
    store.tx(() {
      store.put('evaluated', DateTime.now().millisecondsSinceEpoch.toString());
      store.put(
        'audit',
        'Kept deployed model. Held-out error ${currentScore.toStringAsFixed(3)} vs challenger ${candidateError.toStringAsFixed(3)} across ${scores["n"]} outcomes.',
      );
    });
    return;
  }
  final enough = scores['n'] >= 10;
  var next = active;
  if (enough) {
    if (scores['fast'] + .005 < scores['slow']) next = 'shadow';
    if (scores['slow'] + .005 < scores['fast']) next = 'base';
  }
  final now = DateTime.now().millisecondsSinceEpoch;
  if (enough && currentScore != null) {
    next = scores['fast'] < scores['slow'] ? 'shadow' : 'base';
  }
  store.tx(() {
    store.db.execute(
      "UPDATE models SET status='archived' WHERE status='active'",
    );
    for (final name in ['base', 'shadow']) {
      store.db.execute(
        'INSERT INTO models(created,parameters,metric,status) VALUES(?,?,?,?)',
        [
          now,
          jsonEncode(scores[name]),
          scores[name == 'base' ? 'slow' : 'fast'],
          next == name ? 'active' : 'challenger',
        ],
      );
    }
    store.db.execute(
      'DELETE FROM models WHERE version NOT IN (SELECT version FROM models ORDER BY version DESC LIMIT 16)',
    );
    store.put('active', next);
    store.put('deployedAt', now.toString());
    store.put(
      'deploymentBoundary',
      (store.db.select('SELECT max(rowid) AS r FROM events').first['r'] ?? 0)
          .toString(),
    );
    store.put('evaluated', now.toString());
    store.put(
      'audit',
      '${enough ? (active == next ? 'Retained $next' : 'Switched to $next') : 'Collecting feedback'} Â· ${scores['n']} held out\nPrediction error Â· baseline ${scores['slow'].toStringAsFixed(3)} / adaptive ${scores['fast'].toStringAsFixed(3)}. Lower is better.',
    );
  });
  a.model = scores[next];
}

bool rollback(Store store, Agent a, {String? reason}) {
  final row = store.db
      .select(
        "SELECT * FROM models WHERE status='archived' ORDER BY version DESC LIMIT 1",
      )
      .firstOrNull;
  if (row == null) return false;
  store.tx(() {
    store.db.execute(
      "UPDATE models SET status='reverted' WHERE status='active'",
    );
    store.db.execute("UPDATE models SET status='active' WHERE version=?", [
      row['version'],
    ]);
    store.put('active', row['version'] % 2 == 1 ? 'base' : 'shadow');
    store.put(
      'audit',
      'Restored model ${row['version']}${reason == null ? '' : ' · $reason'}',
    );
    store.put('deploymentBoundary', '');
    store.put('evaluated', DateTime.now().millisecondsSinceEpoch.toString());
  });
  a.model = jsonDecode(row['parameters']);
  return true;
}

/// Compare the deployed and previous models against feedback collected after rollout.
bool reviewDeployment(Store store, Agent agent) {
  final boundary = int.tryParse(store.get('deploymentBoundary') ?? '');
  if (boundary == null) return false;
  final old = store.db
      .select(
        "SELECT parameters FROM models WHERE status='archived' ORDER BY version DESC LIMIT 1",
      )
      .firstOrNull;
  if (old == null) return false;
  final previous = jsonDecode(old['parameters']) as Data;
  final fresh = store.db.select(
    '''SELECT action,context,metadata,timestamp FROM events JOIN tracks USING(track_id)
 WHERE events.rowid>? AND events.source<>'synth' AND action IN ('played30','earlySkip','like','skip')
 ORDER BY events.rowid DESC LIMIT 80''',
    [boundary],
  );
  if (fresh.length < 20) return false;
  double gap = 0;
  for (final row in fresh) {
    final track = jsonDecode(row['metadata']) as Data;
    final hour =
        (jsonDecode(row['context']) as Map)['hour'] as int? ??
        DateTime.fromMillisecondsSinceEpoch(row['timestamp']).hour;
    final target = ['played30', 'like'].contains(row['action']) ? 1.0 : 0.0;
    gap +=
        pow(target - predict(agent.model, track, hour), 2) -
        pow(target - predict(previous, track, hour), 2);
  }
  if (gap / fresh.length < .03) return false;
  return rollback(
    store,
    agent,
    reason:
        'New feedback favored the previous model across ${fresh.length} outcomes',
  );
}
