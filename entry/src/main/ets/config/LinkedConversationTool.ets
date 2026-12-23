// 按需读取引用对话的内置只读工具：仅允许读取当前对话中通过 xcube://chat/<sessionId> 显式引用的目标对话。
import {
  ChatMessage,
  ChatSession,
  MessageRole,
  ToolCall,
  ToolConfig,
  ToolDefinition,
  ToolFunction,
  ToolParameters,
  ToolPermissionLevel,
  ToolResult,
  ToolSourceType
} from '../models/ChatModels'
import { computeActivePath } from '../pages/chat/ChatMessageTreeHelper'
import { getDatabaseService, ToolEventData } from '../services/DatabaseService'
import { ToolExecutionContext, ToolExecutor } from '../services/ToolRegistry'
import {
  buildSessionDeepLink,
  parseSessionDeepLink
} from '../utils/SessionDeepLinkUtils'

export const READ_LINKED_CONVERSATION_TOOL_ID: string = 'read_linked_conversation'

const MAX_OVERVIEW_PREVIEW_CHARS: number = 180
const MAX_TURNS_PER_READ: number = 20
const MAX_TURN_TOOL_ARGS_CHARS: number = 1000
const MAX_TURN_TOOL_RESULT_CHARS: number = 2000
const DEFAULT_OPERATION_MAX_CHARS: number = 12000
const HARD_OPERATION_MAX_CHARS: number = 32000
const MAX_SEARCH_MATCHES: number = 25

// 按宿主会话记录显式授权的引用会话白名单，严格防止越权读取未引用的本地会话。
const allowedLinkedSessionsByOwner: Map<string, Set<string>> = new Map()

export function authorizeLinkedSessionsForOwner(ownerSessionId: string, linkedIds: string[]): void {
  const owner = ownerSessionId.trim()
  if (linkedIds.length === 0) {
    return
  }
  let allowed = allowedLinkedSessionsByOwner.get(owner)
  if (allowed === undefined) {
    allowed = new Set<string>()
    allowedLinkedSessionsByOwner.set(owner, allowed)
  }
  for (let i = 0; i < linkedIds.length; i++) {
    const id = linkedIds[i].trim()
    if (id !== '') {
      allowed.add(id)
    }
  }
}

export function isLinkedSessionAuthorized(ownerSessionId: string, targetSessionId: string): boolean {
  const target = targetSessionId.trim()
  if (target === '') {
    return false
  }
  const owner = ownerSessionId.trim()
  const scoped = allowedLinkedSessionsByOwner.get(owner)
  if (scoped !== undefined && scoped.has(target)) {
    return true
  }
  if (owner !== '') {
    const fallback = allowedLinkedSessionsByOwner.get('')
    if (fallback !== undefined && fallback.has(target)) {
      return true
    }
  }
  return false
}

class ReadLinkedConversationArgs {
  sessionId: string = ''
  mode: string = 'overview'
  startTurn: number = 1
  endTurn: number = 10
  turn: number = 0
  operationIndex: number = 0
  toolCallId: string = ''
  query: string = ''
  includeOperations: boolean = true
  includeReasoning: boolean = false
  offset: number = 0
  maxChars: number = DEFAULT_OPERATION_MAX_CHARS
}

