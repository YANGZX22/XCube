import { catalogReasoningLevels, CatalogReasoning } from './ModelCatalogReasoning'
import { isKnownReasoningModelId, normalizeRoutedModelId, resolveReasoningRequestStrategyWithOverride,
  ReasoningRequestStrategy, usesReasoningBudget } from './ProviderCompatibilityRegistry'
import { http } from '@kit.NetworkKit'
import { ApiStyle, ModelProvider, ModelInfo, InputMode, OutputMode, OpenAITransport } from '../models/ChatModels'
import { PreferenceKeys, getPreferencesService, DEFAULT_MODELS_DEV_BASE_URL } from './PreferencesService'

// models.dev 单个模型的数据结构
interface ModelsDevModalities {
  input: string[]
  output: string[]
}

interface ModelsDevLimit {
  context: number
  output: number
}

interface ModelsDevEntry {
  id: string
  name: string
  family: string
  reasoning?: boolean
  tool_call?: boolean
  capabilities?: ModelsDevCapabilities
  api?: Record<string, ModelsDevApi>
  modalities: ModelsDevModalities
  limit: ModelsDevLimit
}

interface ModelsDevCapabilities {
  reasoning?: CatalogReasoning
  tools?: ModelsDevTools
}

interface ModelsDevTools {
  supported: boolean
}

interface ModelsDevApi {
  base_url?: string
  capabilities?: ModelsDevCapabilities
}

const PROVIDER_ALIASES: Record<string, string> = {
  'gemini': 'google', 'kimi': 'moonshotai', 'kimi_coding_plan': 'moonshotai', 'moonshot': 'moonshotai',
  'mimo': 'xiaomi', 'mimo_token_plan': 'xiaomi', 'qwen': 'alibaba',
  'zhipu': 'zhipuai', 'glm_coding_plan': 'zhipuai', 'grok': 'xai'
}

// models.dev 供应商结构
interface ModelsDevProvider {
  id: string
  models: Record<string, ModelsDevEntry>
}

// models.dev 顶层结构：供应商 ID → 供应商对象
type ModelsDevData = Record<string, ModelsDevProvider>

// 模型能力匹配服务（单例）
export class ModelCapabilityMatcher {
  private static instance: ModelCapabilityMatcher | null = null
  // 扁平化缓存：模型 ID → 模型条目
  private cache: Map<string, ModelsDevEntry> = new Map()
  // 小写索引：模型 ID 小写 → 原始模型 ID（用于大小写不敏感回退匹配）
  private lowerCaseIndex: Map<string, string> = new Map()
  private scopedModels: Map<string, Map<string, ModelsDevEntry>> = new Map()
  private providersByUrl: Map<string, string> = new Map()
  private retryAfter: number = 0
  private cacheRoot: string = ''
  private cacheTimestamp: number = 0
  private readonly CACHE_TTL: number = 24 * 60 * 60 * 1000 // 24h
  private fetchPromise: Promise<boolean> | null = null

  private constructor() {
  }

  static getInstance(): ModelCapabilityMatcher {
    if (ModelCapabilityMatcher.instance === null) {
      ModelCapabilityMatcher.instance = new ModelCapabilityMatcher()
    }
    return ModelCapabilityMatcher.instance
  }

  // Network access finishes before mutating a provider's current model objects.
  applyModelCapabilities(model: ModelInfo, provider: ModelProvider, useCatalog: boolean): boolean {
    const fallback = this.applyKnownCapabilityFallback(model)
    if (!useCatalog) return fallback
    const scoped = this.findProviderEntry(provider, model.id)
    const entry = scoped ?? this.findEntry(model.id)
    if (!entry) return fallback
    this.applyEntry(model, entry)
    this.applyCatalogReasoning(model, provider, scoped)
    return true
  }

  // 确保缓存已加载
  private async ensureCache(): Promise<boolean> {
    const prefs = getPreferencesService()
    const baseUrl = await prefs.getString(PreferenceKeys.MODELS_DEV_BASE_URL, DEFAULT_MODELS_DEV_BASE_URL)
    const root = baseUrl.trim().replace(/\/+$/, '')
    if (this.fetchPromise !== null) {
      const result = await this.fetchPromise
      return this.cacheRoot === root ? result : this.ensureCache()
    }
    if (this.cacheRoot === root) {
      if (this.isCacheLoaded()) return true
      if (Date.now() < this.retryAfter) return false
    }
    this.cacheRoot = root
    this.cacheTimestamp = 0
    this.fetchPromise = this.fetchAndBuildCache(root)
    const result = await this.fetchPromise
    this.retryAfter = result ? 0 : Date.now() + 60000
    this.fetchPromise = null
    return result
  }

