import {
  KnowledgeFileIconKind,
  KnowledgeFileIconState,
  resolveKnowledgeFileAnimDurationMs,
  resolveKnowledgeFileBadgeText,
  resolveKnowledgeFileIconKind,
  resolveKnowledgeFileIconResource,
  resolveKnowledgeFileTagFillHex,
  resolveKnowledgeFileTileColorHex
} from '../config/KnowledgeFileIconConfig'
import {
  getAppUiState,
  getKnowledgeIconEntryPlayDelayMs,
  getKnowledgeIconEpochPlayDelayMs
} from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { KnowledgeFileType } from '../utils/KnowledgeFileCatalog'
import {
  getPreloadedKnowledgeIconUri,
  invalidateKnowledgeIconCache
} from '../utils/KnowledgeIconPreloadCache'
import { KnowledgeFileIconGpuAnimated } from './KnowledgeFileIconGpuRenderer'

const GPU_SETTLE_BUFFER_MS: number = 60
const STATE_OK_COLOR: string = '#1FAE6B'
const STATE_ERR_COLOR: string = '#F04438'
const STATE_AI_COLOR: string = '#7C5CFF'

@ComponentV2
export struct KnowledgeFileIcon {
  @Param ownerId: string = ''
  @Param fileName: string = ''
  @Param mimeType: string = ''
  @Param category: KnowledgeFileType = KnowledgeFileType.Other
  @Param state: KnowledgeFileIconState = KnowledgeFileIconState.IDLE
  @Param iconSize: number = 36
  @Param animated: boolean = true
  @Param syncWithListPlayEpoch: boolean = true

  @Local private isPlaying: boolean = false
  @Local private activeRunId: number = 0
  // 状态徽章与扫描光束的 GPU 原生关键帧状态
  @Local private badgeScale: number = 1
  @Local private spinAngle: number = -90
  @Local private arrowTranslateY: number = 0
  @Local private arrowOpacity: number = 1
  @Local private scanTranslateY: number = 0
  @Local private scanOpacity: number = 0
  @Local private sparkScale: number = 1
  @Local private sparkAngle: number = 0
  @Local private checkRevealWidth: number = 0
  @Local private shakeX: number = 0
  private startTimer: number = -1
  private settleTimer: number = -1
  private stateStartTimer: number = -1
  private lastOwnerId: string = ''
  private stateAnimSeq: number = 0

  @Computed
  private get reduceMotion(): boolean {
    return getAppUiState().reduceMotion
  }

  @Computed
  private get kind(): KnowledgeFileIconKind {
    return resolveKnowledgeFileIconKind(this.fileName, this.mimeType, this.category)
  }

  @Computed
  private get cachedStaticIconUri(): string | undefined {
    const cacheVersion = getAppUiState().knowledgeIconCacheVersion
    if (cacheVersion < 0) {
      return undefined
    }
    return getPreloadedKnowledgeIconUri(this.kind, getAppUiState().isDarkMode)
  }

  @Computed
  private get badgeText(): string {
    return resolveKnowledgeFileBadgeText(this.fileName, this.kind)
  }

