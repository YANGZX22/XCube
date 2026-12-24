import { preferences } from '@kit.ArkData'
import { Context } from '@kit.AbilityKit'
import { MaterialEffectPreset, normalizeCardMaterialPreset, normalizeNavigationMaterialLevel } from '../config/MaterialEffectPreset'
import { AppError, AppErrorCode, toErrorDetail } from '../models/AppError'
import { DEFAULT_MAX_OUTPUT_TOKENS } from '../models/ChatModels'

// 偏好设置键名常量
export class PreferenceKeys {
  static readonly CURRENT_MODEL_ID: string = 'current_model_id'
  static readonly CURRENT_MODEL_NAME: string = 'current_model_name'
  static readonly CURRENT_PROVIDER_ID: string = 'current_provider_id'
  static readonly CURRENT_ASSISTANT_ID: string = 'current_assistant_id'
  static readonly DEFAULT_TEMPERATURE: string = 'default_temperature'
  static readonly DEFAULT_MAX_TOKENS: string = 'default_max_tokens'
  static readonly THEME_MODE: string = 'theme_mode'
  static readonly SYSTEM_DARK_MODE: string = 'system_dark_mode'
  static readonly LANGUAGE: string = 'language'
  static readonly PROVIDERS_CONFIG: string = 'providers_config'

  // 默认模型配置
  static readonly DEFAULT_CHAT_MODEL_ID: string = 'default_chat_model_id'
  static readonly DEFAULT_CHAT_PROVIDER_ID: string = 'default_chat_provider_id'
  static readonly DEFAULT_CHAT_MODEL_NAME: string = 'default_chat_model_name'
  static readonly DEFAULT_CHAT_PROVIDER_NAME: string = 'default_chat_provider_name'
  static readonly DEFAULT_TITLE_MODEL_ID: string = 'default_title_model_id'
  static readonly DEFAULT_TITLE_PROVIDER_ID: string = 'default_title_provider_id'
  static readonly DEFAULT_TITLE_MODEL_NAME: string = 'default_title_model_name'
  static readonly DEFAULT_TITLE_PROVIDER_NAME: string = 'default_title_provider_name'
  static readonly DEFAULT_SEARCH_OPTIMIZATION_MODEL_ID: string = 'default_search_optimization_model_id'
  static readonly DEFAULT_SEARCH_OPTIMIZATION_PROVIDER_ID: string = 'default_search_optimization_provider_id'
  static readonly DEFAULT_SEARCH_OPTIMIZATION_MODEL_NAME: string = 'default_search_optimization_model_name'
  static readonly DEFAULT_SEARCH_OPTIMIZATION_PROVIDER_NAME: string = 'default_search_optimization_provider_name'
  static readonly DEFAULT_DITTO_MODEL_ID: string = 'default_ditto_model_id'
  static readonly DEFAULT_DITTO_PROVIDER_ID: string = 'default_ditto_provider_id'
  static readonly DEFAULT_DITTO_MODEL_NAME: string = 'default_ditto_model_name'
  static readonly DEFAULT_DITTO_PROVIDER_NAME: string = 'default_ditto_provider_name'

  // Prompt 配置
  static readonly TITLE_PROMPT_TEMPLATE: string = 'title_prompt_template'
  static readonly ARCHIVED_TITLE_PROMPT_TEMPLATE: string = 'archived_title_prompt_template'
  static readonly TITLE_PROMPT_ICON_MIGRATED: string = 'title_prompt_icon_migrated'
  static readonly CUSTOM_SYSTEM_PROMPT: string = 'custom_system_prompt'
  static readonly SYSTEM_PROMPT_ENABLED: string = 'system_prompt_enabled'

