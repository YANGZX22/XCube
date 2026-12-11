/**
 * 服务商余额查询服务
 * 每个服务商可单独配置余额/额度查询（URL/路径/主值与副值JSON路径/展示格式/自定义请求头），
 * 默认复用服务商自身 apiKey 作 Bearer 鉴权，亦支持在自定义请求头中通过 {{apiKey}} 指定鉴权头，固定 GET 请求。
 */
import { ModelProvider, ProviderCategory } from '../models/ChatModels'
import { getHttpService, HttpService, HttpResponse } from './HttpService'
import { safeParseJson } from '../utils/JsonPathUtils'
import {
  BalanceEvalResult,
  evaluateBalanceExpression,
  renderBalanceDisplayTemplate
} from '../utils/BalanceExpressionUtils'
import { normalizeCustomHeaderName, parseCustomHeadersMap } from '../utils/CustomHeaderUtils'

export const DEFAULT_BALANCE_API_PATH = '/user/balance'
export const DEFAULT_BALANCE_JSON_PATH = 'balance_infos[0].total_balance'
export const DEFAULT_BALANCE_CURRENCY_JSON_PATH = 'balance_infos[0].currency'
export const BALANCE_API_KEY_PLACEHOLDER = '{{apiKey}}'

const BALANCE_API_KEY_TEMPLATE_PATTERN: RegExp = /\{\{\s*api[_-]?key\s*\}\}/gi
const BALANCE_AUTH_HEADER_NAMES: string[] = [
  'authorization',
  'api-key',
  'x-api-key',
  'cookie'
]

export function containsBalanceApiKeyTemplate(value: string): boolean {
  BALANCE_API_KEY_TEMPLATE_PATTERN.lastIndex = 0
  return BALANCE_API_KEY_TEMPLATE_PATTERN.test(value)
}

export function interpolateBalanceHeaderValue(value: string, apiKey: string): string {
  BALANCE_API_KEY_TEMPLATE_PATTERN.lastIndex = 0
  return value.replace(BALANCE_API_KEY_TEMPLATE_PATTERN, apiKey.trim()).trim()
}

export function isBalanceAuthHeaderName(name: string): boolean {
  return BALANCE_AUTH_HEADER_NAMES.includes(normalizeCustomHeaderName(name))
}

function hasExplicitUrlPath(rawUrl: string): boolean {
  const trimmed = rawUrl.trim()
  const schemeIndex = trimmed.indexOf('://')
  if (schemeIndex < 0) {
    return false
  }
  const slashIndex = trimmed.indexOf('/', schemeIndex + 3)
  return slashIndex >= 0 && slashIndex < trimmed.length - 1
}

// 余额查询配置（持久化为 ModelProvider.balanceConfigJson）
export interface ProviderBalanceConfig {
  enabled: boolean         // 是否开启余额查询
  url: string              // 查询基址（留空则用服务商 baseUrl）
  apiPath: string          // API 路径，如 /user/balance
  balanceJsonPath: string  // 主值 (x) 的 JSON 路径，如 data.total_balance
  currency: string         // 副值 (y) 固定文本（货币或单位，当 currencyJsonPath 为空或取不到值时用）
  currencyJsonPath: string // 副值 (y) 的 JSON 路径（优先于 currency，可填币种或第二项数值路径）
  displayFormat?: string   // 展示格式模板，支持 {x} 与 {y}（如 "{x} / {y}"、"{x}%"；留空默认 x + y）
  headersJson?: string     // 自定义查询请求头 JSON（支持 {{apiKey}} 占位符）
}

// 单个服务商余额查询结果
export interface BalanceResult {
  providerId: string
  providerName: string
  providerCategory: ProviderCategory
  providerIconType: string
  providerIconPath: string
  providerTextIcon: string
  providerTextIconBgColor: string
  providerCustomImagePath: string
  providerBrandColor: Resource
  loading: boolean
  success: boolean
  balance: string
  currency: string
  displayText: string
  error: string
  updatedAt: number
}

// 默认配置：查询基址留空使用服务商 Base URL，其余字段提供常见余额接口占位。
export function createDefaultBalanceConfig(): ProviderBalanceConfig {
  return {
    enabled: false,
    url: '',
    apiPath: DEFAULT_BALANCE_API_PATH,
    balanceJsonPath: DEFAULT_BALANCE_JSON_PATH,
    currency: '',
    currencyJsonPath: DEFAULT_BALANCE_CURRENCY_JSON_PATH,
    displayFormat: '',
    headersJson: ''
  }
}

