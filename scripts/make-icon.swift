// Draws the app icon. Run: swift scripts/make-icon.swift Emberkiln/Assets.xcassets/AppIcon.appiconset/icon-1024.png
import AppKit

let side = 1024
let space = CGColorSpaceCreateDeviceRGB()
let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}
func gradient(_ colors: [CGColor], _ stops: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops)!
}

// Night sky. (The origin is bottom left here.)
context.drawLinearGradient(gradient([color(0x05060F), color(0x120E30), color(0x241852)], [0, 0.5, 1]),
                           start: .zero, end: CGPoint(x: 0, y: side), options: [])
// Kiln glow from below.
let floor = CGPoint(x: 512, y: -160)
context.drawRadialGradient(gradient([color(0xFF8A3D, 0.55), color(0xFF8A3D, 0)], [0, 1]), startCenter: floor,
                           startRadius: 0, endCenter: floor, endRadius: 820, options: [])

// Three rows of bricks.
let rows: [[UInt32]] = [[0xFF5D6C, 0xFF9F43, 0xFFD447, 0x62E08A], [0xFF9F43, 0xFFD447, 0x62E08A, 0x2FD3C0],
                        [0xFFD447, 0x62E08A, 0x2FD3C0, 0x4DA8FF]]
let (bw, bh, gap) = (CGFloat(186), CGFloat(92), CGFloat(20))
let left = (CGFloat(side) - 4 * bw - 3 * gap) / 2
for (r, row) in rows.enumerated() {
    for (c, hex) in row.enumerated() where !(r == 2 && c == 2) {
        let rect = CGRect(x: left + CGFloat(c) * (bw + gap), y: 800 - CGFloat(r) * (bh + gap), width: bw, height: bh)
        let path = CGPath(roundedRect: rect, cornerWidth: 22, cornerHeight: 22, transform: nil)
        context.saveGState()
        context.addPath(path)
        context.clip()
        context.drawLinearGradient(gradient([color(hex), color(hex)], [0, 1]), start: rect.origin,
                                   end: CGPoint(x: rect.minX, y: rect.maxY), options: [])
        context.setFillColor(color(0xFFFFFF, 0.28))
        context.fill(CGRect(x: rect.minX, y: rect.maxY - 26, width: rect.width, height: 26))
        context.setFillColor(color(0x000000, 0.14))
        context.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 20))
        context.restoreGState()
    }
}

// The ember: a trail, a halo, then the ball where the missing brick was heading.
let ball = CGPoint(x: 610, y: 470)
for step in 1...9 {
    let t = CGFloat(step) / 9
    let point = CGPoint(x: ball.x - 150 * t, y: ball.y - 190 * t)
    context.setFillColor(color(0xFF8A3D, 0.30 * (1 - t)))
    let r = 50 * (1 - t * 0.7)
    context.fillEllipse(in: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2))
}
context.drawRadialGradient(gradient([color(0xFF8A3D, 0.75), color(0xFF8A3D, 0)], [0, 1]), startCenter: ball,
                           startRadius: 30, endCenter: ball, endRadius: 190, options: [])
context.saveGState()
context.addEllipse(in: CGRect(x: ball.x - 62, y: ball.y - 62, width: 124, height: 124))
context.clip()
context.drawRadialGradient(gradient([color(0xFFFFFF), color(0xFFE3A6), color(0xFF8A3D)], [0, 0.5, 1]),
                           startCenter: CGPoint(x: ball.x - 18, y: ball.y + 18), startRadius: 0, endCenter: ball,
                           endRadius: 66, options: [.drawsAfterEndLocation])
context.restoreGState()

// The paddle.
let paddle = CGRect(x: 262, y: 150, width: 500, height: 84)
context.saveGState()
context.addPath(CGPath(roundedRect: paddle, cornerWidth: 42, cornerHeight: 42, transform: nil))
context.clip()
context.drawLinearGradient(gradient([color(0xAEB9E8), color(0xFFFFFF)], [0, 1]), start: paddle.origin,
                           end: CGPoint(x: paddle.minX, y: paddle.maxY), options: [])
context.setFillColor(color(0xFF8A3D))
context.fill(CGRect(x: paddle.minX, y: paddle.minY, width: 96, height: 84))
context.fill(CGRect(x: paddle.maxX - 96, y: paddle.minY, width: 96, height: 84))
context.restoreGState()

let image = context.makeImage()!
let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
