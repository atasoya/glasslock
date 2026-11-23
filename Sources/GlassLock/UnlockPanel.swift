import AppKit
import LocalAuthentication

/// The frosted card on the glass: a password field plus one hint line. Touch ID is listened for continuously.
@MainActor
final class UnlockPanel: NSVisualEffectView, NSTextFieldDelegate {
    var onUnlock: () -> Void = {}
    private var touchIDContext: LAContext?
    private var listeningForTouchID = false

    private let field = NSSecureTextField()
    private let submit = NSButton()
    private let spinner = NSProgressIndicator()
    private let hintIcon = NSImageView()
    private let hint = NSTextField(labelWithString: "")
    private var failures = 0

    init() {
        super.init(frame: .zero)
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.masksToBounds = true
        // Same hairline as the glass frame, so the card holds its edge over dark content.
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.2).cgColor

        field.placeholderString = "Password"
        field.setAccessibilityLabel("Password")
        field.controlSize = .large
        field.font = .systemFont(ofSize: 14)
        field.bezelStyle = .roundedBezel
        field.delegate = self
        field.target = self
        field.action = #selector(submitPassword)
        field.widthAnchor.constraint(equalToConstant: 220).isActive = true

        submit.image = NSImage(systemSymbolName: "arrow.right.circle.fill", accessibilityDescription: "Unlock")
        submit.symbolConfiguration = .init(pointSize: 22, weight: .regular)
        submit.isBordered = false
        submit.contentTintColor = .labelColor
        submit.toolTip = "Unlock"
        submit.target = self
        submit.action = #selector(submitPassword)
        submit.isEnabled = false

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false

        let entry = NSStackView(views: [field, submit])
        entry.spacing = 8

        hintIcon.image = NSImage(systemSymbolName: "touchid", accessibilityDescription: nil)
        hintIcon.symbolConfiguration = .init(pointSize: 13, weight: .regular)
        hint.font = .systemFont(ofSize: 12)
        let hintRow = NSStackView(views: [hintIcon, hint])
        hintRow.spacing = 5

        let stack = NSStackView(views: [entry, hintRow])
        stack.orientation = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        // The spinner takes the submit button's place while checking.
        spinner.translatesAutoresizingMaskIntoConstraints = false
        addSubview(spinner)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),
            spinner.centerXAnchor.constraint(equalTo: submit.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: submit.centerYAnchor),
        ])
        showHint()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func focus() {
        window?.makeFirstResponder(field)
    }

    func controlTextDidChange(_ obj: Notification) {
        submit.isEnabled = !field.stringValue.isEmpty
        showHint() // Clear any error once the user starts retyping.
    }

    /// With no text, shows the resting hint for the current Touch ID state.
    private func showHint(_ text: String? = nil, isError: Bool = false) {
        hintIcon.isHidden = text != nil || !listeningForTouchID
        hint.stringValue = text ?? (listeningForTouchID ? "Touch ID or enter password" : "Enter your password")
        hint.textColor = isError ? .systemRed : .secondaryLabelColor
        hintIcon.contentTintColor = .secondaryLabelColor
    }

    // MARK: Password

    @objc private func submitPassword() {
        let password = field.stringValue
        guard !password.isEmpty, field.isEnabled else { return }
        setChecking(true)
        Task {
            let ok = await Task.detached { Authenticator.verifyPassword(password) }.value
            setChecking(false)
            ok ? onUnlock() : passwordFailed()
        }
    }

    private func setChecking(_ checking: Bool) {
        field.isEnabled = !checking
        submit.isHidden = checking
        if checking {
            spinner.startAnimation(nil)
            showHint("Checking…")
        } else {
            spinner.stopAnimation(nil)
        }
    }

    /// The first two mistakes are free (typos); after that, wait 2, 4, 8 … 30 s.
    private func passwordFailed() {
        failures += 1
        field.stringValue = ""
        submit.isEnabled = false
        shake()

        let delay = failures < 3 ? 0 : min(30, 1 << (failures - 2))
        guard delay > 0 else {
            showHint("Wrong password", isError: true)
            focus()
            return
        }
        field.isEnabled = false
        Task {
            for remaining in stride(from: delay, to: 0, by: -1) {
                showHint("Wrong password. Try again in \(remaining)s", isError: true)
                try? await Task.sleep(for: .seconds(1))
            }
            field.isEnabled = true
            showHint()
            focus()
        }
    }

    private func shake() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let animation = CAKeyframeAnimation(keyPath: "transform.translation.x")
        animation.values = [0, -12, 10, -7, 5, -2, 0]
        animation.duration = 0.4
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer?.add(animation, forKey: "shake")
    }

    // MARK: Touch ID

    /// Keeps a Touch ID scan pending until it succeeds, re-arming after a cancel or failed match.
    func startTouchID() {
        guard Authenticator.canUseTouchID else { return }
        listeningForTouchID = true
        showHint()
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
                    showHint("Touch ID unavailable. Enter your password.")
                    return
                case .authenticationFailed:
                    showHint("Fingerprint not recognized", isError: true)
                default:
                    break
                }
                try? await Task.sleep(for: .seconds(1))
                armTouchID()
            }
        }
    }
}
