import { BillingTimePeriod, ModelInfo, ModelProvider } from '../models/ChatModels'
import { MODEL_CONFIG_SKILL } from '../config/BuiltinSkillIds'
import { ProviderBalanceConfig } from '../services/ProviderBalanceService'
import { hasOverlappingBillingPeakPeriods, normalizeBillingCurrency } from './ModelBillingUtils'
import { pickPromptText, PromptLanguage } from './PromptLanguageUtils'

export const MODEL_CONFIG_LIST_ACTION = 'list_model_config'
export const MODEL_CONFIG_UPDATE_ACTION = 'update_model_config'
export const MODEL_BILLING_LIST_ACTION = 'list_model_billing'
export const MODEL_BILLING_UPDATE_ACTION = 'update_model_billing'

export const SUPPORTED_BILLING_CURRENCIES: string[] = ['CNY', 'USD', 'EUR', 'GBP', 'JPY', 'KRW']

export interface ModelBillingPeakPeriodInput {
  start?: string | number
  end?: string | number
  start_minutes?: number | string
  end_minutes?: number | string
  startMinutes?: number | string
  endMinutes?: number | string
}

export interface ModelBillingUpdateItem {
  provider_id?: string
  providerId?: string
  model_id?: string
  modelId?: string
  context_length?: number | string
  contextLength?: number | string
  max_context_length?: number | string
  max_context_tokens?: number | string
  billing_enabled?: boolean
  enabled?: boolean
  currency?: string
  billing_currency?: string
  input_price_per_million?: number | string
  input_price?: number | string
  cache_miss_input_price_per_million?: number | string
  output_price_per_million?: number | string
  output_price?: number | string
  cache_hit_enabled?: boolean
  billing_cache_hit_enabled?: boolean
  cache_read_price_per_million?: number | string
  cache_read_price?: number | string
  cache_hit_input_price_per_million?: number | string
  time_of_use_enabled?: boolean
  billing_time_of_use_enabled?: boolean
  rest_day_off_peak_enabled?: boolean
  billing_rest_day_off_peak_enabled?: boolean
  peak_periods?: ModelBillingPeakPeriodInput[]
  billing_peak_periods?: ModelBillingPeakPeriodInput[]
  peak_input_price_per_million?: number | string
  peak_input_price?: number | string
  peak_cache_miss_input_price_per_million?: number | string
  peak_output_price_per_million?: number | string
  peak_output_price?: number | string
  peak_cache_read_price_per_million?: number | string
  peak_cache_read_price?: number | string
  peak_cache_hit_input_price_per_million?: number | string
  off_peak_input_price_per_million?: number | string
  off_peak_input_price?: number | string
  off_peak_cache_miss_input_price_per_million?: number | string
  off_peak_output_price_per_million?: number | string
  off_peak_output_price?: number | string
  off_peak_cache_read_price_per_million?: number | string
  off_peak_cache_read_price?: number | string
  off_peak_cache_hit_input_price_per_million?: number | string
}

export interface ModelBillingPeriodSnapshot {
  start: string
  end: string
  start_minutes: number
  end_minutes: number
}

export interface ModelBillingConfigSnapshot {
  billing_enabled: boolean
  currency: string
  input_price_per_million: number
  output_price_per_million: number
  cache_hit_enabled: boolean
  cache_read_price_per_million: number
  time_of_use_enabled: boolean
  rest_day_off_peak_enabled: boolean
  peak_periods: ModelBillingPeriodSnapshot[]
  peak_input_price_per_million: number
  peak_output_price_per_million: number
  peak_cache_read_price_per_million: number
  off_peak_input_price_per_million: number
  off_peak_output_price_per_million: number
  off_peak_cache_read_price_per_million: number
}

export interface ConfiguredModelBillingEntry {
  model_id: string
  model_name: string
  is_enabled: boolean
  context_length: number
  billing: ModelBillingConfigSnapshot
}

export interface ProviderBalanceConfigInput {
  enabled?: boolean
  balance_enabled?: boolean
  url?: string
  balance_url?: string
  api_path?: string
  apiPath?: string
  balance_json_path?: string
  balanceJsonPath?: string
  currency?: string
  currency_json_path?: string
  currencyJsonPath?: string
}

export interface ProviderConfigUpdateItem extends ProviderBalanceConfigInput {
  provider_id?: string
  providerId?: string
  balance_config?: ProviderBalanceConfigInput
  balanceConfig?: ProviderBalanceConfigInput
}

export interface ProviderBalanceConfigSnapshot {
  enabled: boolean
  url: string
  api_path: string
  balance_json_path: string
  currency: string
  currency_json_path: string
}

export interface ConfiguredProviderBillingEntry {
  provider_id: string
  provider_name: string
  provider_type: string
  api_style: string
  base_url: string
  api_path: string
  is_preset: boolean
  is_enabled: boolean
  balance_config: ProviderBalanceConfigSnapshot
  enabled_model_count: number
  disabled_model_count: number
  models: ConfiguredModelBillingEntry[]
}

