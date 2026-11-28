# RedactBox 2.1

The instant privacy layer for macOS screen sharing, streaming and recording. Press a hotkey and a box
covers names, emails, API keys, DMs or a whole window. Boxes can follow a window as it moves.

<img src="docs/redacted-example.png" alt="RedactBox solid boxes covering network details in a screenshot" width="380">

*Network details covered with Solid Black boxes before publishing.*


**Fully offline.** No network access, no analytics. Nothing on your screen is ever saved, and boxes
and pins are gone when you quit.

## Quick start
- Click the menu bar icon to drop a box in the middle of the screen. Right-click (or ⌥/⌃-click) the icon for the menu.
- Press **⌃⇧R** to drop a box under the mouse pointer. It's selected right away, so the arrow keys move it.
- Drag to move, drag an edge or corner to resize, right-click a box for its style, shape and opacity.

## Global hotkeys (Control + Shift)
| Keys | Action |
|---|---|
| ⌃⇧R | Drop a box under the cursor |
| ⌃⇧1 / 2 / 3 | Reshape the active box (or drop a new one) as **Pill** 180×36 (names, avatars) / **Strip** 480×22 (code lines, URL bars) / **Square** 64×64 (profile pictures) |
| ⌃⇧W | Cover the window under the cursor |
| ⌃⇧F | Cover the front app's window |
| ⌃⇧P | Pin or unpin the active box to the window under it |
| ⌃⇧H | Hide or show all boxes |
| ⌃⇧⌫ | Clear all boxes |

If another app already owns a combo, Settings shows "in use by another app".

**With a box selected** (just dropped, or clicked): arrows nudge 1pt, ⇧ makes it 10pt, ⌥+arrows resize.
⌘D duplicates, ⌫ deletes, Tab selects the next box, and Esc/Return finishes and hands the keyboard back to your app.
Hold ⌘ while dragging to snap to window and screen edges.

## Styles
| Style | Notes |
|---|---|
| **Solid Black** (default) | True, irreversible redaction. Use it for anything secret. |
| Solid White, Corporate Gray (#8E8E93) | Opacity 50–100% (Settings or right-click › Opacity). |
| Frosted Glass | Native macOS material. Looks great; light text can still show through. |
| Gaussian Blur / Pixelate | Polished for tutorials. Needs Screen Recording permission (see below). **Not for secrets:** short text can sometimes be reconstructed from blur or pixelation. The first time you pick one, a tip says so. |

Blur and Pixelate grab the area behind the box (RedactBox's own windows are excluded) about 8 times a
second, at half resolution, and blur it in memory. Frames are never written to disk. Until the first
frame arrives, or without permission, the box stays solid dark gray, so nothing leaks.

## Window pinning
Put a box over part of a window and press ⌃⇧P (or right-click › Pin). The box then:
- follows the window 30 times a second as it moves or resizes. A box covering the whole window resizes with it. A box in the right third keeps its distance from the right edge, and one near the bottom keeps its distance from the bottom (handy for status bars). Anything else sticks to the top-left.
- hides when the window is minimized, its app is hidden, or the window moves to another Space, and comes back when the window does.
- unpins and flashes orange 3 times if the window closes. The box stays where it was.

Limits: a pinned box floats above everything, including windows that overlap the pinned one. After an
un-minimize it can take up to about 33ms to reappear. Pins are not saved.

## Clean captures
Box windows show no selection chrome by default, and flashes are opaque, so nothing underneath is
revealed. An optional selection outline is in Settings; it would appear in recordings.

## Stream Deck / Shortcuts: URL scheme
`redactbox://new?preset=pill|strip|square`, `redactbox://pill`, `strip`, `square`, `window`, `front`,
`pin`, `hide`, `show`, `toggle`, `clear`. Browsers ask before they open custom URL schemes.

## Permissions
- **Accessibility:** not needed. Hotkeys use the Carbon hotkey API and window matching uses window bounds only.
- **Screen Recording:** only for Blur and Pixelate. macOS asks once, the first time you pick one. Settings shows the status and has a button to open the privacy pane.
- **Launch at Login:** toggle it in Settings (uses SMAppService).

## Settings (⌘,)
Default style, default box size (260×70), solid opacity (applied live), selection outline, Launch at
Login, permission status and the hotkey list.

## Build
```
./build.sh                       # swiftc → build/RedactBox.app, ad-hoc signed, copied to ~/Applications
open ~/Applications/RedactBox.app
~/Applications/RedactBox.app/Contents/MacOS/RedactBox --selftest   # headless checks → /tmp/redactbox-selftest.txt
```
Requires macOS 14+ on Apple silicon. Each rebuild changes the ad-hoc signature, so macOS may reset the
Screen Recording grant. Re-enable it if Blur or Pixelate turn solid.

## Roadmap
OCR scan for personal data (on-device Vision, see `Sources/Future.swift`), a "Flash Redact" check before
recording, snapping to lines of text, app icon and branding, licensing and updates.

## 2.1 (Nov 4, 2026)
- Dock icon (on by default) with a real app icon. Toggle in Settings › "Show RedactBox in the Dock"; off = menu-bar-only, applies instantly.
- Clicking the Dock icon opens Settings; right-click the Dock icon for the full menu.
- Left- or right-clicking the menu bar icon now opens the menu (it no longer drops a box). New boxes: ⌃⇧R or New Box.
- Icon is generated at build time by Tools/MakeIcon.swift (build/AppIcon.icns).

## License
MIT. See [LICENSE](LICENSE).
