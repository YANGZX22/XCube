import { AttachmentType, BillingTimePeriod, ChatMessage, MessageAttachment, ModelInfo } from '../models/ChatModels'

export class ModelBillingSnapshot {
  enabled: boolean = false
  currency: string = 'CNY'
  inputPricePerMillion: number = 0
  outputPricePerMillion: number = 0
  cacheHitBillingEnabled: boolean = false
  cacheReadPricePerMillion: number = 0

  constructor(model: ModelInfo | null = null) {
    if (model === null) {
      return
    }
    this.enabled = model.billingEnabled
    this.currency = normalizeBillingCurrency(model.billingCurrency)
    const prices = resolveModelBillingPrices(model)
    this.inputPricePerMillion = prices.inputPricePerMillion
    this.outputPricePerMillion = prices.outputPricePerMillion
    this.cacheHitBillingEnabled = model.billingCacheHitEnabled
    this.cacheReadPricePerMillion = prices.cacheReadPricePerMillion
  }
}

export class ResolvedBillingPrices {
  inputPricePerMillion: number
  outputPricePerMillion: number
  cacheReadPricePerMillion: number
  isPeak: boolean

  constructor(
    inputPricePerMillion: number,
    outputPricePerMillion: number,
    cacheReadPricePerMillion: number,
    isPeak: boolean
  ) {
    this.inputPricePerMillion = inputPricePerMillion
    this.outputPricePerMillion = outputPricePerMillion
    this.cacheReadPricePerMillion = cacheReadPricePerMillion
    this.isPeak = isPeak
  }
}

export function normalizeBillingCurrency(currency: string): string {
  const normalized = currency.trim().toUpperCase()
  return normalized !== '' ? normalized : 'CNY'
}

export function normalizeBillingPrice(price: number): number {
  if (!Number.isFinite(price) || price < 0) {
    return 0
  }
  return price
}

export function parseBillingPrice(text: string): number {
  const normalized = text.trim().replace(',', '.')
  if (normalized === '') {
    return 0
  }
  return normalizeBillingPrice(Number(normalized))
}

export function normalizeBillingMinuteOfDay(minutes: number): number {
  if (!Number.isFinite(minutes)) {
    return 0
  }
  return Math.max(0, Math.min(1439, Math.floor(minutes)))
}

// start === end 表示峰时段为空；跨午夜时（如 22:00–08:00）按两段峰时处理。
export function isBillingPeakMinute(currentMinutes: number, startMinutes: number, endMinutes: number): boolean {
  const current = normalizeBillingMinuteOfDay(currentMinutes)
  const start = normalizeBillingMinuteOfDay(startMinutes)
  const end = normalizeBillingMinuteOfDay(endMinutes)
  if (start === end) {
    return false
  }
  if (start < end) {
    return current >= start && current < end
  }
  return current >= start || current < end
}

export function isBillingPeakInPeriods(currentMinutes: number, periods: BillingTimePeriod[]): boolean {
  const count = Math.min(3, periods.length)
  for (let i = 0; i < count; i++) {
    if (isBillingPeakMinute(currentMinutes, periods[i].startMinutes, periods[i].endMinutes)) {
      return true
    }
  }
  return false
}

// 峰时段是左闭右开的环形区间；首尾相接不算重叠，start === end 的空时段也不参与判断。
export function doBillingPeakPeriodsOverlap(
  first: BillingTimePeriod,
  second: BillingTimePeriod
): boolean {
  const firstStart = normalizeBillingMinuteOfDay(first.startMinutes)
  const firstEnd = normalizeBillingMinuteOfDay(first.endMinutes)
  const secondStart = normalizeBillingMinuteOfDay(second.startMinutes)
  const secondEnd = normalizeBillingMinuteOfDay(second.endMinutes)
  if (firstStart === firstEnd || secondStart === secondEnd) {
    return false
  }
  return isBillingPeakMinute(firstStart, secondStart, secondEnd) ||
    isBillingPeakMinute(secondStart, firstStart, firstEnd)
}

