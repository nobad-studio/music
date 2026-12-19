import 'package:nobad_music/services.dart';

Future<void> main() async {
  final tracks = await discover('Bonobo');
  if (tracks.isEmpty) throw StateError('Empty catalog response');
  // ignore: avoid_print
  print('Catalog returned ${tracks.length} tracks.');
}
