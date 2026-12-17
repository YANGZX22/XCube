import { ApiStyle, OpenAITransport, ReasoningLevel } from '../models/ChatModels'

export interface CompatibilityProviderInfo {
  providerId: string
  baseUrl: string
  apiStyle: ApiStyle
  openaiTransport?: string
}

export enum ModelDiscoveryStrategy {
  REMOTE_ENDPOINT = 'remote_endpoint',
  STATIC_CATALOG = 'static_catalog'
}

export enum AnthropicAuthStrategy {
  API_KEY = 'api_key',
  BEARER = 'bearer'
}

export enum OpenAIStreamContentMode {
  INCREMENTAL = 'incremental',
  CUMULATIVE = 'cumulative'
}

export enum ReasoningControlMode {
  NONE = 'none',
  TOGGLE = 'toggle',
  EFFORT = 'effort',
  LOW_HIGH_MAX = 'low_high_max'
}

export enum ReasoningRequestStrategy {
  NONE = 'none',
  OPENAI_REASONING_EFFORT = 'openai_reasoning_effort',
  OPENAI_COMPAT_REASONING_EFFORT = 'openai_compat_reasoning_effort',
  OPENAI_REASONING_SPLIT = 'openai_reasoning_split',
  OPENROUTER_REASONING = 'openrouter_reasoning',
  ANTHROPIC_THINKING = 'anthropic_thinking',
  ANTHROPIC_ADAPTIVE = 'anthropic_adaptive',
  DEEPSEEK_THINKING = 'deepseek_thinking',
  MIMO_THINKING = 'mimo_thinking',
  ZHIPU_THINKING = 'zhipu_thinking',
  DASHSCOPE_THINKING = 'dashscope_thinking',
  KIMI_THINKING = 'kimi_thinking',
  GOOGLE_THINKING_CONFIG = 'google_thinking_config',
  GOOGLE_THINKING_BUDGET = 'google_thinking_budget',
  SILICONFLOW_THINKING = 'siliconflow_thinking'
}

export function availableReasoningStrategies(info: CompatibilityProviderInfo): ReasoningRequestStrategy[] {
  if (info.apiStyle === ApiStyle.ANTHROPIC) return [ReasoningRequestStrategy.ANTHROPIC_THINKING,
    ReasoningRequestStrategy.ANTHROPIC_ADAPTIVE, ReasoningRequestStrategy.NONE]
  if (info.apiStyle === ApiStyle.GOOGLE) return [ReasoningRequestStrategy.GOOGLE_THINKING_CONFIG,
    ReasoningRequestStrategy.GOOGLE_THINKING_BUDGET, ReasoningRequestStrategy.NONE]
  const efforts = [ReasoningRequestStrategy.OPENAI_REASONING_EFFORT, ReasoningRequestStrategy.OPENAI_COMPAT_REASONING_EFFORT]
  if (info.openaiTransport === OpenAITransport.RESPONSES) {
    return [...efforts, ReasoningRequestStrategy.DASHSCOPE_THINKING, ReasoningRequestStrategy.NONE]
  }
  return [...efforts, ReasoningRequestStrategy.OPENROUTER_REASONING, ReasoningRequestStrategy.DEEPSEEK_THINKING,
    ReasoningRequestStrategy.DASHSCOPE_THINKING, ReasoningRequestStrategy.SILICONFLOW_THINKING,
    ReasoningRequestStrategy.ZHIPU_THINKING, ReasoningRequestStrategy.KIMI_THINKING,
    ReasoningRequestStrategy.MIMO_THINKING, ReasoningRequestStrategy.OPENAI_REASONING_SPLIT, ReasoningRequestStrategy.NONE]
}

export interface ProviderCompatibilityProfile {
  modelDiscoveryStrategy: ModelDiscoveryStrategy
  staticModels: string[]
  defaultTestModel: string
  anthropicAuthStrategy: AnthropicAuthStrategy
  anthropicBearerRetryOnAuthFailure: boolean
  openAIStreamContentMode: OpenAIStreamContentMode
  preserveAssistantReasoningDetails: boolean
  reasoningControlMode: ReasoningControlMode
  defaultReasoningRequestStrategy: ReasoningRequestStrategy
}

export const MINIMAX_COMPATIBLE_MODELS: string[] = [
  'MiniMax-M2.5',
  'MiniMax-M2.5-highspeed',
  'MiniMax-M2.1',
  'MiniMax-M2.1-highspeed',
  'MiniMax-M2'
]

const DEFAULT_PROFILE: ProviderCompatibilityProfile = {
  modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
  staticModels: [],
  defaultTestModel: '',
  anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
  anthropicBearerRetryOnAuthFailure: false,
  openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
  preserveAssistantReasoningDetails: false,
  reasoningControlMode: ReasoningControlMode.NONE,
  defaultReasoningRequestStrategy: ReasoningRequestStrategy.NONE
}

export function normalizeCompatibilityBaseUrl(baseUrl: string): string {
  let normalized = baseUrl.trim().toLowerCase()
  if (normalized.endsWith('/')) {
    normalized = normalized.slice(0, -1)
  }
  return normalized
}

export function normalizeRoutedModelId(modelId: string): string {
  const normalized = modelId.trim().toLowerCase()
  const slashIndex = normalized.lastIndexOf('/')
  const id = slashIndex >= 0 ? normalized.substring(slashIndex + 1) : normalized
  return id.replace(/^gpt[-_ ]?(\d)/, 'gpt-$1').replace(/[ _]+/g, '-')
    .replace(/:[a-z0-9-]+$/, '').replace(/-\d{4}-\d{2}-\d{2}$/, '')
}

