package com.comfypilot.core.workflow

import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonPrimitive

/** rgthree 的 Power Lora Loader：前端虚拟节点，LoRA 参数藏在 widgets_values 对象数组里。 */
const val RGTHREE_POWER_LORA_TYPE = "Power Lora Loader (rgthree)"
const val DIRECTOR_NODE_TYPE = "MiniMaxH3Director"

/**
 * 工作流里的一个可编辑/可查看字段。
 *
 * [common] 只是"首屏常用"的推荐，不代表其他字段不能改；全部字段在 [WorkflowFieldView.nodes] 里。
 */
data class WorkflowField(
    val nodeId: Int,
    val nodeType: String,
    val nodeTitle: String?,
    val inputName: String,
    val label: String?,
    val type: String,
    val options: List<String>,
    val value: JsonElement?,
    val linked: Boolean,
    val widget: Boolean,
    val required: Boolean,
    val common: Boolean,
    /** 该输入由哪个节点驱动（穿透旁路后）；可编辑控件为 null。 */
    val fromNodeId: Int? = null,
    val fromSlot: Int? = null,
    /** 连线来源的可读标签，如 `#330 Seed (rgthree)`；用于在「由连线提供」后面点明来源。 */
    val fromNodeLabel: String? = null,
    /** 前端上传按钮类型：image / audio；null 表示普通控件。 */
    val uploadKind: String? = null,
    /**
     * 服务端把输入定义为非控件、但也没标 forceInput，且它是可选输入。
     * 这类输入通常是第三方前端自定义控件，客户端无法安全地按普通连线/控件处理。
     */
    val unsupportedControl: Boolean = false,
    /** 从父级 STRING JSON 中拆出的图片字段的路径；普通字段为空。 */
    val nestedPath: List<String> = emptyList(),
    /** 派生图片字段所属的父级输入名；普通字段为 null。 */
    val nestedParentInput: String? = null,
    /** 派生字段生成时父级 JSON 的原文，供上传前没有 override 时读取。 */
    val nestedParentValue: String? = null,
) {
    /** 没有可用值、需要用户填/连线的字段；用于把这类节点排在输入区最前面。 */
    val needsInput: Boolean
        get() = when {
            linked || unsupportedControl -> false
            widget -> value == null
            else -> required
        }
}

data class WorkflowNodeView(
    val id: Int,
    val type: String,
    val displayName: String,
    val title: String?,
    /** 生效后的节点模式（文件里的 mode 叠加用户开关），0 为正常执行。 */
    val mode: Int,
    val missing: Boolean,
    /** 前端专用节点（Reroute/Note/Label 等）：不参与执行，服务端也没有定义。 */
    val uiOnly: Boolean = false,
    /** 该节点在输出节点的上游，提交时会真正执行。 */
    val reachable: Boolean,
    /** 用户在本次会话里显式关闭了该节点（与文件里保存的 mode 分开）。 */
    val bypassed: Boolean = false,
    /**
     * 排序用的可达性：只看工作流原文和节点图选择，忽略本次会话的单节点开关。
     *
     * 关闭一个节点会让它（以及下游）不再提交，但输入区的顺序必须保持不变，
     * 否则节点会突然跳到列表底部。
     */
    val orderReachable: Boolean = reachable || bypassed,
    val fields: List<WorkflowField>,
    /** 子图展开出来的节点：来自哪个子图（`名称 (#实例id)`），普通节点为空。 */
    val subgraph: String? = null,
    /** 子图实例上的控件摘要，给输入区的分区头显示。 */
    val subgraphWidgets: String? = null,
    /** 排序用的“是否缺值”：同样忽略单节点开关，保持关闭前后的相对顺序。 */
    val orderNeedsInput: Boolean = reachable && fields.any { it.needsInput },
    /** 该节点可输出 MASK（如 LoadImage），参数页可为它编辑蒙版。 */
    val maskEditable: Boolean = false,
    /** MiniMax H3 Director 专用卡片的分镜摘要；其他节点为 null。 */
    val director: DirectorTimelineView? = null,
) {
    /**
     * 生效后的模式是否正常。保存为静音（2）/旁路（4）的节点，以及本次会话关闭的节点
     * 都为 false；界面上的开关必须读这个值，而不是只看用户覆盖集合。
     */
    val enabled: Boolean get() = mode == UiWorkflowParser.MODE_NORMAL

    /**
     * 只有会真正参与本次提交的节点才提示“待填写”。
     *
     * 未启用/被旁路的节点仍会列在“全部节点”里供查看，但它们不进入 prompt，
     * 缺值不该被算成用户必须补的输入，更不能排到输入区最前面。
     */
    val needsInput: Boolean get() = reachable && fields.any { it.needsInput }
}

