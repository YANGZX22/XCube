import {
  ConversationIconKey,
  resolveConversationIconAnimDurationMs,
  resolveConversationIconKey,
  resolveConversationIconResource
} from '../config/ConversationIconConfig'
import {
  getAppUiState,
  getConversationIconEntryPlayDelayMs,
  getConversationIconEpochPlayDelayMs
} from '../state/AppUiState'
import {
  getPreloadedChatBubbleLayerUri,
  getPreloadedChatSparkLayerUri,
  getPreloadedConversationIconUri,
  invalidateConversationIconCache
} from '../utils/ConversationIconPreloadCache'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { ConversationIconGpuAnimated } from './ConversationIconGpuRenderer'
import { GpuLayerSpec, gpuSf, GpuVectorIcon, gpuVf } from './GpuVectorMotion'

const GPU_SETTLE_BUFFER_MS: number = 60

function buildThemedChatGpuLayers(bubbleMedia: ResourceStr, sparkMedia: ResourceStr): GpuLayerSpec[] {
  return [
    {
      id: 'chat_bubble',
      media: bubbleMedia,
      cx: '34%',
      cy: '72%',
      scale: {
        durMs: 600,
        frames: [
          gpuVf(0, 1, 1),
          gpuVf(0.3, 0.9, 0.9, Curve.EaseOut),
          gpuVf(0.65, 1.06, 1.06, Curve.EaseOut),
          gpuVf(1, 1, 1, Curve.EaseOut)
        ]
      }
    },
    {
      id: 'chat_spark',
      media: sparkMedia,
      cx: '50%',
      cy: '46.875%',
      scale: {
        durMs: 700,
        frames: [
          gpuVf(0, 1, 1),
          gpuVf(0.5, 1.3, 1.3, Curve.EaseInOut),
          gpuVf(1, 1, 1, Curve.EaseInOut)
        ]
      },
      rotate: {
        durMs: 700,
        frames: [
          gpuSf(0, 0),
          gpuSf(0.5, 45, Curve.EaseInOut),
          gpuSf(1, 90, Curve.EaseInOut)
        ]
      }
    }
  ]
}

@ComponentV2
export struct ConversationIcon {
  @Param ownerId: string = ''
  @Param iconCategory: string = ''
  @Param fallbackTitle: string = ''
  @Param iconSize: number = 36
  @Param animated: boolean = true
  @Param forceShowPersonalized: boolean = false
  @Param syncWithListPlayEpoch: boolean = true

  @Local private isPlaying: boolean = false
  @Local private activeRunId: number = 0
  private startTimer: number = -1
  private settleTimer: number = -1
  private lastOwnerId: string = ''

  @Computed
  private get reduceMotion(): boolean {
    return getAppUiState().reduceMotion
  }

  @Computed
  private get cachedStaticIconUri(): string | undefined {
    const cacheVersion = getAppUiState().conversationIconCacheVersion
    if (cacheVersion < 0) {
      return undefined
    }
    const isDark = getAppUiState().isDarkMode
    const primary = this.effectiveIconKey === ConversationIconKey.CHAT ? this.themePrimary : ''
    return getPreloadedConversationIconUri(this.effectiveIconKey, isDark, primary)
  }

  @Computed
  private get themedChatBubbleLayerUri(): string | undefined {
    const cacheVersion = getAppUiState().conversationIconCacheVersion
    if (cacheVersion < 0 || this.effectiveIconKey !== ConversationIconKey.CHAT) {
      return undefined
    }
    return getPreloadedChatBubbleLayerUri(this.themePrimary)
  }

  @Computed
  private get themedChatSparkLayerUri(): string | undefined {
    const cacheVersion = getAppUiState().conversationIconCacheVersion
    if (cacheVersion < 0 || this.effectiveIconKey !== ConversationIconKey.CHAT) {
      return undefined
    }
    return getPreloadedChatSparkLayerUri(this.themePrimary)
  }

  @Computed
  private get themedChatGpuLayers(): GpuLayerSpec[] | undefined {
    if (this.effectiveIconKey !== ConversationIconKey.CHAT) {
      return undefined
    }
    const bubbleUri = this.themedChatBubbleLayerUri
    const sparkUri = this.themedChatSparkLayerUri
    if (bubbleUri === undefined || sparkUri === undefined) {
      return undefined
    }
    return buildThemedChatGpuLayers(bubbleUri, sparkUri)
  }

  @Computed
  private get animatedIconsEnabled(): boolean {
    return getAppUiState().animatedIconsEnabled
  }

  @Computed
  private get personalizedEnabled(): boolean {
    return getAppUiState().personalizedConversationIconsEnabled
  }

  @Computed
  private get effectiveIconKey(): ConversationIconKey {
    if (!this.personalizedEnabled && !this.forceShowPersonalized) {
      return ConversationIconKey.CHAT
    }
    return resolveConversationIconKey(this.iconCategory)
  }

  @Computed
  private get playEpoch(): number {
    return getAppUiState().conversationIconPlayEpoch
  }

