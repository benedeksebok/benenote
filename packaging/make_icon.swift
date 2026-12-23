// The app icon: a white page with tabs on a dark background. Usage: make_icon <folder.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = NSAffineTransform()
    t.scale(by: CGFloat(px) / 1024)
    t.concat()
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
    }
    let orange = NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)
    NSGradient(starting: NSColor(srgbRed: 0.24, green: 0.24, blue: 0.26, alpha: 1),
               ending: NSColor(srgbRed: 0.10, green: 0.10, blue: 0.11, alpha: 1))!.draw(in: box(100, 100, 824, 824, 185), angle: -90)
    orange.setFill()
    box(212, 640, 250, 160, 36).fill()
    NSColor(white: 1, alpha: 0.22).setFill()
    box(482, 640, 160, 136, 32).fill()
    box(662, 640, 150, 136, 32).fill()
    NSColor.white.setFill()
    box(212, 220, 600, 490, 36).fill()
    NSColor(white: 0.72, alpha: 1).setFill()
    for (i, width) in [CGFloat(400), 300, 440].enumerated() { box(280, 590 - CGFloat(i) * 90, width, 34, 17).fill() }
    orange.setFill()
    // "++" at the bottom right of the page.
    for x in [CGFloat(600), 700] {
        box(x, 290, 76, 22, 8).fill()
        box(x + 27, 263, 22, 76, 8).fill()
    }
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
