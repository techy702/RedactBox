// Windows.swift — window discovery via CGWindowList (bounds + owner only; no window titles,
// no pixels, so neither Accessibility nor Screen Recording permission is needed).
import AppKit

func primaryHeight() -> CGFloat { NSScreen.screens.first?.frame.height ?? 0 }
/// CoreGraphics global rect (top-left origin) → AppKit global rect (bottom-left origin).
func cgToNS(_ r: CGRect) -> NSRect { NSRect(x: r.minX, y: primaryHeight() - r.maxY, width: r.width, height: r.height) }
func nsToCG(_ r: NSRect) -> CGRect { CGRect(x: r.minX, y: primaryHeight() - r.maxY, width: r.width, height: r.height) }
func screenFor(_ p: NSPoint) -> NSScreen {
    NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
}

struct WinInfo {
    let id: CGWindowID
    let pid: pid_t
    let owner: String
    let bounds: CGRect   // CG coordinates
    let onscreen: Bool
    let layer: Int
    let alpha: Double
}

enum WindowList {
    static let myPID = getpid()

    private static func parse(_ d: [String: Any]) -> WinInfo? {
        guard let num = d[kCGWindowNumber as String] as? Int,
              let pid = d[kCGWindowOwnerPID as String] as? Int,
              let bd = d[kCGWindowBounds as String] as? NSDictionary,
              let b = CGRect(dictionaryRepresentation: bd as CFDictionary) else { return nil }
        return WinInfo(id: CGWindowID(num), pid: pid_t(pid),
                       owner: d[kCGWindowOwnerName as String] as? String ?? "window",
                       bounds: b,
                       onscreen: (d[kCGWindowIsOnscreen as String] as? Bool) ?? false,
                       layer: d[kCGWindowLayer as String] as? Int ?? 0,
                       alpha: d[kCGWindowAlpha as String] as? Double ?? 1)
    }

    /// On-screen windows, front to back.
    static func onScreen() -> [WinInfo] {
        guard let arr = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return arr.compactMap(parse)
    }

    /// One window by id (also returns minimized / other-Space windows with onscreen=false). nil = gone.
    static func info(_ id: CGWindowID) -> WinInfo? {
        guard let arr = CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]],
              let d = arr.first, let w = parse(d), w.id == id else { return nil }
        return w
    }

    /// Normal app windows only — excludes our own panels, menu bar, Dock, shields, etc.
    static func isCandidate(_ w: WinInfo) -> Bool {
        w.pid != myPID && w.layer == 0 && w.alpha > 0.01 && w.bounds.width >= 40 && w.bounds.height >= 24
    }

    static func windowAt(_ p: NSPoint) -> WinInfo? {
        let cg = CGPoint(x: p.x, y: primaryHeight() - p.y)
        return onScreen().first { isCandidate($0) && $0.bounds.contains(cg) }
    }

    /// Frontmost app's front window.
    static func focusedWindow() -> WinInfo? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != myPID else { return nil }
        return onScreen().first { isCandidate($0) && $0.pid == app.processIdentifier }
    }
}

/// A live pin of a box to another app's window. Never persisted.
final class Pin {
    let windowID: CGWindowID
    let owner: String
    private(set) var fill = false          // box covers the whole window → follow its size too
    private(set) var anchorRight = false   // box sits in the right third → keep distance to right edge
    private(set) var anchorBottom = false  // box hugs the bottom (status bars) → keep distance to bottom
    private var dx: CGFloat = 0, dy: CGFloat = 0, dw: CGFloat = 0, dh: CGFloat = 0

    init(window: WinInfo, box: CGRect) {
        windowID = window.id
        owner = window.owner
        update(box: box, window: window.bounds)
    }

    func update(box: CGRect, window win: CGRect) {
        let tol: CGFloat = 8
        fill = abs(box.minX - win.minX) < tol && abs(box.minY - win.minY) < tol &&
               abs(box.maxX - win.maxX) < tol && abs(box.maxY - win.maxY) < tol
        if fill {
            dx = box.minX - win.minX; dy = box.minY - win.minY
            dw = box.width - win.width; dh = box.height - win.height
            return
        }
        anchorRight = (box.minX - win.minX) > win.width * 0.66
        anchorBottom = (win.maxY - box.maxY) < 60 && box.minY > win.midY
        dx = anchorRight ? box.maxX - win.maxX : box.minX - win.minX
        dy = anchorBottom ? box.maxY - win.maxY : box.minY - win.minY
    }

    func boxRect(window win: CGRect, size: CGSize) -> CGRect {
        if fill {
            return CGRect(x: win.minX + dx, y: win.minY + dy, width: max(minSide, win.width + dw), height: max(minSide, win.height + dh))
        }
        let x = anchorRight ? win.maxX + dx - size.width : win.minX + dx
        let y = anchorBottom ? win.maxY + dy - size.height : win.minY + dy
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }
}

extension NSRect {
    /// Whole-point origin and size without growing the rect (unlike `.integral`, which can add 1pt).
    var snapped: NSRect { NSRect(x: minX.rounded(), y: minY.rounded(), width: width.rounded(), height: height.rounded()) }
}
