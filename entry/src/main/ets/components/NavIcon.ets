import {
  NavIconKey,
  resolveNavIconAnimDurationMs,
  resolveNavIconResource
} from '../config/NavIconConfig'
import {
  getAppUiState,
  getNavIconEntryPlayDelayMs,
  getNavIconEpochPlayDelayMs
} from '../state/AppUiState'
import { NavIconGpuAnimated } from './NavIconGpuRenderer'

const GPU_SETTLE_BUFFER_MS: number = 60

@ComponentV2
export struct NavIcon {
  @Require @Param iconKey: NavIconKey
  @Param iconSize: number = 22
  @Param active: boolean = false
  @Param busy: boolean = false
  @Param white: boolean = false
  @Param animated: boolean = true
  @Param syncWithEntryPlayEpoch: boolean = true
  @Param playOnMount: boolean = false
  @Param playTick: number = 0

  @Local private isPlaying: boolean = false
  @Local private playingAsBusy: boolean = false
  @Local private activeRunId: number = 0
  private startTimer: number = -1
  private settleTimer: number = -1
  private busyStartedAtMs: number = 0
  private wasActive: boolean = false
  private handledPlayTick: number = 0

  @Computed
  private get reduceMotion(): boolean {
    return getAppUiState().reduceMotion
  }

  @Computed
  private get animatedIconsEnabled(): boolean {
    return getAppUiState().animatedIconsEnabled
  }

  @Computed
  private get playEpoch(): number {
    return getAppUiState().navIconPlayEpoch
  }

  @Computed
  private get appInBackground(): boolean {
    return getAppUiState().appInBackground
  }

  private get motionBlocked(): boolean {
    return !this.animated || !this.animatedIconsEnabled || this.reduceMotion || this.appInBackground
  }

  aboutToAppear(): void {
    this.wasActive = this.active
    this.handledPlayTick = this.playTick
    this.isPlaying = false
    this.playingAsBusy = false
    if (!this.motionBlocked) {
      if (this.busy) {
        this.beginBusyPlayback()
      } else if (this.playOnMount || !this.syncWithEntryPlayEpoch) {
        this.schedulePlayOnce(this.playOnMount ? 16 : 60)
      } else {
        const entryDelay = getNavIconEntryPlayDelayMs()
        if (entryDelay >= 0) {
          this.schedulePlayOnce(entryDelay)
        }
      }
    }
  }

  aboutToDisappear(): void {
    this.clearTimers()
  }

  @Monitor('reduceMotion')
  onReduceMotionChanged(): void {
    if (this.reduceMotion) {
      this.stopPlayback()
    }
  }

  @Monitor('playEpoch')
  onPlayEpochChanged(): void {
    if (!this.syncWithEntryPlayEpoch || this.busy) {
      return
    }
    if (!this.motionBlocked) {
      this.schedulePlayOnce(getNavIconEpochPlayDelayMs())
    }
  }

  @Monitor('active')
  onActiveChanged(): void {
    const becameActive = this.active && !this.wasActive
    this.wasActive = this.active
    if (becameActive && !this.motionBlocked && !this.busy) {
      this.schedulePlayOnce(16)
    }
  }

  @Monitor('busy')
  onBusyChanged(): void {
    if (this.motionBlocked) {
      this.stopPlayback()
      return
    }
    if (this.busy) {
      this.beginBusyPlayback()
    } else if (this.isPlaying && this.playingAsBusy) {
      // 异步任务很快结束时，等待当前这一轮动效播完再切回静态，避免刚起播一瞬间就被生硬掐断。
      this.clearTimers()
      const durationMs = resolveNavIconAnimDurationMs(this.iconKey)
      const elapsed = this.busyStartedAtMs > 0 ? Math.max(0, Date.now() - this.busyStartedAtMs) : 0
      const remainingMs = elapsed < durationMs
        ? (durationMs - elapsed)
        : (durationMs - (elapsed % durationMs))
      this.settleTimer = setTimeout((): void => {
        this.settleTimer = -1
        if (!this.busy) {
          this.isPlaying = false
          this.playingAsBusy = false
        }
      }, remainingMs + GPU_SETTLE_BUFFER_MS)
    } else {
      this.stopPlayback()
    }
  }

  @Monitor('playTick')
  onPlayTickChanged(): void {
    if (this.playTick <= 0 || this.playTick === this.handledPlayTick) {
      return
    }
    this.handledPlayTick = this.playTick
    if (!this.motionBlocked && !this.busy) {
      this.schedulePlayOnce(16)
    }
  }

  @Monitor('animatedIconsEnabled')
  onAnimatedIconsEnabledChanged(): void {
    if (this.motionBlocked) {
      this.stopPlayback()
    } else if (this.busy) {
      this.beginBusyPlayback()
    }
  }

  @Monitor('appInBackground')
  onAppBackgroundChanged(): void {
    if (this.appInBackground) {
      this.stopPlayback()
    } else if (this.busy && !this.motionBlocked) {
      this.beginBusyPlayback()
    }
  }

  private clearStartTimer(): void {
    if (this.startTimer !== -1) {
      clearTimeout(this.startTimer)
      this.startTimer = -1
    }
  }

  private clearSettleTimer(): void {
    if (this.settleTimer !== -1) {
      clearTimeout(this.settleTimer)
      this.settleTimer = -1
    }
  }

  private clearTimers(): void {
    this.clearStartTimer()
    this.clearSettleTimer()
  }

  private stopPlayback(): void {
    this.clearTimers()
    this.isPlaying = false
    this.playingAsBusy = false
  }

  private beginBusyPlayback(): void {
    this.clearTimers()
    if (this.isPlaying && this.playingAsBusy) {
      return
    }
    this.busyStartedAtMs = Date.now()
    this.activeRunId += 1
    this.playingAsBusy = true
    this.isPlaying = true
  }

  private schedulePlayOnce(delayMs: number): void {
    this.clearTimers()
    this.isPlaying = false
    this.playingAsBusy = false
    if (this.motionBlocked) {
      return
    }
    this.startTimer = setTimeout((): void => {
      this.startTimer = -1
      this.beginPlaybackNow()
    }, delayMs)
  }

  private beginPlaybackNow(): void {
    if (this.motionBlocked || this.busy) {
      return
    }
    this.activeRunId += 1
    this.playingAsBusy = false
    this.isPlaying = true
    const durationMs = resolveNavIconAnimDurationMs(this.iconKey)
    this.settleTimer = setTimeout((): void => {
      this.settleTimer = -1
      if (!this.busy) {
        this.isPlaying = false
        this.playingAsBusy = false
      }
    }, durationMs + GPU_SETTLE_BUFFER_MS)
  }

  build() {
    Stack() {
      if (this.isPlaying) {
        NavIconGpuAnimated({
          iconKey: this.iconKey,
          runId: this.activeRunId,
          iconSize: this.iconSize,
          active: this.active,
          busy: this.playingAsBusy,
          white: this.white
        })
      } else {
        ForEach([`${this.iconKey}:${this.white ? 'w' : (this.active ? 'a' : 'n')}:${getAppUiState().isDarkMode ? 'd' : 'l'}`], (_key: string) => {
          Image(resolveNavIconResource(this.iconKey, this.active, this.white))
            .width(this.iconSize)
            .height(this.iconSize)
            .objectFit(ImageFit.Contain)
            .syncLoad(true)
            .draggable(false)
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
        }, (key: string) => key)
      }
    }
    .width(this.iconSize)
    .height(this.iconSize)
    .clip(false)
    .flexShrink(0)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }
}
