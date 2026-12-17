/**
 * 思考条与合并栏共用的状态指示：26 态动态图标 + 家族文字/点/进度条/光标动效 + 详情后缀。
 *
 * 按 `agent-status.css` 七大家族精确还原标签动效：
 * - Reasoning (`THINK`)：文字流光扫过 + 波浪跳跃三点（`compacting` 附带字距压缩）
 * - Looking things up (`FIND`)：蓝色检索命中高亮带扫过文字背景 + 依次点亮三点
 * - Running tools (`ACT`)：青色硬步进计数三点 + 底部往返穿梭进度条
 * - Making things (`MAKE`)：逐点打出 + 闪烁粉红光标
 * - Waiting on you (`WAIT`)：整行平缓呼吸（`approval` 不带省略号）
 * - General (`PULSE`)：三色（紫/青/粉）波浪跳跃三点
 * - Outcomes (`END`)：静默无点，图标一次性入场后定格
 */

import { curves } from '@kit.ArkUI'
import { accessibility } from '@kit.AccessibilityKit'
import {
  AgentStatusFamily,
  AgentStatusKey,
  isAgentStatusOutcome,
  isAgentStatusWaiting,
  resolveAgentStatusAccentHex,
  resolveAgentStatusFamily
} from '../config/AgentStatusConfig'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { VisualEffectsMode } from '../models/ThemeColors'
import { AgentStatusIcon } from './AgentStatusIcon'
import {
  AgentStatusSearchHighlight,
  AgentStatusTrailingMotion
} from './AgentStatusMotionEffects'
import { ExecutionWritingIcon } from './ExecutionWritingIcon'
import { statusPulseDots } from './TypingDots'

const SWEEP_PERIOD: number = 96
const SWEEP_START_OFFSET: number = -SWEEP_PERIOD
const SWEEP_END_OFFSET: number = 0
const STATUS_ICON_SIZE: number = 15
const AGENT_STATUS_ICON_SIZE: number = 16

@ComponentV2
export struct ThinkingStatusIndicator {
  @Param isActive: boolean = false
  @Param showReasoningMotion: boolean = false
  @Param label: ResourceStr | undefined = undefined
  @Param detailText: string = ''
  @Param showWritingIcon: boolean = false
  @Param inactiveColor: ResourceColor | undefined = undefined
  @Param fullWidth: boolean = false
  @Param statusKey: AgentStatusKey | undefined = undefined
  @Param animateIcon: boolean = false
  @Param playOutcomeAnimation: boolean = false
  @Param playOnceOnAppear: boolean = false

  @Local private reduceMotion: boolean = false
  @Local private sweepOffset: number = SWEEP_START_OFFSET
  @Local private contentWidth: number = 0
  @Local private highlightWordWidth: number = 0
  @Local private breatheOpacity: number = 1.0
  @Local private compactLetterSpacing: number = 0
  @Local private swapOffsetY: number = 0
  @Local private swapOpacity: number = 1.0
  @Local private iconPopScale: number = 1.0

  private animationStarted: boolean = false
  private startTimer: number = -1
  private breatheStarted: boolean = false
  private squeezeStarted: boolean = false
  private lastTrackedStatusKey: string = ''

