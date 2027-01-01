package com.comfypilot.app.ui

import com.comfypilot.core.workflow.WorkflowGraph
import com.comfypilot.core.workflow.WorkflowNodeView
import org.junit.Assert.assertEquals
import org.junit.Test

class GraphMembershipTest {

    @Test
    fun `pinned nodes come before shared nodes and are never duplicated`() {
        val graphA = graph(id = "A", nodeIds = setOf(1, 2, 3))
        val graphB = graph(id = "B", nodeIds = setOf(3, 4))
        val orderedNodes = listOf(node(1), node(2), node(3), node(4))

        val exclusivePinned = planGraphSections(
            listOf(graphA, graphB), orderedNodes, setOf("A", "B"), pinnedNodeIds = setOf(1),
        )
        assertEquals(listOf(1), exclusivePinned.pinnedNodes.map { it.id })
        assertEquals(listOf(3), exclusivePinned.sharedNodes.map { it.id })
        assertEquals(listOf(2), exclusivePinned.sections[0].nodes.map { it.id })
        assertEquals(listOf(4), exclusivePinned.sections[1].nodes.map { it.id })
        assertEquals(listOf(1, 0), exclusivePinned.sections.map { it.pinnedCount })
        assertEquals(listOf(1, 1), exclusivePinned.sections.map { it.sharedCount })

        val sharedPinned = planGraphSections(
            listOf(graphA, graphB), orderedNodes, setOf("A", "B"), pinnedNodeIds = setOf(3),
        )
        assertEquals(listOf(3), sharedPinned.pinnedNodes.map { it.id })
        assertEquals(emptyList<Int>(), sharedPinned.sharedNodes.map { it.id })
        assertEquals(listOf(1, 2), sharedPinned.sections[0].nodes.map { it.id })
        assertEquals(listOf(4), sharedPinned.sections[1].nodes.map { it.id })
        assertEquals(listOf(1, 1), sharedPinned.sections.map { it.pinnedCount })
        assertEquals(listOf(0, 0), sharedPinned.sections.map { it.sharedCount })
    }

    @Test
    fun `shared nodes get their own section and graph counts keep original membership`() {
        val graphA = graph(id = "A", nodeIds = setOf(1, 2, 3))
        val graphB = graph(id = "B", nodeIds = setOf(3, 4))
        val orderedNodes = listOf(node(1), node(2), node(3), node(4))

        val plan = planGraphSections(listOf(graphA, graphB), orderedNodes, setOf("A", "B"))

        assertEquals(listOf(3), plan.sharedNodes.map { it.id })
        assertEquals(listOf("A", "B"), plan.sharedOwnerTitles)
        assertEquals(listOf(1, 2), plan.sections[0].nodes.map { it.id })
        assertEquals(listOf(4), plan.sections[1].nodes.map { it.id })
        assertEquals(listOf(3, 2), plan.sections.map { it.memberCount })
        assertEquals(listOf(3, 2), plan.sections.map { it.submitCount })
        assertEquals(listOf(1, 1), plan.sections.map { it.sharedCount })
        val renderedIds = plan.sharedNodes.map { it.id } +
            plan.sections.flatMap { section -> section.nodes.map { it.id } }
        assertEquals(listOf(3, 1, 2, 4), renderedIds)
    }

    @Test
    fun `shared section is independent of graph selection order`() {
        val graphA = graph(id = "A", nodeIds = setOf(1, 2, 3))
        val graphB = graph(id = "B", nodeIds = setOf(3, 4))
        val orderedNodes = listOf(node(1), node(2), node(3), node(4))

        val plan = planGraphSections(listOf(graphA, graphB), orderedNodes, setOf("B"))

        assertEquals(listOf("B", "A"), plan.sections.map { it.graph.id })
        assertEquals(listOf(3), plan.sharedNodes.map { it.id })
        assertEquals(listOf(4), plan.sections[0].nodes.map { it.id })
        assertEquals(listOf(1, 2), plan.sections[1].nodes.map { it.id })
    }

    @Test
    fun `nodes shared by two output graphs are claimed only once`() {
        val graphA = graph(id = "g1", nodeIds = setOf(1, 2, 3))
        val graphB = graph(id = "g2", nodeIds = setOf(3, 4))
        val orderedNodes = listOf(node(1), node(2), node(3), node(4))
        val claimed = mutableSetOf<Int>()

        val first = claimGraphNodesOnce(graphA, orderedNodes, claimed)
        val second = claimGraphNodesOnce(graphB, orderedNodes, claimed)

        assertEquals(listOf(1, 2, 3), first.map { it.id })
        assertEquals(listOf(4), second.map { it.id })
        assertEquals(listOf(1, 2, 3, 4), (first + second).map { it.id })
    }

    private fun graph(id: String, nodeIds: Set<Int>): WorkflowGraph = WorkflowGraph(
        id = id,
        title = id,
        nodeIds = nodeIds,
        outputNodeIds = emptySet(),
        enabled = true,
    )

    private fun node(id: Int): WorkflowNodeView = WorkflowNodeView(
        id = id,
        type = "KSampler",
        displayName = "KSampler",
        title = null,
        mode = 0,
        missing = false,
        reachable = true,
        fields = emptyList(),
    )
}
