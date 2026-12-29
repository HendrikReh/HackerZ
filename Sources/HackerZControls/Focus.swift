import CoreGraphics

public enum Direction: CaseIterable, Sendable { case up, down, left, right }

/// Finds what lies in a direction, for whoever has no pointer. Works on frames with the origin at the top left.
public enum Focus {
    /// The best of the frames to go on to, or `nil` if there is nothing in that direction.
    public static func next(from start: CGRect, _ direction: Direction, among frames: [CGRect]) -> Int? {
        frames.indices.filter { frames[$0] != start && isAhead(frames[$0], of: start, direction) }
            .map { (index: $0, cost: cost(frames[$0], start, direction)) }.filter(\.cost.isFinite).min { $0.cost < $1.cost }?.index
    }

    /// The one that is nearest, whatever the direction.
    public static func nearest(to point: CGPoint, among frames: [CGRect]) -> Int? {
        func way(_ frame: CGRect) -> CGFloat {
            hypot(max(frame.minX - point.x, 0, point.x - frame.maxX), max(frame.minY - point.y, 0, point.y - frame.maxY))
                + hypot(frame.midX - point.x, frame.midY - point.y) * 0.001
        }
        return frames.indices.min { way(frames[$0]) < way(frames[$1]) }
    }

    /// Both its sides have to be further on. Otherwise a long thing below would count as being to the right.
    private static func isAhead(_ frame: CGRect, of start: CGRect, _ direction: Direction) -> Bool {
        switch direction {
        case .up: frame.minY < start.minY - 1 && frame.maxY < start.maxY - 1
        case .down: frame.minY > start.minY + 1 && frame.maxY > start.maxY + 1
        case .left: frame.minX < start.minX - 1 && frame.maxX < start.maxX - 1
        case .right: frame.minX > start.minX + 1 && frame.maxX > start.maxX + 1
        }
    }

    /// How far it is, and much more expensive, how far it is out of the way.
    private static func cost(_ frame: CGRect, _ start: CGRect, _ direction: Direction) -> CGFloat {
        let along: CGFloat, aside: CGFloat, drift: CGFloat, limit: CGFloat
        switch direction {
        case .up, .down:
            along = direction == .up ? start.minY - frame.maxY : frame.minY - start.maxY
            aside = max(frame.minX - start.maxX, start.minX - frame.maxX)
            drift = abs(frame.midX - start.midX)
            limit = 90 + max(0, along) * 3
        case .left, .right:
            along = direction == .left ? start.minX - frame.maxX : frame.minX - start.maxX
            aside = max(frame.minY - start.maxY, start.minY - frame.maxY)
            drift = abs(frame.midY - start.midY)
            // Pages are made of lines. To the side one stays in the same one, or nearly.
            limit = 90
        }
        // Side by side only counts as such if they really share some of it.
        return max(0, along) + (aside > -1 ? 100 + max(0, aside) * 3 : 0) + drift * 0.12
            // Nearly at a right angle to where one wants to go. Better to stay than to end up there.
            + (aside > limit ? .infinity : 0)
    }
}
