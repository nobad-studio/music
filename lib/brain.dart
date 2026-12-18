// On-device language model for meaning-based search and the assistant.
//
// Uses all-MiniLM-L6-v2 (int8 ONNX, about 23 MB) run by ONNX Runtime in a
// background isolate. Nothing leaves the device after the one-time download.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:onnxruntime/onnxruntime.dart';
import 'package:path_provider/path_provider.dart';

import 'agent.dart';

const _repo =
    'https://huggingface.co/Xenova/all-MiniLM-L6-v2/resolve/751bff37182d3f1213fa05d7196b954e230abad9';
const _modelSha256 =
    'afdb6f1a0e45b715d0bb9b11772f032c399babd23bfc31fed1c170afc848bdb1';
const _modelBytes = 22972370;
const _vocabGitSha1 = 'fb140275c155a9c7c5a3b3e0e77a9e839594a938';
const modelLabel = 'MiniLM · 23 MB · runs on this device';

/// BERT uncased WordPiece tokenizer.
class WordPiece {
  final Map<String, int> vocab;
  late final int cls = vocab['[CLS]']!,
      sep = vocab['[SEP]']!,
      unk = vocab['[UNK]']!;
  WordPiece(String vocabText)
    : vocab = {
        for (final (i, w) in const LineSplitter().convert(vocabText).indexed)
          w: i,
      };

  static bool _cjk(int c) =>
      (c >= 0x4E00 && c <= 0x9FFF) ||
      (c >= 0x3400 && c <= 0x4DBF) ||
      (c >= 0xF900 && c <= 0xFAFF) ||
      (c >= 0x20000 && c <= 0x2FA1F);
  static const _from =
      'àáâãäåāăąçćčďèéêëēėęěìíîïīįłñńňòóôõöøōőřśšşťùúûüūůűųýÿžźż';
  static const _to =
      'aaaaaaaaacccdeeeeeeeeiiiiiilnnnoooooooorsssstuuuuuuuuyyzzz';
  static final _plain = {
    for (var i = 0; i < _from.length; i++) _from[i]: _to[i],
  };
  static final _word = RegExp(r'[\p{L}\p{N}\p{M}]', unicode: true);

  /// Lowercases, drops accents and splits on spaces and punctuation.
  static List<String> basic(String text) {
    final out = <String>[];
    final buf = StringBuffer();
    void flush() {
      if (buf.isNotEmpty) out.add(buf.toString());
      buf.clear();
    }

    for (final r in text.toLowerCase().runes) {
      if (r >= 0x300 && r <= 0x36F) continue; // combining accents
      final ch = _plain[String.fromCharCode(r)] ?? String.fromCharCode(r);
      if (ch.trim().isEmpty) {
        flush();
      } else if (_cjk(r) || !_word.hasMatch(ch)) {
        flush();
        if (r > 0x1F) out.add(ch);
      } else {
        buf.write(ch);
      }
    }
    flush();
    return out;
  }

  List<int> encode(String text, {int max = 64}) {
    final ids = <int>[cls];
    for (final w in basic(text)) {
      if (ids.length >= max - 1) break;
      if (w.length > 100) {
        ids.add(unk);
        continue;
      }
      final pieces = <int>[];
      var start = 0;
      var bad = false;
      while (start < w.length) {
        var end = w.length;
        int? found;
        while (start < end) {
          final sub = (start > 0 ? '##' : '') + w.substring(start, end);
          found = vocab[sub];
          if (found != null) break;
          end--;
        }
        if (found == null) {
          bad = true;
          break;
        }
        pieces.add(found);
        start = end;
      }
      ids.addAll(bad ? [unk] : pieces);
    }
    if (ids.length > max - 1) ids.length = max - 1;
    return ids..add(sep);
  }
}

double cosine(Float32List a, Float32List b) {
  var s = 0.0;
  for (var i = 0; i < a.length; i++) {
    s += a[i] * b[i];
  }
  return s;
}

