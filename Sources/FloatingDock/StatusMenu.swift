import AppKit
import DockCore
import ServiceManagement

final class StatusMenu: NSObject, NSMenuDelegate {
    private let model: AppModel
    private let openPopup: () -> Void
    private var statusItem: NSStatusItem?

    init(model: AppModel, openPopup: @escaping () -> Void) {
        self.model = model
        self.openPopup = openPopup
    }

    func install() {
        let item = NSStatusBar.system.statusItem(withLength: 18) // Slim, to fit beside the notch.
        item.button?.image = NSImage(systemSymbolName: "dock.rectangle", accessibilityDescription: "Floating Dock")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    /// Rebuilt on every opening, so it always matches the current state.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add(to: menu, model.config.barVisible ? "Turn Off Bar" : "Turn On Bar", #selector(toggleBar))
        if model.config.barVisible {
            add(to: menu, "Hide Bar Until Pointed At", #selector(toggleHiding)).state = model.config.hidesAtRest ? .on : .off
        }
        add(to: menu, "Search…  \(model.config.hotKey.display)", #selector(search))
        if let problem = model.hotKeyError { menu.addItem(withTitle: problem, action: nil, keyEquivalent: "") }
        menu.addItem(.separator())
        add(to: menu, SystemSwitch.dockHiding.title, #selector(toggleDock)).state = SystemSwitch.dockHides ? .on : .off
        menu.addItem(.separator())
        add(to: menu, "Settings…", #selector(settings))
        add(to: menu, "Start at Login", #selector(toggleLogin)).state = LoginItem.isOn ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Floating Dock", action: #selector(NSApplication.terminate), keyEquivalent: "")
    }

    @discardableResult
    private func add(to menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func toggleBar() { model.config.barVisible.toggle() }
    @objc private func toggleHiding() { model.config.hidesAtRest.toggle() }
    @objc private func search() { openPopup() }
    @objc private func settings() { model.openSettings() }
    @objc private func toggleDock() {
        let hides = SystemSwitch.dockHides
        Task {
            do {
                try await SystemSwitch.dockHiding.set(!hides)
            } catch {
                Launcher.showProblem("Couldn't change the Dock", error.localizedDescription,
                                     pane: (error as? SwitchProblem)?.pane)
            }
        }
    }

    @objc private func toggleLogin() { LoginItem.set(!LoginItem.isOn) }
}

enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            Launcher.showProblem("Couldn't change Start at Login", error.localizedDescription)
        }
        if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}
