import Cocoa

// MARK: - Settings

/// How much the on-screen pointer moves compared to the real mouse/trackpad.
/// 1.0 = normal speed. Lower = slower, easier for little hands.
let pointerSpeed: CGFloat = 1.0          // when not drawing
let drawingPointerSpeed: CGFloat = 0.5   // while the button is held and drawing

let toolbarHeight: CGFloat = 112
let buttonSize: CGFloat = 72
let buttonGap: CGFloat = 16

// MARK: - Model

enum Mode: Equatable {
    case solid(Int)      // index into palette
    case rainbow
    case eraser
}

enum Button {
    case color(Int)
    case rainbow
    case sparkle
    case eraser
    case clear
}

let palette: [NSColor] = [
    NSColor(srgbRed: 0.93, green: 0.18, blue: 0.20, alpha: 1), // red
    NSColor(srgbRed: 1.00, green: 0.55, blue: 0.10, alpha: 1), // orange
    NSColor(srgbRed: 1.00, green: 0.85, blue: 0.10, alpha: 1), // yellow
    NSColor(srgbRed: 0.20, green: 0.75, blue: 0.30, alpha: 1), // green
    NSColor(srgbRed: 0.15, green: 0.55, blue: 0.95, alpha: 1), // blue
    NSColor(srgbRed: 0.60, green: 0.30, blue: 0.85, alpha: 1), // purple
    NSColor(srgbRed: 1.00, green: 0.45, blue: 0.75, alpha: 1), // pink
    NSColor(srgbRed: 0.55, green: 0.35, blue: 0.20, alpha: 1), // brown
    NSColor(srgbRed: 0.10, green: 0.10, blue: 0.12, alpha: 1), // black
]

let buttons: [Button] =
    (0..<palette.count).map { .color($0) } + [.rainbow, .sparkle, .eraser, .clear]

// MARK: - Canvas view

final class CanvasView: NSView {
    // Drawing state
    var mode: Mode = .solid(4)
    var sparkle = false
    var hue: CGFloat = 0
    var drawing = false
    var lastPoint = CGPoint.zero

    // Slowed-down virtual pointer
    var pointer = CGPoint(x: 400, y: 300)
    var captured = false

    // Grown-up exit: press and hold the small corner button
    var holdStart: Date?
    var holdTarget = 0            // 0 = quit, 1 = print
    var holdTimer: Timer?
    let holdSeconds = [2.0, 1.0]

    // Backing bitmap
    var ctx: CGContext?
    var ctxPixelSize = (w: 0, h: 0)

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Pointer capture

    func capture() {
        guard !captured, let window = window else { return }
        captured = true
        // Park the real cursor in the middle of the window, then detach it.
        let center = CGPoint(x: window.frame.midX, y: window.frame.midY)
        let screenH = (window.screen ?? NSScreen.screens[0]).frame.height
        CGWarpMouseCursorPosition(CGPoint(x: center.x, y: screenH - center.y))
        CGAssociateMouseAndMouseCursorPosition(0)
        NSCursor.hide()
        pointer = CGPoint(x: bounds.midX, y: bounds.midY)
        needsDisplay = true
    }

    func release() {
        guard captured else { return }
        captured = false
        drawing = false
        CGAssociateMouseAndMouseCursorPosition(1)
        NSCursor.unhide()
        needsDisplay = true
    }

    // MARK: Canvas bitmap

    func ensureCanvas() {
        let s = window?.backingScaleFactor ?? 2
        let w = max(1, Int(bounds.width * s))
        let h = max(1, Int(bounds.height * s))
        if ctx != nil && ctxPixelSize.w == w && ctxPixelSize.h == h { return }

        let old = ctx?.makeImage()
        let new = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
        new.setFillColor(NSColor.white.cgColor)
        new.fill(CGRect(x: 0, y: 0, width: w, height: h))
        if let old = old {
            // Keep the picture anchored to the top-left when the window changes size.
            new.draw(old, in: CGRect(x: 0, y: h - old.height, width: old.width, height: old.height))
        }
        new.scaleBy(x: s, y: s)
        new.setLineCap(.round)
        new.setLineJoin(.round)
        ctx = new
        ctxPixelSize = (w, h)
    }

