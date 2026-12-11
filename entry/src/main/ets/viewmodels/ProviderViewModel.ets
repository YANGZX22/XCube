import { getDatabaseService, DatabaseService, ProviderConfig } from '../services/DatabaseService'
import { ModelCapabilityMatcher } from '../services/ModelCapabilityMatcher'
import { getAIApiService, AIApiService, AIApiConfig, applyModelRequestSettings, ModelsListResult, AIApiResult } from '../services/AIApiService'
import {
  ModelProvider,
  ModelInfo,
  ProviderType,
  ApiStyle,
  OpenAITransport,
  ModelCapabilities,
  ModelParameters,
  ModelType,
  InputMode,
  OutputMode,
  ModelCapabilitiesJson,
  ModelParametersJson,
  BillingTimePeriod,
  BillingTimePeriodJson,
  ProviderIconType,
  normalizeProviderCategory
} from '../models/ChatModels'
import {
  getPresetProviderIconPath,
  isPresetProvider,
  getEffectiveApiKey,
  getPresetProviderById,
  getAutoInitializedPresetProviders,
  isPresetProviderApiKeyRequired,
  getPresetProviderCategory,
  applyPresetIconDefaults,
  getPresetProviderLogoUrl
} from '../config/PresetProviders'
import {
  CompatibilityProviderInfo,
  ModelDiscoveryStrategy,
  resolveProviderCompatibilityProfile
} from '../services/ProviderCompatibilityRegistry'

// 服务商状态管理 - 单例模式
export class ProviderViewModel {
  private static instance: ProviderViewModel | null = null
  private databaseService: DatabaseService
  private aiApiService: AIApiService
  // 缓存供应商列表
  private cachedProviders: ModelProvider[] = []

  private constructor() {
    this.databaseService = getDatabaseService()
    this.aiApiService = getAIApiService()
  }

  static getInstance(): ProviderViewModel {
    if (ProviderViewModel.instance === null) {
      ProviderViewModel.instance = new ProviderViewModel()
    }
    return ProviderViewModel.instance
  }

  // 获取所有已保存的服务商配置（只返回启用的供应商，用于模型选择器）
  async loadProviders(): Promise<ModelProvider[]> {
    const configs = await this.databaseService.getAllProviders()
    const providers: ModelProvider[] = []

    for (let i = 0; i < configs.length; i++) {
      const config = configs[i]
      // 只加载启用的供应商
      if (!config.isEnabled) {
        continue
      }
      const provider = this.configToProvider(config)
      providers.push(provider)
    }

    this.cachedProviders = providers
    return providers
  }

  // 获取所有已保存的服务商配置（包括禁用的，用于模型管理页面）
  async loadAllProviders(): Promise<ModelProvider[]> {
    const configs = await this.databaseService.getAllProviders()
    const providers: ModelProvider[] = []

    for (let i = 0; i < configs.length; i++) {
      const config = configs[i]
      const provider = this.configToProvider(config)
      providers.push(provider)
    }

    this.cachedProviders = providers
    return providers
  }

  // 根据 ID 获取供应商（从缓存中获取）
  getProviderById(providerId: string): ModelProvider | null {
    for (let i = 0; i < this.cachedProviders.length; i++) {
      if (this.cachedProviders[i].id === providerId) {
        return this.cachedProviders[i]
      }
    }
    return null
  }

  // 异步根据 ID 获取供应商（从数据库加载后获取）
  async getProviderByIdAsync(providerId: string): Promise<ModelProvider | null> {
    // 先尝试从缓存获取
    const cached = this.getProviderById(providerId)
    if (cached !== null) {
      return cached
    }
    // 如果缓存为空，重新加载
    await this.loadAllProviders()
    return this.getProviderById(providerId)
  }

  // 保存服务商配置（同时同步内存缓存）
  async saveProvider(provider: ModelProvider, insertAtFront: boolean = false): Promise<void> {
    await this.databaseService.saveProvider(provider, insertAtFront)
    // 同步缓存：就地更新已有条目，或追加新条目
    let found = false
    for (let i = 0; i < this.cachedProviders.length; i++) {
      if (this.cachedProviders[i].id === provider.id) {
        this.syncProviderProperties(this.cachedProviders[i], provider)
        found = true
        break
      }
    }
    if (!found) {
      if (insertAtFront) {
        this.cachedProviders.unshift(provider)
      } else {
        this.cachedProviders.push(provider)
      }
    }
  }

