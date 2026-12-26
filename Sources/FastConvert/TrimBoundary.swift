import Foundation

/// The two edges of the kept range that a playhead position can replace.
///
/// The single-range trim editor shows them as “设为段首” and “设为段尾” next to
/// the playhead so the preview and the kept range always move together: position
/// the playhead on the frame you want, then push it onto the range edge.
enum TrimBoundaryEdge: Equatable, Sendable {
    case start
    case end

    var title: String {
        switch self {
        case .start: L10n.text("设为段首")
        case .end: L10n.text("设为段尾")
        }
    }

    /// Spoken description for the transport button, e.g. “把播放点设为段首”.
    var actionLabel: String {
        switch self {
        case .start: L10n.text("把播放点设为段首")
        case .end: L10n.text("把播放点设为段尾")
        }
    }
}

extension ClipRange {
    /// A playhead within this many seconds of an edge already sits on it.
    static let boundaryTolerance = 0.000_5

    /// `true` when moving `edge` onto `time` changes the range and keeps it
    /// inside the source duration and the minimum clip length.
    func canMoveBoundary(_ edge: TrimBoundaryEdge, to time: Double,
                         duration: Double, minimumLength: Double) -> Bool {
        movingBoundary(edge, to: time, duration: duration, minimumLength: minimumLength) != nil
    }

    /// Returns the range with `edge` sitting on `time`, or `nil` when the move is
    /// a no-op or would break the minimum clip length.
    func movingBoundary(_ edge: TrimBoundaryEdge, to time: Double,
                        duration: Double, minimumLength: Double) -> ClipRange? {
        guard time.isFinite, duration > 0, minimumLength >= 0, minimumLength <= duration else { return nil }
        let tolerance = Self.boundaryTolerance
        switch edge {
        case .start:
            // The start may reach anything up to one minimum clip before the end.
            let highest = max(0, end - minimumLength)
            guard time >= 0, time <= highest + tolerance, abs(time - start) > tolerance else { return nil }
            return ClipRange(start: min(max(0, time), highest), end: end)
        case .end:
            // The end may reach anything from one minimum clip after the start.
            let lowest = min(duration, start + minimumLength)
            guard time >= lowest - tolerance, time <= duration + tolerance, abs(time - end) > tolerance else { return nil }
            return ClipRange(start: start, end: min(max(lowest, time), duration))
        }
    }
}
