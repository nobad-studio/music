part of 'main.dart';

extension _Shell on _HomeState {
  void go(int v) {
    redraw(() {
      page = v;
      search.clear();
    });
  }

  Widget hero(bool wide) => ValueListenableBuilder<int>(
    valueListenable: playback,
    builder: (context, _, _) {
      final current = studio.currentState?.now;
      final colors = Theme.of(context).colorScheme;
      final pitch = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'LISTENING ROOM',
            style: TextStyle(
              color: colors.primary,
              letterSpacing: 2.2,
              fontWeight: FontWeight.w800,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            a.history.isEmpty && a.votes.isEmpty
                ? 'Find your next listen'
                : 'Made for your rotation',
            style: TextStyle(
              fontSize: wide ? 44 : 31,
              height: 1.04,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.5,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Explore the catalog or bring your own listening history.',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 15),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: busy ? null : () => catalogDialog(),
                icon: const Icon(Icons.search_rounded),
                label: const Text('Search catalog'),
              ),
              TextButton.icon(
                onPressed: busy ? null : importFiles,
                icon: const Icon(Icons.file_upload_outlined),
                label: const Text('Import history'),
              ),
            ],
          ),
        ],
      );
      final cover = current != null && artworkProvider(current) != null
          ? AspectRatio(
              aspectRatio: 1,
              child: TrackArtwork(current, radius: 12),
            )
          : null;
      return DecoratedBox(
        key: const ValueKey('discover-editorial'),
        decoration: BoxDecoration(
          color: colors.surfaceContainer,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: EdgeInsets.all(wide ? 27 : 18),
          child: LayoutBuilder(
            builder: (context, box) {
              if (cover == null) return pitch;
              if (box.maxWidth >= 500) {
                return Row(
                  children: [
                    Expanded(child: pitch),
                    const SizedBox(width: 22),
                    SizedBox(width: 170, child: cover),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 260),
                    child: cover,
                  ),
                  const SizedBox(height: 18),
                  pitch,
                ],
              );
            },
          ),
        ),
      );
    },
  );

  Widget section(String title, Widget action) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 9),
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
      ('Discover', Icons.explore_outlined, 0),
      ('Library', Icons.library_music_outlined, 1),
      ('Studio', Icons.graphic_eq, 4),
      ('Agent', Icons.auto_awesome_outlined, 2),
      ('Sources', Icons.hub_outlined, 3),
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
            duration: const Duration(milliseconds: 220),
            height: 48,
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
      width: collapsed ? 76 : 205,
      child: Glass(
        radius: 25,
        opacity: .032,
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
                  for (final t in items.take(3))
                    item(t.$2, t.$1, () => go(t.$3), selected: t.$3 == page),
                  if (!collapsed) label('WORKSPACE') else const Divider(),
                  for (final t in items.skip(3))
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
            item(Icons.key_rounded, 'Connections', setup),
            item(Icons.brightness_6_outlined, 'Appearance', widget.theme),
          ],
        ),
      ),
    );
  }

  Widget header(bool wide) {
    final title = [
      'Discover',
      'Library',
      'Taste & insights',
      'Sources',
      'Studio',
    ][page];
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          if (!wide) ...[const BrandMark(width: 46), const SizedBox(width: 8)],
          if (wide || page > 1)
            Expanded(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1,
                ),
              ),
            ),
          if (page <= 1)
            Flexible(
              flex: wide ? 2 : 1,
              fit: FlexFit.tight,
              child: Glass(
                radius: 25,
                opacity: .065,
                blur: 8,
                child: SizedBox(
                  height: 48,
                  child: TextField(
                    controller: search,
                    onChanged: (_) => redraw(() {}),
                    onSubmitted: (q) {
                      if (q.trim().isNotEmpty) dig(q);
                    },
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: wide
                          ? 'Search library and catalog'
                          : 'Search music',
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
            tint: const Color(0xffb795ff),
            opacity: .13,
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
            IconButton(
              tooltip: 'API setup',
              onPressed: setup,
              icon: const Icon(Icons.key, size: 20),
            ),
        ],
      ),
    );
  }

  Widget shell(List<Widget> top, List<Data> visible, bool wide) {
    final size = MediaQuery.sizeOf(context),
        right = size.width >= 1150 && page != 4,
        compact = size.width < 1100;
    final content = IndexedStack(
      index: page == 4 ? 1 : 0,
      children: [
        ListView.builder(
          key: ValueKey(page),
          padding: const EdgeInsets.only(bottom: 22),
          itemCount: top.length + (page <= 1 ? visible.length : 0),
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
                    wide ? 16 : 14,
                    wide ? 17 : 10,
                    wide ? 16 : 14,
                    wide ? 14 : 0,
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (wide) ...[
                              sidebar(compact),
                              const SizedBox(width: 22),
                            ],
                            Expanded(
                              child: Column(
                                children: [
                                  header(wide),
                                  if (busy) const LinearProgressIndicator(),
                                  Expanded(child: content),
                                ],
                              ),
                            ),
                            if (right) ...[
                              const SizedBox(width: 22),
                              SizedBox(
                                width: (size.width * .24).clamp(275.0, 340.0),
                                child: SingleChildScrollView(
                                  child: ValueListenableBuilder(
                                    valueListenable: playback,
                                    builder: (_, value, child) => NowDeck(
                                      studio.currentState,
                                      () => go(4),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (wide) const SizedBox(height: 10),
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
