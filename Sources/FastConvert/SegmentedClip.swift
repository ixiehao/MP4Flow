import Foundation

/// A partition of the source timeline. Excluded segments keep their boundaries
/// so reopening the editor still lets the user restore them.
struct SegmentedClip: Codable, Equatable, Sendable {
    struct Segment: Codable, Equatable, Sendable {
        var end: Double
        var isKept: Bool
    }

    // Each disjoint run opens one decoder during export.
    static let maximumSegmentCount = 64
    private(set) var segments: [Segment]

    init(duration: Double, keeping range: ClipRange? = nil) {
        guard let range, range.isValid, range.end <= duration else {
            segments = [Segment(end: duration, isKept: true)]
            return
        }
        segments = []
        if range.start > 0 { segments.append(Segment(end: range.start, isKept: false)) }
        segments.append(Segment(end: range.end, isKept: true))
        if range.end < duration { segments.append(Segment(end: duration, isKept: false)) }
    }

    var duration: Double { segments.last?.end ?? 0 }
    var keptCount: Int { segments.filter(\.isKept).count }
    var keptDuration: Double { keptRanges.reduce(0) { $0 + $1.duration } }
    var hasCuts: Bool { segments.contains { !$0.isKept } }

    func range(at index: Int) -> ClipRange {
        ClipRange(start: index == 0 ? 0 : segments[index - 1].end, end: segments[index].end)
    }

    var isValid: Bool {
        (1...Self.maximumSegmentCount).contains(segments.count)
            && keptCount > 0 && segments.indices.allSatisfy { range(at: $0).isValid }
    }

    var keptRanges: [ClipRange] {
        var ranges: [ClipRange] = []
        for index in segments.indices where segments[index].isKept {
            let range = range(at: index)
            if let last = ranges.last, last.end == range.start {
                ranges[ranges.count - 1] = ClipRange(start: last.start, end: range.end)
            } else {
                ranges.append(range)
            }
        }
        return ranges
    }

    func splitIndex(at time: Double, minimumLength: Double) -> Int? {
        guard segments.count < Self.maximumSegmentCount, time.isFinite else { return nil }
        return segments.indices.first { index in
            let range = range(at: index)
            return time - range.start >= minimumLength - 0.000_001
                && range.end - time >= minimumLength - 0.000_001
                && time > range.start && time < range.end
        }
    }

    @discardableResult
    mutating func split(at time: Double, minimumLength: Double) -> Bool {
        guard let index = splitIndex(at: time, minimumLength: minimumLength) else { return false }
        segments.insert(Segment(end: time, isKept: segments[index].isKept), at: index)
        return true
    }

    mutating func setKept(_ kept: Bool, at index: Int) {
        guard segments.indices.contains(index) else { return }
        segments[index].isKept = kept
    }
}
