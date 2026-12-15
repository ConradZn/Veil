<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="assets/icon-macos-dark.png?v=15" /><img src="assets/icon-macos-light.png?v=15" width="128" height="128" alt="Veil Icon" /></picture>
</p>

<h1 align="center">Veil</h1>

<p align="center">
  <strong>Hide stubborn menu bar icons with a checkbox and make your macOS menu bar transparent.</strong>
</p>

<p align="center">
  <a href="https://conradzn.github.io/Veil/">Website</a> ·
  <a href="https://github.com/ConradZn/Veil/releases/latest">Download</a> ·
  <a href="#features">Features</a> ·
  <a href="#build">Build</a>
</p>

<p align="center">
  <img src="docs/screenshots/preview.png?v=21" width="880" alt="Veil Menu Bar Popover and Transparent Bar" />
</p>

## Features

- **Checkbox icon hider (zero gaps)** — click `V`, uncheck any running menu bar app, and Veil slides it out of sight cleanly so the remaining icons compact automatically.
- **Peek hidden anytime** — right-click `V` (or click *Peek Hidden*) to reveal hidden icons for 8 seconds whenever you need them.
- **True transparent menu bar** — replaces macOS's frosted grey bar with a Retina wallpaper strip and crisp native menu titles, auto-hiding in fullscreen and adapting to resolution, HiDPI, Dark/Light, and wallpaper changes.
- **16 languages** — `EN`, `CS`, `SK`, `DE`, `FR`, `ES`, `IT`, `PL`, `PT`, `NL`, `SV`, `TR`, `UK`, `JA`, `KO`, `ZH` (auto-detected from macOS language or region).
- **Tiny native Swift binary** — ~600 KB, macOS 12 Monterey through macOS 15 Sequoia, MIT license.

## Requirements

- macOS 12 Monterey – macOS 15 Sequoia
- Accessibility permission (prompted once inside the popover)

## Build

```bash
git clone https://github.com/ConradZn/Veil && cd Veil && ./build_app.sh
```

## License

MIT © 2026 ConradZn
