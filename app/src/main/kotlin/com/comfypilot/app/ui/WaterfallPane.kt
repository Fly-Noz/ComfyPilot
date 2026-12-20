package com.comfypilot.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.staggeredgrid.LazyVerticalStaggeredGrid
import androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridCells
import androidx.compose.foundation.lazy.staggeredgrid.itemsIndexed
import androidx.compose.foundation.lazy.staggeredgrid.rememberLazyStaggeredGridState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.comfypilot.app.task.waterfallPathOf
import com.comfypilot.app.task.waterfallMatches
import com.comfypilot.app.ui.theme.GhostButton
import com.comfypilot.app.ui.theme.GlassCard
import com.comfypilot.app.ui.theme.GradientButton
import com.comfypilot.app.ui.theme.Spectrum
import com.comfypilot.app.ui.theme.SpectrumMono
import com.comfypilot.app.ui.theme.SpectrumPill
import com.comfypilot.app.ui.theme.SpectrumProgress
import com.comfypilot.app.ui.theme.PillTone
import com.comfypilot.core.api.ApiPaths
import com.comfypilot.core.api.ViewRequest
import com.comfypilot.core.net.SessionState
import com.comfypilot.core.net.PreviewFrame
import com.comfypilot.core.task.PromptTask
import com.comfypilot.core.task.TaskState
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** 队列窗口：1 个在跑 + 2 个排队，等于最多 3 个未完成任务。 */
private const val WINDOW_SIZE = 3

/** 列表尾端容忍度：视野离最新一张超过这么多张，就不再补提交。 */
private const val TAIL_TOLERANCE = 10

/** 最多渲染多少张；超出的老图只是不画，任务本身仍在内存里。 */
private const val MAX_RENDER = 200

/** 最近 8 个任务里失败到这么多，就当是真故障停手（偶发失败不计数）。 */
private const val FAIL_STREAK_LIMIT = 5

/** 两次自动提交之间的最小间隔：状态切换会把补提交的协程连着重启几次。 */
private const val AUTO_SUBMIT_COOLDOWN_MS = 1200L

private fun newWaterfallBatchId(): String =
    "w" + System.currentTimeMillis().toString(36) + java.util.UUID.randomUUID().toString().take(4)

/**
 * 瀑布流生图页。
 *
 * 只做三件事：把本次会话产生的结果按创建顺序铺成两列网格、在尾部显示还在跑/还在排的
 * 灰卡、控制要不要继续往队列里补提交。提交本身由详情页的闭包完成（走同一套
 * `WorkflowDecisions` + `SeedModeStore`，保证和工作流参数一致）。
 */