  // 搜索服务配置
  static readonly SEARCH_SERVICE_ENABLED: string = 'search_service_enabled'
  static readonly SEARCH_CONVERSATION_ENABLED: string = 'search_conversation_enabled'
  static readonly SEARCH_ENGINE: string = 'search_engine'
  static readonly SEARCH_MAX_RESULTS: string = 'search_max_results'
  static readonly SEARCH_TIMEOUT: string = 'search_timeout'
  static readonly SEARCH_AUTO_TEST: string = 'search_auto_test'
  static readonly WEB_SEARCH_CALL_LIMIT_PER_TURN: string = 'web_search_call_limit_per_turn'
  static readonly KNOWLEDGE_SEARCH_CALL_LIMIT_PER_TURN: string = 'knowledge_search_call_limit_per_turn'
  static readonly SEARCH_QUERY_OPTIMIZATION_ENABLED: string = 'search_query_optimization_enabled'
  static readonly SEARCH_BRAVE_API_KEY: string = 'search_brave_api_key'
  static readonly SEARCH_TAVILY_API_KEY: string = 'search_tavily_api_key'
  static readonly SEARCH_TAVILY_BASE_URL: string = 'search_tavily_base_url'
  static readonly SEARCH_EXA_API_KEY: string = 'search_exa_api_key'
  static readonly SEARCH_EXA_BASE_URL: string = 'search_exa_base_url'
  static readonly SEARCH_BOCHA_API_KEY: string = 'search_bocha_api_key'
  static readonly SEARCH_BOCHA_BASE_URL: string = 'search_bocha_base_url'
  static readonly SEARCH_DEEPSEEK_USE_CURRENT_PROVIDER: string = 'search_deepseek_use_current_provider'
  static readonly SEARCH_DEEPSEEK_API_KEY: string = 'search_deepseek_api_key'
  static readonly SEARCH_DEEPSEEK_BASE_URL: string = 'search_deepseek_base_url'
  static readonly MCP_SERVER_CONFIGS_JSON: string = 'mcp_server_configs_json'
  static readonly CHAT_SELECTED_TOOL_IDS_JSON: string = 'chat_selected_tool_ids_json'
  static readonly MODLENS_GATEWAY_URL: string = 'modlens_gateway_url'
  static readonly MODLENS_GATEWAY_TOKEN: string = 'modlens_gateway_token'
  static readonly BROWSER_SAVE_COOKIES: string = 'browser_save_cookies'
  static readonly BROWSER_OPEN_PAGES_JSON: string = 'browser_open_pages_json'
  static readonly EMAIL_ACCOUNT_CONFIG_JSON: string = 'email_account_config_json'
  static readonly EMAIL_ACCOUNT_SECRET: string = 'email_account_secret'
  static readonly SAVED_PLACES_JSON: string = 'saved_places_json'
  static readonly CHAT_REASONING_LEVEL: string = 'chat_reasoning_level'
  static readonly MODEL_REASONING_LEVELS: string = 'model_reasoning_levels'
  static readonly KNOWLEDGE_CONVERSATION_ENABLED: string = 'knowledge_conversation_enabled'
  static readonly KNOWLEDGE_EMBEDDING_SELECTION_JSON: string = 'knowledge_embedding_selection_json'
  static readonly KNOWLEDGE_RERANK_SELECTION_JSON: string = 'knowledge_rerank_selection_json'
  static readonly KNOWLEDGE_HEADER_COLLAPSED: string = 'knowledge_header_collapsed'
  static readonly SKILL_TOOL_ENABLED: string = 'skill_tool_enabled'
  static readonly SKILL_CONFIGS_JSON: string = 'skill_configs_json'
  static readonly AI_THEME_PALETTE: string = 'ai_theme_palette'
  // 上下文压缩（compact 工具）
  static readonly CONTEXT_COMPACT_ENABLED: string = 'context_compact_enabled'
  static readonly CONTEXT_COMPACT_THRESHOLD_PERCENT: string = 'context_compact_threshold_percent'
  static readonly CONTEXT_COMPACT_MAX_TOKENS: string = 'context_compact_max_tokens'
  // 主题配色
  static readonly COLOR_THEME: string = 'color_theme'
  static readonly CHAT_BACKGROUND_DESIGN: string = 'chat_background_design'
  static readonly DYNAMIC_DAILY_SAYING_ENABLED: string = 'dynamic_daily_saying_enabled'
  static readonly GLOBAL_THEME_WALLPAPER_ENABLED: string = 'global_theme_wallpaper_enabled'
  static readonly DAILY_SAYING_CACHE_JSON: string = 'daily_saying_cache_json'
  static readonly VISUAL_EFFECTS_MODE: string = 'visual_effects_mode'

  // 通知配置
  static readonly NOTIFY_ENABLED: string = 'notify_enabled'
  static readonly NOTIFY_ON_COMPLETE: string = 'notify_on_complete'
  static readonly NOTIFY_ON_FAILED: string = 'notify_on_failed'

  // 握姿自适应配置
  static readonly HAND_ADAPTIVE_ENABLED: string = 'hand_adaptive_enabled'
  static readonly HAND_ADAPTIVE_FOLLOW_TARGET: string = 'hand_adaptive_follow_target'

  // models.dev 能力匹配配置
  static readonly MODELS_DEV_BASE_URL: string = 'models_dev_base_url'
  static readonly MODELS_DEV_ENABLED: string = 'models_dev_enabled'

  // 聊天字体大小
  static readonly CHAT_FONT_SIZE: string = 'chat_font_size'
  static readonly CHAT_SERIF_FONT_ENABLED: string = 'chat_serif_font_enabled'
  static readonly CHAT_SERIF_FONT_FAMILY: string = 'chat_serif_font_family'
  static readonly CHAT_SERIF_CJK_FONT_FAMILY: string = 'chat_serif_cjk_font_family'
  static readonly MARKDOWN_RENDERER: string = 'markdown_renderer'
  static readonly CODE_BLOCK_WRAP_LINES: string = 'code_block_wrap_lines'
  static readonly CODE_BLOCK_SHOW_LINE_NUMBERS: string = 'code_block_show_line_numbers'
  static readonly WORKSPACE_CODE_WRAP_LINES: string = 'workspace_code_wrap_lines'
  static readonly WORKSPACE_CODE_SHOW_LINE_NUMBERS: string = 'workspace_code_show_line_numbers'
  static readonly EXPANDED_SIDEBAR_WIDTH_VP: string = 'expanded_sidebar_width_vp'
  static readonly EXPANDED_RIGHT_PANE_WIDTH_VP: string = 'expanded_right_pane_width_vp'
  static readonly EXPANDED_SPLIT_LIST_WIDTH_VP: string = 'expanded_split_list_width_vp'

  // 聊天输入设置
  static readonly CHAT_INPUT_ENTER_KEY_SEND: string = 'chat_input_enter_key_send'
  static readonly CHAT_HIDE_THINKING: string = 'chat_hide_thinking'
  static readonly CHAT_ORDERED_RESPONSE_HISTORY: string = 'chat_ordered_response_history'
  static readonly CHAT_PASTE_LONG_TEXT_AS_ATTACHMENT: string = 'chat_paste_long_text_as_attachment'
  static readonly CHAT_INFLIGHT_SEND_ACTION: string = 'chat_inflight_send_action'
  static readonly CHAT_AUTO_ARCHIVE_ENABLED: string = 'chat_auto_archive_enabled'
  static readonly CHAT_AUTO_ARCHIVE_DAYS: string = 'chat_auto_archive_days'
  static readonly CANVAS_DOCUMENT_JSON: string = 'canvas_document_json'
  static readonly PLAN_JSON: string = 'plan_json'

