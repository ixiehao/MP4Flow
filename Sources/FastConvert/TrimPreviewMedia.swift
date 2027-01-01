import AVFoundation
import Foundation

/// Each window maps a short, contiguous run of the preview timeline back to
/// its source. A long movie needs at most one nearby window on disk.
struct TrimPreviewWindow: Equatable, Sendable {
    let source: ClipRange
    let offset: Double
    var end: Double { offset + source.duration }

    static func around(_ position: Double, in ranges: [ClipRange], lookBehind: Double = 2) -> Self? {
        var cursor = 0.0
        for (index, range) in ranges.enumerated() {
            let next = cursor + range.duration
            if position < next - 0.000_001 || index == ranges.count - 1 {
                let sourceTime = range.start + max(0, min(range.duration, position - cursor))
                let start = max(range.start, min(sourceTime - lookBehind, range.end - 0.2))
                return Self(source: ClipRange(start: start, end: min(range.end, start + 18)),
                            offset: cursor + start - range.start)
            }
            cursor = next
        }
        return nil
    }
}

enum TrimPreviewMedia {
    enum PreviewError: Error { case unavailable }

    /// A container can be playable because AVFoundation recognizes its audio.
    /// Require an actual decoded video image before using the native path.
    @MainActor static func canDecode(_ asset: AVURLAsset, at position: Double) async -> Bool {
        guard let tracks = try? await asset.loadTracks(withMediaType: .video), !tracks.isEmpty else { return false }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.maximumSize = CGSize(width: 320, height: 320)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)
        return (try? await generator.image(at: CMTime(seconds: position, preferredTimescale: 60_000))) != nil
    }

    static func render(source: URL, media: EditorMediaInfo, window: TrimPreviewWindow, output: URL, using ffmpeg: URL) async throws {
        let segment = window.source
        let duration = FFmpegNumber.time(segment.duration)
        let displayWidth = max(2, min(1_000_000, Double(media.width) * media.pixelRatio))
        let height = Double(media.height)
        let scale = min(1, 960 / displayWidth, 540 / height)
        let w = max(2, Int(displayWidth * scale) / 2 * 2)
        let h = max(2, Int(height * scale) / 2 * 2)
        let rate = FFmpegNumber.time(media.frameRate)
        // Keep the image covering the cut, even in a long-held VFR frame.
        // The short proxy clock starts at the requested source offset.
        let video = "trim=end=\(duration),fps=fps=\(rate):start_time=0:round=up:eof_action=pass,scale=\(w):\(h):flags=fast_bilinear,setsar=1,tpad=stop_mode=clone:stop=1"
        // Some FLV demuxers skip initial frames when asked to seek to zero.
        // Opening the source at its natural beginning preserves the first GOP.
        let seek = segment.start > 0 ? ["-ss", FFmpegNumber.time(segment.start), "-noaccurate_seek"] : []
        let args = ["-hide_banner", "-nostdin", "-v", "error", "-y"] + seek +
                   ["-i", source.path, "-map", "0:\(media.videoStreamSpecifier)", "-map", "0:a:0?",
                    "-map_metadata", "-1", "-map_chapters", "-1", "-vf", video, "-af", "aresample=async=1:first_pts=0",
                    "-t", duration, "-c:v", "libx264", "-preset", "ultrafast", "-crf", "21", "-pix_fmt", "yuv420p",
                    "-c:a", "aac", "-movflags", "+faststart", "-progress", "pipe:1", "-nostats", output.path]
        let runner = FFmpegProcessRunner(executable: ffmpeg, arguments: args,
                                         configuration: .init(inactivityTimeout: 20, maximumOutputBytes: 24_000))
        let result = await runner.run()
        try Task.checkCancellation()
        guard result.succeeded else { throw PreviewError.unavailable }
    }
}
