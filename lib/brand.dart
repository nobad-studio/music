import 'package:material_ui/material_ui.dart';

import 'design/theme.dart';
import 'design/tokens.dart';

const musicName = 'NOBAD Music';

class BrandMark extends StatelessWidget {
  final double width;
  const BrandMark({super.key, required this.width});

  @override
  Widget build(BuildContext context) {
    final expanded = width >= 96;
    final markSize = expanded ? 26.0 : 29.0;
    final color = Theme.of(context).colorScheme.onSurface;
    final mark = Image.asset(
      'assets/brand/nobad-mark.png',
      width: markSize,
      height: markSize,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    );
    return Semantics(
      label: musicName,
      image: true,
      child: expanded
          ? SizedBox(
              width: width,
              height: 32,
              child: Row(
                children: [
                  mark,
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      musicName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.titleSmall.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.4,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : mark,
    );
  }
}

class MusicStartup extends StatelessWidget {
  final bool failed;
  const MusicStartup({super.key, this.failed = false});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: musicName,
    theme: AppTheme.dark,
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.x6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Studio wordmark plus product name, read as one label.
                Semantics(
                  label: musicName,
                  image: true,
                  excludeSemantics: true,
                  child: Column(
                    children: [
                      Image.asset(
                        'assets/brand/nobad-logo-light.png',
                        width: 200,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                      ),
                      const SizedBox(height: AppSpacing.x2),
                      Text(
                        'MUSIC',
                        style: AppType.overline.copyWith(
                          color: AppPalette.brandOrange,
                          letterSpacing: 4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.x6),
                Builder(
                  builder: (context) => Semantics(
                    liveRegion: true,
                    child: Text(
                      failed
                          ? 'Couldn’t open your library. Check storage and reopen the app.'
                          : 'Opening your library',
                      textAlign: TextAlign.center,
                      style: AppType.body.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