    func clearCanvas() {
        guard let ctx = ctx else { return }
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(bounds)
        needsDisplay = true
    }

    // MARK: Layout

    func rect(for index: Int) -> CGRect {
        let total = CGFloat(buttons.count) * buttonSize + CGFloat(buttons.count - 1) * buttonGap
        let startX = (bounds.width - total) / 2
        let y = bounds.height - toolbarHeight + (toolbarHeight - buttonSize) / 2
        return CGRect(x: startX + CGFloat(index) * (buttonSize + buttonGap), y: y,
                      width: buttonSize, height: buttonSize)
    }

    func buttonIndex(at p: CGPoint) -> Int? {
        for i in 0..<buttons.count where rect(for: i).insetBy(dx: -buttonGap / 2, dy: -12).contains(p) {
            return i
        }
        return nil
    }

    var quitRect: CGRect {
        CGRect(x: bounds.width - 70, y: bounds.height - toolbarHeight / 2 - 20, width: 40, height: 40)
    }

    var printRect: CGRect { quitRect.offsetBy(dx: -58, dy: 0) }
    func holdRect(_ t: Int) -> CGRect { t == 0 ? quitRect : printRect }

    func inToolbar(_ p: CGPoint) -> Bool { p.y > bounds.height - toolbarHeight }

    // MARK: Brush

    var brushWidth: CGFloat { mode == .eraser ? 56 : 20 }

    func currentColor() -> NSColor {
        switch mode {
        case .solid(let i): return palette[i]
        case .rainbow: return NSColor(hue: hue, saturation: 0.9, brightness: 1.0, alpha: 1)
        case .eraser: return .white
        }
    }

    func stroke(from a: CGPoint, to b: CGPoint) {
        guard let ctx = ctx else { return }
        if mode == .rainbow {
            let d = hypot(b.x - a.x, b.y - a.y)
            hue = (hue + d / 700).truncatingRemainder(dividingBy: 1)
        }
        ctx.setStrokeColor(currentColor().cgColor)
        ctx.setLineWidth(brushWidth)
        ctx.move(to: a)
        ctx.addLine(to: b)
        ctx.strokePath()

        if sparkle && mode != .eraser {
            addSparkles(from: a, to: b)
        }
    }

    func addSparkles(from a: CGPoint, to b: CGPoint) {
        guard let ctx = ctx else { return }
        let dist = hypot(b.x - a.x, b.y - a.y)
        let count = max(0, Int(dist / 14)) + (Int.random(in: 0..<3) == 0 ? 1 : 0)
        for _ in 0..<count {
            let t = CGFloat.random(in: 0...1)
            let cx = a.x + (b.x - a.x) * t
            let cy = a.y + (b.y - a.y) * t
            let angle = CGFloat.random(in: 0..<(2 * .pi))
            let r = CGFloat.random(in: (brushWidth * 0.75)...(brushWidth * 2.0))
            let p = CGPoint(x: cx + cos(angle) * r, y: cy + sin(angle) * r)
            let color: NSColor
            switch Int.random(in: 0..<4) {
            case 0: color = NSColor(srgbRed: 1, green: 0.78, blue: 0.1, alpha: 1)   // gold
            case 1: color = NSColor(srgbRed: 0.2, green: 0.85, blue: 1, alpha: 1)   // cyan
            default: color = NSColor(hue: .random(in: 0...1), saturation: 0.85, brightness: 1, alpha: 1)
            }
            drawStar(ctx, at: p, size: .random(in: 4...10), color: color)
        }
    }

    func starPath(at p: CGPoint, size: CGFloat, inner: CGFloat, points: Int, rotation: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<(points * 2) {
            let ang = CGFloat(i) * .pi / CGFloat(points) + rotation
            let rad = i % 2 == 0 ? size : inner
            let pt = CGPoint(x: p.x + cos(ang) * rad, y: p.y + sin(ang) * rad)
            i == 0 ? path.move(to: pt) : path.addLine(to: pt)
        }
        path.closeSubpath()
        return path
    }