  // 删除服务商配置（同时同步内存缓存）
  async deleteProvider(providerId: string): Promise<void> {
    await this.databaseService.deleteProvider(providerId)
    const newCache: ModelProvider[] = []
    for (let i = 0; i < this.cachedProviders.length; i++) {
      if (this.cachedProviders[i].id !== providerId) {
        newCache.push(this.cachedProviders[i])
      }
    }
    this.cachedProviders = newCache
  }

  // 更新服务商启用状态（同时同步内存缓存）
  async updateProviderEnabled(providerId: string, isEnabled: boolean): Promise<void> {
    await this.databaseService.updateProviderEnabled(providerId, isEnabled)
    for (let i = 0; i < this.cachedProviders.length; i++) {
      if (this.cachedProviders[i].id === providerId) {
        this.cachedProviders[i].isConnected = isEnabled
        break
      }
    }
  }

  // 保存供应商排序顺序
  async saveProvidersOrder(providerIds: string[]): Promise<void> {
    await this.databaseService.updateProvidersOrder(providerIds)
    // 同步缓存排序：按 providerIds 顺序重排 cachedProviders
    const sorted: ModelProvider[] = []
    for (let i = 0; i < providerIds.length; i++) {
      for (let j = 0; j < this.cachedProviders.length; j++) {
        if (this.cachedProviders[j].id === providerIds[i]) {
          sorted.push(this.cachedProviders[j])
          break
        }
      }
    }
    // 追加不在 providerIds 中的项（防止遗漏）
    for (let j = 0; j < this.cachedProviders.length; j++) {
      let found = false
      for (let i = 0; i < providerIds.length; i++) {
        if (providerIds[i] === this.cachedProviders[j].id) {
          found = true
          break
        }
      }
      if (!found) {
        sorted.push(this.cachedProviders[j])
      }
    }
    this.cachedProviders = sorted
  }

  // 获取缓存的服务商列表（不访问数据库，用于快速同步 UI）
  getCachedProviders(): ModelProvider[] {
    return this.cachedProviders
  }

  // 同步 provider 的所有属性（从 source 复制到 target）
  syncProviderProperties(target: ModelProvider, source: ModelProvider): void {
    target.name = source.name
    target.isConnected = source.isConnected
    target.apiKey = source.apiKey
    target.requiresApiKey = source.requiresApiKey
    target.baseUrl = source.baseUrl
    target.apiPath = source.apiPath
    target.openaiTransport = source.openaiTransport
    target.customHeadersJson = source.customHeadersJson
    target.apiStyle = source.apiStyle
    target.type = source.type
    target.models = source.models
    target.iconType = source.iconType
    target.iconPath = source.iconPath
    target.textIcon = source.textIcon
    target.textIconBgColor = source.textIconBgColor
    target.customImagePath = source.customImagePath
    target.brandColor = source.brandColor
    target.isPreset = source.isPreset
    target.iconSymbol = source.iconSymbol
    target.balanceConfigJson = source.balanceConfigJson
    target.category = source.category
  }

  // 测试服务商连接
  async testConnection(provider: ModelProvider): Promise<AIApiResult> {
    const config = this.providerToApiConfig(provider)
    let testModelId = this.getPreferredModelId(provider)

    if (testModelId === '') {
      const modelsResult = await this.aiApiService.getModels(config)
      if (!modelsResult.success) {
        return {
          success: false,
          content: '',
          errorMessage: modelsResult.errorMessage,
          usage: null,
          reasoningContent: ''
        }
      }
      if (modelsResult.models.length === 0) {
        return {
          success: false,
          content: '',
          errorMessage: '请先添加一个模型后再测试连接',
          usage: null,
          reasoningContent: ''
        }
      }
      testModelId = this.selectConnectionTestModel(provider, modelsResult.models)
    }

    applyModelRequestSettings(config, provider.models.find(model => model.id === testModelId))
    return await this.aiApiService.testConnection(config, testModelId)
  }

