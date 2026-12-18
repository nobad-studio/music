part of 'main.dart';

extension _ConnectUi on _HomeState {
  /// A guided Spotify setup: the dashboard steps, the exact redirect URL
  /// with a copy button, and the Client ID field. Returns the Client ID.
  Future<String?> spotifySetup() async {
    final input = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (c) {
        final scheme = Theme.of(c).colorScheme;
        Widget step(int n, String title, Widget body) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: const Color(0xff1db954),
                child: Text(
                  '$n',
                  style: AppType.caption.copyWith(
                    color: Colors.black,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppType.bodyStrong),
                    const SizedBox(height: 4),
                    body,
                  ],
                ),
              ),
            ],
          ),
        );
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.graphic_eq_rounded, color: Color(0xff1db954)),
              SizedBox(width: 10),
              Text('Connect Spotify'),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your top tracks, recent plays, liked songs and new releases come into $musicName. It only reads; nothing is changed on Spotify.',
                    style: AppType.body.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 18),
                  step(
                    1,
                    'Create an app on the Spotify dashboard',
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () => open(
                          Uri.https('developer.spotify.com', '/dashboard'),
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: const Text('Open dashboard'),
                      ),
                    ),
                  ),
                  step(
                    2,
                    'Add this Redirect URI and tick Web API',
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .35),
                        borderRadius: BorderRadius.circular(AppRadius.tile),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .1),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              callbackUri,
                              style: AppType.numeric.copyWith(fontSize: 13),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Copy redirect URI',
                            onPressed: () {
                              Clipboard.setData(
                                const ClipboardData(text: callbackUri),
                              );
                              message('Redirect URI copied');
                            },
                            icon: const Icon(Icons.copy_rounded, size: 18),
                          ),
                        ],
                      ),
                    ),
                  ),
                  step(
                    3,
                    'Paste the Client ID from the app settings',
                    TextField(
                      controller: input,
                      autofocus: true,
                      decoration: const InputDecoration(
                        hintText: '32 letters and numbers',
                        prefixIcon: Icon(Icons.key_rounded, size: 18),
                      ),
                      onSubmitted: (v) => Navigator.pop(c, v.trim()),
                    ),
                  ),
                  Text(
                    'In Development mode, add your Spotify email under User Management in the dashboard.',
                    style: AppType.caption.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, input.text.trim()),
              child: const Text('Connect'),
            ),
          ],
        );
      },
    );
    input.dispose();
    return result;
  }

  /// The one Spotify card used on Home, Discover and Connections. It shows
  /// Connect when not linked, and Sync / Disconnect once it is.
  Widget spotifyCard({String? pitch}) {
    const green = Color(0xff1db954);
    final linked = spotifyLinked;
    return serviceCard(
      color: green,
      icon: Icons.graphic_eq_rounded,
      title: linked
          ? (profile.isEmpty ? 'Spotify connected' : 'Spotify · $profile')
          : 'Connect Spotify',
      body: linked
          ? 'Top tracks, recent plays and liked songs sync on start, every 30 minutes and when you press F5.'
          : pitch ?? 'Your top tracks, recent plays and liked songs shape every mix. Read-only; nothing changes on Spotify.',
      actions: [
        if (!linked)
          _cardButton(
            'Connect',
            green,
            busy ? null : () => task(connectSpotify),
          )
        else ...[
          _cardButton('Sync now', green, busy ? null : () => refreshData()),
          TextButton(
            onPressed: disconnectSpotify,
            child: const Text('Disconnect'),
          ),
        ],
      ],
    );
  }

  Future<void> disconnectSpotify() async {
    if (!await confirm(
      'Disconnect Spotify?',
      'Signs this device out. Songs already synced stay in your library.',
    )) {
      return;
    }
    await Vault.write('spotifySession', '');
    await Vault.write('spotify', '');
    await refreshKeys();
    redraw(() {
      profile = '';
      spotifyLinked = false;
    });
    message('Spotify disconnected');
  }

  Widget _cardButton(String label, Color color, VoidCallback? onTap) =>
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.black,
        ),
        onPressed: onTap,
        child: Text(label),
      );

  /// The on-device AI model: download once, then it runs offline.
  Widget aiCard() {
    final brain = Brain.instance;
    const violet = Color(0xffa78bfa);
    final downloading = aiProgress != null;
    return serviceCard(
      color: violet,
      icon: Icons.auto_awesome_rounded,
      title: aiReady ? 'On-device AI is on' : 'On-device AI',
      body: aiReady
          ? 'Search and Ask $musicName understand meaning, like "rainy night songs". Runs on this device, offline. $modelLabel.'
          : downloading
          ? 'Downloading the model… ${(aiProgress! * 100).round()}%'
          : brain.error != null
          ? 'The model could not start: ${brain.error}'
          : 'Search by mood and meaning, and a smarter Ask $musicName. One 23 MB download, then everything runs offline on this device.',
      progress: aiProgress,
      actions: [
        if (!aiReady && !downloading)
          _cardButton('Download', violet, installAi),
        if (aiReady)
          TextButton(onPressed: removeAi, child: const Text('Remove')),
      ],
    );
  }

  Future<void> installAi() async {
    redraw(() => aiProgress = 0);
    try {
      await Brain.instance.download(
        onProgress: (p) {
          if (mounted && (p - (aiProgress ?? 0)).abs() > .01) {
            redraw(() => aiProgress = p);
          }
        },
      );
      final ok = await Brain.instance.load();
      redraw(() {
        aiReady = ok;
        if (ok) db?.put('model', 'On device');
      });
      message(
        ok
            ? 'On-device AI is ready'
            : 'The model downloaded but could not start',
      );
    } catch (e) {
      message('Model download failed. Check your connection and try again.');
    } finally {
      redraw(() => aiProgress = null);
    }
  }

  Future<void> removeAi() async {
    if (!await confirm(
      'Remove the on-device model?',
      'Frees about 23 MB. Search goes back to matching words only.',
    )) {
      return;
    }
    await Brain.instance.remove();
    redraw(() {
      aiReady = false;
      if (db?.get('model') == 'On device') db?.put('model', 'Rules');
    });
  }

  /// A row for a service that only needs a key: shows Add when missing,
  /// Replace and Remove when saved.
  Widget keyRow(String key, IconData icon, String use) {
    final have = saved.contains(key);
    final scheme = Theme.of(context).colorScheme;
    final help = _HomeState.instructions[key];
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Glass(
        radius: AppRadius.card,
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
        child: Row(
          children: [
            Icon(icon, color: have ? scheme.primary : scheme.onSurfaceVariant),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(Vault.labels[key]!, style: AppType.bodyStrong),
                  Text(
                    have ? 'Saved on this device · $use' : use,
                    style: AppType.caption.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (help != null && help.$2.isNotEmpty && !have)
              IconButton(
                tooltip: help.$1,
                onPressed: () => open(Uri.parse(help.$2)),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
              ),
            if (have) ...[
              TextButton(
                onPressed: () => _editKey(key),
                child: const Text('Replace'),
              ),
              TextButton(
                onPressed: () async {
                  await Vault.write(key, '');
                  await refreshKeys();
                  message('${Vault.labels[key]} removed');
                },
                child: const Text('Remove'),
              ),
            ] else
              FilledButton.tonal(
                onPressed: () => _editKey(key),
                child: const Text('Add key'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _editKey(String key) async {
    final value = await field(Vault.labels[key]!, secret: true);
    if (value == null || value.isEmpty) return;
    try {
      await Vault.write(key, value);
      await refreshKeys();
      message('${Vault.labels[key]} saved');
    } catch (_) {
      message('Could not save with device encryption.');
    }
  }

  /// Shared look for every connectable service.
  Widget serviceCard({
    required String title,
    required String body,
    required Color color,
    required IconData icon,
    required List<Widget> actions,
    double? progress,
  }) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: AnimatedContainer(
      duration: _ms(context, 300),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: .26), color.withValues(alpha: .05)],
        ),
        border: Border.all(color: color.withValues(alpha: .35)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final narrow = box.maxWidth < 520;
          final text = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppType.title.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(body, style: AppType.body),
              if (progress != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    color: color,
                    backgroundColor: color.withValues(alpha: .15),
                  ),
                ),
              ],
            ],
          );
          final badge = Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.black),
          );
          final buttons = Wrap(spacing: 8, runSpacing: 8, children: actions);
          return narrow
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        badge,
                        const SizedBox(width: 14),
                        Expanded(child: text),
                      ],
                    ),
                    if (actions.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      buttons,
                    ],
                  ],
                )
              : Row(
                  children: [
                    badge,
                    const SizedBox(width: 16),
                    Expanded(child: text),
                    if (actions.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      buttons,
                    ],
                  ],
                );
        },
      ),
    ),
  );
}
