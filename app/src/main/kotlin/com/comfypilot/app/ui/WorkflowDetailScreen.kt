package com.comfypilot.app.ui

import android.provider.OpenableColumns
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import com.comfypilot.core.workflow.WorkflowNodeTraits
import com.comfypilot.core.workflow.NodeTrait
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.foundation.Image
import android.graphics.BitmapFactory
import android.graphics.Bitmap
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.Canvas
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.window.PopupProperties
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.Popup
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import com.comfypilot.android.transport.OkHttpHttpTransport
import com.comfypilot.app.ui.theme.Dot
import com.comfypilot.app.ui.theme.GhostButton
import com.comfypilot.app.ui.theme.GlassCard
import com.comfypilot.app.ui.theme.GradientButton
import com.comfypilot.app.ui.theme.PillTone
import com.comfypilot.app.ui.theme.pressFeedback
import com.comfypilot.app.ai.AiGenPrompt
import com.comfypilot.app.SessionHost
import com.comfypilot.app.ai.AiRuntime
import com.comfypilot.app.ai.AiWorkflowHost
import com.comfypilot.core.ai.AiApplyResult
import com.comfypilot.core.ai.AiEditState
import com.comfypilot.core.ai.AiField
import com.comfypilot.core.ai.AiGraph
import com.comfypilot.core.ai.AiNode
import com.comfypilot.core.ai.AiWorkflowView
import com.comfypilot.app.ui.theme.Spectrum
import com.comfypilot.app.ui.theme.pressFeedback
import com.comfypilot.app.ui.theme.SpectrumArt
import com.comfypilot.app.ui.theme.pressFeedback
import com.comfypilot.app.ui.theme.SpectrumChip
import com.comfypilot.app.ui.theme.pressFeedback
import com.comfypilot.app.ui.theme.SpectrumDialog
import com.comfypilot.app.ui.theme.pressFeedback
import com.comfypilot.app.ui.theme.SpectrumMono
import com.comfypilot.app.ui.theme.pressFeedback
import com.comfypilot.app.ui.theme.SpectrumPill
import com.comfypilot.app.ui.theme.pressFeedback
import com.comfypilot.app.ui.theme.SpectrumProgress
import com.comfypilot.app.ui.theme.pressFeedback
import com.comfypilot.app.ui.theme.SpectrumScaffold
import com.comfypilot.app.ui.theme.pressFeedback
import com.comfypilot.app.task.waterfallPathOf
import com.comfypilot.app.ui.theme.SpectrumTabs
import com.comfypilot.app.ui.theme.pressFeedback
import com.comfypilot.app.ui.theme.SpectrumTextField
import com.comfypilot.app.ui.theme.pressFeedback
import com.comfypilot.app.ui.theme.SpectrumTopBar
import com.comfypilot.app.ui.theme.TopBarAction
import com.comfypilot.core.api.ApiPaths
import com.comfypilot.core.api.ArtifactNames
import com.comfypilot.core.api.ImageUpload
import com.comfypilot.core.api.ImageUploadResult
import com.comfypilot.core.api.TaskOutput
import com.comfypilot.core.api.ViewRequest
import com.comfypilot.core.net.PreviewFrame
import com.comfypilot.core.net.SessionState
import com.comfypilot.core.task.PromptTask
import com.comfypilot.core.task.TaskProgress
import com.comfypilot.core.task.TaskState
import com.comfypilot.core.workflow.BuildProblem
import com.comfypilot.core.workflow.PromptBuild
import com.comfypilot.core.workflow.WorkflowDecision
import com.comfypilot.core.workflow.WorkflowDecisions
import com.comfypilot.core.workflow.WorkflowDocument
import com.comfypilot.core.workflow.DirectorTimelineEditor
import com.comfypilot.core.workflow.DirectorTimelineParser
import com.comfypilot.core.workflow.WorkflowField
import com.comfypilot.core.workflow.NestedJsonImages
import com.comfypilot.core.workflow.WorkflowGraph
import com.comfypilot.core.workflow.WorkflowNodeView
import java.io.ByteArrayOutputStream
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.random.Random
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun WorkflowDetailScreen(
    state: SessionState,
    onBack: () -> Unit,
    onTasks: () -> Unit,
    onSubmit: (String, String?, String?) -> Unit,
    onCancel: (String) -> Unit,
    onSetNodeBypassed: (Int, Boolean) -> Unit,
    onOpenWorkflow: (String) -> Unit,
) {
    val document = state.workflow.document
    LaunchedEffect(document?.path) {
        SeedModeStore.workflowPath = document?.path.orEmpty()
    }

    SpectrumScaffold(
        topBar = {
            SpectrumTopBar(
                title = document?.name?.takeIf { it.isNotBlank() } ?: "工作流",
                onBack = onBack,
                actions = {
                    if (state.workflowUpdateDismissed && state.pendingWorkflowUpdate != null) {
                        TopBarAction(
                            text = "更新",
                            onClick = { SessionHost.acceptWorkflowUpdate() },
                            emphasized = true,
                        )
                    }
                    TopBarAction(text = "任务", onClick = onTasks)
                },
            )
        },
    ) { padding ->
        // 底部留 0：让内容区一直画到屏幕底，底栏自己把导航条那块盖住
        Box(
            modifier = Modifier
                .padding(
                    start = padding.calculateStartPadding(LocalLayoutDirection.current),
                    top = padding.calculateTopPadding(),
                    end = padding.calculateEndPadding(LocalLayoutDirection.current),
                    bottom = 0.dp,
                )
                .fillMaxSize(),
        ) {
            when {
                document == null && state.workflow.loadingPath != null -> LoadingBody()
                document == null -> ErrorBody(
                    message = state.workflow.error ?: "没有选中的工作流",
                    onBack = onBack,
                )

                else -> DetailBody(
                    document = document,
                    state = state,
                    onSubmit = onSubmit,
                    onCancel = onCancel,
                    onTasks = onTasks,
                    onSetNodeBypassed = onSetNodeBypassed,
                    onOpenWorkflow = onOpenWorkflow,
                )
            }
        }
    }

    val update = state.pendingWorkflowUpdate
    if (update != null && !state.workflowUpdateDismissed) {
        SpectrumDialog(
            title = "主机工作流已更新",
            confirmText = "刷新",
            dismissText = "稍后",
            onConfirm = { SessionHost.acceptWorkflowUpdate() },
            onDismiss = { SessionHost.dismissWorkflowUpdate() },
        ) {
            Text(
                text = "检测到主机上的工作流结构发生变化" +
                    update.reasons.takeIf { it.isNotEmpty() }?.joinToString("、", prefix = "（", postfix = "）").orEmpty() +
                    "。\n\n刷新会重新加载工作流，但保留当前参数、节点开关和图选择中仍然有效的修改。",
                color = Spectrum.colors.textMuted,
                fontSize = 12.sp,
                lineHeight = 18.sp,
            )
        }
    }
}

