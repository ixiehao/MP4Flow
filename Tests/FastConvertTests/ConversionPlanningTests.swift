import AVFoundation
import Foundation
import UniformTypeIdentifiers
import XCTest
@testable import FastConvert

final class ConversionPlanningTests: XCTestCase {
    func testResizeUsesDisplayedOrientationAndCropDimensions() {
        var info = fixtureInfo()
        info.displayGeometry = VideoGeometry.displayed(width: 1280, height: 720, sampleAspectRatio: "1:1", rotation: 90)
        XCTAssertEqual(info.displayGeometry?.width, 720)
        XCTAssertEqual(info.displayGeometry?.height, 1280)
        XCTAssertTrue(OutputResolution.p720.requiresReencode(sourceHeight: info.displayGeometry?.height), "Encoded height 720 is not a no-op for a portrait display matrix")
        XCTAssertEqual(info.geometry(crop: CropRect(x: 0, y: 0, width: 600, height: 400), rotation: .clockwise)?.height, 600)
        XCTAssertNil(VideoGeometry.displayed(width: 1280, height: 720, sampleAspectRatio: "1:1", rotation: 45))
        XCTAssertEqual(VideoGeometry.displayed(width: 1280, height: 720, sampleAspectRatio: "4:3", rotation: nil)?.canSkipUnchangedSize, false)
        XCTAssertEqual(VideoGeometry.displayed(width: 1279, height: 720, sampleAspectRatio: "1:1", rotation: nil)?.canSkipUnchangedSize, false)
        XCTAssertNil(OutputResolution.p720.filter(sourceHeight: 720, quality: .balanced, useVideoToolbox: true, canSkipUnchangedSize: true))
        XCTAssertNotNil(OutputResolution.p720.filter(sourceHeight: 720, quality: .balanced, useVideoToolbox: true, canSkipUnchangedSize: false))
    }

    func testEncodingClockRequiresPositiveBoundedRational() {
        var info = fixtureInfo()
        info.timeBase = "1/90000"
        XCTAssertEqual(info.encodingTimeBase, "1/90000")
        for invalid in ["", "N/A", "1/0", "0/90000", "-1/30", "1/999999999999", "1/30/2", "demux"] {
            info.timeBase = invalid
            XCTAssertNil(info.encodingTimeBase, invalid)
        }
    }

    @MainActor
    func testFirstExportSurvivesMissingDependenciesAndFailedInstallation() async throws {
        try await exerciseFirstExportAfterSetup(preferFull: false)
    }

    @MainActor
    func testFirstExportWithFullFormulaSurvivesFailedInstallation() async throws {
        try await exerciseFirstExportAfterSetup(preferFull: true)
    }

    @MainActor
    private func exerciseFirstExportAfterSetup(preferFull: Bool) async throws {
        let formula = preferFull ? "ffmpeg-full" : "ffmpeg"
        let tools = try mediaTools()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let bin = directory.appendingPathComponent("bin", isDirectory: true)
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let ffmpeg = bin.appendingPathComponent("ffmpeg")
        let brew = bin.appendingPathComponent("brew")
        let source = directory.appendingPathComponent("first.mov")
        let clip = directory.appendingPathComponent("edit.mov")
        try run(tools.ffmpeg, ["-v", "error", "-f", "lavfi", "-i", "testsrc2=size=160x96:rate=12:duration=2", "-c:v", "libx264", "-preset", "ultrafast", source.path])
        try FileManager.default.copyItem(at: source, to: clip)

        let store = ConverterStore(ffmpegOverride: ffmpeg)
        let monitor = DependencyHealthMonitor(toolDirectories: [bin], brewCandidates: [brew])
        monitor.prefersFullFormula = preferFull
        func waitForHealth() async throws {
            let deadline = TestDeadline(seconds: 15)
            while (monitor.isInstalling || monitor.isChecking) && deadline.hasTimeRemaining {
                try await Task.sleep(for: .milliseconds(25))
            }
            XCTAssertFalse(monitor.isInstalling || monitor.isChecking)
        }
        func add(_ url: URL, count: Int) async throws {
            let provider = NSItemProvider()
            provider.registerDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier, visibility: .all) { completion in
                completion(url.dataRepresentation, nil)
                return nil
            }
            XCTAssertTrue(store.acceptDrop([provider]))
            let deadline = TestDeadline(seconds: 5)
            while store.items.count < count && deadline.hasTimeRemaining {
                try await Task.sleep(for: .milliseconds(25))
            }
            XCTAssertEqual(store.items.count, count)
        }

