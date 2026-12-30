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
