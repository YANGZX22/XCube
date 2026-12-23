import { skillReferenceText } from './SlashCommandUtils'
import { ChatSession, MessageAttachment } from '../models/ChatModels'
import { DEFAULT_ASSISTANT_ID } from '../models/AssistantModels'
import { getAnnotatedDisplayText, pickLocalizedText } from './LocalizedTextUtils'

export const SESSION_DRAFT_TAG_TEXT: string = '草稿'
export const SESSION_DRAFT_PREFIX: string = `[${SESSION_DRAFT_TAG_TEXT}]`

export function getDefaultSessionTitleText(): string {
  return pickLocalizedText('新对话', 'New Chat')
}

export function formatSessionTitleForDisplay(title: string): string {
  const trimmed = title.trim()
  if (trimmed === '' || trimmed === '新对话' || trimmed === 'New Chat') {
    return getDefaultSessionTitleText()
  }
  return title
}

export function getSessionsForAssistant(sessions: ChatSession[], assistantId: string): ChatSession[] {
  return sessions.filter((session: ChatSession): boolean => (session.assistantId || DEFAULT_ASSISTANT_ID) === assistantId)
}

function collapsePreviewWhitespace(text: string): string {
  return text.replace(/\s+/g, ' ').trim()
}

const CUSTOM_CALLOUT_TYPES_PATTERN: string =
  'IMPORTANT|NOTE|FIRST|SECOND|THIRD|NOTDO|SUMMARY|TIP|WARNING|CAUTION'
const CUSTOM_CALLOUT_LINE_RE: RegExp = new RegExp(
  `^[ \\t]*(?:>[ \\t]*)*\\[!(?:${CUSTOM_CALLOUT_TYPES_PATTERN})\\][+-]?[ \\t]*`,
  'gim'
)
const CUSTOM_CALLOUT_INLINE_RE: RegExp = new RegExp(
  `(^|\\s)(?:>[ \\t]*)*\\[!(?:${CUSTOM_CALLOUT_TYPES_PATTERN})\\][+-]?[ \\t]*`,
  'gi'
)

/**
 * 去除自定义 8 种引用框（IMPORTANT / NOTE / FIRST / SECOND / THIRD / NOTDO / SUMMARY / TIP）
 * 以及兼容的 WARNING / CAUTION 标记头（含可选 +/- 折叠标记与展平残留），保留自定义标题与正文。
 */
export function stripCustomCalloutMarkers(text: string): string {
  if (text === '') {
    return ''
  }
  return text
    .replace(CUSTOM_CALLOUT_LINE_RE, '')
    .replace(CUSTOM_CALLOUT_INLINE_RE, '$1')
}

/**
 * 去除消息概览中的常见 Markdown 语法符号（兼容多行原文与已截断/展平的历史摘要），
 * 同时尽量保留正文、下划线标识符（如 foo_bar）、普通乘号（2 * 3）与井号编号（#1、C#）。
 */
