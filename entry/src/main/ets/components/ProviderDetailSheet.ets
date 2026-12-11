import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { getSettingsTypography, SettingsFont, SETTINGS_HEADING_CONTENT_GAP, SETTINGS_SUBTITLE_LINE_HEIGHT } from './settings/SettingsTypography'
import { ImmersiveFieldSurface } from './ImmersiveFieldSurface'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from './ImmersiveListSurface'
import {
  ModelFilterSearchField,
  MODEL_FILTER_SEARCH_HEIGHT,
  MODEL_FILTER_SEARCH_RADIUS,
  MODEL_FILTER_SEARCH_HORIZONTAL_INSET
} from './ModelFilterSearchField'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'
import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import { DrawnFloatingTabBar } from './DrawnFloatingTabBar'
import { ImmersiveButtonSurface } from './ImmersiveButtonSurface'
import { curves, KeyboardAvoidMode, SymbolGlyphModifier } from '@kit.ArkUI'
import {
  HdsNavigation,
  HdsNavigationMenuItemOptions,
  HdsNavigationTitleBarOptions,
  HdsNavigationTitleMode,
  HdsTabs
} from '@kit.UIDesignKit'
import { getHdsSystemMaterialEffect, HdsTabsBlurModifier, DrawnTabsContentModifier } from '../utils/HdsMaterialSupport'
import { getStaticSheetMaterial, shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'
import {
  ModelProvider,
  ModelInfo,
  ModelInfoExtendedJson,
  ProviderType,
  ProviderIconType,
  ProviderCategory,
  ApiStyle,
  OpenAITransport
} from '../models/ChatModels'
import { ModelEditSheet } from '../components/ModelEditSheet'
import { ModelPickerSheetHost } from '../components/ModelPickerSheetHost'
import { ProviderViewModel } from '../viewmodels/ProviderViewModel'
import { buildIconResourcePath, getModelIconPath, isNetworkIconPath, isSandboxIconPath } from '../utils/ProviderIconUtils'
import { showToast } from '../utils/ToastUtil'
import {
  getProviderBalanceService,
  ProviderBalanceConfig,
  createDefaultBalanceConfig,
  containsBalanceApiKeyTemplate
} from '../services/ProviderBalanceService'
import { ProviderIcon } from './ProviderIcon'
import { generateDefaultTextIcon } from '../utils/IconGeneratorUtils'
import { applyPresetIconDefaults } from '../config/PresetProviders'
import { ProviderIconEditSheet, ProviderIconEditConfig } from './ProviderIconEditSheet'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { ModelCapabilityMatcher } from '../services/ModelCapabilityMatcher'
import { buildModelIconRenderData, ModelIconRenderData } from '../utils/ModelIconRenderUtils'
import {
  ApiStyleOption,
  OpenAITransportOption,
  ProviderModelGroup,
  getDefaultApiStyleOptions,
  getDefaultOpenAITransportOptions,
  buildProviderModelGroups,
  filterProviderModelsByKeyword
} from '../config/ProviderDetailShared'
import {
  setAllModelsEnabled as applyAllModelsEnabled,
  setGroupModelsEnabled as applyGroupModelsEnabled,
  isAllModelsEnabled as areAllModelsEnabled,
  isGroupAllEnabled as areGroupAllEnabled,
  removeModelById,
  buildSelectedModelsWithPreservedConfig
} from '../config/ProviderModelActions'
import { getAppUiState } from '../state/AppUiState'
import { applyModelDraft } from '../utils/ModelDraftUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import {
  buildCustomHeadersJson,
  isSensitiveCustomHeaderName,
  parseCustomHeaderEntries,
  validateCustomHeaderEntries
} from '../utils/CustomHeaderUtils'
import {
  buildHdsTopNavigationTitleBarOptionsForPage,
  getHdsTopNavigationContentTopPadding,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'
import { ImmersiveSheetHeader } from './ImmersiveSheetHeader'

@Extend(TextInput)
function providerTitleFont(font: SettingsFont) {
  .fontSize(font.size)
  .fontWeight(font.weight)
  .fontFamily(font.family ?? 'HarmonyOS Sans')
  .fontColor(getAppUiState().themeTextPrimary)
}

@ObservedV2
class ProviderHeaderEntry {
  @Trace id: string = ''
  @Trace name: string = ''
  @Trace value: string = ''

  constructor(id: string = '', name: string = '', value: string = '') {
    this.id = id
    this.name = name
    this.value = value
  }
}

export enum ProviderDetailPresentationMode {
  SHEET = 'sheet',
  PAGE = 'page',
  DETAIL_PANE = 'detailPane'
}

const PROVIDER_DETAIL_FLOATING_TAB_BAR_HEIGHT = 60
const PROVIDER_DETAIL_FLOATING_TAB_BAR_WIDTH = 280
const PROVIDER_DETAIL_FLOATING_TAB_BAR_SIDE_MARGIN = 20
const PROVIDER_DETAIL_FLOATING_TAB_BAR_BOTTOM_MARGIN = 12
const PROVIDER_DETAIL_FLOATING_TAB_BAR_SAFE_BOTTOM_MARGIN = 24
const PROVIDER_DETAIL_FLOATING_TAB_CONTENT_SPACING = 12

enum ProviderModelRenderRowType {
  GROUP_HEADER = 0,
  MODEL = 1
}

interface ProviderModelRenderRow {
  type: ProviderModelRenderRowType
  key: string
  groupIndex: number
  groupName: string
  groupCount: number
  model: ModelInfo | null
  showDivider: boolean
}

let providerDetailInternalBackHandler: (() => boolean) | null = null

@ComponentV2
export struct ProviderDetailPanel {
  @Param providerId: string = ''
  @Param isCreateMode: boolean = false
  @Param closeOnSave: boolean = true
  @Param closeOnModelsSelected: boolean = false
  @Param presentationMode: ProviderDetailPresentationMode = ProviderDetailPresentationMode.SHEET
  @Event onClose: () => void = () => {}
  @Event onProviderChanged: (providerId: string, isCreateMode: boolean) => void = (_providerId: string, _isCreateMode: boolean) => {}
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }
  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }
  private get topAvoidHeight(): number {
    return getAppUiState().topAvoidHeight
  }
  private get bottomAvoidHeight(): number {
    return getAppUiState().bottomAvoidHeight
  }
  private get windowWidthVp(): number {
    return getAppUiState().windowWidthVp
  }
  private get windowHeightVp(): number {
    return getAppUiState().windowHeightVp
  }
  private get materialType(): number {
    return getAppUiState().materialType
  }
  private get materialLevel(): number {
    return getAppUiState().materialLevel
  }
  @Local provider: ModelProvider | null = null
  @Local providerNameText: string = ''
  @Local isLoading: boolean = true
  @Local isTesting: boolean = false
  @Local isFetchingModels: boolean = false
  @Local isSaving: boolean = false
  @Local showApiKey: boolean = false
  @Local searchKeywords: string = ''
  @Local modelGroups: ProviderModelGroup[] = []
  @Local modelRenderRows: ProviderModelRenderRow[] = []
  // 模型编辑相关状态
  @Local showEditSheet: boolean = false
  @Local editingModel: ModelInfo | null = null
  @Local isModelEditAdvancedExpanded: boolean = false
  // 模型选择器相关状态
  @Local fetchedModels: string[] = []
  private fetchedReasoningEfforts: Map<string, string[]> = new Map()
  // 统一的弹窗控制：'none' | 'edit' | 'picker' | 'icon'
  @Local activeSheet: string = 'none'
  @Local showSheet: boolean = false
  // 动效触发器
  @Local toggleAllEffectTrigger: number = 0
  // Tab 切换索引
  @Local currentTabIndex: number = 0
  // Tab 图标动效触发器
  @Local configTabEffectTrigger: number = 0
  @Local modelsTabEffectTrigger: number = 0
  // 图标编辑相关状态
  @Local showTextIconEditor: boolean = false
  @Local providerCustomHeaderEntries: ProviderHeaderEntry[] = []
  @Local showProviderCustomHeadersEditor: boolean = false
  // 余额查询配置编辑态
  @Local balanceConfig: ProviderBalanceConfig = createDefaultBalanceConfig()
  @Local balanceHeaderEntries: ProviderHeaderEntry[] = []
  // 手动添加模型相关状态
  @Local showAddModelInput: boolean = false
  @Local addModelIdText: string = ''

  private providerViewModel: ProviderViewModel = ServiceRegistry.provider()
  private pageConfigScroller: Scroller = new Scroller()
  private pageModelListScroller: ListScroller = new ListScroller()

  // API 风格选项（仅用于自定义服务商）
  private apiStyleOptions: ApiStyleOption[] = getDefaultApiStyleOptions()
  private openaiTransportOptions: OpenAITransportOption[] = getDefaultOpenAITransportOptions()
  private readonly reservedProviderHeaderNames: string[] = [
    'authorization',
    'content-type',
    'accept',
    'api-key',
    'x-api-key',
    'anthropic-version'
  ]

  aboutToAppear(): void {
    providerDetailInternalBackHandler = (): boolean => {
      return this.handleInternalBackPressed()
    }
    if (this.isStandalonePagePresentation()) {
      this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)
    }
    this.loadProviderData()
  }

  aboutToDisappear(): void {
    providerDetailInternalBackHandler = null
    if (this.isStandalonePagePresentation()) {
      this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.OFFSET)
    }
  }

  @Monitor('providerId', 'isCreateMode')
  onProviderInputChanged(): void {
    this.searchKeywords = ''
    this.modelGroups = []
    this.provider = null
    this.providerNameText = ''
    this.showEditSheet = false
    this.editingModel = null
    this.isModelEditAdvancedExpanded = false
    this.showSheet = false
    this.activeSheet = 'none'
    this.fetchedModels = []
    this.fetchedReasoningEfforts.clear()
    this.providerCustomHeaderEntries = []
    this.showProviderCustomHeadersEditor = false
    this.balanceHeaderEntries = []
    this.setShowAddModelInput(false)
    this.addModelIdText = ''
    this.loadProviderData()
  }

  async loadProviderData(): Promise<void> {
    this.isLoading = true

    if (this.isCreateMode) {
      // 新建模式：创建空白 Provider
      const providerId = `custom_${Date.now()}`
      const provider = new ModelProvider(
        providerId,
        '',
        ProviderType.CUSTOM,
        'message',
        $r('app.color.brand_custom'),
        '',
        ApiStyle.OPENAI
      )
      provider.isConnected = true
      provider.isPreset = false
      provider.openaiTransport = OpenAITransport.CHAT_COMPLETIONS
      // 生成默认文字图标
      const iconConfig = generateDefaultTextIcon('')
      provider.iconType = 'text' as ProviderIconType
      provider.textIcon = iconConfig.text
      provider.textIconBgColor = iconConfig.bgColor
      this.provider = provider
      this.providerNameText = provider.name
      this.providerCustomHeaderEntries = this.parseProviderHeaderEntries(provider.customHeadersJson)
      this.showProviderCustomHeadersEditor = this.providerCustomHeaderEntries.length > 0
      this.balanceConfig = this.parseBalanceConfig(provider.balanceConfigJson)
      this.balanceHeaderEntries = this.parseProviderHeaderEntries(this.balanceConfig.headersJson ?? '')
      this.isLoading = false
      return
    }

    // 编辑模式：从数据库加载
    await this.providerViewModel.loadAllProviders()
    const provider = this.providerViewModel.getProviderById(this.providerId)
    if (provider !== null) {
      this.provider = provider
      this.providerNameText = provider.name
      this.providerCustomHeaderEntries = this.parseProviderHeaderEntries(provider.customHeadersJson)
      this.showProviderCustomHeadersEditor = this.providerCustomHeaderEntries.length > 0
      this.balanceConfig = this.parseBalanceConfig(provider.balanceConfigJson)
      this.balanceHeaderEntries = this.parseProviderHeaderEntries(this.balanceConfig.headersJson ?? '')
      this.buildModelGroups()
    }
    this.isLoading = false
  }

  // 解析余额查询配置（失败返回默认空配置）
  private parseBalanceConfig(json: string): ProviderBalanceConfig {
    const parsed = getProviderBalanceService().parseConfig(json)
    return parsed !== null ? parsed : createDefaultBalanceConfig()
  }

  // 将余额配置编辑态写回 provider
  private syncBalanceConfigToProvider(): void {
    if (this.provider === null) {
      return
    }
    this.provider.balanceConfigJson = JSON.stringify(this.balanceConfig)
  }

  // 切换余额查询开关（重建对象以触发列表显隐刷新）
  private updateBalanceEnabled(enabled: boolean): void {
    const c = this.balanceConfig
    this.balanceConfig = {
      enabled: enabled,
      url: c.url,
      apiPath: c.apiPath,
      balanceJsonPath: c.balanceJsonPath,
      currency: c.currency,
      currencyJsonPath: c.currencyJsonPath,
      displayFormat: c.displayFormat ?? '',
      headersJson: c.headersJson ?? ''
    }
    this.syncBalanceConfigToProvider()
  }

  // 更新余额配置某个字段并写回 provider
  private updateBalanceField(field: string, value: string): void {
    if (field === 'url') {
      this.balanceConfig.url = value
    } else if (field === 'apiPath') {
      this.balanceConfig.apiPath = value
    } else if (field === 'balanceJsonPath') {
      this.balanceConfig.balanceJsonPath = value
    } else if (field === 'currency') {
      this.balanceConfig.currency = value
    } else if (field === 'currencyJsonPath') {
      this.balanceConfig.currencyJsonPath = value
    } else if (field === 'displayFormat') {
      this.balanceConfig.displayFormat = value
    }
    this.syncBalanceConfigToProvider()
  }

  private syncBalanceHeadersToConfig(): void {
    this.balanceConfig.headersJson = buildCustomHeadersJson(this.balanceHeaderEntries)
    this.syncBalanceConfigToProvider()
  }

  private validateBalanceHeaderEntries(): string {
    if (!this.balanceConfig.enabled || this.balanceHeaderEntries.length === 0) {
      return ''
    }
    return validateCustomHeaderEntries(this.balanceHeaderEntries, [], {
      emptyEntryMessage: pickLocalizedText(
        '余额查询请求头的名称和值都不能为空',
        'Balance query header name and value are both required'
      ),
      reservedHeaderMessage: (name: string): string => pickLocalizedText(
        `请求头 ${name} 无效`,
        `Header ${name} is not allowed`
      ),
      duplicateHeaderMessage: (name: string): string => pickLocalizedText(
        `余额查询请求头 ${name} 重复，请保留一项`,
        `Balance query header ${name} is duplicated; keep only one entry`
      )
    })
  }

  private addBalanceHeaderEntry(): void {
    this.balanceHeaderEntries = [...this.balanceHeaderEntries, this.createProviderHeaderEntry()]
    this.syncBalanceHeadersToConfig()
  }

  private removeBalanceHeaderEntry(entryId: string): void {
    const nextEntries: ProviderHeaderEntry[] = []
    for (let i = 0; i < this.balanceHeaderEntries.length; i++) {
      if (this.balanceHeaderEntries[i].id !== entryId) {
        nextEntries.push(this.balanceHeaderEntries[i])
      }
    }
    this.balanceHeaderEntries = nextEntries
    this.syncBalanceHeadersToConfig()
  }

  private updateBalanceHeaderEntryName(entryId: string, value: string): void {
    for (let i = 0; i < this.balanceHeaderEntries.length; i++) {
      if (this.balanceHeaderEntries[i].id === entryId) {
        this.balanceHeaderEntries[i].name = value
        break
      }
    }
    this.balanceHeaderEntries = [...this.balanceHeaderEntries]
    this.syncBalanceHeadersToConfig()
  }

  private updateBalanceHeaderEntryValue(entryId: string, value: string): void {
    for (let i = 0; i < this.balanceHeaderEntries.length; i++) {
      if (this.balanceHeaderEntries[i].id === entryId) {
        this.balanceHeaderEntries[i].value = value
        break
      }
    }
    this.balanceHeaderEntries = [...this.balanceHeaderEntries]
    this.syncBalanceHeadersToConfig()
  }

  private shouldMaskBalanceHeaderValue(entry: ProviderHeaderEntry): boolean {
    return this.isSensitiveProviderHeaderName(entry.name) && !containsBalanceApiKeyTemplate(entry.value)
  }

  // 构建模型分组
  private buildModelGroups(): void {
    if (this.provider === null) {
      this.modelRenderRows = []
      return
    }
    const models = filterProviderModelsByKeyword(this.provider.models, this.searchKeywords)
    this.modelGroups = buildProviderModelGroups(models)
    this.rebuildModelRenderRows()
  }

  private showProviderToast(message: string | Resource, duration: number = 2000): void {
    showToast(this.getUIContext(), message, duration)
  }

  private buildNewProviderHeaderEntryId(): string {
    return `provider_header_${Date.now()}_${Math.floor(Math.random() * 100000)}`
  }

  private createProviderHeaderEntry(name: string = '', value: string = ''): ProviderHeaderEntry {
    return new ProviderHeaderEntry(this.buildNewProviderHeaderEntryId(), name, value)
  }

  private parseProviderHeaderEntries(raw: string): ProviderHeaderEntry[] {
    const parsedEntries = parseCustomHeaderEntries(raw)
    const entries: ProviderHeaderEntry[] = []
    for (let i = 0; i < parsedEntries.length; i++) {
      entries.push(this.createProviderHeaderEntry(parsedEntries[i].name, parsedEntries[i].value))
    }
    return entries
  }

  private syncProviderCustomHeadersJsonFromEntries(): void {
    if (this.provider === null) {
      return
    }
    this.provider.customHeadersJson = buildCustomHeadersJson(this.providerCustomHeaderEntries)
  }

  private validateProviderHeaderEntries(): string {
    return validateCustomHeaderEntries(this.providerCustomHeaderEntries, this.reservedProviderHeaderNames, {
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

  private addProviderHeaderEntry(): void {
    this.showProviderCustomHeadersEditor = true
    this.providerCustomHeaderEntries = [...this.providerCustomHeaderEntries, this.createProviderHeaderEntry()]
    this.syncProviderCustomHeadersJsonFromEntries()
  }

  private removeProviderHeaderEntry(entryId: string): void {
    const nextEntries: ProviderHeaderEntry[] = []
    for (let i = 0; i < this.providerCustomHeaderEntries.length; i++) {
      if (this.providerCustomHeaderEntries[i].id !== entryId) {
        nextEntries.push(this.providerCustomHeaderEntries[i])
      }
    }
    this.providerCustomHeaderEntries = nextEntries
    if (this.providerCustomHeaderEntries.length === 0) {
      this.showProviderCustomHeadersEditor = false
    }
    this.syncProviderCustomHeadersJsonFromEntries()
  }

  private updateProviderHeaderEntryName(entryId: string, value: string): void {
    for (let i = 0; i < this.providerCustomHeaderEntries.length; i++) {
      if (this.providerCustomHeaderEntries[i].id === entryId) {
        this.providerCustomHeaderEntries[i].name = value
        break
      }
    }
    this.providerCustomHeaderEntries = [...this.providerCustomHeaderEntries]
    this.syncProviderCustomHeadersJsonFromEntries()
  }

  private updateProviderHeaderEntryValue(entryId: string, value: string): void {
    for (let i = 0; i < this.providerCustomHeaderEntries.length; i++) {
      if (this.providerCustomHeaderEntries[i].id === entryId) {
        this.providerCustomHeaderEntries[i].value = value
        break
      }
    }
    this.providerCustomHeaderEntries = [...this.providerCustomHeaderEntries]
    this.syncProviderCustomHeadersJsonFromEntries()
  }

  private isSensitiveProviderHeaderName(name: string): boolean {
    return isSensitiveCustomHeaderName(name)
  }

  private async saveCurrentProvider(): Promise<void> {
    if (this.provider === null) {
      return
    }
    this.syncBalanceConfigToProvider()
    await this.providerViewModel.saveProvider(this.provider, this.isCreateMode)
  }

  private notifyProviderChanged(): void {
    if (this.provider === null) {
      return
    }
    this.onProviderChanged(this.provider.id, this.isCreateMode)
  }

  private refreshModelGroups(): void {
    this.modelRenderRows = []
    this.modelGroups = []
    this.buildModelGroups()
  }

  private rebuildModelRenderRows(): void {
    const rows: ProviderModelRenderRow[] = []
    for (let groupIndex = 0; groupIndex < this.modelGroups.length; groupIndex++) {
      const group = this.modelGroups[groupIndex]
      rows.push({
        type: ProviderModelRenderRowType.GROUP_HEADER,
        key: `group_${groupIndex}_${group.name}`,
        groupIndex: groupIndex,
        groupName: group.name,
        groupCount: group.models.length,
        model: null,
        showDivider: false
      })
      if (!group.isExpanded) {
        continue
      }
      for (let modelIndex = 0; modelIndex < group.models.length; modelIndex++) {
        rows.push({
          type: ProviderModelRenderRowType.MODEL,
          key: `model_${groupIndex}_${group.models[modelIndex].id}`,
          groupIndex: groupIndex,
          groupName: group.name,
          groupCount: group.models.length,
          model: group.models[modelIndex],
          showDivider: modelIndex < group.models.length - 1
        })
      }
    }
    this.modelRenderRows = rows
  }

  private getModelListCachedCount(): number {
    if (this.modelRenderRows.length >= 120) {
      return 2
    }
    if (this.modelRenderRows.length >= 40) {
      return 3
    }
    return 4
  }

  private getModelIconPathForRender(modelId: string): string {
    return getModelIconPath(modelId, this.provider?.id ?? '', '')
  }

  private getModelIconResourcePath(modelId: string): string {
    const iconPath = this.getModelIconPathForRender(modelId)
    if (iconPath === '') {
      return ''
    }
    return buildIconResourcePath(iconPath)
  }

  private hasModelIcon(modelId: string): boolean {
    return this.getModelIconResourcePath(modelId) !== ''
  }

  private isRawfileModelIcon(modelId: string): boolean {
    const resourcePath = this.getModelIconResourcePath(modelId)
    return resourcePath !== '' && !isNetworkIconPath(resourcePath) && !isSandboxIconPath(resourcePath)
  }

  // 测试连接
  async testConnection(): Promise<void> {
    if (this.provider === null || this.isTesting) {
      return
    }

    this.isTesting = true
    this.showProviderToast($r('app.string.provider_testing_connection'), 1500)

    try {
      const result = await this.providerViewModel.testConnection(this.provider)
      if (result.success) {
        this.showProviderToast($r('app.string.connection_success'), 2000)
      } else {
        console.error('ProviderDetailSheet', `[testConnection] failed: ${result.errorMessage}`)
        this.showProviderToast(result.errorMessage !== '' ? result.errorMessage : $r('app.string.connection_failed'), 3000)
      }
    } finally {
      this.isTesting = false
    }
  }

  // 获取模型列表
  async fetchModels(): Promise<void> {
    if (this.provider === null || this.isFetchingModels) {
      return
    }

    this.isFetchingModels = true
    this.showProviderToast($r('app.string.provider_fetching_models'), 1500)

    try {
      const result = await this.providerViewModel.refreshModels(this.provider)
      if (!result.success) {
        console.error('ProviderDetailSheet', `[fetchModels] failed: ${result.errorMessage}`)
        this.showProviderToast(result.errorMessage !== '' ? result.errorMessage : $r('app.string.provider_fetch_models_failed'), 3000)
        return
      }

      if (result.models.length === 0) {
        this.showProviderToast($r('app.string.provider_no_models'), 2000)
        return
      }

      // 打开选择器让用户选择需要保留的模型
      this.fetchedReasoningEfforts = result.reasoningEfforts ?? new Map<string, string[]>()
      this.fetchedModels = result.models
      this.activeSheet = 'picker'
      this.showSheet = true
      this.showProviderToast($r('app.string.provider_models_refreshed'), 2000)
    } catch (err) {
      console.error('ProviderDetailSheet', `fetchModels error: ${JSON.stringify(err)}`)
      this.showProviderToast($r('app.string.provider_fetch_models_failed'), 3000)
    } finally {
      this.isFetchingModels = false
    }
  }

  // 保存选中的模型
  async saveSelectedModels(selectedIds: string[]): Promise<void> {
    if (this.provider === null) {
      return
    }

    const providerId = this.provider.id
    const existingModelIds = new Set<string>()
    for (let i = 0; i < this.provider.models.length; i++) {
      existingModelIds.add(this.provider.models[i].id)
    }
    const newModels = buildSelectedModelsWithPreservedConfig(this.provider.models, selectedIds)
    const newlyAddedModelIds: string[] = []
    for (let i = 0; i < selectedIds.length; i++) {
      if (!existingModelIds.has(selectedIds[i])) {
        newlyAddedModelIds.push(selectedIds[i])
      }
    }

    // 保留不在 API 列表中的已有模型（如手动添加的模型）
    const fetchedSet = new Set<string>(this.fetchedModels)
    const newModelIdSet = new Set<string>()
    for (let i = 0; i < newModels.length; i++) {
      newModelIdSet.add(newModels[i].id)
    }
    for (let i = 0; i < this.provider.models.length; i++) {
      const model = this.provider.models[i]
      if (!fetchedSet.has(model.id) && !newModelIdSet.has(model.id)) {
        newModels.push(model)
      }
    }

    for (const model of newModels) {
      const efforts = this.fetchedReasoningEfforts.get(model.id)
      if (efforts !== undefined) {
        model.capabilities.reasoningEfforts = efforts.slice()
        model.capabilities.supportsReasoning = true
      }
    }
    this.provider.models = newModels

    await this.saveCurrentProvider()

    this.refreshModelGroups()

    // 先关闭内部弹窗
    this.showSheet = false
    this.activeSheet = 'none'

    // 显示提示
    this.showProviderToast($r('app.string.provider_models_selected'), 2000)

    this.notifyProviderChanged()

    if (this.closeOnModelsSelected) {
      // 延迟通知父页面关闭并刷新数据（等待内部弹窗关闭动画完成）
      setTimeout(() => {
        this.onClose()
      }, 200)
    }

    this.applySelectedModelCapabilitiesAsync(providerId, newlyAddedModelIds, selectedIds)
  }

  // 手动添加模型
  async addManualModel(): Promise<void> {
    if (this.provider === null) {
      return
    }
    const modelId = this.addModelIdText.trim()
    if (modelId.length === 0) {
      this.showProviderToast($r('app.string.provider_add_model_id_required'), 2000)
      return
    }
    // 检查重复
    for (let i = 0; i < this.provider.models.length; i++) {
      if (this.provider.models[i].id === modelId) {
        this.showProviderToast($r('app.string.provider_model_id_duplicate'), 2000)
        return
      }
    }
    const model = new ModelInfo(modelId, modelId, 0, true, false)
    this.provider.models.push(model)
    await this.saveCurrentProvider()
    this.refreshModelGroups()
    this.setShowAddModelInput(false)
    this.addModelIdText = ''
    this.getUIContext().getFocusController().clearFocus()
    this.notifyProviderChanged()
    // 自动打开编辑面板
    this.editingModel = model
    this.isModelEditAdvancedExpanded = false
    this.activeSheet = 'edit'
    this.showSheet = true
    // 异步匹配能力
    this.applySelectedModelCapabilitiesAsync(this.provider.id, [modelId])
  }

  private applySelectedModelCapabilitiesAsync(providerId: string, addedIds: string[], selectedIds: string[] = addedIds): void {
    this.applySelectedModelCapabilities(providerId, addedIds, selectedIds).catch((error: Object) => {
      console.warn('ProviderDetailSheet', `[applySelectedModelCapabilitiesAsync] skipped: ${JSON.stringify(error)}`)
    })
  }

  private async applySelectedModelCapabilities(providerId: string, addedIds: string[], selectedIds: string[]): Promise<void> {
    if (selectedIds.length === 0) return
    const matcher = ModelCapabilityMatcher.getInstance()
    const useCatalog = await matcher.loadCache()
    const provider = await this.providerViewModel.getProviderByIdAsync(providerId)
    if (provider === null) return
    let changed = false
    for (const model of provider.models) {
      if (addedIds.includes(model.id)) {
        if (matcher.applyModelCapabilities(model, provider, useCatalog)) changed = true
      } else if (useCatalog && selectedIds.includes(model.id)) {
        if (matcher.applyCachedModelReasoning(provider, model)) changed = true
      }
    }
    if (!changed) return

    await this.providerViewModel.saveProvider(provider)
    if (this.provider !== null && this.provider.id === providerId) {
      this.provider = provider
      this.refreshModelGroups()
      this.notifyProviderChanged()
    }
  }

  // 删除单个模型
  async deleteModel(model: ModelInfo): Promise<void> {
    if (this.provider === null) {
      return
    }

    this.provider.models = removeModelById(this.provider.models, model.id)

    await this.saveCurrentProvider()
    this.refreshModelGroups()
    this.notifyProviderChanged()

    console.info('ProviderDetailSheet', `[deleteModel] deleted model: ${model.name}`)
    this.showProviderToast($r('app.string.provider_model_deleted'))
  }

  // 保存配置并关闭
  async saveConfigAndClose(): Promise<void> {
    if (this.provider === null || this.isSaving) {
      return
    }

    // 新建模式校验
    if (this.isCreateMode) {
      if (this.provider.name.trim() === '') {
        this.showProviderToast($r('app.string.provider_name_required'), 3000)
        return
      }
      if (this.provider.baseUrl.trim() === '') {
        this.showProviderToast($r('app.string.base_url_required'), 3000)
        return
      }
    }

    const customHeadersError = this.validateProviderHeaderEntries()
    if (customHeadersError !== '') {
      this.showProviderToast(customHeadersError, 3000)
      return
    }

    const balanceHeadersError = this.validateBalanceHeaderEntries()
    if (balanceHeadersError !== '') {
      this.showProviderToast(balanceHeadersError, 3000)
      return
    }

    this.isSaving = true
    try {
      await this.saveCurrentProvider()
      if (this.isCreateMode) {
        this.showProviderToast($r('app.string.provider_added'), 1500)
      } else {
        this.showProviderToast($r('app.string.config_saved'), 1500)
      }
      this.notifyProviderChanged()
      if (this.closeOnSave) {
        this.onClose()
      }
    } finally {
      this.isSaving = false
    }
  }

  // 切换供应商启用状态
  async toggleEnabled(): Promise<void> {
    if (this.provider === null) {
      return
    }

    this.provider.isConnected = !this.provider.isConnected
    await this.providerViewModel.updateProviderEnabled(this.provider.id, this.provider.isConnected)
    this.notifyProviderChanged()

    this.showProviderToast(
      this.provider.isConnected ? $r('app.string.provider_enabled') : $r('app.string.provider_disabled'),
      2000
    )
  }

  // 切换分组展开状态
  private toggleGroupExpansion(index: number): void {
    if (index >= 0 && index < this.modelGroups.length) {
      // 使用 animateTo 实现平滑动画
      this.getUIContext().animateTo({
        duration: 300,
        curve: Curve.EaseInOut
      }, () => {
        this.modelGroups[index] = {
          name: this.modelGroups[index].name,
          models: this.modelGroups[index].models,
          isExpanded: !this.modelGroups[index].isExpanded
        }
        this.rebuildModelRenderRows()
      })
    }
  }

  // 一键开启所有模型
  private async enableAllModels(): Promise<void> {
    if (this.provider === null) {
      return
    }
    this.provider.models = applyAllModelsEnabled(this.provider.models, true)
    await this.saveCurrentProvider()
    this.refreshModelGroups()
    this.showProviderToast($r('app.string.provider_all_models_enabled'))
  }

  // 一键关闭所有模型
  private async disableAllModels(): Promise<void> {
    if (this.provider === null) {
      return
    }
    this.provider.models = applyAllModelsEnabled(this.provider.models, false)
    await this.saveCurrentProvider()
    this.refreshModelGroups()
    this.showProviderToast($r('app.string.provider_all_models_disabled'))
  }

  // 一键开启分组内所有模型
  private async enableGroupModels(groupIndex: number): Promise<void> {
    if (this.provider === null || groupIndex < 0 || groupIndex >= this.modelGroups.length) {
      return
    }
    const group = this.modelGroups[groupIndex]
    applyGroupModelsEnabled(group, true)
    await this.saveCurrentProvider()
    this.refreshModelGroups()
    this.showProviderToast($r('app.string.provider_group_models_enabled'))
  }

  // 一键关闭分组内所有模型
  private async disableGroupModels(groupIndex: number): Promise<void> {
    if (this.provider === null || groupIndex < 0 || groupIndex >= this.modelGroups.length) {
      return
    }
    const group = this.modelGroups[groupIndex]
    applyGroupModelsEnabled(group, false)
    await this.saveCurrentProvider()
    this.refreshModelGroups()
    this.showProviderToast($r('app.string.provider_group_models_disabled'))
  }

  // 检查是否所有模型都已开启
  private isAllModelsEnabled(): boolean {
    if (this.provider === null) {
      return false
    }
    return areAllModelsEnabled(this.provider.models)
  }

  // 检查分组内是否所有模型都已开启
  private isGroupAllEnabled(groupIndex: number): boolean {
    if (groupIndex < 0 || groupIndex >= this.modelGroups.length) {
      return false
    }
    return areGroupAllEnabled(this.modelGroups[groupIndex])
  }

  private updateModelEnabled(modelId: string, isEnabled: boolean): void {
    this.updateModelEnabledAsync(modelId, isEnabled).catch((error: Object) => {
      console.error('ProviderDetailSheet', `[updateModelEnabled] failed: ${JSON.stringify(error)}`)
      this.showProviderToast($r('app.string.action_failed_retry'))
      this.refreshModelGroups()
    })
  }

  private async updateModelEnabledAsync(modelId: string, isEnabled: boolean): Promise<void> {
    if (this.provider === null) {
      return
    }

    let changed = false
    for (let i = 0; i < this.provider.models.length; i++) {
      const model = this.provider.models[i]
      if (model.id === modelId) {
        if (model.isEnabled !== isEnabled) {
          model.isEnabled = isEnabled
          changed = true
        }
        break
      }
    }

    if (!changed) {
      return
    }

    await this.saveCurrentProvider()
    this.refreshModelGroups()
    this.notifyProviderChanged()
  }

  // 打开模型编辑弹窗
  private openModelEditSheet(model: ModelInfo): void {
    this.editingModel = model
    this.isModelEditAdvancedExpanded = false
    this.activeSheet = 'edit'
    this.showSheet = true
  }

  // 保存模型编辑
  private async saveModelEdit(draft: ModelInfoExtendedJson): Promise<void> {
    if (this.provider === null || this.editingModel === null) {
      return
    }

    applyModelDraft(this.editingModel, draft)
    await this.saveCurrentProvider()
    this.showProviderToast($r('app.string.provider_model_saved'))
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
      this.showSheet = false
      this.activeSheet = 'none'
    })
    this.editingModel = null
    this.refreshModelGroups()
    this.notifyProviderChanged()
  }

  // 取消模型编辑
  private cancelModelEdit(): void {
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
      this.showSheet = false
      this.activeSheet = 'none'
    })
    this.editingModel = null
  }

  // 显示删除确认对话框
  private showDeleteConfirmDialog(): void {
    if (this.provider === null) {
      return
    }
    const providerId = this.provider.id
    this.getUIContext().showAlertDialog({
      systemMaterial: createAppImmersiveMaterial(),
      title: $r('app.string.delete_provider_title'),
      message: $r('app.string.delete_provider_confirm'),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
          // 取消操作
        }
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: Color.Red,
        action: async () => {
          await this.providerViewModel.deleteProvider(providerId)
          showToast(this.getUIContext(), $r('app.string.provider_deleted'))
          this.onProviderChanged(providerId, false)
          this.onClose()
        }
      }
    })
  }

  // 清理编辑状态
  private clearEditState(): void {
    this.editingModel = null
    this.isModelEditAdvancedExpanded = false
    this.activeSheet = 'none'
    this.fetchedModels = []
    this.fetchedReasoningEfforts.clear()
  }

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  private isStandalonePagePresentation(): boolean {
    return this.presentationMode === ProviderDetailPresentationMode.PAGE
  }

  private isDetailPanePresentation(): boolean {
    return this.presentationMode === ProviderDetailPresentationMode.DETAIL_PANE
  }

  private usesLargeProviderHeaderCard(): boolean {
    return this.presentationMode !== ProviderDetailPresentationMode.SHEET
  }

  private getBottomAvoidHeightVp(): number {
    return this.px2vp(this.bottomAvoidHeight)
  }

  private getPageContentTopPadding(): number {
    return getHdsTopNavigationContentTopPadding(this.px2vp(this.topAvoidHeight), this.windowWidthVp,
      this.windowHeightVp)
  }

  private getPageTitleBarOptions(): HdsNavigationTitleBarOptions {
    const titleBarOptions = buildHdsTopNavigationTitleBarOptionsForPage(this.materialType, this.materialLevel, this.windowWidthVp, this.windowHeightVp, (): void => this.PageTitleStackBuilder(), this.getPageTitleBarMenuItems(), this)
    if (this.isDetailPanePresentation() && titleBarOptions.content !== undefined) {
      titleBarOptions.content.backIcon = {
        label: $r('app.string.action_back'),
        action: (): void => {
          if (!this.handleInternalBackPressed()) {
            this.onClose()
          }
        }
      }
    }
    return titleBarOptions
  }

  private getPageTitleBarMenuItems(): Array<HdsNavigationMenuItemOptions> {
    const menus: Array<HdsNavigationMenuItemOptions> = []
    if (!this.isCreateMode && this.provider !== null && !this.provider.isPreset) {
      const deleteIcon = new SymbolGlyphModifier($r('sys.symbol.clean'))
      deleteIcon.fontSize(20)
      deleteIcon.fontColor([$r('app.color.status_error')])
      menus.push({
        content: {
          label: $r('app.string.delete'),
          icon: deleteIcon,
          action: () => {
            this.showDeleteConfirmDialog()
          }
        }
      })
    }

    const saveIcon = new SymbolGlyphModifier(this.headerSaveSymbol())
    saveIcon.fontSize(20)
    saveIcon.fontColor([$r('app.color.text_primary')])
    menus.push({
      content: {
        label: $r('app.string.save'),
        icon: saveIcon,
        action: () => {
          this.saveConfigAndClose()
        }
      }
    })
    return menus
  }

  private getConfigContentBottomSpacerHeight(): number {
    if (this.isStandalonePagePresentation() || this.isDetailPanePresentation()) {
      return this.getFloatingTabBottomInset()
    }
    return 20
  }

  private getModelsListBottomSpacerHeight(): number {
    if (this.isStandalonePagePresentation() || this.isDetailPanePresentation()) {
      return this.getFloatingTabBottomInset()
    }
    return 16
  }

  private getCurrentApiStyleName(): string {
    const currentStyle = this.provider?.apiStyle
    for (let i = 0; i < this.apiStyleOptions.length; i++) {
      if (this.apiStyleOptions[i].style === currentStyle) {
        return this.apiStyleOptions[i].name
      }
    }
    return 'OpenAI'
  }

  private getCurrentOpenAITransportName(): string {
    if (this.provider?.openaiTransport === OpenAITransport.RESPONSES) {
      return 'Responses'
    }
    return 'Chat Completions'
  }

  private headerLeadingSymbol(): Resource {
    if (this.isStandalonePagePresentation()) {
      return $r('sys.symbol.chevron_left')
    }
    return $r('sys.symbol.xmark')
  }

  private headerSaveSymbol(): Resource {
    return $r('sys.symbol.checkmark')
  }

  private closeActionLabel(): Resource {
    if (this.isStandalonePagePresentation()) {
      return $r('app.string.action_back')
    }
    return $r('app.string.action_close')
  }

  private handleInternalBackPressed(): boolean {
    if (this.showTextIconEditor) {
      this.showTextIconEditor = false
      return true
    }
    if (this.showSheet) {
      this.showSheet = false
      this.activeSheet = 'none'
      return true
    }
    return false
  }

  private getFloatingTabBottomMargin(): number {
    return this.getBottomAvoidHeightVp() > 0 ? PROVIDER_DETAIL_FLOATING_TAB_BAR_SAFE_BOTTOM_MARGIN :
      PROVIDER_DETAIL_FLOATING_TAB_BAR_BOTTOM_MARGIN
  }

  private getFloatingTabBottomInset(): number {
    return PROVIDER_DETAIL_FLOATING_TAB_BAR_HEIGHT + this.getFloatingTabBottomMargin() +
      PROVIDER_DETAIL_FLOATING_TAB_CONTENT_SPACING
  }

  build() {
    if (this.isStandalonePagePresentation() || this.isDetailPanePresentation()) {
      HdsNavigation() {
        Column() {
          Blank()
            .width('100%')
            .height(this.getPageContentTopPadding())

          this.PanelMainContent()
          this.UnifiedSheetHost()
        }
        .width('100%')
        .height('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor(getAppUiState().themeBackground)
      .titleBar(this.getPageTitleBarOptions())
      .titleMode(HdsNavigationTitleMode.MINI)
      .systemBarStyle(
        { statusBarContentColor: getHdsStatusBarContentColor() },
        { statusBarContentColor: getHdsStatusBarContentColor() }
      )
      .hideBackButton(false)
      .hideToolBar(true)
      .mode(NavigationMode.Stack)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
    } else {
      Column() {
        this.SheetHeader()
        this.PanelMainContent()
        this.UnifiedSheetHost()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.presentationMode === ProviderDetailPresentationMode.SHEET ? Color.Transparent
        : getAppUiState().themeBackground)
    }
  }

  @Builder
  private PanelMainContent() {
    if (this.isLoading) {
      this.LoadingView()
    } else if (this.provider === null) {
      this.ErrorView()
    } else {
      this.ProviderHeaderCard()

      if (this.isStandalonePagePresentation() || this.isDetailPanePresentation()) {
        this.FloatingSectionTabs()
      } else {
        Tabs({ barPosition: BarPosition.End, index: this.currentTabIndex }) {
          TabContent() {
            Scroll() {
              Column() {
                this.ApiConfigCard()

                Column().height(this.getConfigContentBottomSpacerHeight())
              }
              .width('100%')
            }
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
            .align(Alignment.Top)
          }
          .tabBar(this.ConfigTabBuilder())

          TabContent() {
            Column() {
              this.ModelsCard()
            }
            .width('100%')
            .height('100%')
          }
          .tabBar(this.ModelsTabBuilder())
        }
        .layoutWeight(1)
        .barOverlap(false)
        .barBackgroundBlurStyle(BlurStyle.Thin)
        .animationDuration(300)
        .onChange((index: number) => {
          this.currentTabIndex = index
          if (index === 0) {
            this.configTabEffectTrigger++
          } else {
            this.modelsTabEffectTrigger++
          }
        })
      }
    }
  }

  @Builder
  private UnifiedSheetHost() {
    Column()
      .width(0)
      .height(0)
      .bindSheet($$this.showSheet, this.UnifiedSheetBuilder(), {
        height: this.activeSheet === 'edit'
          ? (this.isModelEditAdvancedExpanded ? SheetSize.LARGE : SheetSize.FIT_CONTENT)
          : SheetSize.LARGE,
        showClose: false,
        dragBar: true,
        backgroundColor: this.activeSheet === 'edit' || this.activeSheet === 'picker' ? Color.Transparent : undefined,
        blurStyle: this.activeSheet === 'edit' || (this.activeSheet === 'picker' && shouldUseWrappedMaterial())
          ? undefined : BlurStyle.Regular,
        systemMaterial: this.activeSheet === 'edit' ?
          createAppImmersiveMaterial() : (this.activeSheet === 'picker' ? getStaticSheetMaterial() : undefined),
        shouldDismiss: (dismissAction: SheetDismiss) => {
          dismissAction.dismiss()
        },
        onDisappear: () => {
          this.clearEditState()
        }
      })
  }

  @Builder
  ConfigTabBuilder() {
    Row({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.gearshape'))
        .fontSize(16)
        .fontColor([this.currentTabIndex === 0 ? $r('app.color.text_primary') : $r('app.color.text_tertiary')])
        .symbolEffect(new ScaleSymbolEffect(EffectScope.WHOLE), this.configTabEffectTrigger)
      Text($r('app.string.provider_tab_config'))
        .fontSize(14)
        .fontColor(this.currentTabIndex === 0 ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
        .fontWeight(this.currentTabIndex === 0 ? FontWeight.Bold : FontWeight.Normal)
    }
    .justifyContent(FlexAlign.Center)
    .height('100%')
    .padding({ left: 16, right: 16 })
  }

  @Builder
  ModelsTabBuilder() {
    Row({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.satellite_map'))
        .fontSize(16)
        .fontColor([this.currentTabIndex === 1 ? $r('app.color.text_primary') : $r('app.color.text_tertiary')])
        .symbolEffect(new ScaleSymbolEffect(EffectScope.WHOLE), this.modelsTabEffectTrigger)
      Text($r('app.string.provider_tab_models'))
        .fontSize(14)
        .fontColor(this.currentTabIndex === 1 ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
        .fontWeight(this.currentTabIndex === 1 ? FontWeight.Bold : FontWeight.Normal)
    }
    .justifyContent(FlexAlign.Center)
    .height('100%')
    .padding({ left: 16, right: 16 })
  }

  @Builder
  private DrawnSectionTab(index: number) {
    if (index === 0) {
      this.FloatingTabBuilder(0, $r('sys.symbol.gearshape'),
        $r('app.string.provider_tab_config'))
    }
    else {
      this.FloatingTabBuilder(1, $r('sys.symbol.satellite_map'),
        $r('app.string.provider_tab_models'))
    }
  }

  @Builder
  private FloatingSectionTabs() {
    Stack({ alignContent: Alignment.Bottom }) {
      HdsTabs({ barPosition: BarPosition.End, index: this.currentTabIndex }) {
        TabContent() {
          this.FloatingConfigContent()
        }
        .tabBar(this.FloatingTabBuilder(0, $r('sys.symbol.gearshape'),
          $r('app.string.provider_tab_config')))

        TabContent() {
          this.FloatingModelsContent()
        }
        .tabBar(this.FloatingTabBuilder(1, $r('sys.symbol.satellite_map'),
          $r('app.string.provider_tab_models')))
      }
      .width('100%')
      .height('100%')
      .barMode(BarMode.Fixed)
      .barHeight(shouldUseDrawnNavigation() ? 0 : PROVIDER_DETAIL_FLOATING_TAB_BAR_HEIGHT)
      .barOverlap(true)
      .barPosition(BarPosition.End)
      .vertical(false)
      .scrollable(false)
      .animationDuration(300)
      .barFloatingStyle(shouldUseDrawnNavigation() ? undefined : {
        barBottomMargin: this.getFloatingTabBottomMargin(),
        barSideMargin: PROVIDER_DETAIL_FLOATING_TAB_BAR_SIDE_MARGIN,
        barWidth: {
          smallWidth: PROVIDER_DETAIL_FLOATING_TAB_BAR_WIDTH,
          mediumWidth: PROVIDER_DETAIL_FLOATING_TAB_BAR_WIDTH,
          largeWidth: PROVIDER_DETAIL_FLOATING_TAB_BAR_WIDTH
        },
        gradientMask: { maskColor: Color.Transparent },
        systemMaterialEffect: getHdsSystemMaterialEffect()
      })
      .attributeModifier(shouldUseDrawnNavigation() ? new DrawnTabsContentModifier() : new HdsTabsBlurModifier())
      .backgroundColor(Color.Transparent)
      .clip(false)
      .onChange((index: number) => {
        this.currentTabIndex = index
      })
      if (shouldUseDrawnNavigation()) {
        DrawnFloatingTabBar({
          tabCount: 2,
          selectedIndex: this.currentTabIndex,
          barWidth: PROVIDER_DETAIL_FLOATING_TAB_BAR_WIDTH,
          barHeight: PROVIDER_DETAIL_FLOATING_TAB_BAR_HEIGHT,
          itemContent: (index: number): void => this.DrawnSectionTab(index),
          onSelect: (index: number) => {
            this.currentTabIndex = index
          }
        })
        .margin({ bottom: this.getFloatingTabBottomMargin() })
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  private FloatingConfigContent() {
    Scroll(this.pageConfigScroller) {
      Column() {
        this.ApiConfigCard()

        Column().height(this.getConfigContentBottomSpacerHeight())
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .align(Alignment.Top)
  }

  @Builder
  private FloatingModelsContent() {
    Column() {
      this.ModelsCard()
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private FloatingTabBuilder(index: number, icon: Resource, title: Resource) {
    Column({ space: 2 }) {
      SymbolGlyph(icon)
        .fontSize(22)
        .fontColor([this.currentTabIndex === index ? (shouldUseDrawnNavigation() ? Color.White : this.themePrimary) : $r('app.color.text_secondary')])

      Text(title)
        .fontSize(10)
        .fontWeight(this.currentTabIndex === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.currentTabIndex === index ? (shouldUseDrawnNavigation() ? Color.White : this.themePrimary) : $r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  PageTitleStackBuilder() {
    Row() {
      Column({ space: 2 }) {
        Text(this.isDetailPanePresentation() ?
          (this.isCreateMode ? $r('app.string.add_custom_provider') :
            (this.provider?.name ?? $r('app.string.provider_detail_title'))) :
          $r('app.string.provider_detail_title'))
          .font(getSettingsTypography().pageTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.currentTabIndex === 0 ? $r('app.string.provider_api_config') : $r('app.string.provider_models_manage'))
          .font(getSettingsTypography().subtitle)
          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .fontColor($r('app.color.text_caption'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .height(56)
    .padding({ left: 64, right: 84 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  SheetHeader() {
    if (this.isStandalonePagePresentation()) {
      Column({ space: 6 }) {
        Column()
          .width('100%')
          .height(this.px2vp(this.topAvoidHeight))

        Row({ space: 8 }) {
          Button() {
            SymbolGlyph(this.headerLeadingSymbol())
              .fontSize(18)
              .fontColor([$r('app.color.text_primary')])
          }
          .type(ButtonType.Normal)
          .stateEffect(false)
          .width(32)
          .height(32)
          .padding(0)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.onClose()
          })

          Column({ space: 2 }) {
            Text($r('app.string.provider_detail_title'))
              .font(getSettingsTypography().pageTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .width('100%')
            Text(this.currentTabIndex === 0 ? $r('app.string.provider_api_config') : $r('app.string.provider_models_manage'))
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .width('100%')
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          if (!this.isCreateMode && this.provider !== null && !this.provider.isPreset) {
            Button() {
              SymbolGlyph($r('sys.symbol.clean'))
                .fontSize(18)
                .fontColor([$r('app.color.status_error')])
            }
            .type(ButtonType.Circle)
            .width(36)
            .height(36)
            .backgroundColor(getAppUiState().themePrimaryLight)
            .onClick(() => {
              this.showDeleteConfirmDialog()
            })
          }

          Button() {
            SymbolGlyph(this.headerSaveSymbol())
              .fontSize(18)
              .fontColor([Color.White])
          }
          .type(ButtonType.Circle)
          .width(36)
          .height(36)
          .backgroundColor(this.themePrimary)
          .onClick(() => {
            this.saveConfigAndClose()
          })
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 6 })
      .backgroundColor(getAppUiState().themeBackground)
    } else if (this.isDetailPanePresentation()) {
      Column() {
        Row({ space: 10 }) {
          Button() {
            SymbolGlyph(this.headerLeadingSymbol())
              .fontSize(18)
              .fontColor([$r('app.color.text_secondary')])
          }
          .type(ButtonType.Circle)
          .width(36)
          .height(36)
          .backgroundColor(getAppUiState().themePrimaryLight)
          .onClick(() => {
            this.onClose()
          })

          Column({ space: 2 }) {
            Text(this.isCreateMode ? $r('app.string.add_custom_provider') :
              (this.provider?.name ?? $r('app.string.provider_detail_title')))
              .font(getSettingsTypography().pageTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .width('100%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Text(this.currentTabIndex === 0 ? $r('app.string.provider_api_config') :
              $r('app.string.provider_models_manage'))
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .width('100%')
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          if (!this.isCreateMode && this.provider !== null && !this.provider.isPreset) {
            Button() {
              SymbolGlyph($r('sys.symbol.clean'))
                .fontSize(18)
                .fontColor([$r('app.color.status_error')])
            }
            .type(ButtonType.Circle)
            .width(36)
            .height(36)
            .backgroundColor(getAppUiState().themePrimaryLight)
            .onClick(() => {
              this.showDeleteConfirmDialog()
            })
          }

          Button() {
            SymbolGlyph(this.headerSaveSymbol())
              .fontSize(18)
              .fontColor([Color.White])
          }
          .type(ButtonType.Circle)
          .width(36)
          .height(36)
          .backgroundColor(this.themePrimary)
          .onClick(() => {
            this.saveConfigAndClose()
          })
        }
        .width('100%')
        .height(64)
        .padding({ left: 24, right: 24 })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .backgroundColor(getAppUiState().themeBackground)
      .border({ width: { bottom: 1 }, color: this.getDetailNeutralDividerColor() })
    } else {
      ImmersiveSheetHeader({
        titleFont: getSettingsTypography().pageTitle,
        titleColor: getAppUiState().themeTextPrimary,
        title: this.isCreateMode ? $r('app.string.add_custom_provider') :
          (this.provider?.name ?? $r('app.string.provider_detail_title')),
        leadingSymbol: this.headerLeadingSymbol(),
        trailingSymbol: this.headerSaveSymbol(),
        showTrailing: true,
        showSecondaryTrailing: !this.isCreateMode && this.provider !== null && !this.provider.isPreset,
        trailingColor: this.themePrimary,
        onLeadingClick: (): void => {
          this.onClose()
        },
        onSecondaryTrailingClick: (): void => {
          this.showDeleteConfirmDialog()
        },
        onTrailingClick: (): void => {
          this.saveConfigAndClose()
        }
      })
    }
  }

  @Builder
  LoadingView() {
    Column() {
      LoadingProgress()
        .width(48)
        .height(48)
        .color(this.themePrimary)

      Text($r('app.string.loading'))
        .fontSize(14)
        .fontColor($r('app.color.text_secondary'))
        .margin({ top: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  ErrorView() {
    Column() {
      SymbolGlyph($r('sys.symbol.xmark_circle'))
        .fontSize(48)
        .fontColor([$r('app.color.text_tertiary')])

      Text($r('app.string.provider_detail_not_found'))
        .font(getSettingsTypography().itemTitle)
        .width('100%')
        .textAlign(TextAlign.Start)
        .fontColor(getAppUiState().themeTextPrimary)
        .margin({ top: 16 })

      Button() {
        Text(this.closeActionLabel())
          .fontSize(14)
          .fontColor(this.themePrimary)
      }
        .backgroundColor(this.themePrimaryLight)
        .borderRadius(20)
        .height(40)
        .padding({ left: 24, right: 24 })
        .margin({ top: 24 })
        .onClick(() => {
          this.onClose()
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  private setShowAddModelInput(show: boolean): void {
    this.getUIContext().animateTo({ curve: curves.springMotion(0.32, 0.85) }, () => {
      this.showAddModelInput = show
      if (!show) {
        this.addModelIdText = ''
      }
    })
  }

  private getDetailNeutralDividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  private getDetailNeutralBorderColor(): string {
    return this.isDarkMode ? '#22FFFFFF' : '#14000000'
  }

  private getDetailSubtleFillColor(): string {
    return this.isDarkMode ? '#12FFFFFF' : '#08000000'
  }

  @Builder
  ProviderHeaderCard() {
    Column() {
      Column({ space: this.usesLargeProviderHeaderCard() ? 10 : 0 }) {
        Row({ space: 12 }) {
          if (this.provider !== null) {
            ProviderIcon({
              iconType: this.provider.iconType,
              iconPath: this.provider.iconPath,
              textIcon: this.provider.textIcon,
              textIconBgColor: this.provider.textIconBgColor,
              customImagePath: this.provider.customImagePath,
              iconSize: this.usesLargeProviderHeaderCard() ? 46 : 42,
              radius: 12,
              bgColor: this.getDetailSubtleFillColor(),
              brandColor: this.provider.brandColor,
              fallbackSymbol: $r('sys.symbol.cloud'),
              fallbackColor: $r('app.color.text_secondary')
            })
              .onClick(() => {
                this.openIconEditor()
              })
              .bindSheet($$this.showTextIconEditor, this.IconEditSheetBuilder(), {
                systemMaterial: createAppImmersiveMaterial(),
                height: SheetSize.FIT_CONTENT,
                dragBar: true,
                showClose: false,
                backgroundColor: shouldUseWrappedMaterial() ? Color.Transparent : getAppUiState().themeBackground,
                onDisappear: () => {
                  this.showTextIconEditor = false
                }
              })
          }

          Column({ space: 3 }) {
            if (this.isCreateMode || (this.provider !== null && !this.provider.isPreset)) {
              ImmersiveFieldSurface({ cornerRadius: 14, layoutWidth: '100%' }) {
                TextInput({ text: this.providerNameText, placeholder: $r('app.string.provider_name_placeholder') })
                  .width('100%')
                  .backgroundColor(Color.Transparent)
                  .height(40)
                  .providerTitleFont(getSettingsTypography().sectionTitle)
                  .borderRadius(14)
                  .padding({ left: 10, right: 10, top: 0, bottom: 0 })
                  .onChange((value: string) => {
                    this.providerNameText = value
                    if (this.provider !== null) {
                      this.provider.name = value
                      if (this.isCreateMode && this.provider.iconType === 'text') {
                        const config = generateDefaultTextIcon(value)
                        this.provider.textIcon = config.text
                      }
                    }
                  })
              }
            } else {
              Text(this.provider?.name ?? '')
                .font(getSettingsTypography().sectionTitle)
                .fontColor(getAppUiState().themeTextPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }

            Text(this.provider?.baseUrl ?? '')
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.provider?.isConnected ?? false })
            .selectedColor(this.themePrimary)
            .systemMaterial(createAppImmersiveMaterial())
            .switchPointColor(Color.White)
            .onChange((isOn: boolean) => {
              if (this.provider !== null && this.provider.isConnected !== isOn) {
                this.toggleEnabled()
              }
            })
        }
        .alignItems(VerticalAlign.Center)
        .width('100%')

        if (this.usesLargeProviderHeaderCard()) {
          Flex({
            wrap: FlexWrap.Wrap,
            justifyContent: FlexAlign.Start,
            alignItems: ItemAlign.Center
          }) {
            this.PageMetaBadge(
              (this.provider?.isConnected ?? false) ? $r('sys.symbol.checkmark_circle_fill') :
                $r('sys.symbol.xmark_circle'),
              (this.provider?.isConnected ?? false) ? $r('app.string.provider_enabled') :
                $r('app.string.provider_disabled'),
              this.provider?.isConnected ?? false
            )

            if (this.provider?.category === ProviderCategory.CODING_PLAN) {
              this.PageMetaBadge($r('sys.symbol.AI_model'), $r('app.string.provider_section_coding_plan'), true)
            }

            this.PageMetaBadge($r('sys.symbol.gearshape'), this.getCurrentApiStyleName(), false)

            this.PageMetaBadge($r('sys.symbol.satellite_map'), `${this.provider?.models.length ?? 0}`, false)

            if (this.provider?.apiStyle === ApiStyle.OPENAI) {
              this.PageMetaBadge($r('sys.symbol.arrow_clockwise'), this.getCurrentOpenAITransportName(), false)
            }
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding({
        left: 16,
        right: 16,
        top: 8,
        bottom: this.usesLargeProviderHeaderCard() ? 6 : 10
      })

      Divider()
        .strokeWidth(0.5)
        .color(this.getDetailNeutralDividerColor())
        .width('100%')
    }
    .width('100%')
    .backgroundColor(Color.Transparent)
  }

  @Builder
  PageMetaBadge(symbol: Resource, label: string | Resource, accent: boolean = false) {
    Row({ space: 5 }) {
      SymbolGlyph(symbol)
        .fontSize(11.5)
        .fontColor([accent ? this.themePrimary : $r('app.color.text_secondary')])
      Text(label)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(accent ? this.themePrimary : $r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
    .backgroundColor(accent ? this.themePrimaryLight : this.getDetailSubtleFillColor())
    .borderRadius(12)
    .margin({ right: 6, bottom: 6 })
  }

  @Builder
  private ProviderCategoryOptionButton(label: Resource, category: ProviderCategory) {
    Stack({ alignContent: Alignment.TopStart }) {
      ImmersiveButtonSurface({
        materialFactory: () => (createAppImmersiveMaterial({
          materialColor: this.provider?.category === category ? this.themePrimary : Color.Transparent,
          applyShadow: false,
          interactive: true,
          lightEffect: { color: undefined }
        })),
        fallbackShadow: false,
        cornerRadius: 16
      }) {
        Button(label, { type: ButtonType.Normal, stateEffect: false })
          .width('100%')
          .height(40)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.provider?.category === category ? Color.White : $r('app.color.text_primary'))
          .backgroundColor(Color.Transparent)
          .borderRadius(16)
          .onClick(() => {
            if (this.provider !== null) {
              this.provider.category = category
            }
          })
      }
    }
    .layoutWeight(1)
    .height(40)
    .clip(false)
  }

  @Builder
  ApiConfigCard() {
    Column({ space: 12 }) {
      // 卡片 1：接口协议与分组
      if (this.provider !== null) {
        ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
          Column({ space: 14 }) {
            // API 风格选择
            Column({ space: 8 }) {
              Text($r('app.string.api_style'))
                .font(getSettingsTypography().fieldLabel)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')

              Column() {
                ForEach(this.apiStyleOptions, (option: ApiStyleOption, index: number) => {
                  Row() {
                    Radio({ value: option.style, group: 'apiStyleSheet' })
                      .checked(this.provider?.apiStyle === option.style)
                      .radioStyle({
                        checkedBackgroundColor: this.themePrimary,
                        indicatorColor: Color.White
                      })
                      .onChange((isChecked: boolean) => {
                        if (isChecked && this.provider !== null) {
                          this.provider.apiStyle = option.style
                        }
                      })

                    Column() {
                      Text(option.name)
                        .font(getSettingsTypography().itemTitle)
                        .fontColor(getAppUiState().themeTextPrimary)

                      Text(option.description)
                        .font(getSettingsTypography().subtitle)
                        .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                        .fontColor($r('app.color.text_caption'))
                        .margin({ top: 2 })
                    }
                    .alignItems(HorizontalAlign.Start)
                    .margin({ left: 8 })
                    .layoutWeight(1)
                  }
                  .width('100%')
                  .padding({ left: 10, right: 10, top: 10, bottom: 10 })
                  .onClick(() => {
                    if (this.provider !== null) {
                      this.provider.apiStyle = option.style
                    }
                  })

                  if (index < this.apiStyleOptions.length - 1) {
                    Divider()
                      .color(this.getDetailNeutralDividerColor())
                      .margin({ left: 42, right: 10 })
                  }
                })
              }
              .width('100%')
              .backgroundColor(this.getDetailSubtleFillColor())
              .borderRadius(14)
            }
            .width('100%')

            if (this.provider?.apiStyle === ApiStyle.OPENAI) {
              Divider()
                .color(this.getDetailNeutralDividerColor())

              Column({ space: 8 }) {
                Text(pickLocalizedText('OpenAI 协议', 'OpenAI Protocol'))
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')

                Column() {
                  ForEach(this.openaiTransportOptions, (option: OpenAITransportOption, index: number) => {
                    Row() {
                      Radio({ value: option.transport, group: 'openaiTransportSheet' })
                        .checked(this.provider?.openaiTransport === option.transport)
                        .radioStyle({
                          checkedBackgroundColor: this.themePrimary,
                          indicatorColor: Color.White
                        })
                        .onChange((isChecked: boolean) => {
                          if (isChecked && this.provider !== null) {
                            this.provider.openaiTransport = option.transport
                          }
                        })

                      Column() {
                        Text(option.name)
                          .font(getSettingsTypography().itemTitle)
                          .fontColor(getAppUiState().themeTextPrimary)

                        Text(option.description)
                          .font(getSettingsTypography().subtitle)
                          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                          .fontColor($r('app.color.text_caption'))
                          .margin({ top: 2 })
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)
                    }
                    .width('100%')
                    .padding({ left: 10, right: 10, top: 10, bottom: 10 })
                    .onClick(() => {
                      if (this.provider !== null) {
                        this.provider.openaiTransport = option.transport
                      }
                    })

                    if (index < this.openaiTransportOptions.length - 1) {
                      Divider()
                        .color(this.getDetailNeutralDividerColor())
                        .margin({ left: 42, right: 10 })
                    }
                  })
                }
                .width('100%')
                .backgroundColor(this.getDetailSubtleFillColor())
                .borderRadius(14)
              }
              .width('100%')
            }

            if (!this.provider.isPreset) {
              Divider()
                .color(this.getDetailNeutralDividerColor())

              Column({ space: 10 }) {
                Column({ space: 2 }) {
                  Text($r('app.string.provider_category_label'))
                    .font(getSettingsTypography().itemTitle)
                    .fontColor(getAppUiState().themeTextPrimary)

                  Text($r('app.string.provider_category_desc'))
                    .font(getSettingsTypography().subtitle)
                    .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                    .fontColor($r('app.color.text_caption'))
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)

                Row({ space: 10 }) {
                  this.ProviderCategoryOptionButton($r('app.string.provider_section_standard'), ProviderCategory.STANDARD)
                  this.ProviderCategoryOptionButton($r('app.string.provider_section_coding_plan'), ProviderCategory.CODING_PLAN)
                }
                .width('100%')
              }
              .width('100%')

              Divider()
                .color(this.getDetailNeutralDividerColor())

              Row() {
                Column() {
                  Text($r('app.string.provider_requires_api_key'))
                    .font(getSettingsTypography().itemTitle)
                    .fontColor(getAppUiState().themeTextPrimary)

                  Text($r('app.string.provider_requires_api_key_desc'))
                    .font(getSettingsTypography().subtitle)
                    .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                    .fontColor($r('app.color.text_caption'))
                    .margin({ top: 2 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Toggle({ type: ToggleType.Switch, isOn: this.provider.requiresApiKey })
                  .selectedColor(this.themePrimary)
                  .systemMaterial(createAppImmersiveMaterial())
                  .switchPointColor(Color.White)
                  .onChange((isOn: boolean) => {
                    if (this.provider !== null) {
                      this.provider.requiresApiKey = isOn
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

      // 卡片 2：认证与连接地址
      ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
        Column({ space: 14 }) {
          // API Key
          Column() {
            Row() {
              Text($r('app.string.api_key'))
                .font(getSettingsTypography().fieldLabel)
                .fontColor($r('app.color.text_secondary'))
              if (this.provider?.requiresApiKey ?? true) {
                Text(' *')
                  .fontSize(13)
                  .fontColor(Color.Red)
              }
            }
            .width('100%')

            ImmersiveFieldSurface({ cornerRadius: 14, layoutMargin: { top: SETTINGS_HEADING_CONTENT_GAP } }) {
              Row() {
                TextInput({ text: this.provider?.apiKey ?? '', placeholder: $r('app.string.provider_api_key_placeholder') })
                  .type(InputType.Password)
                  .enableAutoFill(false)
                  .showPasswordIcon(true)
                  .fontSize(14)
                  .fontColor($r('app.color.text_primary'))
                  .backgroundColor(Color.Transparent)
                  .layoutWeight(1)
                  .onChange((value: string) => {
                    if (this.provider !== null) {
                      this.provider.apiKey = value
                    }
                  })

                Stack({ alignContent: Alignment.TopStart }) {
                  ImmersiveButtonSurface({
                    materialFactory: () => (createAppImmersiveMaterial({
                      materialColor: this.themePrimaryLight,
                      applyShadow: false,
                      interactive: true,
                      lightEffect: { color: undefined }
                    })),
                    fallbackShadow: false,
                    cornerRadius: 16
                  }) {
                    Button({ type: ButtonType.Capsule, stateEffect: false }) {
                      if (this.isTesting) {
                        LoadingProgress()
                          .width(16)
                          .height(16)
                          .color(this.themePrimary)
                      } else {
                        Text($r('app.string.test_connection'))
                          .fontSize(12.5)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.themePrimary)
                          .maxLines(1)
                      }
                    }
                    .height(32)
                    .padding({ left: 12, right: 12 })
                    .backgroundColor(Color.Transparent)
                    .borderRadius(16)
                    .enabled(!this.isTesting)
                    .onClick(() => {
                      this.testConnection()
                    })
                  }
                }
                .height(32)
                .margin({ left: 8 })
                .enabled(!this.isTesting)
                .clip(false)
              }
              .width('100%')
              .height(48)
              .backgroundColor(Color.Transparent)
              .borderRadius(14)
              .padding({ left: 12, right: 8 })
            }
          }
          .width('100%')

          Divider()
            .color(this.getDetailNeutralDividerColor())

          // API Base URL
          Column() {
            Row() {
              Text($r('app.string.base_url'))
                .font(getSettingsTypography().fieldLabel)
                .fontColor($r('app.color.text_secondary'))
              Text(' *')
                .fontSize(13)
                .fontColor(Color.Red)
            }
            .width('100%')

            ImmersiveFieldSurface({ cornerRadius: 14, layoutMargin: { top: SETTINGS_HEADING_CONTENT_GAP } }) {
              TextInput({ text: this.provider?.baseUrl ?? '', placeholder: $r('app.string.provider_base_url_placeholder') })
                .width('100%')
                .backgroundColor(Color.Transparent)
                .fontSize(14)
                .fontColor($r('app.color.text_primary'))
                .borderRadius(14)
                .height(46)
                .padding({ left: 12, right: 12 })
                .onChange((value: string) => {
                  if (this.provider !== null) {
                    this.provider.baseUrl = value
                  }
                })
            }
          }
          .width('100%')

          Divider()
            .color(this.getDetailNeutralDividerColor())

          // API 路径（可选）
          Column() {
            Text($r('app.string.api_path_optional'))
              .font(getSettingsTypography().fieldLabel)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')

            ImmersiveFieldSurface({ cornerRadius: 14, layoutMargin: { top: SETTINGS_HEADING_CONTENT_GAP } }) {
              TextInput({ text: this.provider?.apiPath ?? '', placeholder: $r('app.string.provider_api_path_placeholder') })
                .width('100%')
                .backgroundColor(Color.Transparent)
                .fontSize(14)
                .fontColor($r('app.color.text_primary'))
                .borderRadius(14)
                .height(46)
                .padding({ left: 12, right: 12 })
                .onChange((value: string) => {
                  if (this.provider !== null) {
                    this.provider.apiPath = value
                  }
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

      // 卡片 3：高级设置（自定义请求头与余额查询）
      ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
        Column({ space: 14 }) {
          Column({ space: 12 }) {
            Row({ space: 8 }) {
              Text($r('app.string.provider_custom_headers_title'))
                .font(getSettingsTypography().itemTitle)
                .fontColor(getAppUiState().themeTextPrimary)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })

              Toggle({ type: ToggleType.Switch, isOn: this.showProviderCustomHeadersEditor })
                .selectedColor(this.themePrimary)
                .systemMaterial(createAppImmersiveMaterial())
                .switchPointColor(Color.White)
                .onChange((isOn: boolean) => {
                  this.showProviderCustomHeadersEditor = isOn
                })
            }
            .width('100%')

            if (this.showProviderCustomHeadersEditor) {
              Row() {
                Stack({ alignContent: Alignment.TopStart }) {
                  ImmersiveButtonSurface({
                    materialFactory: () => (createAppImmersiveMaterial({
                      materialColor: this.themePrimary,
                      applyShadow: false,
                      interactive: true,
                      lightEffect: { color: undefined }
                    })),
                    fallbackShadow: false,
                    cornerRadius: 16
                  }) {
                    Button({ type: ButtonType.Capsule, stateEffect: false }) {
                      Row({ space: 4 }) {
                        SymbolGlyph($r('sys.symbol.plus'))
                          .fontSize(13)
                          .fontColor([Color.White])
                        Text($r('app.string.provider_custom_headers_add'))
                          .fontSize(12.5)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(Color.White)
                      }
                    }
                    .height(32)
                    .padding({ left: 14, right: 14 })
                    .backgroundColor(Color.Transparent)
                    .borderRadius(16)
                    .onClick(() => {
                      this.addProviderHeaderEntry()
                    })
                  }
                }
                .height(32)
                .clip(false)

                Blank()
              }
              .width('100%')

              ForEach(this.providerCustomHeaderEntries, (entry: ProviderHeaderEntry, index: number) => {
                Column({ space: 10 }) {
                  Row({ space: 8 }) {
                    Text(`${pickLocalizedText('请求头 ', 'Header ')}${index + 1}`)
                      .font(getSettingsTypography().itemTitle)
                      .fontColor(getAppUiState().themeTextPrimary)
                      .layoutWeight(1)

                    if (this.isSensitiveProviderHeaderName(entry.name)) {
                      Text($r('app.string.provider_custom_header_sensitive'))
                        .fontSize(10.5)
                        .fontWeight(FontWeight.Medium)
                        .fontColor('#D97757')
                        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                        .borderRadius(999)
                        .backgroundColor(this.isDarkMode ? '#4A2D1A' : '#FFF1E8')
                    }

                    Stack({ alignContent: Alignment.TopStart }) {
                      ImmersiveButtonSurface({
                        materialFactory: () => (createAppImmersiveMaterial({
                          materialColor: Color.Transparent,
                          applyShadow: false,
                          interactive: true,
                          lightEffect: { color: undefined }
                        })),
                        fallbackShadow: false,
                        cornerRadius: 14
                      }) {
                        Button($r('app.string.delete'), { type: ButtonType.Capsule, stateEffect: false })
                          .height(28)
                          .fontSize(11.5)
                          .fontWeight(FontWeight.Medium)
                          .padding({ left: 10, right: 10 })
                          .backgroundColor(Color.Transparent)
                          .fontColor($r('app.color.status_error'))
                          .onClick(() => {
                            this.removeProviderHeaderEntry(entry.id)
                          })
                      }
                    }
                    .height(28)
                    .clip(false)
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)

                  Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                    Text($r('app.string.provider_custom_header_name'))
                      .font(getSettingsTypography().fieldLabel)
                      .fontColor($r('app.color.text_secondary'))
                      .width('100%')

                    ImmersiveFieldSurface({ cornerRadius: 14 }) {
                      TextInput({ text: entry.name, placeholder: $r('app.string.provider_custom_header_name_placeholder') })
                        .width('100%')
                        .backgroundColor(Color.Transparent)
                        .onChange((value: string) => {
                          this.updateProviderHeaderEntryName(entry.id, value)
                        })
                        .fontSize(14)
                        .height(44)
                        .borderRadius(14)
                        .padding({ left: 14, right: 14 })
                    }
                  }
                  .width('100%')

                  Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                    Text($r('app.string.provider_custom_header_value'))
                      .font(getSettingsTypography().fieldLabel)
                      .fontColor($r('app.color.text_secondary'))
                      .width('100%')

                    if (this.isSensitiveProviderHeaderName(entry.name)) {
                      ImmersiveFieldSurface({ cornerRadius: 14 }) {
                        TextInput({ text: entry.value, placeholder: $r('app.string.provider_custom_header_value_placeholder') })
                          .width('100%')
                          .backgroundColor(Color.Transparent)
                          .onChange((value: string) => {
                            this.updateProviderHeaderEntryValue(entry.id, value)
                          })
                          .type(InputType.Password)
                          .enableAutoFill(false)
                          .fontSize(14)
                          .height(44)
                          .borderRadius(14)
                          .padding({ left: 14, right: 14 })
                      }
                    } else {
                      ImmersiveFieldSurface({ cornerRadius: 14 }) {
                        TextInput({ text: entry.value, placeholder: $r('app.string.provider_custom_header_value_placeholder') })
                          .width('100%')
                          .backgroundColor(Color.Transparent)
                          .onChange((value: string) => {
                            this.updateProviderHeaderEntryValue(entry.id, value)
                          })
                          .fontSize(14)
                          .height(44)
                          .borderRadius(14)
                          .padding({ left: 14, right: 14 })
                      }
                    }
                  }
                  .width('100%')
                }
                .width('100%')
                .padding(14)
                .borderRadius(16)
                .backgroundColor(this.getDetailSubtleFillColor())
                .border({ width: 1, color: this.getDetailNeutralBorderColor() })
              }, (entry: ProviderHeaderEntry) => entry.id)
            }
          }
          .width('100%')

          Divider()
            .color(this.getDetailNeutralDividerColor())

          this.BalanceConfigSection()
        }
        .width('100%')
        .padding(16)
        .borderRadius(LIST_MATERIAL_CARD_RADIUS)
        .backgroundColor(Color.Transparent)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4 })
  }

  // 余额查询配置区
  @Builder
  BalanceConfigSection() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text($r('app.string.balance_config_title'))
          .font(getSettingsTypography().itemTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Toggle({ type: ToggleType.Switch, isOn: this.balanceConfig.enabled })
          .selectedColor(this.themePrimary)
          .systemMaterial(createAppImmersiveMaterial())
          .switchPointColor(Color.White)
          .onChange((isOn: boolean) => {
            this.updateBalanceEnabled(isOn)
          })
      }
      .width('100%')

      if (this.balanceConfig.enabled) {
        this.BalanceInput($r('app.string.balance_config_url'),
          $r('app.string.balance_config_url_placeholder'), this.balanceConfig.url, 'url')
        this.BalanceInput($r('app.string.balance_config_api_path'),
          $r('app.string.balance_config_api_path_placeholder'), this.balanceConfig.apiPath, 'apiPath')
        this.BalanceInput($r('app.string.balance_config_balance_path'),
          $r('app.string.balance_config_balance_path_placeholder'), this.balanceConfig.balanceJsonPath, 'balanceJsonPath')
        this.BalanceInput($r('app.string.balance_config_currency_path'),
          $r('app.string.balance_config_currency_path_placeholder'), this.balanceConfig.currencyJsonPath, 'currencyJsonPath')
        this.BalanceInput($r('app.string.balance_config_currency'),
          $r('app.string.balance_config_currency_placeholder'), this.balanceConfig.currency, 'currency')
        this.BalanceInput($r('app.string.balance_config_display_format'),
          $r('app.string.balance_config_display_format_placeholder'), this.balanceConfig.displayFormat ?? '', 'displayFormat')

        Text($r('app.string.balance_config_display_format_hint'))
          .fontSize(11.5)
          .lineHeight(16)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .margin({ top: -4 })

        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Text($r('app.string.balance_config_headers_title'))
              .font(getSettingsTypography().fieldLabel)
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Stack({ alignContent: Alignment.TopStart }) {
              ImmersiveButtonSurface({
                materialFactory: () => (createAppImmersiveMaterial({
                  materialColor: this.themePrimary,
                  applyShadow: false,
                  interactive: true,
                  lightEffect: { color: undefined }
                })),
                fallbackShadow: false,
                cornerRadius: 15
              }) {
                Button({ type: ButtonType.Capsule, stateEffect: false }) {
                  Row({ space: 4 }) {
                    SymbolGlyph($r('sys.symbol.plus'))
                      .fontSize(12.5)
                      .fontColor([Color.White])
                    Text($r('app.string.balance_config_headers_add'))
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(Color.White)
                  }
                }
                .height(30)
                .padding({ left: 12, right: 12 })
                .backgroundColor(Color.Transparent)
                .borderRadius(15)
                .onClick(() => {
                  this.addBalanceHeaderEntry()
                })
              }
            }
            .height(30)
            .clip(false)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text($r('app.string.balance_config_headers_hint'))
            .fontSize(11.5)
            .lineHeight(16)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')

          ForEach(this.balanceHeaderEntries, (entry: ProviderHeaderEntry, index: number) => {
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                Text(`${pickLocalizedText('查询请求头 ', 'Query Header ')}${index + 1}`)
                  .font(getSettingsTypography().itemTitle)
                  .fontColor(getAppUiState().themeTextPrimary)
                  .layoutWeight(1)

                if (this.shouldMaskBalanceHeaderValue(entry)) {
                  Text($r('app.string.provider_custom_header_sensitive'))
                    .fontSize(10.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#D97757')
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .borderRadius(999)
                    .backgroundColor(this.isDarkMode ? '#4A2D1A' : '#FFF1E8')
                }

                Stack({ alignContent: Alignment.TopStart }) {
                  ImmersiveButtonSurface({
                    materialFactory: () => (createAppImmersiveMaterial({
                      materialColor: Color.Transparent,
                      applyShadow: false,
                      interactive: true,
                      lightEffect: { color: undefined }
                    })),
                    fallbackShadow: false,
                    cornerRadius: 14
                  }) {
                    Button($r('app.string.delete'), { type: ButtonType.Capsule, stateEffect: false })
                      .height(28)
                      .fontSize(11.5)
                      .fontWeight(FontWeight.Medium)
                      .padding({ left: 10, right: 10 })
                      .backgroundColor(Color.Transparent)
                      .fontColor($r('app.color.status_error'))
                      .onClick(() => {
                        this.removeBalanceHeaderEntry(entry.id)
                      })
                  }
                }
                .height(28)
                .clip(false)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                Text($r('app.string.provider_custom_header_name'))
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')

                ImmersiveFieldSurface({ cornerRadius: 14 }) {
                  TextInput({
                    text: entry.name,
                    placeholder: pickLocalizedText('如 api-key、Authorization、User-Agent', 'e.g. api-key, Authorization, User-Agent')
                  })
                    .width('100%')
                    .backgroundColor(Color.Transparent)
                    .onChange((value: string) => {
                      this.updateBalanceHeaderEntryName(entry.id, value)
                    })
                    .fontSize(14)
                    .height(44)
                    .borderRadius(14)
                    .padding({ left: 14, right: 14 })
                }
              }
              .width('100%')

              Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
                Text($r('app.string.provider_custom_header_value'))
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')

                if (this.shouldMaskBalanceHeaderValue(entry)) {
                  ImmersiveFieldSurface({ cornerRadius: 14 }) {
                    TextInput({
                      text: entry.value,
                      placeholder: pickLocalizedText('如 {{apiKey}} 或 Bearer {{apiKey}}', 'e.g. {{apiKey}} or Bearer {{apiKey}}')
                    })
                      .width('100%')
                      .backgroundColor(Color.Transparent)
                      .onChange((value: string) => {
                        this.updateBalanceHeaderEntryValue(entry.id, value)
                      })
                      .type(InputType.Password)
                      .enableAutoFill(false)
                      .fontSize(14)
                      .height(44)
                      .borderRadius(14)
                      .padding({ left: 14, right: 14 })
                  }
                } else {
                  ImmersiveFieldSurface({ cornerRadius: 14 }) {
                    TextInput({
                      text: entry.value,
                      placeholder: pickLocalizedText('如 {{apiKey}} 或 Bearer {{apiKey}}', 'e.g. {{apiKey}} or Bearer {{apiKey}}')
                    })
                      .width('100%')
                      .backgroundColor(Color.Transparent)
                      .onChange((value: string) => {
                        this.updateBalanceHeaderEntryValue(entry.id, value)
                      })
                      .fontSize(14)
                      .height(44)
                      .borderRadius(14)
                      .padding({ left: 14, right: 14 })
                  }
                }
              }
              .width('100%')
            }
            .width('100%')
            .padding(14)
            .borderRadius(16)
            .backgroundColor(this.getDetailSubtleFillColor())
            .border({ width: 1, color: this.getDetailNeutralBorderColor() })
          }, (entry: ProviderHeaderEntry) => entry.id)
        }
        .width('100%')
        .padding({ top: 4 })
      }
    }
    .width('100%')
  }

// 单个余额配置输入项；field 指定写入 balanceConfig 的哪个字段
@Builder
BalanceInput(label: Resource, placeholder: Resource, value: string, field: string) {
  Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
    Text(label)
      .font(getSettingsTypography().fieldLabel)
      .fontColor($r('app.color.text_secondary'))
      .width('100%')

    ImmersiveFieldSurface({ cornerRadius: 14 }) {
      TextInput({ text: value, placeholder: placeholder })
        .width('100%')
        .backgroundColor(Color.Transparent)
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .borderRadius(14)
        .height(44)
        .padding({ left: 12, right: 12 })
        .onChange((v: string) => {
          this.updateBalanceField(field, v)
        })
    }
  }
  .width('100%')
}

  @Builder
  ModelsCard() {
    Column() {
      // 双行操作栏：第一行标题+数量+全开全关，第二行等宽「添加模型 / 获取模型」，避免英文及大字体溢出
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            Text($r('app.string.provider_models_manage'))
              .font(getSettingsTypography().sectionTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)

            Text(`${this.provider?.models.length ?? 0}`)
              .fontSize(11.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_tertiary'))
              .fontFeature('tnum')
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(9)
              .backgroundColor(this.getDetailSubtleFillColor())
          }
          .layoutWeight(1)
          .alignItems(VerticalAlign.Center)

          // 一键开关按钮
          if (this.provider !== null && this.provider.models.length > 0) {
            Stack({ alignContent: Alignment.TopStart }) {
              ImmersiveButtonSurface({
                materialFactory: () => (createAppImmersiveMaterial({
                  materialColor: this.isAllModelsEnabled() ? Color.Transparent : this.themePrimaryLight,
                  applyShadow: false,
                  interactive: true,
                  lightEffect: { color: undefined }
                })),
                fallbackShadow: false,
                cornerRadius: 16
              }) {
                Button({ type: ButtonType.Capsule, stateEffect: false }) {
                  Row({ space: 4 }) {
                    SymbolGlyph(this.isAllModelsEnabled() ? $r('sys.symbol.xmark_circle') : $r('sys.symbol.checkmark_circle'))
                      .fontSize(13.5)
                      .fontColor([this.isAllModelsEnabled() ? $r('app.color.text_secondary') : this.themePrimary])
                      .symbolEffect(new ReplaceSymbolEffect(EffectScope.WHOLE), this.toggleAllEffectTrigger)
                    Text(this.isAllModelsEnabled() ? $r('app.string.provider_disable_all') : $r('app.string.provider_enable_all'))
                      .fontSize(12.5)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.isAllModelsEnabled() ? $r('app.color.text_secondary') : this.themePrimary)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .alignItems(VerticalAlign.Center)
                }
                .height(32)
                .padding({ left: 11, right: 11 })
                .backgroundColor(Color.Transparent)
                .borderRadius(16)
                .onClick(() => {
                  this.toggleAllEffectTrigger++
                  if (this.isAllModelsEnabled()) {
                    this.disableAllModels()
                  } else {
                    this.enableAllModels()
                  }
                })
              }
            }
            .height(32)
            .clip(false)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        // 第二行：手动添加模型 + 获取模型（等宽胶囊，中英文零溢出）
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.TopStart }) {
            ImmersiveButtonSurface({
              materialFactory: () => (createAppImmersiveMaterial({
                materialColor: Color.Transparent,
                applyShadow: false,
                interactive: true,
                lightEffect: { color: undefined }
              })),
              fallbackShadow: false,
              cornerRadius: 18
            }) {
              Button({ type: ButtonType.Capsule, stateEffect: false }) {
                Row({ space: 5 }) {
                  SymbolGlyph($r('sys.symbol.plus'))
                    .fontSize(14)
                    .fontColor([this.showAddModelInput ? this.themePrimary : $r('app.color.text_primary')])
                  Text(pickLocalizedText('添加模型', 'Add Model'))
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.showAddModelInput ? this.themePrimary : $r('app.color.text_primary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .justifyContent(FlexAlign.Center)
                .alignItems(VerticalAlign.Center)
                .width('100%')
              }
              .width('100%')
              .height(36)
              .padding({ left: 12, right: 12 })
              .backgroundColor(this.showAddModelInput ? this.themePrimaryLight : Color.Transparent)
              .borderRadius(18)
              .onClick(() => {
                this.setShowAddModelInput(!this.showAddModelInput)
              })
            }
          }
          .layoutWeight(1)
          .height(36)
          .clip(false)

          Stack({ alignContent: Alignment.TopStart }) {
            ImmersiveButtonSurface({
              materialFactory: () => (createAppImmersiveMaterial({
                materialColor: this.themePrimary,
                applyShadow: false,
                interactive: true,
                lightEffect: { color: undefined }
              })),
              fallbackShadow: false,
              cornerRadius: 18
            }) {
              Button({ type: ButtonType.Capsule, stateEffect: false }) {
                Row({ space: 5 }) {
                  if (this.isFetchingModels) {
                    LoadingProgress()
                      .width(14)
                      .height(14)
                      .color(Color.White)
                  } else {
                    SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                      .fontSize(14)
                      .fontColor([Color.White])
                  }
                  Text(this.isFetchingModels ? $r('app.string.provider_fetching') : $r('app.string.provider_fetch_models'))
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Color.White)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .justifyContent(FlexAlign.Center)
                .alignItems(VerticalAlign.Center)
                .width('100%')
              }
              .width('100%')
              .height(36)
              .padding({ left: 12, right: 12 })
              .backgroundColor(Color.Transparent)
              .borderRadius(18)
              .enabled(!this.isFetchingModels)
              .onClick(() => {
                this.fetchModels()
              })
            }
          }
          .layoutWeight(1)
          .height(36)
          .enabled(!this.isFetchingModels)
          .opacity(this.isFetchingModels ? 0.65 : 1)
          .clip(false)
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 6 })

      // 搜索框
      ModelFilterSearchField({
        value: this.searchKeywords,
        onChange: (value: string): void => {
          this.searchKeywords = value
          this.buildModelGroups()
        }
      })

      // 手动添加模型输入行
      if (this.showAddModelInput) {
        Row({ space: 8 }) {
          ImmersiveFieldSurface({ cornerRadius: MODEL_FILTER_SEARCH_RADIUS, layoutWeightValue: 1 }) {
            TextInput({ text: this.addModelIdText, placeholder: $r('app.string.provider_add_model_placeholder') })
              .width('100%')
              .backgroundColor(Color.Transparent)
              .height(MODEL_FILTER_SEARCH_HEIGHT)
              .fontSize(14)
              .borderRadius(MODEL_FILTER_SEARCH_RADIUS)
              .onChange((value: string) => {
                this.addModelIdText = value
              })
              .onSubmit(() => {
                this.addManualModel()
              })
          }

          InteractiveMaterialButton({
            surfaceWidth: MODEL_FILTER_SEARCH_HEIGHT,
            surfaceHeight: MODEL_FILTER_SEARCH_HEIGHT,
            cornerRadius: MODEL_FILTER_SEARCH_RADIUS,
            buttonType: ButtonType.Circle,
            materialColor: this.themePrimaryLight,
            accessibilityLabel: pickLocalizedText('添加模型', 'Add model'),
            onActivate: (): void => {
              this.addManualModel()
            }
          }) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(16)
              .fontColor([this.themePrimary])
          }

          InteractiveMaterialButton({
            surfaceWidth: MODEL_FILTER_SEARCH_HEIGHT,
            surfaceHeight: MODEL_FILTER_SEARCH_HEIGHT,
            cornerRadius: MODEL_FILTER_SEARCH_RADIUS,
            buttonType: ButtonType.Circle,
            accessibilityLabel: $r('app.string.cancel'),
            onActivate: (): void => {
              this.setShowAddModelInput(false)
              this.getUIContext().getFocusController().clearFocus()
            }
          }) {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(16)
              .fontColor([$r('app.color.text_tertiary')])
          }
        }
        .width('100%')
        .padding({
          left: MODEL_FILTER_SEARCH_HORIZONTAL_INSET,
          right: MODEL_FILTER_SEARCH_HORIZONTAL_INSET,
          top: 8
        })
        .alignItems(VerticalAlign.Center)
        .clip(false)
        .transition(TransitionEffect.asymmetric(
          TransitionEffect.OPACITY
            .combine(TransitionEffect.translate({ y: -12 }))
            .combine(TransitionEffect.scale({ x: 0.98, y: 0.95 }))
            .animation({ curve: curves.springMotion(0.32, 0.85) }),
          TransitionEffect.OPACITY
            .combine(TransitionEffect.translate({ y: -10 }))
            .combine(TransitionEffect.scale({ x: 0.98, y: 0.95 }))
            .animation({ duration: 180, curve: Curve.EaseIn })
        ))
      }

      // 模型分组列表
      if (this.modelRenderRows.length > 0) {
        List({ scroller: this.pageModelListScroller }) {
          Repeat<ProviderModelRenderRow>(this.modelRenderRows)
            .each((ri: RepeatItem<ProviderModelRenderRow>) => {
              if (ri.item.type === ProviderModelRenderRowType.GROUP_HEADER) {
                ListItem() {
                  Row() {
                    Row() {
                      SymbolGlyph($r('sys.symbol.chevron_right'))
                        .fontSize(14)
                        .fontColor([$r('app.color.text_tertiary')])
                        .rotate({ angle: (ri.item.groupIndex < this.modelGroups.length &&
                          this.modelGroups[ri.item.groupIndex].isExpanded) ? 90 : 0 })
                        .animation({ duration: 200 })

                      Text(ri.item.groupName)
                        .font(getSettingsTypography().sectionTitle)
                        .fontColor(getAppUiState().themeTextPrimary)
                        .margin({ left: 8 })

                      Text(` (${ri.item.groupCount})`)
                        .fontSize(12)
                        .fontColor($r('app.color.text_secondary'))
                    }
                    .layoutWeight(1)
                    .onClick(() => {
                      this.toggleGroupExpansion(ri.item.groupIndex)
                    })

                    Button() {
                      SymbolGlyph(this.isGroupAllEnabled(ri.item.groupIndex)
                        ? $r('sys.symbol.xmark_circle')
                        : $r('sys.symbol.checkmark_circle'))
                        .fontSize(16)
                        .fontColor([this.isGroupAllEnabled(ri.item.groupIndex)
                          ? $r('app.color.text_tertiary')
                          : this.themePrimary])
                    }
                    .type(ButtonType.Circle)
                    .width(32)
                    .height(32)
                    .backgroundColor(Color.Transparent)
                    .onClick(() => {
                      if (this.isGroupAllEnabled(ri.item.groupIndex)) {
                        this.disableGroupModels(ri.item.groupIndex)
                      } else {
                        this.enableGroupModels(ri.item.groupIndex)
                      }
                    })
                  }
                  .width('100%')
                  .height(44)
                  .padding({ left: 16, right: 8 })
                }
              } else if (ri.item.model !== null) {
                ListItem() {
                  ModelItemCard({
                    model: ri.item.model,
                    showDivider: ri.item.showDivider,
                    providerId: this.provider?.id ?? '',
                    onToggle: (modelId: string, isOn: boolean) => {
                      this.updateModelEnabled(modelId, isOn)
                    },
                    onEdit: () => {
                      this.openModelEditSheet(ri.item.model!)
                    }
                  })
                }
                .swipeAction({
                  end: {
                    builder: () => {
                      this.DeleteButton(ri.item.model!)
                    }
                  }
                })
              }
            })
            .key((row: ProviderModelRenderRow) => row.key)
            .virtualScroll({ totalCount: this.modelRenderRows.length })

          ListItem() {
            Column().height(this.getModelsListBottomSpacerHeight())
          }
        }
        .width('100%')
        .layoutWeight(1)
        .margin({ top: 8 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .cachedCount(this.getModelListCachedCount())
      } else if (this.provider !== null && this.provider.models.length === 0) {
        // 无模型提示
        Column() {
          SymbolGlyph($r('sys.symbol.square_stack_3d'))
            .fontSize(40)
            .fontColor([$r('app.color.text_tertiary')])

          Text($r('app.string.provider_no_models'))
            .font(getSettingsTypography().itemTitle)
            .width('100%')
            .textAlign(TextAlign.Center)
            .fontColor(getAppUiState().themeTextPrimary)
            .margin({ top: 12 })

          Text($r('app.string.provider_no_models_hint'))
            .font(getSettingsTypography().subtitle)
            .width('100%')
            .textAlign(TextAlign.Center)
            .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
            .fontColor($r('app.color.text_caption'))
            .margin({ top: 4 })
        }
        .width('100%')
        .padding({ top: 40, bottom: 40 })
      } else {
        // 搜索无结果
        Column() {
          Text($r('app.string.provider_models_not_found'))
            .font(getSettingsTypography().itemTitle)
            .width('100%')
            .textAlign(TextAlign.Center)
            .fontColor(getAppUiState().themeTextPrimary)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 40, bottom: 40 })
      }

    }
    .width('100%')
    .height('100%')
    .padding({ top: 4 })
  }


  @Builder
  UnifiedSheetBuilder() {
    if (this.activeSheet === 'edit' && this.editingModel !== null) {
      ModelEditSheet({
        model: this.editingModel,
        provider: this.provider,
        onSave: async (draft: ModelInfoExtendedJson): Promise<void> => {
          await this.saveModelEdit(draft)
        },
        onCancel: () => {
          this.cancelModelEdit()
        },
        onAdvancedExpandedChange: (expanded: boolean): void => {
          this.isModelEditAdvancedExpanded = expanded
        }
      })
    } else if (this.activeSheet === 'picker' && this.provider !== null) {
      ModelPickerSheetHost({
        availableModels: this.fetchedModels,
        existingModels: this.provider.models,
        providerId: this.provider.id,
        onConfirm: (selectedIds: string[]) => {
          this.saveSelectedModels(selectedIds)
        },
        onCancel: () => {
          this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
            this.showSheet = false
            this.activeSheet = 'none'
          })
        }
      })
    } else {
      // 默认分支：提供背景色占位，避免关闭动画时黑屏
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(getAppUiState().themeBackground)
    }
  }

  @Builder
  DeleteButton(model: ModelInfo) {
    Row() {
      Stack({ alignContent: Alignment.TopStart }) {
        ImmersiveButtonSurface({
          materialFactory: () => (createAppImmersiveMaterial({
            materialColor: '#EF4444',
            applyShadow: false,
            interactive: true,
            lightEffect: { color: undefined }
          })),
          fallbackShadow: false,
          cornerRadius: 14
        }) {
          Button({ type: ButtonType.Normal, stateEffect: false }) {
            SymbolGlyph($r('sys.symbol.trash'))
              .fontSize(18)
              .fontColor([Color.White])
          }
          .width(56)
          .height(48)
          .backgroundColor(Color.Transparent)
          .borderRadius(14)
          .onClick(() => {
            this.deleteModel(model)
          })
        }
      }
      .width(56)
      .height(48)
      .clip(false)
    }
    .padding({ left: 8, right: 8 })
    .height(56)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  IconEditSheetBuilder() {
    ProviderIconEditSheet({
      provider: this.provider,
      initialIconType: this.provider !== null ? this.provider.iconType : ProviderIconType.TEXT,
      initialTextIcon: this.provider !== null ? this.provider.textIcon : '',
      initialTextIconBgColor: this.provider !== null ? this.provider.textIconBgColor : '',
      initialCustomImagePath: this.provider !== null ? this.provider.customImagePath : '',
      onSave: (config: ProviderIconEditConfig) => {
        this.applyIconConfig(config)
      },
      onResetToPreset: () => {
        this.resetToPresetIcon()
      },
      onClose: () => {
        this.showTextIconEditor = false
      }
    })
  }

  // ========== 图标编辑相关方法 ==========

  // 打开图标编辑器
  private openIconEditor(): void {
    if (this.provider === null) {
      return
    }
    this.showTextIconEditor = true
  }

  // 应用图标编辑器返回的配置
  private async applyIconConfig(config: ProviderIconEditConfig): Promise<void> {
    if (this.provider === null) {
      return
    }
    this.provider.iconType = config.iconType as ProviderIconType
    this.provider.textIcon = config.textIcon
    this.provider.textIconBgColor = config.textIconBgColor
    this.provider.customImagePath = config.customImagePath
    // 切到自定义图标后清空预设 SVG 路径，避免回退渲染时仍然命中预设资源
    if (config.iconType !== ProviderIconType.SVG) {
      this.provider.iconPath = ''
    }
    await this.saveCurrentProvider()
    this.showProviderToast($r('app.string.provider_icon_updated'))
  }

  // 重置为预设图标
  private async resetToPresetIcon(): Promise<void> {
    if (this.provider === null) {
      return
    }
    if (!applyPresetIconDefaults(this.provider, this.provider.id)) {
      // 非预设服务商：用名称生成默认文字图标
      this.provider.iconType = ProviderIconType.TEXT
      this.provider.iconPath = ''
      this.provider.customImagePath = ''
      const config = generateDefaultTextIcon(this.provider.name)
      this.provider.textIcon = config.text
      this.provider.textIconBgColor = config.bgColor
    }
    await this.saveCurrentProvider()
    this.showProviderToast($r('app.string.provider_default_icon_reset'))
    this.showTextIconEditor = false
  }
}

@ComponentV2
export struct ProviderDetailSheet {
  @Param providerId: string = ''
  @Param isCreateMode: boolean = false
  @Param closeOnSave: boolean = true
  @Param closeOnModelsSelected: boolean = false
  @Event onClose: () => void = () => {}
  @Event onProviderChanged: (providerId: string, isCreateMode: boolean) => void = (_providerId: string, _isCreateMode: boolean) => {}

  build() {
    Column() {
      ProviderDetailPanel({
        providerId: this.providerId,
        isCreateMode: this.isCreateMode,
        closeOnSave: this.closeOnSave,
        closeOnModelsSelected: this.closeOnModelsSelected,
        presentationMode: ProviderDetailPresentationMode.SHEET,
        onClose: () => {
          this.onClose()
        },
        onProviderChanged: (providerId: string, isCreateMode: boolean) => {
          this.onProviderChanged(providerId, isCreateMode)
        }
      })
    }
    .width('100%')
    .height('100%')
  }
}

export function tryHandleProviderDetailInternalBack(): boolean {
  if (providerDetailInternalBackHandler === null) {
    return false
  }
  return providerDetailInternalBackHandler()
}

@ComponentV2
export struct ModelItemCard {
  @Param model: ModelInfo = new ModelInfo('', '')
  @Param showDivider: boolean = false
  @Param providerId: string = ''
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  @Event onToggle: (modelId: string, isEnabled: boolean) => void = (_modelId: string, _isEnabled: boolean): void => {}
  @Event onEdit: () => void = () => {}

  private getModelIconRenderData(): ModelIconRenderData {
    return buildModelIconRenderData(this.model.id, this.providerId, this.model.name)
  }

  @Builder
  CapabilityIcon(icon: string) {
    SymbolGlyph($r(icon))
      .fontSize(12)
      .fontColor([$r('app.color.text_tertiary')])
      .margin({ right: 6 })
  }

  private iconRenderData(): ModelIconRenderData {
    return this.getModelIconRenderData()
  }

  build() {
    Column() {
      Row() {
        // 模型图标
        Column() {
          if (this.iconRenderData().hasIcon()) {
            if (this.iconRenderData().isRawfile()) {
              Image($rawfile(this.iconRenderData().resourcePath))
                .width(20)
                .height(20)
                .objectFit(ImageFit.Contain)
            } else {
              Image(this.iconRenderData().resourcePath)
                .width(20)
                .height(20)
                .objectFit(ImageFit.Contain)
            }
          } else {
            SymbolGlyph($r('sys.symbol.ai_edit'))
              .fontSize(16)
              .fontColor([$r('app.color.text_tertiary')])
          }
        }
        .width(32)
        .height(32)
        .borderRadius(8)
        .backgroundColor($r('app.color.model_icon_bg'))
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)

        // 模型信息
        Column() {
          Text(this.model.name)
            .font(getSettingsTypography().itemTitle)
            .fontColor(this.model.isEnabled ? getAppUiState().themeTextPrimary : $r('app.color.text_tertiary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          // 模型能力图标
          Row() {
            if (this.model.capabilities.supportsReasoning) {
              this.CapabilityIcon('sys.symbol.AI_deep_thinking')
            }
            if (this.model.capabilities.supportsVision) {
              this.CapabilityIcon('sys.symbol.ohos_photo')
            }
            if (this.model.capabilities.supportsDocuments) {
              this.CapabilityIcon('sys.symbol.pdf_doc')
            }
            if (this.model.capabilities.supportsTools) {
              this.CapabilityIcon('sys.symbol.wrench_and_screwdriver')
            }
            if (this.model.capabilities.supportsWebSearch) {
              this.CapabilityIcon('sys.symbol.ohos_wifi')
            }
          }
          .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .margin({ left: 10 })

        // 启用开关
        Toggle({ type: ToggleType.Switch, isOn: this.model.isEnabled })
          .selectedColor(this.themePrimary)
          .width(44)
          .height(24)
          .systemMaterial(createAppImmersiveMaterial())
          .switchPointColor(Color.White)
          .onChange((isOn: boolean) => {
            this.onToggle(this.model.id, isOn)
          })

        // 设置按钮
        Button() {
          SymbolGlyph($r('sys.symbol.gearshape'))
            .fontSize(16)
            .fontColor([$r('app.color.text_tertiary')])
        }
        .type(ButtonType.Circle)
        .width(32)
        .height(32)
        .backgroundColor(Color.Transparent)
        .margin({ left: 8 })
        .onClick(() => {
          this.onEdit()
        })
      }
      .width('100%')
      .constraintSize({ minHeight: 56 })
      .padding(14)
      .borderRadius(12)

      if (this.showDivider) {
        Divider()
          .color(getAppUiState().isDarkMode ? '#1AFFFFFF' : '#10000000')
          .margin({ left: 56, right: 16 })
      }
    }
  }
}
