import { curves } from '@kit.ArkUI'
import { vibrator } from '@kit.SensorServiceKit'
import { VisualEffectsMode } from '../../models/ThemeColors'
import { TTSPlaybackProgress } from '../../services/TTSService'
import { getAppUiState } from '../../state/AppUiState'
import { canInvertChatMaterialColors, createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { MANUSCRIPT_BODY_FONT } from '../../utils/ManuscriptVisualUtils'
import { ImmersiveInputSurface } from '../ImmersiveInputSurface'
import { InteractiveMaterialButton } from '../InteractiveMaterialButton'
import { statusPulseDots } from '../TypingDots'

const SLIDER_MAX: number = 1000
// 与标题栏右上角两个操作按钮加间距的总宽度保持一致（普通 40*2+4=84vp，手稿 30*2+4+4=68vp）。
const COLLAPSED_PILL_WIDTH_VP: number = 84
const MANUSCRIPT_COLLAPSED_PILL_WIDTH_VP: number = 68

@ComponentV2
export struct ChatTTSProgressBar {
  @Param progress: TTSPlaybackProgress = new TTSPlaybackProgress()
  @Param collapsed: boolean = false
  @Param maxWidthVp: number = 99999
  @Event onTogglePause: () => void = (): void => {}
  @Event onSeek: (ratio: number) => void = (_ratio: number): void => {}
  @Event onStop: () => void = (): void => {}
  @Event onToggleCollapse: () => void = (): void => {}

  @Local private isDragging: boolean = false
  @Local private dragSliderValue: number = 0

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get manuscriptAccent(): string {
    return this.isDarkMode ? '#C99A52' : '#B68235'
  }

  private get manuscriptAccentDeep(): string {
    return this.isDarkMode ? '#D9B274' : '#8A6228'
  }

  private get accentColor(): string {
    return this.isManuscriptMode ? this.manuscriptAccentDeep : this.themePrimary
  }

  @Computed
  private get invertColors(): boolean {
    return !this.isManuscriptMode && canInvertChatMaterialColors()
  }

  private get primaryTextColor(): ResourceColor {
    if (this.invertColors) {
      return $r('sys.color.font_primary')
    }
    return getAppUiState().themeTextPrimary
  }

  private get secondaryIconColor(): ResourceColor {
    if (this.invertColors) {
      return $r('sys.color.icon_secondary')
    }
    return getAppUiState().themeTextSecondary
  }

  private get effectiveSliderValue(): number {
    if (this.isDragging) {
      return this.dragSliderValue
    }
    const clamped = Math.max(0, Math.min(1, this.progress.progress))
    return Math.round(clamped * SLIDER_MAX)
  }

  private get effectivePercent(): number {
    return Math.round(this.effectiveSliderValue / 10)
  }

  private get effectiveMaxWidth(): number {
    return this.maxWidthVp > 0 ? Math.min(this.maxWidthVp, 520) : 520
  }

  private get collapsedPillWidth(): number {
    return this.isManuscriptMode ? MANUSCRIPT_COLLAPSED_PILL_WIDTH_VP : COLLAPSED_PILL_WIDTH_VP
  }

  private triggerHaptic(): void {
    vibrator.startVibration({ type: 'preset', effectId: 'haptic.slide' }, { usage: 'touch' }).catch(() => {})
  }

  private formatTimeMs(ms: number): string {
    const totalSeconds = Math.max(0, Math.floor(ms / 1000))
    const minutes = Math.floor(totalSeconds / 60)
    const seconds = totalSeconds % 60
    return `${minutes.toString().padStart(2, '0')}:${seconds.toString().padStart(2, '0')}`
  }

  private formatTotalTime(): string {
    const formatted = this.formatTimeMs(this.progress.durationMs)
    return this.progress.isDurationEstimated ? `~${formatted}` : formatted
  }

  private getStatusPrimaryText(): string {
    if (!this.progress.canSeek) {
      return this.progress.isLoading
        ? pickLocalizedText('正在准备播报…', 'Preparing playback...')
        : pickLocalizedText('本地语音播报中', 'Playing with local voice')
    }
    if (this.isDragging) {
      if (this.progress.durationMs > 0) {
        const targetMs = Math.round((this.dragSliderValue / SLIDER_MAX) * this.progress.durationMs)
        return `${this.formatTimeMs(targetMs)} / ${this.formatTotalTime()}`
      }
      return `${this.effectivePercent}%`
    }
    if (this.progress.durationMs > 0) {
      return `${this.formatTimeMs(this.progress.currentTimeMs)} / ${this.formatTotalTime()}`
    }
    if (this.progress.isLoading) {
      return pickLocalizedText('正在合成语音…', 'Synthesizing audio...')
    }
    return this.progress.isPaused
      ? pickLocalizedText('已暂停', 'Paused')
      : pickLocalizedText('正在播报', 'Playing')
  }

  private getCollapsedLabel(): string {
    if (this.progress.isLoading) {
      return pickLocalizedText('合成中', 'Loading')
    }
    if (!this.progress.canSeek) {
      return pickLocalizedText('播报中', 'Speaking')
    }
    return `${this.effectivePercent}%`
  }

  private get isAllChunksReady(): boolean {
    return this.progress.chunkCount > 0 && this.progress.loadedChunkCount >= this.progress.chunkCount
  }

  @Builder
  private ChunkStatusBadge() {
    Row({ space: 4 }) {
      if (this.isAllChunksReady) {
        Text(pickLocalizedText('音频处理完成', 'Audio ready'))
          .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '')
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.accentColor)
          .maxLines(1)

        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(10.5)
          .fontColor([this.accentColor])
      } else {
        Text(pickLocalizedText(
          `已处理 ${this.progress.loadedChunkCount}/${this.progress.chunkCount} 段`,
          `Processed ${this.progress.loadedChunkCount}/${this.progress.chunkCount}`
        ))
          .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '')
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.accentColor)
          .fontFeature('tnum')
          .maxLines(1)

        statusPulseDots(1, this.accentColor)
      }
    }
    .padding({ left: 7, right: 7, top: 2.5, bottom: 2.5 })
    .backgroundColor(withColorAlpha(this.accentColor, this.isDarkMode ? '26' : '16'))
    .borderRadius(this.isManuscriptMode ? 2 : 9)
    .alignItems(VerticalAlign.Center)
    .flexShrink(0)
  }

  @Builder
  private ExpandedCardBody() {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        // 播放 / 暂停 / 加载指示
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.progress.isLoading) {
              LoadingProgress()
                .width(18)
                .height(18)
                .color(this.accentColor)
            } else if (this.progress.canSeek) {
              SymbolGlyph(this.progress.isPaused ? $r('sys.symbol.play_fill') : $r('sys.symbol.pause'))
                .fontSize(16)
                .fontColor([this.accentColor])
            } else {
              SymbolGlyph($r('sys.symbol.speaker_wave_2'))
                .fontSize(16)
                .fontColor([this.accentColor])
            }
          }
          .width(32)
          .height(32)
        }
        .width(32)
        .height(32)
        .padding(0)
        .backgroundColor(this.isManuscriptMode
          ? Color.Transparent
          : withColorAlpha(this.themePrimary, this.isDarkMode ? '22' : '14'))
        .borderRadius(this.isManuscriptMode ? 0 : 16)
        .enabled(this.progress.canSeek && !this.progress.isLoading)
        .accessibilityText(this.progress.isPaused
          ? pickLocalizedText('继续播报', 'Resume playback')
          : pickLocalizedText('暂停播报', 'Pause playback'))
        .onClick((): void => {
          this.triggerHaptic()
          this.onTogglePause()
        })

        // 时间与分段信息
        Row({ space: 6 }) {
          Text(this.getStatusPrimaryText())
            .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.primaryTextColor)
            .fontFeature('tnum')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          if (this.progress.canSeek && this.progress.chunkCount > 0) {
            this.ChunkStatusBadge()
          }
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)

        // 收起 / 隐藏为小胶囊
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          SymbolGlyph($r('sys.symbol.chevron_up'))
            .fontSize(15)
            .fontColor([this.secondaryIconColor])
        }
        .width(30)
        .height(30)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(this.isManuscriptMode ? 0 : 15)
        .accessibilityText(pickLocalizedText('隐藏语音进度条', 'Hide speech progress bar'))
        .onClick((): void => {
          this.triggerHaptic()
          this.onToggleCollapse()
        })

        // 停止播报
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(14)
            .fontColor([this.secondaryIconColor])
        }
        .width(30)
        .height(30)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(this.isManuscriptMode ? 0 : 15)
        .accessibilityText(pickLocalizedText('停止播报', 'Stop playback'))
        .onClick((): void => {
          this.triggerHaptic()
          this.onStop()
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.progress.canSeek) {
        Slider({
          value: this.effectiveSliderValue,
          min: 0,
          max: SLIDER_MAX,
          step: 1,
          style: SliderStyle.InSet
        })
          .width('100%')
          .height(24)
          .trackThickness(6)
          .blockSize({ width: 18, height: 18 })
          .selectedColor(this.accentColor)
          .trackColor(this.isManuscriptMode
            ? withColorAlpha(this.manuscriptAccent, this.isDarkMode ? '33' : '24')
            : (this.invertColors
              ? $r('sys.color.comp_background_tertiary')
              : (this.isDarkMode ? 'rgba(255, 255, 255, 0.22)' : 'rgba(15, 23, 42, 0.14)')))
          .blockColor(this.isManuscriptMode ? this.manuscriptAccentDeep : Color.White)
          .blockBorderColor(this.accentColor)
          .blockBorderWidth(1)
          .showSteps(false)
          .showTips(false)
          .systemMaterial(this.isManuscriptMode ? undefined : createAppImmersiveMaterial())
          .enabled(!this.progress.isLoading || this.progress.chunkCount > 1)
          .onChange((value: number, mode: SliderChangeMode): void => {
            const clamped = Math.max(0, Math.min(SLIDER_MAX, value))
            if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving) {
              this.isDragging = true
              this.dragSliderValue = clamped
            } else if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              this.isDragging = false
              this.dragSliderValue = clamped
              this.triggerHaptic()
              this.onSeek(clamped / SLIDER_MAX)
            }
          })
      }
    }
    .width('100%')
    .padding({ left: 12, right: 10, top: 8, bottom: this.progress.canSeek ? 6 : 8 })
  }

  @Builder
  private ExpandedCard() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.isManuscriptMode) {
        this.ExpandedCardBody()
      } else {
        ImmersiveInputSurface({
          minSurfaceHeight: 48,
          maxSurfaceHeight: 96,
          cornerRadius: 20,
          applyShadow: true,
          colorInvert: this.invertColors
        }) {
          this.ExpandedCardBody()
        }
      }
    }
    .width('100%')
    .backgroundColor(this.isManuscriptMode ? getAppUiState().themeSurface : Color.Transparent)
    .borderRadius(this.isManuscriptMode ? 4 : 20)
    .border(this.isManuscriptMode ? {
      width: 1,
      color: withColorAlpha(this.manuscriptAccent, this.isDarkMode ? '66' : '88')
    } : { width: 0, color: Color.Transparent })
    .clip(this.isManuscriptMode)
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY
          .combine(TransitionEffect.scale({ x: 0.24, y: 0.56, centerX: '100%', centerY: '0%' }))
          .animation({ curve: curves.springMotion(0.38, 0.76) }),
        TransitionEffect.OPACITY
          .combine(TransitionEffect.scale({ x: 0.24, y: 0.56, centerX: '100%', centerY: '0%' }))
          .animation({ curve: curves.springMotion(0.30, 0.86) })
      )
    )
  }

  @Builder
  private CollapsedPillContent() {
    Row({ space: this.isManuscriptMode ? 3 : 4 }) {
      if (this.progress.isLoading) {
        LoadingProgress()
          .width(this.isManuscriptMode ? 12 : 14)
          .height(this.isManuscriptMode ? 12 : 14)
          .color(this.accentColor)
          .flexShrink(0)
      } else {
        SymbolGlyph(this.progress.isPaused ? $r('sys.symbol.pause_fill') : $r('sys.symbol.speaker_wave_2'))
          .fontSize(this.isManuscriptMode ? 12 : 14)
          .fontColor([this.accentColor])
          .flexShrink(0)
      }

      Text(this.getCollapsedLabel())
        .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '')
        .fontSize(this.isManuscriptMode ? 11 : 11.5)
        .minFontSize(9)
        .maxFontSize(this.isManuscriptMode ? 11 : 11.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.primaryTextColor)
        .fontFeature('tnum')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1)

      SymbolGlyph($r('sys.symbol.chevron_down'))
        .fontSize(this.isManuscriptMode ? 10 : 11)
        .fontColor([this.secondaryIconColor])
        .flexShrink(0)
    }
    .width('100%')
    .height(34)
    .padding({ left: this.isManuscriptMode ? 6 : 8, right: this.isManuscriptMode ? 6 : 8 })
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private CollapsedPill() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.isManuscriptMode) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          this.CollapsedPillContent()
        }
        .width(this.collapsedPillWidth)
        .height(34)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(4)
        .accessibilityText(pickLocalizedText('展开语音进度条', 'Show speech progress bar'))
        .onClick((): void => {
          this.triggerHaptic()
          this.onToggleCollapse()
        })
      } else {
        InteractiveMaterialButton({
          surfaceWidth: this.collapsedPillWidth,
          surfaceHeight: 34,
          cornerRadius: 17,
          buttonType: ButtonType.Capsule,
          interactive: true,
          applyShadow: true,
          colorInvert: this.invertColors,
          accessibilityLabel: pickLocalizedText('展开语音进度条', 'Show speech progress bar'),
          onActivate: (): void => {
            this.triggerHaptic()
            this.onToggleCollapse()
          }
        }) {
          this.CollapsedPillContent()
        }
      }
    }
    .width(this.collapsedPillWidth)
    .height(34)
    .margin({ right: this.isManuscriptMode ? 8 : 0 })
    .backgroundColor(this.isManuscriptMode ? getAppUiState().themeSurface : Color.Transparent)
    .borderRadius(this.isManuscriptMode ? 4 : 17)
    .border(this.isManuscriptMode ? {
      width: 1,
      color: withColorAlpha(this.manuscriptAccent, this.isDarkMode ? '66' : '88')
    } : { width: 0, color: Color.Transparent })
    .clip(this.isManuscriptMode)
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.OPACITY
          .combine(TransitionEffect.scale({ x: 1.32, y: 1.16, centerX: '100%', centerY: '0%' }))
          .animation({ curve: curves.springMotion(0.38, 0.76) }),
        TransitionEffect.OPACITY
          .combine(TransitionEffect.scale({ x: 1.32, y: 1.16, centerX: '100%', centerY: '0%' }))
          .animation({ curve: curves.springMotion(0.30, 0.86) })
      )
    )
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      if (this.collapsed) {
        this.CollapsedPill()
      } else {
        Row() {
          Column() {
            this.ExpandedCard()
          }
          .width('100%')
          .constraintSize({ maxWidth: this.effectiveMaxWidth })
          .clip(false)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .clip(false)
        .hitTestBehavior(HitTestMode.Transparent)
      }
    }
    .width('100%')
    .clip(false)
    .hitTestBehavior(HitTestMode.Transparent)
  }
}
