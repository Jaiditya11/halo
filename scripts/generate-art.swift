// Generates Halo's app icon (AppIcon.icns) and DMG background (dmg-background.tiff).
// Usage: swift scripts/generate-art.swift <output-dir>
import AppKit

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources")
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

// Palette (matches the app's Dark theme and gold accent)
let espressoTop = NSColor(srgbRed: 0.165, green: 0.133, blue: 0.110, alpha: 1)
let espressoBottom = NSColor(srgbRed: 0.090, green: 0.071, blue: 0.059, alpha: 1)
let espresso = NSColor(srgbRed: 0.118, green: 0.098, blue: 0.082, alpha: 1)
let goldLight = NSColor(srgbRed: 0.988, green: 0.855, blue: 0.560, alpha: 1)
let gold = NSColor(srgbRed: 0.980, green: 0.800, blue: 0.450, alpha: 1)
let goldDeep = NSColor(srgbRed: 0.910, green: 0.650, blue: 0.290, alpha: 1)
let cream = NSColor(srgbRed: 0.937, green: 0.910, blue: 0.870, alpha: 1)
let ivory = NSColor(srgbRed: 1.000, green: 0.957, blue: 0.878, alpha: 1)
let amber = NSColor(srgbRed: 0.690, green: 0.420, blue: 0.130, alpha: 1)

func render(width: Int, height: Int, scale: CGFloat = 1, _ draw: (CGRect) -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(CGFloat(width) * scale),
                               pixelsHigh: Int(CGFloat(height) * scale), bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height) // points; pixels = points × scale
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    draw(CGRect(x: 0, y: 0, width: width, height: height))
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func png(_ rep: NSBitmapImageRep) -> Data { rep.representation(using: .png, properties: [:])! }

/// The Halo ring: gold stroke with a soft glow and a light-to-deep sheen.
func drawRing(center: CGPoint, diameter: CGFloat, lineWidth: CGFloat, glow: CGFloat) {
    let rect = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
    let ring = NSBezierPath(ovalIn: rect)
    ring.lineWidth = lineWidth

    // Glow pass
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = gold.withAlphaComponent(0.55)
    shadow.shadowBlurRadius = glow
    shadow.shadowOffset = .zero
    shadow.set()
    gold.setStroke()
    ring.stroke()
    NSGraphicsContext.restoreGraphicsState()

    // Sheen: clip to the stroke outline and fill with a vertical gradient
    NSGraphicsContext.saveGraphicsState()
    let outline = ring.cgPath.copy(strokingWithWidth: lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 10)
    NSBezierPath(cgPath: outline).addClip()
    NSGradient(colors: [goldLight, gold, goldDeep])!.draw(in: rect.insetBy(dx: -lineWidth, dy: -lineWidth), angle: -90)
    NSGraphicsContext.restoreGraphicsState()
}

// MARK: App icon

func drawIcon(_ canvas: CGRect) {
    let s = canvas.width / 1024
    // Apple's macOS icon grid: 824pt body inset 100pt, ~185pt corner radius.
    let body = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let shape = NSBezierPath(roundedRect: body, xRadius: 185 * s, yRadius: 185 * s)

    NSGraphicsContext.saveGraphicsState()
    let drop = NSShadow()
    drop.shadowColor = NSColor.black.withAlphaComponent(0.35)
    drop.shadowBlurRadius = 24 * s
    drop.shadowOffset = NSSize(width: 0, height: -10 * s)
    drop.set()
    espresso.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    NSGradient(starting: espressoTop, ending: espressoBottom)!.draw(in: body, angle: -90)
    // faint warm bloom behind the ring
    NSGradient(colors: [gold.withAlphaComponent(0.10), gold.withAlphaComponent(0)])!
        .draw(fromCenter: CGPoint(x: body.midX, y: body.midY), radius: 0,
              toCenter: CGPoint(x: body.midX, y: body.midY), radius: 380 * s, options: [])
    NSGraphicsContext.restoreGraphicsState()

    // hairline edge highlight
    NSColor.white.withAlphaComponent(0.07).setStroke()
    let edge = NSBezierPath(roundedRect: body.insetBy(dx: 1.5 * s, dy: 1.5 * s), xRadius: 184 * s, yRadius: 184 * s)
    edge.lineWidth = 3 * s
    edge.stroke()

    drawRing(center: CGPoint(x: body.midX, y: body.midY), diameter: 430 * s, lineWidth: 58 * s, glow: 70 * s)
}

let iconset = outDir.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = base * scale
        let rep = render(width: px, height: px) { drawIcon($0) }
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try png(rep).write(to: iconset.appendingPathComponent(name))
    }
}
try png(render(width: 1024, height: 1024) { drawIcon($0) }).write(to: outDir.appendingPathComponent("AppIcon-1024.png"))

// MARK: DMG background (660 × 400 window; Halo icon at x=170, Applications at x=490, y=205 from top)

let dmgW = 660, dmgH = 400
let iconY: CGFloat = 400 - 205 // flip: Finder measures from the top

