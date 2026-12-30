import CoreGraphics

public enum Edge: String, Codable, CaseIterable, Sendable {
    case left, right, top, bottom
    public var isVertical: Bool { self == .left || self == .right }
}

/// Where the bar sits: an edge, and how far along it (0...1, from the bottom or left).
public struct Placement: Codable, Equatable, Sendable {
    public var edge: Edge
    public var offset: Double
    public init(edge: Edge, offset: Double) {
        self.edge = edge
        self.offset = offset
    }
}

public enum SnapGeometry {
    public static func nearestEdge(to point: CGPoint, in area: CGRect) -> Edge {
        let distances: [(Edge, CGFloat)] = [
            (.left, point.x - area.minX), (.right, area.maxX - point.x),
            (.bottom, point.y - area.minY), (.top, area.maxY - point.y),
        ]
        return distances.min { $0.1 < $1.1 }!.0
    }

    public static func frame(for placement: Placement, size: CGSize, in area: CGRect) -> CGRect {
        let offset = min(max(placement.offset, 0), 1)
        let x = area.minX + max(area.width - size.width, 0) * offset
        let y = area.minY + max(area.height - size.height, 0) * offset
        let origin = switch placement.edge {
        case .left: CGPoint(x: area.minX, y: y)
        case .right: CGPoint(x: area.maxX - size.width, y: y)
        case .bottom: CGPoint(x: x, y: area.minY)
        case .top: CGPoint(x: x, y: area.maxY - size.height)
        }
        return CGRect(origin: origin, size: size)
    }

    /// The strip along `edge` that is left of a bar that is out of sight.
    public static func sliver(of frame: CGRect, on edge: Edge, thickness: CGFloat) -> CGRect {
        switch edge {
        case .left: CGRect(x: frame.minX, y: frame.minY, width: thickness, height: frame.height)
        case .right: CGRect(x: frame.maxX - thickness, y: frame.minY, width: thickness, height: frame.height)
        case .bottom: CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: thickness)
        case .top: CGRect(x: frame.minX, y: frame.maxY - thickness, width: frame.width, height: thickness)
        }
    }

    /// How far a bar of `size` slides to be out of sight.
    public static func wayOut(for size: CGSize, on edge: Edge) -> CGVector {
        switch edge {
        case .left: CGVector(dx: -size.width, dy: 0)
        case .right: CGVector(dx: size.width, dy: 0)
        case .bottom: CGVector(dx: 0, dy: -size.height)
        case .top: CGVector(dx: 0, dy: size.height)
        }
    }

    /// Whether the pointer comes to rest at this edge of `area`, rather than carrying on to another
    /// monitor, the Dock or the menu bar.
    public static func stopsPointer(_ edge: Edge, area: CGRect, screen: CGRect, others: [CGRect]) -> Bool {
        let isOutermost = switch edge {
        case .left: area.minX <= screen.minX
        case .right: area.maxX >= screen.maxX
        case .bottom: area.minY <= screen.minY
        case .top: area.maxY >= screen.maxY
        }
        let beyond = sliver(of: screen, on: edge, thickness: 1)
            .offsetBy(dx: edge == .left ? -1 : edge == .right ? 1 : 0, dy: edge == .bottom ? -1 : edge == .top ? 1 : 0)
        return isOutermost && !others.contains { $0.intersects(beyond) }
    }

    /// The placement on `edge` that keeps a bar of `length` centred as close to `center` as it can be.
    public static func placement(edge: Edge, center: CGPoint, length: CGFloat, in area: CGRect) -> Placement {
        let start = edge.isVertical ? center.y - area.minY : center.x - area.minX
        let room = (edge.isVertical ? area.height : area.width) - length
        guard room > 0 else { return Placement(edge: edge, offset: 0.5) }
        return Placement(edge: edge, offset: min(max((start - length / 2) / room, 0), 1))
    }
}

/// Every size in the bar, derived from the icon size.
public struct BarMetrics: Equatable, Sendable {
    public static let minimumIconSize: CGFloat = 12
    /// Clear space around the glass, for its shadow and the gap to the screen edge.
    public static let inset: CGFloat = 8
    public static let padding: CGFloat = 8

    public var iconSize: CGFloat
    public var count: Int
    public init(iconSize: CGFloat, count: Int) {
        self.iconSize = iconSize
        self.count = max(count, 1)
    }

    public var spacing: CGFloat { iconSize / 4 }
    public var length: CGFloat {
        CGFloat(count) * iconSize + CGFloat(count - 1) * spacing + 2 * (Self.padding + Self.inset)
    }
    public var thickness: CGFloat { iconSize + 2 * (Self.padding + Self.inset) }

    public func size(on edge: Edge) -> CGSize {
        edge.isVertical ? CGSize(width: thickness, height: length) : CGSize(width: length, height: thickness)
    }

    public static func fittedIconSize(preferred: CGFloat, count: Int, available: CGFloat) -> CGFloat {
        let count = CGFloat(max(count, 1))
        let fits = (available - 2 * (padding + inset)) / (count + (count - 1) / 4)
        return max(min(preferred, fits), minimumIconSize)
    }
}
