// Draws Tessera's app icon (three tiles on a dark squircle) and writes it
// straight to an .icns file (PNG entries; no iconutil needed).
// Usage: MakeIcon <output.icns>

import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    // Body, inset like macOS icons (824/1024 of the canvas).
    let body = NSRect(x: s * 0.0977, y: s * 0.0977, width: s * 0.8047, height: s * 0.8047)
    let squircle = NSBezierPath(roundedRect: body, xRadius: s * 0.18, yRadius: s * 0.18)
    NSGradient(starting: NSColor(calibratedRed: 0.16, green: 0.18, blue: 0.24, alpha: 1),
               ending: NSColor(calibratedRed: 0.07, green: 0.08, blue: 0.11, alpha: 1))!
        .draw(in: squircle, angle: -90)
    // Main + stack: one tall tile, two stacked.
    let pad = body.width * 0.14, gap = body.width * 0.05
    let inner = body.insetBy(dx: pad, dy: pad)
    let mainW = (inner.width - gap) * 0.58
    let stackW = inner.width - gap - mainW
    let half = (inner.height - gap) / 2
    let tiles: [(NSRect, NSColor)] = [
        (NSRect(x: inner.minX, y: inner.minY, width: mainW, height: inner.height),
         NSColor(calibratedRed: 0.96, green: 0.55, blue: 0.27, alpha: 1)),
        (NSRect(x: inner.minX + mainW + gap, y: inner.minY + half + gap, width: stackW, height: half),
         NSColor(calibratedRed: 0.98, green: 0.78, blue: 0.36, alpha: 1)),
        (NSRect(x: inner.minX + mainW + gap, y: inner.minY, width: stackW, height: half),
         NSColor(calibratedRed: 0.40, green: 0.70, blue: 0.86, alpha: 1)),
    ]
    for (r, c) in tiles {
        c.setFill()
        NSBezierPath(roundedRect: r, xRadius: body.width * 0.035, yRadius: body.width * 0.035).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

// ICNS: "icns" + total length, then (type, length, PNG bytes) per entry.
let entries: [(String, Int)] = [
    ("icp4", 16), ("icp5", 32), ("ic11", 32), ("ic12", 64), ("ic07", 128),
    ("ic13", 256), ("ic08", 256), ("ic14", 512), ("ic09", 512), ("ic10", 1024),
]
func be32(_ v: Int) -> Data { withUnsafeBytes(of: UInt32(v).bigEndian) { Data($0) } }
var body = Data()
for (type, px) in entries {
    let png = draw(px)
    body += Data(type.utf8) + be32(png.count + 8) + png
}
try! (Data("icns".utf8) + be32(body.count + 8) + body).write(to: out)
