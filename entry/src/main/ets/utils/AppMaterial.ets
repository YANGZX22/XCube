import { uiMaterial } from '@kit.ArkUI'
import { deviceInfo } from '@kit.BasicServicesKit'
import { hdsMaterial } from '@kit.UIDesignKit'
import { MaterialEffectPreset, normalizeCardMaterialPreset } from '../config/MaterialEffectPreset'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from './ColorAlphaUtils'

const OPAQUE_HEX_COLOR: RegExp = /^#(?:[0-9a-f]{3}|[0-9a-f]{6}|ff[0-9a-f]{6})$/i
let materialApiAvailable: boolean | undefined = undefined

export function isWrappedMaterialApiAvailable(): boolean {
  if (materialApiAvailable !== undefined) return materialApiAvailable
  try {
    materialApiAvailable = typeof deviceInfo.apiAvailable === 'function' && deviceInfo.apiAvailable('26.0.0')
    return materialApiAvailable
  } catch (_) {
    return false
  }
}

let hdsMaterialTypes: hdsMaterial.MaterialType[] | undefined = undefined
let arkUiHardwareLevel: uiMaterial.MaterialLevel | null | undefined = undefined

export function isAppMaterialEnabled(): boolean {
  return !getAppUiState().forceWrappedMaterialBlur && isWrappedMaterialApiAvailable()
}

export function getArkUiHardwareLevel(): uiMaterial.MaterialLevel | undefined {
  if (arkUiHardwareLevel !== undefined) return arkUiHardwareLevel ?? undefined
  if (!isWrappedMaterialApiAvailable()) return undefined
  try {
    arkUiHardwareLevel = uiMaterial.isImmersiveMaterialSupported() ? uiMaterial.getGlobalMaterialLevel() : null
    return arkUiHardwareLevel ?? undefined
  } catch (_) {
    return undefined
  }
}

export function supportsArkUiMaterialStyles(): boolean {
  const level = getArkUiHardwareLevel()
  return level !== undefined &&
    (level === uiMaterial.MaterialLevel.EXQUISITE || level === uiMaterial.MaterialLevel.GENTLE)
}

function getHdsMaterialTypes(): hdsMaterial.MaterialType[] {
  if (hdsMaterialTypes !== undefined) return hdsMaterialTypes
  if (!isWrappedMaterialApiAvailable()) return []
  try {
    hdsMaterialTypes = hdsMaterial.getSystemMaterialTypes()
    return hdsMaterialTypes
  } catch (_) {
    return []
  }
}

export function supportsHdsImmersiveMaterial(): boolean {
  return isWrappedMaterialApiAvailable() && getHdsMaterialTypes().includes(hdsMaterial.MaterialType.IMMERSIVE)
}

export function supportsHdsNavigationMaterial(): boolean {
  return supportsHdsImmersiveMaterial() || (isWrappedMaterialApiAvailable() &&
    getHdsMaterialTypes().includes(hdsMaterial.MaterialType.ADAPTIVE))
}

export function getCardMaterialPreset(requested: number = getAppUiState().cardMaterialPreset): MaterialEffectPreset {
  const preset = normalizeCardMaterialPreset(requested)
  return preset === MaterialEffectPreset.STRONG && !supportsArkUiMaterialStyles() ? MaterialEffectPreset.BALANCED : preset
}

export function canInvertCardMaterialColors(): boolean {
  return isAppMaterialEnabled() && supportsArkUiMaterialStyles() && getCardMaterialPreset() !== MaterialEffectPreset.WEAK
}

// 故事主题背景带有插画明暗层次，ChatPage 组件禁用材质自动反色以保持清晰一致的前景对比度。
export function canInvertChatMaterialColors(): boolean {
  if (getAppUiState().chatBackgroundDesign !== '') {
    return false
  }
  return canInvertCardMaterialColors()
}

export interface AppMaterialOptions {
  materialColor?: ResourceColor
  colorInvert?: boolean
  interactive?: boolean
  applyShadow?: boolean
  lightEffect?: uiMaterial.LightEffectOptions | null
  keepLightInWeakMode?: boolean
  presetOverride?: MaterialEffectPreset
  preferRegularInBalanced?: boolean
}

export function getCardMaterialStyle(preset: MaterialEffectPreset): uiMaterial.ImmersiveStyle {
  if (preset === MaterialEffectPreset.STRONG) return uiMaterial.ImmersiveStyle.ULTRA_THIN
  if (preset === MaterialEffectPreset.WEAK) return uiMaterial.ImmersiveStyle.THICK
  return uiMaterial.ImmersiveStyle.THIN
}

// 组件配置底色和交互，厚度统一由「卡片与按钮」决定。
export function createAppImmersiveMaterial(options: AppMaterialOptions = {}): uiMaterial.Material | undefined {
  if (!isWrappedMaterialApiAvailable()) return undefined
  const state = getAppUiState()
  if (state.forceWrappedMaterialBlur || getArkUiHardwareLevel() === undefined) return uiMaterial.Material.empty
  const preset = options.presetOverride !== undefined
    ? getCardMaterialPreset(options.presetOverride)
    : getCardMaterialPreset(state.cardMaterialPreset)
  const weak = preset === MaterialEffectPreset.WEAK
  let color = weak && !supportsArkUiMaterialStyles() ? undefined : options.materialColor
  if (preset !== MaterialEffectPreset.BALANCED && !options.colorInvert &&
    typeof color === 'string' && OPAQUE_HEX_COLOR.test(color)) {
    color = withColorAlpha(color, weak ? 'A6' : 'BF')
  }
  const effectiveStyle = options.preferRegularInBalanced && preset === MaterialEffectPreset.BALANCED
    ? uiMaterial.ImmersiveStyle.REGULAR
    : getCardMaterialStyle(preset)
  return new uiMaterial.ImmersiveMaterial({
    style: effectiveStyle,
    materialColor: color,
    colorInvert: weak ? undefined : options.colorInvert,
    interactive: options.interactive,
    applyShadow: weak ? false : options.applyShadow,
    lightEffect: weak && !options.keepLightInWeakMode ? null : options.lightEffect
  })
}

export function createInteractiveControlMaterial(materialColor: ResourceColor = Color.Transparent,
  colorInvert: boolean = false): uiMaterial.Material | undefined {
  return createAppImmersiveMaterial({
    materialColor: materialColor, colorInvert: colorInvert, interactive: true,
    lightEffect: {}, keepLightInWeakMode: true, applyShadow: true
  })
}
