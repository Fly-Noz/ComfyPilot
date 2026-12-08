package com.comfypilot.core.workflow

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

class DirectorTimelineTest {

    @Test
    fun `parses segments and key frame paths`() {
        val text = """
            {
              "totalFrames": 282,
              "frameRate": 24,
              "global": {"taskType": "fl2v — 首尾帧生视频"},
              "output": {"width": 1376, "height": 768},
              "segments": [
                {
                  "start": 0, "length": 124, "durationSec": 5,
                  "prompt": "第一段跑动",
                  "genImage": {"imageFile": "start.jpg"},
                  "endImage": {"imageFile": "end.jpg"},
                  "continuityFromPrev": false
                },
                {
                  "start": 124, "length": 158, "durationSec": 6,
                  "prompt": "第二段激光",
                  "genImage": {"imageFile": ""},
                  "endImage": {"imageFile": "end.jpg"},
                  "continuityFromPrev": true
                }
              ]
            }
        """.trimIndent()

        val timeline = assertNotNull(DirectorTimelineParser.parse(text, "fallback"))
        assertEquals("fl2v — 首尾帧生视频", timeline.taskType)
        assertEquals(1376, timeline.width)
        assertEquals(768, timeline.height)
        assertEquals(282, timeline.totalFrames)
        assertEquals(2, timeline.segments.size)

        val first = timeline.segments.first()
        assertEquals(0, first.startFrame)
        assertEquals(124, first.endFrame)
        assertEquals("第一段跑动", first.prompt)
        assertEquals("start.jpg", first.startImage)
        assertEquals("end.jpg", first.endImage)
        assertEquals(listOf("segments", "0", "genImage", "imageFile"), first.startImagePath)
        assertTrue(timeline.segments[1].continuityFromPrev)
        assertEquals(null, timeline.segments[1].startImage)
    }

    @Test
    fun `prompt edit updates segment keyframe and shot mirrors`() {
        val text = """
            {
              "segments": [
                {"id": "seg1", "prompt": "old segment"},
                {"id": "seg2", "prompt": "keep"}
              ],
              "keyframes": [
                {"id": "seg1", "prompt": "old keyframe"},
                {"id": "seg2", "prompt": "keep"}
              ],
              "shots": [
                {"id": "seg1", "prompt": "old shot"},
                {"id": "seg2", "prompt": "keep"}
              ]
            }
        """.trimIndent()
        val updated = assertNotNull(DirectorTimelineEditor.updatePrompt(text, 0, "seg1", "new prompt"))
        assertTrue(updated.contains("\"prompt\":\"new prompt\""))
        assertEquals(3, Regex("\"prompt\":\"new prompt\"").findAll(updated).count())
        assertTrue(updated.contains("\"prompt\":\"keep\""))
    }

    @Test
    fun `duration edit redistributes keyframes and total frames`() {
        val updated = assertNotNull(DirectorTimelineEditor.updateDuration(timelineJson, 0, "seg1", 10.0))
        val parsed = assertNotNull(DirectorTimelineParser.parse(updated, ""))
        assertEquals(10.0, parsed.segments[0].durationSec)
        assertEquals(240, parsed.segments[0].endFrame)
        assertEquals(240, parsed.segments[1].startFrame)
        assertEquals(398, parsed.totalFrames)

        val segments = jsonArray(updated, "segments")
        val keyframes = jsonArray(updated, "keyframes")
        assertEquals(240, segments[0].int("length"))
        assertEquals(240, keyframes.filter { it.string("id").startsWith("seg1_") }.sumOf { it.int("frameCount") ?: 0 })
        assertEquals(240.0 / 24, jsonArray(updated, "shots")[0].double("durationSec"))
    }

    @Test
    fun `delete and move keep mirrors and starts consistent`() {
        val moved = assertNotNull(DirectorTimelineEditor.moveSegment(timelineJson, 0, 1))
        val movedParsed = assertNotNull(DirectorTimelineParser.parse(moved, ""))
        assertEquals(listOf("seg2", "seg1"), movedParsed.segments.map { it.id })
        assertEquals(0, movedParsed.segments[0].startFrame)
        assertEquals(158, movedParsed.segments[1].startFrame)

        val deleted = assertNotNull(DirectorTimelineEditor.deleteSegment(timelineJson, 0))
        val deletedParsed = assertNotNull(DirectorTimelineParser.parse(deleted, ""))
        assertEquals(listOf("seg2"), deletedParsed.segments.map { it.id })
        assertEquals(0, deletedParsed.segments[0].startFrame)
        assertEquals(158, deletedParsed.totalFrames)
        assertEquals(1, jsonArray(deleted, "keyframes").size)
        assertEquals(1, jsonArray(deleted, "shots").size)
    }

    @Test
    fun `duplicate adds mirrored keyframes and shots`() {
        val updated = assertNotNull(DirectorTimelineEditor.duplicateSegment(timelineJson, 0))
        val parsed = assertNotNull(DirectorTimelineParser.parse(updated, ""))
        assertEquals(3, parsed.segments.size)
        assertTrue(parsed.segments[1].id.startsWith("cp_seg_"))
        assertEquals(5, jsonArray(updated, "keyframes").size)
        assertEquals(3, jsonArray(updated, "shots").size)
        assertEquals(282 + 124, parsed.totalFrames)
    }