function parseReadArgs(rawArgs: string): ReadLinkedConversationArgs {
  const parsed = new ReadLinkedConversationArgs()
  try {
    const obj = JSON.parse(rawArgs) as Record<string, Object>
    if (obj === null || typeof obj !== 'object') {
      return parsed
    }
    const rawSession = typeof obj['session_id'] === 'string' ? obj['session_id'] as string :
      (typeof obj['sessionId'] === 'string' ? obj['sessionId'] as string :
        (typeof obj['url'] === 'string' ? obj['url'] as string : ''))
    const fromLink = parseSessionDeepLink(rawSession)
    parsed.sessionId = fromLink !== '' ? fromLink : rawSession.trim()

    const rawMode = typeof obj['mode'] === 'string' ? (obj['mode'] as string).trim().toLowerCase() : ''
    if (rawMode === 'overview' || rawMode === 'turns' || rawMode === 'operation' || rawMode === 'search') {
      parsed.mode = rawMode
    }
    if (typeof obj['start_turn'] === 'number' && Number.isFinite(obj['start_turn'] as number)) {
      parsed.startTurn = Math.max(1, Math.floor(obj['start_turn'] as number))
    }
    if (typeof obj['end_turn'] === 'number' && Number.isFinite(obj['end_turn'] as number)) {
      parsed.endTurn = Math.max(parsed.startTurn, Math.floor(obj['end_turn'] as number))
    }
    if (typeof obj['turn'] === 'number' && Number.isFinite(obj['turn'] as number)) {
      parsed.turn = Math.max(0, Math.floor(obj['turn'] as number))
    }
    if (typeof obj['operation_index'] === 'number' && Number.isFinite(obj['operation_index'] as number)) {
      parsed.operationIndex = Math.max(0, Math.floor(obj['operation_index'] as number))
    }
    if (typeof obj['tool_call_id'] === 'string') {
      parsed.toolCallId = (obj['tool_call_id'] as string).trim()
    }
    if (typeof obj['query'] === 'string') {
      parsed.query = (obj['query'] as string).trim()
    }
    if (typeof obj['include_operations'] === 'boolean') {
      parsed.includeOperations = obj['include_operations'] as boolean
    }
    if (typeof obj['include_reasoning'] === 'boolean') {
      parsed.includeReasoning = obj['include_reasoning'] as boolean
    }
    if (typeof obj['offset'] === 'number' && Number.isFinite(obj['offset'] as number)) {
      parsed.offset = Math.max(0, Math.floor(obj['offset'] as number))
    }
    if (typeof obj['max_chars'] === 'number' && Number.isFinite(obj['max_chars'] as number)) {
      parsed.maxChars = Math.max(500, Math.min(HARD_OPERATION_MAX_CHARS, Math.floor(obj['max_chars'] as number)))
    }
    // 根据参数自动推断意图模式，减少模型漏填 mode 时的摩擦
    if (rawMode === '') {
      if (parsed.toolCallId !== '' || (parsed.turn > 0 && parsed.operationIndex > 0)) {
        parsed.mode = 'operation'
      } else if (parsed.query !== '') {
        parsed.mode = 'search'
      } else if (obj['start_turn'] !== undefined || obj['end_turn'] !== undefined || parsed.turn > 0) {
        parsed.mode = 'turns'
        if (parsed.turn > 0 && obj['start_turn'] === undefined) {
          parsed.startTurn = parsed.turn
          parsed.endTurn = parsed.turn
        }
      }
    }
  } catch (_error) {
  }
  return parsed
}

function clipText(text: string, maxChars: number): string {
  const trimmed = text.trim()
  if (trimmed.length <= maxChars) {
    return trimmed
  }
  return `${trimmed.substring(0, maxChars)}…[已截断，总长 ${trimmed.length} 字符]`
}

