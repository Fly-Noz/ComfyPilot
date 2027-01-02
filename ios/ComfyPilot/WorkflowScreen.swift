import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// 工作流列表。导航由 RootView 的页面栈负责，这里只发事件——
/// 和安卓的 WorkflowCatalogScreen 一样，顶栏是「返回 / 工作流 / 任务」。
struct WorkflowListScreen: View {
    let palette: SpectrumPalette
    let onBack: () -> Void
    let onOpen: (String) -> Void
    let onTasks: () -> Void
    /// 顶栏「设置」：与安卓 / 鸿蒙同位置（设置排在刷新、任务之前）。
    let onSettings: () -> Void
    @EnvironmentObject private var store: SessionStore
    @State private var importOpen = false
    @State private var localItems: [LocalWorkflowStore.Item] = []
    @State private var pendingDelete: LocalWorkflowStore.Item?

    var body: some View {
        ScreenScaffold(palette: palette) {
            VStack(spacing: 0) {
                SpectrumTopBar(palette: palette, title: "工作流", onBack: onBack) {
                    TopBarAction(text: "设置", palette: palette, action: onSettings)
                    TopBarAction(text: "刷新", palette: palette) {
                        store.refreshWorkflows()
                    }
                    TopBarAction(text: "任务", palette: palette, action: onTasks)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 9) {
                        statusRow

                        localSection

                        Text(store.snapshot.catalog.isEmpty
                             ? "服务器上的工作流"
                             : "共 \(store.snapshot.catalog.count) 个，点一个打开。")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(palette.textDim)
                            .padding(.bottom, 2)

                        if !store.snapshot.catalogError.isEmpty {
                            errorCard(store.snapshot.catalogError)
                        }

                        if store.snapshot.catalog.isEmpty {
                            emptyState
                        } else {
                            ForEach(sortedCatalog) { entry in
                                serverRow(entry)
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }
        }
        .onAppear {
            localItems = LocalWorkflowStore.shared.list()
            let existing = Set(store.snapshot.catalog.map { $0.path })
            if !existing.isEmpty {
                PinnedWorkflows.prune(host: store.hostKey, existing: existing)
            }
        }
        .fileImporter(
            isPresented: $importOpen,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false,
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url),
                      let raw = String(data: data, encoding: .utf8) else {
                    store.showToast("读取文件失败")
                    return
                }
                let name = url.deletingPathExtension().lastPathComponent
                if store.importLocalWorkflow(name: name, raw: raw) {
                    localItems = LocalWorkflowStore.shared.list()
                }
            case .failure:
                store.showToast("选择文件失败")
            }
        }
        .alert(
            "删除本地工作流",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            presenting: pendingDelete,
        ) { item in
            Button("删除", role: .destructive) {
                LocalWorkflowStore.shared.delete(path: item.path)
                localItems = LocalWorkflowStore.shared.list()
            }
            Button("取消", role: .cancel) {}
        } message: { item in
            Text("只删除本机副本「\(item.name)」，不影响主机。")
        }
    }

    private var connected: Bool { store.snapshot.phase == "Connected" }

    /// 连接状态行 + 「导入」入口：与安卓 / 鸿蒙同一位置（列表上方那行，
    /// 不是顶栏）。导入需要连上主机——导入后立刻要打开它。
    private var statusRow: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(connected ? palette.ok : palette.textDim)
                .frame(width: 6, height: 6)
            Text(store.snapshot.label)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.textMuted)
                .lineLimit(1)
            if !store.snapshot.network.isEmpty {
                Text("· \(store.snapshot.network) · 第 \(store.snapshot.generation) 代")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(palette.textDim)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button {
                importOpen = true
            } label: {
                Text("导入")
                    .font(.system(size: 11))
                    .foregroundStyle(connected ? palette.accent : palette.textDim)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(connected ? palette.accentSoft : palette.card)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!connected)
            .accessibilityIdentifier("btnImportWorkflow")
            .accessibilityLabel("导入工作流")
        }
        .padding(.bottom, 2)
    }

    /// 本地导入分区：在服务器目录之前，路径 local:// 与主机隔离。
    @ViewBuilder
    private var localSection: some View {
        if !localItems.isEmpty {
            Text("本地导入")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(palette.textDim)
                .padding(.bottom, 1)
            ForEach(localItems) { item in
                HStack(spacing: 8) {
                    Button {
                        onOpen(item.path)
                    } label: {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(palette.text)
                                    .lineLimit(1)
                                Text("本机 · local://")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(palette.textDim)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 6)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(palette.textDim)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        pendingDelete = item
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.err)
                            .frame(width: 30, height: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("删除 \(item.name)")
                }
                .glassCard(palette)
            }
        }
    }

    /// 置顶优先，其余保持服务端顺序（用 offset 保证稳定排序）。
    private var sortedCatalog: [CatalogRow] {
        _ = store.pinnedRevision
        let pinned = Set(store.pinnedWorkflowPaths)
        return store.snapshot.catalog.enumerated()
            .sorted { a, b in
                let pa = pinned.contains(a.element.path)
                let pb = pinned.contains(b.element.path)
                if pa != pb { return pa }
                return a.offset < b.offset
            }
            .map { $0.element }
    }

    /// 服务器工作流行：点打开 + 右侧置顶按钮（本地行同款双按钮结构）。
    private func serverRow(_ entry: CatalogRow) -> some View {
        let isPinned = store.pinnedWorkflowPaths.contains(entry.path)
        return HStack(spacing: 8) {
            Button {
                onOpen(entry.path)
            } label: {
                row(entry)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                store.togglePinnedWorkflow(path: entry.path)
            } label: {
                Image(systemName: isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isPinned ? palette.accent : palette.textDim)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPinned ? "取消置顶 \(entry.name)" : "置顶 \(entry.name)")
        }
        .glassCard(palette)
    }

    private func row(_ entry: CatalogRow) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                Text(entry.path)
                    .font(.caption2.monospaced())
                    .foregroundStyle(palette.textDim)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)

            if entry.sizeBytes > 0 {
                Text(sizeText(entry.sizeBytes))
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(palette.textDim)
            }

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.textDim)
        }
    }

    private func sizeText(_ bytes: Int64) -> String {
        if bytes >= 1024 * 1024 {
            return String(format: "%.1f MB", Double(bytes) / 1024 / 1024)
        }
        return String(format: "%.0f KB", max(Double(bytes) / 1024, 0.1))
    }

    /// 读取失败：和安卓一样给原因 + 重试，不用退出重进。
    private func errorCard(_ message: String) -> some View {
        GlassCard(palette: palette, padding: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("读取失败")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.err)
                    Text(message)
                        .font(.system(size: 10.5))
                        .lineSpacing(3)
                        .foregroundStyle(palette.textDim)
                        .lineLimit(3)
                }
                Spacer(minLength: 0)
                GhostButton(title: "重试", palette: palette, height: 30) {
                    store.refreshWorkflows()
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(palette.textDim)
            Text(store.snapshot.isConnected ? "服务端没有工作流" : "未连接")
                .font(.subheadline)
                .foregroundStyle(palette.textMuted)
            Text("工作流放在 ComfyUI 的 user/default/workflows 下")
                .font(.caption)
                .foregroundStyle(palette.textDim)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .glassCard(palette)
    }
}