export interface ConfiguredModelsBillingSnapshot {
  device_timezone_offset: string
  supported_currencies: string[]
  provider_count: number
  model_count: number
  providers: ConfiguredProviderBillingEntry[]
}

export interface ModelBillingItemResult {
  provider_id: string
  model_id: string
  ok: boolean
  status: string
  message?: string
  context_length?: number
  billing?: ModelBillingConfigSnapshot
}

export interface ProviderConfigItemResult {
  provider_id: string
  ok: boolean
  status: string
  message?: string
  balance_config?: ProviderBalanceConfigSnapshot
}

export interface ModelBillingBatchResult {
  ok: boolean
  updated_count: number
  skipped_count: number
  failed_count: number
  results: ModelBillingItemResult[]
  provider_updated_count: number
  provider_skipped_count: number
  provider_failed_count: number
  provider_results: ProviderConfigItemResult[]
  message: string
}

export interface ModelBillingApplyOutcome {
  changed: boolean
  contextLength: number
  snapshot: ModelBillingConfigSnapshot
}

export interface ProviderBalanceApplyOutcome {
  changed: boolean
  snapshot: ProviderBalanceConfigSnapshot
}

// 去除 URL 中可能夹带的认证信息与查询参数，避免向模型暴露密钥片段。
export function sanitizeProviderBaseUrl(rawUrl: string): string {
  const trimmed = rawUrl.trim()
  if (trimmed === '') {
    return ''
  }
  const withoutFragment = trimmed.split('#')[0]
  const withoutQuery = withoutFragment.split('?')[0]
  const schemeIndex = withoutQuery.indexOf('://')
  if (schemeIndex < 0) {
    return withoutQuery
  }
  const scheme = withoutQuery.slice(0, schemeIndex + 3)
  const rest = withoutQuery.slice(schemeIndex + 3)
  const pathIndex = rest.indexOf('/')
  const authority = pathIndex < 0 ? rest : rest.slice(0, pathIndex)
  const path = pathIndex < 0 ? '' : rest.slice(pathIndex)
  const atIndex = authority.lastIndexOf('@')
  const safeAuthority = atIndex < 0 ? authority : authority.slice(atIndex + 1)
  return scheme + safeAuthority + path
}

export function formatBillingMinutes(minutes: number): string {
  const clamped = Math.max(0, Math.min(1439, Math.floor(Number.isFinite(minutes) ? minutes : 0)))
  const hour = Math.floor(clamped / 60)
  const minute = clamped % 60
  return `${hour.toString().padStart(2, '0')}:${minute.toString().padStart(2, '0')}`
}

export function formatDeviceTimezoneOffset(date: Date = new Date()): string {
  const offsetMinutes = -date.getTimezoneOffset()
  const sign = offsetMinutes >= 0 ? '+' : '-'
  const absMinutes = Math.abs(offsetMinutes)
  const hours = Math.floor(absMinutes / 60).toString().padStart(2, '0')
  const mins = (absMinutes % 60).toString().padStart(2, '0')
  return `UTC${sign}${hours}:${mins}`
}

export function parseBillingTimeInput(raw: string | number | undefined): number | null {
  if (raw === undefined || raw === null) {
    return null
  }
  if (typeof raw === 'number') {
    if (!Number.isFinite(raw)) {
      return null
    }
    const rounded = Math.floor(raw)
    if (rounded === 1440) {
      return 0
    }
    if (rounded < 0 || rounded > 1439) {
      return null
    }
    return rounded
  }
  const text = `${raw}`.trim()
  if (text === '') {
    return null
  }
  const hhmm = text.match(/^(\d{1,2}):(\d{2})$/)
  if (hhmm !== null) {
    const hour = Number.parseInt(hhmm[1], 10)
    const minute = Number.parseInt(hhmm[2], 10)
    if (hour === 24 && minute === 0) {
      return 0
    }
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      return null
    }
    return hour * 60 + minute
  }
  if (/^\d+$/.test(text)) {
    const minutes = Number.parseInt(text, 10)
    if (minutes === 1440) {
      return 0
    }
    if (minutes >= 0 && minutes <= 1439) {
      return minutes
    }
  }
  return null
}

function parseNonNegativePrice(raw: number | string | undefined, fieldName: string): number | undefined {
  if (raw === undefined || raw === null) {
    return undefined
  }
  const value = typeof raw === 'number' ? raw : Number(`${raw}`.trim().replace(',', '.'))
  if (!Number.isFinite(value) || value < 0) {
    throw new Error(`Invalid price for ${fieldName}: expected a non-negative number`)
  }
  return value
}

function pickFirstDefinedPrice(
  fieldName: string,
  first?: number | string,
  second?: number | string,
  third?: number | string
): number | undefined {
  if (first !== undefined) {
    return parseNonNegativePrice(first, fieldName)
  }
  if (second !== undefined) {
    return parseNonNegativePrice(second, fieldName)
  }
  if (third !== undefined) {
    return parseNonNegativePrice(third, fieldName)
  }
  return undefined
}

