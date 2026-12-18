part of 'main.dart';

extension _Shell on _HomeState {
  void go(int v) {
    redraw(() {
      page = v;
      search.clear();
    });
  }

  /// Opens the Search page, keeping any text typed so far.
  void openSearch() {
    redraw(() => page = 5);
    searchFocus.requestFocus();
  }

  /// One compact row of next actions when Home has nothing to show yet.
  Widget browseStart() {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      key: const ValueKey('browse-start'),
      padding: const EdgeInsets.only(top: AppSpacing.x1, bottom: AppSpacing.x1),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          spacing: AppSpacing.x2,
          children: [
            FilledButton.icon(
              onPressed: busy ? null : openSearch,
              icon: const Icon(Icons.search_rounded, size: 18),
              label: const Text('Find music'),
            ),
            OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () {
                      go(4);
                      studio.currentState?.files();
                    },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add audio'),
            ),
            TextButton.icon(
              onPressed: busy ? null : importFiles,
              icon: const Icon(Icons.file_upload_outlined, size: 18),
              label: const Text('Import history'),
              style: TextButton.styleFrom(foregroundColor: scheme.onSurface),
            ),
          ],
        ),
      ),
    );
  }

  Widget section(String title, Widget action) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Row(
      children: [
        Expanded(child: Text(title, style: AppType.title)),
        action,
      ],
    ),
  );

  Widget settingsPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      panel(
        'Appearance & accessibility',
        'NOBAD Music stays dark. Choose the surface treatment; high contrast and reduced motion follow your system settings.',
        [
          for (final mode in AppMaterialMode.values)
            ChoiceChip(
              label: Text(
                '${mode.name[0].toUpperCase()}${mode.name.substring(1)}',
              ),
              selected: appMaterialMode.value == mode,
              onSelected: (selected) {
                if (!selected) return;
                appMaterialMode.value = mode;
                db?.put('surfaceMode', mode.name);
                redraw(() {});
              },
            ),
        ],
      ),
      panel(
        'Playback & lyrics',
        studio.currentState?.selection == null
            ? 'Start playback to adjust the current track’s lyric timing.'
            : 'Current lyric offset: ${studio.currentState!.offset} ms.',
        [
          OutlinedButton(
            onPressed: studio.currentState?.selection == null
                ? null
                : () => studio.currentState?.setLyricsOffset(
                    studio.currentState!.offset - 50,
                  ),
            child: const Text('−50 ms'),
          ),
          OutlinedButton(
            onPressed: studio.currentState?.selection == null
                ? null
                : () => studio.currentState?.setLyricsOffset(
                    studio.currentState!.offset + 50,
                  ),
            child: const Text('+50 ms'),
          ),
        ],
      ),
      if (Platform.isWindows)
        panel(
          'Windows behavior',
          'Use the supported tray and global shortcut controls. Closing the main window exits; Quit remains available in the tray menu.',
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
      if (Platform.isAndroid)
        panel(
          'Android media',
          AndroidAudio.instance == null
              ? 'Background media controls are unavailable on this build.'
              : 'Keep playback controls in the notification. Car library browsing is optional.',
          [
            if (db != null && AndroidAudio.instance != null)
              FilterChip(
                label: const Text('Allow car library browsing'),
                selected: db!.get('carLibrary') == 'true',
                onSelected: (value) =>
                    redraw(() => db!.put('carLibrary', value.toString())),
              ),
          ],
        ),
      panel('About & help', 'NOBAD Music · Windows and Android.', [
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const ComponentGallery()),
          ),
          icon: const Icon(Icons.widgets_outlined),
          label: const Text('Component gallery'),
        ),
      ]),
    ],
  );

  Widget connectionsPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      panel(
        'Audio output',
        'Playback uses the default output selected by Windows or Android. In-app device selection is unavailable in this build.',
        [const Chip(label: Text('Unavailable'))],
      ),
      panel(
        'Connected services',
        '${saved.length} credentials saved on this device. Configure only services you choose; credentials stay in the platform secure store.',
        [
          FilledButton.icon(
            onPressed: setup,
            icon: const Icon(Icons.key_rounded),
            label: const Text('Manage API keys'),
          ),
          OutlinedButton(
            onPressed: busy ? null : openStreamingLink,
            child: const Text('Play a streaming link'),
          ),
        ],
      ),
      panel(
        'API providers',
        profile.isEmpty
            ? 'Spotify profile unverified. Provider requests use only the credentials you configure.'
            : 'Spotify profile · $profile',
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
        'Sync status',
        db == null
            ? 'Sync is unavailable until the local library has opened.'
            : 'Gateway Sync status and controls are shown below.',
        const [],
      ),
      if (db != null)
        GatewayPanel(
          db!,
          () => studio.currentState,
          onRatingsChanged: () {
            final refreshed = db!.load();
            redraw(
              () => a.votes
                ..clear()
                ..addAll(refreshed.votes),
            );
          },
        ),
    ],
  );

  Widget sidebar(bool collapsed) {
    final items = [
      ('Home', Icons.home_outlined, 0),
      ('Search', Icons.search_rounded, 5),
      ('Your Library', Icons.library_music_outlined, 1),
      ('DJ', Icons.graphic_eq, 4),
      ('Taste & insights', Icons.auto_awesome_outlined, 2),
      ('Sources', Icons.hub_outlined, 3),
    ];
    Widget label(String s) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 20, 0, 8),
      child: Text(
        s,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .45),
          fontWeight: FontWeight.w600,
          fontSize: 11,
          letterSpacing: .8,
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
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: InkWell(
          key: ValueKey('nav-$title'),
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: fn,
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : AppMotion.state,
            height: 36,
            padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.card),
              color: selected
                  ? Theme.of(context).colorScheme.surfaceContainerHighest
                  : Colors.transparent,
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
                          : Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: .65),
                    ),
                if (!collapsed) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: selected ? 1 : .72),
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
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
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border(
            right: BorderSide(
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: .08),
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: collapsed ? Alignment.center : Alignment.centerLeft,
              child: Padding(
                padding: EdgeInsets.fromLTRB(collapsed ? 0 : 10, 12, 0, 8),
                child: BrandMark(width: collapsed ? 48 : 150),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  if (!collapsed) label('BROWSE'),
                  for (final t in items)
                    item(
                      t.$2,
                      t.$1,
                      () => t.$3 == 5 ? openSearch() : go(t.$3),
                      selected: t.$3 == page,
                    ),
                  if (!collapsed) label('YOUR MUSIC') else const Divider(),
                  item(
                    Icons.favorite_border_rounded,
                    'Liked songs',
                    () {
                      filter = 0;
                      go(1);
                    },
                    leading: Icon(
                      Icons.favorite_rounded,
                      color: Theme.of(context).colorScheme.primary,
                      size: 19,
                    ),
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
            const Divider(height: 12, indent: 8, endIndent: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                children: [
                  item(
                    Icons.settings_outlined,
                    'Settings',
                    () => go(6),
                    selected: page == 6,
                  ),
                  item(
                    Icons.hub_outlined,
                    'Connections',
                    () => go(7),
                    selected: page == 7,
                  ),
                  item(
                    Icons.widgets_outlined,
                    'Component gallery',
                    () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ComponentGallery(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget header(bool wide) {
    final tabletHeader = MediaQuery.sizeOf(context).width < 900;
    final title = switch (page) {
      0 => 'Home',
      1 => 'Your Library',
      2 => 'Taste & insights',
      3 => 'Sources',
      4 => 'DJ',
      5 => 'Search',
      6 => 'Settings',
      7 => 'Connections',
      _ => 'Home',
    };
    return SizedBox(
      height: 64,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            if (tabletHeader) ...[
              const BrandMark(width: 70),
              const SizedBox(width: 8),
            ],
            if (!tabletHeader)
              Expanded(child: Text(title, style: AppType.title)),
            if (page <= 1 || page == 5)
              Flexible(
                flex: tabletHeader ? 1 : 2,
                fit: FlexFit.tight,
                child: Container(
                  height: 36,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: .1),
                    ),
                  ),
                  child: TextField(
                    key: const ValueKey('music-search-field'),
                    controller: search,
                    focusNode: searchFocus,
                    onChanged: (_) => redraw(() {
                      // Typing on Home is a search; Library keeps filtering.
                      if (page == 0 && search.text.isNotEmpty) page = 5;
                    }),
                    onSubmitted: (q) {
                      if (q.trim().isNotEmpty) dig(q);
                    },
                    style: AppType.body,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: page == 1
                          ? 'Filter your library'
                          : tabletHeader
                          ? 'Search music'
                          : 'Search library and catalog',
                      hintStyle: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: .5),
                      ),
                      contentPadding: const EdgeInsets.only(top: 8),
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: () => redraw(search.clear),
                              icon: const Icon(Icons.close_rounded, size: 17),
                            ),
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 8),
            if (tabletHeader)
              IconButton(
                tooltip: 'Ask $musicName',
                onPressed: busy ? null : conductor,
                icon: const Icon(Icons.auto_awesome_rounded, size: 20),
              )
            else
              TextButton.icon(
                onPressed: busy ? null : conductor,
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.onSurface,
                  minimumSize: const Size(0, 36),
                ),
                icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                label: Text('Ask $musicName', style: AppType.bodyStrong),
              ),
            if (tabletHeader)
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (action) {
                  if (action == 'connections') go(7);
                  if (action == 'taste') go(2);
                  if (action == 'sources') go(3);
                  if (action == 'settings') go(6);
                  if (action == 'components') {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ComponentGallery(),
                      ),
                    );
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'taste',
                    child: Text('Taste & insights'),
                  ),
                  PopupMenuItem(value: 'sources', child: Text('Sources')),
                  PopupMenuItem(
                    value: 'connections',
                    child: Text('Connections'),
                  ),
                  PopupMenuItem(value: 'settings', child: Text('Settings')),
                  PopupMenuItem(
                    value: 'components',
                    child: Text('Component gallery'),
                  ),
                ],
                icon: const Icon(Icons.more_horiz_rounded),
              ),
          ],
        ),
      ),
    );
  }

  Widget shell(List<Widget> top, List<Data> visible, bool wide) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < 1100;
    final content = IndexedStack(
      index: page == 4 ? 1 : 0,
      children: [
        ListView.builder(
          key: ValueKey(page),
          padding: const EdgeInsets.only(bottom: 105),
          itemCount: top.length + (page <= 1 || page == 5 ? visible.length : 0),
          itemBuilder: (_, i) =>
              i < top.length ? top[i] : track(visible[i - top.length], wide),
        ),
        Studio(db, rate, a, playback, () => go(0), key: studio),
      ],
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.mediaPlayPause): () =>
            studio.currentState?.toggle(),
        const SingleActivator(LogicalKeyboardKey.mediaTrackNext): () =>
            studio.currentState?.skip(),
        const SingleActivator(LogicalKeyboardKey.mediaTrackPrevious): () =>
            studio.currentState?.previous(),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            openSearch,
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
                  padding: EdgeInsets.only(top: wide ? 8 : 4),
                  child: Column(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: wide ? 24 : 12,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (wide) ...[
                                sidebar(compact),
                                const SizedBox(width: 20),
                              ],
                              Expanded(
                                child: Column(
                                  children: [
                                    header(wide),
                                    if (busy)
                                      const LinearProgressIndicator(
                                        minHeight: 2,
                                      ),
                                    Expanded(child: content),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // DJ already shows the full player; keep the bar elsewhere.
                      if (page != 4)
                        // The transport spans the window, per the design spec.
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: wide ? 8 : 12,
                          ),
                          child: mini(wide),
                        ),
                      if (!wide)
                        Padding(
                          padding: EdgeInsets.only(
                            left: 12,
                            right: 12,
                            top: 4,
                            bottom: MediaQuery.paddingOf(context).bottom > 0
                                ? 0
                                : 8,
                          ),
                          child: ValueListenableBuilder(
                            valueListenable: playback,
                            builder: (context, _, _) {
                              final track = studio.currentState?.selection;
                              final index = track == null ? -1 : artOf(track);
                              return MusicPhoneNav(
                                selectedPage: page,
                                onSelect: go,
                                onSearch: openSearch,
                                trackAccent: index >= 0 && index < tints.length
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