    @Test
    fun `duration edit can preserve exact original frames`() {
        val exactSeconds = 124.0 / 24.0 + 1.0
        val updated = assertNotNull(DirectorTimelineEditor.updateDuration(timelineJson, 0, "seg1", exactSeconds))
        val parsed = assertNotNull(DirectorTimelineParser.parse(updated, ""))
        assertEquals(148, parsed.segments[0].endFrame)
        assertEquals(306, parsed.totalFrames)
    }

    @Test
    fun `blank segment clears images prompt and mirrors`() {
        val updated = assertNotNull(DirectorTimelineEditor.addBlankSegment(timelineJson, 0))
        val parsed = assertNotNull(DirectorTimelineParser.parse(updated, ""))
        assertEquals(3, parsed.segments.size)
        val blank = parsed.segments[1]
        assertTrue(blank.id.startsWith("cp_seg_"))
        assertEquals("", blank.prompt)
        assertEquals(null, blank.startImage)
        assertEquals(null, blank.endImage)
        assertEquals(402, parsed.totalFrames)
        assertEquals(5, jsonArray(updated, "keyframes").size)
        assertEquals(3, jsonArray(updated, "shots").size)
    }

    @Test
    fun `run selection follows segment ids across reorder`() {
        val withSelection = timelineJson.replace(
            "\"frameRate\": 24,",
            "\"frameRate\": 24,\n          \"runSelectEnabled\": true,\n          \"runSelection\": [0],",
        )
        val moved = assertNotNull(DirectorTimelineEditor.moveSegment(withSelection, 0, 1))
        assertEquals(listOf(1), jsonRoot(moved)["runSelection"].let { selection ->
            (selection as kotlinx.serialization.json.JsonArray).map { (it as kotlinx.serialization.json.JsonPrimitive).content.toInt() }
        })
        val deleted = assertNotNull(DirectorTimelineEditor.deleteSegment(withSelection, 0))
        assertEquals(false, jsonRoot(deleted)["runSelectEnabled"]?.let {
            (it as kotlinx.serialization.json.JsonPrimitive).content.toBoolean()
        })
        assertEquals(
            emptyList<Int>(),
            (jsonRoot(deleted)["runSelection"] as kotlinx.serialization.json.JsonArray)
                .map { (it as kotlinx.serialization.json.JsonPrimitive).content.toInt() },
        )
    }

    @Test
    fun `normalization updates root duration and nested batch totals`() {
        val withBatch = timelineJson.replace(
            "\"frameRate\": 24,",
            "\"frameRate\": 24,\n          \"batchWorkspaces\": {\"r2v\": " +
                "{\"frameRate\": 24, \"segments\": [{\"id\":\"x\",\"length\":124,\"frameCount\":124}], " +
                "\"keyframes\": [], \"shots\": []}},",
        )
        val updated = assertNotNull(DirectorTimelineEditor.updateDuration(withBatch, 0, "seg1", 10.0))
        assertEquals(398.0 / 24, jsonRoot(updated).double("durationSec")!!, 0.0001)
        val batch = jsonRoot(updated)["batchWorkspaces"] as kotlinx.serialization.json.JsonObject
        val r2v = batch["r2v"] as kotlinx.serialization.json.JsonObject
        assertEquals(124, r2v.int("totalFrames"))
        assertEquals(124.0 / 24, r2v.double("durationSec")!!, 0.0001)
    }

    private fun jsonRoot(text: String): kotlinx.serialization.json.JsonObject =
        kotlinx.serialization.json.Json.parseToJsonElement(text) as kotlinx.serialization.json.JsonObject

    private fun jsonArray(text: String, key: String): List<kotlinx.serialization.json.JsonObject> {
        val root = kotlinx.serialization.json.Json.parseToJsonElement(text) as kotlinx.serialization.json.JsonObject
        return (root[key] as kotlinx.serialization.json.JsonArray)
            .map { it as kotlinx.serialization.json.JsonObject }
    }

    private fun kotlinx.serialization.json.JsonObject.int(key: String): Int? =
        (this[key] as? kotlinx.serialization.json.JsonPrimitive)?.content?.toIntOrNull()

    private fun kotlinx.serialization.json.JsonObject.double(key: String): Double? =
        (this[key] as? kotlinx.serialization.json.JsonPrimitive)?.content?.toDoubleOrNull()

    private fun kotlinx.serialization.json.JsonObject.string(key: String): String =
        (this[key] as? kotlinx.serialization.json.JsonPrimitive)?.content.orEmpty()

    private val timelineJson = """
        {
          "frameRate": 24,
          "totalFrames": 282,
          "segments": [
            {"id":"seg1","start":0,"length":124,"frameCount":124,"durationSec":5,"prompt":"one"},
            {"id":"seg2","start":124,"length":158,"frameCount":158,"durationSec":6,"prompt":"two"}
          ],
          "keyframes": [
            {"id":"seg1_s","start":0,"length":62,"frameCount":62,"durationSec":5},
            {"id":"seg1_e","start":62,"length":62,"frameCount":62,"durationSec":5},
            {"id":"seg2","start":124,"length":158,"frameCount":158,"durationSec":6}
          ],
          "shots": [
            {"id":"seg1","durationSec":5},
            {"id":"seg2","durationSec":6}
          ]
        }
    """.trimIndent()

    @Test
    fun `invalid or empty timeline is ignored`() {
        assertEquals(null, DirectorTimelineParser.parse("not json", ""))
        assertEquals(null, DirectorTimelineParser.parse("""{"segments":[]}""", ""))
    }
}
