/**
 * 导入导出服务
 * 支持将对话、附件、供应商配置等数据导出为 ZIP 文件
 * 支持从 ZIP 文件导入数据
 */

import { zlib } from '@kit.BasicServicesKit'
import { fileIo, fileUri } from '@kit.CoreFileKit'
import { Context } from '@kit.AbilityKit'
import { util } from '@kit.ArkTS'
import {
  ChatSession,
  ChatMessage,
  ModelProvider,
  ModelInfo,
  ModelInfoExtendedJson,
  ProviderType,
  ApiStyle,
  OpenAITransport,
  ProviderIconType,
  normalizeProviderCategory,
  MessageAttachment,
  AttachmentType,
  ContextCompactionUiState,
  MessageRole,
  SearchReference,
  ToolCall,
  ToolResult,
  AssistantResponseSegment,
  AssistantResponseSegmentJson
} from '../models/ChatModels'
import { Assistant, DEFAULT_ASSISTANT_ID } from '../models/AssistantModels'
import { getPresetProviderCategory } from '../config/PresetProviders'
import { DatabaseService, ToolEventData } from './DatabaseService'
import { AttachmentStorageService } from './AttachmentStorageService'
import { getPreferencesService, PreferenceKeys, RETIRED_PREFERENCE_KEYS } from './PreferencesService'
import { getSkillService } from './SkillService'
import { getThemeService } from './ThemeService'
import { getSettingsManager } from '../viewmodels/SettingsManager'
import { DEFAULT_PRIMARY_COLOR } from '../config/ThemeDefaults'
import { getAppStateManager } from '../viewmodels/AppStateManager'
import { getProviderViewModel } from '../viewmodels/ProviderViewModel'
import { buildProviderImportOrder } from '../config/ProviderOrderUtils'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { normalizeCardMaterialPreset, normalizeNavigationMaterialLevel } from '../config/MaterialEffectPreset'
import { setAppUiStateValue } from '../state/AppUiState'

import { normalizeReplyAnnotations, ReplyAnnotation } from '../models/ReplyAnnotation'
import { KnowledgeDocument, KnowledgeDocumentService } from './KnowledgeDocumentService'
import {
  encodePythonWorkspaceSessionDirectory,
  PythonWorkspaceFileInfo,
  PythonWorkspaceService
} from './PythonWorkspaceService'
import { IconDownloadCache } from './IconDownloadCache'

const ASSISTANT_AVATAR_EXPORT_DIR: string = 'assistant_avatars'
const TOOL_EVENTS_EXPORT_DIR: string = 'tool_events'
const PROVIDER_ICON_EXPORT_DIR: string = 'provider_icons'
const ICON_CACHE_EXPORT_DIR: string = 'icon_cache'
const KNOWLEDGE_EXPORT_DIR: string = 'knowledge'
const KNOWLEDGE_EXPORT_FILES_DIR: string = 'knowledge/files'
const WORKSPACES_EXPORT_DIR: string = 'workspaces'
const CUSTOM_ASSETS_EXPORT_DIR: string = 'custom_assets'
const DITTO_FILES_DIR_NAME: string = 'ditto_files'
const SERIF_FONT_ASSET_FILES: string[] = [
  'xcube_imported_serif.ttf',
  'xcube_imported_serif.otf',
  'xcube_imported_serif_name.txt',
  'xcube_imported_cjk_serif.ttf',
  'xcube_imported_cjk_serif.otf',
  'xcube_imported_cjk_serif_name.txt'
]
const MIMO_VOICE_SAMPLE_FILE: string = 'mimo_tts_reference_audio'

// 导出选项
export interface ExportOptions {
  sessionIds?: string[]
  includeAttachments: boolean
  includeProviders: boolean
  includeApiKeys?: boolean
  includePreferences: boolean
  includeKnowledge?: boolean
  includeWorkspaces?: boolean
}

// 导入选项
export interface ImportOptions {
  conflictStrategy: 'skip' | 'rename' | 'overwrite' | 'ask'
  importProviders: boolean
  importPreferences: boolean
  importKnowledge?: boolean
  importWorkspaces?: boolean
}

// 统计信息
export interface StatisticsData {
  sessionsCount: number
  messagesCount: number
  attachmentsCount: number
  totalSize: number
  preferencesCount?: number
  knowledgeCount?: number
  workspacesCount?: number
  workspaceFilesCount?: number
  providerIconsCount?: number
  cachedIconsCount?: number
}

// 同步元数据
export interface SyncMetadata {
  lastSyncTime: number
  syncVersion: number
  deviceId: string
}

// 清单数据
export interface ManifestData {
  version: string
  exportTime: number
  appVersion: string
  exportType: string
  options: ExportOptions
  statistics: StatisticsData
  sessions: SessionSummary[]
  syncMetadata: SyncMetadata
  providersCount?: number
  assistantsCount?: number
  preferencesCount?: number
  knowledgeCount?: number
  workspacesCount?: number
  workspaceFilesCount?: number
  providerIconsCount?: number
  cachedIconsCount?: number
}

// 供应商导出数据
export interface ProviderExportData {
  id: string
  name: string
  type: string
  apiStyle: string
  openaiTransport: string
  apiKey: string
  requiresApiKey: boolean
  baseUrl: string
  isEnabled: boolean
  modelsJson: string
  iconSymbol: string
  sortOrder: number
  isPreset: boolean
  iconPath: string
  apiPath: string
  customHeadersJson: string
  iconType: string
  textIcon: string
  textIconBgColor: string
  customImagePath: string
  customImageFileName?: string
  balanceConfigJson?: string
  category?: string
}

export interface KnowledgeDocumentExportData {
  id: string
  title: string
  originalName: string
  fileName: string
  mimeType: string
  size: number
  contentHash: string
  createdAt: number
  updatedAt: number
}

export interface WorkspaceFileExportEntry {
  path: string
  size: number
  modifiedAt: number
}

export interface WorkspaceExportEntry {
  sessionId: string
  archiveDir: string
  files: WorkspaceFileExportEntry[]
  directories: string[]
}

export interface AssistantExportData {
  id: string
  name: string
  avatarSymbol: string
  greetingName?: string
  avatarFileName?: string
  color: string
  systemPrompt: string
  defaultProviderId: string
  defaultModelId: string
  defaultModelName: string
  temperatureEnabled: boolean
  temperature: number
  isDefault: boolean
  createdAt: number
  updatedAt: number
  sortOrder: number
}

// 会话摘要
export interface SessionSummary {
  id: string
  title: string
  messageCount: number
  hasAttachments: boolean
  createdAt: number
  updatedAt: number
}

// 冲突信息
export interface ConflictInfo {
  type: 'session' | 'provider'
  id: string
  title: string
  localUpdatedAt: number
  importUpdatedAt: number
}

// 导入预览信息
export interface ImportPreview {
  sessionsCount: number
  messagesCount: number
  attachmentsCount: number
  providersCount: number
  assistantsCount: number
  preferencesCount: number
  knowledgeCount: number
  workspacesCount: number
  workspaceFilesCount: number
  providerIconsCount: number
  cachedIconsCount: number
  conflicts: ConflictInfo[]
  manifest: ManifestData
}

// 导入结果
export interface ImportResult {
  imported: number
  skipped: number
  overwritten: number
  preferencesRestored: number
  knowledgeImported: number
  knowledgeSkipped: number
  workspacesRestored: number
  providerIconsRestored: number
}

// 偏好设置条目
export interface PreferenceEntry {
  key: string
  value: string | number | boolean
  type: 'string' | 'number' | 'boolean'
}

// 旧备份只有一项材质设置。分别补齐缺失的新键，已有的独立选择优先。
function splitLegacyMaterialLevel(entries: PreferenceEntry[]): PreferenceEntry[] {
  const legacy = entries.find((entry: PreferenceEntry): boolean => entry.key === PreferenceKeys.LEGACY_MATERIAL_LEVEL)
  if (legacy === undefined) return entries
  const result = entries.filter((entry: PreferenceEntry): boolean => entry.key !== PreferenceKeys.LEGACY_MATERIAL_LEVEL)
  if (legacy.type === 'number' && typeof legacy.value === 'number') {
    if (!result.some((entry: PreferenceEntry): boolean => entry.key === PreferenceKeys.CARD_MATERIAL_PRESET)) {
      result.push({ key: PreferenceKeys.CARD_MATERIAL_PRESET, value: normalizeCardMaterialPreset(legacy.value), type: 'number' })
    }
    if (!result.some((entry: PreferenceEntry): boolean => entry.key === PreferenceKeys.NAVIGATION_MATERIAL_LEVEL)) {
      result.push({ key: PreferenceKeys.NAVIGATION_MATERIAL_LEVEL, value: normalizeNavigationMaterialLevel(legacy.value), type: 'number' })
    }
  }
  return result
}

// 敏感偏好键（不含 API 密钥时需跳过）
const SENSITIVE_PREFERENCE_KEYS: string[] = [
  PreferenceKeys.SEARCH_BRAVE_API_KEY,
  PreferenceKeys.SEARCH_TAVILY_API_KEY,
  PreferenceKeys.SEARCH_EXA_API_KEY,
  PreferenceKeys.SEARCH_BOCHA_API_KEY,
  PreferenceKeys.SEARCH_DEEPSEEK_API_KEY,
  PreferenceKeys.MCP_SERVER_CONFIGS_JSON,
  PreferenceKeys.WEBDAV_SERVER_URL,
  PreferenceKeys.WEBDAV_USERNAME,
  PreferenceKeys.WEBDAV_PASSWORD
]

// 会话数据
interface SessionData {
  id: string
  title: string
  modelId: string
  providerId: string
  assistantId?: string
  iconCategory?: string
  conversationGoal?: string
  reasoningLevel?: string
  createdAt: number
  updatedAt: number
  isFavorite: boolean
  isPinned?: boolean
  pinnedAt?: number
  lastMessagePreview: string
  messageCount: number
  syncVersion: number
  lastModified: number
  syncStatus: string
  deviceId: string
}

// 消息数据
interface MessageData {
  id: string
  parentId?: string
  role: string
  content: string
  replyAnnotations?: ReplyAnnotation[]
  timestamp: number
  modelName: string
  modelId?: string
  reasoningContent: string
  responseTimeline?: AssistantResponseSegmentJson[]
  contextCompactionState?: string
  billingEnabled?: boolean
  billingCurrency?: string
  inputPricePerMillion?: number
  outputPricePerMillion?: number
  estimatedInputTokens?: number
  estimatedOutputTokens?: number
  tokenUsageExact?: boolean
  generationDurationMs?: number
  modelDurationMs?: number
  ttftDurationMs?: number
  ttftRoundCount?: number
  auxiliaryOutputTokens?: number
  estimatedCost?: number
  uncachedInputTokens?: number
  cacheReadTokens?: number
  cacheWriteTokens?: number
  searchQuery: string
  searchEngine: string
  searchSource?: string
  searchReferences: SearchReferenceData[]
  attachmentIds: string[]
  toolCalls: ToolCallData[]
  toolResults: ToolResultData[]
}

// 搜索引用数据
interface SearchReferenceData {
  id: string
  title: string
  url: string
  snippet: string
  timestamp: number
}

// 工具调用数据
interface ToolCallData {
  id: string
  type: string
  functionName: string
  arguments: string
  toolId?: string
  displayName?: string
  sourceType?: string
  sourceLabel?: string
  permissionLevel?: string
}

// 工具结果数据
interface ToolResultData {
  toolCallId: string
  content: string
  isError?: boolean
  displayName?: string
  sourceLabel?: string
}

// 附件元数据
interface AttachmentMetadata {
  id: string
  type: string
  name: string
  mimeType: string
  size: number
}

interface WrittenExportAssetCounts {
  knowledgeCount: number
  workspacesCount: number
  workspaceFilesCount: number
  providerIconsCount: number
  cachedIconsCount: number
}

