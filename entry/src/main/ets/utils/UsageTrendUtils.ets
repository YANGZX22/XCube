import { canonicalSkillId } from '../config/BuiltinSkillIds'
import { normalizeAliasedToolId } from './ToolIdAliases'
import { getUsageActivityDayKey } from './UsageActivityUtils'

export interface UsageTrendSeries {
  key: string
  label: string
  total: number
  values: number[]
}

export interface UsageTrend {
  dates: string[]
  series: UsageTrendSeries[]
  monthly: boolean
  total: number
  peak: number
}

interface TrendCounts {
  key: string
  label: string
  total: number
  counts: Map<string, number>
}

// Keep counts sparse while reading history. Only the displayed lines need a value for every date.
export class UsageTrendCounter {
  private groups: Map<string, TrendCounts> = new Map<string, TrendCounts>()
  private firstMs: number = Infinity
  private startMs: number
  private endMs: number
  private monthly: boolean

  constructor(startMs: number, endMs: number) {
    this.startMs = startMs
    this.endMs = endMs
    this.monthly = startMs === 0
  }

  private dateKey(timestamp: number): string {
    const day = getUsageActivityDayKey(timestamp)
    return this.monthly ? day.slice(0, 7) : day
  }

  add(timestamp: number, key: string, label: string): void {
    if (!Number.isFinite(timestamp) || timestamp < this.startMs || timestamp >= this.endMs) return
    let group = this.groups.get(key)
    if (!group) {
      group = { key, label, total: 0, counts: new Map<string, number>() }
      this.groups.set(key, group)
    }
    const date = this.dateKey(timestamp)
    group.counts.set(date, (group.counts.get(date) ?? 0) + 1)
    group.total++
    this.firstMs = Math.min(this.firstMs, timestamp)
  }

  build(): UsageTrend {
    const trend: UsageTrend = { dates: [], series: [], monthly: this.monthly, total: 0, peak: 0 }
    if (this.groups.size === 0) return trend
    const date = new Date(this.monthly ? this.firstMs : this.startMs)
    date.setHours(0, 0, 0, 0)
    if (this.monthly) date.setDate(1)
    while (date.getTime() < this.endMs) {
      trend.dates.push(this.dateKey(date.getTime()))
      if (this.monthly) date.setMonth(date.getMonth() + 1)
      else date.setDate(date.getDate() + 1)
    }
    const groups = Array.from(this.groups.values())
    groups.sort((a: TrendCounts, b: TrendCounts): number => b.total - a.total || a.key.localeCompare(b.key))
    // With more than four groups, keep the three leaders and sum the rest date by date.
    const shown = groups.length > 4 ? 3 : groups.length
    for (const group of groups.slice(0, shown)) {
      trend.series.push({ key: group.key, label: group.label, total: group.total,
        values: trend.dates.map((day: string): number => group.counts.get(day) ?? 0) })
    }
    if (groups.length > shown) {
      const rest: UsageTrendSeries = { key: 'other', label: '', total: 0, values: trend.dates.map((): number => 0) }
      const indexes = new Map<string, number>()
      trend.dates.forEach((day: string, index: number): void => { indexes.set(day, index) })
      for (const group of groups.slice(shown)) {
        rest.total += group.total
        group.counts.forEach((count: number, day: string): void => {
          const index = indexes.get(day)
          if (index !== undefined) rest.values[index] += count
        })
      }
      trend.series.push(rest)
    }
    for (const series of trend.series) {
      trend.total += series.total
      for (const count of series.values) trend.peak = Math.max(trend.peak, count)
    }
    return trend
  }
}

export interface ReplyTrendRecord {
  role: string
  timestamp: number
  modelName: string
  modelId: string
  assistantId: string
  assistantName: string
}

export interface ReplyTrends {
  byModel: UsageTrend
  byAssistant: UsageTrend
}

export function buildReplyTrends(rows: ReplyTrendRecord[], startMs: number, endMs: number): ReplyTrends {
  const models = new UsageTrendCounter(startMs, endMs)
  const assistants = new UsageTrendCounter(startMs, endMs)
  for (const row of rows) {
    if (row.role !== 'assistant') continue
    const name = row.modelName.trim()
    const model = !name || name === 'Unknown Model' || name === '未知模型' ? row.modelId.trim() : name
    models.add(row.timestamp, 'model:' + model, model)
    assistants.add(row.timestamp, 'assistant:' + row.assistantId, row.assistantName.trim())
  }
  return { byModel: models.build(), byAssistant: assistants.build() }
}

interface SkillArguments {
  skill_id?: string
  skillId?: string
  id?: string
  name?: string
  path?: string
}

function getCalledSkill(args: string): string {
  if (!args) return ''
  try {
    const value = JSON.parse(args) as SkillArguments
    const id = value.skill_id ?? value.skillId ?? value.id ?? value.name ?? ''
    const target = id.trim() || (value.path ?? '').trim().replace(/^\.\//, '').split('/')[0]
    return canonicalSkillId(target.toLowerCase())
  } catch (_) {
    return ''
  }
}

export function countToolUsage(counter: UsageTrendCounter, timestamp: number, name: string, displayName: string,
  sourceType: string, sourceLabel: string, skillArguments: string): void {
  if (sourceType === 'mcp' || name.startsWith('mcp__')) {
    const title = displayName || name
    counter.add(timestamp, 'mcp:' + (name || sourceLabel + '/' + title), sourceLabel ? sourceLabel + ' · ' + title : title)
    return
  }
  const toolId = normalizeAliasedToolId(name)
  const skill = toolId === 'use_skill' ? getCalledSkill(skillArguments) : ''
  if (skill) counter.add(timestamp, 'skill:' + skill, skill)
  else counter.add(timestamp, 'tool:' + toolId, displayName || name)
}
