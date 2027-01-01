#if NFP_LIBMPV_COMPATIBILITY
import AppKit
import Foundation
import NextFramePlayerKit
import XCTest
@testable import FastConvert

@MainActor
final class G1CompatibilityHandoffTests: XCTestCase {
    private func environment(_ key: String) throws -> URL {
        guard let value = ProcessInfo.processInfo.environment[key] else { throw XCTSkip("G1 trial runtime/fixture not configured") }
        return URL(fileURLWithPath: value)
    }

    private func runtime() throws -> CompatibilityRuntime {
        let root = try environment("NFP_G1_RUNTIME")
        let runtime = CompatibilityRuntime(configuration: BackendConfiguration(library: root.appendingPathComponent("runtime/lib/libmpv.2.dylib")), trustedRoot: root)
        XCTAssertTrue(runtime.trustedAvailable, runtime.trustedError ?? "")
        return runtime
    }

    private func waitFor(_ label: String, _ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(12))
        while ContinuousClock.now < deadline {
            if predicate() { return }
            try await Task.sleep(for: .milliseconds(30))
        }
        XCTFail("G1 timeout: \(label)")
        throw BackendError.timedOut
    }

    private func seek(_ window: CompatibilityWindow, seconds: Double, expected: Int, apply: Bool = true) async throws {
        let panel = window.panel
        if let native = window.window {
            native.level = .floating
            native.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
            native.orderFrontRegardless()
            native.makeKey()
            if #available(macOS 14.0, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
            native.displayIfNeeded()
        }
        try await waitFor("compatibility ready") { panel.ready && !panel.isBusy && panel.surface.observed > 0 }
        panel.seekSlider.doubleValue = seconds
        _ = panel.seekSlider.sendAction(panel.seekSlider.action, to: panel.seekSlider.target)
        try await waitFor("confirmed frame \(expected)") { !panel.isBusy && panel.lastCommit?.frameIndex == expected && panel.surface.confirmedDisplayedGeneration == panel.lastCommit?.generation }
        if apply {
            XCTAssertTrue(panel.applyButton.isEnabled)
            panel.applyButton.performClick(nil)
        }
        print("G1_FRAME_CONFIRMED frame=\(expected) time=\(panel.lastCommit?.confirmedSourceTime ?? -1) decoder=\(panel.statusLabel.stringValue)")
    }
    func testMP4FlowTrimHandoff() async throws {
        try await handoff(using: runtime())
    }

    func testInstalledEngineTrimHandoff() async throws {
        let archive = try environment("MP4FLOW_TEST_ENGINE_ARCHIVE")
        let metadata = try environment("MP4FLOW_TEST_ENGINE_METADATA")
        let asset = try JSONDecoder().decode(MP4FlowCompatibilityEngine.Asset.self, from: Data(contentsOf: metadata))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "MP4Flow.G1Installed.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: root) }
        let engine = MP4FlowCompatibilityEngine(defaults: defaults, installRoot: root, asset: asset)
        _ = try engine.install(archive: archive, asset: asset)
        try await handoff(using: engine.configured())
    }

    private func handoff(using rt: CompatibilityRuntime) async throws {
        _ = NSApplication.shared
        let source = try environment("NFP_G1_FIXTURE")
        let bytes = try Data(contentsOf: source)
        let info = await MP4FlowG0Bridge.inspect(source: source, runtime: rt)
        let playback = TrimPlayback()
        defer { playback.close() }
        playback.open(source: source, media: try XCTUnwrap(info), at: 0, ffmpeg: nil)
        let window = try MP4FlowG0Bridge.open(source: source, playback: playback, runtime: rt)
        defer { window.close() }
        try await seek(window, seconds: 2.101, expected: 63)
        try await waitFor("MP4Flow playhead") { abs(playback.sourcePosition - 2.1) < 0.001 }
        XCTAssertEqual(try Data(contentsOf: source), bytes)
        print("G1_MP4FLOW_HANDOFF_OK")
    }
}
#endif
