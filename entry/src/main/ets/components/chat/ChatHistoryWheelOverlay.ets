import { curves } from '@kit.ArkUI'
import { vibrator } from '@kit.SensorServiceKit'
import { MessageRole } from '../../models/ChatModels'
import { VisualEffectsMode } from '../../models/ThemeColors'
import { getAppUiState } from '../../state/AppUiState'
import { ImmersiveMaterialAnchor } from '../ImmersiveMaterialBackdrop'
import {
  CHAT_SIDE_SCROLL_PILL_HEIGHT_VP,
  CHAT_SIDE_SCROLL_PILL_WIDTH_VP,
  ChatSideScrollPill
} from './ChatSideScrollPill'

export class ChatHistoryWheelItem {
  index: number = 0
  role: MessageRole = MessageRole.USER
  roleLabel: string = ''
  headerTitle: string = ''
  previewText: string = ''

  constructor(
    index: number,
    role: MessageRole,
    roleLabel: string,
    headerTitle: string,
    previewText: string
  ) {
    this.index = index
    this.role = role
    this.roleLabel = roleLabel
    this.headerTitle = headerTitle
    this.previewText = previewText
  }
}

const MAX_VISIBLE_TICKS: number = 42
const MIN_TICK_STEP_VP: number = 8
const MAX_TICK_STEP_VP: number = 14
const RAIL_LEFT_VP: number = 8
const RAIL_WIDTH_VP: number = 44
const RAIL_CAP_HEIGHT_VP: number = 22
const RAIL_CORNER_RADIUS_VP: number = 20
const TICK_TOUCH_WIDTH_VP: number = 58
const CARD_LEFT_VP: number = 60
const CARD_RIGHT_MARGIN_VP: number = 58
const CARD_MAX_WIDTH_VP: number = 286
const CARD_CORNER_RADIUS_VP: number = 16
const SIDE_PILL_RIGHT_MARGIN_VP: number = 8
const RAIL_SLIDE_DISTANCE_VP: number = 68

@ComponentV2
export struct ChatHistoryWheelOverlay {
  @Param visible: boolean = false
  @Param items: ChatHistoryWheelItem[] = []
  @Param initialIndex: number = 0
  @Param topInsetVp: number = 0
  @Param bottomInsetVp: number = 0
  @Param viewportWidthVp: number = 390
  @Param viewportHeightVp: number = 780
  @Param railLeftVp: number = RAIL_LEFT_VP
  @Param sidePillRightMarginVp: number = SIDE_PILL_RIGHT_MARGIN_VP
  @Param expandBackdropSafeArea: boolean = false
  @Event onPreviewIndexChange: (index: number) => void = (_index: number): void => {}
  @Event onScrubEnd: (index: number) => void = (_index: number): void => {}
  @Event onStepToIndex: (index: number) => void = (_index: number): void => {}
  @Event onScrollTop: () => void = (): void => {}
  @Event onScrollBottom: () => void = (): void => {}
  @Event onSelectIndex: (index: number) => void = (_index: number): void => {}
  @Event onClose: () => void = (): void => {}
  @Event onExitComplete: () => void = (): void => {}

  @Local activeIndex: number = 0
  @Local activeFloatTick: number = 0
  @Local isScrubbing: boolean = false
  @Local enterProgress: number = 0
  @Local overlayWidthVp: number = 0
  @Local cardWidthVp: number = 0
  @Local cardHeightVp: number = 104
  private dragStartFloatTick: number = 0
  private lastHapticIndex: number = -1
  private lastScrubEndedAt: number = 0
  private enterTimerId: number = -1

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  aboutToAppear(): void {
    this.syncInitialIndex()
    this.enterProgress = 0
    if (this.visible) {
      this.scheduleVisibilityAnimation(true, 16)
    }
  }

  aboutToDisappear(): void {
    this.clearEnterTimer()
  }

  @Monitor('visible')
  onVisibleChanged(): void {
    this.clearEnterTimer()
    if (this.visible) {
      this.syncInitialIndex()
      this.scheduleVisibilityAnimation(true, 0)
    } else {
      this.isScrubbing = false
      // 必须跳出 @Monitor 同步刷新阶段再调用 animateTo，否则 enterProgress 会在同一帧直接跳变到 0，丢失退场动画。
      this.scheduleVisibilityAnimation(false, 0)
    }
  }

  @Monitor('initialIndex', 'items')
  onInputsChanged(): void {
    if (!this.isScrubbing) {
      this.syncInitialIndex()
    }
  }

