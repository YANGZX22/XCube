import { pickPromptText, PromptLanguage } from './PromptLanguageUtils'
import { ColorTheme, getThemeById, ThemeColorConfig, ThemePalette } from '../models/ThemeColors'
import { THEME_DESIGN_SKILL } from '../config/BuiltinSkillIds'

export const AI_THEME_PROPOSAL = 'propose_theme'

export class ThemeColorRole {
  readonly key: string
  readonly zh: string
  readonly en: string

  constructor(key: string, zh: string, en: string) {
    this.key = key
    this.zh = zh
    this.en = en
  }
}

export const THEME_COLOR_ROLES: ThemeColorRole[] = [
  new ThemeColorRole('primary', '按钮、图标与选中态', 'Accent for buttons, icons and selections'),
  new ThemeColorRole('primaryLight', '弱强调底色与选区', 'Subtle accent backgrounds and selections'),
  new ThemeColorRole('background', '页面背景', 'Page background'),
  new ThemeColorRole('surface', '卡片与面板底色', 'Card and panel surfaces'),
  new ThemeColorRole('divider', '界面分割线', 'Interface dividers'),
  new ThemeColorRole('userBubble', '输入区按钮染色与分享卡片的用户气泡', 'Composer button tint and user bubbles on share cards'),
  new ThemeColorRole('userBubbleText', '分享卡片中的用户气泡文字', 'User bubble text on share cards'),
  new ThemeColorRole('aiBubble', '工具提示和分享卡片底色', 'Tool hints and share card surfaces'),
  new ThemeColorRole('textPrimary', '主要文字', 'Primary text'),
  new ThemeColorRole('textSecondary', '辅助文字', 'Secondary text'),
  new ThemeColorRole('textTertiary', '提示与弱化文字', 'Hints and tertiary text'),
  new ThemeColorRole('markdownTitle', 'Markdown 标题', 'Markdown headings'),
  new ThemeColorRole('markdownText', 'Markdown 正文', 'Markdown body text'),
  new ThemeColorRole('markdownLink', '链接文字', 'Link text'),
  new ThemeColorRole('markdownLinkBg', '链接底色', 'Link background'),
  new ThemeColorRole('markdownCodeBg', '代码底色', 'Code background'),
  new ThemeColorRole('markdownCodeText', '代码文字', 'Code text'),
  new ThemeColorRole('markdownQuoteBg', '引用块底色', 'Block quote background'),
  new ThemeColorRole('markdownTableBg', '表格底色', 'Table background'),
  new ThemeColorRole('markdownTableHeaderBg', '表头底色', 'Table header background'),
  new ThemeColorRole('markdownTableAltBg', '表格交替行', 'Alternating table rows'),
  new ThemeColorRole('markdownTableBorder', '表格边框', 'Table borders')
]

export function themeRoleColor(colors: ThemeColorConfig, key: string): string {
  return (colors as Object as Record<string, string>)[key]
}

export interface AiThemeChanges {
  light?: Record<string, string>
  dark?: Record<string, string>
}

function patchColors(base: ThemeColorConfig, changes?: Record<string, string>, complete: boolean = false): ThemeColorConfig {
  if (changes === undefined && !complete) return base
  if (!changes || typeof changes !== 'object' || Array.isArray(changes)) throw new Error('Expected an object of theme colors')
  const keys = Object.keys(changes)
  if (complete && keys.length !== THEME_COLOR_ROLES.length) throw new Error('Incomplete theme palette')
  const result = JSON.parse(JSON.stringify(base)) as Record<string, string>
  for (const key of keys) {
    if (!THEME_COLOR_ROLES.some((role: ThemeColorRole): boolean => role.key === key)) throw new Error('Unknown theme color: ' + key)
    const value = changes[key]
    if (typeof value !== 'string' || !/^#[0-9a-f]{6}$/i.test(value)) throw new Error('Expected #RRGGBB for ' + key)
    result[key] = value.toUpperCase()
  }
  return result as Object as ThemeColorConfig
}

export function buildAiThemePalette(changes: AiThemeChanges, base: ThemePalette): ThemePalette {
  const light = patchColors(base.light, changes.light)
  const dark = patchColors(base.dark, changes.dark)
  if ((!changes.light || !Object.keys(changes.light).length) && (!changes.dark || !Object.keys(changes.dark).length)) {
    throw new Error('Provide at least one color in light or dark')
  }
  return { light: light, dark: dark }
}

interface ThemeProposalPayload {
  kind: string
  status: string
  palette: AiThemeChanges
}

export interface ChatThemeProposal {
  callId: string
  palette: ThemePalette
}

function validatedPalette(data: AiThemeChanges): ThemePalette {
  const base = getThemeById(ColorTheme.LAVENDER)
  return { light: patchColors(base.light, data.light, true), dark: patchColors(base.dark, data.dark, true) }
}

export function readThemeProposal(raw: string): ThemePalette | undefined {
  try {
    const data = JSON.parse(raw) as ThemeProposalPayload
    if (data.kind === AI_THEME_PROPOSAL && data.status === 'awaiting_user_approval') return validatedPalette(data.palette)
  } catch (_) {
    // Old or incomplete tool results cannot be applied.
  }
  return undefined
}

export function readAiThemePalette(raw: string): ThemePalette | undefined {
  if (!raw) return undefined
  try {
    return validatedPalette(JSON.parse(raw) as AiThemeChanges)
  } catch (_) {
    return undefined
  }
}

export function aiThemeSkillDocument(name: string, description: string, language: PromptLanguage): string {
  const roles = THEME_COLOR_ROLES.map((role: ThemeColorRole): string =>
    '- `' + role.key + '` — ' + pickPromptText(language, role.zh, role.en))
  const example = '{"skill_id":"' + THEME_DESIGN_SKILL +
    '","action":"propose_theme","light":{"primary":"#375A8C"},"dark":{"primary":"#A6C4FF"}}'
  return ['---', 'name: ' + JSON.stringify(name), 'description: ' + JSON.stringify(description), '---', '# ' + name,
    pickPromptText(language, '和用户一起设计 XCube 配色。用用户的语言交流。如果用户还没有描述想要的风格，先询问他们的偏好。',
      'Design an XCube theme with the user. Reply in their language. If they have not described a look, ask what they have in mind.'),
    pickPromptText(language, '读取此技能时，current_palette 会给出浅色和深色的基础配色。使用 #RRGGBB，检查文字与底色的对比度。',
      'The skill read result includes both base palettes in current_palette. Use #RRGGBB and check text contrast against its background.'),
    pickPromptText(language, '使用下面的 use_skill 调用展示预览。light 和 dark 可以只传有改动的颜色。每个方案都基于已保存的配色，修改待批准的方案时要带上想保留的改动。',
      'Use the following use_skill call to show a preview. Send only the changed colors in light or dark. When revising a pending proposal, include earlier changes you want to keep.'),
    '```json', example, '```',
    pickPromptText(language, '请用户查看预览或继续提出修改。用户点击「批准并使用」后主题才会生效。',
      'Invite the user to review the preview or ask for changes. The theme takes effect when they tap Approve and apply.'),
    pickPromptText(language, '## 颜色与显示位置', '## Colors and where they appear'), ...roles].join('\n')
}