export function hasOverlappingBillingPeakPeriods(periods: BillingTimePeriod[]): boolean {
  const count = Math.min(3, periods.length)
  for (let firstIndex = 0; firstIndex < count; firstIndex++) {
    for (let secondIndex = firstIndex + 1; secondIndex < count; secondIndex++) {
      if (doBillingPeakPeriodsOverlap(periods[firstIndex], periods[secondIndex])) {
        return true
      }
    }
  }
  return false
}

export function getDeviceLocalMinuteOfDay(date: Date = new Date()): number {
  return date.getHours() * 60 + date.getMinutes()
}

// 设备本地日期的周六、周日视为法定休息日；中国调休与节假日需外部日历才能准确识别。
export function isDeviceLocalRestDay(date: Date = new Date()): boolean {
  const dayOfWeek = date.getDay()
  return dayOfWeek === 0 || dayOfWeek === 6
}

export function resolveModelBillingPrices(model: ModelInfo, date: Date = new Date()): ResolvedBillingPrices {
  if (!model.billingTimeOfUseEnabled) {
    return new ResolvedBillingPrices(
      normalizeBillingPrice(model.inputPricePerMillion),
      normalizeBillingPrice(model.outputPricePerMillion),
      normalizeBillingPrice(model.cacheReadPricePerMillion),
      false
    )
  }
  const useRestDayOffPeak = model.billingRestDayOffPeakEnabled && isDeviceLocalRestDay(date)
  const isPeak = !useRestDayOffPeak &&
    isBillingPeakInPeriods(getDeviceLocalMinuteOfDay(date), model.billingPeakPeriods)
  if (isPeak) {
    return new ResolvedBillingPrices(
      normalizeBillingPrice(model.billingPeakInputPricePerMillion),
      normalizeBillingPrice(model.billingPeakOutputPricePerMillion),
      normalizeBillingPrice(model.billingPeakCacheReadPricePerMillion),
      true
    )
  }
  return new ResolvedBillingPrices(
    normalizeBillingPrice(model.billingOffPeakInputPricePerMillion),
    normalizeBillingPrice(model.billingOffPeakOutputPricePerMillion),
    normalizeBillingPrice(model.billingOffPeakCacheReadPricePerMillion),
    false
  )
}

export function estimateTextTokens(text: string): number {
  if (text.length === 0) {
    return 0
  }
  let cjkCount = 0
  let otherCharacterCount = 0
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i)
    const isCjk =
      (code >= 0x3400 && code <= 0x9FFF) ||
      (code >= 0x3040 && code <= 0x30FF) ||
      (code >= 0xAC00 && code <= 0xD7AF)
    if (isCjk) {
      cjkCount += 1
    } else {
      // 空格、换行与 Markdown/JSON 缩进同样会进入 tokenizer，不能从估算中丢掉。
      otherCharacterCount += 1
    }
  }
  return Math.max(1, Math.ceil(cjkCount + otherCharacterCount / 4))
}

// auto detail 的实际缩放、分块及预算取决于模型。常见 tile 模型按基础费和切块估算，
// 其他模型用有上限的 32px 视觉块作跨供应商近似；历史记录缺少尺寸时按 1024×768 估算。
function estimateVisualInputTokens(attachment: MessageAttachment, model: string): number {
  const hasSize = Number.isFinite(attachment.imageWidth) && attachment.imageWidth > 0 &&
    Number.isFinite(attachment.imageHeight) && attachment.imageHeight > 0
  const width = hasSize ? attachment.imageWidth : 1024
  const height = hasSize ? attachment.imageHeight : 768
  const modelName = model.toLowerCase().split('/').pop() ?? ''
  const miniTiles = /^gpt-4o-mini(?:$|-\d)/.test(modelName)
  if (miniTiles || /^(?:gpt-4o|gpt-4\.1)(?:$|-\d)/.test(modelName)) {
    const scale = Math.min(1, 2048 / Math.max(width, height), 768 / Math.min(width, height))
    const tiles = Math.ceil(width * scale / 512) * Math.ceil(height * scale / 512)
    return miniTiles ? 2833 + 5667 * tiles : 85 + 170 * tiles
  }
  return Math.min(4096, Math.ceil(width / 32) * Math.ceil(height / 32))
}

