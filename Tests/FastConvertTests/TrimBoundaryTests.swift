import XCTest
@testable import FastConvert

final class TrimBoundaryTests: XCTestCase {
    private let duration = 12.0
    private let frame = 1.0 / 30.0
    private var range: ClipRange { ClipRange(start: 2, end: 8) }

    private func moved(_ edge: TrimBoundaryEdge, to time: Double,
                       from range: ClipRange? = nil, minimumLength: Double? = nil) -> ClipRange? {
        (range ?? self.range).movingBoundary(edge, to: time, duration: duration,
                                            minimumLength: minimumLength ?? frame)
    }

    func testStartFollowsThePlayheadWithoutTouchingTheEnd() {
        let result = try? XCTUnwrap(moved(.start, to: 3.5))
        XCTAssertEqual(result?.start, 3.5)
        XCTAssertEqual(result?.end, 8)
    }

    func testEndFollowsThePlayheadWithoutTouchingTheStart() {
        let result = try? XCTUnwrap(moved(.end, to: 10.25))
        XCTAssertEqual(result?.start, 2)
        XCTAssertEqual(result?.end, 10.25)
    }

    func testStartCanMoveEarlierToZero() {
        XCTAssertEqual(moved(.start, to: 0)?.start, 0)
        XCTAssertEqual(moved(.start, to: 0)?.end, 8)
    }

    func testEndIsCappedAtTheSourceDuration() {
        XCTAssertEqual(moved(.end, to: duration)?.end, duration)
        // Beyond the source is rejected rather than silently clamped.
        XCTAssertNil(moved(.end, to: duration + 0.5))
    }

    func testPlayheadAlreadyOnAnEdgeIsANoOp() {
        XCTAssertNil(moved(.start, to: 2))
        XCTAssertNil(moved(.end, to: 8))
        // Within the sub-millisecond tolerance also counts as sitting on the edge.
        XCTAssertNil(moved(.start, to: 2 + ClipRange.boundaryTolerance / 2))
        XCTAssertNil(moved(.end, to: 8 - ClipRange.boundaryTolerance / 2))
    }

    func testMinimumClipLengthBlocksARangeThatWouldCollapse() {
        // The start may approach the end by one frame but never closer.
        XCTAssertNil(moved(.start, to: 8))
        XCTAssertNil(moved(.start, to: 8 - frame / 2))
        XCTAssertEqual(moved(.start, to: 8 - frame)?.duration ?? 0, frame, accuracy: 1e-9)
        XCTAssertNil(moved(.end, to: 2))
        XCTAssertNil(moved(.end, to: 2 + frame / 2))
        XCTAssertEqual(moved(.end, to: 2 + frame)?.duration ?? 0, frame, accuracy: 1e-9)
    }

    func testMinimumLengthLargerThanTheFrameKeepsItsDistance() {
        let minimum = 1.5
        XCTAssertNil(moved(.start, to: 7, minimumLength: minimum))
        XCTAssertEqual(moved(.start, to: 6.5, minimumLength: minimum)?.start, 6.5)
        XCTAssertNil(moved(.end, to: 3, minimumLength: minimum))
        XCTAssertEqual(moved(.end, to: 3.5, minimumLength: minimum)?.end, 3.5)
    }

    func testEnablementMatchesTheMoveResult() {
        let probes: [Double] = [-1, 0, 1.999, 2, 3, 7.9, 8, 10, 12, 12.5, .nan, .infinity]
        for edge in [TrimBoundaryEdge.start, .end] {
            for time in probes {
                XCTAssertEqual(
                    range.canMoveBoundary(edge, to: time, duration: duration, minimumLength: frame),
                    moved(edge, to: time) != nil,
                    "\(edge) at \(time)")
            }
        }
    }

    func testNonFiniteTimesAndDegenerateSourcesAreRejected() {
        XCTAssertNil(moved(.start, to: .nan))
        XCTAssertNil(moved(.end, to: .infinity))
        XCTAssertNil(ClipRange(start: 0, end: 1).movingBoundary(.end, to: 0.5, duration: 0, minimumLength: frame))
        XCTAssertNil(moved(.start, to: 3, minimumLength: 13))
    }

    func testTheEditedRangeStillExportsTheExpectedKeptPassage() {
        // A single-range edit becomes two excluded segments around the kept one.
        let edited = try? XCTUnwrap(moved(.start, to: 3.5))
        let clip = SegmentedClip(duration: duration, keeping: edited)
        XCTAssertEqual(clip.keptRanges, [ClipRange(start: 3.5, end: 8)])
        XCTAssertEqual(clip.keptDuration, 4.5, accuracy: 1e-9)
        XCTAssertTrue(clip.hasCuts)
    }

    func testRepeatedMovesAreIdempotent() {
        let first = moved(.start, to: 4)
        let second = first.flatMap { $0.movingBoundary(.start, to: 4, duration: duration, minimumLength: frame) }
        XCTAssertNil(second)
        XCTAssertEqual(first?.start, 4)
    }

    func testBoundaryTitlesAreLocalized() {
        XCTAssertEqual(TrimBoundaryEdge.start.title, L10n.text("设为段首"))
        XCTAssertEqual(TrimBoundaryEdge.end.title, L10n.text("设为段尾"))
        XCTAssertEqual(TrimBoundaryEdge.start.actionLabel, L10n.text("把播放点设为段首"))
        XCTAssertEqual(TrimBoundaryEdge.end.actionLabel, L10n.text("把播放点设为段尾"))
    }
}
