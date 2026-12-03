package com.comfypilot.core.workflow

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

/** Director 节点的分镜摘要；不是提交模型，只用于专用 UI。 */
data class DirectorSegmentView(
    val index: Int,
    val startFrame: Int,
    val endFrame: Int,
    val durationSec: Double,
    val prompt: String,
    val startImage: String?,
    val endImage: String?,
    val startImagePath: List<String>,
    val endImagePath: List<String>,
    val promptPath: List<String>,
    val continuityFromPrev: Boolean,
)

data class DirectorTimelineView(
    val taskType: String,
    val width: Int,
    val height: Int,
    val totalFrames: Int,
    val frameRate: Double,
    val segments: List<DirectorSegmentView>,
)

object DirectorTimelineParser {
    private const val MAX_CHARS = 256 * 1024
    private const val MAX_SEGMENTS = 32

    private val json = Json {
        ignoreUnknownKeys = true
        isLenient = false
        allowSpecialFloatingPointValues = false
    }

    fun parse(text: String, fallbackTaskType: String): DirectorTimelineView? {
        if (text.length == 0 || text.length > MAX_CHARS) return null
        val root = runCatching { json.parseToJsonElement(text) as? JsonObject }.getOrNull() ?: return null
        val output = root["output"] as? JsonObject
        val segmentsJson = root["segments"] as? JsonArray ?: return null
        val segments = segmentsJson.mapIndexedNotNull { index, element ->
            val segment = element as? JsonObject ?: return@mapIndexedNotNull null
            val start = segment.int("start") ?: 0
            val length = segment.int("length") ?: segment.int("frameCount") ?: 0
            val genImage = segment["genImage"] as? JsonObject
            val endImage = segment["endImage"] as? JsonObject
            val startImage = genImage?.string("imageFile")?.takeIf { it.isNotBlank() }
            val tailImage = endImage?.string("imageFile")?.takeIf { it.isNotBlank() }
            DirectorSegmentView(
                index = index,
                startFrame = start,
                endFrame = start + length,
                durationSec = segment.double("durationSec") ?: (length / 24.0),
                prompt = segment.string("prompt").orEmpty().trim(),
                startImage = startImage,
                endImage = tailImage,
                startImagePath = listOf("segments", index.toString(), "genImage", "imageFile"),
                endImagePath = listOf("segments", index.toString(), "endImage", "imageFile"),
                promptPath = listOf("segments", index.toString(), "prompt"),
                continuityFromPrev = segment["continuityFromPrev"] == JsonPrimitive(true),
            )
        }.take(MAX_SEGMENTS)
        if (segments.isEmpty()) return null
        val global = root["global"] as? JsonObject
        return DirectorTimelineView(
            taskType = global?.string("taskType")?.takeIf { it.isNotBlank() } ?: fallbackTaskType,
            width = output?.int("width") ?: root.int("width") ?: 0,
            height = output?.int("height") ?: root.int("height") ?: 0,
            totalFrames = root.int("totalFrames") ?: segments.last().endFrame,
            frameRate = root.double("frameRate") ?: 24.0,
            segments = segments,
        )
    }

    private fun JsonObject.string(key: String): String? =
        (this[key] as? JsonPrimitive)?.contentOrNull

    private fun JsonObject.int(key: String): Int? =
        (this[key] as? JsonPrimitive)?.contentOrNull?.toIntOrNull()

    private fun JsonObject.double(key: String): Double? =
        (this[key] as? JsonPrimitive)?.contentOrNull?.toDoubleOrNull()
}
