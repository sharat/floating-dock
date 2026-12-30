import AppKit
import DockCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private let hotKeys = HotKeyCenter()
    private let catalog = AppCatalog()
    private lazy var bar = BarController(model: model)
    private lazy var palette = PaletteController(model: model, catalog: catalog)
    private lazy var settings = SettingsWindowController(model: model)
    private lazy var statusMenu = StatusMenu(model: model) { [weak self] in self?.palette.toggle() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.makeMainMenu()
        model.openSettings = { [weak self] in self?.settings.show() }
        model.pauseHotKey = { [weak self] paused in paused ? self?.hotKeys.unregister() : self?.registerHotKey() }
        model.onChange = { [weak self] old in
            guard let self else { return }
            bar.update()
            bar.show(for: 1.5) // So that a change to its look can be seen.
            if old.hotKey != model.config.hotKey { registerHotKey() }
        }
        hotKeys.onPress = { [weak self] in self?.palette.toggle() }
        registerHotKey()
        statusMenu.install()
        bar.update()
        bar.show(for: 3) // Once, to show where it lives.
        Task { await catalog.refresh() }
        model.reportLoadProblem()
    }

    /// Opening the app again from Finder brings back a hidden bar.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        model.config.barVisible = true
        return false
    }

    private func registerHotKey() {
        let hotKey = model.config.hotKey
        model.hotKeyError = hotKeys.register(hotKey) ? nil
            : "\(hotKey.display) can't be used as a shortcut. Choose a different one."
    }

    /// Never visible, but text fields need it for ⌘V, ⌘A and friends.
    private static func makeMainMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        let main = NSMenu()
        for submenu in [NSMenu(title: "Floating Dock"), edit, window] {
            let item = NSMenuItem()
            item.submenu = submenu
            main.addItem(item)
        }
        return main
    }
}
