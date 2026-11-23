import AppKit

/// A frosted-glass window covering one display. Borderless windows can't become key by default;
/// the primary shield must, to receive typing.
final class ShieldWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        appearance = NSAppearance(named: .darkAqua)
        isOpaque = false
        // Darkens the frost so the screen behind reads as shapes, not content.
        backgroundColor = NSColor.black.withAlphaComponent(0.3)
        ignoresMouseEvents = false
        isReleasedWhenClosed = false
        setFrame(screen.frame, display: false)
        contentView = GlassView(screen: screen)
    }
}

/// Full-screen frosted glass with a menu-bar-height strip along the top showing the lock state and the time.
@MainActor
private final class GlassView: NSView {
    private let clock = NSTextField(labelWithString: "")
    private let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return f
    }()
    private let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        return f
    }()

    init(screen: NSScreen) {
        super.init(frame: NSRect(origin: .zero, size: screen.frame.size))
        let top = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)

        let frost = NSVisualEffectView(frame: bounds)
        frost.autoresizingMask = [.width, .height]
        frost.material = .hudWindow
        frost.blendingMode = .behindWindow
        frost.state = .active
        addSubview(frost)

        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let flames = FlameView(frame: bounds)
            flames.autoresizingMask = [.width, .height]
            addSubview(flames)
        }

        let lockIcon = NSImageView(image: NSImage(systemSymbolName: "lock.fill", accessibilityDescription: nil)!)
        lockIcon.symbolConfiguration = .init(pointSize: 12, weight: .semibold)
        lockIcon.contentTintColor = .labelColor
        let lockLabel = NSTextField(labelWithString: "Locked")
        lockLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        let state = NSStackView(views: [lockIcon, lockLabel])
        state.spacing = 6

        clock.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)

        for view in [state, clock] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.centerYAnchor.constraint(equalTo: topAnchor, constant: top / 2).isActive = true
        }
        state.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16).isActive = true
        // Extra room on the right for the system's camera/microphone privacy dot.
        clock.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -32).isActive = true

        tick()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            MainActor.assumeIsolated { self.tick() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func tick() {
        let now = Date()
        clock.stringValue = "\(dateFormatter.string(from: now))  \(timeFormatter.string(from: now))"
    }
}