export function estimateProviderManagedAttachmentTokens(attachment: MessageAttachment, model: string = ''): number {
  const metadataTokens = estimateTextTokens(attachment.name) + estimateTextTokens(attachment.mimeType) + 8
  if (attachment.type === AttachmentType.IMAGE || attachment.mimeType.toLowerCase().startsWith('image/')) {
    return metadataTokens + estimateVisualInputTokens(attachment, model)
  }
  return metadataTokens + 32
}

function roundedIntegerPercent(cacheReadTokens: number, denominator: number): number {
  const denominatorQuotient = Math.floor(denominator / 200)
  const denominatorRemainder = denominator % 200
  let lower = 0
  let upper = 100
  while (lower < upper) {
    const candidate = Math.floor((lower + upper + 1) / 2)
    const factor = candidate * 2 - 1
    const threshold = factor * denominatorQuotient + Math.ceil(factor * denominatorRemainder / 200)
    if (cacheReadTokens >= threshold) {
      lower = candidate
    } else {
      upper = candidate - 1
    }
  }
  return lower
}

// 与 deepseek-harness 一致：三类输入分桶互斥，缓存读取除以三者总和。
// 非满命中只有在当前精度会舍入成 100% 时才继续增加小数位。
export function formatCacheHitPercent(
  uncachedInputTokens: number,
  cacheReadTokens: number,
  cacheWriteTokens: number
): string | null {
  const denominator = uncachedInputTokens + cacheReadTokens + cacheWriteTokens
  if (denominator === 0) {
    return null
  }
  const missedInputTokens = uncachedInputTokens + cacheWriteTokens
  if (missedInputTokens === 0) {
    return '100'
  }

  const integerPercent = roundedIntegerPercent(cacheReadTokens, denominator)
  if (integerPercent < 100) {
    return integerPercent.toString()
  }

  let decimalPlaces = 1
  let scaledDoubleGap = missedInputTokens * 200
  const denominatorTens = Math.floor(denominator / 10)
  while (scaledDoubleGap <= denominatorTens) {
    scaledDoubleGap *= 10
    decimalPlaces += 1
  }
  const denominatorOnes = denominator % 10
  let roundedLoss = 5
  for (let loss = 1; loss < 5; loss += 1) {
    const factor = loss * 2 + 1
    const threshold = factor * denominatorTens + Math.floor(factor * denominatorOnes / 10)
    if (scaledDoubleGap <= threshold) {
      roundedLoss = loss
      break
    }
  }
  return `99.${'9'.repeat(decimalPlaces - 1)}${10 - roundedLoss}`
}

export function getMessageCacheHitPercent(message: ChatMessage): string | null {
  return formatCacheHitPercent(message.uncachedInputTokens, message.cacheReadTokens, message.cacheWriteTokens)
}

// 按主模型请求轮次累加用量和耗时。优先使用供应商上报的 Token，缺失时使用本地估算。
export class RequestTokenUsageTracker {
  private readonly message: ChatMessage
  private completedInputTokens: number = 0
  private completedOutputTokens: number = 0
  private completedUncachedInputTokens: number = 0
  private completedCacheReadTokens: number = 0
  private completedCacheWriteTokens: number = 0
  private currentEstimatedInputTokens: number = 0
  private currentEstimatedOutputTokens: number = 0
  private currentActualInputTokens: number = -1
  private currentActualOutputTokens: number = -1
  private currentCacheReadTokens: number = 0
  private currentCacheWriteTokens: number = 0
  private hasAnyActualUsage: boolean = false
  private allCompletedRoundsExact: boolean = true
  private currentRoundActive: boolean = false

  constructor(message: ChatMessage) {
    this.message = message
  }

