import {
  resolveSettingsIconAnimDurationMs,
  resolveSettingsIconOpaqueTileHex,
  resolveSettingsIconResource,
  resolveSettingsIconTileColorHex,
  SettingsIconKey
} from '../config/SettingsIconConfig'
import {
  getAppUiState,
  getSettingsIconEntryPlayDelayMs,
  getSettingsIconEpochPlayDelayMs
} from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { SettingsIconGpuAnimated } from './SettingsIconGpuRenderer'

const GPU_SETTLE_BUFFER_MS: number = 60

@ComponentV2
export struct SettingsIcon {
  @Require @Param iconKey: SettingsIconKey
  @Param iconSize: number = 36
  @Param animated: boolean = true
  @Param syncWithListPlayEpoch: boolean = true
  @Param tapPlayTick: number = 0

  @Local private isPlaying: boolean = false
  @Local private activeRunId: number = 0
  private startTimer: number = -1
  private settleTimer: number = -1
  private handledTapPlayTick: number = 0

  @Computed
  private get reduceMotion(): boolean {
    return getAppUiState().reduceMotion
  }

  @Computed
  private get playEpoch(): number {
    return getAppUiState().settingsIconPlayEpoch
  }

  @Computed
  private get animatedIconsEnabled(): boolean {
    return getAppUiState().animatedIconsEnabled
  }

  @Computed
  private get appInBackground(): boolean {
    return getAppUiState().appInBackground
  }

  @Computed
  private get tileBackground(): string {
    const isDark = getAppUiState().isDarkMode
    const opaqueHex = resolveSettingsIconOpaqueTileHex(this.iconKey, isDark)
    if (opaqueHex !== '') {
      return opaqueHex
    }
    return withColorAlpha(resolveSettingsIconTileColorHex(this.iconKey), isDark ? '3D' : '24')
  }

  private get tileRadius(): number {
    return this.iconSize * 8.5 / 32
  }

  private get motionBlocked(): boolean {
    return !this.animated || !this.animatedIconsEnabled || this.reduceMotion || this.appInBackground
  }

  aboutToAppear(): void {
    this.handledTapPlayTick = this.tapPlayTick
    this.isPlaying = false
    if (!this.motionBlocked) {
      if (!this.syncWithListPlayEpoch) {
        this.schedulePlayOnce(60)
      } else {
        const entryDelay = getSettingsIconEntryPlayDelayMs()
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
    if (!this.syncWithListPlayEpoch) {
      return
    }
    if (!this.motionBlocked) {
      this.schedulePlayOnce(getSettingsIconEpochPlayDelayMs())
    }
  }

  @Monitor('tapPlayTick')
  onTapPlayTickChanged(): void {
    if (this.tapPlayTick <= 0 || this.tapPlayTick === this.handledTapPlayTick) {
      return
    }
    this.handledTapPlayTick = this.tapPlayTick
    if (!this.motionBlocked) {
      this.schedulePlayOnce(16)
    }
  }

  @Monitor('animatedIconsEnabled')
  onAnimatedIconsEnabledChanged(): void {
    if (this.motionBlocked) {
      this.stopPlayback()
    }
  }

  @Monitor('appInBackground')
  onAppBackgroundChanged(): void {
    if (this.appInBackground) {
      this.stopPlayback()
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

  private schedulePlayOnce(delayMs: number): void {
    this.clearTimers()
    this.isPlaying = false
    if (this.motionBlocked) {
      return
    }
    this.startTimer = setTimeout((): void => {
      this.startTimer = -1
      this.beginPlaybackNow()
    }, delayMs)
  }

  private beginPlaybackNow(): void {
    if (this.motionBlocked) {
      return
    }
    this.activeRunId += 1
    this.isPlaying = true
    const durationMs = resolveSettingsIconAnimDurationMs(this.iconKey)
    this.settleTimer = setTimeout((): void => {
      this.settleTimer = -1
      this.isPlaying = false
    }, durationMs + GPU_SETTLE_BUFFER_MS)
  }

  build() {
    Stack() {
      if (this.isPlaying) {
        SettingsIconGpuAnimated({
          iconKey: this.iconKey,
          runId: this.activeRunId,
          iconSize: this.iconSize
        })
      } else {
        ForEach([`${this.iconKey}:${getAppUiState().isDarkMode ? 'd' : 'l'}`], (_key: string) => {
          Image(resolveSettingsIconResource(this.iconKey))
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
    .borderRadius(this.tileRadius)
    .backgroundColor(this.tileBackground)
    .clip(true)
    .flexShrink(0)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }
}
