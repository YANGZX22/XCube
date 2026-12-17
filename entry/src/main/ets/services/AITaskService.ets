// 对话标题生成服务
import { AIApiService, AIApiConfig, applyModelRequestSettings, RequestMessage } from './AIApiService'
import { getDefaultModelService, DefaultModelService } from './DefaultModelService'
import { getProviderViewModel, ProviderViewModel } from '../viewmodels/ProviderViewModel'
import { ChatSession, ModelRole, ReasoningLevel } from '../models/ChatModels'
import { getEffectiveApiKey } from '../config/PresetProviders'
import { ReasoningRequestStrategy } from './ProviderCompatibilityRegistry'
import { getDatabaseService } from './DatabaseService'
import {
  CONVERSATION_ICON_CATEGORY_LIST_TEXT,
  ConversationIconKey,
  normalizeConversationIconCategory,
  parseRawIconCategoryOutput,
  parseRawTitleAndIconOutput,
  resolveConversationIconKey
} from '../config/ConversationIconConfig'

export interface GeneratedTitleResult {
  title: string
  iconCategory: string
}

export interface BatchIconUpdateProgress {
  completed: number
  total: number
}

export interface BatchIconUpdateSummary {
  total: number
  updated: number
  unchanged: number
  failed: number
}

// AI 任务服务 - 单例模式
export class AITaskService {
  private static instance: AITaskService | null = null
  private defaultModelService: DefaultModelService
  private providerViewModel: ProviderViewModel
  private readonly TITLE_REQUEST_TIMEOUT_MS: number = 30000
  private readonly TITLE_RETRY_TIMEOUT_MS: number = 45000
  private readonly TITLE_PRIMARY_MAX_TOKENS: number = 2048
  private readonly TITLE_RETRY_MAX_TOKENS: number = 4096

  private constructor() {
    this.defaultModelService = getDefaultModelService()
    this.providerViewModel = getProviderViewModel()
  }

  static getInstance(): AITaskService {
    if (AITaskService.instance === null) {
      AITaskService.instance = new AITaskService()
    }
    return AITaskService.instance
  }

  // 截断内容用于标题生成（最多500字符/6行）
  private truncateContentForTitle(content: string): string {
    const maxChars = 500
    const maxLines = 6

    // 按行分割
    const lines = content.split('\n')
    let result = ''
    let lineCount = 0

    for (let i = 0; i < lines.length; i++) {
      if (lineCount >= maxLines) {
        break
      }
      const line = lines[i]
      if (result.length + line.length + 1 > maxChars) {
        // 截断当前行
        const remaining = maxChars - result.length
        if (remaining > 0) {
          result += line.substring(0, remaining)
        }
        break
      }
      if (result !== '') {
        result += '\n'
      }
      result += line
      lineCount++
    }

    return result
  }

  // 检测文本语言（简单判断：中文字符占比）
  private detectLanguage(text: string): string {
    const chineseRegex = /[\u4e00-\u9fa5]/g
    const chineseMatches = text.match(chineseRegex)
    const chineseCount = chineseMatches !== null ? chineseMatches.length : 0
    const totalChars = text.replace(/\s/g, '').length

    if (totalChars === 0) {
      return 'Chinese'
    }

    // 中文字符占比超过 30% 认为是中文
    const chineseRatio = chineseCount / totalChars
    return chineseRatio > 0.3 ? 'Chinese' : 'English'
  }

  // 获取标题语言（优先 App 设置，其次自动检测）
  private getTitleLocale(content: string): string {
    // 目前使用自动检测
    return this.detectLanguage(content)
  }

