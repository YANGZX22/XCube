import { normalizeReplyAnnotations, ReplyAnnotation } from './ReplyAnnotation'

// 复杂任务默认允许最多 32K 输出；具体可用额度仍由模型服务端上限决定。
export const DEFAULT_MAX_OUTPUT_TOKENS: number = 32768

// 消息角色类型
export enum MessageRole {
  USER = 'user',
  ASSISTANT = 'assistant',
  SYSTEM = 'system',
  TOOL = 'tool'
}

// ============ Function Calling 工具相关类型 ============

// 工具参数属性（用于 JSON 序列化）
class ToolParameterPropertyJson {
  type: string = ''
  description: string = ''
  enum: string[] | undefined = undefined

  constructor(type: string, description: string, enumValues?: string[]) {
    this.type = type
    this.description = description
    if (enumValues !== undefined && enumValues.length > 0) {
      this.enum = enumValues
    }
  }
}

// 工具参数 JSON 对象（用于 API 请求）
class ToolParametersJson {
  type: string = 'object'
  properties: Record<string, ToolParameterPropertyJson> = {}
  required: string[] = []

  constructor(type: string, properties: Record<string, ToolParameterPropertyJson>, required: string[]) {
    this.type = type
    this.properties = properties
    this.required = required
  }
}

// 工具参数属性
export class ToolParameterProperty {
  type: string = ''
  description: string = ''
  enumValues: string[] = []

  constructor(type: string, description: string, enumValues: string[] = []) {
    this.type = type
    this.description = description
    this.enumValues = enumValues
  }
}

// 工具参数定义
export class ToolParameters {
  type: string = 'object'
  properties: Map<string, ToolParameterProperty> = new Map()
  required: string[] = []
  rawSchema: object | null = null

  constructor() {
    this.type = 'object'
    this.properties = new Map()
    this.required = []
    this.rawSchema = null
  }

  addProperty(name: string, property: ToolParameterProperty): void {
    this.properties.set(name, property)
  }

  addRequired(name: string): void {
    this.required.push(name)
  }

  setRawSchema(schema: object): void {
    this.rawSchema = schema
  }

  // 转换为 JSON 对象（用于 API 请求）
  toJsonObject(): object {
    if (this.rawSchema !== null) {
      return this.rawSchema
    }
    const props: Record<string, ToolParameterPropertyJson> = {}
    this.properties.forEach((value, key) => {
      if (value.enumValues.length > 0) {
        props[key] = new ToolParameterPropertyJson(value.type, value.description, value.enumValues)
      } else {
        props[key] = new ToolParameterPropertyJson(value.type, value.description)
      }
    })
    return new ToolParametersJson(this.type, props, this.required)
  }
}

// 工具函数定义
export class ToolFunction {
  name: string = ''
  description: string = ''
  parameters: ToolParameters

  constructor(name: string, description: string, parameters: ToolParameters) {
    this.name = name
    this.description = description
    this.parameters = parameters
  }
}

// 工具定义（用于 API 请求）
export class ToolDefinition {
  type: string = 'function'
  function: ToolFunction

  constructor(func: ToolFunction) {
    this.function = func
  }
}

export enum ToolSourceType {
  BUILTIN = 'builtin',
  MCP = 'mcp'
}

export enum ToolPermissionLevel {
  READ = 'read',
  WRITE = 'write'
}

// 工具调用（AI 返回）
@ObservedV2
export class ToolCall {
  @Trace id: string = ''
  @Trace type: string = 'function'
  @Trace functionName: string = ''
  @Trace arguments: string = ''
  @Trace toolId: string = ''
  @Trace displayName: string = ''
  @Trace sourceType: string = ToolSourceType.BUILTIN
  @Trace sourceLabel: string = ''
  @Trace permissionLevel: string = ToolPermissionLevel.READ

  constructor(
    id: string = '',
    functionName: string = '',
    args: string = '',
    toolId: string = '',
    displayName: string = '',
    sourceType: string = ToolSourceType.BUILTIN,
    sourceLabel: string = '',
    permissionLevel: string = ToolPermissionLevel.READ
  ) {
    this.id = id
    this.functionName = functionName
    this.arguments = args
    this.toolId = toolId !== '' ? toolId : functionName
    this.displayName = displayName !== '' ? displayName : functionName
    this.sourceType = sourceType !== '' ? sourceType : ToolSourceType.BUILTIN
    this.sourceLabel = sourceLabel
    this.permissionLevel = permissionLevel !== '' ? permissionLevel : ToolPermissionLevel.READ
  }
}

// 工具执行结果
export class ToolResult {
  toolCallId: string = ''
  content: string = ''
  isError: boolean = false
  displayName: string = ''
  sourceLabel: string = ''
  // Runtime-only model inputs; consumed by the next request, not tool-event JSON.
  inputAttachments: MessageAttachment[] = []

  constructor(
    toolCallId: string = '',
    content: string = '',
    isError: boolean = false,
    displayName: string = '',
    sourceLabel: string = ''
  ) {
    this.toolCallId = toolCallId
    this.content = content
    this.isError = isError
    this.displayName = displayName
    this.sourceLabel = sourceLabel
  }
}

// AI 单条消息内部的展示时间线。聚合字段 content/reasoningContent 仍只保存最后一轮，
// 这里额外保留工具循环中的历史思考、输出和工具调用顺序，供用户随时切换展示方式。
export enum AssistantResponseSegmentType {
  REASONING = 'reasoning',
  CONTENT = 'content',
  TOOL_CALLS = 'tool_calls',
  CONTEXT_COMPACTION = 'context_compaction',
  USER_GUIDANCE = 'user_guidance'
}

export interface MessageAttachmentJson {
  id: string
  type: string
  name: string
  filePath: string
  mimeType: string
  size: number
  imageWidth?: number
  imageHeight?: number
}

