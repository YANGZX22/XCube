import { ChatMessage, ChatSession, MessageAttachment, ReasoningLevel } from '../models/ChatModels'
import { RequestMessage } from '../services/AIApiService'
import {
  COMPACT_SUMMARY_PROMPT_MARKER,
  ContextCompactionService,
  DEFAULT_COMPACT_KEEP_RECENT_TURNS,
  getContextCompactionService
} from '../services/ContextCompactionService'
import {
  CompatibilityProviderInfo,
  isMiMoCompatibleProvider,
  resolveReasoningLevelOptions
} from '../services/ProviderCompatibilityRegistry'
import { ContextUsage, MIN_COMPACT_USAGE_PERCENT } from './ContextWindowUtils'
import { PromptLanguage, pickPromptText } from './PromptLanguageUtils'

// Reserve realistic token headroom for the generated summary wrapper + body and the upcoming reply
// so automatic compaction drops usage meaningfully below threshold instead of stopping at 79.9%.
export const COMPACT_THRESHOLD_HEADROOM_PERCENT: number = 20
const MIN_SUMMARY_RESERVE_TOKENS: number = 80
const MAX_SUMMARY_RESERVE_TOKENS: number = 1600
const DEFAULT_UNKNOWN_WINDOW_SUMMARY_RESERVE: number = 400

// A cut is made at a real user turn or after an entire batch of calls and its results.
export class RequestCompactionPlan {
  anchorMessageId: string
  firstRetainedId: string
  throughToolCallId: string
  removed: RequestMessage[] = []
  private system: RequestMessage[] = []
  private retained: RequestMessage[] = []

  private constructor(messages: RequestMessage[], end: number, userIndex: number, anchor: string, through: string) {
    this.anchorMessageId = anchor
    this.firstRetainedId = userIndex < 0 ? '' : messages[userIndex].conversationUserId
    this.throughToolCallId = through
    for (let i = 0; i < messages.length; i++) {
      const message = messages[i]
      if (i >= end) {
        this.retained.push(message)
      } else if (message.role === 'system' && !message.content.startsWith(COMPACT_SUMMARY_PROMPT_MARKER)) {
        this.system.push(message)
      } else if (through !== '' && i >= userIndex && message.role === 'user' &&
        (message.sourceToolCallId === '' || message.attachments.some(attachment =>
          attachment.base64Data !== '' && RequestMessage.isBrowserSnapshot(attachment)))) {
        // Keep the active question, subsequent user corrections and the still-live browser frames.
        this.retained.push(message)
      } else {
        this.removed.push(message)
      }
    }
  }

  static beforeUser(messages: RequestMessage[], firstRetainedId: string, anchor: string = ''): RequestCompactionPlan | null {
    const index = firstRetainedId === '' ? messages.length :
      messages.findIndex(message => message.conversationUserId === firstRetainedId)
    if (index < 0) return null
    return new RequestCompactionPlan(messages, index, index < messages.length ? index : -1, anchor, '')
  }

  static forActiveTools(messages: RequestMessage[], userId: string, assistantId: string,
    keepLatestBatch: boolean = true): RequestCompactionPlan | null {
    if (userId === '' || assistantId === '') return null
    const userIndex = messages.findIndex(message => message.conversationUserId === userId)
    if (userIndex < 0) return null
    const ends: number[] = []
    const lastCalls: string[] = []
    for (let i = userIndex + 1; i < messages.length; i++) {
      const batch = messages[i]
      if (batch.conversationUserId !== '') return null
      if (batch.role !== 'assistant' || batch.toolCalls.length === 0) continue
      const ids = new Set<string>(batch.toolCalls.map(call => call.id))
      if (ids.has('') || ids.size !== batch.toolCalls.length) break
      const pending = new Set<string>(ids)
      let end = i + 1
      while (end < messages.length && messages[end].role === 'tool' && pending.delete(messages[end].toolCallId)) end++
      if (pending.size > 0) break
      while (end < messages.length && ids.has(messages[end].sourceToolCallId)) end++
      ends.push(end)
      lastCalls.push(batch.toolCalls[batch.toolCalls.length - 1].id)
      i = end - 1
    }
    if (ends.length === 0) return null
    // Leave the latest exchange verbatim when several batches are available. A single large result
    // can itself be the reason the first turn filled the window.
    const cut = keepLatestBatch ? Math.max(0, ends.length - 2) : ends.length - 1
    return new RequestCompactionPlan(messages, ends[cut], userIndex, assistantId, lastCalls[cut])
  }