  // 清理标题（去引号、换行、前缀、思考标签）
  private cleanTitle(rawTitle: string): string {
    let title = rawTitle.trim()

    // 去除模型思考标签（Qwen3 等模型的 <think>...</think>）
    title = title.replace(/<think>[\s\S]*?<\/think>/g, '').trim()

    // 去除首尾引号
    title = title.replace(/^["'""'']+|["'""'']+$/g, '')

    // 去除换行，只取第一行有效内容
    const lines = title.split(/[\r\n]+/)
    title = ''
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].trim()
      if (line !== '') {
        title = line
        break
      }
    }

    // 去除多余空格
    title = title.replace(/\s+/g, ' ')

    // 去除常见前缀
    const prefixes = ['标题：', '标题:', 'Title:', 'Title：', '主题：', '主题:']
    for (let i = 0; i < prefixes.length; i++) {
      if (title.startsWith(prefixes[i])) {
        title = title.substring(prefixes[i].length).trim()
        break
      }
    }

    // 再次去除引号（去前缀后可能暴露出引号）
    title = title.replace(/^["'""'']+|["'""'']+$/g, '')

    // 标题始终完整保存，不接受模型自行补上的截断省略号
    title = title.replace(/(?:\.{3,}|…)+$/g, '').trim()

    return title.trim()
  }

  // 验证标题有效性
  private isValidTitle(title: string): boolean {
    if (title === '') {
      return false
    }
    // 不能全是标点符号
    const punctuationOnly = /^[\s\p{P}]+$/u
    if (punctuationOnly.test(title)) {
      return false
    }
    return true
  }

  // 降级方案：从用户消息提取标题（提取关键词而非原样截取）
  private extractFallbackTitle(content: string, locale: string): string {
    // 提取第一条用户消息
    const lines = content.split('\n')
    let userMessage = ''

    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].trim()
      if (line.startsWith('user:') || line.startsWith('USER:')) {
        userMessage = line.substring(5).trim()
        break
      }
    }

    if (userMessage === '') {
      // 如果没有找到 user: 前缀，使用第一行非空内容
      for (let i = 0; i < lines.length; i++) {
        const line = lines[i].trim()
        if (line !== '') {
          userMessage = line
          break
        }
      }
    }

    if (userMessage === '') {
      return ''
    }

    // 去除口语化前缀，提炼核心内容
    let title = userMessage
    const prefixes = [
      '请问', '请帮我', '帮我', '麻烦', '请',
      '我想知道', '我想了解', '我想问',
      '能不能', '可以', '可不可以',
      '怎么', '如何', '为什么', '什么是',
      '帮忙', '告诉我',
      'please ', 'can you ', 'could you ', 'how to ', 'what is ', 'how do '
    ]
    for (let i = 0; i < prefixes.length; i++) {
      const lower = title.toLowerCase()
      if (lower.startsWith(prefixes[i])) {
        title = title.substring(prefixes[i].length).trim()
        break
      }
    }

    // 去除末尾的疑问词和标点
    title = title.replace(/[？?。.！!，,]+$/g, '')
    title = title.replace(/[呢吗呀啊吧嘛]+$/g, '')

    // 如果清理后太短，使用原始消息
    if (title.length < 2) {
      title = userMessage
    }

    return title
  }

  private parseTitleAndIcon(rawOutput: string): GeneratedTitleResult {
    const parsed = parseRawTitleAndIconOutput(rawOutput)
    const cleanedTitle = this.cleanTitle(parsed.title)
    const normalizedCategory = normalizeConversationIconCategory(parsed.iconCategory)
    const resolvedCategory = normalizedCategory !== '' ? normalizedCategory : ConversationIconKey.CHAT
    return {
      title: cleanedTitle,
      iconCategory: resolvedCategory
    }
  }

  private buildFallbackResult(content: string, locale: string): GeneratedTitleResult {
    const fallbackTitle = this.extractFallbackTitle(content, locale)
    return {
      title: fallbackTitle,
      iconCategory: ConversationIconKey.CHAT
    }
  }

  private cloneConfigForCompatibleRetry(config: AIApiConfig): AIApiConfig {
    return {
      providerId: config.providerId,
      providerType: config.providerType,
      apiStyle: config.apiStyle,
      apiKey: config.apiKey,
      baseUrl: config.baseUrl,
      apiPath: config.apiPath,
      openaiTransport: config.openaiTransport,
      customHeadersJson: config.customHeadersJson,
      modelReasoningStrategyOverride: ReasoningRequestStrategy.NONE,
      modelSupportsReasoning: false,
      modelSupportsVision: config.modelSupportsVision,
      modelSupportsDocuments: config.modelSupportsDocuments,
      modelParameters: config.modelParameters,
      modelReasoningEfforts: []
    }
  }

  // 生成对话标题（仅返回标题，保留向后兼容）
  async generateTitle(
    conversationContent: string,
    locale?: string,
    allowFallback: boolean = true
  ): Promise<string> {
    const generated = await this.generateTitleWithIcon(conversationContent, locale, allowFallback)
    return generated.title
  }

