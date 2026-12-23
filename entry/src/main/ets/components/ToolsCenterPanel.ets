import { isBuiltinSkillId, SKILL_CATALOG_UPDATED } from '../config/BuiltinSkillIds'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { AdaptiveBindSheetSize, withAdaptiveSheetOptions } from '../utils/AdaptiveSheetOptions'
import { SettingsSectionHeading } from './settings/SettingsSectionHeading'
import { getSettingsTypography, SETTINGS_HEADING_CONTENT_GAP, SETTINGS_SUBTITLE_LINE_HEIGHT } from './settings/SettingsTypography'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from './ImmersiveListSurface'
import { ImmersiveFieldSurface } from './ImmersiveFieldSurface'
import { ToolConfig, SearchEngine, ToolSourceType } from '../models/ChatModels'
import { McpAuthType, McpServerConfig } from '../models/McpModels'
import { ToolRegistry } from '../services/ToolRegistry'
import { BUILTIN_BROWSER_TOOL_ID } from '../services/BuiltinBrowserPolicy'
import { getBuiltinBrowserManager } from '../services/BuiltinBrowserManager'
import { BrowserSettingsSheet } from './BrowserSettingsSheet'
import { McpService } from '../services/McpService'
import { picker } from '@kit.CoreFileKit'
import { readPickedSkillTree } from '../services/SkillPackageStorage'
import { SkillDocumentsEditor, SkillDraftDocument } from './SkillDocumentsEditor'
import { showSkillDeleteDialog } from './SkillDeleteDialog'
import { SettingsActionButton } from './settings/SettingsActionButton'
import { DiscoveredSkillPackage, editSkillEntry, readStoredSkillMetadata, isSkillMarkdown, SKILL_ENTRY, SkillFile, skillFileText,
  skillTextFile } from '../utils/SkillPackage'
import { SkillBatchImportItem, SkillConfig, SkillService } from '../services/SkillService'
import { ServiceRegistry } from '../services/ServiceRegistry'
import {
  COMPACT_TOOL_ID,
  KNOWLEDGE_SEARCH_TOOL_ID,
  MODLENS_READ_IMAGE_TOOL_ID,
  READ_LINKED_CONVERSATION_TOOL_ID,
  registerBuiltinTools,
  SAVED_PLACES_TOOL_ID,
  SUB_AGENT_MESSAGE_TOOL_ID,
  SUB_AGENT_RESULT_TOOL_ID,
  USE_SKILL_TOOL_ID
} from '../config/BuiltinTools'
import { MODLENS_DEFAULT_GATEWAY_URL } from '../services/ModLensVisionService'
import { ContextCompactionService } from '../services/ContextCompactionService'
import {
  COMPACT_THRESHOLD_PERCENT_STEP,
  CONTEXT_LIMIT_TOKENS_STEP,
  DEFAULT_COMPACT_THRESHOLD_PERCENT,
  DEFAULT_CONTEXT_LIMIT_TOKENS,
  MAX_COMPACT_THRESHOLD_PERCENT,
  MAX_CONTEXT_LIMIT_TOKENS,
  MIN_COMPACT_THRESHOLD_PERCENT,
  MIN_CONTEXT_LIMIT_TOKENS,
  formatTokenCount
} from '../utils/ContextWindowUtils'
import { getPreferencesService, PreferencesService, PreferenceKeys } from '../services/PreferencesService'
import {
  MAX_RETRIEVAL_CALL_LIMIT,
  normalizeRetrievalCallLimit,
  UNLIMITED_RETRIEVAL_CALL_LIMIT
} from '../config/RetrievalCallLimit'
import { showSnackBar, SnackBarDisplayOptions, SnackBarTone } from '../utils/ToastUtil'
import { getAppUiState } from '../state/AppUiState'
import { getAppPageBackgroundColor } from './AppThemeBackgroundLayer'
import { formatLocalizedCount, pickLocalizedText } from '../utils/LocalizedTextUtils'
import {
  APP_MENU_BORDER_RADIUS,
  APP_MENU_ITEM_FONT,
  createMenuSymbolIcon,
  getAppMenuOptions,
  getStaticSheetMaterial,
  shouldUseWrappedMaterial
} from '../utils/WrappedMaterialSupport'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { ChatFloatingImmersiveButton } from './ChatFloatingImmersiveButton'
import { HDS_SHEET_CONTENT_TOP_PADDING, HdsSheetContainer } from './HdsSheetContainer'
import {
  getSheetSectionCardBg,
  getSheetSectionCardBorder,
  SETTINGS_FORM_FIELD_HEIGHT,
  SETTINGS_FORM_FIELD_PADDING_X,
  SETTINGS_FORM_FIELD_RADIUS,
  SETTINGS_FORM_VALUE_FONT_SIZE,
  SETTINGS_SHEET_ACTION_BUTTON_HEIGHT,
  SETTINGS_SHEET_CARD_PADDING,
  SETTINGS_SHEET_FIELD_GAP,
  SETTINGS_SHEET_SECTION_GAP,
  SettingsFormSelect
} from './settings/SettingsFormSelect'
import { SavedPlacesCard } from './SavedPlacesCard'
import { EmailAccountSettingsCard } from './EmailAccountSettingsCard'
import { DittoAvatar } from './ditto/DittoAvatar'
import { DittoMood } from '../models/DittoModels'
import { getLocalizedBuiltinToolDescription, getLocalizedBuiltinToolName } from '../utils/ToolDisplayTextUtils'
import {
  buildCustomHeadersJson,
  isSensitiveCustomHeaderName,
  normalizeCustomHeaderName,
  parseCustomHeaderEntries,
  validateCustomHeaderEntries
} from '../utils/CustomHeaderUtils'
import { DEEPSEEK_WEB_SEARCH_DEFAULT_BASE_URL } from '../utils/DeepSeekWebSearchUtils'
import { resolveToolSymbolResource } from '../utils/ToolIconUtils'
import {
  BuiltinToolCategory,
  getBuiltinToolCategory,
  getBuiltinToolCategoryTitle,
  sortToolsForDisplay
} from '../utils/ToolDisplayOrderUtils'

@ObservedV2
class McpHeaderEntry {
  @Trace id: string = ''
  @Trace name: string = ''
  @Trace value: string = ''

  constructor(id: string = '', name: string = '', value: string = '') {
    this.id = id
    this.name = name
    this.value = value
  }
}


@ComponentV2
export struct ToolsCenterPanel {
  @Param showHeader: boolean = true
  @Param contentMaxWidth: number = 99999
  @Param contentBottomPadding: number = 24
  @Param contentTopPadding: number = 0
  @Param contentScroller: Scroller = new Scroller()
  @Local builtinTools: ToolConfig[] = []
  @Local searchServiceEnabled: boolean = false
  @Local searchEngine: SearchEngine = SearchEngine.BING
  @Local searchEngineSelectedIndex: number = 0
  @Local searchEngineDisplayValue: string = 'Bing(local)'
  @Local searchBraveApiKey: string = ''
  @Local searchTavilyApiKey: string = ''
  @Local searchTavilyBaseUrl: string = 'https://api.tavily.com'
  @Local searchExaApiKey: string = ''
  @Local searchExaBaseUrl: string = 'https://api.exa.ai'
  @Local searchBochaApiKey: string = ''
  @Local searchBochaBaseUrl: string = 'https://api.bochaai.com'
  @Local searchDeepSeekUseCurrentProvider: boolean = true
  @Local searchDeepSeekApiKey: string = ''
  @Local searchDeepSeekBaseUrl: string = DEEPSEEK_WEB_SEARCH_DEFAULT_BASE_URL
  @Local searchQueryOptimizationEnabled: boolean = false
  @Local webSearchCallLimit: number = UNLIMITED_RETRIEVAL_CALL_LIMIT
  @Local knowledgeSearchCallLimit: number = UNLIMITED_RETRIEVAL_CALL_LIMIT
  @Local isLoading: boolean = false
  @Local isRefreshingMcpServers: boolean = false
  @Local showSearchConfigSheet: boolean = false
  @Local showModLensConfigSheet: boolean = false
  @Local showBrowserConfigSheet: boolean = false
  @Local modLensGatewayUrl: string = ''
  @Local modLensGatewayToken: string = ''
  @Local modLensConnectionMessage: string = ''
  @Local modLensConnectionOk: boolean = false
  @Local isTestingModLens: boolean = false
  @Local isSavingModLens: boolean = false
  @Local enableModLensAfterSave: boolean = false
  @Local contextCompactEnabled: boolean = true
  @Local contextCompactThresholdPercent: number = DEFAULT_COMPACT_THRESHOLD_PERCENT
  @Local contextCompactMaxTokens: number = DEFAULT_CONTEXT_LIMIT_TOKENS
  @Local skillToolEnabled: boolean = false
  @Local skills: SkillConfig[] = []
  @Local showSkillConfigSheet: boolean = false
  @Local skillForm: SkillConfig = new SkillConfig()
  @Local skillFormName: string = ''
  @Local skillFormDescription: string = ''
  @Local skillFormEnabled: boolean = true
  @Local skillDocuments: SkillDraftDocument[] = []
  @Local skillReadOnly: boolean = false
  @Local isOpeningSkill: boolean = false
  @Local isImportingSkillDocs: boolean = false
  private originalSkillEntry: string = ''
  private skillResources: SkillFile[] = []
  @Local isSavingSkill: boolean = false
  @Local showSkillTreeImportSheet: boolean = false
  @Local skillTreeImportCandidates: DiscoveredSkillPackage[] = []
  @Local skillTreeImportSelectedKeys: string[] = []
  @Local skillTreeImportGroupName: string = ''
  @Local skillTreeImportOverwrite: boolean = false
  @Local isImportingSkillTree: boolean = false
  @Local mcpServers: McpServerConfig[] = []
  @Local showMcpServerSheet: boolean = false
  @Local editingMcpServerId: string = ''
  @Local mcpFormName: string = ''
  @Local mcpFormBaseUrl: string = ''
  @Local mcpFormAuthToken: string = ''
  @Local mcpFormCustomHeadersJson: string = ''
  @Local mcpFormCustomHeaderEntries: McpHeaderEntry[] = []
  @Local showMcpCustomHeadersEditor: boolean = false
  @Local mcpFormEnabled: boolean = true
  @Local mcpFormAuthType: string = McpAuthType.NONE
  @Local mcpAuthTypeSelectedIndex: number = 0
  @Local isSavingMcpServer: boolean = false
  @Local selectedToolIds: string[] = []

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private toolRegistry: ToolRegistry = ServiceRegistry.toolRegistry()
  private mcpService: McpService = ServiceRegistry.mcp()
  private skillService: SkillService = ServiceRegistry.skill()
  private preferencesService: PreferencesService = getPreferencesService()
  private readonly searchToolId: string = 'web_search'
  private readonly searchEngineOptions: Array<SelectOption> = [
    { value: 'Bing(local)' },
    { value: 'Brave Search' },
    { value: 'Tavily' },
    { value: 'Exa' },
    { value: '博查(Bocha)' },
    { value: 'DeepSeek Web Search' }
  ]
  private readonly mcpAuthTypeOptions: Array<SelectOption> = [
    { value: 'None' },
    { value: 'Bearer' }
  ]
  private readonly reservedMcpHeaderNames: string[] = [
    'content-type',
    'accept',
    'mcp-protocol-version',
    'mcp-session-id',
    'authorization'
  ]
  private originalSearchEngine: SearchEngine = SearchEngine.BING
  private originalSearchBraveApiKey: string = ''
  private originalSearchTavilyApiKey: string = ''
  private originalSearchTavilyBaseUrl: string = 'https://api.tavily.com'
  private originalSearchExaApiKey: string = ''
  private originalSearchExaBaseUrl: string = 'https://api.exa.ai'
  private originalSearchBochaApiKey: string = ''
  private originalSearchBochaBaseUrl: string = 'https://api.bochaai.com'
  private originalSearchDeepSeekUseCurrentProvider: boolean = true
  private originalSearchDeepSeekApiKey: string = ''
  private originalSearchDeepSeekBaseUrl: string = DEEPSEEK_WEB_SEARCH_DEFAULT_BASE_URL
  private originalSearchQueryOptimizationEnabled: boolean = false

  private showToolsSnack(message: string | Resource, duration: number = 2000,
    tone: SnackBarTone = SnackBarTone.DEFAULT): void {
    const options: SnackBarDisplayOptions = new SnackBarDisplayOptions()
    options.message = message
    options.duration = duration
    options.tone = tone
    showSnackBar(this.getUIContext(), options)
  }

  private readonly onSkillCatalogUpdated = (): void => {
    void this.loadSkills()
  }

  aboutToAppear(): void {
    this.getUIContext().getHostContext()?.eventHub.on(SKILL_CATALOG_UPDATED, this.onSkillCatalogUpdated)
    this.loadData()
  }

  aboutToDisappear(): void {
    this.getUIContext().getHostContext()?.eventHub.off(SKILL_CATALOG_UPDATED, this.onSkillCatalogUpdated)
  }

  private syncBuiltinToolsFromRegistry(): void {
    const allTools = this.toolRegistry.getAllToolConfigs()
    const builtin: ToolConfig[] = []
    for (let i = 0; i < allTools.length; i++) {
      // 联网搜索、Skill、上下文压缩和常用地点使用专用设置项；知识库只在知识库页管理；
      // sub_agent_result/sub_agent_message 随 sub_agent 一起曝光，不单独开关
      if (allTools[i].sourceType === ToolSourceType.BUILTIN && allTools[i].id !== this.searchToolId &&
        allTools[i].id !== USE_SKILL_TOOL_ID && allTools[i].id !== KNOWLEDGE_SEARCH_TOOL_ID &&
        allTools[i].id !== COMPACT_TOOL_ID && allTools[i].id !== SUB_AGENT_RESULT_TOOL_ID &&
        allTools[i].id !== SUB_AGENT_MESSAGE_TOOL_ID && allTools[i].id !== SAVED_PLACES_TOOL_ID &&
        allTools[i].id !== READ_LINKED_CONVERSATION_TOOL_ID) {
        builtin.push(allTools[i])
      }
    }
    this.builtinTools = sortToolsForDisplay(builtin)
  }

  private getBuiltinToolsByCategory(category: BuiltinToolCategory): ToolConfig[] {
    return this.builtinTools.filter((tool: ToolConfig): boolean => getBuiltinToolCategory(tool.id) === category)
  }

  private async loadSelectedToolIds(): Promise<void> {
    this.selectedToolIds = [...await this.mcpService.loadSelectedToolIds()]
  }

  private isToolSelected(toolId: string): boolean {
    return this.selectedToolIds.includes(toolId)
  }

  private handleToolSelectionChanged(toolId: string, enabled: boolean): void {
    const previousToolIds = [...this.selectedToolIds]
    const nextToolIds = [...this.selectedToolIds]
    const index = nextToolIds.indexOf(toolId)
    if (enabled && index < 0) {
      nextToolIds.push(toolId)
    }
    if (!enabled && index >= 0) {
      nextToolIds.splice(index, 1)
    }
    this.selectedToolIds = nextToolIds
    this.mcpService.saveSelectedToolIds(nextToolIds)
      .then((savedToolIds: string[]): void => {
        this.selectedToolIds = [...savedToolIds]
      })
      .catch((error: Object): void => {
        this.selectedToolIds = previousToolIds
        console.error('ToolsCenterPanel', `Failed to save selected tools: ${JSON.stringify(error)}`)
        this.showToolsSnack(pickLocalizedText('工具选择保存失败', 'Failed to save tool selection'),
          2000, SnackBarTone.ERROR)
      })
  }

  private handleBuiltinToolSelectionChanged(toolId: string, enabled: boolean): void {
    if (toolId === MODLENS_READ_IMAGE_TOOL_ID && enabled && this.modLensGatewayUrl.trim() === '') {
      this.enableModLensAfterSave = true
      this.modLensConnectionMessage = ''
      this.showModLensConfigSheet = true
      return
    }
    this.handleToolSelectionChanged(toolId, enabled)
  }

  private openModLensConfig(): void {
    this.enableModLensAfterSave = false
    this.modLensConnectionMessage = ''
    this.showModLensConfigSheet = true
  }

  private async loadModLensConfig(): Promise<void> {
    const config = await ServiceRegistry.modLensVision().loadConfig()
    this.modLensGatewayUrl = config.endpoint
    this.modLensGatewayToken = config.token
  }

  private handleTestModLensConnection(): void {
    if (this.isTestingModLens) {
      return
    }
    this.isTestingModLens = true
    this.modLensConnectionMessage = ''
    ServiceRegistry.modLensVision().testConnection(this.modLensGatewayUrl, this.modLensGatewayToken)
      .then((result): void => {
        this.modLensConnectionOk = result.ok
        this.modLensConnectionMessage = result.message
      })
      .catch((error: Object): void => {
        this.modLensConnectionOk = false
        this.modLensConnectionMessage = `连接失败: ${JSON.stringify(error)}`
      })
      .finally((): void => {
        this.isTestingModLens = false
      })
  }

  private handleSaveModLensConfig(): void {
    if (this.isSavingModLens) {
      return
    }
    this.isSavingModLens = true
    ServiceRegistry.modLensVision().saveConfig(this.modLensGatewayUrl, this.modLensGatewayToken)
      .then((config): void => {
        this.modLensGatewayUrl = config.endpoint
        this.modLensGatewayToken = config.token
        if (this.enableModLensAfterSave) {
          this.handleToolSelectionChanged(MODLENS_READ_IMAGE_TOOL_ID, true)
        }
        this.enableModLensAfterSave = false
        this.showModLensConfigSheet = false
        this.showToolsSnack(pickLocalizedText('视觉理解配置已保存', 'Vision configuration saved'),
          2000, SnackBarTone.SUCCESS)
      })
      .catch((error: Object): void => {
        this.showToolsSnack(`${error}`, 2200, SnackBarTone.ERROR)
      })
      .finally((): void => {
        this.isSavingModLens = false
      })
  }

  private async loadContextCompactSettings(): Promise<void> {
    const compactionService = ContextCompactionService.getInstance()
    await compactionService.loadPreferences()
    this.contextCompactEnabled = compactionService.isEnabled()
    this.contextCompactThresholdPercent = compactionService.getThresholdPercent()
    this.contextCompactMaxTokens = compactionService.getMaxContextTokens()
  }

  private async loadRetrievalCallLimits(): Promise<void> {
    const webSearchLimit = await this.preferencesService.getNumber(
      PreferenceKeys.WEB_SEARCH_CALL_LIMIT_PER_TURN,
      UNLIMITED_RETRIEVAL_CALL_LIMIT
    )
    const knowledgeSearchLimit = await this.preferencesService.getNumber(
      PreferenceKeys.KNOWLEDGE_SEARCH_CALL_LIMIT_PER_TURN,
      UNLIMITED_RETRIEVAL_CALL_LIMIT
    )
    this.webSearchCallLimit = normalizeRetrievalCallLimit(webSearchLimit)
    this.knowledgeSearchCallLimit = normalizeRetrievalCallLimit(knowledgeSearchLimit)
  }

  private handleWebSearchCallLimitChanged(limit: number): void {
    const normalizedLimit = normalizeRetrievalCallLimit(limit)
    this.webSearchCallLimit = normalizedLimit
    this.preferencesService.setNumber(
      PreferenceKeys.WEB_SEARCH_CALL_LIMIT_PER_TURN,
      normalizedLimit
    ).catch((error: Object): void => {
      console.error('ToolsCenterPanel', `Failed to save web search call limit: ${JSON.stringify(error)}`)
      this.showToolsSnack(pickLocalizedText('保存失败，请重试', 'Failed to save, please try again'))
    })
  }

  private handleKnowledgeSearchCallLimitChanged(limit: number): void {
    const normalizedLimit = normalizeRetrievalCallLimit(limit)
    this.knowledgeSearchCallLimit = normalizedLimit
    this.preferencesService.setNumber(
      PreferenceKeys.KNOWLEDGE_SEARCH_CALL_LIMIT_PER_TURN,
      normalizedLimit
    ).catch((error: Object): void => {
      console.error('ToolsCenterPanel', `Failed to save knowledge search call limit: ${JSON.stringify(error)}`)
      this.showToolsSnack(pickLocalizedText('保存失败，请重试', 'Failed to save, please try again'))
    })
  }

  private handleContextCompactEnabledChanged(enabled: boolean): void {
    this.contextCompactEnabled = enabled
    const compactTool = this.toolRegistry.getTool(COMPACT_TOOL_ID)
    if (compactTool !== undefined) {
      compactTool.config.enabled = enabled
    }
    this.handleToolSelectionChanged(COMPACT_TOOL_ID, enabled)
    ContextCompactionService.getInstance().setEnabled(enabled)
      .catch((error: Object): void => {
        console.error('ToolsCenterPanel', `Failed to save compact enabled state: ${JSON.stringify(error)}`)
        this.showToolsSnack(pickLocalizedText('保存失败，请重试', 'Failed to save, please try again'))
      })
  }

