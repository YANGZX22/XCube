import { curves } from '@kit.ArkUI'
import { ToolCall } from '../../models/ChatModels'
import { ChatImageGallery } from '../../utils/ChatImageGallery'
import { TTSPlaybackProgress } from '../../services/TTSService'
import { AskUserPromptSurface } from '../AskUserPromptSurface'
import { ImagePreview } from '../ImagePreview'
import { ChatHistoryWheelItem, ChatHistoryWheelOverlay } from './ChatHistoryWheelOverlay'
import { ChatTTSProgressBar } from './ChatTTSProgressBar'

@ObservedV2
export class ChatPageOverlayState {
  @Trace gallery: ChatImageGallery | null = null
  @Trace questions: ToolCall[] = []
  @Trace sidebarVisible: boolean = false
  @Trace chatArea: Area | null = null
  @Trace ttsBarVisible: boolean = false
  @Trace ttsProgress: TTSPlaybackProgress = new TTSPlaybackProgress()
  @Trace ttsBarCollapsed: boolean = false
  @Trace ttsBarTopOffsetVp: number = 0
  @Trace ttsBarMaxWidthVp: number = 520
  @Trace historyWheelMounted: boolean = false
  @Trace historyWheelVisible: boolean = false
  @Trace historyWheelItems: ChatHistoryWheelItem[] = []
  @Trace historyWheelInitialIndex: number = 0
  @Trace historyWheelTopInsetVp: number = 0
  @Trace historyWheelBottomInsetVp: number = 0
  @Trace historyWheelViewportWidthVp: number = 390
  @Trace historyWheelViewportHeightVp: number = 780
  @Trace historyWheelRailLeftVp: number = 16
  @Trace historyWheelSidePillRightVp: number = 16
  onCloseGallery: () => void = () => {}
  onAnswer: (id: string, answer: string) => void = () => {}
  onTTSTogglePause: () => void = () => {}
  onTTSSeek: (ratio: number) => void = (_ratio: number) => {}
  onTTSStop: () => void = () => {}
  onTTSToggleCollapse: () => void = () => {}
  onHistoryWheelPreviewIndexChange: (index: number) => void = (_index: number) => {}
  onHistoryWheelScrubEnd: (index: number) => void = (_index: number) => {}
  onHistoryWheelStepToIndex: (index: number) => void = (_index: number) => {}
  onHistoryWheelScrollTop: () => void = () => {}
  onHistoryWheelScrollBottom: () => void = () => {}
  onHistoryWheelSelectIndex: (index: number) => void = (_index: number) => {}
  onHistoryWheelClose: () => void = () => {}
  onHistoryWheelExitComplete: () => void = () => {}
}

// Each Index window hosts overlays for its currently visible chat destination.
@ObservedV2
export class ChatWindowOverlays {
  @Trace page: ChatPageOverlayState | null = null
}

@ComponentV2
export struct ChatWindowOverlay {
  @Require @Param page: ChatPageOverlayState
  @Param topInset: number = 0
  @Param bottomInset: number = 0
  @Local private originX: number = 0
  @Local private originY: number = 0
  @Local private overlayWidthVp: number = 0
  @Local private originMeasured: boolean = false

  private get effectiveOriginY(): number {
    return this.originMeasured ? this.originY : (this.page.gallery === null ? this.topInset : 0)
  }

  private get resolvedHistoryWheelTopInsetVp(): number {
    const chatTopOffset = this.page.chatArea
      ? Math.max(0, Number(this.page.chatArea.globalPosition.y) - this.effectiveOriginY)
      : 0
    return chatTopOffset + this.page.historyWheelTopInsetVp
  }

  private get resolvedHistoryWheelSidePillRightVp(): number {
    if (this.page.chatArea && this.overlayWidthVp > 0) {
      const chatRight = Number(this.page.chatArea.globalPosition.x) - this.originX + Number(this.page.chatArea.width)
      const trailingPaneWidth = Math.max(0, this.overlayWidthVp - chatRight)
      return trailingPaneWidth + this.page.historyWheelSidePillRightVp
    }
    return this.page.historyWheelSidePillRightVp
  }