  // 获取服务商的模型列表
  async refreshModels(provider: ModelProvider): Promise<ModelsListResult> {
    const config = this.providerToApiConfig(provider)
    const modelsResult = await this.aiApiService.getModels(config)
    if (!modelsResult.success || !this.shouldVerifyStaticModelCatalog(provider) || modelsResult.models.length === 0) {
      return modelsResult
    }

    const testModelId = this.selectConnectionTestModel(provider, modelsResult.models)
    if (testModelId === '') {
      return modelsResult
    }

    applyModelRequestSettings(config, provider.models.find(model => model.id === testModelId))
    const testResult = await this.aiApiService.testConnection(config, testModelId)
    if (!testResult.success) {
      return {
        success: false,
        models: [],
        errorMessage: testResult.errorMessage
      }
    }

    return modelsResult
  }

  // 将 ProviderConfig 转换为 ModelProvider
  private configToProvider(config: ProviderConfig): ModelProvider {
    const providerType = this.stringToProviderType(config.type)
    const apiStyle = this.stringToApiStyle(config.apiStyle)
    const provider = new ModelProvider(
      config.id,
      config.name,
      providerType,
      config.iconSymbol,
      this.getProviderBrandColor(providerType),
      config.baseUrl,
      apiStyle
    )
    provider.apiKey = config.apiKey
    provider.requiresApiKey = (providerType === ProviderType.OLLAMA || providerType === ProviderType.LMSTUDIO) ?
      false : config.requiresApiKey
    provider.isConnected = config.isEnabled

    // 设置新字段
    provider.isPreset = config.isPreset || isPresetProvider(config.id)
    provider.iconPath = config.iconPath !== '' ? config.iconPath : getPresetProviderIconPath(config.id)
    provider.apiPath = config.apiPath !== undefined ? config.apiPath : ''
    provider.openaiTransport = config.openaiTransport === OpenAITransport.RESPONSES
      ? OpenAITransport.RESPONSES
      : OpenAITransport.CHAT_COMPLETIONS
    provider.customHeadersJson = config.customHeadersJson !== undefined ? config.customHeadersJson : ''
    provider.balanceConfigJson = config.balanceConfigJson !== undefined ? config.balanceConfigJson : ''
    provider.category = provider.isPreset
      ? getPresetProviderCategory(config.id)
      : normalizeProviderCategory(config.category)

    // 设置图标类型相关字段
    provider.iconType = (config.iconType !== undefined && config.iconType !== '') ? config.iconType as ProviderIconType : ProviderIconType.SVG
    provider.textIcon = config.textIcon !== undefined ? config.textIcon : ''
    provider.textIconBgColor = config.textIconBgColor !== undefined ? config.textIconBgColor : ''
    provider.customImagePath = config.customImagePath !== undefined ? config.customImagePath : ''

    // 自动迁移：预设服务商使用 LobeHub Icons + 文字兜底；保留用户自定义图标
    if (provider.isPreset) {
      const preset = getPresetProviderById(config.id)
      if (preset !== null) {
        // 判断用户是否手动改过图标：
        // - image 类型且 customImagePath 既不是当前 LobeHub 图标，也不是旧版 models.dev 默认图标 → 用户自定义图片
        // - text 类型且 textIcon 与预设不同 → 用户自定义文字
        const presetLogoUrl = getPresetProviderLogoUrl(preset.id)
        const isLegacyPresetLogo = provider.customImagePath.startsWith('https://models.dev/logos/')
        const isUserCustomImage = provider.iconType === ProviderIconType.IMAGE
          && provider.customImagePath !== ''
          && provider.customImagePath !== presetLogoUrl
          && !isLegacyPresetLogo
        const savedTextIcon: string = config.textIcon !== undefined ? config.textIcon : ''
        const isUserCustomText = provider.iconType === ProviderIconType.TEXT
          && savedTextIcon !== '' && savedTextIcon !== preset.textIcon

        if (!isUserCustomImage && !isUserCustomText) {
          applyPresetIconDefaults(provider, preset.id)
        } else {
          provider.iconPath = ''
        }
      }
    }

    // 解析模型列表
    if (config.modelsJson !== undefined && config.modelsJson !== null && config.modelsJson !== '') {
      console.info('ProviderViewModel', `Parsing models for ${config.name}: ${config.modelsJson}`)
      try {
        const modelsArray: ModelData[] = JSON.parse(config.modelsJson) as ModelData[]

        for (let i = 0; i < modelsArray.length; i++) {
          const modelObj = modelsArray[i]
          const shouldEnable = modelObj.isEnabled !== undefined ? modelObj.isEnabled : true
          const modelInfo = new ModelInfo(
            modelObj.id,
            modelObj.name,
            modelObj.contextLength,
            shouldEnable,
            modelObj.isRecommended
          )

          // 恢复扩展字段
          if (modelObj.modelType !== undefined) {
            modelInfo.modelType = modelObj.modelType === 'embedding' ? ModelType.EMBEDDING : ModelType.CHAT
          }
          if (modelObj.inputMode !== undefined) {
            modelInfo.inputMode = modelObj.inputMode === 'vision' ? InputMode.VISION : InputMode.TEXT
          }
          if (modelObj.outputMode !== undefined) {
            modelInfo.outputMode = modelObj.outputMode === 'image' ? OutputMode.IMAGE : OutputMode.TEXT
          }
          if (modelObj.capabilities !== undefined) {
            modelInfo.capabilities = ModelCapabilities.fromJson(modelObj.capabilities)
          }
          if (modelObj.parameters !== undefined) {
            modelInfo.parameters = ModelParameters.fromJson(modelObj.parameters)
          }
          if (modelObj.reasoningStrategyOverride !== undefined) {
            modelInfo.reasoningStrategyOverride = modelObj.reasoningStrategyOverride
          }
          if (modelObj.billingEnabled !== undefined) {
            modelInfo.billingEnabled = modelObj.billingEnabled
          }
          if (modelObj.billingCurrency !== undefined && modelObj.billingCurrency.trim() !== '') {
            modelInfo.billingCurrency = modelObj.billingCurrency.trim().toUpperCase()
          }
          if (modelObj.inputPricePerMillion !== undefined && Number.isFinite(modelObj.inputPricePerMillion)) {
            modelInfo.inputPricePerMillion = Math.max(0, modelObj.inputPricePerMillion)
          }
          if (modelObj.outputPricePerMillion !== undefined && Number.isFinite(modelObj.outputPricePerMillion)) {
            modelInfo.outputPricePerMillion = Math.max(0, modelObj.outputPricePerMillion)
          }
          if (modelObj.billingCacheHitEnabled !== undefined) {
            modelInfo.billingCacheHitEnabled = modelObj.billingCacheHitEnabled
          }
          if (modelObj.cacheReadPricePerMillion !== undefined && Number.isFinite(modelObj.cacheReadPricePerMillion)) {
            modelInfo.cacheReadPricePerMillion = Math.max(0, modelObj.cacheReadPricePerMillion)
          }
          if (modelObj.billingTimeOfUseEnabled !== undefined) {
            modelInfo.billingTimeOfUseEnabled = modelObj.billingTimeOfUseEnabled
          }
          if (modelObj.billingRestDayOffPeakEnabled !== undefined) {
            modelInfo.billingRestDayOffPeakEnabled = modelObj.billingRestDayOffPeakEnabled
          }
          if (modelObj.billingPeakPeriods !== undefined && modelObj.billingPeakPeriods.length > 0) {
            const periods: BillingTimePeriod[] = []
            const count = Math.min(3, modelObj.billingPeakPeriods.length)
            for (let j = 0; j < count; j++) {
              periods.push(BillingTimePeriod.fromJson(modelObj.billingPeakPeriods[j]))
            }
            modelInfo.billingPeakPeriods = periods
          } else if (modelObj.billingPeakStartMinutes !== undefined &&
            modelObj.billingPeakEndMinutes !== undefined) {
            modelInfo.billingPeakPeriods = [new BillingTimePeriod(
              modelObj.billingPeakStartMinutes,
              modelObj.billingPeakEndMinutes
            )]
          }
          if (modelObj.billingPeakInputPricePerMillion !== undefined &&
            Number.isFinite(modelObj.billingPeakInputPricePerMillion)) {
            modelInfo.billingPeakInputPricePerMillion = Math.max(0, modelObj.billingPeakInputPricePerMillion)
          }
          if (modelObj.billingPeakOutputPricePerMillion !== undefined &&
            Number.isFinite(modelObj.billingPeakOutputPricePerMillion)) {
            modelInfo.billingPeakOutputPricePerMillion = Math.max(0, modelObj.billingPeakOutputPricePerMillion)
          }
          if (modelObj.billingPeakCacheReadPricePerMillion !== undefined &&
            Number.isFinite(modelObj.billingPeakCacheReadPricePerMillion)) {
            modelInfo.billingPeakCacheReadPricePerMillion = Math.max(
              0,
              modelObj.billingPeakCacheReadPricePerMillion
            )
          }
          if (modelObj.billingOffPeakInputPricePerMillion !== undefined &&
            Number.isFinite(modelObj.billingOffPeakInputPricePerMillion)) {
            modelInfo.billingOffPeakInputPricePerMillion = Math.max(0, modelObj.billingOffPeakInputPricePerMillion)
          }
          if (modelObj.billingOffPeakOutputPricePerMillion !== undefined &&
            Number.isFinite(modelObj.billingOffPeakOutputPricePerMillion)) {
            modelInfo.billingOffPeakOutputPricePerMillion = Math.max(0, modelObj.billingOffPeakOutputPricePerMillion)
          }
          if (modelObj.billingOffPeakCacheReadPricePerMillion !== undefined &&
            Number.isFinite(modelObj.billingOffPeakCacheReadPricePerMillion)) {
            modelInfo.billingOffPeakCacheReadPricePerMillion = Math.max(
              0,
              modelObj.billingOffPeakCacheReadPricePerMillion
            )
          }

          ModelCapabilityMatcher.getInstance().applyCachedModelReasoning(provider, modelInfo)
          provider.models.push(modelInfo)
        }
      } catch (error) {
        console.error('ProviderViewModel', `Failed to parse models JSON: ${JSON.stringify(error)}`)
      }
    } else {
      // 确保 models 属性被初始化为空数组
      provider.models = []
    }

    return provider
  }