export interface AssistantResponseSegmentJson {
  id: string
  type: string
  content: string
  toolCallIds: string[]
  replyAnnotations?: ReplyAnnotation[]
  attachments?: MessageAttachmentJson[]
}

@ObservedV2
export class AssistantResponseSegment {
  @Trace id: string
  @Trace type: string
  @Trace content: string
  @Trace toolCallIds: string[]
  @Trace replyAnnotations: ReplyAnnotation[] = []
  @Trace attachments: MessageAttachment[] = []

  constructor(id: string = '', type: string = AssistantResponseSegmentType.CONTENT, content: string = '',
    toolCallIds: string[] = []) {
    this.id = id
    this.type = type
    this.content = content
    this.toolCallIds = toolCallIds
  }

  static fromJson(json: AssistantResponseSegmentJson): AssistantResponseSegment {
    const type = json.type === AssistantResponseSegmentType.REASONING ||
      json.type === AssistantResponseSegmentType.TOOL_CALLS ||
      json.type === AssistantResponseSegmentType.CONTEXT_COMPACTION ||
      json.type === AssistantResponseSegmentType.USER_GUIDANCE
      ? json.type : AssistantResponseSegmentType.CONTENT
    const segment = new AssistantResponseSegment(json.id || '', type, json.content || '', json.toolCallIds || [])
    segment.replyAnnotations = normalizeReplyAnnotations(json.replyAnnotations)
    if (Array.isArray(json.attachments)) {
      const restored: MessageAttachment[] = []
      for (let i = 0; i < json.attachments.length; i++) {
        const item = json.attachments[i]
        if (!item) {
          continue
        }
        const attachment = new MessageAttachment(
          item.id || '',
          item.type === AttachmentType.IMAGE ? AttachmentType.IMAGE : AttachmentType.FILE,
          item.name || '',
          item.filePath || '',
          item.mimeType || '',
          item.size || 0
        )
        attachment.imageWidth = item.imageWidth || 0
        attachment.imageHeight = item.imageHeight || 0
        restored.push(attachment)
      }
      segment.attachments = restored
    }
    return segment
  }

  toJson(): AssistantResponseSegmentJson {
    let serializedAttachments: MessageAttachmentJson[] | undefined = undefined
    if (this.attachments.length > 0) {
      serializedAttachments = []
      for (let i = 0; i < this.attachments.length; i++) {
        const item = this.attachments[i]
        serializedAttachments.push({
          id: item.id,
          type: item.type,
          name: item.name,
          filePath: item.filePath,
          mimeType: item.mimeType,
          size: item.size,
          imageWidth: item.imageWidth > 0 ? item.imageWidth : undefined,
          imageHeight: item.imageHeight > 0 ? item.imageHeight : undefined
        })
      }
    }
    return {
      id: this.id,
      type: this.type,
      content: this.content,
      toolCallIds: this.toolCallIds.slice(),
      replyAnnotations: this.replyAnnotations.length > 0 ? this.replyAnnotations : undefined,
      attachments: serializedAttachments
    }
  }
}

// 工具配置（用于 UI 开关管理）
@ObservedV2
export class ToolConfig {
  @Trace id: string = ''           // 工具唯一标识，如 'web_search'
  @Trace name: string = ''         // 显示名称，如 '联网搜索'
  @Trace description: string = ''  // 工具描述
  @Trace icon: Resource | null = null  // 图标
  @Trace enabled: boolean = false  // 是否启用
  @Trace requiresSetup: boolean = false  // 是否需要额外配置
  @Trace sourceType: string = ToolSourceType.BUILTIN
  @Trace sourceId: string = ''
  @Trace functionName: string = ''
  @Trace sourceLabel: string = ''
  @Trace permissionLevel: string = ToolPermissionLevel.READ
  @Trace requiresUserApproval: boolean = false
  @Trace approvalRequiredActions: string[] = []

  constructor(
    id: string = '',
    name: string = '',
    description: string = '',
    icon: Resource | null = null,
    enabled: boolean = false,
    requiresSetup: boolean = false,
    sourceType: string = ToolSourceType.BUILTIN,
    sourceId: string = '',
    functionName: string = '',
    sourceLabel: string = '',
    permissionLevel: string = ToolPermissionLevel.READ,
    requiresUserApproval: boolean = false,
    approvalRequiredActions: string[] = []
  ) {
    this.id = id
    this.name = name
    this.description = description
    this.icon = icon
    this.enabled = enabled
    this.requiresSetup = requiresSetup
    this.sourceType = sourceType !== '' ? sourceType : ToolSourceType.BUILTIN
    this.sourceId = sourceId
    this.functionName = functionName !== '' ? functionName : id
    this.sourceLabel = sourceLabel
    this.permissionLevel = permissionLevel !== '' ? permissionLevel : ToolPermissionLevel.READ
    this.requiresUserApproval = requiresUserApproval
    this.approvalRequiredActions = approvalRequiredActions.slice()
  }
}

// 供应商图标类型
export enum ProviderIconType {
  SVG = 'svg',        // SVG 图标（预设供应商）
  TEXT = 'text',      // 文字图标（自动生成或自定义）
  IMAGE = 'image'     // 自定义图片
}

// 模型角色枚举（用于默认模型配置）
export enum ModelRole {
  CHAT = 'chat',
  TITLE = 'title',
  SEARCH_OPTIMIZATION = 'search_optimization',
  DITTO = 'ditto'
}

// 推理级别枚举
export enum ReasoningLevel {
  OFF = 'off',           // 关闭推理
  AUTO = 'auto',         // 自动推理
  MINIMAL = 'minimal',
  LOW = 'low',           // 轻度推理
  MEDIUM = 'medium',     // 中度推理
  HIGH = 'high',         // 重度推理
  XHIGH = 'xhigh',
  MAX = 'max'
}

