import 'dart:convert';

import 'package:media_kit/media_kit.dart' show MediaKit;
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'store.dart';
import 'studio.dart';
import 'vault.dart';
import 'tools.dart';
import 'evolution.dart';

import 'dart:async';
import 'dart:math' show max;
import 'dart:ui' as ui;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'agent.dart';
import 'brain.dart';
import 'services.dart';

import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/gestures.dart'
    show kBackMouseButton, kForwardMouseButton;

import 'design/theme.dart';
import 'design/tokens.dart';
import 'design/gallery.dart';
import 'glass.dart';
import 'footprint.dart';
import 'listenbrainz.dart';
import 'listening_context.dart';
import 'android_audio.dart';
import 'spotify_auth.dart';
import 'google_auth.dart';
import 'youtube_data.dart';
import 'playback_links.dart';
import 'brand.dart';
import 'music_phone_nav.dart';
import 'local_playlist_panel.dart';
import 'discovery.dart';
import 'history_finder.dart';
import 'spotify_data.dart';
import 'youtube_player.dart';
import 'lyrics.dart' show findLyrics, parseLyrics, Line;
import 'now_playing_watch.dart';

part 'shell.dart';
part 'browse.dart';
part 'islands.dart';
part 'discover_ui.dart';
part 'suggest.dart';
part 'pages.dart';
part 'youtube_ui.dart';
part 'connect_ui.dart';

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
            : NobadMusicApp(app.$2, store: app.$1);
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
    paper = AppPalette.lightSurface0,
    accent = AppPalette.darkAccent;

class NobadMusicApp extends StatelessWidget {
  final Agent agent;
  final Store? store;
  const NobadMusicApp(this.agent, {super.key, this.store});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: musicName,
    builder: (_, child) => GlassPerformance(child: child!),
    theme: AppTheme.dark,
    darkTheme: AppTheme.dark,
    themeMode: ThemeMode.dark,
    home: Home(agent, store),
  );
}

