export const THEME_DESIGN_SKILL = 'theme-design'
export const OPEN_THEME_DESIGN_CHAT = 'xcube.themeDesign.openChat'

export function canonicalSkillId(id: string): string {
  return id === 'xcube-theme-designer' ? THEME_DESIGN_SKILL : id
}
