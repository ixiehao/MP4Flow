#if NFP_LIBMPV_COMPATIBILITY
import NextFramePlayerKit
import Foundation

@MainActor
enum MP4FlowG0Bridge {
    /// Inspect the editable source using the same verified probe as the compatibility window.
    static func inspect(source: URL, runtime: CompatibilityRuntime? = nil) async -> EditorMediaInfo? {
        guard let trusted = try? (runtime ?? MP4FlowCompatibilityEngine.shared.configured()), trusted.trustedAvailable else { return nil }
        // The verified runtime creates a fresh signed snapshot. First execution
        // on Rosetta can exceed the ordinary five-second probe deadline.
        // Keep that default for native probes and allow a bounded cold launch
        // for just this opt-in, verified engine. Closing the editor still cancels it.
        let media = await EditorMediaProbe.inspect(source: source, using: trusted.ffprobe, inactivityTimeout: 15)
        withExtendedLifetime(trusted) {} // Keep the verified snapshot alive through the subprocess.
        return media
    }

    static func open(source:URL,playback:TrimPlayback,runtime:CompatibilityRuntime?=nil,language:PlayerLanguage = .system,
                     didApply:((HostFrameSelection)->Void)?=nil)throws->CompatibilityWindow{
        let verifiedRuntime = try runtime ?? MP4FlowCompatibilityEngine.shared.configured()
        guard verifiedRuntime.trustedAvailable else { throw TrustedRuntimeError(code: verifiedRuntime.trustedError ?? "TRUSTED_RUNTIME_REJECTED") }
        playback.finishWheelScrub()
        let wasPlaying=playback.isPlaying
        if wasPlaying{playback.togglePlayback()}
        let start=playback.sourcePosition
        do {
            return try CompatibilityWindow.open(source:source,start:start,runtime:verifiedRuntime,language:language){selection in
                guard selection.source==source else{return}
                apply(selection,to:playback)
                didApply?(selection)
            }
        } catch {
            // Controlled failure: restore the pre-existing playback state.
            if wasPlaying{playback.togglePlayback()}
            throw error
        }
    }
    static func apply(_ selection:HostFrameSelection,to playback:TrimPlayback){
        if playback.preview != nil {playback.returnToEditing(at:selection.relativeSeconds)}
        else {playback.seek(to:selection.relativeSeconds)}
    }
}

#endif
