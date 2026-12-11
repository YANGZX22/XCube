import { ChatMessage, MessageRole } from '../../models/ChatModels'

export function findMessageIndexById(messages: ChatMessage[], messageId: string): number {
  for (let i = 0; i < messages.length; i++) {
    if (messages[i].id === messageId) {
      return i
    }
  }
  return -1
}

export function resolveUserMessageIndexForRegenerate(messages: ChatMessage[], targetMessage: ChatMessage): number {
  const index = findMessageIndexById(messages, targetMessage.id)
  if (index < 0) {
    return -1
  }
  if (targetMessage.role === MessageRole.USER) {
    return index
  }
  for (let i = index - 1; i >= 0; i--) {
    if (messages[i].role === MessageRole.USER) {
      return i
    }
  }
  return -1
}

export function collectTailMessageIds(messages: ChatMessage[], startIndex: number): string[] {
  const ids: string[] = []
  if (startIndex < 0 || startIndex >= messages.length) {
    return ids
  }
  for (let i = startIndex; i < messages.length; i++) {
    ids.push(messages[i].id)
  }
  return ids
}

export function collectSelectedMessages(messages: ChatMessage[], selectedIds: string[]): ChatMessage[] {
  const selectedMessages: ChatMessage[] = []
  for (let i = 0; i < messages.length; i++) {
    if (selectedIds.includes(messages[i].id)) {
      selectedMessages.push(messages[i])
    }
  }
  return selectedMessages
}

export function filterMessagesByRemovedIds(messages: ChatMessage[], removedIds: string[]): ChatMessage[] {
  const remainingMessages: ChatMessage[] = []
  for (let i = 0; i < messages.length; i++) {
    if (!removedIds.includes(messages[i].id)) {
      remainingMessages.push(messages[i])
    }
  }
  return remainingMessages
}

export function collectAllMessageIds(messages: ChatMessage[]): string[] {
  const ids: string[] = []
  for (let i = 0; i < messages.length; i++) {
    ids.push(messages[i].id)
  }
  return ids
}

export function toListScrollIndexForMessage(messageIndex: number): number {
  return messageIndex + 1
}

export function syncChatMessageFromSource(target: ChatMessage, source: ChatMessage): void {
  target.id = source.id
  target.role = source.role
  target.content = source.content
  target.replyAnnotations = source.replyAnnotations
  target.timestamp = source.timestamp
  target.generationStartedAt = source.generationStartedAt
  target.generationDurationMs = source.generationDurationMs
  target.modelDurationMs = source.modelDurationMs
  target.modelRoundStartedAt = source.modelRoundStartedAt
  target.modelRoundFirstTokenAt = source.modelRoundFirstTokenAt
  target.ttftDurationMs = source.ttftDurationMs
  target.ttftRoundCount = source.ttftRoundCount
  target.auxiliaryOutputTokens = source.auxiliaryOutputTokens
  target.modelName = source.modelName
  target.modelId = source.modelId
  target.billingEnabled = source.billingEnabled
  target.billingCurrency = source.billingCurrency
  target.inputPricePerMillion = source.inputPricePerMillion
  target.outputPricePerMillion = source.outputPricePerMillion
  target.estimatedInputTokens = source.estimatedInputTokens
  target.estimatedOutputTokens = source.estimatedOutputTokens
  target.estimatedCost = source.estimatedCost
  target.uncachedInputTokens = source.uncachedInputTokens
  target.cacheReadTokens = source.cacheReadTokens
  target.cacheWriteTokens = source.cacheWriteTokens
  target.tokenUsageTracked = source.tokenUsageTracked
  target.tokenUsageExact = source.tokenUsageExact
  target.reasoningContent = source.reasoningContent
  target.attachments = source.attachments.slice()
  target.isGenerating = source.isGenerating
  target.searchReferences = source.searchReferences.slice()
  target.searchQuery = source.searchQuery
  target.searchEngine = source.searchEngine
  target.searchSource = source.searchSource
  target.isSearching = source.isSearching
  target.contextCompactionState = source.contextCompactionState
  target.toolCalls = source.toolCalls.slice()
  target.toolResults = source.toolResults.slice()
  target.responseSegments = source.responseSegments.slice()
  target.toolCallId = source.toolCallId
}