  // 将 ModelProvider 转换为 AIApiConfig
  private providerToApiConfig(provider: ModelProvider): AIApiConfig {
    return {
      providerId: provider.id,
      providerType: provider.type,
      apiStyle: provider.apiStyle,
      apiKey: getEffectiveApiKey(provider.id, provider.apiKey),
      baseUrl: provider.baseUrl,
      apiPath: provider.apiPath || undefined,
      openaiTransport: provider.openaiTransport,
      customHeadersJson: provider.customHeadersJson || undefined  // 传递自定义请求头
    }
  }

  // 字符串转换为 ProviderType
  private stringToProviderType(typeStr: string): ProviderType {
    if (typeStr === 'openai') {
      return ProviderType.OPENAI
    } else if (typeStr === 'anthropic') {
      return ProviderType.ANTHROPIC
    } else if (typeStr === 'azure') {
      return ProviderType.AZURE
    } else if (typeStr === 'deepseek') {
      return ProviderType.DEEPSEEK
    } else if (typeStr === 'ollama') {
      return ProviderType.OLLAMA
    } else if (typeStr === 'lmstudio') {
      return ProviderType.LMSTUDIO
    } else if (typeStr === 'custom') {
      return ProviderType.CUSTOM
    }
    return ProviderType.OPENAI
  }

