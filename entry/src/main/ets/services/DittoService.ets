// XCube Ditto 服务：静默追赶调度、任务契约、卡片桌面、执行回执与 Token 预算熔断。
//
// 端侧没有常驻推理进程，Ditto 只在以下时机醒来：
// L1 到点提醒（系统代理提醒，零模型耗电，点开后再生成）
// L2 每次打开 / 回到 XCube 时，低优先级静默追赶到期的关照项
// L3 顺手触发：导入新的知识库文档后
//
// 铁律：只读与草稿（绝不代替用户发送/修改任何外部内容）、按任务最小授权、每次运行都留回执并受预算约束。
import { reminderAgentManager, workScheduler } from '@kit.BackgroundTasksKit'
import { notificationManager } from '@kit.NotificationKit'
import { common, wantAgent, WantAgent } from '@kit.AbilityKit'
import { BusinessError, commonEventManager } from '@kit.BasicServicesKit'
import { fileIo, fileUri } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { AIApiService, AIApiConfig, AIApiResult, applyModelRequestSettings, RequestMessage } from './AIApiService'
import { getDefaultModelService } from './DefaultModelService'
import { getProviderViewModel } from '../viewmodels/ProviderViewModel'
import { getEffectiveApiKey } from '../config/PresetProviders'
import { AttachmentType, MessageAttachment, ModelRole, ReasoningLevel, ChatSession } from '../models/ChatModels'
import { ReasoningRequestStrategy } from './ProviderCompatibilityRegistry'
import { getPreferencesService } from './PreferencesService'
import { getWebSearchService, SearchRuntimeConfigSnapshot } from './WebSearchService'
import { getKnowledgeDocumentService, KnowledgeDocument } from './KnowledgeDocumentService'
import { RegisteredDocumentAttachment } from './DocumentAttachmentRegistryService'
import { getPdfTextExtractionService } from './PdfTextExtractionService'
import { getOfficeDocumentTextExtractionService } from './OfficeDocumentTextExtractionService'
import { getImageTextRecognitionService } from './ImageTextRecognitionService'
import { getEmailService } from './EmailService'
import { EmailMessageDetail } from '../models/EmailModels'
import { getCalendarWriteService, ReadScheduleEvent } from './CalendarWriteService'
import { getDatabaseService } from './DatabaseService'
import { MessageRole } from '../models/ChatModels'
import { isChineseAppLanguage } from '../utils/LocalizedTextUtils'
import { stripDittoMarkdown } from '../components/ditto/DittoTheme'
import {
  addDittoSignalListener,
  DITTO_SIGNAL_APP_FOREGROUND,
  DITTO_SIGNAL_KNOWLEDGE_CHANGED
} from './DittoSignals'
import {
  createDefaultDittoSettings,
  createDittoId,
  DittoAttachedFile,
  DittoCapability,
  DittoCard,
  DittoCardKind,
  DittoCardStatus,
  DittoMemoryItem,
  DittoModelChoice,
  DittoMood,
  DittoReceipt,
  DittoRoutine,
  DittoRoutineDraft,
  DittoRoutineKind,
  DittoRunOutcome,
  DittoRunReason,
  DittoSettings,
  DittoSource,
  DittoTriggerKind,
  isCountdownTrigger,
  isScheduledTrigger,
  isWatchTrigger
} from '../models/DittoModels'

const KEY_ROUTINES: string = 'ditto_routines_v1'
const KEY_CARDS: string = 'ditto_cards_v1'
const KEY_RECEIPTS: string = 'ditto_receipts_v1'
const KEY_MEMORIES: string = 'ditto_memories_v1'
const KEY_SETTINGS: string = 'ditto_settings_v1'
const KEY_REMINDER_LINKS: string = 'ditto_reminder_links_v1'
const KEY_REMINDER_ACTION_MIGRATED: string = 'ditto_reminder_action_v2'
const DITTO_MARK_READ_EVENT: string = 'com.zixiao.xcube.DITTO_MARK_READ'
const MAX_REMINDER_LINKS: number = 60

const HOUR_MS: number = 3600 * 1000
const MINUTE_MS: number = 60 * 1000
const DAY_MS: number = 24 * HOUR_MS
const OPEN_CATCH_UP_THROTTLE_MS: number = 10 * 1000
const ON_OPEN_MIN_INTERVAL_MS: number = 60 * 1000
// 提前备稿窗口：定时关照在预定时刻前 14 小时内（例如早 9 点推送 → 前一晚 19 点后使用 XCube 即开始静默备稿）
const PRE_PREPARE_LEAD_MS: number = 14 * HOUR_MS
// 提前备稿动态更新节奏：初稿并非一锤定音，距上次备稿/复核满 2 小时（临近推送最后 90 分钟内缩短为 30 分钟）即重新采源交由模型修订或确认无需修改
const PRE_PREPARE_REFRESH_INTERVAL_MS: number = 2 * HOUR_MS
const PRE_PREPARE_FINAL_WINDOW_MS: number = 90 * MINUTE_MS
const PRE_PREPARE_FINAL_REFRESH_MS: number = 30 * MINUTE_MS
const PRE_PREPARE_BG_CYCLE_MS: number = 120 * MINUTE_MS
// 持续跟进（WATCH）配置：HarmonyOS WorkScheduler 最低周期 20 分钟；默认每 60 分钟巡检一次。
const DITTO_WATCH_WORK_ID: number = 902107
const DITTO_WORK_SCHEDULER_ABILITY: string = 'DittoWorkSchedulerAbility'
const DEFAULT_WATCH_INTERVAL_MINUTES: number = 60
const MIN_WATCH_INTERVAL_MINUTES: number = 20
const MAX_WATCH_INTERVAL_MINUTES: number = 1440
const DEFAULT_COUNTDOWN_MINUTES: number = 25
const MIN_COUNTDOWN_MINUTES: number = 1
const MAX_COUNTDOWN_MINUTES: number = 1440
const MAX_ATTACHED_FILES_PER_ROUTINE: number = 10
const MAX_ATTACHED_LOCAL_FILE_BYTES: number = 20 * 1024 * 1024
const ATTACHED_FILE_CONTEXT_LIMIT: number = 5000
const DITTO_FILES_DIR_NAME: string = 'ditto/files'
const WATCH_MIN_SYSTEM_CYCLE_MS: number = 20 * MINUTE_MS
const MAX_WATCH_FINGERPRINTS: number = 40
const MAX_RECEIPTS: number = 80
const MAX_ARCHIVED_CARDS: number = 40
const MAX_MEMORIES: number = 30
const MODEL_TIMEOUT_MS: number = 90000
const WEB_SEARCH_SNIPPET_LIMIT: number = 4500
const WEB_ARTICLE_EXCERPT_LIMIT: number = 1800
const WEB_MAX_FETCH_PAGES: number = 4
const KNOWLEDGE_CONTEXT_LIMIT: number = 6000
const MAX_KNOWLEDGE_DOCS_PER_RUN: number = 3
const MAX_CONVERSATIONS_PER_RUN: number = 5
const MAX_MESSAGES_PER_CONVERSATION: number = 4
const DITTO_BUNDLE_NAME: string = 'com.zixiao.xcube'
const DITTO_ABILITY_NAME: string = 'EntryAbility'

interface DittoReminderLink {
  reminderId: number
  routineId: string
  cardId: string
  createdAt: number
}

interface ParsedRoutineJson {
  kind?: string
  title?: string
  instruction?: string
  trigger?: string
  hour?: number
  minute?: number
  weekday?: number
  dayOfMonth?: number
  onceDate?: string
  countdownMinutes?: number
  capabilities?: string[]
  searchQuery?: string
  cardKind?: string
  ringAlert?: boolean
  hideContentOnLockScreen?: boolean
  watchIntervalMinutes?: number
  watchCriteria?: string
}

interface ParsedWatchEvaluation {
  shouldAlert: boolean
  snapshot: string
  title: string
  body: string
}

interface ParsedCardJson {
  title?: string
  body?: string
  kind?: string
  skip?: boolean
}

interface DittoModelTarget {
  config: AIApiConfig
  modelId: string
  label: string
}

class DittoGatheredContext {
  text: string = ''
  sources: DittoSource[] = []
  accessed: string[] = []
  fingerprints: string[] = []
  hasMaterial: boolean = false
  knowledgeDocIds: string[] = []
  emptyReason: string = ''
}

@ObservedV2
export class DittoState {
  @Trace loaded: boolean = false
  @Trace routines: DittoRoutine[] = []
  @Trace cards: DittoCard[] = []
  @Trace receipts: DittoReceipt[] = []
  @Trace memories: DittoMemoryItem[] = []
  @Trace settings: DittoSettings = createDefaultDittoSettings()
  @Trace running: boolean = false
  @Trace runningTitle: string = ''
  @Trace lastCatchUpAt: number = 0
  @Trace lastRunMessage: string = ''
  @Trace notificationPermissionGranted: boolean = true
  @Trace lastReminderError: string = ''
  @Trace watchBackgroundActive: boolean = false
  @Trace deskVisible: boolean = false
  @Trace changeTick: number = 0

  get newCardCount(): number {
    let count = 0
    for (let i = 0; i < this.cards.length; i++) {
      if (this.cards[i].status === DittoCardStatus.NEW) {
        count++
      }
    }
    return count
  }
}

const dittoState: DittoState = new DittoState()

export function getDittoState(): DittoState {
  return dittoState
}

function startOfDay(timestamp: number): number {
  const date = new Date(timestamp)
  date.setHours(0, 0, 0, 0)
  return date.getTime()
}

function clampNumber(value: number | undefined, min: number, max: number, fallback: number): number {
  if (value === undefined || typeof value !== 'number' || !Number.isFinite(value)) {
    return fallback
  }
  return Math.max(min, Math.min(max, Math.round(value)))
}

function normalizeRoutineKind(value: string | undefined): string {
  return value === DittoRoutineKind.SIMPLE_REMINDER ? DittoRoutineKind.SIMPLE_REMINDER : DittoRoutineKind.AI_TASK
}

function normalizeTrigger(value: string | undefined): string {
  if (value === DittoTriggerKind.ONCE || value === DittoTriggerKind.DAILY ||
    value === DittoTriggerKind.WORKDAYS || value === DittoTriggerKind.WEEKLY ||
    value === DittoTriggerKind.MONTHLY || value === DittoTriggerKind.COUNTDOWN ||
    value === DittoTriggerKind.WATCH ||
    value === DittoTriggerKind.ON_OPEN || value === DittoTriggerKind.ON_KNOWLEDGE) {
    return value
  }
  return DittoTriggerKind.DAILY
}

export function normalizeCountdownMinutes(minutes: number | undefined): number {
  return clampNumber(minutes, MIN_COUNTDOWN_MINUTES, MAX_COUNTDOWN_MINUTES, DEFAULT_COUNTDOWN_MINUTES)
}

export function formatDittoCountdownRemaining(targetAt: number, zh: boolean, now: number = Date.now()): string {
  if (targetAt <= 0 || targetAt <= now) {
    return zh ? '已到点' : 'Time up'
  }
  const totalSec = Math.max(1, Math.ceil((targetAt - now) / 1000))
  const hours = Math.floor(totalSec / 3600)
  const mins = Math.floor((totalSec % 3600) / 60)
  const secs = totalSec % 60
  if (hours > 0) {
    return `${hours}:${pad2(mins)}:${pad2(secs)}`
  }
  return `${pad2(mins)}:${pad2(secs)}`
}

export function normalizeWatchInterval(minutes: number | undefined): number {
  return clampNumber(minutes, MIN_WATCH_INTERVAL_MINUTES, MAX_WATCH_INTERVAL_MINUTES, DEFAULT_WATCH_INTERVAL_MINUTES)
}

function normalizeAttachedFiles(files: DittoAttachedFile[] | undefined): DittoAttachedFile[] {
  const result: DittoAttachedFile[] = []
  if (files === undefined || !Array.isArray(files)) {
    return result
  }
  const seenRefs: Set<string> = new Set<string>()
  for (let i = 0; i < files.length && result.length < MAX_ATTACHED_FILES_PER_ROUTINE; i++) {
    const raw = files[i]
    if (raw === undefined || raw === null) {
      continue
    }
    const source = raw.source === 'local' ? 'local' : 'knowledge'
    const ref = `${raw.ref ?? ''}`.trim()
    const name = `${raw.name ?? ''}`.trim()
    if (ref === '' || name === '') {
      continue
    }
    const key = `${source}:${ref}`
    if (seenRefs.has(key)) {
      continue
    }
    seenRefs.add(key)
    result.push({
      id: `${raw.id ?? ''}`.trim() !== '' ? `${raw.id}` : createDittoId('df'),
      source: source,
      name: name.substring(0, 120),
      ref: ref,
      size: typeof raw.size === 'number' && Number.isFinite(raw.size) && raw.size >= 0 ? raw.size : 0,
      addedAt: typeof raw.addedAt === 'number' && Number.isFinite(raw.addedAt) ? raw.addedAt : Date.now()
    })
  }
  return result
}

function normalizeFingerprints(values: string[] | undefined): string[] {
  const result: string[] = []
  if (values === undefined || !Array.isArray(values)) {
    return result
  }
  for (let i = 0; i < values.length; i++) {
    const item = `${values[i] ?? ''}`.trim()
    if (item !== '' && !result.includes(item)) {
      result.push(item)
    }
    if (result.length >= MAX_WATCH_FINGERPRINTS) {
      break
    }
  }
  return result
}

