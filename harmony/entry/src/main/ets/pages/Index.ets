import { nativeVersion } from 'libentry.so';
import { bundleManager, common, ConfigurationConstant, Want } from '@kit.AbilityKit';
import { DEBUG } from 'BuildProfile';
import { image } from '@kit.ImageKit';
import { util } from '@kit.ArkTS';
import { pasteboard } from '@kit.BasicServicesKit';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { commentManager, productViewManager } from '@kit.AppGalleryKit';
import { AnimatorOptions, AnimatorResult, promptAction } from '@kit.ArkUI';
import { http, connection } from '@kit.NetworkKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import {
  BridgeCatalog,
  BridgeMonitor,
  BridgeOutput,
  BridgePreview,
  PreviewAnimationPayload,
  BridgeState,
  BridgeTask,
  BridgeWorkflow,
  CatalogEntry,
  ComfyBridge,
  TaskRestoreResult,
} from '../bridge/ComfyBridge';
import { PinnedNodeStore } from '../bridge/PinnedNodeStore';
import { HiddenNodeStore } from '../bridge/HiddenNodeStore';
import { WorkflowDraftStore } from '../bridge/WorkflowDraftStore';
import { AiAssistant, AiApplyOutcome, AiChatMessage, AiConfig, AiHost, AiImage, AiPending, AiQuestion, AiSessionInfo, AI_AVAILABLE, AI_NOTICE } from '../ai/AiAssistant';

import { aiPlainText, isToolResult } from '../ai/AiText';
import { AppUpdateService, AppUpdateOutcome } from '../update/AppUpdateService';
import { aiDetectGenModel, aiGenerationGuide } from '../ai/AiPrompt';
import { PinnedWorkflowStore } from '../bridge/PinnedWorkflowStore';
import { NodeNoteStore } from '../bridge/NodeNoteStore';
import { AddressEntry, AddressStore } from '../bridge/AddressStore';
import { DismissedErrorStore } from '../bridge/DismissedErrorStore';
import { AppearanceStore } from '../bridge/AppearanceStore';
import { SubmitPrefs } from '../bridge/SubmitPrefs';
import { WeakNetworkPrefs } from '../bridge/WeakNetworkPrefs';
import { LocalWorkflowItem, LocalWorkflowStore } from '../bridge/LocalWorkflowStore';
import { BackupManager, BackupRestoreSummary } from '../backup/BackupManager';
import { SeedPrefs } from '../bridge/SeedPrefs';
import { ReviewPromptStore } from '../bridge/ReviewPromptStore';
import { isWaterfallPath, waterfallPathOf, waterfallSourcePath } from '../bridge/WaterfallMark';
import { ClientIdStore } from '../bridge/ClientIdStore';
import { TaskNotifier } from '../notify/TaskNotifier';
import { emptyServerStats, fetchServerStats, sameServerStats, ServerStats } from '../bridge/ServerStats';
import { Palette, Spectrum } from '../theme/Spectrum';
import { MaskEditor } from '../workflow/MaskEditor';
import { PrivacyConsentService, PrivacyConsentStatus } from '../bridge/PrivacyConsentService';
import { HuaweiAccountService, HuaweiProfile } from '../account/HuaweiAccountService';
import { ArtifactDownloader, ArtifactDownloadResult } from '../artifact/ArtifactDownloader';
import { VideoThumb } from '../artifact/VideoThumb';
import { VideoPlayer } from '../artifact/VideoPlayer';
import { AudioPlayer } from '../artifact/AudioPlayer';
import { ImageUploader, PickedImage } from '../workflow/ImageUploader';
import { WorkflowGraphOverlay } from '../workflow/WorkflowGraphOverlay';
import {
  BuildProblemView,
  DisableImpactResponse,
  DirectorSegmentView,
  GraphLinkOverride,
  NodeFieldRow,
  PromptResponse,
  WorkflowFieldView,
  WorkflowGraphView,
  WorkflowNodeView,
  WorkflowViewResponse,
} from '../model/WorkflowTypes';

interface EmptyDirectorImage {
  imageFile: string;
}

/** 项目地址：GitHub 仓库首页，不带 /releases 路径。 */
const PROJECT_URL: string = 'https://github.com/Fly-Noz/ComfyPilot';const ICP_NUMBER: string = '豫ICP备2026059527号';
const ICP_LINK: string = 'https://beian.miit.gov.cn/';
const REVIEW_USAGE_THRESHOLD_MS: number = 60 * 60 * 1000;
/** 未接入应用市场隐私服务（如本地调试包）时，打开已托管的政策正文。 */
const PRIVACY_POLICY_FALLBACK_URL: string =
  'https://agreement-drcn.hispace.dbankcloud.cn/index.html?lang=zh&agreementId=2090195770002119424';

/**
 * 版本号从包信息读，别在页面上再写死一份——之前「关于」页就停在 0.2.0 没跟上。
 * 读失败时退回一个占位，至少不显示空白。
 */
const APP_VERSION: string = readAppVersion();

function readAppVersion(): string {
  try {
    const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    return info.versionName.length > 0 ? info.versionName : '0.2.1';
  } catch (err) {
    return '0.2.1';
  }
}

/**
 * AI 图标的形状，画在 24×24 的视口里。
 *
 * 每组是「起点 x,y」+ 4 组「控制点 x,y, 终点 x,y」，用二次贝塞尔画出内凹的四角星。
 * 和 Android 的 AiGlyph 是同一组坐标，改形状要两边一起改。
 */
const GLYPH_STAR_MAIN: number[] = [
  9.6, 5, 12.5, 10.5, 18, 13.4, 12.5, 16.3, 9.6, 21.8, 6.7, 16.3, 1.2, 13.4, 6.7, 10.5, 9.6, 5,
];

/** 右上角的小星：两颗一起才读得出「闪」，单画一颗像普通的星标收藏。 */
const GLYPH_STAR_CROWN: number[] = [
  19.8, 1.2, 21, 3.4, 23.2, 4.6, 21, 5.8, 19.8, 8, 18.6, 5.8, 16.4, 4.6, 18.6, 3.4, 19.8, 1.2,
];

/** 小尺寸专用：只留主星，居中放大到画布边缘。 */
const GLYPH_STAR_SOLO: number[] = [
  12, 2, 15.6, 8.4, 22, 12, 15.6, 15.6, 12, 22, 8.4, 15.6, 2, 12, 8.4, 8.4, 12, 2,
];

/** 服务器性能条的轮询间隔（毫秒）；页面不可见时会整个停掉。 */
const STATS_POLL_MS: number = 2000;

function emptyTask(): BridgeTask {
  return {
    id: '',
    promptId: null,
    name: null,
    workflowPath: null,
    state: '',
    percent: 0,
    progressValue: 0,
    progressMax: 0,
    progressNode: null,
    outputs: 0,
    outputRefs: [],
    error: null,
    updatedAtMs: 0,
    createdAtMs: 0,
    nodeDone: 0,
  };
}

function emptyOutput(): BridgeOutput {
  return {
    nodeId: '',
    kind: '',
    filename: '',
    subfolder: '',
    type: '',
    displayName: '',
    mime: '',
    image: false,
    video: false,
    audio: false,
    path: '',
  };
}

function emptyCatalog(): BridgeCatalog {
  return { state: 'idle', entries: [] };
}

function emptyWorkflow(): BridgeWorkflow {
  return {
    loadingPath: null,
    path: null,
    name: null,
    format: '',
    error: null,
    nodeClasses: 0,
    nodeInfo: 0,
  };
}

function emptyView(): WorkflowViewResponse {
  return {
    ok: false,
    state: 'empty',
    message: '',
    path: '',
    name: '',
    format: '',
    defaultGraphIds: [],
    selectedGraphIds: [],
    bypassedNodeIds: [],
    enabledNodeIds: [],
    graphs: [],
    graph: { nodes: [], links: [], groups: [], activeNodeIds: [], disabledNodeIds: [] },
    nodes: [],
    commonFields: [],
    problems: [],
    warnings: [],
    pendingNodeClasses: [],
    missingNodeClasses: [],
    canSubmit: false,
    blockReason: '不可提交：还没有打开工作流',
    prompt: null,
  };
}

/** 性能条百分比的补间显示值；-1 表示该指标缺失（整格省略，不补 0）。 */
interface ShownStats {
  ram: number;
  vram: number;
  cpu: number;
  gpu: number;
}

function emptyShownStats(): ShownStats {
  return { ram: -1, vram: -1, cpu: -1, gpu: -1 };
}

/** 缺失的监控指标按 -1 处理，性能条据此判断"这一格要不要画"。 */
function shownNumber(value: number | null): number {
  return value === null || !Number.isFinite(value) ? -1 : Math.round(value);
}

/**
 * 只比较性能条真正会显示的数字（四舍五入后）。 
 * 监控帧的 receivedAtMs 每秒都变，读数没变时就不该重绘整条性能条。 
 */
function sameMonitor(a: BridgeMonitor | null, b: BridgeMonitor | null): boolean {
  if (a === null || b === null) {
    return a === b;
  }
  return shownNumber(a.cpu) === shownNumber(b.cpu) &&
    shownNumber(a.ram) === shownNumber(b.ram) &&
    shownNumber(a.gpu) === shownNumber(b.gpu) &&
    shownNumber(a.vram) === shownNumber(b.vram) &&
    shownNumber(a.temperature) === shownNumber(b.temperature) &&
    a.gpuName === b.gpuName;
}

interface PreviewPayload {
  ok: boolean;
  promptId?: string | null;
  nodeId?: string | null;
  receivedAtMs?: number;
  bytes?: number;
  image?: string;
  message?: string;
}

/** bindPopup 的 onStateChange 参数；ArkTS 不允许用对象字面量直接当类型。 */
interface PopupStateEvent {
  isVisible: boolean;
}

/** 工作流会话状态快照：节点图选择 + 节点开关，按 host+path 落盘。 */
interface SessionStateSnapshot {
  graphs?: string[];
  bypassed?: number[];
  enabled?: number[];
}

class PageAiHost implements AiHost {
  buildViewJson: () => string = () => '';
  stateJson: () => string = () => '{}';
  applyProposal: (proposal: string) => AiApplyOutcome = () => {
    return { ok: false, errors: [], changes: [], openWorkflow: '', editCount: 0 };
  };
  submit: () => boolean = () => false;
  openWorkflow: (path: string) => boolean = () => false;
  availableWorkflows: () => string[] = () => [];
  currentWorkflow: () => string = () => '';
  queryGraphs: () => string = () => '{"graphs":[]}';
  queryNodes: (args: string) => string = () => '{"nodes":[]}';
  queryNode: (args: string) => string = () => '{"error":"未实现"}';
  digestJson: () => string = () => '{}';
  promptGuide: () => string = () => '';
  fieldValues: (keysJson: string) => string = () => '{}';
  taskSummary: (waitSeconds: number) => Promise<string> = (waitSeconds: number) => Promise.resolve('[]');
}

interface NodeQueryProbe {
  query?: string;
  limit?: number;
}

interface NodeIdProbe {
  id?: number;
}

interface AiBridgeEdit {
  node: number;
  input: string;
  value: string | number | boolean | null;
}

interface AiBridgeResult {
  ok: boolean;
  message?: string;
  errors?: string[];
  changes?: string[];
  edits?: AiBridgeEdit[];
  bypassed?: number[];
  enabled?: number[];
  graphs?: string[] | null;
  openWorkflow?: string;
}

/** 国内 AI 服务商预设：选完自动填地址与模型；模型名以厂商文档为准，仍可手改。 */
interface AiProviderPreset {
  name: string;
  baseUrl: string;
  model: string;
}

const AI_PROVIDER_PRESETS: AiProviderPreset[] = [
  { name: 'DeepSeek（推荐）', baseUrl: 'https://api.deepseek.com', model: 'deepseek-flash' },
  { name: 'DeepSeek V4 Pro', baseUrl: 'https://api.deepseek.com', model: 'deepseek-v4-pro' },
  { name: '通义千问 Qwen3.8 Max', baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1', model: 'qwen3.8-max' },
  { name: '通义千问 Flash', baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1', model: 'qwen3.8-flash' },
  { name: 'Kimi', baseUrl: 'https://api.moonshot.cn/v1', model: 'kimi-k3' },
  { name: '智谱 GLM', baseUrl: 'https://open.bigmodel.cn/api/paas/v4', model: 'glm-5.3' },
];

@Entry
@Component
struct Index {
  @State baseUrl: string = 'http://127.0.0.1:8188';
  /** 最近连接过的地址（冷启动从这里恢复）与地址历史（最新在前）。 */
  @State addressHistory: AddressEntry[] = [];
  @State lastUsedUrl: string = '';
  @State addressMenuOpen: boolean = false;
  /** 已成功加载（或已失败）的图片 URL：控制骨架显隐与淡入。 */
  @State loadedImageUrls: string[] = [];
  /** 当前展开子图面板的父图 id（空串表示没有展开）。 */
  @State openChildGraphId: string = '';
  /** 地址输入框实测宽度（vp）：历史下拉按它对齐，不再用固定 300vp。 */
  @State addressFieldWidth: number = 0;
  /** 性能条的数据；拿不到的项保持 -1 / ''，页面直接跳过。 */
  @State serverStats: ServerStats = emptyServerStats();
  /**
   * 状态帧顶层的 Crystools 监控采样（CPU/GPU/温度/内存/显存）。 
   *
   * 它每秒都会变，所以单独存一份 @State 只给性能条读：summaryKey 里没有它， 
   * 不会触发 refreshView()，工作流视图不会被每秒重建。 
   */
  @State monitor: BridgeMonitor | null = null;
  /** 性能条展开/收起；收起时只剩一行标题，纯界面状态，不进 summaryKey。 */
  @State statsExpanded: boolean = false;
  /** 本地导入工作流列表与待删除路径。 */
  @State localWorkflows: LocalWorkflowItem[] = [];
  @State localDeletePath: string = '';
  /** 释放主机显存：确认框、请求中、结果提示。 */
  @State freeDialogOpen: boolean = false;
  @State freeing: boolean = false;
  @State freeCooldown: boolean = false;
  @State freeNote: string = '';
  /** 进度条轨道实测宽度（vp）；填充按它算绝对宽度，不用百分比。 */
  @State progressTrackWidth: number = 0;
  @State taskTrackWidth: number = 0;
  /** 页面切换方向：true=进入下一层（从右侧滑入），false=返回（退出到右侧）。 */
  @State navForward: boolean = true;
  /** 当前被按住的控件 key；同一时刻只可能有一个手指按下，单值就够。 */
  @State pressedKey: string = '';
  /** 骨架屏呼吸相位（0.35↔0.7）。 */
  @State skeletonPhase: number = 0.35;
  /** 空状态轻浮相位（0→1，2.6s 往返）。 */
  @State floatPhase: number = 0;
  /** 性能条百分比的补间显示值；-1 表示缺失。 */
  @State shownStats: ShownStats = emptyShownStats();
  /** 分段页签滑动底板的轨道宽度与自身宽度（vp，由 onAreaChange 量出）。 */
  @State tabTrackWidth: number = 0;
  @State tabIndicatorWidth: number = 0;
  /** 被用户关掉的错误提示 key：`taskId|errorText`，按工作流持久化。 */
  @State dismissedErrorKey: string = '';
  @State running: boolean = false;
  @State label: string = '未连接';
  @State generation: number = 0;
  @State wsOpens: number = 0;
  @State wsLastFrameAtMs: number = 0;
  @State network: string = '-';
  @State tasks: BridgeTask[] = [];
  /** 队列计数：共享层状态帧里的 queueRunning / queuePending，对应 Android state.queue。 */
  @State queueRunning: number = 0;
  @State queuePending: number = 0;
  @State notice: string = '';
  @State logs: string[] = [];
  @State storageReady: boolean = false;
  @State storageLabel: string = '存储初始化中…';

  @State tab: number = 0;
  @State detailTab: number = 0;
  @State waterfallAuto: boolean = false;
  @State waterfallError: string = '';
  @State waterfallClearedAt: number = 0;
  @State waterfallLastVisible: number = 0;
  @State waterfallRatios: Record<string, number> = {};
  @State waterfallTarget: number = 10;
  @State waterfallRemaining: number = 10;
  @State waterfallBatchId: string = '';
  private waterfallTimer: number = -1;
  private waterfallLastSubmitAt: number = 0;
  private waterfallResumeOnShow: boolean = false;
  private waterfallPreviewCache: Map<string, image.PixelMap> = new Map();
  @State catalog: BridgeCatalog = emptyCatalog();
  @State workflow: BridgeWorkflow = emptyWorkflow();
  @State selectedPath: string = '';
  @State view: WorkflowViewResponse = emptyView();
  @State viewLoading: boolean = false;
  @State nodeDefsRetrying: boolean = false;
  @State viewError: string = '';
  /** 子图展开簇默认展开；折叠后只留一行分区头。 */
  @State collapsedSubgraphs: string[] = [];
  @State graphIds: string[] = [];
  @State graphsInitialized: boolean = false;
  /**
   * 本次会话里被用户逐个关闭 / 重新启用的节点。 
   *
   * 和 `graphIds` 一样只存在于宿主内存，随每次视图/prompt 请求送给共享层；
   * 切换工作流时清空（Android 侧这两个集合在共享会话状态里，语义一致）。 
   * 两者互斥且关闭优先：同一个 id 不会同时出现在两个集合里。 
   */
  @State bypassedIds: number[] = [];
  @State enabledIds: number[] = [];
  /** 待确认的「关闭节点」：只有共享层判定会破坏工作流时才会 >= 0。 */
  @State bypassConfirmNodeId: number = -1;
  @State bypassConfirmReason: string = '';
  @State pinnedIds: number[] = [];
  @State hiddenIds: number[] = [];
  @State hiddenExpanded: boolean = false;
  @State pinnedWorkflowPaths: string[] = [];
  @State editTick: number = 0;
  @State submitting: boolean = false;
  /** 提交成功后按钮短暂显示「已提交 ✓」。 */
  @State submitFlash: boolean = false;
  /** 任务状态轨旧颜色的淡出进度（1→0）与完成脉冲的透明度（1→0）。 */
  @State railFade: number = 1;
  @State railTick: number = 0;
  @State railVisible: boolean = false;
  @State donePulseAlpha: number = 0;
  @State pulseTaskId: string = '';
  @State submitNotice: string = '';
  @State confirmOpen: boolean = false;
  /** 统一确认弹窗：所有"需要二次确认"的动作都走这一套样式。 */
  @State promptConfirmOpen: boolean = false;
  @State promptTitle: string = '';
  @State promptMessage: string = '';
  @State promptPrimary: string = '确定';
  @State promptDanger: boolean = false;
  private promptConfirmAction: () => void = () => {};
  @State confirmWarnings: string[] = [];
  @State confirmPrompt: string = '';

  @State uploadingField: string = '';
  @State uploadErrorKey: string = '';
  @State uploadError: string = '';
  @State uploadNoticeKey: string = '';
  @State uploadNotice: string = '';
  @State maskEditorOpen: boolean = false;
  @State maskEditorField: WorkflowFieldView | null = null;
  @State maskEditorUri: string = '';
  @State maskEditorName: string = '';
  @State maskEditorBase64: string = '';
  @State maskEditorSession: number = 0;
  @State maskUnsupportedOpen: boolean = false;

  @State nodeNotesVersion: number = 0;
  @State previewVersion: number = 0;
  @State noteEditorId: number = -1;
  @StorageLink('appearanceMode') appearanceMode: string = 'system';
  @StorageProp('systemDark') @Watch('onSystemDarkChange') systemDark: boolean = true;
  /** 系统栏高度（px），由 EntryAbility 发布；页面据此给内容留安全边距。 */
  @StorageProp('statusBarPx') statusBarPx: number = 0;
  @StorageProp('navBarPx') navBarPx: number = 0;
  @State isDark: boolean = true;
  @State tasksOpen: boolean = false;
  @State connectView: boolean = false;
  @State tutorialOpen: boolean = false;
  @State settingsOpen: boolean = false;
  /** 诊断日志独立一页，不再并进设置/高级。 */
  @State diagnosticsOpen: boolean = false;
  /** 关于页：从设置进入，返回时回到设置。 */
  @State aboutOpen: boolean = false;
  /** 关于页内的许可证说明浮层。 */
  @State licenseOpen: boolean = false;
  /** 隐私协议同意后才放行 bootstrap（数据库、AI、桥接、通知权限）。 */
  @State privacyReady: boolean = false;
  @State privacyBlocked: boolean = false;
  @State privacyUnavailable: boolean = false;
  @State updateChecking: boolean = false;
  /** 关于页「检查更新」的副标题。 */
  @State updateNote: string = '';
  @State noteDraft: string = '';
  @State nodeQuery: string = '';
  @State traitFilter: number[] = [];
  /** 图选择器下拉面板的展开状态。 */
  @State graphMenuOpen: boolean = false;
  /** 「全部节点」面板的展开状态（对应 Android 的 ModalBottomSheet）。 */
  @State allNodesOpen: boolean = false;
  /** 节点图预览浮层与本次会话的连线编辑。 */
  @State graphOpen: boolean = false;
  @State removedLinkIds: number[] = [];
  @State linkOverrides: GraphLinkOverride[] = [];
  /** 节点卡片展开集合；expandedSeed 为 false 时用 autoExpandedIds() 的自动展开。 */
  @State expandedIds: number[] = [];
  @State expandedSeed: boolean = false;

  @State artifactOpen: boolean = false;
  @State artifactTask: BridgeTask = emptyTask();
  @State previewOpen: boolean = false;
  @State previewScale: number = 1;
  @State previewOffsetX: number = 0;
  @State previewOffsetY: number = 0;
  private previewBaseScale: number = 1;
  private previewBaseX: number = 0;
  private previewBaseY: number = 0;
  @State previewOutput: BridgeOutput = emptyOutput();
  /** 当前预览在 outputRefs 里的下标；切换按钮只改这个值，避免对象 key 对不上时永远停在第 1 张。 */
  @State previewCursor: number = 0;
  @State previewCanPrev: boolean = false;
  @State previewCanNext: boolean = false;
  @State artifactCrossNotice: string = '';
  @State previewError: boolean = false;
  /** 底栏提示的自动收起定时器句柄（-1 表示没有在计时）。 */
  private submitNoticeTimer: number = -1;
  /** 正在内嵌播放的视频 URL（空串表示还在显示首帧）。用 URL 标识，切产物自动失效。 */
  @State videoInlineKey: string = '';
  @State downloadingKey: string = '';
  @State downloadNotice: string = '';
  /** 最近一次失败的产物 key：列表行据此显示 err 文案 + 单个「重试」。 */
  @State downloadFailedKey: string = '';

  @State livePreview: image.PixelMap | null = null;
  @State livePreviewMeta: BridgePreview | null = null;
  @State livePreviewFailed: boolean = false;
  /** 手动刷新按钮的短暂忙碌态，给用户明确反馈。 */
  @State previewRefreshing: boolean = false;

  private bridge: ComfyBridge = new ComfyBridge();
  private abi: number = 0;
  private pinnedStore: PinnedNodeStore = new PinnedNodeStore();
  private hiddenStore: HiddenNodeStore = new HiddenNodeStore();
  private pinnedWorkflowStore: PinnedWorkflowStore = new PinnedWorkflowStore();
  private downloader: ArtifactDownloader = new ArtifactDownloader();
  private imageUploader: ImageUploader = new ImageUploader();
  private noteStore: NodeNoteStore = new NodeNoteStore();
  private addressStore: AddressStore = new AddressStore();
  private appearanceStore: AppearanceStore = new AppearanceStore();
  private privacyService: PrivacyConsentService = new PrivacyConsentService();
  private huaweiAccount: HuaweiAccountService = new HuaweiAccountService();
  private privacyChecking: boolean = false;
  private privacyRequested: boolean = false;
  private privacyStarting: boolean = false;
  private submitPrefs: SubmitPrefs = new SubmitPrefs();
  private weakPrefs: WeakNetworkPrefs = new WeakNetworkPrefs();
  private appUpdateService: AppUpdateService = new AppUpdateService();
  private localWorkflowStore: LocalWorkflowStore = new LocalWorkflowStore();
  private backupManager: BackupManager = new BackupManager();
  private seedPrefs: SeedPrefs = new SeedPrefs();
  /** 忽略本地校验，强制提交：请求里带给共享层。 */
  @State forceSubmit: boolean = false;
  @State weakNetwork: boolean = false;
  @State weakDialogOpen: boolean = false;
  /** 累计前台使用满 1 小时后的下一次打开应用，只提醒一次。 */
  @State reviewPromptOpen: boolean = false;
  @State backupExportOpen: boolean = false;
  @State backupImportOpen: boolean = false;
  @State backupBusy: boolean = false;
  @State seedTick: number = 0;
  private clientIdStore: ClientIdStore = new ClientIdStore();
  private notifier: TaskNotifier = new TaskNotifier();
  /** 页面是否可见：只有切到后台才需要进度/完成通知。 */
  private pageVisible: boolean = true;
  /** 已经发过完成通知的任务，避免状态帧重复触发。 */
  private doneNotified: Set<string> = new Set<string>();
  /** 本次进程第一次拿到任务列表时，把"已经是终态"的旧任务标记为已通知。 */
  private notificationSeeded: boolean = false;
  private dismissedStore: DismissedErrorStore = new DismissedErrorStore();
  private draftStore: WorkflowDraftStore = new WorkflowDraftStore();
  private reviewStore: ReviewPromptStore = new ReviewPromptStore();
  private reviewSessionStartedAt: number = 0;
  private reviewCheckpointTimer: number = -1;
  private ai: AiAssistant = new AiAssistant();
  /**
   * 面板读的状态一律走这几个 @State 镜像，不要直接读 this.ai.*。
   *
   * AiAssistant 是普通对象，ArkUI 观察不到它的字段；面板直接读 this.ai.messages
   * 时，请求回来界面不会重建（表现为"发了消息没反应、也没有报错"）。
   * 每次改动会话后调用 syncAi() 把字段搬进状态变量。
   */
  @State aiMessages: AiChatMessage[] = [];
  @State aiActions: string[] = [];
  @State aiBusy: boolean = false;
  @State aiActivity: string = '';
  @State aiStreaming: string = '';
  @State aiTrace: string[] = [];
  @State aiError: string = '';
  @State aiTokens: number = 0;
  @State aiPending: AiPending | null = null;
  @State aiQuestion: AiQuestion | null = null;
  /** 「思考与操作」折叠卡的展开状态；忙碌时自动展开，不看这个值。 */
  @State aiStepsOpen: boolean = false;
  /** 消息区滚动控制器。 */
  private aiScroll: Scroller = new Scroller();
  /** true：有新内容就滚到底；用户一上滑就暂停，滑回底部再恢复。 */
  @State aiStickBottom: boolean = true;
  /** 自己触发的滚动：别把它当成用户上滑。 */
  private aiScrollingSelf: boolean = false;
  /** 上一次的内容指纹：只有内容真的变了才滚，轮询不触发。 */
  private aiContentSig: string = '';
  /** 会话列表快照。ForEach 里直接调方法不会重绘，必须存成 @State。 */
  @State aiSessions: AiSessionInfo[] = [];
  /** 待确认删除的会话 id；空串表示没有。 */
  @State aiConfirmDeleteId: string = '';
  /** 提问浮层的内容。单独存一份非空值，builder 里不用碰可空对象。 */
  @State aiQuestionText: string = '';
  @State aiQuestionOptions: string[] = [];
  /** 「正在输入」三个点的相位。 */
  @State aiDotPhase: number = 0;
  private aiDotTimer: number = -1;
  @State aiCanUndo: boolean = false;
  @State aiEnabled: boolean = false;
  @State aiPageOpen: boolean = false;
  /** Director 专用卡片里展开高级参数/原始数据的节点。 */
  @State directorAdvancedIds: number[] = [];
  @State directorPromptDrafts: Map<string, string> = new Map();
  /** 华为账号登录态：AI 助手使用前必须先登录。 */
  @State huaweiLoggedIn: boolean = false;
  @State huaweiNickname: string = '';
  @State huaweiAvatar: string = '';
  @State huaweiAvatarBroken: boolean = false;
  @State huaweiLoginBusy: boolean = false;
  // 网络质量检测
  @State netCheckOpen: boolean = false;
  @State netChecking: boolean = false;
  @State netStage: string = '';
  @State netVerdict: string = '';
  @State netScore: number = 0;
  @State netReason: string = '';
  @State netSuggestion: string = '';
  @State netRows: string[] = [];
  @State aiScopeOpen: boolean = false;
  @State aiChatsOpen: boolean = false;
  @State aiScopeAll: boolean = true;
  @State aiScope: string[] = [];
  @State advancedOpen: boolean = false;
  @State aiOpen: boolean = false;
  @State aiSettingsOpen: boolean = false;
  @State aiInput: string = '';
  /** 已上传到 ComfyUI 的图片；下一条消息会带上它们（含多模态 dataUrl）。 */
  @State aiAttachments: AiImage[] = [];
  /** 真正在上传（选完图之后）。选图时 aiAttachBusy 也是 true，但那会儿不该说"正在上传"。 */
  @State aiUploading: boolean = false;
  @State aiAttachBusy: boolean = false;
  @State aiSide: number = 1;
  @State aiY: number = 0.72;
  @State aiWidth: number = 0;
  @State aiHeight: number = 0;
  @State aiBallPX: number = -1;
  private aiStartX: number = 0;
  private aiStartY: number = 0;
  @State aiBaseUrl: string = '';
  @State aiModel: string = '';
  @State aiKey: string = '';
  @State aiAutoSubmit: boolean = false;
  @State aiMaxRounds: number = 8;
  @State aiModelCompression: boolean = false;
  @State aiProviderIndex: number = 0;
  @State aiProviderMenuOpen: boolean = false;
  // 下拉候选菜单（替代 ArkUI Select：它的弹层底色跟系统走，深色下会发白）
  @State optionMenuOpen: boolean = false;
  @State optionMenuKey: string = '';
  private draftSaveTimer: number = -1;
  /** 性能条复用一个 HttpRequest 句柄，页面离场时 destroy()。 */
  private statsRequest: http.HttpRequest | null = null;
  private statsTimer: number = -1;
  private freeCooldownTimer: number = -1;
  private statsBusy: boolean = false;
  private statsPaused: boolean = false;
  private notes: Map<number, string> = new Map();
  private previewUris: Map<string, string> = new Map();
  /** 本次会话保存过的蒙版 PNG；再次进入时优先恢复。 */
  private maskEditorCache: Map<string, Uint8Array> = new Map();
  private uiContext: common.UIAbilityContext | null = null;
  private edits: Map<string, string | number | boolean | null> = new Map();
  private editRefreshTimer: number = -1;
  private submitNonce: number = 0;
  private pickerActive: boolean = false;
  private skipNextAppear: boolean = false;
  private viewSeq: number = 0;
  private summaryKey: string = '';
  private skeletonStarted: boolean = false;
  private floatStarted: boolean = false;
  private submitFlashTimer: number = -1;
  /** 任务卡耗时每秒刷新；只在有未完成任务时走，避免空转重绘整页。 */
  private clockTimer: number = -1;
  @State clockTick: number = 0;
  /** 性能条百分比补间：目标变化时用 UIContext 的 Animator 逐帧推进。 */
  private statAnimator: AnimatorResult | null = null;
  private statFrom: ShownStats = emptyShownStats();
  private statTarget: ShownStats = emptyShownStats();
  /** 任务状态快照：只用于识别状态切换（轨道颜色/完成脉冲），不参与渲染。 */
  private taskStates: Map<string, string> = new Map();
  private prevTaskStates: Map<string, string> = new Map();
  private catalogRequested: boolean = false;
  private reopenRequested: boolean = false;
  private scroller: Scroller = new Scroller();
  private catalogScroller: Scroller = new Scroller();
  private waterfallScroller: Scroller = new Scroller();
  private previewRequestSeq: number = 0;
  /** 已经应用的最新帧序号：只拒绝比已显示的更旧的结果。 */
  private previewAppliedSeq: number = 0;
  /** VHS 动画预览：整组帧与轮播定时器。 */
  private animationFrames: image.PixelMap[] = [];
  private animationTimer: number = -1;
  private animationKey: string = '';
  private previewFrameKey: string = '';
  private previewBase64: util.Base64Helper = new util.Base64Helper();

  aboutToAppear(): void {
    // 从相册选择器或后台回来时页面重新可见：恢复性能轮询（此时连接可能还活着）。 
    this.statsPaused = false;
    if (this.running) {
      this.startStatsPolling();
    }
    PersistentStorage.persistProp('appearanceMode', 'system');
    this.applyAppearance();
    // 相册选择器会把页面短暂切到后台；回来时不要重建会话，否则正在进行的上传 
    // 会被停止，工作流和节点图选择也会被重置。 
    if (this.skipNextAppear) {
      this.skipNextAppear = false;
      if (this.running) {
        return;
      }
    }
    this.startClock();
    this.startAfterPrivacy();
  }

  aboutToDisappear(): void {
    if (this.aiDotTimer !== -1) {
      clearInterval(this.aiDotTimer);
      this.aiDotTimer = -1;
    }
    if (this.clockTimer !== -1) {
      clearInterval(this.clockTimer);
      this.clockTimer = -1;
    }
    if (this.submitFlashTimer !== -1) {
      clearTimeout(this.submitFlashTimer);
      this.submitFlashTimer = -1;
    }
    if (this.freeCooldownTimer !== -1) {
      clearTimeout(this.freeCooldownTimer);
      this.freeCooldownTimer = -1;
    }
    // 先停掉性能轮询和复用的 HTTP 句柄，再走原来的离场逻辑。 
    this.stopStatsPolling();
    this.stopReviewTracking();
    if (this.pickerActive) {
      return;
    }
    this.cancelEditRefresh();
    this.clearLivePreview();
    this.bridge.stop();
    this.running = false;
    this.syncBackgroundKeepAlive();
  }

  /** 页面重新可见（含应用回前台）：恢复性能轮询。 */
  onPageShow(): void {
    this.pageVisible = true;
    this.statsPaused = false;
    if (!this.privacyReady && !this.privacyBlocked) {
      this.startAfterPrivacy();
    } else if (this.storageReady) {
      this.checkPrivacyConsent();
    }
    if (this.running) {
      this.startStatsPolling();
    }
    if (this.waterfallResumeOnShow) {
      this.waterfallResumeOnShow = false;
      if (this.running) {
        this.startWaterfallAuto();
      }
    }
    // 回到应用：任务通知全部撤掉。
    this.notifier.cancelTaskNotifications();
    this.syncBackgroundKeepAlive();
    this.startReviewTracking();
  }

  /** 页面不可见（切后台 / 跳走）：停掉轮询，回来再开。 */
  onPageHide(): void {
    this.pageVisible = false;
    this.stopReviewTracking();
    this.statsPaused = true;
    this.stopStatsPolling();
    // 安卓端瀑布流在后台暂停补提交、回前台继续；鸿蒙保持同一行为，
    // 已提交到 ComfyUI 的任务继续在服务端执行。
    if (this.waterfallAuto && !this.notifier.isContinuousTaskActive()) {
      this.waterfallResumeOnShow = true;
      this.stopWaterfallAuto();
    }
    // 切后台：更新进度通知；长时任务由 syncBackgroundKeepAlive 统一管理。
    this.updateTaskNotification();
    this.syncBackgroundKeepAlive();
  }

  /**
   * 系统返回（返回键 / 侧滑手势）。
   *
   * 不接管的话 ArkUI 一律直接退出应用——安卓那边有 BackHandler 逐层退，这里必须对齐：
   * 先收浮层，再按页面栈往回走，只有停在连接页时才交给系统退出。
   *
   * 判断顺序与 build() 里的挂载顺序相反（后挂的盖在上面，先收）。
   * 页面切换一律走 goPage(false, ...)，保证返回方向的滑动动画和点「返回」时一致。
   */
  onBackPress(): boolean {
    if (this.aiChatsOpen) {
      this.aiChatsOpen = false;
      return true;
    }
    if (this.aiScopeOpen) {
      this.aiScopeOpen = false;
      return true;
    }
    if (this.aiOpen) {
      this.aiOpen = false;
      return true;
    }
    if (this.graphOpen) {
      this.graphOpen = false;
      return true;
    }
    if (this.promptConfirmOpen) {
      this.promptConfirmOpen = false;
      return true;
    }
    if (this.advancedOpen) {
      this.advancedOpen = false;
      return true;
    }
    if (this.aiPageOpen) {
      this.aiPageOpen = false;
      return true;
    }
    if (this.allNodesOpen) {
      this.allNodesOpen = false;
      return true;
    }
    if (this.artifactOpen) {
      // 产物面板里还有一层大图/播放预览：先退预览，再退面板。
      if (this.previewOpen) {
        this.previewOpen = false;
      } else {
        this.closeArtifacts();
      }
      return true;
    }
    if (this.tasksOpen) {
      this.closeTasks();
      return true;
    }
    // 页内浮层（许可证、图选择下拉、地址下拉、AI 设置页）：它们挂在页面内部，
    // 不先收掉的话，返回会把整页退掉、浮层状态却还留着。
    if (this.licenseOpen) {
      this.licenseOpen = false;
      return true;
    }
    if (this.aiSettingsOpen) {
      this.aiSettingsOpen = false;
      return true;
    }
    if (this.graphMenuOpen) {
      this.graphMenuOpen = false;
      return true;
    }
    if (this.addressMenuOpen) {
      this.addressMenuOpen = false;
      return true;
    }
    // 单节点关闭的确认框只在详情页出现，位置在根浮层之下。
    if (this.bypassConfirmNodeId !== -1) {
      this.bypassConfirmNodeId = -1;
      this.bypassConfirmReason = '';
      return true;
    }
    if (this.aboutOpen) {
      this.goPage(false, () => {
        this.aboutOpen = false;
      });
      return true;
    }
    if (this.settingsOpen) {
      this.goPage(false, () => {
        this.settingsOpen = false;
      });
      return true;
    }
    if (this.selectedPath.length > 0) {
      this.goPage(false, () => {
        this.closeWorkflow();
      });
      return true;
    }
    // 已连接时从工作流列表退回连接页；再按一次才退出应用（与安卓一致）。
    if (this.running && !this.connectView) {
      this.goPage(false, () => {
        this.connectView = true;
      });
      return true;
    }
    return false;
  }

  /**
   * 页面切换：先定方向再在 animateTo 里翻页状态，页面容器的 transition 负责滑动+淡入淡出。
   * 只包裹导航本身，不改原来的 if/else 返回栈。
   */
  private goPage(forward: boolean, action: () => void): void {
    this.navForward = forward;
    animateTo({ duration: 260, curve: Curve.EaseOut }, action);
  }

  /**
   * 页面进出：进入方向跟随 navForward（前进从右 1/4 屏滑入，返回从左滑入），
   * 离开统一向右退出（返回方向）。方向在页面挂载时求值，避免退场页拿不到新方向。
   */
  private screenTransition(): TransitionEffect {
    const enterX: string = this.navForward ? '25%' : '-25%';
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ x: enterX }))
        .animation({ duration: 260, curve: Curve.EaseOut }),
      TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ x: '25%' }))
        .animation({ duration: 220, curve: Curve.EaseOut }),
    );
  }

  /** 任务浮层：从下方 1/3 屏高度滑入并淡入，关闭时滑回下方。 */
  private openTasks(): void {
    animateTo({ duration: 240, curve: Curve.EaseOut }, () => {
      this.tasksOpen = true;
    });
  }

  private closeTasks(): void {
    animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
      this.tasksOpen = false;
    });
  }

  /** 分段页签的单格宽度：两格 + 中间 3vp 间隔。 */
  private tabItemWidth(): number {
    return this.tabTrackWidth > 0 ? Math.max(0, (this.tabTrackWidth - 6) / 3) : 0;
  }

  private tabIndicatorOffset(): number {
    return this.detailTab * (this.tabItemWidth() + 3);
  }

  /** 按压反馈的缩放值；按下 120ms 收进去，抬起 160ms 弹回。 */
  private pressScale(key: string, pressed: number = 0.965): number {
    return this.pressedKey === key ? pressed : 1;
  }

  private pressScaleOptions(key: string, pressed: number = 0.965): ScaleOptions {
    const value: number = this.pressScale(key, pressed);
    return { x: value, y: value };
  }

  private onPressTouch(event: TouchEvent, key: string): void {
    if (event.type === TouchType.Down) {
      animateTo({ duration: 120, curve: Curve.EaseOut }, () => {
        this.pressedKey = key;
      });
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      animateTo({ duration: 160, curve: Curve.EaseOut }, () => {
        if (this.pressedKey === key) {
          this.pressedKey = '';
        }
      });
    }
  }

  /** 骨架屏呼吸：透明度 0.35↔0.7，900ms 一次往返；只启动一次。 */
  private startSkeletonPulse(): void {
    if (this.skeletonStarted) {
      return;
    }
    this.skeletonStarted = true;
    this.skeletonPhase = 0.35;
    animateTo({
      duration: 900,
      curve: Curve.EaseInOut,
      iterations: -1,
      playMode: PlayMode.Alternate,
    }, () => {
      this.skeletonPhase = 0.7;
    });
  }

  /** 空状态轻浮：上下 3vp、透明度 0.82↔1，2.6s 一次往返。 */
  private startGentleFloat(): void {
    if (this.floatStarted) {
      return;
    }
    this.floatStarted = true;
    this.floatPhase = 0;
    animateTo({
      duration: 2600,
      curve: Curve.EaseInOut,
      iterations: -1,
      playMode: PlayMode.Alternate,
    }, () => {
      this.floatPhase = 1;
    });
  }

  /** 提交成功：按钮标签切到「已提交 ✓」，1.2s 后由定时器恢复。 */
  private flashSubmitSuccess(): void {
    if (this.submitFlashTimer !== -1) {
      clearTimeout(this.submitFlashTimer);
    }
    this.submitFlash = true;
    this.submitFlashTimer = setTimeout(() => {
      this.submitFlashTimer = -1;
      this.submitFlash = false;
    }, 1200);
  }

  /** 任务状态轨：旧颜色叠层从 1 淡到 0，280ms 后清理旧状态。 */
  private startRailFade(): void {
    if (this.railFade < 0.99) {
      return;
    }
    animateTo({ duration: 280, curve: Curve.EaseOut }, () => {
      this.railFade = 0;
    });
  }

  /** 完成脉冲：绿色描边从 1 淡到 0（900ms），结束后卸载叠层。 */
  private startDonePulse(): void {
    if (this.donePulseAlpha < 0.99) {
      return;
    }
    const id: string = this.pulseTaskId;
    animateTo({ duration: 900, curve: Curve.EaseOut }, () => {
      this.donePulseAlpha = 0;
    });
    setTimeout(() => {
      if (this.pulseTaskId === id) {
        this.pulseTaskId = '';
      }
    }, 940);
  }

  /** 任务状态切换：记录旧状态给轨道颜色淡出用，并在进入「已完成」时触发一次脉冲。 */
  private syncTaskAnimations(next: BridgeTask[]): void {
    let railChanged: boolean = false;
    let completedId: string = '';
    const seen: Map<string, boolean> = new Map();
    next.forEach((task: BridgeTask) => {
      seen.set(task.id, true);
      const before: string | undefined = this.taskStates.get(task.id);
      if (before !== undefined && before !== task.state) {
        if (this.taskRailColor(before) !== this.taskRailColor(task.state)) {
          this.prevTaskStates.set(task.id, before);
          railChanged = true;
        }
        if (task.state === 'Completed') {
          completedId = task.id;
        }
      }
      this.taskStates.set(task.id, task.state);
    });
    const stale: string[] = [];
    this.taskStates.forEach((state: string, id: string) => {
      if (seen.get(id) === undefined) {
        stale.push(id);
      }
    });
    stale.forEach((id: string) => {
      this.taskStates.delete(id);
      this.prevTaskStates.delete(id);
    });
    if (railChanged) {
      // visible 控制叠层挂载；fade 只驱动 opacity，两者分开，淡出期间叠层不会被立刻卸载。
      this.railVisible = true;
      this.railFade = 1;
      this.railTick++;
      setTimeout(() => {
        this.prevTaskStates.clear();
        this.railVisible = false;
        this.railTick++;
      }, 320);
    }
    if (completedId.length > 0) {
      this.pulseTaskId = completedId;
      this.donePulseAlpha = 1;
    }
  }

  /** 状态轨的旧颜色；没有过渡需求时返回空串（不渲染叠层）。 */
  private taskRailPrevious(task: BridgeTask): string {
    if (this.railTick < 0 || !this.railVisible) {
      return '';
    }
    const before: string | undefined = this.prevTaskStates.get(task.id);
    return before === undefined ? '' : this.taskRailColor(before);
  }

  /** 关于页隐私政策：打开应用市场托管信息里的政策正文，不再次拉起同意弹窗。 */
  private async openPrivacyPolicy(): Promise<void> {
    const managedUrl = this.privacyService.privacyPolicyUrl();
    const url = managedUrl.length > 0 ? managedUrl : PRIVACY_POLICY_FALLBACK_URL;
    await this.openExternalUrl(url);
  }

  private isDebugBuild(): boolean {
    return DEBUG;
  }

  /**
   * 隐私协议通过后才初始化业务：数据库、AI、桥接和通知权限都在 bootstrap 内。
   * 首次启动的标准化弹窗由应用市场负责；未同意时不启动任何业务。
   */
  private async startAfterPrivacy(): Promise<void> {
    if (this.privacyStarting) {
      return;
    }
    this.privacyStarting = true;
    this.privacyBlocked = false;
    this.privacyUnavailable = false;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const initial = this.privacyService.status();
      let status: PrivacyConsentStatus = initial;
      if (initial === PrivacyConsentStatus.DISAGREED ||
        initial === PrivacyConsentStatus.NEED_RESIGN) {
        status = await this.privacyService.request(context);
      }
      const debugBuild = this.isDebugBuild();
      const unsupported = status === PrivacyConsentStatus.UNSUPPORTED;
      // 只有侧载调试包允许在隐私服务不可用时继续；正式包必须阻止进入业务。
      const usable = status === PrivacyConsentStatus.AGREED || (unsupported && debugBuild);
      if (!usable) {
        this.privacyBlocked = true;
        this.privacyUnavailable = unsupported;
        this.log(unsupported
          ? '正式包隐私服务不可用，已阻止进入业务'
          : '隐私协议未同意，暂不启动业务');
        return;
      }
      this.privacyReady = true;
      this.prepareBridge();
      await this.bootstrap();
    } catch (err) {
      this.privacyBlocked = true;
      this.log(`隐私协议启动失败：${this.errorText(err)}`);
    } finally {
      this.privacyStarting = false;
    }
  }

  /** 隐私同意后才挂接桥接回调，避免同意前跑业务初始化。 */
  private prepareBridge(): void {
    this.abi = nativeVersion();
    this.bridge.onState = (state: BridgeState) => this.applyState(state);
    this.bridge.onNotice = (text: string) => {
      this.notice = text;
      if (text.startsWith('提交被拒绝') || text.startsWith('已提交')) {
        this.submitNotice = text;
        // 成功/拒绝的提示都在几秒后自动收起，避免一直占据底栏。
        if (this.submitNoticeTimer >= 0) {
          clearTimeout(this.submitNoticeTimer);
        }
        this.submitNoticeTimer = setTimeout(() => {
          this.submitNotice = '';
          this.submitNoticeTimer = -1;
        }, 4000);
      }
      // 共享层确认服务器已接受后才算成功：只有这条路径点亮「已提交 ✓」。
      if (text.startsWith('已提交')) {
        this.flashSubmitSuccess();
      }
      this.log(text);
    };
    this.bridge.onLog = (line: string) => this.log(line);
  }

  /**
   * 应用市场托管隐私协议：只查询状态；版本升级需要重新签署时拉起官方弹窗。
   * 首次启动的标准化弹窗由应用市场负责，不在应用内自绘。
   */
  private async checkPrivacyConsent(): Promise<void> {
    if (this.privacyChecking) {
      return;
    }
    this.privacyChecking = true;
    try {
      const status = this.privacyService.status();
      if (status === PrivacyConsentStatus.NEED_RESIGN && !this.privacyRequested) {
        this.privacyRequested = true;
        const context = getContext(this) as common.UIAbilityContext;
        const next = await this.privacyService.request(context);
        this.log(`隐私协议重新签署结果：${next}`);
      } else if (status === PrivacyConsentStatus.DISAGREED) {
        this.log('隐私协议当前未同意；首次启动弹窗由应用市场处理');
      }
    } catch (err) {
      this.log(`隐私协议状态查询失败：${this.errorText(err)}`);
    } finally {
      this.privacyChecking = false;
    }
  }

  private async bootstrap(): Promise<void> {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      this.storageReady = true;
    this.checkPrivacyConsent();
      this.storageLabel = '拿不到 Ability 上下文，任务只在内存里';
      return;
    }
    const context = host as common.Context;
    this.uiContext = host as common.UIAbilityContext;
    const savedAccount: HuaweiProfile | null = await this.huaweiAccount.load(context);
    if (savedAccount !== null) {
      this.applyHuaweiProfile(savedAccount);
    }
    const result: TaskRestoreResult = await this.bridge.init(context);
    // AI 循环、消息拼装、工具分派都在共享层；ArkTS 只执行 HTTP 与宿主动作。
    this.ai.stepFn = (request: string) => this.bridge.aiStep(request);
    this.ai.sendFn = (request: string) => this.bridge.aiSend(request);
    // 没有工作流也要能对话（用来切工作流）：宿主常驻，方法自己处理「还没打开」。
    this.registerAiHost();
    // 异步完成（等任务结果、循环结束）后推进界面；syncAi 里会再调 bump，靠标志位防递归。
    this.ai.changeSink = () => { this.syncAi(); };
    // 真正把一张图 POST 到 ComfyUI /upload/image；只有 AI 调 upload_image 时才会走到。
    this.ai.uploadImageFn = async (bytes: Uint8Array, filename: string): Promise<string> => {
      const base: string = this.normalizedBaseUrl();
      if (!this.running || base.length === 0) {
        return '{"ok":false,"error":"还没连接 ComfyUI，没法上传图片"}';
      }
      const result = await this.imageUploader.upload(base, { filename: filename, bytes: bytes, uri: '' });
      if (!result.ok) {
        return `{"ok":false,"error":${JSON.stringify(result.message)}}`;
      }
      return `{"ok":true,"filename":${JSON.stringify(result.reference)}}`;
    };
    const pinnedReady: boolean = await this.pinnedStore.open(context);
    const hiddenReady: boolean = await this.hiddenStore.open(context);
    const notesReady: boolean = await this.noteStore.open(context);
    const workflowPinsReady: boolean = await this.pinnedWorkflowStore.open(context);
    // 地址历史和错误关闭状态都必须在第一次连接前就绪。 
    const addressReady: boolean = await this.addressStore.load(context);
    const dismissedReady: boolean = await this.dismissedStore.open(context);
    const draftReady: boolean = await this.draftStore.open(context);
    await this.ai.open(context);
    // AI 日志并进设置页的诊断列表，没电脑时也能看它在干什么。
    this.ai.logSink = (line: string) => { this.log(`AI ${line}`); };
    this.aiEnabled = this.ai.config.enabled;
    // 启动就把接口/模型/Key 读进状态：面板标题和设置页都读这些 @State。
    this.loadAiFields();
    // 外观偏好用 preferences 落盘：PersistentStorage 在真机冷启动会丢。
    const savedAppearance: string | null = await this.appearanceStore.load(context);
    if (savedAppearance !== null) {
      this.appearanceMode = savedAppearance;
      this.applyAppearance();
    }
    // 强制提交开关也落盘：默认关闭，恢复原来的严格校验。
    this.forceSubmit = await this.submitPrefs.load(context);
    this.weakNetwork = await this.weakPrefs.load(context);
    await this.seedPrefs.load(context);
    await this.localWorkflowStore.open(context);
    this.localWorkflows = await this.localWorkflowStore.list();
    this.imageUploader.weakNetwork = this.weakNetwork;
    this.bridge.weakNetwork = this.weakNetwork;
    this.ai.forceMechanical = this.weakNetwork;
    if (workflowPinsReady) {
      this.pinnedWorkflowPaths = this.pinnedWorkflowStore.load();
    }
    if (addressReady) {
      // 冷启动优先恢复上次连通过的地址；没有记录时保留默认的 127.0.0.1:8188。 
      this.lastUsedUrl = this.addressStore.lastUrl();
      this.addressHistory = this.addressStore.history();
      if (this.lastUsedUrl.length > 0) {
        this.baseUrl = this.lastUsedUrl;
      }
    }
    this.storageReady = true;
    if (!result.storage) {
      this.storageLabel = `本地存储不可用（${result.error}），任务只在内存里`;
    } else {
      this.storageLabel = result.restored > 0 ? `已恢复 ${result.restored} 个历史任务` : '本地存储就绪，没有历史任务';
    }
    if (!pinnedReady) {
      this.log(`置顶存储不可用：${this.pinnedStore.error}`);
    }
    if (!hiddenReady) {
      this.log(`隐藏存储不可用：${this.hiddenStore.error}`);
    }
    if (!workflowPinsReady) {
      this.log(`工作流置顶存储不可用：${this.pinnedWorkflowStore.error}`);
    }
    if (!notesReady) {
      this.log(`备注存储不可用：${this.noteStore.error}`);
    }
    if (!addressReady) {
      this.log(`地址历史存储不可用：${this.addressStore.error}`);
    }
    if (!dismissedReady) {
      this.log(`错误关闭状态存储不可用：${this.dismissedStore.error}`);
    }
    // clientId 决定服务端把 progress/预览帧推给谁：按地址取回同一个再建会话。
    const clientId: string = await this.clientIdStore.load(context, this.baseUrl);
    this.bridge.setClientId(clientId);
    this.notifier.init(this.uiContext as common.UIAbilityContext);
    this.notifier.ensurePermission();
    this.bridge.prepare(this.baseUrl);
  }

  private log(line: string): void {
    const stamp = new Date().toTimeString().substring(0, 8);
    this.logs = [`${stamp} ${line}`, ...this.logs].slice(0, 60);
  }

  private applyState(state: BridgeState): void {
    this.label = `${state.label} · 第 ${state.generation} 代 · ${state.network}`;
    this.generation = state.generation;
    this.wsOpens = state.wsOpens ?? 0;
    this.wsLastFrameAtMs = state.wsLastFrameAtMs ?? 0;
    this.network = state.validated ? `${state.network}（已验证）` : state.network;
    this.tasks = state.tasks;
    this.pruneWaterfallPreviewCache();
    // 冷启动/重启后 tasks 里会带回历史终态任务；不先标记的话，切后台会把它们
    // 当成"新完成"重新弹一遍通知。
    if (!this.notificationSeeded) {
      this.tasks.forEach((task: BridgeTask) => {
        if (this.isTerminalState(task.state)) {
          this.doneNotified.add(task.id);
        }
      });
      this.notificationSeeded = true;
    }
    this.syncTaskAnimations(state.tasks);
    if (!this.pageVisible) {
      this.updateTaskNotification();
    }
    this.queueRunning = state.queueRunning ?? 0;
    this.queuePending = state.queuePending ?? 0;
    // 监控采样只喂性能条：单独一份 @State，summaryKey 不读它，工作流视图不受影响。 
    const monitor: BridgeMonitor | null = state.monitor ?? null;
    this.monitor = sameMonitor(this.monitor, monitor) ? this.monitor : monitor;
    // 监控帧或 HTTP 轮询都可能更新百分比：每次状态帧后对齐一次补间目标。
    this.syncStatsTargets();
    this.catalog = state.catalog;
    this.workflow = state.workflow;
    this.livePreviewMeta = state.preview ?? null;
    this.updateLivePreview(this.livePreviewMeta);
    this.syncBackgroundKeepAlive();
    if (this.artifactOpen && this.artifactTask.id.length > 0) {
      const current = state.tasks.find((task: BridgeTask) => task.id === this.artifactTask.id);
      if (current !== undefined) {
        this.artifactTask = current;
      }
    }

    if (this.running && state.phase === 'Connected') {
      // 共享层确认连上（随后会拉工作流目录）才算“成功连接”：这时才记住地址。 
      this.rememberAddress(this.normalizedBaseUrl());
      this.startStatsPolling();
      if (!this.catalogRequested) {
        this.catalogRequested = true;
        this.bridge.refreshWorkflows();
      }
      if (this.selectedPath.length > 0 &&
        state.workflow.path === null &&
        state.workflow.loadingPath === null &&
        !this.reopenRequested) {
        this.reopenRequested = true;
        this.bridge.openWorkflow(this.selectedPath);
      }
    }

    if (this.selectedPath.length > 0 && state.workflow.path === this.selectedPath) {
      const key = `${state.workflow.path}|${state.workflow.format}|${state.workflow.nodeInfo}|${state.workflow.nodeClasses}`;
      if (key !== this.summaryKey) {
        this.summaryKey = key;
        this.refreshView();
      }
    }
  }

  private activeTask(): BridgeTask | null {
    let active: BridgeTask | null = null;
    for (let i = 0; i < this.tasks.length; i++) {
      const task = this.tasks[i];
      if (isWaterfallPath(task.workflowPath)) {
        continue;
      }
      if (task.state === 'Submitting' || task.state === 'Queued' || task.state === 'Running') {
        if (active === null || task.updatedAtMs > active.updatedAtMs) {
          active = task;
        }
      }
    }
    return active;
  }

  private previewTask(): BridgeTask | null {
    const meta = this.livePreviewMeta;
    if (meta !== null && meta.promptId !== null) {
      const match = this.tasks.find((task: BridgeTask) =>
        task.promptId === meta.promptId && !isWaterfallPath(task.workflowPath));
      if (match !== undefined &&
        (match.state === 'Submitting' || match.state === 'Queued' || match.state === 'Running')) {
        return match;
      }
    }
    return this.activeTask();
  }

  /** 当前工作流自己的任务；详情页不能显示别的工作流的采样图。 */
  private workflowTask(activeOnly: boolean): BridgeTask | null {
    let found: BridgeTask | null = null;
    for (let i = 0; i < this.tasks.length; i++) {
      const task = this.tasks[i];
      if (task.workflowPath !== this.selectedPath) {
        continue;
      }
      if (activeOnly &&
        task.state !== 'Submitting' && task.state !== 'Queued' && task.state !== 'Running') {
        continue;
      }
      if (found === null || task.updatedAtMs > found.updatedAtMs) {
        found = task;
      }
    }
    return found;
  }

  private activeWorkflowTask(): BridgeTask | null {
    return this.workflowTask(true);
  }

  private latestWorkflowTask(): BridgeTask | null {
    return this.workflowTask(false);
  }

  private openActiveWorkflowArtifacts(): void {
    const task = this.activeWorkflowTask();
    if (task !== null) {
      this.openArtifacts(task);
    }
  }

  private livePreviewMatches(task: BridgeTask | null): boolean {
    if (task === null) {
      return false;
    }
    const meta = this.livePreviewMeta;
    if (meta === null) {
      return false;
    }
    if (meta.promptId !== null) {
      return meta.promptId === task.promptId;
    }
    const active = this.previewTask();
    return active !== null && active.id === task.id;
  }

  private waterfallPreviewMatches(task: BridgeTask): boolean {
    const meta = this.livePreviewMeta;
    if (meta === null) {
      return false;
    }
    return meta.promptId === null || meta.promptId === task.promptId;
  }

  private firstImageUrl(task: BridgeTask): string {
    for (let i = 0; i < task.outputRefs.length; i++) {
      const output = task.outputRefs[i];
      if (output.image) {
        return this.artifactUrl(output);
      }
    }
    return '';
  }

  /** 首个图片产物：点开预览时要带上它，不能只有 URL。 */
  private firstImageOutput(task: BridgeTask): BridgeOutput | null {
    for (let i = 0; i < task.outputRefs.length; i++) {
      const output = task.outputRefs[i];
      if (output.image && this.artifactUrl(output).length > 0) {
        return output;
      }
    }
    return null;
  }

  /** 首个视频产物的 URL：预览页用它显示首帧，点开即可内嵌播放。 */
  private firstVideoUrl(task: BridgeTask): string {
    for (let i = 0; i < task.outputRefs.length; i++) {
      const output = task.outputRefs[i];
      if (output.video && this.artifactUrl(output).length > 0) {
        return this.artifactUrl(output);
      }
    }
    return '';
  }

  private previewStepLabel(task: BridgeTask | null): string {
    if (task === null || task.progressMax <= 0) {
      return '';
    }
    const node = task.progressNode !== null && task.progressNode.length > 0
      ? `#${task.progressNode} · `
      : '';
    return `${node}${Math.round(task.progressValue)}/${Math.round(task.progressMax)}`;
  }

  private updateLivePreview(meta: BridgePreview | null): void {
    if (meta === null) {
      this.clearLivePreview();
      return;
    }
    // VHS 动画：服务端一次给一组帧，按 rate 轮播；只在"哪一批"变化时才重新取帧，
    // 不能因为每帧都换了时间戳就反复解码。
    const animationCount: number = meta.animationCount ?? 0;
    console.info(`CPANIM meta count=${animationCount} seq=${meta.animationSeq ?? -1} rate=${meta.animationRate ?? -1} bytes=${meta.bytes}`);
    if (animationCount > 1) {
      const animationKey = `${meta.animationPromptId ?? meta.promptId ?? ''}:${animationCount}:${meta.animationRate ?? 8}:${meta.animationSeq ?? 0}`;
      if (animationKey !== this.animationKey) {
        this.animationKey = animationKey;
        this.loadPreviewAnimation(meta);
      }
      return;
    }
    this.stopPreviewAnimation();
    const key = `${meta.promptId ?? ''}:${meta.receivedAtMs}`;
    if (key === this.previewFrameKey) {
      return;
    }
    this.previewFrameKey = key;
    this.loadLivePreview(++this.previewRequestSeq);
  }

  /** 手动刷新采样预览：重取当前帧/动画；失败时单帧加载仍会执行。 */
  private refreshLivePreview(): void {
    const meta = this.livePreviewMeta;
    if (meta === null) {
      promptAction.showToast({ message: '暂无可刷新的采样画面', duration: 1600 });
      return;
    }
    this.previewFrameKey = '';
    this.animationKey = '';
    this.previewAppliedSeq = 0;
    this.livePreviewFailed = false;
    this.previewRefreshing = true;
    promptAction.showToast({ message: '正在刷新采样预览', duration: 1000 });
    setTimeout(() => {
      this.previewRefreshing = false;
    }, 700);
    const seq = ++this.previewRequestSeq;
    if ((meta.animationCount ?? 0) > 1) {
      this.loadPreviewAnimation(meta);
    }
    this.loadLivePreview(seq);
    promptAction.showToast({ message: '正在刷新采样预览', duration: 1000 });
  }

  /** 取一批 VHS 动画帧并开始轮播。 */
  private async loadPreviewAnimation(meta: BridgePreview): Promise<void> {
    try {
      const raw = this.bridge.previewAnimation();
      const payload = JSON.parse(raw) as PreviewAnimationPayload;
      if (!payload.ok || payload.frames === undefined || payload.frames.length < 2) {
        return;
      }
      console.info(`CPANIM payload ok=${payload.ok} count=${payload.count ?? -1} rate=${payload.rate ?? -1} seq=${payload.seq ?? -1}`);
      const decoded: image.PixelMap[] = [];
      for (let i = 0; i < payload.frames.length; i++) {
        const bytes = this.previewBase64.decodeSync(payload.frames[i]);
        const source = image.createImageSource(bytes.buffer);
        try {
          decoded.push(await source.createPixelMap());
        } finally {
          source.release();
        }
      }
      if (decoded.length < 2) {
        decoded.forEach((pixel: image.PixelMap) => pixel.release());
        return;
      }
      console.info(`CPANIM decoded=${decoded.length}`);
      // 只停定时器，不清 animationKey：清了会让下一帧又触发一次重载，形成死循环
      this.stopPreviewAnimation(false);
      // 弱网下不播多帧动画：释放已解码帧，只保留单帧预览。
      if (this.weakNetwork) {
        decoded.forEach((pixel: image.PixelMap) => pixel.release());
        return;
      }
      this.animationFrames = decoded;
      let index = 0;
      const rate = Math.max(1, payload.rate ?? meta.animationRate ?? 8);
      const frameMs = Math.max(40, Math.floor(1000 / rate));
      this.livePreview = decoded[0];
      this.livePreviewFailed = false;
      let ticks = 0;
      console.info(`CPANIM start timer frames=${decoded.length} frameMs=${frameMs}`);
      this.animationTimer = setInterval(() => {
        if (this.animationFrames.length === 0) {
          return;
        }
        index = (index + 1) % this.animationFrames.length;
        this.livePreview = this.animationFrames[index];
        ticks++;
        if (ticks % 40 === 0) {
          console.info(`CPANIM tick frames=${this.animationFrames.length} index=${index}`);
        }
      }, frameMs);
    } catch (err) {
      this.stopPreviewAnimation();
    }
  }

  private stopPreviewAnimation(clearKey: boolean = true): void {
    if (this.animationTimer !== -1) {
      clearInterval(this.animationTimer);
      this.animationTimer = -1;
    }
    const frames = this.animationFrames;
    this.animationFrames = [];
    if (clearKey) {
      this.animationKey = '';
    }
    frames.forEach((pixel: image.PixelMap) => {
      pixel.release();
    });
  }

  private isWaterfallPreviewCached(pixel: image.PixelMap): boolean {
    let found: boolean = false;
    this.waterfallPreviewCache.forEach((cached: image.PixelMap) => {
      if (cached === pixel) {
        found = true;
      }
    });
    return found;
  }

  private rememberWaterfallPreview(promptId: string, pixel: image.PixelMap, previousLive: image.PixelMap | null): void {
    const oldCache = this.waterfallPreviewCache.get(promptId);
    this.waterfallPreviewCache.set(promptId, pixel);
    if (oldCache !== undefined && oldCache !== pixel && oldCache !== previousLive) {
      oldCache.release().catch(() => {});
    }
  }

  private pruneWaterfallPreviewCache(): void {
    const activeIds: Set<string> = new Set();
    for (let i = 0; i < this.tasks.length; i++) {
      const task = this.tasks[i];
      if (task.promptId !== null && isWaterfallPath(task.workflowPath) &&
        (task.state === 'Submitting' || task.state === 'Running' || task.state === 'Queued')) {
        activeIds.add(task.promptId);
      }
    }
    const keys: string[] = Array.from(this.waterfallPreviewCache.keys());
    for (let i = 0; i < keys.length; i++) {
      if (activeIds.has(keys[i])) {
        continue;
      }
      const pixel = this.waterfallPreviewCache.get(keys[i]);
      this.waterfallPreviewCache.delete(keys[i]);
      if (pixel !== undefined) {
        if (this.livePreview === pixel) {
          this.livePreview = null;
        }
        pixel.release().catch(() => {});
      }
    }
  }

  private waterfallPreviewFor(task: BridgeTask): image.PixelMap | null {
    if (task.promptId !== null) {
      const cached = this.waterfallPreviewCache.get(task.promptId);
      if (cached !== undefined) {
        return cached;
      }
    }
    if (this.livePreview !== null && this.waterfallPreviewMatches(task)) {
      return this.livePreview;
    }
    return null;
  }

  private async loadLivePreview(seq: number): Promise<void> {
    try {
      const raw = this.bridge.preview();
      const payload = JSON.parse(raw) as PreviewPayload;
      // 只丢弃"比已经显示的还旧"的结果。以前这里要求 seq 必须等于最新请求，
      // 视频预览帧又大解码又慢，解码期间新帧一到就整帧作废，画面永远停在第一帧。
      if (seq < this.previewAppliedSeq) {
        return;
      }
      if (!payload.ok || payload.image === undefined || payload.image.length === 0) {
        this.livePreviewFailed = true;
        return;
      }
      const bytes = this.previewBase64.decodeSync(payload.image);
      const source = image.createImageSource(bytes.buffer);
      try {
        const pixel = await source.createPixelMap();
        if (seq < this.previewAppliedSeq) {
          await pixel.release();
          return;
        }
        this.previewAppliedSeq = seq;
        const old = this.livePreview;
        this.livePreview = pixel;
        this.livePreviewFailed = false;
        const meta = this.livePreviewMeta;
        let waterfallPromptId: string = '';
        for (let i = 0; i < this.tasks.length; i++) {
          const task = this.tasks[i];
          if (task.promptId === null || !isWaterfallPath(task.workflowPath) ||
            (task.state !== 'Submitting' && task.state !== 'Running' && task.state !== 'Queued')) {
            continue;
          }
          if ((meta !== null && meta.promptId === task.promptId) ||
            (meta === null && task.state === 'Running')) {
            waterfallPromptId = task.promptId;
            break;
          }
        }
        if (waterfallPromptId.length > 0) {
          this.rememberWaterfallPreview(waterfallPromptId, pixel, old);
        }
        if (old !== null && old !== pixel && !this.isWaterfallPreviewCached(old)) {
          old.release().catch(() => {});
        }
      } finally {
        source.release();
      }
    } catch (err) {
      if (seq === this.previewRequestSeq) {
        this.livePreviewFailed = true;
        this.log(`预览帧解码失败：${this.errorText(err)}`);
      }
    }
  }

  private clearLivePreview(): void {
    this.stopPreviewAnimation();
    this.previewRequestSeq++;
    this.previewFrameKey = '';
    this.livePreviewMeta = null;
    this.livePreviewFailed = false;
    const old = this.livePreview;
    this.livePreview = null;
    const keys: string[] = Array.from(this.waterfallPreviewCache.keys());
    for (let i = 0; i < keys.length; i++) {
      const cached = this.waterfallPreviewCache.get(keys[i]);
      this.waterfallPreviewCache.delete(keys[i]);
      if (cached !== undefined && cached !== old) {
        cached.release().catch(() => {});
      }
    }
    if (old !== null) {
      old.release().catch(() => {});
    }
  }

  /** 主机标识：去掉协议与路径，只留 host:port，草稿/备注/置顶按它隔离。 */
  private hostScope(): string {
    let value = this.baseUrl.trim();
    const scheme = value.indexOf('://');
    if (scheme >= 0) {
      value = value.substring(scheme + 3);
    }
    const slash = value.indexOf('/');
    if (slash >= 0) {
      value = value.substring(0, slash);
    }
    return value.toLowerCase();
  }

  private normalizedBaseUrl(): string {
    let url = this.baseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /** 输入框为空时用上次连通的地址当占位，避免冷启动后忘了上次连的是哪台机器。 */
  private addressPlaceholder(): string {
    // 占位符只给格式示例，绝不能带上一次用过的真实地址：空输入框截图会泄露内网 IP/隧道域名。
    return 'http://主机IP:8188';
  }

  /** 下拉面板里的「当前」标记：和输入框里规范化后的地址比较。 */
  private isCurrentAddress(entry: AddressEntry): boolean {
    return this.normalizedBaseUrl() === entry.url;
  }

  private addressAge(usedAt: number): string {
    if (usedAt <= 0) {
      return '';
    }
    const elapsed = Date.now() - usedAt;
    if (elapsed < 60 * 1000) {
      return '刚刚使用';
    }
    if (elapsed < 60 * 60 * 1000) {
      return `${Math.floor(elapsed / (60 * 1000))} 分钟前`;
    }
    if (elapsed < 24 * 60 * 60 * 1000) {
      return `${Math.floor(elapsed / (60 * 60 * 1000))} 小时前`;
    }
    const date = new Date(usedAt);
    return `${date.getMonth() + 1} 月 ${date.getDate()} 日`;
  }

  /** 只在连接成功路径上调用：去重、置顶、最多保留 8 条。 */
  private rememberAddress(url: string): void {
    if (url.length === 0) {
      return;
    }
    if (this.lastUsedUrl === url && this.addressHistory.length > 0 &&
      this.addressHistory[0].url === url) {
      return;
    }
    this.addressStore.remember(url).then(() => {
      this.addressHistory = this.addressStore.history();
      this.lastUsedUrl = this.addressStore.lastUrl();
    }).catch((err: Error) => this.log(`地址历史保存失败：${err.message}`));
  }

  /** ✕ 只从历史里删掉，不清空输入框（用户可能还想连它）。 */
  private forgetAddress(url: string): void {
    this.addressStore.forget(url).then(() => {
      this.addressHistory = this.addressStore.history();
      this.lastUsedUrl = this.addressStore.lastUrl();
    }).catch((err: Error) => this.log(`地址历史删除失败：${err.message}`));
  }

  /** 点历史里的地址：填回输入框并收起面板，连不连由「连接」按钮决定。 */
  private pickAddress(url: string): void {
    if (this.running) {
      // 连接期间输入框锁着，历史也不能偷偷换掉正在用的地址。 
      this.addressMenuOpen = false;
      return;
    }
    this.baseUrl = url;
    this.addressMenuOpen = false;
  }

  // ---- 服务器性能条：每 2 秒拉一次 /system_stats + /crystools/monitor ----

  private startStatsPolling(): void {
    if (!this.running || this.statsPaused) {
      return;
    }
    if (this.statsTimer !== -1) {
      return;
    }
    if (this.statsRequest === null) {
      try {
        this.statsRequest = http.createHttp();
      } catch (err) {
        // 创建句柄失败时静默放弃性能条，连接与其它功能不受影响。 
        this.statsRequest = null;
        return;
      }
    }
    this.statsTimer = setInterval(() => {
      this.pollServerStats();
    }, this.weakNetwork ? 15000 : STATS_POLL_MS);
    // 首帧不等 2 秒，连上就显示。 
    this.pollServerStats();
  }

  private stopStatsPolling(): void {
    if (this.statsTimer !== -1) {
      clearInterval(this.statsTimer);
      this.statsTimer = -1;
    }
    const request = this.statsRequest;
    this.statsRequest = null;
    if (request !== null) {
      try {
        request.destroy();
      } catch (err) {
        // 句柄可能已随失败的请求销毁，这里忽略。 
      }
    }
    this.clearServerStats();
    // 页面离场/断开：停掉补间并清空显示值，不在后台继续跑动画。
    this.cancelStatAnimator();
    this.shownStats = emptyShownStats();
    this.statTarget = emptyShownStats();
    this.statFrom = emptyShownStats();
  }

  private clearServerStats(): void {
    if (this.hasServerStats()) {
      this.serverStats = emptyServerStats();
    }
  }

  private hasServerStats(): boolean {
    // 监控帧只要有一项读数（或显卡名）就算"有数据"：/system_stats 拿不到时性能条照样要出。 
    const live: BridgeMonitor | null = this.monitorFresh() ? this.monitor : null;
    if (live !== null &&
      (this.monitorValue(live.cpu) >= 0 || this.monitorValue(live.ram) >= 0 ||
        this.monitorValue(live.gpu) >= 0 || this.monitorValue(live.vram) >= 0 ||
        this.monitorValue(live.temperature) >= 0 || this.gpuName().length > 0)) {
      return true;
    }
    const stats = this.serverStats;
    return stats.ramPercent >= 0 || stats.vramPercent >= 0 || stats.cpuPercent >= 0 ||
      stats.gpuPercent >= 0 || stats.temperature >= 0 || stats.version.length > 0;
  }

  /** 监控帧优先；保持原有的实时显示。 */
  private monitorFresh(): boolean {
    return this.monitor !== null;
  }

  /** 监控帧里的一个数；缺失或非法返回 -1，性能条据此省掉这一格（绝不补 0）。 */
  private monitorValue(value: number | null): number {
    if (value === null || !Number.isFinite(value)) {
      return -1;
    }
    return value;
  }

  /** 内存占用：监控帧优先，没有就退回 /system_stats 算出来的百分比；都没有 -1。 */
  private stripRam(): number {
    const live: BridgeMonitor | null = this.monitorFresh() ? this.monitor : null;
    const value = live === null ? -1 : this.monitorValue(live.ram);
    return value >= 0 ? value : this.serverStats.ramPercent;
  }

  /** 显存占用：监控帧优先，/system_stats 兜底。 */
  private stripVram(): number {
    const live: BridgeMonitor | null = this.monitorFresh() ? this.monitor : null;
    const value = live === null ? -1 : this.monitorValue(live.vram);
    return value >= 0 ? value : this.serverStats.vramPercent;
  }

  /** CPU 占用：监控帧优先，HTTP 轮询兜底。 */
  private stripCpu(): number {
    const live: BridgeMonitor | null = this.monitorFresh() ? this.monitor : null;
    const value = live === null ? -1 : this.monitorValue(live.cpu);
    return value >= 0 ? value : this.serverStats.cpuPercent;
  }

  /** GPU 占用：监控帧优先，HTTP 轮询兜底。 */
  private stripGpu(): number {
    const live: BridgeMonitor | null = this.monitorFresh() ? this.monitor : null;
    const value = live === null ? -1 : this.monitorValue(live.gpu);
    return value >= 0 ? value : this.serverStats.gpuPercent;
  }

  /** 温度（°C）：监控帧优先，HTTP 轮询兜底。 */
  private stripTemp(): number {
    const live: BridgeMonitor | null = this.monitorFresh() ? this.monitor : null;
    const value = live === null ? -1 : this.monitorValue(live.temperature);
    return value >= 0 ? value : this.serverStats.temperature;
  }

  /** 显卡名：只有监控帧给，没给就空字符串（这一格不画）。 */
  private gpuName(): string {
    const live: BridgeMonitor | null = this.monitorFresh() ? this.monitor : null;
    if (live === null) {
      return '';
    }
    const name: string | null = live.gpuName;
    if (name === null) {
      return '';
    }
    return name.trim();
  }

  /**
   * 收起时右侧的一行摘要：内存/显存优先，两者都没有才退回 CPU/温度。 
   * 一个数都没有就返回空字符串，标题行只留箭头（不写 --，也不补 0）。 
   */
  private statsSummary(): string {
    // CPU/GPU 变化快；内存/显存通常很稳，收起时只显示它们会看起来像卡住。
    const parts: string[] = [];
    if (this.stripCpu() >= 0) {
      parts.push(`CPU ${this.statPercentText(this.shownStats.cpu)}`);
    }
    if (this.stripGpu() >= 0) {
      parts.push(`GPU ${this.statPercentText(this.shownStats.gpu)}`);
    }
    if (this.stripRam() >= 0) {
      parts.push(`内存 ${this.statPercentText(this.shownStats.ram)}`);
    }
    if (this.stripVram() >= 0) {
      parts.push(`显存 ${this.statPercentText(this.shownStats.vram)}`);
    }
    if (parts.length === 0) {
      const temperature = this.stripTemp();
      if (temperature >= 0) {
        parts.push(`温度 ${Math.round(temperature)}°C`);
      }
    }
    return parts.slice(0, 4).join(' · ');
  }

  private statPercentText(value: number): string {
    return value < 0 ? '' : `${Math.round(value)}%`;
  }

  private mixStat(from: number, to: number, progress: number): number {
    if (from < 0 || to < 0) {
      return to;
    }
    return from + (to - from) * progress;
  }

  private cancelStatAnimator(): void {
    const animator = this.statAnimator;
    this.statAnimator = null;
    if (animator !== null) {
      try {
        animator.cancel();
      } catch (err) {
        // 动画可能已经结束，句柄失效时忽略。
      }
    }
  }

  /**
   * 性能条百分比补间：目标变化后 320ms 逐帧推进显示值。
   *
   * ArkUI 的 animateTo 只补间组件属性，不逐帧改 @State 数值，因此这里用
   * UIContext 的 Animator 在 onFrame 里更新 shownStats 再渲染文本，数值是真实补间。
   */
  private syncStatsTargets(): void {
    const target: ShownStats = {
      ram: this.stripRam(),
      vram: this.stripVram(),
      cpu: this.stripCpu(),
      gpu: this.stripGpu(),
    };
    if (target.ram === this.statTarget.ram && target.vram === this.statTarget.vram &&
      target.cpu === this.statTarget.cpu && target.gpu === this.statTarget.gpu) {
      return;
    }
    this.statTarget = target;
    const from: ShownStats = {
      ram: this.shownStats.ram >= 0 && target.ram >= 0 ? this.shownStats.ram : target.ram,
      vram: this.shownStats.vram >= 0 && target.vram >= 0 ? this.shownStats.vram : target.vram,
      cpu: this.shownStats.cpu >= 0 && target.cpu >= 0 ? this.shownStats.cpu : target.cpu,
      gpu: this.shownStats.gpu >= 0 && target.gpu >= 0 ? this.shownStats.gpu : target.gpu,
    };
    this.cancelStatAnimator();
    this.statFrom = from;
    if (from.ram === target.ram && from.vram === target.vram &&
      from.cpu === target.cpu && from.gpu === target.gpu) {
      this.shownStats = target;
      return;
    }
    try {
      const options: AnimatorOptions = {
        duration: 320,
        easing: 'ease-out',
        delay: 0,
        fill: 'forwards',
        direction: 'normal',
        iterations: 1,
        begin: 0,
        end: 1,
      };
      const animator: AnimatorResult = this.getUIContext().createAnimator(options);
      animator.onFrame = (progress: number) => {
        const p: number = progress < 0 ? 0 : (progress > 1 ? 1 : progress);
        const stats: ShownStats = {
          ram: this.mixStat(from.ram, target.ram, p),
          vram: this.mixStat(from.vram, target.vram, p),
          cpu: this.mixStat(from.cpu, target.cpu, p),
          gpu: this.mixStat(from.gpu, target.gpu, p),
        };
        this.shownStats = stats;
      };
      animator.onFinish = () => {
        this.shownStats = target;
        if (this.statAnimator === animator) {
          this.statAnimator = null;
        }
      };
      this.statAnimator = animator;
      this.shownStats = from;
      animator.play();
    } catch (err) {
      // 极端情况下拿不到 UI 上下文：退回直接显示目标值，绝不卡在旧数字上。
      this.shownStats = target;
      this.log(`性能百分比补间不可用：${this.errorText(err)}`);
    }
  }

  private async pollServerStats(): Promise<void> {
    if (this.statsBusy) {
      // 上一次请求还没回来（服务器慢），跳过这一拍，别把请求堆起来。 
      return;
    }
    const request = this.statsRequest;
    const url = this.normalizedBaseUrl();
    if (request === null || url.length === 0) {
      return;
    }
    this.statsBusy = true;
    try {
      const stats: ServerStats | null = await fetchServerStats(request, url);
      // 轮询期间可能已经断开或换了地址：旧句柄的结果直接丢弃。 
      if (this.statsRequest !== request) {
        return;
      }
      if (stats === null) {
        this.clearServerStats();
        this.syncStatsTargets();
        return;
      }
      if (!sameServerStats(this.serverStats, stats)) {
        this.serverStats = stats;
        this.syncStatsTargets();
      }
    } catch (err) {
      if (this.statsRequest === request) {
        this.clearServerStats();
      }
    } finally {
      this.statsBusy = false;
    }
  }

  private hasLocalActiveTask(): boolean {
    return this.tasks.some((task: BridgeTask) => {
      return task.state === 'Submitting' || task.state === 'Queued' || task.state === 'Running';
    });
  }

  /** 只返回一个原因：未连接 → 正在释放 → 30 秒冷却 → 本地任务 → 主机队列。 */
  private freeBlockReason(): string {
    if (!this.running) {
      return '连接主机后才能释放';
    }
    if (this.freeing) {
      return '正在请求释放…';
    }
    if (this.freeCooldown) {
      return '刚释放过，请 30 秒后再试';
    }
    if (this.hasLocalActiveTask()) {
      return '任务刚提交，等结果出来后再释放';
    }
    if (this.queueRunning + this.queuePending > 0) {
      return '主机队列还有任务，空闲后可释放';
    }
    return '';
  }

  /** 服务端只回 200/空 body，不会告诉实际释放量；30 秒内禁止重复请求。 */
  private startFreeCooldown(): void {
    this.freeCooldown = true;
    if (this.freeCooldownTimer !== -1) {
      clearTimeout(this.freeCooldownTimer);
    }
    this.freeCooldownTimer = setTimeout(() => {
      this.freeCooldown = false;
      this.freeCooldownTimer = -1;
    }, 30000);
  }

  private async freeHostMemory(): Promise<void> {
    const base = this.normalizedBaseUrl();
    if (base.length === 0) {
      this.freeNote = '连接主机后才能释放';
      return;
    }
    this.freeing = true;
    this.freeNote = '';
    const client = http.createHttp();
    try {
      const response = await client.request(`${base}/free`, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: '{"unload_models":true,"free_memory":true}',
        connectTimeout: 5000,
        readTimeout: 10000,
      });
      if (response.responseCode === 404) {
        this.freeNote = '当前 ComfyUI 不支持远程释放显存';
      } else if (response.responseCode < 200 || response.responseCode >= 300) {
        this.freeNote = `释放失败（HTTP ${response.responseCode}）`;
      } else {
        this.freeNote = '已请求释放，显存可能稍后下降';
        this.pollServerStats();
      }
    } catch (err) {
      this.freeNote = '释放失败，请检查连接';
    } finally {
      this.freeing = false;
      try {
        client.destroy();
      } catch (err) {
        // 句柄可能已销毁，忽略。
      }
    }
  }

  private connect(): void {
    const url = this.normalizedBaseUrl();
    if (url.length === 0) {
      this.notice = '地址不能为空';
      return;
    }
    this.baseUrl = url;
    // AI 的 host_status / list_models / upload_image 打的是这台 ComfyUI，不是模型接口。
    this.ai.comfyBase = url;
    if (!this.storageReady) {
      this.notice = '本地存储还在初始化，请稍等';
      return;
    }
    this.catalogRequested = false;
    this.reopenRequested = false;
    this.summaryKey = '';
    this.clearLivePreview();
    // 旧地址的性能数据不能留在界面上；连上后 applyState 会重新开轮询。 
    this.stopStatsPolling();
    this.log(`开始连接 ${url}`);
    this.running = true;
    // 同一地址复用同一个 clientId（sid），断线重连/重启后旧任务的进度与预览才推得回来。
    this.clientIdStore.load(this.uiContext as common.Context, url).then((clientId: string) => {
      this.bridge.setClientId(clientId);
      const started = this.bridge.start(url);
      if (!started) {
        this.running = false;
        this.label = '未连接';
        this.notice = '无法创建会话，请查看日志';
      }
    });
  }

  private disconnect(): void {
    this.cancelEditRefresh();
    this.stopWaterfallAuto();
    this.waterfallError = '';
    this.clearLivePreview();
    this.stopStatsPolling();
    this.bridge.stop();
    this.running = false;
    this.syncBackgroundKeepAlive();
    this.ai.comfyBase = '';
    this.label = '未连接';
    this.tasks = [];
    this.syncBackgroundKeepAlive();
    this.doneNotified.clear();
    this.notificationSeeded = false;
    this.catalog = emptyCatalog();
    this.flushDraft();
    this.selectedPath = '';
    this.view = emptyView();
    // 断开后没有“当前工作流”，单节点开关和待确认的关闭框一起作废。 
    this.bypassedIds = [];
    this.enabledIds = [];
    this.removedLinkIds = [];
    this.linkOverrides = [];
    this.graphOpen = false;
    this.bypassConfirmNodeId = -1;
    this.bypassConfirmReason = '';
    this.catalogRequested = false;
    this.reopenRequested = false;
    this.resetUploadState();
    this.log('已断开');
  }

  private async importLocalWorkflow(): Promise<void> {
    if (!this.running) {
      promptAction.showToast({ message: '请先连接 ComfyUI', duration: 1600 });
      return;
    }
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['.json'];
      const context = (this.uiContext ?? getContext(this)) as common.Context;
      const viewPicker = new picker.DocumentViewPicker(context);
      const uris = await viewPicker.select(options);
      if (uris.length === 0 || uris[0].length === 0) {
        return;
      }
      const uri = uris[0];
      const stat = await fileIo.stat(uri);
      if (stat.size > 2 * 1024 * 1024) {
        promptAction.showToast({ message: '工作流文件过大，最多 2 MB', duration: 2000 });
        return;
      }
      const buffer = new ArrayBuffer(stat.size);
      const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      try {
        await fileIo.read(file.fd, buffer);
      } finally {
        fileIo.closeSync(file);
      }
      const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
      const raw = decoder.decodeWithStream(new Uint8Array(buffer), { stream: false });
      if (raw.indexOf('"nodes"') < 0 || raw.indexOf('"links"') < 0) {
        promptAction.showToast({ message: '不是 ComfyUI UI 工作流', duration: 2200 });
        return;
      }
      const rawName = decodeURIComponent(uri.substring(uri.lastIndexOf('/') + 1));
      const name = rawName.replace(/\.json$/i, '') || '本地工作流';
      const item = await this.localWorkflowStore.save(name, raw);
      this.localWorkflows = await this.localWorkflowStore.list();
      this.openWorkflow(item.path, item.name, raw);
      promptAction.showToast({ message: `已导入 ${item.name}`, duration: 1600 });
    } catch (err) {
      promptAction.showToast({ message: `导入失败：${this.errorText(err)}`, duration: 2200 });
    }
  }

  private async openLocalWorkflowItem(item: LocalWorkflowItem): Promise<void> {
    const raw = await this.localWorkflowStore.read(item.path);
    if (raw === null) {
      promptAction.showToast({ message: '本地文件已丢失', duration: 1600 });
      return;
    }
    this.openWorkflow(item.path, item.name, raw);
  }

  private async deleteLocalWorkflow(): Promise<void> {
    const path = this.localDeletePath;
    if (path.length === 0) {
      return;
    }
    this.localDeletePath = '';
    await this.localWorkflowStore.delete(path);
    this.localWorkflows = await this.localWorkflowStore.list();
    promptAction.showToast({ message: '已删除本地副本', duration: 1600 });
  }

  private openWorkflow(path: string, name: string, raw: string = ''): void {
    this.stopWaterfallAuto();
    this.waterfallError = '';
    this.waterfallClearedAt = 0;
    this.waterfallLastVisible = 0;
    this.waterfallBatchId = '';
    if (!this.running) {
      this.notice = '请先连接 ComfyUI';
      return;
    }
    this.cancelEditRefresh();
    this.selectedPath = path;
    this.summaryKey = '';
    this.detailTab = 0;
    this.graphsInitialized = false;
    this.graphIds = [];
    // 单节点开关只属于当前打开的工作流：换文档就清空，避免把旧 id 套到新图上。 
    this.bypassedIds = [];
    this.enabledIds = [];
    this.removedLinkIds = [];
    this.linkOverrides = [];
    this.graphOpen = false;
    this.bypassConfirmNodeId = -1;
    this.bypassConfirmReason = '';
    // 参数草稿按工作流路径从本机恢复；没有草稿就是空 Map。
    this.edits = this.draftStore.load(this.hostScope(), path);
    this.editTick++;
    // 节点开关与图选择也按 host+path 恢复：重启后不会回到文件默认。
    const savedSession = this.draftStore.loadSession(this.hostScope(), path);
    if (savedSession.length > 0) {
      try {
        const saved = JSON.parse(savedSession) as SessionStateSnapshot;
        const savedGraphs = saved.graphs ?? [];
        if (savedGraphs.length > 0) {
          this.graphIds = savedGraphs;
          this.graphsInitialized = true;
        }
        this.bypassedIds = saved.bypassed ?? [];
        this.enabledIds = saved.enabled ?? [];
      } catch (err) {
        // 存档损坏就当没有，不影响打开工作流
      }
    }
    this.view = emptyView();
    this.viewError = '';
    this.submitNotice = '';
    // 上一次提交的拒绝通知还留在顶部，打开新工作流时不应该继续误导。 
    this.notice = '';
    this.resetUploadState();
    this.pinnedIds = this.pinnedStore.load(this.hostScope(), path);
    this.hiddenIds = this.hiddenStore.load(this.hostScope(), path);
    this.hiddenExpanded = false;
    this.notes = this.noteStore.load(this.hostScope(), path);
    // 同一个工作流上次关掉的错误块重新打开时保持关闭（key 由 taskId|errorText 组成， 
    // 换了错误文案就不再匹配，会自动重新显示）。 
    this.dismissedErrorKey = this.dismissedStore.load(this.hostScope(), path);
    this.nodeNotesVersion++;
    this.previewUris.clear();
    this.previewVersion++;
    this.nodeQuery = '';
    this.traitFilter = [];
    this.noteEditorId = -1;
    this.noteDraft = '';
    this.graphMenuOpen = false;
    this.allNodesOpen = false;
    this.expandedIds = [];
    this.expandedSeed = false;
    this.collapsedSubgraphs = [];
    this.log(`打开工作流：${name || path}`);
    this.registerAiHost();
    if (raw.length > 0) {
      this.bridge.openLocalWorkflow(path, name, raw);
    } else {
      this.bridge.openWorkflow(path);
    }
    setTimeout(() => {
      this.scroller.scrollEdge(Edge.Top);
    }, 0);
  }

  private closeWorkflow(): void {
    this.stopWaterfallAuto();
    this.waterfallError = '';
    // 宿主不置空：没有工作流时 AI 仍要能对话、能 open_workflow，只是拿不到节点摘要。
    this.ai.closeWorkflow();
    this.aiOpen = false;
    this.cancelEditRefresh();
    this.notes.clear();
    this.nodeNotesVersion++;
    this.previewUris.clear();
    this.previewVersion++;
    this.nodeQuery = '';
    this.traitFilter = [];
    this.noteEditorId = -1;
    this.graphMenuOpen = false;
    this.allNodesOpen = false;
    this.expandedIds = [];
    this.expandedSeed = false;
    this.collapsedSubgraphs = [];
    this.resetUploadState();
    // 先落盘再清路径：flushDraft 依赖 selectedPath。
    this.flushDraft();
    this.selectedPath = '';
    this.summaryKey = '';
    this.detailTab = 0;
    this.graphsInitialized = false;
    this.graphIds = [];
    // 单节点开关只属于当前打开的工作流：换文档就清空，避免把旧 id 套到新图上。 
    this.bypassedIds = [];
    this.enabledIds = [];
    this.removedLinkIds = [];
    this.linkOverrides = [];
    this.graphOpen = false;
    this.bypassConfirmNodeId = -1;
    this.bypassConfirmReason = '';
    this.edits.clear();
    this.editTick++;
    this.view = emptyView();
    this.viewError = '';
    this.submitNotice = '';
    this.dismissedErrorKey = '';
  }

  private refreshView(scrollTop: boolean = false): void {
    if (this.selectedPath.length === 0) {
      return;
    }
    const seq = ++this.viewSeq;
    this.viewLoading = true;
    try {
      const response = JSON.parse(this.bridge.workflow(this.requestJson('view'))) as WorkflowViewResponse;
      if (seq !== this.viewSeq) {
        return;
      }
      this.viewLoading = false;
      if (!response.ok) {
        this.viewError = response.message !== undefined && response.message.length > 0
          ? response.message : '工作流还没有加载好';
        return;
      }
      this.viewError = '';
      // 节点定义还没到时，共享层会返回空图列表；这时不能把“空选择”记成用户显式 
      // 关闭了所有图，否则定义加载完后会把所有节点都判成不可达。 
      if (!this.graphsInitialized && response.graphs.length > 0) {
        this.graphIds = response.selectedGraphIds;
        this.graphsInitialized = true;
      }
      this.view = response;
      // 共享层是开关状态的裁判：响应里带回的就是这次实际生效的覆盖集合， 
      // 宿主的本地副本跟着对齐，不会出现“界面关了但提交没关”的分叉。 
      this.bypassedIds = response.bypassedNodeIds ?? [];
      this.enabledIds = response.enabledNodeIds ?? [];
      // 节点定义还没到齐时，字段列表是残缺的（节点不在 fields 里）；这时清理会把
      // 刚从本机草稿恢复的编辑当成"字段已不存在"删掉——冷启动后参数回到默认就是这个原因。
      if (response.pendingNodeClasses.length === 0) {
        this.pruneEdits();
      }
      if (scrollTop) {
        // 等一帧让新的节点顺序完成布局，否则滚动仍会停在旧位置。 
        // 预览标签页下节点列表没有挂载（Scroller 未绑定），此时不滚动。 
        setTimeout(() => {
          if (this.detailTab === 0) {
            this.scroller.scrollEdge(Edge.Top);
          }
        }, 0);
      }
    } catch (err) {
      if (seq !== this.viewSeq) {
        return;
      }
      this.viewLoading = false;
      this.viewError = `读取工作流视图失败：${(err as Error).message}`;
    }
  }

  /**
   * 节点定义还没到齐、且连节点图都还识别不出来。此时共享层只能给出空图列表， 
   * 所有节点都会被标成 missing，图名也只会退化成“其他节点”；先显示加载提示，
   * 等定义（至少是输出节点的定义）到齐后再渲染真正的节点图和字段。 
   */
  private definitionsPending(): boolean {
    return this.view.ok &&
      this.view.pendingNodeClasses.length > 0 &&
      this.view.graphs.length === 0;
  }

  /** 这个节点类还在等 `/object_info`：missing 只代表“定义没到”，不是服务端缺类。 */
  private classPending(nodeType: string): boolean {
    return this.view.pendingNodeClasses.includes(nodeType);
  }

  private requestJson(op: string, runToken: string = '', nodeId: number = -1): string {
    const graphs = this.graphsInitialized
      ? `[${this.graphIds.map((id: string) => JSON.stringify(id)).join(',')}]`
      : 'null';
    const pinned = `[${this.pinnedIds.join(',')}]`;
    const run = runToken.length > 0 ? `,"run":${JSON.stringify(runToken)}` : '';
    // 节点级开关和节点图选择走同一条路：覆盖集合随请求送，共享层回填生效状态。 
    const bypass = this.bridge.nodeBypassJson(this.bypassedIds, this.enabledIds);
    // `op=disable_impact` 只关心要试关的那一个节点；其余请求不带这个字段。 
    const target = nodeId >= 0 ? `,"nodeId":${nodeId}` : '';
    const removed = `[${this.removedLinkIds.join(',')}]`;
    const linkOverrides = `[${this.linkOverrides.map((item: GraphLinkOverride) =>
      `{"nodeId":${item.nodeId},"inputName":${JSON.stringify(item.inputName)},` +
      `"originNodeId":${item.originNodeId},"originSlot":${item.originSlot},` +
      `"type":${JSON.stringify(item.type)}}`).join(',')}]`;
    return `{"op":${JSON.stringify(op)},"graphs":${graphs},"pinned":${pinned}${run},` +
      `"overrides":${this.overridesJson()},${bypass}${target},` +
      `"removedLinkIds":${removed},"linkOverrides":${linkOverrides},` +
      `"forceSubmit":${this.forceSubmit}}`;
  }

  private overridesJson(): string {
    const fields = new Map<string, WorkflowFieldView>();
    this.view.nodes.forEach((node: WorkflowNodeView) => {
      node.fields.forEach((field: WorkflowFieldView) => {
        fields.set(this.editKey(field.nodeId, field.inputName), field);
      });
    });
    const nodes: Map<string, string[]> = new Map();
    this.edits.forEach((raw: string | number | boolean | null, key: string) => {
      const split = key.split('\u0000');
      if (split.length !== 2) {
        return;
      }
      const nodeId = split[0];
      const inputName = split[1];
      const field = fields.get(key);
      const value = field !== undefined ? this.overrideValue(field, raw) : raw;
      const parts = nodes.get(nodeId);
      const json = `${JSON.stringify(inputName)}:${JSON.stringify(value)}`;
      if (parts === undefined) {
        nodes.set(nodeId, [json]);
      } else {
        parts.push(json);
      }
    });
    const result: string[] = [];
    nodes.forEach((parts: string[], nodeId: string) => {
      result.push(`${JSON.stringify(nodeId)}:{${parts.join(',')}}`);
    });
    return `{${result.join(',')}}`;
  }

  /** 输入框里保存原文，提交前再按字段类型还原成 JSON 数字/布尔/null。 */
  private overrideValue(
    field: WorkflowFieldView,
    raw: string | number | boolean | null,
  ): string | number | boolean | null {
    if (field.type !== 'INT' && field.type !== 'FLOAT') {
      if (field.type === 'BOOLEAN' && typeof raw !== 'boolean') {
        return raw === 'true';
      }
      return raw;
    }
    if (typeof raw === 'boolean') {
      return raw;
    }
    const text = raw === null ? '' : `${raw}`.trim();
    if (text.length === 0) {
      return null;
    }
    const numberValue = Number(text);
    return Number.isNaN(numberValue) ? text : numberValue;
  }

  /** 参数改动后 400ms 防抖写一次本机草稿。 */
  private scheduleDraftSave(): void {
    if (this.draftSaveTimer !== -1) {
      clearTimeout(this.draftSaveTimer);
    }
    this.draftSaveTimer = setTimeout(() => {
      this.draftSaveTimer = -1;
      this.draftStore.save(this.hostScope(), this.selectedPath, this.edits);
    }, 400);
  }

  /** 关闭工作流/切换前立刻落盘，避免防抖窗口内丢失最后一次编辑。 */
  private flushDraft(): void {
    if (this.draftSaveTimer !== -1) {
      clearTimeout(this.draftSaveTimer);
      this.draftSaveTimer = -1;
    }
    if (this.selectedPath.length > 0) {
      this.draftStore.save(this.hostScope(), this.selectedPath, this.edits);
    }
  }

  private editKey(nodeId: number, inputName: string): string {
    return `${nodeId}\u0000${inputName}`;
  }

  private isUploadField(field: WorkflowFieldView): boolean {
    return (field.uploadKind ?? '').length > 0;
  }

  private selectOptions(field: WorkflowFieldView): SelectOption[] {
    return field.options.map((option: string) => {
      const item: SelectOption = { value: option };
      return item;
    });
  }

  /** 下拉菜单只显示文件名，避免长路径把菜单撑满、还把文件名截掉。 */
  private shortOptions(field: WorkflowFieldView): SelectOption[] {
    return field.options.map((option: string) => {
      const item: SelectOption = { value: this.shortOptionName(option) };
      return item;
    });
  }

  private shortOptionName(name: string): string {
    if (name.length === 0) {
      return name;
    }
    const slash: number = Math.max(name.lastIndexOf('\\'), name.lastIndexOf('/'));
    return slash >= 0 && slash < name.length - 1 ? name.substring(slash + 1) : name;
  }

  private async pickAndUpload(field: WorkflowFieldView): Promise<void> {
    if (this.uploadingField.length > 0) {
      return;
    }
    const base = this.normalizedBaseUrl();
    if (!this.running || base.length === 0) {
      this.setUploadError(field, '未连接 ComfyUI');
      return;
    }

    const key = this.editKey(field.nodeId, field.inputName);
    this.uploadingField = key;
    this.uploadErrorKey = '';
    this.uploadError = '';
    this.uploadNoticeKey = '';
    this.uploadNotice = '';
    this.pickerActive = true;
    this.skipNextAppear = true;
    try {
      const isAudio: boolean = field.uploadKind === 'audio';
      const picked: PickedImage | null = isAudio
        ? await this.imageUploader.pickAudio(getContext(this) as common.Context)
        : await this.imageUploader.pick();
      if (picked === null) {
        return;
      }
      const result = await this.imageUploader.upload(base, picked);
      if (!result.ok) {
        this.setUploadError(field, result.message);
        return;
      }
      let applied: boolean = true;
      if (field.nestedParentInput !== undefined) {
        applied = this.applyNestedImage(field, result.reference);
      } else {
        this.setFieldText(field, result.reference);
      }
      if (!applied) {
        return;
      }
      if (field.uploadKind !== 'audio') {
        // 新图片就是新的蒙版起点，不能继续复用上一张图的蒙版缓存。
        this.maskEditorCache.delete(key);
        this.maskEditorBase64 = '';
        this.previewUris.set(key, picked.uri);
        this.previewVersion++;
      }
      this.uploadNoticeKey = key;
      this.uploadNotice = result.message;
    } catch (err) {
      this.setUploadError(field, this.errorText(err));
    } finally {
      this.pickerActive = false;
      this.uploadingField = '';
    }
  }

  private openMaskEditor(field: WorkflowFieldView): void {
    if (!this.running || this.uploadingField.length > 0) {
      return;
    }
    const name = this.fieldText(field);
    if (name.length === 0 || this.previewUri(field).length === 0) {
      this.maskUnsupportedOpen = true;
      return;
    }
    const key = this.editKey(field.nodeId, field.inputName);
    this.maskEditorField = field;
    this.maskEditorName = name;
    this.maskEditorUri = this.previewUri(field);
    const cached = this.maskEditorCache.get(key);
    this.maskEditorBase64 = cached === undefined ? '' : new util.Base64Helper().encodeToStringSync(cached);
    this.maskEditorSession++;
    this.maskEditorOpen = true;
  }

  private closeMaskEditor(): void {
    this.maskEditorOpen = false;
    this.maskEditorField = null;
  }

  private maskFilename(name: string): string {
    const dot = name.lastIndexOf('.');
    const base = dot > 0 ? name.substring(0, dot) : name;
    return base.endsWith('_mask') ? `${base}.png` : `${base}_mask.png`;
  }

  private async saveMaskBytes(bytes: Uint8Array): Promise<void> {
    const field = this.maskEditorField;
    const name = this.maskEditorName;
    if (field === null || name.length === 0) {
      return;
    }
    const base = this.normalizedBaseUrl();
    const key = this.editKey(field.nodeId, field.inputName);
    this.maskEditorCache.set(key, bytes);
    this.closeMaskEditor();
    if (base.length === 0) {
      this.setUploadError(field, '未连接 ComfyUI');
      return;
    }
    this.uploadingField = key;
    this.uploadErrorKey = '';
    this.uploadNoticeKey = '';
    try {
      const result = await this.imageUploader.upload(base, {
        filename: this.maskFilename(name),
        bytes: bytes,
        uri: '',
      });
      if (!result.ok) {
        this.setUploadError(field, result.message);
        return;
      }
      this.setFieldText(field, result.reference);
      this.uploadNoticeKey = key;
      this.uploadNotice = result.message;
    } catch (err) {
      this.setUploadError(field, this.errorText(err));
    } finally {
      this.uploadingField = '';
    }
  }

  private setUploadError(field: WorkflowFieldView, message: string): void {
    this.uploadErrorKey = this.editKey(field.nodeId, field.inputName);
    this.uploadError = message;
    this.uploadNoticeKey = '';
    this.uploadNotice = '';
  }

  private errorText(err: object): string {
    const message = (err as Error).message;
    return message !== undefined && message.length > 0 ? message : '操作失败';
  }

  private resetUploadState(): void {
    this.uploadingField = '';
    this.uploadErrorKey = '';
    this.uploadError = '';
    this.uploadNoticeKey = '';
    this.uploadNotice = '';
  }

  private fieldText(field: WorkflowFieldView): string {
    const version = this.editTick;
    if (version < 0) {
      return '';
    }
    const edited = this.edits.get(this.editKey(field.nodeId, field.inputName));
    if (edited !== undefined) {
      return edited === null ? '' : `${edited}`;
    }
    return field.valueText;
  }

  private fieldBool(field: WorkflowFieldView): boolean {
    const version = this.editTick;
    if (version < 0) {
      return false;
    }
    const edited = this.edits.get(this.editKey(field.nodeId, field.inputName));
    if (typeof edited === 'boolean') {
      return edited;
    }
    return field.value === true;
  }

  private setFieldText(field: WorkflowFieldView, text: string): void {
    // TextInput 首次渲染也会触发 onChange；只有值真的变了才算用户编辑，
    // 否则每个字段都会被记成 override，切到会把它变成连线的节点图时就会挡住提交。 
    const key = this.editKey(field.nodeId, field.inputName);
    const current = this.fieldText(field);
    if (text === current) {
      return;
    }
    // 保存原文而不是每个按键都 Number()，否则输入 "0." 会被回写成 "0"， 
    // 小数点根本打不出来。提交前由 overrideValue() 按字段类型转换。 
    this.edits.set(key, text);
    this.editTick++;
    this.scheduleEditRefresh();
    this.scheduleDraftSave();
  }

  /** 内嵌 JSON 图片上传：只改目标 path，再把父级 STRING 整体写回 override。 */
  private applyNestedImage(field: WorkflowFieldView, reference: string): boolean {
    const parentName = field.nestedParentInput;
    if (parentName === undefined) {
      this.setFieldText(field, reference);
      return true;
    }
    let parent: WorkflowFieldView | null = null;
    for (const node of this.view.nodes) {
      if (node.id !== field.nodeId) {
        continue;
      }
      for (const candidate of node.fields) {
        if (candidate.inputName === parentName) {
          parent = candidate;
          break;
        }
      }
      if (parent !== null) {
        break;
      }
    }
    if (parent === null) {
      this.setUploadError(field, '未找到内嵌图片的父级字段');
      return false;
    }
    const parentKey = this.editKey(field.nodeId, parentName);
    const edited = this.edits.get(parentKey);
    const raw = typeof edited === 'string' ? edited : parent.valueText;
    let parsed: Object;
    try {
      parsed = JSON.parse(raw) as Object;
    } catch (err) {
      this.setUploadError(field, '内嵌图片 JSON 无法解析');
      return false;
    }
    const updated = this.replaceJsonPath(parsed, field.nestedPath ?? [], 0, reference);
    if (updated === null) {
      this.setUploadError(field, '内嵌图片路径不存在，原值未修改');
      return false;
    }
    this.edits.set(parentKey, JSON.stringify(updated));
    this.edits.set(this.editKey(field.nodeId, field.inputName), reference);
    this.editTick++;
    this.scheduleEditRefresh();
    this.scheduleDraftSave();
    return true;
  }

  private replaceJsonPath(value: Object, path: string[], index: number, replacement: string): Object | null {
    if (path.length === 0 || index >= path.length) {
      return null;
    }
    const key = path[index];
    const last = index === path.length - 1;
    if (Array.isArray(value)) {
      const array = value as Object[];
      const childIndex = Number(key);
      if (!Number.isInteger(childIndex) || childIndex < 0 || childIndex >= array.length) {
        return null;
      }
      if (last) {
        array[childIndex] = replacement;
      } else {
        const child = this.replaceJsonPath(array[childIndex], path, index + 1, replacement);
        if (child === null) {
          return null;
        }
        array[childIndex] = child;
      }
      return array;
    }
    const record = value as Record<string, Object>;
    if (record[key] === undefined) {
      return null;
    }
    if (last) {
      record[key] = replacement;
    } else {
      const child = this.replaceJsonPath(record[key], path, index + 1, replacement);
      if (child === null) {
        return null;
      }
      record[key] = child;
    }
    return record;
  }

  private setFieldBool(field: WorkflowFieldView, value: boolean): void {
    const key = this.editKey(field.nodeId, field.inputName);
    if (value === this.fieldBool(field)) {
      return;
    }
    this.edits.set(key, value);
    this.editTick++;
    this.scheduleEditRefresh();
    this.scheduleDraftSave();
  }

  /**
   * 节点图切换或节点定义补齐后，字段的可编辑性会变：
   * - 字段现在由连线驱动，之前的值不能再当 override； 
   * - 字段已经不存在（节点定义缺失等），override 没有意义。 
   * 不清理的话，一次无意的首次渲染编辑会永久挡住提交。 
   */
  private pruneEdits(): void {
    const fields = new Map<string, WorkflowFieldView>();
    this.view.nodes.forEach((node: WorkflowNodeView) => {
      node.fields.forEach((field: WorkflowFieldView) => {
        fields.set(this.editKey(field.nodeId, field.inputName), field);
      });
    });
    const visibleNodes = new Map<number, number>();
    this.view.nodes.forEach((node: WorkflowNodeView) => visibleNodes.set(node.id, node.fields.length));
    const stale: string[] = [];
    this.edits.forEach((value: string | number | boolean | null, key: string) => {
      const split = key.split('\u0000');
      const nodeId = split.length > 0 ? Number(split[0]) : -1;
      // 节点不在视图里、或节点还没有字段（定义未到齐）时都不能当作"字段已删除"，
      // 否则冷启动恢复的草稿会在首帧就被清空。
      if (!visibleNodes.has(nodeId)) {
        return;
      }
      if ((visibleNodes.get(nodeId) ?? 0) === 0) {
        return;
      }
      const field = fields.get(key);
      if (field === undefined) {
        stale.push(key);
        return;
      }
      if (field.linked || !field.widget) {
        stale.push(key);
      }
    });
    if (stale.length === 0) {
      return;
    }
    stale.forEach((key: string) => this.edits.delete(key));
    this.editTick++;
    // 让用户知道草稿里有东西被丢了，而不是参数莫名其妙回到默认值。
    promptAction.showToast({ message: `已忽略 ${stale.length} 条失效的本地修改`, duration: 1800 });
  }

  /** 编辑后稍等一会儿再重算 canSubmit/problems，避免每个按键都重建整张字段视图。 */
  private scheduleEditRefresh(): void {
    if (this.editRefreshTimer !== -1) {
      clearTimeout(this.editRefreshTimer);
    }
    this.editRefreshTimer = setTimeout(() => {
      this.editRefreshTimer = -1;
      this.refreshView();
    }, 250);
  }

  private cancelEditRefresh(): void {
    if (this.editRefreshTimer !== -1) {
      clearTimeout(this.editRefreshTimer);
      this.editRefreshTimer = -1;
    }
  }

  private togglePin(node: WorkflowNodeView): void {
    const index = this.pinnedIds.indexOf(node.id);
    if (index >= 0) {
      this.pinnedIds = this.pinnedIds.filter((id: number) => id !== node.id);
    } else {
      this.pinnedIds = [...this.pinnedIds, node.id];
      // 新置顶的节点默认展开，和 Android 的 togglePin 行为一致。 
      if (node.reachable) {
        if (!this.expandedSeed) {
          this.expandedIds = this.autoExpandedIds();
          this.expandedSeed = true;
        }
        if (!this.expandedIds.includes(node.id)) {
          this.expandedIds = [...this.expandedIds, node.id];
        }
      }
    }
    this.pinnedStore.save(this.hostScope(), this.selectedPath, this.pinnedIds);
    this.refreshView(true);
  }

  private requestToggleHidden(node: WorkflowNodeView): void {
    const alreadyHidden = this.hiddenIds.indexOf(node.id) >= 0;
    if (!alreadyHidden && !this.hiddenStore.noticeAcknowledged()) {
      this.openPromptConfirm(
        '隐藏节点',
        '隐藏只影响本机列表显示，不会关闭节点，也不会改变提交内容。\n\n隐藏后的卡片会收在列表底部的「已隐藏」区域，可随时点图标恢复。',
        '隐藏',
        false,
        () => {
          this.hiddenStore.acknowledgeNotice().catch((err: Error) => {
            this.log(`隐藏提示保存失败：${err.message}`);
          });
          this.toggleHidden(node);
        },
      );
      return;
    }
    this.toggleHidden(node);
  }

  private toggleHidden(node: WorkflowNodeView): void {
    const wasHidden = this.hiddenIds.includes(node.id);
    this.hiddenIds = wasHidden
      ? this.hiddenIds.filter((id: number) => id !== node.id)
      : [...this.hiddenIds, node.id];
    if (!wasHidden) {
      this.hiddenExpanded = false;
    }
    this.editTick++;
    this.hiddenStore.save(this.hostScope(), this.selectedPath, this.hiddenIds).catch((err: Error) => {
      this.log(`隐藏节点保存失败：${err.message}`);
    });
  }

  private visibleNodes(): WorkflowNodeView[] {
    return this.view.nodes.filter((node: WorkflowNodeView) => this.hiddenIds.indexOf(node.id) < 0);
  }

  /** 置顶且会进入排序的节点：与共享层 orderNodes 的置顶优先级保持一致。 */
  private isPinnedPriorityNode(node: WorkflowNodeView): boolean {
    return node.pinned && (node.reachable || node.bypassed);
  }

  private pinnedVisibleNodes(): WorkflowNodeView[] {
    return this.visibleNodes().filter((node: WorkflowNodeView) => this.isPinnedPriorityNode(node));
  }

  private pinnedSubmitCount(): number {
    return this.pinnedVisibleNodes().filter((node: WorkflowNodeView) => node.reachable).length;
  }

  private isPinnedBlockStartIn(nodes: WorkflowNodeView[], index: number): boolean {
    if (index < 0 || index >= nodes.length || !this.isPinnedPriorityNode(nodes[index])) {
      return false;
    }
    return index === 0 || !this.isPinnedPriorityNode(nodes[index - 1]);
  }

  private isPinnedBlockStart(index: number): boolean {
    return this.isPinnedBlockStartIn(this.visibleNodes(), index);
  }

  private hiddenNodes(): WorkflowNodeView[] {
    return this.view.nodes.filter((node: WorkflowNodeView) => this.hiddenIds.indexOf(node.id) >= 0);
  }

  private isWorkflowPinned(path: string): boolean {
    return this.pinnedWorkflowPaths.includes(path);
  }

  private orderedCatalogEntries(): CatalogEntry[] {
    const entries: CatalogEntry[] = (this.catalog.entries ?? []).slice();
    entries.sort((a: CatalogEntry, b: CatalogEntry) => {
      const aPinned = this.isWorkflowPinned(a.path);
      const bPinned = this.isWorkflowPinned(b.path);
      if (aPinned !== bPinned) {
        return aPinned ? -1 : 1;
      }
      return a.path.toLowerCase().localeCompare(b.path.toLowerCase());
    });
    return entries;
  }

  private toggleWorkflowPin(path: string): void {
    const wasPinned = this.isWorkflowPinned(path);
    const next = this.pinnedWorkflowPaths.filter((item: string) => item !== path);
    if (!wasPinned) {
      next.push(path);
    }
    this.pinnedWorkflowPaths = next;
    this.pinnedWorkflowStore.save(next).catch((err: Error) => {
      this.log(`工作流置顶保存失败：${err.message}`);
    });
    if (!wasPinned) {
      setTimeout((): void => {
        this.catalogScroller.scrollEdge(Edge.Top);
      }, 0);
    }
  }

  /** 顺序跟主机一致，不因启用/关闭而重排（与 Android 的图选择器一致）。 */
  private parentGraphs(): WorkflowGraphView[] {
    return this.view.graphs.filter((graph: WorkflowGraphView) => graph.outputNodeIds.length > 0);
  }

  private childGraphs(parentId: string): WorkflowGraphView[] {
    return this.view.graphs.filter((graph: WorkflowGraphView) => graph.parentId === parentId);
  }

  /** 药丸是否选中：读 @State graphIds，开关时不需要重建整个 ForEach 项。 */
  private isGraphSelected(id: string): boolean {
    return this.graphIds.includes(id);
  }

  private toggleGraph(graph: WorkflowGraphView): void {
    const index = this.graphIds.indexOf(graph.id);
    if (index >= 0) {
      let next = this.graphIds.filter((id: string) => id !== graph.id);
      const childIds = this.childGraphs(graph.id).map((child: WorkflowGraphView) => child.id);
      next = next.filter((id: string) => !childIds.includes(id));
      this.graphIds = next;
    } else {
      this.graphIds = [...this.graphIds, graph.id];
    }
    this.graphsInitialized = true;
    // 切换节点图后回到自动展开，和 Android toggleGraph 里 expandedOverride = null 一致。 
    this.expandedSeed = false;
    this.expandedIds = [];
    this.persistSession();
    this.refreshView(true);
  }

  /** 落盘当前会话状态（节点开关 + 图选择），重启后按 host+path 恢复。 */
  private persistSession(): void {
    const path = this.selectedPath;
    if (path.length === 0) {
      return;
    }
    const snapshot: SessionStateSnapshot = {
      graphs: this.graphIds,
      bypassed: this.bypassedIds,
      enabled: this.enabledIds,
    };
    this.draftStore.saveSession(this.hostScope(), path, JSON.stringify(snapshot));
  }

  /**
   * 节点开关，对应 Android 的 toggleBypass。 
   *
   * 已关闭（文件里是静音/旁路，或本次会话关过）→ 立刻启用，不需要探测：
   * 打开一个节点不会让工作流更坏。还开着 → 先让共享层试关一次，只有它判定 
   * 会破坏工作流时才弹确认框，普通节点直接关。 
   */
  private toggleNodeBypass(node: WorkflowNodeView): void {
    // 开关在展开区里：关闭后节点会变成不可达，自动展开会把它收起来， 
    // 所以先把手动展开固定住，保证用户还能原地再点回来。 
    if (!this.expandedSeed) {
      this.expandedIds = this.autoExpandedIds();
      this.expandedSeed = true;
    }
    if (!this.expandedIds.includes(node.id)) {
      this.expandedIds = [...this.expandedIds, node.id];
    }
    if (!node.enabled) {
      this.applyNodeBypass(node.id, false);
      return;
    }
    const impact = this.probeNodeDisable(node.id);
    if (impact === null) {
      return;
    }
    if (!impact.ok) {
      const message = impact.message !== undefined && impact.message.length > 0
        ? impact.message : '无法确认关闭该节点的影响';
      promptAction.showToast({ message: message, duration: 1600 });
      return;
    }
    if (impact.breaking) {
      this.bypassConfirmNodeId = node.id;
      this.bypassConfirmReason = impact.reason;
      this.openPromptConfirm(
        '关闭节点',
        `关闭该节点可能导致工作流无法运行，是否确认关闭\n${impact.reason}`,
        '仍要关闭',
        true,
        () => this.confirmNodeBypass(),
      );
      return;
    }
    this.applyNodeBypass(node.id, true);
  }

  /** 同步问一次共享层：关掉这个节点会不会让工作流构建失败或没有可执行输出。 */
  private probeNodeDisable(nodeId: number): DisableImpactResponse | null {
    try {
      return JSON.parse(
        this.bridge.workflow(this.requestJson('disable_impact', '', nodeId)),
      ) as DisableImpactResponse;
    } catch (err) {
      this.log(`关闭影响探测失败：${(err as Error).message}`);
      return null;
    }
  }

  /**
   * 落地一次开关：两份集合互斥且关闭优先，然后只重取视图。 
   *
   * 这里不排序、不滚动：节点顺序由共享层按工作流原文给出，关掉一个节点 
   * 不能让它跳到列表底部（`orderReachable` 在共享层已经处理好了）。 
   */

  /** 节点图浮层的参数行：标签 + 展示值。值已经在共享层格式化，这里只做兜底。 */
  private graphFieldRows(): NodeFieldRow[] {
    const rows: NodeFieldRow[] = [];
    this.view.nodes.forEach((node: WorkflowNodeView) => {
      node.fields.forEach((field: WorkflowFieldView) => {
        let value = '—';
        if (field.linked) {
          value = field.fromNodeLabel !== undefined ? `由连线提供 · ${field.fromNodeLabel}` : '由连线提供';
        } else if (!field.widget) {
          value = '需要连线';
        } else if (field.valueText.length > 0) {
          value = field.valueText;
        }
        rows.push({
          nodeId: field.nodeId,
          name: field.label.length > 0 ? field.label : field.inputName,
          value: value,
          type: field.type,
        });
      });
    });
    return rows;
  }  private cardHeights: Map<number, number> = new Map<number, number>();
  private pinnedHeaderHeight: number = 48;

  /** 跳到某个节点卡片：按已测高度累加出偏移，再让 Scroll 滚过去。 */
  private jumpToNode(nodeId: number): void {
    const targetNode = this.view.nodes.find((node: WorkflowNodeView) => node.id === nodeId);
    if (targetNode === undefined) {
      return;
    }
    const hidden = this.hiddenIds.indexOf(nodeId) >= 0;
    if (hidden && !this.hiddenExpanded) {
      this.hiddenExpanded = true;
      setTimeout(() => this.jumpToNode(nodeId), 80);
      return;
    }
    const subgraphTag = targetNode.subgraph ?? '';
    if (subgraphTag.length > 0 && this.collapsedSubgraphs.indexOf(subgraphTag) >= 0) {
      // 目标在折叠的子图里：先展开，等一帧布局后再计算滚动偏移。
      this.collapsedSubgraphs = this.collapsedSubgraphs.filter((tag: string) => tag !== subgraphTag);
      setTimeout(() => this.jumpToNode(nodeId), 80);
      return;
    }
    // 未测量过的卡片用「已测卡片的平均高度」估算，比固定 150 更接近真实值。
    let measuredSum = 0;
    let measuredCount = 0;
    this.cardHeights.forEach((height: number) => {
      if (height > 0) {
        measuredSum += height;
        measuredCount++;
      }
    });
    const fallback = measuredCount > 0 ? measuredSum / measuredCount : 150;
    const visible = this.visibleNodes();
    let offset = 6 + (this.pinnedVisibleNodes().length > 0 ? this.pinnedHeaderHeight : 0);
    let found = false;
    for (let i = 0; i < visible.length; i++) {
      const node = visible[i];
      if (node.id === nodeId) {
        found = true;
        break;
      }
      offset += (this.cardHeights.get(node.id) ?? fallback) + 9;
      if (this.isSectionStartIn(visible, i)) {
        offset += 30;
      }
    }
    if (!found && hidden) {
      // 隐藏区自己的折叠头在第一张隐藏卡前面。
      offset += 54;
      const hiddenList = this.hiddenNodes();
      for (let i = 0; i < hiddenList.length; i++) {
        const node = hiddenList[i];
        if (node.id === nodeId) {
          found = true;
          break;
        }
        offset += (this.cardHeights.get(node.id) ?? fallback) + 9;
      }
    }
    if (!found) {
      return;
    }
    const target = Math.max(0, offset - 8);
    this.scroller.scrollTo({
      xOffset: 0,
      yOffset: target,
      animation: { duration: 280, curve: Curve.EaseOut },
    });
    setTimeout(() => {
      this.scroller.scrollTo({ xOffset: 0, yOffset: target, animation: { duration: 160, curve: Curve.EaseOut } });
    }, 320);
  }

  private applyNodeBypass(nodeId: number, bypassed: boolean): void {
    if (bypassed) {
      if (!this.bypassedIds.includes(nodeId)) {
        this.bypassedIds = [...this.bypassedIds, nodeId];
      }
      this.enabledIds = this.enabledIds.filter((id: number) => id !== nodeId);
    } else {
      if (!this.enabledIds.includes(nodeId)) {
        this.enabledIds = [...this.enabledIds, nodeId];
      }
      this.bypassedIds = this.bypassedIds.filter((id: number) => id !== nodeId);
    }
    this.bypassConfirmNodeId = -1;
    this.bypassConfirmReason = '';
    this.persistSession();
    this.refreshView();
  }

  /** 确认框里的「仍要关闭」：共享层已经给过原因，直接关。 */
  private confirmNodeBypass(): void {
    const nodeId = this.bypassConfirmNodeId;
    if (nodeId < 0) {
      return;
    }
    this.applyNodeBypass(nodeId, true);
  }

  /** 确认框里的「取消」：什么都不改，节点仍然是启用状态。 */
  private cancelNodeBypass(): void {
    this.bypassConfirmNodeId = -1;
    this.bypassConfirmReason = '';
  }

  /** 节点被关闭后，卡片里的字段只读：控件还在，但不再接受输入。 */
  private nodeFieldEnabled(nodeId: number): boolean {
    for (let i = 0; i < this.view.nodes.length; i++) {
      if (this.view.nodes[i].id === nodeId) {
        return this.view.nodes[i].enabled;
      }
    }
    return true;
  }

  /** 图选择器药丸上的「已启用 / 全部输出图」计数。 */
  private enabledGraphCount(): number {
    let count = 0;
    this.parentGraphs().forEach((graph: WorkflowGraphView) => {
      if (graph.selected) {
        count++;
      }
    });
    return count;
  }

  /** 输入页标题上的字段总数，对应 Android 的 fields.nodes.sumOf { it.fields.size }。 */
  private fieldCount(): number {
    let total = 0;
    this.view.nodes.forEach((node: WorkflowNodeView) => {
      total += node.fields.length;
    });
    return total;
  }

  private reachableNodeCount(): number {
    let total = 0;
    this.view.nodes.forEach((node: WorkflowNodeView) => {
      if (node.reachable) {
        total++;
      }
    });
    return total;
  }

  /** 卡片副标题：有备注时保留主机原名，否则显示输入数量（同 Android NodeInputCard）。 */
  private nodeSubtitle(node: WorkflowNodeView): string {
    if (this.noteOf(node.id).length > 0) {
      return `${node.type} · ${node.displayName}`;
    }
    return `${node.type} · ${node.fields.length} 个输入`;
  }

  /** 自动展开：可达且（置顶或带公共可编辑字段），对应 Android 的 autoExpanded。 */
  private autoExpandedIds(): number[] {
    const result: number[] = [];
    this.view.nodes.forEach((node: WorkflowNodeView) => {
      if (!node.reachable) {
        return;
      }
      if (node.pinned) {
        result.push(node.id);
        return;
      }
      const editable = node.fields.some((field: WorkflowFieldView) =>
        field.common && field.widget && !field.linked);
      if (editable) {
        result.push(node.id);
      }
    });
    return result;
  }

  private isNodeExpanded(node: WorkflowNodeView): boolean {
    if (this.expandedSeed) {
      return this.expandedIds.includes(node.id);
    }
    return this.autoExpandedIds().includes(node.id);
  }

  private toggleNodeExpanded(node: WorkflowNodeView): void {
    if (!this.expandedSeed) {
      this.expandedIds = this.autoExpandedIds();
      this.expandedSeed = true;
    }
    if (this.expandedIds.includes(node.id)) {
      this.expandedIds = this.expandedIds.filter((id: number) => id !== node.id);
    } else {
      this.expandedIds = [...this.expandedIds, node.id];
    }
  }

  /** 节点所属节点图；不属于任何图（rest）时返回 null。 */
  private graphOfNode(node: WorkflowNodeView): WorkflowGraphView | null {
    for (let i = 0; i < this.view.graphs.length; i++) {
      const graph = this.view.graphs[i];
      if (graph.nodeIds.includes(node.id)) {
        return graph;
      }
    }
    return null;
  }

  private graphKeyOfNode(node: WorkflowNodeView): string {
    const graph = this.graphOfNode(node);
    return graph === null ? 'rest' : graph.id;
  }

  /** 列表分组标题：每个节点图前插一行，切换图组时才显示。 */
  private isSectionStartIn(nodes: WorkflowNodeView[], index: number): boolean {
    if (index < 0 || index >= nodes.length || this.isPinnedPriorityNode(nodes[index])) {
      // 置顶节点统一由顶部「置顶节点」分区展示，不再插入原图分区头。
      return false;
    }
    if (index <= 0) {
      return true;
    }
    if (this.isPinnedPriorityNode(nodes[index - 1])) {
      // 置顶分区结束后，普通分区从它的第一张卡片重新起一个标题。
      return true;
    }
    return this.graphKeyOfNode(nodes[index]) !== this.graphKeyOfNode(nodes[index - 1]);
  }

  private isSectionStart(index: number): boolean {
    return this.isSectionStartIn(this.visibleNodes(), index);
  }

  /** 子图展开簇的分区头：在第一个属于该子图的节点前插入。 */
  private isSubgraphStart(index: number): boolean {
    return this.isSubgraphStartIn(this.visibleNodes(), index);
  }

  private isSubgraphStartIn(nodes: WorkflowNodeView[], index: number): boolean {
    const tag: string = nodes[index].subgraph ?? '';
    if (tag.length === 0) {
      return false;
    }
    if (index <= 0) {
      return true;
    }
    return (nodes[index - 1].subgraph ?? '') !== tag;
  }

  private toggleSubgraph(tag: string): void {
    this.collapsedSubgraphs = this.collapsedSubgraphs.indexOf(tag) >= 0
      ? this.collapsedSubgraphs.filter((item: string) => item !== tag)
      : [...this.collapsedSubgraphs, tag];
  }

  private subgraphNodeCount(tag: string): number {
    return this.visibleNodes().filter((node: WorkflowNodeView) => (node.subgraph ?? '') === tag).length;
  }

  private graphTitleOfNode(node: WorkflowNodeView): string {
    const graph = this.graphOfNode(node);
    if (graph === null) {
      return '其他节点';
    }
    if (graph.parentId.length > 0) {
      return `└ ${graph.title}`;
    }
    return graph.title;
  }

  private graphMetaOfNode(node: WorkflowNodeView): string {
    const graph = this.graphOfNode(node);
    if (graph === null) {
      let count = 0;
      this.visibleNodes().forEach((item: WorkflowNodeView) => {
        if (this.graphOfNode(item) === null) {
          count++;
        }
      });
      return `${count} 个节点 · 未归属节点图`;
    }
    let submit = 0;
    this.visibleNodes().forEach((item: WorkflowNodeView) => {
      if (graph.nodeIds.includes(item.id) && item.reachable) {
        submit++;
      }
    });
    if (graph.selected) {
      return `${graph.nodeIds.length} 个节点 · ${submit} 个会提交`;
    }
    return `${graph.nodeIds.length} 个节点 · 未启用`;
  }

  private startClock(): void {
    if (this.clockTimer !== -1) {
      return;
    }
    this.clockTimer = setInterval(() => {
      // 只有"还在跑"的任务需要每秒动；全部结束就停表，省电
      const running = this.tasks.some((task: BridgeTask) =>
        task.state === 'Running' || task.state === 'Queued' || task.state === 'Submitting');
      if (running) {
        this.clockTick = Date.now();
      }
    }, 1000);
  }

  private isTerminalState(state: string): boolean {
    return state === 'Completed' || state === 'Failed' ||
      state === 'Cancelled' || state === 'Unknown';
  }

  /** 后台进度通知：单次任务优先；没有单次任务时显示瀑布流批次进度。 */
  private updateTaskNotification(): void {
    const active = this.tasks
      .filter((task: BridgeTask) =>
        !isWaterfallPath(task.workflowPath) && !this.isTerminalState(task.state))
      .sort((a: BridgeTask, b: BridgeTask) => b.updatedAtMs - a.updatedAtMs)[0];
    if (active !== undefined) {
      const name = active.name !== null && active.name.length > 0 ? active.name : `任务 ${active.id.substring(0, 8)}`;
      this.notifier.notifyProgress(name, this.taskNotificationText(active));
    } else if (this.waterfallAuto || this.tasks.some((task: BridgeTask) =>
      isWaterfallPath(task.workflowPath) && this.waterfallTaskActive(task))) {
      const title = `瀑布流 · ${this.waterfallBatchLabel()}`;
      const text = `已出 ${this.waterfallDoneCount()} 张 · 运行 ${this.waterfallRunningCount()} · 排队 ${this.waterfallQueuedCount()}`;
      this.notifier.notifyProgress(title, text);
    } else {
      this.notifier.cancelProgress();
    }
    this.tasks.forEach((task: BridgeTask) => {
      if (isWaterfallPath(task.workflowPath) ||
        !this.isTerminalState(task.state) || this.doneNotified.has(task.id)) {
        return;
      }
      this.doneNotified.add(task.id);
      const failed = task.state === 'Failed' || (task.error !== null && task.error.length > 0);
      const title = failed ? '任务失败' : '任务完成';
      const body = failed
        ? (task.error !== null && task.error.length > 0 ? task.error : '执行失败')
        : (task.outputRefs.length > 0
          ? task.outputRefs[0].displayName
          : this.taskDurationText(task));
      this.notifier.notifyFinished(title, body);
    });
  }

  private taskNotificationText(task: BridgeTask): string {
    const parts: string[] = [];
    if (task.progressMax > 0) {
      parts.push(`${task.percent}%`);
    }
    if (task.nodeDone > 0) {
      parts.push(`已完成 ${task.nodeDone} 个节点`);
    }
    parts.push(this.taskDurationText(task));
    return parts.join(' · ');
  }

  /** 任务耗时：运行中显示"已用"，结束后显示"耗时"。 */
  private taskDurationText(task: BridgeTask): string {
    if (task.createdAtMs === undefined || task.createdAtMs <= 0) {
      return '';
    }
    const running = task.state === 'Running' || task.state === 'Queued' || task.state === 'Submitting';
    const end = running ? Date.now() : task.updatedAtMs;
    const seconds = Math.max(0, Math.floor((end - task.createdAtMs) / 1000));
    const minutes = Math.floor(seconds / 60);
    const rest = seconds % 60;
    const tail = (rest < 10 ? ':0' : ':') + rest;
    const label = running ? '已用' : '耗时';
    return `${label} ${Math.floor(minutes / 60) > 0 ? Math.floor(minutes / 60) + ':' + (minutes % 60 < 10 ? '0' : '') + (minutes % 60) : minutes}${tail}`;
  }

  /** 任务状态文案，和 Android taskStateLabel 一一对应。 */
  private taskStateName(state: string): string {
    if (state === 'Submitting') {
      return '提交中';
    }
    if (state === 'Queued') {
      return '排队中';
    }
    if (state === 'Running') {
      return '执行中';
    }
    if (state === 'Completed') {
      return '已完成';
    }
    if (state === 'Failed') {
      return '失败';
    }
    if (state === 'Cancelled') {
      return '已取消';
    }
    return '状态未知';
  }

  /** 「全部节点」里每个节点的状态标签，同 Android 底部弹层。 */
  private nodeStateLabel(node: WorkflowNodeView): string {
    if (node.missing) {
      return '缺少定义';
    }
    // 生效状态优先于可达性：被关掉的节点即使原本会提交，也应该显示“已关闭”。 
    if (!node.enabled) {
      return '已关闭';
    }
    if (!node.reachable) {
      return '不会提交';
    }
    return `${node.fields.length} 个输入`;
  }

  /** 节点备注覆盖显示名；副标题仍保留主机原名，避免认错节点。 */
  private noteOf(nodeId: number): string {
    const version = this.nodeNotesVersion;
    if (version < 0) {
      return '';
    }
    return this.notes.get(nodeId) ?? '';
  }

  private nodeTitle(node: WorkflowNodeView): string {
    const note = this.noteOf(node.id);
    return note.length > 0 ? note : node.displayName;
  }

  private openNoteEditor(node: WorkflowNodeView): void {
    this.noteEditorId = node.id;
    this.noteDraft = this.noteOf(node.id);
  }

  private persistNotes(): void {
    this.nodeNotesVersion++;
    this.noteStore.save(this.hostScope(), this.selectedPath, this.notes)
      .catch((err: Error) => this.log(`保存备注失败：${err.message}`));
  }

  private previewUri(field: WorkflowFieldView): string {
    const version = this.previewVersion;
    if (version < 0) {
      return '';
    }
    return this.previewUris.get(this.editKey(field.nodeId, field.inputName)) ?? '';
  }

  private saveNote(): void {
    const id = this.noteEditorId;
    if (id < 0) {
      return;
    }
    const text = this.noteDraft.replace(/[\t\n\r]+/g, ' ').trim();
    if (text.length === 0) {
      this.notes.delete(id);
    } else {
      this.notes.set(id, text);
    }
    this.persistNotes();
    this.noteEditorId = -1;
    this.noteDraft = '';
  }

  private clearNote(): void {
    const id = this.noteEditorId;
    if (id < 0) {
      return;
    }
    this.notes.delete(id);
    this.persistNotes();
    this.noteEditorId = -1;
    this.noteDraft = '';
  }

  private matchesNode(node: WorkflowNodeView, query: string): boolean {
    const q = query.trim().toLowerCase();
    if (q.length === 0) {
      return true;
    }
    const hay: string[] = [`#${node.id}`, node.displayName, node.type, this.noteOf(node.id)];
    node.fields.forEach((field: WorkflowFieldView) => hay.push(field.type));
    return hay.some((part: string) => part.toLowerCase().indexOf(q) >= 0);
  }

  private nodeHasTrait(node: WorkflowNodeView, trait: number): boolean {
    if (trait === 3) {
      return node.needsInput;
    }
    return node.fields.some((field: WorkflowFieldView) => {
      const type = field.type.toUpperCase();
      if (trait === 0) {
        return node.type === 'LoadImage' || type.indexOf('IMAGE') >= 0;
      }
      if (trait === 1) {
        return type === 'STRING';
      }
      return type === 'INT' || type === 'FLOAT';
    });
  }

  private filteredNodes(): WorkflowNodeView[] {
    const version = this.nodeNotesVersion;
    if (version < 0) {
      return [];
    }
    const traits = this.traitFilter;
    return this.view.nodes.filter((node: WorkflowNodeView) => {
      if (!this.matchesNode(node, this.nodeQuery)) {
        return false;
      }
      if (traits.length === 0) {
        return true;
      }
      return traits.some((trait: number) => this.nodeHasTrait(node, trait));
    });
  }

  /** 运行中任务多久没有更新（秒）；用来提示"主机可能在加载模型"。 */
  private taskSilentSeconds(task: BridgeTask): number {
    if (task.state !== 'Running') {
      return 0;
    }
    return Math.floor((Date.now() - task.updatedAtMs) / 1000);
  }

  private isTraitSelected(trait: number): boolean {
    return this.traitFilter.includes(trait);
  }

  private toggleTrait(trait: number): void {
    if (this.traitFilter.includes(trait)) {
      this.traitFilter = this.traitFilter.filter((item: number) => item !== trait);
    } else {
      this.traitFilter = [...this.traitFilter, trait];
    }
  }

  private submitWorkflow(force: boolean = false): void {
    if (!this.running) {
      this.submitNotice = '请先连接 ComfyUI';
      return;
    }
    this.submitting = true;
    this.prepareSeeds();
    this.submitNotice = '';
    this.notice = '';
    try {
      // 每次提交一个唯一短 token，共享层会把它追加到 SaveImage 的 filename_prefix， 
      // 避免工作流前缀（如 %date:...%）不被 ComfyUI 识别时反复覆盖同一份产物。 
      const runToken = `${Date.now().toString(36)}${(this.submitNonce++).toString(36)}`;
      const response = JSON.parse(this.bridge.workflow(this.requestJson('prompt', runToken))) as PromptResponse;
      if (!response.ok || response.prompt === null) {
        const problems = response.problems !== undefined ? response.problems : [];
        const lines = problems.map((problem: BuildProblemView) => problem.display);
        this.submitNotice = lines.length > 0 ? lines.join('\n') : (response.message ?? '不能提交');
        return;
      }
      // 这里只说明“请求发出去了”。服务器接受后会回 submit_accepted， 
      // 校验失败会回 submit_rejected；不能在这一步就显示“已提交”。 
      const warnings = response.warnings !== undefined ? response.warnings : [];
      if (warnings.length > 0 && !force) {
        // Same as Android: warnings do not block, but ask before submitting.
        this.confirmPrompt = JSON.stringify(response.prompt);
        this.confirmWarnings = warnings;
        this.openPromptConfirm(
          '提交前确认',
          `以下提示不会阻止提交：\n${warnings.map((item: string) => `· ${item}`).join('\n')}`,
          '仍然提交',
          false,
          () => this.confirmSubmit(),
        );
        this.submitNotice = '';
        return;
      }
      this.submitNotice = warnings.length > 0
        ? `正在提交，等待服务器接受…（${warnings.join('；')}）`
        : '正在提交，等待服务器接受…';
      this.bridge.submit(JSON.stringify(response.prompt), this.view.name, this.selectedPath);
      this.detailTab = 1;
    } catch (err) {
      this.submitNotice = `提交失败：${(err as Error).message}`;
    } finally {
      this.submitting = false;
    }
  }

  private confirmSubmit(): void {
    const prompt = this.confirmPrompt;
    this.confirmOpen = false;
    this.confirmWarnings = [];
    this.confirmPrompt = '';
    if (prompt.length === 0) {
      return;
    }
    this.submitNotice = '正在提交，等待服务器接受…';
    this.bridge.submit(prompt, this.view.name, this.selectedPath);
    this.detailTab = 1;
  }

  private cancelSubmitConfirm(): void {
    this.confirmOpen = false;
    this.confirmWarnings = [];
    this.confirmPrompt = '';
    this.submitNotice = '';
  }

  private noticeColor(): string {
    if (this.notice.startsWith('提交被拒绝')) {
      return this.c().err;
    }
    if (this.notice.startsWith('已提交')) {
      return this.c().ok;
    }
    return this.c().warn;
  }

  /** 按钮禁用时，把“为什么不能提交”放在按钮正上方，避免只看到灰按钮没有提示。 */
  private blockReason(): string {
    // 原因由共享决策层生成，ArkTS 只负责渲染。 
    return this.view.blockReason.length > 0
      ? this.view.blockReason
      : '不可提交：工作流还没有就绪';
  }

  // ---- 可关闭的错误提示 ----

  /** 错误块的 key：`taskId|errorText`；工作流级错误用 `selectedPath#来源` 当作用域 id。 */
  private errorSurfaceKey(scopeId: string, text: string): string {
    return `${scopeId}|${text}`;
  }

  private workflowScopeId(surface: string): string {
    // 工作流级错误没有 taskId，用「工作流 + 错误来源」当作用域，避免不同错误文案
    // 恰好相同时互相顶掉对方的关闭状态。 
    return `${this.selectedPath}#${surface}`;
  }

  /** 构建失败的完整文案（problems 每条一行），key 跟着内容变。 */
  private buildErrorText(): string {
    return this.view.problems.map((problem: BuildProblemView) => problem.display).join('\n');
  }

  private isErrorDismissed(scopeId: string, text: string): boolean {
    return text.length > 0 && this.dismissedErrorKey === this.errorSurfaceKey(scopeId, text);
  }

  /**
   * 关掉一条错误提示：只影响展示，不改错误来源。key 里带错误原文， 
   * 下一条不同的错误依然会显示；按工作流持久化，重开工作流仍然保持关闭。 
   */
  private dismissError(scopeId: string, text: string): void {
    if (text.length === 0) {
      return;
    }
    const key = this.errorSurfaceKey(scopeId, text);
    this.dismissedErrorKey = key;
    if (this.selectedPath.length === 0) {
      return;
    }
    this.dismissedStore.save(this.hostScope(), this.selectedPath, key)
      .catch((err: Error) => this.log(`错误关闭状态保存失败：${err.message}`));
  }

  private openArtifacts(task: BridgeTask): void {
    this.artifactTask = task;
    this.artifactOpen = true;
    this.previewOpen = false;
    this.previewCursor = 0;
    this.previewCanPrev = false;
    this.previewCanNext = false;
    this.previewScale = 1;
    this.previewOffsetX = 0;
    this.previewOffsetY = 0;
    this.previewError = false;
    this.downloadNotice = '';
    this.downloadFailedKey = '';
    this.artifactCrossNotice = '';
  }

  private closeArtifacts(): void {
    this.artifactOpen = false;
    this.previewOpen = false;
    // 下载可能还在后台跑；保留 downloadingKey，重新打开时不会重复点同一份。 
    this.downloadNotice = '';
    this.downloadFailedKey = '';
  }

  private artifactUrl(output: BridgeOutput): string {
    const base = this.normalizedBaseUrl();
    if (base.length === 0 || output.path.length === 0) {
      return '';
    }
    return base + output.path;
  }

  /** 主机 input 目录里的文件播放地址（参数页试听已上传的音频）。 */
  private inputFileUrl(name: string): string {
    const base: string = this.normalizedBaseUrl();
    if (base.length === 0 || name.length === 0) {
      return '';
    }
    return `${base}/view?filename=${encodeURIComponent(name)}&type=input`;
  }

  private artifactKey(output: BridgeOutput): string {
    return `${output.type}\u0000${output.subfolder}\u0000${output.filename}`;
  }

  private download(output: BridgeOutput): void {
    const context = this.uiContext;
    if (context === null) {
      this.downloadNotice = '没有 Ability 上下文，不能保存产物';
      return;
    }
    const key: string = this.artifactKey(output);
    this.downloadingKey = key;
    this.downloadNotice = '';
    this.downloadFailedKey = '';
    this.downloader.download(context, this.normalizedBaseUrl(), output).then((result: ArtifactDownloadResult) => {
      this.downloadingKey = '';
      if (result.ok || result.cancelled === true) {
        this.downloadNotice = result.message;
      } else {
        this.downloadNotice = `保存失败：${result.message}`;
        // 行内用 err 文案 + 一个 ghost 重试，和 Android DownloadStatusLine 一致。 
        this.downloadFailedKey = key;
      }
      this.log(result.message);
    }).catch((err: Error) => {
      this.downloadingKey = '';
      this.downloadNotice = `保存失败：${err.message}`;
      this.downloadFailedKey = key;
    });
  }

  private isGalleryOutput(output: BridgeOutput): boolean {
    return output.image || output.video;
  }

  private artifactActionLabel(output: BridgeOutput): string {
    return this.isGalleryOutput(output) ? '保存到相册' : '下载';
  }

  private artifactActionBusyLabel(output: BridgeOutput): string {
    return this.isGalleryOutput(output) ? '保存中…' : '下载中…';
  }

  private downloadNoticeColor(): string {
    if (this.downloadNotice.startsWith('已保存')) {
      return this.c().ok;
    }
    if (this.downloadNotice.startsWith('已取消')) {
      return this.c().textMuted;
    }
    return this.c().err;
  }

  private catalogError(): string {
    return this.catalog.error !== undefined ? this.catalog.error : '';
  }

  private taskLabel(task: BridgeTask): string {
    return task.name !== null && task.name.length > 0 ? task.name : (task.promptId ?? task.id);
  }

  // ---- 任务页：分组、配色与卡片文案（对应 Android TaskList.kt） ----

  /**
   * 任务按最近更新时间倒序，和 Android `sortedByDescending { it.createdAtMs }` 一致。 
   * 鸿蒙侧桥接只给 updatedAtMs（没有创建时间），用更新时间排同一目的。 
   */
  private tasksNewestFirst(list: BridgeTask[]): BridgeTask[] {
    const sorted: BridgeTask[] = list.slice();
    sorted.sort((a: BridgeTask, b: BridgeTask) => b.updatedAtMs - a.updatedAtMs);
    return sorted;
  }

  /** 任务历史把同一瀑布流批次汇总成一张卡；底层子任务仍用于排队和对账。 */
  private taskHistoryGroups(): BridgeTask[] {
    const result: BridgeTask[] = this.tasks.filter((task: BridgeTask) => !isWaterfallPath(task.workflowPath));
    const groups: Map<string, BridgeTask[]> = new Map();
    this.tasks.forEach((task: BridgeTask) => {
      if (!isWaterfallPath(task.workflowPath) || task.workflowPath === null) {
        return;
      }
      const key: string = task.workflowPath;
      const list: BridgeTask[] = groups.get(key) ?? [];
      list.push(task);
      groups.set(key, list);
    });
    groups.forEach((items: BridgeTask[], path: string) => {
      items.sort((a: BridgeTask, b: BridgeTask) => a.createdAtMs - b.createdAtMs);
      const latest = items[items.length - 1];
      let state: string = latest.state;
      if (items.some((task: BridgeTask) => task.state === 'Running' || task.state === 'Submitting')) {
        state = 'Running';
      } else if (items.some((task: BridgeTask) => task.state === 'Queued')) {
        state = 'Queued';
      }
      const outputRefs: BridgeOutput[] = [];
      const seen: Set<string> = new Set();
      let createdAtMs: number = latest.createdAtMs;
      let updatedAtMs: number = latest.updatedAtMs;
      items.forEach((task: BridgeTask) => {
        createdAtMs = Math.min(createdAtMs, task.createdAtMs);
        updatedAtMs = Math.max(updatedAtMs, task.updatedAtMs);
        task.outputRefs.forEach((output: BridgeOutput) => {
          const key: string = `${output.filename}|${output.subfolder}|${output.type}`;
          if (!seen.has(key)) {
            seen.add(key);
            outputRefs.push(output);
          }
        });
      });
      const source: string = waterfallSourcePath(path) ?? '工作流';
      const name: string = source.substring(source.lastIndexOf('/') + 1).replace('.json', '');
      result.push({
        id: `waterfall-batch:${path}`,
        promptId: null,
        name: `瀑布流 · ${name}`,
        workflowPath: path,
        state: state,
        percent: 0,
        progressValue: 0,
        progressMax: 0,
        progressNode: null,
        outputs: outputRefs.length,
        outputRefs: outputRefs,
        error: null,
        updatedAtMs: updatedAtMs,
        createdAtMs: createdAtMs,
        nodeDone: 0,
      });
    });
    return result;
  }

  /** 进行中：提交中 + 执行中，对应 Android TaskState.Submitting / Running。 */
  private inProgressTasks(): BridgeTask[] {
    return this.tasksNewestFirst(this.taskHistoryGroups().filter((task: BridgeTask) =>
      task.state === 'Submitting' || task.state === 'Running'));
  }

  /** 排队中：对应 Android TaskState.Queued。 */
  private queuedTasks(): BridgeTask[] {
    return this.tasksNewestFirst(this.taskHistoryGroups().filter((task: BridgeTask) => task.state === 'Queued'));
  }

  /** 已结束：完成 / 失败 / 取消 / 未知；状态胶囊仍分别显示具体状态。 */
  private finishedTasks(): BridgeTask[] {
    return this.tasksNewestFirst(this.taskHistoryGroups().filter((task: BridgeTask) =>
      task.state !== 'Submitting' && task.state !== 'Running' && task.state !== 'Queued'));
  }

  private hasVisibleTasks(): boolean {
    return this.inProgressTasks().length > 0 ||
      this.queuedTasks().length > 0 ||
      this.finishedTasks().length > 0;
  }

  /** 状态色：Android PillTone（Ok / Warn / Err / Neutral）到调色板的映射。 */
  private taskToneColor(state: string): string {
    if (state === 'Running') {
      return this.c().ok;
    }
    if (state === 'Submitting' || state === 'Queued') {
      return this.c().warn;
    }
    if (state === 'Failed') {
      return this.c().err;
    }
    return this.c().textMuted;
  }

  private taskToneBackground(state: string): string {
    if (state === 'Running') {
      return this.c().okSoft;
    }
    if (state === 'Submitting' || state === 'Queued') {
      return this.c().warnSoft;
    }
    if (state === 'Failed') {
      return this.c().errSoft;
    }
    return this.c().cardStrong;
  }

  /** 卡片左侧 3vp 状态色轨，同 Android TaskCard 的 rail。 */
  private taskRailColor(state: string): string {
    if (state === 'Running') {
      return this.c().ok;
    }
    if (state === 'Submitting' || state === 'Queued') {
      return this.c().warn;
    }
    if (state === 'Failed') {
      return this.c().err;
    }
    return this.c().textDim;
  }

  /** Android 只在有进度快照时画进度条；这里用状态 + percent 判断。 */
  private taskShowsProgress(task: BridgeTask): boolean {
    if (task.id.startsWith('waterfall-batch:')) {
      return false;
    }
    return task.state === 'Running' || task.state === 'Submitting' || task.percent > 0;
  }

  /** 卡片上的产物摘要行，文案同 Android：「输出：a、b」。 */
  private taskOutputLine(task: BridgeTask): string {
    if (task.id.startsWith('waterfall-batch:')) {
      return `本批共 ${task.outputRefs.length} 个产物`;
    }
    const names: string[] = [];
    task.outputRefs.forEach((output: BridgeOutput) => {
      names.push(output.displayName.length > 0 ? output.displayName : output.filename);
    });
    return `输出：${names.join('、')}`;
  }

  /** 卡片缩略图：最多 3 张可访问的图片产物，复用 artifactUrl 拼装。 */
  private taskThumbnails(task: BridgeTask): BridgeOutput[] {
    const images: BridgeOutput[] = [];
    task.outputRefs.forEach((output: BridgeOutput) => {
      if (images.length < 3 && output.image && this.artifactUrl(output).length > 0) {
        images.push(output);
      }
    });
    return images;
  }

  /** ForEach key：状态、进度、产物和错误变化时重建卡片。 */
  private taskCardKey(task: BridgeTask): string {
    const error: string = task.error !== null ? task.error : '';
    return `${task.id}:${task.state}:${task.percent}:${task.outputRefs.length}:${error}`;
  }

  /** 任务页「刷新」：让共享层重新对账一次，不重建会话。 */
  private refreshTaskState(): void {
    if (!this.running) {
      return;
    }
    this.bridge.reconnect();
  }

  /** 关于页：复制项目仓库首页，不指向 Release。 */
  private copyProjectUrl(): void {
    try {
      const data: pasteboard.PasteData =
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, PROJECT_URL);
      pasteboard.getSystemPasteboard().setDataSync(data);
      promptAction.showToast({ message: '已复制项目地址', duration: 1600 });
    } catch (err) {
      promptAction.showToast({ message: this.errorText(err), duration: 1600 });
    }
  }

  /**
   * 关于页「检查更新」：只调用应用市场官方更新。
   *
   * showUpdateDialog 必须紧跟在 checkAppUpdate 之后；稍后提醒、版本记忆
   * 都由官方弹窗处理，应用内不保存任何更新状态。
   */
  private async checkUpdateManually(): Promise<void> {
    if (this.updateChecking) {
      return;
    }
    this.updateChecking = true;
    this.updateNote = '检查中…';
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const outcome = await this.appUpdateService.checkAndShow(context);
      if (outcome === AppUpdateOutcome.NO_UPDATE) {
        this.updateNote = '已是最新版本';
        promptAction.showToast({ message: '当前已是最新版本', duration: 1800 });
      } else if (outcome === AppUpdateOutcome.DIALOG_SHOWN) {
        this.updateNote = `当前 ${APP_VERSION}`;
      } else {
        this.updateNote = '检查失败';
        promptAction.showToast({ message: '更新检查失败，请稍后重试', duration: 2000 });
      }
    } catch (err) {
      this.updateNote = '检查失败';
      promptAction.showToast({ message: '更新检查失败，请稍后重试', duration: 2000 });
    } finally {
      this.updateChecking = false;
    }
  }

  /** 用系统浏览器打开外部链接（例如备案查询页）。 */
  private async openExternalUrl(url: string): Promise<void> {
    if (url.length === 0) {
      return;
    }
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const want: Want = {
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: url,
      };
      await context.startAbility(want);
    } catch (err) {
      promptAction.showToast({ message: this.errorText(err), duration: 2000 });
    }
  }

  /** 方形小图标按钮：备注 / 置顶 / 展开，对应 Android 的 NodeIconButton。 */
  @Builder
  NodeIconButton(glyph: string, active: boolean, pressKey: string, action: () => void) {
    Row() {
      Text(glyph)
        .fontSize(13)
        .fontColor(active ? this.c().accent : this.c().textMuted)
    }
    .width(30)
    .height(30)
    .justifyContent(FlexAlign.Center)
    .borderRadius(10)
    .backgroundColor(active ? this.c().accentSoft : Color.Transparent)
    .border({ width: 1, color: active ? this.c().accentBorder : this.c().border })
    .scale(this.pressScaleOptions(pressKey, 0.9))
    .onTouch((event: TouchEvent) => this.onPressTouch(event, pressKey))
    .onClick(() => action())
  }

  /** 圆角状态胶囊，对应 Android SpectrumPill。 */
  @Builder
  StatusTag(label: string, color: string, background: string) {
    Row({ space: 5 }) {
      Row()
        .width(5)
        .height(5)
        .borderRadius(3)
        .backgroundColor(color)
      Text(label)
        .fontSize(10)
        .fontColor(color)
        .maxLines(1)
    }
    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
    .borderRadius(999)
    .backgroundColor(background)
  }

  /** 筛选 chip，对应 Android SpectrumChip。 */
  @Builder
  Chip(label: string, trait: number, action: () => void) {
    Text(label)
      .fontSize(11.5)
      .fontWeight(this.isTraitSelected(trait) ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.isTraitSelected(trait) ? this.c().accentInk : this.c().textMuted)
      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
      .borderRadius(999)
      .backgroundColor(this.isTraitSelected(trait) ? this.c().accent : this.c().card)
      .border({ width: 1, color: this.isTraitSelected(trait) ? this.c().accent : this.c().border })
      .scale(this.pressScaleOptions(`chip-${label}`))
      .onTouch((event: TouchEvent) => this.onPressTouch(event, `chip-${label}`))
      .onClick(() => action())
  }

  /** 子图展开簇的分区头：跟 SectionHeader 同层级，不单独占一张卡片。 */
  @Builder
  SubgraphHeader(node: WorkflowNodeView) {
    Row({ space: 6 }) {
      Column({ space: 1 }) {
        Text(`子图 ${node.subgraph ?? ''}`)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(0.4)
          .fontColor(this.c().textMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if ((node.subgraphWidgets ?? '').length > 0) {
          Text(node.subgraphWidgets ?? '')
            .fontSize(9)
            .fontFamily('monospace')
            .fontColor(this.c().textDim)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text(`${this.subgraphNodeCount(node.subgraph ?? '')} 个节点`)
        .fontSize(9)
        .fontFamily('monospace')
        .fontColor(this.c().textDim)
      Text(this.collapsedSubgraphs.indexOf(node.subgraph ?? '') >= 0 ? '展开 ▾' : '收起 ▴')
        .fontSize(10)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.c().accent)
    }
    .width('100%')
    .padding({ left: 2, top: 6, bottom: 1 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => { this.toggleSubgraph(node.subgraph ?? ''); })
  }

  private directorField(node: WorkflowNodeView, inputName: string): WorkflowFieldView | null {
    for (const field of node.fields) {
      if (field.inputName === inputName && field.nestedParentInput === undefined) {
        return field;
      }
    }
    return null;
  }

  private directorImageField(node: WorkflowNodeView, path: string[]): WorkflowFieldView | null {
    const wanted = JSON.stringify(path);
    for (const field of node.fields) {
      if (field.nestedParentInput !== undefined && JSON.stringify(field.nestedPath ?? []) === wanted) {
        return field;
      }
    }
    return null;
  }

  private directorText(node: WorkflowNodeView, inputName: string): string {
    const field = this.directorField(node, inputName);
    return field === null ? '' : this.fieldText(field);
  }

  private toggleDirectorAdvanced(nodeId: number): void {
    if (this.directorAdvancedIds.includes(nodeId)) {
      this.directorAdvancedIds = this.directorAdvancedIds.filter((id: number) => id !== nodeId);
    } else {
      this.directorAdvancedIds = [...this.directorAdvancedIds, nodeId];
    }
  }

  private directorAdvanced(nodeId: number): boolean {
    return this.directorAdvancedIds.includes(nodeId);
  }

  private directorDuration(seconds: number): string {
    if (seconds <= 0) {
      return '—';
    }
    return seconds >= 10 ? `${seconds.toFixed(1)} 秒` : `${seconds.toFixed(1)} 秒`;
  }

  private directorPromptKey(nodeId: number, segment: DirectorSegmentView): string {
    const stable = segment.id.length > 0 ? segment.id : `index_${segment.index}`;
    return `${nodeId}:${stable}`;
  }

  private directorKey(node: WorkflowNodeView): string {
    const director = node.director;
    if (director === undefined) {
      return '';
    }
    return `${director.totalFrames}:` + director.segments.map((segment: DirectorSegmentView) =>
      `${segment.id}:${segment.startFrame}:${segment.endFrame}:${segment.durationSec}:${segment.prompt.length}`).join('|');
  }

  private directorPromptText(node: WorkflowNodeView, segment: DirectorSegmentView): string {
    const draft = this.directorPromptDrafts.get(this.directorPromptKey(node.id, segment));
    return draft === undefined ? segment.prompt : draft;
  }

  private setDirectorPromptDraft(node: WorkflowNodeView, segment: DirectorSegmentView, text: string): void {
    const next = new Map(this.directorPromptDrafts);
    next.set(this.directorPromptKey(node.id, segment), text);
    this.directorPromptDrafts = next;
  }

  private updateDirectorPrompt(raw: string, segment: DirectorSegmentView, prompt: string): string | null {
    let parsed: Object;
    try {
      parsed = JSON.parse(raw) as Object;
    } catch (err) {
      return null;
    }
    const root = parsed as Record<string, Object>;
    const segments = root['segments'] as Object[];
    if (!Array.isArray(segments) || segment.index < 0 || segment.index >= segments.length) {
      return null;
    }
    const target = segments[segment.index] as Record<string, Object>;
    target['prompt'] = prompt;
    const targetId = segment.id.length > 0 ? segment.id : `${target['id'] ?? ''}`;
    const containers: string[] = ['keyframes', 'shots'];
    for (const container of containers) {
      const items = root[container] as Object[];
      if (!Array.isArray(items)) {
        continue;
      }
      for (let i = 0; i < items.length; i++) {
        const item = items[i] as Record<string, Object>;
        const itemId = `${item['id'] ?? ''}`;
        const match = targetId.length > 0 && itemId.length > 0 ? itemId === targetId : i === segment.index;
        if (match) {
          item['prompt'] = prompt;
        }
      }
    }
    return JSON.stringify(parsed);
  }

  private changeDirectorDuration(node: WorkflowNodeView, segment: DirectorSegmentView, delta: number): void {
    if (!this.nodeFieldEnabled(node.id)) {
      return;
    }
    const parent = this.directorField(node, 'timeline_data');
    if (parent === null) {
      return;
    }
    const parentKey = this.editKey(node.id, parent.inputName);
    const edited = this.edits.get(parentKey);
    const raw = typeof edited === 'string' ? edited : parent.valueText;
    let parsed: Object;
    try {
      parsed = JSON.parse(raw) as Object;
    } catch (err) {
      return;
    }
    const root = parsed as Record<string, Object>;
    const segments = root['segments'] as Object[];
    if (!Array.isArray(segments) || segment.index < 0 || segment.index >= segments.length) {
      return;
    }
    const target = segments[segment.index] as Record<string, Object>;
    const fps = Math.max(1, Number(root['frameRate'] ?? 24));
    const exactSeconds = (segment.endFrame - segment.startFrame) / fps;
    const nextSeconds = Math.max(1 / fps, exactSeconds + delta);
    const length = Math.max(1, Math.round(nextSeconds * fps));
    target['length'] = length;
    target['frameCount'] = length;
    target['durationSec'] = length / fps;
    this.normalizeDirector(root, fps);
    this.edits.set(parentKey, JSON.stringify(root));
    this.editTick++;
    this.scheduleEditRefresh();
    this.scheduleDraftSave();
    this.refreshView();
    promptAction.showToast({ message: `分镜 ${segment.index + 1} 已设为 ${(length / fps).toFixed(1)} 秒`, duration: 1400 });
  }

  private normalizeDirector(root: Record<string, Object>, fps: number): void {
    const segments = (root['segments'] as Object[]) ?? [];
    const sourceKeyframes = Array.isArray(root['keyframes']) ? root['keyframes'] as Object[] : [];
    const sourceShots = Array.isArray(root['shots']) ? root['shots'] as Object[] : [];
    const usedKeyframes: number[] = [];
    const usedShots: number[] = [];
    const nextKeyframes: Object[] = [];
    const nextShots: Object[] = [];
    let cursor = 0;
    for (const element of segments) {
      const segment = element as Record<string, Object>;
      const id = `${segment['id'] ?? ''}`;
      let length = Number(segment['length'] ?? segment['frameCount'] ?? 0);
      if (!Number.isFinite(length) || length < 1) {
        length = Math.max(1, Math.round(Number(segment['durationSec'] ?? 1) * fps));
      } else {
        length = Math.max(1, Math.round(length));
      }
      segment['start'] = cursor;
      segment['length'] = length;
      segment['frameCount'] = length;
      segment['durationSec'] = length / fps;

      const group: number[] = [];
      for (let i = 0; i < sourceKeyframes.length; i++) {
        if (usedKeyframes.indexOf(i) >= 0) {
          continue;
        }
        const item = sourceKeyframes[i] as Record<string, Object>;
        const itemId = `${item['id'] ?? ''}`;
        if (id.length > 0 && (itemId === id || itemId.startsWith(`${id}_`))) {
          group.push(i);
        }
      }
      let totalWeight = 0;
      group.forEach((index: number) => {
        const item = sourceKeyframes[index] as Record<string, Object>;
        totalWeight += Math.max(1, Number(item['frameCount'] ?? item['length'] ?? 1));
      });
      totalWeight = Math.max(1, totalWeight);
      let usedFrames = 0;
      group.forEach((index: number, groupIndex: number) => {
        usedKeyframes.push(index);
        const item = sourceKeyframes[index] as Record<string, Object>;
        const remaining = Math.max(1, length - usedFrames);
        const weight = Math.max(1, Number(item['frameCount'] ?? item['length'] ?? 1));
        const frames = groupIndex === group.length - 1
          ? remaining
          : Math.min(remaining, Math.max(1, Math.round(length * weight / totalWeight)));
        const copy = item as Record<string, Object>;
        copy['start'] = cursor + usedFrames;
        copy['length'] = frames;
        copy['frameCount'] = frames;
        copy['durationSec'] = frames / fps;
        nextKeyframes.push(copy);
        usedFrames += frames;
      });

      for (let i = 0; i < sourceShots.length; i++) {
        if (usedShots.indexOf(i) >= 0) {
          continue;
        }
        const shot = sourceShots[i] as Record<string, Object>;
        const shotId = `${shot['id'] ?? ''}`;
        if (id.length > 0 && (shotId === id || shotId.startsWith(`${id}_`))) {
          usedShots.push(i);
          shot['durationSec'] = length / fps;
          if (shot['start'] !== undefined) {
            shot['start'] = cursor;
          }
          if (shot['length'] !== undefined) {
            shot['length'] = length;
          }
          if (shot['frameCount'] !== undefined) {
            shot['frameCount'] = length;
          }
          nextShots.push(shot);
        }
      }
      cursor += length;
    }
    root['totalFrames'] = cursor;
    root['durationSec'] = cursor / fps;
    if (Array.isArray(root['keyframes'])) {
      root['keyframes'] = nextKeyframes;
    }
    if (Array.isArray(root['shots'])) {
      root['shots'] = nextShots;
    }
    const batch = root['batchWorkspaces'];
    if (batch !== undefined && batch !== null && typeof batch === 'object') {
      const workspaces = batch as Record<string, Object>;
      for (const key of Object.keys(workspaces)) {
        const value = workspaces[key];
        if (value !== null && typeof value === 'object') {
          const nested = value as Record<string, Object>;
          const nestedFps = Math.max(1, Number(nested['frameRate'] ?? fps));
          this.normalizeDirector(nested, nestedFps);
        }
      }
    }
  }
  private selectedDirectorIds(root: Record<string, Object>): string[] {
    if (root['runSelectEnabled'] !== true) {
      return [];
    }
    const segments = root['segments'] as Object[];
    const selection = root['runSelection'] as Object[];
    if (!Array.isArray(segments) || !Array.isArray(selection)) {
      return [];
    }
    const ids: string[] = [];
    selection.forEach((item: Object) => {
      const index = Number(item);
      if (Number.isInteger(index) && index >= 0 && index < segments.length) {
        const segment = segments[index] as Record<string, Object>;
        ids.push(`${segment['id'] ?? ''}`);
      }
    });
    return ids;
  }

  private syncDirectorSelection(root: Record<string, Object>, ids: string[]): void {
    if (root['runSelectEnabled'] !== true) {
      return;
    }
    const segments = root['segments'] as Object[];
    if (!Array.isArray(segments)) {
      return;
    }
    const positions: Map<string, number> = new Map();
    segments.forEach((item: Object, index: number) => {
      const segment = item as Record<string, Object>;
      positions.set(`${segment['id'] ?? ''}`, index);
    });
    const selection: number[] = [];
    ids.forEach((id: string) => {
      const index = positions.get(id);
      if (index !== undefined) {
        selection.push(index);
      }
    });
    selection.sort((left: number, right: number) => left - right);
    root['runSelection'] = selection;
    if (selection.length === 0) {
      root['runSelectEnabled'] = false;
    }
  }

  private deleteDirectorSegment(node: WorkflowNodeView, segment: DirectorSegmentView): void {
    if (!this.nodeFieldEnabled(node.id)) {
      return;
    }
    const root = this.readDirectorRoot(node);
    if (root === null) {
      return;
    }
    const selected = this.selectedDirectorIds(root);
    const segments = root['segments'] as Object[];
    if (segment.index < 0 || segment.index >= segments.length) {
      return;
    }
    segments.splice(segment.index, 1);
    this.normalizeDirector(root, Math.max(1, Number(root['frameRate'] ?? 24)));
    this.syncDirectorSelection(root, selected);
    this.applyDirectorRoot(node, root, `已删除分镜 ${segment.index + 1}`);
  }

  private moveDirectorSegment(node: WorkflowNodeView, segment: DirectorSegmentView, delta: number): void {
    if (!this.nodeFieldEnabled(node.id)) {
      return;
    }
    const root = this.readDirectorRoot(node);
    if (root === null) {
      return;
    }
    const selected = this.selectedDirectorIds(root);
    const segments = root['segments'] as Object[];
    const target = segment.index + delta;
    if (segment.index < 0 || segment.index >= segments.length || target < 0 || target >= segments.length) {
      return;
    }
    const moved = segments.splice(segment.index, 1)[0];
    segments.splice(target, 0, moved);
    this.normalizeDirector(root, Math.max(1, Number(root['frameRate'] ?? 24)));
    this.syncDirectorSelection(root, selected);
    this.applyDirectorRoot(node, root, `分镜已${delta < 0 ? '上移' : '下移'}`);
  }

  private duplicateDirectorSegment(node: WorkflowNodeView, segment: DirectorSegmentView): void {
    if (!this.nodeFieldEnabled(node.id)) {
      return;
    }
    const root = this.readDirectorRoot(node);
    if (root === null) {
      return;
    }
    const selected = this.selectedDirectorIds(root);
    const segments = root['segments'] as Object[];
    if (segment.index < 0 || segment.index >= segments.length) {
      return;
    }
    const base = segments[segment.index] as Record<string, Object>;
    const baseId = `${base['id'] ?? ''}`;
    const ids = new Set<string>();
    segments.forEach((item: Object) => ids.add(`${(item as Record<string, Object>)['id'] ?? ''}`));
    let serial = segments.length + 1;
    while (ids.has(`cp_seg_${serial}`)) {
      serial++;
    }
    const newId = `cp_seg_${serial}`;
    const copy = JSON.parse(JSON.stringify(base)) as Record<string, Object>;
    copy['id'] = newId;
    segments.splice(segment.index + 1, 0, copy);

    const keyframes = Array.isArray(root['keyframes']) ? root['keyframes'] as Object[] : [];
    keyframes.slice().forEach((item: Object) => {
      const frame = item as Record<string, Object>;
      const oldId = `${frame['id'] ?? ''}`;
      if (baseId.length > 0 && (oldId === baseId || oldId.startsWith(`${baseId}_`))) {
        const clone = JSON.parse(JSON.stringify(frame)) as Record<string, Object>;
        clone['id'] = newId + (oldId.startsWith(baseId) ? oldId.substring(baseId.length) : '');
        keyframes.push(clone);
      }
    });
    const shots = Array.isArray(root['shots']) ? root['shots'] as Object[] : [];
    shots.slice().forEach((item: Object) => {
      const shot = item as Record<string, Object>;
      const oldId = `${shot['id'] ?? ''}`;
      if (baseId.length > 0 && (oldId === baseId || oldId.startsWith(`${baseId}_`))) {
        const clone = JSON.parse(JSON.stringify(shot)) as Record<string, Object>;
        clone['id'] = newId;
        shots.push(clone);
      }
    });
    this.normalizeDirector(root, Math.max(1, Number(root['frameRate'] ?? 24)));
    this.syncDirectorSelection(root, selected);
    this.applyDirectorRoot(node, root, '已复制分镜');
  }

  private addBlankDirectorSegment(node: WorkflowNodeView, segmentIndex: number): void {
    if (!this.nodeFieldEnabled(node.id)) {
      return;
    }
    const root = this.readDirectorRoot(node);
    if (root === null) {
      return;
    }
    const selected = this.selectedDirectorIds(root);
    const segments = root['segments'] as Object[];
    if (segments.length === 0) {
      return;
    }
    const baseIndex = Math.max(0, Math.min(segmentIndex, segments.length - 1));
    const base = segments[baseIndex] as Record<string, Object>;
    const baseId = `${base['id'] ?? ''}`;
    const ids = new Set<string>();
    segments.forEach((item: Object) => ids.add(`${(item as Record<string, Object>)['id'] ?? ''}`));
    let serial = segments.length + 1;
    while (ids.has(`cp_seg_${serial}`)) {
      serial++;
    }
    const newId = `cp_seg_${serial}`;
    const fps = Math.max(1, Number(root['frameRate'] ?? 24));
    const length = Math.max(1, Math.round(5 * fps));
    const copy = JSON.parse(JSON.stringify(base)) as Record<string, Object>;
    copy['id'] = newId;
    copy['start'] = 0;
    copy['length'] = length;
    copy['frameCount'] = length;
    copy['durationSec'] = length / fps;
    copy['prompt'] = '';
    const emptyImage: EmptyDirectorImage = { imageFile: '' };
    copy['genImage'] = emptyImage;
    copy['endImage'] = emptyImage;
    copy['refs'] = [];
    copy['refAudios'] = [];
    copy['refVideos'] = [];
    segments.splice(baseIndex + 1, 0, copy);

    const keyframes = Array.isArray(root['keyframes']) ? root['keyframes'] as Object[] : [];
    keyframes.slice().forEach((item: Object) => {
      const frame = item as Record<string, Object>;
      const oldId = `${frame['id'] ?? ''}`;
      if (baseId.length > 0 && (oldId === baseId || oldId.startsWith(`${baseId}_`))) {
        const clone = JSON.parse(JSON.stringify(frame)) as Record<string, Object>;
        clone['id'] = newId + (oldId.startsWith(baseId) ? oldId.substring(baseId.length) : '');
        clone['imageFile'] = '';
        clone['width'] = 0;
        clone['height'] = 0;
        clone['prompt'] = '';
        keyframes.push(clone);
      }
    });
    const shots = Array.isArray(root['shots']) ? root['shots'] as Object[] : [];
    shots.slice().forEach((item: Object) => {
      const shot = item as Record<string, Object>;
      const oldId = `${shot['id'] ?? ''}`;
      if (baseId.length > 0 && (oldId === baseId || oldId.startsWith(`${baseId}_`))) {
        const clone = JSON.parse(JSON.stringify(shot)) as Record<string, Object>;
        clone['id'] = newId;
        clone['prompt'] = '';
        clone['startImage'] = emptyImage;
        clone['endImage'] = emptyImage;
        shots.push(clone);
      }
    });
    this.normalizeDirector(root, fps);
    this.syncDirectorSelection(root, selected);
    this.applyDirectorRoot(node, root, '已新建空白分镜');
  }

  private addDirectorSegment(node: WorkflowNodeView): void {
    const director = node.director;
    if (director === undefined || director.segments.length === 0) {
      return;
    }
    this.addBlankDirectorSegment(node, director.segments.length - 1);
  }

  private readDirectorRoot(node: WorkflowNodeView): Record<string, Object> | null {
    const parent = this.directorField(node, 'timeline_data');
    if (parent === null) {
      return null;
    }
    const parentKey = this.editKey(node.id, parent.inputName);
    const edited = this.edits.get(parentKey);
    const raw = typeof edited === 'string' ? edited : parent.valueText;
    try {
      return JSON.parse(raw) as Record<string, Object>;
    } catch (err) {
      return null;
    }
  }

  private applyDirectorRoot(node: WorkflowNodeView, root: Record<string, Object>, message: string): void {
    const parent = this.directorField(node, 'timeline_data');
    if (parent === null) {
      return;
    }
    const fps = Math.max(1, Number(root['frameRate'] ?? 24));
    this.normalizeDirector(root, fps);
    this.edits.set(this.editKey(node.id, parent.inputName), JSON.stringify(root));
    this.editTick++;
    this.scheduleEditRefresh();
    this.scheduleDraftSave();
    this.refreshView();
    promptAction.showToast({ message: message, duration: 1400 });
  }

  private saveDirectorPrompt(node: WorkflowNodeView, segment: DirectorSegmentView): void {
    const draft = this.directorPromptText(node, segment);
    const parent = this.directorField(node, 'timeline_data');
    if (parent === null) {
      return;
    }
    const parentKey = this.editKey(node.id, parent.inputName);
    const edited = this.edits.get(parentKey);
    const raw = typeof edited === 'string' ? edited : parent.valueText;
    const updated = this.updateDirectorPrompt(raw, segment, draft);
    if (updated === null) {
      return;
    }
    this.edits.set(parentKey, updated);
    this.editTick++;
    this.scheduleEditRefresh();
    this.scheduleDraftSave();
    promptAction.showToast({ message: '提示词已保存', duration: 1400 });
  }

  /** Director 专用卡片：先给结论和分镜，再决定是否展开原始参数。 */
  @Builder
  DirectorCard(node: WorkflowNodeView) {
    if (node.director !== undefined) {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          Text('Director')
            .fontSize(10)
            .fontFamily('monospace')
            .fontColor(this.c().accentInk)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor(this.c().accent)
            .borderRadius(8)
          Text(node.director.taskType.length > 0 ? node.director.taskType : '视频分镜')
            .fontSize(11.5)
            .fontColor(this.c().text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 6 }) {
          this.DirectorMetric(`${node.director.width}×${node.director.height}`)
          this.DirectorMetric(`${node.director.totalFrames} 帧`)
          this.DirectorMetric(this.directorDuration(node.director.totalFrames / Math.max(1, node.director.frameRate)))
          this.DirectorMetric(`${node.director.segments.length} 个分镜`)
        }
        .width('100%')

        Column({ space: 8 }) {
          ForEach(node.director.segments, (segment: DirectorSegmentView) => {
            Column({ space: 6 }) {
              Row({ space: 8 }) {
                Text(`分镜 ${segment.index + 1}`)
                  .fontSize(12)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.c().text)
                Text(`${segment.startFrame}–${segment.endFrame} 帧 · ${this.directorDuration(segment.durationSec)}`)
                  .fontSize(9.5)
                  .fontFamily('monospace')
                  .fontColor(this.c().textDim)
                  .layoutWeight(1)
                Text('−1s')
                  .fontSize(9)
                  .fontColor(this.nodeFieldEnabled(node.id) ? this.c().accent : this.c().textDim)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .backgroundColor(this.c().accentSoft)
                  .borderRadius(6)
                  .onClick(() => this.changeDirectorDuration(node, segment, -1))
                Text('+1s')
                  .fontSize(9)
                  .fontColor(this.nodeFieldEnabled(node.id) ? this.c().accent : this.c().textDim)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .backgroundColor(this.c().accentSoft)
                  .borderRadius(6)
                  .onClick(() => this.changeDirectorDuration(node, segment, 1))
                if (segment.continuityFromPrev) {
                  Text('接续上段')
                    .fontSize(9)
                    .fontColor(this.c().accent)
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .backgroundColor(this.c().accentSoft)
                    .borderRadius(6)
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              TextArea({
                text: this.directorPromptText(node, segment),
                placeholder: '本段分镜提示词',
              })
                .fontSize(11)
                .fontColor(this.c().text)
                .placeholderColor(this.c().textDim)
                .caretColor(this.c().accent)
                .height(72)
                .width('100%')
                .onChange((value: string) => this.setDirectorPromptDraft(node, segment, value))

              Row({ space: 8 }) {
                this.GhostAction(
                  '保存提示词',
                  this.nodeFieldEnabled(node.id),
                  () => this.saveDirectorPrompt(node, segment),
                )
                Blank()
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Row({ space: 8 }) {
                this.DirectorImageButton(node, segment.startImagePath, '首帧', segment.startImage)
                this.DirectorImageButton(node, segment.endImagePath, '尾帧', segment.endImage)
              }
              .width('100%')

              Row({ space: 6 }) {
                Text('上移')
                  .fontSize(9)
                  .fontColor(this.c().textMuted)
                  .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                  .backgroundColor(this.c().card)
                  .borderRadius(6)
                  .onClick(() => this.moveDirectorSegment(node, segment, -1))
                Text('下移')
                  .fontSize(9)
                  .fontColor(this.c().textMuted)
                  .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                  .backgroundColor(this.c().card)
                  .borderRadius(6)
                  .onClick(() => this.moveDirectorSegment(node, segment, 1))
                Text('复制')
                  .fontSize(9)
                  .fontColor(this.c().accent)
                  .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                  .backgroundColor(this.c().accentSoft)
                  .borderRadius(6)
                  .onClick(() => this.duplicateDirectorSegment(node, segment))
                Text('删除')
                  .fontSize(9)
                  .fontColor(this.c().err)
                  .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                  .backgroundColor(this.c().errSoft)
                  .borderRadius(6)
                  .onClick(() => {
                    this.openPromptConfirm(
                      '删除这个分镜？',
                      '会从当前分镜列表和 keyframes/shots 中移除，并重算后续分镜起点。',
                      '删除',
                      true,
                      () => this.deleteDirectorSegment(node, segment),
                    );
                  })
                Blank()
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .padding(10)
            .backgroundColor(this.c().cardStrong)
            .borderRadius(12)
            .border({ width: 1, color: this.c().border })
          }, (segment: DirectorSegmentView) => `${node.id}:${segment.index}`)
        }
        .width('100%')

        this.GhostAction('新建空白分镜', this.nodeFieldEnabled(node.id), () => this.addDirectorSegment(node))

        Row({ space: 8 }) {
          this.DirectorMetric(`CFG ${this.directorText(node, 'cfg')}`)
          this.DirectorMetric(`Seed ${this.directorText(node, 'seed')}`)
          this.DirectorMetric(`${this.directorText(node, 'steps')} 步`)
        }
        .width('100%')
        Row({ space: 8 }) {
          this.DirectorMetric(this.directorText(node, 'sampler'))
          this.DirectorMetric(this.directorText(node, 'scheduler'))
        }
        .width('100%')

        Row({ space: 8 }) {
          Text(this.directorAdvanced(node.id) ? '收起高级参数' : '高级参数 / 原始 JSON')
            .fontSize(11)
            .fontColor(this.c().accent)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor(this.c().accentSoft)
            .borderRadius(8)
            .onClick(() => {
              if (!this.isNodeExpanded(node)) {
                this.toggleNodeExpanded(node);
              }
              this.toggleDirectorAdvanced(node.id);
            })
          Blank()
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
      .backgroundColor(this.c().card)
      .borderRadius(14)
      .border({ width: 1, color: this.c().accentBorder })
    }
  }

  @Builder
  DirectorMetric(text: string) {
    Text(text)
      .fontSize(9.5)
      .fontFamily('monospace')
      .fontColor(this.c().textMuted)
      .padding({ left: 7, right: 7, top: 4, bottom: 4 })
      .backgroundColor(this.c().cardStrong)
      .borderRadius(7)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
  }

  @Builder
  DirectorImageButton(node: WorkflowNodeView, path: string[], label: string, current: string | undefined) {
    Column({ space: 3 }) {
      Text(`${label}：${current !== undefined && current.length > 0 ? current : '未设置'}`)
        .fontSize(9.5)
        .fontColor(current !== undefined && current.length > 0 ? this.c().textMuted : this.c().textDim)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      this.GhostAction(
        current !== undefined && current.length > 0 ? `更换${label}` : `选择${label}`,
        this.running && this.uploadingField.length === 0 && this.nodeFieldEnabled(node.id),
        () => {
          const field = this.directorImageField(node, path);
          if (field !== null) {
            this.pickAndUpload(field);
          }
        },
      )
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  DirectorAdvancedFields(node: WorkflowNodeView) {
    Column({ space: 10 }) {
      Text('原始参数')
        .fontSize(10)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.c().textMuted)
        .width('100%')
      ForEach(
        node.fields.filter((field: WorkflowFieldView) => field.nestedParentInput === undefined),
        (field: WorkflowFieldView, index: number) => {
          this.FieldRow(field, index, node.maskEditable === true)
        },
        (field: WorkflowFieldView) =>
          `${node.id}:${field.inputName}:${field.linked}:${field.widget}:${field.needsInput}:${field.type}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 节点卡片，对应 Android NodeInputCard：标题行 + 方形按钮 + 展开的字段区。 */
  @Builder
  NodeCard(node: WorkflowNodeView) {
    Column() {
      Row({ space: 6 }) {
        Column({ space: 2 }) {
          Row() {
            Text(`#${node.id}`)
              .fontSize(11)
              .fontFamily('monospace')
              .fontColor(this.c().textDim)
              .padding({ right: 6 })
            Text(this.nodeTitle(node))
              .fontSize(13.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(node.enabled ? this.c().text : this.c().textDim)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Bottom)
          Text(this.nodeSubtitle(node))
            .fontSize(9.5)
            .fontFamily('monospace')
            .fontColor(this.c().textDim)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .onClick(() => this.toggleNodeExpanded(node))

        if (node.needsInput) {
          this.StatusTag('待填写', this.c().err, this.c().errSoft)
        }
        this.NodeIconButton('✎', this.noteOf(node.id).length > 0, `note-${node.id}`,
          () => this.openNoteEditor(node))
        this.NodeIconButton('⇧', node.pinned, `pin-${node.id}`, () => this.togglePin(node))
        this.NodeIconButton('⊘', this.hiddenIds.indexOf(node.id) >= 0, `hidden-${node.id}`,
          () => this.requestToggleHidden(node))
        this.NodeIconButton(this.isNodeExpanded(node) ? '▴' : '▾', false, `expand-${node.id}`,
          () => this.toggleNodeExpanded(node))
      }
      .width('100%')
      .padding({ left: 13, right: 9, top: 10, bottom: 10 })
      .alignItems(VerticalAlign.Center)

      if (node.uiOnly === true) {
        Text('前端标注节点（Reroute / Note / Label 等），不参与执行。')
          .fontSize(11)
          .lineHeight(16)
          .fontColor(this.c().textDim)
          .width('100%')
          .padding({ left: 13, right: 13, top: 2, bottom: 2 })
      } else if (node.missing) {
        if (this.classPending(node.type)) {
          // 定义还在路上：不要说成“服务端没有”，否则首帧会误报整个工作流缺节点。 
          Text('正在加载该节点的定义…')
            .fontSize(11)
            .lineHeight(16)
            .fontColor(this.c().textDim)
            .width('100%')
            .padding({ left: 13, right: 13, top: 2, bottom: 2 })
        } else {
          Text('服务端没有该节点的定义，不能调参；提交会被拒绝。')
            .fontSize(11)
            .lineHeight(16)
            .fontColor(this.c().err)
            .width('100%')
            .padding({ left: 13, right: 13, top: 2, bottom: 2 })
        }
      } else if (!node.enabled) {
        // 关闭状态优先解释：即使节点本身不可达，用户先要知道“是我关的”。 
        Text('已关闭，提交时会跳过该节点。')
          .fontSize(11)
          .lineHeight(16)
          .fontColor(this.c().textMuted)
          .width('100%')
          .padding({ left: 13, right: 13, top: 2, bottom: 2 })
      } else if (!node.reachable) {
        Text('未连接到输出节点，不会被提交。')
          .fontSize(11)
          .lineHeight(16)
          .fontColor(this.c().textDim)
          .width('100%')
          .padding({ left: 13, right: 13, top: 2, bottom: 2 })
      }

      if (node.director !== undefined) {
        this.DirectorCard(node)
      }

      if (this.isNodeExpanded(node)) {
        Column({ space: 10 }) {
          if (node.director !== undefined) {
            if (this.directorAdvanced(node.id)) {
              this.DirectorAdvancedFields(node)
            }
          } else {
            // 无专用卡片的节点保持原来的通用字段区。
            Column({ space: 10 }) {
              ForEach(
                node.fields.filter((field: WorkflowFieldView) => field.nestedParentInput === undefined),
                (field: WorkflowFieldView, index: number) => {
                  this.FieldRow(field, index, node.maskEditable === true)
                },
                (field: WorkflowFieldView) =>
                  `${node.id}:${field.inputName}:${field.linked}:${field.widget}:${field.needsInput}:${field.type}`)
              if (node.fields.some((field: WorkflowFieldView) => field.nestedParentInput !== undefined)) {
                Text('内嵌图片')
                  .fontSize(10)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.c().textMuted)
                  .width('100%')
                  .padding({ top: 2 })
                ForEach(
                  node.fields.filter((field: WorkflowFieldView) => field.nestedParentInput !== undefined),
                  (field: WorkflowFieldView, index: number) => {
                    this.FieldRow(field, index, false)
                  },
                  (field: WorkflowFieldView) =>
                    `${node.id}:${field.inputName}:${field.linked}:${field.widget}:${field.needsInput}:${field.type}`)
              }
              if (node.fields.length === 0) {
                Text('没有可调参数。')
                  .fontSize(11)
                  .fontColor(this.c().textDim)
              }
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
            .opacity(node.enabled ? 1 : 0.55)
          }

          // 开关放在展开内容最底部、右对齐：收起时整行不渲染，不会误触。
          this.NodeBypassRow(node)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ left: 13, right: 13, top: 2, bottom: 13 })
        .transition(TransitionEffect.OPACITY
          .combine(TransitionEffect.translate({ y: 6 }))
          .animation({ duration: 220, curve: Curve.EaseOut }))
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    // 关闭的卡片不再用卡片底色，退回到页面底色：整张卡“沉下去”，但仍保留边框可辨。 
    .backgroundColor(node.enabled ? this.c().card : this.c().background)
    .borderRadius(18)
    .border({ width: 1, color: node.pinned ? this.c().accentBorder : this.c().border })
    .clip(true)
    .onAreaChange((oldValue: Area, newValue: Area) => {
      // 记录卡片高度，供「跳转」按偏移滚动时累加
      this.cardHeights.set(node.id, Number(newValue.height));
    })
  }

  /**
   * 节点开关行，对应 Android 的 BypassIconButton：左边一行说明，右边 36vp 图标按钮。 
   *
   * 只在展开内容的最底部出现；收起时整行不渲染，滚动列表里不会误触。 
   */
  @Builder
  NodeBypassRow(node: WorkflowNodeView) {
    Row({ space: 8 }) {
      Blank()
      Text(node.enabled ? '关闭该节点' : '启用该节点')
        .fontSize(11)
        .fontColor(node.enabled ? this.c().textDim : this.c().textMuted)
      this.NodeBypassButton(node.enabled, `bypass-${node.id}`, () => this.toggleNodeBypass(node))
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  /**
   * 开关本体：36vp 点击区 + 纯图元画的电源图标（不引图标库）。 
   *
   * 启用 = 强调色描边 + accentSoft 底色；关闭 = 暗色描边并压到 55% 透明度。 
   * 图标只由「圆角边框的容器 + 一根竖杆」叠出来：全是通用属性（border/
   * borderRadius/backgroundColor），不依赖 Shape 的 fill/stroke（那组 API
   * 在当前兼容的 SDK 12 上会报版本告警）。 
   */
  @Builder
  NodeBypassButton(enabled: boolean, pressKey: string, action: () => void) {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Top }) {
        // 圆环：透明填充 + 圆角边框，就是一个空心的电源圆环。 
        Row()
          .width(12)
          .height(12)
          .borderRadius(6)
          .border({ width: 1.8, color: enabled ? this.c().accent : this.c().textDim })
          .margin({ top: 3 })
        // 竖杆从圆环顶部穿出：电源符号的标志，和圆环叠成完整图标。 
        Row()
          .width(1.8)
          .height(9)
          .borderRadius(1)
          .backgroundColor(enabled ? this.c().accent : this.c().textDim)
      }
      .width(16)
      .height(16)
      .opacity(enabled ? 1 : 0.55)
    }
    .width(36)
    .height(36)
    .borderRadius(10)
    .backgroundColor(enabled ? this.c().accentSoft : '#00000000')
    .border({ width: 1, color: enabled ? this.c().accentBorder : this.c().border })
    .scale(this.pressScaleOptions(pressKey, 0.9))
    .onTouch((event: TouchEvent) => this.onPressTouch(event, pressKey))
    .onClick(() => action())
  }

  /** 字段行，对应 Android FieldEditor：标签 + 类型 + 控件 + 必填提示。 */
  @Builder
  FieldRow(field: WorkflowFieldView, index: number, maskEditable: boolean) {
    Column({ space: 4 }) {
      Row() {
        Text(field.label.length > 0 ? field.label : field.inputName)
          .fontSize(11)
          .fontColor(this.c().textMuted)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(field.type)
          .fontSize(8.5)
          .fontFamily('monospace')
          .letterSpacing(0.6)
          .fontColor(this.c().textDim)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (field.linked) {
        Text(field.fromNodeLabel !== undefined ? `由连线提供 · ${field.fromNodeLabel}` : '由连线提供')
          .fontSize(11)
          .fontColor(this.c().textDim)
      } else if (!field.widget) {
        if (field.unsupportedControl === true) {
          Text('客户端暂不支持编辑此控件，保持原值提交。')
            .fontSize(11)
            .fontColor(this.c().textDim)
        } else {
          Text(field.required ? '需要连线；当前未连接，提交会被拒绝。' : '可选连线；当前未连接。')
            .fontSize(11)
            .fontColor(field.required ? this.c().err : this.c().textDim)
        }
      } else if (this.isUploadField(field)) {
        this.ImageField(field, maskEditable && field.nestedParentInput === undefined)
      } else if (field.options.length > 0) {
        this.OptionField(field)
      } else if (field.type === 'BOOLEAN') {
        Toggle({ type: ToggleType.Switch, isOn: this.fieldBool(field) })
          // 节点被关闭后字段只读：外观保留，但不再接受点击。 
          .enabled(this.nodeFieldEnabled(field.nodeId))
          .selectedColor(this.c().accent)
          .switchPointColor(this.c().accentInk)
          .onChange((value: boolean) => this.setFieldBool(field, value))
      } else if (field.type === 'STRING') {
        // 提示词这类长文本用 TextArea：自动换行，超出高度内部滚动。 
        TextArea({ text: this.fieldText(field), placeholder: '' })
          .enabled(this.nodeFieldEnabled(field.nodeId))
          .fontSize(12.5)
          .fontColor(this.c().text)
          .placeholderColor(this.c().textDim)
          .caretColor(this.c().accent)
          .backgroundColor(this.c().card)
          .borderRadius(12)
          .border({ width: 1, color: this.c().border })
          .height(96)
          .width('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .onChange((value: string) => this.setFieldText(field, value))
      } else {
        TextInput({ text: this.fieldText(field), placeholder: '' })
          .enabled(this.nodeFieldEnabled(field.nodeId))
          .fontSize(12.5)
          .fontFamily('monospace')
          .fontColor(this.c().text)
          .placeholderColor(this.c().textDim)
          .caretColor(this.c().accent)
          .backgroundColor(this.c().card)
          .borderRadius(12)
          .border({ width: 1, color: this.c().border })
          .height(38)
          .width('100%')
          .padding({ left: 12, right: 12 })
          .onChange((value: string) => this.setFieldText(field, value))
      }

      if (this.isSeedField(field)) {
        this.SeedActions(field)
      }

      if (field.required && field.widget && !field.linked &&
        field.value === null && this.fieldText(field).length === 0) {
        Text('必填')
          .fontSize(9.5)
          .fontFamily('monospace')
          .fontColor(this.c().err)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .transition(TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: 8 }))
      .animation({ duration: 200, curve: Curve.EaseOut, delay: Math.min(index, 10) * 22 }))
  }

  /** LoadImage 的 image 控件：缩略图 + 上传按钮 + 上传结果提示。 */
  @Builder
  ImageField(field: WorkflowFieldView, maskEditable: boolean) {
    Column({ space: 6 }) {
      Row({ space: 10 }) {
        if (field.uploadKind !== 'audio' && this.previewUri(field).length > 0) {
          Image(this.previewUri(field))
            .width(56)
            .height(56)
            .borderRadius(10)
            .objectFit(ImageFit.Cover)
            .border({ width: 1, color: this.c().border })
        }
        this.GhostAction(
          this.uploadingField === this.editKey(field.nodeId, field.inputName)
            ? '上传中…'
            : (field.uploadKind === 'audio'
              ? (this.fieldText(field).length > 0 ? '更换音频' : '选择音频')
              : (this.fieldText(field).length > 0 ? '更换图片' : '从相册选择')),
          this.running && this.uploadingField.length === 0 && this.nodeFieldEnabled(field.nodeId),
          () => {
            this.pickAndUpload(field);
          },
        )
        if (maskEditable && field.uploadKind !== 'audio') {
          this.GhostAction(
            '编辑蒙版',
            this.running && this.uploadingField.length === 0 &&
              this.nodeFieldEnabled(field.nodeId) && this.fieldText(field).length > 0,
            () => {
              this.openMaskEditor(field);
            },
          )
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.fieldText(field).length > 0
        ? `当前：${this.fieldText(field)}`
        : (field.uploadKind === 'audio' ? '尚未选择音频' : '尚未选择图片'))
        .fontSize(10.5)
        .fontFamily('monospace')
        .fontColor(this.fieldText(field).length > 0 ? this.c().textMuted : this.c().textDim)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      // 音频上传完成后直接试听：从主机的 input 目录拉（type=input）。
      if (field.uploadKind === 'audio' && this.fieldText(field).length > 0) {
        AudioPlayer({
          url: this.inputFileUrl(this.fieldText(field)),
          isDark: this.isDark,
        })
          .width('100%')
      }
      if (this.uploadNoticeKey === this.editKey(field.nodeId, field.inputName)) {
        Text(this.uploadNotice)
          .fontSize(10.5)
          .fontColor(this.c().ok)
          .width('100%')
      }
      if (this.uploadErrorKey === this.editKey(field.nodeId, field.inputName)) {
        Text(this.uploadError)
          .fontSize(10.5)
          .fontColor(this.c().err)
          .width('100%')
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  /** 下拉选项字段，对应 Android OptionPicker 的触发器外观。 */
  @Builder
  OptionField(field: WorkflowFieldView) {
    // 不用 Select：它的弹层底色跟系统主题走，深色模式下是一整块白。
    Row({ space: 6 }) {
      Text(this.shortOptionName(this.fieldText(field)).length > 0
        ? this.shortOptionName(this.fieldText(field)) : '选择…')
        .fontSize(11.5)
        .fontFamily('monospace')
        .fontColor(this.c().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text('▾').fontSize(10).fontColor(this.c().textDim)
    }
    .width('100%')
    .constraintSize({ minHeight: 38 })
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .backgroundColor(this.c().card)
    .borderRadius(12)
    .border({ width: 1, color: this.c().border })
    .opacity(this.nodeFieldEnabled(field.nodeId) ? 1 : 0.5)
    .onClick(() => {
      if (this.nodeFieldEnabled(field.nodeId)) {
        this.optionMenuKey = this.editKey(field.nodeId, field.inputName);
        this.optionMenuOpen = true;
      }
    })
    .bindPopup(this.optionMenuOpen && this.optionMenuKey === this.editKey(field.nodeId, field.inputName), {
      builder: this.OptionMenu(field),
      placement: Placement.Bottom,
      popupColor: this.c().dialog,
      enableArrow: false,
      autoCancel: true,
      radius: 12,
      onStateChange: (event) => {
        if (!event.isVisible) {
          this.optionMenuOpen = false;
        }
      },
    })
  }

  /** 下拉候选：自绘深色菜单，长文件名最多两行，避免右侧被截掉。 */
  @Builder
  OptionMenu(field: WorkflowFieldView) {
    List({ space: 2 }) {
      ForEach(field.options, (option: string, index: number) => {
        ListItem() {
          Text(this.shortOptionName(option))
            .fontSize(12)
            .fontFamily('monospace')
            .fontColor(option === this.fieldText(field) ? this.c().accent : this.c().text)
            .width('100%')
            .padding({ left: 12, right: 12, top: 9, bottom: 9 })
            .backgroundColor(option === this.fieldText(field) ? this.c().accentSoft : Color.Transparent)
            .borderRadius(8)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .onClick(() => {
              this.setFieldText(field, option);
              this.optionMenuOpen = false;
            })
        }
      }, (option: string, index: number) => `${index}:${option}`)
    }
    .width(320)
    .constraintSize({ maxHeight: 380 })
    .padding(6)
    .scrollBar(BarState.Off)
    .backgroundColor(this.c().dialog)
    .borderRadius(12)
    .border({ width: 1, color: this.c().border })
  }

  @Builder
  NoteEditor() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('节点备注')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.c().text)
          .layoutWeight(1)
        Text('关闭')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .padding({ left: 7, right: 7, top: 7, bottom: 7 })
          .borderRadius(8)
          .onClick(() => {
            this.noteEditorId = -1;
            this.noteDraft = '';
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(`#${this.noteEditorId} · 只保存在本机，用于卡片和「全部节点」里的显示名。`)
        .fontSize(11)
        .fontColor(this.c().textDim)
        .width('100%')

      TextInput({ text: this.noteDraft, placeholder: '给这个节点起个好认的名字' })
        .fontSize(12.5)
        .fontColor(this.c().text)
        .placeholderColor(this.c().textDim)
        .caretColor(this.c().accent)
        .backgroundColor(this.c().card)
        .borderRadius(12)
        .border({ width: 1, color: this.c().border })
        .height(40)
        .width('100%')
        .padding({ left: 12, right: 12 })
        .onChange((value: string) => {
          this.noteDraft = value;
        })

      Row({ space: 8 }) {
        if (this.noteOf(this.noteEditorId).length > 0) {
          Button('清除备注')
            .fontSize(12.5)
            .fontColor(this.c().textMuted)
            .height(38)
            .padding({ left: 16, right: 16 })
            .borderRadius(12)
            .backgroundColor(this.c().card)
            .border({ width: 1, color: this.c().borderStrong })
            .onClick(() => this.clearNote())
        }
        Blank()
        Button('取消')
          .fontSize(12.5)
          .fontColor(this.c().textMuted)
          .height(38)
          .padding({ left: 16, right: 16 })
          .borderRadius(12)
          .backgroundColor(this.c().card)
          .border({ width: 1, color: this.c().borderStrong })
          .onClick(() => {
            this.noteEditorId = -1;
            this.noteDraft = '';
          })
        this.GradientAction('保存', true, () => {
          this.saveNote();
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(14)
    .backgroundColor(this.c().dialog)
    .borderRadius(18)
    .border({ width: 1, color: this.c().border })
  }

  /** 本地导入卡片：和工作流卡片同列表，带来源标记与删除。 */
  @Builder
  LocalWorkflowCard(item: LocalWorkflowItem) {
    Column() {
      Row({ space: 8 }) {
        Column({ space: 6 }) {
          Text(item.name)
            .fontSize(13.5)
            .fontWeight(600)
            .fontColor(this.c().text)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Row({ space: 8 }) {
            Text('本地导入')
              .fontSize(9)
              .fontColor(this.c().accent)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor(this.c().accentSoft)
              .borderRadius(6)
            Text('仅存本机 · 不会同步到主机')
              .fontSize(9.5)
              .fontColor(this.c().textDim)
              .fontFamily('monospace')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text('删除')
          .fontSize(10.5)
          .fontColor(this.c().textDim)
          .padding({ left: 8, right: 2, top: 10, bottom: 10 })
          .onClick(() => {
            this.localDeletePath = item.path;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(this.c().card)
    .borderRadius(18)
    .border({ width: 1, color: this.c().accentBorder })
    .onClick(() => {
      this.openLocalWorkflowItem(item);
    })
  }

  @Builder
  LocalWorkflowSection() {
    if (this.localWorkflows.length > 0) {
      Column({ space: 9 }) {
        Text('本地导入')
          .fontSize(9.5)
          .fontColor(this.c().textDim)
          .fontFamily('monospace')
          .width('100%')
          .margin({ top: 2 })
        ForEach(this.localWorkflows, (item: LocalWorkflowItem) => {
          this.LocalWorkflowCard(item)
        }, (item: LocalWorkflowItem) => item.path)
      }
      .width('100%')
    }
  }

  @Builder
  WorkflowCatalog() {
    // 本地导入独立于服务器目录状态：目录加载/失败时也能看到。
    this.LocalWorkflowSection()
    // 与 Android WorkflowCatalogScreen 的 when(catalog) 一一对应：Idle / Loading / Failed / Ready。 
    if (this.catalog.state === 'loading') {
      // 骨架屏：和真实条目卡一样的形状，数据到达时整页不跳动；透明度呼吸代替转圈。
      Column({ space: 10 }) {
        ForEach([0, 1, 2, 3], (index: number) => {
          Column({ space: 8 }) {
            Row()
              .width(`${Math.round((0.62 - index * 0.07) * 100)}%`)
              .height(13)
              .borderRadius(6)
              .backgroundColor(this.c().cardStrong)
            Row()
              .width('34%')
              .height(10)
              .borderRadius(5)
              .backgroundColor(this.c().cardStrong)
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .padding(14)
          .backgroundColor(this.c().card)
          .borderRadius(18)
          .border({ width: 1, color: this.c().border })
          .opacity(this.skeletonPhase)
          .onAppear(() => this.startSkeletonPulse())
        }, (index: number) => `skeleton-${index}`)
      }
      .width('100%')
      .transition(TransitionEffect.OPACITY.animation({ duration: 260, curve: Curve.EaseOut }))
    } else if (this.catalog.state === 'failed') {
      Column() {
        Text(`读取失败：${this.catalogError()}`)
          .fontSize(12.5)
          .lineHeight(18)
          .fontColor(this.c().err)
          .width('100%')
        // 对应 Kotlin 的 GhostButton("重试", width = 96.dp)。 
        Button('重试')
          .fontSize(12.5)
          .fontColor(this.c().textMuted)
          .height(42)
          .width(96)
          .padding({ left: 16, right: 16 })
          .borderRadius(14)
          .backgroundColor(this.c().card)
          .border({ width: 1, color: this.c().borderStrong })
          .enabled(this.running)
          .opacity(this.running ? 1 : 0.45)
          .margin({ top: 10 })
          .scale(this.pressScaleOptions('catalog-retry'))
          .onTouch((event: TouchEvent) => this.onPressTouch(event, 'catalog-retry'))
          .onClick(() => {
            this.catalogRequested = true;
            this.bridge.refreshWorkflows();
          })
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding(14)
      .backgroundColor(this.c().card)
      .borderRadius(18)
      .border({ width: 1, color: this.c().border })
    } else if (this.catalog.state === 'ready' &&
      ((this.catalog.entries ?? []).length === 0 && this.localWorkflows.length === 0)) {
      Column() {
        Text('服务器 workflows 目录里没有 .json 工作流。')
          .fontSize(12.5)
          .fontColor(this.c().textMuted)
          .width('100%')
          .translate({ y: -3 * this.floatPhase })
          .opacity(0.82 + 0.18 * this.floatPhase)
          .onAppear(() => this.startGentleFloat())
        // 对应 Kotlin 的 GhostButton("刷新", width = 96.dp)。 
        Button('刷新')
          .fontSize(12.5)
          .fontColor(this.c().textMuted)
          .height(42)
          .width(96)
          .padding({ left: 16, right: 16 })
          .borderRadius(14)
          .backgroundColor(this.c().card)
          .border({ width: 1, color: this.c().borderStrong })
          .margin({ top: 10 })
          .scale(this.pressScaleOptions('catalog-refresh'))
          .onTouch((event: TouchEvent) => this.onPressTouch(event, 'catalog-refresh'))
          .onClick(() => {
            this.catalogRequested = true;
            this.bridge.refreshWorkflows();
          })
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding(14)
      .backgroundColor(this.c().card)
      .borderRadius(18)
      .border({ width: 1, color: this.c().border })
    } else if (this.catalog.state === 'ready') {
      Text(`本地 ${this.localWorkflows.length} 个 · 服务器 ${(this.catalog.entries ?? []).length} 个，点一个打开。`)
        .fontSize(10.5)
        .fontColor(this.c().textDim)
        .fontFamily('monospace')
        .width('100%')
        .transition(TransitionEffect.OPACITY.animation({ duration: 260, curve: Curve.EaseOut }))

      Scroll(this.catalogScroller) {
        Column({ space: 9 }) {
          if ((this.catalog.entries ?? []).length > 0) {
            Text('服务器')
              .fontSize(9.5)
              .fontColor(this.c().textDim)
              .fontFamily('monospace')
              .width('100%')
              .margin({ top: 2 })
          }
          ForEach(this.orderedCatalogEntries(), (entry: CatalogEntry) => {
            // 对应 Android EntryCard：置顶时左侧 3vp 强调色条 + accentBorder 描边。 
            Column() {
              Row({ space: 8 }) {
                Column({ space: 4 }) {
                  Row({ space: 8 }) {
                    Text(entry.name)
                      .fontSize(13.5)
                      .fontWeight(600)
                      .fontColor(this.c().text)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                    if (entry.size > 0) {
                      Text(entry.size < 1024
                        ? `${entry.size} B`
                        : (entry.size < 1024 * 1024
                          ? `${Math.floor(entry.size / 1024)} KB`
                          : `${Math.floor(entry.size / (1024 * 1024))} MB`))
                        .fontSize(9.5)
                        .fontColor(this.c().textDim)
                        .fontFamily('monospace')
                    }
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)

                  Row({ space: 8 }) {
                    Text(entry.path)
                      .fontSize(10)
                      .fontColor(this.c().textDim)
                      .fontFamily('monospace')
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                    if (this.isWorkflowPinned(entry.path)) {
                      Text('已置顶')
                        .fontSize(9.5)
                        .fontColor(this.c().accent)
                        .fontFamily('monospace')
                    }
                    // 对应 Kotlin 带描边的置顶切换文本；点它只切换置顶，不打开工作流。 
                    Text(this.isWorkflowPinned(entry.path) ? '取消置顶' : '置顶')
                      .fontSize(10)
                      .fontColor(this.c().textMuted)
                      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                      .borderRadius(7)
                      .border({ width: 1, color: this.c().borderStrong })
                      .onClick(() => {
                        this.toggleWorkflowPin(entry.path);
                      })
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                .padding({ left: 14, right: 14, top: 12, bottom: 12 })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .backgroundColor(this.c().card)
            .borderRadius(18)
            .border({
              width: { left: this.isWorkflowPinned(entry.path) ? 3 : 1, top: 1, right: 1, bottom: 1 },
              color: this.isWorkflowPinned(entry.path) ? this.c().accentBorder : this.c().border,
              radius: 18
            })
            .onClick(() => this.goPage(true, () => this.openWorkflow(entry.path, entry.name)))
          }, (entry: CatalogEntry) =>
            `${entry.path}:${this.isWorkflowPinned(entry.path)}:${entry.size}`)
        }
        .width('100%')
        .padding({ bottom: 16 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .transition(TransitionEffect.OPACITY.animation({ duration: 260, curve: Curve.EaseOut }))
    } else {
      // Idle（以及未知状态）：对应 Kotlin 的 HintCard。 
      Column() {
        Text(this.running ? '准备读取服务器工作流…' : '尚未连接 ComfyUI。')
          .fontSize(12.5)
          .fontColor(this.c().textMuted)
          .width('100%')
          .translate({ y: -3 * this.floatPhase })
          .opacity(0.82 + 0.18 * this.floatPhase)
          .onAppear(() => this.startGentleFloat())
      }
      .width('100%')
      .padding(14)
      .backgroundColor(this.c().card)
      .borderRadius(18)
      .border({ width: 1, color: this.c().border })
    }
  }

  @Builder
  WorkflowDetail() {
    Column() {
      // ---- 顶栏：返回 / 标题 + 元信息 / 刷新 + 任务，对应 Android SpectrumTopBar ----
      Row({ space: 2 }) {
        Text('返回')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .padding({ left: 7, right: 7, top: 7, bottom: 7 })
          .borderRadius(8)
          .onClick(() => this.goPage(false, () => this.closeWorkflow()))
        Column({ space: 2 }) {
          Text(this.view.name.length > 0 ? this.view.name : (this.workflow.name ?? this.selectedPath))
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(-0.2)
            .fontColor(this.c().text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(`${this.view.format} · ${this.view.nodes.length} 个节点 · ${this.pinnedIds.length} 个置顶`)
            .fontSize(9.5)
            .fontFamily('monospace')
            .letterSpacing(0.4)
            .fontColor(this.c().textDim)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Text('刷新')
          .fontSize(12)
          .fontColor(this.running ? this.c().textMuted : this.c().textDim)
          .padding({ left: 7, right: 7, top: 7, bottom: 7 })
          .borderRadius(8)
          .enabled(this.running)
          .onClick(() => {
            this.summaryKey = '';
            this.refreshView();
          })
        Text('任务')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .padding({ left: 7, right: 7, top: 7, bottom: 7 })
          .borderRadius(8)
          .onClick(() => {
            this.openTasks();
          })
      }
      .width('100%')
      .padding({ left: 4, right: 4 })
      .constraintSize({ minHeight: 46 })
      .alignItems(VerticalAlign.Center)

      // ---- 服务器性能条：对应 Android 详情页标题下方的 ServerStatsStrip ----
      this.ServerStatsStrip()

      // ---- 读取状态：对应 Android LoadingBody / ErrorBody 的内联提示 ----
      if (this.workflow.loadingPath !== null) {
        this.InlineNote(`正在读取 ${this.workflow.loadingPath}`)
      }
      if (this.workflow.error !== null && this.workflow.error.length > 0 &&
        !this.isErrorDismissed(this.workflowScopeId('load'), `读取失败：${this.workflow.error}`)) {
        Row({ space: 8 }) {
          Text(`读取失败：${this.workflow.error}`)
            .fontSize(11)
            .lineHeight(16)
            .fontColor(this.c().err)
            .layoutWeight(1)
          this.DismissButton(() => {
            if (this.workflow.error !== null) {
              this.dismissError(this.workflowScopeId('load'), `读取失败：${this.workflow.error}`);
            }
          })
        }
        .width('100%')
        .padding({ left: 4, right: 4 })
        .alignItems(VerticalAlign.Top)
      }
      if (this.viewError.length > 0 && !this.isErrorDismissed(this.workflowScopeId('view'), this.viewError)) {
        Row({ space: 8 }) {
          Text(this.viewError)
            .fontSize(11)
            .lineHeight(16)
            .fontColor(this.c().err)
            .layoutWeight(1)
          this.DismissButton(() => this.dismissError(this.workflowScopeId('view'), this.viewError))
        }
        .width('100%')
        .padding({ left: 4, right: 4 })
        .alignItems(VerticalAlign.Top)
      }
      if (this.viewLoading) {
        this.InlineNote('正在准备字段视图…')
      }

      // ---- 图选择器：每个父图一个药丸，点药丸切换是否纳入提交；
      //      有子图的药丸右侧分出一个 ▾，展开子图勾选面板。与 Android GraphSelector 一致。 ----
      Scroll() {
        Row({ space: 6 }) {
          if (this.parentGraphs().length > 0) {
            ForEach(this.parentGraphs(), (graph: WorkflowGraphView) => {
              this.GraphChip(graph)
            }, (graph: WorkflowGraphView) => `${graph.id}`)
          } else if (this.definitionsPending()) {
            // 定义还没到齐时图列表一定是空的，不能显示成“没有可切换的节点图”。
            Text('正在识别节点图…')
              .fontSize(11)
              .fontColor(this.c().textDim)
              .padding({ left: 13, right: 13, top: 7, bottom: 7 })
              .borderRadius(999)
              .backgroundColor(this.c().card)
              .border({ width: 1, color: this.c().border })
          } else {
            Text('没有可切换的节点图')
              .fontSize(11)
              .fontColor(this.c().textDim)
              .padding({ left: 13, right: 13, top: 7, bottom: 7 })
              .borderRadius(999)
              .backgroundColor(this.c().card)
              .border({ width: 1, color: this.c().border })
          }
        }
        .padding({ left: 4, right: 4, top: 2 })
        .constraintSize({ minHeight: 34 })
        .alignItems(VerticalAlign.Center)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .constraintSize({ minHeight: 34 })
      // ---- 输入 / 预览 分段 tabs，对应 Android SpectrumTabs ----
      this.SegmentedTabs()

      if (this.workflow.updateAvailable === true && this.workflow.updateDismissed === true) {
        Row({ space: 8 }) {
          Text('主机工作流已更新')
            .fontSize(10.5)
            .fontColor(this.c().warn)
            .layoutWeight(1)
          Text('刷新')
            .fontSize(10.5)
            .fontColor(this.c().accent)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .onClick(() => this.bridge.acceptWorkflowUpdate())
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 7, bottom: 7 })
        .backgroundColor(this.c().warnSoft)
        .borderRadius(10)
        .alignItems(VerticalAlign.Center)
      }

      // ---- 待加载 / 缺失 / 提交问题 ----
      if (this.view.pendingNodeClasses.length > 0) {
        this.InlineNote(`正在加载节点定义：还差 ${this.view.pendingNodeClasses.length} 个类`)
      }
      if (this.view.pendingNodeClasses.length > 0 || this.view.missingNodeClasses.length > 0) {
        Row({ space: 8 }) {
          Text('节点定义未加载完成')
            .fontSize(10.5)
            .fontColor(this.c().textDim)
            .layoutWeight(1)
          Text(this.nodeDefsRetrying ? '重试中…' : '重试')
            .fontSize(10.5)
            .fontColor(this.nodeDefsRetrying ? this.c().textDim : this.c().accent)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .onClick(() => {
              if (this.nodeDefsRetrying) {
                return;
              }
              this.nodeDefsRetrying = true;
              promptAction.showToast({ message: '正在重新加载节点定义…', duration: 1200 });
              this.bridge.retryNodeDefinitions();
              this.refreshView();
              setTimeout(() => {
                this.nodeDefsRetrying = false;
              }, 1500);
            })
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 2, bottom: 2 })
        .alignItems(VerticalAlign.Center)
      }
      if (this.uploadingField.length > 0) {
        this.InlineNote('正在上传文件…')
      }

      if (this.view.problems.length > 0 &&
        !this.isErrorDismissed(this.workflowScopeId('build'), this.buildErrorText())) {
        Column() {
          Column() {
            Row({ space: 8 }) {
              Text('构建失败')
                .fontSize(10)
                .fontFamily('monospace')
                .letterSpacing(0.6)
                .fontColor(this.c().err)
                .layoutWeight(1)
              this.DismissButton(() => this.dismissError(this.workflowScopeId('build'), this.buildErrorText()))
            }
            .width('100%')
            .padding({ left: 11, right: 5, top: 6, bottom: 2 })
            .alignItems(VerticalAlign.Center)

            Column({ space: 2 }) {
              ForEach(this.view.problems, (problem: BuildProblemView) => {
                Text(problem.display)
                  .fontSize(11)
                  .lineHeight(16)
                  .fontColor(this.c().err)
              }, (problem: BuildProblemView) => `${problem.nodeId}:${problem.message}`)
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
            .padding({ left: 11, right: 11, bottom: 11 })
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .backgroundColor(this.c().card)
          .borderRadius(16)
          .border({ width: 1, color: this.c().border })
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 2, bottom: 2 })
      }


      // 节点备注面板（Android 是 SpectrumDialog，这里作为内容面板嵌在详情里）。 
      if (this.noteEditorId >= 0) {
        this.NoteEditor()
      }

      // ---- 内容：节点列表 / 预览 ----
      // 内容与底栏放在同一个 Stack 里：胶囊浮在列表之上，列表能从玻璃后面透出来。
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {
      if (this.detailTab === 0) {
        Scroll(this.scroller) {
          Column({ space: 9 }) {
            if (!this.definitionsPending() && this.view.ok && this.view.nodes.length === 0) {
              Text('这是 API 格式工作流，没有网页字段可编辑；可以直接提交。')
                .fontSize(12.5)
                .fontColor(this.c().textMuted)
                .width('100%')
            }
            if (this.definitionsPending()) {
              // 定义没到齐时每行都会被标成“缺少定义”，图名也会退化成“其他节点”；
              // 先显示加载提示，等共享层给出完整视图后再一次性渲染。 
              this.InlineNote('正在加载节点定义，字段和节点图稍后显示…')
            } else {
              // missing/fields/节点图归属都会在节点定义落地后变化；键里必须带上这些， 
              // 否则 ForEach 会复用旧组件，界面一直停在“服务端没有该节点的定义”。 
              ForEach(this.visibleNodes(), (node: WorkflowNodeView, index: number) => {
                if (this.isPinnedBlockStart(index)) {
                  this.PinnedHeader()
                }
                if (this.isSectionStart(index)) {
                  this.SectionHeader(node)
                }
                if (this.isSubgraphStart(index)) {
                  this.SubgraphHeader(node)
                }
                // 折叠后只保留分区头，节点卡片全部收起。
                if ((node.subgraph ?? '').length === 0 ||
                  this.collapsedSubgraphs.indexOf(node.subgraph ?? '') < 0) {
                  this.NodeCard(node)
                }
              }, (node: WorkflowNodeView) =>
                `${node.id}:${this.graphKeyOfNode(node)}:${node.missing}:${node.fields.length}:` +
                  `${node.pinned}:${node.reachable}:${node.needsInput}:${node.enabled}:${node.bypassed}:` +
                  `${node.subgraph ?? ''}:${this.hiddenIds.indexOf(node.id)}:${this.directorKey(node)}`)
              if (this.hiddenIds.length > 0) {
                this.HiddenHeader()
                if (this.hiddenExpanded) {
                  ForEach(this.hiddenNodes(), (node: WorkflowNodeView) => {
                    this.NodeCard(node)
                  }, (node: WorkflowNodeView) =>
                    `hidden-${node.id}:${node.fields.length}:${node.enabled}:${node.bypassed}`)
                }
              }
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 4, right: 4, top: 6, bottom: 84 })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      } else if (this.detailTab === 1) {
        Scroll() {
          Column({ space: 10 }) {
            this.DetailPreview()
          }
          .width('100%')
          .padding({ left: 4, right: 4, top: 6, bottom: 84 })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      } else {
        this.WaterfallPane()
      }

        }
        .width('100%')
        .height('100%')

        // ---- 底部提交条：悬浮玻璃胶囊，浮在列表之上 ----
        Row() {
        Column({ space: 8 }) {
          if (this.submitNotice.length > 0 &&
            !this.isErrorDismissed(this.workflowScopeId('submit'), this.submitNotice)) {
            Row({ space: 8 }) {
              Text(this.submitNotice)
                .fontSize(10.5)
                .lineHeight(15)
                .fontColor(this.submitNotice.startsWith('已提交') ? this.c().ok : this.c().err)
                .layoutWeight(1)
              this.DismissButton(() => this.dismissError(this.workflowScopeId('submit'), this.submitNotice))
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          }
          if (!this.view.canSubmit) {
            Text(this.blockReason())
              .fontSize(10.5)
              .lineHeight(15)
              .fontColor(this.c().err)
              .width('100%')
          }
          Row({ space: 10 }) {
            this.GraphIconButton()
            Button('全部节点')
              .fontSize(12.5)
              .fontColor(this.c().textMuted)
              .height(36)
              .padding({ left: 16, right: 16 })
              .borderRadius(14)
              .backgroundColor(this.c().card)
              .border({ width: 1, color: this.c().borderStrong })
              .scale(this.pressScaleOptions('all-nodes'))
              .onTouch((event: TouchEvent) => this.onPressTouch(event, 'all-nodes'))
              .onClick(() => {
                this.allNodesOpen = true;
              })
            Blank()
            Text(`${this.reachableNodeCount()} 个会提交`)
              .fontSize(9.5)
              .fontFamily('monospace')
              .fontColor(this.c().textDim)
              .textAlign(TextAlign.End)
            Button(this.submitFlash ? '已提交 ✓' : (this.submitting ? '提交中…' : '提交任务'))
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.c().accentInk)
              .height(38)
              .padding({ left: 16, right: 16 })
              .borderRadius(12)
              .backgroundColor(Color.Transparent)
              .linearGradient({ angle: 120, colors: Spectrum.gradientColors(this.c()) })
              .enabled(this.running && !this.submitting && this.view.canSubmit)
              .opacity(this.running && !this.submitting && this.view.canSubmit ? 1 : 0.42)
              .scale(this.pressScaleOptions('submit'))
              .onTouch((event: TouchEvent) => this.onPressTouch(event, 'submit'))
              .onClick(() => this.submitWorkflow())
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 7, bottom: 7 })
        .borderRadius(22)
        // 真·毛玻璃：backdropBlur 直接模糊组件背后的内容（官方「高效使用模糊」推荐做法），
        // 再叠一层低不透明度底色与高光边框；backgroundBlurStyle 的系统材质会带灰调。
        .backgroundColor(this.c().isDark ? 'rgba(28,30,40,0.34)' : 'rgba(255,255,255,0.38)')
        .backdropBlur(32)
        .border({ width: 1, color: this.c().isDark ? 'rgba(255,255,255,0.16)' : 'rgba(255,255,255,0.72)' })
        .shadow({ radius: 16, color: this.c().isDark ? 'rgba(0,0,0,0.32)' : 'rgba(31,41,55,0.14)', offsetX: 0, offsetY: 5 })
      }
      .width('100%')
      .padding({ left: 14, right: 14, bottom: px2vp(this.navBarPx) })
      }
      .layoutWeight(1)
      .width('100%')
      // 内容与胶囊一起向下溢出 MainPanel 的底部安全区，列表就能铺到屏幕最底。
      .margin({ bottom: -(14 + px2vp(this.navBarPx)) })
    }
    .width('100%')
    .height('100%')
  }

  private graphIconCtx: CanvasRenderingContext2D =
    new CanvasRenderingContext2D(new RenderingContextSettings(true));

  /** 底栏最左侧的节点图入口：3 个圆点 + 连线的示意图标。 */
  @Builder
  GraphIconButton() {
    Button({ type: ButtonType.Circle }) {
      Canvas(this.graphIconCtx)
        .width(22)
        .height(22)
        .onReady(() => {
          const ctx = this.graphIconCtx;
          ctx.clearRect(0, 0, 22, 22);
          ctx.strokeStyle = this.c().accent;
          ctx.fillStyle = this.c().accent;
          ctx.lineWidth = 1.6;
          ctx.beginPath();
          ctx.moveTo(6, 6);
          ctx.lineTo(16, 16);
          ctx.moveTo(16, 6);
          ctx.lineTo(6, 16);
          ctx.stroke();
          [[6, 6], [16, 6], [11, 17]].forEach((point: number[]) => {
            ctx.beginPath();
            ctx.arc(point[0], point[1], 2.6, 0, Math.PI * 2);
            ctx.fill();
          });
        });
    }
    .width(36)
    .height(36)
    .backgroundColor(this.c().card)
    .border({ width: 1, color: this.c().borderStrong })
    .scale(this.pressScaleOptions('graph'))
    .onTouch((event: TouchEvent) => this.onPressTouch(event, 'graph'))
    .onClick(() => {
      this.refreshView(false);
      this.graphOpen = true;
    });
  }

  // ---- 瀑布流：会话内连续出图，不写任务历史 ----

  private waterfallTasks(): BridgeTask[] {
    return this.tasks
      .filter((task: BridgeTask) => waterfallSourcePath(task.workflowPath) === this.selectedPath)
      .sort((left: BridgeTask, right: BridgeTask) => left.createdAtMs - right.createdAtMs);
  }

  private waterfallTaskActive(task: BridgeTask): boolean {
    return task.state === 'Submitting' || task.state === 'Queued' || task.state === 'Running';
  }

  private waterfallShownTasks(): BridgeTask[] {
    return this.waterfallTasks().filter((task: BridgeTask) => {
      if (task.state === 'Failed' || task.state === 'Cancelled' || task.state === 'Unknown') {
        return false;
      }
      if (task.state === 'Completed' && task.updatedAtMs <= this.waterfallClearedAt) {
        return false;
      }
      return true;
    });
  }

  private waterfallImageUrl(task: BridgeTask): string {
    for (let i = 0; i < task.outputRefs.length; i++) {
      const output: BridgeOutput = task.outputRefs[i];
      if (output.image && this.artifactUrl(output).length > 0) {
        return this.artifactUrl(output);
      }
    }
    return '';
  }

  private waterfallActiveCount(): number {
    return this.waterfallTasks().filter((task: BridgeTask) => this.waterfallTaskActive(task)).length;
  }

  private waterfallRunningCount(): number {
    return this.waterfallActiveCount() > 0
      ? this.waterfallTasks().filter((task: BridgeTask) =>
        task.state === 'Running' || task.state === 'Submitting').length
      : 0;
  }

  private waterfallQueuedCount(): number {
    return this.waterfallTasks().filter((task: BridgeTask) => task.state === 'Queued').length;
  }

  private waterfallBatchLabel(): string {
    if (this.waterfallTarget > 0) {
      return `本次 ${Math.max(0, this.waterfallTarget - this.waterfallRemaining)}/${this.waterfallTarget}`;
    }
    return '不限张数';
  }

  private waterfallDoneCount(): number {
    return this.waterfallShownTasks().filter((task: BridgeTask) =>
      !this.waterfallTaskActive(task) && this.waterfallImageUrl(task).length > 0).length;
  }

  private waterfallElapsed(task: BridgeTask): string {
    const end: number = this.waterfallTaskActive(task) ? Date.now() : task.updatedAtMs;
    const seconds: number = Math.max(0, Math.floor((end - task.createdAtMs) / 1000));
    const minutes: number = Math.floor(seconds / 60);
    return minutes > 0 ? `${minutes}:${seconds % 60 < 10 ? '0' : ''}${seconds % 60}` : `${seconds}s`;
  }

  private waterfallStateLabel(task: BridgeTask): string {
    if (task.state === 'Submitting') {
      return '提交中';
    }
    if (task.state === 'Queued') {
      return '排队';
    }
    if (task.state === 'Running') {
      return '采样中';
    }
    return '进行中';
  }

  private waterfallDeterministicSeed(): boolean {
    for (let i = 0; i < this.view.nodes.length; i++) {
      const node = this.view.nodes[i];
      if (!node.reachable || !node.enabled) {
        continue;
      }
      for (let j = 0; j < node.fields.length; j++) {
        const field = node.fields[j];
        if (this.isSeedField(field) && !field.linked &&
          !this.seedPrefs.isEvery(this.selectedPath, node.id)) {
          return true;
        }
      }
    }
    return false;
  }

  private hasActiveGenerationTask(): boolean {
    return this.tasks.some((task: BridgeTask) =>
      task.state === 'Submitting' || task.state === 'Running' || task.state === 'Queued');
  }

  private newWaterfallBatchId(): string {
    return `w${Date.now().toString(36)}${Math.floor(Math.random() * 1296).toString(36)}`;
  }

  /**
   * 统一后台保活：单次任务、瀑布流的运行/排队任务，以及启用中的瀑布流自动提交，
   * 共用同一个 DATA_TRANSFER 长时任务。必须在前台发起申请。
   */
  private syncBackgroundKeepAlive(): void {
    const wanted = this.running && (this.waterfallAuto || this.hasActiveGenerationTask());
    if (wanted) {
      if (!this.pageVisible && !this.notifier.isContinuousTaskActive()) {
        return;
      }
      this.notifier.ensureContinuousTask().then((ok: boolean) => {
        if (!ok && !this.pageVisible && this.waterfallAuto && !this.notifier.isContinuousTaskActive()) {
          // 系统拒绝长时任务时退回“后台暂停、前台恢复”的兜底行为。
          this.waterfallResumeOnShow = true;
          this.stopWaterfallAuto();
        }
      }).catch(() => {});
    } else {
      this.notifier.stopContinuousTask().catch(() => {});
    }
  }

  private startWaterfallAuto(): void {
    if (!this.running) {
      this.waterfallError = '请先连接 ComfyUI';
      return;
    }
    if (this.waterfallTarget > 0 && this.waterfallRemaining <= 0) {
      this.waterfallRemaining = this.waterfallTarget;
    }
    if (this.waterfallBatchId.length === 0 ||
      (this.waterfallTarget > 0 && this.waterfallRemaining === this.waterfallTarget)) {
      this.waterfallBatchId = this.newWaterfallBatchId();
    }
    this.waterfallError = '';
    const shown = this.waterfallShownTasks();
    if (shown.length > 0) {
      // 明确点「开始」时回到最新卡片：历史任务较多或当前停在顶部时，
      // onScrollIndex 可能还没来得及把 lastVisible 更新到尾部。
      this.waterfallScroller.scrollToIndex(shown.length - 1, true, ScrollAlign.END);
      this.waterfallLastVisible = shown.length - 1;
    } else {
      this.waterfallLastVisible = 0;
    }
    this.waterfallAuto = true;
    this.syncBackgroundKeepAlive();
    if (this.waterfallTimer !== -1) {
      return;
    }
    this.waterfallTimer = setInterval(() => this.tickWaterfallAuto(), 1200);
    this.tickWaterfallAuto();
  }

  private stopWaterfallAuto(): void {
    this.waterfallAuto = false;
    if (this.waterfallTimer !== -1) {
      clearInterval(this.waterfallTimer);
      this.waterfallTimer = -1;
    }
    this.syncBackgroundKeepAlive();
  }

  private tickWaterfallAuto(): void {
    if (!this.waterfallAuto || !this.running || this.detailTab !== 2 || this.selectedPath.length === 0) {
      return;
    }
    if (this.waterfallActiveCount() >= 3) {
      return;
    }
    if (this.waterfallTarget > 0 && this.waterfallRemaining <= 0) {
      this.stopWaterfallAuto();
      return;
    }
    // onScrollIndex 返回的是当前 WaterFlow 里可见任务的索引；清空图后
    // 历史任务仍留在 waterfallTasks() 中，不能拿全部历史数量来算尾部距离。
    const total: number = this.waterfallShownTasks().length;
    if (total - 1 - this.waterfallLastVisible > 10) {
      return;
    }
    const now: number = Date.now();
    if (now - this.waterfallLastSubmitAt < 1400) {
      return;
    }
    this.waterfallLastSubmitAt = now;
    if (this.waterfallBatchId.length === 0) {
      this.waterfallBatchId = this.newWaterfallBatchId();
    }
    const message: string = this.submitWaterfall();
    if (message.length > 0) {
      this.waterfallError = message;
      this.stopWaterfallAuto();
      return;
    }
    if (this.waterfallTarget > 0) {
      this.waterfallRemaining = Math.max(0, this.waterfallRemaining - 1);
      if (this.waterfallRemaining <= 0) {
        this.stopWaterfallAuto();
      }
    }
    // 这次是在尾部提交的，新卡片会追加到末尾；同步推进尾部索引，
    // 避免长批次在滚动事件迟到时误判为“离开尾部”。
    this.waterfallLastVisible = Math.max(this.waterfallLastVisible, total);
  }

  private submitWaterfall(): string {
    if (!this.running) {
      return '请先连接 ComfyUI';
    }
    this.prepareSeeds();
    try {
      const runToken = `${Date.now().toString(36)}${(this.submitNonce++).toString(36)}`;
      const response = JSON.parse(this.bridge.workflow(this.requestJson('prompt', runToken))) as PromptResponse;
      if (!response.ok || response.prompt === null) {
        const problems = response.problems !== undefined ? response.problems : [];
        const lines = problems.map((problem: BuildProblemView) => problem.display);
        return lines.length > 0 ? lines.join('\n') : (response.message ?? '不能提交');
      }
      this.bridge.submit(
        JSON.stringify(response.prompt),
        this.view.name,
        waterfallPathOf(this.selectedPath, this.waterfallBatchId),
      );
      return '';
    } catch (err) {
      return `提交失败：${(err as Error).message}`;
    }
  }

  private cancelWaterfallQueue(): void {
    this.waterfallTasks()
      .filter((task: BridgeTask) => this.waterfallTaskActive(task) &&
        task.promptId !== null && task.promptId.length > 0)
      .forEach((task: BridgeTask) => {
        if (task.promptId !== null) {
          this.bridge.cancelTask(task.promptId);
        }
      });
  }

  @Builder
  WaterfallImage(url: string) {
    Image(url)
      .width('100%')
      .aspectRatio(this.waterfallRatios[url] !== undefined ? this.waterfallRatios[url] : 0.75)
      .objectFit(ImageFit.Cover)
      .backgroundColor(this.c().cardStrong)
      .onComplete((event?: ImageLoadResult) => {
        if (event !== undefined && event.width > 0 && event.height > 0) {
          const next: Record<string, number> = {};
          Object.keys(this.waterfallRatios).forEach((key: string) => {
            next[key] = this.waterfallRatios[key];
          });
          next[url] = event.width / event.height;
          this.waterfallRatios = next;
        }
      })
  }

  @Builder
  WaterfallPendingCard(task: BridgeTask, index: number) {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.waterfallPreviewFor(task) !== null) {
          Image(this.waterfallPreviewFor(task) as image.PixelMap)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
        } else if (this.livePreviewFailed && this.waterfallPreviewMatches(task)) {
          Text('采样预览加载失败')
            .fontSize(9.5)
            .fontColor(this.c().warn)
        } else {
          Text(task.state === 'Queued' ? '等待执行' : '等待采样画面…')
            .fontSize(9.5)
            .fontColor(this.c().textDim)
        }
      }
      .width('100%')
      .height(110)
      .borderRadius(10)
      .backgroundColor(this.c().cardStrong)
      .clip(true)
      Row() {
        Text(`#${index + 1}`)
          .fontSize(10)
          .fontFamily('monospace')
          .fontColor(this.c().textDim)
        Blank()
        Text(this.waterfallStateLabel(task))
          .fontSize(9.5)
          .fontColor(this.c().accent)
      }
      .width('100%')
      Text(task.progressMax > 0 ? `${task.percent}%` : (task.nodeDone > 0 ? `已完成 ${task.nodeDone} 个节点` : '等待首步'))
        .fontSize(11)
        .fontFamily('monospace')
        .fontColor(this.c().textMuted)
      Row() {
        Row()
          .layoutWeight(this.progressWeight(task.percent / 100))
          .height(3)
          .linearGradient({ angle: 90, colors: Spectrum.gradientColors(this.c()) })
        Row()
          .layoutWeight(1000 - this.progressWeight(task.percent / 100))
          .height(3)
      }
      .width('100%')
      .height(3)
      .borderRadius(2)
      .backgroundColor(this.c().cardStrong)
      .clip(true)
      .animation({ duration: 300, curve: Curve.EaseOut })
      Text(this.waterfallElapsed(task))
        .fontSize(9.5)
        .fontFamily('monospace')
        .fontColor(this.c().textDim)
    }
    .width('100%')
    .constraintSize({ minHeight: 132 })
    .padding(10)
    .backgroundColor(this.c().card)
    .borderRadius(14)
    .border({ width: 1, color: this.c().border })
    .opacity(0.72)
  }

  @Builder
  WaterfallResultCard(task: BridgeTask, index: number) {
    Column() {
      if (this.waterfallImageUrl(task).length > 0) {
        this.WaterfallImage(this.waterfallImageUrl(task))
      } else {
        Text('这次没有图像输出')
          .fontSize(10.5)
          .fontColor(this.c().textDim)
          .padding(16)
          .height(96)
      }
      Row() {
        Text(`#${index + 1}`)
          .fontSize(9.5)
          .fontFamily('monospace')
          .fontColor(this.c().textDim)
        Blank()
        Text(this.waterfallElapsed(task))
          .fontSize(9.5)
          .fontFamily('monospace')
          .fontColor(this.c().textDim)
      }
      .width('100%')
      .padding({ left: 9, right: 9, top: 6, bottom: 6 })
    }
    .width('100%')
    .backgroundColor(this.c().card)
    .borderRadius(14)
    .border({ width: 1, color: this.c().border })
    .clip(true)
    .onClick(() => this.openArtifacts(task))
  }

  @Builder
  WaterfallPane() {
    Column({ space: 8 }) {
      Column({ space: 10 }) {
        Row({ space: 10 }) {
          Column({ space: 4 }) {
            Row({ space: 7 }) {
              Text('本次产出')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.c().text)
              Text(this.waterfallAuto ? '自动提交中' : '已停止')
                .fontSize(9.5)
                .fontColor(this.waterfallAuto ? this.c().ok : this.c().textDim)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .backgroundColor(this.waterfallAuto ? this.c().okSoft : this.c().cardStrong)
                .borderRadius(999)
            }
            .alignItems(VerticalAlign.Center)
            Text(`已出 ${this.waterfallDoneCount()} 张 · ${this.waterfallBatchLabel()} · 运行 ${this.waterfallRunningCount()} · 排队 ${this.waterfallQueuedCount()}`)
              .fontSize(10)
              .fontFamily('monospace')
              .fontColor(this.c().textDim)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          if (this.waterfallAuto) {
            this.GhostAction('停止', true, () => this.stopWaterfallAuto(), 'waterfall-auto')
          } else {
            this.GradientAction('开始', true, () => this.startWaterfallAuto(), 'waterfall-auto')
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 6 }) {
          Text('生成张数')
            .fontSize(10.5)
            .fontColor(this.c().textMuted)
          Blank()
          ForEach([10, 20, 50, 100, 0], (value: number) => {
            Text(value === 0 ? '不限' : `${value}`)
              .fontSize(10)
              .fontColor(this.waterfallTarget === value ? this.c().accentInk : this.c().textMuted)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .backgroundColor(this.waterfallTarget === value ? this.c().accentSoft : this.c().card)
              .borderRadius(999)
              .border({
                width: 1,
                color: this.waterfallTarget === value ? this.c().accentBorder : this.c().border,
              })
              .onClick(() => {
                if (!this.waterfallAuto) {
                  if (value !== this.waterfallTarget) {
                    this.waterfallBatchId = '';
                  }
                  this.waterfallTarget = value;
                  this.waterfallRemaining = value;
                  this.waterfallError = '';
                }
              })
          }, (value: number) => `${value}`)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 6 }) {
          this.GhostAction('清空图', this.waterfallShownTasks().some((task: BridgeTask) => !this.waterfallTaskActive(task)), () => {
            this.waterfallClearedAt = Date.now();
            this.waterfallLastVisible = 0;
            this.waterfallBatchId = '';
          }, 'waterfall-clear')
          this.GhostAction('取消排队', this.waterfallActiveCount() > 0, () => this.cancelWaterfallQueue(), 'waterfall-cancel')
        }
        .width('100%')

        if (this.waterfallError.length > 0) {
          Text(this.waterfallError)
            .fontSize(10.5)
            .fontColor(this.c().err)
            .width('100%')
        }
        if (this.waterfallDeterministicSeed()) {
          Text('种子已设成「固定」，连跑可能出重复图；请把种子改回「每次随机」')
            .fontSize(10)
            .fontColor(this.c().warn)
            .width('100%')
        }
      }
      .width('100%')
      .padding(14)
      .backgroundColor(this.c().card)
      .borderRadius(18)
      .border({ width: 1, color: this.c().border })

      if (this.waterfallShownTasks().length === 0) {
        Column({ space: 6 }) {
          Text(this.waterfallClearedAt > 0 ? '已清空本次结果' : '还没有提交')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.c().text)
          Text('点「开始」后自动保持最多 3 个未完成的任务。\n滑到上方会暂停补提交，回到末尾继续。')
            .fontSize(10.5)
            .lineHeight(16)
            .fontColor(this.c().textDim)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .padding(20)
        .backgroundColor(this.c().card)
        .borderRadius(18)
        .border({ width: 1, color: this.c().border })
        .alignItems(HorizontalAlign.Center)
      } else {
        WaterFlow({ scroller: this.waterfallScroller }) {
          // ArkUI ForEach 只有在 key 变化时才用新数据重建条目；任务快照里的
          // state / percent / outputRefs 都是渲染输入，必须进入 key，否则
          // 排队→运行→完成的卡片会停留在首次创建时的旧状态。
          ForEach(this.waterfallShownTasks(), (task: BridgeTask, index: number) => {
            FlowItem() {
              if (this.waterfallTaskActive(task)) {
                this.WaterfallPendingCard(task, index)
              } else {
                this.WaterfallResultCard(task, index)
              }
            }
            .width('100%')
          }, (task: BridgeTask, index: number) =>
            `${task.id}:${task.state}:${task.percent}:${task.outputRefs.length}:${index}`)
        }
        .columnsTemplate('1fr 1fr')
        .columnsGap(8)
        .rowsGap(8)
        .layoutWeight(1)
        .width('100%')
        .onScrollIndex((first: number, last: number) => {
          this.waterfallLastVisible = last;
        })
      }
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 14, right: 14, top: 8, bottom: 84 })
    .alignItems(HorizontalAlign.Start)
  }

  /** 输入 / 预览 / 瀑布流 分段控件，对应 Android SpectrumTabs。 */
  @Builder
  SegmentedTabs() {
    Column() {
      Column() {
        Stack({ alignContent: Alignment.TopStart }) {
          // 一块共享底板跟着选中项滑动，而不是每个页签自己换底色。
          Row()
            .width(this.tabIndicatorWidth)
            .height(36)
            .borderRadius(11)
            .backgroundColor(this.c().cardStrong)
            .translate({ x: this.tabIndicatorOffset() })
          Row({ space: 3 }) {
            Row() {
              Text(`输入 (${this.fieldCount()})`)
                .fontSize(12.5)
                .fontWeight(this.detailTab === 0 ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.detailTab === 0 ? this.c().text : this.c().textMuted)
                .maxLines(1)
            }
            .layoutWeight(1)
            .height(36)
            .justifyContent(FlexAlign.Center)
            .scale(this.pressScaleOptions('tab-input', 0.94))
            .onTouch((event: TouchEvent) => this.onPressTouch(event, 'tab-input'))
            .onClick(() => {
              animateTo({ duration: 220, curve: Curve.Friction }, () => {
                this.detailTab = 0;
              });
            })
            Row() {
              Text('预览')
                .fontSize(12.5)
                .fontWeight(this.detailTab === 1 ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.detailTab === 1 ? this.c().text : this.c().textMuted)
                .maxLines(1)
            }
            .layoutWeight(1)
            .height(36)
            .justifyContent(FlexAlign.Center)
            .scale(this.pressScaleOptions('tab-preview', 0.94))
            .onTouch((event: TouchEvent) => this.onPressTouch(event, 'tab-preview'))
            .onClick(() => {
              animateTo({ duration: 220, curve: Curve.Friction }, () => {
                this.detailTab = 1;
              });
            })
            Row() {
              Text('瀑布流')
                .fontSize(12.5)
                .fontWeight(this.detailTab === 2 ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.detailTab === 2 ? this.c().text : this.c().textMuted)
                .maxLines(1)
            }
            .layoutWeight(1)
            .height(36)
            .justifyContent(FlexAlign.Center)
            .scale(this.pressScaleOptions('tab-waterfall', 0.94))
            .onTouch((event: TouchEvent) => this.onPressTouch(event, 'tab-waterfall'))
            .onClick(() => {
              animateTo({ duration: 220, curve: Curve.Friction }, () => {
                this.detailTab = 2;
              });
            })
          }
          .width('100%')
        }
        .width('100%')
        .height(36)
        .onAreaChange((oldValue: Area, newValue: Area) => {
          const width: number = newValue.width as number;
          if (!Number.isFinite(width) || width <= 0 || Math.abs(width - this.tabTrackWidth) <= 0.5) {
            return;
          }
          if (this.tabTrackWidth <= 0) {
            this.tabTrackWidth = width;
            this.tabIndicatorWidth = Math.max(0, (width - 6) / 3);
          } else {
            animateTo({ duration: 220, curve: Curve.Friction }, () => {
              this.tabTrackWidth = width;
              this.tabIndicatorWidth = Math.max(0, (width - 6) / 3);
            });
          }
        })
      }
      .width('100%')
      .padding(3)
      .borderRadius(14)
      .backgroundColor(this.c().card)
      .border({ width: 1, color: this.c().border })
      .clip(true)
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 6, bottom: 2 })
  }

  /** 带转圈的内联提示，对应 Android InlineNote。 */
  @Builder
  InlineNote(text: string) {
    Row({ space: 8 }) {
      LoadingProgress()
        .width(13)
        .height(13)
        .color(this.c().accent)
      Text(text)
        .fontSize(10.5)
        .fontColor(this.c().textDim)
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 4, bottom: 2 })
    .alignItems(VerticalAlign.Center)
  }

  /** 错误块右上角的小 ✕：只隐藏这一条提示，不改变错误来源。 */
  @Builder
  DismissButton(action: () => void) {
    Text('✕')
      .fontSize(11)
      .fontColor(this.c().textDim)
      .padding({ left: 7, right: 7, top: 4, bottom: 4 })
      .borderRadius(8)
      .backgroundColor(this.c().card)
      .border({ width: 1, color: this.c().border })
      .onClick(() => action())
  }

  /** 置顶且会参与排序的节点：优先展示在列表最前。 */
  @Builder
  PinnedHeader() {
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        Text('置顶节点')
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.c().textMuted)
        Text(`${this.pinnedVisibleNodes().length} 个节点 · ${this.pinnedSubmitCount()} 个会提交 · 始终排在最前`)
          .fontSize(9)
          .fontFamily('monospace')
          .fontColor(this.c().textDim)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 2, right: 2, top: 8, bottom: 2 })
    .alignItems(VerticalAlign.Center)
    .onAreaChange((oldValue: Area, newValue: Area) => {
      this.pinnedHeaderHeight = Number(newValue.height);
    })
  }

  /** 已隐藏节点分区标题：扁平样式，点击整行展开或收起。 */
  @Builder
  HiddenHeader() {
    Row({ space: 8 }) {
      Text('⊘')
        .fontSize(17)
        .fontColor(this.c().textDim)
      Column({ space: 2 }) {
        Text('已隐藏')
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.c().textMuted)
        Text(`${this.hiddenIds.length} 个节点 · 不参与列表排序`)
          .fontSize(9)
          .fontFamily('monospace')
          .fontColor(this.c().textDim)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text(this.hiddenExpanded ? '收起 ▴' : '展开 ▾')
        .fontSize(10)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.c().accent)
    }
    .width('100%')
    .padding({ left: 2, right: 2, top: 8, bottom: 2 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.hiddenExpanded = !this.hiddenExpanded;
    })
  }

  @Builder
  SectionHeader(node: WorkflowNodeView) {
    Row({ space: 8 }) {
      Text(this.graphTitleOfNode(node))
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .letterSpacing(0.4)
        .fontColor(this.c().textMuted)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(this.graphMetaOfNode(node))
        .fontSize(9)
        .fontFamily('monospace')
        .fontColor(this.c().textDim)
    }
    .width('100%')
    .padding({ left: 2, top: 4, bottom: 1 })
    .alignItems(VerticalAlign.Center)
  }

  /** 图选择器下拉面板：父图 + 子图开关，深色面板 + 描边 + 阴影。 */
  @Builder
  GraphMenuPanel() {
    Column() {
      Text('节点图 · 子图开关')
        .fontSize(9)
        .fontFamily('monospace')
        .letterSpacing(0.8)
        .fontColor(this.c().textDim)
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 6 })

      if (this.parentGraphs().length === 0) {
        Text('这个工作流没有可切换的节点图。')
          .fontSize(11)
          .fontColor(this.c().textMuted)
          .width('100%')
          .padding({ left: 16, right: 16, top: 6, bottom: 10 })
      } else {
        ForEach(this.parentGraphs(), (graph: WorkflowGraphView, index: number) => {
          if (index > 0) {
            Column() {
              Row()
                .width('100%')
                .height(1)
                .backgroundColor(this.c().border)
            }
            .width('100%')
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          }
          this.GraphMenuRow(graph.title,
            `${graph.nodeIds.length} 个节点 · ${graph.selected ? '会提交' : '不会提交'}`,
            graph.selected, false, () => {
              this.toggleGraph(graph);
            })
          ForEach(this.childGraphs(graph.id), (child: WorkflowGraphView) => {
            this.GraphMenuRow(child.title,
              `${child.nodeIds.length} 个节点 · 参考图槽位`,
              child.selected, true, () => {
                this.toggleGraph(child);
              })
          }, (child: WorkflowGraphView) => `${child.id}:${child.selected}`)
        }, (graph: WorkflowGraphView) => `${graph.id}:${graph.selected}`)
      }
    }
    .width(this.addressFieldWidth > 0 ? this.addressFieldWidth : 300)
    .padding({ top: 6, bottom: 6, left: 6, right: 6 })
    .backgroundColor(this.c().dialog)
    .borderRadius(18)
    .border({ width: 1, color: this.c().border })
    .shadow({ radius: 22, color: 'rgba(0,0,0,0.45)', offsetX: 0, offsetY: 10 })
  }

  /** 单个父图药丸：左边点标题切换启用，右边（仅有子图时）点 ▾ 展开子图勾选面板。 */
  @Builder
  GraphChip(graphItem: WorkflowGraphView) {
    Stack({ alignContent: Alignment.Center }) {
      Row() {
        Text(graphItem.title)
          .fontSize(11.5)
          .fontWeight(this.isGraphSelected(graphItem.id) ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.isGraphSelected(graphItem.id) ? this.c().accentInk : this.c().textMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 190 })
          .padding({
            left: 13,
            right: this.childGraphs(graphItem.id).length > 0 ? 9 : 13,
            top: 7,
            bottom: 7,
          })
          .onClick(() => {
            this.toggleGraph(graphItem);
          })
        if (this.childGraphs(graphItem.id).length > 0) {
          Row()
            .width(1)
            .height(16)
            .backgroundColor(this.isGraphSelected(graphItem.id) ? this.c().accentInk : this.c().border)
            .opacity(this.isGraphSelected(graphItem.id) ? 0.3 : 1)
          Row() {
            Text(this.openChildGraphId === graphItem.id ? '▴' : '▾')
              .fontSize(9)
              .fontColor(this.isGraphSelected(graphItem.id) ? this.c().accentInk : this.c().textDim)
          }
          .width(28)
          .height(32)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.openChildGraphId = this.openChildGraphId === graphItem.id ? '' : graphItem.id;
          })
          .bindPopup(this.openChildGraphId === graphItem.id, {
            builder: () => {
              this.ChildGraphPanel(graphItem)
            },
            placement: Placement.Bottom,
            popupColor: this.c().dialog,
            enableArrow: false,
            radius: 18,
            onStateChange: (event: PopupStateEvent) => {
              if (!event.isVisible) {
                this.openChildGraphId = '';
              }
            },
          })
        }
      }
      .height(32)
    }
    .width('auto')
    .height(32)
    .borderRadius(999)
    .backgroundColor(this.c().card)
    // 选中时铺渐变（与安卓一致），未选中用全透明色停，避免额外图层把药丸撑满整行。
    .linearGradient({
      angle: 120,
      colors: this.isGraphSelected(graphItem.id)
        ? Spectrum.gradientColors(this.c())
        : this.transparentGradient(),
    })
    .border({ width: 1, color: this.isGraphSelected(graphItem.id) ? this.c().accentBorder : this.c().border })
    .clip(true)
    .animation({ duration: 160, curve: Curve.EaseOut })
  }

  /** 全透明渐变：linearGradient 的颜色必须是非空数组，用它表达"不铺渐变"。 */
  private transparentGradient(): Array<[string, number]> {
    return [['#00000000', 0.0], ['#00000000', 1.0]];
  }
  /** 子图勾选面板：只列这个父图下的辅助图组，标题与 Android DropdownPanel 一致。 */
  @Builder
  ChildGraphPanel(parentGraph: WorkflowGraphView) {
    Column() {
      Text(`子节点图 · ${parentGraph.title}`)
        .fontSize(9)
        .fontFamily('monospace')
        .letterSpacing(0.8)
        .fontColor(this.c().textDim)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 6 })

      if (this.childGraphs(parentGraph.id).length === 0) {
        Text('这个节点图没有子图。')
          .fontSize(11)
          .fontColor(this.c().textMuted)
          .width('100%')
          .padding({ left: 16, right: 16, top: 6, bottom: 10 })
      } else {
        ForEach(this.childGraphs(parentGraph.id), (child: WorkflowGraphView, index: number) => {
          if (index > 0) {
            Column() {
              Row()
                .width('100%')
                .height(1)
                .backgroundColor(this.c().border)
            }
            .width('100%')
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          }
          this.GraphMenuRow(child.title,
            `${child.nodeIds.length} 个节点 · 参考图槽位`,
            child.selected, false, () => {
              this.toggleGraph(child);
            })
        }, (child: WorkflowGraphView) => `${child.id}:${child.selected}`)
      }
    }
    .width(256)
    .padding({ top: 6, bottom: 6, left: 6, right: 6 })
    .backgroundColor(this.c().dialog)
    .borderRadius(18)
    .border({ width: 1, color: this.c().border })
    .shadow({ radius: 22, color: 'rgba(0,0,0,0.45)', offsetX: 0, offsetY: 10 })
  }
  /** 下拉面板里的一行：勾选态 + 名称/副标题 + 启用标签。 */
  @Builder
  GraphMenuRow(title: string, subtitle: string, checked: boolean, indent: boolean, action: () => void) {
    Row({ space: 8 }) {
      Row() {
        if (checked) {
          Text('✓')
            .fontSize(10)
            .fontColor(this.c().ok)
        }
      }
      .width(18)
      .height(18)
      .justifyContent(FlexAlign.Center)

      Column({ space: 2 }) {
        Text(title)
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(checked ? this.c().text : this.c().textMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(subtitle)
          .fontSize(9.5)
          .fontFamily('monospace')
          .fontColor(this.c().textDim)
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text(checked ? '已启用' : '未启用')
        .fontSize(9.5)
        .fontFamily('monospace')
        .fontColor(checked ? this.c().ok : this.c().textDim)
        .padding({ left: 7, right: 7, top: 3, bottom: 3 })
        .borderRadius(7)
        .backgroundColor(checked ? this.c().okSoft : Color.Transparent)
        .border({ width: 1, color: checked ? this.c().ok : this.c().border })
    }
    .width('100%')
    .padding({ left: indent ? 24 : 10, right: 10, top: 8, bottom: 8 })
    .borderRadius(12)
    .backgroundColor(checked ? this.c().accentSoft : Color.Transparent)
    .onClick(() => action())
  }

  /** 地址历史下拉：最近连通的地址（最新在前）+ 删除；样式与图选择器一致。 */
  @Builder
  AddressMenuPanel() {
    Column() {
      Text('最近的地址')
        .fontSize(9)
        .fontFamily('monospace')
        .letterSpacing(0.8)
        .fontColor(this.c().textDim)
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 6 })

      if (this.addressHistory.length === 0) {
        Text('还没有保存过的地址')
          .fontSize(11)
          .fontColor(this.c().textMuted)
          .width('100%')
          .padding({ left: 16, right: 16, top: 6, bottom: 10 })
      } else {
        ForEach(this.addressHistory, (entry: AddressEntry, index: number) => {
          if (index > 0) {
            Column() {
              Row()
                .width('100%')
                .height(1)
                .backgroundColor(this.c().border)
            }
            .width('100%')
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          }
          this.AddressMenuRow(entry)
        }, (entry: AddressEntry) => `${entry.url}:${entry.usedAt}`)
      }
    }
    .width(this.addressFieldWidth > 0 ? this.addressFieldWidth : 300)
    .padding({ top: 6, bottom: 6, left: 6, right: 6 })
    .backgroundColor(this.c().dialog)
    .borderRadius(18)
    .border({ width: 1, color: this.c().border })
    .shadow({ radius: 22, color: 'rgba(0,0,0,0.45)', offsetX: 0, offsetY: 10 })
  }

  /** 下拉里的一行：地址 + 使用时间 + 「当前」标记 + ✕。 */
  @Builder
  AddressMenuRow(entry: AddressEntry) {
    Row({ space: 6 }) {
      Row({ space: 6 }) {
        Column({ space: 2 }) {
          Text(entry.url)
            .fontSize(11.5)
            .fontFamily('monospace')
            .fontColor(this.isCurrentAddress(entry) ? this.c().text : this.c().textMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.addressAge(entry.usedAt))
            .fontSize(9)
            .fontFamily('monospace')
            .fontColor(this.c().textDim)
            .maxLines(1)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (this.isCurrentAddress(entry)) {
          Text('当前')
            .fontSize(9.5)
            .fontFamily('monospace')
            .fontColor(this.c().ok)
            .padding({ left: 7, right: 7, top: 3, bottom: 3 })
            .borderRadius(7)
            .backgroundColor(this.c().okSoft)
            .border({ width: 1, color: this.c().ok })
        }
      }
      .layoutWeight(1)
      .padding({ top: 6, bottom: 6 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => this.pickAddress(entry.url))

      Text('✕')
        .fontSize(11)
        .fontColor(this.c().textDim)
        .padding({ left: 8, right: 8, top: 7, bottom: 7 })
        .borderRadius(8)
        .onClick(() => this.forgetAddress(entry.url))
    }
    .width('100%')
    .padding({ left: 10, right: 6 })
    .borderRadius(12)
    .backgroundColor(this.isCurrentAddress(entry) ? this.c().accentSoft : Color.Transparent)
    .alignItems(VerticalAlign.Center)
  }

  /**
   * 服务器性能条（对应 Android ServerStatsStrip）。 
   *
   * 默认收成一行标题：左边「主机状态」，右边 ▾/▸ 加两个最有用的读数 
   * （内存·显存，两者都没有才退回 CPU·温度），整条 38vp 左右，不再占掉半屏；
   * 整行标题就是展开/收起的热区。展开后是两列网格：每格宽 50% 自动换行， 
   * 标签在上、数值在下，Crystools 没给的指标不画格子、不写 `--`。 
   * 监控帧（CPU/GPU/温度/内存/显存/显卡名）优先，/system_stats 的百分比兜底； 
   * 一个数都没有时整块不渲染（离线时页面不会多一条空卡片）。 
   */
  @Builder
  ServerStatsStrip() {
    if (this.hasServerStats()) {
      Column() {
        Row({ space: 6 }) {
          Text('主机状态')
            .fontSize(12)
            .fontColor(this.c().textMuted)
          Blank()
          if (this.statsSummary().length > 0) {
            Text(this.statsSummary())
              .fontSize(10.5)
              .fontFamily('monospace')
              .fontColor(this.c().textDim)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: '72%' })
          }
          Text('▸')
            .fontSize(12)
            .fontColor(this.c().textDim)
            .rotate({ angle: this.statsExpanded ? 90 : 0 })
        }
        .width('100%')
        .height(36)
        .padding({ left: 10, right: 10 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
            this.statsExpanded = !this.statsExpanded;
          });
        })

        if (this.statsExpanded) {
          Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Start }) {
            if (this.stripRam() >= 0) {
              this.ServerStatCell('内存', this.statPercentText(this.shownStats.ram))
            }
            if (this.stripVram() >= 0) {
              this.ServerStatCell('显存', this.statPercentText(this.shownStats.vram))
            }
            if (this.stripCpu() >= 0) {
              this.ServerStatCell('CPU', this.statPercentText(this.shownStats.cpu))
            }
            if (this.stripGpu() >= 0) {
              this.ServerStatCell('GPU', this.statPercentText(this.shownStats.gpu))
            }
            if (this.stripTemp() >= 0) {
              this.ServerStatCell('温度', `${Math.round(this.stripTemp())}°C`)
            }
            if (this.gpuName().length > 0) {
              this.ServerStatCell('显卡名', this.gpuName())
            }
            this.ServerStatCell('队列', `${this.queueRunning} / ${this.queuePending}`)
            if (this.serverStats.version.length > 0) {
              this.ServerStatCell('版本', this.serverStats.version)
            }
          }
          .width('100%')
          .padding({ left: 2, right: 2, bottom: 4 })
          .transition(TransitionEffect.OPACITY
            .combine(TransitionEffect.translate({ y: -6 }))
            .animation({ duration: 200, curve: Curve.EaseOut }))
          Row({ space: 8 }) {
            Text(this.freeing ? '正在释放…' : '释放主机显存')
              .fontSize(10.5)
              .fontColor(this.freeBlockReason().length === 0 ? this.c().accent : this.c().textDim)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor(this.freeBlockReason().length === 0 ? this.c().accentSoft : this.c().card)
              .borderRadius(9)
              .border({ width: 1, color: this.freeBlockReason().length === 0 ? this.c().accent : this.c().border })
              .onClick(() => {
                const reason = this.freeBlockReason();
                if (reason.length > 0) {
                  promptAction.showToast({ message: reason, duration: 1600 });
                } else {
                  this.freeDialogOpen = true;
                }
              })
            if (this.freeBlockReason().length > 0) {
              Text(this.freeBlockReason())
                .fontSize(9.5)
                .fontColor(this.c().textDim)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            } else if (this.freeNote.length > 0) {
              Text(this.freeNote)
                .fontSize(9.5)
                .fontColor(this.c().textDim)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 2, bottom: 8 })
        }
      }
      .width('100%')
      .backgroundColor(this.c().card)
      .borderRadius(14)
      .border({ width: 1, color: this.c().border })
    }
  }

  /**
   * 性能条里的一格：9sp 等宽小标签在上，12sp 等宽数值在下。 
   * 宽度固定半行、高度由内容撑开；数值不设 maxLines/textOverflow， 
   * 放不下就换行，绝不裁字。 
   */
  @Builder
  ServerStatCell(label: string, value: string) {
    Column({ space: 3 }) {
      Text(label)
        .fontSize(9)
        .fontFamily('monospace')
        .letterSpacing(0.9)
        .fontColor(this.c().textDim)
      Text(value)
        .fontSize(12)
        .fontFamily('monospace')
        .fontColor(this.c().text)
    }
    .width('50%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
  }

  @Builder
  DetailPreview() {
    Column({ space: 10 }) {
      if (this.liveCardTask() !== null) {
        this.DetailLivePreview()
        Row({ space: 9 }) {
          Blank()
          this.GhostAction('查看产物',
            this.activeWorkflowTask() !== null &&
              (this.activeWorkflowTask() as BridgeTask).outputRefs.length > 0,
            () => {
              this.openActiveWorkflowArtifacts();
            })
          this.GhostAction('查看全部任务', true, () => {
            this.tab = 1;
            this.openTasks();
          })
        }
        .width('100%')
      } else {
        this.LatestTaskPreview(this.latestWorkflowTask())
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 采样预览右上角的手动刷新按钮。 */
  @Builder
  PreviewRefreshButton() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      if (this.previewRefreshing) {
        LoadingProgress()
          .width(16)
          .height(16)
          .color('rgba(242,244,247,0.9)')
      } else {
        Text('↻')
          .fontSize(19)
          .fontColor('rgba(242,244,247,0.92)')
          .translate({ y: -1 })
      }
    }
    .width(32)
    .height(32)
    .backgroundColor('rgba(10,11,16,0.55)')
    .borderRadius(16)
    .border({ width: 1, color: 'rgba(255,255,255,0.18)' })
    .onClick(() => this.refreshLivePreview())
  }

  /** 进行中任务的预览：Hero 面板 + 状态/进度 + 渐变进度条（对应 Android ActivePreview）。 */
  @Builder
  DetailLivePreview() {
    Column({ space: 10 }) {
      Stack() {
        this.HeroBackdrop()
        Row({ space: 5 }) {
          if (this.liveCardState() === 'Running') {
            Row()
              .width(5)
              .height(5)
              .borderRadius(3)
              .backgroundColor(this.c().ok)
          }
          Text(this.liveCardState() === 'Running' ? 'LIVE' : 'QUEUED')
            .fontSize(9)
            .fontFamily('monospace')
            .letterSpacing(0.8)
            .fontColor(this.liveCardState() === 'Running' ? this.c().ok : 'rgba(242,244,247,0.85)')
        }
        .padding({ left: 7, right: 7, top: 4, bottom: 4 })
        .backgroundColor('rgba(10,11,16,0.55)')
        .borderRadius(8)
        .position({ x: 10, y: 10 })

        Row() {
          Blank()
          this.PreviewRefreshButton()
        }
        .width('100%')
        .padding({ right: 10, top: 10 })
        .position({ x: 0, y: 0 })
        .zIndex(10)

        if (this.livePreview !== null && this.livePreviewMatches(this.liveCardTask())) {
          Image(this.livePreview as image.PixelMap)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
        } else {
          Column({ space: 6 }) {
            Text(this.liveCardState() === 'Queued' ? '排队中' : '等待采样画面…')
              .fontSize(12.5)
              .fontColor('rgba(242,244,247,0.85)')
            if (this.liveCardState() === 'Running') {
              Text('若一直不出现，确认 ComfyUI 以 --preview-method auto 启动')
                .fontSize(9.5)
                .fontColor('rgba(242,244,247,0.55)')
                .textAlign(TextAlign.Center)
                .maxLines(2)
            }
          }
          .width('100%')
          .height('100%')
          .padding({ left: 24, right: 24 })
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }
      }
      .width('100%')
      .height(330)
      .borderRadius(22)
      .clip(true)
      .backgroundColor(this.c().dialog)
      .border({ width: 1, color: this.c().borderStrong })

      if (this.livePreview !== null && this.livePreviewAgeSeconds() >= 15) {
        Text(`最后一帧 · ${this.livePreviewAgeSeconds()} 秒前`)
          .fontSize(9.5)
          .fontFamily('monospace')
          .fontColor(this.c().textDim)
          .width('100%')
      }

      Row() {
        Column({ space: 2 }) {
          Text(this.taskStateName(this.liveCardState()))
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.c().text)
          if (this.liveCardStep().length > 0) {
            Text(this.liveCardStep())
              .fontSize(10)
              .fontFamily('monospace')
              .fontColor(this.c().textDim)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Text(this.liveCardPercentText())
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(-0.8)
          .fontColor(this.c().accent)
        Text('%')
          .fontSize(10)
          .fontColor(this.c().textDim)
          .padding({ left: 2, bottom: 5 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)

      // 进度条直接内联：@Builder 的入参在 ArkUI 里不是响应式的，任务进度首次是 0，
      // 之后即使百分比文字更新，带参 builder 也不会重绘，于是填充永远停在 0。
      Row() {
        Row()
          .layoutWeight(this.progressWeight(this.liveCardPercent() / 100))
          .height(7)
          .linearGradient({ angle: 90, colors: Spectrum.gradientColors(this.c()) })
        Row()
          .layoutWeight(1000 - this.progressWeight(this.liveCardPercent() / 100))
          .height(7)
      }
      .width('100%')
      .height(7)
      .borderRadius(999)
      .backgroundColor(this.c().cardStrong)
      .clip(true)
      .animation({ duration: 320, curve: Curve.EaseOut })    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  LatestTaskPreview(task: BridgeTask | null) {
    if (task === null) {
      Column({ space: 10 }) {
        Stack() {
          this.HeroBackdrop()
          Row({ space: 5 }) {
            Text('IDLE')
              .fontSize(9)
              .fontFamily('monospace')
              .letterSpacing(0.8)
              .fontColor('rgba(242,244,247,0.85)')
          }
          .padding({ left: 7, right: 7, top: 4, bottom: 4 })
          .backgroundColor('rgba(10,11,16,0.55)')
          .borderRadius(8)
          .position({ x: 10, y: 10 })

          Column({ space: 6 }) {
            Text('还没有任务')
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor('rgba(242,244,247,0.85)')
            Text('提交后在这里显示采样画面和结果')
              .fontSize(10.5)
              .fontColor('rgba(242,244,247,0.55)')
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .translate({ y: -3 * this.floatPhase })
          .opacity(0.82 + 0.18 * this.floatPhase)
          .onAppear(() => this.startGentleFloat())
        }
        .width('100%')
        .height(300)
        .borderRadius(22)
        .clip(true)
        .backgroundColor(this.c().dialog)
        .border({ width: 1, color: this.c().borderStrong })

        if (this.submitNotice.length > 0 &&
          !this.isErrorDismissed(this.workflowScopeId('submit'), this.submitNotice)) {
          Row({ space: 8 }) {
            Text(this.submitNotice)
              .fontSize(11)
              .fontColor(this.submitNotice.startsWith('已提交') ? this.c().ok : this.c().err)
              .layoutWeight(1)
            this.DismissButton(() => this.dismissError(this.workflowScopeId('submit'), this.submitNotice))
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        } else {
          Text('这个工作流还没有任务。')
            .fontSize(11)
            .fontColor(this.c().textDim)
            .width('100%')
        }
        Row() {
          Blank()
          this.GhostAction('查看全部任务', true, () => {
            this.tab = 1;
            this.openTasks();
          })
        }
        .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    } else {
      Column({ space: 10 }) {
        Stack() {
          this.HeroBackdrop()
          Row({ space: 5 }) {
            Text('RESULT')
              .fontSize(9)
              .fontFamily('monospace')
              .letterSpacing(0.8)
              .fontColor('rgba(242,244,247,0.85)')
          }
          .padding({ left: 7, right: 7, top: 4, bottom: 4 })
          .backgroundColor('rgba(10,11,16,0.55)')
          .borderRadius(8)
          .position({ x: 10, y: 10 })

          if (this.firstImageUrl(task).length > 0) {
            // 图片和视频首帧一样可点：点开就是这一张的放大预览。
            Stack() {
              this.RemoteImage(this.firstImageUrl(task), ImageFit.Contain)
            }
            .width('100%')
            .height('100%')
            .onClick(() => {
              const output = this.firstImageOutput(task);
              if (output !== null) {
                this.openImagePage(task, output);
              }
            })

          } else if (this.firstVideoUrl(task).length > 0) {
            // 视频产物：Hero 只显示首帧 + 播放按钮；点击跳到产物预览页，在那里播放。
            Stack({ alignContent: Alignment.Center }) {
              VideoThumb({
                url: this.firstVideoUrl(task),
                isDark: this.isDark,
                hint: '',
              })
                .width('100%')
                .height('100%')
              this.PlayBadge()
            }
            .width('100%')
            .height('100%')
            .onClick(() => {
              const output = this.firstVideoOutput(task);
              if (output !== null) {
                this.playVideoPage(task, output);
              }
            })

          } else {
            Column() {
              Text(task.state === 'Failed' ? '任务失败' : '没有可预览的图片')
                .fontSize(12)
                .fontColor('rgba(242,244,247,0.7)')
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
          }
        }
        .width('100%')
        .height(330)
        .borderRadius(22)
        .clip(true)
        .backgroundColor(this.c().dialog)
        .border({ width: 1, color: this.c().borderStrong })

        Row() {
          Column({ space: 2 }) {
            Text(this.taskStateName(task.state))
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.c().text)
            Text(this.taskLabel(task))
              .fontSize(9.5)
              .fontFamily('monospace')
              .fontColor(this.c().textDim)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Text(`${task.percent}`)
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(-0.8)
            .fontColor(this.c().accent)
          Text('%')
            .fontSize(10)
            .fontColor(this.c().textDim)
            .padding({ left: 2, bottom: 5 })
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)

        if (task.state === 'Running' && this.taskSilentSeconds(task) >= 60) {
          Text(`已 ${this.taskSilentSeconds(task)} 秒无进度 · 主机可能正在加载模型/换出显存`)
            .fontSize(10)
            .lineHeight(14)
            .fontColor(this.c().warn)
            .width('100%')
        }

        if (task.error !== null && task.error.length > 0 &&
          !this.isErrorDismissed(task.id, task.error)) {
          Row({ space: 8 }) {
            Text(`任务失败：${task.error}`)
              .fontSize(11)
              .lineHeight(16)
              .fontColor(this.c().err)
              .layoutWeight(1)
            this.DismissButton(() => {
              if (task.error !== null) {
                this.dismissError(task.id, task.error);
              }
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        } else if (task.outputRefs.length > 0 && this.firstImageUrl(task).length === 0) {
          Text(this.firstVideoUrl(task).length > 0 ? `产物 ${task.outputRefs.length} 个；点击上方首帧可播放。` : `产物 ${task.outputRefs.length} 个；该类型暂不内置预览。`)
            .fontSize(10.5)
            .fontFamily('monospace')
            .fontColor(this.c().textDim)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }

        if (task.outputRefs.length > 0) {
          Row({ space: 9 }) {
            this.GhostAction('查看产物', task.outputRefs.length > 0, () => {
              this.openArtifacts(task);
            })
            this.GhostAction('查看全部任务', true, () => {
              this.tab = 1;
              this.openTasks();
            })
          }
          .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  /** 预览 Hero 的底：固定深色 + 四团彩光，和 Android SpectrumArt 一致（不跟随深浅色）。 */
  @Builder
  HeroBackdrop() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#12161C')
      Column()
        .width(380)
        .height(380)
        .borderRadius(190)
        .radialGradient({
          center: [190, 190],
          radius: 190,
          colors: [['#FF9A63', 0.0], ['rgba(255,154,99,0)', 1.0]],
        })
        .position({ x: -93, y: -117 })
      Column()
        .width(300)
        .height(300)
        .borderRadius(150)
        .radialGradient({
          center: [150, 150],
          radius: 150,
          colors: [['#7B5CFF', 0.0], ['rgba(123,92,255,0)', 1.0]],
        })
        .position({ x: 96, y: -58 })
      Column()
        .width(430)
        .height(430)
        .borderRadius(215)
        .radialGradient({
          center: [215, 215],
          radius: 215,
          colors: [['#24C79A', 0.0], ['rgba(36,199,154,0)', 1.0]],
        })
        .position({ x: -40, y: 62 })
      Column()
        .width(260)
        .height(260)
        .borderRadius(130)
        .radialGradient({
          center: [130, 130],
          radius: 130,
          colors: [['#FFD166', 0.0], ['rgba(255,209,102,0)', 1.0]],
        })
        .position({ x: -72, y: 127 })
    }
    .width('100%')
    .height('100%')
  }

  /**
   * 渐变进度条，对应 Android SpectrumProgress。
   * 填充不能用百分比宽度：Stack 子元素的 '%' 依赖父容器已确定的尺寸，
   * 在按内容撑开的布局里会解析成 0——之前"轨道在、填充永远空白"就是这个原因。
   * 现在量出轨道实际宽度（vp），按比例换算成绝对宽度。
   */
  /**
   * 进度条：直接用系统 Progress，不再手写"轨道 + 百分比宽度填充"。
   * 之前手写两个原因都不成立：Stack 子元素的 % 宽度会解析成 0；onAreaChange 在
   * 这个位置也不保证回调，于是填充永远是空的。Progress 的 value/total 是确定值，必定渲染。
   */
  @Builder
  ProgressBar(fraction: number) {
    Row() {
      // 用 layoutWeight 分配宽度：不依赖百分比解析、也不需要测量回调，布局引擎必定给出可见宽度。
      Row()
        .layoutWeight(this.progressWeight(fraction))
        .height(7)
        .backgroundColor(this.c().accent)
      Row()
        .layoutWeight(1000 - this.progressWeight(fraction))
        .height(7)
    }
    .width('100%')
    .height(7)
    .borderRadius(999)
    .backgroundColor(this.c().cardStrong)
    .clip(true)
    .animation({ duration: 320, curve: Curve.EaseOut })
  }

  /** 任务卡里的细进度条（5vp），同 Android TaskCard 的 SpectrumProgress(height = 5.dp)。 */
  @Builder
  TaskProgressBar(fraction: number) {
    Row() {
      Row()
        .layoutWeight(this.progressWeight(fraction))
        .height(5)
        .backgroundColor(this.c().accent)
      Row()
        .layoutWeight(1000 - this.progressWeight(fraction))
        .height(5)
    }
    .width('100%')
    .height(5)
    .borderRadius(999)
    .backgroundColor(this.c().cardStrong)
    .clip(true)
    .animation({ duration: 320, curve: Curve.EaseOut })
  }

  /**
   * 填充权重：ArkUI 的 layoutWeight 按整数参与分配，直接传 0.45 这类小数会被截断成 0，
   * 表现为"轨道在、百分比正常、填充永远为空"。这里放大 1000 倍后取整，两端都 ≥1，
   * 既保留 0.1% 的精度，也不会出现 0 权重。
   */
  private progressWeight(fraction: number): number {
    if (!(fraction > 0)) {
      return 0;
    }
    const clamped: number = fraction > 1 ? 1 : fraction;
    return Math.round(clamped * 1000);
  }

  /** 全部节点底部面板：搜索 + 特征筛选 + 节点列表，对应 Android ModalBottomSheet。 */
  @Builder
  AllNodesSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(0,0,0,0.55)')
        .onClick(() => {
          this.allNodesOpen = false;
        })

      Column() {
        Row({ space: 8 }) {
          Text('全部节点')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.c().text)
          Text(`${this.filteredNodes().length} / ${this.view.nodes.length}`)
            .fontSize(10)
            .fontFamily('monospace')
            .fontColor(this.c().textDim)
          Blank()
          Text('关闭')
            .fontSize(12)
            .fontColor(this.c().textMuted)
            .padding({ left: 7, right: 7, top: 7, bottom: 7 })
            .borderRadius(8)
            .onClick(() => {
              this.allNodesOpen = false;
            })
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 4, bottom: 8 })
        .alignItems(VerticalAlign.Center)

        Row() {
          TextInput({ text: this.nodeQuery, placeholder: '搜索名称、类型、#id、备注' })
            .fontSize(12.5)
            .fontColor(this.c().text)
            .placeholderColor(this.c().textDim)
            .caretColor(this.c().accent)
            .backgroundColor(this.c().card)
            .borderRadius(12)
            .border({ width: 1, color: this.c().border })
            .height(38)
            .width('100%')
            .padding({ left: 12, right: 12 })
            .onChange((value: string) => {
              this.nodeQuery = value;
            })
        }
        .width('100%')
        .padding({ left: 18, right: 18 })

        Scroll() {
          Row({ space: 6 }) {
            this.Chip('图像输入', 0, () => this.toggleTrait(0))
            this.Chip('文本输入', 1, () => this.toggleTrait(1))
            this.Chip('数值输入', 2, () => this.toggleTrait(2))
            this.Chip('待填写', 3, () => this.toggleTrait(3))
          }
          .padding({ left: 18, right: 18 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .height(36)
        .align(Alignment.Start)

        Scroll() {
          Column() {
            if (this.filteredNodes().length === 0) {
              Text(this.nodeQuery.length > 0 || this.traitFilter.length > 0
                ? '没有匹配的节点。'
                : '这个工作流没有节点。')
                .fontSize(11.5)
                .fontColor(this.c().textDim)
                .width('100%')
                .padding({ left: 18, right: 18, top: 18, bottom: 18 })
            }
            ForEach(this.filteredNodes(), (node: WorkflowNodeView) => {
              Row() {
                Column({ space: 2 }) {
                  Text(`#${node.id} ${this.nodeTitle(node)}`)
                    .fontSize(12.5)
                    .fontColor(this.c().text)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(this.noteOf(node.id).length > 0
                    ? `${node.type} · ${node.displayName}`
                    : node.type)
                    .fontSize(9.5)
                    .fontFamily('monospace')
                    .fontColor(this.c().textDim)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Text(this.nodeStateLabel(node))
                  .fontSize(10)
                  .fontFamily('monospace')
                  .fontColor(this.c().textDim)
              }
              .width('100%')
              .padding({ left: 18, right: 18, top: 11, bottom: 11 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                if (!this.expandedSeed) {
                  this.expandedIds = this.autoExpandedIds();
                  this.expandedSeed = true;
                }
                if (!this.expandedIds.includes(node.id)) {
                  this.expandedIds = [...this.expandedIds, node.id];
                }
                this.detailTab = 0;
                this.allNodesOpen = false;
                // 等面板关闭、列表重新布局后再滚；隐藏节点会先展开隐藏区。
                setTimeout(() => this.jumpToNode(node.id), 80);
              })
              Row()
                .width('100%')
                .height(1)
                .backgroundColor(this.c().border)
            }, (node: WorkflowNodeView) =>
              `${node.id}:${node.missing}:${node.reachable}:${node.fields.length}:${this.nodeNotesVersion}`)
          }
          .width('100%')
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      }
      .width('100%')
      .height('78%')
      // 面板贴底，最后一行不能被导航条盖住。 
      .padding({ bottom: px2vp(this.navBarPx) })
      .backgroundColor(this.c().dialog)
      .borderRadius({ topLeft: 22, topRight: 22 })
      .border({ width: 1, color: this.c().border })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  WorkflowsTab() {
    if (this.selectedPath.length === 0) {
      this.WorkflowCatalog()
    } else {
      Scroll(this.scroller) {
        Column({ space: 8 }) {
          this.WorkflowDetail()
        }
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
    }
  }

  /**
   * 任务卡：对应 Android TaskCard —— 左侧 3vp 状态色轨、等宽任务名 + 状态胶囊、 
   * 工作流路径、产物缩略图与「输出：…」摘要、细进度条 + 百分比、可关闭的错误行， 
   * 以及底部「查看产物」（产物面板入口，行为与改造前一致）。 
   */
  @Builder
  TaskCard(task: BridgeTask) {
    Stack({ alignContent: Alignment.TopStart }) {
      Column({ space: 7 }) {
      Row({ space: 8 }) {
        Text(this.taskLabel(task))
          .fontSize(11.5)
          .fontWeight(FontWeight.Medium)
          .fontFamily('monospace')
          .fontColor(this.c().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.taskDurationText(task).length > 0) {
          Text(this.taskDurationText(task))
            .fontSize(9.5)
            .fontFamily('monospace')
            .fontColor(this.c().textDim)
        }
        this.StatusTag(this.taskStateName(task.state),
          this.taskToneColor(task.state), this.taskToneBackground(task.state))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (task.workflowPath !== null && task.workflowPath.length > 0) {
        Text(task.workflowPath)
          .fontSize(9.5)
          .fontFamily('monospace')
          .fontColor(this.c().textDim)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }

      if (this.taskShowsProgress(task)) {
        Row({ space: 8 }) {
          Column() {
            Row() {
          Row()
            .layoutWeight(this.progressWeight(task.percent / 100))
            .height(5)
            .linearGradient({ angle: 90, colors: Spectrum.gradientColors(this.c()) })
          Row()
            .layoutWeight(1000 - this.progressWeight(task.percent / 100))
            .height(5)
        }
        .width('100%')
        .height(5)
        .borderRadius(999)
        .backgroundColor(this.c().cardStrong)
        .clip(true)
        .animation({ duration: 320, curve: Curve.EaseOut })          }
          .layoutWeight(1)
          Text(`${task.percent}%`)
            .fontSize(9.5)
            .fontFamily('monospace')
            .fontColor(this.c().textDim)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }

      if (task.state === 'Running' && this.taskSilentSeconds(task) >= 60) {
        Text(`已 ${this.taskSilentSeconds(task)} 秒没有进度更新 · 主机可能正在加载模型或换出显存`)
          .fontSize(10)
          .lineHeight(14)
          .fontColor(this.c().warn)
          .width('100%')
      }

      if (this.taskThumbnails(task).length > 0) {
        Row({ space: 6 }) {
          ForEach(this.taskThumbnails(task), (output: BridgeOutput) => {
            Image(this.artifactUrl(output))
              .width(46)
              .height(46)
              .borderRadius(9)
              .objectFit(ImageFit.Cover)
              .backgroundColor(this.c().cardStrong)
              .onClick(() => this.openArtifacts(task))
          }, (output: BridgeOutput) => this.artifactKey(output))
        }
        .width('100%')
      }

      if (task.outputRefs.length > 0) {
        Text(this.taskOutputLine(task))
          .fontSize(10)
          .fontFamily('monospace')
          .fontColor(this.c().textDim)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }

      if (task.error !== null && task.error.length > 0 &&
        !this.isErrorDismissed(task.id, task.error)) {
        Row({ space: 8 }) {
          Text(task.error)
            .fontSize(10.5)
            .lineHeight(15)
            .fontColor(this.c().err)
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          this.DismissButton(() => {
            if (task.error !== null) {
              this.dismissError(task.id, task.error);
            }
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }

      // 运行中/提交中的卡片可以取消；还没拿到 promptId 的草稿任务只显示禁用态。 
      if (task.outputRefs.length > 0 || this.taskCancelVisible(task)) {
        Row({ space: 8 }) {
          if (this.taskCancelVisible(task)) {
            this.GhostAction('取消', this.taskCancellable(task), () => this.cancelTask(task),
              `cancel-${task.id}`)
          }
          if (task.outputRefs.length > 0) {
            this.GhostAction('查看产物', true, () => this.openArtifacts(task), `outputs-${task.id}`)
          }
        }
        .width('100%')
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding({ left: 12, right: 12, top: 11, bottom: 11 })
    .backgroundColor(this.c().card)
    .borderRadius(16)
    .border({
      width: { left: 3, top: 1, right: 1, bottom: 1 },
      color: {
        left: this.taskRailColor(task.state),
        top: this.c().border,
        right: this.c().border,
        bottom: this.c().border,
      },
    })
    .onClick(() => {
      if (task.outputRefs.length > 0) {
        this.openArtifacts(task);
      }
    })

      // 状态轨颜色过渡：旧颜色叠在左轨上淡出，露出下面的新状态色。
      if (this.taskRailPrevious(task) !== '') {
        Row()
          .width(3)
          .height('100%')
          .backgroundColor(this.taskRailPrevious(task))
          .borderRadius({ topLeft: 16, bottomLeft: 16 })
          .opacity(this.railFade)
          .hitTestBehavior(HitTestMode.None)
          .onAppear(() => this.startRailFade())
      }
      // 完成脉冲：一圈绿色描边从 0.75 透明度淡出，只叠一层，不改内部布局。
      if (this.pulseTaskId === task.id) {
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(16)
          .border({ width: 1.5, color: this.c().ok })
          .opacity(this.donePulseAlpha * 0.75)
          .hitTestBehavior(HitTestMode.None)
          .onAppear(() => this.startDonePulse())
      }
    }
    .width('100%')
  }

  /** 预览卡当前使用的任务：任务页看全局，工作流详情看当前工作流。 */
  private liveCardTask(): BridgeTask | null {
    return this.tab === 1 ? this.previewTask() : this.activeWorkflowTask();
  }

  private liveCardPercent(): number {
    const task = this.liveCardTask();
    return task !== null ? task.percent : 0;
  }

  /** 运行中但还没有步进进度：大模型/自定义采样节点常见，别显示 0%。 */
  private liveCardWaiting(): boolean {
    const task = this.liveCardTask();
    return task !== null && task.state === 'Running' && task.progressMax <= 0;
  }

  private liveCardPercentText(): string {
    return this.liveCardWaiting() ? '··' : `${this.liveCardPercent()}`;
  }

  /** 预览帧超过 15 秒没更新就标注"最后一帧"，避免把旧画面当实时。 */
  private livePreviewAgeSeconds(): number {
    const meta = this.livePreviewMeta;
    if (meta === null) {
      return 0;
    }
    return Math.max(0, Math.floor((Date.now() - meta.receivedAtMs) / 1000));
  }

  private liveCardState(): string {
    const task = this.liveCardTask();
    return task !== null ? task.state : '';
  }

  private liveCardStep(): string {
    const task = this.liveCardTask();
    const label = this.previewStepLabel(task);
    if (label.length > 0 || task === null) {
      return label;
    }
    // 没有步进进度：用已完成节点数 + 已用时长证明"在跑"
    if (task.state === 'Running') {
      return `已完成 ${task.nodeDone} 个节点 · ${this.taskDurationText(task)}`;
    }
    return '';
  }

  /**
   * 预览卡不接收 task 对象参数：@Builder 的对象参数在 ArkUI 里不会随任务快照刷新， 
   * 进度和采样图会停在首次渲染的值。这里每次都直接读 @State tasks。 
   */
  @Builder
  LivePreviewCard() {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Text('采样预览')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .layoutWeight(1)
        if (this.livePreviewMeta !== null && this.livePreviewMatches(this.liveCardTask())) {
          Text(`${this.livePreviewMeta.bytes} B`)
            .fontSize(10)
            .fontColor(this.c().textDim)
        }
        this.PreviewRefreshButton()
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text('来自用户 ComfyUI')
        .fontSize(9)
        .fontColor(this.c().textDim)
        .width('100%')

      if (this.liveCardTask() !== null) {
        Row({ space: 8 }) {
          Text(this.liveCardWaiting() ? '··' : `${this.liveCardPercent()}%`)
            .fontSize(10)
            .fontColor(this.c().textDim)
          Text(this.liveCardState())
            .fontSize(10)
            .fontColor(this.c().textDim)
            .layoutWeight(1)
        }
        .width('100%')
        Row() {
          Row()
            .layoutWeight(this.progressWeight(this.liveCardPercent() / 100))
            .height(7)
            .linearGradient({ angle: 90, colors: Spectrum.gradientColors(this.c()) })
          Row()
            .layoutWeight(1000 - this.progressWeight(this.liveCardPercent() / 100))
            .height(7)
        }
        .width('100%')
        .height(7)
        .borderRadius(999)
        .backgroundColor(this.c().cardStrong)
        .clip(true)
        .animation({ duration: 320, curve: Curve.EaseOut })
      }

      if (this.liveCardStep().length > 0) {
        Text(this.liveCardStep())
          .fontSize(10)
          .fontColor(this.c().textDim)
          .width('100%')
      }

      if (this.livePreview !== null && this.livePreviewMatches(this.liveCardTask())) {
        Image(this.livePreview as image.PixelMap)
          .width('100%')
          .height(180)
          .objectFit(ImageFit.Contain)
          .backgroundColor('#0E0F14')
          .borderRadius(14)
      } else if (this.livePreviewFailed && this.livePreviewMatches(this.liveCardTask())) {
        Text('预览帧解码失败')
          .fontSize(11)
          .fontColor(this.c().err)
      } else {
        Column({ space: 2 }) {
          Row({ space: 8 }) {
            LoadingProgress().width(18).height(18)
            Text('等待采样画面…')
              .fontSize(11)
              .fontColor(this.c().textMuted)
          }
          Text('若持续没有画面，确认 ComfyUI 启动参数包含 --preview-method auto')
            .fontSize(10)
            .fontColor(this.c().textDim)
        }
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .padding(10)
    .backgroundColor(this.c().card)
    .borderRadius(14)
  }

  /** 任务分组标题：11sp 粗体 + 计数胶囊，对应 Android SectionHeader 的排版。 */
  @Builder
  TasksSectionHeader(title: string, count: number) {
    Row({ space: 8 }) {
      Text(title)
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .letterSpacing(0.4)
        .fontColor(this.c().textMuted)
      Text(`${count}`)
        .fontSize(9)
        .fontFamily('monospace')
        .fontColor(this.c().textDim)
        .padding({ left: 6, right: 6, top: 1, bottom: 1 })
        .borderRadius(999)
        .backgroundColor(this.c().cardStrong)
      Blank()
    }
    .width('100%')
    .padding({ left: 2, top: 4, bottom: 1 })
    .alignItems(VerticalAlign.Center)
  }

  /** 空状态：对应 Android TaskScreen 没有任务时的 GlassCard，文案原样搬过来。 */
  @Builder
  TasksEmptyState() {
    Column({ space: 4 }) {
      Text('还没有提交过任务。')
        .fontSize(12.5)
        .fontColor(this.c().textMuted)
        .width('100%')
      Text('在详情页调好参数后点「提交任务」，进度和产物会出现在这里。')
        .fontSize(11)
        .lineHeight(16)
        .fontColor(this.c().textDim)
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .margin({ top: 24 })
    .backgroundColor(this.c().card)
    .borderRadius(18)
    .border({ width: 1, color: this.c().border })
    .translate({ y: -3 * this.floatPhase })
    .opacity(0.82 + 0.18 * this.floatPhase)
    .onAppear(() => this.startGentleFloat())
  }

  /**
   * 任务页正文：连接信息行 + 最近事件 + 进行中卡片，然后按 
   * 进行中 / 排队中 / 已结束 分组列出任务卡；没有任务时给 Android 同款空状态。 
   */
  @Builder
  TasksTab() {
    Column({ space: 10 }) {
      // Dot + 连接标签 + 「· transport · 第 N 代」，同 Android TaskScreen 顶部那行。 
      Row({ space: 7 }) {
        Column()
          .width(6)
          .height(6)
          .borderRadius(3)
          .backgroundColor(this.running ? this.c().ok : this.c().textDim)
        Text(this.label.split(' · ')[0])
          .fontSize(11.5)
          .fontColor(this.c().textMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`· ${this.network} · 第 ${this.generation} 代`)
          .fontSize(10)
          .fontFamily('monospace')
          .fontColor(this.c().textDim)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.notice.length > 0) {
        Row({ space: 6 }) {
          Text('最近事件')
            .fontSize(10)
            .fontFamily('monospace')
            .fontColor(this.c().textDim)
          Text(this.notice)
            .fontSize(11)
            .fontColor(this.c().textMuted)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }

      // 进行中任务保留采样预览卡（Harmony 既有实现，Android 放在详情页）。 
      if (this.liveCardTask() !== null) {
        this.LivePreviewCard()
      }

      if (!this.hasVisibleTasks()) {
        this.TasksEmptyState()
      } else {
        Scroll() {
          Column({ space: 9 }) {
            if (this.inProgressTasks().length > 0) {
              this.TasksSectionHeader('进行中', this.inProgressTasks().length)
              ForEach(this.inProgressTasks(), (task: BridgeTask) => {
                this.TaskCard(task)
              }, (task: BridgeTask) => this.taskCardKey(task))
            }
            if (this.queuedTasks().length > 0) {
              this.TasksSectionHeader('排队中', this.queuedTasks().length)
              ForEach(this.queuedTasks(), (task: BridgeTask) => {
                this.TaskCard(task)
              }, (task: BridgeTask) => this.taskCardKey(task))
            }
            if (this.finishedTasks().length > 0) {
              this.TasksSectionHeader('已完成', this.finishedTasks().length)
              ForEach(this.finishedTasks(), (task: BridgeTask) => {
                this.TaskCard(task)
              }, (task: BridgeTask) => this.taskCardKey(task))
            }
          }
          .width('100%')
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  LogsTab() {
    Scroll() {
      Column({ space: 2 }) {
        ForEach(this.logs, (line: string) => {
          Text(line)
          .fontColor(this.c().textMuted)
            .fontSize(11)
            .fontFamily('monospace')
            .width('100%')
        }, (line: string, index: number) => `${index}-${line}`)
      }
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .backgroundColor('rgba(255,255,255,0.08)')
    .borderRadius(14)
    .padding(8)
  }

  /**
   * 面板玻璃底：`dialog` token 叠在页面同一层光谱光晕上。 
   * 深色 0.88 / 浅色 0.84，同 Android `c.dialog.copy(alpha = ...)`；不是一块实心底板。 
   */
  private glassPanelColor(): string {
    const base: string = this.c().dialog;
    const alpha: number = this.c().isDark ? 0.88 : 0.84;
    if (base.startsWith('#') && base.length === 7) {
      const value: number = Math.round(alpha * 255);
      const hex: string = value < 16 ? `0${value.toString(16)}` : value.toString(16);
      // ArkUI 的 8 位十六进制颜色是 #AARRGGBB，Alpha 放最前面。 
      return `#${hex.toUpperCase()}${base.substring(1)}`;
    }
    return base;
  }

  /** 产物类型文案，同 Android artifactMeta 的 kind 段。 */
  private artifactKindLabel(output: BridgeOutput): string {
    if (output.image) {
      return '图片';
    }
    if (output.video) {
      return '视频';
    }
    if (output.audio) {
      return '音频';
    }
    return '文件';
  }

  /** 格式段：优先文件名扩展名，没有扩展名时退回共享层给的 kind。 */
  private artifactFormatLabel(output: BridgeOutput): string {
    const name: string = output.displayName.length > 0 ? output.displayName : output.filename;
    const dot: number = name.lastIndexOf('.');
    if (dot <= 0 || dot === name.length - 1) {
      return output.kind.toUpperCase();
    }
    return name.substring(dot + 1).toUpperCase();
  }

  /** 列表副标题与预览 meta：`类型 · 格式`，同 Android artifactMeta。 */
  private artifactMetaLine(output: BridgeOutput): string {
    return `${this.artifactKindLabel(output)} · ${this.artifactFormatLabel(output)}`;
  }

  /** 失败行只显示错误本身；`保存失败：` 前缀由行内补，避免重复。 */
  private downloadErrorLine(): string {
    const prefix: string = '保存失败：';
    return this.downloadNotice.startsWith(prefix)
      ? this.downloadNotice.substring(prefix.length)
      : this.downloadNotice;
  }

  /** 点首帧后直接跳到产物预览页并开始播放（不是原地替换）。 */
  private indexOfPreview(task: BridgeTask, output: BridgeOutput): number {
    const outputs: BridgeOutput[] = task.outputRefs;
    const key: string = this.artifactKey(output);
    const index = outputs.findIndex((item: BridgeOutput) => this.artifactKey(item) === key);
    return index >= 0 ? index : 0;
  }

  private currentPreviewIndex(): number {
    const count: number = this.artifactTask.outputRefs.length;
    if (count <= 0) {
      return 0;
    }
    return Math.max(0, Math.min(this.previewCursor, count - 1));
  }

  /** 有产物的任务，按任务页的新旧顺序；当前任务不在列表时补到最前。 */
  private artifactGroups(): BridgeTask[] {
    if (this.artifactTask.id.startsWith('waterfall-batch:')) {
      return [this.artifactTask];
    }
    const waterfall: boolean = isWaterfallPath(this.artifactTask.workflowPath);
    const groups: BridgeTask[] = this.tasksNewestFirst(
      this.tasks.filter((task: BridgeTask) =>
        task.outputRefs.length > 0 && isWaterfallPath(task.workflowPath) === waterfall),
    );
    if (!groups.some((task: BridgeTask) => task.id === this.artifactTask.id) &&
      this.artifactTask.outputRefs.length > 0) {
      groups.unshift(this.artifactTask);
    }
    return groups;
  }

  private currentArtifactGroupIndex(): number {
    const groups: BridgeTask[] = this.artifactGroups();
    const index = groups.findIndex((task: BridgeTask) => task.id === this.artifactTask.id);
    return index >= 0 ? index : 0;
  }

  private refreshPreviewNav(): void {
    const groups: BridgeTask[] = this.artifactGroups();
    const groupIndex = this.currentArtifactGroupIndex();
    const count: number = this.artifactTask.outputRefs.length;
    const index = this.currentPreviewIndex();
    this.previewCanPrev = index > 0 || groupIndex > 0;
    this.previewCanNext = index < count - 1 || groupIndex < groups.length - 1;
  }

  private showCrossNotice(target: BridgeTask, previous: boolean): void {
    this.artifactCrossNotice = `${previous ? '已切到上一任务' : '已切到下一任务'} · ${this.taskLabel(target)}`;
    setTimeout(() => {
      this.artifactCrossNotice = '';
    }, 1800);
  }

  private switchPreview(delta: number): void {
    const outputs: BridgeOutput[] = this.artifactTask.outputRefs;
    if (outputs.length === 0) {
      return;
    }
    const index = this.currentPreviewIndex();
    const next = index + delta;
    if (next >= 0 && next < outputs.length) {
      this.previewCursor = next;
      this.previewOutput = outputs[next];
      this.artifactCrossNotice = '';
    } else {
      // 到达当前任务边界：进入相邻任务的最后一个/第一个产物。
      const groups: BridgeTask[] = this.artifactGroups();
      const groupIndex = this.currentArtifactGroupIndex();
      const targetGroup = groupIndex + delta;
      if (targetGroup < 0 || targetGroup >= groups.length) {
        return;
      }
      const target = groups[targetGroup];
      const targetOutputs: BridgeOutput[] = target.outputRefs;
      if (targetOutputs.length === 0) {
        return;
      }
      this.artifactTask = target;
      this.previewCursor = delta < 0 ? targetOutputs.length - 1 : 0;
      this.previewOutput = targetOutputs[this.previewCursor];
      this.showCrossNotice(target, delta < 0);
    }
    this.refreshPreviewNav();
    this.previewError = false;
    this.videoInlineKey = '';
    this.previewScale = 1;
    this.previewOffsetX = 0;
    this.previewOffsetY = 0;
  }

  private playVideoPage(task: BridgeTask, output: BridgeOutput): void {
    this.artifactTask = task;
    this.previewOutput = output;
    this.previewCursor = this.indexOfPreview(task, output);
    this.artifactCrossNotice = '';
    this.refreshPreviewNav();
    this.previewError = false;
    this.videoInlineKey = this.artifactUrl(output);
    animateTo({ duration: 220, curve: Curve.EaseOut }, () => {
      this.artifactOpen = true;
      this.previewOpen = true;
    });
  }

  /** 任务里第一个可播放的视频产物。 */
  private firstVideoOutput(task: BridgeTask): BridgeOutput | null {
    for (let i = 0; i < task.outputRefs.length; i++) {
      const output = task.outputRefs[i];
      if (output.video && this.artifactUrl(output).length > 0) {
        return output;
      }
    }
    return null;
  }
  /**
   * 打开图片预览：和 [playVideoPage] 走同一个面板，只是不自动播放。
   * 结果区的图片首帧因此和视频一样「点一下就放大」，不用再进产物列表翻。
   */
  private openImagePage(task: BridgeTask, output: BridgeOutput): void {
    this.artifactTask = task;
    this.previewOutput = output;
    this.previewCursor = this.indexOfPreview(task, output);
    this.artifactCrossNotice = '';
    this.refreshPreviewNav();
    this.previewError = false;
    this.videoInlineKey = '';
    animateTo({ duration: 220, curve: Curve.EaseOut }, () => {
      this.artifactOpen = true;
      this.previewOpen = true;
    });
  }

  private openPreview(output: BridgeOutput): void {
    this.videoInlineKey = '';
    this.previewOutput = output;
    this.previewCursor = this.indexOfPreview(this.artifactTask, output);
    this.artifactCrossNotice = '';
    this.refreshPreviewNav();
    animateTo({ duration: 220, curve: Curve.EaseOut }, () => {
      this.previewOpen = true;
    });
    this.previewError = false;
    if (output.video) {
      this.videoInlineKey = this.artifactUrl(output);
    }
  }

  /** 分享：项目已引入剪贴板能力，复制产物直链（系统分享面板未接入）。 */
  private shareArtifact(output: BridgeOutput): void {
    const url: string = this.artifactUrl(output);
    if (url.length === 0) {
      return;
    }
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url);
      pasteboard.getSystemPasteboard().setDataSync(data);
      promptAction.showToast({ message: '已复制产物链接', duration: 1600 });
    } catch (err) {
      promptAction.showToast({ message: this.errorText(err), duration: 1600 });
    }
  }

  /** 取消按钮只在执行中/提交中的卡片上出现，同 Android TaskCard 的 isActive 判断。 */
  private taskCancelVisible(task: BridgeTask): boolean {
    if (task.id.startsWith('waterfall-batch:')) {
      return false;
    }
    return task.state === 'Running' || task.state === 'Submitting';
  }

  /** 共享层按 promptId 找任务取消；草稿任务（还没拿到 promptId）只能禁用。 */
  private taskCancellable(task: BridgeTask): boolean {
    return this.taskCancelVisible(task) && task.promptId !== null && task.promptId.length > 0;
  }

  /** 取消：envelope 与 BridgeProtocol.kt 的 `{ "t": "cancel", "promptId": ... }` 一致。 */
  private cancelTask(task: BridgeTask): void {
    const promptId: string | null = task.promptId;
    if (promptId === null || promptId.length === 0 || !this.taskCancelVisible(task)) {
      return;
    }
    this.openPromptConfirm(
      '取消这个任务？',
      '会向 ComfyUI 发送中断请求；已在运行的任务可能已经产出部分结果。',
      '确认取消',
      true,
      () => {
        this.bridge.cancelTask(promptId);
        this.log(`取消任务：${promptId}`);
      },
    );
  }

  /** 顶栏文字动作，对应 Android TopBarAction（关闭 / 分享）。 */
  @Builder
  PanelTextAction(label: string, emphasized: boolean, action: () => void) {
    Text(label)
      .fontSize(12)
      .fontWeight(emphasized ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(emphasized ? this.c().accent : this.c().textMuted)
      .padding({ left: 7, right: 7, top: 7, bottom: 7 })
      .borderRadius(8)
      .onClick(() => action())
  }

  /** 36 高的渐变动作按钮，同 Android GradientButton(height = 36.dp)（产物行的「下载」）。 */
  @Builder
  ArtifactActionButton(label: string, enabled: boolean, action: () => void, pressKey: string = '') {
    Button(label)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.c().accentInk)
      .height(36)
      .padding({ left: 16, right: 16 })
      .borderRadius(12)
      .backgroundColor(Color.Transparent)
      .linearGradient({ angle: 120, colors: Spectrum.gradientColors(this.c()) })
      .enabled(enabled)
      .scale(this.pressScaleOptions(pressKey.length > 0 ? pressKey : `artifact-${label}`))
      .onTouch((event: TouchEvent) =>
        this.onPressTouch(event, pressKey.length > 0 ? pressKey : `artifact-${label}`))
      .onClick(() => action())
  }

  /**
   * 视频首帧占位：鸿蒙侧没有 MediaMetadataRetriever，`/view` 对视频只回视频本体，
   * 没有可用的抽帧通道；这里按 Android 抽帧失败时的退路画哑光底 + 播放键 + 「视频」胶囊。 
   * 颜色都用调色板里深浅两套都够亮的 token（gradientStart / accentSoft），
   * 因为这块底板永远是近黑色，不能用会随主题翻转的正文色。 
   */
  @Builder
  VideoArtifactPlaceholder(label: string) {
    Stack({ alignContent: Alignment.TopStart }) {
      Column({ space: 8 }) {
        Column() {
          Polygon()
            .width(15)
            .height(18)
            .points([[0, 0], [15, 9], [0, 18]])
            .fill(this.c().gradientStart)
        }
        .width(48)
        .height(48)
        .borderRadius(24)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor(this.c().accentSoft)
        .border({ width: 1, color: this.c().accentBorder })

        Text(label)
          .fontSize(11)
          .fontColor(this.c().gradientStart)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Row() {
        Text('视频')
          .fontSize(9)
          .fontColor(this.c().gradientStart)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(999)
          .backgroundColor(this.c().accentSoft)
          .border({ width: 1, color: this.c().accentBorder })
      }
      .padding(8)
    }
    .width('100%')
    .height('100%')
  }

  /** 网络图片：未加载完成时铺一层脉冲骨架，完成后 220ms 淡入（对应 Android 的 ShimmerBox + 淡入）。 */
  @Builder
  RemoteImage(url: string, fit: ImageFit) {
    Stack({ alignContent: Alignment.Center }) {
      if (!this.imageReady(url)) {
        Row()
          .width('100%')
          .height('100%')
          .backgroundColor(this.c().cardStrong)
          .opacity(this.skeletonPhase)
      }
      Image(url)
        .width('100%')
        .height('100%')
        .objectFit(fit)
        .opacity(this.imageReady(url) ? 1 : 0)
        .animation({ duration: 220, curve: Curve.EaseOut })
        .onComplete(() => this.markImageReady(url))
        .onError(() => this.markImageReady(url))
    }
    .width('100%')
    .height('100%')
    .onAppear(() => this.startSkeletonPulse())
  }

  private imageReady(url: string): boolean {
    return this.loadedImageUrls.indexOf(url) >= 0;
  }

  private markImageReady(url: string): void {
    if (url.length === 0 || this.loadedImageUrls.indexOf(url) >= 0) {
      return;
    }
    this.loadedImageUrls = this.loadedImageUrls.concat([url]);
  }
  /** 列表行的媒体位：16 圆角、近黑哑光、1px 边框，图片 Cover，视频走首帧占位。 */
  @Builder
  ArtifactMedia(output: BridgeOutput, mediaHeight: number, contain: boolean) {
    Stack({ alignContent: Alignment.Center }) {
      if (output.image && this.artifactUrl(output).length > 0) {
        this.RemoteImage(this.artifactUrl(output), contain ? ImageFit.Contain : ImageFit.Cover)

      } else if (output.video && this.artifactUrl(output).length > 0) {
        // 视频首帧：抽到帧就画 PixelMap，抽不到自动退回哑光占位（点击行为在外层 Stack）。 
        VideoThumb({ url: this.artifactUrl(output), isDark: this.isDark, hint: '点击播放' })
      } else {
        Text('该类型暂不支持内置预览，可下载后用系统应用打开。')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .padding(16)
      }
    }
    .width('100%')
    .height(mediaHeight)
    .borderRadius(16)
    .clip(true)
    .backgroundColor('#0E0F14')
    .border({ width: 1, color: this.c().border })
    .onClick(() => {
      if (this.artifactUrl(output).length > 0 && (output.image || output.video)) {
        this.openPreview(output);
      }
    })
  }

  /** 产物行：同 Android ArtifactRow —— 文件名、`类型 · 格式`、190 高媒体位、36 高下载按钮。 */
  @Builder
  ArtifactCard(output: BridgeOutput) {
    Column({ space: 8 }) {
      Text(output.displayName.length > 0 ? output.displayName : output.filename)
        .fontSize(15)
        .fontWeight(600)
        .fontColor(this.c().text)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Text(this.artifactMetaLine(output))
        .fontSize(10)
        .fontFamily('monospace')
        .letterSpacing(0.5)
        .fontColor(this.c().textDim)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      if (this.artifactUrl(output).length === 0) {
        Text('未连接 ComfyUI，无法预览或下载。')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .width('100%')
      } else if (output.image || output.video) {
        this.ArtifactMedia(output, 190, false)
      } else if (output.audio) {
        AudioPlayer({ url: this.artifactUrl(output), isDark: this.isDark })
          .width('100%')
          .height(100)
      } else {
        Text('该类型暂不支持内置预览，可下载后用系统应用打开。')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .width('100%')
      }

      // 失败时只留一个「重试」（ghost），不再同时出现第二个重试按钮。 
      if (this.downloadFailedKey === this.artifactKey(output)) {
        Row({ space: 8 }) {
          Text(`下载失败：${this.downloadErrorLine()}`)
            .fontSize(12)
            .lineHeight(17)
            .fontColor(this.c().err)
            .layoutWeight(1)
          this.GhostAction('重试', this.downloadingKey.length === 0, () => this.download(output))
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      } else {
        Row() {
          this.ArtifactActionButton(
            this.downloadingKey === this.artifactKey(output) ? '下载中…' : this.artifactActionLabel(output),
            this.downloadingKey.length === 0 && this.artifactUrl(output).length > 0,
            () => this.download(output),
          )
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(12)
    .backgroundColor(this.c().card)
    .borderRadius(16)
    .border({ width: 1, color: this.c().border })
  }

  /** 预览态：返回 + 文件名/ meta + 分享 + 关闭，媒体区 16 圆角裁剪。 */
  @Builder
  ArtifactPreview() {
    Row({ space: 4 }) {
      this.GhostAction('返回', true, () => {
        this.previewOpen = false;
        this.previewError = false;
      })
      Column({ space: 2 }) {
        Text(this.previewOutput.displayName.length > 0
          ? this.previewOutput.displayName : this.previewOutput.filename)
          .fontSize(15)
          .fontWeight(600)
          .fontColor(this.c().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(`${this.taskLabel(this.artifactTask)} · ${this.artifactMetaLine(this.previewOutput)}`)
          .fontSize(10)
          .fontFamily('monospace')
          .fontColor(this.c().textDim)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text('来自用户 ComfyUI')
          .fontSize(9)
          .fontColor(this.c().textDim)
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 4, right: 4 })

      if (this.artifactUrl(this.previewOutput).length > 0) {
        this.PanelTextAction('分享', false, () => this.shareArtifact(this.previewOutput))
      }
      this.PanelTextAction('关闭', true, () => this.closeArtifacts())
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)

    if (this.artifactCrossNotice.length > 0) {
      Text(this.artifactCrossNotice)
        .fontSize(10.5)
        .fontColor(this.c().ok)
        .padding({ left: 4, right: 4, top: 2, bottom: 2 })
        .width('100%')
    }

    Column() {
      if (this.artifactUrl(this.previewOutput).length === 0) {
        Column() {
          Text('未连接 ComfyUI，无法预览。')
            .fontSize(12.5)
            .fontColor(this.c().textMuted)
        }
        .padding(16)
        .backgroundColor(this.c().card)
        .borderRadius(16)
        .border({ width: 1, color: this.c().border })
      } else if (this.previewOutput.image) {
        if (this.previewError) {
          Text('图片预览失败，可能是网络中断或服务端返回了错误。')
            .fontSize(12.5)
            .fontColor(this.c().textMuted)
            .padding(24)
        } else {
          Column() {
            this.RemoteImage(this.artifactUrl(this.previewOutput), ImageFit.Contain)
          }
          .width('100%')
          // 双指缩放 + 放大后拖动；双击复位。
          .scale({ x: this.previewScale, y: this.previewScale })
          .translate({ x: this.previewOffsetX, y: this.previewOffsetY })
          .gesture(
            GestureGroup(GestureMode.Parallel,
              PinchGesture()
                .onActionStart(() => {
                  this.previewBaseScale = this.previewScale;
                })
                .onActionUpdate((event: GestureEvent) => {
                  this.previewScale = Math.min(6, Math.max(1, this.previewBaseScale * event.scale));
                  if (this.previewScale <= 1.01) {
                    this.previewOffsetX = 0;
                    this.previewOffsetY = 0;
                  }
                }),
              PanGesture()
                .onActionStart(() => {
                  this.previewBaseX = this.previewOffsetX;
                  this.previewBaseY = this.previewOffsetY;
                })
                .onActionUpdate((event: GestureEvent) => {
                  if (this.previewScale > 1.01) {
                    this.previewOffsetX = this.previewBaseX + event.offsetX;
                    this.previewOffsetY = this.previewBaseY + event.offsetY;
                  }
                }),
              TapGesture({ count: 2 })
                .onAction(() => {
                  this.previewScale = 1;
                  this.previewOffsetX = 0;
                  this.previewOffsetY = 0;
                }),
            ),
          )
        }
      } else if (this.previewOutput.video) {
        // 首帧之上保留播放按钮；点按钮才切到内嵌播放器（按钮随之消失）。
        if (this.videoInlineKey === this.artifactUrl(this.previewOutput)) {
          VideoPlayer({ url: this.artifactUrl(this.previewOutput), isDark: this.isDark })
            .width('100%')
            .height('100%')
        } else {
          Stack({ alignContent: Alignment.Center }) {
            VideoThumb({ url: this.artifactUrl(this.previewOutput), isDark: this.isDark, hint: '' })
              .width('100%')
              .height('100%')
            this.PlayBadge()
          }
          .width('100%')
          .height('100%')
          .onClick(() => {
            this.videoInlineKey = this.artifactUrl(this.previewOutput);
          })
        }
      } else if (this.previewOutput.audio) {
        AudioPlayer({ url: this.artifactUrl(this.previewOutput), isDark: this.isDark })
          .width('100%')
          .height(120)
      } else {
        Text('该类型暂不支持内置预览，请下载后打开。')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .padding(24)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor('#0E0F14')
    .borderRadius(16)
    .clip(true)
    .border({ width: 1, color: this.c().border })


    if (this.downloadNotice.length > 0 &&
      this.downloadFailedKey !== this.artifactKey(this.previewOutput)) {
      Text(this.downloadNotice)
        .fontSize(11)
        .fontColor(this.downloadNoticeColor())
        .width('100%')
    }

    // 和列表行一致：失败时只留一个 ghost「重试」，不再叠一个渐变下载按钮。 
    if (this.downloadFailedKey === this.artifactKey(this.previewOutput)) {
      Row({ space: 8 }) {
        Text(`下载失败：${this.downloadErrorLine()}`)
          .fontSize(12)
          .lineHeight(17)
          .fontColor(this.c().err)
          .layoutWeight(1)
        this.GhostAction('重试', this.downloadingKey.length === 0, () => this.download(this.previewOutput))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    } else {
      Row({ space: 8 }) {
        if (this.artifactGroups().length > 1 || this.artifactTask.outputRefs.length > 1) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Text('‹')
              .fontSize(26)
              .fontColor(this.previewCanPrev ? this.c().text : this.c().textDim)
              .translate({ y: -2 })
          }
          .width(44)
          .height(44)
          .backgroundColor(this.c().cardStrong)
          .borderRadius(22)
          .border({ width: 1, color: this.c().border })
          .opacity(this.previewCanPrev ? 1 : 0.45)
          .onClick(() => this.switchPreview(-1))

          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Text('›')
              .fontSize(26)
              .fontColor(this.previewCanNext ? this.c().text : this.c().textDim)
              .translate({ y: -2 })
          }
          .width(44)
          .height(44)
          .backgroundColor(this.c().cardStrong)
          .borderRadius(22)
          .border({ width: 1, color: this.c().border })
          .opacity(this.previewCanNext ? 1 : 0.45)
          .onClick(() => this.switchPreview(1))

          Text(`${this.currentPreviewIndex() + 1} / ${this.artifactTask.outputRefs.length}`)
            .fontSize(10)
            .fontFamily('monospace')
            .fontColor(this.c().textDim)
        }
        this.ArtifactActionButton(
          this.downloadingKey === this.artifactKey(this.previewOutput)
            ? '下载中…' : this.artifactActionLabel(this.previewOutput),
          this.downloadingKey.length === 0 && this.artifactUrl(this.previewOutput).length > 0,
          () => this.download(this.previewOutput),
        )
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .alignItems(VerticalAlign.Center)
    }
  }

  /**
   * 产物面板：玻璃底（dialog 0.88/0.84 + 22 圆角 + 1px borderStrong）浮在页面同一层光晕上， 
   * 列表 / 预览 / 空态三态同 Android ArtifactDialog。 
   */
  @Builder
  ArtifactPanel() {
    Column() {
      Column({ space: 8 }) {
        if (this.previewOpen) {
          // 单张产物预览：0.92→1 的缩放 + 淡入，和面板列表区分开。
          Column() {
            this.ArtifactPreview()
          }
          .width('100%')
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          .transition(TransitionEffect.OPACITY
            .combine(TransitionEffect.scale({ x: 0.92, y: 0.92 }))
            .animation({ duration: 220, curve: Curve.EaseOut }))
        } else {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text('产物')
                .fontSize(15)
                .fontWeight(600)
                .letterSpacing(-0.2)
                .fontColor(this.c().text)
                .maxLines(1)
              Text(this.taskLabel(this.artifactTask))
                .fontSize(10)
                .fontFamily('monospace')
                .fontColor(this.c().textDim)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text('来自用户 ComfyUI')
                .fontSize(9)
                .fontColor(this.c().textDim)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            this.PanelTextAction('关闭', true, () => this.closeArtifacts())
          }
          .width('100%')
          .padding({ left: 2, right: 0, top: 2, bottom: 4 })
          .alignItems(VerticalAlign.Center)

          if (this.downloadNotice.length > 0 && this.downloadFailedKey.length === 0) {
            Text(this.downloadNotice)
              .fontSize(11)
              .fontColor(this.downloadNoticeColor())
              .width('100%')
          }

          if (this.artifactTask.outputRefs.length === 0) {
            Column() {
              Text('该任务没有产物。')
                .fontSize(12.5)
                .fontColor(this.c().textMuted)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(16)
            .backgroundColor(this.c().card)
            .borderRadius(16)
            .border({ width: 1, color: this.c().border })
          } else {
            Scroll() {
              Column({ space: 10 }) {
                ForEach(this.artifactTask.outputRefs, (output: BridgeOutput) => {
                  this.ArtifactCard(output)
                }, (output: BridgeOutput) => this.artifactKey(output))
              }
              .width('100%')
            }
            .layoutWeight(1)
            .width('100%')
            .align(Alignment.Top)
            .scrollBar(BarState.Off)
          }
        }
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .backgroundColor(this.glassPanelColor())
      .borderRadius(22)
      .border({ width: 1, color: this.c().borderStrong })
    }
    .width('100%')
    .height('100%')
    .padding({
      left: 8,
      right: 8,
      top: 8 + px2vp(this.statusBarPx),
      bottom: 8 + px2vp(this.navBarPx),
    })
  }

  @Builder
  SubmitConfirmDialog() {
    Column() {
      Column({ space: 10 }) {
        Text('提交前确认')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.c().text)
        Text('以下提示不会阻止提交：')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .width('100%')
        ForEach(this.confirmWarnings, (warning: string, index: number) => {
          Text(`· ${warning}`)
            .fontSize(11.5)
            .lineHeight(17)
            .fontColor(this.c().warn)
            .width('100%')
        }, (warning: string, index: number) => `${index}:${warning}`)
        Row({ space: 8 }) {
          Button('取消')
            .fontSize(12.5)
            .fontColor(this.c().textMuted)
            .height(38)
            .padding({ left: 16, right: 16 })
            .borderRadius(12)
            .backgroundColor(this.c().card)
            .border({ width: 1, color: this.c().borderStrong })
            .onClick(() => this.cancelSubmitConfirm())
          Button('仍然提交')
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.c().accentInk)
            .height(38)
            .padding({ left: 16, right: 16 })
            .borderRadius(12)
            .backgroundColor(Color.Transparent)
            .linearGradient({ angle: 120, colors: Spectrum.gradientColors(this.c()) })
            .onClick(() => this.confirmSubmit())
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
      }
      .padding(18)
      .width('84%')
      .alignItems(HorizontalAlign.Start)
      .backgroundColor(this.c().dialog)
      .borderRadius(18)
      .border({ width: 1, color: this.c().borderStrong })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#66000000')
  }

  /**
   * 关闭关键节点前的确认框，对应 Android 的 BypassConfirm + SpectrumDialog。 
   *
   * 只有共享层判定 `breaking` 才会走到这里：提示语固定，原因逐字显示共享层给的 
   * `reason`（宿主不自己编原因）。取消 = 什么都不改，节点仍然启用。 
   */
  @Builder
  BypassConfirmDialog() {
    Column() {
      Column({ space: 10 }) {
        Text('关闭节点')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.c().text)
        Text('关闭该节点可能导致工作流无法运行，是否确认关闭')
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.c().textMuted)
          .width('100%')
        if (this.bypassConfirmReason.length > 0) {
          Text(this.bypassConfirmReason)
            .fontSize(11)
            .lineHeight(16)
            .fontColor(this.c().err)
            .width('100%')
        }
        Row({ space: 8 }) {
          Button('取消')
            .fontSize(12.5)
            .fontColor(this.c().textMuted)
            .height(38)
            .padding({ left: 16, right: 16 })
            .borderRadius(12)
            .backgroundColor(this.c().card)
            .border({ width: 1, color: this.c().borderStrong })
            .onClick(() => this.cancelNodeBypass())
          Button('仍要关闭')
            .fontSize(12.5)
            .fontColor(this.c().err)
            .height(38)
            .padding({ left: 16, right: 16 })
            .borderRadius(12)
            .backgroundColor(this.c().errSoft)
            .border({ width: 1, color: this.c().err })
            .onClick(() => this.confirmNodeBypass())
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
      }
      .padding(18)
      .width('84%')
      .alignItems(HorizontalAlign.Start)
      .backgroundColor(this.c().dialog)
      .borderRadius(18)
      .border({ width: 1, color: this.c().borderStrong })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#66000000')
  }

  private firePromptConfirm(): void {
    const action = this.promptConfirmAction;
    this.promptConfirmOpen = false;
    this.promptDanger = false;
    action();
  }

  /** 统一确认弹窗入口：标题 + 正文 + 主按钮（可标红）。 */
  private openPromptConfirm(
    title: string,
    message: string,
    primary: string,
    danger: boolean,
    action: () => void,
  ): void {
    this.promptTitle = title;
    this.promptMessage = message;
    this.promptPrimary = primary;
    this.promptDanger = danger;
    this.promptConfirmAction = action;
    this.promptConfirmOpen = true;
  }

  /** 主机工作流更新提示：稍后保留当前缓存，刷新接受主机版本。 */
  @Builder
  WorkflowUpdateDialog() {
    Column() {
      Column({ space: 10 }) {
        Text('主机工作流已更新')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.c().text)
          .width('100%')
        Text('检测到主机上的工作流结构发生变化' +
          ((this.workflow.updateReasons ?? []).length > 0
            ? `（${(this.workflow.updateReasons ?? []).join('、')}）` : '') +
          '。刷新会重新加载工作流，但保留当前参数、节点开关和图选择中仍然有效的修改。')
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.c().textMuted)
          .width('100%')
        Row({ space: 8 }) {
          Text('稍后')
            .fontSize(12.5)
            .fontColor(this.c().textMuted)
            .padding({ left: 16, right: 16, top: 9, bottom: 9 })
            .backgroundColor(this.c().card)
            .borderRadius(12)
            .border({ width: 1, color: this.c().borderStrong })
            .onClick(() => this.bridge.dismissWorkflowUpdate())
          Text('刷新')
            .fontSize(12.5)
            .fontColor(this.c().accentInk)
            .padding({ left: 16, right: 16, top: 9, bottom: 9 })
            .backgroundColor(this.c().accent)
            .borderRadius(12)
            .onClick(() => this.bridge.acceptWorkflowUpdate())
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
      }
      .padding(18)
      .width('86%')
      .alignItems(HorizontalAlign.Start)
      .backgroundColor(this.c().dialog)
      .borderRadius(18)
      .border({ width: 1, color: this.c().borderStrong })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#66000000')
    .position({ x: 0, y: 0 })
  }

  /**
   * 应用内唯一的确认弹窗样式：标题 + 正文 + 取消/主按钮。
   * 取消任务、关闭节点、提交前确认、恢复默认参数都复用它。
   */
  @Builder
  PromptConfirm() {
    Column() {
      Column({ space: 10 }) {
        Text(this.promptTitle)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.c().text)
          .width('100%')
        Text(this.promptMessage)
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.c().textMuted)
          .width('100%')
        Row({ space: 8 }) {
          Button('取消')
            .fontSize(12.5)
            .fontColor(this.c().textMuted)
            .height(38)
            .padding({ left: 16, right: 16 })
            .borderRadius(12)
            .backgroundColor(this.c().card)
            .border({ width: 1, color: this.c().borderStrong })
            .onClick(() => {
              this.promptConfirmOpen = false;
            })
          if (this.promptDanger) {
            Button(this.promptPrimary)
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.c().err)
              .height(38)
              .padding({ left: 16, right: 16 })
              .borderRadius(12)
              .backgroundColor(this.c().errSoft)
              .border({ width: 1, color: this.c().err })
              .onClick(() => this.firePromptConfirm())
          } else {
            Button(this.promptPrimary)
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.c().accentInk)
              .height(38)
              .padding({ left: 16, right: 16 })
              .borderRadius(12)
              .backgroundColor(Color.Transparent)
              .linearGradient({ angle: 120, colors: Spectrum.gradientColors(this.c()) })
              .onClick(() => this.firePromptConfirm())
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
      }
      .padding(18)
      .width('84%')
      .alignItems(HorizontalAlign.Start)
      .backgroundColor(this.c().dialog)
      .borderRadius(18)
      .border({ width: 1, color: this.c().borderStrong })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#66000000')
  }

  private aiStateJson(): string {
    const grouped = new Map<string, string[]>();
    this.edits.forEach((value: string | number | boolean | null, key: string) => {
      const split = key.split('\u0000');
      if (split.length !== 2) {
        return;
      }
      const list = grouped.get(split[0]) ?? [];
      list.push(`${JSON.stringify(split[1])}:${JSON.stringify(value)}`);
      grouped.set(split[0], list);
    });
    const overrides: string[] = [];
    grouped.forEach((fields: string[], nodeId: string) => {
      overrides.push(`${JSON.stringify(nodeId)}:{${fields.join(',')}}`);
    });
    const graphs = this.graphIds.length > 0 ? JSON.stringify(this.graphIds) : 'null';
    return `{"overrides":{${overrides.join(',')}},"bypassed":${JSON.stringify(this.bypassedIds)},` +
      `"enabled":${JSON.stringify(this.enabledIds)},"graphs":${graphs}}`;
  }

  private aiViewJson(): string {
    const nodes: string[] = [];
    this.view.nodes.forEach((node: WorkflowNodeView) => {
      const fields: string[] = [];
      node.fields.forEach((field: WorkflowFieldView) => {
        fields.push(
          `{"name":${JSON.stringify(field.inputName)},"type":${JSON.stringify(field.type)},` +
          `"value":${JSON.stringify(field.value)},"editable":${field.widget && !field.linked}}`,
        );
      });
      nodes.push(
        `{"id":${node.id},"class":${JSON.stringify(node.type)},` +
        `"title":${JSON.stringify(node.title ?? node.displayName)},` +
        `"enabled":${node.enabled},"reachable":${node.reachable},"fields":[${fields.join(',')}]}`,
      );
    });
    const graphs: string[] = [];
    this.view.graphs.forEach((graph: WorkflowGraphView) => {
      graphs.push(
        `{"id":${JSON.stringify(graph.id)},"title":${JSON.stringify(graph.title)},` +
        `"selected":${this.graphIds.includes(graph.id)}}`,
      );
    });
    return `{"path":${JSON.stringify(this.selectedPath)},"nodes":[${nodes.join(',')}],` +
      `"graphs":[${graphs.join(',')}],"state":${this.aiStateJson()}}`;
  }

  /** 按 key 取当前显示值；AI 用它检测「用户期间改过」与生成撤销补丁。 */
  private aiFieldValues(keysJson: string): string {
    let keys: string[] = [];
    try {
      keys = JSON.parse(keysJson) as string[];
    } catch (err) {
      return '{}';
    }
    const wanted = new Set<string>(keys);
    const out: Record<string, string> = {};
    this.view.nodes.forEach((node: WorkflowNodeView) => {
      node.fields.forEach((field: WorkflowFieldView) => {
        const key = `${node.id}.${field.inputName}`;
        if (wanted.has(key)) {
          out[key] = this.fieldText(field);
        }
      });
    });
    return JSON.stringify(out);
  }

  /** 最近任务摘要：AI 提交后用它确认真实结果，而不是凭空说"已完成"。 */
  private async aiTaskSummary(waitSeconds: number): Promise<string> {
    const deadline = Date.now() + Math.min(Math.max(waitSeconds, 0), 120) * 1000;
    let list: BridgeTask[] = [];
    while (true) {
      list = this.tasks.slice(0, 3);
      const active = list.some((task: BridgeTask) =>
        task.state === 'Running' || task.state === 'Queued' || task.state === 'Submitting');
      if (!active || Date.now() >= deadline) {
        break;
      }
      await new Promise<void>((resolve) => {
        setTimeout(() => resolve(), 1500);
      });
    }
    const items: string[] = list.map((task: BridgeTask) => {
      const outputs: string[] = task.outputRefs.slice(0, 4).map((ref: BridgeOutput) =>
        `{"filename":${JSON.stringify(ref.filename)},"type":${JSON.stringify(ref.type)}}`);
      return `{"id":${JSON.stringify(task.id)},"state":${JSON.stringify(task.state)},"percent":${task.percent},` +
        `"error":${JSON.stringify(task.error ?? '')},"outputs":[${outputs.join(',')}]}`;
    });
    return `[${items.join(',')}]`;
  }

  private aiApplyProposal(proposalJson: string): AiApplyOutcome {
    const view = this.aiViewJson();
    const body = view.substring(0, view.length - 1) + `,"proposal":${proposalJson}}`;
    const raw = this.bridge.aiApply(body);
    const result = JSON.parse(raw) as AiBridgeResult;
    if (!result.ok) {
      const errors: string[] = result.errors ?? [];
      if (errors.length === 0 && result.message !== undefined) {
        errors.push(result.message);
      }
      return { ok: false, errors: errors, changes: [], openWorkflow: '', editCount: 0 };
    }
    const edits = result.edits ?? [];
    edits.forEach((edit: AiBridgeEdit) => {
      this.edits.set(`${edit.node}\u0000${edit.input}`, edit.value);
    });
    this.bypassedIds = result.bypassed ?? [];
    this.enabledIds = result.enabled ?? [];
    const graphs = result.graphs;
    if (graphs !== null && graphs !== undefined) {
      this.graphIds = graphs;
    }
    this.editTick++;
    this.persistSession();
    const open = result.openWorkflow ?? '';
    if (open.length > 0) {
      this.openWorkflow(open, open);
    }
    this.refreshView(false);
    return { ok: true, errors: [], changes: result.changes ?? [], openWorkflow: open, editCount: edits.length };
  }

  private aiSubmit(): boolean {
    if (!this.running || !this.view.canSubmit) {
      return false;
    }
    // AI 提交是用户在聊天里点过「应用并提交」的显式动作：直接提交，
    // 不能再弹「提交前确认」——那个对话框会被 AI 面板挡在后面，
    // 用户退出聊天时才看到，而且此时其实并没有提交。
    this.confirmOpen = false;
    this.confirmWarnings = [];
    this.confirmPrompt = '';
    this.submitWorkflow(true);
    return true;
  }

  private aiScopeLabel(): string {
    if (this.aiScopeAll) {
      return '全部工作流';
    }
    const count = this.aiScope.length > 0 ? this.aiScope.length : 1;
    return `已选 ${count} 个`;
  }

  private aiSummaryJson(): string {
    const nodes: string[] = [];
    let reachable = 0;
    this.view.nodes.forEach((node: WorkflowNodeView) => {
      if (node.reachable) {
        reachable++;
      }
      let graphId = '';
      this.view.graphs.forEach((graph: WorkflowGraphView) => {
        if (graph.nodeIds.includes(node.id)) {
          graphId = graph.id;
        }
      });
      nodes.push(`{"id":${node.id},"class":${JSON.stringify(node.type)},"title":${JSON.stringify(node.title ?? node.displayName)},"enabled":${node.enabled},"reachable":${node.reachable},"graph":${JSON.stringify(graphId)}}`);
    });
    return `{"path":${JSON.stringify(this.selectedPath)},"graphs":${this.aiGraphsJson()},"counts":{"nodes":${this.view.nodes.length},"reachable":${reachable}},"nodeIndex":[${nodes.join(',')}]}`;
  }

  private aiGraphsJson(): string {
    const items: string[] = [];
    this.view.graphs.forEach((graph: WorkflowGraphView) => {
      items.push(`{"id":${JSON.stringify(graph.id)},"title":${JSON.stringify(graph.title)},"selected":${this.graphIds.includes(graph.id)},"nodeCount":${graph.nodeIds.length}}`);
    });
    return `{"graphs":[${items.join(',')}]}`;
  }

  private aiNodesJson(args: string): string {
    let needle = '';
    let limit = 40;
    try {
      const probe = JSON.parse(args) as NodeQueryProbe;
      needle = (probe.query ?? '').toLowerCase();
      limit = probe.limit ?? 40;
    } catch (err) {
    }
    const items: string[] = [];
    this.view.nodes.forEach((node: WorkflowNodeView) => {
      if (items.length >= limit) {
        return;
      }
      const title = node.title ?? node.displayName;
      if (needle.length > 0 &&
        !title.toLowerCase().includes(needle) &&
        !node.type.toLowerCase().includes(needle) &&
        `${node.id}` !== needle) {
        return;
      }
      let graphId = '';
      this.view.graphs.forEach((graph: WorkflowGraphView) => {
        if (graph.nodeIds.includes(node.id)) {
          graphId = graph.id;
        }
      });
      items.push(`{"id":${node.id},"class":${JSON.stringify(node.type)},"title":${JSON.stringify(title)},"enabled":${node.enabled},"reachable":${node.reachable},"graph":${JSON.stringify(graphId)}}`);
    });
    return `{"nodes":[${items.join(',')}]}`;
  }

  private aiNodeJson(args: string): string {
    let id = -1;
    try {
      const probe = JSON.parse(args) as NodeIdProbe;
      id = probe.id ?? -1;
    } catch (err) {
    }
    const node = this.view.nodes.find((item: WorkflowNodeView) => item.id === id);
    if (node === undefined) {
      return '{"ok":false,"error":"节点不存在"}';
    }
    const fields: string[] = [];
    node.fields.forEach((field: WorkflowFieldView) => {
      const origin = field.fromNodeId !== undefined ? `,"fromNode":${field.fromNodeId},"fromSlot":${field.fromSlot ?? 0}` : '';
      fields.push(`{"name":${JSON.stringify(field.inputName)},"type":${JSON.stringify(field.type)},"value":${JSON.stringify(field.value)},"editable":${field.widget && !field.linked}${origin}}`);
    });
    return `{"id":${node.id},"class":${JSON.stringify(node.type)},"title":${JSON.stringify(node.title ?? node.displayName)},"fields":[${fields.join(',')}]}`;
  }

  private aiHostInstance: PageAiHost | null = null;

  private registerAiHost(): void {
    // 必须复用同一个宿主实例：循环里捕获的是这个对象，换新的会被
    // executeTool 的 this.host !== host 判断当成「工作流已关闭」。
    if (this.aiHostInstance === null) {
      this.aiHostInstance = new PageAiHost();
    }
    const host = this.aiHostInstance;
    host.buildViewJson = () => this.aiViewJson();
    host.stateJson = () => this.aiStateJson();
    host.fieldValues = (keysJson: string) => this.aiFieldValues(keysJson);
    host.taskSummary = (waitSeconds: number) => this.aiTaskSummary(waitSeconds);
    host.applyProposal = (proposal: string) => this.aiApplyProposal(proposal);
    host.submit = () => this.aiSubmit();
    host.openWorkflow = (path: string) => {
      this.openWorkflow(path, path);
      return true;
    };
    host.availableWorkflows = () => {
      const all: string[] = [];
      const entries = this.catalog.entries ?? [];
      entries.forEach((entry: CatalogEntry) => all.push(entry.path));
      if (this.aiScopeAll) {
        return all;
      }
      const picked = this.aiScope.filter((path: string) => all.includes(path));
      return picked.length > 0 ? picked : [this.selectedPath];
    };
    host.currentWorkflow = () => this.selectedPath;
    host.queryGraphs = () => this.aiGraphsJson();
    host.queryNodes = (args: string) => this.aiNodesJson(args);
    host.queryNode = (args: string) => this.aiNodeJson(args);
    host.digestJson = () => this.aiSummaryJson();
    host.promptGuide = () => this.aiPromptGuide();
    this.ai.host = host;
  }

  private loadAiFields(): void {
    this.aiBaseUrl = this.ai.config.baseUrl;
    this.aiModel = this.ai.config.model;
    this.aiKey = this.ai.config.apiKey;
    this.aiAutoSubmit = this.ai.config.autoSubmit;
    this.aiProviderIndex = this.matchAiProvider(this.ai.config.baseUrl);
    this.aiMaxRounds = this.ai.roundLimit();
    this.aiModelCompression = this.ai.config.modelCompression === true;
    this.syncAi();
  }

  /**
   * 选图：只在本机编码（vision 给模型看、bytes 留待上传），不直接上传。
   *
   * AI 不能自己打开相册，所以由用户选图；要不要上传到 ComfyUI、传哪张，由 AI 在
   * 真正要把图写进节点时用 upload_image 决定——只在服务器上留用得上的图。
   */
  private async aiAttachImage(): Promise<void> {
    if (this.aiBusy || this.aiAttachBusy) {
      return;
    }
    this.aiAttachBusy = true;
    this.pickerActive = true;
    this.skipNextAppear = true;
    try {
      const picked: PickedImage[] = await this.imageUploader.pickMany(
        Math.max(1, 4 - this.aiAttachments.length),
      );
      if (picked.length === 0) {
        return;
      }
      const added: AiImage[] = [];
      this.aiUploading = true;
      this.syncAi();
      for (const item of picked) {
        // 只在本地编码：dataUrl 给模型看，bytes 就是长边 2048 的待上传字节。
        const dataUrl = await this.imageUploader.visionDataUrl(item.bytes, item.filename);
        added.push({ name: item.filename, dataUrl: dataUrl, uploadBytes: item.bytes });
      }
      if (added.length > 0) {
        this.aiAttachments = [...this.aiAttachments, ...added].slice(0, 4);
        this.ai.error = '';
      }
      this.syncAi();
    } catch (err) {
      this.ai.error = this.errorText(err);
      this.syncAi();
    } finally {
      this.aiAttachBusy = false;
      this.aiUploading = false;
      this.pickerActive = false;
    }
  }

  /** 权限开关：每次改动先看 diff，还是让 AI 直接改并提交。 */
  private toggleAiAutoSubmit(): void {
    const current = this.ai.config;
    const next: AiConfig = {
      baseUrl: current.baseUrl,
      model: current.model,
      apiKey: current.apiKey,
      enabled: current.enabled,
      autoSubmit: !current.autoSubmit,
      maxRounds: current.maxRounds ?? 8,
    };
    this.ai.saveConfig(next);
    this.aiAutoSubmit = next.autoSubmit;
    this.syncAi();
  }

  /** 工具结果是给模型看的中转消息，不进聊天气泡。 */
  private aiVisibleMessages(): AiChatMessage[] {
    return this.aiMessages.filter((message: AiChatMessage) => !isToolResult(message.content));
  }

  /**
   * 从助手回复里挑出 `#节点号`，渲染成「定位 #id」按钮。
   *
   * 不新增工具：模型本来就会在解释里写 `#517`，直接把它变成可点入口，
   * 比再让它调一次工具更省一轮，也不会因为工具被服务端拒而失效。
   */
  private aiNodeRefs(text: string): number[] {
    const ids: number[] = [];
    const matches: RegExpMatchArray | null = text.match(/#(\d+)/g);
    if (matches === null) {
      return ids;
    }
    for (let i = 0; i < matches.length && ids.length < 4; i++) {
      const id: number = parseInt(matches[i].substring(1), 10);
      if (id > 0 && ids.indexOf(id) < 0) {
        ids.push(id);
      }
    }
    return ids;
  }

  /**
   * 当前工作流的生成模型 + 它的提示词写法。
   *
   * 模型家族从工作流路径、节点类型和加载器字段值里推（ComfyUI 的文件名五花八门，
   * 关键词比白名单稳）；顺便把 text/prompt 字段的 id 告诉模型，省得它新建节点。
   */
  private aiPromptGuide(): string {
    const tokens: string[] = [this.selectedPath, this.view.name];
    const promptFields: string[] = [];
    this.view.nodes.forEach((node: WorkflowNodeView) => {
      tokens.push(node.type);
      node.fields.forEach((field: WorkflowFieldView) => {
        const name: string = field.inputName.toLowerCase();
        const isLoader: boolean = name.indexOf('ckpt') >= 0 || name.indexOf('unet') >= 0 ||
          name.indexOf('checkpoint') >= 0 || name.indexOf('model') >= 0 ||
          name.indexOf('lora') >= 0 || name.indexOf('vae') >= 0;
        if (isLoader && field.value !== null) {
          tokens.push(field.value.toString());
        }
        if (field.widget && (name === 'text' || name === 'prompt' || name === 'positive')) {
          promptFields.push(`#${node.id}.${field.inputName}`);
        }
      });
    });
    const key: string = aiDetectGenModel(tokens.join(' '));
    const guide: string = aiGenerationGuide(key);
    const where: string = promptFields.length > 0
      ? `\n本工作流的提示词字段：${promptFields.slice(0, 6).join('、')}（直接改这些，不要新建节点）。`
      : '';
    return guide + where;
  }

  /** 把 AI 会话里会被界面读到的字段搬进 @State；见 aiMessages 处的说明。 */
  private syncAi(): void {
    // 不再在这里 bump：bump 会回调 changeSink，而 sink 就是本方法，nest 两层没意义。
    this.aiMessages = [...this.ai.messages];
    this.aiActions = [...this.ai.actions];
    this.aiBusy = this.ai.busy;
    this.aiActivity = this.ai.activity;
    this.aiStreaming = this.ai.streamingText.length > 0 ? this.ai.streamingText : this.ai.streamingReasoning;
    this.aiTrace = [...this.ai.trace];
    this.aiError = this.ai.error;
    this.aiTokens = this.ai.tokens;
    this.aiPending = this.ai.pending;
    this.aiQuestion = this.ai.question;
    this.aiCanUndo = this.ai.canUndo;
    this.aiQuestionText = this.ai.question !== null ? this.ai.question.question : '';
    this.aiQuestionOptions = this.ai.question !== null ? this.ai.question.options : [];
    this.aiSessions = this.ai.sessionInfos();
    this.syncDotTimer();
    this.keepBottom();
  }

  /**
   * 有新内容就把视图跟到底；用户上滑过就不打扰他。
   *
   * 用 setTimeout 等一帧：新气泡还没参与布局时 scrollEdge 会停在上一次的高度，
   * 看起来就像"没滚"。同时标记这次是自己滚的，别让 onScrollStart 把跟随关掉。
   */
  private keepBottom(): void {
    // 流式文本增长也要跟着滚，否则新内容长在视口外，看起来像「没在生成」。
    const sig = `${this.aiMessages.length}:${this.aiActions.length}:${this.aiBusy ? 1 : 0}:${this.aiStreaming.length}`;
    if (sig === this.aiContentSig) {
      return;
    }
    this.aiContentSig = sig;
    if (!this.aiStickBottom) {
      return;
    }
    setTimeout(() => {
      if (!this.aiStickBottom) {
        return;
      }
      this.aiScrollingSelf = true;
      this.aiScroll.scrollEdge(Edge.Bottom);
      setTimeout(() => {
        this.aiScrollingSelf = false;
      }, 120);
    }, 30);
  }

  /** 只在忙碌时跑：三个点每 220ms 换一次高亮，停下就释放定时器。 */
  private syncDotTimer(): void {
    if (this.aiBusy && this.aiDotTimer === -1) {
      this.aiDotTimer = setInterval(() => {
        this.aiDotPhase = (this.aiDotPhase + 1) % 3;
      }, 220);
    } else if (!this.aiBusy && this.aiDotTimer !== -1) {
      clearInterval(this.aiDotTimer);
      this.aiDotTimer = -1;
      this.aiDotPhase = 0;
    }
  }

  /** 服务商预设：名字、选项列表、按当前地址反查、应用选中项。 */
  private aiProviderName(): string {
    const index: number = this.aiProviderIndex >= 0 && this.aiProviderIndex < AI_PROVIDER_PRESETS.length
      ? this.aiProviderIndex : -1;
    return index >= 0 ? AI_PROVIDER_PRESETS[index].name : '请选择服务商';
  }

  private aiProviderOptions(): SelectOption[] {
    return AI_PROVIDER_PRESETS.map((item: AiProviderPreset) => {
      const option: SelectOption = { value: item.name };
      return option;
    });
  }

  private matchAiProvider(baseUrl: string): number {
    for (let i = 0; i < AI_PROVIDER_PRESETS.length; i++) {
      const preset: AiProviderPreset = AI_PROVIDER_PRESETS[i];
      if (preset.baseUrl.length > 0 && baseUrl.startsWith(preset.baseUrl)) {
        return i;
      }
    }
    return -1;
  }

  private applyAiProvider(index: number): void {
    if (index < 0 || index >= AI_PROVIDER_PRESETS.length) {
      return;
    }
    this.aiProviderIndex = index;
    const preset: AiProviderPreset = AI_PROVIDER_PRESETS[index];
    if (preset.baseUrl.length > 0) {
      this.aiBaseUrl = preset.baseUrl;
      this.aiModel = preset.model;
    }
  }

  /** 服务商菜单：自绘，颜色跟主题走（Select 的弹层底色不可控）。 */
  @Builder
  AiProviderMenu() {
    Scroll() {
      Column({ space: 2 }) {
        ForEach(AI_PROVIDER_PRESETS, (item: AiProviderPreset, index: number) => {
          Text(item.name)
            .fontSize(12)
            .fontColor(index === this.aiProviderIndex ? this.c().accent : this.c().text)
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor(index === this.aiProviderIndex ? this.c().accentSoft : Color.Transparent)
            .borderRadius(8)
            .onClick(() => {
              this.applyAiProvider(index);
              this.aiProviderMenuOpen = false;
            })
        }, (item: AiProviderPreset, index: number) => `${index}:${item.name}`)
      }
      .padding(6)
      .width('100%')
    }
    .constraintSize({ maxHeight: 420 })
    .width(230)
    .scrollBar(BarState.Off)
    .backgroundColor(this.c().dialog)
    .borderRadius(12)
    .border({ width: 1, color: this.c().border })
  }

  private applyHuaweiProfile(profile: HuaweiProfile): void {
    this.huaweiLoggedIn = true;
    this.huaweiNickname = profile.nickname.length > 0 ? profile.nickname : '华为账号用户';
    this.huaweiAvatar = profile.avatarUrl;
    this.huaweiAvatarBroken = false;
  }

  /** 未登录时先完成华为账号登录，再执行敏感动作（打开 AI 面板等）。 */
  private requireHuaweiLogin(action: (() => void) | null): void {
    if (this.huaweiLoggedIn) {
      if (action !== null) {
        action();
      }
      return;
    }
    if (this.huaweiLoginBusy) {
      return;
    }
    this.loginHuawei(action);
  }

  private async loginHuawei(action: (() => void) | null): Promise<void> {
    if (this.huaweiLoggedIn) {
      if (action !== null) {
        action();
      }
      return;
    }
    if (this.huaweiLoginBusy) {
      return;
    }
    this.huaweiLoginBusy = true;
    try {
      const result = await this.huaweiAccount.login(getContext(this) as common.UIAbilityContext);
      if (result.ok && result.profile !== null) {
        this.applyHuaweiProfile(result.profile);
        if (action !== null) {
          action();
        }
      } else if (result.message.length > 0) {
        promptAction.showToast({ message: result.message, duration: 2200 });
      }
    } finally {
      this.huaweiLoginBusy = false;
    }
  }

  private async logoutHuawei(): Promise<void> {
    const context = getContext(this) as common.UIAbilityContext;
    await this.huaweiAccount.revokeAuthorization(context);
    await this.huaweiAccount.clear(context);
    this.huaweiLoggedIn = false;
    this.huaweiNickname = '';
    this.huaweiAvatar = '';
    this.huaweiAvatarBroken = false;
    this.aiOpen = false;
    promptAction.showToast({ message: '已退出华为账号', duration: 1600 });
  }

  private openAiSettings(): void {
    this.aiBaseUrl = this.ai.config.baseUrl;
    this.aiModel = this.ai.config.model;
    this.aiKey = this.ai.config.apiKey;
    this.aiAutoSubmit = this.ai.config.autoSubmit;
    this.aiProviderIndex = this.matchAiProvider(this.ai.config.baseUrl);
    this.aiSettingsOpen = true;
  }

  @Builder
  AiBall() {
    Stack() {
      // 球是半透明渐变：深色主题下用白（强调色压在紫红上几乎看不见），
      // 浅色主题下玻璃发白，改用强调色的深紫。
      this.AiGlyph(28, this.c().isDark ? '#FFFFFF' : this.c().accent, false)
      // 待处理红点：有未确认的改动、待回答的问题或报错时提示用户进去看。
      if (this.aiPending !== null || this.aiQuestion !== null) {
        Circle()
          .width(9)
          .height(9)
          .fill(this.c().err)
          .position({ x: 35, y: 3 })
      }
    }
    .width(46)
    .height(46)
    .borderRadius(23)
    // 和 Android 一样的半透明渐变玻璃。原来用的是 backgroundBlurStyle 材质，
    // 那个材质跟的是**系统**深浅色而不是应用主题：系统浅色 + 应用深色时，
    // 整颗球会渲染成一块灰白色，和页面完全对不上。
    .linearGradient({ angle: 135, colors: this.glassColors() })
    .border({ width: 1, color: '#40FFFFFF' })
    .shadow({ radius: 14, color: 'rgba(0,0,0,0.35)', offsetY: 4 })
    .position({
      x: this.aiBallPX >= 0 ? this.aiBallPX : (this.aiSide === 1 ? this.aiWidth - 58 : 12),
      y: this.aiY * Math.max(0, this.aiHeight - 58),
    })
      .onClick(() => {
        this.requireHuaweiLogin(() => { this.aiOpen = true; });
      })
      .gesture(
        PanGesture()
          .onActionStart(() => {
            this.aiStartX = this.aiBallPX >= 0
              ? this.aiBallPX
              : (this.aiSide === 1 ? this.aiWidth - 58 : 12);
            this.aiStartY = this.aiY * Math.max(0, this.aiHeight - 58);
          })
          .onActionUpdate((event: GestureEvent) => {
            const maxX = Math.max(0, this.aiWidth - 46);
            this.aiBallPX = Math.min(Math.max(0, this.aiStartX + event.offsetX), maxX);
            this.aiY = Math.min(
              0.94,
              Math.max(0.06, (this.aiStartY + event.offsetY) / Math.max(1, this.aiHeight - 46)),
            );
          })
          .onActionEnd(() => {
            this.aiSide = this.aiBallPX > this.aiWidth / 2 ? 1 : 0;
            this.aiBallPX = this.aiSide === 1 ? Math.max(0, this.aiWidth - 58) : 12;
          }),
      )
  }

  /**
   * AI 图标：四角星光晕。
   *
   * 为什么不再写「AI」两个字：20dp 头像里两个字母要么糊成一团、要么得描边才看得清；
   * 星光在任何尺寸下都成立，也是现在大家认「AI」的通用符号。
   *
   * 注意 Path 的 commands 是按 **px** 解析的，不是 vp：实测 26vp 的图标若直接写
   * 0~24 的坐标，只会画出 26px，缩成三分之一。所以先把 24 视口乘上 vp2px(size)/24。
   * （Shape + viewPort 也一样按 px 算，试过，不能用来缩放。）
   *
   * @param single 小尺寸（≤14）只画主星——两颗星缩进 20dp 头像，小的那颗会糊成一个点。
   */
  @Builder
  AiGlyph(size: number, tint: string, single: boolean) {
    Path({ width: size, height: size, commands: this.glyphCommands(size, single) })
      .fill(tint)
      // Path 即使只设了 fill，默认描边也会画出来（黑色）。这里把描边设成透明：
      // 直接用 tint 当描边色的话，1vp 的描边会把四角星的尖角磨圆，看着像颗菱形。
      .stroke('#00000000')
  }

  /** 把 24 视口的坐标按目标尺寸换算成 px 命令串。 */
  private glyphCommands(size: number, single: boolean): string {
    const k: number = vp2px(size) / 24;
    let out: string = this.subPath(single ? GLYPH_STAR_SOLO : GLYPH_STAR_MAIN, k);
    if (!single) {
      out += this.subPath(GLYPH_STAR_CROWN, k);
    }
    return out;
  }

  /** 一段子路径：M 起点，接 4 个 Q。 */
  private subPath(nums: number[], k: number): string {
    let out: string = `M${(nums[0] * k).toFixed(2)} ${(nums[1] * k).toFixed(2)}`;
    for (let i = 2; i < nums.length; i += 4) {
      out += ` Q${(nums[i] * k).toFixed(2)} ${(nums[i + 1] * k).toFixed(2)}`
        + ` ${(nums[i + 2] * k).toFixed(2)} ${(nums[i + 3] * k).toFixed(2)}`;
    }
    return out + ' Z ';
  }

  /** 悬浮球的玻璃色：渐变三段各取 0.55 透明度（0x8C），和 Android 那边一致。 */
  private glassColors(): Array<[string, number]> {
    const c = this.c();
    return [
      [this.glassTint(c.gradientStart), 0.0],
      [this.glassTint(c.gradientMid), 0.55],
      [this.glassTint(c.gradientEnd), 1.0],
    ];
  }

  private glassTint(hex: string): string {
    return '#8C' + hex.substring(1);
  }

  /**
   * 附图按钮的图标：一张画（外框 + 太阳 + 山）。
   *
   * 原来是个「图」字，和旁边「↑」的图形按钮并排时一文字一图形，视觉上不齐，
   * 单字在圆形按钮里也总要靠 padding 硬调。
   *
   * 全部描边、不填充，和 Android 的 AiImageGlyph 同一组 24 视口坐标。
   */
  @Builder
  AiImageGlyph(size: number, tint: string) {
    Path({ width: size, height: size, commands: this.imageCommands(size) })
      .fill('#00000000')
      .stroke(tint)
      .strokeWidth(size / 16)
      .strokeLineJoin(LineJoinStyle.Round)
      .strokeLineCap(LineCapStyle.Round)
  }

  /** 圆角矩形 + 太阳 + 山，坐标同样按 px 换算。 */
  private imageCommands(size: number): string {
    const k: number = vp2px(size) / 24;
    const f = (v: number): string => (v * k).toFixed(2);
    return `M${f(6.2)} ${f(5.2)} L${f(17.8)} ${f(5.2)} Q${f(20.8)} ${f(5.2)} ${f(20.8)} ${f(8.2)}`
      + ` L${f(20.8)} ${f(15.8)} Q${f(20.8)} ${f(18.8)} ${f(17.8)} ${f(18.8)}`
      + ` L${f(6.2)} ${f(18.8)} Q${f(3.2)} ${f(18.8)} ${f(3.2)} ${f(15.8)}`
      + ` L${f(3.2)} ${f(8.2)} Q${f(3.2)} ${f(5.2)} ${f(6.2)} ${f(5.2)} Z`
      + ` M${f(10)} ${f(9.3)} A${f(1.5)} ${f(1.5)} 0 1 0 ${f(7)} ${f(9.3)}`
      + ` A${f(1.5)} ${f(1.5)} 0 1 0 ${f(10)} ${f(9.3)} Z`
      + ` M${f(4.8)} ${f(17.2)} L${f(9.6)} ${f(11.8)} L${f(13.3)} ${f(15.6)}`
      + ` L${f(15.7)} ${f(13.2)} L${f(19.2)} ${f(16.9)}`;
  }

  /** 三个呼吸点：比一行「正在请求模型…」更像在说话。 */
  @Builder
  AiTypingDots() {
    Row({ space: 4 }) {
      ForEach([0, 1, 2], (index: number) => {
        Column()
          .width(4)
          .height(4)
          .borderRadius(2)
          .backgroundColor(this.c().textDim)
          .opacity(this.aiDotPhase === index ? 1 : 0.3)
      }, (index: number) => `${index}`)
    }
    .padding({ left: 13, right: 13, top: 11, bottom: 11 })
    .backgroundColor(this.c().card)
    .borderRadius(14)
    .border({ width: 1, color: this.c().border })
  }

  /**
   * 提问浮层：盖住输入区，而不是把面板挤小。
   *
   * 选项竖排整行（和常见 Agent 客户端一致），选项多时浮层内部滚动；
   * 底下一层压暗的遮罩，提示"先把这个答了再输入"。
   */
  @Builder
  AiQuestionCard() {
    Column({ space: 9 }) {
        Row({ space: 6 }) {
          Text('AI 生成')
            .fontSize(8.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.c().accent)
            .padding({ left: 5, right: 5, top: 2, bottom: 2 })
            .backgroundColor(this.c().accentSoft)
            .borderRadius(5)
          Text('需要你确认')
            .fontSize(9.5)
            .fontFamily('monospace')
            .fontColor(this.c().accent)
            .layoutWeight(1)
          Text('选一个继续')
            .fontSize(9.5)
            .fontColor(this.c().textDim)
        }
        .width('100%')

        Text(aiPlainText(this.aiQuestionText))
          .fontSize(12.5)
          .lineHeight(18)
          .fontColor(this.c().text)
          .width('100%')

        Scroll() {
          Column({ space: 6 }) {
            ForEach(this.aiQuestionOptions, (option: string, index: number) => {
              Row({ space: 9 }) {
                Text(String.fromCharCode(65 + index))
                  .fontSize(10)
                  .fontFamily('monospace')
                  .fontColor(this.c().accent)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .backgroundColor(this.c().accentSoft)
                  .borderRadius(6)
                Text(option)
                  .fontSize(11.5)
                  .lineHeight(16)
                  .fontColor(this.c().text)
                  .layoutWeight(1)
                if (index === 0) {
                  // 提示词要求选项按推荐程度排序，第一个就是最推荐的。
                  Text('推荐')
                    .fontSize(9)
                    .fontColor(this.c().accent)
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .backgroundColor(this.c().accentSoft)
                    .borderRadius(6)
                }
              }
              .width('100%')
              .padding({ left: 11, right: 11, top: 10, bottom: 10 })
              .backgroundColor(this.c().dialog)
              .borderRadius(10)
              .border({ width: 1, color: this.c().border })
              .onClick(() => {
                this.ai.answerQuestion(option).then(() => { this.syncAi(); });
                this.syncAi();
              })
            }, (option: string, index: number) => `${index}:${option}`)
          }
          .width('100%')
        }
        .constraintSize({ maxHeight: 190 })
        .width('100%')
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(14)
      .backgroundColor(this.c().cardStrong)
      .borderRadius({ topLeft: 18, topRight: 18 })
      .border({ width: 1, color: this.c().accentBorder })
  }

  @Builder
  AiPanel() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => { this.aiOpen = false; })

      Column() {
        // 头部
        Row({ space: 8 }) {
          Stack() {
            this.AiGlyph(18, '#FFFFFF', false)
          }
          .width(30)
          .height(30)
          .borderRadius(15)
          .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })

          Column({ space: 1 }) {
            Row({ space: 6 }) {
              Text('AI 助手').fontSize(14).fontColor(this.c().text)
              Text('AI 生成')
                .fontSize(8.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.c().accent)
                .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                .backgroundColor(this.c().accentSoft)
                .borderRadius(5)
            }
            Text(this.aiModel.length > 0 ? this.aiModel : '未配置模型')
              .fontSize(9)
              .fontFamily('monospace')
              .fontColor(this.c().textDim)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Text(`≈${this.aiTokens}`)
            .fontSize(9)
            .fontFamily('monospace')
            .fontColor(this.c().textDim)
            .padding({ left: 7, right: 7, top: 3, bottom: 3 })
            .backgroundColor(this.c().card)
            .borderRadius(8)

          Text('会话')
            .fontSize(10)
            .fontColor(this.c().textMuted)
            .padding(6)
            .onClick(() => {
              this.syncAi();
              this.aiChatsOpen = true;
            })
          Text('✕')
            .fontSize(13)
            .fontColor(this.c().textDim)
            .padding(6)
            .onClick(() => { this.aiOpen = false; })
        }
        .width('100%')
        .padding({ left: 14, right: 10, top: 12, bottom: 10 })

        Divider().strokeWidth(1).color(this.c().border)

        Scroll(this.aiScroll) {
          Column({ space: 8 }) {
            if (this.aiVisibleMessages().length === 0) {
              Text('想改哪里？').fontSize(13).fontColor(this.c().textMuted).width('100%').textAlign(TextAlign.Center).margin({ top: 24 })
              Text('试试「把步数改成 8」或「关闭 Save Video」')
                .fontSize(10.5).fontColor(this.c().textDim).width('100%').textAlign(TextAlign.Center)
            }
            ForEach(this.aiVisibleMessages(), (message: AiChatMessage, index: number) => {
              Column({ space: 4 }) {
              Row({ space: 6 }) {
                // 助手消息带头像：一眼能分清"谁在说"，自己的消息不需要。
                if (message.role !== 'user') {
                  Stack() {
                    // 20dp 里只留主星，两颗星会糊成一个点。
                    this.AiGlyph(12, '#FFFFFF', true)
                  }
                  .width(20)
                  .height(20)
                  .borderRadius(10)
                  .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })
                }
                Text(message.content.length > 0
                  ? (message.role === 'user'
                    ? (message.display !== undefined ? message.display : message.content)
                    : aiPlainText(message.content))
                  : '…')
                  .fontSize(12)
                  .lineHeight(17)
                  .fontColor(message.role === 'user' ? this.c().text : this.c().textMuted)
                  .padding({
                    left: 11, right: 11, top: 8, bottom: 8,
                  })
                  .backgroundColor(message.role === 'user' ? this.c().accentSoft : this.c().card)
                  .borderRadius({
                    topLeft: 14, topRight: 14,
                    bottomLeft: message.role === 'user' ? 14 : 4,
                    bottomRight: message.role === 'user' ? 4 : 14,
                  })
                  .border({ width: 1, color: message.role === 'user' ? this.c().accentBorder : this.c().border })
                  .constraintSize({ maxWidth: '80%' })
              }
              .width('100%')
              .alignItems(VerticalAlign.Bottom)
              .justifyContent(message.role === 'user' ? FlexAlign.End : FlexAlign.Start)
              // 回复里提到的 #节点号 → 一键定位：关掉浮窗并跳到对应节点卡片。
              if (message.role !== 'user' && this.aiNodeRefs(message.content).length > 0) {
                Row({ space: 6 }) {
                  ForEach(this.aiNodeRefs(message.content), (id: number) => {
                    Text(`定位 #${id}`)
                      .fontSize(10)
                      .fontColor(this.c().accent)
                      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                      .backgroundColor(this.c().accentSoft)
                      .borderRadius(8)
                      .onClick(() => {
                        this.aiOpen = false;
                        this.syncAi();
                        setTimeout(() => { this.jumpToNode(id); }, 60);
                      })
                  }, (id: number) => `${id}`)
                }
                .padding({ left: 26 })
              }
              if (message.role !== 'user' && message.content.length > 0) {
                Text('AI 生成 · 请核实')
                  .fontSize(8.5)
                  .fontColor(this.c().textDim)
                  .padding({ left: 26, top: 1 })
              }
              }
            }, (message: AiChatMessage, index: number) => `${index}:${message.content.substring(0, 24)}`)

            if (this.aiPending !== null) {
              Column({ space: 5 }) {
                Text('AI 生成 · 待确认')
                  .fontSize(8.5)
                  .fontColor(this.c().textDim)
                Text(aiPlainText(this.aiPending.summary)).fontSize(12).fontColor(this.c().text)
                // 改动多时原来会把「应用并提交」挤出面板；限高滚动，按钮始终可见。
                Scroll() {
                  Column({ space: 3 }) {
                    ForEach(this.aiPending.changes, (change: string, index: number) => {
                      Text(`· ${change}`)
                        .fontSize(10.5)
                        .fontColor(this.c().textMuted)
                        .width('100%')
                    }, (change: string, index: number) => `${index}:${change}`)
                  }
                  .width('100%')
                }
                .constraintSize({ maxHeight: 110 })
                .scrollBar(BarState.Off)
                .width('100%')
                Row({ space: 8 }) {
                  Text('应用')
                    .fontSize(11)
                    .fontColor(this.c().accent)
                    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                    .backgroundColor(this.c().card)
                    .borderRadius(9)
                    .onClick(() => { this.ai.confirmPending(false); this.syncAi(); })
                  Text('应用并提交')
                    .fontSize(11)
                    .fontColor('#FFFFFF')
                    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                    .borderRadius(9)
                    .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })
                    .onClick(() => { this.ai.confirmPending(true); this.syncAi(); })
                  Text('取消')
                    .fontSize(11)
                    .fontColor(this.c().textDim)
                    .padding({ left: 8, right: 8, top: 6, bottom: 6 })
                    .onClick(() => { this.ai.cancelPending(); this.syncAi(); })
                }
                .width('100%')
                .margin({ top: 3 })
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(11)
              .backgroundColor(this.c().accentSoft)
              .borderRadius(12)
              .border({ width: 1, color: this.c().accentBorder })
            }

            if (this.aiError.length > 0) {
              Text(this.aiError).fontSize(10.5).fontColor(this.c().err).width('100%')
            }
            // 等待模型时的三个呼吸点，比一行"正在请求"更像在说话。
            if (this.aiBusy) {
              Row({ space: 6 }) {
                Stack() {
                  this.AiGlyph(12, '#FFFFFF', true)
                }
                .width(20)
                .height(20)
                .borderRadius(10)
                .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })

                if (this.aiActivity.length > 0) {
                  // 能说清在干什么时就不晃三个点了：模型没有流式输出，这行字就是"过程"。
                  Text(this.aiActivity)
                    .fontSize(11.5)
                    .fontColor(this.c().textMuted)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                } else {
                  this.AiTypingDots()
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Bottom)
              .justifyContent(FlexAlign.Start)
            }

            // 过程记录：忙碌时实时增长；出结果后自动收起，需要回看再翻「思考与操作」。
            if (this.aiBusy && this.aiTrace.length > 0) {
              Column({ space: 2 }) {
                ForEach(this.aiTrace, (line: string) => {
                  Text(line)
                    .fontSize(10)
                    .fontColor(this.c().textDim)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                }, (line: string, index: number) => `${index}:${line}`)
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding({ left: 26, right: 4, top: 2, bottom: 2 })
            }

            // 流式输出：模型边生成边显示，比一直等整段更接近"在思考"。
            if (this.aiStreaming.length > 0) {
              Text(aiPlainText(this.aiStreaming))
                .fontSize(12)
                .lineHeight(17)
                .fontColor(this.c().textMuted)
                .width('100%')
                .padding({ left: 26, right: 4, top: 2, bottom: 2 })
                .maxLines(16)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            if (this.aiActions.length > 0) {
              Column({ space: 4 }) {
                Row({ space: 5 }) {
                  Text(this.aiStepsOpen || this.aiBusy ? '▾' : '▸')
                    .fontSize(9)
                    .fontColor(this.c().textDim)
                  Text(`思考与操作 · ${this.aiActions.length} 步`)
                    .fontSize(10.5)
                    .fontWeight(FontWeight.Medium)
                    .fontFamily('monospace')
                    .fontColor(this.c().text)
                }
                .width('100%')

                if (this.aiStepsOpen || this.aiBusy) {
                  ForEach(this.aiActions.slice(-12), (action: string, index: number) => {
                    Row({ space: 6 }) {
                      Column()
                        .width(3)
                        .height(3)
                        .borderRadius(2)
                        .backgroundColor(this.c().accent)
                        .margin({ top: 6 })
                      Text(action)
                        .fontSize(10.5)
                        .lineHeight(15)
                        .fontColor(this.c().text)
                        .layoutWeight(1)
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Top)
                  }, (action: string, index: number) => `${index}:${action}`)
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(10)
              .backgroundColor(this.c().card)
              .borderRadius(12)
              .border({ width: 1, color: this.c().border })
              .onClick(() => { this.aiStepsOpen = !this.aiStepsOpen; })
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 12, right: 12, top: 10, bottom: 10 })
          // 内容不足一屏时把容器撑满：否则 Scroll 会把这一整块垂直居中，
          // 短对话和空状态就吊在面板中间，看着像没对齐。
          .constraintSize({ minHeight: '100%' })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        // 手指一碰就把控制权交出去；自己滚的时候不算（否则跟一次就再也不跟了）。
        .onScrollStart(() => {
          if (!this.aiScrollingSelf) {
            this.aiStickBottom = false;
          }
        })
        // 滑到底就把跟随交还回来。
        .onScrollEdge((side: Edge) => {
          if (side === Edge.Bottom) {
            this.aiStickBottom = true;
          }
        })

        // 输入区整体包一层：提问时用浮层盖住它，而不是把面板挤小。
        Stack({ alignContent: Alignment.Bottom }) {
          Column() {
            // 撤销入口：只有刚应用过 AI 修改时才出现。
            if (this.aiCanUndo) {
              Row() {
                Text('撤销这次修改')
                  .fontSize(10.5)
                  .fontColor(this.c().textMuted)
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .backgroundColor(this.c().card)
                  .borderRadius(10)
                  .border({ width: 1, color: this.c().border })
                  .onClick(() => {
                    this.ai.undoLast();
                    this.syncAi();
                  })
              }
              .width('100%')
              .justifyContent(FlexAlign.End)
              .padding({ left: 12, right: 12, bottom: 6 })
            }

            // 工具栏：工作区 + 权限
            Row({ space: 8 }) {
              Text(`工作区 · ${this.aiScopeLabel()}`)
                .fontSize(10.5)
                .fontColor(this.c().textMuted)
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.c().card)
                .borderRadius(10)
                .border({ width: 1, color: this.c().border })
                .onClick(() => { this.aiScopeOpen = true; })

              Text(this.aiAutoSubmit ? '自动执行' : '每次确认')
                .fontSize(10.5)
                .fontColor(this.aiAutoSubmit ? this.c().accent : this.c().textMuted)
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.aiAutoSubmit ? this.c().accentSoft : this.c().card)
                .borderRadius(10)
                .border({ width: 1, color: this.aiAutoSubmit ? this.c().accentBorder : this.c().border })
                .onClick(() => { this.toggleAiAutoSubmit(); })
            }
            .width('100%')
            .padding({ left: 12, right: 12 })

            // 输入区
            // 附图：上传中给转圈，传完直接摆缩略图。以前只有一行「图片1：文件名」，
            // 传没传上去、传的是哪张，全靠猜。
            if (this.aiUploading || this.aiAttachments.length > 0) {
              Row({ space: 8 }) {
                if (this.aiUploading) {
                  Row({ space: 6 }) {
                    LoadingProgress()
                      .width(14)
                      .height(14)
                      .color(this.c().accent)
                    Text('正在上传…')
                      .fontSize(10)
                      .fontColor(this.c().textDim)
                  }
                }
                ForEach(this.aiAttachments, (ref: AiImage, index: number) => {
                  Stack({ alignContent: Alignment.TopEnd }) {
                    Image(ref.dataUrl)
                      .width(44)
                      .height(44)
                      .borderRadius(10)
                      .objectFit(ImageFit.Cover)
                      .border({ width: 1, color: this.c().border })
                    Text('✕')
                      .fontSize(8)
                      .fontColor('#FFFFFF')
                      .width(16)
                      .height(16)
                      .textAlign(TextAlign.Center)
                      .borderRadius(8)
                      .backgroundColor('#B3000000')
                      .onClick(() => {
                        this.aiAttachments = this.aiAttachments.filter((item: AiImage) => item.name !== ref.name);
                        this.syncAi();
                      })
                  }
                }, (ref: AiImage, index: number) => `${index}:${ref.name}`)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .padding({ left: 12, right: 12, bottom: 6 })
            }
            Row({ space: 8 }) {
              Stack() {
                this.AiImageGlyph(17, this.aiAttachBusy ? this.c().textDim : this.c().textMuted)
              }
              .width(34)
              .height(34)
              .backgroundColor(this.c().card)
              .borderRadius(17)
              .border({ width: 1, color: this.c().border })
              .onClick(() => { this.aiAttachImage(); })
              TextInput({ text: this.aiInput, placeholder: '让 AI 改参数、开关节点…' })
                .layoutWeight(1)
                .height(40)
                .fontSize(12)
                .fontColor(this.c().text)
                .placeholderColor(this.c().textDim)
                .backgroundColor(this.c().card)
                .borderRadius(18)
                .border({ width: 1, color: this.c().border })
                .onChange((value: string) => { this.aiInput = value; })

              // 同一个按钮：空闲发送、请求中停止——不用再去头部找停止。
              if (this.aiBusy) {
                Stack() {
                  Column()
                    .width(10)
                    .height(10)
                    .borderRadius(2)
                    .backgroundColor(this.c().err)
                }
                .width(38)
                .height(38)
                .borderRadius(19)
                .backgroundColor(this.c().cardStrong)
                .border({ width: 1, color: this.c().err })
                .onClick(() => {
                  this.ai.stop();
                  this.syncAi();
                })
              } else {
                Text('↑')
                  .fontSize(17)
                  .fontColor('#FFFFFF')
                  .width(38)
                  .height(38)
                  .textAlign(TextAlign.Center)
                  .borderRadius(19)
                  .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })
                  .onClick(() => {
                    if (!this.huaweiLoggedIn) {
                      this.requireHuaweiLogin(null);
                      return;
                    }
                    if (this.aiInput.trim().length === 0 && this.aiAttachments.length === 0) {
                      return;
                    }
                    const text = this.aiInput;
                    const attach = this.aiAttachments;
                    this.aiInput = '';
                    this.aiAttachments = [];
                    const payload = attach.length > 0
                      ? `${text.length > 0 ? text : '用这些图'}\n（附了 ${attach.length} 张图，序号从 1 开始：${attach.map((item: AiImage) => item.name).join('、')}；看图回答不必上传，要把图用进工作流时再用 upload_image 上传）`
                      : text;
                    // 气泡只显示用户原话；附图说明是给模型的。
                    const shown = attach.length > 0 ? (text.length > 0 ? text : '用这些图') : undefined;
                    this.ai.send(payload, attach, shown).then(() => { this.syncAi(); });
                    // send() 在第一个 await 之前就把 busy 置真，这里同步一次能立刻切成停止。
                    this.syncAi();
                  })
              }
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 12 })
          }
          .width('100%')
        }
        .width('100%')
      }
      .width('92%')
      .height('66%')
      .backgroundColor(this.glassPanelColor())
      .backdropBlur(24)
      .borderRadius(22)
      .border({ width: 1, color: this.c().borderStrong })
      .shadow({ radius: 28, color: 'rgba(0,0,0,0.45)', offsetY: 10 })

      // 提问浮层：和面板同尺寸同圆角，盖在输入区上；卡片贴底，不会被面板圆角裁掉。
      if (this.aiQuestion !== null) {
        Stack({ alignContent: Alignment.Bottom }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(this.c().dialog)
            .opacity(0.94)
          this.AiQuestionCard()
        }
        .width('92%')
        .height('66%')
        .borderRadius(22)
        .clip(true)
        .border({ width: 1, color: this.c().borderStrong })
      }
    }
    .width('100%')
    .height('100%')
    .alignContent(Alignment.Center)
  }

  @Builder
  AiScopePanel() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => { this.aiScopeOpen = false; })

      Column({ space: 10 }) {
        Row({ space: 8 }) {
          Text('AI 工作区').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.c().text).layoutWeight(1)
          Text('✕').fontSize(13).fontColor(this.c().textDim)
            .onClick(() => { this.aiScopeOpen = false; })
        }
        .width('100%')

        Text('选择 AI 可以查看和切换的工作流；用户说「当前工作流」时指正在看的这个。')
          .fontSize(10.5).fontColor(this.c().textDim).width('100%')

        Row({ space: 8 }) {
          Text('全部')
            .fontSize(11)
            .fontColor(this.aiScopeAll ? '#FFFFFF' : this.c().textMuted)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(this.aiScopeAll ? this.c().accent : this.c().card)
            .borderRadius(9)
            .onClick(() => { this.aiScopeAll = true; })
          Text('仅当前')
            .fontSize(11)
            .fontColor(!this.aiScopeAll ? '#FFFFFF' : this.c().textMuted)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(!this.aiScopeAll ? this.c().accent : this.c().card)
            .borderRadius(9)
            .onClick(() => {
              this.aiScopeAll = false;
              this.aiScope = [this.selectedPath];
            })
        }
        .width('100%')

        Scroll() {
          Column({ space: 2 }) {
            ForEach(this.catalog.entries ?? [], (entry: CatalogEntry) => {
              Row({ space: 8 }) {
                Text(entry.path)
                  .fontSize(11)
                  .fontColor(this.c().text)
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Checkbox({ name: entry.path, group: 'aiScope' })
                  .select(this.aiScopeAll || this.aiScope.includes(entry.path))
                  .selectedColor(this.c().accent)
                  .onChange((checked: boolean) => {
                    this.aiScopeAll = false;
                    if (checked) {
                      if (!this.aiScope.includes(entry.path)) {
                        this.aiScope = [...this.aiScope, entry.path];
                      }
                    } else {
                      this.aiScope = this.aiScope.filter((path: string) => path !== entry.path);
                    }
                  })
              }
              .width('100%')
              .padding({ top: 7, bottom: 7 })
            }, (entry: CatalogEntry) => entry.path)
          }
          .width('100%')
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)

        Text('完成')
          .fontSize(12)
          .fontColor('#FFFFFF')
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 9, bottom: 9 })
          .borderRadius(12)
          .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })
          .onClick(() => { this.aiScopeOpen = false; })
      }
      .width('90%')
      .height('70%')
      .padding(14)
      .backgroundColor(this.glassPanelColor())
      .backdropBlur(24)
      .borderRadius(20)
      .border({ width: 1, color: this.c().borderStrong })
    }
    .width('100%')
    .height('100%')
    .alignContent(Alignment.Center)
  }

  @Builder
  AiSettingsFields() {
    Column({ space: 6 }) {
      TextInput({ text: this.aiBaseUrl, placeholder: '接口地址（OpenAI 兼容）' })
        .fontSize(11)
        .height(36)
        .onChange((value: string) => { this.aiBaseUrl = value; })
      TextInput({ text: this.aiModel, placeholder: '模型名' })
        .fontSize(11)
        .height(36)
        .onChange((value: string) => { this.aiModel = value; })
      TextInput({ text: this.aiKey, placeholder: 'API Key（只存本机）' })
        .type(InputType.Password)
        .fontSize(11)
        .height(36)
        .onChange((value: string) => { this.aiKey = value; })
      Row({ space: 8 }) {
        Text('AI 修改后自动提交').fontSize(10.5).fontColor(this.c().textMuted)
        Toggle({ type: ToggleType.Switch, isOn: this.aiAutoSubmit })
          .onChange((value: boolean) => { this.aiAutoSubmit = value; })
      }
      .width('100%')
      Row({ space: 8 }) {
        Text('上下文用模型压缩').fontSize(10.5).fontColor(this.c().textMuted)
        Toggle({ type: ToggleType.Switch, isOn: this.aiModelCompression })
          .onChange((value: boolean) => { this.aiModelCompression = value; })
      }
      .width('100%')
      Text('关闭：本地机械摘要（免费、确定）；开启：超预算时多一次模型总结。')
        .fontSize(9).fontColor(this.c().textDim)
      Row({ space: 8 }) {
        Text('单轮工具轮数上限').fontSize(10.5).fontColor(this.c().textMuted).layoutWeight(1)
        Text('−')
          .fontSize(14).fontColor(this.c().accent)
          .width(28).height(28).textAlign(TextAlign.Center)
          .backgroundColor(this.c().card).borderRadius(8)
          .onClick(() => { this.aiMaxRounds = Math.max(2, this.aiMaxRounds - 1); })
        Text(`${this.aiMaxRounds}`).fontSize(11.5).fontColor(this.c().text).width(24).textAlign(TextAlign.Center)
        Text('+')
          .fontSize(14).fontColor(this.c().accent)
          .width(28).height(28).textAlign(TextAlign.Center)
          .backgroundColor(this.c().card).borderRadius(8)
          .onClick(() => { this.aiMaxRounds = Math.min(20, this.aiMaxRounds + 1); })
      }
      .width('100%')
      Text('默认 8；切流 + 查节点 + 改 + 提交通常够用。').fontSize(9).fontColor(this.c().textDim)
      Text('保存').fontSize(11.5).fontColor(this.c().accent)
        .onClick(() => {
          const next: AiConfig = {
            baseUrl: this.aiBaseUrl.trim(),
            model: this.aiModel.trim(),
            apiKey: this.aiKey.trim(),
            enabled: this.ai.config.enabled,
            autoSubmit: this.aiAutoSubmit,
            maxRounds: this.aiMaxRounds,
            modelCompression: this.aiModelCompression,
          };
          this.ai.saveConfig(next);
          this.aiSettingsOpen = false;
          this.syncAi();
        })
    }
    .width('100%')
    .padding(8)
    .borderRadius(10)
    .backgroundColor(this.c().card)
  }

  c(): Palette {
    return Spectrum.palette(this.isDark);
  }

  private systemIsDark(): boolean {
    return this.systemDark;
  }

  onSystemDarkChange(): void {
    if (this.appearanceMode === 'system') {
      this.applyAppearance();
    }
  }

  private setWeakNetwork(value: boolean): void {
    this.imageUploader.weakNetwork = value;
    this.bridge.weakNetwork = value;
    this.weakNetwork = value;
    this.ai.forceMechanical = value;
    this.weakPrefs.save(getContext(this) as common.Context, value);
    // 已连上时立刻按新模式重启状态轮询。
    this.stopStatsPolling();
    this.startStatsPolling();
  }

  private setForceSubmit(value: boolean): void {
    this.forceSubmit = value;
    this.submitPrefs.save(getContext(this) as common.Context, value);
    this.refreshView();
  }
  private applyAppearance(): void {    this.isDark = this.appearanceMode === 'dark' ||
      (this.appearanceMode === 'system' && this.systemIsDark());
  }

  private setAppearance(mode: string): void {
    animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
      this.appearanceMode = mode;
      this.applyAppearance();
    });
    // 立即落盘，重启后仍是这个模式
    this.appearanceStore.save(getContext(this) as common.Context, mode);
  }

  private hasActiveTasks(): boolean {
    return this.tasks.some((task: BridgeTask) =>
      task.state === 'Submitting' || task.state === 'Queued' || task.state === 'Running');
  }

  private async exportBackup(): Promise<void> {
    if (this.backupBusy) {
      return;
    }
    this.backupBusy = true;
    try {
      const result = await this.backupManager.export((this.uiContext ?? getContext(this)) as common.Context);
      if (result.ok) {
        promptAction.showToast({ message: result.message, duration: 2200 });
      } else if (result.cancelled !== true) {
        promptAction.showToast({ message: `导出失败：${result.message}`, duration: 2400 });
      }
    } catch (err) {
      promptAction.showToast({ message: `导出失败：${this.errorText(err)}`, duration: 2400 });
    } finally {
      this.backupBusy = false;
    }
  }

  private async importBackup(): Promise<void> {
    if (this.backupBusy) {
      return;
    }
    if (this.running || this.hasActiveTasks()) {
      promptAction.showToast({ message: '请先断开连接并等任务结束', duration: 2200 });
      return;
    }
    this.backupBusy = true;
    try {
      const summary: BackupRestoreSummary =
        await this.backupManager.import((this.uiContext ?? getContext(this)) as common.Context);
      const context = (this.uiContext ?? getContext(this)) as common.Context;
      this.appearanceMode = summary.theme;
      this.applyAppearance();
      this.forceSubmit = summary.forceSubmit;
      this.weakNetwork = summary.weakNetwork;
      this.imageUploader.weakNetwork = summary.weakNetwork;
      this.bridge.weakNetwork = summary.weakNetwork;
      this.ai.forceMechanical = summary.weakNetwork;
      await this.addressStore.load(context);
      this.localWorkflows = await this.localWorkflowStore.list();
      await this.bridge.reloadTasks();
      promptAction.showToast({
        message: '已导入本地备份；任务历史在下次连接后生效',
        duration: 2600,
      });
    } catch (err) {
      const message = this.errorText(err);
      promptAction.showToast({
        message: message === '已取消选择' ? '已取消' : `导入失败：${message}`,
        duration: 2400,
      });
    } finally {
      this.backupBusy = false;
    }
  }
  @Builder
  GradientAction(label: string, enabled: boolean, action: () => void, pressKey: string = '') {
    Button(label)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.c().accentInk)
      .height(44)
      .padding({ left: 18, right: 18 })
      .borderRadius(14)
      .backgroundColor(Color.Transparent)
      .linearGradient({ angle: 120, colors: Spectrum.gradientColors(this.c()) })
      .enabled(enabled)
      .scale(this.pressScaleOptions(pressKey.length > 0 ? pressKey : `grad-${label}`))
      .onTouch((event: TouchEvent) =>
        this.onPressTouch(event, pressKey.length > 0 ? pressKey : `grad-${label}`))
      .onClick(() => action())
  }

  @Builder
  GhostAction(label: string, enabled: boolean, action: () => void, pressKey: string = '') {
    Button(label)
      .fontSize(12)
      .fontColor(this.c().textMuted)
      .height(36)
      .padding({ left: 14, right: 14 })
      .borderRadius(12)
      .backgroundColor(this.c().card)
      .border({ width: 1, color: this.c().border })
      .enabled(enabled)
      .scale(this.pressScaleOptions(pressKey.length > 0 ? pressKey : `ghost-${label}`))
      .onTouch((event: TouchEvent) =>
        this.onPressTouch(event, pressKey.length > 0 ? pressKey : `ghost-${label}`))
      .onClick(() => action())
  }

  @Builder
  StatusPill() {
    Text(this.running ? '已连接' : '未连接')
      .fontSize(10)
      .fontColor(this.running ? this.c().ok : this.c().textDim)
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .backgroundColor(this.running ? this.c().okSoft : this.c().card)
      .borderRadius(999)
      .border({ width: 1, color: this.running ? this.c().ok : this.c().border })
  }

  @Builder
  HeroArt() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.c().isDark ? '#12161C' : '#E8E4F5')
      Column()
        .width(220)
        .height(220)
        .borderRadius(110)
        .radialGradient({
          center: [110, 110],
          radius: 110,
          colors: [[this.c().isDark ? 'rgba(255,154,99,0.85)' : 'rgba(255,154,99,0.55)', 0.0],
            ['rgba(255,154,99,0)', 1.0]],
        })
        .position({ x: -30, y: -40 })
      Column()
        .width(190)
        .height(190)
        .borderRadius(95)
        .radialGradient({
          center: [95, 95],
          radius: 95,
          colors: [[this.c().isDark ? 'rgba(123,92,255,0.85)' : 'rgba(123,92,255,0.55)', 0.0],
            ['rgba(123,92,255,0)', 1.0]],
        })
        .position({ x: 190, y: -20 })
      Column()
        .width(230)
        .height(230)
        .borderRadius(115)
        .radialGradient({
          center: [115, 115],
          radius: 115,
          colors: [[this.c().isDark ? 'rgba(36,199,154,0.8)' : 'rgba(36,199,154,0.5)', 0.0],
            ['rgba(36,199,154,0)', 1.0]],
        })
        .position({ x: 110, y: 60 })
      Column()
        .width(170)
        .height(170)
        .borderRadius(85)
        .radialGradient({
          center: [85, 85],
          radius: 85,
          colors: [[this.c().isDark ? 'rgba(255,209,102,0.7)' : 'rgba(255,209,102,0.45)', 0.0],
            ['rgba(255,209,102,0)', 1.0]],
        })
        .position({ x: -10, y: 70 })
      Text('ComfyPilot')
        .fontSize(13)
        .fontColor('#F2F4F7')
        .opacity(0.9)
        .position({ x: 18, y: 96 })
    }
    .width('100%')
    .height(150)
    .borderRadius(20)
    .clip(true)
    .border({ width: 1, color: this.c().border })
  }

  @Builder
  ConnectPanel() {
    Column() {
      // 顶栏：对应 Android SpectrumTopBar(titleOverride = Wordmark, actions = 设置 / 诊断)。 
      // Android 的「诊断」是独立 DebugScreen；鸿蒙把诊断日志并进了设置页，这里两个入口都进设置。 
      Row({ space: 2 }) {
        Row() {
          Text('Comfy')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(-0.3)
            .fontColor(this.c().text)
          // Wordmark 在 Android 上是渐变字；ArkUI 文本不支持渐变画刷，用强调色近似。 
          Text('Pilot')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(-0.3)
            .fontColor(this.c().accent)
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Bottom)

        Text('设置')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .padding({ left: 7, right: 7, top: 7, bottom: 7 })
          .borderRadius(8)
          .onClick(() => {
            this.goPage(true, () => {
              this.loadAiFields();
        this.settingsOpen = true;
            });
          })
        Text('诊断')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .padding({ left: 7, right: 7, top: 7, bottom: 7 })
          .borderRadius(8)
          .onClick(() => {
            this.goPage(true, () => {
              this.diagnosticsOpen = true;
            });
          })
      }
      .width('100%')
      .constraintSize({ minHeight: 46 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column({ space: 14 }) {
          Text('连接 ComfyUI')
            .fontSize(27)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(-0.6)
            .fontColor(this.c().text)
            .width('100%')
          Text('连上后选择服务器上已有的工作流，调参数、提交任务、看采样。')
            .fontSize(12.5)
            .lineHeight(18)
            .fontColor(this.c().textMuted)
            .width('100%')

          // 地址卡：GlassCard(padding = 14.dp)。 
          Column() {
            Text('COMFYUI 地址')
              .fontSize(9.5)
              .fontColor(this.c().textDim)
              .fontFamily('monospace')
              .letterSpacing(1.1)
              .width('100%')

            // 对应 AddressField：输入框 + 右侧 ▾ 历史下拉。空输入时占位显示上次连通的地址。 
            Row() {
              TextInput({ text: this.baseUrl, placeholder: this.addressPlaceholder() })
                .fontSize(12.5)
                .fontFamily('monospace')
                .fontColor(this.c().text)
                .placeholderColor(this.c().textDim)
                .caretColor(this.c().accent)
                .backgroundColor(Color.Transparent)
                .borderRadius(0)
                .padding({ left: 0, right: 0, top: 8, bottom: 8 })
                .height(34)
                .layoutWeight(1)
                .enabled(!this.running)
                .onChange((value: string) => {
                  this.baseUrl = value;
                })
              Text('▾')
                .fontSize(11)
                .fontColor(this.addressHistory.length > 0 ? this.c().textMuted : this.c().textDim)
                .width(28)
                .height(28)
                .textAlign(TextAlign.Center)
                .borderRadius(9)
                .backgroundColor(this.addressMenuOpen ? this.c().accentSoft : this.c().card)
                .border({
                  width: 1,
                  color: this.addressMenuOpen ? this.c().accentBorder : this.c().border,
                })
                .margin({ left: 6 })
                // 输入框在连接期间是锁住的，历史下拉也不该能改地址。 
                .enabled(!this.running)
                .opacity(this.running ? 0.45 : 1)
                .onClick(() => {
                  this.addressMenuOpen = !this.addressMenuOpen;
                })
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 4, bottom: 4 })
            // 弹层挂在整张地址框上而不是右下角的 ▾，这样下拉的左边缘/宽度与输入框一致；
            // 面板宽度用实测的输入框宽度，避免固定 300vp 与窄屏/宽屏对不齐。
            .onAreaChange((_old: Area, area: Area) => {
              const width: number = Number(area.width);
              if (width > 0 && Math.abs(width - this.addressFieldWidth) > 0.5) {
                this.addressFieldWidth = width;
              }
            })
            .bindPopup(this.addressMenuOpen, {
              builder: this.AddressMenuPanel,
              placement: Placement.Bottom,
              popupColor: this.c().dialog,
              enableArrow: false,
              radius: 18,
              onStateChange: (event: PopupStateEvent) => {
                if (!event.isVisible) {
                  this.addressMenuOpen = false;
                }
              },
            })
            .backgroundColor(this.c().card)
            .borderRadius(12)
            .border({ width: 1, color: this.c().border })
            .margin({ top: 7 })
            .alignItems(VerticalAlign.Center)

            Row({ space: 9 }) {
              // GradientButton(weight = 1f, height = 46.dp)。 
              Button(this.running ? '重新连接' : '连接')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.c().accentInk)
                .height(46)
                .padding({ left: 18, right: 18 })
                .borderRadius(14)
                .backgroundColor(Color.Transparent)
                .linearGradient({ angle: 120, colors: Spectrum.gradientColors(this.c()) })
                .layoutWeight(1)
                .scale(this.pressScaleOptions('connect'))
                .onTouch((event: TouchEvent) => this.onPressTouch(event, 'connect'))
                .onClick(() => {
                  this.goPage(true, () => {
                    this.connect();
                    this.connectView = false;
                  });
                })
              // GhostButton("断开", width = 84.dp, enabled = hasLease)。 
              Button('断开')
                .fontSize(12.5)
                .fontColor(this.c().textMuted)
                .height(42)
                .width(84)
                .padding({ left: 16, right: 16 })
                .borderRadius(14)
                .backgroundColor(this.c().card)
                .border({ width: 1, color: this.c().borderStrong })
                .enabled(this.running)
                .opacity(this.running ? 1 : 0.45)
                .scale(this.pressScaleOptions('disconnect'))
                .onTouch((event: TouchEvent) => this.onPressTouch(event, 'disconnect'))
                .onClick(() => this.disconnect())
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
            .margin({ top: 12 })

            if (this.running) {
              // 对应 Kotlin 里有租约时通栏的「选择工作流」。 
              Button('选择工作流')
                .fontSize(12.5)
                .fontColor(this.c().textMuted)
                .height(42)
                .width('100%')
                .padding({ left: 16, right: 16 })
                .borderRadius(14)
                .backgroundColor(this.c().card)
                .border({ width: 1, color: this.c().borderStrong })
                .margin({ top: 9 })
                .scale(this.pressScaleOptions('select-workflow'))
                .onTouch((event: TouchEvent) => this.onPressTouch(event, 'select-workflow'))
                .onClick(() => {
                  this.goPage(true, () => {
                    this.selectedPath = '';
                    this.connectView = false;
                  });
                })
            }
          }
          .width('100%')
          .padding(14)
          .backgroundColor(this.c().card)
          .borderRadius(18)
          .border({ width: 1, color: this.c().border })

          // SessionStatusCard：玻璃卡 / 状态点 / 连接标签 / GEN / 等宽信息行。 
          Column() {
            Row({ space: 7 }) {
              Column()
                .width(6)
                .height(6)
                .borderRadius(3)
                .backgroundColor(this.running ? this.c().ok : this.c().textDim)
              Text(this.label.split(' · ')[0])
                .fontSize(13.5)
                .fontWeight(600)
                .fontColor(this.c().text)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              Text(`GEN ${this.generation}`)
                .fontSize(9.5)
                .fontColor(this.c().textDim)
                .fontFamily('monospace')
                .letterSpacing(0.6)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Row() {
              Text('网络')
                .fontSize(9.5)
                .fontColor(this.c().textDim)
                .fontFamily('monospace')
                .letterSpacing(0.5)
                .width(64)
              Text(this.network)
                .fontSize(11.5)
                .fontColor(this.c().textMuted)
                .fontFamily('monospace')
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ top: 17 })
            .alignItems(VerticalAlign.Top)

            // Android 的 clientId / 队列两行需要租约与服务器队列快照；鸿蒙状态里没有， 
            // 这里保留 clientId 占位（未连接时为 —），队列行暂不渲染。 
            Row() {
              Text('clientId')
                .fontSize(9.5)
                .fontColor(this.c().textDim)
                .fontFamily('monospace')
                .letterSpacing(0.5)
                .width(64)
              Text('—')
                .fontSize(11.5)
                .fontColor(this.c().textMuted)
                .fontFamily('monospace')
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ top: 7 })
            .alignItems(VerticalAlign.Top)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(this.c().card)
          .borderRadius(18)
          .border({ width: 1, color: this.c().border })

          // 已连接时顺手显示服务器性能；拿不到就整块不渲染。 
          if (this.running) {
            this.ServerStatsStrip()
          }

          if (this.notice.length > 0) {
            // notice?.let { 最近事件 … }：等宽小标签 + 正文。 
            Row({ space: 6 }) {
              Text('最近事件')
                .fontSize(10)
                .fontColor(this.c().textDim)
                .fontFamily('monospace')
              Text(this.notice)
                .fontSize(11)
                .fontColor(this.c().textMuted)
                .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          }

          if (this.running) {
            Text('已连接，正在进入工作流列表；也可以点上面的「选择工作流」。')
              .fontSize(11)
              .fontColor(this.c().textDim)
              .width('100%')
          }

          Row({ space: 10 }) {
            Column({ space: 3 }) {
              Text('连接教程')
                .fontSize(13.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.c().text)
                .width('100%')
              Text('4 步把手机连上 ComfyUI，附常见问题')
                .fontSize(10.5)
                .fontColor(this.c().textDim)
                .width('100%')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Text('›')
              .fontSize(18)
              .fontColor(this.c().textDim)
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 12, bottom: 12 })
          .backgroundColor(this.c().card)
          .borderRadius(14)
          .border({ width: 1, color: this.c().border })
          .onClick(() => { this.tutorialOpen = true; })

          Text('后台可能暂停监控，回来自动同步。')
            .fontSize(11)
            .fontColor(this.c().textDim)
            .width('100%')
            .margin({ top: 2, bottom: 24 })
        }
        .width('100%')
        // MainPanel 已给 14vp 外边距，这里补 4vp，对齐 Android 内容区的 18vp。 
        // 顶部 20vp = Kotlin 的 Spacer(6) + spacedBy(14)。 
        .padding({ left: 4, right: 4, top: 20 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  TutorialStep(title: string, body: string, image: Resource) {
    Column({ space: 8 }) {
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.c().text)
        .width('100%')
      Text(body)
        .fontSize(12)
        .lineHeight(18)
        .fontColor(this.c().textMuted)
        .width('100%')
      Image(image)
        .width('100%')
        .aspectRatio(16 / 9)
        .objectFit(ImageFit.Cover)
        .borderRadius(14)
        .border({ width: 1, color: this.c().border })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ConnectTutorialPanel() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
        .onClick(() => { this.tutorialOpen = false; })
      Column() {
        Row({ space: 8 }) {
          Column({ space: 2 }) {
            Text('连接 ComfyUI 教程')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.c().text)
              .width('100%')
            Text('主机端 4 步，约 2 分钟')
              .fontSize(10.5)
              .fontFamily('monospace')
              .fontColor(this.c().textDim)
              .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Text('关闭')
            .fontSize(12.5)
            .fontColor(this.c().accent)
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .onClick(() => { this.tutorialOpen = false; })
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .padding({ left: 16, right: 12, top: 14, bottom: 6 })

        Scroll() {
          Column({ space: 14 }) {
            Text('不用改 ComfyUI 配置，也不用装插件。手机和电脑在同一 Wi-Fi 可直接访问；如果要走公网，必须使用 Tailscale、ZeroTier 等组网工具，并且电脑和手机两端都要安装并登录同一账号。')
              .fontSize(12.5)
              .lineHeight(19)
              .fontColor(this.c().textMuted)
              .width('100%')
              .padding(14)
              .backgroundColor(this.c().card)
              .borderRadius(14)
              .border({ width: 1, color: this.c().border })

            this.TutorialStep('1. 下载启动脚本',
              '打开 GitHub Release 的 Assets，下载 run_remote.bat。不要用 run_local.bat：它只监听 127.0.0.1，手机连不上。',
              $r('app.media.tutorial_connect_download'))
            this.TutorialStep('2. 放进 ComfyUI 根目录',
              '和 ComfyUI、python_embedded 两个文件夹放在同一层，不是放进 ComfyUI 文件夹里面。放错会提示找不到 Python 或 main.py。',
              $r('app.media.tutorial_connect_place'))
            this.TutorialStep('3. 双击运行',
              '首次运行 Windows 防火墙弹窗时点「允许访问」，建议勾选专用网络。黑色控制台窗口不要关，关了 ComfyUI 就停了。',
              $r('app.media.tutorial_connect_run'))
            this.TutorialStep('4. 手机填写地址',
              '在控制台找到 http://IP:8188，填回本页并点连接。同一 Wi-Fi 选 192.168.x.x；不在同一网络时，电脑和手机都要安装 Tailscale（或 ZeroTier 等）并登录同一账号，再选 100.x 地址。只装一端连不上。',
              $r('app.media.tutorial_connect_address'))
            this.TutorialStep('5. 看到工作流列表',
              '手机显示「已连接」，并且能刷新服务器工作流，就成功了。连不上先检查：同一网络、防火墙、地址是否包含 http:// 和 :8188。',
              $r('app.media.tutorial_connect_success'))

            Column({ space: 6 }) {
              Text('连不上时按顺序检查')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.c().text)
                .width('100%')
              Text('① 手机和主机是否在同一 Wi-Fi；公网访问时两端是否都装了 Tailscale 等工具并登录同一账号；\n② 控制台列出的 IP 是否抄全，末尾是否有 :8188；\n③ Windows 防火墙是否允许了 run_remote.bat；\n④ 是否误用了 run_local.bat。')
                .fontSize(12)
                .lineHeight(19)
                .fontColor(this.c().textMuted)
                .width('100%')
            }
            .width('100%')
            .padding(14)
            .backgroundColor(this.c().card)
            .borderRadius(14)
            .border({ width: 1, color: this.c().border })
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 6, bottom: 18 })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
      }
      .width('94%')
      .height('92%')
      .backgroundColor(this.c().dialog)
      .borderRadius(22)
      .border({ width: 1, color: this.c().borderStrong })
      .clip(true)
    }
    .width('100%')
    .height('100%')
    .transition(TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: 120 }))
      .animation({ duration: 260, curve: Curve.EaseOut }))
  }

  @Builder
  CatalogPanel() {
    Column() {
      // 顶栏：对应 Android SpectrumTopBar(返回 + 工作流 + 设置 / 刷新 / 任务 / 断开)。 
      Row({ space: 2 }) {
        Text('返回')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .padding({ left: 7, right: 7, top: 7, bottom: 7 })
          .borderRadius(8)
          .margin({ right: 2 })
          .onClick(() => {
            this.goPage(false, () => {
              this.connectView = true;
            });
          })
        Text('工作流')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(-0.2)
          .fontColor(this.c().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text('设置')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .padding({ left: 7, right: 7, top: 7, bottom: 7 })
          .borderRadius(8)
          .onClick(() => {
            this.goPage(true, () => {
              this.settingsOpen = true;
            });
          })
        Text('刷新')
          .fontSize(12)
          .fontColor(this.running ? this.c().textMuted : this.c().textDim)
          .padding({ left: 7, right: 7, top: 7, bottom: 7 })
          .borderRadius(8)
          .enabled(this.running)
          .onClick(() => {
            this.catalogRequested = true;
            this.bridge.refreshWorkflows();
          })
        Text('任务')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .padding({ left: 7, right: 7, top: 7, bottom: 7 })
          .borderRadius(8)
          .onClick(() => {
            this.openTasks();
          })
        Text('断开')
          .fontSize(12)
          .fontColor(this.running ? this.c().textMuted : this.c().textDim)
          .padding({ left: 7, right: 7, top: 7, bottom: 7 })
          .borderRadius(8)
          .enabled(this.running)
          .onClick(() => {
            this.goPage(false, () => {
              this.disconnect();
            });
          })
      }
      .width('100%')
      .constraintSize({ minHeight: 46 })
      .alignItems(VerticalAlign.Center)

      Column({ space: 10 }) {
        // Dot + 连接标签 + 「· transport · 第 N 代」。 
        Row({ space: 7 }) {
          Column()
            .width(6)
            .height(6)
            .borderRadius(3)
            .backgroundColor(this.running ? this.c().ok : this.c().textDim)
          Text(this.label.split(' · ')[0])
            .fontSize(11.5)
            .fontColor(this.c().textMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(`· ${this.network} · 第 ${this.generation} 代`)
            .fontSize(10)
            .fontColor(this.c().textDim)
            .fontFamily('monospace')
          Blank()
          Text('导入')
            .fontSize(11)
            .fontColor(this.running ? this.c().accent : this.c().textDim)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor(this.running ? this.c().accentSoft : this.c().card)
            .borderRadius(8)
            .enabled(this.running)
            .onClick(() => {
              this.importLocalWorkflow();
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        this.WorkflowCatalog()
      }
      .width('100%')
      .layoutWeight(1)
      // 同 ConnectPanel：补 4vp 对齐 Android 的 18vp 内容边距。 
      .padding({ left: 4, right: 4 })
    }
    .width('100%')
    .height('100%')
  }

  /** 全局光谱光晕：根页面与整屏覆盖页共用同一份定义，保证底色完全一致。 */

  /** 视频首帧中央的播放按钮：点击后由父级切到内嵌播放器。 */
  @Builder
  PlayBadge() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(64)
        .height(64)
        .borderRadius(32)
        .backgroundColor('rgba(10,11,16,0.46)')
        .border({ width: 1, color: 'rgba(255,255,255,0.42)' })
        .backdropBlur(10)
      // 用 Polygon 画实心三角：字体里的 ▶ 会走 emoji 字体，渲染成彩色小图标。
      Polygon({ width: 20, height: 24 })
        .points([[0, 0], [20, 12], [0, 24]])
        .fill('#FFFFFF')
        .translate({ x: 4 })
    }
    .width(60)
    .height(60)
  }
  @Builder
  AppGlow() {
    Column()
      .width(460)
      .height(460)
      .borderRadius(230)
      .radialGradient({
        center: [230, 230],
        radius: 230,
        colors: [['rgba(139,92,246,0.38)', 0.0], ['rgba(139,92,246,0.12)', 0.55],
          ['rgba(139,92,246,0)', 1.0]],
      })
      .position({ x: -150, y: -130 })
    Column()
      .width(400)
      .height(400)
      .borderRadius(200)
      .radialGradient({
        center: [200, 200],
        radius: 200,
        colors: [['rgba(94,234,212,0.26)', 0.0], ['rgba(94,234,212,0.08)', 0.55],
          ['rgba(94,234,212,0)', 1.0]],
      })
      .position({ x: 190, y: 60 })
    Column()
      .width(380)
      .height(380)
      .borderRadius(190)
      .radialGradient({
        center: [190, 190],
        radius: 190,
        colors: [['rgba(244,114,182,0.24)', 0.0], ['rgba(244,114,182,0.07)', 0.55],
          ['rgba(244,114,182,0)', 1.0]],
      })
      .position({ x: 20, y: 560 })
  }
  private sessionTime(ms: number): string {
    const date = new Date(ms);
    const pad = (value: number): string => (value < 10 ? `0${value}` : `${value}`);
    return `${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${pad(date.getHours())}:${pad(date.getMinutes())}`;
  }

  /** 删除会话的确认：删掉就找不回来，先问一句。 */
  @Builder
  AiDeleteConfirm() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => { this.aiConfirmDeleteId = ''; })

      Column({ space: 10 }) {
        Text('删除这条会话？')
          .fontSize(15)
          .fontColor(this.c().text)
        Text('会话里的对话记录会被一起删除，无法恢复。')
          .fontSize(11.5)
          .lineHeight(17)
          .fontColor(this.c().textMuted)
          .width('100%')
        Row({ space: 8 }) {
          Blank()
          Text('取消')
            .fontSize(12)
            .fontColor(this.c().textDim)
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .borderRadius(10)
            .border({ width: 1, color: this.c().border })
            .onClick(() => { this.aiConfirmDeleteId = ''; })
          Text('删除')
            .fontSize(12)
            .fontColor('#FFFFFF')
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .borderRadius(10)
            .backgroundColor(this.c().err)
            .onClick(() => {
              this.ai.deleteSession(this.aiConfirmDeleteId);
              this.aiConfirmDeleteId = '';
              this.syncAi();
            })
        }
        .width('100%')
      }
      .width('78%')
      .alignItems(HorizontalAlign.Start)
      .padding(16)
      .backgroundColor(this.c().dialog)
      .borderRadius(18)
      .border({ width: 1, color: this.c().borderStrong })
    }
    .width('100%')
    .height('100%')
  }

  /** 历史会话：新建 / 切换 / 删除；会话之间的消息与操作记录互不影响。 */
  @Builder
  AiSessionsPanel() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => { this.aiChatsOpen = false; })

      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Text('历史会话').fontSize(15).fontColor(this.c().text).layoutWeight(1)
          Text('新建')
            .fontSize(12)
            .fontColor(this.c().accent)
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .onClick(() => {
              this.ai.newSession();
              this.syncAi();
              this.aiChatsOpen = false;
            })
          Text('✕')
            .fontSize(13)
            .fontColor(this.c().textDim)
            .padding(6)
            .onClick(() => { this.aiChatsOpen = false; })
        }
        .width('100%')

        Scroll() {
          Column({ space: 6 }) {
            ForEach(this.aiSessions, (item: AiSessionInfo) => {
              Row({ space: 8 }) {
                Column({ space: 2 }) {
                  Text(item.title)
                    .fontSize(12)
                    .fontColor(item.active ? this.c().accent : this.c().text)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(this.sessionTime(item.updatedAt))
                    .fontSize(9)
                    .fontFamily('monospace')
                    .fontColor(this.c().textDim)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Text('删除')
                  .fontSize(10)
                  .fontColor(this.c().err)
                  .padding(6)
                  .onClick(() => {
                    this.aiConfirmDeleteId = item.id;
                  })
              }
              .width('100%')
              .padding(10)
              .backgroundColor(item.active ? this.c().accentSoft : this.c().card)
              .borderRadius(10)
              .border({ width: 1, color: item.active ? this.c().accentBorder : this.c().border })
              .onClick(() => {
                this.ai.switchSession(item.id);
                this.syncAi();
                this.aiChatsOpen = false;
              })
            }, (item: AiSessionInfo) => `${item.id}:${item.updatedAt}`)
          }
          .width('100%')
          // 同上：会话只有一两条时也要贴顶，不能吊在面板中间。
          .constraintSize({ minHeight: '100%' })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
      }
      .width('92%')
      .height('60%')
      .padding(14)
      .backgroundColor(this.glassPanelColor())
      .backdropBlur(24)
      .borderRadius(20)
      .border({ width: 1, color: this.c().borderStrong })

      if (this.aiConfirmDeleteId.length > 0) {
        this.AiDeleteConfirm()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 任务页：顶栏（关闭 / 标题 + 队列计数 / 连接状态 / 刷新）+ 正文，对应 Android TaskScreen。 */
  /** 整屏覆盖页的底：纯色 + 与根页面完全相同的光晕（复用 AppGlow）。 */
  @Builder
  OverlayBackdrop() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.c().background)
      this.AppGlow()
    }
    .width('100%')
    .height('100%')
  }
  @Builder
  TasksPanel() {
    Stack() {
      this.OverlayBackdrop()
      Column({ space: 8 }) {
      Row({ space: 2 }) {
        Text('关闭')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .padding({ left: 7, right: 7, top: 7, bottom: 7 })
          .borderRadius(8)
          .margin({ right: 2 })
          .onClick(() => {
            this.closeTasks();
          })
        Column({ space: 2 }) {
          Text('任务')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(-0.2)
            .fontColor(this.c().text)
            .maxLines(1)
          // 队列计数只在连接时可信（Android 同理：queue 为 null 时不显示队列行）。 
          Text(this.running
            ? `队列：运行 ${this.queueRunning} / 等待 ${this.queuePending}`
            : `历史任务 ${this.tasks.length} 个`)
            .fontSize(9.5)
            .fontFamily('monospace')
            .letterSpacing(0.4)
            .fontColor(this.c().textDim)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        this.StatusPill()
        Text('刷新')
          .fontSize(12)
          .fontColor(this.running ? this.c().textMuted : this.c().textDim)
          .padding({ left: 7, right: 7, top: 7, bottom: 7 })
          .borderRadius(8)
          .enabled(this.running)
          .onClick(() => {
            this.refreshTaskState();
          })
      }
      .width('100%')
      .padding({ left: 4, right: 4 })
      .constraintSize({ minHeight: 46 })
      .alignItems(VerticalAlign.Center)

      this.TasksTab()
    }
    // 任务面板是整屏覆盖层，不在 MainPanel 的内边距里，需要自己避开系统栏。 
    .padding({
      left: 14,
      right: 14,
      top: 14 + px2vp(this.statusBarPx),
      bottom: 14 + px2vp(this.navBarPx),
    })
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().background)
    .transition(TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: 120 }))
      .animation({ duration: 240, curve: Curve.EaseOut }))
  }

  /** 网络质量检测：延迟 8 次 + 队列，够定位「网络慢」还是「显卡忙」。 */
  private async runNetworkCheck(): Promise<void> {
    let base = this.baseUrl.trim();
    while (base.length > 0 && base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (base.length === 0) {
      this.netVerdict = '未连接';
      this.netReason = '先连上 ComfyUI 再测。';
      return;
    }
    // 上一次还没跑完就再点入口：直接忽略，避免多轮结果叠在一起。
    if (this.netChecking) {
      return;
    }
    this.netChecking = true;
    this.netStage = '建立连接…';
    this.netRows = [];
    const client = http.createHttp();
    const times: number[] = [];
    let fails = 0;
    try {
      for (let i = 0; i < 8; i++) {
        this.netStage = `测延迟 ${i + 1}/8`;
        const started = Date.now();
        try {
          const res = await client.request(base + '/system_stats', {
            method: http.RequestMethod.GET,
            connectTimeout: 6000,
            readTimeout: 8000,
          });
          if (res.responseCode >= 200 && res.responseCode < 300) {
            times.push(Date.now() - started);
          } else {
            fails++;
          }
        } catch (err) {
          fails++;
        }
        if (i < 7) {
          await new Promise<void>((resolve) => setTimeout(() => resolve(), 200));
        }
      }
      const sorted = times.slice().sort((a: number, b: number) => a - b);
      const p50 = sorted.length > 0 ? sorted[Math.floor(sorted.length / 2)] : 0;
      const p95 = sorted.length > 0 ? sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * 0.95))] : 0;
      const jitter = sorted.length > 1 ? sorted[sorted.length - 1] - sorted[0] : 0;
      this.netRows = [
        `网络：${await this.networkLabel()}`,
        `延迟：p50 ${p50}ms · p95 ${p95}ms · 抖动 ${jitter}ms`,
        `稳定性：${8 - fails}/8 成功`,
      ];
      this.netStage = '测下载速度…';
      let mbps = 0;
      let ttfb = 0;
      try {
        const hist = await client.request(base + '/history?max_items=1', {
          method: http.RequestMethod.GET,
          connectTimeout: 6000,
          readTimeout: 8000,
        });
        const histBody = hist.result as string;
        const match = histBody.match(/"filename"\s*:\s*"([^"]+)"/);
        if (match !== null) {
          const viewUrl = base + '/view?filename=' + encodeURIComponent(match[1]) +
            '&type=output&subfolder=';
          const downloadClient = http.createHttp();
          let headersAt = 0;
          downloadClient.on('headersReceive', () => {
            if (headersAt === 0) {
              headersAt = Date.now();
            }
          });
          const viewStarted = Date.now();
          try {
            const view = await downloadClient.request(viewUrl, {
              method: http.RequestMethod.GET,
              connectTimeout: 6000,
              readTimeout: 20000,
              expectDataType: http.HttpDataType.ARRAY_BUFFER,
              maxLimit: 8388608,
            });
            ttfb = headersAt > 0 ? headersAt - viewStarted : Date.now() - viewStarted;
            const bytes = view.result as ArrayBuffer;
            const seconds = Math.max(0.001, (Date.now() - viewStarted) / 1000);
            mbps = bytes.byteLength * 8 / seconds / 1000000;
          } finally {
            downloadClient.destroy();
          }
        }
      } catch (err) {
      }
      this.netRows.push(mbps > 0
        ? `下载：约 ${mbps.toFixed(1)} Mbps · TTFB ${ttfb}ms`
        : '下载：没有可测的产物，跳过');
      this.netStage = '检查服务端…';
      let running = 0;
      let pending = 0;
      try {
        const q = await client.request(base + '/queue', {
          method: http.RequestMethod.GET,
          connectTimeout: 6000,
          readTimeout: 8000,
        });
        const body = q.result as string;
        running = (body.split('"running"')[1] ?? '').split('{').length - 1;
        pending = (body.split('"pending"')[1] ?? '').split('{').length - 1;
      } catch (err) {
      }
      this.netRows.push(`服务端：运行 ${running} · 排队 ${pending}`);
      if (this.wsOpens === 0 || this.wsLastFrameAtMs === 0) {
        this.netRows.push('长连接：本次未建立 WS，跳过');
      } else {
        const ageSec = Math.max(0, Math.floor((Date.now() - this.wsLastFrameAtMs) / 1000));
        this.netRows.push(`长连接：最后帧 ${ageSec}s 前 · 建连 ${this.wsOpens} 次`);
      }
      let score = 0;
      score += p50 <= 40 ? 35 : (p50 <= 120 ? 22 : 5);
      score += fails === 0 ? 35 : (fails === 1 ? 15 : 0);
      score += mbps > 0 ? (mbps >= 8 ? 30 : (mbps >= 2 ? 16 : 4)) : 20;
      this.netScore = score;
      this.netVerdict = score >= 85 ? '优' : (score >= 60 ? '良' : '差');
      this.netReason = fails >= 2 ? `连接不稳定：8 次探测失败 ${fails} 次。`
        : (p50 > 120 ? `延迟偏高：p50 ${p50}ms。` : '延迟与稳定性在可接受范围。');
      this.netSuggestion = fails >= 2
        ? '检查 Wi-Fi 信号或换 5G；中继不稳时优先直连。'
        : (p50 > 120 ? '延迟高多与中继/跨网有关；同局域网应低于 40ms。'
          : (running > 0 ? '服务端有任务在跑，慢可能是显卡忙而不是网络。' : '网络正常。'));
    } finally {
      client.destroy();
      this.netChecking = false;
    }
  }

  private async networkLabel(): Promise<string> {
    try {
      const net = await connection.getDefaultNet();
      if (net === null || net.netId === 0) {
        return '离线';
      }
      const caps = await connection.getNetCapabilities(net);
      const types: connection.NetBearType[] = caps.bearerTypes;
      if (types.includes(connection.NetBearType.BEARER_WIFI)) {
        return 'Wi-Fi';
      }
      if (types.includes(connection.NetBearType.BEARER_CELLULAR)) {
        return '蜂窝网络';
      }
      if (types.includes(connection.NetBearType.BEARER_ETHERNET)) {
        return '以太网';
      }
      return '其他';
    } catch (err) {
      return '未知';
    }
  }

  @Builder
  NetCheckDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
        .onClick(() => { this.netCheckOpen = false; })
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          Text('网络质量检测').fontSize(16).fontColor(this.c().text).layoutWeight(1)
          Text('关闭').fontSize(12).fontColor(this.c().textMuted)
            .padding(6)
            .onClick(() => { this.netCheckOpen = false; })
        }
        .width('100%')
        if (this.netChecking) {
          Row({ space: 10 }) {
            LoadingProgress().width(20).height(20).color(this.c().accent)
            Text(this.netStage).fontSize(12.5).fontColor(this.c().textMuted)
          }
          .width('100%')
        } else if (this.netVerdict.length > 0) {
          Row({ space: 8 }) {
            Text(this.netVerdict).fontSize(22).fontColor(this.c().accent)
            Text(`${this.netScore} 分`).fontSize(12).fontColor(this.c().textMuted)
          }
          .width('100%')
          Text(this.netReason).fontSize(12.5).fontColor(this.c().text).width('100%')
          Column({ space: 4 }) {
            ForEach(this.netRows, (row: string, index: number) => {
              Text(row).fontSize(11).fontColor(this.c().text).width('100%')
            }, (row: string, index: number) => `${index}:${row}`)
          }
          .width('100%')
          Text('建议：' + this.netSuggestion).fontSize(11.5).fontColor(this.c().textMuted).width('100%')
        }
      }
      .width('86%')
      .padding(18)
      .backgroundColor(this.c().dialog)
      .borderRadius(20)
      .border({ width: 1, color: this.c().border })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .position({ x: 0, y: 0 })
  }

  /** 设置 → AI 助手页的华为账号卡片；未登录时点击卡片登录。 */
  @Builder
  HuaweiAccountCard() {
    Row({ space: 12 }) {
      if (this.huaweiLoggedIn && this.huaweiAvatar.length > 0 && !this.huaweiAvatarBroken) {
        Image(this.huaweiAvatar)
          .width(42)
          .height(42)
          .borderRadius(21)
          .objectFit(ImageFit.Cover)
          .border({ width: 1, color: this.c().border })
          .onError(() => { this.huaweiAvatarBroken = true; })
      } else {
        Stack() {
          Text(this.huaweiNickname.length > 0 ? this.huaweiNickname.substring(0, 1) : '华')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
        }
        .width(42)
        .height(42)
        .borderRadius(21)
        .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })
      }

      Column({ space: 3 }) {
        Row({ space: 6 }) {
          Text(this.huaweiLoggedIn ? this.huaweiNickname : '华为账号')
            .fontSize(14)
            .fontColor(this.c().text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.huaweiLoggedIn) {
            Text('已登录')
              .fontSize(8.5)
              .fontColor(this.c().ok)
              .padding({ left: 5, right: 5, top: 2, bottom: 2 })
              .backgroundColor(this.c().okSoft)
              .borderRadius(5)
          }
        }
        Text(this.huaweiLoggedIn
          ? 'AI 助手已关联华为账号'
          : (this.huaweiLoginBusy ? '正在登录…' : '登录华为账号后使用 AI 助手'))
          .fontSize(10.5)
          .fontColor(this.c().textDim)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.huaweiLoggedIn) {
        Text('退出登录')
          .fontSize(11)
          .fontColor(this.c().textMuted)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .borderRadius(8)
          .border({ width: 1, color: this.c().border })
          .onClick(() => { this.logoutHuawei(); })
      } else {
        Text(this.huaweiLoginBusy ? '登录中…' : '登录')
          .fontSize(11)
          .fontColor(this.c().accent)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .borderRadius(8)
          .backgroundColor(this.c().accentSoft)
          .onClick(() => { this.requireHuaweiLogin(null); })
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(this.c().card)
    .borderRadius(16)
    .border({ width: 1, color: this.c().border })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      if (!this.huaweiLoggedIn && !this.huaweiLoginBusy) {
        this.requireHuaweiLogin(null);
      }
    })
  }

  @Builder
  AiSettingsPage() {
    Stack() {
      this.OverlayBackdrop()
      Column({ space: 10 }) {
        Row({ space: 2 }) {
          Text('‹ 返回')
            .fontSize(13)
            .fontColor(this.c().textDim)
            .padding({ left: 7, right: 7, top: 7, bottom: 7 })
            .borderRadius(8)
            .onClick(() => { this.aiPageOpen = false; })
          Text('AI 助手')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(-0.2)
            .fontColor(this.c().text)
            .layoutWeight(1)
        }
        .width('100%')
        .constraintSize({ minHeight: 46 })
        .alignItems(VerticalAlign.Center)
        .padding({ left: 4, right: 4 })

        Scroll() {
          Column({ space: 12 }) {
            this.HuaweiAccountCard()

            if (!this.huaweiLoggedIn) {
              Text('使用 AI 助手前需先登录华为账号。')
                .fontSize(11).lineHeight(17).fontColor(this.c().textMuted)
                .width('100%').padding({ left: 4, right: 4 })
            } else {
            Row({ space: 8 }) {
              Column({ space: 3 }) {
                Text('启用 AI 助手').fontSize(14).fontColor(AI_AVAILABLE ? this.c().text : this.c().textDim)
                Text(AI_AVAILABLE ? '关闭后悬浮球隐藏，不发起请求' : AI_NOTICE)
                  .fontSize(10.5).fontColor(this.c().textDim)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.aiEnabled && AI_AVAILABLE })
                .enabled(AI_AVAILABLE)
                .onChange((value: boolean) => {
                  if (!this.huaweiLoggedIn) {
                    this.requireHuaweiLogin(null);
                    return;
                  }
                  const next: AiConfig = {
                    baseUrl: this.ai.config.baseUrl,
                    model: this.ai.config.model,
                    apiKey: this.ai.config.apiKey,
                    enabled: value,
                    autoSubmit: this.ai.config.autoSubmit,
                    maxRounds: this.ai.config.maxRounds ?? 8,
                  };
                  this.ai.saveConfig(next);
                  this.aiEnabled = value;
                  this.syncAi();
                })
            }
            .width('100%')
            .padding(14)
            .backgroundColor(this.c().card)
            .borderRadius(16)
            .border({ width: 1, color: this.c().border })

            if (this.aiEnabled) {
              Column({ space: 8 }) {
                Row({ space: 8 }) {
                  Text('服务商').fontSize(10.5).fontColor(this.c().textMuted)
                  // 不用 Select、也不用 bindMenu：前者弹层底色跟系统走，后者外面套一圈
                  // 系统描边（深色下是一圈白），这里用 bindPopup 自己控制容器颜色。
                  Text(`${this.aiProviderName()}  ▾`)
                    .fontSize(11)
                    .fontColor(this.c().text)
                    .layoutWeight(1)
                    .height(34)
                    .padding({ left: 10, right: 10 })
                    .backgroundColor(this.c().cardStrong)
                    .borderRadius(10)
                    .border({ width: 1, color: this.c().border })
                    .textAlign(TextAlign.Start)
                    .onClick(() => { this.aiProviderMenuOpen = true; })
                    .bindPopup(this.aiProviderMenuOpen, {
                      builder: this.AiProviderMenu(),
                      placement: Placement.Bottom,
                      popupColor: this.c().dialog,
                      enableArrow: false,
                      autoCancel: true,
                      radius: 12,
                      onStateChange: (event) => {
                        if (!event.isVisible) {
                          this.aiProviderMenuOpen = false;
                        }
                      },
                    })
                }
                .width('100%')
                TextInput({ text: this.aiBaseUrl, placeholder: '接口地址（OpenAI 兼容）' })
                  .fontSize(11).height(36).fontColor(this.c().text).placeholderColor(this.c().textDim)
                  .onChange((value: string) => { this.aiBaseUrl = value; })
                TextInput({ text: this.aiModel, placeholder: '模型名' })
                  .fontSize(11).height(36).fontColor(this.c().text).placeholderColor(this.c().textDim)
                  .onChange((value: string) => { this.aiModel = value; })
                TextInput({ text: this.aiKey, placeholder: 'API Key（只存本机）' })
                  .type(InputType.Password).fontSize(11).height(36).fontColor(this.c().text).placeholderColor(this.c().textDim)
                  .onChange((value: string) => { this.aiKey = value; })
                Row({ space: 8 }) {
                  Text('AI 修改后自动提交').fontSize(10.5).fontColor(this.c().textMuted).layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.aiAutoSubmit })
                    .onChange((value: boolean) => { this.aiAutoSubmit = value; })
                }
                .width('100%')
                Row({ space: 8 }) {
                  Text('上下文用模型压缩').fontSize(10.5).fontColor(this.c().textMuted).layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.aiModelCompression })
                    .onChange((value: boolean) => { this.aiModelCompression = value; })
                }
                .width('100%')
                Text('关闭：本地机械摘要（免费、确定）；开启：超预算时多一次模型总结。')
                  .fontSize(9).fontColor(this.c().textDim).width('100%')
                Row({ space: 8 }) {
                  Text('单轮工具轮数上限').fontSize(10.5).fontColor(this.c().textMuted).layoutWeight(1)
                  Text('−')
                    .fontSize(14).fontColor(this.c().accent)
                    .width(28).height(28).textAlign(TextAlign.Center)
                    .backgroundColor(this.c().cardStrong).borderRadius(8)
                    .onClick(() => { this.aiMaxRounds = Math.max(2, this.aiMaxRounds - 1); })
                  Text(`${this.aiMaxRounds}`).fontSize(11.5).fontColor(this.c().text).width(24).textAlign(TextAlign.Center)
                  Text('+')
                    .fontSize(14).fontColor(this.c().accent)
                    .width(28).height(28).textAlign(TextAlign.Center)
                    .backgroundColor(this.c().cardStrong).borderRadius(8)
                    .onClick(() => { this.aiMaxRounds = Math.min(20, this.aiMaxRounds + 1); })
                }
                .width('100%')
                Text('保存').fontSize(12).fontColor(this.c().accent)
                  .onClick(() => {
                    const next: AiConfig = {
                      baseUrl: this.aiBaseUrl.trim(),
                      model: this.aiModel.trim(),
                      apiKey: this.aiKey.trim(),
                      enabled: true,
                      autoSubmit: this.aiAutoSubmit,
                      maxRounds: this.aiMaxRounds,
                      modelCompression: this.aiModelCompression,
                    };
                    this.ai.saveConfig(next);
                    this.aiEnabled = true;
                    this.syncAi();
                    promptAction.showToast({ message: '已保存', duration: 1600 });
                  })
              }
              .width('100%')
              .padding(14)
              .backgroundColor(this.c().card)
              .borderRadius(16)
              .border({ width: 1, color: this.c().border })
            }

            Text('API Key 只保存在本机安全存储；启用后，工作流结构与参数会发送给你配置的模型服务商。')
              .fontSize(10.5).lineHeight(16).fontColor(this.c().textDim).width('100%')
            }
          }
          .width('100%')
          .padding({ left: 4, right: 4, top: 4, bottom: 16 })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
      }
      .padding({
        left: 14,
        right: 14,
        top: 14 + px2vp(this.statusBarPx),
        bottom: 14 + px2vp(this.navBarPx),
      })
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
  }

  private isSeedField(field: WorkflowFieldView): boolean {
    return field.widget && !field.linked && field.type === 'INT' &&
      field.inputName.toLowerCase().indexOf('seed') >= 0;
  }

  private randomSeed(): number {
    return Math.floor(Math.random() * 2147483646) + 1;
  }

  /** 提交前按“每次随机”改写种子，并记录本次实际值。 */
  private prepareSeeds(): void {
    this.view.nodes.forEach((node: WorkflowNodeView) => {
      // 关闭或不可达的节点不会提交，跳过。
      if (!node.reachable || !node.enabled) {
        return;
      }
      node.fields.forEach((field: WorkflowFieldView) => {
        if (!this.isSeedField(field)) {
          return;
        }
        const key = this.editKey(node.id, field.inputName);
        if (this.seedPrefs.isEvery(this.selectedPath, node.id)) {
          const seed = this.randomSeed();
          this.edits.set(key, seed);
          this.seedPrefs.rememberSeed(this.selectedPath, node.id, seed);
        } else {
          const raw = this.edits.has(key) ? this.edits.get(key) : field.value;
          if (raw === null || raw === undefined) {
            return;
          }
          const value = typeof raw === 'number' ? raw : Number(raw);
          if (!Number.isNaN(value)) {
            this.seedPrefs.rememberSeed(this.selectedPath, node.id, value);
          }
        }
      });
    });
    this.editTick++;
  }

  @Builder
  SeedActions(field: WorkflowFieldView) {
    Row({ space: 8 }) {
      Text('随机').fontSize(10).fontColor(this.c().accent)
        .padding({ left: 9, right: 9, top: 5, bottom: 5 })
        .backgroundColor(this.c().accentSoft).borderRadius(8)
        .onClick(() => { this.setFieldText(field, `${this.randomSeed()}`); })
      Text('使用上次').fontSize(10).fontColor(this.c().accent)
        .padding({ left: 9, right: 9, top: 5, bottom: 5 })
        .backgroundColor(this.c().accentSoft).borderRadius(8)
        .onClick(() => {
          const last = this.seedPrefs.lastSeed(this.selectedPath, field.nodeId);
          if (last >= 0) {
            this.setFieldText(field, `${last}`);
          }
        })
      Blank()
      Text('每次随机').fontSize(10).fontColor(this.c().textMuted)
      Toggle({ type: ToggleType.Switch,
        isOn: this.seedPrefs.isEvery(this.selectedPath, field.nodeId) })
        .enabled(this.nodeFieldEnabled(field.nodeId))
        .selectedColor(this.c().accent)
        .switchPointColor(this.c().accentInk)
        .onChange((value: boolean) => {
          this.seedPrefs.setEvery(this.selectedPath, field.nodeId, value);
          this.seedTick++;
        })
    }
    .width('100%')
    .id(`seed-${field.nodeId}-${field.inputName}-${this.seedTick}`)
  }

  @Builder
  BackupExportDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
        .onClick(() => { this.backupExportOpen = false; })
      Column({ space: 10 }) {
        Text('导出本地备份？')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.c().text)
        Text('文件将保存到手机 Download 目录。')
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.c().textMuted)
          .width('100%')
        Row({ space: 10 }) {
          Text('取消')
            .fontSize(12.5)
            .fontColor(this.c().textMuted)
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .backgroundColor(this.c().card)
            .borderRadius(10)
            .onClick(() => { this.backupExportOpen = false; })
          Text('导出')
            .fontSize(12.5)
            .fontColor('#FFFFFF')
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })
            .borderRadius(10)
            .onClick(() => {
              this.backupExportOpen = false;
              this.exportBackup();
            })
        }
        .width('100%')
        .margin({ top: 4 })
        .justifyContent(FlexAlign.End)
      }
      .width('84%')
      .padding(18)
      .backgroundColor(this.c().dialog)
      .borderRadius(20)
      .border({ width: 1, color: this.c().border })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .position({ x: 0, y: 0 })
  }

  @Builder
  BackupImportDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
        .onClick(() => { this.backupImportOpen = false; })
      Column({ space: 10 }) {
        Text('导入本地备份？')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.c().text)
        Text('本地记录将被覆盖，该操作不可撤回。是否确认继续？')
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.c().textMuted)
          .width('100%')
        Row({ space: 10 }) {
          Text('取消')
            .fontSize(12.5)
            .fontColor(this.c().textMuted)
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .backgroundColor(this.c().card)
            .borderRadius(10)
            .onClick(() => { this.backupImportOpen = false; })
          Text('继续导入')
            .fontSize(12.5)
            .fontColor('#FFFFFF')
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })
            .borderRadius(10)
            .onClick(() => {
              this.backupImportOpen = false;
              this.importBackup();
            })
        }
        .width('100%')
        .margin({ top: 4 })
        .justifyContent(FlexAlign.End)
      }
      .width('84%')
      .padding(18)
      .backgroundColor(this.c().dialog)
      .borderRadius(20)
      .border({ width: 1, color: this.c().border })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .position({ x: 0, y: 0 })
  }

  @Builder
  LocalWorkflowDeleteDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
        .onClick(() => { this.localDeletePath = ''; })
      Column({ space: 10 }) {
        Text('删除本地工作流？')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.c().text)
        Text('只会删除本机的导入副本，不影响主机上的工作流文件。')
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.c().textMuted)
          .width('100%')
        Row({ space: 10 }) {
          Text('取消')
            .fontSize(12.5)
            .fontColor(this.c().textMuted)
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .backgroundColor(this.c().card)
            .borderRadius(10)
            .onClick(() => { this.localDeletePath = ''; })
          Text('删除')
            .fontSize(12.5)
            .fontColor('#FFFFFF')
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })
            .borderRadius(10)
            .onClick(() => { this.deleteLocalWorkflow(); })
        }
        .width('100%')
        .margin({ top: 4 })
        .justifyContent(FlexAlign.End)
      }
      .width('84%')
      .padding(18)
      .backgroundColor(this.c().dialog)
      .borderRadius(20)
      .border({ width: 1, color: this.c().border })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .position({ x: 0, y: 0 })
  }

  @Builder
  FreeMemoryDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
        .onClick(() => { this.freeDialogOpen = false; })
      Column({ space: 8 }) {
        Text('释放主机显存？').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.c().text)
        Text('会卸载 ComfyUI 当前加载的模型、LoRA、VAE 等，释放显存和内存。')
          .fontSize(12).fontColor(this.c().text)
        Text('不会影响已保存的工作流、参数和产物。下次运行需要重新加载模型，第一轮会明显变慢。')
          .fontSize(11.5).fontColor(this.c().textMuted)
        Text('如果主机上还有别的客户端在用，也会受影响。')
          .fontSize(11.5).fontColor(this.c().textMuted)
        Row({ space: 10 }) {
          Text('取消')
            .fontSize(12.5).fontColor(this.c().textMuted)
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .backgroundColor(this.c().card).borderRadius(10)
            .onClick(() => { this.freeDialogOpen = false; })
          Text('释放')
            .fontSize(12.5).fontColor('#FFFFFF')
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })
            .borderRadius(10)
            .onClick(() => {
              this.freeDialogOpen = false;
              this.startFreeCooldown();
              this.freeHostMemory();
            })
        }
        .width('100%')
        .margin({ top: 6 })
        .justifyContent(FlexAlign.End)
      }
      .width('86%')
      .padding(18)
      .backgroundColor(this.c().dialog)
      .borderRadius(20)
      .border({ width: 1, color: this.c().border })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .position({ x: 0, y: 0 })
  }

  @Builder
  ReviewPromptDialog() {
    Column() {
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          Text('★')
            .fontSize(17)
            .fontColor(this.c().warn)
            .width(30)
            .height(30)
            .textAlign(TextAlign.Center)
            .backgroundColor(this.c().warnSoft)
            .borderRadius(10)
          Text('使用反馈')
            .fontSize(10.5)
            .fontColor(this.c().accent)
            .padding({ left: 9, right: 9, top: 4, bottom: 4 })
            .backgroundColor(this.c().accentSoft)
            .borderRadius(999)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text('喜欢 ComfyPilot 吗？')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.c().text)
          .width('100%')

        Text('如果它帮你更顺手地跑工作流，欢迎到华为应用市场留下一句评价。你的每一条反馈，都会让 ComfyPilot 变得更好。')
          .fontSize(12.5)
          .lineHeight(20)
          .fontColor(this.c().textMuted)
          .width('100%')

        Column({ space: 6 }) {
          Text('★★★★★')
            .fontSize(24)
            .letterSpacing(4)
            .fontColor(this.c().warn)
          Text('你的评价对我们很重要')
            .fontSize(10.5)
            .fontColor(this.c().textDim)
        }
        .width('100%')
        .padding({ top: 4, bottom: 2 })
        .alignItems(HorizontalAlign.Center)
        .backgroundColor(this.c().card)
        .borderRadius(14)
        .padding({ top: 12, bottom: 12 })

        Row({ space: 8 }) {
          Text('暂不评价')
            .fontSize(12.5)
            .fontColor(this.c().textMuted)
            .textAlign(TextAlign.Center)
            .padding({ left: 14, right: 14, top: 11, bottom: 11 })
            .backgroundColor(this.c().card)
            .borderRadius(12)
            .border({ width: 1, color: this.c().borderStrong })
            .onClick(() => this.closeReviewPrompt())
          Text('去应用市场评价')
            .fontSize(12.5)
            .fontColor('#FFFFFF')
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ left: 12, right: 12, top: 11, bottom: 11 })
            .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })
            .borderRadius(12)
            .onClick(() => this.openReviewGuide())
        }
        .width('100%')

        Text('感谢你帮助 ComfyPilot 变得更好')
          .fontSize(9.5)
          .fontColor(this.c().textDim)
          .width('100%')
          .textAlign(TextAlign.Center)
      }
      .width('88%')
      .padding(20)
      .backgroundColor(this.c().dialog)
      .borderRadius(22)
      .border({ width: 1, color: this.c().borderStrong })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#99000000')
    .position({ x: 0, y: 0 })
    .zIndex(200)
  }

  private closeReviewPrompt(): void {
    this.reviewPromptOpen = false;
  }

  private startReviewTracking(): void {
    if (this.reviewSessionStartedAt > 0) {
      return;
    }
    const context = (this.uiContext ?? getContext(this)) as common.Context;
    this.reviewStore.load(context).then(() => {
      if (!this.pageVisible || this.reviewSessionStartedAt > 0) {
        return;
      }
      this.reviewSessionStartedAt = Date.now();
      if (this.reviewCheckpointTimer === -1) {
        this.reviewCheckpointTimer = setInterval(() => this.checkpointReviewUsage(), 30000);
      }
      if (!this.reviewStore.isReminded() &&
        this.reviewStore.usageMs() >= REVIEW_USAGE_THRESHOLD_MS) {
        // 先记录一次性标记，再弹窗；无论用户点评价还是暂不评价，本机后续都不再弹。
        this.reviewStore.markReminded();
        this.reviewPromptOpen = true;
      }
    }).catch(() => {});
  }

  /** 定期把前台时长写入本地，应用被直接杀掉时最多损失约 30 秒。 */
  private checkpointReviewUsage(): void {
    if (this.reviewSessionStartedAt <= 0) {
      return;
    }
    const now = Date.now();
    const elapsed = now - this.reviewSessionStartedAt;
    if (elapsed <= 0) {
      return;
    }
    this.reviewSessionStartedAt = now;
    this.reviewStore.addUsage(elapsed);
  }

  private stopReviewTracking(): void {
    if (this.reviewCheckpointTimer !== -1) {
      clearInterval(this.reviewCheckpointTimer);
      this.reviewCheckpointTimer = -1;
    }
    if (this.reviewSessionStartedAt > 0) {
      const elapsed = Date.now() - this.reviewSessionStartedAt;
      this.reviewSessionStartedAt = 0;
      this.reviewStore.addUsage(elapsed);
    }
  }

  private openReviewGuide(): void {
    this.reviewPromptOpen = false;
    const context = this.uiContext;
    if (context === null) {
      promptAction.showToast({ message: '暂时无法打开华为应用市场', duration: 1800 });
      return;
    }
    if (deviceInfo.sdkApiVersion >= 20 &&
      canIUse('SystemCapability.AppGalleryService.Distribution.Comment')) {
      try {
        commentManager.showCommentDialog(context).catch((_err: BusinessError) => {
          // 用户未登录华为账号、已评价过或达到弹窗次数上限时，退回应用详情页。
          this.openReviewMarketPage(context);
        });
      } catch (err) {
        this.openReviewMarketPage(context);
      }
      return;
    }
    this.openReviewMarketPage(context);
  }

  private openReviewMarketPage(context: common.UIAbilityContext): void {
    try {
      productViewManager.loadProduct(
        context,
        { parameters: { bundleName: 'com.fly.comfypilot' } } as Want,
        {
          onError: (err: BusinessError) => {
            promptAction.showToast({
              message: `打开应用市场失败：${err.code}`,
              duration: 1800,
            });
          },
        },
      );
    } catch (err) {
      promptAction.showToast({ message: '暂时无法打开华为应用市场', duration: 1800 });
    }
  }

  @Builder
  WeakNetworkConfirm() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
        .onClick(() => { this.weakNetwork = false; this.weakDialogOpen = false; })
      Column({ space: 8 }) {
        Text('开启弱网模式？').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.c().text)
        Text('开启后以下行为会改变：').fontSize(12.5).fontColor(this.c().text)
        Text('· 状态轮询从 2 秒降到 15 秒').fontSize(11.5).fontColor(this.c().textMuted)
        Text('· AI 上下文强制用本地机械摘要（不额外调模型）').fontSize(11.5).fontColor(this.c().textMuted)
        Text('· 不再播放多帧采样动画，只保留单帧预览').fontSize(11.5).fontColor(this.c().textMuted)
        Text('· 上传图片压缩更狠（长边 1536）').fontSize(11.5).fontColor(this.c().textMuted)
        Text('· 下载超时放宽，失败自动重试').fontSize(11.5).fontColor(this.c().textMuted)
        Text('随时可以在同一位置关闭。').fontSize(10.5).fontColor(this.c().textDim)
        Row({ space: 10 }) {
          Text('取消')
            .fontSize(12.5).fontColor(this.c().textMuted)
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .backgroundColor(this.c().card).borderRadius(10)
            .onClick(() => { this.weakNetwork = false; this.weakDialogOpen = false; })
          Text('开启')
            .fontSize(12.5).fontColor('#FFFFFF')
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })
            .borderRadius(10)
            .onClick(() => {
              this.weakDialogOpen = false;
              this.setWeakNetwork(true);
            })
        }
        .width('100%')
        .margin({ top: 6 })
        .justifyContent(FlexAlign.End)
      }
      .width('86%')
      .padding(18)
      .backgroundColor(this.c().dialog)
      .borderRadius(20)
      .border({ width: 1, color: this.c().border })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .position({ x: 0, y: 0 })
  }

  @Builder
  MaskUnsupportedDialog() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
        .onClick(() => { this.maskUnsupportedOpen = false; })
      Column({ space: 8 }) {
        Text('无法编辑蒙版')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.c().text)
        Text('当前图片是直接使用主机上的文件名，本次没有上传原图。')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .lineHeight(18)
        Text('请先点击「更换图片」上传一张图片，再编辑蒙版。')
          .fontSize(12)
          .fontColor(this.c().textMuted)
          .lineHeight(18)
        Row({ space: 10 }) {
          Text('知道了')
            .fontSize(12.5)
            .fontColor('#FFFFFF')
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })
            .borderRadius(10)
            .onClick(() => { this.maskUnsupportedOpen = false; })
        }
        .width('100%')
        .margin({ top: 6 })
        .justifyContent(FlexAlign.End)
      }
      .width('86%')
      .padding(18)
      .backgroundColor(this.c().dialog)
      .borderRadius(20)
      .border({ width: 1, color: this.c().border })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .position({ x: 0, y: 0 })
  }

  private copyDiagnosticsLogs(): void {
    if (this.logs.length === 0) {
      promptAction.showToast({ message: '暂无日志', duration: 1600 });
      return;
    }
    try {
      const data: pasteboard.PasteData =
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.logs.join('\n'));
      pasteboard.getSystemPasteboard().setDataSync(data);
      promptAction.showToast({ message: '已复制日志', duration: 1600 });
    } catch (err) {
      promptAction.showToast({ message: this.errorText(err), duration: 1600 });
    }
  }

  private clearDiagnosticsLogs(): void {
    this.logs = [];
    promptAction.showToast({ message: '已清空日志', duration: 1600 });
  }

  @Builder
  DiagnosticsPage() {
    Stack() {
      this.OverlayBackdrop()
      Column({ space: 10 }) {
        Row({ space: 2 }) {
          Text('‹ 返回')
            .fontSize(13)
            .fontColor(this.c().textDim)
            .padding({ left: 7, right: 7, top: 7, bottom: 7 })
            .borderRadius(8)
            .onClick(() => {
              this.goPage(false, () => {
                this.diagnosticsOpen = false;
              });
            })
          Text('诊断')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(-0.2)
            .fontColor(this.c().text)
            .layoutWeight(1)
          Text('复制')
            .fontSize(12)
            .fontColor(this.c().textMuted)
            .padding({ left: 7, right: 7, top: 7, bottom: 7 })
            .borderRadius(8)
            .onClick(() => { this.copyDiagnosticsLogs(); })
          Text('清空')
            .fontSize(12)
            .fontColor(this.c().textMuted)
            .padding({ left: 7, right: 7, top: 7, bottom: 7 })
            .borderRadius(8)
            .onClick(() => { this.clearDiagnosticsLogs(); })
        }
        .width('100%')
        .constraintSize({ minHeight: 46 })
        .alignItems(VerticalAlign.Center)
        .padding({ left: 4, right: 4 })

        this.LogsTab()
      }
      .padding({
        left: 14,
        right: 14,
        top: 14 + px2vp(this.statusBarPx),
        bottom: 14 + px2vp(this.navBarPx),
      })
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  AdvancedPage() {
    Stack() {
      this.OverlayBackdrop()
      Column({ space: 10 }) {
        Row({ space: 2 }) {
          Text('‹ 返回')
            .fontSize(13)
            .fontColor(this.c().textDim)
            .padding({ left: 7, right: 7, top: 7, bottom: 7 })
            .borderRadius(8)
            .onClick(() => { this.advancedOpen = false; })
          Text('高级')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(-0.2)
            .fontColor(this.c().text)
            .layoutWeight(1)
        }
        .width('100%')
        .constraintSize({ minHeight: 46 })
        .alignItems(VerticalAlign.Center)
        .padding({ left: 4, right: 4 })

        Row({ space: 8 }) {
          Column({ space: 3 }) {
            Text('诊断日志').fontSize(14).fontColor(this.c().text)
            Text('连接、任务与错误事件').fontSize(10.5).fontColor(this.c().textDim)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Text('›').fontSize(16).fontColor(this.c().textDim)
        }
        .width('100%')
        .padding(14)
        .backgroundColor(this.c().card)
        .borderRadius(16)
        .border({ width: 1, color: this.c().border })
        .onClick(() => { this.diagnosticsOpen = true; })

        Row({ space: 8 }) {
          Column({ space: 3 }) {
            Text('忽略本地校验，强制提交').fontSize(14).fontColor(this.c().text)
            Text('本地有报错也照样发给服务器，由 ComfyUI 判定')
              .fontSize(10.5).fontColor(this.c().textDim)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.forceSubmit })
            .onChange((value: boolean) => { this.setForceSubmit(value); })
        }
        .width('100%')
        .padding(14)
        .backgroundColor(this.c().card)
        .borderRadius(16)
        .border({ width: 1, color: this.c().border })

        Row({ space: 8 }) {
          Column({ space: 3 }) {
            Text('弱网模式').fontSize(14).fontColor(this.c().text)
            Text('状态轮询降到 15 秒；AI 上下文强制走本地摘要')
              .fontSize(10.5).fontColor(this.c().textDim)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.weakNetwork })
            .onChange((value: boolean) => {
              if (value) {
                this.weakNetwork = true;
                this.weakDialogOpen = true;
              } else {
                this.setWeakNetwork(false);
              }
            })
        }
        .width('100%')
        .padding(14)
        .backgroundColor(this.c().card)
        .borderRadius(16)
        .border({ width: 1, color: this.c().border })

        Row({ space: 8 }) {
          Column({ space: 3 }) {
            Text('恢复所有参数设置为默认').fontSize(14).fontColor(this.c().text)
            Text('清除本机保存的参数草稿，不影响主机').fontSize(10.5).fontColor(this.c().textDim)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Text('›').fontSize(16).fontColor(this.c().textDim)
        }
        .width('100%')
        .padding(14)
        .backgroundColor(this.c().card)
        .borderRadius(16)
        .border({ width: 1, color: this.c().border })
        .onClick(() => {
          this.openPromptConfirm(
            '恢复所有参数？',
            '会清除本机保存的所有工作流参数，下次打开工作流时按文件默认值显示。不会影响主机上的工作流文件。',
            '恢复默认',
            true,
            () => {
              this.draftStore.clearAll();
              this.edits.clear();
              this.editTick++;
              promptAction.showToast({ message: '已恢复，重新打开工作流生效', duration: 1600 });
            },
          );
        })
      }
      .padding({
        left: 14,
        right: 14,
        top: 14 + px2vp(this.statusBarPx),
        bottom: 14 + px2vp(this.navBarPx),
      })
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  SettingsPanel() {
    Row({ space: 8 }) {
      Text('设置')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.c().text)
        .layoutWeight(1)
      this.GhostAction('返回', true, () => {
        this.goPage(false, () => {
          this.settingsOpen = false;
        });
      })
    }
    .width('100%')

    Text('外观').fontSize(11).fontColor(this.c().textDim).width('100%').textAlign(TextAlign.Start)
    Row({ space: 6 }) {
      Button('跟随系统')
        .layoutWeight(1)
        .height(36)
        .fontSize(12)
        .borderRadius(11)
        .backgroundColor(this.appearanceMode === 'system' ? this.c().accentSoft : this.c().card)
        .fontColor(this.appearanceMode === 'system' ? this.c().text : this.c().textDim)
        .border({ width: 1, color: this.appearanceMode === 'system' ? this.c().accentBorder : this.c().border })
        .scale(this.pressScaleOptions('appearance-system'))
        .onTouch((event: TouchEvent) => this.onPressTouch(event, 'appearance-system'))
        .onClick(() => this.setAppearance('system'))
      Button('深色')
        .layoutWeight(1)
        .height(36)
        .fontSize(12)
        .borderRadius(11)
        .backgroundColor(this.appearanceMode === 'dark' ? this.c().accentSoft : this.c().card)
        .fontColor(this.appearanceMode === 'dark' ? this.c().text : this.c().textDim)
        .border({ width: 1, color: this.appearanceMode === 'dark' ? this.c().accentBorder : this.c().border })
        .scale(this.pressScaleOptions('appearance-dark'))
        .onTouch((event: TouchEvent) => this.onPressTouch(event, 'appearance-dark'))
        .onClick(() => this.setAppearance('dark'))
      Button('浅色')
        .layoutWeight(1)
        .height(36)
        .fontSize(12)
        .borderRadius(11)
        .backgroundColor(this.appearanceMode === 'light' ? this.c().accentSoft : this.c().card)
        .fontColor(this.appearanceMode === 'light' ? this.c().text : this.c().textDim)
        .border({ width: 1, color: this.appearanceMode === 'light' ? this.c().accentBorder : this.c().border })
        .scale(this.pressScaleOptions('appearance-light'))
        .onTouch((event: TouchEvent) => this.onPressTouch(event, 'appearance-light'))
        .onClick(() => this.setAppearance('light'))
    }
    .width('100%')

    Column({ space: 6 }) {
      Text('服务器').fontSize(11).fontColor(this.c().textDim)
      Text(this.baseUrl).fontSize(13).fontColor(this.c().text)
      Text(`ABI ${this.abi} · ${this.label}`).fontSize(10).fontColor(this.c().textDim)
      Text(this.storageLabel).fontSize(10).fontColor(this.c().textDim)
    }
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .backgroundColor(this.c().card)
    .borderRadius(16)
    .border({ width: 1, color: this.c().border })
    .width('100%')

    // 网络质量检测入口
    Row({ space: 8 }) {
      Column({ space: 3 }) {
        Text('网络质量检测').fontSize(14).fontColor(this.c().text)
        Text('延迟、稳定性、服务端负载').fontSize(10.5).fontColor(this.c().textDim)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text('›').fontSize(16).fontColor(this.c().textDim)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.c().card)
    .borderRadius(16)
    .border({ width: 1, color: this.c().border })
    .onClick(() => {
      this.netCheckOpen = true;
      this.netVerdict = '';
      this.netRows = [];
      this.netScore = 0;
      this.netReason = '';
      this.netSuggestion = '';
      this.runNetworkCheck();
    })

    Row({ space: 8 }) {
      Column({ space: 3 }) {
        Text('AI 助手').fontSize(14).fontColor(this.c().text)
        Text(!AI_AVAILABLE ? '开发中，暂不可用'
          : (!this.huaweiLoggedIn ? '登录后使用' : (this.aiEnabled ? '已启用' : '未启用 · 接口、模型与 Key')))
          .fontSize(10.5).fontColor(this.c().textDim)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text('›').fontSize(16).fontColor(this.c().textDim)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.c().card)
    .borderRadius(16)
    .border({ width: 1, color: this.c().border })
    .onClick(() => { this.aiPageOpen = true; })

    Row({ space: 8 }) {
      Column({ space: 3 }) {
        Text('高级').fontSize(14).fontColor(this.c().text)
        Text('诊断日志、参数重置').fontSize(10.5).fontColor(this.c().textDim)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text('›').fontSize(16).fontColor(this.c().textDim)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.c().card)
    .borderRadius(16)
    .border({ width: 1, color: this.c().border })
    .onClick(() => { this.advancedOpen = true; })

    Text('数据').fontSize(11).fontColor(this.c().textDim).width('100%').textAlign(TextAlign.Start)

    Row({ space: 8 }) {
      Column({ space: 3 }) {
        Text('导出本地备份').fontSize(14).fontColor(this.c().text)
        Text('保存到手机 Download').fontSize(10.5).fontColor(this.c().textDim)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text(this.backupBusy ? '…' : '›').fontSize(16).fontColor(this.c().textDim)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.c().card)
    .borderRadius(16)
    .border({ width: 1, color: this.c().border })
    .onClick(() => {
      if (!this.backupBusy) {
        this.backupExportOpen = true;
      }
    })

    Row({ space: 8 }) {
      Column({ space: 3 }) {
        Text('导入本地备份').fontSize(14).fontColor(this.c().text)
        Text('覆盖本机记录，不可撤回').fontSize(10.5).fontColor(this.c().textDim)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text(this.backupBusy ? '…' : '›').fontSize(16).fontColor(this.c().textDim)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.c().card)
    .borderRadius(16)
    .border({ width: 1, color: this.c().border })
    .onClick(() => {
      if (this.backupBusy) {
        return;
      }
      if (this.running || this.hasActiveTasks()) {
        promptAction.showToast({ message: '请先断开连接并等任务结束', duration: 2200 });
      } else {
        this.backupImportOpen = true;
      }
    })

    Text('备份只包含本机记录，不含 AI API Key、密码或诊断日志。')
      .fontSize(10.5)
      .fontColor(this.c().textDim)
      .width('100%')

    // 设置页底部的「关于」入口；点进去后 aboutOpen 打开关于页，返回仍回到设置。 
    Row({ space: 8 }) {
      Text('关于')
        .fontSize(14)
        .fontColor(this.c().text)
        .layoutWeight(1)
      Text(`版本 ${APP_VERSION}`)
        .fontSize(11)
        .fontColor(this.c().textDim)
      Text('›')
        .fontSize(16)
        .fontColor(this.c().textDim)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.c().card)
    .borderRadius(16)
    .border({ width: 1, color: this.c().border })
    .onClick(() => {
      this.goPage(true, () => {
        this.aboutOpen = true;
      });
    })
  }

  /** 关于页的一行：左侧标签、右侧取值、末尾 chevron，整行可点。 */
  @Builder
  AboutRow(label: string, value: string, action: () => void) {
    Row({ space: 8 }) {
      Text(label)
        .fontSize(15)
        .fontColor(this.c().text)
        .layoutWeight(1)
      Text(value)
        .fontSize(12)
        .fontColor(this.c().textDim)
      Text('›')
        .fontSize(16)
        .fontColor(this.c().textDim)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .alignItems(VerticalAlign.Center)
    .onClick(action)
  }

  /** 许可证说明浮层：居中卡片，点「关闭」收起。 */
  @Builder
  LicensePanel() {
    Column({ space: 12 }) {
      Text('开源许可证')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.c().text)
      Text('本项目以 GNU General Public License v3.0 发布；你可以自由使用、修改与分发，衍生作品需同样以 GPL-3.0 开源；完整协议见仓库根目录 LICENSE；Compose、OkHttp 等第三方组件的许可见 THIRD_PARTY_NOTICES.md。')
        .fontSize(12)
        .lineHeight(19)
        .fontColor(this.c().textMuted)
        .width('100%')
      Row() {
        Button('关闭')
          .fontSize(12)
          .height(34)
          .fontColor(this.c().accentInk)
          .backgroundColor(this.c().accent)
          .borderRadius(10)
          .onClick(() => {
            this.licenseOpen = false;
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
    }
    .padding(18)
    .width('84%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.c().dialog)
    .borderRadius(18)
    .border({ width: 1, color: this.c().borderStrong })
  }

  /** 关于页：图标 + 版本 + 简介 + 两行信息卡 + 脚注。 */
  @Builder
  AboutPanel() {
    Stack() {
      Column() {
        Row({ space: 2 }) {
          Text('‹ 返回')
            .fontSize(13)
            .fontColor(this.c().textDim)
            .padding({ left: 7, right: 7, top: 7, bottom: 7 })
            .borderRadius(8)
            .onClick(() => {
              this.goPage(false, () => {
                this.aboutOpen = false;
              });
            })
          Text('关于')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(-0.2)
            .fontColor(this.c().text)
            .layoutWeight(1)
        }
        .width('100%')
        .constraintSize({ minHeight: 46 })
        .alignItems(VerticalAlign.Center)

        Scroll() {
          Column({ space: 18 }) {
            Column({ space: 10 }) {
              Column() {
                Image($r('app.media.startIcon'))
                  .width(96)
                  .height(96)
                  .objectFit(ImageFit.Cover)
              }
              .borderRadius(24)
              .clip(true)
              .backgroundColor(this.c().card)
              .border({ width: 1, color: this.c().border })

              Text('ComfyPilot')
                .fontSize(26)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.c().text)
              Text(`版本 ${APP_VERSION} · 鸿蒙版`)
                .fontSize(10)
                .fontFamily('monospace')
                .fontColor(this.c().textDim)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Center)
            .padding({ top: 10 })

            Text('一个 ComfyUI 远程客户端，支持工作流浏览、参数调节、任务队列与产物预览。共享核心由 Kotlin Multiplatform 实现，界面为 ArkTS 原生。')
              .fontSize(13)
              .lineHeight(20)
              .fontColor(this.c().textMuted)
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ left: 8, right: 8 })

            Column() {
              // 这一行不能用 AboutRow：@Builder 的参数不是响应式的，
              // 检查完值变了 Text 也不会重绘。内联写，Text 直接绑定状态才会更新。
              Row({ space: 8 }) {
                Text('检查更新')
                  .fontSize(15)
                  .fontColor(this.c().text)
                  .layoutWeight(1)
                Text(this.updateChecking
                  ? '检查中…'
                  : (this.updateNote.length > 0 ? this.updateNote : `当前 ${APP_VERSION}`))
                  .fontSize(12)
                  .fontColor(this.c().textDim)
                Text('›')
                  .fontSize(16)
                  .fontColor(this.c().textDim)
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 14, bottom: 14 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.checkUpdateManually();
              })

              Divider()
                .strokeWidth(1)
                .color(this.c().border)
                .margin({ left: 16, right: 16 })
              this.AboutRow('项目地址', PROJECT_URL, () => {
                this.copyProjectUrl();
              })
              Divider()
                .strokeWidth(1)
                .color(this.c().border)
                .margin({ left: 16, right: 16 })
              this.AboutRow('开源许可证', 'GPL-3.0', () => {
                this.licenseOpen = true;
              })
              Divider()
                .strokeWidth(1)
                .color(this.c().border)
                .margin({ left: 16, right: 16 })
              this.AboutRow('隐私政策', '查看', () => {
                this.openPrivacyPolicy();
              })
            }
            .width('100%')
            .backgroundColor(this.c().card)
            .borderRadius(18)
            .border({ width: 1, color: this.c().border })
            .clip(true)

            Text('界面、文案与图标在开发中由 AI 辅助制作。')
              .fontSize(10.5)
              .fontColor(this.c().textDim)
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ left: 12, right: 12 })
            Text(ICP_NUMBER)
              .fontSize(10)
              .fontFamily('monospace')
              .fontColor(this.c().textDim)
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .onClick(() => { this.openExternalUrl(ICP_LINK); })
          }
          .width('100%')
          .padding({ left: 4, right: 4, top: 4, bottom: 16 })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')

      if (this.licenseOpen) {
        // 遮罩用背景色加透明度，不写死颜色，深/浅色下都能压暗底层。 
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.c().background)
          .opacity(0.72)
        this.LicensePanel()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  MainPanel() {
    Stack() {
      // 页面容器放在 Stack 里：切换时新旧两页重叠做滑动/淡出，而不是在 Column 里上下排开。
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.aboutOpen) {
          Column() {
            this.AboutPanel()
          }
          .width('100%')
          .height('100%')
          .transition(this.screenTransition())
        } else if (this.settingsOpen) {
          // 设置页是多段内容，保留原来的 10vp 段间距。
          Column({ space: 10 }) {
            this.SettingsPanel()
          }
          .width('100%')
          .height('100%')
          .transition(this.screenTransition())
        } else if (!this.running || this.connectView) {
          Column() {
            this.ConnectPanel()
          }
          .width('100%')
          .height('100%')
          .transition(this.screenTransition())
        } else if (this.selectedPath.length > 0) {
          // 详情页自带滚动区与底部提交条，不能再套一层 Scroll。
          Column() {
            this.WorkflowDetail()
          }
          .width('100%')
          .height('100%')
          .transition(this.screenTransition())
        } else {
          Column() {
            this.CatalogPanel()
          }
          .width('100%')
          .height('100%')
          .transition(this.screenTransition())
        }
      }
      .width('100%')
      .height('100%')
      .padding({
        left: 14,
        right: 14,
        top: 14 + px2vp(this.statusBarPx),
        bottom: 14 + px2vp(this.navBarPx),
      })

      if (this.tasksOpen) {
        this.TasksPanel()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 隐私未放行时的阻断页：业务、数据库、AI 和权限申请都还没有启动。 */
  @Builder
  PrivacyGate() {
    Column({ space: 14 }) {
      Text('ComfyPilot')
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.c().text)
      Text('需要先同意隐私政策')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.c().text)
      Text(this.privacyUnavailable
        ? '当前安装包无法使用华为应用市场隐私服务，请从应用市场安装正式版本。'
        : '请在系统隐私提示中阅读并同意隐私政策后再使用。')
        .fontSize(12)
        .lineHeight(18)
        .fontColor(this.c().textMuted)
        .textAlign(TextAlign.Center)
      if (this.privacyUnavailable) {
        Text('无法继续使用')
          .fontSize(11.5)
          .fontColor(this.c().err)
      } else if (this.privacyBlocked) {
        Text('重新查看并同意')
          .fontSize(13)
          .fontColor('#FFFFFF')
          .padding({ left: 18, right: 18, top: 10, bottom: 10 })
          .linearGradient({ angle: 135, colors: Spectrum.gradientColors(this.c()) })
          .borderRadius(12)
          .onClick(() => { this.startAfterPrivacy(); })
      } else {
        Text('正在等待隐私确认…')
          .fontSize(11.5)
          .fontColor(this.c().textDim)
      }
    }
    .width('100%')
    .height('100%')
    .padding(32)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.c().background)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (!this.privacyReady) {
        this.PrivacyGate()
      } else {
        this.AppGlow()
      if (this.artifactOpen) {
        this.ArtifactPanel()
      } else {
        this.MainPanel()
      }
      if (this.allNodesOpen) {
        this.AllNodesSheet()
      }
      if (this.aiPageOpen) {
        this.AiSettingsPage()
      }
      if (this.netCheckOpen) {
        this.NetCheckDialog()
      }
      if (this.advancedOpen) {
        this.AdvancedPage()
      }
      if (this.diagnosticsOpen) {
        this.DiagnosticsPage()
      }
      if (this.weakDialogOpen) {
        this.WeakNetworkConfirm()
      }
      if (this.reviewPromptOpen) {
        this.ReviewPromptDialog()
      }
      if (this.freeDialogOpen) {
        this.FreeMemoryDialog()
      }
      if (this.backupExportOpen) {
        this.BackupExportDialog()
      }
      if (this.backupImportOpen) {
        this.BackupImportDialog()
      }
      if (this.localDeletePath.length > 0) {
        this.LocalWorkflowDeleteDialog()
      }
      if (this.workflow.updateAvailable === true &&
        this.workflow.updateDismissed !== true &&
        this.selectedPath.length > 0) {
        this.WorkflowUpdateDialog()
      }
      if (this.promptConfirmOpen) {
        this.PromptConfirm()
      }
      if (this.graphOpen) {
        WorkflowGraphOverlay({
          graph: this.view.graph,
          documentKey: this.view.path,
          isDark: this.c().isDark,
          topInset: px2vp(this.statusBarPx),
          fieldRows: this.graphFieldRows(),
          bypassedIds: this.bypassedIds,
          enabledIds: this.enabledIds,
          removedLinkIds: this.removedLinkIds,
          linkOverrides: this.linkOverrides,
          onClose: () => {
            this.graphOpen = false;
          },
          onOpenNode: (id: number) => {
            this.graphOpen = false;
            this.tab = 0;
            this.detailTab = 0;
            this.expandedSeed = true;
            if (!this.expandedIds.includes(id)) {
              this.expandedIds = [...this.expandedIds, id];
            }
            // 等这一帧布局完成后再滚，避免内容高度还没更新
            setTimeout(() => this.jumpToNode(id), 60);
          },
          onToggleNode: (id: number) => {
            this.applyNodeBypass(id, !this.bypassedIds.includes(id));
            // 关键节点需要二次确认时，先收起浮层，否则确认框会被浮层盖住。
            if (this.bypassConfirmNodeId >= 0) {
              this.graphOpen = false;
            }
          },
          onRemoveLink: (id: number) => {
            if (!this.removedLinkIds.includes(id)) {
              this.removedLinkIds = [...this.removedLinkIds, id];
            }
            this.refreshView(false);
          },
          onAddLink: (override: GraphLinkOverride) => {
            this.linkOverrides = this.linkOverrides
              .filter((item: GraphLinkOverride) =>
                !(item.nodeId === override.nodeId && item.inputName === override.inputName))
              .concat([override]);
            this.refreshView(false);
          },
        })
      }
      if (this.maskUnsupportedOpen) {
        this.MaskUnsupportedDialog()
      }
      if (this.tutorialOpen) {
        this.ConnectTutorialPanel()
      }
      if (this.running && this.aiEnabled) {
        this.AiBall()
      }
      if (this.aiOpen) {
        this.AiPanel()
      }
      if (this.aiScopeOpen) {
        this.AiScopePanel()
      }
      if (this.aiChatsOpen) {
        this.AiSessionsPanel()
      }
      if (this.maskEditorOpen) {
        MaskEditor({
          sourceUri: this.maskEditorUri,
          sourceName: this.maskEditorName,
          baseUrl: this.normalizedBaseUrl(),
          initialBase64: this.maskEditorBase64,
          sessionKey: this.maskEditorSession,
          deriveMask: this.maskEditorBase64.length > 0 || this.maskEditorName.indexOf('_mask') >= 0,
          isDark: this.isDark,
          onClose: () => {
            this.closeMaskEditor();
          },
          onSave: (bytes: Uint8Array) => {
            this.saveMaskBytes(bytes);
          },
        })
          .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 80 })))
          .zIndex(100)
      }
    }
      }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().background)
    .onAreaChange((_old: Area, area: Area) => {
      this.aiWidth = Number(area.width);
      this.aiHeight = Number(area.height);
    })
    // 背景与光晕画到状态栏/导航条下面；文字内容由 MainPanel 的内边距避开系统栏。 
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
