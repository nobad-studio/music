# NOBAD Music: design and acceptance plan

## Architecture

```
Android / Windows
  local files + selected exports ──► identity resolver ─► SQLite
  user-approved catalog queries ──► Digger ─► Critic ─► Curator
  context + taste graph ───────────────────────────────► ranker
  Flutter glass views ◄── Conductor ─► DJ ─► two native mpv decks
        │                                 │
        └─ lyrics clock ◄── playback ─────┴─► outcomes ─► Auditor
                                                   │
                 optional authenticated gateway ◄──┘
                 event log / handoff / offline CPU jobs
```

One person, independent device libraries, Windows 11 and Android. Media stays on its original device. The optional Python process runs on the laptop. Flutter controls native decoders through media_kit on both platforms to keep PCM handling off Dart's UI thread. Network tools are opt-in. Model output must never execute arbitrary commands or choose network endpoints.

## Module map and folder structure

- lib/main.dart owns navigation, interactions and approval screens.
- lib/agent.dart and catalog.dart implement taste weights, import filters, strategy scoring and starter metadata.
- lib/store.dart contains the authoritative SQL migrations, mappings, events and evaluation data.
- lib/services.dart handles approved provider requests. lib/vault.dart bridges device credential storage.
- lib/studio.dart contains player, local queue planning and lyric presentation. lib/lyrics.dart parses timed text.
- android and windows contain platform hosts. gateway contains the optional Python server and job workers. test contains client fixtures.
- Planned split as features grow is features/{library,player,discovery,analytics}, domain/{agents,identity}, infrastructure/{db,sync,providers}.

## Data and upgrades

See executable DDL in lib/store.dart and gateway/server.py. Upgrade a copy first, within a transaction, reading PRAGMA user_version. Reject future schemas. Preserve the original Crate JSON during import. A backup is necessary before downgrading. Device tokens and provider secrets stay outside the event log. Plays are immutable observations. Device-specific file paths must never be sent in event payloads.

## Risk register

| Risk | Guard and fallback |
|---|---|
| API removal, 429s or region restrictions | No dependence on remote playback. Apple search can fall back to the seed catalog. YouTube quota exhaustion leaves external search links. Spotify tokens expire and require replacement. User exports replace inaccessible history. |
| Last.fm and ListenBrainz availability | Local artist affinities and manual imports. Review provider attribution and terms before deployment. |
| Timed text rights or incorrect edition | Keep files private. Use user-supplied LRC or plain text when LRCLIB fails. Never scrape Genius, NetEase or protected streams. Review licensing before sharing or redistributing audio libraries. |
| Private identity data | Only explicit imports. Host clues do not prove registration. No password store or inbox scanning. Protect local database with device encryption. |
| Device performance | Use native decoding, bounded candidate lists and offline workers. Benchmark actual frame times before promising 60 fps. A translucent Flutter approximation cannot duplicate Apple's compositor. |
| Bad model changes | Hold out recent outcomes, keep previous version, track selection bias and sample counts. Manual rollback remains necessary for low volumes. |
| Network and job isolation | Default loopback. Require TLS or trusted tunnel for device traffic. Keep worker inputs under a dedicated media root. No public exposure by default. |

## Milestones and acceptance targets

These are targets, not a claim of completion. Each depends only on earlier foundations.

1. Import twice, preserve counts, exclude unrelated hosts, reconcile MBID / ISRC and fix spelling manually.
2. Play an owned file, seek and pause at desktop and phone widths. Validate reduced motion, contrast, headphones and lock-screen controls on devices.
3. Open local plain, LRC and enhanced LRC, tap to seek, adjust by 50 ms and reopen.
4. Replay positive and negative feedback, confirm exclusions, explain ranks and verify exploration quota across contexts.
5. Analyze known tones and click tracks. Compare audio and tag neighbours to held-out likes, including CLAP or MERT when installed.
6. Plan a five-song arc, replan on skips, check sleep fade and party-vote fairness.
7. Align an authorized fixture in a background job and measure drift against human ground truth. Validate fingerprint, translation and romanization separately.
8. Disconnect the network and confirm local discovery survives. Reject duplicates and repeat skips. Test regional presets, release radar, MusicBrainz relations, sample tracing, playlists and allow-listed blogs.
9. Listen to rendered transitions, measure phase and clipping, test Demucs vocal swaps and phrase alignment. External streams remain link-only.
10. Validate tool requests, reject unknown actions, confirm external operations, test local speech control, Historian facts and radio host volume.
11. Replay duplicate events offline, resume on a second device and revoke its token. Test conflicts, lost connectivity and VPN reconnect.
12. Replay a week chronologically, compare held-out hit rates, simulate regression and verify rollback. Report denominator and sample size.

## Extra modules by milestone

M1 covers privacy dashboard, personal account inventory and duplicate checks. Future inbox evidence should be manually selected signup exports only. M2 adds tray, mini-player, shortcuts, widgets and ambient mode. M3 adds lyric cards and artwork repair. M4 adds Wrapped, heatmap, evolution timeline and smart collections. M5 adds quality detection and auto-tagging. M8 adds plugin adapters, concert and release alerts. M10 adds voice control and playlist doctor. M11 adds cross-service export, playlist sync and opt-in taste twin comparison. Test each integration with fixture accounts before enabling writes.