void _worker(List<Object> args) {
  final reply = args[0] as SendPort;
  try {
    OrtEnv.instance.init();
    final options = OrtSessionOptions()
      ..setIntraOpNumThreads(max(1, min(4, Platform.numberOfProcessors ~/ 2)))
      ..setSessionGraphOptimizationLevel(GraphOptimizationLevel.ortEnableAll);
    // From bytes: on Windows the runtime misreads non-ASCII-safe file paths.
    final session = OrtSession.fromBuffer(
      File(args[1] as String).readAsBytesSync(),
      options,
    );
    final tok = WordPiece(args[2] as String);
    final inbox = ReceivePort();
    reply.send(inbox.sendPort);
    inbox.listen((message) {
      final [int ticket, List<String> texts] = message as List;
      try {
        final encoded = [for (final t in texts) tok.encode(t)];
        final width = encoded.map((e) => e.length).reduce(max);
        final n = encoded.length;
        final ids = Int64List(n * width), mask = Int64List(n * width);
        for (var r = 0; r < n; r++) {
          for (var c = 0; c < encoded[r].length; c++) {
            ids[r * width + c] = encoded[r][c];
            mask[r * width + c] = 1;
          }
        }
        final shape = [n, width];
        final inputs = {
          'input_ids': OrtValueTensor.createTensorWithDataList(ids, shape),
          'attention_mask': OrtValueTensor.createTensorWithDataList(
            mask,
            shape,
          ),
          'token_type_ids': OrtValueTensor.createTensorWithDataList(
            Int64List(n * width),
            shape,
          ),
        };
        final run = OrtRunOptions();
        final outputs = session.run(run, inputs);
        final hidden = outputs.first!.value as List;
        final vectors = <Float32List>[];
        for (var r = 0; r < n; r++) {
          final rows = hidden[r] as List;
          final v = Float32List(384);
          final len = encoded[r].length;
          for (var c = 0; c < len; c++) {
            final row = rows[c] as List;
            for (var k = 0; k < 384; k++) {
              v[k] += (row[k] as num).toDouble();
            }
          }
          var norm = 0.0;
          for (var k = 0; k < 384; k++) {
            v[k] /= len;
            norm += v[k] * v[k];
          }
          norm = sqrt(norm);
          if (norm > 0) {
            for (var k = 0; k < 384; k++) {
              v[k] /= norm;
            }
          }
          vectors.add(v);
        }
        for (final v in inputs.values) {
          v.release();
        }
        for (final o in outputs) {
          o?.release();
        }
        run.release();
        reply.send([ticket, vectors]);
      } catch (e) {
        reply.send([ticket, 'error: $e']);
      }
    });
  } catch (e) {
    reply.send('error: $e');
  }
}

/// The on-device model: download, load, embed, and search by meaning.
class Brain {
  Brain._();
  static final instance = Brain._();

  SendPort? _port;
  ReceivePort? _inbox;
  Completer<void>? _loading;
  final _waiting = <int, Completer<List<Float32List>>>{};
  var _ticket = 0;
  final _cache = <String, Float32List>{};
  var _dirty = false;
  Timer? _saveTimer;

  /// Download progress from 0 to 1 while fetching, otherwise null.
  double? progress;
  String? error;
  bool get loaded => _port != null;

