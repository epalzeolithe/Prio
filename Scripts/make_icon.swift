import AppKit
// Génère les PNG de l'icône (dégradé indigo→violet + trois lignes P1/P2/P3).
let out = CommandLine.arguments[1]
func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let g = NSGradient(colors: [NSColor(red: 0.36, green: 0.35, blue: 0.95, alpha: 1), NSColor(red: 0.62, green: 0.30, blue: 0.95, alpha: 1)])!
    g.draw(in: NSRect(x: 0, y: 0, width: s, height: s), angle: -45)
    let colors = [NSColor(red: 1, green: 0.27, blue: 0.23, alpha: 1), NSColor(red: 1, green: 0.62, blue: 0.04, alpha: 1), NSColor(red: 0.55, green: 0.8, blue: 1, alpha: 1)]
    let widths: [CGFloat] = [0.50, 0.40, 0.30]
    for i in 0..<3 {
        let y = s * (0.62 - CGFloat(i) * 0.19)
        let r = s * 0.075
        let cx = s * 0.24
        NSColor.white.setFill()
        NSBezierPath(ovalIn: NSRect(x: cx - r, y: y - r, width: r * 2, height: r * 2)).fill()
        colors[i].setFill()
        NSBezierPath(ovalIn: NSRect(x: cx - r * 0.55, y: y - r * 0.55, width: r * 1.1, height: r * 1.1)).fill()
        NSColor.white.withAlphaComponent(0.95 - CGFloat(i) * 0.15).setFill()
        let w = s * widths[i], h = s * 0.065
        NSBezierPath(roundedRect: NSRect(x: s * 0.34, y: y - h / 2, width: w, height: h), xRadius: h / 2, yRadius: h / 2).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for px in [16, 32, 64, 128, 256, 512, 1024] { try! render(px).write(to: URL(fileURLWithPath: "\(out)/icon-\(px).png")) }