function parsePeakPeriods(rawPeriods: ModelBillingPeakPeriodInput[]): BillingTimePeriod[] {
  if (!Array.isArray(rawPeriods) || rawPeriods.length === 0) {
    throw new Error('peak_periods must be a non-empty array (1 to 3 periods)')
  }
  if (rawPeriods.length > 3) {
    throw new Error('peak_periods supports at most 3 periods')
  }
  const periods: BillingTimePeriod[] = []
  for (let i = 0; i < rawPeriods.length; i++) {
    const entry = rawPeriods[i]
    if (!entry || typeof entry !== 'object') {
      throw new Error(`peak_periods[${i}] must be an object with start and end`)
    }
    const startRaw = entry.start !== undefined ? entry.start :
      (entry.start_minutes !== undefined ? entry.start_minutes : entry.startMinutes)
    const endRaw = entry.end !== undefined ? entry.end :
      (entry.end_minutes !== undefined ? entry.end_minutes : entry.endMinutes)
    const startMinutes = parseBillingTimeInput(startRaw)
    const endMinutes = parseBillingTimeInput(endRaw)
    if (startMinutes === null || endMinutes === null) {
      throw new Error(`peak_periods[${i}] has invalid start or end time (use HH:mm or 0-1439 minutes)`)
    }
    if (startMinutes === endMinutes) {
      throw new Error(`peak_periods[${i}] start and end cannot be identical`)
    }
    periods.push(new BillingTimePeriod(startMinutes, endMinutes))
  }
  if (hasOverlappingBillingPeakPeriods(periods)) {
    throw new Error('peak_periods cannot overlap')
  }
  return periods
}

export function buildModelBillingConfigSnapshot(model: ModelInfo): ModelBillingConfigSnapshot {
  const periods: ModelBillingPeriodSnapshot[] = []
  const count = Math.min(3, model.billingPeakPeriods.length)
  for (let i = 0; i < count; i++) {
    const period = model.billingPeakPeriods[i]
    periods.push({
      start: formatBillingMinutes(period.startMinutes),
      end: formatBillingMinutes(period.endMinutes),
      start_minutes: period.startMinutes,
      end_minutes: period.endMinutes
    })
  }
  return {
    billing_enabled: model.billingEnabled,
    currency: normalizeBillingCurrency(model.billingCurrency),
    input_price_per_million: model.inputPricePerMillion,
    output_price_per_million: model.outputPricePerMillion,
    cache_hit_enabled: model.billingCacheHitEnabled,
    cache_read_price_per_million: model.cacheReadPricePerMillion,
    time_of_use_enabled: model.billingTimeOfUseEnabled,
    rest_day_off_peak_enabled: model.billingRestDayOffPeakEnabled,
    peak_periods: periods,
    peak_input_price_per_million: model.billingPeakInputPricePerMillion,
    peak_output_price_per_million: model.billingPeakOutputPricePerMillion,
    peak_cache_read_price_per_million: model.billingPeakCacheReadPricePerMillion,
    off_peak_input_price_per_million: model.billingOffPeakInputPricePerMillion,
    off_peak_output_price_per_million: model.billingOffPeakOutputPricePerMillion,
    off_peak_cache_read_price_per_million: model.billingOffPeakCacheReadPricePerMillion
  }
}

export function buildProviderBalanceConfigSnapshot(provider: ModelProvider): ProviderBalanceConfigSnapshot {
  const empty: ProviderBalanceConfigSnapshot = {
    enabled: false,
    url: '',
    api_path: '',
    balance_json_path: '',
    currency: '',
    currency_json_path: ''
  }
  const raw = provider.balanceConfigJson.trim()
  if (raw === '') {
    return empty
  }
  try {
    const parsed = JSON.parse(raw) as ProviderBalanceConfig
    return {
      enabled: parsed.enabled === true,
      url: sanitizeProviderBaseUrl(parsed.url ?? ''),
      api_path: (parsed.apiPath ?? '').trim(),
      balance_json_path: (parsed.balanceJsonPath ?? '').trim(),
      currency: (parsed.currency ?? '').trim(),
      currency_json_path: (parsed.currencyJsonPath ?? '').trim()
    }
  } catch (_error) {
    return empty
  }
}

