import Foundation

/// One thing on the bar.
public struct LaunchItem: Codable, Equatable, Identifiable, Sendable {
    public enum Target: Codable, Equatable, Sendable {
        /// `path` is only a fallback for apps that have no bundle ID registered.
        case app(bundleID: String, path: String?)
        case website(URL)
        case file(path: String)

        /// Whether both open the same thing. An app is the same app wherever it is installed.
        public func isSame(as other: Target) -> Bool {
            if case .app(let mine, _) = self, case .app(let theirs, _) = other { return mine == theirs }
            return self == other
        }
    }

    public var id: UUID
    public var name: String
    public var target: Target

    public init(id: UUID = UUID(), name: String, target: Target) {
        self.id = id
        self.name = name
        self.target = target
    }

    /// Whether it is an app that is running, given the bundle IDs of everything that is.
    public func isOpen(among runningBundleIDs: Set<String>) -> Bool {
        guard case .app(let bundleID, _) = target else { return false }
        return runningBundleIDs.contains(bundleID)
    }

    /// Turns what someone types ("example.com") into a website, or nil if it can't be one.
    public static func website(from text: String) -> LaunchItem? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
        let typedHost = trimmed.prefix { $0 != ":" && $0 != "/" }
        let isLocal = typedHost == "localhost" || typedHost == "127.0.0.1"
        let full = trimmed.contains("://") ? trimmed : (isLocal ? "http://" : "https://") + trimmed
        guard let url = URL(string: full), url.isWebLink, let host = url.host(), !host.isEmpty else { return nil }
        return LaunchItem(name: host.hasPrefix("www.") ? String(host.dropFirst(4)) : host, target: .website(url))
    }
}

extension URL {
    /// Other schemes can start apps, mount servers or run Shortcuts, so they never go on the bar.
    public var isWebLink: Bool { ["http", "https"].contains(scheme?.lowercased() ?? "") }
}