@Composable
private fun LoadingBody() {
    val c = Spectrum.colors
    Column(
        modifier = Modifier.fillMaxSize().padding(24.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        CircularProgressIndicator(color = c.accent, strokeWidth = 2.dp, modifier = Modifier.size(26.dp))
        Spacer(Modifier.height(12.dp))
        Text("正在读取工作流…", color = c.textMuted, fontSize = 12.sp)
    }
}

@Composable
private fun ErrorBody(message: String, onBack: () -> Unit) {
    val c = Spectrum.colors
    Column(
        modifier = Modifier.fillMaxSize().padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        GlassCard {
            Text("打开失败", color = c.err, fontSize = 10.sp, fontFamily = SpectrumMono)
            Spacer(Modifier.height(6.dp))
            Text(message, color = c.textMuted, fontSize = 12.5.sp, lineHeight = 18.sp)
        }
        GhostButton(text = "返回列表", onClick = onBack, modifier = Modifier.width(120.dp))
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DetailBody(
    document: WorkflowDocument,
    state: SessionState,
    onSubmit: (String, String?, String?) -> Unit,
    onCancel: (String) -> Unit,
    onTasks: () -> Unit,
    onSetNodeBypassed: (Int, Boolean) -> Unit,
    onOpenWorkflow: (String) -> Unit,
) {
    val c = Spectrum.colors
    // 草稿/备注/置顶按"主机 + 工作流路径"隔离：同一工作流在两台主机上互不影响。
    // 断线重连窗口里 lease 为空，退回最后一次连接的地址：否则 hostScope 变空串，
    // 写入会落到 legacy key，重连后按 host|path 读就再也读不回来。
    val hostScope = hostScopeOf(state.lease?.baseUrl ?: SessionHost.baseUrl)
    var enabledGraphOverride by remember(document.path) { mutableStateOf<Set<String>?>(null) }
    val context = LocalContext.current
    val pinnedNodeStore = remember(context) { PinnedNodeStore(context.applicationContext) }
    var pinnedNodeIds by remember(document.path) {
        mutableStateOf(pinnedNodeStore.load(hostScope, document.path))
    }
    val hiddenNodeStore = remember(context) { HiddenNodeStore(context.applicationContext) }
    var hiddenNodeIds by remember(document.path) {
        mutableStateOf(hiddenNodeStore.load(hostScope, document.path))
    }
    val noteStore = remember { NodeNoteStore(context) }
    var nodeNotes by remember(document.path) {
        mutableStateOf(noteStore.load(hostScope, document.path))
    }
    var noteTarget by remember { mutableStateOf<WorkflowNodeView?>(null) }
    var noteDraft by remember { mutableStateOf("") }
    val draftStore = remember(context) { WorkflowDraftStore(context.applicationContext) }
    // 参数草稿按工作流路径存本机：打开时自动加载，改完自动保存（不写回主机）。
    var overrides by remember(document.path) {
        mutableStateOf(draftStore.loadOverrides(hostScope, document.path))
    }
    LaunchedEffect(document.path, overrides) {
        // 输入框连续输入时做个短延迟，避免每个字符都写一次 SharedPreferences。
        kotlinx.coroutines.delay(250)
        draftStore.saveOverrides(hostScope, document.path, overrides)
    }

    // 节点开关与节点图选择也按 host+path 存：重启/重开工作流后仍然生效。
    var sessionRestored by remember(document.path) { mutableStateOf(false) }
    LaunchedEffect(document.path, hostScope) {
        val saved = draftStore.loadSessionState(hostScope, document.path)
        if (saved != null) {
            runCatching {
                val root = Json.parseToJsonElement(saved).jsonObject
                root["graphs"]?.jsonArray?.mapNotNull { it.jsonPrimitive.contentOrNull }
                    ?.toSet()
                    ?.takeIf { it.isNotEmpty() }
                    ?.let { enabledGraphOverride = it }
                // 参数名是 "bypassed"：true 表示关闭节点。之前这里传反了，
                // 恢复时反而把已关闭节点重新启用，看起来就是“状态没保存”。
                root["bypassed"]?.jsonArray?.forEach { element ->
                    element.jsonPrimitive.contentOrNull?.toIntOrNull()
                        ?.let { onSetNodeBypassed(it, true) }
                }
                root["enabled"]?.jsonArray?.forEach { element ->
                    element.jsonPrimitive.contentOrNull?.toIntOrNull()
                        ?.let { onSetNodeBypassed(it, false) }
                }
            }
        }
        sessionRestored = true
    }
    LaunchedEffect(sessionRestored, enabledGraphOverride, state.bypassedNodeIds, state.enabledNodeIds) {
        if (!sessionRestored) return@LaunchedEffect
        draftStore.saveSessionState(
            hostScope,
            document.path,
            buildJsonObject {
                putJsonArray("graphs") {
                    enabledGraphOverride?.forEach { add(JsonPrimitive(it)) }
                }
                putJsonArray("bypassed") {
                    state.bypassedNodeIds.forEach { add(JsonPrimitive(it)) }
                }
                putJsonArray("enabled") {
                    state.enabledNodeIds.forEach { add(JsonPrimitive(it)) }
                }
            }.toString(),
        )
    }

    // 单节点旁路开关存在会话状态里：Activity 重建（配置刷新）后仍然保留，
    // 但打开另一个工作流时由共享层清空。
    val bypassedNodeIds = state.bypassedNodeIds
    val enabledNodeIds = state.enabledNodeIds
    // 节点图、字段和待加载定义都由共享层决定；这里只缓存与字段值无关的部分。
    // 本次会话里断开的连线（不写回文件，只影响提交与视图）。
    var removedLinks by remember(document.path) { mutableStateOf<Set<Int>>(emptySet()) }
    // 会话级连线改接（把某个输入接到别的输出）。
    var linkOverrides by remember(document.path) { mutableStateOf<List<com.comfypilot.core.workflow.InputLinkOverride>>(emptyList()) }

    val analysis = remember(
        document,
        state.nodeInfo,
        enabledGraphOverride,
        state.nodeInfoRequested,
        bypassedNodeIds,
        enabledNodeIds,
        removedLinks,
        linkOverrides,
    ) {
        WorkflowDecisions.analyze(
            document = document,
            definitions = state.nodeInfo,
            requestedGraphIds = enabledGraphOverride,
            nodeInfoRequested = state.nodeInfoRequested,
            bypassedNodeIds = bypassedNodeIds,
            enabledNodeIds = enabledNodeIds,
            removedLinkIds = removedLinks,
            linkOverrides = linkOverrides,
        )
    }
    val graphs = analysis.graphs
    val selectedGraphIds = analysis.selectedGraphIds
    val fields = analysis.fields
    val disabledNodeIds = analysis.disabledNodeIds

    // 打开工作流时清掉失效的草稿覆盖：字段已删除，或已变成连线/非控件输入。
    // 不清理的话，旧草稿会一直把提交挡在“字段由连线提供，不能覆盖”上。
    LaunchedEffect(fields, analysis.pendingNodeClasses) {
        // 定义没到齐时不能判断字段是否失效：缺失定义的节点字段为空，
        // 这时候清理会把用户刚改的参数当成「已删除字段」全部丢掉。
        if (analysis.pendingNodeClasses.isNotEmpty() ||
            fields.nodes.isEmpty() ||
            overrides.isEmpty() ||
            fields.nodes.any { it.missing }
        ) {
            return@LaunchedEffect
        }
        val editable = fields.nodes
            .filter { !it.missing }
            .associate { node ->
                node.id to node.fields.filter { it.widget && !it.linked }.map { it.inputName }.toSet()
            }
        var dropped = 0
        val kept = overrides.mapNotNull { (nodeId, values) ->
            val node = fields.nodes.firstOrNull { it.id == nodeId }
            // 节点整个不在工作流里才算删除；定义还没到、字段暂时为零时先保留。
            if (node == null) return@mapNotNull null
            val allowed = editable[nodeId] ?: emptySet()
            if (allowed.isEmpty()) return@mapNotNull nodeId to values
            val filtered = values.filterKeys { it in allowed }
            dropped += values.size - filtered.size
            if (filtered.isEmpty()) null else nodeId to filtered
        }.toMap()
        if (dropped > 0) {
            overrides = kept
            Toast.makeText(context, "已忽略 $dropped 条失效的本地修改", Toast.LENGTH_SHORT).show()
        }
    }
    val showGraphPicker = graphs.size > 1 || (graphs.size == 1 && !graphs[0].enabled)
    // 置顶且会提交的节点最前；其余节点按工作流原文顺序排列。
    // 单节点开关不参与排序：关掉一个节点不会让它跳到列表底部。
    val orderedNodes = remember(analysis, pinnedNodeIds, hiddenNodeIds) {
        WorkflowDecisions.orderNodes(
            analysis.fields.nodes.filterNot { it.id in hiddenNodeIds },
            pinnedNodeIds,
        )
    }
    // 隐藏节点不参与正常分组排序：统一放到列表最下面，按工作流原文顺序展示。
    val hiddenNodes = remember(analysis, hiddenNodeIds) {
        analysis.fields.nodes.filter { it.id in hiddenNodeIds }
    }
    // 节点图分组：父图下面挂它的辅助子图（image-2..8、提示词 PE 组）。
    // 启用中的节点图排在前面，未启用的整组后移；组内顺序仍跟主机一致。
    // 子图默认收起，展开由用户决定；不属于任何图组的节点单独放到末尾。
    val graphPlan = remember(analysis, orderedNodes, selectedGraphIds, pinnedNodeIds) {
        planGraphSections(analysis.graphs, orderedNodes, selectedGraphIds, pinnedNodeIds)
    }
    val graphSections = graphPlan.sections
    val sharedNodes = graphPlan.sharedNodes
    val restNodes = remember(analysis, orderedNodes) {
        val claimed = analysis.graphs.flatMapTo(mutableSetOf()) { it.nodeIds }
        orderedNodes.filter { it.id !in claimed }
    }
    var tab by remember(document.path) { mutableStateOf(0) }
    // 瀑布流：自动补提交开关放在详情页这一层，切 tab 再回来还保持；任务本身只活在内存里。
    var waterfallAuto by remember(document.path) { mutableStateOf(false) }
    var waterfallTarget by remember(document.path) { mutableStateOf(10) }
    var waterfallRemaining by remember(document.path) { mutableStateOf(10) }
    var waterfallBatchId by remember(document.path) { mutableStateOf("") }
    var expandedChildGraphs by remember(document.path) { mutableStateOf<Set<String>>(emptySet()) }
    var restExpanded by remember(document.path) { mutableStateOf(false) }
    var sharedExpanded by remember(document.path) { mutableStateOf(true) }
    var hiddenExpanded by remember(document.path) { mutableStateOf(false) }
    var pendingHideNodeId by remember(document.path) { mutableStateOf<Int?>(null) }
    var expandedOverride by remember(document.path) { mutableStateOf<Set<Int>?>(null) }
    // 关闭节点前的确认弹窗：只有共享层判定 breaking 时才会出现。
    var bypassConfirm by remember(document.path) { mutableStateOf<BypassConfirm?>(null) }
    var sheetVisible by remember { mutableStateOf(false) }
    var sheetQuery by remember { mutableStateOf("") }
    var sheetTraits by remember { mutableStateOf<Set<NodeTrait>>(emptySet()) }
    var blockedProblems by remember { mutableStateOf<List<BuildProblem>?>(null) }
    var pendingReady by remember { mutableStateOf<PromptBuild.Ready?>(null) }
    var dismissedFailureAt by remember(document.path) { mutableStateOf(Long.MIN_VALUE) }
    // 提交成功后按钮短暂显示「已提交 ✓」，比 toast 更贴近操作位置。
    var submitFlash by remember { mutableStateOf(false) }
    // 节点图预览：只读浮层，从底栏入口打开。
    var graphOpen by remember(document.path) { mutableStateOf(false) }
    // 节点图里点「跳转」后要定位的节点（滚动完成即清空）。
    var jumpNodeId by remember(document.path) { mutableStateOf<Int?>(null) }
    LaunchedEffect(submitFlash) {
        if (submitFlash) {
            kotlinx.coroutines.delay(1_200)
            submitFlash = false
        }
    }

    // 只显示当前工作流的失败；旧任务没有 workflowPath，宁可不在详情页提示，
    // 也不要把它当成"这个工作流"的错误。
    val latestFailure = state.tasks.values
        .filter { it.state is TaskState.Failed && it.workflowPath == document.path }
        .maxByOrNull { it.updatedAtMs }

    val autoExpanded = remember(fields, pinnedNodeIds) {
        fields.nodes
            .filter { node ->
                node.reachable &&
                    (node.id in pinnedNodeIds || node.fields.any { it.common && it.widget && !it.linked })
            }
            .map { it.id }
            .toSet()
    }
    val expanded = expandedOverride ?: autoExpanded
    val listState = rememberLazyListState()
    val scope = rememberCoroutineScope()

    // 子图展开后的节点默认收成可折叠的一簇：认子图的人看到的就是一个「子图」分区头。
    var collapsedSubgraphs by remember(document.path) { mutableStateOf<Set<String>>(emptySet()) }

    // AI 聊天里点「定位 #id」：展开那张卡片并滚过去；浮窗已经在点击时关掉。
    val locateTarget by AiRuntime.locateRequests.collectAsState()
    LaunchedEffect(locateTarget) {
        val id = locateTarget ?: return@LaunchedEffect
        AiRuntime.locateRequests.value = null
        val current = expandedOverride ?: autoExpanded
        if (id !in current) expandedOverride = current + id
        jumpNodeId = id
    }

    // 图启停会改变可达节点和置顶顺序；沿用旧滚动位置会让列表停在已被挤到
    // 末尾的节点上，看起来像置顶仍然生效。切图后回到输入区顶部。
    LaunchedEffect(selectedGraphIds) {
        if (orderedNodes.isNotEmpty()) listState.scrollToItem(0)
    }

    val pendingClasses = analysis.pendingNodeClassCount
    var retryingNodeDefs by remember { mutableStateOf(false) }
    LaunchedEffect(retryingNodeDefs) {
        if (retryingNodeDefs) {
            delay(1500)
            retryingNodeDefs = false
        }
    }

    // 与鸿蒙侧一致：输入变化后短暂延迟再重算，避免每敲一个字就重建整张 prompt。
    // 这里只用于按钮可用性和按钮上方的阻断原因；真正提交时 submit() 会再算一次，
    // 防止用户在 120ms 窗口内抢点导致提交旧值。
    var liveDecision by remember(document.path) { mutableStateOf<WorkflowDecision?>(null) }
    val forceSubmitEnabled = ForceSubmitPrefs.isEnabled(context)
    LaunchedEffect(analysis, overrides, forceSubmitEnabled) {
        delay(120)
        liveDecision = withContext(Dispatchers.Default) {
            WorkflowDecisions.decide(analysis, overrides = overrides, forceSubmit = forceSubmitEnabled)
        }
    }
    // 节点图或节点定义变化后，旧决策不能继续代表当前工作流。
    val live = liveDecision?.takeIf { it.analysis === analysis }
    val canSubmit = live?.canSubmit == true
    val blockReason = when {
        live == null -> "正在校验工作流…"
        else -> live.blockReason
    }

    fun applyOverride(nodeId: Int, inputName: String, value: JsonElement) {
        val forNode = overrides[nodeId].orEmpty() + (inputName to value)
        overrides = overrides + (nodeId to forNode)
    }

    fun toggleNode(nodeId: Int) {
        val current = expandedOverride ?: autoExpanded
        expandedOverride = if (nodeId in current) current - nodeId else current + nodeId
    }

    fun togglePin(nodeId: Int) {
        val wasPinned = nodeId in pinnedNodeIds
        val next = if (wasPinned) pinnedNodeIds - nodeId else pinnedNodeIds + nodeId
        pinnedNodeIds = next
        pinnedNodeStore.save(hostScope, document.path, next)
        // 置顶/取消置顶都会改变可达节点的位置。新置顶时展开该节点，
        // 两种操作都把列表带回顶部，避免视口跟着节点落到新位置。
        if (fields.nodes.firstOrNull { it.id == nodeId }?.reachable == true) {
            if (!wasPinned) {
                expandedOverride = (expandedOverride ?: autoExpanded) + nodeId
            }
            scope.launch { listState.animateScrollToItem(0) }
        }
    }

    fun toggleHidden(nodeId: Int) {
        val wasHidden = nodeId in hiddenNodeIds
        val next = if (wasHidden) hiddenNodeIds - nodeId else hiddenNodeIds + nodeId
        hiddenNodeIds = next
        hiddenNodeStore.save(hostScope, document.path, next)
        // 刚隐藏时把整组收起；取消隐藏直接把卡片放回原分组。
        if (!wasHidden) hiddenExpanded = false
    }

    fun requestToggleHidden(nodeId: Int) {
        val alreadyHidden = nodeId in hiddenNodeIds
        if (!alreadyHidden && !hiddenNodeStore.noticeAcknowledged()) {
            pendingHideNodeId = nodeId
            return
        }
        toggleHidden(nodeId)
    }

    fun toggleGraph(graph: WorkflowGraph) {
        val next = selectedGraphIds.toMutableSet()
        if (!next.add(graph.id)) {
            next.remove(graph.id)
            // 关闭父图时一起关掉它的辅助图组，避免隐藏的选择继续影响提交。
            graphs.filter { it.parentId == graph.id }.forEach { next.remove(it.id) }
        }
        enabledGraphOverride = next
        expandedOverride = null
    }

    /**
     * 节点开关：关闭前先做共享层的影响探测；只有会破坏工作流时才弹确认。
     * 文件里本来静音/旁路的节点显示为关闭，点一下就是“启用”，不需要再探测。
     */
    fun toggleBypass(node: WorkflowNodeView) {
        if (!node.enabled) {
            onSetNodeBypassed(node.id, false)
            return
        }
        scope.launch {
            val impact = withContext(Dispatchers.Default) {
                WorkflowDecisions.probeNodeDisable(
                    analysis = analysis,
                    nodeId = node.id,
                    overrides = overrides,
                )
            }
            if (impact.breaking) {
                bypassConfirm = BypassConfirm(node = node, reason = impact.reason)
            } else {
                onSetNodeBypassed(node.id, true)
            }
        }
    }

    // 上传服务 LoadImage / LoadAudio 的控件：先传服务器，再用返回的文件名覆盖控件值。
    val uploader = remember { OkHttpHttpTransport() }
    var uploadTarget by remember { mutableStateOf<WorkflowField?>(null) }
    var uploading by remember { mutableStateOf(false) }
    var uploadPreviews by remember { mutableStateOf<Map<String, Bitmap>>(emptyMap()) }
    var maskSources by remember { mutableStateOf<Map<String, Bitmap>>(emptyMap()) }
    var uploadError by remember { mutableStateOf<String?>(null) }
    var uploadNotice by remember { mutableStateOf<String?>(null) }
    var uploadNoticeKey by remember { mutableStateOf<String?>(null) }
    // 蒙版编辑：source 是当前图片（本地缩略图或从主机 input 重新拉取）。
    var maskTarget by remember { mutableStateOf<WorkflowField?>(null) }
    var maskSource by remember { mutableStateOf<Bitmap?>(null) }
    var maskInitial by remember { mutableStateOf<Bitmap?>(null) }
    var maskLoading by remember { mutableStateOf(false) }
    var maskError by remember { mutableStateOf<String?>(null) }
    var maskCache by remember { mutableStateOf<Map<String, Bitmap>>(emptyMap()) }
    var maskUnsupported by remember { mutableStateOf(false) }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        val target = uploadTarget
        uploadTarget = null
        if (uri == null || target == null) return@rememberLauncherForActivityResult
        val lease = state.lease
        if (lease == null) {
            uploadError = "未连接 ComfyUI"
            return@rememberLauncherForActivityResult
        }

        scope.launch {
            uploading = true
            uploadError = null
            val loaded = withContext(Dispatchers.IO) {
                runCatching {
                    val audio = target.uploadKind == "audio"
                    val name = context.contentResolver.query(
                        uri,
                        arrayOf(OpenableColumns.DISPLAY_NAME),
                        null,
                        null,
                        null,
                    )?.use { cursor ->
                        if (cursor.moveToFirst()) cursor.getString(0) else null
                    } ?: uri.lastPathSegment ?: if (audio) "audio.mp3" else "image.png"
                    val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                        ?: error(if (audio) "读不到音频内容" else "读不到图片内容")
                    if (audio) {
                        if (bytes.size > 50 * 1024 * 1024) error("音频超过 50 MB")
                        name to bytes
                    } else {
                        // 弱网/大图先压缩再传：手机上原图动辄 5–10MB，上传时间主要花在这里。
                        val weak = WeakNetworkPrefs.isEnabled(context)
                        name to compressForUpload(bytes, weak)
                    }
                }
            }
            if (loaded.isFailure) {
                uploadError = loaded.exceptionOrNull()?.message ?: "读取上传文件失败"
                uploading = false
                return@launch
            }

            val (filename, bytes) = loaded.getOrThrow()
            when (
                val result = ImageUpload.upload(
                    http = uploader,
                    baseUrl = lease.baseUrl,
                    filename = filename,
                    bytes = bytes,
                )
            ) {
                is ImageUploadResult.Success -> {
                    if (target.uploadKind != "audio") {
                        // 新图片是新的蒙版起点，清掉旧图的笔画缓存。
                        val key = "${target.nodeId}:${target.inputName}"
                        maskCache = maskCache - key
                        val preview = withContext(Dispatchers.IO) { decodePreview(bytes) }
                        if (preview != null) {
                            uploadPreviews = uploadPreviews + (key to preview)
                        }
                        val maskSource = withContext(Dispatchers.IO) { decodePreview(bytes, maxSide = 2048) }
                        if (maskSource != null) {
                            maskSources = maskSources + (key to maskSource)
                        }
                    }
                    uploadNoticeKey = "${target.nodeId}:${target.inputName}"
                    uploadNotice = "图片已上传"
                    val nestedParent = target.nestedParentInput
                    if (nestedParent != null) {
                        val base = (overrides[target.nodeId]?.get(nestedParent) as? JsonPrimitive)
                            ?.contentOrNull
                            ?: target.nestedParentValue
                        val updated = base?.let {
                            NestedJsonImages.replace(it, target.nestedPath, result.reference)
                        }
                        if (updated == null) {
                            uploadError = "无法更新内嵌图片字段，原值未修改"
                            uploadNotice = null
                            uploadNoticeKey = null
                        } else {
                            applyOverride(target.nodeId, nestedParent, JsonPrimitive(updated))
                            applyOverride(target.nodeId, target.inputName, JsonPrimitive(result.reference))
                        }
                    } else {
                        applyOverride(
                            target.nodeId,
                            target.inputName,
                            JsonPrimitive(result.reference),
                        )
                    }
                }

                is ImageUploadResult.Failure -> uploadError = result.message
            }
            uploading = false
        }
    }

    fun pickImage(field: WorkflowField) {
        if (uploading) return
        if (state.lease == null) {
            uploadError = "未连接 ComfyUI"
            return
        }
        uploadTarget = field
        picker.launch(if (field.uploadKind == "audio") "audio/*" else "image/*")
    }

    fun currentFieldName(field: WorkflowField): String =
        (overrides[field.nodeId]?.get(field.inputName) as? JsonPrimitive)?.contentOrNull
            ?: (field.value as? JsonPrimitive)?.contentOrNull
            ?: ""

    fun openMaskEditor(field: WorkflowField) {
        if (uploading || maskLoading) return
        val name = currentFieldName(field)
        val key = "${field.nodeId}:${field.inputName}"
        val cached = uploadPreviews[key]
        val source = maskSources[key]
        if (name.isBlank() || cached == null || source == null) {
            // 只有本次从相册选过并上传的图片才有可编辑的本地原图；
            // 直接引用主机上已有文件名时不支持蒙版编辑，避免拿错底图。
            maskUnsupported = true
            return
        }
        maskTarget = field
        maskSource = source
        maskInitial = maskCache[key]
    }

    fun saveMask(image: Bitmap, mask: Bitmap) {
        val field = maskTarget ?: return
        val originalName = currentFieldName(field)
        val sourcePreview = maskSource
        maskCache = maskCache + ("${field.nodeId}:${field.inputName}" to mask)
        maskTarget = null
        maskSource = null
        maskInitial = null
        val lease = state.lease
        if (lease == null) {
            uploadError = "未连接 ComfyUI"
            return
        }
        scope.launch {
            uploading = true
            uploadError = null
            val bytes = withContext(Dispatchers.IO) {
                runCatching {
                    ByteArrayOutputStream().use { output ->
                        if (!image.compress(Bitmap.CompressFormat.PNG, 100, output)) {
                            error("蒙版图片编码失败")
                        }
                        output.toByteArray()
                    }
                }
            }
            if (bytes.isFailure) {
                uploadError = bytes.exceptionOrNull()?.message ?: "蒙版图片编码失败"
                uploading = false
                return@launch
            }
            val baseName = originalName.substringBeforeLast('.', originalName)
            val rawName = if (baseName.endsWith("_mask")) "$baseName.png" else "${baseName}_mask.png"
            val filename = ImageUpload.uniqueFilename(
                rawName,
                System.currentTimeMillis(),
                java.util.Random().nextInt(),
            )
            when (
                val result = ImageUpload.upload(
                    http = uploader,
                    baseUrl = lease.baseUrl,
                    filename = filename,
                    bytes = bytes.getOrThrow(),
                    timeoutMs = 180_000,
                )
            ) {
                is ImageUploadResult.Success -> {
                    val preview = sourcePreview ?: withContext(Dispatchers.IO) { decodePreview(bytes.getOrThrow()) }
                    if (preview != null) {
                        uploadPreviews = uploadPreviews + ("${field.nodeId}:${field.inputName}" to preview)
                    }
                    applyOverride(field.nodeId, field.inputName, JsonPrimitive(result.reference))
                    uploadNoticeKey = "${field.nodeId}:${field.inputName}"
                    uploadNotice = "蒙版已上传：${result.reference}"
                }
                is ImageUploadResult.Failure -> uploadError = result.message
            }
            uploading = false
        }
    }

    fun submit(force: Boolean = false) {
        // 和鸿蒙侧一致：每次提交给保存节点追加唯一后缀，避免工作流前缀不唯一时
        // （例如 ComfyUI 不支持的 %date:...%）后一次产物覆盖前一次。
        // 种子节点：提交前按“每次随机”生成新值，并记住本次实际用了什么。
        val seededOverrides = SeedModeStore.prepareForSubmit(context, overrides, analysis.fields.nodes)
        if (seededOverrides != overrides) overrides = seededOverrides
        val decision = WorkflowDecisions.decide(
            analysis = analysis,
            overrides = seededOverrides,
            runToken = UUID.randomUUID().toString().replace("-", "").take(10),
            // 用户明确开了「忽略本地校验」就按强制模式构建；否则维持原来的严格校验。
            forceSubmit = force || ForceSubmitPrefs.isEnabled(context),
        )
        if (!decision.canSubmit) {
            blockedProblems = decision.problems.ifEmpty {
                listOf(BuildProblem(message = decision.blockReason ?: "工作流还没有就绪"))
            }
            return
        }
        when (val result = decision.build) {
            is PromptBuild.Ready -> {
                // force 走 AI 提交：用户在聊天里点过「应用并提交」，不再弹确认。
                if (decision.warnings.isEmpty() || force) {
                    onSubmit(result.prompt.toString(), decision.name, decision.path)
                    submitFlash = true
                    tab = 1
                } else {
                    pendingReady = result
                }
            }

            is PromptBuild.Blocked -> blockedProblems = decision.problems
        }
    }

    /**
     * 瀑布流提交：跟手动提交走同一套构建，只是把任务打上 `waterfall::` 标记。
     *
     * 标记让这些任务不进 tasks.json（不顶掉历史）、不串到预览页、不弹完成通知；
     * 校验提示不弹窗（连跑时没人会去点确认），构建失败直接返回原因给页面显示。
     */
    fun submitWaterfall(batchId: String): String? {
        val seeded = SeedModeStore.prepareForSubmit(context, overrides, analysis.fields.nodes)
        if (seeded != overrides) overrides = seeded
        val decision = WorkflowDecisions.decide(
            analysis = analysis,
            overrides = seeded,
            runToken = UUID.randomUUID().toString().replace("-", "").take(10),
            forceSubmit = ForceSubmitPrefs.isEnabled(context),
        )
        return when (val build = decision.build) {
            is PromptBuild.Ready -> {
                onSubmit(build.prompt.toString(), decision.name, waterfallPathOf(document.path, batchId))
                null
            }

            is PromptBuild.Blocked ->
                decision.problems.firstOrNull()?.format() ?: (decision.blockReason ?: "工作流还没有就绪")
        }
    }

    // 种子字段被设成「固定」时连跑只会出同一张图，页面上提前提醒一句。
    val waterfallDeterministicSeed = remember(analysis) {
        analysis.fields.nodes.any { node ->
            node.reachable && node.enabled && node.fields.any { field ->
                SeedModeStore.isSeedField(field) && !field.linked &&
                    !SeedModeStore.isEveryRandom(context, node.id)
            }
        }
    }

    val sessionBypassed = state.bypassedNodeIds
    val sessionEnabled = state.enabledNodeIds
    LaunchedEffect(analysis, overrides, enabledGraphOverride, sessionBypassed) {
        AiRuntime.host = object : AiWorkflowHost {
            override fun digest(): AiWorkflowView = AiWorkflowView(
                path = document.path,
                nodes = analysis.fields.nodes.map { node ->
                    AiNode(
                        id = node.id,
                        className = node.type,
                        title = node.title ?: node.displayName,
                        enabled = node.enabled,
                        reachable = node.reachable,
                        graphId = analysis.graphs
                            .firstOrNull { it.nodeIds.contains(node.id) }?.id,
                        fields = node.fields.map { field ->
                            AiField(
                                nodeId = field.nodeId,
                                input = field.inputName,
                                type = field.type,
                                value = field.value,
                                editable = field.widget && !field.linked,
                                options = field.options,
                                fromNode = field.fromNodeId,
                                fromSlot = field.fromSlot,
                            )
                        },
                    )
                },
                graphs = analysis.graphs.map { graph ->
                    AiGraph(
                        id = graph.id,
                        title = graph.title,
                        selected = graph.id in (enabledGraphOverride ?: analysis.selectedGraphIds),
                    )
                },
            )

            override fun editState(): AiEditState =
                AiEditState(overrides, sessionBypassed, sessionEnabled, enabledGraphOverride)

            override fun applyEdit(next: AiEditState): AiApplyResult {
                // 只合并 AI 真正改动的键，保留用户在等待期间的手动修改。
                val merged = overrides.toMutableMap()
                next.overrides.forEach { (nodeId, fields) ->
                    val currentFields = merged[nodeId].orEmpty().toMutableMap()
                    fields.forEach { (name, value) ->
                        if (currentFields[name] != value) currentFields[name] = value
                    }
                    if (currentFields.isNotEmpty()) merged[nodeId] = currentFields
                }
                overrides = merged
                next.graphs?.let { enabledGraphOverride = it }
                val toDisable = next.bypassed - sessionBypassed
                val toEnable = sessionBypassed - next.bypassed
                toDisable.forEach { onSetNodeBypassed(it, false) }
                toEnable.forEach { onSetNodeBypassed(it, true) }
                return AiApplyResult(next, emptyList(), emptyList())
            }

            override fun submitCurrent(): Boolean {
                // AI 的「应用并提交」：允许在用户开了强制提交时绕过本地校验。
                val decision = WorkflowDecisions.decide(
                    analysis = analysis,
                    overrides = overrides,
                    forceSubmit = ForceSubmitPrefs.isEnabled(context),
                )
                if (!decision.canSubmit) return false
                submit(force = true)
                return true
            }

            override fun openWorkflow(path: String): Boolean {
                if (path.isBlank()) return false
                onOpenWorkflow(path)
                return true
            }

            override fun availableWorkflows(): List<String> =
                (state.catalog as? com.comfypilot.core.workflow.WorkflowCatalog.Ready)
                    ?.entries?.map { it.path }?.take(80)
                    ?: emptyList()

            override fun promptGuide(): String {
                val tokens = mutableListOf(document.path, document.name)
                val promptFields = mutableListOf<String>()
                analysis.fields.nodes.forEach { node ->
                    tokens += node.type
                    node.fields.forEach { field ->
                        val input = field.inputName.lowercase()
                        val isLoader = listOf("ckpt", "unet", "checkpoint", "model", "lora", "vae")
                            .any { input.contains(it) }
                        if (isLoader) tokens += field.value?.toString().orEmpty()
                        if (field.widget && (input == "text" || input == "prompt" || input == "positive")) {
                            promptFields += "#${node.id}.${field.inputName}"
                        }
                    }
                }
                return AiGenPrompt.build(tokens, promptFields)
            }

            override fun taskSummary(waitSeconds: Int): String {
                // 提交后确认结果：等到没有活动任务（或超时）再回报，避免模型凭空说"已完成"。
                val deadline = System.currentTimeMillis() +
                    waitSeconds.coerceIn(0, 120) * 1000L
                var tasks: List<com.comfypilot.core.task.PromptTask>
                while (true) {
                    tasks = SessionHost.state.value.tasks.values
                        .sortedByDescending { it.updatedAtMs }
                        .take(3)
                    if (tasks.none { it.isActive }) break
                    if (System.currentTimeMillis() >= deadline) break
                    Thread.sleep(1500)
                }
                return buildJsonArray {
                    tasks.forEach { task ->
                        add(
                            buildJsonObject {
                                put("id", task.id)
                                put("state", task.state::class.simpleName ?: "Unknown")
                                put("percent", task.progress?.percent ?: 0)
                                task.error?.let { put("error", it) }
                                putJsonArray("outputs") {
                                    task.outputs.take(4).forEach { output ->
                                        add(
                                            buildJsonObject {
                                                put("filename", output.filename)
                                                put("type", output.type)
                                            },
                                        )
                                    }
                                }
                            },
                        )
                    }
                }.toString()
            }
        }
    }
    DisposableEffect(document.path) {
        onDispose {
            // 回目录页后仍要能让 AI 切流，不能把宿主清空。
            AiRuntime.host = AiRuntime.fallbackHost
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        Box(modifier = Modifier.padding(horizontal = 18.dp, vertical = 6.dp)) {
            ServerStatsStrip(
                baseUrl = state.lease?.baseUrl,
                monitor = state.monitor,
                localBusy = state.activeTasks.isNotEmpty(),
            )
        }

        if (latestFailure != null && latestFailure.updatedAtMs > dismissedFailureAt) {
            Column(modifier = Modifier.padding(horizontal = 18.dp, vertical = 4.dp)) {
                GlassCard(padding = PaddingValues(12.dp)) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Dot(color = c.err)
                        Text(
                            text = "COMFYUI 报错",
                            color = c.err,
                            fontSize = 9.5.sp,
                            fontFamily = SpectrumMono,
                            letterSpacing = 0.8.sp,
                        )
                        Spacer(Modifier.weight(1f))
                        TopBarAction(text = "关闭", onClick = {
                            dismissedFailureAt = latestFailure.updatedAtMs
                        })
                    }
                    Text(
                        text = latestFailure.error ?: "任务失败",
                        color = c.textMuted,
                        fontSize = 11.5.sp,
                        lineHeight = 16.sp,
                        maxLines = 4,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.padding(top = 4.dp),
                    )
                    TopBarAction(text = "查看任务", onClick = onTasks)
                }
            }
        }

        if (showGraphPicker) {
            val parents = graphs.filter { it.outputNodeIds.isNotEmpty() }
            val childrenByParent = graphs.filter { it.parentId != null }.groupBy { it.parentId }

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 18.dp, vertical = 4.dp)
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(7.dp),
            ) {
                parents.forEach { parent ->
                    GraphSelector(
                        graph = parent,
                        children = childrenByParent[parent.id].orEmpty(),
                        enabled = parent.id in selectedGraphIds,
                        selectedIds = selectedGraphIds,
                        onToggle = { toggleGraph(it) },
                    )
                }
            }
        }

        Box(modifier = Modifier.padding(horizontal = 18.dp, vertical = 6.dp)) {
            SpectrumTabs(
                labels = listOf("输入 (${fields.nodes.sumOf { it.fields.size }})", "预览", "瀑布流"),
                selectedIndex = tab,
                onSelect = { tab = it },
            )
        }

        if (pendingClasses > 0) {
            InlineNote("正在加载节点定义：还差 $pendingClasses 个类")
        }
        if (pendingClasses > 0 || analysis.missingNodeClasses.isNotEmpty()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 18.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "节点定义未加载完成",
                    color = c.textDim,
                    fontSize = 10.5.sp,
                    modifier = Modifier.weight(1f),
                )
                TopBarAction(
                    text = if (retryingNodeDefs) "重试中…" else "重试",
                    onClick = {
                        if (!retryingNodeDefs) {
                            retryingNodeDefs = true
                            Toast.makeText(context, "正在重新加载节点定义…", Toast.LENGTH_SHORT).show()
                            SessionHost.retryNodeDefinitions()
                        }
                    },
                )
            }
        }
        if (uploading) {
            InlineNote("正在上传文件…")
        }
        uploadError?.let { message ->
            Column(modifier = Modifier.padding(horizontal = 18.dp, vertical = 2.dp)) {
                Text(
                    text = "上传失败：$message",
                    color = c.err,
                    fontSize = 11.sp,
                )
                TopBarAction(text = "知道了", onClick = { uploadError = null })
            }
        }
        if (fields.problems.isNotEmpty()) {
            Column(modifier = Modifier.padding(horizontal = 18.dp, vertical = 4.dp)) {
                GlassCard(padding = PaddingValues(11.dp)) {
                    fields.problems.forEach { problem ->
                        Text(
                            text = problem.format(),
                            color = c.err,
                            fontSize = 11.sp,
                            lineHeight = 16.sp,
                        )
                    }
                }
            }
        }

        AnimatedContent(
            targetState = tab,
            transitionSpec = {
                (fadeIn(tween(170)) + slideInHorizontally(tween(200)) { offset -> offset / 14 })
                    .togetherWith(fadeOut(tween(120)))
            },
            label = "detail-tab",
            modifier = Modifier.weight(1f).fillMaxWidth(),
        ) { current ->
            if (current == 0) {
                InputPane(
                    sections = graphSections,
                    restNodes = restNodes,
                    pinnedNodes = graphPlan.pinnedNodes,
                    sharedNodes = sharedNodes,
                    sharedOwnerTitles = graphPlan.sharedOwnerTitles,
                    sharedExpanded = sharedExpanded,
                    onToggleShared = { sharedExpanded = !sharedExpanded },
                    expanded = expanded,
                    expandedChildGraphs = expandedChildGraphs,
                    restExpanded = restExpanded,
                    overrides = overrides,
                    listState = listState,
            jumpNodeId = jumpNodeId,
            onJumpHandled = { jumpNodeId = null },
                    disabledNodeIds = disabledNodeIds,
                    pinnedNodeIds = pinnedNodeIds,
                    hiddenNodeIds = hiddenNodeIds,
                    hiddenNodes = hiddenNodes,
                    hiddenExpanded = hiddenExpanded,
                    onToggleHiddenGroup = { hiddenExpanded = !hiddenExpanded },
                    onToggleHidden = ::requestToggleHidden,
                    notes = nodeNotes,
                    previews = uploadPreviews,
                    selectedGraphIds = selectedGraphIds,
                    collapsedSubgraphs = collapsedSubgraphs,
                    onToggleSubgraph = { tag ->
                        collapsedSubgraphs = if (tag in collapsedSubgraphs) {
                            collapsedSubgraphs - tag
                        } else {
                            collapsedSubgraphs + tag
                        }
                    },
                    onEditNote = { target ->
                        noteTarget = target
                        noteDraft = nodeNotes[target.id].orEmpty()
                    },
                    onToggle = ::toggleNode,
                    onTogglePin = ::togglePin,
                    onToggleBypass = ::toggleBypass,
                    onToggleChildGraph = { id ->
                        expandedChildGraphs = if (id in expandedChildGraphs) {
                            expandedChildGraphs - id
                        } else {
                            expandedChildGraphs + id
                        }
                    },
                    onToggleGraph = ::toggleGraph,
                    onToggleRest = { restExpanded = !restExpanded },
                    onOverride = ::applyOverride,
                    onPickImage = ::pickImage,
                    onEditMask = ::openMaskEditor,
                    uploadNoticeKey = uploadNoticeKey,
                    uploadNotice = uploadNotice,
                )
            } else if (current == 1) {
                PreviewPane(
                    state = state,
                    workflowPath = document.path,
                    onCancel = onCancel,
                    onTasks = onTasks,
                )
            } else {
                WaterfallPane(
                    state = state,
                    workflowPath = document.path,
                    auto = waterfallAuto,
                    onAutoChange = { waterfallAuto = it },
                    deterministicSeed = waterfallDeterministicSeed,
                    target = waterfallTarget,
                    remaining = waterfallRemaining,
                    onTargetChange = { waterfallTarget = it },
                    onRemainingChange = { waterfallRemaining = it },
                    onSubmit = ::submitWaterfall,
                    onCancel = onCancel,
                    preview = state.preview,
                    batchId = waterfallBatchId,
                    onBatchChange = { waterfallBatchId = it },
                )
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                // 背景铺到导航条下面；windowInsetsPadding 把按钮顶回原来的位置，
                // 效果是"底栏变高、按钮不动"，而不是整条下移。
                .background(c.background.copy(alpha = 0.86f))
                .windowInsetsPadding(WindowInsets.navigationBars),
        ) {
            Box(modifier = Modifier.fillMaxWidth().height(1.dp).background(c.border))
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 18.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                blockReason?.let { reason ->
                    Text(
                        text = reason,
                        color = c.err,
                        fontSize = 10.5.sp,
                        lineHeight = 15.sp,
                    )
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    GraphIconButton(onClick = { graphOpen = true })
                    GhostButton(
                        text = "全部节点",
                        onClick = { sheetVisible = true },
                        height = 42.dp,
                    )
                    Spacer(Modifier.weight(1f))
                    Text(
                        text = "${fields.nodes.count { it.reachable }} 个会提交",
                        color = c.textDim,
                        fontSize = 9.5.sp,
                        fontFamily = SpectrumMono,
                        textAlign = TextAlign.End,
                    )
                    GradientButton(
                        text = if (submitFlash) "已提交 ✓" else "提交任务",
                        onClick = ::submit,
                        enabled = canSubmit,
                        height = 44.dp,
                    )
                }
            }
        }
    }

    if (graphOpen) {
        NodeGraphDialog(
            raw = document.raw,
            nodeViews = fields.nodes.associateBy { it.id },
            nodeEnabled = fields.nodes.associate { it.id to (it.mode == 0) },
            removedLinkIds = removedLinks,
            onRemoveLink = { linkId -> removedLinks = removedLinks + linkId },
            linkOverrides = linkOverrides,
            onAddLink = { override ->
                linkOverrides = linkOverrides.filterNot {
                    it.nodeId == override.nodeId && it.inputName == override.inputName
                } + override
            },
            onToggleNode = { nodeId, enabled ->
                onSetNodeBypassed(nodeId, !enabled)
            },
            onJumpToNode = { nodeId ->
                graphOpen = false
                jumpNodeId = nodeId
                expandedOverride = expanded + nodeId
            },
            // 生效模式为 normal 的节点都算"亮"：Note/Label 这类提示节点虽然不参与执行，
            // 也应该保持正常颜色；只有所在节点图被关闭时才变灰。
            activeNodeIds = fields.nodes.filter { it.mode == 0 }.map { it.id }.toSet(),
            disabledNodeIds = disabledNodeIds,
            onDismiss = { graphOpen = false },
        )
    }

    noteTarget?.let { target ->
        SpectrumDialog(
            title = "节点备注",
            onDismiss = { noteTarget = null },
            confirmText = "保存",
            onConfirm = {
                val label = noteDraft.trim()
                val updated = if (label.isEmpty()) nodeNotes - target.id else nodeNotes + (target.id to label)
                nodeNotes = updated
                noteStore.save(hostScope, document.path, updated)
                noteTarget = null
            },
            dismissText = "取消",
        ) {
            Text(
                text = "只保存在本机，用于卡片和「全部节点」里的显示名。",
                color = Spectrum.colors.textDim,
                fontSize = 11.sp,
            )
            SpectrumTextField(
                value = noteDraft,
                onValueChange = { noteDraft = it },
                placeholder = target.displayName,
                mono = false,
            )
            if (nodeNotes.containsKey(target.id)) {
                GhostButton(
                    text = "清除备注",
                    onClick = {
                        val updated = nodeNotes - target.id
                        nodeNotes = updated
                        noteStore.save(hostScope, document.path, updated)
                        noteTarget = null
                    },
                    height = 34.dp,
                )
            }
        }
    }
    pendingHideNodeId?.let { nodeId ->
        SpectrumDialog(
            title = "隐藏节点",
            onDismiss = { pendingHideNodeId = null },
            confirmText = "隐藏",
            onConfirm = {
                hiddenNodeStore.acknowledgeNotice()
                pendingHideNodeId = null
                toggleHidden(nodeId)
            },
            dismissText = "取消",
        ) {
            Text(
                text = "隐藏只影响本机列表显示，不会关闭节点，也不会改变提交内容。\n\n隐藏后的卡片会收在列表底部的「已隐藏」区域，可随时点图标恢复。",
                color = Spectrum.colors.textMuted,
                fontSize = 12.sp,
                lineHeight = 18.sp,
            )
        }
    }

    bypassConfirm?.let { confirm ->
        SpectrumDialog(
            title = "关闭节点",
            onDismiss = { bypassConfirm = null },
            confirmText = "仍要关闭",
            onConfirm = {
                onSetNodeBypassed(confirm.node.id, true)
                bypassConfirm = null
            },
            dismissText = "取消",
        ) {
            Text(
                text = "关闭该节点可能导致工作流无法运行，是否确认关闭",
                color = c.textMuted,
                fontSize = 12.sp,
                lineHeight = 18.sp,
            )
            confirm.reason?.takeIf { it.isNotBlank() }?.let { reason ->
                Text(
                    text = reason,
                    color = c.err,
                    fontSize = 11.sp,
                    lineHeight = 16.sp,
                )
            }
        }
    }
    if (maskLoading) {
        Dialog(onDismissRequest = {}) {
            GlassCard(padding = PaddingValues(18.dp)) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    CircularProgressIndicator(modifier = Modifier.size(22.dp), strokeWidth = 2.dp, color = c.accent)
                    Text("正在读取原图…", color = c.textMuted, fontSize = 12.sp)
                }
            }
        }
    }
    maskSource?.let { source ->
        MaskEditorDialog(
            image = source,
            initialMask = maskInitial,
            onDismiss = {
                maskTarget = null
                maskSource = null
                maskInitial = null
                maskError = null
            },
            onSave = ::saveMask,
        )
    }

    if (maskUnsupported) {
        SpectrumDialog(
            title = "无法编辑蒙版",
            onDismiss = { maskUnsupported = false },
            confirmText = "知道了",
            onConfirm = { maskUnsupported = false },
            dismissText = null,
        ) {
            Text(
                text = "当前图片是直接使用主机上的文件名，本次没有上传原图。\n\n请先点击「更换图片」上传一张图片，再编辑蒙版。",
                color = c.textMuted,
                fontSize = 12.sp,
                lineHeight = 18.sp,
            )
        }
    }
    if (sheetVisible) {
        val sheetNodes = remember(fields.nodes, sheetQuery, sheetTraits, nodeNotes) {
            val typeFilters = sheetTraits - NodeTrait.NeedsInput
            fields.nodes.filter { node ->
                val traits = WorkflowNodeTraits.of(node)
                val typeOk = typeFilters.isEmpty() || typeFilters.any { it in traits }
                val needsOk = NodeTrait.NeedsInput !in sheetTraits || NodeTrait.NeedsInput in traits
                typeOk && needsOk && WorkflowNodeTraits.matches(node, sheetQuery, nodeNotes[node.id])
            }
        }
        ModalBottomSheet(
            onDismissRequest = { sheetVisible = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = c.dialog,
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 18.dp, end = 18.dp, top = 4.dp, bottom = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "全部节点",
                    color = c.text,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                )
                Text(
                    text = "${sheetNodes.size} / ${fields.nodes.size}",
                    color = c.textDim,
                    fontSize = 10.sp,
                    fontFamily = SpectrumMono,
                    modifier = Modifier.padding(start = 8.dp),
                )
                Spacer(Modifier.weight(1f))
                TopBarAction(text = "关闭", onClick = { sheetVisible = false })
            }
            Box(modifier = Modifier.padding(horizontal = 18.dp)) {
                SpectrumTextField(
                    value = sheetQuery,
                    onValueChange = { sheetQuery = it },
                    placeholder = "搜索名称、类型、#id、备注",
                    mono = false,
                )
            }
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 18.dp, vertical = 8.dp)
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                listOf(
                    NodeTrait.Image to "图像输入",
                    NodeTrait.Text to "文本输入",
                    NodeTrait.Number to "数值输入",
                    NodeTrait.NeedsInput to "待填写",
                ).forEach { (trait, label) ->
                    SpectrumChip(
                        text = label,
                        selected = trait in sheetTraits,
                        onClick = {
                            sheetTraits = if (trait in sheetTraits) sheetTraits - trait else sheetTraits + trait
                        },
                    )
                }
            }
            LazyColumn(modifier = Modifier.fillMaxHeight(0.66f)) {
                items(sheetNodes, key = { it.id }) { node ->
                    val note = nodeNotes[node.id]
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                expandedOverride = (expanded + node.id)
                                tab = 0
                                sheetVisible = false
                                // 统一走 jumpNodeId：隐藏节点不在 orderedNodes 里，
                                // 列表侧会先展开「已隐藏」区再滚动。
                                jumpNodeId = node.id
                            }
                            .padding(horizontal = 18.dp, vertical = 11.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = "#${node.id} ${note ?: node.displayName}",
                                color = c.text,
                                fontSize = 12.5.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = if (note != null) "${node.type} · ${node.displayName}" else node.type,
                                color = c.textDim,
                                fontSize = 9.5.sp,
                                fontFamily = SpectrumMono,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        val stateLabel = when {
                            node.missing -> "缺少定义"
                            !node.enabled -> "已关闭"
                            node.id in disabledNodeIds -> "未启用"
                            !node.reachable -> "不会提交"
                            else -> "${node.fields.size} 个输入"
                        }
                        Text(
                            text = stateLabel,
                            color = c.textDim,
                            fontSize = 10.sp,
                            fontFamily = SpectrumMono,
                        )
                    }
                    HorizontalDivider(color = c.border, thickness = 1.dp)
                }
            }
        }
    }

    blockedProblems?.let { problems ->
        SpectrumDialog(
            title = "不能提交",
            onDismiss = { blockedProblems = null },
            confirmText = "知道了",
            onConfirm = { blockedProblems = null },
        ) {
            Column(
                modifier = Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                problems.forEach { problem ->
                    Text(
                        text = "· ${problem.format()}",
                        color = c.textMuted,
                        fontSize = 12.sp,
                        lineHeight = 17.sp,
                    )
                }
            }
        }
    }

    pendingReady?.let { ready ->
        SpectrumDialog(
            title = "提交前确认",
            onDismiss = { pendingReady = null },
            confirmText = "仍然提交",
            onConfirm = {
                val json = ready.prompt.toString()
                pendingReady = null
                onSubmit(json, document.name, document.path)
                submitFlash = true
                tab = 1
            },
            dismissText = "取消",
        ) {
            Column(
                modifier = Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text("以下提示不会阻止提交：", color = c.textDim, fontSize = 11.sp)
                ready.warnings.forEach { warning ->
                    Text(
                        text = "· $warning",
                        color = c.textMuted,
                        fontSize = 12.sp,
                        lineHeight = 17.sp,
                    )
                }
            }
        }
    }
}

