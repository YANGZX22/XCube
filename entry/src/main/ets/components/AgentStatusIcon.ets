import { accessibility } from '@kit.AccessibilityKit'
import {
  AgentStatusKey,
  isAgentStatusOutcome,
  resolveAgentStatusCycleDurationMs,
  resolveAgentStatusIconResource
} from '../config/AgentStatusConfig'
import { getAppUiState } from '../state/AppUiState'
import { AgentStatusGpuIcon } from './AgentStatusGpuRenderer'

const OUTCOME_SETTLE_BUFFER_MS: number = 120
// 在循环 SMIL 动画回绕到第 0 帧前预留 40ms 提前切换为静态结束态，避免定时器抖动导致闪回第一帧。
const CYCLE_WRAP_GUARD_MS: number = 40

/**
 * HarmonyOS SVG2 SMIL dynamic status icon component.
 *
 * Uses `ForEach([this.imageKey])` to cleanly recreate the native `Image` node whenever the
 * status, motion state, or light/dark mode changes so previous SMIL animations are released
 * and light/dark media qualifiers refresh immediately.
 *
 * Guarantees every started animation completes at least one full cycle (even if stopped
 * mid-cycle) and settles cleanly onto its animation end state.
 */
@ComponentV2
export struct AgentStatusIcon {
  @Require @Param status: AgentStatusKey
  @Param animated: boolean = false
  @Param iconSize: number = 16
  @Param playOutcomeAnimation: boolean = false
  @Param playOnceOnAppear: boolean = false
  @Local private reduceMotion: boolean = false
  @Local private outcomeSettled: boolean = false
  @Local private outcomePlaying: boolean = false
  @Local private finishingCycle: boolean = false
  @Local private playingOnceOnAppear: boolean = false
  private settleTimer: number = -1
  private cycleTimer: number = -1
  private cycleStartedAtMs: number = 0
  private hasSyncedActiveDecode: boolean = false
  private wasAnimated: boolean = false

  private readonly onReducedMotionChange = (enabled: boolean): void => {
    this.reduceMotion = enabled
    if (enabled) {
      this.stopAllPendingTimers()
    }
  }

  private get motionBlocked(): boolean {
    return this.reduceMotion || !getAppUiState().animatedIconsEnabled || getAppUiState().appInBackground
  }

  aboutToAppear(): void {
    this.reduceMotion = accessibility.isAnimationReduceEnabledSync()
    accessibility.onAnimationReduceStateChange(this.onReducedMotionChange)
    this.wasAnimated = this.animated
    if (isAgentStatusOutcome(this.status)) {
      this.scheduleOutcomeSettleIfNeeded(false)
    } else if (!this.motionBlocked) {
      if (this.animated) {
        this.cycleStartedAtMs = Date.now()
        this.hasSyncedActiveDecode = false
      } else if (this.playOnceOnAppear) {
        this.startPlayOnceCycle()
      }
    }
  }

  aboutToDisappear(): void {
    accessibility.offAnimationReduceStateChange(this.onReducedMotionChange)
    this.clearSettleTimer()
    this.clearCycleTimer()
  }

  @Monitor('status')
  onStatusChange(): void {
    this.stopAllPendingTimers()
    this.outcomeSettled = false
    this.outcomePlaying = false
    this.hasSyncedActiveDecode = false
    this.wasAnimated = this.animated
    if (isAgentStatusOutcome(this.status)) {
      this.scheduleOutcomeSettleIfNeeded(false)
    } else if (!this.motionBlocked) {
      if (this.animated) {
        this.cycleStartedAtMs = Date.now()
      } else if (this.playOnceOnAppear) {
        this.startPlayOnceCycle()
      }
    }
  }

  @Monitor('playOutcomeAnimation')
  onOutcomeTriggerChange(): void {
    if (!isAgentStatusOutcome(this.status)) {
      return
    }
    if (!this.playOutcomeAnimation) {
      // 如果结果动画已经开始播放，继续播完当前完整动画，不中途截断。
      return
    }
    this.outcomeSettled = false
    this.hasSyncedActiveDecode = false
    this.clearSettleTimer()
    this.scheduleOutcomeSettleIfNeeded(false)
  }

  @Monitor('animated')
  onAnimatedChange(): void {
    if (isAgentStatusOutcome(this.status)) {
      this.wasAnimated = this.animated
      return
    }
    const previousAnimated = this.wasAnimated
    this.wasAnimated = this.animated
    if (this.motionBlocked) {
      this.stopAllPendingTimers()
      return
    }
    if (this.animated) {
      this.playingOnceOnAppear = false
      this.clearCycleTimer()
      this.finishingCycle = false
      if (!previousAnimated && this.cycleStartedAtMs === 0) {
        this.cycleStartedAtMs = Date.now()
        this.hasSyncedActiveDecode = false
      }
      return
    }
    if (previousAnimated) {
      this.finishCurrentCycle()
    }
  }

  private clearSettleTimer(): void {
    if (this.settleTimer !== -1) {
      clearTimeout(this.settleTimer)
      this.settleTimer = -1
    }
  }

  private clearCycleTimer(): void {
    if (this.cycleTimer !== -1) {
      clearTimeout(this.cycleTimer)
      this.cycleTimer = -1
    }
  }

