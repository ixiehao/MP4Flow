#if NFP_LIBMPV_COMPATIBILITY
import CryptoKit
import Foundation
import NextFramePlayerKit
import XCTest
@testable import FastConvert

@MainActor
final class CompatibilityEngineInstallationTests: XCTestCase {
    private func fixture() throws -> (URL, MP4FlowCompatibilityEngine.Asset) {
        let env = ProcessInfo.processInfo.environment
        guard let archive = env["MP4FLOW_TEST_ENGINE_ARCHIVE"], let metadata = env["MP4FLOW_TEST_ENGINE_METADATA"] else {
            throw XCTSkip("Set the exact external engine archive and metadata for installation tests")
        }
        let asset = try JSONDecoder().decode(MP4FlowCompatibilityEngine.Asset.self,
                                             from: Data(contentsOf: URL(fileURLWithPath: metadata)))
        return (URL(fileURLWithPath: archive), asset)
    }

    private func isolatedEngine(_ root: URL, asset: MP4FlowCompatibilityEngine.Asset? = nil) throws -> (MP4FlowCompatibilityEngine, UserDefaults, String) {
        let suite = "MP4Flow.EngineTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return (MP4FlowCompatibilityEngine(defaults: defaults, installRoot: root, asset: asset), defaults, suite)
    }

    func testMissingEngineDoesNotInstallOrPersistSelection() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let (engine, defaults, suite) = try isolatedEngine(root)
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertThrowsError(try engine.configured())
        XCTAssertNil(defaults.string(forKey: MP4FlowCompatibilityEngine.preferenceKey))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }

    func testArchiveIdentityRejectsWrongDigestBeforeExtraction() throws {
        let archive = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        let bytes = Data("fixture".utf8)
        try bytes.write(to: archive)
        defer { try? FileManager.default.removeItem(at: archive) }
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let url = URL(string: "https://example.invalid/engine.zip")!
        let asset = MP4FlowCompatibilityEngine.Asset(url: url, fileName: "engine.zip", bytes: Int64(bytes.count), sha256: digest, architecture: MP4FlowCompatibilityEngine.Asset.nativeArchitecture, archiveRoot: "engine", sourceURL: MP4FlowCompatibilityEngine.sourceURL)
        XCTAssertNoThrow(try asset.verify(archive))
        let wrong = MP4FlowCompatibilityEngine.Asset(url: url, fileName: asset.fileName, bytes: asset.bytes, sha256: String(repeating: "0", count: 64), architecture: asset.architecture, archiveRoot: asset.archiveRoot, sourceURL: asset.sourceURL)
        XCTAssertThrowsError(try wrong.verify(archive))
    }

    func testOfflineInstallationPersistsVerifiedRuntimeAndRejectsInvalidReplacement() throws {
        let (archive, asset) = try fixture()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let (engine, defaults, suite) = try isolatedEngine(root, asset: asset)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: root) }
        XCTAssertTrue(try engine.install(archive: archive, asset: asset).trustedAvailable)
        let selected = try XCTUnwrap(defaults.string(forKey: MP4FlowCompatibilityEngine.preferenceKey))
        XCTAssertTrue(try MP4FlowCompatibilityEngine(defaults: defaults, installRoot: root, asset: asset).configured().trustedAvailable)
        let wrong = MP4FlowCompatibilityEngine.Asset(url: asset.url, fileName: asset.fileName, bytes: asset.bytes, sha256: String(repeating: "0", count: 64), architecture: asset.architecture, archiveRoot: asset.archiveRoot, sourceURL: asset.sourceURL)
        XCTAssertThrowsError(try engine.install(archive: archive, asset: wrong))
        XCTAssertEqual(defaults.string(forKey: MP4FlowCompatibilityEngine.preferenceKey), selected)
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: root.path).contains { $0.hasPrefix(".install-") })
    }

    func testDownloadHTTPFailureCancellationAndRetryPreserveSelection() async throws {
        let (_, asset) = try fixture()
        guard let endpoint = ProcessInfo.processInfo.environment["MP4FLOW_TEST_ENGINE_HTTP_BASE"],
              let base = URL(string: endpoint) else { throw XCTSkip("Set the loopback HTTP service for download checks") }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let (engine, defaults, suite) = try isolatedEngine(root, asset: asset)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: root) }
        func remote(_ route: String) -> MP4FlowCompatibilityEngine.Asset {
            .init(url: base.appendingPathComponent(route).appendingPathComponent(asset.fileName), fileName: asset.fileName, bytes: asset.bytes, sha256: asset.sha256, architecture: asset.architecture, archiveRoot: asset.archiveRoot, sourceURL: asset.sourceURL)
        }
        let first = try await engine.download(remote("ready"), language: .english, showProgress: false)
        XCTAssertTrue(first.trustedAvailable)
        let previous = defaults.string(forKey: MP4FlowCompatibilityEngine.preferenceKey)
        do {
            _ = try await engine.download(remote("missing"), language: .english, showProgress: false)
            XCTFail("Missing download unexpectedly installed")
        } catch { XCTAssertEqual(defaults.string(forKey: MP4FlowCompatibilityEngine.preferenceKey), previous) }
        let slow = Task { _ = try await engine.download(remote("slow"), language: .english, showProgress: false) }
        try await Task.sleep(for: .milliseconds(300))
        slow.cancel()
        do { _ = try await slow.value; XCTFail("Cancelled download unexpectedly installed") }
        catch { XCTAssertEqual(defaults.string(forKey: MP4FlowCompatibilityEngine.preferenceKey), previous) }
        let retry = try await engine.download(remote("ready"), language: .english, showProgress: false)
        XCTAssertTrue(retry.trustedAvailable)
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: root.path).contains { $0.hasPrefix(".install-") })
    }
}
#endif
