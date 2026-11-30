import { describe, expect, it } from '@ohos/hypium'
import { ApiStyle, ModelInfo, ModelParameters, OpenAITransport, ReasoningLevel } from '../main/ets/models/ChatModels'
import { ToolCallStreamState } from '../main/ets/services/AIApiService'
import { catalogReasoningLevels } from '../main/ets/services/ModelCatalogReasoning'
import {
  isKnownReasoningModelId,
  normalizeReasoningOption,
  openAIReasoningEffort,
  ReasoningControlMode,
  resolveReasoningControlMode,
  resolveReasoningLevelOptions,
  supportsOpenAIUsageInStreaming
} from '../main/ets/services/ProviderCompatibilityRegistry'
import {
  extractSseDataPayload,
  joinOpenAIStreamReasoningDetails,
  normalizeOpenAIResponsesStreamEvent,
  normalizeOpenAIStreamText,
  normalizeSseLineEndings,
  splitOpenAIStreamContent,
  stripSseBom
} from '../main/ets/utils/OpenAIStreamCompatibilityUtils'

export default function openAIStreamCompatibilityTest() {
  describe('openAIStreamCompatibilityTest', () => {
    it('normalizes_standard_and_part_array_chat_completion_text', 0, () => {
      expect(normalizeOpenAIStreamText('Hello')).assertEqual('Hello')
      expect(normalizeOpenAIStreamText([
        { type: 'text', text: 'Hello' },
        { type: 'output_text', text: ' there' }
      ])).assertEqual('Hello there')
      expect(normalizeOpenAIStreamText({ type: 'text', text: 'single part' })).assertEqual('single part')
      const split = splitOpenAIStreamContent([
        { type: 'reasoning', text: 'think' },
        { type: 'text', text: 'answer' }
      ])
      expect(split.reasoningContent).assertEqual('think')
      expect(split.content).assertEqual('answer')
      expect(joinOpenAIStreamReasoningDetails([
        { type: 'reasoning.text', text: 'Think' },
        { type: 'reasoning.text', text: ' again' }
      ])).assertEqual('Think again')
    })

    it('normalizes_sse_line_endings_and_utf8_bom', 0, () => {
      expect(normalizeSseLineEndings('data: one\r\ndata: two\rdata: three'))
        .assertEqual('data: one\ndata: two\ndata: three')
      expect(stripSseBom('\uFEFFdata: {"ok":true}')).assertEqual('data: {"ok":true}')
      expect(extractSseDataPayload(
        'data: {"choices":[{"index":0,"delta":{"content":"Hello"},"finish_reason":null}]}'
      )).assertEqual('{"choices":[{"index":0,"delta":{"content":"Hello"},"finish_reason":null}]}')
      expect(extractSseDataPayload('data: [DONE]')).assertEqual('')
    })

    it('keeps_optional_stream_usage_off_for_unknown_compatible_gateways', 0, () => {
      expect(supportsOpenAIUsageInStreaming({
        providerId: 'custom_1',
        baseUrl: 'https://gateway.example.com/v1',
        apiStyle: ApiStyle.OPENAI
      })).assertFalse()
      expect(supportsOpenAIUsageInStreaming({
        providerId: 'deepseek',
        baseUrl: 'https://api.deepseek.com/v1',
        apiStyle: ApiStyle.OPENAI
      })).assertTrue()
    })

    it('recognizes_routed_openai_reasoning_model_ids', 0, () => {
      expect(isKnownReasoningModelId('openai/gpt-5.4-mini')).assertTrue()
      expect(resolveReasoningControlMode({
        providerId: 'custom_1',
        baseUrl: 'https://api.ofox.ai/v1',
        apiStyle: ApiStyle.OPENAI
      }, 'openai/gpt-5.4-mini', false)).assertEqual(ReasoningControlMode.EFFORT)
    })

    it('matches_public_responses_efforts_for_sol_and_normalizes_an_old_off_preference', 0, () => {
      const provider = { providerId: 'openai', baseUrl: 'https://api.openai.com/v1',
        apiStyle: ApiStyle.OPENAI, openaiTransport: OpenAITransport.RESPONSES }
      for (const id of ['gpt-6.2-sol', 'OpenAI/GPT6.2 Sol', 'openai/gpt-6.2-sol-2026-11-01']) {
        const levels = resolveReasoningLevelOptions(provider, id, false)
        expect(levels.join(',')).assertEqual('auto,low,medium,high,xhigh,max')
        expect(normalizeReasoningOption(ReasoningLevel.OFF, levels)).assertEqual(ReasoningLevel.AUTO)
        expect(openAIReasoningEffort(id, ReasoningLevel.OFF, false) === undefined).assertTrue()
        expect(openAIReasoningEffort(id, ReasoningLevel.MAX, false)).assertEqual('max')
      }
      expect(resolveReasoningLevelOptions(provider, 'gpt-4.1', false).length).assertEqual(0)
      expect(resolveReasoningLevelOptions(provider, 'gpt-6-luna', false)[0]).assertEqual(ReasoningLevel.OFF)
    })

    it('honors_advertised_efforts_for_private_aliases_and_preserves_settings_on_reload', 0, () => {
      const provider = { providerId: 'relay', baseUrl: 'https://relay.example/v1', apiStyle: ApiStyle.OPENAI,
        openaiTransport: OpenAITransport.RESPONSES }
      const model = new ModelInfo('private/alias', 'Private alias')
      model.capabilities.supportsReasoning = true
      model.capabilities.reasoningEfforts = ['low', 'extra-deep']
      model.capabilities.customReasoningEfforts = ['none', 'extra-deep']
      model.parameters.enabled = false
      model.parameters.temperature = 0.2
      const restored = ModelInfo.fromExtendedJson(model.toExtendedJson())
      expect(restored.parameters.enabled).assertFalse()
      expect(restored.parameters.temperature).assertEqual(0.2)
      const levels = restored.capabilities.getReasoningEfforts()
      expect(resolveReasoningLevelOptions(provider, model.id, true, '', levels).join(',')).assertEqual('off,auto,extra-deep')
      expect(openAIReasoningEffort(model.id, 'extra-deep', true, levels)).assertEqual('extra-deep')
      restored.capabilities.customReasoningEfforts = []
      expect(restored.capabilities.getReasoningEfforts().join(',')).assertEqual('low,extra-deep')
      expect(ModelParameters.fromJson({ temperature: 0.2, topP: 1, maxTokens: 2048,
        presencePenalty: 0, frequencyPenalty: 0 }).enabled).assertTrue()
    })

    it('distinguishes_default_only_toggle_and_effort_models_on_the_same_provider', 0, () => {
      const provider = { providerId: 'kimi', baseUrl: 'https://api.moonshot.ai/v1', apiStyle: ApiStyle.OPENAI }
      const toggle = catalogReasoningLevels({ supported: true, toggle: true })
      const levels = resolveReasoningLevelOptions(provider, 'kimi-k2.6', true, '', toggle)
      expect(levels.join(',')).assertEqual('off,auto')
      expect(normalizeReasoningOption('auto', levels)).assertEqual('auto')
      expect(normalizeReasoningOption('off', levels)).assertEqual('off')
      const alwaysOn = catalogReasoningLevels({ supported: true })
      expect(resolveReasoningLevelOptions(provider, 'kimi-k2.7-code', true, '', alwaysOn).join(',')).assertEqual('auto')
      const graded = catalogReasoningLevels({ supported: true, effort: ['low', 'high', 'max'] })
      expect(resolveReasoningLevelOptions(provider, 'kimi-k3', true, '', graded).join(',')).assertEqual('auto,low,high,max')
    })

    it('uses_transport_overrides_and_keeps_budget_presets_within_declared_bounds', 0, () => {
      expect(catalogReasoningLevels({ supported: true, effort: ['low', 'high'] },
        { effort: ['default', 'high', 'max'] })?.join(',')).assertEqual('high,max')
      expect(catalogReasoningLevels({ supported: true }, { supported: false }) === undefined).assertTrue()
      expect(catalogReasoningLevels({ supported: true, budget: { min: 2048, max: 12000 } })?.join(','))
        .assertEqual('2048,8192,12000')
      expect(catalogReasoningLevels({ supported: true, toggle: true, effort: ['default'] })?.join(',')).assertEqual('none')
    })

    it('normalizes_responses_text_reasoning_and_tool_argument_events', 0, () => {
      const textEvent = normalizeOpenAIResponsesStreamEvent({
        type: 'response.output_text.delta',
        delta: '你'
      })
      const reasoningEvent = normalizeOpenAIResponsesStreamEvent({
        type: 'response.reasoning_summary_text.delta',
        delta: '先分析'
      })
      expect(textEvent.content).assertEqual('你')
      expect(reasoningEvent.reasoningContent).assertEqual('先分析')

      const state = new ToolCallStreamState(true)
      const added = normalizeOpenAIResponsesStreamEvent({
        type: 'response.output_item.added',
        output_index: 0,
        item: {
          type: 'function_call',
          id: 'fc_1',
          call_id: 'call_1',
          name: 'get_weather',
          arguments: ''
        }
      })
      const delta = normalizeOpenAIResponsesStreamEvent({
        type: 'response.function_call_arguments.delta',
        output_index: 0,
        call_id: 'call_1',
        delta: '{"location":"\u5317\u4eac"}'
      })
      state.appendToolCallDelta(added.toolCallDeltas[0])
      state.appendToolCallDelta(delta.toolCallDeltas[0])

      const calls = state.getAccumulatedToolCalls()
      expect(calls.length).assertEqual(1)
      expect(calls[0].id).assertEqual('call_1')
      expect(calls[0].functionName).assertEqual('get_weather')
      expect(calls[0].arguments).assertEqual('{"location":"\u5317\u4eac"}')
    })
  })
}