export function isKnownReasoningModelId(modelId: string): boolean {
  const normalized = normalizeRoutedModelId(modelId)
  return isOpenAIReasoningModel(normalized) || isAdaptiveClaudeModel(normalized) ||
    /^gemini-(?:2\.5|3(?:[.-]|$))/.test(normalized) || /^deepseek-(?:r1|v4|reasoner)/.test(normalized) ||
    /^(?:qwen3(?!.*(?:embedding|reranker|instruct-2507))|qwq|qvq|minimax-m2|kimi-k2(?:\.[567]|-thinking)|kimi-k3|kimi-for-coding|k2p5|mimo-(?:v\d+(?:\.\d+)?(?!.*tts)|7b-rl)|glm-(?:4\.[5-9]|5))/.test(normalized)
}

function isOpenAIReasoningModel(id: string): boolean {
  return /^gpt-(?:5|6)(?:[.-]|$)|^o[134](?:-|$)/.test(id)
}

// stream_options.include_usage is optional in the OpenAI protocol and a number
// of compatible gateways reject it. Keep it for built-in/recognized routes
// whose existing integration already relies on streamed usage, and prefer the
// minimal `stream: true` request for an unknown private endpoint.
const STREAM_USAGE_PROVIDER_IDS: string[] = [
  'openai', 'deepseek', 'openrouter', 'groq', 'together', 'nvidia',
  'siliconflow', 'qwen', 'kimi', 'zhipu', 'doubao', 'minimax',
  'aihubmix', 'grok', 'mimo', 'mimo_token_plan', 'glm_coding_plan', 'kimi_coding_plan'
]

const STREAM_USAGE_HOST_MARKERS: string[] = [
  'api.openai.com', 'api.deepseek.com', 'openrouter.ai', 'api.groq.com',
  'api.together.ai', 'integrate.api.nvidia.com', 'api.siliconflow.cn',
  'dashscope.aliyuncs.com', 'dashscope-intl.aliyuncs.com', 'api.moonshot.cn',
  'api.moonshot.ai', 'api.kimi.com', 'api.kimi.ai', 'open.bigmodel.cn', 'api.z.ai',
  'ark.cn-beijing.volces.com', 'api.minimaxi.com', 'api.minimax.chat', 'api.minimax.io',
  'aihubmix.com', 'api.x.ai', 'api.xiaomimimo.com', 'token-plan-cn.xiaomimimo.com',
  'token-plan-sgp.xiaomimimo.com', 'token-plan-ams.xiaomimimo.com'
]

export function supportsOpenAIUsageInStreaming(info: CompatibilityProviderInfo): boolean {
  if (info.apiStyle !== ApiStyle.OPENAI) {
    return false
  }
  const providerId = info.providerId.trim().toLowerCase()
  if (STREAM_USAGE_PROVIDER_IDS.includes(providerId)) {
    return true
  }
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  for (let i = 0; i < STREAM_USAGE_HOST_MARKERS.length; i++) {
    if (normalizedBaseUrl.includes(STREAM_USAGE_HOST_MARKERS[i])) {
      return true
    }
  }
  return false
}

export function isMiniMaxCompatibleProvider(info: CompatibilityProviderInfo): boolean {
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  return normalizedBaseUrl.includes('api.minimaxi.com') ||
    normalizedBaseUrl.includes('api.minimax.chat') ||
    normalizedBaseUrl.includes('api.minimax.io') ||
    info.providerId === 'minimax'
}

function isOfficialOpenAIProvider(info: CompatibilityProviderInfo): boolean {
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  return info.providerId === 'openai' || normalizedBaseUrl.includes('api.openai.com')
}

function isOfficialAnthropicProvider(info: CompatibilityProviderInfo): boolean {
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  return info.providerId === 'anthropic' || normalizedBaseUrl.includes('api.anthropic.com')
}

function isOfficialZhipuProvider(info: CompatibilityProviderInfo): boolean {
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  return info.providerId === 'zhipu' ||
    info.providerId === 'glm_coding_plan' ||
    normalizedBaseUrl.includes('open.bigmodel.cn') ||
    normalizedBaseUrl.includes('api.z.ai')
}

function isDashScopeProvider(info: CompatibilityProviderInfo): boolean {
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  return info.providerId === 'qwen' ||
    normalizedBaseUrl.includes('dashscope.aliyuncs.com') ||
    normalizedBaseUrl.includes('dashscope-intl.aliyuncs.com')
}

function isMoonshotProvider(info: CompatibilityProviderInfo): boolean {
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  return info.providerId === 'moonshot' ||
    info.providerId === 'kimi' ||
    info.providerId === 'kimi_coding_plan' ||
    normalizedBaseUrl.includes('api.moonshot.cn') ||
    normalizedBaseUrl.includes('api.moonshot.ai') ||
    normalizedBaseUrl.includes('api.kimi.com') ||
    normalizedBaseUrl.includes('api.kimi.ai') ||
    normalizedBaseUrl.includes('platform.moonshot')
}

export function isKimiCodingCompatibleProvider(info: CompatibilityProviderInfo): boolean {
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  return info.providerId === 'kimi_coding_plan' ||
    normalizedBaseUrl.includes('api.kimi.com/coding') ||
    normalizedBaseUrl.includes('api.kimi.ai/coding')
}

function isKimiCodingProvider(info: CompatibilityProviderInfo): boolean {
  return isKimiCodingCompatibleProvider(info)
}

