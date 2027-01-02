import Foundation

/// 一个可编辑输入项。字段来自共享层的 `workflowView` 响应，Swift 不重算任何规则。
struct WorkflowField: Identifiable {
    let nodeId: Int
    /// 节点类型。判断「能不能选图上传」要靠它（LoadImage 的 image 控件）。
    let nodeType: String
    let inputName: String
    let label: String
    let type: String
    let options: [String]
    let valueText: String
    let valueKind: String
    let linked: Bool
    let sourceLabel: String
    let required: Bool
    /// 是不是前端控件（可调），以及是不是常用参数——决定节点卡默认展开与否。
    let widget: Bool
    let common: Bool
    /// 上传槽位类型：`image` / `audio`；nil 表示普通字段。
    /// 由 shared 的 `uploadKind` 给出（LoadImage.image、LoadAudio.audio）。
    let uploadKind: String?

    var id: String { "\(nodeId).\(inputName)" }

    var isSelect: Bool { !options.isEmpty }
    var isBool: Bool { valueKind == "boolean" }
    var isNumber: Bool { valueKind == "number" }

    /// 由连线提供值的字段不给编辑：真正的值在上游节点，改了也不会生效。
    var editable: Bool { !linked }

    /// 图片上传槽位。旧版 shared 不带 uploadKind 时按节点类型兜底。
    var isImageUpload: Bool {
        if let kind = uploadKind { return kind == "image" }
        return nodeType == "LoadImage" && inputName == "image"
    }

    /// 音频上传槽位（LoadAudio.audio）。
    var isAudioUpload: Bool { uploadKind == "audio" }

    /// 从父级 STRING JSON 拆出的内嵌图片字段（Director 的 timeline_data 等）。
    let nestedPath: [String]
    let nestedParentInput: String?
    let nestedParentValue: String?

    var isNestedImageUpload: Bool { nestedParentInput != nil && !nestedPath.isEmpty }
}

struct WorkflowNode: Identifiable {
    let id: Int
    let type: String
    let title: String
    let enabled: Bool
    let missing: Bool
    /// 没连到输出节点：提交时会被跳过，卡片上要说明。
    let reachable: Bool
    /// 排序用可达性（忽略单节点开关），与 shared 的 orderReachable 一致。
    let orderReachable: Bool
    /// 有必填项还没填。
    let needsInput: Bool
    /// 节点输出含 MASK：图片字段可以编辑蒙版（shared 的 WorkflowFields 规则）。
    let maskEditable: Bool
    /// 子图标签；同一标签的节点在列表里合成一簇。
    let subgraph: String
    let subgraphWidgets: String
    /// MiniMax H3 Director 的分镜摘要；其他节点为 nil。
    let director: DirectorTimeline?
    let fields: [WorkflowField]

    /// 安卓的默认展开规则：置顶，或含「常用且可调的控件字段」。
    var autoExpanded: Bool {
        fields.contains { $0.common && $0.widget && !$0.linked }
    }

    /// 「全部节点」筛选用的粗粒度类型，规则照 WorkflowNodeTraits.of：
    /// 只按已有输入类型分类，一个节点可以命中多个。
    var traits: Set<NodeTrait> {
        var set: Set<NodeTrait> = []
        if needsInput { set.insert(.needsInput) }
        if type == "LoadImage" { set.insert(.image) }
        for field in fields {
            switch field.type {
            case "IMAGE": set.insert(.image)
            case "STRING": set.insert(.text)
            case "INT", "FLOAT": set.insert(.number)
            default: break
            }
        }
        return set
    }

    /// 搜索匹配：节点名、类型、#id、备注、字段类型；空关键词匹配全部。
    func matches(_ query: String, note: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        var haystacks = [title, type, "#\(id)"]
        if !note.isEmpty { haystacks.append(note) }
        haystacks.append(contentsOf: fields.map { $0.type })
        return haystacks.contains { $0.localizedCaseInsensitiveContains(trimmed) }
    }
}

enum NodeTrait: String, CaseIterable, Identifiable {
    case image
    case text
    case number
    case needsInput

    var id: String { rawValue }

    var label: String {
        switch self {
        case .image: return "图像输入"
        case .text: return "文本输入"
        case .number: return "数值输入"
        case .needsInput: return "待填写"
        }
    }
}

