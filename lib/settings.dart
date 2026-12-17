part of 'main.dart';

extension _SettingsActions on _HomeState {
  void openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _MusicSettings(
          current: widget.material,
          onMaterial: (mode) => widget.onMaterial(mode),
          onConnections: () => go(3),
          openSound: studio.currentState?.soundControls,
          windowsAction: desktopAction,
          shortcutsEnabled: globalShortcuts,
        ),
      ),
    );
  }

  void openTrackCollection(Data track, {required bool album}) {
    final artist = track['artist']?.toString() ?? '';
    final label = (album ? track['album'] : artist)?.toString().trim() ?? '';
    if (label.isEmpty) return;
    final local = studio.currentState?.songs ?? <Data>[];
    final all = {
      for (final t in [...a.history.values, ...a.web.values, ...local])
        id(t): t,
    };
    final matching = all.values
        .where(
          (t) =>
              clean((album ? t['album'] : t['artist'])?.toString() ?? '') ==
                  clean(label) &&
              (!album || clean(t['artist']?.toString() ?? '') == clean(artist)),
        )
        .toList();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(label, overflow: TextOverflow.ellipsis)),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                album ? 'Album • $artist' : 'Artist',
                style: AppType.overline,
              ),
              const SizedBox(height: 16),
              Text(
                'Tracks in your library or current results',
                style: AppType.titleSmall,
              ),
              if (matching.isEmpty)
                const ListTile(title: Text('No matching tracks')),
              for (final t in matching)
                ListTile(
                  leading: SizedBox.square(
                    dimension: 44,
                    child: TrackArtwork(t),
                  ),
                  title: Text(
                    t['title'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    t['path'] is String ? 'On this device' : 'Catalog metadata',
                  ),
                  onTap: () {
                    if (t['path'] is String) {
                      studio.currentState?.play(t);
                    } else {
                      Navigator.of(context).pop();
                      redraw(() {
                        page = 5;
                        search.text = t['title'].toString();
                      });
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void openSearch() {
    if (page != 5) go(5);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && page == 5) searchFocus.requestFocus();
    });
  }
}

class _MusicSettings extends StatefulWidget {
  const _MusicSettings({
    required this.current,
    required this.onMaterial,
    required this.onConnections,
    required this.openSound,
    required this.windowsAction,
    required this.shortcutsEnabled,
  });

  final MusicMaterial current;
  final ValueChanged<MusicMaterial> onMaterial;
  final VoidCallback onConnections;
  final VoidCallback? openSound;
  final Future<bool> Function(String) windowsAction;
  final bool shortcutsEnabled;

  @override
  State<_MusicSettings> createState() => _MusicSettingsState();
}

class _MusicSettingsState extends State<_MusicSettings> {
  late MusicMaterial material = widget.current;
  late bool shortcuts = widget.shortcutsEnabled;
  int section = 0;

