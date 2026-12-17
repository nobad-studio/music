# NOBAD Music development

- Use the current repository and check git status, the origin, and the branch
  before editing. Make coordinated changes on a review branch and preserve
  any existing work. The default branch is the stable baseline.
- Read [project structure](docs/Project-structure.md), the [player contract](docs/Player-UX-contract.md)
  and the [Figma review scope](docs/Figma-Flutter-review.md).
- Keep generated binaries out of Git. Save local packages in dist.
- Retain Android package/signing identity and the Windows application support
  identity. Existing data, provider and audio hooks are not design fixtures.
- Run flutter analyze lib test and flutter test. Report build, launch, and
  physical playback checks separately.
