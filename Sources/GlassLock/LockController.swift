import AppKit
import ApplicationServices

/// Covers every display with a see-through shield that swallows input until the user authenticates.
/// Apps underneath keep running and the display stays awake.
@MainActor
final class LockController {
    private(set) var isLocked = false

    private var windows: [ShieldWindow] = []
    private var panel: UnlockPanel?
    private var tapSource: CFRunLoopSource?
    private var activity: NSObjectProtocol?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    private static let kioskOptions: NSApplication.PresentationOptions = [
        .hideDock, .hideMenuBar, .disableAppleMenu, .disableProcessSwitching,
        .disableForceQuit, .disableSessionTermination, .disableHideApplication,
    ]

    static func requestAccessibilityIfNeeded() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func lock() {
        guard !isLocked else { return }
        // Without the event tap, system shortcuts would get through, so refuse to lock at all.
        guard startEventTap() else {
            showAccessibilityAlert()
            return
        }
        isLocked = true

        NSApp.setActivationPolicy(.regular) // Kiosk options only apply to a regular, active app.
        NSApp.activate(ignoringOtherApps: true)
        NSApp.presentationOptions = Self.kioskOptions
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.idleDisplaySleepDisabled, .userInitiated], reason: "GlassLock is active")

        let panel = UnlockPanel()
        panel.onUnlock = { [weak self] in self?.unlock() }
        self.panel = panel
        buildWindows()
        panel.startTouchID()

        observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) { [weak self] _ in
            self?.buildWindows()
        }
        // If a regular app gets activated, take focus straight back. Background agents are left alone,
        // since the system Touch ID sheet is one of them.
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didActivateApplicationNotification) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let self, self.isLocked, app?.activationPolicy == .regular,
                  app?.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
            NSApp.activate(ignoringOtherApps: true)
            self.windows.first?.makeKeyAndOrderFront(nil)
            self.panel?.focus()
        }
    }

    private func unlock() {
        guard isLocked else { return }
        isLocked = false

        panel?.stopTouchID()
        stopEventTap()
        for (center, token) in observers { center.removeObserver(token) }
        observers = []
        windows.forEach { $0.orderOut(nil) }
        windows = []
        panel = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        NSApp.presentationOptions = []
        NSApp.setActivationPolicy(.accessory)
    }

    /// One shield per screen; the unlock panel sits on the menu-bar screen. Rebuilt when displays change.
    private func buildWindows() {
        windows.forEach { $0.orderOut(nil) }
        windows = NSScreen.screens.map(ShieldWindow.init)

        guard let primary = windows.first, let panel, let content = primary.contentView else { return }
        panel.removeFromSuperview()
        panel.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            panel.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -120),
        ])

        windows.forEach { $0.orderFrontRegardless() }
        primary.makeKeyAndOrderFront(nil)
        panel.focus()
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ handler: @escaping @MainActor (Notification) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { note in
            MainActor.assumeIsolated { handler(note) }
        }
        observers.append((center, token))
    }

    // MARK: Event tap

    private func startEventTap() -> Bool {
        let types: [UInt32] = [
            CGEventType.keyDown.rawValue, CGEventType.keyUp.rawValue,
            14, // NX_SYSDEFINED: media, brightness, Mission Control keys
            29, 30, 31, // trackpad gestures, incl. Mission Control / Space swipes
        ]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1) }
        // Fails (returns nil) when the app lacks Accessibility permission.
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: shieldTapCallback, userInfo: nil
        ) else { return false }

        shieldTap = tap
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        tapSource = source
        return true
    }

    private func stopEventTap() {
        if let shieldTap {
            CGEvent.tapEnable(tap: shieldTap, enable: false)
            CFMachPortInvalidate(shieldTap)
        }
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        shieldTap = nil
        tapSource = nil
    }

    private func showAccessibilityAlert() {
        Self.requestAccessibilityIfNeeded()
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "GlassLock needs Accessibility access"
        alert.informativeText = "Enable GlassLock in System Settings → Privacy & Security → Accessibility, then try again. It's needed to block system shortcuts while locked."
        alert.runModal()
    }
}

/// Borderless windows can't become key by default; the primary shield must, to receive typing.
private final class ShieldWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        // Fully clear pixels let clicks through, so keep a faint tint.
        backgroundColor = NSColor.black.withAlphaComponent(0.12)
        ignoresMouseEvents = false
        isReleasedWhenClosed = false
        setFrame(screen.frame, display: false)
    }
}

// MARK: Tap callback (C function, runs on the main run loop)

nonisolated(unsafe) private var shieldTap: CFMachPort?

/// F1–F20 plus the dedicated Mission Control / Launchpad keys.
private let systemKeyCodes: Set<Int64> = [
    122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90, 160, 131,
]

private func shieldTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        if let shieldTap { CGEvent.tapEnable(tap: shieldTap, enable: true) }
        return Unmanaged.passUnretained(event)
    case .keyDown, .keyUp:
        // Plain typing (incl. Shift/Option) reaches the password field; shortcuts don't.
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        if event.flags.contains(.maskCommand) || event.flags.contains(.maskControl) || systemKeyCodes.contains(keyCode) {
            return nil
        }
        return Unmanaged.passUnretained(event)
    default:
        return nil
    }
}
