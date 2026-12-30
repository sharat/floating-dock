import AppKit
import CoreAudio
import CoreBluetooth
import CoreWLAN
import DockCore

nonisolated struct SwitchProblem: LocalizedError {
    let errorDescription: String?
    /// A settings page where the person can finish the job by hand.
    var pane: String?
    init(_ message: String, pane: String? = nil) {
        errorDescription = message
        self.pane = pane
    }
}

/// Settings that can be flipped without leaving the popup.
nonisolated enum SystemSwitch: String, CaseIterable {
    case wifi, bluetooth, darkMode, mute, dockHiding

    var title: String {
        switch self {
        case .wifi: "Wi-Fi"
        case .bluetooth: "Bluetooth"
        case .darkMode: "Dark Mode"
        case .mute: "Mute"
        case .dockHiding: "Automatically Hide and Show the Dock"
        }
    }

    var symbol: String {
        switch self {
        case .wifi: "wifi"
        case .bluetooth: "dot.radiowaves.left.and.right"
        case .darkMode: "circle.lefthalf.filled"
        case .mute: "speaker.slash"
        case .dockHiding: "dock.arrow.down.rectangle"
        }
    }

    var keywords: [String] {
        switch self {
        case .wifi: ["wireless", "internet", "network"]
        case .bluetooth: ["headphones", "airpods"]
        case .darkMode: ["light mode", "appearance", "theme"]
        case .mute: ["sound", "volume", "silence", "unmute"]
        case .dockHiding: ["dock", "hide dock", "show dock", "autohide"]
        }
    }

    /// nil when this Mac, or the current sound output, has no such switch.
    @concurrent
    func read() async -> Bool? {
        switch self {
        case .wifi: CWWiFiClient.shared().interface()?.powerOn()
        case .bluetooth: Bluetooth.isOn
        case .darkMode:
            await MainActor.run { NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
        case .mute: OutputMute.current?.isOn
        case .dockHiding: Self.dockHides
        }
    }

    enum Access { case allowed, notAsked, denied }

    /// Whether macOS lets the app use this. Looking never shows a prompt; reading Bluetooth can.
    var access: Access {
        guard self == .bluetooth else { return .allowed }
        return switch CBManager.authorization {
        case .notDetermined: .notAsked
        case .denied, .restricted: .denied
        default: .allowed
        }
    }

    /// Flips the switch, then waits for the system to report the new state.
    @concurrent
    func set(_ on: Bool) async throws {
        switch self {
        case .wifi:
            guard let wifi = CWWiFiClient.shared().interface() else { throw SwitchProblem("This Mac has no Wi-Fi.") }
            try wifi.setPower(on)
        case .bluetooth:
            guard Bluetooth.set(on) else {
                throw SwitchProblem("macOS no longer allows this.", pane: "com.apple.BluetoothSettings")
            }
        case .darkMode:
            try await Self.tellSystemEvents("tell appearance preferences to set dark mode to \(on)")
        case .dockHiding:
            try await Self.tellSystemEvents("tell dock preferences to set autohide to \(on)")
        case .mute:
            guard let output = OutputMute.current, output.set(on) else {
                throw SwitchProblem("The current sound output can't be muted.")
            }
        }
        for _ in 0..<30 {
            if await read() == on { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw SwitchProblem("\(title) didn't change.", pane: self == .bluetooth ? "com.apple.BluetoothSettings" : nil)
    }
}

extension SystemSwitch {
    /// The Dock's own saved setting. Quick to read, and needs no permission.
    nonisolated static var dockHides: Bool {
        let dock = "com.apple.dock" as CFString
        CFPreferencesAppSynchronize(dock)
        return CFPreferencesGetAppBooleanValue("autohide" as CFString, dock, nil)
    }

    private nonisolated static func tellSystemEvents(_ command: String) async throws {
        let result = try await runTool("/usr/bin/osascript", ["-e", "tell application \"System Events\" to \(command)"])
        guard !result.succeeded else { return }
        throw result.output.contains("-1743")
            ? SwitchProblem("Allow Floating Dock to control System Events under Automation.",
                            pane: "com.apple.settings.PrivacySecurity.extension?Privacy_Automation")
            : SwitchProblem(result.output.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// Apple has no public Bluetooth switch. These undocumented calls are looked up while running,
/// so if an update drops them the app still works and sends people to settings instead.
private nonisolated enum Bluetooth {
    private typealias Getter = @convention(c) () -> Int32
    private typealias Setter = @convention(c) (Int32) -> Void
    private nonisolated(unsafe) static let library = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_LAZY)

    static var isOn: Bool? {
        guard let library, let symbol = dlsym(library, "IOBluetoothPreferenceGetControllerPowerState") else { return nil }
        return unsafeBitCast(symbol, to: Getter.self)() == 1
    }

    static func set(_ on: Bool) -> Bool {
        guard let library, let symbol = dlsym(library, "IOBluetoothPreferenceSetControllerPowerState") else { return false }
        unsafeBitCast(symbol, to: Setter.self)(on ? 1 : 0)
        return true
    }
}

/// Mute on whichever device sound is playing through.
private nonisolated struct OutputMute {
    private let device: AudioObjectID
    private static var address: AudioObjectPropertyAddress {
        .init(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput,
              mElement: kAudioObjectPropertyElementMain)
    }

    static var current: OutputMute? {
        var defaultOutput = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &defaultOutput, 0, nil, &size, &device) == noErr else { return nil }
        var address = address
        var settable = DarwinBoolean(false)
        guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else { return nil }
        return OutputMute(device: device)
    }

    var isOn: Bool? {
        var address = Self.address
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value == 1 : nil
    }

    func set(_ on: Bool) -> Bool {
        var address = Self.address
        var value: UInt32 = on ? 1 : 0
        return AudioObjectSetPropertyData(
            device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
    }
}
