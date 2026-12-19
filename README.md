<p align="center">
  <img src="icon.png" width="160" alt="Ginkgo icon">
</p>

<h1 align="center">Ginkgo</h1>

<p align="center">
  A living ASCII tree that grows on your Mac desktop, behind your icons.
</p>

Ginkgo renders an animated, character-based tree directly onto your desktop
wallpaper layer — above the wallpaper, below your desktop icons — so it feels
like part of the desktop itself rather than a window floating on top of it.
It lives in the menu bar, costs almost nothing when the desktop is covered by
other windows, and is fully customizable: palette, character set, wind,
falling leaves, shimmer, glow, and more.

## Features

- Renders behind your desktop icons using Metal, at 30 or 60 fps
- Five built-in color palettes (Ginkgo, Maple, Sakura, Evergreen, Moonlight) plus a custom color
- Four character sets (Letters, Binary, Symbols, or your own custom text)
- Adjustable size, position, fullness, wind, falling leaves, shimmer, glow, brightness, and starfield
- Works across all displays, or just the main one
- Optional "Hide desktop icons" — tucks away every file and folder on your desktop
  while the tree is showing, and brings them back exactly where they were when it's off
- Global shortcut to show/hide: **⌃⌥⌘T**
- Menu bar toggle, "New tree" reseed button, and optional "Open at login"
- Automatically pauses rendering when the desktop is fully covered, to save CPU/GPU

## Requirements

- A Mac with Apple Silicon (arm64)
- macOS 14 (Sonoma) or later
- Xcode Command Line Tools (for the Swift compiler) — no full Xcode install needed

## Setup

1. Install the Command Line Tools if you don't already have them:

   ```sh
   xcode-select --install
   ```

2. Clone this repository:

   ```sh
   git clone https://github.com/Abhikritpatel/ginkgo.git
   cd ginkgo
   ```

3. Build the app:

   ```sh
   ./build.sh
   ```

   This compiles the Swift sources and produces `Ginkgo.app` right next to the
   script. No Xcode project, no external dependencies — just the compiler
   that ships with the Command Line Tools.

4. Launch it:

   ```sh
   open Ginkgo.app
   ```

   A tree icon appears in your menu bar. Click it to open the controls,
   right-click to quickly show/hide the tree.

   The first time you open it, macOS Gatekeeper may warn that the app is from
   an unidentified developer (it's built locally and ad-hoc signed by
   `build.sh`, not notarized by Apple). If so, right-click `Ginkgo.app` →
   **Open**, then confirm in the dialog that appears.

5. (Optional) Move `Ginkgo.app` to `/Applications` and enable **Open at login**
   from the controls panel if you want it to start automatically.

## Usage

- **Left-click** the menu bar icon to open the control panel (palette, tree
  shape, motion, light, and system settings).
- **Right-click** the menu bar icon, or press **⌃⌥⌘T**, to quickly toggle the
  tree on/off.
- **New tree** picks a new random seed for a different tree shape.
- **Reset** restores all settings to their defaults.

All settings are saved automatically and restored the next time you launch
the app.

## Rebuilding after changes

If you edit anything in `Sources/`, just rerun:

```sh
./build.sh
```

It rebuilds `Ginkgo.app` from scratch and re-signs it.

## Project structure

```
Sources/
  main.swift          App entry point, menu bar item, window/desktop management
  Renderer.swift       Metal rendering of the tree
  Scene.swift          Tree generation and animation logic
  Settings.swift        Persisted settings model and palettes/character sets
  ControlCentre.swift    SwiftUI control panel
build.sh               Builds Ginkgo.app with swiftc — no Xcode project needed
Ginkgo.icns             App icon
```

## Uninstalling

Quit the app, delete `Ginkgo.app`, and (if enabled) remove it from
**System Settings → General → Login Items**. Settings are stored in the
standard macOS app preferences location and can be cleared with:

```sh
defaults delete local.ginkgo.desktop
```

## License

MIT — do whatever you like with it.
