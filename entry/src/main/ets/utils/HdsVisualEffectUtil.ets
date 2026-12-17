import uiEffect from '@ohos.graphics.uiEffect'
import { LengthMetrics } from '@kit.ArkUI'
import {
  HdsNavigationBackgroundStyle,
  HdsNavigationTitleBarOptions,
  HdsNavigationMenuItemOptions,
  ScrollEffectType,
  hdsEffect
} from '@kit.UIDesignKit'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from './ColorAlphaUtils'
import { MaterialEffectPreset } from '../config/MaterialEffectPreset'
import { getCardMaterialPreset } from './AppMaterial'
import { shouldUseWrappedMaterial } from './WrappedMaterialSupport'
import { getHdsSystemMaterialEffect } from './HdsMaterialSupport'
import { shouldUseDrawnNavigation } from './DrawnNavigationSupport'
import { DrawnNavigationTitleBuilder } from '../components/DrawnNavigationTitle'

const STATUS_BAR_CONTENT_LIGHT: string = '#1F2329'
const STATUS_BAR_CONTENT_DARK: string = '#F5F7FA'
const TITLE_BAR_BLUR_EFFECTIVE_START_OFFSET: number = 0
const TITLE_BAR_BLUR_EFFECTIVE_END_OFFSET: number = 20

let cachedPointLightBorderEffect: uiEffect.VisualEffect | undefined = undefined
let cachedBrightPointLightBorderEffect: uiEffect.VisualEffect | undefined = undefined

export function buildPointLightBorderEffect(sourceBright: boolean = false): uiEffect.VisualEffect | undefined {
  if (!shouldUseWrappedMaterial() || getCardMaterialPreset() === MaterialEffectPreset.WEAK) {
    return undefined
  }
  if (sourceBright) {
    if (cachedBrightPointLightBorderEffect === undefined) {
      cachedBrightPointLightBorderEffect = new hdsEffect.HdsEffectBuilder()
        .pointLight({
          sourceType: hdsEffect.PointLightSourceType.BRIGHT,
          illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER
        })
        .buildEffect()
    }
    return cachedBrightPointLightBorderEffect
  }
  if (cachedPointLightBorderEffect === undefined) {
    cachedPointLightBorderEffect = new hdsEffect.HdsEffectBuilder()
      .pointLight({
        sourceType: hdsEffect.PointLightSourceType.NONE,
        illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER
      })
      .buildEffect()
  }
  return cachedPointLightBorderEffect
}

export class HdsTopNavigationBlurOptions {
  startPaddingVp: number = 0
  endPaddingVp: number = 0
  materialType: number = 100
  materialLevel: number = getAppUiState().materialLevel
  windowWidthVp: number = 0
  windowHeightVp: number = 0
  maskExtraHeightVp: number = 20
  blurEffectiveEndOffsetVp: number = TITLE_BAR_BLUR_EFFECTIVE_END_OFFSET
  enableScrollEffect: boolean = true
  menuItems: Array<HdsNavigationMenuItemOptions> = []
  // HdsNavigation 默认最多展示 3 个菜单图标，超出的会折叠进“更多”。
  // 需要平铺更多入口时由调用方显式抬高。
  menuMaxCount: number = 3
  stackBuilder: () => void = (): void => {}
  bottomBuilder: () => void = (): void => {}
  bottomBuilderHeightVp: number = 0
}

export function getHdsTopNavigationMaskExtraHeight(windowWidthVp: number, windowHeightVp: number,
  portraitHeightVp: number = 20, landscapeHeightVp: number = 16): number {
  return windowWidthVp > windowHeightVp ? landscapeHeightVp : portraitHeightVp
}

export function getHdsTopNavigationBlurEffectiveEndOffset(windowWidthVp: number, windowHeightVp: number): number {
  return TITLE_BAR_BLUR_EFFECTIVE_END_OFFSET
}

// 聊天页与侧栏常驻渐变模糊：进入对话即位于列表底部且页面内含横向工具排 Scroll，
// 关闭 enableScrollEffect 并在 originalStyle 启用渐变模糊，避免首帧无模糊或横向滑回最左端把顶部模糊清掉。
export function createChatTitleBarBlurOptions(stackBuilder: () => void): HdsTopNavigationBlurOptions {
  const state = getAppUiState()
  const options = new HdsTopNavigationBlurOptions()
  options.startPaddingVp = 16
  options.endPaddingVp = 16
  options.materialType = state.materialType
  options.materialLevel = state.materialLevel
  options.windowWidthVp = state.windowWidthVp
  options.windowHeightVp = state.windowHeightVp
  options.maskExtraHeightVp = 24
  options.blurEffectiveEndOffsetVp = getHdsTopNavigationBlurEffectiveEndOffset(state.windowWidthVp, state.windowHeightVp)
  options.enableScrollEffect = false
  options.stackBuilder = stackBuilder
  return options
}

