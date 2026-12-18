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

  /// Shown only where a service would add something and is not connected.
  Widget connectCard({
    required String title,
    required String body,
    required String action,
    required Color color,
    required IconData icon,
    required VoidCallback onTap,
  }) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: .28), color.withValues(alpha: .06)],
        ),
        border: Border.all(color: color.withValues(alpha: .35)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.black),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppType.title.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(body, style: AppType.body),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.black,
            ),
            onPressed: onTap,
            child: Text(action),
          ),
        ],
      ),
    ),
  );
}
