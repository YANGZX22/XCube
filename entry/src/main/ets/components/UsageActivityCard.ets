import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { getSettingsTypography, SETTINGS_HEADING_CONTENT_GAP, SETTINGS_SUBTITLE_LINE_HEIGHT } from './settings/SettingsTypography'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from './ImmersiveListSurface'
import { UsageDayDetails } from './UsageDayDetails'
import { uiMaterial } from '@kit.ArkUI'
import { getAppUiState } from '../state/AppUiState'
import { getBlurBottomShadow } from '../utils/BlurShadowUtils'
import { shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { formatLocalizedCount, pickLocalizedText } from '../utils/LocalizedTextUtils'
import {
  buildUsageActivityCalendar,
  DailyUsageActivity,
  UsageActivityCalendar,
  UsageActivityCell,
  UsageActivityMonth,
  UsageActivityWeek,
  UsageRange
} from '../utils/UsageActivityUtils'

const ACTIVITY_CELL_PITCH: number = 22
const ACTIVITY_CELL_SIZE: number = 18
const ACTIVITY_DAY_RADIUS: number = 7
const ACTIVITY_MONTH_HEIGHT: number = 24
const HEATMAP_LEVEL_ALPHA: string[] = ['30', '68', 'AA', 'FF']

@ComponentV2
export struct UsageActivityCard {
  @Param days: DailyUsageActivity[] = []
  @Param startMs: number = 0
  @Param endMs: number = 0
  @Param range: UsageRange = UsageRange.ALL
  @Param active: boolean = true
  @Event onHeatmapTouchChanged: (touching: boolean) => void = (_touching: boolean): void => {}
  @Local selectedDayKey: string = ''
  @Local private yearVisible: boolean = false
  private scroller: Scroller = new Scroller()
  private positionedAtToday: boolean = false
  private readonly weekdays: number[] = [0, 1, 2, 3, 4, 5, 6]
  private readonly levels: number[] = [0, 1, 2, 3, 4]

  private get isYearView(): boolean {
    return this.range === UsageRange.ALL
  }

  @Computed
  private get calendar(): UsageActivityCalendar {
    return buildUsageActivityCalendar(this.days, this.startMs, this.endMs, this.range)
  }

  @Computed
  private get popupSystemMaterial(): uiMaterial.Material | undefined {
    return createAppImmersiveMaterial()
  }

  @Monitor('active')
  private onVisibilityChanged(): void {
    this.selectedDayKey = ''
  }

  private getLevelColor(level: number): string {
    const app = getAppUiState()
    const alpha = level === 0 ? (app.isDarkMode ? '16' : '0F') : HEATMAP_LEVEL_ALPHA[level - 1]
    return withColorAlpha(app.themePrimary, alpha)
  }

  private getMonthLabel(month: number): string {
    const english: string[] = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
    return pickLocalizedText(`${month}月`, english[month - 1])
  }

  private getWeekdayLabel(weekday: number): string {
    if (!this.isYearView) {
      return pickLocalizedText('一二三四五六日'.charAt(weekday), ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'][weekday])
    }
    if (weekday === 0) {
      return pickLocalizedText('一', 'M')
    }
    if (weekday === 2) {
      return pickLocalizedText('三', 'W')
    }
    return weekday === 4 ? pickLocalizedText('五', 'F') : ''
  }

  private getDayAccessibilityText(day: DailyUsageActivity): string {
    const replies = formatLocalizedCount(day.messageCount, '条 AI 回复', 'AI reply', 'AI replies')
    const tokens = day.messageCount > 0 && day.totalTokens === 0 ? pickLocalizedText('未记录 Token', 'Token usage not recorded') :
      `${day.totalTokens.toLocaleString('en-US')} Token`
    return `${day.dayKey} · ${replies} · ${tokens}`
  }

  private handleHeatmapTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.onHeatmapTouchChanged(true)
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.onHeatmapTouchChanged(false)
    }
  }

  private positionAtToday(): void {
    if (!this.positionedAtToday && this.active) {
      this.scroller.scrollTo({ xOffset: this.calendar.weeks.length * ACTIVITY_CELL_PITCH, yOffset: 0, animation: false })
      this.positionedAtToday = true
    }
  }

  private handleDayPopupStateChange(dayKey: string, isVisible: boolean): void {
    // Dismissing a previous popup must not clear a newly selected date.
    if (!isVisible && this.selectedDayKey === dayKey) {
      this.selectedDayKey = ''
    }
  }

  private getDayPopupOptions(day: DailyUsageActivity): CustomPopupOptions {
    const width = getAppUiState().windowWidthVp
    const options: CustomPopupOptions = {
      builder: (): void => { this.DayPopupContent(day) },
      placement: Placement.Top,
      width: width > 0 ? Math.min(320, Math.max(1, width - 24)) : 300,
      radius: 20,
      targetSpace: 6,
      enableArrow: true,
      autoCancel: true,
      focusable: true,
      systemMaterial: this.popupSystemMaterial,
      onStateChange: (event) => {
        this.handleDayPopupStateChange(day.dayKey, event.isVisible)
      }
    }
    if (!shouldUseWrappedMaterial()) {
      options.popupColor = Color.Transparent
      options.backgroundBlurStyle = BlurStyle.COMPONENT_THICK
      options.shadow = getBlurBottomShadow()
    }
    return options
  }

  @Builder
  private DayPopupContent(day: DailyUsageActivity) {
    UsageDayDetails({ day })
  }

  @Builder
  private DayCell(cell: UsageActivityCell) {
    if (cell.inRange) {
      Button({ type: ButtonType.ROUNDED_RECTANGLE, stateEffect: false }) {
        Stack() {
          if (!this.isYearView) {
            Column({ space: 4 }) {
              Text(new Date(cell.usage.timestamp).getDate().toString())
                .fontSize(13)
                .maxLines(1)
                .fontFeature('tnum')
                .fontColor(getAppUiState().themeTextPrimary)
              Row().width('60%').height(4).borderRadius(2).backgroundColor(this.getLevelColor(cell.level))
            }.width('100%')
          }
        }
        .width(this.isYearView ? ACTIVITY_CELL_SIZE : '100%')
        .height(this.isYearView ? ACTIVITY_CELL_SIZE : '100%')
        .borderRadius(ACTIVITY_DAY_RADIUS)
        .backgroundColor(this.isYearView ? this.getLevelColor(cell.level) :
          (this.selectedDayKey === cell.usage.dayKey ?
            withColorAlpha(getAppUiState().themePrimary, getAppUiState().isDarkMode ? '36' : '24') : Color.Transparent))
        .hitTestBehavior(HitTestMode.None)
      }
      .width(this.isYearView ? ACTIVITY_CELL_PITCH : '100%')
      .height(this.isYearView ? ACTIVITY_CELL_PITCH : 40)
      .padding(this.isYearView ? 0 : 2)
      .backgroundColor(Color.Transparent)
      .border({ width: this.isYearView ? 1 : 0,
        color: this.isYearView && this.selectedDayKey === cell.usage.dayKey ? getAppUiState().themePrimary : Color.Transparent })
      // Button.border resets the native corner radius, so apply the shared radius last.
      .borderRadius(ACTIVITY_DAY_RADIUS)
      .accessibilitySelected(this.selectedDayKey === cell.usage.dayKey)
      .accessibilityText(this.getDayAccessibilityText(cell.usage))
      .onClick(() => {
        this.selectedDayKey = this.selectedDayKey === cell.usage.dayKey ? '' : cell.usage.dayKey
      })
      .bindPopup(this.active && this.selectedDayKey === cell.usage.dayKey, this.getDayPopupOptions(cell.usage))
    } else {
      Row().width(this.isYearView ? ACTIVITY_CELL_PITCH : '100%')
        .height(this.isYearView ? ACTIVITY_CELL_PITCH : 40).accessibilityLevel('no')
    }
  }

  @Builder
  private DateGrid() {
    Row() {
      ForEach(this.calendar.weeks[0]?.cells ?? [], (cell: UsageActivityCell) => {
        Text(this.getWeekdayLabel((new Date(cell.usage.timestamp).getDay() + 6) % 7))
          .layoutWeight(1)
          .fontSize(12)
          .fontColor(getAppUiState().themeTextSecondary)
          .textAlign(TextAlign.Center)
      }, (cell: UsageActivityCell): string => cell.usage.dayKey)
    }.width('100%')
    ForEach(this.calendar.weeks, (week: UsageActivityWeek) => {
      Row() {
        ForEach(week.cells, (cell: UsageActivityCell) => {
          Column() { this.DayCell(cell) }.layoutWeight(1)
        }, (cell: UsageActivityCell): string => cell.usage.dayKey)
      }.width('100%')
    }, (week: UsageActivityWeek): string => week.key)
  }

  @Builder
  private Heatmap() {
    Row() {
      Column() {
        Blank().height(ACTIVITY_MONTH_HEIGHT)
        ForEach(this.weekdays, (weekday: number) => {
          Text(this.getWeekdayLabel(weekday))
            .height(ACTIVITY_CELL_PITCH)
            .width(18)
            .fontSize(10)
            .fontColor($r('app.color.text_tertiary'))
            .textAlign(TextAlign.Start)
        }, (weekday: number): string => weekday.toString())
      }
      .width(18)
      .accessibilityLevel('no')

      Scroll(this.scroller) {
        Column() {
          Row() {
            ForEach(this.calendar.months, (month: UsageActivityMonth) => {
              Text(this.getMonthLabel(month.month))
                .width(month.weekCount * ACTIVITY_CELL_PITCH)
                .height(ACTIVITY_MONTH_HEIGHT)
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }, (month: UsageActivityMonth): string => month.key)
          }
          Row() {
            ForEach(this.calendar.weeks, (week: UsageActivityWeek) => {
              Column() {
                ForEach(week.cells, (cell: UsageActivityCell) => {
                  this.DayCell(cell)
                }, (cell: UsageActivityCell): string => cell.usage.dayKey)
              }
              .width(ACTIVITY_CELL_PITCH)
            }, (week: UsageActivityWeek): string => week.key)
          }
        }
        .width(this.calendar.weeks.length * ACTIVITY_CELL_PITCH)
      }
      .layoutWeight(1)
      .height(ACTIVITY_MONTH_HEIGHT + ACTIVITY_CELL_PITCH * 7)
      .scrollable(ScrollDirection.Horizontal)
      .nestedScroll({ scrollForward: NestedScrollMode.SELF_ONLY, scrollBackward: NestedScrollMode.SELF_ONLY })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)
      .onAreaChange(() => {
        this.positionAtToday()
      })
      .onVisibleAreaChange([0.01], (isVisible: boolean) => {
        if (isVisible) {
          this.positionAtToday()
        }
      })
      .onScrollStart(() => {
        this.selectedDayKey = ''
      })
    }
    .width('100%')
    .onTouch((event: TouchEvent) => this.handleHeatmapTouch(event))
  }

  @Builder
  private Legend() {
    Row({ space: 4 }) {
      Text(pickLocalizedText('少', 'Less'))
        .fontSize(10)
        .fontColor($r('app.color.text_tertiary'))
      ForEach(this.levels, (level: number) => {
        Row().width(10).height(10).borderRadius(3).backgroundColor(this.getLevelColor(level))
      }, (level: number): string => level.toString())
      Text(pickLocalizedText('多', 'More'))
        .fontSize(10)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .justifyContent(FlexAlign.End)
    .margin({ top: 10 })

    Text(this.isYearView ? pickLocalizedText('左右滑动浏览，点按日期查看 Token 用量和预估费用。',
      'Swipe to browse. Tap a day for tokens and estimated cost.') :
      pickLocalizedText('点按日期查看 Token 用量和预估费用。', 'Tap a date for tokens and estimated cost.'))
      .width('100%')
      .font(getSettingsTypography().subtitle)
      .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
      .fontColor($r('app.color.text_caption'))
      .margin({ top: 8 })
  }

  build() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column() {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.opticaldisc'))
            .fontSize(17)
            .fontColor([getAppUiState().themePrimary])
            .accessibilityLevel('no')
          Text(pickLocalizedText('Token 活动', 'Token activity'))
            .font(getSettingsTypography().sectionTitle)
            .fontColor(getAppUiState().themeTextPrimary)
        }
        .width('100%')
        .margin({ bottom: SETTINGS_HEADING_CONTENT_GAP })

        if (!this.isYearView) {
          this.DateGrid()
        } else if (this.yearVisible) {
          this.Heatmap()
        } else {
          Row().width('100%').height(ACTIVITY_MONTH_HEIGHT + ACTIVITY_CELL_PITCH * 7)
        }
        this.Legend()
      }
      .width('100%')
      .padding(16)
      .backgroundColor(Color.Transparent)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .onVisibleAreaChange([0.01], (visible: boolean): void => {
        if (visible && this.isYearView) this.yearVisible = true
      })
    }
  }
}