// 默认模型配置类
@ObservedV2
export class DefaultModelConfig {
  @Trace modelId: string = ''
  @Trace providerId: string = ''
  @Trace modelName: string = ''
  @Trace providerName: string = ''

  constructor(modelId: string = '', providerId: string = '', modelName: string = '', providerName: string = '') {
    this.modelId = modelId
    this.providerId = providerId
    this.modelName = modelName
    this.providerName = providerName
  }

  isConfigured(): boolean {
    return this.modelId !== '' && this.providerId !== ''
  }

  getDisplayName(): string {
    if (this.modelName !== '') {
      return this.modelName
    }
    if (this.modelId !== '') {
      return this.modelId
    }
    return ''
  }
}

// ============ 模型能力相关枚举 ============

// 模型类型
export enum ModelType {
  CHAT = 'chat',           // 聊天模型
  EMBEDDING = 'embedding'  // 嵌入模型
}

// 输入模式
export enum InputMode {
  TEXT = 'text',     // 纯文本
  VISION = 'vision'  // 支持图片输入
}

// 输出模式
export enum OutputMode {
  TEXT = 'text',   // 文本输出
  IMAGE = 'image'  // 图片生成
}

// ============ 模型能力配置 ============
@ObservedV2
export class ModelCapabilities {
  @Trace reasoningEfforts: string[] = []
  @Trace catalogReasoningEfforts: string[] = []
  @Trace customReasoningEfforts: string[] = []

  getDetectedReasoningEfforts(): string[] {
    return this.reasoningEfforts.length > 0 ? this.reasoningEfforts : this.catalogReasoningEfforts
  }

  getReasoningEfforts(): string[] {
    return this.customReasoningEfforts.length > 0 ? this.customReasoningEfforts : this.getDetectedReasoningEfforts()
  }
  @Trace supportsTools: boolean      // 支持工具调用/Function Calling
  @Trace supportsReasoning: boolean  // 支持推理/思维链（如 o1, DeepSeek R1）
  @Trace supportsWebSearch: boolean  // 支持联网搜索
  @Trace supportsVision: boolean     // 支持图片输入
  @Trace supportsDocuments: boolean  // 支持原生文档/PDF 输入
  @Trace supportsStreaming: boolean  // 支持流式输出

  constructor(
    supportsTools: boolean = false,
    supportsReasoning: boolean = false,
    supportsWebSearch: boolean = false,
    supportsVision: boolean = false,
    supportsDocuments: boolean = false,
    supportsStreaming: boolean = true
  ) {
    this.supportsTools = supportsTools
    this.supportsReasoning = supportsReasoning
    this.supportsWebSearch = supportsWebSearch
    this.supportsVision = supportsVision
    this.supportsDocuments = supportsDocuments
    this.supportsStreaming = supportsStreaming
  }

  // 从 JSON 对象创建
  static fromJson(json: ModelCapabilitiesJson): ModelCapabilities {
    const capabilities = new ModelCapabilities(
      json.supportsTools,
      json.supportsReasoning,
      json.supportsWebSearch,
      json.supportsVision,
      json.supportsDocuments === true,
      json.supportsStreaming
    )
    capabilities.reasoningEfforts = Array.isArray(json.reasoningEfforts) ? json.reasoningEfforts.slice() : []
    capabilities.catalogReasoningEfforts = Array.isArray(json.catalogReasoningEfforts) ? json.catalogReasoningEfforts.slice() : []
    capabilities.customReasoningEfforts = Array.isArray(json.customReasoningEfforts) ? json.customReasoningEfforts.slice() : []
    return capabilities
  }

  // 转换为 JSON 对象
  toJson(): ModelCapabilitiesJson {
    const json: ModelCapabilitiesJson = {
      reasoningEfforts: this.reasoningEfforts.slice(),
      catalogReasoningEfforts: this.catalogReasoningEfforts.slice(),
      customReasoningEfforts: this.customReasoningEfforts.slice(),
      supportsTools: this.supportsTools,
      supportsReasoning: this.supportsReasoning,
      supportsWebSearch: this.supportsWebSearch,
      supportsVision: this.supportsVision,
      supportsDocuments: this.supportsDocuments,
      supportsStreaming: this.supportsStreaming
    }
    return json
  }
}

// 模型能力 JSON 接口
export interface ModelCapabilitiesJson {
  reasoningEfforts?: string[]
  catalogReasoningEfforts?: string[]
  customReasoningEfforts?: string[]
  supportsTools: boolean
  supportsReasoning: boolean
  supportsWebSearch: boolean
  supportsVision: boolean
  supportsDocuments?: boolean
  supportsStreaming: boolean
}

// ============ 模型默认参数 ============
@ObservedV2
export class ModelParameters {
  @Trace enabled: boolean
  @Trace temperature: number         // 温度 0-2
  @Trace topP: number               // Top P 0-1
  @Trace maxTokens: number          // 最大输出 Token
  @Trace presencePenalty: number    // 存在惩罚 -2 到 2
  @Trace frequencyPenalty: number   // 频率惩罚 -2 到 2

  constructor(
    temperature: number = 0.7,
    topP: number = 1.0,
    maxTokens: number = DEFAULT_MAX_OUTPUT_TOKENS,
    presencePenalty: number = 0,
    frequencyPenalty: number = 0,
    enabled: boolean = true
  ) {
    this.enabled = enabled
    this.temperature = temperature
    this.topP = topP
    this.maxTokens = maxTokens
    this.presencePenalty = presencePenalty
    this.frequencyPenalty = frequencyPenalty
  }

  // 从 JSON 对象创建
  static fromJson(json: ModelParametersJson): ModelParameters {
    return new ModelParameters(
      json.temperature,
      json.topP,
      json.maxTokens,
      json.presencePenalty,
      json.frequencyPenalty,
      json.enabled !== false
    )
  }

