package com.comfypilot.core.workflow

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

class NestedImageFieldsTest {

    @Test
    fun `a long string widget exposes nested image upload fields`() {
        val raw = """
            {
              "nodes": [
                {
                  "id": 12,
                  "type": "MiniMaxH3Director",
                  "mode": 0,
                  "inputs": [
                    {"name": "timeline_data", "type": "STRING", "widget": {"name": "timeline_data"}}
                  ],
                  "widgets_values_named": {
                    "timeline_data": "{\"segments\":[{\"genImage\":{\"imageFile\":\"start.jpg\"},\"endImage\":{\"imageFile\":\"end.jpg\"}}],\"refs\":[{\"imageFile\":\"ref.jpg\"}]}"
                  }
                }
              ],
              "links": []
            }
        """.trimIndent()
        val parsed = WorkflowCodec.parseDocument(raw) as WorkflowCodec.Parsed.Ok
        val document = WorkflowDocument(
            path = "director.json",
            name = "director",
            raw = raw,
            format = parsed.format,
            nodeClasses = parsed.nodeClasses,
        )
        val definition = NodeDefinition(
            className = "MiniMaxH3Director",
            inputs = listOf(
                NodeInputDef(
                    name = "timeline_data",
                    type = "STRING",
                    isWidget = true,
                    required = true,
                ),
            ),
            isOutputNode = true,
        )

        val view = WorkflowFields.build(document, mapOf("MiniMaxH3Director" to definition))
        val images = view.nodes.single().fields.filter { it.uploadKind == "image" }

        assertEquals(3, images.size)
        assertEquals(listOf("start.jpg", "end.jpg", "ref.jpg"), images.map { it.value.toString().trim('"') })
        assertTrue(images.all { it.nestedParentInput == "timeline_data" })
        assertEquals(
            listOf("segments", "0", "genImage", "imageFile"),
            images.first().nestedPath,
        )
        assertNotNull(images.first().nestedParentValue)
    }
}
