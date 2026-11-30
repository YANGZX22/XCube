import { SegmentButtonV2Items, uiMaterial } from '@kit.ArkUI'
import { ImmersiveListSurface } from './ImmersiveListSurface'
import { ImmersiveSegmentButton } from './settings/ImmersiveSegmentButton'
import { getSettingsTypography } from './settings/SettingsTypography'
import { getAppUiState } from '../state/AppUiState'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { getBlurBottomShadow } from '../utils/BlurShadowUtils'
import { formatTokenCount } from '../utils/ContextWindowUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { getLocalizedBuiltinToolName } from '../utils/ToolDisplayTextUtils'
import { UsageTrend, UsageTrendSeries } from '../utils/UsageTrendUtils'
import { shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'

const CHART_HEIGHT = 126
const PLOT_INSET = 8
const AXIS_WIDTH = 34
const LIGHT_LINES: string[] = ['#326EAC', '#B75B1F', '#1C8063', '#AA4782']
const DARK_LINES: string[] = ['#77BBFF', '#FFAC70', '#70D8AE', '#EE91C2']

@ComponentV2
export struct UsageTrendCard {
  @Require @Param trend: UsageTrend
  @Param messages: boolean = false
  @Param active: boolean = true
  @Param byAssistant: boolean = false
  @Event onGroupChange: (byAssistant: boolean) => void = () => {}
  @Local private plotWidth: number = 0
  @Local private selected: number = -1
  private readonly groupItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: pickLocalizedText('按模型', 'By model') }, { text: pickLocalizedText('按助手', 'By assistant') }
  ])

  @Monitor('trend', 'active')
  private clearSelection(): void {
    this.selected = -1
  }

  @Computed
  private get popupMaterial(): uiMaterial.Material | undefined {
    return createAppImmersiveMaterial()
  }

  @Computed
  private get ticks(): number[] {
    const raw = Math.max(1, this.trend.peak / 3)
    const power = Math.pow(10, Math.floor(Math.log10(raw)))
    const unit = raw / power
    const step = (unit <= 1 ? 1 : unit <= 2 ? 2 : unit <= 5 ? 5 : 10) * power
    const top = Math.max(1, Math.ceil(this.trend.peak / step)) * step
    const ticks: number[] = []
    for (let tick = top; tick >= 0; tick -= step) ticks.push(tick)
    return ticks
  }

  private color(index: number): string {
    return (getAppUiState().isDarkMode ? DARK_LINES : LIGHT_LINES)[index]
  }

  private nameOf(series: UsageTrendSeries): string {
    if (series.key === 'other') return pickLocalizedText('其他', 'Other')
    if (series.key.startsWith('tool:')) return getLocalizedBuiltinToolName(series.key.slice(5), series.label)
    if (series.key.startsWith('skill:')) return 'Skill · ' + series.label
    if (series.key.startsWith('mcp:')) return series.label || pickLocalizedText('MCP 工具', 'MCP tool')
    if (series.key === 'assistant:default' && (!series.label || series.label === '默认助手')) {
      return pickLocalizedText('默认助手', 'Default assistant')
    }
    return series.label || (this.byAssistant ? pickLocalizedText('未记录助手', 'Unknown assistant') :
      pickLocalizedText('未记录模型', 'Unknown model'))
  }

  private x(index: number): number {
    const count = this.trend.dates.length
    return count <= 1 ? this.plotWidth / 2 :
      PLOT_INSET + index / (count - 1) * Math.max(0, this.plotWidth - PLOT_INSET * 2)
  }

  private y(count: number): number {
    return PLOT_INSET + (1 - count / this.ticks[0]) * (CHART_HEIGHT - 2 * PLOT_INSET)
  }

  private curveCommands(series: UsageTrendSeries): string {
    // ArkUI Path commands use physical pixels. The axes and selection markers use vp.
    const pixelsPerVp = this.getUIContext().vp2px(1)
    const heights = series.values.map((value: number): number => this.y(value) * pixelsPerVp)
    let startX = this.x(0) * pixelsPerVp
    let startTangent = heights[1] - heights[0]
    const commands: string[] = [`M ${startX} ${heights[0]}`]
    for (let i = 1; i < heights.length; i++) {
      const endX = this.x(i) * pixelsPerVp
      const handleWidth = (endX - startX) / 3
      const rise = heights[i] - heights[i - 1]
      const nextRise = i + 1 < heights.length ? heights[i + 1] - heights[i] : rise
      // Equally spaced dates use harmonic-mean tangents, flattened at peaks and plateaus.
      const endTangent = rise * nextRise > 0 ? 2 * rise * nextRise / (rise + nextRise) : 0
      commands.push(`C ${startX + handleWidth} ${heights[i - 1] + startTangent / 3} ` +
        `${endX - handleWidth} ${heights[i] - endTangent / 3} ${endX} ${heights[i]}`)
      startX = endX
      startTangent = endTangent
    }
    return commands.join(' ')
  }

  private selectAt(x: number): void {
    const last = this.trend.dates.length - 1
    if (last < 0 || this.plotWidth <= 2 * PLOT_INSET) return
    const fraction = Math.min(1, Math.max(0, (x - PLOT_INSET) / (this.plotWidth - 2 * PLOT_INSET)))
    this.selected = Math.round(fraction * last)
  }

  private axisDate(index: number): string {
    const key = this.trend.dates[index]
    return this.trend.monthly ? key : key.slice(5).replace('-', '/')
  }

  private seriesKey(series: UsageTrendSeries): string {
    return (this.byAssistant ? 'assistant/' : 'model/') + series.key
  }

  @Builder
  private Dot(index: number) {
    Circle({ width: 8, height: 8 }).fill(this.color(index)).accessibilityLevel('no')
  }

  @Builder
  private Header() {
    Row({ space: 8 }) {
      SymbolGlyph(this.messages ? $r('sys.symbol.ellipsis_message') : $r('sys.symbol.wrench_and_screwdriver'))
        .fontSize(17).fontColor([getAppUiState().themePrimary]).accessibilityLevel('no')
      Text(this.messages ? pickLocalizedText('消息趋势', 'Message activity') : pickLocalizedText('工具活动', 'Tool activity'))
        .font(getSettingsTypography().sectionTitle).fontColor(getAppUiState().themeTextPrimary)
    }.width('100%')
    Row({ space: 8 }) {
      Column({ space: 1 }) {
        Text(this.trend.total.toLocaleString('en-US'))
          .fontSize(30).minFontSize(16).maxFontSize(30).maxLines(1).fontFeature('tnum')
          .fontWeight(FontWeight.Bold).fontColor(getAppUiState().themeTextPrimary)
        Text(this.messages ? pickLocalizedText('AI 回复', 'AI replies') : pickLocalizedText('工具调用', 'Tool calls'))
          .font(getSettingsTypography().subtitle).fontColor(getAppUiState().themeTextSecondary)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start).accessibilityGroup(true)
      if (this.messages) {
        ImmersiveSegmentButton({ items: this.groupItems, selectedIndex: this.byAssistant ? 1 : 0, accentIndicator: true,
          onSelectIndex: (index: number): void => { this.onGroupChange(index === 1) } })
          .width('56%').constraintSize({ maxWidth: 240 })
      }
    }.width('100%').margin({ top: 8, bottom: 8 })
  }

  @Builder
  private DetailStep(forward: boolean) {
    Button({ type: ButtonType.Circle }) {
      SymbolGlyph(forward ? $r('sys.symbol.chevron_right') : $r('sys.symbol.chevron_left'))
        .fontSize(14).fontColor([getAppUiState().themeTextPrimary])
    }
    .width(32).height(32).padding(0).backgroundColor(Color.Transparent)
    .accessibilityText(forward ? pickLocalizedText('下一个日期', 'Next date') : pickLocalizedText('上一个日期', 'Previous date'))
    .enabled(forward ? this.selected < this.trend.dates.length - 1 : this.selected > 0)
    .onClick((): void => {
      this.selected = Math.min(this.trend.dates.length - 1, Math.max(0, this.selected + (forward ? 1 : -1)))
    })
  }

  @Builder
  private Details() {
    Column({ space: 6 }) {
      Row({ space: 4 }) {
        Text(this.trend.dates[this.selected] ?? '')
          .layoutWeight(1).font(getSettingsTypography().itemTitle).fontFeature('tnum')
          .fontColor(getAppUiState().themeTextPrimary)
        this.DetailStep(false)
        this.DetailStep(true)
      }.width('100%')
      Divider().color(getAppUiState().themeDivider)
      ForEach(this.trend.series, (series: UsageTrendSeries, index: number) => {
        Row({ space: 8 }) {
          this.Dot(index)
          Text(this.nameOf(series)).layoutWeight(1).font(getSettingsTypography().fieldLabel)
            .fontColor(getAppUiState().themeTextSecondary).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text((series.values[this.selected] ?? 0).toLocaleString('en-US')).font(getSettingsTypography().itemTitle)
            .fontFeature('tnum').fontColor(getAppUiState().themeTextPrimary)
        }.width('100%').accessibilityGroup(true)
      }, (series: UsageTrendSeries): string => this.seriesKey(series))
      Divider().color(getAppUiState().themeDivider)
      Row() {
        Text(pickLocalizedText('合计', 'Total')).layoutWeight(1).font(getSettingsTypography().itemTitle)
          .fontColor(getAppUiState().themeTextPrimary)
        Text(this.trend.series.reduce((sum: number, series: UsageTrendSeries): number =>
          sum + (series.values[this.selected] ?? 0), 0).toLocaleString('en-US'))
          .font(getSettingsTypography().itemTitle).fontFeature('tnum').fontColor(getAppUiState().themeTextPrimary)
      }.width('100%').accessibilityGroup(true)
    }.width('100%').padding(16)
  }

  private popupOptions(): CustomPopupOptions {
    const app = getAppUiState()
    const options: CustomPopupOptions = {
      builder: (): void => { this.Details() },
      width: Math.min(288, Math.max(1, (app.windowWidthVp || 360) - 24)),
      placement: Placement.Top, targetSpace: 4, radius: 18, autoCancel: true, focusable: true,
      systemMaterial: this.popupMaterial,
      onStateChange: (state): void => { if (!state.isVisible) this.selected = -1 }
    }
    if (!shouldUseWrappedMaterial()) {
      options.popupColor = Color.Transparent
      options.backgroundBlurStyle = BlurStyle.COMPONENT_THICK
      options.shadow = getBlurBottomShadow()
    }
    return options
  }

  @Builder
  private Plot() {
    Row() {
      Stack({ alignContent: Alignment.TopStart }) {
        ForEach(this.ticks, (tick: number) => {
          Text(formatTokenCount(tick))
            .fontSize(10).minFontSize(8).maxFontSize(10).maxLines(1).fontFeature('tnum')
            .fontColor(getAppUiState().themeTextSecondary)
            .width(AXIS_WIDTH - 2).height(16).position({ x: 0, y: this.y(tick) - 8 })
        }, (tick: number): string => tick.toString())
      }.width(AXIS_WIDTH).height(CHART_HEIGHT)
      Stack({ alignContent: Alignment.TopStart }) {
        ForEach(this.ticks, (tick: number) => {
          Divider().color(getAppUiState().themeDivider).width('100%').position({ x: 0, y: this.y(tick) })
        }, (tick: number): string => tick.toString())
        if (this.plotWidth > 2 * PLOT_INSET) {
          if (this.selected >= 0) {
            Divider().vertical(true).color(getAppUiState().themeTextTertiary)
              .height(CHART_HEIGHT - 2 * PLOT_INSET).position({ x: this.x(this.selected), y: PLOT_INSET })
          }
          ForEach(this.trend.series, (series: UsageTrendSeries, index: number) => {
            if (series.values.length > 1) {
              Path({ width: this.plotWidth, height: CHART_HEIGHT }).commands(this.curveCommands(series))
                .fill(Color.Transparent).stroke(this.color(index)).strokeWidth(2).antiAlias(true)
            }
            if (this.selected >= 0 || series.values.length === 1) {
              Circle({ width: 8, height: 8 }).fill(this.color(index)).stroke(getAppUiState().themeSurface).strokeWidth(1.5)
                .position({ x: this.x(Math.max(0, this.selected)) - 4, y: this.y(series.values[Math.max(0, this.selected)]) - 4 })
            }
          }, (series: UsageTrendSeries): string => this.seriesKey(series))
          Row().width(1).height(1).position({ x: this.x(Math.max(0, this.selected)), y: PLOT_INSET })
            .bindPopup(this.active && this.selected >= 0, this.popupOptions())
        }
      }
      .layoutWeight(1).height(CHART_HEIGHT)
      .onSizeChange((_previous: SizeOptions, size: SizeOptions): void => { this.plotWidth = Number(size.width) })
      .focusable(true).accessibilityGroup(true)
      .accessibilityText(pickLocalizedText('查看趋势明细', 'View trend details'))
      .onClick((event: ClickEvent): void => { this.selectAt(event.x) })
    }.width('100%')
    Row() {
      Text(this.axisDate(0)).layoutWeight(1).textAlign(this.trend.dates.length === 1 ? TextAlign.Center : TextAlign.Start)
        .fontSize(11).fontColor(getAppUiState().themeTextSecondary)
      if (this.trend.dates.length > 2) {
        Text(this.axisDate(Math.floor((this.trend.dates.length - 1) / 2))).layoutWeight(1).textAlign(TextAlign.Center)
          .fontSize(11).fontColor(getAppUiState().themeTextSecondary)
      }
      if (this.trend.dates.length > 1) {
        Text(this.axisDate(this.trend.dates.length - 1)).layoutWeight(1).textAlign(TextAlign.End)
          .fontSize(11).fontColor(getAppUiState().themeTextSecondary)
      }
    }.width('100%').padding({ left: AXIS_WIDTH })
  }

  @Builder
  private Legend() {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.trend.series, (series: UsageTrendSeries, index: number) => {
        Row({ space: 5 }) {
          this.Dot(index)
          Text(this.nameOf(series)).flexShrink(1).font(getSettingsTypography().subtitle)
            .fontColor(getAppUiState().themeTextSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.constraintSize({ maxWidth: '100%' }).padding({ right: 12, top: 5 }).accessibilityGroup(true)
      }, (series: UsageTrendSeries): string => this.seriesKey(series))
    }.width('100%').margin({ top: 6 })
  }

  build() {
    ImmersiveListSurface({ isImmersive: true }) {
      Column() {
        this.Header()
        if (this.trend.total > 0) {
          this.Plot()
          this.Legend()
        } else {
          Text(this.messages ? pickLocalizedText('这段时间没有 AI 回复。', 'No AI replies in this period.') :
            pickLocalizedText('这段时间没有工具调用记录。', 'No recorded tool calls in this period.'))
            .width('100%').font(getSettingsTypography().subtitle).fontColor(getAppUiState().themeTextSecondary)
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(16)
    }
  }
}
