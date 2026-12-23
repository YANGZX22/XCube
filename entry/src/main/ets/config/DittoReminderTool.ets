// 聊天模式下召唤 Ditto 伙伴：支持直接拉起「AI 关照」（定时简报/持续跟进/事件触发），以及零模型消耗的「简单提醒」与「倒计时」。
import {
  ToolConfig,
  ToolDefinition,
  ToolFunction,
  ToolParameters,
  ToolPermissionLevel,
  ToolSourceType
} from '../models/ChatModels'
import {
  DittoCapability,
  DittoCardKind,
  DittoRoutineDraft,
  DittoRoutineKind,
  DittoTriggerKind,
  isCountdownTrigger,
  isWatchTrigger
} from '../models/DittoModels'
import {
  describeDittoCapability,
  describeDittoTrigger,
  getDittoService,
  getDittoState,
  resolveDefaultOnceDate
} from '../services/DittoService'
import { emitDittoReminderCreated } from '../services/DittoSignals'
import { ToolExecutor } from '../services/ToolRegistry'
import { isChineseAppLanguage } from '../utils/LocalizedTextUtils'

export const DITTO_CREATE_REMINDER_TOOL_ID: string = 'ditto_create_reminder'

interface DittoReminderToolArgs {
  mode?: string
  kind?: string
  title?: string
  name?: string
  instruction?: string
  note?: string
  description?: string
  schedule?: string
  trigger?: string
  repeat?: string
  hour?: number | string
  minute?: number | string
  time?: string
  date?: string
  once_date?: string
  weekday?: number | string
  day_of_month?: number | string
  duration_minutes?: number | string
  countdown_minutes?: number | string
  minutes?: number | string
  duration?: number | string
  capabilities?: string[] | string
  search_query?: string
  watch_interval_minutes?: number | string
  watch_criteria?: string
  pre_prepare?: boolean
  max_output_tokens?: number | string
  ring_alert?: boolean
  ring?: boolean
  hide_on_lock_screen?: boolean
  hide_content?: boolean
}

class DittoReminderToolSuccess {
  ok: boolean = true
  partner: string = 'Ditto'
  kind: string = ''
  routineId: string = ''
  title: string = ''
  schedule: string = ''
  capabilities: string[] = []
  alertStyle: string = ''
  hideOnLockScreen: boolean = false
  prePrepare: boolean = false
  systemReminderActive: boolean = false
  message: string = ''
}

class DittoReminderToolError {
  ok: boolean = false
  error: string = ''

  constructor(error: string) {
    this.error = error
  }
}

function parseIntInRange(value: number | string | undefined, min: number, max: number, fallback: number): number {
  if (value === undefined) {
    return fallback
  }
  const num = typeof value === 'number' ? value : Number(value)
  if (!Number.isFinite(num)) {
    return fallback
  }
  return Math.max(min, Math.min(max, Math.round(num)))
}

function normalizeScheduleKind(raw: string | undefined, isAiTask: boolean): string {
  const value = (raw ?? '').trim().toLowerCase()
  if (value === 'watch' || value === 'monitor' || value === 'continuous' || value === '持续跟进' || value === '持续关注') {
    return DittoTriggerKind.WATCH
  }
  if (value === 'on_open' || value === 'open' || value === '打开应用' || value === '每次打开') {
    return DittoTriggerKind.ON_OPEN
  }
  if (value === 'on_knowledge' || value === 'knowledge' || value === '知识库更新') {
    return DittoTriggerKind.ON_KNOWLEDGE
  }
  if (value === 'countdown' || value === 'timer' || value === '倒计时' || value === '计时') {
    return DittoTriggerKind.COUNTDOWN
  }
  if (value === 'once' || value === 'single' || value === 'one_time' || value === '仅一次') {
    return isAiTask ? DittoTriggerKind.DAILY : DittoTriggerKind.ONCE
  }
  if (value === 'workdays' || value === 'weekdays' || value === 'weekday' || value === '工作日') {
    return isAiTask ? DittoTriggerKind.DAILY : DittoTriggerKind.WORKDAYS
  }
  if (value === 'weekly' || value === 'week' || value === '每周') {
    return DittoTriggerKind.WEEKLY
  }
  if (value === 'monthly' || value === 'month' || value === '每月') {
    return isAiTask ? DittoTriggerKind.DAILY : DittoTriggerKind.MONTHLY
  }
  return DittoTriggerKind.DAILY
}

