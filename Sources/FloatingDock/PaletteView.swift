import DockCore
import SwiftUI

struct PaletteView: View {
    static let width: CGFloat = 600
    private static let fieldHeight: CGFloat = 60, rowHeight: CGFloat = 44, footerHeight: CGFloat = 34, padding: CGFloat = 8

    static func height(for model: PaletteModel) -> CGFloat {
        let hasMessage = model.problem != nil || model.results.isEmpty
        let list = CGFloat(model.results.count) * rowHeight + (hasMessage ? footerHeight : 0)
        return fieldHeight + list + padding
    }

    @Bindable var model: PaletteModel
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Apps, settings and shortcuts", text: $model.query)
                    .textFieldStyle(.plain)
                    .focused($isFocused)
            }
            .font(.system(size: 22, weight: .regular))
            .padding(.horizontal, 20)
            .frame(height: Self.fieldHeight)

            ForEach(Array(model.results.enumerated()), id: \.element.id) { index, entry in
                PaletteRow(entry: entry, number: index + 1, model: model, isSelected: index == model.selection)
                    .frame(height: Self.rowHeight)
                    .contentShape(.rect)
                    .onTapGesture { model.selection = index; model.run(entry) }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(index == model.selection ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { model.run(entry) }
            }
            if let message = model.problem ?? (model.results.isEmpty ? "Nothing found" : nil) {
                Text(message).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .frame(height: Self.footerHeight)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Self.padding)
        .frame(width: Self.width)
        .onAppear { isFocused = true }
    }
}

private struct PaletteRow: View {
    let entry: PaletteEntry
    let number: Int
    let model: PaletteModel
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            icon.frame(width: 28, height: 28)
            Text(entry.title).font(.system(size: 15)).lineLimit(1)
            Spacer()
            if case .toggle(let item) = entry.action {
                if let isOn = model.states[item] ?? nil {
                    Text(isOn ? "On" : "Off").foregroundStyle(.secondary)
                    Toggle(entry.title, isOn: .constant(isOn))
                        .toggleStyle(.switch).labelsHidden().controlSize(.small)
                        .allowsHitTesting(false) // The whole row is the switch.
                        .opacity(model.busy.contains(item) ? 0.5 : 1)
                } else if item.access != .allowed {
                    Text("Needs permission").foregroundStyle(.secondary)
                } else if model.states[item] != nil {
                    Text("Unavailable").foregroundStyle(.secondary)
                }
            } else {
                Text(entry.kind).foregroundStyle(.secondary)
            }
            Text("\(number)").font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.primary.opacity(isSelected ? 0.16 : 0), in: .rect(cornerRadius: 14))
    }

    @ViewBuilder private var icon: some View {
        if let url = entry.iconURL {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false))).resizable().scaledToFit()
        } else if case .item(let item) = entry.action, let image = SiteIcons.shared.image(for: item) {
            SiteIconImage(image: image, size: 28)
        } else {
            Image(systemName: entry.symbol ?? "app").font(.system(size: 17)).foregroundStyle(.secondary)
        }
    }
}