export function buildConfiguredModelsBillingSnapshot(
  providers: ModelProvider[],
  includeDisabled: boolean = false,
  now: Date = new Date()
): ConfiguredModelsBillingSnapshot {
  const entries: ConfiguredProviderBillingEntry[] = []
  let totalModels = 0

  for (let i = 0; i < providers.length; i++) {
    const provider = providers[i]
    if (!includeDisabled && !provider.isConnected) {
      continue
    }
    let enabledModelCount = 0
    let disabledModelCount = 0
    const models: ConfiguredModelBillingEntry[] = []
    for (let j = 0; j < provider.models.length; j++) {
      const model = provider.models[j]
      if (model.isEnabled) {
        enabledModelCount += 1
      } else {
        disabledModelCount += 1
      }
      if (!includeDisabled && !model.isEnabled) {
        continue
      }
      models.push({
        model_id: model.id,
        model_name: model.name,
        is_enabled: model.isEnabled,
        context_length: model.contextLength,
        billing: buildModelBillingConfigSnapshot(model)
      })
    }
    if (!provider.isConnected && models.length === 0) {
      continue
    }
    totalModels += models.length
    entries.push({
      provider_id: provider.id,
      provider_name: provider.name,
      provider_type: provider.type,
      api_style: provider.apiStyle,
      base_url: sanitizeProviderBaseUrl(provider.baseUrl),
      api_path: provider.apiPath,
      is_preset: provider.isPreset,
      is_enabled: provider.isConnected,
      balance_config: buildProviderBalanceConfigSnapshot(provider),
      enabled_model_count: enabledModelCount,
      disabled_model_count: disabledModelCount,
      models: models
    })
  }

  return {
    device_timezone_offset: formatDeviceTimezoneOffset(now),
    supported_currencies: SUPPORTED_BILLING_CURRENCIES.slice(),
    provider_count: entries.length,
    model_count: totalModels,
    providers: entries
  }
}

function resolveOptionalBoolean(first?: boolean, second?: boolean): boolean | undefined {
  if (typeof first === 'boolean') {
    return first
  }
  if (typeof second === 'boolean') {
    return second
  }
  return undefined
}

function parsePositiveContextLength(
  first?: number | string,
  second?: number | string,
  third?: number | string,
  fourth?: number | string
): number | undefined {
  const raw = first !== undefined ? first :
    (second !== undefined ? second : (third !== undefined ? third : fourth))
  if (raw === undefined || raw === null) {
    return undefined
  }
  const value = typeof raw === 'number' ? raw : Number(`${raw}`.trim().replace(/[_,]/g, ''))
  if (!Number.isFinite(value) || value <= 0) {
    throw new Error('Invalid context_length: expected a positive integer token count')
  }
  return Math.floor(value)
}