  private stopAllPendingTimers(): void {
    this.clearSettleTimer()
    this.clearCycleTimer()
    this.finishingCycle = false
    this.outcomePlaying = false
    this.playingOnceOnAppear = false
    this.hasSyncedActiveDecode = false
    this.cycleStartedAtMs = 0
  }

  private startPlayOnceCycle(): void {
    if (this.motionBlocked) {
      return
    }
    this.clearCycleTimer()
    this.playingOnceOnAppear = true
    this.finishingCycle = true
    this.cycleStartedAtMs = Date.now()
    this.hasSyncedActiveDecode = false
    const cycleMs = resolveAgentStatusCycleDurationMs(this.status)
    this.cycleTimer = setTimeout((): void => {
      this.cycleTimer = -1
      this.playingOnceOnAppear = false
      this.finishingCycle = false
      this.hasSyncedActiveDecode = false
      this.cycleStartedAtMs = 0
    }, cycleMs + OUTCOME_SETTLE_BUFFER_MS)
  }

  private finishCurrentCycle(): void {
    this.clearCycleTimer()
    const cycleMs = resolveAgentStatusCycleDurationMs(this.status)
    const elapsed = this.cycleStartedAtMs > 0 ? Math.max(0, Date.now() - this.cycleStartedAtMs) : 0
    const targetCycleCount = elapsed < cycleMs ? 1 : Math.floor(elapsed / cycleMs) + 1
    const targetEndMs = targetCycleCount * cycleMs - CYCLE_WRAP_GUARD_MS
    const remainingMs = Math.max(0, targetEndMs - elapsed)
    if (remainingMs === 0) {
      this.finishingCycle = false
      this.hasSyncedActiveDecode = false
      this.cycleStartedAtMs = 0
      return
    }
    this.finishingCycle = true
    this.cycleTimer = setTimeout((): void => {
      this.cycleTimer = -1
      this.finishingCycle = false
      this.hasSyncedActiveDecode = false
      this.cycleStartedAtMs = 0
    }, remainingMs)
  }

  private scheduleOutcomeSettleIfNeeded(fromDecodeComplete: boolean): void {
    if (!isAgentStatusOutcome(this.status) || this.motionBlocked) {
      return
    }
    if (!this.playOutcomeAnimation && !this.playOnceOnAppear && !this.outcomePlaying) {
      return
    }
    this.outcomePlaying = true
    this.clearSettleTimer()
    const delayMs = resolveAgentStatusCycleDurationMs(this.status) + (fromDecodeComplete ? 60 : OUTCOME_SETTLE_BUFFER_MS)
    this.settleTimer = setTimeout((): void => {
      this.settleTimer = -1
      this.outcomePlaying = false
      this.outcomeSettled = true
      this.hasSyncedActiveDecode = false
    }, delayMs)
  }

  private handleActiveImageComplete(): void {
    if (!this.shouldAnimate || this.hasSyncedActiveDecode || this.motionBlocked) {
      return
    }
    this.hasSyncedActiveDecode = true
    const now = Date.now()
    this.cycleStartedAtMs = now
    if (isAgentStatusOutcome(this.status)) {
      this.scheduleOutcomeSettleIfNeeded(true)
      return
    }
    if (this.playingOnceOnAppear && this.finishingCycle) {
      this.clearCycleTimer()
      const cycleMs = resolveAgentStatusCycleDurationMs(this.status)
      const settleDelayMs = Math.max(0, cycleMs - CYCLE_WRAP_GUARD_MS)
      this.cycleTimer = setTimeout((): void => {
        this.cycleTimer = -1
        this.playingOnceOnAppear = false
        this.finishingCycle = false
        this.hasSyncedActiveDecode = false
        this.cycleStartedAtMs = 0
      }, settleDelayMs)
    } else if (!this.animated && this.finishingCycle) {
      this.finishCurrentCycle()
    }
  }

  @Computed
  private get shouldAnimate(): boolean {
    if (this.motionBlocked) {
      return false
    }
    if (isAgentStatusOutcome(this.status)) {
      return (this.playOutcomeAnimation || this.playOnceOnAppear || this.outcomePlaying) && !this.outcomeSettled
    }
    return this.animated || this.finishingCycle
  }

  @Computed
  private get isSingleShotGpuPlayback(): boolean {
    return isAgentStatusOutcome(this.status) || this.playingOnceOnAppear
  }

  @Computed
  private get imageKey(): string {
    return `${this.status}:s:${getAppUiState().isDarkMode ? 'd' : 'l'}`
  }

  build() {
    if (this.shouldAnimate) {
      AgentStatusGpuIcon({
        status: this.status,
        iconSize: this.iconSize,
        iterations: this.isSingleShotGpuPlayback ? 1 : -1
      })
    } else {
      ForEach([this.imageKey], (_key: string) => {
        Image(resolveAgentStatusIconResource(this.status, false))
          .width(this.iconSize)
          .height(this.iconSize)
          .objectFit(ImageFit.Contain)
          .syncLoad(true)
          .draggable(false)
          .flexShrink(0)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
      }, (key: string) => key)
    }
  }
}