  // 生成对话标题与图标分类
  async generateTitleWithIcon(
    conversationContent: string,
    locale?: string,
    allowFallback: boolean = true
  ): Promise<GeneratedTitleResult> {
    await this.defaultModelService.initialize()
    const titleModel = this.defaultModelService.getModel(ModelRole.TITLE)

    // 获取供应商信息（使用异步方法，确保缓存已加载）
    const provider = await this.providerViewModel.getProviderByIdAsync(titleModel.providerId)

    if (provider === null) {
      console.error('AITaskService', 'Provider not found: ' + titleModel.providerId)
      if (allowFallback) {
        return this.buildFallbackResult(conversationContent, locale || 'Chinese')
      }
      throw new Error('Title model provider is unavailable')
    }

    // 获取有效的 API Key（优先用户配置，其次预设）
    const effectiveApiKey = getEffectiveApiKey(provider.id, provider.apiKey)
    if (effectiveApiKey === '') {
      console.error('AITaskService', 'No API Key configured for provider: ' + provider.id)
      if (allowFallback) {
        return this.buildFallbackResult(conversationContent, locale || 'Chinese')
      }
      throw new Error('Title model API key is missing')
    }

    // 截断内容
    const truncatedContent = this.truncateContentForTitle(conversationContent)

    // 自动检测语言（如果未指定）
    const effectiveLocale = locale !== undefined && locale !== '' ? locale : this.getTitleLocale(truncatedContent)

    // 构建 API 配置
    const apiConfig: AIApiConfig = {
      providerId: provider.id,
      providerType: provider.type,
      apiStyle: provider.apiStyle,
      apiKey: effectiveApiKey,
      baseUrl: provider.baseUrl,
      apiPath: provider.apiPath !== '' ? provider.apiPath : undefined,
      openaiTransport: provider.openaiTransport,
      customHeadersJson: provider.customHeadersJson || undefined
    }

    applyModelRequestSettings(apiConfig, provider.models.find(model => model.id === titleModel.modelId))

    const messages: RequestMessage[] = this.defaultModelService.isDefaultTitlePrompt() ? [
      new RequestMessage('system', this.defaultModelService.getTitleSystemPrompt(effectiveLocale)),
      new RequestMessage('user', this.defaultModelService.getTitleUserPrompt(truncatedContent))
    ] : [new RequestMessage('user', this.defaultModelService.getTitlePrompt(truncatedContent, effectiveLocale))]

    try {
      // 标题请求使用独立实例，避免与正在进行的流式对话共享解析状态。
      const titleApiService = AIApiService.createIsolated()
      const result = await titleApiService.sendChatRequest(
        apiConfig,
        messages,
        titleModel.modelId,
        0.3, // 低温度以获得更稳定的输出
        this.TITLE_PRIMARY_MAX_TOKENS, // 为可能包含内部推理的模型预留充足空间，最终只提取图标分类与标题正文
        ReasoningLevel.OFF,
        this.TITLE_REQUEST_TIMEOUT_MS
      )
      let primaryErrorMessage = result.errorMessage
      if (result.success) {
        const parsed = this.parseTitleAndIcon(result.content)
        if (this.isValidTitle(parsed.title)) {
          return parsed
        }
        console.warn('AITaskService', 'Primary generated title invalid, retrying with compatible payload: ' + result.content)
        primaryErrorMessage = 'Title model returned no valid title'
      } else {
        console.warn('AITaskService', 'Primary title request failed, retrying with compatible payload: ' + result.errorMessage)
      }

      // 兼容重试：部分推理模型（如 MiMo Token Plan / 强制思考模型）可能拒绝 thinking.disabled、
      // 限制自定义温度，或在低配额下将输出预算全部消耗在推理阶段。重试时移除推理参数并放大输出上限。
      const retryApiService = AIApiService.createIsolated()
      const retryResult = await retryApiService.sendChatRequest(
        this.cloneConfigForCompatibleRetry(apiConfig),
        messages,
        titleModel.modelId,
        0.3,
        this.TITLE_RETRY_MAX_TOKENS,
        ReasoningLevel.AUTO,
        this.TITLE_RETRY_TIMEOUT_MS
      )
      if (retryResult.success) {
        const parsedRetry = this.parseTitleAndIcon(retryResult.content)
        if (this.isValidTitle(parsedRetry.title)) {
          return parsedRetry
        }
        console.warn('AITaskService', 'Retry generated title invalid: ' + parsedRetry.title)
        if (allowFallback) {
          return this.buildFallbackResult(conversationContent, effectiveLocale)
        }
        throw new Error('Title model returned no valid title')
      }

      const finalError = retryResult.errorMessage !== '' ? retryResult.errorMessage : primaryErrorMessage
      console.error('AITaskService', 'Failed to generate title: ' + finalError)
      if (allowFallback) {
        return this.buildFallbackResult(conversationContent, effectiveLocale)
      }
      throw new Error(finalError !== '' ? finalError : 'Title generation request failed')
    } catch (error) {
      console.error('AITaskService', 'Error generating title: ' + JSON.stringify(error))
      if (allowFallback) {
        return this.buildFallbackResult(conversationContent, effectiveLocale)
      }
      const errorMessage = error instanceof Error ? error.message : JSON.stringify(error)
      throw new Error(errorMessage !== '' ? errorMessage : 'Title generation request failed')
    }
  }