  withSummary(summary: string, language: PromptLanguage): RequestMessage[] {
    const prompt = ContextCompactionService.buildSummaryRequestPrompt(summary, language)
    return this.system.concat([new RequestMessage('system', prompt)], this.retained)
  }
}

function largestFittingPrefix(length: number, fits: (count: number) => boolean): number {
  let low = 0
  let high = length
  while (low < high) {
    const middle = Math.ceil((low + high) / 2)
    if (fits(middle)) low = middle
    else high = middle - 1
  }
  return low
}

// Consume a whole prefix when possible. A single tool result may itself exceed the window.
export function takeSummaryBatch(pending: RequestMessage[], fits: (batch: RequestMessage[]) => boolean): RequestMessage[] {
  if (pending.length === 0) return []
  if (fits(pending)) return pending.splice(0)
  const count = largestFittingPrefix(pending.length - 1, size => fits(pending.slice(0, size)))
  if (count > 0) return pending.splice(0, count)
  const first = pending[0]
  if (first.content !== '') {
    let end = largestFittingPrefix(first.content.length, size =>
      fits([new RequestMessage(first.role, first.content.slice(0, size))]))
    if (end < first.content.length && end > 0) {
      const last = first.content.charCodeAt(end - 1)
      if (last >= 0xD800 && last <= 0xDBFF) end--
    }
    if (end === 0) return []
    pending[0] = new RequestMessage(first.role, first.content.slice(end), first.attachments)
    return [new RequestMessage(first.role, first.content.slice(0, end))]
  }
  const attachments = largestFittingPrefix(first.attachments.length, size =>
    fits([new RequestMessage(first.role, '', first.attachments.slice(0, size))]))
  if (attachments === 0) return []
  pending[0] = new RequestMessage(first.role, '', first.attachments.slice(attachments))
  return [new RequestMessage(first.role, '', first.attachments.slice(0, attachments))]
}

export function computeSummaryReserveTokens(limitTokens: number): number {
  if (!Number.isFinite(limitTokens) || limitTokens <= 0) {
    return DEFAULT_UNKNOWN_WINDOW_SUMMARY_RESERVE
  }
  return Math.min(
    MAX_SUMMARY_RESERVE_TOKENS,
    Math.max(MIN_SUMMARY_RESERVE_TOKENS, Math.floor(limitTokens * 0.04))
  )
}

/**
 * Select an automatic compaction cut that brings post-compaction usage (including realistic
 * summary token overhead and any mid-stream continuation messages) comfortably below threshold.
 * Prefers compacting older completed turns before slicing into the active turn's tool batches.
 */
export function selectAutomaticCompactionCut(
  session: ChatSession | null,
  source: ChatMessage[],
  messages: RequestMessage[],
  assistant: ChatMessage,
  estimate: (input: RequestMessage[]) => ContextUsage,
  before: number,
  language: PromptLanguage,
  continuation: RequestMessage[] = [],
  tokenScale: number = 1
): RequestCompactionPlan | null {
  if (session === null) {
    return null
  }
  const effectiveScale = Number.isFinite(tokenScale) && tokenScale > 1 ? tokenScale : 1
  const baseline = estimate(messages)
  const limitTokens = baseline.limitTokens
  const thresholdPercent = baseline.thresholdPercent
  const scaledBefore = Math.ceil(before * effectiveScale)
  const summaryReserve = computeSummaryReserveTokens(limitTokens)
  const targetPercent = Math.max(MIN_COMPACT_USAGE_PERCENT, thresholdPercent - COMPACT_THRESHOLD_HEADROOM_PERCENT)
  const targetTokens = limitTokens > 0
    ? Math.floor(limitTokens * targetPercent / 100)
    : Math.floor(scaledBefore * 0.7)

  const effectiveSource = source.slice()
  if (assistant.id !== '' &&
    session.contextSummaryAnchorId === assistant.id &&
    !effectiveSource.some((item: ChatMessage): boolean => item.id === assistant.id)) {
    effectiveSource.push(assistant)
  }

  let best: RequestCompactionPlan | null = null
  let smallest = scaledBefore

  // 1. Prefer compacting older completed turns first so the active turn and its tool calls remain intact.
  const history = ContextCompactionService.getEffectiveMessages(session, effectiveSource)
  let previousAnchor = -1
  for (let turns = DEFAULT_COMPACT_KEEP_RECENT_TURNS; turns >= 0; turns--) {
    const index = getContextCompactionService().automaticHistoryAnchor(history, turns)
    if (index < 0 || index === previousAnchor || index + 1 >= history.length) {
      continue
    }
    previousAnchor = index
    const cut = RequestCompactionPlan.beforeUser(messages, history[index + 1].id, history[index].id)
    if (cut === null || !cut.removed.some((message: RequestMessage): boolean => message.role !== 'system')) {
      continue
    }
    const projected = estimate(cut.withSummary('', language).concat(continuation))
    const scaledProjected = Math.ceil(projected.usedTokens * effectiveScale)
    if (scaledProjected >= smallest) {
      continue
    }
    smallest = scaledProjected
    best = cut
    if (scaledProjected + summaryReserve <= targetTokens) {
      return cut
    }
  }

  // 2. Fall back to slicing completed tool batches inside the active turn when recent/active tool
  // outputs alone fill the context window and older-turn cuts cannot reach the target headroom.
  const active = RequestCompactionPlan.forActiveTools(messages, assistant.parentId, assistant.id, true)
  if (active !== null) {
    const activeProjected = estimate(active.withSummary('', language).concat(continuation))
    const scaledActive = Math.ceil(activeProjected.usedTokens * effectiveScale)
    if (scaledActive < smallest) {
      smallest = scaledActive
      best = active
      if (scaledActive + summaryReserve <= targetTokens) {
        return active
      }
    }
  }
  const latest = RequestCompactionPlan.forActiveTools(messages, assistant.parentId, assistant.id, false)
  if (latest !== null && (active === null || latest.throughToolCallId !== active.throughToolCallId)) {
    const latestProjected = estimate(latest.withSummary('', language).concat(continuation))
    const scaledLatest = Math.ceil(latestProjected.usedTokens * effectiveScale)
    if (scaledLatest < smallest) {
      smallest = scaledLatest
      best = latest
    }
  }

  return best
}

