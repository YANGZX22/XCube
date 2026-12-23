import { skillReferenceText } from '../utils/SlashCommandUtils'
import { getDefaultSessionTitleText, stripMarkdownForPreview } from '../utils/ChatSessionDisplayHelper'
import { parseReplyAnnotations, ReplyAnnotation } from '../models/ReplyAnnotation'
import { getBuiltinBrowserManager } from './BuiltinBrowserManager'
import { relationalStore } from '@kit.ArkData'
import { fileIo } from '@kit.CoreFileKit'
import { Context } from '@kit.AbilityKit'
import {
  ChatMessage,
  ChatSession,
  MessageRole,
  ModelProvider,
  ModelInfo,
  ProviderType,
  ModelInfoExtendedJson,
  MessageAttachment,
  AttachmentType,
  ContextCompactionUiState,
  SearchReference,
  AssistantResponseSegment,
  AssistantResponseSegmentJson
} from '../models/ChatModels'
import { Assistant, DEFAULT_ASSISTANT_ID, createDefaultAssistant } from '../models/AssistantModels'
import { DEFAULT_PRIMARY_COLOR } from '../config/ThemeDefaults'
import { generateDefaultTextIcon } from '../utils/IconGeneratorUtils'
import { isPresetProvider, getPresetProviderById } from '../config/PresetProviders'
import { AppError, AppErrorCode, toErrorDetail } from '../models/AppError'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { setAppUiStateValue } from '../state/AppUiState'
import { getAttachmentStorageService } from './AttachmentStorageService'
import { getDocumentAttachmentRegistryService } from './DocumentAttachmentRegistryService'
import { getPythonWorkspaceService, PythonWorkspaceService } from './PythonWorkspaceService'
import { aggregateDailyUsageActivity, DailyUsageActivity, UsageActivityRecord } from '../utils/UsageActivityUtils'
import { buildReplyTrends, countToolUsage, ReplyTrendRecord, ReplyTrends, UsageTrend, UsageTrendCounter } from '../utils/UsageTrendUtils'

// 数据库配置
const DB_CONFIG: relationalStore.StoreConfig = {
  name: 'chatbox.db',
  securityLevel: relationalStore.SecurityLevel.S1
}

// 表名常量
export class TableNames {
  static readonly SESSIONS: string = 'chat_sessions'
  static readonly MESSAGES: string = 'messages'
	  static readonly PROVIDERS: string = 'providers'
	  static readonly ATTACHMENTS: string = 'message_attachments'
	  static readonly TOOL_EVENTS: string = 'tool_events'
	  static readonly ASSISTANTS: string = 'assistants'
	}

// 搜索引用 JSON 数据接口（用于序列化）
interface SearchReferenceJsonData {
  id: string
  title: string
  url: string
  snippet: string
  timestamp: number
}

interface DraftAttachmentJsonData {
  id: string
  type: string
  name: string
  filePath: string
  mimeType: string
  size: number
}

export class AttachmentCacheCleanupResult {
  scannedFiles: number = 0
  deletedFiles: number = 0
  failedFiles: number = 0
  freedBytes: number = 0
}

export class OrphanedCacheSizeEstimate {
  attachmentBytes: number = 0
  workspaceBytes: number = 0
}

class AttachmentRegistryRemoval {
  sessionId: string = ''
  attachmentId: string = ''

  constructor(sessionId: string, attachmentId: string) {
    this.sessionId = sessionId
    this.attachmentId = attachmentId
  }
}

class MessageDeletionAttachmentSnapshot {
  filePaths: string[] = []
  sessionIds: string[] = []
  registryRemovals: AttachmentRegistryRemoval[] = []
}

// 数据库服务 - 单例模式
export class DatabaseService {
  private static instance: DatabaseService | null = null
  private rdbStore: relationalStore.RdbStore | null = null
  private isInitialized: boolean = false
  private initPromise: Promise<void> | null = null
  private legacySummaryRepairPromise: Promise<void> | null = null
  private pendingLegacySummaryRepairIds: string[] = []
  private assistantSummaryRepairScheduled: boolean = false

  private constructor() {
  }

  static getInstance(): DatabaseService {
    if (DatabaseService.instance === null) {
      DatabaseService.instance = new DatabaseService()
    }
    return DatabaseService.instance
  }

  async initialize(context: Context): Promise<void> {
    if (this.isInitialized) {
      return
    }
    if (this.initPromise !== null) {
      await this.initPromise
      return
    }
    this.initPromise = this.doInitialize(context)
    try {
      await this.initPromise
    } finally {
      this.initPromise = null
    }
  }

  private async doInitialize(context: Context): Promise<void> {
    try {
      this.rdbStore = await relationalStore.getRdbStore(context, DB_CONFIG)
      await this.createTables()
      this.isInitialized = true
    } catch (error) {
      console.error('DatabaseService', `Failed to initialize database: ${JSON.stringify(error)}`)
      throw new AppError(
        AppErrorCode.DATABASE_INIT_FAILED,
        '数据库初始化失败',
        toErrorDetail(error as Object),
        false
      )
    }
  }

  private async waitForInitialization(): Promise<void> {
    // 如果已经初始化完成，直接返回
    if (this.isInitialized) {
      return
    }
    // 如果正在初始化，等待初始化完成
    if (this.initPromise !== null) {
      await this.initPromise
      return
    }
    // 如果 initPromise 为 null 但 isInitialized 为 false，说明初始化还未开始
    // 使用轮询等待机制，最长等待 5 秒
    const maxWaitTime = 5000
    const pollInterval = 50
    let waited = 0
    while (!this.isInitialized && waited < maxWaitTime) {
      await new Promise<void>((resolve) => setTimeout(resolve, pollInterval))
      waited += pollInterval
      // 如果初始化已经开始，直接等待其完成
      if (this.initPromise !== null) {
        await this.initPromise
        return
      }
    }
    if (!this.isInitialized) {
      console.warn('DatabaseService', '等待数据库初始化超时，数据加载可能失败')
    }
  }

  private async createTables(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }

