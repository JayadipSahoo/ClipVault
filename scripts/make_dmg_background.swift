import AppKit

// Usage: swift scripts/make_dmg_background.swift <output.png>
// Draws a 600x400 point background at 2x for the installer window.
let width = 600, height = 400
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * 2, pixelsHigh: height * 2, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: width, height: height)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let bounds = NSRect(x: 0, y: 0, width: width, height: height)
NSGradient(starting: NSColor(srgbRed: 0.95, green: 0.98, blue: 0.97, alpha: 1),
           ending: NSColor(srgbRed: 0.84, green: 0.93, blue: 0.91, alpha: 1))!.draw(in: bounds, angle: -90)

let ink = NSColor(srgbRed: 0.06, green: 0.30, blue: 0.30, alpha: 1)
func draw(_ text: String, y: CGFloat, size: CGFloat, weight: NSFont.Weight, alpha: CGFloat = 1) {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: ink.withAlphaComponent(alpha),
        .paragraphStyle: style
    ]
    (text as NSString).draw(in: NSRect(x: 20, y: y, width: CGFloat(width) - 40, height: size * 1.5), withAttributes: attrs)
}
draw("Install ClipVault", y: 330, size: 24, weight: .bold)
draw("Drag ClipVault into the Applications folder", y: 302, size: 14, weight: .regular, alpha: 0.8)

// Arrow between the two icons (icons are centered at y=200 from the top).
ink.withAlphaComponent(0.75).setStroke()
let arrow = NSBezierPath()
arrow.lineWidth = 5
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
arrow.move(to: NSPoint(x: 262, y: 200))
arrow.line(to: NSPoint(x: 338, y: 200))
arrow.move(to: NSPoint(x: 322, y: 216))
arrow.line(to: NSPoint(x: 338, y: 200))
arrow.line(to: NSPoint(x: 322, y: 184))
arrow.stroke()

draw("Then open ClipVault from Applications", y: 40, size: 12, weight: .regular, alpha: 0.7)

NSGraphicsContext.restoreGraphicsState()
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