struct WorkflowDetailScreen: View {
    let path: String
    let palette: SpectrumPalette
    let onBack: () -> Void
    let onTasks: () -> Void
    @EnvironmentObject private var store: SessionStore
    /// 同一层视图只挂一个 sheet：SwiftUI 叠两个 .sheet 只有最后一个稳定生效。
    @State private var sheet: DetailSheet?
    /// 节点展开状态。nil = 还没手动改过，按默认规则算。
    @State private var expandedOverride: Set<Int>?
    /// Director 节点的「高级参数 / 原始 JSON」开关，按节点 id 记。
    @State private var directorAdvanced: Set<Int> = []
    @State private var noteNodeId: Int?
    @State private var noteText = ""
    @State private var jumpNodeId: Int?
    /// 关掉「COMFYUI 报错」卡片的时间点；比它新的失败才会再弹出来。
    @State private var dismissedFailureAt: Int64 = 0
    @State private var collapsedSubgraphs: Set<String> = []
    @State private var nodeDefsRetrying = false
    @State private var expandedChildGraphs: Set<String> = []
    /// 共享节点分区默认展开；其他节点默认收起（与安卓一致）。
    @State private var sharedExpanded = true
    @State private var restExpanded = LaunchOptions.expandRest
    /// 「已隐藏」折叠区；刚隐藏一个节点时自动收起（与安卓一致）。
    @State private var hiddenExpanded = false
    /// 首次隐藏前要弹一次提醒，确认后才真正隐藏。
    @State private var pendingHideNode: Int?

    enum DetailSheet: Identifiable {
        case nodes
        case graph(Int)

        var id: String {
            switch self {
            case .nodes: return "nodes"
            case .graph(let nodeId): return "graph-\(nodeId)"
            }
        }
    }
    /// 0 = 输入，1 = 预览，2 = 瀑布流。照 WorkflowDetailScreen.kt 的 SpectrumTabs。
    @State private var tab = LaunchOptions.detailTab
    @State private var waterfallAuto = false
    /// 本次生成张数 / 剩余可提交张数；0 表示不限。放在详情页这层，切页签不丢。
    @State private var waterfallTarget = 10
    @State private var waterfallRemaining = 10

    /// 有种子字段被设成「固定」：连跑会出重复图，瀑布流页给出提示。
    private var waterfallDeterministicSeed: Bool {
        guard let view = store.workflowView else { return false }
        return view.nodes.contains { node in
            guard node.reachable, node.enabled else { return false }
            return node.fields.contains { field in
                SeedModes.isSeedField(field) && !field.linked && !store.seedEveryRandom(nodeId: node.id)
            }
        }
    }

    var body: some View {
        ScreenScaffold(palette: palette) {
            VStack(spacing: 0) {
                SpectrumTopBar(
                    palette: palette,
                    title: store.workflowView?.name ?? "工作流",
                    onBack: onBack
                ) {
                    TopBarAction(text: "刷新", palette: palette) {
                        store.reloadWorkflow()
                    }
                    TopBarAction(text: "任务", palette: palette, action: onTasks)
                }

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            if let view = store.workflowView {
                                // 安卓这一页没有「名称 + N 个可调节点」的摘要卡：
                                // 名字在顶栏，「多少个能调」由各分区头分别给出。
                                // 主机状态跟着工作流走。
                                ServerStatsStrip(palette: palette, snapshot: store.snapshot)

                                failureCard()
                                graphPicker(view)
                                problemsCard(view)
                                if !view.pendingNodeClasses.isEmpty || !view.missingNodeClasses.isEmpty {
                                    HStack {
                                        Text(view.pendingNodeClasses.isEmpty
                                            ? "节点定义缺失"
                                            : "正在加载节点定义：还差 \(view.pendingNodeClasses.count) 个类")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(palette.textDim)
                                        Spacer(minLength: 0)
                                        Button(nodeDefsRetrying ? "重试中…" : "重试") {
                                            guard !nodeDefsRetrying else { return }
                                            nodeDefsRetrying = true
                                            store.retryNodeDefinitions()
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                                nodeDefsRetrying = false
                                            }
                                        }
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(nodeDefsRetrying ? palette.textDim : palette.accent)
                                            .disabled(nodeDefsRetrying)
                                            .buttonStyle(.plain)
                                    }
                                }

                                SpectrumTabs(
                                    labels: ["输入 \(fieldCount(view))", "预览", "瀑布流"],
                                    selected: tab,
                                    palette: palette
                                ) { tab = $0 }
                                .padding(.vertical, 2)

                                if tab == 0 {
                                    inputList(view)
                                } else if tab == 1 {
                                    PreviewPane(palette: palette, workflowPath: path)
                                } else {
                                    WaterfallPane(
                                        palette: palette,
                                        workflowPath: path,
                                        auto: $waterfallAuto,
                                        target: $waterfallTarget,
                                        remaining: $waterfallRemaining,
                                        deterministicSeed: waterfallDeterministicSeed,
                                        onScrollToTail: {
                                            withAnimation(.easeInOut(duration: 0.25)) {
                                                proxy.scrollTo("waterfall-tail", anchor: .bottom)
                                            }
                                        }
                                    )
                                }
                            } else if !store.snapshot.workflowError.isEmpty {
                                errorCard(store.snapshot.workflowError)
                            } else {
                                loadingCard
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                    }
                    .onChange(of: jumpNodeId) { _, target in
                        guard let target else { return }
                        expandForJump(target, proxy: proxy)
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            submitBar.alert("请确认", isPresented: confirmAlertBinding) {
                if store.pendingSubmit != nil {
                    Button("取消", role: .cancel) { store.cancelSubmit() }
                    Button("仍然提交") { store.confirmSubmit() }
                } else {
                    Button("取消", role: .cancel) { store.cancelBypass() }
                    Button("仍然关闭", role: .destructive) { store.confirmBypass() }
                }
            } message: {
                Text(confirmAlertMessage)
            }
        }
        .alert("节点备注", isPresented: noteAlertBinding) {
            TextField("比如：这里控制构图", text: $noteText)
            Button("保存") {
                if let id = noteNodeId { store.setNote(nodeId: id, text: noteText) }
                noteNodeId = nil
            }
            Button("清除", role: .destructive) {
                if let id = noteNodeId { store.setNote(nodeId: id, text: "") }
                noteNodeId = nil
            }
            Button("取消", role: .cancel) { noteNodeId = nil }
        }
        // 首次隐藏前的提醒：只影响本机显示，不改提交内容。
        // 用 presenting 把节点号快照传进动作里：isPresented 的 set(false) 会先把
        // pendingHideNode 清空，直接读 state 会拿到 nil，点「隐藏」变成没反应。
        .alert("隐藏节点", isPresented: Binding(
            get: { pendingHideNode != nil },
            set: { if !$0 { pendingHideNode = nil } }
        ), presenting: pendingHideNode) { id in
            Button("取消", role: .cancel) { pendingHideNode = nil }
            Button("隐藏") {
                HiddenNodes.noticeAcknowledged = true
                pendingHideNode = nil
                store.toggleHiddenNode(id)
            }
        } message: { _ in
            Text("隐藏只影响本机列表显示，不会关闭节点，也不会改变提交内容。\n\n隐藏后的卡片会收在列表底部的「已隐藏」区域，可随时点图标恢复。")
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .nodes:
                NodeListSheet(
                    palette: palette,
                    onJump: { target in
                        var set = expandedOverride ?? autoExpandedIds
                        set.insert(target)
                        expandedOverride = set
                        tab = 0
                        jumpNodeId = target
                    },
                    onToggle: { nodeId, bypassed in
                        store.requestNodeToggle(nodeId: nodeId, bypassed: bypassed)
                    },
                    onNote: { nodeId, text in
                        store.setNote(nodeId: nodeId, text: text)
                    }
                )
            case .graph(let nodeId):
                NodeGraphSheet(
                    palette: palette,
                    graph: store.workflowView?.graph ?? WorkflowGraph(),
                    focusNodeId: nodeId,
                    onJump: { target in
                        var set = expandedOverride ?? autoExpandedIds
                        set.insert(target)
                        expandedOverride = set
                        jumpNodeId = target
                    }
                )
            }
        }
        .onAppear { store.openWorkflow(path: path) }
        .onChange(of: store.workflowView?.graph?.nodes.count ?? 0) { _, count in
            // CI 点不了「连线」图标：带 -uiGraph 时等图数据到了自动弹出来。
            guard LaunchOptions.showGraph, count > 0, sheet == nil else { return }
            sheet = .graph(store.workflowView?.nodes.first?.id ?? 0)
        }
    }


