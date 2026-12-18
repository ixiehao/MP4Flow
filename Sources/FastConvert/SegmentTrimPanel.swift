import AppKit
import SwiftUI

struct SegmentTrimPanel: View {
    let selection: SegmentedClip
    let playhead: Double
    let playback: TrimPlayback.Preview?
    let isPlaying: Bool
    let seek: (Double) -> Void
    let setKept: (Bool, Int) -> Void
    let preview: (Int) -> Void

    private var currentIndex: Int {
        if case .segment(let index) = playback { return index }
        return selection.segments.firstIndex { $0.end > playhead } ?? selection.segments.count - 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.format("片段列表 · %d", selection.segments.count))
                .font(AppFont.section)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .accessibilityAddTraits(.isHeader)
            Divider()
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(selection.segments.indices, id: \.self) { index in
                            segmentRow(index)
                                .id(index)
                        }
                    }
                    .padding(6)
                }
                .onAppear { scroll.scrollTo(currentIndex, anchor: .center) }
                .onChange(of: currentIndex) { index in scroll.scrollTo(index, anchor: .center) }
            }
        }
        .background(.background, in: RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.quaternary) }
    }

    private func segmentRow(_ index: Int) -> some View {
        let range = selection.range(at: index)
        let active = index == currentIndex
        let kept = selection.segments[index].isKept
        let playing = playback == .segment(index) && isPlaying
        let rowTint: Color = kept ? .accentColor : .primary
        let rowOpacity = active ? 0.16 : (kept ? 0 : 0.11)
        let rowShape = RoundedRectangle(cornerRadius: 6)
        let previewLabel = L10n.format(playing ? "暂停片段 %d" : "预览片段 %d", index + 1)
        return HStack(spacing: 6) {
            Button { preview(index) } label: {
                TablerIcon(name: playing ? .playerPause : .playerPlay,
                           color: kept ? BrandColor.blue : .secondary)
                    .frame(width: 14, height: 14)
                    .frame(width: 27, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(previewLabel)
            .accessibilityLabel(previewLabel)

            Button { seek(range.start) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.format("片段 %d", index + 1))
                        .font(AppFont.captionMedium)
                        .foregroundStyle(kept ? .primary : .secondary)
                    Text("\(trimTimeText(range.start)) – \(trimTimeText(range.end))")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                }
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L10n.text("跳到片段起点"))
            .accessibilityAddTraits(active ? .isSelected : [])

            Button(L10n.text(kept ? "删除" : "恢复")) { setKept(!kept, index) }
                .buttonStyle(EditorActionButtonStyle(primary: false, height: 24, horizontalPadding: 7, font: AppFont.captionMedium))
                .fixedSize()
                .accessibilityLabel(L10n.format(kept ? "删除片段 %d" : "恢复片段 %d", index + 1))
                .disabled(playback != nil)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(rowTint.opacity(rowOpacity), in: rowShape)
        .overlay {
            if active { rowShape.strokeBorder(rowTint.opacity(0.56)).allowsHitTesting(false) }
        }
    }
}

struct SegmentEditControls: View {
    let selection: SegmentedClip
    let playhead: Double
    let minimumLength: Double
    let canUndo: Bool
    let playback: TrimPlayback.Preview?
    let isPreparingPreview: Bool
    let previewUnavailable: Bool
    let isStepping: Bool
    let frameStepUnavailable: Bool
    let split: (Double) -> Void
    let undo: () -> Void
    let seek: (Double) -> Void
    let step: (Int, Double?) -> Void
    let togglePreview: () -> Void

    @State private var enteredTime: String?
    @FocusState private var isEditingTime: Bool

    private var position: Double? {
        guard let enteredTime else { return playhead }
        return parseSegmentTime(enteredTime, duration: selection.duration)
    }

    private var canSplit: Bool {
        position.flatMap { selection.splitIndex(at: $0, minimumLength: minimumLength) } != nil
    }

    private var isPreviewing: Bool { playback != nil }
    private var editingDisabled: Bool { isPreviewing || isStepping }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                timecodeControl
                    .disabled(editingDisabled)

                Button(L10n.text("添加切点")) {
                    guard let position else { return }
                    split(position)
                    enteredTime = nil
                    isEditingTime = false
                }
                .buttonStyle(EditorActionButtonStyle(primary: true))
                .keyboardShortcut("b", modifiers: .command)
                .disabled(!canSplit || editingDisabled)
                Button(L10n.text("撤销"), action: undo)
                    .buttonStyle(EditorActionButtonStyle(primary: false))
                    .keyboardShortcut("z", modifiers: .command)
                    .disabled(!canUndo || editingDisabled)

