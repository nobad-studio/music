import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Phone-only navigation adapter for the existing NOBAD Music page IDs.
class MusicPhoneNav extends StatelessWidget {
  const MusicPhoneNav({
    super.key,
    required this.selectedPage,
    required this.onSelect,
    this.trackAccent,
    this.frostedOnly = false,
    this.offline = false,
  });

  final int selectedPage;
  final ValueChanged<int> onSelect;
  final Color? trackAccent;
  final bool frostedOnly;
  final bool offline;

  static const _items = [
    (
      page: 0,
      label: 'Discover',
      icon: Icons.explore_outlined,
      active: Icons.explore,
    ),
    (
      page: 1,
      label: 'Library',
      icon: Icons.library_music_outlined,
      active: Icons.library_music,
    ),
    (
      page: 2,
      label: 'Agent',
      icon: Icons.auto_awesome_outlined,
      active: Icons.auto_awesome,
    ),
    (page: 3, label: 'Sources', icon: Icons.hub_outlined, active: Icons.hub),
    (
      page: 4,
      label: 'Studio',
      icon: Icons.graphic_eq,
      active: Icons.graphic_eq,
    ),
  ];
  static const radius = BorderRadius.all(Radius.circular(27));

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final contrast = MediaQuery.highContrastOf(context);
    final flat = contrast || frostedOnly;
    final accent = trackAccent ?? const Color(0xffFF4D00);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 160);
    final base = colors.surface;
    final fill = Color.alphaBlend(
      accent.withValues(alpha: .06),
      base,
    ).withValues(alpha: flat ? 1 : .96);
    final body = Material(
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: colors.onSurface.withValues(alpha: contrast ? .7 : .18),
          ),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              fill,
              base.withValues(alpha: flat ? 1 : .91),
            ],
          ),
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
                  const gap = 3.0;
                  const minimum = tapWidth * 5 + gap * 4;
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
                            SizedBox(
                              width:
                                  tapWidth +
                                  (showLabel
                                      ? (_items[i].page == selectedPage
                                            ? extra
                                            : 0)
                                      : extra / 5),
                              child: _tile(
                                _items[i],
                                colors,
                                accent,
                                contrast,
                                duration,
                                showLabel,
                              ),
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
                filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: body,
              ),
      ),
    );
  }

  Widget _tile(
    ({int page, String label, IconData icon, IconData active}) item,
    ColorScheme colors,
    Color accent,
    bool contrast,
    Duration duration,
    bool showLabel,
  ) {
    final selected = selectedPage == item.page;
    void activate() {
      if (!selected) onSelect(item.page);
    }

    final tileR = BorderRadius.circular(21);
    return Semantics(
      key: ValueKey('music-nav-${item.page}'),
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
              height: 51,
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
