import 'package:material_ui/material_ui.dart';

import '../agent.dart';
import '../glass.dart';
import 'tokens.dart';

class ComponentGallery extends StatefulWidget {
  const ComponentGallery({super.key});

  @override
  State<ComponentGallery> createState() => _ComponentGalleryState();
}

class _ComponentGalleryState extends State<ComponentGallery> {
  double _slider = .58;
  bool _switch = true;
  final _track = song('Demo Artist', 'Midnight Signal');

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Component gallery'),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.x6),
            children: [
              Text(
                'States and variants',
                style: AppType.titleLarge.copyWith(color: colors.onSurface),
              ),
              const SizedBox(height: AppSpacing.x1),
              Text(
                'Keyboard focus, disabled controls and reduced-motion behavior are included in the live components.',
                style: AppType.body.copyWith(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.x6),
              _section('Buttons', [
                FilledButton(onPressed: () {}, child: const Text('Primary')),
                OutlinedButton(
                  onPressed: () {},
                  child: const Text('Secondary'),
                ),
                TextButton(onPressed: () {}, child: const Text('Ghost')),
                IconButton(
                  tooltip: 'Icon action',
                  onPressed: () {},
                  icon: const Icon(Icons.play_arrow_rounded),
                ),
                const FilledButton(onPressed: null, child: Text('Disabled')),
              ]),
              _section('Chips and fields', [
                const Chip(label: Text('Unselected')),
                const Chip(
                  avatar: Icon(Icons.check_rounded, size: 15),
                  label: Text('Selected'),
                ),
                const SizedBox(
                  width: 250,
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Search music',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                ),
              ]),
              _section('Sliders and switches', [
                SizedBox(
                  width: 240,
                  child: Slider(
                    value: _slider,
                    onChanged: (value) => setState(() => _slider = value),
                  ),
                ),
                Switch(
                  value: _switch,
                  onChanged: (value) => setState(() => _switch = value),
                ),
              ]),
              _section('Track, album, artist and shelf', [
                SizedBox(
                  width: 320,
                  child: ListTile(
                    dense: true,
                    leading: SizedBox.square(
                      dimension: 40,
                      child: TrackArtwork(_track),
                    ),
                    title: const Text('Midnight Signal'),
                    subtitle: const Text('Demo Artist'),
                    trailing: const Icon(Icons.more_horiz_rounded),
                    onTap: () {},
                  ),
                ),
                SizedBox(
                  width: 140,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AspectRatio(
                        aspectRatio: 1,
                        child: TrackArtwork(_track, radius: AppRadius.artwork),
                      ),
                      const SizedBox(height: AppSpacing.x2),
                      Text('Album card', style: AppType.bodyStrong),
                      Text('Artist · 2026', style: AppType.caption),
                    ],
                  ),
                ),
                const SizedBox(
                  width: 100,
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 32,
                        child: Icon(Icons.person_outline_rounded),
                      ),
                      SizedBox(height: 8),
                      Text('Artist'),
                    ],
                  ),
                ),
              ]),
              _section('Navigation and playback', [
                _navigationPreview(context),
                _nowPlayingPreview(context, colors),
              ]),
              _section('Waveform and lyrics', [
                SizedBox(
                  width: 280,
                  height: 36,
                  child: CustomPaint(
                    painter: Trace(.42, null, 0, colors.primary),
                  ),
                ),
                SizedBox(
                  width: 280,
                  child: Text(
                    'The active lyric line',
                    style: AppType.title.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                SizedBox(
                  width: 280,
                  child: Text(
                    'A quieter line · tap to seek',
                    style: AppType.titleSmall.copyWith(
                      color: colors.onSurface.withValues(alpha: .4),
                    ),
                  ),
                ),
              ]),
              _section('Queue and context menu', [
                SizedBox(
                  width: 300,
                  child: ListTile(
                    leading: const Icon(Icons.drag_handle_rounded),
                    title: const Text('Up next'),
                    subtitle: const Text('Demo Artist'),
                    trailing: const Icon(Icons.queue_music_rounded),
                  ),
                ),
                PopupMenuButton<String>(
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'play', child: Text('Play next')),
                    PopupMenuItem(
                      value: 'save',
                      child: Text('Save to library'),
                    ),
                    PopupMenuItem(
                      value: 'remove',
                      child: Text('Remove from queue'),
                    ),
                  ],
                  child: const Chip(label: Text('Open context menu')),
                ),
              ]),
              _section('Sheets, dialogs and toasts', [
                OutlinedButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    builder: (context) => const SafeArea(
                      child: Padding(
                        padding: EdgeInsets.all(AppSpacing.x6),
                        child: Text('Bottom sheet preview'),
                      ),
                    ),
                  ),
                  child: const Text('Bottom sheet'),
                ),
                OutlinedButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Dialog preview'),
                      content: const Text('A compact confirmation surface.'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  ),
                  child: const Text('Dialog'),
                ),
                OutlinedButton(
                  onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Added to queue'),
                      action: SnackBarAction(label: 'Undo', onPressed: _noop),
                    ),
                  ),
                  child: const Text('Toast with undo'),
                ),
              ]),
              _section('Loading, empty and device picker', [
                Container(
                  width: 180,
                  height: 112,
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'Skeleton loader',
                    style: AppType.caption.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: Column(
                    children: [
                      Icon(
                        Icons.library_music_outlined,
                        color: colors.onSurfaceVariant,
                      ),
                      const Text('Nothing here yet'),
                      TextButton(
                        onPressed: () {},
                        child: const Text('Add audio'),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 250,
                  child: ListTile(
                    leading: const Icon(Icons.devices_rounded),
                    title: const Text('This device'),
                    subtitle: const Text('Connected'),
                    trailing: Icon(Icons.check_rounded, color: colors.primary),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.x6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppType.titleSmall),
        const SizedBox(height: AppSpacing.x2),
        Wrap(
          spacing: AppSpacing.x3,
          runSpacing: AppSpacing.x3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: children,
        ),
      ],
    ),
  );

  Widget _navigationPreview(BuildContext context) => SizedBox(
    width: 280,
    child: NavigationBar(
      height: 56,
      selectedIndex: 0,
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
        NavigationDestination(
          icon: Icon(Icons.search_rounded),
          label: 'Search',
        ),
        NavigationDestination(
          icon: Icon(Icons.library_music_outlined),
          label: 'Library',
        ),
        NavigationDestination(
          icon: Icon(Icons.graphic_eq_rounded),
          label: 'DJ',
        ),
      ],
    ),
  );

  Widget _nowPlayingPreview(BuildContext context, ColorScheme colors) =>
      Container(
        width: 360,
        padding: const EdgeInsets.all(AppSpacing.x2),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 40,
              child: TrackArtwork(_track, radius: AppRadius.artwork),
            ),
            const SizedBox(width: AppSpacing.x2),
            const Expanded(
              child: Text('Midnight Signal\nDemo Artist', maxLines: 2),
            ),
            IconButton(
              tooltip: 'Play',
              onPressed: () {},
              icon: const Icon(Icons.play_arrow_rounded),
            ),
          ],
        ),
      );
}

void _noop() {}
