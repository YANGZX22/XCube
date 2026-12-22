import { ColorMetrics, LengthMetrics, SegmentButtonV2Items, TabSegmentButtonV2, uiMaterial } from '@kit.ArkUI'
import { vibrator } from '@kit.SensorServiceKit'
import { getAppUiState } from '../../state/AppUiState'
import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { isWrappedMaterialApiAvailable, shouldUseWrappedMaterial } from '../../utils/WrappedMaterialSupport'
import { IMMERSIVE_MATERIAL_SHADOW_OUTSET } from '../ImmersiveMaterialBackdrop'

export const IMMERSIVE_SEGMENT_HEIGHT: number = 38
export const IMMERSIVE_SEGMENT_TALL_HEIGHT: number = 48

function linearChannel(channel: number): number {
  const value = channel / 255
  return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4)
}

@ComponentV2
export struct ImmersiveSegmentButton {
  @Require @Param items: SegmentButtonV2Items
  @Require @Param selectedIndex: number
  @Param allowMaterial: boolean = true
  @Param accentIndicator: boolean = false
  @Param accentColor: ResourceColor | undefined = undefined
  @Param trackBackgroundColor: ResourceColor | undefined = undefined
  @Param selectedFontWeight: FontWeight | undefined = undefined
  @Param itemFontSize: number | undefined = undefined
  @Param itemHorizontalPadding: number | undefined = undefined
  @Param segmentHeight: number = IMMERSIVE_SEGMENT_HEIGHT
  @Event onSelectIndex: (index: number) => void = () => {}
  private measuredWidth: number = 0

  private get resolvedAccentColor(): ResourceColor {
    return this.accentColor !== undefined ? this.accentColor : getAppUiState().themePrimary
  }

  private get segmentPadding(): number {
    return this.segmentHeight >= IMMERSIVE_SEGMENT_TALL_HEIGHT ? 4 : 3
  }

  private get segmentItemMinHeight(): number {
    return Math.max(24, this.segmentHeight - this.segmentPadding * 2)
  }

  @Computed
  private get useMaterial(): boolean {
    return this.allowMaterial && shouldUseWrappedMaterial()
  }

  @Computed
  private get backgroundMaterial(): uiMaterial.Material | undefined {
    if (!isWrappedMaterialApiAvailable()) return undefined
    if (!this.useMaterial) return uiMaterial.Material.empty
    const accent = this.resolvedAccentColor
    const tint = typeof accent === 'string' ? withColorAlpha(accent, '14') : Color.Transparent
    return createAppImmersiveMaterial({
      materialColor: this.accentIndicator ? Color.Transparent : tint,
      colorInvert: true,
      interactive: true,
      lightEffect: {}
    })
  }

  @Computed
  private get selectedFontColor(): ResourceColor {
    if (!this.accentIndicator) return this.useMaterial ? $r('sys.color.font_primary') : $r('sys.color.font_on_primary')
    const color = ColorMetrics.resourceColor(this.resolvedAccentColor)
    const luminance = 0.2126 * linearChannel(color.red) + 0.7152 * linearChannel(color.green) +
      0.0722 * linearChannel(color.blue)
    const blackContrast = (luminance + 0.05) / 0.05
    const whiteContrast = 1.05 / (luminance + 0.05)
    return blackContrast >= whiteContrast ? Color.Black : Color.White
  }

  private interceptTouch(event: TouchEvent): HitTestMode {
    const touch = event.changedTouches.length > 0 ? event.changedTouches[0] : event.touches[0]
    if (touch && touch.x >= 0 && touch.x < this.measuredWidth && touch.y >= 0 && touch.y < this.segmentHeight) {
      return HitTestMode.Transparent
    }
    return HitTestMode.BLOCK_DESCENDANTS
  }

  private handleSelectIndex(index: number): void {
    if (index !== this.selectedIndex) {
      vibrator.startVibration({ type: 'preset', effectId: 'haptic.slide' }, { usage: 'touch' }).catch(() => {})
    }
    this.onSelectIndex(index)
  }