struct WorkflowGraphChip: Identifiable {
    let id: String
    let title: String
    /// 工作流文件里的默认启用状态。
    let enabled: Bool
    /// 当前会话实际选中的状态（shared 的 `selectedGraphIds`）。
    let selected: Bool
    /// 子图才有父 id；顶层图是空串。
    let parentId: String
    let nodeIds: [Int]
    /// 有输出节点的才是「可独立启停的图」；辅助图组没有输出。
    let outputNodeIds: [Int]
}

/// 画布上的一个节点：坐标来自工作流文件，可能是任意尺度（ComfyUI 前端按 1x 存）。
struct GraphNode: Identifiable {
    let id: Int
    let type: String
    let title: String
    let mode: Int
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    let inputs: [GraphSlot]
    let outputs: [GraphSlot]

    var label: String { title.isEmpty ? type : title }
}

struct GraphSlot: Identifiable {
    var id: String { "\(name)-\(index)" }
    let index: Int
    let name: String
    let type: String
    let linkId: Int
}

/// 一条连线：从 origin 节点的第 originSlot 个输出，到 target 节点的第 targetSlot 个输入。
struct GraphLink: Identifiable {
    let id: Int
    let originId: Int
    let originSlot: Int
    let targetId: Int
    let targetSlot: Int
    let type: String
}

/// 只读节点图。共享层已经算好每个节点的实际模式（含本次会话的开关），这里不重算规则。
struct WorkflowGraph {
    var nodes: [GraphNode] = []
    var links: [GraphLink] = []

    static func parse(_ object: [String: Any]) -> WorkflowGraph? {
        guard object["nodes"] is [[String: Any]] else { return nil }
        var graph = WorkflowGraph()
        graph.nodes = (object["nodes"] as? [[String: Any]] ?? []).map { raw in
            GraphNode(
                id: Int(int64(raw["id"])),
                type: string(raw["type"]),
                title: string(raw["title"]),
                mode: Int(int64(raw["mode"])),
                x: double(raw["x"]),
                y: double(raw["y"]),
                width: max(double(raw["w"]), 80),
                height: max(double(raw["h"]), 40),
                inputs: (raw["inputs"] as? [[String: Any]] ?? []).enumerated().map { index, slot in
                    GraphSlot(
                        index: index,
                        name: string(slot["name"]),
                        type: string(slot["type"]),
                        linkId: Int(int64(slot["linkId"]))
                    )
                },
                outputs: (raw["outputs"] as? [[String: Any]] ?? []).enumerated().map { index, slot in
                    GraphSlot(
                        index: index,
                        name: string(slot["name"]),
                        type: string(slot["type"]),
                        linkId: 0
                    )
                }
            )
        }
        graph.links = (object["links"] as? [[String: Any]] ?? []).map { raw in
            GraphLink(
                id: Int(int64(raw["id"])),
                originId: Int(int64(raw["originId"])),
                originSlot: Int(int64(raw["originSlot"])),
                targetId: Int(int64(raw["targetId"])),
                targetSlot: Int(int64(raw["targetSlot"])),
                type: string(raw["type"])
            )
        }
        return graph
    }

    private static func double(_ value: Any?) -> Double {
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text) ?? 0 }
        return 0
    }

    private static func int64(_ value: Any?) -> Int64 {
        if let number = value as? NSNumber { return number.int64Value }
        if let text = value as? String { return Int64(text) ?? 0 }
        return 0
    }

    private static func string(_ value: Any?) -> String {
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return ""
    }
}

/// `{"op":"view"}` 的响应。
struct WorkflowView {
    var ok = false
    var state = ""
    var path = ""
    var name = ""
    var canSubmit = false
    var blockReason = ""
    var message = ""
    var problems: [String] = []
    var warnings: [String] = []
    var pendingNodeClasses: [String] = []
    var missingNodeClasses: [String] = []
    var graphs: [WorkflowGraphChip] = []
    var nodes: [WorkflowNode] = []
    var commonFields: [WorkflowField] = []
    /// 只读节点图（坐标 + 连线）。共享层没给就为空。
    var graph: WorkflowGraph?