  private readonly onReducedMotionChange = (enabled: boolean): void => {
    this.reduceMotion = enabled
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get family(): AgentStatusFamily {
    return this.statusKey !== undefined
      ? resolveAgentStatusFamily(this.statusKey)
      : AgentStatusFamily.THINK
  }

  private get activeColorHex(): string {
    if (!this.isManuscriptMode && this.statusKey !== undefined) {
      const familyHex = resolveAgentStatusAccentHex(this.statusKey, this.isDarkMode)
      if (familyHex !== '') {
        return familyHex
      }
    }
    return this.themePrimary
  }

  private get motionAllowed(): boolean {
    return !this.reduceMotion && getAppUiState().animatedIconsEnabled && !getAppUiState().appInBackground
  }

  @Computed
  private get animationEnabled(): boolean {
    if (!this.isActive || !this.motionAllowed) {
      return false
    }
    if (this.statusKey !== undefined) {
      return this.family === AgentStatusFamily.THINK || this.family === AgentStatusFamily.PULSE
    }
    return this.showReasoningMotion ? true : !this.isManuscriptMode
  }

  @Computed
  private get waitingBreatheEnabled(): boolean {
    return this.statusKey !== undefined &&
      this.family === AgentStatusFamily.WAIT &&
      (this.isActive || this.animateIcon) &&
      this.motionAllowed
  }

  @Computed
  private get compactSqueezeEnabled(): boolean {
    return this.statusKey === AgentStatusKey.COMPACTING &&
      this.isActive &&
      this.motionAllowed
  }

  private get isTrailingMotionActive(): boolean {
    if (this.statusKey === undefined) {
      return false
    }
    if (this.family === AgentStatusFamily.END || this.statusKey === AgentStatusKey.APPROVAL) {
      return false
    }
    return this.isActive || (this.family === AgentStatusFamily.WAIT && this.animateIcon)
  }

  private getAccentColor(): ResourceColor {
    if (this.isActive) {
      return this.activeColorHex
    }
    if (!this.isManuscriptMode && this.statusKey !== undefined) {
      if (isAgentStatusWaiting(this.statusKey) ||
        this.statusKey === AgentStatusKey.ISSUES ||
        this.statusKey === AgentStatusKey.FAILED) {
        const semanticHex = resolveAgentStatusAccentHex(this.statusKey, this.isDarkMode)
        if (semanticHex !== '') {
          return semanticHex
        }
      }
    }
    return this.inactiveColor ?? (this.isManuscriptMode ? this.themePrimary : $r('app.color.text_secondary'))
  }

  private getSweepWidth(): number {
    return SWEEP_PERIOD * Math.max(3, Math.ceil(this.contentWidth / SWEEP_PERIOD) + 1)
  }

  private getSweepBaseColor(): string {
    const baseHex = this.activeColorHex
    if (this.showReasoningMotion) {
      return withColorAlpha(baseHex, '99')
    }
    return withColorAlpha(baseHex, this.isDarkMode ? '75' : '6E')
  }

  private getSweepHighlightColor(): string {
    if (!this.isDarkMode) return this.activeColorHex
    return this.showReasoningMotion ? getAppUiState().themeTextPrimary : '#FFFFFF'
  }

  private getSweepColors(): Array<[ResourceColor, number]> {
    const base = this.getSweepBaseColor()
    const highlight = this.getSweepHighlightColor()
    const periods = this.getSweepWidth() / SWEEP_PERIOD
    const colors: Array<[ResourceColor, number]> = [[base, 0]]
    for (let index = 0; index < periods; index++) {
      colors.push([highlight, (index + 0.5) / periods])
      colors.push([base, (index + 1) / periods])
    }
    return colors
  }

  aboutToAppear(): void {
    this.reduceMotion = accessibility.isAnimationReduceEnabledSync()
    accessibility.onAnimationReduceStateChange(this.onReducedMotionChange)
    this.lastTrackedStatusKey = this.statusKey ?? ''
    this.syncAnimation()
    this.syncWaitingBreathe()
    this.syncCompactSqueeze()
  }

  aboutToDisappear(): void {
    accessibility.offAnimationReduceStateChange(this.onReducedMotionChange)
    this.stopAnimation()
    this.stopWaitingBreathe()
    this.stopCompactSqueeze()
  }

  @Monitor('animationEnabled')
  onActiveStateChange(): void {
    this.syncAnimation()
  }

  @Monitor('waitingBreatheEnabled')
  onWaitingBreatheChange(): void {
    this.syncWaitingBreathe()
  }

  @Monitor('compactSqueezeEnabled')
  onCompactSqueezeChange(): void {
    this.syncCompactSqueeze()
  }

  @Monitor('statusKey')
  onStatusKeyChange(): void {
    const nextKey = this.statusKey ?? ''
    if (nextKey === this.lastTrackedStatusKey) {
      return
    }
    const hadPrevious = this.lastTrackedStatusKey !== ''
    this.lastTrackedStatusKey = nextKey
    if (!hadPrevious || !this.motionAllowed || this.statusKey === undefined) {
      return
    }
    // 状态切换微动效：文字轻盈上浮，非结果态图标轻微弹入（as-rise + as-pop）
    this.swapOffsetY = 5
    this.swapOpacity = 0.25
    const shouldPopIcon = !isAgentStatusOutcome(this.statusKey)
    if (shouldPopIcon) {
      this.iconPopScale = 0.72
    }
    try {
      this.getUIContext().animateTo({
        duration: 280,
        curve: curves.cubicBezierCurve(0.2, 0.8, 0.2, 1)
      }, (): void => {
        this.swapOffsetY = 0
        this.swapOpacity = 1.0
      })
      if (shouldPopIcon) {
        this.getUIContext().animateTo({
          duration: 360,
          curve: curves.cubicBezierCurve(0.3, 1.35, 0.5, 1)
        }, (): void => {
          this.iconPopScale = 1.0
        })
      }
    } catch (_error) {
      this.swapOffsetY = 0
      this.swapOpacity = 1.0
      this.iconPopScale = 1.0
    }
  }

  private syncAnimation(): void {
    if (this.animationEnabled) {
      this.startAnimation()
      return
    }
    this.stopAnimation()
  }

  private syncWaitingBreathe(): void {
    if (this.waitingBreatheEnabled) {
      if (this.breatheStarted) {
        return
      }
      this.breatheStarted = true
      this.breatheOpacity = 1.0
      try {
        this.getUIContext().animateTo({
          duration: 1400,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        }, (): void => {
          this.breatheOpacity = 0.55
        })
      } catch (_error) {
      }
      return
    }
    this.stopWaitingBreathe()
  }

  private stopWaitingBreathe(): void {
    this.breatheStarted = false
    this.breatheOpacity = 1.0
  }

  private syncCompactSqueeze(): void {
    if (this.compactSqueezeEnabled) {
      if (this.squeezeStarted) {
        return
      }
      this.squeezeStarted = true
      this.compactLetterSpacing = 0
      try {
        this.getUIContext().keyframeAnimateTo({ iterations: -1 }, [
          {
            duration: 840,
            curve: curves.cubicBezierCurve(0.5, 0, 0.3, 1),
            event: (): void => {
              this.compactLetterSpacing = -0.65
            }
          },
          {
            duration: 240,
            event: (): void => {
              this.compactLetterSpacing = -0.65
            }
          },
          {
            duration: 180,
            curve: Curve.EaseOut,
            event: (): void => {
              this.compactLetterSpacing = 0.2
            }
          },
          {
            duration: 280,
            curve: Curve.EaseInOut,
            event: (): void => {
              this.compactLetterSpacing = 0
            }
          },
          {
            duration: 860,
            event: (): void => {
              this.compactLetterSpacing = 0
            }
          }
        ])
      } catch (_error) {
      }
      return
    }
    this.stopCompactSqueeze()
  }

  private stopCompactSqueeze(): void {
    this.squeezeStarted = false
    this.compactLetterSpacing = 0
  }

  private startAnimation(): void {
    if (this.animationStarted) {
      return
    }
    this.animationStarted = true
    this.sweepOffset = SWEEP_START_OFFSET
    this.startTimer = setTimeout(() => {
      this.startTimer = -1
      if (!this.animationStarted) {
        return
      }
      try {
        const context = this.getUIContext()
        if (this.showReasoningMotion) {
          context.keyframeAnimateTo({ iterations: -1 }, [
            { duration: 450, event: () => { this.sweepOffset = SWEEP_START_OFFSET } },
            { duration: 2100, curve: curves.cubicBezierCurve(0.714, 0.121, 0.211, 0.888),
              event: () => { this.sweepOffset = SWEEP_END_OFFSET } },
            { duration: 450, event: () => { this.sweepOffset = SWEEP_END_OFFSET } }
          ])
          return
        }
        context.keyframeAnimateTo({ iterations: -1 }, [
          { duration: 240, event: (): void => { this.sweepOffset = SWEEP_START_OFFSET } },
          {
            duration: 1520,
            curve: curves.cubicBezierCurve(0.45, 0.05, 0.25, 0.95),
            event: (): void => { this.sweepOffset = SWEEP_END_OFFSET }
          },
          { duration: 220, event: (): void => { this.sweepOffset = SWEEP_END_OFFSET } }
        ])
      } catch (_error) {
      }
    }, 0)
  }

  private stopAnimation(): void {
    this.animationStarted = false
    if (this.startTimer !== -1) {
      clearTimeout(this.startTimer)
      this.startTimer = -1
    }
    this.sweepOffset = SWEEP_START_OFFSET
  }

  @Builder
  private LabelWord() {
    Text(this.label ?? (this.isActive ? $r('app.string.reasoning_thinking') : $r('app.string.reasoning_process')))
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.getAccentColor())
      .letterSpacing(this.compactLetterSpacing)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .flexShrink(1)
  }

