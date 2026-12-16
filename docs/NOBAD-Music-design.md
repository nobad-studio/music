# NOBAD Music design

## Principles and references

Album art and the current recording drive the mood. Keep the permanent interface charcoal, use Kinetic Orange for brand and focus, and give artwork space to supply the changing color. A light plate keeps the supplied transparent, dark-lettered NOBAD wordmark legible. Use familiar music navigation patterns, clear transport controls, and quiet visual treatment for secondary actions.

## Tokens and accessibility

Use charcoal `#171717`, Kinetic Orange `#FF4D00`, wordmark plate `#F8F5F2`, and near-white text `#F8F7F5`. Pair orange controls with charcoal labels. The shared Dart tokens supply brand colors and text; the existing player continues to derive colors from album art. Use a 4 px spacing scale, rounded corners at 8, 16 and 24 px, and system typography with fallbacks for Devanagari, Gurmukhi, Japanese and Korean. Keep interactive targets at least 48 logical pixels and allow controls and labels to wrap under text scaling.

## Information architecture

Discover starts music exploration. Library owns tracks, playlists and imports. Studio contains the player, queue, lyrics and DJ. Agent contains taste and learning views. Sources contains connections, sync, privacy and settings. On desktop the sidebar exposes these destinations. On phone and tablet use the adaptive navigation already in the app until the new glass navigation slice is built.

| Screen | Phone 360–430 px | Tablet 600–900 px | Desktop 1100 px and up |
|---|---|---|---|
| Startup and onboarding | Centered brand, then one scrollable step | Centered brand, roomy step card | Centered brand, centered setup card |
| Home, Search, Discover | Search and vertical track sections | Search above two-column sections | Search and results beside sidebar |
| Library, Playlist, Album, Artist | Filter row above list, detail opens a page | List and selected detail | List, detail and optional inspector |
| Now Playing and desktop mini-player | Bottom transport expands into artwork and controls | Player beside queue or artwork | Persistent bar, full player and floating mini-player |
| Lyrics and Queue | Large active lyric, or list with accessible reorder controls | Two-pane player and lyrics or queue | Side panel with expandable full view |
| DJ console | Modes and vertical upcoming transitions | Timeline and mode controls | Timeline, deck controls and track inspector |
| Taste Map and Analytics | Scannable cards and a gesture-safe canvas | Chart plus context column | Chart, inspector and timeframe controls |
| Settings and Android widget | Grouped settings; resizable native widget | Grouped settings in two panes | Sidebar and settings content; system tray |

Across screens, loading reserves the layout with a progress affordance where appropriate. Empty state leads to one action such as choosing music or connecting a source. Error state retains the previous view and offers retry. Offline state keeps local music, cached lyrics and queued edits accessible. Provider-dependent actions show their connection requirement.

## Components and motion

Use one set of track rows, cover cards, artist avatars, chips, tabs, queue rows, waveform controls, lyric lines, dialogs, menus and status messages. Keyboard focus and names for icon-only actions must survive glass effects. Use a solid surface when contrast, reduced motion or rendering performance needs it. Keep startup static and tied to real initialization. Later navigation and mini-player work can use short position and opacity transitions, with immediate layout changes for reduced motion. Current lyrics retain tap-to-seek and word highlighting; a later pass adds responsive typography and scrolling.

## Delivery status

| Slice | Scope |
|---|---|
| Branding and startup | Official logo, app name, startup colors, and Windows and Android display resources. The storage and authentication identifiers remain compatible with the previous builds. |
| Glass navigation | Integrated phone component with keyboard focus, selected state, and a lower-cost frosted treatment. |
| Mini-player expansion | Follow-on shared-artwork transition and accessible alternatives. |
| Lyrics | Follow-on adaptive full-screen treatment, timing and controls. |
| Other screens | Use the responsive specifications above as implementation targets; the current feature audit tracks available behavior. |

The [project structure](Project-structure.md) maps Flutter, platform runners and the optional gateway. The [feature audit](Feature-audit.md) records the current product capabilities.