function isOfficialDeepSeekProvider(info: CompatibilityProviderInfo): boolean {
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  return info.providerId === 'deepseek' || normalizedBaseUrl === 'https://api.deepseek.com/v1' ||
    normalizedBaseUrl === 'https://api.deepseek.com'
}

function isOfficialGoogleProvider(info: CompatibilityProviderInfo): boolean {
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  return info.providerId === 'gemini' ||
    info.providerId === 'google' ||
    normalizedBaseUrl.includes('generativelanguage.googleapis.com')
}

function isOpenRouterProvider(info: CompatibilityProviderInfo): boolean {
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  return info.providerId === 'openrouter' || normalizedBaseUrl.includes('openrouter.ai')
}

function isSiliconFlowProvider(info: CompatibilityProviderInfo): boolean {
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  return info.providerId === 'siliconflow' || normalizedBaseUrl.includes('api.siliconflow.cn')
}

export function isMiMoCompatibleProvider(info: CompatibilityProviderInfo): boolean {
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  return info.providerId === 'mimo' ||
    info.providerId === 'mimo_token_plan' ||
    normalizedBaseUrl.includes('xiaomimimo.com')
}

function isMiMoProvider(info: CompatibilityProviderInfo): boolean {
  return isMiMoCompatibleProvider(info)
}

const NON_INLINE_PDF_OPENAI_PROVIDER_IDS: string[] = [
  'deepseek', 'qwen', 'kimi', 'moonshot', 'kimi_coding_plan', 'zhipu', 'glm_coding_plan',
  'mimo', 'mimo_token_plan', 'siliconflow', 'doubao', 'minimax', 'groq', 'together',
  'nvidia', 'grok', 'ollama'
]

const NON_INLINE_PDF_OPENAI_HOST_MARKERS: string[] = [
  'api.deepseek.com', 'dashscope.aliyuncs.com', 'dashscope-intl.aliyuncs.com',
  'api.moonshot.cn', 'api.moonshot.ai', 'api.kimi.com', 'api.kimi.ai', 'platform.moonshot',
  'open.bigmodel.cn', 'api.z.ai', 'xiaomimimo.com', 'api.siliconflow.cn',
  'volces.com', 'api.minimaxi.com', 'api.minimax.chat', 'api.minimax.io',
  'api.groq.com', 'api.together.ai', 'integrate.api.nvidia.com', 'api.x.ai',
  'localhost:11434', '127.0.0.1:11434'
]

export function supportsMoonshotDocumentExtraction(info: CompatibilityProviderInfo): boolean {
  if (info.apiStyle !== ApiStyle.OPENAI || isKimiCodingCompatibleProvider(info)) {
    return false
  }
  return isMoonshotProvider(info)
}

export function supportsInlinePdfWireInput(info: CompatibilityProviderInfo): boolean {
  if (info.apiStyle === ApiStyle.GOOGLE) {
    return true
  }
  if (info.apiStyle === ApiStyle.ANTHROPIC) {
    return !isKimiCodingCompatibleProvider(info) &&
      !isMiMoCompatibleProvider(info) &&
      !isOfficialZhipuProvider(info) &&
      !isMiniMaxCompatibleProvider(info)
  }
  const normalizedBaseUrl = normalizeCompatibilityBaseUrl(info.baseUrl)
  if (NON_INLINE_PDF_OPENAI_PROVIDER_IDS.includes(info.providerId)) {
    return false
  }
  for (let i = 0; i < NON_INLINE_PDF_OPENAI_HOST_MARKERS.length; i++) {
    if (normalizedBaseUrl.includes(NON_INLINE_PDF_OPENAI_HOST_MARKERS[i])) {
      return false
    }
  }
  if (info.openaiTransport === OpenAITransport.RESPONSES) {
    return true
  }
  return isOfficialOpenAIProvider(info) ||
    isOpenRouterProvider(info) ||
    info.providerId === 'aihubmix' ||
    normalizedBaseUrl.includes('aihubmix.com')
}

export function isMiniMaxModelId(modelId: string): boolean {
  const modelLower = modelId.trim().toLowerCase()
  return modelLower.startsWith('abab') || modelLower.startsWith('minimax')
}

function isDashScopeThinkingModelId(modelId: string): boolean {
  const modelLower = modelId.trim().toLowerCase()
  return modelLower.startsWith('qwen') ||
    modelLower.startsWith('qwq') ||
    modelLower.startsWith('qvq') ||
    modelLower.includes('/qwen') ||
    modelLower.includes('/qwq') ||
    modelLower.includes('/qvq')
}

function isKimiThinkingModelId(modelId: string): boolean {
  return /^kimi-k(?:2(?:\.[567]|-thinking)|3)/.test(normalizeRoutedModelId(modelId))
}

const EFFORT_LEVELS: string[] = [ReasoningLevel.LOW, ReasoningLevel.MEDIUM, ReasoningLevel.HIGH]
export function declaredReasoningOptions(efforts: string[]): string[] {
  const levels: string[] = []
  for (const effort of efforts) {
    if (typeof effort !== 'string') continue
    const key = effort.trim()
    if (key === '') continue
    const lower = key.toLowerCase()
    const level = lower === 'none' || lower === 'off' ? ReasoningLevel.OFF :
      lower === 'auto' || lower === 'default' ? ReasoningLevel.AUTO : key
    if (!levels.includes(level)) levels.push(level)
  }
  return levels
}

