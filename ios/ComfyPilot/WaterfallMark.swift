import Foundation

/// 瀑布流会话任务标记，与 Android / HarmonyOS 保持一致。
enum WaterfallMark {
    static let prefix = "waterfall::"

    static func path(of workflowPath: String) -> String {
        prefix + workflowPath
    }

    static func isPath(_ workflowPath: String?) -> Bool {
        guard let workflowPath else { return false }
        return workflowPath.hasPrefix(prefix)
    }
}
