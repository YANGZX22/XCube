import { ChatMarkdownPalette } from '../main/ets/models/ChatMarkdownPalette'
import { THEME_DESIGN_SKILL } from '../main/ets/config/BuiltinSkillIds'
import { describe, expect, it } from '@ohos/hypium'
import { ColorTheme, getThemeById, getThemeColors } from '../main/ets/models/ThemeColors'
import { AI_THEME_PROPOSAL, AiThemeChanges, aiThemeSkillDocument, buildAiThemePalette,
  readAiThemePalette, readThemeProposal, THEME_COLOR_ROLES } from '../main/ets/utils/AiThemeUtils'
import { PromptLanguage } from '../main/ets/utils/PromptLanguageUtils'

export default function aiThemeTest() {
  describe('aiThemeTest', () => {
    it('resolves_partial_proposals_against_their_base_without_changing_it', 0, () => {
      const base = getThemeById(ColorTheme.HARMONY)
      const first = buildAiThemePalette({ light: { primary: '#aabbcc' } }, base)
      const second = buildAiThemePalette({ dark: { markdownLink: '#ddee00' } }, first)
      expect(first.light.primary).assertEqual('#AABBCC')
      expect(base.light.primary).assertEqual('#0A59F7')
      expect(first.dark.markdownLink).assertEqual(base.dark.markdownLink)
      expect(second.dark.markdownLink).assertEqual('#DDEE00')
      expect(getThemeColors(ColorTheme.AI, false, second).primary).assertEqual('#AABBCC')
      expect(getThemeColors(ColorTheme.AI, true, second).background).assertEqual(base.dark.background)
      expect(getThemeById(ColorTheme.AI, second).previewColors[2]).assertEqual(first.light.primary)
      expect(readAiThemePalette(JSON.stringify(second))?.dark.markdownLink).assertEqual('#DDEE00')
    })

    it('rejects_invalid_changes_and_incomplete_saved_or_preview_data', 0, () => {
      const base = getThemeById(ColorTheme.LAVENDER)
      const invalid = ['{}', '{"light":{}}', '{"dark":null}', '{"dark":[]}', '{"light":{"primary":"red"}}',
        '{"light":{"primary":"#12345678"}}', '{"dark":{"accent":"#123456"}}', '{"dark":{"__proto__":"#123456"}}']
      for (const raw of invalid) {
        let rejected = false
        try {
          buildAiThemePalette(JSON.parse(raw) as AiThemeChanges, base)
        } catch (_) {
          rejected = true
        }
        expect(rejected).assertTrue()
        expect(readAiThemePalette(raw) === undefined).assertTrue()
      }
      const palette = buildAiThemePalette({ dark: { primary: '#99aacc' } }, base)
      expect(readThemeProposal(JSON.stringify({ kind: AI_THEME_PROPOSAL, status: 'awaiting_user_approval', palette: palette }))
        ?.dark.primary).assertEqual('#99AACC')
      expect(readThemeProposal(JSON.stringify({ kind: 'read', status: 'awaiting_user_approval', palette: palette })) === undefined)
        .assertTrue()
      expect(readThemeProposal(JSON.stringify({ kind: AI_THEME_PROPOSAL, status: 'applied', palette: palette })) === undefined)
        .assertTrue()
    })

    it('uses_candidate_colors_in_the_chat_preview_before_approval', 0, () => {
      const base = getThemeById(ColorTheme.LAVENDER)
      const palette = buildAiThemePalette({ dark: { markdownLink: '#BB00FF', markdownCodeBg: '#102233' } }, base)
      const preview = new ChatMarkdownPalette(palette.dark, true)
      expect(preview.isDarkMode).assertTrue()
      expect(preview.themeMarkdownLink).assertEqual('#BB00FF')
      expect(preview.themeMarkdownCodeBg).assertEqual('#102233')
      expect(palette.light.markdownLink).assertEqual(base.light.markdownLink)
      expect(base.dark.markdownLink === preview.themeMarkdownLink).assertFalse()
    })

    it('documents_every_actual_color_role_and_both_modes_in_the_generated_skill', 0, () => {
      const keys = Object.keys(getThemeById(ColorTheme.LAVENDER).light)
      expect(THEME_COLOR_ROLES.length).assertEqual(keys.length)
      for (const language of [PromptLanguage.ZH_CN, PromptLanguage.EN_US]) {
        const doc = aiThemeSkillDocument('Theme Designer', 'Design colors', language)
        expect(doc.includes(THEME_DESIGN_SKILL)).assertTrue()
        expect(doc.includes(AI_THEME_PROPOSAL)).assertTrue()
        for (const role of THEME_COLOR_ROLES) {
          expect(keys.includes(role.key)).assertTrue()
          expect(doc.includes(role.key) && doc.includes(language === PromptLanguage.ZH_CN ? role.zh : role.en)).assertTrue()
        }
      }
    })
  })
}