function withProviderDefault(levels: string[]): string[] {
  const options: string[] = [ReasoningLevel.AUTO, ...levels.filter((level: string) =>
    level !== ReasoningLevel.OFF && level !== ReasoningLevel.AUTO)]
  if (levels.includes(ReasoningLevel.OFF)) options.unshift(ReasoningLevel.OFF)
  return options
}

interface OpenAIModelEfforts {
  model: RegExp
  levels: string[]
}

const XHIGH_EFFORTS: string[] = [...EFFORT_LEVELS, ReasoningLevel.XHIGH]
const MAX_EFFORTS: string[] = [...XHIGH_EFFORTS, ReasoningLevel.MAX]
// /v1/models often returns IDs alone. These are the public API effort values for those IDs.
const OPENAI_MODEL_EFFORTS: OpenAIModelEfforts[] = [
  { model: /^gpt-(5\.6(?:-|$)|6-(sol|luna)$|6\.1-terra$)/, levels: [ReasoningLevel.OFF, ...MAX_EFFORTS] },
  { model: /^gpt-6(?:[.-]|$)/, levels: MAX_EFFORTS },
  { model: /^gpt-5\.[245]-pro$/, levels: [ReasoningLevel.MEDIUM, ReasoningLevel.HIGH, ReasoningLevel.XHIGH] },
  { model: /^gpt-5-pro$/, levels: [ReasoningLevel.HIGH] },
  { model: /^gpt-5(?:-mini|-nano)?$/, levels: [ReasoningLevel.MINIMAL, ...EFFORT_LEVELS] },
  { model: /^gpt-5\.(?:[23]-codex|1-codex-max)/, levels: XHIGH_EFFORTS },
  { model: /^gpt-5[^/]*-codex/, levels: EFFORT_LEVELS },
  { model: /^gpt-5\.[245](?:-|$)|^gpt-5\.3-chat-latest$/, levels: [ReasoningLevel.OFF, ...XHIGH_EFFORTS] },
  { model: /^gpt-5\.1(?:-|$)/, levels: [ReasoningLevel.OFF, ...EFFORT_LEVELS] }
]

// The wire value "none" is labelled OFF in the UI. AUTO omits effort so the provider chooses.
function openAIReasoningOptions(modelId: string, compatible: boolean, advertised: string[]): string[] {
  const id = normalizeRoutedModelId(modelId)
  let levels = declaredReasoningOptions(advertised)
  if (levels.length === 0) {
    const profile = OPENAI_MODEL_EFFORTS.find((item: OpenAIModelEfforts): boolean => item.model.test(id))
    if (profile !== undefined) levels = profile.levels.slice()
    else if (isOpenAIReasoningModel(id)) levels = EFFORT_LEVELS.slice()
    else levels = [ReasoningLevel.OFF, ...(compatible ? XHIGH_EFFORTS : EFFORT_LEVELS)]
  }
  return withProviderDefault(levels)
}

export function normalizeReasoningOption(level: string, options: string[]): string {
  if (options.includes(level)) return level
  if (level === ReasoningLevel.MAX || level === ReasoningLevel.XHIGH) return options[options.length - 1] ?? ReasoningLevel.OFF
  if (level === ReasoningLevel.MEDIUM && options.includes(ReasoningLevel.HIGH)) return ReasoningLevel.HIGH
  if (options.includes(ReasoningLevel.AUTO)) return ReasoningLevel.AUTO
  return ReasoningLevel.OFF
}

export function openAIReasoningEffort(modelId: string, level: string, compatible: boolean,
  advertised: string[] = []): string | undefined {
  const selected = normalizeReasoningOption(level, openAIReasoningOptions(modelId, compatible, advertised))
  if (selected === ReasoningLevel.AUTO) return undefined
  return selected === ReasoningLevel.OFF ? 'none' : selected
}

export function supportsOpenAISampling(modelId: string, effort?: string): boolean {
  const id = normalizeRoutedModelId(modelId)
  // These models accept sampling controls only when an explicit non-reasoning mode is available and selected.
  return !/^gpt-(6(?:[.-]|$)|5\.[56](?:-|$))/.test(id) || effort === 'none'
}

function supportsZhipuThinkingModel(modelId: string): boolean {
  return modelId.trim().toLowerCase().startsWith('glm')
}

