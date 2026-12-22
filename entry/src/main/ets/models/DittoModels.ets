// XCube Ditto：主动式 / 定时 AI 的数据模型。
// 原则：草稿优先（不对外产生副作用）、按任务最小授权、全链路回执 + Token 预算熔断。

export enum DittoRoutineKind {
  // AI 主动关照：收集授权素材 + 模型整理简报
  AI_TASK = 'ai_task',
  // 普通提醒：零模型、零 Token，纯粹按时间计划触发提醒
  SIMPLE_REMINDER = 'simple_reminder'
}

export enum DittoTriggerKind {
  ONCE = 'once',
  DAILY = 'daily',
  WORKDAYS = 'workdays',
  WEEKLY = 'weekly',
  MONTHLY = 'monthly',
  COUNTDOWN = 'countdown',
  WATCH = 'watch',
  ON_OPEN = 'on_open',
  ON_KNOWLEDGE = 'on_knowledge'
}

// 每项关照只能访问显式勾选的能力；默认全部关闭。
export enum DittoCapability {
  // 🟢 公开联网检索
  WEB = 'web',
  // 🟡 只读获取已绑定邮箱的最新邮件（不修改已读状态、绝不发送）
  EMAIL = 'email',
  // 🟡 只读获取系统日历近期日程（绝不新建/修改/删除）
  CALENDAR = 'calendar',
  // 🟡 仅限知识库中新导入的文档
  KNOWLEDGE = 'knowledge',
  // 🟡 仅读取最近对话的标题与末条摘要，不读取完整聊天记录
  CONVERSATIONS = 'conversations'
}

export enum DittoCardKind {
  BRIEFING = 'briefing',
  FOLLOW_UP = 'follow_up',
  DIGEST = 'digest',
  DRAFT = 'draft',
  REMINDER = 'reminder'
}

export enum DittoCardStatus {
  NEW = 'new',
  // 已提前备稿完成的定时成品，到达 deliverAt 后自动转正展示
  SCHEDULED = 'scheduled',
  DONE = 'done',
  DISMISSED = 'dismissed'
}

export enum DittoRunReason {
  OPEN = 'open',
  MANUAL = 'manual',
  KNOWLEDGE = 'knowledge',
  REMINDER = 'reminder',
  WATCH = 'watch',
  SINGLE = 'single',
  PRE_PREPARE = 'pre_prepare'
}

export enum DittoRunOutcome {
  CARD = 'card',
  SKIPPED = 'skipped',
  FAILED = 'failed',
  BUDGET = 'budget'
}

export enum DittoMood {
  AWAKE = 'awake',
  HAPPY = 'happy',
  ASLEEP = 'asleep'
}

export enum DittoModelChoice {
  // 默认使用「标题生成模型」作为 Ditto 专用轻量模型
  LIGHT = 'light',
  CHAT = 'chat'
}

export interface DittoAttachedFile {
  id: string
  // 'knowledge' | 'local'
  source: string
  name: string
  // 知识库文档 ID（source === 'knowledge'）或本机沙箱路径（source === 'local'）
  ref: string
  size: number
  addedAt: number
}

export interface DittoRoutine {
  id: string
  // ai_task | simple_reminder
  kind: string
  title: string
  instruction: string
  trigger: string
  hour: number
  minute: number
  // 1 = 周一 … 7 = 周日（WEEKLY）
  weekday: number
  // 1 … 31（MONTHLY）
  dayOfMonth: number
  // YYYY-MM-DD（ONCE）
  onceDate: string
  // 倒计时分钟数（1…1440，COUNTDOWN）
  countdownMinutes: number
  // 倒计时目标结束时间戳（ms，COUNTDOWN）
  countdownTargetAt: number
  capabilities: string[]
  // 用户显式授权的参考文件（来自知识库或本机上传），模型按需读取
  attachedFiles: DittoAttachedFile[]
  searchQuery: string
  cardKind: string
  enabled: boolean
  remind: boolean
  // 响铃提醒（false = 普通通知，true = 响铃提醒）
  ringAlert: boolean
  // 锁屏隐藏提醒内容（开启后通知仅显示「您有新的未读消息」）
  hideContentOnLockScreen: boolean
  // 定时关照在约定时刻前使用 XCube 时自动静默备稿，到点直接推送成品
  prePrepare: boolean
  // 已为该计划时刻完成备稿（或确认需到点现做），避免重复触发
  preparedForAt: number
  maxOutputTokens: number
  // 「少推此类」后放慢频率：1 / 2 / 4 倍间隔
  quietFactor: number
  // 持续跟进（WATCH）配置与增量状态
  watchIntervalMinutes: number
  watchCriteria: string
  watchSnapshot: string
  seenFingerprints: string[]
  lastAlertAt: number
  createdAt: number
  lastRunAt: number
  reminderId: number
}

export interface DittoSource {
  kind: string
  title: string
  ref: string
}

export interface DittoCard {
  id: string
  routineId: string
  routineTitle: string
  kind: string
  title: string
  body: string
  sources: DittoSource[]
  createdAt: number
  // 提前备稿成品的预定推送时刻（0 表示普通即时卡片）
  deliverAt: number
  status: string
  receiptId: string
}

export interface DittoReceipt {
  id: string
  routineId: string
  routineTitle: string
  reason: string
  startedAt: number
  finishedAt: number
  accessed: string[]
  modelLabel: string
  promptTokens: number
  completionTokens: number
  totalTokens: number
  outcome: string
  note: string
}

export interface DittoMemoryItem {
  id: string
  text: string
  createdAt: number
}

export interface DittoSettings {
  onboarded: boolean
  dailyTokenBudget: number
  modelChoice: string
  remindersEnabled: boolean
  quietHoursEnabled: boolean
}

// 自然语言解析得到的「任务契约」草稿：用户确认前不会保存，也不会运行。
export interface DittoRoutineDraft {
  kind: string
  title: string
  instruction: string
  trigger: string
  hour: number
  minute: number
  weekday: number
  dayOfMonth: number
  onceDate: string
  countdownMinutes?: number
  capabilities: string[]
  attachedFiles?: DittoAttachedFile[]
  searchQuery: string
  cardKind: string
  maxOutputTokens: number
  remind: boolean
  ringAlert: boolean
  hideContentOnLockScreen: boolean
  prePrepare: boolean
  watchIntervalMinutes?: number
  watchCriteria?: string
}

export function createDefaultDittoSettings(): DittoSettings {
  const settings: DittoSettings = {
    onboarded: false,
    dailyTokenBudget: 100000,
    modelChoice: DittoModelChoice.CHAT,
    remindersEnabled: true,
    quietHoursEnabled: true
  }
  return settings
}

export function createDittoId(prefix: string): string {
  return `${prefix}_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 8)}`
}

export function isScheduledTrigger(trigger: string): boolean {
  return trigger === DittoTriggerKind.ONCE ||
    trigger === DittoTriggerKind.DAILY ||
    trigger === DittoTriggerKind.WORKDAYS ||
    trigger === DittoTriggerKind.WEEKLY ||
    trigger === DittoTriggerKind.MONTHLY
}

export function isWatchTrigger(trigger: string): boolean {
  return trigger === DittoTriggerKind.WATCH
}

export function isCountdownTrigger(trigger: string): boolean {
  return trigger === DittoTriggerKind.COUNTDOWN
}
