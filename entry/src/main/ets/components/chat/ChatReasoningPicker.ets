import { vibrator } from '@kit.SensorServiceKit'
import { curves } from '@kit.ArkUI'
import { ReasoningLevel } from '../../models/ChatModels'
import { getAppUiState } from '../../state/AppUiState'
import { getReasoningLevelLabel } from '../../utils/ReasoningLevelText'
import { getCinzelFontFamily } from '../../utils/ChatSerifFontUtils'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { MANUSCRIPT_BODY_FONT } from '../../utils/ManuscriptVisualUtils'
import { ReasoningEffortIcon } from './ReasoningEffortIcon'

const MIN_CELL = 44
const EDGE_INSET = 3
const GAP = 2
const LABEL_SIZE = 14
const SCRUB_GESTURE = 'reasoning-effort-scrub'

@ComponentV2
export struct ChatReasoningPicker {
  @Param options: string[] = []
  @Param value: string = ReasoningLevel.OFF
  @Param colorInvert: boolean = false
  @Param useProviderDefault: boolean = false
  @Param allowMotion: boolean = true
  @Param manuscriptMode: boolean = false
  @Require @Param controlHeight: number
  @Param layoutWidth: number = 0
  @Event onSelect: (level: string) => void = () => {}
  @Local selected: number = 0
  @Local positionInStrip: number = 0
  @Local tracking: boolean = false
  @Local measuredWidth: number = 0
  @Local scrubFromActive: boolean = false
  private scroller: Scroller = new Scroller()
  private dragIndex: number = 0
  private dragOrigin: number = 0
  private dragCell: number = MIN_CELL
  private dragExtra: number = 0
  private dragOverflows: boolean = false
  private browsingOverflow: boolean = false

  aboutToAppear(): void {
    this.syncValue()
  }

  @Monitor('options', 'value')
  syncValue(): void {
    const index = Math.max(0, this.options.indexOf(this.value))
    if (!this.tracking) {
      if (this.selected !== index) this.browsingOverflow = false
      this.selected = index
      this.positionInStrip = index
    }
    this.revealSelection()
  }

  private get edgeInset(): number {
    return this.manuscriptMode ? 0 : EDGE_INSET
  }

  private get labelFontSize(): number {
    return this.manuscriptMode ? 11.5 : LABEL_SIZE
  }

  private get labelFontFamily(): string {
    return this.manuscriptMode ? MANUSCRIPT_BODY_FONT : getCinzelFontFamily()
  }

  private get manuscriptAccent(): string {
    return getAppUiState().isDarkMode ? '#C99A52' : '#B68235'
  }

  private get manuscriptAccentDeep(): string {
    return getAppUiState().isDarkMode ? '#D9B274' : '#8A6228'
  }

  @Computed
  get availableWidth(): number {
    const width = this.layoutWidth > 0 ? this.layoutWidth : this.measuredWidth
    return Math.max(0, width - 2 * this.edgeInset)
  }

  private get gaps(): number {
    return GAP * Math.max(0, this.options.length - 1)
  }

  @Computed
  get labelWidths(): number[] {
    const context = this.getUIContext()
    return this.options.map((level: string) => {
      const size = context.getMeasureUtils().measureTextSize({
        textContent: getReasoningLevelLabel(level, this.useProviderDefault), fontSize: this.labelFontSize,
        fontFamily: this.labelFontFamily, fontWeight: FontWeight.Medium
      })
      const room = this.options.length === 2 ? (this.availableWidth - GAP) / 2 : this.availableWidth
      return Math.min(Math.max(0, room - MIN_CELL),
        Math.ceil(context.px2vp(Number(size.width))) + 8)
    })
  }

  private get minimumSlotWidth(): number { return this.options.length <= 6 ? 40 : MIN_CELL }
  private expansion(index: number): number {
    return this.options.length === 2 ? 0 : this.labelWidths[index] ?? 0
  }

  private weight(index: number): number {
    return Math.max(0, 1 - Math.abs(index - this.positionInStrip))
  }

  @Computed
  get expandedWidth(): number {
    const lower = Math.floor(this.positionInStrip)
    const part = this.positionInStrip - lower
    return this.expansion(lower) * (1 - part) + this.expansion(lower + 1) * part
  }

  private accessibleName(level: string): string {
    const label = getReasoningLevelLabel(level, this.useProviderDefault)
    if (typeof label === 'string') return label
    try {
      return this.getUIContext().getHostContext()?.resourceManager.getStringSync(label.id) ?? level
    } catch {
      return level
    }
  }