export class ProviderBalanceService {
  private static instance: ProviderBalanceService | null = null
  private httpService: HttpService = getHttpService()

  private constructor() {}

  static getInstance(): ProviderBalanceService {
    if (ProviderBalanceService.instance === null) {
      ProviderBalanceService.instance = new ProviderBalanceService()
    }
    return ProviderBalanceService.instance
  }

  // 解析存储的配置 JSON，失败返回 null
  parseConfig(json: string): ProviderBalanceConfig | null {
    if (json === '') {
      return null
    }
    try {
      const obj = JSON.parse(json) as ProviderBalanceConfig
      const defaults = createDefaultBalanceConfig()
      const url = obj.url ?? ''
      const apiPath = obj.apiPath ?? ''
      const balanceJsonPath = obj.balanceJsonPath ?? ''
      const currencyJsonPath = obj.currencyJsonPath ?? ''
      const displayFormat = obj.displayFormat ?? ''
      const resolvedApiPath = apiPath.trim() !== ''
        ? apiPath
        : (hasExplicitUrlPath(url) ? '' : defaults.apiPath)
      const resolvedBalancePath = balanceJsonPath.trim() !== ''
        ? balanceJsonPath
        : (displayFormat.trim() !== '' ? '' : defaults.balanceJsonPath)
      return {
        enabled: obj.enabled === true,
        url: url,
        apiPath: resolvedApiPath,
        balanceJsonPath: resolvedBalancePath,
        currency: obj.currency ?? '',
        currencyJsonPath: obj.currencyJsonPath !== undefined ? currencyJsonPath : defaults.currencyJsonPath,
        displayFormat: displayFormat,
        headersJson: obj.headersJson ?? ''
      }
    } catch (e) {
      console.error('ProviderBalanceService', `parseConfig failed: ${JSON.stringify(e)}`)
      return null
    }
  }

  // 拼接完整请求 URL
  private buildUrl(provider: ModelProvider, config: ProviderBalanceConfig): string {
    let base = config.url.trim() !== '' ? config.url.trim() : provider.baseUrl.trim()
    const path = config.apiPath.trim()
    if (path === '') {
      return base
    }
    // 去掉 base 尾部斜杠 / 补 path 头部斜杠
    if (base.endsWith('/')) {
      base = base.substring(0, base.length - 1)
    }
    if (path.startsWith('/')) {
      return base + path
    }
    return `${base}/${path}`
  }

  // 组装余额查询请求头：合并自定义询问头并展开 {{apiKey}}；未指定自定义鉴权头时默认附带 Bearer 鉴权。
  private buildRequestHeaders(provider: ModelProvider, config: ProviderBalanceConfig): Record<string, string> {
    const headers: Record<string, string> = {
      'Accept': 'application/json',
      'Cache-Control': 'no-cache, no-store',
      'Pragma': 'no-cache'
    }
    const customMap = parseCustomHeadersMap(config.headersJson ?? '')
    const keys = Object.keys(customMap)
    let hasCustomAuthHeader = false
    for (let i = 0; i < keys.length; i++) {
      const name = keys[i].trim()
      if (name === '') {
        continue
      }
      const value = interpolateBalanceHeaderValue(customMap[keys[i]], provider.apiKey)
      if (value === '') {
        continue
      }
      headers[name] = value
      if (isBalanceAuthHeaderName(name)) {
        hasCustomAuthHeader = true
      }
    }
    if (!hasCustomAuthHeader && provider.apiKey.trim() !== '') {
      headers['Authorization'] = `Bearer ${provider.apiKey.trim()}`
    }
    return headers
  }

  private createResult(provider: ModelProvider, loading: boolean = false): BalanceResult {
    return {
      providerId: provider.id,
      providerName: provider.name,
      providerCategory: provider.category,
      providerIconType: provider.iconType,
      providerIconPath: provider.iconPath,
      providerTextIcon: provider.textIcon,
      providerTextIconBgColor: provider.textIconBgColor,
      providerCustomImagePath: provider.customImagePath,
      providerBrandColor: provider.brandColor,
      loading: loading,
      success: false,
      balance: '',
      currency: '',
      displayText: '',
      error: '',
      updatedAt: 0
    }
  }