function formatClockTime(ts: number): string {
  if (!Number.isFinite(ts) || ts <= 0) {
    return ''
  }
  const d = new Date(ts)
  const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`
}

function hydrateToolEvents(messages: ChatMessage[], toolEvents: ToolEventData[]): void {
  if (toolEvents.length === 0) {
    return
  }
  const eventMap = new Map<string, ToolEventData[]>()
  for (let i = 0; i < toolEvents.length; i++) {
    const ev = toolEvents[i]
    const list = eventMap.get(ev.messageId)
    if (list !== undefined) {
      list.push(ev)
    } else {
      eventMap.set(ev.messageId, [ev])
    }
  }
  for (let i = 0; i < messages.length; i++) {
    const msg = messages[i]
    const events = eventMap.get(msg.id)
    if (events === undefined || events.length === 0 || msg.toolCalls.length > 0) {
      continue
    }
    msg.toolCalls = []
    msg.toolResults = []
    for (let j = 0; j < events.length; j++) {
      const event = events[j]
      msg.toolCalls.push(new ToolCall(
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
        msg.toolResults.push(new ToolResult(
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

function getResultMap(msg: ChatMessage): Map<string, ToolResult> {
  const map = new Map<string, ToolResult>()
  for (let i = 0; i < msg.toolResults.length; i++) {
    map.set(msg.toolResults[i].toolCallId, msg.toolResults[i])
  }
  return map
}

function buildOverviewResponse(session: ChatSession, activeMessages: ChatMessage[]): string {
  const lines: string[] = [
    `# 引用对话目录：${session.title.trim() !== '' ? session.title.trim() : '未命名对话'}`,
    `- 链接：${buildSessionDeepLink(session.id)}`,
    `- 会话 ID：${session.id}`,
    `- 总消息数：${activeMessages.length}${session.modelId !== '' ? ` · 模型：${session.modelId}` : ''}${session.updatedAt > 0 ? ` · 更新于：${formatClockTime(session.updatedAt)}` : ''}`
  ]
  if (session.conversationGoal.trim() !== '') {
    lines.push(`- 对话目标：${clipText(session.conversationGoal, 400)}`)
  }
  if (session.contextSummary.trim() !== '') {
    lines.push(`\n## 历史压缩摘要\n${clipText(session.contextSummary, 1600)}`)
  }
  lines.push('\n## 轮次与操作索引')
  for (let i = 0; i < activeMessages.length; i++) {
    const msg = activeMessages[i]
    const turnNo = i + 1
    const role = msg.role === MessageRole.USER ? 'User' : 'Assistant'
    const preview = clipText(msg.content.replace(/\s+/g, ' '), MAX_OVERVIEW_PREVIEW_CHARS)
    const attSuffix = msg.attachments.length > 0 ? ` [附件:${msg.attachments.length}]` : ''
    lines.push(`- **#${turnNo} ${role}**${attSuffix}：${preview !== '' ? preview : '(无正文)'}`)
    if (msg.searchQuery.trim() !== '') {
      lines.push(`  - 联网搜索：${clipText(msg.searchQuery, 120)}（引用 ${msg.searchReferences.length} 条）`)
    }
    if (msg.toolCalls.length > 0) {
      const resMap = getResultMap(msg)
      for (let j = 0; j < msg.toolCalls.length; j++) {
        const call = msg.toolCalls[j]
        const res = resMap.get(call.id)
        const name = call.displayName !== '' ? call.displayName : call.functionName
        const status = res !== undefined ? (res.isError ? '失败' : `成功/${res.content.length}字`) : '无输出'
        lines.push(`  - 操作 ${j + 1} [tool_call_id="${call.id}"]：${name} (\`${call.functionName}\`) · ${status}`)
      }
    }
  }
  lines.push('\n提示：使用 mode="turns" (start_turn, end_turn) 读取完整对话与操作摘要；使用 mode="operation" (tool_call_id 或 turn+operation_index) 读取某次操作的完整参数与输出；使用 mode="search" (query) 在该对话内按关键词检索。')
  return lines.join('\n')
}