  // 转换为 JSON 对象
  toJson(): ModelParametersJson {
    const json: ModelParametersJson = {
      enabled: this.enabled,
      temperature: this.temperature,
      topP: this.topP,
      maxTokens: this.maxTokens,
      presencePenalty: this.presencePenalty,
      frequencyPenalty: this.frequencyPenalty
    }
    return json
  }

  // 重置为默认值
  reset(): void {
    this.temperature = 0.7
    this.topP = 1.0
    this.maxTokens = DEFAULT_MAX_OUTPUT_TOKENS
    this.presencePenalty = 0
    this.frequencyPenalty = 0
  }
}

// 模型参数 JSON 接口
export interface ModelParametersJson {
  enabled?: boolean
  temperature: number
  topP: number
  maxTokens: number
  presencePenalty: number
  frequencyPenalty: number
}

// 搜索引擎类型枚举
export enum SearchEngine {
  BING = 'bing',
  BRAVE = 'brave',
  EXA = 'exa',
  TAVILY = 'tavily',
  BOCHA = 'bocha',
  DEEPSEEK = 'deepseek',
  CUSTOM = 'custom'
}

// 搜索服务配置类
@ObservedV2
export class SearchServiceConfig {
  @Trace enabled: boolean = true
  @Trace searchEngine: SearchEngine = SearchEngine.BING
  @Trace maxResults: number = 10
  @Trace timeout: number = 5000
  @Trace autoTestConnection: boolean = true

  constructor() {
    this.enabled = true
    this.searchEngine = SearchEngine.BING
    this.maxResults = 10
    this.timeout = 5000
    this.autoTestConnection = true
  }
}

// 搜索引用项
@ObservedV2
export class SearchReference {
  @Trace id: string
  @Trace title: string
  @Trace url: string
  @Trace snippet: string
  @Trace timestamp: number

  constructor(id: string, title: string, url: string, snippet: string) {
    this.id = id
    this.title = title
    this.url = url
    this.snippet = snippet
    this.timestamp = Date.now()
  }
}

// 附件类型枚举
export enum AttachmentType {
  IMAGE = 'image',
  FILE = 'file'
}

// 应用侧自动上下文压缩在助手气泡中的展示状态
export enum ContextCompactionUiState {
  NONE = '',
  COMPACTING = 'compacting',
  COMPLETED = 'completed'
}

// 附件信息
export class MessageAttachment {
  id: string
  type: AttachmentType
  name: string           // 文件名
  filePath: string       // 应用沙箱中的文件路径
  mimeType: string       // MIME 类型
  size: number           // 文件大小（字节）
  imageWidth: number = 0
  imageHeight: number = 0
  // 临时字段：用于发送 API 前加载
  base64Data: string = ''

  constructor(
    id: string,
    type: AttachmentType,
    name: string,
    filePath: string,
    mimeType: string,
    size: number = 0
  ) {
    this.id = id
    this.type = type
    this.name = name
    this.filePath = filePath
    this.mimeType = mimeType
    this.size = size
  }
}

// 聊天消息模型
@ObservedV2
export class ChatMessage {
  @Trace id: string
  @Trace role: MessageRole
  @Trace content: string
  @Trace replyAnnotations: ReplyAnnotation[] = []
  @Trace timestamp: number
  @Trace modelName: string
  // 模型 ID（用于图标匹配等）
  @Trace modelId: string
  // 生成时的计费快照与预估用量（用于消息展示和历史统计）
  @Trace billingEnabled: boolean
  @Trace billingCurrency: string
  @Trace inputPricePerMillion: number
  @Trace outputPricePerMillion: number
  @Trace estimatedInputTokens: number
  @Trace estimatedOutputTokens: number
  @Trace estimatedCost: number
  // 供应商真实 usage 的互斥输入分桶；没有 usage 的估算轮次不写入这些字段。
  @Trace uncachedInputTokens: number
  @Trace cacheReadTokens: number
  @Trace cacheWriteTokens: number
  // 运行时字段：发送链路已按真实请求逐轮统计时，UI 计费回调不得再用可见历史覆盖。
  @Trace tokenUsageTracked: boolean
  // 仅当所有轮次的累计值均来自供应商 usage 时为 true。
  @Trace tokenUsageExact: boolean
  @Trace generationStartedAt: number = 0
  @Trace generationDurationMs: number = -1 // 旧消息没有计时记录，0 表示有记录且不足 1 毫秒
  @Trace modelDurationMs: number = -1 // 主模型已完成的请求耗时，旧消息没有分段计时
  @Trace modelRoundStartedAt: number = -1 // 仅运行时使用，工具执行期间为 -1
  @Trace modelRoundFirstTokenAt: number = -1 // 仅运行时使用，当前轮次首个 token 到达时间戳
  @Trace ttftDurationMs: number = -1 // 主模型各轮首 token 耗时累计（毫秒），-1 表示未记录
  @Trace ttftRoundCount: number = 0 // 已记录首 token 耗时的主模型轮次数
  @Trace auxiliaryOutputTokens: number = 0 // 计入总用量的子智能体与上下文压缩输出
  // 推理内容（用于支持 o1, DeepSeek R1 等推理模型）
  @Trace reasoningContent: string
  // 对话树父消息 ID（指向对话链中的前驱消息，根消息为空）
  // 同一 parentId 的多条消息互为"版本"（兄弟），用于消息级多版本切换
  @Trace parentId: string
  // 以下两个为运行时展示字段（不持久化）：该消息在其兄弟版本中的序号与总数
  @Trace versionIndex: number = 0
  @Trace versionCount: number = 1
  // 附件列表（图片、文件等）
  @Trace attachments: MessageAttachment[]
  // 是否正在生成中（用于 UI 显示动态效果）
  @Trace isGenerating: boolean
  // 联网搜索引用数据
  @Trace searchReferences: SearchReference[]
  // 搜索查询内容
  @Trace searchQuery: string
  // 搜索引擎名称
  @Trace searchEngine: string
  // 搜索来源：manual(手动) / tool(工具调用)
  @Trace searchSource: string
  // 是否正在搜索
  @Trace isSearching: boolean
  // 应用侧自动上下文压缩状态（完成状态会持久化，用于恢复结果栏）
  @Trace contextCompactionState: ContextCompactionUiState
  // Function Calling 相关字段
  @Trace toolCalls: ToolCall[]      // AI 请求的工具调用
  @Trace toolResults: ToolResult[]  // 工具执行结果
  @Trace responseSegments: AssistantResponseSegment[] // AI 消息内部按生成顺序保留的展示时间线
  @Trace toolCallId: string         // 用于 tool 角色消息，关联到对应的 tool_call
  @Trace documentToolHint: string   // 用户消息上的文档工具提示（不作为正文发送）

