# NOBAD Music project structure

```text
music/
  lib/          Flutter screens, playback, provider clients and local data
  android/      Android runner, media integration and widget
  windows/      Windows runner, tray and system media integration
  assets/       App visuals and shaders
  gateway/      Optional Python sync server and audio jobs
  test/         Flutter and Dart tests
  docs/         Design, setup instructions and feature audit
  build/       Generated build output and disposable staging files
```

- `lib/main.dart` and `lib/shell.dart` assemble the Flutter app. `lib/studio.dart` and `lib/deck.dart` drive local playback and mixing.
- `lib/spotify_auth.dart`, `lib/services.dart` and the other provider clients handle connections. `lib/vault.dart` stores keys locally.
- `lib/store.dart` owns the device database. `lib/tools.dart` connects the app to the personal gateway. `gateway/server.py` serves sync and jobs, and `gateway/audio.py` handles audio analysis and rendering.
- Root-level APKs, ZIPs, and named NOBAD Music folders are packaged builds. The Flutter app database, personal media, and gateway data are stored outside the generated build folders.
- The `ios/`, `linux/`, and `macos/` runner folders are Flutter scaffolding. The current supported targets are Windows and Android.