  private handleContextCompactThresholdChanged(percent: number): void {
    this.contextCompactThresholdPercent = percent
    ContextCompactionService.getInstance().setThresholdPercent(percent)
      .then((): void => {
        this.contextCompactThresholdPercent = ContextCompactionService.getInstance().getThresholdPercent()
      })
      .catch((error: Object): void => {
        console.error('ToolsCenterPanel', `Failed to save compact threshold: ${JSON.stringify(error)}`)
        this.showToolsSnack(pickLocalizedText('保存失败，请重试', 'Failed to save, please try again'))
      })
  }

  private handleContextCompactMaxTokensChanged(tokens: number): void {
    this.contextCompactMaxTokens = tokens
    ContextCompactionService.getInstance().setMaxContextTokens(tokens)
      .then((): void => {
        this.contextCompactMaxTokens = ContextCompactionService.getInstance().getMaxContextTokens()
      })
      .catch((error: Object): void => {
        console.error('ToolsCenterPanel', `Failed to save compact max tokens: ${JSON.stringify(error)}`)
        this.showToolsSnack(pickLocalizedText('保存失败，请重试', 'Failed to save, please try again'))
      })
  }

  private async loadData(): Promise<void> {
    this.isLoading = true

    registerBuiltinTools()
    this.syncBuiltinToolsFromRegistry()
    try {
      await getBuiltinBrowserManager().initialize()
      await this.loadToolEnabledStates()
      await this.loadSelectedToolIds()
      await this.loadModLensConfig()
      await this.loadSearchSettings()
      await this.loadRetrievalCallLimits()
      await this.loadContextCompactSettings()
      await this.loadSkills()
      await this.loadMcpServers()
      this.syncBuiltinToolsFromRegistry()
    } finally {
      this.isLoading = false
    }
    this.refreshMcpServersInBackground(false)
  }

  private async loadMcpServers(): Promise<void> {
    const configs = await this.mcpService.loadServerConfigs()
    this.applyMcpServerConfigsToLocal(configs)
  }

  private syncMcpServerProperties(target: McpServerConfig, source: McpServerConfig): void {
    target.name = source.name
    target.baseUrl = source.baseUrl
    target.enabled = source.enabled
    target.authType = source.authType
    target.authToken = source.authToken
    target.customHeadersJson = source.customHeadersJson
  }

  private applyMcpServerConfigsToLocal(configs: McpServerConfig[]): void {
    if (this.mcpServers.length === 0) {
      this.mcpServers = [...configs]
      return
    }

    const configMap = new Map<string, McpServerConfig>()
    for (let i = 0; i < configs.length; i++) {
      configMap.set(configs[i].id, configs[i])
    }

    for (let i = 0; i < this.mcpServers.length; i++) {
      const existing = this.mcpServers[i]
      const updated = configMap.get(existing.id)
      if (updated !== undefined && updated !== existing) {
        this.syncMcpServerProperties(existing, updated)
      }
    }

    let needsRebuild = configs.length !== this.mcpServers.length
    if (!needsRebuild) {
      for (let i = 0; i < configs.length; i++) {
        if (configs[i].id !== this.mcpServers[i].id) {
          needsRebuild = true
          break
        }
      }
    }

    if (needsRebuild) {
      this.mcpServers = [...configs]
      return
    }

    this.mcpServers = [...this.mcpServers]
  }

  private findLocalMcpServerById(serverId: string): McpServerConfig | null {
    for (let i = 0; i < this.mcpServers.length; i++) {
      if (this.mcpServers[i].id === serverId) {
        return this.mcpServers[i]
      }
    }
    return null
  }

  private updateLocalMcpServerEnabledState(serverId: string, enabled: boolean): void {
    const server = this.findLocalMcpServerById(serverId)
    if (server === null) {
      return
    }
    server.enabled = enabled
    this.mcpServers = [...this.mcpServers]
  }

  private refreshMcpServersInBackground(showErrorSnack: boolean): void {
    if (this.isRefreshingMcpServers) {
      return
    }
    this.isRefreshingMcpServers = true
    this.performRefreshAllMcpServers(showErrorSnack).finally(() => {
      this.isRefreshingMcpServers = false
    })
  }

  private async performRefreshAllMcpServers(showErrorSnack: boolean): Promise<void> {
    try {
      await this.mcpService.refreshAllServers()
      await this.loadMcpServers()
    } catch (error) {
      console.warn('ToolsCenterPanel', `MCP refresh failed during load: ${JSON.stringify(error)}`)
      if (showErrorSnack) {
        this.showToolsSnack(this.getMcpRefreshFailedMessage(error), 2500, SnackBarTone.ERROR)
      }
    } finally {
      this.syncBuiltinToolsFromRegistry()
    }
  }

  private getEnabledMcpServerCount(): number {
    let count = 0
    for (let i = 0; i < this.mcpServers.length; i++) {
      if (this.mcpServers[i].enabled) {
        count += 1
      }
    }
    return count
  }

  private getDiscoveredMcpToolCount(): number {
    let total = 0
    for (let i = 0; i < this.mcpServers.length; i++) {
      total += this.getServerTools(this.mcpServers[i].id).length
    }
    return total
  }

  private parseSearchEngine(raw: string): SearchEngine {
    if (raw === SearchEngine.BRAVE) {
      return SearchEngine.BRAVE
    }
    if (raw === SearchEngine.TAVILY) {
      return SearchEngine.TAVILY
    }
    if (raw === SearchEngine.EXA) {
      return SearchEngine.EXA
    }
    if (raw === SearchEngine.BOCHA) {
      return SearchEngine.BOCHA
    }
    if (raw === SearchEngine.DEEPSEEK) {
      return SearchEngine.DEEPSEEK
    }
    return SearchEngine.BING
  }

  private getSearchEngineLabel(engine: SearchEngine): string {
    if (engine === SearchEngine.BRAVE) {
      return 'Brave Search'
    }
    if (engine === SearchEngine.TAVILY) {
      return 'Tavily'
    }
    if (engine === SearchEngine.EXA) {
      return 'Exa'
    }
    if (engine === SearchEngine.BOCHA) {
      return '博查(Bocha)'
    }
    if (engine === SearchEngine.DEEPSEEK) {
      return 'DeepSeek Web Search'
    }
    return 'Bing(local)'
  }

  private getSearchEngineByIndex(index: number): SearchEngine {
    if (index === 1) {
      return SearchEngine.BRAVE
    }
    if (index === 2) {
      return SearchEngine.TAVILY
    }
    if (index === 3) {
      return SearchEngine.EXA
    }
    if (index === 4) {
      return SearchEngine.BOCHA
    }
    if (index === 5) {
      return SearchEngine.DEEPSEEK
    }
    return SearchEngine.BING
  }

  private getSearchEngineSelectedIndex(engine: SearchEngine): number {
    if (engine === SearchEngine.BRAVE) {
      return 1
    }
    if (engine === SearchEngine.TAVILY) {
      return 2
    }
    if (engine === SearchEngine.EXA) {
      return 3
    }
    if (engine === SearchEngine.BOCHA) {
      return 4
    }
    if (engine === SearchEngine.DEEPSEEK) {
      return 5
    }
    return 0
  }

  private applySearchServiceEnabledState(enabled: boolean): void {
    this.searchServiceEnabled = enabled
    const registeredTool = this.toolRegistry.getTool(this.searchToolId)
    if (registeredTool !== undefined) {
      registeredTool.config.enabled = enabled
    }
  }

  private async loadToolEnabledStates(): Promise<void> {
    const webSearchEnabled = await this.preferencesService.getBoolean(PreferenceKeys.SEARCH_SERVICE_ENABLED, false)
    this.applySearchServiceEnabledState(webSearchEnabled)
    const skillEnabled = await this.skillService.isToolEnabled()
    this.applySkillToolEnabledState(skillEnabled)
  }

  private handleSearchServiceEnabledChanged(enabled: boolean): void {
    this.applySearchServiceEnabledState(enabled)
    this.preferencesService.setBoolean(PreferenceKeys.SEARCH_SERVICE_ENABLED, enabled)
    this.preferencesService.setBoolean(PreferenceKeys.SEARCH_CONVERSATION_ENABLED, enabled)
    this.handleToolSelectionChanged(this.searchToolId, enabled)
  }

  private applySkillToolEnabledState(enabled: boolean): void {
    this.skillToolEnabled = enabled
    const registeredTool = this.toolRegistry.getTool(USE_SKILL_TOOL_ID)
    if (registeredTool !== undefined) {
      registeredTool.config.enabled = enabled
    }
  }

  private async loadSkills(): Promise<void> {
    const loaded = await this.skillService.loadSkills()
    const existingById = new Map<string, SkillConfig>()
    for (let i = 0; i < this.skills.length; i++) {
      existingById.set(this.skills[i].id, this.skills[i])
    }
    let structureChanged = loaded.length !== this.skills.length
    const reconciled: SkillConfig[] = []
    for (let i = 0; i < loaded.length; i++) {
      const next = loaded[i]
      const existing = existingById.get(next.id)
      if (existing !== undefined) {
        if (existing.name !== next.name) existing.name = next.name
        if (existing.description !== next.description) existing.description = next.description
        if (existing.content !== next.content) existing.content = next.content
        if (existing.enabled !== next.enabled) existing.enabled = next.enabled
        if (existing.createdAt !== next.createdAt) existing.createdAt = next.createdAt
        if (existing.updatedAt !== next.updatedAt) existing.updatedAt = next.updatedAt
        if (existing.groupName !== next.groupName) {
          existing.groupName = next.groupName
          structureChanged = true
        }
        if (existing.sourcePath !== next.sourcePath) existing.sourcePath = next.sourcePath
        existing.bundleKey = next.bundleKey
        existing.manualOnly = next.manualOnly
        existing.paths = next.paths
        reconciled.push(existing)
      } else {
        reconciled.push(next)
        structureChanged = true
      }
      if (!structureChanged && this.skills[i].id !== next.id) {
        structureChanged = true
      }
    }
    if (structureChanged) {
      this.skills = reconciled
    }
  }

  private getEnabledSkillCount(): number {
    let count = 0
    for (let i = 0; i < this.skills.length; i++) {
      if (this.skills[i].enabled && !this.skills[i].manualOnly) {
        count += 1
      }
    }
    return count
  }

  private handleSkillToolEnabledChanged(enabled: boolean): void {
    this.applySkillToolEnabledState(enabled)
    this.skillService.setToolEnabled(enabled).catch((error: Object): void => {
      console.error('ToolsCenterPanel', `Failed to save skill tool state: ${JSON.stringify(error)}`)
      this.applySkillToolEnabledState(!enabled)
      this.showToolsSnack(pickLocalizedText('保存 Skill 工具状态失败', 'Failed to save Skill tool state'),
        2000, SnackBarTone.ERROR)
    })
    this.handleToolSelectionChanged(USE_SKILL_TOOL_ID, enabled)
  }

  private prepareSkill(skill: SkillConfig, files: SkillFile[], readOnly: boolean): void {
    const documents: SkillDraftDocument[] = []
    const resources: SkillFile[] = []
    const legacy = skill.id !== '' && skill.bundleKey === ''
    this.originalSkillEntry = ''
    for (const file of files) {
      if (!isSkillMarkdown(file.path)) {
        resources.push(file)
        continue
      }
      let text = skillFileText(file)
      if (file.path === SKILL_ENTRY && !legacy) {
        this.originalSkillEntry = text
        text = readStoredSkillMetadata(text, skill.name, skill.description).body
      }
      documents.push(new SkillDraftDocument(file.path, text))
    }
    this.skillForm = skill
    this.skillFormName = skill.name
    this.skillFormDescription = skill.description
    this.skillFormEnabled = skill.enabled
    this.skillDocuments = documents
    this.skillResources = resources
    this.skillReadOnly = readOnly
    this.showSkillConfigSheet = true
  }

  private openCreateSkill(): void {
    if (!this.isOpeningSkill) this.prepareSkill(new SkillConfig(), [skillTextFile(SKILL_ENTRY, '')], false)
  }

  private async openEditSkill(skill: SkillConfig, readOnly: boolean = false): Promise<void> {
    if (this.isOpeningSkill) return
    this.isOpeningSkill = true
    try {
      this.prepareSkill(skill, await this.skillService.filesForSkill(skill), readOnly)
    } catch (error) {
      this.showToolsSnack((error as Error).message, 2500, SnackBarTone.ERROR)
    } finally {
      this.isOpeningSkill = false
    }
  }

  private skillTreeCandidateKey(candidate: DiscoveredSkillPackage, index: number): string {
    return candidate.subpath !== '' ? candidate.subpath : `${candidate.name}_${index}`
  }

  private isSkillTreeCandidateSelected(candidate: DiscoveredSkillPackage, index: number): boolean {
    return this.skillTreeImportSelectedKeys.includes(this.skillTreeCandidateKey(candidate, index))
  }

  private toggleSkillTreeCandidate(candidate: DiscoveredSkillPackage, index: number): void {
    const key = this.skillTreeCandidateKey(candidate, index)
    if (this.skillTreeImportSelectedKeys.includes(key)) {
      this.skillTreeImportSelectedKeys = this.skillTreeImportSelectedKeys.filter((item: string): boolean => item !== key)
    } else {
      this.skillTreeImportSelectedKeys = [...this.skillTreeImportSelectedKeys, key]
    }
  }

  private toggleSelectAllSkillTreeCandidates(): void {
    if (this.skillTreeImportSelectedKeys.length === this.skillTreeImportCandidates.length) {
      this.skillTreeImportSelectedKeys = []
      return
    }
    const keys: string[] = []
    for (let i = 0; i < this.skillTreeImportCandidates.length; i++) {
      keys.push(this.skillTreeCandidateKey(this.skillTreeImportCandidates[i], i))
    }
    this.skillTreeImportSelectedKeys = keys
  }

  private async handleConfirmSkillTreeImport(): Promise<void> {
    if (this.isImportingSkillTree || this.skillTreeImportSelectedKeys.length === 0) {
      return
    }
    const selectedItems: SkillBatchImportItem[] = []
    const groupName = this.skillTreeImportGroupName.trim()
    for (let i = 0; i < this.skillTreeImportCandidates.length; i++) {
      const candidate = this.skillTreeImportCandidates[i]
      if (!this.isSkillTreeCandidateSelected(candidate, i)) {
        continue
      }
      selectedItems.push({
        name: candidate.name,
        description: candidate.description,
        files: candidate.files,
        enabled: true,
        groupName: groupName,
        sourcePath: candidate.subpath
      })
    }
    if (selectedItems.length === 0) {
      return
    }
    this.isImportingSkillTree = true
    try {
      const result = await this.skillService.saveSkillPackagesBatch(selectedItems, this.skillTreeImportOverwrite)
      await this.loadSkills()
      this.showSkillTreeImportSheet = false
      this.skillTreeImportCandidates = []
      this.skillTreeImportSelectedKeys = []
      const msg = pickLocalizedText(
        `已导入 ${result.importedCount} 个 Skill` + (result.overwrittenCount > 0 ? `（更新 ${result.overwrittenCount} 个）` : ''),
        `Imported ${result.importedCount} Skills` + (result.overwrittenCount > 0 ? ` (${result.overwrittenCount} updated)` : '')
      )
      this.showToolsSnack(msg, 2500, SnackBarTone.SUCCESS)
    } catch (error) {
      this.showToolsSnack(pickLocalizedText('批量导入失败', 'Batch import failed') + ' · ' + (error as Error).message,
        3500, SnackBarTone.ERROR)
    } finally {
      this.isImportingSkillTree = false
    }
  }

  private async importSkill(directory: boolean): Promise<void> {
    if (this.isOpeningSkill) return
    this.isOpeningSkill = true
    try {
      const context = this.getUIContext().getHostContext()
      if (!context) return
      const options = new picker.DocumentSelectOptions()
      options.maxSelectNumber = 1
      if (directory) options.selectMode = picker.DocumentSelectMode.FOLDER
      else options.fileSuffixFilters = ['Skill|.zip,.skill,.md']
      const uris = await new picker.DocumentViewPicker(context).select(options)
      if (!uris.length) return
      const picked = await readPickedSkillTree(uris[0], directory)
      if (picked.skills.length === 1) {
        const only = picked.skills[0]
        const skill = new SkillConfig('', only.name, only.description)
        skill.manualOnly = only.manualOnly
        skill.sourcePath = only.subpath
        this.prepareSkill(skill, only.files, false)
        return
      }
      const allKeys: string[] = []
      for (let i = 0; i < picked.skills.length; i++) {
        allKeys.push(this.skillTreeCandidateKey(picked.skills[i], i))
      }
      this.skillTreeImportCandidates = picked.skills
      this.skillTreeImportSelectedKeys = allKeys
      this.skillTreeImportGroupName = picked.rootName
      this.skillTreeImportOverwrite = false
      this.showSkillTreeImportSheet = true
    } catch (error) {
      if (!/cancel/i.test((error as Error).message ?? '')) {
        this.showToolsSnack(pickLocalizedText('导入失败', 'Import failed') + ' · ' + (error as Error).message,
          3500, SnackBarTone.ERROR)
      }
    } finally {
      this.isOpeningSkill = false
    }
  }

  private getSkillFormTitle(): string {
    if (this.skillReadOnly) return this.skillForm.name
    return this.skillForm.id ? pickLocalizedText('编辑 Skill', 'Edit Skill') : pickLocalizedText('新增 Skill', 'Add Skill')
  }

  private async handleSaveSkill(): Promise<void> {
    if (this.isSavingSkill || this.skillReadOnly || this.isImportingSkillDocs) return
    const name = this.skillFormName.trim()
    const description = this.skillFormDescription.trim()
    if (!name) {
      this.showToolsSnack(pickLocalizedText('Skill 名称不能为空', 'Skill name is required'), 2000, SnackBarTone.ERROR)
      return
    }
    this.isSavingSkill = true
    try {
      const files = this.skillResources.slice()
      for (const doc of this.skillDocuments) {
        const text = doc.path === SKILL_ENTRY
          ? editSkillEntry(this.originalSkillEntry, name, description, doc.text, this.skillForm.name, this.skillForm.description)
          : doc.text
        if (doc.path === SKILL_ENTRY && !text.trim()) {
          throw new Error(pickLocalizedText('SKILL.md 正文不能为空', 'SKILL.md content is required'))
        }
        files.push(skillTextFile(doc.path, text))
      }
      const skill = new SkillConfig(this.skillForm.id, name, description, '', this.skillFormEnabled, this.skillForm.createdAt)
      skill.bundleKey = this.skillForm.bundleKey
      await this.skillService.savePackage(skill, files)
      await this.loadSkills()
      this.showSkillConfigSheet = false
      this.showToolsSnack(pickLocalizedText('Skill 已保存', 'Skill saved'), 2000, SnackBarTone.SUCCESS)
    } catch (error) {
      this.showToolsSnack((error as Error).message, 3000, SnackBarTone.ERROR)
    } finally {
      this.isSavingSkill = false
    }
  }

  private updateSkillEnabled(skillId: string, enabled: boolean): void {
    const target = this.skills.find((item: SkillConfig): boolean => item.id === skillId)
    const previous = target ? target.enabled : !enabled
    if (target && target.enabled === enabled) {
      return
    }
    if (target) {
      target.enabled = enabled
    }
    this.performUpdateSkillEnabled(skillId, enabled).catch((error: Object): void => {
      if (target) {
        target.enabled = previous
      }
      console.error('ToolsCenterPanel', `Failed to update skill state: ${JSON.stringify(error)}`)
      this.showToolsSnack(pickLocalizedText('更新 Skill 状态失败', 'Failed to update Skill state'),
        2000, SnackBarTone.ERROR)
    })
  }

  private async performUpdateSkillEnabled(skillId: string, enabled: boolean): Promise<void> {
    await this.skillService.setSkillEnabled(skillId, enabled)
  }

  private updateSkillGroupEnabled(groupName: string, enabled: boolean): void {
    const previousStates: Map<string, boolean> = new Map()
    let changed = false
    for (let i = 0; i < this.skills.length; i++) {
      const item = this.skills[i]
      if (!isBuiltinSkillId(item.id) && !item.manualOnly && item.groupName === groupName) {
        previousStates.set(item.id, item.enabled)
        if (item.enabled !== enabled) {
          item.enabled = enabled
          changed = true
        }
      }
    }
    if (!changed) {
      return
    }
    this.skillService.setSkillGroupEnabled(groupName, enabled).catch((error: Object): void => {
      for (let i = 0; i < this.skills.length; i++) {
        const prev = previousStates.get(this.skills[i].id)
        if (prev !== undefined) {
          this.skills[i].enabled = prev
        }
      }
      console.error('ToolsCenterPanel', `Failed to update skill group state: ${JSON.stringify(error)}`)
      this.showToolsSnack(pickLocalizedText('更新分组状态失败', 'Failed to update Skill group state'),
        2000, SnackBarTone.ERROR)
    })
  }