  private async fetchAndBuildCache(root: string): Promise<boolean> {
    try {
      // Older mirrors expose only the v1 catalog.
      const data = await this.readCatalog(root + '/experimental/v2.0/api.json') ?? await this.readCatalog(root + '/api.json')
      if (data === undefined) return false
      this.cache.clear()
      this.lowerCaseIndex.clear()
      this.scopedModels.clear()
      this.providersByUrl.clear()

      // 扁平化各供应商的模型数据；图标匹配由 LobeIconResolver 独立负责。
      const providerKeys = Object.keys(data)
      for (let i = 0; i < providerKeys.length; i++) {
        const providerKey = providerKeys[i]
        const provider = data[providerKey]
        if (provider.models === undefined || provider.models === null) {
          continue
        }
        const scoped = new Map<string, ModelsDevEntry>()
        this.scopedModels.set(providerKey.toLowerCase(), scoped)
        const modelKeys = Object.keys(provider.models)
        for (let j = 0; j < modelKeys.length; j++) {
          const raw = provider.models[modelKeys[j]]
          if (typeof raw?.id !== 'string') continue
          // Keep only fields used for matching, rather than retaining pricing and the full API specs.
          const entry: ModelsDevEntry = {
            id: raw.id, name: raw.name, family: raw.family, reasoning: raw.reasoning,
            tool_call: raw.capabilities?.tools?.supported ?? raw.tool_call, modalities: raw.modalities,
            limit: raw.limit, capabilities: { reasoning: raw.capabilities?.reasoning }
          }
          for (const key of raw.api ? Object.keys(raw.api) : []) {
            const api = raw.api![key]
            if (api.base_url) this.providersByUrl.set(api.base_url.toLowerCase().replace(/\/+$/, ''), providerKey)
            if (api.capabilities?.reasoning !== undefined) {
              if (!entry.api) entry.api = {}
              entry.api[key] = { capabilities: { reasoning: api.capabilities.reasoning } }
            }
          }
          scoped.set(entry.id.toLowerCase(), entry)
          // 构建模型缓存：优先保留有 family 信息的条目
          const existing = this.cache.get(entry.id)
          if (existing === undefined ||
            (existing.family === undefined || existing.family === '') &&
            (entry.family !== undefined && entry.family !== '')) {
            this.cache.set(entry.id, entry)
            this.lowerCaseIndex.set(entry.id.toLowerCase(), entry.id)
          } else if (this.lowerCaseIndex.get(entry.id.toLowerCase()) === undefined) {
            this.lowerCaseIndex.set(entry.id.toLowerCase(), entry.id)
          }
        }
      }

      this.cacheTimestamp = Date.now()
      console.info('ModelCapabilityMatcher', `Cache built: ${this.cache.size} models`)
      return true
    } catch (error) {
      console.warn('ModelCapabilityMatcher', `Fetch failed: ${JSON.stringify(error)}`)
      return false
    }
  }

  private async readCatalog(url: string): Promise<ModelsDevData | undefined> {
    const request = http.createHttp()
    try {
      const response = await request.request(url, {
        method: http.RequestMethod.GET, connectTimeout: 10000, readTimeout: 30000, maxLimit: 32 * 1024 * 1024
      })
      if (response.responseCode !== 200 || typeof response.result !== 'string') return undefined
      const data = JSON.parse(response.result) as ModelsDevData
      return data && Object.keys(data).some(key => data[key]?.models !== undefined) ? data : undefined
    } catch (e) {
      return undefined
    } finally {
      request.destroy()
    }
  }

  private findProviderEntry(provider: ModelProvider, modelId: string): ModelsDevEntry | undefined {
    const id = modelId.trim().toLowerCase()
    const providerId = provider.id.toLowerCase()
    const url = provider.baseUrl.toLowerCase().replace(/\/+$/, '')
    const scopes = [PROVIDER_ALIASES[providerId] ?? providerId, this.providersByUrl.get(url) ?? '']
    if (id.includes('/')) scopes.push(id.substring(0, id.indexOf('/')))
    for (const scope of scopes) {
      const models = this.scopedModels.get(scope)
      const match = models?.get(id) ?? models?.get(normalizeRoutedModelId(id))
      if (match !== undefined) return match
    }
    return undefined
  }