                Spacer(minLength: 10)
                Button(L10n.text(isPreviewing ? "返回编辑" : "预览保留片段"), action: togglePreview)
                    .buttonStyle(EditorActionButtonStyle(primary: false))
                    .fixedSize()
                    .disabled((!isPreviewing && !selection.isValid) || isStepping)
            }

            Text(hint)
                .font(AppFont.caption)
                .foregroundStyle(selection.keptCount == 0 || (enteredTime != nil && position == nil) ? Color.red : Color.secondary)
                .frame(maxWidth: .infinity, minHeight: 27, alignment: .topLeading)
                .accessibilityIdentifier("segment-editor-hint")
        }
        .onChange(of: playhead) { _ in
            if !isEditingTime { enteredTime = nil }
        }
        .task(id: enteredTime) {
            guard enteredTime != nil, !editingDisabled, let position else { return }
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled else { return }
            seek(position)
        }
        .onChange(of: isPreviewing) { _ in
            enteredTime = nil
            isEditingTime = false
        }
    }

    private var timecodeControl: some View {
        HStack(spacing: 7) {
            Text(L10n.text("切点时间"))
                .font(AppFont.captionMedium)
                .foregroundStyle(.secondary)
                .fixedSize()
                .accessibilityHidden(true)

            HStack(spacing: 2) {
                EditorFrameStepButton(title: "−5", label: "后退 5 帧",
                                      isEnabled: (position ?? 0) > 0.0005, showsBorder: false) {
                    stepFromField(-5)
                }
                TextField(L10n.text("切点时间"), text: Binding(
                    get: { enteredTime ?? trimTimeText(playhead) },
                    set: { enteredTime = $0 }
                ))
                .labelsHidden()
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .frame(width: 104)
                .focused($isEditingTime)
                .accessibilityLabel(L10n.text("切点时间"))
                .help(L10n.text("输入秒数或时间码，画面随之定位。"))
                .onSubmit {
                    if let position { seek(position); enteredTime = nil; isEditingTime = false }
                }
                EditorFrameStepButton(title: "+5", label: "前进 5 帧",
                                      isEnabled: position.map { $0 < selection.duration - 0.0005 } == true,
                                      showsBorder: false) {
                    stepFromField(5)
                }
            }
            .padding(.horizontal, 3)
            .frame(height: 32)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(isEditingTime ? Color.accentColor : Color(nsColor: .separatorColor).opacity(0.65))
            }
        }
    }

    private func stepFromField(_ count: Int) {
        step(count, enteredTime == nil ? nil : position)
        enteredTime = nil
        isEditingTime = false
    }

    private var hint: String {
        if frameStepUnavailable { return L10n.text("当前视频无法逐帧定位。") }
        if previewUnavailable { return L10n.text("无法加载剪辑预览") }
        if isPreparingPreview { return L10n.text("正在加载视频预览") }
        if case .segment(let index) = playback { return L10n.format("正在预览片段 %d。", index + 1) }
        if isPreviewing { return L10n.text("正在预览保留片段。") }
        if selection.keptCount == 0 { return L10n.text("至少保留一个片段。") }
        if enteredTime != nil && position == nil { return L10n.text("请输入视频范围内的秒数或时间码。") }
        if enteredTime != nil && !canSplit { return L10n.text("切点需与片段边缘至少相隔一帧。") }
        if selection.segments.count == SegmentedClip.maximumSegmentCount { return L10n.text("已达到片段数量上限。") }
        return L10n.text("拖动时间轴或输入时间定位。蓝色保留，灰色删除。")
    }
}

struct EditorFrameStepButton: View {
    let title: String
    let label: String
    let isEnabled: Bool
    var showsBorder = true
    let action: () -> Void
    @Environment(\.isEnabled) private var isParentEnabled
    @State private var isHovered = false

    var body: some View {
        let active = isEnabled && isParentEnabled
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .frame(width: 32, height: 28)
                .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .foregroundStyle(active ? BrandColor.blue : Color.secondary.opacity(0.48))
        .background {
            if isHovered && active {
                RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(0.11))
            } else if showsBorder {
                RoundedRectangle(cornerRadius: 6).fill(.background)
            }
        }
        .overlay {
            if showsBorder { RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary) }
        }
        .onHover { isHovered = $0 }
        .help(L10n.text(label))
        .accessibilityLabel(L10n.text(label))
        .disabled(!isEnabled)
    }
}

