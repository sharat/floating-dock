import AppKit
import DockCore
import Observation

/// Shared state. Every change to `config` is saved and announced to the windows.
@Observable
final class AppModel {
    var config: DockConfig {
        didSet {
            guard config != oldValue else { return }
            save()
            let kept = Set(config.items.map(\.id))
            for item in oldValue.items where !kept.contains(item.id) { SiteIcons.shared.remove(item.id) }
            onChange?(oldValue)
        }
    }
    private(set) var saveError: String?
    /// Set when the popup's key combination could not be registered.
    var hotKeyError: String?

    @ObservationIgnored var usage: UsageStore
    @ObservationIgnored var onChange: ((DockConfig) -> Void)?
    @ObservationIgnored var openSettings: () -> Void = {}
    /// Pauses the global hotkey while a new one is being recorded.
    @ObservationIgnored var pauseHotKey: (Bool) -> Void = { _ in }
    @ObservationIgnored private let store: ConfigStore
    @ObservationIgnored private let loadProblem: ConfigStore.Problem?

    init(folder: URL = .applicationSupportDirectory.appending(path: "Floating Dock")) {
        store = ConfigStore(url: folder.appending(path: "config.json"))
        usage = UsageStore(url: folder.appending(path: "usage.json"))
        (config, loadProblem) = store.load()
        if config == .default {
            config = .starting { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }
        }
        if loadProblem == .couldNotPreserve { saveError = Self.notSaving }
    }

    private static let notSaving = "Your setup file can't be read or moved, so changes aren't being saved."

    private func save() {
        guard loadProblem != .couldNotPreserve else { return }
        do {
            try store.save(config)
            saveError = nil
        } catch {
            saveError = "Couldn't save your changes: \(error.localizedDescription)"
        }
    }

    /// Tells the person if their setup could not be loaded at launch.
    func reportLoadProblem() {
        switch loadProblem {
        case .movedAside(let backup):
            Launcher.showProblem("Your bar was reset", "The setup file couldn't be read. It was kept at \(backup.path(percentEncoded: false)).")
        case .couldNotPreserve:
            Launcher.showProblem("Your bar's setup couldn't be loaded", Self.notSaving)
        case nil: break
        }
    }

    func add(_ item: LaunchItem) {
        guard !config.items.contains(where: { $0.target.isSame(as: item.target) }) else { return }
        config.items.append(item)
        SiteIcons.shared.fetch(for: item)
    }

    /// False if it isn't something the bar can hold.
    @discardableResult
    func add(contentsOf url: URL) -> Bool {
        guard let item = LaunchItem(droppedURL: url) else { return false }
        add(item)
        return true
    }

    func remove(_ item: LaunchItem) {
        config.items.removeAll { $0.id == item.id }
    }
}

extension LaunchItem {
    init?(droppedURL url: URL) {
        guard url.isFileURL else {
            guard url.isWebLink else { return nil }
            self.init(name: url.host() ?? url.absoluteString, target: .website(url))
            return
        }
        let name = AppCatalog.displayName(url)
        if url.pathExtension == "app", let bundleID = Bundle(url: url)?.bundleIdentifier {
            self.init(name: name, target: .app(bundleID: bundleID, path: url.path(percentEncoded: false)))
        } else {
            self.init(name: name, target: .file(path: url.path(percentEncoded: false)))
        }
    }

    /// Where the item lives on disk, or nil for websites and anything that has gone.
    var fileURL: URL? {
        switch target {
        case .app(let bundleID, let path):
            Self.savedApp(path, bundleID) ?? Self.installedApp(bundleID) ?? path.flatMap(Self.existing)
        case .file(let path): Self.existing(path)
        case .website: nil
        }
    }

    /// Shown on hover. Websites include the address, since the name can be anything.
    var hint: String {
        if case .website(let url) = target { "\(name)\n\(url.absoluteString)" } else { name }
    }

    var isWebsite: Bool { if case .website = target { true } else { false } }
    var isMissing: Bool { !isWebsite && fileURL == nil }

    /// The copy that was added, if it is still that app. Another copy could claim the same ID.
    private static func savedApp(_ path: String?, _ bundleID: String) -> URL? {
        guard let url = path.flatMap(existing), !url.pathComponents.contains(".Trash"),
              Bundle(url: url)?.bundleIdentifier == bundleID else { return nil }
        return url
    }

    /// macOS still finds apps sitting in the Bin; those count as uninstalled.
    private static func installedApp(_ bundleID: String) -> URL? {
        let workspace = NSWorkspace.shared
        let isInstalled = { (url: URL) in !url.pathComponents.contains(".Trash") }
        if let preferred = workspace.urlForApplication(withBundleIdentifier: bundleID), isInstalled(preferred) { return preferred }
        return workspace.urlsForApplications(withBundleIdentifier: bundleID).first(where: isInstalled)
    }

    private static func existing(_ path: String) -> URL? {
        FileManager.default.fileExists(atPath: path) ? URL(filePath: path) : nil
    }
}
