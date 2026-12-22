import Foundation
import XCTest
@testable import FastConvert

/// Optional container-fact preservation. The default stays privacy-first, so
/// every assertion here starts from the stripped behaviour and only widens it.
final class MetadataExportTests: XCTestCase {
    func testDefaultRemovesContainerMetadataAndChapters() throws {
        let args = try arguments(ExportOptions())
        XCTAssertEqual(option("-map_metadata", in: args), "-1")
        XCTAssertEqual(option("-map_chapters", in: args), "-1")
        XCTAssertTrue(ExportOptions().isDefault, "Removing facts is still the default export")
    }

    func testKeepingFactsMapsThemFromTheSource() throws {
        let args = try arguments(ExportOptions(keepMetadata: true))
        XCTAssertEqual(option("-map_metadata", in: args), "0")
        XCTAssertEqual(option("-map_chapters", in: args), "0")
        XCTAssertFalse(ExportOptions(keepMetadata: true).isDefault, "An opt-in fact choice must mark the item as edited")
    }

    func testJoinedTimelineKeepsTagsButCannotKeepSourceChapters() throws {
        let ranges = [ClipRange(start: 0, end: 1), ClipRange(start: 2, end: 3)]
        let plan = try ExportPlan(options: ExportOptions(keepMetadata: true), info: info(), trim: nil, preset: .h264Hardware, canBurnSubtitles: false, joinedRanges: ranges)
        let args = FFmpegCommandBuilder.arguments(source: source, output: output, info: info(), preset: .h264Hardware, quality: .balanced, resolution: .original, trim: nil, rotation: nil, crop: nil, aspectRatio: nil, imageAdjustment: ImageAdjustment(), copyVideoAndEncodeAudio: false, preferHardwarePipeline: false, preferHardwareEncoder: false, exportPlan: plan)
        XCTAssertEqual(option("-map_metadata", in: args), "0")
        XCTAssertEqual(option("-map_chapters", in: args), "-1")
    }

    func testFactChoiceDoesNotForceReencoding() throws {
        // Mapping happens in the muxer, so a compatible source still remuxes.
        let plan = try ExportPlan(options: ExportOptions(keepMetadata: true), info: info(), trim: nil, preset: .remux, canBurnSubtitles: false)
        XCTAssertNil(plan.targetSize, "Preserving facts must not introduce a size budget")
        let args = FFmpegCommandBuilder.arguments(source: source, output: output, info: info(), preset: .remux, quality: .balanced, resolution: .original, trim: nil, rotation: nil, crop: nil, aspectRatio: nil, imageAdjustment: ImageAdjustment(), copyVideoAndEncodeAudio: false, preferHardwarePipeline: false, preferHardwareEncoder: false, exportPlan: plan)
        XCTAssertEqual(option("-c:v", in: args), "copy")
        XCTAssertEqual(option("-map_metadata", in: args), "0")
    }

    func testJournalsFromEarlierBuildsStillDecode() throws {
        // v1.6 stored four keys. A newer build must restore that queue instead
        // of moving the record aside as unreadable.
        let legacy = Data(#"{"audio":"selected","audioStreamIndex":2,"subtitles":"keep","subtitleStreamIndex":3}"#.utf8)
        let decoded = try JSONDecoder().decode(ExportOptions.self, from: legacy)
        XCTAssertEqual(decoded.audio, .selected)
        XCTAssertEqual(decoded.audioStreamIndex, 2)
        XCTAssertEqual(decoded.subtitles, .keep)
        XCTAssertEqual(decoded.subtitleStreamIndex, 3)
        XCTAssertNil(decoded.targetSizeMB)
        XCTAssertFalse(decoded.keepMetadata, "A missing key must fall back to the privacy-first default")
        let empty = try JSONDecoder().decode(ExportOptions.self, from: Data("{}".utf8))
        XCTAssertEqual(empty, ExportOptions())
        let roundTrip = try JSONDecoder().decode(ExportOptions.self, from: JSONEncoder().encode(ExportOptions(keepMetadata: true)))
        XCTAssertTrue(roundTrip.keepMetadata)
    }

    func testSummaryNamesTheOptIn() {
        XCTAssertEqual(ExportOptions(keepMetadata: true).summary, L10n.text("保留元数据与章节"))
        XCTAssertTrue(ExportOptions().summary.isEmpty)
    }

    private var source: URL { URL(fileURLWithPath: "/tmp/source.mp4") }
    private var output: URL { URL(fileURLWithPath: "/tmp/output.mp4") }

    private func arguments(_ options: ExportOptions) throws -> [String] {
        let plan = try ExportPlan(options: options, info: info(), trim: nil, preset: .h264Hardware, canBurnSubtitles: false)
        return FFmpegCommandBuilder.arguments(source: source, output: output, info: info(), preset: .h264Hardware, quality: .balanced, resolution: .original, trim: nil, rotation: nil, crop: nil, aspectRatio: nil, imageAdjustment: ImageAdjustment(), copyVideoAndEncodeAudio: false, preferHardwarePipeline: false, preferHardwareEncoder: false, exportPlan: plan)
    }
    private func option(_ name: String, in args: [String]) -> String? { args.firstIndex(of: name).map { args[$0 + 1] } }
    private func info(chapters: Int = 0) -> VideoInfo {
        var info = VideoInfo(duration: 4, videoRate: 400_000, audioRate: 128_000, width: 320, height: 240, hasVideo: true, videoCodec: "h264", audioCodec: "aac", frameRate: "25/1", pixelFormat: "yuv420p", audioSampleRate: "48000", audioChannels: 2, audioTrackCount: 1, subtitleTrackCount: 0, colorTransfer: nil, probeSucceeded: true)
        info.chapterCount = chapters
        return info
    }
}
