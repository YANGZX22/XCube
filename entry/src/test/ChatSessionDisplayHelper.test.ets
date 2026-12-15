import { describe, it, expect } from '@ohos/hypium'
import { ChatSession } from '../main/ets/models/ChatModels'
import {
  getSessionDisplayPreviewText,
  getSessionPreviewBodyText,
  stripMarkdownForPreview
} from '../main/ets/utils/ChatSessionDisplayHelper'

export default function chatSessionDisplayHelperTest() {
  describe('chatSessionDisplayHelperTest', () => {
    it('strips_common_markdown_syntax_from_multiline_messages', 0, () => {
      const input = [
        '### 核心原因',
        '',
        '> ~~旧方案~~ **新方案** 与 *斜体* 以及 `inline_code`',
        '- [x] 查看 [说明文档](https://example.com/doc)',
        '- ![截图](https://example.com/a.png) 补充说明',
        '| 项目 | 状态 |',
        '| --- | :---: |',
        '| 列表 | 完成 |'
      ].join('\n')

      expect(stripMarkdownForPreview(input)).assertEqual(
        '核心原因 旧方案 新方案 与 斜体 以及 inline_code 查看 说明文档 截图 补充说明 项目 状态 列表 完成'
      )
    })

    it('strips_truncated_legacy_markdown_and_preserves_plain_symbols', 0, () => {
      const truncated = '### 总结 **核心原因**：查看 [详情](https://example.com/very-lo'
      expect(stripMarkdownForPreview(truncated)).assertEqual('总结 核心原因：查看 详情')

      const codeFence = '```python\ndef hello_world():\n  return 2 * 3\n```'
      expect(stripMarkdownForPreview(codeFence)).assertEqual('def hello_world(): return 2 * 3')

      expect(stripMarkdownForPreview('Issue #42 in C# costs $100 for foo_bar')).assertEqual(
        'Issue #42 in C# costs $100 for foo_bar'
      )
    })

    it('applies_markdown_stripping_to_session_list_and_sidebar_previews', 0, () => {
      const session = new ChatSession('s1', '测试会话', '')
      session.lastMessagePreview = '## **完成** `ChatPage.ets` 的修复'
      expect(getSessionPreviewBodyText(session)).assertEqual('完成 ChatPage.ets 的修复')
      expect(getSessionDisplayPreviewText(session)).assertEqual('完成 ChatPage.ets 的修复')

      session.draftText = '> **草稿** 内容'
      expect(getSessionPreviewBodyText(session)).assertEqual('草稿 内容')
      expect(getSessionDisplayPreviewText(session)).assertEqual('[草稿] 草稿 内容')
    })
  })
}