export function applyModelBillingUpdateToModel(
  model: ModelInfo,
  patch: ModelBillingUpdateItem
): ModelBillingApplyOutcome {
  let changed = false

  const nextContextLength = parsePositiveContextLength(
    patch.context_length,
    patch.contextLength,
    patch.max_context_length,
    patch.max_context_tokens
  )

  const currencyRaw = patch.currency !== undefined ? patch.currency : patch.billing_currency
  let nextCurrency: string | undefined = undefined
  if (currencyRaw !== undefined) {
    const normalized = `${currencyRaw}`.trim().toUpperCase()
    if (!SUPPORTED_BILLING_CURRENCIES.includes(normalized)) {
      throw new Error(`Unsupported currency "${currencyRaw}". Supported: ${SUPPORTED_BILLING_CURRENCIES.join(', ')}`)
    }
    nextCurrency = normalized
  }

  const inputPrice = pickFirstDefinedPrice(
    'input_price_per_million',
    patch.input_price_per_million,
    patch.input_price,
    patch.cache_miss_input_price_per_million
  )
  const outputPrice = pickFirstDefinedPrice(
    'output_price_per_million',
    patch.output_price_per_million,
    patch.output_price
  )
  const cacheReadPrice = pickFirstDefinedPrice(
    'cache_read_price_per_million',
    patch.cache_read_price_per_million,
    patch.cache_read_price,
    patch.cache_hit_input_price_per_million
  )
  const peakInputPrice = pickFirstDefinedPrice(
    'peak_input_price_per_million',
    patch.peak_input_price_per_million,
    patch.peak_input_price,
    patch.peak_cache_miss_input_price_per_million
  )
  const peakOutputPrice = pickFirstDefinedPrice(
    'peak_output_price_per_million',
    patch.peak_output_price_per_million,
    patch.peak_output_price
  )
  const peakCacheReadPrice = pickFirstDefinedPrice(
    'peak_cache_read_price_per_million',
    patch.peak_cache_read_price_per_million,
    patch.peak_cache_read_price,
    patch.peak_cache_hit_input_price_per_million
  )
  const offPeakInputPrice = pickFirstDefinedPrice(
    'off_peak_input_price_per_million',
    patch.off_peak_input_price_per_million,
    patch.off_peak_input_price,
    patch.off_peak_cache_miss_input_price_per_million
  )
  const offPeakOutputPrice = pickFirstDefinedPrice(
    'off_peak_output_price_per_million',
    patch.off_peak_output_price_per_million,
    patch.off_peak_output_price
  )
  const offPeakCacheReadPrice = pickFirstDefinedPrice(
    'off_peak_cache_read_price_per_million',
    patch.off_peak_cache_read_price_per_million,
    patch.off_peak_cache_read_price,
    patch.off_peak_cache_hit_input_price_per_million
  )

  const rawPeriods = patch.peak_periods !== undefined ? patch.peak_periods : patch.billing_peak_periods
  const parsedPeriods = rawPeriods !== undefined ? parsePeakPeriods(rawPeriods) : undefined

  const explicitBillingEnabled = resolveOptionalBoolean(patch.billing_enabled, patch.enabled)
  const explicitCacheHitEnabled = resolveOptionalBoolean(patch.cache_hit_enabled, patch.billing_cache_hit_enabled)
  const explicitTimeOfUseEnabled = resolveOptionalBoolean(patch.time_of_use_enabled, patch.billing_time_of_use_enabled)
  const explicitRestDayOffPeakEnabled = resolveOptionalBoolean(
    patch.rest_day_off_peak_enabled,
    patch.billing_rest_day_off_peak_enabled
  )

  const hasAnyPriceUpdate = inputPrice !== undefined || outputPrice !== undefined ||
    cacheReadPrice !== undefined || peakInputPrice !== undefined || peakOutputPrice !== undefined ||
    peakCacheReadPrice !== undefined || offPeakInputPrice !== undefined || offPeakOutputPrice !== undefined ||
    offPeakCacheReadPrice !== undefined
  const hasAnyCachePriceUpdate = cacheReadPrice !== undefined || peakCacheReadPrice !== undefined ||
    offPeakCacheReadPrice !== undefined
  const hasAnyTimeOfUseDetail = parsedPeriods !== undefined || peakInputPrice !== undefined ||
    peakOutputPrice !== undefined || peakCacheReadPrice !== undefined ||
    offPeakInputPrice !== undefined || offPeakOutputPrice !== undefined || offPeakCacheReadPrice !== undefined ||
    explicitRestDayOffPeakEnabled === true

  if (nextContextLength !== undefined) {
    model.contextLength = nextContextLength
    changed = true
  }
  if (nextCurrency !== undefined) {
    model.billingCurrency = nextCurrency
    changed = true
  }
  if (inputPrice !== undefined) {
    model.inputPricePerMillion = inputPrice
    changed = true
  }
  if (outputPrice !== undefined) {
    model.outputPricePerMillion = outputPrice
    changed = true
  }
  if (cacheReadPrice !== undefined) {
    model.cacheReadPricePerMillion = cacheReadPrice
    changed = true
  }
  if (peakInputPrice !== undefined) {
    model.billingPeakInputPricePerMillion = peakInputPrice
    changed = true
  }
  if (peakOutputPrice !== undefined) {
    model.billingPeakOutputPricePerMillion = peakOutputPrice
    changed = true
  }
  if (peakCacheReadPrice !== undefined) {
    model.billingPeakCacheReadPricePerMillion = peakCacheReadPrice
    changed = true
  }
  if (offPeakInputPrice !== undefined) {
    model.billingOffPeakInputPricePerMillion = offPeakInputPrice
    changed = true
  }
  if (offPeakOutputPrice !== undefined) {
    model.billingOffPeakOutputPricePerMillion = offPeakOutputPrice
    changed = true
  }
  if (offPeakCacheReadPrice !== undefined) {
    model.billingOffPeakCacheReadPricePerMillion = offPeakCacheReadPrice
    changed = true
  }
  if (parsedPeriods !== undefined) {
    model.billingPeakPeriods = parsedPeriods
    changed = true
  }

  if (explicitRestDayOffPeakEnabled !== undefined) {
    model.billingRestDayOffPeakEnabled = explicitRestDayOffPeakEnabled
    changed = true
  }

  if (explicitCacheHitEnabled !== undefined) {
    model.billingCacheHitEnabled = explicitCacheHitEnabled
    changed = true
  } else if (hasAnyCachePriceUpdate) {
    model.billingCacheHitEnabled = true
    changed = true
  }

  if (explicitTimeOfUseEnabled !== undefined) {
    model.billingTimeOfUseEnabled = explicitTimeOfUseEnabled
    changed = true
  } else if (hasAnyTimeOfUseDetail) {
    model.billingTimeOfUseEnabled = true
    changed = true
  }

  if (model.billingTimeOfUseEnabled && model.billingPeakPeriods.length === 0) {
    model.billingPeakPeriods = [new BillingTimePeriod(8 * 60, 22 * 60)]
    changed = true
  }

  if (explicitBillingEnabled !== undefined) {
    model.billingEnabled = explicitBillingEnabled
    changed = true
  } else if (hasAnyPriceUpdate || explicitCacheHitEnabled === true || explicitTimeOfUseEnabled === true ||
    parsedPeriods !== undefined) {
    model.billingEnabled = true
    changed = true
  }

  return {
    changed: changed,
    contextLength: model.contextLength,
    snapshot: buildModelBillingConfigSnapshot(model)
  }
}

function normalizeBalanceJsonPath(raw: string, fieldName: string): string {
  let normalized = raw.trim()
  if (normalized === '') {
    return ''
  }
  if (normalized.startsWith('$.')) {
    normalized = normalized.slice(2).trim()
  } else if (normalized.startsWith('$')) {
    normalized = normalized.slice(1).trim()
    if (normalized.startsWith('.')) {
      normalized = normalized.slice(1).trim()
    }
  }
  if (normalized.includes('*') || normalized.includes('?') || normalized.includes('..') || normalized.includes('@')) {
    throw new Error(`Unsupported JSON path syntax in ${fieldName}: use dot keys and integer indices only (e.g. balance_infos[0].total_balance)`)
  }
  return normalized
}

