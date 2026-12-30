import Foundation

/// A page of System Settings.
public struct SettingsPane: Sendable, Identifiable {
    public let title: String
    public let extensionID: String
    public let symbol: String
    public let keywords: [String]
    public let anchor: String?

    init(_ title: String, _ extensionID: String, _ symbol: String, _ keywords: [String] = [], anchor: String? = nil) {
        self.title = title
        self.extensionID = extensionID
        self.symbol = symbol
        self.keywords = keywords
        self.anchor = anchor
    }

    public var id: String { extensionID + (anchor.map { "?" + $0 } ?? "") }
    public var url: URL { URL(string: "x-apple.systempreferences:" + id)! }
}

public enum SettingsCatalog {
    private static let privacy = "com.apple.settings.PrivacySecurity.extension"

    public static let panes: [SettingsPane] = [
        .init("Wi-Fi Settings", "com.apple.wifi-settings-extension", "wifi", ["wireless", "internet"]),
        .init("Bluetooth Settings", "com.apple.BluetoothSettings", "dot.radiowaves.left.and.right", ["headphones", "airpods"]),
        .init("Network Settings", "com.apple.Network-Settings.extension", "network", ["ethernet", "dns", "proxy", "ip"]),
        .init("VPN Settings", "com.apple.NetworkExtensionSettingsUI.NESettingsUIExtension", "lock.shield"),
        .init("Battery Settings", "com.apple.Battery-Settings.extension", "battery.100percent", ["power", "energy", "charging"]),
        .init("General Settings", "com.apple.systempreferences.GeneralSettings", "gear", ["system"]),
        .init("About This Mac", "com.apple.SystemProfiler.AboutExtension", "info.circle", ["version", "serial number", "memory"]),
        .init("Software Update", "com.apple.Software-Update-Settings.extension", "arrow.down.circle", ["upgrade", "macos"]),
        .init("Storage Settings", "com.apple.settings.Storage", "internaldrive", ["disk", "space"]),
        .init("Login Items", "com.apple.LoginItems-Settings.extension", "list.bullet.rectangle", ["startup", "background"]),
        .init("Sharing Settings", "com.apple.Sharing-Settings.extension", "square.and.arrow.up", ["screen sharing", "ssh", "remote login"]),
        .init("Date & Time", "com.apple.Date-Time-Settings.extension", "clock", ["timezone", "time zone"]),
        .init("Language & Region", "com.apple.Localization-Settings.extension", "globe", ["locale"]),
        .init("Accessibility Settings", "com.apple.Accessibility-Settings.extension", "accessibility", ["zoom", "voiceover", "reduce motion"]),
        .init("Appearance Settings", "com.apple.Appearance-Settings.extension", "paintbrush", ["dark mode", "light mode", "accent", "theme"]),
        .init("Control Centre Settings", "com.apple.ControlCenter-Settings.extension", "switch.2", ["control center", "menu bar"]),
        .init("Desktop & Dock", "com.apple.Desktop-Settings.extension", "dock.rectangle", ["stage manager", "mission control", "hot corners", "default browser"]),
        .init("Display Settings", "com.apple.Displays-Settings.extension", "display", ["monitor", "resolution", "brightness", "night shift", "screen"]),
        .init("Wallpaper", "com.apple.Wallpaper-Settings.extension", "photo", ["background", "screen saver"]),
        .init("Notification Settings", "com.apple.Notifications-Settings.extension", "bell.badge", ["alerts", "banners"]),
        .init("Sound Settings", "com.apple.Sound-Settings.extension", "speaker.wave.2", ["volume", "audio", "microphone", "speakers", "output", "input"]),
        .init("Focus Settings", "com.apple.Focus-Settings.extension", "moon", ["do not disturb", "dnd"]),
        .init("Screen Time", "com.apple.Screen-Time-Settings.extension", "hourglass"),
        .init("Lock Screen Settings", "com.apple.Lock-Screen-Settings.extension", "lock.display", ["sleep", "password"]),
        .init("Touch ID & Password", "com.apple.Touch-ID-Settings.extension", "touchid", ["fingerprint", "login"]),
        .init("Users & Groups", "com.apple.Users-Groups-Settings.extension", "person.2", ["accounts"]),
        .init("Internet Accounts", "com.apple.Internet-Accounts-Settings.extension", "at", ["mail", "exchange", "calendar"]),
        .init("Keyboard Settings", "com.apple.Keyboard-Settings.extension", "keyboard", ["shortcuts", "input source", "dictation"]),
        .init("Mouse Settings", "com.apple.Mouse-Settings.extension", "computermouse", ["scroll", "pointer"]),
        .init("Trackpad Settings", "com.apple.Trackpad-Settings.extension", "rectangle.and.hand.point.up.left", ["gestures", "scroll"]),
        .init("Printers & Scanners", "com.apple.Print-Scan-Settings.extension", "printer"),
        .init("Spotlight Settings", "com.apple.Spotlight-Settings.extension", "magnifyingglass", ["search"]),
        .init("Siri Settings", "com.apple.Siri-Settings.extension", "waveform", ["apple intelligence"]),
        .init("Time Machine", "com.apple.Time-Machine-Settings.extension", "clock.arrow.circlepath", ["backup"]),
        .init("AirDrop & Handoff", "com.apple.AirDrop-Handoff-Settings.extension", "airplay.audio", ["continuity", "airplay"]),
        .init("Privacy & Security", privacy, "hand.raised", ["filevault", "firewall", "permissions"]),
        .init("Screen Recording Permission", privacy, "record.circle", ["screen sharing", "privacy"], anchor: "Privacy_ScreenCapture"),
        .init("Accessibility Permission", privacy, "hand.point.up.left", ["privacy"], anchor: "Privacy_Accessibility"),
        .init("Microphone Permission", privacy, "mic", ["privacy"], anchor: "Privacy_Microphone"),
        .init("Camera Permission", privacy, "camera", ["privacy", "webcam"], anchor: "Privacy_Camera"),
        .init("Full Disk Access", privacy, "externaldrive.badge.checkmark", ["privacy"], anchor: "Privacy_AllFiles"),
    ]
}
