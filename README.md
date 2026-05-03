# Klippy

A lightweight macOS menu bar app that keeps your last 10 clipboard entries (5 recent + 5 pinnable) one click away.

Built with Swift 6 + AppKit + SwiftUI. No Electron, no Node, no sandbox — a native arm64 binary that wakes the CPU ~6× less often than a naive polling implementation.

---

## How it works

Klippy sits in the menu bar. Click the **K** icon (or press `⌘⇧K` from anywhere) → a popover shows up to 10 clipboard entries split into two sections: **Pinned** (up to 5, persist through Clear) and **Recent** (up to 5, rotate as new items arrive). Click any card to copy it back. Hover a card to pin/unpin it using the button in the bottom-right corner. "Clear Recent" wipes only the recent list; pinned entries are unaffected.

Clipboard monitoring is done by polling `NSPasteboard.changeCount` every 1 second (with a 0.5 s timer tolerance so macOS can coalesce the wakeup with other system timers). There is no native change-notification API for the general pasteboard, so polling is the correct approach — used by every major clipboard manager on macOS.

---

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| `⌘⇧K` | Open / close Klippy from any app (global) |
| `⌘1` – `⌘5` | Copy recent item 1–5 (when popover is open) |
| `⌘6` – `⌘9` | Copy pinned item 1–4 (when popover is open) |
| `⌘Q` | Quit Klippy |

The global `⌘⇧K` shortcut is registered via the Carbon `RegisterEventHotKey` API, which works system-wide without requiring Accessibility permission from the user.

---

## Project structure

```
ClipboardHistory/
├── Package.swift                        ← Swift Package Manager manifest
├── Sources/
│   └── Klippy/
│       ├── main.swift                   ← NSApplication entry point
│       ├── AppDelegate.swift            ← composition root, owns lifecycle
│       ├── ClipboardMonitor.swift       ← pasteboard polling, pinned/recent state
│       ├── HotkeyManager.swift          ← global ⌘⇧K via Carbon RegisterEventHotKey
│       ├── StatusBarController.swift    ← NSStatusItem, NSPopover, menu-bar icon
│       └── HistoryView.swift            ← SwiftUI grid UI (cards, pin buttons, footer)
├── packaging/
│   ├── Info.plist                       ← app bundle metadata
│   ├── make-icon.swift                  ← generates AppIcon.icns at all sizes
│   └── package.sh                       ← end-to-end: build → bundle → sign → DMG
└── dist/                                ← build output (not committed)
    ├── Klippy.app
    └── Klippy-1.0.dmg
```

---

## Architecture

### Entry point — `main.swift`

`@main` on `AppDelegate` conflicts with `main.swift` in SPM (two entry points). The explicit `main.swift` approach is used instead:

```swift
let app = NSApplication.shared
app.setActivationPolicy(.accessory)   // hide from Dock, must be before app.run()
let delegate = AppDelegate()
app.delegate = delegate
app.run()
```

`setActivationPolicy(.accessory)` must be called before `app.run()`. Calling it inside `applicationDidFinishLaunching` is unreliable on macOS 14+.

### `AppDelegate`

Owns strong references to both long-lived objects. Without these references both objects would be deallocated immediately after `applicationDidFinishLaunching` returns.

### `ClipboardMonitor`

`@Observable` (macOS 14+) so SwiftUI auto-subscribes to state changes without manual bindings or `@Published`. Maintains two separate arrays:

- `pinned: [ClipboardEntry]` — max 5, never cleared by "Clear Recent", reordered by `togglePin(id:)`
- `recent: [ClipboardEntry]` — max 5, rotates as new items arrive, cleared by `clearHistory()`

`ClipboardEntry` is a struct with a stable `UUID` identity and the copied `text`.

Key implementation notes:

- **`lastChangeCount` seeded at `start()`** — prevents re-ingesting whatever was on the clipboard before Klippy launched.
- **`RunLoop.main.add(timer, forMode: .common)`** — without `.common`, the timer fires in `.default` mode only. When the user opens the popover, AppKit switches to `.eventTracking` mode, pausing `.default` timers. `.common` covers both.
- **`MainActor.assumeIsolated`** in the timer closure — the class is `@MainActor`-isolated, and since the timer fires on `RunLoop.main`, the assumption is always correct. This keeps Swift 6 strict-concurrency satisfied.
- **Timer tolerance of 0.5 s** — allows macOS to batch this wakeup with other system timers, significantly reducing power use at no perceptible cost.
- **Pinned entries are skipped during polling** — if a newly copied string already exists in `pinned`, it is ignored to avoid duplication across sections.

### `HotkeyManager`

Registers the global `⌘⇧K` shortcut using Carbon's `RegisterEventHotKey`. This is the correct API for global hotkeys on macOS — it works without Accessibility permission (unlike `CGEventTap`) and fires via the Carbon event system on the main thread. A C-compatible callback uses an `Unmanaged` context pointer to bridge back into the Swift object and invoke `onActivate`.

### `StatusBarController`

