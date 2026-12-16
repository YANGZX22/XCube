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
  // 引用、标题、任务列表、无序列表前缀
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
