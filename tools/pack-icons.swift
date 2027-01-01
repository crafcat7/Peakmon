#!/usr/bin/env swift
// Run from the repository root on macOS when the master PNG changes.
// Keep the generated catalogs in the repository so builds need no artwork tools.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let master = URL(fileURLWithPath: "assets/peakmon.png")
let image = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(master as CFURL, nil)!, 0, nil)!
precondition(image.width == 1024 && image.height == 1024)

func png(_ pixels: Int, inset: Int = 0) -> Data {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    let side = pixels - 2 * inset
    context.draw(image, in: CGRect(x: inset, y: inset, width: side, height: side))
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, context.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dest))
    return data as Data
}

// The source tile is already rounded. Leave transparent space around it on macOS.
let catalog = URL(fileURLWithPath: "platform/macos/MenuBar/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: catalog, withIntermediateDirectories: true)
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let filename = "peakmon-\(pixels).png"
        let margin = Int((Double(pixels) * 100 / 1024).rounded())
        try png(pixels, inset: margin).write(to: catalog.appendingPathComponent(filename))
        images.append([
            "idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": filename,
        ])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: catalog.appendingPathComponent("Contents.json"))

// ICO directory entries reference PNG frames. A zero dimension denotes 256 pixels.
let sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
var directory = Data([0, 0, 1, 0, UInt8(sizes.count), 0])
var frames = Data()
for size in sizes {
    let dimension = UInt8(truncatingIfNeeded: size)
    let frame = png(size)
    directory.append(contentsOf: [dimension, dimension, 0, 0, 1, 0, 32, 0])
    for value in [frame.count, 6 + sizes.count * 16 + frames.count] {
        withUnsafeBytes(of: UInt32(value).littleEndian) { directory.append(contentsOf: $0) }
    }
    frames.append(frame)
}
try (directory + frames).write(to: URL(fileURLWithPath: "platform/windows/peakmon.ico"))
