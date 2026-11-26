// Draws the Jarvis app icon: a voice waveform that ends in a text cursor
// ("speak → it types") on a deep blue-violet tile with a soft lavender glow.
//
//   swift scripts/make-icon.swift Resources/AppIcon.icns
//
// Renders every size macOS needs with CoreGraphics, then packs them with iconutil.
import AppKit
import CoreGraphics

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func drawIcon(size px: Int) -> CGImage {
    let s = CGFloat(px)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: s / 1024, y: s / 1024) // draw on a 1024 grid

    // macOS icon grid: 824×824 tile centered, continuous-corner radius ≈ 185.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Drop shadow under the tile.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0x000000, 0.35))
    ctx.addPath(tilePath)
    ctx.setFillColor(rgb(0x0E0D24))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    // Background: blue-violet night → purple, diagonal.
    let bg = CGGradient(colorsSpace: cs, colors: [rgb(0x0B0A1E), rgb(0x1C1846), rgb(0x3E2A78)] as CFArray,
                        locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 100, y: 100), end: CGPoint(x: 924, y: 924), options: [])

    // Soft glow behind the waveform.
    let glow = CGGradient(colorsSpace: cs, colors: [rgb(0xB68FF6, 0.34), rgb(0x8C86FF, 0.12), rgb(0x8C86FF, 0)] as CFArray,
                          locations: [0, 0.45, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 470, y: 512), startRadius: 0,
                           endCenter: CGPoint(x: 470, y: 512), endRadius: 420, options: [])

    // Top sheen.
    let sheen = CGGradient(colorsSpace: cs, colors: [rgb(0xFFFFFF, 0.10), rgb(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(sheen, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 640), options: [])

    // Waveform bars: rounded, pale lavender → lavender → blue-violet, heights shaped like a spoken word.
    let heights: [CGFloat] = [120, 230, 360, 470, 340, 250, 160]
    let barW: CGFloat = 50, gap: CGFloat = 26
    let caretGap: CGFloat = 46, caretW: CGFloat = 30, caretH: CGFloat = 470
    let totalW = CGFloat(heights.count) * barW + CGFloat(heights.count - 1) * gap + caretGap + caretW
    var x = 512 - totalW / 2
    let midY: CGFloat = 512
    let barGrad = CGGradient(colorsSpace: cs, colors: [rgb(0xE6D9FF), rgb(0xB68FF6), rgb(0x8C86FF)] as CFArray, locations: [0, 0.5, 1])!
    for h in heights {
        let r = CGRect(x: x, y: midY - h / 2, width: barW, height: h)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 30, color: rgb(0xB68FF6, 0.6))
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil))
        ctx.setFillColor(rgb(0xB68FF6))
        ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil))
        ctx.clip()
        ctx.drawLinearGradient(barGrad, start: CGPoint(x: x, y: midY + 240), end: CGPoint(x: x, y: midY - 240), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
        x += barW + gap
    }

    // Text cursor: the words land here.
    x += caretGap - gap
    let caret = CGRect(x: x, y: midY - caretH / 2, width: caretW, height: caretH)
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 36, color: rgb(0xFFFFFF, 0.7))
    ctx.addPath(CGPath(roundedRect: caret, cornerWidth: caretW / 2, cornerHeight: caretW / 2, transform: nil))
    ctx.setFillColor(rgb(0xFFFFFF))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.restoreGState()

    // Hairline edge.
    ctx.addPath(tilePath)
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.10))
    ctx.setLineWidth(3)
    ctx.strokePath()

    return ctx.makeImage()!
}

func writePNG(_ img: CGImage, _ url: URL) {
    let rep = NSBitmapImageRep(cgImage: img)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.icns")
let set = FileManager.default.temporaryDirectory.appendingPathComponent("JarvisIcon-\(getpid()).iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    writePNG(drawIcon(size: base), set.appendingPathComponent("icon_\(base)x\(base).png"))
    writePNG(drawIcon(size: base * 2), set.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
// A 1024 PNG next to the .icns, for websites and store listings.
writePNG(drawIcon(size: 1024), out.deletingPathExtension().appendingPathExtension("png"))
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", out.path]
try! p.run()
p.waitUntilExit()
try? FileManager.default.removeItem(at: set)
print(p.terminationStatus == 0 ? "Wrote \(out.path)" : "iconutil failed")
