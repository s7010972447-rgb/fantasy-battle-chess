# Fantasy Battle Chess

Medieval fantasy chess for Android, built with **Godot 4.7.2** — Modern
High-End Pixel Art, two kingdoms (Light and Shadow), eight animated arenas,
dragons, cinematic per-weapon capture combat, and official FIDE chess rules
(combat animation is cosmetic only; the engine decides every move).

- Game project: [`game/`](game/) (`project.godot`, package
  `com.thronex.fantasybattlechess`)
- Current version: see [`version.json`](version.json) (source of truth for
  releases; the release workflow fills `download_url`/`sha256` in the
  published copy)
- Arabic UI (RTL) and English (LTR)

## Releases

Official APKs are published only through
[GitHub Releases](https://github.com/s7010972447-rgb/fantasy-battle-chess/releases)
by the manually triggered / `v*`-tag workflow in
[`.github/workflows/release.yml`](.github/workflows/release.yml). Ordinary
commits never publish a release. The game polls
`https://github.com/s7010972447-rgb/fantasy-battle-chess/releases/latest/download/version.json`
for updates, verifies the APK SHA-256 after download, and opens the official
Android installer (no silent installs).

> Note: binary art/audio assets are not all mirrored in this repository yet;
> this repo currently carries the game code, configuration, release pipeline
> and version metadata.