        monitor.refresh(outputDirectory: nil, sourceDirectories: [], forceToolCheck: true)
        try await add(source, count: 1)
        try await waitForHealth()
        XCTAssertFalse(monitor.canContinueConversion)
        XCTAssertFalse(store.start())
        XCTAssertTrue(store.showFFmpegSetup)
        let firstID = try XCTUnwrap(store.items.first?.id)

        monitor.install()
        try await waitForHealth()
        XCTAssertEqual(monitor.installOutcome, .homebrewMissing)
        XCTAssertFalse(monitor.canContinueConversion)
        XCTAssertEqual(store.items.map(\.id), [firstID])

        // Returning after a manual Homebrew installation also clears the
        // previous failure and does not start the queue on its own.
        let ffprobe = bin.appendingPathComponent("ffprobe")
        try FileManager.default.createSymbolicLink(at: ffmpeg, withDestinationURL: tools.ffmpeg)
        try FileManager.default.createSymbolicLink(at: ffprobe, withDestinationURL: tools.ffprobe)
        monitor.refresh(outputDirectory: nil, sourceDirectories: [directory], forceToolCheck: true)
        try await waitForHealth()
        XCTAssertTrue(monitor.canContinueConversion)
        XCTAssertTrue(monitor.hasVerifiedTools)
        XCTAssertNil(monitor.installOutcome)
        XCTAssertFalse(store.isRunning)
        monitor.refresh(outputDirectory: directory, sourceDirectories: [source])
        XCTAssertTrue(monitor.hasVerifiedTools, "Changing the output folder must not invalidate verified tools")
        try await waitForHealth()
        try FileManager.default.removeItem(at: ffmpeg)
        try FileManager.default.removeItem(at: ffprobe)
        monitor.refresh(outputDirectory: nil, sourceDirectories: [source], forceToolCheck: true)
        XCTAssertFalse(monitor.hasVerifiedTools, "A forced tool check must immediately invalidate the previous successful report")
        try await waitForHealth()
        XCTAssertFalse(monitor.canContinueConversion)

        // Exercise the production process runner with an isolated Brew fixture.
        // The second run links the real FFmpeg binaries already on this test Mac.
        let script = """
        #!/bin/sh
        bin="$(/usr/bin/dirname "$0")"
        case "$*" in
          'list --versions \(formula)') exit 1 ;;
          'install \(formula)')
            if [ ! -e "$bin/attempted" ]; then
              /usr/bin/touch "$bin/attempted"
              echo "Simulated download failure" >&2
              exit 1
            fi
            /bin/sleep 1
            /bin/ln -s "$(/bin/cat "$bin/ffmpeg-source")" "$bin/ffmpeg" || exit 1
            /bin/ln -s "$(/bin/cat "$bin/ffprobe-source")" "$bin/ffprobe" || exit 1 ;;
          *) exit 37 ;;
        esac
        """
        try script.write(to: brew, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: brew.path)
        try Data(tools.ffmpeg.path.utf8).write(to: bin.appendingPathComponent("ffmpeg-source"))
        try Data(tools.ffprobe.path.utf8).write(to: bin.appendingPathComponent("ffprobe-source"))
        let failureStart = Date()
        monitor.install()
        try await waitForHealth()
        XCTAssertEqual(monitor.installOutcome, .failed("Simulated download failure"))
        XCTAssertEqual(monitor.prefersFullFormula, preferFull, "Retry must retain the user's formula selection")
        XCTAssertFalse(monitor.canContinueConversion)
        XCTAssertEqual(store.items.map(\.id), [firstID])
        print("First export simulated failure and recheck: \(Date().timeIntervalSince(failureStart))s")