function buildTurnsResponse(
  session: ChatSession,
  activeMessages: ChatMessage[],
  args: ReadLinkedConversationArgs
): string {
  const total = activeMessages.length
  if (total === 0) {
    return `引用对话「${session.title}」暂无消息记录。`
  }
  const start = Math.max(1, Math.min(total, args.startTurn))
  const requestedEnd = args.endTurn >= start ? args.endTurn : start
  const end = Math.min(total, Math.min(requestedEnd, start + MAX_TURNS_PER_READ - 1))

  const lines: string[] = [
    `# 引用对话正文：${session.title.trim() !== '' ? session.title.trim() : '未命名对话'}（第 ${start}-${end} / 共 ${total} 条）`
  ]

  for (let turnNo = start; turnNo <= end; turnNo++) {
    const msg = activeMessages[turnNo - 1]
    const role = msg.role === MessageRole.USER ? 'User' : 'Assistant'
    const time = formatClockTime(msg.timestamp)
    const model = msg.role === MessageRole.ASSISTANT && msg.modelName !== '' ? ` (${msg.modelName})` : ''
    lines.push(`\n### [#${turnNo}] ${role}${model}${time !== '' ? ` · ${time}` : ''}`)

    if (msg.role === MessageRole.USER) {
      if (msg.replyAnnotations.length > 0) {
        const notes: string[] = []
        for (let k = 0; k < msg.replyAnnotations.length; k++) {
          notes.push(`- 引用「${clipText(msg.replyAnnotations[k].quote, 160)}」：${clipText(msg.replyAnnotations[k].comment, 240)}`)
        }
        lines.push('**批注：**\n' + notes.join('\n'))
      }
      if (msg.attachments.length > 0) {
        const names: string[] = []
        for (let k = 0; k < msg.attachments.length; k++) {
          names.push(msg.attachments[k].name || msg.attachments[k].type)
        }
        lines.push(`**附件：** ${names.join(', ')}`)
      }
      if (msg.content.trim() !== '') {
        lines.push(msg.content.trim())
      }
      continue
    }

    if (args.includeOperations && (msg.searchQuery.trim() !== '' || msg.searchReferences.length > 0)) {
      const sLines: string[] = [`- 搜索词：${msg.searchQuery.trim() || '(空)'}`]
      const limit = Math.min(msg.searchReferences.length, 6)
      for (let k = 0; k < limit; k++) {
        const r = msg.searchReferences[k]
        sLines.push(`  - ${r.title || r.url} (${r.url})${r.snippet ? ` — ${clipText(r.snippet, 160)}` : ''}`)
      }
      lines.push('**检索记录：**\n' + sLines.join('\n'))
    }

    if (args.includeOperations && msg.toolCalls.length > 0) {
      const resMap = getResultMap(msg)
      const opLines: string[] = []
      for (let j = 0; j < msg.toolCalls.length; j++) {
        const call = msg.toolCalls[j]
        const res = resMap.get(call.id)
        const name = call.displayName !== '' ? call.displayName : call.functionName
        const status = res !== undefined ? (res.isError ? '失败' : '成功') : '无输出'
        opLines.push(`- **操作 ${j + 1} [tool_call_id="${call.id}"]：${name}** (\`${call.functionName}\`) [${status}]`)
        if (call.arguments.trim() !== '' && call.arguments.trim() !== '{}') {
          opLines.push(`  - 参数：${clipText(call.arguments, MAX_TURN_TOOL_ARGS_CHARS)}`)
        }
        if (res !== undefined && res.content.trim() !== '') {
          opLines.push(`  - 输出：${clipText(res.content, MAX_TURN_TOOL_RESULT_CHARS)}`)
        }
      }
      lines.push('**执行操作：**\n' + opLines.join('\n'))
    }

    if (args.includeReasoning && msg.reasoningContent.trim() !== '') {
      lines.push(`**思考过程：**\n${clipText(msg.reasoningContent, 1600)}`)
    }

    if (msg.content.trim() !== '') {
      lines.push(msg.content.trim())
    }
  }

  if (end < total) {
    lines.push(`\n（还有第 ${end + 1}-${total} 条消息未读取，可继续调用 mode="turns" 读取）`)
  }
  return lines.join('\n')
}

function buildOperationResponse(
  session: ChatSession,
  activeMessages: ChatMessage[],
  args: ReadLinkedConversationArgs
): string {
  let matchedCall: ToolCall | null = null
  let matchedResult: ToolResult | null = null
  let matchedTurnNo = 0
  let matchedOpIndex = 0

  if (args.toolCallId !== '') {
    for (let i = 0; i < activeMessages.length && matchedCall === null; i++) {
      const msg = activeMessages[i]
      const resMap = getResultMap(msg)
      for (let j = 0; j < msg.toolCalls.length; j++) {
        if (msg.toolCalls[j].id === args.toolCallId) {
          matchedCall = msg.toolCalls[j]
          matchedResult = resMap.get(matchedCall.id) ?? null
          matchedTurnNo = i + 1
          matchedOpIndex = j + 1
          break
        }
      }
    }
  } else if (args.turn >= 1 && args.turn <= activeMessages.length) {
    const msg = activeMessages[args.turn - 1]
    const idx = Math.max(1, args.operationIndex) - 1
    if (idx >= 0 && idx < msg.toolCalls.length) {
      matchedCall = msg.toolCalls[idx]
      const resMap = getResultMap(msg)
      matchedResult = resMap.get(matchedCall.id) ?? null
      matchedTurnNo = args.turn
      matchedOpIndex = idx + 1
    }
  }

  if (matchedCall === null) {
    return JSON.stringify({
      ok: false,
      error: '未找到指定的操作记录，请先使用 mode="overview" 查看各轮次中的 tool_call_id 与 operation_index。'
    })
  }

  const fullOutput = matchedResult !== null ? matchedResult.content : ''
  const sliceStart = Math.min(args.offset, fullOutput.length)
  const sliceEnd = Math.min(fullOutput.length, sliceStart + args.maxChars)
  const outputSlice = fullOutput.substring(sliceStart, sliceEnd)

  const lines: string[] = [
    `# 操作详情（${session.title.trim() || '未命名对话'} · 第 #${matchedTurnNo} 轮 · 操作 ${matchedOpIndex}）`,
    `- 工具：${matchedCall.displayName !== '' ? matchedCall.displayName : matchedCall.functionName} (\`${matchedCall.functionName}\`)`,
    `- tool_call_id：${matchedCall.id}`,
    `- 来源：${matchedCall.sourceLabel || '内置工具'}`,
    `- 状态：${matchedResult !== null ? (matchedResult.isError ? '失败' : '成功') : '无输出'}`,
    `\n## 参数\n${matchedCall.arguments.trim() !== '' ? matchedCall.arguments : '{}'}`,
    `\n## 执行输出（字符区间 ${sliceStart}-${sliceEnd} / 总计 ${fullOutput.length}）\n${outputSlice !== '' ? outputSlice : '(空)'}`
  ]
  if (sliceEnd < fullOutput.length) {
    lines.push(`\n（剩余 ${fullOutput.length - sliceEnd} 字符，可传 offset=${sliceEnd} 继续分页读取）`)
  }
  return lines.join('\n')
}