  // 播报 / TTS 设置
  static readonly TTS_ENABLED: string = 'tts_enabled'
  static readonly TTS_BACKGROUND_PLAYBACK: string = 'tts_background_playback'
  static readonly TTS_ENGINE: string = 'tts_engine'
  static readonly ELEVENLABS_BASE_URL: string = 'elevenlabs_base_url'
  static readonly ELEVENLABS_API_KEY: string = 'elevenlabs_api_key'
  static readonly ELEVENLABS_VOICE_ID: string = 'elevenlabs_voice_id'
  static readonly ELEVENLABS_MODEL_ID: string = 'elevenlabs_model_id'
  static readonly ELEVENLABS_STABILITY: string = 'elevenlabs_stability'
  static readonly ELEVENLABS_SIMILARITY_BOOST: string = 'elevenlabs_similarity_boost'
  static readonly ELEVENLABS_SPEED: string = 'elevenlabs_speed'
  static readonly MIMO_TTS_BASE_URL: string = 'mimo_tts_base_url'
  static readonly MIMO_TTS_API_KEY: string = 'mimo_tts_api_key'
  static readonly MIMO_TTS_MODEL: string = 'mimo_tts_model'
  static readonly MIMO_TTS_VOICE: string = 'mimo_tts_voice'
  static readonly MIMO_TTS_VOICE_DESCRIPTION: string = 'mimo_tts_voice_description'
  static readonly MIMO_TTS_VOICE_SAMPLE_NAME: string = 'mimo_tts_voice_sample_name'
  static readonly DEEPSEEK_TTS_USE_CONFIGURED_PROVIDER: string = 'deepseek_tts_use_configured_provider'
  static readonly DEEPSEEK_TTS_BASE_URL: string = 'deepseek_tts_base_url'
  static readonly DEEPSEEK_TTS_API_KEY: string = 'deepseek_tts_api_key'
  static readonly DEEPSEEK_TTS_VOICE_ID: string = 'deepseek_tts_voice_id'
  static readonly DEEPSEEK_TTS_FILTER_MARKDOWN: string = 'deepseek_tts_filter_markdown'
  static readonly TTS_CACHE_ENABLED: string = 'tts_cache_enabled'
  static readonly TTS_CACHE_MAX_SIZE_MB: string = 'tts_cache_max_size_mb'
  static readonly TTS_CACHE_RETENTION_HOURS: string = 'tts_cache_retention_hours'

  // 材质效果
  static readonly MATERIAL_TYPE: string = 'material_type'
  static readonly LEGACY_MATERIAL_LEVEL: string = 'material_level'
  static readonly NAVIGATION_MATERIAL_LEVEL: string = 'navigation_material_level'
  static readonly CARD_MATERIAL_PRESET: string = 'card_material_preset'
  static readonly LIGHT_COLOR_MODE: string = 'light_color_mode'
  static readonly FORCE_WRAPPED_MATERIAL_BLUR: string = 'force_wrapped_material_blur'
  static readonly ANIMATED_ICONS_ENABLED: string = 'animated_icons_enabled'
  static readonly PERSONALIZED_CONVERSATION_ICONS_ENABLED: string = 'personalized_conversation_icons_enabled'
  static readonly TABLET_SIDEBAR_SHOW_CONVERSATION_ICONS: string = 'tablet_sidebar_show_conversation_icons'
  static readonly HIDE_NAV_BAR_LABELS: string = 'hide_nav_bar_labels'

  // 版本引导与用户协议确认
  static readonly WHATS_NEW_SHOWN_VERSION: string = 'whats_new_shown_version'
  static readonly LAST_LAUNCHED_APP_VERSION: string = 'last_launched_app_version'
  static readonly USER_AGREEMENT_ACCEPTED_VERSION: string = 'user_agreement_accepted_version'
  static readonly USER_AGREEMENT_ACCEPTED_AT: string = 'user_agreement_accepted_at'

  // WebDAV 同步配置
  static readonly WEBDAV_SERVER_URL: string = 'webdav_server_url'
  static readonly WEBDAV_USERNAME: string = 'webdav_username'
  static readonly WEBDAV_PASSWORD: string = 'webdav_password'
  static readonly WEBDAV_REMOTE_DIR: string = 'webdav_remote_dir'
  static readonly WEBDAV_REMOTE_FILE_NAME: string = 'webdav_remote_file_name'
  static readonly WEBDAV_LAST_SYNC_TIME: string = 'webdav_last_sync_time'
  static readonly WEBDAV_LAST_BACKUP_SIZE: string = 'webdav_last_backup_size'
}

// models.dev 默认基址，PreferenceKeys.MODELS_DEV_BASE_URL 未配置时使用
export const DEFAULT_MODELS_DEV_BASE_URL: string = 'https://models.dev'

// 仅用于清理旧偏好及过滤旧版备份。
export const RETIRED_PREFERENCE_KEYS: ReadonlyArray<string> = [
  'default_translate_model_id',
  'default_translate_provider_id',
  'default_translate_model_name',
  'default_translate_provider_name',
  'translate_prompt_template',
  'translate_target_language',
  'chat_list_immersive_material',
  'knowledge_list_immersive_material'
]

// 主题模式枚举
export enum ThemeMode {
  SYSTEM = 'system',
  LIGHT = 'light',
  DARK = 'dark'
}

// 语言枚举
export enum AppLanguage {
  SYSTEM = 'system',
  ZH_CN = 'zh-CN',
  EN_US = 'en-US'
}

export enum MarkdownRenderer {
  CANGJIE = 'cangjie',
  LV_MARKDOWN_IN = 'lv-markdown-in'
}

export const DEFAULT_MARKDOWN_RENDERER: MarkdownRenderer = MarkdownRenderer.LV_MARKDOWN_IN

export function normalizeMarkdownRenderer(value: string): MarkdownRenderer {
  return value === MarkdownRenderer.CANGJIE ? MarkdownRenderer.CANGJIE : DEFAULT_MARKDOWN_RENDERER
}

