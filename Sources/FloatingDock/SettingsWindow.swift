import AppKit
import DockCore
import SwiftUI
import UniformTypeIdentifiers

final class SettingsWindowController {
    private let model: AppModel
    private var window: NSWindow?

    init(model: AppModel) { self.model = model }

    func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
            window.title = "Floating Dock Settings"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(CGSize(width: 480, height: 520))
            window.center()
            self.window = window
        }
        NSApp.comeForward()
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    let model: AppModel

    var body: some View {
        TabView {
            Tab("Items", systemImage: "square.grid.2x2") { ItemSettings(model: model) }
            Tab("General", systemImage: "gear") { GeneralSettings(model: model) }
        }
        .safeAreaInset(edge: .bottom) {
            if let error = model.saveError { Text(error).foregroundStyle(.red).padding() }
        }
        .frame(minWidth: 440, minHeight: 420)
    }
}

private struct ItemSettings: View {
    @Bindable var model: AppModel
    @State private var selection: UUID?
    @State private var isAddingWebsite = false
    @State private var address = ""

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach($model.config.items) { $item in
                    HStack(spacing: 10) {
                        ItemIcon(item: item, size: 26)
                        TextField("Name", text: $item.name).textFieldStyle(.plain).help(item.hint)
                        if item.isMissing { Text("Not found").foregroundStyle(.secondary) }
                        Button("Remove \(item.name)", systemImage: "minus.circle") { model.remove(item) }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                    .padding(.vertical, 3)
                }
                .onMove { model.config.items.move(fromOffsets: $0, toOffset: $1) }
            }
            .onDeleteCommand { model.config.items.removeAll { $0.id == selection } }
            .overlay {
                if model.config.items.isEmpty {
                    ContentUnavailableView("The bar is empty", systemImage: "dock.rectangle",
                                           description: Text("Add an app, website, file or folder below."))
                }
            }
            HStack {
                Button("Add App…") { choose(apps: true) }
                Button("Add File or Folder…") { choose(apps: false) }
                Button("Add Website…") { address = ""; isAddingWebsite = true }
                Spacer()
            }
            .padding()
        }
        .alert("Add a website", isPresented: $isAddingWebsite) {
            TextField("example.com", text: $address)
            Button("Add") { if let item = LaunchItem.website(from: address) { model.add(item) } }
                .disabled(LaunchItem.website(from: address) == nil)
            Button("Cancel", role: .cancel) {}
        }
    }

    private func choose(apps: Bool) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = !apps
        panel.prompt = "Add"
        if apps {
            panel.allowedContentTypes = [.application]
            panel.directoryURL = URL(filePath: "/Applications")
        }
        if panel.runModal() == .OK { panel.urls.forEach { model.add(contentsOf: $0) } }
    }
}

private struct GeneralSettings: View {
    @Bindable var model: AppModel
    @State private var startsAtLogin = LoginItem.isOn

    var body: some View {
        Form {
            Section("Bar") {
                Toggle("Use the bar", isOn: $model.config.barVisible)
                Picker("Edge", selection: $model.config.placement.edge) {
                    ForEach(Edge.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                Picker("Size", selection: $model.config.size) {
                    ForEach(BarSize.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Hide the bar until I point at its edge", isOn: $model.config.hidesAtRest)
                if !model.config.hidesAtRest {
                    Slider(value: $model.config.restingOpacity, in: 0.15...1) { Text("Icon visibility at rest") }
                }
            }
            Section("Search") {
                Stepper("Results shown: \(model.config.popupLength)", value: $model.config.popupLength,
                        in: DockConfig.popupLengths)
                LabeledContent("Shortcut") { HotKeyRecorder(model: model) }
                if let error = model.hotKeyError { Text(error).foregroundStyle(.red) }
            }
            Section {
                Toggle("Start at login", isOn: $startsAtLogin)
                    .onChange(of: startsAtLogin) { _, on in
                        guard on != LoginItem.isOn else { return }
                        LoginItem.set(on)
                        startsAtLogin = LoginItem.isOn
                    }
            }
        }
        .formStyle(.grouped)
        .onAppear { startsAtLogin = LoginItem.isOn }
    }
}