@Composable
fun WaterfallPane(
    state: SessionState,
    workflowPath: String,
    /** 自动补提交开关；由详情页持有，切 tab 不丢。 */
    auto: Boolean,
    onAutoChange: (Boolean) -> Unit,
    /** 有种子字段被设成「固定」时为 true：连续出图会重复，界面给出提示。 */
    deterministicSeed: Boolean,
    /** 本次生成张数；0 表示不限。 */
    target: Int,
    /** 本次剩余可提交张数；0 表示不限或已满。 */
    remaining: Int,
    onTargetChange: (Int) -> Unit,
    onRemainingChange: (Int) -> Unit,
    /** 提交一次；成功返回 null，失败返回可直接展示的原因。 */
    onSubmit: (String) -> String?,
    onCancel: (String) -> Unit,
    preview: PreviewFrame?,
    batchId: String,
    onBatchChange: (String) -> Unit,
) {
    val c = Spectrum.colors
    val baseUrl = state.lease?.baseUrl

    val sessionTasks = state.tasks.values
        .filter { waterfallMatches(it.workflowPath, workflowPath) }
        .sortedBy { it.createdAtMs }

    // 「清空瀑布流」只清已经出结果的卡片；正在跑/排队的灰卡留着，否则看不到在跑什么。
    var clearedAtMs by remember { mutableLongStateOf(0L) }

    val active = sessionTasks.filter { it.isActive }
    // 窗口只管还在跑/排队的名额。失败和补不回来的「未知」不再占位——
    // 一张废图不该把后面的提交堵住。
    val inFlight = active.size
    // 失败、取消、以及服务端确实找不到结果的未知：一律不进列表。
    fun isDropped(task: PromptTask): Boolean = when {
        task.isActive -> false
        task.state is TaskState.Failed || task.state is TaskState.Cancelled -> true
        task.state is TaskState.Unknown -> true
        else -> false
    }
    val shownTasks = sessionTasks.filter { task ->
        if (isDropped(task)) return@filter false
        task.isActive || task.updatedAtMs > clearedAtMs
    }
    val droppedCount = sessionTasks.count { isDropped(it) }
    val visibleTasks = if (shownTasks.size > MAX_RENDER) shownTasks.takeLast(MAX_RENDER) else shownTasks
    val offset = shownTasks.size - visibleTasks.size
    val doneCount = shownTasks.count { it.isTerminal && it.outputs.any { out -> isImageFile(out.filename) } }

    var sizes by remember { mutableStateOf<Map<String, Float>>(emptyMap()) }
    // 每个运行中任务保留最后一帧：采样帧优先给当前命中 promptId 的任务，
    // 其他任务继续显示自己上一帧，不退回“等待采样”。
    var lastPreviews by remember { mutableStateOf<Map<String, PreviewFrame>>(emptyMap()) }
    var error by remember { mutableStateOf<String?>(null) }
    var viewing by remember { mutableStateOf<PromptTask?>(null) }

    val submitRef = rememberUpdatedState(onSubmit)
    val autoChangeRef = rememberUpdatedState(onAutoChange)
    val stateRef = rememberUpdatedState(state)

    LaunchedEffect(preview, sessionTasks.size, inFlight) {
        val frame = preview ?: return@LaunchedEffect
        val targetId = frame.promptId ?: active.firstOrNull {
            it.promptId != null && (it.state is TaskState.Running || it.state is TaskState.Submitting)
        }?.promptId
        if (targetId != null && sessionTasks.any { it.promptId == targetId }) {
            lastPreviews = lastPreviews + (targetId to frame)
        }
        val validIds = active.mapNotNull { it.promptId }.toSet()
        if (lastPreviews.keys.any { it !in validIds }) {
            lastPreviews = lastPreviews.filterKeys { it in validIds }
        }
    }

    val gridState = rememberLazyStaggeredGridState()
    val scope = rememberCoroutineScope()
    val layout by remember { derivedStateOf { gridState.layoutInfo } }
    // 最新一张离视野有多少张：用户停在上面看旧图时，这个值会变大。
    val tailDistance = (layout.totalItemsCount - 1) - (layout.visibleItemsInfo.lastOrNull()?.index ?: -1)
    val nearTail = tailDistance <= TAIL_TOLERANCE

    // 自动补提交：开关开、视野在尾端附近、窗口没满，就补一个。
    var lastSubmitAtMs by remember { mutableLongStateOf(0L) }
    // 提交闸门：一次提交还没在状态里落地时，不让滚动引发的重启再提交一次。
    var submitGate by remember { mutableStateOf(false) }
    LaunchedEffect(sessionTasks.size) { submitGate = false }
    LaunchedEffect(submitGate) {
        if (submitGate) {
            delay(2_500)
            submitGate = false
        }
    }
    LaunchedEffect(auto, nearTail, inFlight, sessionTasks.size, target, remaining, submitGate, batchId) {
        if (!auto || !nearTail || submitGate) return@LaunchedEffect
        if (inFlight >= WINDOW_SIZE) return@LaunchedEffect
        if (target > 0 && remaining <= 0) {
            autoChangeRef.value(false)
            return@LaunchedEffect
        }
        // 任务从 draft 转成正式 promptId、active 与总数同时变化时，这个协程会连着被重启几次，
        // 冷却一下，免得一次完成补出两张。
        val since = System.currentTimeMillis() - lastSubmitAtMs
        if (since < AUTO_SUBMIT_COOLDOWN_MS) delay(AUTO_SUBMIT_COOLDOWN_MS - since)
        val fresh = stateRef.value.tasks.values.filter { waterfallMatches(it.workflowPath, workflowPath) }
        val freshInFlight = fresh.count { it.isActive }
        if (freshInFlight >= WINDOW_SIZE) return@LaunchedEffect
        lastSubmitAtMs = System.currentTimeMillis()
        submitGate = true
        val before = stateRef.value.tasks.size
        val currentBatch = batchId.ifBlank { newWaterfallBatchId() }
        if (currentBatch != batchId) onBatchChange(currentBatch)
        val message = submitRef.value(currentBatch)
        if (message != null) {
            submitGate = false
            error = message
            autoChangeRef.value(false)
            return@LaunchedEffect
        }
        if (target > 0) {
            val nextRemaining = (remaining - 1).coerceAtLeast(0)
            onRemainingChange(nextRemaining)
            if (nextRemaining <= 0) {
                submitGate = false
                autoChangeRef.value(false)
                return@LaunchedEffect
            }
        }
        // 提交之后任务数没涨，说明这次没生效（被服务端拒掉或状态机丢了）；别一直空转。
        // 正常路径下新增任务会让上面的 key 变化、重启这个协程，这段检查自然不会跑完。
        delay(1800)
        if (stateRef.value.tasks.size <= before) {
            submitGate = false
            error = "提交没有生效，已停止自动提交"
            autoChangeRef.value(false)
        }
    }

    // 熔断：连续失败太多说明是真出问题了（模型/显存/参数），停下来报一声；
    // 偶发一两张失败不会触发，它们已经被从列表里摘掉、也不占队列名额。
    val tailFailed = sessionTasks.takeLast(8).count { it.state is TaskState.Failed }
    LaunchedEffect(tailFailed, auto) {
        if (auto && tailFailed >= FAIL_STREAK_LIMIT) {
            error = "最近 8 张里失败了 $tailFailed 张（多半是模型或显存问题），已停止自动提交"
            autoChangeRef.value(false)
        }
    }

    val runningCount = active.count { it.state is TaskState.Running || it.state is TaskState.Submitting }
    val queuedCount = active.count { it.state is TaskState.Queued }
    val queueText = when {
        active.isNotEmpty() -> "运行 $runningCount · 排队 $queuedCount"
        else -> ""
    }
    val batchText = if (target > 0) {
        "本次 ${(target - remaining).coerceAtLeast(0)}/$target"
    } else {
        "不限张数"
    }

    Column(modifier = Modifier.fillMaxSize()) {
        GlassCard(
            modifier = Modifier.padding(horizontal = 18.dp, vertical = 8.dp),
            padding = PaddingValues(14.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(7.dp),
                    ) {
                        Text(
                            text = "本次产出",
                            color = c.text,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.SemiBold,
                        )
                        SpectrumPill(
                            text = if (auto) "自动提交中" else "已停止",
                            tone = if (auto) PillTone.Ok else PillTone.Neutral,
                        )
                    }
                    Text(
                        text = "已出 $doneCount 张 · $batchText",
                        color = c.textDim,
                        fontSize = 10.sp,
                        fontFamily = SpectrumMono,
                        modifier = Modifier.padding(top = 4.dp),
                    )
                    if (queueText.isNotEmpty()) {
                        Text(
                            text = queueText,
                            color = c.textDim,
                            fontSize = 10.sp,
                            fontFamily = SpectrumMono,
                            modifier = Modifier.padding(top = 2.dp),
                        )
                    }
                }
                if (auto) {
                    GhostButton(
                        text = "停止",
                        onClick = {
                            error = null
                            onAutoChange(false)
                        },
                        selected = true,
                        height = 40.dp,
                    )
                } else {
                    GradientButton(
                        text = "开始",
                        onClick = {
                            error = null
                            if (!auto) {
                                if (batchId.isBlank() || (target > 0 && remaining <= 0)) {
                                    onBatchChange(newWaterfallBatchId())
                                    if (target > 0 && remaining <= 0) {
                                        onRemainingChange(target)
                                    }
                                }
                            }
                            if (!nearTail && visibleTasks.isNotEmpty()) {
                                scope.launch { gridState.animateScrollToItem(visibleTasks.lastIndex) }
                            }
                            onAutoChange(true)
                        },
                        height = 40.dp,
                        modifier = Modifier.width(92.dp),
                    )
                }
            }

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text(
                    text = "生成张数",
                    color = c.textMuted,
                    fontSize = 10.5.sp,
                )
                Spacer(Modifier.weight(1f))
                listOf(10, 20, 50, 100, 0).forEach { value ->
                    WaterfallCountChip(
                        text = if (value == 0) "不限" else value.toString(),
                        selected = target == value,
                        onClick = {
                            if (!auto) {
                                if (value != target) onBatchChange("")
                                onTargetChange(value)
                                onRemainingChange(value)
                                error = null
                            }
                        },
                    )
                }
            }

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                GhostButton(
                    text = "清空图",
                    onClick = {
                        clearedAtMs = System.currentTimeMillis()
                        onBatchChange("")
                    },
                    enabled = shownTasks.any { !it.isActive },
                    height = 32.dp,
                )
                GhostButton(
                    text = "取消排队",
                    onClick = { active.mapNotNull { it.promptId }.forEach(onCancel) },
                    enabled = active.isNotEmpty(),
                    height = 32.dp,
                )
                Spacer(Modifier.weight(1f))
                if (droppedCount > 0) {
                    Text(
                        text = "已跳过 $droppedCount",
                        color = c.textDim,
                        fontSize = 9.5.sp,
                        fontFamily = SpectrumMono,
                    )
                }
            }

            if (deterministicSeed) {
                Text(
                    text = "种子已设成「固定」，连跑会出重复图；请把种子改回「每次随机」",
                    color = c.warn,
                    fontSize = 10.sp,
                    lineHeight = 14.sp,
                    modifier = Modifier.padding(top = 8.dp),
                )
            }
            error?.let { message ->
                Text(
                    text = message,
                    color = c.err,
                    fontSize = 10.sp,
                    lineHeight = 14.sp,
                    modifier = Modifier.padding(top = 8.dp),
                )
            }
        }

        if (shownTasks.isEmpty()) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f)
                    .padding(horizontal = 18.dp, vertical = 10.dp),
                contentAlignment = Alignment.TopCenter,
            ) {
                GlassCard(padding = PaddingValues(20.dp)) {
                    Column(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Text(
                            text = if (clearedAtMs > 0L) "已清空本次结果" else "还没有提交",
                            color = c.text,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Medium,
                        )
                        Text(
                            text = "点「开始」后自动保持最多 3 个未完成的任务。\n滑到上方会暂停补提交，回到末尾继续。",
                            color = c.textDim,
                            fontSize = 10.5.sp,
                            lineHeight = 16.sp,
                            modifier = Modifier.padding(top = 6.dp),
                        )
                        Spacer(Modifier.height(4.dp))
                    }
                }
            }
        } else {
            LazyVerticalStaggeredGrid(
                columns = StaggeredGridCells.Fixed(2),
                state = gridState,
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
                contentPadding = PaddingValues(start = 18.dp, end = 18.dp, top = 4.dp, bottom = 14.dp),
                verticalItemSpacing = 8.dp,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                itemsIndexed(visibleTasks, key = { _, task -> task.id }) { localIndex, task ->
                    val index = offset + localIndex + 1
                    when {
                        task.isActive -> PendingCard(
                            task = task,
                            index = index,
                            preview = preview?.takeIf { it.promptId == null || it.promptId == task.promptId }
                                ?: task.promptId?.let { lastPreviews[it] },
                        )
                        else -> ResultCard(
                            task = task,
                            index = index,
                            baseUrl = baseUrl,
                            ratio = { url -> sizes[url] },
                            onMeasured = { url, ratio -> sizes = sizes + (url to ratio) },
                            onOpen = { viewing = task },
                        )
                    }
                }
            }
        }
    }

    val viewingTask = viewing
    if (viewingTask != null) {
        ArtifactDialog(
            task = viewingTask,
            baseUrl = baseUrl,
            tasks = sessionTasks,
            onDismiss = { viewing = null },
        )
    }
}

