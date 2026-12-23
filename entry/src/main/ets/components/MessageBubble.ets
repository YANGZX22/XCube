import { AiThemePreview } from './chat/AiThemePreview'
import { ChatThemeProposal, readThemeProposal } from '../utils/AiThemeUtils'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { AdaptiveBindSheetSize, withAdaptiveSheetOptions } from '../utils/AdaptiveSheetOptions'
import { InteractiveMaterialRow } from './InteractiveMaterialRow'
import { FileIcon } from './FileIcon'
import { ChatRichContentSurface } from './ChatRichContentSurface'
import { ImmersiveListSurface } from './ImmersiveListSurface'
import { UserMessageSurface } from './UserMessageSurface'
import { AssistantResponseSegment, AssistantResponseSegmentType, ChatMessage, MessageRole, MessageAttachment, AttachmentType, ContextCompactionUiState, ToolCall, ToolResult, ToolSourceType } from '../models/ChatModels'
import { ReplyAnnotation } from '../models/ReplyAnnotation'
import { SettingsActionButton } from './settings/SettingsActionButton'
import { getSkillService } from '../services/SkillService'
import { splitSkillReference, skillReferenceText } from '../utils/SlashCommandUtils'
import { SkillMentionSpans } from './chat/SkillMentionSpans'
import { ColorTheme, VisualEffectsMode } from '../models/ThemeColors'
import { pasteboard } from '@kit.BasicServicesKit'
import { image } from '@kit.ImageKit'
import { showToast } from '../utils/ToastUtil'
import {
  buildSessionDeepLink,
  extractSessionDeepLinkIds,
  getCachedSessionTitle,
  parseSessionDeepLink,
  resolveSessionTitleAsync,
  SessionLinkTextSegment,
  splitTextWithSessionLinks
} from '../utils/SessionDeepLinkUtils'
import { shouldShowAssistantMessageToolbar } from '../utils/MessageBubbleDisplayUtils'
import { encodeRenderText } from '../utils/RenderTextSignatureUtils'
import { TimelineToolIndex } from '../utils/TimelineToolIndex'
import { SearchReferenceCard } from './SearchReferenceCard'
import { ToolCallCard, ToolCallCardEntry } from './ToolCallCard'
import { SubAgentPreviewSheetContent } from './SubAgentPreviewSheetContent'
import { SUB_AGENT_SOURCE_LABEL_PREFIX } from '../services/SubAgentService'
import { AskUserCard } from './AskUserCard'
import { HtmlPreviewCard } from './HtmlPreviewCard'
import { VChartCard } from './VChartCard'
import { MapResultCard } from './map/MapResultCard'
import {
  extractWorkspaceChangesFromToolResults,
  MessageWorkspaceChangesPayload,
  WorkspaceFileDiffCard,
  WorkspaceTurnSummaryCard
} from './WorkspaceFileDiffCard'
import { shouldDisplayMapResult } from '../services/MapKitService'
import { ThinkingStatusIndicator } from './ThinkingStatusIndicator'
import { AgentStatusIcon } from './AgentStatusIcon'
import {
  AgentStatusKey,
  isAgentStatusWaiting,
  resolveAgentStatusAccentHex,
  resolveAgentStatusLabel,
  resolveExecutingStatusForToolId
} from '../config/AgentStatusConfig'
import { ChatMarkdownRenderer } from './ChatMarkdownRenderer'
import { ReplyStatisticsHeader } from './chat/ReplyStatisticsHeader'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { getAppUiState } from '../state/AppUiState'
import {
  APP_MENU_BORDER_RADIUS,
  APP_MENU_ITEM_FONT,
  createMenuSymbolIcon,
  getAppMenuOptions
} from '../utils/WrappedMaterialSupport'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { MAP_SEARCH_ROUTE_TOOL_ID, MATH_CHART_TOOL_ID, PYTHON_SANDBOX_TOOL_ID } from '../config/BuiltinTools'
import { formatBillingAmount, getMessageCacheHitPercent } from '../utils/ModelBillingUtils'
import { HdsSheetContainer } from './HdsSheetContainer'
import { resolveChatSerifFontFamily } from '../utils/ChatSerifFontUtils'
import {
  ensureManuscriptFonts,
  MANUSCRIPT_BODY_FONT,
  MANUSCRIPT_HEADING_FONT,
  MANUSCRIPT_COMPACT_BAR_HEIGHT
} from '../utils/ManuscriptVisualUtils'
import { getAnnotatedDisplayText, pickLocalizedText } from '../utils/LocalizedTextUtils'
import { getChatAttachmentImageSource } from '../utils/ChatImageGallery'
import {
  appendTimelineBar,
  finalizeTimelineBlocks,
  MessageMapPayload,
  MessageVChartPayload,
  TimelineBar,
  TimelineBarKind,
  TimelineBlock,
  TimelineBlockKind,
  TIMELINE_BLOCK_LIST_ORDERED,
  TIMELINE_BLOCK_LIST_PRE_CONTENT,
  ToolCallRenderGroup
} from './MessageTimelineBlocks'
import {
  buildTimelineBarExpandTransition,
  buildTimelineBarTransition,
  buildTimelineBlockTransition,
  getTimelineBarExpandAnimation
} from '../utils/TimelineBarTransitionUtils'
import {
  buildMessageImageMarkdown,
  buildMessageImageUrl,
  isPythonSandboxFileAttachmentId,
  isPythonSandboxImageAttachmentId,
  parsePythonSandboxFileUrl
} from '../services/PythonSandboxArtifactLink'

// content.trim() 会整段复制一份字符串。这里只要知道"有没有可见字符"，
// 从头扫到第一个非空白就能返回，通常第一个字符就命中；正文越长越不该为
// 这一个布尔值付一次全文复制的代价。
function hasNonWhitespace(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i)
    if (code !== 32 && code !== 9 && code !== 10 && code !== 13 && code !== 12 && code !== 11) {
      return true
    }
  }
  return false
}

const DOMAIN = 0x0002
const TAG = 'MessageBubble'
const TIMELINE_BAR_GROUP_RADIUS: number = 12

// ArkUI 使用 -1 跳过首帧动效，之后每次图标切换都使用不同的触发值。
enum CopyIconState {
  INITIAL = -1,
  COPIED = 0,
  RESTORED = 1
}

// 内容分段（用于 HTML 代码块内联预览）
interface ContentSegment {
  isHtml: boolean
  renderContent: string
}

interface ImageAttachmentEntry {
  attachment: MessageAttachment
  originalIndex: number
}

interface MathChartToolPayload {
  ok?: boolean
  chartType?: string
  chart_type?: string
  summary?: string
  chart_spec?: string
}

interface PythonSandboxInlineImageReference {
  attachmentId?: string
  markdown?: string
}

interface PythonSandboxInlineImagePayload {
  images?: PythonSandboxInlineImageReference[]
}

// @Local 数组要整体替换才会触发刷新，这两个 helper 统一返回新数组
function appendUniqueId(ids: string[], id: string): string[] {
  if (ids.includes(id)) {
    return ids
  }
  const next = ids.slice()
  next.push(id)
  return next
}

function removeId(ids: string[], id: string): string[] {
  const index = ids.indexOf(id)
  if (index < 0) {
    return ids
  }
  const next = ids.slice()
  next.splice(index, 1)
  return next
}