interface WrittenWorkspaceAssetCounts {
  workspacesCount: number
  workspaceFilesCount: number
}

interface KnowledgeImportSummary {
  imported: number
  skipped: number
}

// 导入文件数据
interface ImportFileData {
  manifest: ManifestData
  sessions: SessionData[]
  messages: Map<string, MessageData[]>
  toolEvents: Map<string, ToolEventData[]>
  attachmentsMetadata: Record<string, AttachmentMetadata[]>
  providers: ProviderExportData[]
  assistants: AssistantExportData[]
  preferences: PreferenceEntry[]
  knowledgeDocuments: KnowledgeDocumentExportData[]
  workspaces: WorkspaceExportEntry[]
  tempDir: string
}

export class ImportExportService {
  private static instance: ImportExportService | null = null
  private context: Context | null = null
  private dbService: DatabaseService
  private attachmentService: AttachmentStorageService

  private constructor() {
    this.dbService = DatabaseService.getInstance()
    this.attachmentService = AttachmentStorageService.getInstance()
  }

  static getInstance(): ImportExportService {
    if (ImportExportService.instance === null) {
      ImportExportService.instance = new ImportExportService()
    }
    return ImportExportService.instance
  }

  async initialize(context: Context): Promise<void> {
    this.context = context
  }

  // ============ 导出功能 ============

  async exportData(options: ExportOptions, onProgress?: (progress: number) => void): Promise<string> {
    if (this.context === null) {
      throw new Error('Service not initialized')
    }

    try {
      let lastProgress = -1
      const emitProgress = (progress: number): void => {
        if (onProgress && progress !== lastProgress) {
          lastProgress = progress
          onProgress(progress)
        }
      }

      emitProgress(10)

      const sessions = await this.collectSessions(options)
      emitProgress(15)
      const messages = await this.collectMessages(sessions, emitProgress)
      const toolEvents = await this.collectToolEvents(sessions)
      const attachments = this.collectAttachments(messages, options)
      const providers = options.includeProviders ? await this.collectProviders(options) : []
      const assistants = await this.collectAssistants()
      const preferences = options.includePreferences ? await this.collectPreferences(options) : []
      const knowledgeDocs = options.includeKnowledge !== false ? await this.collectKnowledgeDocuments() : []
      const workspaces = options.includeWorkspaces !== false ? await this.collectWorkspaces(sessions, options) : []

      emitProgress(30)

      const timestamp = Date.now()
      const tempDir = `${this.context.cacheDir}/export_temp_${timestamp}`
      fileIo.mkdirSync(tempDir)

      const writtenAssets = await this.writeExportFiles(
        tempDir,
        sessions,
        messages,
        toolEvents,
        attachments,
        providers,
        assistants,
        preferences,
        knowledgeDocs,
        workspaces,
        options
      )

      const manifest = this.generateManifest(
        sessions,
        messages,
        attachments,
        providers,
        assistants,
        preferences,
        writtenAssets.knowledgeCount,
        writtenAssets.workspacesCount,
        writtenAssets.workspaceFilesCount,
        writtenAssets.providerIconsCount,
        writtenAssets.cachedIconsCount,
        options
      )
      this.writeTextFile(`${tempDir}/manifest.json`, JSON.stringify(manifest, null, 2))

      emitProgress(65)

      const zipPath = `${this.context.cacheDir}/xcube_export_${timestamp}.zip`
      const zlibOptions: zlib.Options = {
        level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION,
        memLevel: zlib.MemLevel.MEM_LEVEL_DEFAULT,
        strategy: zlib.CompressStrategy.COMPRESS_STRATEGY_DEFAULT_STRATEGY
      }
      await zlib.compressFile(tempDir, zipPath, zlibOptions)

      emitProgress(90)

      this.deleteDirectory(tempDir)

      emitProgress(100)

      return zipPath
    } catch (error) {
      console.error('ImportExportService', `Export failed: ${JSON.stringify(error)}`)
      throw new Error('Export failed')
    }
  }

  private async collectSessions(options: ExportOptions): Promise<ChatSession[]> {
    const allSessions = await this.dbService.getAllSessions(false)
    if (options.sessionIds !== undefined) {
      if (options.sessionIds.length === 0) {
        return []
      }
      const result: ChatSession[] = []
      for (const session of allSessions) {
        if (options.sessionIds.includes(session.id)) {
          result.push(session)
        }
      }
      return result
    }
    return allSessions
  }

  private async collectMessages(
    sessions: ChatSession[],
    onProgress?: (progress: number) => void
  ): Promise<Map<string, ChatMessage[]>> {
    const messages = new Map<string, ChatMessage[]>()
    if (sessions.length === 0) {
      if (onProgress) {
        onProgress(25)
      }
      return messages
    }

    for (let i = 0; i < sessions.length; i++) {
      const session = sessions[i]
      const sessionMessages = await this.dbService.getMessages(session.id)
      messages.set(session.id, sessionMessages)
      if (onProgress) {
        const progress = 15 + Math.floor(((i + 1) / sessions.length) * 10)
        onProgress(progress > 25 ? 25 : progress)
      }
    }
    return messages
  }

  private async collectToolEvents(sessions: ChatSession[]): Promise<Map<string, ToolEventData[]>> {
    const eventsBySession = new Map<string, ToolEventData[]>()
    for (let i = 0; i < sessions.length; i++) {
      const session = sessions[i]
      try {
        const events = await this.dbService.getToolEventsBySession(session.id)
        if (events.length > 0) {
          eventsBySession.set(session.id, events)
        }
      } catch (error) {
        console.warn('ImportExportService', `Failed to collect tool events for ${session.id}: ${JSON.stringify(error)}`)
      }
    }
    return eventsBySession
  }

  private collectAttachments(
    messages: Map<string, ChatMessage[]>,
    options: ExportOptions
  ): Map<string, MessageAttachment[]> {
    const attachments = new Map<string, MessageAttachment[]>()
    if (!options.includeAttachments) {
      return attachments
    }

    const keys = Array.from(messages.keys())
    for (const key of keys) {
      const msgs = messages.get(key)
      if (msgs) {
        for (const msg of msgs) {
          if (msg.attachments.length > 0) {
            attachments.set(msg.id, msg.attachments)
          }
        }
      }
    }
    return attachments
  }

  private async collectProviders(options: ExportOptions): Promise<ProviderExportData[]> {
    const allProviders = await this.dbService.getAllProviders()
    const providers: ProviderExportData[] = []
    const includeSecrets = this.shouldIncludeSecrets(options)
    for (const p of allProviders) {
      const providerData: ProviderExportData = {
        id: p.id,
        name: p.name,
        type: p.type,
        apiStyle: p.apiStyle,
        openaiTransport: p.openaiTransport,
        apiKey: includeSecrets ? p.apiKey : '',
        requiresApiKey: p.requiresApiKey,
        baseUrl: p.baseUrl,
        isEnabled: p.isEnabled,
        modelsJson: p.modelsJson,
        iconSymbol: p.iconSymbol,
        sortOrder: p.sortOrder,
        isPreset: p.isPreset,
        iconPath: p.iconPath,
        apiPath: p.apiPath,
        customHeadersJson: includeSecrets ? p.customHeadersJson : '',
        iconType: p.iconType,
        textIcon: p.textIcon,
        textIconBgColor: p.textIconBgColor,
        customImagePath: p.customImagePath,
        balanceConfigJson: p.balanceConfigJson,
        category: p.category
      }
      providers.push(providerData)
    }
    return providers
  }

  private async collectAssistants(): Promise<AssistantExportData[]> {
    const allAssistants = await this.dbService.getAllAssistants()
    const assistants: AssistantExportData[] = []
    for (const assistant of allAssistants) {
      assistants.push({
        id: assistant.id,
        name: assistant.name,
        avatarSymbol: assistant.avatarSymbol,
        greetingName: assistant.greetingName,
        color: assistant.color,
        systemPrompt: assistant.systemPrompt,
        defaultProviderId: assistant.defaultProviderId,
        defaultModelId: assistant.defaultModelId,
        defaultModelName: assistant.defaultModelName,
        temperatureEnabled: assistant.temperatureEnabled,
        temperature: assistant.temperature,
        isDefault: assistant.isDefault,
        createdAt: assistant.createdAt,
        updatedAt: assistant.updatedAt,
        sortOrder: assistant.sortOrder
      })
    }
    return assistants
  }

  private async collectPreferences(options: ExportOptions): Promise<PreferenceEntry[]> {
    const entries: PreferenceEntry[] = []
    try {
      const allData = await getPreferencesService().getAll()
      const keys = Array.from(allData.keys())
      const includeSecrets = this.shouldIncludeSecrets(options)
      for (const key of keys) {
        if (RETIRED_PREFERENCE_KEYS.includes(key) ||
          (!includeSecrets && SENSITIVE_PREFERENCE_KEYS.includes(key))) {
          continue
        }
        const value = allData.get(key)
        if (value === undefined) {
          continue
        }
        let entryType: 'string' | 'number' | 'boolean' = 'string'
        if (typeof value === 'number') {
          entryType = 'number'
        } else if (typeof value === 'boolean') {
          entryType = 'boolean'
        }
        const entry: PreferenceEntry = {
          key: key,
          value: value as string | number | boolean,
          type: entryType
        }
        entries.push(entry)
      }
    } catch (error) {
      console.error('ImportExportService', `Failed to collect preferences: ${JSON.stringify(error)}`)
    }
    const skills = entries.find((entry: PreferenceEntry): boolean => entry.key === PreferenceKeys.SKILL_CONFIGS_JSON)
    if (skills) skills.value = await getSkillService().exportCatalog()
    return splitLegacyMaterialLevel(entries)
  }

  private shouldIncludeSecrets(options: ExportOptions): boolean {
    return options.includeApiKeys !== false
  }

  private async collectKnowledgeDocuments(): Promise<KnowledgeDocument[]> {
    if (this.context === null) {
      return []
    }
    try {
      const kbService = KnowledgeDocumentService.getInstance()
      await kbService.initialize(this.context)
      const docs = await kbService.listDocuments()
      const validDocs: KnowledgeDocument[] = []
      for (let i = 0; i < docs.length; i++) {
        const doc = docs[i]
        if (doc.filePath !== '' && this.fileExistsSafe(doc.filePath)) {
          validDocs.push(doc)
        }
      }
      return validDocs
    } catch (error) {
      console.warn('ImportExportService', `Failed to collect knowledge documents: ${JSON.stringify(error)}`)
      return []
    }
  }

  private async collectWorkspaces(
    sessions: ChatSession[],
    options: ExportOptions
  ): Promise<WorkspaceExportEntry[]> {
    if (this.context === null) {
      return []
    }
    try {
      const workspaceService = PythonWorkspaceService.getInstance()
      workspaceService.initialize(this.context)
      let targetSessions: ChatSession[] = sessions
      if (targetSessions.length === 0 && options.includeWorkspaces === true) {
        targetSessions = await this.dbService.getAllSessions(false)
      }
      const entries: WorkspaceExportEntry[] = []
      for (let i = 0; i < targetSessions.length; i++) {
        const sessionId = targetSessions[i].id
        if (sessionId === '') {
          continue
        }
        const files: PythonWorkspaceFileInfo[] = workspaceService.listFiles(sessionId)
        const directories: string[] = workspaceService.listDirectories(sessionId)
        if (files.length === 0 && directories.length === 0) {
          continue
        }
        const fileEntries: WorkspaceFileExportEntry[] = []
        for (let j = 0; j < files.length; j++) {
          fileEntries.push({
            path: files[j].path,
            size: files[j].size,
            modifiedAt: files[j].modifiedAt
          })
        }
        entries.push({
          sessionId: sessionId,
          archiveDir: encodePythonWorkspaceSessionDirectory(sessionId),
          files: fileEntries,
          directories: directories
        })
      }
      return entries
    } catch (error) {
      console.warn('ImportExportService', `Failed to collect workspaces: ${JSON.stringify(error)}`)
      return []
    }
  }