export enum ChatInFlightSendAction {
  STEER = 'steer',
  QUEUE = 'queue',
  ASK = 'ask'
}

export const DEFAULT_CHAT_INFLIGHT_SEND_ACTION: ChatInFlightSendAction = ChatInFlightSendAction.ASK
export const CHAT_AUTO_ARCHIVE_DAYS_OPTIONS: number[] = [30, 60, 90, 180]
export const DEFAULT_CHAT_AUTO_ARCHIVE_ENABLED: boolean = false
export const DEFAULT_CHAT_AUTO_ARCHIVE_DAYS: number = 30

export function normalizeChatAutoArchiveDays(days: number): number {
  for (let i = 0; i < CHAT_AUTO_ARCHIVE_DAYS_OPTIONS.length; i++) {
    if (CHAT_AUTO_ARCHIVE_DAYS_OPTIONS[i] === days) {
      return days
    }
  }
  return DEFAULT_CHAT_AUTO_ARCHIVE_DAYS
}

export function normalizeChatInFlightSendAction(value: string | undefined): ChatInFlightSendAction {
  if (value === ChatInFlightSendAction.STEER) {
    return ChatInFlightSendAction.STEER
  }
  if (value === ChatInFlightSendAction.QUEUE) {
    return ChatInFlightSendAction.QUEUE
  }
  return ChatInFlightSendAction.ASK
}

export function normalizeAppLanguageValue(value: string): AppLanguage {
  if (value === '' || value === AppLanguage.SYSTEM || value === 'default') {
    return AppLanguage.SYSTEM
  }

  const normalizedValue = value.replace(/_/g, '-').toLowerCase()
  if (normalizedValue === 'default' || normalizedValue === 'system') {
    return AppLanguage.SYSTEM
  }
  if (normalizedValue.startsWith('zh')) {
    return AppLanguage.ZH_CN
  }
  if (normalizedValue.startsWith('en')) {
    return AppLanguage.EN_US
  }
  return AppLanguage.SYSTEM
}

// 偏好设置服务 - 单例模式
export class PreferencesService {
  private static instance: PreferencesService | null = null
  private dataPreferences: preferences.Preferences | null = null
  private readonly PREFERENCES_NAME: string = 'chatbox_preferences'
  private isInitialized: boolean = false
  private knowledgeHeaderCollapsedCache: boolean = false

  private constructor() {
  }

  static getInstance(): PreferencesService {
    if (PreferencesService.instance === null) {
      PreferencesService.instance = new PreferencesService()
    }
    return PreferencesService.instance
  }

  async initialize(context: Context): Promise<void> {
    if (this.isInitialized) {
      return
    }
    try {
      // 获取偏好设置实例
      this.dataPreferences = await preferences.getPreferences(context, this.PREFERENCES_NAME)
      await this.removeRetiredPreferences(this.dataPreferences)
      await this.migrateLegacyReasoningLevel(this.dataPreferences)
      try {
        const collapsed = await this.dataPreferences.get(PreferenceKeys.KNOWLEDGE_HEADER_COLLAPSED, false)
        this.knowledgeHeaderCollapsedCache = Boolean(collapsed)
      } catch (_error) {
        this.knowledgeHeaderCollapsedCache = false
      }
      // 标记为已初始化
      this.isInitialized = true
    } catch (error) {
      // 捕获并记录初始化错误
      console.error('PreferencesService', `Failed to initialize preferences: ${JSON.stringify(error)}`)
      throw new AppError(
        AppErrorCode.PREFERENCES_INIT_FAILED,
        '偏好设置初始化失败',
        toErrorDetail(error as Object),
        false
      )
    }
  }

  private async removeRetiredPreferences(store: preferences.Preferences): Promise<void> {
    try {
      let changed = false
      for (const key of RETIRED_PREFERENCE_KEYS) {
        if (store.hasSync(key)) {
          store.deleteSync(key)
          changed = true
        }
      }
      if (changed) {
        await store.flush()
      }
    } catch (error) {
      console.warn('PreferencesService', `Failed to clean up retired preferences: ${JSON.stringify(error)}`)
    }
  }

  private async migrateLegacyReasoningLevel(store: preferences.Preferences): Promise<void> {
    try {
      if (store.hasSync(PreferenceKeys.MODEL_REASONING_LEVELS) || !store.hasSync(PreferenceKeys.CHAT_REASONING_LEVEL)) return
      const provider = store.getSync(PreferenceKeys.CURRENT_PROVIDER_ID, '')
      const model = store.getSync(PreferenceKeys.CURRENT_MODEL_ID, '')
      const level = store.getSync(PreferenceKeys.CHAT_REASONING_LEVEL, '')
      const levels: Record<string, string> = {}
      if (typeof provider === 'string' && provider && typeof model === 'string' && model &&
        typeof level === 'string' && level) {
        levels[JSON.stringify([provider, model])] = level
      }
      store.putSync(PreferenceKeys.MODEL_REASONING_LEVELS, JSON.stringify(levels))
      await store.flush()
    } catch (error) {
      console.warn('PreferencesService', 'Failed to migrate the legacy reasoning level', error)
    }
  }

  private readModelReasoningLevels(): Record<string, string> {
    try {
      const raw = this.dataPreferences?.getSync(PreferenceKeys.MODEL_REASONING_LEVELS, '')
      if (typeof raw === 'string' && raw !== '') {
        const levels = JSON.parse(raw) as Record<string, string>
        if (levels !== null && typeof levels === 'object' && !Array.isArray(levels)) return levels
      }
    } catch (error) {
      console.warn('PreferencesService', 'Failed to read model reasoning levels', error)
    }
    return {}
  }

