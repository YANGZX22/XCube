import { getBuiltinBrowserManager } from './BuiltinBrowserManager'
import { BUILTIN_BROWSER_TOOL_ID, parseBrowserRequest } from './BuiltinBrowserPolicy'
import { PromptLanguage } from '../utils/PromptLanguageUtils'
import { ToolCall, ToolConfig, ToolPermissionLevel, ToolResult } from '../models/ChatModels'
import { ASK_USER_TOOL_ID, MAP_SEARCH_ROUTE_TOOL_ID, PYTHON_SANDBOX_TOOL_ID } from '../config/BuiltinTools'
import { willMapSearchRouteUseCurrentLocation } from './MapKitService'
import { parseMapSearchRouteToolArguments } from './MapToolArgumentParser'
import { parsePythonSandboxRequestArguments } from './PythonSandboxService'
import { getPythonWorkspaceService } from './PythonWorkspaceService'
import { getToolRegistry, RegisteredTool, ToolExecutionContext, ToolRegistry } from './ToolRegistry'
import { parseAskUserQuestions } from '../utils/AskUserQuestionUtils'
import { resolveLegacyToolId } from '../utils/ToolIdAliases'
import { ToolProgressGuard } from '../utils/ToolProgressGuard'

interface ToolExecutionErrorLike {
  code?: number | string
  message?: string
}

interface ToolActionArgs {
  action?: string
}

/** Error.message/code are commonly non-enumerable, so JSON.stringify(Error) alone usually produces `{}`. */
export function formatToolExecutionError(error: Object): string {
  const value = error as ToolExecutionErrorLike
  const code = value.code === undefined ? '' : `${value.code}`.trim()
  const message = (value.message || '').trim()
  if (code !== '' && message !== '') {
    return `code=${code}, message=${message}`
  }
  if (message !== '') {
    return message
  }
  if (code !== '') {
    return `code=${code}`
  }
  try {
    const serialized = JSON.stringify(error)
    if (serialized !== '' && serialized !== '{}' && serialized !== 'null') {
      return serialized
    }
  } catch (_error) {}
  return '未知错误（工具未提供错误码或错误信息）'
}

export function requiresToolApproval(config: ToolConfig, argumentsJson: string = '', sessionId: string = ''): boolean {
  if (config.id === PYTHON_SANDBOX_TOOL_ID) {
    try {
      const parsed = parsePythonSandboxRequestArguments(argumentsJson)
      const requestsFullAccess = parsed.request_full_access === true ||
        `${parsed.request_full_access ?? ''}`.trim().toLowerCase() === 'true' ||
        parsed.action?.trim().toLowerCase() === 'request_full_access'
      return requestsFullAccess && sessionId.trim() !== '' &&
        !getPythonWorkspaceService().hasFullAccess(sessionId)
    } catch (_error) {
      return false
    }
  }
  if (config.id === BUILTIN_BROWSER_TOOL_ID) {
    try {
      return getBuiltinBrowserManager().requiresApproval(parseBrowserRequest(argumentsJson), sessionId)
    } catch (_error) {
      // Invalid requests go to the executor's validation without opening a confirmation sheet.
      return false
    }
  }
  if (config.id === MAP_SEARCH_ROUTE_TOOL_ID) {
    try {
      return willMapSearchRouteUseCurrentLocation(parseMapSearchRouteToolArguments(argumentsJson))
    } catch (_error) {
      // 无效参数交给执行器校验报错，不弹出定位确认窗。
      return false
    }
  }
  if (config.permissionLevel === ToolPermissionLevel.WRITE || config.requiresUserApproval) {
    return true
  }
  if (config.approvalRequiredActions.length === 0) {
    return false
  }
  try {
    const args = JSON.parse(argumentsJson) as ToolActionArgs
    const action = (args.action || '').trim().toLowerCase()
    for (let i = 0; i < config.approvalRequiredActions.length; i++) {
      if (config.approvalRequiredActions[i].trim().toLowerCase() === action) {
        return true
      }
    }
  } catch (_error) {}
  return false
}

