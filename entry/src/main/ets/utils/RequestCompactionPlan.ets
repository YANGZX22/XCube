import { RequestMessage } from '../services/AIApiService'
import { COMPACT_SUMMARY_PROMPT_MARKER, ContextCompactionService } from '../services/ContextCompactionService'
import { PromptLanguage } from './PromptLanguageUtils'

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
