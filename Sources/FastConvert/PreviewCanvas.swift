import AppKit
import AVFoundation
import QuartzCore
import SwiftUI

/// A transparent video surface: unused canvas space belongs to the editor,
/// while black pixels that are part of the video remain untouched.
struct NativeVideoPreview: NSViewRepresentable {
    let player: AVPlayer?
    var stretches = false
    var onDisplayChange: ((AVPlayerItem, Bool) -> Void)? = nil

    func makeNSView(context: Context) -> VideoPreviewLayerView {
        let view = VideoPreviewLayerView(frame: .zero)
        view.update(player: player, stretches: stretches, onDisplayChange: onDisplayChange)
        return view
    }

    func updateNSView(_ view: VideoPreviewLayerView, context: Context) {
        view.update(player: player, stretches: stretches, onDisplayChange: onDisplayChange)
    }

    static func dismantleNSView(_ view: VideoPreviewLayerView, coordinator: ()) {
        // The editor owns playback. Release only this surface's reference;
        // do not pause another surface sharing the same player.
        view.releasePlayer()
    }
}

final class VideoPreviewLayerView: NSView {
    private let playerLayer = AVPlayerLayer()
    private var readiness: NSKeyValueObservation?
    private var onDisplayChange: ((AVPlayerItem, Bool) -> Void)?
    override var isOpaque: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        playerLayer.masksToBounds = true
        playerLayer.backgroundColor = NSColor.clear.cgColor
        playerLayer.isOpaque = false
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { return nil }

    override func makeBackingLayer() -> CALayer { playerLayer }

    func update(player: AVPlayer?, stretches: Bool, onDisplayChange: ((AVPlayerItem, Bool) -> Void)?) {
        self.onDisplayChange = onDisplayChange
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if playerLayer.player !== player { playerLayer.player = player }
        let gravity: AVLayerVideoGravity = stretches ? .resize : .resizeAspect
        if playerLayer.videoGravity != gravity { playerLayer.videoGravity = gravity }
        CATransaction.commit()
        if onDisplayChange != nil, readiness == nil {
            readiness = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
                guard let item = layer.player?.currentItem else { return }
                let ready = layer.isReadyForDisplay
                Task { @MainActor [weak self, weak item] in
                    if let item { self?.onDisplayChange?(item, ready) }
                }
            }
        }
    }

    func releasePlayer() {
        readiness?.invalidate()
        readiness = nil
        onDisplayChange = nil
        playerLayer.player = nil
    }

}

private struct PreviewCanvasStyle: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        content
            .background {
                shape.fill(LinearGradient(
                    colors: [BrandColor.tag, BrandColor.canvas],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(BrandColor.selectStroke.opacity(0.8), lineWidth: 1) }
    }
}

extension View {
    /// Shared by every editor; no padding changes the crop or preview geometry.
    func previewCanvas() -> some View { modifier(PreviewCanvasStyle()) }
}
