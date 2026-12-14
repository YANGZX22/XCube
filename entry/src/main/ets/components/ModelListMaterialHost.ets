import { ImmersiveListSurface } from './ImmersiveListSurface'

const MODEL_LIST_HOST_CORNER_RADIUS: number = 20

// 背板严格限定在剩余可视区高度内，避免内部 List 高度失控或拖动时带动整个 bindSheet 上下位移。
@ComponentV2
export struct ModelListMaterialHost {
  @Param useMaterial: boolean = true
  @BuilderParam content: () => void

  build() {
    Column() {
      if (this.useMaterial) {
        ImmersiveListSurface({
          isImmersive: true,
          layoutWidth: '100%',
          layoutHeight: '100%',
          cornerRadius: MODEL_LIST_HOST_CORNER_RADIUS
        }) {
          Column() {
            this.content()
          }
          .width('100%')
          .height('100%')
          .borderRadius(MODEL_LIST_HOST_CORNER_RADIUS)
          .clip(true)
        }
      } else {
        Column() {
          this.content()
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .layoutWeight(1)
    .padding({
      left: this.useMaterial ? 16 : 0,
      right: this.useMaterial ? 16 : 0,
      bottom: this.useMaterial ? 12 : 0
    })
  }
}
