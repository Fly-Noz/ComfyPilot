import Foundation
import SwiftUI
import UIKit

private let waterfallWindowSize = 3
private let waterfallTailTolerance = 10
private let waterfallCooldownSeconds = 1.3

/// 瀑布流批量生图：两列、自动补提交、队列窗口封顶 3 个未完成任务。
struct WaterfallPane: View {
    let palette: SpectrumPalette
    let workflowPath: String
    @Binding var auto: Bool
    @EnvironmentObject private var store: SessionStore

    @State private var error = ""
    @State private var clearedAtMs: Int64 = 0
    @State private var viewing: TaskRow?
    @State private var visibleIndices: Set<Int> = []
    @State private var lastSubmitAt = Date.distantPast

    private var marker: String { WaterfallMark.path(of: workflowPath) }

    private var tasks: [TaskRow] {
        store.snapshot.tasks
            .filter { $0.workflowPath == marker }
            .sorted { $0.createdAtMs < $1.createdAtMs }
    }

    private var activeTasks: [TaskRow] { tasks.filter { $0.isActive } }

    private var shownTasks: [TaskRow] {
        tasks.filter { task in
            if task.state == "Failed" || task.state == "Cancelled" || task.state == "Unknown" {
                return false
            }
            if task.state == "Completed" && task.updatedAtMs <= clearedAtMs {
                return false
            }
            return true
        }
    }

    private var doneCount: Int {
        shownTasks.filter { !$0.isActive && $0.artifacts.contains { $0.isImage } }.count
    }

    private var tailDistance: Int {
        let total = shownTasks.count
        guard total > 0 else { return 0 }
        return total - 1 - (visibleIndices.max() ?? -1)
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
                            Text("已出 \(doneCount) 张 · \(statusLine)")
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(palette.textDim)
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
                                error = ""
                                auto = true
                            }
                            .frame(width: 92)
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
                        }
                        GhostButton(
                            title: "取消排队",
                            palette: palette,
                            height: 32,
                            enabled: !activeTasks.isEmpty
                        ) {
                            activeTasks.forEach { store.cancel($0) }
                        }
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
                    column(indices: shownTasks.indices.filter { $0 % 2 == 0 })
                    column(indices: shownTasks.indices.filter { $0 % 2 == 1 })
                }
            }
        }
        .task(id: auto) {
            guard auto else { return }
            while auto && !Task.isCancelled {
                if store.snapshot.isConnected,
                   activeTasks.count < waterfallWindowSize,
                   tailDistance <= waterfallTailTolerance,
                   Date().timeIntervalSince(lastSubmitAt) >= waterfallCooldownSeconds {
                    lastSubmitAt = Date()
                    if let message = store.submitWaterfall() {
                        error = message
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

    private var statusLine: String {
        if activeTasks.isEmpty {
            return "队列空闲"
        }
        let running = activeTasks.filter { $0.state == "Running" || $0.state == "Submitting" }.count
        let queued = activeTasks.filter { $0.state == "Queued" }.count
        return "队列 \(running) 跑 · \(queued) 待"
    }

    @ViewBuilder
    private func column(indices: [Int]) -> some View {
        LazyVStack(spacing: 8) {
            ForEach(indices, id: \.self) { index in
                let task = shownTasks[index]
                card(task: task, index: index)
                    .onAppear { visibleIndices.insert(index) }
                    .onDisappear { visibleIndices.remove(index) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func card(task: TaskRow, index: Int) -> some View {
        if task.isActive {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("#\(index + 1)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(palette.textDim)
                    Spacer(minLength: 0)
                    SpectrumPill(text: stateLabel(task), palette: palette, tone: task.state == "Running" ? .ok : .warn)
                }
                Text(task.percent > 0 ? "\(Int(task.percent))%" : (task.node.isEmpty ? "等待首步" : "节点 \(task.node)"))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(palette.textMuted)
                SpectrumProgress(fraction: task.percent / 100, palette: palette, height: 3)
                Text(task.elapsedText(nowMs: Int64(Date().timeIntervalSince1970 * 1000)))
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(palette.textDim)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .frame(minHeight: 132, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.card).opacity(0.72))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.border, lineWidth: 1))
        } else {
            let image = task.artifacts.first { $0.isImage }
            VStack(alignment: .leading, spacing: 0) {
                if let image {
                    WaterfallRemoteImage(url: viewURL(image))
                } else {
                    Text("这次没有图像输出")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.textDim)
                        .frame(maxWidth: .infinity, minHeight: 96)
                }
                HStack {
                    Text("#\(index + 1)")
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
    }

    private func stateLabel(_ task: TaskRow) -> String {
        switch task.state {
        case "Submitting": return "提交中"
        case "Queued": return "排队"
        case "Running": return "采样中"
        default: return "进行中"
        }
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
