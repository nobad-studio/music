part of 'main.dart';

extension _Suggest on _HomeState {
  /// Library matches first (instant), then online songs after a short pause.
  Future<Iterable<Data>> suggestions(TextEditingValue value) async {
    final raw = value.text.trim();
    final q = clean(raw);
    // Search shows full live results on its own page; the drop-down is for
    // jumping to a song while you filter your library.
    if (q.length < 2 || page != 1) return const [];
    final mine = <String, Data>{
      for (final t in [
        ...?studio.currentState?.songs,
        ...a.votes.values.where((v) => v['like'] == true),
        ...a.history.values,
      ])
        if (clean('${t['artist']} ${t['title']}').contains(q)) id(t): t,
    }.values.take(5).toList();
    final query = <Data>[
      {'kind': 'query', 'title': raw, 'artist': ''},
    ];
    if (!online) return [...query, ...mine];
    final ticket = ++suggestTicket;
    await Future<void>.delayed(const Duration(milliseconds: 260));
    if (ticket != suggestTicket) return [...query, ...mine];
    List<Data> web = const [];
    try {
      web = await appleSearch(raw, limit: 7, cc: region);
    } catch (_) {}
    if (ticket != suggestTicket) return [...query, ...mine];
    final seen = mine.map(id).toSet();
    return [
      ...query,
      ...mine,
      ...web.where((t) => seen.add(id(t))).take(7 - mine.length.clamp(0, 5)),
    ];
  }

  Widget withSuggestions(Widget field) => RawAutocomplete<Data>(
    textEditingController: search,
    focusNode: searchFocus,
    displayStringForOption: (t) =>
        t['kind'] == 'query' ? t['title'] : '${t['artist']} ${t['title']}',
    optionsBuilder: suggestions,
    onSelected: (t) {
      if (t['kind'] == 'query') {
        dig(t['title']);
      } else {
        playHere(t);
      }
      searchFocus.unfocus();
    },
    fieldViewBuilder: (_, _, _, _) => field,
    optionsViewBuilder: (context, onSelected, options) {
      final scheme = Theme.of(context).colorScheme;
      final list = options.toList();
      return Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560, maxHeight: 560),
            // The list drops in with a short fade and slide.
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: _ms(context, 180),
              curve: Curves.easeOutCubic,
              builder: (context, v, child) => Opacity(
                opacity: v,
                child: Transform.translate(
                  offset: Offset(0, -6 * (1 - v)),
                  child: child,
                ),
              ),
              child: Material(
                color: Color.alphaBlend(
                  AppPalette.smoke.withValues(alpha: .96),
                  Colors.black,
                ),
                elevation: 12,
                shadowColor: Colors.black,
                borderRadius: BorderRadius.circular(AppRadius.card),
                clipBehavior: Clip.antiAlias,
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  shrinkWrap: true,
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final t = list[i];
                    final highlighted =
                        AutocompleteHighlightedOption.of(context) == i;
                    final query = t['kind'] == 'query';
                    final mine =
                        t['path'] is String ||
                        a.votes.containsKey(id(t)) ||
                        a.history.containsKey(id(t));
                    return InkWell(
                      onTap: () => onSelected(t),
                      child: Container(
                        color: highlighted
                            ? scheme.onSurface.withValues(alpha: .08)
                            : null,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            SizedBox.square(
                              dimension: 52,
                              child: query
                                  ? Icon(
                                      Icons.search_rounded,
                                      color: scheme.onSurfaceVariant,
                                    )
                                  : TrackArtwork(t, radius: 8),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    query
                                        ? 'Search for "${t['title']}"'
                                        : t['title'],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.bodyStrong,
                                  ),
                                  if (!query)
                                    Text(
                                      [
                                        'Song',
                                        t['artist'],
                                        if (mine) 'In your library',
                                      ].join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.caption.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (!query)
                              Icon(
                                Icons.play_circle_fill_rounded,
                                color: highlighted
                                    ? AppPalette.brandOrange
                                    : scheme.onSurfaceVariant,
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