  private generateManifest(
    sessions: ChatSession[],
    messages: Map<string, ChatMessage[]>,
    attachments: Map<string, MessageAttachment[]>,
    providers: ProviderExportData[],
    assistants: AssistantExportData[],
    preferences: PreferenceEntry[],
    knowledgeCount: number,
    workspacesCount: number,
    workspaceFilesCount: number,
    providerIconsCount: number,
    cachedIconsCount: number,
    options: ExportOptions
  ): ManifestData {
    let totalMessages = 0
    let totalAttachments = 0
    const sessionSummaries: SessionSummary[] = []

    for (const session of sessions) {
      const sessionMessages = messages.get(session.id)
      const messageCount = sessionMessages ? sessionMessages.length : 0
      totalMessages += messageCount

      let hasAttachments = false
      if (sessionMessages) {
        for (const msg of sessionMessages) {
          if (attachments.has(msg.id)) {
            hasAttachments = true
            const atts = attachments.get(msg.id)
            if (atts) {
              totalAttachments += atts.length
            }
          }
        }
      }

      const summary: SessionSummary = {
        id: session.id,
        title: session.title,
        messageCount: messageCount,
        hasAttachments: hasAttachments,
        createdAt: session.createdAt,
        updatedAt: session.updatedAt
      }
      sessionSummaries.push(summary)
    }

    const statistics: StatisticsData = {
      sessionsCount: sessions.length,
      messagesCount: totalMessages,
      attachmentsCount: totalAttachments,
      totalSize: 0,
      preferencesCount: preferences.length,
      knowledgeCount: knowledgeCount,
      workspacesCount: workspacesCount,
      workspaceFilesCount: workspaceFilesCount,
      providerIconsCount: providerIconsCount,
      cachedIconsCount: cachedIconsCount
    }

    const syncMetadata: SyncMetadata = {
      lastSyncTime: 0,
      syncVersion: 2,
      deviceId: ''
    }

    const manifest: ManifestData = {
      version: '2.0',
      exportTime: Date.now(),
      appVersion: '2.3.0',
      exportType: (options.sessionIds !== undefined) ? 'partial' : 'full',
      options: options,
      statistics: statistics,
      sessions: sessionSummaries,
      syncMetadata: syncMetadata,
      providersCount: providers.length,
      assistantsCount: assistants.length,
      preferencesCount: preferences.length,
      knowledgeCount: knowledgeCount,
      workspacesCount: workspacesCount,
      workspaceFilesCount: workspaceFilesCount,
      providerIconsCount: providerIconsCount,
      cachedIconsCount: cachedIconsCount
    }

    return manifest
  }

  private async writeExportFiles(
    tempDir: string,
    sessions: ChatSession[],
    messages: Map<string, ChatMessage[]>,
    toolEvents: Map<string, ToolEventData[]>,
    attachments: Map<string, MessageAttachment[]>,
    providers: ProviderExportData[],
    assistants: AssistantExportData[],
    preferences: PreferenceEntry[],
    knowledgeDocs: KnowledgeDocument[],
    workspaces: WorkspaceExportEntry[],
    options: ExportOptions
  ): Promise<WrittenExportAssetCounts> {
    const sessionsData: SessionData[] = []
    for (const s of sessions) {
      const sessionData: SessionData = {
        id: s.id,
        title: s.title,
        modelId: s.modelId,
        providerId: s.providerId,
        assistantId: s.assistantId !== '' ? s.assistantId : DEFAULT_ASSISTANT_ID,
        iconCategory: s.iconCategory,
        conversationGoal: s.conversationGoal,
        reasoningLevel: s.reasoningLevel,
        createdAt: s.createdAt,
        updatedAt: s.updatedAt,
        isFavorite: s.isFavorite,
        isPinned: s.isPinned,
        pinnedAt: s.pinnedAt,
        lastMessagePreview: s.lastMessagePreview,
        messageCount: s.messageCount,
        syncVersion: s.syncVersion,
        lastModified: s.lastModified,
        syncStatus: s.syncStatus,
        deviceId: s.deviceId
      }
      sessionsData.push(sessionData)
    }
    this.writeTextFile(`${tempDir}/sessions.json`, JSON.stringify(sessionsData, null, 2))

    const messagesDir = `${tempDir}/messages`
    try {
      fileIo.mkdirSync(messagesDir)
    } catch (error) {
      throw new Error(`Failed to create messages directory: ${JSON.stringify(error)}`)
    }

    const messageKeys = Array.from(messages.keys())
    const toolEventsDir = `${tempDir}/${TOOL_EVENTS_EXPORT_DIR}`
    let toolEventsDirCreated = false
    for (const sessionId of messageKeys) {
      const msgs = messages.get(sessionId)
      const sessionToolEvents = toolEvents.get(sessionId) ?? []
      const eventsByMessageId = new Map<string, ToolEventData[]>()
      for (let i = 0; i < sessionToolEvents.length; i++) {
        const event = sessionToolEvents[i]
        const list = eventsByMessageId.get(event.messageId)
        if (list !== undefined) {
          list.push(event)
        } else {
          eventsByMessageId.set(event.messageId, [event])
        }
      }
      if (sessionToolEvents.length > 0) {
        if (!toolEventsDirCreated) {
          this.ensureDirectory(toolEventsDir)
          toolEventsDirCreated = true
        }
        this.writeTextFile(`${toolEventsDir}/${sessionId}.json`, JSON.stringify(sessionToolEvents, null, 2))
      }
      if (msgs) {
        const messagesData: MessageData[] = []
        for (const m of msgs) {
          const attachmentIds: string[] = []
          for (const a of m.attachments) {
            attachmentIds.push(a.id)
          }

          // 收集搜索引用数据
          const searchReferencesData: SearchReferenceData[] = []
          for (const ref of m.searchReferences) {
            searchReferencesData.push({
              id: ref.id,
              title: ref.title,
              url: ref.url,
              snippet: ref.snippet,
              timestamp: ref.timestamp
            })
          }

          // 收集工具调用与结果数据（优先使用内存，否则从 tool_events 表回填以兼容旧版导入器）
          const toolCallsData: ToolCallData[] = []
          const toolResultsData: ToolResultData[] = []
          if (m.toolCalls.length > 0) {
            for (const tc of m.toolCalls) {
              toolCallsData.push({
                id: tc.id,
                type: tc.type,
                functionName: tc.functionName,
                arguments: tc.arguments,
                toolId: tc.toolId,
                displayName: tc.displayName,
                sourceType: tc.sourceType,
                sourceLabel: tc.sourceLabel,
                permissionLevel: tc.permissionLevel
              })
            }
            for (const tr of m.toolResults) {
              toolResultsData.push({
                toolCallId: tr.toolCallId,
                content: tr.content,
                isError: tr.isError,
                displayName: tr.displayName,
                sourceLabel: tr.sourceLabel
              })
            }
          } else {
            const msgEvents = eventsByMessageId.get(m.id) ?? []
            for (let i = 0; i < msgEvents.length; i++) {
              const ev = msgEvents[i]
              toolCallsData.push({
                id: ev.toolCallId,
                type: 'function',
                functionName: ev.toolName,
                arguments: ev.toolArguments,
                toolId: ev.toolName,
                displayName: ev.toolDisplayName !== '' ? ev.toolDisplayName : ev.toolName,
                sourceType: ev.sourceType,
                sourceLabel: ev.sourceLabel,
                permissionLevel: ev.permissionLevel
              })
              if (ev.toolResult !== '' || ev.status === 'completed' || ev.status === 'failed') {
                toolResultsData.push({
                  toolCallId: ev.toolCallId,
                  content: ev.toolResult,
                  isError: ev.status === 'failed',
                  displayName: ev.toolDisplayName,
                  sourceLabel: ev.sourceLabel
                })
              }
            }
          }

          const messageData: MessageData = {
            id: m.id,
            parentId: m.parentId !== '' ? m.parentId : undefined,
            role: m.role,
            content: m.content,
            timestamp: m.timestamp,
            modelName: m.modelName,
            modelId: m.modelId,
            reasoningContent: m.reasoningContent,
            responseTimeline: m.responseSegments.map((segment: AssistantResponseSegment): AssistantResponseSegmentJson =>
              segment.toJson()),
            replyAnnotations: m.replyAnnotations.length > 0 ? m.replyAnnotations : undefined,
            contextCompactionState: m.contextCompactionState,
            billingEnabled: m.billingEnabled,
            billingCurrency: m.billingCurrency,
            inputPricePerMillion: m.inputPricePerMillion,
            outputPricePerMillion: m.outputPricePerMillion,
            estimatedInputTokens: m.estimatedInputTokens,
            estimatedOutputTokens: m.estimatedOutputTokens,
            tokenUsageExact: m.tokenUsageTracked ? m.tokenUsageExact : undefined,
            generationDurationMs: m.generationDurationMs >= 0 ? m.generationDurationMs : undefined,
            modelDurationMs: m.modelDurationMs >= 0 ? m.elapsedModelGenerationMs() : undefined,
            ttftDurationMs: m.ttftDurationMs >= 0 ? m.ttftDurationMs : undefined,
            ttftRoundCount: m.ttftDurationMs >= 0 && m.ttftRoundCount > 0 ? m.ttftRoundCount : undefined,
            auxiliaryOutputTokens: m.auxiliaryOutputTokens > 0 ? m.auxiliaryOutputTokens : undefined,
            estimatedCost: m.estimatedCost,
            uncachedInputTokens: m.uncachedInputTokens,
            cacheReadTokens: m.cacheReadTokens,
            cacheWriteTokens: m.cacheWriteTokens,
            searchQuery: m.searchQuery,
            searchEngine: m.searchEngine,
            searchSource: m.searchSource,
            searchReferences: searchReferencesData,
            attachmentIds: attachmentIds,
            toolCalls: toolCallsData,
            toolResults: toolResultsData
          }
          messagesData.push(messageData)
        }
        this.writeTextFile(`${messagesDir}/${sessionId}.json`, JSON.stringify(messagesData, null, 2))
      }
    }

    if (options.includeAttachments && attachments.size > 0) {
      const attachmentsDir = `${tempDir}/attachments`
      try {
        fileIo.mkdirSync(attachmentsDir)
        fileIo.mkdirSync(`${attachmentsDir}/images`)
        fileIo.mkdirSync(`${attachmentsDir}/files`)
      } catch (error) {
        throw new Error(`Failed to create attachments directory: ${JSON.stringify(error)}`)
      }

      const attachmentsMetadata: Record<string, AttachmentMetadata[]> = {}
      const attachmentKeys = Array.from(attachments.keys())
      for (const messageId of attachmentKeys) {
        const atts = attachments.get(messageId)
        if (atts) {
          const metadataList: AttachmentMetadata[] = []
          for (const a of atts) {
            const metadata: AttachmentMetadata = {
              id: a.id,
              type: a.type,
              name: a.name,
              mimeType: a.mimeType,
              size: a.size
            }
            metadataList.push(metadata)
          }
          attachmentsMetadata[messageId] = metadataList
        }
      }
      this.writeTextFile(`${attachmentsDir}/metadata.json`, JSON.stringify(attachmentsMetadata, null, 2))

      for (const messageId of attachmentKeys) {
        const atts = attachments.get(messageId)
        if (atts) {
          for (const att of atts) {
            if (this.attachmentService.fileExists(att.filePath)) {
              const subDir = att.type === AttachmentType.IMAGE ? 'images' : 'files'
              const ext = this.getExtension(att.name)
              const destPath = `${attachmentsDir}/${subDir}/${att.id}${ext}`
              await this.copyFile(att.filePath, destPath)
            }
          }
        }
      }
    }

    // 写入供应商数据及自定义/缓存图标
    let providerIconsCount = 0
    let cachedIconsCount = 0
    if (options.includeProviders && providers.length > 0) {
      providerIconsCount = await this.writeProviderIconFiles(tempDir, providers)
      cachedIconsCount = await this.writeCachedIconFiles(tempDir)
      this.writeTextFile(`${tempDir}/providers.json`, JSON.stringify(providers, null, 2))
    }

    if (assistants.length > 0) {
      await this.writeAssistantAvatarFiles(tempDir, assistants)
      this.writeTextFile(`${tempDir}/assistants.json`, JSON.stringify(assistants, null, 2))
    }

    // 写入偏好设置数据与自定义本地资源（字体、语音样本、Ditto 附件）
    if (options.includePreferences && preferences.length > 0) {
      this.writeTextFile(`${tempDir}/preferences.json`, JSON.stringify(preferences, null, 2))
      await this.writeCustomPreferenceAssets(tempDir)
    }

    // 写入知识库文件与元数据
    let knowledgeCount = 0
    if (options.includeKnowledge !== false && knowledgeDocs.length > 0) {
      knowledgeCount = await this.writeKnowledgeFiles(tempDir, knowledgeDocs)
    }

    // 写入 Python 工作区文件与目录清单
    let workspacesCount = 0
    let workspaceFilesCount = 0
    if (options.includeWorkspaces !== false && workspaces.length > 0) {
      const wsResult = await this.writeWorkspaceFiles(tempDir, workspaces)
      workspacesCount = wsResult.workspacesCount
      workspaceFilesCount = wsResult.workspaceFilesCount
    }

    return {
      knowledgeCount: knowledgeCount,
      workspacesCount: workspacesCount,
      workspaceFilesCount: workspaceFilesCount,
      providerIconsCount: providerIconsCount,
      cachedIconsCount: cachedIconsCount
    }
  }