export function getHdsTopNavigationContentTopPadding(topAvoidHeightVp: number, windowWidthVp: number,
  windowHeightVp: number, titleHeightVp: number = 56): number {
  return topAvoidHeightVp + titleHeightVp + getHdsTopNavigationMaskExtraHeight(windowWidthVp, windowHeightVp)
}

export function getHdsTopNavigationScrollEffectType(materialType: number): ScrollEffectType {
  return ScrollEffectType.GRADIENT_BLUR
}

export function getHdsStatusBarContentColor(): string {
  return getAppUiState().isDarkMode ? STATUS_BAR_CONTENT_DARK : STATUS_BAR_CONTENT_LIGHT
}

export function getHdsTopNavigationInitialBlurRadius(materialType: number): number {
  return materialType === 0 ? 0 : 8
}

function getHdsTopNavigationOriginBackgroundColor(): string {
  return withColorAlpha(getAppUiState().themeBackground, '00')
}

function getHdsTopNavigationScrolledBackgroundColor(): string {
  return withColorAlpha(getAppUiState().themeBackground, 'E6')
}

export function getHdsTopNavigationBlurRadius(materialType: number, materialLevel: number,
  windowWidthVp: number, windowHeightVp: number): number {
  if (materialType === 0) {
    return 0
  }
  const isLandscape = windowWidthVp > windowHeightVp
  if (materialLevel === 0) {
    return isLandscape ? 20 : 26
  }
  if (materialLevel === 1) {
    return isLandscape ? 18 : 22
  }
  if (materialLevel === 2) {
    return isLandscape ? 14 : 18
  }
  return isLandscape ? 16 : 22
}

export function buildHdsTopNavigationTitleBarOptions(
  options: HdsTopNavigationBlurOptions, builderOwner: Object): HdsNavigationTitleBarOptions {
  const useDrawnTitle = shouldUseDrawnNavigation()
  const blurBackgroundStyle: HdsNavigationBackgroundStyle = {
    backgroundColor: $r('sys.color.ohos_id_color_background_transparent'),
    maskExtraHeight: options.maskExtraHeightVp,
    blurRadius: undefined
  }
  return {
    padding: {
      start: LengthMetrics.vp(options.startPaddingVp),
      end: LengthMetrics.vp(options.endPaddingVp)
    },
    content: {
      title: {
        mainTitle: ' '
      },
      menu: {
        value: useDrawnTitle ? [] : options.menuItems,
        maxCount: options.menuMaxCount
      },
      stackBuilder: useDrawnTitle ? DrawnNavigationTitleBuilder.bind(builderOwner, options.stackBuilder,
        options.menuItems, options.endPaddingVp) : options.stackBuilder,
      bottomBuilder: {
        builder: options.bottomBuilder,
        height: options.bottomBuilderHeightVp
      }
    },
    style: {
      // 顶部两种模式共用原有渐变模糊范围和滚动响应；只替换沉浸材质与按钮外观。
      blurStrategy: undefined,
      scrollEffectOpts: {
        enableScrollEffect: options.enableScrollEffect,
        scrollEffectType: getHdsTopNavigationScrollEffectType(options.materialType),
        blurEffectiveStartOffset: LengthMetrics.vp(TITLE_BAR_BLUR_EFFECTIVE_START_OFFSET),
        blurEffectiveEndOffset: LengthMetrics.vp(options.blurEffectiveEndOffsetVp)
      },
      // 仅切换材质：降级显式传 NONE，恢复后沿用用户所选类型和等级；模糊配置独立保留。
      systemMaterialEffect: getHdsSystemMaterialEffect(options.materialType, options.materialLevel),
      scrollEffectStyle: {
        backgroundStyle: blurBackgroundStyle,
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
        backgroundStyle: options.enableScrollEffect ? undefined : blurBackgroundStyle,
        contentStyle: {
          titleStyle: {
            mainTitleColor: Color.Black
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
    avoidLayoutSafeArea: true,
    enableComponentSafeArea: false
  }
}

export function buildHdsTopNavigationTitleBarOptionsForPage(materialType: number, materialLevel: number,
  windowWidthVp: number, windowHeightVp: number, stackBuilder: () => void,
  menuItems: Array<HdsNavigationMenuItemOptions>, builderOwner: Object): HdsNavigationTitleBarOptions {
  const options = new HdsTopNavigationBlurOptions()
  options.startPaddingVp = 16
  options.endPaddingVp = 16
  options.materialType = materialType
  options.materialLevel = materialLevel
  options.windowWidthVp = windowWidthVp
  options.windowHeightVp = windowHeightVp
  options.maskExtraHeightVp = getHdsTopNavigationMaskExtraHeight(windowWidthVp, windowHeightVp)
  options.blurEffectiveEndOffsetVp = getHdsTopNavigationBlurEffectiveEndOffset(windowWidthVp, windowHeightVp)
  options.stackBuilder = stackBuilder
  options.menuItems = menuItems
  return buildHdsTopNavigationTitleBarOptions(options, builderOwner)
}