  private handleDeleteSkill(skillId: string): void {
    showSkillDeleteDialog(
      this.getUIContext(),
      pickLocalizedText('删除 Skill', 'Delete Skill'),
      pickLocalizedText('删除后模型将无法再读取该 Skill。', 'The model will no longer be able to read it.'),
      (): void => this.deleteSkill(skillId)
    )
  }

  private deleteSkill(skillId: string): void {
    this.performDeleteSkill(skillId).catch((error: Object): void => {
      console.error('ToolsCenterPanel', `Failed to delete skill: ${JSON.stringify(error)}`)
      this.showToolsSnack(pickLocalizedText('删除 Skill 失败', 'Failed to delete Skill'),
        2000, SnackBarTone.ERROR)
    })
  }

  private async performDeleteSkill(skillId: string): Promise<void> {
    await this.skillService.deleteSkill(skillId)
    await this.loadSkills()
    this.showToolsSnack(pickLocalizedText('Skill 已删除', 'Skill deleted'), 2000, SnackBarTone.SUCCESS)
  }

  private async loadSearchSettings(): Promise<void> {
    const searchServiceEnabled = await this.preferencesService.getBoolean(PreferenceKeys.SEARCH_SERVICE_ENABLED, false)
    const engineRaw = await this.preferencesService.getString(PreferenceKeys.SEARCH_ENGINE, SearchEngine.BING)
    const braveApiKey = await this.preferencesService.getString(PreferenceKeys.SEARCH_BRAVE_API_KEY, '')
    const tavilyApiKey = await this.preferencesService.getString(PreferenceKeys.SEARCH_TAVILY_API_KEY, '')
    const tavilyBaseUrl =
      await this.preferencesService.getString(PreferenceKeys.SEARCH_TAVILY_BASE_URL, 'https://api.tavily.com')
    const exaApiKey = await this.preferencesService.getString(PreferenceKeys.SEARCH_EXA_API_KEY, '')
    const exaBaseUrl = await this.preferencesService.getString(PreferenceKeys.SEARCH_EXA_BASE_URL, 'https://api.exa.ai')
    const bochaApiKey = await this.preferencesService.getString(PreferenceKeys.SEARCH_BOCHA_API_KEY, '')
    const bochaBaseUrl =
      await this.preferencesService.getString(PreferenceKeys.SEARCH_BOCHA_BASE_URL, 'https://api.bochaai.com')
    const deepseekUseCurrentProvider = await this.preferencesService.getBoolean(
      PreferenceKeys.SEARCH_DEEPSEEK_USE_CURRENT_PROVIDER,
      true
    )
    const deepseekApiKey = await this.preferencesService.getString(PreferenceKeys.SEARCH_DEEPSEEK_API_KEY, '')
    const deepseekBaseUrl = await this.preferencesService.getString(
      PreferenceKeys.SEARCH_DEEPSEEK_BASE_URL,
      DEEPSEEK_WEB_SEARCH_DEFAULT_BASE_URL
    )
    const optimizationEnabled = await this.preferencesService.getBoolean(
      PreferenceKeys.SEARCH_QUERY_OPTIMIZATION_ENABLED,
      false
    )

    this.searchServiceEnabled = searchServiceEnabled
    this.searchEngine = this.parseSearchEngine(engineRaw)
    this.searchEngineSelectedIndex = this.getSearchEngineSelectedIndex(this.searchEngine)
    this.searchEngineDisplayValue = this.getSearchEngineLabel(this.searchEngine)
    this.searchBraveApiKey = braveApiKey.trim()
    this.searchTavilyApiKey = tavilyApiKey.trim()
    this.searchTavilyBaseUrl = this.normalizeSearchBaseUrl(tavilyBaseUrl, 'https://api.tavily.com')
    this.searchExaApiKey = exaApiKey
    this.searchExaBaseUrl = this.normalizeSearchBaseUrl(exaBaseUrl, 'https://api.exa.ai')
    this.searchBochaApiKey = bochaApiKey
    this.searchBochaBaseUrl = this.normalizeSearchBaseUrl(bochaBaseUrl, 'https://api.bochaai.com')
    this.searchDeepSeekUseCurrentProvider = deepseekUseCurrentProvider
    this.searchDeepSeekApiKey = deepseekApiKey
    this.searchDeepSeekBaseUrl = this.normalizeSearchBaseUrl(
      deepseekBaseUrl,
      DEEPSEEK_WEB_SEARCH_DEFAULT_BASE_URL
    )
    this.searchQueryOptimizationEnabled = optimizationEnabled
    this.syncOriginalSearchSettings()
  }