@Composable
private fun InlineNote(text: String) {
    val c = Spectrum.colors
    Row(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        CircularProgressIndicator(
            modifier = Modifier.size(13.dp),
            color = c.accent,
            strokeWidth = 1.5.dp,
        )
        Text(text = text, color = c.textDim, fontSize = 10.5.sp)
    }
}

@Composable
private fun InputPane(
    sections: List<GraphSection>,
    restNodes: List<WorkflowNodeView>,
    pinnedNodes: List<WorkflowNodeView>,
    sharedNodes: List<WorkflowNodeView>,
    sharedOwnerTitles: List<String>,
    sharedExpanded: Boolean,
    onToggleShared: () -> Unit,
    expanded: Set<Int>,
    expandedChildGraphs: Set<String>,
    restExpanded: Boolean,
    overrides: Map<Int, Map<String, JsonElement>>,
    listState: LazyListState,
    jumpNodeId: Int?,
    onJumpHandled: () -> Unit,
    disabledNodeIds: Set<Int>,
    pinnedNodeIds: Set<Int>,
    hiddenNodeIds: Set<Int>,
    hiddenNodes: List<WorkflowNodeView>,
    hiddenExpanded: Boolean,
    onToggleHiddenGroup: () -> Unit,
    onToggleHidden: (Int) -> Unit,
    notes: Map<Int, String>,
    previews: Map<String, Bitmap>,
    selectedGraphIds: Set<String>,
    collapsedSubgraphs: Set<String>,
    onToggleSubgraph: (String) -> Unit,
    onToggle: (Int) -> Unit,
    onEditNote: (WorkflowNodeView) -> Unit,
    onTogglePin: (Int) -> Unit,
    onToggleBypass: (WorkflowNodeView) -> Unit,
    onToggleChildGraph: (String) -> Unit,
    onToggleGraph: (WorkflowGraph) -> Unit,
    onToggleRest: () -> Unit,
    onOverride: (Int, String, JsonElement) -> Unit,
    onPickImage: (WorkflowField) -> Unit,
    onEditMask: (WorkflowField) -> Unit,
    uploadNoticeKey: String?,
    uploadNotice: String?,
) {
    val c = Spectrum.colors
    val rows = remember(
        sections,
        restNodes,
        pinnedNodes,
        sharedNodes,
        sharedOwnerTitles,
        sharedExpanded,
        hiddenNodes,
        expandedChildGraphs,
        restExpanded,
        hiddenExpanded,
        selectedGraphIds,
        collapsedSubgraphs,
    ) {
        fun MutableList<InputRow>.appendNodes(nodes: List<WorkflowNodeView>, nested: Boolean) {
            var last: String? = null
            nodes.forEach { node ->
                val tag = node.subgraph
                if (tag != null && tag != last) {
                    add(
                        InputRow.SubgraphRow(
                            tag = tag,
                            count = nodes.count { it.subgraph == tag },
                            widgets = node.subgraphWidgets,
                            collapsed = tag in collapsedSubgraphs,
                        ),
                    )
                }
                last = tag
                if (tag == null || tag !in collapsedSubgraphs) add(InputRow.NodeRow(node, nested = nested))
            }
        }
        buildList {
            if (pinnedNodes.isNotEmpty()) {
                add(
                    InputRow.PinnedRow(
                        count = pinnedNodes.size,
                        submitCount = pinnedNodes.count { it.reachable },
                    )
                )
                appendNodes(pinnedNodes, nested = false)
            }
            if (sharedNodes.isNotEmpty()) {
                add(
                    InputRow.SharedRow(
                        count = sharedNodes.size,
                        submitCount = sharedNodes.count { it.reachable },
                        owners = sharedOwnerTitles,
                        expanded = sharedExpanded,
                    )
                )
                if (sharedExpanded) appendNodes(sharedNodes, nested = false)
            }
            sections.forEachIndexed { index, section ->
                add(
                    InputRow.Header(
                        graph = section.graph,
                        nodeCount = section.memberCount,
                        submitCount = section.submitCount,
                        sharedCount = section.sharedCount,
                        pinnedCount = section.pinnedCount,
                        enabled = section.graph.id in selectedGraphIds,
                        first = index == 0 && pinnedNodes.isEmpty() && sharedNodes.isEmpty(),
                    )
                )
                appendNodes(section.nodes, nested = false)
                section.children.forEach { child ->
                    val open = child.graph.id in expandedChildGraphs
                    add(
                        InputRow.ChildRow(
                            graph = child.graph,
                            nodeCount = child.nodes.size,
                            enabled = child.graph.id in selectedGraphIds,
                            expanded = open,
                        )
                    )
                    if (open) appendNodes(child.nodes, nested = true)
                }
            }
            if (restNodes.isNotEmpty()) {
                add(
                    InputRow.RestRow(
                        count = restNodes.size,
                        reachable = restNodes.count { it.reachable },
                        expanded = restExpanded,
                    )
                )
                if (restExpanded) appendNodes(restNodes, nested = false)
            }
            if (hiddenNodes.isNotEmpty()) {
                add(InputRow.HiddenRow(count = hiddenNodes.size, expanded = hiddenExpanded))
                if (hiddenExpanded) appendNodes(hiddenNodes, nested = false)
            }
        }
    }


    // 从节点图点「跳转」：展开目标节点并滚动到它那一行。
    LaunchedEffect(jumpNodeId, rows, hiddenExpanded) {
        val target = jumpNodeId ?: return@LaunchedEffect
        if (target in hiddenNodeIds && !hiddenExpanded) {
            onToggleHiddenGroup()
            return@LaunchedEffect
        }
        if (rows.none { it is InputRow.NodeRow && it.node.id == target }) {
            // 目标被折叠分区隐藏：先展开对应分区，等 rows 变化后本次 effect
            // 会用仍然保留的 jumpNodeId 重新定位。搜索列表和节点图跳转共用这里。
            if (sharedNodes.any { it.id == target } && !sharedExpanded) {
                onToggleShared()
                return@LaunchedEffect
            }
            if (restNodes.any { it.id == target } && !restExpanded) {
                onToggleRest()
                return@LaunchedEffect
            }
            val targetNode = (
                sections.flatMap { section ->
                    section.nodes + section.children.flatMap { it.nodes }
                } + restNodes + sharedNodes + pinnedNodes + hiddenNodes
                ).firstOrNull { it.id == target }
            val subgraphTag = targetNode?.subgraph
            if (subgraphTag != null && subgraphTag in collapsedSubgraphs) {
                onToggleSubgraph(subgraphTag)
                return@LaunchedEffect
            }
            sections.forEach { section ->
                section.children.forEach { child ->
                    if (child.graph.id !in expandedChildGraphs && child.nodes.any { it.id == target }) {
                        onToggleChildGraph(child.graph.id)
                        return@LaunchedEffect
                    }
                }
            }
        }
        val index = rows.indexOfFirst { it is InputRow.NodeRow && it.node.id == target }
        if (index >= 0) {
            listState.animateScrollToItem(index)
        }
        onJumpHandled()
    }

    if (sections.isEmpty() && restNodes.isEmpty() && sharedNodes.isEmpty() && pinnedNodes.isEmpty()) {
        Box(modifier = Modifier.fillMaxSize().padding(18.dp)) {
            Text(
                text = "这个工作流没有可编辑的节点输入。",
                color = c.textMuted,
                fontSize = 12.5.sp,
            )
        }
        return
    }

    LazyColumn(
        state = listState,
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(horizontal = 18.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(9.dp),
    ) {
        items(rows, key = { it.key }) { row ->
            Box(modifier = Modifier.animateItem()) {
            when (row) {
                is InputRow.Header -> SectionHeader(row)
                is InputRow.PinnedRow -> PinnedHeader(row)
                is InputRow.SharedRow -> SharedHeader(row = row, onClick = onToggleShared)
                is InputRow.SubgraphRow -> SubgraphHeader(row, onClick = { onToggleSubgraph(row.tag) })
                is InputRow.ChildRow -> ChildGraphRow(
                    row = row,
                    onToggleExpand = { onToggleChildGraph(row.graph.id) },
                    onToggleEnabled = { onToggleGraph(row.graph) },
                )
                is InputRow.RestRow -> RestHeader(row = row, onClick = onToggleRest)
                is InputRow.HiddenRow -> HiddenHeader(row = row, onClick = onToggleHiddenGroup)
                is InputRow.NodeRow -> NodeInputCard(
                    node = row.node,
                    expanded = row.node.id in expanded,
                    nested = row.nested,
                    overrides = overrides[row.node.id].orEmpty(),
                    graphDisabled = row.node.id in disabledNodeIds,
                    pinned = row.node.id in pinnedNodeIds,
                    hidden = row.node.id in hiddenNodeIds,
                    label = notes[row.node.id],
                    previews = previews,
                    onToggle = { onToggle(row.node.id) },
                    onTogglePin = { onTogglePin(row.node.id) },
                    onToggleHidden = { onToggleHidden(row.node.id) },
                    onToggleBypass = { onToggleBypass(row.node) },
                    onEditNote = { onEditNote(row.node) },
                    onChange = onOverride,
                    onPickImage = onPickImage,
                    onEditMask = if (row.node.maskEditable && row.node.reachable && row.node.enabled) {
                        onEditMask
                    } else {
                        null
                    },
                    uploadNoticeKey = uploadNoticeKey,
                    uploadNotice = uploadNotice,
                )
            }
            }
        }
    }
}

@Composable
private fun GraphSelector(
    graph: WorkflowGraph,
    children: List<WorkflowGraph>,
    enabled: Boolean,
    selectedIds: Set<String>,
    onToggle: (WorkflowGraph) -> Unit,
) {
    val c = Spectrum.colors
    var open by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(50)
    Box {
        Row(
            modifier = Modifier
                .clip(shape)
                .then(
                    if (enabled) {
                        Modifier.background(c.gradientBrush())
                    } else {
                        Modifier.background(c.card).border(1.dp, c.border, shape)
                    },
                ),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(
                modifier = Modifier
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                    ) { onToggle(graph) }
                    .padding(
                        start = 13.dp,
                        end = if (children.isEmpty()) 13.dp else 9.dp,
                        top = 7.dp,
                        bottom = 7.dp,
                    ),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = graph.title,
                    color = if (enabled) c.accentInk else c.textMuted,
                    fontSize = 11.5.sp,
                    fontWeight = if (enabled) FontWeight.SemiBold else FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            if (children.isNotEmpty()) {
                Box(
                    modifier = Modifier
                        .width(1.dp)
                        .height(16.dp)
                        .background(if (enabled) c.accentInk.copy(alpha = 0.3f) else c.border),
                )
                Box(
                    modifier = Modifier
                        .width(28.dp)
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                        ) { open = !open }
                        .padding(vertical = 9.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = if (open) "▴" else "▾",
                        color = if (enabled) c.accentInk.copy(alpha = 0.85f) else c.textDim,
                        fontSize = 9.sp,
                    )
                }
            }
        }
        if (children.isNotEmpty() && open) {
            Popup(
                popupPositionProvider = remember { DropdownBelowAnchor() },
                onDismissRequest = { open = false },
                properties = PopupProperties(focusable = true),
            ) {
                // 面板从按钮下沿展开：淡入 + 轻微缩放，避免"啪"地出现。
                val appear = remember { Animatable(0f) }
                LaunchedEffect(Unit) { appear.animateTo(1f, tween(150)) }
                Box(
                    modifier = Modifier.graphicsLayer {
                        alpha = appear.value
                        val scale = 0.96f + 0.04f * appear.value
                        scaleX = scale
                        scaleY = scale
                        transformOrigin = TransformOrigin(0.5f, 0f)
                    },
                ) {
                    DropdownPanel(
                        title = graph.title,
                        children = children,
                        selectedIds = selectedIds,
                        onToggle = onToggle,
                    )
                }
            }
        }
    }
}

