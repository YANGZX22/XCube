// Ditto 设计令牌：与引导页 / 设计包保持一致（夜空梅紫、日出橙金、暮色渐变字标、线性图标与统一衬线/非衬线字族）。
import { SegmentButtonV2ItemOptions, SegmentButtonV2Items, TextModifier } from '@kit.ArkUI'
import { text } from '@kit.ArkGraphics2D'
import { DittoCapability, DittoCardKind, DittoRoutineKind, DittoTriggerKind, isCountdownTrigger } from '../../models/DittoModels'
import { ensureSharedSourceHanSerifSC } from '../../utils/ChatSerifFontUtils'
import { stripCustomCalloutMarkers } from '../../utils/ChatSessionDisplayHelper'

const DITTO_SERIF_LATIN_ALIAS: string = 'XCubeDittoSerifLatin'
const DITTO_SERIF_SC_ALIAS: string = 'XCubeSourceHanSerifSC'
const DITTO_SANS_LATIN_ALIAS: string = 'XCubeDittoSansLatin'
const DITTO_SANS_SC_ALIAS: string = 'XCubeDittoSansSC'

export const DITTO_HEADING_FONT: string = `${DITTO_SERIF_LATIN_ALIAS},${DITTO_SERIF_SC_ALIAS}`
export const DITTO_BODY_FONT: string = `${DITTO_SANS_LATIN_ALIAS},${DITTO_SANS_SC_ALIAS}`
export const DITTO_SHEET_TITLE_FONT: Font = { size: 18, weight: FontWeight.Bold, family: DITTO_HEADING_FONT }

let dittoFontsRegistered: boolean = false

export function ensureDittoFonts(): void {
  if (dittoFontsRegistered) {
    return
  }
  try {
    ensureSharedSourceHanSerifSC()
    const fontCollection = text.FontCollection.getGlobalInstance()
    fontCollection.loadFontSync(DITTO_SERIF_LATIN_ALIAS, $rawfile('fonts/Libertinus/LibertinusSerif-Regular.ttf'))
    fontCollection.loadFontSync(DITTO_SERIF_LATIN_ALIAS, $rawfile('fonts/Libertinus/LibertinusSerif-SemiBold.ttf'))
    fontCollection.loadFontSync(DITTO_SERIF_LATIN_ALIAS, $rawfile('fonts/Libertinus/LibertinusSerif-Bold.ttf'))
    fontCollection.loadFontSync(DITTO_SANS_LATIN_ALIAS, $rawfile('fonts/Sora/Sora-Variable.ttf'))
    fontCollection.loadFontSync(DITTO_SANS_SC_ALIAS, $rawfile('fonts/GlowSansSC/GlowSansSC-Normal-Medium.otf'))
    fontCollection.loadFontSync(DITTO_SANS_SC_ALIAS, $rawfile('fonts/GlowSansSC/GlowSansSC-Normal-Bold.otf'))
    dittoFontsRegistered = true
  } catch (_error) {
  }
}

export function createDittoSegmentItems(labels: string[]): SegmentButtonV2Items {
  ensureDittoFonts()
  const items: SegmentButtonV2ItemOptions[] = labels.map((label: string): SegmentButtonV2ItemOptions => {
    const modifier = new TextModifier()
    modifier.fontFamily(DITTO_BODY_FONT)
    return { text: label, textModifier: modifier }
  })
  return new SegmentButtonV2Items(items)
}

export const DITTO_PLUM: string = '#1E1433'
export const DITTO_DAWN: string = '#FFF4EA'
export const DITTO_PINK: string = '#FF4F9A'
export const DITTO_PINK_PRESSED: string = '#FF6AAB'
export const DITTO_PINK_INK: string = '#22081A'
export const DITTO_SUN_TOP: string = '#FFD27A'
export const DITTO_SUN_BOTTOM: string = '#FF7A30'

