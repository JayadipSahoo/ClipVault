import AppKit

// Usage: swift scripts/make_icon.swift <output.iconset> [preview.png]
let args = CommandLine.arguments
let iconset = URL(fileURLWithPath: args[1])
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px) / 1024
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: s, y: s)

    let bg = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(srgbRed: 0.16, green: 0.62, blue: 0.52, alpha: 1),
               ending: NSColor(srgbRed: 0.05, green: 0.27, blue: 0.30, alpha: 1))!.draw(in: bg, angle: -90)

    NSColor(white: 1, alpha: 0.96).setFill()
    NSBezierPath(roundedRect: NSRect(x: 300, y: 230, width: 424, height: 540), xRadius: 60, yRadius: 60).fill()
    NSColor(srgbRed: 0.80, green: 0.93, blue: 0.90, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 410, y: 720, width: 204, height: 100), xRadius: 36, yRadius: 36).fill()

    let ink = NSColor(srgbRed: 0.07, green: 0.36, blue: 0.36, alpha: 1)
    ink.setStroke()
    let shackle = NSBezierPath()
    shackle.lineWidth = 34
    shackle.move(to: NSPoint(x: 452, y: 500))
    shackle.line(to: NSPoint(x: 452, y: 545))
    shackle.appendArc(withCenter: NSPoint(x: 512, y: 545), radius: 60, startAngle: 180, endAngle: 0, clockwise: true)
    shackle.line(to: NSPoint(x: 572, y: 500))
    shackle.stroke()
    ink.setFill()
    NSBezierPath(roundedRect: NSRect(x: 405, y: 340, width: 214, height: 170), xRadius: 30, yRadius: 30).fill()
    NSColor.white.setFill()
    NSBezierPath(ovalIn: NSRect(x: 492, y: 405, width: 40, height: 40)).fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try render(size).write(to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
    try render(size * 2).write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
if args.count > 2 { try render(512).write(to: URL(fileURLWithPath: args[2])) }