  // 字符串转换为 ApiStyle
  private stringToApiStyle(styleStr: string): ApiStyle {
    if (styleStr === 'openai') {
      return ApiStyle.OPENAI
    } else if (styleStr === 'anthropic') {
      return ApiStyle.ANTHROPIC
    } else if (styleStr === 'google') {
      return ApiStyle.GOOGLE
    }
    return ApiStyle.OPENAI
  }

  // 获取服务商品牌颜色
  private getProviderBrandColor(type: ProviderType): Resource {
    if (type === ProviderType.OPENAI) {
      return $r('app.color.brand_openai')
    } else if (type === ProviderType.ANTHROPIC) {
      return $r('app.color.brand_anthropic')
    } else if (type === ProviderType.AZURE) {
      return $r('app.color.brand_azure')
    } else if (type === ProviderType.DEEPSEEK) {
      return $r('app.color.brand_deepseek')
    }
    return $r('app.color.primary')
  }

  private isNonChatTestModelId(modelId: string): boolean {
    const normalized = modelId.trim().toLowerCase()
    return normalized.includes('embedding') ||
      normalized.includes('rerank') ||
      normalized.includes('tts') ||
      normalized.includes('asr') ||
      normalized.includes('speech') ||
      normalized.includes('audio') ||
      normalized.includes('whisper') ||
      normalized.includes('transcribe') ||
      normalized.includes('ocr') ||
      normalized.includes('image') ||
      normalized.includes('video') ||
      normalized.includes('diffusion') ||
      normalized.includes('voice') ||
      normalized.includes('clone')
  }

