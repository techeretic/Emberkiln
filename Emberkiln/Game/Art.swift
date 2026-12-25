import SpriteKit
import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    func mixed(with other: UIColor, _ amount: CGFloat) -> UIColor {
        var (r1, g1, b1, a1) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        var (r2, g2, b2, a2) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount, blue: b1 + (b2 - b1) * amount,
                       alpha: a1 + (a2 - a1) * amount)
    }
}

/// The game's colours, in one place.
enum Palette {
    static let nightTop = UIColor(hex: 0x1B1340)
    static let nightBottom = UIColor(hex: 0x05060F)
    static let ember = UIColor(hex: 0xFF8A3D)
    static let emberHot = UIColor(hex: 0xFFE3A6)
    static let flame = UIColor(hex: 0xFF4D4D)
    static let steel = UIColor(hex: 0x8D97AD)
    static let ink = UIColor(hex: 0x0B0D1E)

    static let bricks: [UIColor] = [
        UIColor(hex: 0xFF5D6C), UIColor(hex: 0xFF9F43), UIColor(hex: 0xFFD447), UIColor(hex: 0x62E08A),
        UIColor(hex: 0x2FD3C0), UIColor(hex: 0x4DA8FF), UIColor(hex: 0x9B7BFF), UIColor(hex: 0xFF6BCB),
    ]

    static func power(_ kind: PowerKind) -> UIColor {
        switch kind {
        case .wide: bricks[5]
        case .multi: bricks[3]
        case .slow: bricks[6]
        case .fire: bricks[1]
        case .life: bricks[7]
        }
    }
}

extension Color {
    static let ember = Color(Palette.ember)
    static let emberHot = Color(Palette.emberHot)
    static let night = Color(Palette.nightBottom)
    static func power(_ kind: PowerKind) -> Color { Color(Palette.power(kind)) }
}

