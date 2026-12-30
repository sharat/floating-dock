import AppKit
import DockCore
import Observation

/// One opening of the popup. Made fresh each time, so it always starts clean.
@Observable
final class PaletteModel {
    var query = "" { didSet { if query != oldValue { selection = 0; problem = nil; search() } } }
    var selection = 0
    private(set) var results: [PaletteEntry] = []
    /// No entry until it has been read; nil inside means there is no such switch.
    private(set) var states: [SystemSwitch: Bool?] = [:]
    private(set) var busy: Set<SystemSwitch> = []
    private(set) var problem: String?

    @ObservationIgnored private var checked: Set<SystemSwitch> = []
    @ObservationIgnored var isOpen = true
    @ObservationIgnored var onLayoutChange: () -> Void = {}
    @ObservationIgnored private let app: AppModel
    @ObservationIgnored private let catalog: AppCatalog
    @ObservationIgnored private let close: () -> Void

    init(app: AppModel, catalog: AppCatalog, close: @escaping () -> Void) {
        self.app = app
        self.catalog = catalog
        self.close = close
        search()
        Task {
            await catalog.refresh()
            search()
        }
    }

    private func search() {
        let records = app.usage.records
        let limit = app.config.popupLength
        let onBar = app.config.items.compactMap(PaletteEntry.init)
        let known = Set(catalog.entries.map(\.id))
        let all = catalog.entries + onBar.filter { !known.contains($0.id) }
        results = query.allSatisfy(\.isWhitespace)
            ? Ranker.recent(all.filter(\.canBeRecent), filler: onBar, usage: records, limit: limit)
            : Ranker.rank(all, query: query, usage: records, now: .now, limit: limit)
        selection = min(selection, max(results.count - 1, 0))
        onLayoutChange()
        for case .toggle(let item) in results.map(\.action) where !checked.contains(item) { readState(of: item) }
    }

    /// The first read can take seconds, so the popup never waits for it.
    private func readState(of item: SystemSwitch) {
        guard item.access == .allowed else { return }
        checked.insert(item)
        Task {
            let isOn = await item.read()
            guard !busy.contains(item) else { return }
            states[item] = .some(isOn)
        }
    }

    /// Opens the row with this number. False if there is no such row.
    func run(number: Int) -> Bool {
        guard results.indices.contains(number - 1) else { return false }
        selection = number - 1
        runSelected()
        return true
    }

    func moveSelection(by step: Int) {
        guard !results.isEmpty else { return }
        selection = (selection + step + results.count) % results.count
    }

    func runSelected() {
        guard results.indices.contains(selection) else { return }
        run(results[selection])
    }

    func run(_ entry: PaletteEntry) {
        if case .toggle(let item) = entry.action { return flip(item, id: entry.id) }
        app.usage.record(entry.id)
        close()
        switch entry.action {
        case .app(let url): Launcher.openApp(url)
        case .pane(let url): Launcher.openURL(url)
        case .shortcut(let id): Self.runShortcut(id, name: entry.title)
        case .own(.toggleBar): app.config.barVisible.toggle()
        case .own(.settings): app.openSettings()
        case .item(let item): Launcher.open(item, model: app)
        case .toggle: break
        }
    }

    private func flip(_ item: SystemSwitch, id: String) {
        switch item.access {
        case .allowed: break
        case .notAsked:
            // Reading makes macOS ask. Its prompt closes the popup, so the answer counts from next time.
            close()
            Task { _ = await item.read() }
            return
        case .denied:
            return show(item, SwitchProblem("Allow Floating Dock to use Bluetooth in Privacy & Security.",
                                            pane: "com.apple.settings.PrivacySecurity.extension?Privacy_Bluetooth"))
        }
        guard busy.insert(item).inserted else { return }
        problem = nil
        Task {
            defer { busy.remove(item) }
            var current = states[item] ?? nil
            if current == nil { current = await item.read() }
            guard let current else {
                states[item] = .some(nil)
                return show(item, SwitchProblem("\(item.title) isn't available right now.",
                                                pane: item == .bluetooth ? "com.apple.BluetoothSettings" : nil))
            }
            app.usage.record(id)
            states[item] = !current
            var failure: (any Error)?
            do { try await item.set(!current) } catch { failure = error }
            // Always end on what the system says, not on what was asked for.
            states[item] = .some(await item.read())
            if let failure { show(item, failure) }
        }
    }

    /// Simple problems show in the popup. Ones needing settings, or arriving after it closed, get an alert.
    private func show(_ item: SystemSwitch, _ error: any Error) {
        let pane = (error as? SwitchProblem)?.pane
        if isOpen, pane == nil {
            problem = error.localizedDescription
            onLayoutChange()
        } else {
            close()
            Launcher.showProblem("Couldn't switch \(item.title)", error.localizedDescription, pane: pane)
        }
    }

    private static func runShortcut(_ id: String, name: String) {
        Task {
            do {
                let result = try await runTool("/usr/bin/shortcuts", ["run", id])
                if !result.succeeded { Launcher.showProblem("“\(name)” didn't finish", result.output) }
            } catch {
                Launcher.showProblem("“\(name)” didn't start", error.localizedDescription)
            }
        }
    }
}