function supportsGoogleThinkingModel(modelId: string): boolean {
  const modelLower = modelId.trim().toLowerCase().replace(/^models\//, '')
  return modelLower.startsWith('gemini-2.5') ||
    modelLower.startsWith('gemini-3') ||
    modelLower.startsWith('gemini-robotics')
}

function supportsSiliconFlowThinkingModel(modelId: string): boolean {
  const modelLower = modelId.trim().toLowerCase()
  return modelLower.startsWith('pro/zai-org/glm-5') ||
    modelLower.startsWith('pro/zai-org/glm-4.7') ||
    modelLower.startsWith('zai-org/glm-4.6') ||
    modelLower.startsWith('zai-org/glm-4.5v') ||
    modelLower.startsWith('deepseek-ai/deepseek-v3.2') ||
    modelLower.startsWith('pro/deepseek-ai/deepseek-v3.2') ||
    modelLower.startsWith('deepseek-ai/deepseek-v3.1-terminus') ||
    modelLower.startsWith('pro/deepseek-ai/deepseek-v3.1-terminus') ||
    modelLower.startsWith('qwen/qwen3') ||
    modelLower === 'tencent/hunyuan-a13b-instruct'
}

export function resolveProviderCompatibilityProfile(info: CompatibilityProviderInfo): ProviderCompatibilityProfile {
  if (isMiniMaxCompatibleProvider(info) && info.apiStyle === ApiStyle.OPENAI) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.STATIC_CATALOG,
      staticModels: MINIMAX_COMPATIBLE_MODELS,
      defaultTestModel: MINIMAX_COMPATIBLE_MODELS[0],
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: false,
      openAIStreamContentMode: OpenAIStreamContentMode.CUMULATIVE,
      preserveAssistantReasoningDetails: true,
      reasoningControlMode: ReasoningControlMode.TOGGLE,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.OPENAI_REASONING_SPLIT
    }
  }

  if (isMiniMaxCompatibleProvider(info) && info.apiStyle === ApiStyle.ANTHROPIC) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.STATIC_CATALOG,
      staticModels: MINIMAX_COMPATIBLE_MODELS,
      defaultTestModel: MINIMAX_COMPATIBLE_MODELS[0],
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: true,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.NONE,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.NONE
    }
  }

  if (info.apiStyle === ApiStyle.ANTHROPIC && isOfficialAnthropicProvider(info)) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
      staticModels: [],
      defaultTestModel: '',
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: false,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.EFFORT,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.ANTHROPIC_THINKING
    }
  }

  if (info.apiStyle === ApiStyle.ANTHROPIC && isKimiCodingProvider(info)) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
      staticModels: [],
      defaultTestModel: '',
      anthropicAuthStrategy: AnthropicAuthStrategy.BEARER,
      anthropicBearerRetryOnAuthFailure: false,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.EFFORT,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.ANTHROPIC_THINKING
    }
  }

  if (info.apiStyle === ApiStyle.ANTHROPIC) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
      staticModels: [],
      defaultTestModel: '',
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: true,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.NONE,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.NONE
    }
  }

  if (info.apiStyle === ApiStyle.OPENAI && isOfficialOpenAIProvider(info)) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
      staticModels: [],
      defaultTestModel: '',
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: false,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.EFFORT,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.OPENAI_REASONING_EFFORT
    }
  }

  if (info.apiStyle === ApiStyle.OPENAI && isOfficialDeepSeekProvider(info)) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
      staticModels: [],
      defaultTestModel: '',
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: false,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.LOW_HIGH_MAX,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.DEEPSEEK_THINKING
    }
  }

  if (info.apiStyle === ApiStyle.OPENAI && isOfficialZhipuProvider(info)) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
      staticModels: [],
      defaultTestModel: '',
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: false,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.TOGGLE,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.ZHIPU_THINKING
    }
  }

  if (info.apiStyle === ApiStyle.OPENAI && isDashScopeProvider(info)) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
      staticModels: [],
      defaultTestModel: '',
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: false,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.EFFORT,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.DASHSCOPE_THINKING
    }
  }

  if (info.apiStyle === ApiStyle.OPENAI && isMoonshotProvider(info)) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
      staticModels: [],
      defaultTestModel: '',
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: false,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.TOGGLE,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.KIMI_THINKING
    }
  }

  if (info.apiStyle === ApiStyle.OPENAI && isOpenRouterProvider(info)) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
      staticModels: [],
      defaultTestModel: '',
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: false,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.EFFORT,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.OPENROUTER_REASONING
    }
  }

  if (info.apiStyle === ApiStyle.OPENAI && isSiliconFlowProvider(info)) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
      staticModels: [],
      defaultTestModel: '',
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: false,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.EFFORT,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.SILICONFLOW_THINKING
    }
  }

  if (info.apiStyle === ApiStyle.OPENAI && isMiMoProvider(info)) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
      staticModels: [],
      defaultTestModel: '',
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: false,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.TOGGLE,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.MIMO_THINKING
    }
  }

  if (info.apiStyle === ApiStyle.GOOGLE && isOfficialGoogleProvider(info)) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
      staticModels: [],
      defaultTestModel: '',
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: false,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.EFFORT,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.GOOGLE_THINKING_CONFIG
    }
  }

  if (info.apiStyle === ApiStyle.OPENAI) {
    return {
      modelDiscoveryStrategy: ModelDiscoveryStrategy.REMOTE_ENDPOINT,
      staticModels: [],
      defaultTestModel: '',
      anthropicAuthStrategy: AnthropicAuthStrategy.API_KEY,
      anthropicBearerRetryOnAuthFailure: false,
      openAIStreamContentMode: OpenAIStreamContentMode.INCREMENTAL,
      preserveAssistantReasoningDetails: false,
      reasoningControlMode: ReasoningControlMode.EFFORT,
      defaultReasoningRequestStrategy: ReasoningRequestStrategy.OPENAI_COMPAT_REASONING_EFFORT
    }
  }

  return DEFAULT_PROFILE
}