@Composable
private fun WaterfallCountChip(
    text: String,
    selected: Boolean,
    onClick: () -> Unit,
) {
    val c = Spectrum.colors
    val shape = RoundedCornerShape(999.dp)
    Box(
        modifier = Modifier
            .clip(shape)
            .background(if (selected) c.accentSoft else c.card)
            .border(1.dp, if (selected) c.accentBorder else c.border, shape)
            .clickable(onClick = onClick)
            .padding(horizontal = 9.dp, vertical = 5.dp),
    ) {
        Text(
            text = text,
            color = if (selected) c.accent else c.textMuted,
            fontSize = 10.sp,
            fontFamily = SpectrumMono,
        )
    }
}

/** 正在跑 / 还在排队的灰色占位卡。 */
@Composable
private fun PendingCard(task: PromptTask, index: Int, preview: PreviewFrame?) {
    val c = Spectrum.colors
    val progress = task.progress
    val frame = preview?.takeIf { it.promptId == null || it.promptId == task.promptId }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(c.card.copy(alpha = 0.55f))
            .border(1.dp, c.border, RoundedCornerShape(14.dp))
            .heightIn(min = 132.dp)
            .padding(11.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(108.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(c.cardStrong),
            contentAlignment = Alignment.Center,
        ) {
            if (frame != null) {
                LivePreviewImage(
                    bytes = frame.image,
                    modifier = Modifier.fillMaxSize(),
                )
            } else {
                Text(
                    text = if (task.state is TaskState.Queued) "等待执行" else "等待采样画面…",
                    color = c.textDim,
                    fontSize = 9.5.sp,
                )
            }
        }
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Text(
                text = "#$index",
                color = c.textDim,
                fontSize = 10.sp,
                fontFamily = SpectrumMono,
            )
            Spacer(Modifier.weight(1f))
            val (label, tone) = when (task.state) {
                is TaskState.Submitting -> "提交中" to PillTone.Neutral
                is TaskState.Queued -> "排队" to PillTone.Warn
                is TaskState.Running -> "采样中" to PillTone.Ok
                else -> "进行中" to PillTone.Neutral
            }
            SpectrumPill(text = label, tone = tone)
        }
        Text(
            text = when {
                progress != null && progress.max > 0.0 -> "${progress.percent}%"
                task.executedNodes.isNotEmpty() -> "已完成 ${task.executedNodes.size} 个节点"
                else -> "等待首步"
            },
            color = c.textMuted,
            fontSize = 11.5.sp,
            fontFamily = SpectrumMono,
        )
        SpectrumProgress(fraction = progress?.let { (it.percent / 100f) } ?: 0f)
        Text(
            text = elapsedText(task),
            color = c.textDim,
            fontSize = 9.5.sp,
            fontFamily = SpectrumMono,
        )
    }
}