/**
 * Normalize isolated summary-request conversation messages after attachment preparation:
 * - Replace unloaded attachments (empty base64Data) with textual metadata so wire builders never emit empty messages
 * - Drop messages with neither text nor loaded attachments
 * - Coalesce consecutive user or consecutive assistant messages for strict role-alternating APIs
 */
export function normalizeCompactionSummaryMessages(
  rawMessages: RequestMessage[],
  language: PromptLanguage = PromptLanguage.ZH_CN
): RequestMessage[] {
  const normalized: RequestMessage[] = []
  for (let i = 0; i < rawMessages.length; i++) {
    const msg = rawMessages[i]
    // Preserve provider-extracted document blocks (e.g. Moonshot PDF text injected as 'system')
    // as user context; actual system prompts & prior summaries are already separated upstream.
    const role = msg.role === 'assistant' ? 'assistant' : 'user'
    const loadedAttachments: MessageAttachment[] = []
    const unloadedLabels: string[] = []
    for (let j = 0; j < msg.attachments.length; j++) {
      const att = msg.attachments[j]
      if (att.base64Data !== '') {
        loadedAttachments.push(att)
      } else {
        const label = `${att.name !== '' ? att.name : 'attachment'} (${att.mimeType !== '' ? att.mimeType : 'application/octet-stream'}, attachmentId=${att.id})`
        if (!msg.content.includes(att.id) && (att.name === '' || !msg.content.includes(att.name))) {
          unloadedLabels.push(label)
        }
      }
    }
    const sections: string[] = []
    if (msg.content.trim() !== '') {
      sections.push(msg.content.trim())
    }
    if (unloadedLabels.length > 0) {
      const prefix = pickPromptText(language, '附件记录：', 'Attachments: ')
      const sep = pickPromptText(language, '；', '; ')
      sections.push(`${prefix}${unloadedLabels.join(sep)}`)
    }
    const finalText = sections.join('\n\n').trim()
    if (finalText === '' && loadedAttachments.length === 0) {
      continue
    }
    if (normalized.length > 0 && normalized[normalized.length - 1].role === role) {
      const prev = normalized[normalized.length - 1]
      const mergedTextParts: string[] = []
      if (prev.content !== '') {
        mergedTextParts.push(prev.content)
      }
      if (finalText !== '') {
        mergedTextParts.push(finalText)
      }
      const mergedAttachments = prev.attachments.concat(loadedAttachments)
      normalized[normalized.length - 1] = new RequestMessage(role, mergedTextParts.join('\n\n'), mergedAttachments)
      continue
    }
    normalized.push(new RequestMessage(role, finalText, loadedAttachments))
  }
  return normalized
}

