import AppKit
import DockCore
import SwiftUI

/// A floating window that never takes focus from the app you're using.
final class BarPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        allowsToolTipsWhenApplicationIsInactive = true
        setAccessibilityLabel("Floating Dock")
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Lets a click land on a button even though the window is never active.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Reports the pointer entering and leaving, whichever app is in front.
final class HoverView: NSView {
    var onHover: (Bool) -> Void = { _ in }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onHover(true) }
    override func mouseExited(with event: NSEvent) { onHover(false) }
}

/// What the bar needs to draw itself, worked out by `BarController`.
@Observable
final class BarLayout {
    var edge = Edge.right
    var metrics = BarMetrics(iconSize: 34, count: 1)
}

final class BarController {
    private let model: AppModel
    private let layout = BarLayout()
    private let panel = BarPanel()
    private let glass = NSGlassEffectView()
    private var icons: NSView?
    private var isHovered = false { didSet { updateOpacity() } }
    private var isDropTarget = false { didSet { updateOpacity() } }
    private var drag: (mouse: CGPoint, origin: CGPoint)?

    init(model: AppModel) {
        self.model = model
        let root = HoverView()
        root.onHover = { [weak self] in self?.isHovered = $0 }
        // The standard glass is the one macOS restyles to match the person's Appearance and
        // Accessibility settings. `.clear` always looks the same.
        glass.style = .regular
        let icons = FirstClickHostingView(rootView: BarView(
            model: model, layout: layout,
            onDrag: { [weak self] in self?.dragMoved() },
            onDragEnd: { [weak self] in self?.dragEnded() },
            onDropTarget: { [weak self] in self?.isDropTarget = $0 }))
        glass.contentView = icons
        self.icons = icons
        glass.autoresizingMask = [.width, .height]
        root.addSubview(glass)
        panel.contentView = root

        let refresh: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        // The Dock moving, a monitor coming or going, and resolution changes all arrive here.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main, using: refresh)
        for name in [NSWorkspace.activeSpaceDidChangeNotification,
                     NSWorkspace.accessibilityDisplayOptionsDidChangeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main, using: refresh)
        }
    }

    func update(animated: Bool = false) {
        guard drag == nil else { return }
        guard model.config.barVisible, let screen = savedScreen else {
            isHovered = false // A hidden window never hears the pointer leave.
            return panel.orderOut(nil)
        }
        let area = screen.visibleFrame
        let edge = model.config.placement.edge
        let count = model.config.items.count
        layout.edge = edge
        layout.metrics = BarMetrics(
            iconSize: BarMetrics.fittedIconSize(
                preferred: model.config.size.iconSize, count: count, available: edge.isVertical ? area.height : area.width),
            count: count)
        let frame = SnapGeometry.frame(for: model.config.placement, size: layout.metrics.size(on: edge), in: area)
        glass.cornerRadius = (layout.metrics.thickness - 2 * BarMetrics.inset) / 2.6

        if animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            // Turn the bar to its new shape under the pointer first, then glide to the edge.
            let center = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
            setFrame(CGRect(x: center.x - frame.width / 2, y: center.y - frame.height / 2,
                            width: frame.width, height: frame.height))
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.28
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            setFrame(frame)
        }
        updateOpacity()
        panel.orderFrontRegardless()
    }

    private func setFrame(_ frame: CGRect) {
        panel.setFrame(frame, display: true)
        glass.frame = CGRect(origin: .zero, size: frame.size).insetBy(dx: BarMetrics.inset, dy: BarMetrics.inset)
    }

    /// Only the icons fade. Fading the glass too would water down the system's own style.
    private func updateOpacity() {
        let workspace = NSWorkspace.shared
        let isSolid = isHovered || isDropTarget || drag != nil
            || workspace.accessibilityDisplayShouldReduceTransparency || workspace.accessibilityDisplayShouldIncreaseContrast
        NSAnimationContext.runAnimationGroup { context in
            context.duration = isSolid ? 0.15 : 0.4
            icons?.animator().alphaValue = isSolid ? 1 : model.config.restingOpacity
        }
    }

    // MARK: Dragging

    // Screen coordinates throughout: the window moves under the gesture, so its own would drift.
    private func dragMoved() {
        let mouse = NSEvent.mouseLocation
        if drag == nil {
            drag = (mouse, panel.frame.origin)
            updateOpacity()
        }
        guard let drag else { return }
        panel.setFrameOrigin(CGPoint(
            x: drag.origin.x + mouse.x - drag.mouse.x, y: drag.origin.y + mouse.y - drag.mouse.y))
    }

    private func dragEnded() {
        guard drag != nil else { return }
        drag = nil
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? savedScreen
        else { return }
        let area = screen.visibleFrame
        let edge = SnapGeometry.nearestEdge(to: mouse, in: area)
        let turned = edge.isVertical != layout.edge.isVertical
        let center = turned ? mouse : CGPoint(x: panel.frame.midX, y: panel.frame.midY)

        var config = model.config
        config.displayID = screen.uuid
        config.placement = SnapGeometry.placement(edge: edge, center: center, length: layout.metrics.length, in: area)
        // Saving announces the change, which would jump there; hold it back so the glide is seen.
        let onChange = model.onChange
        model.onChange = nil
        model.config = config
        model.onChange = onChange
        update(animated: true)
    }

    /// The monitor the bar was left on, or the main one if that has gone.
    private var savedScreen: NSScreen? {
        NSScreen.screens.first { $0.uuid == model.config.displayID } ?? NSScreen.screens.first
    }
}

extension NSScreen {
    /// Survives restarts and replugging, unlike the display number.
    var uuid: String? {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
