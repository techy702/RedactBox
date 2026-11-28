// Draws the RedactBox app icon (black rounded square, white text lines, one redacted bar) into an .iconset.
import AppKit
let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px), inset = s * 0.1, r = NSRect(x: inset, y: inset, width: s - 2*inset, height: s - 2*inset)
    let bg = NSBezierPath(roundedRect: r, xRadius: r.width * 0.225, yRadius: r.width * 0.225)
    NSGradient(starting: NSColor(white: 0.17, alpha: 1), ending: NSColor(white: 0.03, alpha: 1))!.draw(in: bg, angle: -90)
    NSColor(white: 1, alpha: 0.12).setStroke(); bg.lineWidth = max(1, s * 0.006); bg.stroke()
    let lx = r.minX + r.width * 0.17, lw = r.width * 0.66, lh = r.height * 0.075
    let rows: [(CGFloat, CGFloat, Bool)] = [(0.70, 1.0, false), (0.53, 0.8, true), (0.36, 0.9, false)]
    for (y, wf, red) in rows {
        let bar = NSRect(x: lx, y: r.minY + r.height * y - (red ? lh : lh/2), width: lw * wf, height: red ? lh * 2 : lh)
        let p = NSBezierPath(roundedRect: bar, xRadius: bar.height/2, yRadius: bar.height/2)
        (red ? NSColor(calibratedRed: 1, green: 0.42, blue: 0.1, alpha: 1) : NSColor(white: 1, alpha: 0.85)).setFill()
        p.fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for (name, px) in [("16x16",16),("16x16@2x",32),("32x32",32),("32x32@2x",64),("128x128",128),("128x128@2x",256),
                   ("256x256",256),("256x256@2x",512),("512x512",512),("512x512@2x",1024)] {
    try! draw(px).write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