export function resolveReasoningRequestStrategy(
  info: CompatibilityProviderInfo,
  modelId: string
): ReasoningRequestStrategy {
  const profile = resolveProviderCompatibilityProfile(info)
  switch (profile.defaultReasoningRequestStrategy) {
    case ReasoningRequestStrategy.OPENAI_REASONING_EFFORT:
      return isOpenAIReasoningModel(normalizeRoutedModelId(modelId))
        ? ReasoningRequestStrategy.OPENAI_REASONING_EFFORT
        : ReasoningRequestStrategy.NONE
    case ReasoningRequestStrategy.OPENAI_COMPAT_REASONING_EFFORT:
      if (isMiniMaxModelId(modelId)) {
        return ReasoningRequestStrategy.OPENAI_REASONING_SPLIT
      }
      if (isDashScopeThinkingModelId(modelId)) {
        return ReasoningRequestStrategy.DASHSCOPE_THINKING
      }
      if (isKimiThinkingModelId(modelId)) {
        return ReasoningRequestStrategy.KIMI_THINKING
      }
      return ReasoningRequestStrategy.OPENAI_COMPAT_REASONING_EFFORT
    case ReasoningRequestStrategy.OPENAI_REASONING_SPLIT:
      return isMiniMaxModelId(modelId)
        ? ReasoningRequestStrategy.OPENAI_REASONING_SPLIT
        : ReasoningRequestStrategy.NONE
    case ReasoningRequestStrategy.OPENROUTER_REASONING:
      return ReasoningRequestStrategy.OPENROUTER_REASONING
    case ReasoningRequestStrategy.DEEPSEEK_THINKING:
      return ReasoningRequestStrategy.DEEPSEEK_THINKING
    case ReasoningRequestStrategy.MIMO_THINKING:
      return ReasoningRequestStrategy.MIMO_THINKING
    case ReasoningRequestStrategy.ZHIPU_THINKING:
      return supportsZhipuThinkingModel(modelId)
        ? ReasoningRequestStrategy.ZHIPU_THINKING
        : ReasoningRequestStrategy.NONE
    case ReasoningRequestStrategy.DASHSCOPE_THINKING:
      return ReasoningRequestStrategy.DASHSCOPE_THINKING
    case ReasoningRequestStrategy.KIMI_THINKING:
      return isKimiThinkingModelId(modelId)
        ? ReasoningRequestStrategy.KIMI_THINKING
        : ReasoningRequestStrategy.NONE
    case ReasoningRequestStrategy.GOOGLE_THINKING_CONFIG:
      return supportsGoogleThinkingModel(modelId)
        ? ReasoningRequestStrategy.GOOGLE_THINKING_CONFIG
        : ReasoningRequestStrategy.NONE
    case ReasoningRequestStrategy.SILICONFLOW_THINKING:
      return supportsSiliconFlowThinkingModel(modelId)
        ? ReasoningRequestStrategy.SILICONFLOW_THINKING
        : ReasoningRequestStrategy.NONE
    default:
      return profile.defaultReasoningRequestStrategy
  }
}

function parseReasoningStrategyOverride(rawOverride?: string): ReasoningRequestStrategy | null {
  switch (rawOverride) {
    case ReasoningRequestStrategy.NONE:
      return ReasoningRequestStrategy.NONE
    case ReasoningRequestStrategy.OPENAI_REASONING_EFFORT:
      return ReasoningRequestStrategy.OPENAI_REASONING_EFFORT
    case ReasoningRequestStrategy.OPENAI_COMPAT_REASONING_EFFORT:
      return ReasoningRequestStrategy.OPENAI_COMPAT_REASONING_EFFORT
    case ReasoningRequestStrategy.OPENAI_REASONING_SPLIT:
      return ReasoningRequestStrategy.OPENAI_REASONING_SPLIT
    case ReasoningRequestStrategy.OPENROUTER_REASONING:
      return ReasoningRequestStrategy.OPENROUTER_REASONING
    case ReasoningRequestStrategy.ANTHROPIC_THINKING:
      return ReasoningRequestStrategy.ANTHROPIC_THINKING
    case ReasoningRequestStrategy.ANTHROPIC_ADAPTIVE:
      return ReasoningRequestStrategy.ANTHROPIC_ADAPTIVE
    case ReasoningRequestStrategy.DEEPSEEK_THINKING:
      return ReasoningRequestStrategy.DEEPSEEK_THINKING
    case ReasoningRequestStrategy.MIMO_THINKING:
      return ReasoningRequestStrategy.MIMO_THINKING
    case ReasoningRequestStrategy.ZHIPU_THINKING:
      return ReasoningRequestStrategy.ZHIPU_THINKING
    case ReasoningRequestStrategy.DASHSCOPE_THINKING:
    case 'dashscope_thinking_budget':
      return ReasoningRequestStrategy.DASHSCOPE_THINKING
    case ReasoningRequestStrategy.KIMI_THINKING:
      return ReasoningRequestStrategy.KIMI_THINKING
    case ReasoningRequestStrategy.GOOGLE_THINKING_CONFIG:
      return ReasoningRequestStrategy.GOOGLE_THINKING_CONFIG
    case ReasoningRequestStrategy.GOOGLE_THINKING_BUDGET:
      return ReasoningRequestStrategy.GOOGLE_THINKING_BUDGET
    case ReasoningRequestStrategy.SILICONFLOW_THINKING:
    case 'siliconflow_thinking_budget':
      return ReasoningRequestStrategy.SILICONFLOW_THINKING
    default:
      return null
  }
}

function getReasoningControlModeForStrategy(strategy: ReasoningRequestStrategy): ReasoningControlMode {
  switch (strategy) {
    case ReasoningRequestStrategy.OPENAI_REASONING_EFFORT:
    case ReasoningRequestStrategy.OPENAI_COMPAT_REASONING_EFFORT:
    case ReasoningRequestStrategy.OPENROUTER_REASONING:
    case ReasoningRequestStrategy.ANTHROPIC_THINKING:
    case ReasoningRequestStrategy.ANTHROPIC_ADAPTIVE:
    case ReasoningRequestStrategy.DASHSCOPE_THINKING:
    case ReasoningRequestStrategy.GOOGLE_THINKING_CONFIG:
    case ReasoningRequestStrategy.GOOGLE_THINKING_BUDGET:
    case ReasoningRequestStrategy.SILICONFLOW_THINKING:
      return ReasoningControlMode.EFFORT
    case ReasoningRequestStrategy.DEEPSEEK_THINKING:
      return ReasoningControlMode.LOW_HIGH_MAX
    case ReasoningRequestStrategy.OPENAI_REASONING_SPLIT:
    case ReasoningRequestStrategy.MIMO_THINKING:
    case ReasoningRequestStrategy.ZHIPU_THINKING:
    case ReasoningRequestStrategy.KIMI_THINKING:
      return ReasoningControlMode.TOGGLE
    default:
      return ReasoningControlMode.NONE
  }
}