  private normalizeSearchBaseUrl(raw: string, fallback: string): string {
    const trimmed = raw.trim()
    if (trimmed === '') {
      return fallback
    }
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1)
    }
    return trimmed
  }

  private syncOriginalSearchSettings(): void {
    this.originalSearchEngine = this.searchEngine
    this.originalSearchBraveApiKey = this.searchBraveApiKey.trim()
    this.originalSearchTavilyApiKey = this.searchTavilyApiKey.trim()
    this.originalSearchTavilyBaseUrl =
      this.normalizeSearchBaseUrl(this.searchTavilyBaseUrl, 'https://api.tavily.com')
    this.originalSearchExaApiKey = this.searchExaApiKey.trim()
    this.originalSearchExaBaseUrl = this.normalizeSearchBaseUrl(this.searchExaBaseUrl, 'https://api.exa.ai')
    this.originalSearchBochaApiKey = this.searchBochaApiKey.trim()
    this.originalSearchBochaBaseUrl = this.normalizeSearchBaseUrl(this.searchBochaBaseUrl, 'https://api.bochaai.com')
    this.originalSearchDeepSeekUseCurrentProvider = this.searchDeepSeekUseCurrentProvider
    this.originalSearchDeepSeekApiKey = this.searchDeepSeekApiKey.trim()
    this.originalSearchDeepSeekBaseUrl = this.normalizeSearchBaseUrl(
      this.searchDeepSeekBaseUrl,
      DEEPSEEK_WEB_SEARCH_DEFAULT_BASE_URL
    )
    this.originalSearchQueryOptimizationEnabled = this.searchQueryOptimizationEnabled
  }

  private hasPendingSearchConfigChanges(): boolean {
    if (this.searchEngine !== this.originalSearchEngine) {
      return true
    }
    if (this.searchBraveApiKey.trim() !== this.originalSearchBraveApiKey) {
      return true
    }
    if (this.searchTavilyApiKey.trim() !== this.originalSearchTavilyApiKey) {
      return true
    }
    if (this.normalizeSearchBaseUrl(this.searchTavilyBaseUrl, 'https://api.tavily.com') !==
      this.originalSearchTavilyBaseUrl) {
      return true
    }
    if (this.searchExaApiKey.trim() !== this.originalSearchExaApiKey) {
      return true
    }
    if (this.normalizeSearchBaseUrl(this.searchExaBaseUrl, 'https://api.exa.ai') !== this.originalSearchExaBaseUrl) {
      return true
    }
    if (this.searchBochaApiKey.trim() !== this.originalSearchBochaApiKey) {
      return true
    }
    if (this.normalizeSearchBaseUrl(this.searchBochaBaseUrl, 'https://api.bochaai.com') !==
      this.originalSearchBochaBaseUrl) {
      return true
    }
    if (this.searchDeepSeekUseCurrentProvider !== this.originalSearchDeepSeekUseCurrentProvider) {
      return true
    }
    if (this.searchDeepSeekApiKey.trim() !== this.originalSearchDeepSeekApiKey) {
      return true
    }
    if (this.normalizeSearchBaseUrl(this.searchDeepSeekBaseUrl, DEEPSEEK_WEB_SEARCH_DEFAULT_BASE_URL) !==
      this.originalSearchDeepSeekBaseUrl) {
      return true
    }
    if (this.searchQueryOptimizationEnabled !== this.originalSearchQueryOptimizationEnabled) {
      return true
    }
    return false
  }

  private performCloseSearchConfigSheet(sheetDismiss?: SheetDismiss): void {
    if (sheetDismiss !== undefined) {
      sheetDismiss.dismiss()
      return
    }
    this.showSearchConfigSheet = false
  }

  private requestCloseSearchConfigSheet(sheetDismiss?: SheetDismiss): void {
    if (!this.hasPendingSearchConfigChanges()) {
      this.performCloseSearchConfigSheet(sheetDismiss)
      return
    }

    this.getUIContext().showAlertDialog({
      systemMaterial: createAppImmersiveMaterial(),
      title: $r('app.string.search_discard_changes_title'),
      message: $r('app.string.search_discard_changes_message'),
      primaryButton: {
        value: $r('app.string.search_continue_editing'),
        action: () => {
        }
      },
      secondaryButton: {
        value: $r('app.string.search_discard_changes'),
        fontColor: Color.Red,
        action: () => {
          this.performCloseSearchConfigSheet(sheetDismiss)
        }
      }
    })
  }

  private async handleSaveSearchSettings(): Promise<boolean> {
    const braveKey = this.searchBraveApiKey.trim()
    const tavilyKey = this.searchTavilyApiKey.trim()
    const exaKey = this.searchExaApiKey.trim()
    const bochaKey = this.searchBochaApiKey.trim()
    const deepseekKey = this.searchDeepSeekApiKey.trim()
    const tavilyBaseUrl = this.normalizeSearchBaseUrl(this.searchTavilyBaseUrl, 'https://api.tavily.com')
    const exaBaseUrl = this.normalizeSearchBaseUrl(this.searchExaBaseUrl, 'https://api.exa.ai')
    const bochaBaseUrl = this.normalizeSearchBaseUrl(this.searchBochaBaseUrl, 'https://api.bochaai.com')
    const deepseekBaseUrl = this.normalizeSearchBaseUrl(
      this.searchDeepSeekBaseUrl,
      DEEPSEEK_WEB_SEARCH_DEFAULT_BASE_URL
    )
    if (this.searchEngine === SearchEngine.BRAVE && braveKey === '') {
      this.showToolsSnack(pickLocalizedText(
        '请选择 Brave Search 时先填写 API Key',
        'Enter the API key before selecting Brave Search'
      ), 2000, SnackBarTone.ERROR)
      return false
    }
    if (this.searchEngine === SearchEngine.TAVILY && tavilyKey === '') {
      this.showToolsSnack(pickLocalizedText(
        '请选择 Tavily 时先填写 API Key',
        'Enter the API key before selecting Tavily'
      ), 2000, SnackBarTone.ERROR)
      return false
    }
    if (this.searchEngine === SearchEngine.EXA && exaKey === '') {
      this.showToolsSnack($r('app.string.search_exa_key_required'), 2000, SnackBarTone.ERROR)
      return false
    }
    if (this.searchEngine === SearchEngine.BOCHA && bochaKey === '') {
      this.showToolsSnack(pickLocalizedText(
        '请选择 博查(Bocha) 时先填写 API Key',
        'Enter the API key before selecting Bocha'
      ), 2000, SnackBarTone.ERROR)
      return false
    }
    if (this.searchEngine === SearchEngine.DEEPSEEK && !this.searchDeepSeekUseCurrentProvider && deepseekKey === '') {
      this.showToolsSnack(pickLocalizedText(
        '手动配置 DeepSeek Web Search 时请先填写 API Key',
        'Enter the API key when manually configuring DeepSeek Web Search'
      ), 2000, SnackBarTone.ERROR)
      return false
    }

    const shouldValidateTavilyBaseUrl = this.searchEngine === SearchEngine.TAVILY
    if (shouldValidateTavilyBaseUrl && !tavilyBaseUrl.startsWith('http://') && !tavilyBaseUrl.startsWith('https://')) {
      this.showToolsSnack($r('app.string.search_base_url_invalid'), 2000, SnackBarTone.ERROR)
      return false
    }
    const shouldValidateExaBaseUrl = this.searchEngine === SearchEngine.EXA
    if (shouldValidateExaBaseUrl && !exaBaseUrl.startsWith('http://') && !exaBaseUrl.startsWith('https://')) {
      this.showToolsSnack($r('app.string.search_base_url_invalid'), 2000, SnackBarTone.ERROR)
      return false
    }
    const shouldValidateBochaBaseUrl = this.searchEngine === SearchEngine.BOCHA
    if (shouldValidateBochaBaseUrl && !bochaBaseUrl.startsWith('http://') && !bochaBaseUrl.startsWith('https://')) {
      this.showToolsSnack($r('app.string.search_base_url_invalid'), 2000, SnackBarTone.ERROR)
      return false
    }
    const shouldValidateDeepSeekBaseUrl = this.searchEngine === SearchEngine.DEEPSEEK &&
      !this.searchDeepSeekUseCurrentProvider
    if (shouldValidateDeepSeekBaseUrl && !deepseekBaseUrl.startsWith('http://') &&
      !deepseekBaseUrl.startsWith('https://')) {
      this.showToolsSnack($r('app.string.search_base_url_invalid'), 2000, SnackBarTone.ERROR)
      return false
    }

    await this.preferencesService.setString(PreferenceKeys.SEARCH_ENGINE, this.searchEngine)
    await this.preferencesService.setString(PreferenceKeys.SEARCH_BRAVE_API_KEY, braveKey)
    await this.preferencesService.setString(PreferenceKeys.SEARCH_TAVILY_API_KEY, tavilyKey)
    await this.preferencesService.setString(PreferenceKeys.SEARCH_TAVILY_BASE_URL, tavilyBaseUrl)
    await this.preferencesService.setString(PreferenceKeys.SEARCH_EXA_API_KEY, exaKey)
    await this.preferencesService.setString(PreferenceKeys.SEARCH_EXA_BASE_URL, exaBaseUrl)
    await this.preferencesService.setString(PreferenceKeys.SEARCH_BOCHA_API_KEY, bochaKey)
    await this.preferencesService.setString(PreferenceKeys.SEARCH_BOCHA_BASE_URL, bochaBaseUrl)
    await this.preferencesService.setBoolean(
      PreferenceKeys.SEARCH_DEEPSEEK_USE_CURRENT_PROVIDER,
      this.searchDeepSeekUseCurrentProvider
    )
    await this.preferencesService.setString(PreferenceKeys.SEARCH_DEEPSEEK_API_KEY, deepseekKey)
    await this.preferencesService.setString(PreferenceKeys.SEARCH_DEEPSEEK_BASE_URL, deepseekBaseUrl)
    await this.preferencesService.setBoolean(
      PreferenceKeys.SEARCH_QUERY_OPTIMIZATION_ENABLED,
      this.searchQueryOptimizationEnabled
    )
    this.searchBraveApiKey = braveKey
    this.searchTavilyApiKey = tavilyKey
    this.searchTavilyBaseUrl = tavilyBaseUrl
    this.searchExaApiKey = exaKey
    this.searchExaBaseUrl = exaBaseUrl
    this.searchBochaApiKey = bochaKey
    this.searchBochaBaseUrl = bochaBaseUrl
    this.searchDeepSeekApiKey = deepseekKey
    this.searchDeepSeekBaseUrl = deepseekBaseUrl
    this.syncOriginalSearchSettings()

    this.showToolsSnack($r('app.string.search_config_saved'), 2000, SnackBarTone.SUCCESS)
    return true
  }

  private handleSaveAndCloseSearchSettings(): void {
    this.handleSaveSearchSettings().then((saved: boolean) => {
      if (saved) {
        this.showSearchConfigSheet = false
      }
    })
  }

  private handleSearchEngineSelect(index: number, value: string): void {
    this.searchEngineSelectedIndex = index
    const nextEngine = this.getSearchEngineByIndex(index)
    const displayValue = value.trim() === '' ? this.getSearchEngineLabel(nextEngine) : value
    this.searchEngineDisplayValue = displayValue
    this.searchEngine = nextEngine
  }

  private resetMcpServerForm(): void {
    this.editingMcpServerId = ''
    this.mcpFormName = ''
    this.mcpFormBaseUrl = ''
    this.mcpFormAuthToken = ''
    this.mcpFormCustomHeadersJson = ''
    this.mcpFormCustomHeaderEntries = []
    this.showMcpCustomHeadersEditor = false
    this.mcpFormEnabled = true
    this.mcpFormAuthType = McpAuthType.NONE
    this.mcpAuthTypeSelectedIndex = 0
    this.isSavingMcpServer = false
  }

  private openCreateMcpServer(): void {
    this.resetMcpServerForm()
    this.showMcpServerSheet = true
  }

  private openEditMcpServer(server: McpServerConfig): void {
    this.editingMcpServerId = server.id
    this.mcpFormName = server.name
    this.mcpFormBaseUrl = server.baseUrl
    this.mcpFormAuthToken = server.authToken
    this.mcpFormCustomHeadersJson = server.customHeadersJson
    this.mcpFormCustomHeaderEntries = this.parseMcpHeaderEntries(server.customHeadersJson)
    this.showMcpCustomHeadersEditor = this.mcpFormCustomHeaderEntries.length > 0
    this.mcpFormEnabled = server.enabled
    this.mcpFormAuthType = server.authType
    this.mcpAuthTypeSelectedIndex = server.authType === McpAuthType.BEARER ? 1 : 0
    this.showMcpServerSheet = true
  }

  private handleMcpAuthTypeSelect(index: number): void {
    this.mcpAuthTypeSelectedIndex = index
    this.mcpFormAuthType = index === 1 ? McpAuthType.BEARER : McpAuthType.NONE
  }

  private isEditingMcpServer(): boolean {
    return this.editingMcpServerId !== ''
  }

  private getMcpFormTitle(): string {
    return this.isEditingMcpServer()
      ? pickLocalizedText('编辑 MCP Server', 'Edit MCP Server')
      : pickLocalizedText('新增 MCP Server', 'Add MCP Server')
  }

  private getMcpFormModeTag(): string {
    return this.isEditingMcpServer()
      ? pickLocalizedText('编辑', 'Editing')
      : pickLocalizedText('新服务', 'New')
  }

  private getMcpFormHeroTitle(): string {
    const name = this.mcpFormName.trim()
    if (name !== '') {
      return name
    }
    return this.isEditingMcpServer()
      ? pickLocalizedText('未命名服务', 'Unnamed Server')
      : pickLocalizedText('新建 MCP Server', 'New MCP Server')
  }

  private getMcpFormHeroDescription(): string {
    if (this.isEditingMcpServer()) {
      return pickLocalizedText('管理连接、认证和请求头。', 'Manage connection, auth, and headers.')
    }
    return pickLocalizedText('添加一个新的 MCP 服务。', 'Add a new MCP service.')
  }

  private getMcpFormTargetHint(): string {
    const baseUrl = this.normalizeMcpBaseUrl(this.mcpFormBaseUrl)
    if (baseUrl !== '') {
      return baseUrl
    }
    return ''
  }

  private getMcpFormAuthLabel(): string {
    return this.mcpFormAuthType === McpAuthType.BEARER ? 'Bearer' : pickLocalizedText('无认证', 'No auth')
  }

  private getMcpFormEnableLabel(): string {
    return this.mcpFormEnabled ? pickLocalizedText('自动启用', 'Auto enable') : pickLocalizedText('暂不启用', 'Save disabled')
  }

  private getServerCustomHeaderCount(server: McpServerConfig): number {
    return this.parseMcpHeaderEntries(server.customHeadersJson).length
  }

  private getMcpServerAuthLabel(server: McpServerConfig): string {
    return server.authType === McpAuthType.BEARER ? 'Bearer' : 'None'
  }

  private buildNewMcpServerId(): string {
    return `mcp_${Date.now()}`
  }

  private buildNewMcpHeaderEntryId(): string {
    return `mcp_header_${Date.now()}_${Math.floor(Math.random() * 100000)}`
  }

  private createMcpHeaderEntry(name: string = '', value: string = ''): McpHeaderEntry {
    return new McpHeaderEntry(this.buildNewMcpHeaderEntryId(), name, value)
  }

  private normalizeMcpHeaderName(name: string): string {
    return normalizeCustomHeaderName(name)
  }

  private isReservedMcpHeaderName(name: string): boolean {
    return this.reservedMcpHeaderNames.includes(this.normalizeMcpHeaderName(name))
  }

  private isSensitiveMcpHeaderName(name: string): boolean {
    return isSensitiveCustomHeaderName(name)
  }

  private parseMcpHeaderEntries(raw: string): McpHeaderEntry[] {
    const parsedEntries = parseCustomHeaderEntries(raw)
    const entries: McpHeaderEntry[] = []
    for (let i = 0; i < parsedEntries.length; i++) {
      entries.push(this.createMcpHeaderEntry(parsedEntries[i].name, parsedEntries[i].value))
    }
    return entries
  }

  private syncMcpCustomHeadersJsonFromEntries(): void {
    this.mcpFormCustomHeadersJson = this.buildMcpCustomHeadersJson()
  }

  private buildMcpCustomHeadersJson(): string {
    return buildCustomHeadersJson(this.mcpFormCustomHeaderEntries)
  }

  private validateMcpHeaderEntries(): string {
    return validateCustomHeaderEntries(this.mcpFormCustomHeaderEntries, this.reservedMcpHeaderNames, {
      emptyEntryMessage: pickLocalizedText(
        '自定义请求头的名称和值都不能为空',
        'Custom header name and value are both required'
      ),
      reservedHeaderMessage: (name: string): string => pickLocalizedText(
        `请求头 ${name} 由系统管理，请勿手动填写`,
        `Header ${name} is managed by the system and should not be set manually`
      ),
      duplicateHeaderMessage: (name: string): string => pickLocalizedText(
        `请求头 ${name} 重复，请保留一项`,
        `Header ${name} is duplicated; keep only one entry`
      )
    })
  }

  private getMcpRefreshFailedMessage(error: Object): string {
    return pickLocalizedText(`MCP 刷新失败: ${error}`, `MCP refresh failed: ${error}`)
  }

  private getDuplicateMcpServerMessage(serverName: string): string {
    return pickLocalizedText(
      `相同的 MCP 配置已存在：${serverName}`,
      `An identical MCP configuration already exists: ${serverName}`
    )
  }

  private getSavedMcpServerMessage(): string {
    return pickLocalizedText('MCP Server 已保存', 'MCP server saved')
  }

  private getSavedMcpServerRefreshFailedMessage(error: Object): string {
    return pickLocalizedText(
      `MCP Server 已保存，但刷新失败: ${error}`,
      `MCP server saved, but refresh failed: ${error}`
    )
  }

  private getSavedMcpServerSyncFailedMessage(error: Object): string {
    return pickLocalizedText(
      `MCP Server 已保存，但同步失败: ${error}`,
      `MCP server saved, but sync failed: ${error}`
    )
  }

  private getSaveMcpServerFailedMessage(error: Object): string {
    return pickLocalizedText(`保存 MCP Server 失败: ${error}`, `Failed to save MCP server: ${error}`)
  }

  private getMcpServerConnectedCountText(): string {
    return formatLocalizedCount(this.mcpServers.length, '个服务', 'connected service', 'connected services')
  }

  private addMcpHeaderEntry(): void {
    this.showMcpCustomHeadersEditor = true
    this.mcpFormCustomHeaderEntries = [...this.mcpFormCustomHeaderEntries, this.createMcpHeaderEntry()]
    this.syncMcpCustomHeadersJsonFromEntries()
  }

  private removeMcpHeaderEntry(entryId: string): void {
    const nextEntries: McpHeaderEntry[] = []
    for (let i = 0; i < this.mcpFormCustomHeaderEntries.length; i++) {
      if (this.mcpFormCustomHeaderEntries[i].id !== entryId) {
        nextEntries.push(this.mcpFormCustomHeaderEntries[i])
      }
    }
    this.mcpFormCustomHeaderEntries = nextEntries
    if (this.mcpFormCustomHeaderEntries.length === 0) {
      this.showMcpCustomHeadersEditor = false
    }
    this.syncMcpCustomHeadersJsonFromEntries()
  }

  private updateMcpHeaderEntryName(entryId: string, value: string): void {
    for (let i = 0; i < this.mcpFormCustomHeaderEntries.length; i++) {
      if (this.mcpFormCustomHeaderEntries[i].id === entryId) {
        this.mcpFormCustomHeaderEntries[i].name = value
        break
      }
    }
    this.mcpFormCustomHeaderEntries = [...this.mcpFormCustomHeaderEntries]
    this.syncMcpCustomHeadersJsonFromEntries()
  }

  private updateMcpHeaderEntryValue(entryId: string, value: string): void {
    for (let i = 0; i < this.mcpFormCustomHeaderEntries.length; i++) {
      if (this.mcpFormCustomHeaderEntries[i].id === entryId) {
        this.mcpFormCustomHeaderEntries[i].value = value
        break
      }
    }
    this.mcpFormCustomHeaderEntries = [...this.mcpFormCustomHeaderEntries]
    this.syncMcpCustomHeadersJsonFromEntries()
  }

  private normalizeMcpBaseUrl(raw: string): string {
    const trimmed = raw.trim()
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1)
    }
    return trimmed
  }

  private buildMcpServerSignature(
    baseUrl: string,
    authType: string,
    authToken: string,
    customHeadersJson: string
  ): string {
    return JSON.stringify({
      baseUrl: this.normalizeMcpBaseUrl(baseUrl),
      authType: authType,
      authToken: authToken.trim(),
      customHeadersJson: customHeadersJson.trim()
    })
  }

  private findDuplicateMcpServer(
    configs: McpServerConfig[],
    baseUrl: string,
    authType: string,
    authToken: string,
    customHeadersJson: string,
    ignoreServerId: string
  ): McpServerConfig | null {
    const targetSignature = this.buildMcpServerSignature(baseUrl, authType, authToken, customHeadersJson)
    for (let i = 0; i < configs.length; i++) {
      if (configs[i].id === ignoreServerId) {
        continue
      }
      const configSignature = this.buildMcpServerSignature(
        configs[i].baseUrl,
        configs[i].authType,
        configs[i].authToken,
        configs[i].customHeadersJson
      )
      if (configSignature === targetSignature) {
        return configs[i]
      }
    }
    return null
  }

  private getServerTools(serverId: string): ToolConfig[] {
    const configs: ToolConfig[] = []
    const tools = this.toolRegistry.getToolsBySource(ToolSourceType.MCP, serverId)
    for (let i = 0; i < tools.length; i++) {
      configs.push(tools[i].config)
    }
    return configs
  }

  private async handleSaveMcpServer(): Promise<void> {
    if (this.isSavingMcpServer) {
      return
    }
    const name = this.mcpFormName.trim()
    const baseUrl = this.normalizeMcpBaseUrl(this.mcpFormBaseUrl)
    const customHeadersError = this.validateMcpHeaderEntries()
    if (name === '') {
      this.showToolsSnack(pickLocalizedText('MCP Server 名称不能为空', 'MCP server name is required'),
        2000, SnackBarTone.ERROR)
      return
    }
    if (!baseUrl.startsWith('http://') && !baseUrl.startsWith('https://')) {
      this.showToolsSnack(
        pickLocalizedText('MCP Server 地址必须是 http/https', 'MCP server URL must use http or https'),
        2000,
        SnackBarTone.ERROR
      )
      return
    }
    if (customHeadersError !== '') {
      this.showToolsSnack(customHeadersError, 2500, SnackBarTone.ERROR)
      return
    }
    const customHeadersJson = this.buildMcpCustomHeadersJson()
    this.isSavingMcpServer = true
    let configSaved = false
    try {
      const configs = await this.mcpService.loadServerConfigs()
      const duplicateServer = this.findDuplicateMcpServer(
        configs,
        baseUrl,
        this.mcpFormAuthType,
        this.mcpFormAuthToken,
        customHeadersJson,
        this.editingMcpServerId
      )
      if (duplicateServer !== null) {
        const duplicateName = duplicateServer.name.trim() !== ''
          ? duplicateServer.name.trim()
          : pickLocalizedText('未命名服务', 'Unnamed Server')
        this.showToolsSnack(this.getDuplicateMcpServerMessage(duplicateName), 2500, SnackBarTone.ERROR)
        return
      }

      let targetServer: McpServerConfig | null = null
      for (let i = 0; i < configs.length; i++) {
        if (configs[i].id === this.editingMcpServerId) {
          targetServer = configs[i]
          break
        }
      }
      if (targetServer === null) {
        targetServer = new McpServerConfig(this.buildNewMcpServerId())
        configs.push(targetServer)
      }

      targetServer.name = name
      targetServer.baseUrl = baseUrl
      targetServer.enabled = this.mcpFormEnabled
      targetServer.authType = this.mcpFormAuthType
      targetServer.authToken = this.mcpFormAuthToken.trim()
      targetServer.customHeadersJson = customHeadersJson
      this.mcpFormBaseUrl = baseUrl
      this.mcpFormAuthToken = targetServer.authToken
      this.mcpFormCustomHeadersJson = customHeadersJson

      await this.mcpService.saveServerConfigs(configs)
      configSaved = true
      this.applyMcpServerConfigsToLocal(configs)
      this.showMcpServerSheet = false

      if (targetServer.enabled) {
        try {
          await this.mcpService.refreshServer(targetServer.id, configs)
          await this.loadMcpServers()
          this.showToolsSnack(this.getSavedMcpServerMessage(), 2000, SnackBarTone.SUCCESS)
        } catch (error) {
          await this.loadMcpServers()
          this.showToolsSnack(this.getSavedMcpServerRefreshFailedMessage(error), 3000, SnackBarTone.ERROR)
        }
      } else {
        await this.mcpService.refreshAllServers()
        await this.loadMcpServers()
        this.showToolsSnack(this.getSavedMcpServerMessage(), 2000, SnackBarTone.SUCCESS)
      }
    } catch (error) {
      console.error('ToolsCenterPanel', `Failed to save MCP server: ${JSON.stringify(error)}`)
      if (configSaved) {
        this.showToolsSnack(this.getSavedMcpServerSyncFailedMessage(error), 3000, SnackBarTone.ERROR)
      } else {
        this.showToolsSnack(this.getSaveMcpServerFailedMessage(error), 3000, SnackBarTone.ERROR)
      }
    } finally {
      this.isSavingMcpServer = false
    }
  }

  private handleDeleteMcpServer(serverId: string): void {
    this.getUIContext().showAlertDialog({
      systemMaterial: createAppImmersiveMaterial(),
      title: pickLocalizedText('删除 MCP Server', 'Delete MCP Server'),
      message: pickLocalizedText(
        '删除后会同时卸载该 Server 发现的所有工具。',
        'Deleting it also removes every tool discovered from this server.'
      ),
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: Color.Red,
        action: () => {
          this.deleteMcpServer(serverId)
        }
      }
    })
  }

  private deleteMcpServer(serverId: string): void {
    this.performDeleteMcpServer(serverId).catch((error: Object) => {
      console.error('ToolsCenterPanel', `Failed to delete MCP server: ${JSON.stringify(error)}`)
      this.showToolsSnack(pickLocalizedText('删除 MCP Server 失败', 'Failed to delete MCP server'),
        2000, SnackBarTone.ERROR)
    })
  }

  private async performDeleteMcpServer(serverId: string): Promise<void> {
    const configs = await this.mcpService.loadServerConfigs()
    const nextConfigs: McpServerConfig[] = []
    for (let i = 0; i < configs.length; i++) {
      if (configs[i].id !== serverId) {
        nextConfigs.push(configs[i])
      }
    }
    await this.mcpService.saveServerConfigs(nextConfigs)
    this.applyMcpServerConfigsToLocal(nextConfigs)
    await this.mcpService.terminateServerSession(serverId)
    await this.mcpService.refreshAllServers()
    await this.loadMcpServers()
    this.showToolsSnack(pickLocalizedText('MCP Server 已删除', 'MCP server deleted'), 2000, SnackBarTone.SUCCESS)
  }

  private handleMcpServerEnabledChanged(serverId: string, enabled: boolean): void {
    this.updateMcpServerEnabled(serverId, enabled).catch((error: Object) => {
      console.error('ToolsCenterPanel', `Failed to update MCP server enabled state: ${JSON.stringify(error)}`)
      this.showToolsSnack(pickLocalizedText('更新 MCP Server 状态失败', 'Failed to update MCP server state'),
        2000, SnackBarTone.ERROR)
    })
  }

  private async updateMcpServerEnabled(serverId: string, enabled: boolean): Promise<void> {
    const localServer = this.findLocalMcpServerById(serverId)
    const previousEnabled = localServer !== null ? localServer.enabled : !enabled
    this.updateLocalMcpServerEnabledState(serverId, enabled)
    const configs = await this.mcpService.loadServerConfigs()
    for (let i = 0; i < configs.length; i++) {
      if (configs[i].id === serverId) {
        configs[i].enabled = enabled
        break
      }
    }
    try {
      await this.mcpService.saveServerConfigs(configs)
    } catch (error) {
      this.updateLocalMcpServerEnabledState(serverId, previousEnabled)
      throw new Error(`${error}`)
    }
    this.applyMcpServerConfigsToLocal(configs)
    try {
      await this.mcpService.refreshAllServers()
    } finally {
      await this.loadMcpServers()
    }
  }

  private refreshMcpServer(serverId: string): void {
    this.performRefreshMcpServer(serverId).catch((error: Object) => {
      console.error('ToolsCenterPanel', `Failed to refresh MCP server: ${JSON.stringify(error)}`)
      this.showToolsSnack(this.getMcpRefreshFailedMessage(error), 2500, SnackBarTone.ERROR)
    })
  }

  private async performRefreshMcpServer(serverId: string): Promise<void> {
    await this.mcpService.refreshServer(serverId)
    await this.loadMcpServers()
    this.showToolsSnack(pickLocalizedText('MCP 工具已刷新', 'MCP tools refreshed'), 2000, SnackBarTone.SUCCESS)
  }

  @Builder
  private BrowserConfigSheetBuilder() {
    BrowserSettingsSheet({
      onClose: (): void => { this.showBrowserConfigSheet = false },
      onFeedback: (message: string, failed: boolean): void => {
        this.showToolsSnack(message, 2500, failed ? SnackBarTone.ERROR : SnackBarTone.SUCCESS)
      }
    })
  }

  @Builder
  ModLensConfigSheetBuilder() {
    HdsSheetContainer({
      title: pickLocalizedText('视觉理解', 'Vision'),
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      showTrailing: true,
      trailingEnabled: !this.isSavingModLens,
      trailingLoading: this.isSavingModLens,
      trailingColor: this.themePrimary,
      fillHeight: true,
      overlayTitleBar: true,
      onBack: (): void => {
        this.enableModLensAfterSave = false
        this.showModLensConfigSheet = false
      },
      onTrailingClick: (): void => {
        this.handleSaveModLensConfig()
      }
    }) {
      Scroll() {
        Column({ space: SETTINGS_SHEET_SECTION_GAP }) {
          Text(pickLocalizedText(
            '连接图片识别服务，读取图片内容。',
            'Connect an image recognition service to read image content.'
          ))
            .font(getSettingsTypography().subtitle)
            .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
            .fontColor($r('app.color.text_caption'))
            .width('100%')
            .padding({ left: 4, right: 4 })

          Column({ space: SETTINGS_SHEET_FIELD_GAP }) {
            Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
              Text(pickLocalizedText('网关地址', 'Gateway URL'))
                .font(getSettingsTypography().fieldLabel)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')

              ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                TextInput({
                  text: this.modLensGatewayUrl,
                  placeholder: MODLENS_DEFAULT_GATEWAY_URL
                })
                  .width('100%')
                  .backgroundColor(Color.Transparent)
                  .onChange((value: string) => {
                    this.modLensGatewayUrl = value
                    this.modLensConnectionMessage = ''
                  })
                  .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                  .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                  .height(SETTINGS_FORM_FIELD_HEIGHT)
                  .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                  .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
              }

              Text(pickLocalizedText(
                '输入识别服务的地址，例如 http://192.168.1.10:8787。',
                'Enter the service address, such as http://192.168.1.10:8787.'
              ))
                .font(getSettingsTypography().subtitle)
                .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                .fontColor($r('app.color.text_caption'))
                .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)

            Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
              Text(pickLocalizedText('Bearer 令牌（推荐）', 'Bearer token (recommended)'))
                .font(getSettingsTypography().fieldLabel)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')

              ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                TextInput({
                  text: this.modLensGatewayToken,
                  placeholder: pickLocalizedText('输入网关访问令牌', 'Enter the gateway access token')
                })
                  .width('100%')
                  .backgroundColor(Color.Transparent)
                  .onChange((value: string) => {
                    this.modLensGatewayToken = value
                    this.modLensConnectionMessage = ''
                  })
                  .type(InputType.Password)
                  .enableAutoFill(false)
                  .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                  .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                  .height(SETTINGS_FORM_FIELD_HEIGHT)
                  .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                  .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(SETTINGS_SHEET_CARD_PADDING)
          .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
          .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })

          Row({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
              .fontSize(15)
              .fontColor([this.isDarkMode ? '#FBBF24' : '#B85A00'])
              .margin({ top: 2 })
              .flexShrink(0)

            Text(pickLocalizedText(
              '使用识别服务时，图片会发送至网关及其配置的服务商。',
              'Images sent for recognition go to the gateway and its configured provider.'
            ))
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor(this.isDarkMode ? '#FDE68A' : '#8A4B08')
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .padding({ left: 14, right: 14, top: 11, bottom: 11 })
          .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
          .backgroundColor(this.isDarkMode ? '#29B85A00' : '#FFF6E8')
          .border({ width: 0.5, color: this.isDarkMode ? '#44FBBF24' : '#26B85A00' })

          SettingsActionButton({
            label: this.isTestingModLens
              ? pickLocalizedText('正在测试…', 'Testing…')
              : pickLocalizedText('测试连接', 'Test connection'),
            buttonHeight: SETTINGS_SHEET_ACTION_BUTTON_HEIGHT,
            foreground: this.themePrimary,
            tint: withColorAlpha(this.themePrimary, '30'),
            isEnabled: !this.isTestingModLens && !this.isSavingModLens,
            onActivate: (): void => {
              this.handleTestModLensConnection()
            }
          })

          if (this.modLensConnectionMessage !== '') {
            Text(this.modLensConnectionMessage)
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor(this.modLensConnectionOk ? this.themePrimary : $r('app.color.status_error'))
              .width('100%')
              .padding({ left: 4, right: 4 })
              .textAlign(TextAlign.Start)
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: HDS_SHEET_CONTENT_TOP_PADDING, bottom: 28 })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
  }

  @Builder
  SearchConfigSheetBuilder() {
    HdsSheetContainer({
      title: $r('app.string.search_service_config'),
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      showTrailing: true,
      trailingColor: this.themePrimary,
      fillHeight: false,
      initialFitHeight: 420,
      onBack: (): void => {
        this.requestCloseSearchConfigSheet()
      },
      onTrailingClick: (): void => {
        this.handleSaveAndCloseSearchSettings()
      }
    }) {
      Column({ space: SETTINGS_SHEET_SECTION_GAP }) {
        Text($r('app.string.search_service_config_desc'))
          .font(getSettingsTypography().subtitle)
          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .fontColor($r('app.color.text_caption'))
          .width('100%')
          .padding({ left: 4, right: 4 })

        Column({ space: SETTINGS_SHEET_FIELD_GAP }) {
          SettingsFormSelect({
            label: $r('app.string.search_engine'),
            options: this.searchEngineOptions,
            selectedIndex: this.searchEngineSelectedIndex,
            displayValue: this.searchEngineDisplayValue,
            onSelect: (index: number, value: string): void => this.handleSearchEngineSelect(index, value)
          })

            if (this.searchEngine === SearchEngine.BRAVE) {
              Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                Text('Brave Search API Key')
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                  TextInput({ text: this.searchBraveApiKey, placeholder: 'Brave Search API Key' })
                    .width('100%')
                    .backgroundColor(Color.Transparent)
                    .onChange((value: string) => {
                      this.searchBraveApiKey = value
                    })
                    .type(InputType.Password)
                    .enableAutoFill(false)
                    .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                    .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                    .height(SETTINGS_FORM_FIELD_HEIGHT)
                    .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                    .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }

            if (this.searchEngine === SearchEngine.TAVILY) {
              Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                Text('Tavily API Key')
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                  TextInput({ text: this.searchTavilyApiKey, placeholder: 'Tavily API Key' })
                    .width('100%')
                    .backgroundColor(Color.Transparent)
                    .onChange((value: string) => {
                      this.searchTavilyApiKey = value
                    })
                    .type(InputType.Password)
                    .enableAutoFill(false)
                    .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                    .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                    .height(SETTINGS_FORM_FIELD_HEIGHT)
                    .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                    .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)

              Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                Text($r('app.string.search_tavily_base_url'))
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                  TextInput({ text: this.searchTavilyBaseUrl, placeholder: $r('app.string.search_tavily_base_url') })
                    .width('100%')
                    .backgroundColor(Color.Transparent)
                    .onChange((value: string) => {
                      this.searchTavilyBaseUrl = value
                    })
                    .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                    .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                    .height(SETTINGS_FORM_FIELD_HEIGHT)
                    .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                    .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                }
                Text($r('app.string.search_tavily_base_url_hint'))
                  .font(getSettingsTypography().subtitle)
                  .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                  .fontColor($r('app.color.text_caption'))
                  .width('100%')
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }

            if (this.searchEngine === SearchEngine.EXA) {
              Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                Text($r('app.string.search_exa_api_key'))
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                  TextInput({ text: this.searchExaApiKey, placeholder: $r('app.string.search_exa_api_key') })
                    .width('100%')
                    .backgroundColor(Color.Transparent)
                    .onChange((value: string) => {
                      this.searchExaApiKey = value
                    })
                    .type(InputType.Password)
                    .enableAutoFill(false)
                    .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                    .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                    .height(SETTINGS_FORM_FIELD_HEIGHT)
                    .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                    .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)

              Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                Text($r('app.string.search_exa_base_url'))
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                  TextInput({ text: this.searchExaBaseUrl, placeholder: $r('app.string.search_exa_base_url') })
                    .width('100%')
                    .backgroundColor(Color.Transparent)
                    .onChange((value: string) => {
                      this.searchExaBaseUrl = value
                    })
                    .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                    .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                    .height(SETTINGS_FORM_FIELD_HEIGHT)
                    .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                    .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }

            if (this.searchEngine === SearchEngine.BOCHA) {
              Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                Text('博查(Bocha) API Key')
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                  TextInput({ text: this.searchBochaApiKey, placeholder: '博查(Bocha) API Key' })
                    .width('100%')
                    .backgroundColor(Color.Transparent)
                    .onChange((value: string) => {
                      this.searchBochaApiKey = value
                    })
                    .type(InputType.Password)
                    .enableAutoFill(false)
                    .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                    .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                    .height(SETTINGS_FORM_FIELD_HEIGHT)
                    .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                    .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)

              Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                Text('Base URL')
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                  TextInput({ text: this.searchBochaBaseUrl, placeholder: 'https://api.bochaai.com' })
                    .width('100%')
                    .backgroundColor(Color.Transparent)
                    .onChange((value: string) => {
                      this.searchBochaBaseUrl = value
                    })
                    .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                    .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                    .height(SETTINGS_FORM_FIELD_HEIGHT)
                    .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                    .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }

            if (this.searchEngine === SearchEngine.DEEPSEEK) {
              Row() {
                Text(pickLocalizedText('自动匹配 DeepSeek 服务商', 'Auto-match DeepSeek provider'))
                  .font(getSettingsTypography().itemTitle)
                  .fontColor(getAppUiState().themeTextPrimary)
                  .layoutWeight(1)

                Toggle({ type: ToggleType.Switch, isOn: this.searchDeepSeekUseCurrentProvider })
                  .selectedColor(this.themePrimary)
                  .systemMaterial(createAppImmersiveMaterial())
                  .switchPointColor(Color.White)
                  .onChange((value: boolean) => {
                    this.searchDeepSeekUseCurrentProvider = value
                  })
              }
              .width('100%')
              .padding({ top: 2 })

              if (this.searchDeepSeekUseCurrentProvider) {
                Text(pickLocalizedText(
                  '请求保存在服务商管理 DeepSeek 官方 Anthropic 端点',
                  'Auto mode calls the official DeepSeek Anthropic endpoint.'
                ))
                  .font(getSettingsTypography().subtitle)
                  .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                  .fontColor($r('app.color.text_caption'))
                  .width('100%')
              } else {
                Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                  Text('DeepSeek Web Search API Key')
                    .font(getSettingsTypography().fieldLabel)
                    .fontColor($r('app.color.text_secondary'))
                    .width('100%')
                  ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                    TextInput({ text: this.searchDeepSeekApiKey, placeholder: 'DeepSeek Web Search API Key' })
                      .width('100%')
                      .backgroundColor(Color.Transparent)
                      .onChange((value: string) => {
                        this.searchDeepSeekApiKey = value
                      })
                      .type(InputType.Password)
                      .enableAutoFill(false)
                      .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                      .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                      .height(SETTINGS_FORM_FIELD_HEIGHT)
                      .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                      .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                  }
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)

                Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                  Text('Base URL')
                    .font(getSettingsTypography().fieldLabel)
                    .fontColor($r('app.color.text_secondary'))
                    .width('100%')
                  ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                    TextInput({
                      text: this.searchDeepSeekBaseUrl,
                      placeholder: DEEPSEEK_WEB_SEARCH_DEFAULT_BASE_URL
                    })
                      .width('100%')
                      .backgroundColor(Color.Transparent)
                      .onChange((value: string) => {
                        this.searchDeepSeekBaseUrl = value
                      })
                      .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                      .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                      .height(SETTINGS_FORM_FIELD_HEIGHT)
                      .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                      .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                  }
                  Text(pickLocalizedText(
                    '填写 Anthropic 兼容接口前缀，默认请求 /anthropic/v1/messages。',
                    'Enter an Anthropic-compatible API prefix; the default calls /anthropic/v1/messages.'
                  ))
                    .font(getSettingsTypography().subtitle)
                    .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                    .fontColor($r('app.color.text_caption'))
                    .width('100%')
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
              }
            }

            if (this.searchEngine === SearchEngine.BING) {
              Row() {
                Column({ space: 2 }) {
                  Text($r('app.string.search_query_optimization'))
                    .font(getSettingsTypography().itemTitle)
                    .fontColor(getAppUiState().themeTextPrimary)
                    .width('100%')

                  Text($r('app.string.search_query_optimization_hint'))
                    .font(getSettingsTypography().subtitle)
                    .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                    .fontColor($r('app.color.text_caption'))
                    .width('100%')
                    .padding({ right: 8 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Toggle({ type: ToggleType.Switch, isOn: this.searchQueryOptimizationEnabled })
                  .selectedColor(this.themePrimary)
                  .systemMaterial(createAppImmersiveMaterial())
                  .switchPointColor(Color.White)
                  .onChange((value: boolean) => {
                    this.searchQueryOptimizationEnabled = value
                  })
              }
              .width('100%')
              .padding({ top: 2 })
            }
          }
          .width('100%')
          .padding(SETTINGS_SHEET_CARD_PADDING)
          .alignItems(HorizontalAlign.Start)
          .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
          .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 16, right: 16, top: 8, bottom: 24 })
    }
  }

  @Builder
  McpServerSheetBuilder() {
    HdsSheetContainer({
      title: this.getMcpFormTitle(),
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      showTrailing: true,
      trailingEnabled: !this.isSavingMcpServer,
      trailingLoading: this.isSavingMcpServer,
      trailingColor: this.themePrimary,
      fillHeight: true,
      overlayTitleBar: true,
      onBack: (): void => {
        this.showMcpServerSheet = false
      },
      onTrailingClick: (): void => {
        this.handleSaveMcpServer()
      }
    }) {
      Scroll() {
        Column({ space: SETTINGS_SHEET_SECTION_GAP }) {
          Column({ space: 12 }) {
            Row({ space: 12 }) {
              Column() {
                SymbolGlyph($r('sys.symbol.cloud'))
                  .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                  .fontSize(22)
                  .fontColor([this.themePrimary])
              }
              .width(46)
              .height(46)
              .borderRadius(16)
              .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '12'))
              .justifyContent(FlexAlign.Center)

              Column({ space: 4 }) {
                Row({ space: 8 }) {
                  Text(this.getMcpFormHeroTitle())
                    .font(getSettingsTypography().sectionTitle)
                    .fontColor(getAppUiState().themeTextPrimary)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })

                  Text(this.getMcpFormModeTag())
                    .fontSize(10)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_caption'))
                    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                    .borderRadius(999)
                    .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '20' : '10'))
                }
                .width('100%')

                Text(this.getMcpFormHeroDescription())
                  .font(getSettingsTypography().subtitle)
                  .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                  .fontColor($r('app.color.text_caption'))
                  .width('100%')

                if (this.getMcpFormTargetHint() !== '') {
                  Text(this.getMcpFormTargetHint())
                    .font(getSettingsTypography().subtitle)
                    .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                    .fontColor($r('app.color.text_caption'))
                    .width('100%')
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')

            Row({ space: 8 }) {
              Text(this.getMcpFormAuthLabel())
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_caption'))
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .borderRadius(999)
                .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '20' : '10'))

              Text(this.getMcpFormEnableLabel())
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_secondary'))
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .borderRadius(999)
                .backgroundColor(getAppUiState().themeBackground)
            }
            .width('100%')
          }
          .width('100%')
          .padding(SETTINGS_SHEET_CARD_PADDING)
          .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
          .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })

          Column({ space: SETTINGS_SHEET_FIELD_GAP }) {
            Column({ space: 4 }) {
              Text(pickLocalizedText('连接信息', 'Connection'))
                .font(getSettingsTypography().sectionTitle)
                .fontColor(getAppUiState().themeTextPrimary)

              Text(pickLocalizedText('填写名称和服务地址。', 'Set the display name and service URL.'))
                .font(getSettingsTypography().subtitle)
                .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                .fontColor($r('app.color.text_caption'))
                .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)

              Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                Text(pickLocalizedText('显示名称', 'Display Name'))
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')

                ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                  TextInput({ text: this.mcpFormName, placeholder: pickLocalizedText(
                    '例如 GitHub MCP / Timebook MCP',
                    'e.g. GitHub MCP / Timebook MCP'
                  ) })
                    .width('100%')
                    .backgroundColor(Color.Transparent)
                    .onChange((value: string) => {
                      this.mcpFormName = value
                    })
                    .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                    .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                    .height(SETTINGS_FORM_FIELD_HEIGHT)
                    .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                    .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                }
              }
              .width('100%')

              Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                Text(pickLocalizedText('服务地址', 'Service URL'))
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')

                ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                  TextInput({ text: this.mcpFormBaseUrl, placeholder: 'https://your-mcp.example.com/mcp' })
                    .width('100%')
                    .backgroundColor(Color.Transparent)
                    .onChange((value: string) => {
                      this.mcpFormBaseUrl = value
                    })
                    .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                    .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                    .height(SETTINGS_FORM_FIELD_HEIGHT)
                    .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                    .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                }

                Text(pickLocalizedText('请输入完整的 HTTP/HTTPS 地址。', 'Enter the full HTTP or HTTPS URL.'))
                  .font(getSettingsTypography().subtitle)
                  .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                  .fontColor($r('app.color.text_caption'))
                  .width('100%')
              }
              .width('100%')
            }
          .width('100%')
          .padding(SETTINGS_SHEET_CARD_PADDING)
          .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
          .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })

          Column({ space: SETTINGS_SHEET_FIELD_GAP }) {
            Column({ space: 4 }) {
              Text(pickLocalizedText('认证策略', 'Authentication'))
                  .font(getSettingsTypography().sectionTitle)
                  .fontColor(getAppUiState().themeTextPrimary)

                Text(pickLocalizedText('按服务要求选择认证方式。', 'Choose the auth method required by the server.'))
                  .font(getSettingsTypography().subtitle)
                  .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                  .fontColor($r('app.color.text_caption'))
                  .width('100%')
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)

              SettingsFormSelect({
                label: pickLocalizedText('认证类型', 'Auth Type'),
                options: this.mcpAuthTypeOptions,
                selectedIndex: this.mcpAuthTypeSelectedIndex,
                displayValue: this.mcpAuthTypeSelectedIndex === 1 ? 'Bearer' : 'None',
                onSelect: (index: number, _value: string): void => {
                  this.handleMcpAuthTypeSelect(index)
                }
              })

              if (this.mcpFormAuthType === McpAuthType.BEARER) {
                Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                  Text('Bearer Token')
                    .font(getSettingsTypography().fieldLabel)
                    .fontColor($r('app.color.text_secondary'))
                    .width('100%')

                  ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                    TextInput({ text: this.mcpFormAuthToken, placeholder: pickLocalizedText(
                      '输入 Bearer Token',
                      'Enter bearer token'
                    ) })
                      .width('100%')
                      .backgroundColor(Color.Transparent)
                      .onChange((value: string) => {
                        this.mcpFormAuthToken = value
                      })
                      .type(InputType.Password)
                      .enableAutoFill(false)
                      .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                      .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                      .height(SETTINGS_FORM_FIELD_HEIGHT)
                      .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                      .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                  }

                  Text(pickLocalizedText(
                    '系统会自动附加 Authorization。',
                    'Authorization is added automatically.'
                  ))
                    .font(getSettingsTypography().subtitle)
                    .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                    .fontColor($r('app.color.text_caption'))
                    .width('100%')
                }
                .width('100%')
              } else {
                Row({ space: 10 }) {
                  Column() {
                    SymbolGlyph($r('sys.symbol.checkmark_circle'))
                      .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                      .fontSize(16)
                      .fontColor([this.themePrimary])
                  }
                  .width(28)
                  .height(28)
                  .borderRadius(14)
                  .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '20' : '10'))
                  .justifyContent(FlexAlign.Center)

                  Column({ space: 3 }) {
                    Text(pickLocalizedText('未设置额外认证', 'No extra authentication'))
                      .font(getSettingsTypography().itemTitle)
                      .fontColor(getAppUiState().themeTextPrimary)

                    Text(pickLocalizedText(
                      '当前服务将直接使用基础连接信息。',
                      'This server uses the base connection settings directly.'
                    ))
                      .font(getSettingsTypography().subtitle)
                      .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                      .fontColor($r('app.color.text_caption'))
                      .width('100%')
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')
                .padding(12)
                .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                .backgroundColor(getAppUiState().themeBackground)
              }
            }
          .width('100%')
          .padding(SETTINGS_SHEET_CARD_PADDING)
          .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
          .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })

          Column({ space: SETTINGS_SHEET_FIELD_GAP }) {
            Row({ space: 8 }) {
              Text(pickLocalizedText('自定义请求头', 'Custom Headers'))
                  .font(getSettingsTypography().sectionTitle)
                  .fontColor(getAppUiState().themeTextPrimary)
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })

                Toggle({ type: ToggleType.Switch, isOn: this.showMcpCustomHeadersEditor })
                  .selectedColor(this.themePrimary)
                  .systemMaterial(createAppImmersiveMaterial())
                  .switchPointColor(Color.White)
                  .onChange((isOn: boolean) => {
                    this.showMcpCustomHeadersEditor = isOn
                  })
              }
              .width('100%')

              if (this.showMcpCustomHeadersEditor) {
                Row() {
                  SettingsActionButton({
                    label: pickLocalizedText('新增请求头', 'Add header'),
                    leadingSymbol: $r('sys.symbol.plus'),
                    compact: true,
                    buttonHeight: 32,
                    tint: withColorAlpha(this.themePrimary, '30'),
                    onActivate: (): void => {
                      this.addMcpHeaderEntry()
                    }
                  })
                  Blank()
                }
                .width('100%')
              }

              if (this.showMcpCustomHeadersEditor) {
                ForEach(this.mcpFormCustomHeaderEntries, (entry: McpHeaderEntry, index: number) => {
                  Column({ space: 10 }) {
                    Row() {
                      Text(pickLocalizedText(`请求头 ${index + 1}`, `Header ${index + 1}`))
                        .font(getSettingsTypography().itemTitle)
                        .fontColor(getAppUiState().themeTextPrimary)
                        .layoutWeight(1)

                      if (this.isSensitiveMcpHeaderName(entry.name)) {
                        Text(pickLocalizedText('敏感', 'Sensitive'))
                          .fontSize(10)
                          .fontWeight(FontWeight.Medium)
                          .fontColor('#D97757')
                          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                          .borderRadius(999)
                          .backgroundColor(this.isDarkMode ? '#4A2D1A' : '#FFF1E8')
                          .margin({ right: 8 })
                      }

                      SettingsActionButton({
                        label: $r('app.string.delete'),
                        compact: true,
                        buttonHeight: 30,
                        foreground: $r('app.color.status_error'),
                        onActivate: (): void => {
                          this.removeMcpHeaderEntry(entry.id)
                        }
                      })
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center)

                    Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                      Text(pickLocalizedText('名称', 'Name'))
                        .font(getSettingsTypography().fieldLabel)
                        .fontColor($r('app.color.text_secondary'))
                        .width('100%')

                      ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                        TextInput({ text: entry.name, placeholder: pickLocalizedText(
                          '例如 timebook-mcp-token',
                          'e.g. timebook-mcp-token'
                        ) })
                          .width('100%')
                          .backgroundColor(Color.Transparent)
                          .onChange((value: string) => {
                            this.updateMcpHeaderEntryName(entry.id, value)
                          })
                          .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                          .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                          .height(SETTINGS_FORM_FIELD_HEIGHT)
                          .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                          .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                      }
                    }
                    .width('100%')

                    Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                      Text(pickLocalizedText('值', 'Value'))
                        .font(getSettingsTypography().fieldLabel)
                        .fontColor($r('app.color.text_secondary'))
                        .width('100%')

                      if (this.isSensitiveMcpHeaderName(entry.name)) {
                        ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                          TextInput({ text: entry.value, placeholder: pickLocalizedText(
                            '输入 Header Value',
                            'Enter header value'
                          ) })
                            .width('100%')
                            .backgroundColor(Color.Transparent)
                            .onChange((value: string) => {
                              this.updateMcpHeaderEntryValue(entry.id, value)
                            })
                            .type(InputType.Password)
                            .enableAutoFill(false)
                            .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                            .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                            .height(SETTINGS_FORM_FIELD_HEIGHT)
                            .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                            .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                        }
                      } else {
                        ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                          TextInput({ text: entry.value, placeholder: pickLocalizedText(
                            '输入 Header Value',
                            'Enter header value'
                          ) })
                            .width('100%')
                            .backgroundColor(Color.Transparent)
                            .onChange((value: string) => {
                              this.updateMcpHeaderEntryValue(entry.id, value)
                            })
                            .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                            .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                            .height(SETTINGS_FORM_FIELD_HEIGHT)
                            .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                            .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                        }
                      }
                    }
                    .width('100%')
                  }
                  .width('100%')
                  .padding(14)
                  .borderRadius(16)
                  .backgroundColor(this.isDarkMode ? '#14FFFFFF' : '#08000000')
                  .border({ width: 0.5, color: this.isDarkMode ? '#1FFFFFFF' : '#12000000' })
                }, (entry: McpHeaderEntry) => entry.id)
              }
            }
          .width('100%')
          .padding(SETTINGS_SHEET_CARD_PADDING)
          .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
          .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })

          Row({ space: 12 }) {
            Column({ space: 4 }) {
              Text(pickLocalizedText('启用该 Server', 'Enable This Server'))
                .font(getSettingsTypography().itemTitle)
                .fontColor(getAppUiState().themeTextPrimary)
                .width('100%')

              Text(this.mcpFormEnabled
                ? pickLocalizedText('保存后立即连接并发现工具。', 'Connect and discover tools right after saving.')
                : pickLocalizedText('仅保存当前配置。', 'Only save the current configuration.'))
                .font(getSettingsTypography().subtitle)
                .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                .fontColor($r('app.color.text_caption'))
                .width('100%')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Toggle({ type: ToggleType.Switch, isOn: this.mcpFormEnabled })
              .selectedColor(this.themePrimary)
              .systemMaterial(createAppImmersiveMaterial())
              .switchPointColor(Color.White)
              .onChange((value: boolean) => {
                this.mcpFormEnabled = value
              })
          }
          .width('100%')
          .padding(SETTINGS_SHEET_CARD_PADDING)
          .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
          .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: HDS_SHEET_CONTENT_TOP_PADDING, bottom: 28 })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
  }

  @Builder
  SkillConfigSheetBuilder() {
    HdsSheetContainer({
      title: this.getSkillFormTitle(),
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      showTrailing: !this.skillReadOnly,
      trailingEnabled: !this.isSavingSkill && !this.isImportingSkillDocs,
      trailingLoading: this.isSavingSkill,
      trailingColor: this.themePrimary,
      fillHeight: true,
      overlayTitleBar: true,
      onBack: (): void => {
        this.showSkillConfigSheet = false
      },
      onTrailingClick: (): void => {
        this.handleSaveSkill()
      }
    }) {
      Scroll() {
        Column({ space: SETTINGS_SHEET_SECTION_GAP }) {
          if (!this.skillReadOnly) {
            Column({ space: SETTINGS_SHEET_FIELD_GAP }) {
              Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                Text(pickLocalizedText('名称', 'Name'))
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                  TextInput({ text: this.skillFormName, placeholder: 'app-help' })
                    .width('100%')
                    .height(SETTINGS_FORM_FIELD_HEIGHT)
                    .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                    .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                    .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                    .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                    .backgroundColor(Color.Transparent)
                    .onChange((value: string): void => { this.skillFormName = value })
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)

              Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                Text(pickLocalizedText('描述', 'Description'))
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                  TextArea({ text: this.skillFormDescription,
                    placeholder: pickLocalizedText('什么时候使用这个 Skill？', 'When should this skill be used?') })
                    .width('100%')
                    .constraintSize({ minHeight: SETTINGS_FORM_FIELD_HEIGHT, maxHeight: 120 })
                    .align(Alignment.Start)
                    .textAlign(TextAlign.Start)
                    .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X, top: 10, bottom: 10 })
                    .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                    .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                    .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                    .backgroundColor(Color.Transparent)
                    .onChange((value: string): void => { this.skillFormDescription = value })
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)

              Row() {
                Text(this.skillForm.manualOnly ? pickLocalizedText('文档设为仅手动使用', 'Manual use only')
                  : pickLocalizedText('允许模型使用', 'Available to the model'))
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor(getAppUiState().themeTextPrimary)
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.skillFormEnabled && !this.skillForm.manualOnly })
                  .enabled(!this.skillForm.manualOnly)
                  .selectedColor(this.themePrimary)
                  .systemMaterial(createAppImmersiveMaterial())
                  .switchPointColor(Color.White)
                  .onChange((value: boolean): void => { this.skillFormEnabled = value })
              }
              .width('100%')
            }
            .width('100%')
            .padding(SETTINGS_SHEET_CARD_PADDING)
            .alignItems(HorizontalAlign.Start)
            .borderRadius(LIST_MATERIAL_CARD_RADIUS)
            .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
            .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })
          }
          Column() {
            SkillDocumentsEditor({
              documents: this.skillDocuments,
              resourcePaths: this.skillResources.map((file: SkillFile): string => file.path),
              readOnly: this.skillReadOnly,
              onImportState: (busy: boolean): void => { this.isImportingSkillDocs = busy },
              onDocumentsChange: (docs: SkillDraftDocument[]): void => { this.skillDocuments = docs }
            })
          }
          .width('100%')
          .padding(SETTINGS_SHEET_CARD_PADDING)
          .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
          .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: HDS_SHEET_CONTENT_TOP_PADDING, bottom: 28 })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
  }

  @Builder
  private SkillTreeImportSheetBuilder() {
    HdsSheetContainer({
      title: pickLocalizedText('批量导入 Skill Tree', 'Import Skill Tree'),
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      showTrailing: true,
      trailingEnabled: !this.isImportingSkillTree && this.skillTreeImportSelectedKeys.length > 0,
      trailingLoading: this.isImportingSkillTree,
      trailingColor: this.themePrimary,
      fillHeight: true,
      overlayTitleBar: true,
      onBack: (): void => {
        this.showSkillTreeImportSheet = false
      },
      onTrailingClick: (): void => {
        void this.handleConfirmSkillTreeImport()
      }
    }) {
      Scroll() {
        Column({ space: SETTINGS_SHEET_SECTION_GAP }) {
          Column({ space: SETTINGS_SHEET_FIELD_GAP }) {
            Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
              Text(pickLocalizedText('集合分组名称（留空则平铺）', 'Tree group name (leave blank for flat list)'))
                .font(getSettingsTypography().fieldLabel)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
              ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                TextInput({
                  text: this.skillTreeImportGroupName,
                  placeholder: pickLocalizedText('例如：anthropics/skills', 'e.g. anthropics/skills')
                })
                  .width('100%')
                  .height(SETTINGS_FORM_FIELD_HEIGHT)
                  .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
                  .placeholderFont({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
                  .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
                  .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
                  .backgroundColor(Color.Transparent)
                  .onChange((value: string): void => {
                    this.skillTreeImportGroupName = value
                  })
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)

            Row() {
              Text(pickLocalizedText('覆盖同名 Skill', 'Overwrite same-name Skills'))
                .font(getSettingsTypography().fieldLabel)
                .fontColor(getAppUiState().themeTextPrimary)
                .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.skillTreeImportOverwrite })
                .selectedColor(this.themePrimary)
                .systemMaterial(createAppImmersiveMaterial())
                .switchPointColor(Color.White)
                .onChange((value: boolean): void => {
                  this.skillTreeImportOverwrite = value
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(SETTINGS_SHEET_CARD_PADDING)
          .alignItems(HorizontalAlign.Start)
          .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
          .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })

          Row({ space: 8 }) {
            Text(pickLocalizedText(
              `已发现 ${this.skillTreeImportCandidates.length} 个 Skill · 已选 ${this.skillTreeImportSelectedKeys.length} 个`,
              `Found ${this.skillTreeImportCandidates.length} Skills · ${this.skillTreeImportSelectedKeys.length} selected`
            ))
              .font(getSettingsTypography().subtitle)
              .fontColor($r('app.color.text_caption'))
              .layoutWeight(1)

            SettingsActionButton({
              label: this.skillTreeImportSelectedKeys.length === this.skillTreeImportCandidates.length
                ? pickLocalizedText('取消全选', 'Clear All')
                : pickLocalizedText('全选', 'Select All'),
              compact: true,
              buttonHeight: 30,
              onActivate: (): void => this.toggleSelectAllSkillTreeCandidates()
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Column({ space: 10 }) {
            ForEach(this.skillTreeImportCandidates, (candidate: DiscoveredSkillPackage, index: number) => {
              Row({ space: 12 }) {
                Stack({ alignContent: Alignment.Center }) {
                  if (this.isSkillTreeCandidateSelected(candidate, index)) {
                    SymbolGlyph($r('sys.symbol.checkmark'))
                      .fontSize(13)
                      .fontColor([Color.White])
                  }
                }
                .width(22)
                .height(22)
                .borderRadius(11)
                .backgroundColor(this.isSkillTreeCandidateSelected(candidate, index)
                  ? this.themePrimary
                  : Color.Transparent)
                .border({
                  width: 1.5,
                  color: this.isSkillTreeCandidateSelected(candidate, index)
                    ? this.themePrimary
                    : (this.isDarkMode ? '#40FFFFFF' : '#33000000')
                })
                .flexShrink(0)

                Column({ space: 4 }) {
                  Row({ space: 6 }) {
                    Text(candidate.name)
                      .font(getSettingsTypography().itemTitle)
                      .fontColor(getAppUiState().themeTextPrimary)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)

                    Text(formatLocalizedCount(candidate.files.length, '个文件', 'file', 'files'))
                      .fontSize(11)
                      .fontColor(this.themePrimary)
                      .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                      .borderRadius(999)
                      .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)

                  if (candidate.subpath !== '') {
                    Text(candidate.subpath)
                      .fontSize(11.5)
                      .fontColor($r('app.color.text_secondary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                  }

                  if (candidate.description.trim() !== '') {
                    Text(candidate.description.trim())
                      .font(getSettingsTypography().subtitle)
                      .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                      .fontColor($r('app.color.text_caption'))
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                  }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
              }
              .width('100%')
              .padding(14)
              .alignItems(VerticalAlign.Top)
              .borderRadius(LIST_MATERIAL_CARD_RADIUS)
              .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
              .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })
              .onClick((): void => this.toggleSkillTreeCandidate(candidate, index))
            }, (candidate: DiscoveredSkillPackage, index: number) => this.skillTreeCandidateKey(candidate, index))
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: HDS_SHEET_CONTENT_TOP_PADDING, bottom: 28 })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
  }

  @Builder
  private CategoryDivider() {
    Row() {
      Divider()
        .strokeWidth(0.5)
        .color(getAppUiState().themePrimaryLight)
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
  }

  @Builder
  private BuiltinCategoryItems(category: BuiltinToolCategory, dividerBeforeFirst: boolean) {
    ForEach(this.getBuiltinToolsByCategory(category), (tool: ToolConfig, index: number) => {
      if (dividerBeforeFirst || index > 0) {
        this.CategoryDivider()
      }
      BuiltinToolCardItem({
        embedded: true,
        tool: tool,
        selected: this.isToolSelected(tool.id),
        configurable: tool.id === MODLENS_READ_IMAGE_TOOL_ID || tool.id === BUILTIN_BROWSER_TOOL_ID,
        onToggle: (enabled: boolean): void => {
          this.handleBuiltinToolSelectionChanged(tool.id, enabled)
        },
        onConfigure: (): void => {
          if (tool.id === BUILTIN_BROWSER_TOOL_ID) {
            this.showBrowserConfigSheet = true
          } else {
            this.openModLensConfig()
          }
        }
      })
    }, (tool: ToolConfig) => tool.id)
  }

  @Builder
  private BuiltinCategoryCard(category: BuiltinToolCategory) {
    if (this.getBuiltinToolsByCategory(category).length > 0) {
      ToolCategoryCard({ title: getBuiltinToolCategoryTitle(category) }) {
        this.BuiltinCategoryItems(category, false)
      }
    }
  }

  build() {
    Column() {
      Column() {
        if (this.showHeader) {
          Row() {
            Text($r('app.string.tools_center_title'))
              .font(getSettingsTypography().pageTitle)
              .fontColor(getAppUiState().themeTextPrimary)

            Blank()

            Button($r('app.string.tools_center_refresh'))
              .height(30)
              .fontSize(12)
              .type(ButtonType.Capsule)
              .stateEffect(false)
              .backgroundColor(this.themePrimary)
              .fontColor(Color.White)
              .onClick(() => {
                this.refreshMcpServersInBackground(true)
              })
          }
          .width('100%')
          .height(56)
          .padding({ left: 16, right: 16 })
          .alignItems(VerticalAlign.Center)
        }

        if (this.isLoading) {
          Column() {
            LoadingProgress()
              .width(42)
              .height(42)
              .color(this.themePrimary)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ top: this.contentTopPadding })
        } else {
          Scroll(this.contentScroller) {
            // 与其他设置页共用单层留白；最大宽度只约束卡片，不缩窄滚动和阴影区域。
            Column() {
              Column({ space: 12 }) {
                ToolCategoryCard({ title: getBuiltinToolCategoryTitle(BuiltinToolCategory.WEB) }) {
                  SearchServiceCardItem({
                    embedded: true,
                    searchEnabled: this.searchServiceEnabled,
                    searchEngineDisplayValue: this.searchEngineDisplayValue,
                    onToggle: (enabled: boolean) => {
                      this.handleSearchServiceEnabledChanged(enabled)
                    },
                    onOpenConfig: () => {
                      this.showSearchConfigSheet = true
                    }
                  })

                  this.CategoryDivider()

                  RetrievalCallLimitCardItem({
                    embedded: true,
                    webSearchCallLimit: this.webSearchCallLimit,
                    knowledgeSearchCallLimit: this.knowledgeSearchCallLimit,
                    onWebSearchLimitChange: (limit: number): void => {
                      this.handleWebSearchCallLimitChanged(limit)
                    },
                    onKnowledgeSearchLimitChange: (limit: number): void => {
                      this.handleKnowledgeSearchCallLimitChanged(limit)
                    }
                  })

                  this.BuiltinCategoryItems(BuiltinToolCategory.WEB, true)
                }

                ToolCategoryCard({ title: getBuiltinToolCategoryTitle(BuiltinToolCategory.EMAIL) }) {
                  EmailAccountSettingsCard({ embedded: true })
                  this.BuiltinCategoryItems(BuiltinToolCategory.EMAIL, true)
                }

                ToolCategoryCard({ title: getBuiltinToolCategoryTitle(BuiltinToolCategory.MAPS) }) {
                  this.BuiltinCategoryItems(BuiltinToolCategory.MAPS, false)
                  if (this.getBuiltinToolsByCategory(BuiltinToolCategory.MAPS).length > 0) {
                    this.CategoryDivider()
                  }
                  SavedPlacesCard({
                    embedded: true,
                    toolEnabled: this.isToolSelected(SAVED_PLACES_TOOL_ID),
                    onToggle: (enabled: boolean): void => {
                      this.handleBuiltinToolSelectionChanged(SAVED_PLACES_TOOL_ID, enabled)
                    }
                  })
                }

                this.BuiltinCategoryCard(BuiltinToolCategory.CALENDAR)
                this.BuiltinCategoryCard(BuiltinToolCategory.DOCUMENTS)
                this.BuiltinCategoryCard(BuiltinToolCategory.COMPUTING)

                ToolCategoryCard({ title: getBuiltinToolCategoryTitle(BuiltinToolCategory.ASSISTANT) }) {
                  ContextCompactCardItem({
                    embedded: true,
                    compactEnabled: this.contextCompactEnabled,
                    thresholdPercent: this.contextCompactThresholdPercent,
                    maxContextTokens: this.contextCompactMaxTokens,
                    onToggle: (enabled: boolean) => {
                      this.handleContextCompactEnabledChanged(enabled)
                    },
                    onThresholdChange: (percent: number) => {
                      this.handleContextCompactThresholdChanged(percent)
                    },
                    onMaxContextTokensChange: (tokens: number) => {
                      this.handleContextCompactMaxTokensChanged(tokens)
                    }
                  })
                  this.BuiltinCategoryItems(BuiltinToolCategory.ASSISTANT, true)
                }

                SkillServiceCardItem({
                  skillEnabled: this.skillToolEnabled,
                  totalSkillCount: this.skills.length,
                  enabledSkillCount: this.getEnabledSkillCount(),
                  skills: this.skills,
                  onToggle: (enabled: boolean) => {
                    this.handleSkillToolEnabledChanged(enabled)
                  },
                  onCreateSkill: () => {
                    this.openCreateSkill()
                  },
                  onImportSkill: (folder: boolean): void => { this.importSkill(folder) },
                  onPreviewSkill: (skill: SkillConfig): void => { this.openEditSkill(skill, true) },
                  onToggleSkillEnabled: (skillId: string, enabled: boolean) => {
                    this.updateSkillEnabled(skillId, enabled)
                  },
                  onToggleSkillGroupEnabled: (groupName: string, enabled: boolean) => {
                    this.updateSkillGroupEnabled(groupName, enabled)
                  },
                  onEditSkill: (skill: SkillConfig) => {
                    this.openEditSkill(skill)
                  },
                  onDeleteSkill: (skillId: string) => {
                    this.handleDeleteSkill(skillId)
                  }
                })

                this.BuiltinCategoryCard(BuiltinToolCategory.OTHER)

                Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                  Row() {
                    Text(pickLocalizedText('MCP 服务', 'MCP Services'))
                      .font(getSettingsTypography().sectionTitle)
                      .fontColor(getAppUiState().themeTextPrimary)
                      .layoutWeight(1)

                    if (this.isRefreshingMcpServers) {
                      LoadingProgress()
                        .width(18)
                        .height(18)
                        .color(this.themePrimary)
                    }
                  }
                  .width('100%')

                  ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
                    Row({ space: 12 }) {
                      ChatFloatingImmersiveButton({
                        barWidth: 42,
                        barHeight: 42,
                        iconResource: $r('sys.symbol.puzzle'),
                        iconSize: 22,
                        iconColor: [this.themePrimary],
                        responsePadding: 0,
                        onButtonClick: (): void => {
                          this.openCreateMcpServer()
                        }
                      }) {
                        Stack({ alignContent: Alignment.Center }) {
                          SymbolGlyph($r('sys.symbol.puzzle'))
                            .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                            .fontSize(22)
                            .fontColor([this.themePrimary])
                        }
                        .width(42)
                        .height(42)
                      }

                      Text(this.mcpServers.length === 0
                        ? pickLocalizedText('还没有 MCP Server', 'No MCP server yet')
                        : this.getMcpServerConnectedCountText())
                        .font(getSettingsTypography().itemTitle)
                        .fontColor(getAppUiState().themeTextPrimary)
                        .layoutWeight(1)

                      Button({ type: ButtonType.Normal }) {
                        Row({ space: 4 }) {
                          ToolServiceActionLabel({ label: pickLocalizedText('新增', 'Add'), expanded: undefined })
                        }
                      }
                      .height(32)
                      .padding(0)
                      .backgroundColor(Color.Transparent)
                      .onClick(() => {
                        this.openCreateMcpServer()
                      })
                    }
                    .width('100%')
                    .padding(16)
                  }

                  ForEach(this.mcpServers, (server: McpServerConfig) => {
                    McpServerCardItem({
                      serverName: server.name,
                      serverBaseUrl: server.baseUrl,
                      serverEnabled: server.enabled,
                      tools: this.getServerTools(server.id),
                      authLabel: this.getMcpServerAuthLabel(server),
                      customHeaderCount: this.getServerCustomHeaderCount(server),
                      onToggleEnabled: (value: boolean) => {
                        this.handleMcpServerEnabledChanged(server.id, value)
                      },
                      onRefresh: () => {
                        this.refreshMcpServer(server.id)
                      },
                      onEdit: () => {
                        this.openEditMcpServer(server)
                      },
                      onDelete: () => {
                        this.handleDeleteMcpServer(server.id)
                      }
                    })
                  }, (server: McpServerConfig) => server.id)
                }
                .width('100%')
              }
              .width('100%')
              .constraintSize({ maxWidth: this.contentMaxWidth })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Center)
            .padding({ left: 16, right: 16, top: this.contentTopPadding + 8, bottom: this.contentBottomPadding })
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
        }
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor(getAppPageBackgroundColor())

      // bindSheet 宿主分离：布尔状态模式下不要把多个 sheet 链到同一个组件上
      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showBrowserConfigSheet, this.BrowserConfigSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.FIT_CONTENT,
          showClose: false,
          dragBar: true,
          backgroundColor: Color.Transparent,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial(),
          preferType: SheetType.BOTTOM,
          onDisappear: (): void => { this.showBrowserConfigSheet = false }
        }, AdaptiveBindSheetSize.STANDARD))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showSearchConfigSheet, this.SearchConfigSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.FIT_CONTENT,
          showClose: false,
          dragBar: true,
          backgroundColor: Color.Transparent,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial(),
          preferType: SheetType.BOTTOM,
          keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
          onWillAppear: () => {
            this.loadSearchSettings()
          },
          shouldDismiss: (dismissAction: SheetDismiss) => {
            this.requestCloseSearchConfigSheet(dismissAction)
          },
          onDisappear: () => {
            this.showSearchConfigSheet = false
            this.loadSearchSettings()
          }
        }, AdaptiveBindSheetSize.STANDARD))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showModLensConfigSheet, this.ModLensConfigSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          detents: [SheetSize.LARGE],
          showClose: false,
          dragBar: true,
          backgroundColor: Color.Transparent,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial(),
          preferType: SheetType.BOTTOM,
          keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
          onWillAppear: () => {
            this.loadModLensConfig()
          },
          onDisappear: () => {
            this.showModLensConfigSheet = false
            this.enableModLensAfterSave = false
            this.loadModLensConfig()
          }
        }, AdaptiveBindSheetSize.STANDARD))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showSkillConfigSheet, this.SkillConfigSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          detents: [SheetSize.LARGE],
          showClose: false,
          dragBar: true,
          backgroundColor: Color.Transparent,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial(),
          preferType: SheetType.BOTTOM,
          keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
          onDisappear: () => {
            this.showSkillConfigSheet = false
            this.isImportingSkillDocs = false
            this.skillDocuments = []
            this.skillResources = []
            this.originalSkillEntry = ''
            this.loadSkills()
          }
        }, AdaptiveBindSheetSize.WIDE))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showSkillTreeImportSheet, this.SkillTreeImportSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          detents: [SheetSize.LARGE],
          showClose: false,
          dragBar: true,
          backgroundColor: Color.Transparent,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial(),
          preferType: SheetType.BOTTOM,
          keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
          onDisappear: () => {
            this.showSkillTreeImportSheet = false
            this.skillTreeImportCandidates = []
            this.skillTreeImportSelectedKeys = []
          }
        }, AdaptiveBindSheetSize.WIDE))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showMcpServerSheet, this.McpServerSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          detents: [SheetSize.LARGE],
          showClose: false,
          dragBar: true,
          backgroundColor: Color.Transparent,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial(),
          preferType: SheetType.BOTTOM,
          keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
          onDisappear: () => {
            this.showMcpServerSheet = false
          }
        }, AdaptiveBindSheetSize.WIDE))
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppPageBackgroundColor())
  }
}

