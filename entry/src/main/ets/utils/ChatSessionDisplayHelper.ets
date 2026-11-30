import { skillReferenceText } from './SlashCommandUtils'
import { ChatSession, MessageAttachment } from '../models/ChatModels'
import { DEFAULT_ASSISTANT_ID } from '../models/AssistantModels'
import { getAnnotatedDisplayText } from './LocalizedTextUtils'

export const SESSION_DRAFT_TAG_TEXT: string = '草稿'
export const SESSION_DRAFT_PREFIX: string = `[${SESSION_DRAFT_TAG_TEXT}]`

export function getSessionsForAssistant(sessions: ChatSession[], assistantId: string): ChatSession[] {
  return sessions.filter((session: ChatSession): boolean => (session.assistantId || DEFAULT_ASSISTANT_ID) === assistantId)
}

function normalizePreviewText(text: string): string {
  return text.replace(/\s+/g, ' ').trim()
}

function getDraftAttachmentPreview(attachments: MessageAttachment[]): string {
  for (let i = 0; i < attachments.length; i++) {
    const normalizedName = normalizePreviewText(attachments[i].name)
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
    const normalizedDraftText = normalizePreviewText(skillReferenceText(session.draftText))
    if (normalizedDraftText !== '') {
      return normalizedDraftText
    }
    if (session.draftAttachments.length === 0 && session.draftAnnotations.length > 0) {
      return normalizePreviewText(getAnnotatedDisplayText('', session.draftAnnotations.length))
    }
    return getDraftAttachmentPreview(session.draftAttachments)
  }
  return normalizePreviewText(session.lastMessagePreview)
}

export function getSessionDisplayPreviewText(session: ChatSession): string {
  const bodyText = getSessionPreviewBodyText(session)
  if (hasSessionDraftContent(session)) {
    return bodyText !== '' ? `${SESSION_DRAFT_PREFIX} ${bodyText}` : SESSION_DRAFT_PREFIX
  }
  return bodyText
}
