import 'dart:convert';
import 'dart:ui' as ui;

import 'package:media_kit/media_kit.dart' show MediaKit;
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'store.dart';
import 'local_playlist_panel.dart';
import 'studio.dart';
import 'vault.dart';
import 'tools.dart';
import 'evolution.dart';

import 'dart:async';

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'agent.dart';
import 'services.dart';

import 'package:flutter/services.dart';

import 'glass.dart';
import 'design/theme.dart';
import 'design/tokens.dart';
import 'design/gallery.dart';
import 'footprint.dart';
import 'listenbrainz.dart';
import 'listening_context.dart';
import 'android_audio.dart';
import 'spotify_auth.dart';
import 'playback_links.dart';
import 'brand.dart';
import 'music_phone_nav.dart';

part 'shell.dart';
part 'settings.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    FutureBuilder<(Store, Agent)>(
      future: initializeMusic(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return const MusicStartup(failed: true);
        final app = snapshot.data;
        return app == null
            ? const MusicStartup()
            : Crate(app.$2, store: app.$1);
      },
    ),
  );
}

Future<(Store, Agent)> initializeMusic() async {
  final dir = await getApplicationSupportDirectory();
  await dir.create(recursive: true);
  MediaKit.ensureInitialized();
  if (Platform.isAndroid) {
    try {
      await AndroidAudio.configure();
    } catch (_) {
      // Local playback remains available.
    }
  }
  final store = Store(sqlite3.open('${dir.path}/aura.db'));
  final old = File('${dir.path}/crate.json');
  if (store.get('migrated') == null) {
    if (await old.exists()) {
      store.save(Agent(jsonDecode(await old.readAsString())), imported: true);
    }
    store.put('migrated', 'yes');
  }
  return (store, store.load());
}

const ink = AppPalette.darkSurface0,
    paper = Color(0xfffaf8f5),
    accent = AppPalette.darkAccent;

class Crate extends StatefulWidget {
  final Agent agent;
  final Store? store;
  const Crate(this.agent, {super.key, this.store});

  @override
  State<Crate> createState() => _CrateState();
}

class _CrateState extends State<Crate> {
  late MusicMaterial material = MusicMaterial.parse(
    widget.store?.get('appearance.material'),
  );

  void setMaterial(MusicMaterial next) {
    widget.store?.put('appearance.material', next.name);
    setState(() => material = next);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: musicName,
    theme: AppTheme.dark,
    darkTheme: AppTheme.dark,
    themeMode: ThemeMode.dark,
    builder: (_, child) => GlassPerformance(material: material, child: child!),
    home: Home(widget.agent, widget.store, material, setMaterial),
  );
}

class Home extends StatefulWidget {
  final Agent agent;
  final Store? store;
  final MusicMaterial material;
  final ValueChanged<MusicMaterial> onMaterial;
  const Home(
    this.agent,
    this.store,
    this.material,
    this.onMaterial, {
    super.key,
  });
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  void redraw(VoidCallback fn) => setState(fn);
  late Agent a = widget.agent;
  int page = 0, filter = 0;
  String status = '', profile = '';
  bool busy = false;
  final studio = GlobalKey<StudioState>();
  final playback = ValueNotifier<int>(0);
  Future<void> exportList() async {
    final tracks = [
      for (final t in a.votes.values)
        if (t['like'] == true)
          {'title': t['title'], 'artist': t['artist'], 'genre': t['genre']},
    ];
    if (Platform.isAndroid) {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/Aura-favorites.json');
      await file.writeAsString(jsonEncode(tracks));
      message('Saved to ${file.path}');
      return;
    }
    final path = await getSaveLocation(suggestedName: 'Aura-favorites.json');
    if (path != null) await File(path.path).writeAsString(jsonEncode(tracks));
  }

  void savePlaylistTrack(Data track) => task(() async {
    final store = db;
    if (store == null) return;
    final name = await field('Playlist name');
    if (!mounted || name == null) return;
    if (!Store.validPlaylist(name)) {
      message('Use a playlist name between 1 and 64 characters.');
      return;
    }
    store.editPlaylist(name, track, add: true);
    setState(() {});
    message('Added to $name');
  });