  private clearEnterTimer(): void {
    if (this.enterTimerId >= 0) {
      clearTimeout(this.enterTimerId)
      this.enterTimerId = -1
    }
  }

  private scheduleVisibilityAnimation(show: boolean, delayMs: number): void {
    this.clearEnterTimer()
    this.enterTimerId = setTimeout((): void => {
      this.enterTimerId = -1
      if (this.visible === show) {
        this.animateVisibility(show)
      }
    }, delayMs)
  }

  private animateVisibility(show: boolean): void {
    this.getUIContext().animateTo({
      curve: curves.springMotion(0.36, 0.86),
      onFinish: (): void => {
        if (!show && !this.visible) {
          this.onExitComplete()
        }
      }
    }, (): void => {
      this.enterProgress = show ? 1 : 0
    })
  }

  private syncInitialIndex(): void {
    const clamped = this.clampItemIndex(this.initialIndex)
    this.activeIndex = clamped
    this.activeFloatTick = this.itemIndexToTickPosition(clamped)
    this.lastHapticIndex = clamped
  }

  private clampItemIndex(index: number): number {
    if (this.items.length <= 0) {
      return 0
    }
    return Math.max(0, Math.min(this.items.length - 1, Math.round(index)))
  }

  private getBandHeightVp(): number {
    return Math.max(220, this.viewportHeightVp - this.topInsetVp - this.bottomInsetVp)
  }

  private getDisplayTickCount(): number {
    if (this.items.length <= 0) {
      return 0
    }
    return Math.min(this.items.length, MAX_VISIBLE_TICKS)
  }

  private getTickIndices(): number[] {
    const count = this.getDisplayTickCount()
    const indices: number[] = []
    for (let i = 0; i < count; i++) {
      indices.push(i)
    }
    return indices
  }

  private getTickStepVp(): number {
    const count = this.getDisplayTickCount()
    if (count <= 1) {
      return MAX_TICK_STEP_VP
    }
    const usable = Math.max(120, this.getBandHeightVp() - RAIL_CAP_HEIGHT_VP * 2 - 32)
    return Math.min(MAX_TICK_STEP_VP, Math.max(MIN_TICK_STEP_VP, usable / count))
  }

  private getDialTrackHeightVp(): number {
    const count = this.getDisplayTickCount()
    if (count <= 0) {
      return 0
    }
    return count * this.getTickStepVp()
  }

  private getRailHeightVp(): number {
    return Math.max(84, this.getDialTrackHeightVp() + RAIL_CAP_HEIGHT_VP * 2)
  }

  private getRailTopOffsetVp(): number {
    const bandHeight = this.getBandHeightVp()
    const railHeight = this.getRailHeightVp()
    return Math.max(8, (bandHeight - railHeight) / 2)
  }

  private getDialTopOffsetVp(): number {
    return this.getRailTopOffsetVp() + RAIL_CAP_HEIGHT_VP
  }

  private itemIndexToTickPosition(itemIndex: number): number {
    const itemCount = this.items.length
    const tickCount = this.getDisplayTickCount()
    if (itemCount <= 1 || tickCount <= 1) {
      return 0
    }
    return (itemIndex / (itemCount - 1)) * (tickCount - 1)
  }

  private tickPositionToItemIndex(tickPosition: number): number {
    const itemCount = this.items.length
    const tickCount = this.getDisplayTickCount()
    if (itemCount <= 1 || tickCount <= 1) {
      return 0
    }
    const clampedTick = Math.max(0, Math.min(tickCount - 1, tickPosition))
    return this.clampItemIndex((clampedTick / (tickCount - 1)) * (itemCount - 1))
  }

  private getTickCenterYVp(tickPos: number): number {
    const step = this.getTickStepVp()
    return this.getDialTopOffsetVp() + tickPos * step + step / 2
  }

  private getTickWaveFactor(tickIndex: number): number {
    const dist = Math.abs(tickIndex - this.activeFloatTick)
    return Math.exp(-(dist * dist) / 3.4)
  }

  private isTickPeak(tickIndex: number): boolean {
    return Math.abs(tickIndex - this.activeFloatTick) < 0.42
  }

  private getTickWidthVp(tickIndex: number): number {
    const wave = this.getTickWaveFactor(tickIndex)
    return 8 + 18 * wave
  }

  private getTickHeightVp(tickIndex: number): number {
    return this.isTickPeak(tickIndex) ? 3 : 2
  }

