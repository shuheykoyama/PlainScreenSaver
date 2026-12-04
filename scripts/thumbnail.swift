import AppKit
// Draws the screensaver thumbnail into the extension's asset catalog, and a
// larger copy of the same picture for the README.
// usage: swift scripts/thumbnail.swift   (from the repository root)
// A campfire on a forest riverbank in dim early-afternoon light, framed by
// corner crop marks: one picture, shown full screen.
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}
func vgrad(_ ctx: CGContext, _ r: CGRect, _ stops: [(CGFloat, CGColor)]) {
    let g = CGGradient(colorsSpace: space, colors: stops.map { $0.1 } as CFArray, locations: stops.map { $0.0 })!
    ctx.drawLinearGradient(g, start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.maxY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
/// A row of pine silhouettes: each tree is a tall triangle standing on `base`.
func pines(_ ctx: CGContext, _ W: CGFloat, base: CGFloat, height: CGFloat, width: CGFloat, step: CGFloat, jitter: [CGFloat], color: CGColor) {
    ctx.setFillColor(color)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: base))
    var x: CGFloat = -width / 2, i = 0
    while x < W + width {
        let h = height * jitter[i % jitter.count]
        ctx.move(to: CGPoint(x: x - width / 2, y: base))
        ctx.addLine(to: CGPoint(x: x, y: base + h))
        ctx.addLine(to: CGPoint(x: x + width / 2, y: base))
        ctx.fillPath()
        x += step * (0.8 + 0.4 * jitter[(i + 2) % jitter.count] / 1.2); i += 1
    }
}
func draw(_ W: Int, _ H: Int) -> CGImage {
    let w = CGFloat(W), h = CGFloat(H)
    let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let full = CGRect(x: 0, y: 0, width: w, height: h)
    // Hazy afternoon sky: slate blue at the top, pale grey-green near the horizon.
    vgrad(ctx, full, [(0.30, rgb(0xC3CFC6)), (0.65, rgb(0x9FB3B3)), (1.0, rgb(0x6F8794))])
    // Far and near forest.
    pines(ctx, w, base: h * 0.30, height: h * 0.28, width: h * 0.16, step: h * 0.11, jitter: [1.0, 0.8, 1.15, 0.9, 1.05, 0.75], color: rgb(0x6E8366))
    pines(ctx, w, base: h * 0.30, height: h * 0.28, width: h * 0.22, step: h * 0.17, jitter: [0.9, 1.15, 0.8, 1.05, 0.95, 1.2], color: rgb(0x2E4235))
    // River winding from the bottom left back to the trees, reflecting the sky.
    ctx.saveGState()
    let river = CGMutablePath()
    river.move(to: CGPoint(x: w * 0.02, y: 0))
    river.addCurve(to: CGPoint(x: w * 0.46, y: h * 0.30), control1: CGPoint(x: w * 0.25, y: h * 0.12), control2: CGPoint(x: w * 0.30, y: h * 0.26))
    river.addLine(to: CGPoint(x: w * 0.56, y: h * 0.30))
    river.addCurve(to: CGPoint(x: w * 0.44, y: 0), control1: CGPoint(x: w * 0.44, y: h * 0.22), control2: CGPoint(x: w * 0.60, y: h * 0.10))
    river.closeSubpath()
    ctx.addPath(river); ctx.clip()
    vgrad(ctx, CGRect(x: 0, y: 0, width: w, height: h * 0.30), [(0, rgb(0x4F6B75)), (1, rgb(0xA9BDBB))])
    ctx.setFillColor(rgb(0xFFFFFF, 0.35))
    for (rx, ry, rw) in [(0.30, 0.10, 0.10), (0.40, 0.19, 0.07), (0.48, 0.26, 0.04)] as [(CGFloat, CGFloat, CGFloat)] {
        ctx.fill(CGRect(x: rx * w, y: ry * h, width: rw * w, height: h * 0.012))
    }
    ctx.restoreGState()
    // Campfire on the right bank: glow, logs, flames.
    let fx = w * 0.72, fy = h * 0.14, u = h
    let glow = CGGradient(colorsSpace: space, colors: [rgb(0xFFB547, 0.38), rgb(0xFFB547, 0.0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: fx, y: fy + u * 0.06), startRadius: 0, endCenter: CGPoint(x: fx, y: fy + u * 0.06), endRadius: u * 0.30, options: [])
    ctx.setLineCap(.round); ctx.setLineWidth(u * 0.035); ctx.setStrokeColor(rgb(0x5A3420))
    ctx.move(to: CGPoint(x: fx - u * 0.09, y: fy - u * 0.02)); ctx.addLine(to: CGPoint(x: fx + u * 0.09, y: fy + u * 0.03)); ctx.strokePath()
    ctx.move(to: CGPoint(x: fx - u * 0.09, y: fy + u * 0.03)); ctx.addLine(to: CGPoint(x: fx + u * 0.09, y: fy - u * 0.02)); ctx.strokePath()
    func flame(_ cx: CGFloat, _ base: CGFloat, _ fh: CGFloat, _ fw: CGFloat, _ c: CGColor) {
        ctx.setFillColor(c)
        ctx.move(to: CGPoint(x: cx - fw / 2, y: base))
        ctx.addCurve(to: CGPoint(x: cx, y: base + fh), control1: CGPoint(x: cx - fw * 0.7, y: base + fh * 0.45), control2: CGPoint(x: cx - fw * 0.1, y: base + fh * 0.7))
        ctx.addCurve(to: CGPoint(x: cx + fw / 2, y: base), control1: CGPoint(x: cx + fw * 0.15, y: base + fh * 0.65), control2: CGPoint(x: cx + fw * 0.7, y: base + fh * 0.4))
        ctx.closePath(); ctx.fillPath()
    }
    flame(fx, fy, u * 0.20, u * 0.13, rgb(0xFF6A2B))
    flame(fx + u * 0.005, fy, u * 0.13, u * 0.08, rgb(0xFFC23D))
    flame(fx + u * 0.008, fy, u * 0.07, u * 0.04, rgb(0xFFF1A8))
    // Sparks.
    ctx.setFillColor(rgb(0xFFD36B, 0.9))
    for (dx, dy) in [(-0.03, 0.27), (0.04, 0.31), (0.0, 0.36)] as [(CGFloat, CGFloat)] {
        ctx.fillEllipse(in: CGRect(x: fx + dx * u, y: fy + dy * u, width: u * 0.014, height: u * 0.014))
    }
    // F1 corner crop marks.
    let m = h * 0.09, l = h * 0.16
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.95)); ctx.setLineWidth(h * 0.035); ctx.setLineCap(.round)
    for (x, y, dx, dy) in [(m, m, 1.0, 1.0), (w - m, m, -1.0, 1.0), (m, h - m, 1.0, -1.0), (w - m, h - m, -1.0, -1.0)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
        ctx.move(to: CGPoint(x: x + dx * l, y: y)); ctx.addLine(to: CGPoint(x: x, y: y)); ctx.addLine(to: CGPoint(x: x, y: y + dy * l)); ctx.strokePath()
    }
    return ctx.makeImage()!
}
func save(_ img: CGImage, _ path: String) { try! NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path)) }
let dir = "PlainScreenSaverExtension/Assets.xcassets/thumbnail.imageset/"
save(draw(107, 65), dir + "thumbnail.png")
save(draw(214, 130), dir + "thumbnail@2x.png")
try FileManager.default.createDirectory(atPath: ".github", withIntermediateDirectories: true)
save(draw(856, 520), ".github/thumbnail.png")
