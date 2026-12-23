// Renders the app icon set and the menu pictures from code, so the project needs no design tool to produce
// VieTyperApp/Resources/Assets.xcassets/AppIcon.appiconset and MenuIcon.pdf, which the input method shows in the
// input menu and the app in the menu bar.
//
// The icon is a rounded square in the app's colour with two layers on it: behind, see-through, the letter as it is typed;
// in front, solid, the hat the app puts on it, drawn as the Vietnamese conical hat: "o" becomes "ô".
// All of the author's apps are built this way.
//
// Run once (or whenever the look changes):
//   swift scripts/generate-app-icon.swift
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments.first!).deletingLastPathComponent().deletingLastPathComponent()
let iconset = root.appendingPathComponent("VieTyperApp/Resources/Assets.xcassets/AppIcon.appiconset")
let assets = root.appendingPathComponent("VieTyperApp/Resources/Assets.xcassets")
let inputMethod = root.appendingPathComponent("VieTyperIM/Resources")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: inputMethod, withIntermediateDirectories: true)

let tileTop: UInt32 = 0xF4574B, tileBottom: UInt32 = 0xB3151B, ink: UInt32 = 0xFFFFFF
/// A light glyph on a deep tile, or a dark glyph on a bright one. The layer behind and the shadow follow from it.
let inkIsLight = true

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

/// A rectangle with round corners.
func bar(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerWidth: radius, cornerHeight: radius, transform: nil)
}

/// The conical hat: a point on top, a wide brim, and a bottom edge that curves down. `width` rounds its corners.
func hat(_ c: CGContext, top: CGPoint, right: CGPoint, sag: CGFloat, _ width: CGFloat) {
    let path = CGMutablePath()
    path.move(to: top)
    path.addLine(to: right)
    path.addQuadCurve(to: p(2 * top.x - right.x, right.y), control: p(top.x, right.y + sag))
    path.closeSubpath()
    c.setLineWidth(width); c.setLineJoin(.round)
    c.addPath(path); c.drawPath(using: .fillStroke)
}

/// A filled circle with a round hole in the middle.
func ring(_ c: CGContext, _ center: CGPoint, _ outer: CGFloat, _ inner: CGFloat) {
    for radius in [outer, inner] {
        c.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
    c.fillPath(using: .evenOdd)
}

/// A gradient from the top of the tile to its bottom. Each stop is a place between 0 and 1 and a colour.
func shade(_ c: CGContext, _ stops: [(CGFloat, CGColor)]) {
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { $0.1 } as CFArray, locations: stops.map { $0.0 })!
    c.drawLinearGradient(gradient, start: p(0, 100), end: p(0, 924), options: [])
}

/// The layer behind: the letter as it is typed.
func drawBack(_ c: CGContext) {
    ring(c, p(512, 614), 150, 64)
}

/// The layer in front: the hat mark, the one Vietnamese puts on a, e and o, as the conical hat.
func drawFront(_ c: CGContext) {
    hat(c, top: p(512, 296), right: p(770, 446), sag: 74, 48)
}

/// Drawn on a 1024-point canvas with y pointing down; every size is scaled down from it.
/// A shadow is measured in pixels, not in points of the canvas, so it takes `scale`.
func drawIcon(_ c: CGContext, scale: CGFloat) {
    // macOS icon grid: the rounded square occupies about 80% of the canvas.
    let tile = bar(100, 100, 824, 824, 185)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -22 * scale), blur: 40 * scale, color: color(0x000000, 0.3))
    c.addPath(tile); c.setFillColor(color(tileBottom)); c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(tile); c.clip()
    shade(c, [(0, color(tileTop)), (1, color(tileBottom))])
    shade(c, [(0, color(0xFFFFFF, 0.26)), (0.5, color(0xFFFFFF, 0)), (1, color(0xFFFFFF, 0))])
    c.restoreGState()

    // A light rim at the top edge and a dark one at the bottom.
    c.saveGState()
    c.addPath(bar(102, 102, 820, 820, 183)); c.setLineWidth(4); c.replacePathWithStrokedPath(); c.clip()
    shade(c, [(0, color(0xFFFFFF, 0.6)), (0.35, color(0xFFFFFF, 0)), (1, color(0x000000, 0.16))])
    c.restoreGState()

    c.saveGState()
    c.setAlpha(inkIsLight ? 0.4 : 0.24)
    c.beginTransparencyLayer(auxiliaryInfo: nil)
    c.setFillColor(color(ink)); c.setStrokeColor(color(ink))
    drawBack(c)
    c.endTransparencyLayer()
    c.restoreGState()

    c.saveGState()
    if inkIsLight {
        c.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 24 * scale, color: color(tileBottom, 0.55))
    } else {
        c.setShadow(offset: CGSize(width: 0, height: -6 * scale), blur: 16 * scale, color: color(0xFFFFFF, 0.35))
    }
    c.beginTransparencyLayer(auxiliaryInfo: nil)
    c.setFillColor(color(ink)); c.setStrokeColor(color(ink))
    drawFront(c)
    c.endTransparencyLayer()
    c.restoreGState()
}

// Contents.json already lists these file names, so only the pictures are written.
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let pixels = points * scale
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    context.interpolationQuality = .high
    // The canvas is 1024 points with y pointing down, as the numbers above are written.
    let factor = CGFloat(pixels) / 1024
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: factor, y: -factor)
    drawIcon(context, scale: factor)
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try rep.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
}
print("Wrote 10 icons to \(iconset.path)")

/// The same letter and hat for the input menu, drawn on an 18 × 16 point canvas with y pointing down.
/// The hat sits above the letter with a gap, since one colour cannot show one shape in front of another.
/// Only the alpha matters: the system paints a template picture in the colour of the menu bar's text.
func drawMenuGlyph(_ c: CGContext, hat alpha: CGFloat) {
    c.setFillColor(color(0x000000)); c.setStrokeColor(color(0x000000))
    ring(c, p(9, 11.3), 4.2, 2.4)
    c.setAlpha(alpha)
    c.beginTransparencyLayer(auxiliaryInfo: nil)
    hat(c, top: p(9, 1.2), right: p(15.4, 4.7), sag: 1.8, 1.2)
    c.endTransparencyLayer()
}

// MenuIcon: Vietnamese is on. MenuIconOff: the letter stays and its hat fades, since no marks are being added.
for (name, alpha) in [("MenuIcon", CGFloat(1)), ("MenuIconOff", CGFloat(0.3))] {
    // The same picture twice: the input method's bundle, and the image set the app already has for it.
    for folder in [inputMethod, assets.appendingPathComponent("\(name).imageset")] {
        var box = CGRect(x: 0, y: 0, width: 18, height: 16)
        let context = CGContext(folder.appendingPathComponent("\(name).pdf") as CFURL, mediaBox: &box, nil)!
        context.beginPDFPage(nil)
        context.translateBy(x: 0, y: box.height)
        context.scaleBy(x: 1, y: -1)
        drawMenuGlyph(context, hat: alpha)
        context.endPDFPage()
        context.closePDF()
    }
}
print("Wrote 2 menu pictures to \(inputMethod.path) and \(assets.path)")
