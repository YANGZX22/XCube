// 沿用 material_level 的存储值，也对应 HDS 的四个等级。ArkUI 的算力等级另由设备提供。
export enum MaterialEffectPreset {
  ADAPTIVE = 10,
  STRONG = 0,
  BALANCED = 1,
  WEAK = 2
}

export const NAVIGATION_MATERIAL_LEVELS: ReadonlyArray<number> = [
  MaterialEffectPreset.ADAPTIVE,
  MaterialEffectPreset.STRONG,
  MaterialEffectPreset.BALANCED,
  MaterialEffectPreset.WEAK
]

export const CARD_MATERIAL_PRESETS: ReadonlyArray<number> = [
  MaterialEffectPreset.STRONG,
  MaterialEffectPreset.BALANCED,
  MaterialEffectPreset.WEAK
]

export function normalizeCardMaterialPreset(value: number): MaterialEffectPreset {
  if (value === MaterialEffectPreset.STRONG || value === MaterialEffectPreset.WEAK) return value
  // 旧版自适应设置迁移为「均衡」。
  return MaterialEffectPreset.BALANCED
}

export function normalizeNavigationMaterialLevel(value: number): MaterialEffectPreset {
  return NAVIGATION_MATERIAL_LEVELS.includes(value) ? value : MaterialEffectPreset.STRONG
}