  getModelReasoningLevel(providerId: string, modelId: string): string {
    const level = this.readModelReasoningLevels()[JSON.stringify([providerId, modelId])]
    return typeof level === 'string' ? level : ''
  }

  async rememberModelReasoningLevel(providerId: string, modelId: string, level: string): Promise<void> {
    if (!this.dataPreferences || !providerId || !modelId || !level) return
    const levels = this.readModelReasoningLevels()
    const key = JSON.stringify([providerId, modelId])
    if (levels[key] === level) return
    levels[key] = level
    // 先同步更新 Preferences 的内存值，让快速换档、换模型和另一个聊天页都看到最新选择。
    this.dataPreferences.putSync(PreferenceKeys.MODEL_REASONING_LEVELS, JSON.stringify(levels))
    await this.dataPreferences.flush()
  }

  // 获取字符串值
  async getString(key: string, defaultValue: string = ''): Promise<string> {
    if (this.dataPreferences === null) {
      return defaultValue
    }
    try {
      const value = await this.dataPreferences.get(key, defaultValue)
      return value as string
    } catch (error) {
      console.error('PreferencesService', `Failed to get string: ${JSON.stringify(error)}`)
      return defaultValue
    }
  }

  // 设置字符串值
  async setString(key: string, value: string, throwOnError: boolean = false): Promise<void> {
    if (this.dataPreferences === null) {
      if (throwOnError) throw new Error('偏好设置尚未就绪')
      return
    }
    try {
      await this.dataPreferences.put(key, value)
      await this.dataPreferences.flush()
    } catch (error) {
      console.error('PreferencesService', `Failed to set string: ${JSON.stringify(error)}`)
      if (throwOnError) throw new Error(`偏好设置保存失败：${toErrorDetail(error as Object)}`)
    }
  }

  // Persist the approved palette and selected theme in a single preferences flush.
  async saveAiThemeSelection(themeId: string, palette: string): Promise<void> {
    const store = this.dataPreferences
    if (!store) throw new Error('偏好设置尚未就绪')
    const keys = [PreferenceKeys.AI_THEME_PALETTE, PreferenceKeys.COLOR_THEME]
    const previous = new Map<string, preferences.ValueType>()
    for (const key of keys) {
      if (store.hasSync(key)) previous.set(key, store.getSync(key, ''))
    }
    try {
      store.putSync(PreferenceKeys.AI_THEME_PALETTE, palette)
      store.putSync(PreferenceKeys.COLOR_THEME, themeId)
      await store.flush()
    } catch (error) {
      for (const key of keys) {
        const value = previous.get(key)
        if (value !== undefined) store.putSync(key, value)
        else store.deleteSync(key)
      }
      throw error as Error
    }
  }

  // 获取数值
  async getNumber(key: string, defaultValue: number = 0): Promise<number> {
    if (this.dataPreferences === null) {
      return defaultValue
    }
    try {
      const value = await this.dataPreferences.get(key, defaultValue)
      return value as number
    } catch (error) {
      console.error('PreferencesService', `Failed to get number: ${JSON.stringify(error)}`)
      return defaultValue
    }
  }

  // 设置数值
  async setNumber(key: string, value: number, throwOnError: boolean = false): Promise<void> {
    if (this.dataPreferences === null) {
      if (throwOnError) throw new Error('偏好设置尚未就绪')
      return
    }
    try {
      await this.dataPreferences.put(key, value)
      await this.dataPreferences.flush()
    } catch (error) {
      console.error('PreferencesService', `Failed to set number: ${JSON.stringify(error)}`)
      if (throwOnError) throw new Error(`偏好设置保存失败：${toErrorDetail(error as Object)}`)
    }
  }

  // 获取布尔值
  async getBoolean(key: string, defaultValue: boolean = false): Promise<boolean> {
    if (this.dataPreferences === null) {
      return defaultValue
    }
    try {
      const value = await this.dataPreferences.get(key, defaultValue)
      return value as boolean
    } catch (error) {
      console.error('PreferencesService', `Failed to get boolean: ${JSON.stringify(error)}`)
      return defaultValue
    }
  }

  // 设置布尔值
  async setBoolean(key: string, value: boolean, throwOnError: boolean = false): Promise<void> {
    if (this.dataPreferences === null) {
      if (throwOnError) throw new Error('偏好设置尚未就绪')
      return
    }
    try {
      await this.dataPreferences.put(key, value)
      await this.dataPreferences.flush()
    } catch (error) {
      console.error('PreferencesService', `Failed to set boolean: ${JSON.stringify(error)}`)
      if (throwOnError) throw new Error(`偏好设置保存失败：${toErrorDetail(error as Object)}`)
    }
  }

  // 删除键值
  async remove(key: string): Promise<void> {
    if (this.dataPreferences === null) {
      return
    }
    try {
      await this.dataPreferences.delete(key)
      await this.dataPreferences.flush()
    } catch (error) {
      console.error('PreferencesService', `Failed to remove key: ${JSON.stringify(error)}`)
    }
  }

  // 检查键是否存在
  async has(key: string): Promise<boolean> {
    if (this.dataPreferences === null) {
      return false
    }
    try {
      return await this.dataPreferences.has(key)
    } catch (error) {
      console.error('PreferencesService', `Failed to check key: ${JSON.stringify(error)}`)
      return false
    }
  }

  // 获取所有键值对
  async getAll(): Promise<Map<string, preferences.ValueType>> {
    const result = new Map<string, preferences.ValueType>()
    if (this.dataPreferences === null) {
      return result
    }
    try {
      const allData = await this.dataPreferences.getAll()
      const keys = Object.keys(allData)
      for (let i = 0; i < keys.length; i++) {
        const key = keys[i]
        // 使用 get 方法逐个读取，避免索引访问
        const value = await this.dataPreferences.get(key, '')
        result.set(key, value)
      }
    } catch (error) {
      console.error('PreferencesService', `Failed to get all preferences: ${JSON.stringify(error)}`)
    }
    return result
  }