    /// A shiny glint: soft colored glow, long four-point flare,
    /// short diagonal flare, and a white-hot center.
    func drawStar(_ ctx: CGContext, at p: CGPoint, size: CGFloat, color: NSColor) {
        ctx.saveGState()
        // Glow halo
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let glow = CGGradient(colorsSpace: space,
                              colors: [color.withAlphaComponent(0.5).cgColor,
                                       color.withAlphaComponent(0.15).cgColor,
                                       color.withAlphaComponent(0).cgColor] as CFArray,
                              locations: [0, 0.4, 1])!
        ctx.drawRadialGradient(glow, startCenter: p, startRadius: 0, endCenter: p, endRadius: size * 1.1, options: [])

        // Long flare in the color, with a thin white outline so it pops on any background
        let flare = starPath(at: p, size: size * 1.5, inner: size * 0.18, points: 4, rotation: .pi / 2)
        ctx.addPath(flare)
        ctx.setFillColor(color.cgColor)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.9).cgColor)
        ctx.setLineWidth(1)
        ctx.drawPath(using: .fillStroke)

        // Short diagonal flare
        let diag = starPath(at: p, size: size * 0.8, inner: size * 0.15, points: 4, rotation: .pi / 4)
        ctx.addPath(diag)
        ctx.setFillColor(color.blended(withFraction: 0.5, of: .white)?.cgColor ?? color.cgColor)
        ctx.fillPath()

        // White-hot core
        let core = starPath(at: p, size: size * 0.55, inner: size * 0.22, points: 4, rotation: .pi / 2)
        ctx.addPath(core)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillPath()
        ctx.fillEllipse(in: CGRect(x: p.x - size * 0.16, y: p.y - size * 0.16, width: size * 0.32, height: size * 0.32))
        ctx.restoreGState()
    }

    // MARK: Mouse

    func movePointer(_ event: NSEvent) -> CGPoint {
        let old = pointer
        if captured {
            let speed = drawing ? drawingPointerSpeed : pointerSpeed
            pointer.x += event.deltaX * speed
            pointer.y -= event.deltaY * speed
        } else {
            pointer = convert(event.locationInWindow, from: nil)
        }
        pointer.x = min(max(pointer.x, 0), bounds.width)
        pointer.y = min(max(pointer.y, 0), bounds.height)
        return old
    }

    override func mouseMoved(with event: NSEvent) {
        _ = movePointer(event)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        ensureCanvas()
        _ = movePointer(event)
        if let t = (0...1).first(where: { holdRect($0).insetBy(dx: -8, dy: -8).contains(pointer) }) {
            holdTarget = t
            holdStart = Date()
            holdTimer?.invalidate()
            holdTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
                guard let self = self, let start = self.holdStart else { return }
                let t = self.holdTarget
                if !self.holdRect(t).insetBy(dx: -8, dy: -8).contains(self.pointer) {
                    self.cancelHold()
                } else if Date().timeIntervalSince(start) >= self.holdSeconds[t] {
                    self.cancelHold()
                    if t == 0 { NSApp.terminate(nil) } else { self.printCanvas() }
                }
                self.needsDisplay = true
            }
        } else if let i = buttonIndex(at: pointer), inToolbar(pointer) {
            press(buttons[i])
        } else if !inToolbar(pointer) {
            drawing = true
            lastPoint = pointer
            stroke(from: pointer, to: pointer)
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let old = movePointer(event)
        if drawing {
            // Keep strokes out of the toolbar.
            var p = pointer
            p.y = min(p.y, bounds.height - toolbarHeight)
            stroke(from: old.y > bounds.height - toolbarHeight ? p : lastPoint, to: p)
            lastPoint = p
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        drawing = false
        cancelHold()
        needsDisplay = true
    }

    func cancelHold() {
        holdStart = nil
        holdTimer?.invalidate()
        holdTimer = nil
    }

    func printCanvas() {
        guard let full = ctx?.makeImage() else { return }
        let s = CGFloat(ctxPixelSize.w) / bounds.width
        let top = Int((toolbarHeight * s).rounded())
        guard let cropped = full.cropping(to: CGRect(x: 0, y: top, width: full.width, height: full.height - top)) else { return }
        let size = NSSize(width: CGFloat(cropped.width) / s, height: CGFloat(cropped.height) / s)
        let imageView = NSImageView(frame: NSRect(origin: .zero, size: size))
        imageView.image = NSImage(cgImage: cropped, size: size)
        imageView.imageScaling = .scaleAxesIndependently

        let info = (NSPrintInfo.shared.copy() as! NSPrintInfo)
        info.orientation = size.width >= size.height ? .landscape : .portrait
        let pw = info.paperSize.width - info.leftMargin - info.rightMargin
        let ph = info.paperSize.height - info.topMargin - info.bottomMargin
        let (w, h) = info.orientation == .landscape ? (max(pw, ph), min(pw, ph)) : (min(pw, ph), max(pw, ph))
        info.scalingFactor = min(w / size.width, h / size.height)
        info.isHorizontallyCentered = true
        info.isVerticallyCentered = true

        // Give the grown-up their normal mouse back for the print dialog.
        release()
        let op = NSPrintOperation(view: imageView, printInfo: info)
        op.showsPrintPanel = true
        op.run()
        capture()
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "q" {
            NSApp.terminate(nil)
        } else {
            super.keyDown(with: event)
        }
    }

    func press(_ b: Button) {
        switch b {
        case .color(let i): mode = .solid(i)
        case .rainbow: mode = .rainbow
        case .eraser: mode = .eraser
        case .sparkle: sparkle.toggle()
        case .clear: clearCanvas()
        }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        ensureCanvas()
        guard let cg = NSGraphicsContext.current?.cgContext, let img = ctx?.makeImage() else { return }
        cg.draw(img, in: bounds)
        drawToolbar(cg)
        drawHoldButtons(cg)
        drawPointer(cg)
    }

    func drawHoldButtons(_ cg: CGContext) {
        for t in 0...1 {
            let r = holdRect(t)
            cg.setFillColor(NSColor(white: 0.88, alpha: 1).cgColor)
            cg.fillEllipse(in: r)
            let glyph = (t == 0 ? "✕" : "🖨️") as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: t == 0 ? 18 : 20, weight: .bold),
                .foregroundColor: NSColor(white: 0.45, alpha: 1)]
            let sz = glyph.size(withAttributes: attrs)
            glyph.draw(at: CGPoint(x: r.midX - sz.width / 2, y: r.midY - sz.height / 2), withAttributes: attrs)
            if let start = holdStart, holdTarget == t {
                let f = min(1, CGFloat(Date().timeIntervalSince(start) / holdSeconds[t]))
                cg.setStrokeColor((t == 0 ? NSColor.systemRed : NSColor.systemBlue).cgColor)
                cg.setLineWidth(5)
                cg.addArc(center: CGPoint(x: r.midX, y: r.midY), radius: r.width / 2 + 3,
                          startAngle: .pi / 2, endAngle: .pi / 2 - 2 * .pi * f, clockwise: true)
                cg.strokePath()
            }
        }
    }

    func isSelected(_ b: Button) -> Bool {
        switch b {
        case .color(let i): return mode == .solid(i)
        case .rainbow: return mode == .rainbow
        case .eraser: return mode == .eraser
        case .sparkle: return sparkle
        case .clear: return false
        }
    }

    func drawToolbar(_ cg: CGContext) {
        let bar = CGRect(x: 0, y: bounds.height - toolbarHeight, width: bounds.width, height: toolbarHeight)
        cg.setFillColor(NSColor(white: 0.96, alpha: 1).cgColor)
        cg.fill(bar)
        cg.setFillColor(NSColor(white: 0.8, alpha: 1).cgColor)
        cg.fill(CGRect(x: 0, y: bar.minY, width: bar.width, height: 2))

        let hovered = captured ? buttonIndex(at: pointer).flatMap { inToolbar(pointer) ? $0 : nil } : nil

        for (i, b) in buttons.enumerated() {
            var r = rect(for: i)
            let selected = isSelected(b)
            if selected || hovered == i { r = r.insetBy(dx: -5, dy: -5) }
            let circle = CGPath(ellipseIn: r, transform: nil)

            switch b {
            case .color(let ci):
                cg.setFillColor(palette[ci].cgColor)
                cg.addPath(circle); cg.fillPath()
            case .rainbow:
                drawRainbowDisc(cg, in: r)
            case .sparkle, .eraser, .clear:
                cg.setFillColor(NSColor.white.cgColor)
                cg.addPath(circle); cg.fillPath()
                let emoji = b.emoji as NSString
                let font = NSFont.systemFont(ofSize: r.width * 0.55)
                let attrs: [NSAttributedString.Key: Any] = [.font: font]
                let size = emoji.size(withAttributes: attrs)
                emoji.draw(at: CGPoint(x: r.midX - size.width / 2, y: r.midY - size.height / 2),
                           withAttributes: attrs)
            }

            // Outline; thick dark ring when selected.
            cg.setStrokeColor((selected ? NSColor.black : NSColor(white: 0, alpha: 0.2)).cgColor)
            cg.setLineWidth(selected ? 6 : 2)
            cg.addPath(circle); cg.strokePath()
        }
    }

    func drawRainbowDisc(_ cg: CGContext, in r: CGRect) {
        let n = 24
        let c = CGPoint(x: r.midX, y: r.midY)
        for i in 0..<n {
            let a0 = CGFloat(i) / CGFloat(n) * 2 * .pi
            let a1 = CGFloat(i + 1) / CGFloat(n) * 2 * .pi + 0.01
            cg.setFillColor(NSColor(hue: CGFloat(i) / CGFloat(n), saturation: 0.9, brightness: 1, alpha: 1).cgColor)
            cg.move(to: c)
            cg.addArc(center: c, radius: r.width / 2, startAngle: a0, endAngle: a1, clockwise: false)
            cg.closePath()
            cg.fillPath()
        }
    }

    func drawPointer(_ cg: CGContext) {
        guard captured else { return }
        let overToolbar = inToolbar(pointer)
        let radius: CGFloat = overToolbar ? 14 : max(brushWidth / 2, 8)
        let r = CGRect(x: pointer.x - radius, y: pointer.y - radius, width: radius * 2, height: radius * 2)
        if !overToolbar && mode != .eraser {
            cg.setFillColor(currentColor().withAlphaComponent(0.55).cgColor)
            cg.fillEllipse(in: r)
        }
        cg.setLineWidth(5)
        cg.setStrokeColor(NSColor.white.cgColor)
        cg.strokeEllipse(in: r)
        cg.setLineWidth(2.5)
        cg.setStrokeColor(NSColor.black.cgColor)
        cg.strokeEllipse(in: r)
    }
}

extension Button {
    var emoji: String {
        switch self {
        case .sparkle: return "✨"
        case .eraser: return "🧽"
        case .clear: return "🗑️"
        default: return ""
        }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var canvas: CanvasView!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Kids Draw", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        NSApp.mainMenu = menu

        let screen = NSScreen.main!.frame
        window = NSWindow(contentRect: screen.insetBy(dx: 80, dy: 80),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Kids Draw"
        window.collectionBehavior = [.fullScreenPrimary]
        canvas = CanvasView(frame: window.contentLayoutRect)
        canvas.autoresizingMask = [.width, .height]
        window.contentView = canvas
        window.acceptsMouseMovedEvents = true
        window.makeFirstResponder(canvas)
        window.makeKeyAndOrderFront(nil)

        let nc = NotificationCenter.default
        nc.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.canvas.capture()
        }
        nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.canvas.release()
        }
        nc.addObserver(forName: NSWindow.didEndLiveResizeNotification, object: window, queue: .main) { [weak self] _ in
            self?.canvas.needsDisplay = true
        }

        NSApp.activate(ignoringOtherApps: true)
        // Full screen keeps the real cursor safely inside the app.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.window.toggleFullScreen(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { self?.canvas.capture() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        canvas.release()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
