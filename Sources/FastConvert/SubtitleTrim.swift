import Foundation

/// A private workspace for a single kept text subtitle track.
struct SubtitleTrim: Sendable {
    private let directory: URL
    private var extractedURL: URL { directory.appendingPathComponent("extracted.srt") }
    var clippedURL: URL { directory.appendingPathComponent("clipped.srt") }

    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("MP4Flow-subtitles-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: directory)
    }

    func extractionArguments(source: URL, track: MediaTrack, end: Double) -> [String] {
        // The default timestamp origin matches input seeking in the main conversion.
        ["-hide_banner", "-nostdin", "-loglevel", "warning", "-n", "-i", source.path,
         "-map", "0:\(track.index)", "-t", FFmpegNumber.time(end), "-c:s", "srt", "-f", "srt",
         "-progress", "pipe:1", "-nostats", extractedURL.path]
    }

    func writeClippedSubtitles(in trim: ClipRange) throws {
        try writeClippedSubtitles(spans: [Span(source: trim, offset: 0)])
    }

    func writeClippedSubtitles(in plan: SegmentExportPlan) throws {
        let spans = plan.parts.map { part in
            let end = min(part.source.end, part.source.start + Double(part.frameCount) / plan.frameRate)
            return Span(source: ClipRange(start: part.source.start, end: end), offset: Double(part.firstFrame) / plan.frameRate)
        }
        try writeClippedSubtitles(spans: spans)
    }

    private struct Span {
        let source: ClipRange
        let offset: Double
    }

    private func writeClippedSubtitles(spans: [Span]) throws {
        let input = try FileHandle(forReadingFrom: extractedURL)
        defer {
            try? input.close()
            try? FileManager.default.removeItem(at: extractedURL)
        }
        let source = try input.read(upToCount: Self.maximumSubtitleBytes + 1) ?? Data()
        guard source.count <= Self.maximumSubtitleBytes else { throw ClipError.invalidSubtitles }
        let clipped = try Self.clip(source, to: spans)
        try clipped.write(to: clippedURL, options: .atomic)
    }

    // Normalized cue headers written by FFmpeg's SRT muxer. Match headers
    // separately from payloads so a multiline cue does not have to be split.
    private static let cueHeader = try! NSRegularExpression(
        pattern: #"(?m)(?:\A|\n\n)[0-9]+\n(-?[0-9]{2,}:[0-5][0-9]:[0-5][0-9],[0-9]{3})[ \t]+-->[ \t]+(-?[0-9]{2,}:[0-5][0-9]:[0-5][0-9],[0-9]{3})[^\n]*\n"#
    )
    private static let maximumSubtitleBytes = 32 * 1024 * 1024

    private static func clip(_ source: Data, to spans: [Span]) throws -> Data {
        guard let text = String(data: source, encoding: .utf8) else { throw ClipError.invalidSubtitles }
        guard !text.isEmpty else { return Data() }

        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n") as NSString
        let headers = cueHeader.matches(in: normalized as String, range: NSRange(location: 0, length: normalized.length))
        guard headers.first?.range.location == 0 else { throw ClipError.invalidSubtitles }
        let cues = try headers.enumerated().map { index, header in
            guard let start = milliseconds(normalized.substring(with: header.range(at: 1))),
                  let end = milliseconds(normalized.substring(with: header.range(at: 2))) else { throw ClipError.invalidSubtitles }
            let bodyStart = NSMaxRange(header.range)
            let bodyEnd = index + 1 < headers.count ? headers[index + 1].range.location : normalized.length
            let body = normalized.substring(with: NSRange(location: bodyStart, length: bodyEnd - bodyStart))
                .trimmingCharacters(in: .newlines)
            return (start, end, body)
        }
        var result = ""
        var outputIndex = 1
        for span in spans {
            guard span.source.isValid,
                  let start = Int64(exactly: (span.source.start * 1000).rounded(.up)),
                  let end = Int64(exactly: (span.source.end * 1000).rounded(.down)),
                  let offset = Int64(exactly: (span.offset * 1000).rounded()) else { throw ClipError.invalidSubtitles }
            for (cueStart, cueEnd, body) in cues {
                let clippedStart = max(start, cueStart)
                let clippedEnd = min(end, cueEnd)
                guard clippedStart < clippedEnd, !body.isEmpty else { continue }
                result += "\(outputIndex)\n\(timestamp(offset + clippedStart - start)) --> \(timestamp(offset + clippedEnd - start))\n\(body)\n\n"
                outputIndex += 1
            }
        }
        return Data(result.utf8)
    }

    private static func milliseconds(_ value: String) -> Int64? {
        let negative = value.hasPrefix("-")
        let absolute = negative ? value.dropFirst() : value[...]
        let fields = absolute.split { $0 == ":" || $0 == "," }
        guard fields.count == 4,
              let hours = Int64(fields[0]), hours < Int64.max / 3_600_000,
              let minutes = Int64(fields[1]), let seconds = Int64(fields[2]),
              let fraction = Int64(fields[3]) else { return nil }
        let time = ((hours * 60 + minutes) * 60 + seconds) * 1000 + fraction
        return negative ? -time : time
    }

    private static func timestamp(_ time: Int64) -> String {
        String(format: "%02lld:%02lld:%02lld,%03lld", time / 3_600_000, time / 60_000 % 60, time / 1000 % 60, time % 1000)
    }

    private enum ClipError: Error {
        case invalidSubtitles
    }
}