function buildSourceFingerprint(source: DittoSource): string {
  const raw = (source.ref.trim() !== '' ? source.ref : source.title).trim().toLowerCase()
  if (raw === '') {
    return ''
  }
  const normalized = raw
    .replace(/^https?:\/\/(www\.)?/, '')
    .replace(/[?#].*$/, '')
    .replace(/\s+/g, ' ')
    .substring(0, 140)
  return `${source.kind}|${normalized}`
}

export function describeDittoWatchInterval(minutes: number, zh: boolean): string {
  const normalized = normalizeWatchInterval(minutes)
  if (normalized < 60) {
    return zh ? `每 ${normalized} 分钟` : `Every ${normalized}m`
  }
  const hours = Math.floor(normalized / 60)
  const remMins = normalized % 60
  if (remMins === 0) {
    return zh ? `每 ${hours} 小时` : `Every ${hours}h`
  }
  return zh ? `每 ${hours} 小时 ${remMins} 分` : `Every ${hours}h ${remMins}m`
}

function normalizeCardKind(value: string | undefined): string {
  if (value === DittoCardKind.BRIEFING || value === DittoCardKind.FOLLOW_UP ||
    value === DittoCardKind.DIGEST || value === DittoCardKind.DRAFT ||
    value === DittoCardKind.REMINDER) {
    return value
  }
  return DittoCardKind.BRIEFING
}

export function formatDittoDateKey(date: Date): string {
  return `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`
}

export function resolveDefaultOnceDate(hour: number, minute: number, now: number = Date.now()): string {
  const candidate = new Date(now)
  candidate.setHours(hour, minute, 0, 0)
  if (candidate.getTime() <= now) {
    candidate.setDate(candidate.getDate() + 1)
  }
  return formatDittoDateKey(candidate)
}

function parseOnceDateTime(onceDate: string, hour: number, minute: number): number {
  const match = onceDate.trim().match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/)
  if (match === null) {
    return 0
  }
  const year = Number(match[1])
  const month = Number(match[2])
  const day = Number(match[3])
  if (!Number.isFinite(year) || !Number.isFinite(month) || !Number.isFinite(day)) {
    return 0
  }
  const date = new Date(year, month - 1, day, hour, minute, 0, 0)
  return date.getTime()
}

function clampDayInMonth(year: number, monthIndex: number, desiredDay: number): number {
  const lastDay = new Date(year, monthIndex + 1, 0).getDate()
  return Math.max(1, Math.min(lastDay, desiredDay))
}

function normalizeCapabilities(values: string[] | undefined): string[] {
  const result: string[] = []
  if (values === undefined || !Array.isArray(values)) {
    return result
  }
  for (let i = 0; i < values.length; i++) {
    const value = values[i]
    if ((value === DittoCapability.WEB || value === DittoCapability.EMAIL ||
      value === DittoCapability.CALENDAR || value === DittoCapability.KNOWLEDGE ||
      value === DittoCapability.CONVERSATIONS) && !result.includes(value)) {
      result.push(value)
    }
  }
  return result
}

function extractJsonObject(raw: string): string {
  let text = raw.replace(/<think>[\s\S]*?<\/think>/g, '').trim()
  text = text.replace(/^```(?:json)?/i, '').replace(/```$/, '').trim()
  const start = text.indexOf('{')
  const end = text.lastIndexOf('}')
  if (start >= 0 && end > start) {
    return text.substring(start, end + 1)
  }
  return ''
}

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`
}

export function formatDittoTime(hour: number, minute: number): string {
  return `${pad2(hour)}:${pad2(minute)}`
}

export function getDittoWeekdayLabel(weekday: number, zh: boolean): string {
  const zhLabels: string[] = ['一', '二', '三', '四', '五', '六', '日']
  const enLabels: string[] = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
  const index = Math.max(1, Math.min(7, weekday)) - 1
  return zh ? `周${zhLabels[index]}` : enLabels[index]
}

export function describeDittoTrigger(trigger: string, hour: number, minute: number, weekday: number, zh: boolean,
  dayOfMonth: number = 1, onceDate: string = '', watchIntervalMinutes: number = DEFAULT_WATCH_INTERVAL_MINUTES,
  countdownMinutes: number = DEFAULT_COUNTDOWN_MINUTES, countdownTargetAt: number = 0): string {
  const time = formatDittoTime(hour, minute)
  switch (trigger) {
    case DittoTriggerKind.ONCE: {
      const targetTs = parseOnceDateTime(onceDate, hour, minute)
      if (targetTs > 0) {
        return formatDittoDeliveryLabel(targetTs, zh)
      }
      return zh ? `仅一次 ${time}` : `Once at ${time}`
    }
    case DittoTriggerKind.DAILY:
      return zh ? `每天 ${time}` : `Daily at ${time}`
    case DittoTriggerKind.WORKDAYS:
      return zh ? `工作日 ${time}` : `Weekdays at ${time}`
    case DittoTriggerKind.WEEKLY:
      return zh ? `每${getDittoWeekdayLabel(weekday, true)} ${time}` : `Every ${getDittoWeekdayLabel(weekday, false)} at ${time}`
    case DittoTriggerKind.MONTHLY:
      return zh ? `每月 ${Math.max(1, Math.min(31, dayOfMonth))} 日 ${time}` :
        `Monthly on day ${Math.max(1, Math.min(31, dayOfMonth))} at ${time}`
    case DittoTriggerKind.COUNTDOWN: {
      const mins = normalizeCountdownMinutes(countdownMinutes)
      if (countdownTargetAt > Date.now()) {
        const endDate = new Date(countdownTargetAt)
        const endClock = formatDittoTime(endDate.getHours(), endDate.getMinutes())
        return zh ? `${mins} 分钟倒计时 · ${endClock} 结束` : `${mins}-min timer · ends ${endClock}`
      }
      return zh ? `${mins} 分钟倒计时` : `${mins}-min countdown`
    }
    case DittoTriggerKind.WATCH:
      return zh ? `持续跟进 · ${describeDittoWatchInterval(watchIntervalMinutes, true)}巡检` :
        `Watch · ${describeDittoWatchInterval(watchIntervalMinutes, false)}`
    case DittoTriggerKind.ON_OPEN:
      return zh ? '每次打开 XCube 时' : 'When you open XCube'
    case DittoTriggerKind.ON_KNOWLEDGE:
      return zh ? '导入新的知识库文件时' : 'When you add a file'
    default:
      return time
  }
}

export function describeDittoCapability(capability: string, zh: boolean): string {
  switch (capability) {
    case DittoCapability.WEB:
      return zh ? '公开联网检索与网页正文阅读' : 'Public web search & article reading'
    case DittoCapability.EMAIL:
      return zh ? '获取最新邮件（只读）' : 'Latest emails (read-only)'
    case DittoCapability.CALENDAR:
      return zh ? '获取日程（只读）' : 'Calendar schedule (read-only)'
    case DittoCapability.KNOWLEDGE:
      return zh ? '知识库文档内容（只读）' : 'Knowledge base files (read-only)'
    case DittoCapability.CONVERSATIONS:
      return zh ? '最近对话记录（只读）' : 'Recent conversations (read-only)'
    default:
      return capability
  }
}

// 风险分级：0 = 绿色（公开），1 = 黄色（指定的本地内容）
export function getDittoCapabilityLevel(capability: string): number {
  return capability === DittoCapability.WEB ? 0 : 1
}

// 最近一个应当运行的计划时刻（不晚于 now）。
function getLatestScheduledMoment(routine: DittoRoutine, now: number): number {
  const base = new Date(now)
  base.setHours(routine.hour, routine.minute, 0, 0)
  let moment = base.getTime()
  if (routine.trigger === DittoTriggerKind.ONCE) {
    const target = parseOnceDateTime(routine.onceDate, routine.hour, routine.minute)
    return target > 0 && target <= now ? target : 0
  }
  if (routine.trigger === DittoTriggerKind.DAILY) {
    if (moment > now) {
      moment -= DAY_MS
    }
    return moment
  }
  if (routine.trigger === DittoTriggerKind.WORKDAYS) {
    const cursor = new Date(moment > now ? moment - DAY_MS : moment)
    for (let i = 0; i < 7; i++) {
      const day = cursor.getDay()
      if (day >= 1 && day <= 5) {
        return cursor.getTime()
      }
      cursor.setDate(cursor.getDate() - 1)
    }
    return moment
  }
  if (routine.trigger === DittoTriggerKind.MONTHLY) {
    const y = base.getFullYear()
    const m = base.getMonth()
    const d = clampDayInMonth(y, m, routine.dayOfMonth)
    const thisMonth = new Date(y, m, d, routine.hour, routine.minute, 0, 0).getTime()
    if (thisMonth <= now) {
      return thisMonth
    }
    const prevMonthDate = new Date(y, m - 1, 1)
    const prevD = clampDayInMonth(prevMonthDate.getFullYear(), prevMonthDate.getMonth(), routine.dayOfMonth)
    return new Date(prevMonthDate.getFullYear(), prevMonthDate.getMonth(), prevD, routine.hour, routine.minute, 0, 0).getTime()
  }
  // 周计划：JS getDay 0 = 周日
  const jsTarget = routine.weekday % 7
  let diff = base.getDay() - jsTarget
  if (diff < 0) {
    diff += 7
  }
  moment -= diff * DAY_MS
  if (moment > now) {
    moment -= 7 * DAY_MS
  }
  return moment
}

export function getDittoNextRunAt(routine: DittoRoutine, now: number): number {
  if (isCountdownTrigger(routine.trigger)) {
    if (routine.countdownTargetAt <= 0 || routine.lastRunAt >= routine.countdownTargetAt) {
      return 0
    }
    return routine.countdownTargetAt
  }
  if (!isScheduledTrigger(routine.trigger)) {
    return 0
  }
  if (routine.trigger === DittoTriggerKind.ONCE) {
    const target = parseOnceDateTime(routine.onceDate, routine.hour, routine.minute)
    if (target <= 0 || routine.lastRunAt >= target) {
      return 0
    }
    return target
  }
  const latest = getLatestScheduledMoment(routine, now)
  if (latest > 0 && routine.lastRunAt < latest) {
    return latest
  }
  return getDittoUpcomingScheduledAt(routine, now)
}

// 严格晚于 now 的下一次定时推送时刻（用于提前备稿窗口判定及下次展示）。
export function getDittoUpcomingScheduledAt(routine: DittoRoutine, now: number): number {
  if (isCountdownTrigger(routine.trigger)) {
    return routine.countdownTargetAt > now ? routine.countdownTargetAt : 0
  }
  if (!isScheduledTrigger(routine.trigger)) {
    return 0
  }
  if (routine.trigger === DittoTriggerKind.ONCE) {
    const target = parseOnceDateTime(routine.onceDate, routine.hour, routine.minute)
    return target > now ? target : 0
  }
  if (routine.trigger === DittoTriggerKind.WORKDAYS) {
    const cursor = new Date(now)
    cursor.setHours(routine.hour, routine.minute, 0, 0)
    if (cursor.getTime() <= now) {
      cursor.setDate(cursor.getDate() + 1)
    }
    for (let i = 0; i < 7; i++) {
      const day = cursor.getDay()
      if (day >= 1 && day <= 5) {
        return cursor.getTime()
      }
      cursor.setDate(cursor.getDate() + 1)
    }
    return cursor.getTime()
  }
  if (routine.trigger === DittoTriggerKind.MONTHLY) {
    const base = new Date(now)
    const y = base.getFullYear()
    const m = base.getMonth()
    const d = clampDayInMonth(y, m, routine.dayOfMonth)
    const thisMonth = new Date(y, m, d, routine.hour, routine.minute, 0, 0).getTime()
    if (thisMonth > now) {
      return thisMonth
    }
    const nextMonthDate = new Date(y, m + 1, 1)
    const nextD = clampDayInMonth(nextMonthDate.getFullYear(), nextMonthDate.getMonth(), routine.dayOfMonth)
    return new Date(nextMonthDate.getFullYear(), nextMonthDate.getMonth(), nextD, routine.hour, routine.minute, 0, 0).getTime()
  }
  const latest = getLatestScheduledMoment(routine, now)
  const interval = (routine.trigger === DittoTriggerKind.DAILY ? DAY_MS : 7 * DAY_MS) * Math.max(1, routine.quietFactor)
  return latest + interval
}

export function formatDittoDeliveryLabel(timestamp: number, zh: boolean): string {
  if (timestamp <= 0) {
    return ''
  }
  const now = new Date()
  const target = new Date(timestamp)
  const timeText = `${pad2(target.getHours())}:${pad2(target.getMinutes())}`
  const todayStart = startOfDay(now.getTime())
  const targetStart = startOfDay(timestamp)
  const dayDiff = Math.round((targetStart - todayStart) / DAY_MS)
  if (dayDiff === 0) {
    return zh ? `今天 ${timeText}` : `Today ${timeText}`
  }
  if (dayDiff === 1) {
    return zh ? `明天 ${timeText}` : `Tomorrow ${timeText}`
  }
  return zh ? `${target.getMonth() + 1}月${target.getDate()}日 ${timeText}` :
    `${pad2(target.getMonth() + 1)}-${pad2(target.getDate())} ${timeText}`
}

export class DittoService {
  private static instance: DittoService | null = null
  private loadPromise: Promise<void> | null = null
  private catchUpTimer: number = -1
  private deliveryTimer: number = -1
  private countdownTimer: number = -1
  private watchTimer: number = -1
  private registeredWatchCycleMs: number = 0
  private runChain: Promise<void> = Promise.resolve()
  private signalsBound: boolean = false
  private abilityContext: common.UIAbilityContext | null = null
  private slotReady: boolean = false
  private reminderLinks: DittoReminderLink[] = []
  private reminderStateSubscribed: boolean = false
  private markReadSubscriber: commonEventManager.CommonEventSubscriber | null = null

  static getInstance(): DittoService {
    if (DittoService.instance === null) {
      DittoService.instance = new DittoService()
    }
    return DittoService.instance
  }

  private constructor() {
  }

  setAbilityContext(context: common.UIAbilityContext | undefined): void {
    if (context !== undefined) {
      this.abilityContext = context
      void this.refreshNotificationPermissionState()
    }
  }

  setDeskVisible(visible: boolean): void {
    dittoState.deskVisible = visible
  }

  async refreshNotificationPermissionState(): Promise<boolean> {
    try {
      const enabled = await notificationManager.isNotificationEnabled()
      dittoState.notificationPermissionGranted = enabled
      return enabled
    } catch (_error) {
      return dittoState.notificationPermissionGranted
    }
  }

  async ensureNotificationPermission(): Promise<boolean> {
    try {
      let enabled = await notificationManager.isNotificationEnabled()
      if (!enabled && this.abilityContext !== null) {
        try {
          await notificationManager.requestEnableNotification(this.abilityContext)
          enabled = await notificationManager.isNotificationEnabled()
        } catch (reqError) {
          console.warn('DittoService', `requestEnableNotification declined/failed: ${JSON.stringify(reqError)}`)
          enabled = await notificationManager.isNotificationEnabled().catch((): boolean => false)
        }
      }
      dittoState.notificationPermissionGranted = enabled
      if (enabled) {
        await this.ensureNotificationSlot()
      }
      return enabled
    } catch (error) {
      console.warn('DittoService', `ensureNotificationPermission failed: ${JSON.stringify(error)}`)
      return false
    }
  }

  async openSystemNotificationSettings(): Promise<boolean> {
    if (this.abilityContext === null) {
      return false
    }
    try {
      await notificationManager.openNotificationSettings(this.abilityContext)
      return true
    } catch (_error) {
      return false
    }
  }

  private async ensureNotificationSlot(): Promise<void> {
    if (this.slotReady) {
      return
    }
    try {
      await notificationManager.addSlot(notificationManager.SlotType.SERVICE_INFORMATION)
      this.slotReady = true
    } catch (error) {
      const text = JSON.stringify(error).toLowerCase()
      if (text.includes('1600009') || text.includes('already')) {
        this.slotReady = true
      }
    }
  }

  // ---------------------------------------------------------------------------
  // 生命周期与持久化

  bindSignals(): void {
    if (this.signalsBound) {
      return
    }
    this.signalsBound = true
    addDittoSignalListener((signal: string): void => {
      if (signal === DITTO_SIGNAL_KNOWLEDGE_CHANGED) {
        this.scheduleCatchUp(DittoRunReason.KNOWLEDGE, 2000)
      } else if (signal === DITTO_SIGNAL_APP_FOREGROUND) {
        this.scheduleCatchUp(DittoRunReason.OPEN, 1500)
      }
    })
  }

  async ensureLoaded(): Promise<void> {
    if (dittoState.loaded) {
      return
    }
    if (this.loadPromise === null) {
      this.loadPromise = this.loadInternal()
    }
    await this.loadPromise
  }

  // 供后台 WorkSchedulerExtensionAbility 唤醒时强制从磁盘刷新最新状态，避免与主进程内存脱节。
  async reloadFromStorage(): Promise<void> {
    this.loadPromise = this.loadInternal()
    await this.loadPromise
  }

  private async readJson(key: string): Promise<string> {
    try {
      return await getPreferencesService().getString(key, '')
    } catch (_error) {
      return ''
    }
  }

  private async loadInternal(): Promise<void> {
    const routinesText = await this.readJson(KEY_ROUTINES)
    const cardsText = await this.readJson(KEY_CARDS)
    const receiptsText = await this.readJson(KEY_RECEIPTS)
    const memoriesText = await this.readJson(KEY_MEMORIES)
    const settingsText = await this.readJson(KEY_SETTINGS)
    const reminderLinksText = await this.readJson(KEY_REMINDER_LINKS)
    try {
      if (reminderLinksText !== '') {
        const parsedLinks = JSON.parse(reminderLinksText) as DittoReminderLink[]
        if (Array.isArray(parsedLinks)) {
          this.reminderLinks = parsedLinks.filter((item: DittoReminderLink) =>
            item !== null && typeof item.reminderId === 'number' && item.reminderId >= 0)
        }
      }
    } catch (_error) {
    }
    try {
      if (routinesText !== '') {
        const parsed = JSON.parse(routinesText) as DittoRoutine[]
        dittoState.routines = parsed
          .map((item: DittoRoutine): DittoRoutine => this.normalizeRoutine(item))
          .sort((a: DittoRoutine, b: DittoRoutine) => b.createdAt - a.createdAt)
      }
    } catch (_error) {
    }
    try {
      if (cardsText !== '') {
        const parsedCards = JSON.parse(cardsText) as DittoCard[]
        dittoState.cards = parsedCards.map((item: DittoCard): DittoCard => this.normalizeCard(item))
      }
    } catch (_error) {
    }
    try {
      if (receiptsText !== '') {
        dittoState.receipts = JSON.parse(receiptsText) as DittoReceipt[]
      }
    } catch (_error) {
    }
    try {
      if (memoriesText !== '') {
        dittoState.memories = JSON.parse(memoriesText) as DittoMemoryItem[]
      }
    } catch (_error) {
    }
    try {
      if (settingsText !== '') {
        const parsed = JSON.parse(settingsText) as DittoSettings
        const defaults = createDefaultDittoSettings()
        const merged: DittoSettings = {
          onboarded: parsed.onboarded === true,
          dailyTokenBudget: clampNumber(parsed.dailyTokenBudget, 5000, 1000000, defaults.dailyTokenBudget),
          modelChoice: parsed.modelChoice === DittoModelChoice.LIGHT ? DittoModelChoice.LIGHT : DittoModelChoice.CHAT,
          remindersEnabled: parsed.remindersEnabled !== false,
          quietHoursEnabled: parsed.quietHoursEnabled !== false
        }
        dittoState.settings = merged
      }
    } catch (_error) {
    }
    dittoState.loaded = true
    await this.bindNotificationActionHandlers()
    await this.promoteDueScheduledCards(Date.now())
    this.scheduleNextDeliveryTimer()
    this.scheduleNextCountdownTimer()
    void this.syncWatchScheduling()
    void this.reconcileMissingReminders()
    void this.migrateReminderActionButtonOnce()
    this.touch()
  }

  private async migrateReminderActionButtonOnce(): Promise<void> {
    try {
      const migrated = await getPreferencesService().getString(KEY_REMINDER_ACTION_MIGRATED, '')
      if (migrated === '1') {
        return
      }
      await getPreferencesService().setString(KEY_REMINDER_ACTION_MIGRATED, '1')
      if (dittoState.settings.remindersEnabled && dittoState.routines.some((r: DittoRoutine) => r.reminderId >= 0)) {
        await this.resyncAllReminders()
      }
    } catch (_error) {
    }
  }

  // 自动补齐此前因权限未就绪而 reminderId=-1 的定时提醒与未过期倒计时。
  private async reconcileMissingReminders(): Promise<void> {
    if (!dittoState.settings.remindersEnabled) {
      return
    }
    const now = Date.now()
    let changed = false
    const next: DittoRoutine[] = []
    for (let i = 0; i < dittoState.routines.length; i++) {
      const routine = dittoState.routines[i]
      const needsReminder = routine.enabled && routine.remind && routine.reminderId < 0 &&
        (isScheduledTrigger(routine.trigger) ||
          (isCountdownTrigger(routine.trigger) && routine.countdownTargetAt > now))
      if (needsReminder) {
        const cloned = this.cloneRoutine(routine)
        const prepared = this.getPreparedCardForRoutine(routine.id)
        const id = await this.publishReminder(cloned, prepared, false)
        if (id >= 0) {
          cloned.reminderId = id
          changed = true
        }
        next.push(cloned)
      } else {
        next.push(routine)
      }
    }
    if (changed) {
      dittoState.routines = next
      await this.persistRoutines()
    }
  }

  private normalizeCard(item: DittoCard): DittoCard {
    const card: DittoCard = {
      id: item.id ?? createDittoId('cd'),
      routineId: item.routineId ?? '',
      routineTitle: item.routineTitle ?? '',
      kind: normalizeCardKind(item.kind),
      title: item.title ?? '',
      body: item.body ?? '',
      sources: Array.isArray(item.sources) ? item.sources : [],
      createdAt: item.createdAt ?? Date.now(),
      deliverAt: item.deliverAt ?? 0,
      status: item.status ?? DittoCardStatus.NEW,
      receiptId: item.receiptId ?? ''
    }
    return card
  }

  private normalizeRoutine(item: DittoRoutine): DittoRoutine {
    const kind = normalizeRoutineKind(item.kind)
    const hour = clampNumber(item.hour, 0, 23, 8)
    const minute = clampNumber(item.minute, 0, 59, 0)
    const trigger = normalizeTrigger(item.trigger)
    const defaultDay = new Date().getDate()
    const onceDate = (item.onceDate ?? '').trim() !== '' ? (item.onceDate ?? '').trim() : resolveDefaultOnceDate(hour, minute)
    const routine: DittoRoutine = {
      id: item.id ?? createDittoId('rt'),
      kind: kind,
      title: item.title ?? '',
      instruction: item.instruction ?? '',
      trigger: trigger,
      hour: hour,
      minute: minute,
      weekday: clampNumber(item.weekday, 1, 7, 1),
      dayOfMonth: clampNumber(item.dayOfMonth, 1, 31, defaultDay),
      onceDate: onceDate,
      countdownMinutes: normalizeCountdownMinutes(item.countdownMinutes),
      countdownTargetAt: typeof item.countdownTargetAt === 'number' && Number.isFinite(item.countdownTargetAt) ?
        item.countdownTargetAt : 0,
      capabilities: kind === DittoRoutineKind.SIMPLE_REMINDER ? [] : normalizeCapabilities(item.capabilities),
      attachedFiles: kind === DittoRoutineKind.SIMPLE_REMINDER ? [] : normalizeAttachedFiles(item.attachedFiles),
      searchQuery: kind === DittoRoutineKind.SIMPLE_REMINDER ? '' : (item.searchQuery ?? ''),
      cardKind: kind === DittoRoutineKind.SIMPLE_REMINDER ? DittoCardKind.REMINDER : normalizeCardKind(item.cardKind),
      enabled: item.enabled !== false,
      remind: kind === DittoRoutineKind.SIMPLE_REMINDER ? true : (item.remind !== false),
      ringAlert: item.ringAlert === true,
      hideContentOnLockScreen: item.hideContentOnLockScreen === true,
      prePrepare: kind === DittoRoutineKind.SIMPLE_REMINDER || isWatchTrigger(trigger) ? false : (item.prePrepare !== false),
      preparedForAt: item.preparedForAt ?? 0,
      maxOutputTokens: clampNumber(item.maxOutputTokens, 800, 8000, 2400),
      quietFactor: clampNumber(item.quietFactor, 1, 4, 1),
      watchIntervalMinutes: normalizeWatchInterval(item.watchIntervalMinutes),
      watchCriteria: (item.watchCriteria ?? '').trim(),
      watchSnapshot: (item.watchSnapshot ?? '').trim(),
      seenFingerprints: normalizeFingerprints(item.seenFingerprints),
      lastAlertAt: item.lastAlertAt ?? 0,
      createdAt: item.createdAt ?? Date.now(),
      lastRunAt: item.lastRunAt ?? 0,
      reminderId: item.reminderId ?? -1
    }
    return routine
  }

  private touch(): void {
    dittoState.changeTick = dittoState.changeTick + 1
  }

  private async persistRoutines(): Promise<void> {
    await getPreferencesService().setString(KEY_ROUTINES, JSON.stringify(dittoState.routines))
    this.touch()
  }

  private async persistCards(): Promise<void> {
    await getPreferencesService().setString(KEY_CARDS, JSON.stringify(dittoState.cards))
    this.touch()
  }

  private async persistReceipts(): Promise<void> {
    await getPreferencesService().setString(KEY_RECEIPTS, JSON.stringify(dittoState.receipts))
    this.touch()
  }

  private async persistMemories(): Promise<void> {
    await getPreferencesService().setString(KEY_MEMORIES, JSON.stringify(dittoState.memories))
    this.touch()
  }

  private async persistSettings(): Promise<void> {
    await getPreferencesService().setString(KEY_SETTINGS, JSON.stringify(dittoState.settings))
    this.touch()
  }

  // ---------------------------------------------------------------------------
  // 设置 / 记忆

  async markOnboarded(): Promise<void> {
    await this.ensureLoaded()
    const next: DittoSettings = {
      onboarded: true,
      dailyTokenBudget: dittoState.settings.dailyTokenBudget,
      modelChoice: dittoState.settings.modelChoice,
      remindersEnabled: dittoState.settings.remindersEnabled,
      quietHoursEnabled: dittoState.settings.quietHoursEnabled
    }
    dittoState.settings = next
    await this.persistSettings()
    await this.syncWatchScheduling()
  }

  async updateSettings(budget: number, modelChoice: string, remindersEnabled: boolean,
    quietHoursEnabled: boolean = dittoState.settings.quietHoursEnabled): Promise<void> {
    await this.ensureLoaded()
    const remindersChanged = remindersEnabled !== dittoState.settings.remindersEnabled
    const next: DittoSettings = {
      onboarded: dittoState.settings.onboarded,
      dailyTokenBudget: clampNumber(budget, 5000, 1000000, 100000),
      modelChoice: modelChoice === DittoModelChoice.LIGHT ? DittoModelChoice.LIGHT : DittoModelChoice.CHAT,
      remindersEnabled: remindersEnabled,
      quietHoursEnabled: quietHoursEnabled
    }
    dittoState.settings = next
    await this.persistSettings()
    if (remindersChanged) {
      await this.resyncAllReminders()
    }
  }

  async addMemory(text: string): Promise<void> {
    await this.ensureLoaded()
    const trimmed = text.trim()
    if (trimmed === '') {
      return
    }
    const item: DittoMemoryItem = { id: createDittoId('mem'), text: trimmed.substring(0, 200), createdAt: Date.now() }
    const next = [item].concat(dittoState.memories)
    dittoState.memories = next.slice(0, MAX_MEMORIES)
    await this.persistMemories()
  }

  async deleteMemory(id: string): Promise<void> {
    dittoState.memories = dittoState.memories.filter((item: DittoMemoryItem) => item.id !== id)
    await this.persistMemories()
  }

  async clearAllMemories(): Promise<void> {
    dittoState.memories = []
    await this.persistMemories()
  }

  async clearReceipts(): Promise<void> {
    dittoState.receipts = []
    await this.persistReceipts()
  }

  // ---------------------------------------------------------------------------
  // 预算

  getTodayTokenUsage(): number {
    const today = startOfDay(Date.now())
    let total = 0
    for (let i = 0; i < dittoState.receipts.length; i++) {
      const receipt = dittoState.receipts[i]
      if (receipt.startedAt >= today) {
        total += receipt.totalTokens
      }
    }
    return total
  }

  isBudgetExhausted(): boolean {
    return this.getTodayTokenUsage() >= dittoState.settings.dailyTokenBudget
  }

  getMood(): DittoMood {
    if (dittoState.running) {
      return DittoMood.HAPPY
    }
    if (this.isBudgetExhausted()) {
      return DittoMood.ASLEEP
    }
    const hasEnabled = dittoState.routines.some((item: DittoRoutine) => item.enabled)
    return hasEnabled ? DittoMood.AWAKE : DittoMood.ASLEEP
  }

  // ---------------------------------------------------------------------------
  // 关照项（任务契约）

  async addRoutine(draft: DittoRoutineDraft): Promise<DittoRoutine> {
    await this.ensureLoaded()
    const now = Date.now()
    const kind = isCountdownTrigger(draft.trigger) ? DittoRoutineKind.SIMPLE_REMINDER : normalizeRoutineKind(draft.kind)
    const isSimple = kind === DittoRoutineKind.SIMPLE_REMINDER
    const isCountdown = isCountdownTrigger(draft.trigger)
    const countdownMinutes = normalizeCountdownMinutes(draft.countdownMinutes)
    const countdownTargetAt = isCountdown ? now + countdownMinutes * MINUTE_MS : 0
    const defaultTitle = isCountdown ?
      (isChineseAppLanguage() ? `${countdownMinutes} 分钟倒计时` : `${countdownMinutes}-min countdown`) :
      draft.instruction.trim().substring(0, 24)
    const routine = this.normalizeRoutine({
      id: createDittoId('rt'),
      kind: kind,
      title: draft.title.trim() !== '' ? draft.title.trim() : defaultTitle,
      instruction: draft.instruction.trim(),
      trigger: draft.trigger,
      hour: draft.hour,
      minute: draft.minute,
      weekday: draft.weekday,
      dayOfMonth: draft.dayOfMonth,
      onceDate: draft.onceDate,
      countdownMinutes: countdownMinutes,
      countdownTargetAt: countdownTargetAt,
      capabilities: isSimple ? [] : draft.capabilities,
      attachedFiles: isSimple ? [] : normalizeAttachedFiles(draft.attachedFiles),
      searchQuery: isSimple ? '' : draft.searchQuery,
      cardKind: isSimple ? DittoCardKind.REMINDER : draft.cardKind,
      enabled: true,
      remind: isSimple ? true : draft.remind,
      ringAlert: draft.ringAlert,
      hideContentOnLockScreen: draft.hideContentOnLockScreen,
      prePrepare: isSimple || isWatchTrigger(draft.trigger) || isCountdown ? false : draft.prePrepare,
      preparedForAt: 0,
      maxOutputTokens: draft.maxOutputTokens,
      quietFactor: 1,
      watchIntervalMinutes: normalizeWatchInterval(draft.watchIntervalMinutes),
      watchCriteria: (draft.watchCriteria ?? '').trim(),
      watchSnapshot: '',
      seenFingerprints: [],
      lastAlertAt: 0,
      createdAt: now,
      // 简单提醒与倒计时初始化 lastRunAt=now，避免创建后未到点就被误判；AI 关照保持 0 以支持创建后立即整理。
      lastRunAt: isSimple ? now : 0,
      reminderId: -1
    })
    routine.reminderId = await this.publishReminder(routine)
    dittoState.routines = [routine].concat(dittoState.routines)
    await this.persistRoutines()
    this.scheduleNextCountdownTimer()
    await this.syncWatchScheduling()
    return routine
  }

  async setRoutineEnabled(id: string, enabled: boolean): Promise<void> {
    const routine = this.findRoutine(id)
    if (routine === null) {
      return
    }
    await this.cancelReminder(routine.reminderId)
    const next = this.cloneRoutine(routine)
    next.enabled = enabled
    if (enabled && isCountdownTrigger(next.trigger) && next.countdownTargetAt <= Date.now()) {
      const now = Date.now()
      next.countdownTargetAt = now + normalizeCountdownMinutes(next.countdownMinutes) * MINUTE_MS
      next.lastRunAt = now
    }
    if (!enabled) {
      next.preparedForAt = 0
      await this.removeScheduledCardsForRoutine(id)
    }
    const preparedCard = enabled ? this.getPreparedCardForRoutine(id) : null
    next.reminderId = enabled ? await this.publishReminder(next, preparedCard, false) : -1
    this.replaceRoutine(next)
    await this.persistRoutines()
    this.scheduleNextDeliveryTimer()
    this.scheduleNextCountdownTimer()
    await this.syncWatchScheduling()
  }

  async restartCountdown(id: string): Promise<DittoRoutine | null> {
    await this.ensureLoaded()
    const routine = this.findRoutine(id)
    if (routine === null || !isCountdownTrigger(routine.trigger)) {
      return null
    }
    await this.cancelReminder(routine.reminderId)
    const now = Date.now()
    const next = this.cloneRoutine(routine)
    next.enabled = true
    next.countdownMinutes = normalizeCountdownMinutes(next.countdownMinutes)
    next.countdownTargetAt = now + next.countdownMinutes * MINUTE_MS
    next.lastRunAt = now
    next.reminderId = await this.publishReminder(next)
    this.replaceRoutine(next)
    await this.persistRoutines()
    this.scheduleNextCountdownTimer()
    return next
  }

  async deleteRoutine(id: string): Promise<void> {
    const routine = this.findRoutine(id)
    if (routine !== null) {
      await this.cancelReminder(routine.reminderId)
    }
    await this.removeScheduledCardsForRoutine(id)
    dittoState.routines = dittoState.routines.filter((item: DittoRoutine) => item.id !== id)
    await this.persistRoutines()
    if (routine !== null) {
      this.cleanupUnusedLocalFiles(routine.attachedFiles)
    }
    this.scheduleNextDeliveryTimer()
    this.scheduleNextCountdownTimer()
    await this.syncWatchScheduling()
  }

  async updateRoutine(id: string, draft: DittoRoutineDraft): Promise<DittoRoutine | null> {
    await this.ensureLoaded()
    const existing = this.findRoutine(id)
    if (existing === null) {
      return null
    }
    await this.cancelReminder(existing.reminderId)
    await this.removeScheduledCardsForRoutine(id)
    const now = Date.now()
    const isCountdown = isCountdownTrigger(draft.trigger)
    const kind = isCountdown ? DittoRoutineKind.SIMPLE_REMINDER : normalizeRoutineKind(draft.kind)
    const isSimple = kind === DittoRoutineKind.SIMPLE_REMINDER
    const countdownMinutes = normalizeCountdownMinutes(draft.countdownMinutes ?? existing.countdownMinutes)
    const countdownTargetAt = isCountdown ? now + countdownMinutes * MINUTE_MS : 0
    const defaultTitle = isCountdown ?
      (isChineseAppLanguage() ? `${countdownMinutes} 分钟倒计时` : `${countdownMinutes}-min countdown`) :
      draft.instruction.trim().substring(0, 24)
    const nextAttached = isSimple ? [] : normalizeAttachedFiles(draft.attachedFiles ?? existing.attachedFiles)
    const updated = this.normalizeRoutine({
      id: existing.id,
      kind: kind,
      title: draft.title.trim() !== '' ? draft.title.trim() : defaultTitle,
      instruction: draft.instruction.trim(),
      trigger: draft.trigger,
      hour: draft.hour,
      minute: draft.minute,
      weekday: draft.weekday,
      dayOfMonth: draft.dayOfMonth,
      onceDate: draft.onceDate,
      countdownMinutes: countdownMinutes,
      countdownTargetAt: countdownTargetAt,
      capabilities: isSimple ? [] : draft.capabilities,
      attachedFiles: nextAttached,
      searchQuery: isSimple ? '' : draft.searchQuery,
      cardKind: isSimple ? DittoCardKind.REMINDER : (draft.cardKind !== '' ? draft.cardKind : existing.cardKind),
      enabled: isCountdown ? true : existing.enabled,
      remind: isSimple ? true : draft.remind,
      ringAlert: draft.ringAlert,
      hideContentOnLockScreen: draft.hideContentOnLockScreen,
      prePrepare: isSimple || isWatchTrigger(draft.trigger) || isCountdown ? false : draft.prePrepare,
      preparedForAt: 0,
      maxOutputTokens: draft.maxOutputTokens,
      quietFactor: existing.quietFactor,
      watchIntervalMinutes: normalizeWatchInterval(draft.watchIntervalMinutes ?? existing.watchIntervalMinutes),
      watchCriteria: draft.watchCriteria !== undefined ? draft.watchCriteria.trim() : existing.watchCriteria,
      watchSnapshot: existing.watchSnapshot,
      seenFingerprints: existing.seenFingerprints,
      lastAlertAt: existing.lastAlertAt,
      createdAt: existing.createdAt,
      lastRunAt: isCountdown ? now : (isSimple ? Math.max(existing.lastRunAt, now) : existing.lastRunAt),
      reminderId: -1
    })
    updated.reminderId = updated.enabled ? await this.publishReminder(updated) : -1
    this.replaceRoutine(updated)
    await this.persistRoutines()
    this.cleanupUnusedLocalFiles(existing.attachedFiles)
    this.scheduleNextDeliveryTimer()
    this.scheduleNextCountdownTimer()
    await this.syncWatchScheduling()
    return updated
  }

  // 将用户从本机选取的文件拷贝到 Ditto 私有沙箱，供对应关照项按需读取，不污染全局知识库。
  async importLocalAttachedFile(context: common.Context, uri: string): Promise<DittoAttachedFile> {
    const rawName = new fileUri.FileUri(uri).name
    const displayName = rawName.trim() !== '' ? rawName.trim() : `file_${Date.now()}`
    const safeName = displayName.replace(/[\\/:*?"<>|\s]+/g, '_').substring(0, 80)
    const dir = `${context.filesDir}/${DITTO_FILES_DIR_NAME}`
    this.ensureDirSync(dir)
    const id = createDittoId('df')
    const destPath = `${dir}/${id}_${safeName}`
    const src = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY)
    const dst = fileIo.openSync(destPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY)
    let totalBytes = 0
    try {
      const buf = new ArrayBuffer(128 * 1024)
      while (true) {
        const readLen = fileIo.readSync(src.fd, buf)
        if (readLen <= 0) {
          break
        }
        totalBytes += readLen
        if (totalBytes > MAX_ATTACHED_LOCAL_FILE_BYTES) {
          throw new Error(isChineseAppLanguage() ? '单个文件不能超过 20 MB' : 'File exceeds 20 MB limit')
        }
        fileIo.writeSync(dst.fd, buf, { length: readLen })
      }
    } catch (error) {
      try {
        fileIo.closeSync(dst.fd)
      } catch (_closeDstErr) {
      }
      try {
        fileIo.unlinkSync(destPath)
      } catch (_unlinkErr) {
      }
      throw error instanceof Error ? error : new Error(`${error}`)
    } finally {
      try {
        fileIo.closeSync(src.fd)
      } catch (_closeSrcErr) {
      }
      try {
        fileIo.closeSync(dst.fd)
      } catch (_closeDstErr2) {
      }
    }
    return {
      id: id,
      source: 'local',
      name: displayName,
      ref: destPath,
      size: totalBytes,
      addedAt: Date.now()
    }
  }

  private ensureDirSync(dirPath: string): void {
    const parts = dirPath.split('/').filter((part: string) => part !== '')
    let current = dirPath.startsWith('/') ? '' : '.'
    for (let i = 0; i < parts.length; i++) {
      current = `${current}/${parts[i]}`
      try {
        if (!fileIo.accessSync(current)) {
          fileIo.mkdirSync(current)
        }
      } catch (_error) {
        try {
          fileIo.mkdirSync(current)
        } catch (_mkdirErr) {
        }
      }
    }
  }

  private cleanupUnusedLocalFiles(candidates: DittoAttachedFile[]): void {
    if (candidates.length === 0) {
      return
    }
    const stillUsed: Set<string> = new Set<string>()
    for (let i = 0; i < dittoState.routines.length; i++) {
      const files = dittoState.routines[i].attachedFiles
      for (let j = 0; j < files.length; j++) {
        if (files[j].source === 'local') {
          stillUsed.add(files[j].ref)
        }
      }
    }
    for (let i = 0; i < candidates.length; i++) {
      const candidate = candidates[i]
      if (candidate.source === 'local' && candidate.ref !== '' && !stillUsed.has(candidate.ref)) {
        try {
          if (fileIo.accessSync(candidate.ref)) {
            fileIo.unlinkSync(candidate.ref)
          }
        } catch (_error) {
        }
      }
    }
  }

  private getFileExtension(name: string): string {
    const idx = name.lastIndexOf('.')
    if (idx < 0 || idx === name.length - 1) {
      return ''
    }
    return name.substring(idx).toLowerCase()
  }

  private async readAttachedFileText(file: DittoAttachedFile, maxChars: number): Promise<string> {
    if (file.source === 'knowledge') {
      const preview = await getKnowledgeDocumentService().loadExtractedTextPreview(file.ref, maxChars)
      return preview.text.trim()
    }
    if (!fileIo.accessSync(file.ref)) {
      return ''
    }
    const ext = this.getFileExtension(file.name)
    if (ext === '.docx' || ext === '.xlsx' || ext === '.pptx') {
      if (this.abilityContext === null) {
        return ''
      }
      const res = await getOfficeDocumentTextExtractionService().extract(this.abilityContext, file.ref, ext, maxChars)
      return res.ok ? res.text.trim() : ''
    }
    if (ext === '.pdf') {
      const att = new MessageAttachment(file.id, AttachmentType.FILE, file.name, file.ref, 'application/pdf', file.size)
      const registered = new RegisteredDocumentAttachment('ditto', att)
      let res = await getPdfTextExtractionService().extractAttachment(registered, maxChars, false)
      if (!res.ok || res.text.replace(/\s+/g, '').length < 60) {
        const ocr = await getPdfTextExtractionService().extractAttachment(registered, maxChars, true)
        if (ocr.ok && ocr.text.trim() !== '') {
          res = ocr
        }
      }
      return res.ok ? res.text.trim() : ''
    }
    if (ext === '.jpg' || ext === '.jpeg' || ext === '.png' || ext === '.webp' || ext === '.bmp') {
      const att = new MessageAttachment(file.id, AttachmentType.IMAGE, file.name, file.ref, 'image/*', file.size)
      const registered = new RegisteredDocumentAttachment('ditto', att)
      const ocr = await getImageTextRecognitionService().recognizeAttachment(registered, maxChars)
      return ocr.ok ? ocr.text.trim() : ''
    }
    const stat = fileIo.statSync(file.ref)
    const readSize = Math.min(stat.size, 512 * 1024)
    if (readSize <= 0) {
      return ''
    }
    const opened = fileIo.openSync(file.ref, fileIo.OpenMode.READ_ONLY)
    try {
      const buf = new ArrayBuffer(readSize)
      const actual = fileIo.readSync(opened.fd, buf)
      const decoder = util.TextDecoder.create('utf-8')
      const text = decoder.decodeToString(new Uint8Array(buf, 0, Math.max(0, actual)), { stream: false })
      return text.replace(/\r\n/g, '\n').trim().substring(0, maxChars)
    } finally {
      try {
        fileIo.closeSync(opened.fd)
      } catch (_closeErr) {
      }
    }
  }

  getPreparedCardForRoutine(routineId: string): DittoCard | null {
    for (let i = 0; i < dittoState.cards.length; i++) {
      const card = dittoState.cards[i]
      if (card.routineId === routineId && card.status === DittoCardStatus.SCHEDULED) {
        return card
      }
    }
    return null
  }

  private async removeScheduledCardsForRoutine(routineId: string): Promise<void> {
    const before = dittoState.cards.length
    dittoState.cards = dittoState.cards.filter((card: DittoCard) =>
      !(card.routineId === routineId && card.status === DittoCardStatus.SCHEDULED))
    if (dittoState.cards.length !== before) {
      await this.persistCards()
    }
  }

  // 将所有已到预定推送时刻（deliverAt <= now）的提前备稿成品转正为可见卡片，并重置下一周期的系统提醒。
  async promoteDueScheduledCards(now: number = Date.now(), notifyIfHidden: boolean = false): Promise<number> {
    let promotedCount = 0
    const promotedCards: DittoCard[] = []
    const affectedRoutineIds: string[] = []
    const nextCards: DittoCard[] = []
    for (let i = 0; i < dittoState.cards.length; i++) {
      const card = dittoState.cards[i]
      if (card.status === DittoCardStatus.SCHEDULED && card.deliverAt > 0 && card.deliverAt <= now) {
        const promoted: DittoCard = {
          id: card.id,
          routineId: card.routineId,
          routineTitle: card.routineTitle,
          kind: card.kind,
          title: card.title,
          body: card.body,
          sources: card.sources,
          createdAt: card.deliverAt,
          deliverAt: card.deliverAt,
          status: DittoCardStatus.NEW,
          receiptId: card.receiptId
        }
        nextCards.push(promoted)
        promotedCards.push(promoted)
        if (!affectedRoutineIds.includes(card.routineId)) {
          affectedRoutineIds.push(card.routineId)
        }
        promotedCount++
      } else {
        nextCards.push(card)
      }
    }
    if (promotedCount === 0) {
      return 0
    }
    dittoState.cards = nextCards
    this.trimCards()
    await this.persistCards()

    let routinesChanged = false
    for (let i = 0; i < affectedRoutineIds.length; i++) {
      const routine = this.findRoutine(affectedRoutineIds[i])
      if (routine === null) {
        continue
      }
      const nextRoutine = this.cloneRoutine(routine)
      const hadSystemReminder = routine.reminderId >= 0
      const deliveredCard = promotedCards.find((c: DittoCard) => c.routineId === routine.id)
      const deliveredAt = deliveredCard !== undefined && deliveredCard.deliverAt > 0 ? deliveredCard.deliverAt : now
      nextRoutine.lastRunAt = Math.max(nextRoutine.lastRunAt, deliveredAt)
      nextRoutine.preparedForAt = 0
      await this.cancelReminder(nextRoutine.reminderId)
      nextRoutine.reminderId = nextRoutine.enabled ? await this.publishReminder(nextRoutine) : -1
      this.replaceRoutine(nextRoutine)
      routinesChanged = true
      if (notifyIfHidden && !hadSystemReminder && !dittoState.deskVisible && deliveredCard !== undefined) {
        await this.publishCardNotification(deliveredCard, nextRoutine)
      }
    }
    if (routinesChanged) {
      await this.persistRoutines()
    }
    this.scheduleNextDeliveryTimer()
    return promotedCount
  }

  // 用户手动提前查收一份已备好的定时成品。
  async deliverScheduledCardNow(cardId: string): Promise<void> {
    const card = dittoState.cards.find((item: DittoCard) => item.id === cardId && item.status === DittoCardStatus.SCHEDULED)
    if (card === undefined) {
      return
    }
    const now = Date.now()
    dittoState.cards = dittoState.cards.map((item: DittoCard): DittoCard => {
      if (item.id !== cardId) {
        return item
      }
      const next: DittoCard = {
        id: item.id,
        routineId: item.routineId,
        routineTitle: item.routineTitle,
        kind: item.kind,
        title: item.title,
        body: item.body,
        sources: item.sources,
        createdAt: now,
        deliverAt: 0,
        status: DittoCardStatus.NEW,
        receiptId: item.receiptId
      }
      return next
    })
    this.trimCards()
    await this.persistCards()

    const routine = this.findRoutine(card.routineId)
    if (routine !== null) {
      const nextRoutine = this.cloneRoutine(routine)
      nextRoutine.lastRunAt = Math.max(nextRoutine.lastRunAt, card.deliverAt > 0 ? card.deliverAt : now)
      nextRoutine.preparedForAt = 0
      await this.cancelReminder(nextRoutine.reminderId)
      nextRoutine.reminderId = nextRoutine.enabled ? await this.publishReminder(nextRoutine) : -1
      this.replaceRoutine(nextRoutine)
      await this.persistRoutines()
    }
    this.scheduleNextDeliveryTimer()
  }

  private scheduleNextDeliveryTimer(): void {
    if (this.deliveryTimer !== -1) {
      clearTimeout(this.deliveryTimer)
      this.deliveryTimer = -1
    }
    const now = Date.now()
    let earliest = 0
    for (let i = 0; i < dittoState.cards.length; i++) {
      const card = dittoState.cards[i]
      if (card.status === DittoCardStatus.SCHEDULED && card.deliverAt > now) {
        if (earliest === 0 || card.deliverAt < earliest) {
          earliest = card.deliverAt
        }
      }
    }
    if (earliest <= 0) {
      return
    }
    const delay = earliest - now
    if (delay > DAY_MS) {
      return
    }
    this.deliveryTimer = setTimeout((): void => {
      this.deliveryTimer = -1
      void this.promoteDueScheduledCards(Date.now(), true)
    }, Math.max(500, delay + 500))
  }

  // 倒计时前台精确定时器：确保应用处于前台或系统代理提醒未开通时，倒计时也能在到点当秒准时出卡并推送系统通知。
  private scheduleNextCountdownTimer(): void {
    if (this.countdownTimer !== -1) {
      clearTimeout(this.countdownTimer)
      this.countdownTimer = -1
    }
    const now = Date.now()
    let earliest = 0
    for (let i = 0; i < dittoState.routines.length; i++) {
      const routine = dittoState.routines[i]
      if (!routine.enabled || !isCountdownTrigger(routine.trigger) || routine.countdownTargetAt <= 0) {
        continue
      }
      if (routine.lastRunAt >= routine.countdownTargetAt) {
        continue
      }
      if (earliest === 0 || routine.countdownTargetAt < earliest) {
        earliest = routine.countdownTargetAt
      }
    }
    if (earliest <= 0) {
      return
    }
    const delay = earliest - now
    if (delay > DAY_MS) {
      return
    }
    this.countdownTimer = setTimeout((): void => {
      this.countdownTimer = -1
      void this.catchUp(DittoRunReason.REMINDER).finally((): void => {
        this.scheduleNextCountdownTimer()
      })
    }, Math.max(250, delay + 250))
  }

  findRoutine(id: string): DittoRoutine | null {
    for (let i = 0; i < dittoState.routines.length; i++) {
      if (dittoState.routines[i].id === id) {
        return dittoState.routines[i]
      }
    }
    return null
  }

  private cloneRoutine(routine: DittoRoutine): DittoRoutine {
    return this.normalizeRoutine(JSON.parse(JSON.stringify(routine)) as DittoRoutine)
  }

  private replaceRoutine(next: DittoRoutine): void {
    dittoState.routines = dittoState.routines.map((item: DittoRoutine): DittoRoutine => item.id === next.id ? next : item)
  }

  // ---------------------------------------------------------------------------
  // 卡片操作

  async markCardDone(id: string): Promise<void> {
    await this.updateCardStatus(id, DittoCardStatus.DONE)
  }

  // 「少推此类」：卡片收起，同时把对应关照项的频率放慢一档（最多 4 倍间隔）。
  async dismissCardFewer(id: string): Promise<number> {
    const card = dittoState.cards.find((item: DittoCard) => item.id === id)
    await this.updateCardStatus(id, DittoCardStatus.DISMISSED)
    if (card === undefined) {
      return 0
    }
    const routine = this.findRoutine(card.routineId)
    if (routine === null) {
      return 0
    }
    const next = this.cloneRoutine(routine)
    next.quietFactor = Math.min(4, Math.max(1, next.quietFactor) * 2)
    this.replaceRoutine(next)
    await this.persistRoutines()
    await this.syncWatchScheduling()
    return next.quietFactor
  }

  async restoreCard(id: string): Promise<void> {
    await this.updateCardStatus(id, DittoCardStatus.NEW)
  }

  async deleteCard(id: string): Promise<void> {
    const before = dittoState.cards.length
    dittoState.cards = dittoState.cards.filter((item: DittoCard) => item.id !== id)
    if (dittoState.cards.length !== before) {
      await this.persistCards()
    }
  }

  async clearArchivedCards(): Promise<void> {
    const before = dittoState.cards.length
    dittoState.cards = dittoState.cards.filter((item: DittoCard) =>
      item.status === DittoCardStatus.NEW || item.status === DittoCardStatus.SCHEDULED)
    if (dittoState.cards.length !== before) {
      await this.persistCards()
    }
  }

  private async updateCardStatus(id: string, status: string): Promise<void> {
    dittoState.cards = dittoState.cards.map((item: DittoCard): DittoCard => {
      if (item.id !== id) {
        return item
      }
      const next: DittoCard = {
        id: item.id,
        routineId: item.routineId,
        routineTitle: item.routineTitle,
        kind: item.kind,
        title: item.title,
        body: item.body,
        sources: item.sources,
        createdAt: item.createdAt,
        deliverAt: item.deliverAt,
        status: status,
        receiptId: item.receiptId
      }
      return next
    })
    this.trimCards()
    await this.persistCards()
    if (status === DittoCardStatus.DONE || status === DittoCardStatus.DISMISSED) {
      notificationManager.cancel(this.buildCardNotificationId(id)).catch((): void => {})
    }
  }

  private trimCards(): void {
    const active = dittoState.cards.filter((item: DittoCard) =>
      item.status === DittoCardStatus.NEW || item.status === DittoCardStatus.SCHEDULED)
    const archived = dittoState.cards.filter((item: DittoCard) =>
      item.status !== DittoCardStatus.NEW && item.status !== DittoCardStatus.SCHEDULED)
    archived.sort((a: DittoCard, b: DittoCard) => b.createdAt - a.createdAt)
    const next = active.concat(archived.slice(0, MAX_ARCHIVED_CARDS))
    next.sort((a: DittoCard, b: DittoCard) => b.createdAt - a.createdAt)
    dittoState.cards = next
  }

  // ---------------------------------------------------------------------------
  // 持续跟进（WATCH）：前台轻量定时巡检 + HarmonyOS WorkScheduler 后台巡检

  private isInQuietHours(now: number = Date.now()): boolean {
    if (!dittoState.settings.quietHoursEnabled) {
      return false
    }
    const date = new Date(now)
    const hour = date.getHours()
    const minute = date.getMinutes()
    return hour >= 23 || hour < 7 || (hour === 7 && minute < 30)
  }

  private getEffectiveWatchIntervalMs(routine: DittoRoutine): number {
    const minutes = normalizeWatchInterval(routine.watchIntervalMinutes)
    return minutes * MINUTE_MS * Math.max(1, routine.quietFactor)
  }

  private scheduleNextWatchTimer(): void {
    if (this.watchTimer !== -1) {
      clearTimeout(this.watchTimer)
      this.watchTimer = -1
    }
    if (!dittoState.settings.onboarded) {
      return
    }
    const now = Date.now()
    let earliest = 0
    for (let i = 0; i < dittoState.routines.length; i++) {
      const routine = dittoState.routines[i]
      if (!routine.enabled || routine.kind === DittoRoutineKind.SIMPLE_REMINDER || !isWatchTrigger(routine.trigger)) {
        continue
      }
      const intervalMs = this.getEffectiveWatchIntervalMs(routine)
      const nextAt = routine.lastRunAt > 0 ? routine.lastRunAt + intervalMs : now + 15000
      if (earliest === 0 || nextAt < earliest) {
        earliest = nextAt
      }
    }
    if (earliest <= 0) {
      return
    }
    const delay = Math.max(60 * 1000, Math.min(6 * HOUR_MS, earliest - now + 1000))
    this.watchTimer = setTimeout((): void => {
      this.watchTimer = -1
      void this.catchUp(DittoRunReason.WATCH).finally((): void => {
        this.scheduleNextWatchTimer()
      })
    }, delay)
  }

  async syncWatchScheduling(): Promise<void> {
    this.scheduleNextWatchTimer()
    const watchRoutines = dittoState.routines.filter((item: DittoRoutine) =>
      item.enabled && item.kind !== DittoRoutineKind.SIMPLE_REMINDER && isWatchTrigger(item.trigger))
    const prePrepareRoutines = dittoState.routines.filter((item: DittoRoutine) =>
      item.enabled && item.kind !== DittoRoutineKind.SIMPLE_REMINDER &&
      item.prePrepare && isScheduledTrigger(item.trigger))
    if (!dittoState.settings.onboarded || (watchRoutines.length === 0 && prePrepareRoutines.length === 0)) {
      if (this.registeredWatchCycleMs > 0 || dittoState.watchBackgroundActive) {
        try {
          const stopInfo: workScheduler.WorkInfo = {
            workId: DITTO_WATCH_WORK_ID,
            bundleName: DITTO_BUNDLE_NAME,
            abilityName: DITTO_WORK_SCHEDULER_ABILITY,
            networkType: workScheduler.NetworkType.NETWORK_TYPE_ANY,
            isRepeat: true,
            repeatCycleTime: Math.max(WATCH_MIN_SYSTEM_CYCLE_MS, this.registeredWatchCycleMs || 60 * MINUTE_MS),
            isPersisted: true
          }
          workScheduler.stopWork(stopInfo, false)
        } catch (_error) {
        }
      }
      this.registeredWatchCycleMs = 0
      dittoState.watchBackgroundActive = false
      return
    }
    let minIntervalMs = prePrepareRoutines.length > 0 ? PRE_PREPARE_BG_CYCLE_MS : 240 * MINUTE_MS
    for (let i = 0; i < watchRoutines.length; i++) {
      const candidate = this.getEffectiveWatchIntervalMs(watchRoutines[i])
      if (candidate < minIntervalMs) {
        minIntervalMs = candidate
      }
    }
    const cycleMs = Math.max(WATCH_MIN_SYSTEM_CYCLE_MS, minIntervalMs)
    if (dittoState.watchBackgroundActive && this.registeredWatchCycleMs === cycleMs) {
      return
    }
    const workInfo: workScheduler.WorkInfo = {
      workId: DITTO_WATCH_WORK_ID,
      bundleName: DITTO_BUNDLE_NAME,
      abilityName: DITTO_WORK_SCHEDULER_ABILITY,
      networkType: workScheduler.NetworkType.NETWORK_TYPE_ANY,
      isRepeat: true,
      repeatCycleTime: cycleMs,
      isPersisted: true
    }
    try {
      if (this.registeredWatchCycleMs > 0) {
        try {
          workScheduler.stopWork(workInfo, false)
        } catch (_stopErr) {
        }
      }
      workScheduler.startWork(workInfo)
      this.registeredWatchCycleMs = cycleMs
      dittoState.watchBackgroundActive = true
    } catch (error) {
      console.warn('DittoService', `syncWatchScheduling startWork failed: ${JSON.stringify(error)}`)
      dittoState.watchBackgroundActive = false
    }
  }

  // 供 DittoWorkSchedulerAbility 后台回调执行：在 2 分钟系统时间窗内安全完成到期巡检并即时推送系统通知。
  async runBackgroundWatchPatrol(context: common.Context): Promise<number> {
    try {
      await getPreferencesService().initialize(context)
      await getDatabaseService().initialize(context)
      await this.reloadFromStorage()
      const patrolPromise = this.catchUp(DittoRunReason.WATCH)
      const timeoutPromise = new Promise<number>((resolve: (value: number) => void): void => {
        setTimeout((): void => resolve(0), 95000)
      })
      return await Promise.race<number>([patrolPromise, timeoutPromise])
    } catch (error) {
      console.warn('DittoService', `runBackgroundWatchPatrol failed: ${JSON.stringify(error)}`)
      return 0
    }
  }

  private async updateWatchProgress(routineId: string, snapshot: string, newFingerprints: string[],
    alertedAt: number): Promise<void> {
    const current = this.findRoutine(routineId)
    if (current === null) {
      return
    }
    const next = this.cloneRoutine(current)
    if (snapshot.trim() !== '') {
      next.watchSnapshot = snapshot.trim().substring(0, 140)
    }
    if (newFingerprints.length > 0) {
      const merged: string[] = []
      for (let i = 0; i < newFingerprints.length; i++) {
        const fp = newFingerprints[i].trim()
        if (fp !== '' && !merged.includes(fp)) {
          merged.push(fp)
        }
      }
      for (let i = 0; i < next.seenFingerprints.length && merged.length < MAX_WATCH_FINGERPRINTS; i++) {
        const fp = next.seenFingerprints[i]
        if (!merged.includes(fp)) {
          merged.push(fp)
        }
      }
      next.seenFingerprints = merged.slice(0, MAX_WATCH_FINGERPRINTS)
    }
    if (alertedAt > 0) {
      next.lastAlertAt = alertedAt
    }
    this.replaceRoutine(next)
    await this.persistRoutines()
  }

  // ---------------------------------------------------------------------------
  // 调度

  scheduleCatchUp(reason: DittoRunReason, delayMs: number): void {
    if (this.catchUpTimer !== -1) {
      clearTimeout(this.catchUpTimer)
    }
    this.catchUpTimer = setTimeout((): void => {
      this.catchUpTimer = -1
      void this.catchUp(reason)
    }, Math.max(0, delayMs))
  }

  async catchUp(reason: DittoRunReason): Promise<number> {
    await this.ensureLoaded()
    const now = Date.now()
    // 先把已到点的提前备稿成品转正为可见卡片（0 延迟直送），再检查常规到期与需要提前备稿/动态更新的关照项。
    const promoted = await this.promoteDueScheduledCards(now, reason === DittoRunReason.WATCH)
    if (!dittoState.settings.onboarded || dittoState.running) {
      return promoted
    }
    if (reason === DittoRunReason.OPEN && now - dittoState.lastCatchUpAt < OPEN_CATCH_UP_THROTTLE_MS) {
      return promoted
    }
    const candidates = dittoState.routines.filter((item: DittoRoutine) => item.enabled)
    if (candidates.length === 0) {
      return promoted
    }
    dittoState.lastCatchUpAt = now
    let produced = promoted
    const knowledgeDocs = await this.listReadyKnowledgeDocs(candidates)
    for (let i = 0; i < candidates.length; i++) {
      const routine = this.findRoutine(candidates[i].id)
      if (routine === null) {
        continue
      }
      if (this.isDue(routine, reason, now, knowledgeDocs)) {
        const outcome = await this.runRoutineQueued(routine, reason, 0)
        if (outcome === DittoRunOutcome.CARD) {
          produced++
        }
        if (outcome === DittoRunOutcome.BUDGET) {
          break
        }
        continue
      }
      // 打开应用、点开提醒或后台延迟巡检唤醒时，为即将到来的定时任务提前静默备稿，并在届前按最新动态持续更新草稿。
      if (reason === DittoRunReason.OPEN || reason === DittoRunReason.REMINDER || reason === DittoRunReason.WATCH) {
        const targetAt = this.getPrePrepareTargetAt(routine, now)
        if (targetAt > 0) {
          const outcome = await this.runRoutineQueued(routine, DittoRunReason.PRE_PREPARE, targetAt)
          if (outcome === DittoRunOutcome.BUDGET) {
            break
          }
        }
      }
    }
    if (reason === DittoRunReason.MANUAL && produced === 0 && dittoState.lastRunMessage === '') {
      dittoState.lastRunMessage = isChineseAppLanguage() ? '本次未生成新卡片，可在「管理 → 回执」查看原因' :
        'No card generated this time — check Receipts for details'
    }
    return produced
  }

  private getLatestPrePrepareAttemptAt(routineId: string): number {
    for (let i = 0; i < dittoState.receipts.length; i++) {
      const receipt = dittoState.receipts[i]
      if (receipt.routineId === routineId && receipt.reason === DittoRunReason.PRE_PREPARE) {
        return receipt.finishedAt > 0 ? receipt.finishedAt : receipt.startedAt
      }
    }
    return 0
  }

  // 若定时关照处于提前备稿窗口（距下次推送 ≤ 14 小时）：
  // 1) 尚未备稿：立即起草初稿（若此前判定需实时数据，则在临近推送最后 90 分钟内每 30 分钟复核一次）；
  // 2) 已有备稿：并非一锤定音，距上次备稿/复核满 2 小时（最后 90 分钟内满 30 分钟）即重新采源交由模型按需更新。
  private getPrePrepareTargetAt(routine: DittoRoutine, now: number): number {
    if (routine.kind === DittoRoutineKind.SIMPLE_REMINDER ||
      !routine.enabled || !routine.prePrepare || !isScheduledTrigger(routine.trigger)) {
      return 0
    }
    const nextDue = getDittoNextRunAt(routine, now)
    if (nextDue > 0 && nextDue <= now) {
      return 0
    }
    const upcoming = getDittoUpcomingScheduledAt(routine, now)
    if (upcoming <= now || upcoming - now > PRE_PREPARE_LEAD_MS) {
      return 0
    }
    const remaining = upcoming - now
    const existing = this.getPreparedCardForRoutine(routine.id)
    if (existing !== null && existing.deliverAt === upcoming) {
      const refreshInterval = remaining <= PRE_PREPARE_FINAL_WINDOW_MS ?
        PRE_PREPARE_FINAL_REFRESH_MS : PRE_PREPARE_REFRESH_INTERVAL_MS
      return (now - existing.createdAt >= refreshInterval) ? upcoming : 0
    }
    if (routine.preparedForAt !== upcoming) {
      return upcoming
    }
    if (remaining <= PRE_PREPARE_FINAL_WINDOW_MS) {
      const lastAttempt = this.getLatestPrePrepareAttemptAt(routine.id)
      if (lastAttempt === 0 || now - lastAttempt >= PRE_PREPARE_FINAL_REFRESH_MS) {
        return upcoming
      }
    }
    return 0
  }

  async runRoutineNow(id: string): Promise<string> {
    await this.ensureLoaded()
    const routine = this.findRoutine(id)
    if (routine === null) {
      return DittoRunOutcome.SKIPPED
    }
    return await this.runRoutineQueued(routine, DittoRunReason.SINGLE, 0)
  }

  private isDue(routine: DittoRoutine, reason: DittoRunReason, now: number, knowledgeDocs: KnowledgeDocument[]): boolean {
    // 用户主动点「立即整理」时，AI 关照立刻执行；简单提醒只按设定时间触发，不因「立即整理」提前误响。
    if (reason === DittoRunReason.MANUAL) {
      if (routine.kind === DittoRoutineKind.SIMPLE_REMINDER) {
        const nextAt = getDittoNextRunAt(routine, now)
        return nextAt > 0 && nextAt <= now
      }
      return true
    }
    switch (routine.trigger) {
      case DittoTriggerKind.ONCE:
      case DittoTriggerKind.DAILY:
      case DittoTriggerKind.WORKDAYS:
      case DittoTriggerKind.WEEKLY:
      case DittoTriggerKind.MONTHLY: {
        if (reason === DittoRunReason.WATCH) {
          return false
        }
        const nextAt = getDittoNextRunAt(routine, now)
        return nextAt > 0 && nextAt <= now
      }
      case DittoTriggerKind.COUNTDOWN: {
        if (reason === DittoRunReason.KNOWLEDGE) {
          return false
        }
        const nextAt = getDittoNextRunAt(routine, now)
        return nextAt > 0 && nextAt <= now
      }
      case DittoTriggerKind.WATCH: {
        if (reason === DittoRunReason.KNOWLEDGE) {
          return false
        }
        if (routine.lastRunAt <= 0) {
          return true
        }
        const minInterval = this.getEffectiveWatchIntervalMs(routine)
        return now - routine.lastRunAt >= minInterval
      }
      case DittoTriggerKind.ON_OPEN: {
        if (reason === DittoRunReason.KNOWLEDGE || reason === DittoRunReason.WATCH) {
          return false
        }
        if (routine.lastRunAt <= 0) {
          return true
        }
        const minInterval = ON_OPEN_MIN_INTERVAL_MS * Math.max(1, routine.quietFactor)
        return now - routine.lastRunAt >= minInterval
      }
      case DittoTriggerKind.ON_KNOWLEDGE: {
        if (reason === DittoRunReason.WATCH) {
          return false
        }
        const baseline = routine.lastRunAt > 0 ? routine.lastRunAt : routine.createdAt
        return knowledgeDocs.some((doc: KnowledgeDocument) => doc.createdAt > baseline)
      }
      default:
        return false
    }
  }

  private async listReadyKnowledgeDocs(routines: DittoRoutine[]): Promise<KnowledgeDocument[]> {
    const needsKnowledge = routines.some((item: DittoRoutine) =>
      item.trigger === DittoTriggerKind.ON_KNOWLEDGE || item.capabilities.includes(DittoCapability.KNOWLEDGE))
    if (!needsKnowledge) {
      return []
    }
    try {
      const docs = await getKnowledgeDocumentService().listDocuments()
      return docs.filter((doc: KnowledgeDocument) => doc.status === 'ready' || doc.chunkCount > 0)
    } catch (_error) {
      return []
    }
  }

  private runRoutineQueued(routine: DittoRoutine, reason: DittoRunReason, prePrepareForAt: number = 0): Promise<string> {
    let resolveOutcome: (value: string) => void = (_value: string): void => {}
    const result = new Promise<string>((resolve: (value: string) => void): void => {
      resolveOutcome = resolve
    })
    this.runChain = this.runChain.then(async (): Promise<void> => {
      let outcome: string = DittoRunOutcome.FAILED
      try {
        outcome = await this.runRoutine(routine, reason, prePrepareForAt)
      } catch (_error) {
        outcome = DittoRunOutcome.FAILED
      }
      resolveOutcome(outcome)
    })
    return result
  }

  // ---------------------------------------------------------------------------
  // 单次运行：收集授权范围内的素材 → 模型生成一张卡片 → 记录回执

  private async runRoutine(routine: DittoRoutine, reason: DittoRunReason, prePrepareForAt: number = 0): Promise<string> {
    const zh = isChineseAppLanguage()
    const isPrePrepare = reason === DittoRunReason.PRE_PREPARE && prePrepareForAt > 0
    const receipt: DittoReceipt = {
      id: createDittoId('rc'),
      routineId: routine.id,
      routineTitle: routine.title,
      reason: reason,
      startedAt: Date.now(),
      finishedAt: 0,
      accessed: [],
      modelLabel: '',
      promptTokens: 0,
      completionTokens: 0,
      totalTokens: 0,
      outcome: DittoRunOutcome.SKIPPED,
      note: ''
    }

    // 简单提醒与倒计时：零模型、零 Token，直接生成提醒卡片，不受 Token 预算限制。
    if (routine.kind === DittoRoutineKind.SIMPLE_REMINDER) {
      const isCountdown = isCountdownTrigger(routine.trigger)
      const hadSystemReminder = routine.reminderId >= 0
      const noteBody = routine.instruction.trim() !== '' ? routine.instruction.trim() :
        (isCountdown ?
          (zh ? `${normalizeCountdownMinutes(routine.countdownMinutes)} 分钟倒计时已结束。` :
            `Your ${normalizeCountdownMinutes(routine.countdownMinutes)}-minute countdown finished.`) :
          (zh ? `已到你设定的提醒时间（${describeDittoTrigger(routine.trigger, routine.hour, routine.minute, routine.weekday, true, routine.dayOfMonth, routine.onceDate)}）。` :
            `Time for your scheduled reminder (${describeDittoTrigger(routine.trigger, routine.hour, routine.minute, routine.weekday, false, routine.dayOfMonth, routine.onceDate)}).`))
      const reminderCard: DittoCard = {
        id: createDittoId('cd'),
        routineId: routine.id,
        routineTitle: isCountdown ? (zh ? '倒计时' : 'Countdown') : (zh ? '简单提醒' : 'Reminder'),
        kind: DittoCardKind.REMINDER,
        title: routine.title,
        body: noteBody,
        sources: [],
        createdAt: Date.now(),
        deliverAt: 0,
        status: DittoCardStatus.NEW,
        receiptId: receipt.id
      }
      dittoState.cards = [reminderCard].concat(dittoState.cards)
      this.trimCards()
      await this.persistCards()
      receipt.modelLabel = isCountdown ?
        (zh ? '本地倒计时（零模型消耗）' : 'Local countdown (0 tokens)') :
        (zh ? '本地简单提醒（零模型消耗）' : 'Local reminder (0 tokens)')
      receipt.outcome = DittoRunOutcome.CARD
      receipt.note = reminderCard.title
      await this.finishReceipt(receipt, routine, true)
      if (routine.trigger === DittoTriggerKind.ONCE || isCountdown) {
        await this.deleteRoutine(routine.id)
      }
      // 系统代理提醒已生效时，系统到点已弹出过通知；进入 App 追赶只安静落卡到桌面，不再重复推送第二遍通知。
      if (!hadSystemReminder && !dittoState.deskVisible) {
        await this.publishCardNotification(reminderCard, routine)
      }
      return receipt.outcome
    }

    if (this.isBudgetExhausted()) {
      receipt.outcome = DittoRunOutcome.BUDGET
      receipt.note = zh ? '今日 Token 预算已用完，Ditto 已休眠' : 'Daily token budget reached. Ditto is resting.'
      await this.finishReceipt(receipt, routine, false)
      dittoState.lastRunMessage = receipt.note
      return receipt.outcome
    }

    dittoState.running = true
    dittoState.runningTitle = routine.title
    const isExplicitManual = reason === DittoRunReason.MANUAL || reason === DittoRunReason.SINGLE
    const isWatch = isWatchTrigger(routine.trigger)
    try {
      const gathered = await this.gatherContext(routine, zh, isExplicitManual || isPrePrepare)
      receipt.accessed = gathered.accessed
      if (!gathered.hasMaterial) {
        receipt.outcome = DittoRunOutcome.SKIPPED
        receipt.note = gathered.emptyReason !== '' ? gathered.emptyReason :
          (zh ? '授权范围内暂无可用素材，本次未调用模型' : 'No material available in the allowed sources; no model call made.')
        await this.finishReceipt(receipt, routine, !isExplicitManual && !isPrePrepare)
        if (isExplicitManual) {
          dittoState.lastRunMessage = receipt.note
        }
        return receipt.outcome
      }

      const target = await this.resolveModelTarget()
      if (target === null) {
        receipt.outcome = DittoRunOutcome.FAILED
        receipt.note = zh ? '未配置可用模型，请在「设置 → 默认模型」中指定 Ditto 模型' :
          'No model available. Set a Ditto model in Settings → Default Models.'
        await this.finishReceipt(receipt, routine, false)
        dittoState.lastRunMessage = receipt.note
        return receipt.outcome
      }
      receipt.modelLabel = target.label

      // 持续跟进模式（WATCH）：每次巡检直接由模型结合上次状态快照与最新素材判定是否值得立即提醒
      if (isWatch) {
        const watchMessages: RequestMessage[] = [
          new RequestMessage('system', this.buildWatchSystemPrompt(zh, isExplicitManual)),
          new RequestMessage('user', this.buildWatchUserPrompt(routine, gathered, zh))
        ]
        const watchResult = await this.sendWithRetry(target, watchMessages, routine.maxOutputTokens, 0.3)
        this.applyUsage(receipt, watchResult)
        if (!watchResult.success) {
          receipt.outcome = DittoRunOutcome.FAILED
          receipt.note = watchResult.errorMessage.substring(0, 160)
          await this.finishReceipt(receipt, routine, false)
          dittoState.lastRunMessage = receipt.note
          return receipt.outcome
        }
        const evaluated = this.parseWatchEvaluation(watchResult.content, routine, isExplicitManual)
        if (!evaluated.shouldAlert) {
          await this.updateWatchProgress(routine.id, evaluated.snapshot, gathered.fingerprints, 0)
          receipt.outcome = DittoRunOutcome.SKIPPED
          receipt.note = evaluated.snapshot !== '' ?
            (zh ? `巡检完成，暂无重大变动：${evaluated.snapshot}` : `Patrol quiet: ${evaluated.snapshot}`) :
            (zh ? '巡检完成，暂无达到提醒门槛的重大动态' : 'Patrol complete: no significant change.')
          await this.finishReceipt(receipt, routine, true)
          return receipt.outcome
        }
        const watchCard: DittoCard = {
          id: createDittoId('cd'),
          routineId: routine.id,
          routineTitle: routine.title,
          kind: DittoCardKind.FOLLOW_UP,
          title: evaluated.title !== '' ? evaluated.title : routine.title,
          body: evaluated.body,
          sources: gathered.sources.slice(0, 8),
          createdAt: Date.now(),
          deliverAt: 0,
          status: DittoCardStatus.NEW,
          receiptId: receipt.id
        }
        dittoState.cards = [watchCard].concat(dittoState.cards)
        this.trimCards()
        await this.persistCards()
        const alertTs = isExplicitManual ? 0 : Date.now()
        await this.updateWatchProgress(routine.id, evaluated.snapshot !== '' ? evaluated.snapshot : watchCard.title,
          gathered.fingerprints, alertTs)
        const quietSuppressed = !isExplicitManual && this.isInQuietHours()
        receipt.outcome = DittoRunOutcome.CARD
        receipt.note = quietSuppressed ?
          (zh ? `夜间静默已放桌面：${watchCard.title}` : `Quiet hours (on Desk): ${watchCard.title}`) :
          watchCard.title
        await this.finishReceipt(receipt, routine, true)
        if (!quietSuppressed && (!dittoState.deskVisible || reason === DittoRunReason.WATCH)) {
          await this.publishCardNotification(watchCard, routine)
        }
        return receipt.outcome
      }

      const preparedCandidate = isPrePrepare ? this.getPreparedCardForRoutine(routine.id) : null
      const existingDraft = (preparedCandidate !== null && preparedCandidate.deliverAt === prePrepareForAt) ?
        preparedCandidate : null

      const messages: RequestMessage[] = [
        new RequestMessage('system',
          this.buildCardSystemPrompt(zh, isExplicitManual, prePrepareForAt, existingDraft !== null)),
        new RequestMessage('user',
          this.buildCardUserPrompt(routine, gathered, zh, prePrepareForAt, existingDraft))
      ]
      const result = await this.sendWithRetry(target, messages, routine.maxOutputTokens, 0.4)
      this.applyUsage(receipt, result)
      if (!result.success) {
        receipt.outcome = DittoRunOutcome.FAILED
        receipt.note = result.errorMessage.substring(0, 160)
        await this.finishReceipt(receipt, routine, false)
        dittoState.lastRunMessage = receipt.note
        return receipt.outcome
      }

      const cleanedRaw = result.content.replace(/<think>[\s\S]*?<\/think>/g, '').trim()
      const cleanedUpper = cleanedRaw.toUpperCase()
      if (isPrePrepare && existingDraft !== null &&
        (cleanedUpper === 'KEEP_DRAFT' || cleanedUpper === 'CANNOT_PRE_PREPARE')) {
        const checkedAt = Date.now()
        dittoState.cards = dittoState.cards.map((item: DittoCard): DittoCard => {
          if (item.id !== existingDraft.id) {
            return item
          }
          const refreshed: DittoCard = {
            id: item.id,
            routineId: item.routineId,
            routineTitle: item.routineTitle,
            kind: item.kind,
            title: item.title,
            body: item.body,
            sources: item.sources,
            createdAt: checkedAt,
            deliverAt: item.deliverAt,
            status: item.status,
            receiptId: item.receiptId
          }
          return refreshed
        })
        await this.persistCards()
        const deliveryLabel = formatDittoDeliveryLabel(prePrepareForAt, zh)
        receipt.outcome = DittoRunOutcome.SKIPPED
        receipt.note = zh ? `已复核最新素材，当前备稿仍是最新（将于 ${deliveryLabel} 推送）` :
          `Draft re-checked and still current for ${deliveryLabel}.`
        await this.finishReceipt(receipt, routine, false)
        return receipt.outcome
      }
      if (isPrePrepare && existingDraft === null && cleanedUpper === 'CANNOT_PRE_PREPARE') {
        receipt.outcome = DittoRunOutcome.SKIPPED
        receipt.note = zh ? '任务依赖届时实时数据，已改为到点提醒你打开 XCube 现做' :
          'Needs real-time data at delivery time — will notify you to open XCube on time.'
        await this.markPrePrepareAttempted(routine.id, prePrepareForAt, null, true)
        await this.finishReceipt(receipt, routine, false)
        return receipt.outcome
      }

      const card = this.parseCard(result.content, routine, gathered, receipt.id, isExplicitManual)
      if (card === null) {
        receipt.outcome = DittoRunOutcome.SKIPPED
        receipt.note = zh ? '模型未返回有效卡片内容' : 'Model returned no card content.'
        await this.finishReceipt(receipt, routine, !isPrePrepare)
        if (isExplicitManual) {
          dittoState.lastRunMessage = receipt.note
        }
        return receipt.outcome
      }

      if (isPrePrepare) {
        // 提前备稿成品：先存为 SCHEDULED，不立即打扰；同步更新到点系统提醒为最新成品标题和摘要。
        card.status = DittoCardStatus.SCHEDULED
        card.deliverAt = prePrepareForAt
        await this.removeScheduledCardsForRoutine(routine.id)
        dittoState.cards = [card].concat(dittoState.cards)
        this.trimCards()
        await this.persistCards()
        await this.markPrePrepareAttempted(routine.id, prePrepareForAt, card, false)
        this.scheduleNextDeliveryTimer()
        const deliveryLabel = formatDittoDeliveryLabel(prePrepareForAt, zh)
        receipt.outcome = DittoRunOutcome.CARD
        receipt.note = existingDraft !== null ?
          (zh ? `已根据最新动态更新备稿，将于 ${deliveryLabel} 推送：${card.title}` :
            `Refreshed pre-prepared draft for ${deliveryLabel}: ${card.title}`) :
          (zh ? `已提前备好初稿，将于 ${deliveryLabel} 推送（届前有新动态将自动更新）：${card.title}` :
            `Pre-prepared initial draft for ${deliveryLabel} (will refresh before delivery): ${card.title}`)
        await this.finishReceipt(receipt, routine, false)
        return receipt.outcome
      }

      dittoState.cards = [card].concat(dittoState.cards)
      this.trimCards()
      await this.persistCards()
      receipt.outcome = DittoRunOutcome.CARD
      receipt.note = card.title
      await this.finishReceipt(receipt, routine, true)
      const hadScheduledSystemReminder = routine.reminderId >= 0 && isScheduledTrigger(routine.trigger)
      if (!dittoState.deskVisible &&
        !(hadScheduledSystemReminder && (reason === DittoRunReason.OPEN || reason === DittoRunReason.REMINDER))) {
        await this.publishCardNotification(card, routine)
      }
      return receipt.outcome
    } finally {
      dittoState.running = false
      dittoState.runningTitle = ''
    }
  }

  private async markPrePrepareAttempted(routineId: string, targetAt: number, preparedCard: DittoCard | null,
    realtimeFallback: boolean): Promise<void> {
    const current = this.findRoutine(routineId)
    if (current === null) {
      return
    }
    const next = this.cloneRoutine(current)
    next.preparedForAt = targetAt
    if (next.enabled && next.remind && dittoState.settings.remindersEnabled) {
      await this.cancelReminder(next.reminderId)
      next.reminderId = await this.publishReminder(next, preparedCard, realtimeFallback)
    }
    this.replaceRoutine(next)
    await this.persistRoutines()
  }

  private applyUsage(receipt: DittoReceipt, result: AIApiResult): void {
    const usage = result.usage
    if (usage === null) {
      // 未返回用量的服务商按字符粗估，确保预算熔断仍然生效。
      const estimated = Math.ceil((result.content.length + 1800) / 2)
      receipt.totalTokens += estimated
      receipt.completionTokens += Math.ceil(result.content.length / 2)
      return
    }
    const prompt = usage.prompt_tokens ?? 0
    const completion = usage.completion_tokens ?? 0
    receipt.promptTokens += prompt
    receipt.completionTokens += completion
    receipt.totalTokens += usage.total_tokens ?? (prompt + completion)
  }

  private async finishReceipt(receipt: DittoReceipt, routine: DittoRoutine, advance: boolean): Promise<void> {
    receipt.finishedAt = Date.now()
    dittoState.receipts = [receipt].concat(dittoState.receipts).slice(0, MAX_RECEIPTS)
    await this.persistReceipts()
    if (advance) {
      const current = this.findRoutine(routine.id)
      if (current !== null) {
        const next = this.cloneRoutine(current)
        next.lastRunAt = receipt.startedAt
        this.replaceRoutine(next)
        await this.persistRoutines()
      }
    }
  }

  private formatTodayDate(zh: boolean): string {
    const now = new Date()
    const y = now.getFullYear()
    const m = now.getMonth() + 1
    const d = now.getDate()
    return zh ? `${y}年${m}月${d}日` : `${y}-${pad2(m)}-${pad2(d)}`
  }

  private buildWebQueries(routine: DittoRoutine, zh: boolean): string[] {
    const today = this.formatTodayDate(zh)
    const rawBase = (routine.searchQuery.trim() !== '' ? routine.searchQuery : routine.instruction).trim()
    const cleanedBase = rawBase
      .replace(/^(请|帮我|麻烦|每次打开|每天|每周|早上|上午|下午|晚上|盯紧|盯盘|盯着|持续跟进|持续关注|实时关注|监控|监测|汇总|总结|整理|查看|看看)\s*/g, '')
      .replace(/[，。！？、；：]+/g, ' ')
      .replace(/\s+/g, ' ')
      .trim()
      .substring(0, 48)
    const base = cleanedBase !== '' ? cleanedBase : (zh ? '今日要闻 重要新闻' : 'top world news today')
    const lower = `${routine.title} ${routine.instruction} ${base}`.toLowerCase()
    const isNewsLike = isWatchTrigger(routine.trigger) || lower.includes('新闻') || lower.includes('要闻') || lower.includes('动态') ||
      lower.includes('简报') || lower.includes('头条') || lower.includes('热搜') ||
      lower.includes('news') || lower.includes('briefing') || lower.includes('headline')
    const hasYear = /\b20\d{2}\b/.test(base)
    const queries: string[] = []
    if (isNewsLike) {
      queries.push(hasYear ? base : `${today} ${base}`)
      const isGeneralNews = (lower.includes('重要新闻') || lower.includes('要闻') || lower.includes('头条') ||
        lower.includes('top news') || lower.includes('headlines')) &&
        !lower.includes('鸿蒙') && !lower.includes('ai') && !lower.includes('股票')
      if (isGeneralNews) {
        queries.push(zh ? `${today} 今日国内外重要新闻 国际 科技 财经` : `${today} major global tech business news`)
      } else {
        queries.push(zh ? `${today} ${base} 最新进展 详情` : `${today} ${base} latest updates`)
      }
    } else {
      queries.push(base)
      if (!hasYear) {
        queries.push(`${today} ${base}`)
      }
    }
    const deduped: string[] = []
    for (let i = 0; i < queries.length; i++) {
      const q = queries[i].trim()
      if (q !== '' && !deduped.includes(q)) {
        deduped.push(q)
      }
    }
    return deduped.slice(0, 2)
  }

  private async fetchArticleExcerpt(url: string, runtime: SearchRuntimeConfigSnapshot): Promise<string> {
    const lower = url.toLowerCase()
    if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
      return ''
    }
    if (lower.endsWith('.pdf') || lower.endsWith('.mp4') || lower.endsWith('.zip') || lower.endsWith('.png') ||
      lower.endsWith('.jpg')) {
      return ''
    }
    try {
      const fetched = await getWebSearchService().fetchUrlContent(url, { runtimeConfig: runtime })
      if (!fetched.success || fetched.content.trim() === '') {
        return ''
      }
      return fetched.content.replace(/\s+/g, ' ').trim().substring(0, WEB_ARTICLE_EXCERPT_LIMIT)
    } catch (_error) {
      return ''
    }
  }

  private async gatherContext(routine: DittoRoutine, zh: boolean,
    isExplicitManual: boolean): Promise<DittoGatheredContext> {
    const context = new DittoGatheredContext()
    const sections: string[] = []
    const emptyReasons: string[] = []

    if (routine.capabilities.includes(DittoCapability.WEB)) {
      const webSearch = getWebSearchService()
      webSearch.resetSearchResultDedup()
      let runtime = await webSearch.getRuntimeConfigSnapshot()
      // 用户已在该关照项上显式授权「公开联网检索」，即使全局聊天搜索开关未打开也应允许使用本地引擎检索。
      if (!runtime.enabled) {
        runtime.enabled = true
      }
      const queries = this.buildWebQueries(routine, zh)
      const collectedRefs: DittoSource[] = []
      const seenUrls: Set<string> = new Set<string>()
      const searchBlocks: string[] = []
      let lastSearchError: string = ''

      for (let qIdx = 0; qIdx < queries.length; qIdx++) {
        const q = queries[qIdx]
        context.accessed.push((zh ? '联网检索：' : 'Web search: ') + q)
        try {
          const result = await webSearch.search(q, { runtimeConfig: runtime })
          if (result.success && result.contentForAI.trim() !== '') {
            searchBlocks.push(`### ${zh ? '检索词' : 'Query'}：${q}\n${result.contentForAI.substring(0, WEB_SEARCH_SNIPPET_LIMIT)}`)
            context.hasMaterial = true
            for (let rIdx = 0; rIdx < result.references.length; rIdx++) {
              const ref = result.references[rIdx]
              if (ref.url !== '' && !seenUrls.has(ref.url)) {
                seenUrls.add(ref.url)
                collectedRefs.push({ kind: DittoCapability.WEB, title: ref.title, ref: ref.url })
              }
            }
          } else if (result.errorMessage.trim() !== '') {
            lastSearchError = result.errorMessage.trim()
          }
        } catch (_error) {
          lastSearchError = zh ? '网络请求异常' : 'Network error'
        }
      }

      if (searchBlocks.length > 0) {
        sections.push(`## ${zh ? '公开检索结果（多维检索）' : 'Web search results'}\n${searchBlocks.join('\n\n')}`)
        // 并行抓取前几篇核心报道的正文，而不只看搜索标题和一行摘要。
        const pagesToFetch = collectedRefs.slice(0, WEB_MAX_FETCH_PAGES)
        const fetchPromises: Promise<string>[] = []
        for (let i = 0; i < pagesToFetch.length; i++) {
          fetchPromises.push(this.fetchArticleExcerpt(pagesToFetch[i].ref, runtime))
        }
        const excerpts = await Promise.all(fetchPromises)
        const articleBlocks: string[] = []
        for (let i = 0; i < pagesToFetch.length; i++) {
          const excerpt = excerpts[i]
          if (excerpt !== '') {
            context.accessed.push((zh ? '阅读正文：' : 'Read article: ') + pagesToFetch[i].title)
            articleBlocks.push(`### [${i + 1}] ${pagesToFetch[i].title}\nURL: ${pagesToFetch[i].ref}\n${excerpt}`)
          }
        }
        if (articleBlocks.length > 0) {
          sections.push(`## ${zh ? '已抓取的网页正文节选' : 'Fetched article excerpts'}\n${articleBlocks.join('\n\n')}`)
        }
        for (let i = 0; i < Math.min(collectedRefs.length, 8); i++) {
          context.sources.push(collectedRefs[i])
        }
      } else {
        emptyReasons.push(zh ?
          (lastSearchError !== '' ? `联网检索未返回结果（${lastSearchError}）` : '联网检索未返回结果，请检查网络或搜索引擎设置') :
          (lastSearchError !== '' ? `Web search returned nothing (${lastSearchError})` : 'Web search returned no results'))
      }
    }

    if (routine.capabilities.includes(DittoCapability.EMAIL)) {
      try {
        const emailService = getEmailService()
        await emailService.loadConfig()
        if (!emailService.isConfigured()) {
          emptyReasons.push(zh ? '尚未绑定邮箱账号，请先在「设置 → 工具中心 → 邮箱」中完成配置' :
            'No email account connected. Configure one in Settings → Tools → Email first.')
        } else {
          const emails: EmailMessageDetail[] = await emailService.listRecentMessageDetails(7, 10)
          if (emails.length > 0) {
            const unreadCount = emails.filter((mail: EmailMessageDetail) => mail.unread).length
            context.accessed.push(zh ?
              `只读获取最新 ${emails.length} 封邮件（含 ${unreadCount} 封未读）` :
              `Read ${emails.length} latest emails (${unreadCount} unread)`)
            const mailBlocks: string[] = []
            for (let i = 0; i < emails.length; i++) {
              const mail = emails[i]
              const subject = mail.subject.trim() !== '' ? mail.subject.trim() : (zh ? '（无主题）' : '(No subject)')
              const statusTag = mail.unread ? (zh ? '[未读]' : '[Unread]') : (zh ? '[已读]' : '[Read]')
              const bodySnippet = mail.bodyText.replace(/\s+/g, ' ').trim().substring(0, 900)
              const attachNames = mail.attachments
                .map(att => att.name.trim())
                .filter(name => name !== '')
              const lines: string[] = [
                `### ${i + 1}. ${statusTag} ${subject}`,
                `${zh ? '发件人' : 'From'}: ${mail.from || '-'}`,
                `${zh ? '时间' : 'Date'}: ${mail.date || '-'}`
              ]
              if (attachNames.length > 0) {
                lines.push(`${zh ? '附件' : 'Attachments'}: ${attachNames.join(', ')}`)
              }
              if (bodySnippet !== '') {
                lines.push(`${zh ? '正文摘要' : 'Body'}: ${bodySnippet}`)
              }
              mailBlocks.push(lines.join('\n'))
              if (i < 6) {
                context.sources.push({
                  kind: DittoCapability.EMAIL,
                  title: subject,
                  ref: mail.uid
                })
              }
            }
            sections.push(`## ${zh ? '最新邮件（只读，未修改已读状态）' : 'Latest emails (read-only)'}\n${mailBlocks.join('\n\n')}`)
            context.hasMaterial = true
          } else {
            emptyReasons.push(zh ? '收件箱暂无最新邮件' : 'No recent emails found in inbox')
          }
        }
      } catch (error) {
        const msg = error instanceof Error && error.message.trim() !== '' ? error.message.trim().substring(0, 80) : ''
        emptyReasons.push(zh ? `读取最新邮件失败${msg !== '' ? `：${msg}` : ''}` :
          `Failed to fetch latest emails${msg !== '' ? `: ${msg}` : ''}`)
      }
    }

    if (routine.capabilities.includes(DittoCapability.CALENDAR)) {
      try {
        const result = await getCalendarWriteService().readSchedule({
          daysBefore: 0,
          daysAfter: 7,
          limit: 30,
          includeDescription: true,
          includeLocation: true
        })
        const events: ReadScheduleEvent[] = result.events
        if (events.length > 0) {
          context.accessed.push(zh ?
            `只读获取未来 7 天共 ${events.length} 条日程` :
            `Read ${events.length} calendar events for the next 7 days`)
          const eventLines: string[] = []
          for (let i = 0; i < events.length; i++) {
            const ev = events[i]
            const start = new Date(ev.startTime)
            const end = new Date(ev.endTime)
            const weekdayNum = start.getDay() === 0 ? 7 : start.getDay()
            const datePart = `${start.getFullYear()}-${pad2(start.getMonth() + 1)}-${pad2(start.getDate())} (${getDittoWeekdayLabel(weekdayNum, zh)})`
            const timePart = ev.allDay ? (zh ? '全天' : 'All day') :
              `${pad2(start.getHours())}:${pad2(start.getMinutes())}-${pad2(end.getHours())}:${pad2(end.getMinutes())}`
            const parts: string[] = [`- ${datePart} ${timePart} · ${ev.title}`]
            if (ev.location !== undefined && ev.location.trim() !== '') {
              parts.push(`${zh ? '地点' : 'Location'}: ${ev.location.trim()}`)
            }
            if (ev.calendarName.trim() !== '') {
              parts.push(`${zh ? '日历' : 'Calendar'}: ${ev.calendarName.trim()}`)
            }
            if (ev.description !== undefined && ev.description.trim() !== '') {
              parts.push(`${zh ? '备注' : 'Note'}: ${ev.description.replace(/\s+/g, ' ').trim().substring(0, 260)}`)
            }
            eventLines.push(parts.join(' | '))
            if (i < 6) {
              context.sources.push({
                kind: DittoCapability.CALENDAR,
                title: ev.title,
                ref: `${ev.id ?? i}`
              })
            }
          }
          sections.push(`## ${zh ? '今天及未来 7 天系统日历日程（只读）' : 'Upcoming 7-day calendar schedule (read-only)'}\n${eventLines.join('\n')}`)
          context.hasMaterial = true
        } else {
          context.accessed.push(zh ? '只读检查未来 7 天日程（暂无安排）' : 'Checked next 7 days calendar (no events)')
          sections.push(`## ${zh ? '今天及未来 7 天系统日历日程（只读）' : 'Upcoming 7-day calendar schedule (read-only)'}\n${zh ? '（未来 7 天暂无日历日程安排）' : '(No calendar events scheduled in the next 7 days)'}`)
          context.hasMaterial = true
        }
      } catch (error) {
        const msg = error instanceof Error && error.message.trim() !== '' ? error.message.trim().substring(0, 80) : ''
        emptyReasons.push(zh ? `读取系统日程失败${msg !== '' ? `：${msg}` : ''}` :
          `Failed to read calendar schedule${msg !== '' ? `: ${msg}` : ''}`)
      }
    }

    if (routine.attachedFiles.length > 0) {
      const perFileLimit = Math.max(1800, Math.floor(ATTACHED_FILE_CONTEXT_LIMIT * 2 / Math.max(1, routine.attachedFiles.length)))
      const fileBlocks: string[] = []
      for (let i = 0; i < routine.attachedFiles.length; i++) {
        const file = routine.attachedFiles[i]
        try {
          const text = await this.readAttachedFileText(file, Math.min(ATTACHED_FILE_CONTEXT_LIMIT, perFileLimit))
          if (text !== '') {
            const srcLabel = file.source === 'knowledge' ? (zh ? '知识库' : 'Knowledge') : (zh ? '本机' : 'Local')
            context.accessed.push((zh ? `授权文件（${srcLabel}）：` : `Authorized file (${srcLabel}): `) + file.name)
            fileBlocks.push(`### ${file.name} (${srcLabel})\n${text}`)
            context.sources.push({ kind: DittoCapability.KNOWLEDGE, title: file.name, ref: file.ref })
            if (file.source === 'knowledge') {
              context.knowledgeDocIds.push(file.ref)
            }
            context.hasMaterial = true
          }
        } catch (_error) {
          emptyReasons.push(zh ? `读取文件「${file.name}」失败` : `Failed to read "${file.name}"`)
        }
      }
      if (fileBlocks.length > 0) {
        sections.push(`## ${zh ? '已授权参考文件（按需参考）' : 'Authorized reference files (on-demand)'}\n${fileBlocks.join('\n\n')}`)
      }
    }

    if (routine.capabilities.includes(DittoCapability.KNOWLEDGE)) {
      try {
        const docs = await getKnowledgeDocumentService().listDocuments()
        const readyDocs = docs
          .filter((doc: KnowledgeDocument) => (doc.status === 'ready' || doc.chunkCount > 0) &&
            !context.knowledgeDocIds.includes(doc.id))
          .sort((a: KnowledgeDocument, b: KnowledgeDocument) => b.createdAt - a.createdAt)
        const baseline = routine.lastRunAt > 0 ? routine.lastRunAt : routine.createdAt
        let targetDocs = readyDocs.filter((doc: KnowledgeDocument) => doc.createdAt > baseline)
        if (targetDocs.length === 0 && isExplicitManual) {
          // 手动整理时，若没有新建后才上传的文档，则自动取知识库中最新的文档进行提炼。
          targetDocs = readyDocs
        }
        targetDocs = targetDocs.slice(0, MAX_KNOWLEDGE_DOCS_PER_RUN)
        for (let i = 0; i < targetDocs.length; i++) {
          const doc = targetDocs[i]
          const name = doc.title !== '' ? doc.title : doc.originalName
          context.accessed.push((zh ? '知识库文档：' : 'Knowledge file: ') + name)
          const preview = await getKnowledgeDocumentService().loadExtractedTextPreview(doc.id, KNOWLEDGE_CONTEXT_LIMIT)
          if (preview.text.trim() !== '') {
            sections.push(`## ${zh ? '知识库文档' : 'Knowledge file'}：${name}\n${preview.text}`)
            context.sources.push({ kind: DittoCapability.KNOWLEDGE, title: name, ref: doc.id })
            context.knowledgeDocIds.push(doc.id)
            context.hasMaterial = true
          }
        }
        if (targetDocs.length === 0) {
          emptyReasons.push(zh ?
            (readyDocs.length === 0 ? '知识库里还没有已就绪的文档' : '知识库中暂无新导入的文档') :
            (readyDocs.length === 0 ? 'No ready files in the knowledge base yet' : 'No new files added to the knowledge base'))
        }
      } catch (_error) {
        emptyReasons.push(zh ? '读取知识库失败' : 'Failed to read knowledge base')
      }
    }

    if (routine.capabilities.includes(DittoCapability.CONVERSATIONS)) {
      try {
        const db = getDatabaseService()
        const sessions = await db.getAllSessions(false)
        const now = Date.now()
        const recent = sessions
          .filter((session: ChatSession) => session.messageCount >= 1 && now - session.updatedAt <= 14 * DAY_MS)
          .sort((a: ChatSession, b: ChatSession) => b.updatedAt - a.updatedAt)
          .slice(0, MAX_CONVERSATIONS_PER_RUN)
        if (recent.length > 0) {
          context.accessed.push((zh ? `阅读最近 ${recent.length} 个对话的近几轮记录` :
            `Read recent turns from ${recent.length} chats`))
          const sessionBlocks: string[] = []
          for (let i = 0; i < recent.length; i++) {
            const session = recent[i]
            const ageHours = Math.max(0, Math.round((now - session.updatedAt) / HOUR_MS))
            const ageText = ageHours < 1 ? (zh ? '刚刚' : 'just now') :
              (ageHours < 24 ? (zh ? `${ageHours} 小时前` : `${ageHours}h ago`) :
                `${Math.max(1, Math.round(ageHours / 24))}${zh ? ' 天前' : 'd ago'}`)
            const msgs = await db.getMessages(session.id)
            const tail = msgs.slice(Math.max(0, msgs.length - MAX_MESSAGES_PER_CONVERSATION))
            const turnLines: string[] = []
            for (let mIdx = 0; mIdx < tail.length; mIdx++) {
              const roleLabel = tail[mIdx].role === MessageRole.USER ? (zh ? '用户' : 'User') : 'AI'
              const snippet = tail[mIdx].content.replace(/\s+/g, ' ').trim().substring(0, 260)
              if (snippet !== '') {
                turnLines.push(`  - ${roleLabel}: ${snippet}`)
              }
            }
            if (turnLines.length === 0) {
              const fallback = session.lastMessagePreview.trim() !== '' ?
                session.lastMessagePreview.substring(0, 200) : (zh ? '（无预览）' : '(no preview)')
              turnLines.push(`  - ${fallback}`)
            }
            sessionBlocks.push(`### 「${session.title}」(${ageText})\n${turnLines.join('\n')}`)
            context.sources.push({ kind: DittoCapability.CONVERSATIONS, title: session.title, ref: session.id })
          }
          sections.push(`## ${zh ? '最近的对话记录' : 'Recent conversations'}\n${sessionBlocks.join('\n\n')}`)
          context.hasMaterial = true
        } else {
          emptyReasons.push(zh ? '近 14 天内还没有可跟进的对话记录' : 'No recent chats in the last 14 days')
        }
      } catch (_error) {
        emptyReasons.push(zh ? '读取最近对话失败' : 'Failed to read recent chats')
      }
    }

    // 没有任何数据源的纯定时关照（例如「每天提醒我喝水并给一句鼓励」）也可以运行。
    if (routine.capabilities.length === 0) {
      context.hasMaterial = true
    }
    if (!context.hasMaterial && emptyReasons.length > 0) {
      context.emptyReason = emptyReasons.join('；')
    }
    const fps: string[] = []
    for (let i = 0; i < context.sources.length; i++) {
      const fp = buildSourceFingerprint(context.sources[i])
      if (fp !== '' && !fps.includes(fp)) {
        fps.push(fp)
      }
    }
    context.fingerprints = fps
    context.text = sections.join('\n\n')
    return context
  }

  private buildWatchSystemPrompt(zh: boolean, isExplicitManual: boolean): string {
    if (zh) {
      const lines: string[] = [
        '你是 Ditto 的「持续跟进」监测引擎。你会定期检查用户持续关注的目标（例如股票异动、科技领域重大新闻、产品发布、降价动态等），并与上次巡检的状态快照做对比。',
        '安全原则：只分析公开或已授权的信息，绝不编造价格、数据或未发生的事件。',
        isExplicitManual ?
          '本次为用户手动点击即时检查：务必输出 ALERT: YES，汇报目标当前的最新状态、关键事实/数字及是否出现异动，并更新 SNAPSHOT。' :
          '严格门槛（避免噪音打扰）：只有当出现**真正值得立刻通知用户**的新进展、重大突发新闻、关键发布、财报公告或达到用户设定条件的明显异动（如股价显著涨跌）时，才输出 ALERT: YES；如果只是常规行情微调、旧闻复述、毫无实质进展或未达触发条件，必须输出 ALERT: NO，只更新 SNAPSHOT。',
        '严格按以下纯文本格式输出（不要使用 JSON 或代码块包裹）：',
        'ALERT: YES 或 NO',
        'SNAPSHOT: <不超过 50 字的当前最新状态摘要（例如最新价格/最新核心进展），供下次巡检对比>',
        'TITLE: <仅当 ALERT: YES 时填写，不超过 20 字的醒目异动标题>',
        '<仅当 ALERT: YES 时从第四行起写简明清晰的正文：先给结论/变化点，再列 2~4 条有具体事实和影响的要点>'
      ]
      return lines.join('\n')
    }
    const lines: string[] = [
      'You are Ditto\'s continuous Watch monitor. You periodically check an ongoing topic (stock movement, major tech news, product launch, price drop) against the previous state snapshot.',
      'Safety: ground every figure and claim strictly in the provided sources; never invent prices or events.',
      isExplicitManual ?
        'This check was manually requested by the user: always output ALERT: YES with the current status, concrete facts, and an updated SNAPSHOT.' :
        'High significance bar (zero noise): output ALERT: YES ONLY for genuinely breaking news, major launches, earnings/announcements, or meaningful threshold moves. For routine noise, duplicate coverage, or minor fluctuations, output ALERT: NO and only update SNAPSHOT.',
      'Output format (plain text, NO JSON or code fences):',
      'ALERT: YES or NO',
      'SNAPSHOT: <concise <= 50-char current state summary for next comparison>',
      'TITLE: <only when ALERT: YES, concise alert headline>',
      '<only when ALERT: YES, structured body with headline conclusion + 2-4 factual bullets>'
    ]
    return lines.join('\n')
  }

  private buildWatchUserPrompt(routine: DittoRoutine, gathered: DittoGatheredContext, zh: boolean): string {
    const parts: string[] = []
    parts.push((zh ? '当前时间：' : 'Now: ') + new Date().toLocaleString())
    parts.push((zh ? '持续跟进目标：' : 'Watch target: ') + routine.title)
    parts.push((zh ? '用户要求：' : 'User instruction: ') + routine.instruction)
    if (routine.watchCriteria.trim() !== '') {
      parts.push((zh ? '提醒触发条件：' : 'Alert criteria: ') + routine.watchCriteria.trim())
    }
    if (routine.watchSnapshot !== '') {
      parts.push((zh ? '上次巡检状态快照：' : 'Previous snapshot: ') + routine.watchSnapshot)
    } else {
      parts.push(zh ? '上次巡检状态快照：（首次巡检，尚未建立基线）' : 'Previous snapshot: (first patrol, no baseline yet)')
    }
    if (routine.lastAlertAt > 0) {
      parts.push((zh ? '上次推送提醒时间：' : 'Last alert sent: ') + new Date(routine.lastAlertAt).toLocaleString())
    }
    const memory = this.buildMemoryText()
    if (memory !== '') {
      parts.push((zh ? '用户偏好：\n' : 'User preferences:\n') + memory)
    }
    if (gathered.text !== '') {
      parts.push(gathered.text)
    }
    return parts.join('\n\n')
  }

  private parseWatchEvaluation(raw: string, routine: DittoRoutine, isExplicitManual: boolean): ParsedWatchEvaluation {
    const cleaned = raw.replace(/<think>[\s\S]*?<\/think>/g, '').trim()
    const out: ParsedWatchEvaluation = {
      shouldAlert: isExplicitManual,
      snapshot: '',
      title: '',
      body: ''
    }
    if (cleaned === '') {
      out.shouldAlert = false
      return out
    }
    const lines = cleaned.split(/\r?\n/)
    const bodyLines: string[] = []
    let sawAlertDirective = false
    for (let i = 0; i < lines.length; i++) {
      const trimmed = lines[i].trim()
      const alertMatch = trimmed.match(/^(?:ALERT|WORTH_ALERT|提醒)\s*[:：]\s*(YES|NO|TRUE|FALSE|是|否)$/i)
      if (alertMatch !== null && !sawAlertDirective) {
        sawAlertDirective = true
        const token = alertMatch[1].toUpperCase()
        out.shouldAlert = isExplicitManual || token === 'YES' || token === 'TRUE' || token === '是'
        continue
      }
      const snapMatch = trimmed.match(/^(?:SNAPSHOT|状态快照|快照)\s*[:：]\s*(.+)$/i)
      if (snapMatch !== null && out.snapshot === '') {
        out.snapshot = stripDittoMarkdown(snapMatch[1].trim()).substring(0, 140)
        continue
      }
      const titleMatch = trimmed.match(/^(?:TITLE|标题)\s*[:：]\s*(.+)$/i)
      if (titleMatch !== null && out.title === '') {
        out.title = stripDittoMarkdown(titleMatch[1].trim().replace(/^["'「『*]+|["'」』*]+$/g, '')).substring(0, 60)
        continue
      }
      bodyLines.push(lines[i])
    }
    out.body = bodyLines.join('\n').trim().substring(0, 8000)
    if (out.shouldAlert && out.body === '') {
      if (out.snapshot !== '') {
        out.body = out.snapshot
      } else if (!isExplicitManual) {
        out.shouldAlert = false
      } else {
        out.body = cleaned
      }
    }
    if (out.title === '') {
      out.title = routine.title
    }
    return out
  }

  private buildMemoryText(): string {
    if (dittoState.memories.length === 0) {
      return ''
    }
    return dittoState.memories.slice(0, 12).map((item: DittoMemoryItem) => `- ${item.text}`).join('\n')
  }

  private buildCardSystemPrompt(zh: boolean, isExplicitManual: boolean, prePrepareForAt: number = 0,
    hasExistingDraft: boolean = false): string {
    const isPrePrepare = prePrepareForAt > 0
    if (zh) {
      const lines: string[] = [
        '你是 Ditto，一个运行在用户设备上的主动式与定时 AI 助理。请严格依据提供的联网检索结果、网页正文、邮件、日程、知识库文档或对话记录，完整且高质量地满足用户的要求。',
        '安全原则：你只负责信息汇总、跟进建议与回复草稿；绝不声称已经替用户发送消息、修改日程或执行外部操作。',
        '内容要求：',
        '- 严格满足用户要求的数量和重点（例如用户要 5 条重要新闻，就完整列出 5 条，每条包含清晰的编号小标题 + 2~3 句有具体事实/数据/影响的摘要，不要只写空洞标题！）。',
        '- 优先结合「已抓取的网页正文节选」提炼具体内容，不编造素材里没有的事实。',
        '- 排版清晰易读：使用 `1. 标题：内容` 或 `• ` 分点，段落间空一行，避免冗余 Markdown 表格。'
      ]
      if (isPrePrepare && hasExistingDraft) {
        const deliveryLabel = formatDittoDeliveryLabel(prePrepareForAt, true)
        lines.push(`- 提前备稿复核与修订模式：你此前已为 ${deliveryLabel} 准备了一版备稿。请将「当前备稿」与本次新采集的最新素材逐项比对。`)
        lines.push('- 若最新素材出现更重要/更新的动态、进展、新邮件/日程变化或更正内容，请直接输出修订后的完整新版成品（保留仍然有效的重点，融入最新变化，不要只写增量补丁）。')
        lines.push('- 仅当最新素材相比当前备稿没有任何值得更新的实质变化、原稿已足够准确完整时，才只输出一行 `KEEP_DRAFT`。')
      } else if (isPrePrepare) {
        const deliveryLabel = formatDittoDeliveryLabel(prePrepareForAt, true)
        lines.push(`- 提前备稿模式：本卡片将在 ${deliveryLabel} 准点推送给用户（推送前若出现新动态还会继续修订）。请以届时推送的视角先产出完整高质量的初稿。`)
        lines.push('- 仅当该任务强依赖届时才会发生的实时事件/未公布结果（例如尚未开盘的实时行情、尚未结束的比赛结果）而现在根本无法给出有效内容时，才只输出一行 `CANNOT_PRE_PREPARE`（系统将在临近推送时复核或提醒用户打开实时整理）。')
      } else if (isExplicitManual) {
        lines.push('- 这是用户主动触发的整理，请务必产出完整有用的内容，绝不要输出 SKIP。')
      } else {
        lines.push('- 仅当素材完全为空或毫无有效信息时，才只输出一行 `SKIP`。')
      }
      lines.push('输出格式（严格遵守，不要用 JSON 或代码块包裹）：\n第一行：TITLE: <不超过 20 字的简明标题>\n第二行起：正文内容')
      return lines.join('\n')
    }
    const lines: string[] = [
      'You are Ditto, a proactive and scheduled AI assistant running on the user\'s device. Fulfill the user\'s request thoroughly and accurately using the provided search results, fetched article excerpts, emails, calendar events, knowledge files, or recent chats.',
      'Safety rules: you only summarise, suggest follow-ups, and draft replies. Never claim you sent, booked, or executed any external action.',
      'Content guidelines:',
      '- Fulfill the exact count and focus requested (e.g. if asked for 5 top news items, deliver all 5 with numbered headlines + 2-3 substantive sentences each using concrete facts from the fetched excerpts — never bare headlines!).',
      '- Ground every point in the provided material without inventing facts.',
      '- Keep formatting clean and scannable with numbered items or bullet points.'
    ]
    if (isPrePrepare && hasExistingDraft) {
      const deliveryLabel = formatDittoDeliveryLabel(prePrepareForAt, false)
      lines.push(`- Pre-prepare revision mode: you previously prepared a draft scheduled for ${deliveryLabel}. Compare the existing draft against the newly gathered sources.`)
      lines.push('- If there are newer developments, updates, emails/events, or corrections worth incorporating, output the complete revised briefing (not just a diff).')
      lines.push('- Only output a single line `KEEP_DRAFT` if the existing draft is already completely current with no meaningful new updates.')
    } else if (isPrePrepare) {
      const deliveryLabel = formatDittoDeliveryLabel(prePrepareForAt, false)
      lines.push(`- Pre-prepare mode: this briefing is scheduled for ${deliveryLabel} (and may be refreshed with newer updates before delivery). Produce a complete ready-to-read draft now using the latest available sources.`)
      lines.push('- Only output a single line `CANNOT_PRE_PREPARE` if the task strictly requires real-time data that does not exist yet (e.g. a market close or live score that hasn\'t happened yet).')
    } else if (isExplicitManual) {
      lines.push('- This run was requested directly by the user; always deliver a complete, useful briefing and never output SKIP.')
    } else {
      lines.push('- Only output a single line `SKIP` if the material contains genuinely zero usable information.')
    }
    lines.push('Output format (plain text, NO JSON or code fences):\nLine 1: TITLE: <concise title>\nLine 2+: full briefing body')
    return lines.join('\n')
  }

  private buildCardUserPrompt(routine: DittoRoutine, gathered: DittoGatheredContext, zh: boolean,
    prePrepareForAt: number = 0, existingDraft: DittoCard | null = null): string {
    const parts: string[] = []
    const now = new Date()
    parts.push((zh ? '当前时间：' : 'Now: ') + now.toLocaleString())
    if (prePrepareForAt > 0) {
      parts.push((zh ? '预定推送时间：' : 'Scheduled delivery time: ') + formatDittoDeliveryLabel(prePrepareForAt, zh))
    }
    parts.push((zh ? '关照项：' : 'Routine: ') + routine.title)
    parts.push((zh ? '用户的要求：' : 'What the user asked: ') + routine.instruction)
    if (existingDraft !== null) {
      const draftTime = new Date(existingDraft.createdAt).toLocaleString()
      const draftLines: string[] = zh ? [
        `当前已备稿（上次更新：${draftTime}）：`,
        `标题：${existingDraft.title}`,
        `正文：\n${existingDraft.body.substring(0, 2600)}`
      ] : [
        `Existing draft (last updated: ${draftTime}):`,
        `Title: ${existingDraft.title}`,
        `Body:\n${existingDraft.body.substring(0, 2600)}`
      ]
      parts.push(draftLines.join('\n'))
    }
    const memory = this.buildMemoryText()
    if (memory !== '') {
      parts.push((zh ? '用户同意保留的偏好：\n' : 'Preferences the user agreed to keep:\n') + memory)
    }
    if (gathered.text !== '') {
      parts.push(existingDraft !== null ?
        ((zh ? '本次最新采集的素材：\n' : 'Freshly gathered sources:\n') + gathered.text) :
        gathered.text)
    }
    return parts.join('\n\n')
  }

  private parseCard(raw: string, routine: DittoRoutine, gathered: DittoGatheredContext,
    receiptId: string, isExplicitManual: boolean): DittoCard | null {
    const cleaned = raw.replace(/<think>[\s\S]*?<\/think>/g, '').trim()
    if (cleaned === '') {
      return null
    }
    if (!isExplicitManual && (cleaned === 'SKIP' || cleaned.toUpperCase() === 'SKIP')) {
      return null
    }

    let title = ''
    let body = ''
    let kind = routine.cardKind

    // 兼容新格式（TITLE: ... + 正文）与旧 JSON 格式（若模型仍输出 JSON）。
    if (cleaned.startsWith('{') || cleaned.startsWith('```json')) {
      const jsonText = extractJsonObject(cleaned)
      if (jsonText !== '') {
        try {
          const parsed = JSON.parse(jsonText) as ParsedCardJson
          if (parsed.skip === true && !isExplicitManual) {
            return null
          }
          title = (parsed.title ?? '').trim()
          body = (parsed.body ?? '').trim()
          if (parsed.kind !== undefined) {
            kind = normalizeCardKind(parsed.kind)
          }
        } catch (_error) {
        }
      }
    }

    if (body === '') {
      const lines = cleaned.split(/\r?\n/)
      let bodyStartIndex = 0
      for (let i = 0; i < lines.length; i++) {
        const line = lines[i].trim()
        if (line === '') {
          continue
        }
        const match = line.match(/^(?:TITLE|标题)\s*[:：]\s*(.+)$/i)
        if (match !== null) {
          title = match[1].trim().replace(/^["'「『*]+|["'」』*]+$/g, '')
          bodyStartIndex = i + 1
        } else {
          bodyStartIndex = i
        }
        break
      }
      body = lines.slice(bodyStartIndex).join('\n').trim()
      if (body === '' && title !== '') {
        body = cleaned
      }
    }

    if (body === '') {
      return null
    }
    if (title === '') {
      title = routine.title
    } else {
      const cleanTitle = stripDittoMarkdown(title)
      if (cleanTitle !== '') {
        title = cleanTitle
      }
    }
    const card: DittoCard = {
      id: createDittoId('cd'),
      routineId: routine.id,
      routineTitle: routine.title,
      kind: kind,
      title: title.substring(0, 60),
      body: body.substring(0, 8000),
      sources: gathered.sources.slice(0, 8),
      createdAt: Date.now(),
      deliverAt: 0,
      status: DittoCardStatus.NEW,
      receiptId: receiptId
    }
    return card
  }

  // ---------------------------------------------------------------------------
  // 自然语言 → 任务契约草稿（仅解析，不保存、不运行）

  async parseRoutineDraft(text: string): Promise<DittoRoutineDraft> {
    await this.ensureLoaded()
    const zh = isChineseAppLanguage()
    const heuristic = this.parseRoutineHeuristic(text)
    const target = await this.resolveModelTarget()
    if (target === null) {
      return heuristic
    }
    const system = zh ?
      [
        '你负责把用户的一句话解析为 Ditto 的配置。只输出一个 JSON 对象：',
        '{"kind": "simple_reminder|ai_task", "title": "不超过 12 个字", "instruction": "补充说明或任务说明（简单提醒/倒计时若无额外说明可为空）",',
        '"trigger": "once|daily|workdays|weekly|monthly|countdown|watch|on_open|on_knowledge",',
        '"hour": 0-23, "minute": 0-59, "weekday": 1-7(周一=1), "dayOfMonth": 1-31, "onceDate": "YYYY-MM-DD(仅 once 时填写)", "countdownMinutes": 1-1440(仅 countdown 时填写),',
        '"watchIntervalMinutes": 30|60|120|240, "watchCriteria": "持续跟进时的提醒触发条件，非 watch 可为空",',
        '"capabilities": ["web","email","calendar","knowledge","conversations"] 的子集,',
        '"searchQuery": "联网检索关键词，不需要联网则为空", "cardKind": "briefing|follow_up|digest|draft|reminder",',
        '"ringAlert": false, "hideContentOnLockScreen": false}',
        '判断原则：',
        '1. 「倒计时 25 分钟专注」「15 分钟后提醒我关火」「半小时后叫我」这类相对时长计时任务，kind 设为 "simple_reminder"、trigger 设为 "countdown"、填写 countdownMinutes（分钟数），capabilities 为 []。',
        '2. 「提醒我签到/喝水/吃药/打卡/还信用卡/起床」这种不需要 AI 检索或总结的纯粹定时提醒，kind 设为 "simple_reminder" 且 capabilities 为 []。',
        '3. 「帮我盯紧某支股票动向」「当某某科技领域有重大新闻立刻通知我」「持续关注某产品降价/发布」这种非定时、事件驱动的持续盯盘/跟进需求，kind 设为 "ai_task"、trigger 设为 "watch"，并填写 watchCriteria 与合适巡检间隔（行情异动 30 分钟，新闻动态 60 分钟）。'
      ].join('\n') :
      [
        'Turn the user\'s sentence into a Ditto config. Output exactly one JSON object:',
        '{"kind": "simple_reminder|ai_task", "title": "at most 5 words", "instruction": "optional note or task description",',
        '"trigger": "once|daily|workdays|weekly|monthly|countdown|watch|on_open|on_knowledge",',
        '"hour": 0-23, "minute": 0-59, "weekday": 1-7 (Mon=1), "dayOfMonth": 1-31, "onceDate": "YYYY-MM-DD", "countdownMinutes": 1-1440 (when trigger=countdown),',
        '"watchIntervalMinutes": 30|60|120|240, "watchCriteria": "alert condition when trigger=watch",',
        '"capabilities": subset of ["web","email","calendar","knowledge","conversations"],',
        '"searchQuery": "web query, empty if not needed", "cardKind": "briefing|follow_up|digest|draft|reminder",',
        '"ringAlert": false, "hideContentOnLockScreen": false}',
        'Use trigger="countdown" + kind="simple_reminder" + countdownMinutes for timers like "25 min focus" or "remind me in 15 minutes". Use kind="simple_reminder" for plain reminders. Use trigger="watch" for ongoing event-driven monitoring.'
      ].join('\n')
    try {
      const result = await this.sendWithRetry(target, [
        new RequestMessage('system', system),
        new RequestMessage('user', text)
      ], 800, 0.2)
      if (!result.success) {
        return heuristic
      }
      const jsonText = extractJsonObject(result.content)
      if (jsonText === '') {
        return heuristic
      }
      const parsed = JSON.parse(jsonText) as ParsedRoutineJson
      const parsedTrigger = parsed.trigger !== undefined ? normalizeTrigger(parsed.trigger) : heuristic.trigger
      const isCountdown = isCountdownTrigger(parsedTrigger)
      const kind = isCountdown ? DittoRoutineKind.SIMPLE_REMINDER :
        (parsed.kind !== undefined ? normalizeRoutineKind(parsed.kind) : heuristic.kind)
      const isSimple = kind === DittoRoutineKind.SIMPLE_REMINDER
      const hour = clampNumber(parsed.hour, 0, 23, heuristic.hour)
      const minute = clampNumber(parsed.minute, 0, 59, heuristic.minute)
      const parsedOnce = (parsed.onceDate ?? '').trim()
      const draft: DittoRoutineDraft = {
        kind: kind,
        title: (parsed.title ?? '').trim() !== '' ? (parsed.title ?? '').trim().substring(0, 24) : heuristic.title,
        instruction: isSimple ? (parsed.instruction ?? '').trim() :
          ((parsed.instruction ?? '').trim() !== '' ? (parsed.instruction ?? '').trim() : text.trim()),
        trigger: parsedTrigger,
        hour: hour,
        minute: minute,
        weekday: clampNumber(parsed.weekday, 1, 7, heuristic.weekday),
        dayOfMonth: clampNumber(parsed.dayOfMonth, 1, 31, heuristic.dayOfMonth),
        onceDate: /^\d{4}-\d{1,2}-\d{1,2}$/.test(parsedOnce) ? parsedOnce : resolveDefaultOnceDate(hour, minute),
        countdownMinutes: normalizeCountdownMinutes(parsed.countdownMinutes ?? heuristic.countdownMinutes),
        capabilities: isSimple ? [] : (parsed.capabilities !== undefined ? normalizeCapabilities(parsed.capabilities) : heuristic.capabilities),
        searchQuery: isSimple ? '' : (parsed.searchQuery ?? '').trim(),
        cardKind: isSimple ? DittoCardKind.REMINDER : normalizeCardKind(parsed.cardKind),
        maxOutputTokens: 2400,
        remind: true,
        ringAlert: parsed.ringAlert === true || heuristic.ringAlert,
        hideContentOnLockScreen: parsed.hideContentOnLockScreen === true || heuristic.hideContentOnLockScreen,
        prePrepare: !isSimple && !isWatchTrigger(parsedTrigger) && !isCountdown,
        watchIntervalMinutes: normalizeWatchInterval(parsed.watchIntervalMinutes ?? heuristic.watchIntervalMinutes),
        watchCriteria: (parsed.watchCriteria ?? '').trim() !== '' ? (parsed.watchCriteria ?? '').trim() : (heuristic.watchCriteria ?? '')
      }
      if (!isSimple && draft.capabilities.includes(DittoCapability.WEB) && draft.searchQuery === '') {
        draft.searchQuery = heuristic.searchQuery
      }
      return draft
    } catch (_error) {
      return heuristic
    }
  }

  parseRoutineHeuristic(text: string): DittoRoutineDraft {
    const source = text.trim()
    const lower = source.toLowerCase()
    let trigger: string = DittoTriggerKind.DAILY
    let weekday = 1
    let dayOfMonth = new Date().getDate()
    let countdownMinutes = DEFAULT_COUNTDOWN_MINUTES
    let looksLikeCountdown = false
    const minAfterMatch = source.match(/(\d{1,4})\s*(?:分钟|分|min|mins|minute|minutes)/i)
    const hourAfterMatch = source.match(/(\d{1,2}(?:\.\d+)?)\s*(?:个?小时|钟头|h|hr|hrs|hour|hours)/i)
    const hasCountdownCue = lower.includes('倒计时') || lower.includes('计时') || lower.includes('番茄') ||
      lower.includes('timer') || lower.includes('countdown') ||
      /\d+\s*(?:分钟|分|小时|个?小时|min|mins|minute|minutes|hour|hours)\s*(?:后|之后|以后)/i.test(source) ||
      /\bin\s+\d+\s*(?:min|mins|minute|minutes|hour|hours)\b/i.test(lower) ||
      source.includes('半小时后') || source.includes('半个小时后') || source.includes('一刻钟后')
    if (hasCountdownCue) {
      looksLikeCountdown = true
      trigger = DittoTriggerKind.COUNTDOWN
      if (source.includes('半小时') || source.includes('半个小时')) {
        countdownMinutes = 30
      } else if (source.includes('一刻钟')) {
        countdownMinutes = 15
      } else if (hourAfterMatch !== null) {
        const hrs = Number(hourAfterMatch[1])
        const extraMins = minAfterMatch !== null ? Number(minAfterMatch[1]) : 0
        countdownMinutes = normalizeCountdownMinutes(Math.round(hrs * 60 + extraMins))
      } else if (minAfterMatch !== null) {
        countdownMinutes = normalizeCountdownMinutes(Number(minAfterMatch[1]))
      }
    }
    const weekdayMatchers: string[][] = [
      ['周一', '星期一', 'monday'], ['周二', '星期二', 'tuesday'], ['周三', '星期三', 'wednesday'],
      ['周四', '星期四', 'thursday'], ['周五', '星期五', 'friday'], ['周六', '星期六', 'saturday'],
      ['周日', '星期日', '周天', '星期天', 'sunday']
    ]
    for (let i = 0; i < weekdayMatchers.length; i++) {
      if (weekdayMatchers[i].some((word: string) => lower.includes(word))) {
        trigger = DittoTriggerKind.WEEKLY
        weekday = i + 1
        break
      }
    }
    if (lower.includes('工作日') || lower.includes('weekday') || lower.includes('workday')) {
      trigger = DittoTriggerKind.WORKDAYS
    } else if (lower.includes('每月') || lower.includes('monthly')) {
      trigger = DittoTriggerKind.MONTHLY
      const dayMatch = source.match(/(\d{1,2})\s*[号日]/)
      if (dayMatch !== null) {
        dayOfMonth = clampNumber(Number(dayMatch[1]), 1, 31, dayOfMonth)
      }
    } else if (trigger === DittoTriggerKind.DAILY && (lower.includes('每周') || lower.includes('weekly') || lower.includes('every week'))) {
      trigger = DittoTriggerKind.WEEKLY
    } else if (lower.includes('明天') || lower.includes('后天') || lower.includes('今天') ||
      lower.includes('仅一次') || lower.includes('tomorrow') || lower.includes('today')) {
      if (!lower.includes('每天') && !lower.includes('每日') && !lower.includes('daily')) {
        trigger = DittoTriggerKind.ONCE
      }
    }
    const explicitScheduleMentioned = lower.includes('每天') || lower.includes('每日') || lower.includes('daily') ||
      lower.includes('工作日') || lower.includes('每周') || lower.includes('每月') ||
      /\d{1,2}[:：点时]/.test(source)
    const looksLikeWatch = !explicitScheduleMentioned && (
      lower.includes('盯紧') || lower.includes('盯盘') || lower.includes('盯着') || lower.includes('持续跟进') ||
      lower.includes('持续关注') || lower.includes('实时关注') || lower.includes('监控') || lower.includes('监测') ||
      lower.includes('异动') || lower.includes('有重大') || lower.includes('重大新闻') || lower.includes('突发') ||
      lower.includes('一旦') || lower.includes('只要有') || lower.includes('暴涨') || lower.includes('暴跌') ||
      lower.includes('股价') || lower.includes('股票') || lower.includes('降价') || lower.includes('发售') ||
      lower.includes('watch ') || lower.includes('monitor ') || lower.includes('track ') ||
      lower.includes('alert me') || lower.includes('notify me when') || lower.includes('breaking')
    )
    if (looksLikeWatch) {
      trigger = DittoTriggerKind.WATCH
    }
    if (lower.includes('打开') || lower.includes('when i open') || lower.includes('on open')) {
      trigger = DittoTriggerKind.ON_OPEN
    }
    if (lower.includes('上传') || lower.includes('导入') || lower.includes('新文档') || lower.includes('新文件') ||
      lower.includes('add a file') || lower.includes('new file') || lower.includes('upload')) {
      trigger = DittoTriggerKind.ON_KNOWLEDGE
    }

    let hour = 8
    let minute = 0
    const timeMatch = source.match(/(\d{1,2})[:：点时](\d{1,2})?/)
    if (timeMatch !== null) {
      hour = clampNumber(Number(timeMatch[1]), 0, 23, 8)
      if (timeMatch[2] !== undefined) {
        minute = clampNumber(Number(timeMatch[2]), 0, 59, 0)
      } else if (source.includes('半')) {
        minute = 30
      }
      if ((source.includes('下午') || source.includes('晚上') || lower.includes('pm')) && hour < 12) {
        hour += 12
      }
    } else if (source.includes('晚上') || lower.includes('evening')) {
      hour = 20
    } else if (source.includes('中午') || lower.includes('noon')) {
      hour = 12
    } else if (source.includes('下午') || lower.includes('afternoon')) {
      hour = 16
    }

    let onceDate = resolveDefaultOnceDate(hour, minute)
    if (lower.includes('今天') || lower.includes('today')) {
      onceDate = formatDittoDateKey(new Date())
    } else if (lower.includes('后天')) {
      const d = new Date()
      d.setDate(d.getDate() + 2)
      onceDate = formatDittoDateKey(d)
    } else if (lower.includes('明天') || lower.includes('tomorrow')) {
      const d = new Date()
      d.setDate(d.getDate() + 1)
      onceDate = formatDittoDateKey(d)
    }

    const capabilities: string[] = []
    if (lower.includes('邮件') || lower.includes('邮箱') || lower.includes('收件箱') || lower.includes('未读') ||
      lower.includes('email') || lower.includes('mail') || lower.includes('inbox')) {
      capabilities.push(DittoCapability.EMAIL)
    }
    if (lower.includes('日程') || lower.includes('日历') || lower.includes('会议') || lower.includes('行程') ||
      lower.includes('安排') || lower.includes('calendar') || lower.includes('schedule') ||
      lower.includes('meeting') || lower.includes('agenda')) {
      capabilities.push(DittoCapability.CALENDAR)
    }
    if (trigger === DittoTriggerKind.ON_KNOWLEDGE || lower.includes('知识库') || lower.includes('文档') ||
      lower.includes('knowledge') || lower.includes('file')) {
      capabilities.push(DittoCapability.KNOWLEDGE)
    }
    if (lower.includes('对话') || lower.includes('聊天') || lower.includes('chat') ||
      (!capabilities.includes(DittoCapability.EMAIL) && !capabilities.includes(DittoCapability.CALENDAR) &&
        (lower.includes('跟进') || lower.includes('回复') || lower.includes('follow')))) {
      capabilities.push(DittoCapability.CONVERSATIONS)
    }
    const wantsWebOrAi = lower.includes('新闻') || lower.includes('动态') || lower.includes('news') ||
      lower.includes('热点') || lower.includes('汇总') || lower.includes('总结') || lower.includes('整理') ||
      lower.includes('分析') || lower.includes('提炼') || lower.includes('价格') || lower.includes('天气') ||
      lower.includes('摘要') || lower.includes('digest') || lower.includes('summary')
    const looksLikeSimpleReminder = looksLikeCountdown || (capabilities.length === 0 && !wantsWebOrAi &&
      isScheduledTrigger(trigger) &&
      (lower.includes('提醒') || lower.includes('签到') || lower.includes('打卡') || lower.includes('喝水') ||
        lower.includes('吃药') || lower.includes('起床') || lower.includes('闹钟') || lower.includes('remind')))

    if (!looksLikeSimpleReminder && (capabilities.length === 0 || wantsWebOrAi)) {
      capabilities.push(DittoCapability.WEB)
    }
    const cleaned = source.replace(/^(请|帮我|麻烦|设一个|设个|开启|开始|please|can you|set a|start a)\s*/i, '')
    const simpleTitle = cleaned
      .replace(/(每天|每日|工作日|每周[一二三四五六日天]?|每月\d{0,2}[号日]?|今天|明天|后天|上午|下午|晚上|中午|早上|\d{1,2}[:：点时]\d{0,2}半?)/g, '')
      .replace(/(\d{1,4}\s*(?:分钟|分|个?小时|min|mins|minute|minutes|hour|hours)\s*(?:后|之后|以后)?|半个?小时后?|一刻钟后?|倒计时|计时器|timer|countdown)/gi, '')
      .replace(/^(提醒我|提醒|让我|叫我)\s*/, '')
      .trim()
    const countdownDefaultTitle = isChineseAppLanguage() ? `${countdownMinutes} 分钟倒计时` : `${countdownMinutes}-min countdown`
    const isMarketWatch = lower.includes('股') || lower.includes('行情') || lower.includes('涨跌') ||
      lower.includes('价格') || lower.includes('降价') || lower.includes('stock') || lower.includes('price')
    const draft: DittoRoutineDraft = {
      kind: looksLikeSimpleReminder ? DittoRoutineKind.SIMPLE_REMINDER : DittoRoutineKind.AI_TASK,
      title: looksLikeCountdown ?
        (simpleTitle !== '' ?
          (isChineseAppLanguage() ? `${countdownMinutes} 分钟${simpleTitle}` : `${countdownMinutes}m ${simpleTitle}`).substring(0, 24) :
          countdownDefaultTitle) :
        (looksLikeSimpleReminder && simpleTitle !== '' ? simpleTitle.substring(0, 24) : cleaned.substring(0, 20)),
      instruction: looksLikeSimpleReminder ? '' : source,
      trigger: looksLikeCountdown ? DittoTriggerKind.COUNTDOWN : trigger,
      hour: hour,
      minute: minute,
      weekday: weekday,
      dayOfMonth: dayOfMonth,
      onceDate: onceDate,
      countdownMinutes: countdownMinutes,
      capabilities: looksLikeSimpleReminder ? [] : capabilities,
      searchQuery: !looksLikeSimpleReminder && capabilities.includes(DittoCapability.WEB) ? cleaned.substring(0, 40) : '',
      cardKind: looksLikeSimpleReminder ? DittoCardKind.REMINDER :
        (isWatchTrigger(trigger) || capabilities.includes(DittoCapability.CONVERSATIONS) ? DittoCardKind.FOLLOW_UP :
          (capabilities.includes(DittoCapability.KNOWLEDGE) ? DittoCardKind.DIGEST : DittoCardKind.BRIEFING)),
      maxOutputTokens: 2400,
      remind: true,
      ringAlert: lower.includes('响铃') || lower.includes('闹钟') || lower.includes('ring') || lower.includes('alarm'),
      hideContentOnLockScreen: lower.includes('隐藏') || lower.includes('隐私') || lower.includes('锁屏'),
      prePrepare: !looksLikeSimpleReminder && !isWatchTrigger(trigger) && !looksLikeCountdown,
      watchIntervalMinutes: isMarketWatch ? 30 : DEFAULT_WATCH_INTERVAL_MINUTES,
      watchCriteria: isWatchTrigger(trigger) ?
        (isMarketWatch ?
          (isChineseAppLanguage() ? '股价显著涨跌异动、财报或重大公告' : 'Significant price move, earnings, or major filing') :
          (isChineseAppLanguage() ? '重大新闻、关键发布或实质性进展' : 'Breaking news, major release, or material update')) : ''
    }
    return draft
  }

  // ---------------------------------------------------------------------------
  // 模型调用

  private async resolveModelTarget(): Promise<DittoModelTarget | null> {
    const defaults = getDefaultModelService()
    await defaults.initialize()
    const roles: ModelRole[] = [ModelRole.DITTO, ModelRole.CHAT, ModelRole.TITLE]
    for (let i = 0; i < roles.length; i++) {
      const modelConfig = defaults.getModel(roles[i])
      if (modelConfig.modelId === '' || modelConfig.providerId === '') {
        continue
      }
      const provider = await getProviderViewModel().getProviderByIdAsync(modelConfig.providerId)
      if (provider === null) {
        continue
      }
      const apiKey = getEffectiveApiKey(provider.id, provider.apiKey)
      if (apiKey === '') {
        continue
      }
      const config: AIApiConfig = {
        providerId: provider.id,
        providerType: provider.type,
        apiStyle: provider.apiStyle,
        apiKey: apiKey,
        baseUrl: provider.baseUrl,
        apiPath: provider.apiPath !== '' ? provider.apiPath : undefined,
        openaiTransport: provider.openaiTransport,
        customHeadersJson: provider.customHeadersJson || undefined
      }
      applyModelRequestSettings(config, provider.models.find(model => model.id === modelConfig.modelId))
      const target: DittoModelTarget = {
        config: config,
        modelId: modelConfig.modelId,
        label: `${provider.name} · ${modelConfig.modelName !== '' ? modelConfig.modelName : modelConfig.modelId}`
      }
      return target
    }
    return null
  }

  private async sendWithRetry(target: DittoModelTarget, messages: RequestMessage[], maxTokens: number,
    temperature: number): Promise<AIApiResult> {
    const primary = await AIApiService.createIsolated().sendChatRequest(
      target.config, messages, target.modelId, temperature, Math.max(maxTokens, 1024), ReasoningLevel.OFF, MODEL_TIMEOUT_MS)
    if (primary.success && primary.content.trim() !== '') {
      return primary
    }
    const retryConfig: AIApiConfig = {
      providerId: target.config.providerId,
      providerType: target.config.providerType,
      apiStyle: target.config.apiStyle,
      apiKey: target.config.apiKey,
      baseUrl: target.config.baseUrl,
      apiPath: target.config.apiPath,
      openaiTransport: target.config.openaiTransport,
      customHeadersJson: target.config.customHeadersJson,
      modelReasoningStrategyOverride: ReasoningRequestStrategy.NONE,
      modelSupportsReasoning: false,
      modelSupportsVision: target.config.modelSupportsVision,
      modelSupportsDocuments: target.config.modelSupportsDocuments,
      modelParameters: target.config.modelParameters,
      modelReasoningEfforts: []
    }
    const retry = await AIApiService.createIsolated().sendChatRequest(
      retryConfig, messages, target.modelId, temperature, Math.max(maxTokens * 2, 2048), ReasoningLevel.AUTO, MODEL_TIMEOUT_MS)
    if (retry.success) {
      // 把首次失败的消耗也计入（若有）。
      if (primary.usage !== null && retry.usage !== null) {
        const merged = retry
        const total = (primary.usage.total_tokens ?? 0) + (retry.usage.total_tokens ?? 0)
        merged.usage!.total_tokens = total
        return merged
      }
      return retry
    }
    return primary.success ? primary : retry
  }

  // ---------------------------------------------------------------------------
  // L1：到点系统提醒 + 后台静默产出系统通知

  private async bindNotificationActionHandlers(): Promise<void> {
    await this.ensureMarkReadCommonEventSubscriber()
    await this.ensureReminderStateSubscribed()
  }

  private async ensureMarkReadCommonEventSubscriber(): Promise<void> {
    if (this.markReadSubscriber !== null) {
      return
    }
    try {
      const info: commonEventManager.CommonEventSubscribeInfo = {
        events: [DITTO_MARK_READ_EVENT]
      }
      const subscriber = await commonEventManager.createSubscriber(info)
      this.markReadSubscriber = subscriber
      commonEventManager.subscribe(subscriber,
        (err: BusinessError, data: commonEventManager.CommonEventData): void => {
          if (err !== undefined && err !== null) {
            return
          }
          const params = data?.parameters as Record<string, Object> | undefined
          const cardId = params !== undefined && typeof params['cardId'] === 'string' ?
            (params['cardId'] as string) : ''
          const routineId = params !== undefined && typeof params['routineId'] === 'string' ?
            (params['routineId'] as string) : ''
          const notificationId = params !== undefined && typeof params['notificationId'] === 'number' ?
            (params['notificationId'] as number) : -1
          void this.handleMarkReadNotificationAction(cardId, routineId, notificationId)
        })
    } catch (error) {
      this.markReadSubscriber = null
      console.warn('DittoService', `subscribe markRead event failed: ${JSON.stringify(error)}`)
    }
  }

  private async ensureReminderStateSubscribed(): Promise<void> {
    if (this.reminderStateSubscribed) {
      return
    }
    try {
      await reminderAgentManager.subscribeReminderState((states: Array<reminderAgentManager.ReminderState>): void => {
        void this.handleReminderStateCallbacks(states)
      })
      this.reminderStateSubscribed = true
    } catch (error) {
      console.warn('DittoService', `subscribeReminderState failed: ${JSON.stringify(error)}`)
    }
  }

  private async recordReminderLink(reminderId: number, routineId: string, cardId: string): Promise<void> {
    if (reminderId < 0) {
      return
    }
    const filtered = this.reminderLinks.filter((item: DittoReminderLink) => item.reminderId !== reminderId)
    filtered.unshift({
      reminderId: reminderId,
      routineId: routineId,
      cardId: cardId,
      createdAt: Date.now()
    })
    this.reminderLinks = filtered.slice(0, MAX_REMINDER_LINKS)
    try {
      await getPreferencesService().setString(KEY_REMINDER_LINKS, JSON.stringify(this.reminderLinks))
    } catch (_error) {
    }
  }

  private async handleMarkReadNotificationAction(cardId: string, routineId: string, notificationId: number): Promise<void> {
    await this.ensureLoaded()
    if (notificationId >= 0) {
      notificationManager.cancel(notificationId).catch((): void => {})
    }
    await this.markTargetCardsReadSilently(cardId, routineId, false)
  }

  private async handleReminderStateCallbacks(states: Array<reminderAgentManager.ReminderState>): Promise<void> {
    if (!Array.isArray(states) || states.length === 0) {
      return
    }
    await this.ensureLoaded()
    const consumedIds: number[] = []
    for (let i = 0; i < states.length; i++) {
      const state = states[i]
      if (state.buttonType !== reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE) {
        continue
      }
      const link = this.reminderLinks.find((item: DittoReminderLink) => item.reminderId === state.reminderId)
      const matchedRoutine = link !== undefined ? this.findRoutine(link.routineId) :
        (dittoState.routines.find((r: DittoRoutine) => r.reminderId === state.reminderId) ?? null)
      const routineId = link !== undefined ? link.routineId : (matchedRoutine !== null ? matchedRoutine.id : '')
      const cardId = link !== undefined ? link.cardId : ''
      if (cardId !== '' || routineId !== '') {
        await this.markTargetCardsReadSilently(cardId, routineId, true)
      }
      consumedIds.push(state.reminderId)
    }
    if (consumedIds.length > 0) {
      const before = this.reminderLinks.length
      this.reminderLinks = this.reminderLinks.filter((item: DittoReminderLink) => !consumedIds.includes(item.reminderId))
      if (this.reminderLinks.length !== before) {
        try {
          await getPreferencesService().setString(KEY_REMINDER_LINKS, JSON.stringify(this.reminderLinks))
        } catch (_error) {
        }
      }
    }
  }

  // 通知栏点「已读」后静默将关联卡片标记为已读，不唤起 App；同时同步关照项运行时间戳以免下次打开重复建未读卡。
  private async markTargetCardsReadSilently(cardId: string, routineId: string, fromSystemReminder: boolean): Promise<void> {
    const now = Date.now()
    let cardsChanged = false
    const cancelledCardIds: string[] = []
    dittoState.cards = dittoState.cards.map((item: DittoCard): DittoCard => {
      const isDirectCard = cardId !== '' && item.id === cardId
      const isRoutineUnread = routineId !== '' && item.routineId === routineId &&
        (item.status === DittoCardStatus.NEW || item.status === DittoCardStatus.SCHEDULED)
      if (!isDirectCard && !isRoutineUnread) {
        return item
      }
      if (item.status === DittoCardStatus.DONE) {
        return item
      }
      cardsChanged = true
      cancelledCardIds.push(item.id)
      const next: DittoCard = {
        id: item.id,
        routineId: item.routineId,
        routineTitle: item.routineTitle,
        kind: item.kind,
        title: item.title,
        body: item.body,
        sources: item.sources,
        createdAt: item.createdAt,
        deliverAt: 0,
        status: DittoCardStatus.DONE,
        receiptId: item.receiptId
      }
      return next
    })
    if (cardsChanged) {
      this.trimCards()
      await this.persistCards()
      for (let i = 0; i < cancelledCardIds.length; i++) {
        notificationManager.cancel(this.buildCardNotificationId(cancelledCardIds[i])).catch((): void => {})
      }
    }

    if (fromSystemReminder && routineId !== '') {
      const routine = this.findRoutine(routineId)
      if (routine !== null) {
        const isOneShot = routine.trigger === DittoTriggerKind.ONCE || isCountdownTrigger(routine.trigger)
        if (isOneShot) {
          await this.deleteRoutine(routine.id)
        } else {
          const nextRoutine = this.cloneRoutine(routine)
          nextRoutine.lastRunAt = Math.max(nextRoutine.lastRunAt, now)
          nextRoutine.preparedForAt = 0
          this.replaceRoutine(nextRoutine)
          await this.persistRoutines()
        }
      }
    }
  }

  private async publishCardNotification(card: DittoCard, routine: DittoRoutine): Promise<void> {
    if (!dittoState.settings.remindersEnabled) {
      return
    }
    try {
      const permitted = await this.ensureNotificationPermission()
      if (!permitted) {
        return
      }
      await this.ensureMarkReadCommonEventSubscriber()
      const notifId = this.buildCardNotificationId(card.id)
      const wantAgentObj = await this.createOpenDittoWantAgent(routine.id, card.id)
      const markReadAgent = await this.createMarkReadWantAgent(card.id, routine.id, notifId)
      const hideContent = routine.hideContentOnLockScreen
      const zh = isChineseAppLanguage()
      const preview = hideContent ? (zh ? '您有新的未读消息' : 'You have a new unread message') :
        stripDittoMarkdown(card.body).substring(0, 120)
      const cleanTitle = hideContent ? 'Ditto' : (stripDittoMarkdown(card.title) || card.title)
      const request: notificationManager.NotificationRequest = {
        id: notifId,
        notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
        tapDismissed: true,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: hideContent ? 'Ditto' : `Ditto · ${cleanTitle}`,
            text: preview !== '' ? preview : card.routineTitle,
            additionalText: 'Ditto'
          }
        },
        actionButtons: [
          {
            title: zh ? '已读' : 'Mark read',
            wantAgent: markReadAgent
          },
          {
            title: zh ? '打开通知' : 'Open',
            wantAgent: wantAgentObj
          }
        ],
        wantAgent: wantAgentObj
      }
      await notificationManager.publish(request)
    } catch (error) {
      console.warn('DittoService', `publishCardNotification failed: ${JSON.stringify(error)}`)
    }
  }

  private async createMarkReadWantAgent(cardId: string, routineId: string, notificationId: number): Promise<WantAgent> {
    const info: wantAgent.WantAgentInfo = {
      wants: [
        {
          action: DITTO_MARK_READ_EVENT,
          parameters: {
            cardId: cardId,
            routineId: routineId,
            notificationId: notificationId
          }
        }
      ],
      actionType: wantAgent.OperationType.SEND_COMMON_EVENT,
      requestCode: notificationId + 1,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    }
    return await wantAgent.getWantAgent(info)
  }

  private async createOpenDittoWantAgent(routineId: string, cardId: string = ''): Promise<WantAgent> {
    const info: wantAgent.WantAgentInfo = {
      wants: [
        {
          bundleName: DITTO_BUNDLE_NAME,
          abilityName: DITTO_ABILITY_NAME,
          parameters: {
            action: 'openDitto',
            routineId: routineId,
            cardId: cardId
          }
        }
      ],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: this.buildReminderNotificationId(routineId),
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    }
    return await wantAgent.getWantAgent(info)
  }

  private buildCardNotificationId(cardId: string): number {
    let hash = 0
    for (let i = 0; i < cardId.length; i++) {
      hash = (hash * 31 + cardId.charCodeAt(i)) % 900000000
    }
    return 4000000 + hash
  }

  private async publishReminder(routine: DittoRoutine, preparedCard: DittoCard | null = null,
    realtimeFallback: boolean = false): Promise<number> {
    const isCountdown = isCountdownTrigger(routine.trigger)
    if (!routine.enabled || !routine.remind || !dittoState.settings.remindersEnabled ||
      (!isScheduledTrigger(routine.trigger) && !isCountdown)) {
      return -1
    }
    if (isCountdown && routine.countdownTargetAt <= Date.now()) {
      return -1
    }
    const zh = isChineseAppLanguage()
    const permitted = await this.ensureNotificationPermission()
    if (!permitted) {
      dittoState.lastReminderError = zh ? '未授予系统通知权限，无法注册系统代理提醒' :
        'Notification permission is off; system agent reminder could not be registered.'
      return -1
    }
    try {
      const isSimple = routine.kind === DittoRoutineKind.SIMPLE_REMINDER
      let reminderTitle = `Ditto · ${routine.title}`
      let reminderContent = isSimple ?
        (routine.instruction.trim() !== '' ? routine.instruction.trim() :
          (isCountdown ?
            (zh ? `${normalizeCountdownMinutes(routine.countdownMinutes)} 分钟倒计时时间到了：${routine.title}` :
              `${normalizeCountdownMinutes(routine.countdownMinutes)}-min countdown finished: ${routine.title}`) :
            (zh ? `提醒时间到了：${routine.title}` : `Reminder: ${routine.title}`))) :
        (zh ? `到时间了，打开 XCube 让 Ditto 立即为你整理「${routine.title}」` :
          `It’s time — open XCube so Ditto can put together “${routine.title}”.`)
      let targetCardId = ''
      if (preparedCard !== null) {
        const cleanTitle = stripDittoMarkdown(preparedCard.title) || preparedCard.title
        reminderTitle = `Ditto · ${cleanTitle}`
        const excerpt = stripDittoMarkdown(preparedCard.body).substring(0, 160)
        reminderContent = excerpt !== '' ? excerpt :
          (zh ? `已为你提前准备好「${cleanTitle}」，点击查看完整成品` :
            `“${cleanTitle}” is ready — tap to read the full briefing.`)
        targetCardId = preparedCard.id
      } else if (realtimeFallback) {
        reminderContent = zh ? `「${routine.title}」需到点实时整理，点击打开 XCube 立即生成` :
          `“${routine.title}” needs live data — tap to open XCube and generate now.`
      }
      if (routine.hideContentOnLockScreen) {
        reminderTitle = 'Ditto'
        reminderContent = zh ? '您有新的未读消息' : 'You have a new unread message'
      }
      const ringDuration = routine.ringAlert ? 15 : 0
      const snoozeTimes = routine.ringAlert ? 1 : 0
      const expiredText = routine.hideContentOnLockScreen ?
        (zh ? '您有新的未读消息' : 'You have a new unread message') :
        (zh ? '点击打开 Ditto 查看详情' : 'Open Ditto to view')
      let reminderId = -1
      if (isCountdown) {
        const remainingSec = Math.max(1, Math.ceil((routine.countdownTargetAt - Date.now()) / 1000))
        const timerReq: reminderAgentManager.ReminderRequestTimer = {
          reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_TIMER,
          triggerTimeInSeconds: remainingSec,
          ringDuration: ringDuration,
          snoozeTimes: snoozeTimes,
          title: reminderTitle,
          content: reminderContent,
          expiredContent: expiredText,
          notificationId: this.buildReminderNotificationId(routine.id),
          slotType: notificationManager.SlotType.SERVICE_INFORMATION,
          tapDismissed: true,
          actionButton: [
            {
              title: zh ? '已读' : 'Mark read',
              type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE
            }
          ],
          wantAgent: {
            pkgName: DITTO_BUNDLE_NAME,
            abilityName: DITTO_ABILITY_NAME,
            parameters: { action: 'openDitto', routineId: routine.id, cardId: targetCardId }
          }
        }
        reminderId = await reminderAgentManager.publishReminder(timerReq)
      } else if (routine.trigger === DittoTriggerKind.ONCE || routine.trigger === DittoTriggerKind.MONTHLY) {
        const nextTs = getDittoUpcomingScheduledAt(routine, Date.now())
        const targetDate = nextTs > 0 ? new Date(nextTs) : new Date(Date.now() + 60 * 1000)
        const calendarReq: reminderAgentManager.ReminderRequestCalendar = {
          reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
          dateTime: {
            year: targetDate.getFullYear(),
            month: targetDate.getMonth() + 1,
            day: targetDate.getDate(),
            hour: routine.hour,
            minute: routine.minute,
            second: 0
          },
          repeatMonths: routine.trigger === DittoTriggerKind.MONTHLY ? [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12] : [],
          repeatDays: routine.trigger === DittoTriggerKind.MONTHLY ? [routine.dayOfMonth] : [],
          ringDuration: ringDuration,
          snoozeTimes: snoozeTimes,
          title: reminderTitle,
          content: reminderContent,
          expiredContent: expiredText,
          notificationId: this.buildReminderNotificationId(routine.id),
          slotType: notificationManager.SlotType.SERVICE_INFORMATION,
          tapDismissed: true,
          actionButton: [
            {
              title: zh ? '已读' : 'Mark read',
              type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE
            }
          ],
          wantAgent: {
            pkgName: DITTO_BUNDLE_NAME,
            abilityName: DITTO_ABILITY_NAME,
            parameters: { action: 'openDitto', routineId: routine.id, cardId: targetCardId }
          }
        }
        reminderId = await reminderAgentManager.publishReminder(calendarReq)
      } else {
        const days: number[] = routine.trigger === DittoTriggerKind.WEEKLY ? [routine.weekday] :
          (routine.trigger === DittoTriggerKind.WORKDAYS ? [1, 2, 3, 4, 5] : [1, 2, 3, 4, 5, 6, 7])
        const alarmReq: reminderAgentManager.ReminderRequestAlarm = {
          reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_ALARM,
          hour: routine.hour,
          minute: routine.minute,
          daysOfWeek: days,
          ringDuration: ringDuration,
          snoozeTimes: snoozeTimes,
          title: reminderTitle,
          content: reminderContent,
          expiredContent: expiredText,
          notificationId: this.buildReminderNotificationId(routine.id),
          slotType: notificationManager.SlotType.SERVICE_INFORMATION,
          tapDismissed: true,
          actionButton: [
            {
              title: zh ? '已读' : 'Mark read',
              type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE
            }
          ],
          wantAgent: {
            pkgName: DITTO_BUNDLE_NAME,
            abilityName: DITTO_ABILITY_NAME,
            parameters: { action: 'openDitto', routineId: routine.id, cardId: targetCardId }
          }
        }
        reminderId = await reminderAgentManager.publishReminder(alarmReq)
      }
      dittoState.lastReminderError = ''
      if (reminderId >= 0) {
        await this.recordReminderLink(reminderId, routine.id, targetCardId)
        await this.ensureReminderStateSubscribed()
      }
      return reminderId
    } catch (error) {
      const err = error as BusinessError
      const code = err?.code !== undefined ? `${err.code}` : 'unknown'
      console.warn('DittoService', `publishReminder(agent) failed code=${code}: ${JSON.stringify(error)}`)
      if (code === '1700002') {
        dittoState.lastReminderError = zh ?
          '系统代理提醒未开通或超出配额（1700002），请在 AGC 后台申请「代理提醒」权限并重新签名' :
          'Agent reminder quota unavailable (1700002). Enable Reminder Agent in AGC and re-sign.'
      } else {
        dittoState.lastReminderError = zh ?
          `系统代理提醒注册失败（code=${code}）` :
          `System reminder failed (code=${code})`
      }
      return -1
    }
  }

  private async cancelReminder(reminderId: number): Promise<void> {
    if (reminderId < 0) {
      return
    }
    try {
      await reminderAgentManager.cancelReminder(reminderId)
    } catch (_error) {
    }
  }

  private async resyncAllReminders(): Promise<void> {
    const next: DittoRoutine[] = []
    for (let i = 0; i < dittoState.routines.length; i++) {
      const routine = this.cloneRoutine(dittoState.routines[i])
      await this.cancelReminder(routine.reminderId)
      const prepared = this.getPreparedCardForRoutine(routine.id)
      routine.reminderId = await this.publishReminder(routine, prepared, false)
      next.push(routine)
    }
    dittoState.routines = next
    await this.persistRoutines()
  }

  private buildReminderNotificationId(routineId: string): number {
    let hash = 0
    for (let i = 0; i < routineId.length; i++) {
      hash = (hash * 31 + routineId.charCodeAt(i)) % 900000000
    }
    return 3000000 + hash
  }
}

export function getDittoService(): DittoService {
  return DittoService.getInstance()
}