  private getTickColor(tickIndex: number): ResourceColor {
    if (this.isTickPeak(tickIndex)) {
      return this.themePrimary
    }
    return this.isDarkMode ? '#F3F4F6' : '#1F2329'
  }

  private getTickOpacity(tickIndex: number): number {
    if (this.isTickPeak(tickIndex)) {
      return 1
    }
    const base = this.isDarkMode ? 0.36 : 0.30
    return base + 0.44 * this.getTickWaveFactor(tickIndex)
  }

  private getEffectiveWidthVp(): number {
    return this.overlayWidthVp > 0 ? this.overlayWidthVp : this.viewportWidthVp
  }

  private get effectiveCardLeftVp(): number {
    return this.railLeftVp + RAIL_WIDTH_VP + 8
  }

  private get effectiveCardRightMarginVp(): number {
    return this.sidePillRightMarginVp + CHAT_SIDE_SCROLL_PILL_WIDTH_VP + 10
  }

  private get effectiveTickTouchWidthVp(): number {
    return Math.max(TICK_TOUCH_WIDTH_VP, this.railLeftVp + RAIL_WIDTH_VP + 6)
  }

  private getPreviewCardWidthVp(): number {
    const available = Math.max(
      180,
      this.getEffectiveWidthVp() - this.effectiveCardLeftVp - this.effectiveCardRightMarginVp
    )
    return Math.min(CARD_MAX_WIDTH_VP, available)
  }

  private getSidePillTopInBandVp(): number {
    const bandHeight = this.getBandHeightVp()
    return Math.max(8, (bandHeight - CHAT_SIDE_SCROLL_PILL_HEIGHT_VP) / 2)
  }

  private isNavigableTurnItem(item: ChatHistoryWheelItem): boolean {
    return item.role === MessageRole.USER || item.role === MessageRole.ASSISTANT
  }

  private findPreviousTurnIndex(fromIndex: number): number {
    for (let i = Math.min(fromIndex - 1, this.items.length - 1); i >= 0; i--) {
      if (this.isNavigableTurnItem(this.items[i])) {
        return i
      }
    }
    return -1
  }

  private findNextTurnIndex(fromIndex: number): number {
    for (let i = Math.max(0, fromIndex + 1); i < this.items.length; i++) {
      if (this.isNavigableTurnItem(this.items[i])) {
        return i
      }
    }
    return -1
  }

