import 'package:material_ui/material_ui.dart';

import 'agent.dart';
import 'store.dart';

class LocalPlaylistPanel extends StatefulWidget {
  const LocalPlaylistPanel({
    super.key,
    required this.store,
    required this.localTracks,
    required this.onPlay,
    required this.onFind,
    required this.onExport,
    required this.onChanged,
    this.onImport,
    this.initialPlaylist,
  });
  final Store store;
  final List<Data> localTracks;
  final ValueChanged<Data> onPlay, onFind;
  final ValueChanged<String> onExport;
  final VoidCallback onChanged;
  final VoidCallback? onImport;
  final String? initialPlaylist;

  @override
  State<LocalPlaylistPanel> createState() => _LocalPlaylistPanelState();
}

class _LocalPlaylistPanelState extends State<LocalPlaylistPanel> {
  late String? _selection = widget.initialPlaylist;

  @override
  void didUpdateWidget(covariant LocalPlaylistPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialPlaylist != widget.initialPlaylist) {
      _selection = widget.initialPlaylist;
    }
  }

  Map<String, Data> get _local => {
    for (final track in widget.localTracks)
      if (track['path'] is String && (track['path'] as String).isNotEmpty)
        id(track): track,
  };

  Future<void> _add({String? existing}) async {
    final tracks = _local.values.toList();
    if (tracks.isEmpty) return;
    final saved = await showDialog<(String, Data)>(
      context: context,
      builder: (_) => _PlaylistPicker(
        tracks: tracks,
        names: widget.store.playlistNames(),
        existing: existing,
      ),
    );
    if (!mounted || saved == null) return;
    widget.store.editPlaylist(saved.$1, saved.$2, add: true);
    setState(() => _selection = saved.$1);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final names = widget.store.playlistNames();
    final selected = names.contains(_selection)
        ? _selection
        : names.firstOrNull;
    final tracks = selected == null
        ? <Data>[]
        : widget.store.playlist(selected);
    final local = _local;
    final first = tracks.map((track) => local[id(track)]).nonNulls.firstOrNull;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Playlists', style: theme.textTheme.titleMedium),
              ),
              IconButton(
                tooltip: 'Import playlist',
                onPressed: widget.onImport,
                icon: const Icon(Icons.download_rounded, size: 20),
              ),
              IconButton(
                tooltip: 'Create playlist',
                onPressed: local.isEmpty ? null : () => _add(),
                icon: const Icon(Icons.add_rounded, size: 22),
              ),
            ],
          ),
          if (selected == null)
            Text(
              local.isEmpty
                  ? 'Add audio in Studio or import a playlist to get started.'
                  : 'Create a playlist from a track in your local library.',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          if (selected != null) ...[
            DropdownButton<String>(
              value: selected,
              isExpanded: true,
              items: [
                for (final name in names)
                  DropdownMenuItem(
                    value: name,
                    child: Text(name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (name) => setState(() => _selection = name),
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                Text(
                  tracks.length.toString() +
                      (tracks.length == 1 ? ' track' : ' tracks'),
                  style: theme.textTheme.bodySmall,
                ),
                TextButton.icon(
                  onPressed: first == null ? null : () => widget.onPlay(first),
                  icon: const Icon(Icons.play_arrow_rounded, size: 20),
                  label: const Text('Play first local track'),
                ),
                IconButton(
                  tooltip: 'Add track',
                  onPressed: local.isEmpty
                      ? null
                      : () => _add(existing: selected),
                  icon: const Icon(Icons.playlist_add_rounded),
                ),
                IconButton(
                  tooltip: 'Export playlist JSON',
                  onPressed: () => widget.onExport(selected),
                  icon: const Icon(Icons.upload_rounded, size: 20),
                ),
              ],
            ),
            for (final (index, t) in tracks.indexed)
              ListTile(
                dense: true,
                minTileHeight: 48,
                contentPadding: EdgeInsets.zero,
                leading: SizedBox(
                  width: 28,
                  child: Text(
                    (index + 1).toString(),
                    textAlign: TextAlign.center,
                  ),
                ),
                title: Text(
                  t['title'],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  t['artist'],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () {
                  final file = local[id(t)];
                  if (file == null) {
                    widget.onFind(t);
                  } else {
                    widget.onPlay(file);
                  }
                },
                trailing: PopupMenuButton<bool>(
                  tooltip: 'Playlist track options',
                  onSelected: (_) {
                    widget.store.editPlaylist(selected, t, add: false);
                    setState(() {});
                    widget.onChanged();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: true,
                      child: Text('Remove from playlist'),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _PlaylistPicker extends StatefulWidget {
  const _PlaylistPicker({
    required this.tracks,
    required this.names,
    required this.existing,
  });
  final List<Data> tracks;
  final List<String> names;
  final String? existing;
  @override
  State<_PlaylistPicker> createState() => _PlaylistPickerState();
}

class _PlaylistPickerState extends State<_PlaylistPicker> {
  String _name = '', _query = '';
  Data? _track;
  @override
  Widget build(BuildContext context) {
    final name = widget.existing ?? _name.trim();
    final duplicate =
        widget.existing == null &&
        widget.names.any((n) => n.toLowerCase() == name.toLowerCase());
    final valid = Store.validPlaylist(name) && !duplicate && _track != null;
    final filtered = widget.tracks.where(
      (t) => "${t['title']} ${t['artist']}".toLowerCase().contains(_query),
    );
    return AlertDialog(
      scrollable: true,
      title: Text(widget.existing == null ? 'Create playlist' : 'Add track'),
      content: SizedBox(
        width: 380,
        height: 310,
        child: Column(
          children: [
            if (widget.existing == null)
              TextField(
                autofocus: true,
                maxLength: 64,
                onChanged: (value) => setState(() => _name = value),
                decoration: InputDecoration(
                  labelText: 'Playlist name',
                  errorText: duplicate ? 'That name already exists' : null,
                ),
              ),
            TextField(
              onChanged: (q) => setState(() => _query = q.trim().toLowerCase()),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                labelText: 'Find a local track',
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final t in filtered.take(100))
                    ListTile(
                      selected: identical(t, _track),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      minTileHeight: 48,
                      onTap: () => setState(() => _track = t),
                      title: Text(
                        t['title'],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        t['artist'],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  if (filtered.isEmpty) const Text('No matching local tracks.'),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: valid
              ? () => Navigator.pop(context, (name, _track!))
              : null,
          child: Text(widget.existing == null ? 'Create' : 'Add'),
        ),
      ],
    );
  }
}