data class WorkflowFieldView(
    val path: String,
    val name: String,
    val format: WorkflowFormat,
    /** 首屏"常用输入"：只放能直接改的控件，不包含被上游连线驱动的。 */
    val commonFields: List<WorkflowField>,
    val nodes: List<WorkflowNodeView>,
    val problems: List<BuildProblem>,
) {
    val allFields: List<WorkflowField> get() = nodes.flatMap { it.fields }
}

/**
 * 从网页格式工作流里提取字段，供"输入表单 / 全部节点"两个视图使用。
 *
 * 这里不负责提交，也不修改任何值；转换与校验以 [PromptBuilder] 为准。
 */
object WorkflowFields {

    private val TEXT_INPUTS = setOf("text", "prompt", "negative_prompt", "positive_prompt", "system_prompt")
    private val SEED_INPUTS = setOf("seed", "noise_seed")
    private val SIZE_INPUTS = setOf(
        "width", "height", "length", "batch_size", "megapixels", "aspect_ratio", "resolution",
    )
    private val SAMPLER_INPUTS = setOf("steps", "cfg", "denoise", "sampler_name", "scheduler")
    private val SAMPLER_NODES = setOf(
        "KSampler", "KSamplerAdvanced", "SamplerCustomAdvanced", "BasicScheduler", "KSamplerSelect", "RandomNoise",
    )

