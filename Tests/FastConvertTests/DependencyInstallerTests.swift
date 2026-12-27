import XCTest
@testable import FastConvert

final class DependencyInstallerTests: XCTestCase {
    func testMissingHomebrewDoesNotRunInstaller() async {
        let result = await DependencyInstaller.install(candidates: [URL(fileURLWithPath: "/nonexistent/mp4flow-brew")]) { _, _ in
            XCTFail("Installer must not run without Homebrew")
            return .init(succeeded: false, detail: "")
        }
        XCTAssertEqual(result, .homebrewMissing)
    }

    func testMissingFormulaIsInstalled() async {
        let result = await DependencyInstaller.install(candidates: [URL(fileURLWithPath: "/usr/bin/true")]) { _, arguments in
            .init(succeeded: arguments == ["install", "ffmpeg"], detail: "")
        }
        XCTAssertEqual(result, .installed)
    }

    func testExistingFormulaIsReinstalled() async {
        let result = await DependencyInstaller.install(candidates: [URL(fileURLWithPath: "/usr/bin/true")]) { _, arguments in
            .init(succeeded: arguments == ["list", "--versions", "ffmpeg"] || arguments == ["reinstall", "ffmpeg"], detail: "")
        }
        XCTAssertEqual(result, .installed)
    }

    func testFailureIsReported() async {
        let result = await DependencyInstaller.install(candidates: [URL(fileURLWithPath: "/usr/bin/true")]) { _, _ in
            .init(succeeded: false, detail: "network error")
        }
        XCTAssertEqual(result, .failed("network error"))
    }

    func testRepairKeepsTheFullFormula() async {
        let result = await DependencyInstaller.install(
            damagedFFmpeg: "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg",
            candidates: [URL(fileURLWithPath: "/usr/bin/true")]
        ) { _, arguments in
            let expected = [["list", "--versions", "ffmpeg-full"], ["reinstall", "ffmpeg-full"]]
            XCTAssertTrue(expected.contains(arguments))
            return .init(succeeded: expected.contains(arguments), detail: "")
        }
        XCTAssertEqual(result, .installed)
    }

    func testFreshInstallCanChooseTheFullFormula() async {
        let result = await DependencyInstaller.install(
            preferFull: true,
            candidates: [URL(fileURLWithPath: "/usr/bin/true")]
        ) { _, arguments in
            if arguments == ["list", "--versions", "ffmpeg-full"] {
                return .init(succeeded: false, detail: "")
            }
            if arguments == ["install", "ffmpeg-full"] {
                return .init(succeeded: true, detail: "")
            }
            XCTFail("Unexpected arguments: \(arguments)")
            return .init(succeeded: false, detail: "")
        }
        XCTAssertEqual(result, .installed)
        XCTAssertEqual(DependencyInstaller.formula(for: nil), "ffmpeg")
        XCTAssertEqual(DependencyInstaller.formula(for: nil, preferFull: true), "ffmpeg-full")
    }

    func testPreferredFullFormulaNeverReplacesAnExistingInstallationRepair() async {
        let damaged = "/opt/homebrew/bin/ffmpeg"
        let result = await DependencyInstaller.install(
            damagedFFmpeg: damaged,
            preferFull: true,
            candidates: [URL(fileURLWithPath: "/usr/bin/true")]
        ) { _, arguments in
            let expected = [["list", "--versions", "ffmpeg"], ["reinstall", "ffmpeg"]]
            XCTAssertTrue(expected.contains(arguments))
            return .init(succeeded: expected.contains(arguments), detail: "")
        }
        XCTAssertEqual(result, .installed)
        XCTAssertEqual(DependencyInstaller.formula(for: damaged, preferFull: true), "ffmpeg")
    }

    func testDirectoryAtBrewPathIsNotHomebrew() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = await DependencyInstaller.install(candidates: [directory]) { _, _ in
            XCTFail("Installer must not run a directory")
            return .init(succeeded: false, detail: "")
        }
        XCTAssertEqual(result, .homebrewMissing)
    }

    func testRealProcessRunsOnlyTheExpectedCommands() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let brew = directory.appendingPathComponent("brew")
        let script = """
        #!/bin/sh
        case "$*" in
        'list --versions ffmpeg') exit 1 ;;
        'install ffmpeg') exit 0 ;;
        *) exit 37 ;;
        esac
        """
        try Data(script.utf8).write(to: brew)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: brew.path)
        let result = await DependencyInstaller.install(candidates: [brew])
        XCTAssertEqual(result, .installed)
    }
}