export function stripMarkdownForPreview(text: string): string {
  if (text === '') {
    return ''
  }
  let cleaned = text.replace(/\r\n?/g, '\n')
  // 代码围栏（完整行与展平/截断后的残留）
  cleaned = cleaned.replace(/^[ \t]*(?:```+|~~~+)[^\n]*$/gm, ' ')
  cleaned = cleaned.replace(/(?:```+|~~~+)[a-zA-Z0-9_+-]*/g, ' ')
  // 水平分割线与表格分隔行
  cleaned = cleaned.replace(/^[ \t]*\|?[ \t:]*[-*_]{3,}[ \t:|*-]*$/gm, ' ')
  // 自定义 8 种引用框标记与普通引用、标题、任务列表、无序列表前缀
  cleaned = stripCustomCalloutMarkers(cleaned)
  cleaned = cleaned.replace(/^[ \t]*(?:>[ \t]?)+/gm, '')
  cleaned = cleaned.replace(/^[ \t]*#{1,6}[ \t]+/gm, '')
  cleaned = cleaned.replace(/[ \t]+#{1,6}[ \t]*$/gm, '')
  cleaned = cleaned.replace(/(^|\s)#{1,6}[ \t]+/g, '$1')
  cleaned = cleaned.replace(/^[ \t]*[-*+][ \t]+\[[ xX]\][ \t]+/gm, '')
  cleaned = cleaned.replace(/^[ \t]*[-*+][ \t]+/gm, '')
  // 表格竖线与展平后的表格分隔单元格
  cleaned = cleaned.replace(/^[ \t]*\|/gm, '').replace(/\|[ \t]*$/gm, '')
  cleaned = cleaned.replace(/\|[ \t:]*-{2,}[ \t:]*(?=\|)/g, ' ')
  cleaned = cleaned.replace(/[ \t]*\|[ \t]*/g, ' ')
  // 图片与链接（含被截断未闭合的尾段）
  cleaned = cleaned.replace(/!\[([^\]]*)\]\([^)]*\)/g, '$1')
  cleaned = cleaned.replace(/!\[([^\]]*)\]\[[^\]]*\]/g, '$1')
  cleaned = cleaned.replace(/!\[([^\]]*)\]\([^)\n]*$/g, '$1')
  cleaned = cleaned.replace(/\[([^\]]+)\]\([^)]*\)/g, '$1')
  cleaned = cleaned.replace(/\[([^\]]+)\]\[[^\]]*\]/g, '$1')
  cleaned = cleaned.replace(/\[([^\]]+)\]\([^)\n]*$/g, '$1')
  cleaned = cleaned.replace(/<(https?:\/\/[^>\s]+)>/g, '$1')
  // 行内代码与常见 HTML 标签
  cleaned = cleaned.replace(/`+([^`\n]*)`+/g, '$1')
  cleaned = cleaned.replace(/`+/g, '')
  cleaned = cleaned.replace(/<\/?[a-zA-Z][a-zA-Z0-9-]*(?:\s+[^<>]*)?\/?>/g, ' ')
  // 数学公式定界符（保留单个 $ 以免误伤 $100 等金额）
  cleaned = cleaned.replace(/\$\$([\s\S]*?)\$\$/g, '$1')
  cleaned = cleaned.replace(/\\\[([\s\S]*?)\\\]/g, '$1')
  cleaned = cleaned.replace(/\\\(([\s\S]*?)\\\)/g, '$1')
  // 删除线、粗体、斜体（支持嵌套与截断未闭合的 ** / __ / *）
  cleaned = cleaned.replace(/~~([^~\n]+)~~/g, '$1')
  cleaned = cleaned.replace(/~{2,}/g, '')
  cleaned = cleaned.replace(/\*{1,3}([^*\n]+)\*{1,3}/g, '$1')
  cleaned = cleaned.replace(/\*{1,3}([^*\n]+)\*{1,3}/g, '$1')
  cleaned = cleaned.replace(/\*{2,}/g, '')
  cleaned = cleaned.replace(/(^|\s)\*(?=\S)/g, '$1')
  cleaned = cleaned.replace(/(\S)\*(?=\s|$|[，。！？、；：.,!?;:）)》」』])/g, '$1')
  cleaned = cleaned.replace(/_{2,3}([^_\n]+)_{2,3}/g, '$1')
  cleaned = cleaned.replace(/_{2,}/g, '')
  cleaned = cleaned.replace(/(^|[\s(（[【「『《])_([^_\n]+)_(?=[\s)）\]】」』》，。！？、；：.,!?;:]|$)/g, '$1$2')
  // 展平后的独立分割线（--- / *** / ___）
  cleaned = cleaned.replace(/(^|\s)[-*_]{3,}(?=\s|$)/g, '$1')
  // Markdown 转义符
  cleaned = cleaned.replace(/\\([\\`*_{}\[\]()#+\-.!~|>])/g, '$1')
  return collapsePreviewWhitespace(cleaned)
}

/**
 * 将 Markdown 文本转换为保留段落、列表与代码换行的纯文本：
 * - 完整保留围栏代码块与行内代码内部字符（只剥离 ``` / ~~~ / ` 定界符）；
 * - 去除自定义 8 种引用框标记、引用 `>`、标题 `#`、粗斜体、删除线、链接括号、表格竖线与分割线。
 */
export function stripMarkdownToPlainText(text: string): string {
  if (text === '') {
    return ''
  }
  let cleaned = text.replace(/\r\n?/g, '\n')

  // 1. 保护围栏代码块内部原样文本，仅去掉首尾围栏行
  const codeBlocks: string[] = []
  cleaned = cleaned.replace(/^[ \t]*(```+|~~~+)[^\n]*\n([\s\S]*?)\n?[ \t]*\1[ \t]*$/gm,
    (_match: string, _fence: string, body: string): string => {
      const idx = codeBlocks.length
      codeBlocks.push(body.replace(/\n+$/, ''))
      return `\uE000CB_${idx}\uE001`
    })
  // 处理未闭合的尾部围栏头
  cleaned = cleaned.replace(/^[ \t]*(?:```+|~~~+)[^\n]*$/gm, '')

  // 2. 保护行内代码内部字符，去掉反引号
  const inlineCodes: string[] = []
  cleaned = cleaned.replace(/(`+)([^`\n]+)\1/g, (_match: string, _ticks: string, code: string): string => {
    const idx = inlineCodes.length
    inlineCodes.push(code)
    return `\uE000IC_${idx}\uE001`
  })
  cleaned = cleaned.replace(/`+/g, '')

  // 3. 常见 HTML 标签转换
  cleaned = cleaned.replace(/<br\s*\/?>/gi, '\n')
  cleaned = cleaned.replace(/<summary(?:\s+[^<>]*)?>([\s\S]*?)<\/summary>/gi, '$1\n')
  cleaned = cleaned.replace(/<\/?(?:details|p|div|section|article|blockquote|hr)(?:\s+[^<>]*)?\/?>/gi, '\n')
  cleaned = cleaned.replace(/<\/?[a-zA-Z][a-zA-Z0-9-]*(?:\s+[^<>]*)?\/?>/g, '')

  // 4. 去除自定义 8 种引用框头与多级引用前缀 >
  cleaned = stripCustomCalloutMarkers(cleaned)
  cleaned = cleaned.replace(/^[ \t]*(?:>[ \t]?)+/gm, '')
  cleaned = stripCustomCalloutMarkers(cleaned)

  // 5. 去除分割线、表格对齐分隔行，并将表格数据行转为清晰空格分隔
  cleaned = cleaned.replace(/^[ \t]*(?:[-*_][ \t]*){3,}$/gm, '')
  cleaned = cleaned.replace(/^[ \t]*\|?[ \t]*:?-+:?[ \t]*(?:\|[ \t]*:?-+:?[ \t]*)+\|?[ \t]*$/gm, '')
  cleaned = cleaned.replace(/^[ \t]*\|(.+)\|[ \t]*$/gm, (_match: string, rowBody: string): string => {
    return rowBody.trim().replace(/[ \t]*\|[ \t]*/g, '  ')
  })

  // 6. 标题（ATX 与 Setext）
  cleaned = cleaned.replace(/^([^\n]+)\n[ \t]*(?:={3,}|-{3,})[ \t]*$/gm, '$1')
  cleaned = cleaned.replace(/^[ \t]*#{1,6}[ \t]+/gm, '')
  cleaned = cleaned.replace(/[ \t]+#{1,6}[ \t]*$/gm, '')

  // 7. 任务列表与无序列表符号
  cleaned = cleaned.replace(/^([ \t]*)[-*+][ \t]+\[[xX]\][ \t]+/gm, '$1✓ ')
  cleaned = cleaned.replace(/^([ \t]*)[-*+][ \t]+\[ \][ \t]+/gm, '$1□ ')
  cleaned = cleaned.replace(/^([ \t]*)[-*+][ \t]+/gm, '$1• ')

  // 8. 链接定义、图片与链接语法
  cleaned = cleaned.replace(/^[ \t]*\[[^\]]+\]:[ \t]+\S+.*$/gm, '')
  cleaned = cleaned.replace(/!\[([^\]]*)\]\([^)\n]*\)/g, '$1')
  cleaned = cleaned.replace(/!\[([^\]]*)\]\[[^\]]*\]/g, '$1')
  cleaned = cleaned.replace(/\[([^\]]+)\]\([^)\n]*\)/g, '$1')
  cleaned = cleaned.replace(/\[([^\]]+)\]\[[^\]]*\]/g, '$1')
  cleaned = cleaned.replace(/<(https?:\/\/[^>\s]+)>/g, '$1')
  cleaned = cleaned.replace(/<([a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,})>/g, '$1')

  // 9. LaTeX 块级/行内数学定界符
  cleaned = cleaned.replace(/\$\$\n?([\s\S]*?)\n?\$\$/g, '$1')
  cleaned = cleaned.replace(/\\\[([\s\S]*?)\\\]/g, '$1')
  cleaned = cleaned.replace(/\\\(([\s\S]*?)\\\)/g, '$1')

  // 10. 粗斜体、删除线、高亮
  cleaned = cleaned.replace(/~~([^~\n]+)~~/g, '$1')
  cleaned = cleaned.replace(/==([^=\n]+)==/g, '$1')
  cleaned = cleaned.replace(/\*{3}(\S(?:[^*\n]*\S)?)\*{3}/g, '$1')
  cleaned = cleaned.replace(/_{3}(\S(?:[^_\n]*\S)?)_{3}/g, '$1')
  cleaned = cleaned.replace(/\*{2}([^*\n]+)\*{2}/g, '$1')
  cleaned = cleaned.replace(/_{2}([^_\n]+)_{2}/g, '$1')
  cleaned = cleaned.replace(/\*(\S(?:[^*\n]*\S)?)\*/g, '$1')
  cleaned = cleaned.replace(/(^|[\s(（\[【「『《])_(\S(?:[^_\n]*\S)?)_(?=[\s)）\]】」』》，。！？、；：.,!?;:]|$)/g, '$1$2')
  cleaned = cleaned.replace(/(\*\*|__|~~)/g, '')

  // 11. 反转义 Markdown 转义字符
  cleaned = cleaned.replace(/\\([\\`*_{}\[\]()#+\-.!~|>])/g, '$1')

  // 12. 还原行内代码与围栏代码块
  cleaned = cleaned.replace(/\uE000IC_(\d+)\uE001/g, (_m: string, idxStr: string): string => {
    const idx = Number(idxStr)
    return idx >= 0 && idx < inlineCodes.length ? inlineCodes[idx] : ''
  })
  cleaned = cleaned.replace(/\uE000CB_(\d+)\uE001/g, (_m: string, idxStr: string): string => {
    const idx = Number(idxStr)
    return idx >= 0 && idx < codeBlocks.length ? codeBlocks[idx] : ''
  })

  // 13. 清理行尾空白与多余空行
  cleaned = cleaned.replace(/[ \t]+$/gm, '')
  cleaned = cleaned.replace(/\n{3,}/g, '\n\n')
  return cleaned.trim()
}

function getDraftAttachmentPreview(attachments: MessageAttachment[]): string {
  for (let i = 0; i < attachments.length; i++) {
    const normalizedName = collapsePreviewWhitespace(attachments[i].name)
    if (normalizedName !== '') {
      return normalizedName
    }
  }
  if (attachments.length === 0) {
    return ''
  }
  if (attachments.length === 1) {
    return '附件'
  }
  return `${attachments.length} 个附件`
}

export function hasSessionDraftContent(session: ChatSession): boolean {
  return /\S/.test(session.draftText) || session.draftAttachments.length > 0 || session.draftAnnotations.length > 0
}

export function getSessionPreviewBodyText(session: ChatSession): string {
  if (hasSessionDraftContent(session)) {
    const normalizedDraftText = stripMarkdownForPreview(skillReferenceText(session.draftText))
    if (normalizedDraftText !== '') {
      return normalizedDraftText
    }
    if (session.draftAttachments.length === 0 && session.draftAnnotations.length > 0) {
      return collapsePreviewWhitespace(getAnnotatedDisplayText('', session.draftAnnotations.length))
    }
    return getDraftAttachmentPreview(session.draftAttachments)
  }
  return stripMarkdownForPreview(session.lastMessagePreview)
}

export function getSessionDisplayPreviewText(session: ChatSession): string {
  const bodyText = getSessionPreviewBodyText(session)
  if (hasSessionDraftContent(session)) {
    return bodyText !== '' ? `${SESSION_DRAFT_PREFIX} ${bodyText}` : SESSION_DRAFT_PREFIX
  }
  return bodyText
}
