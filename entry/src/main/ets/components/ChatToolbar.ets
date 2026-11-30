import { canInvertCardMaterialColors } from '../utils/AppMaterial'
/**
 * 聊天工具栏组件
 * 包含工具选择入口、推理开关等功能按钮
 */

import { ReasoningLevel } from '../models/ChatModels'
import { ReasoningControlMode } from '../services/ProviderCompatibilityRegistry'
import { getAppUiState } from '../state/AppUiState'
import { LengthMetrics, RectShape, uiMaterial } from '@kit.ArkUI'
import { ImmersiveSheetHeader } from './ImmersiveSheetHeader'
import { VisualEffectsMode } from '../models/ThemeColors'
import { MANUSCRIPT_BODY_FONT, MANUSCRIPT_COMPOSER_TOOLBAR_HEIGHT } from '../utils/ManuscriptVisualUtils'
import { pickLocalizedText, isChineseAppLanguage } from '../utils/LocalizedTextUtils'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'
import { shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'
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
  @Param reasoningXhighAvailable: boolean = false
  // 推理级别状态
  @Param reasoningLevel: ReasoningLevel = ReasoningLevel.OFF
  // 父组件递增此值时，复用工具栏现有的推理强度 bindSheet。
  @Param reasoningPanelOpenRequestTick: number = 0
  @Event onReasoningLevelChange: (value: ReasoningLevel) => void =
    (_value: ReasoningLevel): void => {}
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
  @Event onScrollTopAction: () => void = (): void => {}
  @Event onScrollBottomAction: () => void = (): void => {}
  @Event onHistoryAction: () => void = (): void => {}
  @Event onCanvasAction: () => void = (): void => {}
  // 工作区改成独立页面，由 ChatPage 压栈打开
  @Event onOpenWorkspace: () => void = (): void => {}
  @Event onOpenBrowser: () => void = (): void => {}
  @Event onPlanAction: () => void = (): void => {}
  // 推理强度滑块面板是否展开
  @Local showReasoningPanel: boolean = false
  private handledReasoningPanelOpenRequestTick: number = 0

  @Monitor('reasoningPanelOpenRequestTick')
  onReasoningPanelOpenRequestTickChanged(): void {
    if (!this.reasoningAvailable || this.reasoningPanelOpenRequestTick <= 0 ||
      this.reasoningPanelOpenRequestTick === this.handledReasoningPanelOpenRequestTick) {
      return
    }
    this.handledReasoningPanelOpenRequestTick = this.reasoningPanelOpenRequestTick
    this.showReasoningPanel = true
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }

  private get themeAiBubble(): string {
    return getAppUiState().themeAiBubble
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

  private withAlpha(color: string, alphaHex: string): string {
    if (color.startsWith('#') && color.length === 7) {
      return `#${alphaHex}${color.slice(1)}`
    }
    if (color.startsWith('#') && color.length === 9) {
      return `#${alphaHex}${color.slice(3)}`
    }
    return color
  }

  private getToolbarChipBarHeight(): number {
    return this.isManuscriptMode ? MANUSCRIPT_COMPOSER_TOOLBAR_HEIGHT : 36
  }

  private get chipLetterSpacing(): number {
    return this.isManuscriptMode ? (isChineseAppLanguage() ? 1.3 : 0.2) : 0
  }

  private get viewportOutsetVp(): number {
    return this.isManuscriptMode ? 0 : Math.max(0, this.horizontalViewportOutsetVp)
  }

  private getToolChipWidth(): number {
    return isChineseAppLanguage() ? 68 : 76
  }

  private getReasoningChipWidth(): number {
    const uiContext = this.getUIContext()
    const measure = uiContext.getMeasureUtils()
    const fontFamily = this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : ''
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
      fontSize: this.isManuscriptMode ? 11 : 13,
      fontFamily: fontFamily,
      fontWeight: fontWeight
    })
    // 材质按钮需要明确尺寸；按实际字体与文案测量，另加图标、间距和内边距。
    return Math.ceil(uiContext.px2vp(Number(titleSize.width) + Number(levelSize.width) +
      uiContext.fp2px(16) + uiContext.fp2px(12))) + 24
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
    Scroll() {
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
              icon: $r('sys.symbol.chevron_down'), state: this.scrollBottomActionLoading ? 'loading' : 'idle',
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
              icon: $r('sys.symbol.list_checkmark'), state: this.planPanelOpen ? 'active' : 'idle',
              onActivate: () => this.onPlanAction()
            })
          }
        }
      }
      .height(this.isManuscriptMode ? MANUSCRIPT_COMPOSER_TOOLBAR_HEIGHT : 44)
      .padding(this.isManuscriptMode ? 0 : {
        // 左侧只补回输入区内边距，使首个按钮与输入栏左边缘对齐。
        left: this.viewportOutsetVp, right: 18 + this.viewportOutsetVp, top: 4, bottom: 4
      })
      .clip(false)
    }
    .width(this.viewportOutsetVp > 0 ? `calc(100% + ${this.viewportOutsetVp * 2}vp)` : '100%')
    .height(this.isManuscriptMode ? MANUSCRIPT_COMPOSER_TOOLBAR_HEIGHT : 44)
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .fadingEdge(!this.isManuscriptMode, { fadingEdgeLength: LengthMetrics.vp(18) })
    .clipContent(new RectShape({
      width: '100%',
      height: this.isManuscriptMode ? MANUSCRIPT_COMPOSER_TOOLBAR_HEIGHT : 68
    }).offset({ x: 0, y: this.isManuscriptMode ? 0 : -12 }))
    .clip(false)
    .margin({
      left: -this.viewportOutsetVp, right: -this.viewportOutsetVp,
      bottom: this.isManuscriptMode ? 6 : 4
    })
  }

  @Builder
  private QuickActionImmersiveButton($$: QuickActionOptions) {
    Stack() {
      InteractiveMaterialButton({
        surfaceWidth: 36,
        surfaceHeight: 36,
        buttonType: ButtonType.Circle,
        colorInvert: this.invertToolbarColors,
        applyShadow: false,
        onActivate: $$.onActivate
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
        colorInvert: this.invertToolbarColors,
        applyShadow: false,
        onActivate: () => {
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
    if (this.isManuscriptMode) {
      Stack({ alignContent: Alignment.Center }) {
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
          this.showReasoningPanel = true
        })
      }
      .width(this.getReasoningChipWidth())
      .height(this.getToolbarChipBarHeight())
      .backgroundColor(Color.Transparent)
      .borderRadius(this.getToolbarChipBarHeight() / 2)
      .border({
        width: { bottom: 1 },
        color: this.isReasoningEnabled() ? this.manuscriptAccentDeep : this.manuscriptAccent
      })
      .bindSheet($$this.showReasoningPanel, this.ReasoningSliderSheet(), {
        height: SheetSize.FIT_CONTENT,
        dragBar: true,
        showClose: false,
        backgroundColor: Color.Transparent,
        systemMaterial: new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.REGULAR
        }),
        preferType: SheetType.BOTTOM,
        onDisappear: (): void => {
          this.showReasoningPanel = false
        }
      })
    } else {
      Stack() {
        InteractiveMaterialButton({
          surfaceWidth: this.getReasoningChipWidth(),
          surfaceHeight: this.getToolbarChipBarHeight(),
          applyShadow: !shouldUseWrappedMaterial(),
          onActivate: () => {
            this.showReasoningPanel = true
          }
        }) {
          this.ReasoningChipContent()
        }
      }
      .width(this.getReasoningChipWidth())
      .height(this.getToolbarChipBarHeight())
      .clip(false)
      .bindSheet($$this.showReasoningPanel, this.ReasoningSliderSheet(), {
        height: SheetSize.FIT_CONTENT,
        dragBar: true,
        showClose: false,
        backgroundColor: Color.Transparent,
        systemMaterial: new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.REGULAR
        }),
        preferType: SheetType.BOTTOM,
        onDisappear: (): void => {
          this.showReasoningPanel = false
        }
      })
    }
  }

  @Builder
  private ReasoningChipContent() {
    Row() {
      SymbolGlyph($r('sys.symbol.lightbulb'))
        .fontSize(16)
        .fontColor([this.getChipForegroundColor(this.isReasoningEnabled())])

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
        .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '')
        .fontSize(this.isManuscriptMode ? 11 : 13)
        .fontColor(this.getChipForegroundColor(this.isReasoningEnabled()))
        .fontWeight(this.isReasoningEnabled() ? FontWeight.Medium : FontWeight.Regular)
        .maxLines(1)
        .flexShrink(0)
        .margin({ left: 4 })

      SymbolGlyph($r('sys.symbol.chevron_up'))
        .fontSize(12)
        .fontColor([this.getChipForegroundColor(this.isReasoningEnabled())])
        .margin({ left: 2 })
        .rotate({ angle: this.showReasoningPanel ? 180 : 0 })
        .animation({ duration: 200, curve: Curve.EaseInOut })
    }
    .width(this.getReasoningChipWidth())
    .height(this.getToolbarChipBarHeight())
    .padding({ left: 8, right: 6 })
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
          colorInvert: this.invertToolbarColors,
          isEnabled: this.knowledgeAvailable,
          accessibilityLabel: this.knowledgeAccessibilityLabel,
          applyShadow: false,
          onActivate: () => {
            if (this.knowledgeAvailable) {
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
        .onClick(onOpen)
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
        colorInvert: this.invertToolbarColors,
        applyShadow: false,
        onActivate: onOpen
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

  private supportsEffortLevels(): boolean {
    return this.reasoningControlMode === ReasoningControlMode.EFFORT
  }

  private supportsLowHighMaxLevels(): boolean {
    return this.reasoningControlMode === ReasoningControlMode.LOW_HIGH_MAX
  }

  // 按当前控制模式返回有序的可选推理级别（用于滑块分档）
  private getReasoningLevelOptions(): ReasoningLevel[] {
    const options: ReasoningLevel[] = [ReasoningLevel.OFF, ReasoningLevel.AUTO]
    if (this.supportsEffortLevels()) {
      options.push(ReasoningLevel.LOW)
      options.push(ReasoningLevel.MEDIUM)
      options.push(ReasoningLevel.HIGH)
      if (this.reasoningXhighAvailable) {
        options.push(ReasoningLevel.XHIGH)
      }
    } else if (this.supportsLowHighMaxLevels()) {
      options.push(ReasoningLevel.LOW)
      options.push(ReasoningLevel.HIGH)
      if (this.reasoningXhighAvailable) {
        options.push(ReasoningLevel.XHIGH)
      }
    }
    return options
  }

  private getReasoningLevelIndex(): number {
    const index = this.getReasoningLevelOptions().indexOf(this.reasoningLevel)
    return index < 0 ? 0 : index
  }

  private getReasoningTrackGradient(): LinearGradient {
    return new LinearGradient([
      { color: this.withAlpha(this.themePrimaryLight, '99'), offset: 0 },
      { color: this.withAlpha(this.themePrimary, 'CC'), offset: 1 }
    ])
  }

  private getReasoningLevelText(level: ReasoningLevel): ResourceStr {
    switch (level) {
      case ReasoningLevel.AUTO:
        return this.reasoningControlMode === ReasoningControlMode.LOW_HIGH_MAX
          ? $r('app.string.reasoning_level_provider_default') : $r('app.string.reasoning_level_auto')
      case ReasoningLevel.LOW:
        return $r('app.string.reasoning_level_low')
      case ReasoningLevel.MEDIUM:
        return $r('app.string.reasoning_level_medium')
      case ReasoningLevel.HIGH:
        return $r('app.string.reasoning_level_high')
      case ReasoningLevel.XHIGH:
        return $r('app.string.reasoning_level_xhigh')
      default:
        return $r('app.string.reasoning_level_off')
    }
  }

  @Builder
  private ReasoningSliderSheet() {
    Column() {
      ImmersiveSheetHeader({
        title: $r('app.string.chat_toolbar_reasoning'),
        onLeadingClick: (): void => {
          this.showReasoningPanel = false
        }
      })

      Column() {
        this.ReasoningSliderContent()
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 12 })
    }
    .width('100%')
    .backgroundColor(Color.Transparent)
  }

  @Builder
  private ReasoningSliderContent() {
    Column() {
      Row() {
        SymbolGlyph($r('sys.symbol.lightbulb'))
          .fontSize(16)
          .fontColor([this.themePrimary])

        Text($r('app.string.chat_toolbar_reasoning'))
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .fontWeight(FontWeight.Medium)
          .margin({ left: 6 })

        Blank()

        Text(this.getReasoningLevelText(this.reasoningLevel))
          .fontSize(13)
          .fontColor(this.themePrimary)
          .fontWeight(FontWeight.Medium)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Slider({
        value: this.getReasoningLevelIndex(),
        min: 0,
        max: this.getReasoningLevelOptions().length - 1,
        step: 1,
        style: SliderStyle.InSet,
        direction: Axis.Horizontal
      })
        .width('100%')
        .trackColor(this.withAlpha(this.themeAiBubble, '66'))
        .trackThickness(20)
        .blockSize({ width: 40, height: 40 })
        .blockColor(Color.Transparent)
        .blockBorderColor(Color.Transparent)
        .blockBorderWidth(0)
        .selectedColor(this.getReasoningTrackGradient())
        .systemMaterial(new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.ULTRA_THIN
        }))
        .margin({ top: 8, bottom: 4 })
        .onChange((value: number, mode: SliderChangeMode) => {
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click ||
            mode === SliderChangeMode.Moving) {
            const options = this.getReasoningLevelOptions()
            const index = Math.round(value)
            const clamped = index < 0 ? 0 : (index >= options.length ? options.length - 1 : index)
            const next = options[clamped]
            if (next !== this.reasoningLevel) {
              this.onReasoningLevelChange(next)
            }
          }
        })

      Row() {
        ForEach(this.getReasoningLevelOptions(), (level: ReasoningLevel) => {
          Text(this.getReasoningLevelText(level))
            .fontSize(11)
            .fontColor(level === this.reasoningLevel
              ? this.themePrimary : $r('app.color.text_secondary'))
            .fontWeight(level === this.reasoningLevel ? FontWeight.Medium : FontWeight.Regular)
            .constraintSize({ minWidth: 40 })
            .flexShrink(0)
            .textAlign(TextAlign.Center)
            .maxLines(1)
        })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
    }
    .width('100%')
    .constraintSize({ maxWidth: 560 })
    .padding({ left: 20, right: 20, top: 10, bottom: 16 })
    .justifyContent(FlexAlign.Center)
  }
}
