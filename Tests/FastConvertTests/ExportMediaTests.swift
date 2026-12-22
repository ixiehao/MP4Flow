import Foundation
import XCTest
@testable import FastConvert

@MainActor final class ExportMediaTests: XCTestCase {
    private var ffmpeg: URL {
        if let override = ProcessInfo.processInfo.environment["MP4FLOW_TEST_FFMPEG"] { return URL(fileURLWithPath: override) }
        return DependencyToolResolver.resolve().ffmpeg ?? URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")
    }
    private var ffprobe: URL { ffmpeg.deletingLastPathComponent().appendingPathComponent("ffprobe") }

    func testSelectedAudioAndTextSubtitleKeepVideoPacketsAndLanguages() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = try await fixture(directory)
        let before = try Data(contentsOf: source)
        let info = try await ConverterStore(ffmpegOverride: ffmpeg).exportInfo(for: source)
        XCTAssertEqual(info.audioTracks.map(\.language), ["eng", "jpn"])
        XCTAssertEqual(info.subtitleTracks.map(\.language), ["spa"])
        let selected = ExportOptions(audio: .selected, audioStreamIndex: info.audioTracks[1].index, subtitles: .keep, subtitleStreamIndex: info.subtitleTracks[0].index)
        let store = try await converted(source, options: selected)
        let output = try completedOutput(store)
        let result = try await store.exportInfo(for: output)
        XCTAssertEqual(result.audioTracks.map(\.language), ["jpn"])
        XCTAssertEqual(result.subtitleTracks.map(\.language), ["spa"])
        XCTAssertEqual(result.subtitleTracks.first?.codec, "mov_text")
        let originalVideo = try await packetHashes(source, stream: "v:0"), exportedVideo = try await packetHashes(output, stream: "v:0")
        let originalAudio = try await packetHashes(source, stream: "a:1"), exportedAudio = try await packetHashes(output, stream: "a:0")
        XCTAssertEqual(originalVideo, exportedVideo)
        XCTAssertEqual(originalAudio, exportedAudio)
        let subtitle = try await run(ffmpeg, ["-v", "error", "-i", output.path, "-map", "0:s:0", "-f", "srt", "-"])
        XCTAssertTrue(String(decoding: subtitle, as: UTF8.self).contains("Subtitle visible"))
        _ = try await run(ffmpeg, ["-v", "error", "-i", output.path, "-f", "null", "-"])
        XCTAssertEqual(try Data(contentsOf: source), before)
        XCTAssertEqual(store.items[0].outputFileSize, Int64(try Data(contentsOf: output).count))
        XCTAssertFalse(store.items[0].mediaHandling?.issues.contains { if case .subtitles = $0 { true } else { false } } ?? false)
    }

    func testAllAudioAndMuteActuallyProduceRequestedTracks() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = try await fixture(directory)
        XCTAssertEqual(ExportOptions().audio, .all)
        let defaultStore = try await converted(source, options: ExportOptions())
        let defaultInfo = try await defaultStore.exportInfo(for: completedOutput(defaultStore))
        XCTAssertEqual(defaultInfo.audioTracks.map(\.language), ["eng", "jpn"], "Defaults must retain every audio track")
        XCTAssertFalse(defaultStore.items[0].mediaHandling?.issues.contains { if case .extraAudio = $0 { true } else { false } } ?? false)
        for mode in [AudioSelection.all, .none] {
            let store = try await converted(source, options: ExportOptions(audio: mode))
            let output = try completedOutput(store)
            let info = try await store.exportInfo(for: output)
            XCTAssertEqual(info.audioTrackCount, mode == .all ? 2 : 0)
            XCTAssertEqual(info.subtitleTrackCount, 0)
            _ = try await run(ffmpeg, ["-v", "error", "-i", output.path, "-f", "null", "-"])
        }
    }

    func testIncompatibleSelectedAudioIsEncodedWithoutReencodingCompatibleVideo() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = try await fixture(directory, audioCodec: "ac3")
        let inspector = ConverterStore(ffmpegOverride: ffmpeg)
        let info = try await inspector.exportInfo(for: source)
        let store = try await converted(source, options: ExportOptions(audio: .selected, audioStreamIndex: info.audioTracks[1].index, subtitles: .keep, subtitleStreamIndex: info.subtitleTracks[0].index))
        let output = try completedOutput(store)
        let result = try await inspector.exportInfo(for: output)
        XCTAssertEqual(result.audioTracks.map(\.codec), ["aac"])
        XCTAssertEqual(result.audioTracks.map(\.language), ["jpn"])
        XCTAssertEqual(result.subtitleTracks.map(\.codec), ["mov_text"])
        let before = try await packetHashes(source, stream: "v:0"), after = try await packetHashes(output, stream: "v:0")
        XCTAssertEqual(before, after)
    }

    func testMixedAudioReencodesOnlyIncompatibleTrackAndPreservesDefaultSelection() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = try await fixture(directory)
        let mixed = directory.appendingPathComponent("mixed.mkv")
        _ = try await run(ffmpeg, ["-v", "error", "-i", original.path, "-map", "0", "-c", "copy", "-c:a:1", "ac3", "-disposition:a:0", "0", "-disposition:a:1", "default", mixed.path])
        let store = try await converted(mixed, options: ExportOptions())
        let output = try completedOutput(store)
        let info = try await store.exportInfo(for: output)
        XCTAssertEqual(info.audioTracks.map(\.codec), ["aac", "aac"])
        XCTAssertEqual(info.audioTracks.map(\.isDefault), [false, true])
        let before = try await packetHashes(mixed, stream: "a:0"), after = try await packetHashes(output, stream: "a:0")
        XCTAssertEqual(before, after, "A compatible AAC stream must not be recompressed just because another track is AC3")
    }

    func testTargetSizeBudgetWorksWithSoftwareAndHardwareAndTrimmedDuration() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("noise input.mkv")
        _ = try await run(ffmpeg, ["-v", "error", "-f", "lavfi", "-i", "testsrc2=s=640x360:r=30:d=10,noise=alls=30:allf=t+u", "-f", "lavfi", "-i", "sine=frequency=440:duration=10", "-c:v", "libx264", "-preset", "ultrafast", "-crf", "12", "-c:a", "aac", source.path])
        for preset in [ConversionPreset.h264Software, .h264Hardware] {
            let store = try await converted(source, options: ExportOptions(targetSizeMB: 1), preset: preset, trim: ClipRange(start: 1, end: 9))
            let output = try completedOutput(store)
            let count = try Data(contentsOf: output).count
            XCTAssertGreaterThan(count, 650_000, "A real bitrate budget must be used")
            XCTAssertLessThan(count, 1_400_000, "The target is approximate, not an exact byte promise")
            let info = try await store.exportInfo(for: output)
            XCTAssertEqual(try XCTUnwrap(info.duration), 8, accuracy: 0.15)
            XCTAssertEqual(info.audioTrackCount, 1)
            _ = try await run(ffmpeg, ["-v", "error", "-i", output.path, "-f", "null", "-"])
        }
    }

    func testMissingSelectionAndMissingRendererFailWithoutPublishing() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = try await fixture(directory)
        let inspector = ConverterStore(ffmpegOverride: ffmpeg)
        let info = try await inspector.exportInfo(for: source)
        var invalid = [ExportOptions(audio: .selected, audioStreamIndex: 999), ExportOptions(subtitles: .keep, subtitleStreamIndex: 999)]
        if !(await inspector.subtitleBurningAvailable()) {
            invalid.append(ExportOptions(subtitles: .burn, subtitleStreamIndex: info.subtitleTracks[0].index))
        }
        for options in invalid {
            let store = try await converted(source, options: options)
            guard case .failed = store.items[0].state else { return XCTFail("Invalid options must fail explicitly") }
            XCTAssertEqual(store.items[0].failure?.diagnostic, "export:invalid-options")
        }
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        XCTAssertFalse(files.contains { $0.pathExtension == "mp4" || $0.lastPathComponent.contains("partial") })
    }

    func testBurnedSubtitleRemainsVisibleAfterSeekAndSpecialFilenameEscaping() async throws {
        let inspector = ConverterStore(ffmpegOverride: ffmpeg)
        guard await inspector.subtitleBurningAvailable() else { throw XCTSkip("A libass-enabled FFmpeg is required for the positive burn test") }
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = try await fixture(directory, black: true)
        let info = try await inspector.exportInfo(for: source)
        let store = try await converted(source, options: ExportOptions(audio: .none, subtitles: .burn, subtitleStreamIndex: info.subtitleTracks[0].index), preset: .h264Software, trim: ClipRange(start: 1, end: 3))
        let output = try completedOutput(store)
        let outputInfo = try await store.exportInfo(for: output)
        XCTAssertEqual(outputInfo.subtitleTrackCount, 0)
        XCTAssertEqual(outputInfo.audioTrackCount, 0)
        XCTAssertEqual(try XCTUnwrap(outputInfo.duration), 2, accuracy: 0.15)
        let frame = try await run(ffmpeg, ["-v", "error", "-ss", "0.4", "-i", output.path, "-frames:v", "1", "-pix_fmt", "gray", "-f", "rawvideo", "-"])
        XCTAssertGreaterThan(frame.filter { $0 > 150 }.count, 60, "The cue must actually be burned into the video after input seeking")
        _ = try await run(ffmpeg, ["-v", "error", "-i", output.path, "-f", "null", "-"])
    }

    func testClearCompletedDuringAsyncSubtitlePreflightKeepsOneThroughFourJobs() async throws {
        let inspector = ConverterStore(ffmpegOverride: ffmpeg)
        guard await inspector.subtitleBurningAvailable() else { throw XCTSkip("Requires libass for the controlled capability-check regression") }
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = try await fixture(directory, black: true)
        let info = try await inspector.exportInfo(for: source)
        for remaining in 1...4 {
            let tools = directory.appendingPathComponent("tools-\(remaining)", isDirectory: true)
            try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
            let marker = tools.appendingPathComponent("checking")
            let wrapper = tools.appendingPathComponent("ffmpeg")
            func quote(_ text: String) -> String { "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'" }
            let script = "#!/bin/sh\nif [ \"$2\" = \"-filters\" ]; then\n  /usr/bin/touch \(quote(marker.path))\n  /bin/sleep 0.4\nfi\nexec \(quote(ffmpeg.path)) \"$@\"\n"
            try script.write(to: wrapper, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: wrapper.path)
            try FileManager.default.createSymbolicLink(at: tools.appendingPathComponent("ffprobe"), withDestinationURL: ffprobe)
            let store = ConverterStore(ffmpegOverride: wrapper)
            store.preset = .h264Software; store.outputDirectory = directory
            store.items = (0..<8).map { index in
                var item = ConversionItem(source: source)
                if index < 8 - remaining { item.state = .complete(directory.appendingPathComponent("previous-\(index).mp4")) }
                else { item.exportOptions = ExportOptions(audio: .none, subtitles: .burn, subtitleStreamIndex: info.subtitleTracks[0].index) }
                return item
            }
            let identities = store.items.suffix(remaining).map(\.id)
            store.start()
            var deadline = TestDeadline(seconds: 5)
            while !FileManager.default.fileExists(atPath: marker.path) && deadline.hasTimeRemaining { try await Task.sleep(nanoseconds: 10_000_000) }
            XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path))
            store.clearCompleted()
            XCTAssertEqual(store.items.map(\.id), identities)
            deadline = TestDeadline(seconds: 30)
            while store.isRunning && deadline.hasTimeRemaining { try await Task.sleep(nanoseconds: 25_000_000) }
            if store.isRunning {
                let states = store.items.map { "\($0.id): \($0.state), \(String(describing: $0.failure))" }.joined(separator: "; ")
                store.cancel(); XCTFail("Preflight cleanup test timed out (\(remaining) survivors): \(states)")
            }
            XCTAssertEqual(store.items.map(\.id), identities)
            XCTAssertTrue(store.items.allSatisfy { if case .complete = $0.state { true } else { false } }, "Every surviving job must finish after completed rows are removed")
        }
    }

    func testDisjointSegmentsExportInSourceOrderWithAZeroStartAndAlignedTracks() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("five scenes.mp4")
        let subtitle = directory.appendingPathComponent("segments.srt")
        try """
        1
        00:00:00,100 --> 00:00:00,700
        red

        2
        00:00:01,100 --> 00:00:01,800
        discarded

        3
        00:00:02,200 --> 00:00:02,700
        green

        4
        00:00:04,200 --> 00:00:04,800
        blue

        """.write(to: subtitle, atomically: true, encoding: .utf8)
        let colors = ["red", "white", "lime", "yellow", "blue"]
        let labeledVideo = colors.enumerated().map { "color=c=\($0.element):s=160x96:r=25:d=1[out\($0.offset)]" }
            .joined(separator: ";") + ";[out0][out1][out2][out3][out4]concat=n=5:v=1:a=0"
        let tone = "aevalsrc=0.12*sin(2*PI*if(lt(t\\,2)\\,330\\,if(lt(t\\,4)\\,550\\,770))*t):d=5:s=48000"
        _ = try await run(ffmpeg, ["-v", "error", "-f", "lavfi", "-i", labeledVideo,
            "-f", "lavfi", "-i", tone, "-f", "lavfi", "-i", "sine=frequency=440:duration=5",
            "-i", subtitle.path, "-map", "0:v", "-map", "1:a", "-map", "2:a", "-map", "3:s",
            "-c:v", "libx264", "-g", "125", "-sc_threshold", "0", "-bf", "3",
            "-c:a", "aac", "-c:s", "mov_text", "-metadata:s:a:0", "language=eng",
            "-metadata:s:a:1", "language=spa", source.path])

        let store = ConverterStore(ffmpegOverride: ffmpeg)
        store.preset = .h264Software
        store.outputDirectory = directory
        let info = try await store.exportInfo(for: source)
        let item = ConversionItem(source: source)
        store.items = [item]
        var selection = SegmentedClip(duration: 5)
        for time in [0.12, 0.92, 2.04, 2.84, 4.04, 4.84] {
            XCTAssertTrue(selection.split(at: time, minimumLength: 0.04))
        }
        for index in [0, 2, 4, 6] { selection.setKept(false, at: index) }
        store.scheduleSegments(item, selection: selection)
        store.setExportOptions(ExportOptions(subtitles: .keep, subtitleStreamIndex: info.subtitleTracks[0].index), for: item)
        let snapshot = try JSONDecoder().decode(QueueSnapshot.self, from: JSONEncoder().encode(QueueSnapshot(store: store)))
        XCTAssertEqual(snapshot.version, 2)
        let restored = try XCTUnwrap(try snapshot.restoredJobs().first)
        XCTAssertEqual(restored.segmentedClip, selection)
        XCTAssertFalse(restored.canMergeWithoutEdits)
        store.items = [restored]
        store.start()
        let deadline = TestDeadline(seconds: 45)
        while store.isRunning && deadline.hasTimeRemaining { try await Task.sleep(nanoseconds: 25_000_000) }
        if store.isRunning { store.cancel(); XCTFail("Segment export timed out") }

        let output = try completedOutput(store)
        let exported = try await store.exportInfo(for: output)
        XCTAssertEqual(exported.videoStartTime ?? -1, 0, accuracy: 0.002)
        XCTAssertEqual(exported.videoDuration ?? 0, 2.4, accuracy: 0.04)
        XCTAssertEqual(exported.videoFrameCount, 60)
        XCTAssertEqual(exported.audioTracks.map(\.language), ["eng", "spa"])
        for (time, channel) in [("0", 0), ("0.80", 1), ("1.60", 2)] {
            let rgb = try await run(ffmpeg, ["-v", "error", "-ss", time, "-i", output.path, "-map", "0:v",
                                              "-frames:v", "1", "-vf", "scale=1:1,format=rgb24", "-f", "rawvideo", "-"])
            XCTAssertEqual(rgb.count, 3)
            let component = try XCTUnwrap(rgb.dropFirst(channel).first)
            XCTAssertGreaterThan(component, 200)
            XCTAssertTrue(rgb.enumerated().allSatisfy { $0.offset == channel || $0.element < 30 })
        }
        for (time, hertz) in [("0.15", 330.0), ("0.95", 550.0), ("1.75", 770.0)] {
            let pcm = try await run(ffmpeg, ["-v", "error", "-ss", time, "-i", output.path, "-map", "0:a:0",
                                              "-t", "0.2", "-ac", "1", "-ar", "48000", "-f", "s16le", "-"])
            let samples: [Int16] = pcm.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
            XCTAssertGreaterThan(samples.count, 9000)
            let crossings = zip(samples, samples.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
            XCTAssertEqual(Double(crossings) * 48_000 / Double(samples.count), hertz, accuracy: 10)
        }
        let subtitleOutput = try await run(ffmpeg, ["-v", "error", "-i", output.path, "-map", "0:s:0", "-f", "srt", "-"])
        let cues = String(decoding: subtitleOutput, as: UTF8.self)
        XCTAssertTrue(cues.contains("00:00:00,000 --> 00:00:00,580\nred"))
        XCTAssertTrue(cues.contains("00:00:00,960 --> 00:00:01,460\ngreen"))
        XCTAssertTrue(cues.contains("00:00:01,760 --> 00:00:02,360\nblue"))
        XCTAssertFalse(cues.contains("discarded"))
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: directory.path).contains { $0.hasSuffix(".partial.mp4") })
    }

    /// Container facts are a real user-visible difference, so verify them
    /// against the muxed output instead of the command line alone.
    func testMetadataAndChaptersAreKeptOnlyWhenRequested() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let base = try await fixture(directory)
        let tagged = directory.appendingPathComponent("tagged source.mkv")
        let facts = directory.appendingPathComponent("facts.txt")
        try """
        ;FFMETADATA1
        title=Archive copy
        artist=Studio name
        [CHAPTER]
        TIMEBASE=1/1000
        START=0
        END=2000
        title=Intro
        [CHAPTER]
        TIMEBASE=1/1000
        START=2000
        END=4000
        title=Ending
        """.write(to: facts, atomically: true, encoding: .utf8)
        _ = try await run(ffmpeg, ["-v", "error", "-i", base.path, "-i", facts.path, "-map", "0", "-map_metadata", "1", "-map_chapters", "1", "-c", "copy", "-y", tagged.path])
        let inspector = ConverterStore(ffmpegOverride: ffmpeg)
        let taggedInfo = try await inspector.exportInfo(for: tagged)
        XCTAssertEqual(taggedInfo.chapterCount, 2, "The fixture must carry real chapter marks")

        let sourcePackets = try await packetHashes(tagged, stream: "v:0")
        let stripped = try await converted(tagged, options: ExportOptions())
        let strippedOutput = try completedOutput(stripped)
        let strippedFacts = try await probeFacts(strippedOutput)
        XCTAssertNil(strippedFacts.title, "The default stays privacy-first")
        XCTAssertEqual(strippedFacts.chapters, 0)
        XCTAssertEqual(stripped.items[0].mediaHandling?.information, [L10n.format("未保留 %d 个分段书签（章节），不影响视频播放。", 2)])

        let kept = try await converted(tagged, options: ExportOptions(keepMetadata: true))
        let keptOutput = try completedOutput(kept)
        let keptFacts = try await probeFacts(keptOutput)
        XCTAssertEqual(keptFacts.title, "Archive copy")
        XCTAssertEqual(keptFacts.artist, "Studio name")
        XCTAssertEqual(keptFacts.chapterTitles, ["Intro", "Ending"])
        XCTAssertTrue(kept.items[0].mediaHandling?.issues.contains { if case .chapters = $0 { true } else { false } } == false)
        // Facts are mapped in the muxer, so a compatible stream still copies.
        let strippedPackets = try await packetHashes(strippedOutput, stream: "v:0")
        let keptPackets = try await packetHashes(keptOutput, stream: "v:0")
        XCTAssertEqual(strippedPackets, sourcePackets)
        XCTAssertEqual(keptPackets, sourcePackets)

        let trimmed = try await converted(tagged, options: ExportOptions(keepMetadata: true), trim: ClipRange(start: 0.5, end: 2.5))
        let trimmedOutput = try completedOutput(trimmed)
        let trimmedFacts = try await probeFacts(trimmedOutput)
        XCTAssertEqual(trimmedFacts.title, "Archive copy")
        XCTAssertFalse(trimmedFacts.chapterTitles.isEmpty, "A trimmed export keeps the marks that fall inside the result")
        let trimmedInfo = try await inspector.exportInfo(for: trimmedOutput)
        XCTAssertEqual(try XCTUnwrap(trimmedInfo.duration), 2, accuracy: 0.2)
    }

    private func probeFacts(_ url: URL) async throws -> (title: String?, artist: String?, chapters: Int, chapterTitles: [String]) {
        let data = try await run(ffprobe, ["-v", "error", "-show_entries", "format_tags=title,artist:chapters", "-of", "json", url.path])
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let tags = (object["format"] as? [String: Any])?["tags"] as? [String: Any] ?? [:]
        let chapters = object["chapters"] as? [[String: Any]] ?? []
        return (
            tags["title"] as? String,
            tags["artist"] as? String,
            chapters.count,
            chapters.compactMap { ($0["tags"] as? [String: Any])?["title"] as? String }
        )
    }

    private func fixture(_ directory: URL, black: Bool = false, audioCodec: String = "aac") async throws -> URL {
        let subtitle = directory.appendingPathComponent("captions.srt")
        try "1\n00:00:00,500 --> 00:00:03,500\nSubtitle visible\n\n".write(to: subtitle, atomically: true, encoding: .utf8)
        let source = directory.appendingPathComponent("选片 [v1], it's:a\\b.mkv")
        _ = try await run(ffmpeg, ["-v", "error", "-f", "lavfi", "-i", black ? "color=c=black:s=640x360:r=25:d=4" : "testsrc2=s=320x240:r=25:d=4", "-f", "lavfi", "-i", "sine=frequency=440:duration=4", "-f", "lavfi", "-i", "sine=frequency=880:duration=4", "-i", subtitle.path, "-map", "0:v", "-map", "1:a", "-map", "2:a", "-map", "3:s", "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p", "-c:a", audioCodec, "-c:s", "srt", "-metadata:s:a:0", "language=eng", "-metadata:s:a:1", "language=jpn", "-metadata:s:s:0", "language=spa", "-y", source.path])
        return source
    }

    private func converted(_ source: URL, options: ExportOptions, preset: ConversionPreset = .smartMP4, trim: ClipRange? = nil) async throws -> ConverterStore {
        let store = ConverterStore(ffmpegOverride: ffmpeg)
        store.preset = preset; store.outputDirectory = source.deletingLastPathComponent()
        var item = ConversionItem(source: source); item.exportOptions = options; item.trimRange = trim
        store.items = [item]; store.start()
        let deadline = TestDeadline(seconds: 60)
        while store.isRunning && deadline.hasTimeRemaining { try await Task.sleep(nanoseconds: 50_000_000) }
        if store.isRunning { store.cancel(); XCTFail("Queue timed out") }
        return store
    }
    private func completedOutput(_ store: ConverterStore) throws -> URL {
        guard case .complete(let url) = store.items[0].state else {
            XCTFail("Export failed: \(store.items[0].state); \(String(describing: store.items[0].failure))")
            throw TestError.failed
        }
        return url
    }
    private func packetHashes(_ source: URL, stream: String) async throws -> [String] {
        let data = try await run(ffprobe, ["-v", "error", "-select_streams", stream, "-show_packets", "-show_data_hash", "sha256", "-show_entries", "packet=data_hash", "-of", "json", source.path])
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let packets = try XCTUnwrap(object["packets"] as? [[String: Any]])
        // MP4 adds AAC skip-sample side data; compare encoded payloads only.
        return try packets.map { try XCTUnwrap($0["data_hash"] as? String) }
    }
    private func run(_ executable: URL, _ args: [String]) async throws -> Data {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else { throw XCTSkip("FFmpeg/ffprobe are required") }
        let runner = FFmpegProcessRunner(executable: executable, arguments: args, configuration: .init(inactivityTimeout: 60, maximumOutputBytes: 2_000_000))
        let result = await runner.run()
        guard result.succeeded else { XCTFail("Media command failed: \(result.standardError)"); throw TestError.failed }
        return result.standardOutput
    }
    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MP4Flow-export-media-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
    private enum TestError: Error { case failed }
}
