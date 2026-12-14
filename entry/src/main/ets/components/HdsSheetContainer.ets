import { LengthMetrics, SymbolGlyphModifier } from '@kit.ArkUI'
import {
  BlurStrategy,
  HdsNavigation,
  HdsNavigationBackgroundStyle,
  HdsNavigationMenuItemOptions,
  HdsNavigationTitleBarOptions,
  HdsNavigationTitleMode
} from '@kit.UIDesignKit'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import {
  DRAWN_TITLE_ACTION_SIZE,
  getDrawnNavigationBorder,
  PlainNavigationButtonModifier,
  shouldUseDrawnNavigation
} from '../utils/DrawnNavigationSupport'
import { getHdsSystemMaterialEffect } from '../utils/HdsMaterialSupport'
import { getHdsTopNavigationScrollEffectType } from '../utils/HdsVisualEffectUtil'
import { DrawnNavigationTitleBuilder } from './DrawnNavigationTitle'
import { NavigationBackIcon } from './NavigationBackIcon'

export const HDS_SHEET_TITLE_BAR_HEIGHT: number = 56
const HDS_SHEET_HORIZONTAL_PADDING: number = 16
const HDS_SHEET_MASK_EXTRA_HEIGHT: number = 16
const HDS_SHEET_BLUR_END_OFFSET: number = 20
// 滚动叠层与自适应弹窗内容顶部留白 = 标题栏 56vp + 渐变模糊延展 16vp，避免首行内容落入顶部模糊区。
export const HDS_SHEET_CONTENT_TOP_PADDING: number = HDS_SHEET_TITLE_BAR_HEIGHT + HDS_SHEET_MASK_EXTRA_HEIGHT
// 非叠层固定布局弹窗关闭标题栏背景模糊，仅保留 8vp 呼吸间距。
export const HDS_SHEET_NON_OVERLAY_TOP_PADDING: number = HDS_SHEET_TITLE_BAR_HEIGHT + 8

/**
 * bindSheet 统一的 HdsNavigation 容器。
 *
 * - 统一采用 HdsNavigation MINI 标题栏与左上角返回按钮关闭弹窗；
 * - fillHeight=true 适用于 SheetSize.LARGE / MEDIUM / 百分比高度弹窗；
 * - fillHeight=false 适用于 SheetSize.FIT_CONTENT 弹窗，自动测量内容高度并支持超屏滚动。
 */
@ComponentV2
export struct HdsSheetContainer {
  @Param title: ResourceStr = ''
  @Param titleFont: Font = { size: 17, weight: FontWeight.Bold }
  @Param titleColor: ResourceColor = $r('app.color.text_primary')
  @Param showBackButton: boolean = true
  @Param backEnabled: boolean = true
  @Param showTrailing: boolean = false
  @Param trailingSymbol: Resource = $r('sys.symbol.checkmark')
  @Param trailingColor: ResourceColor = $r('app.color.text_primary')
  @Param trailingEnabled: boolean = true
  @Param trailingLoading: boolean = false
  @Param trailingLabel: ResourceStr = ''
  @Param showSecondaryTrailing: boolean = false
  @Param secondaryTrailingSymbol: Resource = $r('sys.symbol.clean')
  @Param secondaryTrailingColor: ResourceColor = $r('app.color.status_error')
  @Param secondaryTrailingEnabled: boolean = true
  @Param secondaryTrailingLabel: ResourceStr = ''
  @Param fillHeight: boolean = true
  @Param overlayTitleBar: boolean = false
  @Param enableScrollEffect: boolean = true
  @Param initialFitHeight: number = 280
  @Param maxFitHeightRatio: number = 0.86
  @Param backgroundColorValue: ResourceColor = Color.Transparent
  @Event onBack: () => void = (): void => {}
  @Event onTrailingClick: () => void = (): void => {}
  @Event onSecondaryTrailingClick: () => void = (): void => {}
  @BuilderParam content: () => void

  @Local private measuredFitHeight: number = 0

  private get titleStartInset(): number {
    return this.showBackButton ? 64 : HDS_SHEET_HORIZONTAL_PADDING
  }

  private get trailingSlotCount(): number {
    let count = 0
    if (this.showTrailing) {
      count += 1
    }
    if (this.showSecondaryTrailing && !this.trailingLoading) {
      count += 1
    }
    return count
  }

  private get titleEndInset(): number {
    const count = this.trailingSlotCount
    if (count >= 2) {
      return 112
    }
    if (count === 1) {
      return 64
    }
    return HDS_SHEET_HORIZONTAL_PADDING
  }

