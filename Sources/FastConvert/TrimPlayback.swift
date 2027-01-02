import AVFoundation
import Combine
import Foundation
import MediaPlayback
#if canImport(ClipGlanceKit) || canImport(NextFramePlayerKit)

#if canImport(ClipGlanceKit)
import ClipGlanceKit
#else
import NextFramePlayerKit
#endif
#endif

@MainActor
final class TrimPlayback: ObservableObject {
    enum Preview: Equatable {
        case segment(Int)
        case kept
    }

#if canImport(ClipGlanceKit) || canImport(NextFramePlayerKit)
    private let legacyPlayer: AVPlayer
    @Published private(set) var player: AVPlayer
    private var sharedSession: PlaybackSession?
    private var sharedStateObserver: AnyCancellable?
    private var sharedSourceUnavailable = false
    var usesSharedPlayback: Bool { sharedSession?.isReady == true }

    init() {
        let original = AVPlayer()
        legacyPlayer = original
        player = original
    }
#else
    let player = AVPlayer()
#endif
    @Published private(set) var position = 0.0
    @Published private(set) var duration = 0.0
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoading = false
    @Published private(set) var unavailable = false
    @Published private(set) var preview: Preview?
    private(set) var usesProxy = false

    var sourcePosition: Double { preview == nil ? position : editingPosition }

    var canScrubWithWheel: Bool {
        player.currentItem != nil && !isLoading && !unavailable && duration > 0
    }

    private struct WheelScrub {
        let target: Double
        let resumesPlayback: Bool
    }

    private var source: URL?
    private var media: EditorMediaInfo?
    private var ffmpeg: URL?
    private var nativeAsset: AVURLAsset?
    private var determiningCompatibility = false
    private var ranges: [ClipRange] = []
    private var editingPosition = 0.0
    private var task: Task<Void, Never>?
    private var probe: Task<Void, Never>?
    private var probeDeadline: Task<Void, Never>?
    private var timeObserver: Any?
    private var endObserver: Any?
    private var itemStatus: NSKeyValueObservation?
    private var displayDeadline: Task<Void, Never>?
    private var workspace: URL?
    private var window: TrimPreviewWindow?
    private var proxyFile: URL?
    private var awaitingSeek = false
    private var wheelScrub: WheelScrub?
    private var stepVideoOutput: (item: AVPlayerItem, output: AVPlayerItemVideoOutput)?