  // 设置任意类型值（批量导入用）
  async putValue(key: string, value: preferences.ValueType): Promise<void> {
    if (this.dataPreferences === null) {
      return
    }
    try {
      await this.dataPreferences.put(key, value)
      await this.dataPreferences.flush()
    } catch (error) {
      console.error('PreferencesService', `Failed to put value: ${JSON.stringify(error)}`)
    }
  }

  // 清空所有数据
  async clear(): Promise<void> {
    if (this.dataPreferences === null) {
      return
    }
    try {
      await this.dataPreferences.clear()
      await this.dataPreferences.flush()
    } catch (error) {
      console.error('PreferencesService', `Failed to clear preferences: ${JSON.stringify(error)}`)
    }
  }

  // ============ 便捷方法 ============

  // 获取当前选中的模型ID
  async getCurrentModelId(): Promise<string> {
    return await this.getString(PreferenceKeys.CURRENT_MODEL_ID, '')
  }

  // 设置当前选中的模型ID
  async setCurrentModelId(modelId: string): Promise<void> {
    await this.setString(PreferenceKeys.CURRENT_MODEL_ID, modelId)
  }

  // 获取当前选中的模型名称
  async getCurrentModelName(): Promise<string> {
    return await this.getString(PreferenceKeys.CURRENT_MODEL_NAME, '')
  }

  // 设置当前选中的模型名称
  async setCurrentModelName(modelName: string): Promise<void> {
    await this.setString(PreferenceKeys.CURRENT_MODEL_NAME, modelName)
  }

  // 获取当前选中的服务商ID
  async getCurrentProviderId(): Promise<string> {
    return await this.getString(PreferenceKeys.CURRENT_PROVIDER_ID, '')
  }

  // 设置当前选中的服务商ID
  async setCurrentProviderId(providerId: string): Promise<void> {
    await this.setString(PreferenceKeys.CURRENT_PROVIDER_ID, providerId)
  }

  async getCurrentAssistantId(): Promise<string> {
    return await this.getString(PreferenceKeys.CURRENT_ASSISTANT_ID, 'default')
  }

  async setCurrentAssistantId(assistantId: string): Promise<void> {
    await this.setString(PreferenceKeys.CURRENT_ASSISTANT_ID, assistantId !== '' ? assistantId : 'default')
  }

  // 获取默认温度
  async getDefaultTemperature(): Promise<number> {
    return await this.getNumber(PreferenceKeys.DEFAULT_TEMPERATURE, 0.7)
  }

  // 设置默认温度
  async setDefaultTemperature(temperature: number): Promise<void> {
    await this.setNumber(PreferenceKeys.DEFAULT_TEMPERATURE, temperature)
  }

  // 获取默认最大token数
  async getDefaultMaxTokens(): Promise<number> {
    return await this.getNumber(PreferenceKeys.DEFAULT_MAX_TOKENS, DEFAULT_MAX_OUTPUT_TOKENS)
  }

  // 设置默认最大token数
  async setDefaultMaxTokens(maxTokens: number): Promise<void> {
    await this.setNumber(PreferenceKeys.DEFAULT_MAX_TOKENS, maxTokens)
  }

  // 获取主题模式
  async getThemeMode(): Promise<ThemeMode> {
    const mode = await this.getString(PreferenceKeys.THEME_MODE, ThemeMode.SYSTEM)
    return mode as ThemeMode
  }

  // 设置主题模式
  async setThemeMode(mode: ThemeMode): Promise<void> {
    await this.setString(PreferenceKeys.THEME_MODE, mode)
  }

  async getVisualEffectsMode(): Promise<string> {
    return await this.getString(PreferenceKeys.VISUAL_EFFECTS_MODE, 'off')
  }

  async setVisualEffectsMode(mode: string): Promise<void> {
    await this.setString(PreferenceKeys.VISUAL_EFFECTS_MODE, mode)
  }

  async getChatBackgroundDesign(): Promise<string> {
    return await this.getString(PreferenceKeys.CHAT_BACKGROUND_DESIGN, '')
  }

  async setChatBackgroundDesign(design: string): Promise<void> {
    await this.setString(PreferenceKeys.CHAT_BACKGROUND_DESIGN, design, true)
  }