    // 创建会话表
    const createSessionsTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.SESSIONS} (
        id TEXT PRIMARY KEY,
	        title TEXT,
	        model_id TEXT,
	        provider_id TEXT,
	        assistant_id TEXT DEFAULT 'default',
	        created_at INTEGER,
        updated_at INTEGER,
        is_favorite INTEGER DEFAULT 0,
        is_pinned INTEGER DEFAULT 0,
        pinned_at INTEGER DEFAULT 0,
        auto_archive_exempt INTEGER DEFAULT 0,
        last_message_preview TEXT DEFAULT '',
        message_count INTEGER DEFAULT 0,
        draft_text TEXT DEFAULT '',
        draft_attachments_json TEXT DEFAULT '',
        draft_annotations_json TEXT DEFAULT '',
        branch_group_id TEXT DEFAULT '',
        branch_index INTEGER DEFAULT 0,
        branch_count INTEGER DEFAULT 1,
        branch_point_index INTEGER DEFAULT -1,
        active_leaf_id TEXT DEFAULT '',
        conversation_goal TEXT DEFAULT '',
        reasoning_level TEXT DEFAULT '',
        icon_category TEXT DEFAULT '',
        sync_version INTEGER DEFAULT 0,
        last_modified INTEGER DEFAULT 0,
        sync_status TEXT DEFAULT 'synced',
        device_id TEXT DEFAULT ''
	      )
	    `

	    const createAssistantsTable = `
	      CREATE TABLE IF NOT EXISTS ${TableNames.ASSISTANTS} (
	        id TEXT PRIMARY KEY,
	        name TEXT,
	        greeting_name TEXT NOT NULL DEFAULT '',
	        avatar_symbol TEXT,
	        color TEXT,
	        system_prompt TEXT,
	        default_provider_id TEXT,
	        default_model_id TEXT,
	        default_model_name TEXT,
	        temperature_enabled INTEGER DEFAULT 0,
	        temperature REAL DEFAULT 0.7,
	        is_default INTEGER DEFAULT 0,
	        created_at INTEGER,
	        updated_at INTEGER,
	        sort_order INTEGER DEFAULT 0
	      )
	    `

    // 创建消息表
    const createMessagesTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.MESSAGES} (
        id TEXT PRIMARY KEY,
        session_id TEXT,
        role TEXT,
        content TEXT,
        model_name TEXT,
        timestamp INTEGER,
        reasoning_content TEXT,
        reply_annotations_json TEXT DEFAULT '',
        response_timeline_json TEXT DEFAULT '',
        context_compaction_state TEXT DEFAULT '',
        billing_enabled INTEGER DEFAULT 0,
        billing_currency TEXT DEFAULT '',
        input_price_per_million REAL DEFAULT 0,
        output_price_per_million REAL DEFAULT 0,
        estimated_input_tokens INTEGER DEFAULT 0,
        estimated_output_tokens INTEGER DEFAULT 0,
        token_usage_exact INTEGER DEFAULT -1,
        generation_duration_ms INTEGER DEFAULT -1,
        model_duration_ms INTEGER DEFAULT -1,
        ttft_duration_ms INTEGER DEFAULT -1,
        ttft_round_count INTEGER DEFAULT 0,
        auxiliary_output_tokens INTEGER DEFAULT 0,
        estimated_cost REAL DEFAULT 0,
        uncached_input_tokens INTEGER DEFAULT 0,
        cache_read_tokens INTEGER DEFAULT 0,
        cache_write_tokens INTEGER DEFAULT 0,
        FOREIGN KEY (session_id) REFERENCES ${TableNames.SESSIONS}(id)
      )
    `

    // 创建服务商配置表
    const createProvidersTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.PROVIDERS} (
        id TEXT PRIMARY KEY,
        name TEXT,
        type TEXT,
        api_style TEXT,
        openai_transport TEXT DEFAULT 'chat_completions',
        api_key TEXT,
        requires_api_key INTEGER DEFAULT 1,
        base_url TEXT,
        is_enabled INTEGER,
        models_json TEXT,
        icon_symbol TEXT,
        brand_color TEXT,
        sort_order INTEGER DEFAULT 0,
        is_preset INTEGER DEFAULT 0,
        icon_path TEXT DEFAULT '',
        custom_headers_json TEXT DEFAULT '',
        provider_category TEXT DEFAULT 'standard'
      )
    `

    // 创建附件表
    const createAttachmentsTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.ATTACHMENTS} (
        id TEXT PRIMARY KEY,
        message_id TEXT,
        type TEXT,
        name TEXT,
        file_path TEXT,
        mime_type TEXT,
        size INTEGER,
        FOREIGN KEY (message_id) REFERENCES ${TableNames.MESSAGES}(id)
      )
    `

    // 创建工具事件表
    const createToolEventsTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.TOOL_EVENTS} (
        id TEXT PRIMARY KEY,
        session_id TEXT,
        message_id TEXT,
        tool_call_id TEXT,
        tool_name TEXT,
        tool_display_name TEXT DEFAULT '',
        source_label TEXT DEFAULT '',
        source_type TEXT DEFAULT '',
        permission_level TEXT DEFAULT 'read',
        tool_arguments TEXT,
        tool_result TEXT,
        status TEXT DEFAULT 'pending',
        created_at INTEGER,
        completed_at INTEGER,
        FOREIGN KEY (session_id) REFERENCES ${TableNames.SESSIONS}(id),
        FOREIGN KEY (message_id) REFERENCES ${TableNames.MESSAGES}(id)
      )
    `

    try {
      await this.rdbStore.executeSql(createSessionsTable)
	      await this.rdbStore.executeSql(createMessagesTable)
	      await this.rdbStore.executeSql(createAssistantsTable)
      await this.ensureAssistantGreetingNameColumn()
      await this.rdbStore.executeSql(createProvidersTable)
      await this.rdbStore.executeSql(createAttachmentsTable)
      await this.rdbStore.executeSql(createToolEventsTable)
      // 尝试添加 sort_order 字段（如果表已存在但没有该字段）
      await this.addSortOrderColumnIfNeeded()
      // 尝试添加 reasoning_content 字段（用于推理模型）
      await this.addReasoningContentColumnIfNeeded()
      await this.addMessageResponseTimelineColumnIfNeeded()
      await this.addMessageReplyAnnotationsColumnIfNeeded()
      await this.addMessageContextCompactionStateColumnIfNeeded()
      // 尝试添加 is_preset 和 icon_path 字段（用于供应商图标管理）
      await this.addProviderIconColumnsIfNeeded()
      await this.addApiPathColumnIfNeeded()
      await this.addOpenAITransportColumnIfNeeded()
      await this.addProviderCustomHeadersColumnIfNeeded()
      await this.addProviderRequiresApiKeyColumnIfNeeded()
      await this.addProviderBalanceConfigColumnIfNeeded()
      await this.addProviderCategoryColumnIfNeeded()
      // 尝试添加同步相关字段（为 WebDAV 同步预留）
      await this.addSyncColumnsIfNeeded()
      // 尝试添加会话元信息字段（用于会话列表增强）
      await this.addSessionMetaColumnsIfNeeded()
	      // 尝试添加草稿字段（用于会话级草稿恢复）
	      await this.addSessionDraftColumnsIfNeeded()
	      await this.addSessionAssistantColumnIfNeeded()
	      await this.addSessionBranchColumnsIfNeeded()
	      // 尝试添加会话 active_leaf_id 字段（用于消息级对话树版本）
	      await this.addSessionActiveLeafColumnIfNeeded()
	      // 尝试添加会话上下文压缩字段（用于 compact 工具）
	      await this.addSessionContextCompactionColumnsIfNeeded()
	      // 尝试添加会话持久目标字段（用于 /goal）
	      await this.addSessionConversationGoalColumnIfNeeded()
	      // 尝试添加会话图标分类字段（用于 24 类默认对话图标）
	      await this.addSessionIconCategoryColumnIfNeeded()
	      // 尝试添加会话置顶字段（用于对话列表置顶）
	      await this.addSessionPinColumnsIfNeeded()
	      // 尝试添加搜索引用相关字段（用于联网搜索）
	      await this.addSearchColumnsIfNeeded()
      // 尝试添加工具事件元数据字段（用于通用 tools/MCP）
      await this.addToolEventMetaColumnsIfNeeded()
      // 尝试添加消息 model_id 字段（用于图标匹配）
      await this.addMessageModelIdColumnIfNeeded()
      // 尝试添加消息 parent_id 字段（用于消息级对话树版本）
      await this.addMessageParentIdColumnIfNeeded()
      await this.addMessageBillingColumnsIfNeeded()
      await this.addMessageCacheUsageColumnsIfNeeded()
	      // 迁移现有供应商数据
	      await this.migrateExistingProviders()
	      await this.ensureDefaultAssistant()
    } catch (error) {
      console.error('DatabaseService', `Failed to create tables: ${JSON.stringify(error)}`)
      throw new AppError(
        AppErrorCode.DATABASE_SCHEMA_INIT_FAILED,
        '数据库表结构初始化失败',
        toErrorDetail(error as Object),
        false
      )
    }
  }

  // 添加 sort_order 字段（用于数据库升级）
  private async addSortOrderColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN sort_order INTEGER DEFAULT 0`)
    } catch (error) {
      // 如果字段已存在，会抛出错误，忽略即可
      console.info('DatabaseService', 'sort_order column may already exist')
    }
  }

  // 添加 reasoning_content 字段（用于推理模型）
  private async addReasoningContentColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN reasoning_content TEXT DEFAULT ''`)
    } catch (error) {
      // 如果字段已存在，会抛出错误，忽略即可
      console.info('DatabaseService', 'reasoning_content column may already exist')
    }
  }

  private async addMessageReplyAnnotationsColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) return
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN reply_annotations_json TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'reply_annotations_json column may already exist')
    }
  }

  // 保存单条 AI 消息内多轮思考、输出与工具调用的原始展示顺序。
  private async addMessageResponseTimelineColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(
        `ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN response_timeline_json TEXT DEFAULT ''`
      )
    } catch (error) {
      console.info('DatabaseService', 'response_timeline_json column may already exist')
    }
  }

  // 保存应用侧自动上下文压缩的完成状态，使结果栏在重新进入会话后仍可见。
  private async addMessageContextCompactionStateColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(
        `ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN context_compaction_state TEXT DEFAULT ''`
      )
    } catch (error) {
      console.info('DatabaseService', 'context_compaction_state column may already exist')
    }
  }

  // 升级历史消息的用量、计时和计费快照。
  private async addMessageBillingColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    const columns: string[] = [
      'billing_enabled INTEGER DEFAULT 0',
      "billing_currency TEXT DEFAULT ''",
      'input_price_per_million REAL DEFAULT 0',
      'output_price_per_million REAL DEFAULT 0',
      'estimated_input_tokens INTEGER DEFAULT 0',
      'estimated_output_tokens INTEGER DEFAULT 0',
      'token_usage_exact INTEGER DEFAULT -1',
      'generation_duration_ms INTEGER DEFAULT -1',
      'model_duration_ms INTEGER DEFAULT -1',
      'ttft_duration_ms INTEGER DEFAULT -1',
      'ttft_round_count INTEGER DEFAULT 0',
      'auxiliary_output_tokens INTEGER DEFAULT 0',
      'estimated_cost REAL DEFAULT 0'
    ]
    for (let i = 0; i < columns.length; i++) {
      try {
        await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN ${columns[i]}`)
      } catch (error) {
        console.info('DatabaseService', `message billing column may already exist: ${columns[i]}`)
      }
    }
  }

  private async addMessageCacheUsageColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    const columns: string[] = [
      'uncached_input_tokens INTEGER DEFAULT 0',
      'cache_read_tokens INTEGER DEFAULT 0',
      'cache_write_tokens INTEGER DEFAULT 0'
    ]
    for (let i = 0; i < columns.length; i++) {
      try {
        await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN ${columns[i]}`)
      } catch (error) {
        console.info('DatabaseService', `message cache usage column may already exist: ${columns[i]}`)
      }
    }
  }

  // 添加 is_preset 和 icon_path 字段（用于供应商图标管理）
  private async addProviderIconColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN is_preset INTEGER DEFAULT 0`)
    } catch (error) {
      console.info('DatabaseService', 'is_preset column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN icon_path TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'icon_path column may already exist')
    }
    // 添加图标类型相关字段
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN icon_type TEXT DEFAULT 'svg'`)
    } catch (error) {
      console.info('DatabaseService', 'icon_type column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN text_icon TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'text_icon column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN text_icon_bg_color TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'text_icon_bg_color column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN custom_image_path TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'custom_image_path column may already exist')
    }
  }

  // 迁移现有供应商数据（为图标类型字段设置默认值）
  private async migrateExistingProviders(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      // 查询所有供应商
      const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
      const resultSet = await this.rdbStore.query(predicates)

      while (resultSet.goToNextRow()) {
        const id = resultSet.getString(resultSet.getColumnIndex('id'))
        const type = resultSet.getString(resultSet.getColumnIndex('type'))
        let iconType = ''
        try {
          iconType = resultSet.getString(resultSet.getColumnIndex('icon_type'))
        } catch (e) {
          iconType = ''
        }
        let requiresApiKey = true
        try {
          requiresApiKey = resultSet.getLong(resultSet.getColumnIndex('requires_api_key')) === 1
        } catch (e) {
          requiresApiKey = true
        }

        if ((id === 'ollama' || type === 'ollama' || type === 'lmstudio') && requiresApiKey) {
          const updatePredicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
          updatePredicates.equalTo('id', id)
          const valueBucket: relationalStore.ValuesBucket = {
            'requires_api_key': 0
          }
          await this.rdbStore.update(valueBucket, updatePredicates)
          requiresApiKey = false
        }

        // 预设供应商：强制迁移为 TEXT 类型
        if (isPresetProvider(id)) {
          const preset = getPresetProviderById(id)
          if (preset !== null && (iconType === '' || iconType === 'svg')) {
            const updatePredicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
            updatePredicates.equalTo('id', id)
            const valueBucket: relationalStore.ValuesBucket = {
              'icon_type': 'text',
              'icon_path': '',
              'text_icon': preset.textIcon,
              'text_icon_bg_color': preset.textIconBgColor
            }
            await this.rdbStore.update(valueBucket, updatePredicates)
          }
          continue
        }

        // 非预设供应商：保持原有逻辑
        if (iconType === '' || iconType === 'svg') {
          const iconPath = resultSet.getString(resultSet.getColumnIndex('icon_path'))
          const name = resultSet.getString(resultSet.getColumnIndex('name'))

          if (iconPath !== '' && iconPath !== null) {
            const updatePredicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
            updatePredicates.equalTo('id', id)
            const valueBucket: relationalStore.ValuesBucket = {
              'icon_type': 'svg'
            }
            await this.rdbStore.update(valueBucket, updatePredicates)
          } else {
            const config = generateDefaultTextIcon(name)
            const updatePredicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
            updatePredicates.equalTo('id', id)
            const valueBucket: relationalStore.ValuesBucket = {
              'icon_type': 'text',
              'text_icon': config.text,
              'text_icon_bg_color': config.bgColor
            }
            await this.rdbStore.update(valueBucket, updatePredicates)
          }
        }
      }

      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to migrate providers: ${JSON.stringify(error)}`)
    }
  }

  // 添加 api_path 字段（用于自定义 API 路径）
  private async addApiPathColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN api_path TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'api_path column may already exist')
    }
  }

  // 添加 balance_config_json 字段（用于服务商余额查询配置）
  private async addProviderBalanceConfigColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN balance_config_json TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'balance_config_json column may already exist')
    }
  }

  // 添加 provider_category 字段（区分常规服务商与 Coding Plan）
  private async addProviderCategoryColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN provider_category TEXT DEFAULT 'standard'`)
    } catch (error) {
      console.info('DatabaseService', 'provider_category column may already exist')
    }
  }

  private async addProviderRequiresApiKeyColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN requires_api_key INTEGER DEFAULT 1`)
    } catch (error) {
      console.info('DatabaseService', 'requires_api_key column may already exist')
    }
  }

  // 添加同步相关字段（为 WebDAV 同步预留）
  private async addSyncColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN sync_version INTEGER DEFAULT 0`)
    } catch (error) {
      console.info('DatabaseService', 'sync_version column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN last_modified INTEGER DEFAULT 0`)
    } catch (error) {
      console.info('DatabaseService', 'last_modified column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN sync_status TEXT DEFAULT 'synced'`)
    } catch (error) {
      console.info('DatabaseService', 'sync_status column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN device_id TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'device_id column may already exist')
    }
  }

  // 添加会话元信息字段（用于会话列表增强）
  private async addSessionMetaColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN reasoning_level TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'reasoning_level column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN is_favorite INTEGER DEFAULT 0`)
    } catch (error) {
      console.info('DatabaseService', 'is_favorite column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN auto_archive_exempt INTEGER DEFAULT 0`)
    } catch (error) {
      console.info('DatabaseService', 'auto_archive_exempt column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN last_message_preview TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'last_message_preview column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN message_count INTEGER DEFAULT 0`)
    } catch (error) {
      console.info('DatabaseService', 'message_count column may already exist')
    }
  }

	  private async addSessionDraftColumnsIfNeeded(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN draft_text TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'draft_text column may already exist')
    }
    try {
      await this.rdbStore.executeSql(
        `ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN draft_attachments_json TEXT DEFAULT ''`
      )
    } catch (error) {
      console.info('DatabaseService', 'draft_attachments_json column may already exist')
    }
    try {
      await this.rdbStore.executeSql(
        `ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN draft_annotations_json TEXT DEFAULT ''`
      )
    } catch (error) {
      console.info('DatabaseService', 'draft_annotations_json column may already exist')
    }
  }

	  private async addSessionAssistantColumnIfNeeded(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
	    try {
	      await this.rdbStore.executeSql(
	        `ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN assistant_id TEXT DEFAULT '${DEFAULT_ASSISTANT_ID}'`
	      )
	    } catch (error) {
	      console.info('DatabaseService', 'assistant_id column may already exist')
	    }
	    try {
	      await this.rdbStore.executeSql(
	        `UPDATE ${TableNames.SESSIONS} SET assistant_id = '${DEFAULT_ASSISTANT_ID}' WHERE assistant_id IS NULL OR assistant_id = ''`
	      )
	    } catch (error) {
	      console.info('DatabaseService', 'assistant_id backfill skipped')
	    }
	  }

	  private async addSessionBranchColumnsIfNeeded(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
	    try {
	      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN branch_group_id TEXT DEFAULT ''`)
	    } catch (error) {
	      console.info('DatabaseService', 'branch_group_id column may already exist')
	    }
	    try {
	      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN branch_index INTEGER DEFAULT 0`)
	    } catch (error) {
	      console.info('DatabaseService', 'branch_index column may already exist')
	    }
	    try {
	      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN branch_count INTEGER DEFAULT 1`)
	    } catch (error) {
	      console.info('DatabaseService', 'branch_count column may already exist')
	    }
	    try {
	      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN branch_point_index INTEGER DEFAULT -1`)
	    } catch (error) {
	      console.info('DatabaseService', 'branch_point_index column may already exist')
	    }
	  }

	  // 添加会话 active_leaf_id 字段（用于消息级对话树版本）
	  private async addSessionActiveLeafColumnIfNeeded(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
	    try {
	      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN active_leaf_id TEXT DEFAULT ''`)
	    } catch (error) {
	      console.info('DatabaseService', 'active_leaf_id column may already exist')
	    }
	  }

	  // 添加会话上下文压缩字段（用于 compact 工具的摘要与锚点）
	  private async addSessionContextCompactionColumnsIfNeeded(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
	    const columns: string[] = [
	      `context_summary TEXT DEFAULT ''`,
	      `context_summary_anchor_id TEXT DEFAULT ''`,
	      `context_summary_through_tool_call_id TEXT DEFAULT ''`,
	      'context_summary_updated_at INTEGER DEFAULT 0',
	      'context_compact_count INTEGER DEFAULT 0'
	    ]
	    for (let i = 0; i < columns.length; i++) {
	      try {
	        await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN ${columns[i]}`)
	      } catch (error) {
	        console.info('DatabaseService', `session context compaction column may already exist: ${columns[i]}`)
	      }
	    }
	  }

	  // 添加会话持久目标字段；目标与消息历史、压缩摘要分开保存。
	  private async addSessionConversationGoalColumnIfNeeded(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
	    try {
	      await this.rdbStore.executeSql(
	        `ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN conversation_goal TEXT DEFAULT ''`
	      )
	    } catch (error) {
	      console.info('DatabaseService', 'conversation_goal column may already exist')
	    }
	  }

	  // 添加会话默认图标分类字段
	  private async addSessionIconCategoryColumnIfNeeded(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
	    try {
	      await this.rdbStore.executeSql(
	        `ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN icon_category TEXT DEFAULT ''`
	      )
	    } catch (error) {
	      console.info('DatabaseService', 'icon_category column may already exist')
	    }
	  }

	  // 添加会话置顶字段
	  private async addSessionPinColumnsIfNeeded(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
	    try {
	      await this.rdbStore.executeSql(
	        `ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN is_pinned INTEGER DEFAULT 0`
	      )
	    } catch (error) {
	      console.info('DatabaseService', 'is_pinned column may already exist')
	    }
	    try {
	      await this.rdbStore.executeSql(
	        `ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN pinned_at INTEGER DEFAULT 0`
	      )
	    } catch (error) {
	      console.info('DatabaseService', 'pinned_at column may already exist')
	    }
	  }

	  // 添加消息 parent_id 字段（用于消息级对话树版本）
	  private async addMessageParentIdColumnIfNeeded(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
	    try {
	      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN parent_id TEXT DEFAULT ''`)
	    } catch (error) {
	      console.info('DatabaseService', 'parent_id column may already exist')
	    }
	  }

  private async ensureAssistantGreetingNameColumn(): Promise<void> {
    if (this.rdbStore === null) return
    const columns = await this.rdbStore.querySql(
      `SELECT name FROM pragma_table_info('${TableNames.ASSISTANTS}') WHERE name = 'greeting_name'`)
    try {
      if (columns.goToFirstRow()) return
    } finally {
      columns.close()
    }
    await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.ASSISTANTS} ADD COLUMN greeting_name TEXT NOT NULL DEFAULT ''`)
  }

	  private assistantToValueBucket(assistant: Assistant, includeId: boolean = true): relationalStore.ValuesBucket {
	    const now = Date.now()
	    if (assistant.updatedAt <= 0) {
	      assistant.updatedAt = now
	    }
	    if (assistant.createdAt <= 0) {
	      assistant.createdAt = now
	    }
	    const valueBucket: relationalStore.ValuesBucket = {
	      name: assistant.name,
	      greeting_name: assistant.greetingName,
	      avatar_symbol: assistant.avatarSymbol,
	      color: assistant.color,
	      system_prompt: assistant.systemPrompt,
	      default_provider_id: assistant.defaultProviderId,
	      default_model_id: assistant.defaultModelId,
	      default_model_name: assistant.defaultModelName,
	      temperature_enabled: assistant.temperatureEnabled ? 1 : 0,
	      temperature: assistant.temperature,
	      is_default: assistant.isDefault ? 1 : 0,
	      created_at: assistant.createdAt,
	      updated_at: assistant.updatedAt,
	      sort_order: assistant.sortOrder
	    }
	    if (includeId) {
	      valueBucket.id = assistant.id
	    }
	    return valueBucket
	  }

	  private buildAssistantFromResultSet(resultSet: relationalStore.ResultSet): Assistant {
	    const assistant = new Assistant(
	      this.safeGetString(resultSet, 'id'),
	      this.safeGetString(resultSet, 'name')
	    )
	    assistant.greetingName = this.safeGetString(resultSet, 'greeting_name')
	    assistant.avatarSymbol = this.safeGetString(resultSet, 'avatar_symbol', 'AI')
	    assistant.color = this.safeGetString(resultSet, 'color', DEFAULT_PRIMARY_COLOR)
	    assistant.systemPrompt = this.safeGetString(resultSet, 'system_prompt')
	    assistant.defaultProviderId = this.safeGetString(resultSet, 'default_provider_id')
	    assistant.defaultModelId = this.safeGetString(resultSet, 'default_model_id')
	    assistant.defaultModelName = this.safeGetString(resultSet, 'default_model_name')
	    try {
	      assistant.temperatureEnabled = resultSet.getLong(resultSet.getColumnIndex('temperature_enabled')) === 1
	    } catch (error) {
	      assistant.temperatureEnabled = false
	    }
	    try {
	      assistant.temperature = resultSet.getDouble(resultSet.getColumnIndex('temperature'))
	    } catch (error) {
	      assistant.temperature = 0.7
	    }
	    try {
	      assistant.isDefault = resultSet.getLong(resultSet.getColumnIndex('is_default')) === 1
	    } catch (error) {
	      assistant.isDefault = assistant.id === DEFAULT_ASSISTANT_ID
	    }
	    try {
	      assistant.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'))
	    } catch (error) {
	      assistant.createdAt = Date.now()
	    }
	    try {
	      assistant.updatedAt = resultSet.getLong(resultSet.getColumnIndex('updated_at'))
	    } catch (error) {
	      assistant.updatedAt = assistant.createdAt
	    }
	    try {
	      assistant.sortOrder = resultSet.getLong(resultSet.getColumnIndex('sort_order'))
	    } catch (error) {
	      assistant.sortOrder = assistant.isDefault ? 0 : assistant.createdAt
	    }
	    if (assistant.id === DEFAULT_ASSISTANT_ID) {
	      assistant.isDefault = true
	    }
	    return assistant
	  }

	  private async ensureDefaultAssistant(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
	    const existing = await this.queryAssistantByIdNoWait(DEFAULT_ASSISTANT_ID)
	    if (existing !== null) {
	      if (!existing.isDefault) {
	        existing.isDefault = true
	        const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	        predicates.equalTo('id', DEFAULT_ASSISTANT_ID)
	        try {
	          await this.rdbStore.update(this.assistantToValueBucket(existing, false), predicates)
	        } catch (error) {
	          console.error('DatabaseService', `Failed to update default assistant: ${JSON.stringify(error)}`)
	        }
	      }
	      return
	    }
	    try {
	      await this.rdbStore.insert(TableNames.ASSISTANTS, this.assistantToValueBucket(createDefaultAssistant()))
	    } catch (error) {
	      console.error('DatabaseService', `Failed to create default assistant: ${JSON.stringify(error)}`)
	    }
	  }

  // 添加搜索引用相关字段（用于联网搜索）
  private async addSearchColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN search_query TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'search_query column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN search_engine TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'search_engine column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN search_source TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'search_source column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN search_references TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'search_references column may already exist')
    }
  }

  // 添加 model_id 字段到消息表（用于图标匹配）
  private async addMessageModelIdColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN model_id TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'messages model_id column may already exist')
    }
  }

  private normalizePreview(content: string): string {
    if (content === '') {
      return ''
    }
    const normalized = stripMarkdownForPreview(content)
    if (normalized.length === 0) {
      return ''
    }
    if (normalized.length <= 48) {
      return normalized
    }
    return normalized.substring(0, 48) + '...'
  }

  private buildDraftTitle(content: string): string {
    const normalized = skillReferenceText(content).replace(/\s+/g, ' ').trim()
    if (normalized.length === 0) {
      return getDefaultSessionTitleText()
    }
    return normalized
  }

  private buildDraftPreview(content: string, attachments: MessageAttachment[]): string {
    const preview = this.normalizePreview(skillReferenceText(content))
    if (preview !== '') {
      return preview
    }
    if (attachments.length === 0) {
      return ''
    }
    return attachments[0].name !== '' ? attachments[0].name : ''
  }

  private serializeDraftAttachments(attachments: MessageAttachment[]): string {
    if (attachments.length === 0) {
      return ''
    }
    const serialized: DraftAttachmentJsonData[] = []
    for (let i = 0; i < attachments.length; i++) {
      serialized.push({
        id: attachments[i].id,
        type: attachments[i].type,
        name: attachments[i].name,
        filePath: attachments[i].filePath,
        mimeType: attachments[i].mimeType,
        size: attachments[i].size
      })
    }
    return JSON.stringify(serialized)
  }

  private parseDraftAttachments(raw: string): MessageAttachment[] {
    if (raw === '') {
      return []
    }
    try {
      const parsed = JSON.parse(raw) as DraftAttachmentJsonData[]
      const attachments: MessageAttachment[] = []
      for (let i = 0; i < parsed.length; i++) {
        attachments.push(
          new MessageAttachment(
            parsed[i].id,
            parsed[i].type === AttachmentType.IMAGE ? AttachmentType.IMAGE : AttachmentType.FILE,
            parsed[i].name,
            parsed[i].filePath,
            parsed[i].mimeType,
            parsed[i].size
          )
        )
      }
      return attachments
    } catch (error) {
      console.error('DatabaseService', `Failed to parse draft attachments: ${JSON.stringify(error)}`)
      return []
    }
  }

  private async getMessageSessionId(messageId: string): Promise<string> {
    if (this.rdbStore === null) {
      return ''
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
    predicates.equalTo('id', messageId)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      if (resultSet.goToNextRow()) {
        const sessionId = resultSet.getString(resultSet.getColumnIndex('session_id'))
        resultSet.close()
        return sessionId
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get message session id: ${JSON.stringify(error)}`)
    }
    return ''
  }

  private async refreshSessionSummary(sessionId: string, notifyListRefresh: boolean = true): Promise<void> {
    if (this.rdbStore === null || sessionId === '') {
      return
    }

    let messageCount = 0
    let latestTimestamp = 0
    let latestPreview = ''
    let hasAssistantMessage = false

    const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
    predicates.equalTo('session_id', sessionId)
    predicates.orderByDesc('timestamp')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        messageCount = messageCount + 1
        if (messageCount === 1) {
          latestTimestamp = resultSet.getLong(resultSet.getColumnIndex('timestamp'))
        }
        // 会话列表摘要始终来自最近一条 AI 回复。用户消息仍用于更新时间和消息计数，
        // 但不能在 AI 回复落库前临时覆盖摘要。
        if (!hasAssistantMessage &&
          resultSet.getString(resultSet.getColumnIndex('role')) === MessageRole.ASSISTANT) {
          latestPreview = this.normalizePreview(resultSet.getString(resultSet.getColumnIndex('content')) || '')
          hasAssistantMessage = true
        }
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to refresh session summary: ${JSON.stringify(error)}`)
      return
    }

    let valueBucket: relationalStore.ValuesBucket
    if (latestTimestamp > 0) {
      valueBucket = {
        message_count: messageCount,
        last_message_preview: latestPreview,
        updated_at: latestTimestamp
      }
    } else {
      valueBucket = {
        message_count: messageCount,
        last_message_preview: latestPreview
      }
    }
    const updatePredicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    updatePredicates.equalTo('id', sessionId)
    try {
      await this.rdbStore.update(valueBucket, updatePredicates)
      if (notifyListRefresh) {
        setAppUiStateValue(AppStorageKeys.SESSION_LIST_REFRESH_AT, Date.now())
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to update session summary: ${JSON.stringify(error)}`)
    }
  }

  private scheduleLegacySummaryRepair(sessionIds: string[]): void {
    for (let i = 0; i < sessionIds.length; i++) {
      this.addUniqueSessionId(this.pendingLegacySummaryRepairIds, sessionIds[i])
    }
    if (this.pendingLegacySummaryRepairIds.length === 0 || this.legacySummaryRepairPromise !== null) {
      return
    }
    this.legacySummaryRepairPromise = this.runLegacySummaryRepairQueue()
    this.legacySummaryRepairPromise.finally(() => {
      this.legacySummaryRepairPromise = null
      if (this.pendingLegacySummaryRepairIds.length > 0) {
        this.scheduleLegacySummaryRepair([])
      }
    })
  }

  private async runLegacySummaryRepairQueue(): Promise<void> {
    let repaired = false
    while (this.pendingLegacySummaryRepairIds.length > 0) {
      const sessionId = this.pendingLegacySummaryRepairIds[0]
      this.pendingLegacySummaryRepairIds.splice(0, 1)
      if (sessionId === undefined || sessionId === '') {
        continue
      }
      await this.refreshSessionSummary(sessionId, false)
      repaired = true
    }
    if (repaired) {
      setAppUiStateValue(AppStorageKeys.SESSION_LIST_REFRESH_AT, Date.now())
    }
  }

	  private addUniqueSessionId(list: string[], sessionId: string): void {
	    if (sessionId === '') {
	      return
    }
    for (let i = 0; i < list.length; i++) {
      if (list[i] === sessionId) {
        return
      }
    }
	    list.push(sessionId)
	  }

	  // ============ 助手操作 ============

	  private async queryAssistantByIdNoWait(assistantId: string): Promise<Assistant | null> {
	    if (this.rdbStore === null || assistantId === '') {
	      return null
	    }
	    const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	    predicates.equalTo('id', assistantId)
	    try {
	      const resultSet = await this.rdbStore.query(predicates)
	      if (resultSet.goToNextRow()) {
	        const assistant = this.buildAssistantFromResultSet(resultSet)
	        resultSet.close()
	        return assistant
	      }
	      resultSet.close()
	    } catch (error) {
	      console.error('DatabaseService', `Failed to get assistant: ${JSON.stringify(error)}`)
	    }
	    return null
	  }

	  private async getNextAssistantSortOrder(): Promise<number> {
	    if (this.rdbStore === null) {
	      return 1
	    }
	    const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	    predicates.orderByDesc('sort_order')
	    try {
	      const resultSet = await this.rdbStore.query(predicates)
	      let nextSortOrder = 1
	      if (resultSet.goToNextRow()) {
	        nextSortOrder = resultSet.getLong(resultSet.getColumnIndex('sort_order')) + 1
	      }
	      resultSet.close()
	      return nextSortOrder <= 0 ? 1 : nextSortOrder
	    } catch (error) {
	      console.error('DatabaseService', `Failed to get next assistant sort order: ${JSON.stringify(error)}`)
	      return 1
	    }
	  }

	  async getAllAssistants(): Promise<Assistant[]> {
	    await this.waitForInitialization()
	    if (this.rdbStore === null) {
	      return []
	    }
	    const assistants: Assistant[] = []
	    const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	    predicates.orderByAsc('sort_order')
	    try {
	      const resultSet = await this.rdbStore.query(predicates)
	      while (resultSet.goToNextRow()) {
	        assistants.push(this.buildAssistantFromResultSet(resultSet))
	      }
	      resultSet.close()
	    } catch (error) {
	      console.error('DatabaseService', `Failed to get assistants: ${JSON.stringify(error)}`)
	    }
	    if (assistants.length === 0) {
	      const fallback = createDefaultAssistant()
	      await this.createAssistant(fallback)
	      assistants.push(fallback)
	    }
	    return assistants
	  }

	  async getAssistant(assistantId: string): Promise<Assistant | null> {
	    await this.waitForInitialization()
	    return await this.queryAssistantByIdNoWait(assistantId)
	  }

	  async createAssistant(assistant: Assistant): Promise<void> {
	    await this.waitForInitialization()
	    if (this.rdbStore === null) {
	      return
	    }
	    if (assistant.id === '') {
	      assistant.id = Date.now().toString() + Math.random().toString(36).substring(2, 9)
	    }
	    if (assistant.id === DEFAULT_ASSISTANT_ID) {
	      assistant.isDefault = true
	    } else if (assistant.sortOrder <= 0) {
	      assistant.sortOrder = await this.getNextAssistantSortOrder()
	    }
	    const now = Date.now()
	    if (assistant.createdAt <= 0) {
	      assistant.createdAt = now
	    }
	    assistant.updatedAt = now
	    try {
	      await this.rdbStore.insert(TableNames.ASSISTANTS, this.assistantToValueBucket(assistant))
	    } catch (error) {
	      console.error('DatabaseService', `Failed to create assistant: ${JSON.stringify(error)}`)
	    }
	  }

	  async saveAssistant(assistant: Assistant): Promise<void> {
	    await this.waitForInitialization()
	    if (this.rdbStore === null || assistant.id === '') {
	      return
	    }
	    if (assistant.id === DEFAULT_ASSISTANT_ID) {
	      assistant.isDefault = true
	    }
	    assistant.updatedAt = Date.now()
	    const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	    predicates.equalTo('id', assistant.id)
	    try {
	      const existing = await this.queryAssistantByIdNoWait(assistant.id)
	      if (existing === null) {
	        await this.rdbStore.insert(TableNames.ASSISTANTS, this.assistantToValueBucket(assistant))
	      } else {
	        await this.rdbStore.update(this.assistantToValueBucket(assistant, false), predicates)
	      }
	    } catch (error) {
	      console.error('DatabaseService', `Failed to save assistant: ${JSON.stringify(error)}`)
	    }
	  }

	  async deleteAssistant(assistantId: string): Promise<boolean> {
	    await this.waitForInitialization()
	    if (this.rdbStore === null || assistantId === '' || assistantId === DEFAULT_ASSISTANT_ID) {
	      return false
	    }
	    try {
	      const sessionValueBucket: relationalStore.ValuesBucket = {
	        assistant_id: DEFAULT_ASSISTANT_ID
	      }
	      const sessionPredicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
	      sessionPredicates.equalTo('assistant_id', assistantId)
	      await this.rdbStore.update(sessionValueBucket, sessionPredicates)

	      const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	      predicates.equalTo('id', assistantId)
	      await this.rdbStore.delete(predicates)
	      setAppUiStateValue(AppStorageKeys.SESSION_LIST_REFRESH_AT, Date.now())
	      return true
	    } catch (error) {
	      console.error('DatabaseService', `Failed to delete assistant: ${JSON.stringify(error)}`)
	      return false
	    }
	  }

	  async getAssistantSessionCount(assistantId: string): Promise<number> {
	    await this.waitForInitialization()
	    if (this.rdbStore === null || assistantId === '') {
	      return 0
	    }
	    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
	    predicates.equalTo('assistant_id', assistantId)
	    try {
	      const resultSet = await this.rdbStore.query(predicates)
	      let count = 0
	      while (resultSet.goToNextRow()) {
	        count++
	      }
	      resultSet.close()
	      return count
	    } catch (error) {
	      console.error('DatabaseService', `Failed to count assistant sessions: ${JSON.stringify(error)}`)
	      return 0
	    }
	  }

	  async saveAssistantSortOrders(assistants: Assistant[]): Promise<void> {
	    await this.waitForInitialization()
	    if (this.rdbStore === null) {
	      return
	    }
	    for (let i = 0; i < assistants.length; i++) {
	      const assistant = assistants[i]
	      const sortOrder = i
	      assistant.sortOrder = sortOrder
	      const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	      predicates.equalTo('id', assistant.id)
	      const valueBucket: relationalStore.ValuesBucket = {
	        sort_order: sortOrder
	      }
	      try {
	        await this.rdbStore.update(valueBucket, predicates)
	      } catch (error) {
	        console.error('DatabaseService', `Failed to save assistant order: ${JSON.stringify(error)}`)
	      }
	    }
	    setAppUiStateValue(AppStorageKeys.SESSION_LIST_REFRESH_AT, Date.now())
	  }

	  // ============ 会话操作 ============

  // 创建新会话
  async createSession(session: ChatSession): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      id: session.id,
	      title: session.title,
	      model_id: session.modelId,
	      provider_id: session.providerId,  // 使用会话的 providerId 字段
	      assistant_id: session.assistantId !== '' ? session.assistantId : DEFAULT_ASSISTANT_ID,
	      created_at: session.createdAt,
      updated_at: session.updatedAt,
      is_favorite: session.isFavorite ? 1 : 0,
      is_pinned: session.isPinned ? 1 : 0,
      pinned_at: session.pinnedAt,
      last_message_preview: session.lastMessagePreview,
      message_count: session.messageCount,
      draft_text: session.draftText,
      draft_annotations_json: session.draftAnnotations.length > 0 ? JSON.stringify(session.draftAnnotations) : '',
      draft_attachments_json: this.serializeDraftAttachments(session.draftAttachments),
      branch_group_id: session.branchGroupId,
      branch_index: session.branchIndex,
      branch_count: session.branchCount,
      branch_point_index: session.branchPointIndex,
      active_leaf_id: session.activeLeafId,
      conversation_goal: session.conversationGoal,
      reasoning_level: session.reasoningLevel,
      icon_category: session.iconCategory
    }
    try {
      await this.rdbStore.insert(TableNames.SESSIONS, valueBucket)
    } catch (error) {
      console.error('DatabaseService', `Failed to create session: ${JSON.stringify(error)}`)
    }
  }

  // 更新会话
  async updateSession(session: ChatSession): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
	      title: session.title,
	      model_id: session.modelId,
	      provider_id: session.providerId,
	      assistant_id: session.assistantId !== '' ? session.assistantId : DEFAULT_ASSISTANT_ID,
	      updated_at: Date.now(),
	      auto_archive_exempt: 0,
	      branch_group_id: session.branchGroupId,
	      branch_index: session.branchIndex,
	      branch_count: session.branchCount,
	      branch_point_index: session.branchPointIndex,
	      active_leaf_id: session.activeLeafId,
	      conversation_goal: session.conversationGoal,
	      reasoning_level: session.reasoningLevel,
	      icon_category: session.iconCategory
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', session.id)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update session: ${JSON.stringify(error)}`)
    }
  }

  private async addOpenAITransportColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(
        `ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN openai_transport TEXT DEFAULT 'chat_completions'`
      )
    } catch (error) {
      console.info('DatabaseService', 'openai_transport column may already exist')
    }
  }

  private async addProviderCustomHeadersColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN custom_headers_json TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'custom_headers_json column may already exist')
    }
  }

  private async addToolEventMetaColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.TOOL_EVENTS} ADD COLUMN tool_display_name TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'tool_display_name column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.TOOL_EVENTS} ADD COLUMN source_label TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'source_label column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.TOOL_EVENTS} ADD COLUMN source_type TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'source_type column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.TOOL_EVENTS} ADD COLUMN permission_level TEXT DEFAULT 'read'`)
    } catch (error) {
      console.info('DatabaseService', 'permission_level column may already exist')
    }
  }

  // 仅更新会话当前模型选择（不修改 updated_at，避免切模型时打乱会话排序）
  async updateSessionModelSelection(sessionId: string, modelId: string, providerId: string,
    reasoningLevel: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null || sessionId === '') {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      model_id: modelId,
      provider_id: providerId,
      reasoning_level: reasoningLevel
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update session model selection: ${JSON.stringify(error)}`)
    }
  }

  // 仅更新会话标题与图标分类（不修改 updated_at，避免改变会话时间排序）
  async updateSessionTitle(sessionId: string, title: string, iconCategory?: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = iconCategory !== undefined
      ? { title: title, icon_category: iconCategory }
      : { title: title }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update session title: ${JSON.stringify(error)}`)
    }
  }

  // 仅更新会话图标分类（不改动标题与 updated_at）
  async updateSessionIconCategory(sessionId: string, iconCategory: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null || sessionId === '') {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      icon_category: iconCategory
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update session icon category: ${JSON.stringify(error)}`)
    }
  }

  // 仅更新会话持久目标；目标变化不应改变会话排序。
  async updateSessionConversationGoal(sessionId: string, conversationGoal: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null || sessionId === '') {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      conversation_goal: conversationGoal
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update conversation goal: ${JSON.stringify(error)}`)
    }
  }

  async updateSessionBranchInfo(
    sessionId: string,
    branchGroupId: string,
    branchIndex: number,
    branchCount: number,
    branchPointIndex: number
  ): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null || sessionId === '') {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      branch_group_id: branchGroupId,
      branch_index: branchIndex,
      branch_count: branchCount,
      branch_point_index: branchPointIndex
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
      setAppUiStateValue(AppStorageKeys.SESSION_LIST_REFRESH_AT, Date.now())
    } catch (error) {
      console.error('DatabaseService', `Failed to update session branch info: ${JSON.stringify(error)}`)
    }
  }

  // 更新会话当前活跃叶子消息 ID（用于消息级对话树版本切换）
  async updateSessionActiveLeaf(sessionId: string, activeLeafId: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null || sessionId === '') {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      active_leaf_id: activeLeafId
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update session active leaf: ${JSON.stringify(error)}`)
    }
  }

  // 更新会话上下文压缩状态（compact 工具执行后写入；传空摘要表示清除压缩）
  async updateSessionContextCompaction(
    sessionId: string,
    contextSummary: string,
    contextSummaryAnchorId: string,
    contextSummaryUpdatedAt: number,
    contextCompactCount: number,
    throughToolCallId: string = ''
  ): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null || sessionId === '') {
      throw new Error('Cannot save compaction without a session database')
    }
    const valueBucket: relationalStore.ValuesBucket = {
      context_summary: contextSummary,
      context_summary_anchor_id: contextSummaryAnchorId,
      context_summary_through_tool_call_id: throughToolCallId,
      context_summary_updated_at: contextSummaryUpdatedAt,
      context_compact_count: contextCompactCount
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    if (await this.rdbStore.update(valueBucket, predicates) === 0) {
      throw new Error('Compaction session no longer exists')
    }
  }

  async updateSessionDraft(sessionId: string, draftText: string, draftAttachments: MessageAttachment[],
    annotations: ReplyAnnotation[] = []): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null || sessionId === '') {
      return
    }

    try {
      await this.rdbStore.executeSql(`
        UPDATE ${TableNames.SESSIONS} SET draft_text = ?, draft_attachments_json = ?, draft_annotations_json = ?,
          title = CASE WHEN COALESCE(message_count, 0) = 0 THEN ? ELSE title END,
          last_message_preview = CASE WHEN COALESCE(message_count, 0) = 0 THEN ? ELSE last_message_preview END,
          updated_at = CASE WHEN COALESCE(message_count, 0) = 0 THEN ? ELSE updated_at END
        WHERE id = ?`, [
        draftText, this.serializeDraftAttachments(draftAttachments), annotations.length > 0 ? JSON.stringify(annotations) : '',
        this.buildDraftTitle(draftText), this.buildDraftPreview(draftText, draftAttachments), Date.now(), sessionId
      ])
      setAppUiStateValue(AppStorageKeys.SESSION_LIST_REFRESH_AT, Date.now())
    } catch (error) {
      console.error('DatabaseService', `Failed to update session draft: ${JSON.stringify(error)}`)
    }
  }
  async toggleSessionFavorite(sessionId: string): Promise<boolean> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return false
    }

    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      if (!resultSet.goToNextRow()) {
        resultSet.close()
        return false
      }
      let currentValue = false
      try {
        currentValue = resultSet.getLong(resultSet.getColumnIndex('is_favorite')) === 1
      } catch (e) {
        currentValue = false
      }
      resultSet.close()

      const nextValue = !currentValue
      const valueBucket: relationalStore.ValuesBucket = {
        is_favorite: nextValue ? 1 : 0,
        auto_archive_exempt: nextValue ? 0 : 1
      }
      await this.rdbStore.update(valueBucket, predicates)
      return nextValue
    } catch (error) {
      console.error('DatabaseService', `Failed to toggle session favorite: ${JSON.stringify(error)}`)
      return false
    }
  }

  async toggleSessionPinned(sessionId: string): Promise<boolean> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return false
    }

    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      if (!resultSet.goToNextRow()) {
        resultSet.close()
        return false
      }
      const currentValue = this.safeGetLong(resultSet, 'is_pinned', 0) === 1
      resultSet.close()

      const nextValue = !currentValue
      const valueBucket: relationalStore.ValuesBucket = {
        is_pinned: nextValue ? 1 : 0,
        pinned_at: nextValue ? Date.now() : 0
      }
      await this.rdbStore.update(valueBucket, predicates)
      return nextValue
    } catch (error) {
      console.error('DatabaseService', `Failed to toggle session pinned: ${JSON.stringify(error)}`)
      return false
    }
  }

  // 自动归档超过未活跃期限的会话（跳过已归档、手动取消归档豁免及指定排除中的活跃会话）
  async archiveExpiredSessions(cutoffTimestamp: number, excludeSessionIds: string[] = []): Promise<number> {
    await this.waitForInitialization()
    if (this.rdbStore === null || !Number.isFinite(cutoffTimestamp) || cutoffTimestamp <= 0) {
      return 0
    }
    const excludedSet = new Set<string>()
    for (let i = 0; i < excludeSessionIds.length; i++) {
      const id = excludeSessionIds[i]
      if (id !== '') {
        excludedSet.add(id)
      }
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('is_favorite', 0)
    predicates.equalTo('is_pinned', 0)
    predicates.equalTo('auto_archive_exempt', 0)
    predicates.greaterThan('updated_at', 0)
    predicates.lessThanOrEqualTo('updated_at', Math.floor(cutoffTimestamp))
    const candidateIds: string[] = []
    try {
      const resultSet = await this.rdbStore.query(predicates, ['id'])
      while (resultSet.goToNextRow()) {
        const id = resultSet.getString(resultSet.getColumnIndex('id'))
        if (id !== '' && !excludedSet.has(id)) {
          candidateIds.push(id)
        }
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to query expired sessions for auto-archive: ${JSON.stringify(error)}`)
      return 0
    }
    if (candidateIds.length === 0) {
      return 0
    }
    let archivedCount = 0
    const updateValues: relationalStore.ValuesBucket = {
      is_favorite: 1
    }
    for (let i = 0; i < candidateIds.length; i++) {
      const updatePredicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
      updatePredicates.equalTo('id', candidateIds[i])
      try {
        const affected = await this.rdbStore.update(updateValues, updatePredicates)
        if (affected > 0) {
          archivedCount += affected
        }
      } catch (error) {
        console.error('DatabaseService', `Failed to auto-archive session ${candidateIds[i]}: ${JSON.stringify(error)}`)
      }
    }
    return archivedCount
  }

  // 更新会话时间戳（用于导入时恢复原始时间）
  async updateSessionTimestamps(sessionId: string, createdAt: number, updatedAt: number): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      created_at: createdAt,
      updated_at: updatedAt
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update session timestamps: ${JSON.stringify(error)}`)
    }
  }

  private appendUniqueAttachmentFilePath(filePaths: string[], filePath: string): void {
    const normalizedPath = filePath.trim()
    if (normalizedPath !== '' && filePaths.indexOf(normalizedPath) < 0) {
      filePaths.push(normalizedPath)
    }
  }

  private collectAttachmentsFromResponseTimeline(raw: string): MessageAttachment[] {
    const attachments: MessageAttachment[] = []
    if (raw === '') {
      return attachments
    }
    const segments = this.parseResponseTimeline(raw)
    for (let i = 0; i < segments.length; i++) {
      for (let j = 0; j < segments[i].attachments.length; j++) {
        attachments.push(segments[i].attachments[j])
      }
    }
    return attachments
  }

  private async collectSessionAttachmentFilePaths(
    store: relationalStore.RdbStore,
    sessionId: string
  ): Promise<string[]> {
    const filePaths: string[] = []
    const attachmentResultSet = await store.querySql(
      `SELECT a.file_path AS file_path
       FROM ${TableNames.ATTACHMENTS} a
       INNER JOIN ${TableNames.MESSAGES} m ON m.id = a.message_id
       WHERE m.session_id = ?`,
      [sessionId]
    )
    try {
      while (attachmentResultSet.goToNextRow()) {
        this.appendUniqueAttachmentFilePath(
          filePaths,
          attachmentResultSet.getString(attachmentResultSet.getColumnIndex('file_path'))
        )
      }
    } finally {
      attachmentResultSet.close()
    }

    const timelineResultSet = await store.querySql(
      `SELECT response_timeline_json FROM ${TableNames.MESSAGES}
       WHERE session_id = ? AND COALESCE(response_timeline_json, '') <> ''`,
      [sessionId]
    )
    try {
      while (timelineResultSet.goToNextRow()) {
        const timelineAttachments = this.collectAttachmentsFromResponseTimeline(
          timelineResultSet.getString(timelineResultSet.getColumnIndex('response_timeline_json')) || ''
        )
        for (let i = 0; i < timelineAttachments.length; i++) {
          this.appendUniqueAttachmentFilePath(filePaths, timelineAttachments[i].filePath)
        }
      }
    } finally {
      timelineResultSet.close()
    }

    const sessionResultSet = await store.querySql(
      `SELECT draft_attachments_json FROM ${TableNames.SESSIONS} WHERE id = ?`,
      [sessionId]
    )
    try {
      if (sessionResultSet.goToNextRow()) {
        const draftAttachments = this.parseDraftAttachments(
          sessionResultSet.getString(sessionResultSet.getColumnIndex('draft_attachments_json')) || ''
        )
        for (let i = 0; i < draftAttachments.length; i++) {
          this.appendUniqueAttachmentFilePath(filePaths, draftAttachments[i].filePath)
        }
      }
    } finally {
      sessionResultSet.close()
    }

    // 运行中的工具产物可能已写入沙箱并注册，但消息还没来得及落库；也纳入本次清理。
    const registeredAttachments = getDocumentAttachmentRegistryService().listAttachments(sessionId)
    for (let i = 0; i < registeredAttachments.length; i++) {
      this.appendUniqueAttachmentFilePath(filePaths, registeredAttachments[i].filePath)
    }
    return filePaths
  }

  private async collectMessageDeletionAttachmentSnapshot(
    store: relationalStore.RdbStore,
    messageIds: string[]
  ): Promise<MessageDeletionAttachmentSnapshot> {
    const snapshot = new MessageDeletionAttachmentSnapshot()
    for (let i = 0; i < messageIds.length; i++) {
      const sessionId = await this.getMessageSessionId(messageIds[i])
      this.addUniqueSessionId(snapshot.sessionIds, sessionId)

      const resultSet = await store.querySql(
        `SELECT id, file_path FROM ${TableNames.ATTACHMENTS} WHERE message_id = ?`,
        [messageIds[i]]
      )
      try {
        while (resultSet.goToNextRow()) {
          const attachmentId = resultSet.getString(resultSet.getColumnIndex('id')).trim()
          const filePath = resultSet.getString(resultSet.getColumnIndex('file_path')).trim()
          this.appendUniqueAttachmentFilePath(snapshot.filePaths, filePath)
          if (sessionId !== '' && attachmentId !== '') {
            snapshot.registryRemovals.push(new AttachmentRegistryRemoval(sessionId, attachmentId))
          }
        }
      } finally {
        resultSet.close()
      }

      const timelineResultSet = await store.querySql(
        `SELECT response_timeline_json FROM ${TableNames.MESSAGES}
         WHERE id = ? AND COALESCE(response_timeline_json, '') <> ''`,
        [messageIds[i]]
      )
      try {
        if (timelineResultSet.goToNextRow()) {
          const timelineAttachments = this.collectAttachmentsFromResponseTimeline(
            timelineResultSet.getString(timelineResultSet.getColumnIndex('response_timeline_json')) || ''
          )
          for (let j = 0; j < timelineAttachments.length; j++) {
            const attachmentId = timelineAttachments[j].id.trim()
            const filePath = timelineAttachments[j].filePath.trim()
            this.appendUniqueAttachmentFilePath(snapshot.filePaths, filePath)
            if (sessionId !== '' && attachmentId !== '') {
              snapshot.registryRemovals.push(new AttachmentRegistryRemoval(sessionId, attachmentId))
            }
          }
        }
      } finally {
        timelineResultSet.close()
      }
    }
    return snapshot
  }

  private async collectPersistedAttachmentFilePaths(store: relationalStore.RdbStore): Promise<string[]> {
    const filePaths: string[] = []
    const attachmentResultSet = await store.querySql(
      `SELECT a.file_path AS file_path
       FROM ${TableNames.ATTACHMENTS} a
       INNER JOIN ${TableNames.MESSAGES} m ON m.id = a.message_id
       INNER JOIN ${TableNames.SESSIONS} s ON s.id = m.session_id`
    )
    try {
      while (attachmentResultSet.goToNextRow()) {
        this.appendUniqueAttachmentFilePath(
          filePaths,
          attachmentResultSet.getString(attachmentResultSet.getColumnIndex('file_path'))
        )
      }
    } finally {
      attachmentResultSet.close()
    }

    const sessionResultSet = await store.querySql(
      `SELECT draft_attachments_json FROM ${TableNames.SESSIONS} WHERE draft_attachments_json <> ''`
    )
    try {
      while (sessionResultSet.goToNextRow()) {
        const draftAttachments = this.parseDraftAttachments(
          sessionResultSet.getString(sessionResultSet.getColumnIndex('draft_attachments_json')) || ''
        )
        for (let i = 0; i < draftAttachments.length; i++) {
          this.appendUniqueAttachmentFilePath(filePaths, draftAttachments[i].filePath)
        }
      }
    } finally {
      sessionResultSet.close()
    }

    const timelineResultSet = await store.querySql(
      `SELECT m.response_timeline_json AS response_timeline_json
       FROM ${TableNames.MESSAGES} m
       INNER JOIN ${TableNames.SESSIONS} s ON s.id = m.session_id
       WHERE COALESCE(m.response_timeline_json, '') <> ''`
    )
    try {
      const timelineIdx = timelineResultSet.getColumnIndex('response_timeline_json')
      while (timelineResultSet.goToNextRow()) {
        const timelineAttachments = this.collectAttachmentsFromResponseTimeline(
          timelineResultSet.getString(timelineIdx) || ''
        )
        for (let i = 0; i < timelineAttachments.length; i++) {
          this.appendUniqueAttachmentFilePath(filePaths, timelineAttachments[i].filePath)
        }
      }
    } finally {
      timelineResultSet.close()
    }
    return filePaths
  }

  private async deleteLegacyOrphanedConversationRecords(store: relationalStore.RdbStore): Promise<void> {
    let transactionStarted = false
    try {
      store.beginTransaction()
      transactionStarted = true
      await store.executeSql(
        `DELETE FROM ${TableNames.ATTACHMENTS}
         WHERE NOT EXISTS (
           SELECT 1
           FROM ${TableNames.MESSAGES} m
           INNER JOIN ${TableNames.SESSIONS} s ON s.id = m.session_id
           WHERE m.id = ${TableNames.ATTACHMENTS}.message_id
         )`
      )
      await store.executeSql(
        `DELETE FROM ${TableNames.TOOL_EVENTS}
         WHERE NOT EXISTS (
           SELECT 1 FROM ${TableNames.SESSIONS} s
           WHERE s.id = ${TableNames.TOOL_EVENTS}.session_id
         )
         OR (
           COALESCE(${TableNames.TOOL_EVENTS}.message_id, '') <> ''
           AND NOT EXISTS (
             SELECT 1 FROM ${TableNames.MESSAGES} m
             WHERE m.id = ${TableNames.TOOL_EVENTS}.message_id
           )
         )`
      )
      store.commit()
      transactionStarted = false
    } catch (error) {
      if (transactionStarted) {
        try {
          store.rollBack()
        } catch (rollbackError) {
          console.error('DatabaseService', `Failed to roll back orphan cleanup: ${JSON.stringify(rollbackError)}`)
        }
      }
      throw new Error(toErrorDetail(error as Object))
    }
  }

  private async isPersistedAttachmentFilePathReferenced(
    store: relationalStore.RdbStore,
    filePath: string
  ): Promise<boolean> {
    const normalizedPath = filePath.trim()
    if (normalizedPath === '') {
      return false
    }

    const attachmentResultSet = await store.querySql(
      `SELECT a.id AS id
       FROM ${TableNames.ATTACHMENTS} a
       INNER JOIN ${TableNames.MESSAGES} m ON m.id = a.message_id
       INNER JOIN ${TableNames.SESSIONS} s ON s.id = m.session_id
       WHERE a.file_path = ?
       LIMIT 1`,
      [normalizedPath]
    )
    try {
      if (attachmentResultSet.goToNextRow()) {
        return true
      }
    } finally {
      attachmentResultSet.close()
    }

    const sessionResultSet = await store.querySql(
      `SELECT draft_attachments_json FROM ${TableNames.SESSIONS} WHERE draft_attachments_json <> ''`
    )
    try {
      while (sessionResultSet.goToNextRow()) {
        const draftAttachments = this.parseDraftAttachments(
          sessionResultSet.getString(sessionResultSet.getColumnIndex('draft_attachments_json')) || ''
        )
        for (let i = 0; i < draftAttachments.length; i++) {
          if (draftAttachments[i].filePath.trim() === normalizedPath) {
            return true
          }
        }
      }
    } finally {
      sessionResultSet.close()
    }

    const timelineResultSet = await store.querySql(
      `SELECT m.response_timeline_json AS response_timeline_json
       FROM ${TableNames.MESSAGES} m
       INNER JOIN ${TableNames.SESSIONS} s ON s.id = m.session_id
       WHERE COALESCE(m.response_timeline_json, '') <> ''`
    )
    try {
      const timelineIdx = timelineResultSet.getColumnIndex('response_timeline_json')
      while (timelineResultSet.goToNextRow()) {
        const timelineAttachments = this.collectAttachmentsFromResponseTimeline(
          timelineResultSet.getString(timelineIdx) || ''
        )
        for (let i = 0; i < timelineAttachments.length; i++) {
          if (timelineAttachments[i].filePath.trim() === normalizedPath) {
            return true
          }
        }
      }
    } finally {
      timelineResultSet.close()
    }
    return false
  }

  private isRegisteredAttachmentFilePath(filePath: string): boolean {
    const normalizedPath = filePath.trim()
    if (normalizedPath === '') {
      return false
    }
    const registeredFilePaths = getDocumentAttachmentRegistryService().listAllFilePaths()
    for (let i = 0; i < registeredFilePaths.length; i++) {
      if (registeredFilePaths[i].trim() === normalizedPath) {
        return true
      }
    }
    return false
  }

  private async deleteUnreferencedAttachmentFiles(
    store: relationalStore.RdbStore,
    candidateFilePaths: string[]
  ): Promise<void> {
    if (candidateFilePaths.length === 0) {
      return
    }
    const referencedFilePaths = await this.collectPersistedAttachmentFilePaths(store)
    const registeredFilePaths = getDocumentAttachmentRegistryService().listAllFilePaths()
    for (let i = 0; i < registeredFilePaths.length; i++) {
      this.appendUniqueAttachmentFilePath(referencedFilePaths, registeredFilePaths[i])
    }
    const attachmentStorage = getAttachmentStorageService()
    for (let i = 0; i < candidateFilePaths.length; i++) {
      const filePath = candidateFilePaths[i]
      if (referencedFilePaths.indexOf(filePath) >= 0) {
        continue
      }
      const deleted = await attachmentStorage.deleteAttachment(filePath)
      if (!deleted) {
        console.warn('DatabaseService', `Session attachment file was not deleted: ${filePath}`)
      }
    }
  }

  // 原子删除会话的附件记录、工具事件、消息和会话；提交后清理无剩余引用的沙箱文件
  async deleteSession(sessionId: string): Promise<boolean> {
    await this.waitForInitialization()
    const store = this.rdbStore
    const normalizedSessionId = sessionId.trim()
    if (store === null || normalizedSessionId === '') {
      return false
    }
    const workspace = getPythonWorkspaceService()
    try {
      // 删除与同一会话的 Python 执行、工作区回写和产物注册共用一条队列。
      // 已经开始的调用先完成；删除提交后 tombstone 会阻止排队中的旧调用重新创建文件。
      return await workspace.runSessionExclusive(normalizedSessionId, async (): Promise<boolean> =>
        await this.deleteSessionInsideWorkspaceLock(store, workspace, normalizedSessionId))
    } catch (error) {
      console.error('DatabaseService', `Failed to coordinate session deletion: ${JSON.stringify(error)}`)
      return false
    }
  }

  private async deleteSessionInsideWorkspaceLock(store: relationalStore.RdbStore,
    workspace: PythonWorkspaceService, sessionId: string): Promise<boolean> {
    let candidateFilePaths: string[] = []
    let transactionStarted = false
    try {
      store.beginTransaction()
      transactionStarted = true
      candidateFilePaths = await this.collectSessionAttachmentFilePaths(store, sessionId)

      await store.executeSql(
        `DELETE FROM ${TableNames.ATTACHMENTS}
         WHERE message_id IN (SELECT id FROM ${TableNames.MESSAGES} WHERE session_id = ?)`,
        [sessionId]
      )
      await store.executeSql(
        `DELETE FROM ${TableNames.TOOL_EVENTS}
         WHERE session_id = ?
            OR message_id IN (SELECT id FROM ${TableNames.MESSAGES} WHERE session_id = ?)`,
        [sessionId, sessionId]
      )

      const messagePredicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
      messagePredicates.equalTo('session_id', sessionId)
      await store.delete(messagePredicates)

      const sessionPredicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
      sessionPredicates.equalTo('id', sessionId)
      await store.delete(sessionPredicates)
      store.commit()
      transactionStarted = false
    } catch (error) {
      if (transactionStarted) {
        try {
          store.rollBack()
        } catch (rollbackError) {
          console.error('DatabaseService', `Failed to roll back session deletion: ${JSON.stringify(rollbackError)}`)
        }
      }
      console.error('DatabaseService', `Failed to delete session: ${JSON.stringify(error)}`)
      return false
    }

    getDocumentAttachmentRegistryService().clearSession(sessionId)
    try {
      await getBuiltinBrowserManager().forgetSession(sessionId)
    } catch (error) {
      console.error('DatabaseService', `Failed to clean session browser state: ${JSON.stringify(error)}`)
    }
    try {
      await this.deleteUnreferencedAttachmentFiles(store, candidateFilePaths)
    } catch (error) {
      // 数据库记录已经成功提交。文件清理失败时保留孤儿文件，不能回滚成损坏的数据库引用。
      console.error('DatabaseService', `Failed to clean session attachment files: ${JSON.stringify(error)}`)
    }
    try {
      workspace.completeSessionDeletion(sessionId)
    } catch (error) {
      console.error('DatabaseService', `Failed to clean Python workspace: ${JSON.stringify(error)}`)
    }
    return true
  }

  async cleanupOrphanedAttachmentCache(): Promise<AttachmentCacheCleanupResult> {
    await this.waitForInitialization()
    const store = this.rdbStore
    if (store === null) {
      throw new Error('数据库尚未就绪')
    }

    const attachmentStorage = getAttachmentStorageService()
    if (!attachmentStorage.isReady()) {
      throw new Error('附件存储尚未就绪')
    }

    const cleanupStartedAt = Date.now()
    // 先固定扫描范围；扫描之后新创建的文件不会被本轮清理选中。
    const storedFilePaths = attachmentStorage.listManagedAttachmentFiles()
    await this.deleteLegacyOrphanedConversationRecords(store)

    const result = new AttachmentCacheCleanupResult()
    result.scannedFiles = storedFilePaths.length
    for (let i = 0; i < storedFilePaths.length; i++) {
      const filePath = storedFilePaths[i]
      // 防止误删刚生成、但附件记录尚未落库的图片或普通文件。
      if (!attachmentStorage.isOldEnoughForCacheCleanup(filePath, cleanupStartedAt)) {
        continue
      }
      // 每个文件都在实际 unlink 前重新查询持久化引用；查询完成后再同步检查运行时注册表，
      // 覆盖 Python 工具已生成产物但消息尚未落库的窗口。
      if (await this.isPersistedAttachmentFilePathReferenced(store, filePath) ||
        this.isRegisteredAttachmentFilePath(filePath)) {
        continue
      }
      let fileSize = 0
      try {
        fileSize = fileIo.statSync(filePath).size
      } catch (_statErr) {
      }
      if (await attachmentStorage.deleteAttachment(filePath)) {
        result.deletedFiles++
        result.freedBytes += fileSize
      } else {
        result.failedFiles++
      }
    }
    try {
      const sessions = await this.getAllSessions(false)
      const sessionIds: string[] = []
      for (let i = 0; i < sessions.length; i++) {
        sessionIds.push(sessions[i].id)
      }
      const workspaceResult = getPythonWorkspaceService()
        .cleanupOrphanedWorkspaces(sessionIds, cleanupStartedAt)
      result.scannedFiles += workspaceResult.scannedFiles
      result.deletedFiles += workspaceResult.deletedFiles
      result.failedFiles += workspaceResult.failedFiles
      result.freedBytes += workspaceResult.freedBytes
    } catch (error) {
      console.error('DatabaseService', `Failed to clean Python workspace cache: ${JSON.stringify(error)}`)
      result.failedFiles++
    }
    return result
  }

  async estimateOrphanedCacheBytes(): Promise<OrphanedCacheSizeEstimate> {
    const estimate = new OrphanedCacheSizeEstimate()
    try {
      await this.waitForInitialization()
      const store = this.rdbStore
      const attachmentStorage = getAttachmentStorageService()
      const asOfMs = Date.now()
      if (store !== null && attachmentStorage.isReady()) {
        const storedFilePaths = attachmentStorage.listManagedAttachmentFiles()
        if (storedFilePaths.length > 0) {
          const referencedPaths = await this.collectAllReferencedAttachmentFilePaths(store)
          for (let i = 0; i < storedFilePaths.length; i++) {
            const filePath = storedFilePaths[i]
            if (!attachmentStorage.isOldEnoughForCacheCleanup(filePath, asOfMs)) {
              continue
            }
            const normalizedPath = filePath.trim()
            if (referencedPaths.has(normalizedPath) || this.isRegisteredAttachmentFilePath(filePath)) {
              continue
            }
            try {
              estimate.attachmentBytes += fileIo.statSync(filePath).size
            } catch (_statErr) {
            }
          }
        }
      }
      const sessions = await this.getAllSessions(false)
      const sessionIds: string[] = []
      for (let i = 0; i < sessions.length; i++) {
        sessionIds.push(sessions[i].id)
      }
      estimate.workspaceBytes = getPythonWorkspaceService().estimateOrphanedWorkspacesBytes(sessionIds, asOfMs)
    } catch (error) {
      console.warn('DatabaseService', `Failed to estimate orphaned cache bytes: ${JSON.stringify(error)}`)
    }
    return estimate
  }

  private async collectAllReferencedAttachmentFilePaths(store: relationalStore.RdbStore): Promise<Set<string>> {
    const referenced = new Set<string>()
    const attachmentResultSet = await store.querySql(
      `SELECT DISTINCT a.file_path AS file_path
       FROM ${TableNames.ATTACHMENTS} a
       INNER JOIN ${TableNames.MESSAGES} m ON m.id = a.message_id
       INNER JOIN ${TableNames.SESSIONS} s ON s.id = m.session_id
       WHERE COALESCE(a.file_path, '') <> ''`
    )
    try {
      const pathIdx = attachmentResultSet.getColumnIndex('file_path')
      while (attachmentResultSet.goToNextRow()) {
        const path = (attachmentResultSet.getString(pathIdx) || '').trim()
        if (path !== '') {
          referenced.add(path)
        }
      }
    } finally {
      attachmentResultSet.close()
    }

    const sessionResultSet = await store.querySql(
      `SELECT draft_attachments_json FROM ${TableNames.SESSIONS} WHERE draft_attachments_json <> ''`
    )
    try {
      const draftIdx = sessionResultSet.getColumnIndex('draft_attachments_json')
      while (sessionResultSet.goToNextRow()) {
        const draftAttachments = this.parseDraftAttachments(sessionResultSet.getString(draftIdx) || '')
        for (let i = 0; i < draftAttachments.length; i++) {
          const path = draftAttachments[i].filePath.trim()
          if (path !== '') {
            referenced.add(path)
          }
        }
      }
    } finally {
      sessionResultSet.close()
    }

    const timelineResultSet = await store.querySql(
      `SELECT m.response_timeline_json AS response_timeline_json
       FROM ${TableNames.MESSAGES} m
       INNER JOIN ${TableNames.SESSIONS} s ON s.id = m.session_id
       WHERE COALESCE(m.response_timeline_json, '') <> ''`
    )
    try {
      const timelineIdx = timelineResultSet.getColumnIndex('response_timeline_json')
      while (timelineResultSet.goToNextRow()) {
        const timelineAttachments = this.collectAttachmentsFromResponseTimeline(
          timelineResultSet.getString(timelineIdx) || ''
        )
        for (let i = 0; i < timelineAttachments.length; i++) {
          const path = timelineAttachments[i].filePath.trim()
          if (path !== '') {
            referenced.add(path)
          }
        }
      }
    } finally {
      timelineResultSet.close()
    }
    return referenced
  }

  // 获取所有会话
  async getAllSessions(repairLegacySummary: boolean = true): Promise<ChatSession[]> {
    try {
      await this.waitForInitialization()
    } catch (error) {
      console.error('DatabaseService', `Failed to wait for database initialization: ${JSON.stringify(error)}`)
      return []
    }
    if (this.rdbStore === null) {
      return []
    }
    const sessions: ChatSession[] = []
    const legacySummaryRepairIds: string[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.orderByDesc('updated_at')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        // 获取 provider_id 列索引，兼容旧数据库（可能不存在该列）
	        let providerId = ''
	        try {
	          const providerIdIndex = resultSet.getColumnIndex('provider_id')
	          if (providerIdIndex >= 0) {
	            providerId = resultSet.getString(providerIdIndex)
	          }
	        } catch (e) {
	          // 列不存在，使用默认值
	        }
	        const assistantId = this.safeGetString(resultSet, 'assistant_id', DEFAULT_ASSISTANT_ID)

	        const session = new ChatSession(
	          resultSet.getString(resultSet.getColumnIndex('id')),
	          resultSet.getString(resultSet.getColumnIndex('title')),
	          resultSet.getString(resultSet.getColumnIndex('model_id')),
	          providerId,
	          assistantId !== '' ? assistantId : DEFAULT_ASSISTANT_ID
	        )
        session.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'))
        session.updatedAt = resultSet.getLong(resultSet.getColumnIndex('updated_at'))
        try {
          session.isFavorite = resultSet.getLong(resultSet.getColumnIndex('is_favorite')) === 1
        } catch (e) {
          session.isFavorite = false
        }
        try {
          session.lastMessagePreview = resultSet.getString(resultSet.getColumnIndex('last_message_preview')) || ''
        } catch (e) {
          session.lastMessagePreview = ''
        }
        try {
          session.messageCount = resultSet.getLong(resultSet.getColumnIndex('message_count'))
        } catch (e) {
          session.messageCount = 0
        }
        try {
          session.draftText = resultSet.getString(resultSet.getColumnIndex('draft_text')) || ''
        } catch (e) {
          session.draftText = ''
        }
        try {
          session.draftAttachments = this.parseDraftAttachments(
            resultSet.getString(resultSet.getColumnIndex('draft_attachments_json')) || ''
          )
        } catch (e) {
          session.draftAttachments = []
        }
        session.draftAnnotations = parseReplyAnnotations(this.safeGetString(resultSet, 'draft_annotations_json'))
        session.branchGroupId = this.safeGetString(resultSet, 'branch_group_id')
        session.branchIndex = this.safeGetLong(resultSet, 'branch_index', 0)
        session.branchCount = this.safeGetLong(resultSet, 'branch_count', 1)
        session.branchPointIndex = this.safeGetLong(resultSet, 'branch_point_index', -1)
        session.activeLeafId = this.safeGetString(resultSet, 'active_leaf_id')
        session.conversationGoal = this.safeGetString(resultSet, 'conversation_goal')
        session.reasoningLevel = this.safeGetString(resultSet, 'reasoning_level')
        session.iconCategory = this.safeGetString(resultSet, 'icon_category')
        session.isPinned = this.safeGetLong(resultSet, 'is_pinned', 0) === 1
        session.pinnedAt = this.safeGetLong(resultSet, 'pinned_at', 0)
        sessions.push(session)
      }
      resultSet.close()

      if (repairLegacySummary && !this.assistantSummaryRepairScheduled) {
        this.assistantSummaryRepairScheduled = true
        // 旧版本可能把最后一条用户消息写进摘要。首次加载时统一在后台按最近的
        // AI 回复重建一次，避免阻塞首页首屏；本次运行中新写入的数据已走新逻辑。
        for (let i = 0; i < sessions.length; i++) {
          if (sessions[i].messageCount > 0 ||
            (sessions[i].lastMessagePreview === '' && sessions[i].updatedAt > sessions[i].createdAt)) {
            this.addUniqueSessionId(legacySummaryRepairIds, sessions[i].id)
          }
        }
        this.scheduleLegacySummaryRepair(legacySummaryRepairIds)
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to get sessions: ${JSON.stringify(error)}`)
    }
    return sessions
  }

  // 获取单个会话
  async getSession(sessionId: string): Promise<ChatSession | null> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return null
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      if (resultSet.goToNextRow()) {
        // 获取 provider_id 列索引，兼容旧数据库（可能不存在该列）
	        let providerId = ''
	        try {
	          const providerIdIndex = resultSet.getColumnIndex('provider_id')
	          if (providerIdIndex >= 0) {
	            providerId = resultSet.getString(providerIdIndex)
	          }
	        } catch (e) {
	          // 列不存在，使用默认值
	        }
	        const assistantId = this.safeGetString(resultSet, 'assistant_id', DEFAULT_ASSISTANT_ID)

	        const session = new ChatSession(
	          resultSet.getString(resultSet.getColumnIndex('id')),
	          resultSet.getString(resultSet.getColumnIndex('title')),
	          resultSet.getString(resultSet.getColumnIndex('model_id')),
	          providerId,
	          assistantId !== '' ? assistantId : DEFAULT_ASSISTANT_ID
	        )
        session.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'))
        session.updatedAt = resultSet.getLong(resultSet.getColumnIndex('updated_at'))
        try {
          session.isFavorite = resultSet.getLong(resultSet.getColumnIndex('is_favorite')) === 1
        } catch (e) {
          session.isFavorite = false
        }
        try {
          session.lastMessagePreview = resultSet.getString(resultSet.getColumnIndex('last_message_preview')) || ''
        } catch (e) {
          session.lastMessagePreview = ''
        }
        try {
          session.messageCount = resultSet.getLong(resultSet.getColumnIndex('message_count'))
        } catch (e) {
          session.messageCount = 0
        }
        try {
          session.draftText = resultSet.getString(resultSet.getColumnIndex('draft_text')) || ''
        } catch (e) {
          session.draftText = ''
        }
        try {
          session.draftAttachments = this.parseDraftAttachments(
            resultSet.getString(resultSet.getColumnIndex('draft_attachments_json')) || ''
          )
        } catch (e) {
          session.draftAttachments = []
        }
        session.draftAnnotations = parseReplyAnnotations(this.safeGetString(resultSet, 'draft_annotations_json'))
        session.branchGroupId = this.safeGetString(resultSet, 'branch_group_id')
        session.branchIndex = this.safeGetLong(resultSet, 'branch_index', 0)
        session.branchCount = this.safeGetLong(resultSet, 'branch_count', 1)
        session.branchPointIndex = this.safeGetLong(resultSet, 'branch_point_index', -1)
        session.activeLeafId = this.safeGetString(resultSet, 'active_leaf_id')
        session.conversationGoal = this.safeGetString(resultSet, 'conversation_goal')
        session.reasoningLevel = this.safeGetString(resultSet, 'reasoning_level')
        session.iconCategory = this.safeGetString(resultSet, 'icon_category')
        session.isPinned = this.safeGetLong(resultSet, 'is_pinned', 0) === 1
        session.pinnedAt = this.safeGetLong(resultSet, 'pinned_at', 0)
        // 压缩摘要只在打开会话时读取；会话列表不需要它，避免首屏多读长文本
        session.contextSummary = this.safeGetString(resultSet, 'context_summary')
        session.contextSummaryAnchorId = this.safeGetString(resultSet, 'context_summary_anchor_id')
        session.contextSummaryThroughToolCallId = this.safeGetString(resultSet, 'context_summary_through_tool_call_id')
        session.contextSummaryUpdatedAt = this.safeGetLong(resultSet, 'context_summary_updated_at', 0)
        session.contextCompactCount = this.safeGetLong(resultSet, 'context_compact_count', 0)
        resultSet.close()
        return session
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get session: ${JSON.stringify(error)}`)
    }
    return null
  }

  // ============ 消息操作 ============

  // 添加消息
  async addMessage(sessionId: string, message: ChatMessage, refreshSummary: boolean = true): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }

    // 将 searchReferences 数组序列化为 JSON 字符串
    let searchReferencesJson = ''
    if (message.searchReferences.length > 0) {
      const refsArray: SearchReferenceJsonData[] = []
      for (let i = 0; i < message.searchReferences.length; i++) {
        const ref = message.searchReferences[i]
        refsArray.push({
          id: ref.id,
          title: ref.title,
          url: ref.url,
          snippet: ref.snippet,
          timestamp: ref.timestamp
        })
      }
      searchReferencesJson = JSON.stringify(refsArray)
    }

    const valueBucket: relationalStore.ValuesBucket = {
      id: message.id,
      session_id: sessionId,
      role: message.role,
      content: message.content,
      model_name: message.modelName,
      model_id: message.modelId || '',
      timestamp: message.timestamp,
      reasoning_content: message.reasoningContent,
      reply_annotations_json: message.replyAnnotations.length > 0 ? JSON.stringify(message.replyAnnotations) : '',
      response_timeline_json: this.serializeResponseTimeline(message),
      context_compaction_state: message.contextCompactionState,
      billing_enabled: message.billingEnabled ? 1 : 0,
      billing_currency: message.billingCurrency || '',
      input_price_per_million: message.inputPricePerMillion,
      output_price_per_million: message.outputPricePerMillion,
      estimated_input_tokens: message.estimatedInputTokens,
      estimated_output_tokens: message.estimatedOutputTokens,
      token_usage_exact: message.tokenUsageTracked ? (message.tokenUsageExact ? 1 : 0) : -1,
      generation_duration_ms: message.generationDurationMs,
      model_duration_ms: message.elapsedModelGenerationMs(),
      ttft_duration_ms: message.ttftDurationMs,
      ttft_round_count: message.ttftRoundCount,
      auxiliary_output_tokens: message.auxiliaryOutputTokens,
      estimated_cost: message.estimatedCost,
      uncached_input_tokens: message.uncachedInputTokens,
      cache_read_tokens: message.cacheReadTokens,
      cache_write_tokens: message.cacheWriteTokens,
      parent_id: message.parentId || '',
      // 保存搜索引用数据
      search_query: message.searchQuery || '',
      search_engine: message.searchEngine || '',
      search_source: message.searchSource || '',
      search_references: searchReferencesJson
    }
    try {
      await this.rdbStore.insert(
        TableNames.MESSAGES,
        valueBucket,
        relationalStore.ConflictResolution.ON_CONFLICT_REPLACE
      )

      // 保存附件
      if (message.attachments.length > 0) {
        for (let i = 0; i < message.attachments.length; i++) {
          const attachment = message.attachments[i]
          await this.addAttachment(message.id, attachment)
        }
      }

      // 同步会话摘要、计数和更新时间
      if (refreshSummary) {
        const exemptPredicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
        exemptPredicates.equalTo('id', sessionId)
        await this.rdbStore.update({ auto_archive_exempt: 0 }, exemptPredicates)
        await this.refreshSessionSummary(sessionId)
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to add message: ${JSON.stringify(error)}`)
    }
  }

  // 手动 /compact 复用已有助手气泡，只更新结果栏相关字段，不改正文、会话摘要或更新时间。
  async updateMessageContextCompactionUi(message: ChatMessage): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null || message.id === '') {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      response_timeline_json: this.serializeResponseTimeline(message),
      context_compaction_state: message.contextCompactionState
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
    predicates.equalTo('id', message.id)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update message compaction UI: ${JSON.stringify(error)}`)
    }
  }

  private serializeResponseTimeline(message: ChatMessage): string {
    if (message.responseSegments.length === 0) {
      return ''
    }
    const data: AssistantResponseSegmentJson[] = []
    for (let i = 0; i < message.responseSegments.length; i++) {
      data.push(message.responseSegments[i].toJson())
    }
    return JSON.stringify(data)
  }

  private parseResponseTimeline(raw: string): AssistantResponseSegment[] {
    const segments: AssistantResponseSegment[] = []
    if (raw === '') {
      return segments
    }
    try {
      const data = JSON.parse(raw) as AssistantResponseSegmentJson[]
      for (let i = 0; i < data.length; i++) {
        const segment = AssistantResponseSegment.fromJson(data[i])
        if (segment.content !== '' || segment.toolCallIds.length > 0 ||
          segment.replyAnnotations.length > 0 || segment.attachments.length > 0) {
          segments.push(segment)
        }
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to parse response timeline: ${JSON.stringify(error)}`)
    }
    return segments
  }

  async refreshSessionSummaryForSession(sessionId: string): Promise<void> {
    await this.waitForInitialization()
    await this.refreshSessionSummary(sessionId)
  }

  // 添加附件
  private async addAttachment(messageId: string, attachment: MessageAttachment): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      id: attachment.id,
      message_id: messageId,
      type: attachment.type,
      name: attachment.name,
      file_path: attachment.filePath,
      mime_type: attachment.mimeType,
      size: attachment.size
    }
    try {
      await this.rdbStore.insert(
        TableNames.ATTACHMENTS,
        valueBucket,
        relationalStore.ConflictResolution.ON_CONFLICT_REPLACE
      )
    } catch (error) {
      console.error('DatabaseService', `Failed to add attachment: ${JSON.stringify(error)}`)
    }
  }

  // 获取消息的附件
  private async getAttachments(messageId: string): Promise<MessageAttachment[]> {
    if (this.rdbStore === null) {
      return []
    }
    const attachments: MessageAttachment[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.ATTACHMENTS)
    predicates.equalTo('message_id', messageId)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        const typeStr = resultSet.getString(resultSet.getColumnIndex('type'))
        const attachmentType = typeStr === 'image' ? AttachmentType.IMAGE : AttachmentType.FILE
        const attachment = new MessageAttachment(
          resultSet.getString(resultSet.getColumnIndex('id')),
          attachmentType,
          resultSet.getString(resultSet.getColumnIndex('name')),
          resultSet.getString(resultSet.getColumnIndex('file_path')),
          resultSet.getString(resultSet.getColumnIndex('mime_type')),
          resultSet.getLong(resultSet.getColumnIndex('size'))
        )
        attachments.push(attachment)
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get attachments: ${JSON.stringify(error)}`)
    }
    return attachments
  }

  private async getAttachmentsByMessageIds(messageIds: string[]): Promise<Map<string, MessageAttachment[]>> {
    const attachmentsMap = new Map<string, MessageAttachment[]>()
    if (this.rdbStore === null || messageIds.length === 0) {
      return attachmentsMap
    }

    const chunkSize = 200
    for (let start = 0; start < messageIds.length; start += chunkSize) {
      const chunk = messageIds.slice(start, start + chunkSize)
      const predicates = new relationalStore.RdbPredicates(TableNames.ATTACHMENTS)
      predicates.in('message_id', chunk)

      try {
        const resultSet = await this.rdbStore.query(predicates)
        while (resultSet.goToNextRow()) {
          const typeStr = resultSet.getString(resultSet.getColumnIndex('type'))
          const attachmentType = typeStr === 'image' ? AttachmentType.IMAGE : AttachmentType.FILE
          const messageId = resultSet.getString(resultSet.getColumnIndex('message_id'))
          const attachment = new MessageAttachment(
            resultSet.getString(resultSet.getColumnIndex('id')),
            attachmentType,
            resultSet.getString(resultSet.getColumnIndex('name')),
            resultSet.getString(resultSet.getColumnIndex('file_path')),
            resultSet.getString(resultSet.getColumnIndex('mime_type')),
            resultSet.getLong(resultSet.getColumnIndex('size'))
          )
          const existing = attachmentsMap.get(messageId)
          if (existing !== undefined) {
            existing.push(attachment)
          } else {
            attachmentsMap.set(messageId, [attachment])
          }
        }
        resultSet.close()
      } catch (error) {
        console.error('DatabaseService', `Failed to batch get attachments: ${JSON.stringify(error)}`)
      }
    }

    return attachmentsMap
  }

  private buildChatMessageFromResultSet(resultSet: relationalStore.ResultSet): ChatMessage {
    const roleStr = resultSet.getString(resultSet.getColumnIndex('role'))
    let role: MessageRole = MessageRole.USER
    if (roleStr === 'assistant') {
      role = MessageRole.ASSISTANT
    } else if (roleStr === 'system') {
      role = MessageRole.SYSTEM
    }
    const message = new ChatMessage(
      resultSet.getString(resultSet.getColumnIndex('id')),
      role,
      this.safeGetString(resultSet, 'content'),
      this.safeGetString(resultSet, 'model_name')
    )
    message.modelId = this.safeGetString(resultSet, 'model_id')
    message.timestamp = resultSet.getLong(resultSet.getColumnIndex('timestamp'))
    message.reasoningContent = this.safeGetString(resultSet, 'reasoning_content')
    message.replyAnnotations = parseReplyAnnotations(this.safeGetString(resultSet, 'reply_annotations_json'))
    message.responseSegments = this.parseResponseTimeline(this.safeGetString(resultSet, 'response_timeline_json'))
    const contextCompactionState = this.safeGetString(resultSet, 'context_compaction_state')
    if (contextCompactionState === 'completed') {
      message.contextCompactionState = ContextCompactionUiState.COMPLETED
    }
    message.billingEnabled = this.safeGetLong(resultSet, 'billing_enabled') === 1
    message.billingCurrency = this.safeGetString(resultSet, 'billing_currency')
    message.inputPricePerMillion = this.safeGetDouble(resultSet, 'input_price_per_million')
    message.outputPricePerMillion = this.safeGetDouble(resultSet, 'output_price_per_million')
    message.estimatedInputTokens = this.safeGetLong(resultSet, 'estimated_input_tokens')
    message.estimatedOutputTokens = this.safeGetLong(resultSet, 'estimated_output_tokens')
    const usageExact = this.safeGetLong(resultSet, 'token_usage_exact', -1)
    message.tokenUsageTracked = usageExact >= 0
    message.tokenUsageExact = usageExact === 1
    message.generationDurationMs = this.safeGetLong(resultSet, 'generation_duration_ms', -1)
    message.modelDurationMs = this.safeGetLong(resultSet, 'model_duration_ms', -1)
    message.ttftDurationMs = this.safeGetLong(resultSet, 'ttft_duration_ms', -1)
    message.ttftRoundCount = this.safeGetLong(resultSet, 'ttft_round_count', 0)
    message.auxiliaryOutputTokens = this.safeGetLong(resultSet, 'auxiliary_output_tokens')
    message.estimatedCost = this.safeGetDouble(resultSet, 'estimated_cost')
    message.uncachedInputTokens = this.safeGetLong(resultSet, 'uncached_input_tokens')
    message.cacheReadTokens = this.safeGetLong(resultSet, 'cache_read_tokens')
    message.cacheWriteTokens = this.safeGetLong(resultSet, 'cache_write_tokens')
    message.parentId = this.safeGetString(resultSet, 'parent_id')
    message.searchQuery = this.safeGetString(resultSet, 'search_query')
    message.searchEngine = this.safeGetString(resultSet, 'search_engine')
    message.searchSource = this.safeGetString(resultSet, 'search_source')
    if (message.searchSource === 'document_tool_hint') {
      message.documentToolHint = message.searchQuery
    }

    try {
      const searchReferencesJson = this.safeGetString(resultSet, 'search_references')
      if (searchReferencesJson.length > 0) {
        const refsArray = JSON.parse(searchReferencesJson) as SearchReferenceJsonData[]
        for (let i = 0; i < refsArray.length; i++) {
          const refData = refsArray[i]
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
    } catch (error) {
      console.error('DatabaseService', `Failed to parse search references: ${JSON.stringify(error)}`)
    }
    return message
  }

  private async populateAttachmentsForMessages(messages: ChatMessage[]): Promise<void> {
    if (messages.length === 0) {
      return
    }
    const messageIds: string[] = []
    for (let i = 0; i < messages.length; i++) {
      messageIds.push(messages[i].id)
    }
    const attachmentsMap = await this.getAttachmentsByMessageIds(messageIds)
    for (let i = 0; i < messages.length; i++) {
      const attachments = attachmentsMap.get(messages[i].id)
      messages[i].attachments = attachments !== undefined ? attachments : []
    }
  }

  private async queryMessagesByPredicates(
    predicates: relationalStore.RdbPredicates,
    limit: number = 0
  ): Promise<ChatMessage[]> {
    const messages: ChatMessage[] = []
    if (this.rdbStore === null) {
      return messages
    }
    try {
      const resultSet = await this.rdbStore.query(predicates)
      try {
        while (resultSet.goToNextRow()) {
          if (limit > 0 && messages.length >= limit) {
            break
          }
          messages.push(this.buildChatMessageFromResultSet(resultSet))
        }
      } finally {
        resultSet.close()
      }
      await this.populateAttachmentsForMessages(messages)
    } catch (error) {
      console.error('DatabaseService', `Failed to query messages: ${JSON.stringify(error)}`)
    }
    return messages
  }

  // 获取会话的所有消息
  async getMessages(sessionId: string): Promise<ChatMessage[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
    predicates.equalTo('session_id', sessionId)
    predicates.orderByAsc('timestamp')
    return await this.queryMessagesByPredicates(predicates)
  }

  // 删除消息
  async deleteMessage(messageId: string): Promise<void> {
    await this.deleteMessagesByIds([messageId])
  }

  // 批量删除消息
  async deleteMessagesByIds(messageIds: string[]): Promise<void> {
    await this.waitForInitialization()
    const store = this.rdbStore
    if (store === null) {
      return
    }
    const normalizedMessageIds: string[] = []
    for (let i = 0; i < messageIds.length; i++) {
      const messageId = messageIds[i].trim()
      if (messageId !== '' && normalizedMessageIds.indexOf(messageId) < 0) {
        normalizedMessageIds.push(messageId)
      }
    }
    if (normalizedMessageIds.length === 0) {
      return
    }

    let snapshot = new MessageDeletionAttachmentSnapshot()
    let transactionStarted = false
    try {
      snapshot = await this.collectMessageDeletionAttachmentSnapshot(store, normalizedMessageIds)
      store.beginTransaction()
      transactionStarted = true
      for (let i = 0; i < normalizedMessageIds.length; i++) {
        const messageId = normalizedMessageIds[i]

        const toolEventPredicates = new relationalStore.RdbPredicates(TableNames.TOOL_EVENTS)
        toolEventPredicates.equalTo('message_id', messageId)
        await store.delete(toolEventPredicates)

        const attachmentPredicates = new relationalStore.RdbPredicates(TableNames.ATTACHMENTS)
        attachmentPredicates.equalTo('message_id', messageId)
        await store.delete(attachmentPredicates)

        const messagePredicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
        messagePredicates.equalTo('id', messageId)
        await store.delete(messagePredicates)
      }
      store.commit()
      transactionStarted = false
    } catch (error) {
      if (transactionStarted) {
        try {
          store.rollBack()
        } catch (rollbackError) {
          console.error('DatabaseService', `Failed to roll back message deletion: ${JSON.stringify(rollbackError)}`)
        }
      }
      console.error('DatabaseService', `Failed to delete messages: ${JSON.stringify(error)}`)
      return
    }

    const registry = getDocumentAttachmentRegistryService()
    for (let i = 0; i < snapshot.registryRemovals.length; i++) {
      registry.unregisterAttachment(
        snapshot.registryRemovals[i].sessionId,
        snapshot.registryRemovals[i].attachmentId
      )
    }
    try {
      await this.deleteUnreferencedAttachmentFiles(store, snapshot.filePaths)
    } catch (error) {
      // 数据库删除已提交；沙箱文件清理失败时保留孤儿文件，可由缓存清理功能后续回收。
      console.error('DatabaseService', `Failed to clean message attachment files: ${JSON.stringify(error)}`)
    }
    for (let i = 0; i < snapshot.sessionIds.length; i++) {
      await this.refreshSessionSummary(snapshot.sessionIds[i])
    }
    console.info('DatabaseService', `Deleted ${normalizedMessageIds.length} messages with attachment files`)
  }

  // 更新消息内容
  async updateMessageContent(messageId: string, content: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      content: content
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
    predicates.equalTo('id', messageId)
    try {
      await this.rdbStore.update(valueBucket, predicates)

      const sessionId = await this.getMessageSessionId(messageId)
      if (sessionId !== '') {
        await this.refreshSessionSummary(sessionId)
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to update message: ${JSON.stringify(error)}`)
    }
  }

  // 更新消息的对话树父指针（用于惰性建链迁移与版本分叉）
  async updateMessageParentId(messageId: string, parentId: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null || messageId === '') {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      parent_id: parentId
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
    predicates.equalTo('id', messageId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update message parent: ${JSON.stringify(error)}`)
    }
  }

  // 更新消息附件
  async updateMessageAttachments(messageId: string, attachments: MessageAttachment[]): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    try {
      // 1. 先删除该消息的所有附件
      const deletePredicates = new relationalStore.RdbPredicates(TableNames.ATTACHMENTS)
      deletePredicates.equalTo('message_id', messageId)
      await this.rdbStore.delete(deletePredicates)

      // 2. 插入新的附件
      for (let i = 0; i < attachments.length; i++) {
        const attachment = attachments[i]
        const valueBucket: relationalStore.ValuesBucket = {
          id: attachment.id,
          message_id: messageId,
          type: attachment.type,
          name: attachment.name,
          file_path: attachment.filePath,
          mime_type: attachment.mimeType,
          size: attachment.size
        }
        await this.rdbStore.insert(TableNames.ATTACHMENTS, valueBucket)
      }
      console.info('DatabaseService', `Updated attachments for message ${messageId}: ${attachments.length} attachments`)
    } catch (error) {
      console.error('DatabaseService', `Failed to update message attachments: ${JSON.stringify(error)}`)
    }
  }

  // ============ 服务商操作 ============

  // 保存服务商配置
  async saveProvider(provider: ModelProvider, insertAtFront: boolean = false): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }

    // 将 models 数组转换为 JSON 字符串（使用扩展格式）
    const modelsArray = provider.models.map((model: ModelInfo): ModelInfoExtendedJson => model.toExtendedJson())
    const modelsJson = JSON.stringify(modelsArray)

    const valueBucket: relationalStore.ValuesBucket = {
      id: provider.id,
      name: provider.name,
      type: provider.type,
      api_style: provider.apiStyle,
      openai_transport: provider.openaiTransport,
      api_key: provider.apiKey,
      requires_api_key: provider.requiresApiKey ? 1 : 0,
      base_url: provider.baseUrl,
      is_enabled: provider.isConnected ? 1 : 0,
      models_json: modelsJson,
      icon_symbol: provider.iconSymbol,
      brand_color: '',
      is_preset: provider.isPreset ? 1 : 0,
      icon_path: provider.iconPath,
      api_path: provider.apiPath,
      custom_headers_json: provider.customHeadersJson,
      icon_type: provider.iconType,
      text_icon: provider.textIcon,
      text_icon_bg_color: provider.textIconBgColor,
      custom_image_path: provider.customImagePath,
      balance_config_json: provider.balanceConfigJson,
      provider_category: provider.category
    }

    try {
      // 先检查是否存在
      const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
      predicates.equalTo('id', provider.id)
      const resultSet = await this.rdbStore.query(predicates)
      const exists = resultSet.goToNextRow()
      resultSet.close()

      if (exists) {
        await this.rdbStore.update(valueBucket, predicates)
      } else {
        valueBucket.sort_order = insertAtFront ? 0 : await this.getNextProviderSortOrder()
        if (insertAtFront) {
          await this.rdbStore.executeSql(`UPDATE ${TableNames.PROVIDERS} SET sort_order = sort_order + 1`)
        }
        await this.rdbStore.insert(TableNames.PROVIDERS, valueBucket)
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to save provider: ${JSON.stringify(error)}`)
    }
  }

  private async getNextProviderSortOrder(): Promise<number> {
    if (this.rdbStore === null) {
      return 0
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.orderByDesc('sort_order')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      let nextSortOrder = 0
      if (resultSet.goToNextRow()) {
        nextSortOrder = resultSet.getLong(resultSet.getColumnIndex('sort_order')) + 1
      }
      resultSet.close()
      return nextSortOrder
    } catch (error) {
      console.error('DatabaseService', `Failed to get next provider sort order: ${JSON.stringify(error)}`)
      return 0
    }
  }

  // 获取所有服务商配置
  async getAllProviders(): Promise<ProviderConfig[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }
    const providers: ProviderConfig[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.orderByAsc('sort_order')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        // 安全读取 is_preset 字段
        let isPreset = false
        try {
          isPreset = resultSet.getLong(resultSet.getColumnIndex('is_preset')) === 1
        } catch (e) {
          isPreset = false
        }
        // 安全读取 icon_path 字段
        let iconPath = ''
        try {
          iconPath = resultSet.getString(resultSet.getColumnIndex('icon_path'))
        } catch (e) {
          iconPath = ''
        }
        // 安全读取 api_path 字段
        let apiPath = ''
        try {
          apiPath = resultSet.getString(resultSet.getColumnIndex('api_path'))
        } catch (e) {
          apiPath = ''
        }
        let openaiTransport = 'chat_completions'
        try {
          openaiTransport = resultSet.getString(resultSet.getColumnIndex('openai_transport'))
        } catch (e) {
          openaiTransport = 'chat_completions'
        }
        // 安全读取图标类型相关字段
        let iconType = 'svg'
        try {
          iconType = resultSet.getString(resultSet.getColumnIndex('icon_type'))
        } catch (e) {
          iconType = 'svg'
        }
        let textIcon = ''
        try {
          textIcon = resultSet.getString(resultSet.getColumnIndex('text_icon'))
        } catch (e) {
          textIcon = ''
        }
        let textIconBgColor = ''
        try {
          textIconBgColor = resultSet.getString(resultSet.getColumnIndex('text_icon_bg_color'))
        } catch (e) {
          textIconBgColor = ''
        }
        let customImagePath = ''
        try {
          customImagePath = resultSet.getString(resultSet.getColumnIndex('custom_image_path'))
        } catch (e) {
          customImagePath = ''
        }
        let customHeadersJson = ''
        try {
          customHeadersJson = resultSet.getString(resultSet.getColumnIndex('custom_headers_json'))
        } catch (e) {
          customHeadersJson = ''
        }
        let requiresApiKey = true
        try {
          requiresApiKey = resultSet.getLong(resultSet.getColumnIndex('requires_api_key')) === 1
        } catch (e) {
          requiresApiKey = true
        }
        let balanceConfigJson = ''
        try {
          balanceConfigJson = resultSet.getString(resultSet.getColumnIndex('balance_config_json'))
        } catch (e) {
          balanceConfigJson = ''
        }
        let category = 'standard'
        try {
          const rawCategory = resultSet.getString(resultSet.getColumnIndex('provider_category'))
          category = rawCategory !== '' ? rawCategory : 'standard'
        } catch (e) {
          category = 'standard'
        }

        const config: ProviderConfig = {
          id: resultSet.getString(resultSet.getColumnIndex('id')),
          name: resultSet.getString(resultSet.getColumnIndex('name')),
          type: resultSet.getString(resultSet.getColumnIndex('type')),
          apiStyle: resultSet.getString(resultSet.getColumnIndex('api_style')),
          openaiTransport: openaiTransport,
          apiKey: resultSet.getString(resultSet.getColumnIndex('api_key')),
          requiresApiKey: requiresApiKey,
          baseUrl: resultSet.getString(resultSet.getColumnIndex('base_url')),
          isEnabled: resultSet.getLong(resultSet.getColumnIndex('is_enabled')) === 1,
          modelsJson: resultSet.getString(resultSet.getColumnIndex('models_json')),
          iconSymbol: resultSet.getString(resultSet.getColumnIndex('icon_symbol')),
          sortOrder: resultSet.getLong(resultSet.getColumnIndex('sort_order')),
          isPreset: isPreset,
          iconPath: iconPath,
          apiPath: apiPath,
          customHeadersJson: customHeadersJson,
          iconType: iconType,
          textIcon: textIcon,
          textIconBgColor: textIconBgColor,
          customImagePath: customImagePath,
          balanceConfigJson: balanceConfigJson,
          category: category
        }
        providers.push(config)
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get providers: ${JSON.stringify(error)}`)
    }
    return providers
  }

  // 删除服务商配置
  async deleteProvider(providerId: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.equalTo('id', providerId)
    try {
      await this.rdbStore.delete(predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to delete provider: ${JSON.stringify(error)}`)
    }
  }

  // 更新服务商启用状态
  async updateProviderEnabled(providerId: string, isEnabled: boolean): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      is_enabled: isEnabled ? 1 : 0
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.equalTo('id', providerId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update provider enabled status: ${JSON.stringify(error)}`)
    }
  }

  // 更新服务商 baseUrl
  async updateProviderBaseUrl(providerId: string, baseUrl: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      base_url: baseUrl
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.equalTo('id', providerId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update provider baseUrl: ${JSON.stringify(error)}`)
    }
  }

  // 获取单个服务商的 API Key
  async getProviderApiKey(providerId: string): Promise<string> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return ''
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.equalTo('id', providerId)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      if (resultSet.goToNextRow()) {
        const apiKey = resultSet.getString(resultSet.getColumnIndex('api_key'))
        resultSet.close()
        return apiKey
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get API key: ${JSON.stringify(error)}`)
    }
    return ''
  }

  // 更新供应商排序顺序
  async updateProviderSortOrder(providerId: string, sortOrder: number): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      sort_order: sortOrder
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.equalTo('id', providerId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update provider sort order: ${JSON.stringify(error)}`)
    }
  }

  // 批量更新供应商排序顺序
  async updateProvidersOrder(providerIds: string[]): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    try {
      for (let i = 0; i < providerIds.length; i++) {
        const valueBucket: relationalStore.ValuesBucket = {
          sort_order: i
        }
        const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
        predicates.equalTo('id', providerIds[i])
        await this.rdbStore.update(valueBucket, predicates)
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to update providers order: ${JSON.stringify(error)}`)
    }
  }

  // ============ 工具事件操作 ============

  // 保存工具事件
  async saveToolEvent(
    sessionId: string,
    messageId: string,
    toolCallId: string,
    toolName: string,
    toolDisplayName: string,
    sourceLabel: string,
    sourceType: string,
    permissionLevel: string,
    toolArguments: string,
    toolResult: string,
    status: string
  ): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }

    const eventId = `${toolCallId}_${Date.now()}`
    const now = Date.now()

    const valueBucket: relationalStore.ValuesBucket = {
      id: eventId,
      session_id: sessionId,
      message_id: messageId,
      tool_call_id: toolCallId,
      tool_name: toolName,
      tool_display_name: toolDisplayName,
      source_label: sourceLabel,
      source_type: sourceType,
      permission_level: permissionLevel,
      tool_arguments: toolArguments,
      tool_result: toolResult,
      status: status,
      created_at: now,
      completed_at: status === 'pending' ? 0 : now
    }

    try {
      await this.rdbStore.insert(TableNames.TOOL_EVENTS, valueBucket)
      console.info('DatabaseService', `Tool event saved: ${eventId}`)
    } catch (error) {
      console.error('DatabaseService', `Failed to save tool event: ${JSON.stringify(error)}`)
    }
  }

  // 恢复导入的工具事件（保留原始 created_at / completed_at 以保证使用统计与时间线准确）
  async restoreToolEvent(event: ToolEventData): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }

    const eventId = event.id !== '' ? event.id : `${event.toolCallId}_${event.createdAt}`
    const createdAt = event.createdAt > 0 ? event.createdAt : Date.now()
    const completedAt = event.completedAt >= 0 ? event.completedAt : createdAt

    const valueBucket: relationalStore.ValuesBucket = {
      id: eventId,
      session_id: event.sessionId,
      message_id: event.messageId,
      tool_call_id: event.toolCallId,
      tool_name: event.toolName,
      tool_display_name: event.toolDisplayName || '',
      source_label: event.sourceLabel || '',
      source_type: event.sourceType || '',
      permission_level: event.permissionLevel || 'read',
      tool_arguments: event.toolArguments || '',
      tool_result: event.toolResult || '',
      status: event.status || 'completed',
      created_at: createdAt,
      completed_at: completedAt
    }

    try {
      await this.rdbStore.insert(
        TableNames.TOOL_EVENTS,
        valueBucket,
        relationalStore.ConflictResolution.ON_CONFLICT_REPLACE
      )
    } catch (error) {
      console.error('DatabaseService', `Failed to restore tool event ${eventId}: ${JSON.stringify(error)}`)
    }
  }

  // 获取消息相关的工具事件
  async getToolEvents(messageId: string): Promise<ToolEventData[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }

    const events: ToolEventData[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.TOOL_EVENTS)
    predicates.equalTo('message_id', messageId)
    predicates.orderByAsc('created_at')

    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        const eventData: ToolEventData = {
          id: resultSet.getString(resultSet.getColumnIndex('id')),
          sessionId: resultSet.getString(resultSet.getColumnIndex('session_id')),
          messageId: resultSet.getString(resultSet.getColumnIndex('message_id')),
          toolCallId: resultSet.getString(resultSet.getColumnIndex('tool_call_id')),
          toolName: resultSet.getString(resultSet.getColumnIndex('tool_name')),
          toolDisplayName: this.safeGetString(resultSet, 'tool_display_name'),
          sourceLabel: this.safeGetString(resultSet, 'source_label'),
          sourceType: this.safeGetString(resultSet, 'source_type'),
          permissionLevel: this.safeGetString(resultSet, 'permission_level', 'read'),
          toolArguments: resultSet.getString(resultSet.getColumnIndex('tool_arguments')),
          toolResult: resultSet.getString(resultSet.getColumnIndex('tool_result')),
          status: resultSet.getString(resultSet.getColumnIndex('status')),
          createdAt: resultSet.getLong(resultSet.getColumnIndex('created_at')),
          completedAt: resultSet.getLong(resultSet.getColumnIndex('completed_at'))
        }
        events.push(eventData)
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get tool events: ${JSON.stringify(error)}`)
    }

    return events
  }

  // 获取会话的所有工具事件
  async getToolEventsBySession(sessionId: string): Promise<ToolEventData[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }

    const events: ToolEventData[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.TOOL_EVENTS)
    predicates.equalTo('session_id', sessionId)
    predicates.orderByAsc('created_at')

    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        const eventData: ToolEventData = {
          id: resultSet.getString(resultSet.getColumnIndex('id')),
          sessionId: resultSet.getString(resultSet.getColumnIndex('session_id')),
          messageId: resultSet.getString(resultSet.getColumnIndex('message_id')),
          toolCallId: resultSet.getString(resultSet.getColumnIndex('tool_call_id')),
          toolName: resultSet.getString(resultSet.getColumnIndex('tool_name')),
          toolDisplayName: this.safeGetString(resultSet, 'tool_display_name'),
          sourceLabel: this.safeGetString(resultSet, 'source_label'),
          sourceType: this.safeGetString(resultSet, 'source_type'),
          permissionLevel: this.safeGetString(resultSet, 'permission_level', 'read'),
          toolArguments: resultSet.getString(resultSet.getColumnIndex('tool_arguments')),
          toolResult: resultSet.getString(resultSet.getColumnIndex('tool_result')),
          status: resultSet.getString(resultSet.getColumnIndex('status')),
          createdAt: resultSet.getLong(resultSet.getColumnIndex('created_at')),
          completedAt: resultSet.getLong(resultSet.getColumnIndex('completed_at'))
        }
        events.push(eventData)
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get tool events by session: ${JSON.stringify(error)}`)
    }

    return events
  }

  // 获取最近的工具事件（按时间倒序）
  async getRecentToolEvents(limit: number = 20): Promise<ToolEventData[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }

    const events: ToolEventData[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.TOOL_EVENTS)
    predicates.orderByDesc('created_at')

    try {
      const resultSet = await this.rdbStore.query(predicates)
      let count = 0
      while (resultSet.goToNextRow()) {
        if (count >= limit) {
          break
        }
        const eventData: ToolEventData = {
          id: resultSet.getString(resultSet.getColumnIndex('id')),
          sessionId: resultSet.getString(resultSet.getColumnIndex('session_id')),
          messageId: resultSet.getString(resultSet.getColumnIndex('message_id')),
          toolCallId: resultSet.getString(resultSet.getColumnIndex('tool_call_id')),
          toolName: resultSet.getString(resultSet.getColumnIndex('tool_name')),
          toolDisplayName: this.safeGetString(resultSet, 'tool_display_name'),
          sourceLabel: this.safeGetString(resultSet, 'source_label'),
          sourceType: this.safeGetString(resultSet, 'source_type'),
          permissionLevel: this.safeGetString(resultSet, 'permission_level', 'read'),
          toolArguments: resultSet.getString(resultSet.getColumnIndex('tool_arguments')),
          toolResult: resultSet.getString(resultSet.getColumnIndex('tool_result')),
          status: resultSet.getString(resultSet.getColumnIndex('status')),
          createdAt: resultSet.getLong(resultSet.getColumnIndex('created_at')),
          completedAt: resultSet.getLong(resultSet.getColumnIndex('completed_at'))
        }
        events.push(eventData)
        count = count + 1
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get recent tool events: ${JSON.stringify(error)}`)
    }

    return events
  }

  // 删除消息相关的工具事件
  async deleteToolEvents(messageId: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }

    const predicates = new relationalStore.RdbPredicates(TableNames.TOOL_EVENTS)
    predicates.equalTo('message_id', messageId)

    try {
      await this.rdbStore.delete(predicates)
      console.info('DatabaseService', `Tool events deleted for message: ${messageId}`)
    } catch (error) {
      console.error('DatabaseService', `Failed to delete tool events: ${JSON.stringify(error)}`)
    }
  }

  private safeGetString(resultSet: relationalStore.ResultSet, columnName: string, defaultValue: string = ''): string {
    try {
      return resultSet.getString(resultSet.getColumnIndex(columnName))
    } catch (_error) {
      return defaultValue
    }
  }

  private safeGetLong(resultSet: relationalStore.ResultSet, columnName: string, defaultValue: number = 0): number {
    try {
      return resultSet.getLong(resultSet.getColumnIndex(columnName))
    } catch (_error) {
      return defaultValue
    }
  }

  private safeGetDouble(resultSet: relationalStore.ResultSet, columnName: string, defaultValue: number = 0): number {
    try {
      return resultSet.getDouble(resultSet.getColumnIndex(columnName))
    } catch (_error) {
      return defaultValue
    }
  }

  // ==================== 使用统计聚合查询 ====================

  private async countUsageSessions(rangeStartMs: number, rangeEndMs: number = 0): Promise<number> {
    if (this.rdbStore === null) {
      return 0
    }
    const conditions: string[] = []
    const args: relationalStore.ValueType[] = []
    if (rangeStartMs > 0) {
      conditions.push('updated_at >= ?')
      args.push(rangeStartMs)
    }
    if (rangeEndMs > 0) {
      conditions.push('updated_at < ?')
      args.push(rangeEndMs)
    }
    const where = conditions.length > 0 ? ' WHERE ' + conditions.join(' AND ') : ''
    const result = await this.rdbStore.querySql(`SELECT COUNT(*) FROM ${TableNames.SESSIONS}${where}`, args)
    try {
      return result.goToFirstRow() ? result.getLong(0) : 0
    } finally {
      result.close()
    }
  }

  private isValidUsageModelName(modelName: string): boolean {
    const normalized = modelName.trim()
    return normalized !== '' && normalized !== '未知模型' && normalized !== 'Unknown Model'
  }

  private buildLocalDayKey(timestamp: number): string {
    const date = new Date(timestamp)
    const year = date.getFullYear().toString()
    const month = (date.getMonth() + 1).toString().padStart(2, '0')
    const day = date.getDate().toString().padStart(2, '0')
    return `${year}-${month}-${day}`
  }

  private async collectMessageUsageRows(rangeStartMs: number, rangeEndMs: number = 0): Promise<UsageMessageRow[]> {
    const rows: UsageMessageRow[] = []
    if (this.rdbStore === null) {
      return rows
    }
    // All usage views share this scope: orphan messages are not active history.
    const conditions: string[] = []
    const args: relationalStore.ValueType[] = []
    if (rangeStartMs > 0) {
      conditions.push('m.timestamp >= ?')
      args.push(rangeStartMs)
    }
    if (rangeEndMs > 0) {
      conditions.push('m.timestamp < ?')
      args.push(rangeEndMs)
    }
    const resultSet = await this.rdbStore.querySql(
      `SELECT m.role, m.model_name, m.model_id, m.timestamp, m.billing_enabled,
              m.billing_currency, m.estimated_input_tokens, m.estimated_output_tokens, m.estimated_cost,
              COALESCE(NULLIF(s.assistant_id, ''), '${DEFAULT_ASSISTANT_ID}') AS assistant_id,
              COALESCE(a.name, '') AS assistant_name
       FROM ${TableNames.MESSAGES} m JOIN ${TableNames.SESSIONS} s ON s.id = m.session_id
       LEFT JOIN ${TableNames.ASSISTANTS} a ON a.id = COALESCE(NULLIF(s.assistant_id, ''), '${DEFAULT_ASSISTANT_ID}')
       ${conditions.length ? 'WHERE ' + conditions.join(' AND ') : ''}`, args)
    try {
      while (resultSet.goToNextRow()) {
        rows.push({
          role: this.safeGetString(resultSet, 'role'),
          modelName: this.safeGetString(resultSet, 'model_name'),
          modelId: this.safeGetString(resultSet, 'model_id'),
          assistantId: this.safeGetString(resultSet, 'assistant_id'),
          assistantName: this.safeGetString(resultSet, 'assistant_name'),
          timestamp: resultSet.getLong(resultSet.getColumnIndex('timestamp')),
          billingEnabled: this.safeGetLong(resultSet, 'billing_enabled') === 1,
          billingCurrency: this.safeGetString(resultSet, 'billing_currency'),
          estimatedInputTokens: this.safeGetLong(resultSet, 'estimated_input_tokens'),
          estimatedOutputTokens: this.safeGetLong(resultSet, 'estimated_output_tokens'),
          estimatedCost: this.safeGetDouble(resultSet, 'estimated_cost')
        })
      }
    } finally {
      resultSet.close()
    }
    return rows
  }

  private buildModelUsageRankingFromRows(rows: UsageMessageRow[], limit: number): ModelUsageRankingItem[] {
    const stats = new Map<string, ModelUsageRankingItem>()
    for (let i = 0; i < rows.length; i++) {
      const row = rows[i]
      if (row.role !== MessageRole.ASSISTANT || !this.isValidUsageModelName(row.modelName)) {
        continue
      }
      const modelName = row.modelName.trim()
      const existing = stats.get(modelName)
      if (existing !== undefined) {
        existing.count += 1
        if (existing.modelId === '' && row.modelId.trim() !== '') {
          existing.modelId = row.modelId.trim()
        }
      } else {
        stats.set(modelName, {
          modelName: modelName,
          modelId: row.modelId.trim(),
          count: 1
        })
      }
    }
    const items = Array.from(stats.values())
    items.sort((a: ModelUsageRankingItem, b: ModelUsageRankingItem): number => {
      if (b.count !== a.count) {
        return b.count - a.count
      }
      return a.modelName.localeCompare(b.modelName)
    })
    const safeLimit = limit > 0 ? limit : 10
    return items.slice(0, safeLimit)
  }

  // 按设备本地自然日汇总，失败向上传递，避免活动图把读取错误显示为零用量。
  async getDailyUsageActivity(rangeStartMs: number, rangeEndMs: number): Promise<DailyUsageActivity[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      throw new Error('Usage database is unavailable')
    }
    const rows = await this.collectMessageUsageRows(rangeStartMs, rangeEndMs)
    return aggregateDailyUsageActivity(rows, rangeStartMs, rangeEndMs)
  }

  private buildUsageOverview(rows: UsageMessageRow[], sessionCount: number): UsageOverviewStats {
    const modelNames = new Set<string>()
    const activeDays = new Set<string>()
    for (const row of rows) {
      if (row.role === MessageRole.ASSISTANT && this.isValidUsageModelName(row.modelName)) {
        modelNames.add(row.modelName.trim())
      }
      if (row.timestamp > 0) activeDays.add(this.buildLocalDayKey(row.timestamp))
    }
    return { sessionCount, messageCount: rows.length, distinctModelCount: modelNames.size, activeDayCount: activeDays.size }
  }

  async getUsageOverview(rangeStartMs: number = 0): Promise<UsageOverviewStats> {
    await this.waitForInitialization()
    let result: UsageOverviewStats = {
      sessionCount: 0,
      messageCount: 0,
      distinctModelCount: 0,
      activeDayCount: 0
    }
    if (this.rdbStore === null) {
      return result
    }
    try {
      result = this.buildUsageOverview(await this.collectMessageUsageRows(rangeStartMs), 0)
    } catch (error) {
      console.error('DatabaseService', `Failed to get usage overview: ${JSON.stringify(error)}`)
    }
    try {
      result.sessionCount = await this.countUsageSessions(rangeStartMs)
    } catch (error) {
      console.error('DatabaseService', `Failed to count usage sessions: ${JSON.stringify(error)}`)
    }
    return result
  }

  // 获取模型调用排行
  // 仅统计 role='assistant' 且 model_name 有效的消息;按 model_name 分组(同名模型在不同 provider 视为同一项)
  async getModelUsageRanking(rangeStartMs: number = 0, limit: number = 10): Promise<ModelUsageRankingItem[]> {
    await this.waitForInitialization()
    const items: ModelUsageRankingItem[] = []
    if (this.rdbStore === null) {
      return items
    }
    const safeLimit = limit > 0 ? limit : 10
    try {
      const ranking = this.buildModelUsageRankingFromRows(await this.collectMessageUsageRows(rangeStartMs), safeLimit)
      for (let i = 0; i < ranking.length; i++) {
        items.push(ranking[i])
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to get model usage ranking: ${JSON.stringify(error)}`)
    }
    return items
  }

  private buildUsageBillingSummary(rows: UsageMessageRow[]): UsageBillingSummary[] {
    const summaries = new Map<string, UsageBillingSummary>()
    for (const row of rows) {
      const currency = row.billingCurrency.trim().toUpperCase()
      if (row.role !== MessageRole.ASSISTANT || !row.billingEnabled || currency === '') continue
      let summary = summaries.get(currency)
      if (summary === undefined) {
        summary = { currency, estimatedCost: 0, inputTokens: 0, outputTokens: 0, messageCount: 0 }
        summaries.set(currency, summary)
      }
      summary.estimatedCost += Math.max(0, row.estimatedCost)
      summary.inputTokens += Math.max(0, row.estimatedInputTokens)
      summary.outputTokens += Math.max(0, row.estimatedOutputTokens)
      summary.messageCount++
    }
    const result = Array.from(summaries.values())
    result.sort((a: UsageBillingSummary, b: UsageBillingSummary): number => a.currency.localeCompare(b.currency))
    return result
  }

  async getUsageBillingSummary(rangeStartMs: number = 0): Promise<UsageBillingSummary[]> {
    await this.waitForInitialization()
    try {
      return this.buildUsageBillingSummary(await this.collectMessageUsageRows(rangeStartMs))
    } catch (error) {
      console.error('DatabaseService', `Failed to get usage billing summary: ${JSON.stringify(error)}`)
      return []
    }
  }

  private async getToolUsageTrend(startMs: number, endMs: number): Promise<UsageTrend> {
    if (this.rdbStore === null) throw new Error('Usage database is unavailable')
    const counter = new UsageTrendCounter(startMs, endMs)
    // A call can have multiple saved events. Its first timestamp determines which period owns it.
    // SQLite returns the id from the row supplying the single MIN. Read arguments only for skills.
    const result = await this.rdbStore.querySql(
      `SELECT calls.called_at, e.tool_name, e.tool_display_name, e.source_type, e.source_label,
              CASE WHEN e.tool_name = 'use_skill' THEN e.tool_arguments ELSE '' END AS skill_args
       FROM (
         SELECT id, MIN(created_at) AS called_at FROM ${TableNames.TOOL_EVENTS}
         WHERE created_at < ?
         GROUP BY session_id, message_id, COALESCE(NULLIF(tool_call_id, ''), id)
         HAVING MIN(created_at) >= ?
       ) calls JOIN ${TableNames.TOOL_EVENTS} e ON e.id = calls.id
       JOIN ${TableNames.SESSIONS} s ON s.id = e.session_id
       WHERE COALESCE(e.message_id, '') = '' OR EXISTS (
         SELECT 1 FROM ${TableNames.MESSAGES} m WHERE m.id = e.message_id AND m.session_id = e.session_id
       )`, [endMs, startMs])
    try {
      while (result.goToNextRow()) {
        countToolUsage(counter, this.safeGetLong(result, 'called_at'), this.safeGetString(result, 'tool_name'),
          this.safeGetString(result, 'tool_display_name'), this.safeGetString(result, 'source_type'),
          this.safeGetString(result, 'source_label'), this.safeGetString(result, 'skill_args'))
      }
    } finally {
      result.close()
    }
    return counter.build()
  }

  async getUsageRangeReport(startMs: number, endMs: number, activityStartMs: number): Promise<UsageRangeReport> {
    await this.waitForInitialization()
    if (this.rdbStore === null) throw new Error('Usage database is unavailable')
    const rows = await this.collectMessageUsageRows(startMs, endMs)
    const sessions = await this.countUsageSessions(startMs, endMs)
    return {
      overview: this.buildUsageOverview(rows, sessions),
      ranking: this.buildModelUsageRankingFromRows(rows, 10),
      billing: this.buildUsageBillingSummary(rows),
      activity: aggregateDailyUsageActivity(rows, activityStartMs, endMs),
      tools: await this.getToolUsageTrend(startMs, endMs),
      replies: buildReplyTrends(rows, startMs, endMs)
    }
  }
}

export interface UsageRangeReport {
  overview: UsageOverviewStats
  ranking: ModelUsageRankingItem[]
  billing: UsageBillingSummary[]
  activity: DailyUsageActivity[]
  tools: UsageTrend
  replies: ReplyTrends
}

// 使用统计 - 总览数据
export interface UsageOverviewStats {
  sessionCount: number
  messageCount: number
  distinctModelCount: number
  activeDayCount: number
}

// 使用统计 - 模型排行单项
export interface ModelUsageRankingItem {
  modelName: string
  modelId: string
  count: number
}

// 使用统计 - 按币种分组的预估计费
export interface UsageBillingSummary {
  currency: string
  estimatedCost: number
  inputTokens: number
  outputTokens: number
  messageCount: number
}

interface UsageMessageRow extends UsageActivityRecord, ReplyTrendRecord {}

// 工具事件数据接口
export interface ToolEventData {
  id: string
  sessionId: string
  messageId: string
  toolCallId: string
  toolName: string
  toolDisplayName: string
  sourceLabel: string
  sourceType: string
  permissionLevel: string
  toolArguments: string
  toolResult: string
  status: string
  createdAt: number
  completedAt: number
}

// 服务商配置接口
export interface ProviderConfig {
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
  isPreset: boolean   // 是否为预设供应商
  iconPath: string    // 图标文件路径
  apiPath: string     // API 路径（可选）
  customHeadersJson: string  // 自定义请求头 JSON
  iconType: string    // 图标类型
  textIcon: string    // 文字图标内容
  textIconBgColor: string  // 文字图标背景色
  customImagePath: string  // 自定义图片路径
  balanceConfigJson: string  // 余额查询配置 JSON
  category: string  // 服务商分组分类（standard / coding_plan）
}

// 导出单例实例获取方法
export function getDatabaseService(): DatabaseService {
  return DatabaseService.getInstance()
}
