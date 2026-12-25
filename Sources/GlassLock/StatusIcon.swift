import AppKit

/// The menu bar icon: a padlock with a flame cut out of its body. A template image, so macOS
/// tints it for light/dark menu bars and the highlighted state.
enum StatusIcon {
    static func make() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()

            let shackle = NSBezierPath()
            shackle.move(to: NSPoint(x: 5.6, y: 9.6))
            shackle.line(to: NSPoint(x: 5.6, y: 12))
            shackle.appendArc(withCenter: NSPoint(x: 9, y: 12), radius: 3.4, startAngle: 180, endAngle: 0, clockwise: true)
            shackle.line(to: NSPoint(x: 12.4, y: 9.6))
            shackle.lineWidth = 1.7
            shackle.stroke()

            let body = NSBezierPath(roundedRect: NSRect(x: 3, y: 1.2, width: 12, height: 9), xRadius: 2.2, yRadius: 2.2)
            // A leaning main tongue with a smaller lick on the left, so it reads as fire, not a drop.
            let flame = NSBezierPath()
            flame.move(to: NSPoint(x: 9.9, y: 9.1))
            flame.curve(to: NSPoint(x: 11.7, y: 4.7), controlPoint1: NSPoint(x: 10.5, y: 7.6), controlPoint2: NSPoint(x: 11.7, y: 6.6))
            flame.curve(to: NSPoint(x: 9, y: 2.4), controlPoint1: NSPoint(x: 11.7, y: 3.3), controlPoint2: NSPoint(x: 10.5, y: 2.4))
            flame.curve(to: NSPoint(x: 6.3, y: 4.8), controlPoint1: NSPoint(x: 7.5, y: 2.4), controlPoint2: NSPoint(x: 6.3, y: 3.4))
            flame.curve(to: NSPoint(x: 7.0, y: 7.3), controlPoint1: NSPoint(x: 6.3, y: 5.9), controlPoint2: NSPoint(x: 6.6, y: 6.8))
            flame.curve(to: NSPoint(x: 8.4, y: 5.9), controlPoint1: NSPoint(x: 7.4, y: 6.6), controlPoint2: NSPoint(x: 7.9, y: 6.0))
            flame.curve(to: NSPoint(x: 9.9, y: 9.1), controlPoint1: NSPoint(x: 8.8, y: 7.0), controlPoint2: NSPoint(x: 9.2, y: 8.2))
            flame.close()
            body.append(flame)
            body.windingRule = .evenOdd
            body.fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "GlassLock"
        return image
    }
}