  static Future<Directory> folder() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}${Platform.pathSeparator}models');
  }

  static Future<File> _file(String name) async =>
      File('${(await folder()).path}${Platform.pathSeparator}$name');

  Future<bool> installed() async =>
      await (await _file('minilm-int8.onnx')).exists() &&
      await (await _file('vocab.txt')).exists();

  /// Fetches the model once and checks it against pinned hashes.
  Future<void> download({void Function(double)? onProgress}) async {
    final dir = await folder();
    await dir.create(recursive: true);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..userAgent = 'NOBAD-Music';
    try {
      Future<HttpClientResponse> open(String path) async {
        final res = await (await client.getUrl(Uri.parse('$_repo/$path')))
            .close();
        if (res.statusCode != 200) {
          throw HttpException('Download failed (${res.statusCode})');
        }
        return res;
      }

      progress = 0;
      onProgress?.call(0);
      // Vocabulary: small, checked against its git blob hash.
      final words = BytesBuilder(copy: false);
      await for (final c in await open('vocab.txt')) {
        words.add(c);
      }
      final vocab = words.takeBytes();
      final blob = sha1.convert([
        ...utf8.encode('blob ${vocab.length}\x00'),
        ...vocab,
      ]);
      if (blob.toString() != _vocabGitSha1) {
        throw StateError('Model file failed its checksum');
      }
      await (await _file('vocab.txt')).writeAsBytes(vocab);

      // Model: streamed to disk and checked against its SHA-256.
      final target = await _file('minilm-int8.onnx');
      final part = File('${target.path}.part');
      final sink = part.openWrite();
      final hashOut = _DigestSink();
      final hasher = sha256.startChunkedConversion(hashOut);
      var got = 0;
      try {
        await for (final chunk in await open('onnx/model_int8.onnx')) {
          sink.add(chunk);
          hasher.add(chunk);
          got += chunk.length;
          progress = min(1, got / _modelBytes);
          onProgress?.call(progress!);
        }
      } finally {
        await sink.close();
      }
      hasher.close();
      if (hashOut.value.toString() != _modelSha256) {
        await part.delete();
        throw StateError('Model file failed its checksum');
      }
      await part.rename(target.path);
    } finally {
      progress = null;
      client.close(force: true);
    }
  }

  Future<void> remove() async {
    unload();
    _cache.clear();
    final dir = await folder();
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  void unload() {
    _inbox?.close();
    _inbox = null;
    _port = null;
    _loading = null;
    for (final c in _waiting.values) {
      c.completeError(StateError('Model stopped'));
    }
    _waiting.clear();
  }

  /// Starts the background model if it is installed. Safe to call often.
  Future<bool> load() async {
    if (_port != null) return true;
    if (_loading != null) {
      await _loading!.future.catchError((_) {});
      return _port != null;
    }
    if (!await installed()) return false;
    final loading = _loading = Completer<void>();
    try {
      final vocab = await (await _file('vocab.txt')).readAsString();
      final inbox = _inbox = ReceivePort();
      final ready = Completer<SendPort>();
      inbox.listen((m) {
        if (m is SendPort) {
          ready.complete(m);
        } else if (m is String) {
          if (!ready.isCompleted) ready.completeError(StateError(m));
        } else if (m is List) {
          final c = _waiting.remove(m[0]);
          final body = m[1];
          if (body is String) {
            c?.completeError(StateError(body));
          } else {
            c?.complete(List<Float32List>.from(body));
          }
        }
      });
      await Isolate.spawn(_worker, [
        inbox.sendPort,
        (await _file('minilm-int8.onnx')).path,
        vocab,
      ]);
      _port = await ready.future.timeout(const Duration(seconds: 30));
      await _readCache();
      error = null;
      loading.complete();
      return true;
    } catch (e) {
      error = '$e';
      unload();
      loading.completeError(e);
      return false;
    }
  }

  Future<List<Float32List>> embed(List<String> texts) async {
    if (texts.isEmpty) return [];
    if (!await load()) throw StateError('Model not installed');
    final out = <Float32List>[];
    for (var i = 0; i < texts.length; i += 32) {
      final c = Completer<List<Float32List>>();
      final t = ++_ticket;
      _waiting[t] = c;
      _port!.send([t, texts.sublist(i, min(i + 32, texts.length))]);
      out.addAll(await c.future);
    }
    return out;
  }

  static String describe(Data t) => [
    '${t['title']} by ${t['artist']}',
    if ((t['album'] ?? '').toString().isNotEmpty) 'album ${t['album']}',
    if ((t['genre'] ?? '').toString().isNotEmpty) '${t['genre']}',
    if ((t['tags'] ?? '').toString().isNotEmpty) '${t['tags']}',
  ].join('. ');

  /// Vectors for tracks, cached on disk so each song is read only once.
  Future<List<Float32List>> vectors(List<Data> tracks) async {
    final keys = [for (final t in tracks) _key(t)];
    final missing = <int>[
      for (var i = 0; i < tracks.length; i++)
        if (!_cache.containsKey(keys[i])) i,
    ];
    if (missing.isNotEmpty) {
      final made = await embed([for (final i in missing) describe(tracks[i])]);
      for (var j = 0; j < missing.length; j++) {
        _cache[keys[missing[j]]] = made[j];
      }
      _dirty = true;
      _saveTimer?.cancel();
      _saveTimer = Timer(const Duration(seconds: 3), _writeCache);
    }
    return [for (final k in keys) _cache[k]!];
  }

  String _key(Data t) => '${id(t)}|${t['genre'] ?? ''}|${t['tags'] ?? ''}';

  /// Tracks ranked by how close they are in meaning to [query].
  Future<List<(Data, double)>> search(
    String query,
    List<Data> tracks, {
    int limit = 30,
    double floor = .28,
  }) async {
    if (query.trim().isEmpty || tracks.isEmpty) return [];
    final q = (await embed([query])).first;
    final v = await vectors(tracks);
    final scored = [
      for (var i = 0; i < tracks.length; i++) (tracks[i], cosine(q, v[i])),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return scored.where((s) => s.$2 >= floor).take(limit).toList();
  }

  // Short examples of what people ask for, one list per assistant action.
  static const _intents = {
    'search_music': [
      'play some music',
      'search for a song',
      'put on something chill',
      'play songs by this artist',
      'find me sad songs for a rainy night',
    ],
    'find_similar': [
      'songs like this one',
      'more like this',
      'find similar tracks',
      'recommend something that sounds like',
    ],
    'get_taste_profile': [
      'what is my music taste',
      'show my listening stats',
      'who are my top artists',
      'what do I listen to the most',
    ],
    'check_heard': [
      'have I heard this song before',
      'did I already listen to this',
      'is this in my history',
    ],
    'plan_set': [
      'start a dj set',
      'make a party mix',
      'switch to workout mode',
      'music to help me focus',
      'songs to fall asleep to',
    ],
    'fetch_lyrics': [
      'show the lyrics',
      'what are the words to this song',
      'sing along',
    ],
    'add_to_playlist': [
      'save this song',
      'add this to my playlist',
      'keep this track',
    ],
    'explain_pick': [
      'why did you pick this',
      'why this song',
      'explain the recommendation',
    ],
  };
  Map<String, List<Float32List>>? _intentVectors;
  List<Float32List>? _modeVectors;

  /// Picks an assistant action for [text] by meaning.
  Future<(String, double)> intent(String text) async {
    _intentVectors ??= {
      for (final e in _intents.entries) e.key: await embed(e.value),
    };
    final q = (await embed([text])).first;
    var best = ('search_music', 0.0);
    for (final e in _intentVectors!.entries) {
      for (final v in e.value) {
        final s = cosine(q, v);
        if (s > best.$2) best = (e.key, s);
      }
    }
    return best.$2 < .35 ? ('search_music', best.$2) : best;
  }

  /// The DJ mode closest in meaning to [text].
  Future<String> closest(String text, List<String> options) async {
    _modeVectors ??= await embed([for (final m in options) '$m music']);
    final q = (await embed([text])).first;
    var best = (options.first, -1.0);
    for (var i = 0; i < options.length; i++) {
      final s = cosine(q, _modeVectors![i]);
      if (s > best.$2) best = (options[i], s);
    }
    return best.$1;
  }

  Future<void> _readCache() async {
    final f = await _file('vectors.bin');
    if (!await f.exists()) return;
    try {
      final bytes = await f.readAsBytes();
      final data = ByteData.sublistView(bytes);
      var at = 0;
      while (at < bytes.length) {
        final len = data.getUint16(at, Endian.little);
        at += 2;
        final key = utf8.decode(bytes.sublist(at, at + len));
        at += len;
        _cache[key] = Float32List.fromList(
          Float32List.sublistView(
            Uint8List.fromList(bytes.sublist(at, at + 384 * 4)),
          ),
        );
        at += 384 * 4;
      }
    } catch (_) {
      _cache.clear();
    }
  }

  Future<void> _writeCache() async {
    if (!_dirty) return;
    _dirty = false;
    final out = BytesBuilder(copy: false);
    for (final e in _cache.entries) {
      final key = utf8.encode(e.key);
      if (key.length > 65535) continue;
      out.add(
        (ByteData(
          2,
        )..setUint16(0, key.length, Endian.little)).buffer.asUint8List(),
      );
      out.add(key);
      out.add(e.value.buffer.asUint8List(e.value.offsetInBytes, 384 * 4));
    }
    try {
      await (await _file('vectors.bin')).writeAsBytes(out.takeBytes());
    } catch (_) {}
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}
