import AppKit
import QuartzCore

/// Flames licking up from the bottom edge of the glass, with a few embers drifting higher.
/// Core Animation renders the particles out of process, so this costs almost no CPU.
@MainActor
final class FlameView: NSView {
    private let glow = CAGradientLayer()
    private let emitter = CAEmitterLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        let root = CALayer()
        layer = root
        wantsLayer = true

        // A warm haze along the bottom edge that the flames rise out of.
        glow.colors = [NSColor(red: 1, green: 0.35, blue: 0.05, alpha: 0.45).cgColor, NSColor.clear.cgColor]
        glow.startPoint = CGPoint(x: 0.5, y: 0)
        glow.endPoint = CGPoint(x: 0.5, y: 1)
        root.addSublayer(glow)

        let puff = Self.puffImage()

        let flame = CAEmitterCell()
        flame.contents = puff
        flame.birthRate = 140
        flame.lifetime = 2.6
        flame.lifetimeRange = 0.8
        flame.velocity = 160
        flame.velocityRange = 60
        flame.yAcceleration = 60
        flame.emissionLongitude = .pi / 2
        flame.emissionRange = .pi / 10
        flame.scale = 1.5
        flame.scaleRange = 0.6
        flame.scaleSpeed = -0.5
        flame.spinRange = 1
        // Starts yellow-orange and burns down to red as it rises and fades.
        flame.color = CGColor(red: 1, green: 0.7, blue: 0.25, alpha: 0.35)
        flame.greenSpeed = -0.3
        flame.blueSpeed = -0.3
        flame.alphaSpeed = -0.13

        let ember = CAEmitterCell()
        ember.contents = puff
        ember.birthRate = 6
        ember.lifetime = 5
        ember.lifetimeRange = 2
        ember.velocity = 140
        ember.velocityRange = 60
        ember.emissionLongitude = .pi / 2
        ember.emissionRange = .pi / 5
        ember.scale = 0.12
        ember.scaleRange = 0.06
        ember.color = CGColor(red: 1, green: 0.8, blue: 0.45, alpha: 1)
        ember.alphaSpeed = -0.2

        emitter.emitterShape = .line
        emitter.renderMode = .additive
        emitter.emitterCells = [flame, ember]
        root.addSublayer(emitter)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 320)
        emitter.frame = bounds
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: -20) // Born just below the edge.
        emitter.emitterSize = CGSize(width: bounds.width, height: 1)
        emitter.birthRate = Float(bounds.width / 1000) // Same density on any display width.
        CATransaction.commit()
    }

    /// A soft white dot that fades to transparent; the emitter tints it.
    private static func puffImage() -> CGImage? {
        let size = 64
        guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: 0)] as CFArray,
                                        locations: [0, 1])
        else { return nil }
        let center = CGPoint(x: size / 2, y: size / 2)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                                   endRadius: CGFloat(size) / 2, options: [])
        return context.makeImage()
    }
}
