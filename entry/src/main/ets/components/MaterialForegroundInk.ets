import { uiMaterial } from '@kit.ArkUI'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'

// The title and gallery use this same system foreground behind their respective alpha masks.
@ComponentV2
export struct MaterialForegroundInk {
  @Param colorInvert: boolean = false
  @Param fallbackColor: ResourceColor = Color.White

  @Computed
  private get material(): uiMaterial.Material | undefined {
    if (!this.colorInvert) return uiMaterial.Material.empty
    return createAppImmersiveMaterial({
      materialColor: Color.Transparent, colorInvert: true, applyShadow: false, interactive: false, lightEffect: null
    })
  }

  build() {
    Stack() {
      Image($r('app.media.title_foreground_fill'))
        .width('100%').height('100%').objectFit(ImageFit.Fill).syncLoad(true)
        .fillColor(this.colorInvert ? $r('sys.color.font_primary') : this.fallbackColor)
        .blendMode(BlendMode.SRC, BlendApplyType.FAST)
        .draggable(false)
    }
    .width('100%').height('100%')
    .systemMaterial(this.material)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no-hide-descendants')
  }
}
