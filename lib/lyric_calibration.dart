import 'dart:math';

import 'agent.dart';
import 'lyrics.dart';

/// Estimates an offset only when independent timestamps agree on matching,
/// unique lyric lines spread across the recording.
int? calibratedOffset(List<Line> existing, List<Line> reference) {
  Map<String, List<int>> locations(List<Line> lines) {
    final times = <String, List<int>>{};
    for (final line in lines) {
      final label = clean(line.text);
      if (line.ms >= 0 && label.length >= 8) {
        times.putIfAbsent(label, () => []).add(line.ms);
      }
    }
    return times;
  }

  final base = locations(existing);
  final checked = locations(reference);
  final anchors = <(int, int)>[];
  for (final key in base.keys) {
    final source = base[key]!, target = checked[key];
    if (source.length == 1 && target?.length == 1) {
      anchors.add((target!.single, source.single - target.single));
    }
  }
  if (anchors.length < 4) return null;
  anchors.sort((a, b) => a.$1.compareTo(b.$1));
  if (anchors.last.$1 - anchors.first.$1 < 16000) return null;
  final offsets = anchors.map((a) => a.$2).toList()..sort();
  final median = offsets[offsets.length ~/ 2];
  if (median.abs() > 12000) return null;
  final agree = anchors.where((a) => (a.$2 - median).abs() <= 300).length;
  if (agree < max(4, (anchors.length * .75).ceil())) return null;
  final early = anchors.take(anchors.length ~/ 2).map((a) => a.$2).toList()
    ..sort();
  final late = anchors.skip(anchors.length ~/ 2).map((a) => a.$2).toList()
    ..sort();
  if ((early[early.length ~/ 2] - late[late.length ~/ 2]).abs() > 400) {
    return null;
  }
  return median;
}

/// Returns null when evidence is missing or too short. Supports small changes
/// to leading silence by comparing nearby frame offsets.
double? fingerprintSimilarity(Object? previous, Object? current) {
  if (previous is! List ||
      current is! List ||
      min(previous.length, current.length) < 40 ||
      max(previous.length, current.length) > 600 ||
      previous.any((x) => x is! int) ||
      current.any((x) => x is! int)) {
    return null;
  }
  var best = 0.0;
  for (var delta = -12; delta <= 12; delta++) {
    final i = max(0, delta), j = max(0, -delta);
    final n = min(previous.length - i, current.length - j);
    if (n < 40) continue;
    var difference = 0;
    for (var sample = 0; sample < n; sample++) {
      var bits =
          ((previous[i + sample] as int) ^ (current[j + sample] as int)) &
          0xffffffff;
      while (bits != 0) {
        bits &= bits - 1;
        difference++;
      }
    }
    best = max(best, 1 - difference / (32 * n));
  }
  return best;
}