    func open(source: URL, media: EditorMediaInfo, at start: Double, ffmpeg: URL?) {
        close()
        self.source = source
        self.media = media
        self.ffmpeg = ffmpeg
        ranges = [ClipRange(start: 0, end: media.duration)]
        duration = media.duration
        position = bounded(start)
        isLoading = true
        determiningCompatibility = true
        attachObservers()

        let asset = AVURLAsset(url: source)
        let target = position
        probe = Task { @MainActor [weak self] in
            let canDecode = await TrimPreviewMedia.canDecode(asset, at: target)
            guard !Task.isCancelled else { return }
            self?.selectPlaybackAsset(canDecode ? asset : nil)
        }
        probeDeadline = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            self?.selectPlaybackAsset(nil)
        }
    }

    func preview(_ kind: Preview, ranges: [ClipRange]) {
        guard !ranges.isEmpty, ranges.allSatisfy(\.isValid) else { return }
        if preview == nil { editingPosition = position }
        preview = kind
        self.ranges = ranges
        duration = ranges.reduce(0) { $0 + $1.duration }
        move(to: 0, play: true, replace: true)
    }

    func returnToEditing(at time: Double? = nil) {
        guard preview != nil, let media else { return }
        preview = nil
        ranges = [ClipRange(start: 0, end: media.duration)]
        duration = media.duration
        move(to: time ?? editingPosition, play: false, replace: true)
    }

    func seek(to time: Double) { move(to: time, play: false, replace: false) }

    func scrubByWheel(_ offset: TimeInterval) {
        guard canScrubWithWheel, offset.isFinite else { return }
        let anchor = wheelScrub?.target ?? position
        let target = bounded(anchor + offset)
        guard target != anchor else { return }
        wheelScrub = WheelScrub(target: target, resumesPlayback: wheelScrub?.resumesPlayback ?? isPlaying)

        if usesProxy && !containsProxyTime(target) {
            // Keep the loaded image while the user moves outside its window.
            // The settled target opens a single new proxy.
            releaseStepVideoOutput()
            task?.cancel()
            player.currentItem?.cancelPendingSeeks()
            player.pause()
            awaitingSeek = true
            isPlaying = false
            position = target
        } else {
            updatePlayback(to: target, play: false, replace: false, tolerance: 0.10)
        }
    }

    func finishWheelScrub() {
        guard let wheelScrub else { return }
        move(to: wheelScrub.target, play: wheelScrub.resumesPlayback, replace: false)
    }

    func togglePlayback() {
        if isPlaying {
            isPlaying = false
            player.pause()
        } else {
            let frame = media?.frameDuration ?? 0.04
            move(to: position >= duration - frame / 2 ? 0 : position, play: true, replace: false)
        }
    }

    func step(by count: Int, from enteredPosition: Double?) async -> Bool {
        guard count != 0, let media else { return false }
        let anchor = enteredPosition ?? position
        let margin = Double(abs(count) + 1) * media.frameDuration
        let needsSurroundingFrames = window.map { slice in
            count < 0 ? slice.offset > 0 && anchor - slice.offset < margin
                      : slice.end < duration && slice.end - anchor < margin
        } ?? false
        move(to: anchor, play: false, replace: needsSurroundingFrames)
        guard let request = task else { return false }
        await request.value
        guard !Task.isCancelled, !request.isCancelled, task == request,
              let item = player.currentItem, !unavailable else { return false }
        guard count < 0 ? item.canStepBackward : item.canStepForward else { return false }

#if canImport(ClipGlanceKit) || canImport(NextFramePlayerKit)
        if let session = sharedSession, session.player.currentItem === item {
            let previous = session.lastCommit
            session.step(by: count)
            while session.isSeeking {
                do { try await Task.sleep(for: .milliseconds(10)) }
                catch { return false }
                guard task == request, !request.isCancelled,
                      sharedSession === session, session.player.currentItem === item else { return false }
            }
            guard !Task.isCancelled, task == request, !request.isCancelled,
                  session.notice == nil, let moment = session.lastCommit,
                  moment != previous, moment.requestedTime == nil else { return false }
            position = bounded(moment.confirmedTime)
            return true
        }
#endif

        let before = item.currentTime().seconds
        guard before.isFinite else { return false }
        // Without a video consumer AVPlayerItem can step by 250 ms instead
        // of one sample. Use an existing output or supply one for this step.
        let output = item.outputs.contains { $0 is AVPlayerItemVideoOutput }
            ? nil : AVPlayerItemVideoOutput(pixelBufferAttributes: nil)
        if let output {
            item.add(output)
            stepVideoOutput = (item, output)
        }
        defer {
            if let output, stepVideoOutput?.output === output { releaseStepVideoOutput() }
        }
        item.step(byCount: count)
        // The player may report the new time a tick after the step returns.
        var last: Double?
        for _ in 0..<24 {
            do { try await Task.sleep(for: .milliseconds(25)) }
            catch { return false }
            guard !Task.isCancelled, !request.isCancelled, task == request,
                  player.currentItem === item else { return false }
            let current = item.currentTime().seconds
            let distance = (current - before) * (count > 0 ? 1 : -1)
            guard current.isFinite, distance > 0.000_001 else { continue }
            if let last, abs(current - last) < 0.000_001 { break }
            last = current
        }
        guard let last else { return false }
        position = bounded(last + (window?.offset ?? 0))
        return true
    }

    private func releaseStepVideoOutput() {
        if let stepVideoOutput { stepVideoOutput.item.remove(stepVideoOutput.output) }
        stepVideoOutput = nil
    }

    func displayChanged(_ item: AVPlayerItem, ready: Bool) {
        guard player.currentItem === item else { return }
        displayDeadline?.cancel()
        displayDeadline = nil
        guard !ready, nativeAsset != nil else { return }
        displayDeadline = Task { @MainActor [weak self, weak item] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled, let self, let item, self.player.currentItem === item else { return }
            self.nativeAsset = nil
            self.usesProxy = true
            self.move(to: self.position, play: self.isPlaying, replace: true)
        }
    }

    func close() {
        probe?.cancel()
        probeDeadline?.cancel()
        task?.cancel()
        probe = nil
        probeDeadline = nil
        task = nil
        wheelScrub = nil
        awaitingSeek = false
        determiningCompatibility = false
        detachObservers()
        clearItem()
#if canImport(ClipGlanceKit) || canImport(NextFramePlayerKit)
        sharedSourceUnavailable = false
#endif
        if let workspace { try? FileManager.default.removeItem(at: workspace) }
        workspace = nil
        nativeAsset = nil
        usesProxy = false
        source = nil
        media = nil
        isPlaying = false
        isLoading = false
        unavailable = false
        preview = nil
    }

    private func selectPlaybackAsset(_ asset: AVURLAsset?) {
        guard determiningCompatibility else { return }
        determiningCompatibility = false
        probe?.cancel()
        probeDeadline?.cancel()
        probe = nil
        probeDeadline = nil
        nativeAsset = asset
        usesProxy = asset == nil
        move(to: position, play: isPlaying, replace: true)
    }

    private func bounded(_ time: Double) -> Double { PlaybackTime.bounded(time, duration: duration) }

    private func containsProxyTime(_ time: Double) -> Bool {
        guard let window else { return false }
        return time >= window.offset && time < window.end - 0.001
    }

    private func move(to time: Double, play: Bool, replace: Bool) {
        wheelScrub = nil
        updatePlayback(to: time, play: play, replace: replace, tolerance: 0)
    }

    private func updatePlayback(to time: Double, play: Bool, replace: Bool, tolerance: TimeInterval) {
        releaseStepVideoOutput()
        position = bounded(time)
        isPlaying = play
        player.pause()
        guard !determiningCompatibility, media != nil else { return }
        task?.cancel()
        player.currentItem?.cancelPendingSeeks()
        if replace { clearItem() }
        unavailable = false
        awaitingSeek = true
        let target = position
        let needsItem = replace || player.currentItem == nil || (usesProxy && !containsProxyTime(target))
        isLoading = needsItem
        task = Task { @MainActor [weak self] in
            await self?.load(at: target, needsItem: needsItem, tolerance: tolerance)
        }
    }

    private func load(at target: Double, needsItem: Bool, tolerance: TimeInterval) async {
        defer {
            if !Task.isCancelled {
                awaitingSeek = false
                isLoading = false
            }
        }
        do {
#if canImport(ClipGlanceKit) || canImport(NextFramePlayerKit)
            // Only the direct source has the same clock as the editor. The
            // existing composition and short proxy paths retain their own mapping.
            if preview == nil, nativeAsset != nil, !sharedSourceUnavailable,
               try await loadSharedSource(at: target, tolerance: tolerance) { return }
            try Task.checkCancellation()
#endif
            if needsItem || player.currentItem == nil {
                if let asset = nativeAsset {
                    do {
                        let item = preview == nil ? AVPlayerItem(asset: asset) : try await SegmentPreview.makeItem(asset: asset, ranges: ranges)
                        try Task.checkCancellation()
                        install(item, window: nil, file: nil)
                    } catch {
                        try Task.checkCancellation()
                        nativeAsset = nil
                        usesProxy = true
                        try await installProxy(at: target)
                    }
                } else {
                    try await installProxy(at: target)
                }
            }
            guard let item = player.currentItem else { throw TrimPreviewMedia.PreviewError.unavailable }
            let local = max(0, target - (window?.offset ?? 0))
            // At the end of the file, request the last visible image instead
            // of the empty timestamp just after that image.
            let atEnd = target >= (window?.end ?? duration) - 0.000_001
            let seekTime = max(0, local - (atEnd ? (media?.frameDuration ?? 0.04) / 2 : 0))
            _ = await PlaybackSeek.to(player, seconds: seekTime, tolerance: tolerance)
            guard !Task.isCancelled, player.currentItem === item else { return }
            if isPlaying { player.play() }
        } catch {
            guard !Task.isCancelled else { return }
            clearItem()
            wheelScrub = nil
            isPlaying = false
            unavailable = true
        }
    }