/**
 * Ensure a summary batch starts with a user message so providers requiring user-first conversation
 * ordering (Anthropic, Gemini, DeepSeek Reasoner, Moonshot/Kimi, MiniMax) never reject with HTTP 400.
 */
export function frameSummaryBatchForProvider(
  batch: RequestMessage[],
  language: PromptLanguage = PromptLanguage.ZH_CN
): RequestMessage[] {
  const coalesced = normalizeCompactionSummaryMessages(batch, language)
  if (coalesced.length === 0) {
    return []
  }
  if (coalesced[0].role === 'assistant') {
    const header = pickPromptText(
      language,
      '[以下是待压缩的历史对话片段]',
      '[Earlier conversation segment to summarize]'
    )
    return [new RequestMessage('user', header)].concat(coalesced)
  }
  return coalesced
}

/**
 * Pack a summary batch into a single 'user' transcript message (preserving any loaded multimodal
 * attachments on that user message). Sending [system..., user] avoids assistant reasoning_content /
 * thinking-signature / assistant-image / role-alternation HTTP 400 rejections across all providers.
 */
export function buildSummaryTranscriptUserMessage(
  batch: RequestMessage[],
  promptText: string,
  language: PromptLanguage = PromptLanguage.ZH_CN
): RequestMessage {
  const coalesced = normalizeCompactionSummaryMessages(batch, language)
  const blocks: string[] = []
  const attachments: MessageAttachment[] = []
  for (let i = 0; i < coalesced.length; i++) {
    const item = coalesced[i]
    const roleTag = item.role === 'assistant'
      ? pickPromptText(language, '[助手]', '[Assistant]')
      : pickPromptText(language, '[用户]', '[User]')
    const text = item.content.trim()
    if (text !== '') {
      blocks.push(`${roleTag}\n${text}`)
    } else if (item.attachments.length > 0) {
      const attNote = pickPromptText(language, '（见附带文件/图片）', '(See attached media/files)')
      blocks.push(`${roleTag}\n${attNote}`)
    }
    for (let j = 0; j < item.attachments.length; j++) {
      attachments.push(item.attachments[j])
    }
  }
  const intro = pickPromptText(
    language,
    '以下是需要压缩为摘要的历史对话记录：',
    'Conversation history to summarize:'
  )
  const body = `${intro}\n<conversation_history>\n${blocks.join('\n\n')}\n</conversation_history>\n\n${promptText}`
  return new RequestMessage('user', body, attachments)
}

/**
 * Pick the safest valid reasoning level supported by the model for summary generation.
 * Note: MiMo / MiMo Token Plan reasoning models (e.g. mimo-v2.6-pro) reject thinking.disabled
 * and custom temperature when OFF is requested; use AUTO so temperature is omitted and native
 * streaming works on the first attempt.
 */
export function resolveCompactionSummaryReasoningLevel(
  info: CompatibilityProviderInfo,
  modelId: string,
  modelSupportsReasoning: boolean,
  rawOverride?: string,
  advertised: string[] = []
): string {
  if (isMiMoCompatibleProvider(info)) {
    return ReasoningLevel.AUTO
  }
  const options = resolveReasoningLevelOptions(info, modelId, modelSupportsReasoning, rawOverride, advertised)
  if (options.length === 0 || options.includes(ReasoningLevel.OFF)) {
    return ReasoningLevel.OFF
  }
  if (options.includes(ReasoningLevel.MINIMAL)) {
    return ReasoningLevel.MINIMAL
  }
  if (options.includes(ReasoningLevel.LOW)) {
    return ReasoningLevel.LOW
  }
  return options[0]
}

export function resolveCompactionSummaryOutputBudget(
  configuredMaxOutputTokens: number,
  contextWindowTokens: number,
  reasoningLevel: string,
  preferredBudget?: number
): number {
  const configured = Math.max(1, Math.floor(configuredMaxOutputTokens))
  const windowCap = contextWindowTokens > 0 ? Math.max(256, Math.floor(contextWindowTokens / 4)) : configured
  const ceiling = Math.min(configured, windowCap)
  if (reasoningLevel !== ReasoningLevel.OFF) {
    const thinkingFloor = Math.min(ceiling, 4096)
    return preferredBudget !== undefined
      ? Math.min(ceiling, Math.max(thinkingFloor, Math.floor(preferredBudget)))
      : ceiling
  }
  if (preferredBudget === undefined) {
    return ceiling
  }
  const nonThinkingFloor = Math.min(ceiling, 1536)
  return Math.min(ceiling, Math.max(nonThinkingFloor, Math.floor(preferredBudget)))
}