  private get maxFitSheetHeight(): number {
    const windowHeight = getAppUiState().windowHeightVp
    if (windowHeight > 0) {
      return Math.max(300, Math.floor(windowHeight * this.maxFitHeightRatio))
    }
    return 640
  }

  private get resolvedFitHeight(): number {
    if (this.measuredFitHeight <= 0) {
      return Math.min(this.maxFitSheetHeight, Math.max(this.initialFitHeight, HDS_SHEET_CONTENT_TOP_PADDING + 120))
    }
    return Math.min(this.maxFitSheetHeight, Math.ceil(this.measuredFitHeight))
  }

  private buildMenuItems(): Array<HdsNavigationMenuItemOptions> {
    const items: Array<HdsNavigationMenuItemOptions> = []
    if (this.showSecondaryTrailing && !this.trailingLoading) {
      const secondaryIcon = new SymbolGlyphModifier(this.secondaryTrailingSymbol)
      secondaryIcon.fontSize(20)
      secondaryIcon.fontColor([this.secondaryTrailingColor])
      items.push({
        content: {
          label: this.secondaryTrailingLabel !== '' ? this.secondaryTrailingLabel : $r('app.string.delete'),
          icon: secondaryIcon,
          isEnabled: this.secondaryTrailingEnabled,
          action: (): void => {
            if (this.secondaryTrailingEnabled) {
              this.onSecondaryTrailingClick()
            }
          }
        }
      })
    }
    if (this.showTrailing && !this.trailingLoading) {
      const trailingIcon = new SymbolGlyphModifier(this.trailingSymbol)
      trailingIcon.fontSize(20)
      trailingIcon.fontColor([this.trailingColor])
      items.push({
        content: {
          label: this.trailingLabel !== '' ? this.trailingLabel : $r('app.string.save'),
          icon: trailingIcon,
          isEnabled: this.trailingEnabled,
          action: (): void => {
            if (this.trailingEnabled) {
              this.onTrailingClick()
            }
          }
        }
      })
    }
    return items
  }