    fun build(
        document: WorkflowDocument,
        definitions: Map<String, NodeDefinition>,
        forcedNormalNodeIds: Set<Int> = emptySet(),
        enabledOutputIds: Set<Int>? = null,
        bypassedNodeIds: Set<Int> = emptySet(),
        enabledNodeIds: Set<Int> = emptySet(),
        removedLinkIds: Set<Int> = emptySet(),
        linkOverrides: List<InputLinkOverride> = emptyList(),
    ): WorkflowFieldView {
        if (document.format != WorkflowFormat.UI) {
            return WorkflowFieldView(
                path = document.path,
                name = document.name,
                format = document.format,
                commonFields = emptyList(),
                nodes = emptyList(),
                problems = emptyList(),
            )
        }

        val parsed = UiWorkflowParser.parse(document.raw)
            ?: return WorkflowFieldView(
                path = document.path,
                name = document.name,
                format = document.format,
                commonFields = emptyList(),
                nodes = emptyList(),
                problems = listOf(BuildProblem(message = "工作流不是有效的网页格式 JSON")),
            )
        val graph = parsed.withoutLinks(removedLinkIds).withInputLinks(linkOverrides).withEffectiveModes(
            forcedNormalNodeIds = forcedNormalNodeIds,
            bypassedNodeIds = bypassedNodeIds,
            enabledNodeIds = enabledNodeIds,
        )

        val resolver = UiGraphResolver(graph)
        val problems = mutableListOf<BuildProblem>()
        if (graph.hasSubgraphs) {
            problems += BuildProblem(message = "工作流包含子图（subgraph），当前版本不支持编辑")
        }

        val roots = outputRootIds(graph, definitions, enabledOutputIds)
        val reachable = reachableNodeIds(roots, graph, resolver)

        // 排序只看工作流原文 + 节点图选择：用户逐个开关节点不能让输入区重排。
        // 单节点开关会改变下游字段的连线来源，所以“缺值优先”也要在忽略开关的图上重算。
        val ordering = if (bypassedNodeIds.isEmpty() && enabledNodeIds.isEmpty()) {
            null
        } else {
            // 排序忽略「用户手动关闭」（避免节点跳位），但不能忽略「用户手动启用」：
            // 否则被恢复执行的节点仍被当成未启用，置顶与可达判断都不生效。
            val orderingGraph = parsed.withEffectiveModes(
                forcedNormalNodeIds = forcedNormalNodeIds,
                enabledNodeIds = enabledNodeIds,
            )
            val orderingResolver = UiGraphResolver(orderingGraph)
            val orderingReachable = reachableNodeIds(
                outputRootIds(orderingGraph, definitions, enabledOutputIds),
                orderingGraph,
                orderingResolver,
            )
            val orderingNeedsInput = orderingGraph.nodes
                .filter { it.id in orderingReachable }
                .filter { node ->
                    buildNode(
                        node = node,
                        definitions = definitions,
                        resolver = orderingResolver,
                        reachable = true,
                        bypassed = false,
                        orderReachable = true,
                        orderNeedsInput = false,
                    ).needsInput
                }
                .mapTo(mutableSetOf()) { it.id }
            orderingReachable to orderingNeedsInput
        }

        val nodes = graph.nodes
            .sortedWith(compareBy({ it.order }, { it.id }))
            .map { node ->
                buildNode(
                    node = node,
                    definitions = definitions,
                    resolver = resolver,
                    reachable = node.id in reachable,
                    bypassed = node.id in bypassedNodeIds,
                    orderReachable = ordering?.first?.contains(node.id) ?: (node.id in reachable),
                    orderNeedsInput = ordering?.second?.contains(node.id),
                )
            }

        val byId = graph.nodes.associateBy { it.id }
        val labeledNodes = nodes.map { view ->
            view.copy(
                fields = view.fields.map { field ->
                    val sourceId = field.fromNodeId ?: return@map field
                    val source = byId[sourceId]
                    val label = if (source == null) {
                        "#$sourceId"
                    } else {
                        "#$sourceId " + (source.title?.takeIf { it.isNotBlank() } ?: source.type)
                    }
                    field.copy(fromNodeLabel = label)
                },
            )
        }

        val common = labeledNodes.filter { it.reachable }.flatMap { it.fields }
            .filter { it.common && it.widget && !it.linked }
            .distinctBy { it.nodeId to it.inputName }

        return WorkflowFieldView(
            path = document.path,
            name = document.name,
            format = document.format,
            commonFields = common,
            nodes = labeledNodes,
            problems = problems,
        )
    }