// 取消检查回调类型
type CancelCheckCallback = () => boolean
type ToolApprovalCallback = (toolCall: ToolCall, tool: RegisteredTool, sessionId: string) => Promise<ToolApprovalResult>

export enum ToolApprovalStatus {
  APPROVED = 'approved',
  REJECTED = 'rejected',
  CANCELLED = 'cancelled',
  UNAVAILABLE = 'unavailable'
}

export class ToolApprovalResult {
  status: string = ToolApprovalStatus.CANCELLED
  message: string = ''

  constructor(status: string = ToolApprovalStatus.CANCELLED, message: string = '') {
    this.status = status
    this.message = message
  }

  static approve(): ToolApprovalResult {
    return new ToolApprovalResult(ToolApprovalStatus.APPROVED)
  }

  static reject(message: string = ''): ToolApprovalResult {
    return new ToolApprovalResult(ToolApprovalStatus.REJECTED, message)
  }

  static cancel(message: string = ''): ToolApprovalResult {
    return new ToolApprovalResult(ToolApprovalStatus.CANCELLED, message)
  }

  static unavailable(message: string = ''): ToolApprovalResult {
    return new ToolApprovalResult(ToolApprovalStatus.UNAVAILABLE, message)
  }
}

interface WebSearchPaginationArgs {
  query?: string
  q?: string
  keywords?: string
  url?: string
  page?: number
}

class PendingAskUserRuntime {
  resolve: (answerJson: string | null) => void
  toolCall: ToolCall

  constructor(resolve: (answerJson: string | null) => void, toolCall: ToolCall) {
    this.resolve = resolve
    this.toolCall = toolCall
  }
}

export type PendingAskUserChangedCallback = () => void

// 工具执行服务 - 负责执行工具调用
export class ToolExecutionService {
  private static instance: ToolExecutionService | null = null
  private registry: ToolRegistry
  // 当前取消检查回调
  private cancelCheckCallback: CancelCheckCallback | null = null
  private approvalCallback: ToolApprovalCallback | null = null
  private workspaceApprovals: Map<string, Promise<ToolApprovalResult>> = new Map()
  private pendingAskUserAnswers: Map<string, PendingAskUserRuntime> = new Map()
  private pendingAskUserChangedCallback: PendingAskUserChangedCallback | null = null
  private webSearchQueryCounts: Map<string, number> = new Map()
  private progressGuard: ToolProgressGuard = new ToolProgressGuard()
  // 全局工具互斥链：sub_agent 改为异步派发后，主智能体与后台子智能体会同时执行工具，
  // 必须共用同一把锁来维持应用内“同一时刻只执行一个工具”的约定
  // （避免审批弹窗并发弹出、Pyodide WebView 并发执行等问题）
  private exclusiveChain: Promise<void> = Promise.resolve()

  private constructor() {
    this.registry = getToolRegistry()
  }

  static getInstance(): ToolExecutionService {
    if (ToolExecutionService.instance === null) {
      ToolExecutionService.instance = new ToolExecutionService()
    }
    return ToolExecutionService.instance
  }

  // 设置取消检查回调
  setCancelCheckCallback(callback: CancelCheckCallback | null): void {
    this.cancelCheckCallback = callback
  }

  // 清除取消检查回调
  clearCancelCheckCallback(): void {
    this.cancelCheckCallback = null
  }

  setApprovalCallback(callback: ToolApprovalCallback | null): () => void {
    this.approvalCallback = callback
    return (): void => {
      if (this.approvalCallback === callback) this.approvalCallback = null
    }
  }

  setPendingAskUserChangedCallback(callback: PendingAskUserChangedCallback | null): () => void {
    this.pendingAskUserChangedCallback = callback
    return (): void => {
      if (this.pendingAskUserChangedCallback === callback) this.pendingAskUserChangedCallback = null
    }
  }