  @Builder
  private SheetTitleContentBuilder() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row() {
        Text(this.title)
          .font(this.titleFont)
          .fontColor(this.titleColor)
          .textAlign(TextAlign.Start)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .height(HDS_SHEET_TITLE_BAR_HEIGHT)
      .padding({ left: this.titleStartInset, right: this.titleEndInset })
      .alignItems(VerticalAlign.Center)

      if (this.showBackButton && shouldUseDrawnNavigation()) {
        Button({ type: ButtonType.Circle, stateEffect: false }) {
          NavigationBackIcon()
        }
        .width(DRAWN_TITLE_ACTION_SIZE)
        .height(DRAWN_TITLE_ACTION_SIZE)
        .padding(0)
        .backgroundColor(withColorAlpha(getAppUiState().themePrimary, '12'))
        .borderRadius(DRAWN_TITLE_ACTION_SIZE / 2)
        .border(getDrawnNavigationBorder())
        .attributeModifier(new PlainNavigationButtonModifier())
        .enabled(this.backEnabled)
        .opacity(this.backEnabled ? 1 : 0.4)
        .position({ x: HDS_SHEET_HORIZONTAL_PADDING, y: 8 })
        .accessibilityText($r('app.string.action_back'))
        .onClick((): void => {
          if (this.backEnabled) {
            this.onBack()
          }
        })
      }

      if (this.showTrailing && this.trailingLoading) {
        Row() {
          LoadingProgress()
            .width(20)
            .height(20)
            .color(this.trailingColor)
        }
        .width(DRAWN_TITLE_ACTION_SIZE)
        .height(DRAWN_TITLE_ACTION_SIZE)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .position({ x: '100%', y: 8 })
        .translate({ x: -HDS_SHEET_HORIZONTAL_PADDING - DRAWN_TITLE_ACTION_SIZE })
      }
    }
    .width('100%')
    .height(HDS_SHEET_TITLE_BAR_HEIGHT)
  }

  @Builder
  private DrawnTitleStackBuilder() {
    DrawnNavigationTitleBuilder(
      (): void => this.SheetTitleContentBuilder(),
      this.buildMenuItems(),
      HDS_SHEET_HORIZONTAL_PADDING
    )
  }

  private buildTitleBarOptions(): HdsNavigationTitleBarOptions {
    const state = getAppUiState()
    const useDrawnTitle = shouldUseDrawnNavigation()
    const menuItems = this.buildMenuItems()
    const clearBackgroundStyle: HdsNavigationBackgroundStyle = {
      backgroundColor: $r('sys.color.ohos_id_color_background_transparent'),
      maskExtraHeight: 0,
      blurRadius: 0
    }
    const blurBackgroundStyle: HdsNavigationBackgroundStyle = {
      backgroundColor: $r('sys.color.ohos_id_color_background_transparent'),
      maskExtraHeight: HDS_SHEET_MASK_EXTRA_HEIGHT,
      blurRadius: undefined
    }
    const useScrollBlur = this.enableScrollEffect && (!this.fillHeight || this.overlayTitleBar)
    // SDK 枚举数值：DISABLE = 1；非叠层弹窗关闭标题栏背景模糊，避免默认 32vp 模糊遮挡首行内容。
    const titleBarBlurStrategy: BlurStrategy | undefined = useScrollBlur ? undefined : (1 as BlurStrategy)
    return {
      padding: {
        start: LengthMetrics.vp(HDS_SHEET_HORIZONTAL_PADDING),
        end: LengthMetrics.vp(HDS_SHEET_HORIZONTAL_PADDING)
      },
      content: {
        title: {
          mainTitle: ' '
        },
        backIcon: this.showBackButton && !useDrawnTitle ? {
          label: $r('app.string.action_back'),
          isEnabled: this.backEnabled,
          action: (): void => {
            if (this.backEnabled) {
              this.onBack()
            }
          }
        } : undefined,
        menu: {
          value: useDrawnTitle ? [] : menuItems,
          maxCount: 3
        },
        stackBuilder: useDrawnTitle
          ? (): void => this.DrawnTitleStackBuilder()
          : (): void => this.SheetTitleContentBuilder()
      },
      style: {
        blurStrategy: titleBarBlurStrategy,
        scrollEffectOpts: {
          enableScrollEffect: useScrollBlur,
          scrollEffectType: getHdsTopNavigationScrollEffectType(state.materialType),
          blurEffectiveStartOffset: LengthMetrics.vp(0),
          blurEffectiveEndOffset: LengthMetrics.vp(HDS_SHEET_BLUR_END_OFFSET)
        },
        systemMaterialEffect: getHdsSystemMaterialEffect(state.materialType, state.materialLevel),
        scrollEffectStyle: {
          backgroundStyle: useScrollBlur ? blurBackgroundStyle : clearBackgroundStyle,
          contentStyle: {
            titleStyle: {
              mainTitleColor: $r('sys.color.font_primary')
            },
            menuStyle: {
              backgroundColor: $r('sys.color.ohos_id_color_background_transparent'),
              iconColor: $r('sys.color.icon_primary')
            },
            backIconStyle: {
              backgroundColor: $r('sys.color.ohos_id_color_background_transparent'),
              iconColor: $r('sys.color.icon_primary')
            }
          }
        },
        originalStyle: {
          backgroundStyle: clearBackgroundStyle,
          contentStyle: {
            titleStyle: {
              mainTitleColor: $r('sys.color.font_primary')
            },
            menuStyle: {
              backgroundColor: $r('sys.color.ohos_id_color_background_transparent'),
              iconColor: $r('sys.color.icon_primary')
            },
            backIconStyle: {
              backgroundColor: $r('sys.color.ohos_id_color_background_transparent'),
              iconColor: $r('sys.color.icon_primary')
            }
          }
        }
      },
      avoidLayoutSafeArea: false,
      enableComponentSafeArea: false
    }
  }

  build() {
    if (this.fillHeight) {
      HdsNavigation() {
        if (this.overlayTitleBar) {
          this.content()
        } else {
          Column() {
            this.content()
          }
          .width('100%')
          .height('100%')
          .padding({ top: HDS_SHEET_NON_OVERLAY_TOP_PADDING })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.backgroundColorValue)
      .titleBar(this.buildTitleBarOptions())
      .titleMode(HdsNavigationTitleMode.MINI)
      .hideBackButton(!this.showBackButton || shouldUseDrawnNavigation())
      .hideToolBar(true)
      .mode(NavigationMode.Stack)
    } else {
      HdsNavigation() {
        Scroll() {
          Column() {
            Blank()
              .width('100%')
              .height(HDS_SHEET_CONTENT_TOP_PADDING)

            this.content()
          }
          .width('100%')
          .onSizeChange((_previous: SizeOptions, current: SizeOptions): void => {
            const measured = Number(current.height)
            if (Number.isFinite(measured) && measured > HDS_SHEET_CONTENT_TOP_PADDING &&
              Math.abs(measured - this.measuredFitHeight) > 0.5) {
              this.measuredFitHeight = measured
            }
          })
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height(this.resolvedFitHeight)
      .backgroundColor(this.backgroundColorValue)
      .titleBar(this.buildTitleBarOptions())
      .titleMode(HdsNavigationTitleMode.MINI)
      .hideBackButton(!this.showBackButton || shouldUseDrawnNavigation())
      .hideToolBar(true)
      .mode(NavigationMode.Stack)
    }
  }
}
