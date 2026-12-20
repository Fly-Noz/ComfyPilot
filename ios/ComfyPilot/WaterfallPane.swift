import Foundation
import SwiftUI
import UIKit

private let waterfallWindowSize = 3
private let waterfallTailTolerance = 10
private let waterfallCooldownSeconds = 1.2
/// 最多渲染多少张；超出的老图只是不画，任务本身仍在内存/历史里。
private let waterfallMaxRender = 200
/// 最近 8 个任务里失败到这么多，就当是真故障停手（偶发失败不计数）。
private let waterfallFailStreakLimit = 5

/// 瀑布流批量生图：两列、自动补提交、队列窗口封顶 3 个未完成任务。
/// 对齐 Android `WaterfallPane.kt`：生成张数、逐任务采样预览、熔断与尾距判断。
struct WaterfallPane: View {
    let palette: SpectrumPalette
    let workflowPath: String
    @Binding var auto: Bool
    /// 本次生成张数；0 表示不限。
    @Binding var target: Int
    /// 本次剩余可提交张数；0 表示不限或已满。
    @Binding var remaining: Int
    /// 有种子字段被设成「固定」时为 true：连续出图会重复，界面给出提示。
    let deterministicSeed: Bool
    /// 开始且视野不在尾部时，让外层滚动到最新卡片。
    var onScrollToTail: (() -> Void)?
    @EnvironmentObject private var store: SessionStore
    @Environment(\.scenePhase) private var scenePhase

    @State private var error = ""
    @State private var clearedAtMs: Int64 = 0
    @State private var viewing: TaskRow?
    /// 切到后台暂停补提交，已提交任务继续跑；回到前台继续。
    @State private var isForeground = true
    /// 当前视野里出现过的任务 id。用稳定 id 而不是索引：清空/删除图后
    /// 索引会平移，按索引记会让尾距算错、卡片身份也不稳。
    @State private var visibleTaskIds: Set<String> = []
    @State private var lastSubmitAt = Date.distantPast
    /// 提交闸门：一次提交还没在状态里落地时，不让重启/重绘再提交一次。
    @State private var submitGate = false
    /// 每个运行中任务保留最后一帧：采样帧优先给当前命中 promptId 的任务，
    /// 其他任务继续显示自己上一帧，不退回“等待采样”。
    @State private var lastPreviews: [String: UIImage] = [:]
    @State private var batchId = ""


    private var tasks: [TaskRow] {
        store.snapshot.tasks
            .filter { WaterfallMark.sourcePath(of: $0.workflowPath) == workflowPath }
            .sorted { $0.createdAtMs < $1.createdAtMs }
    }

    private var activeTasks: [TaskRow] { tasks.filter { $0.isActive } }

    private func isDropped(_ task: TaskRow) -> Bool {
        !task.isActive && (
            task.state == "Failed" || task.state == "Cancelled" || task.state == "Unknown"
        )
    }

    private var shownTasks: [TaskRow] {
        tasks.filter { task in
            if isDropped(task) { return false }
            if task.state == "Completed" && task.updatedAtMs <= clearedAtMs {
                return false
            }
            return true
        }
    }

    private var droppedCount: Int { tasks.filter { isDropped($0) }.count }

    /// 最多渲染最近 200 张，避免长批次一次铺满视图。
    private var visibleTasks: [TaskRow] {
        shownTasks.count > waterfallMaxRender
            ? Array(shownTasks.suffix(waterfallMaxRender))
            : shownTasks
    }

    private var renderOffset: Int { shownTasks.count - visibleTasks.count }

    private var doneCount: Int {
        shownTasks.filter { !$0.isActive && $0.artifacts.contains { $0.isImage } }.count
    }

    private var tailDistance: Int {
        let total = shownTasks.count
        guard total > 0 else { return 0 }
        var lastVisible = -1
        for (index, task) in shownTasks.enumerated() where visibleTaskIds.contains(task.id) {
            lastVisible = index
        }
        return total - 1 - lastVisible
    }

    private var queueText: String {
        let active = activeTasks
        guard !active.isEmpty else { return "" }
        let running = active.filter { $0.state == "Running" || $0.state == "Submitting" }.count
        let queued = active.filter { $0.state == "Queued" }.count
        return "运行 \(running) · 排队 \(queued)"
    }