  constructor(id: string, role: MessageRole, content: string, modelName: string = '', modelId: string = '') {
    this.id = id
    this.role = role
    this.content = content
    this.timestamp = Date.now()
    this.modelName = modelName
    this.modelId = modelId
    this.billingEnabled = false
    this.billingCurrency = ''
    this.inputPricePerMillion = 0
    this.outputPricePerMillion = 0
    this.estimatedInputTokens = 0
    this.estimatedOutputTokens = 0
    this.estimatedCost = 0
    this.uncachedInputTokens = 0
    this.cacheReadTokens = 0
    this.cacheWriteTokens = 0
    this.tokenUsageTracked = false
    this.tokenUsageExact = false
    this.reasoningContent = ''
    this.parentId = ''
    this.versionIndex = 0
    this.versionCount = 1
    this.attachments = []
    this.isGenerating = false
    this.searchReferences = []
    this.searchQuery = ''
    this.searchEngine = ''
    this.searchSource = ''
    this.isSearching = false
    this.contextCompactionState = ContextCompactionUiState.NONE
    this.toolCalls = []
    this.toolResults = []
    this.responseSegments = []
    this.toolCallId = ''
    this.documentToolHint = ''
  }

  startGeneration(startedAt: number = Date.now()): void {
    this.generationStartedAt = startedAt
    this.generationDurationMs = -1
    this.modelDurationMs = 0
    this.modelRoundStartedAt = -1
    this.modelRoundFirstTokenAt = -1
    this.ttftDurationMs = -1
    this.ttftRoundCount = 0
    this.auxiliaryOutputTokens = 0
    this.isGenerating = true
  }

  elapsedGenerationMs(now: number = Date.now()): number {
    return this.isGenerating && this.generationStartedAt > 0 ?
      Math.max(0, now - this.generationStartedAt) : this.generationDurationMs
  }

  elapsedModelGenerationMs(now: number = Date.now()): number {
    return this.modelRoundStartedAt < 0 ? this.modelDurationMs :
      this.modelDurationMs + Math.max(0, now - this.modelRoundStartedAt)
  }

  beginModelRound(now: number = Date.now()): void {
    if (!this.isGenerating) {
      return
    }
    this.modelRoundStartedAt = now
    this.modelRoundFirstTokenAt = -1
  }

  recordModelFirstToken(now: number = Date.now()): boolean {
    if (!this.isGenerating || this.modelRoundStartedAt < 0 || this.modelRoundFirstTokenAt >= 0) {
      return false
    }
    this.modelRoundFirstTokenAt = now
    const roundTtftMs = Math.max(0, now - this.modelRoundStartedAt)
    this.ttftDurationMs = this.ttftDurationMs < 0 ? roundTtftMs : this.ttftDurationMs + roundTtftMs
    this.ttftRoundCount += 1
    return true
  }

  finishModelRound(now: number = Date.now()): void {
    if (this.modelRoundStartedAt >= 0) {
      this.modelDurationMs = this.elapsedModelGenerationMs(now)
      this.modelRoundStartedAt = -1
    }
    this.modelRoundFirstTokenAt = -1
  }

  finishGeneration(now: number = Date.now()): void {
    this.finishModelRound(now)
    this.generationDurationMs = this.elapsedGenerationMs(now)
    this.isGenerating = false
  }

  // 检查是否有推理内容
  hasReasoningContent(): boolean {
    return this.reasoningContent.length > 0
  }

  isStreamingReasoning(): boolean {
    if (!this.isGenerating || this.role !== MessageRole.ASSISTANT || this.isSearching) {
      return false
    }
    const segments = this.responseSegments
    if (segments.length > 0) {
      return segments[segments.length - 1].type === AssistantResponseSegmentType.REASONING
    }
    return this.hasReasoningContent() && this.content.length === 0 && !this.hasToolCalls()
  }

  // 检查是否有附件
  hasAttachments(): boolean {
    return this.attachments.length > 0
  }

  // 获取图片附件
  getImageAttachments(): MessageAttachment[] {
    return this.attachments.filter(a => a.type === AttachmentType.IMAGE)
  }

  // 添加附件
  addAttachment(attachment: MessageAttachment): void {
    this.attachments.push(attachment)
  }

  // 检查是否有搜索引用
  hasSearchReferences(): boolean {
    return this.searchReferences.length > 0
  }

  // 检查是否有工具调用
  hasToolCalls(): boolean {
    return this.toolCalls.length > 0
  }
}

export interface BillingTimePeriodJson {
  startMinutes: number
  endMinutes: number
}

export class BillingTimePeriod {
  startMinutes: number
  endMinutes: number

  constructor(startMinutes: number = 0, endMinutes: number = 0) {
    this.startMinutes = BillingTimePeriod.normalizeMinute(startMinutes)
    this.endMinutes = BillingTimePeriod.normalizeMinute(endMinutes)
  }

  static fromJson(json: BillingTimePeriodJson): BillingTimePeriod {
    return new BillingTimePeriod(json.startMinutes, json.endMinutes)
  }

  toJson(): BillingTimePeriodJson {
    return {
      startMinutes: this.startMinutes,
      endMinutes: this.endMinutes
    }
  }