export function resolveReasoningControlMode(
  info: CompatibilityProviderInfo,
  modelId: string,
  modelSupportsReasoning: boolean,
  rawOverride?: string,
  advertised: string[] = []
): ReasoningControlMode {
  if (!rawOverride && !modelSupportsReasoning && advertised.length === 0 && !isKnownReasoningModelId(modelId)) return ReasoningControlMode.NONE
  const strategy = resolveReasoningRequestStrategyWithOverride(info, modelId, rawOverride, modelSupportsReasoning, advertised)
  const mode = getReasoningControlModeForStrategy(strategy)
  if (mode === ReasoningControlMode.TOGGLE && declaredReasoningOptions(advertised)
    .some(level => level !== ReasoningLevel.OFF && level !== ReasoningLevel.AUTO)) return ReasoningControlMode.EFFORT
  return mode
}

export function resolveReasoningRequestStrategyWithOverride(
  info: CompatibilityProviderInfo,
  modelId: string,
  rawOverride?: string,
  modelSupportsReasoning: boolean = false,
  advertised: string[] = []
): ReasoningRequestStrategy {
  const overrideStrategy = parseReasoningStrategyOverride(rawOverride)
  if (overrideStrategy !== null && availableReasoningStrategies(info).includes(overrideStrategy)) {
    return overrideStrategy
  }
  if (info.apiStyle === ApiStyle.OPENAI && info.openaiTransport === OpenAITransport.RESPONSES) {
    if (isDashScopeProvider(info)) return ReasoningRequestStrategy.DASHSCOPE_THINKING
    return isOfficialOpenAIProvider(info) ? ReasoningRequestStrategy.OPENAI_REASONING_EFFORT :
      ReasoningRequestStrategy.OPENAI_COMPAT_REASONING_EFFORT
  }
  const strategy = resolveReasoningRequestStrategy(info, modelId)
  const supportsReasoning = modelSupportsReasoning || advertised.length > 0 || isKnownReasoningModelId(modelId)
  if (info.apiStyle === ApiStyle.OPENAI && supportsReasoning && strategy === ReasoningRequestStrategy.NONE) {
    const providerStrategy = resolveProviderCompatibilityProfile(info).defaultReasoningRequestStrategy
    if (providerStrategy !== ReasoningRequestStrategy.NONE) return providerStrategy
  }
  if (info.apiStyle === ApiStyle.ANTHROPIC && supportsReasoning && !isMiniMaxCompatibleProvider(info)) {
    const namedEffort = advertised.some(level => !['off', 'none', 'default', 'auto'].includes(level) && !/^\d+$/.test(level))
    return isAdaptiveClaudeModel(modelId) || namedEffort ? ReasoningRequestStrategy.ANTHROPIC_ADAPTIVE :
      ReasoningRequestStrategy.ANTHROPIC_THINKING
  }
  if (info.apiStyle === ApiStyle.GOOGLE && supportsReasoning) return isGoogleBudgetModel(modelId) || advertised.some(level => /^\d+$/.test(level)) ?
    ReasoningRequestStrategy.GOOGLE_THINKING_BUDGET : ReasoningRequestStrategy.GOOGLE_THINKING_CONFIG
  return strategy
}

/**
 * required 工具选择与推理模式并非在所有 OpenAI 兼容协议上都能同时使用。
 * DashScope 会在 Thinking 开启时拒绝或忽略 required tool_choice；其他协议默认保留
 * 用户选择的推理级别，以兼容只能在推理模式下工作的模型。调用方可在一次失败后通过
 * retryWithoutReasoning 进行受控降级，而不是把所有模型的首轮推理一律关闭。
 */
export function resolveRequiredToolReasoningLevel(
  info: CompatibilityProviderInfo,
  modelId: string,
  requestedLevel: string,
  rawOverride?: string,
  retryWithoutReasoning: boolean = false
): string {
  if (requestedLevel === ReasoningLevel.OFF || retryWithoutReasoning) {
    return ReasoningLevel.OFF
  }
  const strategy = resolveReasoningRequestStrategyWithOverride(info, modelId, rawOverride)
  if (strategy === ReasoningRequestStrategy.DASHSCOPE_THINKING) {
    return ReasoningLevel.OFF
  }
  return requestedLevel
}

export function supportsReasoningControl(
  info: CompatibilityProviderInfo,
  modelId: string,
  modelSupportsReasoning: boolean,
  rawOverride?: string
): boolean {
  return resolveReasoningControlMode(info, modelId, modelSupportsReasoning, rawOverride) !== ReasoningControlMode.NONE
}

export function supportsReasoningXhighControl(
  info: CompatibilityProviderInfo,
  modelId: string,
  modelSupportsReasoning: boolean,
  rawOverride?: string
): boolean {
  const options = resolveReasoningLevelOptions(info, modelId, modelSupportsReasoning, rawOverride)
  return options.includes(ReasoningLevel.XHIGH) || options.includes(ReasoningLevel.MAX)
}