func drawBackground(_ canvas: CGRect) {
    espresso.setFill()
    canvas.fill()
    NSGradient(colors: [espressoTop.withAlphaComponent(0.9), espressoBottom.withAlphaComponent(0.0)])!
        .draw(fromCenter: CGPoint(x: canvas.midX, y: canvas.maxY + 60), radius: 0,
              toCenter: CGPoint(x: canvas.midX, y: canvas.maxY + 60), radius: 520, options: [])

    // Angelic light: faint rays falling from above…
    NSGraphicsContext.saveGraphicsState()
    let origin = CGPoint(x: canvas.midX, y: canvas.maxY + 140)
    for (angle, width, alpha) in [(-24.0, 70.0, 0.05), (-11.0, 54.0, 0.07), (0.0, 90.0, 0.08), (12.0, 58.0, 0.07), (25.0, 66.0, 0.05)] {
        let rad = angle * .pi / 180
        let reach: CGFloat = 520
        let tip = CGPoint(x: origin.x + sin(rad) * reach, y: origin.y - cos(rad) * reach)
        let perp = CGPoint(x: cos(rad), y: sin(rad))
        let ray = NSBezierPath()
        ray.move(to: CGPoint(x: origin.x - perp.x * 6, y: origin.y - perp.y * 6))
        ray.line(to: CGPoint(x: origin.x + perp.x * 6, y: origin.y + perp.y * 6))
        ray.line(to: CGPoint(x: tip.x + perp.x * width, y: tip.y + perp.y * width))
        ray.line(to: CGPoint(x: tip.x - perp.x * width, y: tip.y - perp.y * width))
        ray.close()
        NSGraphicsContext.saveGraphicsState()
        ray.addClip()
        NSGradient(colors: [ivory.withAlphaComponent(alpha), ivory.withAlphaComponent(0)])!
            .draw(from: origin, to: tip, options: [])
        NSGraphicsContext.restoreGraphicsState()
    }
    NSGraphicsContext.restoreGraphicsState()

    // …pooling into a soft glow behind both icons, bright enough for Finder's black labels.
    NSGraphicsContext.saveGraphicsState()
    let glowCenter = CGPoint(x: canvas.midX, y: iconY - 18)
    let transform = NSAffineTransform()
    transform.translateX(by: glowCenter.x, yBy: glowCenter.y)
    transform.scaleX(by: 1.0, yBy: 0.38)
    transform.concat()
    NSGradient(colorsAndLocations:
        (ivory.withAlphaComponent(0.92), 0.0),
        (ivory.withAlphaComponent(0.86), 0.42),
        (NSColor(srgbRed: 0.99, green: 0.88, blue: 0.66, alpha: 0.55), 0.62),
        (NSColor(srgbRed: 0.98, green: 0.80, blue: 0.50, alpha: 0.18), 0.82),
        (gold.withAlphaComponent(0.0), 1.0))!
        .draw(fromCenter: .zero, radius: 0, toCenter: .zero, radius: 330, options: [])
    NSGraphicsContext.restoreGraphicsState()

    // Title
    let title = NSAttributedString(string: "Drag Halo to Applications", attributes: [
        .font: NSFont.systemFont(ofSize: 20, weight: .semibold),
        .foregroundColor: cream,
        .kern: 0.2,
    ])
    let tSize = title.size()
    title.draw(at: CGPoint(x: canvas.midX - tSize.width / 2, y: canvas.maxY - 78))

    // Arrow between the two icons
    let start = CGPoint(x: 170 + 78, y: iconY)
    let end = CGPoint(x: 490 - 78, y: iconY)
    let shaft = NSBezierPath()
    shaft.move(to: start)
    shaft.line(to: CGPoint(x: end.x - 6, y: end.y))
    shaft.lineWidth = 3
    shaft.lineCapStyle = .round
    shaft.setLineDash([2, 9], count: 2, phase: 0)
    amber.withAlphaComponent(0.85).setStroke()
    shaft.stroke()

    let head = NSBezierPath()
    head.move(to: CGPoint(x: end.x - 14, y: end.y + 11))
    head.line(to: end)
    head.line(to: CGPoint(x: end.x - 14, y: end.y - 11))
    head.lineWidth = 3
    head.lineCapStyle = .round
    head.lineJoinStyle = .round
    amber.setStroke()
    head.stroke()

    // Footer: small ring + tagline
    let tagline = NSAttributedString(string: "Your AI, always within reach.", attributes: [
        .font: NSFont.systemFont(ofSize: 12.5, weight: .regular),
        .foregroundColor: cream.withAlphaComponent(0.55),
    ])
    let tg = tagline.size()
    let ringD: CGFloat = 11
    let total = ringD + 8 + tg.width
    let x0 = canvas.midX - total / 2
    drawRing(center: CGPoint(x: x0 + ringD / 2, y: 52 + tg.height / 2 - 1), diameter: ringD, lineWidth: 2.2, glow: 5)
    tagline.draw(at: CGPoint(x: x0 + ringD + 8, y: 52))
}

let bg1 = render(width: dmgW, height: dmgH, scale: 1) { drawBackground($0) }
let bg2 = render(width: dmgW, height: dmgH, scale: 2) { drawBackground($0) }
try png(bg1).write(to: outDir.appendingPathComponent("dmg-background.png"))
try png(bg2).write(to: outDir.appendingPathComponent("dmg-background@2x.png"))
print("Wrote icon set and DMG backgrounds to \(outDir.path)")
