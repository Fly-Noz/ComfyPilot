import PhotosUI
import SwiftUI

/// MiniMax H3 Director 专用卡片。规则对齐安卓 `DirectorOverviewCard`：
/// 摘要常驻显示，原始 59 个输入收进「高级参数」，分镜卡片内可改提示词、时长、顺序与首尾帧。
struct DirectorCard: View {
    let node: WorkflowNode
    let palette: SpectrumPalette
    let advanced: Bool
    let onToggleAdvanced: () -> Void
    let onExpandNode: () -> Void

    @EnvironmentObject private var store: SessionStore
    @State private var promptDrafts: [String: String] = [:]
    @State private var promptBases: [String: String] = [:]
    @State private var pickerTarget: ImageTarget?
    @State private var pickedItem: PhotosPickerItem?
    @State private var pendingDelete: DirectorSegment?

    private struct ImageTarget: Identifiable {
        let field: WorkflowField
        let label: String
        var id: String { field.id }
    }

    private var canEdit: Bool { node.reachable && node.enabled }

    var body: some View {
        Group {
            if let director = node.director {
                card(director)
            }
        }
    }

    @ViewBuilder
    private func card(_ director: DirectorTimeline) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text("Director")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.accentInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accent))
                Text(director.taskType.isEmpty ? "视频分镜" : director.taskType)
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                metric("\(director.width)×\(director.height)")
                metric("\(director.totalFrames) 帧")
                metric(formatDuration(Double(director.totalFrames) / max(director.frameRate, 1)))
                metric("\(director.segments.count) 个分镜")
            }

            ForEach(director.segments) { segment in
                segmentCard(segment)
            }

            GhostButton(
                title: "新建空白分镜",
                palette: palette,
                height: 32,
                enabled: canEdit
            ) {
                addSegment()
            }
            .accessibilityIdentifier("director-add-segment")

            HStack(spacing: 6) {
                metric("CFG \(fieldText("cfg"))")
                metric("Seed \(fieldText("seed"))")
                metric("\(fieldText("steps")) 步")
            }
            HStack(spacing: 6) {
                metric(fieldText("sampler"))
                metric(fieldText("scheduler"))
            }

            GhostButton(
                title: advanced ? "收起高级参数" : "高级参数 / 原始 JSON",
                palette: palette,
                height: 34
            ) {
                onExpandNode()
                onToggleAdvanced()
            }
            .accessibilityIdentifier("director-advanced")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.card))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(palette.accentBorder, lineWidth: 1)
        )
        // 不能给容器加 accessibilityIdentifier：SwiftUI 会把它向下传播，
        // 覆盖分镜按钮自己的标识（与蒙版画布踩过的坑一样）。
        .photosPicker(
            isPresented: Binding(
                get: { pickerTarget != nil },
                set: { presented in
                    if !presented {
                        pickerTarget = nil
                        pickedItem = nil
                    }
                }
            ),
            selection: $pickedItem,
            matching: .images
        )
        .onChange(of: pickedItem) { _, item in
            let target = pickerTarget
            Task {
                var data: Data?
                if let item { data = try? await item.loadTransferable(type: Data.self) }
                await MainActor.run {
                    if let data, let target {
                        store.uploadImage(data: data, filename: "photo.jpg", field: target.field)
                    }
                    self.pickerTarget = nil
                    self.pickedItem = nil
                }
            }
        }
        // 与安卓一致：删除分镜会连带移除 keyframes/shots 并重算后续起点，先让用户确认。
        .alert("删除这个分镜？", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDelete = nil }
            Button("删除", role: .destructive) {
                if let target = pendingDelete { remove(target) }
                pendingDelete = nil
            }
        } message: {
            Text("会从分镜列表和 keyframes/shots 中移除，并重算后续起点。")
        }
    }

    @ViewBuilder
    private func segmentCard(_ segment: DirectorSegment) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("分镜 \(segment.index + 1)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.text)
                Text("\(segment.startFrame)–\(segment.endFrame) 帧 · \(formatDuration(segment.durationSec))")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(palette.textDim)
                    .lineLimit(1)
                Spacer(minLength: 0)
                chip("−1s", tint: palette.accent, id: "director-duration-minus-\(segment.index)") {
                    changeDuration(segment, delta: -1)
                }
                chip("+1s", tint: palette.accent, id: "director-duration-plus-\(segment.index)") {
                    changeDuration(segment, delta: 1)
                }
                if segment.continuityFromPrev {
                    Text("接续上段")
                        .font(.system(size: 9))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentSoft))
                }
            }

            TextEditor(text: Binding(
                get: { promptText(segment) },
                set: { promptDrafts[segment.stableKey] = $0 }
            ))
            .font(.system(size: 12))
            .foregroundStyle(palette.text)
            .scrollContentBackground(.hidden)
            .frame(minHeight: 56)
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(palette.cardStrong)
            )
            .accessibilityIdentifier("director-prompt-\(segment.index)")

            HStack(spacing: 8) {
                GhostButton(
                    title: promptDirty(segment)
                        ? "保存提示词"
                        : (promptBases[segment.stableKey] == nil ? "提示词未修改" : "提示词已保存"),
                    palette: palette,
                    height: 30,
                    enabled: promptDirty(segment)
                ) {
                    savePrompt(segment)
                }
                .accessibilityIdentifier("director-save-prompt-\(segment.index)")
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                imageAction(
                    segment,
                    path: segment.startImagePath,
                    current: segment.startImage,
                    label: "首帧",
                    id: "director-start-image-\(segment.index)"
                )
                imageAction(
                    segment,
                    path: segment.endImagePath,
                    current: segment.endImage,
                    label: "尾帧",
                    id: "director-end-image-\(segment.index)"
                )
            }

            HStack(spacing: 6) {
                chip("上移", tint: palette.textMuted, id: "director-move-up-\(segment.index)") {
                    move(segment, delta: -1)
                }
                chip("下移", tint: palette.textMuted, id: "director-move-down-\(segment.index)") {
                    move(segment, delta: 1)
                }
                chip("复制", tint: palette.accent, id: "director-duplicate-\(segment.index)") {
                    duplicate(segment)
                }
                chip("删除", tint: palette.err, id: "director-delete-\(segment.index)") {
                    pendingDelete = segment
                }
                Spacer(minLength: 0)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.cardStrong))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    private func metric(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9.5, design: .monospaced))
            .foregroundStyle(palette.textMuted)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Capsule().fill(palette.cardStrong))
    }

    private func chip(
        _ title: String,
        tint: Color,
        id: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(palette.card))
        }
        .buttonStyle(.plain)
        .disabled(!canEdit)
        .opacity(canEdit ? 1 : 0.45)
        .accessibilityIdentifier(id)
    }

    private func imageAction(
        _ segment: DirectorSegment,
        path: [String],
        current: String?,
        label: String,
        id: String
    ) -> some View {
        let field = node.fields.first {
            $0.nestedParentInput == "timeline_data" && $0.nestedPath == path
        }
        let shown = current?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return VStack(alignment: .leading, spacing: 3) {
            Text("\(label)：\(shown.isEmpty ? "未设置" : shown)")
                .font(.system(size: 9.5))
                .foregroundStyle(shown.isEmpty ? palette.textDim : palette.textMuted)
                .lineLimit(1)
                .truncationMode(.middle)
            GhostButton(
                title: shown.isEmpty ? "选择\(label)" : "更换\(label)",
                palette: palette,
                height: 30,
                enabled: canEdit && field != nil
            ) {
                if let field { pickerTarget = ImageTarget(field: field, label: label) }
            }
            .accessibilityIdentifier(id)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 编辑动作

    private func timelineText() -> String? {
        if let override = store.overrideText(nodeId: node.id, inputName: "timeline_data") {
            return override
        }
        return node.fields.first { $0.inputName == "timeline_data" && !$0.isNestedImageUpload }?.valueText
    }

    private func fieldText(_ name: String) -> String {
        if let override = store.overrideText(nodeId: node.id, inputName: name) {
            return override
        }
        return node.fields.first { $0.inputName == name }?.valueText ?? ""
    }

    private func apply(_ updated: String?) {
        guard let updated else { return }
        store.setOverrides(nodeId: node.id, values: ["timeline_data": updated])
        promptDrafts = [:]
        promptBases = [:]
    }

    private func promptText(_ segment: DirectorSegment) -> String {
        promptDrafts[segment.stableKey] ?? segment.prompt
    }

    private func promptBase(_ segment: DirectorSegment) -> String {
        promptBases[segment.stableKey] ?? segment.prompt
    }

    private func promptDirty(_ segment: DirectorSegment) -> Bool {
        promptText(segment) != promptBase(segment)
    }

    private func savePrompt(_ segment: DirectorSegment) {
        guard let base = timelineText(),
              let updated = DirectorTimelineEditor.updatePrompt(
                  base,
                  segmentIndex: segment.index,
                  segmentId: segment.id,
                  prompt: promptText(segment)
              ) else { return }
        store.setOverrides(nodeId: node.id, values: ["timeline_data": updated])
        promptBases[segment.stableKey] = promptText(segment)
    }

    private func changeDuration(_ segment: DirectorSegment, delta: Int) {
        guard canEdit, let base = timelineText() else { return }
        // 按实际帧数换算，避免 durationSec 显示值四舍五入后调整把 124 帧改成 144 帧。
        let fps = max(node.director?.frameRate ?? 24.0, 1.0)
        let exactSeconds = Double(segment.endFrame - segment.startFrame) / fps
        let seconds = max(exactSeconds + Double(delta), 1.0 / fps)
        apply(DirectorTimelineEditor.updateDuration(
            base,
            segmentIndex: segment.index,
            segmentId: segment.id,
            seconds: seconds
        ))
    }

    private func move(_ segment: DirectorSegment, delta: Int) {
        guard canEdit, let base = timelineText() else { return }
        apply(DirectorTimelineEditor.moveSegment(base, segmentIndex: segment.index, delta: delta))
    }

    private func remove(_ segment: DirectorSegment) {
        guard canEdit, let base = timelineText() else { return }
        apply(DirectorTimelineEditor.deleteSegment(base, segmentIndex: segment.index))
    }

    private func duplicate(_ segment: DirectorSegment) {
        guard canEdit, let base = timelineText() else { return }
        apply(DirectorTimelineEditor.duplicateSegment(base, segmentIndex: segment.index))
    }

    private func addSegment() {
        guard canEdit, let base = timelineText(),
              let segments = node.director?.segments else { return }
        let last = max(segments.count - 1, 0)
        apply(DirectorTimelineEditor.addBlankSegment(base, segmentIndex: last))
    }

    private func formatDuration(_ seconds: Double) -> String {
        seconds <= 0 ? "—" : String(format: "%.1f 秒", seconds)
    }
}