    private var batchText: String {
        target > 0 ? "本次 \(max(target - remaining, 0))/\(target)" : "不限张数"
    }

    private var tailFailedCount: Int {
        tasks.suffix(8).filter { $0.state == "Failed" }.count
    }

    private var activePreviewIds: [String] {
        activeTasks.compactMap { $0.promptId.isEmpty ? nil : $0.promptId }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GlassCard(palette: palette, padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 7) {
                                Text("本次产出")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(palette.text)
                                SpectrumPill(
                                    text: auto ? "自动提交中" : "已停止",
                                    palette: palette,
                                    tone: auto ? .ok : .neutral
                                )
                            }
                            Text("已出 \(doneCount) 张 · \(batchText)")
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(palette.textDim)
                            if !queueText.isEmpty {
                                Text(queueText)
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(palette.textDim)
                            }
                        }
                        Spacer(minLength: 0)
                        if auto {
                            GhostButton(
                                title: "停止",
                                palette: palette,
                                height: 40,
                                selected: true
                            ) {
                                error = ""
                                auto = false
                            }
                        } else {
                            GradientButton(
                                title: "开始",
                                palette: palette,
                                height: 40,
                                expand: false
                            ) {
                                startAuto()
                            }
                            .frame(width: 92)
                        }
                    }

                    HStack(spacing: 8) {
                        Text("生成张数")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.textMuted)
                        Spacer(minLength: 0)
                        ForEach([10, 20, 50, 100, 0], id: \.self) { value in
                            countChip(value)
                        }
                    }

                    HStack(spacing: 6) {
                        GhostButton(
                            title: "清空图",
                            palette: palette,
                            height: 32,
                            enabled: shownTasks.contains { !$0.isActive }
                        ) {
                            clearedAtMs = Int64(Date().timeIntervalSince1970 * 1000)
                            batchId = ""
                        }
                        GhostButton(
                            title: "取消排队",
                            palette: palette,
                            height: 32,
                            enabled: !activeTasks.isEmpty
                        ) {
                            activeTasks.forEach { store.cancel($0) }
                        }
                        Spacer(minLength: 0)
                        if droppedCount > 0 {
                            Text("已跳过 \(droppedCount)")
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(palette.textDim)
                        }
                    }
                    if deterministicSeed {
                        Text("种子已设成「固定」，连跑会出重复图；请把种子改回「每次随机」")
                            .font(.system(size: 10))
                            .foregroundStyle(palette.warn)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !error.isEmpty {
                        Text(error)
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.err)
                    }
                    if store.snapshot.isConnected && store.workflowView?.canSubmit != true {
                        Text("工作流还没有就绪，暂时不能自动提交")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.warn)
                    }
                }
            }
            if shownTasks.isEmpty {
                GlassCard(palette: palette, padding: 20) {
                    VStack(spacing: 6) {
                        Text(clearedAtMs > 0 ? "已清空本次结果" : "还没有提交")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.text)
                        Text("点「开始」后自动保持最多 3 个未完成的任务。\n滑到上方会暂停补提交，回到末尾继续。")
                            .font(.system(size: 10.5))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(palette.textDim)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    column(parity: 0)
                    column(parity: 1)
                }
            }
        }
        .id("waterfall-tail")
        .onReceive(store.$previewImage) { image in
            guard let image else { return }
            rememberPreview(image)
        }
        .onChange(of: activePreviewIds) { _, _ in
            prunePreviews()
        }
        .onAppear {
            isForeground = scenePhase == .active
            if let image = store.previewImage { rememberPreview(image) }
        }
        .onChange(of: scenePhase) { _, phase in
            isForeground = phase == .active
        }
        .task(id: auto) {
            guard auto else { return }
            while auto && !Task.isCancelled {
                if !isForeground {
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    continue
                }
                if !store.snapshot.isConnected {
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    continue
                }
                // 熔断：连续失败太多说明是真出问题了（模型/显存/参数），停下来报一声。
                if tailFailedCount >= waterfallFailStreakLimit {
                    error = "最近 8 张里失败了 \(tailFailedCount) 张（多半是模型或显存问题），已停止自动提交"
                    auto = false
                    break
                }
                if target > 0 && remaining <= 0 {
                    auto = false
                    break
                }
                let now = Date()
                if activeTasks.count < waterfallWindowSize,
                   tailDistance <= waterfallTailTolerance,
                   !submitGate,
                   now.timeIntervalSince(lastSubmitAt) >= waterfallCooldownSeconds {
                    lastSubmitAt = now
                    submitGate = true
                    let before = store.snapshot.tasks.count
                    if batchId.isEmpty { batchId = newBatchId() }
                    if let message = store.submitWaterfall(batchId: batchId) {
                        submitGate = false
                        error = message
                        auto = false
                        break
                    }
                    if target > 0 {
                        remaining = max(remaining - 1, 0)
                        if remaining <= 0 {
                            submitGate = false
                            auto = false
                            break
                        }
                    }
                    // 给状态机一点时间把新任务落进快照：没涨说明这次没生效，别一直空转。
                    var added = false
                    for _ in 0..<6 {
                        try? await Task.sleep(nanoseconds: 300_000_000)
                        if Task.isCancelled {
                            // 中途停止/切走时复位闸门，否则下次开始时会被卡住。
                            submitGate = false
                            return
                        }
                        if store.snapshot.tasks.count > before {
                            added = true
                            break
                        }
                    }
                    submitGate = false
                    if !added {
                        error = "提交没有生效，已停止自动提交"
                        auto = false
                        break
                    }
                }
                try? await Task.sleep(nanoseconds: 350_000_000)
            }
        }
        .sheet(item: $viewing) { task in
            ArtifactViewer(
                task: task,
                baseUrl: store.snapshot.baseUrl,
                palette: palette,
                tasks: shownTasks
            )
        }
    }

    private func startAuto() {
        error = ""
        if target > 0 && remaining <= 0 {
            remaining = target
        }
        if batchId.isEmpty || (target > 0 && remaining == target) {
            batchId = newBatchId()
        }
        if tailDistance > waterfallTailTolerance && !visibleTasks.isEmpty {
            onScrollToTail?()
        }
        auto = true
    }

    private func countChip(_ value: Int) -> some View {
        let selected = target == value
        return Button {
            guard !auto else { return }
            if value != target { batchId = "" }
            target = value
            remaining = value
            error = ""
        } label: {
            Text(value == 0 ? "不限" : "\(value)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(selected ? palette.accent : palette.textMuted)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(selected ? palette.accentSoft : palette.card))
                .overlay(
                    Capsule().stroke(selected ? palette.accentBorder : palette.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("waterfall-count-\(value == 0 ? "unlimited" : "\(value)")")
    }

    private func newBatchId() -> String {
        "w\(String(Int(Date().timeIntervalSince1970 * 1000), radix: 36))\(UUID().uuidString.prefix(4))"
    }

    /// 记录当前采样帧到命中的运行中任务，并清掉已不在队列里的缓存。
    private func rememberPreview(_ image: UIImage) {
        let activeIds = Set(activePreviewIds)
        var targetId = store.snapshot.previewPromptId
        if targetId.isEmpty {
            targetId = activeTasks.first {
                !$0.promptId.isEmpty && ($0.state == "Running" || $0.state == "Submitting")
            }?.promptId ?? ""
        }
        if !targetId.isEmpty && activeIds.contains(targetId) {
            lastPreviews[targetId] = image
        }
        for key in Array(lastPreviews.keys) where !activeIds.contains(key) {
            lastPreviews.removeValue(forKey: key)
        }
    }

    private func prunePreviews() {
        let valid = Set(activePreviewIds)
        guard lastPreviews.keys.contains(where: { !valid.contains($0) }) else { return }
        lastPreviews = lastPreviews.filter { valid.contains($0.key) }
    }

    private func previewFor(_ task: TaskRow) -> UIImage? {
        if let current = store.previewImage,
           store.snapshot.previewPromptId.isEmpty || store.snapshot.previewPromptId == task.promptId {
            return current
        }
        if !task.promptId.isEmpty {
            return lastPreviews[task.promptId]
        }
        return nil
    }

    private struct ColumnCell: Identifiable {
        let index: Int
        let task: TaskRow
        var id: String { task.id }
    }

    private func columnItems(parity: Int) -> [ColumnCell] {
        visibleTasks.enumerated().compactMap { offset, task in
            guard offset % 2 == parity else { return nil }
            return ColumnCell(index: offset, task: task)
        }
    }

    @ViewBuilder
    private func column(parity: Int) -> some View {
        LazyVStack(spacing: 8) {
            ForEach(columnItems(parity: parity)) { cell in
                let task = cell.task
                card(task: task, index: renderOffset + cell.index + 1)
                    .onAppear { visibleTaskIds.insert(task.id) }
                    .onDisappear { visibleTaskIds.remove(task.id) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func card(task: TaskRow, index: Int) -> some View {
        if task.isActive {
            pendingCard(task: task, index: index)
        } else {
            resultCard(task: task, index: index)
        }
    }

    private func pendingCard(task: TaskRow, index: Int) -> some View {
        let frame = previewFor(task)
        return VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(palette.cardStrong)
                if let frame {
                    Image(uiImage: frame)
                        .resizable()
                        .scaledToFill()
                } else {
                    Text(task.state == "Queued" ? "等待执行" : "等待采样画面…")
                        .font(.system(size: 9.5))
                        .foregroundStyle(palette.textDim)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 108)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack {
                Text("#\(index)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(palette.textDim)
                Spacer(minLength: 0)
                SpectrumPill(
                    text: stateLabel(task),
                    palette: palette,
                    tone: stateTone(task)
                )
            }
            Text(progressLabel(task))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.textMuted)
            SpectrumProgress(fraction: task.percent / 100, palette: palette, height: 3)
            Text(task.elapsedText(nowMs: Int64(Date().timeIntervalSince1970 * 1000)))
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(palette.textDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .frame(minHeight: 132, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.card).opacity(0.72))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.border, lineWidth: 1))
    }

    private func resultCard(task: TaskRow, index: Int) -> some View {
        let image = task.artifacts.first { $0.isImage }
        return VStack(alignment: .leading, spacing: 0) {
            if let image {
                WaterfallRemoteImage(url: viewURL(image))
            } else {
                Text(emptyResultText(task))
                    .font(.system(size: 10.5))
                    .foregroundStyle(task.state == "Failed" ? palette.err : palette.textDim)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: 96)
            }
            HStack {
                Text("#\(index)")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(palette.textDim)
                Spacer(minLength: 0)
                Text(task.elapsedText(nowMs: Int64(Date().timeIntervalSince1970 * 1000)))
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(palette.textDim)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
        }
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture { viewing = task }
    }

    private func emptyResultText(_ task: TaskRow) -> String {
        switch task.state {
        case "Failed":
            let detail = (task.error ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if let first = detail.split(separator: "\n").first, !first.isEmpty {
                return String(first.prefix(60))
            }
            return "任务失败"
        case "Unknown":
            return "结果未知，正在补查服务端历史"
        case "Cancelled":
            return "已取消"
        default:
            return store.snapshot.baseUrl.isEmpty ? "未连接，取不到图" : "这次没有图像输出"
        }
    }

    private func stateLabel(_ task: TaskRow) -> String {
        switch task.state {
        case "Submitting": return "提交中"
        case "Queued": return "排队"
        case "Running": return "采样中"
        default: return "进行中"
        }
    }

    private func stateTone(_ task: TaskRow) -> PillTone {
        switch task.state {
        case "Running": return .ok
        case "Queued": return .warn
        default: return .neutral
        }
    }

    private func progressLabel(_ task: TaskRow) -> String {
        if task.percent > 0 {
            return "\(Int(task.percent))%"
        }
        return task.node.isEmpty ? "等待首步" : "节点 \(task.node)"
    }

    private func viewURL(_ artifact: ArtifactRef) -> URL? {
        let base = store.snapshot.baseUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !base.isEmpty else { return nil }
        return URL(string: base + artifact.path)
    }
}

/// 按图片真实宽高比排版，避免加载完成时瀑布流跳动。
private struct WaterfallRemoteImage: View {
    let url: URL?
    @State private var image: UIImage?
    @State private var ratio: CGFloat = 0.75

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                RoundedRectangle(cornerRadius: 0)
                    .fill(Color.clear)
                    .overlay(ProgressView())
            }
        }
        .aspectRatio(ratio, contentMode: .fit)
        .clipped()
        .task(id: url) {
            guard let url else { return }
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let loaded = UIImage(data: data) else { return }
            image = loaded
            if loaded.size.height > 0 {
                ratio = loaded.size.width / loaded.size.height
            }
        }
    }
}
