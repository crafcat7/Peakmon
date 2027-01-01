import Foundation
import PeakmonBridge

/// Coordinates are relative to the display's usable frame. AppKit's y axis points up.
struct EdgePlacement: Codable, Equatable {
    enum Side: String, Codable, CaseIterable {
        case left, right, top, bottom
        var horizontal: Bool { self == .top || self == .bottom }
    }

    var display: UInt32?
    var side: Side? = .right
    var x: CGFloat = 0.5
    var y: CGFloat = 0.5
    // Older undocked bars were vertical and did not store a direction.
    var freeHorizontal: Bool?
    var horizontal: Bool { side?.horizontal ?? freeHorizontal ?? false }
    static let snapDistance: CGFloat = 16

    var tabSize: CGSize {
        horizontal ? CGSize(width: 66, height: 9) : CGSize(width: 9, height: 66)
    }
    func frame(in area: CGRect, hidden: Bool = false, count: Int = 3) -> CGRect {
        // Clamp both states using the open size so the tab stays centered even at a corner.
        let full = MiruiLayout.floatingSize(horizontal: horizontal, count: count)
        let size = hidden && side != nil ? tabSize : full
        let centerX = min(
            area.maxX - full.width / 2, max(area.minX + full.width / 2, area.minX + x * area.width))
        let centerY = min(
            area.maxY - full.height / 2, max(area.minY + full.height / 2, area.minY + y * area.height))
        var origin = CGPoint(
            x: (centerX - size.width / 2).rounded(), y: (centerY - size.height / 2).rounded())
        switch side {
        case .left: origin.x = area.minX
        case .right: origin.x = area.maxX - size.width
        case .top: origin.y = area.maxY - size.height
        case .bottom: origin.y = area.minY
        case nil: break
        }
        return CGRect(origin: origin, size: size)
    }

    /// Test the dragged frame, not the pointer alone. The handle can be some distance from the edge.
    static func dropped(_ rect: CGRect, cursor: CGPoint, in area: CGRect, display: UInt32?) -> Self {
        let candidates: [(side: Side, gap: CGFloat, distance: CGFloat)] = [
            (.left, rect.minX - area.minX, abs(cursor.x - area.minX)),
            (.right, area.maxX - rect.maxX, abs(cursor.x - area.maxX)),
            (.top, area.maxY - rect.maxY, abs(cursor.y - area.maxY)),
            (.bottom, rect.minY - area.minY, abs(cursor.y - area.minY)),
        ]
        let nearest = candidates.filter { $0.gap <= snapDistance }.min { $0.distance < $1.distance }
        let side = nearest?.side
        let wasHorizontal = rect.width > rect.height
        let rotated = side.map { $0.horizontal != wasHorizontal } ?? false
        let center = rotated ? cursor : CGPoint(x: rect.midX, y: rect.midY)
        return Self(
            display: display, side: side,
            x: min(1, max(0, (center.x - area.minX) / max(1, area.width))),
            y: min(1, max(0, (center.y - area.minY) / max(1, area.height))),
            freeHorizontal: side == nil ? wasHorizontal : nil)
    }
}
