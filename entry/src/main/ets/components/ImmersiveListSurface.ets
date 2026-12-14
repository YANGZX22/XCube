import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { buildPointLightBorderEffect } from '../utils/HdsVisualEffectUtil'
import { ImmersiveMaterialAnchor } from './ImmersiveMaterialBackdrop'

// 对话、知识库卡片及常规设置分组共用的圆角。
export const LIST_MATERIAL_CARD_RADIUS: number = 22

export function getListCardMargin(manuscript: boolean, index: number): Margin {
  return { top: !manuscript && index === 0 ? 4 : 0, bottom: manuscript ? 0 : 10 }
}

// 列表只替换背板，前景和原生点击、长按、侧滑仍留在原有 Row/ListItem 上。
@ComponentV2
export struct ImmersiveListSurface {
  @Param isImmersive: boolean = false
  @Param receivePointLight: boolean = false
  @Param layoutWidth: Length = '100%'
  @Param layoutHeight: Length | undefined = undefined
  @Param cornerRadius: number | BorderRadiuses = LIST_MATERIAL_CARD_RADIUS
  @Local surfaceWidth: number = 0
  @Local surfaceHeight: number = 0
  @BuilderParam content: () => void

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.isImmersive && this.surfaceWidth > 0 && this.surfaceHeight > 0) {
        ImmersiveMaterialAnchor({
          surfaceWidth: this.surfaceWidth,
          surfaceHeight: this.surfaceHeight,
          cornerRadius: this.cornerRadius,
          materialFactory: () => createAppImmersiveMaterial({
            materialColor: Color.Transparent,
            applyShadow: true,
            // 列表和设置分组的背板不承担交互反馈。
            interactive: false,
            lightEffect: null
          })
        })
      }
      this.content()
    }
    .width(this.layoutWidth)
    .height(this.layoutHeight)
    // 受光边缘与卡片圆角对齐，前景 Row 的固定描边保留在独立节点上。
    .borderRadius(this.receivePointLight ? this.cornerRadius : 0)
    .visualEffect(this.receivePointLight ? buildPointLightBorderEffect() : undefined)
    .clip(false)
    .hitTestBehavior(HitTestMode.Transparent)
    .accessibilityLevel('no')
    // 零占位背板不影响前景测量；高度随原生内容、字号和可用宽度伸缩。
    .onSizeChange((_oldSize: SizeOptions, size: SizeOptions) => {
      const width = Number(size.width)
      const height = Number(size.height)
      if (Number.isFinite(width) && width >= 0 && Math.abs(width - this.surfaceWidth) > 0.1) {
        this.surfaceWidth = width
      }
      if (Number.isFinite(height) && height >= 0 && Math.abs(height - this.surfaceHeight) > 0.1) {
        this.surfaceHeight = height
      }
    })
  }
}