  @Builder
  private ShimmeredLabelWord() {
    Row() {
      this.LabelWord()

      Row()
        .width(this.getSweepWidth())
        .height('100%')
        .position({ x: 0, y: 0 })
        .translate({ x: this.sweepOffset })
        .linearGradient({ angle: 90, colors: this.getSweepColors() })
        .blendMode(BlendMode.SRC_IN)
    }
    .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
    .onSizeChange((_oldSize: SizeOptions, size: SizeOptions): void => {
      const width = Number(size.width)
      if (Number.isFinite(width) && width > 0 && Math.abs(width - this.contentWidth) > 0.1) {
        this.contentWidth = width
      }
    })
  }

  @Builder
  private SearchHighlightedWord() {
    Row() {
      if (this.highlightWordWidth > 0) {
        AgentStatusSearchHighlight({
          tintHex: this.activeColorHex,
          reduceMotion: this.reduceMotion
        })
          .width(this.highlightWordWidth)
          .height('100%')
          .position({ x: 0, y: 0 })
      }
      this.LabelWord()
    }
    .padding({ left: 2, right: 2, top: 1, bottom: 1 })
    .borderRadius(4)
    .clip(true)
    .onSizeChange((_oldSize: SizeOptions, size: SizeOptions): void => {
      const w = Number(size.width)
      if (Number.isFinite(w) && w > 0 && Math.abs(w - this.highlightWordWidth) > 0.5) {
        this.highlightWordWidth = w
      }
    })
  }