  // 仅向模型发送当前对话标题，要求返回图标分类名（不改动对话标题）
  async classifyIconCategoryForTitle(title: string): Promise<string> {
    await this.defaultModelService.initialize()
    const titleModel = this.defaultModelService.getModel(ModelRole.TITLE)
    const provider = await this.providerViewModel.getProviderByIdAsync(titleModel.providerId)
    if (provider === null) {
      throw new Error('Title model provider is unavailable')
    }
    const effectiveApiKey = getEffectiveApiKey(provider.id, provider.apiKey)
    if (effectiveApiKey === '') {
      throw new Error('Title model API key is missing')
    }
    const trimmedTitle = title.trim()
    if (trimmedTitle === '') {
      return ConversationIconKey.CHAT
    }

    const apiConfig: AIApiConfig = {
      providerId: provider.id,
      providerType: provider.type,
      apiStyle: provider.apiStyle,
      apiKey: effectiveApiKey,
      baseUrl: provider.baseUrl,
      apiPath: provider.apiPath !== '' ? provider.apiPath : undefined,
      openaiTransport: provider.openaiTransport,
      customHeadersJson: provider.customHeadersJson || undefined
    }
    applyModelRequestSettings(apiConfig, provider.models.find(model => model.id === titleModel.modelId))

    const messages: RequestMessage[] = [
      new RequestMessage(
        'system',
        `你是对话图标分类器。根据给定的对话标题，从以下可选图标名中选择最贴合的一个英文标识：\n${CONVERSATION_ICON_CATEGORY_LIST_TEXT}\n\n规则：\n1. 只能从上述列表中选择一个英文标识；无法确定时输出 chat\n2. 只输出这一个英文标识，不要输出标题、标点或任何解释`
      ),
      new RequestMessage('user', `对话标题：${trimmedTitle}\n请仅输出图标名：`)
    ]

    const primaryService = AIApiService.createIsolated()
    const primaryResult = await primaryService.sendChatRequest(
      apiConfig,
      messages,
      titleModel.modelId,
      0.1,
      512,
      ReasoningLevel.OFF,
      this.TITLE_REQUEST_TIMEOUT_MS
    )
    if (primaryResult.success) {
      const cat = parseRawIconCategoryOutput(primaryResult.content)
      if (cat !== '') {
        return cat
      }
    }

    const retryService = AIApiService.createIsolated()
    const retryResult = await retryService.sendChatRequest(
      this.cloneConfigForCompatibleRetry(apiConfig),
      messages,
      titleModel.modelId,
      0.1,
      2048,
      ReasoningLevel.AUTO,
      this.TITLE_RETRY_TIMEOUT_MS
    )
    if (retryResult.success) {
      const retryCat = parseRawIconCategoryOutput(retryResult.content)
      if (retryCat !== '') {
        return retryCat
      }
      throw new Error('Model returned no valid icon category')
    }
    const finalError = retryResult.errorMessage !== '' ? retryResult.errorMessage : primaryResult.errorMessage
    throw new Error(finalError !== '' ? finalError : 'Icon classification request failed')
  }

  // 一键批量更新所有对话图标（仅发送标题，对话标题保持不变）
  async batchUpdateSessionIconsByTitles(
    sessions: ChatSession[],
    onProgress?: (progress: BatchIconUpdateProgress) => void
  ): Promise<BatchIconUpdateSummary> {
    const targets: ChatSession[] = []
    for (let i = 0; i < sessions.length; i++) {
      if (sessions[i].title.trim() !== '') {
        targets.push(sessions[i])
      }
    }
    const summary: BatchIconUpdateSummary = {
      total: targets.length,
      updated: 0,
      unchanged: 0,
      failed: 0
    }
    if (targets.length === 0) {
      return summary
    }

    const dbService = getDatabaseService()
    let nextIndex = 0
    let completed = 0
    const workerCount = Math.min(2, targets.length)

    const runWorker = async (): Promise<void> => {
      while (nextIndex < targets.length) {
        const currentIndex = nextIndex
        nextIndex += 1
        const session = targets[currentIndex]
        try {
          const nextCategory = await this.classifyIconCategoryForTitle(session.title)
          const previousKey = resolveConversationIconKey(session.iconCategory)
          const nextKey = resolveConversationIconKey(nextCategory)
          await dbService.updateSessionIconCategory(session.id, nextKey)
          session.iconCategory = nextKey
          if (nextKey !== previousKey) {
            summary.updated += 1
          } else {
            summary.unchanged += 1
          }
        } catch (error) {
          console.warn('AITaskService', `Batch icon update failed for session ${session.id}: ${JSON.stringify(error)}`)
          summary.failed += 1
        } finally {
          completed += 1
          if (onProgress !== undefined) {
            onProgress({ completed: completed, total: targets.length })
          }
        }
      }
    }

    const workers: Promise<void>[] = []
    for (let w = 0; w < workerCount; w++) {
      workers.push(runWorker())
    }
    await Promise.all(workers)
    return summary
  }
}

// 导出单例实例获取方法
export function getAITaskService(): AITaskService {
  return AITaskService.getInstance()
}
