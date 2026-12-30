import Carbon
import DockCore

/// One system-wide key combination. Carbon is still the only way that needs no permission.
final class HotKeyCenter {
    var onPress: () -> Void = {}
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?

    func register(_ hotKey: HotKey) -> Bool {
        unregister()
        installHandler()
        let id = EventHotKeyID(signature: 0x464C_4454, id: 1) // "FLDT"
        return RegisterEventHotKey(
            hotKey.keyCode, hotKey.modifiers, id, GetApplicationEventTarget(), 0, &reference) == noErr
    }

    func unregister() {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
    }

    private func installHandler() {
        guard handler == nil else { return }
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            // Carbon delivers application events on the main thread.
            let center = Unmanaged<HotKeyCenter>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { center.onPress() }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
}