  @Computed
  get contentWidth(): number {
    return Math.max(this.availableWidth, this.options.length * this.minimumSlotWidth + this.gaps + this.expandedWidth)
  }

  @Computed
  get cellWidth(): number {
    return (this.contentWidth - this.gaps - this.expandedWidth) / Math.max(1, this.options.length)
  }

  @Computed
  get overflows(): boolean {
    return this.contentWidth > this.availableWidth + 0.5
  }

  private revealSelection(): void {
    if (this.browsingOverflow || !this.overflows || this.availableWidth <= 0) return
    const left = this.positionInStrip * (this.cellWidth + GAP)
    const right = left + this.cellWidth + this.expandedWidth
    const offset = this.scroller.currentOffset()?.xOffset ?? 0
    if (left < offset || right > offset + this.availableWidth) {
      this.scroller.scrollTo({ xOffset: left < offset ? left : right - this.availableWidth, yOffset: 0, animation: false })
    }
  }

  private highlight(index: number): void {
    if (index < 0 || index >= this.options.length || this.selected === index) return
    this.selected = index
    vibrator.startVibration({ type: 'preset', effectId: 'haptic.slide' }, { usage: 'touch' }).catch(() => {})
  }

  private snapTo(index: number): void {
    if (!this.allowMotion || this.positionInStrip === index) {
      this.positionInStrip = index
      return
    }
    this.getUIContext().animateTo({
      curve: curves.springMotion(0.38, 0.92),
      expectedFrameRateRange: { min: 60, max: 120, expected: 120 }
    }, () => { this.positionInStrip = index })
  }

  private commit(): void {
    this.browsingOverflow = false
    const level = this.options[this.selected]
    if (level !== undefined && level !== this.value) this.onSelect(level)
    this.revealSelection()
  }

  // Use the centers from touch-down so expanding a label cannot move the next detent under the finger.
  private positionAt(x: number): number {
    const pitch = this.dragCell + GAP
    const first = this.dragCell / 2
    const before = first + (this.dragIndex - 1) * pitch
    const after = first + (this.dragIndex + 1) * pitch + this.dragExtra
    let position: number
    if (x < before) position = (x - first) / pitch
    else if (x > after) position = (x - first - this.dragExtra) / pitch
    else position = this.dragIndex - 1 + (x - before) / (pitch + this.dragExtra / 2)
    return Math.max(0, Math.min(this.options.length - 1, position))
  }

  private prepareDrag(event: TouchEvent): void {
    if (event.type !== TouchType.Down || event.touches.length === 0) return
    this.dragIndex = this.selected
    this.dragCell = this.cellWidth
    this.dragExtra = this.expansion(this.selected)
    this.dragOverflows = this.overflows
    this.dragOrigin = event.touches[0].x - this.edgeInset + (this.scroller.currentOffset()?.xOffset ?? 0)
    const activeLeft = this.dragIndex * (this.dragCell + GAP)
    this.scrubFromActive = this.dragOrigin >= activeLeft && this.dragOrigin <= activeLeft + this.dragCell + this.dragExtra
    this.browsingOverflow = this.dragOverflows && !this.scrubFromActive
    if (this.scrubFromActive) this.dragOrigin = activeLeft + (this.dragCell + this.dragExtra) / 2
  }

  private previewDrag(distance: number): void {
    if (!this.tracking) return
    this.positionInStrip = this.positionAt(this.dragOrigin + distance)
    this.highlight(Math.round(this.positionInStrip))
    if (this.dragOverflows) this.revealSelection()
  }

