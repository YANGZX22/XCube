import { SymbolGlyphModifier, uiMaterial } from '@kit.ArkUI'
import { getAppUiState } from '../state/AppUiState'
import { createAppImmersiveMaterial, getArkUiHardwareLevel, getCardMaterialPreset, isAppMaterialEnabled,
  isWrappedMaterialApiAvailable } from './AppMaterial'
import { MaterialEffectPreset } from '../config/MaterialEffectPreset'
import { getBlurBottomShadow } from './BlurShadowUtils'

export { isWrappedMaterialApiAvailable } from './AppMaterial'

export const APP_MENU_FONT_SIZE: number = 14
export const APP_MENU_ICON_SIZE: number = 16
export const APP_MENU_BORDER_RADIUS: number = 14
export const APP_MENU_ITEM_FONT: Font = {
  size: APP_MENU_FONT_SIZE,
  weight: FontWeight.Medium
}
export const APP_MENU_ITEM_SELECTED_FONT: Font = {
  size: APP_MENU_FONT_SIZE,
  weight: FontWeight.Medium
}

export function createMenuSymbolIcon(symbol: Resource, color?: ResourceColor): SymbolGlyphModifier {
  const modifier = new SymbolGlyphModifier(symbol)
    .fontSize(APP_MENU_ICON_SIZE)
    .fontWeight(FontWeight.Medium)
  if (color !== undefined) {
    modifier.fontColor([color])
  }
  return modifier
}

// 延迟到版本检查通过后，才访问 ImmersiveStyle 或创建 Material。
export type WrappedMaterialFactory = () => uiMaterial.Material | undefined

export function shouldUseWrappedMaterial(): boolean {
  return isAppMaterialEnabled() && getArkUiHardwareLevel() !== undefined
}

export function createStaticMaterial(materialColor: ResourceColor = Color.Transparent): uiMaterial.Material | undefined {
  return createAppImmersiveMaterial({
    materialColor: materialColor,
    interactive: false,
    lightEffect: null
  })
}

export function getStaticSheetMaterial(): uiMaterial.Material | undefined {
  return createStaticMaterial()
}

export function getPopupMaterial(): uiMaterial.Material | undefined {
  return createAppImmersiveMaterial()
}

function getThinMenuBlurEffect(): BackgroundEffectOptions {
  return {
    radius: 12,
    saturation: 1,
    brightness: 1,
    color: Color.Transparent,
    policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
    inactiveColor: Color.Transparent
  }
}

let cachedMenuMaterialKey: string = ''
let cachedMenuMaterial: uiMaterial.Material | undefined = undefined

function getCachedMenuSystemMaterial(): uiMaterial.Material | undefined {
  const state = getAppUiState()
  const key = `${state.cardMaterialPreset}:${state.visualEffectsMode}:${state.isDarkMode ? 'd' : 'l'}:${state.forceWrappedMaterialBlur ? '1' : '0'}`
  if (key !== cachedMenuMaterialKey) {
    cachedMenuMaterialKey = key
    cachedMenuMaterial = createAppImmersiveMaterial({
      materialColor: Color.Transparent,
      applyShadow: true
    })
  }
  return cachedMenuMaterial
}

export function getAppMenuOptions(options: MenuOptions = {}): MenuOptions {
  const useMaterial = shouldUseWrappedMaterial()
  options.systemMaterial = getCachedMenuSystemMaterial()
  options.backgroundColor = useMaterial ? undefined : Color.Transparent
  options.backgroundBlurStyle = useMaterial ? undefined : BlurStyle.NONE
  options.backgroundEffect = useMaterial ? undefined : getThinMenuBlurEffect()
  return options
}

export class SelectMaterialModifier implements AttributeModifier<SelectAttribute> {
  private readonly useMaterial: boolean = shouldUseWrappedMaterial()
  private readonly menuOptions: MenuOptions = getAppMenuOptions()
  private readonly trigger: 'material' | 'plain'
  private readonly triggerMaterial: uiMaterial.Material | undefined

  constructor(trigger: 'material' | 'plain' = 'material',
    makeTriggerMaterial: WrappedMaterialFactory = () => createAppImmersiveMaterial({
      materialColor: Color.Transparent, applyShadow: true, interactive: false, lightEffect: null
    })) {
    this.trigger = trigger
    if (this.useMaterial) {
      this.triggerMaterial = trigger === 'plain' ? uiMaterial.Material.empty : makeTriggerMaterial()
    }
  }

  applyNormalAttribute(select: SelectAttribute): void {
    select.backgroundColor(Color.Transparent)
    select.optionFont(APP_MENU_ITEM_FONT)
    select.selectedOptionFont(APP_MENU_ITEM_SELECTED_FONT)
    if (isWrappedMaterialApiAvailable()) {
      select.menuBackgroundColor(this.menuOptions.backgroundColor)
      select.menuBackgroundBlurStyle(this.menuOptions.backgroundBlurStyle)
      select.menuBackgroundEffect(this.menuOptions.backgroundEffect)
      select.menuSystemMaterial(this.menuOptions.systemMaterial)
    } else {
      select.menuBackgroundColor(Color.Transparent)
      select.menuBackgroundBlurStyle(BlurStyle.COMPONENT_THIN)
    }
    if (this.useMaterial) {
      select.backgroundBlurStyle(BlurStyle.NONE)
      select.systemMaterial(this.triggerMaterial)
      // 弱档位材质不渲染阴影，选择框仍补一层轻量轮廓阴影，与输入框保持一致。
      if (this.trigger === 'material' && getCardMaterialPreset() === MaterialEffectPreset.WEAK) {
        select.shadow(getBlurBottomShadow())
      }
      return
    }

    if (isWrappedMaterialApiAvailable()) {
      select.systemMaterial(uiMaterial.Material.empty)
    }
    select.backgroundBlurStyle(this.trigger === 'plain' ? BlurStyle.NONE : BlurStyle.COMPONENT_THIN)
    if (this.trigger === 'material') {
      select.shadow(getBlurBottomShadow())
    }
  }
}

// 支持材质的设备在降级时显式清除旧材质；低版本不访问 systemMaterial 或 Material.empty。
export class WrappedMaterialModifier implements AttributeModifier<CommonAttribute> {
  private readonly material: uiMaterial.Material | undefined
  private readonly useMaterial: boolean
  private readonly fallbackShadow: boolean

  constructor(material: uiMaterial.Material | undefined, fallbackShadow: boolean = false) {
    this.useMaterial = shouldUseWrappedMaterial()
    this.material = material
    this.fallbackShadow = fallbackShadow
  }

  private applyStateMaterial(instance: CommonAttribute): void {
    const apiAvailable = isWrappedMaterialApiAvailable()
    if (this.useMaterial) {
      instance.systemMaterial(this.material ?? uiMaterial.Material.empty)
    } else {
      if (apiAvailable) {
        // undefined 可能跟随系统默认材质；empty 才是组件级明确关闭。
        instance.systemMaterial(uiMaterial.Material.empty)
      }
      instance.backgroundColor(Color.Transparent).backdropBlur(24)
      if (this.fallbackShadow) {
        instance.shadow(getBlurBottomShadow())
      }
    }
  }

  applyNormalAttribute(instance: CommonAttribute): void {
    this.applyStateMaterial(instance)
  }

  applyPressedAttribute(instance: CommonAttribute): void {
    this.applyStateMaterial(instance)
  }

  applyFocusedAttribute(instance: CommonAttribute): void {
    this.applyStateMaterial(instance)
  }

  applyDisabledAttribute(instance: CommonAttribute): void {
    this.applyStateMaterial(instance)
  }
}
