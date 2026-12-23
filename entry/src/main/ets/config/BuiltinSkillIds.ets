export const THEME_DESIGN_SKILL = 'theme-design'
export const MODEL_CONFIG_SKILL = 'model-config'
export const OPEN_THEME_DESIGN_CHAT = 'xcube.themeDesign.openChat'
export const OPEN_MODEL_CONFIG_CHAT = 'xcube.modelConfig.openChat'
export const MODEL_CONFIG_UPDATED = 'xcube.modelConfig.updated'
export const SKILL_CATALOG_UPDATED = 'xcube.skillCatalog.updated'

export function canonicalSkillId(id: string): string {
  if (id === 'xcube-theme-designer') {
    return THEME_DESIGN_SKILL
  }
  if (id === 'model-billing') {
    return MODEL_CONFIG_SKILL
  }
  return id
}

export function isBuiltinSkillId(id: string): boolean {
  const canonical = canonicalSkillId(id)
  return canonical === THEME_DESIGN_SKILL || canonical === MODEL_CONFIG_SKILL
}
