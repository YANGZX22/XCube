/**
 * 聊天工具栏组件
 * 包含工具选择入口、推理开关等功能按钮
 */

import { getReasoningLevelLabel } from '../utils/ReasoningLevelText'
import { getCinzelFontFamily } from '../utils/ChatSerifFontUtils'
import { ReasoningLevel } from '../models/ChatModels'
import { ReasoningControlMode } from '../services/ProviderCompatibilityRegistry'
import { getAppUiState } from '../state/AppUiState'
import { canInvertCardMaterialColors } from '../utils/AppMaterial'
import { FrameCallback, LengthMetrics } from '@kit.ArkUI'
import { accessibility } from '@kit.AccessibilityKit'
import { vibrator } from '@kit.SensorServiceKit'
import { ChatReasoningPicker } from './chat/ChatReasoningPicker'
import { NavigationBackIcon } from './NavigationBackIcon'
import { ReasoningEffortIcon } from './chat/ReasoningEffortIcon'
import { VisualEffectsMode } from '../models/ThemeColors'
import { MANUSCRIPT_BODY_FONT, MANUSCRIPT_COMPOSER_TOOLBAR_HEIGHT } from '../utils/ManuscriptVisualUtils'
import { isChineseAppLanguage, pickLocalizedText } from '../utils/LocalizedTextUtils'
import { IMMERSIVE_MATERIAL_SHADOW_OUTSET } from './ImmersiveMaterialBackdrop'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'
import { InteractiveMaterialRow } from './InteractiveMaterialRow'
import { getLocalizedBuiltinToolName } from '../utils/ToolDisplayTextUtils'
import { resolveToolSymbolResource } from '../utils/ToolIconUtils'
import { BrowserEdgeFlowLight } from './BrowserEdgeFlowLight'

enum ToolbarPage {
  WORKSPACE,
  BROWSER
}

interface QuickActionOptions {
  icon: Resource
  state: 'idle' | 'active' | 'loading'
  onActivate: () => void
}

class ToolbarTransitionFrame extends FrameCallback {
  private readonly start: () => void

  constructor(start: () => void) {
    super()
    this.start = start
  }

  onFrame(_frameTime: number): void {
    this.start()
  }
}

@ComponentV2
export struct ChatToolbar {
  // 外扩滚动视口抵消输入区内边距，让渐隐贴近页面边缘。
  @Param horizontalViewportOutsetVp: number = 0
  @Param toolSelectionAvailable: boolean = false
  @Param hasSelectedTools: boolean = false
  @Event onOpenTools: () => void = (): void => {}
  // 当前模型是否支持推理
  @Param reasoningAvailable: boolean = false
  @Param reasoningControlMode: ReasoningControlMode = ReasoningControlMode.NONE
  @Param reasoningOptions: string[] = []
  @Param reasoningInProgress: boolean = false
  // 推理级别状态
  @Param reasoningLevel: string = ReasoningLevel.OFF
  @Param reasoningPickerOpen: boolean = false
  @Event onReasoningPickerChange: (open: boolean) => void = () => {}
  @Event onReasoningLevelChange: (value: string) => void =
    (_value: string): void => {}
  @Param knowledgeEnabled: boolean = false
  @Param knowledgeAvailable: boolean = false
  @Event onKnowledgeToggle: (enabled: boolean) => void =
    (_enabled: boolean): void => {}
  @Param workspaceActive: boolean = false
  @Param browserActive: boolean = false
  @Param browserModelActive: boolean = false
  @Param showScrollTopAction: boolean = false
  @Param showScrollBottomAction: boolean = false
  @Param scrollBottomActionLoading: boolean = false
  @Param showHistoryAction: boolean = false
  @Param showCanvasAction: boolean = false
  @Param showPlanAction: boolean = false
  @Param historyPreviewExpanded: boolean = false
  @Param canvasPanelOpen: boolean = false
  @Param planPanelOpen: boolean = false
  @Param planRunning: boolean = false
  @Event onScrollTopAction: () => void = (): void => {}
  @Event onScrollBottomAction: () => void = (): void => {}
  @Event onHistoryAction: () => void = (): void => {}
  @Event onCanvasAction: () => void = (): void => {}
  // 工作区改成独立页面，由 ChatPage 压栈打开
  @Event onOpenWorkspace: () => void = (): void => {}
  @Event onOpenBrowser: () => void = (): void => {}
  @Event onPlanAction: () => void = (): void => {}
  @Local private reduceEffortMotion: boolean = false
  @Local private pickerProgress: number = 0
  @Local private toolbarWidth: number = 0
  @Local private toolRowContentWidth: number = 0
  @Local private reasoningBarWidth: number = 0
  @Local private switchingRows: boolean = false
  private rowAnimationGeneration: number = 0
  private readonly onReducedMotionChange = (enabled: boolean): void => {
    this.reduceEffortMotion = enabled
  }

