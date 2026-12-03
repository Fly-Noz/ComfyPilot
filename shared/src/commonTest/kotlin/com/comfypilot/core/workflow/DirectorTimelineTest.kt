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
    fun `invalid or empty timeline is ignored`() {
        assertEquals(null, DirectorTimelineParser.parse("not json", ""))
        assertEquals(null, DirectorTimelineParser.parse("""{"segments":[]}""", ""))
    }
}