  private static normalizeMinute(minutes: number): number {
    if (!Number.isFinite(minutes)) {
      return 0
    }
    return Math.max(0, Math.min(1439, Math.floor(minutes)))
  }
}

// 模型信息
@ObservedV2
export class ModelInfo {
  @Trace id: string
  @Trace name: string
  @Trace contextLength: number
  @Trace isEnabled: boolean
  @Trace isRecommended: boolean

  // 新增字段：模型类型和模式
  @Trace modelType: ModelType
  @Trace inputMode: InputMode
  @Trace outputMode: OutputMode

  // 新增字段：能力配置
  @Trace capabilities: ModelCapabilities

  // 新增字段：默认参数
  @Trace parameters: ModelParameters

  // 推理请求策略覆盖（空字符串表示沿用自动推断）
  @Trace reasoningStrategyOverride: string
  // 模型计费配置，价格单位为“币种 / 百万 Token”
  @Trace billingEnabled: boolean
  @Trace billingCurrency: string
  @Trace inputPricePerMillion: number
  @Trace outputPricePerMillion: number
  // 开启后，供应商返回的 cacheReadTokens 使用独立缓存读取价；缓存写入仍按输入价。
  @Trace billingCacheHitEnabled: boolean
  @Trace cacheReadPricePerMillion: number
  // 峰谷计费以设备本地时间的“分钟/日”为边界，价格仍为“币种 / 百万 Token”
  @Trace billingTimeOfUseEnabled: boolean
  @Trace billingRestDayOffPeakEnabled: boolean
  @Trace billingPeakPeriods: BillingTimePeriod[]
  @Trace billingPeakInputPricePerMillion: number
  @Trace billingPeakOutputPricePerMillion: number
  @Trace billingPeakCacheReadPricePerMillion: number
  @Trace billingOffPeakInputPricePerMillion: number
  @Trace billingOffPeakOutputPricePerMillion: number
  @Trace billingOffPeakCacheReadPricePerMillion: number

  constructor(
    id: string,
    name: string,
    contextLength: number = 0,
    isEnabled: boolean = false,
    isRecommended: boolean = false
  ) {
    this.id = id
    this.name = name
    this.contextLength = contextLength
    this.isEnabled = isEnabled
    this.isRecommended = isRecommended

    // 初始化新字段（使用默认值，不再自动推断）
    this.modelType = ModelType.CHAT
    this.inputMode = InputMode.TEXT
    this.outputMode = OutputMode.TEXT
    this.capabilities = new ModelCapabilities()
    this.parameters = new ModelParameters()
    this.reasoningStrategyOverride = ''
    this.billingEnabled = false
    this.billingCurrency = 'CNY'
    this.inputPricePerMillion = 0
    this.outputPricePerMillion = 0
    this.billingCacheHitEnabled = false
    this.cacheReadPricePerMillion = 0
    this.billingTimeOfUseEnabled = false
    this.billingRestDayOffPeakEnabled = false
    this.billingPeakPeriods = [new BillingTimePeriod(8 * 60, 22 * 60)]
    this.billingPeakInputPricePerMillion = 0
    this.billingPeakOutputPricePerMillion = 0
    this.billingPeakCacheReadPricePerMillion = 0
    this.billingOffPeakInputPricePerMillion = 0
    this.billingOffPeakOutputPricePerMillion = 0
    this.billingOffPeakCacheReadPricePerMillion = 0
  }