@ComponentV2
struct ToolCategoryCard {
  @Param title: string = ''
  @BuilderParam content: () => void

  build() {
    Column() {
      SettingsSectionHeading({ title: this.title })

      ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
        Column() {
          this.content()
        }
        .width('100%')
      }
    }
    .width('100%')
  }
}

interface ToolServiceActionLabelOptions {
  label: ResourceStr
  expanded: boolean | undefined
}

@Builder
function ToolServiceActionLabel($$: ToolServiceActionLabelOptions) {
  Text($$.label)
    .fontSize(11)
    .fontWeight(FontWeight.Medium)
    .fontColor(getAppUiState().themePrimary)
    .maxLines(1)

  SymbolGlyph($$.expanded === undefined ? $r('sys.symbol.chevron_right') : $r('sys.symbol.chevron_down'))
    .renderingStrategy(SymbolRenderingStrategy.SINGLE)
    .fontSize(12)
    .fontColor([getAppUiState().themePrimary])
    .rotate({ angle: $$.expanded ? 180 : 0 })
    .animation($$.expanded === undefined ? undefined : { duration: 220, curve: Curve.EaseOut })
    .accessibilityLevel('no')
}

@ComponentV2
struct SearchServiceCardItem {
  @Param embedded: boolean = false
  @Param searchEnabled: boolean = false
  @Param searchEngineDisplayValue: string = ''
  @Event onToggle: (enabled: boolean) => void = (enabled: boolean) => {}
  @Event onOpenConfig: () => void = () => {}

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private getDisabledText(): string {
    return pickLocalizedText('未启用', 'Disabled')
  }

