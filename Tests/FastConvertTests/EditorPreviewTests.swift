import AppKit
import AVFoundation
import Darwin
import Foundation
import XCTest
@testable import FastConvert

final class EditorPreviewTests: XCTestCase {
    func testEditorProbeReadsDurationDimensionsAndFractionalFrameRate() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let response = directory.appendingPathComponent("synthetic probe response.json")
        let payload: [String: Any] = [
            "streams": [
                ["codec_type": "audio"],
                ["codec_type": "video", "width": 1920, "height": 1080, "r_frame_rate": "30000/1001"]
            ],
            "format": ["duration": "12.345"]
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        try data.write(to: response)
        let probe = try makeJSONProbe(in: directory)

        let result = await EditorMediaProbe.inspect(source: response, using: probe)
        let media = try XCTUnwrap(result)
        XCTAssertEqual(media.duration, 12.345, accuracy: 0.0001)
        XCTAssertEqual(media.width, 1920)
        XCTAssertEqual(media.height, 1080)
        XCTAssertEqual(media.frameRate, 30000.0 / 1001.0, accuracy: 0.000001)
        XCTAssertEqual(media.frameDuration, 1001.0 / 30000.0, accuracy: 0.000001)
    }

    func testEditorProbeRejectsMalformedAndUnusableMediaResponses() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("damaged input.json")
        let probe = try makeJSONProbe(in: directory)
        let invalidResponses = [
            "{truncated media response",
            #"{"streams":[],"format":{"duration":"2"}}"#,
            #"{"streams":[{"codec_type":"video","width":0,"height":1080}],"format":{"duration":"2"}}"#,
            #"{"streams":[{"codec_type":"video","width":1920,"height":1080}],"format":{"duration":"nan"}}"#,
            #"{"streams":[{"codec_type":"video","width":1920,"height":1080}],"format":{"duration":"1e300"}}"#,
            #"{"streams":[{"codec_type":"video","width":1920,"height":1080,"tags":{"rotate":"invalid"}}],"format":{"duration":"2"}}"#
        ]
        for response in invalidResponses {
            try response.write(to: source, atomically: true, encoding: .utf8)
            let media = await EditorMediaProbe.inspect(source: source, using: probe)
            XCTAssertNil(media, "Malformed or unusable probe data must not create an editor timeline")
        }
    }

    func testEditorUsesTheSelectedKegOnlyToolInstallation() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fullTools = directory.appendingPathComponent("ffmpeg-full/bin", isDirectory: true)
        let otherTools = directory.appendingPathComponent("other/bin", isDirectory: true)
        for bin in [fullTools, otherTools] {
            try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        }
        // Deliberately provide no linked ffprobe at the ordinary search path.
        let ffmpeg = fullTools.appendingPathComponent("ffmpeg")
        try "#!/bin/sh\nexit 0\n".write(to: ffmpeg, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ffmpeg.path)
        let fixtureProbe = try makeJSONProbe(in: directory)
        try FileManager.default.copyItem(at: fixtureProbe, to: fullTools.appendingPathComponent("ffprobe"))
        let source = directory.appendingPathComponent("probe response.json")
        try #"{"streams":[{"codec_type":"video","width":640,"height":360,"r_frame_rate":"24/1"}],"format":{"duration":"4"}}"#
            .write(to: source, atomically: true, encoding: .utf8)

        let result = await EditorMediaProbe.inspect(source: source, toolDirectories: [fullTools, otherTools])
        let media = try XCTUnwrap(result, "A working ffmpeg-full installation must also support editing")
        XCTAssertEqual(media.width, 640)
        XCTAssertEqual(media.duration, 4)

        try FileManager.default.removeItem(at: fullTools.appendingPathComponent("ffprobe"))
        try FileManager.default.copyItem(at: fixtureProbe, to: otherTools.appendingPathComponent("ffprobe"))
        let mismatched = await EditorMediaProbe.inspect(source: source, toolDirectories: [fullTools, otherTools])
        XCTAssertNil(mismatched, "Editors must not mix a probe from a different installation")
    }

    func testEditorUsesMeasuredVFRFrameCadence() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("VFR response.json")
        let probe = try makeJSONProbe(in: directory)
        for (average, nominal, expected) in [("24000/1001", "90000/1", 24_000.0 / 1_001), ("0/0", "25/1", 25.0)] {
            let payload: [String: Any] = [
                "streams": [["codec_type": "video", "width": 640, "height": 360, "r_frame_rate": nominal, "avg_frame_rate": average]],
                "format": ["duration": "4"]
            ]
            try JSONSerialization.data(withJSONObject: payload).write(to: source)
            let result = await EditorMediaProbe.inspect(source: source, using: probe)
            let media = try XCTUnwrap(result)
            XCTAssertEqual(media.frameRate, expected, accuracy: 0.000001)
            XCTAssertEqual(media.frameDuration, 1 / expected, accuracy: 0.000001)
        }
    }

    func testEditorProbeUsesDisplayedCoordinatesAndPixelShape() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("rotated response.json")
        let payload = #"{"streams":[{"codec_type":"video","width":64,"height":64,"disposition":{"attached_pic":1}},{"codec_type":"video","width":320,"height":240,"sample_aspect_ratio":"4:3","side_data_list":[{"rotation":90}],"r_frame_rate":"12/1"}],"format":{"duration":"2"}}"#
        try payload.write(to: source, atomically: true, encoding: .utf8)
        let probe = try makeJSONProbe(in: directory)
        let result = await EditorMediaProbe.inspect(source: source, using: probe)
        let media = try XCTUnwrap(result)
        XCTAssertEqual(media.width, 240)
        XCTAssertEqual(media.height, 320)
        XCTAssertEqual(media.pixelRatio, 0.75, accuracy: 0.0001)
        XCTAssertEqual(Double(media.width) / Double(media.height) * media.pixelRatio, 9.0 / 16, accuracy: 0.0001)
    }

    func testClosingEditorCancelsSilentProbeAndReapsItsProcess() async throws {
        guard FileManager.default.isExecutableFile(atPath: "/usr/bin/perl") else {
            throw XCTSkip("System Perl is required for the single-process cancellation fixture")
        }
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let pidFile = directory.appendingPathComponent("owned probe.pid")
        let probe = directory.appendingPathComponent("silent ffprobe")
        // A direct shebang interpreter is the owned process, with no shell or
        // descendants holding its pipes. Ignore TERM to exercise bounded KILL.
        let fixture = """
        #!/usr/bin/perl
        $SIG{TERM} = 'IGNORE';
        open(my $pid, '>', $ARGV[-1]) or die "cannot create pid marker";
        print $pid "$$";
        close($pid);
        while (1) { select(undef, undef, undef, 1); }
        """
        try fixture.write(to: probe, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: probe.path)

        let inspection = Task { await EditorMediaProbe.inspect(source: pidFile, using: probe) }
        let launchDeadline = TestDeadline(seconds: 2)
        var processID: Int32?
        while launchDeadline.hasTimeRemaining {
            if let text = try? String(contentsOf: pidFile, encoding: .utf8), let pid = Int32(text), pid > 1 {
                processID = pid
                break
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        guard let processID else {
            inspection.cancel()
            _ = await inspection.value
            return XCTFail("The silent probe must actually launch before testing cancellation")
        }
        defer {
            if Darwin.kill(processID, 0) == 0 { _ = Darwin.kill(processID, SIGKILL) }
        }
        XCTAssertEqual(Darwin.kill(processID, 0), 0, "The probe must still be running when the editor closes")
        let started = ProcessInfo.processInfo.systemUptime
        inspection.cancel()
        let media = await inspection.value

        XCTAssertNil(media)
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - started, 2, "Cancellation must not wait for the five-second editor-probe timeout")
        errno = 0
        let processStatus = Darwin.kill(processID, 0)
        let processError = errno
        XCTAssertEqual(processStatus, -1, "A cancelled editor must not leave its probe alive")
        XCTAssertEqual(processError, ESRCH, "The owned child should have exited and been reaped before inspection returns")
    }

    func testSegmentTimeEntryAcceptsSecondsAndTimecodesWithinTheSource() {
        let usable: [(String, Double)] = [("1.25", 1.25), ("01:02,5", 62.5), ("01:02:03.004", 3723.004), ("0", 0)]
        for (input, expected) in usable {
            XCTAssertEqual(parseSegmentTime(input, duration: 4000) ?? -1, expected, accuracy: 0.0001)
        }
        for input in ["", "1::2", "2:60", "1.5:03", "-1", "inf", "9e1", "4001"] {
            XCTAssertNil(parseSegmentTime(input, duration: 4000), input)
        }
    }

    @MainActor func testNativeSegmentPreviewJoinsKeptFramesWithoutAFileExport() async throws {
        let override = ProcessInfo.processInfo.environment["MP4FLOW_TEST_FFMPEG"].map { URL(fileURLWithPath: $0) }
        guard let ffmpeg = override ?? DependencyToolResolver.resolve().ffmpeg else {
            throw XCTSkip("FFmpeg is required for the synthetic segment preview")
        }
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("preview strips.mp4")
        let video = "color=red:s=160x96:r=25:d=1[r];color=white:s=160x96:r=25:d=1[w];color=blue:s=160x96:r=25:d=1[b];[r][w][b]concat=n=3:v=1:a=0"
        let runner = FFmpegProcessRunner(executable: ffmpeg, arguments: ["-v", "error", "-f", "lavfi", "-i", video,
                                                                        "-c:v", "libx264", "-pix_fmt", "yuv420p", source.path])
        let generated = await runner.run()
        XCTAssertTrue(generated.succeeded, generated.standardError)
        let item = try await SegmentPreview.makeItem(source: source, ranges: [
            ClipRange(start: 0.24, end: 0.84), ClipRange(start: 2.16, end: 2.84)
        ])
        let duration = try await item.asset.load(.duration)
        XCTAssertEqual(duration.seconds, 1.28, accuracy: 0.001)
        let generator = AVAssetImageGenerator(asset: item.asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        for (seconds, isRed) in [(0.0, true), (0.6, false)] {
            let frame = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 60_000))
            let bitmap = NSBitmapImageRep(cgImage: frame.image)
            let color = try XCTUnwrap(bitmap.colorAt(x: 10, y: 10)?.usingColorSpace(.deviceRGB))
            XCTAssertGreaterThan(isRed ? color.redComponent : color.blueComponent, 0.75)
            XCTAssertLessThan(isRed ? color.blueComponent : color.redComponent, 0.2)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), [source.lastPathComponent])
    }

    func testDefaultBuildIncludesSharedPlayerKit() {
#if !canImport(ClipGlanceKit) && !canImport(NextFramePlayerKit)
        XCTAssertEqual(ProcessInfo.processInfo.environment["MP4FLOW_DISABLE_NEXTFRAMEPLAYER"], "1",
                       "Default Swift and CI builds must link the real playback Kit")
#endif
    }

    @MainActor func testWheelScrubPreservesSourcePositionInKeptPreviewAndSettlesPrecisely() async throws {
        let override = ProcessInfo.processInfo.environment["MP4FLOW_TEST_FFMPEG"].map { URL(fileURLWithPath: $0) }
        guard let ffmpeg = override ?? DependencyToolResolver.resolve().ffmpeg else {
            throw XCTSkip("FFmpeg is required for the synthetic wheel seek fixture")
        }
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("wheel trim.mp4")
        let runner = FFmpegProcessRunner(executable: ffmpeg, arguments: ["-v", "error", "-f", "lavfi",
            "-i", "testsrc2=s=160x96:r=25:d=4", "-c:v", "libx264", "-pix_fmt", "yuv420p", source.path])
        let generated = await runner.run()
        XCTAssertTrue(generated.succeeded, generated.standardError)
        guard await TrimPreviewMedia.canDecode(AVURLAsset(url: source), at: 0.4) else {
            throw XCTSkip("This test environment could not decode the native H.264 fixture")
        }
        let ffprobe = ffmpeg.deletingLastPathComponent().appendingPathComponent("ffprobe")
        let inspected = await EditorMediaProbe.inspect(source: source, using: ffprobe)
        let media = try XCTUnwrap(inspected)
        let playback = TrimPlayback()
        defer { playback.close() }
        playback.open(source: source, media: media, at: 0.4, ffmpeg: ffmpeg)
        try await waitForPreview(playback)
        XCTAssertFalse(playback.usesProxy)
        XCTAssertTrue(playback.canScrubWithWheel)
        playback.player.volume = 0.23
        playback.player.isMuted = true
#if canImport(ClipGlanceKit) || canImport(NextFramePlayerKit)
        XCTAssertTrue(playback.usesSharedPlayback)
        let sourcePlayer = playback.player
#endif

        playback.scrubByWheel(0.44)
        playback.scrubByWheel(0.12)
        playback.finishWheelScrub()
        try await waitForCurrentTime(playback, 0.96)
        XCTAssertEqual(playback.sourcePosition, 0.96, accuracy: 0.001)
        XCTAssertFalse(playback.isPlaying)

        playback.preview(.kept, ranges: [ClipRange(start: 0, end: 0.5), ClipRange(start: 2, end: 3.5)])
        try await waitForPreview(playback)
        XCTAssertEqual(playback.player.volume, 0.23, accuracy: 0.001)
        XCTAssertTrue(playback.player.isMuted)
#if canImport(ClipGlanceKit) || canImport(NextFramePlayerKit)
        XCTAssertFalse(playback.usesSharedPlayback)
        XCTAssertNil(sourcePlayer.currentItem, "Leaving the source must release the shared item")
#endif
        playback.scrubByWheel(0.72)
        XCTAssertFalse(playback.isPlaying)
        XCTAssertEqual(playback.sourcePosition, 0.96, accuracy: 0.001)
        playback.finishWheelScrub()
        XCTAssertTrue(playback.isPlaying)
        XCTAssertEqual(playback.preview, .kept)
        playback.returnToEditing()
        try await waitForCurrentTime(playback, 0.96)
        XCTAssertEqual(playback.sourcePosition, 0.96, accuracy: 0.001)
        XCTAssertEqual(playback.player.volume, 0.23, accuracy: 0.001)
        XCTAssertTrue(playback.player.isMuted)
#if canImport(ClipGlanceKit) || canImport(NextFramePlayerKit)
        XCTAssertTrue(playback.usesSharedPlayback)
#endif

        playback.scrubByWheel(0.2)
        playback.seek(to: 0.4)
        playback.finishWheelScrub()
        try await waitForCurrentTime(playback, 0.4)
        XCTAssertEqual(playback.sourcePosition, 0.4, accuracy: 0.001, "A newer explicit seek supersedes a wheel gesture")

        let item = try XCTUnwrap(playback.player.currentItem)
        let originalOutputs = Set(item.outputs.map(ObjectIdentifier.init))
        let forward = await playback.step(by: 5, from: 0.4)
        XCTAssertTrue(forward)
        XCTAssertEqual(playback.sourcePosition, 0.6, accuracy: 0.001)
        XCTAssertEqual(Set(item.outputs.map(ObjectIdentifier.init)), originalOutputs,
                       "A step must release its temporary video output")

        let borrowedOutput = AVPlayerItemVideoOutput(pixelBufferAttributes: nil)
        item.add(borrowedOutput)
        let backward = await playback.step(by: -5, from: nil)
        XCTAssertTrue(backward)
        XCTAssertEqual(playback.sourcePosition, 0.4, accuracy: 0.001)
        XCTAssertEqual(Set(item.outputs.map(ObjectIdentifier.init)), originalOutputs.union([ObjectIdentifier(borrowedOutput)]),
                       "A step must preserve an output owned by the caller")
        item.remove(borrowedOutput)

#if !canImport(ClipGlanceKit) && !canImport(NextFramePlayerKit)
        let pendingStep = Task { await playback.step(by: 5, from: 0.4) }
        let stepDeadline = TestDeadline(seconds: 2)
        while Set(item.outputs.map(ObjectIdentifier.init)) == originalOutputs, stepDeadline.hasTimeRemaining {
            try await Task.sleep(for: .milliseconds(1))
        }
        XCTAssertNotEqual(Set(item.outputs.map(ObjectIdentifier.init)), originalOutputs,
                          "The pending legacy step should own a temporary output")
        playback.seek(to: 0.2)
        let supersededStep = await pendingStep.value
        XCTAssertFalse(supersededStep)
        try await waitForCurrentTime(playback, 0.2)
        XCTAssertEqual(playback.sourcePosition, 0.2, accuracy: 0.001)
        XCTAssertEqual(Set(item.outputs.map(ObjectIdentifier.init)), originalOutputs,
                       "Superseding the step must release its temporary output")
#endif
    }

    @MainActor func testTrimPlaybackMakesNearbyVideoPreviewForUnsupportedSource() async throws {
        let override = ProcessInfo.processInfo.environment["MP4FLOW_TEST_FFMPEG"].map { URL(fileURLWithPath: $0) }
        guard let ffmpeg = override ?? DependencyToolResolver.resolve().ffmpeg else {
            throw XCTSkip("FFmpeg is required for the compatibility preview fixture")
        }
        let ffprobe = ffmpeg.deletingLastPathComponent().appendingPathComponent("ffprobe")
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("preview compatibility.mov")
        let video = "color=red:s=160x96:r=12:d=18[r];color=blue:s=160x96:r=12:d=6[b];[r][b]concat=n=2:v=1:a=0"
        let runner = FFmpegProcessRunner(executable: ffmpeg, arguments: ["-v", "error", "-f", "lavfi", "-i", video,
            "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000:duration=24", "-c:v", "ffv1", "-c:a", "aac", source.path])
        let result = await runner.run()
        XCTAssertTrue(result.succeeded, result.standardError)
        let asset = AVURLAsset(url: source)
        let decodesVideo = await TrimPreviewMedia.canDecode(asset, at: 20)
        if decodesVideo { throw XCTSkip("This system natively decodes the compatibility fixture") }

        let inspected = await EditorMediaProbe.inspect(source: source, using: ffprobe)
        let media = try XCTUnwrap(inspected)
        let playback = TrimPlayback()
        defer { playback.close() }
        playback.open(source: source, media: media, at: 20, ffmpeg: ffmpeg)
        try await waitForPreview(playback)
        XCTAssertTrue(playback.usesProxy)
#if canImport(ClipGlanceKit) || canImport(NextFramePlayerKit)
        XCTAssertFalse(playback.usesSharedPlayback, "Compatibility proxy time belongs to the host")
#endif
        XCTAssertEqual(playback.sourcePosition, 20, accuracy: 0.01)
        let item = try XCTUnwrap(playback.player.currentItem)
        let proxyDuration = try await item.asset.load(.duration).seconds
        XCTAssertLessThan(proxyDuration, 7, "Seeking late should render a nearby window")
        let audio = try await item.asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(audio.count, 1)
        try await assertPreviewFrame(item, isRed: false)

        playback.scrubByWheel(-9)
        playback.scrubByWheel(-7)
        try await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertFalse(playback.isLoading)
        XCTAssertTrue(playback.player.currentItem === item, "A wheel burst should not repeatedly build proxies")
        XCTAssertEqual(playback.sourcePosition, 4, accuracy: 0.01)
        playback.finishWheelScrub()
        try await waitForPreview(playback)
        XCTAssertEqual(playback.sourcePosition, 4, accuracy: 0.01)
        try await assertPreviewFrame(try XCTUnwrap(playback.player.currentItem), isRed: true)

        playback.preview(.segment(2), ranges: [ClipRange(start: 19, end: 20)])
        try await waitForPreview(playback)
        XCTAssertEqual(playback.preview, .segment(2))
        XCTAssertEqual(playback.duration, 1)
        try await assertPreviewFrame(try XCTUnwrap(playback.player.currentItem), isRed: false)
        // The short proxy can spend several seconds waiting for its first
        // decoded frame on a busy Intel runner. Wait for the actual end event,
        // using the same bounded preview deadline as the other media checks.
        let deadline = TestDeadline(seconds: 12)
        while playback.isPlaying, deadline.hasTimeRemaining { try await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertFalse(playback.isPlaying, "Individual preview must stop at the end of its segment")
        XCTAssertEqual(playback.position, 1, accuracy: 0.04)

        playback.returnToEditing(at: 18.5)
        playback.seek(to: 4)
        try await waitForPreview(playback)
        XCTAssertNil(playback.preview)
        XCTAssertEqual(playback.sourcePosition, 4, accuracy: 0.01)
        try await assertPreviewFrame(try XCTUnwrap(playback.player.currentItem), isRed: true)
        let temporary = try XCTUnwrap((playback.player.currentItem?.asset as? AVURLAsset)?.url)
        playback.close()
        XCTAssertFalse(FileManager.default.fileExists(atPath: temporary.path))
    }

    @MainActor func testTrimPlaybackRepresentativeFormatMatrix() async throws {
        let override = ProcessInfo.processInfo.environment["MP4FLOW_TEST_FFMPEG"].map { URL(fileURLWithPath: $0) }
        guard let ffmpeg = override ?? DependencyToolResolver.resolve().ffmpeg else {
            throw XCTSkip("FFmpeg is required for the synthetic format matrix")
        }
        let environment = ProcessInfo.processInfo.environment
        let frozenFixtures = environment["MP4FLOW_TRIM_FORMAT_FIXTURES"].map { URL(fileURLWithPath: $0) }
        let directory = try frozenFixtures ?? temporaryDirectory()
        let keepFixtures = environment["MP4FLOW_KEEP_TRIM_FORMAT_FIXTURES"] == "1"
        defer {
            if frozenFixtures == nil && !keepFixtures { try? FileManager.default.removeItem(at: directory) }
        }
        if frozenFixtures == nil && keepFixtures { print("TRIM_FORMAT_FIXTURES \(directory.path)") }
        let ffprobe = ffmpeg.deletingLastPathComponent().appendingPathComponent("ffprobe")
        let cases: [(name: String, video: [String], audio: String)] = [
            ("mp4-h264.mp4", ["-c:v", "libx264"], "aac"),
            ("mov-h264.mov", ["-c:v", "libx264"], "aac"),
            ("mp4-hevc.mp4", ["-c:v", "libx265", "-preset", "ultrafast", "-tag:v", "hvc1"], "aac"),
            ("mkv-h264.mkv", ["-c:v", "libx264"], "aac"),
            ("mkv-hevc.mkv", ["-c:v", "libx265", "-preset", "ultrafast"], "eac3"),
            ("mp4-av1.mp4", ["-c:v", "libsvtav1", "-preset", "12"], "aac"),
            ("mkv-av1.mkv", ["-c:v", "libsvtav1", "-preset", "12"], "aac"),
            ("webm-vp8.webm", ["-c:v", "libvpx", "-deadline", "realtime"], "libopus"),
            ("webm-vp9.webm", ["-c:v", "libvpx-vp9", "-deadline", "realtime"], "libopus"),
            ("avi-mjpeg.avi", ["-c:v", "mjpeg"], "libmp3lame"),
            ("avi-h264.avi", ["-c:v", "libx264", "-bf", "0"], "libmp3lame"),
            ("flv-h264.flv", ["-c:v", "libx264"], "aac"),
            ("flv-h263.flv", ["-c:v", "flv"], "libmp3lame"),
            ("ts-h264.ts", ["-c:v", "libx264"], "aac"),
            ("m2ts-h264.m2ts", ["-c:v", "libx264"], "aac"),
            ("mpg-mpeg2.mpg", ["-c:v", "mpeg2video"], "mp2"),
            ("ogv-vp8.ogv", ["-c:v", "libvpx", "-deadline", "realtime"], "libopus"),
            ("mov-ffv1.mov", ["-c:v", "ffv1"], "aac")
        ]
        let video = "color=red:s=176x144:r=25:d=2[r];color=blue:s=176x144:r=25:d=2[b];[r][b]concat=n=2:v=1:a=0"
        for entry in cases {
            let source = directory.appendingPathComponent(entry.name)
            if frozenFixtures == nil {
                let generator = FFmpegProcessRunner(executable: ffmpeg, arguments: ["-v", "error", "-nostdin",
                    "-f", "lavfi", "-i", video, "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=4"]
                    + entry.video + ["-pix_fmt", "yuv420p", "-c:a", entry.audio, "-strict", "experimental", source.path])
                let generated = await generator.run()
                guard generated.succeeded else {
                    XCTFail("\(entry.name): fixture creation failed: \(generated.standardError)")
                    continue
                }
            }
            let playback = TrimPlayback()
            defer { playback.close() }
            do {
                let original = try Data(contentsOf: source)
                let inspected = await EditorMediaProbe.inspect(source: source, using: ffprobe)
                let media = try XCTUnwrap(inspected, entry.name)
                playback.open(source: source, media: media, at: 0.5, ffmpeg: ffmpeg)
                try await waitForPreview(playback)
                XCTAssertEqual(playback.sourcePosition, 0.5, accuracy: 0.01, entry.name)
                try await assertPreviewFrame(try XCTUnwrap(playback.player.currentItem, entry.name), isRed: true, context: "\(entry.name) open")
                let route = playback.usesProxy ? "proxy" : "native"

                playback.togglePlayback()
                let playDeadline = TestDeadline(seconds: 6)
                while playback.player.currentTime().seconds < 0.7 && playDeadline.hasTimeRemaining {
                    try await Task.sleep(nanoseconds: 25_000_000)
                }
                XCTAssertGreaterThanOrEqual(playback.player.currentTime().seconds, 0.7, entry.name)
                XCTAssertTrue(playback.isPlaying, entry.name)
                playback.togglePlayback()
                XCTAssertFalse(playback.isPlaying, entry.name)

                playback.seek(to: 2.5)
                try await waitForPreview(playback)
                try await waitForCurrentTime(playback, 2.5)
                XCTAssertEqual(playback.sourcePosition, 2.5, accuracy: 0.01, entry.name)
                try await assertPreviewFrame(try XCTUnwrap(playback.player.currentItem, entry.name), isRed: false, context: "\(entry.name) seek")

                playback.preview(.segment(1), ranges: [ClipRange(start: 2.2, end: 3.5)])
                try await waitForPreview(playback)
                XCTAssertEqual(playback.duration, 1.3, accuracy: 0.01, entry.name)
                try await assertPreviewFrame(try XCTUnwrap(playback.player.currentItem, entry.name), isRed: false, context: "\(entry.name) segment")

                playback.returnToEditing(at: 0.5)
                try await waitForPreview(playback)
                XCTAssertNil(playback.preview, entry.name)
                XCTAssertEqual(playback.sourcePosition, 0.5, accuracy: 0.01, entry.name)
                try await assertPreviewFrame(try XCTUnwrap(playback.player.currentItem, entry.name), isRed: true, context: "\(entry.name) return")
                XCTAssertEqual(try Data(contentsOf: source), original, entry.name)
                print("TRIM_FORMAT \(entry.name) \(route) verified")
            } catch {
                XCTFail("\(entry.name): \(error)")
            }
        }
    }

    func testCompatibilityWindowsStayInsideEachRetainedInterval() throws {
        let ranges = [ClipRange(start: 20, end: 67), ClipRange(start: 130, end: 160)]
        let second = try XCTUnwrap(TrimPreviewWindow.around(47, in: ranges))
        XCTAssertEqual(second.source, ClipRange(start: 130, end: 148))
        XCTAssertEqual(second.offset, 47)
        let tail = try XCTUnwrap(TrimPreviewWindow.around(77, in: ranges))
        XCTAssertEqual(tail.source.end, 160)
        XCTAssertEqual(tail.end, 77, accuracy: 0.00001)
    }

    @MainActor private func waitForPreview(_ playback: TrimPlayback) async throws {
        let deadline = TestDeadline(seconds: 12)
        while playback.isLoading && deadline.hasTimeRemaining { try await Task.sleep(nanoseconds: 25_000_000) }
        XCTAssertFalse(playback.isLoading)
        XCTAssertFalse(playback.unavailable)
    }

    @MainActor private func waitForCurrentTime(_ playback: TrimPlayback, _ target: Double) async throws {
        let deadline = TestDeadline(seconds: 6)
        while deadline.hasTimeRemaining {
            if abs(playback.player.currentTime().seconds - target) <= 0.005 { break }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTAssertEqual(playback.player.currentTime().seconds, target, accuracy: 0.005)
    }

    @MainActor private func assertPreviewFrame(_ item: AVPlayerItem, isRed: Bool, context: String = "") async throws {
        let generator = AVAssetImageGenerator(asset: item.asset)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.16, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.16, preferredTimescale: 600)
        let frame = try await generator.image(at: item.currentTime())
        let bitmap = NSBitmapImageRep(cgImage: frame.image)
        let pixel = try XCTUnwrap(bitmap.colorAt(x: 10, y: 10)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(isRed ? pixel.redComponent : pixel.blueComponent, 0.75, context)
        XCTAssertLessThan(isRed ? pixel.blueComponent : pixel.redComponent, 0.2, context)
    }

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MP4Flow-EditorPreview-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func makeJSONProbe(in directory: URL) throws -> URL {
        let executable = directory.appendingPathComponent("JSON ffprobe")
        try "#!/bin/sh\nfor source in \"$@\"; do :; done\nexec /bin/cat \"$source\"\n".write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        return executable
    }
}