@ComponentV2
export struct MessageBubble {
  @Param message: ChatMessage = new ChatMessage('', MessageRole.USER, '')
  @Param renderSignature: string = ''
  @Param contentRenderSignature: string = ''
  @Param showHeader: boolean = true
  @Param currentModelId: string = ''
  @Param themeRenderKey: string = ''
  @Param allowAnnotations: boolean = false
  @Param isMultiSelectMode: boolean = false  // 是否处于多选模式
  @Param isSelected: boolean = false  // 是否被选中
  @Param isEditing: boolean = false  // 是否处于编辑状态（被编辑的消息高亮显示）
  @Param previewContent: string = ''  // 编辑时的实时预览内容
  @Param previewAttachments: MessageAttachment[] = []  // 编辑时的实时预览附件
  @Param isFirstAssistantMessage: boolean = false
  @Local isReasoningExpanded: boolean = false  // 推理内容是否展开
  // 用户显式展开/折叠过的推理段。两个列表都需要：生成中的推理段默认展开，
  // 只记录"展开过"就无法表达"用户主动折叠了正在生成的推理段"。
  @Local expandedTimelineReasoningIds: string[] = []
  @Local collapsedTimelineReasoningIds: string[] = []
  // 三条及以上的展示块默认合并成单栏，按块记住用户的展开选择。
  @Local expandedTimelineBlockKeys: string[] = []
  @Local showEstimatedCostPopup: boolean = false
  @Local showCacheHitPopup: boolean = false
  @Local private copyIconState: CopyIconState = CopyIconState.INITIAL
  private copyFeedbackTimer: number = -1
  private copyFeedbackGeneration: number = 0
  @Local showLatexPreview: boolean = false
  // 子智能体实时预览面板（bindSheet 挂在工具区域 Column 上，避免卡片重建时被关闭）
  @Local showSubAgentPreviewSheet: boolean = false
  @Local latexPreviewText: string = ''
  @Local latexPreviewPixelMap: image.PixelMap | undefined = undefined
  @Local latexPreviewImageWidth: number = 0
  @Local latexPreviewImageHeight: number = 0
  // 深色模式状态（用于主题适配）
  private get canAnnotateReply(): boolean {
    return this.allowAnnotations && this.message.role === MessageRole.ASSISTANT &&
      !this.isMultiSelectMode && !this.message.isGenerating && !this.message.isSearching
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }
  // 主题颜色（从 ThemeService 同步）
  private get themeAiBubble(): string {
    return getAppUiState().themeAiBubble
  }
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }
  private get chatBubbleTypeface(): string {
    const uiState = getAppUiState()
    if (uiState.visualEffectsMode === VisualEffectsMode.MANUSCRIPT) {
      return MANUSCRIPT_BODY_FONT
    }
    return uiState.chatSerifFontEnabled
      ? resolveChatSerifFontFamily(uiState.chatSerifFontFamily, uiState.chatSerifCjkFontFamily)
      : 'HarmonyOS Sans'
  }
  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }
  private get hideThinking(): boolean {
    return getAppUiState().chatHideThinking
  }
  private get manuscriptAccent(): string {
    return this.isDarkMode ? '#C99A52' : '#B68235'
  }
  private get manuscriptAccentDeep(): string {
    return this.isDarkMode ? '#D9B274' : '#8A6228'
  }
  private get messageToolbarIconColor(): ResourceColor {
    return this.isManuscriptMode ? this.manuscriptAccentDeep : $r('app.color.text_tertiary')
  }
  private get userSurfacePrimaryTextColor(): ResourceColor {
    return this.isManuscriptMode || getAppUiState().colorTheme === ColorTheme.AI
      ? getAppUiState().themeTextPrimary
      : $r('app.color.text_primary')
  }
  private get userSurfaceSecondaryTextColor(): ResourceColor {
    return this.isManuscriptMode || getAppUiState().colorTheme === ColorTheme.AI
      ? getAppUiState().themeTextSecondary
      : $r('app.color.text_secondary')
  }
  private get userAttachmentChipBgColor(): ResourceColor {
    if (this.isManuscriptMode) {
      return withColorAlpha(this.manuscriptAccent, '14')
    }
    return this.isDarkMode ? 'rgba(255,255,255,0.12)' : 'rgba(0,0,0,0.06)'
  }

  // 聊天字体大小
  @Param chatFontSize: number = 15

  private multiSelectTouchStartX: number = 0
  private multiSelectTouchStartY: number = 0
  private multiSelectTouchActive: boolean = false
  private static readonly MULTI_SELECT_TAP_THRESHOLD_VP: number = 8

  // ========== 流式渲染优化 ==========
  // lv-markdown-in 自带流式渲染，无需手动节流
  private boundMessageId: string = ''
  @Local private hasObservedGenerating: boolean = false
  private suppressedTimelineBarIntroKeys: Set<string> = new Set<string>()
  private get speakingMessageId(): string {
    return getAppUiState().speakingMessageId
  }
  private get ttsLoadingMessageId(): string {
    return getAppUiState().ttsLoadingMessageId
  }
  // 聊天图片紧凑展示参数
  private compactImageMaxHeight: number = 100
  private compactImageContainerWidth: number = 180
  private compactImageGap: number = 6
  private cachedDisplayContent: string = ''
  private cachedHasDisplayAttachments: boolean = false
  private cachedHasPreviewTextContent: boolean = false
  private cachedHasMessageTextContent: boolean = false
  private cachedHasToolbarPayload: boolean = false
  private cachedReadonlyMessageContent: string = ''
  private cachedReadonlyReasoningContent: string = ''
  private readonlyMessageContentDirty: boolean = true
  private readonlyReasoningContentDirty: boolean = true
  private cachedHasHtmlSegments: boolean = false
  private cachedContentSegments: ContentSegment[] = []
  private cachedPreContentBlockSignature: string = ''
  private cachedPreContentBlocks: TimelineBlock[] = []
  private cachedPreContentBlockIndex: Map<string, TimelineBlock> = new Map()
  private cachedPreContentBarIndex: Map<string, TimelineBar> = new Map()
  private cachedOrderedBlockSignature: string = ''
  private cachedOrderedBlocks: TimelineBlock[] = []
  private cachedOrderedBlockIndex: Map<string, TimelineBlock> = new Map()
  private cachedOrderedBarIndex: Map<string, TimelineBar> = new Map()
  private cachedPreviewImageEntries: ImageAttachmentEntry[] = []
  private cachedMessageImageEntries: ImageAttachmentEntry[] = []
  private cachedMessageFileAttachments: MessageAttachment[] = []
  private cachedPreviewImageGridRows: number[] = []
  private cachedMessageImageGridRows: number[] = []
  private derivedCacheSignature: string = ''

  @Event onRegenerate: () => void = () => {}
  @Event onCopy: () => void = () => {}
  @Event onDelete: () => void = () => {}
  @Event onEdit: () => void = () => {}
  @Event onCancelEdit: () => void = () => {}  // 取消编辑回调
  @Event onShareMessage: () => void = () => {}
  // 图片点击预览回调
  @Event onImageClick: (src: string) => void = () => {}
  @Event onFileAttachmentClick: (attachment: MessageAttachment) => void = (_attachment: MessageAttachment): void => {}
  @Event onAnnotateSelection: (quote: string) => void = () => {}
  @Event onReviewSentAnnotations: (notes: ReplyAnnotation[]) => void = () => {}
  @Event onOpenLink: (title: string, url: string) => void = () => {}
  @Event onOpenMap: (visualizationJson: string) => void = (_visualizationJson: string): void => {}
  @Event onOpenWorkspace: (initialPath: string, initialView: string) => void =
    (_initialPath: string, _initialView: string): void => {}
  // TTS朗读回调
  @Event onTTS: (messageId: string, content: string) => void = () => {}
  @Event onTTSStop: () => void = () => {}
  @Event onAskUserAnswer: (toolCallId: string, answerJson: string) => void =
    (_toolCallId: string, _answerJson: string): void => {}
  @Event onAskUserOpen: (toolCallId: string) => void = (_toolCallId: string): void => {}
  // 多选模式回调
  @Event onSelect: (messageId: string) => void = () => {}
  @Event onEnterMultiSelect: (messageId: string) => void = () => {}
  @Event onSwitchVersion: (delta: number) => void = (_delta: number): void => {}

  private getPrimaryTouchPoint(event: TouchEvent): TouchObject | null {
    if (event.changedTouches && event.changedTouches.length > 0) {
      return event.changedTouches[0]
    }
    if (event.touches && event.touches.length > 0) {
      return event.touches[0]
    }
    return null
  }

  private resetMultiSelectTouchState(): void {
    this.multiSelectTouchActive = false
    this.multiSelectTouchStartX = 0
    this.multiSelectTouchStartY = 0
  }

  private handleMultiSelectTouch(event: TouchEvent): void {
    if (!this.isMultiSelectMode) {
      return
    }
    const touchPoint = this.getPrimaryTouchPoint(event)
    switch (event.type) {
      case TouchType.Down:
        if (touchPoint === null) {
          this.resetMultiSelectTouchState()
          return
        }
        this.multiSelectTouchStartX = touchPoint.x
        this.multiSelectTouchStartY = touchPoint.y
        this.multiSelectTouchActive = true
        break
      case TouchType.Move:
        if (!this.multiSelectTouchActive || touchPoint === null) {
          return
        }
        if (Math.abs(touchPoint.x - this.multiSelectTouchStartX) > MessageBubble.MULTI_SELECT_TAP_THRESHOLD_VP ||
          Math.abs(touchPoint.y - this.multiSelectTouchStartY) > MessageBubble.MULTI_SELECT_TAP_THRESHOLD_VP) {
          this.multiSelectTouchActive = false
        }
        break
      case TouchType.Up:
        if (this.multiSelectTouchActive && touchPoint !== null &&
          Math.abs(touchPoint.x - this.multiSelectTouchStartX) <= MessageBubble.MULTI_SELECT_TAP_THRESHOLD_VP &&
          Math.abs(touchPoint.y - this.multiSelectTouchStartY) <= MessageBubble.MULTI_SELECT_TAP_THRESHOLD_VP) {
          event.stopPropagation()
          this.onSelect(this.message.id)
        }
        this.resetMultiSelectTouchState()
        break
      case TouchType.Cancel:
        this.resetMultiSelectTouchState()
        break
      default:
        break
    }
  }

  @Local private linkedSessionTitleVersion: number = 0

  aboutToAppear(): void {
    ensureManuscriptFonts()
    this.syncMessageScopedState()
    this.syncDerivedRenderCaches()
    this.ensureLinkedSessionTitlesLoaded()
    this.isReasoningExpanded = false
    this.expandedTimelineReasoningIds = []
    this.collapsedTimelineReasoningIds = []
    this.expandedTimelineBlockKeys = []
    this.suppressedTimelineBarIntroKeys.clear()
    this.seedInitialSuppressedTimelineBarIntroKeys()
  }

  aboutToDisappear(): void {
    this.resetCopyFeedback()
  }

  // 消息状态变化回调（优化跳动点动画性能）
  @Monitor('message')
  onMessageStateChange(): void {
    this.syncMessageScopedState()
    this.syncDerivedRenderCaches()
    this.ensureLinkedSessionTitlesLoaded()
  }

  @Monitor('message.isGenerating')
  onMessageGeneratingChange(): void {
    if (this.message.isGenerating) {
      this.hasObservedGenerating = true
    }
  }

  @Monitor('contentRenderSignature')
  onContentRenderSignatureChange(): void {
    this.syncMessageScopedState()
    this.syncDerivedRenderCaches()
    this.ensureLinkedSessionTitlesLoaded()
  }

  @Monitor('previewContent')
  onPreviewContentChange(): void {
    this.syncDerivedRenderCaches()
  }

  @Monitor('previewAttachments')
  onPreviewAttachmentsChange(): void {
    this.syncDerivedRenderCaches()
  }

  @Monitor('isEditing')
  onIsEditingChange(): void {
    this.syncDerivedRenderCaches()
  }

  @Monitor('currentModelId')
  onCurrentModelIdChange(): void {
    this.syncDerivedRenderCaches()
  }

  private syncMessageScopedState(): void {
    if (this.message.id === this.boundMessageId) {
      if (this.message.isGenerating && !this.hasObservedGenerating) {
        this.hasObservedGenerating = true
      }
      return
    }
    this.boundMessageId = this.message.id
    this.resetMessageScopedState()
  }

  private resetMessageScopedState(): void {
    this.resetCopyFeedback()
    this.hasObservedGenerating = this.message.isGenerating
    this.isReasoningExpanded = false
    this.expandedTimelineReasoningIds = []
    this.collapsedTimelineReasoningIds = []
    this.expandedTimelineBlockKeys = []
    this.suppressedTimelineBarIntroKeys.clear()
    this.seedInitialSuppressedTimelineBarIntroKeys()
    this.showCacheHitPopup = false
    this.showLatexPreview = false
    this.latexPreviewText = ''
    this.latexPreviewPixelMap = undefined
    this.latexPreviewImageWidth = 0
    this.latexPreviewImageHeight = 0
  }

  private buildAttachmentSignature(attachments: MessageAttachment[]): string {
    if (attachments.length <= 0) {
      return '0'
    }
    const segments: string[] = []
    for (let i = 0; i < attachments.length; i++) {
      const attachment = attachments[i]
      segments.push([
        attachment.id,
        attachment.type,
        attachment.name,
        attachment.filePath,
        attachment.mimeType,
        attachment.size.toString(),
        attachment.base64Data.length.toString()
      ].join(':'))
    }
    return segments.join('|')
  }

  private buildDerivedCacheSignature(): string {
    return [
      this.message.id,
      this.message.role,
      this.message.timestamp.toString(),
      this.message.modelId,
      this.message.modelName,
      this.message.billingEnabled ? '1' : '0',
      this.message.billingCurrency,
      this.message.estimatedInputTokens.toString(),
      this.message.estimatedOutputTokens.toString(),
      this.message.estimatedCost.toString(),
      this.message.uncachedInputTokens.toString(),
      this.message.cacheReadTokens.toString(),
      this.message.cacheWriteTokens.toString(),
      encodeRenderText(this.message, 'content', this.message.content),
      this.message.replyAnnotations.length.toString(),
      encodeRenderText(this.message, 'reasoningContent', this.message.reasoningContent),
      this.message.isGenerating ? '1' : '0',
      this.message.isSearching ? '1' : '0',
      this.message.contextCompactionState,
      this.currentModelId,
      this.isEditing ? '1' : '0',
      encodeRenderText(this.message, 'bubblePreviewContent', this.previewContent),
      this.message.documentToolHint,
      this.buildAttachmentSignature(this.previewAttachments),
      this.buildAttachmentSignature(this.message.attachments)
    ].join('\u0001')
  }

  private ensureDerivedRenderCaches(): void {
    const nextSignature = this.buildDerivedCacheSignature()
    if (nextSignature === this.derivedCacheSignature) {
      return
    }
    this.syncDerivedRenderCaches()
  }

  private syncDerivedRenderCaches(): void {
    this.derivedCacheSignature = this.buildDerivedCacheSignature()
    this.cachedDisplayContent = this.computeDisplayContent()
    this.cachedHasDisplayAttachments = this.isEditing
      ? this.hasRenderableAttachments(this.previewAttachments)
      : this.hasRenderableAttachments(this.message.attachments)
    this.cachedHasPreviewTextContent = this.cachedDisplayContent.length > 0
    this.cachedHasMessageTextContent = this.message.replyAnnotations.length > 0 || hasNonWhitespace(this.message.content)
    this.cachedHasToolbarPayload = this.cachedHasMessageTextContent || this.message.hasAttachments()
    // 这两份只读文本每次都要跑好几趟全文正则，按需算即可：流式期间没有任何渲染
    // 路径读它们，急切计算等于每个分片白扫两遍正文和思考。
    this.readonlyMessageContentDirty = true
    this.readonlyReasoningContentDirty = true
    const effectiveContent = this.message.role === MessageRole.ASSISTANT
      ? this.composeAssistantMarkdownContent(this.message.content)
      : this.message.content
    this.cachedHasHtmlSegments = !this.message.isGenerating && this.hasHtmlBlocks(effectiveContent)
    this.cachedContentSegments = this.cachedHasHtmlSegments ? this.splitContentToSegments(effectiveContent) : []
    this.cachedPreviewImageEntries = this.buildImageAttachmentEntries(this.previewAttachments)
    this.cachedMessageImageEntries = this.buildImageAttachmentEntries(this.message.attachments)
    this.cachedMessageFileAttachments = this.getFileAttachments(this.message.attachments)
    this.cachedPreviewImageGridRows = this.buildImageGridRows(this.cachedPreviewImageEntries.length)
    this.cachedMessageImageGridRows = this.buildImageGridRows(this.cachedMessageImageEntries.length)
  }

  // 流式正文渲染：必须在 Builder 内直接访问 this.message.content（@Trace 字段），
  // 才能让当前 Markdown 组件的 text 建立响应式依赖，流式增量追加才会实时刷新。
  // 若把 content 在父 Builder 提取成 string 再传参，依赖会在参数边界断链，表现为正文流式不刷新。
  @Builder
  MessageContentMarkdown() {
    ChatMarkdownRenderer({
      useRichBlockMaterial: !this.isManuscriptMode,
      allowAnnotations: this.canAnnotateReply,
      onAnnotateSelection: this.onAnnotateSelection,
      content: this.resolveMessageImageSources(this.composeAssistantMarkdownContent(this.message.content)),
      isInputEnded: !this.message.isGenerating,
      incrementalAnalysis: this.message.isGenerating,
      chatFontSize: this.chatFontSize,
      latexFontSize: this.chatFontSize,
      textTypeface: this.chatBubbleTypeface,
      themeRenderKey: this.themeRenderKey,
      onOpenLink: (title: string, url: string): void => {
        this.openWebSheetForLink(title, url)
      },
      onImageClick: this.onImageClick,
      onCopyText: (text: string): void => {
        this.copyToClipboard(text)
      },
      onCopyCode: (code: string,): void => {
        this.copyToClipboard(code)
      },
      onCodeFullScreen: (code: string, _codeType: string): void => {
        this.copyToClipboard(code)
      }
    })
      .constraintSize({ maxWidth: '100%' })
      .backgroundColor(Color.Transparent)
  }

  // 流式推理内容渲染：同样需在 Builder 内直接访问 this.message.reasoningContent（@Trace 字段）。
  @Builder
  ReasoningMarkdown() {
    ChatMarkdownRenderer({
      useRichBlockMaterial: !this.isManuscriptMode,
      content: this.resolveMessageImageSources(this.message.reasoningContent),
      isInputEnded: !this.message.isGenerating,
      incrementalAnalysis: this.message.isGenerating,
      chatFontSize: this.chatFontSize,
      compact: true,
      latexFontSize: this.chatFontSize,
      textColorOverride: getAppUiState().themeTextSecondary,
      titleColorOverride: getAppUiState().themeTextSecondary,
      themeRenderKey: this.themeRenderKey,
      onOpenLink: (title: string, url: string): void => {
        this.openWebSheetForLink(title, url)
      },
      onImageClick: this.onImageClick,
      onCopyText: (text: string): void => {
        this.copyToClipboard(text)
      },
      onCopyCode: (code: string): void => {
        this.copyToClipboard(code)
      },
      onCodeFullScreen: (code: string, _codeType: string): void => {
        this.copyToClipboard(code)
      }
    })
      .constraintSize({ maxWidth: '100%' })
      .backgroundColor(Color.Transparent)
  }

  // HTML 分段中的 Markdown 正文仅在流式输出结束后渲染。
  @Builder
  StaticMarkdown(content: string) {
    ChatMarkdownRenderer({
      useRichBlockMaterial: !this.isManuscriptMode,
      allowAnnotations: this.canAnnotateReply,
      onAnnotateSelection: this.onAnnotateSelection,
      content: this.resolveMessageImageSources(content),
      isInputEnded: true,
      incrementalAnalysis: false,
      chatFontSize: this.chatFontSize,
      latexFontSize: this.chatFontSize,
      textTypeface: this.chatBubbleTypeface,
      themeRenderKey: this.themeRenderKey,
      onOpenLink: (title: string, url: string): void => {
        this.openWebSheetForLink(title, url)
      },
      onImageClick: this.onImageClick,
      onCopyText: (text: string): void => {
        this.copyToClipboard(text)
      },
      onCopyCode: (code: string): void => {
        this.copyToClipboard(code)
      },
      onCodeFullScreen: (code: string, _codeType: string): void => {
        this.copyToClipboard(code)
      }
    })
      .constraintSize({ maxWidth: '100%' })
      .backgroundColor(Color.Transparent)
  }

  // 计算是否应该显示推理内容（生成中自动展开）
  private get shouldShowReasoning(): boolean {
    if (this.hideThinking) {
      return false
    }
    return this.isReasoningExpanded || (this.message.isGenerating && this.message.reasoningContent.length > 0)
  }

  private isPlainManuscriptContent(content: string): boolean {
    if (content === '') {
      return true
    }
    return !/(^|\n)\s{0,3}(#{1,6}|>|[-+*]|[0-9]+[.)])\s|[`\[\]_*~]|https?:\/\//m.test(content)
  }

  build() {
    Column() {
      // 编辑状态标签（点击可取消编辑）
      if (this.isEditing) {
        Row() {
          SymbolGlyph($r('sys.symbol.square_and_pencil'))
            .fontSize(10)
            .fontColor([this.themePrimary])

          Text($r('app.string.editing_message'))
            .fontSize(10)
            .fontColor(this.themePrimary)
            .margin({ left: 4 })
        }
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor(this.themeAiBubble)
        .borderRadius(10)
        .margin({ bottom: 4 })
        .alignSelf(ItemAlign.End)
        .onClick(() => {
          this.onCancelEdit()
        })
      }

      if (this.message.role === MessageRole.USER) {
        if (this.isManuscriptMode) {
          this.ManuscriptUserMessage()
        } else {
          this.UserMessage()
        }
      } else {
        this.AssistantMessage()
      }
    }
    .width('100%')
    // 新消息入场动画：用户消息从右侧滑入，AI消息从左侧滑入
    .transition(
      TransitionEffect.asymmetric(
        // 入场：滑入 + 淡入
        TransitionEffect.translate(this.isManuscriptMode ? { y: 12 } : {
          x: this.message.role === MessageRole.USER ? 30 : -30
        }).combine(TransitionEffect.OPACITY),
        // 退场：仅淡出
        TransitionEffect.OPACITY
      ).animation({ duration: this.isManuscriptMode ? 500 : 250, curve: Curve.EaseOut })
    )
    .bindSheet($$this.showLatexPreview, this.LatexPreviewSheet(), withAdaptiveSheetOptions({
      systemMaterial: createAppImmersiveMaterial(),
      height: '32%',
      detents: ['32%', '50%'],
      dragBar: true,
      showClose: false,
      maskColor: '#00000000'
    }, AdaptiveBindSheetSize.STANDARD))
  }

  @Builder
  private AnnotationCount(notes: ReplyAnnotation[]) {
    SettingsActionButton({
      label: getAnnotatedDisplayText('', notes.length),
      accessibilityLabel: getAnnotatedDisplayText('', notes.length) + ' · ' +
        pickLocalizedText('查看选文和评论', 'View excerpts and comments'),
      compact: true,
      buttonHeight: 28,
      trailingSymbol: $r('sys.symbol.chevron_right'),
      applyShadow: false,
      isEnabled: !this.isMultiSelectMode,
      onActivate: (): void => this.onReviewSentAnnotations(notes)
    })
  }

  @Builder
  private ManuscriptUserLabel() {
    Text($r('app.string.manuscript_you'))
      .fontFamily(MANUSCRIPT_BODY_FONT)
      .fontSize(10)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.manuscriptAccentDeep)
      .letterSpacing(2)
      .width('100%')
      .textAlign(TextAlign.End)
  }

  private ensureLinkedSessionTitlesLoaded(): void {
    const content = this.getDisplayContent()
    const ids = extractSessionDeepLinkIds(content)
    if (ids.length === 0) {
      return
    }
    for (let i = 0; i < ids.length; i++) {
      const id = ids[i]
      if (getCachedSessionTitle(id) !== '') {
        continue
      }
      resolveSessionTitleAsync(id).then((title: string): void => {
        if (title !== '') {
          this.linkedSessionTitleVersion += 1
        }
      }).catch((): void => {})
    }
  }

  private resolveLinkedSessionDisplayTitle(segment: SessionLinkTextSegment): string {
    // 读取 linkedSessionTitleVersion 以在异步查到标题后自动刷新内联标题 Span
    const version = this.linkedSessionTitleVersion
    if (version >= 0) {
      const cached = getCachedSessionTitle(segment.sessionId)
      if (cached !== '') {
        return cached
      }
    }
    if (segment.fallbackLabel !== '') {
      return segment.fallbackLabel
    }
    return pickLocalizedText('对话链接', 'Linked Chat')
  }

  @Builder
  private LinkedTextBodySpans(bodyText: string) {
    ForEach(splitTextWithSessionLinks(bodyText), (segment: SessionLinkTextSegment) => {
      if (segment.sessionId !== '') {
        Span(this.resolveLinkedSessionDisplayTitle(segment))
          .fontColor(this.themePrimary)
          .fontWeight(FontWeight.Medium)
          .onClick((): void => {
            this.onOpenLink(this.resolveLinkedSessionDisplayTitle(segment), buildSessionDeepLink(segment.sessionId))
          })
      } else {
        Span(segment.text)
      }
    }, (segment: SessionLinkTextSegment, idx: number): string =>
      `${idx}_${segment.sessionId}_${this.linkedSessionTitleVersion}_${segment.text.length}`)
  }

  @Builder
  private UserMessageText(guidance?: AssistantResponseSegment) {
    if ((guidance?.content ?? this.getDisplayContent()).length > 0) {
      Text() {
        if (extractSessionDeepLinkIds(guidance?.content ?? this.getDisplayContent()).length > 0) {
          if (splitSkillReference(guidance?.content ?? this.getDisplayContent(), getSkillService().referenceCommands) !== undefined) {
            Span(splitSkillReference(guidance?.content ?? this.getDisplayContent(), getSkillService().referenceCommands)!.name)
              .fontColor(this.themePrimary)
              .fontWeight(FontWeight.Medium)
            if (splitSkillReference(guidance?.content ?? this.getDisplayContent(), getSkillService().referenceCommands)!.body.length > 0) {
              Span(' ')
              this.LinkedTextBodySpans(splitSkillReference(guidance?.content ?? this.getDisplayContent(), getSkillService().referenceCommands)!.body)
            }
          } else {
            this.LinkedTextBodySpans(guidance?.content ?? this.getDisplayContent())
          }
        } else {
          SkillMentionSpans({
            content: guidance?.content ?? this.getDisplayContent(),
            reference: splitSkillReference(guidance?.content ?? this.getDisplayContent(), getSkillService().referenceCommands),
            accent: this.themePrimary
          })
        }
      }
        .fontFamily(this.chatBubbleTypeface)
        .fontSize(this.isManuscriptMode ? 15 : this.chatFontSize)
        .fontStyle(this.isManuscriptMode ? FontStyle.Italic : FontStyle.Normal)
        .fontColor(this.isManuscriptMode || getAppUiState().colorTheme === ColorTheme.AI ?
          getAppUiState().themeTextPrimary : $r('app.color.text_primary'))
        .lineHeight(this.isManuscriptMode ? 25 : Math.round(this.chatFontSize * 1.4))
        .width(this.isManuscriptMode ? '100%' : undefined)
        .textAlign(this.isManuscriptMode ? TextAlign.End : TextAlign.Start)
        .alignSelf(this.isManuscriptMode ? ItemAlign.End : ItemAlign.Start)
    } else if (guidance === undefined && this.isEditing && !this.hasDisplayAttachments()) {
      Text($r('app.string.input_placeholder'))
        .fontFamily(this.chatBubbleTypeface)
        .fontSize(this.isManuscriptMode ? 15 : this.chatFontSize)
        .fontStyle(this.isManuscriptMode ? FontStyle.Italic : FontStyle.Normal)
        .fontColor(this.isManuscriptMode || getAppUiState().colorTheme === ColorTheme.AI ?
          getAppUiState().themeTextPrimary : $r('app.color.text_primary'))
        .opacity(0.45)
        .lineHeight(this.isManuscriptMode ? 25 : Math.round(this.chatFontSize * 1.4))
        .width(this.isManuscriptMode ? '100%' : undefined)
        .textAlign(this.isManuscriptMode ? TextAlign.End : TextAlign.Start)
        .alignSelf(this.isManuscriptMode ? ItemAlign.End : ItemAlign.Start)
    }
  }

  @Builder
  ManuscriptUserMessage() {
    Column({ space: 5 }) {
      this.ManuscriptUserLabel()

      if (!this.isEditing && this.message.replyAnnotations.length > 0) {
        this.AnnotationCount(this.message.replyAnnotations)
      }
      if (this.hasDisplayAttachments()) {
        Row() {
          if (this.isEditing) {
            this.PreviewAttachments()
          } else {
            this.UserAttachments()
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
      }

      this.UserMessageText()
      if (this.shouldShowUserToolbar()) {
        Row({ space: 0 }) {
          if (this.shouldShowVersionSwitcher()) {
            Button({ type: ButtonType.Circle, stateEffect: true }) {
              SymbolGlyph($r('sys.symbol.chevron_left'))
                .fontSize(this.getMessageToolbarIconSize())
                .fontColor([this.canSwitchToPreviousVersion() ? this.manuscriptAccentDeep :
                  getAppUiState().themeDivider])
            }
            .width(this.getMessageToolbarButtonSize())
            .height(this.getMessageToolbarButtonSize())
            .padding(0)
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              if (this.canSwitchToPreviousVersion()) {
                this.onSwitchVersion(-1)
              }
            })

            Text(`${this.message.versionIndex + 1}/${this.message.versionCount}`)
              .fontFamily(MANUSCRIPT_BODY_FONT)
              .fontSize(11)
              .fontColor(this.manuscriptAccentDeep)
              .width(this.getMessageToolbarButtonSize())
              .textAlign(TextAlign.Center)

            Button({ type: ButtonType.Circle, stateEffect: true }) {
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(this.getMessageToolbarIconSize())
                .fontColor([this.canSwitchToNextVersion() ? this.manuscriptAccentDeep :
                  getAppUiState().themeDivider])
            }
            .width(this.getMessageToolbarButtonSize())
            .height(this.getMessageToolbarButtonSize())
            .padding(0)
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              if (this.canSwitchToNextVersion()) {
                this.onSwitchVersion(1)
              }
            })

            Divider()
              .vertical(true)
              .height(14)
              .color(getAppUiState().themeDivider)
              .margin(0)
          }

          this.MessageCopyButton()

          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(this.getMessageToolbarIconSize())
              .fontColor([this.manuscriptAccentDeep])
          }
          .width(this.getMessageToolbarButtonSize())
          .height(this.getMessageToolbarButtonSize())
          .padding(0)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.onRegenerate()
          })

          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.square_and_pencil'))
              .fontSize(this.getMessageToolbarIconSize())
              .fontColor([this.manuscriptAccentDeep])
          }
          .width(this.getMessageToolbarButtonSize())
          .height(this.getMessageToolbarButtonSize())
          .padding(0)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.onEdit()
          })

          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.dot_grid_2x2'))
              .fontSize(this.getMessageToolbarIconSize())
              .fontColor([this.manuscriptAccentDeep])
          }
          .width(this.getMessageToolbarButtonSize())
          .height(this.getMessageToolbarButtonSize())
          .padding(0)
          .backgroundColor(Color.Transparent)
          .bindMenu(this.MessageMoreMenu(), getAppMenuOptions())
        }
        .height(this.getMessageToolbarHeight())
        .padding({ left: 3, right: 3 })
        .justifyContent(FlexAlign.End)
        .alignItems(VerticalAlign.Center)
        .borderRadius(0)
        .border({ width: 0, color: Color.Transparent })
        .clip(false)
      }
    }
    .width('100%')
    .padding({ left: 34, right: 34 })
    .alignItems(HorizontalAlign.End)
    .onTouch((event: TouchEvent) => {
      this.handleMultiSelectTouch(event)
    })
  }

  @Builder
  ManuscriptAssistantMessage() {
    Row() {
      if (this.isMultiSelectMode && this.isSelected) {
        Column()
          .width(2)
          .backgroundColor(this.manuscriptAccentDeep)
          .alignSelf(ItemAlign.Stretch)
          .margin({ right: 8 })
      }

      Column({ space: 8 }) {
        if (this.hasRenderableAttachments(this.message.attachments)) {
          this.AssistantAttachments()
        }

        if (!getAppUiState().chatOrderedResponseHistory &&
          this.message.contextCompactionState !== ContextCompactionUiState.NONE) {
          this.ContextCompactionStatusBar(this.message.contextCompactionState)
        }

        if (this.composeAssistantMarkdownContent(this.message.content).length === 0 &&
          this.message.contextCompactionState === ContextCompactionUiState.NONE &&
          (this.message.isGenerating || this.message.isSearching)) {
          Text('…')
            .fontFamily(MANUSCRIPT_BODY_FONT)
            .fontSize(15)
            .fontColor(getAppUiState().themeTextTertiary)
        } else if (this.isPlainManuscriptContent(this.composeAssistantMarkdownContent(this.message.content))) {
          Text(this.message.content)
            .width('100%')
            .fontFamily(MANUSCRIPT_BODY_FONT)
            .fontSize(15)
            .fontWeight(FontWeight.Regular)
            .fontColor(getAppUiState().themeTextPrimary)
            .lineHeight(25)
            .textAlign(TextAlign.JUSTIFY)
        } else {
          this.MessageContentMarkdown()
        }
      }
      .layoutWeight(1)
      .padding({ left: 34, right: 34 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .onTouch((event: TouchEvent) => {
      this.handleMultiSelectTouch(event)
    })
  }

  @Builder
  SubAgentPreviewSheet() {
    SubAgentPreviewSheetContent({
      onClose: (): void => {
        this.showSubAgentPreviewSheet = false
      }
    })
  }

  @Builder
  LatexPreviewSheet() {
    HdsSheetContainer({
      title: pickLocalizedText('公式预览', 'Formula Preview'),
      fillHeight: true,
      onBack: (): void => {
        this.showLatexPreview = false
      }
    }) {
      if (this.latexPreviewPixelMap !== undefined) {
        Scroll() {
          Row() {
            Image(this.latexPreviewPixelMap as image.PixelMap)
              .width(this.latexPreviewImageWidth * 1.5)
              .height(this.latexPreviewImageHeight * 1.5)
              .objectFit(ImageFit.Contain)
          }
          .padding({ left: 16, right: 16, top: 14, bottom: 14 })
          .justifyContent(FlexAlign.Start)
        }
        .width('100%')
        .height('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Auto)
      } else {
        Blank()
          .width('100%')
          .height('100%')
      }
    }
  }

  // 获取显示内容（编辑模式下使用预览内容）
  private computeDisplayContent(): string {
    return this.isEditing ? this.previewContent : this.message.content
  }

  private getDisplayContent(): string {
    this.ensureDerivedRenderCaches()
    return this.cachedDisplayContent
  }

  // 检查内容是否包含完整的 HTML 代码块
  private hasHtmlBlocks(content: string): boolean {
    return /```html?\s*\n[\s\S]*?```/.test(content)
  }

  // 将内容按 HTML 代码块边界分段，用于内联预览渲染
  private splitContentToSegments(content: string): ContentSegment[] {
    const segments: ContentSegment[] = []
    const pattern = /```html?\s*\n([\s\S]*?)```/g
    let lastIndex = 0
    let match = pattern.exec(content)

    while (match !== null) {
      const matchIndex = match.index
      // 添加 HTML 代码块之前的文本段
      if (matchIndex > lastIndex) {
        const textContent = content.substring(lastIndex, matchIndex)
        if (textContent.trim().length > 0) {
          segments.push({
            isHtml: false,
            renderContent: this.convertTaskListToReadonly(textContent)
          } as ContentSegment)
        }
      }
      // 添加 HTML 代码块段
      segments.push({ isHtml: true, renderContent: match[1] } as ContentSegment)
      lastIndex = matchIndex + match[0].length
      match = pattern.exec(content)
    }

    // 添加最后一个 HTML 代码块之后的剩余文本
    if (lastIndex < content.length) {
      const remaining = content.substring(lastIndex)
      if (remaining.trim().length > 0) {
        segments.push({
          isHtml: false,
          renderContent: this.convertTaskListToReadonly(remaining)
        } as ContentSegment)
      }
    }

    return segments
  }

  // 是否有显示附件（编辑模式下使用预览附件）
  private hasDisplayAttachments(): boolean {
    this.ensureDerivedRenderCaches()
    return this.cachedHasDisplayAttachments
  }

  // 输出区所有本地图片（AI 生图、Python 沙箱图等）统一使用 Markdown xcube-image:// 引用，
  // 渲染时解析为当前设备上的应用沙箱路径或 data URI，与网络图片共用同一套 Markdown 渲染链。
  private resolveMessageImageSources(content: string): string {
    let resolved = content
    for (let i = 0; i < this.message.attachments.length; i++) {
      const attachment = this.message.attachments[i]
      if (attachment.type !== AttachmentType.IMAGE) {
        continue
      }
      const internalUrl = buildMessageImageUrl(attachment.id)
      const imageSource = getChatAttachmentImageSource(attachment)
      if (internalUrl !== '' && imageSource !== '' && resolved.indexOf(internalUrl) >= 0) {
        resolved = resolved.split(internalUrl).join(imageSource)
      }
    }
    return resolved
  }

  private hasExplicitPythonSandboxImageMarkdown(attachmentId: string, internalUrl: string): boolean {
    if (!isPythonSandboxImageAttachmentId(attachmentId)) {
      return false
    }
    for (let i = 0; i < this.message.toolResults.length; i++) {
      try {
        const payload = JSON.parse(this.message.toolResults[i].content) as PythonSandboxInlineImagePayload
        const images = payload.images ?? []
        for (let j = 0; j < images.length; j++) {
          if ((images[j].attachmentId ?? '').trim() === attachmentId &&
            (images[j].markdown ?? '').indexOf(internalUrl) >= 0) {
            return true
          }
        }
      } catch (_error) {
        // 非 Python 工具结果无需处理。
      }
    }
    return false
  }

  private getAssistantAnswerMarkdownText(): string {
    let hasContentSegment = false
    const parts: string[] = []
    for (let i = 0; i < this.message.responseSegments.length; i++) {
      const segment = this.message.responseSegments[i]
      if (segment.type === AssistantResponseSegmentType.CONTENT) {
        hasContentSegment = true
        parts.push(segment.content)
      }
    }
    return hasContentSegment ? parts.join('\n') : this.message.content
  }

  // 兼容历史消息中仅保存在 attachments、正文尚未写入 Markdown 图片引用的助手图片：
  // 统一转为 Markdown 图片引用渲染，不再走单独的气泡顶部图片附件区。
  private getFallbackAssistantImageMarkdown(): string {
    if (this.message.role !== MessageRole.ASSISTANT) {
      return ''
    }
    const answerText = this.getAssistantAnswerMarkdownText()
    const lines: string[] = []
    for (let i = 0; i < this.message.attachments.length; i++) {
      const attachment = this.message.attachments[i]
      if (attachment.type !== AttachmentType.IMAGE) {
        continue
      }
      const internalUrl = buildMessageImageUrl(attachment.id)
      if (internalUrl === '' || getChatAttachmentImageSource(attachment) === '') {
        continue
      }
      if (answerText.indexOf(internalUrl) >= 0) {
        continue
      }
      if (this.hasExplicitPythonSandboxImageMarkdown(attachment.id, internalUrl)) {
        continue
      }
      const markdown = buildMessageImageMarkdown(attachment.name || 'image', attachment.id)
      if (markdown !== '') {
        lines.push(markdown)
      }
    }
    return lines.join('\n\n')
  }

  private composeAssistantMarkdownContent(content: string): string {
    const fallbackImages = this.getFallbackAssistantImageMarkdown()
    if (fallbackImages === '') {
      return content
    }
    return content.trim() === '' ? fallbackImages : `${fallbackImages}\n\n${content}`
  }

  // 提取用户消息的图片附件并保留原始索引（用于正确映射预览索引）
  private buildImageAttachmentEntries(attachments: MessageAttachment[]): ImageAttachmentEntry[] {
    if (this.message.role === MessageRole.ASSISTANT) {
      return []
    }
    const imageEntries: ImageAttachmentEntry[] = []
    for (let i = 0; i < attachments.length; i++) {
      if (attachments[i].type === AttachmentType.IMAGE) {
        imageEntries.push({
          attachment: attachments[i],
          originalIndex: i
        })
      }
    }
    return imageEntries
  }

  private getFileAttachments(attachments: MessageAttachment[]): MessageAttachment[] {
    const fileAttachments: MessageAttachment[] = []
    for (let i = 0; i < attachments.length; i++) {
      if (attachments[i].type === AttachmentType.FILE &&
        !isPythonSandboxFileAttachmentId(attachments[i].id)) {
        fileAttachments.push(attachments[i])
      }
    }
    return fileAttachments
  }

  private hasRenderableAttachments(attachments: MessageAttachment[]): boolean {
    const includeImages = this.message.role !== MessageRole.ASSISTANT
    for (let i = 0; i < attachments.length; i++) {
      if ((includeImages && attachments[i].type === AttachmentType.IMAGE) ||
        (attachments[i].type === AttachmentType.FILE &&
          !isPythonSandboxFileAttachmentId(attachments[i].id))) {
        return true
      }
    }
    return false
  }

  private isPdfAttachment(attachment: MessageAttachment): boolean {
    const mimeType = attachment.mimeType.toLowerCase()
    const name = attachment.name.toLowerCase()
    return mimeType === 'application/pdf' || name.endsWith('.pdf')
  }

  private getPreviewImageEntries(): ImageAttachmentEntry[] {
    this.ensureDerivedRenderCaches()
    return this.cachedPreviewImageEntries
  }

  private getPreviewImageGridRows(): number[] {
    this.ensureDerivedRenderCaches()
    return this.cachedPreviewImageGridRows
  }

  private hasPreviewTextContent(): boolean {
    this.ensureDerivedRenderCaches()
    return this.cachedHasPreviewTextContent
  }

  private getMessageImageEntries(): ImageAttachmentEntry[] {
    this.ensureDerivedRenderCaches()
    return this.cachedMessageImageEntries
  }

  private getMessageImageGridRows(): number[] {
    this.ensureDerivedRenderCaches()
    return this.cachedMessageImageGridRows
  }

  private getMessageFileAttachments(): MessageAttachment[] {
    this.ensureDerivedRenderCaches()
    return this.cachedMessageFileAttachments
  }

  private hasMessageTextContent(): boolean {
    this.ensureDerivedRenderCaches()
    return this.cachedHasMessageTextContent
  }

  private hasToolbarPayload(): boolean {
    this.ensureDerivedRenderCaches()
    return this.cachedHasToolbarPayload
  }

  private hasHtmlSegments(): boolean {
    this.ensureDerivedRenderCaches()
    return this.cachedHasHtmlSegments
  }

  private getContentSegments(): ContentSegment[] {
    this.ensureDerivedRenderCaches()
    return this.cachedContentSegments
  }

  private getReadonlyMessageContent(): string {
    this.ensureDerivedRenderCaches()
    if (this.readonlyMessageContentDirty) {
      this.readonlyMessageContentDirty = false
      this.cachedReadonlyMessageContent = this.convertTaskListToReadonly(this.message.content)
    }
    return this.cachedReadonlyMessageContent
  }

  private getReadonlyReasoningContent(): string {
    this.ensureDerivedRenderCaches()
    if (this.readonlyReasoningContentDirty) {
      this.readonlyReasoningContentDirty = false
      this.cachedReadonlyReasoningContent = this.convertTaskListToReadonly(this.message.reasoningContent)
    }
    return this.cachedReadonlyReasoningContent
  }

  private shouldShowUserToolbar(): boolean {
    return !this.isMultiSelectMode && !this.isEditing && this.hasToolbarPayload()
  }

  private shouldShowDocumentToolHint(): boolean {
    return !this.isEditing && this.message.role === MessageRole.USER && this.message.documentToolHint.trim() !== ''
  }

  private shouldShowAssistantToolbar(): boolean {
    return shouldShowAssistantMessageToolbar(this.message, this.isMultiSelectMode)
  }

  private shouldShowEstimatedCost(): boolean {
    return this.message.role === MessageRole.ASSISTANT &&
      this.message.billingEnabled &&
      !this.message.isGenerating &&
      this.message.billingCurrency !== ''
  }

  private getEstimatedCostText(): string {
    return `${formatBillingAmount(this.message.billingCurrency, this.message.estimatedCost)} ` +
      this.message.billingCurrency
  }

  private getCacheHitText(): string {
    return `${getMessageCacheHitPercent(this.message) ?? '--'}%`
  }

  private canCopyMessageContent(): boolean {
    return this.hasMessageTextContent()
  }

  private canReadMessageContent(): boolean {
    return getAppUiState().ttsEnabled && this.hasMessageTextContent()
  }

  private shouldShowVersionSwitcher(): boolean {
    return !this.isMultiSelectMode && !this.isEditing && this.message.versionCount > 1
  }

  private canSwitchToPreviousVersion(): boolean {
    return this.message.versionIndex > 0
  }

  private canSwitchToNextVersion(): boolean {
    return this.message.versionIndex < this.message.versionCount - 1
  }

  private normalizeToolFunctionName(raw: string): string {
    const value = raw as string | null | undefined
    if (value === undefined || value === null) {
      return ''
    }
    return value.trim().toLowerCase().replace(/[\s\-]+/g, '_')
  }

  private isAskUserToolCall(toolCall: ToolCall): boolean {
    const normalized = this.normalizeToolFunctionName(toolCall.functionName)
    return normalized === 'ask_user' || normalized === 'user_input' || normalized === 'ask'
  }

  private isMathChartToolCall(toolCall: ToolCall): boolean {
    const normalizedFunctionName = this.normalizeToolFunctionName(toolCall.functionName)
    const normalizedToolId = this.normalizeToolFunctionName(toolCall.toolId)
    return normalizedFunctionName === MATH_CHART_TOOL_ID || normalizedToolId === MATH_CHART_TOOL_ID
  }

  private isMapSearchToolCall(toolCall: ToolCall): boolean {
    const normalizedFunctionName = this.normalizeToolFunctionName(toolCall.functionName)
    const normalizedToolId = this.normalizeToolFunctionName(toolCall.toolId)
    return normalizedFunctionName === MAP_SEARCH_ROUTE_TOOL_ID || normalizedToolId === MAP_SEARCH_ROUTE_TOOL_ID
  }

  // 按工具身份（规范化函数名 + 来源标签）合并同一消息内的多次调用；
  // 同一消息的 AskUser 调用合并成一个结果栏，被隐藏的调用（如已有搜索引用的联网搜索）不入组
  private containsToolCallId(toolCallIds: string[], toolCallId: string): boolean {
    if (toolCallIds.length === 0) {
      return true
    }
    for (let i = 0; i < toolCallIds.length; i++) {
      if (toolCallIds[i] === toolCallId) {
        return true
      }
    }
    return false
  }

  private getToolCallRenderGroups(toolCallIds: string[] = []): ToolCallRenderGroup[] {
    const groups: ToolCallRenderGroup[] = []
    const groupIndex = new Map<string, ToolCallRenderGroup>()
    let askGroup: ToolCallRenderGroup | undefined = undefined
    const calls = this.timelineToolIndex.getCalls(toolCallIds)
    for (let i = 0; i < calls.length; i++) {
      const toolCall = calls[i]
      if (this.isAskUserToolCall(toolCall)) {
        if (askGroup === undefined) {
          askGroup = new ToolCallRenderGroup()
          askGroup.key = 'ask_group'
          askGroup.isAskUser = true
          groups.push(askGroup)
        }
        askGroup.askUserCalls.push(toolCall)
        continue
      }
      if (this.shouldHideToolCallCard(toolCall)) {
        continue
      }
      const identity = this.normalizeToolFunctionName(toolCall.functionName) + '|' + toolCall.sourceLabel.trim()
      let group = groupIndex.get(identity)
      if (group === undefined) {
        group = new ToolCallRenderGroup()
        group.key = 'tool_' + identity
        groupIndex.set(identity, group)
        groups.push(group)
      }
      // 按 toolCallId 关联结果：子智能体镜像的调用会与主循环的调用交错追加，
      // 位置配对会错位，必须用 id 配对
      const toolResult = this.findToolResultForCall(toolCall.id)
      group.entries.push(new ToolCallCardEntry(toolCall, toolResult))
      if (this.message.isGenerating && toolResult === null) {
        group.anyExecuting = true
      }
    }
    return groups
  }

  // 分组卡片的入参是本次 build 里临时创建的普通对象，不具备 @Trace 可观察性；
  // 键只带紧凑的内容版本，结果与参数更新时刷新卡片，不复制长载荷。
  private buildToolCallRenderGroupKey(group: ToolCallRenderGroup, index: number): string {
    let contentSignature = ''
    if (group.isAskUser) {
      let resolvedResults = 0
      for (let i = 0; i < group.askUserCalls.length; i++) {
        const call = group.askUserCalls[i]
        const result = this.findToolResultForCall(call.id)
        contentSignature += call.id + ':' + encodeRenderText(call, 'arguments', call.arguments)
        if (result !== null) {
          resolvedResults++
          contentSignature += encodeRenderText(result, 'content', result.content)
        }
      }
      return group.key + '_' + group.askUserCalls.length.toString() + '_' + resolvedResults.toString() + '_' +
        index.toString() + '_' + contentSignature
    }
    let resolvedResults = 0
    for (let i = 0; i < group.entries.length; i++) {
      const entry = group.entries[i]
      contentSignature += entry.toolCall.id + ':' + entry.toolCall.displayName + ':' +
        encodeRenderText(entry.toolCall, 'arguments', entry.toolCall.arguments)
      if (entry.toolResult !== null) {
        resolvedResults++
        contentSignature += (entry.toolResult.isError ? '1' : '0') + ':' +
          encodeRenderText(entry.toolResult, 'content', entry.toolResult.content)
      }
    }
    return group.key + '_' + group.entries.length.toString() + '_' + resolvedResults.toString() +
      (group.anyExecuting ? '_e' : '_d') + '_' + index.toString() + '_' + contentSignature
  }

  @Computed
  private get themeProposals(): ChatThemeProposal[] {
    const proposals: ChatThemeProposal[] = []
    for (const call of this.message.toolCalls) {
      if (call.sourceType !== ToolSourceType.BUILTIN || call.toolId !== 'use_skill') continue
      const result = this.timelineToolIndex.getResult(call.id)
      if (!result || result.isError) continue
      const palette = readThemeProposal(result.content)
      if (palette) proposals.push({ callId: call.id, palette: palette })
    }
    return proposals
  }

  @Computed
  private get timelineToolIndex(): TimelineToolIndex {
    return new TimelineToolIndex(this.message.toolCalls, this.message.toolResults)
  }

  // 工具集合变化时才重建，分组和结果查询共用同一份索引。
  private findToolResultForCall(toolCallId: string): ToolResult | null {
    return this.timelineToolIndex.getResult(toolCallId)
  }

  private getToolResultContentForCall(toolCallId: string): string {
    const result = this.findToolResultForCall(toolCallId)
    return result !== null ? result.content : ''
  }

  private getAskUserResultContents(toolCalls: ToolCall[]): string[] {
    const contents: string[] = []
    for (let i = 0; i < toolCalls.length; i++) {
      contents.push(this.getToolResultContentForCall(toolCalls[i].id))
    }
    return contents
  }

  private areAllAskUserCallsAnswered(toolCalls: ToolCall[]): boolean {
    if (toolCalls.length === 0) {
      return false
    }
    for (let i = 0; i < toolCalls.length; i++) {
      if (this.findToolResultForCall(toolCalls[i].id) === null) {
        return false
      }
    }
    return true
  }

  private parseMathChartToolPayload(content: string): MathChartToolPayload | null {
    try {
      return JSON.parse(content) as MathChartToolPayload
    } catch (_error) {
      return null
    }
  }

  private getVChartPayloads(toolCallIds: string[] = []): MessageVChartPayload[] {
    const payloads: MessageVChartPayload[] = []
    const calls = this.timelineToolIndex.getCalls(toolCallIds)
    for (let i = 0; i < calls.length; i++) {
      const toolCall = calls[i]
      if (!this.isMathChartToolCall(toolCall)) {
        continue
      }
      const toolResult = this.findToolResultForCall(toolCall.id)
      if (toolResult === null || toolResult.isError) {
        continue
      }
      const payload = this.parseMathChartToolPayload(toolResult.content)
      if (payload === null || payload.chart_spec === undefined) {
        continue
      }
      const specJson = payload.chart_spec.trim()
      if (specJson === '') {
        continue
      }
      payloads.push(new MessageVChartPayload(
        toolCall.id,
        specJson,
        payload.summary ?? '',
        payload.chartType ?? payload.chart_type ?? 'line'
      ))
    }
    return payloads
  }

  private getMapPayloads(toolCallIds: string[] = []): MessageMapPayload[] {
    const payloads: MessageMapPayload[] = []
    const calls = this.timelineToolIndex.getCalls(toolCallIds)
    for (let i = 0; i < calls.length; i++) {
      const toolCall = calls[i]
      if (!this.isMapSearchToolCall(toolCall)) {
        continue
      }
      const toolResult = this.findToolResultForCall(toolCall.id)
      if (toolResult === null || toolResult.isError || toolResult.content.trim() === '') {
        continue
      }
      if (!shouldDisplayMapResult(toolResult.content)) {
        continue
      }
      payloads.push(new MessageMapPayload(toolCall.id, toolResult.content))
    }
    return payloads
  }

  private openLatexPreview(text: string, pixelMap: image.PixelMap): boolean {
    const size = pixelMap.getImageInfoSync().size
    this.latexPreviewText = text
    this.latexPreviewPixelMap = pixelMap
    this.latexPreviewImageWidth = Math.max(1, px2vp(size.width))
    this.latexPreviewImageHeight = Math.max(1, px2vp(size.height))
    this.showLatexPreview = true
    return true
  }

  // 生成两列网格行索引
  private buildImageGridRows(imageCount: number): number[] {
    const rows: number[] = []
    if (imageCount <= 0) {
      return rows
    }
    const rowCount = Math.ceil(imageCount / 2)
    for (let i = 0; i < rowCount; i++) {
      rows.push(i)
    }
    return rows
  }

  // 将 hex 颜色向白色方向混合（用于多选选中态）
  private lightenColor(hex: string, amount: number): string {
    let c = hex.replace('#', '')
    if (c.length === 3) {
      c = c[0] + c[0] + c[1] + c[1] + c[2] + c[2]
    }
    const r = Math.min(255, Math.round(parseInt(c.substring(0, 2), 16) + (255 - parseInt(c.substring(0, 2), 16)) * amount))
    const g = Math.min(255, Math.round(parseInt(c.substring(2, 4), 16) + (255 - parseInt(c.substring(2, 4), 16)) * amount))
    const b = Math.min(255, Math.round(parseInt(c.substring(4, 6), 16) + (255 - parseInt(c.substring(4, 6), 16)) * amount))
    return `#${r.toString(16).padStart(2, '0')}${g.toString(16).padStart(2, '0')}${b.toString(16).padStart(2, '0')}`
  }

  private openWebSheetForLink(title: string, src: string): boolean {
    let url = src.trim()
    if (url === '') {
      return false
    }
    if (parseSessionDeepLink(url) !== '') {
      this.onOpenLink(title.trim(), url)
      return true
    }
    if (parsePythonSandboxFileUrl(url) !== '') {
      this.onOpenLink(title.trim(), url)
      return true
    }
    if (url.startsWith('mailto:') || url.startsWith('tel:')) {
      return false
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      // 兼容 markdown 中的裸域名链接
      if (url.indexOf('://') < 0) {
        url = 'https://' + url
      } else {
        return false
      }
    }

    this.onOpenLink(title.trim(), url)
    return true
  }

  @Builder
  VersionSwitcher() {
    Row({ space: 4 }) {
      SymbolGlyph($r('sys.symbol.chevron_left'))
        .fontSize(13)
        .fontColor([this.canSwitchToPreviousVersion() ? $r('app.color.text_tertiary') : getAppUiState().themePrimaryLight])
        .onClick(() => {
          if (this.canSwitchToPreviousVersion()) {
            this.onSwitchVersion(-1)
          }
        })

      Text(`${this.message.versionIndex + 1}/${this.message.versionCount}`)
        .fontSize(12)
        .fontColor($r('app.color.text_tertiary'))
        .width(34)
        .textAlign(TextAlign.Center)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(13)
        .fontColor([this.canSwitchToNextVersion() ? $r('app.color.text_tertiary') : getAppUiState().themePrimaryLight])
        .onClick(() => {
          if (this.canSwitchToNextVersion()) {
            this.onSwitchVersion(1)
          }
        })
    }
    .height(24)
    .padding({ left: 6, right: 6 })
    .borderRadius(12)
    .backgroundColor(this.themePrimaryLight)
  }

  private getMessageToolbarHeight(): number {
    return this.isManuscriptMode ? 30 : 34
  }

  private getMessageToolbarButtonSize(): number {
    return this.isManuscriptMode ? 26 : 28
  }

  private getMessageToolbarIconSize(): number {
    return this.isManuscriptMode ? 14 : 13
  }

  @Builder
  private MessageCopyButton() {
    if (this.canCopyMessageContent()) {
      Button({ type: ButtonType.Circle, stateEffect: this.message.role === MessageRole.ASSISTANT || this.isManuscriptMode }) {
        SymbolGlyph(this.copyIconState === CopyIconState.COPIED ?
          $r('sys.symbol.checkmark_square_on_square_fill') : $r('sys.symbol.plus_square_on_square'))
          .fontSize(this.getMessageToolbarIconSize())
          .fontColor([this.copyIconState === CopyIconState.COPIED ? this.themePrimary : this.messageToolbarIconColor])
          .symbolEffect(new ReplaceSymbolEffect(EffectScope.WHOLE), this.copyIconState)
      }
      .width(this.getMessageToolbarButtonSize())
      .height(this.getMessageToolbarButtonSize())
      .padding(0)
      .backgroundColor(Color.Transparent)
      .accessibilityText(this.copyIconState === CopyIconState.COPIED ? $r('app.string.copy_success') : $r('app.string.copy'))
      .onClick((): void => {
        this.copyToClipboard(getAnnotatedDisplayText(skillReferenceText(this.message.content, getSkillService().referenceCommands), this.message.replyAnnotations.length), true)
      })
    }
  }

  // 工具栏各按钮/版本文本都是固定宽度，Divider 固定 1vp。
  // 根据可见项求宽度，避免把整个 TabBar 的外扩尺寸当作 Row 宽度，或锁住后续增减项。
  private getUserActionToolbarWidth(): number {
    const actionCount = 3 + (this.canCopyMessageContent() ? 1 : 0)
    const versionItems = this.shouldShowVersionSwitcher() ? 3 : 0
    const separatorCount = versionItems > 0 ? 1 : 0
    const itemCount = actionCount + versionItems + separatorCount
    return (actionCount + versionItems) * this.getMessageToolbarButtonSize() +
      separatorCount * 7 + Math.max(0, itemCount - 1) * 2 + 6
  }

  @Builder
  private UserActionToolbarContent() {
    if (this.shouldShowVersionSwitcher()) {
      Button({ type: ButtonType.Circle, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(13)
          .fontColor([this.canSwitchToPreviousVersion()
            ? $r('app.color.text_tertiary') : getAppUiState().themePrimaryLight])
      }
      .width(this.getMessageToolbarButtonSize())
      .height(this.getMessageToolbarButtonSize())
      .padding(0)
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        if (this.canSwitchToPreviousVersion()) {
          this.onSwitchVersion(-1)
        }
      })

      Text(`${this.message.versionIndex + 1}/${this.message.versionCount}`)
        .fontSize(12)
        .fontColor($r('app.color.text_tertiary'))
        .width(this.getMessageToolbarButtonSize())
        .textAlign(TextAlign.Center)

      Button({ type: ButtonType.Circle, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(13)
          .fontColor([this.canSwitchToNextVersion()
            ? $r('app.color.text_tertiary') : getAppUiState().themePrimaryLight])
      }
      .width(this.getMessageToolbarButtonSize())
      .height(this.getMessageToolbarButtonSize())
      .padding(0)
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        if (this.canSwitchToNextVersion()) {
          this.onSwitchVersion(1)
        }
      })

      Divider()
        .width(1)
        .vertical(true)
        .height(14)
        .color(getAppUiState().themePrimaryLight)
        .margin({ left: 3, right: 3 })
    }

    this.MessageCopyButton()

    // 重新生成
    Button({ type: ButtonType.Circle, stateEffect: false }) {
      SymbolGlyph($r('sys.symbol.arrow_clockwise'))
        .fontSize(13)
        .fontColor([$r('app.color.text_tertiary')])
    }
    .width(this.getMessageToolbarButtonSize())
    .height(this.getMessageToolbarButtonSize())
    .padding(0)
    .backgroundColor(Color.Transparent)
    .onClick(() => {
      this.onRegenerate()
    })

    // 编辑
    Button({ type: ButtonType.Circle, stateEffect: false }) {
      SymbolGlyph($r('sys.symbol.square_and_pencil'))
        .fontSize(13)
        .fontColor([$r('app.color.text_tertiary')])
    }
    .width(this.getMessageToolbarButtonSize())
    .height(this.getMessageToolbarButtonSize())
    .padding(0)
    .backgroundColor(Color.Transparent)
    .onClick(() => {
      this.onEdit()
    })

    // 更多
    Button({ type: ButtonType.Circle, stateEffect: false }) {
      SymbolGlyph($r('sys.symbol.dot_grid_2x2'))
        .fontSize(13)
        .fontColor([$r('app.color.text_tertiary')])
    }
    .width(this.getMessageToolbarButtonSize())
    .height(this.getMessageToolbarButtonSize())
    .padding(0)
    .backgroundColor(Color.Transparent)
    .bindMenu(this.MessageMoreMenu(), getAppMenuOptions())
  }

  @Builder
  UserMessage() {
    Column() {
      Row() {
        Row() {
          UserMessageSurface({
            hasAttachments: this.hasDisplayAttachments(),
            isEditing: this.isEditing,
            isSelected: this.isMultiSelectMode && this.isSelected
          }) {
            if (!this.isEditing && this.message.replyAnnotations.length > 0) {
              this.AnnotationCount(this.message.replyAnnotations)
            }
            if (this.hasDisplayAttachments()) {
              if (this.isEditing) {
                this.PreviewAttachments()
              } else {
                this.UserAttachments()
              }
            }
            if (this.shouldShowDocumentToolHint()) {
              this.DocumentToolHintBlock()
            }
            this.UserMessageText()
          }

          // 多选选中竖条
          if (this.isMultiSelectMode && this.isSelected) {
            Column()
              .width(3)
              .borderRadius(1.5)
              .backgroundColor(this.themePrimary)
              .alignSelf(ItemAlign.Stretch)
              .margin({ left: 4 })
          }
        }
        .enabled(!this.isMultiSelectMode)
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .alignItems(VerticalAlign.Top)

      // 用户消息工具栏
      if (this.shouldShowUserToolbar()) {
        Row() {
          Blank()

          InteractiveMaterialRow({
            surfaceWidth: this.getUserActionToolbarWidth(),
            surfaceHeight: this.getMessageToolbarHeight()
          }) {
            this.UserActionToolbarContent()
          }
        }
        .width('100%')
        .margin({ top: 6 })
      }

    }
    .width('100%')
    .alignItems(HorizontalAlign.End)
    .onTouch((event: TouchEvent) => {
      this.handleMultiSelectTouch(event)
    })
  }

  @Builder
  DocumentToolHintBlock() {
    Row({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.gearshape'))
        .fontSize(13)
        .fontColor([this.userSurfaceSecondaryTextColor])

      Text(this.message.documentToolHint)
        .fontSize(12)
        .fontColor(this.userSurfaceSecondaryTextColor)
        .maxLines(2)
        .wordBreak(WordBreak.BREAK_WORD)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .alignSelf(ItemAlign.Stretch)
    .padding({ left: 8, right: 9, top: 6, bottom: 6 })
    .backgroundColor(this.userAttachmentChipBgColor)
    .borderRadius(8)
    .margin({ bottom: this.getDisplayContent().length > 0 ? 6 : 0 })
  }

  // 编辑模式下的简化附件预览（无手势交互）
  @Builder
  PreviewAttachments() {
    Column() {
      if (this.getPreviewImageEntries().length === 1) {
        this.CompactSingleImage(
          this.getPreviewImageEntries()[0].attachment, -1,
          (this.hasPreviewTextContent() || this.getFileAttachments(this.previewAttachments).length > 0) ? 6 : 0
        )
      } else if (this.getPreviewImageEntries().length > 1) {
        Column({ space: this.compactImageGap }) {
          ForEach(this.getPreviewImageGridRows(), (rowIndex: number) => {
            Row({ space: this.compactImageGap }) {
              this.CompactGridImage(this.getPreviewImageEntries()[rowIndex * 2].attachment)

              if (rowIndex * 2 + 1 < this.getPreviewImageEntries().length) {
                this.CompactGridImage(this.getPreviewImageEntries()[rowIndex * 2 + 1].attachment)
              } else {
                Blank()
                  .layoutWeight(1)
              }
            }
            .width(this.compactImageContainerWidth)
          }, (rowIndex: number) => rowIndex.toString())
        }
        .margin({
          bottom: (this.hasPreviewTextContent() || this.getFileAttachments(this.previewAttachments).length > 0) ? 6 : 0
        })
      }

      ForEach(this.getFileAttachments(this.previewAttachments), (attachment: MessageAttachment, index: number) => {
        Row() {
          FileIcon({ fileName: attachment.name, mimeType: attachment.mimeType, iconSize: 18 })

          Text(attachment.name)
            .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : 'HarmonyOS Sans')
            .fontSize(12)
            .fontColor(this.userSurfacePrimaryTextColor)
            .margin({ left: 6 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .alignSelf(ItemAlign.Stretch)
        .padding(8)
        .backgroundColor(this.userAttachmentChipBgColor)
        .border({
          width: this.isManuscriptMode ? 0.5 : 0,
          color: this.isManuscriptMode ? withColorAlpha(this.manuscriptAccentDeep, '4D') : Color.Transparent
        })
        .borderRadius(8)
        .margin({ bottom: this.hasPreviewTextContent() ? 6 : 0 })
      }, (attachment: MessageAttachment, index: number) => attachment.id || attachment.filePath || index.toString())
    }
    .alignSelf(ItemAlign.Stretch)
    .alignItems(HorizontalAlign.End)
  }

  @Builder
  private ThumbnailContent(attachment: MessageAttachment, attachmentIndex: number) {
    Column() {
      Image(getChatAttachmentImageSource(attachment))
        .id(attachmentIndex >= 0 ? 'img_' + attachment.id : undefined)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .borderRadius(8)
        .clip(true)
    }
    .width('100%')
    .height(this.compactImageMaxHeight)
    .onClick(attachmentIndex < 0 ? undefined : (): void => { this.onImageClick(getChatAttachmentImageSource(attachment)) })
  }

  @Builder
  CompactSingleImage(attachment: MessageAttachment, attachmentIndex: number, bottomMargin: number) {
    if (getChatAttachmentImageSource(attachment) !== '') {
      ChatRichContentSurface({
        cornerRadius: 8,
        layoutWidth: this.compactImageContainerWidth,
        content: (): void => { this.ThumbnailContent(attachment, attachmentIndex) }
      })
        .margin({ bottom: bottomMargin })
    }
  }

  @Builder
  CompactGridImage(attachment: MessageAttachment, attachmentIndex: number = -1) {
    if (getChatAttachmentImageSource(attachment) !== '') {
      ChatRichContentSurface({
        cornerRadius: 8,
        content: (): void => { this.ThumbnailContent(attachment, attachmentIndex) }
      })
        .layoutWeight(1)
    }
  }

  @Builder
  UserAttachments() {
    Column() {
      if (this.getMessageImageEntries().length === 1) {
        this.CompactSingleImage(
          this.getMessageImageEntries()[0].attachment,
          this.getMessageImageEntries()[0].originalIndex,
          this.hasMessageTextContent() ? 6 : 0
        )
      } else if (this.getMessageImageEntries().length > 1) {
        Column({ space: this.compactImageGap }) {
          ForEach(this.getMessageImageGridRows(), (rowIndex: number) => {
            Row({ space: this.compactImageGap }) {
              this.CompactGridImage(
                this.getMessageImageEntries()[rowIndex * 2].attachment,
                this.getMessageImageEntries()[rowIndex * 2].originalIndex
              )

              if (rowIndex * 2 + 1 < this.getMessageImageEntries().length) {
                this.CompactGridImage(
                  this.getMessageImageEntries()[rowIndex * 2 + 1].attachment,
                  this.getMessageImageEntries()[rowIndex * 2 + 1].originalIndex
                )
              } else {
                Blank()
                  .layoutWeight(1)
              }
            }
            .width(this.compactImageContainerWidth)
          }, (rowIndex: number) => `${this.message.id}_user_${rowIndex}`)
        }
        .margin({ bottom: this.hasMessageTextContent() ? 6 : 0 })
      }

      ForEach(this.getMessageFileAttachments(), (attachment: MessageAttachment, index: number) => {
        Row() {
          FileIcon({ fileName: attachment.name, mimeType: attachment.mimeType, iconSize: 18 })

          Text(attachment.name)
            .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : 'HarmonyOS Sans')
            .fontSize(12)
            .fontColor(this.userSurfacePrimaryTextColor)
            .margin({ left: 6 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .alignSelf(ItemAlign.Stretch)
        .padding(8)
        .backgroundColor(this.userAttachmentChipBgColor)
        .border({
          width: this.isManuscriptMode ? 0.5 : 0,
          color: this.isManuscriptMode ? withColorAlpha(this.manuscriptAccentDeep, '4D') : Color.Transparent
        })
        .borderRadius(8)
        .margin({ bottom: this.hasMessageTextContent() ? 6 : 0 })
        .onClick(() => {
          if (this.isPdfAttachment(attachment)) {
            this.onFileAttachmentClick(attachment)
          }
        })
      }, (attachment: MessageAttachment, index: number) => attachment.id || attachment.filePath || index.toString())
    }
    // 由气泡内容区决定宽度。这里不能使用 100%，否则百分比会按气泡的
    // 外部约束计算，叠加气泡 padding 后附件栏会越过右侧圆角。
    .alignSelf(ItemAlign.Stretch)
    .alignItems(HorizontalAlign.End)
  }

  @Builder
  AssistantAttachments() {
    Column() {
      ForEach(this.getMessageFileAttachments(), (attachment: MessageAttachment, index: number) => {
        Row() {
          FileIcon({ fileName: attachment.name, mimeType: attachment.mimeType, iconSize: 18 })

          Text(attachment.name)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .margin({ left: 6 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .padding(8)
        .backgroundColor(getAppUiState().themePrimaryLight)
        .borderRadius(8)
        .margin({ bottom: 8 })
        .onClick(() => {
          if (this.isPdfAttachment(attachment)) {
            this.onFileAttachmentClick(attachment)
          }
        })
      }, (attachment: MessageAttachment, index: number) => attachment.id || attachment.filePath || index.toString())
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private MessageMoreMenu() {
    Menu() {
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.share')),
        content: $r('app.string.menu_share')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => { this.onShareMessage() })

      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.checkmark_circle')),
        content: $r('app.string.menu_multi_select')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => { this.onEnterMultiSelect(this.message.id) })

      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.trash'), $r('app.color.status_error')),
        content: $r('app.string.delete')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .contentFontColor($r('app.color.status_error'))
        .onClick(() => { this.onDelete() })
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  @Builder
  private AssistantActionToolbarContent() {
    if (this.shouldShowVersionSwitcher()) {
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(this.getMessageToolbarIconSize())
          .fontColor([this.canSwitchToPreviousVersion()
            ? this.messageToolbarIconColor : getAppUiState().themePrimaryLight])
      }
      .width(this.getMessageToolbarButtonSize())
      .height(this.getMessageToolbarButtonSize())
      .padding(0)
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        if (this.canSwitchToPreviousVersion()) {
          this.onSwitchVersion(-1)
        }
      })

      Text(`${this.message.versionIndex + 1}/${this.message.versionCount}`)
        .fontSize(12)
        .fontColor(this.messageToolbarIconColor)
        .width(this.getMessageToolbarButtonSize())
        .textAlign(TextAlign.Center)

      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(this.getMessageToolbarIconSize())
          .fontColor([this.canSwitchToNextVersion()
            ? this.messageToolbarIconColor : getAppUiState().themePrimaryLight])
      }
      .width(this.getMessageToolbarButtonSize())
      .height(this.getMessageToolbarButtonSize())
      .padding(0)
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        if (this.canSwitchToNextVersion()) {
          this.onSwitchVersion(1)
        }
      })

      Divider()
        .width(1)
        .vertical(true)
        .height(14)
        .color(getAppUiState().themePrimaryLight)
        .margin(this.isManuscriptMode ? 0 : { left: 3, right: 3 })
    }

    this.MessageCopyButton()

    Button({ type: ButtonType.Circle }) {
      SymbolGlyph($r('sys.symbol.arrow_clockwise'))
        .fontSize(this.getMessageToolbarIconSize())
        .fontColor([this.messageToolbarIconColor])
    }
    .width(this.getMessageToolbarButtonSize())
    .height(this.getMessageToolbarButtonSize())
    .padding(0)
    .backgroundColor(Color.Transparent)
    .onClick(() => {
      this.onRegenerate()
    })

    if (this.canReadMessageContent()) {
      Button({ type: ButtonType.Circle }) {
        if (this.ttsLoadingMessageId === this.message.id) {
          LoadingProgress()
            .width(this.getMessageToolbarIconSize())
            .height(this.getMessageToolbarIconSize())
            .color(this.themePrimary)
        } else {
          SymbolGlyph((this.speakingMessageId === this.message.id)
            ? $r('sys.symbol.pause') : $r('sys.symbol.speaker_wave_2'))
            .fontSize(this.getMessageToolbarIconSize())
            .fontColor([(this.speakingMessageId === this.message.id)
              ? this.themePrimary : this.messageToolbarIconColor])
        }
      }
      .width(this.getMessageToolbarButtonSize())
      .height(this.getMessageToolbarButtonSize())
      .padding(0)
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        if (this.ttsLoadingMessageId === this.message.id ||
          this.speakingMessageId === this.message.id) {
          this.onTTSStop()
        } else {
          this.onTTS(this.message.id, this.message.content)
        }
      })
    }

    Divider()
      .width(1)
      .vertical(true)
      .height(14)
      .color(getAppUiState().themePrimaryLight)
      .margin(this.isManuscriptMode ? 0 : { left: 3, right: 3 })

    Button({ type: ButtonType.Circle }) {
      SymbolGlyph($r('sys.symbol.dart_target'))
        .fontSize(this.getMessageToolbarIconSize())
        .fontColor([this.messageToolbarIconColor])
    }
    .width(this.getMessageToolbarButtonSize())
    .height(this.getMessageToolbarButtonSize())
    .padding(0)
    .backgroundColor(Color.Transparent)
    .onClick(() => {
      this.showCacheHitPopup = !this.showCacheHitPopup
    })
    .bindPopup(this.showCacheHitPopup, {
      message: this.getCacheHitText(),
      placement: Placement.Top,
      systemMaterial: createAppImmersiveMaterial(),
      onStateChange: (event) => {
        this.showCacheHitPopup = event.isVisible
      }
    })

    if (this.shouldShowEstimatedCost()) {
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.yuansign_coupon'))
          .fontSize(this.getMessageToolbarIconSize())
          .fontColor([this.messageToolbarIconColor])
      }
      .width(this.getMessageToolbarButtonSize())
      .height(this.getMessageToolbarButtonSize())
      .padding(0)
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        this.showEstimatedCostPopup = !this.showEstimatedCostPopup
      })
      .bindPopup(this.showEstimatedCostPopup, {
        message: this.getEstimatedCostText(),
        placement: Placement.Top,
        systemMaterial: createAppImmersiveMaterial(),
        onStateChange: (event) => {
          this.showEstimatedCostPopup = event.isVisible
        }
      })
    }

    Button({ type: ButtonType.Circle }) {
      SymbolGlyph($r('sys.symbol.dot_grid_2x2'))
        .fontSize(this.getMessageToolbarIconSize())
        .fontColor([this.messageToolbarIconColor])
    }
    .width(this.getMessageToolbarButtonSize())
    .height(this.getMessageToolbarButtonSize())
    .padding(0)
    .backgroundColor(Color.Transparent)
    .bindMenu(this.MessageMoreMenu(), getAppMenuOptions())
  }

  private appendLegacyImageSegmentIfNeeded(segments: AssistantResponseSegment[]): AssistantResponseSegment[] {
    const fallbackImages = this.getFallbackAssistantImageMarkdown()
    if (fallbackImages === '') {
      return segments
    }
    const imageSegment = new AssistantResponseSegment(
      `${this.message.id}_legacy_images`,
      AssistantResponseSegmentType.CONTENT,
      fallbackImages
    )
    const firstContentIndex = segments.findIndex((segment: AssistantResponseSegment): boolean =>
      segment.type === AssistantResponseSegmentType.CONTENT)
    if (firstContentIndex < 0) {
      return [...segments, imageSegment]
    }
    return [
      ...segments.slice(0, firstContentIndex),
      imageSegment,
      ...segments.slice(firstContentIndex)
    ]
  }

  @Computed
  private get orderedResponseSegments(): AssistantResponseSegment[] {
    if (this.message.responseSegments.length > 0) {
      let hasCompactionSegment = false
      for (let i = 0; i < this.message.responseSegments.length; i++) {
        if (this.message.responseSegments[i].type === AssistantResponseSegmentType.CONTEXT_COMPACTION) {
          hasCompactionSegment = true
          break
        }
      }
      // 兼容升级前已经持久化完成状态、但时间线里尚无压缩节点的消息。
      const baseSegments = (!hasCompactionSegment && this.message.contextCompactionState !== ContextCompactionUiState.NONE)
        ? [new AssistantResponseSegment(
          `${this.message.id}_legacy_context_compaction`,
          AssistantResponseSegmentType.CONTEXT_COMPACTION,
          this.message.contextCompactionState
        ), ...this.message.responseSegments]
        : this.message.responseSegments
      return this.appendLegacyImageSegmentIfNeeded(baseSegments)
    }

    // 旧消息没有时间线字段，只能按现有可恢复信息生成稳定的兼容顺序。
    const segments: AssistantResponseSegment[] = []
    if (this.message.contextCompactionState !== ContextCompactionUiState.NONE) {
      segments.push(new AssistantResponseSegment(
        `${this.message.id}_legacy_context_compaction`,
        AssistantResponseSegmentType.CONTEXT_COMPACTION,
        this.message.contextCompactionState
      ))
    }
    if (this.message.reasoningContent.trim() !== '') {
      segments.push(new AssistantResponseSegment(
        `${this.message.id}_legacy_reasoning`,
        AssistantResponseSegmentType.REASONING,
        this.message.reasoningContent
      ))
    }
    if (this.message.toolCalls.length > 0) {
      const toolCallIds: string[] = []
      for (let i = 0; i < this.message.toolCalls.length; i++) {
        toolCallIds.push(this.message.toolCalls[i].id)
      }
      segments.push(new AssistantResponseSegment(
        `${this.message.id}_legacy_tools`,
        AssistantResponseSegmentType.TOOL_CALLS,
        '',
        toolCallIds
      ))
    }
    if (this.message.content.trim() !== '') {
      segments.push(new AssistantResponseSegment(
        `${this.message.id}_legacy_content`,
        AssistantResponseSegmentType.CONTENT,
        this.message.content
      ))
    }
    return this.appendLegacyImageSegmentIfNeeded(segments)
  }

  private getUserGuidanceSegments(): AssistantResponseSegment[] {
    const result: AssistantResponseSegment[] = []
    for (let i = 0; i < this.message.responseSegments.length; i++) {
      const segment = this.message.responseSegments[i]
      if (segment.type === AssistantResponseSegmentType.USER_GUIDANCE &&
        (segment.content.trim().length > 0 || segment.replyAnnotations.length > 0 || segment.attachments.length > 0)) {
        result.push(segment)
      }
    }
    return result
  }

  private getSegmentImageEntries(segment: AssistantResponseSegment): ImageAttachmentEntry[] {
    const imageEntries: ImageAttachmentEntry[] = []
    for (let i = 0; i < segment.attachments.length; i++) {
      if (segment.attachments[i].type === AttachmentType.IMAGE) {
        imageEntries.push({
          attachment: segment.attachments[i],
          originalIndex: i
        })
      }
    }
    return imageEntries
  }

  private getSegmentImageGridRows(imageCount: number): number[] {
    const rows: number[] = []
    const rowCount = Math.ceil(imageCount / 2)
    for (let i = 0; i < rowCount; i++) {
      rows.push(i)
    }
    return rows
  }

  private isTimelineReasoningExpanded(segment: AssistantResponseSegment): boolean {
    if (this.hideThinking) {
      return false
    }
    // 用户的显式选择优先于"生成中默认展开"，否则思考过程中永远折不起来
    if (this.collapsedTimelineReasoningIds.includes(segment.id)) {
      return false
    }
    if (this.expandedTimelineReasoningIds.includes(segment.id)) {
      return true
    }
    return this.isActiveTimelineSegment(segment)
  }

  private isActiveTimelineSegment(segment: AssistantResponseSegment): boolean {
    return this.message.isGenerating && this.activeTimelineSegmentId === segment.id
  }

  @Computed
  private get activeTimelineSegmentId(): string {
    const segments = this.orderedResponseSegments
    return segments.length > 0 ? segments[segments.length - 1].id : ''
  }

  // 以当前实际展示状态为准取反，保证一次点击就有可见变化
  private toggleTimelineReasoning(segment: AssistantResponseSegment): void {
    if (this.hideThinking) {
      return
    }
    const shouldExpand = !this.isTimelineReasoningExpanded(segment)
    this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
      this.expandedTimelineReasoningIds =
        shouldExpand ? appendUniqueId(this.expandedTimelineReasoningIds, segment.id)
          : removeId(this.expandedTimelineReasoningIds, segment.id)
      this.collapsedTimelineReasoningIds =
        shouldExpand ? removeId(this.collapsedTimelineReasoningIds, segment.id)
          : appendUniqueId(this.collapsedTimelineReasoningIds, segment.id)
    })
  }

  @Computed
  private get lastWebSearchCallId(): string {
    let lastWebSearchCallId = ''
    for (let i = 0; i < this.message.toolCalls.length; i++) {
      if (this.isWebSearchToolCall(this.message.toolCalls[i])) {
        lastWebSearchCallId = this.message.toolCalls[i].id
      }
    }
    return lastWebSearchCallId
  }

  private shouldShowTimelineSearchReferences(segment: AssistantResponseSegment): boolean {
    return this.message.hasSearchReferences() && this.lastWebSearchCallId !== '' &&
      this.containsToolCallId(segment.toolCallIds, this.lastWebSearchCallId)
  }

  // ========== 展示块编排 ==========
  // 相邻的工具结果条 / 思考条 / 搜索结果条 / 追问条并进同一个 BARS 块；
  // 三条及以上默认收为单栏。图表、地图、附件等富卡片各自成块。
  //
  // @Computed 在同一轮更新中只计算一次结构签名，内外层所有条目共用。
  // 普通方法即使命中块缓存，也会让每一行重新扫描所有段落，退化为 O(N²)。
  @Computed
  private get timelineStructureSignature(): string {
    const message = this.message
    let signature = message.id +
      '|' + message.toolCalls.length.toString() +
      '|' + message.toolResults.length.toString() +
      '|' + message.searchReferences.length.toString() +
      '|' + message.attachments.length.toString() +
      '|' + message.responseSegments.length.toString() +
      '|' + (message.isGenerating ? '1' : '0') +
      '|' + message.contextCompactionState +
      '|' + (message.reasoningContent.length > 0 ? '1' : '0') +
      '|' + (this.getFallbackAssistantImageMarkdown() !== '' ? '1' : '0') +
      '|' + (getAppUiState().chatOrderedResponseHistory ? '1' : '0') + '|'
    // 段落只看类型与"是否已有内容"：内容继续增长不会改变块结构，
    // 正文流式期间因此不会反复重算。
    for (let i = 0; i < message.responseSegments.length; i++) {
      const segment = message.responseSegments[i]
      signature += segment.id + ':' + segment.type + ':' + (hasNonWhitespace(segment.content) ? '1' : '0') +
        ':' + segment.toolCallIds.join(',') + '|'
    }
    for (let i = 0; i < message.toolCalls.length; i++) {
      const call = message.toolCalls[i]
      signature += call.id + ':' + call.functionName + ':' + call.toolId + ':' + call.displayName + ':' + call.sourceLabel + ':' +
        encodeRenderText(call, 'arguments', call.arguments) + '|'
    }
    for (let i = 0; i < message.toolResults.length; i++) {
      const result = message.toolResults[i]
      signature += result.toolCallId + ':' + (result.isError ? '1' : '0') + ':' +
        encodeRenderText(result, 'content', result.content) + '|'
    }
    return signature
  }

  private getTimelineBlocks(listId: string): TimelineBlock[] {
    const ordered = listId === TIMELINE_BLOCK_LIST_ORDERED
    const signature = this.timelineStructureSignature
    if (signature === (ordered ? this.cachedOrderedBlockSignature : this.cachedPreContentBlockSignature)) {
      return ordered ? this.cachedOrderedBlocks : this.cachedPreContentBlocks
    }

    const blocks = ordered ? this.buildOrderedTimelineBlocks() : this.buildPreContentBlocks()
    const barIndex = new Map<string, TimelineBar>()
    const blockIndex = new Map<string, TimelineBlock>()
    for (let i = 0; i < blocks.length; i++) {
      blockIndex.set(blocks[i].key, blocks[i])
      const bars = blocks[i].bars
      for (let j = 0; j < bars.length; j++) {
        const bar = bars[j]
        barIndex.set(bar.key, bar)
        if (bar.kind === TimelineBarKind.ASK_USER) {
          blocks[i].hasPendingQuestion = blocks[i].hasPendingQuestion ||
            !this.areAllAskUserCallsAnswered(bar.askUserCalls)
        } else if (bar.kind === TimelineBarKind.TOOL) {
          blocks[i].hasExecutingTools = blocks[i].hasExecutingTools || bar.toolGroup.anyExecuting
          for (let k = 0; k < bar.toolGroup.entries.length; k++) {
            const entry = bar.toolGroup.entries[k]
            if (entry.toolResult === null) {
              blocks[i].executingToolCallIds.push(entry.toolCall.id)
              const toolLookupId = entry.toolCall.functionName.trim() !== ''
                ? entry.toolCall.functionName
                : entry.toolCall.toolId
              const mapped = resolveExecutingStatusForToolId(toolLookupId)
              if (blocks[i].activeToolStatus === '') {
                blocks[i].activeToolStatus = mapped
              } else if (blocks[i].activeToolStatus !== mapped) {
                blocks[i].activeToolStatus = AgentStatusKey.RUNNING
              }
            }
          }
        } else if (bar.kind === TimelineBarKind.REASONING) {
          blocks[i].lastReasoningSegmentId = bar.segment.id
        } else if (bar.kind === TimelineBarKind.LEGACY_REASONING) {
          blocks[i].hasLegacyReasoning = true
        } else if (bar.kind === TimelineBarKind.SEARCH) {
          blocks[i].hasSearch = true
        }
      }
    }

    if (ordered) {
      this.cachedOrderedBlocks = blocks
      this.cachedOrderedBlockIndex = blockIndex
      this.cachedOrderedBarIndex = barIndex
      this.cachedOrderedBlockSignature = signature
    } else {
      this.cachedPreContentBlocks = blocks
      this.cachedPreContentBlockIndex = blockIndex
      this.cachedPreContentBarIndex = barIndex
      this.cachedPreContentBlockSignature = signature
    }
    return blocks
  }

  // 块本身的 key 只认位置，块内条目要靠这里重新取一次，流式追加才只重建新增的那条
  private getCurrentTimelineBlock(block: TimelineBlock): TimelineBlock | undefined {
    const ordered = block.listId === TIMELINE_BLOCK_LIST_ORDERED
    this.getTimelineBlocks(block.listId)
    const index = ordered ? this.cachedOrderedBlockIndex : this.cachedPreContentBlockIndex
    return index.get(block.key)
  }

  private getTimelineBarsForBlock(block: TimelineBlock): TimelineBar[] {
    return this.getCurrentTimelineBlock(block)?.bars ?? []
  }

  private shouldMergeTimelineBarGroup(block: TimelineBlock): boolean {
    // 必须取缓存中的最新条目，才能在流式输出从两条增加到三条时立即合并。
    return this.getTimelineBarsForBlock(block).length >= 3
  }

  private isTimelineBarGroupExpanded(block: TimelineBlock): boolean {
    return this.expandedTimelineBlockKeys.includes(block.key)
  }

  private suppressTimelineBarIntroAnimations(bars: TimelineBar[], includeToolsAndQuestions: boolean = false): void {
    for (let i = 0; i < bars.length; i++) {
      const bar = bars[i]
      if (bar.kind === TimelineBarKind.WORKSPACE_CHANGES || bar.kind === TimelineBarKind.SEARCH) {
        this.suppressedTimelineBarIntroKeys.add(bar.contentKey)
      } else if (includeToolsAndQuestions &&
        (bar.kind === TimelineBarKind.TOOL || bar.kind === TimelineBarKind.ASK_USER)) {
        this.suppressedTimelineBarIntroKeys.add(bar.contentKey)
      }
    }
  }

  private seedInitialSuppressedTimelineBarIntroKeys(): void {
    if (!this.message.hasToolCalls() && !this.message.hasSearchReferences()) {
      return
    }
    const listId = getAppUiState().chatOrderedResponseHistory
      ? TIMELINE_BLOCK_LIST_ORDERED
      : TIMELINE_BLOCK_LIST_PRE_CONTENT
    const blocks = this.getTimelineBlocks(listId)
    for (let i = 0; i < blocks.length; i++) {
      if (blocks[i].kind === TimelineBlockKind.BARS) {
        this.suppressTimelineBarIntroAnimations(blocks[i].bars, true)
      }
    }
  }

  private toggleTimelineBarGroup(block: TimelineBlock): void {
    const shouldExpand = !this.isTimelineBarGroupExpanded(block)
    const bars = this.getTimelineBarsForBlock(block)
    if (shouldExpand) {
      const isLiveActiveGroup = this.message.isGenerating && this.isTimelineBarGroupActive(block)
      // 展开已结束的执行过程组时不重播任何条目；展开正在执行的组时，避免重播已完成的文件变更/搜索，
      // 但允许组内首次可见的工具图标（如齿轮、叉号、黄色感叹号、PlanMode）至少播放一次完整动画。
      this.suppressTimelineBarIntroAnimations(bars, !isLiveActiveGroup)
    } else {
      // 收起时将当前已展示过的条目加入抑制集，防止再次展开时重复播放。
      this.suppressTimelineBarIntroAnimations(bars, true)
    }
    this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
      this.expandedTimelineBlockKeys = shouldExpand
        ? appendUniqueId(this.expandedTimelineBlockKeys, block.key)
        : removeId(this.expandedTimelineBlockKeys, block.key)
    })
  }

  private resolveTimelineBarGroupStatus(block: TimelineBlock): AgentStatusKey {
    const current = this.getCurrentTimelineBlock(block)
    if (current === undefined) {
      return AgentStatusKey.ACTIVITY
    }
    const pendingApprovalId = getAppUiState().pendingToolApprovalCallId
    if (pendingApprovalId !== '' && current.executingToolCallIds.includes(pendingApprovalId)) {
      return AgentStatusKey.APPROVAL
    }
    if (current.hasPendingQuestion) {
      return AgentStatusKey.AWAITING
    }
    if (current.hasExecutingTools) {
      if (!this.message.isGenerating) {
        return AgentStatusKey.STOPPED
      }
      return current.activeToolStatus !== ''
        ? (current.activeToolStatus as AgentStatusKey)
        : AgentStatusKey.RUNNING
    }
    if (this.message.isGenerating && (current.hasLegacyReasoning ||
      (current.lastReasoningSegmentId !== '' && current.lastReasoningSegmentId === this.activeTimelineSegmentId))) {
      return AgentStatusKey.THINKING
    }
    if (current.hasSearch && this.message.isSearching) {
      return AgentStatusKey.SEARCHING
    }
    return AgentStatusKey.ACTIVITY
  }

  private getTimelineBarGroupDetailText(block: TimelineBlock): string {
    const current = this.getCurrentTimelineBlock(block)
    if (current === undefined) {
      return ''
    }
    return pickLocalizedText(`· ${current.bars.length} 项`, `· ${current.bars.length} items`)
  }

  private getTimelineBarGroupTitle(block: TimelineBlock): string {
    const current = this.getCurrentTimelineBlock(block)
    if (current === undefined) {
      return ''
    }
    const status = this.resolveTimelineBarGroupStatus(block)
    return resolveAgentStatusLabel(status) +
      pickLocalizedText(` · ${current.bars.length} 项`, ` · ${current.bars.length} items`)
  }

  private isLatestTimelineBlock(block: TimelineBlock): boolean {
    const blocks = this.getTimelineBlocks(block.listId)
    return blocks.length > 0 && blocks[blocks.length - 1].key === block.key
  }

  private isTimelineBarGroupActive(block: TimelineBlock): boolean {
    const status = this.resolveTimelineBarGroupStatus(block)
    if (status === AgentStatusKey.ACTIVITY) {
      return this.message.isGenerating && this.isLatestTimelineBlock(block)
    }
    if (isAgentStatusWaiting(status) ||
      status === AgentStatusKey.DONE ||
      status === AgentStatusKey.ISSUES ||
      status === AgentStatusKey.FAILED ||
      status === AgentStatusKey.DECLINED ||
      status === AgentStatusKey.STOPPED) {
      return false
    }
    return true
  }

  private shouldAnimateTimelineBarGroupIcon(block: TimelineBlock): boolean {
    const status = this.resolveTimelineBarGroupStatus(block)
    return this.isTimelineBarGroupActive(block) || isAgentStatusWaiting(status)
  }

  private getTimelineBarGroupAccentColor(block: TimelineBlock): ResourceColor {
    if (this.isManuscriptMode) {
      return this.themePrimary
    }
    const status = this.resolveTimelineBarGroupStatus(block)
    const familyHex = resolveAgentStatusAccentHex(status, this.isDarkMode)
    return familyHex !== '' ? familyHex : this.themePrimary
  }

  // 同一工具在不同段里可能凑出完全相同的分组 key，按段落作用域加前缀避免块内撞键
  private appendToolCallBlocks(blocks: TimelineBlock[], toolCallIds: string[], keyScope: string): void {
    const groups = this.getToolCallRenderGroups(toolCallIds)
    for (let i = 0; i < groups.length; i++) {
      const group = groups[i]
      const identity = keyScope + '_' + group.key
      const signature = this.buildToolCallRenderGroupKey(group, i)
      if (group.isAskUser) {
        appendTimelineBar(blocks, TimelineBar.askUser(group.askUserCalls, identity, signature))
        continue
      }
      appendTimelineBar(blocks, TimelineBar.tool(group, identity, signature))
    }
    this.appendWorkspaceChangesBar(blocks, toolCallIds, keyScope)
  }

  private appendWorkspaceChangesBar(blocks: TimelineBlock[], toolCallIds: string[], keyScope: string): void {
    const workspaceChanges = this.getWorkspaceChangesPayload(toolCallIds, keyScope)
    if (workspaceChanges !== null) {
      const sig = `${workspaceChanges.changes.length}_${workspaceChanges.totalAddedLines}_${workspaceChanges.totalRemovedLines}`
      appendTimelineBar(blocks, TimelineBar.workspaceChanges(workspaceChanges, 'ws_changes_' + keyScope, sig))
    }
  }

  @Computed
  private get turnWorkspaceChangesSummary(): MessageWorkspaceChangesPayload | null {
    if (this.message.isGenerating || this.message.toolCalls.length === 0) {
      return null
    }
    return this.getWorkspaceChangesPayload([], `${this.message.id}_turn_summary`)
  }

  private getWorkspaceChangesPayload(toolCallIds: string[], keyScope: string): MessageWorkspaceChangesPayload | null {
    const calls = this.timelineToolIndex.getCalls(toolCallIds)
    const resultContents: string[] = []
    for (let i = 0; i < calls.length; i++) {
      const normalized = this.normalizeToolFunctionName(calls[i].functionName)
      if (normalized !== PYTHON_SANDBOX_TOOL_ID && normalized !== 'workspace_terminal') {
        continue
      }
      const res = this.findToolResultForCall(calls[i].id)
      if (res !== null && res.content.trim() !== '') {
        resultContents.push(res.content)
      }
    }
    if (resultContents.length === 0) {
      return null
    }
    return extractWorkspaceChangesFromToolResults(keyScope, resultContents)
  }

  private appendChartAndMapBlocks(blocks: TimelineBlock[], toolCallIds: string[]): void {
    const charts = this.getVChartPayloads(toolCallIds)
    for (let i = 0; i < charts.length; i++) {
      const chartBlock = new TimelineBlock(TimelineBlockKind.VCHART, charts[i].id)
      chartBlock.vchart = charts[i]
      blocks.push(chartBlock)
    }
    const maps = this.getMapPayloads(toolCallIds)
    for (let i = 0; i < maps.length; i++) {
      const mapBlock = new TimelineBlock(TimelineBlockKind.MAP, maps[i].id)
      mapBlock.map = maps[i]
      blocks.push(mapBlock)
    }
  }

  // 搜索条的入参同样来自本次重算，引用条数 / 引擎 / 关键词变化时才需要重建
  private buildSearchBarSignature(): string {
    return this.message.searchReferences.length.toString() + '_' +
      this.message.searchEngine + '_' + this.message.searchQuery
  }

  private buildOrderedTimelineBlocks(): TimelineBlock[] {
    const blocks: TimelineBlock[] = []
    const segments = this.orderedResponseSegments
    for (let i = 0; i < segments.length; i++) {
      const segment = segments[i]
      if (segment.type === AssistantResponseSegmentType.REASONING) {
        if (segment.content.trim().length > 0) {
          appendTimelineBar(blocks, TimelineBar.reasoning(segment))
        }
      } else if (segment.type === AssistantResponseSegmentType.TOOL_CALLS) {
        this.appendToolCallBlocks(blocks, segment.toolCallIds, segment.id)
        if (this.shouldShowTimelineSearchReferences(segment)) {
          appendTimelineBar(blocks,
            TimelineBar.search('search_' + segment.id, this.buildSearchBarSignature()))
        }
        this.appendChartAndMapBlocks(blocks, segment.toolCallIds)
      } else if (segment.type === AssistantResponseSegmentType.CONTEXT_COMPACTION) {
        blocks.push(new TimelineBlock(TimelineBlockKind.COMPACTION, segment.content))
      } else if (segment.type === AssistantResponseSegmentType.USER_GUIDANCE) {
        if (segment.content.trim().length > 0 || segment.replyAnnotations.length > 0 || segment.attachments.length > 0) {
          const guidanceBlock = new TimelineBlock(TimelineBlockKind.GUIDANCE, segment.id)
          guidanceBlock.segment = segment
          blocks.push(guidanceBlock)
        }
      } else if (segment.type === AssistantResponseSegmentType.CONTENT) {
        if (segment.content.trim().length > 0) {
          const contentBlock = new TimelineBlock(TimelineBlockKind.CONTENT, segment.id)
          contentBlock.segment = segment
          blocks.push(contentBlock)
        }
      }
    }
    return finalizeTimelineBlocks(blocks, TIMELINE_BLOCK_LIST_ORDERED)
  }

  // 正文之前的展示块。关闭"按生成顺序展示"时这里承载全部工具/搜索/思考展示，
  // 打开时只剩附件，其余交给有序时间线。
  private buildPreContentBlocks(): TimelineBlock[] {
    const blocks: TimelineBlock[] = []
    const orderedHistory = getAppUiState().chatOrderedResponseHistory
    if (!orderedHistory) {
      if (this.message.hasToolCalls()) {
        this.appendToolCallBlocks(blocks, [], this.message.id)
      }
      this.appendChartAndMapBlocks(blocks, [])
      if (this.message.hasSearchReferences()) {
        appendTimelineBar(blocks,
          TimelineBar.search('search_' + this.message.id, this.buildSearchBarSignature()))
      }
    }
    if (this.hasRenderableAttachments(this.message.attachments)) {
      blocks.push(new TimelineBlock(TimelineBlockKind.ATTACHMENTS, 'attachments'))
    }
    if (!orderedHistory) {
      if (this.message.contextCompactionState !== ContextCompactionUiState.NONE) {
        blocks.push(new TimelineBlock(TimelineBlockKind.COMPACTION, this.message.contextCompactionState))
      }
      const guidanceSegments = this.getUserGuidanceSegments()
      for (let i = 0; i < guidanceSegments.length; i++) {
        const guidanceBlock = new TimelineBlock(TimelineBlockKind.GUIDANCE, guidanceSegments[i].id)
        guidanceBlock.segment = guidanceSegments[i]
        blocks.push(guidanceBlock)
      }
      if (this.message.hasReasoningContent()) {
        appendTimelineBar(blocks, TimelineBar.legacyReasoning(this.message.id))
      }
    }
    return finalizeTimelineBlocks(blocks, TIMELINE_BLOCK_LIST_PRE_CONTENT)
  }

  // 条目外壳按身份保留，内容按签名重建：结果回来时卡片会刷新，但不会重播增删动效
  private getTimelineBarRenderStates(bar: TimelineBar): TimelineBar[] {
    const ordered = bar.listId === TIMELINE_BLOCK_LIST_ORDERED
    this.getTimelineBlocks(bar.listId)
    const index = ordered ? this.cachedOrderedBarIndex : this.cachedPreContentBarIndex
    const found = index.get(bar.key)
    return found === undefined ? [] : [found]
  }

  private getTimelineDividerColor(): string {
    return this.themePrimaryLight
  }

  @Builder
  private TimelineSegmentMarkdown(segment: AssistantResponseSegment, compact: boolean = false) {
    ChatMarkdownRenderer({
      useRichBlockMaterial: !this.isManuscriptMode,
      allowAnnotations: !compact && this.canAnnotateReply,
      onAnnotateSelection: this.onAnnotateSelection,
      content: this.resolveMessageImageSources(segment.content),
      isInputEnded: !this.isActiveTimelineSegment(segment),
      incrementalAnalysis: this.isActiveTimelineSegment(segment),
      chatFontSize: this.chatFontSize,
      compact: compact,
      latexFontSize: this.chatFontSize,
      textColorOverride: compact ? getAppUiState().themeTextSecondary : '',
      titleColorOverride: compact ? getAppUiState().themeTextSecondary : '',
      textTypeface: compact ? 'HarmonyOS Sans' : this.chatBubbleTypeface,
      themeRenderKey: this.themeRenderKey,
      onOpenLink: (title: string, url: string): void => {
        this.openWebSheetForLink(title, url)
      },
      onImageClick: this.onImageClick,
      onCopyText: (text: string): void => {
        this.copyToClipboard(text)
      },
      onCopyCode: (code: string): void => {
        this.copyToClipboard(code)
      },
      onCodeFullScreen: (code: string, _codeType: string): void => {
        this.copyToClipboard(code)
      }
    })
      .constraintSize({ maxWidth: '100%' })
      .backgroundColor(Color.Transparent)
  }

  // 思考条正文与外层材质共用同一次展开动画。
  @Builder
  private TimelineReasoningBarBody(segment: AssistantResponseSegment) {
    Column() {
      Row() {
        ThinkingStatusIndicator({
          isActive: this.message.isStreamingReasoning() && this.isActiveTimelineSegment(segment),
          showReasoningMotion: true,
          statusKey: AgentStatusKey.THINKING,
          label: this.hideThinking && !(this.message.isStreamingReasoning() && this.isActiveTimelineSegment(segment))
            ? $r('app.string.reasoning_finished')
            : undefined
        })

        Blank().layoutWeight(1)

        if (!this.hideThinking) {
          Row() {
            Text(this.isTimelineReasoningExpanded(segment) ?
              $r('app.string.common_collapse') : $r('app.string.common_details'))
              .fontSize(11)
              .fontColor(this.isManuscriptMode ? this.themePrimary : $r('app.color.text_tertiary'))

            SymbolGlyph($r('sys.symbol.chevron_down'))
              .fontSize(12)
              .fontColor([this.isManuscriptMode ? this.themePrimary : $r('app.color.text_tertiary')])
              .rotate({ angle: this.isTimelineReasoningExpanded(segment) ? 180 : 0 })
              .animation(getTimelineBarExpandAnimation())
              .margin({ left: 2 })
          }
        }
      }
      .width('100%')
      .height(this.isManuscriptMode ? MANUSCRIPT_COMPACT_BAR_HEIGHT : 36)
      .padding({ left: this.isManuscriptMode ? 0 : 10, right: this.isManuscriptMode ? 0 : 10 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.toggleTimelineReasoning(segment)
      })

      if (!this.hideThinking && this.isTimelineReasoningExpanded(segment) && segment.content.trim().length > 0) {
        Column() {
          this.TimelineSegmentMarkdown(segment, true)
        }
        .width('100%')
        .padding({ left: this.isManuscriptMode ? 0 : 10, right: this.isManuscriptMode ? 0 : 10, bottom: 8 })
        .transition(buildTimelineBarExpandTransition())
      }
    }
    .width('100%')
    .backgroundColor(Color.Transparent)
  }


  // 合并后的单栏入口，展开后保留各条记录原有的详情与操作。
  @Builder
  private TimelineBarGroupHeader(block: TimelineBlock) {
    Row() {
      ThinkingStatusIndicator({
        isActive: this.isTimelineBarGroupActive(block),
        animateIcon: this.shouldAnimateTimelineBarGroupIcon(block),
        playOutcomeAnimation: this.hasObservedGenerating && !this.message.isGenerating,
        playOnceOnAppear: this.hasObservedGenerating,
        statusKey: this.resolveTimelineBarGroupStatus(block),
        label: resolveAgentStatusLabel(this.resolveTimelineBarGroupStatus(block)),
        detailText: this.getTimelineBarGroupDetailText(block),
        inactiveColor: $r('app.color.text_secondary'),
        fullWidth: true
      })
        .layoutWeight(1)
        .margin({ right: 8 })

      Row() {
        Text(this.isTimelineBarGroupExpanded(block) ?
          $r('app.string.common_collapse') : $r('app.string.common_details'))
          .fontSize(11)
          .fontColor(this.isTimelineBarGroupActive(block)
            ? this.getTimelineBarGroupAccentColor(block) : $r('app.color.text_tertiary'))

        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(12)
          .fontColor([this.isTimelineBarGroupActive(block)
            ? this.getTimelineBarGroupAccentColor(block) : $r('app.color.text_tertiary')])
          .rotate({ angle: this.isTimelineBarGroupExpanded(block) ? 180 : 0 })
          .animation(getTimelineBarExpandAnimation())
          .margin({ left: 2 })
      }
    }
    .width('100%')
    .height(this.isManuscriptMode ? MANUSCRIPT_COMPACT_BAR_HEIGHT : 36)
    .padding({ left: this.isManuscriptMode ? 0 : 10, right: this.isManuscriptMode ? 0 : 10 })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(this.getTimelineBarGroupTitle(block))
    .accessibilityDescription(this.isTimelineBarGroupExpanded(block) ?
      pickLocalizedText('收起全部记录', 'Collapse all records') : pickLocalizedText('展开全部记录', 'Expand all records'))
    .onClick(() => {
      this.toggleTimelineBarGroup(block)
    })
  }

  private shouldPlayTimelineBarIntroAnimation(_block: TimelineBlock, bar: TimelineBar): boolean {
    if (!this.hasObservedGenerating) {
      return false
    }
    if (this.suppressedTimelineBarIntroKeys.has(bar.contentKey)) {
      return false
    }
    return true
  }

  // 一个条目块：三条及以上默认合并为单栏，一到两条直接展示。
  @Builder
  private TimelineBarGroupContent(block: TimelineBlock) {
    Column() {
      if (this.shouldMergeTimelineBarGroup(block)) {
        this.TimelineBarGroupHeader(block)
      }
      if (!this.shouldMergeTimelineBarGroup(block) || this.isTimelineBarGroupExpanded(block)) {
        Column() {
          if (this.shouldMergeTimelineBarGroup(block)) {
            this.TimelineBarSeparator()
          }
          ForEach(this.getTimelineBarsForBlock(block), (bar: TimelineBar) => {
            Column() {
              if (!bar.isFirst) {
                this.TimelineBarSeparator()
              }
              ForEach(this.getTimelineBarRenderStates(bar), (state: TimelineBar) => {
                this.TimelineBarBody(state, this.shouldPlayTimelineBarIntroAnimation(block, state))
              }, (state: TimelineBar) => state.contentKey)
            }
            .width('100%')
            .transition(buildTimelineBarTransition())
          }, (bar: TimelineBar) => bar.key)
        }
        .width('100%')
        .transition(buildTimelineBarExpandTransition())
      }
    }
    .width('100%')
    .borderRadius(this.isManuscriptMode ? 0 : TIMELINE_BAR_GROUP_RADIUS)
    .border({
      width: !this.isManuscriptMode || this.getTimelineBarsForBlock(block).some((bar: TimelineBar) =>
        bar.kind === TimelineBarKind.REASONING || bar.kind === TimelineBarKind.LEGACY_REASONING)
        ? 0
        : { top: 1, bottom: 1 },
      color: getAppUiState().themeDivider
    })
  }

  @Builder
  private TimelineBarGroupBlock(block: TimelineBlock) {
    ChatRichContentSurface({
      cornerRadius: TIMELINE_BAR_GROUP_RADIUS,
      content: (): void => { this.TimelineBarGroupContent(block) }
    })
      .margin({ bottom: 8 })
      .transition(buildTimelineBlockTransition())
  }

  // 块内分割线：普通模式两侧内缩对齐条目内容，手稿模式沿用整幅线条语言
  @Builder
  private TimelineBarSeparator() {
    Row() {
      Row()
        .layoutWeight(1)
        .height(this.isManuscriptMode ? 1 : 0.5)
        .backgroundColor(this.isManuscriptMode ? getAppUiState().themeDivider : this.getTimelineDividerColor())
    }
    .width('100%')
    .padding({
      left: this.isManuscriptMode ? 0 : 10,
      right: this.isManuscriptMode ? 0 : 10
    })
  }

  @Builder
  private TimelineBarBody(bar: TimelineBar, allowIntroAnimation: boolean) {
    if (bar.kind === TimelineBarKind.REASONING) {
      this.TimelineReasoningBarBody(bar.segment)
    } else if (bar.kind === TimelineBarKind.LEGACY_REASONING) {
      this.ReasoningSection()
    } else if (bar.kind === TimelineBarKind.ASK_USER) {
      AskUserCard({
        toolCall: bar.askUserCalls.length > 0 ? bar.askUserCalls[0] : new ToolCall(),
        toolCalls: bar.askUserCalls,
        isAnswered: this.areAllAskUserCallsAnswered(bar.askUserCalls),
        compactMode: true,
        embedded: true,
        playIntroAnimation: allowIntroAnimation,
        resultContents: this.getAskUserResultContents(bar.askUserCalls),
        onAnswer: (toolCallId: string, answerJson: string): void => {
          this.onAskUserAnswer(toolCallId, answerJson)
        },
        onRequestAnswer: (toolCallId: string): void => {
          this.onAskUserOpen(toolCallId)
        }
      })
    } else if (bar.kind === TimelineBarKind.WORKSPACE_CHANGES) {
      WorkspaceFileDiffCard({
        payload: bar.workspaceChanges,
        embedded: true,
        playIntroAnimation: allowIntroAnimation,
        onOpenWorkspaceFile: (path: string): void => {
          this.onOpenWorkspace(path, 'files')
        },
        onOpenWorkspace: (): void => {
          this.onOpenWorkspace('', 'files')
        }
      })
    } else if (bar.kind === TimelineBarKind.SEARCH) {
      SearchReferenceCard({
        query: this.extractSearchQuery(),
        searchEngine: this.message.searchEngine || 'Web',
        references: this.message.searchReferences,
        embedded: true,
        playIntroAnimation: allowIntroAnimation
      })
    } else {
      ToolCallCard({
        entries: bar.toolGroup.entries,
        isExecuting: bar.toolGroup.anyExecuting,
        embedded: true,
        playIntroAnimation: allowIntroAnimation,
        onSubAgentPreview: (): void => {
          this.showSubAgentPreviewSheet = true
        },
        onWorkspaceTerminalOpen: (): void => {
          this.onOpenWorkspace('', 'terminal')
        }
      })
    }
  }

  // 一条展示块列表。BARS 之外的富卡片各自独立成块，保持原有间距与刷新方式。
  @Builder
  private TimelineBlocks(listId: string) {
    ForEach(this.getTimelineBlocks(listId), (block: TimelineBlock) => {
      if (block.kind === TimelineBlockKind.BARS) {
        this.TimelineBarGroupBlock(block)
      } else if (block.kind === TimelineBlockKind.WORKSPACE_CHANGES) {
        WorkspaceFileDiffCard({
          payload: block.workspaceChanges,
          playIntroAnimation: this.hasObservedGenerating && this.message.isGenerating,
          onOpenWorkspaceFile: (path: string): void => {
            this.onOpenWorkspace(path, 'files')
          },
          onOpenWorkspace: (): void => {
            this.onOpenWorkspace('', 'files')
          }
        })
      } else if (block.kind === TimelineBlockKind.VCHART) {
        VChartCard({
          specJson: block.vchart.specJson,
          summary: block.vchart.summary,
          chartType: block.vchart.chartType
        })
          .margin({ bottom: 6 })
      } else if (block.kind === TimelineBlockKind.MAP) {
        MapResultCard({
          toolResultContent: block.map.resultContent,
          onOpenMap: (visualizationJson: string): void => {
            this.onOpenMap(visualizationJson)
          }
        })
          .margin({ bottom: 6 })
      } else if (block.kind === TimelineBlockKind.ATTACHMENTS) {
        this.AssistantAttachments()
      } else if (block.kind === TimelineBlockKind.COMPACTION) {
        this.ContextCompactionStatusBar(block.contentKey)
      } else if (block.kind === TimelineBlockKind.GUIDANCE) {
        this.UserGuidanceSection(block.segment)
      } else if (block.kind === TimelineBlockKind.CONTENT) {
        this.TimelineContentSection(block.segment)
      }
    }, (block: TimelineBlock) => block.key)
  }

  @Builder
  private TimelineContentSection(segment: AssistantResponseSegment) {
    Column() {
      if (!this.isActiveTimelineSegment(segment) && this.hasHtmlBlocks(segment.content)) {
        ForEach(this.splitContentToSegments(segment.content), (contentSegment: ContentSegment) => {
          if (contentSegment.isHtml) {
            HtmlPreviewCard({
              htmlCode: contentSegment.renderContent,
              onCopyCode: (code: string): void => {
                this.copyToClipboard(code)
              }
            })
          } else {
            this.StaticMarkdown(contentSegment.renderContent)
          }
        }, (contentSegment: ContentSegment, index: number) => `${segment.id}_${index}`)
      } else {
        this.TimelineSegmentMarkdown(segment)
      }
    }
    .width('100%')
    .margin({ bottom: 8 })
  }

  @Builder
  private OrderedResponseTimeline() {
    Column() {
      this.TimelineBlocks(TIMELINE_BLOCK_LIST_ORDERED)
    }
    .width('100%')
  }

  @Builder
  AssistantMessage() {
    Row() {
      // 多选选中竖条
      if (this.isMultiSelectMode && this.isSelected) {
        Column()
          .width(3)
          .borderRadius(1.5)
          .backgroundColor(this.themePrimary)
          .alignSelf(ItemAlign.Stretch)
          .margin({ right: 4 })
      }

      Column() {
        Column({ space: this.isManuscriptMode ? 5 : 4 }) {
          if (this.showHeader) {
            ReplyStatisticsHeader({
              message: this.message,
              foreground: this.isManuscriptMode ? this.manuscriptAccentDeep : $r('app.color.text_secondary')
            })
          }

          Column() {
            // ========== 工具 / 图表 / 地图 / 搜索 / 附件 / 思考展示块 ==========
            // 相邻的工具结果条、思考条、搜索结果条会并进同一个块，块内用分割线相隔
            this.TimelineBlocks(TIMELINE_BLOCK_LIST_PRE_CONTENT)

            // ========== 加载状态或主要内容区域 ==========
            if (getAppUiState().chatOrderedResponseHistory) {
              if (this.orderedResponseSegments.length > 0) {
                this.OrderedResponseTimeline()
              }
            } else {
              if (this.composeAssistantMarkdownContent(this.message.content).length === 0 &&
                  this.message.reasoningContent.length === 0 &&
                  (this.message.isGenerating || this.message.isSearching)) {
                // 等待模型首字或工具结果返回
              } else {
                if (this.hasHtmlSegments()) {
                  ForEach(this.getContentSegments(),
                    (segment: ContentSegment, index: number) => {
                      if (segment.isHtml) {
                        HtmlPreviewCard({
                          htmlCode: segment.renderContent,
                          onCopyCode: (code: string) => {
                            this.copyToClipboard(code)
                          }
                        })
                      } else {
                        this.StaticMarkdown(segment.renderContent)
                      }
                    },
                    (segment: ContentSegment, index: number) => {
                      return 'segment_' + this.message.id + '_' + index.toString()
                    }
                  )
                } else {
                  Column() {
                    this.MessageContentMarkdown()
                  }
                    .width('100%')
                    .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
                }
              }
            }

            if (this.turnWorkspaceChangesSummary !== null) {
              WorkspaceTurnSummaryCard({
                payload: this.turnWorkspaceChangesSummary,
                playIntroAnimation: this.hasObservedGenerating,
                onOpenWorkspaceFile: (path: string): void => {
                  this.onOpenWorkspace(path, 'files')
                },
                onOpenWorkspace: (): void => {
                  this.onOpenWorkspace('', 'files')
                }
              })
            }
          }
          .width('100%')
          .bindSheet($$this.showSubAgentPreviewSheet, this.SubAgentPreviewSheet(), withAdaptiveSheetOptions({
            height: '75%',
            detents: ['75%', '100%'],
            dragBar: false,
            showClose: false,
            backgroundColor: Color.Transparent,
            systemMaterial: createAppImmersiveMaterial({
              materialColor: Color.Transparent
            })
          }, AdaptiveBindSheetSize.WIDE))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(this.isManuscriptMode ? { left: 34, right: 34 } : 0)

        ForEach(this.themeProposals, (proposal: ChatThemeProposal) => {
          AiThemePreview({ palette: proposal.palette })
        }, (proposal: ChatThemeProposal): string => proposal.callId)

        if (this.shouldShowAssistantToolbar()) {
          Row({ space: this.isManuscriptMode ? 0 : 2 }) {
            this.AssistantActionToolbarContent()
          }
          .width('100%')
          .height(this.getMessageToolbarHeight())
          .alignItems(VerticalAlign.Center)
          .justifyContent(this.isManuscriptMode ? FlexAlign.End : FlexAlign.Start)
          .margin({ top: this.isManuscriptMode ? 6 : 2 })
          .padding(this.isManuscriptMode ? { left: 34, right: 34 } : 0)
        }
      }
      .enabled(!this.isMultiSelectMode)
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .onTouch((event: TouchEvent) => {
      this.handleMultiSelectTouch(event)
    })
  }

  @Builder
  private SegmentAttachments(segment: AssistantResponseSegment) {
    Column() {
      if (this.getSegmentImageEntries(segment).length === 1) {
        this.CompactSingleImage(
          this.getSegmentImageEntries(segment)[0].attachment,
          this.getSegmentImageEntries(segment)[0].originalIndex,
          segment.content.trim().length > 0 ? 6 : 0
        )
      } else if (this.getSegmentImageEntries(segment).length > 1) {
        Column({ space: this.compactImageGap }) {
          ForEach(this.getSegmentImageGridRows(this.getSegmentImageEntries(segment).length), (rowIndex: number) => {
            Row({ space: this.compactImageGap }) {
              this.CompactGridImage(
                this.getSegmentImageEntries(segment)[rowIndex * 2].attachment,
                this.getSegmentImageEntries(segment)[rowIndex * 2].originalIndex
              )

              if (rowIndex * 2 + 1 < this.getSegmentImageEntries(segment).length) {
                this.CompactGridImage(
                  this.getSegmentImageEntries(segment)[rowIndex * 2 + 1].attachment,
                  this.getSegmentImageEntries(segment)[rowIndex * 2 + 1].originalIndex
                )
              } else {
                Blank()
                  .layoutWeight(1)
              }
            }
            .width(this.compactImageContainerWidth)
          }, (rowIndex: number) => `${segment.id}_img_${rowIndex}`)
        }
        .margin({ bottom: segment.content.trim().length > 0 ? 6 : 0 })
      }

      ForEach(this.getFileAttachments(segment.attachments), (attachment: MessageAttachment, index: number) => {
        Row() {
          FileIcon({ fileName: attachment.name, mimeType: attachment.mimeType, iconSize: 18 })

          Text(attachment.name)
            .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : 'HarmonyOS Sans')
            .fontSize(12)
            .fontColor(this.userSurfacePrimaryTextColor)
            .margin({ left: 6 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .alignSelf(ItemAlign.Stretch)
        .padding(8)
        .backgroundColor(this.userAttachmentChipBgColor)
        .border({
          width: this.isManuscriptMode ? 0.5 : 0,
          color: this.isManuscriptMode ? withColorAlpha(this.manuscriptAccentDeep, '4D') : Color.Transparent
        })
        .borderRadius(8)
        .margin({ bottom: segment.content.trim().length > 0 ? 6 : 0 })
        .onClick(() => {
          if (this.isPdfAttachment(attachment)) {
            this.onFileAttachmentClick(attachment)
          }
        })
      }, (attachment: MessageAttachment, index: number) => attachment.id || attachment.filePath || index.toString())
    }
    .alignSelf(ItemAlign.Stretch)
    .alignItems(HorizontalAlign.End)
  }

  @Builder
  private UserGuidanceContent(segment: AssistantResponseSegment) {
    if (segment.replyAnnotations.length > 0) {
      this.AnnotationCount(segment.replyAnnotations)
    }
    if (segment.attachments.length > 0) {
      if (this.isManuscriptMode) {
        Row() {
          this.SegmentAttachments(segment)
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
      } else {
        this.SegmentAttachments(segment)
      }
    }
    this.UserMessageText(segment)
  }

  @Builder
  UserGuidanceSection(segment: AssistantResponseSegment) {
    Row() {
      if (this.isManuscriptMode) {
        Column({ space: 5 }) {
          this.ManuscriptUserLabel()
          this.UserGuidanceContent(segment)
        }
        .width('100%')
        .alignItems(HorizontalAlign.End)
      } else {
        UserMessageSurface({ hasAttachments: segment.attachments.length > 0 }) {
          this.UserGuidanceContent(segment)
        }
      }
    }
    .width('100%')
    .justifyContent(FlexAlign.End)
    .margin({ bottom: 8 })
    .transition(TransitionEffect.OPACITY.animation({ duration: 160 }))
  }

  @Builder
  private ContextCompactionStatusBarBody(state: string) {
    Row({ space: this.isManuscriptMode ? 6 : 8 }) {
      if (state === ContextCompactionUiState.COMPACTING) {
        ThinkingStatusIndicator({
          isActive: true,
          statusKey: AgentStatusKey.COMPACTING,
          label: pickLocalizedText('正在压缩上下文', 'Compacting context')
        })
      } else {
        AgentStatusIcon({
          status: AgentStatusKey.DONE,
          animated: false,
          playOutcomeAnimation: this.hasObservedGenerating,
          iconSize: 16
        })

        Text(pickLocalizedText('已经压缩上下文', 'Context compacted'))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.isManuscriptMode ? this.manuscriptAccentDeep : $r('app.color.text_secondary'))
          .maxLines(1)
      }

      Blank()
    }
    .width('100%')
    .height(this.isManuscriptMode ? MANUSCRIPT_COMPACT_BAR_HEIGHT : 36)
    .padding({ left: this.isManuscriptMode ? 0 : 10, right: this.isManuscriptMode ? 0 : 10 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(Color.Transparent)
    .border({
      width: this.isManuscriptMode ? { top: 1, bottom: 1 } : 0,
      color: getAppUiState().themeDivider
    })
  }

  @Builder
  ContextCompactionStatusBar(state: string) {
    if (this.isManuscriptMode) {
      Column() {
        this.ContextCompactionStatusBarBody(state)
      }
      .width('100%')
      .margin({ bottom: 8 })
      .transition(TransitionEffect.OPACITY.animation({ duration: 160 }))
    } else {
      Column() {
        ImmersiveListSurface({
          isImmersive: true,
          receivePointLight: true,
          cornerRadius: TIMELINE_BAR_GROUP_RADIUS,
          content: (): void => {
            this.ContextCompactionStatusBarBody(state)
          }
        })
      }
      .width('100%')
      .margin({ bottom: 8 })
      .transition(TransitionEffect.OPACITY.animation({ duration: 160 }))
    }
  }

  private getTimelineRailColor(): string {
    return withColorAlpha(this.themePrimary, this.isDarkMode ? '88' : '55')
  }

  private toggleReasoningExpansion(): void {
    if (this.hideThinking) {
      return
    }
    this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
      this.isReasoningExpanded = !this.isReasoningExpanded
    })
  }

  // 推理内容区域：标题栏与工具结果栏使用同一套披露式结构。
  // 旧版（非有序时间线）思考条正文。外壳同样交给条目块。
  @Builder
  ReasoningSection() {
    Column() {
      Row() {
        ThinkingStatusIndicator({
          isActive: this.message.isStreamingReasoning(),
          showReasoningMotion: true,
          statusKey: AgentStatusKey.THINKING,
          label: this.hideThinking && !this.message.isStreamingReasoning()
            ? $r('app.string.reasoning_finished')
            : undefined
        })

        Blank()
          .layoutWeight(1)

        if (!this.hideThinking) {
          Row() {
            Text(this.isReasoningExpanded ? $r('app.string.common_collapse') : $r('app.string.common_details'))
              .fontSize(11)
              .fontColor(this.isManuscriptMode ? this.themePrimary : $r('app.color.text_tertiary'))

            SymbolGlyph($r('sys.symbol.chevron_down'))
              .fontSize(12)
              .fontColor([this.isManuscriptMode ? this.themePrimary : $r('app.color.text_tertiary')])
              .rotate({ angle: this.isReasoningExpanded ? 180 : 0 })
              .animation(getTimelineBarExpandAnimation())
              .margin({ left: 2 })
          }
        }
      }
      .width('100%')
      .height(this.isManuscriptMode ? MANUSCRIPT_COMPACT_BAR_HEIGHT : 36)
      .padding({ left: this.isManuscriptMode ? 0 : 10, right: this.isManuscriptMode ? 0 : 10 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.toggleReasoningExpansion()
      })

      if (!this.hideThinking && this.isReasoningExpanded && this.message.reasoningContent.length > 0) {
        Column() {
          this.ReasoningMarkdown()
        }
        .width('100%')
        .padding({ left: this.isManuscriptMode ? 0 : 10, right: this.isManuscriptMode ? 0 : 10, bottom: 8 })
        .transition(buildTimelineBarExpandTransition())
      }
    }
    .width('100%')
    .backgroundColor(Color.Transparent)
  }

  /**
   * 将 Markdown 任务列表语法转换为只读字符
   * 避免 lv-markdown-in 渲染出可交互的 checkbox
   * - [ ] → - ☐ (空心方框)
   * - [x] 或 - [X] → - ☑ (勾选方框)
   */
  private convertTaskListToReadonly(content: string): string {
    if (content.length === 0) {
      return content
    }
    // 替换未完成任务: - [ ] 或 * [ ]
    let result = content.replace(/^(\s*[-*])\s*\[ \]/gm, '$1 ☐')
    // 替换已完成任务: - [x] 或 - [X] 或 * [x] 或 * [X]
    result = result.replace(/^(\s*[-*])\s*\[[xX]\]/gm, '$1 ☑')
    // 转换 LaTeX 分隔符: \[...\] -> $$...$$ , \(...\) -> $...$
    // 部分模型(如 OpenAI 系列)使用 \[...\] 和 \(...\) 格式，lv-markdown-in 只识别 $/$$ 格式
    result = this.normalizeLatexDelimiters(result)
    result = this.convertHeadingsWithLatex(result)
    return result
  }

  /**
   * lv-markdown-in 不渲染 Markdown 标题(##)内嵌的 LaTeX 公式，也不渲染加粗(**)内的 LaTeX。
   * 将含 LaTeX 的标题拆分：纯文本部分保留为标题，LaTeX 及后续内容移至下方独立段落渲染。
   */
  private convertHeadingsWithLatex(content: string): string {
    const codeBlocks: string[] = []
    let result = content.replace(/```[\s\S]*?```/g, (m: string): string => {
      codeBlocks.push(m)
      return `\u0000HCB${(codeBlocks.length - 1).toString()}\u0000`
    })

    result = result.replace(
      /^(#{1,6})\s+(.+)$/gm,
      (match: string, hashes: string, text: string): string => {
        if (!/\$.+?\$/.test(text)) {
          return match
        }
        const firstDollar = text.indexOf('$')
        const headingText = text.substring(0, firstDollar).trimEnd()
        const latexAndRest = text.substring(firstDollar)

        if (headingText.length > 0) {
          return `${hashes} ${headingText}\n\n${latexAndRest}`
        }
        return latexAndRest
      }
    )

    result = result.replace(/\u0000HCB(\d+)\u0000/g, (_m: string, idx: string): string => {
      return codeBlocks[parseInt(idx)]
    })
    return result
  }

  private normalizeLatexDelimiters(content: string): string {
    // 先保护代码块内容，避免误转换
    const codeBlocks: string[] = []
    let protected_ = content.replace(/```[\s\S]*?```|`[^`\n]+`/g, (match: string): string => {
      codeBlocks.push(match)
      return `\u0000CODE${(codeBlocks.length - 1).toString()}\u0000`
    })

    // 块级公式: \[...\] -> $$...$$
    protected_ = protected_.replace(/\\\[([\s\S]*?)\\\]/g, (_match: string, p1: string): string => {
      return `$$${p1}$$`
    })
    // 行内公式: \(...\) -> $...$
    protected_ = protected_.replace(/\\\(([\s\S]*?)\\\)/g, (_match: string, p1: string): string => {
      return `$${p1}$`
    })

    // 恢复代码块
    protected_ = protected_.replace(/\u0000CODE(\d+)\u0000/g, (_match: string, idx: string): string => {
      return codeBlocks[parseInt(idx)]
    })
    return protected_
  }

  // 提取搜索查询内容
  private extractSearchQuery(): string {
    if (this.message.searchQuery !== '') {
      return this.message.searchQuery
    }
    if (this.message.searchReferences.length > 0) {
      return pickLocalizedText('搜索结果', 'Search Results')
    }
    return ''
  }

  private shouldHideToolCallCard(toolCall: ToolCall): boolean {
    // 子智能体发起的工具调用不在主对话中渲染卡片（活动可在“实时预览”面板查看）；
    // ask_user 结果栏在分组前单独处理，不受此过滤影响，图表提取同样不走卡片渲染
    if (this.isSubAgentOriginToolCall(toolCall)) {
      return true
    }
    return this.message.hasSearchReferences() && this.isWebSearchToolCall(toolCall)
  }

  private isSubAgentOriginToolCall(toolCall: ToolCall): boolean {
    return toolCall.sourceLabel.startsWith(SUB_AGENT_SOURCE_LABEL_PREFIX)
  }

  private isWebSearchToolCall(toolCall: ToolCall): boolean {
    if (toolCall.toolId.trim() === 'web_search') {
      return true
    }
    return this.isWebSearchFunctionName(toolCall.functionName)
  }

  private isWebSearchFunctionName(functionName: string): boolean {
    const normalizedName = functionName.trim().toLowerCase().replace(/[\s\-]+/g, '_')
    return normalizedName === 'web_search' ||
      normalizedName === 'exa_search' ||
      normalizedName === 'websearch' ||
      normalizedName === 'search_web' ||
      normalizedName === 'internet_search' ||
      normalizedName === 'web_search_exa'
  }

  private resetCopyFeedback(): void {
    this.copyFeedbackGeneration++
    if (this.copyFeedbackTimer !== -1) {
      clearTimeout(this.copyFeedbackTimer)
      this.copyFeedbackTimer = -1
    }
    this.copyIconState = CopyIconState.INITIAL
  }

  private showCopyFeedback(): void {
    if (this.copyFeedbackTimer !== -1) {
      clearTimeout(this.copyFeedbackTimer)
    }
    this.copyIconState = CopyIconState.COPIED
    this.copyFeedbackTimer = setTimeout((): void => {
      this.copyFeedbackTimer = -1
      this.copyIconState = CopyIconState.RESTORED
    }, 2000)
  }

  private async copyToClipboard(text: string, fromToolbar: boolean = false): Promise<void> {
    const generation = this.copyFeedbackGeneration
    const messageId = this.message.id
    try {
      const pasteboardData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)
      await pasteboard.getSystemPasteboard().setData(pasteboardData)
    } catch (error) {
      hilog.error(DOMAIN, TAG, `Copy to clipboard failed: ${JSON.stringify(error)}`)
      return
    }
    if (generation !== this.copyFeedbackGeneration || messageId !== this.message.id) {
      return
    }
    if (fromToolbar) {
      this.showCopyFeedback()
    }
    showToast(this.getUIContext(), $r('app.string.copy_success'))
  }
}
