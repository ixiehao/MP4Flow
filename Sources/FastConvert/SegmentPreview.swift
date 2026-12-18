import AVFoundation

enum SegmentPreview {
    enum PreviewError: Error { case unavailable }

    /// Compose the selected source intervals in memory for playback. Each
    /// track keeps its offset within a cut even if it starts late or ends early.
    @MainActor static func makeItem(source: URL, ranges: [ClipRange]) async throws -> AVPlayerItem {
        guard !ranges.isEmpty, ranges.allSatisfy(\.isValid) else { throw PreviewError.unavailable }
        return try await makeItem(asset: AVURLAsset(url: source), ranges: ranges)
    }

    @MainActor static func makeItem(asset: AVURLAsset, ranges: [ClipRange]) async throws -> AVPlayerItem {
        let video = try await asset.loadTracks(withMediaType: .video)
        guard let mainVideo = video.first else { throw PreviewError.unavailable }
        let audio = try await asset.loadTracks(withMediaType: .audio).first
        let composition = AVMutableComposition()
        for track in [mainVideo, audio].compactMap({ $0 }) {
            try Task.checkCancellation()
            let timeRange = try await track.load(.timeRange)
            guard let output = composition.addMutableTrack(withMediaType: track.mediaType,
                                                            preferredTrackID: kCMPersistentTrackID_Invalid) else {
                throw PreviewError.unavailable
            }
            if track.mediaType == .video { output.preferredTransform = try await track.load(.preferredTransform) }
            var cursor = CMTime.zero
            for range in ranges {
                let interval = CMTimeRange(start: CMTime(seconds: range.start, preferredTimescale: 60_000),
                                           end: CMTime(seconds: range.end, preferredTimescale: 60_000))
                let visible = interval.intersection(timeRange)
                // Fill a track's gaps explicitly so later insertions can
                // retain the source-relative position in each interval.
                if visible.isEmpty {
                    output.insertEmptyTimeRange(CMTimeRange(start: cursor, duration: interval.duration))
                } else {
                    let leading = visible.start - interval.start
                    if leading > .zero { output.insertEmptyTimeRange(CMTimeRange(start: cursor, duration: leading)) }
                    try output.insertTimeRange(visible, of: track, at: cursor + leading)
                    let trailing = interval.end - visible.end
                    if trailing > .zero { output.insertEmptyTimeRange(CMTimeRange(start: cursor + leading + visible.duration, duration: trailing)) }
                }
                cursor = cursor + interval.duration
            }
        }
        guard try await composition.load(.isPlayable) else { throw PreviewError.unavailable }
        try Task.checkCancellation()
        return AVPlayerItem(asset: composition)
    }
}
