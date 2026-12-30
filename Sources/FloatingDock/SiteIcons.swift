import AppKit
import DockCore
import Observation
import SwiftUI

/// Icons for the websites on the bar, kept on disk. Each is fetched once, when its website is added.
@Observable
final class SiteIcons {
    static let shared = SiteIcons()

    private var images: [UUID: NSImage] = [:]
    @ObservationIgnored private var fetches: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private let folder = URL.applicationSupportDirectory.appending(path: "Floating Dock/Icons")

    private init() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files {
            if let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) { images[id] = NSImage(contentsOf: file) }
        }
    }

    func image(for item: LaunchItem) -> NSImage? { images[item.id] }

    func fetch(for item: LaunchItem) {
        guard case .website(let address) = item.target else { return }
        fetches[item.id] = Task {
            let png = await SiteIcon.download(for: address, decode: IconDecoder.decode)?.png
            guard !Task.isCancelled else { return }
            fetches[item.id] = nil
            guard let png, let image = NSImage(data: png) else { return }
            images[item.id] = image
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? png.write(to: file(item.id), options: .atomic)
        }
    }

    func remove(_ id: UUID) {
        fetches.removeValue(forKey: id)?.cancel()
        if images.removeValue(forKey: id) != nil { try? FileManager.default.removeItem(at: file(id)) }
    }

    private func file(_ id: UUID) -> URL { folder.appending(path: "\(id.uuidString).png") }
}

/// Drawn like an app icon: rounded, with the same margin around it.
struct SiteIconImage: View {
    let image: NSImage
    let size: CGFloat

    var body: some View {
        Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
            .frame(width: size * 0.82, height: size * 0.82)
            .clipShape(.rect(cornerRadius: size * 0.19))
            .frame(width: size, height: size)
    }
}