class Home extends StatefulWidget {
  final Agent agent;
  final Store? store;
  const Home(this.agent, this.store, {super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  void redraw(VoidCallback fn) => setState(fn);
  late Agent a = widget.agent;
  int page = 0, filter = 0, nowTab = 0, homeFilter = 0;
  bool nowPanel = true;
  late final browserWatch = NowPlayingWatch(_heardElsewhere);

  /// A song that played for 30 seconds in a browser or music app joins
  /// your history, like a play here.
  void _heardElsewhere(Data t, String app) {
    if (!mounted) return;
    final k = id(t), now = DateTime.now().millisecondsSinceEpoch;
    final old = a.history[k];
    change(() {
      a.history[k] = {
        ...?old,
        ...t,
        'count': ((old?['count'] as int?) ?? 0) + 1,
        'date': now,
      };
      a.sites.add(app);
    }, imported: true);
    db?.event(t, 'played30', seconds: 30);
    message('Added ${t['title']} by ${t['artist']} from your browser.');
  }

  bool spotifyLinked = false;
  bool googleLinked = false;
  String googleName = '';
  List<(String, List<Data>)> ytPlaylists = const [];
  bool aiReady = false;
  double? aiProgress;
  // Songs found by meaning for the current search text.
  String meaningQuery = '';
  List<Data> meaningHits = [];
  Timer? meaningTimer;
  Data? ytTrack;
  String? ytVideo;
  final ytKey = GlobalKey<YouTubeBoxState>();
  // YouTube position, length (seconds) and playing (1/0) for the player bar.
  final ytClock = ValueNotifier<List<num>>(const [0, 0, 0]);
  Timer? ytWatchdog;
  // The song being looked up or buffered, shown in the player bar.
  Data? loadingTrack;
  String discoverGenre = 'pop';
  final artistCache = <String, Future<Data>>{};
  late bool sidebarRail = db?.get('sidebarRail') == 'true';
  final backPages = <int>[], forwardPages = <int>[];
  int suggestTicket = 0;
  final feeds = <String, Future<List<Data>>>{};
  String status = '', profile = '';
  bool busy = false;
  final studio = GlobalKey<StudioState>();
  final playback = ValueNotifier<int>(0);
  final searchFocus = FocusNode();
  Future<void> exportList() async {
    final tracks = [
      for (final t in a.votes.values)
        if (t['like'] == true)
          {'title': t['title'], 'artist': t['artist'], 'genre': t['genre']},
    ];
    if (Platform.isAndroid) {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/NOBAD-Music-favorites.json');
      await file.writeAsString(jsonEncode(tracks));
      message('Saved to ${file.path}');
      return;
    }
    final path = await getSaveLocation(
      suggestedName: 'NOBAD-Music-favorites.json',
    );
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
  Future<void> desktopAction(String action) async {
    try {
      await const MethodChannel('aura/desktop').invokeMethod<void>(
        action,
        action == 'globalShortcuts' ? !globalShortcuts : null,
      );
      if (mounted && action == 'globalShortcuts') {
        setState(() => globalShortcuts = !globalShortcuts);
      }
    } catch (_) {
      if (mounted) message('Windows could not complete that action.');
    }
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

  Store? get db => widget.store;
  final saved = <String>{};
  @override
  void initState() {
    super.initState();
    appMaterialMode.value = switch (db?.get('surfaceMode')) {
      'tinted' => AppMaterialMode.tinted,
      'solid' => AppMaterialMode.solid,
      _ => AppMaterialMode.glass,
    };
    searchFocus.addListener(_searchFocusChanged);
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
      if (!Platform.environment.containsKey('FLUTTER_TEST')) {
        // The on-device model starts in the background if it is installed.
        Brain.instance.load().then((ok) {
          if (!mounted || !ok) return;
          setState(() => aiReady = true);
          // With the model installed, the assistant uses it unless you
          // picked Cloud or Rules yourself.
          if (db?.get('modelChosen') != 'true') db?.put('model', 'On device');
        }, onError: (_) {});
      }
      if (online) {
        // Fresh charts and Spotify data on start, then every 30 minutes.
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => unawaited(refreshData(quiet: true)),
        );
        dataTimer = Timer.periodic(
          const Duration(minutes: 30),
          (_) => refreshData(quiet: true),
        );
        if (db?.get('browserListen') != 'false') browserWatch.start();
        // Offer exports already on this PC, and keep a daily history copy.
        unawaited(scanExports());
        unawaited(backupHistory(db!.db).catchError((_) => null));
      }
    }
  }

  Timer? maintenance, dataTimer;
  void _searchFocusChanged() {
    if (mounted) setState(() {});
  }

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
    final text = await askBox();
    if (text == null || text.isEmpty) return;
    final command = await routeCommand(text, db?.get('model') ?? 'Rules');
    if (!mounted) return;
    var arg = command['query'] as String;
    // "Songs like this one" means the song that is playing now.
    final current = ytTrack ?? studio.currentState?.now;
    if (command['tool'] == 'find_similar' &&
        current != null &&
        (arg.isEmpty ||
            RegExp(r'\b(this|playing|current|now)\b').hasMatch(arg))) {
      arg = '${current['artist']}';
    }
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
        } else if (aiReady && command['tool'] == 'search_music') {
          // On device: play what fits the request from your own music.
          final pool = <String, Data>{
            for (final t in a.history.values) id(t): t,
            for (final t in a.votes.values)
              if (t['like'] != false) id(t): t,
            for (final t in studio.currentState?.songs ?? <Data>[]) id(t): t,
          }.values.toList();
          final hits = await Brain.instance.search(text, pool, limit: 25);
          if (!mounted) return;
          if (hits.length >= 3) {
            message('Playing ${hits.length} songs for "$arg"');
            await playHere(hits.first.$1, [for (final h in hits) h.$1], 0);
          } else {
            dig(arg);
          }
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
  @override
  void dispose() {
    playback.dispose();
    ytClock.dispose();
    maintenance?.cancel();
    liveTimer?.cancel();
    meaningTimer?.cancel();
    ytWatchdog?.cancel();
    dataTimer?.cancel();
    browserWatch.stop();
    searchFocus.removeListener(_searchFocusChanged);
    search.dispose();
    searchFocus.dispose();
    super.dispose();
  }

  void change(VoidCallback fn, {bool imported = false}) {
    setState(fn);
    db?.save(a, imported: imported);
    db?.logMix(a.mix(), a.round);
  }

  /// A floating notice that sits above the player bar, never over it.
  void message(String text) {
    final w = MediaQuery.sizeOf(context).width;
    final side = w > 620 ? (w - 480) / 2 : 12.0;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          margin: EdgeInsets.fromLTRB(side, 0, side, w >= 600 ? 106 : 150),
          duration: const Duration(seconds: 4),
          content: Row(
            children: [
              const Icon(
                Icons.music_note_rounded,
                size: 18,
                color: AppPalette.brandOrange,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      );
  }

  Future<void> open(Uri uri) async {
    // Only music, music news and setup pages leave the app.
    if (!allowedLink(uri)) {
      message('Blocked a link that is not a music page: ${uri.host}');
      return;
    }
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
    await reviewImport(files.map((f) => f.path).toList());
  });

  /// History exports found in Downloads, Documents or Desktop, not yet
  /// imported or dismissed.
  List<File> foundExports = [];

  Future<void> scanExports() async {
    if (db == null) return;
    final seen = (db!.get('exportsSeen') ?? '').split('\n').toSet();
    final found = <File>[];
    for (final f in await findHistoryExports()) {
      if (!seen.contains(await exportKey(f))) found.add(f);
    }
    if (mounted) setState(() => foundExports = found);
  }

  Future<void> forgetExports() async {
    final seen = (db?.get('exportsSeen') ?? '').split('\n').toSet()
      ..addAll([for (final f in foundExports) await exportKey(f)])
      ..remove('');
    db?.put('exportsSeen', seen.join('\n'));
    if (mounted) setState(() => foundExports = []);
  }

  void importFound() => task(() async {
    final paths = foundExports.map((f) => f.path).toList();
    if (await reviewImport(paths)) await forgetExports();
  });

  Future<bool> reviewImport(List<String> paths) async {
    final batch = await compute(importBatch, paths);
    if (!mounted) return false;
    if (batch.history.isEmpty && batch.sites.isEmpty) {
      message('No supported music history found.');
      return false;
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
      if (db != null) unawaited(backupHistory(db!.db).catchError((_) => null));
      return true;
    }
    return false;
  }

  // Apple Music matches for the last typed search, shown on the Search page.
  final catalogResults = <String, Data>{};
  String catalogQuery = '', catalogStatus = '';
  Timer? liveTimer;
  int liveTicket = 0;
  bool liveLoading = false;

  /// Searches the catalog as you type, a moment after you stop typing.
  void liveSearch(String text) {
    liveTimer?.cancel();
    final q = text.trim();
    if (clean(q).length < 2 || !online || clean(q) == catalogQuery) return;
    liveTimer = Timer(const Duration(milliseconds: 380), () async {
      final ticket = ++liveTicket;
      redraw(() => liveLoading = true);
      final found = <String, Data>{};
      var failed = false;
      try {
        for (final t in rankSongs(q, await discover(q, cc: region))) {
          found[id(t)] = t;
        }
      } catch (_) {
        failed = true;
      }
      if (!mounted || ticket != liveTicket) return;
      redraw(() {
        liveLoading = false;
        catalogQuery = clean(q);
        catalogResults
          ..clear()
          ..addAll(found);
        catalogStatus = failed
            ? 'The catalog is unavailable right now. Your library matches are below.'
            : found.isEmpty
            ? 'No catalog matches.'
            : '';
      });
    });
  }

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
        for (final t in rankSongs(q, await discover(q, cc: region))) {
          found[id(t)] = t;
        }
      } catch (_) {
        failed++;
      }
    }
    if (!mounted) return;
    if (term != null) {
      // A typed search stays on the Search page next to local matches.
      setState(() {
        page = 5;
        search.text = term.trim();
        catalogQuery = clean(term);
        catalogResults
          ..clear()
          ..addAll(found);
        catalogStatus = found.isNotEmpty
            ? '${found.length} Apple Music matches'
            : failed > 0
            ? 'Apple Music is unavailable. Your search is kept; try again.'
            : 'No Apple Music matches.';
      });
      return;
    }
    if (found.isEmpty) {
      setState(() {
        a.web.clear();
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
      for (final item in await discover(name, cc: region)) {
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
    if (selected == null) return;
    final v = selected.queryParameters['v'];
    if (v != null && YouTubeBox.supported) {
      showYouTube({'artist': '', 'title': q}, v);
    } else {
      await open(selected);
    }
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
    final client = await spotifySetup();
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
      if (mounted) {
        setState(() {
          profile = name;
          spotifyLinked = true;
        });
        message('Spotify connected as $name. Syncing your music…');
        unawaited(refreshData(quiet: true));
      }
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
  Widget track(Data t, bool wide, [int? index, List<Data>? list]) {
    final k = id(t), q = "${t['artist']} ${t['title']}";
    final rating = a.votes[k];
    final apple = Uri.tryParse(t['apple']?.toString() ?? '');
    final catalogLink =
        apple != null &&
            apple.scheme == 'https' &&
            apple.host == 'music.apple.com'
        ? apple
        : null;

    void vote(bool like) => rate(t, like);
    final numbered = index != null;
    final detail = [
      t['artist'],
      if (t['album'] != null && wide && !numbered) t['album'],
      if (t['arm'] != null) t['arm'],
      if (t['count'] != null) "${t['count']} plays",
    ].join('  ·  ');
    final playing = studio.currentState?.now;
    final isNow = playing != null && id(playing) == k;
    return InkWell(
      key: ValueKey(k),
      onTap: () => playHere(t, list, index ?? 0),
      borderRadius: BorderRadius.circular(AppRadius.artwork),
      child: Container(
        height: numbered ? 60 : 56,
        padding: EdgeInsets.symmetric(
          vertical: 6,
          horizontal: numbered ? 8 : 0,
        ),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: .08),
            ),
          ),
        ),
        child: Row(
          children: [
            if (numbered)
              SizedBox(
                width: 32,
                child: isNow
                    ? const Bars(size: 16)
                    : Text(
                        '${index + 1}',
                        style: AppType.numeric.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
              ),
            SizedBox.square(dimension: 40, child: TrackArtwork(t, radius: 6)),
            const SizedBox(width: 10),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    t['title'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodyStrong.copyWith(
                      color: isNow ? AppPalette.brandOrange : null,
                    ),
                  ),
                  Row(
                    children: [
                      playBadge(t, compact: !wide || numbered),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            fontSize: 12,
                            height: 16 / 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (numbered && wide)
              Expanded(
                flex: 3,
                child: Text(
                  '${t['album'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (numbered)
              SizedBox(
                width: 56,
                child: Text(
                  _len(t['seconds']),
                  textAlign: TextAlign.right,
                  style: AppType.numeric.copyWith(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            // Every row plays here: owned files, full streams or previews.
            IconButton(
              tooltip: 'Play song',
              onPressed: () => playHere(t),
              icon: const Icon(Icons.play_arrow_rounded),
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
                if (s == 'Open in Apple Music' && catalogLink != null) {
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
                  message(t['why'] ?? 'From your library');
                  return;
                }
                if (s == 'Find more') {
                  dig(t['artist']);
                  return;
                }
                if (s == 'Open in Spotify') {
                  open(
                    spotifyTrackUrl(t['sourceId']?.toString() ?? '') ??
                        Uri.https('open.spotify.com', '/search/$q'),
                  );
                } else if (s == 'Play with YouTube') {
                  playYouTube(t);
                } else if (s == 'Open in YouTube') {
                  final url = youtubeWatchUrl(t['sourceId']?.toString() ?? '');
                  if (url == null) {
                    task(() => chooseYouTube(q));
                  } else {
                    open(url);
                  }
                }
              },
              itemBuilder: (_) => [
                for (final s in [
                  if (YouTubeBox.supported) 'Play with YouTube',
                  'Open in Spotify',
                  'Open in YouTube',
                  if (catalogLink != null) 'Open in Apple Music',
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
    );
  }

  static const _panelIcons = {
    'Account clues': Icons.manage_search_rounded,
    'Android media': Icons.phone_android_rounded,
    'Appearance & accessibility': Icons.palette_rounded,
    'Browser history': Icons.public_rounded,
    'Conductor': Icons.auto_awesome_rounded,
    'Device storage': Icons.sd_storage_rounded,
    'Discovery': Icons.explore_rounded,
    'Full songs': Icons.smart_display_rounded,
    'Learning from feedback': Icons.thumbs_up_down_rounded,
    'Listening by hour': Icons.schedule_rounded,
    'Listening context': Icons.wb_twilight_rounded,
    'Listening elsewhere': Icons.headphones_rounded,
    'Listening timeline': Icons.timeline_rounded,
    'Local history': Icons.history_rounded,
    'Model history': Icons.insights_rounded,
    'Next search': Icons.travel_explore_rounded,
    'Playback & lyrics': Icons.lyrics_rounded,
    'Privacy dashboard': Icons.shield_rounded,
    'Sync status': Icons.sync_rounded,
    'Windows behavior': Icons.desktop_windows_rounded,
    'This week': Icons.calendar_view_week_rounded,
    'About & help': Icons.info_rounded,
  };

  /// A settings-style glass card: icon, title and description, with a lone
  /// switch sitting on the right like a native settings row.
  Widget panel(String title, String description, List<Widget> actions) {
    final scheme = Theme.of(context).colorScheme;
    final toggle = actions.length == 1 && actions.first is Switch;
    final icon = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppPalette.brandOrange.withValues(alpha: .32),
            AppPalette.brandOrange.withValues(alpha: .1),
          ],
        ),
      ),
      child: Icon(
        _panelIcons[title] ?? Icons.tune_rounded,
        size: 20,
        color: AppPalette.brandOrange,
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.x3),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .075),
            Colors.white.withValues(alpha: .025),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: .09)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          icon,
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppType.bodyStrong.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: AppType.body.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                if (actions.isNotEmpty && !toggle) ...[
                  const SizedBox(height: AppSpacing.x3),
                  Wrap(
                    spacing: AppSpacing.x2,
                    runSpacing: AppSpacing.x2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: actions,
                  ),
                ],
              ],
            ),
          ),
          if (toggle) ...[const SizedBox(width: 12), actions.first],
        ],
      ),
    );
  }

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

  Widget heading(String text) => Text(text, style: AppType.title);
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final mix = a.mix();
    final query = clean(search.text);
    final localTracks = studio.currentState?.songs ?? db?.local() ?? <Data>[];
    final searchTracks = <String, Data>{
      ...a.web,
      for (final t in a.history.values) id(t): t,
      for (final t in a.votes.values) id(t): t,
      for (final t in localTracks) id(t): t,
      if (query == catalogQuery) ...catalogResults,
    };
    if (page == 5 && aiReady && query.length >= 3 && query != meaningQuery) {
      meaningQuery = query;
      meaningTimer?.cancel();
      meaningTimer = Timer(
        const Duration(milliseconds: 350),
        () => findByMeaning(search.text, searchTracks.values.toList()),
      );
    }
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
              clean(
                "${t['artist']} ${t['title']} ${t['genre']} ${t['album'] ?? ''}",
              ).contains(query),
        )
        .toList();
    if (page == 5 && query.isNotEmpty && meaningQuery == query) {
      final shown = {for (final t in visible) id(t)};
      visible.addAll(meaningHits.where((t) => shown.add(id(t))));
    }
    final top = <Widget>[
      if (page == 5) ...[
        if (query.isEmpty) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.search_rounded),
            title: const Text('Search songs, artists or albums'),
            subtitle: const Text(
              'Results appear as you type: your music first, then the whole catalog.',
            ),
          ),
          ...searchBrowse(wide),
        ] else ...[
          AnimatedSwitcher(
            duration: _ms(context, 200),
            child: liveLoading
                ? const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: LinearProgressIndicator(minHeight: 2),
                  )
                : const SizedBox(height: 2),
          ),
          if (query == catalogQuery && catalogResults.isNotEmpty)
            ...richResults(catalogResults.values.toList(), wide),
          if (visible.isNotEmpty)
            section(
              query == catalogQuery && catalogResults.isNotEmpty
                  ? 'All songs'
                  : 'From your music',
              Text(
                meaningHits.isNotEmpty && meaningQuery == query
                    ? 'Includes matches by meaning'
                    : '${visible.length} songs',
                style: AppType.caption.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (query == catalogQuery && catalogStatus.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.x2),
              child: Text(
                catalogStatus,
                style: AppType.caption.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (query == catalogQuery && online)
            feedShelf(
              'Full tracks on Audius',
              feed('audius:$query', () => audiusSearch(search.text)),
            ),
          if (visible.isEmpty &&
              !liveLoading &&
              (query == catalogQuery || !online))
            const ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('No matching songs'),
              subtitle: Text('Try another spelling or fewer words.'),
            ),
        ],
      ],
      if (page == 8) ...discoverPage(wide),
      if (page == 0 && query.isEmpty) ...[
        if (a.web.isEmpty) ...homeTop(wide),
        if (a.web.isNotEmpty || status.isNotEmpty)
          section(
            'Made for you',
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton.icon(
                  onPressed: busy ? null : () => dig(),
                  icon: const Icon(Icons.travel_explore_rounded, size: 17),
                  label: const Text('Smart dig'),
                ),
                if (a.web.isNotEmpty)
                  IconButton(
                    tooltip: 'Clear results and go back to Discover',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() {
                      a.web.clear();
                      status = '';
                    }),
                  ),
              ],
            ),
          ),
        if (status.isNotEmpty) Text(status),
      ],
      if (page == 1) libraryHeader(visible),
      if (page == 1 && query.isNotEmpty)
        TextButton.icon(
          onPressed: () => dig(search.text),
          icon: const Icon(Icons.travel_explore_rounded),
          label: Text('Search online for "${search.text}"'),
        ),
      if (page == 1)
        Wrap(
          spacing: AppSpacing.x2,
          runSpacing: AppSpacing.x1,
          children: [
            TextButton.icon(
              onPressed: () => task(exportList),
              icon: const Icon(Icons.download),
              label: const Text('Export likes'),
            ),
            TextButton.icon(
              onPressed: () => task(() async {
                final q = await field('Find a cached lyric');
                if (q == null || q.isEmpty || db == null || !mounted) {
                  return;
                }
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
            TextButton.icon(
              onPressed: busy ? null : () => task(libraryDoctor),
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Check local library'),
            ),
          ],
        ),
      if (page == 1 && db != null)
        LocalPlaylistPanel(
          store: db!,
          localTracks: localTracks,
          onPlay: playHere,
          onFind: (track) => dig('${track["artist"]} ${track["title"]}'),
          onImport: busy ? null : () => task(importPlaylist),
          onExport: (name) => task(() => exportPlaylist(name)),
          onChanged: () => setState(() {}),
        ),
      if (page == 1) section('Your tracks', const SizedBox.shrink()),
      if (page == 1)
        Wrap(
          spacing: AppSpacing.x2,
          children: [
            for (var i = 0; i < 3; i++)
              ChoiceChip(
                label: Text(['Liked', 'Skipped', 'Imported'][i]),
                selected: filter == i,
                onSelected: (_) => setState(() => filter = i),
              ),
          ],
        ),
      if (page == 1 && wide && visible.isNotEmpty) listHeader(wide),
      if (page == 1 && visible.isEmpty)
        Text(
          query.isNotEmpty
              ? 'Nothing in this view matches "${search.text}".'
              : switch (filter) {
                  0 => 'No liked songs yet. Tap the heart on any track to keep it here.',
                  1 => 'No skipped songs. Skips teach your mix what to avoid.',
                  _ => 'No imported history yet. Use Import history to bring in Spotify or YouTube listening.',
                },
          style: AppType.body.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      if (page == 2) ...[
        tasteHero(wide),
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
          aiReady
              ? 'On device understands what you mean and never leaves this PC. Rules match keywords. Cloud sends only your command to OpenAI.'
              : 'Rules match keywords offline. Download the on-device model in Connections for meaning-based answers. Cloud sends only your command to OpenAI.',
          [
            for (final model in ['Rules', if (aiReady) 'On device', 'Cloud'])
              ChoiceChip(
                label: Text(model),
                selected: (db?.get('model') ?? 'Rules') == model,
                onSelected: (_) => setState(() {
                  db?.put('model', model);
                  db?.put('modelChosen', 'true');
                }),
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
      if (page == 6) settingsPage(),
      if (page == 7) connectionsPage(),
      if (page == 3) ...[
        sourcesGrid(wide),
        groupLabel('Details & privacy'),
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
                          search.clear();
                          catalogResults.clear();
                          catalogQuery = catalogStatus = '';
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