  getPendingAskUserToolCalls(): ToolCall[] {
    const calls: ToolCall[] = []
    this.pendingAskUserAnswers.forEach((runtime: PendingAskUserRuntime) => {
      calls.push(runtime.toolCall)
    })
    return calls
  }

  promotePendingAskUserAnswer(toolCallId: string): boolean {
    const runtime = this.pendingAskUserAnswers.get(toolCallId)
    if (runtime === undefined) {
      return false
    }
    this.pendingAskUserAnswers.delete(toolCallId)
    this.pendingAskUserAnswers.set(toolCallId, runtime)
    this.notifyPendingAskUserChanged()
    return true
  }

  private notifyPendingAskUserChanged(): void {
    if (this.pendingAskUserChangedCallback !== null) {
      this.pendingAskUserChangedCallback()
    }
  }

  resolvePendingAskUserAnswer(toolCallId: string, answerJson: string | null): boolean {
    const runtime = this.pendingAskUserAnswers.get(toolCallId)
    if (runtime === undefined) {
      return false
    }
    this.pendingAskUserAnswers.delete(toolCallId)
    this.notifyPendingAskUserChanged()
    runtime.resolve(answerJson)
    return true
  }

  cancelAllPendingAskUserAnswers(): void {
    const ids: string[] = []
    this.pendingAskUserAnswers.forEach((_runtime: PendingAskUserRuntime, key: string) => {
      ids.push(key)
    })
    for (let i = 0; i < ids.length; i++) {
      this.resolvePendingAskUserAnswer(ids[i], null)
    }
  }

  resetWebSearchQueryState(): void {
    this.webSearchQueryCounts.clear()
  }

  // 在全局工具互斥锁内执行 task（简单的 promise 链）。
  // 会长时间挂起或会启动并发工作的调用（ask_user、sub_agent_result、sub_agent_message）
  // 不要走这里，否则会把锁一直占住或破坏主从并行。
  async runExclusively<T>(task: () => Promise<T>): Promise<T> {
    const previous = this.exclusiveChain
    let release: () => void = () => {}
    this.exclusiveChain = new Promise<void>((resolveLock) => {
      release = resolveLock
    })
    await previous
    try {
      return await task()
    } finally {
      release()
    }
  }

  // 检查是否已取消
  private isCancelled(): boolean {
    if (this.cancelCheckCallback !== null) {
      return this.cancelCheckCallback()
    }
    return false
  }

  private normalizeFunctionName(functionName: string): string {
    const rawName = functionName as string | null | undefined
    if (rawName === undefined || rawName === null) {
      return ''
    }
    return rawName.trim()
  }

  private resolveToolId(functionName: string): string | undefined {
    if (functionName !== '') {
      const direct = this.registry.getToolIdByFunctionName(functionName)
      if (direct !== undefined) {
        return direct
      }
    }

    const normalized = functionName.toLowerCase().replace(/[\s\-]+/g, '_')
    if ((normalized === 'exa_search' || normalized === 'websearch' || normalized === 'search_web'
      || normalized === 'internet_search' || normalized === 'web_search_exa')
      && this.registry.isToolRegistered('web_search')) {
      return 'web_search'
    }
    // 模型沿用旧的 *_to_text 名字时，仍然路由到改名后的工具，而不是判为未提供。
    const aliased = resolveLegacyToolId(normalized)
    if (aliased !== normalized && this.registry.isToolRegistered(aliased)) {
      return aliased
    }
    return undefined
  }

  private isAskUserFunctionName(functionName: string): boolean {
    const normalized = functionName.toLowerCase().replace(/[\s\-]+/g, '_')
    return normalized === ASK_USER_TOOL_ID || normalized === 'user_input' || normalized === 'ask'
  }