  // 查询单个服务商余额
  async queryBalance(provider: ModelProvider): Promise<BalanceResult> {
    const result = this.createResult(provider)

    const config = this.parseConfig(provider.balanceConfigJson)
    if (config === null || !config.enabled) {
      result.error = '未开启'
      return result
    }

    const url = this.buildUrl(provider, config)
    if (url === '') {
      result.error = '未配置查询地址'
      return result
    }

    const headers = this.buildRequestHeaders(provider, config)

    try {
      const response: HttpResponse = await this.httpService.get(url, headers, { timeout: 15000 })
      if (!response.success || response.statusCode < 200 || response.statusCode >= 300) {
        result.error = response.errorMessage !== '' ? response.errorMessage : `HTTP ${response.statusCode}`
        return result
      }

      const root = safeParseJson(response.data)
      if (root === null) {
        result.error = '返回非 JSON 数据'
        return result
      }

      const balanceEval: BalanceEvalResult = config.balanceJsonPath.trim() !== ''
        ? evaluateBalanceExpression(root, config.balanceJsonPath)
        : { found: false, text: '', numericValue: null }
      const balance = balanceEval.found ? balanceEval.text : ''

      let currency = ''
      if (config.currencyJsonPath.trim() !== '') {
        const secondaryEval = evaluateBalanceExpression(root, config.currencyJsonPath, {
          primaryValue: balance,
          secondaryValue: ''
        })
        if (secondaryEval.found) {
          currency = secondaryEval.text
        }
      }
      if (currency === '') {
        currency = config.currency.trim()
      }

      const displayFormat = (config.displayFormat ?? '').trim()
      if (displayFormat !== '') {
        const rendered = renderBalanceDisplayTemplate(root, displayFormat, {
          primaryValue: balance,
          secondaryValue: currency
        })
        if (!rendered.resolvedAnyExpression || rendered.text === '') {
          result.error = '未解析到余额（检查 JSON 路径或计算公式）'
          return result
        }
        result.success = true
        result.balance = balance
        result.currency = currency
        result.displayText = rendered.text
        result.updatedAt = Date.now()
        return result
      }

      if (balance === '') {
        result.error = '未解析到余额（检查 JSON 路径或计算公式）'
        return result
      }

      result.success = true
      result.balance = balance
      result.currency = currency
      result.displayText = ''
      result.updatedAt = Date.now()
      return result
    } catch (e) {
      result.error = `查询失败: ${JSON.stringify(e)}`
      return result
    }
  }

  // 查询所有已开启余额查询的服务商，并保持逐项失败隔离。
  async queryAllEnabled(providers: ModelProvider[]): Promise<BalanceResult[]> {
    const results = this.createLoadingResults(providers)
    await this.queryEnabledConcurrently(providers, (result: BalanceResult): void => {
      for (let i = 0; i < results.length; i++) {
        if (results[i].providerId === result.providerId) {
          results[i] = result
          break
        }
      }
    })
    return results
  }

  // 按服务商页面顺序生成固定的加载占位行。
  createLoadingResults(providers: ModelProvider[]): BalanceResult[] {
    const results: BalanceResult[] = []
    for (let i = 0; i < providers.length; i++) {
      const config = this.parseConfig(providers[i].balanceConfigJson)
      if (config !== null && config.enabled) {
        results.push(this.createResult(providers[i], true))
      }
    }
    return results
  }

  // 并行查询并按完成顺序立即回传结果；单个服务商失败不会影响其他请求。
  async queryEnabledConcurrently(providers: ModelProvider[],
    onResult: (result: BalanceResult) => void): Promise<void> {
    const enabled: ModelProvider[] = []
    for (let i = 0; i < providers.length; i++) {
      const config = this.parseConfig(providers[i].balanceConfigJson)
      if (config !== null && config.enabled) {
        enabled.push(providers[i])
      }
    }

    const tasks: Promise<void>[] = []
    for (let i = 0; i < enabled.length; i++) {
      tasks.push(this.queryBalanceAndReport(enabled[i], onResult))
    }
    await Promise.all(tasks)
  }

  private async queryBalanceAndReport(provider: ModelProvider,
    onResult: (result: BalanceResult) => void): Promise<void> {
    let result = this.createResult(provider)
    try {
      result = await this.queryBalance(provider)
    } catch (error) {
      result.error = `查询失败: ${JSON.stringify(error)}`
    }
    onResult(result)
  }

  // 是否存在已开启余额查询的服务商
  hasEnabledProvider(providers: ModelProvider[]): boolean {
    for (let i = 0; i < providers.length; i++) {
      const config = this.parseConfig(providers[i].balanceConfigJson)
      if (config !== null && config.enabled) {
        return true
      }
    }
    return false
  }
}

export function getProviderBalanceService(): ProviderBalanceService {
  return ProviderBalanceService.getInstance()
}
