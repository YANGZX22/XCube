// Ditto 晨间办公桌：静默产出的卡片、关照项、立即整理与「用一句话交代」输入。
// 视觉沿用引导页：夜空到日出的场景、暮色渐变字标、日出小太阳角色、7 枚线性图标；
// 交互面全部使用沉浸光感材质（卡片背板、按钮、输入框）。
import { common } from '@kit.AbilityKit'
import { pasteboard } from '@kit.BasicServicesKit'
import { curves, KeyboardAvoidMode, window } from '@kit.ArkUI'
import { DittoCapability, DittoCard, DittoCardKind, DittoCardStatus, DittoMood, DittoRoutine, DittoRoutineDraft,
  DittoRoutineKind, DittoRunReason, DittoTriggerKind, isCountdownTrigger, isWatchTrigger } from '../../models/DittoModels'
import { describeDittoTrigger, formatDittoCountdownRemaining, formatDittoDeliveryLabel, getDittoNextRunAt, getDittoService, getDittoState,
  resolveDefaultOnceDate, DittoState } from '../../services/DittoService'
import { getAppUiState } from '../../state/AppUiState'
import { getChatContentMaxWidth, LayoutSizeClass, resolveLayoutSizeClass } from '../../config/LayoutProfile'
import { isChineseAppLanguage } from '../../utils/LocalizedTextUtils'
import { withAdaptiveSheetOptions, AdaptiveBindSheetSize } from '../../utils/AdaptiveSheetOptions'
import { getStaticSheetMaterial, shouldUseWrappedMaterial } from '../../utils/WrappedMaterialSupport'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { ImmersiveListSurface } from '../ImmersiveListSurface'
import { ImmersiveInputSurface } from '../ImmersiveInputSurface'
import { InteractiveMaterialButton } from '../InteractiveMaterialButton'
import { DittoAvatar } from './DittoAvatar'
import { DittoCardDetailSheet } from './DittoCardDetailSheet'
import { DittoContractSheet } from './DittoContractSheet'
import { DittoManageSheet, DittoManageTab } from './DittoManageSheet'
import { DittoCircleMaterialButton, DittoPillMaterialButton } from './DittoMaterialButtons'
import { DittoTopBarIconKind } from './DittoTopBarIcon'
import {
  DITTO_BODY_FONT,
  DITTO_DAWN,
  DITTO_HEADING_FONT,
  ensureDittoFonts,
  DITTO_PINK,
  DITTO_PINK_INK,
  DITTO_PLUM,
  DittoGlyph,
  formatDittoClock,
  formatDittoRelativeTime,
  formatDittoTokens,
  getDittoCardGlyph,
  getDittoCardKindLabel,
  getDittoGlyphHue,
  getDittoGlyphResource,
  getDittoGlyphTile,
  getDittoGreeting,
  getDittoRoutineGlyph,
  stripDittoMarkdown
} from './DittoTheme'

const RISE_CURVE: ICurve = curves.cubicBezierCurve(0.2, 0.7, 0.2, 1)

interface DittoTemplate {
  glyph: string
  zhTitle: string
  enTitle: string
  zhText: string
  enText: string
}

const TEMPLATES: DittoTemplate[] = [
  {
    glyph: DittoGlyph.WATCH,
    zhTitle: '持续跟进科技重大新闻',
    enTitle: 'Watch major tech news',
    zhText: '帮我持续跟进 AI 与芯片领域的重大新闻或新品发布，有真正重大的突破时立刻通知我',
    enText: 'Continuously watch AI & chip news and alert me immediately on major breakthroughs or launches'
  },
  {
    glyph: DittoGlyph.NEWS,
    zhTitle: '今日 5 条重要新闻',
    enTitle: '5 top news stories today',
    zhText: '每次打开 XCube 时，联网汇总今天最重要的 5 条新闻，写清核心事实和要点',
    enText: 'Whenever I open XCube, summarise today’s 5 most important news stories with key facts'
  },
  {
    glyph: DittoGlyph.EVENT,
    zhTitle: '未完对话跟进',
    enTitle: 'Unfinished chats',
    zhText: '每次打开应用时，看看最近有哪些对话聊到一半，提醒我该继续哪一个',
    enText: 'When I open the app, tell me which recent chats I left halfway and should pick up'
  },
  {
    glyph: DittoGlyph.DRAFTS,
    zhTitle: '新文档提炼',
    enTitle: 'New file digest',
    zhText: '每当我往知识库导入新文档，帮我提炼 3 个要点和 2 个值得追问的问题',
    enText: 'Whenever I add a file to the knowledge base, pull out 3 key points and 2 questions worth asking'
  }
]

@ComponentV2
export struct DittoDeskCover {
  @Param topInsetVp: number = 0
  @Param bottomInsetVp: number = 0
  @Param initialFocusCardId: string = ''
  @Event onClose: () => void = (): void => {}
  @Event onOpenInChat: (draft: string) => void = (_draft: string): void => {}
  @Event onOpenSession: (sessionId: string, title: string) => void = (_id: string, _title: string): void => {}
  @Event onReplayIntro: () => void = (): void => {}
  @Event onMessage: (text: string) => void = (_text: string): void => {}

  @Local private inputText: string = ''
  @Local private sceneRise: number = 0
  @Local private contentShown: boolean = false
  @Local private showCardDetail: boolean = false
  @Local private detailCard: DittoCard | null = null
  @Local private showContract: boolean = false
  @Local private contractDraft: DittoRoutineDraft | null = null
  @Local private editingRoutineId: string = ''
  @Local private contractParsing: boolean = false
  @Local private showManage: boolean = false
  @Local private manageTab: number = DittoManageTab.ROUTINES
  @Local private showScheduled: boolean = false
  @Local private avatarTick: number = 0
  @Local private hideIconTick: number = 0
  @Local private manageIconTick: number = 0
  @Local private catchingUp: boolean = false
  @Local private viewportWidthVp: number = 390
  @Local private viewportHeightVp: number = 800
  @Local private topFadeVisible: boolean = false
  @Local private keyboardHeightVp: number = 0
  @Local private sheetKeyboardHeightVp: number = 0
  @Local private composerSurfaceHeightVp: number = 52
  @Local private countdownNowMs: number = Date.now()
  private state: DittoState = getDittoState()
  private deskScroller: Scroller = new Scroller()
  private countdownTicker: number = -1
  private hostWindow: window.Window | null = null
  private previousKeyboardAvoidMode: KeyboardAvoidMode | undefined = undefined
  private isDisposed: boolean = false
  private readonly handleKeyboardHeightChange = (heightPx: number): void => {
    if (this.isDisposed) {
      return
    }
    const rawVp = heightPx > 0 ? this.getUIContext().px2vp(heightPx) : 0
    const safeRawVp = Math.max(0, rawVp)
    const sheetOpen = this.showContract || this.showManage || this.showCardDetail
    const nextDeskVp = sheetOpen ? 0 : safeRawVp
    const nextSheetVp = sheetOpen ? safeRawVp : 0
    if (Math.abs(nextDeskVp - this.keyboardHeightVp) < 0.5 &&
      Math.abs(nextSheetVp - this.sheetKeyboardHeightVp) < 0.5) {
      return
    }
    try {
      this.getUIContext().animateTo({ duration: 240, curve: Curve.FastOutSlowIn }, (): void => {
        this.keyboardHeightVp = nextDeskVp
        this.sheetKeyboardHeightVp = nextSheetVp
      })
    } catch (_error) {
      this.keyboardHeightVp = nextDeskVp
      this.sheetKeyboardHeightVp = nextSheetVp
    }
  }