  private getConfigureText(): string {
    return pickLocalizedText('配置', 'Configure')
  }

  build() {
    ImmersiveListSurface({ isImmersive: !this.embedded, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: 12 }) {
        Row({ space: 12 }) {
          ChatFloatingImmersiveButton({
            barWidth: 44,
            barHeight: 44,
            iconResource: $r('sys.symbol.worldclock_fill_2'),
            iconSize: 20,
            iconColor: [this.themePrimary],
            responsePadding: 0,
            onButtonClick: (): void => {
              this.onOpenConfig()
            }
          }) {
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.worldclock_fill_2'))
                .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                .fontSize(20)
                .fontColor([this.themePrimary])
            }
            .width(44)
            .height(44)
          }

          Column({ space: 6 }) {
            Text($r('app.string.search_service_card_title'))
              .font(getSettingsTypography().itemTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .width('100%')

            Text(this.searchEnabled ? this.searchEngineDisplayValue : this.getDisabledText())
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.searchEnabled })
            .selectedColor(this.themePrimary)
            .systemMaterial(createAppImmersiveMaterial())
            .switchPointColor(Color.White)
            .onChange((value: boolean) => {
              this.onToggle(value)
            })
        }
        .width('100%')

        Row({ space: 4 }) {
          Blank()

          ToolServiceActionLabel({ label: this.getConfigureText(), expanded: undefined })
        }
        .width('100%')
        .onClick(() => {
          this.onOpenConfig()
        })
      }
      .width('100%')
      .padding(16)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        this.onOpenConfig()
      })
    }
  }
}

