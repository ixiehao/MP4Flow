import Foundation

/// Installs one of the supported Homebrew FFmpeg formulas. Never invokes a shell or sudo.
enum DependencyInstaller {
    enum Outcome: Equatable {
        case homebrewMissing
        case installed
        case failed(String)
    }

    struct CommandResult: Sendable {
        let succeeded: Bool
        let detail: String
    }

    static var brewCandidates: [URL] {
#if arch(arm64)
        return [URL(fileURLWithPath: "/opt/homebrew/bin/brew"), URL(fileURLWithPath: "/usr/local/bin/brew")]
#else
        return [URL(fileURLWithPath: "/usr/local/bin/brew"), URL(fileURLWithPath: "/opt/homebrew/bin/brew")]
#endif
    }

    /// The full formula is an optional fresh-install choice. Repairs retain the existing formula.
    static func formula(for path: String?, preferFull: Bool = false) -> String {
        if path == nil && preferFull { return "ffmpeg-full" }
        return path?.split(separator: "/").contains("ffmpeg-full") == true ? "ffmpeg-full" : "ffmpeg"
    }

    static func install(
        damagedFFmpeg: String? = nil,
        preferFull: Bool = false,
        candidates: [URL] = brewCandidates,
        run: @Sendable (URL, [String]) async -> CommandResult = { await runBrew($0, $1) }
    ) async -> Outcome {
        let matchingBrew = damagedFFmpeg.flatMap { path in
            candidates.first { candidate in
                let prefix = candidate.deletingLastPathComponent().deletingLastPathComponent().path
                return path.hasPrefix(prefix + "/") && DependencyToolResolver.isExecutable(candidate)
            }
        }
        guard let brew = matchingBrew ?? candidates.first(where: DependencyToolResolver.isExecutable) else {
            return .homebrewMissing
        }
        let package = formula(for: damagedFFmpeg, preferFull: preferFull)
        // A damaged or partially unlinked formula needs reinstall, not install.
        let installed = await run(brew, ["list", "--versions", package])
        guard !Task.isCancelled else { return .failed("") }
        let result = await run(brew, [installed.succeeded ? "reinstall" : "install", package])
        return result.succeeded ? .installed : .failed(result.detail)
    }

    private static func runBrew(_ brew: URL, _ arguments: [String]) async -> CommandResult {
        let runner = FFmpegProcessRunner(
            executable: brew,
            arguments: arguments,
            configuration: .init(inactivityTimeout: 600, maximumOutputBytes: 16_384, maximumErrorBytes: 16_384)
        )
        let result = await runner.run()
        let error = result.launchError ?? result.standardError.trimmingCharacters(in: .whitespacesAndNewlines)
        let output = String(decoding: result.standardOutput, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return CommandResult(succeeded: result.succeeded, detail: String((error.isEmpty ? output : error).suffix(1_000)))
    }
}
