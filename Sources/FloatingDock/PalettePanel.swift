import AppKit
import SwiftUI

/// Takes the keyboard without making this app active, so your own app stays in front.
final class PalettePanel: NSPanel {
    var onKey: (NSEvent) -> Bool = { _ in false }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .modalPanel
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false // The glass casts its own; the window's would be square at the corners.
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
        setAccessibilityLabel("Floating Dock search")
    }

    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, !isComposingText, onKey(event) { return }
        super.sendEvent(event)
    }

    /// While an input method is open, Return and the arrows belong to it.
    private var isComposingText: Bool { (firstResponder as? NSTextView)?.hasMarkedText() ?? false }
}

final class PaletteController: NSObject, NSWindowDelegate {
    private let model: AppModel
    private let catalog: AppCatalog
    private let panel = PalettePanel()
    private var session: PaletteModel?
    private var top = CGPoint.zero
    /// Clear space around the glass for its shadow.
    private static let margin: CGFloat = 30
    private let glass = NSGlassEffectView()

    init(model: AppModel, catalog: AppCatalog) {
        self.model = model
        self.catalog = catalog
        super.init()
        glass.style = .regular
        glass.cornerRadius = 26
        let root = NSView()
        root.addSubview(glass)
        panel.contentView = root
        panel.delegate = self
        panel.onKey = { [weak self] in self?.handle($0) ?? false }
    }

    func toggle() { session == nil ? show() : close() }

    private func show() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? .main else { return }
        let session = PaletteModel(app: model, catalog: catalog) { [weak self] in self?.close() }
        self.session = session
        let area = screen.visibleFrame
        top = CGPoint(x: area.midX - PaletteView.width / 2, y: area.maxY - area.height * 0.2)

        glass.contentView = FirstClickHostingView(rootView: PaletteView(model: session))
        session.onLayoutChange = { [weak self] in self?.resize() }
        resize()
        panel.makeKeyAndOrderFront(nil)
    }

    private func close() {
        guard let closing = session else { return }
        closing.isOpen = false
        session = nil
        panel.orderOut(nil)
    }

    /// Grows downwards: the search field never moves while you type.
    private func resize() {
        guard let session else { return }
        let height = PaletteView.height(for: session)
        let frame = CGRect(x: top.x, y: top.y - height, width: PaletteView.width, height: height)
        panel.setFrame(frame.insetBy(dx: -Self.margin, dy: -Self.margin), display: true)
        glass.frame = CGRect(x: Self.margin, y: Self.margin, width: frame.width, height: frame.height)
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard let session else { return false }
        switch Int(event.keyCode) {
        case 125: session.moveSelection(by: 1)
        case 126: session.moveSelection(by: -1)
        case 36, 76: session.runSelected()
        case 53: close()
        default:
            guard event.modifierFlags.isDisjoint(with: [.command, .option, .control]),
                  let number = event.characters.flatMap(Int.init), (1...9).contains(number) else { return false }
            return session.run(number: number)
        }
        return true
    }

    func windowDidResignKey(_ notification: Notification) { close() }
}
