import AppKit
import DockCore

enum Launcher {
    static func open(_ item: LaunchItem, model: AppModel) {
        if case .website(let url) = item.target { return openURL(url) }
        guard let url = item.fileURL else { return offerToRemove(item, model: model) }
        if case .app = item.target { openApp(url) } else { openURL(url) }
    }

    /// Starts the app, or brings it forward if it is already running.
    static func openApp(_ url: URL) {
        NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, error in
            report(error)
        }
    }

    static func openURL(_ url: URL) {
        NSWorkspace.shared.open(url, configuration: .init()) { _, error in
            report(error)
        }
    }

    /// With `pane`, offers to open that page of System Settings.
    static func showProblem(_ title: String, _ detail: String, pane: String? = nil) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        let url = pane.flatMap { URL(string: "x-apple.systempreferences:" + $0) }
        if url != nil {
            alert.addButton(withTitle: "Open Settings")
            alert.addButton(withTitle: "Cancel")
        }
        NSApp.comeForward()
        if alert.runModal() == .alertFirstButtonReturn, let url { openURL(url) }
    }

    private nonisolated static func report(_ error: (any Error)?) {
        guard let message = error?.localizedDescription else { return }
        Task { @MainActor in showProblem("That didn't open", message) }
    }

    private static func offerToRemove(_ item: LaunchItem, model: AppModel) {
        let alert = NSAlert()
        alert.messageText = "“\(item.name)” can't be found"
        alert.informativeText = "It may have been moved or uninstalled. Do you want to take it off the bar?"
        alert.addButton(withTitle: "Remove from Bar")
        alert.addButton(withTitle: "Keep")
        NSApp.comeForward()
        if alert.runModal() == .alertFirstButtonReturn { model.remove(item) }
    }
}

extension NSApplication {
    /// Plain `activate()` is only a request, and macOS turns it down when the popup or bar asked,
    /// because those never make this app active.
    func comeForward() {
        activate(ignoringOtherApps: true)
    }
}