function normalizeBalanceUrl(raw: string): string {
  const trimmed = raw.trim()
  if (trimmed === '') {
    return ''
  }
  if (!/^https?:\/\//i.test(trimmed)) {
    throw new Error('Invalid balance url: must start with http:// or https://, or be empty to reuse provider base_url')
  }
  return trimmed
}

function pickOptionalString(first?: string, second?: string): string | undefined {
  if (first !== undefined) {
    return `${first}`
  }
  if (second !== undefined) {
    return `${second}`
  }
  return undefined
}

function readExistingBalanceConfig(provider: ModelProvider): ProviderBalanceConfig {
  const raw = provider.balanceConfigJson.trim()
  if (raw !== '') {
    try {
      const parsed = JSON.parse(raw) as ProviderBalanceConfig
      return {
        enabled: parsed.enabled === true,
        url: parsed.url ?? '',
        apiPath: parsed.apiPath ?? '',
        balanceJsonPath: parsed.balanceJsonPath ?? '',
        currency: parsed.currency ?? '',
        currencyJsonPath: parsed.currencyJsonPath ?? ''
      }
    } catch (_error) {
      // Fall through to empty config when stored JSON is malformed.
    }
  }
  return {
    enabled: false,
    url: '',
    apiPath: '',
    balanceJsonPath: '',
    currency: '',
    currencyJsonPath: ''
  }
}

export function applyProviderBalanceUpdate(
  provider: ModelProvider,
  patch: ProviderConfigUpdateItem
): ProviderBalanceApplyOutcome {
  const source: ProviderBalanceConfigInput = patch.balance_config !== undefined
    ? patch.balance_config
    : (patch.balanceConfig !== undefined ? patch.balanceConfig : patch)

  const current = readExistingBalanceConfig(provider)
  const next: ProviderBalanceConfig = {
    enabled: current.enabled,
    url: current.url,
    apiPath: current.apiPath,
    balanceJsonPath: current.balanceJsonPath,
    currency: current.currency,
    currencyJsonPath: current.currencyJsonPath
  }

  let changed = false
  const explicitEnabled = resolveOptionalBoolean(source.enabled, source.balance_enabled)
  const urlRaw = pickOptionalString(source.url, source.balance_url)
  const apiPathRaw = pickOptionalString(source.api_path, source.apiPath)
  const balanceJsonPathRaw = pickOptionalString(source.balance_json_path, source.balanceJsonPath)
  const currencyRaw = source.currency !== undefined ? `${source.currency}` : undefined
  const currencyJsonPathRaw = pickOptionalString(source.currency_json_path, source.currencyJsonPath)

  if (urlRaw !== undefined) {
    next.url = normalizeBalanceUrl(urlRaw)
    changed = true
  }
  if (apiPathRaw !== undefined) {
    const trimmedPath = apiPathRaw.trim()
    next.apiPath = trimmedPath !== '' && !trimmedPath.startsWith('/') ? '/' + trimmedPath : trimmedPath
    changed = true
  }
  if (balanceJsonPathRaw !== undefined) {
    next.balanceJsonPath = normalizeBalanceJsonPath(balanceJsonPathRaw, 'balance_json_path')
    changed = true
  }
  if (currencyRaw !== undefined) {
    next.currency = currencyRaw.trim()
    changed = true
  }
  if (currencyJsonPathRaw !== undefined) {
    next.currencyJsonPath = normalizeBalanceJsonPath(currencyJsonPathRaw, 'currency_json_path')
    changed = true
  }

  if (explicitEnabled !== undefined) {
    next.enabled = explicitEnabled
    changed = true
  } else if (
    (apiPathRaw !== undefined && next.apiPath !== '') ||
    (balanceJsonPathRaw !== undefined && next.balanceJsonPath !== '')
  ) {
    next.enabled = true
    changed = true
  }

  if (next.enabled) {
    const effectiveBase = next.url.trim() !== '' ? next.url.trim() : provider.baseUrl.trim()
    if (effectiveBase === '') {
      throw new Error('Cannot enable balance query without a query url or provider base_url')
    }
    if (next.balanceJsonPath.trim() === '') {
      throw new Error('balance_json_path is required when enabling balance query')
    }
  }

  if (changed) {
    provider.balanceConfigJson = JSON.stringify(next)
  }

  return {
    changed: changed,
    snapshot: buildProviderBalanceConfigSnapshot(provider)
  }
}

