# Figma-to-Flutter review

This is the native NOBAD Music port of the design handoff, not a React wrapper
or a product rename. Windows and Android use the same Flutter screens. Use
the official [NOBAD assets](../assets/brand/); the Windows library identity
and the Android application ID are unchanged.

## Included in this review

- Dark-only theme: black canvas, white controls and player progress, NOBAD
  marks, Inter UI, Manrope display type, and Noto script fallbacks.
- Glass, Tinted and Solid settings. Solid and high contrast avoid blur; Tinted
  restricts player artwork accents to the playback context. The app honors
  the device's text scale, high contrast, and reduced motion.
- 240 px Windows sidebar, compact rail, skinny header, Ctrl+K focus, sidebar
  playlists, collapsible Now Playing panel, and 900 x 600 DPI-aware window
  minimum. Phone and tablet adapt the existing route structure.
- Six quick-play slots when local listening history supports them; no
  invented tracks, plays, recommendations, devices, or provider status.
- Album/artist details from available metadata, existing local playlists,
  explicit catalog lookup and playback handoff, timed lyrics and real queue.
  Queue reorder supports drag or Move up/down, is session-local, and
  does not restart playback.
- Separate Settings and Connections. Settings expose existing sound,
  media-key and tray actions; Connections report the system audio output
  limitation honestly and retain existing service/sync tools. Optional
  welcome tour and component gallery are available under About & help.

## Still to verify or extend

- Physical playback, Android notifications, and device media controls need
  hardware testing. Compile, widget and startup checks are separate results.
- No new device switching, login, sync backend, or metadata services were added.
  This review uses a system-default output, not a working device picker.
- Deep artist biography, exact wide table columns at every layout, persistent
  window position, playlist-wide sequential playback, separate Auto theme,
  and complete prototype parity are not claimed. For unsupported lyrics or
  audio information the app retains existing honest fallbacks.
- Frame rate, screen-reader behavior, and audible crossfade are not certified
  by widget tests.

## Fonts

Static copies of variable fonts from Google Fonts. The OFL text for each
family is present in [assets/fonts](../assets/fonts/) and in the Flutter
bundle. The [Manrope source](https://github.com/google/fonts/tree/b31870aff700ab7a1d74fa0c6887d95beb9e0037/ofl/manrope)
is pinned. Other families are unmodified from the existing local design work.
