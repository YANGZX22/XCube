import { accessibility } from '@kit.AccessibilityKit'
import {
  AgentStatusKey,
  isAgentStatusOutcome,
  resolveAgentStatusIconResource
} from '../config/AgentStatusConfig'
import { getAppUiState } from '../state/AppUiState'

const OUTCOME_SETTLE_DELAY_MS: number = 950

/**
 * HarmonyOS SVG2 SMIL dynamic status icon component.
 *
 * Uses `ForEach([this.imageKey])` to cleanly recreate the native `Image` node whenever the
 * status, motion state, or light/dark mode changes so previous SMIL animations are released
 * and light/dark media qualifiers refresh immediately.
 *
 * One-shot outcome icons settle back to their pure static SVG after playing once so the final
 * frame is always complete and no finished SMIL animator remains alive.
 */
@ComponentV2
export struct AgentStatusIcon {
  @Require @Param status: AgentStatusKey
  @Param animated: boolean = false
  @Param iconSize: number = 16
  @Param playOutcomeAnimation: boolean = false
  @Local private reduceMotion: boolean = false
  @Local private outcomeSettled: boolean = false
  private settleTimer: number = -1

  private readonly onReducedMotionChange = (enabled: boolean): void => {
    this.reduceMotion = enabled
  }

  aboutToAppear(): void {
    this.reduceMotion = accessibility.isAnimationReduceEnabledSync()
    accessibility.onAnimationReduceStateChange(this.onReducedMotionChange)
    this.scheduleOutcomeSettleIfNeeded()
  }

  aboutToDisappear(): void {
    accessibility.offAnimationReduceStateChange(this.onReducedMotionChange)
    this.clearSettleTimer()
  }

  @Monitor('status', 'playOutcomeAnimation')
  onOutcomeTriggerChange(): void {
    this.outcomeSettled = false
    this.clearSettleTimer()
    this.scheduleOutcomeSettleIfNeeded()
  }

  private clearSettleTimer(): void {
    if (this.settleTimer !== -1) {
      clearTimeout(this.settleTimer)
      this.settleTimer = -1
    }
  }

  private scheduleOutcomeSettleIfNeeded(): void {
    if (!isAgentStatusOutcome(this.status) || !this.playOutcomeAnimation ||
      this.reduceMotion || getAppUiState().appInBackground) {
      return
    }
    this.settleTimer = setTimeout((): void => {
      this.settleTimer = -1
      this.outcomeSettled = true
    }, OUTCOME_SETTLE_DELAY_MS)
  }

  @Computed
  private get shouldAnimate(): boolean {
    if (this.reduceMotion || getAppUiState().appInBackground) {
      return false
    }
    if (isAgentStatusOutcome(this.status)) {
      return this.playOutcomeAnimation && !this.outcomeSettled
    }
    return this.animated
  }

  @Computed
  private get imageKey(): string {
    return `${this.status}:${this.shouldAnimate ? 'a' : 's'}:${getAppUiState().isDarkMode ? 'd' : 'l'}`
  }

  build() {
    ForEach([this.imageKey], (_key: string) => {
      Image(resolveAgentStatusIconResource(this.status, this.shouldAnimate))
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Contain)
        // 动态 SMIL 图标走 SVG2 管线；静态结束态图标走标准 Skia SVG 管线以确保多色与描边 100% 稳定。
        .supportSvg2(this.shouldAnimate)
        .syncLoad(true)
        .draggable(false)
        .flexShrink(0)
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')
    }, (key: string) => key)
  }
}