  async getDynamicDailySayingEnabled(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.DYNAMIC_DAILY_SAYING_ENABLED, false)
  }

  async setDynamicDailySayingEnabled(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.DYNAMIC_DAILY_SAYING_ENABLED, enabled)
  }

  async getGlobalThemeWallpaperEnabled(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.GLOBAL_THEME_WALLPAPER_ENABLED, false)
  }

  async setGlobalThemeWallpaperEnabled(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.GLOBAL_THEME_WALLPAPER_ENABLED, enabled)
  }

  // 获取语言设置
  async getLanguage(): Promise<AppLanguage> {
    const lang = await this.getString(PreferenceKeys.LANGUAGE, AppLanguage.SYSTEM)
    return normalizeAppLanguageValue(lang)
  }

  // 设置语言
  async setLanguage(lang: AppLanguage): Promise<void> {
    await this.setString(PreferenceKeys.LANGUAGE, lang)
  }

  // 获取通知总开关
  async getNotifyEnabled(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.NOTIFY_ENABLED, true)
  }

  // 设置通知总开关
  async setNotifyEnabled(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.NOTIFY_ENABLED, enabled)
  }

  // 获取“完成时通知”开关
  async getNotifyOnComplete(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.NOTIFY_ON_COMPLETE, true)
  }

  // 设置“完成时通知”开关
  async setNotifyOnComplete(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.NOTIFY_ON_COMPLETE, enabled)
  }

  // 获取“失败时通知”开关
  async getNotifyOnFailed(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.NOTIFY_ON_FAILED, true)
  }

  // 设置”失败时通知”开关
  async setNotifyOnFailed(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.NOTIFY_ON_FAILED, enabled)
  }

  // 获取聊天字体大小
  async getChatFontSize(): Promise<number> {
    return await this.getNumber(PreferenceKeys.CHAT_FONT_SIZE, 15)
  }

  // 设置聊天字体大小
  async setChatFontSize(size: number): Promise<void> {
    await this.setNumber(PreferenceKeys.CHAT_FONT_SIZE, size)
  }

  // 获取聊天气泡是否使用衬线字体
  async getChatSerifFontEnabled(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.CHAT_SERIF_FONT_ENABLED, false)
  }

  // 设置聊天气泡是否使用衬线字体
  async setChatSerifFontEnabled(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.CHAT_SERIF_FONT_ENABLED, enabled)
  }

  async getChatSerifFontFamily(): Promise<string> {
    return await this.getString(PreferenceKeys.CHAT_SERIF_FONT_FAMILY, 'common')
  }

  async setChatSerifFontFamily(fontFamily: string): Promise<void> {
    await this.setString(PreferenceKeys.CHAT_SERIF_FONT_FAMILY, fontFamily)
  }

  async getChatSerifCjkFontFamily(): Promise<string> {
    return await this.getString(PreferenceKeys.CHAT_SERIF_CJK_FONT_FAMILY, 'source_han')
  }

  async setChatSerifCjkFontFamily(fontFamily: string): Promise<void> {
    await this.setString(PreferenceKeys.CHAT_SERIF_CJK_FONT_FAMILY, fontFamily)
  }

  async getMarkdownRenderer(): Promise<MarkdownRenderer> {
    const renderer = await this.getString(PreferenceKeys.MARKDOWN_RENDERER, DEFAULT_MARKDOWN_RENDERER)
    return normalizeMarkdownRenderer(renderer)
  }

  async setMarkdownRenderer(renderer: MarkdownRenderer): Promise<void> {
    await this.setString(PreferenceKeys.MARKDOWN_RENDERER, normalizeMarkdownRenderer(renderer))
  }

  // 获取聊天输入框回车键是否发送
  async getChatInputEnterKeySend(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.CHAT_INPUT_ENTER_KEY_SEND, false)
  }

  // 设置聊天输入框回车键是否发送
  async setChatInputEnterKeySend(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.CHAT_INPUT_ENTER_KEY_SEND, enabled)
  }

  async getChatOrderedResponseHistory(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.CHAT_ORDERED_RESPONSE_HISTORY, false)
  }

  async setChatOrderedResponseHistory(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.CHAT_ORDERED_RESPONSE_HISTORY, enabled)
  }

  async getChatHideThinking(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.CHAT_HIDE_THINKING, false)
  }

  async setChatHideThinking(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.CHAT_HIDE_THINKING, enabled)
  }

  async getChatPasteLongTextAsAttachment(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.CHAT_PASTE_LONG_TEXT_AS_ATTACHMENT, true)
  }

  async setChatPasteLongTextAsAttachment(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.CHAT_PASTE_LONG_TEXT_AS_ATTACHMENT, enabled)
  }

  async getChatInFlightSendAction(): Promise<ChatInFlightSendAction> {
    const raw = await this.getString(
      PreferenceKeys.CHAT_INFLIGHT_SEND_ACTION,
      DEFAULT_CHAT_INFLIGHT_SEND_ACTION
    )
    return normalizeChatInFlightSendAction(raw)
  }

  async setChatInFlightSendAction(action: ChatInFlightSendAction): Promise<void> {
    await this.setString(
      PreferenceKeys.CHAT_INFLIGHT_SEND_ACTION,
      normalizeChatInFlightSendAction(action)
    )
  }

  async getChatAutoArchiveEnabled(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.CHAT_AUTO_ARCHIVE_ENABLED, DEFAULT_CHAT_AUTO_ARCHIVE_ENABLED)
  }

  async setChatAutoArchiveEnabled(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.CHAT_AUTO_ARCHIVE_ENABLED, enabled)
  }

  async getChatAutoArchiveDays(): Promise<number> {
    const raw = await this.getNumber(PreferenceKeys.CHAT_AUTO_ARCHIVE_DAYS, DEFAULT_CHAT_AUTO_ARCHIVE_DAYS)
    return normalizeChatAutoArchiveDays(raw)
  }

  async setChatAutoArchiveDays(days: number): Promise<void> {
    await this.setNumber(PreferenceKeys.CHAT_AUTO_ARCHIVE_DAYS, normalizeChatAutoArchiveDays(days))
  }

  // 获取材质类型
  async getMaterialType(): Promise<number> {
    return await this.getNumber(PreferenceKeys.MATERIAL_TYPE, 100) // ADAPTIVE
  }

  // 设置材质类型
  async setMaterialType(materialType: number): Promise<void> {
    await this.setNumber(PreferenceKeys.MATERIAL_TYPE, materialType)
  }

  private async readMaterialPreference(key: string, defaultValue: number): Promise<number> {
    const value = await this.getNumber(key, -1)
    return value === -1 ? this.getNumber(PreferenceKeys.LEGACY_MATERIAL_LEVEL, defaultValue) : value
  }

  async getMaterialLevel(): Promise<number> {
    return normalizeNavigationMaterialLevel(await this.readMaterialPreference(
      PreferenceKeys.NAVIGATION_MATERIAL_LEVEL, MaterialEffectPreset.STRONG))
  }

  async setMaterialLevel(materialLevel: number): Promise<void> {
    await this.setNumber(PreferenceKeys.NAVIGATION_MATERIAL_LEVEL, normalizeNavigationMaterialLevel(materialLevel), true)
  }

  async getCardMaterialPreset(): Promise<MaterialEffectPreset> {
    return normalizeCardMaterialPreset(await this.readMaterialPreference(
      PreferenceKeys.CARD_MATERIAL_PRESET, MaterialEffectPreset.BALANCED))
  }

  async setCardMaterialPreset(preset: number): Promise<void> {
    await this.setNumber(PreferenceKeys.CARD_MATERIAL_PRESET, normalizeCardMaterialPreset(preset), true)
  }

  // 获取光效颜色模式
  async getLightColorMode(): Promise<string> {
    return await this.getString(PreferenceKeys.LIGHT_COLOR_MODE, 'default')
  }

  // 设置光效颜色模式
  async setLightColorMode(mode: string): Promise<void> {
    await this.setString(PreferenceKeys.LIGHT_COLOR_MODE, mode)
  }

  async getForceWrappedMaterialBlur(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.FORCE_WRAPPED_MATERIAL_BLUR, false)
  }

  async setForceWrappedMaterialBlur(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.FORCE_WRAPPED_MATERIAL_BLUR, enabled, true)
  }

  async getAnimatedIconsEnabled(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.ANIMATED_ICONS_ENABLED, true)
  }

  async setAnimatedIconsEnabled(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.ANIMATED_ICONS_ENABLED, enabled, true)
  }

  async getPersonalizedConversationIconsEnabled(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.PERSONALIZED_CONVERSATION_ICONS_ENABLED, true)
  }

  async setPersonalizedConversationIconsEnabled(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.PERSONALIZED_CONVERSATION_ICONS_ENABLED, enabled, true)
  }

  async getTabletSidebarShowConversationIcons(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.TABLET_SIDEBAR_SHOW_CONVERSATION_ICONS, false)
  }

  async setTabletSidebarShowConversationIcons(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.TABLET_SIDEBAR_SHOW_CONVERSATION_ICONS, enabled, true)
  }

  async getHideNavBarLabels(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.HIDE_NAV_BAR_LABELS, false)
  }

  async setHideNavBarLabels(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.HIDE_NAV_BAR_LABELS, enabled, true)
  }

  async getCodeBlockWrapLines(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.CODE_BLOCK_WRAP_LINES, false)
  }

  async setCodeBlockWrapLines(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.CODE_BLOCK_WRAP_LINES, enabled, true)
  }

  async getCodeBlockShowLineNumbers(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.CODE_BLOCK_SHOW_LINE_NUMBERS, false)
  }

  async setCodeBlockShowLineNumbers(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.CODE_BLOCK_SHOW_LINE_NUMBERS, enabled, true)
  }

  async getWorkspaceCodeWrapLines(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.WORKSPACE_CODE_WRAP_LINES, false)
  }

  async setWorkspaceCodeWrapLines(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.WORKSPACE_CODE_WRAP_LINES, enabled, true)
  }

  async getWorkspaceCodeShowLineNumbers(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.WORKSPACE_CODE_SHOW_LINE_NUMBERS, false)
  }

  async setWorkspaceCodeShowLineNumbers(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.WORKSPACE_CODE_SHOW_LINE_NUMBERS, enabled, true)
  }

  async getWhatsNewShownVersion(): Promise<string> {
    return await this.getString(PreferenceKeys.WHATS_NEW_SHOWN_VERSION, '')
  }

  async setWhatsNewShownVersion(version: string): Promise<void> {
    await this.setString(PreferenceKeys.WHATS_NEW_SHOWN_VERSION, version)
  }

  async getLastLaunchedAppVersion(): Promise<string> {
    return await this.getString(PreferenceKeys.LAST_LAUNCHED_APP_VERSION, '')
  }

  async setLastLaunchedAppVersion(version: string): Promise<void> {
    await this.setString(PreferenceKeys.LAST_LAUNCHED_APP_VERSION, version)
  }

  async getUserAgreementAcceptedVersion(): Promise<string> {
    return await this.getString(PreferenceKeys.USER_AGREEMENT_ACCEPTED_VERSION, '')
  }

  async getUserAgreementAcceptedAt(): Promise<number> {
    return await this.getNumber(PreferenceKeys.USER_AGREEMENT_ACCEPTED_AT, 0)
  }

  async setUserAgreementAccepted(version: string, acceptedAt: number = Date.now()): Promise<void> {
    await this.setString(PreferenceKeys.USER_AGREEMENT_ACCEPTED_VERSION, version)
    await this.setNumber(PreferenceKeys.USER_AGREEMENT_ACCEPTED_AT, acceptedAt)
  }

  async clearUserAgreementAccepted(): Promise<void> {
    await this.setString(PreferenceKeys.USER_AGREEMENT_ACCEPTED_VERSION, '')
    await this.setNumber(PreferenceKeys.USER_AGREEMENT_ACCEPTED_AT, 0)
  }

  getKnowledgeHeaderCollapsedSync(): boolean {
    return this.knowledgeHeaderCollapsedCache
  }

  async getKnowledgeHeaderCollapsed(): Promise<boolean> {
    const collapsed = await this.getBoolean(PreferenceKeys.KNOWLEDGE_HEADER_COLLAPSED, false)
    this.knowledgeHeaderCollapsedCache = collapsed
    return collapsed
  }

  async setKnowledgeHeaderCollapsed(collapsed: boolean): Promise<void> {
    this.knowledgeHeaderCollapsedCache = collapsed
    await this.setBoolean(PreferenceKeys.KNOWLEDGE_HEADER_COLLAPSED, collapsed)
  }
}

// 导出单例实例获取方法
export function getPreferencesService(): PreferencesService {
  return PreferencesService.getInstance()
}
