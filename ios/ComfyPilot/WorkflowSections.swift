import Foundation

/// 节点图分区规划：照搬安卓 WorkflowDetailScreen.kt 的 planGraphSections。
///
/// 多个输出图可以共享同一个上游节点（如两个输出分组共用同一个 KSampler）。
/// 与安卓共用同一套规则：
/// - 置顶且会提交的节点统一提到最前（优先级最高，不进共享分区）
/// - 其余被多个顶层图共享的节点放进「共享节点」分区
/// - 普通图分区只认领独有节点；memberCount 仍按图原始成员统计
struct WorkflowSectionChild: Identifiable {
    let id: String
    let title: String
    let enabled: Bool
    let nodes: [WorkflowNode]
}

struct WorkflowSection: Identifiable {
    let id: String
    let title: String
    let enabled: Bool
    /// 该图原本包含的可见节点数，包含被提到顶部共享/置顶分区的节点。
    let memberCount: Int
    let submitCount: Int
    let sharedCount: Int
    let pinnedCount: Int
    let nodes: [WorkflowNode]
    let children: [WorkflowSectionChild]
}

struct WorkflowSectionPlan {
    let sections: [WorkflowSection]
    let pinned: [WorkflowNode]
    let shared: [WorkflowNode]
    let sharedOwners: [String]
    let rest: [WorkflowNode]
}

enum WorkflowSectionPlanner {
    /// 按顺序认领图中的节点；已被前面分区展示的节点不再重复出现。
    static func claimGraphNodesOnce(
        graph: WorkflowGraphChip,
        orderedNodes: [WorkflowNode],
        claimedNodeIds: inout Set<Int>
    ) -> [WorkflowNode] {
        let ids = Set(graph.nodeIds)
        var result: [WorkflowNode] = []
        for node in orderedNodes {
            if ids.contains(node.id) && claimedNodeIds.insert(node.id).inserted {
                result.append(node)
            }
        }
        return result
    }

    static func plan(
        graphs: [WorkflowGraphChip],
        orderedNodes: [WorkflowNode],
        selectedGraphIds: Set<String>,
        pinnedNodeIds: Set<Int>
    ) -> WorkflowSectionPlan {
        let parents = graphs.filter { $0.parentId.isEmpty }

        var pinned: [WorkflowNode] = []
        for node in orderedNodes {
            if node.orderReachable && pinnedNodeIds.contains(node.id) {
                pinned.append(node)
            }
        }
        var pinnedVisibleIds = Set<Int>()
        for node in pinned { pinnedVisibleIds.insert(node.id) }

        var visibleIds = Set<Int>()
        for node in orderedNodes { visibleIds.insert(node.id) }

        // 每个顶层图认领自己包含的可见节点；被多于一个图包含的算共享节点。
        var ownerCount: [Int: Int] = [:]
        for graph in parents {
            var seen = Set<Int>()
            for id in graph.nodeIds {
                if !visibleIds.contains(id) || seen.contains(id) { continue }
                seen.insert(id)
                ownerCount[id, default: 0] += 1
            }
        }
        var sharedIds = Set<Int>()
        for (id, count) in ownerCount where count > 1 {
            sharedIds.insert(id)
        }

        // 置顶共享节点已经进入最前面的置顶分区，不再在共享分区重复出现。
        var shared: [WorkflowNode] = []
        var visibleSharedIds = Set<Int>()
        for node in orderedNodes {
            if sharedIds.contains(node.id) && !pinnedVisibleIds.contains(node.id) {
                shared.append(node)
                visibleSharedIds.insert(node.id)
            }
        }

        var sharedOwners: [String] = []
        for graph in parents {
            let ownsShared = graph.nodeIds.contains { visibleSharedIds.contains($0) }
            if ownsShared && !sharedOwners.contains(graph.title) {
                sharedOwners.append(graph.title)
            }
        }

        var childrenByParent: [String: [WorkflowGraphChip]] = [:]
        for graph in graphs where !graph.parentId.isEmpty {
            childrenByParent[graph.parentId, default: []].append(graph)
        }
        var enabledParents: [WorkflowGraphChip] = []
        var disabledParents: [WorkflowGraphChip] = []
        for graph in parents {
            if selectedGraphIds.contains(graph.id) {
                enabledParents.append(graph)
            } else {
                disabledParents.append(graph)
            }
        }

        var claimed = pinnedVisibleIds
        claimed.formUnion(visibleSharedIds)

        var sections: [WorkflowSection] = []
        for parent in enabledParents + disabledParents {
            let parentIds = Set(parent.nodeIds)
            var memberCount = 0
            var submitCount = 0
            var memberShared = 0
            var memberPinned = 0
            for node in orderedNodes where parentIds.contains(node.id) {
                memberCount += 1
                if node.reachable { submitCount += 1 }
                if visibleSharedIds.contains(node.id) { memberShared += 1 }
                if pinnedVisibleIds.contains(node.id) { memberPinned += 1 }
            }
            let nodes = claimGraphNodesOnce(
                graph: parent,
                orderedNodes: orderedNodes,
                claimedNodeIds: &claimed
            )
            var children: [WorkflowSectionChild] = []
            for child in childrenByParent[parent.id] ?? [] {
                let childNodes = claimGraphNodesOnce(
                    graph: child,
                    orderedNodes: orderedNodes,
                    claimedNodeIds: &claimed
                )
                children.append(
                    WorkflowSectionChild(
                        id: child.id,
                        title: child.title,
                        enabled: selectedGraphIds.contains(child.id),
                        nodes: childNodes
                    )
                )
            }
            // 只带子图、自己没有直接节点的分区也要留着，否则子图整块消失。
            if memberCount == 0 && children.isEmpty { continue }
            sections.append(
                WorkflowSection(
                    id: parent.id,
                    title: parent.title,
                    enabled: selectedGraphIds.contains(parent.id),
                    memberCount: memberCount,
                    submitCount: submitCount,
                    sharedCount: memberShared,
                    pinnedCount: memberPinned,
                    nodes: nodes,
                    children: children
                )
            )
        }

        var groupedIds = Set<Int>()
        for graph in graphs {
            for id in graph.nodeIds { groupedIds.insert(id) }
        }
        var rest: [WorkflowNode] = []
        for node in orderedNodes where !groupedIds.contains(node.id) {
            rest.append(node)
        }
        return WorkflowSectionPlan(
            sections: sections,
            pinned: pinned,
            shared: shared,
            sharedOwners: sharedOwners,
            rest: rest
        )
    }
}