    // MARK: - 输入区分区

    /// 分区规划输入：隐藏节点不参与分组；置顶且会提交的节点提到最前。
    /// 其余顺序保持共享层给的顺序（shared 已按 orderReachable/orderNeedsInput 排好）。
    private func orderedNodes(_ view: WorkflowView) -> [WorkflowNode] {
        let hidden = store.hiddenNodeIds
        let pinned = store.pinnedNodeIds
        var visible: [WorkflowNode] = []
        for node in view.nodes {
            if hidden.contains(node.id) { continue }
            if node.fields.isEmpty { continue }
            visible.append(node)
        }
        guard !pinned.isEmpty else { return visible }
        var front: [WorkflowNode] = []
        var rest: [WorkflowNode] = []
        for node in visible {
            if pinned.contains(node.id) && node.orderReachable {
                front.append(node)
            } else {
                rest.append(node)
            }
        }
        return front + rest
    }

    private func sectionPlan(_ view: WorkflowView) -> WorkflowSectionPlan {
        let selected = Set(view.graphs.filter { $0.selected }.map { $0.id })
        return WorkflowSectionPlanner.plan(
            graphs: view.graphs,
            orderedNodes: orderedNodes(view),
            selectedGraphIds: selected,
            pinnedNodeIds: store.pinnedNodeIds
        )
    }

    @ViewBuilder
    private func nodeRows(_ nodes: [WorkflowNode]) -> some View {
        ForEach(rows(for: nodes)) { row in
            switch row {
            case .subgraph(let tag, let count, let widgets):
                subgraphHeader(tag: tag, count: count, widgets: widgets)
            case .node(let node):
                nodeCard(node)
            }
        }
    }

    /// 一张分区头 + 它自己的节点 + 子图 + 未归组节点。
    /// 结构照 WorkflowDetailScreen.kt 的 InputPane：分区头不带卡片背景，
    /// 只做分组标题，避免在列表里像多出来一张卡。
    @ViewBuilder
    private func inputList(_ view: WorkflowView) -> some View {
        let plan = sectionPlan(view)
        if !plan.pinned.isEmpty {
            pinnedHeader(
                count: plan.pinned.count,
                submit: plan.pinned.filter { $0.reachable }.count
            )
            nodeRows(plan.pinned)
        }
        if !plan.shared.isEmpty {
            sharedHeader(
                count: plan.shared.count,
                submit: plan.shared.filter { $0.reachable }.count,
                owners: plan.sharedOwners,
                expanded: sharedExpanded
            )
            if sharedExpanded {
                nodeRows(plan.shared)
            }
        }
        ForEach(plan.sections) { section in
            let isFirst = section.id == (plan.sections.first?.id ?? "")
                && plan.pinned.isEmpty && plan.shared.isEmpty
            sectionHeader(section, first: isFirst)
            nodeRows(section.nodes)
            ForEach(section.children) { child in
                childGraphRow(child)
            }
        }
        if !plan.rest.isEmpty {
            restHeader(
                count: plan.rest.count,
                reachable: plan.rest.filter { $0.reachable }.count,
                expanded: restExpanded
            )
            if restExpanded {
                nodeRows(plan.rest)
            }
        }
        hiddenSection(view)
    }

    /// 已隐藏的节点：统一折叠在列表最下面（与安卓/鸿蒙一致）。
    @ViewBuilder
    private func hiddenSection(_ view: WorkflowView) -> some View {
        let hidden = view.nodes.filter { store.hiddenNodeIds.contains($0.id) }
        if !hidden.isEmpty {
            hiddenHeader(count: hidden.count, expanded: hiddenExpanded)
            if hiddenExpanded {
                nodeRows(hidden)
            }
        }
    }

    /// 首次隐藏前提醒一次（隐藏是破坏可见性的操作）。
    private func requestHideNode(_ nodeId: Int) {
        if !store.hiddenNodeIds.contains(nodeId), !HiddenNodes.noticeAcknowledged {
            pendingHideNode = nodeId
            return
        }
        store.toggleHiddenNode(nodeId)
    }

