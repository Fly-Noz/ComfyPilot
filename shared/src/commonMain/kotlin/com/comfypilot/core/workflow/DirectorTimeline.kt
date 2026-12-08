package com.comfypilot.core.workflow

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlin.math.roundToInt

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
        val root = parse(text) ?: return null
        val segments = root.objArray("segments")
        if (segmentIndex !in segments.indices) return null
        val segment = segments[segmentIndex]
        val targetId = segmentId.ifBlank { segment.string("id").orEmpty() }
        var changed = root.withArrayItem("segments", segmentIndex, targetId) {
            JsonObject(it + ("prompt" to JsonPrimitive(prompt)))
        }
        for (container in listOf("keyframes", "shots")) {
            changed = changed.withArrayItem(container, segmentIndex, targetId) {
                JsonObject(it + ("prompt" to JsonPrimitive(prompt)))
            }
        }
        return changed.toString()
    }

    fun updateDuration(
        text: String,
        segmentIndex: Int,
        segmentId: String,
        seconds: Double,
    ): String? {
        if (seconds <= 0.0) return null
        val root = parse(text) ?: return null
        val segments = root.objArray("segments")
        if (segmentIndex !in segments.indices) return null
        val fps = root.double("frameRate") ?: 24.0
        val length = (seconds * fps).roundToInt().coerceAtLeast(1)
        val segment = segments[segmentIndex].with("length", length)
            .with("frameCount", length)
            .with("durationSec", length / fps.coerceAtLeast(1.0))
        val changed = root.withArray("segments", segments.replaceAt(segmentIndex, segment))
        return normalize(changed).toString()
    }

    fun deleteSegment(text: String, segmentIndex: Int): String? {
        val root = parse(text) ?: return null
        val segments = root.objArray("segments")
        if (segmentIndex !in segments.indices) return null
        val selected = selectedSegmentIds(root)
        val changed = root.withArray("segments", segments.filterIndexed { index, _ -> index != segmentIndex })
        return syncRunSelection(normalize(changed), selected).toString()
    }

    fun moveSegment(text: String, segmentIndex: Int, delta: Int): String? {
        val root = parse(text) ?: return null
        val selected = selectedSegmentIds(root)
        val segments = root.objArray("segments").toMutableList()
        val target = segmentIndex + delta
        if (segmentIndex !in segments.indices || target !in segments.indices) return null
        val item = segments.removeAt(segmentIndex)
        segments.add(target, item)
        return syncRunSelection(normalize(root.withArray("segments", segments)), selected).toString()
    }

    fun duplicateSegment(text: String, segmentIndex: Int): String? {
        val root = parse(text) ?: return null
        val selected = selectedSegmentIds(root)
        val segments = root.objArray("segments")
        if (segmentIndex !in segments.indices) return null
        val base = segments[segmentIndex]
        val baseId = base.string("id").orEmpty()
        val newId = newSegmentId(segments)
        val copy = base.with("id", newId)
        val nextSegments = segments.toMutableList().apply { add(segmentIndex + 1, copy) }

        val keyframes = root.objArray("keyframes").toMutableList()
        val baseKeyframes = keyframes.filter { matches(baseId, it.string("id").orEmpty()) }
        baseKeyframes.forEach { keyframe ->
            val oldId = keyframe.string("id").orEmpty()
            val suffix = if (baseId.isNotEmpty() && oldId.startsWith(baseId)) oldId.removePrefix(baseId) else ""
            keyframes.add(keyframe.with("id", newId + suffix))
        }
        val shots = root.objArray("shots").toMutableList()
        shots.filter { matches(baseId, it.string("id").orEmpty()) }.forEach {
            shots.add(it.with("id", newId))
        }

        var changed = root.withArray("segments", nextSegments)
        if (root.containsKey("keyframes")) changed = changed.withArray("keyframes", keyframes)
        if (root.containsKey("shots")) changed = changed.withArray("shots", shots)
        return syncRunSelection(normalize(changed), selected).toString()
    }

    fun addBlankSegment(text: String, segmentIndex: Int): String? {
        val root = parse(text) ?: return null
        val selected = selectedSegmentIds(root)
        val segments = root.objArray("segments")
        val baseIndex = segmentIndex.coerceIn(0, (segments.size - 1).coerceAtLeast(0))
        val base = segments.getOrNull(baseIndex) ?: return null
        val fps = (root.double("frameRate") ?: 24.0).coerceAtLeast(1.0)
        val baseId = base.string("id").orEmpty()
        val newId = newSegmentId(segments)
        val length = (5.0 * fps).roundToInt().coerceAtLeast(1)
        val copy = base
            .with("id", newId)
            .with("start", 0)
            .with("length", length)
            .with("frameCount", length)
            .with("durationSec", length / fps)
            .with("prompt", "")
            .with("endImage", JsonObject(mapOf("imageFile" to JsonPrimitive(""))))
            .with("genImage", JsonObject(mapOf("imageFile" to JsonPrimitive(""))))
            .with("refs", JsonArray(emptyList()))
            .with("refAudios", JsonArray(emptyList()))
            .with("refVideos", JsonArray(emptyList()))
        val nextSegments = segments.toMutableList().apply { add(baseIndex + 1, copy) }

        val keyframes = root.objArray("keyframes").toMutableList()
        keyframes.filter { matches(baseId, it.string("id").orEmpty()) }.forEach { keyframe ->
            val oldId = keyframe.string("id").orEmpty()
            val suffix = if (baseId.isNotEmpty() && oldId.startsWith(baseId)) oldId.removePrefix(baseId) else ""
            keyframes.add(
                keyframe.with("id", newId + suffix)
                    .with("imageFile", "")
                    .with("width", 0)
                    .with("height", 0)
                    .with("prompt", ""),
            )
        }
        val shots = root.objArray("shots").toMutableList()
        shots.filter { matches(baseId, it.string("id").orEmpty()) }.forEach {
            shots.add(
                it.with("id", newId)
                    .with("prompt", "")
                    .with("startImage", JsonNull)
                    .with("endImage", JsonNull),
            )
        }

        var changed = root.withArray("segments", nextSegments)
        if (root.containsKey("keyframes")) changed = changed.withArray("keyframes", keyframes)
        if (root.containsKey("shots")) changed = changed.withArray("shots", shots)
        return syncRunSelection(normalize(changed), selected).toString()
    }

    private fun normalize(root: JsonObject): JsonObject {
        val fps = (root.double("frameRate") ?: 24.0).coerceAtLeast(1.0)
        val segments = root.objArray("segments")
        val keyframes = root.objArray("keyframes")
        val shots = root.objArray("shots")
        val usedKeyframes = mutableSetOf<Int>()
        val usedShots = mutableSetOf<Int>()
        var cursor = 0
        val nextSegments = mutableListOf<JsonObject>()
        val nextKeyframes = mutableListOf<JsonObject>()
        val nextShots = mutableListOf<JsonObject>()

        segments.forEach { segment ->
            val length = (segment.int("length") ?: segment.int("frameCount")
                ?: ((segment.double("durationSec") ?: 0.0) * fps).roundToInt())
                .coerceAtLeast(1)
            val id = segment.string("id").orEmpty()
            nextSegments += segment.with("start", cursor)
                .with("length", length)
                .with("frameCount", length)
                .with("durationSec", length / fps)

            val group = keyframes.mapIndexedNotNull { index, item ->
                if (index in usedKeyframes || !matches(id, item.string("id").orEmpty())) null
                else index to item
            }
            val totalWeight = group.sumOf { (_, item) ->
                (item.int("frameCount") ?: item.int("length") ?: 1).coerceAtLeast(1)
            }.coerceAtLeast(1)
            var usedFrames = 0
            group.forEachIndexed { groupIndex, (sourceIndex, item) ->
                usedKeyframes += sourceIndex
                val remaining = (length - usedFrames).coerceAtLeast(1)
                val frames = if (groupIndex == group.lastIndex) remaining else {
                    val weight = (item.int("frameCount") ?: item.int("length") ?: 1).coerceAtLeast(1)
                    ((length.toDouble() * weight / totalWeight).roundToInt()).coerceIn(1, remaining)
                }
                nextKeyframes += item.with("start", cursor + usedFrames)
                    .with("length", frames)
                    .with("frameCount", frames)
                    .with("durationSec", frames / fps)
                usedFrames += frames
            }

            val shotGroup = shots.mapIndexedNotNull { index, item ->
                if (index in usedShots || !matches(id, item.string("id").orEmpty())) null
                else index to item
            }
            shotGroup.forEach { (sourceIndex, shot) ->
                usedShots += sourceIndex
                var next = shot.with("durationSec", length / fps)
                if (shot.containsKey("start")) next = next.with("start", cursor)
                if (shot.containsKey("length")) next = next.with("length", length)
                if (shot.containsKey("frameCount")) next = next.with("frameCount", length)
                nextShots += next
            }
            cursor += length
        }

        var changed = root.withArray("segments", nextSegments)
        if (root.containsKey("keyframes")) changed = changed.withArray("keyframes", nextKeyframes)
        if (root.containsKey("shots")) changed = changed.withArray("shots", nextShots)
        changed = changed.with("totalFrames", cursor)
            .with("durationSec", cursor / fps)
        val batch = changed["batchWorkspaces"] as? JsonObject
        if (batch != null) {
            changed = changed.with(
                "batchWorkspaces",
                JsonObject(batch.mapValues { (_, value) ->
                    (value as? JsonObject)?.let { normalize(it) } ?: value
                }),
            )
        }
        return changed
    }

    private fun selectedSegmentIds(root: JsonObject): List<String> {
        if (root["runSelectEnabled"] != JsonPrimitive(true)) return emptyList()
        val segments = root.objArray("segments")
        val selection = root["runSelection"] as? JsonArray ?: return emptyList()
        return selection.mapNotNull { element ->
            val index = (element as? JsonPrimitive)?.contentOrNull?.toIntOrNull() ?: return@mapNotNull null
            segments.getOrNull(index)?.string("id")
        }
    }

    private fun syncRunSelection(root: JsonObject, selectedIds: List<String>): JsonObject {
        if (root["runSelectEnabled"] != JsonPrimitive(true)) return root
        val segments = root.objArray("segments")
        val indexById = segments.mapIndexedNotNull { index, segment ->
            segment.string("id")?.let { it to index }
        }.toMap()
        val selection = selectedIds.mapNotNull { indexById[it] }.sorted()
        val array = JsonArray(selection.map { JsonPrimitive(it) })
        val next = JsonObject(root + ("runSelection" to array))
        // 插件把“开启选择运行但列表为空”当成错误；删掉最后一个选中分镜时退回全量运行。
        return if (selection.isEmpty()) next.with("runSelectEnabled", false) else next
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
                matches(id, itemId)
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

    private fun matches(segmentId: String, itemId: String): Boolean {
        if (segmentId.isEmpty() || itemId.isEmpty()) return false
        return itemId == segmentId || itemId.startsWith("${segmentId}_")
    }

    private fun newSegmentId(segments: List<JsonObject>): String {
        val ids = segments.mapNotNull { it.string("id") }.toSet()
        var index = segments.size + 1
        while (ids.contains("cp_seg_$index")) index++
        return "cp_seg_$index"
    }

    private fun List<JsonObject>.replaceAt(index: Int, value: JsonObject): List<JsonObject> =
        mapIndexed { i, item -> if (i == index) value else item }

    private fun JsonObject.objArray(key: String): List<JsonObject> =
        (this[key] as? JsonArray)?.mapNotNull { it as? JsonObject } ?: emptyList()

    private fun JsonObject.withArray(key: String, values: List<JsonObject>): JsonObject =
        JsonObject(this + (key to JsonArray(values)))

    private fun JsonObject.with(key: String, value: JsonElement): JsonObject =
        JsonObject(this + (key to value))

    private fun JsonObject.with(key: String, value: String): JsonObject =
        with(key, JsonPrimitive(value))

    private fun JsonObject.with(key: String, value: Int): JsonObject =
        with(key, JsonPrimitive(value))

    private fun JsonObject.with(key: String, value: Double): JsonObject =
        with(key, JsonPrimitive(value))

    private fun JsonObject.with(key: String, value: Boolean): JsonObject =
        with(key, JsonPrimitive(value))

    private fun parse(text: String): JsonObject? {
        if (text.isEmpty() || text.length > 256 * 1024) return null
        return runCatching { json.parseToJsonElement(text) as? JsonObject }.getOrNull()
    }

    private fun JsonObject.string(key: String): String? =
        (this[key] as? JsonPrimitive)?.contentOrNull

    private fun JsonObject.int(key: String): Int? =
        (this[key] as? JsonPrimitive)?.contentOrNull?.toIntOrNull()

    private fun JsonObject.double(key: String): Double? =
        (this[key] as? JsonPrimitive)?.contentOrNull?.toDoubleOrNull()
}