  @override
  Widget build(BuildContext context) {
    final sections = [
      ('Appearance & accessibility', Icons.contrast_outlined),
      ('Playback & lyrics', Icons.headphones_outlined),
      ('Connections', Icons.hub_outlined),
      if (Platform.isWindows)
        ('Windows behavior', Icons.desktop_windows_outlined),
      ('About & help', Icons.info_outline),
    ];
    final label = sections[section].$1;
    final details = <Widget>[
      Text(label, style: AppType.titleLarge),
      const SizedBox(height: 12),
      if (section == 0) ...[
        const ListTile(
          leading: Icon(Icons.dark_mode_outlined),
          title: Text('Dark'),
          subtitle: Text(
            'Text size, contrast, and reduced motion follow your device.',
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final mode in MusicMaterial.values)
              ChoiceChip(
                label: Text(switch (mode) {
                  MusicMaterial.glass => 'Glass',
                  MusicMaterial.tinted => 'Tinted',
                  MusicMaterial.solid => 'Solid',
                }),
                selected: material == mode,
                onSelected: (_) {
                  widget.onMaterial(mode);
                  setState(() => material = mode);
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        const Text('High contrast and slow frames use solid surfaces.'),
      ],
      if (section == 1) ...[
        ListTile(
          leading: const Icon(Icons.tune_outlined),
          title: const Text('Sound controls'),
          subtitle: const Text(
            'Adjust equalizer, crossfade, and playback options.',
          ),
          onTap: widget.openSound == null
              ? null
              : () {
                  Navigator.pop(context);
                  widget.openSound!();
                },
        ),
        const ListTile(
          leading: Icon(Icons.lyrics_outlined),
          title: Text('Lyrics'),
          subtitle: Text(
            'Open lyrics from Now Playing to attach a file or adjust timing.',
          ),
        ),
      ],
      if (section == 2) ...[
        const ListTile(
          leading: Icon(Icons.speaker_outlined),
          title: Text('Audio output'),
          subtitle: Text(
            'Uses the system default. Choose an output in Windows or Android settings.',
          ),
        ),
        ListTile(
          leading: const Icon(Icons.hub_outlined),
          title: const Text('Connected services and sync'),
          subtitle: const Text(
            'View your configured services and gateway status.',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.pop(context);
            widget.onConnections();
          },
        ),
      ],
      if (section != 2 && Platform.isWindows && section == 3) ...[
        SwitchListTile(
          title: const Text('Global media shortcuts'),
          subtitle: const Text('Works only while NOBAD Music is open.'),
          value: shortcuts,
          onChanged: (_) async {
            final applied = await widget.windowsAction('globalShortcuts');
            if (mounted && applied) setState(() => shortcuts = !shortcuts);
          },
        ),
        ListTile(
          title: const Text('Minimize to tray'),
          subtitle: const Text(
            'Keeps the app running. To exit, use Quit in the tray menu.',
          ),
          leading: const Icon(Icons.minimize),
          onTap: () => widget.windowsAction('hideToTray'),
        ),
      ],
      if (label == 'About & help') ...[
        const BrandMark(width: 52),
        const ListTile(
          title: Text(musicName),
          subtitle: Text('NOBAD Studio • Flutter preview'),
        ),
        ListTile(
          title: const Text('Component gallery'),
          subtitle: const Text(
            'Preview layout, accessibility and interaction states.',
          ),
          leading: const Icon(Icons.widgets_outlined),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const ComponentGallery()),
          ),
        ),
        ListTile(
          title: const Text('Welcome tour'),
          subtitle: const Text(
            'Learn the app in three steps. Skip at any time.',
          ),
          leading: const Icon(Icons.explore_outlined),
          onTap: () => showDialog<void>(
            context: context,
            builder: (dialog) => AlertDialog(
              title: const Text('Start listening'),
              content: const SingleChildScrollView(
                child: Text(
                  '1. Add your own audio in Studio.\n'
                  '2. Find your tracks in Search and make a playlist in Your Library.\n'
                  '3. Tap the player bar to open lyrics or your queue.',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialog).pop(),
                  child: const Text('Done'),
                ),
              ],
            ),
          ),
        ),
        ListTile(
          title: const Text('Open-source notices'),
          leading: const Icon(Icons.description_outlined),
          onTap: () =>
              showLicensePage(context: context, applicationName: musicName),
        ),
      ],
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, box) {
            final wide = box.maxWidth >= 760;
            final detail = ListView(
              key: ValueKey('settings-section-$section'),
              padding: const EdgeInsets.all(20),
              children: details,
            );
            if (!wide) {
              return Column(
                children: [
                  SizedBox(
                    height: 64,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      scrollDirection: Axis.horizontal,
                      itemCount: sections.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => ChoiceChip(
                        label: Text(sections[i].$1),
                        selected: section == i,
                        onSelected: (_) => setState(() => section = i),
                      ),
                    ),
                  ),
                  Expanded(child: detail),
                ],
              );
            }
            return Row(
              children: [
                SizedBox(
                  width: 250,
                  child: ListView(
                    children: [
                      for (var i = 0; i < sections.length; i++)
                        ListTile(
                          leading: Icon(sections[i].$2),
                          title: Text(sections[i].$1),
                          selected: section == i,
                          onTap: () => setState(() => section = i),
                        ),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: detail),
              ],
            );
          },
        ),
      ),
    );
  }
}