  private finishDrag(commit: boolean): void {
    if (this.tracking) {
      if (!commit) this.selected = Math.max(0, this.options.indexOf(this.value))
      this.snapTo(this.selected)
      if (commit) this.commit()
    }
    this.tracking = false
    this.scrubFromActive = false
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.options.length > 0) {
        Scroll(this.scroller) {
          Stack({ alignContent: Alignment.Start }) {
            Row() {}
              .id('reasoning-selection-highlight')
              .width(this.cellWidth + this.expandedWidth)
              .height(this.manuscriptMode ? this.controlHeight : this.controlHeight - 2 * EDGE_INSET)
              .borderRadius(this.manuscriptMode ? this.controlHeight / 2 : this.controlHeight / 2 - EDGE_INSET)
              .backgroundColor(this.manuscriptMode
                ? withColorAlpha(this.manuscriptAccent, getAppUiState().isDarkMode ? '1F' : '14')
                : Color.Transparent)
              .linearGradient(this.manuscriptMode ? undefined : {
                direction: GradientDirection.Right,
                colors: [[withColorAlpha(getAppUiState().themePrimary, '19'), 0],
                  [withColorAlpha(getAppUiState().themePrimary, '2B'), 0.5],
                  [withColorAlpha(getAppUiState().themePrimary, '19'), 1]]
              })
              .border(this.manuscriptMode ? {
                width: { bottom: 1.5 },
                color: this.manuscriptAccentDeep
              } : { width: 0, color: Color.Transparent })
              .clip(!this.manuscriptMode)
              .translate({ x: this.positionInStrip * (this.cellWidth + GAP) })
              .hitTestBehavior(HitTestMode.None)
              .accessibilityLevel('no')
            Row({ space: GAP }) {
              ForEach(this.options, (level: string, index: number) => {
                this.Option(level, index)
              }, (level: string) => level)
            }
          }
          .width(this.contentWidth)
          .height(this.controlHeight)
          .margin({ left: this.edgeInset, right: this.edgeInset })
          .onSizeChange(() => this.revealSelection())
        }
        .width(this.layoutWidth > 0 ? this.layoutWidth : '100%')
        .height(this.controlHeight)
        .align(Alignment.Start)
        .backgroundColor(Color.Transparent)
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .enableScrollInteraction(this.overflows && !this.scrubFromActive)
        .onTouch((event: TouchEvent) => this.prepareDrag(event))
        .parallelGesture(PanGesture({ direction: PanDirection.Horizontal, distance: 5 })
          .tag(SCRUB_GESTURE)
          .onActionStart((event: GestureEvent) => {
            this.tracking = !this.dragOverflows || this.scrubFromActive
            this.previewDrag(event.offsetX)
          })
          .onActionUpdate((event: GestureEvent) => this.previewDrag(event.offsetX))
          .onActionEnd(() => this.finishDrag(true))
          .onActionCancel(() => this.finishDrag(false)))
        .onGestureRecognizerJudgeBegin((_event: BaseGestureEvent, recognizer: GestureRecognizer): GestureJudgeResult => {
          return recognizer.getTag() === SCRUB_GESTURE && this.browsingOverflow ?
            GestureJudgeResult.REJECT : GestureJudgeResult.CONTINUE
        })
        .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
          this.measuredWidth = Math.max(0, Number(size.width))
          this.revealSelection()
        })
      }
    }
    .id('reasoning-effort-picker')
    .width('100%')
    .height(this.controlHeight)
    .borderRadius(this.controlHeight / 2)
    .backgroundColor(Color.Transparent)
    .clip(true)
  }

  @Builder
  private Option(level: string, index: number) {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      Row() {
        ReasoningEffortIcon({
          level: level, options: this.options,
          iconSize: this.manuscriptMode ? 16 : Math.min(24, this.controlHeight - 2 * EDGE_INSET),
          offColor: this.manuscriptMode
            ? getAppUiState().themeTextSecondary
            : (this.colorInvert ? $r('sys.color.icon_secondary') : $r('app.color.text_secondary')),
          animated: !this.tracking && index === this.selected && this.allowMotion
        })
        Row() {
          Text(getReasoningLevelLabel(level, this.useProviderDefault))
            .fontFamily(this.labelFontFamily)
            .fontSize(this.labelFontSize)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.manuscriptMode
              ? (index === this.selected ? getAppUiState().themePrimary : getAppUiState().themeTextSecondary)
              : (this.colorInvert ? $r('sys.color.font_primary') : $r('app.color.text_primary')))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width(Math.max(0, (this.labelWidths[index] ?? 0) - 8))
            .margin({ left: 6 })
            .flexShrink(0)
        }
        .width((this.labelWidths[index] ?? 0) * this.weight(index))
        .justifyContent(FlexAlign.Start)
        .clip(true)
        .opacity(this.weight(index))
      }
      .justifyContent(FlexAlign.Center)
      .hitTestBehavior(HitTestMode.None)
    }
    .id('reasoning-effort-' + level)
    .width(this.cellWidth + this.expansion(index) * this.weight(index))
    .height(this.controlHeight)
    .padding({ left: 6, right: 6 })
    .borderRadius(this.controlHeight / 2)
    .backgroundColor(Color.Transparent)
    .border({ width: 0 })
    .accessibilityGroup(true)
    .accessibilityText(this.accessibleName(level))
    .accessibilitySelected(index === this.selected)
    .onClick(() => {
      this.scrubFromActive = false
      this.highlight(index)
      this.snapTo(index)
      this.commit()
    })
  }
}