  aboutToAppear(): void {
    this.reduceEffortMotion = accessibility.isAnimationReduceEnabledSync()
    this.pickerProgress = this.pickerRequested ? 1 : 0
    accessibility.onAnimationReduceStateChange(this.onReducedMotionChange)
  }

  aboutToDisappear(): void {
    this.rowAnimationGeneration++
    accessibility.offAnimationReduceStateChange(this.onReducedMotionChange)
  }

  @Computed
  private get allowEffortMotion(): boolean {
    return !this.reduceEffortMotion && getAppUiState().animatedIconsEnabled && !getAppUiState().appInBackground
  }

  @Computed
  private get pickerRequested(): boolean {
    return this.reasoningPickerOpen && this.reasoningAvailable
  }

  @Monitor('pickerRequested', 'allowEffortMotion')
  private switchRows(): void {
    const target = this.pickerRequested ? 1 : 0
    const generation = ++this.rowAnimationGeneration
    if (!this.allowEffortMotion || (target === this.pickerProgress && !this.switchingRows)) {
      this.pickerProgress = target
      this.switchingRows = false
      return
    }
    this.switchingRows = true
    // 两排先以当前状态完成布局，再在同一帧开始交叉淡化与中心展开/收起。
    const context = this.getUIContext()
    context.postFrameCallback(new ToolbarTransitionFrame(() => {
      if (generation !== this.rowAnimationGeneration) return
      context.animateTo({
        duration: 400,
        curve: Curve.EaseInOut,
        expectedFrameRateRange: { min: 60, max: 120, expected: 120 },
        onFinish: (): void => {
          if (generation === this.rowAnimationGeneration) this.switchingRows = false
        }
      }, (): void => { this.pickerProgress = target })
    }))
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get manuscriptAccent(): string {
    return getAppUiState().isDarkMode ? '#C99A52' : '#B68235'
  }

  private get manuscriptAccentDeep(): string {
    return getAppUiState().isDarkMode ? '#D9B274' : '#8A6228'
  }

  private getToolbarChipBarHeight(): number {
    return this.isManuscriptMode ? MANUSCRIPT_COMPOSER_TOOLBAR_HEIGHT : 36
  }

  private get chipLetterSpacing(): number {
    return this.isManuscriptMode ? (isChineseAppLanguage() ? 1.3 : 0.2) : 0
  }

  private get effortLabelSize(): number {
    return this.isManuscriptMode ? 11 : 12
  }

  private get shouldCenterToolRow(): boolean {
    return this.toolbarWidth > 0 &&
      this.toolRowContentWidth > 0 &&
      this.toolRowContentWidth <= this.toolbarWidth
  }

  private get viewportOutsetVp(): number {
    return this.isManuscriptMode ? 0 : Math.max(0, this.horizontalViewportOutsetVp)
  }

  private get toolRowVerticalOutsetVp(): number {
    return this.isManuscriptMode ? 0 : IMMERSIVE_MATERIAL_SHADOW_OUTSET - 4
  }

  private get toolRowScrollHeight(): number {
    return this.isManuscriptMode
      ? MANUSCRIPT_COMPOSER_TOOLBAR_HEIGHT
      : this.getToolbarChipBarHeight() + IMMERSIVE_MATERIAL_SHADOW_OUTSET * 2
  }

  private getToolChipWidth(): number {
    return isChineseAppLanguage() ? 68 : 76
  }

  private getReasoningChipWidth(): number {
    const uiContext = this.getUIContext()
    const measure = uiContext.getMeasureUtils()
    const fontFamily = this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : ''
    const levelFontFamily = this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : getCinzelFontFamily()
    const fontWeight = this.isReasoningEnabled() ? FontWeight.Medium : FontWeight.Regular
    const titleSize = measure.measureTextSize({
      textContent: $r('app.string.chat_toolbar_reasoning'),
      fontSize: this.isManuscriptMode ? 11.5 : 14,
      fontFamily: fontFamily,
      fontWeight: fontWeight,
      letterSpacing: this.chipLetterSpacing
    })
    const levelSize = measure.measureTextSize({
      textContent: this.getReasoningLevelText(this.reasoningLevel),
      fontSize: this.effortLabelSize,
      fontFamily: levelFontFamily,
      fontWeight: fontWeight
    })
    const iconSize = this.isManuscriptMode ? 16 : 18
    // 材质按钮需要明确尺寸；按实际字体与文案测量，另加图标、间距和内边距。
    return Math.ceil(uiContext.px2vp(Number(titleSize.width) + Number(levelSize.width))) + iconSize + 8 + 16
  }

  private get knowledgeWorkspaceChipWidth(): number {
    return isChineseAppLanguage() ? 84 : 112
  }

  private get knowledgeAccessibilityLabel(): string {
    return this.knowledgeEnabled ? pickLocalizedText('知识库，已开启', 'Knowledge, on') :
      pickLocalizedText('知识库，已关闭', 'Knowledge, off')
  }

  private getPageChipWidth(page: ToolbarPage): number {
    if (page === ToolbarPage.WORKSPACE) {
      return this.knowledgeWorkspaceChipWidth
    }
    const uiContext = this.getUIContext()
    const titleSize = uiContext.getMeasureUtils().measureTextSize({
      textContent: getLocalizedBuiltinToolName('builtin_browser'),
      fontSize: this.isManuscriptMode ? 11.5 : 14,
      fontFamily: this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '',
      fontWeight: FontWeight.Medium,
      letterSpacing: this.chipLetterSpacing
    })
    return Math.ceil(uiContext.px2vp(Number(titleSize.width) + uiContext.fp2px(16))) + 28
  }

  private isPageChipActive(page: ToolbarPage): boolean {
    return page === ToolbarPage.WORKSPACE ? this.workspaceActive : this.browserActive || this.browserModelActive
  }

  @Computed
  private get invertToolbarColors(): boolean {
    return !this.isManuscriptMode && canInvertCardMaterialColors()
  }

  private getChipForegroundColor(active: boolean, icon: boolean = false): ResourceColor {
    if (active) {
      return this.themePrimary
    }
    if (this.invertToolbarColors) return icon ? $r('sys.color.icon_secondary') : $r('sys.color.font_secondary')
    return this.isManuscriptMode ? getAppUiState().themeTextSecondary : $r('app.color.text_secondary')
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      this.ToolRow()
      if (this.pickerRequested || this.switchingRows) {
        this.ReasoningRow()
      }
    }
    .width('100%')
    .height(this.isManuscriptMode ? MANUSCRIPT_COMPOSER_TOOLBAR_HEIGHT : 44)
    .clip(false)
    .margin({ bottom: this.isManuscriptMode ? 6 : 4 })
    .onSizeChange((_before: SizeOptions, after: SizeOptions): void => {
      const width = Number(after.width)
      if (Number.isFinite(width) && width > 0) {
        this.toolbarWidth = width
      }
    })
  }