  // 获取测试连接的优先模型（优先选择常规对话模型，避开 ASR / TTS / Embedding 等专用模型）
  private getPreferredModelId(provider: ModelProvider): string {
    for (let i = 0; i < provider.models.length; i++) {
      const model = provider.models[i]
      if (model.isEnabled && !this.isNonChatTestModelId(model.id)) {
        return model.id
      }
    }
    for (let i = 0; i < provider.models.length; i++) {
      if (!this.isNonChatTestModelId(provider.models[i].id)) {
        return provider.models[i].id
      }
    }
    for (let i = 0; i < provider.models.length; i++) {
      if (provider.models[i].isEnabled) {
        return provider.models[i].id
      }
    }
    if (provider.models.length > 0) {
      return provider.models[0].id
    }
    return ''
  }

  private toCompatibilityInfo(provider: ModelProvider): CompatibilityProviderInfo {
    return {
      providerId: provider.id,
      baseUrl: provider.baseUrl,
      apiStyle: provider.apiStyle
    }
  }

  private selectConnectionTestModel(provider: ModelProvider, modelIds: string[]): string {
    if (modelIds.length === 0) {
      return ''
    }

    const compatibilityProfile = resolveProviderCompatibilityProfile(this.toCompatibilityInfo(provider))
    if (compatibilityProfile.modelDiscoveryStrategy === ModelDiscoveryStrategy.STATIC_CATALOG) {
      return modelIds[0]
    }

    const preferredKeywords = this.getPreferredConnectionModelKeywords(provider.apiStyle)
    for (let i = 0; i < modelIds.length; i++) {
      const modelId = modelIds[i]
      const normalizedModelId = modelId.toLowerCase()
      for (let j = 0; j < preferredKeywords.length; j++) {
        if (normalizedModelId.includes(preferredKeywords[j])) {
          return modelId
        }
      }
    }

    for (let i = 0; i < modelIds.length; i++) {
      if (!this.isNonChatTestModelId(modelIds[i])) {
        return modelIds[i]
      }
    }

    return modelIds[0]
  }

  private shouldVerifyStaticModelCatalog(provider: ModelProvider): boolean {
    const compatibilityProfile = resolveProviderCompatibilityProfile(this.toCompatibilityInfo(provider))
    return compatibilityProfile.modelDiscoveryStrategy === ModelDiscoveryStrategy.STATIC_CATALOG
  }

  private getPreferredConnectionModelKeywords(apiStyle: ApiStyle): string[] {
    if (apiStyle === ApiStyle.OPENAI) {
      return ['gpt', 'chat']
    }
    if (apiStyle === ApiStyle.ANTHROPIC) {
      return ['claude']
    }
    if (apiStyle === ApiStyle.GOOGLE) {
      return ['gemini']
    }
    return []
  }