function buildSearchResponse(
  session: ChatSession,
  activeMessages: ChatMessage[],
  query: string
): string {
  const needle = query.trim().toLowerCase()
  if (needle === '') {
    return JSON.stringify({ ok: false, error: 'mode="search" 需要提供非空 query 参数。' })
  }
  const hits: string[] = []
  const extractSnippet = (source: string): string => {
    const idx = source.toLowerCase().indexOf(needle)
    if (idx < 0) return ''
    const start = Math.max(0, idx - 80)
    const end = Math.min(source.length, idx + needle.length + 140)
    return `${start > 0 ? '…' : ''}${source.substring(start, end).replace(/\s+/g, ' ')}${end < source.length ? '…' : ''}`
  }

  for (let i = 0; i < activeMessages.length && hits.length < MAX_SEARCH_MATCHES; i++) {
    const msg = activeMessages[i]
    const turnNo = i + 1
    const role = msg.role === MessageRole.USER ? 'User' : 'Assistant'
    const bodySnippet = extractSnippet(msg.content)
    if (bodySnippet !== '') {
      hits.push(`- **#${turnNo} ${role} 正文**：${bodySnippet}`)
    }
    const resMap = getResultMap(msg)
    for (let j = 0; j < msg.toolCalls.length && hits.length < MAX_SEARCH_MATCHES; j++) {
      const call = msg.toolCalls[j]
      const res = resMap.get(call.id)
      const argsSnippet = extractSnippet(call.arguments)
      const outSnippet = res !== undefined ? extractSnippet(res.content) : ''
      if (argsSnippet !== '' || outSnippet !== '' || call.functionName.toLowerCase().includes(needle)) {
        const piece = outSnippet !== '' ? outSnippet : (argsSnippet !== '' ? argsSnippet : call.functionName)
        hits.push(`- **#${turnNo} 操作 ${j + 1} [tool_call_id="${call.id}"] ${call.displayName || call.functionName}**：${piece}`)
      }
    }
  }

  if (hits.length === 0) {
    return `在引用对话「${session.title.trim() || session.id}」中未找到包含「${query}」的内容或操作记录。`
  }
  return `# 引用对话检索结果（${session.title.trim() || session.id}，关键词「${query}」，命中 ${hits.length} 处）\n\n${hits.join('\n')}`
}

