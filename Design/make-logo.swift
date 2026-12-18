// make-logo.swift
// Draws the Block Blurst logo and app icons with CoreGraphics, so the artwork
// is reproducible and matches the in-game block shape (corner radius 18%).
//
// Run from the repository root:
//     swift Design/make-logo.swift
//
// Writes:
//   Design/logo-mark.png            1024×1024 mark on navy (same as the app icon)
//   Design/logo-wordmark.png        mark + "Block Blurst" lockup, dark text, transparent
//   Design/logo-wordmark-dark.png   the same with light text, for dark backgrounds
//   Design/logo-mark.svg            vector version of the mark
//   Block Blurst/Block Blurst/Assets.xcassets/AppIcon.appiconset/
//       AppIcon.png, AppIcon-Dark.png, AppIcon-Tinted.png
//
// The mark: a staircase of six blocks — a row about to clear — with the
// top-right block bursting out of the grid and throwing off two shards.

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: Palette (Dusk, dark variant: brighter pieces read best on navy)

struct RGB { let r, g, b: CGFloat }
func hex(_ v: UInt32) -> RGB {
    RGB(r: CGFloat((v >> 16) & 0xFF) / 255, g: CGFloat((v >> 8) & 0xFF) / 255, b: CGFloat(v & 0xFF) / 255)
}
let navy = hex(0x1C1E2D)
let mint = hex(0x3FD6C8), azure = hex(0x64C3F8), apricot = hex(0xFFC066)
let pink = hex(0xFF8FA2), violet = hex(0xAE79EE), indigo = hex(0x7382FF)
let lightText = hex(0x22243A)

// MARK: Geometry (1024 canvas, y down)

struct Block {
    let cx, cy, size, angle: CGFloat   // center, side, rotation in degrees
    let color: RGB
    let gray: CGFloat                  // luminance used for the tinted icon
}

let cell: CGFloat = 232, gap: CGFloat = 28
let origin: CGFloat = (1024 - (3 * cell + 2 * gap)) / 2
func center(_ row: Int, _ col: Int) -> (CGFloat, CGFloat) {
    (origin + CGFloat(col) * (cell + gap) + cell / 2, origin + CGFloat(row) * (cell + gap) + cell / 2)
}
func gridBlock(_ row: Int, _ col: Int, _ color: RGB, _ gray: CGFloat) -> Block {
    let (x, y) = center(row, col)
    return Block(cx: x, cy: y, size: cell, angle: 0, color: color, gray: gray)
}

let burstCenter = center(0, 2)
let blocks: [Block] = [
    gridBlock(0, 0, mint, 0.80),
    gridBlock(1, 0, azure, 0.72),
    gridBlock(1, 1, violet, 0.62),
    gridBlock(2, 0, indigo, 0.58),
    gridBlock(2, 1, apricot, 0.88),
    gridBlock(2, 2, mint, 0.80),
    // The bursting block: lifted up and out, slightly smaller, tilted.
    Block(cx: burstCenter.0 + 40, cy: burstCenter.1 - 40, size: cell * 0.9, angle: 14, color: pink, gray: 1.0),
    // Shards thrown off by the burst.
    Block(cx: center(0, 1).0 + 18, cy: center(0, 1).1 - 6, size: 70, angle: -22, color: pink, gray: 1.0),
    Block(cx: center(1, 2).0 + 30, cy: center(1, 2).1 + 4, size: 54, angle: 28, color: pink, gray: 1.0),
]

// MARK: Drawing

enum Variant { case standard, dark, tinted }

func drawMark(in ctx: CGContext, variant: Variant, background: Bool) {
    // Flip to y-down so the geometry above reads naturally.
    ctx.saveGState()
    ctx.translateBy(x: 0, y: 1024)
    ctx.scaleBy(x: 1, y: -1)

    if background {
        switch variant {
        case .standard: ctx.setFillColor(red: navy.r, green: navy.g, blue: navy.b, alpha: 1)
        case .dark: ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 0)
        case .tinted: ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        }
        ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
    }

    for b in blocks {
        ctx.saveGState()
        ctx.translateBy(x: b.cx, y: b.cy)
        ctx.rotate(by: b.angle * .pi / 180)
        let rect = CGRect(x: -b.size / 2, y: -b.size / 2, width: b.size, height: b.size)
        let path = CGPath(roundedRect: rect, cornerWidth: b.size * 0.18, cornerHeight: b.size * 0.18, transform: nil)
        if variant == .tinted {
            ctx.setFillColor(red: b.gray, green: b.gray, blue: b.gray, alpha: 1)
        } else {
            ctx.setFillColor(red: b.color.r, green: b.color.g, blue: b.color.b, alpha: 1)
        }
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()
    }
    ctx.restoreGState()
}

