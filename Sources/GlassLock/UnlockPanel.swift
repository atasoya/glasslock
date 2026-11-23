import AppKit
import LocalAuthentication

/// The blurred card on the glass with the password field; Touch ID is listened for continuously.
@MainActor
final class UnlockPanel: NSVisualEffectView {
    var onUnlock: () -> Void = {}
    private var touchIDContext: LAContext?
    private var listeningForTouchID = false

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

        let title = NSTextField(labelWithString: Authenticator.canUseTouchID ? "Touch ID or enter password" : "Enter password")
        title.font = .boldSystemFont(ofSize: 15)

        field.placeholderString = "Password"
        field.target = self
        field.action = #selector(submitPassword)
        field.widthAnchor.constraint(equalToConstant: 220).isActive = true

        status.font = .systemFont(ofSize: 11)
        status.textColor = .secondaryLabelColor

        let stack = NSStackView(views: [icon, title, field, status])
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

    /// Keeps a Touch ID scan pending until it succeeds, re-arming after a cancel or failed match.
    func startTouchID() {
        guard Authenticator.canUseTouchID else { return }
        listeningForTouchID = true
        armTouchID()
    }

    func stopTouchID() {
        listeningForTouchID = false
        touchIDContext?.invalidate()
        touchIDContext = nil
    }

    private func armTouchID() {
        guard listeningForTouchID, touchIDContext == nil else { return }
        let context = LAContext()
        touchIDContext = context
        Task {
            do {
                try await Authenticator.authenticateWithTouchID(context)
                stopTouchID()
                onUnlock()
            } catch {
                if touchIDContext === context { touchIDContext = nil }
                switch (error as? LAError)?.code {
                case .appCancel:
                    return // stopTouchID() was called.
                case .biometryLockout, .biometryNotAvailable, .biometryNotEnrolled:
                    listeningForTouchID = false
                    status.stringValue = "Touch ID unavailable. Use your password."
                default:
                    try? await Task.sleep(for: .seconds(1))
                    armTouchID()
                }
            }
        }
    }
}
