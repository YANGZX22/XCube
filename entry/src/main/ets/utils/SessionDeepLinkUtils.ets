// 对话深度链接工具：生成/解析 xcube://chat/<sessionId> 链接，并将目标对话的完整对话与操作内容整理为模型可读上下文。
import { pasteboard } from '@kit.BasicServicesKit'
import {
  ChatMessage,
  ChatSession,
  MessageRole,
  ToolCall,
  ToolResult
} from '../models/ChatModels'
import { computeActivePath } from '../pages/chat/ChatMessageTreeHelper'
import { getDatabaseService, ToolEventData } from '../services/DatabaseService'
import { formatSessionTitleForDisplay } from './ChatSessionDisplayHelper'

export const SESSION_DEEP_LINK_PREFIX: string = 'xcube://chat/'

const SESSION_DEEP_LINK_PATTERN: RegExp = /xcube:\/\/(?:chat|session)\/([A-Za-z0-9._-]+)/gi
const SESSION_LINK_SEGMENT_PATTERN: RegExp = /\[([^\]]+)\]\((xcube:\/\/(?:chat|session)\/[A-Za-z0-9._-]+)\)|(xcube:\/\/(?:chat|session)\/[A-Za-z0-9._-]+)/gi
const SINGLE_SESSION_LINK_PATTERN: RegExp = /^xcube:\/\/(?:chat|session)\/([A-Za-z0-9._-]+)(?:[/?#].*)?$/i
const DEFAULT_MAX_LINKED_SESSION_CHARS: number = 28000
const MAX_TOOL_ARGS_CHARS: number = 1200
const MAX_TOOL_RESULT_CHARS: number = 2800
const MAX_REASONING_CHARS: number = 800
const MAX_SEARCH_REFS: number = 6

const sessionTitleCache: Map<string, string> = new Map()
const pendingSessionTitleLoads: Map<string, Promise<string>> = new Map()

export class SessionLinkTextSegment {
  readonly text: string
  readonly sessionId: string
  readonly fallbackLabel: string

  constructor(text: string, sessionId: string = '', fallbackLabel: string = '') {
    this.text = text
    this.sessionId = sessionId
    this.fallbackLabel = fallbackLabel
  }
}

export function cacheSessionTitle(sessionId: string, title: string): void {
  const id = sessionId.trim()
  const formatted = formatSessionTitleForDisplay(title).trim()
  if (id !== '' && formatted !== '') {
    sessionTitleCache.set(id, formatted)
  }
}

export function getCachedSessionTitle(sessionId: string): string {
  const id = sessionId.trim()
  if (id === '') {
    return ''
  }
  return sessionTitleCache.get(id) ?? ''
}

export async function resolveSessionTitleAsync(sessionId: string): Promise<string> {
  const id = sessionId.trim()
  if (id === '') {
    return ''
  }
  const cached = sessionTitleCache.get(id)
  if (cached !== undefined && cached !== '') {
    return cached
  }
  const inflight = pendingSessionTitleLoads.get(id)
  if (inflight !== undefined) {
    return await inflight
  }
  const loadTask = getDatabaseService().getSession(id).then((session: ChatSession | null): string => {
    if (session !== null) {
      const formatted = formatSessionTitleForDisplay(session.title).trim()
      if (formatted !== '') {
        sessionTitleCache.set(id, formatted)
        return formatted
      }
    }
    return ''
  }).catch((): string => '').finally((): void => {
    pendingSessionTitleLoads.delete(id)
  })
  pendingSessionTitleLoads.set(id, loadTask)
  return await loadTask
}

export function splitTextWithSessionLinks(text: string): SessionLinkTextSegment[] {
  if (text === '') {
    return []
  }
  const segments: SessionLinkTextSegment[] = []
  SESSION_LINK_SEGMENT_PATTERN.lastIndex = 0
  let lastIndex = 0
  let match: RegExpExecArray | null = SESSION_LINK_SEGMENT_PATTERN.exec(text)
  while (match !== null) {
    const matchStart = match.index
    const rawMatched = match[0]
    const mdLabel = match[1] ?? ''
    const mdUrl = match[2] ?? ''
    const bareUrl = match[3] ?? ''
    let rawUrl = mdUrl !== '' ? mdUrl : bareUrl
    let trailingPunct = ''
    if (bareUrl !== '') {
      let cleanEnd = bareUrl.length
      while (cleanEnd > 0) {
        const ch = bareUrl.charAt(cleanEnd - 1)
        if (ch === '.' || ch === ',' || ch === ';' || ch === ':' || ch === ')' || ch === ']') {
          cleanEnd--
        } else {
          break
        }
      }
      trailingPunct = bareUrl.substring(cleanEnd)
      rawUrl = bareUrl.substring(0, cleanEnd)
    }
    const sessionId = parseSessionDeepLink(rawUrl)
    if (sessionId !== '') {
      if (matchStart > lastIndex) {
        segments.push(new SessionLinkTextSegment(text.substring(lastIndex, matchStart)))
      }
      segments.push(new SessionLinkTextSegment(rawUrl, sessionId, mdLabel.trim()))
      if (trailingPunct !== '') {
        segments.push(new SessionLinkTextSegment(trailingPunct))
      }
      lastIndex = matchStart + rawMatched.length
    }
    match = SESSION_LINK_SEGMENT_PATTERN.exec(text)
  }
  SESSION_LINK_SEGMENT_PATTERN.lastIndex = 0
  if (lastIndex < text.length) {
    segments.push(new SessionLinkTextSegment(text.substring(lastIndex)))
  }
  return segments
}

export function buildSessionDeepLink(sessionId: string): string {
  const normalized = sessionId.trim()
  if (normalized === '') {
    return ''
  }
  return `${SESSION_DEEP_LINK_PREFIX}${normalized}`
}

export function copySessionDeepLink(sessionId: string, sessionTitle: string = ''): boolean {
  const link = buildSessionDeepLink(sessionId)
  if (link === '') {
    return false
  }
  if (sessionTitle.trim() !== '') {
    cacheSessionTitle(sessionId, sessionTitle)
  }
  try {
    const pasteboardData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, link)
    void pasteboard.getSystemPasteboard().setData(pasteboardData)
    return true
  } catch (error) {
    console.error('SessionDeepLinkUtils', `Failed to copy session deep link: ${JSON.stringify(error)}`)
    return false
  }
}

export function parseSessionDeepLink(rawUrl: string): string {
  const trimmed = rawUrl.trim()
  if (trimmed === '') {
    return ''
  }
  const match = SINGLE_SESSION_LINK_PATTERN.exec(trimmed)
  if (match === null || match.length < 2) {
    return ''
  }
  return stripTrailingLinkPunctuation(match[1])
}

export function extractSessionDeepLinkIds(text: string): string[] {
  if (text === '') {
    return []
  }
  const results: string[] = []
  const seen = new Set<string>()
  SESSION_DEEP_LINK_PATTERN.lastIndex = 0
  let match: RegExpExecArray | null = SESSION_DEEP_LINK_PATTERN.exec(text)
  while (match !== null) {
    if (match.length >= 2) {
      const id = stripTrailingLinkPunctuation(match[1])
      if (id !== '' && !seen.has(id)) {
        seen.add(id)
        results.push(id)
      }
    }
    match = SESSION_DEEP_LINK_PATTERN.exec(text)
  }
  SESSION_DEEP_LINK_PATTERN.lastIndex = 0
  return results
}

function stripTrailingLinkPunctuation(rawId: string): string {
  let id = rawId.trim()
  while (id.length > 0) {
    const tail = id.charAt(id.length - 1)
    if (tail === '.' || tail === ',' || tail === ';' || tail === ':' || tail === ')' || tail === ']') {
      id = id.substring(0, id.length - 1)
    } else {
      break
    }
  }
  return id
}

function clipBlockText(text: string, maxChars: number): string {
  const trimmed = text.trim()
  if (trimmed.length <= maxChars) {
    return trimmed
  }
  const keepHead = Math.max(120, Math.floor(maxChars * 0.72))
  const keepTail = Math.max(80, maxChars - keepHead - 40)
  return `${trimmed.substring(0, keepHead)}\n...[已省略 ${trimmed.length - keepHead - keepTail} 字符]...\n${trimmed.substring(trimmed.length - keepTail)}`
}

function formatTimestamp(ts: number): string {
  if (!Number.isFinite(ts) || ts <= 0) {
    return ''
  }
  const d = new Date(ts)
  const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`
}

function buildToolEventMap(toolEvents: ToolEventData[]): Map<string, ToolEventData[]> {
  const map = new Map<string, ToolEventData[]>()
  for (let i = 0; i < toolEvents.length; i++) {
    const ev = toolEvents[i]
    const list = map.get(ev.messageId)
    if (list !== undefined) {
      list.push(ev)
    } else {
      map.set(ev.messageId, [ev])
    }
  }
  return map
}

function attachToolEventsToMessages(messages: ChatMessage[], toolEvents: ToolEventData[]): void {
  if (toolEvents.length === 0) {
    return
  }
  const eventMap = buildToolEventMap(toolEvents)
  for (let i = 0; i < messages.length; i++) {
    const message = messages[i]
    const events = eventMap.get(message.id)
    if (events === undefined || events.length === 0) {
      continue
    }
    if (message.toolCalls.length === 0) {
      message.toolCalls = []
      message.toolResults = []
      for (let j = 0; j < events.length; j++) {
        const event = events[j]
        message.toolCalls.push(new ToolCall(
          event.toolCallId,
          event.toolName,
          event.toolArguments,
          event.toolName,
          event.toolDisplayName !== '' ? event.toolDisplayName : event.toolName,
          event.sourceType,
          event.sourceLabel,
          event.permissionLevel
        ))
        if (event.toolResult !== '' || event.status === 'completed' || event.status === 'failed') {
          message.toolResults.push(new ToolResult(
            event.toolCallId,
            event.toolResult,
            event.status === 'failed',
            event.toolDisplayName,
            event.sourceLabel
          ))
        }
      }
    }
  }
}

function formatMessageTurn(message: ChatMessage, turnIndex: number): string {
  const lines: string[] = []
  const timeLabel = formatTimestamp(message.timestamp)
  const roleLabel = message.role === MessageRole.USER ? 'User' :
    (message.role === MessageRole.ASSISTANT ? 'Assistant' : 'System')
  const modelSuffix = message.role === MessageRole.ASSISTANT && message.modelName.trim() !== ''
    ? ` (${message.modelName.trim()})`
    : ''
  const timeSuffix = timeLabel !== '' ? ` · ${timeLabel}` : ''
  lines.push(`### [${turnIndex}] ${roleLabel}${modelSuffix}${timeSuffix}`)

  if (message.role === MessageRole.USER) {
    if (message.replyAnnotations.length > 0) {
      const notes: string[] = []
      for (let i = 0; i < message.replyAnnotations.length; i++) {
        const ann = message.replyAnnotations[i]
        const q = ann.quote.trim()
        const c = ann.comment.trim()
        if (q !== '' || c !== '') {
          notes.push(`- 引用「${clipBlockText(q, 180)}」：${clipBlockText(c, 260)}`)
        }
      }
      if (notes.length > 0) {
        lines.push('**批注上下文：**\n' + notes.join('\n'))
      }
    }
    if (message.attachments.length > 0) {
      const attNames: string[] = []
      for (let i = 0; i < message.attachments.length; i++) {
        const att = message.attachments[i]
        const name = att.name.trim() !== '' ? att.name.trim() : att.type
        attNames.push(`${name}${att.mimeType !== '' ? ` (${att.mimeType})` : ''}`)
      }
      lines.push(`**附件：** ${attNames.join(', ')}`)
    }
    if (message.content.trim() !== '') {
      lines.push(message.content.trim())
    }
    return lines.join('\n')
  }

  // Assistant / System turn: include search ops, tool/agent operations, reasoning excerpt, and reply content
  if (message.searchQuery.trim() !== '' || message.searchReferences.length > 0) {
    const searchLines: string[] = []
    const engineTag = message.searchEngine.trim() !== '' ? ` [${message.searchEngine.trim()}]` : ''
    searchLines.push(`- **联网搜索${engineTag}**：${message.searchQuery.trim() || '(无查询词)'}`)
    const refLimit = Math.min(message.searchReferences.length, MAX_SEARCH_REFS)
    for (let i = 0; i < refLimit; i++) {
      const ref = message.searchReferences[i]
      const snippet = ref.snippet.trim() !== '' ? ` — ${clipBlockText(ref.snippet, 160)}` : ''
      searchLines.push(`  - ${ref.title.trim() || ref.url} (${ref.url})${snippet}`)
    }
    lines.push('**检索记录：**\n' + searchLines.join('\n'))
  }

  if (message.toolCalls.length > 0) {
    const resultMap = new Map<string, ToolResult>()
    for (let i = 0; i < message.toolResults.length; i++) {
      const res = message.toolResults[i]
      resultMap.set(res.toolCallId, res)
    }
    const opLines: string[] = []
    for (let i = 0; i < message.toolCalls.length; i++) {
      const call = message.toolCalls[i]
      const res = resultMap.get(call.id)
      const displayName = call.displayName !== '' ? call.displayName : call.functionName
      const sourceSuffix = call.sourceLabel !== '' ? ` · ${call.sourceLabel}` : ''
      const statusSuffix = res !== undefined ? (res.isError ? ' [失败]' : ' [成功]') : ' [未返回结果]'
      opLines.push(`- **操作 ${i + 1}：${displayName}** (\`${call.functionName}\`${sourceSuffix})${statusSuffix}`)
      if (call.arguments.trim() !== '' && call.arguments.trim() !== '{}') {
        opLines.push(`  - 参数：${clipBlockText(call.arguments, MAX_TOOL_ARGS_CHARS)}`)
      }
      if (res !== undefined && res.content.trim() !== '') {
        opLines.push(`  - 输出：${clipBlockText(res.content, MAX_TOOL_RESULT_CHARS)}`)
      }
    }
    lines.push('**执行操作与工具结果：**\n' + opLines.join('\n'))
  }

  if (message.reasoningContent.trim() !== '') {
    lines.push(`**思考摘要：**\n${clipBlockText(message.reasoningContent, MAX_REASONING_CHARS)}`)
  }

  if (message.content.trim() !== '') {
    lines.push(message.content.trim())
  }
  return lines.join('\n')
}

export function buildLinkedSessionContextBlock(
  session: ChatSession,
  allMessages: ChatMessage[],
  toolEvents: ToolEventData[],
  maxChars: number = DEFAULT_MAX_LINKED_SESSION_CHARS
): string {
  attachToolEventsToMessages(allMessages, toolEvents)
  const activeMessages = computeActivePath(allMessages, session.activeLeafId)
    .filter((msg: ChatMessage): boolean =>
      msg.role === MessageRole.USER || msg.role === MessageRole.ASSISTANT)

  const link = buildSessionDeepLink(session.id)
  const headerLines: string[] = [
    `<linked_conversation id="${session.id}" url="${link}">`,
    `标题：${session.title.trim() !== '' ? session.title.trim() : '未命名对话'}`,
    `链接：${link}`,
    `消息数：${activeMessages.length}${session.modelId !== '' ? ` · 模型：${session.modelId}` : ''}${session.updatedAt > 0 ? ` · 更新于：${formatTimestamp(session.updatedAt)}` : ''}`
  ]
  if (session.conversationGoal.trim() !== '') {
    headerLines.push(`对话目标：${clipBlockText(session.conversationGoal, 600)}`)
  }
  if (session.contextSummary.trim() !== '') {
    headerLines.push(`早期压缩摘要：\n${clipBlockText(session.contextSummary, 2000)}`)
  }
  const header = headerLines.join('\n')
  const footer = '</linked_conversation>'

  if (activeMessages.length === 0) {
    return `${header}\n\n（该对话暂无消息记录）\n${footer}`
  }

  const formattedTurns: string[] = []
  for (let i = 0; i < activeMessages.length; i++) {
    formattedTurns.push(formatMessageTurn(activeMessages[i], i + 1))
  }

  const budgetForTurns = Math.max(2400, maxChars - header.length - footer.length - 120)
  const fullBody = formattedTurns.join('\n\n')
  if (fullBody.length <= budgetForTurns) {
    return `${header}\n\n${fullBody}\n${footer}`
  }

  // 超长时保留首条消息与尽可能多的最近消息（完整保留近期对话与操作过程）
  const firstTurn = formattedTurns[0]
  const keptTail: string[] = []
  let usedChars = firstTurn.length + 80
  for (let i = formattedTurns.length - 1; i >= 1; i--) {
    const turn = formattedTurns[i]
    if (usedChars + turn.length + 2 > budgetForTurns) {
      break
    }
    keptTail.unshift(turn)
    usedChars += turn.length + 2
  }
  const omittedCount = formattedTurns.length - 1 - keptTail.length
  const parts: string[] = [firstTurn]
  if (omittedCount > 0) {
    parts.push(`[...因长度限制，已省略中间较早的 ${omittedCount} 条对话与操作记录...]`)
  }
  for (let i = 0; i < keptTail.length; i++) {
    parts.push(keptTail[i])
  }
  return `${header}\n\n${parts.join('\n\n')}\n${footer}`
}

export function buildMissingLinkedSessionNotice(sessionId: string): string {
  const link = buildSessionDeepLink(sessionId)
  return `<linked_conversation id="${sessionId}" url="${link}" status="not_found">\n未找到链接 ${link} 对应的本地对话（可能已被删除或不存在于当前设备）。\n</linked_conversation>`
}

export function buildLinkedSessionEntryHint(
  session: ChatSession,
  allMessages: ChatMessage[],
  toolEvents: ToolEventData[]
): string {
  const activeMessages = computeActivePath(allMessages, session.activeLeafId)
    .filter((msg: ChatMessage): boolean =>
      msg.role === MessageRole.USER || msg.role === MessageRole.ASSISTANT)
  const activeIds = new Set<string>()
  let searchOps = 0
  for (let i = 0; i < activeMessages.length; i++) {
    activeIds.add(activeMessages[i].id)
    if (activeMessages[i].searchQuery.trim() !== '') {
      searchOps += 1
    }
  }
  let toolOps = 0
  for (let i = 0; i < toolEvents.length; i++) {
    if (activeIds.has(toolEvents[i].messageId)) {
      toolOps += 1
    }
  }
  const totalOps = toolOps + searchOps
  const link = buildSessionDeepLink(session.id)
  const title = formatSessionTitleForDisplay(session.title).trim() || '未命名对话'
  const updatedLabel = formatTimestamp(session.updatedAt)
  const lines: string[] = [
    `<linked_conversation_entry id="${session.id}" url="${link}" title="${title}" turns="${activeMessages.length}" operations="${totalOps}"${updatedLabel !== '' ? ` updated="${updatedLabel}"` : ''}>`,
    `用户在此引用了站内对话「${title}」（共 ${activeMessages.length} 条消息${totalOps > 0 ? `，含 ${totalOps} 次工具/操作记录` : ''}）。`,
    `为节省上下文未预加载全文；请按需调用 read_linked_conversation 工具读取（session_id="${session.id}"，推荐先用 mode="overview" 查看轮次与操作清单，再用 mode="turns" / "operation" / "search" 精准读取所需对话内容或操作结果）。`
  ]
  if (session.conversationGoal.trim() !== '') {
    lines.push(`原对话目标：${clipBlockText(session.conversationGoal, 240)}`)
  }
  lines.push('</linked_conversation_entry>')
  return lines.join('\n')
}

export function hasSessionDeepLinksInMessages(messages: ChatMessage[], extraText: string = ''): boolean {
  if (extraText !== '' && extractSessionDeepLinkIds(extraText).length > 0) {
    return true
  }
  for (let i = messages.length - 1; i >= 0; i--) {
    const msg = messages[i]
    if (msg.role === MessageRole.USER && extractSessionDeepLinkIds(msg.content).length > 0) {
      return true
    }
  }
  return false
}