  private isFunctionAllowedForRound(functionName: string, allowedFunctionNames: string[]): boolean {
    let canonicalName = functionName
    if (this.isAskUserFunctionName(functionName)) {
      canonicalName = ASK_USER_TOOL_ID
    } else {
      const toolId = this.resolveToolId(functionName)
      if (toolId !== undefined) {
        const registeredTool = this.registry.getTool(toolId)
        if (registeredTool !== undefined) {
          canonicalName = registeredTool.definition.function.name
        }
      }
    }
    return allowedFunctionNames.includes(canonicalName)
  }

  private buildUnadvertisedToolResult(toolCall: ToolCall, functionName: string): ToolResult {
    const displayName = functionName !== '' ? functionName : 'unknown'
    console.warn('ToolExecutionService', `Rejected tool not advertised in this round: ${displayName}`)
    return new ToolResult(
      toolCall.id,
      JSON.stringify({
        error: '工具未在本轮提供',
        code: 'TOOL_NOT_ADVERTISED',
        functionName: displayName
      }),
      true,
      displayName,
      toolCall.sourceLabel
    )
  }

  private isWebSearchToolId(toolId: string): boolean {
    return toolId === 'web_search'
  }

  private normalizeSearchQueryKey(query: string): string {
    return query.toLowerCase().replace(/\s+/g, ' ').trim()
  }

  private resolveSearchPaginationQuery(args: WebSearchPaginationArgs): string {
    const candidates: string[] = []
    if (args.url !== undefined) {
      candidates.push(args.url)
    }
    if (args.query !== undefined) {
      candidates.push(args.query)
    }
    if (args.q !== undefined) {
      candidates.push(args.q)
    }
    if (args.keywords !== undefined) {
      candidates.push(args.keywords)
    }
    for (let i = 0; i < candidates.length; i++) {
      const candidate = candidates[i].trim()
      if (candidate !== '') {
        return candidate
      }
    }
    return ''
  }

  private applyWebSearchPagination(toolCall: ToolCall): void {
    let parsed: WebSearchPaginationArgs = {}
    try {
      parsed = JSON.parse(toolCall.arguments) as WebSearchPaginationArgs
    } catch (_error) {
      return
    }

    const rawQuery = this.resolveSearchPaginationQuery(parsed)
    if (rawQuery === '') {
      return
    }

    const existingPage = parsed.page
    if (typeof existingPage === 'number' && existingPage > 0) {
      return
    }

    const key = this.normalizeSearchQueryKey(rawQuery)
    const previousCount = this.webSearchQueryCounts.get(key)
    const nextPage = previousCount === undefined ? 1 : previousCount + 1
    this.webSearchQueryCounts.set(key, nextPage)
    parsed.page = nextPage
    toolCall.arguments = JSON.stringify(parsed)
    if (nextPage > 1) {
      console.info('ToolExecutionService', `Repeated web_search query detected, using page ${nextPage}: ${rawQuery}`)
    }
  }

  private buildCancelledResult(toolCall: ToolCall, displayName: string, sourceLabel: string): ToolResult {
    return new ToolResult(
      toolCall.id,
      JSON.stringify({ error: '工具执行已取消', cancelled: true }),
      true,
      displayName,
      sourceLabel
    )
  }

