import Foundation

/// 瀑布流会话任务标记，与 Android / HarmonyOS 保持一致。
enum WaterfallMark {
    static let prefix = "waterfall::"

    static func path(of workflowPath: String, batchId: String = "") -> String {
        batchId.isEmpty ? prefix + workflowPath : "\(prefix)\(batchId)::\(workflowPath)"
    }

    static func isPath(_ workflowPath: String?) -> Bool {
        guard let workflowPath else { return false }
        return workflowPath.hasPrefix(prefix)
    }

    static func sourcePath(of workflowPath: String?) -> String? {
        guard let workflowPath, workflowPath.hasPrefix(prefix) else { return nil }
        let body = String(workflowPath.dropFirst(prefix.count))
        if let range = body.range(of: "::") {
            return String(body[range.upperBound...])
        }
        return body
    }
}
