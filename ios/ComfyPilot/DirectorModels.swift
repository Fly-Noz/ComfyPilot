import Foundation

// MARK: - Director 摘要

/// 共享层 `DirectorTimelineView` 的 Swift 副本。只用于专用卡片，不参与提交协议。
struct DirectorSegment: Identifiable {
    let index: Int
    let id: String
    let startFrame: Int
    let endFrame: Int
    let durationSec: Double
    let prompt: String
    let startImage: String?
    let endImage: String?
    let startImagePath: [String]
    let endImagePath: [String]
    let promptPath: [String]
    let continuityFromPrev: Bool

    /// 草稿按稳定 id 跟随排序：用户改了顺序后，提示词草稿不能串到别的分镜上。
    var stableKey: String { id.isEmpty ? "index_\(index)" : id }
}

struct DirectorTimeline {
    let taskType: String
    let width: Int
    let height: Int
    let totalFrames: Int
    let frameRate: Double
    let segments: [DirectorSegment]

    static func parse(_ raw: [String: Any]) -> DirectorTimeline? {
        // 不写成一行 compactMap：Swift 对这种嵌套可选链 + 泛型推断会超时。
        let rawSegments: [[String: Any]] = (raw["segments"] as? [[String: Any]]) ?? []
        var segments: [DirectorSegment] = []
        segments.reserveCapacity(rawSegments.count)
        for (index, item) in rawSegments.enumerated() {
            if let segment = parseSegment(item, index: index) {
                segments.append(segment)
            }
        }
        guard !segments.isEmpty else { return nil }
        // 这里拿到的是共享层 nodeJson 里的 director 摘要，不是原始 timeline_data：
        // 摘要把 taskType / startImage / endImage / 路径都摊平在顶层。
        let taskText = JsonNum.string(raw["taskType"]) ?? ""
        return DirectorTimeline(
            taskType: taskText,
            width: JsonNum.int(raw["width"]) ?? 0,
            height: JsonNum.int(raw["height"]) ?? 0,
            totalFrames: JsonNum.int(raw["totalFrames"]) ?? segments.last?.endFrame ?? 0,
            frameRate: JsonNum.double(raw["frameRate"]) ?? 24.0,
            segments: segments
        )
    }

    private static func parseSegment(_ item: [String: Any], index: Int) -> DirectorSegment? {
        let start = JsonNum.int(item["startFrame"]) ?? JsonNum.int(item["start"]) ?? 0
        let end = JsonNum.int(item["endFrame"]) ?? start
        let prompt = JsonNum.string(item["prompt"]) ?? ""
        let segmentIndex = JsonNum.int(item["index"]) ?? index
        let startPath = stringArray(item["startImagePath"])
        let endPath = stringArray(item["endImagePath"])
        let promptPath = stringArray(item["promptPath"])
        return DirectorSegment(
            index: index,
            id: JsonNum.string(item["id"]) ?? "",
            startFrame: start,
            endFrame: end,
            durationSec: JsonNum.double(item["durationSec"]) ?? (Double(end - start) / 24.0),
            prompt: prompt.trimmingCharacters(in: .whitespacesAndNewlines),
            startImage: clean(JsonNum.string(item["startImage"]) ?? ""),
            endImage: clean(JsonNum.string(item["endImage"]) ?? ""),
            startImagePath: startPath.isEmpty
                ? ["segments", String(segmentIndex), "genImage", "imageFile"] : startPath,
            endImagePath: endPath.isEmpty
                ? ["segments", String(segmentIndex), "endImage", "imageFile"] : endPath,
            promptPath: promptPath.isEmpty
                ? ["segments", String(segmentIndex), "prompt"] : promptPath,
            continuityFromPrev: JsonNum.bool(item["continuityFromPrev"]) ?? false
        )
    }

    private static func stringArray(_ value: Any?) -> [String] {
        let values = value as? [Any] ?? []
        return values.compactMap { $0 as? String }
    }