func makeContext(width: Int, height: Int) -> CGContext {
    CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func writePNG(_ ctx: CGContext, to path: String) {
    let url = URL(fileURLWithPath: path)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dest), "Could not write \(path)")
    print("wrote \(path)")
}

/// App icons must be opaque (except the dark variant, which iOS backs itself).
func renderIcon(_ variant: Variant, to path: String) {
    let ctx = makeContext(width: 1024, height: 1024)
    drawMark(in: ctx, variant: variant, background: true)
    if variant != .dark {
        // Flatten onto an opaque image without an alpha channel.
        let opaque = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                               space: CGColorSpace(name: CGColorSpace.sRGB)!,
                               bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        opaque.draw(ctx.makeImage()!, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
        writePNG(opaque, to: path)
    } else {
        writePNG(ctx, to: path)
    }
}

/// Mark on a rounded navy tile next to the name, on a transparent background.
func renderWordmark(to path: String, textColor: RGB) {
    let height = 320
    let line = wordmarkLine(color: textColor)
    let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
    let width = Int((CGFloat(height) + 60 + bounds.width + 12).rounded(.up))
    let ctx = makeContext(width: width, height: height)

    // Tile with the mark, scaled from 1024 to `height`.
    let scale = CGFloat(height) / 1024
    ctx.saveGState()
    ctx.scaleBy(x: scale, y: scale)
    let tile = CGPath(roundedRect: CGRect(x: 0, y: 0, width: 1024, height: 1024),
                      cornerWidth: 230, cornerHeight: 230, transform: nil)
    ctx.addPath(tile)
    ctx.clip()
    drawMark(in: ctx, variant: .standard, background: true)
    ctx.restoreGState()

    ctx.textPosition = CGPoint(x: CGFloat(height) + 60,
                               y: (CGFloat(height) - bounds.height) / 2 - bounds.minY)
    CTLineDraw(line, ctx)
    writePNG(ctx, to: path)
}

func wordmarkLine(color c: RGB) -> CTLine {
    let font = CTFontCreateUIFontForLanguage(.system, 150, nil)!
    let descriptor = CTFontDescriptorCreateWithAttributes([
        kCTFontTraitsAttribute: [kCTFontWeightTrait: 0.62],
    ] as CFDictionary)
    let heavy = CTFontCreateCopyWithAttributes(font, 150, nil, descriptor)
    let color = CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1)
    let text = NSAttributedString(string: "Block Blurst", attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): heavy,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        NSAttributedString.Key(kCTKernAttributeName as String): -2,
    ])
    return CTLineCreateWithAttributedString(text)
}

func writeSVG(to path: String) {
    func fill(_ c: RGB) -> String {
        String(format: "#%02X%02X%02X", Int(c.r * 255), Int(c.g * 255), Int(c.b * 255))
    }
    var svg = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
      <title>Block Blurst</title>
      <rect width="1024" height="1024" rx="230" fill="\(fill(navy))"/>

    """
    for b in blocks {
        let r = b.size * 0.18
        svg += String(format: "  <rect x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"%.1f\" rx=\"%.1f\" fill=\"%@\" transform=\"rotate(%.1f %.1f %.1f)\"/>\n",
                      b.cx - b.size / 2, b.cy - b.size / 2, b.size, b.size, r, fill(b.color), b.angle, b.cx, b.cy)
    }
    svg += "</svg>\n"
    try! svg.write(toFile: path, atomically: true, encoding: .utf8)
    print("wrote \(path)")
}

// MARK: Main

let iconDir = "Block Blurst/Block Blurst/Assets.xcassets/AppIcon.appiconset"
renderIcon(.standard, to: "\(iconDir)/AppIcon.png")
renderIcon(.dark, to: "\(iconDir)/AppIcon-Dark.png")
renderIcon(.tinted, to: "\(iconDir)/AppIcon-Tinted.png")
renderIcon(.standard, to: "Design/logo-mark.png")
renderWordmark(to: "Design/logo-wordmark.png", textColor: lightText)
renderWordmark(to: "Design/logo-wordmark-dark.png", textColor: hex(0xECEDF7))
writeSVG(to: "Design/logo-mark.svg")