@ComponentV2
struct RetrievalCallLimitSlider {
  @Param label: string = ''
  @Param callLimit: number = UNLIMITED_RETRIEVAL_CALL_LIMIT
  @Event onLimitChange: (limit: number) => void = (_limit: number): void => {}
  @Local draggingLimit: number = -1

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private getDisplayLimit(): number {
    return this.draggingLimit >= 0 ? this.draggingLimit : this.callLimit
  }

  private getDisplayLimitText(): string {
    const limit = this.getDisplayLimit()
    if (limit === UNLIMITED_RETRIEVAL_CALL_LIMIT) {
      return pickLocalizedText('不设限制', 'No limit')
    }
    return pickLocalizedText(`${limit} 次`, `${limit} calls`)
  }

  private isSliderCommitted(mode: SliderChangeMode): boolean {
    return mode === SliderChangeMode.End || mode === SliderChangeMode.Click
  }

  build() {
    Column({ space: 4 }) {
      Row() {
        Text(this.label)
          .font(getSettingsTypography().fieldLabel)
          .fontColor($r('app.color.text_secondary'))
          .layoutWeight(1)

        Text(this.getDisplayLimitText())
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_caption'))
      }
      .width('100%')

      Slider({
        value: this.getDisplayLimit(),
        min: UNLIMITED_RETRIEVAL_CALL_LIMIT,
        max: MAX_RETRIEVAL_CALL_LIMIT,
        step: 1,
        style: SliderStyle.InSet
      })
        .width('100%')
        .systemMaterial(createAppImmersiveMaterial())
        .selectedColor(this.themePrimary)
        .trackThickness(20)
        .showSteps(true)
        .stepSize(4)
        .stepColor('#B3B3B3')
        .onChange((value: number, mode: SliderChangeMode) => {
          this.draggingLimit = Math.round(value)
          if (this.isSliderCommitted(mode)) {
            const committedLimit = this.draggingLimit
            this.draggingLimit = -1
            this.onLimitChange(committedLimit)
          }
        })

    }
    .width('100%')
  }
}

// Web Search 与知识库各自选择档位，主助手和每个子智能体分别独立计数。
@ComponentV2
struct RetrievalCallLimitCardItem {
  @Param embedded: boolean = false
  @Param webSearchCallLimit: number = UNLIMITED_RETRIEVAL_CALL_LIMIT
  @Param knowledgeSearchCallLimit: number = UNLIMITED_RETRIEVAL_CALL_LIMIT
  @Event onWebSearchLimitChange: (limit: number) => void = (_limit: number): void => {}
  @Event onKnowledgeSearchLimitChange: (limit: number) => void = (_limit: number): void => {}

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  build() {
    ImmersiveListSurface({ isImmersive: !this.embedded, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: 12 }) {
        Row({ space: 12 }) {
          ChatFloatingImmersiveButton({
            barWidth: 44,
            barHeight: 44,
            iconResource: $r('sys.symbol.magnifyingglass'),
            iconSize: 20,
            iconColor: [this.themePrimary],
            responsePadding: 0,
            onButtonClick: (): void => {}
          }) {
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.magnifyingglass'))
                .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                .fontSize(20)
                .fontColor([this.themePrimary])
            }
            .width(44)
            .height(44)
          }

          Column({ space: 4 }) {
            Text(pickLocalizedText('每轮检索次数', 'Searches per turn'))
              .font(getSettingsTypography().itemTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .width('100%')

            Text(pickLocalizedText('设置每轮联网和知识库检索的次数。', 'Set search limits for each turn.'))
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')

        RetrievalCallLimitSlider({
          label: pickLocalizedText('联网搜索', 'Web Search'),
          callLimit: this.webSearchCallLimit,
          onLimitChange: (limit: number): void => {
            this.onWebSearchLimitChange(limit)
          }
        })

        Divider()
          .strokeWidth(0.5)
          .color(getAppUiState().themePrimaryLight)

        RetrievalCallLimitSlider({
          label: pickLocalizedText('知识库检索', 'Knowledge search'),
          callLimit: this.knowledgeSearchCallLimit,
          onLimitChange: (limit: number): void => {
            this.onKnowledgeSearchLimitChange(limit)
          }
        })
      }
      .width('100%')
      .padding(16)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .backgroundColor(Color.Transparent)
    }
  }
}

// 上下文压缩设置卡片：超过阈值后由应用直接压缩，并在同一气泡中继续当前回答。
@ComponentV2
struct ContextCompactCardItem {
  @Param embedded: boolean = false
  @Param compactEnabled: boolean = true
  @Param thresholdPercent: number = DEFAULT_COMPACT_THRESHOLD_PERCENT
  @Param maxContextTokens: number = DEFAULT_CONTEXT_LIMIT_TOKENS
  @Event onToggle: (enabled: boolean) => void = (_enabled: boolean): void => {}
  @Event onThresholdChange: (percent: number) => void = (_percent: number): void => {}
  @Event onMaxContextTokensChange: (tokens: number) => void = (_tokens: number): void => {}

  // 拖动过程中的实时值，抬手（Moving/End）后才写入偏好
  @Local draggingThresholdPercent: number = -1
  @Local draggingMaxContextTokens: number = -1

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private getDisplayThresholdPercent(): number {
    return this.draggingThresholdPercent >= 0 ? this.draggingThresholdPercent : this.thresholdPercent
  }

  private getDisplayMaxContextTokens(): number {
    return this.draggingMaxContextTokens >= 0 ? this.draggingMaxContextTokens : this.maxContextTokens
  }

  private getStatusText(): string {
    if (!this.compactEnabled) {
      return pickLocalizedText('未启用', 'Disabled')
    }
    return pickLocalizedText(
      `上限 ${formatTokenCount(this.getDisplayMaxContextTokens())} · 超过 ${this.getDisplayThresholdPercent()}% 时自动压缩`,
      `Cap ${formatTokenCount(this.getDisplayMaxContextTokens())} · auto-compact above ${this.getDisplayThresholdPercent()}%`
    )
  }

  // 拖动中只更新显示，抬手或点击轨道时才落盘
  private isSliderCommitted(mode: SliderChangeMode): boolean {
    return mode === SliderChangeMode.End || mode === SliderChangeMode.Click
  }

  build() {
    ImmersiveListSurface({ isImmersive: !this.embedded, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: 12 }) {
        Row({ space: 12 }) {
          ChatFloatingImmersiveButton({
            barWidth: 44,
            barHeight: 44,
            iconResource: $r('sys.symbol.doc_zipper'),
            iconSize: 20,
            iconColor: [this.themePrimary],
            responsePadding: 0,
            onButtonClick: (): void => {}
          }) {
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.doc_zipper'))
                .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                .fontSize(20)
                .fontColor([this.themePrimary])
            }
            .width(44)
            .height(44)
          }

          Column({ space: 6 }) {
            Text(pickLocalizedText('上下文压缩', 'Context Compaction'))
              .font(getSettingsTypography().itemTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .width('100%')

            Text(this.getStatusText())
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.compactEnabled })
            .selectedColor(this.themePrimary)
            .systemMaterial(createAppImmersiveMaterial())
            .switchPointColor(Color.White)
            .onChange((value: boolean) => {
              this.onToggle(value)
            })
        }
        .width('100%')

        Text(getLocalizedBuiltinToolDescription(COMPACT_TOOL_ID))
          .font(getSettingsTypography().subtitle)
          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .fontColor($r('app.color.text_caption'))
          .width('100%')

        if (this.compactEnabled) {
          Column({ space: 4 }) {
            Row() {
              Text(pickLocalizedText('上下文长度上限', 'Context length cap'))
                .font(getSettingsTypography().fieldLabel)
                .fontColor($r('app.color.text_secondary'))
                .layoutWeight(1)

              Text(formatTokenCount(this.getDisplayMaxContextTokens()))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_caption'))
            }
            .width('100%')

            Slider({
              value: this.getDisplayMaxContextTokens(),
              min: MIN_CONTEXT_LIMIT_TOKENS,
              max: MAX_CONTEXT_LIMIT_TOKENS,
              step: CONTEXT_LIMIT_TOKENS_STEP,
              style: SliderStyle.InSet
            })
              .width('100%')
              .systemMaterial(createAppImmersiveMaterial())
              .selectedColor(this.themePrimary)
              .trackThickness(20)
              .showSteps(true)
              .stepSize(4)
              .stepColor('#B3B3B3')
              .onChange((value: number, mode: SliderChangeMode) => {
                this.draggingMaxContextTokens = value
                if (this.isSliderCommitted(mode)) {
                  this.draggingMaxContextTokens = -1
                  this.onMaxContextTokensChange(value)
                }
              })

          }
          .width('100%')

          Divider()
            .strokeWidth(0.5)
            .color(getAppUiState().themePrimaryLight)

          Column({ space: 4 }) {
            Row() {
              Text(pickLocalizedText('触发阈值', 'Trigger threshold'))
                .font(getSettingsTypography().fieldLabel)
                .fontColor($r('app.color.text_secondary'))
                .layoutWeight(1)

              Text(`${this.getDisplayThresholdPercent()}%`)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_caption'))
            }
            .width('100%')

            Slider({
              value: this.getDisplayThresholdPercent(),
              min: MIN_COMPACT_THRESHOLD_PERCENT,
              max: MAX_COMPACT_THRESHOLD_PERCENT,
              step: COMPACT_THRESHOLD_PERCENT_STEP,
              style: SliderStyle.InSet
            })
              .width('100%')
              .systemMaterial(createAppImmersiveMaterial())
              .selectedColor(this.themePrimary)
              .trackThickness(20)
              .showSteps(true)
              .stepSize(4)
              .stepColor('#B3B3B3')
              .onChange((value: number, mode: SliderChangeMode) => {
                this.draggingThresholdPercent = value
                if (this.isSliderCommitted(mode)) {
                  this.draggingThresholdPercent = -1
                  this.onThresholdChange(value)
                }
              })
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding(16)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .backgroundColor(Color.Transparent)
    }
  }
}

@ObservedV2
class SkillTreeGroup {
  @Trace groupName: string = ''
  @Trace skills: SkillConfig[] = []

  constructor(groupName: string, skills: SkillConfig[]) {
    this.groupName = groupName
    this.skills = skills
  }
}

@ComponentV2
struct SkillServiceCardItem {
  @Param skillEnabled: boolean = false
  @Param totalSkillCount: number = 0
  @Param enabledSkillCount: number = 0
  @Param skills: SkillConfig[] = []
  @Event onToggle: (enabled: boolean) => void = (_enabled: boolean) => {}
  @Event onImportSkill: (folder: boolean) => void = () => {}
  @Event onPreviewSkill: (skill: SkillConfig) => void = () => {}
  @Event onCreateSkill: () => void = () => {}
  @Event onToggleSkillEnabled: (skillId: string, enabled: boolean) => void =
    (_skillId: string, _enabled: boolean) => {}
  @Event onToggleSkillGroupEnabled: (groupName: string, enabled: boolean) => void =
    (_groupName: string, _enabled: boolean) => {}
  @Event onEditSkill: (skill: SkillConfig) => void = (_skill: SkillConfig) => {}
  @Event onDeleteSkill: (skillId: string) => void = (_skillId: string) => {}
  @Local isSkillsExpanded: boolean = false
  @Local showImportMenu: boolean = false
  @Local skillGroups: SkillTreeGroup[] = []
  @Local standaloneSkills: SkillConfig[] = []
  @Local builtinSkills: SkillConfig[] = []
  private groupCache: Map<string, SkillTreeGroup> = new Map()

  aboutToAppear(): void {
    this.syncSkillSections()
  }

  @Monitor('skills')
  private onSkillsChanged(): void {
    this.syncSkillSections()
  }

  private syncSkillSections(): void {
    const groupedMap = new Map<string, SkillConfig[]>()
    const groupOrder: string[] = []
    const standalone: SkillConfig[] = []
    const builtins: SkillConfig[] = []

    for (let i = 0; i < this.skills.length; i++) {
      const skill = this.skills[i]
      if (isBuiltinSkillId(skill.id)) {
        builtins.push(skill)
        continue
      }
      const groupName = skill.groupName.trim()
      if (groupName !== '') {
        let bucket = groupedMap.get(groupName)
        if (bucket === undefined) {
          bucket = []
          groupedMap.set(groupName, bucket)
          groupOrder.push(groupName)
        }
        bucket.push(skill)
      } else {
        standalone.push(skill)
      }
    }

    const nextGroups: SkillTreeGroup[] = []
    const activeGroupNames = new Set<string>(groupOrder)
    for (let i = 0; i < groupOrder.length; i++) {
      const name = groupOrder[i]
      const members = groupedMap.get(name) ?? []
      let group = this.groupCache.get(name)
      if (group === undefined) {
        group = new SkillTreeGroup(name, members)
        this.groupCache.set(name, group)
      } else {
        group.skills = members
      }
      nextGroups.push(group)
    }
    this.groupCache.forEach((_value: SkillTreeGroup, key: string): void => {
      if (!activeGroupNames.has(key)) {
        this.groupCache.delete(key)
      }
    })

    this.skillGroups = nextGroups
    this.standaloneSkills = standalone
    this.builtinSkills = builtins
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private getStatusText(): string {
    if (!this.skillEnabled) {
      return pickLocalizedText('未启用', 'Disabled')
    }
    return formatLocalizedCount(this.enabledSkillCount, '个启用 Skill', 'enabled Skill', 'enabled Skills')
  }

  @Builder
  private SkillImportMenu() {
    Menu() {
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.doc_text')),
        content: pickLocalizedText('选择文件', 'Choose file')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => {
          this.showImportMenu = false
          this.onImportSkill(false)
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.folder')),
        content: pickLocalizedText('选择文件夹', 'Choose folder')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => {
          this.showImportMenu = false
          this.onImportSkill(true)
        })
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  build() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: 12 }) {
        Row({ space: 12 }) {
          ChatFloatingImmersiveButton({
            barWidth: 44,
            barHeight: 44,
            iconResource: $r('sys.symbol.more'),
            iconSize: 20,
            iconColor: [this.themePrimary],
            responsePadding: 0,
            enableMaterialInteraction: true,
            enableShadow: true,
            onButtonClick: (): void => {
              this.isSkillsExpanded = !this.isSkillsExpanded
            }
          })

          Column({ space: 6 }) {
            Text('Skill')
              .font(getSettingsTypography().sectionTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .width('100%')

            Text(this.totalSkillCount > 0
              ? this.getStatusText()
              : getLocalizedBuiltinToolDescription(USE_SKILL_TOOL_ID))
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.skillEnabled })
            .selectedColor(this.themePrimary)
            .systemMaterial(createAppImmersiveMaterial())
            .switchPointColor(Color.White)
            .onChange((value: boolean) => {
              this.onToggle(value)
            })
        }
        .width('100%')

        Row({ space: 10 }) {
          SettingsActionButton({
            label: pickLocalizedText('新增 Skill', 'Add Skill'),
            leadingSymbol: $r('sys.symbol.plus'),
            compact: true,
            buttonHeight: 32,
            tint: withColorAlpha(this.themePrimary, '30'),
            onActivate: (): void => this.onCreateSkill()
          })

          SettingsActionButton({
            label: pickLocalizedText('导入', 'Import'),
            compact: true,
            buttonHeight: 32,
            onActivate: (): void => { this.showImportMenu = true }
          })
          .bindMenu(
            this.showImportMenu,
            this.SkillImportMenu(),
            getAppMenuOptions({ onDisappear: (): void => { this.showImportMenu = false } })
          )

          Blank()

          Button({ type: ButtonType.Normal }) {
            Row({ space: 4 }) {
              ToolServiceActionLabel({
                label: this.isSkillsExpanded ? $r('app.string.common_collapse') : $r('app.string.common_expand'),
                expanded: this.isSkillsExpanded
              })
            }
          }
          .height(32)
          .padding(0)
          .backgroundColor(Color.Transparent)
          .onClick((): void => { this.isSkillsExpanded = !this.isSkillsExpanded })
        }
        .width('100%')

        if (this.isSkillsExpanded) {
          if (this.skills.length === 0) {
            Row({ space: 10 }) {
              Column() {
                SymbolGlyph($r('sys.symbol.doc_text_badge_magnifyingglass'))
                  .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                  .fontSize(16)
                  .fontColor([this.themePrimary])
              }
              .width(32)
              .height(32)
              .borderRadius(12)
              .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '24' : '12'))
              .justifyContent(FlexAlign.Center)

              Text(pickLocalizedText('还没有 Skill，点击新增创建。', 'No Skill yet. Tap Add to create one.'))
                .font(getSettingsTypography().subtitle)
                .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                .fontColor($r('app.color.text_caption'))
                .layoutWeight(1)
            }
            .width('100%')
            .padding(12)
            .borderRadius(16)
            .backgroundColor(getAppUiState().themeBackground)
            .transition(TransitionEffect.asymmetric(
              TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -8 }))
                .animation({ duration: 180, curve: Curve.EaseOut }),
              TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -6 }))
                .animation({ duration: 120, curve: Curve.EaseIn })
            ))
          } else {
            Column() {
              ForEach(this.skillGroups, (group: SkillTreeGroup) => {
                Column() {
                  if (this.skillGroups.length > 0 && this.skillGroups[0].groupName !== group.groupName) {
                    Divider()
                      .strokeWidth(0.5)
                      .color(this.isDarkMode ? '#1AFFFFFF' : '#10000000')
                      .margin({ left: 58 })
                  }
                  SkillTreeGroupCardItem({
                    group: group,
                    onToggleGroupEnabled: (enabled: boolean): void => {
                      this.onToggleSkillGroupEnabled(group.groupName, enabled)
                    },
                    onPreviewSkill: (skill: SkillConfig): void => this.onPreviewSkill(skill),
                    onToggleSkillEnabled: (skillId: string, enabled: boolean): void => {
                      this.onToggleSkillEnabled(skillId, enabled)
                    },
                    onEditSkill: (skill: SkillConfig): void => this.onEditSkill(skill),
                    onDeleteSkill: (skillId: string): void => this.onDeleteSkill(skillId)
                  })
                }
                .width('100%')
              }, (group: SkillTreeGroup) => group.groupName)

              ForEach(this.standaloneSkills, (skill: SkillConfig) => {
                Column() {
                  if (this.skillGroups.length > 0 ||
                    (this.standaloneSkills.length > 0 && this.standaloneSkills[0].id !== skill.id)) {
                    Divider()
                      .strokeWidth(0.5)
                      .color(this.isDarkMode ? '#1AFFFFFF' : '#10000000')
                      .margin({ left: 58 })
                  }
                  SkillListCardItem({
                    skill: skill,
                    onPreview: (): void => this.onPreviewSkill(skill),
                    onToggleEnabled: (enabled: boolean) => {
                      this.onToggleSkillEnabled(skill.id, enabled)
                    },
                    onEdit: () => {
                      this.onEditSkill(skill)
                    },
                    onDelete: () => {
                      this.onDeleteSkill(skill.id)
                    }
                  })
                }
                .width('100%')
              }, (skill: SkillConfig) => skill.id)

              if (this.builtinSkills.length > 0) {
                Text(pickLocalizedText('内置 Skill', 'Built-in Skills'))
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                  .padding({
                    left: 12,
                    right: 12,
                    top: (this.skillGroups.length > 0 || this.standaloneSkills.length > 0) ? 16 : 10,
                    bottom: 4
                  })

                ForEach(this.builtinSkills, (skill: SkillConfig) => {
                  Column() {
                    if (this.builtinSkills.length > 0 && this.builtinSkills[0].id !== skill.id) {
                      Divider()
                        .strokeWidth(0.5)
                        .color(this.isDarkMode ? '#1AFFFFFF' : '#10000000')
                        .margin({ left: 58 })
                    }
                    SkillListCardItem({
                      skill: skill,
                      onPreview: (): void => this.onPreviewSkill(skill),
                      onToggleEnabled: (enabled: boolean) => {
                        this.onToggleSkillEnabled(skill.id, enabled)
                      },
                      onEdit: () => {
                        this.onEditSkill(skill)
                      },
                      onDelete: () => {
                        this.onDeleteSkill(skill.id)
                      }
                    })
                  }
                  .width('100%')
                }, (skill: SkillConfig) => skill.id)
              }
            }
            .width('100%')
            .padding({ bottom: 4 })
            .borderRadius(16)
            .backgroundColor(this.isDarkMode ? '#0DFFFFFF' : '#73FFFFFF')
            .border({ width: 0.5, color: this.isDarkMode ? '#1AFFFFFF' : '#0F000000' })
            .transition(TransitionEffect.asymmetric(
              TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -8 }))
                .animation({ duration: 180, curve: Curve.EaseOut }),
              TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -6 }))
                .animation({ duration: 120, curve: Curve.EaseIn })
            ))
          }
        }
      }
      .width('100%')
      .padding(16)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .backgroundColor(Color.Transparent)
      .animation({ duration: 220, curve: Curve.EaseInOut })
    }
  }
}

