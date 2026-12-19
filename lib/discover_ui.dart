part of 'main.dart';

/// Network shelves stay off under `flutter test`, so tests never go online.
final online = !Platform.environment.containsKey('FLUTTER_TEST');

String _ago(int ms) {
  if (ms <= 0) return '';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inMinutes < 60) return '${max(1, d.inMinutes)} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

/// A cover card. On hover an orange play disc rises from the corner;
/// pressing squishes the card slightly.
/// Results of finished shelf loads, keyed by their future.
final _loaded = Expando<List<Data>>('feed');

class _HoverCard extends StatefulWidget {
  final Data track;
  final VoidCallback onPlay;
  final String? badge;
  final Widget? playWay;
  const _HoverCard({
    required this.track,
    required this.onPlay,
    this.badge,
    this.playWay,
  });
  @override
  State<_HoverCard> createState() => _HoverCardState();
}

class _HoverCardState extends State<_HoverCard> {
  bool hover = false, down = false;
  @override
  Widget build(BuildContext context) {
    final t = widget.track;
    final scheme = Theme.of(context).colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final ms = still ? Duration.zero : const Duration(milliseconds: 200);
    final subtitle = [
      if (t['kind'] == 'album' && t['released'] != null) '${t['released']}',
      t['artist'],
    ].join(' · ');
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: AnimatedScale(
        scale: down ? .97 : 1,
        duration: ms,
        child: SizedBox(
          width: 164.0,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.card),
              onTap: widget.onPlay,
              onHighlightChanged: (v) => setState(() => down = v),
              child: AnimatedContainer(
                duration: ms,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  color: scheme.onSurface.withValues(alpha: hover ? .09 : .0),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: .4),
                                  blurRadius: 18,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: TrackArtwork(t, radius: 12),
                          ),
                          if (widget.badge != null)
                            Positioned(
                              left: 8,
                              top: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: .62),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  widget.badge!,
                                  style: AppType.caption.copyWith(
                                    color: AppPalette.bone,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ),
                          if (widget.playWay != null)
                            Positioned(
                              right: 8,
                              top: 8,
                              child: widget.playWay!,
                            ),
                          Positioned(
                            right: 8,
                            bottom: 8,
                            child: AnimatedSlide(
                              offset: hover
                                  ? Offset.zero
                                  : const Offset(0, .35),
                              duration: ms,
                              curve: Curves.easeOutCubic,
                              child: AnimatedOpacity(
                                opacity: hover ? 1 : 0,
                                duration: ms,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: .45,
                                        ),
                                        blurRadius: 12,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: _PlayDisc(
                                    playing: false,
                                    onPressed: widget.onPlay,
                                    size: 44,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      t['title'] ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodyStrong,
                    ),
                    const SizedBox(height: 2),
                    // A pick shows why it was chosen while you point at it.
                    AnimatedSwitcher(
                      duration: ms,
                      child: Text(
                        hover && t['why'] != null ? '${t['why']}' : subtitle,
                        key: ValueKey(hover && t['why'] != null),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          color: hover && t['why'] != null
                              ? AppPalette.brandOrange
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A horizontal row with round arrow buttons that page left and right.
/// The arrows appear only when there is more to see in that direction.
class _ArrowRow extends StatefulWidget {
  final double height;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double gap;
  const _ArrowRow({
    required this.height,
    required this.itemCount,
    required this.itemBuilder,
    this.gap = 0,
  });
  @override
  State<_ArrowRow> createState() => _ArrowRowState();
}

class _ArrowRowState extends State<_ArrowRow> {
  final scroll = ScrollController();
  bool canBack = false, canForward = false, hover = false;

  @override
  void initState() {
    super.initState();
    scroll.addListener(_measure);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void _measure() {
    if (!mounted || !scroll.hasClients) return;
    final p = scroll.position;
    final back = p.pixels > 4, forward = p.pixels < p.maxScrollExtent - 4;
    if (back != canBack || forward != canForward) {
      setState(() {
        canBack = back;
        canForward = forward;
      });
    }
  }

  void _page(int dir) {
    if (!scroll.hasClients) return;
    final p = scroll.position;
    scroll.animateTo(
      (p.pixels + dir * p.viewportDimension * .85).clamp(0, p.maxScrollExtent),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _arrow(int dir, bool show) => Align(
    alignment: dir < 0 ? Alignment.centerLeft : Alignment.centerRight,
    child: AnimatedOpacity(
      opacity: show ? (hover ? 1 : .75) : 0,
      duration: const Duration(milliseconds: 180),
      child: IgnorePointer(
        ignoring: !show,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Tooltip(
            message: dir < 0 ? 'Scroll left' : 'Scroll right',
            child: Material(
              color: Colors.black.withValues(alpha: .72),
              shape: CircleBorder(
                side: BorderSide(color: Colors.white.withValues(alpha: .15)),
              ),
              elevation: 6,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _page(dir),
                child: SizedBox.square(
                  dimension: 38,
                  child: Icon(
                    dir < 0
                        ? Icons.chevron_left_rounded
                        : Icons.chevron_right_rounded,
                    color: AppPalette.bone,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => hover = true),
    onExit: (_) => setState(() => hover = false),
    child: SizedBox(
      height: widget.height,
      child: Stack(
        children: [
          NotificationListener<ScrollMetricsNotification>(
            onNotification: (_) {
              _measure();
              return false;
            },
            child: ListView.separated(
              controller: scroll,
              scrollDirection: Axis.horizontal,
              itemCount: widget.itemCount,
              separatorBuilder: (_, _) => SizedBox(width: widget.gap),
              itemBuilder: widget.itemBuilder,
            ),
          ),
          _arrow(-1, canBack),
          _arrow(1, canForward),
        ],
      ),
    ),
  );
}

extension _DiscoverUi on _HomeState {
  /// Reloads charts, news and connected services. Spotify data is merged
  /// into your history and likes so mixes learn from it.
  Future<void> refreshData({bool quiet = false}) async {
    redraw(feeds.clear);
    unawaited(scanExports());
    final counts = await Future.wait([syncSpotify(), syncYouTube()]);
    final synced = counts[0] + counts[1];
    if (!quiet && mounted) {
      message(
        synced > 0
            ? 'Refreshed. $synced songs updated from your accounts.'
            : 'Refreshed charts, releases and news.',
      );
    }
  }

  /// Songs whose title, artist, album or genre are close in meaning to
  /// [text], using the on-device model.
  Future<void> findByMeaning(String text, List<Data> tracks) async {
    final asked = clean(text);
    try {
      final hits = await Brain.instance.search(text, tracks, limit: 24);
      if (!mounted || clean(search.text) != asked) return;
      redraw(() => meaningHits = [for (final h in hits) h.$1]);
    } catch (_) {}
  }

  /// A Spotify token only when you have signed in; never asks.
  Future<String?> spotifyTokenQuiet() async {
    try {
      final stored = await Vault.read('spotifySession');
      if (stored == null || stored.isEmpty) return null;
      return await spotifyAccess();
    } catch (_) {
      return null;
    }
  }

  /// Pulls top, recent and liked tracks from Spotify. Returns how many
  /// songs were added or updated, 0 when Spotify is not connected.
  Future<int> syncSpotify() async {
    if (!online) return 0;
    final token = await spotifyTokenQuiet();
    if (mounted) {
      redraw(() => spotifyLinked = token != null && token.isNotEmpty);
    }
    if (token == null || token.isEmpty) return 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    final got = await Future.wait([
      spotifyRecent(token).catchError((Object _) => <Data>[]),
      spotifyTop(token).catchError((Object _) => <Data>[]),
      spotifyTop(token, range: 'short_term').catchError((Object _) => <Data>[]),
      spotifyLiked(token).catchError((Object _) => <Data>[]),
    ]);
    final batch = Agent();
    for (final (i, list) in got.take(3).indexed) {
      for (final t in list) {
        final played = DateTime.tryParse('${t['playedAt'] ?? ''}');
        batch.history[id(t)] = {
          ...t,
          'count': i == 0 ? 1 : 3,
          'date': played?.millisecondsSinceEpoch ?? now,
        };
      }
    }
    batch.sites.add('open.spotify.com');
    if (!mounted) return 0;
    final liked = got[3];
    change(() {
      a.merge(batch);
      for (final t in liked) {
        a.votes.putIfAbsent(id(t), () => {...t, 'like': true});
      }
    }, imported: true);
    feeds['spotify:top'] = Future.value(got[1]);
    feeds['spotify:recent'] = Future.value(got[0]);
    db?.put('spotifySynced', '$now');
    return batch.history.length + liked.length;
  }

  String get region => db?.get('region') ?? localRegion();

  set region(String cc) {
    db?.put('region', cc);
    feeds.removeWhere((k, _) => k.endsWith(':region'));
    catalogQuery = '';
    message('Charts, mixes and search now follow ${regions[cc] ?? cc}');
    redraw(() {});
  }

  /// Loads a shelf once per session; failures show as an empty shelf.
  Future<List<Data>> feed(String key, Future<List<Data>> Function() load) =>
      feeds.putIfAbsent(key, () {
        final f = load().catchError((Object _) => <Data>[]);
        // Remember the result so a shelf scrolled back into view draws at
        // its final height at once instead of jumping from a placeholder.
        f.then((v) => _loaded[f] = v);
        return f;
      });

  void _ensureResolver() {
    studio.currentState?.resolver ??= (t) => resolvePlayable(t, cc: region);
    studio.currentState?.onNotice ??= message;
  }

  /// Plays a track inside the app. Owned files play directly; anything else
  /// plays as a full stream (Audius) or a 30-second preview. With [list],
  /// the rest of the list lines up after it.
  Future<void> playHere(Data t, [List<Data>? list, int index = 0]) async {
    final s = studio.currentState;
    if (s == null) return;
    _ensureResolver();
    if (ytVideo != null) closeYouTube();
    if (t['kind'] == 'album') {
      // Albums open as a search so every song on them is one tap away.
      search.text = '${t['artist']} ${t['album'] ?? t['title']}';
      dig(search.text);
      return;
    }
    final owned = t['path'] is String
        ? t
        : s.songs.where((x) => id(x) == id(t)).firstOrNull;
    if (owned != null && list == null) {
      await s.play(owned);
      return;
    }
    final playable = [
      for (final x in list ?? [t])
        if (x['kind'] != 'album') x,
    ];
    final start = list == null
        ? 0
        : max(0, playable.indexWhere((x) => id(x) == id(t)));
    final pick = playable[start];
    redraw(() => loadingTrack = pick);
    if (fullSongs &&
        pick['path'] is! String &&
        pick['stream'] == null &&
        pick['ytBlocked'] != true) {
      // Full song from YouTube; the rest of the list waits in Up next.
      if (list != null) {
        s.upcoming
          ..clear()
          ..addAll(playable.skip(start + 1));
      } else {
        s.upcoming.removeWhere((x) => id(x) == id(pick));
      }
      if (await playYouTube(pick, quiet: true)) {
        if (s.deck?.state.playing == true) s.toggle();
        redraw(() {});
        return; // loading clears when the video starts playing
      }
      pick['ytBlocked'] = true;
      message('No YouTube video for ${pick['title']}. Playing a preview.');
    }
    try {
      await s.playList(playable, start);
    } finally {
      if (mounted) redraw(() => loadingTrack = null);
    }
  }

  Widget _placeholderShelf() => SizedBox(
    height: 232,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: 6,
      separatorBuilder: (_, _) => const SizedBox(width: 4),
      itemBuilder: (context, _) => Padding(
        padding: const EdgeInsets.all(10),
        child: Container(
          width: 144,
          height: 144,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: .06),
          ),
        ),
      ),
    ),
  );

  /// A titled horizontal row of cover cards fed by [future].
  Widget feedShelf(
    String title,
    Future<List<Data>> future, {
    Widget? action,
    String? subtitle,
    bool ranked = false,
  }) => FutureBuilder<List<Data>>(
    future: future,
    initialData: _loaded[future],
    builder: (context, snap) {
      final items = snap.data ?? const <Data>[];
      final settled =
          snap.connectionState == ConnectionState.done ||
          _loaded[future] != null;
      if (settled && items.isEmpty) {
        return const SizedBox.shrink();
      }
      final scheme = Theme.of(context).colorScheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 22, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppType.titleLarge.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.4,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          style: AppType.caption.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                ?action,
                if (items.isNotEmpty)
                  TextButton(
                    onPressed: () => playHere(items.first, items, 0),
                    child: const Text('Play all'),
                  ),
              ],
            ),
          ),
          AnimatedSwitcher(
            duration: _ms(context, 350),
            child: items.isEmpty
                ? KeyedSubtree(
                    key: const ValueKey('loading'),
                    child: _placeholderShelf(),
                  )
                : KeyedSubtree(
                    key: const ValueKey('ready'),
                    child: _ArrowRow(
                      height: 232,
                      itemCount: items.length,
                      itemBuilder: (context, i) => _HoverCard(
                        track: items[i],
                        badge: ranked && items[i]['rank'] != null
                            ? '#${items[i]['rank']}'
                            : null,
                        playWay: playBadge(items[i], solid: true),
                        onPlay: () => playHere(items[i], items, i),
                      ),
                    ),
                  ),
          ),
        ],
      );
    },
  );

  /// Charts, new releases and regional mixes woven into one stream for
  /// the moving song river, with no song twice.
  Future<List<Data>> riverFeed() {
    final cc = region;
    return feed('river:$cc', () async {
      final mixes = mixesFor(cc).take(3).toList();
      final lists = await Future.wait([
        feed('top:$cc:region', () => appleTop(cc)),
        feed('new:$cc:region', () => newReleases(cc)),
        for (final (_, _, q) in mixes)
          feed(
            'mix:$q:$cc:region',
            () async => rankSongs(q, await appleSearch(q, limit: 25, cc: cc)),
          ),
      ]);
      final seen = <String>{};
      final out = <Data>[];
      for (var i = 0; out.length < 40; i++) {
        var any = false;
        for (final l in lists) {
          if (i >= l.length) continue;
          any = true;
          final t = l[i];
          if (t['kind'] != 'album' && seen.add(id(t))) out.add(t);
        }
        if (!any) break;
      }
      return out;
    });
  }

  /// A slowly moving row of songs from everything Discover knows about.
  Widget songRiver() => FutureBuilder<List<Data>>(
    future: riverFeed(),
    initialData: _loaded[riverFeed()],
    builder: (context, snap) {
      final items = snap.data ?? const <Data>[];
      if (items.length < 6) return const SizedBox(height: 8);
      return Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: _SongRiver(
          items: items,
          badge: (t) => playBadge(t, solid: true, compact: true),
          onPlay: (i) => playHere(items[i], items, i),
        ),
      );
    },
  );

  Widget regionButton({bool compact = false}) => PopupMenuButton<String>(
    tooltip:
        'Region for charts, mixes and search: ${regions[region] ?? region}',
    initialValue: region,
    onSelected: (cc) => region = cc,
    itemBuilder: (_) => [
      for (final e in regions.entries)
        PopupMenuItem(value: e.key, child: Text(e.value)),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.public_rounded, size: 16),
          const SizedBox(width: 6),
          Text(
            compact
                ? region.toUpperCase()
                : regions[region] ?? region.toUpperCase(),
            style: AppType.bodyStrong,
          ),
          const Icon(Icons.expand_more_rounded, size: 18),
        ],
      ),
    ),
  );

  /// Global taste in one place: regional chart, new releases, open-network
  /// full tracks and music news.
  /// Songs you have liked or played lately, newest first.
  List<Data> tasteSeeds() {
    final current = ytTrack ?? studio.currentState?.now;
    final seen = <String>{};
    return [
      for (final t in [
        ?current,
        ...a.votes.values.where((v) => v['like'] == true).toList().reversed,
        ...recentTracks(studio.currentState?.songs ?? const []),
      ])
        if (t['title'] != null && t['artist'] != null && seen.add(id(t))) t,
    ].take(40).toList();
  }

  /// Regional songs ranked against your taste. With the on-device model the
  /// match is by meaning (a taste vector from your likes and plays); without
  /// it, by shared artists and genres. Each pick says why it was chosen.
  Future<List<Data>> pickedForYou() {
    final cc = region;
    final seeds = tasteSeeds();
    // The playing song joins the taste, but only likes and plays renew the
    // shelf, so it doesn't reload on every track change.
    final playing = ytTrack ?? studio.currentState?.now;
    final stable = seeds.where((t) => playing == null || id(t) != id(playing));
    final key = 'picked:$cc:${stable.map(id).take(8).join(',')}:$aiReady';
    return feed(key, () async {
      if (seeds.isEmpty) return const <Data>[];
      final pools = await Future.wait([
        feed('top:$cc:region', () => appleTop(cc)),
        feed('new:$cc:region', () => newReleases(cc)),
        for (final (_, _, q) in mixesFor(cc))
          feed(
            'mix:$q:$cc:region',
            () async => rankSongs(q, await appleSearch(q, limit: 25, cc: cc)),
          ),
        feed('deezer:chart', () => deezerChart()),
      ]);
      final heard = {for (final t in seeds) id(t)};
      final pool = <String, Data>{
        for (final l in pools)
          for (final t in l)
            if (t['kind'] != 'album' && !heard.contains(id(t))) id(t): t,
      }.values.toList();
      if (pool.isEmpty) return const <Data>[];
      final scored = <(Data, double, Data)>[];
      if (aiReady) {
        final brain = Brain.instance;
        final sv = await brain.vectors(seeds);
        final pv = await brain.vectors(pool);
        // Recent seeds count more, so the taste follows what you play now.
        final taste = Float32List(sv.first.length);
        for (var i = 0; i < sv.length; i++) {
          final w = 1 / (1 + i * .15);
          for (var d = 0; d < taste.length; d++) {
            taste[d] += sv[i][d] * w;
          }
        }
        for (var i = 0; i < pool.length; i++) {
          var best = 0, near = -1.0;
          for (var j = 0; j < sv.length; j++) {
            final c = cosine(pv[i], sv[j]);
            if (c > near) (best, near) = (j, c);
          }
          scored.add((
            pool[i],
            cosine(pv[i], taste) * .6 + near * .4,
            seeds[best],
          ));
        }
      } else {
        final artists = <String, Data>{
          for (final t in seeds) clean(mainArtist('${t['artist']}')): t,
        };
        final genres = <String, Data>{
          for (final t in seeds)
            if ('${t['genre'] ?? ''}'.isNotEmpty) clean('${t['genre']}'): t,
        };
        for (final t in pool) {
          final by = artists[clean(mainArtist('${t['artist']}'))];
          final like = genres[clean('${t['genre'] ?? ''}')];
          final score =
              (by != null ? .7 : 0) +
              (like != null ? .35 : 0) +
              (t['rank'] is num ? .2 / (t['rank'] as num) : 0);
          if (score > 0) scored.add((t, score.toDouble(), by ?? like!));
        }
      }
      scored.sort((x, y) => y.$2.compareTo(x.$2));
      // No more than two songs per artist keeps the shelf varied.
      final per = <String, int>{};
      final out = <Data>[];
      for (final (t, _, why) in scored) {
        final k = clean(mainArtist('${t['artist']}'));
        if ((per[k] = (per[k] ?? 0) + 1) > 2) continue;
        out.add({...t, 'why': 'Because you like ${why['title']}'});
        if (out.length == 20) break;
      }
      return out;
    });
  }

  List<Widget> discoverShelves() {
    if (!online) return const [];
    final cc = region, name = regions[cc] ?? cc.toUpperCase();
    return [
      if (tasteSeeds().isNotEmpty)
        feedShelf(
          'Picked for you',
          pickedForYou(),
          subtitle: aiReady
              ? 'Matched by meaning to your likes and plays, on this device'
              : 'From artists and genres you play. Install the on-device AI for closer matches',
        ),
      feedShelf(
        'Top songs in $name',
        feed('top:$cc:region', () => appleTop(cc)),
        subtitle: 'Most played on Apple Music today',
        action: regionButton(),
        ranked: true,
      ),
      feedShelf(
        'New releases',
        feed('new:$cc:region', () => newReleases(cc)),
        subtitle: 'Charting in $name, out in the last six weeks',
      ),
      for (final (title, sub, q) in mixesFor(cc))
        feedShelf(
          title,
          feed(
            'mix:$q:$cc:region',
            () async => rankSongs(q, await appleSearch(q, limit: 25, cc: cc)),
          ),
          subtitle: sub,
        ),
      feedShelf(
        'Rising worldwide',
        feed('audius:trending', () => audiusTrending()),
        subtitle: 'Full tracks from independent artists on Audius',
      ),
      feedShelf(
        'Worldwide chart',
        feed('deezer:chart', () => deezerChart()),
        subtitle: 'Today on Deezer',
        ranked: true,
      ),
      newsShelf(),
    ];
  }

  Widget newsShelf() => FutureBuilder<List<Data>>(
    future: feed('news', musicNews),
    initialData: _loaded[feed('news', musicNews)],
    builder: (context, snap) {
      final items = snap.data ?? const <Data>[];
      if (items.isEmpty) return const SizedBox.shrink();
      final scheme = Theme.of(context).colorScheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 22, bottom: 10),
            child: Text(
              'Music news',
              style: AppType.titleLarge.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -.4,
              ),
            ),
          ),
          _ArrowRow(
            height: 150,
            itemCount: items.length,
            gap: 10,
            itemBuilder: (context, i) {
              final n = items[i];
              return SizedBox(
                width: 300,
                child: _Press(
                  radius: AppRadius.card,
                  semantics: n['title'],
                  onTap: () => open(Uri.parse(n['link'])),
                  child: Ink(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      color: scheme.onSurface.withValues(alpha: .06),
                      border: Border.all(
                        color: scheme.onSurface.withValues(alpha: .07),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: AppPalette.brandOrange,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              n['publisher'],
                              style: AppType.caption.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              _ago(n['time'] as int),
                              style: AppType.caption.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          n['title'],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.bodyStrong.copyWith(height: 1.3),
                        ),
                        const SizedBox(height: 4),
                        Expanded(
                          child: Text(
                            n['summary'],
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.caption.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      );
    },
  );

  /// Spotify-style browse: bold colour tiles for moods, then charts.
  List<Widget> searchBrowse(bool wide) {
    const moods = [
      (
        'Focus',
        'ambient focus instrumental',
        Color(0xff2d6cdf),
        Icons.center_focus_strong_rounded,
      ),
      (
        'Workout',
        'workout dance',
        Color(0xffe8115b),
        Icons.fitness_center_rounded,
      ),
      (
        'Road trip',
        'road trip indie rock',
        Color(0xff148a08),
        Icons.directions_car_rounded,
      ),
      ('Sleep', 'sleep ambient', Color(0xff503750), Icons.bedtime_rounded),
      (
        'Throwback',
        'throwback classics',
        Color(0xffba5d07),
        Icons.history_rounded,
      ),
      (
        'Party',
        'party dance hits',
        Color(0xff8d67ab),
        Icons.celebration_rounded,
      ),
      ('Bollywood', 'bollywood hits', Color(0xffd84000), Icons.movie_rounded),
      ('K-pop', 'k-pop', Color(0xffe1118c), Icons.auto_awesome_rounded),
      ('Afrobeats', 'afrobeats', Color(0xff1e3264), Icons.waves_rounded),
      (
        'Latin',
        'reggaeton latin hits',
        Color(0xff0d73ec),
        Icons.local_fire_department_rounded,
      ),
      ('Lo-fi', 'lofi beats', Color(0xff477d95), Icons.headphones_rounded),
      ('Indie', 'indie', Color(0xff608108), Icons.music_note_rounded),
    ];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 12),
        child: Text(
          'Browse all',
          style: AppType.titleLarge.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      LayoutBuilder(
        builder: (context, box) {
          final columns = (box.maxWidth / 200).floor().clamp(2, 6);
          final w = (box.maxWidth - 12 * (columns - 1)) / columns;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final (i, m) in moods.indexed)
                SizedBox(
                  width: w,
                  height: w * .56,
                  child: _Press(
                    radius: AppRadius.card,
                    semantics: m.$1,
                    onTap: () => redraw(() => search.text = m.$2),
                    child: Ink(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [m.$3, Color.lerp(m.$3, Colors.black, .35)!],
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        child: Stack(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Text(
                                m.$1,
                                style: AppType.titleLarge.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            // The icon sits tilted off the corner, like a sleeve.
                            Positioned(
                              right: -10,
                              bottom: -8,
                              child: Transform.rotate(
                                angle: (i.isEven ? .42 : -.36),
                                child: Icon(
                                  m.$4,
                                  size: w * .3,
                                  color: Colors.white.withValues(alpha: .85),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      ...discoverShelves().take(2),
    ];
  }

  /// The banner at the top of Your Library, in the style of a playlist page.
  Widget libraryHeader(List<Data> visible) {
    final title = ['Liked songs', 'Skipped', 'Imported history'][filter];
    final colors = [
      [AppPalette.brandOrange, const Color(0xff4a1f5c)],
      [const Color(0xff3a3a46), const Color(0xff16161c)],
      [const Color(0xff1e6f5c), const Color(0xff10233a)],
    ][filter];
    final wide = MediaQuery.sizeOf(context).width >= 600;
    return AnimatedContainer(
      key: const ValueKey('library-header'),
      duration: _ms(context, 450),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.only(bottom: 14, top: 4),
      padding: EdgeInsets.all(wide ? 24 : 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors[0].withValues(alpha: .85),
            colors[1].withValues(alpha: .65),
          ],
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (wide) ...[
            Container(
              width: 132,
              height: 132,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [colors[0], colors[1]],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .4),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Icon(
                [
                  Icons.favorite_rounded,
                  Icons.skip_next_rounded,
                  Icons.history_rounded,
                ][filter],
                size: 56,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 22),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Playlist',
                  style: AppType.caption.copyWith(
                    color: Colors.white.withValues(alpha: .85),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                AnimatedSwitcher(
                  duration: _ms(context, 250),
                  child: Text(
                    title,
                    key: ValueKey(title),
                    style: AppType.display.copyWith(
                      color: Colors.white,
                      fontSize: wide ? 44 : 30,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1.5,
                      height: 1.05,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${visible.length} ${visible.length == 1 ? 'song' : 'songs'}',
                  style: AppType.body.copyWith(
                    color: Colors.white.withValues(alpha: .85),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _PlayDisc(
                      playing: false,
                      size: 52,
                      onPressed: visible.isEmpty
                          ? null
                          : () => playHere(visible.first, visible, 0),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Shuffle play',
                      onPressed: visible.isEmpty
                          ? null
                          : () {
                              final mixed = [...visible]..shuffle();
                              playHere(mixed.first, mixed, 0);
                            },
                      icon: const Icon(
                        Icons.shuffle_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Offers history exports found on this PC.
  Widget exportsBanner() {
    final services = foundExports.map((f) => exportService(f.path)).toSet();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        key: const ValueKey('found-history'),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.card),
          color: AppPalette.brandOrange.withValues(alpha: .12),
          border: Border.all(
            color: AppPalette.brandOrange.withValues(alpha: .4),
          ),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.manage_search_rounded,
              color: AppPalette.brandOrange,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Found ${services.join(' and ')} listening history on this PC '
                '(${foundExports.length} ${foundExports.length == 1 ? 'file' : 'files'}). '
                'Import it to tune your mixes.',
                style: AppType.body.copyWith(color: scheme.onSurface),
              ),
            ),
            TextButton(onPressed: forgetExports, child: const Text('Not now')),
            FilledButton(
              onPressed: busy ? null : importFound,
              child: const Text('Review and import'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Songs drifting sideways on their own. Hovering or dragging holds them
/// still; with reduced motion they stay put and scroll by hand.
class _SongRiver extends StatefulWidget {
  final List<Data> items;
  final Widget Function(Data) badge;
  final void Function(int index) onPlay;
  const _SongRiver({
    required this.items,
    required this.badge,
    required this.onPlay,
  });
  @override
  State<_SongRiver> createState() => _SongRiverState();
}

class _SongRiverState extends State<_SongRiver>
    with SingleTickerProviderStateMixin {
  final scroll = ScrollController();
  late final ticker = createTicker(_drift);
  Duration last = Duration.zero;
  bool held = false;
  static const tile = 236.0, gap = 10.0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still && ticker.isActive) ticker.stop();
    if (!still && !ticker.isActive) {
      last = Duration.zero;
      ticker.start();
    }
  }

  @override
  void dispose() {
    ticker.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _drift(Duration now) {
    final dt = last == Duration.zero ? 0.0 : (now - last).inMicroseconds / 1e6;
    last = now;
    if (held || !scroll.hasClients || dt <= 0 || dt > .25) return;
    // The list is drawn twice, so jumping back one copy is seamless.
    final loop = widget.items.length * (tile + gap);
    var next = scroll.offset + 28 * dt;
    if (next >= loop) next -= loop;
    scroll.jumpTo(next);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = widget.items;
    return MouseRegion(
      onEnter: (_) => held = true,
      onExit: (_) => held = false,
      child: Listener(
        onPointerDown: (_) => held = true,
        onPointerUp: (_) => held = false,
        onPointerCancel: (_) => held = false,
        child: SizedBox(
          height: 72,
          child: ShaderMask(
            // Soft edges, so songs drift in and out rather than clip.
            shaderCallback: (r) => const LinearGradient(
              colors: [
                Colors.transparent,
                Colors.white,
                Colors.white,
                Colors.transparent,
              ],
              stops: [0, .04, .96, 1],
            ).createShader(r),
            blendMode: BlendMode.dstIn,
            child: ListView.builder(
              controller: scroll,
              scrollDirection: Axis.horizontal,
              itemCount: items.length * 2,
              itemExtent: tile + gap,
              itemBuilder: (context, n) {
                final i = n % items.length;
                final t = items[i];
                return Padding(
                  padding: const EdgeInsets.only(right: gap),
                  child: Material(
                    color: scheme.onSurface.withValues(alpha: .06),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.tile),
                      side: BorderSide(
                        color: scheme.onSurface.withValues(alpha: .07),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => widget.onPlay(i),
                      child: Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: SizedBox.square(
                              dimension: 56,
                              child: TrackArtwork(t, radius: AppRadius.artwork),
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 2,
                                children: [
                                  Text(
                                    '${t['title']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.bodyStrong,
                                  ),
                                  Text(
                                    '${t['artist']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.caption.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  widget.badge(t),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