#if canImport(ClipGlanceKit) || canImport(NextFramePlayerKit)
    private func loadSharedSource(at target: Double, tolerance: TimeInterval) async throws -> Bool {
        guard let source else { return false }
        let session: PlaybackSession
        if let existing = sharedSession {
            session = existing
        } else {
            session = PlaybackSession(openTimeout: 3, automaticallyLoadsExternalSubtitles: false)
            sharedSession = session
            usePlayer(session.player)
            session.open(source)
        }
        while session.state == .loading { try await Task.sleep(for: .milliseconds(10)) }
        try Task.checkCancellation()
        guard sharedSession === session, preview == nil else { throw CancellationError() }
        guard session.isReady else {
            sharedSourceUnavailable = true
            clearItem()
            return false
        }
        if sharedStateObserver == nil {
            session.setExternalTransportActive(true)
            sharedStateObserver = session.$state.sink { [weak self, weak session] state in
                guard case .failed = state else { return }
                Task { @MainActor in
                    guard let self, let session, self.sharedSession === session else { return }
                    self.nativeAsset = nil
                    self.usesProxy = true
                    self.move(to: self.position, play: self.isPlaying, replace: true)
                }
            }
        }
        let atEnd = target >= duration - 0.000_001
        let seekTime = max(0, target - (atEnd ? (media?.frameDuration ?? 0.04) / 2 : 0))
        let reached = await session.seekAndWait(to: seekTime, tolerance: tolerance)
        try Task.checkCancellation()
        guard sharedSession === session, preview == nil else { throw CancellationError() }
        guard reached != nil else {
            sharedSourceUnavailable = true
            clearItem()
            return false
        }
        if isPlaying { player.play() }
        return true
    }

    private func usePlayer(_ next: AVPlayer) {
        guard player !== next else { return }
        let volume = player.volume
        let muted = player.isMuted
        let wasObserving = timeObserver != nil
        detachObservers()
        if let session = sharedSession, session.player === next {
            session.setVolume(volume)
            session.setMuted(muted)
        } else {
            next.volume = volume
            next.isMuted = muted
        }
        player = next
        if wasObserving { attachObservers() }
    }
