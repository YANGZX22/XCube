import { PromptLanguage, pickPromptText } from './PromptLanguageUtils'

export const MAX_STREAM_RETRY_ATTEMPTS: number = 3
export const MAX_STREAM_CONTINUATION_ATTEMPTS: number = 2
export const MAX_HTTP_RETRY_ATTEMPTS: number = 2

const PERMANENT_FAILURE_PATTERNS: string[] = [
  'invalid api key',
  'incorrect api key',
  'invalid_api_key',
  'api key not valid',
  'api_key_invalid',
  'authentication_error',
  'authentication failed',
  'unauthorized',
  'permission_error',
  'permission denied',
  '身份验证失败',
  '访问被拒绝',
  'insufficient_quota',
  'insufficient balance',
  'credit balance is too low',
  'quota exceeded for billing',
  '余额不足',
  '账户欠费',
  'context_length_exceeded',
  'maximum context length',
  'prompt is too long',
  'input is too long',
  'token limit exceeded',
  'model_not_found',
  'does not exist',
  'invalid_request_error',
  'content_policy_violation',
  'data_inspection_failed',
  '请求的资源不存在',
  'request cancelled',
  'cancelled by user'
]

const TRANSIENT_ERROR_PATTERNS: string[] = [
  '2300005',
  '2300006',
  '2300007',
  '2300018',
  '2300023',
  '2300028',
  '2300035',
  '2300052',
  '2300055',
  '2300056',
  '连接超时',
  '请求超时',
  '无法连接到服务器',
  '域名解析失败',
  '网络数据接收失败',
  '数据发送失败',
  'ssl连接错误',
  '无法解析代理',
  '网络错误',
  '服务暂时不可用',
  '服务器内部错误',
  '请求过于频繁',
  'timeout',
  'timed out',
  'etimedout',
  'econnreset',
  'econnrefused',
  'ehostunreach',
  'enetunreach',
  'epipe',
  'socket hang up',
  'network error',
  'connection closed',
  'connection reset',
  'connection aborted',
  'premature close',
  'unexpected eof',
  'incomplete chunked',
  'overloaded',
  'overloaded_error',
  'rate limit',
  'rate_limit_exceeded',
  'too many requests',
  'bad gateway',
  'service unavailable',
  'gateway timeout',
  'internal server error',
  'temporarily unavailable',
  'server_error',
  'upstream connect error',
  'fetch failed'
]

const RATE_LIMIT_PATTERNS: string[] = [
  '429',
  '529',
  'rate limit',
  'rate_limit',
  'too many requests',
  '请求过于频繁',
  'overloaded'
]

export function isRetryableHttpStatus(statusCode: number): boolean {
  if (statusCode === 408 || statusCode === 425 || statusCode === 429 || statusCode === 529) {
    return true
  }
  if (statusCode >= 500 && statusCode <= 504) {
    return true
  }
  if (statusCode >= 520 && statusCode <= 524) {
    return true
  }
  return false
}

export function extractHttpStatusFromError(errorMessage: string): number {
  if (errorMessage === '') {
    return 0
  }
  const match = /(?:HTTP(?:\s+Error)?[:\s]+|status(?:\s+code)?[:\s]+)(\d{3})\b/i.exec(errorMessage)
  if (match !== null && match.length > 1) {
    const parsed = Number(match[1])
    if (Number.isFinite(parsed) && parsed >= 100 && parsed <= 599) {
      return parsed
    }
  }
  const parenMatch = /\((\d{3})\)/.exec(errorMessage)
  if (parenMatch !== null && parenMatch.length > 1) {
    const parsed = Number(parenMatch[1])
    if (Number.isFinite(parsed) && parsed >= 400 && parsed <= 599) {
      return parsed
    }
  }
  return 0
}

export function isPermanentApiFailureMessage(errorMessage: string): boolean {
  if (errorMessage.trim() === '') {
    return false
  }
  const lower = errorMessage.toLowerCase()
  for (let i = 0; i < PERMANENT_FAILURE_PATTERNS.length; i++) {
    if (lower.includes(PERMANENT_FAILURE_PATTERNS[i])) {
      return true
    }
  }
  return false
}

export function isRetryableNetworkOrStreamError(errorMessage: string): boolean {
  const trimmed = errorMessage.trim()
  if (trimmed === '') {
    return false
  }
  if (isPermanentApiFailureMessage(trimmed)) {
    return false
  }
  const statusCode = extractHttpStatusFromError(trimmed)
  if (statusCode > 0) {
    return isRetryableHttpStatus(statusCode)
  }
  const lower = trimmed.toLowerCase()
  for (let i = 0; i < TRANSIENT_ERROR_PATTERNS.length; i++) {
    if (lower.includes(TRANSIENT_ERROR_PATTERNS[i])) {
      return true
    }
  }
  return false
}

export function computeRetryBackoffMs(
  attemptIndex: number,
  errorMessage: string = '',
  includeJitter: boolean = true
): number {
  const normalizedAttempt = attemptIndex < 1 ? 1 : attemptIndex
  const lower = errorMessage.toLowerCase()
  let isRateLimited = false
  for (let i = 0; i < RATE_LIMIT_PATTERNS.length; i++) {
    if (lower.includes(RATE_LIMIT_PATTERNS[i])) {
      isRateLimited = true
      break
    }
  }
  const baseMs = isRateLimited ? 2000 : 900
  const exponential = baseMs * Math.pow(2, normalizedAttempt - 1)
  const capped = exponential > 10000 ? 10000 : exponential
  const jitter = includeJitter ? Math.floor(Math.random() * 260) : 0
  return Math.floor(capped + jitter)
}

export async function sleepWithCancel(
  delayMs: number,
  isCancelledFn: () => boolean
): Promise<boolean> {
  if (isCancelledFn()) {
    return false
  }
  if (delayMs <= 0) {
    return !isCancelledFn()
  }
  const stepMs = 80
  let elapsed = 0
  while (elapsed < delayMs) {
    if (isCancelledFn()) {
      return false
    }
    const waitSlice = Math.min(stepMs, delayMs - elapsed)
    await new Promise<void>((resolve) => {
      setTimeout(() => {
        resolve()
      }, waitSlice)
    })
    elapsed += waitSlice
  }
  return !isCancelledFn()
}

export function buildReconnectNoticeText(
  attemptIndex: number,
  maxAttempts: number,
  isContinuation: boolean,
  language: PromptLanguage
): string {
  if (isContinuation) {
    return pickPromptText(
      language,
      `连接中断，正在自动续接回答 (${attemptIndex}/${maxAttempts})…`,
      `Connection dropped, resuming response (${attemptIndex}/${maxAttempts})…`
    )
  }
  return pickPromptText(
    language,
    `网络波动，正在自动重连 (${attemptIndex}/${maxAttempts})…`,
    `Network unstable, reconnecting (${attemptIndex}/${maxAttempts})…`
  )
}

export function buildSeamlessContinuationPrompt(language: PromptLanguage): string {
  return pickPromptText(
    language,
    '网络连接在上一条回答输出途中中断。请紧接上一段最后一个字符继续输出剩余内容，不要重复已输出的部分，也不要添加任何承接语或解释。',
    'The network connection dropped mid-response. Continue directly from the exact character where your previous output stopped, without repeating any prior text or adding preamble.'
  )
}
