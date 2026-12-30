import CoreGraphics
import Testing
@testable import DockCore

struct GeometryTests {
    // A screen that does not start at zero, as a second monitor would.
    let area = CGRect(x: 100, y: 50, width: 1000, height: 800)

    @Test func nearestEdgeFollowsThePoint() {
        #expect(SnapGeometry.nearestEdge(to: CGPoint(x: 110, y: 450), in: area) == .left)
        #expect(SnapGeometry.nearestEdge(to: CGPoint(x: 1090, y: 450), in: area) == .right)
        #expect(SnapGeometry.nearestEdge(to: CGPoint(x: 600, y: 60), in: area) == .bottom)
        #expect(SnapGeometry.nearestEdge(to: CGPoint(x: 600, y: 840), in: area) == .top)
    }

    @Test(arguments: Edge.allCases, [0.0, 0.5, 1.0, -3.0, 7.0])
    func frameStaysOnScreenAndTouchesItsEdge(edge: Edge, offset: Double) {
        let size = edge.isVertical ? CGSize(width: 60, height: 300) : CGSize(width: 300, height: 60)
        let frame = SnapGeometry.frame(for: Placement(edge: edge, offset: offset), size: size, in: area)
        #expect(area.contains(frame))
        switch edge {
        case .left: #expect(frame.minX == area.minX)
        case .right: #expect(frame.maxX == area.maxX)
        case .top: #expect(frame.maxY == area.maxY)
        case .bottom: #expect(frame.minY == area.minY)
        }
    }

    @Test(arguments: Edge.allCases)
    func placementRoundTrips(edge: Edge) {
        let size = edge.isVertical ? CGSize(width: 60, height: 300) : CGSize(width: 300, height: 60)
        let frame = SnapGeometry.frame(for: Placement(edge: edge, offset: 0.3), size: size, in: area)
        let back = SnapGeometry.placement(
            edge: edge, center: CGPoint(x: frame.midX, y: frame.midY), length: 300, in: area)
        #expect(back.edge == edge)
        #expect(abs(back.offset - 0.3) < 0.0001)
    }

    @Test(arguments: Edge.allCases)
    func aSubmergedBarLeavesOnlyASliverAtItsEdge(edge: Edge) {
        let size = edge.isVertical ? CGSize(width: 60, height: 300) : CGSize(width: 300, height: 60)
        let frame = SnapGeometry.frame(for: Placement(edge: edge, offset: 0.3), size: size, in: area)
        let sliver = SnapGeometry.sliver(of: frame, on: edge, thickness: 2)
        #expect(frame.contains(sliver))
        #expect(min(sliver.width, sliver.height) == 2)
        #expect(max(sliver.width, sliver.height) == 300)
        switch edge {
        case .left: #expect(sliver.minX == area.minX)
        case .right: #expect(sliver.maxX == area.maxX)
        case .top: #expect(sliver.maxY == area.maxY)
        case .bottom: #expect(sliver.minY == area.minY)
        }
        // Slid that far, none of the bar is left inside its own window, so none can show on the next monitor.
        let way = SnapGeometry.wayOut(for: size, on: edge)
        #expect(!frame.offsetBy(dx: way.dx, dy: way.dy).intersects(frame))
        #expect(!frame.offsetBy(dx: way.dx, dy: way.dy).intersects(area))
    }

    @Test func thePointerStopsOnlyAtOutsideEdges() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800), next = CGRect(x: 1000, y: 0, width: 1000, height: 800)
        let area = CGRect(x: 0, y: 70, width: 1000, height: 700) // The Dock below, the menu bar above.
        #expect(SnapGeometry.stopsPointer(.left, area: area, screen: screen, others: [next]))
        #expect(!SnapGeometry.stopsPointer(.right, area: area, screen: screen, others: [next]))
        #expect(SnapGeometry.stopsPointer(.right, area: area, screen: screen, others: []))
        #expect(!SnapGeometry.stopsPointer(.bottom, area: area, screen: screen, others: []))
        #expect(!SnapGeometry.stopsPointer(.top, area: area, screen: screen, others: []))
    }

    @Test func barLongerThanTheScreenGivesAUsableOffset() {
        let placement = SnapGeometry.placement(
            edge: .left, center: CGPoint(x: 0, y: 400), length: 5000, in: area)
        #expect(placement.offset == 0.5)
    }

    @Test func iconsShrinkOnlyWhenTheyMust() {
        #expect(BarMetrics.fittedIconSize(preferred: 36, count: 4, available: 800) == 36)
        let fitted = BarMetrics.fittedIconSize(preferred: 36, count: 40, available: 800)
        #expect(fitted < 36)
        #expect(BarMetrics(iconSize: fitted, count: 40).length <= 800)
    }

    @Test func iconsNeverVanish() {
        #expect(BarMetrics.fittedIconSize(preferred: 36, count: 500, available: 800) == BarMetrics.minimumIconSize)
    }
}