  beginRound(estimatedInputTokens: number, now: number = Date.now()): void {
    this.message.beginModelRound(now)
    this.currentEstimatedInputTokens = Math.max(0, Math.round(estimatedInputTokens))
    this.currentEstimatedOutputTokens = 0
    this.currentActualInputTokens = -1
    this.currentActualOutputTokens = -1
    this.currentCacheReadTokens = 0
    this.currentCacheWriteTokens = 0
    this.currentRoundActive = true
  }

  recordFirstToken(now: number = Date.now()): boolean {
    if (!this.currentRoundActive) {
      return false
    }
    return this.message.recordModelFirstToken(now)
  }

  addEstimatedOutput(deltaTokens: number): void {
    if (this.currentRoundActive && this.currentActualOutputTokens < 0) {
      this.currentEstimatedOutputTokens += deltaTokens
      this.message.estimatedOutputTokens = this.completedOutputTokens + this.currentEstimatedOutputTokens
    }
  }

  updateCurrentRoundUsage(
    inputTokens: number,
    outputTokens: number,
    cacheReadTokens: number = 0,
    cacheWriteTokens: number = 0
  ): void {
    if (Number.isFinite(inputTokens) && inputTokens >= 0) {
      this.currentActualInputTokens = Math.max(this.currentActualInputTokens, Math.round(inputTokens))
      this.hasAnyActualUsage = true
    }
    if (Number.isFinite(outputTokens) && outputTokens >= 0) {
      this.currentActualOutputTokens = Math.max(this.currentActualOutputTokens, Math.round(outputTokens))
      this.hasAnyActualUsage = true
    }
    if (Number.isFinite(cacheReadTokens) && cacheReadTokens >= 0) {
      this.currentCacheReadTokens = Math.max(this.currentCacheReadTokens, Math.round(cacheReadTokens))
    }
    if (Number.isFinite(cacheWriteTokens) && cacheWriteTokens >= 0) {
      this.currentCacheWriteTokens = Math.max(this.currentCacheWriteTokens, Math.round(cacheWriteTokens))
    }
  }

  finishRound(estimatedOutputTokens: number, now: number = Date.now()): void {
    if (!this.currentRoundActive) return
    this.message.finishModelRound(now)
    if (this.currentActualInputTokens < 0 || this.currentActualOutputTokens < 0) {
      this.allCompletedRoundsExact = false
    }
    if (this.currentActualInputTokens >= 0) {
      this.addCompletedInputBuckets(
        this.currentActualInputTokens,
        this.currentCacheReadTokens,
        this.currentCacheWriteTokens
      )
    }
    this.completedInputTokens += this.getCurrentInputTokens()
    this.completedOutputTokens += this.currentActualOutputTokens >= 0 ?
      this.currentActualOutputTokens : Math.max(0, Math.round(estimatedOutputTokens))
    this.currentEstimatedInputTokens = 0
    this.currentEstimatedOutputTokens = 0
    this.currentActualInputTokens = -1
    this.currentActualOutputTokens = -1
    this.currentCacheReadTokens = 0
    this.currentCacheWriteTokens = 0
    this.currentRoundActive = false
  }

  // 子智能体和上下文压缩独立上报用量，单独记录这部分输出供回复速率计算。
  addCompletedUsage(
    inputTokens: number,
    outputTokens: number,
    exact: boolean,
    cacheReadTokens: number = 0,
    cacheWriteTokens: number = 0
  ): void {
    const normalizedInputTokens = Math.max(0, Math.round(inputTokens))
    const normalizedOutputTokens = Math.max(0, Math.round(outputTokens))
    this.completedInputTokens += normalizedInputTokens
    this.completedOutputTokens += normalizedOutputTokens
    this.message.auxiliaryOutputTokens += normalizedOutputTokens
    if (exact) {
      this.hasAnyActualUsage = true
      this.addCompletedInputBuckets(normalizedInputTokens, cacheReadTokens, cacheWriteTokens)
    } else {
      this.allCompletedRoundsExact = false
    }
  }