  // ============ 导入功能 ============

  async previewImport(zipPath: string): Promise<ImportPreview> {
    if (this.context === null) {
      throw new Error('Service not initialized')
    }

    try {
      console.info('ImportExportService', `Starting preview import from: ${zipPath}`)

      const tempDir = `${this.context.cacheDir}/import_preview_${Date.now()}`
      console.info('ImportExportService', `Temp dir: ${tempDir}`)

      // 确保目标目录存在
      try {
        fileIo.mkdirSync(tempDir)
        console.info('ImportExportService', 'Temp directory created')
      } catch (mkdirError) {
        console.error('ImportExportService', `Failed to create temp dir: ${JSON.stringify(mkdirError)}`)
        throw new Error(`Failed to create temp directory: ${mkdirError}`)
      }

      const zlibOptions: zlib.Options = {
        level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION
      }

      console.info('ImportExportService', 'Starting decompression...')
      await zlib.decompressFile(zipPath, tempDir, zlibOptions)
      console.info('ImportExportService', 'Decompression completed')

      console.info('ImportExportService', 'Reading manifest...')
      const manifestText = this.readTextFile(`${tempDir}/manifest.json`)
      console.info('ImportExportService', `Manifest text length: ${manifestText.length}`)

      const manifest = JSON.parse(manifestText) as ManifestData
      console.info('ImportExportService', `Manifest parsed, sessions: ${manifest.sessions.length}`)

      const conflicts = await this.detectConflicts(manifest)
      console.info('ImportExportService', `Conflicts detected: ${conflicts.length}`)

      this.deleteDirectory(tempDir)

      const preview: ImportPreview = {
        sessionsCount: manifest.statistics.sessionsCount,
        messagesCount: manifest.statistics.messagesCount,
        attachmentsCount: manifest.statistics.attachmentsCount,
        providersCount: manifest.providersCount || 0,
        assistantsCount: manifest.assistantsCount || 0,
        preferencesCount: manifest.preferencesCount || 0,
        knowledgeCount: manifest.knowledgeCount || manifest.statistics.knowledgeCount || 0,
        workspacesCount: manifest.workspacesCount || manifest.statistics.workspacesCount || 0,
        workspaceFilesCount: manifest.workspaceFilesCount || manifest.statistics.workspaceFilesCount || 0,
        providerIconsCount: manifest.providerIconsCount || manifest.statistics.providerIconsCount || 0,
        cachedIconsCount: manifest.cachedIconsCount || manifest.statistics.cachedIconsCount || 0,
        conflicts: conflicts,
        manifest: manifest
      }

      return preview
    } catch (error) {
      console.error('ImportExportService', `Preview failed: ${JSON.stringify(error)}`)
      console.error('ImportExportService', `Error details: ${error}`)
      throw new Error(`Preview failed: ${error}`)
    }
  }

  async importData(
    zipPath: string,
    options: ImportOptions,
    onProgress?: (progress: number) => void
  ): Promise<ImportResult> {
    if (this.context === null) {
      throw new Error('Service not initialized')
    }

    try {
      if (onProgress) {
        onProgress(10)
      }

      const tempDir = `${this.context.cacheDir}/import_temp_${Date.now()}`

      // 确保目标目录存在
      fileIo.mkdirSync(tempDir)

      const zlibOptions: zlib.Options = {
        level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION
      }
      await zlib.decompressFile(zipPath, tempDir, zlibOptions)

      if (onProgress) {
        onProgress(25)
      }

      const importData = this.readImportFiles(tempDir)

      if (onProgress) {
        onProgress(35)
      }

      const result = await this.performImport(importData, options, onProgress)

      if (onProgress) {
        onProgress(95)
      }

      this.deleteDirectory(tempDir)

      if (onProgress) {
        onProgress(100)
      }

      return result
    } catch (error) {
      console.error('ImportExportService', `Import failed: ${JSON.stringify(error)}`)
      throw new Error('Import failed')
    }
  }

  private readImportFiles(tempDir: string): ImportFileData {
    const manifestText = this.readTextFile(`${tempDir}/manifest.json`)
    const manifest = JSON.parse(manifestText) as ManifestData

    const sessionsText = this.readTextFile(`${tempDir}/sessions.json`)
    const sessions = JSON.parse(sessionsText) as SessionData[]

    const messages = new Map<string, MessageData[]>()
    const messagesDir = `${tempDir}/messages`
    for (const session of sessions) {
      try {
        const messageText = this.readTextFile(`${messagesDir}/${session.id}.json`)
        const sessionMessages = JSON.parse(messageText) as MessageData[]
        messages.set(session.id, sessionMessages)
      } catch (e) {
        console.warn('ImportExportService', `Failed to read messages for session ${session.id}`)
      }
    }

    const toolEvents = new Map<string, ToolEventData[]>()
    const toolEventsDir = `${tempDir}/${TOOL_EVENTS_EXPORT_DIR}`
    if (this.fileExistsSafe(toolEventsDir)) {
      for (const session of sessions) {
        const eventsPath = `${toolEventsDir}/${session.id}.json`
        if (!this.fileExistsSafe(eventsPath)) {
          continue
        }
        try {
          const eventsText = this.readTextFile(eventsPath)
          const sessionEvents = JSON.parse(eventsText) as ToolEventData[]
          if (Array.isArray(sessionEvents) && sessionEvents.length > 0) {
            toolEvents.set(session.id, sessionEvents)
          }
        } catch (e) {
          console.warn('ImportExportService', `Failed to read tool events for session ${session.id}`)
        }
      }
    }

    let attachmentsMetadata: Record<string, AttachmentMetadata[]> = {}
    try {
      const metadataText = this.readTextFile(`${tempDir}/attachments/metadata.json`)
      attachmentsMetadata = JSON.parse(metadataText) as Record<string, AttachmentMetadata[]>
    } catch (e) {
      console.info('ImportExportService', 'No attachments metadata found')
    }

    // 读取供应商数据
    let providers: ProviderExportData[] = []
    try {
      const providersText = this.readTextFile(`${tempDir}/providers.json`)
      providers = JSON.parse(providersText) as ProviderExportData[]
    } catch (e) {
      console.info('ImportExportService', 'No providers data found')
    }

    let assistants: AssistantExportData[] = []
    try {
      const assistantsText = this.readTextFile(`${tempDir}/assistants.json`)
      assistants = JSON.parse(assistantsText) as AssistantExportData[]
    } catch (e) {
      console.info('ImportExportService', 'No assistants data found')
    }

    // 读取偏好设置数据
    let preferences: PreferenceEntry[] = []
    try {
      const preferencesText = this.readTextFile(`${tempDir}/preferences.json`)
      preferences = JSON.parse(preferencesText) as PreferenceEntry[]
    } catch (e) {
      console.info('ImportExportService', 'No preferences data found')
    }

    // 读取知识库文档清单
    let knowledgeDocuments: KnowledgeDocumentExportData[] = []
    try {
      const kbText = this.readTextFile(`${tempDir}/${KNOWLEDGE_EXPORT_DIR}/documents.json`)
      knowledgeDocuments = JSON.parse(kbText) as KnowledgeDocumentExportData[]
    } catch (e) {
      console.info('ImportExportService', 'No knowledge documents data found')
    }

    // 读取 Python 工作区清单
    let workspaces: WorkspaceExportEntry[] = []
    try {
      const wsText = this.readTextFile(`${tempDir}/${WORKSPACES_EXPORT_DIR}/manifest.json`)
      workspaces = JSON.parse(wsText) as WorkspaceExportEntry[]
    } catch (e) {
      console.info('ImportExportService', 'No workspaces data found')
    }

    const importData: ImportFileData = {
      manifest: manifest,
      sessions: sessions,
      messages: messages,
      toolEvents: toolEvents,
      attachmentsMetadata: attachmentsMetadata,
      providers: providers,
      assistants: assistants,
      preferences: preferences,
      knowledgeDocuments: knowledgeDocuments,
      workspaces: workspaces,
      tempDir: tempDir
    }

    return importData
  }

