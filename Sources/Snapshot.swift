// Snapshot.swift — Gaussian Blur / Pixelate styles.
// Captures ONLY the region behind a box (our own windows excluded) with ScreenCaptureKit,
// blurs/pixelates it in memory with Core Image and shows it inside the box. Nothing is ever
// written to disk or sent anywhere; each frame replaces the previous one. Requires Screen Recording.
import AppKit
import ScreenCaptureKit
import CoreImage

final class Snapshotter {
    static let shared = Snapshotter()
    private var filters: [CGDirectDisplayID: SCContentFilter] = [:]
    private var lastRefresh = Date.distantPast
    private var refreshing = false
    private var waiters: [() -> Void] = []
    private let ci = CIContext(options: [.cacheIntermediates: false])
    private var permCache: (ok: Bool, at: Date) = (false, .distantPast)
    private var warnedThisLaunch = false

    var hasPermission: Bool {
        if Date().timeIntervalSince(permCache.at) > 2 { permCache = (CGPreflightScreenCaptureAccess(), Date()) }
        return permCache.ok
    }

    /// Asks macOS once, ever. After that, at most one gentle tip per launch.
    func ensurePermission(near: NSRect?) {
        if Settings.testing { return }
        if CGPreflightScreenCaptureAccess() { permCache = (true, Date()); return }
        if !Settings.askedScreenRecording {
            Settings.askedScreenRecording = true
            _ = CGRequestScreenCaptureAccess()
            return
        }
        if !warnedThisLaunch {
            warnedThisLaunch = true
            Tip.show("Blur and Pixelate need Screen Recording access (System Settings › Privacy & Security). Until then the box stays solid.", near: near, seconds: 6)
        }
    }

    private func refresh(_ done: @escaping () -> Void) {
        waiters.append(done)
        if refreshing { return }
        refreshing = true
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, _ in
            DispatchQueue.main.async {
                self.refreshing = false
                if let content {
                    let mine = content.applications.filter { $0.processID == getpid() }
                    var f: [CGDirectDisplayID: SCContentFilter] = [:]
                    for d in content.displays {
                        f[d.displayID] = SCContentFilter(display: d, excludingApplications: mine, exceptingWindows: [])
                    }
                    self.filters = f
                    self.lastRefresh = Date()
                }
                let w = self.waiters; self.waiters = []
                w.forEach { $0() }
            }
        }
    }

    func snapshot(of rect: NSRect, style: BoxStyle, completion: @escaping (CGImage?) -> Void) {
        let go = { self.capture(rect, style, completion) }
        if filters.isEmpty || Date().timeIntervalSince(lastRefresh) > 3 { refresh(go) } else { go() }
    }

    private func capture(_ rect: NSRect, _ style: BoxStyle, _ completion: @escaping (CGImage?) -> Void) {
        let screen = screenFor(NSPoint(x: rect.midX, y: rect.midY))
        guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let filter = filters[CGDirectDisplayID(num.uint32Value)] else { completion(nil); return }
        let sf = screen.frame
        let local = CGRect(x: rect.minX - sf.minX, y: sf.maxY - rect.maxY, width: rect.width, height: rect.height)
            .intersection(CGRect(origin: .zero, size: sf.size))
        guard local.width >= 1, local.height >= 1 else { completion(nil); return }
        let pxPerPt = screen.backingScaleFactor * 0.5    // half-res is plenty for blur/pixelate, and cheaper
        let cfg = SCStreamConfiguration()
        cfg.sourceRect = local
        cfg.width = max(1, Int(local.width * pxPerPt))
        cfg.height = max(1, Int(local.height * pxPerPt))
        cfg.showsCursor = false
        SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg) { img, _ in
            let out = img.flatMap { self.process($0, style: style, pxPerPt: pxPerPt) }
            DispatchQueue.main.async { completion(out) }
        }
    }

    private func process(_ img: CGImage, style: BoxStyle, pxPerPt: CGFloat) -> CGImage? {
        let input = CIImage(cgImage: img)
        let ext = input.extent
        let minPt = min(ext.width, ext.height) / pxPerPt
        var out: CIImage
        if style == .pixelate {
            let f = CIFilter(name: "CIPixellate")!
            f.setValue(input.clampedToExtent(), forKey: kCIInputImageKey)
            f.setValue(max(8, min(18, minPt / 2)) * pxPerPt, forKey: kCIInputScaleKey)
            f.setValue(CIVector(x: ext.minX, y: ext.minY), forKey: kCIInputCenterKey)
            out = f.outputImage ?? input
        } else {
            out = input.clampedToExtent().applyingGaussianBlur(sigma: Double(max(10, min(24, minPt / 2)) * pxPerPt))
        }
        out = out.cropped(to: ext)
        return ci.createCGImage(out, from: ext)
    }
}
