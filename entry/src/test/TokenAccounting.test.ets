import { describe, it, expect } from '@ohos/hypium'
import {
  ApiStyle,
  AssistantResponseSegment,
  AssistantResponseSegmentType,
  AttachmentType,
  BillingTimePeriod,
  ChatMessage,
  ChatSession,
  MessageAttachment,
  MessageRole,
  ModelInfo,
  OpenAITransport,
  ProviderType,
  ReasoningLevel,
  ToolCall,
  ToolDefinition,
  ToolFunction,
  ToolParameters,
  ToolResult
} from '../main/ets/models/ChatModels'
import {
  buildContextUsageFromRequestTokens,
  ContextTokenBreakdown,
  ContextTokenCategory,
  estimateExtraPromptTokens,
  resolveContextInputBudgetTokens,
  resolveContextWindowTokens,
  resolveRequestMaxOutputTokens
} from '../main/ets/utils/ContextWindowUtils'
import {
  applyEstimatedBilling,
  calculateCacheAwareEstimatedCost,
  doBillingPeakPeriodsOverlap,
  estimateAssistantOutputTokens,
  estimateProviderManagedAttachmentTokens,
  estimateTextTokens,
  formatCacheHitPercent,
  hasOverlappingBillingPeakPeriods,
  isBillingPeakMinute,
  isDeviceLocalRestDay,
  ModelBillingSnapshot,
  resolveModelBillingPrices,
  RequestTokenUsageTracker
} from '../main/ets/utils/ModelBillingUtils'
import { ContextCompactionService, ContextCompactionStatus } from '../main/ets/services/ContextCompactionService'
import {
  buildSummaryTranscriptUserMessage,
  frameSummaryBatchForProvider,
  normalizeCompactionSummaryMessages,
  RequestCompactionPlan,
  resolveCompactionSummaryOutputBudget,
  resolveCompactionSummaryReasoningLevel,
  selectAutomaticCompactionCut,
  takeSummaryBatch
} from '../main/ets/utils/RequestCompactionPlan'
import { CompatibilityProviderInfo } from '../main/ets/services/ProviderCompatibilityRegistry'
import { PromptLanguage } from '../main/ets/utils/PromptLanguageUtils'
import { AIApiConfig, AIApiService, RequestMessage } from '../main/ets/services/AIApiService'

