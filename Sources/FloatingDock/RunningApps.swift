import AppKit
import Observation

/// The bundle IDs of every app that is open now, kept up to date.
@Observable
final class RunningApps {
    static let shared = RunningApps()

    private(set) var bundleIDs: Set<String> = []
    @ObservationIgnored private var observation: NSKeyValueObservation?

    private init() {
        // macOS doesn't send its "app launched" notification for menu bar apps, but the list has them.
        observation = NSWorkspace.shared.observe(\.runningApplications, options: .initial) { [weak self] _, _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    private func refresh() {
        let current = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        if current != bundleIDs { bundleIDs = current }
    }
}
