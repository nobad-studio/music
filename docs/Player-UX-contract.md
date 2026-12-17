# NOBAD Music: player and library UX contract

The target is the everyday flow of a modern streaming player while keeping NOBAD artwork, brand, permissions, and existing local audio. The compact pass is the baseline, not an excuse to make a second set of oversized cards.

| Surface | What the user can do | When data is unavailable |
|---|---|---|
| Home | Get to recent listens, local music and worthwhile picks quickly; open or play real items with one action | No manufactured listening history, duplicated seed cards, or fake track art |
| Search | Search with one clear entry point; separate local results from provider lookups | Keep input after a failure, expose why remote search is unavailable, never display unavailable items as playable |
| Your Library | Find owned music, liked tracks, and real saved playlists; make and open a playlist; cue owned tracks | An empty library has one next action; unavailable files are identified, not silently treated as playing |
| Now Playing | Always reach Play/Pause, previous/next, progress, volume or sound settings, queue and lyrics | Real position only; empty queue and missing lyrics have honest copy |
| Secondary | Sources, integrations, agent and diagnostics stay reachable without competing with music browsing | No hidden changes to accounts or browsing data imports |

## Verification for each candidate
- Open Home → Search → Library → Now Playing from the same shell at 360, 800 and 1280 px. Check keyboard navigation, large text, and reachable mobile hit targets.
- Use synthetic local tracks to verify Home does not falsely label recommendations as listening history, search local title/artist matching, empty search results, and playlist selection and playback with an unplayable item.
- Keep playlist writes local and scoped, retain the existing database/signing/profile identities, and verify physical playback separately from widget tests.
- Provider deep links use the existing official-client handoff. No Spotify catalog or streamed audio is built in simply because navigation looks familiar. Do not claim streaming parity, Premium entitlement, social features, or downloads that are not implemented.

## Integrated interface

- The compact shell owns Home, Search, Your Library and Studio. Sources and
  Taste & insights remain secondary. Search mood shortcuts enter a query; online
  lookup still needs the catalog button.
- The persistent transport opens the separate Now Playing view. Desktop transport
  includes seek and volume at wide sizes; phone transport shows live progress.
- Now Playing and full-screen lyrics reuse Codex's player work, with actual track
  artwork or a neutral empty state. Cached, embedded or attached lyrics work
  without a catalog lookup. Timed lyrics can follow playback and seek when tapped.
- No large editorial heroes or stock image masquerading as artwork. Preserve
  Android installation identity and the Windows library location.
- Not claimed: playlist-wide sequential queueing, drag-to-reorder, collaborative
  listening, Spotify streaming, or device-level audio verification.