    private fun buildNode(
        node: UiNode,
        definitions: Map<String, NodeDefinition>,
        resolver: UiGraphResolver,
        reachable: Boolean,
        bypassed: Boolean,
        orderReachable: Boolean,
        /** 排序用的缺值标记；null = 与当前字段一致（没有单节点开关时）。 */
        orderNeedsInput: Boolean?,
    ): WorkflowNodeView {
        val definition = definitions[node.type]
        if (definition == null || definition.missing) {
            // 前端专用节点（Reroute / Note / Label …）本来就服务端没有定义，
            // 它们不参与执行，不该显示成"提交会被拒绝"。
            val uiOnly = VirtualNodes.isVirtual(node.type)
            return WorkflowNodeView(
                id = node.id,
                type = node.type,
                displayName = definition?.displayName ?: node.type,
                title = node.title,
                mode = node.mode,
                missing = !uiOnly,
                uiOnly = uiOnly,
                reachable = reachable,
                bypassed = bypassed,
                orderReachable = orderReachable,
                fields = emptyList(),
                orderNeedsInput = orderNeedsInput ?: false,
                subgraph = node.subgraph,
                subgraphWidgets = node.subgraphWidgets,
            )
        }

        val frontendControlNames = node.inputs.mapNotNull { it.widgetName }.toSet()
        val widgetDefs = definition.inputs.filter {
            !it.forceInput && (it.isWidget || it.name in frontendControlNames)
        }
        val widgetValues = WidgetValueReader.read(node, widgetDefs, mutableListOf(), mutableListOf())
        val byName = definition.inputs.associateBy { it.name }

        val linkedNames = mutableSetOf<String>()
        val origins = mutableMapOf<String, ResolvedLink>()
        node.inputs.forEachIndexed { index, input ->
            if (input.linkId == null) return@forEachIndexed
            val base = byName[input.name] ?: byName[input.name.substringBeforeLast('.', "")]
            if (base == null) return@forEachIndexed
            val resolved = resolver.resolve(node, index)
            if (resolved != null) {
                linkedNames += base.name
                origins[base.name] = resolved
            }
        }

        val labels = node.inputs.associate { it.name to it.localizedName }
        val fields = mutableListOf<WorkflowField>()
        val seen = mutableSetOf<String>()

        for (declared in definition.inputs) {
            if (!seen.add(declared.name)) continue
            val linked = declared.name in linkedNames
            val requiredForUi = declared.required && !declared.autogrow && !declared.dynamic
            fields += WorkflowField(
                nodeId = node.id,
                nodeType = node.type,
                nodeTitle = node.title,
                inputName = declared.name,
                label = labels[declared.name] ?: declared.name,
                type = declared.type,
                options = declared.options,
                value = widgetValues[declared.name],
                linked = linked,
                widget = declared.isWidget,
                // 自动增长 / 动态输入在 API 里可以一个值都没有，PromptBuilder 也只在
                // !autogrow && !dynamic 时才把缺失当阻断；界面必须用同一套判定，
                // 否则会出现「红字说提交会被拒绝，实际能提交」的矛盾。
                required = requiredForUi,
                common = isCommon(node.type, declared),
                fromNodeId = origins[declared.name]?.nodeId,
                fromSlot = origins[declared.name]?.slot,
                uploadKind = when {
                    declared.audioUpload -> "audio"
                    declared.imageUpload -> "image"
                    node.type == "LoadAudio" && declared.name == "audio" -> "audio"
                    node.type == "LoadImage" && declared.name == "image" -> "image"
                    else -> null
                },
                unsupportedControl = isUnsupportedControl(
                    declared,
                    linked,
                    requiredForUi,
                    frontendControl = declared.name in frontendControlNames,
                ),
            )

            if (declared.autogrow) {
                // 自动增长输入在 API 里是 `name.sub` 的多个键，逐个列出来。
                node.inputs.filter { it.name.startsWith(declared.name + ".") }.forEach { sub ->
                    if (!seen.add(sub.name)) return@forEach
                    val index = node.inputs.indexOf(sub)
                    fields += WorkflowField(
                        nodeId = node.id,
                        nodeType = node.type,
                        nodeTitle = node.title,
                        inputName = sub.name,
                        label = sub.localizedName ?: sub.name.substringAfter('.'),
                        type = sub.type,
                        options = emptyList(),
                        value = null,
                        linked = index >= 0 && resolver.resolve(node, index) != null,
                        widget = false,
                        required = false,
                        common = false,
                    )
                }
            }
        }

        if (node.type == RGTHREE_POWER_LORA_TYPE) {
            fields += powerLoraFields(node, definitions)
        }

        fields += nestedImageFields(fields.toList())

        val director = if (node.type == DIRECTOR_NODE_TYPE) {
            val timeline = fields.firstOrNull {
                it.inputName == "timeline_data" && it.nestedParentInput == null
            }?.value
            val taskType = fields.firstOrNull { it.inputName == "task_type" }?.value
            val timelineText = (timeline as? kotlinx.serialization.json.JsonPrimitive)
                ?.takeIf { it.isString }?.content
            val taskText = (taskType as? kotlinx.serialization.json.JsonPrimitive)
                ?.takeIf { it.isString }?.content.orEmpty()
            timelineText?.let { DirectorTimelineParser.parse(it, taskText) }
        } else {
            null
        }

        return WorkflowNodeView(
            id = node.id,
            type = node.type,
            displayName = definition.displayName,
            title = node.title,
            mode = node.mode,
            missing = false,
            reachable = reachable,
            bypassed = bypassed,
            orderReachable = orderReachable,
            fields = fields,
            orderNeedsInput = orderNeedsInput ?: (reachable && fields.any { it.needsInput }),
            maskEditable = "MASK" in definition.outputs,
            subgraph = node.subgraph,
            subgraphWidgets = node.subgraphWidgets,
            director = director,
        )
    }

