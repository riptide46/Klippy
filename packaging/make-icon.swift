#!/usr/bin/env swift
import AppKit
import CoreGraphics

// Renders the Klippy app icon (rounded square with accent gradient + white "K")
// at all sizes Apple's iconutil expects, then assembles them into AppIcon.icns.

let scriptDir = URL(fileURLWithPath: CommandLine.arguments[0])
    .deletingLastPathComponent()
let iconsetDir = scriptDir.appendingPathComponent("Klippy.iconset")
let outputIcns = scriptDir.appendingPathComponent("AppIcon.icns")

try? FileManager.default.removeItem(at: iconsetDir)
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

// (size, suffix) pairs that iconutil requires
let variants: [(Int, String)] = [
    (16,   "icon_16x16.png"),
    (32,   "icon_16x16@2x.png"),
    (32,   "icon_32x32.png"),
    (64,   "icon_32x32@2x.png"),
    (128,  "icon_128x128.png"),
    (256,  "icon_128x128@2x.png"),
    (256,  "icon_256x256.png"),
    (512,  "icon_256x256@2x.png"),
    (512,  "icon_512x512.png"),
    (1024, "icon_512x512@2x.png"),
]

func renderIcon(size: Int) -> Data {
    let s = CGFloat(size)
    let image = NSImage(size: NSSize(width: s, height: s), flipped: false) { _ in
        // Inset slightly so the rounded square doesn't touch image edges
        let inset = s * 0.08
        let rect = NSRect(x: inset, y: inset, width: s - 2*inset, height: s - 2*inset)
        let radius = (s - 2*inset) * 0.225  // matches macOS app-icon corner radius

        // Background gradient — system-blue accent with subtle vertical fade
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        path.addClip()

        let gradient = NSGradient(colors: [
            NSColor(calibratedRed: 0.20, green: 0.50, blue: 1.00, alpha: 1.0),
            NSColor(calibratedRed: 0.05, green: 0.30, blue: 0.85, alpha: 1.0)
        ])!
        gradient.draw(in: rect, angle: -90)

        // Subtle inner highlight along the top
        let highlight = NSBezierPath(rect: NSRect(
            x: rect.minX, y: rect.midY, width: rect.width, height: rect.height / 2
        ))
        NSColor.white.withAlphaComponent(0.08).setFill()
        highlight.fill()

        // White "K" — heavy rounded font centered, scaled to ~60% of bounds
        let fontSize = s * 0.62
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .heavy),
            .foregroundColor: NSColor.white,
            .paragraphStyle: para
        ]
        let glyph = NSAttributedString(string: "K", attributes: attrs)
        let textSize = glyph.size()
        let textRect = NSRect(
            x: 0,
            y: (s - textSize.height) / 2 - s * 0.02,
            width: s,
            height: textSize.height
        )

        // Soft drop-shadow under the K for depth
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
        shadow.shadowOffset = NSSize(width: 0, height: -s * 0.012)
        shadow.shadowBlurRadius = s * 0.025
        shadow.set()

        glyph.draw(in: textRect)

        return true
    }

    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:])
    else { fatalError("Failed to render PNG at size \(size)") }
    return png
}

for (size, name) in variants {
    let data = renderIcon(size: size)
    let url = iconsetDir.appendingPathComponent(name)
    try data.write(to: url)
    print("✓ \(name) (\(size)px)")
}

// Convert iconset → icns
let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetDir.path, "-o", outputIcns.path]
try proc.run()
proc.waitUntilExit()
guard proc.terminationStatus == 0 else {
    fatalError("iconutil failed with status \(proc.terminationStatus)")
}

print("✓ \(outputIcns.lastPathComponent)")