/// A native slider keeps the mouse, keyboard and VoiceOver behavior while
/// showing the playhead and, when editing multiple segments, the kept intervals.
struct TrimPlayheadSlider: NSViewRepresentable {
    let selection: SegmentedClip?
    let value: Double
    let duration: Double
    let seek: (Double) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSSlider {
        let slider = NSSlider()
        slider.cell = PlayheadSliderCell()
        slider.isContinuous = true
        slider.target = context.coordinator
        slider.action = #selector(Coordinator.scrub(_:))
        return slider
    }

    func updateNSView(_ slider: NSSlider, context: Context) {
        context.coordinator.seek = seek
        slider.minValue = 0
        slider.maxValue = duration
        slider.doubleValue = value
        slider.isEnabled = context.environment.isEnabled
        slider.setAccessibilityLabel(L10n.text("播放进度"))
        slider.toolTip = L10n.text("播放进度")
        if let cell = slider.cell as? PlayheadSliderCell {
            cell.selection = selection
            slider.needsDisplay = true
        }
    }

    @MainActor final class Coordinator: NSObject {
        var seek: ((Double) -> Void)?
        @objc func scrub(_ sender: NSSlider) { seek?(sender.doubleValue) }
    }

    private final class PlayheadSliderCell: NSSliderCell {
        var selection: SegmentedClip?

        private func trackRect(_ rect: NSRect, flipped: Bool) -> NSRect {
            // AppKit keeps the center of the knob half its width inside each end.
            let inset = min(knobRect(flipped: flipped).width / 2, rect.width / 2)
            let centerY = rect.midY + (flipped ? -4 : 4)
            return NSRect(x: rect.minX + inset, y: centerY - 4, width: rect.width - 2 * inset, height: 8)
        }

        override func drawBar(inside rect: NSRect, flipped: Bool) {
            let track = trackRect(rect, flipped: flipped)
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSBezierPath(roundedRect: track, xRadius: 4, yRadius: 4).addClip()
            NSColor(white: 0.88, alpha: 1).setFill()
            track.fill()
            guard maxValue > 0 else { return }

            NSColor(BrandColor.blue).setFill()
            guard let selection else {
                NSRect(x: track.minX, y: track.minY,
                       width: track.width * doubleValue / maxValue, height: track.height).fill()
                return
            }
            for index in selection.segments.indices where selection.segments[index].isKept {
                let range = selection.range(at: index)
                NSRect(x: track.minX + track.width * range.start / maxValue, y: track.minY,
                       width: track.width * range.duration / maxValue, height: track.height).fill()
            }
            NSColor(BrandColor.surface).setFill()
            for marker in selection.segments.dropLast() where marker.end < maxValue {
                NSRect(x: track.minX + track.width * marker.end / maxValue - 0.5,
                       y: track.minY, width: 1, height: track.height).fill()
            }
        }

        override func drawKnob(_ knobRect: NSRect) {
            let flipped = controlView?.isFlipped ?? true
            let track = trackRect(barRect(flipped: flipped), flipped: flipped)
            let down: CGFloat = flipped ? 1 : -1
            let tip = (flipped ? track.maxY : track.minY) + 1.5 * down
            let base = tip + 9 * down
            let x = maxValue > 0 ? track.minX + track.width * doubleValue / maxValue : knobRect.midX
            let triangle = NSBezierPath()
            triangle.move(to: NSPoint(x: x, y: tip))
            triangle.line(to: NSPoint(x: x - 7, y: base))
            triangle.line(to: NSPoint(x: x + 7, y: base))
            triangle.close()
            (isEnabled ? NSColor(BrandColor.blue) : NSColor.disabledControlTextColor).setFill()
            triangle.fill()
        }
    }
}

func trimTimeText(_ seconds: Double) -> String {
    let milliseconds = Int64(exactly: (max(0, seconds) * 1000).rounded()) ?? 0
    return String(format: "%02lld:%02lld:%02lld.%03lld", milliseconds / 3_600_000, (milliseconds / 60_000) % 60, (milliseconds / 1000) % 60, milliseconds % 1000)
}

func parseSegmentTime(_ text: String, duration: Double) -> Double? {
    let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
    let fields = normalized.split(separator: ":", omittingEmptySubsequences: false)
    guard (1...3).contains(fields.count) else { return nil }
    var seconds = 0.0
    for (index, field) in fields.enumerated() {
        let isLast = index == fields.count - 1
        guard field.allSatisfy({ "0123456789".contains($0) || (isLast && $0 == ".") }),
              let value = Double(field), value.isFinite, value >= 0,
              index == 0 || value < 60 else { return nil }
        seconds = seconds * 60 + value
    }
    guard seconds.isFinite, seconds <= duration else { return nil }
    return seconds
}
