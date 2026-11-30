import { ToolCall } from '../../models/ChatModels'
import { ChatImageGallery } from '../../utils/ChatImageGallery'
import { AskUserPromptSurface } from '../AskUserPromptSurface'
import { ImagePreview } from '../ImagePreview'

@ObservedV2
export class ChatPageOverlayState {
  @Trace gallery: ChatImageGallery | null = null
  @Trace questions: ToolCall[] = []
  @Trace sidebarVisible: boolean = false
  @Trace chatArea: Area | null = null
  onCloseGallery: () => void = () => {}
  onAnswer: (id: string, answer: string) => void = () => {}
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

  build() {
    Stack() {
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
    })
    .hitTestBehavior(this.page.gallery ? HitTestMode.BLOCK_HIERARCHY : HitTestMode.Transparent)
  }
}
