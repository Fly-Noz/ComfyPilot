package com.comfypilot.core.workflow

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class NestedJsonImagesTest {

    private val raw = """
        {
          "segments": [
            {
              "prompt": "第一段",
              "genImage": {"imageFile": "start.jpg", "width": 1},
              "endImage": {"imageFile": "end.jpg"}
            }
          ],
          "refs": [{"imageFile": "ref.jpg"}],
          "global": {"genImage": {"imageFile": ""}}
        }
    """.trimIndent()

    @Test
    fun `extracts imageFile leaves only`() {
        val refs = NestedJsonImages.extract(raw) ?: error("应当能解析")
        assertEquals(listOf("start.jpg", "end.jpg", "ref.jpg"), refs.map { it.value })
        assertEquals(
            listOf("segments", "0", "genImage", "imageFile"),
            refs.first().path,
        )
        assertTrue(refs.none { it.value.isEmpty() })
    }

    @Test
    fun `replace changes only the target path`() {
        val path = listOf("segments", "0", "endImage", "imageFile")
        val updated = NestedJsonImages.replace(raw, path, "new-end.jpg") ?: error("应当能替换")
        assertTrue(updated.contains("\"new-end.jpg\""))
        assertTrue(updated.contains("\"start.jpg\""))
        assertTrue(updated.contains("\"ref.jpg\""))
        assertFalse(updated.contains("\"end.jpg\""))
    }

    @Test
    fun `invalid json and missing paths fall back`() {
        assertNull(NestedJsonImages.extract("not json"))
        assertNull(NestedJsonImages.replace(raw, listOf("segments", "9", "imageFile"), "x.jpg"))
        assertNull(NestedJsonImages.replace(raw, emptyList(), "x.jpg"))
    }
}
