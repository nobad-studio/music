# NOBAD Music design system

## Brand

NOBAD Music uses the official NOBAD Studio wordmarks and square mark, with warm
orange accents adapted for contrast in light and dark themes. NOBAD Music is
the product name. The Android package ID and Windows library identity stay
unchanged.

## Tokens and typography

The canonical values live in `lib/design/tokens.dart` and `lib/design/theme.dart`.

- Spacing follows a 4 px grid: 4, 8, 12, 16, 20, 24, 32 and 48 px.
- Radii are 4 px for chips, 6 px for small artwork, 8 px for cards, 12 px for sheets and dialogs, and fully round only for play controls and avatars.
- Page, card, hover and selected surfaces use separate neutral ramp steps.
- Inter is the bundled UI family; Instrument Sans is used for display headings. Noto Sans fallback families cover Devanagari, Gurmukhi, Japanese and Korean.
- Times and other numeric playback values use tabular figures.
- Dark is the default theme; light uses a coordinated neutral ramp and a darker accent.

Glass is reserved for navigation and the mini-player; sheets and context menus use translucent or solid surfaces where platform rendering requires it. Scrolling content uses calm, opaque surfaces. Motion respects reduced-motion settings.

## Responsive layout

| Width | Navigation and content |
|---|---|
| Phone, 360–430 px | Four destinations (Home, Search, Library, DJ), with secondary destinations under More; compact player and scrollable content |
| Tablet, 600–900 px | 72 px rail and two-pane content |
| Desktop, 1100 px and up | 240 px sidebar, readable center pane, optional 320 px inspector, persistent player |

The Windows app retains existing media-key and tray integrations. Minimum window size, system behavior and Android adaptive icon rendering are controlled by platform runners rather than Flutter widgets alone.

## Accessibility and states

Interactive targets are at least 44 px on phones and 32 px on desktop. Components provide visible focus, disabled/selected distinction, accessible names and keyboard interaction. Text can scale to 200% without fixed-height clipping. Loading uses layout-shaped skeletons; empty states point to one action; errors retain context and offer retry; offline states preserve local playback and cached data.

Album artwork is cached by Flutter’s image cache, fades in, preserves its aspect ratio and falls back to a deterministic title-based gradient. A restrained tint may follow the current artwork; primary text and controls remain theme-coloured.

## Scope note

This refresh changes presentation and labels while preserving playback, sync, persistence and existing page IDs. The current application does not implement every proposed standalone screen (for example onboarding, artist/album detail and a taste-map canvas); those are not simulated as functional features here.

See the [project structure](Project-structure.md) and [feature audit](Feature-audit.md) for existing capabilities.