export default function tokenAccountingTest() {
  describe('tokenAccountingTest', () => {
    it('uses_the_configured_window_or_the_256k_default', 0, () => {
      expect(resolveContextWindowTokens(1024, 500000)).assertEqual(1024)
      const defaultWindow = resolveContextWindowTokens(0, 500000)
      expect(defaultWindow).assertEqual(256000)
      expect(resolveContextInputBudgetTokens(defaultWindow, 32768)).assertEqual(223232)
      expect(resolveContextWindowTokens(Number.NaN, 200000)).assertEqual(200000)
    })

    it('reserves_output_tokens_from_the_effective_input_budget', 0, () => {
      expect(resolveContextInputBudgetTokens(128000, 32768)).assertEqual(95232)
      const usage = buildContextUsageFromRequestTokens(76186, 128000, 32768, 80)
      expect(usage.limitTokens).assertEqual(95232)
      expect(usage.modelWindowTokens).assertEqual(128000)
      expect(usage.outputReserveTokens).assertEqual(32768)
      expect(usage.overThreshold).assertEqual(true)
    })

    it('tightens_max_output_against_the_actual_request_input', 0, () => {
      expect(resolveRequestMaxOutputTokens(32768, 128000, 120000)).assertEqual(8000)
      expect(resolveRequestMaxOutputTokens(4096, 0, 999999)).assertEqual(4096)
    })

    it('shows_subpercent_changes_without_triggering_compaction_early', 0, () => {
      const below = buildContextUsageFromRequestTokens(79999, 110000, 10000, 80)
      expect(below.percent).assertEqual(79.9)
      expect(below.overThreshold).assertEqual(false)
      const threshold = buildContextUsageFromRequestTokens(80000, 110000, 10000, 80)
      expect(threshold.percent).assertEqual(80)
      expect(threshold.overThreshold).assertEqual(true)
    })

    it('shares_a_small_window_when_the_configured_output_maximum_exceeds_it', 0, () => {
      const usage = buildContextUsageFromRequestTokens(2048, 8192, 32768, 80)
      expect(usage.limitTokens).assertEqual(8191)
      expect(usage.dynamicOutputBudget).assertEqual(true)
      expect(usage.overThreshold).assertEqual(false)
      expect(resolveRequestMaxOutputTokens(32768, 8192, 2048)).assertEqual(6144)
    })

    it('keeps_category_estimates_in_step_with_reported_input_and_the_navigation_percentage', 0, () => {
      const counts = new ContextTokenBreakdown()
      counts.messages = 75
      counts.systemTools = 9
      counts.skills = 16
      const projected = buildContextUsageFromRequestTokens(counts.total, 1200, 200, 80)
      projected.breakdown = counts
      const reported = projected.withReportedInput(153)
      const parts = reported.breakdown.segmentsFor(reported.usedTokens)
      expect(parts.map(part => part.category).join(',')).assertEqual('messages,systemTools,skills')
      expect(parts.map(part => part.tokens).join(',')).assertEqual('115,14,24')
      expect(reported.remainingTokens).assertEqual(847)
      expect(reported.percent).assertEqual(15.3)
      for (const total of [0, 1, 99, 100, 1000, 1601]) {
        const snapshot = projected.withReportedInput(total)
        const segments = snapshot.breakdown.segmentsFor(snapshot.usedTokens)
        expect(segments.reduce((sum, segment) => sum + segment.tokens, 0)).assertEqual(total)
        expect(segments.every(segment => segment.tokens > 0)).assertTrue()
      }
      expect(new ContextTokenBreakdown().segmentsFor(12)[0].category).assertEqual(ContextTokenCategory.OTHER)
      expect(projected.usedTokens).assertEqual(100)
    })

    it('counts_the_complete_compaction_summary_wrapper', 0, () => {
      const summary = '用户正在修复上下文统计，已经确认必须包含系统提示、工具和当前输入。'
      const wrapped = ContextCompactionService.buildSummaryRequestPrompt(summary)
      expect(estimateExtraPromptTokens([wrapped]) > estimateExtraPromptTokens([summary])).assertEqual(true)
    })

    it('counts_whitespace_that_is_sent_to_the_tokenizer', 0, () => {
      expect(estimateTextTokens('a               b') > estimateTextTokens('ab')).assertEqual(true)
      expect(estimateTextTokens('    ') > 0).assertEqual(true)
    })

    it('estimates_visual_inputs_from_pixels_independently_of_the_encoded_file_size', 0, () => {
      const frame = new MessageAttachment('browser-1-2', AttachmentType.IMAGE, 'frame.jpg', '', 'image/jpeg', 5000)
      frame.imageWidth = 320
      frame.imageHeight = 320
      const small = estimateProviderManagedAttachmentTokens(frame)
      frame.imageWidth = 768
      frame.imageHeight = 1600
      const full = estimateProviderManagedAttachmentTokens(frame)
      expect(full - small).assertEqual(24 * 50 - 10 * 10)
      frame.size *= 20
      expect(estimateProviderManagedAttachmentTokens(frame)).assertEqual(full)
      expect(estimateProviderManagedAttachmentTokens(frame, 'openai/gpt-4o-mini') >
        estimateProviderManagedAttachmentTokens(frame, 'openai/gpt-4o')).assertTrue()
      frame.imageWidth = 0
      expect(estimateProviderManagedAttachmentTokens(frame) > small).assertTrue()
    })

    it('counts_only_the_fields_and_tools_sent_by_the_configured_transport', 0, () => {
      const api = AIApiService.createIsolated()
      const config: AIApiConfig = { providerId: 'test', providerType: ProviderType.CUSTOM,
        apiStyle: ApiStyle.OPENAI, apiKey: '', baseUrl: '', openaiTransport: OpenAITransport.RESPONSES }
      const tools = [new ToolDefinition(new ToolFunction('browser', '页面'.repeat(100), new ToolParameters()))]
      const assistant = new RequestMessage('assistant', 'ok')
      assistant.reasoningContent = '想'.repeat(1000)
      const plain = api.estimateRequestInputTokens(config, [new RequestMessage('assistant', 'ok')], 'test')
      expect(api.estimateRequestInputTokens(config, [assistant], 'test')).assertEqual(plain)
      expect(api.estimateRequestInputTokens(config, [assistant], 'test', 'off', tools) > plain).assertTrue()
      assistant.toolCalls = [new ToolCall('call-id', 'browser', '参'.repeat(100))]
      expect(api.estimateRequestInputTokens(config, [assistant], 'test') > plain).assertTrue()
      for (const style of [ApiStyle.ANTHROPIC, ApiStyle.GOOGLE]) {
        config.apiStyle = style
        const sameText = api.estimateRequestInputTokens(config, [new RequestMessage('assistant', 'ok')], 'test')
        expect(api.estimateRequestInputTokens(config, [assistant], 'test', 'off', tools)).assertEqual(sameText)
      }
    })

    it('separates_tool_schemas_skill_documents_and_message_attachments_without_double_counting', 0, () => {
      const api = AIApiService.createIsolated()
      const config: AIApiConfig = { providerId: 'test', providerType: ProviderType.CUSTOM,
        apiStyle: ApiStyle.OPENAI, apiKey: '', baseUrl: '' }
      const catalog = '可用的绘图技能'
      const system = new RequestMessage('system', '回答用户的问题。\n\n' + catalog)
      system.skillPromptTokens = estimateTextTokens(catalog)
      const calls = RequestMessage.createAssistantWithToolCalls('', [
        new ToolCall('s', 'use_skill', '{}'), new ToolCall('b', 'browser', '{}')
      ])
      const document = RequestMessage.createToolResultMessage('s', '技能文档'.repeat(100))
      const page = RequestMessage.createToolResultMessage('b', '网页提到了 use_skill 和 MCP')
      const messages = [system, calls, page, document]
      const builtIn = new ToolDefinition(new ToolFunction('use_skill', '读取文档', new ToolParameters()))
      const mcp = new ToolDefinition(new ToolFunction('mcp__server__lookup__id', '查询文档', new ToolParameters()))
      const schemaTokens = (tool: ToolDefinition): number => 8 + estimateTextTokens(tool.function.name) +
        estimateTextTokens(tool.function.description) + estimateTextTokens(JSON.stringify(tool.function.parameters.toJsonObject()))
      const image = new MessageAttachment('browser-1-2', AttachmentType.IMAGE, 'page.jpg', '', 'image/jpeg')
      image.base64Data = 'YQ=='
      image.imageWidth = 800
      image.imageHeight = 1200
      const native = new RequestMessage('user', '附件', [image])
      native.sourceToolCallId = 'b'
      for (const transport of [OpenAITransport.RESPONSES, OpenAITransport.CHAT_COMPLETIONS]) {
        config.openaiTransport = transport
        const counts = api.estimateRequestInputBreakdown(config, messages, 'test', 'off', [builtIn, mcp])
        expect(counts.skills).assertEqual(system.skillPromptTokens + estimateTextTokens(document.content))
        expect(counts.systemTools).assertEqual(schemaTokens(builtIn))
        expect(counts.mcpTools).assertEqual(schemaTokens(mcp))
        const systemOverhead = transport === OpenAITransport.RESPONSES ? 0 : 4 + estimateTextTokens('system')
        expect(counts.systemPrompt).assertEqual(3 + systemOverhead + estimateTextTokens(system.content) - system.skillPromptTokens)
        const withImage = api.estimateRequestInputBreakdown(config, messages.concat([native]), 'test', 'off', [builtIn, mcp])
        const imageMessageCost = 4 + estimateTextTokens('user') + estimateTextTokens(native.content) +
          estimateProviderManagedAttachmentTokens(image, 'test')
        expect(withImage.messages - counts.messages).assertEqual(imageMessageCost)
        expect(withImage.total - counts.total).assertEqual(imageMessageCost)
      }
      for (const style of [ApiStyle.ANTHROPIC, ApiStyle.GOOGLE]) {
        config.apiStyle = style
        const counts = api.estimateRequestInputBreakdown(config, [system], 'test', 'off', [builtIn, mcp])
        expect(counts.systemTools + counts.mcpTools).assertEqual(0)
        expect(counts.skills).assertEqual(system.skillPromptTokens)
        expect(counts.total).assertEqual(3 + estimateTextTokens(system.content))
      }
    })

    it('does_not_charge_tool_results_or_returned_images_as_generated_output', 0, () => {
      const reply = new ChatMessage('a', MessageRole.ASSISTANT, 'ok')
      reply.toolCalls = [new ToolCall('call', 'browser', '{}')]
      const output = estimateAssistantOutputTokens(reply)
      reply.toolResults.push(new ToolResult('call', '正文'.repeat(500)))
      reply.attachments.push(new MessageAttachment('image', AttachmentType.IMAGE, 'image.png', '', 'image/png'))
      expect(estimateAssistantOutputTokens(reply)).assertEqual(output)
    })

    it('distinguishes_draft_files_sent_text_and_binary_tool_inputs', 0, () => {
      const config: AIApiConfig = { providerId: 'test', providerType: ProviderType.CUSTOM,
        apiStyle: ApiStyle.OPENAI, apiKey: '', baseUrl: '' }
      const api = AIApiService.createIsolated()
      const file = new MessageAttachment('text', AttachmentType.FILE, 'log.txt', '/cache/log.txt', 'text/plain', 12000)
      const message = new RequestMessage('user', 'Read this', [file])
      const withoutFile = api.estimateRequestInputTokens(config, [message], 'model')
      const withDraft = api.estimateRequestInputTokens(config, [message], 'model', 'off', undefined, true)
      expect(withDraft - withoutFile >= 4000).assertTrue()
      file.base64Data = 'YQ=='
      const sent = api.estimateRequestInputTokens(config, [message], 'model')
      expect(sent - withoutFile).assertEqual(estimateTextTokens('附件 log.txt 内容:\n```\na\n```'))
      const result = RequestMessage.createToolResultMessage('id', 'ok')
      const resultOnly = api.estimateRequestInputTokens(config, [result], 'model')
      result.attachments = [file]
      expect(api.estimateRequestInputTokens(config, [result], 'model')).assertEqual(resultOnly)
    })

    it('does_not_convert_binary_file_size_into_context_tokens', 0, () => {
      const small = new MessageAttachment(
        'small',
        AttachmentType.FILE,
        'report.pdf',
        '/tmp/report.pdf',
        'application/pdf',
        1024
      )
      const large = new MessageAttachment(
        'large',
        AttachmentType.FILE,
        'report.pdf',
        '/tmp/report.pdf',
        'application/pdf',
        100 * 1024 * 1024
      )
      expect(estimateProviderManagedAttachmentTokens(small))
        .assertEqual(estimateProviderManagedAttachmentTokens(large))
    })

    it('uses_actual_request_tokens_for_manual_compaction_accounting', 0, () => {
      const message = new ChatMessage('user', MessageRole.USER, '需要压缩的会议记录与具体决策。'.repeat(40))
      const summary = '用户正在修复附件上下文统计；附件由工具读取，摘要必须保留工具返回的实际文本和当前任务进度。'
      const result = ContextCompactionService.getInstance().buildManualCompaction(
        'session-token-accounting',
        [message],
        summary,
        4000,
        0,
        900
      )
      expect(result.applied).assertEqual(true)
      expect(result.beforeTokens).assertEqual(900)
    })

    it('uses_projected_request_savings_and_the_first_retained_message_for_tool_compaction', 0, () => {
      const history = [
        new ChatMessage('old', MessageRole.USER, 'old question'),
        new ChatMessage('reply', MessageRole.ASSISTANT, 'old answer'),
        new ChatMessage('current', MessageRole.USER, 'current question')
      ]
      const summary = '这是一个覆盖第一轮的历史摘要，包含之前已经确认的任务、取舍、验证结果与下一轮需要保留的决策。'
      const service = ContextCompactionService.getInstance()
      const result = service.buildAutomaticCompaction('session', history, summary, 10000, 0, 8000, '',
        (firstKept: string, _summary: string): number => firstKept === 'current' ? 2500 : 0)
      expect(result.applied).assertEqual(true)
      expect(result.afterTokens).assertEqual(5500)
      expect(result.firstRetainedId).assertEqual('current')
      expect(result.anchorMessageId).assertEqual('reply')
      const noSavings = service.buildAutomaticCompaction('session', history, summary, 10000, 0, 8000, '',
        (_firstKept: string, _summary: string): number => -10)
      expect(noSavings.applied).assertEqual(false)
    })

    it('reduces_the_actual_browser_request_without_splitting_parallel_calls_or_losing_user_guidance', 0, () => {
      const question = new RequestMessage('user', '比较这几页的价格')
      question.conversationUserId = 'user'
      const first = [new ToolCall('left', 'browser', '{}'), new ToolCall('right', 'browser', '{}')]
      const latest = new ToolCall('latest', 'browser', '{}')
      const frame = new MessageAttachment('browser-1-2-3', AttachmentType.IMAGE, 'screen.jpg', '', 'image/jpeg')
      frame.imageWidth = 800
      frame.imageHeight = 1200
      frame.base64Data = 'YQ=='
      const native = new RequestMessage('user', 'browser frame', [frame])
      native.sourceToolCallId = 'left'
      const steer = new RequestMessage('user', '也请记录币种')
      const request = [new RequestMessage('system', 'base'), question, RequestMessage.createAssistantWithToolCalls('', first),
        RequestMessage.createToolResultMessage('right', '价格与币种'.repeat(1000)),
        RequestMessage.createToolResultMessage('left', '左侧页面结果'.repeat(1000)), native, steer,
        RequestMessage.createAssistantWithToolCalls('', [latest]), RequestMessage.createToolResultMessage('latest', '最新价格')]
      const plan = RequestCompactionPlan.forActiveTools(request, 'user', 'answer')
      expect(plan?.throughToolCallId).assertEqual('right')
      if (plan === null) return
      const kept = plan.withSummary('两个页面的原始报价及币种已经确认，继续核对最新价格。', PromptLanguage.ZH_CN)
      expect(kept.includes(question) && kept.includes(steer) && kept.includes(native)).assertTrue()
      expect(kept.filter(message => message.role === 'tool').map(message => message.toolCallId).join(',')).assertEqual('latest')
      expect(kept.filter(message => message.toolCalls.length > 0)[0].toolCalls[0].id).assertEqual('latest')
      expect(plan.removed.filter(message => message.role === 'tool').length).assertEqual(2)
      const api = AIApiService.createIsolated()
      const config: AIApiConfig = { providerId: 'test', providerType: ProviderType.CUSTOM, apiStyle: ApiStyle.OPENAI,
        apiKey: '', baseUrl: '', openaiTransport: OpenAITransport.RESPONSES }
      const before = api.estimateRequestInputBreakdown(config, request, 'test')
      const after = api.estimateRequestInputBreakdown(config, kept, 'test')
      expect(after.messages < before.messages).assertTrue()
      expect(after.total < before.total).assertTrue()
      // Joining system fields may also charge a separator and tokenizer rounding.
      expect(Math.abs(after.systemPrompt - before.systemPrompt) <= 1).assertTrue()
      expect(RequestCompactionPlan.forActiveTools(request.slice(0, 4), 'user', 'answer') === null).assertTrue()
      expect(RequestCompactionPlan.forActiveTools(request.slice(0, 5), 'user', 'answer')?.throughToolCallId).assertEqual('right')
    })

    it('replays_only_the_unsummarized_part_on_the_saved_branch_without_changing_the_chat_record', 0, () => {
      const user = new ChatMessage('user', MessageRole.USER, 'active question')
      const assistant = new ChatMessage('answer', MessageRole.ASSISTANT, 'final answer')
      assistant.parentId = user.id
      // Parallel events need not be returned by the database in their original array order.
      assistant.toolCalls = ['second', 'first', 'new'].map(id => new ToolCall(id, 'browser'))
      assistant.toolResults = assistant.toolCalls.map(call => new ToolResult(call.id, call.id))
      assistant.reasoningContent = 'new reasoning'
      assistant.responseSegments = [new AssistantResponseSegment('r1', AssistantResponseSegmentType.REASONING, 'old'),
        new AssistantResponseSegment('calls', AssistantResponseSegmentType.TOOL_CALLS, '', ['first', 'second']),
        new AssistantResponseSegment('guide', AssistantResponseSegmentType.USER_GUIDANCE, 'a correction'),
        new AssistantResponseSegment('tool-reasoning', AssistantResponseSegmentType.REASONING, 'intermediate reasoning'),
        new AssistantResponseSegment('r2', AssistantResponseSegmentType.REASONING, 'new reasoning')]
      const next = new ChatMessage('next', MessageRole.USER, 'next question')
      const history = [new ChatMessage('earlier', MessageRole.USER, 'old'), user, assistant, next]
      const session = new ChatSession('session', 'test', 'model')
      session.contextSummary = 'saved summary'
      session.contextSummaryAnchorId = assistant.id
      session.contextSummaryThroughToolCallId = 'second'
      const replay = ContextCompactionService.getEffectiveMessages(session, history)
      expect(replay.map(message => message.id).join(',')).assertEqual('user,answer,next')
      expect(replay[1].toolCalls.map(call => call.id).join(',')).assertEqual('new')
      expect(replay[1].toolResults.map(result => result.toolCallId).join(',')).assertEqual('new')
      expect(replay[1].reasoningContent).assertEqual('new reasoning')
      expect(replay[1].content).assertEqual('final answer')
      expect(replay[1].responseSegments.some(segment => segment.content === 'a correction')).assertTrue()
      expect(assistant.toolCalls.length).assertEqual(3)
      const sibling = [history[0], user, new ChatMessage('other-answer', MessageRole.ASSISTANT, 'different answer')]
      expect(ContextCompactionService.isCompactionValidForMessages(session, sibling)).assertFalse()
      expect(ContextCompactionService.getEffectiveMessages(session, sibling).length).assertEqual(3)
      session.contextSummaryThroughToolCallId = 'missing'
      expect(ContextCompactionService.getEffectiveMessages(session, history).length).assertEqual(4)
      session.contextSummaryThroughToolCallId = ''
      expect(ContextCompactionService.getEffectiveMessages(session, history).map(message => message.id).join(',')).assertEqual('next')
    })

    it('fits_oversized_tool_results_into_summary_requests_without_losing_text_or_attachments', 0, () => {
      const body = '网页🙂'.repeat(13)
      const file = new MessageAttachment('photo', AttachmentType.IMAGE, 'photo.jpg', '', 'image/jpeg')
      const pending = [new RequestMessage('user', body, [file]), new RequestMessage('assistant', 'done')]
      const parts: RequestMessage[] = []
      while (pending.length > 0) {
        const batch = takeSummaryBatch(pending, data => data.reduce((size, message) =>
          size + message.content.length + 6 * message.attachments.length, 0) <= 7)
        expect(batch.length > 0).assertTrue()
        if (batch.length === 0) return
        for (const part of batch) parts.push(part)
      }
      expect(parts.map(message => message.content).join('')).assertEqual(body + 'done')
      expect(parts.some(message => /[\uD800-\uDBFF]$/.test(message.content))).assertFalse()
      expect(parts.filter(message => message.attachments.includes(file)).length).assertEqual(1)
      const indivisible = [new RequestMessage('user', '', [file])]
      expect(takeSummaryBatch(indivisible, _batch => false).length).assertEqual(0)
      expect(indivisible[0].attachments[0].id).assertEqual('photo')
    })

    it('accumulates_actual_and_fallback_usage_across_api_rounds', 0, () => {
      const message = new ChatMessage('assistant', MessageRole.ASSISTANT, '')
      const tracker = new RequestTokenUsageTracker(message)

      tracker.beginRound(100)
      tracker.updateCurrentRoundUsage(90, 10)
      tracker.finishRound(99)
      tracker.beginRound(200)
      tracker.finishRound(20)
      tracker.applyToMessage()

      expect(message.estimatedInputTokens).assertEqual(290)
      expect(message.estimatedOutputTokens).assertEqual(30)
      expect(message.tokenUsageTracked).assertEqual(true)
      expect(message.tokenUsageExact).assertEqual(false)
    })

    it('tracks_disjoint_cache_usage_buckets_across_api_rounds', 0, () => {
      const message = new ChatMessage('assistant-cache', MessageRole.ASSISTANT, '')
      const tracker = new RequestTokenUsageTracker(message)

      tracker.beginRound(100)
      tracker.updateCurrentRoundUsage(100, 10, 90, 0)
      tracker.finishRound(10)
      tracker.beginRound(100)
      tracker.updateCurrentRoundUsage(100, 5, 0, 100)
      tracker.finishRound(5)
      tracker.applyToMessage()

      expect(message.uncachedInputTokens).assertEqual(10)
      expect(message.cacheReadTokens).assertEqual(90)
      expect(message.cacheWriteTokens).assertEqual(100)
      expect(formatCacheHitPercent(
        message.uncachedInputTokens,
        message.cacheReadTokens,
        message.cacheWriteTokens
      )).assertEqual('45')
    })

    it('formats_cache_hit_rounding_like_deepseek_harness', 0, () => {
      expect(formatCacheHitPercent(10, 90, 0)).assertEqual('90')
      expect(formatCacheHitPercent(5, 995, 0)).assertEqual('99.5')
      expect(formatCacheHitPercent(5, 9995, 0)).assertEqual('99.95')
      expect(formatCacheHitPercent(1, 19999, 0)).assertEqual('99.995')
      expect(formatCacheHitPercent(0, 10000, 0)).assertEqual('100')
    })

    it('prices_cache_hit_input_separately_and_keeps_one_output_price', 0, () => {
      const cost = calculateCacheAwareEstimatedCost(
        200,
        50,
        10,
        90,
        100,
        10,
        20,
        2
      )
      // 未命中输入=(10 未缓存 + 100 写入)，命中输入=90，输出统一按 20 计费。
      expect(Math.round(cost * 1_000_000)).assertEqual(2280)
    })

    it('bills_unclassified_estimated_input_as_cache_miss', 0, () => {
      const model = new ModelInfo('billing-cache-model', 'Billing cache model')
      model.billingEnabled = true
      model.inputPricePerMillion = 10
      model.outputPricePerMillion = 20
      model.billingCacheHitEnabled = true
      model.cacheReadPricePerMillion = 2

      const message = new ChatMessage('billing-cache-message', MessageRole.ASSISTANT, '')
      message.tokenUsageTracked = true
      message.estimatedInputTokens = 300
      message.estimatedOutputTokens = 50
      message.uncachedInputTokens = 10
      message.cacheReadTokens = 90
      message.cacheWriteTokens = 0

      applyEstimatedBilling(message, [], new ModelBillingSnapshot(model))
      // 100 个已分类输入之外的 200 个本地估算输入按未命中价计费。
      expect(Math.round(message.estimatedCost * 1_000_000)).assertEqual(3280)
    })

    it('resolves_peak_and_off_peak_prices_from_device_local_time', 0, () => {
      const model = new ModelInfo('billing-model', 'Billing model')
      model.billingTimeOfUseEnabled = true
      model.billingPeakPeriods = [new BillingTimePeriod(8 * 60, 22 * 60)]
      model.billingPeakInputPricePerMillion = 10
      model.billingPeakOutputPricePerMillion = 20
      model.billingPeakCacheReadPricePerMillion = 1
      model.billingOffPeakInputPricePerMillion = 4
      model.billingOffPeakOutputPricePerMillion = 8
      model.billingOffPeakCacheReadPricePerMillion = 0.4

      const peak = resolveModelBillingPrices(model, new Date(2026, 0, 1, 12, 30))
      const offPeak = resolveModelBillingPrices(model, new Date(2026, 0, 1, 23, 30))

      expect(peak.isPeak).assertEqual(true)
      expect(peak.inputPricePerMillion).assertEqual(10)
      expect(peak.outputPricePerMillion).assertEqual(20)
      expect(peak.cacheReadPricePerMillion).assertEqual(1)
      expect(offPeak.isPeak).assertEqual(false)
      expect(offPeak.inputPricePerMillion).assertEqual(4)
      expect(offPeak.outputPricePerMillion).assertEqual(8)
      expect(offPeak.cacheReadPricePerMillion).assertEqual(0.4)
    })

    it('supports_peak_periods_that_cross_midnight', 0, () => {
      expect(isBillingPeakMinute(23 * 60, 22 * 60, 8 * 60)).assertEqual(true)
      expect(isBillingPeakMinute(7 * 60 + 59, 22 * 60, 8 * 60)).assertEqual(true)
      expect(isBillingPeakMinute(8 * 60, 22 * 60, 8 * 60)).assertEqual(false)
      expect(isBillingPeakMinute(12 * 60, 22 * 60, 8 * 60)).assertEqual(false)
      expect(isBillingPeakMinute(12 * 60, 8 * 60, 8 * 60)).assertEqual(false)
    })

    it('uses_off_peak_prices_on_device_local_rest_days_when_enabled', 0, () => {
      const model = new ModelInfo('billing-model', 'Billing model')
      model.billingTimeOfUseEnabled = true
      model.billingPeakPeriods = [new BillingTimePeriod(8 * 60, 22 * 60)]
      model.billingPeakInputPricePerMillion = 10
      model.billingPeakOutputPricePerMillion = 20
      model.billingOffPeakInputPricePerMillion = 4
      model.billingOffPeakOutputPricePerMillion = 8

      const saturday = new Date(2026, 0, 3, 12, 30)
      const monday = new Date(2026, 0, 5, 12, 30)
      expect(isDeviceLocalRestDay(saturday)).assertEqual(true)
      expect(isDeviceLocalRestDay(monday)).assertEqual(false)
      expect(resolveModelBillingPrices(model, saturday).isPeak).assertEqual(true)

      model.billingRestDayOffPeakEnabled = true
      expect(resolveModelBillingPrices(model, saturday).isPeak).assertEqual(false)
      expect(resolveModelBillingPrices(model, saturday).inputPricePerMillion).assertEqual(4)
      expect(resolveModelBillingPrices(model, monday).isPeak).assertEqual(true)
      expect(resolveModelBillingPrices(model, monday).inputPricePerMillion).assertEqual(10)
    })

    it('detects_overlapping_peak_periods_including_cross_midnight_ranges', 0, () => {
      const morning = new BillingTimePeriod(8 * 60, 10 * 60)
      const overlapping = new BillingTimePeriod(9 * 60, 11 * 60)
      const touching = new BillingTimePeriod(10 * 60, 12 * 60)
      const overnight = new BillingTimePeriod(22 * 60, 7 * 60)
      const lateNight = new BillingTimePeriod(23 * 60, 23 * 60 + 30)
      const empty = new BillingTimePeriod(8 * 60, 8 * 60)

      expect(doBillingPeakPeriodsOverlap(morning, overlapping)).assertEqual(true)
      expect(doBillingPeakPeriodsOverlap(morning, touching)).assertEqual(false)
      expect(doBillingPeakPeriodsOverlap(overnight, lateNight)).assertEqual(true)
      expect(doBillingPeakPeriodsOverlap(morning, overnight)).assertEqual(false)
      expect(doBillingPeakPeriodsOverlap(morning, empty)).assertEqual(false)
      expect(hasOverlappingBillingPeakPeriods([morning, touching, overnight])).assertEqual(false)
      expect(hasOverlappingBillingPeakPeriods([morning, overlapping, overnight])).assertEqual(true)
    })

    it('round_trips_time_of_use_billing_configuration', 0, () => {
      const model = new ModelInfo('billing-model', 'Billing model')
      model.billingTimeOfUseEnabled = true
      model.billingCacheHitEnabled = true
      model.cacheReadPricePerMillion = 0.8
      model.billingRestDayOffPeakEnabled = true
      model.billingPeakPeriods = [
        new BillingTimePeriod(7 * 60, 9 * 60),
        new BillingTimePeriod(12 * 60, 14 * 60),
        new BillingTimePeriod(21 * 60 + 30, 7 * 60 + 15)
      ]
      model.billingPeakInputPricePerMillion = 12.5
      model.billingPeakOutputPricePerMillion = 25
      model.billingPeakCacheReadPricePerMillion = 1.25
      model.billingOffPeakInputPricePerMillion = 3.25
      model.billingOffPeakOutputPricePerMillion = 6.5
      model.billingOffPeakCacheReadPricePerMillion = 0.325

      const restored = ModelInfo.fromExtendedJson(model.toExtendedJson())
      expect(restored.billingTimeOfUseEnabled).assertEqual(true)
      expect(restored.billingCacheHitEnabled).assertEqual(true)
      expect(restored.cacheReadPricePerMillion).assertEqual(0.8)
      expect(restored.billingRestDayOffPeakEnabled).assertEqual(true)
      expect(restored.billingPeakPeriods.length).assertEqual(3)
      expect(restored.billingPeakPeriods[0].startMinutes).assertEqual(7 * 60)
      expect(restored.billingPeakPeriods[1].endMinutes).assertEqual(14 * 60)
      expect(restored.billingPeakPeriods[2].startMinutes).assertEqual(21 * 60 + 30)
      expect(restored.billingPeakPeriods[2].endMinutes).assertEqual(7 * 60 + 15)
      expect(restored.billingPeakInputPricePerMillion).assertEqual(12.5)
      expect(restored.billingPeakOutputPricePerMillion).assertEqual(25)
      expect(restored.billingPeakCacheReadPricePerMillion).assertEqual(1.25)
      expect(restored.billingOffPeakInputPricePerMillion).assertEqual(3.25)
      expect(restored.billingOffPeakOutputPricePerMillion).assertEqual(6.5)
      expect(restored.billingOffPeakCacheReadPricePerMillion).assertEqual(0.325)
    })

    it('automatic_compaction_cut_steps_past_tiny_early_turn_to_create_headroom_and_shrink_progress_bar', 0, () => {
      const u1 = new ChatMessage('u1', MessageRole.USER, '你好')
      const a1 = new ChatMessage('a1', MessageRole.ASSISTANT, '你好！请问有什么可以帮您？')
      a1.parentId = u1.id
      const u2 = new ChatMessage('u2', MessageRole.USER, '分析第一份架构日志：' + '模块A调用链耗时数据 '.repeat(260))
      u2.parentId = a1.id
      const a2 = new ChatMessage('a2', MessageRole.ASSISTANT, '第一份日志结论：' + '瓶颈在序列化与索引扫描 '.repeat(260))
      a2.parentId = u2.id
      const u3 = new ChatMessage('u3', MessageRole.USER, '分析第二份压测日志：' + '连接池排队与GC停顿明细 '.repeat(260))
      u3.parentId = a2.id
      const a3 = new ChatMessage('a3', MessageRole.ASSISTANT, '第二份日志结论：' + '连接池上限偏低且批处理过大 '.repeat(260))
      a3.parentId = u3.id
      const u4 = new ChatMessage('u4', MessageRole.USER, '请结合前两份分析给出最终改造清单')
      u4.parentId = a3.id
      const ai4 = new ChatMessage('a4', MessageRole.ASSISTANT, '')
      ai4.parentId = u4.id

      const source: ChatMessage[] = [u1, a1, u2, a2, u3, a3, u4]
      const session = new ChatSession('s-auto', 'Auto compact test', 'gpt-4o', 'openai')
      session.messages = source.slice()

      const toReq = (msg: ChatMessage): RequestMessage => {
        const req = new RequestMessage(msg.role, msg.content)
        if (msg.role === MessageRole.USER) {
          req.conversationUserId = msg.id
        }
        return req
      }
      const requestMessages: RequestMessage[] = [
        new RequestMessage('system', '你是系统架构助手。'),
        toReq(u1), toReq(a1), toReq(u2), toReq(a2), toReq(u3), toReq(a3), toReq(u4)
      ]

      const api = AIApiService.createIsolated()
      const config: AIApiConfig = {
        providerId: 'openai',
        providerType: ProviderType.OPENAI,
        apiStyle: ApiStyle.OPENAI,
        apiKey: '',
        baseUrl: 'https://api.openai.com/v1'
      }
      const rawBefore = api.estimateRequestInputBreakdown(config, requestMessages, 'gpt-4o').total
      // Set window so current request sits right around ~81% of input budget (just over 80% threshold).
      const targetInputBudget = Math.floor(rawBefore / 0.81)
      const windowTokens = targetInputBudget + 500
      const estimate = (input: RequestMessage[]) => {
        const total = api.estimateRequestInputBreakdown(config, input, 'gpt-4o').total
        const compacted = input.some((m: RequestMessage): boolean =>
          m.role === 'system' && m.content.startsWith('[对话历史压缩摘要]'))
        return buildContextUsageFromRequestTokens(total, windowTokens, 500, 80, compacted)
      }

      const beforeUsage = estimate(requestMessages)
      expect(beforeUsage.overThreshold).assertTrue()

      const cut = selectAutomaticCompactionCut(
        session,
        source,
        requestMessages,
        ai4,
        estimate,
        beforeUsage.usedTokens,
        PromptLanguage.ZH_CN
      )
      expect(cut !== null).assertTrue()
      if (cut === null) return
      // Must NOT stop at a1 (which only removes tiny "你好" turn and leaves usage ~80.5%);
      // must step deeper to a2 (or a3) so post-compaction usage drops well below 80%.
      expect(cut.anchorMessageId !== 'a1').assertTrue()

      const summary = '用户此前提供了第一份架构日志与第二份压测日志，已确认瓶颈位于序列化、索引扫描、连接池上限偏低及批处理过大。'
      const rebuilt = cut.withSummary(summary, PromptLanguage.ZH_CN)
      const afterUsage = estimate(rebuilt)
      expect(afterUsage.compacted).assertTrue()
      expect(afterUsage.overThreshold).assertFalse()
      expect(afterUsage.percent < 65).assertTrue()

      // Simulate persisting compaction to session and verifying idle progress-bar projection on next turn.
      session.contextSummary = summary
      session.contextSummaryAnchorId = cut.anchorMessageId
      session.contextSummaryThroughToolCallId = cut.throughToolCallId
      ai4.content = '改造清单：1. 调整连接池上限；2. 拆分批处理；3. 补充复合索引。'
      const completedMessages = source.concat([ai4])
      const effectiveNextTurn = ContextCompactionService.getEffectiveMessages(session, completedMessages)
      expect(effectiveNextTurn.length < completedMessages.length).assertTrue()
      const nextRequest: RequestMessage[] = [
        new RequestMessage('system', '你是系统架构助手。'),
        new RequestMessage('system', ContextCompactionService.buildSummaryRequestPrompt(session.contextSummary, PromptLanguage.ZH_CN))
      ]
      for (let i = 0; i < effectiveNextTurn.length; i++) {
        nextRequest.push(toReq(effectiveNextTurn[i]))
      }
      const nextIdleUsage = estimate(nextRequest)
      expect(nextIdleUsage.compacted).assertTrue()
      expect(nextIdleUsage.overThreshold).assertFalse()
    })

    it('automatic_compaction_cut_prefers_older_turns_over_slicing_active_tool_calls_and_scales_reported_tokens', 0, () => {
      const u1 = new ChatMessage('u1', MessageRole.USER, '历史问题一 '.repeat(300))
      const a1 = new ChatMessage('a1', MessageRole.ASSISTANT, '历史回答一 '.repeat(300))
      a1.parentId = u1.id
      const u2 = new ChatMessage('u2', MessageRole.USER, '当前问题：查询今日日程')
      u2.parentId = a1.id
      const a2 = new ChatMessage('a2', MessageRole.ASSISTANT, '')
      a2.parentId = u2.id
      const call1 = new ToolCall('call_1', 'read_schedule', '{"date":"2026-12-17"}')
      a2.toolCalls = [call1]
      a2.toolResults = [new ToolResult('call_1', '{"events":["14:00 评审"]}')]

      const source: ChatMessage[] = [u1, a1, u2]
      const session = new ChatSession('s-tool-order', 'Tool priority test', 'gpt-4o', 'openai')

      const reqU1 = new RequestMessage('user', u1.content)
      reqU1.conversationUserId = u1.id
      const reqA1 = new RequestMessage('assistant', a1.content)
      const reqU2 = new RequestMessage('user', u2.content)
      reqU2.conversationUserId = u2.id
      const reqToolCall = RequestMessage.createAssistantWithToolCalls('', [call1])
      const reqToolRes = RequestMessage.createToolResultMessage('call_1', '{"events":["14:00 评审"]}')
      const requestMessages: RequestMessage[] = [
        new RequestMessage('system', 'system'),
        reqU1, reqA1, reqU2, reqToolCall, reqToolRes
      ]

      const api = AIApiService.createIsolated()
      const config: AIApiConfig = {
        providerId: 'openai',
        providerType: ProviderType.OPENAI,
        apiStyle: ApiStyle.OPENAI,
        apiKey: '',
        baseUrl: 'https://api.openai.com/v1'
      }
      const localBefore = api.estimateRequestInputBreakdown(config, requestMessages, 'gpt-4o').total
      // Local estimate is only ~65% of budget, but provider reported 85% (tokenScale = 85 / 65).
      const inputBudget = Math.floor(localBefore / 0.65)
      const estimate = (input: RequestMessage[]) => {
        const total = api.estimateRequestInputBreakdown(config, input, 'gpt-4o').total
        return buildContextUsageFromRequestTokens(total, inputBudget + 200, 200, 80, false)
      }

      const cut = selectAutomaticCompactionCut(
        session,
        source,
        requestMessages,
        a2,
        estimate,
        localBefore,
        PromptLanguage.ZH_CN,
        [],
        0.85 / 0.65
      )
      expect(cut !== null).assertTrue()
      if (cut === null) return
      // Should compact older finished turn (anchor = a1, throughToolCallId = '') rather than slicing call_1!
      expect(cut.anchorMessageId).assertEqual('a1')
      expect(cut.throughToolCallId).assertEqual('')
    })

    it('normalize_and_frame_summary_messages_prevent_empty_or_assistant_first_400_errors', 0, () => {
      const unloadedImage = new MessageAttachment('att-old-img', AttachmentType.IMAGE, 'diagram.png', '/tmp/d.png', 'image/png')
      unloadedImage.base64Data = ''
      const emptyReasoningOnlyAssistant = new RequestMessage('assistant', '')
      emptyReasoningOnlyAssistant.reasoningContent = 'internal thought only'

      const raw: RequestMessage[] = [
        emptyReasoningOnlyAssistant,
        new RequestMessage('assistant', '上一段残余回答A'),
        new RequestMessage('assistant', '上一段残余回答B'),
        new RequestMessage('user', '', [unloadedImage]),
        new RequestMessage('user', '补充说明')
      ]
      const normalized = normalizeCompactionSummaryMessages(raw, PromptLanguage.ZH_CN)
      // Consecutive assistants merged into 1; unloaded-attachment user + follow-up user merged into 1.
      expect(normalized.length).assertEqual(2)
      expect(normalized[0].role).assertEqual('assistant')
      expect(normalized[0].content.includes('上一段残余回答A')).assertTrue()
      expect(normalized[0].content.includes('上一段残余回答B')).assertTrue()
      expect(normalized[1].role).assertEqual('user')
      expect(normalized[1].content.includes('diagram.png')).assertTrue()
      expect(normalized[1].content.includes('att-old-img')).assertTrue()
      expect(normalized[1].attachments.length).assertEqual(0)

      // Framing must prepend a user message when batch begins with assistant.
      const framed = frameSummaryBatchForProvider(normalized, PromptLanguage.ZH_CN)
      expect(framed.length).assertEqual(3)
      expect(framed[0].role).assertEqual('user')
      expect(framed[1].role).assertEqual('assistant')
      expect(framed[2].role).assertEqual('user')

      // Single-user transcript packaging eliminates all assistant/tool wire messages while keeping loaded attachments.
      const loadedChart = new MessageAttachment('att-chart', AttachmentType.IMAGE, 'chart.png', '/tmp/c.png', 'image/png')
      loadedChart.base64Data = 'iVBORw0KGgo='
      const withAssistantImage: RequestMessage[] = normalized.concat([
        new RequestMessage('assistant', '生成了对比图', [loadedChart])
      ])
      const transcriptUser = buildSummaryTranscriptUserMessage(
        withAssistantImage,
        '请现在输出上述对话的压缩摘要。',
        PromptLanguage.ZH_CN
      )
      expect(transcriptUser.role).assertEqual('user')
      expect(transcriptUser.content.includes('<conversation_history>')).assertTrue()
      expect(transcriptUser.content.includes('[助手]')).assertTrue()
      expect(transcriptUser.content.includes('生成了对比图')).assertTrue()
      expect(transcriptUser.content.includes('请现在输出上述对话的压缩摘要。')).assertTrue()
      expect(transcriptUser.attachments.length).assertEqual(1)
      expect(transcriptUser.attachments[0].id).assertEqual('att-chart')
    })

    it('compaction_summary_reasoning_and_budget_preserve_hybrid_disable_and_thinking_headroom', 0, () => {
      const dashscopeInfo: CompatibilityProviderInfo = {
        providerId: 'dashscope',
        baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
        apiStyle: ApiStyle.OPENAI
      }
      expect(resolveCompactionSummaryReasoningLevel(dashscopeInfo, 'qwen3-max', true)).assertEqual(ReasoningLevel.OFF)

      const mimoTokenPlanInfo: CompatibilityProviderInfo = {
        providerId: 'mimo_token_plan',
        baseUrl: 'https://token-plan-cn.xiaomimimo.com/v1',
        apiStyle: ApiStyle.OPENAI
      }
      expect(resolveCompactionSummaryReasoningLevel(mimoTokenPlanInfo, 'mimo-v2.6-pro', true)).assertEqual(ReasoningLevel.AUTO)
      expect(resolveCompactionSummaryOutputBudget(32768, 256000, ReasoningLevel.AUTO)).assertEqual(32768)

      const kimiInfo: CompatibilityProviderInfo = {
        providerId: 'moonshot',
        baseUrl: 'https://api.moonshot.cn/v1',
        apiStyle: ApiStyle.OPENAI
      }
      expect(resolveCompactionSummaryReasoningLevel(kimiInfo, 'kimi-k2.5', true)).assertEqual(ReasoningLevel.OFF)
      // Always-thinking Kimi K3 model does not include OFF, picks lowest valid level.
      const k3Level = resolveCompactionSummaryReasoningLevel(kimiInfo, 'kimi-k3-preview', true)
      expect(k3Level !== ReasoningLevel.OFF).assertTrue()

      // Even when caller passes a small preferredBudget (e.g. 120 tokens), summary output budget is never starved.
      expect(resolveCompactionSummaryOutputBudget(8192, 128000, ReasoningLevel.OFF, 120)).assertEqual(1536)
      expect(resolveCompactionSummaryOutputBudget(8192, 128000, ReasoningLevel.AUTO, 120)).assertEqual(4096)
    })

    it('manual_and_tool_compaction_step_past_tiny_greeting_turn_instead_of_skipping', 0, () => {
      const messages: ChatMessage[] = [
        new ChatMessage('u0', MessageRole.USER, 'hi'),
        new ChatMessage('a0', MessageRole.ASSISTANT, 'hello'),
        new ChatMessage('u1', MessageRole.USER, '日志A '.repeat(600)),
        new ChatMessage('a1', MessageRole.ASSISTANT, '分析A '.repeat(600)),
        new ChatMessage('u2', MessageRole.USER, '日志B '.repeat(600)),
        new ChatMessage('a2', MessageRole.ASSISTANT, '分析B '.repeat(600))
      ]
      const summary = '这是一个较详细的阶段性压缩摘要，完整保留了第一份日志与分析的关键指标、根因定位与待办事项。'.repeat(2)
      const result = ContextCompactionService.getInstance().buildManualCompaction(
        'session-step-down',
        messages,
        summary,
        4000
      )
      // At keepRecentTurns=2, anchor a0 ("hi"/"hello") would be smaller than summary; service steps down to a1!
      expect(result.status).assertEqual(ContextCompactionStatus.APPLIED)
      expect(result.anchorMessageId).assertEqual('a1')
      expect(result.keptRecentTurns).assertEqual(1)
      expect(result.afterTokens < result.beforeTokens).assertTrue()
    })
  })
}
