package com.comfypilot.app.task

import com.comfypilot.core.task.PromptTask
import com.comfypilot.core.task.TaskId
import com.comfypilot.core.task.TaskStore

/**
 * 给真正的任务存储套一层：瀑布流任务只留在内存里。
 *
 * 瀑布流会连续提交几十次，每次都产生一条 [PromptTask]。真落盘有两个后果：
 * `tasks.json` 的恢复上限是 50 条，会把用户原来的任务历史顶掉；而且冷启动后
 * 这些图会被重新对账一遍，白跑流量。这里直接把它们挡在存储外。
 */
class WaterfallFilteringTaskStore(private val inner: TaskStore) : TaskStore {

    override suspend fun load(): List<PromptTask> = inner.load().filterNot { isWaterfallTask(it) }

    override suspend fun save(task: PromptTask) {
        if (isWaterfallTask(task)) return
        inner.save(task)
    }

    override suspend fun remove(id: TaskId) {
        // 瀑布流任务不在库里，删它也不该触碰真实记录；其余照常。
        inner.remove(id)
    }
}