  @Builder
  private StatusTextLine() {
    Row() {
      if (this.animationEnabled) {
        this.ShimmeredLabelWord()
      } else if (this.isActive && this.family === AgentStatusFamily.FIND && !this.isManuscriptMode) {
        this.SearchHighlightedWord()
      } else {
        this.LabelWord()
      }

      if (this.statusKey !== undefined && this.isTrailingMotionActive) {
        AgentStatusTrailingMotion({
          statusKey: this.statusKey,
          active: true,
          tint: this.getAccentColor(),
          fontSize: 13,
          reduceMotion: this.reduceMotion
        })
      }

      if (this.detailText !== '') {
        Text(this.detailText)
          .fontSize(12)
          .fontWeight(FontWeight.Regular)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
          .margin({ left: 5 })
      }
    }
    .alignItems(VerticalAlign.Center)
    .layoutWeight(this.fullWidth ? 1 : 0)
    .flexShrink(this.fullWidth ? 0 : 1)
    .opacity(this.waitingBreatheEnabled ? this.breatheOpacity : this.swapOpacity)
    .translate({ y: this.swapOffsetY })
  }

  @Builder
  private LegacyThinkingContent() {
    Row() {
      if (this.showWritingIcon) {
        ExecutionWritingIcon({ isActive: this.isActive, tint: this.getAccentColor() })
      } else {
        SymbolGlyph($r('sys.symbol.AI_deep_thinking'))
          .fontSize(STATUS_ICON_SIZE)
          .width(STATUS_ICON_SIZE)
          .height(STATUS_ICON_SIZE)
          .fontColor([this.getAccentColor()])
          .flexShrink(0)
      }

      Text(this.label ?? (this.isActive ? $r('app.string.reasoning_thinking') : $r('app.string.reasoning_process')))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.getAccentColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(this.fullWidth ? 1 : 0)
        .flexShrink(this.fullWidth ? 0 : 1)
        .margin({ left: 6 })
      if (this.animationEnabled && this.showReasoningMotion) {
        statusPulseDots(5)
      }
    }
    .width(this.fullWidth ? '100%' : undefined)
    .alignItems(VerticalAlign.Center)
  }

  build() {
    if (this.statusKey !== undefined) {
      Row({ space: 6 }) {
        Row() {
          AgentStatusIcon({
            status: this.statusKey,
            animated: this.isActive || this.animateIcon,
            iconSize: AGENT_STATUS_ICON_SIZE,
            playOutcomeAnimation: this.playOutcomeAnimation,
            playOnceOnAppear: this.playOnceOnAppear
          })
        }
        .scale({ x: this.iconPopScale, y: this.iconPopScale })
        .flexShrink(0)

        this.StatusTextLine()
      }
      .width(this.fullWidth ? '100%' : undefined)
      .alignItems(VerticalAlign.Center)
    } else if (this.animationEnabled) {
      Row() {
        this.LegacyThinkingContent()

        Row()
          .width(this.getSweepWidth())
          .height('100%')
          .position({ x: 0, y: 0 })
          .translate({ x: this.sweepOffset })
          .linearGradient({ angle: 90, colors: this.getSweepColors() })
          .blendMode(BlendMode.SRC_IN)
      }
      .width(this.fullWidth ? '100%' : undefined)
      .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
      .onSizeChange((_oldSize: SizeOptions, size: SizeOptions): void => {
        const width = Number(size.width)
        if (Number.isFinite(width) && width > 0 && Math.abs(width - this.contentWidth) > 0.1) {
          this.contentWidth = width
        }
      })
    } else {
      this.LegacyThinkingContent()
    }
  }
}