// 暮色渐变：#7C5CFF → #C24BE8 → #FF4F9A → #FF7A30 → #FFB23E
export const DITTO_DUSK_STOPS: Array<[ResourceColor, number]> = [
  ['#7C5CFF', 0], ['#C24BE8', 0.25], ['#FF4F9A', 0.5], ['#FF7A30', 0.75], ['#FFB23E', 1]
]

export enum DittoGlyph {
  DRAFTS = 'drafts',
  ALLOW = 'allow',
  RECORD = 'record',
  DESK = 'desk',
  ROUTINE = 'routine',
  WAKE = 'wake',
  MEMORY = 'memory',
  WATCH = 'watch',
  TIMER = 'timer',
  BELL = 'bell',
  SCHEDULE = 'schedule',
  SPARK = 'spark',
  SHIELD = 'shield',
  LENGTH = 'length',
  BUDGET = 'budget',
  HANDLED = 'handled',
  SETTINGS = 'settings',
  EVENT = 'event',
  NEWS = 'news'
}

export function getDittoGlyphResource(glyph: string): Resource {
  switch (glyph) {
    case DittoGlyph.DRAFTS:
      return $r('app.media.ditto_ob_drafts')
    case DittoGlyph.ALLOW:
      return $r('app.media.ditto_ob_allow')
    case DittoGlyph.RECORD:
      return $r('app.media.ditto_ob_record')
    case DittoGlyph.ROUTINE:
      return $r('app.media.ditto_ob_routine')
    case DittoGlyph.WAKE:
      return $r('app.media.ditto_ob_wake')
    case DittoGlyph.MEMORY:
      return $r('app.media.ditto_ob_memory')
    case DittoGlyph.WATCH:
      return $r('app.media.ditto_ic_watch')
    case DittoGlyph.TIMER:
      return $r('app.media.ditto_ic_timer')
    case DittoGlyph.BELL:
      return $r('app.media.ditto_ic_bell')
    case DittoGlyph.SCHEDULE:
      return $r('app.media.ditto_ic_schedule')
    case DittoGlyph.SPARK:
      return $r('app.media.ditto_ic_spark')
    case DittoGlyph.SHIELD:
      return $r('app.media.ditto_ic_shield')
    case DittoGlyph.LENGTH:
      return $r('app.media.ditto_ic_length')
    case DittoGlyph.BUDGET:
      return $r('app.media.ditto_ic_budget')
    case DittoGlyph.HANDLED:
      return $r('app.media.ditto_ic_handled')
    case DittoGlyph.SETTINGS:
      return $r('app.media.ditto_ic_settings')
    case DittoGlyph.EVENT:
      return $r('app.media.ditto_ic_event')
    case DittoGlyph.NEWS:
      return $r('app.media.ditto_ic_news')
    default:
      return $r('app.media.ditto_ob_desk')
  }
}

// 图标色板：hue 用于夜间，ink 用于浅色背景；图块底色 = 色相 20% 透明度。
export function getDittoGlyphHue(glyph: string, dark: boolean): string {
  switch (glyph) {
    case DittoGlyph.WATCH:
      return dark ? '#5EEAD4' : '#0D9488'
    case DittoGlyph.HANDLED:
      return dark ? '#6EE7B7' : '#0F8A7A'
    case DittoGlyph.TIMER:
      return dark ? '#F472B6' : '#DB2777'
    case DittoGlyph.BUDGET:
      return dark ? '#FB7185' : '#E11D48'
    case DittoGlyph.BELL:
      return dark ? '#FCD34D' : '#D97706'
    case DittoGlyph.EVENT:
      return dark ? '#FDBA74' : '#EA580C'
    case DittoGlyph.SCHEDULE:
      return dark ? '#C4B5FD' : '#7C3AED'
    case DittoGlyph.SHIELD:
      return dark ? '#93C5FD' : '#2563EB'
    case DittoGlyph.NEWS:
      return dark ? '#A5B4FC' : '#4F46E5'
    case DittoGlyph.ALLOW:
    case DittoGlyph.ROUTINE:
    case DittoGlyph.SPARK:
      return dark ? '#E58BFF' : '#9B34BE'
    case DittoGlyph.RECORD:
    case DittoGlyph.MEMORY:
    case DittoGlyph.LENGTH:
      return dark ? '#FF85B8' : '#C41D63'
    case DittoGlyph.WAKE:
    case DittoGlyph.SETTINGS:
      return dark ? '#FFA25E' : '#BD5410'
    default:
      return dark ? '#A995FF' : '#6345EC'
  }
}

