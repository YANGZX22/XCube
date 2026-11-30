import { getMarkdownImageSources } from '@luvi/lv-markdown-in'
import { AssistantResponseSegmentType, AttachmentType, ChatMessage, MessageAttachment, MessageRole } from '../models/ChatModels'
import { parsePythonSandboxImageUrl } from '../services/PythonSandboxArtifactLink'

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
    const sandboxSources = new Map<string, string>()
    for (const attachment of message.attachments) {
      if (attachment.type !== AttachmentType.IMAGE) continue
      const uri = getChatAttachmentImageSource(attachment)
      if (uri === '') continue
      attachments.add(uri)
      sandboxSources.set(attachment.id, uri)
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
        const id = parsePythonSandboxImageUrl(url)
        const uri = id === '' ? url : sandboxSources.get(id)
        if (uri) inline.add(uri)
      }
    }
    if (message.role === MessageRole.ASSISTANT) {
      let hasReasoning = false
      let hasContent = false
      for (const segment of message.responseSegments) {
        if (segment.type === AssistantResponseSegmentType.REASONING || segment.type === AssistantResponseSegmentType.CONTENT) {
          hasReasoning = hasReasoning || segment.type === AssistantResponseSegmentType.REASONING
          hasContent = hasContent || segment.type === AssistantResponseSegmentType.CONTENT
          collectMarkdown(segment.content)
        }
      }
      if (!hasReasoning) collectMarkdown(message.reasoningContent)
      if (!hasContent) collectMarkdown(message.content)
    }
    // Attachments appear above the text. An inline sandbox image belongs at its Markdown position.
    const ordered = new Set<string>()
    attachments.forEach((uri: string) => { if (!inline.has(uri)) ordered.add(uri) })
    inline.forEach((uri: string) => { ordered.add(uri) })
    if (message.id === messageId) ordered.add(source)
    ordered.forEach((uri: string) => {
      if (message.id === messageId && uri === source) index = images.length
      images.push(uri)
    })
  }
  return index >= 0 ? { images, index } : { images: [source], index: 0 }
}