@Composable
private fun DropdownPanel(
    title: String,
    children: List<WorkflowGraph>,
    selectedIds: Set<String>,
    onToggle: (WorkflowGraph) -> Unit,
) {
    val c = Spectrum.colors
    val shape = RoundedCornerShape(18.dp)
    Column(
        modifier = Modifier
            .width(256.dp)
            .shadow(
                elevation = 22.dp,
                shape = shape,
                ambientColor = Color.Black.copy(alpha = 0.30f),
                spotColor = Color.Black.copy(alpha = 0.45f),
            )
            .clip(shape)
            .background(c.dialog)
            .border(1.dp, c.border, shape)
            .padding(vertical = 6.dp),
    ) {
        Text(
            text = "子节点图 · $title",
            color = c.textDim,
            fontSize = 9.sp,
            fontFamily = SpectrumMono,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 6.dp),
        )
        Column(
            modifier = Modifier
                .heightIn(max = 290.dp)
                .verticalScroll(rememberScrollState()),
        ) {
            children.forEachIndexed { index, child ->
                if (index > 0) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 14.dp)
                            .height(1.dp)
                            .background(c.border.copy(alpha = 0.7f)),
                    )
                }
                GraphMenuRow(
                    title = child.title,
                    subtitle = "${child.nodeIds.size} 个节点 · 参考图槽位",
                    checked = child.id in selectedIds,
                    onCheck = { onToggle(child) },
                )
            }
        }
    }
}

