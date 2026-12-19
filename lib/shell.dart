part of 'main.dart';

extension _Shell on _HomeState {
  void go(int v) {
    redraw(() {
      _visit(v);
      search.clear();
    });
  }

  /// Records the page being left so Back can return to it.
  void _visit(int v) {
    if (v == page) return;
    backPages.add(page);
    if (backPages.length > 50) backPages.removeAt(0);
    forwardPages.clear();
    page = v;
  }

  void goBack() {
    if (backPages.isEmpty) return;
    redraw(() {
      forwardPages.add(page);
      page = backPages.removeLast();
    });
  }

  void goForward() {
    if (forwardPages.isEmpty) return;
    redraw(() {
      backPages.add(page);
      page = forwardPages.removeLast();
    });
  }

  /// Opens the Search page, keeping any text typed so far.
  void openSearch() {
    redraw(() => _visit(5));
    searchFocus.requestFocus();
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

  Widget groupLabel(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 12, 0, 10),
    child: Text(
      text,
      style: AppType.title.copyWith(
        fontSize: 15,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget settingsPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      groupLabel('Playback'),
      if (YouTubeBox.supported)
        panel(
          'Full songs',
          'Songs you don\'t own play in full with YouTube\'s own player inside the app. Off plays 30-second previews instead.',
          [
            Switch(
              value: db?.get('fullSongs') != 'false',
              onChanged: (v) => redraw(() => db?.put('fullSongs', '$v')),
            ),
          ],
        ),
      if (NowPlayingWatch.supported)
        panel(
          'Listening elsewhere',
          'Songs that play for 30 seconds in Chrome, Edge, Brave, Firefox or music apps like Spotify are added to your history on this PC.',
          [
            Switch(
              value: db?.get('browserListen') != 'false',
              onChanged: (v) => redraw(() {
                db?.put('browserListen', '$v');
                v ? browserWatch.start() : browserWatch.stop();
              }),
            ),
          ],
        ),
      groupLabel('Look & feel'),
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
      groupLabel('System'),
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
      Text(
        'Connect only what you use. Keys stay in this device\'s secure store.',
        style: AppType.body.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      spotifyCard(),
      youtubeAccountCard(),
      aiCard(),
      const SizedBox(height: 18),
      Text('Keys', style: AppType.title),
      keyRow(
        'youtube',
        Icons.smart_display_rounded,
        'Plays full songs from YouTube inside the app',
      ),
      keyRow('lastfm', Icons.hub_rounded, 'Similar artists in Smart dig'),
      keyRow(
        'llm',
        Icons.cloud_rounded,
        'Optional cloud assistant instead of the on-device model',
      ),
      keyRow('gateway', Icons.sync_rounded, 'Sync with your own gateway'),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: busy ? null : openStreamingLink,
          icon: const Icon(Icons.link_rounded, size: 18),
          label: const Text('Play a streaming link'),
        ),
      ),
      const SizedBox(height: 18),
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
    final list = ListView.builder(
      key: ValueKey(page),
      padding: EdgeInsets.fromLTRB(
        wide ? 28 : 0,
        wide ? 4 : 0,
        wide ? 28 : 0,
        wide ? 24 : 105,
      ),
      itemCount: top.length + (page <= 1 || page == 5 ? visible.length : 0),
      itemBuilder: (_, i) => i < top.length
          ? top[i]
          : page == 1 && wide
          ? track(visible[i - top.length], wide, i - top.length, visible)
          : track(visible[i - top.length], wide),
    );
    final content = IndexedStack(
      index: page == 4 ? 1 : 0,
      children: [
        // Pages cross-fade and rise slightly when you switch.
        AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, .015),
                end: Offset.zero,
              ).animate(anim),
              child: child,
            ),
          ),
          child: list,
        ),
        Studio(db, rate, a, playback, () => go(0), key: studio),
      ],
    );
    final showNow = !compact && nowPanel && page != 4;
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
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): goBack,
        const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true):
            goForward,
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
        // Mouse side buttons move back and forward, as in a browser.
        child: Listener(
          onPointerDown: (e) {
            if (e.buttons & kBackMouseButton != 0) goBack();
            if (e.buttons & kForwardMouseButton != 0) goForward();
          },
          child: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                aura(),
                SafeArea(
                  child: wide
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                          child: Column(
                            children: [
                              Expanded(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    islandSidebar(
                                      size.width < 900 || sidebarRail,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Glass(
                                        radius: AppRadius.island,
                                        tint: AppPalette.smoke,
                                        clear: true,
                                        opacity: .38,
                                        child: Column(
                                          children: [
                                            Padding(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                    20,
                                                    6,
                                                    12,
                                                    0,
                                                  ),
                                              child: islandHeader(),
                                            ),
                                            if (busy)
                                              const LinearProgressIndicator(
                                                minHeight: 2,
                                              ),
                                            Expanded(child: content),
                                          ],
                                        ),
                                      ),
                                    ),
                                    // The Now playing island slides in from the right.
                                    AnimatedSize(
                                      duration:
                                          MediaQuery.disableAnimationsOf(
                                            context,
                                          )
                                          ? Duration.zero
                                          : const Duration(milliseconds: 320),
                                      curve: Curves.easeOutCubic,
                                      child: showNow
                                          ? Padding(
                                              padding: const EdgeInsets.only(
                                                left: 8,
                                              ),
                                              child: SizedBox(
                                                width: 320,
                                                child: nowIsland(),
                                              ),
                                            )
                                          : const SizedBox(height: 0),
                                    ),
                                  ],
                                ),
                              ),
                              // DJ already shows the full player.
                              if (page != 4)
                                dock()
                              else
                                const SizedBox(height: 8),
                            ],
                          ),
                        )
                      : Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Column(
                            children: [
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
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
                              ),
                              if (page != 4)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: mini(wide),
                                ),
                              if (!wide)
                                Padding(
                                  padding: EdgeInsets.only(
                                    left: 12,
                                    right: 12,
                                    top: 4,
                                    bottom:
                                        MediaQuery.paddingOf(context).bottom > 0
                                        ? 0
                                        : 8,
                                  ),
                                  child: ValueListenableBuilder(
                                    valueListenable: playback,
                                    builder: (context, _, _) {
                                      final track =
                                          studio.currentState?.selection;
                                      final index = track == null
                                          ? -1
                                          : artOf(track);
                                      return MusicPhoneNav(
                                        selectedPage: page,
                                        onSelect: go,
                                        onSearch: openSearch,
                                        trackAccent:
                                            index >= 0 && index < tints.length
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
                if (ytVideo != null && !showNow)
                  Positioned(
                    right: 20,
                    bottom: wide ? 112 : 150,
                    child: youTubeCard(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