    var visibleNodes: [WorkflowNode] { nodes.filter { !$0.fields.isEmpty } }

    static func parse(_ json: String) -> WorkflowView? {
        guard let data = json.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return nil
        }
        var view = WorkflowView()
        view.ok = bool(object["ok"])
        view.state = string(object["state"])
        view.path = string(object["path"])
        view.name = string(object["name"])
        view.canSubmit = bool(object["canSubmit"])
        view.blockReason = string(object["blockReason"])
        view.message = string(object["message"])

        view.problems = (object["problems"] as? [[String: Any]] ?? []).compactMap { problem in
            let text = string(problem["message"])
            return text.isEmpty ? nil : text
        }
        view.warnings = (object["warnings"] as? [Any] ?? []).compactMap { $0 as? String }
        view.pendingNodeClasses = (object["pendingNodeClasses"] as? [Any] ?? []).compactMap { $0 as? String }
        view.missingNodeClasses = (object["missingNodeClasses"] as? [Any] ?? []).compactMap { $0 as? String }

        view.graphs = (object["graphs"] as? [[String: Any]] ?? []).map { graph in
            WorkflowGraphChip(
                id: string(graph["id"]),
                title: string(graph["title"]),
                enabled: bool(graph["enabled"]),
                selected: graph["selected"] != nil ? bool(graph["selected"]) : bool(graph["enabled"]),
                parentId: string(graph["parentId"]),
                nodeIds: (graph["nodeIds"] as? [Any] ?? []).map { Int(int64($0)) },
                outputNodeIds: (graph["outputNodeIds"] as? [Any] ?? []).map { Int(int64($0)) }
            )
        }
        view.nodes = (object["nodes"] as? [[String: Any]] ?? []).map { node in
            WorkflowNode(
                id: Int(int64(node["id"])),
                type: string(node["type"]),
                title: string(node["title"]).isEmpty ? string(node["displayName"]) : string(node["title"]),
                enabled: bool(node["enabled"]),
                missing: bool(node["missing"]),
                reachable: bool(node["reachable"]),
                orderReachable: node["orderReachable"] != nil
                    ? bool(node["orderReachable"])
                    : bool(node["reachable"]),
                needsInput: bool(node["needsInput"]),
                maskEditable: bool(node["maskEditable"]),
                subgraph: string(node["subgraph"]),
                subgraphWidgets: string(node["subgraphWidgets"]),
                director: (node["director"] as? [String: Any]).flatMap { DirectorTimeline.parse($0) },
                fields: (node["fields"] as? [[String: Any]] ?? []).map { field($0) }
            )
        }
        view.commonFields = (object["commonFields"] as? [[String: Any]] ?? []).map { field($0) }
        if let raw = object["graph"] as? [String: Any] {
            view.graph = WorkflowGraph.parse(raw)
        }
        return view
    }

    private static func field(_ raw: [String: Any]) -> WorkflowField {
        WorkflowField(
            nodeId: Int(int64(raw["nodeId"])),
            nodeType: string(raw["nodeType"]),
            inputName: string(raw["inputName"]),
            label: string(raw["label"]),
            type: string(raw["type"]),
            options: (raw["options"] as? [Any] ?? []).compactMap { $0 as? String },
            valueText: string(raw["valueText"]),
            valueKind: string(raw["valueKind"]),
            linked: bool(raw["linked"]),
            sourceLabel: string(raw["fromNodeLabel"]),
            required: bool(raw["required"]),
            widget: bool(raw["widget"]),
            common: bool(raw["common"]),
            uploadKind: raw["uploadKind"] as? String,
            nestedPath: (raw["nestedPath"] as? [Any] ?? []).compactMap { $0 as? String },
            nestedParentInput: raw["nestedParentInput"] as? String,
            nestedParentValue: raw["nestedParentValue"] as? String
        )
    }

    private static func string(_ value: Any?) -> String {
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return ""
    }

    private static func bool(_ value: Any?) -> Bool {
        if let flag = value as? Bool { return flag }
        if let number = value as? NSNumber { return number.boolValue }
        return false
    }

    private static func int64(_ value: Any?) -> Int64 {
        if let number = value as? NSNumber { return number.int64Value }
        if let text = value as? String { return Int64(text) ?? 0 }
        return 0
    }
}