  applyToMessage(): void {
    const message = this.message
    message.tokenUsageTracked = true
    const currentRoundExact = !this.currentRoundActive ||
      (this.currentActualInputTokens >= 0 && this.currentActualOutputTokens >= 0)
    message.tokenUsageExact = this.hasAnyActualUsage && this.allCompletedRoundsExact && currentRoundExact
    message.estimatedInputTokens = this.completedInputTokens + this.getCurrentInputTokens()
    message.estimatedOutputTokens = this.completedOutputTokens +
      (this.currentActualOutputTokens >= 0 ? this.currentActualOutputTokens : this.currentEstimatedOutputTokens)
    const currentCacheReadTokens = this.currentActualInputTokens >= 0 ?
      Math.min(this.currentActualInputTokens, this.currentCacheReadTokens) : 0
    const currentCacheWriteTokens = this.currentActualInputTokens >= 0 ?
      Math.min(this.currentActualInputTokens - currentCacheReadTokens, this.currentCacheWriteTokens) : 0
    const currentUncachedInputTokens = this.currentActualInputTokens >= 0 ?
      Math.max(0, this.currentActualInputTokens - currentCacheReadTokens - currentCacheWriteTokens) : 0
    message.uncachedInputTokens = this.completedUncachedInputTokens + currentUncachedInputTokens
    message.cacheReadTokens = this.completedCacheReadTokens + currentCacheReadTokens
    message.cacheWriteTokens = this.completedCacheWriteTokens + currentCacheWriteTokens
  }

  private getCurrentInputTokens(): number {
    return this.currentActualInputTokens >= 0 ? this.currentActualInputTokens : this.currentEstimatedInputTokens
  }

  private addCompletedInputBuckets(inputTokens: number, cacheReadTokens: number, cacheWriteTokens: number): void {
    const normalizedInputTokens = Math.max(0, Math.round(inputTokens))
    const normalizedCacheReadTokens = Math.min(
      normalizedInputTokens,
      Math.max(0, Math.round(cacheReadTokens))
    )
    const normalizedCacheWriteTokens = Math.min(
      normalizedInputTokens - normalizedCacheReadTokens,
      Math.max(0, Math.round(cacheWriteTokens))
    )
    this.completedUncachedInputTokens +=
      normalizedInputTokens - normalizedCacheReadTokens - normalizedCacheWriteTokens
    this.completedCacheReadTokens += normalizedCacheReadTokens
    this.completedCacheWriteTokens += normalizedCacheWriteTokens
  }
}

export function estimateAssistantOutputTokens(message: ChatMessage): number {
  let tokens = estimateTextTokens(message.content) + estimateTextTokens(message.reasoningContent)
  for (let i = 0; i < message.toolCalls.length; i++) {
    const toolCall = message.toolCalls[i]
    tokens += estimateTextTokens(toolCall.functionName)
    tokens += estimateTextTokens(toolCall.arguments)
  }
  return tokens
}

export function estimateConversationInputTokens(messages: ChatMessage[]): number {
  let tokens = 3
  for (const message of messages) {
    tokens += estimateAssistantOutputTokens(message) + 4
    for (const attachment of message.attachments) {
      tokens += estimateProviderManagedAttachmentTokens(attachment)
    }
    for (const result of message.toolResults) {
      tokens += estimateTextTokens(result.content)
    }
  }
  return tokens
}

export function calculateEstimatedCost(
  inputTokens: number,
  outputTokens: number,
  inputPricePerMillion: number,
  outputPricePerMillion: number
): number {
  const inputCost = Math.max(0, inputTokens) * normalizeBillingPrice(inputPricePerMillion) / 1_000_000
  const outputCost = Math.max(0, outputTokens) * normalizeBillingPrice(outputPricePerMillion) / 1_000_000
  return inputCost + outputCost
}

