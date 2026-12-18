import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'design/tokens.dart';

/// Phone navigation for the existing page IDs, with search as a focused action.
class MusicPhoneNav extends StatelessWidget {
  const MusicPhoneNav({
    super.key,
    required this.selectedPage,
    required this.onSelect,
    this.trackAccent,
    this.frostedOnly = false,
    this.offline = false,
    this.searchSelected = false,
    this.onSearch,
  });

  final int selectedPage;
  final ValueChanged<int> onSelect;
  final Color? trackAccent;
  final bool frostedOnly;
  final bool offline;
  final bool searchSelected;
  final VoidCallback? onSearch;

  static const _items = [
    (
      key: '0',
      page: 0,
      label: 'Home',
      icon: Icons.home_outlined,
      active: Icons.home_rounded,
    ),
    (
      key: 'search',
      page: -1,
      label: 'Search',
      icon: Icons.search_rounded,
      active: Icons.search_rounded,
    ),
    (
      key: '1',
      page: 1,
      label: 'Library',
      icon: Icons.library_music_outlined,
      active: Icons.library_music,
    ),
    (
      key: '4',
      page: 4,
      label: 'DJ',
      icon: Icons.graphic_eq_rounded,
      active: Icons.graphic_eq_rounded,
    ),
  ];
  static const radius = BorderRadius.all(Radius.circular(12));

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final contrast = MediaQuery.highContrastOf(context);
    final flat = contrast || frostedOnly;
    final accent = colors.primary;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.interaction;
    final base = colors.surface;
    final fill = contrast ? base : base.withValues(alpha: .66);
    final body = Material(
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: colors.onSurface.withValues(alpha: contrast ? .7 : .1),
          ),
          color: fill,
        ),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (offline)
                Semantics(
                  liveRegion: true,
                  label: 'Offline. Your local library is still available.',
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.cloud_off_outlined,
                          size: 15,
                          color: colors.onSurface,
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            'Offline · local music available',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              LayoutBuilder(
                builder: (context, limits) {
                  const tapWidth = 48.0;
                  const gap = 4.0;
                  const minimum = tapWidth * 4 + gap * 3;
                  final width = limits.hasBoundedWidth
                      ? math.max(limits.maxWidth, minimum)
                      : 320.0;
                  final extra = width - minimum;
                  final showLabel = extra >= 42;
                  final row = SizedBox(
                    width: width,
                    child: FocusTraversalGroup(
                      policy: WidgetOrderTraversalPolicy(),
                      child: Row(
                        children: [
                          for (var i = 0; i < _items.length; i++) ...[
                            if (i > 0) const SizedBox(width: gap),
                            Builder(
                              builder: (context) {
                                final item = _items[i];
                                final selected = item.page == -1
                                    ? searchSelected
                                    : selectedPage == item.page;
                                return SizedBox(
                                  width:
                                      tapWidth +
                                      (showLabel
                                          ? (selected ? extra : 0)
                                          : extra / _items.length),
                                  child: _tile(
                                    item,
                                    colors,
                                    accent,
                                    contrast,
                                    duration,
                                    showLabel,
                                    selected,
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                  if (limits.hasBoundedWidth && limits.maxWidth < minimum) {
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: row,
                    );
                  }
                  return row;
                },
              ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Main navigation',
      child: ClipRRect(
        borderRadius: radius,
        child: flat
            ? body
            : BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: AppGlass.blur,
                  sigmaY: AppGlass.blur,
                ),
                child: body,
              ),
      ),
    );
  }

  Widget _tile(
    ({String key, int page, String label, IconData icon, IconData active}) item,
    ColorScheme colors,
    Color accent,
    bool contrast,
    Duration duration,
    bool showLabel,
    bool selected,
  ) {
    void activate() {
      if (item.page == -1) {
        onSearch?.call();
        if (onSearch == null) onSelect(0);
      } else if (!selected) {
        onSelect(item.page);
      }
    }

    final tileR = BorderRadius.circular(8);
    return Semantics(
      key: ValueKey('music-nav-${item.key}'),
      button: true,
      selected: selected,
      label: item.label,
      onTap: activate,
      child: ExcludeSemantics(
        child: Tooltip(
          excludeFromSemantics: true,
          message: item.label,
          child: Material(
            type: MaterialType.transparency,
            child: Ink(
              height: 56,
              decoration: BoxDecoration(
                color: selected
                    ? Color.alphaBlend(
                        accent.withValues(alpha: contrast ? .22 : .16),
                        colors.surface,
                      )
                    : null,
                borderRadius: tileR,
                border: selected
                    ? Border.all(
                        color: contrast
                            ? colors.onSurface
                            : accent.withValues(alpha: .55),
                      )
                    : null,
              ),
              child: InkWell(
                borderRadius: tileR,
                focusColor: colors.onSurface.withValues(alpha: .25),
                hoverColor: colors.onSurface.withValues(alpha: .10),
                onTap: activate,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: selected && showLabel ? 9 : 0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedSwitcher(
                        duration: duration,
                        child: Icon(
                          selected ? item.active : item.icon,
                          key: ValueKey(selected),
                          color: colors.onSurface,
                          size: 22,
                        ),
                      ),
                      if (selected && showLabel) ...[
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: colors.onSurface,
                            ),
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
      ),
    );
  }
}