/** 已完成（或失败）的一张卡片。 */
@Composable
private fun ResultCard(
    task: PromptTask,
    index: Int,
    baseUrl: String?,
    ratio: (String) -> Float?,
    onMeasured: (String, Float) -> Unit,
    onOpen: () -> Unit,
) {
    val c = Spectrum.colors
    val output = task.outputs.firstOrNull { isImageFile(it.filename) }
    val failed = task.state is TaskState.Failed
    val unknown = task.state is TaskState.Unknown
    val url = if (output != null && baseUrl != null) {
        ApiPaths.viewUrl(baseUrl, ViewRequest(output.filename, output.subfolder, output.type))
    } else {
        null
    }
    val shape = RoundedCornerShape(14.dp)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(c.card)
            .border(1.dp, c.border, shape),
    ) {
        when {
            url != null -> Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(ratio(url) ?: DEFAULT_RATIO)
                    .clickable(onClick = onOpen),
            ) {
                RemoteOutputImage(
                    url = url,
                    modifier = Modifier.fillMaxSize(),
                    contentScale = ContentScale.Crop,
                    onClick = onOpen,
                    onLoadedSize = { w, h ->
                        if (w > 0 && h > 0) onMeasured(url, w.toFloat() / h.toFloat())
                    },
                )
            }

            else -> Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 96.dp)
                    .padding(11.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = when {
                        failed -> (task.error ?: (task.state as? TaskState.Failed)?.message ?: "任务失败")
                            .lineSequence().firstOrNull()?.take(60) ?: "任务失败"
                        unknown -> "结果未知，正在补查服务端历史"
                        task.state is TaskState.Cancelled -> "已取消"
                        baseUrl == null -> "未连接，取不到图"
                        else -> "这次没有图像输出"
                    },
                    color = if (failed) c.err else c.textDim,
                    fontSize = 10.5.sp,
                    lineHeight = 14.sp,
                    maxLines = 3,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 9.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = "#$index",
                color = c.textDim,
                fontSize = 9.5.sp,
                fontFamily = SpectrumMono,
            )
            Spacer(Modifier.weight(1f))
            Text(
                text = elapsedText(task),
                color = c.textDim,
                fontSize = 9.5.sp,
                fontFamily = SpectrumMono,
            )
        }
    }
}

private const val DEFAULT_RATIO = 0.75f

private fun elapsedText(task: PromptTask): String {
    val end = if (task.isActive) System.currentTimeMillis() else task.updatedAtMs
    val seconds = ((end - task.createdAtMs) / 1000).coerceAtLeast(0)
    val minutes = seconds / 60
    return if (minutes > 0) "%d:%02d".format(minutes, seconds % 60) else "${seconds}s"
}
