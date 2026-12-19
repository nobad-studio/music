part of 'main.dart';

/// "Smoked glass islands over a living aura": the NOBAD Music shell.
/// Sidebar, content, Now playing and the player dock float as separate
/// rounded glass islands over an ambient light taken from the album art.

String _clock(int ms) {
  final s = (ms / 1000).floor().clamp(0, 359999);
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

Duration _ms(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: ms);

/// Gives a tap a small squish so the press is felt before the result.
class _Press extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final String? semantics;
  const _Press({
    required this.child,
    this.onTap,
    this.radius = AppRadius.tile,
    this.semantics,
  });
  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool down = false;
  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: down ? .965 : 1,
    duration: _ms(context, 120),
    curve: Curves.easeOut,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(widget.radius),
        onTap: widget.onTap,
        onHighlightChanged: (v) => setState(() => down = v),
        child: Semantics(
          button: widget.onTap != null,
          label: widget.semantics,
          child: widget.child,
        ),
      ),
    ),
  );
}

/// A heart that pops when it becomes liked.
class _LikeButton extends StatelessWidget {
  final bool liked;
  final VoidCallback? onPressed;
  final double size;
  const _LikeButton({required this.liked, this.onPressed, this.size = 22});
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: liked ? 'Unlike song' : 'Like song',
    onPressed: onPressed,
    icon: TweenAnimationBuilder<double>(
      key: ValueKey(liked),
      tween: Tween(begin: liked ? .6 : 1, end: 1),
      duration: _ms(context, 360),
      curve: Curves.elasticOut,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Icon(
        liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        size: size,
        color: liked
            ? AppPalette.brandOrange
            : Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

/// The orange play disc; the icon morphs between play and pause.
class _PlayDisc extends StatelessWidget {
  final bool playing;
  final VoidCallback? onPressed;
  final double size;
  const _PlayDisc({required this.playing, this.onPressed, this.size = 44});
  @override
  Widget build(BuildContext context) => Tooltip(
    message: playing ? 'Pause' : 'Play',
    child: Semantics(
      button: true,
      label: playing ? 'Pause' : 'Play',
      child: Material(
        color: AppPalette.brandOrange,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox.square(
            dimension: size,
            child: AnimatedSwitcher(
              duration: _ms(context, 180),
              transitionBuilder: (child, anim) => ScaleTransition(
                scale: anim,
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                key: ValueKey(playing),
                size: size * .55,
                color: AppPalette.darkNeutral[1],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Fades and lifts children in once, in order. Used for Home's first view.
class _Reveal extends StatelessWidget {
  final int order;
  final Widget child;
  const _Reveal(this.order, this.child);
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + 70 * order),
      curve: Interval(
        order * .1 > .6 ? .6 : order * .1,
        1,
        curve: Curves.easeOutCubic,
      ),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

extension _Islands on _HomeState {
  bool get _desktop => MediaQuery.sizeOf(context).width >= 1100;
  bool get _playing => studio.currentState?.deck?.state.playing == true;
  bool _liked(Data t) => a.votes[id(t)]?['like'] == true;

  void showNowTab(int tab) {
    if (_desktop) {
      redraw(() {
        nowPanel = true;
        nowTab = tab;
      });
    } else if (tab == 1) {
      studio.currentState?.openPlayer(lyrics: true);
    } else {
      studio.currentState?.showQueue();
      go(4);
    }
  }

  Widget aura() => ValueListenableBuilder(
    valueListenable: playback,
    builder: (_, _, _) => Aura(studio.currentState?.selection),
  );

  // ───────────────────────── Sidebar island ─────────────────────────

  Widget islandSidebar(bool rail) {
    final scheme = Theme.of(context).colorScheme;
    Widget label(String s, {Widget? action}) => rail
        ? const SizedBox(height: AppSpacing.x3)
        : Padding(
            padding: const EdgeInsets.fromLTRB(12, 18, 4, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s,
                    style: AppType.caption.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ?action,
              ],
            ),
          );
    Widget item(
      String title,
      IconData icon,
      VoidCallback onTap, {
      bool selected = false,
      Widget? leading,
      String? subtitle,
    }) {
      final fg = selected ? scheme.onSurface : scheme.onSurfaceVariant;
      return Tooltip(
        message: rail ? title : '',
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: InkWell(
            key: ValueKey('nav-$title'),
            borderRadius: BorderRadius.circular(AppRadius.tile),
            onTap: onTap,
            child: AnimatedContainer(
              duration: _ms(context, 220),
              curve: Curves.easeOutCubic,
              height: subtitle == null || rail ? 44 : 52,
              padding: EdgeInsets.symmetric(horizontal: rail ? 0 : 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.tile),
                // The current page glows softly in brand orange.
                gradient: selected
                    ? LinearGradient(
                        colors: [
                          AppPalette.brandOrange.withValues(alpha: .22),
                          scheme.onSurface.withValues(alpha: .05),
                        ],
                      )
                    : null,
                border: Border.all(
                  color: selected
                      ? AppPalette.brandOrange.withValues(alpha: .25)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                mainAxisAlignment: rail
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  // The orange pill grows in to mark the current page.
                  if (!rail)
                    AnimatedContainer(
                      duration: _ms(context, 260),
                      curve: Curves.easeOutBack,
                      width: 3,
                      height: selected ? 18 : 0,
                      margin: const EdgeInsets.only(right: 9),
                      decoration: BoxDecoration(
                        color: AppPalette.brandOrange,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  leading ??
                      Icon(
                        icon,
                        size: 20,
                        color: selected ? AppPalette.brandOrange : fg,
                      ),
                  if (!rail) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.body.copyWith(
                              color: selected ? scheme.onSurface : fg,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.caption.copyWith(
                                fontSize: 11.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget tileIcon(Widget child, Color color) => Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.artwork),
      ),
      child: child,
    );
    final playlists = db?.playlistNames() ?? const <String>[];
    final likedCount = a.votes.values.where((v) => v['like'] == true).length;
    return AnimatedContainer(
      duration: _ms(context, 280),
      curve: Curves.easeOutCubic,
      width: rail ? 76 : 260,
      child: Glass(
        radius: AppRadius.island,
        tint: AppPalette.smoke,
        clear: true,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(rail ? 0 : 8, 14, 0, 6),
              child: Flex(
                direction: rail ? Axis.vertical : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                children: [
                  BrandMark(width: rail ? 36 : 140),
                  if (!rail) const Spacer(),
                  IconButton(
                    tooltip: sidebarRail
                        ? 'Expand sidebar'
                        : 'Collapse sidebar',
                    onPressed: MediaQuery.sizeOf(context).width < 900
                        ? null
                        : () => redraw(() {
                            sidebarRail = !sidebarRail;
                            db?.put('sidebarRail', '$sidebarRail');
                          }),
                    icon: Icon(
                      rail
                          ? Icons.keyboard_double_arrow_right_rounded
                          : Icons.keyboard_double_arrow_left_rounded,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  label('Browse'),
                  for (final (t, i, p) in [
                    ('Home', Icons.home_rounded, 0),
                    ('Search', Icons.search_rounded, 5),
                    ('Discover', Icons.explore_rounded, 8),
                    ('Your Library', Icons.library_music_rounded, 1),
                    ('DJ', Icons.graphic_eq_rounded, 4),
                  ])
                    item(
                      t,
                      i,
                      () => p == 5 ? openSearch() : go(p),
                      selected: page == p,
                    ),
                  label(
                    'Your Library',
                    action: IconButton(
                      tooltip: 'New playlist',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => go(1),
                      icon: const Icon(Icons.add_rounded, size: 18),
                    ),
                  ),
                  item(
                    'Liked songs',
                    Icons.favorite_rounded,
                    () {
                      filter = 0;
                      go(1);
                    },
                    subtitle: 'Playlist · $likedCount songs',
                    selected: page == 1 && filter == 0,
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.artwork),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [AppPalette.brandOrange, Color(0xff4a1f5c)],
                        ),
                      ),
                      child: const Icon(
                        Icons.favorite_rounded,
                        size: 17,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  for (final name in playlists.take(rail ? 3 : 8))
                    item(
                      name,
                      Icons.queue_music_rounded,
                      () => go(1),
                      subtitle: 'Playlist · ${db!.playlist(name).length} songs',
                      leading: SizedBox.square(
                        dimension: 36,
                        child: db!.playlist(name).isEmpty
                            ? tileIcon(
                                Icon(
                                  Icons.queue_music_rounded,
                                  size: 16,
                                  color: scheme.onSurfaceVariant,
                                ),
                                scheme.onSurface.withValues(alpha: .08),
                              )
                            : TrackArtwork(
                                db!.playlist(name).first,
                                radius: AppRadius.artwork,
                              ),
                      ),
                    ),
                  label('Explore'),
                  item(
                    'Taste & insights',
                    Icons.auto_awesome_rounded,
                    () => go(2),
                    selected: page == 2,
                  ),
                  item(
                    'Sources',
                    Icons.hub_rounded,
                    () => go(3),
                    selected: page == 3,
                  ),
                  item(
                    'Sound & effects',
                    Icons.equalizer_rounded,
                    () => studio.currentState?.soundControls(),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.onSurface.withValues(alpha: .08)),
            const SizedBox(height: 6),
            item(
              'Settings',
              Icons.tune_rounded,
              () => go(6),
              selected: page == 6,
            ),
            item(
              'Connections',
              Icons.cable_rounded,
              () => go(7),
              selected: page == 7,
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  // ───────────────────────── Header ─────────────────────────

  Widget _navArrow(IconData icon, String tip, VoidCallback? onTap) => Tooltip(
    message: tip,
    child: Material(
      color: Colors.black.withValues(alpha: onTap == null ? .25 : .5),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(
          dimension: 34,
          child: Icon(
            icon,
            size: 24,
            color: AppPalette.bone.withValues(alpha: onTap == null ? .35 : 1),
          ),
        ),
      ),
    ),
  );

  Widget islandHeader() {
    final width = MediaQuery.sizeOf(context).width;
    final phone = width < 600, narrow = width < 900;
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 60,
      child: Row(
        children: [
          if (phone) ...[
            const BrandMark(width: 34),
            const SizedBox(width: AppSpacing.x2),
          ] else ...[
            _navArrow(
              Icons.chevron_left_rounded,
              'Go back',
              backPages.isEmpty ? null : goBack,
            ),
            const SizedBox(width: 6),
            _navArrow(
              Icons.chevron_right_rounded,
              'Go forward',
              forwardPages.isEmpty ? null : goForward,
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: AnimatedContainer(
                duration: _ms(context, 220),
                height: 48,
                decoration: BoxDecoration(
                  color: searchFocus.hasFocus
                      ? Colors.black.withValues(alpha: .55)
                      : scheme.onSurface.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(AppRadius.round),
                  // Focus lights the pill with a soft orange glow.
                  boxShadow: searchFocus.hasFocus
                      ? [
                          BoxShadow(
                            color: AppPalette.brandOrange.withValues(
                              alpha: .28,
                            ),
                            blurRadius: 22,
                            spreadRadius: 1,
                          ),
                        ]
                      : const [],
                  border: Border.all(
                    color: searchFocus.hasFocus
                        ? AppPalette.brandOrange.withValues(alpha: .7)
                        : scheme.onSurface.withValues(alpha: .08),
                  ),
                ),
                child: withSuggestions(
                  TextField(
                    key: const ValueKey('music-search-field'),
                    controller: search,
                    focusNode: searchFocus,
                    onTap: () => redraw(() {}),
                    onTapOutside: (_) => redraw(searchFocus.unfocus),
                    onChanged: (text) {
                      redraw(() {
                        // Typing anywhere but Library is a search.
                        if (page != 1 && page != 5 && text.isNotEmpty) {
                          _visit(5);
                        }
                      });
                      if (page == 5) liveSearch(text);
                    },
                    onSubmitted: (q) {
                      if (q.trim().isNotEmpty) dig(q);
                    },
                    style: AppType.body,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      hintText: page == 1
                          ? 'Filter your library'
                          : 'Search music',
                      contentPadding: const EdgeInsets.only(top: 14),
                      hintStyle: AppType.body.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      prefixIcon: AnimatedSwitcher(
                        duration: _ms(context, 200),
                        child: Icon(
                          Icons.search_rounded,
                          key: ValueKey(searchFocus.hasFocus),
                          size: 22,
                          color: searchFocus.hasFocus
                              ? AppPalette.brandOrange
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                      suffixIcon: search.text.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear search',
                              onPressed: () => redraw(search.clear),
                              icon: const Icon(Icons.close_rounded, size: 17),
                            )
                          : phone
                          ? null
                          : Padding(
                              padding: const EdgeInsets.all(9),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: scheme.onSurface.withValues(
                                      alpha: .14,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  'Ctrl K',
                                  style: AppType.caption.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(width: AppSpacing.x2),
          if (online && MediaQuery.sizeOf(context).width >= 1000)
            regionButton(compact: true),
          IconButton(
            tooltip: 'Refresh music data (F5)',
            onPressed: busy ? null : refreshData,
            icon: const Icon(Icons.refresh_rounded),
          ),
          if (!narrow)
            TextButton.icon(
              onPressed: busy ? null : conductor,
              style: TextButton.styleFrom(foregroundColor: scheme.onSurface),
              icon: const Icon(
                Icons.auto_awesome_rounded,
                size: 17,
                color: AppPalette.brandOrange,
              ),
              label: Text('Ask $musicName', style: AppType.bodyStrong),
            )
          else
            IconButton(
              tooltip: 'Ask $musicName',
              onPressed: busy ? null : conductor,
              icon: const Icon(Icons.auto_awesome_rounded, size: 20),
            ),
          if (_desktop)
            IconButton(
              tooltip: nowPanel ? 'Hide now playing' : 'Show now playing',
              isSelected: nowPanel,
              onPressed: () => redraw(() => nowPanel = !nowPanel),
              icon: const Icon(Icons.view_sidebar_outlined),
              selectedIcon: const Icon(
                Icons.view_sidebar_rounded,
                color: AppPalette.brandOrange,
              ),
            ),
          if (narrow)
            PopupMenuButton<int>(
              tooltip: 'More',
              onSelected: go,
              itemBuilder: (context) => const [
                PopupMenuItem(value: 2, child: Text('Taste & insights')),
                PopupMenuItem(value: 3, child: Text('Sources')),
                PopupMenuItem(value: 7, child: Text('Connections')),
                PopupMenuItem(value: 6, child: Text('Settings')),
              ],
              icon: const Icon(Icons.more_horiz_rounded),
            ),
        ],
      ),
    );
  }

  // ───────────────────────── Home ─────────────────────────

  String get greeting {
    final h = DateTime.now().hour;
    if (h < 5) return 'Still up?';
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  List<Data> recentTracks(List<Data> local) {
    final byId = {
      for (final t in local) id(t): t,
      for (final t in a.history.values) id(t): t,
    };
    final ids =
        db?.db
            .select(
              "SELECT track_id, max(timestamp) AS last_play FROM events WHERE source <> 'synth' AND action = 'played30' GROUP BY track_id ORDER BY last_play DESC LIMIT 24",
            )
            .map((r) => r['track_id'])
            .toList() ??
        const [];
    return [
      for (final k in ids)
        if (byId[k] != null) byId[k]!,
    ];
  }

  List<Widget> homeTop(bool wide) {
    final s = studio.currentState;
    final local = s?.songs ?? const <Data>[];
    final liked = a.votes.values
        .where((v) => v['like'] == true)
        .toList()
        .reversed
        .toList();
    final recent = recentTracks(local);
    final picks = <String, Data>{
      for (final t in [...recent, ...liked, ...local]) id(t): t,
    }.values.take(6).toList();
    final scheme = Theme.of(context).colorScheme;
    const filters = ['For you', 'Recently played', 'Liked', 'On this device'];
    final chosen = switch (homeFilter) {
      1 => recent,
      2 => liked,
      3 => local,
      _ => const <Data>[],
    };
    return [
      _Reveal(
        0,
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.x2),
          child: Text(
            greeting,
            style: AppType.display.copyWith(
              fontSize: wide ? 40 : 32,
              height: 1.1,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.4,
            ),
          ),
        ),
      ),
      _Reveal(
        1,
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 14),
          child: Text(
            'Pick up where you left off, or find something new.',
            style: AppType.body.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ),
      _Reveal(
        2,
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: AppSpacing.x2,
            children: [
              for (var i = 0; i < filters.length; i++)
                ChoiceChip(
                  label: Text(filters[i]),
                  selected: homeFilter == i,
                  showCheckmark: false,
                  onSelected: (_) => redraw(() => homeFilter = i),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.x4),
      if (homeFilter == 0) ...[
        _Reveal(
          3,
          // The hero follows the player, so it updates on every track change.
          ListenableBuilder(
            listenable: Listenable.merge([playback, ytClock]),
            builder: (_, _) => nowHero(wide),
          ),
        ),
        if (foundExports.isNotEmpty) exportsBanner(),
        if (picks.isNotEmpty) _Reveal(4, quickPicks(picks)),
        if (online && !spotifyLinked)
          spotifyCard(
            pitch: 'Make Home yours: your top tracks and liked songs shape every mix here.',
          ),
        if (online) songRiver(),
        ...youtubeShelves(),
        ...discoverShelves(),
        // With listening history the card offers a personal Smart dig.
        if (a.plan().isNotEmpty) hero(wide),
        if (local.isNotEmpty) recordShelf('On this device', local, local: true),
        if (liked.isNotEmpty) recordShelf('Liked songs', liked),
        stationShelf(wide),
      ] else
        AnimatedSwitcher(
          duration: _ms(context, 260),
          child: KeyedSubtree(
            key: ValueKey(homeFilter),
            child: chosen.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Text(
                      switch (homeFilter) {
                        1 =>
                          'Nothing played yet. Plays count after 30 seconds.',
                        2 => 'No liked songs yet. Tap the heart on any track.',
                        _ => 'No files yet. Add audio to play music from this device.',
                      },
                      style: AppType.body.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : cardGrid(chosen),
          ),
        ),
    ];
  }

  Widget nowHero(bool wide) {
    final s = studio.currentState;
    // YouTube and loading tracks win over the music player's selection, so
    // the card shows what is really playing.
    final yt = ytTrack != null && ytVideo != null;
    final pending = loadingTrack;
    final t = pending ?? (yt ? ytTrack : s?.selection);
    final playing = yt ? ytPlaying : _playing;
    final started = yt || s?.now != null;
    final scheme = Theme.of(context).colorScheme;
    final art = t == null ? null : artworkProvider(t);
    final height = wide ? 232.0 : 260.0;
    final Widget backdrop = art != null
        ? AnimatedSwitcher(
            duration: _ms(context, 600),
            child: ImageFiltered(
              key: ValueKey(id(t!)),
              imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: Image(
                image: art,
                fit: BoxFit.cover,
                width: double.infinity,
                height: height,
              ),
            ),
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppPalette.brandOrange.withValues(alpha: .55),
                  const Color(0xff4a1f5c).withValues(alpha: .55),
                  AppPalette.smoke,
                ],
              ),
            ),
          );
    final copy = t == null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Your music starts here',
                style: AppType.display.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Play files from this PC, import your listening history, or search the catalog.',
                style: AppType.body.copyWith(
                  color: AppPalette.bone.withValues(alpha: .8),
                ),
              ),
              const SizedBox(height: 18),
              SingleChildScrollView(
                key: const ValueKey('browse-start'),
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
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Bars(active: playing, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    pending != null
                        ? 'Loading…'
                        : !started
                        ? 'Ready to play'
                        : playing
                        ? 'Now playing'
                        : 'Continue listening',
                    style: AppType.caption.copyWith(
                      color: AppPalette.bone.withValues(alpha: .85),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              AnimatedSwitcher(
                duration: _ms(context, 320),
                child: Text(
                  t['title'],
                  key: ValueKey(id(t)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.display.copyWith(
                    fontSize: wide ? 36 : 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.2,
                    height: 1.08,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                t['artist'],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.titleSmall.copyWith(
                  color: AppPalette.bone.withValues(alpha: .78),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.x2,
                children: [
                  if (pending != null)
                    const SizedBox.square(
                      dimension: 52,
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(strokeWidth: 3),
                      ),
                    )
                  else
                    _PlayDisc(
                      playing: playing,
                      size: 52,
                      onPressed: () => yt
                          ? ytToggle()
                          : s?.now == null
                          ? playHere(t)
                          : s?.toggle(),
                    ),
                  _LikeButton(
                    liked: _liked(t),
                    onPressed: () => rate(t, !_liked(t)),
                  ),
                  IconButton(
                    tooltip: 'Lyrics',
                    onPressed: () => showNowTab(1),
                    icon: const Icon(Icons.lyrics_outlined),
                  ),
                  IconButton(
                    tooltip: 'Full screen player',
                    onPressed: () => s?.openPlayer(),
                    icon: const Icon(Icons.open_in_full_rounded),
                  ),
                ],
              ),
            ],
          );
    return Container(
      key: const ValueKey('home-hero'),
      constraints: BoxConstraints(minHeight: height),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        border: Border.all(color: Colors.white.withValues(alpha: .09)),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: backdrop),
          // Scrim keeps the copy readable over any artwork.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: .72),
                    Colors.black.withValues(alpha: .18),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(wide ? 28 : 20),
            child: Row(
              children: [
                Expanded(child: copy),
                if (wide && t != null) ...[
                  const SizedBox(width: 20),
                  AnimatedSwitcher(
                    duration: _ms(context, 500),
                    transitionBuilder: (child, anim) => ScaleTransition(
                      scale: Tween(begin: .9, end: 1.0).animate(
                        CurvedAnimation(
                          parent: anim,
                          curve: Curves.easeOutBack,
                        ),
                      ),
                      child: FadeTransition(opacity: anim, child: child),
                    ),
                    child: Container(
                      key: ValueKey(id(t)),
                      width: 168,
                      height: 168,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .45),
                            blurRadius: 30,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      child: TrackArtwork(t, radius: 20),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget quickPicks(List<Data> picks) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section('Quick picks', const SizedBox.shrink()),
        LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth >= 760 ? 3 : 2;
            final w = (box.maxWidth - 10 * (columns - 1)) / columns;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final t in picks)
                  SizedBox(
                    width: w,
                    child: _Press(
                      semantics: 'Play ${t['title']}',
                      onTap: () => playHere(t, picks, picks.indexOf(t)),
                      child: Ink(
                        height: 60,
                        decoration: BoxDecoration(
                          color: scheme.onSurface.withValues(alpha: .06),
                          borderRadius: BorderRadius.circular(AppRadius.tile),
                          border: Border.all(
                            color: scheme.onSurface.withValues(alpha: .06),
                          ),
                        ),
                        child: Row(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(6),
                              child: SizedBox.square(
                                dimension: 48,
                                child: TrackArtwork(
                                  t,
                                  radius: AppRadius.artwork,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t['title'],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.bodyStrong,
                                  ),
                                  Text(
                                    t['artist'],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.caption.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: ListenableBuilder(
                                listenable: Listenable.merge([
                                  playback,
                                  ytClock,
                                ]),
                                builder: (context, _) {
                                  final yt = ytTrack != null && ytVideo != null;
                                  final current = yt
                                      ? ytTrack
                                      : studio.currentState?.now;
                                  if (loadingTrack != null &&
                                      id(loadingTrack!) == id(t)) {
                                    return const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    );
                                  }
                                  return current != null && id(current) == id(t)
                                      ? Bars(
                                          active: yt ? ytPlaying : _playing,
                                          size: 18,
                                        )
                                      : Icon(
                                          Icons.play_arrow_rounded,
                                          color: scheme.onSurfaceVariant,
                                        );
                                },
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

  Widget cardGrid(List<Data> tracks) => LayoutBuilder(
    builder: (context, box) {
      final columns = (box.maxWidth / 170).floor().clamp(2, 6);
      final w = (box.maxWidth - 12 * (columns - 1)) / columns;
      final scheme = Theme.of(context).colorScheme;
      return Wrap(
        spacing: 12,
        runSpacing: 16,
        children: [
          for (final t in tracks.take(48))
            SizedBox(
              width: w,
              child: _Press(
                radius: AppRadius.card,
                semantics: 'Play ${t['title']}',
                onTap: () => playHere(t, tracks, tracks.indexOf(t)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: TrackArtwork(t, radius: AppRadius.card),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      t['title'],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodyStrong,
                    ),
                    Text(
                      t['artist'],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );

  // ───────────────────────── Now playing island ─────────────────────────

  Widget nowIsland() => ValueListenableBuilder(
    valueListenable: playback,
    builder: (context, _, _) {
      final s = studio.currentState;
      final t = s?.selection;
      final scheme = Theme.of(context).colorScheme;
      Widget body;
      if (ytTrack != null && ytVideo != null) {
        final y = ytTrack!;
        final next = s?.upcoming ?? const <Data>[];
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            ytPlayer(),
            const SizedBox(height: 14),
            Text(
              '${y['title']}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppType.title.copyWith(fontWeight: FontWeight.w800),
            ),
            Text(
              '${y['artist'] ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.body.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.smart_display_rounded,
                  size: 16,
                  color: Color(0xffff3d3d),
                ),
                const SizedBox(width: 6),
                Text(
                  'Full song · YouTube',
                  style: AppType.caption.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    final link = youtubeWatchUrl(ytVideo ?? '');
                    if (link != null) open(link);
                  },
                  child: const Text('Open on YouTube'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              spacing: 6,
              children: [
                for (final (i, label) in const [(0, 'Up next'), (1, 'Lyrics')])
                  ChoiceChip(
                    label: Text(label),
                    selected: (nowTab == 1 ? 1 : 0) == i,
                    showCheckmark: false,
                    onSelected: (_) => redraw(() => nowTab = i),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Expanded(
              child: nowTab == 1
                  ? _YtLyrics(
                      track: y,
                      clock: ytClock,
                      onSeek: (sec) => ytKey.currentState?.seek(sec),
                    )
                  : next.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Nothing queued.',
                        style: AppType.caption.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.only(top: 6),
                      children: [
                        for (final n in next.take(30))
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: SizedBox.square(
                              dimension: 36,
                              child: TrackArtwork(n, radius: 6),
                            ),
                            title: Text(
                              '${n['title']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${n['artist']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () {
                              s?.upcoming.remove(n);
                              playHere(n);
                            },
                          ),
                      ],
                    ),
            ),
          ],
        );
      } else if (s == null || t == null) {
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            Text('Nothing playing', style: AppType.title),
            const SizedBox(height: 6),
            Text(
              'Add audio or pick a track, and it will show here with its queue and lyrics.',
              style: AppType.body.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () {
                go(4);
                s?.files();
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add audio'),
            ),
          ],
        );
      } else {
        const tabs = ['Up next', 'Lyrics', 'About'];
        final queue = s.queue;
        final tab = switch (nowTab) {
          1 =>
            s.lines.isEmpty
                ? Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'No lyrics for this track yet.',
                          style: AppType.body.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => s.openPlayer(lyrics: true),
                          icon: const Icon(Icons.lyrics_outlined, size: 18),
                          label: const Text('Find or attach lyrics'),
                        ),
                      ],
                    ),
                  )
                : LyricsPane(s),
          2 => ListView(
            padding: const EdgeInsets.only(top: 12),
            children: [
              for (final (k, v) in [
                ('Album', t['album']),
                ('Year', t['year']),
                ('Genre', t['genre']),
                ('Tempo', t['bpm'] == null ? null : '${t['bpm']} BPM'),
                ('Key', t['key']),
                ('Length', s.duration > 0 ? _clock(s.duration) : null),
                ('Why this track', t['why']),
                (
                  'File',
                  t['path'] is String
                      ? (t['path'] as String).split(RegExp(r'[\\/]')).last
                      : null,
                ),
              ])
                if (v != null && '$v'.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          k,
                          style: AppType.caption.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        Text('$v', style: AppType.body),
                      ],
                    ),
                  ),
              TextButton.icon(
                onPressed: () => dig('${t['artist']}'),
                icon: const Icon(Icons.travel_explore_rounded, size: 18),
                label: const Text('More by this artist'),
              ),
            ],
          ),
          _ =>
            queue.isEmpty
                ? Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      'Nothing queued. Pick a track or start a radio from DJ.',
                      style: AppType.body.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(top: 8),
                    itemCount: queue.length,
                    itemBuilder: (context, i) {
                      final q = queue[i];
                      return _Press(
                        onTap: () => s.play(q),
                        semantics: 'Play ${q['title']}',
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 5,
                            horizontal: 4,
                          ),
                          child: Row(
                            children: [
                              SizedBox.square(
                                dimension: 42,
                                child: TrackArtwork(
                                  q,
                                  radius: AppRadius.artwork,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      q['title'],
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.bodyStrong,
                                    ),
                                    Text(
                                      q['artist'],
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.caption.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (q['seconds'] is num)
                                Text(
                                  _clock(
                                    ((q['seconds'] as num) * 1000).toInt(),
                                  ),
                                  style: AppType.numeric.copyWith(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
        };
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: AnimatedSwitcher(
                duration: _ms(context, 450),
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: ScaleTransition(
                    scale: Tween(begin: .96, end: 1.0).animate(anim),
                    child: child,
                  ),
                ),
                child: GestureDetector(
                  key: ValueKey(id(t)),
                  onTap: s.openPlayer,
                  child: TrackArtwork(t, radius: 20),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t['title'],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.titleLarge,
                      ),
                      Text(
                        t['artist'],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                _LikeButton(liked: _liked(t), onPressed: s.favorite),
              ],
            ),
            const SizedBox(height: 12),
            // Pill tabs; the orange underline slides to the chosen tab.
            LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth / tabs.length;
                return SizedBox(
                  height: 38,
                  child: Stack(
                    children: [
                      AnimatedPositioned(
                        duration: _ms(context, 260),
                        curve: Curves.easeOutCubic,
                        left: w * nowTab,
                        top: 0,
                        bottom: 0,
                        width: w,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: scheme.onSurface.withValues(alpha: .09),
                            borderRadius: BorderRadius.circular(
                              AppRadius.round,
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < tabs.length; i++)
                            Expanded(
                              child: Semantics(
                                selected: nowTab == i,
                                button: true,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.round,
                                  ),
                                  onTap: () => redraw(() => nowTab = i),
                                  child: Center(
                                    child: Text(
                                      tabs[i],
                                      style: AppType.bodyStrong.copyWith(
                                        fontSize: 13,
                                        color: nowTab == i
                                            ? scheme.onSurface
                                            : scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: _ms(context, 220),
                child: KeyedSubtree(key: ValueKey(nowTab), child: tab),
              ),
            ),
          ],
        );
      }
      return Glass(
        radius: AppRadius.island,
        tint: AppPalette.smoke,
        clear: true,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 52,
              child: Row(
                children: [
                  Bars(active: _playing, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Now playing', style: AppType.bodyStrong),
                  ),
                  IconButton(
                    tooltip: 'Hide now playing',
                    onPressed: () => redraw(() => nowPanel = false),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      );
    },
  );

  // ───────────────────────── Player dock ─────────────────────────

  Widget dock() => ListenableBuilder(
    listenable: Listenable.merge([playback, ytClock]),
    builder: (context, _) {
      final s = studio.currentState;
      final yt = ytTrack != null && ytVideo != null;
      final pending = loadingTrack;
      final t = pending ?? (yt ? ytTrack : s?.now);
      final width = MediaQuery.sizeOf(context).width;
      final roomy = width >= 900;
      final scheme = Theme.of(context).colorScheme;
      Widget shell(Widget child) => Padding(
        key: const ValueKey('desktop-transport'),
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        child: Glass(
          radius: AppRadius.dock,
          tint: AppPalette.smoke,
          clear: true,
          opacity: .7,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: child,
        ),
      );
      if (s == null || t == null) {
        return shell(
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.dock),
            onTap: page == 4 ? null : () => go(4),
            child: SizedBox(
              height: 56,
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withValues(alpha: .07),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.music_note_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('Nothing playing', style: AppType.bodyStrong),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Open DJ to add audio or pick a track',
                      maxLines: 1,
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
      }
      final clock = ytClock.value;
      final playing = yt ? ytPlaying : _playing;
      final position = yt ? (clock[0] * 1000).toInt() : s.position;
      final total = yt
          ? (clock[1] * 1000).toInt()
          : s.duration > 0
          ? s.duration
          : ((t['seconds'] ?? 0) * 1000).toInt();
      final progress = total > 0
          ? (position / total).clamp(0.0, 1.0).toDouble()
          : 0.0;
      final preview = !yt && previewOnly(t);
      final identity = Row(
        children: [
          GestureDetector(
            onTap: s.openPlayer,
            child: AnimatedSwitcher(
              duration: _ms(context, 350),
              child: SizedBox.square(
                key: ValueKey(id(t)),
                dimension: 52,
                child: TrackArtwork(t, radius: 12),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: InkWell(
              onTap: s.openPlayer,
              borderRadius: BorderRadius.circular(8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t['title'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodyStrong,
                  ),
                  Text(
                    t['artist'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.caption.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _LikeButton(
            liked: _liked(t),
            onPressed: yt ? () => rate(t, !_liked(t)) : s.favorite,
            size: 20,
          ),
        ],
      );
      final transport = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (roomy)
                IconButton(
                  tooltip: 'Shuffle',
                  isSelected: s.shuffle,
                  onPressed: () => redraw(s.toggleShuffle),
                  icon: const Icon(Icons.shuffle_rounded, size: 19),
                  selectedIcon: const Icon(
                    Icons.shuffle_rounded,
                    size: 19,
                    color: AppPalette.brandOrange,
                  ),
                ),
              IconButton(
                tooltip: 'Previous',
                onPressed: yt ? () => ytKey.currentState?.seek(0) : s.previous,
                icon: const Icon(Icons.skip_previous_rounded),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: pending != null
                    ? Tooltip(
                        message: 'Loading ${pending['title']}',
                        child: Container(
                          width: 40,
                          height: 40,
                          padding: const EdgeInsets.all(10),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppPalette.brandOrange,
                          ),
                          child: const CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.black,
                          ),
                        ),
                      )
                    : _PlayDisc(
                        playing: playing,
                        onPressed: yt ? ytToggle : s.toggle,
                        size: 40,
                      ),
              ),
              IconButton(
                tooltip: 'Next',
                onPressed: yt ? ytNext : s.skip,
                icon: const Icon(Icons.skip_next_rounded),
              ),
              if (roomy)
                IconButton(
                  tooltip: 'Repeat one',
                  isSelected: s.repeat,
                  onPressed: () => redraw(s.toggleRepeat),
                  icon: const Icon(Icons.repeat_one_rounded, size: 19),
                  selectedIcon: const Icon(
                    Icons.repeat_one_rounded,
                    size: 19,
                    color: AppPalette.brandOrange,
                  ),
                ),
            ],
          ),
          SizedBox(
            height: 18,
            child: Row(
              children: [
                Text(
                  _clock(position),
                  style: AppType.numeric.copyWith(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      activeTrackColor: AppPalette.brandOrange,
                      inactiveTrackColor: scheme.onSurface.withValues(
                        alpha: .16,
                      ),
                      thumbColor: AppPalette.bone,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 5,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 12,
                      ),
                    ),
                    child: Slider(
                      value: progress,
                      semanticFormatterCallback: (_) =>
                          '${_clock(position)} of ${_clock(total)}',
                      onChanged: yt ? ytSeekFraction : s.seekFraction,
                    ),
                  ),
                ),
                Text(
                  _clock(total),
                  style: AppType.numeric.copyWith(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
      final tools = Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (yt || t['stream'] != null || t['path'] is! String) ...[
            playBadge(t, compact: true),
            const SizedBox(width: 4),
          ],
          if (preview) ...[
            if (YouTubeBox.supported && t['ytBlocked'] != true)
              IconButton(
                tooltip: 'Play the full song with YouTube',
                onPressed: () => playYouTube(t),
                icon: const Icon(
                  Icons.smart_display_rounded,
                  size: 20,
                  color: Color(0xffff3d3d),
                ),
              ),
          ],
          IconButton(
            tooltip: 'Open lyrics',
            onPressed: () => showNowTab(1),
            icon: const Icon(Icons.lyrics_outlined, size: 20),
          ),
          IconButton(
            tooltip: 'Open queue',
            onPressed: () => showNowTab(0),
            icon: const Icon(Icons.queue_music_rounded, size: 20),
          ),
          if (roomy) ...[
            IconButton(
              tooltip: 'Mute or restore volume',
              onPressed: () => s.volume(s.gain > 0 ? 0 : 65),
              icon: Icon(
                s.gain == 0
                    ? Icons.volume_off_rounded
                    : s.gain < 40
                    ? Icons.volume_down_rounded
                    : Icons.volume_up_rounded,
                size: 20,
              ),
            ),
            SizedBox(
              width: 96,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  activeTrackColor: AppPalette.bone,
                  inactiveTrackColor: scheme.onSurface.withValues(alpha: .16),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 5,
                  ),
                ),
                child: Slider(
                  value: s.gain.clamp(0.0, 100.0),
                  max: 100,
                  semanticFormatterCallback: (v) => 'Volume ${v.round()}%',
                  onChanged: s.volume,
                ),
              ),
            ),
          ],
          IconButton(
            tooltip: 'Full screen player',
            onPressed: s.openPlayer,
            icon: const Icon(Icons.open_in_full_rounded, size: 19),
          ),
        ],
      );
      return Stack(
        children: [
          shell(
            SizedBox(
              height: 72,
              child: Row(
                children: [
                  Expanded(flex: 3, child: identity),
                  Expanded(flex: 4, child: transport),
                  Expanded(flex: 3, child: tools),
                ],
              ),
            ),
          ),
          // A thin orange line along the dock's top edge shows progress
          // at a glance, even from across the room.
          Positioned(
            left: 8 + AppRadius.dock,
            right: 8 + AppRadius.dock,
            top: 8,
            child: Align(
              alignment: Alignment.centerLeft,
              child: AnimatedFractionallySizedBox(
                duration: _ms(context, 250),
                widthFactor: progress,
                child: Container(
                  height: 2,
                  decoration: BoxDecoration(
                    color: AppPalette.brandOrange,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