export function modelBillingSkillDocument(name: string, description: string, language: PromptLanguage): string {
  const listExample = '{"skill_id":"' + MODEL_CONFIG_SKILL + '","action":"' + MODEL_CONFIG_LIST_ACTION + '"}'
  const updateExample = '{"skill_id":"' + MODEL_CONFIG_SKILL + '","action":"' + MODEL_CONFIG_UPDATE_ACTION +
    '","provider_updates":[{"provider_id":"deepseek","balance_config":{"enabled":true,"url":"https://api.deepseek.com",' +
    '"api_path":"/user/balance","balance_json_path":"balance_infos[0].total_balance","currency":"","currency_json_path":"balance_infos[0].currency"}}],' +
    '"updates":[{"provider_id":"deepseek","model_id":"deepseek-chat","context_length":128000,"billing_enabled":true,"currency":"CNY",' +
    '"cache_hit_enabled":true,"time_of_use_enabled":true,"rest_day_off_peak_enabled":false,' +
    '"peak_periods":[{"start":"08:30","end":"00:30"}],' +
    '"peak_input_price_per_million":2,"peak_output_price_per_million":8,"peak_cache_read_price_per_million":0.5,' +
    '"off_peak_input_price_per_million":1,"off_peak_output_price_per_million":4,"off_peak_cache_read_price_per_million":0.25},' +
    '{"provider_id":"openai","model_id":"gpt-4.1","context_length":1047576,"billing_enabled":true,"currency":"USD",' +
    '"cache_hit_enabled":true,"time_of_use_enabled":false,' +
    '"input_price_per_million":2,"output_price_per_million":8,"cache_read_price_per_million":0.5}]}'

  return [
    '---',
    'name: ' + JSON.stringify(name),
    'description: ' + JSON.stringify(description),
    '---',
    '# ' + name,
    pickPromptText(language,
      '帮助用户检索并完善 XCube 中当前已配置服务商与模型的配置（最大上下文长度、计费设置与余额查询配置）。请使用用户的语言交流。',
      'Help the user look up and fill in settings (maximum context length, billing, and balance query configuration) for the enabled providers and models in XCube. Reply in the user’s language.'),
    pickPromptText(language,
      '## 1. 读取当前已配置服务商与模型',
      '## 1. Read configured providers and models'),
    pickPromptText(language,
      '读取本技能时，返回结果中的 `configured_models` 已包含所有当前已启用服务商及其已启用模型的清单，涵盖 `provider_id`、`provider_name`、`provider_type`、`api_style`、`base_url`、`api_path`、当前余额查询配置 `balance_config`、模型列表、当前 `context_length`、当前计费配置以及用户设备的本地时区偏移 `device_timezone_offset`。如需重新获取最新列表（或通过 `include_disabled: true` 查看停用模型），可调用：',
      'Reading this skill already returns `configured_models` with all enabled providers and their enabled models, including `provider_id`, `provider_name`, `provider_type`, `api_style`, `base_url`, `api_path`, current `balance_config`, current `context_length`, current billing fields, and the device timezone offset `device_timezone_offset`. To reload later (or pass `include_disabled: true`), call:'),
    '```json',
    listExample,
    '```',
    pickPromptText(language,
      '## 2. 检索配置与核对原则',
      '## 2. Lookup and verification rules'),
    pickPromptText(language,
      '- 先根据 `provider_name` 和 `base_url` 判断服务商是官方接口（如 DeepSeek、OpenAI、Anthropic、Google、智谱、月之暗面、阿里云百炼、火山方舟、硅基流动、OpenRouter 等）、第三方中转站还是本地推理（Ollama / LM Studio）。',
      '- Identify each provider from `provider_name` and `base_url` (official API, aggregator/relay, or local Ollama/LM Studio).'),
    pickPromptText(language,
      '- 优先使用联网搜索工具（如 `web_search`）或内置浏览器查询各服务商最新的官方文档与定价页。',
      '- Prefer web search (`web_search`) or the built-in browser to look up each provider’s latest official docs and pricing.'),
    pickPromptText(language,
      '- 最大上下文长度：`context_length` 单位为 Token 整数，请填写该模型在对应服务商下支持的**最大上下文窗口**（例如 `128000`、`131072`、`200000`、`1000000`、`1047576`）。',
      '- Maximum context length: `context_length` is an integer token count; set it to the model’s **maximum** supported context window on that provider (e.g. `128000`, `131072`, `200000`, `1000000`, `1047576`).'),
    pickPromptText(language,
      '- 计费单位统一为「币种 / 百万 Token（per 1M tokens）」，支持的币种：`CNY`、`USD`、`EUR`、`GBP`、`JPY`、`KRW`。',
      '- Billing prices are per 1M tokens. Supported currencies: `CNY`, `USD`, `EUR`, `GBP`, `JPY`, `KRW`.'),
    pickPromptText(language,
      '- 缓存计费：若模型区分缓存未命中输入价和缓存命中输入价，开启 `cache_hit_enabled: true`，将未命中输入价填入 `input_price_per_million`（或峰/谷对应字段），将缓存命中输入价填入 `cache_read_price_per_million`（或峰/谷对应字段）。',
      '- Cache-hit billing: if a model separates cache-miss and cache-hit input prices, set `cache_hit_enabled: true`, put cache-miss input in `input_price_per_million` (or peak/off-peak equivalents) and cache-hit input in `cache_read_price_per_million` (or peak/off-peak equivalents).'),
    pickPromptText(language,
      '- 峰谷计费：若服务商对模型执行分时峰谷优惠，开启 `time_of_use_enabled: true`，并结合 `device_timezone_offset` 将官方时段换算为设备本地时间的 `HH:mm` 区间写入 `peak_periods`（最多 3 段，不可重叠；`peak_periods` 表示**峰时/高价时段**，其余时间为谷时/优惠时段，支持跨午夜如 `08:30` 到 `00:30`）。若法定节假日/周末全天执行谷价，可设 `rest_day_off_peak_enabled: true`。',
      '- Time-of-use pricing: if the provider offers peak/off-peak pricing, set `time_of_use_enabled: true` and convert official windows into device local `HH:mm` ranges using `device_timezone_offset`. `peak_periods` holds 1–3 non-overlapping **peak** windows (cross-midnight like `08:30` to `00:30` is supported); all other times use off-peak prices. Set `rest_day_off_peak_enabled: true` when weekends/rest days use off-peak pricing.'),
    pickPromptText(language,
      '- 服务商余额查询（`provider_updates`）：XCube 固定使用 `GET` 请求并复用服务商自身的 `apiKey` 作 `Authorization: Bearer <apiKey>` 鉴权，请求地址按 `(url || provider.base_url) + api_path` 拼接。注意：若服务商 `base_url` 含 `/v1` 而余额接口挂在根域名下（如 DeepSeek 为 `https://api.deepseek.com/user/balance`），必须在 `url` 中显式填写不带 `/v1` 的基址（如 `https://api.deepseek.com`）。JSON 路径仅支持点分隔键名与非负整数下标（如 `balance_infos[0].total_balance`、`data.available_balance`），不支持表达式或通配符；若接口响应含币种字段则填 `currency_json_path`，否则清空 `currency_json_path: ""` 并在 `currency` 填写固定币种（如 `CNY`、`USD`）。若服务商不提供 Bearer 鉴权的公开 GET 余额接口（如 OpenAI、Anthropic、Google、Ollama 等）或无法核实，请跳过该服务商的余额配置，不要编造路径。',
      '- Provider balance query (`provider_updates`): XCube sends a fixed `GET` request authenticated with `Authorization: Bearer <apiKey>` to `(url || provider.base_url) + api_path`. Note: if `provider.base_url` includes `/v1` while the balance endpoint sits at the root domain (e.g. DeepSeek `https://api.deepseek.com/user/balance`), set `url` explicitly without `/v1` (`https://api.deepseek.com`). JSON paths support only dot keys and integer indices (e.g. `balance_infos[0].total_balance`, `data.available_balance`), with no wildcards or expressions. Set `currency_json_path` when the response includes a currency field, or set `currency_json_path: ""` with a fixed `currency` (e.g. `CNY`, `USD`). Skip providers that do not offer a public Bearer-authenticated GET balance API (such as OpenAI, Anthropic, Google, or local Ollama) or whose response schema cannot be verified.'),
    pickPromptText(language,
      '- 本地免费模型（如 Ollama / LM Studio）可仅填写确认的 `context_length`，无需开启计费（或保持 `billing_enabled: false`）。',
      '- Local free models (Ollama / LM Studio) can update `context_length` while keeping `billing_enabled: false`.'),
    pickPromptText(language,
      '- **允许不填完所有信息，禁止编造数据**：如果搜索工具不可用、搜索失败、文档、价格或余额接口无法确认、或是私人中转站无法核实，请跳过该项或仅填写已确认的字段（例如只填 `context_length` 而不填价格或余额），不要猜测或编造。',
      '- **Partial updates are allowed; never fabricate values**: if web search fails, is unavailable, or a model’s context length, pricing, or balance API cannot be verified, skip that item or update only the confirmed fields—never guess.'),
    pickPromptText(language,
      '## 3. 写入服务商与模型配置',
      '## 3. Save provider and model settings'),
    pickPromptText(language,
      '通过 `use_skill` 调用 `action: "update_model_config"` 批量或分批更新。可同时传入 `updates`（模型上下文与计费）与 `provider_updates`（服务商余额查询），两者均可省略未确认项：',
      'Call `use_skill` with `action: "update_model_config"` in one or more batches. Pass `updates` (model context length and billing) and/or `provider_updates` (provider balance query); all fields are optional partial updates:'),
    '```json',
    updateExample,
    '```',
    pickPromptText(language,
      '## 4. 向用户汇总',
      '## 4. Summarize results'),
    pickPromptText(language,
      '更新完成后，用简洁清晰的清单向用户汇报：已更新哪些服务商的余额查询配置、已更新哪些模型的最大上下文长度与计费（币种、输入/输出、缓存命中、峰谷时段），以及哪些项因搜索失败、服务商不支持或信息不确定而跳过或未填完（并提醒用户可在服务商管理中手动核对或补充）。',
      'After updating, give a concise summary of which providers’ balance query configs and which models’ max context length and billing settings were updated, plus any items skipped or partially updated because of search failures, unsupported APIs, or unverified details.')
  ].join('\n')
}
