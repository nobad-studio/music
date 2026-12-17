# NOBAD Music: interface rebuild

> Historical first pass. See [the current player and library UX contract](../Player-UX-contract.md) for the integrated Home, Search, Library, player and lyrics.

## Direction
The record is the hero. Warm near-black surfaces and bold white titles make artwork, typography and playback state readable instead of surrounding every control with fog. Keep orange for deliberate emphasis; never use it as a wash. No placeholder album art pretending to be real.

## Tokens
Canvas #121212, raised #1c1c1c, panel #202020, divider #333333, headline #fafafa, copy #bbb9b6, dark-mode action #ff7848 (orange family with readable contrast), brand mark #ff4d00. Headlines 30–46 px, secondary 13–16 px, 48 px control targets, 4 px spacing grid. Glass is a limited treatment with a flat reduced-work/high-contrast fallback, not the canvas.

## Navigation and states
Preserve Discover / Library / Agent / Sources / Studio IDs, search and existing tools; separate utilities below the desktop navigation. Below 720 px, phone bar plus compact playing strip; 720–1099 px, rail plus content; 1100+ px, sidebar, editorial main pane and an optional now-playing side panel. Desktop transport spans the full shell, including Studio. Empty transport is explicit and takes users to Studio to add local audio, never imitates playback. Library, connection and source error/empty/offline copy remains owned by the existing routes. The shell shows a short progress line for actual busy work; no fake progress/cover/loading delays. Discover leads with actual current cover art when available; metadata-only falls back to a clear typographic composition, not fake artwork.

## Slice boundary
This slice updates theme, backdrop, shell, first Discover surface and responsive transport. Does not claim complete Discover, library, lyrics, queue, mood tools or Studio redesign. Follow-on acceptance: at 360/800/1280, check route reachability and no overflow, 200% text labels, keyboard navigation, no duplicated focused control, and real track art/transport with a local recording. Playback service, library, credentials and package identity stay unchanged.
