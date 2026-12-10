import { MDBaseController } from '../controller/BaseController'

@Component
export struct RichBlockSurface {
  @Consume markdownUnion: string
  @Prop inset: number = 0
  @Prop radius: number = 14
  @Prop showBackdrop: boolean = true
  @BuilderParam content: () => void

  private shouldRenderBackdrop(): boolean {
    return this.showBackdrop &&
      MDBaseController.getMarkdownController(this.markdownUnion).richBlockBackdrop !== undefined
  }

  build() {
    if (this.shouldRenderBackdrop()) {
      Stack({ alignContent: Alignment.TopStart }) {
        MDBaseController.getMarkdownController(this.markdownUnion).richBlockBackdrop!.builder(this.radius)
        Column() {
          this.content()
        }
        .width('100%')
        .padding(this.inset)
      }
      .width('100%')
      .height(LayoutPolicy.wrapContent)
      .clip(false)
      .hitTestBehavior(HitTestMode.Transparent)
      .accessibilityLevel('no')
    } else {
      Column() {
        this.content()
      }
      .width('100%')
    }
  }
}