export function getDittoGlyphTile(glyph: string, dark: boolean): string {
  switch (glyph) {
    case DittoGlyph.WATCH:
      return dark ? '#2E5EEAD4' : '#1A0D9488'
    case DittoGlyph.HANDLED:
      return dark ? '#2E6EE7B7' : '#1A0F8A7A'
    case DittoGlyph.TIMER:
      return dark ? '#30F472B6' : '#1ADB2777'
    case DittoGlyph.BUDGET:
      return dark ? '#30FB7185' : '#1AE11D48'
    case DittoGlyph.BELL:
      return dark ? '#2EFCD34D' : '#1AD97706'
    case DittoGlyph.EVENT:
      return dark ? '#2EFDBA74' : '#1AEA580C'
    case DittoGlyph.SCHEDULE:
      return dark ? '#30C4B5FD' : '#1A7C3AED'
    case DittoGlyph.SHIELD:
      return dark ? '#2E93C5FD' : '#1A2563EB'
    case DittoGlyph.NEWS:
      return dark ? '#30A5B4FC' : '#1A4F46E5'
    case DittoGlyph.ALLOW:
    case DittoGlyph.ROUTINE:
    case DittoGlyph.SPARK:
      return dark ? '#33E58BFF' : '#1F9B34BE'
    case DittoGlyph.RECORD:
    case DittoGlyph.MEMORY:
    case DittoGlyph.LENGTH:
      return dark ? '#33FF85B8' : '#1FC41D63'
    case DittoGlyph.WAKE:
    case DittoGlyph.SETTINGS:
      return dark ? '#33FFA25E' : '#1FBD5410'
    default:
      return dark ? '#33A995FF' : '#1F6345EC'
  }
}

export function getDittoCardGlyph(kind: string): string {
  switch (kind) {
    case DittoCardKind.FOLLOW_UP:
      return DittoGlyph.WATCH
    case DittoCardKind.DRAFT:
      return DittoGlyph.DRAFTS
    case DittoCardKind.DIGEST:
      return DittoGlyph.MEMORY
    case DittoCardKind.REMINDER:
      return DittoGlyph.BELL
    default:
      return DittoGlyph.NEWS
  }
}

export function getDittoTriggerGlyph(trigger: string): string {
  switch (trigger) {
    case DittoTriggerKind.WATCH:
      return DittoGlyph.WATCH
    case DittoTriggerKind.COUNTDOWN:
      return DittoGlyph.TIMER
    case DittoTriggerKind.ON_OPEN:
    case DittoTriggerKind.ON_KNOWLEDGE:
      return DittoGlyph.EVENT
    default:
      return DittoGlyph.SCHEDULE
  }
}

export function getDittoRoutineGlyph(kind: string, trigger: string): string {
  if (isCountdownTrigger(trigger)) {
    return DittoGlyph.TIMER
  }
  if (kind === DittoRoutineKind.SIMPLE_REMINDER) {
    return DittoGlyph.BELL
  }
  return getDittoTriggerGlyph(trigger)
}

export function getDittoCardKindLabel(kind: string, zh: boolean): string {
  switch (kind) {
    case DittoCardKind.FOLLOW_UP:
      return zh ? '待跟进' : 'Follow-up'
    case DittoCardKind.DRAFT:
      return zh ? '回复草稿' : 'Draft'
    case DittoCardKind.DIGEST:
      return zh ? '文档提炼' : 'Digest'
    case DittoCardKind.REMINDER:
      return zh ? '提醒' : 'Reminder'
    default:
      return zh ? '简报' : 'Briefing'
  }
}

