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

        let lockItem = NSMenuItem(title: "Lock Now", action: #selector(lockNow), keyEquivalent: "")
        lockItem.target = self
        menu.addItem(lockItem)
        self.lockItem = lockItem

        menu.addItem(.separator())

        let shortcutItem = NSMenuItem(title: "Shortcut…", action: #selector(showSettings), keyEquivalent: "")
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
            let row = NSStackView(views: [NSTextField(labelWithString: "Lock shortcut:"), recorder])
            row.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)

            let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "GlassLock"
            window.contentView = row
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
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.item(withTag: MenuTag.launchAtLogin)?.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }
}