        let retryStart = Date()
        monitor.install()
        monitor.install()
        XCTAssertTrue(monitor.isInstalling)
        try await add(clip, count: 2)
        store.quality = .high
        store.outputDirectory = directory
        let edit = try XCTUnwrap(store.items.last)
        store.scheduleTrim(edit, start: 0.5, end: 1.5)
        store.setExportOptions(ExportOptions(audio: .none), for: edit)
        monitor.refresh(outputDirectory: directory, sourceDirectories: [directory], forceToolCheck: true)
        try await waitForHealth()
        XCTAssertEqual(monitor.installOutcome, .installed)
        XCTAssertTrue(monitor.canContinueConversion)
        XCTAssertFalse(store.isRunning)
        XCTAssertEqual(store.items.map(\.id), [firstID, edit.id])
        XCTAssertEqual(store.quality, .high)
        XCTAssertEqual(store.outputDirectory, directory)
        XCTAssertEqual(store.items.last?.trimRange, ClipRange(start: 0.5, end: 1.5))
        XCTAssertEqual(store.items.last?.exportOptions.audio, AudioSelection.none)
        print("First export simulated retry and real tool recheck: \(Date().timeIntervalSince(retryStart))s")

        store.showFFmpegSetup = false
        let exportStart = Date()
        XCTAssertTrue(store.start())
        let output = try await completedOutput(store)
        print("First export batch: \(Date().timeIntervalSince(exportStart))s")
        XCTAssertEqual(try copiedVideoHash(output, ffmpeg: tools.ffmpeg), try copiedVideoHash(source, ffmpeg: tools.ffmpeg))
        try await Self.assertNativeFrameAtZero(output)
        guard case .complete(let trimmed) = try XCTUnwrap(store.items.last).state else {
            return XCTFail("Edited clip failed to export")
        }
        let frames = try frameTimes(trimmed, ffprobe: tools.ffprobe)
        XCTAssertEqual(frames.count, 12)
        XCTAssertEqual(try XCTUnwrap(frames.first), 0, accuracy: 0.000001)
        try await Self.assertNativeFrameAtZero(trimmed)
        try run(tools.ffmpeg, ["-v", "error", "-i", trimmed.path, "-f", "null", "-"])
    }

    @MainActor
    func testSameSizeSmartConversionCopiesVideoButExplicitSoftwareStillEncodes() async throws {
        let tools = try mediaTools()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("720p.mp4")
        try run(tools.ffmpeg, ["-v", "error", "-f", "lavfi", "-i", "testsrc2=size=160x720:rate=6:duration=1", "-c:v", "libx264", "-preset", "ultrafast", "-crf", "30", source.path])
        let sourceHash = try copiedVideoHash(source, ffmpeg: tools.ffmpeg)

        let smart = ConverterStore(ffmpegOverride: tools.ffmpeg)
        smart.outputResolution = .p720
        smart.outputDirectory = directory
        smart.items = [ConversionItem(source: source)]
        smart.start()
        let copied = try await completedOutput(smart)
        XCTAssertEqual(try copiedVideoHash(copied, ffmpeg: tools.ffmpeg), sourceHash, "An unchanged smart resize must not spend time re-encoding")

        let software = ConverterStore(ffmpegOverride: tools.ffmpeg)
        software.preset = .h264Software
        software.outputResolution = .p720
        software.outputDirectory = directory
        software.items = [ConversionItem(source: source)]
        software.start()
        let encoded = try await completedOutput(software)
        XCTAssertNotEqual(try copiedVideoHash(encoded, ffmpeg: tools.ffmpeg), sourceHash, "An explicit software/quality choice must retain its encoding semantics")
    }

    @MainActor
    func testSmartConvertsOnlyIncompatibleAudioAndKeepsVideoBytes() async throws {
        let tools = try mediaTools()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("H264 and PCM.mov")
        try run(tools.ffmpeg, ["-v", "error", "-f", "lavfi", "-i", "testsrc2=size=160x720:rate=12:duration=1", "-f", "lavfi", "-i", "sine=frequency=660:sample_rate=48000:duration=1", "-c:v", "libx264", "-preset", "ultrafast", "-crf", "30", "-c:a", "pcm_s16le", "-shortest", source.path])
        let sourceHash = try copiedVideoHash(source, ffmpeg: tools.ffmpeg)

        let smart = ConverterStore(ffmpegOverride: tools.ffmpeg)
        smart.outputResolution = .p720
        smart.outputDirectory = directory
        smart.items = [ConversionItem(source: source)]
        smart.start()
        let output = try await completedOutput(smart)
        XCTAssertEqual(try copiedVideoHash(output, ffmpeg: tools.ffmpeg), sourceHash, "Non-AAC audio must not force compatible H.264 video through an encoder")
        let audio = try capture(tools.ffprobe, ["-v", "error", "-select_streams", "a:0", "-show_entries", "stream=codec_name", "-of", "csv=p=0", output.path])
        XCTAssertEqual(audio.trimmingCharacters(in: .whitespacesAndNewlines), "aac")
        let durationText = try capture(tools.ffprobe, ["-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", output.path])
        let duration = try XCTUnwrap(Double(durationText.trimmingCharacters(in: .whitespacesAndNewlines)))
        XCTAssertEqual(duration, 1, accuracy: 0.1)
        try run(tools.ffmpeg, ["-v", "error", "-i", output.path, "-map", "0:v:0", "-map", "0:a:0", "-f", "null", "-"])

        for (preset, resolution) in [(ConversionPreset.h264Software, OutputResolution.p720), (.smartMP4, .p480)] {
            let encoded = ConverterStore(ffmpegOverride: tools.ffmpeg)
            encoded.preset = preset
            encoded.outputResolution = resolution
            encoded.outputDirectory = directory
            encoded.items = [ConversionItem(source: source)]
            encoded.start()
            let encodedOutput = try await completedOutput(encoded)
            XCTAssertNotEqual(try copiedVideoHash(encodedOutput, ffmpeg: tools.ffmpeg), sourceHash, "Explicit encoding and actual resizing must still encode video")
        }
    }

    @MainActor
    func testVariableFrameRateTranscodePreservesEveryPresentationTimestamp() async throws {
        let tools = try mediaTools()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("variable timing.mp4")
        try run(tools.ffmpeg, ["-v", "error", "-f", "lavfi", "-i", "testsrc2=size=160x96:rate=30:duration=2", "-vf", "settb=1/90000,setpts=PTS+270*sin(N)", "-enc_time_base:v", "1/90000", "-c:v", "libx264", "-preset", "ultrafast", "-crf", "24", source.path])
        let sourceTimes = try frameTimes(source, ffprobe: tools.ffprobe)
        XCTAssertEqual(sourceTimes.count, 60)
        let intervals = zip(sourceTimes.dropFirst(), sourceTimes).map(-)
        XCTAssertGreaterThan((intervals.max() ?? 0) - (intervals.min() ?? 0), 0.003, "The fixture must actually have irregular timestamps")

        for preset in [ConversionPreset.h264Software, .h264Hardware] {
            let store = ConverterStore(ffmpegOverride: tools.ffmpeg)
            store.preset = preset
            store.outputDirectory = directory
            let item = ConversionItem(source: source)
            store.items = [item]
            if preset == .h264Hardware { store.scheduleRotation(item, rotation: .clockwise) }
            store.start()
            let output = try await completedOutput(store)
            let outputTimes = try frameTimes(output, ffprobe: tools.ffprobe)
            XCTAssertEqual(outputTimes.count, sourceTimes.count)
            for (sourceTime, outputTime) in zip(sourceTimes, outputTimes) {
                XCTAssertEqual(outputTime, sourceTime, accuracy: 0.000012, "A VFR frame must retain its original presentation time: \(preset)")
            }
            if preset == .h264Hardware {
                let dimensions = try capture(tools.ffprobe, ["-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height", "-of", "csv=p=0", output.path])
                XCTAssertEqual(dimensions.trimmingCharacters(in: .whitespacesAndNewlines), "96,160", "Rotation must preserve the source clock while swapping output dimensions")
            }
        }
    }

    @MainActor
    func testLateAccurateTrimMatchesReferenceFrameAndCopiedAudio() async throws {
        let tools = try mediaTools()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("late trim.mp4")
        try run(tools.ffmpeg, ["-v", "error", "-f", "lavfi", "-i", "testsrc2=size=192x128:rate=30:duration=8", "-f", "lavfi", "-i", "sine=frequency=660:sample_rate=48000:duration=8", "-c:v", "libx264", "-preset", "ultrafast", "-g", "90", "-crf", "24", "-c:a", "aac", "-shortest", source.path])

        let store = ConverterStore(ffmpegOverride: tools.ffmpeg)
        store.preset = .h264Software
        store.outputDirectory = directory
        let item = ConversionItem(source: source)
        store.items = [item]
        store.scheduleTrim(item, start: 6.123, end: 7.456)
        store.scheduleCrop(item, crop: CropRect(x: 0, y: 0, width: 192, height: 128))
        store.start()
        let output = try await completedOutput(store)
        let reference = directory.appendingPathComponent("reference.mp4")
        // Full-decode reference: select the exact source interval, keep its
        // clock, and hold its first selected image from the clip boundary.
        try run(tools.ffmpeg, ["-v", "error", "-i", source.path, "-vf", "trim=start=6.123:end=7.456,setpts=PTS-6.123/TB,crop=192:128:0:0,setpts=if(eq(N\\,0)\\,0\\,PTS)", "-enc_time_base:v", "1/15360", "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p", "-an", reference.path])
        let actualFrame = try capture(tools.ffmpeg, ["-v", "error", "-i", output.path, "-map", "0:v:0", "-frames:v", "1", "-f", "md5", "-"])
        let referenceFrame = try capture(tools.ffmpeg, ["-v", "error", "-i", reference.path, "-map", "0:v:0", "-frames:v", "1", "-f", "md5", "-"])
        XCTAssertEqual(actualFrame, referenceFrame, "Fast seeking must retain the first accurately selected video frame")
        let actualAudio = try capture(tools.ffmpeg, ["-v", "error", "-i", output.path, "-t", "1.1", "-vn", "-c:a", "pcm_s16le", "-f", "md5", "-"])
        let referenceAudio = try capture(tools.ffmpeg, ["-v", "error", "-ss", "6.123", "-i", source.path, "-t", "1.1", "-vn", "-c:a", "pcm_s16le", "-f", "md5", "-"])
        XCTAssertEqual(actualAudio, referenceAudio, "Copied AAC must discard pre-roll and remain aligned to the requested start")
        let outputTimes = try frameTimes(output, ffprobe: tools.ffprobe)
        let referenceTimes = try frameTimes(reference, ffprobe: tools.ffprobe)
        XCTAssertEqual(outputTimes.count, referenceTimes.count)
        XCTAssertEqual(try XCTUnwrap(outputTimes.first), 0, accuracy: 0.000001)
        for (actual, expected) in zip(outputTimes.dropFirst(), referenceTimes.dropFirst()) {
            XCTAssertEqual(actual, expected, accuracy: 0.00007, "Preview repair must not shift the rest of the video away from copied audio")
        }
        try await Self.assertNativeFrameAtZero(output)
    }

    @MainActor
    func testHardwareTrimPreviewWithCropRotationAndCopiedAudio() async throws {
        let tools = try mediaTools()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("60fps.mp4")
        try run(tools.ffmpeg, ["-v", "error", "-f", "lavfi", "-i", "testsrc2=size=192x128:rate=60:duration=3", "-f", "lavfi", "-i", "sine=frequency=660:sample_rate=48000:duration=3", "-c:v", "libx264", "-preset", "ultrafast", "-c:a", "aac", "-shortest", source.path])
        let silent = directory.appendingPathComponent("video-only.mp4")
        try run(tools.ffmpeg, ["-v", "error", "-i", source.path, "-an", "-c:v", "copy", silent.path])
        // Compare the copied AAC timeline, including its MP4 edit-list trim.
        // Decoding an input-side seek directly can use different AAC pre-roll.
        let referenceAudioFile = directory.appendingPathComponent("copied-audio.m4a")
        try run(tools.ffmpeg, ["-v", "error", "-ss", "1.123", "-i", source.path, "-t", "1.333", "-map", "0:a:0", "-c:a", "copy", referenceAudioFile.path])
        let referenceAudio = try capture(tools.ffmpeg, ["-v", "error", "-i", referenceAudioFile.path, "-t", "1.1", "-c:a", "pcm_s16le", "-f", "md5", "-"])
        let cases: [(ConversionPreset, Bool, URL)] = [(.h264Hardware, true, silent), (.h264Hardware, false, source), (.hevcHardware, true, source)]
        for (preset, crop, input) in cases {
            let store = ConverterStore(ffmpegOverride: tools.ffmpeg)
            store.preset = preset
            store.outputDirectory = directory
            let item = ConversionItem(source: input)
            store.items = [item]
            store.scheduleTrim(item, start: 1.123, end: 2.456)
            if crop { store.scheduleCrop(item, crop: CropRect(x: 0, y: 0, width: 160, height: 120)) }
            store.scheduleRotation(item, rotation: .clockwise)
            let info = await MediaInspector.inspect(at: input, using: tools.ffprobe)
            let originalTimes = try frameTimes(input, ffprobe: tools.ffprobe).filter { $0 >= 1.123 && $0 < 2.456 }
            store.start()
            let output = try await completedOutput(store)
            try await Self.assertNativeFrameAtZero(output)
            let times = try frameTimes(output, ffprobe: tools.ffprobe)
            XCTAssertEqual(times.count, originalTimes.count)
            for (actual, original) in zip(times.dropFirst(), originalTimes.dropFirst()) {
                XCTAssertEqual(actual, original - 1.123, accuracy: 0.0011, "Only the first video timestamp may change")
            }
            if info.audioCodec != nil {
                let audio = try capture(tools.ffmpeg, ["-v", "error", "-i", output.path, "-t", "1.1", "-vn", "-c:a", "pcm_s16le", "-f", "md5", "-"])
                XCTAssertEqual(audio, referenceAudio)
            }
        }
    }

    @MainActor
    func testTrimDoesNotRemoveAnIntentionalVideoDelay() async throws {
        let tools = try mediaTools()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("delayed video.mp4")
        try run(tools.ffmpeg, ["-v", "error", "-f", "lavfi", "-i", "testsrc2=size=160x96:rate=30:duration=2", "-f", "lavfi", "-i", "sine=sample_rate=48000:duration=3", "-vf", "setpts=PTS+0.8/TB", "-fps_mode", "passthrough", "-c:v", "libx264", "-preset", "ultrafast", "-c:a", "aac", source.path])
        let sourceStart = try XCTUnwrap(frameTimes(source, ffprobe: tools.ffprobe).first)
        XCTAssertGreaterThan(sourceStart, 0.7)
        let store = ConverterStore(ffmpegOverride: tools.ffmpeg)
        store.preset = .h264Software
        store.outputDirectory = directory
        let item = ConversionItem(source: source)
        store.items = [item]
        store.scheduleTrim(item, start: 0.123, end: 2.456)
        store.scheduleCrop(item, crop: CropRect(x: 0, y: 0, width: 160, height: 96))
        store.start()
        let output = try await completedOutput(store)
        XCTAssertEqual(try XCTUnwrap(frameTimes(output, ffprobe: tools.ffprobe).first), sourceStart - 0.123, accuracy: 0.002)
    }

    @MainActor
    func testVariableFrameRateTrimHasPreviewWithoutRetimingLaterFrames() async throws {
        let tools = try mediaTools()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("variable cut.mp4")
        try run(tools.ffmpeg, ["-v", "error", "-f", "lavfi", "-i", "testsrc2=size=160x96:rate=30:duration=2", "-vf", "settb=1/90000,setpts=PTS+270*sin(N)", "-enc_time_base:v", "1/90000", "-c:v", "libx264", "-preset", "ultrafast", source.path])
        let sourceTimes = try frameTimes(source, ffprobe: tools.ffprobe).filter { $0 >= 0.123 && $0 < 1.456 }
        let info = await MediaInspector.inspect(at: source, using: tools.ffprobe)
        XCTAssertNotNil(info.averageFrameRate, "The actual probe must include the measured frame rate used for the preview gap bound")
        let store = ConverterStore(ffmpegOverride: tools.ffmpeg)
        store.preset = .h264Software
        store.outputDirectory = directory
        let item = ConversionItem(source: source)
        store.items = [item]
        store.scheduleTrim(item, start: 0.123, end: 1.456)
        store.scheduleRotation(item, rotation: .clockwise)
        store.start()
        let output = try await completedOutput(store)
        let outputTimes = try frameTimes(output, ffprobe: tools.ffprobe)
        XCTAssertEqual(outputTimes.count, sourceTimes.count)
        for (actual, original) in zip(outputTimes.dropFirst(), sourceTimes.dropFirst()) {
            XCTAssertEqual(actual, original - 0.123, accuracy: 0.000025)
        }
        try await Self.assertNativeFrameAtZero(output)
    }

    @MainActor
    func testSegmentExportUsesTheFrameCoveringASeekInsideAVariableFrameRateHold() async throws {
        let tools = try mediaTools()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("variable segments.mp4")
        let video = "color=red:s=160x96:r=25:d=3[r];color=lime:s=160x96:r=25:d=3[g];color=blue:s=160x96:r=25:d=1[b];[r][g][b]concat=n=3:v=1:a=0"
        try run(tools.ffmpeg, ["-v", "error", "-f", "lavfi", "-i", video,
            "-vf", "select=eq(n\\,0)+eq(n\\,75)+eq(n\\,150)+gte(n\\,173)",
            "-c:v", "libx264", "-g", "120", "-bf", "0", "-fps_mode", "passthrough", source.path])
        let sourceTimes = try frameTimes(source, ffprobe: tools.ffprobe)
        XCTAssertEqual(Array(sourceTimes.prefix(3)), [0, 3, 6])

        let store = ConverterStore(ffmpegOverride: tools.ffmpeg)
        store.preset = .h264Software
        store.outputDirectory = directory
        let item = ConversionItem(source: source)
        store.items = [item]
        var segments = SegmentedClip(duration: 7)
        for time in [0.75, 2.25, 4.15, 5.35] {
            XCTAssertTrue(segments.split(at: time, minimumLength: 0.04))
        }
        for index in [0, 2, 4] { segments.setKept(false, at: index) }
        store.scheduleSegments(item, selection: segments)
        store.start()
        let output = try await completedOutput(store)
        let info = await MediaInspector.inspect(at: output, using: tools.ffprobe)
        XCTAssertEqual(info.videoFrameCount, 68)
        XCTAssertEqual(info.videoDuration ?? 0, 2.7, accuracy: 0.04)
        XCTAssertEqual(info.audioTrackCount, 0)
        try await Self.assertNativeFrameAtZero(output)
    }

    private static func assertNativeFrameAtZero(_ output: URL) async throws {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: output))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let frame = try await generator.image(at: .zero)
        XCTAssertEqual(frame.actualTime.seconds, 0, accuracy: 0.000001, "Native macOS preview must find a frame at the beginning without seeking forward")
        XCTAssertGreaterThan(frame.image.width, 0)
    }

    private func fixtureInfo() -> VideoInfo {
        VideoInfo(duration: 1, videoRate: 1_000_000, audioRate: nil, width: 1280, height: 720, hasVideo: true, videoCodec: "h264", audioCodec: nil, frameRate: "30/1", pixelFormat: "yuv420p", audioSampleRate: nil, audioChannels: nil, audioTrackCount: 0, subtitleTrackCount: 0, colorTransfer: nil, probeSucceeded: true)
    }

    private func mediaTools() throws -> (ffmpeg: URL, ffprobe: URL) {
        let override = ProcessInfo.processInfo.environment["MP4FLOW_TEST_FFMPEG"].map { URL(fileURLWithPath: $0) }
        guard let ffmpeg = override ?? DependencyToolResolver.resolve().ffmpeg else {
            throw XCTSkip("FFmpeg is required for synthetic media tests")
        }
        let ffprobe = ffmpeg.deletingLastPathComponent().appendingPathComponent("ffprobe")
        guard DependencyToolResolver.isExecutable(ffmpeg), DependencyToolResolver.isExecutable(ffprobe) else {
            if override != nil { XCTFail("MP4FLOW_TEST_FFMPEG must name a complete executable FFmpeg/ffprobe pair") }
            throw XCTSkip("FFmpeg and ffprobe are required for synthetic media tests")
        }
        guard try capture(ffmpeg, ["-hide_banner", "-encoders"]).contains("libx264") else {
            throw XCTSkip("The synthetic regression fixture requires libx264")
        }
        return (ffmpeg, ffprobe)
    }

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mp4flow-planning-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func run(_ executable: URL, _ arguments: [String]) throws {
        _ = try capture(executable, arguments)
    }

    private func capture(_ executable: URL, _ arguments: [String]) throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "Synthetic fixture command failed: \(arguments.prefix(4))")
        guard process.terminationStatus == 0 else { throw NSError(domain: "ConversionPlanningTests", code: Int(process.terminationStatus)) }
        return String(decoding: data, as: UTF8.self)
    }

    private func copiedVideoHash(_ source: URL, ffmpeg: URL) throws -> String {
        try capture(ffmpeg, ["-v", "error", "-i", source.path, "-map", "0:v:0", "-c:v", "copy", "-f", "hash", "-"])
    }

    private func frameTimes(_ source: URL, ffprobe: URL) throws -> [Double] {
        let data = try capture(ffprobe, ["-v", "error", "-select_streams", "v:0", "-show_entries", "frame=best_effort_timestamp_time", "-of", "json", source.path])
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any])
        let frames = try XCTUnwrap(json["frames"] as? [[String: Any]])
        return frames.compactMap { ($0["best_effort_timestamp_time"] as? String).flatMap(Double.init) }
    }

    @MainActor
    private func completedOutput(_ store: ConverterStore) async throws -> URL {
        let deadline = TestDeadline(seconds: 30)
        while store.isRunning && deadline.hasTimeRemaining { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertFalse(store.isRunning, "The small synthetic conversion should complete")
        guard case .complete(let output) = store.items[0].state else {
            throw NSError(domain: "ConversionPlanningTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unexpected state: \(store.items[0].state)"])
        }
        return output
    }
}
