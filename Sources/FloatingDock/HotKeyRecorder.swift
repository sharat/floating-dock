import AppKit
import DockCore
import SwiftUI

/// Click, then press the new combination. Esc cancels.
struct HotKeyRecorder: View {
    let model: AppModel
    @State private var monitor: Any?

    var body: some View {
        Button(monitor == nil ? model.config.hotKey.display : "Press new shortcut…") {
            monitor == nil ? start() : stop()
        }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func start() {
        model.pauseHotKey(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                stop()
            } else if let hotKey = HotKey(event) {
                stop()
                model.config.hotKey = hotKey
            } else {
                NSSound.beep()
            }
            return nil
        }
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        model.pauseHotKey(false)
    }
}

extension HotKey {
    /// nil unless ⌘, ⌥ or ⌃ is held, so ordinary typing can't be taken over.
    init?(_ event: NSEvent) {
        let flags = event.modifierFlags
        guard !flags.isDisjoint(with: [.command, .option, .control]) else { return nil }
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= Self.command }
        if flags.contains(.shift) { modifiers |= Self.shift }
        if flags.contains(.option) { modifiers |= Self.option }
        if flags.contains(.control) { modifiers |= Self.control }
        let names: [UInt16: String] = [
            49: "Space", 36: "↩", 48: "⇥", 51: "⌫", 123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
            98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        ]
        let label = names[event.keyCode] ?? event.characters(byApplyingModifiers: []) ?? "?"
        self.init(keyCode: UInt32(event.keyCode), modifiers: modifiers, label: label)
    }
}