  // 从扩展 JSON 对象创建
  static fromExtendedJson(json: ModelInfoExtendedJson): ModelInfo {
    const model = new ModelInfo(
      json.id,
      json.name,
      json.contextLength,
      json.isEnabled,
      json.isRecommended
    )

    // 恢复类型和模式
    if (json.modelType !== undefined) {
      model.modelType = json.modelType === 'embedding' ? ModelType.EMBEDDING : ModelType.CHAT
    }
    if (json.inputMode !== undefined) {
      model.inputMode = json.inputMode === 'vision' ? InputMode.VISION : InputMode.TEXT
    }
    if (json.outputMode !== undefined) {
      model.outputMode = json.outputMode === 'image' ? OutputMode.IMAGE : OutputMode.TEXT
    }

    // 恢复能力配置
    if (json.capabilities !== undefined) {
      model.capabilities = ModelCapabilities.fromJson(json.capabilities)
    }

    // 恢复参数配置
    if (json.parameters !== undefined) {
      model.parameters = ModelParameters.fromJson(json.parameters)
    }
    if (json.reasoningStrategyOverride !== undefined) {
      model.reasoningStrategyOverride = json.reasoningStrategyOverride
    }
    if (json.billingEnabled !== undefined) {
      model.billingEnabled = json.billingEnabled
    }
    if (json.billingCurrency !== undefined && json.billingCurrency.trim() !== '') {
      model.billingCurrency = json.billingCurrency.trim().toUpperCase()
    }
    if (json.inputPricePerMillion !== undefined && Number.isFinite(json.inputPricePerMillion)) {
      model.inputPricePerMillion = Math.max(0, json.inputPricePerMillion)
    }
    if (json.outputPricePerMillion !== undefined && Number.isFinite(json.outputPricePerMillion)) {
      model.outputPricePerMillion = Math.max(0, json.outputPricePerMillion)
    }
    if (json.billingCacheHitEnabled !== undefined) {
      model.billingCacheHitEnabled = json.billingCacheHitEnabled
    }
    if (json.cacheReadPricePerMillion !== undefined && Number.isFinite(json.cacheReadPricePerMillion)) {
      model.cacheReadPricePerMillion = Math.max(0, json.cacheReadPricePerMillion)
    }
    if (json.billingTimeOfUseEnabled !== undefined) {
      model.billingTimeOfUseEnabled = json.billingTimeOfUseEnabled
    }
    if (json.billingRestDayOffPeakEnabled !== undefined) {
      model.billingRestDayOffPeakEnabled = json.billingRestDayOffPeakEnabled
    }
    if (json.billingPeakPeriods !== undefined && json.billingPeakPeriods.length > 0) {
      const periods: BillingTimePeriod[] = []
      const count = Math.min(3, json.billingPeakPeriods.length)
      for (let i = 0; i < count; i++) {
        periods.push(BillingTimePeriod.fromJson(json.billingPeakPeriods[i]))
      }
      model.billingPeakPeriods = periods
    } else if (json.billingPeakStartMinutes !== undefined && json.billingPeakEndMinutes !== undefined) {
      // 兼容早期单时段配置。
      model.billingPeakPeriods = [new BillingTimePeriod(
        json.billingPeakStartMinutes,
        json.billingPeakEndMinutes
      )]
    }
    if (json.billingPeakInputPricePerMillion !== undefined &&
      Number.isFinite(json.billingPeakInputPricePerMillion)) {
      model.billingPeakInputPricePerMillion = Math.max(0, json.billingPeakInputPricePerMillion)
    }
    if (json.billingPeakOutputPricePerMillion !== undefined &&
      Number.isFinite(json.billingPeakOutputPricePerMillion)) {
      model.billingPeakOutputPricePerMillion = Math.max(0, json.billingPeakOutputPricePerMillion)
    }
    if (json.billingPeakCacheReadPricePerMillion !== undefined &&
      Number.isFinite(json.billingPeakCacheReadPricePerMillion)) {
      model.billingPeakCacheReadPricePerMillion = Math.max(0, json.billingPeakCacheReadPricePerMillion)
    }
    if (json.billingOffPeakInputPricePerMillion !== undefined &&
      Number.isFinite(json.billingOffPeakInputPricePerMillion)) {
      model.billingOffPeakInputPricePerMillion = Math.max(0, json.billingOffPeakInputPricePerMillion)
    }
    if (json.billingOffPeakOutputPricePerMillion !== undefined &&
      Number.isFinite(json.billingOffPeakOutputPricePerMillion)) {
      model.billingOffPeakOutputPricePerMillion = Math.max(0, json.billingOffPeakOutputPricePerMillion)
    }
    if (json.billingOffPeakCacheReadPricePerMillion !== undefined &&
      Number.isFinite(json.billingOffPeakCacheReadPricePerMillion)) {
      model.billingOffPeakCacheReadPricePerMillion = Math.max(0, json.billingOffPeakCacheReadPricePerMillion)
    }

    return model
  }

  // 转换为扩展 JSON 对象
  toExtendedJson(): ModelInfoExtendedJson {
    const json: ModelInfoExtendedJson = {
      id: this.id,
      name: this.name,
      contextLength: this.contextLength,
      isEnabled: this.isEnabled,
      isRecommended: this.isRecommended,
      modelType: this.modelType,
      inputMode: this.inputMode,
      outputMode: this.outputMode,
      capabilities: this.capabilities.toJson(),
      parameters: this.parameters.toJson(),
      reasoningStrategyOverride: this.reasoningStrategyOverride,
      billingEnabled: this.billingEnabled,
      billingCurrency: this.billingCurrency,
      inputPricePerMillion: this.inputPricePerMillion,
      outputPricePerMillion: this.outputPricePerMillion,
      billingCacheHitEnabled: this.billingCacheHitEnabled,
      cacheReadPricePerMillion: this.cacheReadPricePerMillion,
      billingTimeOfUseEnabled: this.billingTimeOfUseEnabled,
      billingRestDayOffPeakEnabled: this.billingRestDayOffPeakEnabled,
      billingPeakPeriods: this.billingPeakPeriods.slice(0, 3)
        .map((period: BillingTimePeriod): BillingTimePeriodJson => period.toJson()),
      billingPeakInputPricePerMillion: this.billingPeakInputPricePerMillion,
      billingPeakOutputPricePerMillion: this.billingPeakOutputPricePerMillion,
      billingPeakCacheReadPricePerMillion: this.billingPeakCacheReadPricePerMillion,
      billingOffPeakInputPricePerMillion: this.billingOffPeakInputPricePerMillion,
      billingOffPeakOutputPricePerMillion: this.billingOffPeakOutputPricePerMillion,
      billingOffPeakCacheReadPricePerMillion: this.billingOffPeakCacheReadPricePerMillion
    }
    return json
  }
}

// 扩展的模型信息 JSON 接口
export interface ModelInfoExtendedJson {
  id: string
  name: string
  contextLength: number
  isEnabled: boolean
  isRecommended: boolean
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
  // 兼容早期单时段配置；新数据统一写入 billingPeakPeriods。
  billingPeakStartMinutes?: number
  billingPeakEndMinutes?: number
  billingPeakInputPricePerMillion?: number
  billingPeakOutputPricePerMillion?: number
  billingPeakCacheReadPricePerMillion?: number
  billingOffPeakInputPricePerMillion?: number
  billingOffPeakOutputPricePerMillion?: number
  billingOffPeakCacheReadPricePerMillion?: number
}

// 模型提供商类型
export enum ProviderType {
  OPENAI = 'openai',
  ANTHROPIC = 'anthropic',
  AZURE = 'azure',
  DEEPSEEK = 'deepseek',
  OLLAMA = 'ollama',
  LMSTUDIO = 'lmstudio',
  CUSTOM = 'custom'
}

// API 接口风格
export enum ApiStyle {
  OPENAI = 'openai',      // OpenAI 兼容格式
  ANTHROPIC = 'anthropic', // Claude/Anthropic 格式
  GOOGLE = 'google'        // Google Gemini 格式
}

// OpenAI 风格供应商的传输协议
export enum OpenAITransport {
  CHAT_COMPLETIONS = 'chat_completions',
  RESPONSES = 'responses'
}

