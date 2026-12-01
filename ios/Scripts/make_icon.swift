// Draws the EDITH app icon (1024 x 1024 PNG): a glowing cyan reactor on near-black.
//   swiftc Scripts/make_icon.swift -o make_icon && ./make_icon <output.png>
import CoreGraphics
import Foundation
import ImageIO

guard CommandLine.arguments.count >= 2 else {
    FileHandle.standardError.write("usage: make_icon <output.png>\n".data(using: .utf8)!)
    exit(2)
}

let side = 1024
let size = CGFloat(side)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                          space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { exit(1) }

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

let center = CGPoint(x: size / 2, y: size / 2)
let cyan = color(0.20, 0.82, 1.0)
let cyanGlow = color(0.20, 0.82, 1.0, 0.55)

func ring(_ radius: CGFloat, width: CGFloat, _ c: CGColor) {
    ctx.setStrokeColor(c)
    ctx.setLineWidth(width)
    ctx.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    ctx.strokePath()
}

func disc(_ radius: CGFloat, _ c: CGColor) {
    ctx.setFillColor(c)
    ctx.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
}

// Background: deep navy into black.
let bg = CGGradient(colorsSpace: space,
                    colors: [color(0.04, 0.09, 0.15), color(0.0, 0.01, 0.03)] as CFArray,
                    locations: [0, 1])!
ctx.drawRadialGradient(bg, startCenter: center, startRadius: 0, endCenter: center, endRadius: size * 0.72,
                       options: [.drawsAfterEndLocation])

// Outer housing: a dark disc with a thin steel-blue rim.
disc(420, color(0.03, 0.06, 0.10))
ring(420, width: 10, color(0.16, 0.30, 0.42))

// Tick marks around the rim, every 6 degrees, longer every 30.
ctx.setLineCap(.round)
for i in 0..<60 {
    let a = CGFloat(i) * .pi / 30
    let long = i % 5 == 0
    let r1: CGFloat = long ? 352 : 368
    let r2: CGFloat = 396
    ctx.setStrokeColor(long ? color(0.45, 0.80, 1.0, 0.95) : color(0.30, 0.55, 0.75, 0.7))
    ctx.setLineWidth(long ? 9 : 5)
    ctx.move(to: CGPoint(x: center.x + cos(a) * r1, y: center.y + sin(a) * r1))
    ctx.addLine(to: CGPoint(x: center.x + cos(a) * r2, y: center.y + sin(a) * r2))
    ctx.strokePath()
}

// The glowing cyan ring, with a soft halo.
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 70, color: cyan)
ring(255, width: 74, cyan)
ctx.restoreGState()
ring(255, width: 74, cyan)
ring(255, width: 16, color(0.78, 0.96, 1.0))

// Black gap, then the bright white core with a cyan pupil.
disc(205, color(0.0, 0.02, 0.05))
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 60, color: cyanGlow)
disc(150, color(0.97, 0.99, 1.0))
ctx.restoreGState()
let pupil = CGGradient(colorsSpace: space,
                       colors: [color(0.55, 0.92, 1.0), color(0.10, 0.70, 0.98)] as CFArray,
                       locations: [0, 1])!
ctx.saveGState()
ctx.addEllipse(in: CGRect(x: center.x - 62, y: center.y - 62, width: 124, height: 124))
ctx.clip()
ctx.drawRadialGradient(pupil, startCenter: center, startRadius: 0, endCenter: center, endRadius: 62, options: [])
ctx.restoreGState()

guard let image = ctx.makeImage() else { exit(1) }
let url = URL(fileURLWithPath: CommandLine.arguments[1])
guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { exit(1) }
CGImageDestinationAddImage(dest, image, nil)
guard CGImageDestinationFinalize(dest) else { exit(1) }
print("wrote \(url.path)")
