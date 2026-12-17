import { describe, it, expect } from '@ohos/hypium'
import {
  ConversationIconKey,
  CONVERSATION_ICON_CATEGORIES,
  parseRawTitleAndIconOutput,
  resolveConversationIconAnimDurationMs,
  resolveConversationIconKey
} from '../main/ets/config/ConversationIconConfig'
import { DefaultPrompts } from '../main/ets/config/DefaultPrompts'
import { DefaultModelService } from '../main/ets/services/DefaultModelService'
import { isKnownReasoningModelId } from '../main/ets/services/ProviderCompatibilityRegistry'

export default function conversationIconAndTitleTest() {
  describe('conversationIconAndTitleTest', () => {
    it('defaults_empty_icon_category_to_gray_chat_bubble_for_existing_sessions', 0, () => {
      expect(resolveConversationIconKey('')).assertEqual(ConversationIconKey.CHAT)
      expect(resolveConversationIconKey('unknown_category')).assertEqual(ConversationIconKey.CHAT)
      expect(resolveConversationIconKey('code')).assertEqual(ConversationIconKey.CODE)
      expect(resolveConversationIconKey('BUG')).assertEqual(ConversationIconKey.BUG)
      expect(CONVERSATION_ICON_CATEGORIES.length).assertEqual(24)
      for (let i = 0; i < CONVERSATION_ICON_CATEGORIES.length; i++) {
        expect(resolveConversationIconAnimDurationMs(CONVERSATION_ICON_CATEGORIES[i]) > 0).assertTrue()
      }
    })

    it('parses_icon_category_and_title_across_output_formats', 0, () => {
      const pipe = parseRawTitleAndIconOutput('code|Python快速排序')
      expect(pipe.iconCategory).assertEqual(ConversationIconKey.CODE)
      expect(pipe.title).assertEqual('Python快速排序')

      const bracket = parseRawTitleAndIconOutput('[bug] 修复沙箱终端报错')
      expect(bracket.iconCategory).assertEqual(ConversationIconKey.BUG)
      expect(bracket.title).assertEqual('修复沙箱终端报错')

      const json = parseRawTitleAndIconOutput('{"icon_category":"travel","title":"京都周末行程"}')
      expect(json.iconCategory).assertEqual(ConversationIconKey.TRAVEL)
      expect(json.title).assertEqual('京都周末行程')

      const withThink = parseRawTitleAndIconOutput('<think>先思考一下主题</think>\nhealth|失眠调理建议')
      expect(withThink.iconCategory).assertEqual(ConversationIconKey.HEALTH)
      expect(withThink.title).assertEqual('失眠调理建议')

      const plain = parseRawTitleAndIconOutput('仅返回标题文本')
      expect(plain.iconCategory).assertEqual('')
      expect(plain.title).assertEqual('仅返回标题文本')
    })

    it('enforces_required_icon_category_token_in_default_and_custom_title_prompts', 0, () => {
      expect(DefaultModelService.hasRequiredIconCategoryToken(DefaultPrompts.TITLE_SYSTEM_PROMPT)).assertTrue()
      expect(DefaultModelService.hasRequiredIconCategoryToken(DefaultPrompts.TITLE_PROMPT)).assertTrue()
      expect(DefaultModelService.hasRequiredIconCategoryToken(DefaultPrompts.LEGACY_TITLE_PROMPT)).assertFalse()
    })

    it('recognizes_mimo_reasoning_models_and_excludes_tts', 0, () => {
      expect(isKnownReasoningModelId('mimo-v2-pro')).assertTrue()
      expect(isKnownReasoningModelId('mimo-v2-flash')).assertTrue()
      expect(isKnownReasoningModelId('mimo-v2-omni')).assertTrue()
      expect(isKnownReasoningModelId('mimo-v2.6-pro')).assertTrue()
      expect(isKnownReasoningModelId('mimo-v2-lite')).assertTrue()
      expect(isKnownReasoningModelId('xiaomi/mimo-v2-pro')).assertTrue()
      expect(isKnownReasoningModelId('mimo-v2-tts')).assertFalse()
    })
  })
}