// 服务商分类：常规服务商 / Coding Plan
export enum ProviderCategory {
  STANDARD = 'standard',
  CODING_PLAN = 'coding_plan'
}

export function normalizeProviderCategory(raw?: string): ProviderCategory {
  return raw === ProviderCategory.CODING_PLAN ? ProviderCategory.CODING_PLAN : ProviderCategory.STANDARD
}

// 模型提供商信息
@ObservedV2
export class ModelProvider {
  @Trace id: string
  @Trace name: string
  @Trace type: ProviderType
  @Trace apiStyle: ApiStyle
  @Trace apiKey: string
  @Trace requiresApiKey: boolean
  @Trace baseUrl: string
  @Trace isConnected: boolean
  @Trace isExpanded: boolean
  @Trace models: ModelInfo[]
  @Trace iconSymbol: string
  @Trace brandColor: Resource
  // 新增字段
  @Trace isPreset: boolean     // 是否为预设供应商（不可删除）
  @Trace iconPath: string      // SVG 图标路径（相对于 assets/icons/）
  @Trace apiPath: string       // API 路径（可选，如 /chat/completions）
  @Trace openaiTransport: OpenAITransport
  @Trace customHeadersJson: string  // 服务商级自定义请求头 JSON
  // 图标类型相关字段
  @Trace iconType: ProviderIconType = ProviderIconType.SVG
  @Trace textIcon: string = ''
  @Trace textIconBgColor: string = ''
  @Trace customImagePath: string = ''
  // 余额查询配置（JSON 字符串，结构见 ProviderBalanceService.ProviderBalanceConfig）
  @Trace balanceConfigJson: string = ''
  // 服务商分组分类（标准服务商 / Coding Plan）
  @Trace category: ProviderCategory = ProviderCategory.STANDARD

  constructor(
    id: string,
    name: string,
    type: ProviderType,
    iconSymbol: string,
    brandColor: Resource,
    baseUrl: string = '',
    apiStyle: ApiStyle = ApiStyle.OPENAI
  ) {
    this.id = id
    this.name = name
    this.type = type
    this.apiStyle = apiStyle
    this.apiKey = ''
    this.requiresApiKey = true
    this.baseUrl = baseUrl
    this.isConnected = false
    this.isExpanded = false
    this.models = []
    this.iconSymbol = iconSymbol
    this.brandColor = brandColor
    // 初始化新字段
    this.isPreset = false
    this.iconPath = ''
    this.apiPath = ''
    this.openaiTransport = OpenAITransport.CHAT_COMPLETIONS
    this.customHeadersJson = ''
    // 初始化图标类型字段
    this.iconType = ProviderIconType.SVG
    this.textIcon = ''
    this.textIconBgColor = ''
    this.customImagePath = ''
    this.balanceConfigJson = ''
    this.category = ProviderCategory.STANDARD
  }
}

// 对话会话
@ObservedV2
export class ChatSession {
  @Trace id: string
  @Trace title: string
  @Trace iconCategory: string = ''
  @Trace messages: ChatMessage[]
  @Trace modelId: string
  @Trace providerId: string  // 供应商 ID，用于重启后恢复会话使用的供应商
  @Trace reasoningLevel: string = ''
  @Trace assistantId: string
  @Trace createdAt: number
  @Trace updatedAt: number
  @Trace isFavorite: boolean
  @Trace isPinned: boolean
  @Trace pinnedAt: number
  // 运行时无痕对话标记（不入库、离开即销毁）
  @Trace isIncognito: boolean = false
  @Trace lastMessagePreview: string
  @Trace messageCount: number
  @Trace draftText: string
  @Trace draftAnnotations: ReplyAnnotation[]
  @Trace draftAttachments: MessageAttachment[]
  @Trace branchGroupId: string
  @Trace branchIndex: number
  @Trace branchCount: number
  @Trace branchPointIndex: number
  // 对话树当前活跃路径的叶子消息 ID（从此回溯 parentId 得到当前展示路径）
  @Trace activeLeafId: string
  // 上下文压缩状态：摘要正文、摘要覆盖到的最后一条消息 ID、更新时间与累计压缩次数。
  // 摘要只影响发送给模型的上下文，不改变界面上展示的聊天记录。
  @Trace contextSummary: string
  @Trace contextSummaryAnchorId: string
  @Trace contextSummaryThroughToolCallId: string = ''
  @Trace contextSummaryUpdatedAt: number
  @Trace contextCompactCount: number
  // 独立于聊天历史保存的持久目标；每次模型请求都会重新注入。
  @Trace conversationGoal: string
  // 同步相关字段(为 WebDAV 同步预留)
  @Trace syncVersion: number = 0
  @Trace lastModified: number = Date.now()
  @Trace syncStatus: 'synced' | 'pending' | 'conflict' = 'synced'
  @Trace deviceId: string = ''

  constructor(id: string, title: string, modelId: string, providerId: string = '', assistantId: string = 'default') {
    this.id = id
    this.title = title
    this.modelId = modelId
    this.providerId = providerId
    this.assistantId = assistantId !== '' ? assistantId : 'default'
    this.messages = []
    this.createdAt = Date.now()
    this.updatedAt = Date.now()
    this.isFavorite = false
    this.isPinned = false
    this.pinnedAt = 0
    this.lastMessagePreview = ''
    this.messageCount = 0
    this.draftText = ''
    this.draftAnnotations = []
    this.draftAttachments = []
    this.branchGroupId = ''
    this.branchIndex = 0
    this.branchCount = 1
    this.branchPointIndex = -1
    this.activeLeafId = ''
    this.contextSummary = ''
    this.contextSummaryAnchorId = ''
    this.contextSummaryUpdatedAt = 0
    this.contextCompactCount = 0
    this.conversationGoal = ''
    this.syncVersion = 0
    this.lastModified = Date.now()
    this.syncStatus = 'synced'
    this.deviceId = ''
  }
}
