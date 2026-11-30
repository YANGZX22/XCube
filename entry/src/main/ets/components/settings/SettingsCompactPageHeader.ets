import { getSettingsTypography } from './SettingsTypography'
import { getAppUiState } from '../../state/AppUiState'
import { getHdsTopNavigationMaskExtraHeight } from '../../utils/HdsVisualEffectUtil'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { PlainNavigationButtonModifier, shouldUseDrawnNavigation } from '../../utils/DrawnNavigationSupport'
import { NavigationBackIcon } from '../NavigationBackIcon'

export const SETTINGS_COMPACT_TITLE_HEIGHT: number = 56

@ComponentV2
export struct SettingsCompactTitleBarContent {
  @Param title: string | Resource = ''
  @Param titleStartInset: number = 64
  @Param titleEndInset: number = 16
  @Event onBack: () => void = () => {}

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row() {
        Text(this.title)
          .font(getSettingsTypography().pageTitle)
          .textAlign(TextAlign.Start)
          .fontColor(getAppUiState().themeTextPrimary)
          .layoutWeight(1)
      }
      .width('100%')
      .height(SETTINGS_COMPACT_TITLE_HEIGHT)
      .padding({ left: this.titleStartInset, right: this.titleEndInset })
      .alignItems(VerticalAlign.Center)
      if (shouldUseDrawnNavigation()) {
        Button({ type: ButtonType.Circle, stateEffect: false }) {
          NavigationBackIcon()
        }
        .width(40)
        .height(40)
        .padding(0)
        .backgroundColor(withColorAlpha(getAppUiState().themePrimary, '12'))
        .borderRadius(20)
        .attributeModifier(new PlainNavigationButtonModifier())
        .position({ x: 16, y: 8 })
        .accessibilityText($r('app.string.action_back'))
        .onClick(() => this.onBack())
      }
    }
    .width('100%')
    .height(SETTINGS_COMPACT_TITLE_HEIGHT)
  }
}

@ComponentV2
export struct SettingsCompactPageHeader {
  @Param title: string | Resource = ''
  @Param topAvoidHeight: number = 0
  @Event onBack: () => void = () => {}

  private get windowWidthVp(): number {
    return getAppUiState().windowWidthVp
  }

  private get windowHeightVp(): number {
    return getAppUiState().windowHeightVp
  }

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  private getMaskExtraHeight(): number {
    return getHdsTopNavigationMaskExtraHeight(this.windowWidthVp, this.windowHeightVp)
  }

  build() {
    Column() {
      Column()
        .width('100%')
        .height(this.px2vp(this.topAvoidHeight))

      SettingsCompactTitleBarContent({
        title: this.title,
        onBack: this.onBack
      })

      Column()
        .width('100%')
        .height(this.getMaskExtraHeight())
        .backgroundColor(withColorAlpha(getAppUiState().themeBackground, '00'))
        .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
    }
    .width('100%')
    .backgroundColor(withColorAlpha(getAppUiState().themeBackground, 'E6'))
    .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
    .renderGroup(true)
  }
}
