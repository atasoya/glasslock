import AppKit
import ServiceManagement

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let shared = AppDelegate()

    private let lockController = LockController()
    private var statusItem: NSStatusItem?
    private var lockItem: NSMenuItem?
    private var hotkey: Hotkey?
    private var settingsWindow: NSWindow?

    static func main() {
        let app = NSApplication.shared
        app.delegate = shared
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setUpStatusItem()
        hotkey = Hotkey { [weak self] in self?.lockController.lock() }
        apply(Shortcut.saved)
        // Ask for Accessibility up front so the first lock doesn't fail.
        LockController.requestAccessibilityIfNeeded()
    }

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let image = NSImage(systemSymbolName: "lock.display", accessibilityDescription: "GlassLock") {
            item.button?.image = image
        } else {
            item.button?.title = "GL"
        }

        let menu = NSMenu()
        menu.delegate = self

        let accessItem = NSMenuItem(title: "Allow Accessibility Access…", action: #selector(openAccessibilitySettings), keyEquivalent: "")
        accessItem.target = self
        accessItem.tag = MenuTag.accessibility
        accessItem.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)
        menu.addItem(accessItem)

        let lockItem = NSMenuItem(title: "Lock Now", action: #selector(lockNow), keyEquivalent: "")
        lockItem.target = self
        menu.addItem(lockItem)
        self.lockItem = lockItem

        menu.addItem(.separator())

        let shortcutItem = NSMenuItem(title: "Lock Shortcut…", action: #selector(showSettings), keyEquivalent: "")
        shortcutItem.target = self
        menu.addItem(shortcutItem)

        let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.tag = MenuTag.launchAtLogin
        menu.addItem(loginItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit GlassLock", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        item.menu = menu
        statusItem = item
    }

    @objc private func lockNow() {
        lockController.lock()
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let recorder = ShortcutRecorder(shortcut: Shortcut.saved)
            recorder.onChange = { [weak self] in self?.apply($0) ?? false }
            let note = NSTextField(wrappingLabelWithString: "Click, then press the new keys. Include ⌃ or ⌘. Esc cancels.")
            note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            note.textColor = .secondaryLabelColor
            note.preferredMaxLayoutWidth = 200

            let grid = NSGridView(views: [
                [NSTextField(labelWithString: "Lock shortcut:"), recorder],
                [NSGridCell.emptyContentView, note],
            ])
            grid.column(at: 0).xPlacement = .trailing
            grid.rowAlignment = .firstBaseline
            grid.columnSpacing = 8
            grid.rowSpacing = 6

            let content = NSView()
            grid.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(grid)
            NSLayoutConstraint.activate([
                grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
                grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
                grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
                grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
            ])

            let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "GlassLock"
            window.contentView = content
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// Registers the shortcut globally and shows it in the menu; falls back to the old one if taken.
    @discardableResult
    private func apply(_ shortcut: Shortcut) -> Bool {
        guard hotkey?.register(shortcut) == true else {
            let alert = NSAlert()
            alert.messageText = "\(shortcut.displayString) is already used by another app"
            alert.runModal()
            if shortcut != Shortcut.saved { apply(Shortcut.saved) }
            return false
        }
        Shortcut.saved = shortcut
        lockItem?.keyEquivalent = shortcut.key.lowercased()
        lockItem?.keyEquivalentModifierMask = shortcut.flags
        return true
    }

    @objc private func openAccessibilitySettings() {
        LockController.requestAccessibilityIfNeeded()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Couldn't change Launch at Login"
            alert.runModal()
        }
    }
}

private enum MenuTag {
    static let launchAtLogin = 1
    static let accessibility = 2
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        // Locking refuses to start without Accessibility, so surface the fix right in the menu.
        menu.item(withTag: MenuTag.accessibility)?.isHidden = AXIsProcessTrusted()
        menu.item(withTag: MenuTag.launchAtLogin)?.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }
}
