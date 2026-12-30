import DockCore
import SwiftUI

struct BarView: View {
    @Bindable var model: AppModel
    let layout: BarLayout
    let onDrag: () -> Void
    let onDragEnd: () -> Void
    let onDropTarget: (Bool) -> Void

    private func open(_ item: LaunchItem) {
        if let entry = PaletteEntry(item) { model.usage.record(entry.id) }
        Launcher.open(item, model: model)
    }

    var body: some View {
        let metrics = layout.metrics
        let stack = layout.edge.isVertical
            ? AnyLayout(VStackLayout(spacing: metrics.spacing)) : AnyLayout(HStackLayout(spacing: metrics.spacing))
        stack {
            if model.config.items.isEmpty {
                Button("Add something to the bar", systemImage: "plus") { model.openSettings() }
                    .labelStyle(.iconOnly)
                    .font(.system(size: metrics.iconSize * 0.5, weight: .medium))
                    .buttonStyle(TileStyle(size: metrics.iconSize))
            }
            ForEach(model.config.items) { item in
                let isOpen = item.isOpen(among: RunningApps.shared.bundleIDs)
                Button { open(item) } label: { ItemIcon(item: item, size: metrics.iconSize) }
                    .buttonStyle(TileStyle(size: metrics.iconSize))
                    .overlay { if isOpen { OpenDot(edge: layout.edge, iconSize: metrics.iconSize) } }
                    .help(item.hint)
                    .accessibilityLabel(item.name)
                    .accessibilityValue(isOpen ? "Open" : "")
                    .contextMenu {
                        Button("Open \(item.name)") { open(item) }
                        Divider()
                        Button("Remove from Bar", role: .destructive) { model.remove(item) }
                        Button("Settings…") { model.openSettings() }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        .contextMenu {
            Picker("Size", selection: $model.config.size) {
                ForEach(BarSize.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }
            .pickerStyle(.menu)
            Button("Settings…") { model.openSettings() }
            Button("Hide Bar") { model.config.barVisible = false }
        }
        .highPriorityGesture(DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { _ in onDrag() }
            .onEnded { _ in onDragEnd() })
        .dropDestination(for: URL.self) { urls, _ in
            urls.map { model.add(contentsOf: $0) }.contains(true)
        } isTargeted: { onDropTarget($0) }
    }
}

/// Marks an app that is open. Like the Dock's, it sits between the icon and the edge of the screen.
private struct OpenDot: View {
    let edge: DockCore.Edge
    let iconSize: CGFloat

    var body: some View {
        // App icons have a clear margin of their own, so this is the middle of the gap you see.
        let distance = iconSize / 2 + BarMetrics.padding / 4
        // A symbol, because macOS fades plain shapes on glass until they are hard to see.
        Image(systemName: "circle.fill")
            .resizable()
            .foregroundStyle(.primary)
            .frame(width: 4, height: 4)
            .offset(x: edge == .left ? -distance : edge == .right ? distance : 0,
                    y: edge == .top ? -distance : edge == .bottom ? distance : 0)
            .allowsHitTesting(false)
    }
}

/// Icons lift slightly under the pointer and dip when pressed.
private struct TileStyle: ButtonStyle {
    let size: CGFloat
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: size, height: size)
            .contentShape(.rect)
            .scaleEffect(reduceMotion ? 1 : configuration.isPressed ? 0.9 : isHovered ? 1.12 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.snappy(duration: 0.18), value: isHovered)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
            .onHover { isHovered = $0 }
    }
}

struct ItemIcon: View {
    let item: LaunchItem
    let size: CGFloat

    var body: some View {
        if let url = item.fileURL {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.resolvingSymlinksInPath().path(percentEncoded: false)))
                .resizable().scaledToFit().frame(width: size, height: size)
        } else if let image = SiteIcons.shared.image(for: item) {
            SiteIconImage(image: image, size: size)
        } else {
            Image(systemName: item.isWebsite ? "globe" : "questionmark.app.dashed")
                .resizable().scaledToFit().fontWeight(.light)
                .frame(width: size * 0.78, height: size * 0.78)
                .frame(width: size, height: size)
                .opacity(item.isWebsite ? 1 : 0.5)
        }
    }
}