  @Computed
  private get playEpoch(): number {
    return getAppUiState().knowledgeIconPlayEpoch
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
  private get tileBaseHex(): string {
    return resolveKnowledgeFileTileColorHex(this.kind)
  }

  @Computed
  private get tileBackground(): string {
    const isDark = getAppUiState().isDarkMode
    if (this.kind === KnowledgeFileIconKind.EMAIL) {
      // Email 图标依赖与底色一致的不透明信封遮罩来隐藏滑出的信纸。
      return isDark ? '#1D4452' : '#E0F7FE'
    }
    return withColorAlpha(this.tileBaseHex, isDark ? '3D' : '24')
  }

  @Computed
  private get badgeCutoutColor(): string {
    return getAppUiState().isDarkMode ? '#1E1F24' : '#FFFFFF'
  }

  private get unit(): number {
    return this.iconSize / 32
  }

  private get tileRadius(): number {
    return 8.5 * this.unit
  }

  private get badgeOuterDiameter(): number {
    return 12.4 * this.unit
  }

  private get badgeGlyphSize(): number {
    return 7.6 * this.unit
  }

  private get ringDiameter(): number {
    return 7.4 * this.unit
  }

  private get glyphOpacity(): number {
    if (this.state === KnowledgeFileIconState.UPLOADING) {
      return 0.45
    }
    if (this.state === KnowledgeFileIconState.FAILED) {
      return 0.5
    }
    return 1
  }

  private get allowsSignatureMotion(): boolean {
    return this.state === KnowledgeFileIconState.IDLE || this.state === KnowledgeFileIconState.READY
  }

  private get motionBlocked(): boolean {
    return !this.animated || !this.animatedIconsEnabled || this.reduceMotion || this.appInBackground
  }

  aboutToAppear(): void {
    this.lastOwnerId = this.ownerId
    this.isPlaying = false
    this.resetStatePoseStatic()
    if (this.state !== KnowledgeFileIconState.IDLE) {
      this.scheduleStateAnimation()
    }
    if (!this.motionBlocked && this.allowsSignatureMotion) {
      if (this.state === KnowledgeFileIconState.READY || !this.syncWithListPlayEpoch) {
        this.schedulePlayOnce(60)
      } else {
        const entryDelay = getKnowledgeIconEntryPlayDelayMs()
        if (entryDelay >= 0) {
          this.schedulePlayOnce(entryDelay)
        }
      }
    }
  }

  aboutToDisappear(): void {
    this.stateAnimSeq += 1
    this.clearTimers()
  }

  @Monitor('reduceMotion')
  onReduceMotionChanged(): void {
    if (this.reduceMotion) {
      this.stopPlayback()
      this.resetStatePoseStatic()
    } else if (this.state !== KnowledgeFileIconState.IDLE) {
      this.scheduleStateAnimation()
    }
  }

  @Monitor('playEpoch')
  onPlayEpochChanged(): void {
    if (!this.syncWithListPlayEpoch) {
      return
    }
    if (!this.motionBlocked && this.allowsSignatureMotion) {
      this.schedulePlayOnce(getKnowledgeIconEpochPlayDelayMs())
    }
  }

  @Monitor('ownerId', 'fileName', 'category')
  onIdentityOrKindChanged(): void {
    if (this.ownerId !== this.lastOwnerId) {
      // Repeat.virtualScroll() 复用到另一条文件：仅重置为静态，下滑进入视口的新项不再补播签名动画。
      this.lastOwnerId = this.ownerId
      this.stopPlayback()
      if (this.state !== KnowledgeFileIconState.IDLE) {
        this.scheduleStateAnimation()
      } else {
        this.resetStatePoseStatic()
      }
      return
    }
    if (!this.motionBlocked && this.allowsSignatureMotion) {
      this.schedulePlayOnce(60)
    }
  }

  @Monitor('state')
  onStateChanged(): void {
    if (!this.allowsSignatureMotion) {
      this.stopPlayback()
    }
    if (this.state === KnowledgeFileIconState.IDLE) {
      this.stateAnimSeq += 1
      this.clearStateStartTimer()
      this.resetStatePoseStatic()
      return
    }
    this.scheduleStateAnimation()
    if (this.state === KnowledgeFileIconState.READY && !this.motionBlocked) {
      this.schedulePlayOnce(60)
    }
  }

  @Monitor('animatedIconsEnabled')
  onAnimatedIconsEnabledChanged(): void {
    if (this.motionBlocked) {
      this.stopPlayback()
      this.stateAnimSeq += 1
      this.clearStateStartTimer()
      this.resetStatePoseStatic()
    } else if (this.state !== KnowledgeFileIconState.IDLE) {
      this.scheduleStateAnimation()
    }
  }

  @Monitor('appInBackground')
  onAppBackgroundChanged(): void {
    if (this.appInBackground) {
      this.stopPlayback()
      this.stateAnimSeq += 1
      this.clearStateStartTimer()
      this.resetStatePoseStatic()
    } else if (this.state !== KnowledgeFileIconState.IDLE) {
      this.scheduleStateAnimation()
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

  private clearStateStartTimer(): void {
    if (this.stateStartTimer !== -1) {
      clearTimeout(this.stateStartTimer)
      this.stateStartTimer = -1
    }
  }

  private clearTimers(): void {
    this.clearStartTimer()
    this.clearSettleTimer()
    this.clearStateStartTimer()
  }

  private stopPlayback(): void {
    this.clearStartTimer()
    this.clearSettleTimer()
    this.isPlaying = false
  }

  private resetStatePoseStatic(): void {
    this.badgeScale = 1
    this.spinAngle = -90
    this.arrowTranslateY = 0
    this.arrowOpacity = 1
    this.scanTranslateY = 0
    this.scanOpacity = 0
    this.sparkScale = 1
    this.sparkAngle = 0
    this.checkRevealWidth = this.badgeGlyphSize
    this.shakeX = 0
  }

  private schedulePlayOnce(delayMs: number): void {
    this.stopPlayback()
    if (this.motionBlocked || !this.allowsSignatureMotion) {
      return
    }
    this.startTimer = setTimeout((): void => {
      this.startTimer = -1
      this.beginPlaybackNow()
    }, delayMs)
  }

  private beginPlaybackNow(): void {
    if (this.motionBlocked || !this.allowsSignatureMotion) {
      return
    }
    this.activeRunId += 1
    this.isPlaying = true
    const durationMs = resolveKnowledgeFileAnimDurationMs(this.kind)
    this.settleTimer = setTimeout((): void => {
      this.settleTimer = -1
      this.isPlaying = false
    }, durationMs + GPU_SETTLE_BUFFER_MS)
  }

  private scheduleStateAnimation(): void {
    this.stateAnimSeq += 1
    const seq = this.stateAnimSeq
    this.clearStateStartTimer()
    if (this.motionBlocked || this.state === KnowledgeFileIconState.IDLE) {
      this.resetStatePoseStatic()
      return
    }
    this.badgeScale = 0
    this.spinAngle = -90
    this.arrowTranslateY = 1.0 * this.unit
    this.arrowOpacity = 0
    this.scanTranslateY = 0
    this.scanOpacity = this.state === KnowledgeFileIconState.READING ? 1 : 0
    this.sparkScale = 0.8
    this.sparkAngle = 0
    this.checkRevealWidth = 0
    this.shakeX = 0

    this.stateStartTimer = setTimeout((): void => {
      this.stateStartTimer = -1
      if (seq !== this.stateAnimSeq || this.motionBlocked) {
        return
      }
      this.startStateKeyframeAnimations(this.state)
    }, 16)
  }

  private startStateKeyframeAnimations(targetState: KnowledgeFileIconState): void {
    try {
      const uiContext = this.getUIContext()
      const u = this.unit

      // 所有状态徽章共享 450ms 弹性弹出（fi-pop）
      uiContext.keyframeAnimateTo({ iterations: 1 }, [
        {
          duration: 300,
          curve: Curve.EaseOut,
          event: (): void => {
            this.badgeScale = 1.14
          }
        },
        {
          duration: 150,
          curve: Curve.EaseInOut,
          event: (): void => {
            this.badgeScale = 1
          }
        }
      ])

      if (targetState === KnowledgeFileIconState.UPLOADING) {
        uiContext.keyframeAnimateTo({ iterations: -1 }, [
          {
            duration: 900,
            curve: Curve.Linear,
            event: (): void => {
              this.spinAngle = 270
            }
          }
        ])
        uiContext.keyframeAnimateTo({ iterations: -1 }, [
          {
            duration: 420,
            curve: Curve.EaseOut,
            event: (): void => {
              this.arrowTranslateY = 0.25 * u
              this.arrowOpacity = 1
            }
          },
          {
            duration: 360,
            curve: Curve.Linear,
            event: (): void => {
              this.arrowTranslateY = -0.35 * u
              this.arrowOpacity = 1
            }
          },
          {
            duration: 420,
            curve: Curve.EaseIn,
            event: (): void => {
              this.arrowTranslateY = -1.1 * u
              this.arrowOpacity = 0
            }
          }
        ])
        return
      }

      if (targetState === KnowledgeFileIconState.READING) {
        this.scanOpacity = 1
        uiContext.keyframeAnimateTo({ iterations: -1 }, [
          {
            duration: 1300,
            curve: Curve.EaseInOut,
            event: (): void => {
              this.scanTranslateY = 10.08 * u
            }
          },
          {
            duration: 1300,
            curve: Curve.EaseInOut,
            event: (): void => {
              this.scanTranslateY = 0
            }
          }
        ])
        uiContext.keyframeAnimateTo({ iterations: -1 }, [
          {
            duration: 800,
            curve: Curve.EaseInOut,
            event: (): void => {
              this.sparkScale = 1.06
              this.sparkAngle = 90
            }
          },
          {
            duration: 800,
            curve: Curve.EaseInOut,
            event: (): void => {
              this.sparkScale = 0.8
              this.sparkAngle = 180
            }
          }
        ])
        return
      }

      if (targetState === KnowledgeFileIconState.READY) {
        const targetWidth = this.badgeGlyphSize
        uiContext.keyframeAnimateTo({ iterations: 1 }, [
          {
            duration: 280,
            curve: Curve.Linear,
            event: (): void => {
              this.checkRevealWidth = 0
            }
          },
          {
            duration: 300,
            curve: Curve.EaseOut,
            event: (): void => {
              this.checkRevealWidth = targetWidth
            }
          }
        ])
        return
      }

      if (targetState === KnowledgeFileIconState.FAILED) {
        uiContext.keyframeAnimateTo({ iterations: 1 }, [
          {
            duration: 100,
            curve: Curve.EaseInOut,
            event: (): void => {
              this.shakeX = -1.3 * u
            }
          },
          {
            duration: 100,
            curve: Curve.EaseInOut,
            event: (): void => {
              this.shakeX = 1.3 * u
            }
          },
          {
            duration: 100,
            curve: Curve.EaseInOut,
            event: (): void => {
              this.shakeX = -0.8 * u
            }
          },
          {
            duration: 100,
            curve: Curve.EaseInOut,
            event: (): void => {
              this.shakeX = 0.4 * u
            }
          },
          {
            duration: 100,
            curve: Curve.EaseInOut,
            event: (): void => {
              this.shakeX = 0
            }
          }
        ])
      }
    } catch (_error) {
      this.resetStatePoseStatic()
    }
  }

  @Builder
  private StateBadgeOverlay() {
    if (this.state === KnowledgeFileIconState.UPLOADING) {
      Stack() {
        Circle()
          .width(this.ringDiameter)
          .height(this.ringDiameter)
          .fill(Color.Transparent)
          .stroke(this.tileBaseHex)
          .strokeOpacity(0.25)
          .strokeWidth(1.5 * this.unit)

        Circle()
          .width(this.ringDiameter)
          .height(this.ringDiameter)
          .fill(Color.Transparent)
          .stroke(this.tileBaseHex)
          .strokeWidth(1.5 * this.unit)
          .strokeLineCap(LineCapStyle.Round)
          .strokeDashArray([this.ringDiameter * Math.PI * 0.30, this.ringDiameter * Math.PI])
          .rotate({ angle: this.spinAngle, centerX: '50%', centerY: '50%' })

        Image($r('app.media.kb_state_upload_arrow'))
          .width(this.badgeGlyphSize * 0.72)
          .height(this.badgeGlyphSize * 0.72)
          .objectFit(ImageFit.Contain)
          .syncLoad(true)
          .draggable(false)
          .translate({ y: this.arrowTranslateY })
          .opacity(this.arrowOpacity)
      }
      .width(this.badgeOuterDiameter)
      .height(this.badgeOuterDiameter)
      .borderRadius(this.badgeOuterDiameter / 2)
      .backgroundColor(this.badgeCutoutColor)
      .border({ width: 1.4 * this.unit, color: this.badgeCutoutColor })
      .scale({ x: this.badgeScale, y: this.badgeScale, centerX: '50%', centerY: '50%' })
      .position({
        x: (26 - 6.2) * this.unit,
        y: (26 - 6.2) * this.unit
      })
      .hitTestBehavior(HitTestMode.None)
    } else if (this.state === KnowledgeFileIconState.READING) {
      Stack() {
        Image($r('app.media.kb_state_ai_spark'))
          .width(this.badgeGlyphSize)
          .height(this.badgeGlyphSize)
          .objectFit(ImageFit.Contain)
          .syncLoad(true)
          .draggable(false)
          .scale({ x: this.sparkScale, y: this.sparkScale, centerX: '50%', centerY: '50%' })
          .rotate({ angle: this.sparkAngle, centerX: '50%', centerY: '50%' })
      }
      .width(this.badgeOuterDiameter)
      .height(this.badgeOuterDiameter)
      .borderRadius(this.badgeOuterDiameter / 2)
      .backgroundColor(STATE_AI_COLOR)
      .border({ width: 1.5 * this.unit, color: this.badgeCutoutColor })
      .scale({ x: this.badgeScale, y: this.badgeScale, centerX: '50%', centerY: '50%' })
      .position({
        x: (26 - 6.2) * this.unit,
        y: (26 - 6.2) * this.unit
      })
      .hitTestBehavior(HitTestMode.None)
    } else if (this.state === KnowledgeFileIconState.READY) {
      Stack() {
        Stack({ alignContent: Alignment.TopStart }) {
          Image($r('app.media.kb_state_check'))
            .width(this.badgeGlyphSize)
            .height(this.badgeGlyphSize)
            .objectFit(ImageFit.Contain)
            .syncLoad(true)
            .draggable(false)
        }
        .width(this.checkRevealWidth)
        .height(this.badgeGlyphSize)
        .clip(true)
      }
      .width(this.badgeOuterDiameter)
      .height(this.badgeOuterDiameter)
      .borderRadius(this.badgeOuterDiameter / 2)
      .backgroundColor(STATE_OK_COLOR)
      .border({ width: 1.5 * this.unit, color: this.badgeCutoutColor })
      .scale({ x: this.badgeScale, y: this.badgeScale, centerX: '50%', centerY: '50%' })
      .position({
        x: (26 - 6.2) * this.unit,
        y: (26 - 6.2) * this.unit
      })
      .hitTestBehavior(HitTestMode.None)
    } else if (this.state === KnowledgeFileIconState.FAILED) {
      Stack() {
        Image($r('app.media.kb_state_excl'))
          .width(this.badgeGlyphSize)
          .height(this.badgeGlyphSize)
          .objectFit(ImageFit.Contain)
          .syncLoad(true)
          .draggable(false)
      }
      .width(this.badgeOuterDiameter)
      .height(this.badgeOuterDiameter)
      .borderRadius(this.badgeOuterDiameter / 2)
      .backgroundColor(STATE_ERR_COLOR)
      .border({ width: 1.5 * this.unit, color: this.badgeCutoutColor })
      .scale({ x: this.badgeScale, y: this.badgeScale, centerX: '50%', centerY: '50%' })
      .position({
        x: (26 - 6.2) * this.unit,
        y: (26 - 6.2) * this.unit
      })
      .hitTestBehavior(HitTestMode.None)
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 主瓦片与图形内容（裁剪在圆角内）
      Stack({ alignContent: Alignment.TopStart }) {
        Stack() {
          Image(this.cachedStaticIconUri ?? resolveKnowledgeFileIconResource(this.kind))
            .width(this.iconSize)
            .height(this.iconSize)
            .objectFit(ImageFit.Contain)
            .draggable(false)
            .opacity(this.isPlaying && this.allowsSignatureMotion ? 0 : 1)
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
            .onError((): void => {
              if (this.cachedStaticIconUri !== undefined) {
                invalidateKnowledgeIconCache(
                  this.kind,
                  getAppUiState().isDarkMode,
                  this.getUIContext().getHostContext()
                )
              }
            })

          if (this.isPlaying && this.allowsSignatureMotion) {
            KnowledgeFileIconGpuAnimated({
              kind: this.kind,
              runId: this.activeRunId,
              iconSize: this.iconSize
            })
          }
        }
        .width(this.iconSize)
        .height(this.iconSize)
        .opacity(this.glyphOpacity)

        if (this.state === KnowledgeFileIconState.READING) {
          Column() {
            Row()
              .width(24 * this.unit)
              .height(2.0 * this.unit)
              .backgroundColor(withColorAlpha(this.tileBaseHex, '2E'))
            Row()
              .width(24 * this.unit)
              .height(0.8 * this.unit)
              .borderRadius(0.4 * this.unit)
              .backgroundColor(this.tileBaseHex)
          }
          .position({ x: 4 * this.unit, y: 5.76 * this.unit })
          .translate({ y: this.scanTranslateY })
          .opacity(this.scanOpacity)
          .hitTestBehavior(HitTestMode.None)
        }

        if (this.badgeText !== '' && this.iconSize >= 20) {
          Row() {
            Text(this.badgeText)
              .fontSize(5.2 * this.unit)
              .fontWeight(FontWeight.Bolder)
              .fontColor('#FFFFFF')
              .maxLines(1)
              .lineHeight(6.8 * this.unit)
              .letterSpacing(0.2)
          }
          .height(6.8 * this.unit)
          .padding({ left: 2.1 * this.unit, right: 2.1 * this.unit })
          .borderRadius(2.0 * this.unit)
          .backgroundColor(resolveKnowledgeFileTagFillHex(this.kind))
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .position({
            x: 3.4 * this.unit,
            y: 20.8 * this.unit
          })
          .hitTestBehavior(HitTestMode.None)
        }
      }
      .width(this.iconSize)
      .height(this.iconSize)
      .borderRadius(this.tileRadius)
      .backgroundColor(this.tileBackground)
      .clip(true)

      // 状态角标位于主瓦片圆角裁剪之外，保持与 ts/file-icons.ts 一致的完整圆形镂空效果
      this.StateBadgeOverlay()
    }
    .width(this.iconSize)
    .height(this.iconSize)
    .translate({ x: this.shakeX })
    .clip(false)
    .flexShrink(0)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }
}