    private func sectionHeader(_ section: WorkflowSection, first: Bool) -> some View {
        var meta = "\(section.memberCount) 个节点"
        var moved: [String] = []
        if section.sharedCount > 0 { moved.append("\(section.sharedCount) 个共享") }
        if section.pinnedCount > 0 { moved.append("\(section.pinnedCount) 个置顶") }
        if !moved.isEmpty { meta += "（含 \(moved.joined(separator: "、"))）" }
        meta += section.enabled ? " · \(section.submitCount) 个会提交" : " · 未启用"
        return HStack(spacing: 8) {
            Text(section.title)
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.4)
                .foregroundStyle(section.enabled ? palette.textMuted : palette.textDim)
                .lineLimit(1)
            Text(meta)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(palette.textDim)
            Spacer(minLength: 0)
        }
        .padding(.top, first ? 0 : 8)
        .padding(.leading, 2)
    }

    private func pinnedHeader(count: Int, submit: Int) -> some View {
        var meta = "\(count) 个节点"
        if submit > 0 { meta += " · \(submit) 个会提交" }
        meta += " · 始终排在最前"
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("置顶节点")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.textMuted)
                Text(meta)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(palette.textDim)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 8)
        .padding(.horizontal, 2)
        .padding(.vertical, 4)
    }

    private func sharedHeader(
        count: Int,
        submit: Int,
        owners: [String],
        expanded: Bool
    ) -> some View {
        var meta = "\(count) 个节点"
        if submit > 0 { meta += " · \(submit) 个会提交" }
        if !owners.isEmpty { meta += " · 同时属于 \(owners.joined(separator: "、"))" }
        return Button {
            sharedExpanded.toggle()
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("共享节点")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.text)
                    Text(meta)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(palette.textDim)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                disclosureHint(expanded)
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("section-shared")
        .padding(.top, 8)
    }

    private func restHeader(count: Int, reachable: Int, expanded: Bool) -> some View {
        let meta = reachable > 0
            ? "\(count) 个节点 · \(reachable) 个会提交"
            : "\(count) 个节点 · 都没连到输出，不会提交"
        return Button {
            restExpanded.toggle()
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("其他节点")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.textMuted)
                    Text(meta)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(palette.textDim)
                }
                Spacer(minLength: 0)
                disclosureHint(expanded)
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("section-rest")
        .padding(.top, 8)
    }

    private func hiddenHeader(count: Int, expanded: Bool) -> some View {
        Button {
            hiddenExpanded.toggle()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "eye.slash")
                    .font(.system(size: 14))
                    .foregroundStyle(palette.textDim)
                    .frame(width: 16, height: 16)
                VStack(alignment: .leading, spacing: 2) {
                    Text("已隐藏")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.textMuted)
                    Text("\(count) 个节点 · 不参与列表排序")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(palette.textDim)
                }
                Spacer(minLength: 0)
                disclosureHint(expanded)
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("section-hidden")
        .padding(.top, 8)
    }

    private func disclosureHint(_ expanded: Bool) -> some View {
        HStack(spacing: 3) {
            Text(expanded ? "收起" : "展开")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.accent)
            Text(expanded ? "▴" : "▾")
                .font(.system(size: 10))
                .foregroundStyle(palette.accent)
        }
    }

    private func subgraphHeader(tag: String, count: Int, widgets: String) -> some View {
        let collapsed = collapsedSubgraphs.contains(tag)
        return Button {
            if collapsed {
                collapsedSubgraphs.remove(tag)
            } else {
                collapsedSubgraphs.insert(tag)
            }
        } label: {
            HStack(spacing: 6) {
                Text(collapsed ? "▸" : "▾")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(palette.textDim)
                VStack(alignment: .leading, spacing: 1) {
                    Text("子图 \(tag)")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.4)
                        .foregroundStyle(palette.textMuted)
                        .lineLimit(1)
                    if !widgets.isEmpty {
                        Text(widgets)
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(palette.textDim)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Text("\(count) 个节点")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(palette.textDim)
            }
            .padding(.leading, 2)
            .padding(.top, 6)
            .padding(.bottom, 1)
        }
        .buttonStyle(.plain)
    }

    private func childGraphRow(_ child: WorkflowSectionChild) -> some View {
        let open = expandedChildGraphs.contains(child.id)
        return VStack(spacing: 8) {
            Button {
                if open {
                    expandedChildGraphs.remove(child.id)
                } else {
                    expandedChildGraphs.insert(child.id)
                }
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(open ? "▾" : "▸") └ \(child.title)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(child.enabled ? palette.text : palette.textMuted)
                            .lineLimit(1)
                        Text("\(child.nodes.count) 个节点 · \(child.enabled ? "会提交" : "不会提交")")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(palette.textDim)
                    }
                    Spacer(minLength: 0)
                    Text(child.enabled ? "已启用" : "未启用")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(child.enabled ? palette.ok : palette.textDim)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(child.enabled ? palette.okSoft : palette.cardStrong))
                }
            }
            .buttonStyle(.plain)

            if open {
                VStack(alignment: .leading, spacing: 9) {
                    nodeRows(child.nodes)
                }
                .padding(.leading, 10)
            }
        }
        .padding(.leading, 6)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(palette.card.opacity(0.5))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    /// 子图行：同一 tag 的节点连在一起时插一个分区头（安卓就是这么做的）。
    private enum InputRow: Identifiable {
        case subgraph(String, Int, String)
        case node(WorkflowNode)

        var id: String {
            switch self {
            case .subgraph(let tag, _, _): return "sg-\(tag)"
            case .node(let node): return "node-\(node.id)"
            }
        }
    }

    private func rows(for nodes: [WorkflowNode]) -> [InputRow] {
        var rows: [InputRow] = []
        var lastTag: String?
        for node in nodes {
            let tag = node.subgraph
            if !tag.isEmpty, tag != lastTag {
                let count = nodes.filter { $0.subgraph == tag }.count
                rows.append(.subgraph(tag, count, node.subgraphWidgets))
            }
            lastTag = tag
            if tag.isEmpty || !collapsedSubgraphs.contains(tag) {
                rows.append(.node(node))
            }
        }
        return rows
    }

    private func fieldCount(_ view: WorkflowView) -> Int {
        view.nodes.reduce(0) { $0 + $1.fields.count }
    }

    /// 最近一次失败的任务：安卓把报错直接摆在参数页上，省得切到任务页才发现。
    private var latestFailure: TaskRow? {
        store.snapshot.tasks
            .filter { ($0.workflowPath == path || path.isEmpty) && $0.state == "Failed" }
            .max { $0.updatedAtMs < $1.updatedAtMs }
    }

    @ViewBuilder
    private func failureCard() -> some View {
        if let failure = latestFailure, failure.updatedAtMs > dismissedFailureAt {
            GlassCard(palette: palette, padding: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(palette.err)
                            .frame(width: 5, height: 5)
                        Text("COMFYUI 报错")
                            .font(.system(size: 9.5, design: .monospaced))
                            .tracking(0.8)
                            .foregroundStyle(palette.err)
                        Spacer(minLength: 0)
                        TopBarAction(text: "关闭", palette: palette) {
                            dismissedFailureAt = failure.updatedAtMs
                        }
                    }
                    Text(failure.error ?? "任务失败")
                        .font(.system(size: 11.5))
                        .lineSpacing(4)
                        .foregroundStyle(palette.textMuted)
                        .lineLimit(4)
                    TopBarAction(text: "查看任务", palette: palette, action: onTasks)
                }
            }
        }
    }

    /// 图分组切换：照安卓的 showGraphPicker —— 多个图、或唯一那个被关掉时才出现。
    /// 只占一行 chip，不套卡片；子图的启停在各分区的子图行上。
    @ViewBuilder
    private func graphPicker(_ view: WorkflowView) -> some View {
        let parents = view.graphs.filter { !$0.outputNodeIds.isEmpty }
        let show = view.graphs.count > 1 || (view.graphs.count == 1 && view.graphs[0].selected == false)
        if show, !parents.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(parents) { graph in
                        SpectrumChip(
                            text: graph.title,
                            selected: graph.selected,
                            palette: palette
                        ) {
                            store.toggleGraph(graph.id)
                        }
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    /// 本地校验的问题与告警。安卓也是单独一张卡，不混进任何摘要里。
    @ViewBuilder
    private func problemsCard(_ view: WorkflowView) -> some View {
        if !view.problems.isEmpty || !view.warnings.isEmpty {
            GlassCard(palette: palette, padding: 11) {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(view.problems.enumerated()), id: \.offset) { _, problem in
                        Text(problem)
                            .font(.system(size: 11))
                            .lineSpacing(3)
                            .foregroundStyle(palette.err)
                    }
                    ForEach(Array(view.warnings.prefix(3).enumerated()), id: \.offset) { _, warning in
                        Text(warning)
                            .font(.system(size: 11))
                            .lineSpacing(3)
                            .foregroundStyle(palette.warn)
                    }
                }
            }
        }
    }

    /// 节点卡：标题行 + 状态说明 + 可折叠的字段区。
    /// 折叠规则照抄安卓：默认展开「置顶」或「含常用可调控件」的节点，其余收起。
    private func nodeCard(_ node: WorkflowNode) -> some View {
        let expanded = isExpanded(node)
        let note = store.nodeNotes[String(node.id)] ?? ""
        let pinned = store.pinnedNodeIds.contains(node.id)

        return VStack(alignment: .leading, spacing: 10) {
            Button {
                toggleExpanded(node)
            } label: {
                HStack(alignment: .top, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("#\(node.id)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(palette.textDim)
                            Text(node.title.isEmpty ? node.type : node.title)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(node.enabled ? palette.text : palette.textMuted)
                                .lineLimit(1)
                        }
                        Text("\(node.type) · \(node.fields.count) 个输入")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(node.enabled ? palette.textDim : palette.textMuted)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    if node.needsInput {
                        SpectrumPill(text: "待填写", palette: palette, tone: .err)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("node-expand-\(node.id)")

            // 图标行单独放：点卡片本体是展开/收起，图标各有各的动作。
            HStack(spacing: 12) {
                if !note.isEmpty {
                    Text(note)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.textMuted)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Spacer(minLength: 0)
                }

                iconButton("text.bubble", active: !note.isEmpty) {
                    noteText = note
                    noteNodeId = node.id
                }
                iconButton("point.topleft.down.curvedto.point.bottomright.up", active: false) {
                    sheet = .graph(node.id)
                }
                iconButton(pinned ? "pin.fill" : "pin", active: pinned) {
                    store.togglePin(node.id)
                }
                iconButton("eye.slash", active: false) {
                    requestHideNode(node.id)
                }
                iconButton(node.enabled ? "power.circle.fill" : "power.circle", active: node.enabled) {
                    store.requestNodeToggle(nodeId: node.id, bypassed: node.enabled)
                }
                iconButton(expanded ? "chevron.up" : "chevron.down", active: false) {
                    toggleExpanded(node)
                }
            }

            if let reason = statusNote(node) {
                Text(reason)
                    .font(.system(size: 10.5))
                    .lineSpacing(3)
                    .foregroundStyle(node.missing ? palette.err : palette.textDim)
            }

            // Director 专用卡片常驻，和安卓一样不依赖节点卡展开。
            if node.director != nil {
                DirectorCard(
                    node: node,
                    palette: palette,
                    advanced: directorAdvanced.contains(node.id),
                    onToggleAdvanced: { toggleDirectorAdvanced(node.id) },
                    onExpandNode: { if !isExpanded(node) { toggleExpanded(node) } }
                )
                .id(node.id)
            }

            if expanded {
                // Director 的原始字段收进「高级参数」；内嵌图片派生字段由卡片上的
                // 首帧/尾帧按钮接管，不在原始列表里重复一遍。
                let shownFields = node.fields.filter { field in
                    guard node.director != nil else { return true }
                    return directorAdvanced.contains(node.id) && !field.isNestedImageUpload
                }
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(shownFields) { field in
                        FieldRow(
                            field: field,
                            palette: palette,
                            maskEditable: node.maskEditable && node.reachable && node.enabled
                                && !field.isNestedImageUpload
                        ) { value in
                            store.setOverride(field, value: value)
                        }
                    }
                }
            }
        }
        .glassCard(palette)
    }

    private var noteAlertBinding: Binding<Bool> {
        Binding(
            get: { noteNodeId != nil },
            set: { if !$0 { noteNodeId = nil } }
        )
    }

    private var confirmAlertBinding: Binding<Bool> {
        Binding(
            get: { store.pendingSubmit != nil || store.bypassConfirmation != nil },
            set: { presented in
                if !presented {
                    store.cancelSubmit()
                    store.cancelBypass()
                }
            }
        )
    }

    private var confirmAlertMessage: String {
        if let pending = store.pendingSubmit {
            return pending.warnings.joined(separator: "\n")
        }
        return store.bypassConfirmation?.reason ?? ""
    }

    private func iconButton(_ systemName: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14))
                .foregroundStyle(active ? palette.accent : palette.textDim)
                .frame(width: 26, height: 24)
        }
        .buttonStyle(.plain)
    }

    /// 卡片上的一行说明，对应安卓那段 when：缺定义 / 已关闭 / 不可达。
    private func statusNote(_ node: WorkflowNode) -> String? {
        if node.missing { return "服务端没有该节点的定义，不能调参；提交会被拒绝" }
        if !node.enabled { return "已关闭，提交时会跳过该节点" }
        if !node.reachable { return "未连接到输出节点，不会被提交" }
        if node.needsInput { return "还有必填项没填" }
        return nil
    }

    /// 展开状态：用户手动改过就以手动为准，否则按默认规则算。
    private func isExpanded(_ node: WorkflowNode) -> Bool {
        let set = expandedOverride ?? autoExpandedIds
        return set.contains(node.id)
    }

    private func toggleExpanded(_ node: WorkflowNode) {
        var set = expandedOverride ?? autoExpandedIds
        if set.contains(node.id) {
            set.remove(node.id)
        } else {
            set.insert(node.id)
        }
        expandedOverride = set
    }

    private func toggleDirectorAdvanced(_ nodeId: Int) {
        if directorAdvanced.contains(nodeId) {
            directorAdvanced.remove(nodeId)
        } else {
            directorAdvanced.insert(nodeId)
        }
    }

    private var autoExpandedIds: Set<Int> {
        let nodes = store.workflowView?.nodes ?? []
        return Set(nodes.filter { store.pinnedNodeIds.contains($0.id) || $0.autoExpanded }.map { $0.id })
    }

    /// 搜索/节点图定位前，先展开所有挡住目标节点的折叠层（隐藏区、共享区、
    /// 其他节点、子图、子图组），与安卓 LaunchedEffect(jumpNodeId, rows, …) 一致。
    /// 一次把状态改完再延迟滚动，避免折叠状态还没刷新导致滚空。
    private func expandForJump(_ target: Int, proxy: ScrollViewProxy) {
        guard let view = store.workflowView else {
            jumpNodeId = nil
            return
        }
        let hiddenTarget = store.hiddenNodeIds.contains(target)
        if hiddenTarget && !hiddenExpanded {
            hiddenExpanded = true
        }
        if let node = view.nodes.first(where: { $0.id == target }) {
            let tag = node.subgraph
            if !tag.isEmpty, collapsedSubgraphs.contains(tag) {
                collapsedSubgraphs.remove(tag)
            }
        }
        if !hiddenTarget {
            let plan = sectionPlan(view)
            if plan.shared.contains(where: { $0.id == target }) && !sharedExpanded {
                sharedExpanded = true
            }
            if plan.rest.contains(where: { $0.id == target }) && !restExpanded {
                restExpanded = true
            }
            for section in plan.sections {
                for child in section.children where !expandedChildGraphs.contains(child.id) {
                    if child.nodes.contains(where: { $0.id == target }) {
                        expandedChildGraphs.insert(child.id)
                    }
                }
            }
        }
        // 展开要一帧才生效：稍晚一点再滚，否则滚到的是折叠时的高度。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            withAnimation(.easeInOut(duration: 0.25)) {
                // 列表行的 id 是 "node-<数字>"（InputRow），不是裸整数。
                proxy.scrollTo("node-\(target)", anchor: .top)
            }
            jumpNodeId = nil
        }
    }

    private func errorCard(_ message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(palette.err)
            Text("打不开这个工作流")
                .font(.subheadline)
                .foregroundStyle(palette.text)
            Text(message)
                .font(.caption)
                .foregroundStyle(palette.textMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .glassCard(palette)
    }

    private var loadingCard: some View {        VStack(spacing: 8) {
            ProgressView()
                .tint(palette.accent)
            Text(store.snapshot.isConnected ? "正在读取工作流" : "未连接")
                .font(.caption)
                .foregroundStyle(palette.textDim)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .glassCard(palette)
    }

    /// 照抄 WorkflowDetailScreen.kt 的底栏：顶部 1pt 分隔线 + 半透明底色，
    /// 一行 [全部节点] … 「N 个会提交」[提交任务]。
    private var submitBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 8) {
                if !canSubmit, let reason = store.workflowView?.blockReason, !reason.isEmpty {
                    Text(reason)
                        .font(.system(size: 10.5))
                        .lineSpacing(4)
                        .foregroundStyle(palette.err)
                }

                HStack(spacing: 10) {
                    // 节点图入口：对齐安卓底栏 GraphIconButton（42×42 圆角卡 + 流程图标）。
                    // 节点卡上还有单个节点的快捷入口，这里是不带焦点的全局入口。
                    Button {
                        sheet = .graph(store.workflowView?.nodes.first?.id ?? 0)
                    } label: {
                        Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(palette.textMuted)
                            .frame(width: 42, height: 42)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(palette.card)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(palette.borderStrong, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(store.workflowView == nil)
                    .accessibilityIdentifier("btnNodeGraph")
                    .accessibilityLabel("节点图")

                    GhostButton(title: "全部节点", palette: palette) { sheet = .nodes }

                    Spacer(minLength: 0)

                    Text("\(submitNodeCount) 个会提交")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(palette.textDim)

                    GradientButton(
                        title: "提交任务",
                        palette: palette,
                        height: 44,
                        enabled: canSubmit,
                        expand: false
                    ) {
                        store.submitWorkflow()
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
        .background(palette.background.opacity(0.86))
    }

    private var submitNodeCount: Int {
        store.workflowView?.nodes.filter { $0.enabled }.count ?? 0
    }

    private var canSubmit: Bool {
        (store.workflowView?.canSubmit ?? false) && store.snapshot.isConnected
    }

}

/// 单个可编辑输入项。控件类型只看字段自己的 type / options / valueKind。
struct FieldRow: View {
    let field: WorkflowField
    let palette: SpectrumPalette
    /// 节点输出含 MASK、可达且已启用：可以编辑蒙版（对齐安卓 maskEditable）。
    var maskEditable: Bool = false
    let onCommit: (Any) -> Void

    @EnvironmentObject private var store: SessionStore
    @State private var text: String
    @State private var showPicker = false
    @State private var pickedItem: PhotosPickerItem?
    @State private var audioPickerOpen = false
    @State private var maskUnsupported = false
    /// 编辑器是否呈现由 maskState 本身驱动（fullScreenCover(item:)），
    /// 避免「先设 state 再设 Bool」时 cover 闭包读到 nil 的时序竞争。
    @State private var maskState: MaskCanvasState?
    @FocusState private var focused: Bool

    init(
        field: WorkflowField,
        palette: SpectrumPalette,
        maskEditable: Bool = false,
        onCommit: @escaping (Any) -> Void
    ) {
        self.field = field
        self.palette = palette
        self.maskEditable = maskEditable
        self.onCommit = onCommit
        _text = State(initialValue: field.valueText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(field.label)
                    .font(.caption)
                    .foregroundStyle(palette.textMuted)
                    .lineLimit(1)
                if field.required {
                    Text("必填")
                        .font(.system(size: 9, weight: .medium))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(palette.warn.opacity(0.16)))
                        .foregroundStyle(palette.warn)
                }
                Spacer()
                if field.linked {
                    Text(field.sourceLabel.isEmpty ? "由连线提供" : "由 \(field.sourceLabel) 提供")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.textDim)
                        .lineLimit(1)
                } else {
                    Text(field.type)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(palette.textDim)
                        .lineLimit(1)
                }
            }
            control
            if SeedModes.isSeedField(field) {
                seedChips
            }
            if store.uploadErrorFieldId == field.id, !store.uploadError.isEmpty {
                Text(store.uploadError)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.err)
                    .lineLimit(2)
            }
        }
        // 外部改动（上传回填、恢复默认参数）要回灌到输入框：
        // FieldRow 的 @State text 只在初始化时取一次值，不接这一下会一直显示旧文本。
        .onChange(of: field.valueText) { _, _ in
            if !focused { text = store.fieldDisplayText(for: field) }
        }
        .onChange(of: store.fieldDisplayRevision) { _, _ in
            if !focused { text = store.fieldDisplayText(for: field) }
        }
        .onAppear {
            if !focused { text = store.fieldDisplayText(for: field) }
        }
        .photosPicker(isPresented: $showPicker, selection: $pickedItem, matching: .images)
        .fileImporter(
            isPresented: $audioPickerOpen,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: false,
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else {
                    store.showToast("读取音频失败")
                    return
                }
                store.uploadAudio(data: data, filename: url.lastPathComponent, field: field)
            case .failure:
                store.showToast("选择音频失败")
            }
        }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    store.uploadImage(data: data, filename: "photo.jpg", field: field)
                }
                pickedItem = nil
            }
        }
        .onChange(of: store.maskSources[field.id] == nil) { _, missing in
            // CI 截图用：-uiUploadImage 上传成功后直接展开编辑器。
            if !missing && LaunchOptions.openMaskEditor { openMaskEditor() }
        }
        .task {
            guard LaunchOptions.openMaskEditor else { return }
            // 上传成功会立刻 setOverride → reloadWorkflow 重建字段视图，onChange 抓不到
            // maskSources 从 nil 到有值的跳变（-uiMaskEditor 截图因此一直是详情页）。
            // 用有界轮询兜底：底图一到就直接建状态，交给下面的 fullScreenCover 呈现。
            for _ in 0..<90 {
                if maskState == nil, let source = store.maskSources[field.id] {
                    maskState = MaskCanvasState(
                        base: source,
                        initialMask: store.maskCache[field.id]
                    )
                    break
                }
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
        .fullScreenCover(item: $maskState) { state in
            MaskEditorSheet(
                state: state,
                palette: palette,
                onSave: { png in
                    let name = (text as NSString).lastPathComponent
                    store.uploadMask(
                        data: png,
                        filename: MaskNaming.filename(for: name.isEmpty ? "image" : name),
                        field: field,
                        snapshot: state.snapshotMask()
                    )
                    maskState = nil
                },
                onCancel: { maskState = nil }
            )
        }
        .alert("无法编辑蒙版", isPresented: $maskUnsupported) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("当前图片是直接使用主机上的文件名，本次没有上传原图。\n\n请先点击「更换图片」上传一张图片，再编辑蒙版。")
        }
    }

    /// 打开蒙版编辑器。两端都拒绝直接引用主机文件名的字段——拿不到可信底图。
    private func openMaskEditor() {
        guard field.isImageUpload, maskEditable else { return }
        guard store.uploadingFieldId == nil, let source = store.maskSources[field.id] else {
            maskUnsupported = true
            return
        }
        maskState = MaskCanvasState(base: source, initialMask: store.maskCache[field.id])
    }

    /// 上传按钮文案：「选图/换图」「选择音频/换音频」。
    private var uploadButtonTitle: String {
        if field.isAudioUpload {
            return text.isEmpty ? "选择音频" : "换音频"
        }
        return text.isEmpty ? "选图" : "换图"
    }

    /// 种子字段的快捷操作：随机 / 使用上次 / 每次随机（对齐安卓 SeedChip 组）。
    private var seedChips: some View {
        HStack(spacing: 8) {
            GhostButton(title: "随机", palette: palette, height: 28) {
                onCommit(Int64.random(in: 1...2_147_483_647))
            }
            if let last = store.seedLast(nodeId: field.nodeId) {
                GhostButton(title: "使用上次", palette: palette, height: 28) {
                    onCommit(last)
                }
            }
            Spacer(minLength: 0)
            Text("每次随机")
                .font(.system(size: 10))
                .foregroundStyle(palette.textMuted)
            Toggle("", isOn: Binding(
                get: { store.seedEveryRandom(nodeId: field.nodeId) },
                set: { store.setSeedEveryRandom(nodeId: field.nodeId, $0) }
            ))
            .labelsHidden()
            .tint(palette.accent)
            .scaleEffect(0.85)
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private var control: some View {
        if !field.editable {
            Text(field.valueText.isEmpty ? "—" : field.valueText)
                .font(.callout.monospaced())
                .foregroundStyle(palette.textDim)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(palette.cardStrong.opacity(0.5))
                )
        } else if field.isImageUpload || field.isAudioUpload {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    if field.isImageUpload, let source = store.maskSources[field.id] {
                        Image(uiImage: source)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 36, height: 36)
                            .clipped()
                            .cornerRadius(6)
                    }

                    Text(text.isEmpty ? (field.isAudioUpload ? "未选择音频" : "—") : text)
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(text.isEmpty ? palette.textDim : palette.text)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 0)

                    if store.uploadingFieldId == field.id {
                        ProgressView()
                            .controlSize(.small)
                            .tint(palette.accent)
                    } else {
                        GhostButton(
                            title: uploadButtonTitle,
                            palette: palette,
                            height: 30
                        ) {
                            if field.isAudioUpload {
                                audioPickerOpen = true
                            } else {
                                showPicker = true
                            }
                        }
                        .accessibilityIdentifier("upload-\(field.id)")
                    }

                    if field.isImageUpload && maskEditable {
                        GhostButton(title: "编辑蒙版", palette: palette, height: 30) {
                            openMaskEditor()
                        }
                        .accessibilityIdentifier("edit-mask-\(field.id)")
                    }
                }

                if let notice = store.uploadNotices[field.id], !notice.isEmpty {
                    Text(notice)
                        .font(.system(size: 10))
                        .foregroundStyle(palette.textDim)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                // 上传完成后直接试听：从主机的 input 目录拉（type=input）。
                if field.isAudioUpload, !text.isEmpty, let audioUrl = store.inputFileURL(for: text) {
                    AudioPlayerView(url: audioUrl, palette: palette, compact: true)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(palette.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )
        } else if field.isSelect {
            Menu {
                ForEach(field.options, id: \.self) { option in
                    Button(option) {
                        text = option
                        onCommit(option)
                    }
                }
            } label: {
                HStack {
                    Text(text.isEmpty ? "—" : text)
                        .font(.callout.monospaced())
                        .foregroundStyle(palette.text)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .foregroundStyle(palette.textDim)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(palette.card)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )
            }
        } else if field.isBool {
            HStack {
                Text(text == "true" ? "开启" : "关闭")
                    .font(.callout.monospaced())
                    .foregroundStyle(palette.text)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { text == "true" },
                    set: { newValue in
                        text = newValue ? "true" : "false"
                        onCommit(newValue)
                    }
                ))
                .labelsHidden()
                .tint(palette.accent)
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(palette.cardStrong)
            )
        } else {
            TextField("", text: $text)
                .font(.callout.monospaced())
                .foregroundStyle(palette.text)
                .keyboardType(field.isNumber ? .numbersAndPunctuation : .default)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused)
                .onSubmit { commit() }
                .onChange(of: focused) { _, active in
                    if !active { commit() }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(palette.card)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )
        }
    }

    private func commit() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if field.isBool {
            onCommit(trimmed == "true")
        } else if field.isNumber, let value = Double(trimmed) {
            // 数字按数字送，共享层还要按字段类型再做一次校验。
            onCommit(value)
        } else {
            onCommit(trimmed)
        }
    }
}