@Composable
private fun GraphMenuRow(
    title: String,
    subtitle: String,
    checked: Boolean,
    onCheck: () -> Unit,
    indent: Boolean = true,
) {
    val c = Spectrum.colors
    val shape = RoundedCornerShape(12.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 6.dp)
            .clip(shape)
            .background(if (checked) c.accentSoft else Color.Transparent)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = onCheck,
            )
            .padding(start = 10.dp, end = 10.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box(
            modifier = Modifier.width(18.dp).height(18.dp),
            contentAlignment = Alignment.Center,
        ) {
            if (checked) CheckGlyph(c.ok)
        }
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = if (indent) "└ $title" else title,
                color = if (checked) c.text else c.textMuted,
                fontSize = 12.5.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = subtitle,
                color = c.textDim,
                fontSize = 9.5.sp,
                fontFamily = SpectrumMono,
                modifier = Modifier.padding(top = 2.dp),
            )
        }
    }
}

@Composable
private fun CheckGlyph(color: Color) {
    Canvas(modifier = Modifier.size(15.dp)) {
        val w = size.width
        val h = size.height
        val stroke = w * 0.17f
        drawLine(
            color = color,
            start = Offset(w * 0.16f, h * 0.55f),
            end = Offset(w * 0.42f, h * 0.80f),
            strokeWidth = stroke,
            cap = StrokeCap.Round,
        )
        drawLine(
            color = color,
            start = Offset(w * 0.42f, h * 0.80f),
            end = Offset(w * 0.86f, h * 0.24f),
            strokeWidth = stroke,
            cap = StrokeCap.Round,
        )
    }
}

private class DropdownBelowAnchor : PopupPositionProvider {
    override fun calculatePosition(
        anchorBounds: IntRect,
        windowSize: IntSize,
        layoutDirection: LayoutDirection,
        popupContentSize: IntSize,
    ): IntOffset {
        val maxX = (windowSize.width - popupContentSize.width).coerceAtLeast(0)
        val x = anchorBounds.left.coerceIn(0, maxX)
        val below = anchorBounds.bottom + 6
        val y = if (below + popupContentSize.height <= windowSize.height) {
            below
        } else {
            (anchorBounds.top - 6 - popupContentSize.height).coerceAtLeast(0)
        }
        return IntOffset(x, y)
    }
}
internal data class GraphSection(
    val graph: WorkflowGraph,
    val nodes: List<WorkflowNodeView>,
    val children: List<GraphChild>,
    /** 该图原本包含的可见节点数，包含被提到顶部共享分区展示的节点。 */
    val memberCount: Int,
    val submitCount: Int,
    val sharedCount: Int,
    val pinnedCount: Int,
)

/** 按顺序认领图中的节点；已被前面分区展示的节点不再重复出现。 */
internal fun claimGraphNodesOnce(
    graph: WorkflowGraph,
    orderedNodes: List<WorkflowNodeView>,
    claimedNodeIds: MutableSet<Int>,
): List<WorkflowNodeView> =
    orderedNodes.filter { it.id in graph.nodeIds && claimedNodeIds.add(it.id) }

internal data class GraphSectionsPlan(
    val sections: List<GraphSection>,
    val pinnedNodes: List<WorkflowNodeView>,
    val sharedNodes: List<WorkflowNodeView>,
    val sharedOwnerTitles: List<String>,
)

/**
 * 把节点分到“共享节点”和互不重复的图分区。
 *
 * 置顶且会提交的节点统一提到最前（优先级高于共享分区），其余共享节点放到
 * 顶部共享分区，普通分区只放独有节点；memberCount 仍按图原始成员统计，
 * 供标题显示。
 */
internal fun planGraphSections(
    graphs: List<WorkflowGraph>,
    orderedNodes: List<WorkflowNodeView>,
    selectedGraphIds: Set<String>,
    pinnedNodeIds: Set<Int> = emptySet(),
): GraphSectionsPlan {
    val parentGraphs = graphs.filter { it.parentId == null }
    val pinnedNodes = orderedNodes.filter { it.orderReachable && it.id in pinnedNodeIds }
    val pinnedVisibleIds = pinnedNodes.mapTo(mutableSetOf()) { it.id }
    val visibleIds = orderedNodes.mapTo(mutableSetOf()) { it.id }
    val ownersByNode = linkedMapOf<Int, MutableList<WorkflowGraph>>()
    parentGraphs.forEach { graph ->
        graph.nodeIds.forEach { id ->
            if (id in visibleIds) ownersByNode.getOrPut(id) { mutableListOf() }.add(graph)
        }
    }
    val sharedNodeIds = ownersByNode.filterValues { it.size > 1 }.keys.toSet()
    // 置顶共享节点已经进入最前面的置顶分区，不再在共享分区重复出现。
    val sharedNodes = orderedNodes.filter { it.id in sharedNodeIds && it.id !in pinnedVisibleIds }
    val visibleSharedIds = sharedNodes.mapTo(mutableSetOf()) { it.id }
    val sharedOwnerTitles = parentGraphs
        .filter { graph -> graph.nodeIds.any { it in visibleSharedIds } }
        .map { it.title }
        .distinct()
    val childrenByParent = graphs.filter { it.parentId != null }.groupBy { it.parentId }
    val (enabledParents, disabledParents) = parentGraphs.partition { it.id in selectedGraphIds }
    val visibleByGraph = graphs.associate { graph ->
        graph.id to orderedNodes.filter { it.id in graph.nodeIds }
    }
    val claimedNodeIds = (pinnedVisibleIds + visibleSharedIds).toMutableSet()
    val sections = (enabledParents + disabledParents).map { parent ->
        val members = visibleByGraph[parent.id].orEmpty()
        GraphSection(
            graph = parent,
            nodes = claimGraphNodesOnce(parent, orderedNodes, claimedNodeIds),
            children = childrenByParent[parent.id].orEmpty().map { child ->
                GraphChild(
                    graph = child,
                    nodes = claimGraphNodesOnce(child, orderedNodes, claimedNodeIds),
                )
            },
            memberCount = members.size,
            submitCount = members.count { it.reachable },
            sharedCount = members.count { it.id in visibleSharedIds },
            pinnedCount = members.count { it.id in pinnedVisibleIds },
        )
    }
    return GraphSectionsPlan(sections, pinnedNodes, sharedNodes, sharedOwnerTitles)
}

/** 等待用户确认的"关闭节点"操作，以及共享层给出的破坏原因。 */
private data class BypassConfirm(
    val node: WorkflowNodeView,
    val reason: String?,
)

internal data class GraphChild(
    val graph: WorkflowGraph,
    val nodes: List<WorkflowNodeView>,
)

private sealed interface InputRow {
    val key: String

    data class Header(
        val graph: WorkflowGraph,
        val nodeCount: Int,
        val submitCount: Int,
        val sharedCount: Int,
        val pinnedCount: Int,
        val enabled: Boolean,
        val first: Boolean,
    ) : InputRow {
        override val key: String = "h:${graph.id}"
    }

    /** 置顶且可达的节点：优先级最高，固定显示在共享分区和图分区之前。 */
    data class PinnedRow(
        val count: Int,
        val submitCount: Int,
    ) : InputRow {
        override val key: String = "h:pinned"
    }

    /** 多个输出图共用的节点：只展示一次，放在所有图分区之前。 */
    data class SharedRow(
        val count: Int,
        val submitCount: Int,
        val owners: List<String>,
        val expanded: Boolean,
    ) : InputRow {
        override val key: String = "h:shared"
    }

    data class ChildRow(
        val graph: WorkflowGraph,
        val nodeCount: Int,
        val enabled: Boolean,
        val expanded: Boolean,
    ) : InputRow {
        override val key: String = "c:${graph.id}"
    }

    data class RestRow(val count: Int, val reachable: Int, val expanded: Boolean) : InputRow {
        override val key: String = "h:rest"
    }

    /** 被隐藏的节点统一折叠在列表最下面。 */
    data class HiddenRow(val count: Int, val expanded: Boolean) : InputRow {
        override val key: String = "h:hidden"
    }

    /** 子图展开出来的一簇节点：可折叠的分区头。 */
    data class SubgraphRow(
        val tag: String,
        val count: Int,
        val widgets: String?,
        val collapsed: Boolean,
    ) : InputRow {
        override val key: String = "s:$tag"
    }

    data class NodeRow(val node: WorkflowNodeView, val nested: Boolean) : InputRow {
        override val key: String = "n:${node.id}"
    }
}

@Composable
private fun SubgraphHeader(row: InputRow.SubgraphRow, onClick: () -> Unit) {
    val c = Spectrum.colors
    // 跟 SectionHeader 一个层级：不要独立卡片，避免在列表里像多出来一张卡。
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onClick() }
            .padding(start = 2.dp, top = 6.dp, bottom = 1.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(
            text = if (row.collapsed) "▸" else "▾",
            color = c.textDim,
            fontSize = 9.sp,
            fontFamily = SpectrumMono,
        )
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = "子图 ${row.tag}",
                color = c.textMuted,
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = 0.4.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (!row.widgets.isNullOrBlank()) {
                Text(
                    text = row.widgets,
                    color = c.textDim,
                    fontSize = 9.sp,
                    fontFamily = SpectrumMono,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Text(
            text = "${row.count} 个节点",
            color = c.textDim,
            fontSize = 9.sp,
            fontFamily = SpectrumMono,
        )
    }
}

@Composable
private fun SectionHeader(row: InputRow.Header) {
    val c = Spectrum.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 2.dp, top = if (row.first) 0.dp else 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            text = row.graph.title,
            color = if (row.enabled) c.textMuted else c.textDim,
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            letterSpacing = 0.4.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false),
        )
        Text(
            text = buildString {
                append("${row.nodeCount} 个节点")
                val moved = buildList {
                    if (row.sharedCount > 0) add("${row.sharedCount} 个共享")
                    if (row.pinnedCount > 0) add("${row.pinnedCount} 个置顶")
                }
                if (moved.isNotEmpty()) append("（含 ${moved.joinToString("、")}）")
                if (row.enabled) append(" · ${row.submitCount} 个会提交") else append(" · 未启用")
            },
            color = c.textDim,
            fontSize = 9.sp,
            fontFamily = SpectrumMono,
        )
    }
}

@Composable
private fun ChildGraphRow(
    row: InputRow.ChildRow,
    onToggleExpand: () -> Unit,
    onToggleEnabled: () -> Unit,
) {
    val c = Spectrum.colors
    val shape = RoundedCornerShape(13.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 6.dp)
            .clip(shape)
            .background(if (row.enabled) c.card else c.background)
            .border(1.dp, c.border, shape)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = onToggleExpand,
            )
            .padding(start = 12.dp, end = 10.dp, top = 9.dp, bottom = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = if (row.enabled) "✓ └ ${row.graph.title}" else "└ ${row.graph.title}",
                color = if (row.enabled) c.text else c.textDim,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = if (row.enabled) {
                    "${row.nodeCount} 个节点 · 会提交"
                } else {
                    "${row.nodeCount} 个节点 · 不会提交"
                },
                color = c.textDim,
                fontSize = 9.sp,
                fontFamily = SpectrumMono,
                modifier = Modifier.padding(top = 2.dp),
            )
        }
        Text(
            text = if (row.enabled) "已启用" else "未启用",
            color = if (row.enabled) c.ok else c.textDim,
            fontSize = 9.5.sp,
            fontFamily = SpectrumMono,
            modifier = Modifier
                .clip(RoundedCornerShape(7.dp))
                .background(if (row.enabled) c.okSoft else Color.Transparent)
                .border(
                    width = 1.dp,
                    color = if (row.enabled) c.ok.copy(alpha = 0.35f) else c.border,
                    shape = RoundedCornerShape(7.dp),
                )
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = onToggleEnabled,
                )
                .padding(horizontal = 7.dp, vertical = 3.dp),
        )
        Text(
            text = if (row.expanded) "▾" else "▸",
            color = c.textDim,
            fontSize = 10.sp,
        )
    }
}

@Composable
private fun PinnedHeader(row: InputRow.PinnedRow) {
    val c = Spectrum.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp)
            .padding(horizontal = 2.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = "置顶节点",
                color = c.textMuted,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
            )
            Text(
                text = buildString {
                    append("${row.count} 个节点")
                    if (row.submitCount > 0) append(" · ${row.submitCount} 个会提交")
                    append(" · 始终排在最前")
                },
                color = c.textDim,
                fontSize = 9.sp,
                fontFamily = SpectrumMono,
                modifier = Modifier.padding(top = 2.dp),
            )
        }
    }
}

@Composable
private fun SharedHeader(row: InputRow.SharedRow, onClick: () -> Unit) {
    val c = Spectrum.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp)
            .clickable(onClick = onClick)
            .padding(horizontal = 2.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = "共享节点",
                color = c.text,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
            )
            Text(
                text = buildString {
                    append("${row.count} 个节点")
                    if (row.submitCount > 0) append(" · ${row.submitCount} 个会提交")
                    append(" · 同时属于 ${row.owners.joinToString("、")}")
                },
                color = c.textDim,
                fontSize = 9.sp,
                fontFamily = SpectrumMono,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = 2.dp),
            )
        }
        DisclosureHint(row.expanded)
    }
}

@Composable
private fun RestHeader(row: InputRow.RestRow, onClick: () -> Unit) {
    val c = Spectrum.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp)
            .clickable(onClick = onClick)
            .padding(horizontal = 2.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = "其他节点",
                color = c.textMuted,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
            )
            Text(
                text = if (row.reachable > 0) {
                    "${row.count} 个节点 · ${row.reachable} 个会提交"
                } else {
                    "${row.count} 个节点 · 都没连到输出，不会提交"
                },
                color = c.textDim,
                fontSize = 9.sp,
                fontFamily = SpectrumMono,
                modifier = Modifier.padding(top = 2.dp),
            )
        }
        DisclosureHint(row.expanded)
    }
}

@Composable
private fun HiddenHeader(row: InputRow.HiddenRow, onClick: () -> Unit) {
    val c = Spectrum.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp)
            .clickable(onClick = onClick)
            .padding(horizontal = 2.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Canvas(modifier = Modifier.size(16.dp)) {
            val stroke = size.width * 0.10f
            drawOval(
                color = c.textDim,
                topLeft = Offset(size.width * 0.10f, size.height * 0.27f),
                size = Size(size.width * 0.80f, size.height * 0.46f),
                style = Stroke(width = stroke),
            )
            drawCircle(
                color = c.textDim,
                radius = size.width * 0.12f,
                center = Offset(size.width * 0.5f, size.height * 0.5f),
            )
            drawLine(
                color = c.textDim,
                start = Offset(size.width * 0.16f, size.height * 0.16f),
                end = Offset(size.width * 0.84f, size.height * 0.84f),
                strokeWidth = stroke,
                cap = StrokeCap.Round,
            )
        }
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = "已隐藏",
                color = c.textMuted,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
            )
            Text(
                text = "${row.count} 个节点 · 不参与列表排序",
                color = c.textDim,
                fontSize = 9.sp,
                fontFamily = SpectrumMono,
                modifier = Modifier.padding(top = 2.dp),
            )
        }
        DisclosureHint(row.expanded)
    }
}

@Composable
private fun DisclosureHint(expanded: Boolean) {
    val c = Spectrum.colors
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        Text(
            text = if (expanded) "收起" else "展开",
            color = c.accent,
            fontSize = 10.sp,
            fontWeight = FontWeight.SemiBold,
        )
        Text(
            text = if (expanded) "▴" else "▾",
            color = c.accent,
            fontSize = 10.sp,
        )
    }
}