  aboutToAppear(): void {
    ensureDittoFonts()
    this.isDisposed = false
    const hostContext = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined
    getDittoService().setAbilityContext(hostContext)
    getDittoService().setDeskVisible(true)
    this.setupKeyboardTracking()
    void getDittoService().ensureLoaded().then((): void => {
      void getDittoService().promoteDueScheduledCards().then((): void => {
        if (this.initialFocusCardId !== '') {
          setTimeout((): void => this.openCardById(this.initialFocusCardId), 180)
        }
      })
    })
    setTimeout((): void => {
      try {
        this.getUIContext().animateTo({ duration: 1200, curve: RISE_CURVE }, (): void => {
          this.sceneRise = 1
        })
        this.getUIContext().animateTo({ duration: 520, curve: Curve.FastOutSlowIn, delay: 120 }, (): void => {
          this.contentShown = true
        })
      } catch (_error) {
        this.sceneRise = 1
        this.contentShown = true
      }
    }, 40)
    // 打开桌面（含点开到点提醒）时顺手追赶一次到期的关照项；不受「打开应用」节流限制。
    setTimeout((): void => {
      void getDittoService().catchUp(DittoRunReason.REMINDER)
    }, 900)
    this.startCountdownTicker()
  }

  aboutToDisappear(): void {
    this.isDisposed = true
    this.stopCountdownTicker()
    getDittoService().setDeskVisible(false)
    this.teardownKeyboardTracking()
  }

  private hasActiveCountdown(): boolean {
    const now = Date.now()
    return this.state.routines.some((item: DittoRoutine) =>
      item.enabled && isCountdownTrigger(item.trigger) && item.countdownTargetAt > now)
  }

  private startCountdownTicker(): void {
    this.stopCountdownTicker()
    this.countdownTicker = setInterval((): void => {
      if (this.isDisposed || this.hasOpenSheet || !this.hasActiveCountdown()) {
        return
      }
      this.countdownNowMs = Date.now()
    }, 1000)
  }

  private stopCountdownTicker(): void {
    if (this.countdownTicker !== -1) {
      clearInterval(this.countdownTicker)
      this.countdownTicker = -1
    }
  }

  @Monitor('initialFocusCardId')
  onInitialFocusCardIdChanged(): void {
    if (this.initialFocusCardId !== '') {
      this.openCardById(this.initialFocusCardId)
    }
  }

  private openCardDetail(card: DittoCard): void {
    this.keyboardHeightVp = 0
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (_error) {
    }
    this.detailCard = card
    this.showCardDetail = true
  }

  private openCardById(cardId: string): void {
    if (this.isDisposed || cardId === '') {
      return
    }
    const found = this.state.cards.find((item: DittoCard) => item.id === cardId)
    if (found !== undefined) {
      this.openCardDetail(found)
    }
  }

  private getContentMaxWidth(): number {
    const effectiveWidth = this.viewportWidthVp > 0 ? this.viewportWidthVp : getAppUiState().windowWidthVp
    if (resolveLayoutSizeClass(effectiveWidth, this.viewportHeightVp) === LayoutSizeClass.COMPACT) {
      return 0
    }
    return getChatContentMaxWidth(effectiveWidth)
  }

  private getEffectiveContentWidth(): number {
    const maxWidth = this.getContentMaxWidth()
    if (maxWidth > 0) {
      return Math.min(this.viewportWidthVp, maxWidth)
    }
    return this.viewportWidthVp
  }

  private getPreviewCardWidth(): number {
    const contentWidth = this.getEffectiveContentWidth()
    if (contentWidth >= 600) {
      return Math.min(340, Math.floor((contentWidth - 44) / 2))
    }
    return Math.max(280, contentWidth - 32)
  }

  private getRoutineCardWidth(): number {
    return this.getPreviewCardWidth()
  }