  @Builder
  private Segment() {
    TabSegmentButtonV2({
      items: this.items,
      selectedIndex: this.selectedIndex,
      $selectedIndex: (index: number): void => this.handleSelectIndex(index),
      itemFontColor: ColorMetrics.resourceColor($r('sys.color.font_primary')),
      itemSelectedFontColor: ColorMetrics.resourceColor(this.selectedFontColor),
      itemSelectedBackgroundColor: ColorMetrics.resourceColor(this.useMaterial && !this.accentIndicator ?
        (typeof this.resolvedAccentColor === 'string' ?
          withColorAlpha(this.resolvedAccentColor, '33') : this.resolvedAccentColor) :
        this.resolvedAccentColor),
      itemFontSize: this.itemFontSize !== undefined ? LengthMetrics.fp(this.itemFontSize) : undefined,
      itemSelectedFontSize: this.itemFontSize !== undefined ? LengthMetrics.fp(this.itemFontSize) : undefined,
      itemSelectedFontWeight: this.selectedFontWeight,
      itemPadding: this.itemHorizontalPadding !== undefined ? {
        top: LengthMetrics.vp(2),
        bottom: LengthMetrics.vp(2),
        start: LengthMetrics.vp(this.itemHorizontalPadding),
        end: LengthMetrics.vp(this.itemHorizontalPadding)
      } : undefined,
      buttonMinHeight: LengthMetrics.vp(this.segmentHeight),
      itemMinHeight: LengthMetrics.vp(this.segmentItemMinHeight),
      buttonPadding: LengthMetrics.vp(this.segmentPadding),
      backgroundSystemMaterial: this.backgroundMaterial,
      buttonBackgroundColor: ColorMetrics.resourceColor(!this.useMaterial && this.trackBackgroundColor !== undefined ?
        this.trackBackgroundColor : Color.Transparent),
      buttonBackgroundEffect: this.useMaterial || this.trackBackgroundColor !== undefined ? undefined :
        { radius: 24, saturation: 1, brightness: 1, color: Color.Transparent },
      enableStateAnimation: true
    })
      .width('100%')
      .constraintSize({ maxWidth: '100%' })
      .clip(false)
  }

  @Builder
  private MaterialTitle() {
    Column() {
      this.Segment()
    }
    .width('100%')
    .height('100%')
    .padding(IMMERSIVE_MATERIAL_SHADOW_OUTSET)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(Color.Transparent)
    .clip(false)
    .hitTestBehavior(HitTestMode.Transparent)
  }

  build() {
    if (this.useMaterial) {
      // 原生分段按钮在 Navigation 标题栏内绘制材质，外扩空间仅用于阴影和形变。
      Stack({ alignContent: Alignment.TopStart }) {
        Navigation() {}
          .title({ builder: this.MaterialTitle, height: '100%' }, {
            backgroundColor: Color.Transparent, backgroundBlurStyle: BlurStyle.NONE
          })
          .titleMode(NavigationTitleMode.Mini)
          .hideBackButton(true)
          .hideToolBar(true)
          .mode(NavigationMode.Stack)
          .width(`calc(100% + ${IMMERSIVE_MATERIAL_SHADOW_OUTSET * 2}vp)`)
          .height(this.segmentHeight + IMMERSIVE_MATERIAL_SHADOW_OUTSET * 2)
          .position({ x: -IMMERSIVE_MATERIAL_SHADOW_OUTSET, y: -IMMERSIVE_MATERIAL_SHADOW_OUTSET })
          .backgroundColor(Color.Transparent)
          .clip(false)
          .hitTestBehavior(HitTestMode.Transparent)
      }
      .width('100%')
      .height(this.segmentHeight)
      .clip(false)
      .hitTestBehavior(HitTestMode.Transparent)
      .onTouchIntercept((event: TouchEvent): HitTestMode => this.interceptTouch(event))
      .onSizeChange((_oldSize: SizeOptions, size: SizeOptions) => { this.measuredWidth = Number(size.width) })
    } else {
      this.Segment()
    }
  }
}