@ComponentV2
struct SkillTreeGroupCardItem {
  @Require @Param group: SkillTreeGroup
  @Event onToggleGroupEnabled: (enabled: boolean) => void = (_enabled: boolean) => {}
  @Event onPreviewSkill: (skill: SkillConfig) => void = () => {}
  @Event onToggleSkillEnabled: (skillId: string, enabled: boolean) => void =
    (_skillId: string, _enabled: boolean) => {}
  @Event onEditSkill: (skill: SkillConfig) => void = (_skill: SkillConfig) => {}
  @Event onDeleteSkill: (skillId: string) => void = (_skillId: string) => {}
  @Local expanded: boolean = false

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get enabledCount(): number {
    let count = 0
    for (let i = 0; i < this.group.skills.length; i++) {
      if (this.group.skills[i].enabled && !this.group.skills[i].manualOnly) {
        count += 1
      }
    }
    return count
  }

  private get isGroupEnabled(): boolean {
    return this.enabledCount > 0
  }

  private get displayName(): string {
    const parts = this.group.groupName.split('/').filter((part: string): boolean => part.trim() !== '')
    return parts.length > 0 ? parts[parts.length - 1] : this.group.groupName
  }

  private get ownerLabel(): string {
    const parts = this.group.groupName.split('/').filter((part: string): boolean => part.trim() !== '')
    return parts.length > 1 ? parts.slice(0, parts.length - 1).join('/') : ''
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.folder'))
            .renderingStrategy(SymbolRenderingStrategy.SINGLE)
            .fontSize(17)
            .fontColor([this.themePrimary])
        }
        .width(34)
        .height(34)
        .borderRadius(11)
        .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
        .flexShrink(0)

        Column({ space: 2 }) {
          Text(this.displayName)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(getAppUiState().themeTextPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          Text(this.ownerLabel !== ''
            ? pickLocalizedText(`${this.ownerLabel} · ${this.enabledCount}/${this.group.skills.length} 已启用`,
              `${this.ownerLabel} · ${this.enabledCount}/${this.group.skills.length} on`)
            : pickLocalizedText(`Skill Tree · ${this.enabledCount}/${this.group.skills.length} 已启用`,
              `Skill Tree · ${this.enabledCount}/${this.group.skills.length} on`))
            .fontSize(12)
            .fontColor($r('app.color.text_caption'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        SymbolGlyph($r('sys.symbol.chevron_down'))
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
          .fontSize(13)
          .fontColor([$r('app.color.text_secondary')])
          .rotate({ angle: this.expanded ? 180 : 0 })
          .animation({ duration: 180, curve: Curve.EaseOut })

        Toggle({ type: ToggleType.Switch, isOn: this.isGroupEnabled })
          .selectedColor(this.themePrimary)
          .systemMaterial(createAppImmersiveMaterial())
          .switchPointColor(Color.White)
          .onChange((value: boolean) => {
            if (value === this.isGroupEnabled) {
              return
            }
            this.onToggleGroupEnabled(value)
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 12, bottom: 12 })
      .alignItems(VerticalAlign.Center)
      .onClick((): void => {
        this.expanded = !this.expanded
      })

      if (this.expanded) {
        Column() {
          ForEach(this.group.skills, (skill: SkillConfig) => {
            Column() {
              if (this.group.skills.length > 0 && this.group.skills[0].id !== skill.id) {
                Divider()
                  .strokeWidth(0.5)
                  .color(this.isDarkMode ? '#1AFFFFFF' : '#10000000')
              }
              SkillListCardItem({
                skill: skill,
                nested: true,
                onPreview: (): void => this.onPreviewSkill(skill),
                onToggleEnabled: (enabled: boolean): void => {
                  this.onToggleSkillEnabled(skill.id, enabled)
                },
                onEdit: (): void => this.onEditSkill(skill),
                onDelete: (): void => this.onDeleteSkill(skill.id)
              })
            }
            .width('100%')
          }, (skill: SkillConfig) => skill.id)
        }
        .width('100%')
        .padding({ left: 28 })
        .border({
          width: { left: 1.5 },
          color: { left: withColorAlpha(this.themePrimary, this.isDarkMode ? '40' : '2E') }
        })
        .margin({ left: 28, bottom: 6 })
        .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseOut }))
      }
    }
    .width('100%')
  }
}

@ComponentV2
struct SkillListCardItem {
  @Param skill: SkillConfig = new SkillConfig()
  @Param nested: boolean = false
  @Event onToggleEnabled: (enabled: boolean) => void = (_enabled: boolean) => {}
  @Event onPreview: () => void = () => {}
  @Event onEdit: () => void = () => {}
  @Event onDelete: () => void = () => {}
  @Local showMenu: boolean = false

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get isBuiltin(): boolean {
    return isBuiltinSkillId(this.skill.id)
  }

  private getDescription(): string {
    const description = this.skill.description.trim()
    if (description !== '') {
      return description
    }
    return pickLocalizedText('无描述', 'No description')
  }

  @Builder
  private SkillActionMenu() {
    Menu() {
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.doc_text_badge_magnifyingglass')),
        content: pickLocalizedText('预览', 'Preview')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => {
          this.showMenu = false
          this.onPreview()
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.square_and_pencil')),
        content: pickLocalizedText('编辑', 'Edit')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => {
          this.showMenu = false
          this.onEdit()
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.trash'), $r('app.color.status_error')),
        content: pickLocalizedText('删除', 'Delete')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .contentFontColor($r('app.color.status_error'))
        .onClick((): void => {
          this.showMenu = false
          this.onDelete()
        })
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        if (!this.nested) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.doc_text_badge_magnifyingglass'))
              .renderingStrategy(SymbolRenderingStrategy.SINGLE)
              .fontSize(16)
              .fontColor([this.themePrimary])
          }
          .width(34)
          .height(34)
          .borderRadius(11)
          .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
          .flexShrink(0)
        }

        Column({ space: 2 }) {
          Row({ space: 6 }) {
            Text(this.skill.name)
              .fontSize(this.nested ? 14 : 15)
              .fontWeight(FontWeight.Medium)
              .fontColor(getAppUiState().themeTextPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)

            if (this.isBuiltin) {
              Text(pickLocalizedText('内置', 'Built-in'))
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.themePrimary)
                .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                .borderRadius(6)
                .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
                .flexShrink(0)
            } else if (this.skill.manualOnly) {
              Text(pickLocalizedText('仅手动', 'Manual'))
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_secondary'))
                .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                .borderRadius(6)
                .backgroundColor(this.isDarkMode ? '#1AFFFFFF' : '#0D000000')
                .flexShrink(0)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text(this.getDescription())
            .fontSize(12)
            .lineHeight(17)
            .fontColor($r('app.color.text_caption'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.isBuiltin) {
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .renderingStrategy(SymbolRenderingStrategy.SINGLE)
            .fontSize(13)
            .fontColor([$r('app.color.text_tertiary')])
        } else {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('sys.media.ohos_ic_public_more'))
              .width(18)
              .height(18)
              .fillColor($r('app.color.text_secondary'))
          }
          .width(30)
          .height(30)
          .padding(0)
          .backgroundColor(Color.Transparent)
          .accessibilityText(pickLocalizedText('更多操作', 'More actions'))
          .onClick((): void => {
            this.showMenu = true
          })
          .bindMenu(
            this.showMenu,
            this.SkillActionMenu(),
            getAppMenuOptions({ onDisappear: (): void => { this.showMenu = false } })
          )

          Toggle({ type: ToggleType.Switch, isOn: this.skill.enabled && !this.skill.manualOnly })
            .enabled(!this.skill.manualOnly)
            .selectedColor(this.themePrimary)
            .systemMaterial(createAppImmersiveMaterial())
            .switchPointColor(Color.White)
            .onChange((value: boolean) => {
              if (value === (this.skill.enabled && !this.skill.manualOnly)) {
                return
              }
              this.onToggleEnabled(value)
            })
        }
      }
      .width('100%')
      .padding({ left: this.nested ? 0 : 12, right: 12, top: this.nested ? 10 : 12, bottom: this.nested ? 10 : 12 })
      .alignItems(VerticalAlign.Center)
      .onClick((): void => this.onPreview())
    }
    .width('100%')
  }
}

@ComponentV2
struct BuiltinToolCardItem {
  @Param embedded: boolean = false
  @Param tool: ToolConfig = new ToolConfig()
  @Param selected: boolean = false
  @Param configurable: boolean = false
  @Event onToggle: (enabled: boolean) => void = (_enabled: boolean): void => {}
  @Event onConfigure: () => void = (): void => {}

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get backgroundHex(): string {
    return getAppUiState().themeBackground
  }

  private needsApproval(): boolean {
    return this.tool.permissionLevel === 'write'
  }

  private getPermissionText(): string {
    return this.needsApproval() ? pickLocalizedText('需确认', 'Approval') : pickLocalizedText('只读', 'Read only')
  }

  private getPermissionTextColor(): ResourceColor {
    return this.needsApproval() ? '#D9485F' : $r('app.color.text_caption')
  }

  private getPermissionBackgroundColor(): string {
    if (this.needsApproval()) {
      return this.isDarkMode ? '#4B1D24' : '#FDECEF'
    }
    return this.backgroundHex
  }

  private getToolSymbolResource(toolId: string): Resource {
    return resolveToolSymbolResource(toolId)
  }

  @Builder
  private ToolIcon(toolId: string, size: number) {
    if (toolId === 'docx_toolkit') {
      Image($r('app.media.doc_docx'))
        .width(size)
        .height(size)
        .fillColor(this.themePrimary)
    } else if (toolId === 'xlsx_toolkit') {
      Image($r('app.media.doc_xlsx'))
        .width(size)
        .height(size)
        .fillColor(this.themePrimary)
    } else if (toolId === 'ditto_create_reminder') {
      DittoAvatar({
        avatarSize: size,
        mood: DittoMood.AWAKE,
        circle: true,
        animateOnAppear: false,
        blink: false
      })
    } else {
      SymbolGlyph(this.getToolSymbolResource(toolId))
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        .fontSize(size)
        .fontColor([this.themePrimary])
    }
  }

  build() {
    ImmersiveListSurface({ isImmersive: !this.embedded, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: 12 }) {
        Row({ space: 12 }) {
          ChatFloatingImmersiveButton({
            barWidth: 44,
            barHeight: 44,
            iconResource: this.getToolSymbolResource(this.tool.id),
            iconSize: 20,
            iconColor: [this.themePrimary],
            responsePadding: 0
          }) {
            Stack({ alignContent: Alignment.Center }) {
              this.ToolIcon(this.tool.id, 20)
            }
            .width(44)
            .height(44)
          }

          Column({ space: 6 }) {
            Text(getLocalizedBuiltinToolName(this.tool.id, this.tool.name))
              .font(getSettingsTypography().itemTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .width('100%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Text(getLocalizedBuiltinToolDescription(this.tool.id, this.tool.description))
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .width('100%')
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.selected })
            .selectedColor(this.themePrimary)
            .systemMaterial(createAppImmersiveMaterial())
            .switchPointColor(Color.White)
            .onChange((value: boolean) => {
              this.onToggle(value)
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 8 }) {
          Text(this.getPermissionText())
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.getPermissionTextColor())
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .borderRadius(999)
            .backgroundColor(this.getPermissionBackgroundColor())
            .border({ width: this.needsApproval() ? 0 : 1, color: this.themePrimary })

          Blank()

          if (this.configurable) {
            Row({ space: 4 }) {
              ToolServiceActionLabel({ label: pickLocalizedText('配置', 'Configure'), expanded: undefined })
            }
              .onClick(() => {
                this.onConfigure()
              })
          }
        }
        .width('100%')

      }
      .width('100%')
      .padding(16)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .backgroundColor(Color.Transparent)
    }
  }
}

@ComponentV2
struct McpServerCardItem {
  @Param serverName: string = ''
  @Param serverBaseUrl: string = ''
  @Param serverEnabled: boolean = false
  @Param tools: ToolConfig[] = []
  @Param authLabel: string = 'None'
  @Param customHeaderCount: number = 0
  @Event onToggleEnabled: (enabled: boolean) => void = (_enabled: boolean) => {}
  @Event onRefresh: () => void = () => {}
  @Event onEdit: () => void = () => {}
  @Event onDelete: () => void = () => {}
  @Local isToolsExpanded: boolean = false

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get backgroundHex(): string {
    return getAppUiState().themeBackground
  }

  private get dividerHex(): string {
    return getAppUiState().themeDivider
  }

  private getWriteToolCount(): number {
    let count = 0
    for (let i = 0; i < this.tools.length; i++) {
      if (this.tools[i].permissionLevel === 'write') {
        count += 1
      }
    }
    return count
  }

  private getToolPreviewText(): string {
    if (this.tools.length === 0) {
      return pickLocalizedText('暂未发现工具。', 'No tools discovered yet.')
    }
    const names: string[] = []
    const maxVisible = Math.min(this.tools.length, 5)
    for (let i = 0; i < maxVisible; i++) {
      names.push(this.tools[i].name)
    }
    const suffix = this.tools.length > maxVisible
      ? pickLocalizedText(` 等 ${this.tools.length} 个`, ` and ${this.tools.length} total`)
      : ''
    return `${names.join(' · ')}${suffix}`
  }

  private getToolToggleText(): string {
    return this.isToolsExpanded ? pickLocalizedText('收起工具', 'Collapse') : pickLocalizedText('展开工具', 'Expand')
  }

  private getToolCountText(): string {
    return this.tools.length > 0
      ? formatLocalizedCount(this.tools.length, '个工具', 'tool', 'tools')
      : pickLocalizedText('尚未发现工具', 'No tools discovered')
  }

  private getCustomHeaderCountText(): string {
    return formatLocalizedCount(this.customHeaderCount, '个请求头', 'header', 'headers')
  }

  private getWriteToolCountText(): string {
    return formatLocalizedCount(this.getWriteToolCount(), '个需确认', 'tool needs approval', 'tools need approval')
  }

  build() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: 14 }) {
        Row({ space: 12 }) {
          ChatFloatingImmersiveButton({
            barWidth: 46,
            barHeight: 46,
            iconResource: $r('sys.symbol.cloud'),
            iconSize: 22,
            iconColor: [this.themePrimary],
            responsePadding: 0,
            onButtonClick: (): void => {
              this.onEdit()
            }
          }) {
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.cloud'))
                .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                .fontSize(22)
                .fontColor([this.themePrimary])
            }
            .width(46)
            .height(46)
          }

          Column({ space: 6 }) {
            Text(this.serverName)
              .font(getSettingsTypography().itemTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .width('100%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Text(this.serverBaseUrl)
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.serverEnabled })
            .selectedColor(this.themePrimary)
            .systemMaterial(createAppImmersiveMaterial())
            .switchPointColor(Color.White)
            .onChange((value: boolean) => {
              this.onToggleEnabled(value)
            })
        }
        .width('100%')

        Row({ space: 8 }) {
          Text(this.getToolCountText())
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .borderRadius(999)
            .backgroundColor(getAppUiState().themeBackground)

          if (this.authLabel !== 'None') {
            Text(this.authLabel)
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_caption'))
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(999)
              .backgroundColor(this.backgroundHex)
              .border({ width: 1, color: this.themePrimary })
          }

          if (this.customHeaderCount > 0) {
            Text(this.getCustomHeaderCountText())
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(999)
              .backgroundColor(getAppUiState().themeBackground)
          }

          if (this.getWriteToolCount() > 0) {
            Text(this.getWriteToolCountText())
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor('#D9485F')
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(999)
              .backgroundColor(this.isDarkMode ? '#4B1D24' : '#FDECEF')
          }
        }
        .width('100%')

        Column({ space: 10 }) {
          Row() {
            Text(this.tools.length > 0 ? this.getToolPreviewText() : pickLocalizedText('暂未发现工具', 'No tools discovered'))
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .layoutWeight(1)
              .maxLines(this.isToolsExpanded ? 10 : 3)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            if (this.tools.length > 0) {
              Row({ space: 4 }) {
                Text(this.getToolToggleText())
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.themePrimary)

                SymbolGlyph($r('sys.symbol.chevron_down'))
                  .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                  .fontSize(12)
                  .fontColor([this.themePrimary])
                  .rotate({ angle: this.isToolsExpanded ? 180 : 0 })
                  .animation({ duration: 180, curve: Curve.EaseOut })
              }
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(999)
              .backgroundColor(this.backgroundHex)
              .border({ width: 1, color: this.themePrimary })
              .onClick(() => {
                this.isToolsExpanded = !this.isToolsExpanded
              })
            }
          }
          .width('100%')

          if (this.isToolsExpanded && this.tools.length > 0) {
            Column({ space: 8 }) {
              ForEach(this.tools, (tool: ToolConfig) => {
                Row({ space: 8 }) {
                  Column({ space: 3 }) {
                    Text(tool.name)
                      .font(getSettingsTypography().itemTitle)
                      .fontColor(getAppUiState().themeTextPrimary)

                    if (tool.description.trim().length > 0) {
                      Text(tool.description)
                        .font(getSettingsTypography().subtitle)
                        .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                        .fontColor($r('app.color.text_caption'))
                        .maxLines(2)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)

                  if (tool.permissionLevel === 'write') {
                    Text(pickLocalizedText('需确认', 'Approval'))
                      .fontSize(10)
                      .fontWeight(FontWeight.Medium)
                      .fontColor('#D9485F')
                      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                      .borderRadius(999)
                      .backgroundColor(this.isDarkMode ? '#4B1D24' : '#FDECEF')
                  }
                }
                .width('100%')
                .padding(12)
                .borderRadius(14)
                .backgroundColor(this.isDarkMode ? '#23262D' : Color.White)
                .border({ width: 1, color: this.isDarkMode ? '#2E323A' : '#EEF2F6' })
              }, (tool: ToolConfig) => tool.id)
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding(14)
        .borderRadius(18)
        .backgroundColor(this.backgroundHex)
        .border({ width: 1, color: this.dividerHex })

        Row({ space: 8 }) {
          Button(pickLocalizedText('刷新', 'Refresh'))
            .height(32)
            .fontSize(12)
            .type(ButtonType.Capsule)
            .stateEffect(false)
            .backgroundColor(this.backgroundHex)
            .border({ width: 1, color: this.themePrimary })
            .fontColor(this.themePrimary)
            .onClick(() => {
              this.onRefresh()
            })

          Button(pickLocalizedText('编辑', 'Edit'))
            .height(32)
            .fontSize(12)
            .type(ButtonType.Capsule)
            .stateEffect(false)
            .backgroundColor(this.backgroundHex)
            .border({ width: 1, color: this.dividerHex })
            .fontColor($r('app.color.text_primary'))
            .onClick(() => {
              this.onEdit()
            })

          Blank()

          Button($r('app.string.delete'))
            .height(32)
            .fontSize(12)
            .type(ButtonType.Capsule)
            .stateEffect(false)
            .backgroundColor(this.backgroundHex)
            .border({ width: 1, color: this.isDarkMode ? '#6A3139' : '#F2CBD2' })
            .fontColor('#D9485F')
            .onClick(() => {
              this.onDelete()
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .backgroundColor(Color.Transparent)
    }
  }
}