  private async performImport(
    importData: ImportFileData,
    options: ImportOptions,
    onProgress?: (progress: number) => void
  ): Promise<ImportResult> {
    let imported = 0
    let skipped = 0
    let overwritten = 0

    const sessions = importData.sessions
    const messages = importData.messages
    const attachmentsMetadata = importData.attachmentsMetadata
    const tempDir = importData.tempDir
    const sessionIdMap = new Map<string, string>()
    const skippedSessionIds = new Set<string>()
    const overwrittenSessionIds = new Set<string>()

    if (importData.assistants.length > 0) {
      await this.importAssistants(importData.assistants, tempDir)
    }

    for (const sessionData of sessions) {
      const existingSession = await this.dbService.getSession(sessionData.id)

      let finalSessionId = sessionData.id
      let finalTitle = sessionData.title

      if (existingSession !== null) {
        if (options.conflictStrategy === 'skip') {
          skipped++
          skippedSessionIds.add(sessionData.id)
          continue
        } else if (options.conflictStrategy === 'rename' || options.conflictStrategy === 'ask') {
          finalSessionId = `${sessionData.id}_imported_${Date.now()}_${Math.random().toString(36).substring(2, 6)}`
          finalTitle = `${sessionData.title} (导入)`
        } else if (options.conflictStrategy === 'overwrite') {
          const deleted = await this.dbService.deleteSession(existingSession.id)
          if (!deleted) {
            throw new Error(`覆盖导入前删除会话失败: ${existingSession.id}`)
          }
          overwrittenSessionIds.add(sessionData.id)
          overwritten++
        }
      }

      sessionIdMap.set(sessionData.id, finalSessionId)

      const assistantId = sessionData.assistantId !== undefined && sessionData.assistantId !== '' ?
        sessionData.assistantId : DEFAULT_ASSISTANT_ID
      const existingAssistant = await this.dbService.getAssistant(assistantId)
      const effectiveAssistantId = existingAssistant !== null ? assistantId : DEFAULT_ASSISTANT_ID
      const session = new ChatSession(
        finalSessionId,
        finalTitle,
        sessionData.modelId,
        sessionData.providerId,
        effectiveAssistantId
      )
      session.createdAt = sessionData.createdAt
      session.updatedAt = sessionData.updatedAt
      session.isFavorite = sessionData.isFavorite || false
      session.isPinned = sessionData.isPinned === true
      session.pinnedAt = typeof sessionData.pinnedAt === 'number' ? sessionData.pinnedAt : 0
      session.lastMessagePreview = sessionData.lastMessagePreview || ''
      session.messageCount = sessionData.messageCount || 0
      session.iconCategory = typeof sessionData.iconCategory === 'string' ? sessionData.iconCategory : ''
      session.conversationGoal = sessionData.conversationGoal || ''
      session.reasoningLevel = typeof sessionData.reasoningLevel === 'string' ? sessionData.reasoningLevel : ''
      session.syncVersion = sessionData.syncVersion
      session.lastModified = sessionData.lastModified
      session.syncStatus = sessionData.syncStatus as 'synced' | 'pending' | 'conflict'
      session.deviceId = sessionData.deviceId
      await this.dbService.createSession(session)

      const isRenamedSession = finalSessionId !== sessionData.id
      const messageIdMap = new Map<string, string>()
      const sessionMessages = messages.get(sessionData.id)
      if (sessionMessages) {
        for (const msgData of sessionMessages) {
          const finalMessageId = isRenamedSession ? `${msgData.id}_${finalSessionId}` : msgData.id
          messageIdMap.set(msgData.id, finalMessageId)
        }
        for (const msgData of sessionMessages) {
          const finalMessageId = messageIdMap.get(msgData.id) ?? msgData.id
          const message = new ChatMessage(
            finalMessageId,
            msgData.role as MessageRole,
            msgData.content,
            msgData.modelName,
            msgData.modelId || ''
          )
          if (typeof msgData.parentId === 'string' && msgData.parentId !== '') {
            message.parentId = messageIdMap.get(msgData.parentId) ?? msgData.parentId
          }
          message.timestamp = msgData.timestamp
          message.replyAnnotations = normalizeReplyAnnotations(msgData.replyAnnotations)
          message.reasoningContent = msgData.reasoningContent || ''
          if (msgData.responseTimeline && msgData.responseTimeline.length > 0) {
            for (const segmentData of msgData.responseTimeline) {
              message.responseSegments.push(AssistantResponseSegment.fromJson(segmentData))
            }
          }
          if (msgData.contextCompactionState === 'completed') {
            message.contextCompactionState = ContextCompactionUiState.COMPLETED
          }
          message.billingEnabled = msgData.billingEnabled || false
          message.billingCurrency = msgData.billingCurrency || ''
          message.inputPricePerMillion = msgData.inputPricePerMillion || 0
          message.outputPricePerMillion = msgData.outputPricePerMillion || 0
          message.estimatedInputTokens = msgData.estimatedInputTokens || 0
          message.estimatedOutputTokens = msgData.estimatedOutputTokens || 0
          message.tokenUsageTracked = typeof msgData.tokenUsageExact === 'boolean'
          message.tokenUsageExact = msgData.tokenUsageExact === true
          if (typeof msgData.generationDurationMs === 'number' && Number.isFinite(msgData.generationDurationMs) &&
            msgData.generationDurationMs >= 0) {
            message.generationDurationMs = Math.floor(msgData.generationDurationMs)
          }
          if (typeof msgData.modelDurationMs === 'number' && Number.isFinite(msgData.modelDurationMs) &&
            msgData.modelDurationMs >= 0) {
            message.modelDurationMs = Math.floor(msgData.modelDurationMs)
          }
          if (typeof msgData.ttftDurationMs === 'number' && Number.isFinite(msgData.ttftDurationMs) &&
            msgData.ttftDurationMs >= 0) {
            message.ttftDurationMs = Math.floor(msgData.ttftDurationMs)
            message.ttftRoundCount =
              typeof msgData.ttftRoundCount === 'number' && Number.isFinite(msgData.ttftRoundCount) &&
              msgData.ttftRoundCount > 0 ? Math.floor(msgData.ttftRoundCount) : 1
          }
          if (typeof msgData.auxiliaryOutputTokens === 'number' && Number.isFinite(msgData.auxiliaryOutputTokens)) {
            message.auxiliaryOutputTokens = Math.max(0, Math.min(message.estimatedOutputTokens,
              Math.floor(msgData.auxiliaryOutputTokens)))
          }
          message.estimatedCost = msgData.estimatedCost || 0
          message.uncachedInputTokens = msgData.uncachedInputTokens || 0
          message.cacheReadTokens = msgData.cacheReadTokens || 0
          message.cacheWriteTokens = msgData.cacheWriteTokens || 0
          message.searchQuery = msgData.searchQuery || ''
          message.searchEngine = msgData.searchEngine || ''
          message.searchSource = msgData.searchSource || ''

          // 恢复搜索引用
          if (msgData.searchReferences && msgData.searchReferences.length > 0) {
            for (const refData of msgData.searchReferences) {
              const ref = new SearchReference(
                refData.id,
                refData.title,
                refData.url,
                refData.snippet
              )
              ref.timestamp = refData.timestamp
              message.searchReferences.push(ref)
            }
          }

          // 恢复工具调用
          if (msgData.toolCalls && msgData.toolCalls.length > 0) {
            for (const tcData of msgData.toolCalls) {
              const toolCall = new ToolCall(
                tcData.id,
                tcData.functionName,
                tcData.arguments,
                tcData.toolId || tcData.functionName,
                tcData.displayName || tcData.functionName,
                tcData.sourceType || '',
                tcData.sourceLabel || '',
                tcData.permissionLevel || ''
              )
              toolCall.type = tcData.type
              message.toolCalls.push(toolCall)
            }
          }

          // 恢复工具结果
          if (msgData.toolResults && msgData.toolResults.length > 0) {
            for (const trData of msgData.toolResults) {
              const toolResult = new ToolResult(
                trData.toolCallId,
                trData.content,
                trData.isError === true,
                trData.displayName || '',
                trData.sourceLabel || ''
              )
              message.toolResults.push(toolResult)
            }
          }

          if (msgData.attachmentIds && msgData.attachmentIds.length > 0) {
            const attachments = attachmentsMetadata[msgData.id]
            if (attachments) {
              for (const attData of attachments) {
                const subDir = attData.type === 'image' ? 'images' : 'files'
                const ext = this.getExtension(attData.name)
                const srcPath = `${tempDir}/attachments/${subDir}/${attData.id}${ext}`

                let sourceExists = false
                try {
                  sourceExists = fileIo.accessSync(srcPath)
                } catch (error) {
                  console.warn('ImportExportService', `Attachment file access failed: ${JSON.stringify(error)}`)
                  sourceExists = false
                }

                if (sourceExists) {
                  const attachment = new MessageAttachment(
                    attData.id,
                    attData.type === 'image' ? AttachmentType.IMAGE : AttachmentType.FILE,
                    attData.name,
                    '',
                    attData.mimeType,
                    attData.size
                  )

                  const savedPath = await this.attachmentService.importExistingAttachment(srcPath, attachment)
                  attachment.filePath = savedPath

                  message.attachments.push(attachment)
                }
              }
            }
          }

          await this.dbService.addMessage(finalSessionId, message, false)
        }
      }

      // 恢复工具调用事件到 tool_events 表（用于使用统计、消息工具卡片与会话引用）
      const exportedSessionToolEvents = importData.toolEvents.get(sessionData.id)
      if (exportedSessionToolEvents !== undefined && exportedSessionToolEvents.length > 0) {
        for (let i = 0; i < exportedSessionToolEvents.length; i++) {
          const ev = exportedSessionToolEvents[i]
          const mappedMessageId = ev.messageId !== '' ? (messageIdMap.get(ev.messageId) ?? ev.messageId) : ''
          const eventId = isRenamedSession
            ? `${ev.id !== '' ? ev.id : ev.toolCallId}_${finalSessionId}`
            : (ev.id !== '' ? ev.id : `${ev.toolCallId}_${ev.createdAt || Date.now()}_${i}`)
          await this.dbService.restoreToolEvent({
            id: eventId,
            sessionId: finalSessionId,
            messageId: mappedMessageId,
            toolCallId: ev.toolCallId || '',
            toolName: ev.toolName || '',
            toolDisplayName: ev.toolDisplayName || '',
            sourceLabel: ev.sourceLabel || '',
            sourceType: ev.sourceType || '',
            permissionLevel: ev.permissionLevel || 'read',
            toolArguments: ev.toolArguments || '',
            toolResult: ev.toolResult || '',
            status: ev.status || 'completed',
            createdAt: ev.createdAt > 0 ? ev.createdAt : sessionData.updatedAt,
            completedAt: ev.completedAt >= 0 ? ev.completedAt : (ev.createdAt > 0 ? ev.createdAt : sessionData.updatedAt)
          })
        }
      } else if (sessionMessages) {
        // 兼容旧版备份：若无 tool_events 文件但消息内携带 toolCalls，则重建 tool_events 记录
        for (const msgData of sessionMessages) {
          if (!msgData.toolCalls || msgData.toolCalls.length === 0) {
            continue
          }
          const mappedMessageId = messageIdMap.get(msgData.id) ?? msgData.id
          const resultByCallId = new Map<string, ToolResultData>()
          if (msgData.toolResults) {
            for (let r = 0; r < msgData.toolResults.length; r++) {
              resultByCallId.set(msgData.toolResults[r].toolCallId, msgData.toolResults[r])
            }
          }
          for (let t = 0; t < msgData.toolCalls.length; t++) {
            const tc = msgData.toolCalls[t]
            const tr = resultByCallId.get(tc.id)
            const ts = msgData.timestamp > 0 ? msgData.timestamp : sessionData.updatedAt
            const callId = tc.id !== '' ? tc.id : `${mappedMessageId}_tc_${t}`
            await this.dbService.restoreToolEvent({
              id: `${callId}_${ts}_${t}`,
              sessionId: finalSessionId,
              messageId: mappedMessageId,
              toolCallId: callId,
              toolName: tc.toolId || tc.functionName || '',
              toolDisplayName: tc.displayName || tc.functionName || '',
              sourceLabel: tc.sourceLabel || tr?.sourceLabel || '',
              sourceType: tc.sourceType || '',
              permissionLevel: tc.permissionLevel || 'read',
              toolArguments: tc.arguments || '',
              toolResult: tr ? tr.content : '',
              status: tr ? (tr.isError === true ? 'failed' : 'completed') : 'completed',
              createdAt: ts,
              completedAt: ts
            })
          }
        }
      }

      await this.dbService.refreshSessionSummaryForSession(finalSessionId)

      // 恢复会话的原始时间戳（addMessage 会将 updated_at 覆盖为 Date.now()）
      await this.dbService.updateSessionTimestamps(finalSessionId, sessionData.createdAt, sessionData.updatedAt)

      if (existingSession === null) {
        imported++
      }
    }

    if (onProgress) {
      onProgress(55)
    }

    // 导入供应商数据与自定义/缓存图标
    let providerIconsRestored = 0
    if (options.importProviders && importData.providers.length > 0) {
      const sortedProviders = this.sortImportedProviders(importData.providers)
      for (const providerData of sortedProviders) {
        const restoredIcon = await this.resolveImportedProviderCustomImagePath(providerData, tempDir)
        if (restoredIcon !== '') {
          providerData.customImagePath = restoredIcon
          providerIconsRestored++
        }
        await this.importProvider(providerData)
      }
      await this.restoreProviderOrder(sortedProviders)
      await this.restoreCachedIconFiles(tempDir)
    }

    if (onProgress) {
      onProgress(65)
    }

    // 导入 Python 工作区文件
    let workspacesRestored = 0
    if (options.importWorkspaces !== false && importData.workspaces.length > 0) {
      workspacesRestored = await this.importWorkspaces(
        importData.workspaces,
        tempDir,
        sessionIdMap,
        skippedSessionIds,
        overwrittenSessionIds
      )
    }

    if (onProgress) {
      onProgress(75)
    }

    // 导入偏好设置及本地扩展资源（字体、语音样本、Ditto 本地附件）
    let preferencesRestored = 0
    if (options.importPreferences && importData.preferences.length > 0) {
      await this.restoreCustomPreferenceAssets(tempDir)
      preferencesRestored = await this.importPreferences(importData.preferences)
      await this.refreshAfterImport()
    }

    if (onProgress) {
      onProgress(82)
    }

    // 导入知识库文档并自动重建检索索引
    let knowledgeImported = 0
    let knowledgeSkipped = 0
    if (options.importKnowledge !== false && importData.knowledgeDocuments.length > 0) {
      const kbSummary = await this.importKnowledgeDocuments(importData.knowledgeDocuments, tempDir)
      knowledgeImported = kbSummary.imported
      knowledgeSkipped = kbSummary.skipped
    }

    setAppUiStateValue(AppStorageKeys.SESSION_LIST_REFRESH_AT, Date.now())

    const result: ImportResult = {
      imported: imported,
      skipped: skipped,
      overwritten: overwritten,
      preferencesRestored: preferencesRestored,
      knowledgeImported: knowledgeImported,
      knowledgeSkipped: knowledgeSkipped,
      workspacesRestored: workspacesRestored,
      providerIconsRestored: providerIconsRestored
    }

    return result
  }

