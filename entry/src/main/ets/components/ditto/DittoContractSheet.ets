// Ditto 新建与编辑面板：顶部原生 SegButton 切换「AI 关照」「普通提醒」「倒计时」三个子页面。
import { SegmentButtonV2Items } from '@kit.ArkUI'
import { common } from '@kit.AbilityKit'
import { picker } from '@kit.CoreFileKit'
import { createDittoId, DittoAttachedFile, DittoCapability, DittoRoutineDraft, DittoRoutineKind,
  DittoTriggerKind, isCountdownTrigger } from '../../models/DittoModels'
import { describeDittoCapability, describeDittoTrigger, describeDittoWatchInterval, formatDittoDateKey, formatDittoTime,
  getDittoCapabilityLevel, getDittoService, getDittoWeekdayLabel, normalizeCountdownMinutes, normalizeWatchInterval,
  resolveDefaultOnceDate } from '../../services/DittoService'
import { getEmailService } from '../../services/EmailService'
import { getCalendarWriteService } from '../../services/CalendarWriteService'
import { getKnowledgeDocumentService, KnowledgeDocument } from '../../services/KnowledgeDocumentService'
import { getAppUiState } from '../../state/AppUiState'
import { isChineseAppLanguage, pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { DittoWideMaterialButton } from './DittoMaterialButtons'
import { HDS_SHEET_CONTENT_TOP_PADDING, HDS_SHEET_TITLE_BAR_HEIGHT, HdsSheetContainer } from '../HdsSheetContainer'
import { ImmersiveSegmentButton } from '../settings/ImmersiveSegmentButton'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import {
  createDittoSegmentItems,
  DITTO_BODY_FONT,
  DITTO_HEADING_FONT,
  DITTO_PINK,
  DITTO_SHEET_TITLE_FONT,
  ensureDittoFonts,
  DITTO_PINK_INK,
  DittoGlyph,
  getDittoCapabilitySymbol,
  getDittoGlyphResource,
  getDittoGlyphTile,
  getDittoLevelColor
} from './DittoTheme'

const CAPABILITIES: string[] = [
  DittoCapability.WEB,
  DittoCapability.EMAIL,
  DittoCapability.CALENDAR,
  DittoCapability.KNOWLEDGE,
  DittoCapability.CONVERSATIONS
]
const WEEKDAYS: number[] = [1, 2, 3, 4, 5, 6, 7]
const SIMPLE_TRIGGERS: string[] = [
  DittoTriggerKind.ONCE,
  DittoTriggerKind.DAILY,
  DittoTriggerKind.WORKDAYS,
  DittoTriggerKind.WEEKLY,
  DittoTriggerKind.MONTHLY
]
const TOKEN_CAPS: number[] = [1200, 2400, 4096]
const WATCH_INTERVAL_OPTIONS: number[] = [30, 60, 120, 240]
const COUNTDOWN_PRESET_MINUTES: number[] = [10, 25, 45, 60]
const TOP_SEGMENT_HEIGHT: number = 42

@ComponentV2
export struct DittoContractSheet {
  @Param draft: DittoRoutineDraft | null = null
  @Param isEditing: boolean = false
  @Param parsing: boolean = false
  @Param bottomInsetVp: number = 0
  @Event onConfirm: (draft: DittoRoutineDraft) => void = (_draft: DittoRoutineDraft): void => {}
  @Event onCancel: () => void = (): void => {}

  @Local private kind: string = DittoRoutineKind.AI_TASK
  @Local private title: string = ''
  @Local private instruction: string = ''
  @Local private trigger: string = DittoTriggerKind.DAILY
  @Local private hour: number = 8
  @Local private minute: number = 0
  @Local private weekday: number = 1
  @Local private dayOfMonth: number = 1
  @Local private onceDate: string = ''
  @Local private countdownMinutes: number = 25
  @Local private countdownMinutesText: string = '25'
  @Local private capabilities: string[] = []
  @Local private attachedFiles: DittoAttachedFile[] = []
  @Local private showKnowledgePicker: boolean = false
  @Local private knowledgeDocs: KnowledgeDocument[] = []
  @Local private knowledgeDocsLoading: boolean = false
  @Local private importingLocalFile: boolean = false
  @Local private fileActionError: string = ''
  @Local private searchQuery: string = ''
  @Local private maxOutputTokens: number = 2400
  @Local private remind: boolean = true
  @Local private ringAlert: boolean = false
  @Local private hideContentOnLockScreen: boolean = false
  @Local private prePrepare: boolean = true
  @Local private watchIntervalMinutes: number = 60
  @Local private watchIntervalText: string = '60'
  @Local private watchCriteria: string = ''
  @Local private emailConfigured: boolean = true
  @Local private calendarPermissionDenied: boolean = false
  @Local private clockMinuteTick: number = 0
  private cardKind: string = ''
  private seededFrom: DittoRoutineDraft | null = null
  private formScroller: Scroller = new Scroller()
  private clockTimer: number = -1

  // 原生 TabSegmentButtonV2 选项集（AI 关照放第一个）
  private readonly topModeItems: SegmentButtonV2Items = createDittoSegmentItems([
    pickLocalizedText('AI 关照', 'AI Routine'),
    pickLocalizedText('普通提醒', 'Reminder'),
    pickLocalizedText('倒计时', 'Timer')
  ])
  private readonly aiWakeCategoryItems: SegmentButtonV2Items = createDittoSegmentItems([
    pickLocalizedText('持续跟进', 'Watch'),
    pickLocalizedText('定时唤醒', 'Scheduled'),
    pickLocalizedText('事件触发', 'Event')
  ])
  private readonly aiScheduleCadenceItems: SegmentButtonV2Items = createDittoSegmentItems([
    pickLocalizedText('每天', 'Daily'),
    pickLocalizedText('每周', 'Weekly')
  ])
  private readonly aiEventTriggerItems: SegmentButtonV2Items = createDittoSegmentItems([
    pickLocalizedText('打开 XCube 时', 'On app open'),
    pickLocalizedText('导入新文档时', 'New file')
  ])
  private readonly watchIntervalItems: SegmentButtonV2Items = createDittoSegmentItems([
    pickLocalizedText('30分', '30m'),
    pickLocalizedText('1小时', '1h'),
    pickLocalizedText('2小时', '2h'),
    pickLocalizedText('4小时', '4h'),
    pickLocalizedText('自定义', 'Custom')
  ])
  private readonly tokenCapItems: SegmentButtonV2Items = createDittoSegmentItems([
    pickLocalizedText('精简', 'Brief'),
    pickLocalizedText('标准', 'Standard'),
    pickLocalizedText('详尽', 'Detailed')
  ])
  private readonly simpleScheduleItems: SegmentButtonV2Items = createDittoSegmentItems([
    pickLocalizedText('仅一次', 'Once'),
    pickLocalizedText('每天', 'Daily'),
    pickLocalizedText('工作日', 'Weekdays'),
    pickLocalizedText('每周', 'Weekly'),
    pickLocalizedText('每月', 'Monthly')
  ])
  private readonly countdownPresetItems: SegmentButtonV2Items = createDittoSegmentItems([
    pickLocalizedText('10分', '10m'),
    pickLocalizedText('25分', '25m'),
    pickLocalizedText('45分', '45m'),
    pickLocalizedText('60分', '60m'),
    pickLocalizedText('自定义', 'Custom')
  ])
  private readonly alertStyleItems: SegmentButtonV2Items = createDittoSegmentItems([
    pickLocalizedText('普通通知', 'Notification'),
    pickLocalizedText('响铃提醒', 'Ring alarm')
  ])

  aboutToAppear(): void {
    this.seed()
    void this.refreshEmailStatus()
    this.clockTimer = setInterval((): void => {
      if (this.isCountdown) {
        this.clockMinuteTick += 1
      }
    }, 30000)
  }

  aboutToDisappear(): void {
    if (this.clockTimer !== -1) {
      clearInterval(this.clockTimer)
      this.clockTimer = -1
    }
  }

  private async refreshEmailStatus(): Promise<void> {
    try {
      const emailService = getEmailService()
      await emailService.loadConfig()
      this.emailConfigured = emailService.isConfigured()
    } catch (_error) {
      this.emailConfigured = false
    }
  }

  @Monitor('draft')
  onDraftChanged(): void {
    this.seed()
  }

  private seed(): void {
    const draft = this.draft
    if (draft === null) {
      this.seededFrom = null
      return
    }
    if (draft === this.seededFrom) {
      return
    }
    this.seededFrom = draft
    this.kind = (draft.kind === DittoRoutineKind.SIMPLE_REMINDER || isCountdownTrigger(draft.trigger)) ?
      DittoRoutineKind.SIMPLE_REMINDER : DittoRoutineKind.AI_TASK
    this.title = draft.title
    this.instruction = draft.instruction
    this.trigger = draft.trigger
    this.hour = draft.hour
    this.minute = draft.minute
    this.weekday = draft.weekday
    this.dayOfMonth = draft.dayOfMonth >= 1 && draft.dayOfMonth <= 31 ? draft.dayOfMonth : new Date().getDate()
    this.onceDate = draft.onceDate.trim() !== '' ? draft.onceDate.trim() : resolveDefaultOnceDate(draft.hour, draft.minute)
    this.countdownMinutes = normalizeCountdownMinutes(draft.countdownMinutes)
    this.countdownMinutesText = `${this.countdownMinutes}`
    this.capabilities = draft.capabilities.slice()
    this.attachedFiles = draft.attachedFiles !== undefined ? draft.attachedFiles.slice() : []
    this.showKnowledgePicker = false
    this.fileActionError = ''
    this.searchQuery = draft.searchQuery
    this.maxOutputTokens = draft.maxOutputTokens
    this.remind = draft.remind
    this.ringAlert = draft.ringAlert
    this.hideContentOnLockScreen = draft.hideContentOnLockScreen
    this.prePrepare = draft.prePrepare !== false
    this.watchIntervalMinutes = normalizeWatchInterval(draft.watchIntervalMinutes)
    this.watchIntervalText = `${this.watchIntervalMinutes}`
    this.watchCriteria = draft.watchCriteria ?? ''
    this.cardKind = draft.cardKind
  }

  private get zh(): boolean {
    return isChineseAppLanguage()
  }

  private get dark(): boolean {
    return getAppUiState().isDarkMode
  }

  private get fieldBg(): string {
    return this.dark ? '#14FFFFFF' : '#0A1E1433'
  }

  private get tileBg(): string {
    return this.dark ? '#14FFFFFF' : '#0D1E1433'
  }

  private get cardBg(): string {
    return this.dark ? '#14FFFFFF' : '#D9FFFFFF'
  }

  private get cardBorder(): string {
    return this.dark ? '#1AFFFFFF' : '#121E1433'
  }

  private get dividerColor(): string {
    return this.dark ? '#1CFFFFFF' : '#121E1433'
  }

  private get isCountdown(): boolean {
    return this.kind === DittoRoutineKind.SIMPLE_REMINDER && isCountdownTrigger(this.trigger)
  }

  private get isSimple(): boolean {
    return this.kind === DittoRoutineKind.SIMPLE_REMINDER && !isCountdownTrigger(this.trigger)
  }

  // 0 = AI 关照，1 = 普通提醒，2 = 倒计时
  private get activeModeIndex(): number {
    if (this.isCountdown) {
      return 2
    }
    if (this.isSimple) {
      return 1
    }
    return 0
  }

  // AI 关照唤醒大类：0 = 持续跟进，1 = 定时唤醒，2 = 事件触发
  private get aiWakeCategoryIndex(): number {
    if (this.trigger === DittoTriggerKind.WATCH) {
      return 0
    }
    if (this.trigger === DittoTriggerKind.ON_OPEN || this.trigger === DittoTriggerKind.ON_KNOWLEDGE) {
      return 2
    }
    return 1
  }

  private get watchIntervalIndex(): number {
    const idx = WATCH_INTERVAL_OPTIONS.indexOf(this.watchIntervalMinutes)
    return idx >= 0 ? idx : WATCH_INTERVAL_OPTIONS.length
  }

  private applyWatchIntervalMinutes(value: number): void {
    const clamped = normalizeWatchInterval(value)
    this.watchIntervalMinutes = clamped
    this.watchIntervalText = `${clamped}`
  }

  private async toggleKnowledgePicker(): Promise<void> {
    this.fileActionError = ''
    if (this.showKnowledgePicker) {
      this.showKnowledgePicker = false
      return
    }
    this.showKnowledgePicker = true
    this.knowledgeDocsLoading = true
    try {
      const docs = await getKnowledgeDocumentService().listDocuments()
      this.knowledgeDocs = docs
        .filter((doc: KnowledgeDocument) => doc.status === 'ready' || doc.chunkCount > 0)
        .sort((a: KnowledgeDocument, b: KnowledgeDocument) => b.createdAt - a.createdAt)
    } catch (_error) {
      this.knowledgeDocs = []
    } finally {
      this.knowledgeDocsLoading = false
    }
  }

  private isKnowledgeDocAttached(docId: string): boolean {
    return this.attachedFiles.some((file: DittoAttachedFile) => file.source === 'knowledge' && file.ref === docId)
  }

  private toggleKnowledgeDoc(doc: KnowledgeDocument): void {
    this.fileActionError = ''
    if (this.isKnowledgeDocAttached(doc.id)) {
      this.attachedFiles = this.attachedFiles.filter((file: DittoAttachedFile) =>
        !(file.source === 'knowledge' && file.ref === doc.id))
      return
    }
    if (this.attachedFiles.length >= 10) {
      this.fileActionError = this.zh ? '最多可授权 10 个参考文件' : 'Up to 10 reference files per routine'
      return
    }
    const name = doc.title.trim() !== '' ? doc.title.trim() : doc.originalName
    const nextFile: DittoAttachedFile = {
      id: createDittoId('df'),
      source: 'knowledge',
      name: name,
      ref: doc.id,
      size: doc.size,
      addedAt: Date.now()
    }
    this.attachedFiles = this.attachedFiles.concat([nextFile])
  }

  private async pickLocalFiles(): Promise<void> {
    if (this.importingLocalFile) {
      return
    }
    const remaining = 10 - this.attachedFiles.length
    if (remaining <= 0) {
      this.fileActionError = this.zh ? '最多可授权 10 个参考文件' : 'Up to 10 reference files per routine'
      return
    }
    const context = this.getUIContext().getHostContext() as common.Context | undefined
    if (context === undefined) {
      return
    }
    this.fileActionError = ''
    try {
      const options = new picker.DocumentSelectOptions()
      options.maxSelectNumber = Math.min(5, remaining)
      options.fileSuffixFilters = [
        '.pdf', '.docx', '.xlsx', '.pptx', '.txt', '.md', '.markdown',
        '.json', '.csv', '.jpg', '.jpeg', '.png', '.webp', '.bmp'
      ]
      const uris = await new picker.DocumentViewPicker(context).select(options)
      if (uris.length === 0) {
        return
      }
      this.importingLocalFile = true
      const added: DittoAttachedFile[] = []
      for (let i = 0; i < uris.length; i++) {
        const imported = await getDittoService().importLocalAttachedFile(context, uris[i])
        added.push(imported)
      }
      this.attachedFiles = this.attachedFiles.concat(added)
    } catch (error) {
      const msg = error instanceof Error ? error.message : `${error}`
      if (!/cancel/i.test(msg)) {
        this.fileActionError = this.zh ? `上传文件失败：${msg}` : `Upload failed: ${msg}`
      }
    } finally {
      this.importingLocalFile = false
    }
  }

  private removeAttachedFile(id: string): void {
    this.attachedFiles = this.attachedFiles.filter((file: DittoAttachedFile) => file.id !== id)
  }

  private get tokenCapIndex(): number {
    const idx = TOKEN_CAPS.indexOf(this.maxOutputTokens)
    return idx >= 0 ? idx : 1
  }

  private get simpleScheduleIndex(): number {
    const idx = SIMPLE_TRIGGERS.indexOf(this.trigger)
    return idx >= 0 ? idx : 1
  }

  private get countdownPresetIndex(): number {
    const idx = COUNTDOWN_PRESET_MINUTES.indexOf(this.countdownMinutes)
    return idx >= 0 ? idx : COUNTDOWN_PRESET_MINUTES.length
  }

  private get canConfirm(): boolean {
    if (this.isCountdown) {
      return this.countdownMinutes >= 1
    }
    if (this.isSimple) {
      return this.title.trim() !== ''
    }
    return this.instruction.trim() !== ''
  }

  private isScheduled(): boolean {
    return this.trigger === DittoTriggerKind.ONCE ||
      this.trigger === DittoTriggerKind.DAILY ||
      this.trigger === DittoTriggerKind.WORKDAYS ||
      this.trigger === DittoTriggerKind.WEEKLY ||
      this.trigger === DittoTriggerKind.MONTHLY
  }

  private applyCountdownMinutes(value: number): void {
    const clamped = normalizeCountdownMinutes(value)
    this.countdownMinutes = clamped
    this.countdownMinutesText = `${clamped}`
  }

  private formatCountdownReadout(): string {
    const mins = normalizeCountdownMinutes(this.countdownMinutes)
    const hours = Math.floor(mins / 60)
    const rem = mins % 60
    const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`
    if (hours > 0) {
      return `${hours}:${pad(rem)}:00`
    }
    return `${pad(rem)}:00`
  }

  private formatEstimatedEndClock(): string {
    const _tick = this.clockMinuteTick
    if (_tick < 0) {
      return ''
    }
    const target = new Date(Date.now() + normalizeCountdownMinutes(this.countdownMinutes) * 60 * 1000)
    return formatDittoTime(target.getHours(), target.getMinutes())
  }

  private selectTopMode(index: number): void {
    if (index === this.activeModeIndex) {
      return
    }
    this.formScroller.scrollEdge(Edge.Top)
    this.getUIContext().animateTo({ duration: 220, curve: Curve.FastOutSlowIn }, (): void => {
      if (index === 0) {
        this.kind = DittoRoutineKind.AI_TASK
        if (this.trigger === DittoTriggerKind.COUNTDOWN || this.trigger === DittoTriggerKind.ONCE ||
          this.trigger === DittoTriggerKind.WORKDAYS || this.trigger === DittoTriggerKind.MONTHLY) {
          this.trigger = DittoTriggerKind.DAILY
        }
        if (this.instruction.trim() === '' && this.title.trim() !== '') {
          this.instruction = this.title.trim()
        }
      } else if (index === 1) {
        this.kind = DittoRoutineKind.SIMPLE_REMINDER
        if (!this.isScheduled()) {
          this.trigger = DittoTriggerKind.DAILY
        }
        this.remind = true
      } else {
        this.kind = DittoRoutineKind.SIMPLE_REMINDER
        this.trigger = DittoTriggerKind.COUNTDOWN
        this.remind = true
        this.applyCountdownMinutes(this.countdownMinutes)
      }
    })
  }

  private selectAiWakeCategory(index: number): void {
    if (index === this.aiWakeCategoryIndex) {
      return
    }
    if (index === 0) {
      this.trigger = DittoTriggerKind.WATCH
    } else if (index === 2) {
      if (this.trigger !== DittoTriggerKind.ON_OPEN && this.trigger !== DittoTriggerKind.ON_KNOWLEDGE) {
        this.trigger = DittoTriggerKind.ON_OPEN
      }
    } else {
      if (this.trigger !== DittoTriggerKind.DAILY && this.trigger !== DittoTriggerKind.WEEKLY) {
        this.trigger = DittoTriggerKind.DAILY
      }
    }
  }

  private shiftOnceDate(deltaDays: number): void {
    const match = this.onceDate.match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/)
    const base = match !== null ?
      new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3])) : new Date()
    base.setDate(base.getDate() + deltaDays)
    const today = new Date()
    today.setHours(0, 0, 0, 0)
    if (base.getTime() < today.getTime()) {
      this.onceDate = formatDittoDateKey(today)
      return
    }
    this.onceDate = formatDittoDateKey(base)
  }

  private setOnceOffset(daysFromToday: number): void {
    const date = new Date()
    date.setDate(date.getDate() + daysFromToday)
    this.onceDate = formatDittoDateKey(date)
  }

  private isOnceOffset(daysFromToday: number): boolean {
    const date = new Date()
    date.setDate(date.getDate() + daysFromToday)
    return this.onceDate === formatDittoDateKey(date)
  }

  private setCapability(capability: string, enabled: boolean): void {
    const has = this.capabilities.includes(capability)
    if (enabled && !has) {
      this.capabilities = this.capabilities.concat([capability])
      if (capability === DittoCapability.CALENDAR) {
        this.calendarPermissionDenied = false
        void getCalendarWriteService().requestReadCalendarPermission().then((granted: boolean): void => {
          this.calendarPermissionDenied = !granted
        })
      }
    } else if (!enabled && has) {
      this.capabilities = this.capabilities.filter((item: string) => item !== capability)
      if (capability === DittoCapability.CALENDAR) {
        this.calendarPermissionDenied = false
      }
    }
  }

  private buildDraft(): DittoRoutineDraft {
    const isSimpleLike = this.isSimple || this.isCountdown
    const countdownMins = normalizeCountdownMinutes(this.countdownMinutes)
    const resolvedTitle = this.title.trim() !== '' ? this.title.trim() :
      (this.isCountdown ? (this.zh ? `${countdownMins} 分钟倒计时` : `${countdownMins}-min countdown`) : '')
    const draft: DittoRoutineDraft = {
      kind: isSimpleLike ? DittoRoutineKind.SIMPLE_REMINDER : DittoRoutineKind.AI_TASK,
      title: resolvedTitle,
      instruction: this.instruction.trim(),
      trigger: this.isCountdown ? DittoTriggerKind.COUNTDOWN : this.trigger,
      hour: this.hour,
      minute: this.minute,
      weekday: this.weekday,
      dayOfMonth: this.dayOfMonth,
      onceDate: this.onceDate.trim() !== '' ? this.onceDate.trim() : resolveDefaultOnceDate(this.hour, this.minute),
      countdownMinutes: countdownMins,
      capabilities: isSimpleLike ? [] : this.capabilities.slice(),
      attachedFiles: isSimpleLike ? [] : this.attachedFiles.slice(),
      searchQuery: isSimpleLike ? '' : this.searchQuery.trim(),
      cardKind: this.cardKind,
      maxOutputTokens: this.maxOutputTokens,
      remind: isSimpleLike ? true : this.remind,
      ringAlert: this.ringAlert,
      hideContentOnLockScreen: this.hideContentOnLockScreen,
      prePrepare: isSimpleLike || this.trigger === DittoTriggerKind.WATCH ? false : this.prePrepare,
      watchIntervalMinutes: this.watchIntervalMinutes,
      watchCriteria: this.watchCriteria.trim()
    }
    return draft
  }

  private getCapabilityNote(capability: string): string {
    if (capability === DittoCapability.WEB) {
      return this.zh ? '公开信息 · 只读' : 'Public · read only'
    }
    if (capability === DittoCapability.EMAIL) {
      return this.zh ? '已绑定收件箱 · 只读不发送' : 'Connected inbox · read only, never sends'
    }
    if (capability === DittoCapability.CALENDAR) {
      return this.zh ? '系统日历未来 7 天 · 只读不修改' : 'Next 7 days calendar · read only'
    }
    return this.zh ? '指定本地内容 · 只读' : 'Chosen local content · read only'
  }

  private getSheetTitle(): string {
    if (this.isEditing) {
      if (this.isCountdown) {
        return this.zh ? '编辑倒计时' : 'Edit timer'
      }
      return this.isSimple ? (this.zh ? '编辑提醒' : 'Edit reminder') : (this.zh ? '编辑关照项' : 'Edit routine')
    }
    if (this.isCountdown) {
      return this.zh ? '新建倒计时' : 'New timer'
    }
    return this.isSimple ? (this.zh ? '新建提醒' : 'New reminder') : (this.zh ? '新建关照' : 'New routine')
  }

  private getConfirmButtonLabel(): string {
    if (this.isEditing) {
      return this.zh ? '保存修改' : 'Save changes'
    }
    return this.zh ? '确认，交给 Ditto' : 'Confirm, hand to Ditto'
  }

  // ---------------------------------------------------------------------------
  // 公共基础组件

  private getSectionTrailing(trailingKind: string): string {
    switch (trailingKind) {
      case 'wake':
        return describeDittoTrigger(this.trigger, this.hour, this.minute, this.weekday, this.zh,
          this.dayOfMonth, this.onceDate, this.watchIntervalMinutes)
      case 'allow': {
        const capCount = this.capabilities.length
        const fileCount = this.attachedFiles.length
        if (capCount === 0 && fileCount === 0) {
          return this.zh ? '未授权' : 'None'
        }
        if (capCount > 0 && fileCount > 0) {
          return this.zh ? `已选 ${capCount} 项 · ${fileCount} 个文件` : `${capCount} · ${fileCount} file(s)`
        }
        if (capCount > 0) {
          return this.zh ? `已选 ${capCount} 项` : `${capCount} selected`
        }
        return this.zh ? `已选 ${fileCount} 个文件` : `${fileCount} file(s)`
      }
      case 'record':
        return `${this.maxOutputTokens} tokens`
      case 'alert': {
        const base = this.ringAlert ? (this.zh ? '响铃提醒' : 'Ring alarm') : (this.zh ? '普通通知' : 'Notification')
        return this.hideContentOnLockScreen ? `${base} · ${this.zh ? '锁屏隐藏' : 'Private'}` : base
      }
      case 'countdown':
        return this.zh ? `预计 ${this.formatEstimatedEndClock()} 结束` : `Ends ~${this.formatEstimatedEndClock()}`
      case 'local_zero':
        return this.zh ? '零模型 · 0 Token' : 'Local · 0 tokens'
      default:
        return ''
    }
  }

  @Builder
  private SectionHeader(glyph: string, title: string, trailingKind: string = '', topMargin: number = 18) {
    Row({ space: 8 }) {
      Stack() {
        Image(getDittoGlyphResource(glyph))
          .width(14)
          .height(14)
      }
      .width(24)
      .height(24)
      .borderRadius(8)
      .backgroundColor(getDittoGlyphTile(glyph, this.dark))

      Text(title)
        .fontFamily(DITTO_HEADING_FONT)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
        .layoutWeight(1)

      if (trailingKind !== '') {
        Text(this.getSectionTrailing(trailingKind))
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(11.5)
          .fontColor($r('app.color.text_tertiary'))
          .fontFeature('"tnum" on')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .padding({ left: 2, right: 2 })
    .margin({ top: topMargin, bottom: 8 })
  }

  @Builder
  private OnceOffsetPill(days: number, zhLabel: string, enLabel: string) {
    Text(this.zh ? zhLabel : enLabel)
      .fontFamily(DITTO_BODY_FONT)
      .fontSize(12)
      .fontWeight(this.isOnceOffset(days) ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.isOnceOffset(days) ? DITTO_PINK_INK : $r('app.color.text_secondary'))
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .borderRadius(9)
      .backgroundColor(this.isOnceOffset(days) ? DITTO_PINK : this.tileBg)
      .onClick((): void => this.setOnceOffset(days))
  }

  @Builder
  private WeekdayCircle(day: number) {
    Stack() {
      Text(getDittoWeekdayLabel(day, this.zh).replace('周', ''))
        .fontFamily(DITTO_BODY_FONT)
        .fontSize(13)
        .fontWeight(this.weekday === day ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.weekday === day ? DITTO_PINK_INK : $r('app.color.text_primary'))
    }
    .width(34)
    .height(34)
    .borderRadius(17)
    .backgroundColor(this.weekday === day ? DITTO_PINK : this.tileBg)
    .onClick((): void => {
      this.weekday = day
    })
  }

  @Builder
  private TimeUnitStepper(isHour: boolean, minuteStep: number = 15) {
    Row({ space: 0 }) {
      Stack() {
        SymbolGlyph($r('sys.symbol.minus'))
          .fontSize(14)
          .fontColor([$r('app.color.text_secondary')])
      }
      .width(28)
      .height(34)
      .onClick((): void => {
        if (isHour) {
          this.hour = (this.hour + 23) % 24
        } else {
          this.minute = (this.minute + (60 - minuteStep)) % 60
        }
      })

      Text(isHour ? formatDittoTime(this.hour, 0).substring(0, 2) : formatDittoTime(0, this.minute).substring(3))
        .fontFamily(DITTO_BODY_FONT)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .fontFeature('"tnum" on')
        .width(28)
        .textAlign(TextAlign.Center)

      Stack() {
        SymbolGlyph($r('sys.symbol.plus'))
          .fontSize(14)
          .fontColor([$r('app.color.text_secondary')])
      }
      .width(28)
      .height(34)
      .onClick((): void => {
        if (isHour) {
          this.hour = (this.hour + 1) % 24
        } else {
          this.minute = (this.minute + minuteStep) % 60
        }
      })
    }
    .height(34)
    .borderRadius(10)
    .backgroundColor(this.tileBg)
  }

  @Builder
  private AlertAndPrivacySection() {
    this.SectionHeader(DittoGlyph.SHIELD, this.zh ? '提醒方式与隐私' : 'Alert & privacy', 'alert')

    Column({ space: 0 }) {
      ImmersiveSegmentButton({
        items: this.alertStyleItems,
        selectedIndex: this.ringAlert ? 1 : 0,
        allowMaterial: false,
        accentIndicator: true,
        accentColor: DITTO_PINK,
        trackBackgroundColor: this.tileBg,
        selectedFontWeight: FontWeight.Medium,
        onSelectIndex: (index: number): void => {
          this.ringAlert = index === 1
        }
      })

      Divider()
        .color(this.dividerColor)
        .margin({ top: 14, bottom: 12 })

      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text(this.zh ? '锁屏隐藏提醒内容' : 'Hide details on lock screen')
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(14.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          Text(this.zh ? '通知仅显示「您有新的未读消息」' :
            'Shows “You have a new unread message” only')
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(11.5)
            .lineHeight(16)
            .fontColor($r('app.color.text_secondary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.hideContentOnLockScreen })
          .selectedColor(DITTO_PINK)
          .systemMaterial(createAppImmersiveMaterial())
          .switchPointColor(Color.White)
          .onChange((isOn: boolean): void => {
            this.hideContentOnLockScreen = isOn
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(14)
    .borderRadius(20)
    .backgroundColor(this.cardBg)
    .border({ width: 0.5, color: this.cardBorder })
  }

  @Builder
  private CapabilityRow(capability: string) {
    Column({ space: 0 }) {
      Row({ space: 12 }) {
        Stack() {
          SymbolGlyph(getDittoCapabilitySymbol(capability))
            .fontSize(17)
            .fontColor([$r('app.color.text_primary')])
        }
        .width(34)
        .height(34)
        .borderRadius(10)
        .backgroundColor(this.tileBg)

        Column({ space: 3 }) {
          Text(describeDittoCapability(capability, this.zh))
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(14.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          Row({ space: 5 }) {
            Circle()
              .width(6)
              .height(6)
              .fill(getDittoLevelColor(getDittoCapabilityLevel(capability)))
            Text(this.getCapabilityNote(capability))
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(11.5)
              .fontColor($r('app.color.text_secondary'))
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.capabilities.includes(capability) })
          .selectedColor(DITTO_PINK)
          .systemMaterial(createAppImmersiveMaterial())
          .switchPointColor(Color.White)
          .onChange((isOn: boolean): void => {
            this.setCapability(capability, isOn)
          })
      }
      .width('100%')
      .padding({ top: 12, bottom: 12 })

      if (capability === DittoCapability.EMAIL && this.capabilities.includes(DittoCapability.EMAIL) && !this.emailConfigured) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
            .fontSize(14)
            .fontColor(['#F2A93B'])
          Text(this.zh ? '尚未绑定邮箱，请先在「设置 → 工具中心 → 邮箱」中完成配置' :
            'No email connected yet — set it up in Settings → Tools → Email')
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(12)
            .lineHeight(17)
            .fontColor('#F2A93B')
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .margin({ bottom: 12 })
        .borderRadius(10)
        .backgroundColor(this.dark ? '#1EF2A93B' : '#18F2A93B')
      }

      if (capability === DittoCapability.CALENDAR && this.capabilities.includes(DittoCapability.CALENDAR) && this.calendarPermissionDenied) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
            .fontSize(14)
            .fontColor(['#F2A93B'])
          Text(this.zh ? '未授予系统日历读取权限，请在系统设置中允许 XCube 访问日历' :
            'Calendar read permission was denied — enable it in System Settings')
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(12)
            .lineHeight(17)
            .fontColor('#F2A93B')
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .margin({ bottom: 12 })
        .borderRadius(10)
        .backgroundColor(this.dark ? '#1EF2A93B' : '#18F2A93B')
      }

      if (capability === DittoCapability.WEB && this.capabilities.includes(DittoCapability.WEB)) {
        Column({ space: 6 }) {
          Text(this.zh ? '联网检索关键词（可选）' : 'Search keywords (optional)')
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
          TextInput({ text: this.searchQuery, placeholder: this.zh ? '留空则按指令自动提炼检索词…' : 'Leave blank to derive from instruction…' })
            .fontFamily(DITTO_BODY_FONT)
            .placeholderFont({ size: 14, family: DITTO_BODY_FONT })
            .width('100%')
            .height(40)
            .fontSize(14)
            .fontColor($r('app.color.text_primary'))
            .placeholderColor($r('app.color.text_tertiary'))
            .caretColor(DITTO_PINK)
            .borderRadius(10)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(this.fieldBg)
            .onChange((value: string): void => {
              this.searchQuery = value
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ bottom: 12 })
      }
    }
    .width('100%')
  }

  // ---------------------------------------------------------------------------
  // 子页面 1：AI 关照

  @Builder
  private AiTaskForm() {
    Column({ space: 0 }) {
      // 1. 关照内容
      this.SectionHeader(DittoGlyph.SPARK, this.zh ? '关照内容' : 'What Ditto does', '', 4)
      Column({ space: 0 }) {
        Text(this.zh ? '关照项名称' : 'Routine name')
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .margin({ bottom: 6 })

        TextInput({ text: this.title, placeholder: this.zh ? '早间热点新闻 / 盯紧英伟达股价' : 'e.g. Morning briefing / Track NVDA' })
          .fontFamily(DITTO_BODY_FONT)
          .placeholderFont({ size: 15, family: DITTO_BODY_FONT })
          .width('100%')
          .height(42)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .caretColor(DITTO_PINK)
          .backgroundColor(this.fieldBg)
          .borderRadius(12)
          .padding({ left: 12, right: 12 })
          .onChange((value: string): void => {
            this.title = value
          })

        Divider()
          .color(this.dividerColor)
          .margin({ top: 14, bottom: 12 })

        Text(this.zh ? '要做什么' : 'Instructions')
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .margin({ bottom: 6 })

        TextArea({
          text: this.instruction,
          placeholder: this.zh ? '描述 Ditto 每次醒来需要帮你搜集、整理或盯紧的内容…' : 'Describe what Ditto should gather, summarize, or watch…'
        })
          .fontFamily(DITTO_BODY_FONT)
          .placeholderFont({ size: 14, family: DITTO_BODY_FONT })
          .width('100%')
          .fontSize(14)
          .lineHeight(21)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .caretColor(DITTO_PINK)
          .backgroundColor(this.fieldBg)
          .borderRadius(12)
          .padding({ left: 12, right: 12, top: 10, bottom: 10 })
          .constraintSize({ minHeight: 84, maxHeight: 156 })
          .onChange((value: string): void => {
            this.instruction = value
          })
      }
      .width('100%')
      .padding(14)
      .alignItems(HorizontalAlign.Start)
      .borderRadius(20)
      .backgroundColor(this.cardBg)
      .border({ width: 0.5, color: this.cardBorder })

      // 2. 唤醒时机
      this.SectionHeader(DittoGlyph.WAKE, this.zh ? '唤醒时机' : 'Wake schedule', 'wake')
      Column({ space: 0 }) {
        ImmersiveSegmentButton({
          items: this.aiWakeCategoryItems,
          selectedIndex: this.aiWakeCategoryIndex,
          allowMaterial: false,
          accentIndicator: true,
          accentColor: DITTO_PINK,
          trackBackgroundColor: this.tileBg,
          selectedFontWeight: FontWeight.Medium,
          onSelectIndex: (index: number): void => this.selectAiWakeCategory(index)
        })

        if (this.aiWakeCategoryIndex === 0) {
          // 持续跟进
          Divider()
            .color(this.dividerColor)
            .margin({ top: 14, bottom: 12 })

          Column({ space: 10 }) {
            Row() {
              Text(this.zh ? '巡检频率' : 'Patrol interval')
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(13.5)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text(describeDittoWatchInterval(this.watchIntervalMinutes, this.zh))
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(12)
                .fontColor(DITTO_PINK)
            }
            .width('100%')

            ImmersiveSegmentButton({
              items: this.watchIntervalItems,
              selectedIndex: this.watchIntervalIndex,
              allowMaterial: false,
              accentIndicator: true,
              accentColor: DITTO_PINK,
              trackBackgroundColor: this.tileBg,
              selectedFontWeight: FontWeight.Medium,
              itemFontSize: this.zh ? 12.5 : 11.5,
              itemHorizontalPadding: 2,
              segmentHeight: 36,
              onSelectIndex: (index: number): void => {
                if (index >= 0 && index < WATCH_INTERVAL_OPTIONS.length) {
                  this.applyWatchIntervalMinutes(WATCH_INTERVAL_OPTIONS[index])
                } else if (WATCH_INTERVAL_OPTIONS.includes(this.watchIntervalMinutes)) {
                  this.applyWatchIntervalMinutes(45)
                }
              }
            })

            if (this.watchIntervalIndex === WATCH_INTERVAL_OPTIONS.length) {
              Row({ space: 8 }) {
                Text(this.zh ? '自定义间隔（最低 20 分钟）' : 'Custom (min 20m)')
                  .fontFamily(DITTO_BODY_FONT)
                  .fontSize(12.5)
                  .fontColor($r('app.color.text_secondary'))
                  .layoutWeight(1)

                Row({ space: 4 }) {
                  Stack() {
                    SymbolGlyph($r('sys.symbol.minus'))
                      .fontSize(13)
                      .fontColor([$r('app.color.text_secondary')])
                  }
                  .width(30)
                  .height(32)
                  .borderRadius(9)
                  .backgroundColor(this.tileBg)
                  .onClick((): void => this.applyWatchIntervalMinutes(this.watchIntervalMinutes - 10))

                  Row({ space: 1 }) {
                    TextInput({ text: this.watchIntervalText })
                      .fontFamily(DITTO_BODY_FONT)
                      .type(InputType.Number)
                      .inputFilter('[0-9]')
                      .maxLength(4)
                      .width(42)
                      .height(32)
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_primary'))
                      .fontFeature('"tnum" on')
                      .caretColor(DITTO_PINK)
                      .textAlign(TextAlign.Center)
                      .backgroundColor(Color.Transparent)
                      .padding(0)
                      .onChange((value: string): void => {
                        this.watchIntervalText = value
                        const parsed = Number(value)
                        if (Number.isFinite(parsed) && parsed >= 20) {
                          this.watchIntervalMinutes = normalizeWatchInterval(parsed)
                        }
                      })
                      .onBlur((): void => {
                        this.watchIntervalText = `${this.watchIntervalMinutes}`
                      })
                    Text(this.zh ? '分' : 'm')
                      .fontFamily(DITTO_BODY_FONT)
                      .fontSize(12.5)
                      .fontColor($r('app.color.text_secondary'))
                  }
                  .alignItems(VerticalAlign.Center)
                  .padding({ left: 2, right: 4 })

                  Stack() {
                    SymbolGlyph($r('sys.symbol.plus'))
                      .fontSize(13)
                      .fontColor([$r('app.color.text_secondary')])
                  }
                  .width(30)
                  .height(32)
                  .borderRadius(9)
                  .backgroundColor(this.tileBg)
                  .onClick((): void => this.applyWatchIntervalMinutes(this.watchIntervalMinutes + 10))
                }
                .alignItems(VerticalAlign.Center)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .padding({ left: 10, right: 8, top: 6, bottom: 6 })
              .borderRadius(12)
              .backgroundColor(this.fieldBg)
            }

            Column({ space: 6 }) {
              Text(this.zh ? '触发通知条件（可选）' : 'Alert condition (optional)')
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_secondary'))
              TextInput({
                text: this.watchCriteria,
                placeholder: this.zh ? '例如：涨跌幅超 3%、财报或重大突破（留空则自动判断）' :
                  'e.g. >3% move, earnings, or major release'
              })
                .fontFamily(DITTO_BODY_FONT)
                .placeholderFont({ size: 13.5, family: DITTO_BODY_FONT })
                .width('100%')
                .height(40)
                .fontSize(13.5)
                .fontColor($r('app.color.text_primary'))
                .placeholderColor($r('app.color.text_tertiary'))
                .caretColor(DITTO_PINK)
                .backgroundColor(this.fieldBg)
                .borderRadius(12)
                .padding({ left: 12, right: 12 })
                .onChange((value: string): void => {
                  this.watchCriteria = value
                })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .margin({ top: 2 })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        } else if (this.aiWakeCategoryIndex === 1) {
          // 定时唤醒
          Divider()
            .color(this.dividerColor)
            .margin({ top: 14, bottom: 12 })

          Column({ space: 12 }) {
            Row({ space: 12 }) {
              Text(this.zh ? '重复节奏' : 'Repeat')
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
              ImmersiveSegmentButton({
                items: this.aiScheduleCadenceItems,
                selectedIndex: this.trigger === DittoTriggerKind.WEEKLY ? 1 : 0,
                allowMaterial: false,
                accentIndicator: true,
                accentColor: DITTO_PINK,
                trackBackgroundColor: this.tileBg,
                selectedFontWeight: FontWeight.Medium,
                segmentHeight: 34,
                onSelectIndex: (index: number): void => {
                  this.trigger = index === 1 ? DittoTriggerKind.WEEKLY : DittoTriggerKind.DAILY
                }
              })
                .width(148)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            if (this.trigger === DittoTriggerKind.WEEKLY) {
              Row() {
                ForEach(WEEKDAYS, (day: number) => {
                  this.WeekdayCircle(day)
                }, (day: number) => `${day}`)
              }
              .width('100%')
              .justifyContent(FlexAlign.SpaceBetween)
            }

            Divider().color(this.dividerColor)

            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Text(this.zh ? '唤醒时间' : 'Wake time')
                  .fontFamily(DITTO_BODY_FONT)
                  .fontSize(14.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                Text(this.zh ? '15 分钟步进' : '15-min steps')
                  .fontFamily(DITTO_BODY_FONT)
                  .fontSize(11.5)
                  .fontColor($r('app.color.text_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Row({ space: 6 }) {
                this.TimeUnitStepper(true, 15)
                Text(':')
                  .fontFamily(DITTO_BODY_FONT)
                  .fontSize(17)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_secondary'))
                this.TimeUnitStepper(false, 15)
              }
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Divider().color(this.dividerColor)

            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text(this.zh ? '到点系统提醒' : 'System reminder')
                  .fontFamily(DITTO_BODY_FONT)
                  .fontSize(14.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                Text(this.zh ? '到时间推送系统通知提醒查看' : 'Send a system reminder when due')
                  .fontFamily(DITTO_BODY_FONT)
                  .fontSize(11.5)
                  .fontColor($r('app.color.text_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: this.remind })
                .selectedColor(DITTO_PINK)
                .systemMaterial(createAppImmersiveMaterial())
                .switchPointColor(Color.White)
                .onChange((isOn: boolean): void => {
                  this.remind = isOn
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Divider().color(this.dividerColor)

            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text(this.zh ? '提前静默备稿' : 'Pre-prepare in advance')
                  .fontFamily(DITTO_BODY_FONT)
                  .fontSize(14.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                Text(this.zh ? '提前备好初稿并在推送前随最新动态自动修订更新，到点直接送出最新成品' :
                  'Draft ahead of time and automatically refresh with newer updates before delivery')
                  .fontFamily(DITTO_BODY_FONT)
                  .fontSize(11.5)
                  .lineHeight(16)
                  .fontColor($r('app.color.text_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: this.prePrepare })
                .selectedColor(DITTO_PINK)
                .systemMaterial(createAppImmersiveMaterial())
                .switchPointColor(Color.White)
                .onChange((isOn: boolean): void => {
                  this.prePrepare = isOn
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
        } else {
          // 事件触发
          Divider()
            .color(this.dividerColor)
            .margin({ top: 14, bottom: 12 })

          Column({ space: 10 }) {
            ImmersiveSegmentButton({
              items: this.aiEventTriggerItems,
              selectedIndex: this.trigger === DittoTriggerKind.ON_KNOWLEDGE ? 1 : 0,
              allowMaterial: false,
              accentIndicator: true,
              accentColor: DITTO_PINK,
              trackBackgroundColor: this.tileBg,
              selectedFontWeight: FontWeight.Medium,
              segmentHeight: 36,
              onSelectIndex: (index: number): void => {
                this.trigger = index === 1 ? DittoTriggerKind.ON_KNOWLEDGE : DittoTriggerKind.ON_OPEN
              }
            })

            Text(this.trigger === DittoTriggerKind.ON_KNOWLEDGE ?
              (this.zh ? '每当知识库导入新的文档后，Ditto 会静默为你提炼核心要点并放到桌面。' :
                'Whenever you import a new file into Knowledge Base, Ditto quietly summarizes it onto your Desk.') :
              (this.zh ? '每次打开或回到 XCube 时，Ditto 在后台低优先级顺手为你整理。' :
                'Whenever you open or return to XCube, Ditto quietly catches up in the background.'))
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(11.5)
              .lineHeight(17)
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
      .padding(14)
      .borderRadius(20)
      .backgroundColor(this.cardBg)
      .border({ width: 0.5, color: this.cardBorder })

      // 3. 授权范围
      this.SectionHeader(DittoGlyph.ALLOW, this.zh ? '授权范围' : 'Permissions', 'allow')
      Column() {
        ForEach(CAPABILITIES, (capability: string, index: number) => {
          this.CapabilityRow(capability)
          Divider().color(this.dividerColor)
        }, (capability: string) => capability)

        // 指定参考文件（来自知识库或本机上传，模型按需读取）
        Column({ space: 10 }) {
          Row({ space: 10 }) {
            Stack() {
              SymbolGlyph($r('sys.symbol.paperclip'))
                .fontSize(17)
                .fontColor([$r('app.color.text_primary')])
            }
            .width(34)
            .height(34)
            .borderRadius(10)
            .backgroundColor(this.tileBg)

            Column({ space: 2 }) {
              Text(this.zh ? '参考文件' : 'Reference files')
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(14.5)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Text(this.attachedFiles.length > 0 ?
                (this.zh ? `已授权 ${this.attachedFiles.length} 个文件，按需读取` : `${this.attachedFiles.length} file(s) attached`) :
                (this.zh ? '从知识库选择或本机上传' : 'From Knowledge Base or device'))
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(11.5)
                .fontColor($r('app.color.text_secondary'))
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Row({ space: 6 }) {
              Text(this.zh ? '知识库' : 'Docs')
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.showKnowledgePicker ? DITTO_PINK_INK : DITTO_PINK)
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .borderRadius(9)
                .backgroundColor(this.showKnowledgePicker ? DITTO_PINK : withColorAlpha(DITTO_PINK, this.dark ? '22' : '14'))
                .onClick((): void => {
                  void this.toggleKnowledgePicker()
                })

              Row({ space: 4 }) {
                if (this.importingLocalFile) {
                  LoadingProgress()
                    .width(12)
                    .height(12)
                    .color(DITTO_PINK)
                }
                Text(this.zh ? '上传' : 'Upload')
                  .fontFamily(DITTO_BODY_FONT)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
              }
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(9)
              .backgroundColor(this.tileBg)
              .onClick((): void => {
                void this.pickLocalFiles()
              })
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (this.fileActionError !== '') {
            Text(this.fileActionError)
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(11.5)
              .fontColor('#F2A93B')
              .width('100%')
          }

          if (this.showKnowledgePicker) {
            Column({ space: 0 }) {
              if (this.knowledgeDocsLoading) {
                Row({ space: 8 }) {
                  LoadingProgress().width(14).height(14).color(DITTO_PINK)
                  Text(this.zh ? '加载知识库文件…' : 'Loading knowledge docs…')
                    .fontFamily(DITTO_BODY_FONT)
                    .fontSize(12)
                    .fontColor($r('app.color.text_secondary'))
                }
                .padding({ top: 8, bottom: 8 })
              } else if (this.knowledgeDocs.length === 0) {
                Text(this.zh ? '知识库暂无可用文件' : 'No ready files in Knowledge Base')
                  .fontFamily(DITTO_BODY_FONT)
                  .fontSize(12)
                  .fontColor($r('app.color.text_tertiary'))
                  .padding({ top: 8, bottom: 8 })
              } else {
                ForEach(this.knowledgeDocs.slice(0, 20), (doc: KnowledgeDocument, index: number) => {
                  if (index > 0) {
                    Divider().color(this.dividerColor)
                  }
                  Row({ space: 8 }) {
                    SymbolGlyph(this.isKnowledgeDocAttached(doc.id) ?
                      $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.circle'))
                      .fontSize(16)
                      .fontColor([this.isKnowledgeDocAttached(doc.id) ? DITTO_PINK : $r('app.color.text_tertiary')])
                    Text(doc.title.trim() !== '' ? doc.title : doc.originalName)
                      .fontFamily(DITTO_BODY_FONT)
                      .fontSize(13)
                      .fontColor($r('app.color.text_primary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                  }
                  .width('100%')
                  .padding({ top: 9, bottom: 9 })
                  .onClick((): void => this.toggleKnowledgeDoc(doc))
                }, (doc: KnowledgeDocument) => `${doc.id}_${this.isKnowledgeDocAttached(doc.id)}`)
              }
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .borderRadius(12)
            .backgroundColor(this.fieldBg)
          }

          if (this.attachedFiles.length > 0) {
            Column({ space: 6 }) {
              ForEach(this.attachedFiles, (file: DittoAttachedFile) => {
                Row({ space: 8 }) {
                  SymbolGlyph($r('sys.symbol.doc_text'))
                    .fontSize(14)
                    .fontColor([DITTO_PINK])
                  Text(file.name)
                    .fontFamily(DITTO_BODY_FONT)
                    .fontSize(13)
                    .fontColor($r('app.color.text_primary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  Text(file.source === 'knowledge' ? (this.zh ? '知识库' : 'Docs') : (this.zh ? '本机' : 'Local'))
                    .fontFamily(DITTO_BODY_FONT)
                    .fontSize(10.5)
                    .fontColor($r('app.color.text_secondary'))
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(6)
                    .backgroundColor(this.tileBg)
                  Stack() {
                    SymbolGlyph($r('sys.symbol.xmark'))
                      .fontSize(11)
                      .fontColor([$r('app.color.text_secondary')])
                  }
                  .width(24)
                  .height(24)
                  .borderRadius(12)
                  .backgroundColor(this.tileBg)
                  .onClick((): void => this.removeAttachedFile(file.id))
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
                .padding({ left: 10, right: 8, top: 7, bottom: 7 })
                .borderRadius(10)
                .backgroundColor(this.fieldBg)
              }, (file: DittoAttachedFile) => file.id)
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding({ top: 12, bottom: 14 })
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 2, bottom: 2 })
      .borderRadius(20)
      .backgroundColor(this.cardBg)
      .border({ width: 0.5, color: this.cardBorder })

      // 4. 输出篇幅上限
      this.SectionHeader(DittoGlyph.LENGTH, this.zh ? '输出篇幅上限' : 'Output length', 'record')
      Column({ space: 8 }) {
        ImmersiveSegmentButton({
          items: this.tokenCapItems,
          selectedIndex: this.tokenCapIndex,
          allowMaterial: false,
          accentIndicator: true,
          accentColor: DITTO_PINK,
          trackBackgroundColor: this.tileBg,
          selectedFontWeight: FontWeight.Medium,
          onSelectIndex: (index: number): void => {
            if (index >= 0 && index < TOKEN_CAPS.length) {
              this.maxOutputTokens = TOKEN_CAPS[index]
            }
          }
        })
        Text(this.zh ? '精简 1200 · 标准 2400 · 详尽 4096 tokens' : 'Brief 1200 · Standard 2400 · Detailed 4096 tokens')
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(11.5)
          .fontFeature('"tnum" on')
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .padding(14)
      .borderRadius(20)
      .backgroundColor(this.cardBg)
      .border({ width: 0.5, color: this.cardBorder })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  // ---------------------------------------------------------------------------
  // 子页面 2：普通提醒

  @Builder
  private SimpleReminderForm() {
    Column({ space: 0 }) {
      // 1. 提醒内容
      this.SectionHeader(DittoGlyph.BELL, this.zh ? '提醒内容' : 'Reminder details', 'local_zero', 4)
      Column({ space: 0 }) {
        Text(this.zh ? '名称' : 'Name')
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .margin({ bottom: 6 })

        TextInput({ text: this.title, placeholder: this.zh ? '提醒定时喝水 / 签到 / 例会' : 'e.g. Drink water / Check in / Meetings' })
          .fontFamily(DITTO_BODY_FONT)
          .placeholderFont({ size: 15.5, family: DITTO_BODY_FONT })
          .width('100%')
          .height(44)
          .fontSize(15.5)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .caretColor(DITTO_PINK)
          .backgroundColor(this.fieldBg)
          .borderRadius(12)
          .padding({ left: 12, right: 12 })
          .onChange((value: string): void => {
            this.title = value
          })

        Divider()
          .color(this.dividerColor)
          .margin({ top: 14, bottom: 12 })

        Text(this.zh ? '补充说明（可选）' : 'Note (optional)')
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .margin({ bottom: 6 })

        TextInput({ text: this.instruction, placeholder: this.zh ? '此处文字将显示在提醒通知里' : 'Shown inside the reminder notification' })
          .fontFamily(DITTO_BODY_FONT)
          .placeholderFont({ size: 14.5, family: DITTO_BODY_FONT })
          .width('100%')
          .height(42)
          .fontSize(14.5)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .caretColor(DITTO_PINK)
          .backgroundColor(this.fieldBg)
          .borderRadius(12)
          .padding({ left: 12, right: 12 })
          .onChange((value: string): void => {
            this.instruction = value
          })
      }
      .width('100%')
      .padding(14)
      .alignItems(HorizontalAlign.Start)
      .borderRadius(20)
      .backgroundColor(this.cardBg)
      .border({ width: 0.5, color: this.cardBorder })

      // 2. 时间安排
      this.SectionHeader(DittoGlyph.SCHEDULE, this.zh ? '时间安排' : 'Schedule', 'wake')
      Column({ space: 0 }) {
        ImmersiveSegmentButton({
          items: this.simpleScheduleItems,
          selectedIndex: this.simpleScheduleIndex,
          allowMaterial: false,
          accentIndicator: true,
          accentColor: DITTO_PINK,
          trackBackgroundColor: this.tileBg,
          selectedFontWeight: FontWeight.Medium,
          itemFontSize: this.zh ? 12.5 : 11,
          itemHorizontalPadding: 2,
          segmentHeight: 38,
          onSelectIndex: (index: number): void => {
            if (index >= 0 && index < SIMPLE_TRIGGERS.length) {
              this.trigger = SIMPLE_TRIGGERS[index]
            }
          }
        })

        if (this.trigger === DittoTriggerKind.ONCE) {
          Divider()
            .color(this.dividerColor)
            .margin({ top: 14, bottom: 12 })

          Row({ space: 6 }) {
            this.OnceOffsetPill(0, '今天', 'Today')
            this.OnceOffsetPill(1, '明天', 'Tmrw')
            this.OnceOffsetPill(2, '后天', '+2d')
            Blank()
            Row({ space: 4 }) {
              Stack() {
                SymbolGlyph($r('sys.symbol.minus'))
                  .fontSize(13)
                  .fontColor([$r('app.color.text_secondary')])
              }
              .width(26)
              .height(26)
              .borderRadius(8)
              .backgroundColor(this.tileBg)
              .onClick((): void => this.shiftOnceDate(-1))

              Text(this.onceDate)
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(12.5)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .fontFeature('"tnum" on')
                .padding({ left: 3, right: 3 })

              Stack() {
                SymbolGlyph($r('sys.symbol.plus'))
                  .fontSize(13)
                  .fontColor([$r('app.color.text_secondary')])
              }
              .width(26)
              .height(26)
              .borderRadius(8)
              .backgroundColor(this.tileBg)
              .onClick((): void => this.shiftOnceDate(1))
            }
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
        } else if (this.trigger === DittoTriggerKind.WEEKLY) {
          Divider()
            .color(this.dividerColor)
            .margin({ top: 14, bottom: 12 })

          Row() {
            ForEach(WEEKDAYS, (day: number) => {
              this.WeekdayCircle(day)
            }, (day: number) => `${day}`)
          }
          .width('100%')
          .justifyContent(FlexAlign.SpaceBetween)
        } else if (this.trigger === DittoTriggerKind.MONTHLY) {
          Divider()
            .color(this.dividerColor)
            .margin({ top: 14, bottom: 12 })

          Row() {
            Text(this.zh ? '每月日期' : 'Day of month')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)
            Row({ space: 6 }) {
              Stack() {
                SymbolGlyph($r('sys.symbol.minus'))
                  .fontSize(14)
                  .fontColor([$r('app.color.text_secondary')])
              }
              .width(30)
              .height(32)
              .borderRadius(9)
              .backgroundColor(this.tileBg)
              .onClick((): void => {
                this.dayOfMonth = this.dayOfMonth <= 1 ? 31 : this.dayOfMonth - 1
              })

              Text(this.zh ? `${this.dayOfMonth} 日` : `Day ${this.dayOfMonth}`)
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(DITTO_PINK)
                .fontFeature('"tnum" on')
                .width(56)
                .textAlign(TextAlign.Center)

              Stack() {
                SymbolGlyph($r('sys.symbol.plus'))
                  .fontSize(14)
                  .fontColor([$r('app.color.text_secondary')])
              }
              .width(30)
              .height(32)
              .borderRadius(9)
              .backgroundColor(this.tileBg)
              .onClick((): void => {
                this.dayOfMonth = this.dayOfMonth >= 31 ? 1 : this.dayOfMonth + 1
              })
            }
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
        }

        Divider()
          .color(this.dividerColor)
          .margin({ top: 14, bottom: 12 })

        Row({ space: 10 }) {
          Column({ space: 2 }) {
            Text(this.zh ? '提醒时间' : 'Reminder time')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Text(this.zh ? '5 分钟步进' : '5-min steps')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(11.5)
              .fontColor($r('app.color.text_tertiary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Row({ space: 6 }) {
            this.TimeUnitStepper(true, 5)
            Text(':')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_secondary'))
            this.TimeUnitStepper(false, 5)
          }
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding(14)
      .borderRadius(20)
      .backgroundColor(this.cardBg)
      .border({ width: 0.5, color: this.cardBorder })

      // 3. 提醒方式与隐私
      this.AlertAndPrivacySection()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  // ---------------------------------------------------------------------------
  // 子页面 3：倒计时

  @Builder
  private CountdownForm() {
    Column({ space: 0 }) {
      // 1. 倒计时时长（大号视觉焦点 + SegButton 快捷档 + 自定义步进）
      this.SectionHeader(DittoGlyph.TIMER, this.zh ? '倒计时时长' : 'Duration', 'countdown', 4)
      Column({ space: 0 }) {
        Row({ space: 12 }) {
          Column({ space: 3 }) {
            Text(this.formatCountdownReadout())
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(32)
              .fontWeight(FontWeight.Bold)
              .fontColor(DITTO_PINK)
              .fontFeature('"tnum" on')
            Text(this.zh ?
              `预计 ${this.formatEstimatedEndClock()} ${this.ringAlert ? '响铃提醒' : '推送通知'}` :
              `Ends ~${this.formatEstimatedEndClock()} · ${this.ringAlert ? 'Ring' : 'Notify'}`)
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(11.5)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          // 自定义分钟数步进与直输
          Row({ space: 4 }) {
            Stack() {
              SymbolGlyph($r('sys.symbol.minus'))
                .fontSize(14)
                .fontColor([$r('app.color.text_secondary')])
            }
            .width(32)
            .height(34)
            .borderRadius(10)
            .backgroundColor(this.tileBg)
            .onClick((): void => this.applyCountdownMinutes(this.countdownMinutes - 1))

            Row({ space: 1 }) {
              TextInput({ text: this.countdownMinutesText })
                .fontFamily(DITTO_BODY_FONT)
                .type(InputType.Number)
                .inputFilter('[0-9]')
                .maxLength(4)
                .width(42)
                .height(34)
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .fontFeature('"tnum" on')
                .caretColor(DITTO_PINK)
                .textAlign(TextAlign.Center)
                .backgroundColor(Color.Transparent)
                .padding(0)
                .onChange((value: string): void => {
                  this.countdownMinutesText = value
                  const parsed = Number(value)
                  if (Number.isFinite(parsed) && parsed >= 1) {
                    this.countdownMinutes = normalizeCountdownMinutes(parsed)
                  }
                })
                .onBlur((): void => {
                  this.countdownMinutesText = `${this.countdownMinutes}`
                })
              Text(this.zh ? '分' : 'm')
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(13)
                .fontColor($r('app.color.text_secondary'))
            }
            .alignItems(VerticalAlign.Center)
            .padding({ left: 2, right: 4 })

            Stack() {
              SymbolGlyph($r('sys.symbol.plus'))
                .fontSize(14)
                .fontColor([$r('app.color.text_secondary')])
            }
            .width(32)
            .height(34)
            .borderRadius(10)
            .backgroundColor(this.tileBg)
            .onClick((): void => this.applyCountdownMinutes(this.countdownMinutes + 1))
          }
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Divider()
          .color(this.dividerColor)
          .margin({ top: 14, bottom: 12 })

        ImmersiveSegmentButton({
          items: this.countdownPresetItems,
          selectedIndex: this.countdownPresetIndex,
          allowMaterial: false,
          accentIndicator: true,
          accentColor: DITTO_PINK,
          trackBackgroundColor: this.tileBg,
          selectedFontWeight: FontWeight.Medium,
          itemFontSize: this.zh ? 12.5 : 11.5,
          itemHorizontalPadding: 2,
          segmentHeight: 38,
          onSelectIndex: (index: number): void => {
            if (index >= 0 && index < COUNTDOWN_PRESET_MINUTES.length) {
              this.applyCountdownMinutes(COUNTDOWN_PRESET_MINUTES[index])
            } else if (COUNTDOWN_PRESET_MINUTES.includes(this.countdownMinutes)) {
              // 切到「自定义」时自动给一个非预设分钟数方便继续微调
              this.applyCountdownMinutes(15)
            }
          }
        })
      }
      .width('100%')
      .padding(14)
      .borderRadius(20)
      .backgroundColor(this.cardBg)
      .border({ width: 0.5, color: this.cardBorder })

      // 2. 倒计时内容
      this.SectionHeader(DittoGlyph.DRAFTS, this.zh ? '倒计时内容' : 'Timer details', 'local_zero')
      Column({ space: 0 }) {
        Text(this.zh ? '名称' : 'Name')
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .margin({ bottom: 6 })

        TextInput({ text: this.title, placeholder: this.zh ? '30 分钟专注番茄钟' : 'e.g. 30-min focus (optional)' })
          .fontFamily(DITTO_BODY_FONT)
          .placeholderFont({ size: 15.5, family: DITTO_BODY_FONT })
          .width('100%')
          .height(44)
          .fontSize(15.5)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .caretColor(DITTO_PINK)
          .backgroundColor(this.fieldBg)
          .borderRadius(12)
          .padding({ left: 12, right: 12 })
          .onChange((value: string): void => {
            this.title = value
          })

        Divider()
          .color(this.dividerColor)
          .margin({ top: 14, bottom: 12 })

        Text(this.zh ? '补充说明（可选）' : 'Note (optional)')
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .margin({ bottom: 6 })

        TextInput({ text: this.instruction, placeholder: this.zh ? '此处文字将显示在提醒通知里' : 'Shown inside the reminder notification' })
          .fontFamily(DITTO_BODY_FONT)
          .placeholderFont({ size: 14.5, family: DITTO_BODY_FONT })
          .width('100%')
          .height(42)
          .fontSize(14.5)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .caretColor(DITTO_PINK)
          .backgroundColor(this.fieldBg)
          .borderRadius(12)
          .padding({ left: 12, right: 12 })
          .onChange((value: string): void => {
            this.instruction = value
          })
      }
      .width('100%')
      .padding(14)
      .alignItems(HorizontalAlign.Start)
      .borderRadius(20)
      .backgroundColor(this.cardBg)
      .border({ width: 0.5, color: this.cardBorder })

      // 3. 提醒方式与隐私
      this.AlertAndPrivacySection()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    HdsSheetContainer({
      title: this.getSheetTitle(),
      titleFont: DITTO_SHEET_TITLE_FONT,
      titleColor: getAppUiState().themeTextPrimary,
      showBackButton: true,
      showTrailing: false,
      fillHeight: true,
      overlayTitleBar: true,
      onBack: (): void => this.onCancel()
    }) {
      if (this.parsing || this.draft === null) {
        Column({ space: 14 }) {
          LoadingProgress()
            .width(36)
            .height(36)
            .color(DITTO_PINK)
          Text(this.zh ? 'Ditto 正在理解你的要求…' : 'Ditto is reading your request…')
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .height('100%')
        .padding({ top: HDS_SHEET_CONTENT_TOP_PADDING })
        .justifyContent(FlexAlign.Center)
      } else {
        Stack({ alignContent: Alignment.Top }) {
          Scroll(this.formScroller) {
            Column() {
              Blank()
                .width('100%')
                .height(HDS_SHEET_TITLE_BAR_HEIGHT + 6 + TOP_SEGMENT_HEIGHT + 12)

              if (this.activeModeIndex === 0) {
                this.AiTaskForm()
              } else if (this.activeModeIndex === 1) {
                this.SimpleReminderForm()
              } else {
                this.CountdownForm()
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 16, right: 16, bottom: Math.max(116, this.bottomInsetVp + 104) })
          }
          .width('100%')
          .height('100%')
          .align(Alignment.Top)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)

          // 顶部悬浮沉浸光感 SegButton：AI 关照 / 普通提醒 / 倒计时
          Column() {
            ImmersiveSegmentButton({
              items: this.topModeItems,
              selectedIndex: this.activeModeIndex,
              allowMaterial: true,
              accentIndicator: true,
              accentColor: DITTO_PINK,
              selectedFontWeight: FontWeight.Bold,
              segmentHeight: TOP_SEGMENT_HEIGHT,
              onSelectIndex: (index: number): void => this.selectTopMode(index)
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: HDS_SHEET_TITLE_BAR_HEIGHT + 6 })
          .clip(false)
          .hitTestBehavior(HitTestMode.Transparent)

          // 底部悬浮沉浸光感主操作按钮
          Column() {
            Row() {
              DittoWideMaterialButton({
                label: this.getConfirmButtonLabel(),
                symbol: $r('sys.symbol.checkmark'),
                surfaceHeight: 50,
                materialColor: withColorAlpha(DITTO_PINK, this.dark ? '38' : '28'),
                fallbackBackgroundColor: withColorAlpha(DITTO_PINK, this.dark ? '38' : '24'),
                textColor: this.dark ? '#FF9AC6' : '#C41D63',
                iconColor: this.dark ? '#FF9AC6' : '#C41D63',
                isEnabled: this.canConfirm,
                onActivate: (): void => this.onConfirm(this.buildDraft())
              })
              .layoutWeight(1)
            }
            .width('100%')
            .clip(false)
            .padding({ left: 16, right: 16, top: 8, bottom: Math.max(16, this.bottomInsetVp + 8) })
          }
          .width('100%')
          .position({ x: 0, y: '100%' })
          .translate({ x: 0, y: '-100%' })
          .clip(false)
          .hitTestBehavior(HitTestMode.Transparent)
        }
        .width('100%')
        .height('100%')
      }
    }
  }
}