  private async requestApprovalIfNeeded(toolCall: ToolCall, tool: RegisteredTool,
    context: ToolExecutionContext): Promise<ToolApprovalResult> {
    const sessionId = context.sessionId
    if (!requiresToolApproval(tool.config, toolCall.arguments, sessionId)) {
      return ToolApprovalResult.approve()
    }
    if (this.approvalCallback === null) {
      return ToolApprovalResult.unavailable('工具审批界面不可用')
    }
    try {
      if (tool.id !== PYTHON_SANDBOX_TOOL_ID) return await this.approvalCallback(toolCall, tool, sessionId)
      const pending = this.workspaceApprovals.get(sessionId)
      if (pending !== undefined) return await pending
      const approval = this.approvalCallback(toolCall, tool, sessionId).then((decision: ToolApprovalResult) => {
        if (decision.status === ToolApprovalStatus.APPROVED) {
          if (context.isCancelled() || this.isCancelled()) return ToolApprovalResult.cancel()
          getPythonWorkspaceService().setFullAccess(sessionId, true)
        }
        return decision
      })
      this.workspaceApprovals.set(sessionId, approval)
      try {
        return await approval
      } finally {
        this.workspaceApprovals.delete(sessionId)
      }
    } catch (error) {
      console.error('ToolExecutionService', `Approval callback failed: ${JSON.stringify(error)}`)
      return ToolApprovalResult.unavailable(`工具审批失败: ${JSON.stringify(error)}`)
    }
  }

