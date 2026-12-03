package com.comfypilot.core.workflow

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

/** Director 节点的分镜摘要；不是提交模型，只用于专用 UI。 */
data class DirectorSegmentView(
    val index: Int,
    val id: String,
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
                id = segment.string("id").orEmpty(),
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

/**
 * Director 的 segments、keyframes、shots 常保存同一段提示词的副本。
 * 只改 segments 时服务端仍会优先读 keyframes/shots，所以保存提示词必须同步镜像。
 */
object DirectorTimelineEditor {
    private val json = Json {
        ignoreUnknownKeys = true
        isLenient = false
        allowSpecialFloatingPointValues = false
    }

    fun updatePrompt(
        text: String,
        segmentIndex: Int,
        segmentId: String,
        prompt: String,
    ): String? {
        if (text.isEmpty() || text.length > 256 * 1024 || segmentIndex < 0) return null
        val root = runCatching { json.parseToJsonElement(text) as? JsonObject }.getOrNull() ?: return null
        val segments = root["segments"] as? JsonArray ?: return null
        if (segmentIndex !in segments.indices) return null
        val segment = segments[segmentIndex] as? JsonObject ?: return null
        val targetId = segmentId.ifBlank { segment.string("id").orEmpty() }

        var changed = root
        changed = changed.withArrayItem(
            container = "segments",
            index = segmentIndex,
            id = targetId,
            patch = { obj -> JsonObject(obj + ("prompt" to JsonPrimitive(prompt))) },
        )
        for (container in listOf("keyframes", "shots")) {
            changed = changed.withArrayItem(
                container = container,
                index = segmentIndex,
                id = targetId,
                patch = { obj -> JsonObject(obj + ("prompt" to JsonPrimitive(prompt))) },
            )
        }
        return changed.toString()
    }

    private fun JsonObject.withArrayItem(
        container: String,
        index: Int,
        id: String,
        patch: (JsonObject) -> JsonObject,
    ): JsonObject {
        val array = this[container] as? JsonArray ?: return this
        var matched = false
        val updated = array.mapIndexed { itemIndex, element ->
            val item = element as? JsonObject ?: return@mapIndexed element
            val itemId = item.string("id").orEmpty()
            val match = if (id.isNotEmpty() && itemId.isNotEmpty()) {
                itemId == id
            } else {
                itemIndex == index
            }
            if (match) {
                matched = true
                patch(item)
            } else {
                item
            }
        }
        return if (matched) JsonObject(this + (container to JsonArray(updated))) else this
    }

    private fun JsonObject.string(key: String): String? =
        (this[key] as? JsonPrimitive)?.contentOrNull
}