  build() {
    Stack() {
      if (this.page.ttsBarVisible && !this.page.sidebarVisible && this.page.gallery === null) {
        Column() {
          ChatTTSProgressBar({
            progress: this.page.ttsProgress,
            collapsed: this.page.ttsBarCollapsed,
            maxWidthVp: this.page.ttsBarMaxWidthVp,
            onTogglePause: (): void => this.page.onTTSTogglePause(),
            onSeek: (ratio: number): void => this.page.onTTSSeek(ratio),
            onStop: (): void => this.page.onTTSStop(),
            onToggleCollapse: (): void => {
              this.getUIContext().animateTo({
                curve: curves.springMotion(0.38, 0.76),
                expectedFrameRateRange: { min: 60, max: 120, expected: 120 }
              }, (): void => {
                this.page.onTTSToggleCollapse()
              })
            }
          })
        }
        .width(this.page.chatArea?.width ?? '100%')
        .padding({ left: 16, right: 16 })
        .position({
          x: this.page.chatArea ? Number(this.page.chatArea.globalPosition.x) - this.originX : 0,
          y: (this.page.chatArea ? Number(this.page.chatArea.globalPosition.y) - this.effectiveOriginY : 0) +
            this.page.ttsBarTopOffsetVp
        })
        .hitTestBehavior(HitTestMode.Transparent)
        .zIndex(60)
        .transition(
          TransitionEffect.OPACITY
            .combine(TransitionEffect.translate({ y: -10 }))
            .animation({ curve: curves.springMotion(0.35, 0.86) })
        )
      }
      if (this.page.historyWheelMounted && !this.page.sidebarVisible && this.page.gallery === null) {
        ChatHistoryWheelOverlay({
          visible: this.page.historyWheelVisible,
          items: this.page.historyWheelItems,
          initialIndex: this.page.historyWheelInitialIndex,
          topInsetVp: this.resolvedHistoryWheelTopInsetVp,
          bottomInsetVp: this.page.historyWheelBottomInsetVp,
          viewportWidthVp: this.overlayWidthVp > 0 ? this.overlayWidthVp : this.page.historyWheelViewportWidthVp,
          viewportHeightVp: this.page.historyWheelViewportHeightVp,
          railLeftVp: this.page.historyWheelRailLeftVp,
          sidePillRightMarginVp: this.resolvedHistoryWheelSidePillRightVp,
          expandBackdropSafeArea: true,
          onPreviewIndexChange: (index: number): void => this.page.onHistoryWheelPreviewIndexChange(index),
          onScrubEnd: (index: number): void => this.page.onHistoryWheelScrubEnd(index),
          onStepToIndex: (index: number): void => this.page.onHistoryWheelStepToIndex(index),
          onScrollTop: (): void => this.page.onHistoryWheelScrollTop(),
          onScrollBottom: (): void => this.page.onHistoryWheelScrollBottom(),
          onSelectIndex: (index: number): void => this.page.onHistoryWheelSelectIndex(index),
          onClose: (): void => this.page.onHistoryWheelClose(),
          onExitComplete: (): void => this.page.onHistoryWheelExitComplete()
        })
          .width('100%')
          .height('100%')
          .zIndex(70)
      }
      if (this.page.gallery !== null) {
        ImagePreview({
          images: this.page.gallery.images, currentIndex: this.page.gallery.index,
          topSafeAreaVp: this.topInset, bottomSafeAreaVp: this.bottomInset,
          onClose: (): void => this.page.onCloseGallery(),
          onPageChange: (index: number): void => {
            if (this.page.gallery) this.page.gallery.index = index
          }
        })
          .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
      }
      ForEach(this.page.questions, (toolCall: ToolCall, index: number) => {
        Row() {
          AskUserPromptSurface({
            toolCall: toolCall, questionArguments: toolCall.arguments, pendingCount: this.page.questions.length,
            onAnswer: (id: string, answer: string): void => this.page.onAnswer(id, answer)
          }).width('92%').constraintSize({ maxWidth: 560 })
        }
        .width(this.page.chatArea?.width ?? '100%').padding({ left: 12, right: 12 }).justifyContent(FlexAlign.Center)
        .position({ x: this.page.chatArea ? Number(this.page.chatArea.globalPosition.x) - this.originX : 0,
          y: this.page.chatArea ? Number(this.page.chatArea.globalPosition.y) - this.originY +
            Number(this.page.chatArea.height) / 2 : '50%' })
        .translate({ y: '-50%' })
        .opacity(index === this.page.questions.length - 1 ? 1 : 0)
        .visibility(this.page.sidebarVisible ? Visibility.Hidden : Visibility.Visible)
        .hitTestBehavior(index === this.page.questions.length - 1 ? HitTestMode.Default : HitTestMode.BLOCK_DESCENDANTS)
        .zIndex(80 + index)
        .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseOut }))
      }, (toolCall: ToolCall): string => toolCall.id)
    }
    .width('100%').height('100%')
    .onAreaChange((_old: Area, area: Area): void => {
      this.originX = Number(area.globalPosition.x)
      this.originY = Number(area.globalPosition.y)
      const measuredWidth = Number(area.width)
      if (Number.isFinite(measuredWidth) && measuredWidth > 0) {
        this.overlayWidthVp = measuredWidth
      }
      this.originMeasured = true
    })
    .hitTestBehavior(this.page.gallery ? HitTestMode.BLOCK_HIERARCHY : HitTestMode.Transparent)
  }
}