@Composable
private fun DirectorOverviewCard(
    node: WorkflowNodeView,
    expanded: Boolean,
    advanced: Boolean,
    overrides: Map<String, JsonElement>,
    onToggleExpanded: () -> Unit,
    onToggleAdvanced: () -> Unit,
    onPickImage: (WorkflowField) -> Unit,
    onChange: (Int, String, JsonElement) -> Unit,
) {
    var localDirector by remember(node.id) { mutableStateOf(node.director) }
    val director = localDirector ?: return
    val c = Spectrum.colors
    var promptDrafts by remember(node.id) { mutableStateOf<Map<String, String>>(emptyMap()) }
    var promptBases by remember(node.id) { mutableStateOf<Map<String, String>>(emptyMap()) }
    var pendingDelete by remember(node.id) {
        mutableStateOf<com.comfypilot.core.workflow.DirectorSegmentView?>(null)
    }
    fun promptKey(segment: com.comfypilot.core.workflow.DirectorSegmentView): String =
        segment.id.ifBlank { "index_${segment.index}" }
    val fieldByName = remember(node) { node.fields.associateBy { it.inputName } }
    fun timelineText(): String? {
        val parent = fieldByName["timeline_data"] ?: return null
        return (overrides[parent.inputName] as? JsonPrimitive)?.contentOrNull
            ?: (parent.value as? JsonPrimitive)?.contentOrNull
    }
    fun applyDirector(updated: String?) {
        if (updated == null) return
        val parent = fieldByName["timeline_data"] ?: return
        onChange(node.id, parent.inputName, JsonPrimitive(updated))
        localDirector = DirectorTimelineParser.parse(updated, director.taskType) ?: localDirector
        promptDrafts = emptyMap()
        promptBases = emptyMap()
    }
    fun fieldText(name: String): String {
        val field = fieldByName[name] ?: return ""
        return (overrides[field.inputName] as? JsonPrimitive)?.contentOrNull
            ?: (field.value as? JsonPrimitive)?.contentOrNull
            ?: ""
    }
    fun imageField(path: List<String>): WorkflowField? =
        node.fields.firstOrNull { it.nestedParentInput != null && it.nestedPath == path }
    fun promptText(segment: com.comfypilot.core.workflow.DirectorSegmentView): String =
        promptDrafts[promptKey(segment)] ?: segment.prompt
    fun promptBase(segment: com.comfypilot.core.workflow.DirectorSegmentView): String =
        promptBases[promptKey(segment)] ?: segment.prompt
    fun promptDirty(segment: com.comfypilot.core.workflow.DirectorSegmentView): Boolean =
        promptText(segment) != promptBase(segment)
    fun savePrompt(segment: com.comfypilot.core.workflow.DirectorSegmentView) {
        val parent = fieldByName["timeline_data"] ?: return
        val base = (overrides[parent.inputName] as? JsonPrimitive)?.contentOrNull
            ?: (parent.value as? JsonPrimitive)?.contentOrNull
            ?: return
        val updated = DirectorTimelineEditor.updatePrompt(
            base,
            segment.index,
            segment.id,
            promptText(segment),
        ) ?: return
        onChange(node.id, parent.inputName, JsonPrimitive(updated))
        promptBases = promptBases + (promptKey(segment) to promptText(segment))
    }
    fun changeDuration(segment: com.comfypilot.core.workflow.DirectorSegmentView, delta: Int) {
        if (!node.reachable || !node.enabled) return
        val base = timelineText() ?: return
        val exactSeconds = (segment.endFrame - segment.startFrame) / director.frameRate.coerceAtLeast(1.0)
        applyDirector(
            DirectorTimelineEditor.updateDuration(
                base,
                segment.index,
                segment.id,
                (exactSeconds + delta).coerceAtLeast(1.0 / director.frameRate.coerceAtLeast(1.0)),
            ),
        )
    }
    fun move(segment: com.comfypilot.core.workflow.DirectorSegmentView, delta: Int) {
        if (!node.reachable || !node.enabled) return
        val base = timelineText() ?: return
        applyDirector(DirectorTimelineEditor.moveSegment(base, segment.index, delta))
    }
    fun remove(segment: com.comfypilot.core.workflow.DirectorSegmentView) {
        if (!node.reachable || !node.enabled) return
        val base = timelineText() ?: return
        applyDirector(DirectorTimelineEditor.deleteSegment(base, segment.index))
    }
    fun duplicate(segment: com.comfypilot.core.workflow.DirectorSegmentView) {
        if (!node.reachable || !node.enabled) return
        val base = timelineText() ?: return
        applyDirector(DirectorTimelineEditor.duplicateSegment(base, segment.index))
    }
    fun addSegment() {
        if (!node.reachable || !node.enabled) return
        val base = timelineText() ?: return
        val last = director.segments.lastIndex.coerceAtLeast(0)
        applyDirector(DirectorTimelineEditor.addBlankSegment(base, last))
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 13.dp, vertical = 6.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(c.card)
            .border(1.dp, c.accentBorder, RoundedCornerShape(14.dp))
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(9.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                text = "Director",
                color = c.accentInk,
                fontSize = 10.sp,
                fontFamily = SpectrumMono,
                modifier = Modifier
                    .background(c.accent, RoundedCornerShape(8.dp))
                    .padding(horizontal = 8.dp, vertical = 4.dp),
            )
            Text(
                text = director.taskType.ifBlank { "视频分镜" },
                color = c.text,
                fontSize = 11.5.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            DirectorMetric("${director.width}×${director.height}")
            DirectorMetric("${director.totalFrames} 帧")
            DirectorMetric(formatDirectorDuration(director.totalFrames / director.frameRate.coerceAtLeast(1.0)))
            DirectorMetric("${director.segments.size} 个分镜")
        }
        director.segments.forEach { segment ->
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(c.cardStrong, RoundedCornerShape(12.dp))
                    .border(1.dp, c.border, RoundedCornerShape(12.dp))
                    .padding(10.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        text = "分镜 ${segment.index + 1}",
                        color = c.text,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                    )
                    Text(
                        text = "${segment.startFrame}–${segment.endFrame} 帧 · ${formatDirectorDuration(segment.durationSec)}",
                        color = c.textDim,
                        fontSize = 9.5.sp,
                        fontFamily = SpectrumMono,
                        modifier = Modifier.weight(1f),
                    )
                    DirectorChip("−1s", c.accent, c.accentSoft) { changeDuration(segment, -1) }
                    DirectorChip("+1s", c.accent, c.accentSoft) { changeDuration(segment, 1) }
                    if (segment.continuityFromPrev) {
                        Text(
                            text = "接续上段",
                            color = c.accent,
                            fontSize = 9.sp,
                            modifier = Modifier
                                .background(c.accentSoft, RoundedCornerShape(6.dp))
                                .padding(horizontal = 6.dp, vertical = 2.dp),
                        )
                    }
                }
                SpectrumTextField(
                    value = promptText(segment),
                    onValueChange = { value ->
                        promptDrafts = promptDrafts + (promptKey(segment) to value)
                    },
                    placeholder = "本段分镜提示词",
                    mono = false,
                    singleLine = false,
                    minLines = 2,
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    GhostButton(
                        text = if (promptDirty(segment)) "保存提示词"
                        else if (promptBases.containsKey(promptKey(segment))) "提示词已保存"
                        else "提示词未修改",
                        enabled = promptDirty(segment),
                        onClick = { savePrompt(segment) },
                        height = 32.dp,
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    val startField = imageField(segment.startImagePath)
                    val endField = imageField(segment.endImagePath)
                    DirectorImageAction(
                        label = "首帧",
                        current = segment.startImage,
                        enabled = node.reachable && node.enabled && startField != null,
                        onClick = { startField?.let(onPickImage) },
                        modifier = Modifier.weight(1f),
                    )
                    DirectorImageAction(
                        label = "尾帧",
                        current = segment.endImage,
                        enabled = node.reachable && node.enabled && endField != null,
                        onClick = { endField?.let(onPickImage) },
                        modifier = Modifier.weight(1f),
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    DirectorChip("上移", c.textMuted, c.card) { move(segment, -1) }
                    DirectorChip("下移", c.textMuted, c.card) { move(segment, 1) }
                    DirectorChip("复制", c.accent, c.accentSoft) { duplicate(segment) }
                    DirectorChip("删除", c.err, c.errSoft) { pendingDelete = segment }
                }
            }
        }
        GhostButton(
            text = "新建空白分镜",
            onClick = ::addSegment,
            enabled = node.reachable && node.enabled,
            height = 32.dp,
        )
        if (pendingDelete != null) {
            val target = pendingDelete!!
            AlertDialog(
                onDismissRequest = { pendingDelete = null },
                title = { Text("删除这个分镜？") },
                text = { Text("会从分镜列表和 keyframes/shots 中移除，并重算后续起点。") },
                confirmButton = {
                    TextButton(onClick = {
                        pendingDelete = null
                        remove(target)
                    }) { Text("删除") }
                },
                dismissButton = {
                    TextButton(onClick = { pendingDelete = null }) { Text("取消") }
                },
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            DirectorMetric("CFG ${fieldText("cfg")}")
            DirectorMetric("Seed ${fieldText("seed")}")
            DirectorMetric("${fieldText("steps")} 步")
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            DirectorMetric(fieldText("sampler"))
            DirectorMetric(fieldText("scheduler"))
        }
        GhostButton(
            text = if (advanced) "收起高级参数" else "高级参数 / 原始 JSON",
            onClick = {
                if (!expanded) onToggleExpanded()
                onToggleAdvanced()
            },
            height = 34.dp,
        )
    }
}

@Composable
private fun DirectorChip(
    text: String,
    color: androidx.compose.ui.graphics.Color,
    background: androidx.compose.ui.graphics.Color,
    onClick: () -> Unit,
) {
    Text(
        text = text,
        color = color,
        fontSize = 9.5.sp,
        modifier = Modifier
            .clip(RoundedCornerShape(6.dp))
            .background(background)
            .clickable(onClick = onClick)
            .padding(horizontal = 7.dp, vertical = 4.dp),
    )
}

@Composable
private fun DirectorMetric(text: String) {
    val c = Spectrum.colors
    Text(
        text = text,
        color = c.textMuted,
        fontSize = 9.5.sp,
        fontFamily = SpectrumMono,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        modifier = Modifier
            .background(c.cardStrong, RoundedCornerShape(7.dp))
            .padding(horizontal = 7.dp, vertical = 4.dp),
    )
}

@Composable
private fun DirectorImageAction(
    label: String,
    current: String?,
    enabled: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = Spectrum.colors
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Text(
            text = "$label：${current?.takeIf { it.isNotBlank() } ?: "未设置"}",
            color = if (current.isNullOrBlank()) c.textDim else c.textMuted,
            fontSize = 9.5.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        GhostButton(
            text = if (current.isNullOrBlank()) "选择$label" else "更换$label",
            onClick = onClick,
            enabled = enabled,
            height = 32.dp,
        )
    }
}

private fun formatDirectorDuration(seconds: Double): String =
    if (seconds <= 0) "—" else String.format(java.util.Locale.US, "%.1f 秒", seconds)

@Composable
private fun NodeInputCard(
    node: WorkflowNodeView,
    expanded: Boolean,
    nested: Boolean,
    overrides: Map<String, JsonElement>,
    graphDisabled: Boolean,
    pinned: Boolean,
    hidden: Boolean,
    label: String?,
    previews: Map<String, Bitmap>,
    onToggle: () -> Unit,
    onTogglePin: () -> Unit,
    onToggleHidden: () -> Unit,
    onToggleBypass: () -> Unit,
    onEditNote: () -> Unit,
    onChange: (Int, String, JsonElement) -> Unit,
    onPickImage: (WorkflowField) -> Unit,
    onEditMask: ((WorkflowField) -> Unit)? = null,
    uploadNoticeKey: String? = null,
    uploadNotice: String? = null,
) {
    val c = Spectrum.colors
    val shape = RoundedCornerShape(18.dp)
    val enabled = node.enabled
    var directorAdvanced by remember(node.id) { mutableStateOf(false) }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = if (nested) 10.dp else 0.dp)
            .clip(shape)
            .background(if (enabled) c.card else c.background)
            .border(1.dp, c.border, shape),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = onToggle,
                )
                .padding(start = 13.dp, end = 9.dp, top = 10.dp, bottom = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.Bottom) {
                    Text(
                        text = "#${node.id}",
                        color = c.textDim,
                        fontSize = 11.sp,
                        fontFamily = SpectrumMono,
                        modifier = Modifier.padding(end = 6.dp),
                    )
                    Text(
                        text = label ?: node.displayName,
                        color = if (enabled) c.text else c.textDim,
                        fontSize = 13.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                Text(
                    text = if (label != null) {
                        "${node.type} · ${node.displayName}"
                    } else {
                        "${node.type} · ${node.fields.size} 个输入"
                    },
                    color = c.textDim,
                    fontSize = 9.5.sp,
                    fontFamily = SpectrumMono,
                    modifier = Modifier.padding(top = 2.dp),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            if (node.needsInput) {
                SpectrumPill(text = "待填写", tone = PillTone.Err)
            }
            NodeIconButton(glyph = NodeGlyph.Note, active = label != null, onClick = onEditNote)
            NodeIconButton(glyph = NodeGlyph.Pin, active = pinned, onClick = onTogglePin)
            NodeIconButton(glyph = NodeGlyph.Hidden, active = hidden, onClick = onToggleHidden)
            NodeIconButton(
                glyph = if (expanded) NodeGlyph.ChevronUp else NodeGlyph.ChevronDown,
                active = false,
                onClick = onToggle,
            )
        }

        val note = when {
            node.uiOnly -> "前端标注节点（Reroute / Note / Label 等），不参与执行。"
            node.missing -> "服务端没有该节点的定义，不能调参；提交会被拒绝。"
            !enabled -> "已关闭，提交时会跳过该节点。"
            graphDisabled -> "节点图未启用，不会被提交。"
            !node.reachable -> "未连接到输出节点，不会被提交。"
            else -> null
        }
        if (note != null) {
            Text(
                text = note,
                color = when {
                    node.missing -> c.err
                    enabled -> c.textDim
                    else -> c.textMuted
                },
                fontSize = 11.sp,
                lineHeight = 16.sp,
                modifier = Modifier.padding(horizontal = 13.dp, vertical = 2.dp),
            )
        }

        if (node.director != null) {
            DirectorOverviewCard(
                node = node,
                expanded = expanded,
                advanced = directorAdvanced,
                overrides = overrides,
                onToggleExpanded = onToggle,
                onToggleAdvanced = { directorAdvanced = !directorAdvanced },
                onPickImage = onPickImage,
                onChange = onChange,
            )
        }

        AnimatedVisibility(
            visible = expanded,
            enter = expandVertically(animationSpec = tween(220)) + fadeIn(tween(160)),
            exit = shrinkVertically(animationSpec = tween(180)) + fadeOut(tween(110)),
        ) {
            val fieldsToShow = when {
                node.director == null -> node.fields
                directorAdvanced -> node.fields.filter { it.nestedParentInput == null }
                else -> emptyList()
            }
            Column(
                modifier = Modifier
                    .padding(start = 13.dp, end = 13.dp, bottom = 13.dp, top = 2.dp)
                    .alpha(if (enabled) 1f else 0.55f),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                fieldsToShow.forEachIndexed { index, field ->
                    StaggeredIn(index = index) {
                    FieldEditor(
                        field = field,
                        value = overrides[field.inputName] ?: field.value,
                        editable = node.reachable && enabled,
                        preview = previews["${node.id}:${field.inputName}"],
                        onPickImage = if (
                            node.reachable && enabled &&
                            field.uploadKind != null
                        ) {
                            { onPickImage(field) }
                        } else {
                            null
                        },
                        onEditMask = if (
                            node.reachable && enabled &&
                            field.uploadKind == "image" &&
                            field.nestedParentInput == null &&
                            onEditMask != null
                        ) {
                            { onEditMask(field) }
                        } else {
                            null
                        },
                        notice = if (uploadNoticeKey == "${node.id}:${field.inputName}") uploadNotice else null,
                        onChange = { value -> onChange(node.id, field.inputName, value) },
                    )
                    }
                    if (node.reachable && enabled && SeedModeStore.isSeedField(field)) {
                        SeedActions(
                            nodeId = node.id,
                            field = field,
                            onChange = onChange,
                        )
                    }
                }
                if (node.fields.isEmpty()) {
                    Text("没有可调参数。", color = c.textDim, fontSize = 11.sp)
                }
                // 启停放在展开内容的最下方：属于该节点的操作，不挤占标题行。
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = if (enabled) "关闭该节点" else "启用该节点",
                        color = c.textDim,
                        fontSize = 10.5.sp,
                    )
                    Spacer(Modifier.width(6.dp))
                    BypassIconButton(enabled = enabled, onToggle = onToggleBypass)
                }
            }
        }
    }
}

@Composable
private fun BypassIconButton(enabled: Boolean, onToggle: () -> Unit) {
    val c = Spectrum.colors
    val shape = RoundedCornerShape(10.dp)
    // 开启时用强调色；关闭时用暗色 + 55% 透明度，和卡片整体的“已关闭”观感一致。
    val tint = if (enabled) c.accent else c.textDim.copy(alpha = 0.55f)
    val fill = if (enabled) c.accentSoft else Color.Transparent
    val rim = if (enabled) c.accent.copy(alpha = 0.45f) else c.border.copy(alpha = 0.7f)
    Box(
        modifier = Modifier
            .size(36.dp)
            .clip(shape)
            .background(fill)
            .border(1.dp, rim, shape)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClickLabel = if (enabled) "关闭节点" else "启用节点",
                onClick = onToggle,
            )
            .semantics {
                contentDescription = if (enabled) "启用状态" else "已关闭"
            },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(modifier = Modifier.size(17.dp)) {
            val w = size.width
            val h = size.height
            val stroke = w * 0.11f
            // 电源图标：顶部留口的圆环 + 一根竖杆，不依赖 material-icons-extended。
            drawArc(
                color = tint,
                startAngle = -60f,
                sweepAngle = 300f,
                useCenter = false,
                topLeft = Offset(w * 0.18f, h * 0.26f),
                size = Size(w * 0.64f, h * 0.64f),
                style = Stroke(width = stroke, cap = StrokeCap.Round),
            )
            drawLine(
                color = tint,
                start = Offset(w * 0.5f, h * 0.12f),
                end = Offset(w * 0.5f, h * 0.46f),
                strokeWidth = stroke,
                cap = StrokeCap.Round,
            )
        }
    }
}