    /**
     * 从 STRING JSON 中拆出 imageFile 叶子，生成仅供上传 UI 使用的派生字段。
     * 派生字段的 inputName 不能占用真实 API 输入名；上传时由界面写回父级 JSON。
     */
    private fun nestedImageFields(parents: List<WorkflowField>): List<WorkflowField> {
        val result = mutableListOf<WorkflowField>()
        for (parent in parents) {
            if (!parent.widget || parent.linked || parent.type != "STRING" || parent.uploadKind != null) {
                continue
            }
            val raw = (parent.value as? JsonPrimitive)?.takeIf { it.isString }?.content ?: continue
            val refs = NestedJsonImages.extract(raw) ?: continue
            refs.forEachIndexed { index, ref ->
                result += WorkflowField(
                    nodeId = parent.nodeId,
                    nodeType = parent.nodeType,
                    nodeTitle = parent.nodeTitle,
                    inputName = "${parent.inputName}.__image_$index",
                    label = "${parent.label ?: parent.inputName} · ${ref.label}",
                    type = "IMAGE",
                    options = emptyList(),
                    value = JsonPrimitive(ref.value),
                    linked = false,
                    widget = true,
                    required = false,
                    common = false,
                    uploadKind = "image",
                    nestedPath = ref.path,
                    nestedParentInput = parent.inputName,
                    nestedParentValue = raw,
                )
            }
        }
        return result
    }

