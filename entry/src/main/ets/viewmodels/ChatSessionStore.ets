import { ChatMessage, ChatSession, ToolCall, ToolResult } from '../models/ChatModels'
import { DatabaseService, ToolEventData } from '../services/DatabaseService'
import { getDefaultSessionTitleText } from '../utils/ChatSessionDisplayHelper'
import { AppStateManager } from './AppStateManager'

// 会话存储与状态聚合：集中处理会话的创建、加载、删除和偏好状态更新
export class ChatSessionStore {
  private databaseService: DatabaseService
  private appStateManager: AppStateManager
  private createId: () => string
  private onSessionListChanged: () => void
  private defaultTitle: string

  private currentSession: ChatSession | null = null
  private pendingSession: ChatSession | null = null
  private pendingInserts: Map<string, Promise<void>> = new Map()
  private modelSelectionWrite: Promise<void> = Promise.resolve()

  constructor(
    databaseService: DatabaseService,
    appStateManager: AppStateManager,
    createId: () => string,
    onSessionListChanged: () => void,
    defaultTitle: string = ''
  ) {
    this.databaseService = databaseService
    this.appStateManager = appStateManager
    this.createId = createId
    this.onSessionListChanged = onSessionListChanged
    this.defaultTitle = defaultTitle
  }

  private resolveDefaultTitle(): string {
    return this.defaultTitle !== '' ? this.defaultTitle : getDefaultSessionTitleText()
  }

  async createNewSession(
    title: string = '',
    assistantId: string = 'default',
    modelIdSeed: string = '',
    providerIdSeed: string = ''
  ): Promise<ChatSession> {
    // Switching to a real session invalidates any in-memory placeholder session.
    this.pendingSession = null
    const sessionId = this.createId()
    const modelId = modelIdSeed !== '' ? modelIdSeed : this.appStateManager.getCurrentModelId()
    const providerId = providerIdSeed !== '' ? providerIdSeed : this.appStateManager.getCurrentProviderId()
    const sessionTitle = title !== '' ? title : this.resolveDefaultTitle()

    const session = new ChatSession(sessionId, sessionTitle, modelId, providerId, assistantId)
    await this.databaseService.createSession(session)
    this.currentSession = session
    this.onSessionListChanged()
    return session
  }

  createPendingSession(
    title: string = '',
    assistantId: string = 'default',
    modelIdSeed: string = '',
    providerIdSeed: string = ''
  ): ChatSession {
    const sessionId = this.createId()
    const modelId = modelIdSeed !== '' ? modelIdSeed : this.appStateManager.getCurrentModelId()
    const providerId = providerIdSeed !== '' ? providerIdSeed : this.appStateManager.getCurrentProviderId()
    const sessionTitle = title !== '' ? title : this.resolveDefaultTitle()

    const session = new ChatSession(sessionId, sessionTitle, modelId, providerId, assistantId)
    this.pendingSession = session
    this.currentSession = session
    return session
  }

  async persistPendingSession(): Promise<void> {
    const session = this.pendingSession
    if (session === null || session.isIncognito) return
    const existing = this.pendingInserts.get(session.id)
    if (existing) return existing
    const insert = this.databaseService.createSession(session).then((): void => {
      if (this.pendingSession === session) this.pendingSession = null
      this.onSessionListChanged()
    }).finally((): void => { this.pendingInserts.delete(session.id) })
    this.pendingInserts.set(session.id, insert)
    return insert
  }

  setCurrentSessionIncognito(active: boolean): ChatSession | null {
    const session = this.currentSession
    if (session === null) {
      return null
    }
    session.isIncognito = active
    if (active) {
      this.pendingSession = session
    }
    return session
  }

  destroyIncognitoSession(sessionId: string): void {
    if (this.currentSession !== null &&
      (sessionId === '' || this.currentSession.id === sessionId) &&
      this.currentSession.isIncognito) {
      this.currentSession.messages = []
      this.currentSession.draftText = ''
      this.currentSession.draftAttachments = []
      this.currentSession.draftAnnotations = []
      this.currentSession = null
    }
    if (this.pendingSession !== null &&
      (sessionId === '' || this.pendingSession.id === sessionId) &&
      this.pendingSession.isIncognito) {
      this.pendingSession = null
    }
  }

  async loadSession(sessionId: string): Promise<ChatSession | null> {
    return await this.loadSessionWithMessages(
      sessionId,
      async (): Promise<ChatMessage[]> => await this.databaseService.getMessages(sessionId)
    )
  }

  private async loadSessionWithMessages(
    sessionId: string,
    loadMessages: () => Promise<ChatMessage[]>
  ): Promise<ChatSession | null> {
    await this.modelSelectionWrite
    const session = await this.databaseService.getSession(sessionId)
    if (session === null) {
      return null
    }

    const messages = await loadMessages()
    const toolEvents = await this.databaseService.getToolEventsBySession(sessionId)
    this.rehydrateToolEvents(messages, toolEvents)
    session.messages = messages
    this.pendingSession = null
    this.currentSession = session
    return session
  }