  private applyCatalogReasoning(model: ModelInfo, provider: ModelProvider, entry?: ModelsDevEntry): boolean {
    if (!entry) return false
    const api = provider.apiStyle === ApiStyle.GOOGLE ? 'generate-content' : provider.apiStyle === ApiStyle.ANTHROPIC ?
      'messages' : provider.openaiTransport === OpenAITransport.RESPONSES ? 'responses' : 'chat-completions'
    const strategy = resolveReasoningRequestStrategyWithOverride({ providerId: provider.id, apiStyle: provider.apiStyle,
      baseUrl: provider.baseUrl, openaiTransport: provider.openaiTransport }, model.id, model.reasoningStrategyOverride, true)
    const acceptsBudget = usesReasoningBudget(strategy) || strategy === ReasoningRequestStrategy.OPENROUTER_REASONING ||
      provider.apiStyle === ApiStyle.GOOGLE || provider.apiStyle === ApiStyle.ANTHROPIC
    const levels = catalogReasoningLevels(entry.capabilities?.reasoning, entry.api?.[api]?.capabilities?.reasoning, acceptsBudget)
    if (levels === undefined) return false
    const saved = model.capabilities.catalogReasoningEfforts
    if (model.capabilities.supportsReasoning && levels.length === saved.length && levels.every((level, i) => level === saved[i])) {
      return false
    }
    model.capabilities.catalogReasoningEfforts = levels
    model.capabilities.supportsReasoning = true
    return true
  }

  async loadModelReasoning(provider: ModelProvider, model: ModelInfo): Promise<boolean> {
    if (!await this.loadCache()) return false
    this.applyCachedModelReasoning(provider, model)
    return true
  }

  applyCachedModelReasoning(provider: ModelProvider, model: ModelInfo): boolean {
    return this.isCacheLoaded() && this.applyCatalogReasoning(model, provider, this.findProviderEntry(provider, model.id))
  }

  // 通过小写索引查找缓存条目（大小写不敏感回退）
  private getCaseInsensitive(key: string): ModelsDevEntry | null {
    const originalId = this.lowerCaseIndex.get(key.toLowerCase())
    if (originalId !== undefined) {
      const entry = this.cache.get(originalId)
      if (entry !== undefined) {
        return entry
      }
    }
    return null
  }

  // 按优先级查找匹配的模型条目
  private findEntry(modelId: string): ModelsDevEntry | null {
    // 1. 精确匹配
    const exact = this.cache.get(modelId)
    if (exact !== undefined) {
      return exact
    }

    // 2. 去供应商前缀：取最后一个 / 后的内容，兼容聚合商多层路径
    //    如 deepseek-ai/deepseek-v3.2 → deepseek-v3.2
    const slashIndex = modelId.lastIndexOf('/')
    if (slashIndex >= 0) {
      const stripped = modelId.substring(slashIndex + 1)
      const found = this.cache.get(stripped)
      if (found !== undefined) {
        return found
      }
    }

    // 3. 去日期后缀：gpt-4o-2024-08-06 → gpt-4o
    const baseId = slashIndex >= 0 ? modelId.substring(slashIndex + 1) : modelId
    const datePattern = new RegExp('-\\d{4}[-]?\\d{0,2}[-]?\\d{0,2}$')
    const dateMatch = baseId.match(datePattern)
    if (dateMatch !== null) {
      const withoutDate = baseId.substring(0, dateMatch.index!)
      if (withoutDate.length > 0) {
        const found = this.cache.get(withoutDate)
        if (found !== undefined) {
          return found
        }
      }
    }

    // 4. 大小写不敏感回退：minimax-m2.1 → MiniMax-M2.1
    const ci1 = this.getCaseInsensitive(modelId)
    if (ci1 !== null) {
      return ci1
    }
    if (slashIndex >= 0) {
      const stripped = modelId.substring(slashIndex + 1)
      const ci2 = this.getCaseInsensitive(stripped)
      if (ci2 !== null) {
        return ci2
      }
    }
    if (dateMatch !== null) {
      const withoutDate = baseId.substring(0, dateMatch.index!)
      if (withoutDate.length > 0) {
        const ci3 = this.getCaseInsensitive(withoutDate)
        if (ci3 !== null) {
          return ci3
        }
      }
    }

    // 5. 最长前缀匹配：逐步去除末尾 -suffix 段，兼容中转站/聚合商附加后缀
    //    如 GPT-5.1-Xhigh → GPT-5.1, deepseek-r1-free → deepseek-r1
    let prefixCandidate = baseId
    let dashIdx = prefixCandidate.lastIndexOf('-')
    while (dashIdx > 0) {
      prefixCandidate = prefixCandidate.substring(0, dashIdx)
      const found = this.cache.get(prefixCandidate)
      if (found !== undefined) {
        return found
      }
      const ci = this.getCaseInsensitive(prefixCandidate)
      if (ci !== null) {
        return ci
      }
      dashIdx = prefixCandidate.lastIndexOf('-')
    }

    return null
  }