  private stepWheelToIndex(targetIndex: number, mode: 'step' | 'top' | 'bottom'): void {
    const clamped = this.clampItemIndex(targetIndex)
    this.activeIndex = clamped
    this.lastHapticIndex = clamped
    const targetTick = this.itemIndexToTickPosition(clamped)
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => {
      this.activeFloatTick = targetTick
    })
    if (mode === 'top') {
      this.onScrollTop()
    } else if (mode === 'bottom') {
      this.onScrollBottom()
    } else {
      this.onStepToIndex(clamped)
    }
  }

  private handlePillScrollTop(): void {
    if (this.items.length <= 0) {
      return
    }
    this.stepWheelToIndex(0, 'top')
  }

  private handlePillScrollPrev(): void {
    if (this.items.length <= 0) {
      return
    }
    const prev = this.findPreviousTurnIndex(this.activeIndex)
    if (prev < 0) {
      this.stepWheelToIndex(0, 'top')
      return
    }
    this.stepWheelToIndex(prev, 'step')
  }

  private handlePillScrollNext(): void {
    if (this.items.length <= 0) {
      return
    }
    const next = this.findNextTurnIndex(this.activeIndex)
    if (next < 0) {
      this.stepWheelToIndex(this.items.length - 1, 'bottom')
      return
    }
    this.stepWheelToIndex(next, 'step')
  }

  private handlePillScrollBottom(): void {
    if (this.items.length <= 0) {
      return
    }
    this.stepWheelToIndex(this.items.length - 1, 'bottom')
  }

  private getPreviewCardTopVp(): number {
    const bandHeight = this.getBandHeightVp()
    const cardHeight = this.cardHeightVp > 0 ? this.cardHeightVp : 112
    const targetY = this.getTickCenterYVp(this.activeFloatTick) - cardHeight / 2
    const maxTop = Math.max(8, bandHeight - cardHeight - 8)
    return Math.max(8, Math.min(maxTop, targetY))
  }

  private getActiveItem(): ChatHistoryWheelItem | null {
    if (this.items.length <= 0) {
      return null
    }
    return this.items[this.clampItemIndex(this.activeIndex)]
  }

  private getRoleIcon(role: MessageRole): Resource {
    if (role === MessageRole.USER) {
      return $r('sys.symbol.person')
    }
    if (role === MessageRole.TOOL) {
      return $r('sys.symbol.wrench_and_screwdriver')
    }
    if (role === MessageRole.SYSTEM) {
      return $r('sys.symbol.gearshape')
    }
    return $r('sys.symbol.ellipsis_message')
  }

  private triggerWheelHaptic(): void {
    vibrator.startVibration({ type: 'preset', effectId: 'haptic.slide' }, { usage: 'touch' }).catch(() => {})
  }

  private updateScrubTick(nextFloatTick: number, emitPreview: boolean): void {
    const tickCount = this.getDisplayTickCount()
    if (tickCount <= 0) {
      return
    }
    const clampedTick = Math.max(0, Math.min(tickCount - 1, nextFloatTick))
    this.activeFloatTick = clampedTick
    const nextItemIndex = this.tickPositionToItemIndex(clampedTick)
    if (nextItemIndex !== this.activeIndex) {
      this.activeIndex = nextItemIndex
      if (this.lastHapticIndex !== nextItemIndex) {
        this.lastHapticIndex = nextItemIndex
        this.triggerWheelHaptic()
      }
      if (emitPreview) {
        this.onPreviewIndexChange(nextItemIndex)
      }
    }
  }

  private snapTickToActiveIndex(): void {
    this.lastScrubEndedAt = Date.now()
    const targetTick = this.itemIndexToTickPosition(this.activeIndex)
    this.onScrubEnd(this.activeIndex)
    this.getUIContext().animateTo({ duration: 150, curve: Curve.EaseOut }, (): void => {
      this.activeFloatTick = targetTick
    })
  }

  private handleTouchOnDial(localY: number): void {
    const step = this.getTickStepVp()
    if (step <= 0) {
      return
    }
    const tickPos = (localY - this.getDialTopOffsetVp() - step / 2) / step
    this.updateScrubTick(tickPos, true)
  }

  private getActiveRoleIcon(): Resource {
    const item = this.getActiveItem()
    if (item === null) {
      return $r('sys.symbol.ellipsis_message')
    }
    return this.getRoleIcon(item.role)
  }

  private getActiveHeaderTitle(): string {
    const item = this.getActiveItem()
    return item !== null ? item.headerTitle : ''
  }

  private getActivePreviewText(): string {
    const item = this.getActiveItem()
    return item !== null ? item.previewText : ''
  }

  private getActiveCounterLabel(): string {
    if (this.items.length <= 0) {
      return ''
    }
    return `${this.clampItemIndex(this.activeIndex) + 1}/${this.items.length}`
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 点击空白区域收起滚轮概览
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.isDarkMode ? 'rgba(0, 0, 0, 0.28)' : 'rgba(15, 23, 42, 0.10)')
        .opacity(this.enterProgress)
        .expandSafeArea(
          this.expandBackdropSafeArea ? [SafeAreaType.SYSTEM] : [],
          this.expandBackdropSafeArea ? [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM] : []
        )
        .hitTestBehavior(this.visible ? HitTestMode.Default : HitTestMode.None)
        .onClick((): void => {
          if (!this.visible || this.isScrubbing || Date.now() - this.lastScrubEndedAt < 250) {
            return
          }
          this.onClose()
        })

      // 左侧滚轮胶囊底板与上下指示
      if (this.getDisplayTickCount() > 0) {
        Stack({ alignContent: Alignment.TopStart }) {
          if (!this.isManuscriptMode) {
            ImmersiveMaterialAnchor({
              surfaceWidth: RAIL_WIDTH_VP,
              surfaceHeight: this.getRailHeightVp(),
              cornerRadius: RAIL_CORNER_RADIUS_VP
            })
          }

          Column() {
            Row() {
              SymbolGlyph($r('sys.symbol.chevron_up'))
                .fontSize(11)
                .fontColor([this.themePrimary])
                .opacity(this.activeIndex > 0 ? 0.85 : 0.28)
            }
            .width('100%')
            .height(RAIL_CAP_HEIGHT_VP)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)

            Column() {
              ForEach(this.getTickIndices(), (tickIndex: number) => {
                Row({ space: 3 }) {
                  Row()
                    .width(this.getTickWidthVp(tickIndex))
                    .height(this.getTickHeightVp(tickIndex))
                    .borderRadius(1.5)
                    .backgroundColor(this.getTickColor(tickIndex))
                    .opacity(this.getTickOpacity(tickIndex))

                  if (this.isTickPeak(tickIndex)) {
                    Row()
                      .width(5)
                      .height(5)
                      .borderRadius(2.5)
                      .backgroundColor(this.themePrimary)
                  }
                }
                .width('100%')
                .height(this.getTickStepVp())
                .padding({ left: 6 })
                .alignItems(VerticalAlign.Center)
                .justifyContent(FlexAlign.Start)
              }, (tickIndex: number): string => `wheel-tick-${tickIndex}`)
            }
            .width('100%')
            .height(this.getDialTrackHeightVp())

            Row() {
              SymbolGlyph($r('sys.symbol.chevron_down'))
                .fontSize(11)
                .fontColor([this.themePrimary])
                .opacity(this.activeIndex < this.items.length - 1 ? 0.85 : 0.28)
            }
            .width('100%')
            .height(RAIL_CAP_HEIGHT_VP)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
          }
          .width(RAIL_WIDTH_VP)
          .height(this.getRailHeightVp())
          .backgroundColor(this.isManuscriptMode ? getAppUiState().themeSurface : Color.Transparent)
          .borderRadius(this.isManuscriptMode ? 3 : RAIL_CORNER_RADIUS_VP)
          .border({
            width: this.isManuscriptMode ? 1 : (this.isScrubbing ? 0.8 : 0),
            color: this.isManuscriptMode
              ? getAppUiState().themeDivider
              : (this.isScrubbing ? this.themePrimary : Color.Transparent)
          })
        }
        .width(RAIL_WIDTH_VP)
        .height(this.getRailHeightVp())
        .position({ x: this.railLeftVp, y: this.topInsetVp + this.getRailTopOffsetVp() })
        .translate({ x: -RAIL_SLIDE_DISTANCE_VP * (1 - this.enterProgress) })
        .scale({
          x: 0.92 + 0.08 * this.enterProgress,
          y: 0.94 + 0.06 * this.enterProgress,
          centerX: '0%',
          centerY: '50%'
        })
        .opacity(Math.max(0, Math.min(1, this.enterProgress)))
        .clip(false)
        .hitTestBehavior(HitTestMode.None)
      }

      // 覆盖左侧刻度条的宽触控滑动区（独立消费触摸与点击，松手不会穿透到底部遮罩退出）
      Column()
        .width(this.effectiveTickTouchWidthVp)
        .height(this.getBandHeightVp())
        .position({ x: 0, y: this.topInsetVp })
        .backgroundColor(Color.Transparent)
        .hitTestBehavior(this.visible ? HitTestMode.Block : HitTestMode.None)
        .onClick((): void => {})
        .onTouch((event: TouchEvent): void => {
          event.stopPropagation()
          if (event.touches.length <= 0) {
            return
          }
          const touchY = event.touches[0].y
          if (event.type === TouchType.Down) {
            this.isScrubbing = true
            this.handleTouchOnDial(touchY)
          } else if (event.type === TouchType.Move) {
            this.handleTouchOnDial(touchY)
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.isScrubbing = false
            this.snapTickToActiveIndex()
          }
        })

      // 跟随刻度移动的浮动预览卡片
      if (this.getActiveItem() !== null) {
        Stack({ alignContent: Alignment.TopStart }) {
          if (!this.isManuscriptMode && this.cardWidthVp > 0 && this.cardHeightVp > 0) {
            ImmersiveMaterialAnchor({
              surfaceWidth: this.cardWidthVp,
              surfaceHeight: this.cardHeightVp,
              cornerRadius: CARD_CORNER_RADIUS_VP
            })
          }

          Column({ space: 8 }) {
            Row({ space: 6 }) {
              SymbolGlyph(this.getActiveRoleIcon())
                .fontSize(15)
                .fontColor([this.themePrimary])

              Text(this.getActiveHeaderTitle())
                .fontSize(13.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.themePrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)

              Text(this.getActiveCounterLabel())
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
                .maxLines(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text(this.getActivePreviewText())
              .width('100%')
              .fontSize(13.5)
              .lineHeight(20)
              .fontColor($r('app.color.text_primary'))
              .maxLines(4)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width(this.getPreviewCardWidthVp())
          .padding({ left: 14, right: 14, top: 12, bottom: 13 })
          .alignItems(HorizontalAlign.Start)
          .backgroundColor(this.isManuscriptMode ? getAppUiState().themeSurface : Color.Transparent)
          .borderRadius(this.isManuscriptMode ? 3 : CARD_CORNER_RADIUS_VP)
          .border({
            width: this.isManuscriptMode ? 1 : 0.5,
            color: this.isManuscriptMode
              ? getAppUiState().themeDivider
              : (this.isDarkMode ? 'rgba(255, 255, 255, 0.14)' : 'rgba(15, 23, 42, 0.08)')
          })
          .onAreaChange((_oldArea: Area, newArea: Area): void => {
            const width = Number(newArea.width)
            const height = Number(newArea.height)
            if (Number.isFinite(width) && width > 0 && Math.abs(width - this.cardWidthVp) > 0.5) {
              this.cardWidthVp = width
            }
            if (Number.isFinite(height) && height > 0 && Math.abs(height - this.cardHeightVp) > 0.5) {
              this.cardHeightVp = height
            }
          })
        }
        .width(this.getPreviewCardWidthVp())
        .clip(false)
        .position({ x: this.effectiveCardLeftVp, y: this.topInsetVp + this.getPreviewCardTopVp() })
        .animation(this.isScrubbing ? undefined : { duration: 150, curve: Curve.EaseOut })
        .translate({ x: -24 * (1 - this.enterProgress) })
        .scale({
          x: 0.94 + 0.06 * this.enterProgress,
          y: 0.94 + 0.06 * this.enterProgress,
          centerX: '0%',
          centerY: '50%'
        })
        .opacity(Math.max(0, Math.min(1, this.enterProgress)))
        .hitTestBehavior(this.visible ? HitTestMode.Default : HitTestMode.None)
        .onClick((): void => {
          if (!this.visible || this.isScrubbing || Date.now() - this.lastScrubEndedAt < 200) {
            return
          }
          this.onSelectIndex(this.activeIndex)
        })
        .gesture(
          PanGesture({ direction: PanDirection.Vertical, distance: 4 })
            .onActionStart((): void => {
              this.isScrubbing = true
              this.dragStartFloatTick = this.activeFloatTick
            })
            .onActionUpdate((event: GestureEvent): void => {
              const step = Math.max(10, this.getTickStepVp())
              this.updateScrubTick(this.dragStartFloatTick + event.offsetY / step, true)
            })
            .onActionEnd((): void => {
              this.isScrubbing = false
              this.snapTickToActiveIndex()
            })
            .onActionCancel((): void => {
              this.isScrubbing = false
              this.snapTickToActiveIndex()
            })
        )
      }

      // 右侧竖向导航条（仅在历史概览内显示，与左侧滚轮与预览卡片同步）
      if (this.items.length > 0) {
        Stack({ alignContent: Alignment.TopStart }) {
          ChatSideScrollPill({
            isAtTop: this.activeIndex <= 0,
            isAtBottom: this.activeIndex >= this.items.length - 1,
            onScrollTop: (): void => {
              this.handlePillScrollTop()
            },
            onScrollPrev: (): void => {
              this.handlePillScrollPrev()
            },
            onScrollNext: (): void => {
              this.handlePillScrollNext()
            },
            onScrollBottom: (): void => {
              this.handlePillScrollBottom()
            }
          })
        }
        .width(CHAT_SIDE_SCROLL_PILL_WIDTH_VP)
        .height(CHAT_SIDE_SCROLL_PILL_HEIGHT_VP)
        .clip(false)
        .position({
          right: this.sidePillRightMarginVp,
          top: this.topInsetVp + this.getSidePillTopInBandVp()
        })
        .translate({ x: RAIL_SLIDE_DISTANCE_VP * (1 - this.enterProgress) })
        .scale({
          x: 0.92 + 0.08 * this.enterProgress,
          y: 0.94 + 0.06 * this.enterProgress,
          centerX: '100%',
          centerY: '50%'
        })
        .opacity(Math.max(0, Math.min(1, this.enterProgress)))
        .hitTestBehavior(this.visible ? HitTestMode.Default : HitTestMode.None)
        .onClick((): void => {})
      }
    }
    .width('100%')
    .height('100%')
    .clip(false)
    .onAreaChange((_oldArea: Area, newArea: Area): void => {
      const width = Number(newArea.width)
      if (Number.isFinite(width) && width > 0 && Math.abs(width - this.overlayWidthVp) > 0.5) {
        this.overlayWidthVp = width
      }
    })
  }
}