  @Builder
  private ToolRow() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Row() {
          Row({ space: this.isManuscriptMode ? 8 : 6 }) {
            if (this.toolSelectionAvailable) {
              this.ToolImmersiveChip()
            }

            if (this.reasoningAvailable) {
              this.ReasoningImmersiveChip()
            }

            this.KnowledgeImmersiveChip()

            this.PageChip(ToolbarPage.WORKSPACE, (): void => this.onOpenWorkspace())
            this.PageChip(ToolbarPage.BROWSER, (): void => this.onOpenBrowser())

            if (!this.isManuscriptMode) {
              if (this.showScrollTopAction) {
                this.QuickActionImmersiveButton({
                  icon: $r('sys.symbol.arrow_up_to_line'), state: 'idle',
                  onActivate: () => this.onScrollTopAction()
                })
              }
              if (this.showScrollBottomAction) {
                this.QuickActionImmersiveButton({
                  icon: $r('sys.symbol.arrow_down_to_line'), state: this.scrollBottomActionLoading ? 'loading' : 'idle',
                  onActivate: () => this.onScrollBottomAction()
                })
              }
              if (this.showHistoryAction) {
                this.QuickActionImmersiveButton({
                  icon: $r('sys.symbol.ellipsis_message'), state: this.historyPreviewExpanded ? 'active' : 'idle',
                  onActivate: () => this.onHistoryAction()
                })
              }
              if (this.showCanvasAction) {
                this.QuickActionImmersiveButton({
                  icon: $r('sys.symbol.paintbrush_pointed_waveform'), state: this.canvasPanelOpen ? 'active' : 'idle',
                  onActivate: () => this.onCanvasAction()
                })
              }
              if (this.showPlanAction) {
                this.QuickActionImmersiveButton({
                  icon: $r('sys.symbol.list_checkmark'),
                  state: this.planRunning ? 'loading' : (this.planPanelOpen ? 'active' : 'idle'),
                  onActivate: () => this.onPlanAction()
                })
              }
            }
          }
          .alignItems(VerticalAlign.Center)
          .clip(false)
          .onSizeChange((_before: SizeOptions, after: SizeOptions): void => {
            const width = Number(after.width)
            if (Number.isFinite(width) && width > 0 && Math.abs(width - this.toolRowContentWidth) > 0.5) {
              this.toolRowContentWidth = width
            }
          })
        }
        .constraintSize(this.shouldCenterToolRow
          ? { minWidth: this.toolbarWidth + this.viewportOutsetVp * 2 }
          : {})
        .height(this.toolRowScrollHeight)
        .alignItems(VerticalAlign.Center)
        .justifyContent(this.shouldCenterToolRow ? FlexAlign.Center : FlexAlign.Start)
        .padding(this.isManuscriptMode ? 0 : {
          // 未超宽时左右对称居中；超宽可横滑时左侧对齐输入栏左缘、右侧留出渐隐缓冲。
          left: this.viewportOutsetVp,
          right: (this.shouldCenterToolRow ? 0 : 18) + this.viewportOutsetVp,
          top: IMMERSIVE_MATERIAL_SHADOW_OUTSET,
          bottom: IMMERSIVE_MATERIAL_SHADOW_OUTSET
        })
        .clip(false)
      }
      .width('100%')
      .height('100%')
      .align(Alignment.TopStart)
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .fadingEdge(!this.isManuscriptMode && !this.shouldCenterToolRow, { fadingEdgeLength: LengthMetrics.vp(18) })
      .clipContent(ContentClipMode.BOUNDARY)
      .clip(false)
    }
    // 独立外扩 Stack 为 Scroll 提供完整高度约束，避免直接挂在 44vp Stack 下被截断为 44vp。
    .width(this.viewportOutsetVp > 0 ? `calc(100% + ${this.viewportOutsetVp * 2}vp)` : '100%')
    .height(this.toolRowScrollHeight)
    .position({ x: -this.viewportOutsetVp, y: -this.toolRowVerticalOutsetVp })
    .responseRegion({
      x: 0,
      y: this.toolRowVerticalOutsetVp,
      width: '100%',
      height: this.isManuscriptMode ? MANUSCRIPT_COMPOSER_TOOLBAR_HEIGHT : 44
    })
    .clip(false)
    .id('chat-tool-row')
    .opacity(1 - this.pickerProgress)
    .visibility(this.pickerRequested && !this.switchingRows ? Visibility.Hidden : Visibility.Visible)
    .hitTestBehavior(this.pickerRequested ? HitTestMode.BLOCK_DESCENDANTS : HitTestMode.Default)
    .accessibilityLevel(this.pickerRequested ? 'no-hide-descendants' : 'auto')
  }

  private triggerToolbarHaptic(): void {
    vibrator.startVibration({ type: 'preset', effectId: 'haptic.slide' }, { usage: 'touch' }).catch(() => {})
  }

  @Builder
  private QuickActionImmersiveButton($$: QuickActionOptions) {
    Stack() {
      InteractiveMaterialButton({
        surfaceWidth: 36,
        surfaceHeight: 36,
        buttonType: ButtonType.Circle,
        activeState: $$.state !== 'idle',
        colorInvert: this.invertToolbarColors,
        applyShadow: true,
        onActivate: (): void => {
          this.triggerToolbarHaptic()
          $$.onActivate()
        }
      }) {
        Stack({ alignContent: Alignment.Center }) {
          if ($$.state === 'loading') {
            Progress({ value: 25, total: 100, type: ProgressType.Ring })
              .width(30)
              .height(30)
              .color(this.themePrimary)
              .backgroundColor(Color.Transparent)
              .style({ strokeWidth: 2, shadow: false, enableScanEffect: false })
              .hitTestBehavior(HitTestMode.None)
          }

          SymbolGlyph($$.icon)
            .fontSize($$.state === 'loading' ? 14 : 17)
            .fontColor([this.invertToolbarColors && $$.state === 'idle' ?
              $r('sys.color.icon_secondary') : this.themePrimary])
        }
        .width(36)
        .height(36)
      }
    }
    .width(36)
    .height(36)
    .clip(false)
    .transition(
      TransitionEffect.OPACITY.combine(
        TransitionEffect.scale({ x: 0.8, y: 0.8 })
      ).animation({ duration: 200, curve: Curve.EaseOut })
    )
  }

  @Builder
  private ToolImmersiveChip() {
    if (this.isManuscriptMode) {
      Stack({ alignContent: Alignment.Center }) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          this.ToolChipContent()
        }
        .width(this.getToolChipWidth())
        .height(this.getToolbarChipBarHeight())
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(0)
        .border({ width: 0, color: Color.Transparent })
        .onClick(() => {
          this.triggerToolbarHaptic()
          this.onOpenTools()
        })
      }
      .width(this.getToolChipWidth())
      .height(this.getToolbarChipBarHeight())
      .backgroundColor(Color.Transparent)
      .borderRadius(this.getToolbarChipBarHeight() / 2)
      .border({
        width: { bottom: 1 },
        color: this.hasSelectedTools ? this.manuscriptAccentDeep : this.manuscriptAccent
      })
    } else {
      InteractiveMaterialButton({
        surfaceWidth: this.getToolChipWidth(),
        surfaceHeight: this.getToolbarChipBarHeight(),
        activeState: this.hasSelectedTools,
        colorInvert: this.invertToolbarColors,
        applyShadow: true,
        onActivate: () => {
          this.triggerToolbarHaptic()
          this.onOpenTools()
        }
      }) {
        this.ToolChipContent()
      }
    }
  }

  @Builder
  private ToolChipContent() {
    Row() {
      SymbolGlyph($r('sys.symbol.wrench_and_screwdriver'))
        .fontSize(16)
        .fontColor([this.getChipForegroundColor(this.hasSelectedTools, true)])

      Text($r('app.string.chat_toolbar_tools'))
        .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '')
        .fontSize(this.isManuscriptMode ? 11.5 : 14)
        .letterSpacing(this.chipLetterSpacing)
        .fontColor(this.getChipForegroundColor(this.hasSelectedTools))
        .fontWeight(this.hasSelectedTools ? FontWeight.Medium : FontWeight.Regular)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ left: 4 })
    }
    .width(this.getToolChipWidth())
    .height(this.getToolbarChipBarHeight())
    .padding({ left: 8, right: 8 })
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private ReasoningImmersiveChip() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.isManuscriptMode) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          this.ReasoningChipContent()
        }
        .width(this.getReasoningChipWidth())
        .height(this.getToolbarChipBarHeight())
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(0)
        .border({ width: 0, color: Color.Transparent })
        .onClick(() => {
          this.triggerToolbarHaptic()
          this.onReasoningPickerChange(true)
        })
      } else {
        InteractiveMaterialButton({
          surfaceWidth: this.getReasoningChipWidth(),
          surfaceHeight: this.getToolbarChipBarHeight(),
          activeState: this.isReasoningEnabled(),
          colorInvert: this.invertToolbarColors,
          applyShadow: true,
          onActivate: () => {
            this.triggerToolbarHaptic()
            this.onReasoningPickerChange(true)
          }
        }) {
          this.ReasoningChipContent()
        }
      }
    }
    .id('chat-reasoning-anchor')
    .width(this.getReasoningChipWidth())
    .height(this.getToolbarChipBarHeight())
    .backgroundColor(Color.Transparent)
    .borderRadius(this.isManuscriptMode ? this.getToolbarChipBarHeight() / 2 : 0)
    .border(this.isManuscriptMode ? {
      width: { bottom: 1 },
      color: this.isReasoningEnabled() ? this.manuscriptAccentDeep : this.manuscriptAccent
    } : { width: 0, color: Color.Transparent })
    .clip(false)
  }

  @Builder
  private ReasoningChipContent() {
    Row() {
      ReasoningEffortIcon({
        level: this.reasoningLevel, options: this.reasoningOptions,
        iconSize: this.isManuscriptMode ? 16 : 18,
        offColor: this.getChipForegroundColor(false, true),
        animated: this.reasoningInProgress && this.allowEffortMotion && !this.pickerRequested
      })

      Text($r('app.string.chat_toolbar_reasoning'))
        .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '')
        .fontSize(this.isManuscriptMode ? 11.5 : 14)
        .letterSpacing(this.chipLetterSpacing)
        .fontColor(this.getChipForegroundColor(this.isReasoningEnabled()))
        .fontWeight(this.isReasoningEnabled() ? FontWeight.Medium : FontWeight.Regular)
        .maxLines(1)
        .flexShrink(0)
        .margin({ left: 4 })

      Text(this.getReasoningLevelText(this.reasoningLevel))
        .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : getCinzelFontFamily())
        .fontSize(this.effortLabelSize)
        .fontColor(this.getChipForegroundColor(this.isReasoningEnabled()))
        .fontWeight(this.isReasoningEnabled() ? FontWeight.Medium : FontWeight.Regular)
        .maxLines(1)
        .flexShrink(0)
        .margin({ left: 4 })
    }
    .width(this.getReasoningChipWidth())
    .height(this.getToolbarChipBarHeight())
    .padding({ left: 8, right: 8 })
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private KnowledgeImmersiveChip() {
    if (this.isManuscriptMode) {
      Stack({ alignContent: Alignment.Center }) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          this.KnowledgeChipContent()
        }
        .width(this.knowledgeWorkspaceChipWidth)
        .height(this.getToolbarChipBarHeight())
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(0)
        .border({ width: 0, color: Color.Transparent })
        .enabled(this.knowledgeAvailable)
        .accessibilityText(this.knowledgeAccessibilityLabel)
        .onClick(() => {
          if (this.knowledgeAvailable) {
            this.triggerToolbarHaptic()
            this.onKnowledgeToggle(!this.knowledgeEnabled)
          }
        })
      }
      .width(this.knowledgeWorkspaceChipWidth)
      .height(this.getToolbarChipBarHeight())
      .backgroundColor(Color.Transparent)
      .borderRadius(this.getToolbarChipBarHeight() / 2)
      .border({
        width: { bottom: 1 },
        color: this.knowledgeEnabled ? this.manuscriptAccentDeep : this.manuscriptAccent
      })
      .opacity(this.knowledgeAvailable ? 1 : 0.45)
    } else {
      Stack() {
        InteractiveMaterialButton({
          surfaceWidth: this.knowledgeWorkspaceChipWidth,
          surfaceHeight: this.getToolbarChipBarHeight(),
          activeState: this.knowledgeEnabled,
          colorInvert: this.invertToolbarColors,
          isEnabled: this.knowledgeAvailable,
          accessibilityLabel: this.knowledgeAccessibilityLabel,
          applyShadow: true,
          onActivate: () => {
            if (this.knowledgeAvailable) {
              this.triggerToolbarHaptic()
              this.onKnowledgeToggle(!this.knowledgeEnabled)
            }
          }
        }) {
          this.KnowledgeChipContent()
        }
      }
      .width(this.knowledgeWorkspaceChipWidth)
      .height(this.getToolbarChipBarHeight())
      .clip(false)
      .opacity(this.knowledgeAvailable ? 1 : 0.45)
    }
  }

  @Builder
  private KnowledgeChipContent() {
    Row({ space: 4 }) {
      SymbolGlyph($r('sys.symbol.externaldrive'))
        .fontSize(16)
        .fontColor([this.getChipForegroundColor(this.knowledgeEnabled, true)])

      Text($r('app.string.tab_knowledge'))
        .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '')
        .fontSize(this.isManuscriptMode ? 11.5 : 14)
        .letterSpacing(this.chipLetterSpacing)
        .fontColor(this.getChipForegroundColor(this.knowledgeEnabled))
        .fontWeight(this.knowledgeEnabled ? FontWeight.Medium : FontWeight.Regular)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(this.getToolbarChipBarHeight())
    .padding({ left: 8, right: 8 })
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private PageChip(page: ToolbarPage, onOpen: () => void) {
    if (this.isManuscriptMode) {
      Stack({ alignContent: Alignment.Center }) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          this.PageChipContent(page)
        }
        .width(this.getPageChipWidth(page))
        .height(this.getToolbarChipBarHeight())
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(0)
        .border({ width: 0, color: Color.Transparent })
        .onClick((): void => {
          this.triggerToolbarHaptic()
          onOpen()
        })
      }
      .width(this.getPageChipWidth(page))
      .height(this.getToolbarChipBarHeight())
      .backgroundColor(Color.Transparent)
      .borderRadius(this.getToolbarChipBarHeight() / 2)
      .border({
        width: { bottom: 1 },
        color: this.isPageChipActive(page) ? this.manuscriptAccentDeep : this.manuscriptAccent
      })
    } else {
      InteractiveMaterialButton({
        surfaceWidth: this.getPageChipWidth(page),
        surfaceHeight: this.getToolbarChipBarHeight(),
        activeState: this.isPageChipActive(page),
        colorInvert: this.invertToolbarColors,
        applyShadow: true,
        onActivate: (): void => {
          this.triggerToolbarHaptic()
          onOpen()
        }
      }) {
        this.PageChipContent(page)
      }
    }
  }

  @Builder
  private PageChipContent(page: ToolbarPage) {
    Stack({ alignContent: Alignment.Center }) {
      if (page === ToolbarPage.BROWSER && this.browserModelActive) {
        BrowserEdgeFlowLight({ cornerRadius: this.getToolbarChipBarHeight() / 2 })
      }
      Row({ space: 4 }) {
        SymbolGlyph(page === ToolbarPage.BROWSER ? resolveToolSymbolResource('builtin_browser') : $r('sys.symbol.folder'))
          .fontSize(16)
          .fontColor([this.getChipForegroundColor(this.isPageChipActive(page), true)])
        Text(page === ToolbarPage.BROWSER ? getLocalizedBuiltinToolName('builtin_browser') : $r('app.string.chat_toolbar_workspace'))
          .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '')
          .fontSize(this.isManuscriptMode ? 11.5 : 14)
          .letterSpacing(this.chipLetterSpacing)
          .fontColor(this.getChipForegroundColor(this.isPageChipActive(page)))
          .fontWeight(this.isPageChipActive(page) ? FontWeight.Medium : FontWeight.Regular)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .height(this.getToolbarChipBarHeight())
      .padding({ left: 8, right: 8 })
      .alignItems(VerticalAlign.Center)
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
    .height(this.getToolbarChipBarHeight())
    .borderRadius(this.getToolbarChipBarHeight() / 2)
    .clip(true)
  }

  private isReasoningEnabled(): boolean {
    return this.reasoningLevel !== ReasoningLevel.OFF
  }

  private get useProviderDefault(): boolean {
    return this.reasoningOptions[0] === ReasoningLevel.AUTO || this.reasoningControlMode === ReasoningControlMode.LOW_HIGH_MAX
  }

  private getReasoningLevelText(level: string): ResourceStr {
    return getReasoningLevelLabel(level, this.useProviderDefault)
  }

  private get targetReasoningBarWidth(): number {
    const fallback = Math.max(0, this.toolbarWidth - this.getToolbarChipBarHeight() - 8)
    if (this.reasoningBarWidth > 0 && (fallback <= 0 || Math.abs(this.reasoningBarWidth - fallback) <= 2)) {
      return this.reasoningBarWidth
    }
    return fallback
  }

  private get currentReasoningBarWidth(): number {
    const fullWidth = this.targetReasoningBarWidth
    if (fullWidth <= 0) {
      return 0
    }
    const minWidth = Math.min(fullWidth, this.getToolbarChipBarHeight())
    return minWidth + (fullWidth - minWidth) * this.pickerProgress
  }

  @Builder
  private ReasoningRow() {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.isManuscriptMode) {
          Button({ type: ButtonType.Normal, stateEffect: false }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(15)
              .fontColor([this.manuscriptAccentDeep])
          }
          .width(this.getToolbarChipBarHeight())
          .height(this.getToolbarChipBarHeight())
          .padding(0)
          .backgroundColor(Color.Transparent)
          .borderRadius(0)
          .border({ width: 0, color: Color.Transparent })
          .accessibilityText(pickLocalizedText('返回', 'Back'))
          .onClick((): void => {
            this.triggerToolbarHaptic()
            this.onReasoningPickerChange(false)
          })
        } else {
          InteractiveMaterialButton({
            surfaceWidth: this.getToolbarChipBarHeight(),
            surfaceHeight: this.getToolbarChipBarHeight(),
            buttonType: ButtonType.Circle,
            colorInvert: this.invertToolbarColors,
            applyShadow: true,
            accessibilityLabel: $r('app.string.action_back'),
            onActivate: (): void => {
              this.triggerToolbarHaptic()
              this.onReasoningPickerChange(false)
            }
          }) {
            NavigationBackIcon()
          }
        }
      }
      .id('chat-reasoning-back')
      .width(this.getToolbarChipBarHeight())
      .height(this.getToolbarChipBarHeight())
      .backgroundColor(Color.Transparent)
      .borderRadius(this.isManuscriptMode ? this.getToolbarChipBarHeight() / 2 : 0)
      .border(this.isManuscriptMode ? {
        width: { bottom: 1 },
        color: this.manuscriptAccent
      } : { width: 0, color: Color.Transparent })
      .scale({ x: 0.85 + 0.15 * this.pickerProgress, y: 0.85 + 0.15 * this.pickerProgress })

      Stack({ alignContent: Alignment.Center }) {
        if (this.isManuscriptMode) {
          Stack({ alignContent: Alignment.Center }) {
            ChatReasoningPicker({
              options: this.reasoningOptions, value: this.reasoningLevel,
              controlHeight: this.getToolbarChipBarHeight(), layoutWidth: this.targetReasoningBarWidth,
              allowMotion: this.allowEffortMotion && this.pickerRequested,
              colorInvert: false, useProviderDefault: this.useProviderDefault,
              manuscriptMode: true,
              onSelect: (level: string) => this.onReasoningLevelChange(level)
            })
          }
          .width(this.currentReasoningBarWidth)
          .height(this.getToolbarChipBarHeight())
          .backgroundColor(Color.Transparent)
          .borderRadius(this.getToolbarChipBarHeight() / 2)
          .border({
            width: { bottom: 1 },
            color: this.manuscriptAccent
          })
          .clip(true)
        } else {
          // 档位文字和图标要位于材质内才能反色，点击和拖动由选择器处理。
          InteractiveMaterialRow({
            surfaceWidth: this.currentReasoningBarWidth, surfaceHeight: this.getToolbarChipBarHeight(),
            horizontalPadding: 0, spacing: 0,
            colorInvert: this.invertToolbarColors, applyShadow: true
          }) {
            ChatReasoningPicker({
              options: this.reasoningOptions, value: this.reasoningLevel,
              controlHeight: this.getToolbarChipBarHeight(), layoutWidth: this.targetReasoningBarWidth,
              allowMotion: this.allowEffortMotion && this.pickerRequested,
              colorInvert: this.invertToolbarColors, useProviderDefault: this.useProviderDefault,
              onSelect: (level: string) => this.onReasoningLevelChange(level)
            })
          }
        }
      }
      .layoutWeight(1)
      .height(this.getToolbarChipBarHeight())
      .onSizeChange((_before: SizeOptions, after: SizeOptions): void => {
        const width = Number(after.width)
        if (Number.isFinite(width) && width > 0) {
          this.reasoningBarWidth = width
        }
      })
    }
    .id('chat-reasoning-row')
    .width('100%')
    .height(this.getToolbarChipBarHeight())
    .margin({ top: this.isManuscriptMode ? 0 : 4 })
    .clip(false)
    .opacity(this.pickerProgress)
    .hitTestBehavior(this.pickerRequested ? HitTestMode.Default : HitTestMode.BLOCK_DESCENDANTS)
    .accessibilityLevel(this.pickerRequested ? 'auto' : 'no-hide-descendants')
  }
}