export function resolveReasoningLevelOptions(info: CompatibilityProviderInfo, modelId: string,
  modelSupportsReasoning: boolean, rawOverride?: string, advertised: string[] = []): string[] {
  const mode = resolveReasoningControlMode(info, modelId, modelSupportsReasoning, rawOverride, advertised)
  if (mode === ReasoningControlMode.NONE) return []
  const strategy = resolveReasoningRequestStrategyWithOverride(info, modelId, rawOverride, modelSupportsReasoning, advertised)
  if (strategy === ReasoningRequestStrategy.OPENAI_REASONING_EFFORT ||
    strategy === ReasoningRequestStrategy.OPENAI_COMPAT_REASONING_EFFORT) {
    if (!rawOverride && advertised.length === 0 && !isOpenAIReasoningModel(normalizeRoutedModelId(modelId))) {
      return [ReasoningLevel.AUTO]
    }
    return openAIReasoningOptions(modelId, strategy === ReasoningRequestStrategy.OPENAI_COMPAT_REASONING_EFFORT, advertised)
  }
  const declared = declaredReasoningOptions(advertised).filter((level: string) =>
    strategy === ReasoningRequestStrategy.DASHSCOPE_THINKING || !usesReasoningBudget(strategy) || isReasoningBudgetLevel(level))
  if (declared.length > 0) return withProviderDefault(declared)
  const id = normalizeRoutedModelId(modelId)
  if (strategy === ReasoningRequestStrategy.KIMI_THINKING && id.startsWith('kimi-k3')) {
    return [ReasoningLevel.AUTO, ReasoningLevel.LOW, ReasoningLevel.HIGH, ReasoningLevel.MAX]
  }
  if (strategy === ReasoningRequestStrategy.KIMI_THINKING && id.startsWith('kimi-k2.7-code')) return [ReasoningLevel.AUTO]
  if (mode === ReasoningControlMode.TOGGLE) return [ReasoningLevel.OFF, ReasoningLevel.AUTO]
  if (mode === ReasoningControlMode.LOW_HIGH_MAX) {
    return [ReasoningLevel.OFF, ReasoningLevel.AUTO, ReasoningLevel.LOW, ReasoningLevel.HIGH, ReasoningLevel.MAX]
  }
  if (strategy === ReasoningRequestStrategy.ANTHROPIC_ADAPTIVE) {
    const levels = /4[-.]6/.test(id) ? [...EFFORT_LEVELS, ReasoningLevel.MAX] : MAX_EFFORTS
    // Newer always-thinking models delegate the default to the provider.
    return withProviderDefault(/^claude-(opus|sonnet)-4/.test(id) ? [ReasoningLevel.OFF, ...levels] : levels)
  }
  if (strategy === ReasoningRequestStrategy.GOOGLE_THINKING_CONFIG) {
    if (/gemini-3-pro(?:-|$)/.test(id)) return [ReasoningLevel.AUTO, ReasoningLevel.LOW, ReasoningLevel.HIGH]
    return withProviderDefault(id.includes('flash') ? [ReasoningLevel.MINIMAL, ...EFFORT_LEVELS] : EFFORT_LEVELS)
  }
  return [ReasoningLevel.OFF, ReasoningLevel.AUTO, ...EFFORT_LEVELS]
}

export function isAdaptiveClaudeModel(model: string): boolean {
  return /claude-(?:opus|sonnet)-4[-.][678]|claude-(?:opus|sonnet|haiku)-5|claude-(?:mythos|fable)/.test(normalizeRoutedModelId(model))
}

export function isGoogleBudgetModel(model: string): boolean {
  return /^gemini-(?:2\.5|robotics)/.test(normalizeRoutedModelId(model))
}

export function usesReasoningBudget(strategy: ReasoningRequestStrategy): boolean {
  return strategy === ReasoningRequestStrategy.ANTHROPIC_THINKING || strategy === ReasoningRequestStrategy.GOOGLE_THINKING_BUDGET ||
    strategy === ReasoningRequestStrategy.DASHSCOPE_THINKING || strategy === ReasoningRequestStrategy.SILICONFLOW_THINKING
}

export function isReasoningBudgetLevel(value: string): boolean {
  return ['off', 'auto', 'minimal', 'low', 'medium', 'high', 'xhigh', 'max'].includes(value) ||
    (/^\d+$/.test(value) && Number.isSafeInteger(Number(value)) && Number(value) > 0)
}

export function normalizeReasoningLevelForControl(
  level: string,
  controlMode: ReasoningControlMode = ReasoningControlMode.EFFORT
): string {
  if (controlMode === ReasoningControlMode.NONE) {
    return ReasoningLevel.OFF
  }
  if (level === ReasoningLevel.OFF) {
    return ReasoningLevel.OFF
  }
  if (controlMode === ReasoningControlMode.TOGGLE) {
    return ReasoningLevel.AUTO
  }
  if (controlMode === ReasoningControlMode.LOW_HIGH_MAX) {
    switch (level) {
      case ReasoningLevel.AUTO:
      case ReasoningLevel.LOW:
      case ReasoningLevel.XHIGH:
        return level
      case ReasoningLevel.MEDIUM:
      case ReasoningLevel.HIGH:
      default:
        return ReasoningLevel.HIGH
    }
  }
  switch (level) {
    case ReasoningLevel.AUTO:
    case ReasoningLevel.MINIMAL:
    case ReasoningLevel.LOW:
    case ReasoningLevel.MEDIUM:
    case ReasoningLevel.HIGH:
    case ReasoningLevel.XHIGH:
    case ReasoningLevel.MAX:
      return level
    default:
      return ReasoningLevel.AUTO
  }
}
