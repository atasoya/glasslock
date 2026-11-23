import AppKit

/// The blurred card on the glass with the password field and Touch ID button.
@MainActor
final class UnlockPanel: NSVisualEffectView {
    var onUnlock: () -> Void = {}
    /// True while the system Touch ID sheet is up, so the lock doesn't steal focus back from it.
    private(set) var isAuthenticating = false

    private let field = NSSecureTextField()
    private let status = NSTextField(labelWithString: "")
    private var failures = 0

    init() {
        super.init(frame: .zero)
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 16
        layer?.masksToBounds = true

        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: "Locked")
        icon.symbolConfiguration = .init(pointSize: 28, weight: .regular)

        let title = NSTextField(labelWithString: "Locked")
        title.font = .boldSystemFont(ofSize: 15)

        field.placeholderString = "Password"
        field.target = self
        field.action = #selector(submitPassword)
        field.widthAnchor.constraint(equalToConstant: 220).isActive = true

        status.font = .systemFont(ofSize: 11)
        status.textColor = .secondaryLabelColor

        var views: [NSView] = [icon, title, field]
        if Authenticator.canUseTouchID {
            let touchID = NSButton(title: "Use Touch ID", target: self, action: #selector(useTouchID))
            touchID.image = NSImage(systemSymbolName: "touchid", accessibilityDescription: nil)
            touchID.imagePosition = .imageLeading
            views.append(touchID)
        }
        views.append(status)

        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 16, right: 24)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func focus() {
        window?.makeFirstResponder(field)
    }

    @objc private func submitPassword() {
        let password = field.stringValue
        guard !password.isEmpty, field.isEnabled else { return }
        field.isEnabled = false
        status.stringValue = "Checking…"
        Task {
            let ok = await Task.detached { Authenticator.verifyPassword(password) }.value
            ok ? onUnlock() : passwordFailed()
        }
    }

    /// Backs off 1, 2, 4 … 30 s after each wrong password.
    private func passwordFailed() {
        failures += 1
        let delay = min(30, 1 << min(failures - 1, 5))
        field.stringValue = ""
        status.stringValue = "Wrong password. Try again in \(delay)s."
        Task {
            try? await Task.sleep(for: .seconds(delay))
            field.isEnabled = true
            status.stringValue = ""
            focus()
        }
    }

    @objc private func useTouchID() {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        status.stringValue = ""
        Task {
            defer { isAuthenticating = false }
            do {
                try await Authenticator.authenticateWithTouchID()
                onUnlock()
            } catch {
                status.stringValue = error.localizedDescription
                NSApp.activate(ignoringOtherApps: true)
                window?.makeKeyAndOrderFront(nil)
                focus()
            }
        }
    }
}
