# Tessera

A native macOS window tiler whose layout engine is written in
[Faber](https://faberlang.dev) 1.35.0 (released 2026-12-10).

- **Menu bar item**: every action, with its shortcut, one click away.
- **App window**: apply any action, record new shortcuts, preview every
  layout, and change settings (gaps, main-window width, launch at login).
  While the window is open Tessera has a Dock icon. Closing the window
  turns it back into a menu-bar-only app.
- **Global hotkeys**: work while any other app is in front.

## Build and run

Requires macOS 15 or later on Apple silicon, Xcode (for `swiftc`), and
Faber 1.35.0:

```bash
./scripts/install-faber.sh    # once: Faber 1.35.0 into ~/.faber; add ~/.faber/bin to PATH
./build.sh                    # tests the engine, then builds build/Tessera.app
open build/Tessera.app
```

On first launch, allow Tessera under **System Settings › Privacy & Security ›
Accessibility**. Without that permission macOS won't let any app move other
apps' windows. Hotkeys work without it, but window actions don't.

Copy `build/Tessera.app` to `/Applications` if you want to keep it.

> **Rebuilding resets the permission.** `build.sh` signs ad hoc by default,
> so every build looks like a new app to macOS. After a rebuild, remove
> Tessera from the Accessibility list and add it again. Signing with a
> stable identity avoids this:
> `SIGN_IDENTITY="Apple Development: …" ./build.sh`.

## Default shortcuts

`⌃⌥` (Control-Option) plus:

| Key | Action | Key | Action |
| --- | --- | --- | --- |
| ← → ↑ ↓ | Halves (repeat to cycle ½ → ⅔ → ⅓) | U I J K | Quarters |
| D F G | First, center, last third | E T | First, last two thirds |
| ↩ | Maximize | ⇧↩ | Almost maximize |
| C | Center | ⌫ | Restore the previous frame |
| ⌘← ⌘→ | Previous / next display | Space | Show the Tessera window |
| ⇧1 … ⇧5 | Tile every window on the screen: columns, rows, grid, main + stack, stack all | | |

To change a shortcut, click it in the window and press a new one. Esc
cancels, and ⌫ turns the shortcut off. If another app already owns a
combination, its button turns red.

## How it fits together

```
core/                 Faber package: the tiling engine
  src/geometry.fab    Rect, gap-aware cells, centring, display translation
  src/layouts.fab     snap targets (with cycling) and tiling layouts
  src/hotkeys.fab     "ctrl+opt+left" ⇄ Hotkey, display labels (⌃⌥←)
  src/actions.fab     the action catalogue and default shortcuts
  src/main.fab        demo entry point (`faber run core`) and tests
app/Sources/          Swift host: AppKit and SwiftUI, Accessibility, Carbon hotkeys
build.sh              Faber → Swift → one native binary → Tessera.app
```

Faber 1.35 has no foreign-function interface, so Faber code can't call AppKit
or the Accessibility API directly. Instead, `build.sh` runs
`faber build core --target swift`, which turns each Faber module into a Swift
namespace (`Geometry`, `Layouts`, `Hotkeys`, `Actions`). It then compiles
that output and Faber's Swift runtime into the same binary as the host. All
layout math, hotkey parsing and the action list live in Faber. The Swift side
reads and moves windows, registers hotkeys and draws the UI.

Work on the engine without building the app:

```bash
faber test core   # 10 engine tests
faber run core    # prints every layout
```

## Faber 1.35 quirks this code works around

Each workaround is commented where it appears in the source:

- The Swift backend rejects selective imports (`import from "./x" let { a }`)
  with E1741, so the core uses namespace imports (`import from "./x"`).
- It can't emit `list.join`, or a `split(...)` call used directly as a `for`
  sequence. `hotkeys.fab` builds strings by hand and binds the list first.
- With selective imports, a module that uses a function returning an imported
  class must also import that class, or the compiler stops with E0050.
- The emitted runtime uses `Int128`, which needs macOS 15, so Tessera targets
  macOS 15 or later.
- A `kind = "lib"` package needs a `[library]` table that isn't documented,
  so the core stays a `bin`. `build.sh` removes the generated `Main.main()`
  call so the app supplies the entry point.

## License

MIT. See [LICENSE](LICENSE).