  Future<void> exportPlaylist(String name) async {
    final tracks = db!.playlist(name);
    if (tracks.isEmpty) {
      message('This playlist is empty.');
      return;
    }
    final leaf = name.replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '_');
    final File file;
    if (Platform.isAndroid) {
      final dir = await getApplicationDocumentsDirectory();
      file = File('${dir.path}/NOBAD-Music-$leaf.json');
    } else {
      final selected = await getSaveLocation(
        suggestedName: 'NOBAD-Music-$leaf.json',
      );
      if (selected == null) return;
      file = File(selected.path);
    }
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(tracks),
    );
    if (mounted) message('Saved playlist to ${file.path}');
  }

  Future<void> importPlaylist() async {
    final store = db;
    if (store == null) return;
    final selected = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Playlist JSON', extensions: ['json']),
      ],
    );
    if (!mounted || selected == null) return;
    if (await selected.length() > 2000000) {
      throw const FormatException('Playlist exceeds two MB');
    }
    final rows = jsonDecode(await selected.readAsString());
    if (rows is! List || rows.length > 5000) {
      throw const FormatException('Invalid playlist');
    }
    final tracks = <Data>[];
    for (final row in rows) {
      if (row is! Map || row['artist'] is! String || row['title'] is! String) {
        continue;
      }
      if ((row['artist'] as String).trim().isEmpty ||
          (row['title'] as String).trim().isEmpty) {
        continue;
      }
      tracks.add(song(row['artist'], row['title']));
    }
    if (!mounted || tracks.isEmpty) return;
    final name = await field('Import ${tracks.length} tracks into playlist');
    if (!mounted || name == null || !Store.validPlaylist(name)) return;
    store.editPlaylistBatch(name, tracks);
    setState(() {});
  }

  bool globalShortcuts = false;
  Future<bool> desktopAction(String action) async {
    try {
      await const MethodChannel('aura/desktop').invokeMethod<void>(
        action,
        action == 'globalShortcuts' ? !globalShortcuts : null,
      );
      if (mounted && action == 'globalShortcuts') {
        setState(() => globalShortcuts = !globalShortcuts);
      }
      return true;
    } catch (_) {
      if (mounted) message('Windows could not complete that action.');
      return false;
    }
  }

  Widget radioPanel() {
    final local = studio.currentState;
    return panel(
      'Local radio',
      'Start a continuous mix from your audio library.',
      [
        for (final mode in [
          'Focus',
          'Workout',
          'Road Trip',
          'Sleep',
          'Throwback',
        ])
          OutlinedButton(
            onPressed: local == null
                ? null
                : () {
                    go(4);
                    local.startRadio(mode);
                  },
            child: Text(mode),
          ),
      ],
    );
  }

  Widget listeningTimeline() {
    final months = db!.db.select(
      "SELECT strftime('%Y-%m',timestamp/1000,'unixepoch','localtime') month,count(*) plays,ROUND(sum(seconds_listened)) measured FROM events WHERE source<>'synth' AND action='played30' GROUP BY month ORDER BY month DESC LIMIT 6",
    );
    final top = db!.db.select(
      "SELECT artist,COUNT(*) plays FROM events JOIN tracks USING(track_id) WHERE events.source<>'synth' AND action='played30' GROUP BY artist ORDER BY plays DESC,artist LIMIT 5",
    );
    if (months.isEmpty) {
      return panel(
        'Listening timeline',
        'Listen to your local files to see a monthly recap.',
        [],
      );
    }
    return panel(
      'Listening timeline',
      'Recorded plays that reached 30 seconds.',
      [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final month in months)
              Text('${month["month"]}  ·  ${month["plays"]} plays'),
            const SizedBox(height: 12),
            if (top.isNotEmpty)
              Text('Most played · ${top.map((r) => r["artist"]).join(", ")}'),
          ],
        ),
      ],
    );
  }

  Widget mini({bool desktop = false}) => ValueListenableBuilder<int>(
    valueListenable: playback,
    builder: (context, _, child) {
      final s = studio.currentState, t = s?.now;
      if (!desktop && (t == null || page == 4)) return const SizedBox.shrink();
      final colors = Theme.of(context).colorScheme;
      final progress = s != null && s.duration > 0
          ? (s.position / s.duration).clamp(0.0, 1.0)
          : 0.0;
      final roomy = desktop && MediaQuery.sizeOf(context).width >= 940;
      return Material(
        key: ValueKey(desktop ? 'desktop-transport' : 'phone-miniplayer'),
        color: colors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(desktop ? 12 : 15),
          side: BorderSide(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: desktop ? 16 : 8,
                vertical: 5,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: t == null ? () => go(4) : s!.openPlayer,
                      child: Row(
                        children: [
                          SizedBox.square(
                            dimension: 48,
                            child: t == null
                                ? Icon(
                                    Icons.library_music_outlined,
                                    color: colors.onSurfaceVariant,
                                  )
                                : TrackArtwork(t, radius: 7),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t == null ? 'Nothing playing' : t['title'],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  t == null
                                      ? 'Open Studio to add music'
                                      : t['artist'],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (desktop) ...[
                    IconButton(
                      tooltip: 'Lyrics',
                      onPressed: t == null
                          ? null
                          : () => s!.openPlayer(lyrics: true),
                      icon: const Icon(Icons.lyrics_outlined),
                    ),
                    IconButton(
                      tooltip: 'Previous local song',
                      onPressed: t == null ? null : () => s?.previous(),
                      icon: const Icon(Icons.skip_previous_rounded),
                    ),
                  ],
                  IconButton.filledTonal(
                    tooltip: t == null
                        ? null
                        : (s?.deck?.state.playing == true ? 'Pause' : 'Play'),
                    onPressed: t == null ? null : () => s?.toggle(),
                    icon: Icon(
                      s?.deck?.state.playing == true
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
                  if (desktop || MediaQuery.sizeOf(context).width >= 355)
                    IconButton(
                      tooltip: 'Play queue',
                      onPressed: t == null ? null : s!.openQueue,
                      icon: const Icon(Icons.queue_music_rounded),
                    ),
                  IconButton(
                    tooltip: 'Next local song',
                    onPressed: t == null ? null : () => s?.skip(),
                    icon: const Icon(Icons.skip_next_rounded),
                  ),
                  if (roomy && t != null) ...[
                    Expanded(
                      child: Semantics(
                        label: 'Playback position',
                        child: Slider(
                          value: progress,
                          onChanged: s!.seekFraction,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: s.gain > 0 ? 'Mute' : 'Restore volume',
                      onPressed: () => s.volume(s.gain > 0 ? 0 : 65),
                      icon: Icon(
                        s.gain > 0
                            ? Icons.volume_up_outlined
                            : Icons.volume_off_outlined,
                      ),
                    ),
                    SizedBox(
                      width: 96,
                      child: Semantics(
                        label: 'Volume',
                        child: Slider(
                          max: 100,
                          value: s.gain.clamp(0.0, 100.0),
                          onChanged: s.volume,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (t != null && !roomy)
              LinearProgressIndicator(value: progress, minHeight: 2),
          ],
        ),
      );
    },
  );

  Store? get db => widget.store;
  final saved = <String>{};
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
    if (db != null) {
      final active = db!.db
          .select("SELECT parameters FROM models WHERE status='active'")
          .firstOrNull;
      if (active != null) a.model = jsonDecode(active['parameters']);
      a.listeningContext = inferListeningContext(db!);
      db!.logMix(a.mix(), a.round);
      maintenance = Timer.periodic(const Duration(hours: 1), (_) {
        if (!mounted) return;
        setState(() => a.listeningContext = inferListeningContext(db!));
        evaluate();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => evaluate());
      refreshKeys();
    }
  }

  Timer? maintenance;
  bool training = false;
  Future<void> evaluate({bool force = false}) async {
    if (db == null || training || !mounted) return;
    if (reviewDeployment(db!, a)) {
      setState(() {});
      return;
    }
    final last = int.tryParse(db!.get('evaluated') ?? '') ?? 0;
    if (!force && DateTime.now().millisecondsSinceEpoch - last < 86400000) {
      return;
    }
    final rows = examples(db!);
    if (rows.length < 5) {
      if (force) message('Rate or play at least five songs first.');
      return;
    }
    final original = a;
    final current = Map<String, dynamic>.of(a.model);
    final hasCurrent = db!.db
        .select("SELECT 1 FROM models WHERE status='active'")
        .isNotEmpty;
    training = true;
    try {
      final scores = await compute(
        (data) => replay(data.$1, current: data.$2, hasCurrent: data.$3),
        (rows, current, hasCurrent),
      );
      if (mounted && identical(original, a)) {
        setState(() => install(db!, a, scores));
      }
    } finally {
      training = false;
    }
  }

  Future<void> refreshKeys() async {
    for (final key in Vault.labels.keys) {
      if (await (await Vault.file(key)).exists()) {
        saved.add(key);
      } else {
        saved.remove(key);
      }
    }
    if (mounted) setState(() {});
  }

  static const instructions = {
    'youtube': (
      'Enable YouTube Data API v3 in a Google Cloud project, then create a key under Credentials. Restrict the key to YouTube Data API v3.',
      'https://console.cloud.google.com/apis/library/youtube.googleapis.com',
    ),
    'spotify': (
      'Windows offers browser sign-in. A user access token is also accepted and expires. Use the Spotify console or your own OAuth app to obtain a token with user-read-private.',
      'https://developer.spotify.com/dashboard',
    ),
    'lastfm': (
      'Sign in to Last.fm, create an API account, and copy the API key. Similar artists uses the key.',
      'https://www.last.fm/api/account/create',
    ),
    'llm': (
      'Create a project API key and enable API billing. Select Cloud under Agent to use it.',
      'https://platform.openai.com/api-keys',
    ),
    'gateway': (
      'On the gateway host run python server.py pair windows. Save the token here, then set the gateway origin in Sources.',
      '',
    ),
  };
  Future<void> setup() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('Personal connections'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Optional. Saved on this device with Windows DPAPI or Android Keystore. Spotify tokens expire. Leave a field empty to remove it.',
                  ),
                  const SizedBox(height: 12),
                  if (Platform.isWindows)
                    ListTile(
                      title: const Text('Sign in with Spotify'),
                      subtitle: const Text(
                        'Register $callbackUri in Spotify Developer Dashboard. Enter your app Client ID.',
                      ),
                      leading: const Icon(Icons.login),
                      onTap: () async {
                        Navigator.pop(ctx);
                        await task(connectSpotify);
                      },
                    ),
                  if (Platform.isWindows)
                    TextButton(
                      onPressed: () async {
                        await Vault.write('spotifySession', '');
                        await Vault.write('spotify', '');
                        await refreshKeys();
                        if (mounted) setState(() => profile = '');
                        if (ctx.mounted) update(() {});
                      },
                      child: const Text('Disconnect Spotify on this device'),
                    ),
                  for (final entry in Vault.labels.entries)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        saved.contains(entry.key) ? Icons.lock : Icons.add,
                      ),
                      title: Text(entry.value),
                      subtitle: Text(
                        saved.contains(entry.key)
                            ? 'Saved · tap to replace or remove'
                            : 'Tap to configure',
                      ),
                      trailing: IconButton(
                        tooltip: 'Setup instructions',
                        icon: const Icon(Icons.help_outline_rounded),
                        onPressed: () {
                          final instruction = instructions[entry.key]!;
                          showDialog<void>(
                            context: ctx,
                            builder: (c) => AlertDialog(
                              title: Text(entry.value),
                              content: Text(instruction.$1),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(c),
                                  child: const Text('Done'),
                                ),
                                if (instruction.$2.isNotEmpty)
                                  FilledButton(
                                    onPressed: () =>
                                        open(Uri.parse(instruction.$2)),
                                    child: const Text('Open provider'),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                      onTap: () async {
                        final value = await field(entry.value, secret: true);
                        if (value == null) return;
                        try {
                          await Vault.write(entry.key, value);
                          await refreshKeys();
                          if (ctx.mounted) update(() {});
                        } catch (_) {
                          message('Could not save with device encryption.');
                        }
                      },
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> credential(String key) async {
    final stored = await Vault.read(key);
    if (stored != null) return stored;
    if (!mounted) return null;
    final v = await field(
      '${Vault.labels[key]} · save on this device',
      secret: true,
    );
    if (v != null && v.isNotEmpty) {
      if (v.isEmpty) return null;
      await Vault.write(key, v);
      await refreshKeys();
    }
    return v;
  }

  void undoRating(Data track) => change(() {
    a.votes.remove(id(track));
    db?.event(track, 'undo');
  });

  Future<void> footprint(String kind) async {
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          label: kind == 'login' ? 'CSV' : 'Email',
          extensions: [kind == 'login' ? 'csv' : 'eml'],
        ),
      ],
    );
    if (file == null || !mounted) return;
    final domains = await compute(readFootprint, (file.path, kind));
    if (!mounted) return;
    if (domains.isEmpty) {
      message('No supported music domains found.');
      return;
    }
    final source = kind == 'login' ? 'Saved login' : 'Selected mail sender';
    if (!await confirm(
      'Save account clues?',
      '$source\n${domains.join(' · ')}',
      'Save',
    )) {
      return;
    }
    final key = 'footprint:$kind';
    final previous = (jsonDecode(db?.get(key) ?? '[]') as List).cast<String>();
    setState(
      () =>
          db?.put(key, jsonEncode({...previous, ...domains}.toList()..sort())),
    );
  }

  String evidence() {
    final notes = <String>[];
    for (final input in [
      ('login', 'Saved logins'),
      ('mail', 'Selected email senders'),
    ]) {
      final values = (jsonDecode(
        db?.get('footprint:${input.$1}') ?? '[]',
      ) as List).cast<String>();
      if (values.isNotEmpty) notes.add('${input.$2} · ${values.join(', ')}');
    }
    return notes.isEmpty
        ? 'Import a selected export to add music account clues.'
        : notes.join('\n');
  }

  Future<void> libraryDoctor() async {
    final tracks = studio.currentState?.songs ?? [];
    final paths = await Future.wait(
      tracks.map((t) => File(t['path']).exists()),
    );
    final groups = <String, List<Data>>{};
    for (final track in tracks) {
      groups.putIfAbsent(id(track), () => []).add(track);
    }
    final duplicates = groups.values
        .where((group) => group.length > 1)
        .toList();
    final missing = [
      for (var i = 0; i < tracks.length; i++)
        if (!paths[i]) tracks[i],
    ];
    if (!mounted) return;
    await confirm(
      'Library check',
      [
        '${tracks.length} audio files · ${missing.length} missing · ${duplicates.length} matching artist and title groups',
        ...missing
            .take(12)
            .map((t) => "Missing · ${t['artist']} — ${t['title']}"),
        ...duplicates
            .take(12)
            .map(
              (g) =>
                  "Possible duplicate · ${g.first['title']} (${g.length} files)",
            ),
      ].join('\n'),
      'Done',
    );
  }

  void rate(Data t, bool like) => change(() {
    a.votes[id(t)] = {...t, 'like': like};
    db?.event(t, like ? 'like' : 'skip');
  });
  void importListenBrainz() => task(() async {
    final username = await field('Your public ListenBrainz username');
    if (username == null || username.trim().isEmpty || !mounted) return;
    final batch = await recentListenBrainz(username);
    if (!mounted) return;
    if (batch.history.isEmpty) {
      message('That profile has no recent listens.');
      return;
    }
    final preview = batch.history.values
        .take(5)
        .map((t) => "${t['artist']} · ${t['title']}")
        .join('\n');
    if (!await confirm(
      'Import public listens',
      '${batch.history.length} tracks from recent public listens.\n$preview',
      'Import',
    )) {
      return;
    }
    if (!mounted) return;
    change(() => a.merge(batch), imported: true);
    message('ListenBrainz history imported.');
  });

  void browser() => task(() async {
    final f = await openFile();
    if (f == null) return;
    final batch = await compute(browserSnapshot, f.path);
    if (!mounted) return;
    if (await confirm(
      'Music sites only',
      '${batch.sites.join(', ')} · ${batch.history.length} possible songs. Import these records?',
    )) {
      change(() => a.merge(batch), imported: true);
    }
  });
  void conductor() => task(() async {
    final text = await field('Ask $musicName · search, play, DJ, taste, why');
    if (text == null || text.isEmpty) return;
    final command = await routeCommand(text, db?.get('model') ?? 'Rules');
    if (!mounted) return;
    final arg = command['query'] as String;
    switch (command['tool']) {
      case 'search_music':
      case 'find_similar':
        setState(() => busy = false);
        final local = studio.currentState?.songs
            .where((s) => clean(s['title']) == clean(arg))
            .firstOrNull;
        if (local != null && text.toLowerCase().startsWith('play ')) {
          setState(() => page = 4);
          await studio.currentState?.play(local);
        } else {
          dig(arg);
        }
        break;
      case 'get_taste_profile':
        setState(() => page = 2);
        break;
      case 'check_heard':
        message(
          a.history.values.any(
                (t) =>
                    clean("${t['title']} ${t['artist']}").contains(clean(arg)),
              )
              ? 'Found in history'
              : 'No match in imported history',
        );
        break;
      case 'explain_pick':
        message(a.mix().firstOrNull?['why'] ?? 'No remaining picks');
        break;
      case 'plan_set':
      case 'fetch_lyrics':
      case 'add_to_playlist':
        setState(() => page = 4);
        final st = studio.currentState;
        if (command['tool'] == 'plan_set' && modes.contains(arg)) {
          st?.setMode(arg);
        }
        if (command['tool'] == 'fetch_lyrics' &&
            st?.now != null &&
            await confirm(
              'Search LRCLIB?',
              'Send current title, artist and duration?',
            )) {
          await st?.getLyrics(true);
        }
        if (command['tool'] == 'add_to_playlist') {
          final t = st?.songs
              .where((s) => clean(s['title']) == clean(arg))
              .firstOrNull;
          if (t != null) {
            db?.bookmark(t);
            message('Added to Favorites');
          } else {
            message('No exact local title match.');
          }
        }
        break;
    }
  });

  final search = TextEditingController();
  final searchFocus = FocusNode();
  bool showInspector = true;
  String? sidebarPlaylist;
  @override
  void dispose() {
    playback.dispose();
    maintenance?.cancel();
    search.dispose();
    searchFocus.dispose();
    super.dispose();
  }

  void change(VoidCallback fn, {bool imported = false}) {
    setState(fn);
    db?.save(a, imported: imported);
    db?.logMix(a.mix(), a.round);
  }

  void message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> open(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (mounted) message('No app available to open this link.');
  }

  Future<bool> confirm(
    String title,
    String body, [
    String label = 'Continue',
  ]) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(body)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(label),
            ),
          ],
        ),
      ) ??
      false;
  Future<String?> field(String label, {bool secret = false}) async {
    String input = '';
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(label),
        content: TextField(
          autofocus: true,
          obscureText: secret,
          enableSuggestions: !secret,
          autocorrect: false,
          onChanged: (v) => input = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, input.trim()),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  Future<void> task(Future<void> Function() fn) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await fn();
    } catch (_) {
      if (mounted) {
        message(
          'Could not finish. Check the file, connection or API credentials.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void importFiles() => task(() async {
    final files = await openFiles(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'JSON',
          extensions: ['json'],
          uniformTypeIdentifiers: ['public.json'],
          mimeTypes: ['application/json'],
        ),
      ],
    );
    if (files.isEmpty) return;
    final batch = await compute(importBatch, files.map((f) => f.path).toList());
    if (!mounted) return;
    if (batch.history.isEmpty && batch.sites.isEmpty) {
      message('No supported music history found.');
      return;
    }
    final sample = batch.history.values
        .take(50)
        .map((t) => "${t['artist']} — ${t['title']}")
        .join('\n');
    if (await confirm(
      'Review history',
      '${batch.history.length} songs · ${batch.sites.join(', ')}\n\nFirst 50 matches\n$sample',
      'Import',
    )) {
      change(() {
        a.merge(batch);
        page = 0;
        search.clear();
        status = 'History learned locally. Try Smart dig for more tracks.';
      }, imported: true);
    }
  });
  final catalogResults = <String, Data>{};
  String catalogQuery = "", catalogStatus = "";
  bool directSearch = false;
  Future<void> catalogDialog() async {
    final term = await field('Search songs, artists or albums');
    if (mounted && term != null && term.trim().isNotEmpty) dig(term);
  }

  void dig([String? term]) => task(() async {
    final plan = term == null ? a.plan() : [term.trim()];
    if (plan.isEmpty || plan.first.isEmpty) {
      message('Like a song, import history or enter a search first.');
      return;
    }
    if (term == null &&
        !await confirm(
          'Search Apple Music?',
          '$musicName will send these search terms to Apple and rank results locally.\n\n${plan.join(' · ')}',
          'Search',
        )) {
      return;
    }
    final found = <String, Data>{};
    int failed = 0;
    for (final q in plan) {
      try {
        for (final t in await discover(q)) {
          found[id(t)] = t;
        }
      } catch (_) {
        failed++;
      }
    }
    if (!mounted) return;
    if (term != null) {
      setState(() {
        page = 5;
        search.text = term.trim();
        catalogQuery = clean(term);
        catalogResults
          ..clear()
          ..addAll(found);
        catalogStatus = found.isNotEmpty
            ? 'Apple Music matches found'
            : failed > 0
            ? 'Apple Music is unavailable. Try again.'
            : 'No Apple Music matches.';
      });
      return;
    }
    if (found.isEmpty) {
      setState(() {
        a.web.clear();
        directSearch = term != null;
        status = failed > 0
            ? 'Apple Music search is unavailable. Try again.'
            : 'No catalog matches for ${plan.join(' / ')}.';
      });
      message(
        failed > 0 ? 'Catalog unavailable. Try again later.' : 'No results.',
      );
      return;
    }
    change(() {
      a.web
        ..clear()
        ..addAll(found);
      directSearch = term != null;
      a.round++;
      search.clear();
      page = 0;
      status =
          '${found.length} catalog matches · ${plan.join(' / ')}${failed > 0 ? ' · $failed failed' : ''}';
    });
  });
  void rabbit(Data t) => task(() async {
    final key = await credential('lastfm');
    if (key == null || key.isEmpty) return;
    if (!await confirm(
      'Find similar artists?',
      'Send ${t['artist']} to Last.fm and up to two related names to Apple Music?',
    )) {
      return;
    }
    final response = await getData(
      Uri.https('ws.audioscrobbler.com', '/2.0/', {
        'method': 'artist.getsimilar',
        'artist': t['artist'],
        'api_key': key,
        'limit': '2',
        'format': 'json',
      }),
    );
    final names = [
      for (final artist in response['similarartists']['artist'])
        artist['name'].toString(),
    ];
    final found = <String, Data>{};
    for (final name in names.take(2)) {
      for (final item in await discover(name)) {
        found[id(item)] = item;
      }
    }
    if (found.isEmpty) {
      message('No matches found.');
      return;
    }
    if (mounted) {
      change(() {
        a.web
          ..clear()
          ..addAll(found);
        page = 0;
        directSearch = false;
        search.clear();
        status = 'Last.fm • ${names.join(' / ')}';
      });
    }
  });
  void youtube() => task(() async {
    final q = await field('YouTube music search');
    if (q == null || q.isEmpty) return;
    await chooseYouTube(q);
  });

  Future<void> chooseYouTube(String q) async {
    final key = await credential('youtube');
    if (key == null || key.isEmpty) {
      await open(Uri.https('www.youtube.com', '/results', {'search_query': q}));
      return;
    }
    final List<Data> items;
    try {
      items = await videos(key, q);
    } on HttpException {
      await open(Uri.https('www.youtube.com', '/results', {'search_query': q}));
      return;
    }
    if (!mounted) return;
    final selected = await showDialog<Uri>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(items.isEmpty ? 'No matches' : 'Play on YouTube'),
        children: [
          for (final t in items)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, youtubeWatchUrl(t['video'])),
              child: Text(t['title']),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(
              c,
              Uri.https('www.youtube.com', '/results', {'search_query': q}),
            ),
            child: const Text('Search in YouTube'),
          ),
        ],
      ),
    );
    if (selected != null) await open(selected);
  }

  Future<void> openStreamingLink() async {
    final value = await field('Spotify track or YouTube video link');
    if (value == null || !mounted) return;
    final url = spotifyTrackUrl(value) ?? youtubeWatchUrl(value);
    if (url == null) {
      message('Enter a Spotify track or YouTube video link.');
      return;
    }
    await open(url);
  }

  Future<void> connectSpotify() async {
    final client = await field('Spotify app Client ID');
    if (!mounted || client == null || client.isEmpty) return;
    try {
      final tokens = await authorizeSpotify(client);
      final name = await spotify(tokens['access_token']);
      await Vault.write(
        'spotifySession',
        jsonEncode({
          ...tokens,
          'client': client,
          'expiresAt':
              DateTime.now().millisecondsSinceEpoch +
              (tokens['expires_in'] as int) * 1000,
        }),
      );
      if (mounted) setState(() => profile = name);
    } on TimeoutException {
      if (mounted) {
        message(
          'Spotify sign-in timed out. Check the redirect URI and try again.',
        );
      }
    } catch (_) {
      if (mounted) {
        message(
          'Spotify connection failed. Check the Client ID, redirect URI and dashboard access.',
        );
      }
    }
  }

  Future<String?> spotifyAccess() async {
    final stored = await Vault.read('spotifySession');
    if (stored == null) return credential('spotify');
    final session = jsonDecode(stored) as Data;
    if ((session['expiresAt'] as int) >
        DateTime.now().millisecondsSinceEpoch + 60000) {
      return session['access_token'];
    }
    final next = await refreshSpotify(
      session['client'],
      session['refresh_token'],
    );
    await Vault.write(
      'spotifySession',
      jsonEncode({
        ...session,
        ...next,
        'expiresAt':
            DateTime.now().millisecondsSinceEpoch +
            (next['expires_in'] as int) * 1000,
      }),
    );
    return next['access_token'];
  }

  void verify() => task(() async {
    final token = await spotifyAccess();
    if (token == null || token.isEmpty) return;
    final name = await spotify(token);
    if (mounted) setState(() => profile = name);
  });
  Widget track(Data t, bool wide) {
    final k = id(t), q = "${t['artist']} ${t['title']}";
    final rating = a.votes[k];
    final localTrack = studio.currentState?.songs
        .where((entry) => id(entry) == k)
        .firstOrNull;
    final apple = Uri.tryParse(t['apple']?.toString() ?? '');
    final catalogLink =
        apple != null &&
            apple.scheme == 'https' &&
            apple.host == 'music.apple.com'
        ? apple
        : null;

    void vote(bool like) => rate(t, like);
    final detail = [
      t['artist'],
      if (t['album'] != null && wide) t['album'],
      if (t['arm'] != null) t['arm'],
      if (t['count'] != null) "${t['count']} plays",
    ].join('  ·  ');
    return IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: Size.square(wide ? 42 : 48),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: EdgeInsets.zero,
          iconSize: 19,
        ),
      ),
      child: Material(
        key: ValueKey(k),
        color:
            studio.currentState?.now != null &&
                id(studio.currentState!.now!) == k
            ? const Color(0xff2e2e2e)
            : Colors.transparent,
        child: InkWell(
          onTap: localTrack == null
              ? null
              : () => studio.currentState?.play(localTrack),
          hoverColor: const Color(0xff242424),
          focusColor: const Color(0xff2e2e2e),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: EdgeInsets.symmetric(vertical: wide ? 0 : 1),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant
                      .withValues(alpha: .40),
                ),
              ),
            ),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: wide ? 34 : 39,
                  child: TrackArtwork(t),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t['title'],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.1,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
                if (localTrack != null)
                  IconButton(
                    tooltip: 'Play local track',
                    onPressed: () => studio.currentState?.play(localTrack),
                    icon: const Icon(Icons.play_arrow_rounded),
                  )
                else if (catalogLink != null && wide)
                  IconButton(
                    tooltip: 'Open in Apple Music',
                    onPressed: () => open(catalogLink),
                    icon: const Icon(Icons.play_circle_outline_rounded),
                  ),
                if (rating == null) ...[
                  IconButton(
                    tooltip: 'Like',
                    onPressed: () => vote(true),
                    icon: const Icon(Icons.favorite_border),
                  ),
                  IconButton(
                    tooltip: 'Skip',
                    onPressed: () => vote(false),
                    icon: const Icon(Icons.close),
                  ),
                ] else
                  IconButton(
                    tooltip: 'Undo rating',
                    onPressed: () => undoRating(t),
                    icon: const Icon(Icons.undo),
                  ),
                PopupMenuButton<String>(
                  tooltip: 'Listen or discover',
                  icon: const Icon(Icons.more_horiz),
                  onSelected: (s) {
                    if (s == 'View artist' || s == 'View album') {
                      openTrackCollection(t, album: s == 'View album');
                      return;
                    }
                    if (s == 'Play in Apple Music' && catalogLink != null) {
                      open(catalogLink);
                      return;
                    }
                    if (s == 'Add to playlist') {
                      savePlaylistTrack(t);
                      return;
                    }
                    if (s == 'Save to Favorites') {
                      db?.bookmark(t);
                      message('Saved to Favorites');
                      return;
                    }
                    if (s == 'Similar artists') {
                      rabbit(t);
                      return;
                    }
                    if (s == 'Why this track?') {
                      message(
                        t['why'] ??
                            'No recommendation reason is saved for this track.',
                      );
                      return;
                    }
                    if (s == 'Find more') {
                      dig(t['artist']);
                      return;
                    }
                    if (s == 'Play on Spotify') {
                      open(
                        spotifyTrackUrl(t['sourceId']?.toString() ?? '') ??
                            Uri.https('open.spotify.com', '/search/$q'),
                      );
                    } else if (s == 'Play on YouTube') {
                      final url = youtubeWatchUrl(
                        t['sourceId']?.toString() ?? '',
                      );
                      if (url == null) {
                        task(() => chooseYouTube(q));
                      } else {
                        open(url);
                      }
                    }
                  },
                  itemBuilder: (_) => [
                    if ((t['artist']?.toString().trim() ?? '').isNotEmpty)
                      const PopupMenuItem(
                        value: 'View artist',
                        child: Text('View artist'),
                      ),
                    if ((t['album']?.toString().trim() ?? '').isNotEmpty)
                      const PopupMenuItem(
                        value: 'View album',
                        child: Text('View album'),
                      ),

                    for (final s in [
                      'Play on Spotify',
                      'Play on YouTube',
                      if (catalogLink != null) 'Play in Apple Music',
                      'Find more',
                      'Why this track?',
                      'Similar artists',
                      'Save to Favorites',
                      'Add to playlist',
                    ])
                      PopupMenuItem(value: s, child: Text(s)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget panel(String title, String description, List<Widget> actions) =>
      ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: .055),
              border: Border.all(color: Colors.white24),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading(title),
                const SizedBox(height: 10),
                Text(description),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: actions),
              ],
            ),
          ),
        ),
      );
  Widget hours(Store s) {
    final bins = List.filled(24, 0);
    for (final r in s.db.select(
      "SELECT json_extract(context,'\$.hour') h,count(*) n FROM events WHERE source<>'synth' AND action='played30' AND json_valid(context) GROUP BY h",
    )) {
      final h = r['h'];
      if (h is int && h >= 0 && h < 24) bins[h] = r['n'];
    }
    final peak = bins.fold<int>(1, (a, b) => a > b ? a : b);
    return SizedBox(
      height: 78,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (int i = 0; i < 24; i++)
            Expanded(
              child: Tooltip(
                message: '$i h · ${bins[i]} plays',
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  height: 5 + 70 * bins[i] / peak,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    color: Theme.of(context).colorScheme.primary
                        .withValues(alpha: bins[i] > 0 ? 1 : 0.2),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget heading(String text) => Text(
    text,
    style: const TextStyle(
      fontWeight: FontWeight.w800,
      fontSize: 23,
      letterSpacing: -.6,
    ),
  );
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final mix = directSearch ? a.web.values.toList() : a.mix();
    final query = clean(search.text);
    final localTracks = studio.currentState?.songs ?? db?.local() ?? <Data>[];
    final searchTracks = <String, Data>{
      ...a.web,
      for (final t in a.history.values) id(t): t,
      for (final t in a.votes.values) id(t): t,
      for (final t in localTracks) id(t): t,
      if (query == catalogQuery) ...catalogResults,
    };
    final list = page == 5
        ? (query.isEmpty ? <Data>[] : searchTracks.values.toList())
        : page == 0
        ? mix
        : filter == 2
        ? a.history.values.toList()
        : a.votes.values
              .where((t) => t['like'] == (filter == 0))
              .toList()
              .reversed
              .toList();
    final visible = list
        .where(
          (t) =>
              (page == 5 &&
                  query == catalogQuery &&
                  catalogResults.containsKey(id(t))) ||
              clean("${t['artist']} ${t['title']} ${t['genre']}")
                  .contains(query),
        )
        .toList();
    final recentIds = page == 0
        ? (db?.db
                  .select(
                    "SELECT track_id, max(timestamp) AS last_play FROM events WHERE source <> 'synth' AND action = 'played30' GROUP BY track_id ORDER BY last_play DESC LIMIT 8",
                  )
                  .map((r) => r["track_id"])
                  .toList() ??
              [])
        : [];
    final localById = {for (final t in localTracks) id(t): t};
    final top = <Widget>[
      if (page == 5) ...[
        if (query.isEmpty)
          const ListTile(
            title: Text("Search songs, artists or albums"),
            subtitle: Text(
              "Type to find your music or search the Apple Music catalog.",
            ),
          ),
        if (query.isEmpty) ...[
          section('Browse by mood', const SizedBox.shrink()),
          Wrap(
            spacing: 8,
            children: [
              for (final mood in const [
                ('Focus', 'ambient focus instrumental'),
                ('Workout', 'workout dance'),
                ('Road Trip', 'road trip indie rock'),
                ('Sleep', 'sleep ambient'),
                ('Throwback', 'throwback classics'),
                ('Party', 'party dance hits'),
              ])
                ActionChip(
                  label: Text(mood.$1),
                  onPressed: () => setState(() => search.text = mood.$2),
                ),
            ],
          ),
        ],
        if (query.isNotEmpty) ...[
          section(
            "Search results",
            TextButton.icon(
              onPressed: busy ? null : () => dig(search.text),
              icon: const Icon(Icons.travel_explore_rounded, size: 17),
              label: const Text("Search Apple Music"),
            ),
          ),
          if (query == catalogQuery && catalogStatus.isNotEmpty)
            Text(catalogStatus),
          if (visible.isEmpty)
            const ListTile(
              title: Text("No matching tracks"),
              subtitle: Text("Try another term or search Apple Music."),
            ),
        ],
      ],
      if (page == 0 && query.isEmpty) ...[
        if (a.web.isEmpty && mix.isEmpty) browseStart(),
        if (recentIds.any(localById.containsKey)) ...[
          section('Quick play', const SizedBox.shrink()),
          quickPlay([
            for (final key in recentIds.where(localById.containsKey).take(6))
              localById[key]!,
          ]),
        ],
        if (visible.isNotEmpty) browseShelf(visible, wide),
        if (studio.currentState?.songs.isNotEmpty == true && a.web.isEmpty) ...[
          section(
            'On this device',
            TextButton(
              onPressed: () => go(4),
              child: const Text('Open Studio'),
            ),
          ),
          for (final t in studio.currentState!.songs.take(5))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: SizedBox.square(dimension: 48, child: TrackArtwork(t)),
              title: Text(t['title']),
              subtitle: Text(t['artist']),
              trailing: const Icon(Icons.play_arrow_rounded),
              onTap: () => studio.currentState?.play(t),
            ),
        ],
        section(
          directSearch ? 'Search results' : 'Made for you',
          TextButton.icon(
            onPressed: busy ? null : () => dig(),
            icon: const Icon(Icons.travel_explore_rounded, size: 17),
            label: const Text('Smart dig'),
          ),
        ),
        if (status.isNotEmpty) Text(status),
      ],
      if (page <= 1 && query.isNotEmpty)
        TextButton.icon(
          onPressed: () => dig(search.text),
          icon: const Icon(Icons.travel_explore_rounded),
          label: Text('Search online for "${search.text}"'),
        ),

      if (page == 1)
        Wrap(
          children: [
            TextButton.icon(
              onPressed: () => task(exportList),
              icon: const Icon(Icons.download),
              label: const Text('Export likes'),
            ),
            TextButton.icon(
              onPressed: () => task(() async {
                final q = await field('Find a cached lyric');
                if (q == null || q.isEmpty || db == null || !mounted) return;
                final hits = db!.db.select(
                  "SELECT track_id FROM lyrics WHERE instr(lower(body),lower(?))>0 LIMIT 40",
                  [q],
                );
                await confirm(
                  'Matching songs',
                  hits.isEmpty
                      ? 'No matches'
                      : hits.map((r) => r['track_id']).join('\n'),
                  'Done',
                );
              }),
              icon: const Icon(Icons.lyrics),
              label: const Text('Find by lyric'),
            ),
          ],
        ),
      if (page == 1)
        OutlinedButton.icon(
          onPressed: busy ? null : () => task(libraryDoctor),
          icon: const Icon(Icons.fact_check_outlined),
          label: const Text('Check local library'),
        ),
      if (page == 1 && db != null)
        LocalPlaylistPanel(
          store: db!,
          localTracks: localTracks,
          initialPlaylist: sidebarPlaylist,
          onPlay: (track) => studio.currentState?.play(track),
          onFind: (track) => dig([track["artist"], track["title"]].join(" ")),
          onImport: busy ? null : () => task(importPlaylist),
          onExport: (name) => task(() => exportPlaylist(name)),
          onChanged: () => redraw(() {}),
        ),
      if (page == 1)
        Wrap(
          spacing: 8,
          children: [
            for (var i = 0; i < 3; i++)
              ChoiceChip(
                label: Text(['Liked', 'Skipped', 'Imported'][i]),
                selected: filter == i,
                onSelected: (_) => setState(() => filter = i),
              ),
          ],
        ),
      if (page == 1 && visible.isEmpty) const Text('No tracks in this view.'),
      if (page == 2) ...[
        panel(
          'Discovery',
          'Adjust variety in the next mix. ${(100 * a.explore).round()}%',
          [
            Slider(
              value: a.explore,
              onChanged: (v) => setState(() => a.explore = v),
              onChangeEnd: (v) => change(() => a.explore = v),
            ),
            for (final scene in [
              'Indian indie',
              'Punjabi pop',
              'Bollywood classics',
              'K-pop',
              'Tamil indie',
              'Lo-fi',
              'Afrobeats',
            ])
              ActionChip(
                label: Text(scene),
                onPressed: busy ? null : () => dig(scene),
              ),
          ],
        ),
        if (db != null)
          panel(
            'Listening by hour',
            'Plays reaching 30 seconds on this device and synced devices',
            [hours(db!)],
          ),

        panel(
          'Model history',
          db?.get('audit') ?? 'Daily evaluation starts after five outcomes. Promotion requires ten held-out examples.',
          [
            OutlinedButton(
              onPressed: () => evaluate(force: true),
              child: const Text('Evaluate now'),
            ),
            TextButton(
              onPressed: db == null
                  ? null
                  : () => setState(() => rollback(db!, a)),
              child: const Text('Roll back'),
            ),
          ],
        ),
        if (a.listeningContext != null)
          panel(
            'Listening context',
            '${a.listeningContext!.name} is based on recent local listening around this hour.',
            [],
          ),
        if (db != null) listeningTimeline(),
        panel('This week', db?.report() ?? 'No plays yet', [
          OutlinedButton(
            onPressed: conductor,
            child: const Text('Ask $musicName'),
          ),
        ]),
        panel(
          'Conductor',
          'Rules work offline. Ollama sends your command to localhost. Cloud sends only your command to OpenAI.',
          [
            for (final model in ['Rules', 'Ollama', 'Cloud'])
              ChoiceChip(
                label: Text(model),
                selected: (db?.get('model') ?? 'Rules') == model,
                onSelected: (_) => setState(() => db?.put('model', model)),
              ),
          ],
        ),

        panel(
          'Next search',
          a.plan().isEmpty
              ? 'Like songs or import history to give the agent a starting point.'
              : a.plan().join(' · '),
          [
            FilledButton(
              onPressed: busy ? null : () => dig(),
              child: const Text('Review search'),
            ),
          ],
        ),
        panel(
          'Learning from feedback',
          'Each rating updates your artist and style preferences. Strategies with good results or few ratings get more chances. Discovery increases variety.',
          [],
        ),
        for (final arm in Agent.strategies)
          panel(
            arm,
            "${a.results[arm]![0]} likes  ·  ${a.results[arm]![1]} skips  ·  priority ${a.priority(arm).toStringAsFixed(2)}",
            [],
          ),
      ],
      if (page == 3) ...[
        section('Audio output', const SizedBox.shrink()),
        const ListTile(
          leading: Icon(Icons.speaker_outlined),
          title: Text('System default'),
          subtitle: Text(
            'Choose another output in your device sound settings.',
          ),
        ),
        section('Connected services', const SizedBox.shrink()),
        if (Platform.isAndroid)
          panel(
            'Android media',
            AndroidAudio.instance == null
                ? 'Android background media controls are unavailable on this build.'
                : 'Keep playback controls in the notification. Allow compatible car media browsers to list tracks only when you turn on library browsing.',
            [
              if (db != null && AndroidAudio.instance != null)
                FilterChip(
                  label: const Text('Allow car library browsing'),
                  selected: db!.get('carLibrary') == 'true',
                  onSelected: (v) =>
                      setState(() => db!.put('carLibrary', v.toString())),
                ),
            ],
          ),
        if (Platform.isWindows)
          panel(
            'Windows playback',
            'Optional shortcuts work while $musicName is running. Ctrl+Alt+Space toggles play. Ctrl+Alt+Left or Right changes tracks.',
            [
              OutlinedButton(
                onPressed: () => desktopAction('hideToTray'),
                child: const Text('Move to system tray'),
              ),
              OutlinedButton(
                onPressed: () => desktopAction('globalShortcuts'),
                child: Text(
                  globalShortcuts
                      ? 'Disable global shortcuts'
                      : 'Enable global shortcuts',
                ),
              ),
            ],
          ),
        panel(
          'Personal connections',
          '${saved.length} credentials saved on this device. Only configure the services you want.',
          [
            FilledButton.icon(
              onPressed: setup,
              icon: const Icon(Icons.key),
              label: const Text('API setup'),
            ),
            OutlinedButton(
              onPressed: busy ? null : browser,
              child: const Text('Import Chrome / Edge SQLite copy'),
            ),
            OutlinedButton(
              onPressed: busy ? null : openStreamingLink,
              child: const Text('Play a streaming link'),
            ),
          ],
        ),
        section('Sync status', const SizedBox.shrink()),
        if (db != null)
          GatewayPanel(
            db!,
            () => studio.currentState,
            onRatingsChanged: () {
              final refreshed = db!.load();
              setState(
                () => a.votes
                  ..clear()
                  ..addAll(refreshed.votes),
              );
            },
          ),

        panel(
          'Local history',
          '${a.history.length} songs · ${a.votes.length} ratings\nImport Spotify streaming history, YouTube Takeout, Chrome history or artist/title JSON. Files stay on this device.',
          [
            FilledButton(
              onPressed: busy ? null : importFiles,
              child: const Text('Import JSON'),
            ),
            OutlinedButton(
              onPressed: busy ? null : importListenBrainz,
              child: const Text('Import from ListenBrainz'),
            ),
          ],
        ),
        panel(
          'Account clues',
          '${a.sites.isEmpty ? 'No music services found yet.' : a.sites.join(' · ')}\nVisits suggest services you use. They cannot prove registration or its date.',
          [
            OutlinedButton(
              onPressed: () =>
                  open(Uri.parse('https://myaccount.google.com/connections')),
              child: const Text('Google connections ↗'),
            ),
          ],
        ),
        if (db != null)
          panel('Account evidence', evidence(), [
            OutlinedButton(
              onPressed: busy ? null : () => task(() => footprint('mail')),
              child: const Text('Import selected .eml'),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => task(() => footprint('login')),
              child: const Text('Import saved-login CSV'),
            ),
          ]),
        if (db != null)
          panel(
            'Privacy dashboard',
            '${db!.db.select("SELECT count(*) AS n FROM events").first["n"]} listening events · ${db!.local().length} audio file references · ${db!.db.select("SELECT count(*) AS n FROM lyrics").first["n"]} cached lyrics\nAccount imports retain approved music domains. Catalog requests send search terms. Gateway Sync sends song names, listening events and context to the configured gateway.',
            [],
          ),
        panel(
          'Optional API tools',
          '${profile.isEmpty ? 'Spotify profile unverified' : 'Spotify profile · $profile'}\nUse your own short-lived Spotify access token or YouTube API key. Only sent to the selected provider. Never enter a password or client secret.',
          [
            OutlinedButton(
              onPressed: busy ? null : verify,
              child: const Text('Check Spotify'),
            ),
            OutlinedButton(
              onPressed: busy ? null : youtube,
              child: const Text('Search YouTube'),
            ),
          ],
        ),
        panel(
          'Device storage',
          'Preferences and imported song metadata are stored locally. Web candidates last for this session.',
          [
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (await confirm(
                        'Erase $musicName data?',
                        'Removes local metadata, ratings, lyrics and keys. Original files, legacy backups and gateway records remain.',
                        'Erase',
                      )) {
                        studio.currentState?.reset();
                        for (final k in [
                          ...Vault.labels.keys,
                          ...Vault.internal,
                        ]) {
                          await Vault.write(k, '');
                        }
                        db?.clear();
                        db?.put('migrated', 'yes');
                        saved.clear();
                        change(() {
                          a = Agent();
                          profile = status = '';
                        });
                      }
                    },
              child: const Text('Erase local data'),
            ),
          ],
        ),
      ],
    ];
    return shell(top, visible, wide);
  }
}
