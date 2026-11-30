import lvMarkdownIn, { LMICallBack } from './src/main/ets/lv-markdown-in/lib/Index'
import { lvTitle, LvTitle } from './src/main/ets/lv-markdown-in/lib/domain/LvTitle'
import { lvText, LvText } from './src/main/ets/lv-markdown-in/lib/domain/LvText'
import { lvCode, LvCode } from './src/main/ets/lv-markdown-in/lib/domain/LvCode'
import { lvLink, LvLink } from './src/main/ets/lv-markdown-in/lib/domain/LvLink'
import { lvQuote, LvQuote } from './src/main/ets/lv-markdown-in/lib/domain/LvQuote'
import { lvImage, LvImage } from './src/main/ets/lv-markdown-in/lib/domain/LvImage'
import { mdRegister } from './src/main/ets/lv-markdown-in/lib/utils/common'
import { getMarkdownImageSources as collectImageSources } from './src/main/ets/enhance/utils/ast'
import { htmlToMarkdown } from './src/main/ets/enhance/utils/html2md'
import { isHtmlLike } from './src/main/ets/enhance/utils/HtmlDetectionUtil'


export { lvMarkdownIn, lvMarkdownIn as LvMarkdownIn, lvTitle, lvText, lvLink, lvCode, lvQuote, lvImage, mdRegister }

export { LMICallBack }

export { LvText, LvCode, LvTitle, LvQuote, LvLink, LvImage }

// 增强版
export { MarkdownController } from './src/main/ets/enhance/controller/MarkdonwController'

export { Markdown } from './src/main/ets/enhance/index'

export { MdCallback } from './src/main/ets/enhance/model/MdCallback'

export { CodeHighlight } from './src/main/ets/enhance/model/CodeHighlight'

export { LongPressMenuInfo, LongPressSelectionType, TextSelectionActionContext, TextSelectionActionItem } from './src/main/ets/enhance/model/TextSelectionInfo'

export { MarkdownPlugin, InlinePluginLayout } from './src/main/ets/enhance/model/MarkdownPlugin'

export { MarkdownImageSpanOptions, PluginNode } from './src/main/ets/enhance/model/TreeNode'

export { getMarkdownSurfaceBlocks } from './src/main/ets/enhance/utils/ast'

export function getMarkdownImageSources(content: string): string[] {
  if (!content.includes('![') && !/<img\b/i.test(content)) return []
  if (content.includes('<') && isHtmlLike(content)) {
    const converted = htmlToMarkdown(content) as string
    if (converted.trim()) return collectImageSources(converted) as string[]
  }
  return collectImageSources(content) as string[]
}