  private async importAssistants(assistants: AssistantExportData[], tempDir: string): Promise<void> {
    for (const assistantData of assistants) {
      const assistant = new Assistant(
        assistantData.id !== '' ? assistantData.id : DEFAULT_ASSISTANT_ID,
        assistantData.name
      )
      assistant.avatarSymbol = await this.resolveImportedAssistantAvatarSymbol(assistantData, tempDir)
      assistant.greetingName = typeof assistantData.greetingName === 'string' ? assistantData.greetingName.trim() : ''
      assistant.color = assistantData.color !== '' ? assistantData.color : DEFAULT_PRIMARY_COLOR
      assistant.systemPrompt = assistantData.systemPrompt || ''
      assistant.defaultProviderId = assistantData.defaultProviderId || ''
      assistant.defaultModelId = assistantData.defaultModelId || ''
      assistant.defaultModelName = assistantData.defaultModelName || ''
      assistant.temperatureEnabled = assistantData.temperatureEnabled === true
      assistant.temperature = assistantData.temperature !== undefined ? assistantData.temperature : 0.7
      assistant.isDefault = assistant.id === DEFAULT_ASSISTANT_ID || assistantData.isDefault === true
      assistant.createdAt = assistantData.createdAt
      assistant.updatedAt = assistantData.updatedAt
      assistant.sortOrder = assistant.isDefault ? 0 : assistantData.sortOrder
      await this.dbService.saveAssistant(assistant)
    }
  }

  private async importProvider(providerData: ProviderExportData): Promise<void> {
    // 解析 modelsJson 为 ModelInfo 数组
    let models: ModelInfo[] = []
    try {
      const modelsArray = JSON.parse(providerData.modelsJson) as ModelInfoExtendedJson[]
      for (const m of modelsArray) {
        models.push(ModelInfo.fromExtendedJson(m))
      }
    } catch (e) {
      console.warn('ImportExportService', `Failed to parse models for provider ${providerData.id}`)
    }

    // 解析 apiStyle 枚举
    let apiStyle = ApiStyle.OPENAI
    if (providerData.apiStyle === 'anthropic') {
      apiStyle = ApiStyle.ANTHROPIC
    } else if (providerData.apiStyle === 'google') {
      apiStyle = ApiStyle.GOOGLE
    }

    // 解析 iconType 枚举
    let iconType = ProviderIconType.SVG
    if (providerData.iconType === 'text') {
      iconType = ProviderIconType.TEXT
    } else if (providerData.iconType === 'image') {
      iconType = ProviderIconType.IMAGE
    }

    // 创建 ModelProvider 对象
    const provider = new ModelProvider(
      providerData.id,
      providerData.name,
      providerData.type as ProviderType,
      providerData.iconSymbol,
      $r('app.color.primary'),
      providerData.baseUrl,
      apiStyle
    )
    provider.apiKey = providerData.apiKey
    provider.requiresApiKey = providerData.requiresApiKey !== undefined ? providerData.requiresApiKey :
      (provider.type !== ProviderType.OLLAMA && provider.type !== ProviderType.LMSTUDIO)
    provider.isConnected = providerData.isEnabled
    provider.isPreset = providerData.isPreset
    provider.iconPath = providerData.iconPath
    provider.apiPath = providerData.apiPath
    provider.openaiTransport = providerData.openaiTransport === OpenAITransport.RESPONSES
      ? OpenAITransport.RESPONSES
      : OpenAITransport.CHAT_COMPLETIONS
    provider.customHeadersJson = providerData.customHeadersJson !== undefined ? providerData.customHeadersJson : ''
    provider.iconType = iconType
    provider.textIcon = providerData.textIcon
    provider.textIconBgColor = providerData.textIconBgColor
    provider.customImagePath = providerData.customImagePath
    provider.balanceConfigJson = providerData.balanceConfigJson !== undefined ? providerData.balanceConfigJson : ''
    provider.category = provider.isPreset
      ? getPresetProviderCategory(provider.id)
      : normalizeProviderCategory(providerData.category)
    provider.models = models

    // 保存到数据库
    await this.dbService.saveProvider(provider)
  }

  private sortImportedProviders(providers: ProviderExportData[]): ProviderExportData[] {
    const sortedProviders = [...providers]
    sortedProviders.sort((a: ProviderExportData, b: ProviderExportData) => {
      const leftOrder = a.sortOrder !== undefined ? a.sortOrder : Number.MAX_SAFE_INTEGER
      const rightOrder = b.sortOrder !== undefined ? b.sortOrder : Number.MAX_SAFE_INTEGER
      if (leftOrder !== rightOrder) {
        return leftOrder - rightOrder
      }
      return a.name.localeCompare(b.name)
    })
    return sortedProviders
  }

  private async restoreProviderOrder(importedProviders: ProviderExportData[]): Promise<void> {
    const localProviders = await this.dbService.getAllProviders()
    const importedProviderIds: string[] = []
    const localProviderIds: string[] = []

    for (let i = 0; i < importedProviders.length; i++) {
      importedProviderIds.push(importedProviders[i].id)
    }
    for (let i = 0; i < localProviders.length; i++) {
      localProviderIds.push(localProviders[i].id)
    }

    const orderedProviderIds = buildProviderImportOrder(importedProviderIds, localProviderIds)
    if (orderedProviderIds.length <= 0) {
      return
    }
    await this.dbService.updateProvidersOrder(orderedProviderIds)
    await getProviderViewModel().loadAllProviders()
  }

  private async importPreferences(entries: PreferenceEntry[]): Promise<number> {
    let restored = 0
    const preferencesService = getPreferencesService()
    const preferences = splitLegacyMaterialLevel(entries)
    for (const entry of preferences) {
      if (RETIRED_PREFERENCE_KEYS.includes(entry.key)) {
        continue
      }
      if (entry.key === PreferenceKeys.SKILL_CONFIGS_JSON && entry.type === 'string') {
        await getSkillService().restoreCatalog(entry.value as string)
        restored++
        continue
      }
      try {
        if (entry.type === 'string') {
          await preferencesService.setString(entry.key, entry.value as string)
        } else if (entry.type === 'number') {
          await preferencesService.setNumber(entry.key, entry.value as number)
        } else if (entry.type === 'boolean') {
          await preferencesService.setBoolean(entry.key, entry.value as boolean)
        }
        restored++
      } catch (error) {
        console.warn('ImportExportService', `Failed to restore preference ${entry.key}: ${JSON.stringify(error)}`)
      }
    }
    console.info('ImportExportService', `Preferences restored: ${restored}/${preferences.length}`)
    return restored
  }

  private async refreshAfterImport(): Promise<void> {
    try {
      // 刷新主题服务缓存
      await getThemeService().reloadTheme()
    } catch (error) {
      console.warn('ImportExportService', `Failed to reload theme: ${JSON.stringify(error)}`)
    }
    try {
      // 刷新设置管理器缓存
      await getSettingsManager().reload()
    } catch (error) {
      console.warn('ImportExportService', `Failed to reload settings: ${JSON.stringify(error)}`)
    }
    try {
      // 刷新应用状态管理器缓存
      await getAppStateManager().loadState()
    } catch (error) {
      console.warn('ImportExportService', `Failed to reload app state: ${JSON.stringify(error)}`)
    }
  }

  private isLocalFileAvatar(value: string): boolean {
    return value.trim().toLowerCase().startsWith('file://')
  }

  private getPathFromFileUri(value: string): string {
    let trimmed = value.trim()
    const fragmentIndex = trimmed.indexOf('#')
    if (fragmentIndex >= 0) {
      trimmed = trimmed.substring(0, fragmentIndex)
    }
    const queryIndex = trimmed.indexOf('?')
    if (queryIndex >= 0) {
      trimmed = trimmed.substring(0, queryIndex)
    }
    if (!trimmed.toLowerCase().startsWith('file://')) {
      return trimmed
    }
    try {
      return new fileUri.FileUri(trimmed).path
    } catch (error) {
      console.warn('ImportExportService', `Failed to resolve file uri path: ${JSON.stringify(error)}`)
      return trimmed.substring(7)
    }
  }

  private sanitizeFileName(value: string): string {
    const safeName = value.trim().replace(/[^0-9A-Za-z._-]/g, '_').replace(/\.\./g, '_')
    if (safeName === '' || safeName === '.' || safeName === '..') {
      return 'avatar'
    }
    return safeName
  }

  private buildExportedAssistantAvatarFileName(assistant: AssistantExportData): string {
    const sourcePath = this.getPathFromFileUri(assistant.avatarSymbol)
    const ext = this.getExtension(sourcePath.split('?')[0])
    const baseName = this.sanitizeFileName(assistant.id !== '' ? assistant.id : DEFAULT_ASSISTANT_ID)
    return `${baseName}${ext !== '' ? ext : '.jpg'}`
  }

  private ensureDirectory(dirPath: string): void {
    try {
      fileIo.mkdirSync(dirPath, true)
    } catch (error) {
      console.warn('ImportExportService', `Directory may already exist: ${JSON.stringify(error)}`)
    }
  }

  private async writeAssistantAvatarFiles(tempDir: string, assistants: AssistantExportData[]): Promise<void> {
    let avatarDirReady = false
    const avatarDir = `${tempDir}/${ASSISTANT_AVATAR_EXPORT_DIR}`
    for (const assistant of assistants) {
      if (!this.isLocalFileAvatar(assistant.avatarSymbol)) {
        continue
      }
      const sourcePath = this.getPathFromFileUri(assistant.avatarSymbol)
      let sourceExists = false
      try {
        sourceExists = fileIo.accessSync(sourcePath)
      } catch (error) {
        console.warn('ImportExportService', `Assistant avatar access failed: ${JSON.stringify(error)}`)
        sourceExists = false
      }
      if (!sourceExists) {
        continue
      }
      if (!avatarDirReady) {
        this.ensureDirectory(avatarDir)
        avatarDirReady = true
      }
      const fileName = this.buildExportedAssistantAvatarFileName(assistant)
      try {
        await fileIo.copyFile(sourcePath, `${avatarDir}/${fileName}`)
        assistant.avatarFileName = fileName
      } catch (error) {
        console.warn('ImportExportService', `Failed to export assistant avatar: ${JSON.stringify(error)}`)
      }
    }
  }

