import { getMarkdownImageSources } from '@luvi/lv-markdown-in'
import { AssistantResponseSegmentType, AttachmentType, ChatMessage, MessageAttachment, MessageRole } from '../models/ChatModels'
import { isPythonSandboxImageAttachmentId, parseMessageImageUrl } from '../services/PythonSandboxArtifactLink'

interface PythonSandboxImageToolItem {
  attachmentId?: string
  markdown?: string
}

interface PythonSandboxImageToolPayload {
  images?: PythonSandboxImageToolItem[]
}

function hasExplicitPythonImageMarkdown(message: ChatMessage, attachmentId: string): boolean {
  if (!isPythonSandboxImageAttachmentId(attachmentId)) {
    return false
  }
  for (const result of message.toolResults) {
    try {
      const payload = JSON.parse(result.content) as PythonSandboxImageToolPayload
      const images = payload.images ?? []
      for (const image of images) {
        if ((image.attachmentId ?? '').trim() === attachmentId && (image.markdown ?? '').trim() !== '') {
          return true
        }
      }
    } catch (_error) {
      // Non-Python tool result
    }
  }
  return false
}

export function getChatAttachmentImageSource(attachment: MessageAttachment): string {
  if (attachment.filePath !== '') {
    return attachment.filePath.startsWith('file://') ? attachment.filePath : 'file://' + attachment.filePath
  }
  return attachment.base64Data === '' ? '' : `data:${attachment.mimeType};base64,${attachment.base64Data}`
}

export interface ChatImageGallery {
  images: string[]
  index: number
}

// Build on opening the viewer so scrolling and streaming never reparse conversation history.
export function buildChatImageGallery(messages: ChatMessage[], messageId: string, source: string): ChatImageGallery {
  const images: string[] = []
  let index = -1
  for (const message of messages) {
    if (message.role !== MessageRole.USER && message.role !== MessageRole.ASSISTANT) continue
    const attachments = new Set<string>()
    const attachmentSources = new Map<string, string>()
    for (const attachment of message.attachments) {
      if (attachment.type !== AttachmentType.IMAGE) continue
      const uri = getChatAttachmentImageSource(attachment)
      if (uri === '') continue
      attachmentSources.set(attachment.id, uri)
      if (message.role !== MessageRole.ASSISTANT || !hasExplicitPythonImageMarkdown(message, attachment.id)) {
        attachments.add(uri)
      }
    }
    const inline = new Set<string>()
    const collectMarkdown = (content: string): void => {
      let urls: string[]
      try {
        urls = getMarkdownImageSources(content)
      } catch (error) {
        console.warn('ChatImageGallery', `Failed to parse images in message ${message.id}: ${error}`)
        return
      }
      for (const url of urls) {
        const id = parseMessageImageUrl(url)
        const uri = id === '' ? url : attachmentSources.get(id)
        if (uri) inline.add(uri)
      }
    }
    if (message.role === MessageRole.ASSISTANT) {
      // 仅收集模型正式回答正文中的图片，排除思考/推理过程（REASONING / reasoningContent）中的图片。
      let hasContent = false
      for (const segment of message.responseSegments) {
        if (segment.type === AssistantResponseSegmentType.CONTENT) {
          hasContent = true
          collectMarkdown(segment.content)
        }
      }
      if (!hasContent) collectMarkdown(message.content)
    }
    // 兼容历史未写入正文的图片附件在前，正文 Markdown 图片按出现顺序排列。
    const ordered = new Set<string>()
    attachments.forEach((uri: string) => { if (!inline.has(uri)) ordered.add(uri) })
    inline.forEach((uri: string) => { ordered.add(uri) })
    ordered.forEach((uri: string) => {
      if (message.id === messageId && uri === source) index = images.length
      images.push(uri)
    })
  }
  return index >= 0 ? { images, index } : { images: [source], index: 0 }
}