    /**
     * Power Lora Loader 的条目不是普通控件：开关 / 名称 / 权重都藏在 `widgets_values`
     * 的对象数组里。不把这些列出来，用户就只能看到「LoRA 识别到了，但参数改不了」。
     */
    private fun powerLoraFields(
        node: UiNode,
        definitions: Map<String, NodeDefinition>,
    ): List<WorkflowField> {
        val raw = node.widgets ?: return emptyList()
        val options = definitions["LoraLoader"]?.inputs
            ?.firstOrNull { it.name == "lora_name" }?.options.orEmpty()
        // 兜底：服务端定义还没到、或 lora_name 候选为空时，至少列出本节点已有的名字，
        // 用户仍然可以改权重/开关，不会只剩“当前一项”。
        val nodeLoras = raw.mapNotNull { element ->
            ((element as? JsonObject)?.get("lora") as? JsonPrimitive)?.contentOrNull
        }.filter { it.isNotBlank() }
        val choiceOptions = (options + nodeLoras).distinct()
        // 网页端默认只画一个权重：CLIP 没接线时 strengthTwo 为空、复用 MODEL 权重。
        // 只有 CLIP 接了线，或文件里真的存了第二个权重，才拆成两项展示。
        val clipConnected = node.inputs.any { it.name == "clip" && it.linkId != null }
        val result = mutableListOf<WorkflowField>()
        var index = 0
        for (element in raw) {
            val entry = element as? JsonObject ?: continue
            if (entry["type"] != null) continue
            val loraElement = entry["lora"] as? JsonPrimitive ?: continue
            index += 1
            val lora = loraElement.contentOrNull ?: ""
            val on = (entry["on"] as? JsonPrimitive)?.contentOrNull?.toBooleanStrictOrNull() ?: true
            val strength = (entry["strength"] as? JsonPrimitive)?.contentOrNull?.toDoubleOrNull() ?: 1.0
            val second = (entry["strengthTwo"] as? JsonPrimitive)?.contentOrNull?.toDoubleOrNull()
            val showClipStrength = clipConnected || second != null
            result += WorkflowField(
                nodeId = node.id,
                nodeType = node.type,
                nodeTitle = node.title,
                inputName = "lora_${index}.on",
                label = "LoRA $index · 启用",
                type = "BOOLEAN",
                options = emptyList(),
                value = JsonPrimitive(on),
                linked = false,
                widget = true,
                required = false,
                common = false,
            )
            result += WorkflowField(
                nodeId = node.id,
                nodeType = node.type,
                nodeTitle = node.title,
                inputName = "lora_${index}.lora",
                label = "LoRA $index · 名称",
                type = "COMBO",
                options = (choiceOptions + lora).distinct(),
                value = JsonPrimitive(lora),
                linked = false,
                widget = true,
                required = false,
                common = false,
            )
            result += WorkflowField(
                nodeId = node.id,
                nodeType = node.type,
                nodeTitle = node.title,
                inputName = "lora_${index}.strength",
                label = if (showClipStrength) "LoRA $index · MODEL 权重" else "LoRA $index · 权重",
                type = "FLOAT",
                options = emptyList(),
                value = JsonPrimitive(strength),
                linked = false,
                widget = true,
                required = false,
                common = false,
            )
            if (showClipStrength) {
                result += WorkflowField(
                    nodeId = node.id,
                    nodeType = node.type,
                    nodeTitle = node.title,
                    inputName = "lora_${index}.strengthTwo",
                    label = "LoRA $index · CLIP 权重",
                    type = "FLOAT",
                    options = emptyList(),
                    // strengthTwo 为空表示跟随 MODEL 权重；展示实际生效值，避免看起来像 0。
                    value = JsonPrimitive(second ?: strength),
                    linked = false,
                    widget = true,
                    required = false,
                    common = false,
                )
            }
        }
        return result
    }

    /** 本次要提交的输出节点：模式正常、确实是输出节点，且在选中的节点图里。 */
    private fun outputRootIds(
        graph: UiGraph,
        definitions: Map<String, NodeDefinition>,
        enabledOutputIds: Set<Int>?,
    ): Set<Int> = graph.nodes
        .filter { node ->
            node.mode == UiWorkflowParser.MODE_NORMAL &&
                definitions[node.type]?.isOutputNode == true &&
                (enabledOutputIds == null || node.id in enabledOutputIds)
        }
        .map { it.id }
        .toSet()

    /**
     * 可选、无连线、服务端定义为非控件、也没有 forceInput 的输入，通常是第三方
     * 前端自定义控件（如 Director 的分组控件）。不要把它误报成“可选连线”。
     */
    internal fun isUnsupportedControl(
        input: NodeInputDef,
        linked: Boolean,
        required: Boolean,
        frontendControl: Boolean = false,
    ): Boolean = !linked &&
        !input.isWidget &&
        !input.forceInput &&
        !input.autogrow &&
        !input.dynamic &&
        (frontendControl || !required)

    private fun isCommon(nodeType: String, input: NodeInputDef): Boolean = when {
        input.type == "STRING" && input.name in TEXT_INPUTS -> true
        nodeType == "LoadImage" && input.name == "image" -> true
        nodeType == "LoadAudio" && input.name == "audio" -> true
        input.name in SEED_INPUTS -> true
        input.controlAfterGenerate -> true
        input.name in SIZE_INPUTS -> true
        nodeType in SAMPLER_NODES && input.name in SAMPLER_INPUTS -> true
        else -> false
    }
}
