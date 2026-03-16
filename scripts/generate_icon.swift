#!/usr/bin/env swift
import AppKit

/// Draw a pencil icon on a canvas of the given size
func drawPencilIcon(size: Int) -> NSImage {
    let s = CGFloat(size)
    let image = NSImage(size: NSSize(width: s, height: s))
    image.lockFocus()

    let ctx = NSGraphicsContext.current!.cgContext

    // Background: rounded rectangle with gradient
    let bgRect = CGRect(x: s * 0.08, y: s * 0.08, width: s * 0.84, height: s * 0.84)
    let bgPath = CGPath(roundedRect: bgRect, cornerWidth: s * 0.18, cornerHeight: s * 0.18, transform: nil)
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    // Gradient: blue to purple
    let colors = [
        CGColor(red: 0.25, green: 0.47, blue: 0.95, alpha: 1.0),
        CGColor(red: 0.55, green: 0.30, blue: 0.92, alpha: 1.0),
    ]
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])
    ctx.restoreGState()

    // Draw pencil shape (tilted ~45 degrees)
    ctx.saveGState()

    // Move origin to center and rotate
    ctx.translateBy(x: s * 0.5, y: s * 0.5)
    ctx.rotate(by: -CGFloat.pi / 4)

    let pencilWidth = s * 0.14
    let pencilHeight = s * 0.52
    let tipHeight = s * 0.10

    // Pencil body (yellow-ish)
    let bodyRect = CGRect(x: -pencilWidth / 2, y: -pencilHeight / 2 + tipHeight, width: pencilWidth, height: pencilHeight - tipHeight)
    ctx.setFillColor(CGColor(red: 1.0, green: 0.85, blue: 0.25, alpha: 1.0))
    ctx.fill(bodyRect)

    // Pencil body stripe (darker)
    let stripeRect = CGRect(x: -pencilWidth / 6, y: -pencilHeight / 2 + tipHeight, width: pencilWidth / 3, height: pencilHeight - tipHeight)
    ctx.setFillColor(CGColor(red: 0.9, green: 0.72, blue: 0.15, alpha: 1.0))
    ctx.fill(stripeRect)

    // Eraser top (pink)
    let eraserRect = CGRect(x: -pencilWidth / 2, y: pencilHeight / 2 - s * 0.06, width: pencilWidth, height: s * 0.06)
    ctx.setFillColor(CGColor(red: 0.95, green: 0.55, blue: 0.60, alpha: 1.0))
    ctx.fill(eraserRect)

    // Metal band
    let bandRect = CGRect(x: -pencilWidth / 2 - s * 0.01, y: pencilHeight / 2 - s * 0.09, width: pencilWidth + s * 0.02, height: s * 0.03)
    ctx.setFillColor(CGColor(red: 0.75, green: 0.75, blue: 0.78, alpha: 1.0))
    ctx.fill(bandRect)

    // Pencil tip (triangle)
    let tipPath = CGMutablePath()
    tipPath.move(to: CGPoint(x: -pencilWidth / 2, y: -pencilHeight / 2 + tipHeight))
    tipPath.addLine(to: CGPoint(x: pencilWidth / 2, y: -pencilHeight / 2 + tipHeight))
    tipPath.addLine(to: CGPoint(x: 0, y: -pencilHeight / 2))
    tipPath.closeSubpath()
    ctx.addPath(tipPath)
    ctx.setFillColor(CGColor(red: 0.85, green: 0.75, blue: 0.60, alpha: 1.0))
    ctx.fillPath()

    // Tip point (dark graphite)
    let pointPath = CGMutablePath()
    pointPath.move(to: CGPoint(x: -pencilWidth / 6, y: -pencilHeight / 2 + tipHeight * 0.4))
    pointPath.addLine(to: CGPoint(x: pencilWidth / 6, y: -pencilHeight / 2 + tipHeight * 0.4))
    pointPath.addLine(to: CGPoint(x: 0, y: -pencilHeight / 2))
    pointPath.closeSubpath()
    ctx.addPath(pointPath)
    ctx.setFillColor(CGColor(red: 0.25, green: 0.25, blue: 0.28, alpha: 1.0))
    ctx.fillPath()

    ctx.restoreGState()

    image.unlockFocus()
    return image
}

/// Save NSImage as PNG
func savePNG(_ image: NSImage, to path: String) {
    guard let tiffData = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiffData),
          let pngData = bitmap.representation(using: .png, properties: [:])
    else {
        print("Failed to create PNG data")
        return
    }
    try! pngData.write(to: URL(fileURLWithPath: path))
}

// Generate all required icon sizes
let iconsetDir = "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: iconsetDir, withIntermediateDirectories: true)

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (name, size) in sizes {
    let img = drawPencilIcon(size: size)
    savePNG(img, to: "\(iconsetDir)/\(name)")
    print("Generated \(name) (\(size)x\(size))")
}

print("Done. Now run: iconutil -c icns \(iconsetDir)")