Owns the `NSStatusItem`, `NSPopover`, and `HotkeyManager`. The menu-bar icon is a custom **programmatic template image**: a filled rounded square with a "K" glyph knocked out via `NSGraphicsContext.compositingOperation = .destinationOut`. Being a template image, macOS auto-tints it to match the current menu-bar appearance (light, dark, highlighted).

Click / hotkey behaviour:
- Menu-bar click or `⌘⇧K` → `popover.show(relativeTo:of:preferredEdge:)` + global mouse event monitor for clicks outside
- Second click, `⌘⇧K` again, or outside click → `popover.performClose` + remove event monitor

### `HistoryView` (SwiftUI)

A 2-column `LazyVGrid` of `ClipboardCard` views inside a fixed-width (380 pt) `VStack`. The popover uses `NSHostingController` with `sizingOptions: [.preferredContentSize]` so it auto-sizes to the SwiftUI view's intrinsic size.

`ClipboardCard` features:
- Hover highlight — `onHover` drives border color and icon visibility
- **Top-right**: copy icon (`doc.on.doc`) on hover; green checkmark (`✓`) for 0.9 s after copying
- **Bottom-right**: pin/unpin button on hover (always visible on pinned cards); disabled with tooltip when pinned slots are full
- Pinned cards use an orange badge with a pin icon; recent cards use a numbered blue badge matching their `⌘N` shortcut
- `⌘1`–`⌘9` keyboard shortcuts applied via an invisible overlay `Button` with `.keyboardShortcut` — active whenever the popover window is key

---

## Building

Requirements: macOS 14+, Swift 6 (Xcode CLI tools or full Xcode).

```bash
# Debug build (fast compile)
cd ~/Documents/ClipboardHistory
swift build

# Release build (optimised, smaller — use for packaging)
swift build -c release

# Run directly
.build/release/Klippy
```

The `LSUIElement = true` key in `Info.plist` (used only in the app bundle) suppresses the Dock icon at the bundle level. In the raw SPM binary, `setActivationPolicy(.accessory)` in `main.swift` does the same.

---

## Packaging a distributable release

Everything lives in `packaging/`. Run the end-to-end script:

```bash
./packaging/package.sh
```

This does five things in sequence:

1. **`swift build -c release`** — compiles the release binary into `.build/release/Klippy`
2. **`swift packaging/make-icon.swift`** — renders the Klippy badge at all 10 sizes Apple requires (16 → 1024 px, including @2x variants), saves them into `packaging/Klippy.iconset/`, then calls `iconutil -c icns` to produce `packaging/AppIcon.icns`. Skipped if `AppIcon.icns` already exists.
3. **Assemble `dist/Klippy.app`** — creates the bundle structure (`Contents/MacOS/`, `Contents/Resources/`), copies the binary, `Info.plist`, and `AppIcon.icns` into place.
4. **`codesign --deep --force --sign -`** — ad-hoc signs the bundle (free, no Apple Developer account required). Users see a one-time Gatekeeper warning on first launch and dismiss it with right-click → Open.
5. **`hdiutil create`** — produces `dist/Klippy-1.0.dmg` with a `/Applications` symlink for drag-to-install.

### Bumping the version

```bash
VERSION=1.1 ./packaging/package.sh
```

Also update `CFBundleShortVersionString` and `CFBundleVersion` in `packaging/Info.plist` to match.

### Regenerating the icon

Delete `packaging/AppIcon.icns` then re-run `package.sh` — it will be rebuilt automatically. Or run the script standalone:

```bash
swift packaging/make-icon.swift
```

---

## Distribution

1. Push source to a GitHub repo
2. Create a GitHub Release tagged `v1.0`
3. Attach `dist/Klippy-1.0.dmg` as a release asset
4. Share the download link

**User install flow:** Download DMG → double-click → drag Klippy to Applications → right-click → Open (first launch only, dismisses Gatekeeper warning) → Klippy appears in the menu bar.

---

## Upgrading to notarized distribution (optional)

Notarization removes the Gatekeeper warning entirely. Requires an Apple Developer Program membership ($99/year).

Steps at a high level:
1. Replace `--sign -` in `package.sh` with `--sign "Developer ID Application: Your Name (TEAMID)"`
2. After signing, run `xcrun notarytool submit dist/Klippy-1.0.dmg --apple-id ... --wait`
3. On success: `xcrun stapler staple dist/Klippy-1.0.dmg`

---

## Future ideas

- **Homebrew Cask** — once a DMG is hosted on GitHub Releases, submit a PR to [homebrew-cask](https://github.com/Homebrew/homebrew-cask): `brew install --cask klippy`
- **Sparkle** — in-app update framework; users get notified of new releases without re-downloading manually
- **Configurable history size** — a settings popover to choose between 3, 5, 10 items per section
- **Customisable global shortcut** — let users rebind `⌘⇧K` to their preferred key combo
- **Rich-text / image support** — extend `ClipboardMonitor.poll()` to handle `NSPasteboard.PasteboardType.rtf` and `.tiff` (store thumbnails for images to keep memory bounded)
- **Search** — type to filter history cards while the popover is open
