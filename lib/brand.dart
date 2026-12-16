import 'package:material_ui/material_ui.dart';

const musicName = 'NOBAD Music';
const brandCharcoal = Color(0xff101014);
const brandOrange = Color(0xffff4d00);
const brandPlate = Color(0xfff7f4ef);

class BrandMark extends StatelessWidget {
  final double width;
  const BrandMark({super.key, required this.width});

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/brand/nobad-mark.png',
    width: width,
    height: width,
    fit: BoxFit.contain,
    excludeFromSemantics: true,
    filterQuality: FilterQuality.medium,
  );
}

class MusicStartup extends StatelessWidget {
  final bool failed;
  const MusicStartup({super.key, this.failed = false});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: musicName,
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(),
    home: Scaffold(
      backgroundColor: brandCharcoal,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - 48).clamp(
                  0.0,
                  double.infinity,
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        image: true,
                        label: musicName,
                        child: Image.asset(
                          'assets/brand/nobad-logo-light.png',
                          width: 232,
                          fit: BoxFit.contain,
                          excludeFromSemantics: true,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const ExcludeSemantics(
                        child: Text(
                          'MUSIC',
                          style: TextStyle(
                            color: brandPlate,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          failed
                              ? 'Couldn’t open your library. Check your storage and reopen the app.'
                              : 'Opening your library',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xffbab6bd),
                            fontSize: 13,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
