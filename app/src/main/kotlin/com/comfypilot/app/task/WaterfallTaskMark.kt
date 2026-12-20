package com.comfypilot.app.task

import com.comfypilot.core.task.PromptTask

/**
 * 瀑布流会话的任务标记。
 *
 * 瀑布流页面连续提交的任务只在内存里活着：它们的 [PromptTask.workflowPath]
 * 带上这个前缀，于是三件事一次解决——
 *
 * 1. 不落库：`WaterfallFilteringTaskStore` 看到前缀就跳过，`tasks.json` 不会被几十张图冲掉；
 * 2. 不串页面：工作流详情页的预览区按 `workflowPath == document.path` 过滤，带前缀的任务自然进不去；
 * 3. 不打扰：完成通知按同一前缀静音。
 *
 * 前缀同时保留了原工作流路径，排查时能看出这批图来自哪个工作流。
 */
const val WATERFALL_TASK_PREFIX = "waterfall::"

fun waterfallPathOf(workflowPath: String, batchId: String? = null): String =
    if (batchId.isNullOrBlank()) WATERFALL_TASK_PREFIX + workflowPath
    else "$WATERFALL_TASK_PREFIX$batchId::$workflowPath"

fun waterfallSourcePath(workflowPath: String?): String? {
    val body = workflowPath?.takeIf { it.startsWith(WATERFALL_TASK_PREFIX) }
        ?.removePrefix(WATERFALL_TASK_PREFIX) ?: return null
    val separator = body.indexOf("::")
    return if (separator >= 0) body.substring(separator + 2) else body
}

fun waterfallMatches(taskPath: String?, workflowPath: String): Boolean =
    waterfallSourcePath(taskPath) == workflowPath

fun isWaterfallPath(workflowPath: String?): Boolean =
    workflowPath?.startsWith(WATERFALL_TASK_PREFIX) == true

fun isWaterfallTask(task: PromptTask): Boolean = isWaterfallPath(task.workflowPath)