@Composable
private fun Hero(
    modifier: Modifier = Modifier,
    tag: String? = null,
    live: Boolean = false,
    content: @Composable BoxScope.() -> Unit,
) {
    val c = Spectrum.colors
    val shape = RoundedCornerShape(22.dp)
    Box(
        modifier = modifier
            .clip(shape)
            .background(c.dialog)
            .border(1.dp, c.borderStrong, shape),
    ) {
        SpectrumArt(modifier = Modifier.matchParentSize())
        content()
        if (tag != null) {
            Row(
                modifier = Modifier
                    .align(Alignment.TopStart)
                    .padding(10.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(c.background.copy(alpha = 0.55f))
                    .padding(horizontal = 7.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(5.dp),
            ) {
                if (live) Dot(color = c.ok, size = 5.dp)
                Text(
                    text = tag,
                    color = if (live) c.ok else c.heroText.copy(alpha = 0.85f),
                    fontSize = 9.sp,
                    fontFamily = SpectrumMono,
                    letterSpacing = 0.8.sp,
                )
            }
        }
    }
}

@Composable
private fun PreviewPane(
    state: SessionState,
    workflowPath: String,
    onCancel: (String) -> Unit,
    onTasks: () -> Unit,
) {
    val weakNetwork = WeakNetworkPrefs.isEnabled(LocalContext.current)
    val active = state.tasks.values
        .filter { it.isActive && it.workflowPath == workflowPath }
        .maxByOrNull { it.createdAtMs }
    if (active != null) {
        ActivePreview(
            task = active,
            preview = state.preview,
            baseUrl = state.lease?.baseUrl,
            // 弱网下不播 VHS 多帧动画：少下载、少解码，保留单帧预览。
            animation = if (weakNetwork) null else state.previewAnimation,
            onCancel = onCancel,
        )
        return
    }

    val latest = state.tasks.values
        .filter { it.workflowPath == workflowPath }
        .maxByOrNull { it.updatedAtMs }
    if (latest == null) {
        EmptyPreview()
        return
    }
    var showArtifacts by remember(latest.id) { mutableStateOf(false) }
    // 从预览区进产物弹窗时，直接停在点中的那一份：图片是放大看，视频顺带自动播放。
    var focusOutput by remember(latest.id) { mutableStateOf<TaskOutput?>(null) }
    var autoStartVideo by remember(latest.id) { mutableStateOf(false) }
    val c = Spectrum.colors

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 18.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        val output = latest.outputs.firstOrNull { isImageFile(it.filename) }
        val baseUrl = state.lease?.baseUrl
        val imageUrl = output?.let { out ->
            baseUrl?.let { base ->
                ApiPaths.viewUrl(base, ViewRequest(out.filename, out.subfolder, out.type))
            }
        }
        val videoOutput = latest.outputs.firstOrNull { ArtifactNames.isVideo(it.filename) }
        val videoUrl = videoOutput?.let { out ->
            baseUrl?.let { base ->
                ApiPaths.viewUrl(base, ViewRequest(out.filename, out.subfolder, out.type))
            }
        }
        Hero(modifier = Modifier.fillMaxWidth().height(420.dp), tag = "RESULT") {
            if (imageUrl != null) {
                // 图片和视频首帧一样可点：点开就是这一张的放大预览，不用再进产物列表翻。
                RemoteOutputImage(
                    url = imageUrl,
                    modifier = Modifier.matchParentSize(),
                    onClick = {
                        focusOutput = output
                        autoStartVideo = false
                        showArtifacts = true
                    },
                )
            } else if (videoUrl != null) {
                // 与鸿蒙一致：首帧 + 播放按钮，点击打开产物弹窗并直接播放。
                VideoPosterFrame(
                    url = videoUrl,
                    label = "点击播放",
                    modifier = Modifier.matchParentSize(),
                    onClick = {
                        focusOutput = videoOutput
                        autoStartVideo = true
                        showArtifacts = true
                    },
                )
            } else {
                Text(
                    text = if (latest.state is TaskState.Failed) "任务失败" else "没有可预览的图片",
                    color = c.heroText.copy(alpha = 0.7f),
                    fontSize = 12.sp,
                    modifier = Modifier.align(Alignment.Center),
                )
            }
        }

        Row(
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = taskStateLabel(latest.state),
                color = c.text,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.weight(1f),
            )
            Text(
                text = "${latest.progress?.percent ?: 0}",
                style = c.gradientStyle().copy(
                    fontSize = 30.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.8).sp,
                ),
            )
            Text(
                text = "%",
                color = c.textDim,
                fontSize = 10.sp,
                modifier = Modifier.padding(bottom = 5.dp),
            )
        }

        if (latest.state is TaskState.Failed) {
            Text(
                text = "任务失败：${(latest.state as TaskState.Failed).message ?: "未知原因"}",
                color = c.err,
                fontSize = 11.sp,
                lineHeight = 16.sp,
            )
        } else if (latest.outputs.isNotEmpty() && imageUrl == null) {
            Text(
                text = "产物：${latest.outputs.joinToString("、") { it.filename }}",
                color = c.textDim,
                fontSize = 10.5.sp,
                fontFamily = SpectrumMono,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }

        if (latest.outputs.isNotEmpty()) {
            Row(horizontalArrangement = Arrangement.spacedBy(9.dp)) {
                GhostButton(
                    text = "查看产物",
                    onClick = {
                        // 从按钮进：不带焦点，停在产物列表。
                        focusOutput = null
                        autoStartVideo = false
                        showArtifacts = true
                    },
                    height = 38.dp,
                )
                GhostButton(text = "任务页查看全部", onClick = onTasks, height = 38.dp)
            }
        }
    }

    if (showArtifacts) {
        ArtifactDialog(
            task = latest,
            baseUrl = state.lease?.baseUrl,
            tasks = state.tasks.values.sortedByDescending { it.createdAtMs },
            onDismiss = {
                showArtifacts = false
                focusOutput = null
                autoStartVideo = false
            },
            initialOutput = focusOutput,
            autoStartVideo = autoStartVideo,
        )
    }
}

/** 采样预览卡右上角的手动刷新：重解码当前帧，不改变共享层的 receivedAtMs。 */
@Composable
private fun PreviewRefreshButton(
    refreshing: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    Box(
        modifier = modifier
            .size(34.dp)
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.42f))
            .border(1.dp, Color.White.copy(alpha = 0.18f), CircleShape)
            .clickable(interactionSource = interaction, indication = null, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        if (refreshing) {
            CircularProgressIndicator(
                modifier = Modifier.size(16.dp),
                color = Color.White.copy(alpha = 0.9f),
                strokeWidth = 1.8.dp,
            )
        } else {
            Canvas(modifier = Modifier.size(18.dp)) {
                val color = Color.White.copy(alpha = 0.9f)
                val stroke = 1.8.dp.toPx()
                val center = Offset(size.width / 2f, size.height / 2f)
                val radius = size.minDimension / 2f - stroke
                val arcStart = 35f
                val arcSweep = 285f
                drawArc(
                    color = color,
                    startAngle = arcStart,
                    sweepAngle = arcSweep,
                    useCenter = false,
                    topLeft = Offset(center.x - radius, center.y - radius),
                    size = Size(radius * 2f, radius * 2f),
                    style = Stroke(width = stroke, cap = StrokeCap.Round),
                )
                // 弧线终点处画一个沿切线方向的实心箭头，避免箭头和圆环错位。
                val endRad = Math.toRadians((arcStart + arcSweep).toDouble())
                val end = Offset(
                    center.x + radius * kotlin.math.cos(endRad).toFloat(),
                    center.y + radius * kotlin.math.sin(endRad).toFloat(),
                )
                val tangent = endRad + Math.PI / 2.0
                val arrow = 5.2.dp.toPx()
                val wing = 3.0.dp.toPx()
                val tip = Offset(
                    end.x + kotlin.math.cos(tangent).toFloat() * arrow,
                    end.y + kotlin.math.sin(tangent).toFloat() * arrow,
                )
                val base = Offset(
                    end.x - kotlin.math.cos(tangent).toFloat() * arrow * 0.15f,
                    end.y - kotlin.math.sin(tangent).toFloat() * arrow * 0.15f,
                )
                val normal = tangent + Math.PI / 2.0
                val left = Offset(
                    base.x + kotlin.math.cos(normal).toFloat() * wing,
                    base.y + kotlin.math.sin(normal).toFloat() * wing,
                )
                val right = Offset(
                    base.x - kotlin.math.cos(normal).toFloat() * wing,
                    base.y - kotlin.math.sin(normal).toFloat() * wing,
                )
                drawPath(
                    path = Path().apply {
                        moveTo(tip.x, tip.y)
                        lineTo(left.x, left.y)
                        lineTo(right.x, right.y)
                        close()
                    },
                    color = color,
                )
            }
        }
    }
}

@Composable
private fun ActivePreview(
    task: PromptTask,
    preview: PreviewFrame?,
    baseUrl: String?,
    animation: com.comfypilot.core.event.PreviewAnimation?,
    onCancel: (String) -> Unit,
) {
    val c = Spectrum.colors
    val frame = preview?.takeIf { it.promptId == null || it.promptId == task.promptId }
    // 手动刷新只重置本地解码缓存，不伪造 receivedAtMs；最新帧仍由共享层提供。
    var previewRefreshTick by remember(task.id) { mutableStateOf(0) }
    var previewRefreshing by remember(task.id) { mutableStateOf(false) }
    val previewContext = LocalContext.current
    LaunchedEffect(previewRefreshTick) {
        if (previewRefreshTick == 0) return@LaunchedEffect
        delay(700)
        previewRefreshing = false
    }
    // 视频节点真正的"循环预览"来自 executed 事件里的 gifs 产物；有就优先播它
    var confirmCancel by remember(task.id) { mutableStateOf(false) }
    val gif = task.outputs.lastOrNull { it.filename.endsWith(".gif", ignoreCase = true) }
    val gifUrl = gif?.let { output ->
        baseUrl?.let { base -> ApiPaths.viewUrl(base, ViewRequest(output.filename, output.subfolder, output.type)) }
    }
    val progress = task.progress
    val percent = progress?.percent ?: 0
    // 大模型（尤其视频）在首步之前没有任何 progress：这时别显示 0%，让人以为没跑。
    val waitingFirstStep = (progress == null || progress.max <= 0.0) && task.state is TaskState.Running

    // 自定义采样节点不发步进进度，但 executing 事件会逐个到达；用"已完成节点数 + 已运行时长"
    // 作为可见的推进证据，避免界面看起来完全停住。
    var nowMs by remember(task.id) { mutableStateOf(System.currentTimeMillis()) }
    LaunchedEffect(task.id) {
        while (true) {
            kotlinx.coroutines.delay(1_000)
            nowMs = System.currentTimeMillis()
        }
    }
    val elapsedSeconds = ((nowMs - task.createdAtMs) / 1000).coerceAtLeast(0)
    val elapsedLabel = "%d:%02d".format(elapsedSeconds / 60, elapsedSeconds % 60)
    val nodeLabel = "已完成 ${task.executedNodes.size} 个节点"

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 18.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Hero(
            modifier = Modifier.fillMaxWidth().height(420.dp),
            tag = if (task.state is TaskState.Running) "LIVE" else "QUEUED",
            live = task.state is TaskState.Running,
        ) {
            if (gifUrl != null) {
                LoopingAnimatedImage(url = gifUrl, modifier = Modifier.matchParentSize())
            } else if (animation != null && animation.frames.size >= 2) {
                // 只有服务端明确发来"一组帧 + 帧率"时才循环播放；跨步累积的帧混在一起
                // 会把不同清晰度的画面反复拼接，看起来反而更乱，所以不再做那种轮播。
                VhsAnimationPlayback(
                    animation = animation,
                    refreshKey = previewRefreshTick,
                    modifier = Modifier.matchParentSize(),
                )
            } else if (frame != null) {
                LivePreviewImage(
                    bytes = frame.image,
                    refreshKey = previewRefreshTick,
                    modifier = Modifier.matchParentSize(),
                )
                // 重连/切后台期间不会再收到帧：明确标注这是"最后一帧"和它有多旧，
                // 避免把旧画面当成实时采样。
                val ageSeconds = ((nowMs - frame.receivedAtMs) / 1000).coerceAtLeast(0)
                if (ageSeconds >= 15) {
                    Text(
                        text = "最后一帧 · ${ageSeconds} 秒前",
                        color = c.heroText.copy(alpha = 0.8f),
                        fontSize = 9.5.sp,
                        fontFamily = SpectrumMono,
                        modifier = Modifier
                            .align(Alignment.BottomStart)
                            .padding(10.dp)
                            .background(Color.Black.copy(alpha = 0.42f), RoundedCornerShape(8.dp))
                            .padding(horizontal = 8.dp, vertical = 4.dp),
                    )
                }
            } else {
                Column(
                    modifier = Modifier.align(Alignment.Center),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text(
                        text = if (task.state is TaskState.Queued) "排队中" else "等待采样画面…",
                        color = c.heroText.copy(alpha = 0.85f),
                        fontSize = 12.5.sp,
                    )
                    if (task.state is TaskState.Running) {
                        Text(
                            text = if (waitingFirstStep) {
                                "$nodeLabel · 已运行 $elapsedLabel"
                            } else {
                                "若一直不出现，确认 ComfyUI 以 --preview-method auto 启动"
                            },
                            color = c.heroText.copy(alpha = 0.55f),
                            fontSize = 9.5.sp,
                        )
                    }
                }
            }
            PreviewRefreshButton(
                refreshing = previewRefreshing,
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(10.dp),
                onClick = {
                    if (frame == null && animation == null) {
                        Toast.makeText(previewContext, "暂无可刷新的采样画面", Toast.LENGTH_SHORT).show()
                    } else {
                        previewRefreshing = true
                        previewRefreshTick++
                    }
                },
            )
        }

        Row(verticalAlignment = Alignment.Bottom) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = taskStateLabel(task.state),
                    color = c.text,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                )
                if (progress != null && progress.max > 0) {
                    Text(
                        text = progressStepLabel(progress),
                        color = c.textDim,
                        fontSize = 10.sp,
                        fontFamily = SpectrumMono,
                        modifier = Modifier.padding(top = 2.dp),
                    )
                } else if (task.state is TaskState.Running) {
                    Text(
                        text = "$nodeLabel · $elapsedLabel",
                        color = c.textDim,
                        fontSize = 10.sp,
                        fontFamily = SpectrumMono,
                        modifier = Modifier.padding(top = 2.dp),
                    )
                }
            }
            Text(
                text = if (waitingFirstStep) "··" else "$percent",
                style = c.gradientStyle().copy(
                    fontSize = 34.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-1).sp,
                ),
            )
            if (!waitingFirstStep) {
                Text(
                    text = "%",
                    color = c.textDim,
                    fontSize = 10.sp,
                    modifier = Modifier.padding(bottom = 6.dp),
                )
            }
        }

        if (task.state is TaskState.Running) {
            val silentSeconds = ((nowMs - (task.lastProgressAtMs ?: task.updatedAtMs)) / 1000).coerceAtLeast(0)
            if (silentSeconds >= 60) {
                Text(
                    text = "已 ${silentSeconds} 秒无进度 · 主机可能正在加载模型/换出显存",
                    color = c.warn,
                    fontSize = 10.sp,
                    lineHeight = 14.sp,
                )
            }
        }

        SpectrumProgress(fraction = percent / 100f, height = 8.dp)

        task.promptId?.let { promptId ->
            GhostButton(
                text = "取消任务",
                onClick = { confirmCancel = true },
                height = 38.dp,
            )
        }
    }
    val cancelId = task.promptId
    if (confirmCancel && cancelId != null) {
        SpectrumDialog(
            title = "取消这个任务？",
            onDismiss = { confirmCancel = false },
            confirmText = "确认取消",
            onConfirm = {
                confirmCancel = false
                onCancel(cancelId)
            },
            dismissText = "继续等待",
            body = {
                Text(
                    text = "会向 ComfyUI 发送中断请求；已在运行的任务可能已经产出部分结果。",
                    color = c.textMuted,
                    fontSize = 12.sp,
                    lineHeight = 18.sp,
                )
            },
        )
    }
}

private fun progressStepLabel(progress: TaskProgress): String {
    fun number(value: Double): String {
        val whole = value.toLong()
        return if (value == whole.toDouble()) whole.toString() else value.toString()
    }
    val node = progress.node?.let { "#$it · " } ?: ""
    return "$node${number(progress.value)}/${number(progress.max)}"
}

