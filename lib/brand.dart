import 'package:material_ui/material_ui.dart';

const musicName = 'NOBAD Music';
const brandCharcoal = Color(0xff171717);
const brandOrange = Color(0xffff4d00);
const brandPlate = Color(0xfff8f5f2);

class BrandMark extends StatelessWidget {
  final double width;
  const BrandMark({super.key, required this.width});

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    decoration: BoxDecoration(
      color: brandPlate,
      borderRadius: BorderRadius.circular(width > 100 ? 18 : 8),
    ),
    child: Image.asset(
      'assets/brand/nobad-logo.png',
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    ),
  );
}

class MusicStartup extends StatelessWidget {
  final bool failed;
  const MusicStartup({super.key, this.failed = false});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: musicName,
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      backgroundColor: brandCharcoal,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandMark(width: 216),
                const SizedBox(height: 20),
                const Text(
                  musicName,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: brandPlate,
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (failed) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Cannot open your library. Check storage and restart the app.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: brandPlate, fontSize: 15),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
