part of 'main.dart';

String _len(Object? seconds) {
  if (seconds is! num || seconds <= 0) return '';
  final s = seconds.round();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

extension _Pages on _HomeState {
  // ───────────────────────── Discover ─────────────────────────

  List<Widget> discoverPage(bool wide) {
    final scheme = Theme.of(context).colorScheme;
    final cc = region, name = regions[cc] ?? cc.toUpperCase();
    const genres = [
      ('Pop', 'pop'),
      ('Hip-hop', 'hip-hop'),
      ('Electronic', 'electronic'),
      ('R&B', 'r&b/soul'),
      ('Rock', 'rock'),
      ('Latin', 'latin'),
      ('Ambient', 'ambient'),
      ('Lo-fi', 'lo-fi'),
    ];
    return [
      _Reveal(
        0,
        Container(
          margin: const EdgeInsets.only(top: 8, bottom: 6),
          padding: EdgeInsets.all(wide ? 28 : 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.sheet),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xcc1e3264), Color(0x99ff4d00), Color(0x664a1f5c)],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Discover',
                style: AppType.display.copyWith(
                  fontSize: wide ? 48 : 34,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1.6,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'What the world is playing, what just came out, and what is rising, in one place.',
                style: AppType.body.copyWith(
                  color: Colors.white.withValues(alpha: .85),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Material(
                    color: Colors.black.withValues(alpha: .35),
                    shape: const StadiumBorder(),
                    child: regionButton(),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: busy ? null : refreshData,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Refresh'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      if (!online)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            'Discover needs an internet connection.',
            style: AppType.body.copyWith(color: scheme.onSurfaceVariant),
          ),
        )
      else ...[
        songRiver(),
        feedShelf(
          'Top songs in $name',
          feed('top:$cc:region', () => appleTop(cc)),
          subtitle: 'Most played on Apple Music today',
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
        if (!spotifyLinked) spotifyCard(),
        feedShelf(
          'New on Spotify',
          feed('spotify:new:$cc:region', () async {
            final token = await spotifyTokenQuiet();
            return token == null || token.isEmpty
                ? <Data>[]
                : spotifyNewReleases(token, cc);
          }),
          subtitle: 'Albums released this week in $name',
        ),
        feedShelf(
          'Your top tracks',
          feed('spotify:top', () async => <Data>[]),
          subtitle: 'From your Spotify listening',
        ),
        feedShelf(
          'Rising worldwide',
          feed('audius:trending', () => audiusTrending()),
          subtitle: 'Full tracks from independent artists',
        ),
        Padding(
          padding: const EdgeInsets.only(top: 22),
          child: Text(
            'By genre',
            style: AppType.titleLarge.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, g) in genres)
              ChoiceChip(
                label: Text(label),
                selected: discoverGenre == g,
                showCheckmark: false,
                onSelected: (_) => redraw(() => discoverGenre = g),
              ),
          ],
        ),
        feedShelf(
          'Trending in ${genres.firstWhere((x) => x.$2 == discoverGenre, orElse: () => genres.first).$1}',
          feed(
            'audius:genre:$discoverGenre',
            () => audiusTrending(genre: _audiusGenre(discoverGenre)),
          ),
          subtitle: 'Full tracks on Audius this week',
        ),
        Padding(
          padding: const EdgeInsets.only(top: 22, bottom: 10),
          child: Text(
            'Around the world',
            style: AppType.titleLarge.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final e in regions.entries.where((e) => e.key != cc).take(10))
              ActionChip(
                avatar: const Icon(Icons.public_rounded, size: 16),
                label: Text('Top in ${e.value}'),
                onPressed: () => region = e.key,
              ),
          ],
        ),
        newsShelf(),
      ],
    ];
  }

  String _audiusGenre(String g) => switch (g) {
    'hip-hop' => 'Hip-Hop/Rap',
    'electronic' => 'Electronic',
    'r&b/soul' => 'R&B/Soul',
    'rock' => 'Rock',
    'latin' => 'Latin',
    'ambient' => 'Ambient',
    'lo-fi' => 'Lo-Fi',
    _ => 'Pop',
  };

  // ───────────────────────── Search results ─────────────────────────

  /// Spotify-style results: a top result beside the best songs, then the
  /// artist's profile and albums.
  List<Widget> richResults(List<Data> results, bool wide) {
    if (results.isEmpty) return const [];
    final scheme = Theme.of(context).colorScheme;
    final top = results.first;
    final artist = mainArtist('${top['artist']}');
    final songs = results.take(4).toList();
    final topCard = _Press(
      radius: AppRadius.sheet,
      semantics: 'Play ${top['title']}',
      onTap: () => playHere(top, results, 0),
      child: Ink(
        height: 236,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.sheet),
          color: scheme.onSurface.withValues(alpha: .07),
          border: Border.all(color: scheme.onSurface.withValues(alpha: .08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(
              dimension: 96,
              child: TrackArtwork(top, radius: 12),
            ),
            const Spacer(),
            Text(
              top['title'],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.display.copyWith(
                fontSize: 30,
                fontWeight: FontWeight.w900,
                letterSpacing: -1,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: .4),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text('Song', style: AppType.caption),
                ),
                const SizedBox(width: 6),
                playBadge(top),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    top['artist'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                _PlayDisc(
                  playing: false,
                  size: 48,
                  onPressed: () => playHere(top, results, 0),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    final songList = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, t) in songs.indexed)
          _Press(
            semantics: 'Play ${t['title']}',
            onTap: () => playHere(t, results, i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 46,
                    child: TrackArtwork(t, radius: 8),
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
                          style: AppType.bodyStrong,
                        ),
                        Row(
                          children: [
                            playBadge(t),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                t['artist'],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.caption.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _len(t['seconds']),
                    style: AppType.numeric.copyWith(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    return [
      const SizedBox(height: 8),
      if (wide)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [_heading('Top result'), topCard],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              flex: 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [_heading('Songs'), songList],
              ),
            ),
          ],
        )
      else ...[
        _heading('Top result'),
        topCard,
        _heading('Songs'),
        songList,
      ],
      if (online) artistPanel(artist, results),
      if (online)
        feedShelf(
          'Popular from $artist',
          feed('artist-top:${clean(artist)}', () => artistTopSongs(artist)),
          subtitle: 'Their most played songs',
          ranked: true,
        ),
      if (online)
        feedShelf(
          'Latest from $artist',
          feed(
            'artist-new:${clean(artist)}:$region',
            () => artistLatestSongs(artist, cc: region),
          ),
          subtitle: 'Newest releases first',
        ),
      if (online)
        feedShelf(
          'Albums',
          feed(
            'albums:${clean(artist)}',
            () => appleAlbums(artist, cc: region),
          ),
        ),
    ];
  }

  Widget _heading(String t) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 10),
    child: Text(
      t,
      style: AppType.titleLarge.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -.4,
      ),
    ),
  );

  /// Photo, fans and biography of the artist behind the top result.
  Widget artistPanel(String name, List<Data> results) => FutureBuilder<Data>(
    future: artistCache.putIfAbsent(
      clean(name),
      () =>
          artistInfo(name)
              .catchError((Object _) => <String, dynamic>{'name': name}),
    ),
    builder: (context, snap) {
      final info = snap.data;
      if (info == null || (info['bio'] == null && info['image'] == null)) {
        return const SizedBox.shrink();
      }
      final scheme = Theme.of(context).colorScheme;
      final wide = MediaQuery.sizeOf(context).width >= 760;
      final image = Uri.tryParse('${info['image'] ?? ''}');
      final photo = Container(
        width: wide ? 150 : 96,
        height: wide ? 150 : 96,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheme.onSurface.withValues(alpha: .08),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .4),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
          image: image != null && image.scheme == 'https'
              ? DecorationImage(
                  image: NetworkImage('$image'),
                  fit: BoxFit.cover,
                )
              : null,
        ),
      );
      final fans = info['fans'] is num
          ? '${_compact(info['fans'] as num)} fans on Deezer'
          : null;
      final byArtist = results
          .where((t) => clean(mainArtist('${t['artist']}')) == clean(name))
          .toList();
      return Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Glass(
          radius: AppRadius.sheet,
          tint: AppPalette.smoke,
          opacity: .45,
          clear: true,
          padding: EdgeInsets.all(wide ? 22 : 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              photo,
              SizedBox(width: wide ? 22 : 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Artist',
                      style: AppType.caption.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      info['name'],
                      style: AppType.display.copyWith(
                        fontSize: wide ? 34 : 26,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                      ),
                    ),
                    Text(
                      [?info['about'], ?fans].join(' · '),
                      style: AppType.body.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (info['bio'] != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        info['bio'],
                        maxLines: wide ? 5 : 4,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body.copyWith(height: 1.45),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (byArtist.isNotEmpty)
                          FilledButton.icon(
                            onPressed: () =>
                                playHere(byArtist.first, byArtist, 0),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: Text('Play ${info['name']}'),
                          ),
                        OutlinedButton.icon(
                          onPressed: () => dig(name),
                          icon: const Icon(
                            Icons.travel_explore_rounded,
                            size: 18,
                          ),
                          label: const Text('More songs'),
                        ),
                        if (info['wiki'] != null)
                          TextButton(
                            onPressed: () => open(Uri.parse(info['wiki'])),
                            child: const Text('Read on Wikipedia'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  String _compact(num n) => n >= 1e6
      ? '${(n / 1e6).toStringAsFixed(n >= 1e7 ? 0 : 1)}M'
      : n >= 1e3
      ? '${(n / 1e3).toStringAsFixed(0)}K'
      : '$n';

  // ───────────────────────── Library list ─────────────────────────

  /// Column titles above a numbered song list, as on a playlist page.
  Widget listHeader(bool wide) {
    final style = AppType.caption.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: .1),
          ),
        ),
      ),
      child: Row(
        children: [
          SizedBox(width: 32, child: Text('#', style: style)),
          const SizedBox(width: 50),
          Expanded(flex: 5, child: Text('Title', style: style)),
          if (wide) Expanded(flex: 3, child: Text('Album', style: style)),
          SizedBox(
            width: 56,
            child: Align(
              alignment: Alignment.centerRight,
              child: Icon(Icons.schedule_rounded, size: 16, color: style.color),
            ),
          ),
          const SizedBox(width: 136),
        ],
      ),
    );
  }

  /// Big numbers and your most played artists at the top of Taste.
  Widget tasteHero(bool wide) {
    final scheme = Theme.of(context).colorScheme;
    final counts = <String, int>{};
    for (final t in a.history.values) {
      final name = mainArtist('${t['artist']}');
      if (name.isEmpty) continue;
      counts[name] = (counts[name] ?? 0) + 1;
    }
    final top =
        (counts.entries.toList()..sort((x, y) => y.value.compareTo(x.value)))
            .take(6)
            .toList();
    final liked = a.votes.values.where((v) => v['like'] == true).length;
    Widget stat(String value, String label, IconData icon) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.sheet),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: .08),
              Colors.white.withValues(alpha: .02),
            ],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: .09)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: AppPalette.brandOrange),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: AppType.display.copyWith(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                ),
              ),
            ),
            Text(
              label,
              style: AppType.caption.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              stat('${a.history.length}', 'Songs heard', Icons.history_rounded),
              const SizedBox(width: 10),
              stat('$liked', 'Liked', Icons.favorite_rounded),
              const SizedBox(width: 10),
              stat(
                '${counts.length}',
                'Artists',
                Icons.mic_external_on_rounded,
              ),
            ],
          ),
          if (top.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('Your top artists', style: AppType.title),
            const SizedBox(height: 12),
            SizedBox(
              height: 128,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: top.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, i) {
                  final e = top[i];
                  final sample = a.history.values.firstWhere(
                    (t) => mainArtist('${t['artist']}') == e.key,
                  );
                  return _Press(
                    radius: 60,
                    semantics: 'Search ${e.key}',
                    onTap: () {
                      search.text = e.key;
                      _visit(5);
                      liveSearch(e.key);
                      redraw(() {});
                    },
                    child: SizedBox(
                      width: 92,
                      child: Column(
                        children: [
                          SizedBox.square(
                            dimension: 80,
                            child: ClipOval(
                              child: TrackArtwork(sample, radius: 40),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            e.key,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodyStrong,
                          ),
                          Text(
                            '${e.value} plays',
                            style: AppType.caption.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Every way to bring listening in, as one grid of tiles.
  Widget sourcesGrid(bool wide) {
    final scheme = Theme.of(context).colorScheme;
    final tiles = [
      (
        Icons.graphic_eq_rounded,
        const Color(0xff1db954),
        spotifyLinked ? 'Spotify · synced' : 'Spotify',
        spotifyLinked
            ? 'Top, recent and liked songs sync automatically'
            : 'Connect your account, or import a streaming history JSON',
        spotifyLinked ? () => refreshData() : () => task(connectSpotify),
      ),
      (
        Icons.smart_display_rounded,
        const Color(0xffff3d3d),
        googleLinked ? 'YouTube · synced' : 'YouTube & YouTube Music',
        googleLinked
            ? 'Liked music and playlists sync automatically'
            : 'Sign in with Google, or import a Takeout watch history',
        busy
            ? null
            : googleLinked
            ? () => refreshData()
            : () => task(connectGoogle),
      ),
      (
        Icons.public_rounded,
        const Color(0xff4f8cff),
        'Chrome or Edge',
        'Music sites from a copy of your browser history',
        busy ? null : browser,
      ),
      (
        Icons.radio_rounded,
        const Color(0xffeb743b),
        'ListenBrainz',
        'Your public listens by username',
        busy ? null : importListenBrainz,
      ),
      (
        Icons.folder_open_rounded,
        const Color(0xffa78bfa),
        foundExports.isEmpty
            ? 'Files on this PC'
            : '${foundExports.length} exports found',
        foundExports.isEmpty
            ? 'Look in Downloads, Documents and Desktop'
            : 'Ready to import from this PC',
        foundExports.isEmpty
            ? () => task(() async {
                await scanExports();
                if (foundExports.isEmpty) {
                  message('No history exports found on this PC.');
                }
              })
            : importFound,
      ),
      (
        Icons.library_add_rounded,
        AppPalette.brandOrange,
        'Audio files',
        'Add songs from this device to the DJ',
        () {
          go(4);
          studio.currentState?.files();
        },
      ),
    ];
    final columns = wide ? 3 : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Bring your music in',
          style: AppType.display.copyWith(
            fontSize: 30,
            fontWeight: FontWeight.w900,
            letterSpacing: -1,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${a.history.length} songs heard · ${a.votes.length} ratings · everything stays on this device',
          style: AppType.body.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, box) {
            final w = (box.maxWidth - 12 * (columns - 1)) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final (icon, color, title, body, onTap) in tiles)
                  SizedBox(
                    width: w,
                    child: _Press(
                      radius: AppRadius.sheet,
                      semantics: title,
                      onTap: onTap,
                      child: Ink(
                        height: 132,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.sheet),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              color.withValues(alpha: .22),
                              color.withValues(alpha: .04),
                            ],
                          ),
                          border: Border.all(
                            color: color.withValues(alpha: .3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(icon, size: 20, color: Colors.black),
                            ),
                            const Spacer(),
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.bodyStrong.copyWith(fontSize: 16),
                            ),
                            Text(
                              body,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.caption.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  /// The Ask box: a glass command bar with ideas you can tap.
  Future<String?> askBox() async {
    final input = TextEditingController();
    final onDevice = aiReady && (db?.get('model') ?? 'Rules') == 'On device';
    const ideas = [
      'Play something for a rainy night',
      'Songs like the one playing',
      'Start a party mix',
      'Music to help me focus',
      'What is my music taste?',
      'Show the lyrics',
    ];
    final result = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: Colors.black.withValues(alpha: .45),
      transitionDuration: _ms(context, 220),
      transitionBuilder: (context, anim, _, child) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, -.04),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
      pageBuilder: (c, _, _) {
        final scheme = Theme.of(c).colorScheme;
        return SafeArea(
          child: Align(
            alignment: const Alignment(0, -.55),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Material(
                  type: MaterialType.transparency,
                  child: Glass(
                    radius: AppRadius.sheet,
                    tint: AppPalette.smoke,
                    opacity: .86,
                    clear: true,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.auto_awesome_rounded,
                              color: AppPalette.brandOrange,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Ask $musicName',
                              style: AppType.title.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: Colors.white.withValues(alpha: .08),
                              ),
                              child: Text(
                                onDevice
                                    ? 'On-device AI'
                                    : (db?.get('model') ?? 'Rules') == 'Cloud'
                                    ? 'Cloud'
                                    : 'Keywords',
                                style: AppType.caption,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: input,
                          autofocus: true,
                          style: AppType.title,
                          decoration: InputDecoration(
                            hintText: 'Play, find, explain, start a mix…',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: IconButton(
                              tooltip: 'Ask',
                              onPressed: () => Navigator.pop(c, input.text),
                              icon: const Icon(
                                Icons.arrow_upward_rounded,
                                color: AppPalette.brandOrange,
                              ),
                            ),
                          ),
                          onSubmitted: (v) => Navigator.pop(c, v),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final idea in ideas)
                              ActionChip(
                                label: Text(idea),
                                onPressed: () => Navigator.pop(c, idea),
                              ),
                          ],
                        ),
                        if (!aiReady) ...[
                          const SizedBox(height: 14),
                          Text(
                            'Tip: turn on On-device AI in Connections so this understands what you mean, not just keywords.',
                            style: AppType.caption.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    input.dispose();
    return result?.trim();
  }
}
