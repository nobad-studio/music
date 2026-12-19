import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'agent.dart';
import 'brain.dart';
import 'store.dart';
import 'studio.dart';
import 'vault.dart';
import 'library_sync.dart';

const tools = [
  'search_music',
  'get_taste_profile',
  'find_similar',
  'check_heard',
  'plan_set',
  'fetch_lyrics',
  'add_to_playlist',
  'explain_pick',
];
Future<Data> send(Uri url, Data body, [String? token]) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final req = await client.postUrl(url);
    req.followRedirects = false;
    req.headers.contentType = ContentType.json;
    if (token != null) req.headers.set('Authorization', 'Bearer $token');
    req.add(utf8.encode(jsonEncode(body)));
    final r = await req.close().timeout(const Duration(seconds: 55));
    if (r.statusCode != 200) throw HttpException('Provider ${r.statusCode}');
    return jsonDecode(
      await r
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15)),
    );
  } finally {
    client.close(force: true);
  }
}

Data validateTool(Data value) {
  if (value.length != 2 ||
      !tools.contains(value['tool']) ||
      value['query'] is! String ||
      value['query'].length > 240) {
    throw const FormatException('Invalid action');
  }
  return value;
}

Future<Data> routeCommand(String text, String model) async {
  final normalized = clean(text);
  if (model == 'Rules') {
    final mode = modes.where((m) => normalized.contains(clean(m))).firstOrNull;
    final tool = mode != null || normalized.startsWith('dj')
        ? 'plan_set'
        : normalized.startsWith('why')
        ? 'explain_pick'
        : normalized.contains('taste')
        ? 'get_taste_profile'
        : normalized.contains('lyrics')
        ? 'fetch_lyrics'
        : normalized.startsWith('heard')
        ? 'check_heard'
        : normalized.startsWith('save')
        ? 'add_to_playlist'
        : normalized.startsWith('similar')
        ? 'find_similar'
        : 'search_music';
    return validateTool({
      'tool': tool,
      'query':
          mode ??
          text.replaceFirst(
            RegExp(
              r'^(heard|save|similar to|similar|search|play|find)\s+',
              caseSensitive: false,
            ),
            '',
          ),
    });
  }
  if (model == 'On device') {
    final brain = Brain.instance;
    final (tool, _) = await brain.intent(text);
    final mode = modes.where((m) => normalized.contains(clean(m))).firstOrNull;
    return validateTool({
      'tool': tool,
      'query': tool == 'plan_set'
          ? mode ?? await brain.closest(text, modes)
          : text
                .replaceFirst(
                  RegExp(
                    r'^(please\s+)?(can you\s+)?(heard|save|add|similar to|songs like|more like|similar|search for|search|play me|play|find me|find|put on|show me|show)\s+',
                    caseSensitive: false,
                  ),
                  '',
                )
                .trim(),
    });
  }
  final cloud = model == 'Cloud';
  final token = cloud ? await Vault.read('llm') : null;
  if (cloud && token == null) throw StateError('Configure cloud key');
  final result = await send(
    cloud
        ? Uri.https('api.openai.com', '/v1/chat/completions')
        : Uri.parse('http://127.0.0.1:11434/v1/chat/completions'),
    {
      'model': cloud ? 'gpt-4.1-mini' : 'qwen2.5:7b',
      'response_format': {'type': 'json_object'},
      'messages': [
        {
          'role': 'system',
          'content':
              'Return exactly one JSON object with tool and query strings. Allowed tools: ${tools.join(', ')}. Extract only song, artist or mode as query. Modes: ${modes.join(', ')}.',
        },
        {'role': 'user', 'content': text},
      ],
    },
    token,
  );
  return validateTool(jsonDecode(result['choices'][0]['message']['content']));
}

class GatewayPanel extends StatefulWidget {
  final Store store;
  final StudioState? Function() studio;
  final VoidCallback? onRatingsChanged;
  const GatewayPanel(
    this.store,
    this.studio, {
    this.onRatingsChanged,
    super.key,
  });
  @override
  State<GatewayPanel> createState() => _GatewayState();
}