  private buildApprovalDeniedResult(toolCall: ToolCall, tool: RegisteredTool, approval: ToolApprovalResult): ToolResult {
    if (approval.status === ToolApprovalStatus.REJECTED) {
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: '用户拒绝了工具调用',
          rejected: true,
          message: approval.message !== ''
            ? approval.message
            : '用户未授权执行该工具调用。请不要继续调用同一工具，直接向用户说明已取消或询问是否需要修改后重试。'
        }),
        true,
        tool.config.name,
        tool.config.sourceLabel
      )
    }

    if (approval.status === ToolApprovalStatus.UNAVAILABLE) {
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: '工具审批不可用',
          approvalUnavailable: true,
          message: approval.message !== '' ? approval.message : '未能展示或连接工具审批界面，请稍后重试。'
        }),
        true,
        tool.config.name,
        tool.config.sourceLabel
      )
    }

    if (!this.isCancelled()) {
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: '用户关闭了工具审批',
          rejected: true,
          message: approval.message !== ''
            ? approval.message
            : '工具审批面板已关闭，本次工具调用未执行。请直接向用户说明未执行或询问是否调整后继续。'
        }),
        true,
        tool.config.name,
        tool.config.sourceLabel
      )
    }

    return new ToolResult(
      toolCall.id,
      JSON.stringify({
        error: '工具审批已取消',
        cancelled: true,
        message: approval.message !== '' ? approval.message : '用户已停止生成，本次工具调用未执行。'
      }),
      true,
      tool.config.name,
      tool.config.sourceLabel
    )
  }

  private async handleAskUser(toolCall: ToolCall): Promise<ToolResult> {
    toolCall.toolId = ASK_USER_TOOL_ID
    toolCall.displayName = '向用户提问'
    // 子智能体会预先打上“子智能体 · xxx”来源标签，保留它以便 UI 区分调用来源
    if (toolCall.sourceLabel === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = 'read'

    // 到执行阶段参数应已完整；坏 JSON 不能进入待回答栈，否则用户永远看不到问题。
    // 不猜测缺失字符，只把结构化错误交回模型，让其重新提交有效的问题。
    const parsedQuestions = parseAskUserQuestions(toolCall.arguments)
    if (parsedQuestions.status !== 'ready') {
      console.warn('ToolExecutionService', `Rejected ask_user arguments: ${parsedQuestions.status}`)
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'ask_user 参数无法解析，未向用户展示问题。',
          code: 'INVALID_ASK_USER_ARGUMENTS',
          reason: parsedQuestions.status,
          message: '请重新调用 ask_user，arguments 必须为完整有效的 JSON 对象，包含非空 questions 数组；每项包含 id、question、selection_type，以及选择题的 options。'
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAskUserAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAskUserAnswers.delete(toolCall.id)
        }
        this.pendingAskUserAnswers.set(toolCall.id, new PendingAskUserRuntime(resolve, toolCall))
        this.notifyPendingAskUserChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `ask_user failed: ${JSON.stringify(error)}`)
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `ask_user 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: '用户未回答该问题', cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // 执行单个工具调用
  async executeToolCall(toolCall: ToolCall, allowedFunctionNames: string[],
    context: ToolExecutionContext = new ToolExecutionContext()): Promise<ToolResult> {
    if (this.shouldStopToolLoop(context.requestId, context.actorId)) {
      return new ToolResult(toolCall.id, JSON.stringify({ error: 'tool_no_progress', message: this.progressGuard.getStopMessage(context.requestId, context.actorId) }),
        true, toolCall.displayName, toolCall.sourceLabel)
    }
    // 保留模型传入的参数，分页等执行层补全不应把原样重试伪装成不同调用。
    const requestedArguments = toolCall.arguments
    const result = await this.executeToolCallOnce(toolCall, allowedFunctionNames, context)
    const notice = this.progressGuard.observe(context.requestId, context.actorId,
      this.normalizeFunctionName(toolCall.functionName), requestedArguments, result.content)
    if (notice !== '') {
      result.content = this.appendExecutionNotice(result.content, notice)
    }
    return result
  }

  beginToolTurn(requestId: string, actorId: string = 'main', language: PromptLanguage = PromptLanguage.ZH_CN): void {
    this.progressGuard.beginTurn(requestId, actorId, language)
  }

  endToolRequest(requestId: string): void {
    this.progressGuard.endRequest(requestId)
    getBuiltinBrowserManager().endRequest(requestId)
  }

  shouldStopToolLoop(requestId: string, actorId: string = 'main'): boolean {
    return this.progressGuard.shouldStop(requestId, actorId)
  }

  private appendExecutionNotice(content: string, notice: string): string {
    try {
      const data = JSON.parse(content) as Record<string, Object>
      if (data !== null && typeof data === 'object' && !Array.isArray(data)) {
        data['applicationExecutionNotice'] = notice
        return JSON.stringify(data)
      }
    } catch (_error) {}
    return `${content}\n\n[应用执行提醒]\n${notice}`
  }

  private async executeToolCallOnce(toolCall: ToolCall, allowedFunctionNames: string[],
    context: ToolExecutionContext): Promise<ToolResult> {
    console.info('ToolExecutionService', `Executing tool call: ${toolCall.functionName} (${toolCall.id})`)

    // 检查是否已取消
    if (this.isCancelled()) {
      console.info('ToolExecutionService', `Tool execution cancelled: ${toolCall.functionName}`)
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    const normalizedFunctionName = this.normalizeFunctionName(toolCall.functionName)
    if (!this.isFunctionAllowedForRound(normalizedFunctionName, allowedFunctionNames)) {
      return this.buildUnadvertisedToolResult(toolCall, normalizedFunctionName)
    }
    if (this.isAskUserFunctionName(normalizedFunctionName)) {
      return await this.handleAskUser(toolCall)
    }

    // 通过函数名获取工具 ID
    const toolId = this.resolveToolId(normalizedFunctionName)
    if (toolId === undefined) {
      const displayName = normalizedFunctionName !== '' ? normalizedFunctionName : 'null'
      console.error('ToolExecutionService', `Tool not found: ${displayName}`)
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `未知工具: ${displayName}` }),
        true,
        displayName,
        toolCall.sourceLabel
      )
    }

    const registeredTool = this.registry.getTool(toolId)
    if (registeredTool === undefined) {
      console.error('ToolExecutionService', `Registered tool not found: ${toolId}`)
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `工具未注册: ${toolId}` }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.toolId = registeredTool.id
    toolCall.displayName = registeredTool.config.name
    toolCall.sourceType = registeredTool.config.sourceType
    // 流式解析出的工具调用 sourceLabel 恒为空；子智能体镜像的调用会预先打上
    // “子智能体 · xxx”标签，保留它以便 UI 区分调用来源
    if (toolCall.sourceLabel === '') {
      toolCall.sourceLabel = registeredTool.config.sourceLabel
    }
    toolCall.permissionLevel = registeredTool.config.permissionLevel
    if (this.isWebSearchToolId(toolId)) {
      this.applyWebSearchPagination(toolCall)
    }

    const approval = await this.requestApprovalIfNeeded(toolCall, registeredTool, context)
    if (approval.status !== ToolApprovalStatus.APPROVED) {
      return this.buildApprovalDeniedResult(toolCall, registeredTool, approval)
    }

    // 获取工具执行器
    const executor = this.registry.getToolExecutor(toolId)
    if (executor === undefined) {
      console.error('ToolExecutionService', `Executor not found for tool: ${toolId}`)
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `工具执行器未找到: ${toolId}` }),
        true,
        registeredTool.config.name,
        registeredTool.config.sourceLabel
      )
    }

    try {
      // 执行工具
      const startTime = Date.now()
      const callContext = context.withActor(context.actorId)
      callContext.isCancelled = (): boolean => context.isCancelled() || this.isCancelled()
      const result = await executor.execute(toolCall.arguments, callContext)

      // 执行完成后再次检查是否取消（避免返回已取消的结果）
      if (this.isCancelled()) {
        console.info('ToolExecutionService', `Tool execution cancelled after completion: ${toolCall.functionName}`)
        return this.buildCancelledResult(toolCall, registeredTool.config.name, registeredTool.config.sourceLabel)
      }

      const duration = Date.now() - startTime
      console.info('ToolExecutionService', `Tool ${toolCall.functionName} completed in ${duration}ms`)

      let isError = false
      try {
        const parsed = JSON.parse(result) as Record<string, Object>
        // 仅当 error 字段为非空字符串才视为错误；空字符串（如 Pyodide 成功结果带 error:''）不算
        const errorField = parsed.error
        const hasError = errorField !== undefined && errorField !== null && errorField !== ''
        isError = parsed.isError === true || hasError
      } catch (_error) {}

      const toolResult = new ToolResult(
        toolCall.id,
        result,
        isError,
        registeredTool.config.name,
        registeredTool.config.sourceLabel
      )
      if (!isError) {
        toolResult.inputAttachments = callContext.inputAttachments
      }
      return toolResult
    } catch (error) {
      const errorDetail = formatToolExecutionError(error)
      console.error('ToolExecutionService', `Tool execution error: ${errorDetail}`)
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `工具执行失败: ${errorDetail}` }),
        true,
        registeredTool.config.name,
        registeredTool.config.sourceLabel
      )
    }
  }

  // 批量执行工具调用（串行，避免多个确认框并发弹出）
  async executeToolCalls(toolCalls: ToolCall[], allowedFunctionNames: string[],
    context: ToolExecutionContext = new ToolExecutionContext()): Promise<ToolResult[]> {
    console.info('ToolExecutionService', `Executing ${toolCalls.length} tool calls`)

    // 检查是否已取消
    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'Tool execution cancelled before batch execution')
      return toolCalls.map(tc => new ToolResult(
        tc.id,
        JSON.stringify({ error: '工具执行已取消', cancelled: true }),
        true,
        tc.displayName,
        tc.sourceLabel
      ))
    }

    const results: ToolResult[] = []
    for (let i = 0; i < toolCalls.length; i++) {
      results.push(await this.executeToolCall(toolCalls[i], allowedFunctionNames, context))
    }
    return results
  }

  // 检查工具是否可用
  isToolAvailable(functionName: string): boolean {
    const normalizedFunctionName = this.normalizeFunctionName(functionName)
    if (this.isAskUserFunctionName(normalizedFunctionName)) {
      return true
    }
    const toolId = this.resolveToolId(normalizedFunctionName)
    return toolId !== undefined
  }
}

// 导出单例实例获取方法
export function getToolExecutionService(): ToolExecutionService {
  return ToolExecutionService.getInstance()
}