export function getDittoCapabilitySymbol(capability: string): Resource {
  switch (capability) {
    case DittoCapability.EMAIL:
      return $r('sys.symbol.envelope')
    case DittoCapability.CALENDAR:
      return $r('sys.symbol.calendar')
    case DittoCapability.KNOWLEDGE:
      return $r('sys.symbol.doc_text')
    case DittoCapability.CONVERSATIONS:
      return $r('sys.symbol.message')
    default:
      return $r('sys.symbol.magnifyingglass')
  }
}

// 授权分级色：绿色 = 公开信息，琥珀 = 指定的本地内容
export function getDittoLevelColor(level: number): string {
  return level <= 0 ? '#2BB673' : '#F2A93B'
}

export function formatDittoRelativeTime(timestamp: number, zh: boolean): string {
  if (timestamp <= 0) {
    return zh ? '尚未运行' : 'Not yet'
  }
  const diff = Date.now() - timestamp
  const minute = 60 * 1000
  if (diff < minute) {
    return zh ? '刚刚' : 'Just now'
  }
  if (diff < 60 * minute) {
    const value = Math.floor(diff / minute)
    return zh ? `${value} 分钟前` : `${value}m ago`
  }
  if (diff < 24 * 60 * minute) {
    const value = Math.floor(diff / (60 * minute))
    return zh ? `${value} 小时前` : `${value}h ago`
  }
  const value = Math.floor(diff / (24 * 60 * minute))
  return zh ? `${value} 天前` : `${value}d ago`
}

export function formatDittoClock(timestamp: number): string {
  const date = new Date(timestamp)
  const h = date.getHours()
  const m = date.getMinutes()
  return `${h < 10 ? '0' + h : h}:${m < 10 ? '0' + m : m}`
}

export function formatDittoTokens(value: number): string {
  if (value >= 1000) {
    return `${(value / 1000).toFixed(value >= 10000 ? 0 : 1)}k`
  }
  return `${Math.round(value)}`
}

// 去除 Markdown 标记符号，用于卡片预览与系统通知摘要。
export function stripDittoMarkdown(raw: string): string {
  if (raw === '') {
    return ''
  }
  return stripCustomCalloutMarkers(raw)
    .replace(/```[a-zA-Z0-9_-]*\s*/g, '')
    .replace(/```/g, '')
    .replace(/<\/?(?:details|summary)(?:\s+[^<>]*)?>/gi, ' ')
    .replace(/!\[([^\]]*)\]\([^)]+\)/g, '$1')
    .replace(/\[([^\]]+)\]\([^)]+\)/g, '$1')
    .replace(/^\s{0,3}#{1,6}\s+/gm, '')
    .replace(/^[ \t]*(?:>[ \t]?)+/gm, '')
    .replace(/^\s*([-*_])\1{2,}\s*$/gm, ' ')
    .replace(/^\s*[-*+]\s+/gm, '')
    .replace(/(\*\*|__|~~)/g, '')
    .replace(/(^|[\s(\[「『（])[*_]([^*_\n]+)[*_](?=[\s.,!?;:)\]}」』）]|$)/g, '$1$2')
    .replace(/`([^`]+)`/g, '$1')
    .replace(/\\([\\`*_{}[\]()#+\-.!])/g, '$1')
    .replace(/\s+/g, ' ')
    .trim()
}

export function getDittoGreeting(zh: boolean): string {
  const hour = new Date().getHours()
  if (hour < 5) {
    return zh ? '夜深了' : 'Still up?'
  }
  if (hour < 11) {
    return zh ? '早上好' : 'Good morning'
  }
  if (hour < 14) {
    return zh ? '中午好' : 'Good afternoon'
  }
  if (hour < 18) {
    return zh ? '下午好' : 'Good afternoon'
  }
  return zh ? '晚上好' : 'Good evening'
}
