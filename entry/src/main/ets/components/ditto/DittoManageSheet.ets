// Ditto 管理面板：顶部原生 SegButton 切换「关照项 / 回执 / 记忆与预算」。
import { LengthMetrics, SegmentButtonV2Items } from '@kit.ArkUI'
import { DefaultModelConfig, ModelRole } from '../../models/ChatModels'
import { DittoAttachedFile, DittoCapability, DittoMemoryItem, DittoReceipt, DittoRoutine, DittoRoutineKind,
  DittoRunOutcome, DittoRunReason, isCountdownTrigger, isScheduledTrigger, isWatchTrigger } from '../../models/DittoModels'
import { getDefaultModelService } from '../../services/DefaultModelService'
import { describeDittoTrigger, formatDittoCountdownRemaining, formatDittoDeliveryLabel, getDittoService, getDittoState,
  DittoState } from '../../services/DittoService'
import { addDittoSignalListener, DITTO_SIGNAL_APP_FOREGROUND } from '../../services/DittoSignals'
import { WINDOW_BECAME_ACTIVE_EVENT } from '../../pages/index/IndexNavigationTabs'
import { getAppUiState } from '../../state/AppUiState'
import { isChineseAppLanguage, pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { HDS_SHEET_TITLE_BAR_HEIGHT, HdsSheetContainer } from '../HdsSheetContainer'
import { ImmersiveSegmentButton } from '../settings/ImmersiveSegmentButton'
import {
  createDittoSegmentItems,
  DITTO_BODY_FONT,
  DITTO_HEADING_FONT,
  DITTO_PINK,
  DITTO_SHEET_TITLE_FONT,
  ensureDittoFonts,
  DITTO_PINK_INK,
  DittoGlyph,
  formatDittoClock,
  formatDittoRelativeTime,
  formatDittoTokens,
  getDittoCapabilitySymbol,
  getDittoGlyphResource,
  getDittoGlyphTile,
  getDittoRoutineGlyph
} from './DittoTheme'

export enum DittoManageTab {
  ROUTINES = 0,
  RECEIPTS = 1,
  MEMORY = 2
}

const BUDGET_OPTIONS: number[] = [20000, 50000, 100000, 300000]
const TOP_SEGMENT_HEIGHT: number = 42

@ComponentV2
export struct DittoManageSheet {
  @Param initialTab: number = DittoManageTab.ROUTINES
  @Param bottomInsetVp: number = 0
  @Param keyboardHeightVp: number = 0
  @Event onClose: () => void = (): void => {}
  @Event onEditRoutine: (routine: DittoRoutine) => void = (_routine: DittoRoutine): void => {}
  @Event onReplayIntro: () => void = (): void => {}
  @Event onMessage: (text: string) => void = (_text: string): void => {}

  @Local private tab: number = DittoManageTab.ROUTINES
  @Local private memoryInput: string = ''
  @Local private memoryInputFocused: boolean = false
  @Local private expandedReceiptId: string = ''
  @Local private runningRoutineId: string = ''
  @Local private activeModelLabel: string = ''
  @Local private activeModelDedicated: boolean = false
  @Local private requestingNotificationPermission: boolean = false
  @Local private countdownNowMs: number = Date.now()
  private state: DittoState = getDittoState()
  private sheetScroller: Scroller = new Scroller()
  private countdownTicker: number = -1
  private keyboardScrollTimerId: number = -1
  private permissionRefreshTimerId: number = -1
  private permissionPollTimerId: number = -1
  private permissionPollTicks: number = 0
  private signalUnsubscribe: (() => void) | null = null
  private readonly handleWindowActiveForPermission = (): void => {
    this.scheduleNotificationPermissionRefresh()
  }
  private sheetScrollHeightVp: number = 0
  private memoryCardTopY: number = 0
  private memoryInputRowHeightVp: number = 40

  private readonly topTabItems: SegmentButtonV2Items = createDittoSegmentItems([
    pickLocalizedText('关照项', 'Routines'),
    pickLocalizedText('回执', 'Receipts'),
    pickLocalizedText('记忆与预算', 'Memory')
  ])
  private readonly budgetItems: SegmentButtonV2Items = createDittoSegmentItems([
    '20k',
    '50k',
    '100k',
    '300k'
  ])

  aboutToAppear(): void {
    ensureDittoFonts()
    this.tab = this.initialTab
    void this.loadActiveModelLabel()
    void getDittoService().refreshNotificationPermissionState()
    this.getUIContext().getHostContext()?.eventHub.on(WINDOW_BECAME_ACTIVE_EVENT, this.handleWindowActiveForPermission)
    this.signalUnsubscribe = addDittoSignalListener((signal: string): void => {
      if (signal === DITTO_SIGNAL_APP_FOREGROUND) {
        this.scheduleNotificationPermissionRefresh()
      }
    })
    this.countdownTicker = setInterval((): void => {
      const now = Date.now()
      const hasActive = this.state.routines.some((item: DittoRoutine) =>
        item.enabled && isCountdownTrigger(item.trigger) && item.countdownTargetAt > now)
      if (hasActive) {
        this.countdownNowMs = now
      }
    }, 1000)
  }

  aboutToDisappear(): void {
    this.getUIContext().getHostContext()?.eventHub.off(WINDOW_BECAME_ACTIVE_EVENT, this.handleWindowActiveForPermission)
    this.stopNotificationPermissionPolling()
    if (this.permissionRefreshTimerId !== -1) {
      clearTimeout(this.permissionRefreshTimerId)
      this.permissionRefreshTimerId = -1
    }
    if (this.signalUnsubscribe !== null) {
      this.signalUnsubscribe()
      this.signalUnsubscribe = null
    }
    if (this.countdownTicker !== -1) {
      clearInterval(this.countdownTicker)
      this.countdownTicker = -1
    }
    if (this.keyboardScrollTimerId !== -1) {
      clearTimeout(this.keyboardScrollTimerId)
      this.keyboardScrollTimerId = -1
    }
  }

  @Monitor('keyboardHeightVp')
  private onKeyboardHeightChanged(): void {
    if (this.keyboardHeightVp > 0 && this.memoryInputFocused && this.tab === DittoManageTab.MEMORY) {
      this.scheduleScrollMemoryInputIntoView(60)
    }
  }

  private scheduleScrollMemoryInputIntoView(delayMs: number): void {
    if (this.keyboardScrollTimerId !== -1) {
      clearTimeout(this.keyboardScrollTimerId)
    }
    this.keyboardScrollTimerId = setTimeout((): void => {
      this.keyboardScrollTimerId = -1
      this.scrollMemoryInputIntoView()
    }, delayMs)
  }

  private scrollMemoryInputIntoView(): void {
    if (!this.memoryInputFocused || this.tab !== DittoManageTab.MEMORY ||
      this.keyboardHeightVp <= 0 || this.sheetScrollHeightVp <= 0 || this.memoryCardTopY <= 0) {
      return
    }
    const visibleHeight = Math.max(120, this.sheetScrollHeightVp - this.keyboardHeightVp)
    const contentTopOffset = HDS_SHEET_TITLE_BAR_HEIGHT + 6 + TOP_SEGMENT_HEIGHT + 12
    const inputBottomY = contentTopOffset + this.memoryCardTopY + 14 + this.memoryInputRowHeightVp + 20
    const currentY = this.sheetScroller.currentOffset()?.yOffset ?? 0
    const targetY = Math.max(0, inputBottomY - visibleHeight)
    if (targetY > currentY + 2) {
      this.sheetScroller.scrollTo({
        xOffset: 0,
        yOffset: targetY,
        animation: { duration: 240, curve: Curve.FastOutSlowIn }
      })
    }
  }

  private formatModelConfig(config: DefaultModelConfig): string {
    const name = config.getDisplayName()
    if (name === '') {
      return ''
    }
    return config.providerName !== '' ? `${config.providerName} · ${name}` : name
  }

  private async loadActiveModelLabel(): Promise<void> {
    const defaults = getDefaultModelService()
    await defaults.initialize()
    const dittoModel = defaults.getModel(ModelRole.DITTO)
    if (dittoModel.isConfigured()) {
      this.activeModelDedicated = true
      this.activeModelLabel = this.formatModelConfig(dittoModel)
      return
    }
    this.activeModelDedicated = false
    const chatModel = defaults.getModel(ModelRole.CHAT)
    if (chatModel.isConfigured()) {
      this.activeModelLabel = this.formatModelConfig(chatModel)
      return
    }
    const titleModel = defaults.getModel(ModelRole.TITLE)
    if (titleModel.isConfigured()) {
      this.activeModelLabel = this.formatModelConfig(titleModel)
      return
    }
    this.activeModelLabel = ''
  }

  private scheduleNotificationPermissionRefresh(): void {
    void getDittoService().refreshNotificationPermissionState().then((granted: boolean): void => {
      if (granted) {
        this.stopNotificationPermissionPolling()
      }
    })
    if (this.permissionRefreshTimerId !== -1) {
      clearTimeout(this.permissionRefreshTimerId)
    }
    this.permissionRefreshTimerId = setTimeout((): void => {
      this.permissionRefreshTimerId = -1
      void getDittoService().refreshNotificationPermissionState().then((granted: boolean): void => {
        if (granted) {
          this.stopNotificationPermissionPolling()
        }
      })
    }, 280)
  }

  private startNotificationPermissionPolling(): void {
    this.stopNotificationPermissionPolling()
    this.permissionPollTicks = 0
    this.permissionPollTimerId = setInterval((): void => {
      this.permissionPollTicks += 1
      void getDittoService().refreshNotificationPermissionState().then((granted: boolean): void => {
        if (granted || this.permissionPollTicks >= 50) {
          this.stopNotificationPermissionPolling()
        }
      })
    }, 600)
  }

  private stopNotificationPermissionPolling(): void {
    if (this.permissionPollTimerId !== -1) {
      clearInterval(this.permissionPollTimerId)
      this.permissionPollTimerId = -1
    }
    this.permissionPollTicks = 0
  }

  private async handleRequestNotificationPermission(): Promise<void> {
    if (this.state.notificationPermissionGranted || this.requestingNotificationPermission) {
      return
    }
    this.requestingNotificationPermission = true
    try {
      const granted = await getDittoService().ensureNotificationPermission()
      if (granted) {
        this.stopNotificationPermissionPolling()
        this.onMessage(this.zh ? '通知权限已开启' : 'Notification permission enabled')
        return
      }
      // 系统通知设置是模态半窗（UIExtension），开启期间同步轻轮询并在返回焦点时刷新状态。
      this.startNotificationPermissionPolling()
      const opened = await getDittoService().openSystemNotificationSettings()
      if (!opened) {
        this.stopNotificationPermissionPolling()
        this.onMessage(this.zh ? '请在系统设置中开启通知权限' : 'Please enable notifications in system settings')
      } else {
        this.scheduleNotificationPermissionRefresh()
      }
    } finally {
      this.requestingNotificationPermission = false
    }
  }

  private get zh(): boolean {
    return isChineseAppLanguage()
  }

  private get dark(): boolean {
    return getAppUiState().isDarkMode
  }

  private get tileNeutral(): string {
    return this.dark ? '#14FFFFFF' : '#0D1E1433'
  }

  private get fieldBg(): string {
    return this.dark ? '#14FFFFFF' : '#0A1E1433'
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

  private get selectedBudgetIndex(): number {
    const idx = BUDGET_OPTIONS.indexOf(this.state.settings.dailyTokenBudget)
    return idx >= 0 ? idx : 2
  }

  private getPreparedDeliveryLabel(routineId: string): string {
    const card = getDittoService().getPreparedCardForRoutine(routineId)
    if (card === null) {
      return ''
    }
    return this.zh ?
      `已备稿（${formatDittoClock(card.createdAt)} 更新）· ${formatDittoDeliveryLabel(card.deliverAt, true)} 推送` :
      `Draft (${formatDittoClock(card.createdAt)}) · delivers ${formatDittoDeliveryLabel(card.deliverAt, false)}`
  }

  private switchTab(tab: number): void {
    if (this.tab === tab) {
      return
    }
    this.sheetScroller.scrollEdge(Edge.Top)
    this.tab = tab
    if (tab === DittoManageTab.MEMORY) {
      void getDittoService().refreshNotificationPermissionState()
    }
  }

  private getShortCapabilityLabel(capability: string): string {
    switch (capability) {
      case DittoCapability.WEB:
        return this.zh ? '联网检索' : 'Web'
      case DittoCapability.EMAIL:
        return this.zh ? '最新邮件' : 'Email'
      case DittoCapability.CALENDAR:
        return this.zh ? '系统日程' : 'Calendar'
      case DittoCapability.KNOWLEDGE:
        return this.zh ? '知识库' : 'Docs'
      case DittoCapability.CONVERSATIONS:
        return this.zh ? '最近对话' : 'Chats'
      default:
        return capability
    }
  }

  private getSectionTrailing(trailingKind: string): string {
    const _tick = this.state.changeTick
    if (_tick < 0) {
      return ''
    }
    if (trailingKind === 'budget') {
      return `${formatDittoTokens(getDittoService().getTodayTokenUsage())} / ${formatDittoTokens(this.state.settings.dailyTokenBudget)}`
    }
    if (trailingKind === 'memories') {
      return this.zh ? `${this.state.memories.length} 条` : `${this.state.memories.length}`
    }
    return ''
  }

  @Builder
  private SectionHeader(glyph: string, title: string, trailingKind: string = '', topGap: number = 18) {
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
          .fontFeature('"tnum" on')
          .fontColor($r('app.color.text_tertiary'))
      }
    }
    .width('100%')
    .padding({ left: 2, right: 2 })
    .margin({ top: topGap, bottom: 8 })
  }

  // ---------------- 关照项 ----------------

  @Builder
  private RoutineCard(routine: DittoRoutine) {
    Column({ space: 0 }) {
      // 头部：图标 + 标题/唤醒时间 + 启用开关
      Row({ space: 12 }) {
        Stack() {
          Image(getDittoGlyphResource(getDittoRoutineGlyph(routine.kind, routine.trigger)))
            .width(19)
            .height(19)
        }
        .width(38)
        .height(38)
        .borderRadius(11)
        .backgroundColor(getDittoGlyphTile(getDittoRoutineGlyph(routine.kind, routine.trigger), this.dark))

        Column({ space: 3 }) {
          Text(routine.title)
            .fontFamily(DITTO_HEADING_FONT)
            .fontSize(15.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(describeDittoTrigger(routine.trigger, routine.hour, routine.minute, routine.weekday, this.zh,
            routine.dayOfMonth, routine.onceDate, routine.watchIntervalMinutes,
            routine.countdownMinutes, routine.countdownTargetAt) +
            (routine.quietFactor > 1 ? (this.zh ? ` · 已放慢 ×${routine.quietFactor}` : ` · slowed ×${routine.quietFactor}`) : ''))
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: routine.enabled })
          .selectedColor(DITTO_PINK)
          .systemMaterial(createAppImmersiveMaterial())
          .switchPointColor(Color.White)
          .onChange((isOn: boolean): void => {
            if (isOn === routine.enabled) {
              return
            }
            void getDittoService().setRoutineEnabled(routine.id, isOn)
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 提前备稿状态
      if (this.getPreparedDeliveryLabel(routine.id) !== '') {
        Row({ space: 6 }) {
          Circle()
            .width(6)
            .height(6)
            .fill('#2BB673')
          Text(this.getPreparedDeliveryLabel(routine.id))
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(11.5)
            .fontColor('#2BB673')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .margin({ top: 10 })
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .borderRadius(8)
        .backgroundColor(this.dark ? '#1C2BB673' : '#142BB673')
      }

      // 持续跟进快照
      if (isWatchTrigger(routine.trigger) && routine.enabled && routine.watchSnapshot !== '') {
        Row({ space: 6 }) {
          Circle()
            .width(6)
            .height(6)
            .fill('#2BB673')
          Text(this.zh ? `最新：${routine.watchSnapshot}` : `Latest: ${routine.watchSnapshot}`)
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(11.5)
            .fontColor('#2BB673')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .margin({ top: 10 })
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .borderRadius(8)
        .backgroundColor(this.dark ? '#1C2BB673' : '#142BB673')
      }

      // 倒计时实时剩余时间
      if (isCountdownTrigger(routine.trigger) && routine.enabled && routine.countdownTargetAt > this.countdownNowMs) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.clock'))
            .fontSize(13)
            .fontColor([DITTO_PINK])
          Text(this.zh ?
            `剩余 ${formatDittoCountdownRemaining(routine.countdownTargetAt, true, this.countdownNowMs)}` :
            `${formatDittoCountdownRemaining(routine.countdownTargetAt, false, this.countdownNowMs)} left`)
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontFeature('"tnum" on')
            .fontColor(DITTO_PINK)
        }
        .margin({ top: 10 })
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .borderRadius(8)
        .backgroundColor(withColorAlpha(DITTO_PINK, this.dark ? '24' : '14'))
      }

      // 系统代理提醒异常时才展示重试提示
      if ((isScheduledTrigger(routine.trigger) || isCountdownTrigger(routine.trigger)) &&
        routine.enabled && routine.remind && routine.reminderId < 0) {
        Row({ space: 6 }) {
          Circle()
            .width(6)
            .height(6)
            .fill('#F2A93B')
          Text(this.zh ? '系统代理提醒未生效，点此重试' : 'System reminder inactive — tap to retry')
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(11.5)
            .fontColor('#F2A93B')
        }
        .margin({ top: 10 })
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .borderRadius(8)
        .backgroundColor(this.dark ? '#1EF2A93B' : '#16F2A93B')
        .onClick((): void => {
          void getDittoService().setRoutineEnabled(routine.id, true).then((): void => {
            if (this.state.lastReminderError !== '') {
              this.onMessage(this.state.lastReminderError)
            }
          })
        })
      }

      // 指令/说明摘要
      if (routine.instruction.trim() !== '') {
        Text(routine.instruction)
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(13)
          .lineHeight(19)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 10 })
          .onClick((): void => this.onEditRoutine(routine))
      }

      // 能力 / 属性标签
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
        if (routine.kind === DittoRoutineKind.SIMPLE_REMINDER) {
          Text(isCountdownTrigger(routine.trigger) ?
            (this.zh ? '倒计时' : 'Timer') :
            (this.zh ? '简单提醒' : 'Reminder'))
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(11.5)
            .fontColor(DITTO_PINK)
            .padding({ left: 9, right: 9, top: 4, bottom: 4 })
            .borderRadius(8)
            .backgroundColor(withColorAlpha(DITTO_PINK, this.dark ? '22' : '14'))
          Text(routine.ringAlert ? (this.zh ? '响铃提醒' : 'Ring alarm') : (this.zh ? '普通通知' : 'Notification'))
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(11.5)
            .fontColor($r('app.color.text_secondary'))
            .padding({ left: 9, right: 9, top: 4, bottom: 4 })
            .borderRadius(8)
            .backgroundColor(this.tileNeutral)
          if (routine.hideContentOnLockScreen) {
            Text(this.zh ? '锁屏隐藏' : 'Lock screen private')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(11.5)
              .fontColor($r('app.color.text_secondary'))
              .padding({ left: 9, right: 9, top: 4, bottom: 4 })
              .borderRadius(8)
              .backgroundColor(this.tileNeutral)
          }
        } else {
          ForEach(routine.capabilities, (capability: string) => {
            Row({ space: 4 }) {
              SymbolGlyph(getDittoCapabilitySymbol(capability))
                .fontSize(12)
                .fontColor([$r('app.color.text_secondary')])
              Text(this.getShortCapabilityLabel(capability))
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(11.5)
                .fontColor($r('app.color.text_secondary'))
                .maxLines(1)
            }
            .padding({ left: 9, right: 9, top: 4, bottom: 4 })
            .borderRadius(8)
            .backgroundColor(this.tileNeutral)
          }, (capability: string) => capability)
          ForEach(routine.attachedFiles, (file: DittoAttachedFile) => {
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.paperclip'))
                .fontSize(11.5)
                .fontColor([DITTO_PINK])
              Text(file.name)
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(11.5)
                .fontColor($r('app.color.text_secondary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: 140 })
            }
            .padding({ left: 9, right: 9, top: 4, bottom: 4 })
            .borderRadius(8)
            .backgroundColor(withColorAlpha(DITTO_PINK, this.dark ? '1C' : '12'))
          }, (file: DittoAttachedFile) => file.id)
        }
      }
      .width('100%')
      .margin({ top: 10 })

      Divider()
        .color(this.dividerColor)
        .margin({ top: 12, bottom: 10 })

      // 底栏操作：立即运行(或重新开始) / 编辑 / 删除
      Row({ space: 8 }) {
        Row({ space: 5 }) {
          if (this.runningRoutineId === routine.id) {
            LoadingProgress()
              .width(15)
              .height(15)
              .color(DITTO_PINK)
          } else {
            SymbolGlyph(isCountdownTrigger(routine.trigger) ? $r('sys.symbol.arrow_clockwise') : $r('sys.symbol.play_fill'))
              .fontSize(13)
              .fontColor([DITTO_PINK])
          }
          Text(this.runningRoutineId === routine.id ?
            (this.zh ? '运行中…' : 'Running…') :
            (isCountdownTrigger(routine.trigger) ?
              (this.zh ? '重新开始' : 'Restart') :
              (this.zh ? '立即运行' : 'Run now')))
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(DITTO_PINK)
        }
        .justifyContent(FlexAlign.Center)
        .layoutWeight(1)
        .height(34)
        .borderRadius(10)
        .backgroundColor(withColorAlpha(DITTO_PINK, this.dark ? '22' : '16'))
        .onClick((): void => {
          if (isCountdownTrigger(routine.trigger)) {
            void getDittoService().restartCountdown(routine.id).then((restarted: DittoRoutine | null): void => {
              if (restarted !== null) {
                this.countdownNowMs = Date.now()
                this.onMessage(this.zh ?
                  `已重新开始 ${restarted.countdownMinutes} 分钟倒计时` :
                  `Restarted ${restarted.countdownMinutes}-min timer`)
              }
            })
            return
          }
          if (this.runningRoutineId !== '') {
            return
          }
          this.runningRoutineId = routine.id
          getDittoService().runRoutineNow(routine.id).then((outcome: string): void => {
            this.runningRoutineId = ''
            this.onMessage(this.describeOutcome(outcome))
          })
        })

        Row({ space: 5 }) {
          SymbolGlyph($r('sys.symbol.square_and_pencil'))
            .fontSize(13)
            .fontColor([$r('app.color.text_primary')])
          Text(this.zh ? '编辑' : 'Edit')
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(12.5)
            .fontColor($r('app.color.text_primary'))
        }
        .justifyContent(FlexAlign.Center)
        .layoutWeight(1)
        .height(34)
        .borderRadius(10)
        .backgroundColor(this.tileNeutral)
        .onClick((): void => this.onEditRoutine(routine))

        Stack() {
          SymbolGlyph($r('sys.symbol.trash'))
            .fontSize(15)
            .fontColor([$r('app.color.status_error')])
        }
        .width(38)
        .height(34)
        .borderRadius(10)
        .backgroundColor(this.dark ? '#1CE5484D' : '#12E5484D')
        .onClick((): void => {
          void getDittoService().deleteRoutine(routine.id)
        })
      }
      .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .width('100%')
    .borderRadius(20)
    .backgroundColor(this.cardBg)
    .border({ width: 0.5, color: this.cardBorder })
    .margin({ bottom: 12 })
  }

  private describeOutcome(outcome: string): string {
    switch (outcome) {
      case DittoRunOutcome.CARD:
        return this.zh ? '已放到你的桌面' : 'Added to your Desk'
      case DittoRunOutcome.BUDGET:
        return this.zh ? '今日预算已用完' : 'Daily budget reached'
      case DittoRunOutcome.FAILED:
        return this.zh ? '运行失败，详情见回执' : 'Run failed — see receipts'
      default:
        return this.state.lastRunMessage !== '' ? this.state.lastRunMessage :
          (this.zh ? '本次未生成新卡片' : 'No card generated')
    }
  }

  @Builder
  private RoutinesPane() {
    Column() {
      if (this.state.routines.length === 0) {
        this.EmptyHint(DittoGlyph.ROUTINE, this.zh ? '暂无关照项' : 'No routines yet')
      }
      ForEach(this.state.routines, (routine: DittoRoutine) => {
        this.RoutineCard(routine)
      }, (routine: DittoRoutine) => `${routine.id}_${routine.kind}_${routine.title}_${routine.trigger}_${routine.hour}_${routine.minute}_${routine.weekday}_${routine.dayOfMonth}_${routine.onceDate}_${routine.countdownMinutes}_${routine.countdownTargetAt}_${routine.watchIntervalMinutes}_${routine.ringAlert}_${routine.hideContentOnLockScreen}_${routine.enabled}_${routine.quietFactor}_${routine.lastRunAt}_${routine.reminderId}_${routine.preparedForAt}_${routine.capabilities.join(',')}_${routine.attachedFiles.length}`)
    }
    .width('100%')
  }

  // ---------------- 回执 ----------------

  private getOutcomeColor(outcome: string): string {
    switch (outcome) {
      case DittoRunOutcome.CARD:
        return '#2BB673'
      case DittoRunOutcome.BUDGET:
        return '#F2A93B'
      case DittoRunOutcome.FAILED:
        return '#E5484D'
      default:
        return '#9A93AD'
    }
  }

  private getOutcomeLabel(outcome: string): string {
    switch (outcome) {
      case DittoRunOutcome.CARD:
        return this.zh ? '生成卡片' : 'Card'
      case DittoRunOutcome.BUDGET:
        return this.zh ? '预算熔断' : 'Budget'
      case DittoRunOutcome.FAILED:
        return this.zh ? '失败' : 'Failed'
      default:
        return this.zh ? '跳过' : 'Skipped'
    }
  }

  private getReasonLabel(reason: string): string {
    switch (reason) {
      case DittoRunReason.OPEN:
        return this.zh ? '打开应用时' : 'On open'
      case DittoRunReason.KNOWLEDGE:
        return this.zh ? '导入文件后' : 'After a file'
      case DittoRunReason.REMINDER:
        return this.zh ? '到点提醒' : 'Reminder'
      case DittoRunReason.WATCH:
        return this.zh ? '持续跟进' : 'Watch'
      case DittoRunReason.SINGLE:
        return this.zh ? '手动运行' : 'Run now'
      case DittoRunReason.PRE_PREPARE:
        return this.zh ? '提前备稿' : 'Pre-prepared'
      default:
        return this.zh ? '立即整理' : 'Catch up'
    }
  }

  @Builder
  private ReceiptCard(receipt: DittoReceipt) {
    Column({ space: 0 }) {
      Row({ space: 8 }) {
        Circle()
          .width(8)
          .height(8)
          .fill(this.getOutcomeColor(receipt.outcome))
        Text(receipt.routineTitle)
          .fontFamily(DITTO_HEADING_FONT)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(this.getOutcomeLabel(receipt.outcome))
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.getOutcomeColor(receipt.outcome))
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(8)
          .backgroundColor(withColorAlpha(this.getOutcomeColor(receipt.outcome), this.dark ? '24' : '16'))
        SymbolGlyph(this.expandedReceiptId === receipt.id ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
          .fontSize(14)
          .fontColor([$r('app.color.text_tertiary')])
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        Text(`${formatDittoRelativeTime(receipt.startedAt, this.zh)} · ${formatDittoClock(receipt.startedAt)} · ${this.getReasonLabel(receipt.reason)}`)
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(`${formatDittoTokens(receipt.totalTokens)} tokens`)
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .fontFeature('"tnum" on')
          .margin({ left: 8 })
      }
      .width('100%')
      .margin({ top: 6 })

      if (this.expandedReceiptId === receipt.id) {
        Divider()
          .color(this.dividerColor)
          .margin({ top: 10, bottom: 10 })

        Column({ space: 7 }) {
          if (receipt.modelLabel !== '') {
            this.ReceiptLine($r('sys.symbol.bolt'), (this.zh ? '模型：' : 'Model: ') + receipt.modelLabel)
          }
          if (receipt.accessed.length === 0) {
            this.ReceiptLine($r('sys.symbol.eye'), this.zh ? '未访问任何数据' : 'Accessed nothing')
          }
          ForEach(receipt.accessed, (line: string) => {
            this.ReceiptLine($r('sys.symbol.eye'), line)
          }, (line: string, index: number) => `${index}_${line}`)
          if (receipt.note !== '') {
            this.ReceiptLine($r('sys.symbol.info_circle'), receipt.note)
          }
          this.ReceiptLine($r('sys.symbol.histogram'),
            `prompt ${receipt.promptTokens} · completion ${receipt.completionTokens} · total ${receipt.totalTokens}`)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
    }
    .padding(14)
    .width('100%')
    .borderRadius(20)
    .backgroundColor(this.cardBg)
    .border({ width: 0.5, color: this.cardBorder })
    .margin({ bottom: 10 })
    .onClick((): void => {
      this.expandedReceiptId = this.expandedReceiptId === receipt.id ? '' : receipt.id
    })
  }

  @Builder
  private ReceiptLine(symbol: Resource, text: string) {
    Row({ space: 8 }) {
      SymbolGlyph(symbol)
        .fontSize(13)
        .fontColor([$r('app.color.text_secondary')])
        .margin({ top: 2 })
      Text(text)
        .fontFamily(DITTO_BODY_FONT)
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.text_secondary'))
        .layoutWeight(1)
    }
    .alignItems(VerticalAlign.Top)
    .width('100%')
  }

  @Builder
  private ReceiptsPane() {
    Column() {
      if (this.state.receipts.length === 0) {
        this.EmptyHint(DittoGlyph.RECORD, this.zh ? '暂无运行记录' : 'No runs yet')
      } else {
        Row() {
          Text(this.zh ? `共 ${this.state.receipts.length} 条记录` : `${this.state.receipts.length} records`)
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(12.5)
            .fontColor($r('app.color.text_secondary'))
          Blank()
          Text(this.zh ? '清空' : 'Clear')
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.status_error'))
            .padding({ left: 10, top: 4, bottom: 4 })
            .onClick((): void => {
              void getDittoService().clearReceipts()
            })
        }
        .width('100%')
        .padding({ left: 4, right: 4, bottom: 10 })

        ForEach(this.state.receipts, (receipt: DittoReceipt) => {
          this.ReceiptCard(receipt)
        }, (receipt: DittoReceipt) => receipt.id)
      }
    }
    .width('100%')
  }

  // ---------------- 记忆与预算 ----------------

  @Builder
  private MemoryPane() {
    Column() {
      // 1. 每日 Token 预算
      this.SectionHeader(DittoGlyph.BUDGET, this.zh ? '每日 Token 预算' : 'Daily token budget', 'budget', 4)
      Column({ space: 12 }) {
        Row() {
          Text(`${formatDittoTokens(getDittoService().getTodayTokenUsage())}`)
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .fontFeature('"tnum" on')
          Text(` / ${formatDittoTokens(this.state.settings.dailyTokenBudget)} ${this.zh ? '今日已用' : 'used today'}`)
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
        }
        .alignItems(VerticalAlign.Bottom)

        Progress({
          value: Math.min(getDittoService().getTodayTokenUsage(), this.state.settings.dailyTokenBudget),
          total: this.state.settings.dailyTokenBudget,
          type: ProgressType.Capsule
        })
          .width('100%')
          .height(8)
          .color(new LinearGradient([{ color: '#7C5CFF', offset: 0 }, { color: '#FF4F9A', offset: 0.6 },
            { color: '#FFB23E', offset: 1 }]))
          .backgroundColor(this.tileNeutral)

        ImmersiveSegmentButton({
          items: this.budgetItems,
          selectedIndex: this.selectedBudgetIndex,
          allowMaterial: false,
          accentIndicator: true,
          accentColor: DITTO_PINK,
          trackBackgroundColor: this.tileNeutral,
          selectedFontWeight: FontWeight.Medium,
          segmentHeight: 36,
          onSelectIndex: (index: number): void => {
            if (index >= 0 && index < BUDGET_OPTIONS.length) {
              void getDittoService().updateSettings(BUDGET_OPTIONS[index], this.state.settings.modelChoice,
                this.state.settings.remindersEnabled)
            }
          }
        })
      }
      .padding(14)
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .borderRadius(20)
      .backgroundColor(this.cardBg)
      .border({ width: 0.5, color: this.cardBorder })

      // 2. 运行与通知
      this.SectionHeader(DittoGlyph.SETTINGS, this.zh ? '运行与通知' : 'Model & notifications')
      Column({ space: 0 }) {
        Column({ space: 4 }) {
          Row({ space: 8 }) {
            Text(this.zh ? '当前运行模型' : 'Active model')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)
            if (this.activeModelLabel !== '' && !this.activeModelDedicated) {
              Text(this.zh ? '自动回退' : 'Fallback')
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(11)
                .fontColor($r('app.color.text_secondary'))
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(8)
                .backgroundColor(this.tileNeutral)
            }
          }
          .width('100%')

          Text(this.activeModelLabel !== '' ? this.activeModelLabel : (this.zh ? '未配置可用模型' : 'No model configured'))
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(13)
            .fontColor(this.activeModelLabel !== '' ? DITTO_PINK : '#F2A93B')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          Text(this.zh ? '可在「设置 → 默认模型 → Ditto 模型」中指定' :
            'Configure in Settings → Default Models → Ditto Model')
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(11.5)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ top: 1 })
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ top: 14, bottom: 14 })

        Divider().color(this.dividerColor)

        Row({ space: 12 }) {
          Column({ space: 3 }) {
            Text(this.zh ? '通知权限' : 'Notification permission')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Text(this.state.notificationPermissionGranted
              ? (this.zh ? '已开启' : 'Enabled')
              : (this.zh ? '已关闭，点击申请权限' : 'Off — tap to request permission'))
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(11.5)
              .fontColor(this.state.notificationPermissionGranted ? '#2BB673' : '#F2A93B')
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          if (this.state.notificationPermissionGranted) {
            Row({ space: 5 }) {
              Circle()
                .width(6)
                .height(6)
                .fill('#2BB673')
              Text(this.zh ? '已开启' : 'Enabled')
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor('#2BB673')
            }
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .borderRadius(12)
            .backgroundColor(this.dark ? '#222BB673' : '#162BB673')
          } else {
            Row({ space: 4 }) {
              Text(this.requestingNotificationPermission
                ? (this.zh ? '申请中…' : 'Requesting…')
                : (this.zh ? '申请权限' : 'Enable'))
                .fontFamily(DITTO_BODY_FONT)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(DITTO_PINK)
              if (!this.requestingNotificationPermission) {
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(11)
                  .fontColor([DITTO_PINK])
              }
            }
            .padding({ left: 11, right: 9, top: 5, bottom: 5 })
            .borderRadius(12)
            .backgroundColor(withColorAlpha(DITTO_PINK, this.dark ? '26' : '16'))
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ top: 14, bottom: 14 })
        .onClick((): void => {
          if (!this.state.notificationPermissionGranted) {
            void this.handleRequestNotificationPermission()
          }
        })

        Divider().color(this.dividerColor)

        Row({ space: 12 }) {
          Column({ space: 3 }) {
            Text(this.zh ? '系统提醒与消息通知' : 'System reminders & notifications')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Toggle({ type: ToggleType.Switch, isOn: this.state.settings.remindersEnabled })
            .selectedColor(DITTO_PINK)
            .systemMaterial(createAppImmersiveMaterial())
            .switchPointColor(Color.White)
            .onChange((isOn: boolean): void => {
              if (isOn === this.state.settings.remindersEnabled) {
                return
              }
              if (isOn) {
                void getDittoService().ensureNotificationPermission().then((): void => {
                  void getDittoService().updateSettings(this.state.settings.dailyTokenBudget,
                    this.state.settings.modelChoice, true)
                })
              } else {
                void getDittoService().updateSettings(this.state.settings.dailyTokenBudget,
                  this.state.settings.modelChoice, false)
              }
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ top: 14, bottom: 14 })

        Divider().color(this.dividerColor)

        Row({ space: 12 }) {
          Column({ space: 3 }) {
            Text(this.zh ? '夜间免打扰 (23:00–07:30)' : 'Quiet hours (23:00–07:30)')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Text(this.zh ? '持续跟进夜间仅落卡，不弹通知' : 'Watch updates land silently overnight')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(11.5)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Toggle({ type: ToggleType.Switch, isOn: this.state.settings.quietHoursEnabled })
            .selectedColor(DITTO_PINK)
            .systemMaterial(createAppImmersiveMaterial())
            .switchPointColor(Color.White)
            .onChange((isOn: boolean): void => {
              if (isOn === this.state.settings.quietHoursEnabled) {
                return
              }
              void getDittoService().updateSettings(this.state.settings.dailyTokenBudget,
                this.state.settings.modelChoice, this.state.settings.remindersEnabled, isOn)
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ top: 14, bottom: 14 })
      }
      .padding({ left: 16, right: 16 })
      .width('100%')
      .borderRadius(20)
      .backgroundColor(this.cardBg)
      .border({ width: 0.5, color: this.cardBorder })

      // 3. 本地记忆
      this.SectionHeader(DittoGlyph.MEMORY, this.zh ? '本地记忆' : 'Local memory', 'memories')
      Column({ space: 0 }) {
        Row({ space: 8 }) {
          TextArea({ text: this.memoryInput, placeholder: this.zh ? '添加一条希望 Ditto 记住的背景…' :
            'Add a preference or context…' })
            .fontFamily(DITTO_BODY_FONT)
            .placeholderFont({ size: 14, family: DITTO_BODY_FONT })
            .layoutWeight(1)
            .constraintSize({ minHeight: 40, maxHeight: 120 })
            .fontSize(14)
            .lineHeight(20)
            .fontColor($r('app.color.text_primary'))
            .placeholderColor($r('app.color.text_tertiary'))
            .caretColor(DITTO_PINK)
            .borderRadius(12)
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
            .backgroundColor(this.fieldBg)
            .enterKeyType(EnterKeyType.NEW_LINE)
            .onChange((value: string): void => {
              this.memoryInput = value
            })
            .onFocus((): void => {
              this.memoryInputFocused = true
              if (this.keyboardHeightVp > 0) {
                this.scheduleScrollMemoryInputIntoView(60)
              }
            })
            .onBlur((): void => {
              this.memoryInputFocused = false
            })

          Stack() {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(17)
              .fontColor([this.memoryInput.trim() !== '' ? DITTO_PINK_INK : $r('app.color.text_secondary')])
          }
          .width(40)
          .height(40)
          .borderRadius(12)
          .backgroundColor(this.memoryInput.trim() !== '' ? DITTO_PINK : this.tileNeutral)
          .onClick((): void => this.submitMemory())
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)
        .onSizeChange((_oldSize: SizeOptions, newSize: SizeOptions): void => {
          const h = Number(newSize.height)
          if (Number.isFinite(h) && h > 0 && Math.abs(h - this.memoryInputRowHeightVp) > 0.5) {
            this.memoryInputRowHeightVp = h
            if (this.memoryInputFocused && this.keyboardHeightVp > 0) {
              this.scheduleScrollMemoryInputIntoView(40)
            }
          }
        })

        if (this.state.memories.length > 0) {
          Column({ space: 0 }) {
            ForEach(this.state.memories, (memory: DittoMemoryItem, index: number) => {
              Divider()
                .color(this.dividerColor)
                .margin({ top: index === 0 ? 12 : 0 })
              Row({ space: 10 }) {
                Text(memory.text)
                  .fontFamily(DITTO_BODY_FONT)
                  .fontSize(14)
                  .lineHeight(20)
                  .fontColor($r('app.color.text_primary'))
                  .layoutWeight(1)
                Stack() {
                  SymbolGlyph($r('sys.symbol.xmark'))
                    .fontSize(13)
                    .fontColor([$r('app.color.text_secondary')])
                }
                .width(28)
                .height(28)
                .borderRadius(14)
                .backgroundColor(this.tileNeutral)
                .onClick((): void => {
                  void getDittoService().deleteMemory(memory.id)
                })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .padding({ top: 11, bottom: 11 })
            }, (memory: DittoMemoryItem) => memory.id)
          }
          .width('100%')
        }
      }
      .padding(14)
      .width('100%')
      .borderRadius(20)
      .backgroundColor(this.cardBg)
      .border({ width: 0.5, color: this.cardBorder })
      .onAreaChange((_oldArea: Area, newArea: Area): void => {
        const y = Number(newArea.position.y)
        if (Number.isFinite(y) && y > 0 && Math.abs(y - this.memoryCardTopY) > 0.5) {
          this.memoryCardTopY = y
          if (this.memoryInputFocused && this.keyboardHeightVp > 0) {
            this.scheduleScrollMemoryInputIntoView(40)
          }
        }
      })

      // 底部：重播介绍
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.play_fill'))
          .fontSize(13)
          .fontColor([DITTO_PINK])
        Text(this.zh ? '重新观看 Ditto 介绍' : 'Watch the Ditto intro again')
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(DITTO_PINK)
      }
      .justifyContent(FlexAlign.Center)
      .width('100%')
      .height(42)
      .margin({ top: 16 })
      .borderRadius(14)
      .backgroundColor(withColorAlpha(DITTO_PINK, this.dark ? '1E' : '12'))
      .onClick((): void => this.onReplayIntro())
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  private submitMemory(): void {
    const text = this.memoryInput.trim()
    if (text === '') {
      return
    }
    this.memoryInput = ''
    void getDittoService().addMemory(text)
  }

  @Builder
  private EmptyHint(glyph: string, text: string) {
    Column({ space: 10 }) {
      Stack() {
        Image(getDittoGlyphResource(glyph))
          .width(24)
          .height(24)
      }
      .width(48)
      .height(48)
      .borderRadius(16)
      .backgroundColor(getDittoGlyphTile(glyph, this.dark))
      Text(text)
        .fontFamily(DITTO_BODY_FONT)
        .fontSize(13)
        .lineHeight(19)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 32, bottom: 32 })
    .borderRadius(20)
    .backgroundColor(this.cardBg)
    .border({ width: 0.5, color: this.cardBorder })
  }

  build() {
    HdsSheetContainer({
      title: this.zh ? '管理 Ditto' : 'Manage Ditto',
      titleFont: DITTO_SHEET_TITLE_FONT,
      titleColor: getAppUiState().themeTextPrimary,
      showBackButton: true,
      fillHeight: true,
      overlayTitleBar: true,
      onBack: (): void => this.onClose()
    }) {
      Stack({ alignContent: Alignment.Top }) {
        Scroll(this.sheetScroller) {
          Column() {
            Blank()
              .width('100%')
              .height(HDS_SHEET_TITLE_BAR_HEIGHT + 6 + TOP_SEGMENT_HEIGHT + 12)

            if (this.tab === DittoManageTab.ROUTINES) {
              this.RoutinesPane()
            } else if (this.tab === DittoManageTab.RECEIPTS) {
              this.ReceiptsPane()
            } else {
              this.MemoryPane()
            }
          }
          .width('100%')
          .padding({
            left: 16,
            right: 16,
            bottom: this.keyboardHeightVp > 0 ? this.keyboardHeightVp + 24 : Math.max(28, this.bottomInsetVp + 18)
          })
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .align(Alignment.Top)
        .onSizeChange((_oldSize: SizeOptions, newSize: SizeOptions): void => {
          const h = Number(newSize.height)
          if (Number.isFinite(h) && h > 0 && Math.abs(h - this.sheetScrollHeightVp) > 0.5) {
            this.sheetScrollHeightVp = h
          }
        })

        // 顶部悬浮沉浸光感 SegButton：关照项 / 回执 / 记忆与预算
        Column() {
          ImmersiveSegmentButton({
            items: this.topTabItems,
            selectedIndex: this.tab,
            allowMaterial: true,
            accentIndicator: true,
            accentColor: DITTO_PINK,
            selectedFontWeight: FontWeight.Bold,
            segmentHeight: TOP_SEGMENT_HEIGHT,
            onSelectIndex: (index: number): void => this.switchTab(index)
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: HDS_SHEET_TITLE_BAR_HEIGHT + 6 })
        .clip(false)
        .hitTestBehavior(HitTestMode.Transparent)
      }
      .width('100%')
      .height('100%')
    }
  }
}
