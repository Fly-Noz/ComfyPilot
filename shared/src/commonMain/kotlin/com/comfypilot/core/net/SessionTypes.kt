package com.comfypilot.core.net

import com.comfypilot.core.api.ApiCall
import com.comfypilot.core.task.PromptTask
import com.comfypilot.core.task.TaskId

sealed interface SessionInput {
    data class Start(val nowMs: Long) : SessionInput

    data class Stop(val nowMs: Long, val reason: String = "用户停止") : SessionInput

    data class NetworkChanged(val network: NetworkInfo, val nowMs: Long) : SessionInput

    data class SocketOpened(val lease: ConnectionLease, val nowMs: Long) : SessionInput

    data class SocketText(val lease: ConnectionLease, val text: String, val nowMs: Long) : SessionInput

    /** ComfyUI 的二进制采样预览帧。 */
    data class SocketBinary(val lease: ConnectionLease, val bytes: ByteArray, val nowMs: Long) : SessionInput

    data class SocketClosed(
        val lease: ConnectionLease,
        val code: Int,
        val reason: String,
        val nowMs: Long,
    ) : SessionInput

    data class SocketFailed(
        val lease: ConnectionLease,
        val message: String,
        val nowMs: Long,
    ) : SessionInput

    data class HttpResult(
        val lease: ConnectionLease,
        val tag: RequestTag,
        val outcome: HttpOutcome,
        val nowMs: Long,
    ) : SessionInput

    data class SubmitRequested(
        val workflowJson: String,
        val nowMs: Long,
        val workflowName: String? = null,
        val workflowPath: String? = null,
    ) : SessionInput

    data class CancelRequested(val promptId: String, val nowMs: Long) : SessionInput

    /** 拉取服务器上的工作流列表（`/userdata?dir=workflows`）。 */
    data object WorkflowCatalogRequested : SessionInput

    /** 打开某个工作流文件；原文与节点定义都从服务器现取。 */
    data class WorkflowOpenRequested(val path: String) : SessionInput

    /** 用户点「确定」：接受后台发现的新版本，保留本地修改。 */
    data object WorkflowUpdateAccepted : SessionInput

    /** 用户点「稍后」：保留提示，继续当前缓存。 */
    data object WorkflowUpdateDismissed : SessionInput

    /** 用户点「刷新」：重新向主机确认当前工作流。 */
    data object WorkflowRecheckRequested : SessionInput

    /** 手动重试当前工作流的节点定义；网络失败或上次缺少的定义会重新请求。 */
    data object NodeDefinitionsRetryRequested : SessionInput

    /**
     * 打开本地导入的工作流：原文由宿主从沙盒读出来交给共享层，
     * 节点定义仍然从当前连接的主机拉；[path] 用宿主生成的本地标识。
     */
    data class LocalWorkflowOpenRequested(
        val path: String,
        val name: String,
        val raw: String,
    ) : SessionInput

    /**
     * 用户在当前工作流里关闭/重新启用一个节点（旁路开关）。
     *
     * 只改会话内存，不写回工作流文件；打开另一个工作流时清空。
     * [bypassed] 为 false 表示“我要这个节点执行”，即使文件里保存的是静音/旁路。
     */
    data class NodeBypassChanged(val nodeId: Int, val bypassed: Boolean) : SessionInput

    data class UserReconnect(val nowMs: Long) : SessionInput

    /**
     * 回到前台时主动拿非终态任务去 `/history` 对账。
     *
     * WebSocket 半死时收不到任何事件，只能靠这个入口补一次；不关 socket、不递增 generation。
     */
    data class ReconcileRequested(
        val nowMs: Long,
        val reason: String = "回到前台",
    ) : SessionInput

    data class Tick(val nowMs: Long) : SessionInput
}

/** 一次 HTTP 调用的语义标签；响应回来时靠它决定如何合入状态。 */
sealed interface RequestTag {
    data class History(val promptId: String) : RequestTag

    /** 运行中任务的周期兜底查询：socket 不可靠时靠它收尾，不是对账槽位。 */
    data class PollHistory(val promptId: String) : RequestTag

    data object Queue : RequestTag

    data class Submit(val draftId: String, val workflowJson: String) : RequestTag

    data class Interrupt(val promptId: String) : RequestTag

    data object Catalog : RequestTag

    data class WorkflowFile(val path: String, val background: Boolean = false) : RequestTag

    data class ObjectInfo(val nodeClass: String) : RequestTag
}

sealed interface HttpOutcome {
    /** 收到了 HTTP 响应（含 4xx/5xx），body 可能为空。 */
    data class Received(val status: Int, val body: String?) : HttpOutcome

    /** 传输层失败：DNS、断网、超时。 */
    data class Failed(val message: String) : HttpOutcome
}

sealed interface SessionEffect {
    data class OpenSocket(val lease: ConnectionLease) : SessionEffect

    data class CloseSocket(val leaseId: Long, val reason: String) : SessionEffect

    data class SendHttp(val lease: ConnectionLease, val call: ApiCall, val tag: RequestTag) : SessionEffect

    /** 向 socket 发送文本帧（能力声明等）。 */
    data class SendSocketText(val lease: ConnectionLease, val text: String) : SessionEffect

    data class Persist(val task: PromptTask) : SessionEffect

    /** 任务已从状态里消失（草稿被正式 promptId 取代）：存储里那条也要删掉。 */
    data class PersistRemoved(val id: TaskId) : SessionEffect

    data class Notify(val notice: UserNotice) : SessionEffect
}

sealed interface UserNotice {
    data class Connected(val generation: Long) : UserNotice

    data class Disconnected(val reason: String) : UserNotice

    data class TaskFailed(val promptId: String, val message: String?) : UserNotice

    data class TaskLost(val promptId: String, val message: String) : UserNotice

    data class ProgressTimeout(val promptIds: List<String>) : UserNotice

    data class ReconcileGaveUp(val promptIds: List<String>) : UserNotice

    data class SubmitRejected(val message: String) : UserNotice

    /** 服务器已接受提交并返回 prompt_id；只有收到这条通知才能显示“已提交”。 */
    data class SubmitAccepted(val promptId: String) : UserNotice
}

data class ReduceResult(
    val state: SessionState,
    val effects: List<SessionEffect> = emptyList(),
)
