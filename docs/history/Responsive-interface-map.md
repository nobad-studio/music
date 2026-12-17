# NOBAD Music: responsive screen and state map

> This is the design target, not a release checklist. See [the current player and library UX contract](../Player-UX-contract.md) for what shipped in the integrated interface.

## Design system
Near-black canvas, neutral raised surfaces, warm white type. Use the official reversed NOBAD wordmark only for launch/brand moments, and the square mark in chrome. Artwork is the loudest visual, with orange reserved for chosen or actionable states. Keep plain controls legible at all times. Use 4 px spacing units, restrained radius, one deliberate glass layer, keyboard focus rings, semantic selection and 48 px control targets. Platform font fallback handles multilingual text without new font downloads. Fallback artwork is a type composition, not a fake album. Any artwork tint must pass contrast before it influences chrome.

## Navigation and screen design
Phone means 360–430 px (one column with sticky player/nav); tablet means 600–900 px (rail where width permits, adaptive detail); desktop means 1100+ px (sidebar, content, optional contextual column, and full-width transport). Screen specifications below describe target layouts, not a claim that every item exists.

| Surface | Phone | Tablet | Windows | Loading, empty, error, offline |
|---|---|---|---|---|
| Home / Discover | Editorial header, quick plays, swipeable shelves | Editorial header beside recent plays | Wide editorial lead, shelves and contextual panel | Skeleton only when fetching; import/find CTA when empty; local suggestions remain; show retry only for unavailable sources |
| Search | Full-width field, recent and mood chips | Filters beside results | Ctrl+K entry and keyboard-first results | Retain query; distinguish no matches, provider failure and local results |
| Library | Filter row, scannable rows, grid toggle | List and selection details | Filterable list/grid, optional details | Expose import/rescan; local library usable offline and after provider failures |
| Playlist | Title, count, then tracks | List and preview | Editable table with context actions | Empty add action, retain content while refreshing, local edits survive offline |
| Album / Artist | Artwork and metadata above tracks | Art on left, contents right | Wide hero and credit/detail column | Metadata placeholder, no broken-image box; retry credits alone; owned tracks still play |
| Now Playing | Tall art and thumb-reachable transport | Larger art beside time/lyrics/queue | Broad player canvas, inspector optional, persistent transport | No fake time or art, add-file CTA, report decoder error, retain local controls |
| Lyrics | Line focus and seek with readable controls | Lyrics beside art | Full view or inspector | Show source/loading, plain-text fallback, no fake timestamps, cached lyrics offline |
| Queue | Draggable sheet with accessible move actions | Queue alongside player | Dedicated side panel | Separate editable local queue from external playback; explicit end-of-queue |
| Auto DJ | Dial and upcoming entries | Mix timeline beside settings | Timeline and controls visible together | Fill with valid local tracks only; explain missing BPM/key rather than estimate silently |
| Taste Map / Analytics | List alternative to graph/cards | Graph and detail | Interactive map plus keyboard-accessible detail | Explain insufficient history, provide import action; summary computed locally |
| Settings / Sources | Group by Playback, Appearance, Data | Category rail | Searchable settings, compact forms | Keep local permissions and remote sign-in distinct; explicit revoked/disconnected states |
| Onboarding | Three optional steps, Skip available | Compact centered flow | No forced modal for existing users | Proceed without providers and preserve imports after errors |
| Desktop mini-player | Use compact in-app player | Use compact in-app player | Dockable artwork, transport, current position | Empty state with open-main action; device state stays explicit |
| Android widget | Platform widget sizes, artwork/title/control | Same widget with wide breakpoint | Not applicable | Show no playback and open-app action; no provider sign-in from widget |

## Components and motion
Use honest empty content, focus-visible controls, status text that does not induce layout shifts, and the same route IDs across layouts. Mini-to-full player and lyrics are separate follow-on work unless verified in the same candidate. Use no animation on startup; honor reduced motion for decorative transitions. Reserve demand-driven artwork blur for a bounded panel; disable it for high contrast/low-effect settings. Use the app’s current playback/state stack rather than changing storage, signing, or platform identities for copy changes. Frame-rate claims require measurement on the actual devices.