class _GatewayState extends State<GatewayPanel> {
  String status =
      'Sync shares history, ratings and playlists. Sync library also transfers local audio and cached lyrics.';
  bool busy = false;
  late String address =
      widget.store.get('gatewayUrl') ?? 'http://127.0.0.1:8781';
  Future<void> run(String op) async {
    setState(() => busy = true);
    try {
      final uri = Uri.parse(address.trim());
      if ((uri.scheme != 'https' &&
              !(uri.scheme == 'http' && uri.host == '127.0.0.1')) ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.hasFragment ||
          !['', '/'].contains(uri.path)) {
        throw FormatException();
      }
      final token = await Vault.read('gateway');
      if (token == null) {
        status = 'Save the gateway token in API setup first.';
        return;
      }
      final db = widget.store, st = widget.studio();
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(op),
          content: Text(
            op == 'Sync library'
                ? 'Sync your local audio, cached lyrics, listening history and playlists through ${uri.origin}? Audio is stored by the gateway and downloaded to paired devices when they sync.'
                : 'Connect to ${uri.origin} with your saved gateway token?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Connect'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      db.put('gatewayUrl', uri.origin);
      if ([
        'Analyze',
        'Transcribe',
        'Align',
        'Romanize',
        'Translate',
        'CLAP',
        'Stems',
        'Render mix',
      ].contains(op)) {
        final song = st?.now;
        if (song == null || song['source'] == 'synth') {
          status = 'Start a local track in Studio first.';
          return;
        }
        final filename = File(song['path']).uri.pathSegments.last;
        final next = op == 'Render mix' ? st?.queue.firstOrNull : null;
        String? style;
        if (op == 'Render mix') {
          if (next == null) {
            status = 'Add a second local track to the queue.';
            return;
          }
          if (!mounted) return;
          style = await showDialog<String>(
            context: context,
            builder: (c) => SimpleDialog(
              title: Text('Mix into ${next['title']}'),
              children: [
                for (final effect in [
                  'auto',
                  'crossfade',
                  'bass-swap',
                  'filter-sweep',
                  'echo-out',
                  'loop-drop',
                  'stem-blend',
                ])
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(c, effect),
                    child: Text(effect),
                  ),
              ],
            ),
          );
          if (style == null) return;
        }
        final job = await send(uri.resolve('/jobs'), {
          'file': filename,
          'kind': op == 'Render mix' ? 'mix' : op.toLowerCase(),
          if (next != null) 'second': File(next['path']).uri.pathSegments.last,
          'style': ?style,
        }, token);
        for (int i = 0; i < 1800 && mounted; i++) {
          await Future<void>.delayed(const Duration(seconds: 2));
          if (!mounted) return;
          final r = await send(uri.resolve('/jobs'), {'id': job['id']}, token);
          if (!mounted) return;
          setState(() => status = '$op · ${r['state']}');
          if (r['state'] == 'failed') {
            setState(
              () => status = '${r['result']['error'] ?? 'Gateway job failed'}',
            );
            break;
          }
          if (r['state'] == 'done') {
            if (op == 'Render mix') {
              setState(
                () => status =
                    "Saved on gateway · ${r['result']['file']} · ${r['result']['style']}",
              );
            }
            if (op == 'Analyze' || op == 'CLAP') {
              st!.updateAnalysis(song, r['result']);
            }
            if (r['result']['text'] is String && st?.now == song) {
              final correction = ['Align', 'Transcribe'].contains(op)
                  ? st?.estimateLyricsOffset(r['result']['text'])
                  : null;
              final revision = st!.revision;

              final replace = await showDialog<String>(
                context: context,
                builder: (c) => AlertDialog(
                  title: Text('Use $op lyrics?'),
                  content: Text(
                    correction != null
                        ? 'Matching lines suggest a timing offset of $correction ms. You can keep your existing text and timing format.'
                        : (r['result']['text'] as String)
                              .split('\n')
                              .take(3)
                              .join('\n'),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Cancel'),
                    ),
                    if (correction != null)
                      FilledButton(
                        onPressed: () => Navigator.pop(c, 'offset'),
                        child: const Text('Apply timing correction'),
                      ),
                    FilledButton(
                      onPressed: () => Navigator.pop(c, 'replace'),
                      child: const Text('Replace cached lyrics'),
                    ),
                  ],
                ),
              );
              if (st.now == song && st.revision == revision) {
                if (replace == 'offset' && correction != null) {
                  await st.setLyricsOffset(correction);
                } else if (replace == 'replace') {
                  st.offset = 0;
                  await st.setLyrics(r['result']['text'], op, revision);
                }
              }
            }
            break;
          }
        }
      } else if (op == 'Sync' || op == 'Sync library') {
        final history = await syncHistory(db, uri, token);
        if (mounted) widget.onRatingsChanged?.call();
        if (op == 'Sync library') {
          final library = await syncPersonalLibrary(
            db,
            uri,
            token,
            await getApplicationSupportDirectory(),
            send,
          );
          if (st?.mounted == true) st!.refreshSyncedLibrary();
          status =
              '${library.uploaded} audio uploads · ${library.downloaded} downloads · ${library.lyrics} lyric records · ${library.skipped} skipped.';
        } else {
          status = 'Sent ${history.$1} events and received ${history.$2}.';
        }
      } else if (op == 'Send queue') {
        if (st?.now == null) {
          status = 'Start local playback first.';
          return;
        }
        await send(uri.resolve('/handoff'), {
          'tracks': [id(st!.now!), ...st.queue.map(id)],
          'position': st.position,
        }, token);
        status = 'Queue and position sent.';
      } else {
        final r = await send(uri.resolve('/resume'), {}, token);
        final tracks = List<String>.from(r['tracks']);
        final pool = st?.songs ?? [];
        final t = pool.where((t) => id(t) == tracks.firstOrNull).firstOrNull;
        if (t == null) {
          status = 'Add the same local track on this device first.';
          return;
        }
        st!.handoff
          ..clear()
          ..addAll(tracks.skip(1));
        await st.play(t, at: r['position']);
        status = 'Resumed ${t['title']} in Studio.';
      }
    } on HttpException catch (error) {
      status = 'Gateway sync or job failed. ${error.message}';
    } catch (_) {
      status = 'Unable to connect. Verify the address, token and gateway.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Personal gateway', style: Theme.of(context).textTheme.titleLarge),
        TextFormField(
          initialValue: address,
          onChanged: (s) => address = s,
          decoration: const InputDecoration(
            labelText: 'Loopback or HTTPS server',
          ),
        ),
        Text(status),
        Wrap(
          children: [
            for (final op in [
              'Sync',
              'Sync library',
              'Send queue',
              'Resume',
              'Analyze',
              'Transcribe',
              'Align',
              'Romanize',
              'Translate',
              'CLAP',
              'Stems',
              'Render mix',
            ])
              TextButton(
                onPressed: busy ? null : () => run(op),
                child: Text(op),
              ),
          ],
        ),
      ],
    ),
  );
}