/// Draws every picture in the game. Nothing is loaded from a file.
enum Art {
    private static func image(_ size: CGSize, _ draw: (CGContext, CGRect) -> Void) -> SKTexture {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            draw(context.cgContext, CGRect(origin: .zero, size: size))
        }
        return SKTexture(image: image)
    }

    private static func fill(_ context: CGContext, _ path: UIBezierPath, top: UIColor, bottom: UIColor) {
        context.saveGState()
        path.addClip()
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [top.cgColor, bottom.cgColor] as CFArray, locations: [0, 1])!
        let box = path.bounds
        context.drawLinearGradient(gradient, start: CGPoint(x: box.midX, y: box.minY),
                                   end: CGPoint(x: box.midX, y: box.maxY), options: [])
        context.restoreGState()
    }

    static func brick(color: UIColor, hp: Int, size: CGSize) -> SKTexture {
        image(size) { context, rect in
            let radius = min(5, size.height * 0.28)
            let body = UIBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: radius)
            fill(context, body, top: color.mixed(with: .white, 0.22), bottom: color.mixed(with: .black, 0.16))
            // A soft shine along the top edge.
            UIColor.white.withAlphaComponent(0.38).setFill()
            UIBezierPath(roundedRect: CGRect(x: 3, y: 1.5, width: size.width - 6, height: 1.6), cornerRadius: 0.8).fill()
            if hp >= 2 {
                let inner = UIBezierPath(roundedRect: rect.insetBy(dx: 3.5, dy: 3.5), cornerRadius: max(radius - 2.5, 1))
                if hp >= 3 {
                    UIColor.white.withAlphaComponent(0.30).setFill()
                    inner.fill()
                }
                UIColor.white.withAlphaComponent(0.75).setStroke()
                inner.lineWidth = 1.3
                inner.stroke()
            }
        }
    }

    static func steel(size: CGSize) -> SKTexture {
        image(size) { context, rect in
            let body = UIBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 3)
            fill(context, body, top: UIColor(hex: 0xC3CBDC), bottom: UIColor(hex: 0x596177))
            UIColor.white.withAlphaComponent(0.5).setFill()
            UIBezierPath(rect: CGRect(x: 2, y: 1.5, width: size.width - 4, height: 1.2)).fill()
            UIColor(hex: 0x3A4055).setFill()
            for x in [5, size.width - 5] {
                UIBezierPath(ovalIn: CGRect(x: x - 1.6, y: size.height / 2 - 1.6, width: 3.2, height: 3.2)).fill()
            }
        }
    }

    static func bomb(size: CGSize) -> SKTexture {
        image(size) { context, rect in
            let body = UIBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: min(5, size.height * 0.28))
            fill(context, body, top: UIColor(hex: 0x3A2233), bottom: UIColor(hex: 0x1A0F1C))
            Palette.ember.setStroke()
            body.lineWidth = 1.4
            body.stroke()
            let core = min(size.height * 0.5, 11)
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [Palette.emberHot.cgColor, Palette.ember.cgColor,
                                           Palette.flame.withAlphaComponent(0).cgColor] as CFArray,
                                  locations: [0, 0.45, 1])!
            context.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: core,
                                       options: [])
        }
    }

    /// A glowing ball. The texture is three times the ball's size, to leave room for the glow.
    static func ball(radius: CGFloat, fire: Bool) -> SKTexture {
        let side = radius * 6
        return image(CGSize(width: side, height: side)) { context, rect in
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let outer = fire ? Palette.flame : Palette.ember
            let halo = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [outer.withAlphaComponent(0.55).cgColor, outer.withAlphaComponent(0).cgColor] as CFArray,
                                  locations: [0, 1])!
            context.drawRadialGradient(halo, startCenter: center, startRadius: radius * 0.6, endCenter: center,
                                       endRadius: radius * 3, options: [])
            let core = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [UIColor.white.cgColor, Palette.emberHot.cgColor, outer.cgColor] as CFArray,
                                  locations: [0, 0.55, 1])!
            context.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            context.clip()
            let light = CGPoint(x: center.x - radius * 0.3, y: center.y - radius * 0.3)
            context.drawRadialGradient(core, startCenter: light, startRadius: 0, endCenter: center, endRadius: radius,
                                       options: [.drawsAfterEndLocation])
        }
    }

    static func paddle(size: CGSize) -> SKTexture {
        image(size) { context, rect in
            let body = UIBezierPath(roundedRect: rect, cornerRadius: size.height / 2)
            fill(context, body, top: UIColor(hex: 0xFFFFFF), bottom: UIColor(hex: 0xAEB9E8))
            // Ember caps at both ends.
            context.saveGState()
            body.addClip()
            let cap = size.height * 1.1
            Palette.ember.setFill()
            UIBezierPath(rect: CGRect(x: 0, y: 0, width: cap, height: size.height)).fill()
            UIBezierPath(rect: CGRect(x: size.width - cap, y: 0, width: cap, height: size.height)).fill()
            UIColor.white.withAlphaComponent(0.55).setFill()
            UIBezierPath(rect: CGRect(x: 0, y: 1.5, width: size.width, height: 1.5)).fill()
            context.restoreGState()
        }
    }

    static func capsule(_ kind: PowerKind, size: CGSize) -> SKTexture {
        image(size) { context, rect in
            let color = Palette.power(kind)
            let body = UIBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerRadius: size.height / 2)
            fill(context, body, top: color.mixed(with: .white, 0.25), bottom: color.mixed(with: .black, 0.2))
            UIColor.white.withAlphaComponent(0.85).setStroke()
            body.lineWidth = 1.5
            body.stroke()
            let config = UIImage.SymbolConfiguration(pointSize: size.height * 0.5, weight: .bold)
            if let symbol = UIImage(systemName: kind.symbol, withConfiguration: config)?
                .withTintColor(Palette.ink, renderingMode: .alwaysOriginal) {
                symbol.draw(at: CGPoint(x: rect.midX - symbol.size.width / 2, y: rect.midY - symbol.size.height / 2))
            }
        }
    }

    static func background(size: CGSize) -> SKTexture {
        image(size) { context, rect in
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: [Palette.nightTop.cgColor, UIColor(hex: 0x0D0B24).cgColor,
                                               Palette.nightBottom.cgColor] as CFArray, locations: [0, 0.55, 1])!
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: rect.maxY), options: [])
            // A warm glow from below, like a kiln door.
            let warm = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [Palette.ember.withAlphaComponent(0.20).cgColor,
                                           Palette.ember.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
            let floor = CGPoint(x: rect.midX, y: rect.maxY + rect.width * 0.25)
            context.drawRadialGradient(warm, startCenter: floor, startRadius: 0, endCenter: floor,
                                       endRadius: rect.width * 0.95, options: [])
            // Faint sparks. The seed keeps them still between redraws.
            var rng = SplitMix64(state: 7)
            for _ in 0..<70 {
                let x = CGFloat.random(in: 0...rect.maxX, using: &rng)
                let y = CGFloat.random(in: 0...rect.maxY, using: &rng)
                let r = CGFloat.random(in: 0.4...1.3, using: &rng)
                UIColor.white.withAlphaComponent(CGFloat.random(in: 0.06...0.3, using: &rng)).setFill()
                UIBezierPath(ovalIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)).fill()
            }
        }
    }
}