  // 获取默认的服务商列表（用于首次启动）
  getDefaultProviders(): ModelProvider[] {
    // 返回默认的硅基流动服务商
    const providers: ModelProvider[] = []

    // 添加硅基流动（内置 API Key，开箱即用）
    const siliconflow = new ModelProvider(
      'siliconflow',
      '硅基流动',
      ProviderType.CUSTOM,
      'message',
      $r('app.color.brand_custom'),
      'https://api.siliconflow.cn/v1',
      ApiStyle.OPENAI
    )
    siliconflow.apiKey = ''  // 使用预设 API Key
    siliconflow.requiresApiKey = isPresetProviderApiKeyRequired(siliconflow.id)
    siliconflow.isConnected = true
    siliconflow.isPreset = true
    siliconflow.iconPath = ''
    siliconflow.apiPath = ''
    siliconflow.openaiTransport = OpenAITransport.CHAT_COMPLETIONS
    applyPresetIconDefaults(siliconflow, siliconflow.id)
    providers.push(siliconflow)

    return providers
  }

  // 初始化所有预置服务商（确保预置服务商总是存在）
  async initializeAllPresetProviders(): Promise<void> {
    const existingProviders = await this.databaseService.getAllProviders()

    // 获取已存在的服务商 ID 集合
    const existingIds = new Set<string>()
    for (let i = 0; i < existingProviders.length; i++) {
      existingIds.add(existingProviders[i].id)
    }

    // 修复历史错误 URL
    for (let i = 0; i < existingProviders.length; i++) {
      const p = existingProviders[i]
      if (p.id === 'minimax' && p.baseUrl === 'https://api.minimax.chat/v1') {
        await this.databaseService.updateProviderBaseUrl('minimax', 'https://api.minimaxi.com/v1')
      }
    }

    const presetProviders = getAutoInitializedPresetProviders()
    for (let i = 0; i < presetProviders.length; i++) {
      const preset = presetProviders[i]
      // 如果服务商不存在，则添加
      if (!existingIds.has(preset.id)) {
        const provider = new ModelProvider(
          preset.id,
          preset.name,
          preset.type,
          'message',
          $r('app.color.brand_custom'),
          preset.baseUrl,
          preset.apiStyle
        )
        provider.apiKey = ''
        provider.requiresApiKey = isPresetProviderApiKeyRequired(preset.id)
        provider.isConnected = preset.id === 'siliconflow'  // 仅硅基流动默认启用
        provider.isPreset = true
        provider.iconPath = ''
        provider.apiPath = ''
        provider.openaiTransport = preset.openaiTransport !== undefined ? preset.openaiTransport : OpenAITransport.CHAT_COMPLETIONS
        provider.category = getPresetProviderCategory(preset.id)
        applyPresetIconDefaults(provider, preset.id)
        await this.saveProvider(provider)
      }
    }
  }
}

// 模型数据接口（支持扩展字段）
interface ModelData {
  id: string
  name: string
  contextLength: number
  isEnabled?: boolean
  isRecommended: boolean
  // 扩展字段
  modelType?: string
  inputMode?: string
  outputMode?: string
  capabilities?: ModelCapabilitiesJson
  parameters?: ModelParametersJson
  reasoningStrategyOverride?: string
  billingEnabled?: boolean
  billingCurrency?: string
  inputPricePerMillion?: number
  outputPricePerMillion?: number
  billingCacheHitEnabled?: boolean
  cacheReadPricePerMillion?: number
  billingTimeOfUseEnabled?: boolean
  billingRestDayOffPeakEnabled?: boolean
  billingPeakPeriods?: BillingTimePeriodJson[]
  // 兼容早期单时段配置。
  billingPeakStartMinutes?: number
  billingPeakEndMinutes?: number
  billingPeakInputPricePerMillion?: number
  billingPeakOutputPricePerMillion?: number
  billingPeakCacheReadPricePerMillion?: number
  billingOffPeakInputPricePerMillion?: number
  billingOffPeakOutputPricePerMillion?: number
  billingOffPeakCacheReadPricePerMillion?: number
}

// 导出获取实例方法
export function createProviderViewModel(): ProviderViewModel {
  return ProviderViewModel.getInstance()
}

// 导出单例获取方法
export function getProviderViewModel(): ProviderViewModel {
  return ProviderViewModel.getInstance()
}