Future<(int, int)> syncHistory(Store store, Uri uri, String token) async {
  final outgoingKey = 'sent:${uri.origin}';
  final incomingKey = 'cursor:${uri.origin}';
  final maxRow = store.db
      .select('SELECT coalesce(max(rowid),0) AS n FROM events')
      .first['n'];
  var sent = 0, received = 0, more = true;
  while (more) {
    final pending = store.db.select(
      "SELECT e.rowid AS local_row,e.event_id,e.source,e.timestamp,e.action,e.seconds_listened,e.context,t.artist,t.title FROM events e JOIN tracks t USING(track_id) WHERE e.rowid>? AND e.rowid<=? AND e.source<>'synth' ORDER BY e.rowid LIMIT 500",
      [int.tryParse(store.get(outgoingKey) ?? '') ?? 0, maxRow],
    );
    final result = await send(uri.resolve('/sync'), {
      'events': [for (final row in pending) Map.of(row)..remove('local_row')],
      'after': int.parse(store.get(incomingKey) ?? '0'),
    }, token);
    final events = (result['events'] as List).cast<Data>();
    store.tx(() {
      if (pending.isNotEmpty) {
        store.put(outgoingKey, pending.last['local_row'].toString());
      }
      store.mergeRemoteEvents(events);
      store.put(incomingKey, result['cursor'].toString());
    });
    sent += pending.length;
    received += events.length;
    more = pending.length == 500 || events.length == 500;
  }
  return (sent, received);
}