    private static func clean(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - 分镜结构编辑

/// 对齐 shared 的 `DirectorTimelineEditor`：segments / keyframes / shots 三处镜像、
/// 时长重算、排序复制删除后的 totalFrames 归一化，规则必须与安卓/鸿蒙一致。
enum DirectorTimelineEditor {
    fileprivate static let maxChars = 256 * 1024

    static func updatePrompt(_ text: String, segmentIndex: Int, segmentId: String, prompt: String) -> String? {
        guard var root = parse(text) else { return nil }
        let segments = objArray(root, "segments")
        guard segmentIndex >= 0, segmentIndex < segments.count else { return nil }
        let targetId = segmentId.isEmpty ? (JsonNum.string(segments[segmentIndex]["id"]) ?? "") : segmentId
        root = patchArray(root, "segments", index: segmentIndex, id: targetId) { item in
            var next = item
            next["prompt"] = prompt
            return next
        }
        for container in ["keyframes", "shots"] {
            root = patchArray(root, container, index: segmentIndex, id: targetId) { item in
                var next = item
                next["prompt"] = prompt
                return next
            }
        }
        return serialize(root)
    }

    static func updateDuration(
        _ text: String,
        segmentIndex: Int,
        segmentId: String,
        seconds: Double
    ) -> String? {
        guard seconds > 0, var root = parse(text) else { return nil }
        var segments = objArray(root, "segments")
        guard segmentIndex >= 0, segmentIndex < segments.count else { return nil }
        _ = segmentId // 时长按当前顺序改；归一化时再按 id 同步 keyframes/shots
        let fps = max(JsonNum.double(root["frameRate"]) ?? 24.0, 1.0)
        let length = max(Int((seconds * fps).rounded()), 1)
        var segment = segments[segmentIndex]
        segment["length"] = length
        segment["frameCount"] = length
        segment["durationSec"] = Double(length) / fps
        segments[segmentIndex] = segment
        root["segments"] = segments
        return serialize(normalize(root))
    }

    static func deleteSegment(_ text: String, segmentIndex: Int) -> String? {
        guard var root = parse(text) else { return nil }
        let selected = selectedSegmentIds(root)
        var segments = objArray(root, "segments")
        guard segmentIndex >= 0, segmentIndex < segments.count else { return nil }
        segments.remove(at: segmentIndex)
        root["segments"] = segments
        return serialize(syncRunSelection(normalize(root), selectedIds: selected))
    }

    static func moveSegment(_ text: String, segmentIndex: Int, delta: Int) -> String? {
        guard var root = parse(text) else { return nil }
        let selected = selectedSegmentIds(root)
        var segments = objArray(root, "segments")
        let target = segmentIndex + delta
        guard segmentIndex >= 0, segmentIndex < segments.count,
              target >= 0, target < segments.count else { return nil }
        let item = segments.remove(at: segmentIndex)
        segments.insert(item, at: target)
        root["segments"] = segments
        return serialize(syncRunSelection(normalize(root), selectedIds: selected))
    }

    static func duplicateSegment(_ text: String, segmentIndex: Int) -> String? {
        guard var root = parse(text) else { return nil }
        let selected = selectedSegmentIds(root)
        let segments = objArray(root, "segments")
        guard segmentIndex >= 0, segmentIndex < segments.count else { return nil }
        let base = segments[segmentIndex]
        let baseId = JsonNum.string(base["id"]) ?? ""
        let newId = nextSegmentId(segments)
        var copy = base
        copy["id"] = newId
        var nextSegments = segments
        nextSegments.insert(copy, at: segmentIndex + 1)

        var keyframes = objArray(root, "keyframes")
        for keyframe in keyframes.filter({ matches(baseId, JsonNum.string($0["id"]) ?? "") }) {
            let oldId = JsonNum.string(keyframe["id"]) ?? ""
            let suffix = (!baseId.isEmpty && oldId.hasPrefix(baseId))
                ? String(oldId.dropFirst(baseId.count)) : ""
            var added = keyframe
            added["id"] = newId + suffix
            keyframes.append(added)
        }
        var shots = objArray(root, "shots")
        for shot in shots.filter({ matches(baseId, JsonNum.string($0["id"]) ?? "") }) {
            var added = shot
            added["id"] = newId
            shots.append(added)
        }

        root["segments"] = nextSegments
        if root["keyframes"] != nil { root["keyframes"] = keyframes }
        if root["shots"] != nil { root["shots"] = shots }
        return serialize(syncRunSelection(normalize(root), selectedIds: selected))
    }

    /// 新增空白分镜：继承结构但不复制图片/提示词/引用，默认 5 秒。
    /// 对齐 shared `DirectorTimelineEditor.addBlankSegment`。
    static func addBlankSegment(_ text: String, segmentIndex: Int) -> String? {
        guard var root = parse(text) else { return nil }
        let selected = selectedSegmentIds(root)
        let segments = objArray(root, "segments")
        guard !segments.isEmpty else { return nil }
        let baseIndex = min(max(segmentIndex, 0), segments.count - 1)
        let base = segments[baseIndex]
        let fps = max(JsonNum.double(root["frameRate"]) ?? 24.0, 1.0)
        let baseId = JsonNum.string(base["id"]) ?? ""
        let newId = nextSegmentId(segments)
        let length = max(Int((5.0 * fps).rounded()), 1)
        var copy = base
        copy["id"] = newId
        copy["start"] = 0
        copy["length"] = length
        copy["frameCount"] = length
        copy["durationSec"] = Double(length) / fps
        copy["prompt"] = ""
        copy["endImage"] = ["imageFile": ""]
        copy["genImage"] = ["imageFile": ""]
        copy["refs"] = [] as [Any]
        copy["refAudios"] = [] as [Any]
        copy["refVideos"] = [] as [Any]
        var nextSegments = segments
        nextSegments.insert(copy, at: baseIndex + 1)

        var keyframes = objArray(root, "keyframes")
        let baseKeyframes = keyframes.filter { matches(baseId, JsonNum.string($0["id"]) ?? "") }
        for keyframe in baseKeyframes {
            let oldId = JsonNum.string(keyframe["id"]) ?? ""
            let suffix = (!baseId.isEmpty && oldId.hasPrefix(baseId))
                ? String(oldId.dropFirst(baseId.count)) : ""
            var added = keyframe
            added["id"] = newId + suffix
            added["imageFile"] = ""
            added["width"] = 0
            added["height"] = 0
            added["prompt"] = ""
            keyframes.append(added)
        }
        var shots = objArray(root, "shots")
        let baseShots = shots.filter { matches(baseId, JsonNum.string($0["id"]) ?? "") }
        for shot in baseShots {
            var added = shot
            added["id"] = newId
            added["prompt"] = ""
            added["startImage"] = NSNull()
            added["endImage"] = NSNull()
            shots.append(added)
        }

        root["segments"] = nextSegments
        if root["keyframes"] != nil { root["keyframes"] = keyframes }
        if root["shots"] != nil { root["shots"] = shots }
        return serialize(syncRunSelection(normalize(root), selectedIds: selected))
    }

    /// 重算 start / length / frameCount / durationSec / totalFrames，并把 keyframes/shots
    /// 按稳定 id 归到所属分镜。与 shared 的 normalize 一一对应。
    private static func normalize(_ source: [String: Any]) -> [String: Any] {
        var root = source
        let fps = max(JsonNum.double(root["frameRate"]) ?? 24.0, 1.0)
        let segments = objArray(root, "segments")
        let keyframes = objArray(root, "keyframes")
        let shots = objArray(root, "shots")
        var usedKeyframes = Set<Int>()
        var usedShots = Set<Int>()
        var cursor = 0
        var nextSegments: [[String: Any]] = []
        var nextKeyframes: [[String: Any]] = []
        var nextShots: [[String: Any]] = []

        for segment in segments {
            let rawLength = JsonNum.int(segment["length"])
                ?? JsonNum.int(segment["frameCount"])
                ?? Int((JsonNum.double(segment["durationSec"]) ?? 0) * fps)
            let length = max(rawLength, 1)
            let id = JsonNum.string(segment["id"]) ?? ""
            var next = segment
            next["start"] = cursor
            next["length"] = length
            next["frameCount"] = length
            next["durationSec"] = Double(length) / fps
            nextSegments.append(next)

            var group: [(offset: Int, element: [String: Any])] = []
            for (index, item) in keyframes.enumerated() {
                if usedKeyframes.contains(index) { continue }
                let itemId = JsonNum.string(item["id"]) ?? ""
                if matches(id, itemId) { group.append((index, item)) }
            }
            var weightSum = 0
            for entry in group {
                let rawWeight = JsonNum.int(entry.element["frameCount"]) ?? JsonNum.int(entry.element["length"]) ?? 1
                weightSum += max(rawWeight, 1)
            }
            let totalWeight = max(weightSum, 1)
            var usedFrames = 0
            for (groupIndex, entry) in group.enumerated() {
                usedKeyframes.insert(entry.offset)
                let remaining = max(length - usedFrames, 1)
                let rawWeight = JsonNum.int(entry.element["frameCount"]) ?? JsonNum.int(entry.element["length"]) ?? 1
                let weight = max(rawWeight, 1)
                var frames = remaining
                if groupIndex != group.count - 1 {
                    let scaled = Double(length) * Double(weight) / Double(totalWeight)
                    frames = min(max(Int(scaled.rounded()), 1), remaining)
                }
                var keyframe = entry.element
                keyframe["start"] = cursor + usedFrames
                keyframe["length"] = frames
                keyframe["frameCount"] = frames
                keyframe["durationSec"] = Double(frames) / fps
                nextKeyframes.append(keyframe)
                usedFrames += frames
            }

            for (index, item) in shots.enumerated() {
                if usedShots.contains(index) { continue }
                let itemId = JsonNum.string(item["id"]) ?? ""
                if !matches(id, itemId) { continue }
                usedShots.insert(index)
                var shot = item
                shot["durationSec"] = Double(length) / fps
                if item["start"] != nil { shot["start"] = cursor }
                if item["length"] != nil { shot["length"] = length }
                if item["frameCount"] != nil { shot["frameCount"] = length }
                nextShots.append(shot)
            }
            cursor += length
        }

        root["segments"] = nextSegments
        if source["keyframes"] != nil { root["keyframes"] = nextKeyframes }
        if source["shots"] != nil { root["shots"] = nextShots }
        root["totalFrames"] = cursor
        root["durationSec"] = Double(cursor) / fps
        normalizeBatchWorkspaces(&root)
        return root
    }

    /// 切换工作区时子 timeline 也要跟着重算，否则帧数与主时间轴对不上。
    private static func normalizeBatchWorkspaces(_ root: inout [String: Any]) {
        guard let batch = root["batchWorkspaces"] as? [String: Any] else { return }
        var next: [String: Any] = [:]
        for (name, value) in batch {
            if var child = value as? [String: Any] {
                normalizeBatchWorkspaces(&child)
                next[name] = normalize(child)
            } else {
                next[name] = value
            }
        }
        root["batchWorkspaces"] = next
    }

    /// 选择运行按稳定 id 跟随；删掉最后一个选中分镜后退回全量运行，
    /// 否则插件会因为“开启选择运行但没有勾选片段”报错。
    private static func selectedSegmentIds(_ root: [String: Any]) -> [String] {
        guard JsonNum.bool(root["runSelectEnabled"]) == true,
              let selection = root["runSelection"] as? [Any] else { return [] }
        let segments = objArray(root, "segments")
        var ids: [String] = []
        for value in selection {
            guard let index = JsonNum.int(value), index >= 0, index < segments.count,
                  let id = JsonNum.string(segments[index]["id"]) else { continue }
            ids.append(id)
        }
        return ids
    }

    private static func syncRunSelection(
        _ source: [String: Any],
        selectedIds: [String]
    ) -> [String: Any] {
        var root = source
        guard JsonNum.bool(root["runSelectEnabled"]) == true else { return root }
        let segments = objArray(root, "segments")
        var indexById: [String: Int] = [:]
        for (index, segment) in segments.enumerated() {
            if let id = JsonNum.string(segment["id"]) { indexById[id] = index }
        }
        var selection: [Int] = []
        for id in selectedIds {
            if let index = indexById[id] { selection.append(index) }
        }
        selection.sort()
        root["runSelection"] = selection
        if selection.isEmpty { root["runSelectEnabled"] = false }
        return root
    }

    private static func patchArray(
        _ source: [String: Any],
        _ container: String,
        index: Int,
        id: String,
        patch: ([String: Any]) -> [String: Any]
    ) -> [String: Any] {
        guard let array = source[container] as? [[String: Any]] else { return source }
        var matched = false
        let updated: [[String: Any]] = array.enumerated().map { itemIndex, item in
            let itemId = JsonNum.string(item["id"]) ?? ""
            let hit = (!id.isEmpty && !itemId.isEmpty) ? matches(id, itemId) : itemIndex == index
            guard hit else { return item }
            matched = true
            return patch(item)
        }
        var root = source
        if matched { root[container] = updated }
        return root
    }

    private static func matches(_ segmentId: String, _ itemId: String) -> Bool {
        guard !segmentId.isEmpty, !itemId.isEmpty else { return false }
        return itemId == segmentId || itemId.hasPrefix(segmentId + "_")
    }

    private static func nextSegmentId(_ segments: [[String: Any]]) -> String {
        let ids = Set(segments.compactMap { JsonNum.string($0["id"]) })
        var index = segments.count + 1
        while ids.contains("cp_seg_\(index)") { index += 1 }
        return "cp_seg_\(index)"
    }

    private static func parse(_ text: String) -> [String: Any]? {
        guard text.utf8.count <= maxChars, let data = text.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func serialize(_ root: [String: Any]) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: root) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func objArray(_ root: [String: Any], _ key: String) -> [[String: Any]] {
        root[key] as? [[String: Any]] ?? []
    }
}

// MARK: - 内嵌 JSON 图片字段写回

/// 与 shared 的 `NestedJsonImages.replace` 同规则：只改目标叶子，解析失败返回 nil，
/// 由调用方保留原值，绝不用空串覆盖整段 timeline_data。
enum NestedJson {
    static func replace(_ text: String, path: [String], replacement: String) -> String? {
        guard !path.isEmpty, text.utf8.count <= DirectorTimelineEditor.maxChars,
              let data = text.data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) else { return nil }
        guard let updated = replaceAt(root, path: path, index: 0, replacement: replacement),
              let out = try? JSONSerialization.data(withJSONObject: updated) else { return nil }
        return String(data: out, encoding: .utf8)
    }

    private static func replaceAt(_ element: Any, path: [String], index: Int, replacement: String) -> Any? {
        guard index < path.count else { return nil }
        let key = path[index]
        let last = index == path.count - 1
        if var object = element as? [String: Any] {
            guard object[key] != nil else { return nil }
            if last {
                object[key] = replacement
                return object
            }
            guard let child = replaceAt(object[key]!, path: path, index: index + 1, replacement: replacement) else {
                return nil
            }
            object[key] = child
            return object
        }
        if let array = element as? [Any], let childIndex = Int(key),
           childIndex >= 0, childIndex < array.count {
            var next = array
            if last {
                next[childIndex] = replacement
                return next
            }
            guard let child = replaceAt(array[childIndex], path: path, index: index + 1, replacement: replacement) else {
                return nil
            }
            next[childIndex] = child
            return next
        }
        return nil
    }
}

/// JSONSerialization 桥接出来的数字既可能是 NSNumber 也可能是 Int/Double，统一在这里取。
enum JsonNum {
    static func string(_ value: Any?) -> String? {
        if value is Bool { return nil }
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    static func int(_ value: Any?) -> Int? {
        if value is Bool { return nil }
        if let number = value as? NSNumber { return number.intValue }
        if let text = value as? String { return Int(text) }
        return nil
    }

    static func double(_ value: Any?) -> Double? {
        if value is Bool { return nil }
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text) }
        return nil
    }

    static func bool(_ value: Any?) -> Bool? {
        if let flag = value as? Bool { return flag }
        if let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() {
            return number.boolValue
        }
        return nil
    }
}
