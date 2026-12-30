import Foundation

/// A global key combination. `modifiers` uses Carbon's flag values.
public struct HotKey: Codable, Equatable, Sendable {
    public static let command: UInt32 = 1 << 8
    public static let shift: UInt32 = 1 << 9
    public static let option: UInt32 = 1 << 11
    public static let control: UInt32 = 1 << 12

    public var keyCode: UInt32
    public var modifiers: UInt32
    /// The key as printed on the user's keyboard.
    public var label: String

    public init(keyCode: UInt32, modifiers: UInt32, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }

    public var display: String {
        [(Self.control, "⌃"), (Self.option, "⌥"), (Self.shift, "⇧"), (Self.command, "⌘")]
            .filter { modifiers & $0.0 != 0 }.map(\.1).joined() + label.uppercased()
    }
}

public enum BarSize: String, Codable, CaseIterable, Sendable {
    case tiny, small, medium, large

    public var iconSize: Double {
        switch self {
        case .tiny: 24
        case .small: 34
        case .medium: 44
        case .large: 56
        }
    }
}

public struct DockConfig: Codable, Equatable, Sendable {
    public var items: [LaunchItem]
    public var placement: Placement
    /// UUID of the monitor the bar was last dropped on.
    public var displayID: String?
    public var barVisible: Bool
    /// Out of sight until the pointer reaches its edge.
    public var hidesAtRest: Bool
    /// How strong the icons are at rest, for a bar that stays in sight.
    public var restingOpacity: Double
    public var size: BarSize
    public var hotKey: HotKey
    /// Rows in the popup. Stops at 9 so that every row has a number key.
    public var popupLength: Int
    public static let popupLengths = 1...9

    public static let `default` = DockConfig(
        items: [
            LaunchItem(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, name: "Microsoft Teams",
                       target: .app(bundleID: "com.microsoft.teams2", path: nil)),
            LaunchItem(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, name: "Microsoft Outlook",
                       target: .app(bundleID: "com.microsoft.Outlook", path: nil)),
            LaunchItem(id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!, name: "Rex",
                       target: .app(bundleID: "com.superlogical.rex", path: nil)),
            LaunchItem(id: UUID(uuidString: "00000000-0000-0000-0000-000000000004")!, name: "Google Chrome",
                       target: .app(bundleID: "com.google.Chrome", path: nil)),
        ],
        placement: Placement(edge: .right, offset: 0.5),
        displayID: nil,
        barVisible: true,
        hidesAtRest: true,
        restingOpacity: 0.45,
        size: .small,
        hotKey: HotKey(keyCode: 42, modifiers: HotKey.command | HotKey.shift, label: "\\"),
        popupLength: 5
    )
}

extension DockConfig {
    /// The default setup limited to apps this Mac has, topped up to four with Apple's own.
    public static func starting(isInstalled: (_ bundleID: String) -> Bool) -> DockConfig {
        let apple = [("Safari", "com.apple.Safari"), ("Mail", "com.apple.mail"),
                     ("Calendar", "com.apple.iCal"), ("Notes", "com.apple.Notes")]
            .map { LaunchItem(name: $0.0, target: .app(bundleID: $0.1, path: nil)) }
        var config = DockConfig.default
        config.items = Array((config.items + apple).filter {
            if case .app(let bundleID, _) = $0.target { isInstalled(bundleID) } else { true }
        }.prefix(DockConfig.default.items.count))
        return config
    }

    /// Fields missing from an older file take their default values.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = DockConfig.default
        items = try values.decodeIfPresent([LaunchItem].self, forKey: .items) ?? fallback.items
        placement = try values.decodeIfPresent(Placement.self, forKey: .placement) ?? fallback.placement
        displayID = try values.decodeIfPresent(String.self, forKey: .displayID)
        barVisible = try values.decodeIfPresent(Bool.self, forKey: .barVisible) ?? fallback.barVisible
        hidesAtRest = try values.decodeIfPresent(Bool.self, forKey: .hidesAtRest) ?? fallback.hidesAtRest
        restingOpacity = try values.decodeIfPresent(Double.self, forKey: .restingOpacity) ?? fallback.restingOpacity
        size = try values.decodeIfPresent(BarSize.self, forKey: .size) ?? fallback.size
        let savedKey = try values.decodeIfPresent(HotKey.self, forKey: .hotKey) ?? fallback.hotKey
        // Without one of these, the key would stop working in every other app.
        let hasModifier = savedKey.modifiers & (HotKey.command | HotKey.option | HotKey.control) != 0
        hotKey = hasModifier ? savedKey : fallback.hotKey
        let length = try values.decodeIfPresent(Int.self, forKey: .popupLength) ?? fallback.popupLength
        popupLength = min(max(length, Self.popupLengths.lowerBound), Self.popupLengths.upperBound)
    }
}

public struct ConfigStore: Sendable {
    public let url: URL
    public init(url: URL) { self.url = url }

    public enum Problem: Equatable, Sendable {
        /// The file couldn't be used and was kept here.
        case movedAside(URL)
        /// The file couldn't be used or moved. Saving would destroy it.
        case couldNotPreserve
    }

    /// Never fails. A file that can't be used is moved aside, never overwritten.
    public func load() -> (config: DockConfig, problem: Problem?) {
        do {
            return (try JSONDecoder().decode(DockConfig.self, from: Data(contentsOf: url)), nil)
        } catch CocoaError.fileReadNoSuchFile {
            return (.default, nil)
        } catch {
            let backup = url.deletingLastPathComponent().appending(path: "config-backup-\(UUID().uuidString).json")
            do {
                // Moving works even when the file can't be opened.
                try FileManager.default.moveItem(at: url, to: backup)
                return (.default, .movedAside(backup))
            } catch {
                return (.default, .couldNotPreserve)
            }
        }
    }

    public func save(_ config: DockConfig) throws {
        try writeJSON(config, to: url)
    }
}

func writeJSON(_ value: some Encodable, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    try encoder.encode(value).write(to: url, options: .atomic)
}
