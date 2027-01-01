package com.comfypilot.app.ui

import com.comfypilot.core.workflow.WorkflowGraph
import com.comfypilot.core.workflow.WorkflowNodeView
import org.junit.Assert.assertEquals
import org.junit.Test

class GraphMembershipTest {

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
