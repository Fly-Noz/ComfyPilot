package com.comfypilot.core.workflow

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * 某些自定义节点把图片路径塞在一个很长的 STRING JSON 里（例如 MiniMax H3 Director
 * 的 timeline_data）。这里只做受限的字符串叶子识别，不把任意 JSON 当成图片列表。
 *
 * 识别规则刻意保守：
 * - 只认 `imageFile` 这个明确的图片字段；
 * - 只处理字符串值；
 * - 限制 JSON 大小、深度和图片数量；
 * - 任何解析失败都返回 null，由调用方保留原始文本。
 */
data class NestedImageRef(
    val path: List<String>,
    val label: String,
    val value: String,
)

object NestedJsonImages {
    const val MAX_CHARS = 256 * 1024
    const val MAX_DEPTH = 16
    const val MAX_IMAGES = 64

    private val json = Json {
        ignoreUnknownKeys = true
        isLenient = false
        allowSpecialFloatingPointValues = false
    }

    fun extract(text: String): List<NestedImageRef>? {
        if (text.length == 0 || text.length > MAX_CHARS) return null
        val root = runCatching { json.parseToJsonElement(text) }.getOrNull() ?: return null
        if (root !is JsonObject && root !is JsonArray) return null
        val out = mutableListOf<NestedImageRef>()
        walk(root, emptyList(), 0, out)
        return out.takeIf { it.isNotEmpty() }
    }

    /**
     * 只修改目标路径并重新序列化。路径不存在、类型不符或 JSON 不可解析时返回 null。
     * 调用方应保留原值，不要用空字符串覆盖整段配置。
     */
    fun replace(text: String, path: List<String>, replacement: String): String? {
        if (text.length == 0 || text.length > MAX_CHARS || path.isEmpty()) return null
        val root = runCatching { json.parseToJsonElement(text) }.getOrNull() ?: return null
        return replaceAt(root, path, 0, replacement)?.toString()
    }

    private fun walk(
        element: JsonElement,
        path: List<String>,
        depth: Int,
        out: MutableList<NestedImageRef>,
    ) {
        if (depth > MAX_DEPTH || out.size >= MAX_IMAGES) return
        when (element) {
            is JsonObject -> {
                for ((key, child) in element) {
                    val childPath = path + key
                    if (key == "imageFile" && child is JsonPrimitive && child.isString) {
                        val value = child.content.trim()
                        val parentKey = path.lastOrNull()
                        val segmentImage = path.contains("segments") &&
                            (parentKey == "genImage" || parentKey == "endImage")
                        if (value.isNotEmpty() || segmentImage) {
                            out += NestedImageRef(
                                path = childPath,
                                label = imageLabel(path),
                                value = value,
                            )
                        }
                    }
                    walk(child, childPath, depth + 1, out)
                }
            }

            is JsonArray -> {
                element.forEachIndexed { index, child ->
                    walk(child, path + index.toString(), depth + 1, out)
                }
            }

            else -> Unit
        }
    }

    private fun replaceAt(
        element: JsonElement,
        path: List<String>,
        index: Int,
        replacement: String,
    ): JsonElement? {
        val key = path[index]
        val last = index == path.lastIndex
        return when (element) {
            is JsonObject -> {
                if (!element.containsKey(key)) return null
                if (last) {
                    JsonObject(element + (key to JsonPrimitive(replacement)))
                } else {
                    val child = replaceAt(element[key] ?: return null, path, index + 1, replacement)
                        ?: return null
                    JsonObject(element + (key to child))
                }
            }

            is JsonArray -> {
                val childIndex = key.toIntOrNull() ?: return null
                if (childIndex !in element.indices) return null
                if (last) {
                    JsonArray(element.mapIndexed { i, item ->
                        if (i == childIndex) JsonPrimitive(replacement) else item
                    })
                } else {
                    val child = replaceAt(element[childIndex], path, index + 1, replacement)
                        ?: return null
                    JsonArray(element.mapIndexed { i, item -> if (i == childIndex) child else item })
                }
            }

            else -> null
        }
    }

    private fun imageLabel(parentPath: List<String>): String {
        val key = parentPath.lastOrNull().orEmpty()
        val index = parentPath.indexOfLast { it.toIntOrNull() != null }
        val number = if (index >= 0) parentPath[index].toIntOrNull() ?: 0 else -1
        val suffix = if (number >= 0) " ${number + 1}" else ""
        val workspaceIndex = parentPath.indexOf("batchWorkspaces")
        val workspace = parentPath.getOrNull(workspaceIndex + 1)
            ?.takeIf { workspaceIndex >= 0 }
            ?.uppercase()
        val prefix = workspace?.let { "$it · " }.orEmpty()
        val kind = when {
            parentPath.contains("global") -> "全局首帧"
            key == "endImage" -> "尾帧"
            key == "genImage" || key == "startImage" -> "首帧"
            parentPath.contains("keyframes") -> "关键帧"
            parentPath.contains("shots") -> "镜头"
            parentPath.contains("refs") -> "参考图"
            else -> "图片"
        }
        return prefix + kind + suffix
    }
}
