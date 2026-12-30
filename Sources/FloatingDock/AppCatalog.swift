import AppKit
import DockCore
import Observation

/// The app's own controls, for when a full menu bar hides its icon.
enum OwnCommand { case toggleBar, settings }

struct PaletteEntry: Searchable, Identifiable {
    enum Action {
        case app(URL), pane(URL), shortcut(String), toggle(SystemSwitch), own(OwnCommand), item(LaunchItem)
    }

    let id: String
    let title: String
    let keywords: [String]
    let action: Action
    /// SF Symbol, or nil to use the app's own icon.
    let symbol: String?

    var kind: String {
        switch action {
        case .app: "App"
        case .pane: "Settings"
        case .shortcut: "Shortcut"
        case .toggle: ""
        case .own: "Floating Dock"
        case .item(let item): item.isWebsite ? "Website" : "File"
        }
    }
}

extension PaletteEntry {
    init(app url: URL, name: String) {
        // Safari is a link; following it gives one ID however the app was found.
        self.init(id: "app:" + url.resolvingSymlinksInPath().path(percentEncoded: false), title: name, keywords: [],
                  action: .app(url), symbol: nil)
    }

    /// Something on the bar. Nil if it can no longer be found.
    init?(_ item: LaunchItem) {
        if item.isMissing { return nil }
        if case .app = item.target, let url = item.fileURL {
            self.init(app: url, name: item.name)
        } else {
            self.init(id: "item:\(item.id)", title: item.name, keywords: [], action: .item(item),
                      symbol: item.isWebsite ? "globe" : nil)
        }
    }

    /// Recents hold things you open, not settings.
    var canBeRecent: Bool {
        switch action {
        case .app, .shortcut, .item: true
        case .pane, .toggle, .own: false
        }
    }

    var iconURL: URL? {
        switch action {
        case .app(let url): url.resolvingSymlinksInPath()
        case .item(let item): item.fileURL?.resolvingSymlinksInPath()
        default: nil
        }
    }
}

/// Everything the popup can find.
@Observable
final class AppCatalog {
    private(set) var entries: [PaletteEntry] = AppCatalog.fixedEntries

    private static var fixedEntries: [PaletteEntry] {
        SystemSwitch.allCases.map {
            PaletteEntry(id: "switch:\($0.rawValue)", title: $0.title, keywords: $0.keywords,
                         action: .toggle($0), symbol: $0.symbol)
        } + SettingsCatalog.panes.map {
            PaletteEntry(id: "pane:\($0.id)", title: $0.title, keywords: $0.keywords, action: .pane($0.url), symbol: $0.symbol)
        } + [
            PaletteEntry(id: "own:bar", title: "Turn Bar On or Off", keywords: ["show bar", "hide bar", "floating dock"],
                         action: .own(.toggleBar), symbol: "dock.rectangle"),
            PaletteEntry(id: "own:settings", title: "Floating Dock Settings", keywords: ["preferences", "bar settings"],
                         action: .own(.settings), symbol: "gear"),
        ]
    }

    /// Looks again for apps and Apple Shortcuts. Older results stay usable meanwhile.
    func refresh() async {
        async let apps = Self.findApps()
        async let shortcuts = Self.findShortcuts()
        entries = await Self.fixedEntries + apps.map {
            PaletteEntry(app: $0.url, name: $0.name)
        } + shortcuts.map {
            PaletteEntry(id: "shortcut:\($0.id)", title: $0.name, keywords: [],
                         action: .shortcut($0.id), symbol: "square.2.layers.3d")
        }
    }

    nonisolated static func displayName(_ url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path(percentEncoded: false))
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    @concurrent
    private static func findApps() async -> [(name: String, url: URL)] {
        let files = FileManager.default
        // Hidden files are not skipped: macOS marks Safari as one.
        func contents(_ folder: URL) -> [URL] {
            (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        }
        let roots = [URL(filePath: "/Applications"), URL(filePath: "/System/Applications"),
                     files.homeDirectoryForCurrentUser.appending(path: "Applications")]
        // One folder deep covers Utilities, Chrome Apps and the like.
        let found = roots.flatMap(contents).flatMap { url in
            url.pathExtension == "app" ? [url]
                : url.hasDirectoryPath ? contents(url).filter { $0.pathExtension == "app" } : []
        } + [URL(filePath: "/System/Library/CoreServices/Finder.app")]
        let own = Bundle.main.bundleURL.standardizedFileURL
        return found
            .filter { $0.standardizedFileURL != own }
            .map { (displayName($0), $0) }
            .sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
    }

    private nonisolated static func findShortcuts() async -> [ShortcutsList.Entry] {
        guard let result = try? await runTool("/usr/bin/shortcuts", ["list", "--show-identifiers"]), result.succeeded
        else { return [] }
        return ShortcutsList.parse(result.output)
    }
}
