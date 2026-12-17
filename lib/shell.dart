part of 'main.dart';

extension _Shell on _HomeState {
  void go(int v) {
    redraw(() {
      page = v;
      sidebarPlaylist = null;
      search.clear();
    });
  }

  Widget browseStart() {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      key: const ValueKey('browse-start'),
      padding: const EdgeInsets.only(top: 5, bottom: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          TextButton.icon(
            onPressed: busy ? null : () => go(5),
            icon: const Icon(Icons.search_rounded, size: 17),
            label: const Text('Search catalog'),
            style: TextButton.styleFrom(foregroundColor: scheme.onSurface),
          ),
          TextButton.icon(
            onPressed: busy ? null : importFiles,
            icon: const Icon(Icons.file_upload_outlined, size: 17),
            label: const Text('Import history'),
            style: TextButton.styleFrom(
              foregroundColor: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget quickPlay(List<Data> tracks) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= 650
          ? 3
          : box.maxWidth >= 340
          ? 2
          : 1;
      final width = (box.maxWidth - (columns - 1) * 8) / columns;
      return Wrap(
        key: const ValueKey('quick-play'),
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final track in tracks)
            SizedBox(
              width: width,
              child: Material(
                color: AppPalette.darkSurface1,
                borderRadius: BorderRadius.circular(8),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  minTileHeight: 56,
                  leading: SizedBox.square(
                    dimension: 40,
                    child: TrackArtwork(track, radius: 6),
                  ),
                  title: Text(
                    track['title'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    track['artist'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.play_arrow_rounded, size: 20),
                  onTap: () => studio.currentState?.play(track),
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget browseShelf(List<Data> results, bool wide) {
    final tracks = results
        .where((t) => artworkProvider(t) != null)
        .take(6)
        .toList();
    if (tracks.isEmpty) return const SizedBox.shrink();
    final side = wide ? 144.0 : 140.0;
    return SizedBox(
      key: const ValueKey('artwork-shelf'),
      height: side + MediaQuery.textScalerOf(context).scale(18) + 8,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: tracks.length,
        separatorBuilder: (_, _) => const SizedBox(width: 11),
        itemBuilder: (context, index) {
          final track = tracks[index];
          return SizedBox(
            width: side,
            child: InkWell(
              onTap: () => redraw(() {
                page = 5;
                search.text = track['title'].toString();
              }),
              borderRadius: BorderRadius.circular(7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox.square(
                    dimension: side,
                    child: TrackArtwork(track, radius: 7),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    track['title'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget section(String title, Widget action) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              letterSpacing: -.7,
            ),
          ),
        ),
        action,
      ],
    ),
  );
  Widget sidebar(bool collapsed) {
    final items = [
      ('Home', Icons.home_outlined, 0),
      ('Search', Icons.search_rounded, 5),
      ('Your Library', Icons.library_music_outlined, 1),
      ('Studio', Icons.graphic_eq, 4),
      ('Agent', Icons.auto_awesome_outlined, 2),
    ];
    Widget label(String s) => Padding(
      padding: const EdgeInsets.fromLTRB(13, 18, 0, 8),
      child: Text(
        s,
        style: TextStyle(
          color: shade(context, .51),
          fontWeight: FontWeight.bold,
          fontSize: 10,
          letterSpacing: 1.5,
        ),
      ),
    );
    Widget item(
      IconData icon,
      String title,
      VoidCallback fn, {
      bool selected = false,
      Widget? leading,
    }) => Tooltip(
      message: collapsed ? title : '',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: InkWell(
          key: ValueKey('nav-$title'),
          borderRadius: BorderRadius.circular(15),
          onTap: fn,
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : AppMotion.interaction,
            height: 42,
            padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: selected ? shade(context, .15) : Colors.transparent,
              ),
              color: selected ? shade(context, .13) : Colors.transparent,
            ),
            child: Row(
              mainAxisAlignment: collapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                leading ??
                    Icon(
                      icon,
                      size: 20,
                      color: selected
                          ? Theme.of(context).colorScheme.primary
                          : shade(context, .72),
                    ),
                if (!collapsed) ...[
                  const SizedBox(width: 13),
                  Expanded(
                    child: Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: shade(context, selected ? 1 : .8),
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return SizedBox(
      width: collapsed ? 72 : 240,
      child: Glass(
        radius: 12,
        blur: AppGlass.blur,
        padding: const EdgeInsets.fromLTRB(10, 18, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                BrandMark(width: collapsed ? 46 : 52),
                if (!collapsed) ...[
                  const SizedBox(width: 9),
                  const Flexible(
                    child: Text(
                      musicName,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 18),
            Expanded(
              child: ListView(
                children: [
                  if (!collapsed) label('BROWSE'),
                  for (final t in items.take(4))
                    item(t.$2, t.$1, () => go(t.$3), selected: t.$3 == page),
                  if (!collapsed) label('WORKSPACE') else const Divider(),
                  for (final t in items.skip(4))
                    item(t.$2, t.$1, () => go(t.$3), selected: t.$3 == page),
                  if (!collapsed) label('YOUR MUSIC') else const Divider(),
                  item(
                    Icons.favorite_border_rounded,
                    'Liked songs',
                    () {
                      filter = 0;
                      go(1);
                    },
                    leading: const Icon(
                      Icons.favorite_rounded,
                      color: Color(0xffeba4ca),
                      size: 19,
                    ),
                  ),
                  if (!collapsed)
                    for (final name in (db?.playlistNames() ?? <String>[]).take(
                      6,
                    ))
                      item(
                        Icons.playlist_play_rounded,
                        name,
                        () => redraw(() {
                          page = 1;
                          sidebarPlaylist = name;
                          search.clear();
                        }),
                        selected: page == 1 && sidebarPlaylist == name,
                      ),
                  item(Icons.add_circle_outline_rounded, 'Add audio', () {
                    go(4);
                    studio.currentState?.files();
                  }),
                  item(
                    Icons.file_download_outlined,
                    'Import history',
                    importFiles,
                  ),
                ],
              ),
            ),
            const Divider(height: 18),
            item(
              Icons.hub_outlined,
              'Connections',
              () => go(3),
              selected: page == 3,
            ),
            item(Icons.settings_outlined, 'Settings', openSettings),
          ],
        ),
      ),
    );
  }

  Widget header(bool wide) {
    final title = [
      'Home',
      'Your Library',
      'Taste & insights',
      'Connections',
      'Studio',
      'Search',
    ][page];
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          if (!wide) ...[const BrandMark(width: 34), const SizedBox(width: 8)],
          if (wide || page != 5)
            Expanded(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1,
                ),
              ),
            ),
          if (page == 5 || (wide && page == 1) || (wide && page == 0))
            Flexible(
              flex: wide ? 2 : 1,
              fit: FlexFit.tight,
              child: Glass(
                radius: 10,
                opacity: .04,
                blur: 0,
                child: SizedBox(
                  height: 42,
                  child: TextField(
                    key: const ValueKey('music-search-field'),
                    controller: search,
                    focusNode: searchFocus,
                    onTap: page == 0 ? openSearch : null,
                    onChanged: (_) => redraw(() {}),
                    onSubmitted: (q) {
                      if (q.trim().isNotEmpty) dig(q);
                    },
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: wide ? 'Search music (Ctrl+K)' : 'Search music',
                      hintStyle: TextStyle(color: shade(context, .6)),
                      contentPadding: const EdgeInsets.only(top: 10),
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: () => redraw(search.clear),
                              icon: const Icon(Icons.close, size: 17),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(width: 10),
          Glass(
            radius: 40,
            blur: 0,
            opacity: .035,
            child: !wide
                ? IconButton(
                    tooltip: 'Ask $musicName',
                    onPressed: busy ? null : conductor,
                    icon: const Icon(Icons.auto_awesome_rounded, size: 19),
                  )
                : TextButton.icon(
                    onPressed: busy ? null : conductor,
                    style: TextButton.styleFrom(
                      foregroundColor: shade(context, .95),
                      minimumSize: const Size(0, 42),
                    ),
                    icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                    label: const Text(
                      'Ask $musicName',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
          ),
          if (!wide)
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (value) {
                if (value == 'Agent') {
                  go(2);
                }
                if (value == 'Connections') go(3);
                if (value == 'Settings') openSettings();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'Agent', child: Text('Agent')),
                PopupMenuItem(value: 'Connections', child: Text('Connections')),
                PopupMenuItem(value: 'Settings', child: Text('Settings')),
              ],
            ),
        ],
      ),
    );
  }

  Widget shell(List<Widget> top, List<Data> visible, bool wide) {
    final size = MediaQuery.sizeOf(context),
        right = size.width >= 1100 && page != 4 && showInspector,
        compact = size.width < 1100;
    final content = IndexedStack(
      index: page == 4 ? 1 : 0,
      children: [
        ListView.builder(
          key: ValueKey(page),
          padding: const EdgeInsets.only(bottom: 22),
          itemCount:
              top.length +
              (page <= 1 || page == 5 ? visible.length : 0) +
              (page == 0 && search.text.isEmpty && a.web.isEmpty ? 1 : 0),
          itemBuilder: (_, i) {
            if (i < top.length) return top[i];
            final trackIndex = i - top.length;
            return trackIndex < visible.length
                ? track(visible[trackIndex], wide)
                : radioPanel();
          },
        ),
        Studio(db, rate, a, playback, () => go(0), key: studio),
      ],
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            openSearch,
        const SingleActivator(LogicalKeyboardKey.mediaPlayPause): () =>
            studio.currentState?.toggle(),
        const SingleActivator(LogicalKeyboardKey.mediaTrackNext): () =>
            studio.currentState?.skip(),
        const SingleActivator(LogicalKeyboardKey.mediaTrackPrevious): () =>
            studio.currentState?.previous(),
        const SingleActivator(LogicalKeyboardKey.space, control: true): () =>
            studio.currentState?.toggle(),
        const SingleActivator(
          LogicalKeyboardKey.arrowRight,
          control: true,
        ): () =>
            studio.currentState?.skip(),
        const SingleActivator(
          LogicalKeyboardKey.arrowLeft,
          control: true,
        ): () =>
            studio.currentState?.previous(),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              ValueListenableBuilder(
                valueListenable: playback,
                builder: (_, v, child) => Atmosphere(
                  studio.currentState?.selection == null
                      ? 0
                      : artOf(studio.currentState!.selection!),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 12 : 10,
                    wide ? 9 : 4,
                    wide ? 12 : 10,
                    wide ? 8 : 0,
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (wide) ...[
                              sidebar(compact),
                              const SizedBox(width: 14),
                            ],
                            Expanded(
                              child: Column(
                                children: [
                                  if (size.width >= 1100)
                                    Row(
                                      children: [
                                        Expanded(child: header(wide)),
                                        IconButton(
                                          tooltip: showInspector
                                              ? 'Hide now playing panel'
                                              : 'Show now playing panel',
                                          isSelected: showInspector,
                                          onPressed: () => redraw(
                                            () =>
                                                showInspector = !showInspector,
                                          ),
                                          icon: const Icon(
                                            Icons.view_sidebar_outlined,
                                          ),
                                        ),
                                      ],
                                    )
                                  else
                                    header(wide),
                                  if (busy) const LinearProgressIndicator(),
                                  Expanded(child: content),
                                ],
                              ),
                            ),
                            if (right)
                              ValueListenableBuilder(
                                valueListenable: playback,
                                builder: (_, _, _) {
                                  final player = studio.currentState;
                                  if (player?.now == null) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(left: 14),
                                    child: SizedBox(
                                      width: 320,
                                      child: SingleChildScrollView(
                                        child: Column(
                                          children: [
                                            NowDeck(player, player!.openPlayer),
                                            Wrap(
                                              children: [
                                                TextButton(
                                                  onPressed: () => player
                                                      .openPlayer(lyrics: true),
                                                  child: const Text('Lyrics'),
                                                ),
                                                TextButton(
                                                  onPressed: () => message(
                                                    player.now?['why'] ?? 'No recommendation reason is saved for this track.',
                                                  ),
                                                  child: const Text(
                                                    'Why this track?',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                      if (wide) const SizedBox(height: 5),
                      mini(desktop: wide),
                      if (!wide)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: ValueListenableBuilder(
                            valueListenable: playback,
                            builder: (context, _, _) {
                              final track = studio.currentState?.selection;
                              final index = track == null ? -1 : artOf(track);
                              return MusicPhoneNav(
                                selectedPage: page,
                                onSelect: go,
                                trackAccent:
                                    widget.material == MusicMaterial.tinted &&
                                        index >= 0 &&
                                        index < tints.length
                                    ? tints[index]
                                    : null,
                                frostedOnly: FrostedMode.of(context),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