  private async resolveImportedAssistantAvatarSymbol(assistantData: AssistantExportData, tempDir: string): Promise<string> {
    const fallbackAvatar = assistantData.avatarSymbol !== undefined && assistantData.avatarSymbol !== '' ?
      assistantData.avatarSymbol : 'AI'
    const avatarFileName = assistantData.avatarFileName !== undefined ? this.sanitizeFileName(assistantData.avatarFileName) : ''
    if (avatarFileName === '' || this.context === null) {
      return fallbackAvatar
    }

    const sourcePath = `${tempDir}/${ASSISTANT_AVATAR_EXPORT_DIR}/${avatarFileName}`
    let sourceExists = false
    try {
      sourceExists = fileIo.accessSync(sourcePath)
    } catch (error) {
      console.warn('ImportExportService', `Imported assistant avatar access failed: ${JSON.stringify(error)}`)
      sourceExists = false
    }
    if (!sourceExists) {
      return fallbackAvatar
    }

    const avatarDir = `${this.context.filesDir}/${ASSISTANT_AVATAR_EXPORT_DIR}`
    this.ensureDirectory(avatarDir)
    const ext = this.getExtension(avatarFileName)
    const assistantId = this.sanitizeFileName(assistantData.id !== '' ? assistantData.id : DEFAULT_ASSISTANT_ID)
    const targetPath =
      `${avatarDir}/avatar_${assistantId}_${Date.now()}_${Math.random().toString(36).substring(2, 8)}${ext !== '' ? ext : '.jpg'}`
    try {
      await fileIo.copyFile(sourcePath, targetPath)
      return fileUri.getUriFromPath(targetPath)
    } catch (error) {
      console.warn('ImportExportService', `Failed to import assistant avatar: ${JSON.stringify(error)}`)
      return fallbackAvatar
    }
  }

  private isLocalFilePathOrUri(value: string): boolean {
    const trimmed = value.trim()
    if (trimmed === '') {
      return false
    }
    const lower = trimmed.toLowerCase()
    return lower.startsWith('file://') || trimmed.startsWith('/')
  }

  private fileExistsSafe(filePath: string): boolean {
    if (filePath === '') {
      return false
    }
    try {
      return fileIo.accessSync(filePath)
    } catch (_error) {
      return false
    }
  }

  private async writeProviderIconFiles(tempDir: string, providers: ProviderExportData[]): Promise<number> {
    let iconDirReady = false
    let exportedCount = 0
    const iconDir = `${tempDir}/${PROVIDER_ICON_EXPORT_DIR}`
    for (let i = 0; i < providers.length; i++) {
      const provider = providers[i]
      if (!this.isLocalFilePathOrUri(provider.customImagePath)) {
        continue
      }
      const sourcePath = this.getPathFromFileUri(provider.customImagePath)
      if (!this.fileExistsSafe(sourcePath)) {
        continue
      }
      if (!iconDirReady) {
        this.ensureDirectory(iconDir)
        iconDirReady = true
      }
      const ext = this.getExtension(sourcePath.split('?')[0])
      const baseName = this.sanitizeFileName(provider.id !== '' ? provider.id : `provider_${i}`)
      const fileName = `${baseName}${ext !== '' ? ext : '.png'}`
      try {
        await fileIo.copyFile(sourcePath, `${iconDir}/${fileName}`)
        provider.customImageFileName = fileName
        exportedCount++
      } catch (error) {
        console.warn('ImportExportService', `Failed to export provider icon ${provider.id}: ${JSON.stringify(error)}`)
      }
    }
    return exportedCount
  }

  private async resolveImportedProviderCustomImagePath(
    providerData: ProviderExportData,
    tempDir: string
  ): Promise<string> {
    const rawFileName = providerData.customImageFileName !== undefined
      ? this.sanitizeFileName(providerData.customImageFileName)
      : ''
    if (rawFileName === '' || this.context === null) {
      return ''
    }
    const sourcePath = `${tempDir}/${PROVIDER_ICON_EXPORT_DIR}/${rawFileName}`
    if (!this.fileExistsSafe(sourcePath)) {
      return ''
    }
    const targetDir = `${this.context.filesDir}/${PROVIDER_ICON_EXPORT_DIR}`
    this.ensureDirectory(targetDir)
    const ext = this.getExtension(rawFileName)
    const safeId = this.sanitizeFileName(providerData.id !== '' ? providerData.id : 'provider')
    const targetPath =
      `${targetDir}/icon_${safeId}_${Date.now()}_${Math.random().toString(36).substring(2, 6)}${ext !== '' ? ext : '.png'}`
    try {
      await fileIo.copyFile(sourcePath, targetPath)
      return fileUri.getUriFromPath(targetPath)
    } catch (error) {
      console.warn('ImportExportService', `Failed to import provider icon ${providerData.id}: ${JSON.stringify(error)}`)
      return ''
    }
  }

  private async writeCachedIconFiles(tempDir: string): Promise<number> {
    if (this.context === null) {
      return 0
    }
    const sourceDir = `${this.context.filesDir}/${ICON_CACHE_EXPORT_DIR}`
    if (!this.fileExistsSafe(sourceDir)) {
      return 0
    }
    let count = 0
    const destDir = `${tempDir}/${ICON_CACHE_EXPORT_DIR}`
    let dirCreated = false
    try {
      const entries = fileIo.listFileSync(sourceDir)
      for (let i = 0; i < entries.length; i++) {
        const entry = entries[i]
        if (!entry.endsWith('.png') && !entry.endsWith('.svg')) {
          continue
        }
        const srcPath = `${sourceDir}/${entry}`
        try {
          if (!fileIo.statSync(srcPath).isFile()) {
            continue
          }
          if (!dirCreated) {
            this.ensureDirectory(destDir)
            dirCreated = true
          }
          await fileIo.copyFile(srcPath, `${destDir}/${entry}`)
          count++
        } catch (_entryErr) {
        }
      }
    } catch (error) {
      console.warn('ImportExportService', `Failed to export icon cache: ${JSON.stringify(error)}`)
    }
    return count
  }

  private async restoreCachedIconFiles(tempDir: string): Promise<number> {
    if (this.context === null) {
      return 0
    }
    const sourceDir = `${tempDir}/${ICON_CACHE_EXPORT_DIR}`
    if (!this.fileExistsSafe(sourceDir)) {
      return 0
    }
    const targetDir = `${this.context.filesDir}/${ICON_CACHE_EXPORT_DIR}`
    this.ensureDirectory(targetDir)
    let count = 0
    try {
      const entries = fileIo.listFileSync(sourceDir)
      for (let i = 0; i < entries.length; i++) {
        const entry = this.sanitizeFileName(entries[i])
        if (!entry.endsWith('.png') && !entry.endsWith('.svg')) {
          continue
        }
        const srcPath = `${sourceDir}/${entries[i]}`
        const destPath = `${targetDir}/${entry}`
        if (this.fileExistsSafe(destPath)) {
          continue
        }
        try {
          if (!fileIo.statSync(srcPath).isFile()) {
            continue
          }
          await fileIo.copyFile(srcPath, destPath)
          count++
        } catch (_entryErr) {
        }
      }
      if (count > 0) {
        await IconDownloadCache.getInstance().initialize(this.context)
        IconDownloadCache.getInstance().reloadIndex()
      }
    } catch (error) {
      console.warn('ImportExportService', `Failed to restore icon cache: ${JSON.stringify(error)}`)
    }
    return count
  }

  private async writeKnowledgeFiles(
    tempDir: string,
    knowledgeDocs: KnowledgeDocument[]
  ): Promise<number> {
    if (knowledgeDocs.length === 0) {
      return 0
    }
    const filesDir = `${tempDir}/${KNOWLEDGE_EXPORT_FILES_DIR}`
    this.ensureDirectory(filesDir)
    const exportedDocs: KnowledgeDocumentExportData[] = []
    for (let i = 0; i < knowledgeDocs.length; i++) {
      const doc = knowledgeDocs[i]
      if (!this.fileExistsSafe(doc.filePath)) {
        continue
      }
      const ext = this.getExtension(doc.originalName !== '' ? doc.originalName : doc.filePath)
      const safeId = this.sanitizeFileName(doc.id !== '' ? doc.id : `kb_${i}`)
      const fileName = `${safeId}${ext}`
      try {
        await fileIo.copyFile(doc.filePath, `${filesDir}/${fileName}`)
        exportedDocs.push({
          id: doc.id,
          title: doc.title,
          originalName: doc.originalName,
          fileName: fileName,
          mimeType: doc.mimeType,
          size: doc.size,
          contentHash: doc.contentHash,
          createdAt: doc.createdAt,
          updatedAt: doc.updatedAt
        })
      } catch (error) {
        console.warn('ImportExportService', `Failed to export knowledge doc ${doc.id}: ${JSON.stringify(error)}`)
      }
    }
    if (exportedDocs.length > 0) {
      this.writeTextFile(`${tempDir}/${KNOWLEDGE_EXPORT_DIR}/documents.json`, JSON.stringify(exportedDocs, null, 2))
    }
    return exportedDocs.length
  }

  private async importKnowledgeDocuments(
    docs: KnowledgeDocumentExportData[],
    tempDir: string
  ): Promise<KnowledgeImportSummary> {
    const summary: KnowledgeImportSummary = { imported: 0, skipped: 0 }
    if (this.context === null || docs.length === 0) {
      return summary
    }
    try {
      const kbService = KnowledgeDocumentService.getInstance()
      await kbService.initialize(this.context)
      for (let i = 0; i < docs.length; i++) {
        const doc = docs[i]
        const safeFileName = this.sanitizeFileName(doc.fileName)
        const srcPath = `${tempDir}/${KNOWLEDGE_EXPORT_FILES_DIR}/${safeFileName}`
        if (!this.fileExistsSafe(srcPath)) {
          continue
        }
        try {
          const importResult = await kbService.importDocument(srcPath, doc.originalName || doc.title || safeFileName)
          if (importResult.ok) {
            if (importResult.duplicate) {
              summary.skipped++
            } else {
              summary.imported++
            }
          }
        } catch (docError) {
          console.warn('ImportExportService', `Failed to import knowledge doc ${doc.originalName}: ${JSON.stringify(docError)}`)
        }
      }
    } catch (error) {
      console.warn('ImportExportService', `Knowledge import failed: ${JSON.stringify(error)}`)
    }
    return summary
  }

  private async writeWorkspaceFiles(
    tempDir: string,
    workspaces: WorkspaceExportEntry[]
  ): Promise<WrittenWorkspaceAssetCounts> {
    const counts: WrittenWorkspaceAssetCounts = { workspacesCount: 0, workspaceFilesCount: 0 }
    if (this.context === null || workspaces.length === 0) {
      return counts
    }
    const workspaceService = PythonWorkspaceService.getInstance()
    workspaceService.initialize(this.context)
    const rootDir = `${tempDir}/${WORKSPACES_EXPORT_DIR}`
    this.ensureDirectory(rootDir)
    const exportedEntries: WorkspaceExportEntry[] = []

    for (let i = 0; i < workspaces.length; i++) {
      const ws = workspaces[i]
      const wsDir = `${rootDir}/${ws.archiveDir}`
      this.ensureDirectory(wsDir)
      const copiedFiles: WorkspaceFileExportEntry[] = []
      for (let j = 0; j < ws.files.length; j++) {
        const fileEntry = ws.files[j]
        if (fileEntry.path === '' || fileEntry.path.includes('..') || fileEntry.path.startsWith('/')) {
          continue
        }
        try {
          const bytes = workspaceService.readBytes(ws.sessionId, fileEntry.path)
          const destPath = `${wsDir}/${fileEntry.path}`
          const lastSlash = destPath.lastIndexOf('/')
          if (lastSlash > 0) {
            this.ensureDirectory(destPath.substring(0, lastSlash))
          }
          const outFile = fileIo.openSync(destPath,
            fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC)
          try {
            if (bytes.byteLength > 0) {
              fileIo.writeSync(outFile.fd, bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength))
            }
          } finally {
            fileIo.closeSync(outFile)
          }
          copiedFiles.push(fileEntry)
          counts.workspaceFilesCount++
        } catch (fileError) {
          console.warn('ImportExportService',
            `Failed to export workspace file ${ws.sessionId}/${fileEntry.path}: ${JSON.stringify(fileError)}`)
        }
      }
      if (copiedFiles.length > 0 || ws.directories.length > 0) {
        exportedEntries.push({
          sessionId: ws.sessionId,
          archiveDir: ws.archiveDir,
          files: copiedFiles,
          directories: ws.directories
        })
        counts.workspacesCount++
      }
    }

