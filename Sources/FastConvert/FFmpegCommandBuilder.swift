import Foundation

/// Pure command construction. No UI state, process ownership or fallback side effects.
enum FFmpegCommandBuilder {
    static func arguments(source: URL, output: URL, info: VideoInfo, preset: ConversionPreset, quality: ConversionQuality, resolution: OutputResolution, trim: ClipRange?, rotation: VideoRotation?, crop: CropRect?, aspectRatio: DisplayAspectRatio?, imageAdjustment: ImageAdjustment, copyVideoAndEncodeAudio: Bool, preferHardwarePipeline: Bool, preferHardwareEncoder: Bool, exportPlan: ExportPlan, trimmedSubtitle: URL? = nil, recoverClipTimeline: Bool = false) -> [String] {
        let preset = exportPlan.encodingPreset(for: preset)
        let exportOptions = exportPlan.options
        // Privacy-first default: never copy source metadata or chapters, which
        // may contain title, author, device, location, or editing information.
        // The optional export setting reverses this mapping; either way it is a
        // container-level copy, so no stream has to be re-encoded.
        // Use the default input queue for local files. FFmpeg 9.1 accepts -thread_queue_size only on outputs.
        var args = ["-hide_banner", "-nostdin", "-y"]
        let segments = exportPlan.segments
        let hardwarePipeline = preferHardwarePipeline && segments == nil && !recoverClipTimeline && exportOptions.subtitles != .burn && canUseVideoToolboxPipeline(info: info, preset: preset, crop: crop, imageAdjustment: imageAdjustment)
        // For H.264/HEVC without CPU-only edits, keep decoded frames inside
        // VideoToolbox all the way to the encoder. This also benefits an
        // original-size conversion: not just resizes.
        if hardwarePipeline {
            args += ["-init_hw_device", "videotoolbox=vt", "-filter_hw_device", "vt", "-hwaccel", "videotoolbox", "-hwaccel_output_format", "videotoolbox_vld"]
            if info.hardwareDisplayRotation != nil {
                // Hardware decoding does not reliably apply display matrices.
                // Clear the input matrix and apply its known transform below;
                // otherwise pixels can stay sideways or the matrix applies twice.
                args += ["-display_rotation:v", "0"]
            }
        }
        // Input seeking decodes from the preceding keyframe and discards pre-roll.
        // Output seeking would decode the entire prefix of a long video.
        if let segments {
            args += segments.inputArguments(source: source)
        } else {
            if let trim {
                args += ["-ss", FFmpegNumber.time(trim.start)]
                if recoverClipTimeline { args += ["-noaccurate_seek"] }
            }
            args += ["-i", source.path]
        }
        if let trimmedSubtitle {
            args += ["-f", "srt", "-i", trimmedSubtitle.path]
        }
        if segments == nil { args += ["-map", "0:\(info.videoStreamSpecifier)"] + exportOptions.audioMaps }
        args += exportOptions.metadataArguments(joinedExport: segments != nil)
        let targetPlan = exportPlan.targetSize
        if let trim {
            args += ["-t", FFmpegNumber.time(trim.end - trim.start)]
        }
        let subtitleMap: [String]
        if exportOptions.subtitles == .keep, let track = exportPlan.subtitle {
            subtitleMap = ["-map", trimmedSubtitle == nil ? "0:\(track.index)" : "\(segments?.parts.count ?? 1):s:0"]
        } else {
            subtitleMap = []
        }
        if copyVideoAndEncodeAudio {
            args += subtitleMap + ["-c:v", "copy"]
            if info.videoCodec?.lowercased() == "hevc" { args += ["-tag:v", "hvc1"] }
            return args + exportPlan.outputArguments + ["-movflags", "+faststart", "-progress", "pipe:1", "-nostats", output.path]
        }
        // Crop coordinates are chosen in the source orientation; rotate before
        // resizing so a selected output height always applies to the final
        // orientation. `transpose_vt` leaves a non-square input SAR unchanged,
        // unlike the CPU transpose filter, so invert it after a 90° turn.
        let editedGeometry = info.geometry(crop: crop, rotation: rotation)
        let rotatedSourceHeight = editedGeometry?.height
        var filters = [crop?.filter].compactMap { $0 }
        if hardwarePipeline, let displayRotation = info.hardwareDisplayRotation {
            filters.append(displayRotation.videoToolboxFilter)
            if displayRotation.swapsDimensions { filters.append("setsar=1/sar") }
        }
        if preset != .remux, let trim {
            if recoverClipTimeline {
                // Extend the frame covering the cut rather than dropping it.
                // Resampling also bounds the duration of the final sample.
                let startsAtCut = info.videoAlreadyStarted(at: trim.start)
                let start = startsAtCut ? ":start_time=0" : ""
                filters.append("fps=fps=\(FFmpegNumber.time(info.openingFrameRecoveryRate))\(start)")
                if !startsAtCut { filters.append("trim=start=0") }
            } else if trim.start > 0, let firstFrameFilter = info.trimmedFirstFrameFilter {
                filters.append(firstFrameFilter)
            }
        }
        if let rotation {
            filters.append(hardwarePipeline ? rotation.videoToolboxFilter : rotation.filter)
            if hardwarePipeline && rotation.swapsDimensions {
                filters.append("setsar=1/sar")
            }
        }
        if let aspectRatio, let size = aspectRatio.outputSize(height: resolution.targetHeight ?? rotatedSourceHeight ?? 0) {
            // A correction intentionally reshapes the complete edited frame.
            // Export square pixels so players agree on the corrected geometry.
            filters.append(hardwarePipeline
                ? "scale_vt=w=\(size.width):h=\(size.height)"
                : "scale=\(size.width):\(size.height):flags=bicubic")
            filters.append("setsar=1")
        } else if let resolutionFilter = resolution.filter(sourceHeight: rotatedSourceHeight, quality: quality, useVideoToolbox: hardwarePipeline, canSkipUnchangedSize: editedGeometry?.canSkipUnchangedSize == true) {
            filters.append(resolutionFilter)
        }
        if preset != .remux, aspectRatio == nil, resolution == .original,
           let editedGeometry,
           !editedGeometry.width.isMultiple(of: 2) || !editedGeometry.height.isMultiple(of: 2) {
            // H.264/HEVC 4:2:0 encoders need even dimensions. Keep every source
            // pixel and its shape; add at most one border pixel instead of
            // cropping content or resampling an otherwise original-size edit.
            filters.append("pad=ceil(iw/2)*2:ceil(ih/2)*2")
        }
        if let adjustmentFilter = imageAdjustment.ffmpegFilter {
            filters.append(info.imageAdjustmentColorNormalization)
            filters.append(adjustmentFilter)
        }
        if let segments {
            args += segments.filterArguments(source: source, info: info, audio: exportPlan.audio.tracks, options: exportOptions, videoFilters: filters)
            args += ["-enc_time_base:v", "1/1000000", "-fps_mode:v", "passthrough"]
        } else {
            filters += exportOptions.burnFilter(source: source, info: info, trim: trim)
            if !filters.isEmpty { args += ["-vf", filters.joined(separator: ",")] }
            if preset != .remux, let timeBase = info.encodingTimeBase {
                args += ["-enc_time_base:v", timeBase]
            }
        }
        args += subtitleMap
        let videoRate = targetPlan?.videoRate ?? info.outputRate(preset: preset, quality: quality, resolution: resolution, sourceHeight: rotatedSourceHeight)
        switch preset {
        case .qualityTop:
            args += preferHardwareEncoder
                ? hardware(codec: "h264_videotoolbox", videoRate: videoRate, keepsVideoToolboxFrames: hardwarePipeline)
                : softwareBitrate(videoRate: videoRate)
        case .h264Cap8:
            args += preferHardwareEncoder
                ? hardware(codec: "h264_videotoolbox", videoRate: videoRate, keepsVideoToolboxFrames: hardwarePipeline)
                : softwareBitrate(videoRate: videoRate)
        case .smartMP4, .smartEnhanceUpscale: preconditionFailure("智能预设必须在探测后解析为具体编码路径")
        case .h264Hardware:
            args += preferHardwareEncoder
                ? hardware(codec: "h264_videotoolbox", videoRate: videoRate, keepsVideoToolboxFrames: hardwarePipeline)
                : softwareBitrate(videoRate: videoRate)
        case .hevcHardware:
            let preserveHDR = (trim != nil || segments != nil) && info.isHDR
            if preferHardwareEncoder {
                args += hardware(codec: "hevc_videotoolbox", videoRate: videoRate, keepsVideoToolboxFrames: hardwarePipeline, pixelFormat: preserveHDR ? "p010le" : "yuv420p")
                if preserveHDR { args += ["-profile:v", "main10"] }
            } else if let targetPlan {
                args += ["-c:v", "libx265", "-preset", quality.targetCompressionPreset, "-b:v", rate(targetPlan.videoRate), "-pix_fmt", "yuv420p"]
            } else {
                args += softwareBitrate(videoRate: videoRate, codec: "libx265", pixelFormat: preserveHDR ? "yuv420p10le" : "yuv420p")
            }
            args += ["-tag:v", "hvc1"]
        case .h264Software:
            if let targetPlan {
                // ABR allocates this approximate budget across the complete
                // file. A live-stream VBV ceiling starves complex scenes and
                // is unnecessary for a local file-size goal.
                args += ["-c:v", "libx264", "-preset", quality.targetCompressionPreset, "-b:v", rate(targetPlan.videoRate), "-pix_fmt", "yuv420p"]
            } else {
                args += ["-c:v", "libx264", "-preset", "veryfast", "-crf", "\(quality.crf)", "-pix_fmt", "yuv420p"]
            }
        case .remux:
            args += ["-c:v", "copy"]
            if info.videoCodec?.lowercased() == "hevc" { args += ["-tag:v", "hvc1"] }
        }
        if !imageAdjustment.isIdentity, preset != .remux {
            // Match the chosen working transfer in both encoder and container;
            // inherited tags must not reinterpret the normalized RGB values.
            args += ["-color_primaries", "bt709", "-color_trc", info.imageAdjustmentWorkingSpace.rawValue, "-colorspace", "bt709", "-color_range", "tv"]
        }
        return args + exportPlan.outputArguments + ["-movflags", "+faststart", "-progress", "pipe:1", "-nostats", output.path]
    }