function normalizeCapabilitiesArg(raw: string[] | string | undefined): string[] {
  const list: string[] = []
  let items: string[] = []
  if (Array.isArray(raw)) {
    items = raw.map((v: string) => `${v ?? ''}`.trim().toLowerCase())
  } else if (typeof raw === 'string' && raw.trim() !== '') {
    items = raw.replace(/[\[\]"']/g, '').split(/[,，、\s]+/).map((v: string) => v.trim().toLowerCase())
  }
  for (let i = 0; i < items.length; i++) {
    const token = items[i]
    let mapped = ''
    if (token === 'web' || token === 'search' || token === '联网' || token === '搜索') {
      mapped = DittoCapability.WEB
    } else if (token === 'email' || token === 'mail' || token === '邮件' || token === '邮箱') {
      mapped = DittoCapability.EMAIL
    } else if (token === 'calendar' || token === 'schedule' || token === '日程' || token === '日历') {
      mapped = DittoCapability.CALENDAR
    } else if (token === 'knowledge' || token === 'kb' || token === '知识库') {
      mapped = DittoCapability.KNOWLEDGE
    } else if (token === 'conversations' || token === 'chats' || token === '对话') {
      mapped = DittoCapability.CONVERSATIONS
    }
    if (mapped !== '' && !list.includes(mapped)) {
      list.push(mapped)
    }
  }
  return list
}

export function resolveDittoToolCallMode(argumentsJson: string): string {
  try {
    const params = JSON.parse(argumentsJson) as DittoReminderToolArgs
    const explicitMode = (params.mode ?? params.kind ?? '').trim().toLowerCase()
    if (explicitMode === 'ai_task' || explicitMode === 'ai' || explicitMode === 'routine' ||
      explicitMode === 'watch' || explicitMode === 'ai关照' || explicitMode === 'ai 关照') {
      return 'ai_task'
    }
    if (explicitMode === 'countdown' || explicitMode === 'timer' || explicitMode === '倒计时') {
      return 'countdown'
    }
    if (explicitMode === 'simple_reminder' || explicitMode === 'reminder' || explicitMode === '简单提醒' || explicitMode === '普通提醒') {
      return 'reminder'
    }
    const rawSchedule = (params.schedule ?? params.trigger ?? params.repeat ?? '').trim().toLowerCase()
    if (rawSchedule === 'watch' || rawSchedule === 'monitor' || rawSchedule === 'on_open' || rawSchedule === 'on_knowledge') {
      return 'ai_task'
    }
    if (rawSchedule === 'countdown' || rawSchedule === 'timer' || rawSchedule === '倒计时') {
      return 'countdown'
    }
    const caps = normalizeCapabilitiesArg(params.capabilities)
    if (caps.length > 0 || (params.instruction ?? '').trim() !== '' ||
      (params.watch_criteria ?? '').trim() !== '' || (params.search_query ?? '').trim() !== '') {
      return 'ai_task'
    }
    const rawDuration = params.duration_minutes ?? params.countdown_minutes ?? params.minutes ?? params.duration
    if (rawDuration !== undefined && parseIntInRange(rawDuration, 1, 1440, -1) > 0 && rawSchedule === '') {
      return 'countdown'
    }
    return 'reminder'
  } catch (_error) {
    return 'reminder'
  }
}

export class DittoCreateReminderExecutor implements ToolExecutor {
  async execute(args: string): Promise<string> {
    try {
      const zh = isChineseAppLanguage()
      const params = JSON.parse(args) as DittoReminderToolArgs
      const resolvedMode = resolveDittoToolCallMode(args)
      const isAiTask = resolvedMode === 'ai_task'
      const title = (params.title ?? params.name ?? '').trim()
      const instruction = (params.instruction ?? params.note ?? params.description ?? '').trim()

      if (title === '' && (!isAiTask || instruction === '')) {
        return JSON.stringify(new DittoReminderToolError(zh ?
          '名称不能为空，请提供具体标题（如：早间科技热点、25 分钟专注、提醒喝水）。' :
          'Title is required (e.g. Morning tech briefing, 25-min focus, Drink water).'))
      }

      const rawDuration = params.duration_minutes ?? params.countdown_minutes ?? params.minutes ?? params.duration
      const parsedDuration = parseIntInRange(rawDuration, 1, 1440, -1)
      let trigger = normalizeScheduleKind(params.schedule ?? params.trigger ?? params.repeat, isAiTask)
      if (resolvedMode === 'countdown') {
        trigger = DittoTriggerKind.COUNTDOWN
      }
      const isCountdown = !isAiTask && isCountdownTrigger(trigger)
      const countdownMinutes = parsedDuration > 0 ? parsedDuration : 25

      let hour = parseIntInRange(params.hour, 0, 23, -1)
      let minute = parseIntInRange(params.minute, 0, 59, -1)
      if ((hour < 0 || minute < 0) && params.time !== undefined) {
        const match = params.time.trim().match(/^(\d{1,2})[:：](\d{1,2})/)
        if (match !== null) {
          if (hour < 0) {
            hour = parseIntInRange(Number(match[1]), 0, 23, 8)
          }
          if (minute < 0) {
            minute = parseIntInRange(Number(match[2]), 0, 59, 0)
          }
        }
      }
      if (hour < 0) {
        hour = 8
      }
      if (minute < 0) {
        minute = 0
      }

      const weekday = parseIntInRange(params.weekday, 1, 7, 1)
      const dayOfMonth = parseIntInRange(params.day_of_month, 1, 31, new Date().getDate())
      const rawDate = (params.date ?? params.once_date ?? '').trim()
      const onceDate = /^\d{4}-\d{1,2}-\d{1,2}$/.test(rawDate) ? rawDate : resolveDefaultOnceDate(hour, minute)
      const ringAlert = params.ring_alert === true || params.ring === true
      const hideOnLockScreen = params.hide_on_lock_screen === true || params.hide_content === true

      let capabilities = isAiTask ? normalizeCapabilitiesArg(params.capabilities) : []
      if (isAiTask && capabilities.length === 0) {
        // AI 关照未显式指定能力时，若为知识库触发默认仅开知识库，否则默认仅开公开联网检索（绿色安全级）
        capabilities = [trigger === DittoTriggerKind.ON_KNOWLEDGE ? DittoCapability.KNOWLEDGE : DittoCapability.WEB]
      }
      const watchIntervalMinutes = parseIntInRange(params.watch_interval_minutes, 20, 1440, 60)
      const watchCriteria = (params.watch_criteria ?? '').trim()
      const searchQuery = (params.search_query ?? '').trim()
      const prePrepare = isAiTask && !isWatchTrigger(trigger) &&
        (trigger === DittoTriggerKind.DAILY || trigger === DittoTriggerKind.WEEKLY) ?
        (params.pre_prepare !== false) : false
      const maxOutputTokens = parseIntInRange(params.max_output_tokens, 1200, 4096, 2400)

      const aiCardKind = isWatchTrigger(trigger) || capabilities.includes(DittoCapability.CONVERSATIONS) ?
        DittoCardKind.FOLLOW_UP :
        (capabilities.includes(DittoCapability.KNOWLEDGE) ? DittoCardKind.DIGEST : DittoCardKind.BRIEFING)

      const draft: DittoRoutineDraft = {
        kind: isAiTask ? DittoRoutineKind.AI_TASK : DittoRoutineKind.SIMPLE_REMINDER,
        title: (title !== '' ? title : instruction).substring(0, 24),
        instruction: (isAiTask ? (instruction !== '' ? instruction : title) : instruction).substring(0, 400),
        trigger: trigger,
        hour: hour,
        minute: minute,
        weekday: weekday,
        dayOfMonth: dayOfMonth,
        onceDate: onceDate,
        countdownMinutes: countdownMinutes,
        capabilities: capabilities,
        searchQuery: isAiTask ? searchQuery.substring(0, 80) : '',
        cardKind: isAiTask ? aiCardKind : DittoCardKind.REMINDER,
        maxOutputTokens: maxOutputTokens,
        remind: true,
        ringAlert: isAiTask ? false : ringAlert,
        hideContentOnLockScreen: isAiTask ? false : hideOnLockScreen,
        prePrepare: prePrepare,
        watchIntervalMinutes: watchIntervalMinutes,
        watchCriteria: isAiTask ? watchCriteria.substring(0, 120) : ''
      }

      const service = getDittoService()
      await service.ensureLoaded()
      if (!getDittoState().settings.onboarded) {
        await service.markOnboarded()
      }
      const routine = await service.addRoutine(draft)
      const scheduleText = describeDittoTrigger(routine.trigger, routine.hour, routine.minute, routine.weekday, zh,
        routine.dayOfMonth, routine.onceDate, routine.watchIntervalMinutes,
        routine.countdownMinutes, routine.countdownTargetAt)
      const alertText = routine.ringAlert ? (zh ? '响铃提醒' : 'Ring alarm') : (zh ? '普通通知' : 'Notification')
      const reminderError = getDittoState().lastReminderError

      if (isAiTask) {
        const capLabels = routine.capabilities.map((cap: string) => describeDittoCapability(cap, zh))
        const detailText = isWatchTrigger(routine.trigger) ?
          (zh ? `${scheduleText} · 正在建立首次基线` : `${scheduleText} · Establishing baseline`) :
          (zh ? `${scheduleText} · 正在准备首份卡片` : `${scheduleText} · Preparing first card`)
        emitDittoReminderCreated({
          routineId: routine.id,
          title: routine.title,
          scheduleText: scheduleText,
          ringAlert: false,
          isAiTask: true,
          detailText: detailText
        })
        // 异步启动首轮整理/建基线，不阻塞当前聊天回复。
        void service.runRoutineNow(routine.id)

        const out = new DittoReminderToolSuccess()
        out.kind = DittoRoutineKind.AI_TASK
        out.routineId = routine.id
        out.title = routine.title
        out.schedule = scheduleText
        out.capabilities = capLabels
        out.prePrepare = routine.prePrepare
        out.systemReminderActive = routine.reminderId >= 0
        out.message = zh ?
          `已拉起 Ditto AI 关照「${routine.title}」（${scheduleText}；授权范围：${capLabels.join('、')}${routine.prePrepare ? '；已开启提前静默备稿与届前自动更新' : ''}），Ditto 正在后台整理首份卡片/基线，可随时进入 Ditto 桌面查看或调整。` :
          `Started Ditto AI routine “${routine.title}” (${scheduleText}; permissions: ${capLabels.join(', ')}${routine.prePrepare ? '; pre-preparation enabled' : ''}). Ditto is preparing the first card/baseline in the background.`
        return JSON.stringify(out)
      }

      const kindLabel = isCountdown ? (zh ? '倒计时' : 'timer') : (zh ? '简单提醒' : 'reminder')
      emitDittoReminderCreated({
        routineId: routine.id,
        title: routine.title,
        scheduleText: scheduleText,
        ringAlert: routine.ringAlert,
        isAiTask: false
      })

      const out = new DittoReminderToolSuccess()
      out.kind = isCountdown ? 'countdown' : DittoRoutineKind.SIMPLE_REMINDER
      out.routineId = routine.id
      out.title = routine.title
      out.schedule = scheduleText
      out.alertStyle = alertText
      out.hideOnLockScreen = routine.hideContentOnLockScreen
      out.systemReminderActive = routine.reminderId >= 0
      out.message = reminderError !== '' ?
        (zh ?
          `已通过 Ditto 伙伴保存${kindLabel}「${routine.title}」（${scheduleText} · ${alertText}），但系统代理提醒提示：${reminderError}` :
          `Saved ${kindLabel} “${routine.title}” (${scheduleText} · ${alertText}) in Ditto, with system reminder notice: ${reminderError}`) :
        (zh ?
          `已召唤 Ditto 伙伴创建${kindLabel}「${routine.title}」（${scheduleText} · ${alertText}${routine.hideContentOnLockScreen ? ' · 锁屏隐藏内容' : ''}），零模型消耗。` :
          `Created ${kindLabel} “${routine.title}” (${scheduleText} · ${alertText}${routine.hideContentOnLockScreen ? ' · hidden on lock screen' : ''}) with Ditto (zero tokens).`)
      return JSON.stringify(out)
    } catch (error) {
      const msg = error instanceof Error ? error.message : JSON.stringify(error)
      return JSON.stringify(new DittoReminderToolError(isChineseAppLanguage() ? `拉起 Ditto 失败: ${msg}` : `Failed to invoke Ditto: ${msg}`))
    }
  }
}

export function createDittoReminderToolDefinition(): ToolDefinition {
  const parameters = new ToolParameters()
  const rawSchemaJson = `{
    "type": "object",
    "properties": {
      "mode": {
        "type": "string",
        "enum": ["ai_task", "reminder", "countdown"],
        "description": "Task mode: ai_task = proactive Ditto AI routine (web search, email/calendar/knowledge/chat summaries, or continuous watch); reminder = zero-token local scheduled reminder; countdown = local countdown timer."
      },
      "title": {
        "type": "string",
        "description": "Short title in the user's language (e.g., Morning Tech News, Track NVDA, 25-min Focus, Drink Water)."
      },
      "instruction": {
        "type": "string",
        "description": "Required for mode=ai_task: what Ditto should gather, summarize, or monitor in the user's language. Optional notification note for reminder/countdown."
      },
      "note": {
        "type": "string",
        "description": "Optional note shown in the reminder or timer notification body (in the user's language)."
      },
      "schedule": {
        "type": "string",
        "enum": ["watch", "daily", "weekly", "on_open", "on_knowledge", "once", "workdays", "monthly", "countdown"],
        "description": "Schedule/trigger: ai_task supports watch (continuous monitoring), daily, weekly, on_open, on_knowledge; reminder supports once, daily, workdays, weekly, monthly; countdown uses countdown."
      },
      "capabilities": {
        "type": "array",
        "items": {
          "type": "string",
          "enum": ["web", "email", "calendar", "knowledge", "conversations"]
        },
        "description": "Minimal read-only permissions for mode=ai_task: web (public web search & article reading), email (read-only inbox), calendar (read-only next 7 days), knowledge (read-only docs), conversations (read-only recent chats)."
      },
      "search_query": {
        "type": "string",
        "description": "Optional web search keywords when mode=ai_task includes web."
      },
      "watch_interval_minutes": {
        "type": "number",
        "description": "Patrol interval in minutes (20-1440) when schedule=watch: 30 recommended for stocks/prices, 60 for news, or custom minutes."
      },
      "watch_criteria": {
        "type": "string",
        "description": "Alert trigger condition when schedule=watch (in the user's language, e.g., price move > 3%, earnings, or major launch)."
      },
      "pre_prepare": {
        "type": "boolean",
        "description": "For scheduled ai_task (daily/weekly), whether to silently pre-prepare and auto-refresh drafts before delivery. Default true."
      },
      "duration_minutes": {
        "type": "number",
        "description": "Countdown duration in minutes (1-1440) when mode=countdown or schedule=countdown (e.g., 25 for a 25-minute timer)."
      },
      "hour": {
        "type": "number",
        "description": "24-hour clock hour (0-23), e.g. 9 for 9:00 AM, 15 for 3:00 PM."
      },
      "minute": {
        "type": "number",
        "description": "Minute (0-59). Default 0."
      },
      "date": {
        "type": "string",
        "description": "Date in YYYY-MM-DD format when schedule=once. Omit to pick the next upcoming occurrence today or tomorrow."
      },
      "weekday": {
        "type": "number",
        "description": "Day of week when schedule=weekly (1=Mon ... 7=Sun)."
      },
      "day_of_month": {
        "type": "number",
        "description": "Day of month when schedule=monthly (1-31)."
      },
      "ring_alert": {
        "type": "boolean",
        "description": "Alert style for reminder/countdown: false = standard notification (default), true = ring alarm."
      },
      "hide_on_lock_screen": {
        "type": "boolean",
        "description": "Whether to hide reminder/countdown details on the lock screen. Default false."
      }
    },
    "required": ["mode", "title", "schedule"]
  }`
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as object)

  const func = new ToolFunction(
    DITTO_CREATE_REMINDER_TOOL_ID,
    'Summon Ditto on-device to create a proactive AI routine (mode="ai_task": daily/weekly briefings, continuous watch for stocks/breaking news, on_open or on_knowledge triggers with minimal read-only permissions and pre-preparation), a zero-token local scheduled reminder (mode="reminder"), or a local countdown timer (mode="countdown"). Always write title, instruction, note, and watch_criteria in the same language as the user. A transparent approval card is shown before creation.',
    parameters
  )
  return new ToolDefinition(func)
}

export function createDittoReminderToolConfig(): ToolConfig {
  return new ToolConfig(
    DITTO_CREATE_REMINDER_TOOL_ID,
    'Ditto 伙伴',
    '召唤 Ditto 创建 AI 关照、定时提醒或倒计时。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    DITTO_CREATE_REMINDER_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.WRITE
  )
}
