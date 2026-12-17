import { accessibility } from '@kit.AccessibilityKit'
import {
  isSubAgentAvatarOutcome,
  resolveSubAgentAvatarCycleDurationMs,
  resolveSubAgentAvatarResource,
  SubAgentAvatarRole,
  SubAgentAvatarState
} from '../config/SubAgentAvatarConfig'
import { getAppUiState } from '../state/AppUiState'
import { SubAgentAvatarGpuIcon } from './SubAgentAvatarGpuRenderer'

const AVATAR_OUTCOME_SETTLE_BUFFER_MS: number = 120
const AVATAR_CYCLE_WRAP_GUARD_MS: number = 40

/**
 * HarmonyOS SVG2 SMIL animated sub-agent avatar component (`explorer` / `planner` /
 * `coder` / `reviewer` / `writer` × `idle` / `working` / `done` / `failed`).
 */
@ComponentV2
export struct SubAgentAvatarIcon {
  @Require @Param role: SubAgentAvatarRole
  @Require @Param state: SubAgentAvatarState
  @Param animated: boolean = false
  @Param iconSize: number = 32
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
    return this.reduceMotion || !getAppUiState().animatedIconsEnabled ||
      getAppUiState().appInBackground || this.state === SubAgentAvatarState.IDLE
  }

  aboutToAppear(): void {
    this.reduceMotion = accessibility.isAnimationReduceEnabledSync()
    accessibility.onAnimationReduceStateChange(this.onReducedMotionChange)
    this.wasAnimated = this.animated
    this.syncMotionForCurrentState()
  }

  aboutToDisappear(): void {
    accessibility.offAnimationReduceStateChange(this.onReducedMotionChange)
    this.clearSettleTimer()
    this.clearCycleTimer()
  }

  @Monitor('role', 'state')
  onAvatarKeyChange(): void {
    this.stopAllPendingTimers()
    this.outcomeSettled = false
    this.outcomePlaying = false
    this.hasSyncedActiveDecode = false
    this.wasAnimated = this.animated
    this.syncMotionForCurrentState()
  }

  @Monitor('playOutcomeAnimation')
  onOutcomeTriggerChange(): void {
    if (!isSubAgentAvatarOutcome(this.state) || !this.playOutcomeAnimation) {
      return
    }
    this.outcomeSettled = false
    this.hasSyncedActiveDecode = false
    this.clearSettleTimer()
    this.scheduleOutcomeSettleIfNeeded(false)
  }

  @Monitor('animated')
  onAnimatedChange(): void {
    if (isSubAgentAvatarOutcome(this.state)) {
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

  private syncMotionForCurrentState(): void {
    if (this.motionBlocked) {
      return
    }
    if (isSubAgentAvatarOutcome(this.state)) {
      this.scheduleOutcomeSettleIfNeeded(false)
      return
    }
    if (this.animated) {
      this.cycleStartedAtMs = Date.now()
      this.hasSyncedActiveDecode = false
    } else if (this.playOnceOnAppear) {
      this.startPlayOnceCycle()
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
    const cycleMs = resolveSubAgentAvatarCycleDurationMs(this.role, this.state)
    if (cycleMs <= 0) {
      return
    }
    this.clearCycleTimer()
    this.playingOnceOnAppear = true
    this.finishingCycle = true
    this.cycleStartedAtMs = Date.now()
    this.hasSyncedActiveDecode = false
    this.cycleTimer = setTimeout((): void => {
      this.cycleTimer = -1
      this.playingOnceOnAppear = false
      this.finishingCycle = false
      this.hasSyncedActiveDecode = false
      this.cycleStartedAtMs = 0
    }, cycleMs + AVATAR_OUTCOME_SETTLE_BUFFER_MS)
  }

  private finishCurrentCycle(): void {
    this.clearCycleTimer()
    const cycleMs = resolveSubAgentAvatarCycleDurationMs(this.role, this.state)
    if (cycleMs <= 0) {
      this.finishingCycle = false
      this.hasSyncedActiveDecode = false
      this.cycleStartedAtMs = 0
      return
    }
    const elapsed = this.cycleStartedAtMs > 0 ? Math.max(0, Date.now() - this.cycleStartedAtMs) : 0
    const targetCycleCount = elapsed < cycleMs ? 1 : Math.floor(elapsed / cycleMs) + 1
    const targetEndMs = targetCycleCount * cycleMs - AVATAR_CYCLE_WRAP_GUARD_MS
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
    if (!isSubAgentAvatarOutcome(this.state) || this.motionBlocked) {
      return
    }
    if (!this.playOutcomeAnimation && !this.playOnceOnAppear && !this.outcomePlaying) {
      return
    }
    this.outcomePlaying = true
    this.clearSettleTimer()
    const delayMs = resolveSubAgentAvatarCycleDurationMs(this.role, this.state) +
      (fromDecodeComplete ? 60 : AVATAR_OUTCOME_SETTLE_BUFFER_MS)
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
    this.cycleStartedAtMs = Date.now()
    if (isSubAgentAvatarOutcome(this.state)) {
      this.scheduleOutcomeSettleIfNeeded(true)
      return
    }
    if (this.playingOnceOnAppear && this.finishingCycle) {
      this.clearCycleTimer()
      const cycleMs = resolveSubAgentAvatarCycleDurationMs(this.role, this.state)
      const settleDelayMs = Math.max(0, cycleMs - AVATAR_CYCLE_WRAP_GUARD_MS)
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
    if (isSubAgentAvatarOutcome(this.state)) {
      return (this.playOutcomeAnimation || this.playOnceOnAppear || this.outcomePlaying) && !this.outcomeSettled
    }
    return this.animated || this.finishingCycle
  }

  @Computed
  private get isSingleShotGpuPlayback(): boolean {
    return isSubAgentAvatarOutcome(this.state) || this.playingOnceOnAppear
  }

  @Computed
  private get imageKey(): string {
    return `${this.role}:${this.state}:s:${getAppUiState().isDarkMode ? 'd' : 'l'}`
  }

  build() {
    if (this.shouldAnimate) {
      SubAgentAvatarGpuIcon({
        role: this.role,
        state: this.state,
        iconSize: this.iconSize,
        iterations: this.isSingleShotGpuPlayback ? 1 : -1
      })
    } else {
      ForEach([this.imageKey], (_key: string) => {
        Image(resolveSubAgentAvatarResource(this.role, this.state, false))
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
