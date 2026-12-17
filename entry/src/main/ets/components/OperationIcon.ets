import {
  OperationIconKind,
  resolveOperationAnimDurationMs,
  resolveOperationIconResource
} from '../config/OperationIconConfig'
import { getAppUiState } from '../state/AppUiState'
import { OperationIconGpuAnimated } from './OperationIconGpuRenderer'

const GPU_SETTLE_BUFFER_MS: number = 60

@ComponentV2
export struct OperationIcon {
  @Require @Param kind: OperationIconKind
  @Param iconSize: number = 20
  @Param white: boolean = false
  @Param busy: boolean = false
  @Param playOnAppear: boolean = true
  @Param playTick: number = 0

  @Local private isPlaying: boolean = false
  @Local private activeRunId: number = 0
  private startTimer: number = -1
  private settleTimer: number = -1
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
  private get appInBackground(): boolean {
    return getAppUiState().appInBackground
  }

  private get motionBlocked(): boolean {
    return !this.animatedIconsEnabled || this.reduceMotion || this.appInBackground
  }

  aboutToAppear(): void {
    this.handledPlayTick = this.playTick
    this.isPlaying = false
    if (!this.motionBlocked) {
      if (this.busy) {
        this.beginBusyPlayback()
      } else if (this.playOnAppear) {
        this.schedulePlayOnce(40)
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

  @Monitor('busy')
  onBusyChanged(): void {
    if (this.motionBlocked) {
      this.stopPlayback()
      return
    }
    if (this.busy) {
      this.beginBusyPlayback()
    } else {
      this.stopPlayback()
    }
  }

  @Monitor('kind')
  onKindChanged(): void {
    if (this.motionBlocked) {
      this.stopPlayback()
      return
    }
    if (this.busy) {
      this.beginBusyPlayback()
    } else if (this.playOnAppear) {
      this.schedulePlayOnce(40)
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
  }

  private beginBusyPlayback(): void {
    this.clearTimers()
    this.activeRunId += 1
    this.isPlaying = true
  }

  private schedulePlayOnce(delayMs: number): void {
    this.clearTimers()
    this.isPlaying = false
    if (this.motionBlocked) {
      return
    }
    this.startTimer = setTimeout((): void => {
      this.startTimer = -1
      this.beginPlayOnceNow()
    }, delayMs)
  }

  private beginPlayOnceNow(): void {
    if (this.motionBlocked || this.busy) {
      return
    }
    this.activeRunId += 1
    this.isPlaying = true
    const durationMs = resolveOperationAnimDurationMs(this.kind)
    this.settleTimer = setTimeout((): void => {
      this.settleTimer = -1
      if (!this.busy) {
        this.isPlaying = false
      }
    }, durationMs + GPU_SETTLE_BUFFER_MS)
  }

  build() {
    Stack() {
      if (this.isPlaying) {
        OperationIconGpuAnimated({
          kind: this.kind,
          runId: this.activeRunId,
          iconSize: this.iconSize,
          white: this.white,
          busy: this.busy
        })
      } else {
        ForEach([`${this.kind}:${this.white ? 'w' : 'c'}:${getAppUiState().isDarkMode ? 'd' : 'l'}`], (_key: string) => {
          Image(resolveOperationIconResource(this.kind, this.white))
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
