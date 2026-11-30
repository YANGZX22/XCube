import { shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'

// 一份列表共用底部 TabBar 的材质作用域，滚动和侧滑由内容里的 List 处理。
@ComponentV2
export struct ListMaterialScope {
  @BuilderParam content: () => void

  build() {
    if (shouldUseWrappedMaterial()) {
      Tabs({ barPosition: BarPosition.End }) {
        TabContent() {}
          .tabBar(this.content)
      }
      .width('100%')
      .height('100%')
      .barWidth('100%')
      .barHeight('100%')
      .barMode(BarMode.Fixed)
      .barOverlap(false)
      .scrollable(false)
      .fadingEdge(false)
      .divider(null)
      .backgroundColor(Color.Transparent)
      .barBackgroundColor(Color.Transparent)
      .barBackgroundBlurStyle(BlurStyle.NONE)
      .hitTestBehavior(HitTestMode.Transparent)
      .accessibilityLevel('no')
    } else {
      this.content()
    }
  }
}