  // 将 models.dev 条目的能力映射到 ModelInfo
  private applyEntry(model: ModelInfo, entry: ModelsDevEntry): void {
    // tool_call → supportsTools
    if (entry.tool_call) {
      model.capabilities.supportsTools = true
    }
    // reasoning → supportsReasoning
    if (entry.capabilities?.reasoning?.supported ?? entry.reasoning) {
      model.capabilities.supportsReasoning = true
    }
    // modalities.input 含 "image" → supportsVision + inputMode
    if (entry.modalities !== undefined && entry.modalities !== null &&
      entry.modalities.input !== undefined && entry.modalities.input !== null) {
      for (let i = 0; i < entry.modalities.input.length; i++) {
        if ((entry.modalities.input[i] === 'image' || entry.modalities.input[i].startsWith('image/'))) {
          model.capabilities.supportsVision = true
          model.inputMode = InputMode.VISION
          break
        }
      }
    }
    // modalities.output 含 "image" → outputMode = IMAGE
    if (entry.modalities !== undefined && entry.modalities !== null &&
      entry.modalities.output !== undefined && entry.modalities.output !== null) {
      for (let i = 0; i < entry.modalities.output.length; i++) {
        if ((entry.modalities.output[i] === 'image' || entry.modalities.output[i].startsWith('image/'))) {
          model.outputMode = OutputMode.IMAGE
          break
        }
      }
    }
    // limit.context → contextLength
    if (entry.limit !== undefined && entry.limit !== null &&
      entry.limit.context > 0) {
      model.contextLength = entry.limit.context
    }
    // limit.output → 最大输出预算；上下文安全输入预算会据此预留空间。
    if (model.parameters.enabled && entry.limit !== undefined && entry.limit !== null && entry.limit.output > 0) {
      model.parameters.maxTokens = entry.limit.output
    }
  }

  private applyKnownCapabilityFallback(model: ModelInfo): boolean {
    const id = model.id.trim().toLowerCase()
    let changed = false

    if (isKnownReasoningModelId(id)) {
      if (!model.capabilities.supportsReasoning) {
        model.capabilities.supportsReasoning = true
        changed = true
      }
    }

    if (id.includes('deepseek-v4')) {
      if (!model.capabilities.supportsTools) {
        model.capabilities.supportsTools = true
        changed = true
      }
      if (!model.capabilities.supportsReasoning) {
        model.capabilities.supportsReasoning = true
        changed = true
      }
    }

    if (id.includes('claude-opus-4-7')) {
      if (!model.capabilities.supportsTools) {
        model.capabilities.supportsTools = true
        changed = true
      }
      if (!model.capabilities.supportsReasoning) {
        model.capabilities.supportsReasoning = true
        changed = true
      }
      if (!model.capabilities.supportsVision) {
        model.capabilities.supportsVision = true
        model.inputMode = InputMode.VISION
        changed = true
      }
    }

    return changed
  }

  // 主动加载缓存（供外部调用）
  async loadCache(): Promise<boolean> {
    const enabled = await getPreferencesService().getBoolean(PreferenceKeys.MODELS_DEV_ENABLED, true)
    return enabled && await this.ensureCache()
  }

  // 判断缓存是否已加载
  isCacheLoaded(): boolean {
    return this.cache.size > 0 && (Date.now() - this.cacheTimestamp) < this.CACHE_TTL
  }
}
