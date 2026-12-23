// Draws the app icon: a white heart with a heartbeat line through it, on red. Usage: swift scripts/make-icon.swift
import AppKit

let side = 1_024
let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let red = CGColor(srgbRed: 0.80, green: 0.13, blue: 0.18, alpha: 1)
context.setFillColor(red)
context.fill(CGRect(x: 0, y: 0, width: side, height: side))

let heart = CGMutablePath()
heart.move(to: CGPoint(x: 512, y: 200))
heart.addCurve(to: CGPoint(x: 172, y: 620), control1: CGPoint(x: 330, y: 330), control2: CGPoint(x: 172, y: 450))
heart.addCurve(to: CGPoint(x: 512, y: 710), control1: CGPoint(x: 172, y: 850), control2: CGPoint(x: 430, y: 880))
heart.addCurve(to: CGPoint(x: 852, y: 620), control1: CGPoint(x: 594, y: 880), control2: CGPoint(x: 852, y: 850))
heart.addCurve(to: CGPoint(x: 512, y: 200), control1: CGPoint(x: 852, y: 450), control2: CGPoint(x: 694, y: 330))
context.setFillColor(.white)
context.addPath(heart)
context.fillPath()

context.setStrokeColor(red)
context.setLineWidth(40)
context.setLineCap(.round)
context.setLineJoin(.round)
context.addLines(between: [(130, 540), (390, 540), (450, 660), (540, 400), (610, 590), (650, 540), (894, 540)]
    .map { CGPoint(x: $0.0, y: $0.1) })
context.strokePath()

let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
try png.write(to: URL(filePath: "App/Assets.xcassets/AppIcon.appiconset/AppIcon.png"))
