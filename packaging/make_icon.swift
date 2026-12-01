// Draws a simple vinyl-record app icon and writes it as packaging/icon-1024.png.
// Run with: swift packaging/make_icon.swift
import AppKit

let size = 1024.0
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext

// Rounded-square backdrop (Big Sur-style icon canvas), purple-to-indigo gradient.
let backdropRadius = size * 0.225
let backdropRect = CGRect(x: 0, y: 0, width: size, height: size)
let backdropPath = CGPath(roundedRect: backdropRect, cornerWidth: backdropRadius, cornerHeight: backdropRadius, transform: nil)
ctx.addPath(backdropPath)
ctx.clip()

let colors = [
    NSColor(calibratedRed: 0.36, green: 0.20, blue: 0.80, alpha: 1.0).cgColor,
    NSColor(calibratedRed: 0.16, green: 0.09, blue: 0.45, alpha: 1.0).cgColor,
] as CFArray
let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size), end: CGPoint(x: size, y: 0), options: [])
ctx.resetClip()

// Vinyl record.
let center = CGPoint(x: size / 2, y: size / 2)
func circle(_ radius: Double, _ color: NSColor) {
    ctx.setFillColor(color.cgColor)
    ctx.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
}
circle(360, NSColor(calibratedWhite: 0.08, alpha: 1.0))

// Grooves.
ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.06).cgColor)
for r in stride(from: 110.0, through: 340.0, by: 28.0) {
    ctx.setLineWidth(3)
    ctx.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
}

// Label.
circle(95, NSColor(calibratedRed: 0.95, green: 0.35, blue: 0.25, alpha: 1.0))
circle(14, NSColor(calibratedWhite: 0.08, alpha: 1.0))

// Soft highlight for depth.
ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.05).cgColor)
ctx.fillEllipse(in: CGRect(x: center.x - 360, y: center.y, width: 720, height: 360))

image.unlockFocus()

guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    fatalError("Could not render icon")
}
let url = URL(fileURLWithPath: "packaging/icon-1024.png")
try! png.write(to: url)
print("Wrote \(url.path)")
