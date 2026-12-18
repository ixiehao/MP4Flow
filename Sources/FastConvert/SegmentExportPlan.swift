import Foundation

struct SegmentExportPlan: Sendable {
    struct Part: Sendable {
        let source: ClipRange
        let firstFrame: Int
        let frameCount: Int
    }

    let parts: [Part]
    let frameRate: Double
    var frameCount: Int { parts.last.map { $0.firstFrame + $0.frameCount } ?? 0 }
    var duration: Double { Double(frameCount) / frameRate }
    var end: Double { parts.last?.source.end ?? 0 }

    init(ranges: [ClipRange], info: VideoInfo) throws {
        guard (2...SegmentedClip.maximumSegmentCount).contains(ranges.count) else { throw ExportOptionError.invalidTrim }
        let rate = info.segmentExportFrameRate
        var parts: [Part] = []
        var requestedDuration = 0.0
        var outputFrame = 0
        var lastEnd = -1.0
        for range in ranges {
            guard range.isValid, range.start > lastEnd,
                  info.duration.map({ !$0.isFinite || range.end <= $0 + 0.15 }) != false else {
                throw ExportOptionError.invalidTrim
            }
            requestedDuration += range.duration
            // Round the cumulative timeline so dozens of fractional cuts
            // cannot accumulate a frame of A/V drift at every join.
            // Stabilize half-frame ties when decimal cut times subtract
            // to a value infinitesimally below the boundary.
            let roundedFrame = (requestedDuration * rate + 0.000_000_1).rounded()
            guard let next = Int(exactly: roundedFrame),
                  outputFrame < Int.max - 1 else { throw ExportOptionError.invalidTrim }
            let endFrame = max(next, outputFrame + 1)
            parts.append(Part(source: range, firstFrame: outputFrame, frameCount: endFrame - outputFrame))
            outputFrame = endFrame
            lastEnd = range.end
        }
        self.parts = parts
        frameRate = rate
    }

    func inputArguments(source: URL) -> [String] {
        parts.flatMap {
            ["-threads", "1", "-ss", FFmpegNumber.time($0.source.start), "-noaccurate_seek", "-i", source.path]
        }
    }

    func filterArguments(source: URL, info: VideoInfo, audio: [MediaTrack], options: ExportOptions, videoFilters: [String]) -> [String] {
        let rate = FFmpegNumber.time(frameRate)
        var chains: [String] = []
        var inputs = ""
        for (index, part) in parts.enumerated() {
            let sourceDuration = FFmpegNumber.time(part.source.duration)
            let outputDuration = FFmpegNumber.time(Double(part.frameCount) / frameRate)
            // Seek with pre-roll so the frame covering the cut can appear at
            // zero, even inside a long VFR hold. Trim before fps so frames
            // from an excluded section cannot be picked to round a cut.
            var video = ["trim=end=\(sourceDuration)"]
            if options.subtitles == .burn {
                video += videoFilters + options.burnFilter(source: source, info: info, trim: part.source)
            }
            video += ["fps=fps=\(rate):start_time=0:round=up:eof_action=pass",
                      "tpad=stop_mode=clone:stop=1", "trim=end_frame=\(part.frameCount)"]
            chains.append("[\(index):\(info.videoStreamSpecifier)]" + video.joined(separator: ",") + "[v\(index)]")
            inputs += "[v\(index)]"
            for (trackIndex, track) in audio.enumerated() {
                let label = "[a\(index)_\(trackIndex)]"
                // Use the input timeline, not the first audible sample. A
                // delayed or short track contributes silence where needed.
                chains.append("[\(index):\(track.index)]aresample=async=1:first_pts=0,atrim=end=\(sourceDuration),apad=whole_dur=\(outputDuration),atrim=duration=\(outputDuration)\(label)")
                inputs += label
            }
        }
        let audioLabels = audio.indices.map { "[joined_a\($0)]" }
        let filtersAfterJoin = options.subtitles == .burn ? [] : videoFilters
        let concatVideo = filtersAfterJoin.isEmpty ? "[joined_v]" : "[unfiltered_v]"
        chains.append(inputs + "concat=n=\(parts.count):v=1:a=\(audio.count)" + concatVideo + audioLabels.joined())
        if !filtersAfterJoin.isEmpty {
            chains.append(concatVideo + filtersAfterJoin.joined(separator: ",") + "[joined_v]")
        }
        return ["-filter_complex", chains.joined(separator: ";"), "-map", "[joined_v]"]
            + audioLabels.flatMap { ["-map", $0] }
    }
}