  @Computed
  private get appInBackground(): boolean {
    return getAppUiState().appInBackground
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get tileRadius(): number {
    return this.iconSize * 9.5 / 32
  }

  private get themedTileBackground(): string {
    return withColorAlpha(this.themePrimary, getAppUiState().isDarkMode ? '3D' : '24')
  }

  private get motionBlocked(): boolean {
    return !this.animated || !this.animatedIconsEnabled || this.reduceMotion || this.appInBackground
  }

  aboutToAppear(): void {
    this.lastOwnerId = this.ownerId
    this.isPlaying = false
    if (!this.motionBlocked) {
      if (!this.syncWithListPlayEpoch) {
        this.schedulePlayOnce(60)
      } else {
        const entryDelay = getConversationIconEntryPlayDelayMs()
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
      this.schedulePlayOnce(getConversationIconEpochPlayDelayMs())
    }
  }

  @Monitor('ownerId', 'iconCategory')
  onIdentityOrIconChanged(): void {
    if (this.ownerId !== this.lastOwnerId) {
      // Repeat.virtualScroll() 复用到另一条会话：仅重置为静态，下滑进入视口的新项不再补播动画
      this.lastOwnerId = this.ownerId
      this.stopPlayback()
      return
    }
    if (!this.motionBlocked) {
      this.schedulePlayOnce(60)
    }
  }

  @Monitor('animatedIconsEnabled')
  onAnimatedIconsEnabledChanged(): void {
    if (this.motionBlocked) {
      this.stopPlayback()
    } else if (!this.syncWithListPlayEpoch) {
      this.schedulePlayOnce(120)
    }
  }

  @Monitor('personalizedEnabled')
  onPersonalizedEnabledChanged(): void {
    if (this.motionBlocked) {
      this.stopPlayback()
    } else if (!this.syncWithListPlayEpoch) {
      this.schedulePlayOnce(120)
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
    if (this.effectiveIconKey === ConversationIconKey.CHAT && this.themedChatGpuLayers === undefined) {
      return
    }
    this.activeRunId += 1
    this.isPlaying = true
    const durationMs = this.effectiveIconKey === ConversationIconKey.CHAT
      ? 700
      : resolveConversationIconAnimDurationMs(this.effectiveIconKey)
    this.settleTimer = setTimeout((): void => {
      this.settleTimer = -1
      this.isPlaying = false
    }, durationMs + GPU_SETTLE_BUFFER_MS)
  }

  build() {
    if (this.cachedStaticIconUri !== undefined) {
      Stack() {
        // 静态缓存 PNG 始终以异步方式挂载（不阻塞 UI 主线程）；动画播放期间置于底层预热，播完直接显隐切换，零闪烁零主线程解码。
        Image(this.cachedStaticIconUri)
          .width(this.iconSize)
          .height(this.iconSize)
          .objectFit(ImageFit.Contain)
          .draggable(false)
          .opacity(this.isPlaying ? 0 : 1)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
          .onError((): void => {
            const primary = this.effectiveIconKey === ConversationIconKey.CHAT ? this.themePrimary : ''
            invalidateConversationIconCache(
              this.effectiveIconKey,
              getAppUiState().isDarkMode,
              primary,
              this.getUIContext().getHostContext()
            )
          })

        if (this.isPlaying) {
          if (this.effectiveIconKey === ConversationIconKey.CHAT && this.themedChatGpuLayers !== undefined) {
            GpuVectorIcon({
              keyPrefix: `conv:chat:${this.themePrimary}:${this.activeRunId}`,
              layers: this.themedChatGpuLayers,
              iconSize: this.iconSize,
              viewBoxSize: 32,
              iterations: 1,
              clipRoot: true,
              tileBackground: this.themedTileBackground,
              tileRadius: this.tileRadius
            })
          } else if (this.effectiveIconKey !== ConversationIconKey.CHAT) {
            ConversationIconGpuAnimated({
              iconKey: this.effectiveIconKey,
              runId: this.activeRunId,
              iconSize: this.iconSize
            })
          }
        }
      }
      .width(this.iconSize)
      .height(this.iconSize)
      .flexShrink(0)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
    } else if (this.isPlaying && this.effectiveIconKey !== ConversationIconKey.CHAT) {
      ConversationIconGpuAnimated({
        iconKey: this.effectiveIconKey,
        runId: this.activeRunId,
        iconSize: this.iconSize
      })
    } else if (this.effectiveIconKey === ConversationIconKey.CHAT) {
      Stack() {
        Image($r('app.media.conv_icon_chat_bubble'))
          .width(this.iconSize)
          .height(this.iconSize)
          .objectFit(ImageFit.Contain)
          .fillColor(this.themePrimary)
          .draggable(false)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')

        Image($r('app.media.conv_icon_chat_spark'))
          .width(this.iconSize)
          .height(this.iconSize)
          .objectFit(ImageFit.Contain)
          .fillColor(this.themePrimary)
          .draggable(false)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
      }
      .width(this.iconSize)
      .height(this.iconSize)
      .borderRadius(this.tileRadius)
      .backgroundColor(this.themedTileBackground)
      .clip(true)
      .flexShrink(0)
      .hitTestBehavior(HitTestMode.None)
    } else {
      Stack() {
        ForEach([getAppUiState().isDarkMode ? 'd' : 'l'], (_mode: string) => {
          Image(resolveConversationIconResource(this.effectiveIconKey, false))
            .width(this.iconSize)
            .height(this.iconSize)
            .objectFit(ImageFit.Contain)
            .draggable(false)
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
        }, (mode: string) => mode)
      }
      .width(this.iconSize)
      .height(this.iconSize)
      .flexShrink(0)
      .hitTestBehavior(HitTestMode.None)
    }
  }
}
