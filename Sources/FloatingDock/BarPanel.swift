import AppKit
import DockCore
import SwiftUI

/// A floating window that never takes focus from the app you're using.
final class BarPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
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

/// Reports the pointer entering and leaving, whichever app is in front, and takes what is dropped on the bar.
final class HoverView: NSView {
    var onHover: (Bool) -> Void = { _ in }
    var onDropTarget: (Bool) -> Void = { _ in }
    /// Whether any of it could be added.
    var onDrop: ([URL]) -> Bool = { _ in false }

    // Not SwiftUI's drop area: macOS overlooks one that comes into sight during the drag.
    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        onDropTarget(true)
        return sender.draggingSourceOperationMask.contains(.copy) ? .copy : .generic
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) { onDropTarget(false) }
    override func draggingEnded(_ sender: any NSDraggingInfo) { onDropTarget(false) }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        onDrop(sender.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL] ?? [])
    }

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
    private var isMenuOpen = false
    private var isDropTarget = false { didSet { updateOpacity() } }
    private var drag: (mouse: CGPoint, origin: CGPoint)?
    /// Out of sight past the edge of the screen. Only a sliver of the window stays, to notice the pointer.
    private var isSubmerged = false
    private var frame = CGRect.zero
    private var staysUntil = Date.distantPast
    private var watch: Timer?
    private var seenDrags = NSPasteboard(name: .drag).changeCount

    init(model: AppModel) {
        self.model = model
        let root = HoverView()
        root.registerForDraggedTypes([.fileURL, .URL])
        root.onHover = { [weak self] in
            self?.isHovered = $0
            if $0 { self?.pointerArrived() }
        }
        root.onDropTarget = { [weak self] in self?.isDropTarget = $0 }
        root.onDrop = { urls in urls.map { model.add(contentsOf: $0) }.contains(true) }
        // The standard glass is the one macOS restyles to match the person's Appearance and
        // Accessibility settings. `.clear` always looks the same.
        glass.style = .regular
        let icons = FirstClickHostingView(rootView: BarView(
            model: model, layout: layout,
            onDrag: { [weak self] in self?.dragMoved() },
            onDragEnd: { [weak self] in self?.dragEnded() }))
        glass.contentView = icons
        self.icons = icons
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
        for (name, isOpen) in [(NSMenu.didBeginTrackingNotification, true), (NSMenu.didEndTrackingNotification, false)] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.isMenuOpen = isOpen }
            }
        }
    }

    func update(animated: Bool = false) {
        guard drag == nil else { return }
        guard model.config.barVisible, let screen = savedScreen else {
            isHovered = false // A hidden window never hears the pointer leave.
            stopWatching()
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
        frame = SnapGeometry.frame(for: model.config.placement, size: layout.metrics.size(on: edge), in: area)
        glass.cornerRadius = (layout.metrics.thickness - 2 * BarMetrics.inset) / 2.6

        if !submerges, isSubmerged { isSubmerged = false }
        if isSubmerged {
            tuckAway()
        } else if animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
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
        if !isSubmerged { startWatching() }
    }

    private func setFrame(_ frame: CGRect) {
        panel.setFrame(frame, display: true)
        glass.isHidden = false
        glass.alphaValue = 1
        glass.frame = restingGlass
    }

    private var restingGlass: CGRect {
        CGRect(origin: .zero, size: frame.size).insetBy(dx: BarMetrics.inset, dy: BarMetrics.inset)
    }

    // MARK: Out of sight

    /// VoiceOver can't point at an edge, so the bar stays put for it.
    private var submerges: Bool { model.config.hidesAtRest && !NSWorkspace.shared.isVoiceOverEnabled }

    /// Brings the bar up, if need be, and keeps it there at least this long.
    func show(for seconds: TimeInterval) {
        staysUntil = max(staysUntil, .now + seconds)
        surface()
    }

    private func pointerArrived() {
        guard isSubmerged else { return }
        // Not for a pointer that is only passing, on its way to a scroll bar or another monitor.
        Timer.scheduledTimer(withTimeInterval: 0.12, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isPointerInside, self.isPointerFree else { return }
                self.surface()
            }
        }
    }

    /// With a button held, someone is selecting text or resizing a window, unless they are dragging a file.
    /// The bar isn't told of that itself: macOS keeps drags from windows with nothing to see in them.
    private var isPointerFree: Bool {
        let drags = NSPasteboard(name: .drag).changeCount
        defer { seenDrags = drags }
        return NSEvent.pressedMouseButtons == 0 || drags != seenDrags
    }

    /// The pointer can sit exactly on the last point of the screen, which counts as outside.
    private var isPointerInside: Bool { panel.frame.insetBy(dx: -1, dy: -1).contains(NSEvent.mouseLocation) }

    private func surface() {
        guard isSubmerged, model.config.barVisible else { return }
        isSubmerged = false
        let isTucked = glass.isHidden
        panel.setFrame(frame, display: true)
        glass.isHidden = false
        if isTucked { glass.frame = submergedGlass }
        updateOpacity()
        slide(to: restingGlass, alpha: 1, duration: 0.24)
        startWatching()
    }

    private func submerge() {
        stopWatching()
        isSubmerged = true
        seenDrags = NSPasteboard(name: .drag).changeCount
        slide(to: submergedGlass, alpha: 0, duration: 0.3) { [weak self] in
            guard let self, self.isSubmerged else { return } // It may have been called back on the way.
            self.tuckAway()
        }
    }

    /// Shrinks the window too, so nothing covers the screen where the bar was.
    private func tuckAway() {
        let stops = savedScreen.map { screen in
            SnapGeometry.stopsPointer(layout.edge, area: screen.visibleFrame, screen: screen.frame,
                                      others: NSScreen.screens.filter { $0 != screen }.map(\.frame))
        } ?? true
        glass.isHidden = true
        panel.setFrame(SnapGeometry.sliver(of: frame, on: layout.edge, thickness: stops ? 2 : 8), display: true)
    }

    private var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private var submergedGlass: CGRect {
        guard !reducesMotion else { return restingGlass }
        let way = SnapGeometry.wayOut(for: frame.size, on: layout.edge)
        return restingGlass.offsetBy(dx: way.dx, dy: way.dy)
    }

    private func slide(to target: CGRect, alpha: CGFloat, duration: TimeInterval, then done: @escaping @MainActor @Sendable () -> Void = {}) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            glass.animator().frame = target
            if reducesMotion { glass.animator().alphaValue = alpha }
        } completionHandler: { MainActor.assumeIsolated(done) }
    }

    /// Looks a few times a second, only while the bar is in sight. Enter and leave events alone aren't
    /// enough: they go missing when a window changes size under the pointer.
    private func startWatching() {
        guard submerges, watch == nil else { return }
        var lastNeeded = Date.now
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard self.submerges else { return self.stopWatching() }
                let isNeeded = self.drag != nil || self.isDropTarget || self.isMenuOpen || self.isPointerInside
                if isNeeded || .now < self.staysUntil { lastNeeded = .now }
                if Date.now.timeIntervalSince(lastNeeded) > 0.35 { self.submerge() }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        watch = timer
    }

    private func stopWatching() {
        watch?.invalidate()
        watch = nil
    }

    /// Only the icons fade. Fading the glass too would water down the system's own style.
    private func updateOpacity() {
        let workspace = NSWorkspace.shared
        let isSolid = submerges || isHovered || isDropTarget || drag != nil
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
        staysUntil = .now + 1 // Long enough to see where it landed.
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