// 缓存命中使用与命中率展示相同的互斥输入分桶。缓存读取按独立价格计费；
// 未缓存、缓存写入，以及没有供应商 usage 可分类的估算 Token 均按普通输入价计费。
export function calculateCacheAwareEstimatedCost(
  inputTokens: number,
  outputTokens: number,
  uncachedInputTokens: number,
  cacheReadTokens: number,
  cacheWriteTokens: number,
  inputPricePerMillion: number,
  outputPricePerMillion: number,
  cacheReadPricePerMillion: number
): number {
  const safeUncachedInputTokens = Math.max(0, uncachedInputTokens)
  const safeCacheReadTokens = Math.max(0, cacheReadTokens)
  const safeCacheWriteTokens = Math.max(0, cacheWriteTokens)
  const classifiedInputTokens = safeUncachedInputTokens + safeCacheReadTokens + safeCacheWriteTokens
  // 流式工具轮次可能同时包含真实 usage 和尚未返回 usage 的本地估算，后者按普通输入价处理。
  const totalInputTokens = Math.max(Math.max(0, inputTokens), classifiedInputTokens)
  const billedCacheReadTokens = Math.min(totalInputTokens, safeCacheReadTokens)
  const regularInputTokens = totalInputTokens - billedCacheReadTokens
  const regularInputCost = regularInputTokens * normalizeBillingPrice(inputPricePerMillion) / 1_000_000
  const cacheReadCost = billedCacheReadTokens * normalizeBillingPrice(cacheReadPricePerMillion) / 1_000_000
  const outputCost = Math.max(0, outputTokens) * normalizeBillingPrice(outputPricePerMillion) / 1_000_000
  return regularInputCost + cacheReadCost + outputCost
}

export function applyEstimatedBilling(
  message: ChatMessage,
  historyMessages: ChatMessage[],
  billing: ModelBillingSnapshot,
  refreshInputTokens: boolean = false
): void {
  if (!billing.enabled) {
    return
  }
  message.billingEnabled = true
  message.billingCurrency = billing.currency
  message.inputPricePerMillion = billing.inputPricePerMillion
  message.outputPricePerMillion = billing.outputPricePerMillion
  if (!message.tokenUsageTracked && (refreshInputTokens || message.estimatedInputTokens <= 0)) {
    message.estimatedInputTokens = estimateConversationInputTokens(historyMessages)
  }
  if (!message.tokenUsageTracked) {
    message.estimatedOutputTokens = estimateAssistantOutputTokens(message)
  }
  message.estimatedCost = billing.cacheHitBillingEnabled ? calculateCacheAwareEstimatedCost(
    message.estimatedInputTokens,
    message.estimatedOutputTokens,
    message.uncachedInputTokens,
    message.cacheReadTokens,
    message.cacheWriteTokens,
    message.inputPricePerMillion,
    message.outputPricePerMillion,
    billing.cacheReadPricePerMillion
  ) : calculateEstimatedCost(
      message.estimatedInputTokens,
      message.estimatedOutputTokens,
      message.inputPricePerMillion,
      message.outputPricePerMillion
    )
}

export function getBillingCurrencySymbol(currency: string): string {
  const normalized = normalizeBillingCurrency(currency)
  if (normalized === 'CNY' || normalized === 'JPY') {
    return '¥'
  }
  if (normalized === 'USD') {
    return '$'
  }
  if (normalized === 'EUR') {
    return '€'
  }
  if (normalized === 'GBP') {
    return '£'
  }
  if (normalized === 'KRW') {
    return '₩'
  }
  return `${normalized} `
}

function trimTrailingZeroes(value: string): string {
  let result = value
  while (result.includes('.') && result.endsWith('0')) {
    result = result.substring(0, result.length - 1)
  }
  if (result.endsWith('.')) {
    result = result.substring(0, result.length - 1)
  }
  return result
}

export function formatBillingAmount(currency: string, amount: number): string {
  const safeAmount = Number.isFinite(amount) && amount > 0 ? amount : 0
  const symbol = getBillingCurrencySymbol(currency)
  if (safeAmount === 0) {
    return `${symbol}0`
  }
  if (safeAmount < 0.000001) {
    return `< ${symbol}0.000001`
  }
  const fractionDigits = safeAmount < 0.01 ? 6 : (safeAmount < 1 ? 4 : 2)
  return `${symbol}${trimTrailingZeroes(safeAmount.toFixed(fractionDigits))}`
}