class ReadLinkedConversationExecutor implements ToolExecutor {
  async execute(rawArgs: string, context?: ToolExecutionContext): Promise<string> {
    const args = parseReadArgs(rawArgs)
    if (args.sessionId === '') {
      return JSON.stringify({ ok: false, error: '缺少有效的 session_id（可传会话 ID 或 xcube://chat/<id>）。' })
    }
    const ownerSessionId = context !== undefined ? context.sessionId : ''
    if (!isLinkedSessionAuthorized(ownerSessionId, args.sessionId)) {
      return JSON.stringify({
        ok: false,
        error: `无权读取对话 ${args.sessionId}：仅允许读取当前对话中用户通过链接显式引用的对话。`
      })
    }

    try {
      const db = getDatabaseService()
      const session = await db.getSession(args.sessionId)
      if (session === null) {
        return JSON.stringify({
          ok: false,
          error: `未找到链接对应的对话（${buildSessionDeepLink(args.sessionId)}），可能已被删除。`
        })
      }
      const allMessages = await db.getMessages(args.sessionId)
      const toolEvents = await db.getToolEventsBySession(args.sessionId)
      hydrateToolEvents(allMessages, toolEvents)
      const activeMessages = computeActivePath(allMessages, session.activeLeafId)
        .filter((msg: ChatMessage): boolean =>
          msg.role === MessageRole.USER || msg.role === MessageRole.ASSISTANT)

      if (args.mode === 'turns') {
        return buildTurnsResponse(session, activeMessages, args)
      }
      if (args.mode === 'operation') {
        return buildOperationResponse(session, activeMessages, args)
      }
      if (args.mode === 'search') {
        return buildSearchResponse(session, activeMessages, args.query)
      }
      return buildOverviewResponse(session, activeMessages)
    } catch (error) {
      return JSON.stringify({
        ok: false,
        error: `读取引用对话失败：${error instanceof Error ? error.message : String(error)}`
      })
    }
  }
}

export function createReadLinkedConversationToolConfig(): ToolConfig {
  return new ToolConfig(
    READ_LINKED_CONVERSATION_TOOL_ID,
    '读取引用对话',
    '按需读取当前对话中通过 xcube://chat/ 链接引用的历史对话正文、工具调用参数与操作执行结果。',
    null,
    true,
    true,
    ToolSourceType.BUILTIN,
    'builtin',
    READ_LINKED_CONVERSATION_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

export function createReadLinkedConversationToolDefinition(): ToolDefinition {
  const parameters = new ToolParameters()
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "session_id": {
        "type": "string",
        "description": "被引用对话的 session_id（或完整的 xcube://chat/<id> 链接）。仅限当前对话中用户显式粘贴引用的对话。"
      },
      "mode": {
        "type": "string",
        "enum": ["overview", "turns", "operation", "search"],
        "description": "读取模式：overview 返回全对话目录与操作清单（推荐先调）；turns 按轮次区间读取完整对话与操作摘要；operation 读取某次工具/操作的完整参数与输出（支持 offset 分页）；search 按关键词检索对话与操作记录。"
      },
      "start_turn": {
        "type": "integer",
        "minimum": 1,
        "description": "mode=turns 时的起始轮次（从 1 开始，含）。"
      },
      "end_turn": {
        "type": "integer",
        "minimum": 1,
        "description": "mode=turns 时的结束轮次（含，单次最多 20 轮）。"
      },
      "turn": {
        "type": "integer",
        "minimum": 1,
        "description": "单轮编号（用于 mode=operation 配合 operation_index，或读取单轮对话）。"
      },
      "operation_index": {
        "type": "integer",
        "minimum": 1,
        "description": "mode=operation 时该轮内的第几个操作（从 1 开始）。"
      },
      "tool_call_id": {
        "type": "string",
        "description": "mode=operation 时可直接指定概览中给出的 tool_call_id。"
      },
      "query": {
        "type": "string",
        "description": "mode=search 时的检索关键词。"
      },
      "include_operations": {
        "type": "boolean",
        "description": "mode=turns 时是否包含工具调用与搜索记录，默认 true。"
      },
      "include_reasoning": {
        "type": "boolean",
        "description": "mode=turns 时是否包含思考过程摘要，默认 false。"
      },
      "offset": {
        "type": "integer",
        "minimum": 0,
        "description": "mode=operation 读取超长输出时的字符偏移量，默认 0。"
      },
      "max_chars": {
        "type": "integer",
        "minimum": 500,
        "maximum": 32000,
        "description": "mode=operation 单次返回的最大输出字符数，默认 12000。"
      }
    },
    "required": ["session_id"]
  }`
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as object)
  const func = new ToolFunction(
    READ_LINKED_CONVERSATION_TOOL_ID,
    '按需读取当前对话中通过 xcube://chat/ 链接引用的历史对话内容与工具/操作执行详情。支持 overview（目录与操作清单）、turns（按轮次读取）、operation（查看单次操作完整参数与输出）与 search（站内关键词检索）。',
    parameters
  )
  return new ToolDefinition(func)
}

export function createReadLinkedConversationExecutor(): ToolExecutor {
  return new ReadLinkedConversationExecutor()
}