/// 「全部节点」面板：列出工作流里的所有节点，逐个开关。
/// 对应安卓 WorkflowDetailScreen 里 `全部节点` 打开的底部 sheet。
struct NodeListSheet: View {
    let palette: SpectrumPalette
    /// 点一行跳到主列表对应节点（与安卓搜索列表一致：关浮层、展开并滚动）。
    let onJump: (Int) -> Void
    let onToggle: (Int, Bool) -> Void
    let onNote: (Int, String) -> Void

    @EnvironmentObject private var store: SessionStore
    @Environment(\.dismiss) private var dismiss
    @State private var noteNodeId: Int?
    @State private var noteText = ""
    @State private var query = ""
    @State private var traits: Set<NodeTrait> = []

    var body: some View {
        ZStack {
            SpectrumBackdrop(palette: palette)

            VStack(spacing: 0) {
                SpectrumTopBar(palette: palette, title: "全部节点", onBack: { dismiss() }) {
                    TopBarAction(text: "关闭", palette: palette) { dismiss() }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("\(filtered.count) / \(nodes.count)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(palette.textDim)

                    SpectrumTextField(
                        placeholder: "搜索名称、类型、#id、备注",
                        text: $query,
                        palette: palette
                    )

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(NodeTrait.allCases) { trait in
                                SpectrumChip(
                                    text: trait.label,
                                    selected: traits.contains(trait),
                                    palette: palette
                                ) {
                                    if traits.contains(trait) {
                                        traits.remove(trait)
                                    } else {
                                        traits.insert(trait)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 8)

                ScrollView {
                    VStack(spacing: 9) {
                        ForEach(filtered) { node in
                            row(node)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 2)
                    .padding(.bottom, 24)
                }
            }
            .alert("关闭该节点？", isPresented: bypassAlertBinding) {
                Button("取消", role: .cancel) { store.cancelBypass() }
                Button("仍然关闭", role: .destructive) { store.confirmBypass() }
            } message: {
                Text(store.bypassConfirmation?.reason ?? "")
            }
        }
        .alert("节点备注", isPresented: noteAlertBinding) {
            TextField("比如：这里控制构图", text: $noteText)
            Button("保存") {
                if let id = noteNodeId { onNote(id, noteText) }
                noteNodeId = nil
            }
            Button("清除", role: .destructive) {
                if let id = noteNodeId { onNote(id, "") }
                noteNodeId = nil
            }
            Button("取消", role: .cancel) { noteNodeId = nil }
        }
    }

    private var nodes: [WorkflowNode] {
        store.workflowView?.nodes ?? []
    }

    /// 筛选规则照安卓：类型之间是「或」，待填写是额外的「且」。
    private var filtered: [WorkflowNode] {
        let typeFilters = traits.subtracting([.needsInput])
        return nodes.filter { node in
            let nodeTraits = node.traits
            let typeOk = typeFilters.isEmpty || !nodeTraits.isDisjoint(with: typeFilters)
            let needsOk = !traits.contains(.needsInput) || nodeTraits.contains(.needsInput)
            let note = store.nodeNotes[String(node.id)] ?? ""
            return typeOk && needsOk && node.matches(query, note: note)
        }
    }

    private func row(_ node: WorkflowNode) -> some View {
        let note = store.nodeNotes[String(node.id)] ?? ""
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(node.title.isEmpty ? node.type : node.title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(node.enabled ? palette.text : palette.textDim)
                    .lineLimit(1)
                Text("\(node.type) · \(node.fields.count) 个输入")
                    .font(.system(size: 10))
                    .foregroundStyle(palette.textDim)
                    .lineLimit(1)
                if !note.isEmpty {
                    Text(note)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.textMuted)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 4)

            Button {
                noteText = note
                noteNodeId = node.id
            } label: {
                Image(systemName: note.isEmpty ? "text.bubble" : "text.bubble.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(note.isEmpty ? palette.textDim : palette.accent)
            }
            .buttonStyle(.plain)

            Button {
                onToggle(node.id, node.enabled)
            } label: {
                Image(systemName: node.enabled ? "power.circle.fill" : "power.circle")
                    .font(.system(size: 17))
                    .foregroundStyle(node.enabled ? palette.ok : palette.textDim)
            }
            .buttonStyle(.plain)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            dismiss()
            onJump(node.id)
        }
        .glassCard(palette, padding: 12)
    }

    private var noteAlertBinding: Binding<Bool> {
        Binding(
            get: { noteNodeId != nil },
            set: { if !$0 { noteNodeId = nil } }
        )
    }

    private var bypassAlertBinding: Binding<Bool> {
        Binding(
            get: { store.bypassConfirmation != nil },
            set: { if !$0 { store.cancelBypass() } }
        )
    }
}