  private buildToolEventMap(toolEvents: ToolEventData[]): Map<string, ToolEventData[]> {
    const eventMap = new Map<string, ToolEventData[]>()
    for (let i = 0; i < toolEvents.length; i++) {
      const event = toolEvents[i]
      const existing = eventMap.get(event.messageId)
      if (existing !== undefined) {
        existing.push(event)
        continue
      }
      eventMap.set(event.messageId, [event])
    }
    return eventMap
  }

  private rehydrateToolEvents(messages: ChatMessage[], toolEvents: ToolEventData[]): void {
    const eventMap = this.buildToolEventMap(toolEvents)
    for (let i = 0; i < messages.length; i++) {
      const message = messages[i]
      const messageToolEvents = eventMap.get(message.id)
      if (messageToolEvents === undefined || messageToolEvents.length === 0) {
        continue
      }
      message.toolCalls = []
      message.toolResults = []
      for (let j = 0; j < messageToolEvents.length; j++) {
        const event = messageToolEvents[j]
        const toolCall = new ToolCall(
          event.toolCallId,
          event.toolName,
          event.toolArguments,
          event.toolName,
          event.toolDisplayName !== '' ? event.toolDisplayName : event.toolName,
          event.sourceType,
          event.sourceLabel,
          event.permissionLevel
        )
        message.toolCalls.push(toolCall)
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

  async getAllSessions(): Promise<ChatSession[]> {
    return await this.databaseService.getAllSessions()
  }

  async deleteSession(sessionId: string): Promise<boolean> {
    if ((this.currentSession !== null && this.currentSession.id === sessionId && this.currentSession.isIncognito) ||
      (this.pendingSession !== null && this.pendingSession.id === sessionId && this.pendingSession.isIncognito)) {
      this.destroyIncognitoSession(sessionId)
      return true
    }
    const deleted = await this.databaseService.deleteSession(sessionId)
    if (!deleted) {
      return false
    }
    if (this.currentSession !== null && this.currentSession.id === sessionId) {
      this.currentSession = null
    }
    if (this.pendingSession !== null && this.pendingSession.id === sessionId) {
      this.pendingSession = null
    }
    this.onSessionListChanged()
    return true
  }

  async toggleSessionFavorite(sessionId: string): Promise<boolean> {
    const isFavorite = await this.databaseService.toggleSessionFavorite(sessionId)
    if (this.currentSession !== null && this.currentSession.id === sessionId) {
      this.currentSession.isFavorite = isFavorite
    }
    this.onSessionListChanged()
    return isFavorite
  }

  async toggleSessionPinned(sessionId: string): Promise<boolean> {
    const isPinned = await this.databaseService.toggleSessionPinned(sessionId)
    if (this.currentSession !== null && this.currentSession.id === sessionId) {
      this.currentSession.isPinned = isPinned
      this.currentSession.pinnedAt = isPinned ? Date.now() : 0
    }
    this.onSessionListChanged()
    return isPinned
  }

  async updateCurrentSessionTitle(title: string): Promise<boolean> {
    if (this.currentSession === null) {
      return false
    }

    this.currentSession.title = title
    if (this.currentSession.isIncognito) {
      return true
    }
    await this.databaseService.updateSessionTitle(this.currentSession.id, title)
    this.onSessionListChanged()
    return true
  }

  async updateCurrentSessionModelSelection(modelId: string, providerId: string, reasoningLevel: string): Promise<boolean> {
    const session = this.currentSession
    if (session === null) return false
    if (session.modelId === modelId && session.providerId === providerId && session.reasoningLevel === reasoningLevel) return true
    session.modelId = modelId
    session.providerId = providerId
    session.reasoningLevel = reasoningLevel
    if (session.isIncognito) return true
    const insert = this.pendingInserts.get(session.id)
    if (this.pendingSession === session && !insert) return true
    const write = this.modelSelectionWrite.then(async (): Promise<void> => {
      if (insert) await insert
      await this.databaseService.updateSessionModelSelection(session.id, modelId, providerId, reasoningLevel)
    })
    this.modelSelectionWrite = write.catch((error: Object) => console.error('ChatSessionStore', 'Failed to save model selection', error))
    await write
    return true
  }

  async updateCurrentSessionConversationGoal(conversationGoal: string): Promise<boolean> {
    if (this.currentSession === null) {
      return false
    }

    this.currentSession.conversationGoal = conversationGoal
    if (this.currentSession.isIncognito ||
      (this.pendingSession !== null && this.pendingSession.id === this.currentSession.id)) {
      return true
    }

    await this.databaseService.updateSessionConversationGoal(this.currentSession.id, conversationGoal)
    return true
  }

  getCurrentSession(): ChatSession | null {
    return this.currentSession
  }

  setCurrentSession(session: ChatSession | null): void {
    this.currentSession = session
    if (session === null) {
      this.pendingSession = null
      return
    }
    if (this.pendingSession !== null && this.pendingSession.id !== session.id) {
      this.pendingSession = null
    }
  }

  getCurrentSessionTitle(): string {
    if (this.currentSession !== null) {
      return this.currentSession.title
    }
    return this.defaultTitle
  }

  hasPendingSession(): boolean {
    return this.pendingSession !== null
  }

  isCurrentSessionPending(): boolean {
    return this.currentSession !== null &&
      this.pendingSession !== null &&
      this.currentSession.id === this.pendingSession.id
  }
}
