#!/usr/bin/env swift
import AppKit

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output_png_path>\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments[1]
let size = NSSize(width: 1024, height: 1024)

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size.width),
    pixelsHigh: Int(size.height),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("Failed to allocate bitmap rep\n", stderr)
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Rounded macOS icon squircle background
let inset: CGFloat = 92
let cardRect = NSRect(x: inset, y: inset, width: size.width - inset * 2, height: size.height - inset * 2)
let path = NSBezierPath(roundedRect: cardRect, xRadius: 196, yRadius: 196)

let gradient = NSGradient(
    colors: [
        NSColor(calibratedRed: 0.16, green: 0.45, blue: 0.96, alpha: 1.0),
        NSColor(calibratedRed: 0.36, green: 0.28, blue: 0.90, alpha: 1.0)
    ]
)
gradient?.draw(in: path, angle: -45)

// Subtle inner highlight border
NSColor.white.withAlphaComponent(0.22).setStroke()
path.lineWidth = 6
path.stroke()

// Center SF Symbol book icon
let config = NSImage.SymbolConfiguration(pointSize: 430, weight: .semibold)
if let symbol = NSImage(systemSymbolName: "character.book.closed.fill", accessibilityDescription: nil)?
    .withSymbolConfiguration(config) {
    let tinted = NSImage(size: symbol.size)
    tinted.lockFocus()
    NSColor.white.set()
    let symRect = NSRect(origin: .zero, size: symbol.size)
    symbol.draw(in: symRect)
    symRect.fill(using: .sourceAtop)
    tinted.unlockFocus()

    let drawRect = NSRect(
        x: (size.width - symbol.size.width) / 2,
        y: (size.height - symbol.size.height) / 2,
        width: symbol.size.width,
        height: symbol.size.height
    )
    tinted.draw(in: drawRect)
}

NSGraphicsContext.restoreGraphicsState()

guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}

try pngData.write(to: URL(fileURLWithPath: outputPath))
print("Generated icon at \(outputPath)")