#endif

    private func installProxy(at target: Double) async throws {
        guard let source, let media, let ffmpeg else { throw TrimPreviewMedia.PreviewError.unavailable }
        let lookBehind = max(2, 6 * media.frameDuration)
        guard let slice = TrimPreviewWindow.around(target, in: ranges, lookBehind: lookBehind) else {
            throw TrimPreviewMedia.PreviewError.unavailable
        }
        // Repeated slider updates and typing should only decode their latest
        // position. A loaded window is already reusable without this delay.
        try await Task.sleep(nanoseconds: 90_000_000)
        let folder: URL
        if let workspace {
            folder = workspace
        } else {
            folder = FileManager.default.temporaryDirectory.appendingPathComponent("MP4Flow-preview-\(UUID())", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
            workspace = folder
        }
        let path = folder.appendingPathComponent("\(UUID()).mp4")
        var installed = false
        defer { if !installed { try? FileManager.default.removeItem(at: path) } }
        try await TrimPreviewMedia.render(source: source, media: media, window: slice, output: path, using: ffmpeg)
        let asset = AVURLAsset(url: path)
        guard try await asset.loadTracks(withMediaType: .video).first != nil else { throw TrimPreviewMedia.PreviewError.unavailable }
        try Task.checkCancellation()
        install(AVPlayerItem(asset: asset), window: slice, file: path)
        installed = true
    }

    private func install(_ item: AVPlayerItem, window: TrimPreviewWindow?, file: URL?) {
        clearItem()
        self.window = window
        proxyFile = file
        player.replaceCurrentItem(with: item)
        itemStatus = item.observe(\.status, options: [.initial, .new]) { [weak self, weak item] _, _ in
            Task { @MainActor [weak self, weak item] in
                guard let self, let item, self.player.currentItem === item, item.status == .failed else { return }
                if self.nativeAsset != nil {
                    self.nativeAsset = nil
                    self.usesProxy = true
                    self.move(to: self.position, play: self.isPlaying, replace: true)
                } else {
                    self.clearItem()
                    self.wheelScrub = nil
                    self.isPlaying = false
                    self.unavailable = true
                }
            }
        }
    }

    private func clearItem() {
        releaseStepVideoOutput()
        displayDeadline?.cancel()
        displayDeadline = nil
        itemStatus?.invalidate()
        itemStatus = nil
#if canImport(ClipGlanceKit) || canImport(NextFramePlayerKit)
        sharedStateObserver?.cancel()
        sharedStateObserver = nil
        if let session = sharedSession {
            sharedSession = nil
            session.close()
            usePlayer(legacyPlayer)
        }
#endif
        player.pause()
        player.replaceCurrentItem(with: nil)
        if let proxyFile { try? FileManager.default.removeItem(at: proxyFile) }
        proxyFile = nil
        window = nil
    }

    private func attachObservers() {
        let observedPlayer = player
        timeObserver = observedPlayer.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.08, preferredTimescale: 600), queue: .main) { [weak self, weak observedPlayer] _ in
            Task { @MainActor [weak self, weak observedPlayer] in
                guard let self, self.player === observedPlayer, !self.awaitingSeek,
                      self.wheelScrub == nil, self.player.currentItem != nil else { return }
                let time = self.player.currentTime().seconds
                if time.isFinite { self.position = self.bounded(time + (self.window?.offset ?? 0)) }
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] event in
            guard let item = event.object as? AVPlayerItem else { return }
            Task { @MainActor [weak self, weak item] in
                guard let self, let item, self.player.currentItem === item,
                      !self.awaitingSeek, self.wheelScrub == nil else { return }
                if let window = self.window, window.end < self.duration - 0.001, self.isPlaying {
                    self.move(to: window.end, play: true, replace: true)
                } else {
                    self.position = self.duration
                    self.isPlaying = false
                }
            }
        }
    }

    private func detachObservers() {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        endObserver = nil
    }
}
