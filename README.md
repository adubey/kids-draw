# Kids Draw

<img src="icon.png" width="128" align="right" alt="Kids Draw icon">

A simple, full-screen drawing app for preschoolers on macOS, in the spirit of a whiteboard.

## Features

- **Big color buttons** — red, orange, yellow, green, blue, purple, pink, brown, black.
- **Rainbow mode** — the line smoothly cycles through the rainbow as you draw.
- **Sparkle mode** — a toggle that scatters glittering stars around the line, on top of any color.
- **Eraser** and **Clear**.
- **Slowed pointer** — little hands move fast, so the app uses its own pointer that moves slower
  while drawing (and a bit faster when just moving around). It can't leave the window.
- **Grown-up buttons** (top-right, press and hold): 🖨️ print the drawing (1 s) and ✕ quit (2 s).
  `Cmd+Q` also quits, and `Cmd+Tab` hands the normal mouse back.

## Build and run

Requires macOS and the Xcode command line tools (`xcode-select --install`).

```sh
./build.sh
open "Kids Draw.app"
```

If macOS blocks the unsigned app, right-click it and choose **Open**.

## Tweaking

At the top of `main.swift`:

| Constant | Meaning |
| --- | --- |
| `pointerSpeed` | pointer speed when not drawing (1.0 = normal) |
| `drawingPointerSpeed` | pointer speed while drawing |

## Icon

`tools/make_icon.swift` generates the icon. To regenerate `AppIcon.icns`:

```sh
swiftc tools/make_icon.swift -o /tmp/make_icon
/tmp/make_icon /tmp/AppIcon.iconset
iconutil -c icns /tmp/AppIcon.iconset -o AppIcon.icns
```