    if (exportedEntries.length > 0) {
      this.writeTextFile(`${rootDir}/manifest.json`, JSON.stringify(exportedEntries, null, 2))
    }
    return counts
  }

  private async importWorkspaces(
    workspaces: WorkspaceExportEntry[],
    tempDir: string,
    sessionIdMap: Map<string, string>,
    skippedSessionIds: Set<string>,
    overwrittenSessionIds: Set<string>
  ): Promise<number> {
    if (this.context === null || workspaces.length === 0) {
      return 0
    }
    const workspaceService = PythonWorkspaceService.getInstance()
    workspaceService.initialize(this.context)
    let restoredCount = 0

    for (let i = 0; i < workspaces.length; i++) {
      const ws = workspaces[i]
      if (skippedSessionIds.has(ws.sessionId)) {
        continue
      }
      const targetSessionId = sessionIdMap.get(ws.sessionId) ?? ws.sessionId
      if (targetSessionId === '') {
        continue
      }
      // 如果是覆盖策略，先清空原会话工作区内的旧文件
      if (overwrittenSessionIds.has(ws.sessionId)) {
        try {
          const existingFiles = workspaceService.listFiles(targetSessionId)
          for (let f = 0; f < existingFiles.length; f++) {
            workspaceService.deleteFile(targetSessionId, existingFiles[f].path)
          }
          const existingDirs = workspaceService.listDirectories(targetSessionId)
          for (let d = existingDirs.length - 1; d >= 0; d--) {
            try {
              workspaceService.deleteDirectory(targetSessionId, existingDirs[d])
            } catch (_dirErr) {
            }
          }
        } catch (_clearErr) {
        }
      }

      const safeArchiveDir = this.sanitizeFileName(ws.archiveDir)
      const wsSourceDir = `${tempDir}/${WORKSPACES_EXPORT_DIR}/${safeArchiveDir}`
      let restoredAny = false

      for (let d = 0; d < ws.directories.length; d++) {
        const dirRel = ws.directories[d]
        if (dirRel === '' || dirRel.includes('..') || dirRel.startsWith('/')) {
          continue
        }
        try {
          workspaceService.createDirectory(targetSessionId, dirRel)
          restoredAny = true
        } catch (_dirErr) {
        }
      }

      for (let j = 0; j < ws.files.length; j++) {
        const fileEntry = ws.files[j]
        if (fileEntry.path === '' || fileEntry.path.includes('..') || fileEntry.path.startsWith('/')) {
          continue
        }
        const srcPath = `${wsSourceDir}/${fileEntry.path}`
        if (!this.fileExistsSafe(srcPath)) {
          continue
        }
        try {
          const bytes = this.readFileBytesSafe(srcPath)
          if (bytes !== null) {
            workspaceService.writeBytes(targetSessionId, fileEntry.path, bytes)
            restoredAny = true
          }
        } catch (fileError) {
          console.warn('ImportExportService',
            `Failed to import workspace file ${targetSessionId}/${fileEntry.path}: ${JSON.stringify(fileError)}`)
        }
      }

      if (restoredAny) {
        restoredCount++
      }
    }
    return restoredCount
  }

  private async writeCustomPreferenceAssets(tempDir: string): Promise<void> {
    if (this.context === null) {
      return
    }
    const assetsRoot = `${tempDir}/${CUSTOM_ASSETS_EXPORT_DIR}`
    let rootCreated = false
    const ensureRoot = (): void => {
      if (!rootCreated) {
        this.ensureDirectory(assetsRoot)
        rootCreated = true
      }
    }

    // 1. 自定义导入衬线字体
    const serifDestDir = `${assetsRoot}/serif_font`
    let serifDirCreated = false
    for (let i = 0; i < SERIF_FONT_ASSET_FILES.length; i++) {
      const fileName = SERIF_FONT_ASSET_FILES[i]
      const srcPath = `${this.context.filesDir}/${fileName}`
      if (!this.fileExistsSafe(srcPath)) {
        continue
      }
      ensureRoot()
      if (!serifDirCreated) {
        this.ensureDirectory(serifDestDir)
        serifDirCreated = true
      }
      try {
        await fileIo.copyFile(srcPath, `${serifDestDir}/${fileName}`)
      } catch (_err) {
      }
    }

    // 2. MiMo TTS 参考音频
    const voiceSrc = `${this.context.filesDir}/${MIMO_VOICE_SAMPLE_FILE}`
    if (this.fileExistsSafe(voiceSrc)) {
      ensureRoot()
      try {
        await fileIo.copyFile(voiceSrc, `${assetsRoot}/${MIMO_VOICE_SAMPLE_FILE}`)
      } catch (_err) {
      }
    }

    // 3. Ditto 本地上传附件
    const dittoSrcDir = `${this.context.filesDir}/${DITTO_FILES_DIR_NAME}`
    if (this.fileExistsSafe(dittoSrcDir)) {
      try {
        const entries = fileIo.listFileSync(dittoSrcDir)
        const dittoDestDir = `${assetsRoot}/${DITTO_FILES_DIR_NAME}`
        let dittoDirCreated = false
        for (let i = 0; i < entries.length; i++) {
          const entry = entries[i]
          const srcPath = `${dittoSrcDir}/${entry}`
          try {
            if (!fileIo.statSync(srcPath).isFile()) {
              continue
            }
            ensureRoot()
            if (!dittoDirCreated) {
              this.ensureDirectory(dittoDestDir)
              dittoDirCreated = true
            }
            await fileIo.copyFile(srcPath, `${dittoDestDir}/${entry}`)
          } catch (_entryErr) {
          }
        }
      } catch (_err) {
      }
    }
  }

  private async restoreCustomPreferenceAssets(tempDir: string): Promise<void> {
    if (this.context === null) {
      return
    }
    const assetsRoot = `${tempDir}/${CUSTOM_ASSETS_EXPORT_DIR}`
    if (!this.fileExistsSafe(assetsRoot)) {
      return
    }

    // 1. 恢复自定义衬线字体
    const serifSrcDir = `${assetsRoot}/serif_font`
    if (this.fileExistsSafe(serifSrcDir)) {
      for (let i = 0; i < SERIF_FONT_ASSET_FILES.length; i++) {
        const fileName = SERIF_FONT_ASSET_FILES[i]
        const srcPath = `${serifSrcDir}/${fileName}`
        if (this.fileExistsSafe(srcPath)) {
          try {
            await fileIo.copyFile(srcPath, `${this.context.filesDir}/${fileName}`)
          } catch (_err) {
          }
        }
      }
    }

    // 2. 恢复 MiMo TTS 参考音频
    const voiceSrc = `${assetsRoot}/${MIMO_VOICE_SAMPLE_FILE}`
    if (this.fileExistsSafe(voiceSrc)) {
      try {
        await fileIo.copyFile(voiceSrc, `${this.context.filesDir}/${MIMO_VOICE_SAMPLE_FILE}`)
      } catch (_err) {
      }
    }

    // 3. 恢复 Ditto 本地上传附件
    const dittoSrcDir = `${assetsRoot}/${DITTO_FILES_DIR_NAME}`
    if (this.fileExistsSafe(dittoSrcDir)) {
      const dittoDestDir = `${this.context.filesDir}/${DITTO_FILES_DIR_NAME}`
      this.ensureDirectory(dittoDestDir)
      try {
        const entries = fileIo.listFileSync(dittoSrcDir)
        for (let i = 0; i < entries.length; i++) {
          const entry = entries[i]
          if (entry === '.' || entry === '..' || entry.includes('/') || entry.includes('\\')) {
            continue
          }
          const srcPath = `${dittoSrcDir}/${entry}`
          try {
            if (fileIo.statSync(srcPath).isFile()) {
              await fileIo.copyFile(srcPath, `${dittoDestDir}/${entry}`)
            }
          } catch (_entryErr) {
          }
        }
      } catch (_err) {
      }
    }
  }

  private readFileBytesSafe(filePath: string): Uint8Array | null {
    try {
      const file = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY)
      try {
        const stat = fileIo.statSync(file.fd)
        const buffer = new ArrayBuffer(stat.size)
        if (stat.size > 0) {
          fileIo.readSync(file.fd, buffer)
        }
        return new Uint8Array(buffer)
      } finally {
        fileIo.closeSync(file)
      }
    } catch (_error) {
      return null
    }
  }

  private async detectConflicts(manifest: ManifestData): Promise<ConflictInfo[]> {
    const conflicts: ConflictInfo[] = []

    for (const sessionSummary of manifest.sessions) {
      const existingSession = await this.dbService.getSession(sessionSummary.id)
      if (existingSession !== null) {
        const conflict: ConflictInfo = {
          type: 'session',
          id: sessionSummary.id,
          title: sessionSummary.title,
          localUpdatedAt: existingSession.updatedAt,
          importUpdatedAt: sessionSummary.updatedAt
        }
        conflicts.push(conflict)
      }
    }

    return conflicts
  }

  // ============ 工具方法 ============

  private writeTextFile(filePath: string, content: string): void {
    try {
      const file = fileIo.openSync(filePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE)
      fileIo.writeSync(file.fd, content)
      fileIo.closeSync(file)
    } catch (error) {
      throw new Error(`Write text file failed: ${JSON.stringify(error)}`)
    }
  }

  private readTextFile(filePath: string): string {
    try {
      const file = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY)
      const stat = fileIo.statSync(file.fd)
      const buffer = new ArrayBuffer(stat.size)
      fileIo.readSync(file.fd, buffer)
      fileIo.closeSync(file)

      const uint8Array = new Uint8Array(buffer)
      const decoder = util.TextDecoder.create('utf-8')
      return decoder.decodeToString(uint8Array, { stream: false })
    } catch (error) {
      throw new Error(`Read text file failed: ${JSON.stringify(error)}`)
    }
  }

  private async copyFile(srcPath: string, destPath: string): Promise<void> {
    try {
      await fileIo.copyFile(srcPath, destPath)
    } catch (error) {
      console.error('ImportExportService', `Failed to copy file: ${JSON.stringify(error)}`)
    }
  }

  private deleteDirectory(dirPath: string): void {
    try {
      if (fileIo.accessSync(dirPath)) {
        this.deleteRecursively(dirPath)
      }
    } catch (error) {
      console.error('ImportExportService', `Failed to delete directory: ${JSON.stringify(error)}`)
    }
  }

  private deleteRecursively(path: string): void {
    try {
      const files = fileIo.listFileSync(path)

      for (const file of files) {
        const fullPath = `${path}/${file}`
        const stats = fileIo.statSync(fullPath)

        if (stats.isDirectory()) {
          this.deleteRecursively(fullPath)
        } else {
          fileIo.unlinkSync(fullPath)
        }
      }

      fileIo.rmdirSync(path)
    } catch (error) {
      console.error('ImportExportService', `Failed to delete recursively: ${JSON.stringify(error)}`)
    }
  }

  private getExtension(fileName: string): string {
    const dotIndex = fileName.lastIndexOf('.')
    if (dotIndex > 0) {
      return fileName.substring(dotIndex)
    }
    return ''
  }
}

export function getImportExportService(): ImportExportService {
  return ImportExportService.getInstance()
}