  private setupKeyboardTracking(): void {
    try {
      this.previousKeyboardAvoidMode = this.getUIContext().getKeyboardAvoidMode()
    } catch (_error) {
      this.previousKeyboardAvoidMode = undefined
    }
    const hostContext = this.getUIContext().getHostContext()
    if (hostContext === undefined) {
      try {
        this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)
      } catch (_error) {
      }
      return
    }
    window.getLastWindow(hostContext).then((win: window.Window): void => {
      if (this.isDisposed) {
        return
      }
      this.hostWindow = win
      try {
        win.on('keyboardHeightChange', this.handleKeyboardHeightChange)
        // 由 DittoDeskCover 按真实键盘高度平滑抬起底部输入框与底部渐隐层，避免整页被顶飞或双重避让。
        this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.NONE)
      } catch (_error) {
        this.hostWindow = null
        try {
          this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)
        } catch (_fallbackErr) {
        }
      }
    }).catch((): void => {
      if (this.isDisposed) {
        return
      }
      try {
        this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)
      } catch (_fallbackErr) {
      }
    })
  }

  private teardownKeyboardTracking(): void {
    if (this.hostWindow !== null) {
      try {
        this.hostWindow.off('keyboardHeightChange', this.handleKeyboardHeightChange)
      } catch (_error) {
      }
      this.hostWindow = null
    }
    if (this.previousKeyboardAvoidMode !== undefined) {
      try {
        this.getUIContext().setKeyboardAvoidMode(this.previousKeyboardAvoidMode)
      } catch (_error) {
      }
      this.previousKeyboardAvoidMode = undefined
    }
  }

  private getTopBarTotalHeight(): number {
    return this.topInsetVp + 56
  }

  private getComposerBarHeight(): number {
    const baseBottom = this.keyboardHeightVp > 0 ? 10 : Math.max(14, this.bottomInsetVp + 6)
    return 10 + this.composerSurfaceHeightVp + baseBottom
  }

  private getComposerBottomPadding(): number {
    if (this.keyboardHeightVp > 0) {
      return this.keyboardHeightVp + 10
    }
    return Math.max(14, this.bottomInsetVp + 6)
  }

  private getComposerVisualHeight(): number {
    return 10 + this.composerSurfaceHeightVp + this.getComposerBottomPadding()
  }

  private get hasOpenSheet(): boolean {
    return this.showContract || this.showManage || this.showCardDetail
  }

  private get zh(): boolean {
    return isChineseAppLanguage()
  }

  private get dark(): boolean {
    return getAppUiState().isDarkMode
  }

  private get freshCards(): DittoCard[] {
    return this.state.cards.filter((card: DittoCard) => card.status === DittoCardStatus.NEW)
  }

  private get scheduledCards(): DittoCard[] {
    return this.state.cards
      .filter((card: DittoCard) => card.status === DittoCardStatus.SCHEDULED)
      .sort((a: DittoCard, b: DittoCard) => a.deliverAt - b.deliverAt)
  }

  private get archivedCards(): DittoCard[] {
    return this.state.cards
      .filter((card: DittoCard) => card.status === DittoCardStatus.DONE || card.status === DittoCardStatus.DISMISSED)
      .slice(0, 12)
  }

  private get mood(): string {
    // 读取 changeTick / running 以便心情随状态刷新
    const tick = this.state.changeTick
    if (tick < 0) {
      return DittoMood.AWAKE
    }
    return getDittoService().getMood()
  }

  // ------------------------------------------------------------------ 动作

  private async catchUpNow(): Promise<void> {
    if (this.catchingUp || this.state.running) {
      return
    }
    this.catchingUp = true
    this.avatarTick += 1
    this.state.lastRunMessage = ''
    const produced = await getDittoService().catchUp(DittoRunReason.MANUAL)
    this.catchingUp = false
    if (produced > 0) {
      this.onMessage(this.zh ? `已整理好 ${produced} 张新卡片` : `${produced} new card${produced > 1 ? 's' : ''} on your Desk`)
    } else if (this.state.lastRunMessage !== '') {
      this.onMessage(this.state.lastRunMessage)
    }
  }

  private submitInput(text: string): void {
    const trimmed = text.trim()
    if (trimmed === '') {
      return
    }
    this.inputText = ''
    this.keyboardHeightVp = 0
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (_error) {
    }
    this.editingRoutineId = ''
    this.contractDraft = null
    this.contractParsing = true
    this.showContract = true
    getDittoService().parseRoutineDraft(trimmed).then((draft: DittoRoutineDraft): void => {
      this.contractDraft = draft
      this.contractParsing = false
    }).catch((): void => {
      this.contractDraft = getDittoService().parseRoutineHeuristic(trimmed)
      this.contractParsing = false
    })
  }

  private openNewAiRoutine(): void {
    this.keyboardHeightVp = 0
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (_error) {
    }
    this.editingRoutineId = ''
    this.contractParsing = false
    this.contractDraft = {
      kind: DittoRoutineKind.AI_TASK,
      title: '',
      instruction: '',
      trigger: DittoTriggerKind.DAILY,
      hour: 8,
      minute: 0,
      weekday: 1,
      dayOfMonth: new Date().getDate(),
      onceDate: resolveDefaultOnceDate(8, 0),
      countdownMinutes: 25,
      capabilities: [],
      attachedFiles: [],
      searchQuery: '',
      cardKind: DittoCardKind.BRIEFING,
      maxOutputTokens: 2400,
      remind: true,
      ringAlert: false,
      hideContentOnLockScreen: false,
      prePrepare: true,
      watchIntervalMinutes: 60,
      watchCriteria: ''
    }
    this.showContract = true
  }

  private getTodayBudgetProgress(): number {
    const _tick = this.state.changeTick
    if (_tick < 0) {
      return 0
    }
    const budget = Math.max(1, this.state.settings.dailyTokenBudget)
    return Math.max(0, Math.min(1, getDittoService().getTodayTokenUsage() / budget))
  }

  private openEditRoutine(routine: DittoRoutine): void {
    this.keyboardHeightVp = 0
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (_error) {
    }
    this.editingRoutineId = routine.id
    this.contractParsing = false
    this.contractDraft = {
      kind: routine.kind,
      title: routine.title,
      instruction: routine.instruction,
      trigger: routine.trigger,
      hour: routine.hour,
      minute: routine.minute,
      weekday: routine.weekday,
      dayOfMonth: routine.dayOfMonth,
      onceDate: routine.onceDate,
      countdownMinutes: routine.countdownMinutes,
      capabilities: routine.capabilities.slice(),
      attachedFiles: routine.attachedFiles.slice(),
      searchQuery: routine.searchQuery,
      cardKind: routine.cardKind,
      maxOutputTokens: routine.maxOutputTokens,
      remind: routine.remind,
      ringAlert: routine.ringAlert,
      hideContentOnLockScreen: routine.hideContentOnLockScreen,
      prePrepare: routine.prePrepare,
      watchIntervalMinutes: routine.watchIntervalMinutes,
      watchCriteria: routine.watchCriteria
    }
    this.showContract = true
  }

  private async confirmDraft(draft: DittoRoutineDraft): Promise<void> {
    const editingId = this.editingRoutineId
    this.showContract = false
    this.editingRoutineId = ''
    const service = getDittoService()
    if (editingId !== '') {
      const updated = await service.updateRoutine(editingId, draft)
      if (updated === null) {
        return
      }
      this.avatarTick += 1
      if (this.state.lastReminderError !== '') {
        this.onMessage(this.state.lastReminderError)
      } else {
        this.onMessage(this.zh ? `已保存「${updated.title}」` : `Saved “${updated.title}”`)
      }
      return
    }
    const routine = await service.addRoutine(draft)
    this.avatarTick += 1
    this.countdownNowMs = Date.now()
    const when = describeDittoTrigger(routine.trigger, routine.hour, routine.minute, routine.weekday, this.zh,
      routine.dayOfMonth, routine.onceDate, routine.watchIntervalMinutes, routine.countdownMinutes, routine.countdownTargetAt)
    if (routine.kind === DittoRoutineKind.SIMPLE_REMINDER) {
      if (this.state.lastReminderError !== '') {
        this.onMessage(this.state.lastReminderError)
      } else if (isCountdownTrigger(routine.trigger)) {
        this.onMessage(this.zh ? `已开始倒计时（${when}）` : `Countdown started (${when})`)
      } else {
        this.onMessage(this.zh ? `已设好简单提醒（${when}）` : `Reminder set (${when})`)
      }
      return
    }
    if (isWatchTrigger(routine.trigger)) {
      this.onMessage(this.zh ? `已开启持续跟进（${when}），正在建立首次基线…` :
        `Continuous watch active (${when}) — establishing baseline…`)
    } else if (this.state.lastReminderError !== '') {
      this.onMessage(this.state.lastReminderError)
    } else if (routine.reminderId >= 0) {
      this.onMessage(this.zh ? `已设好系统提醒（${when}），正在生成首份卡片…` :
        `System reminder set (${when}) — putting together your first card…`)
    } else {
      this.onMessage(this.zh ? `已交给 Ditto（${when}），正在为你整理首份卡片…` :
        `Saved (${when}) — putting together your first card…`)
    }
    // 创建后立即跑一次，让用户当场看到卡片并验证数据源/模型链路正常。
    const outcome = await service.runRoutineNow(routine.id)
    if (outcome !== 'card' && this.state.lastRunMessage !== '') {
      this.onMessage(this.state.lastRunMessage)
    }
  }

  private openCardInChat(card: DittoCard): void {
    const draft = this.zh ?
      `关于 Ditto 卡片「${card.title}」：\n${card.body}\n\n请帮我继续深入：` :
      `About the Ditto card “${card.title}”:\n${card.body}\n\nHelp me dig deeper: `
    this.onOpenInChat(draft)
  }

  private copyPlainText(text: string): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)
      void pasteboard.getSystemPasteboard().setData(data)
      this.onMessage(this.zh ? '已复制' : 'Copied')
    } catch (_error) {
    }
  }

  private copyCard(card: DittoCard): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, `${card.title}\n${card.body}`)
      void pasteboard.getSystemPasteboard().setData(data)
      this.onMessage(this.zh ? '已复制' : 'Copied')
    } catch (_error) {
    }
  }

  private openSource(kind: string, ref: string, title: string): void {
    if (kind === DittoCapability.CONVERSATIONS) {
      this.onOpenSession(ref, title)
      return
    }
    if (kind === DittoCapability.WEB && ref.startsWith('http')) {
      try {
        const context = this.getUIContext().getHostContext() as common.UIAbilityContext
        void context.openLink(ref)
      } catch (_error) {
      }
    }
  }

  private animateCardAction(action: () => void): void {
    this.getUIContext().animateTo({ duration: 360, curve: Curve.FastOutSlowIn }, action)
  }

  private get deskBackgroundColor(): ResourceColor {
    return $r('sys.color.background_secondary')
  }

  private resolveDeskBgHex(): string {
    const _darkMode = this.dark
    try {
      const hostContext = this.getUIContext().getHostContext()
      if (hostContext) {
        const argb = hostContext.resourceManager.getColorSync($r('sys.color.background_secondary').id)
        const rgb = (argb & 0x00FFFFFF).toString(16).padStart(6, '0').toUpperCase()
        return `#${rgb}`
      }
    } catch (_err) {
    }
    return _darkMode ? '#191A1C' : '#F1F3F5'
  }

  // ------------------------------------------------------------------ 场景

  @Builder
  private Scene() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: this.dark ?
            [[DITTO_PLUM, 0], ['#2B1D4B', 0.6], [this.resolveDeskBgHex(), 1]] :
            [[DITTO_DAWN, 0], ['#FBE9F2', 0.6], [this.resolveDeskBgHex(), 1]]
        })

      // 日出：太阳随进入缓缓升起，用径向渐变光晕替代高开销大半径阴影
      Stack({ alignContent: Alignment.Center }) {
        Stack()
          .width(340)
          .height(340)
          .borderRadius(170)
          .radialGradient({
            center: ['50%', '50%'],
            radius: 170,
            colors: [
              [this.dark ? '#48FF8C3C' : '#3DFF9A4D', 0],
              [this.dark ? '#18FF8C3C' : '#14FF8C3C', 0.6],
              ['#00FF8C3C', 1]
            ]
          })

        Column()
          .width(220)
          .height(220)
          .borderRadius(110)
          .linearGradient({ direction: GradientDirection.Bottom, colors: [['#FFD27A', 0], ['#FF7A30', 0.72]] })
          .opacity(this.dark ? 0.92 : 0.85)
      }
      .width(340)
      .height(340)
      .position({ x: '68%', y: '100%' })
      .translate({ x: -170, y: -120 - 70 * this.sceneRise })

      Image($r('app.media.ditto_scene_hills'))
        .width('100%')
        .height(110)
        .objectFit(ImageFit.Fill)
        .opacity(this.dark ? 1 : 0.85)

      Column()
        .width('100%')
        .height(70)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [[withColorAlpha(this.resolveDeskBgHex(), '00'), 0], [this.resolveDeskBgHex(), 1]]
        })
    }
    .width('100%')
    .height(this.topInsetVp + 290)
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }

  // ------------------------------------------------------------------ 顶栏 / 问候

  @Builder
  private TopBar() {
    Row() {
      DittoCircleMaterialButton({
        topBarIcon: DittoTopBarIconKind.HIDE,
        iconSize: 22,
        iconAppearDelayMs: 200,
        iconPlayTick: this.hideIconTick,
        buttonSize: 40,
        label: this.zh ? '收起' : 'Close',
        onActivate: (): void => {
          this.hideIconTick += 1
          this.onClose()
        }
      })
      Blank()
      Row({ space: 8 }) {
        DittoAvatar({
          avatarSize: 30,
          mood: this.mood,
          busy: this.state.running && !this.hasOpenSheet,
          blink: !this.hasOpenSheet,
          playTick: this.avatarTick
        })
        Image($r('app.media.ditto_wordmark_dusk'))
          .width(66)
          .height(25)
          .objectFit(ImageFit.Contain)
      }
      Blank()
      DittoCircleMaterialButton({
        topBarIcon: DittoTopBarIconKind.MANAGE,
        iconSize: 22,
        iconAppearDelayMs: 280,
        iconPlayTick: this.manageIconTick,
        buttonSize: 40,
        label: this.zh ? '管理' : 'Manage',
        onActivate: (): void => {
          this.manageIconTick += 1
          this.manageTab = DittoManageTab.ROUTINES
          this.showManage = true
        }
      })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: this.topInsetVp + 8 })
  }

  private getStatusLine(): string {
    if (this.state.running) {
      return this.zh ? `正在安静地整理「${this.state.runningTitle}」…` : `Quietly working on “${this.state.runningTitle}”…`
    }
    if (getDittoService().isBudgetExhausted()) {
      return this.zh ? '今日预算已用完，Ditto 正在休息，明天自动醒来' : 'Budget reached — resting until tomorrow'
    }
    const enabled = this.state.routines.filter((item: DittoRoutine) => item.enabled)
    if (enabled.length === 0) {
      return this.zh ? '还没有交代任何事，Ditto 正在打盹' : 'Nothing to look after yet'
    }
    const last = this.state.receipts.length > 0 ? this.state.receipts[0].startedAt : 0
    return this.zh ?
      `正在关照 ${enabled.length} 件事 · 上次醒来 ${formatDittoRelativeTime(last, true)}` :
      `Looking after ${enabled.length} thing${enabled.length > 1 ? 's' : ''} · last awake ${formatDittoRelativeTime(last, false)}`
  }

  @Builder
  private Greeting() {
    Column({ space: 6 }) {
      Column({ space: 6 }) {
        Text(getDittoGreeting(this.zh))
          .fontSize(34)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.dark ? '#F4F1FA' : DITTO_PLUM)
          .fontFamily(DITTO_HEADING_FONT)
        Text(this.getStatusLine())
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(14)
          .fontColor(this.dark ? '#CDC5DF' : '#5B4E78')
          .maxLines(2)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding({ left: 20, right: 20 })

      Scroll() {
        Row({ space: 10 }) {
          DittoPillMaterialButton({
            label: this.state.running || this.catchingUp ? (this.zh ? '整理中' : 'Working') : (this.zh ? '立即整理' : 'Catch up'),
            symbol: $r('sys.symbol.arrow_clockwise'),
            surfaceHeight: 44,
            horizontalPadding: 16,
            fontSize: 14,
            fontWeight: FontWeight.Medium,
            materialColor: withColorAlpha(DITTO_PINK, this.dark ? '38' : '28'),
            fallbackBackgroundColor: withColorAlpha(DITTO_PINK, this.dark ? '38' : '24'),
            textColor: this.dark ? '#FF9AC6' : '#C41D63',
            iconColor: this.dark ? '#FF9AC6' : '#C41D63',
            iconSize: 16,
            busy: this.state.running || this.catchingUp,
            onActivate: (): void => {
              void this.catchUpNow()
            }
          })

          DittoPillMaterialButton({
            label: this.zh ? '新增' : 'New',
            symbol: $r('sys.symbol.plus'),
            surfaceHeight: 44,
            horizontalPadding: 15,
            fontSize: 13.5,
            fontWeight: FontWeight.Medium,
            materialColor: Color.Transparent,
            fallbackBackgroundColor: this.dark ? '#1AFFFFFF' : '#B3FFFFFF',
            textColor: $r('app.color.text_primary'),
            iconColor: DITTO_PINK,
            iconSize: 14,
            onActivate: (): void => this.openNewAiRoutine()
          })

          DittoPillMaterialButton({
            label: `${formatDittoTokens(getDittoService().getTodayTokenUsage())} / ${formatDittoTokens(this.state.settings.dailyTokenBudget)}`,
            imageResource: getDittoGlyphResource(DittoGlyph.BUDGET),
            surfaceHeight: 44,
            horizontalPadding: 14,
            fontSize: 13,
            fontWeight: FontWeight.Normal,
            materialColor: Color.Transparent,
            fallbackBackgroundColor: this.dark ? '#1AFFFFFF' : '#B3FFFFFF',
            textColor: $r('app.color.text_primary'),
            iconSize: 16,
            tabularNums: true,
            progress: this.getTodayBudgetProgress(),
            progressColors: this.dark ? [
              ['#427C5CFF', 0],
              ['#4DFF4F9A', 0.6],
              ['#45FFB23E', 1]
            ] : [
              ['#2B7C5CFF', 0],
              ['#36FF4F9A', 0.6],
              ['#30FFB23E', 1]
            ],
            onActivate: (): void => {
              this.manageTab = DittoManageTab.MEMORY
              this.showManage = true
            }
          })
        }
        .clip(false)
        .padding({ left: 20, right: 20, top: 2, bottom: 4 })
      }
      .width('100%')
      .align(Alignment.Start)
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .clip(false)
      .margin({ top: 10 })
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding({ top: 26 })
  }

  // ------------------------------------------------------------------ 卡片

  @Builder
  private DeskSectionHeader() {
    Row({ space: 8 }) {
      Image(getDittoGlyphResource(DittoGlyph.DESK))
        .width(18)
        .height(18)
      Text(this.zh ? '你的桌面' : 'Your Desk')
        .fontFamily(DITTO_HEADING_FONT)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
      Blank()
      if (this.freshCards.length > 0) {
        Text(`${this.freshCards.length}`)
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .padding({ top: 6, bottom: 6, left: 8 })
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 26, bottom: 10 })
  }

  @Builder
  private ArchiveSectionHeader() {
    Row({ space: 8 }) {
      Image(getDittoGlyphResource(DittoGlyph.HANDLED))
        .width(18)
        .height(18)
      Text(this.zh ? '已处理' : 'Handled')
        .fontFamily(DITTO_HEADING_FONT)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
      Text(`${this.archivedCards.length}`)
        .fontFamily(DITTO_BODY_FONT)
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
      Blank()
      Text(this.zh ? '清空' : 'Clear')
        .fontFamily(DITTO_BODY_FONT)
        .fontSize(13)
        .fontColor($r('app.color.status_error'))
        .padding({ top: 6, bottom: 6, left: 10 })
        .onClick((): void => {
          this.animateCardAction((): void => {
            void getDittoService().clearArchivedCards()
          })
        })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 24, bottom: 10 })
  }

  @Builder
  private SectionHeader(glyph: string, title: string, trailing: string, onTrailing?: () => void) {
    Row({ space: 8 }) {
      Image(getDittoGlyphResource(glyph))
        .width(18)
        .height(18)
      Text(title)
        .fontFamily(DITTO_HEADING_FONT)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
      Blank()
      if (trailing !== '') {
        Text(trailing)
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .padding({ top: 6, bottom: 6, left: 8 })
          .onClick((): void => {
            if (onTrailing !== undefined) {
              onTrailing()
            }
          })
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 26, bottom: 10 })
  }

  @Builder
  private CardPreviewContent(card: DittoCard, archived: boolean) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Stack() {
          Image(getDittoGlyphResource(getDittoCardGlyph(card.kind)))
            .width(17)
            .height(17)
        }
        .width(32)
        .height(32)
        .borderRadius(10)
        .backgroundColor(getDittoGlyphTile(getDittoCardGlyph(card.kind), this.dark))

        Column({ space: 1 }) {
          Text(card.routineTitle)
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(getDittoGlyphHue(getDittoCardGlyph(card.kind), this.dark))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(archived ?
            `${card.status === DittoCardStatus.DONE ? (this.zh ? '已完成' : 'Done') : (this.zh ? '已收起' : 'Dismissed')} · ${formatDittoClock(card.createdAt)}` :
            `${getDittoCardKindLabel(card.kind, this.zh)} · ${formatDittoClock(card.createdAt)}`)
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(10.5)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(stripDittoMarkdown(card.title))
        .fontFamily(DITTO_HEADING_FONT)
        .fontSize(15)
        .lineHeight(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Text(stripDittoMarkdown(card.body))
        .fontFamily(DITTO_BODY_FONT)
        .fontSize(12.5)
        .lineHeight(18)
        .fontColor($r('app.color.text_secondary'))
        .maxLines(archived ? 2 : 3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .layoutWeight(1)

      if (!archived) {
        Row({ space: 8 }) {
          Text(card.sources.length > 0 ?
            (this.zh ? `${card.sources.length} 条来源 · 点击阅读` : `${card.sources.length} sources · Read`) :
            (this.zh ? '点击阅读全文' : 'Tap to read'))
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(12)
              .fontColor([DITTO_PINK])
            Text(this.zh ? '确认' : 'Done')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(11.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(DITTO_PINK)
          }
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .borderRadius(9)
          .backgroundColor(withColorAlpha(DITTO_PINK, this.dark ? '22' : '14'))
          .onClick((): void => {
            this.animateCardAction((): void => {
              void getDittoService().markCardDone(card.id)
            })
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      } else {
        Row({ space: 8 }) {
          Text(this.zh ? '放回桌面' : 'Restore')
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(DITTO_PINK)
            .padding({ left: 9, right: 9, top: 4, bottom: 4 })
            .borderRadius(9)
            .backgroundColor(withColorAlpha(DITTO_PINK, this.dark ? '22' : '14'))
            .onClick((): void => {
              this.animateCardAction((): void => {
                void getDittoService().restoreCard(card.id)
              })
            })
          Blank()
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.trash'))
              .fontSize(12)
              .fontColor([$r('app.color.status_error')])
            Text(this.zh ? '删除' : 'Delete')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(11.5)
              .fontColor($r('app.color.status_error'))
          }
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .borderRadius(9)
          .backgroundColor(this.dark ? '#1CE5484D' : '#12E5484D')
          .onClick((): void => {
            this.animateCardAction((): void => {
              void getDittoService().deleteCard(card.id)
            })
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .width(this.getPreviewCardWidth())
    .height(archived ? 172 : 196)
  }

  @Builder
  private CardPreviewTile(card: DittoCard, _index: number, archived: boolean) {
    Stack() {
      ImmersiveListSurface({
        isImmersive: true,
        receivePointLight: false,
        cornerRadius: 20,
        layoutWidth: this.getPreviewCardWidth()
      }) {
        this.CardPreviewContent(card, archived)
      }
    }
    .opacity(archived ? 0.86 : 1)
    .onClick((): void => this.openCardDetail(card))
  }

  @Builder
  private RunningCard() {
    Column() {
      ImmersiveListSurface({ isImmersive: true, receivePointLight: false, cornerRadius: 20 }) {
        Row({ space: 12 }) {
          DittoAvatar({ avatarSize: 44, mood: DittoMood.HAPPY, busy: !this.hasOpenSheet, animateOnAppear: false, blink: false })
          Column({ space: 6 }) {
            Text(this.zh ? `正在整理「${this.state.runningTitle}」` : `Working on “${this.state.runningTitle}”`)
              .fontFamily(DITTO_HEADING_FONT)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Progress({ value: 0, total: 100, type: ProgressType.Linear })
              .style({ enableScanEffect: true })
              .width('100%')
              .height(4)
              .color(DITTO_PINK)
            Text(this.zh ? '只读取你授权的内容，完成后放到桌面' : 'Reading only what you allowed')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .padding(14)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, bottom: 12 })
    .clip(false)
  }

  @Builder
  private EmptyDesk() {
    Column({ space: 12 }) {
      DittoAvatar({ avatarSize: 72, mood: this.state.routines.length === 0 ? DittoMood.ASLEEP : DittoMood.AWAKE, circle: true, blink: !this.hasOpenSheet })
      Text(this.state.routines.length === 0 ?
        (this.zh ? '桌面还空着' : 'Your Desk is clear') :
        (this.zh ? '一切都整理好了' : 'All caught up'))
        .fontFamily(DITTO_HEADING_FONT)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
      Text(this.state.routines.length === 0 ?
        (this.zh ? '从下面挑一个开始，或者在底部用一句话告诉 Ditto。' : 'Pick one below, or tell Ditto in a sentence.') :
        (this.zh ? '到点或你打开应用时，Ditto 会把新内容放在这里。' : 'New cards land here when routines wake.'))
        .fontFamily(DITTO_BODY_FONT)
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 18, bottom: 8, left: 32, right: 32 })
  }

  @Builder
  private TemplateCard(template: DittoTemplate, _index: number) {
    Column() {
      ImmersiveListSurface({ isImmersive: true, cornerRadius: 20 }) {
        Row({ space: 12 }) {
          Stack() {
            Image(getDittoGlyphResource(template.glyph))
              .width(22)
              .height(22)
          }
          .width(42)
          .height(42)
          .borderRadius(14)
          .backgroundColor(getDittoGlyphTile(template.glyph, this.dark))
          Column({ space: 3 }) {
            Text(this.zh ? template.zhTitle : template.enTitle)
              .fontFamily(DITTO_HEADING_FONT)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Text(this.zh ? template.zhText : template.enText)
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          SymbolGlyph($r('sys.symbol.plus_circle'))
            .fontSize(20)
            .fontColor([DITTO_PINK])
        }
        .padding(14)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, bottom: 10 })
    .clip(false)
    .onClick((): void => this.submitInput(this.zh ? template.zhText : template.enText))
  }

  private hasPreparedCard(routine: DittoRoutine): boolean {
    return getDittoService().getPreparedCardForRoutine(routine.id) !== null
  }

  private describeNextRun(routine: DittoRoutine): string {
    if (!routine.enabled) {
      if (isCountdownTrigger(routine.trigger)) {
        return this.zh ? `${routine.countdownMinutes} 分钟倒计时 · 已结束` : `${routine.countdownMinutes}-min timer · Ended`
      }
      return this.zh ? '已暂停' : 'Paused'
    }
    if (isCountdownTrigger(routine.trigger)) {
      const now = this.countdownNowMs
      if (routine.countdownTargetAt > now) {
        return describeDittoTrigger(routine.trigger, routine.hour, routine.minute, routine.weekday, this.zh,
          routine.dayOfMonth, routine.onceDate, routine.watchIntervalMinutes, routine.countdownMinutes, routine.countdownTargetAt)
      }
      return this.zh ? '倒计时已到点' : 'Countdown finished'
    }
    if (isWatchTrigger(routine.trigger)) {
      const base = describeDittoTrigger(routine.trigger, routine.hour, routine.minute, routine.weekday, this.zh,
        routine.dayOfMonth, routine.onceDate, routine.watchIntervalMinutes)
      if (routine.lastRunAt > 0) {
        return `${base} · ${this.zh ? '上次巡检 ' : 'Checked '}${formatDittoRelativeTime(routine.lastRunAt, this.zh)}`
      }
      return base
    }
    const prepared = getDittoService().getPreparedCardForRoutine(routine.id)
    if (prepared !== null && prepared.deliverAt > 0) {
      return (this.zh ? '已备好 · ' : 'Ready · ') + formatDittoDeliveryLabel(prepared.deliverAt, this.zh)
    }
    const nextAt = getDittoNextRunAt(routine, Date.now())
    if (nextAt <= 0) {
      if (routine.trigger === DittoTriggerKind.ONCE) {
        return this.zh ? '已完成' : 'Completed'
      }
      return describeDittoTrigger(routine.trigger, routine.hour, routine.minute, routine.weekday, this.zh,
        routine.dayOfMonth, routine.onceDate, routine.watchIntervalMinutes)
    }
    if (nextAt <= Date.now()) {
      return routine.kind === DittoRoutineKind.SIMPLE_REMINDER ?
        (this.zh ? '提醒已到点' : 'Reminder due') :
        (this.zh ? '待打开时整理' : 'Due — on next open')
    }
    return describeDittoTrigger(routine.trigger, routine.hour, routine.minute, routine.weekday, this.zh,
      routine.dayOfMonth, routine.onceDate, routine.watchIntervalMinutes)
  }

  @Builder
  private ScheduledStrip() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Circle()
          .width(7)
          .height(7)
          .fill('#2BB673')
        Text(this.zh ?
          `已提前备稿 ${this.scheduledCards.length} 份，届前有新动态自动更新` :
          `${this.scheduledCards.length} pre-prepared draft${this.scheduledCards.length > 1 ? 's' : ''}, auto-refreshes before delivery`)
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor('#2BB673')
          .layoutWeight(1)
        SymbolGlyph(this.showScheduled ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
          .fontSize(13)
          .fontColor(['#2BB673'])
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      .borderRadius(14)
      .backgroundColor(this.dark ? '#1C2BB673' : '#142BB673')
      .onClick((): void => {
        this.getUIContext().animateTo({ duration: 220, curve: Curve.FastOutSlowIn }, (): void => {
          this.showScheduled = !this.showScheduled
        })
      })

      if (this.showScheduled) {
        ForEach(this.scheduledCards, (card: DittoCard) => {
          Row({ space: 10 }) {
            Column({ space: 3 }) {
              Text(stripDittoMarkdown(card.title))
                .fontFamily(DITTO_HEADING_FONT)
                .fontSize(13.5)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.zh ?
                `预定推送：${formatDittoDeliveryLabel(card.deliverAt, true)} · 更新于 ${formatDittoClock(card.createdAt)}` :
                `Scheduled: ${formatDittoDeliveryLabel(card.deliverAt, false)} · Updated ${formatDittoClock(card.createdAt)}`)
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(11.5)
                .fontColor($r('app.color.text_secondary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Text(this.zh ? '查看' : 'Preview')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(DITTO_PINK)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(10)
              .backgroundColor(withColorAlpha(DITTO_PINK, this.dark ? '22' : '16'))
              .onClick((): void => this.openCardDetail(card))
          }
          .width('100%')
          .padding({ left: 14, right: 12, top: 10, bottom: 10 })
          .borderRadius(14)
          .backgroundColor(this.dark ? '#14FFFFFF' : '#CCFDFCFF')
          .onClick((): void => this.openCardDetail(card))
        }, (card: DittoCard) => `${card.id}_${card.deliverAt}_${card.createdAt}`)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
    .margin({ top: 6, bottom: 6 })
  }

  @Builder
  private RoutineChip(routine: DittoRoutine) {
    Stack() {
      ImmersiveListSurface({
        isImmersive: true,
        cornerRadius: 20,
        layoutWidth: this.getRoutineCardWidth()
      }) {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Stack() {
              Image(getDittoGlyphResource(getDittoRoutineGlyph(routine.kind, routine.trigger)))
                .width(17)
                .height(17)
            }
            .width(32)
            .height(32)
            .borderRadius(10)
            .backgroundColor(getDittoGlyphTile(getDittoRoutineGlyph(routine.kind, routine.trigger), this.dark))
            Column({ space: 1 }) {
              Text(routine.title)
                .fontFamily(DITTO_HEADING_FONT)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.describeNextRun(routine))
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(11)
                .fontColor(this.hasPreparedCard(routine) ? '#2BB673' : $r('app.color.text_secondary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            if (!routine.enabled) {
              Text(isCountdownTrigger(routine.trigger) ? (this.zh ? '已结束' : 'Done') : (this.zh ? '暂停' : 'Off'))
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(11)
                .fontColor($r('app.color.text_secondary'))
            } else if (isCountdownTrigger(routine.trigger)) {
              Text(formatDittoCountdownRemaining(routine.countdownTargetAt, this.zh, this.countdownNowMs))
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontFeature('"tnum" on')
                .fontColor(DITTO_PINK)
            } else if (routine.kind === DittoRoutineKind.SIMPLE_REMINDER) {
              Text(routine.ringAlert ? (this.zh ? '响铃提醒' : 'Ring') : (this.zh ? '简单提醒' : 'Reminder'))
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(DITTO_PINK)
            } else if (isWatchTrigger(routine.trigger)) {
              Text(this.zh ? '跟进中' : 'Watching')
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor('#2BB673')
            } else if (this.hasPreparedCard(routine)) {
              Text(this.zh ? '已备好' : 'Ready')
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor('#2BB673')
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          Text(isWatchTrigger(routine.trigger) && routine.watchSnapshot !== '' ?
            (this.zh ? `最新状态：${routine.watchSnapshot}` : `Latest: ${routine.watchSnapshot}`) :
            (routine.instruction.trim() !== '' ? routine.instruction :
              (isCountdownTrigger(routine.trigger) ?
                (routine.hideContentOnLockScreen ?
                  (this.zh ? '本地倒计时 · 锁屏隐藏内容' : 'Local countdown · lock screen private') :
                  (this.zh ? '本地倒计时 · 零模型消耗' : 'Local countdown · 0 tokens')) :
                (routine.kind === DittoRoutineKind.SIMPLE_REMINDER ?
                  (routine.hideContentOnLockScreen ?
                    (this.zh ? '本地定时提醒 · 锁屏隐藏内容' : 'Local reminder · lock screen private') :
                    (this.zh ? '本地定时提醒 · 零模型消耗' : 'Local reminder · 0 tokens')) :
                  ''))))
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(12.5)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .layoutWeight(1)
        }
        .alignItems(HorizontalAlign.Start)
        .padding(14)
        .width(this.getRoutineCardWidth())
        .height(126)
      }
    }
    .opacity(routine.enabled ? 1 : 0.6)
    .onClick((): void => {
      this.openEditRoutine(routine)
    })
  }

  @Builder
  private PrinciplesRow() {
    Row({ space: 14 }) {
      this.PrincipleBadge(DittoGlyph.DRAFTS, this.zh ? '只写草稿' : 'Drafts only')
      this.PrincipleBadge(DittoGlyph.ALLOW, this.zh ? '仅限授权' : 'Only allowed')
      this.PrincipleBadge(DittoGlyph.RECORD, this.zh ? '全程回执' : 'On record')
    }
    .padding({ top: 22, bottom: 10 })
    .onClick((): void => {
      this.manageTab = DittoManageTab.RECEIPTS
      this.showManage = true
    })
  }

  @Builder
  private PrincipleBadge(glyph: string, label: string) {
    Row({ space: 5 }) {
      Image(getDittoGlyphResource(glyph))
        .width(14)
        .height(14)
      Text(label)
        .fontFamily(DITTO_BODY_FONT)
        .fontSize(11)
        .fontColor(getDittoGlyphHue(glyph, this.dark))
    }
  }

  @Builder
  private TopFadeMask() {
    Column()
      .width('100%')
      .height(this.getTopBarTotalHeight() + 36)
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: [
          [withColorAlpha(this.dark ? DITTO_PLUM : DITTO_DAWN, 'EB'), 0],
          [withColorAlpha(this.dark ? DITTO_PLUM : DITTO_DAWN, 'B0'), 0.52],
          [withColorAlpha(this.dark ? DITTO_PLUM : DITTO_DAWN, '00'), 1]
        ]
      })
      .opacity(this.topFadeVisible ? 1 : 0)
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  private BottomFadeMask() {
    Column() {
      Column()
        .width('100%')
        .height(this.getComposerBarHeight() + 42)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            [withColorAlpha(this.resolveDeskBgHex(), '00'), 0],
            [withColorAlpha(this.resolveDeskBgHex(), 'B8'), 0.45],
            [withColorAlpha(this.resolveDeskBgHex(), 'F2'), 0.80],
            [this.resolveDeskBgHex(), 1]
          ]
        })

      if (this.keyboardHeightVp > 0) {
        Column()
          .width('100%')
          .height(this.keyboardHeightVp)
          .backgroundColor(this.deskBackgroundColor)
      }
    }
    .width('100%')
    .hitTestBehavior(HitTestMode.None)
    .position({ x: 0, y: '100%' })
    .translate({ x: 0, y: '-100%' })
  }

  // ------------------------------------------------------------------ 输入

  @Builder
  private Composer() {
    Column() {
      Row({ space: 10 }) {
        ImmersiveInputSurface({ minSurfaceHeight: 52, maxSurfaceHeight: 132, cornerRadius: 26, layoutWeightValue: 1 }) {
          Row({ space: 8 }) {
            Stack({ alignContent: Alignment.Center }) {
              DittoAvatar({ avatarSize: 26, mood: this.mood, circle: true, animateOnAppear: false, blink: false })
            }
            .width(26)
            .height(40)
            .flexShrink(0)

            TextArea({
              text: this.inputText,
              placeholder: this.zh ? '告诉 Ditto 要关照什么…' : 'Tell Ditto what to look after…'
            })
              .fontFamily(DITTO_BODY_FONT)
              .placeholderFont({ size: 15, family: DITTO_BODY_FONT })
              .layoutWeight(1)
              .constraintSize({ minHeight: 40, maxHeight: 120 })
              .fontSize(15)
              .lineHeight(22)
              .padding({ left: 0, right: 0, top: 9, bottom: 9 })
              .backgroundColor(Color.Transparent)
              .caretColor(DITTO_PINK)
              .enterKeyType(EnterKeyType.Send)
              .onChange((value: string): void => {
                this.inputText = value
              })
              .onSubmit((): void => this.submitInput(this.inputText))
          }
          .alignItems(VerticalAlign.Bottom)
          .padding({ left: 13, right: 14, top: 6, bottom: 6 })
          .onSizeChange((_oldSize: SizeOptions, newSize: SizeOptions): void => {
            const h = Number(newSize.height)
            if (Number.isFinite(h) && h > 0) {
              const clamped = Math.max(52, Math.min(132, h))
              if (Math.abs(clamped - this.composerSurfaceHeightVp) > 0.5) {
                this.composerSurfaceHeightVp = clamped
              }
            }
          })
        }
        InteractiveMaterialButton({
          surfaceWidth: 52,
          surfaceHeight: 52,
          buttonType: ButtonType.Circle,
          materialColor: this.inputText.trim() !== '' ? DITTO_PINK : Color.Transparent,
          applyShadow: true,
          isEnabled: this.inputText.trim() !== '',
          accessibilityLabel: this.zh ? '交给 Ditto' : 'Send to Ditto',
          onActivate: (): void => this.submitInput(this.inputText)
        }) {
          SymbolGlyph(this.inputText.trim() !== '' ? $r('sys.symbol.paperplane_fill') : $r('sys.symbol.paperplane'))
            .fontSize(20)
            .fontColor([this.inputText.trim() !== '' ? DITTO_PINK_INK : $r('app.color.text_secondary')])
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)
      .constraintSize(this.getContentMaxWidth() > 0 ? { maxWidth: this.getContentMaxWidth() } : {})
      .padding({ left: 16, right: 16, top: 10, bottom: this.getComposerBottomPadding() })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .position({ x: 0, y: '100%' })
    .translate({ x: 0, y: '-100%' })
  }

  // ------------------------------------------------------------------ 弹层

  @Builder
  private ContractSheetBuilder() {
    DittoContractSheet({
      draft: this.contractDraft,
      isEditing: this.editingRoutineId !== '',
      parsing: this.contractParsing,
      bottomInsetVp: this.bottomInsetVp,
      onConfirm: (draft: DittoRoutineDraft): void => {
        void this.confirmDraft(draft)
      },
      onCancel: (): void => {
        this.showContract = false
        this.editingRoutineId = ''
      }
    })
  }

  @Builder
  private CardDetailSheetBuilder() {
    DittoCardDetailSheet({
      card: this.detailCard,
      bottomInsetVp: this.bottomInsetVp,
      onClose: (): void => {
        this.showCardDetail = false
      },
      onCopy: (card: DittoCard): void => this.copyCard(card),
      onCopyPlainText: (text: string): void => this.copyPlainText(text),
      onOpenInChat: (card: DittoCard): void => {
        this.showCardDetail = false
        setTimeout((): void => this.openCardInChat(card), 220)
      },
      onConfirmDone: (card: DittoCard): void => {
        this.showCardDetail = false
        this.animateCardAction((): void => {
          void getDittoService().markCardDone(card.id)
        })
      },
      onFewer: (card: DittoCard): void => {
        this.showCardDetail = false
        this.animateCardAction((): void => {
          getDittoService().dismissCardFewer(card.id).then((factor: number): void => {
            if (factor > 1) {
              this.onMessage(this.zh ? `好的，这类内容会放慢到 ${factor} 倍间隔` : `Got it — slowed down ×${factor}`)
            }
          })
        })
      },
      onRestore: (card: DittoCard): void => {
        this.showCardDetail = false
        this.animateCardAction((): void => {
          void getDittoService().restoreCard(card.id)
        })
      },
      onDelete: (card: DittoCard): void => {
        this.showCardDetail = false
        this.animateCardAction((): void => {
          void getDittoService().deleteCard(card.id)
        })
      },
      onDeliverNow: (card: DittoCard): void => {
        this.showCardDetail = false
        this.animateCardAction((): void => {
          void getDittoService().deliverScheduledCardNow(card.id)
        })
      },
      onOpenSource: (kind: string, ref: string, title: string): void => {
        this.openSource(kind, ref, title)
      }
    })
  }

  @Builder
  private ManageSheetBuilder() {
    DittoManageSheet({
      initialTab: this.manageTab,
      bottomInsetVp: this.bottomInsetVp,
      keyboardHeightVp: this.sheetKeyboardHeightVp,
      onClose: (): void => {
        this.showManage = false
        this.sheetKeyboardHeightVp = 0
      },
      onEditRoutine: (routine: DittoRoutine): void => {
        this.showManage = false
        setTimeout((): void => this.openEditRoutine(routine), 260)
      },
      onReplayIntro: (): void => {
        this.showManage = false
        setTimeout((): void => this.onReplayIntro(), 260)
      },
      onMessage: (text: string): void => this.onMessage(text)
    })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.deskBackgroundColor)

      this.Scene()

      Scroll(this.deskScroller) {
        Column() {
          Column() {
            this.Greeting()

          if (this.contentShown) {
            this.DeskSectionHeader()

            if (this.state.running) {
              this.RunningCard()
            }

            if (this.freshCards.length === 0 && !this.state.running) {
              this.EmptyDesk()
            } else if (this.freshCards.length > 0) {
              Scroll() {
                Row({ space: 12 }) {
                  ForEach(this.freshCards, (card: DittoCard, index: number) => {
                    this.CardPreviewTile(card, index, false)
                  }, (card: DittoCard) => `${card.id}_${card.status}_${this.viewportWidthVp}`)
                }
                .padding({ left: 16, right: 16, top: 4, bottom: 10 })
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .edgeEffect(EdgeEffect.Spring)
              .width('100%')
              .clip(false)
            }

            if (this.scheduledCards.length > 0) {
              this.ScheduledStrip()
            }

            if (this.state.routines.length === 0) {
              this.SectionHeader(DittoGlyph.SPARK, this.zh ? '从这里开始' : 'Start here', '')
              ForEach(TEMPLATES, (template: DittoTemplate, index: number) => {
                this.TemplateCard(template, index)
              }, (template: DittoTemplate) => template.enTitle)
            } else {
              this.SectionHeader(DittoGlyph.ROUTINE, this.zh ? '你的关注' : 'Following',
                this.zh ? '管理' : 'Manage', (): void => {
                  this.manageTab = DittoManageTab.ROUTINES
                  this.showManage = true
                })
              Scroll() {
                Row({ space: 12 }) {
                  ForEach(this.state.routines, (routine: DittoRoutine) => {
                    this.RoutineChip(routine)
                  }, (routine: DittoRoutine) => `${routine.id}_${routine.title}_${routine.instruction}_${routine.trigger}_${routine.hour}_${routine.minute}_${routine.weekday}_${routine.watchIntervalMinutes}_${routine.watchSnapshot}_${routine.enabled}_${routine.lastRunAt}_${routine.quietFactor}_${routine.preparedForAt}_${this.viewportWidthVp}`)
                }
                .padding({ left: 16, right: 16, top: 4, bottom: 10 })
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .edgeEffect(EdgeEffect.Spring)
              .width('100%')
              .clip(false)
            }

            if (this.archivedCards.length > 0) {
              this.ArchiveSectionHeader()
              Scroll() {
                Row({ space: 12 }) {
                  ForEach(this.archivedCards, (card: DittoCard, index: number) => {
                    this.CardPreviewTile(card, index, true)
                  }, (card: DittoCard) => `${card.id}_${card.status}_${this.viewportWidthVp}`)
                }
                .padding({ left: 16, right: 16, top: 4, bottom: 10 })
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .edgeEffect(EdgeEffect.Spring)
              .width('100%')
              .clip(false)
            }

            this.PrinciplesRow()
          }
          }
          .width('100%')
          .constraintSize(this.getContentMaxWidth() > 0 ? { maxWidth: this.getContentMaxWidth() } : {})
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .padding({ top: this.getTopBarTotalHeight(), bottom: this.getComposerVisualHeight() + 20 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .align(Alignment.Top)
      .onDidScroll((): void => {
        const yOffset = this.deskScroller.currentOffset()?.yOffset ?? 0
        const nextVisible = yOffset > 12
        if (nextVisible !== this.topFadeVisible) {
          try {
            this.getUIContext().animateTo({ duration: 180, curve: Curve.FastOutSlowIn }, (): void => {
              this.topFadeVisible = nextVisible
            })
          } catch (_error) {
            this.topFadeVisible = nextVisible
          }
        }
      })

      this.TopFadeMask()
      this.TopBar()
      this.BottomFadeMask()
      this.Composer()

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showContract, this.ContractSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          detents: [SheetSize.LARGE],
          dragBar: false,
          showClose: false,
          keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
          backgroundColor: shouldUseWrappedMaterial() ? Color.Transparent : getAppUiState().themeBackground,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial(),
          preferType: SheetType.BOTTOM,
          onDisappear: (): void => {
            this.showContract = false
            this.editingRoutineId = ''
          }
        }, AdaptiveBindSheetSize.STANDARD))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showManage, this.ManageSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          detents: [SheetSize.LARGE],
          dragBar: false,
          showClose: false,
          keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
          backgroundColor: shouldUseWrappedMaterial() ? Color.Transparent : getAppUiState().themeBackground,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial(),
          preferType: SheetType.BOTTOM,
          onDisappear: (): void => {
            this.showManage = false
            this.sheetKeyboardHeightVp = 0
          }
        }, AdaptiveBindSheetSize.STANDARD))
      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showCardDetail, this.CardDetailSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          detents: [SheetSize.LARGE],
          dragBar: false,
          showClose: false,
          keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
          backgroundColor: shouldUseWrappedMaterial() ? Color.Transparent : getAppUiState().themeBackground,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial(),
          preferType: SheetType.BOTTOM,
          onDisappear: (): void => {
            this.showCardDetail = false
          }
        }, AdaptiveBindSheetSize.STANDARD))
    }
    .width('100%')
    .height('100%')
    .onSizeChange((_oldSize: SizeOptions, newSize: SizeOptions): void => {
      const w = Number(newSize.width)
      if (Number.isFinite(w) && w > 0 && Math.abs(w - this.viewportWidthVp) > 0.5) {
        this.viewportWidthVp = w
      }
      const h = Number(newSize.height)
      if (Number.isFinite(h) && h > 0 && Math.abs(h - this.viewportHeightVp) > 0.5) {
        this.viewportHeightVp = h
      }
    })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
