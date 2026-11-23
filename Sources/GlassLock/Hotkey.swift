import AppKit
import Carbon.HIToolbox

/// A key + modifiers combination, persisted in UserDefaults.
struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: NSEvent.ModifierFlags.RawValue
    /// The key's character as typed when recorded, e.g. "L".
    var key: String

    static let `default` = Shortcut(keyCode: UInt32(kVK_ANSI_L), modifiers: NSEvent.ModifierFlags([.control, .option, .command]).rawValue, key: "L")

    private static let defaultsKey = "lockShortcut"

    static var saved: Shortcut {
        get {
            UserDefaults.standard.data(forKey: defaultsKey)
                .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .default
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: defaultsKey) }
    }

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    var displayString: String {
        var s = ""
        if flags.contains(.control) { s += "⌃" }
        if flags.contains(.option) { s += "⌥" }
        if flags.contains(.shift) { s += "⇧" }
        if flags.contains(.command) { s += "⌘" }
        return s + key
    }

    fileprivate var carbonModifiers: UInt32 {
        var m: UInt32 = 0
        if flags.contains(.command) { m |= UInt32(cmdKey) }
        if flags.contains(.option) { m |= UInt32(optionKey) }
        if flags.contains(.control) { m |= UInt32(controlKey) }
        if flags.contains(.shift) { m |= UInt32(shiftKey) }
        return m
    }
}

/// A system-wide hotkey via Carbon's RegisterEventHotKey (needs no permissions).
@MainActor
final class Hotkey {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return OSStatus(eventNotHandledErr) }
            let hotkey = Unmanaged<Hotkey>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated { hotkey.action() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handlerRef)
    }

    /// Replaces any previously registered shortcut. Returns false if another app already owns it.
    @discardableResult
    func register(_ shortcut: Shortcut) -> Bool {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        hotKeyRef = nil
        let id = EventHotKeyID(signature: OSType(0x474C_4B21), id: 1) // "GLK!"
        return RegisterEventHotKey(shortcut.keyCode, shortcut.carbonModifiers, id, GetApplicationEventTarget(), 0, &hotKeyRef) == noErr
    }
}

/// A button that records the next key combination pressed while it's active.
@MainActor
final class ShortcutRecorder: NSButton {
    /// Returns false to reject the new shortcut and keep the old one.
    var onChange: (Shortcut) -> Bool = { _ in true }
    private var shortcut: Shortcut
    private var monitor: Any?

    init(shortcut: Shortcut) {
        self.shortcut = shortcut
        super.init(frame: .zero)
        bezelStyle = .rounded
        target = self
        action = #selector(startRecording)
        widthAnchor.constraint(greaterThanOrEqualToConstant: 140).isActive = true
        title = shortcut.displayString
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    @objc private func startRecording() {
        guard monitor == nil else { return }
        title = "Press shortcut…"
        bezelColor = .controlAccentColor
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.record(event)
            return nil
        }
    }

    private func record(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.control, .option, .shift, .command])
        if event.keyCode == UInt16(kVK_Escape) && modifiers.isEmpty {
            stopRecording() // Cancel.
            return
        }
        // Require ⌃ or ⌘ so the shortcut can't collide with normal typing.
        guard modifiers.contains(.control) || modifiers.contains(.command),
              let key = event.charactersIgnoringModifiers?.uppercased(), !key.isEmpty
        else {
            NSSound.beep()
            return
        }
        let recorded = Shortcut(keyCode: UInt32(event.keyCode), modifiers: modifiers.rawValue, key: key)
        if onChange(recorded) { shortcut = recorded }
        stopRecording()
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        bezelColor = nil
        title = shortcut.displayString
    }
}
