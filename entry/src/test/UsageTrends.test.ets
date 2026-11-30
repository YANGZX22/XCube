import { describe, expect, it } from '@ohos/hypium'
import { buildReplyTrends, countToolUsage, ReplyTrendRecord, UsageTrendCounter } from '../main/ets/utils/UsageTrendUtils'

function reply(timestamp: number, model: string, assistant: string, role: string = 'assistant'): ReplyTrendRecord {
  return { timestamp, role, modelName: model, modelId: '', assistantId: assistant, assistantName: assistant }
}

export default function usageTrendsTest() {
  describe('usageTrendsTest', () => {
    it('counts_the_same_historical_replies_in_both_groupings', 0, () => {
      const start = new Date(2024, 1, 28).getTime()
      const end = new Date(2024, 2, 2).getTime()
      const trends = buildReplyTrends([reply(start - 1, 'A', 'One'), reply(start, 'A', 'One'),
        reply(start, 'B', 'One'), reply(start, '', 'One', 'user'), reply(end - 1, '', 'Two'),
        reply(end, 'Future', 'Two')], start, end)
      expect(trends.byModel.total).assertEqual(3)
      expect(trends.byAssistant.total).assertEqual(3)
      expect(trends.byModel.series.length).assertEqual(3)
      expect(trends.byModel.dates.join(',')).assertEqual('2024-02-28,2024-02-29,2024-03-01')
      expect(trends.byAssistant.series[0].label).assertEqual('One')
      expect(trends.byAssistant.series[0].values.join(',')).assertEqual('2,0,0')
    })

    it('folds_long_tail_into_other_without_losing_calls_or_empty_dates', 0, () => {
      const start = new Date(2025, 11, 30).getTime()
      const last = new Date(2026, 0, 1).getTime()
      const counter = new UsageTrendCounter(start, last + 1)
      for (let i = 0; i < 5; i++) {
        for (let n = 0; n <= i; n++) counter.add(i === 1 ? last : start, 'tool:' + i, String(i))
      }
      const trend = counter.build()
      expect(trend.series.length).assertEqual(4)
      expect(trend.series[0].label).assertEqual('4')
      expect(trend.series[3].key).assertEqual('other')
      expect(trend.series[3].values.join(',')).assertEqual('1,0,2')
      expect(trend.peak).assertEqual(5)
      expect(trend.total).assertEqual(15)
    })

    it('shows_full_history_by_calendar_month_including_months_without_calls', 0, () => {
      const start = new Date(2024, 10, 12).getTime()
      const end = new Date(2026, 0, 1).getTime() + 1
      const counter = new UsageTrendCounter(0, end)
      expect(counter.build().dates.length).assertEqual(0)
      counter.add(start, 'tool:a', 'A')
      counter.add(end - 1, 'tool:a', 'A')
      const trend = counter.build()
      expect(trend.monthly).assertTrue()
      expect(trend.dates.length).assertEqual(15)
      expect(trend.dates[0]).assertEqual('2024-11')
      expect(trend.dates[14]).assertEqual('2026-01')
      expect(trend.series[0].values[1]).assertEqual(0)
      expect(trend.total).assertEqual(2)
    })

    it('recognizes_skill_paths_legacy_ids_malformed_arguments_and_mcp', 0, () => {
      const time = new Date(2026, 10, 30).getTime()
      const counter = new UsageTrendCounter(time, time + 1)
      countToolUsage(counter, time, 'use_skill', '', '', '', '{"path":"./theme-design/guide.md"}')
      countToolUsage(counter, time, 'use_skill', '', '', '', '{"skillId":"xcube-theme-designer"}')
      countToolUsage(counter, time, 'use_skill', '', '', '', '{invalid')
      countToolUsage(counter, time, 'pdf_to_text', '', '', '', '')
      countToolUsage(counter, time, 'pdf_toolkit', '', '', '', '')
      countToolUsage(counter, time, 'mcp__a__find__hash', 'Find', 'mcp', 'Library', '')
      const trend = counter.build()
      expect(trend.total).assertEqual(6)
      expect(trend.series.length).assertEqual(4)
      expect(trend.series.find(item => item.key === 'skill:theme-design')?.total).assertEqual(2)
      expect(trend.series.find(item => item.key === 'tool:pdf_toolkit')?.total).assertEqual(2)
      expect(trend.series.find(item => item.key === 'tool:use_skill')?.total).assertEqual(1)
      expect(trend.series.find(item => item.key.startsWith('mcp:'))?.label).assertEqual('Library · Find')
    })
  })
}