    static func usesVideoToolboxEncoder(_ preset: ConversionPreset) -> Bool {
        preset == .qualityTop || preset == .h264Cap8 || preset == .h264Hardware || preset == .hevcHardware
    }

    static func canUseVideoToolboxPipeline(info: VideoInfo, preset: ConversionPreset, crop: CropRect?, imageAdjustment: ImageAdjustment) -> Bool {
        usesVideoToolboxEncoder(preset)
            && crop == nil && imageAdjustment.isIdentity
            // Padding is a CPU filter. Avoid an incompatible hardware-frame
            // graph (and a wasted full attempt) for odd-sized encoded input.
            && info.width.map({ $0.isMultiple(of: 2) }) != false
            && info.height.map({ $0.isMultiple(of: 2) }) != false
            && (info.displayRotation == nil || info.displayGeometry != nil)
            && ["h264", "hevc"].contains(info.videoCodec?.lowercased() ?? "")
    }

    private static func hardware(codec: String, videoRate: Int, keepsVideoToolboxFrames: Bool = false, pixelFormat: String = "yuv420p") -> [String] {
        var args = ["-c:v", codec, "-prio_speed", "1", "-b:v", rate(videoRate), "-maxrate", rate(Int(Double(videoRate) * 1.25)), "-bufsize", rate(videoRate * 2)]
        if !keepsVideoToolboxFrames { args += ["-pix_fmt", pixelFormat] }
        return args
    }
    private static func softwareBitrate(videoRate: Int, codec: String = "libx264", pixelFormat: String = "yuv420p") -> [String] {
        ["-c:v", codec, "-preset", "veryfast", "-b:v", rate(videoRate), "-maxrate", rate(Int(Double(videoRate) * 1.25)), "-bufsize", rate(videoRate * 2), "-pix_fmt", pixelFormat]
    }
    private static func rate(_ bits: Int) -> String { "\(max(64, bits / 1_000))k" }
}