@Composable
private fun EmptyPreview() {
    val c = Spectrum.colors
    Column(
        modifier = Modifier.fillMaxSize().padding(horizontal = 18.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Hero(modifier = Modifier.fillMaxWidth().weight(1f), tag = "IDLE") {
            Column(
                modifier = Modifier.align(Alignment.Center),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text(
                    text = "还没有任务",
                    color = c.heroText.copy(alpha = 0.85f),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                )
                Text(
                    text = "提交后在这里显示采样画面和结果",
                    color = c.heroText.copy(alpha = 0.55f),
                    fontSize = 10.5.sp,
                )
            }
        }
        Text(
            text = "这个工作流还没有任务。",
            color = c.textDim,
            fontSize = 11.sp,
        )
    }
}

@Composable
private fun FieldEditor(
    field: WorkflowField,
    value: JsonElement?,
    editable: Boolean,
    preview: Bitmap? = null,
    onPickImage: (() -> Unit)? = null,
    onEditMask: (() -> Unit)? = null,
    notice: String? = null,
    onChange: (JsonElement) -> Unit,
) {
    val c = Spectrum.colors
    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = field.label ?: field.inputName,
                color = c.textMuted,
                fontSize = 11.sp,
                modifier = Modifier.weight(1f),
            )
            Text(
                text = field.type,
                color = c.textDim,
                fontSize = 8.5.sp,
                fontFamily = SpectrumMono,
                letterSpacing = 0.6.sp,
            )
        }

        when {
            field.linked -> Text(
                field.fromNodeLabel?.let { "由连线提供 · $it" } ?: "由连线提供",
                color = c.textDim,
                fontSize = 11.sp,
            )
            !field.widget -> Text(
                text = if (field.unsupportedControl) {
                    "客户端暂不支持编辑此控件，保持原值提交。"
                } else if (field.required) {
                    "需要连线；当前未连接，提交会被拒绝。"
                } else {
                    "可选连线；当前未连接。"
                },
                color = if (field.required) c.err else c.textDim,
                fontSize = 11.sp,
            )

            !editable -> Text(
                text = "${valueText(value)}（不在提交范围内）",
                color = c.textDim,
                fontSize = 11.sp,
            )

            // 图片控件只允许自己上传：不再列出服务器 input 目录里的图片，
            // 这里只回显当前文件名（可能来自刚上传的图片）。
            onPickImage != null -> Text(
                text = valueText(value).ifEmpty { if (field.uploadKind == "audio") "未选择音频" else "未选择图片" },
                color = if (valueText(value).isEmpty()) c.textDim else c.text,
                fontSize = 12.sp,
                fontFamily = SpectrumMono,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )

            field.options.isNotEmpty() -> OptionPicker(                options = field.options,
                current = valueText(value),
                onSelect = { onChange(JsonPrimitive(it)) },
            )

            field.type == "BOOLEAN" -> Switch(
                checked = (value as? JsonPrimitive)?.content?.toBooleanStrictOrNull() ?: false,
                onCheckedChange = { onChange(JsonPrimitive(it)) },
                colors = SwitchDefaults.colors(
                    checkedThumbColor = c.accentInk,
                    checkedTrackColor = c.accent,
                    checkedBorderColor = c.accent,
                    uncheckedThumbColor = c.textMuted,
                    uncheckedTrackColor = c.barTrack,
                    uncheckedBorderColor = c.borderStrong,
                ),
            )

            field.type == "INT" || field.type == "FLOAT" -> NumberField(
                isFloat = field.type == "FLOAT",
                value = value,
                onChange = onChange,
            )

            else -> {
                // 提示词这类长文本必须换行显示：单行输入框看不到整段内容，也没法挑错。
                val longText = field.type == "STRING"
                SpectrumTextField(
                    value = valueText(value),
                    onValueChange = { onChange(JsonPrimitive(it)) },
                    placeholder = "",
                    mono = !longText,
                    singleLine = !longText,
                    minLines = if (longText) 3 else 1,
                )
            }
        }

        if (field.required && field.widget && !field.linked && value == null) {
            Text(
                text = "必填",
                color = c.err,
                fontSize = 9.5.sp,
                fontFamily = SpectrumMono,
            )
        }

        if (onPickImage != null && editable) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                if (preview != null) {
                    val previewShape = RoundedCornerShape(10.dp)
                    Image(
                        bitmap = preview.asImageBitmap(),
                        contentDescription = "已上传的图片",
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .size(56.dp)
                            .clip(previewShape)
                            .border(1.dp, c.border, previewShape),
                    )
                }
                GhostButton(
                    text = if (preview == null) {
                        if (field.uploadKind == "audio") "选择音频" else "从相册选择"
                    } else {
                        "更换图片"
                    },
                    onClick = onPickImage,
                    height = 36.dp,
                )
                if (onEditMask != null) {
                    GhostButton(text = "编辑蒙版", onClick = onEditMask, height = 36.dp)
                }
            }
            if (notice != null) {
                Text(
                    text = notice,
                    color = c.ok,
                    fontSize = 10.5.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }

            // 音频上传完成后直接试听：从主机的 input 目录拉（type=input）。
            if (field.uploadKind == "audio") {
                val audioName = valueText(value)
                if (audioName.isNotEmpty()) {
                    val audioUrl = remember(audioName, SessionHost.baseUrl) {
                        inputFileUrl(SessionHost.baseUrl, audioName)
                    }
                    if (audioUrl != null) {
                        ArtifactAudio(url = audioUrl)
                    }
                }
            }
        }
    }
}

/** 主机 input 目录里的文件播放地址（参数页试听已上传的音频）。 */
private fun inputFileUrl(baseUrl: String, name: String): String? {
    val base = baseUrl.trim().trimEnd('/')
    if (base.isEmpty() || name.isBlank()) {
        return null
    }
    val encoded = java.net.URLEncoder.encode(name, "UTF-8")
    return "$base/view?filename=$encoded&type=input"
}

@Composable
private fun OptionPicker(
    options: List<String>,
    current: String,
    onSelect: (String) -> Unit,
) {
    val c = Spectrum.colors
    var expanded by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(12.dp)
    Box {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(shape)
                .background(c.card)
                .border(1.dp, c.border, shape)
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                ) { expanded = true }
                .padding(horizontal = 12.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                // LoRA 名称常常是「文件夹\文件.safetensors」，整串显示必然截断；
                // 这里只展示最后一段文件名，实际值仍保存完整路径。
                text = shortOptionName(current).ifBlank { "选择…" },
                color = c.text,
                fontSize = 11.5.sp,
                fontFamily = SpectrumMono,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            Text(text = "▾", color = c.textDim, fontSize = 10.sp)
        }
        DropdownMenu(
            expanded = expanded,
            onDismissRequest = { expanded = false },
            containerColor = c.dialog,
        ) {
            options.forEach { option ->
                DropdownMenuItem(
                    text = {
                        Text(
                            text = option,
                            color = c.text,
                            fontSize = 12.sp,
                            fontFamily = SpectrumMono,
                            maxLines = 3,
                            overflow = TextOverflow.Ellipsis,
                        )
                    },
                    onClick = {
                        expanded = false
                        onSelect(option)
                    },
                )
            }
        }
    }
}

@Composable
private fun NumberField(
    isFloat: Boolean,
    value: JsonElement?,
    onChange: (JsonElement) -> Unit,
) {
    val initial = valueText(value)
    var text by remember { mutableStateOf(initial) }
    LaunchedEffect(value) {
        val next = valueText(value)
        val same = if (isFloat) {
            next.toDoubleOrNull() == text.toDoubleOrNull()
        } else {
            next.toLongOrNull() == text.toLongOrNull()
        }
        if (!same) text = next
    }

    SpectrumTextField(
        value = text,
        onValueChange = { input ->
            text = input
            val parsed = if (isFloat) {
                input.toDoubleOrNull()?.let { JsonPrimitive(it) }
            } else {
                input.toLongOrNull()?.let { JsonPrimitive(it) }
            }
            if (parsed != null) onChange(parsed)
        },
        placeholder = "",
        keyboardType = if (isFloat) KeyboardType.Decimal else KeyboardType.Number,
    )
}

private fun valueText(value: JsonElement?): String = when (value) {
    null -> ""
    is JsonPrimitive -> value.content
    else -> value.toString()
}

/** 只保留路径最后一段，用于 LoRA 名称这类长候选的折叠显示。 */
private fun shortOptionName(name: String): String {
    if (name.isEmpty()) return name
    val cut = maxOf(name.lastIndexOf('\\'), name.lastIndexOf('/'))
    return if (cut in 0 until name.length - 1) name.substring(cut + 1) else name
}

/** 上传后的本地预览：只解码一张缩略图，不把原图整张留在内存里。 */
/** 上传前压缩：长边超过阈值才缩放，JPEG 85；小图原样返回。 */
private fun compressForUpload(bytes: ByteArray, weak: Boolean): ByteArray {
    val maxSide = if (weak) 1536 else 2048
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
    if (bounds.outWidth <= maxSide && bounds.outHeight <= maxSide && bytes.size < 1_500_000) {
        return bytes
    }
    var sample = 1
    while (bounds.outWidth / (sample * 2) >= maxSide || bounds.outHeight / (sample * 2) >= maxSide) {
        sample *= 2
    }
    val decoded = BitmapFactory.decodeByteArray(
        bytes, 0, bytes.size,
        BitmapFactory.Options().apply { inSampleSize = sample },
    ) ?: return bytes
    val scale = minOf(1f, maxSide.toFloat() / maxOf(decoded.width, decoded.height))
    val scaled = if (scale < 1f) {
        Bitmap.createScaledBitmap(
            decoded,
            (decoded.width * scale).toInt().coerceAtLeast(1),
            (decoded.height * scale).toInt().coerceAtLeast(1),
            true,
        )
    } else {
        decoded
    }
    val out = java.io.ByteArrayOutputStream()
    scaled.compress(Bitmap.CompressFormat.JPEG, 85, out)
    if (scaled !== decoded) scaled.recycle()
    decoded.recycle()
    val compressed = out.toByteArray()
    return if (compressed.size < bytes.size) compressed else bytes
}

private fun decodePreview(bytes: ByteArray, maxSide: Int = 512): Bitmap? {
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
    if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
    var sample = 1
    while (bounds.outWidth / (sample * 2) >= maxSide || bounds.outHeight / (sample * 2) >= maxSide) {
        sample *= 2
    }
    val options = BitmapFactory.Options().apply { inSampleSize = sample }
    return runCatching { BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options) }.getOrNull()
}

private enum class NodeGlyph { Pin, Note, Hidden, ChevronDown, ChevronUp }

/** 节点卡片上的小图标按钮：备注、置顶、展开。手绘线条，不引入图标包。 */
@Composable
private fun NodeIconButton(
    glyph: NodeGlyph,
    active: Boolean,
    onClick: () -> Unit,
) {
    val c = Spectrum.colors
    val shape = RoundedCornerShape(10.dp)
    val tint by animateColorAsState(
        targetValue = if (active) c.accent else c.textMuted,
        animationSpec = tween(160),
        label = "node-icon-tint",
    )
    val fill by animateColorAsState(
        targetValue = if (active) c.accentSoft else Color.Transparent,
        animationSpec = tween(160),
        label = "node-icon-fill",
    )
    val rim by animateColorAsState(
        targetValue = if (active) c.accent.copy(alpha = 0.4f) else c.border,
        animationSpec = tween(160),
        label = "node-icon-rim",
    )
    val interaction = remember { MutableInteractionSource() }
    Box(
        modifier = Modifier
            .size(30.dp)
            .pressFeedback(interaction, pressedScale = 0.9f)
            .clip(shape)
            .background(fill)
            .border(1.dp, rim, shape)
            .clickable(
                interactionSource = interaction,
                indication = null,
                onClick = onClick,
            ),
        contentAlignment = Alignment.Center,
    ) {
        Canvas(modifier = Modifier.size(15.dp)) {
            val w = size.width
            val h = size.height
            val stroke = w * 0.12f
            when (glyph) {
                NodeGlyph.Pin -> {
                    // 顶栏 + 向下箭头：把节点放到最上面。
                    drawLine(tint, Offset(w * 0.26f, h * 0.20f), Offset(w * 0.74f, h * 0.20f), stroke, StrokeCap.Round)
                    drawLine(tint, Offset(w * 0.5f, h * 0.30f), Offset(w * 0.5f, h * 0.82f), stroke, StrokeCap.Round)
                    val head = Path().apply {
                        moveTo(w * 0.32f, h * 0.46f)
                        lineTo(w * 0.5f, h * 0.28f)
                        lineTo(w * 0.68f, h * 0.46f)
                    }
                    if (active) {
                        drawPath(
                            path = Path().apply {
                                addPath(head)
                                close()
                            },
                            color = tint,
                        )
                    } else {
                        drawPath(
                            path = head,
                            color = tint,
                            style = Stroke(width = stroke, cap = StrokeCap.Round, join = StrokeJoin.Round),
                        )
                    }
                }

                NodeGlyph.Note -> {
                    // 铅笔：笔身描边 + 实心笔尖 + 笔杆分隔。
                    val body = Path().apply {
                        moveTo(w * 0.34f, h * 0.72f)
                        lineTo(w * 0.66f, h * 0.40f)
                        lineTo(w * 0.78f, h * 0.52f)
                        lineTo(w * 0.46f, h * 0.84f)
                        close()
                    }
                    if (active) drawPath(body, tint.copy(alpha = 0.22f))
                    drawPath(
                        path = body,
                        color = tint,
                        style = Stroke(width = stroke * 0.85f, join = StrokeJoin.Round),
                    )
                    drawPath(
                        path = Path().apply {
                            moveTo(w * 0.22f, h * 0.88f)
                            lineTo(w * 0.44f, h * 0.84f)
                            lineTo(w * 0.32f, h * 0.70f)
                            close()
                        },
                        color = tint,
                    )
                    drawLine(
                        color = tint,
                        start = Offset(w * 0.62f, h * 0.46f),
                        end = Offset(w * 0.74f, h * 0.58f),
                        strokeWidth = stroke * 0.8f,
                        cap = StrokeCap.Round,
                    )
                }

                NodeGlyph.Hidden -> {
                    // 眼睛 + 斜杠：隐藏节点卡片。
                    drawOval(
                        color = tint,
                        topLeft = Offset(w * 0.10f, h * 0.27f),
                        size = Size(w * 0.80f, h * 0.46f),
                        style = Stroke(width = stroke * 0.85f),
                    )
                    drawCircle(color = tint, radius = w * 0.12f, center = Offset(w * 0.5f, h * 0.5f))
                    drawLine(
                        color = tint,
                        start = Offset(w * 0.16f, h * 0.16f),
                        end = Offset(w * 0.84f, h * 0.84f),
                        strokeWidth = stroke,
                        cap = StrokeCap.Round,
                    )
                }

                NodeGlyph.ChevronDown -> {
                    drawLine(tint, Offset(w * 0.28f, h * 0.40f), Offset(w * 0.5f, h * 0.62f), stroke, StrokeCap.Round)
                    drawLine(tint, Offset(w * 0.5f, h * 0.62f), Offset(w * 0.72f, h * 0.40f), stroke, StrokeCap.Round)
                }

                NodeGlyph.ChevronUp -> {
                    drawLine(tint, Offset(w * 0.28f, h * 0.60f), Offset(w * 0.5f, h * 0.38f), stroke, StrokeCap.Round)
                    drawLine(tint, Offset(w * 0.5f, h * 0.38f), Offset(w * 0.72f, h * 0.60f), stroke, StrokeCap.Round)
                }
            }
        }
    }
}
/** 展开时字段依次淡入上移：每个字段延迟 22ms，最多叠 10 层，避免长列表等太久。 */
@Composable
private fun StaggeredIn(index: Int, content: @Composable () -> Unit) {
    val appear = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        appear.animateTo(
            targetValue = 1f,
            animationSpec = tween(
                durationMillis = 200,
                delayMillis = index.coerceAtMost(10) * 22,
            ),
        )
    }
    Box(
        modifier = Modifier.graphicsLayer {
            alpha = appear.value
            translationY = (1f - appear.value) * 8.dp.toPx()
        },
    ) {
        content()
    }
}

/** 底栏的节点图入口：42dp 方块按钮，画一个三节点连线的示意图标。 */
@Composable
private fun GraphIconButton(onClick: () -> Unit) {
    val c = Spectrum.colors
    val shape = RoundedCornerShape(14.dp)
    val interaction = remember { MutableInteractionSource() }
    Box(
        modifier = Modifier
            .height(42.dp)
            .width(42.dp)
            .pressFeedback(interaction)
            .clip(shape)
            .background(c.card)
            .border(1.dp, c.borderStrong, shape)
            .clickable(interactionSource = interaction, indication = null, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Canvas(modifier = Modifier.size(20.dp)) {
            val w = size.width
            val h = size.height
            val box = w * 0.26f
            val stroke = 1.4f
            fun boxAt(x: Float, y: Float) {
                drawRoundRect(
                    color = c.textMuted,
                    topLeft = Offset(x, y),
                    size = Size(box, box * 0.8f),
                    cornerRadius = CornerRadius(2f),
                    style = Stroke(width = stroke),
                )
            }
            boxAt(w * 0.02f, h * 0.10f)
            boxAt(w * 0.70f, h * 0.10f)
            boxAt(w * 0.36f, h * 0.62f)
            drawLine(c.textDim, Offset(w * 0.28f, h * 0.20f), Offset(w * 0.36f, h * 0.62f), stroke)
            drawLine(c.textDim, Offset(w * 0.70f, h * 0.20f), Offset(w * 0.62f, h * 0.62f), stroke)
        }
    }
}



/** 按 VHS 声明的帧率循环播放一组预览帧。 */
@Composable
private fun VhsAnimationPlayback(
    animation: com.comfypilot.core.event.PreviewAnimation,
    refreshKey: Int = 0,
    modifier: Modifier = Modifier,
) {
    var frames by remember(animation, refreshKey) { mutableStateOf<List<android.graphics.Bitmap>>(emptyList()) }
    LaunchedEffect(animation, refreshKey) {
        frames = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) {
            animation.frames.mapNotNull { bytes ->
                android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            }
        }
    }
    var index by remember(animation) { mutableStateOf(0) }
    LaunchedEffect(animation, frames.size) {
        if (frames.size < 2) return@LaunchedEffect
        val frameDelay = (1000 / animation.rate.coerceAtLeast(1)).toLong().coerceAtLeast(40L)
        while (true) {
            kotlinx.coroutines.delay(frameDelay)
            index = (index + 1) % frames.size
        }
    }
    val bitmap = frames.getOrNull(index) ?: frames.lastOrNull()
    if (bitmap != null) {
        Image(
            bitmap = bitmap.asImageBitmap(),
            contentDescription = "采样预览",
            modifier = modifier,
            contentScale = ContentScale.Fit,
        )
    } else {
        androidx.compose.foundation.layout.Box(modifier = Modifier.fillMaxSize())
    }
}
/** 种子字段下的快捷操作：随机、使用上次、每次随机。 */
@Composable
private fun SeedActions(
    nodeId: Int,
    field: WorkflowField,
    onChange: (Int, String, JsonElement) -> Unit,
) {
    val c = Spectrum.colors
    val context = LocalContext.current
    var every by remember(nodeId, field.inputName) {
        mutableStateOf(SeedModeStore.isEveryRandom(context, nodeId))
    }
    val last = SeedModeStore.lastSeed(context, nodeId)
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        SeedChip("随机") {
            onChange(nodeId, field.inputName, JsonPrimitive(Random.nextLong(1, 2_147_483_647L)))
        }
        SeedChip("使用上次") {
            last?.let { onChange(nodeId, field.inputName, JsonPrimitive(it)) }
        }
        Spacer(Modifier.weight(1f))
        Text("每次随机", color = c.textMuted, fontSize = 10.sp)
        Switch(
            checked = every,
            onCheckedChange = {
                every = it
                SeedModeStore.setEveryRandom(context, nodeId, it)
            },
            colors = SwitchDefaults.colors(
                checkedThumbColor = c.accentInk,
                checkedTrackColor = c.accent,
            ),
        )
    }
}

@Composable
private fun SeedChip(text: String, onClick: () -> Unit) {
    val c = Spectrum.colors
    Text(
        text = text,
        color = c.accent,
        fontSize = 10.sp,
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(c.accentSoft)
            .clickable(onClick = onClick)
            .padding(horizontal = 9.dp, vertical = 5.dp),
    )
}
