import { ImmersiveListSurface } from './ImmersiveListSurface'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'
import { UsageActivityCard } from './UsageActivityCard'
import { UsageTrendCard } from './UsageTrendCard'
import { SettingsSectionHeading } from './settings/SettingsSectionHeading'
import { getSettingsTypography, SETTINGS_SUBTITLE_LINE_HEIGHT } from './settings/SettingsTypography'
import { getAppUiState } from '../state/AppUiState'
import { getDatabaseService, ModelUsageRankingItem, UsageBillingSummary, UsageRangeReport } from '../services/DatabaseService'
import { formatBillingAmount } from '../utils/ModelBillingUtils'
import { formatTokenCount } from '../utils/ContextWindowUtils'
import { formatLocalizedCount, pickLocalizedText } from '../utils/LocalizedTextUtils'
import { getUsageActivityDayKey, getUsageActivityPeriod, UsageActivityPeriod, UsageRange } from '../utils/UsageActivityUtils'

export const USAGE_CONTENT_HORIZONTAL_INSET: number = 16
const COLLAPSED_RANKING_COUNT = 5

@ObservedV2
export class UsagePeriod {
  readonly range: UsageRange
  readonly startMs: number
  readonly asOfMs: number
  readonly calendar: UsageActivityPeriod
  @Trace report: UsageRangeReport | null = null
  @Trace failed: boolean = false
  private loading: boolean = false

  constructor(range: UsageRange, asOfMs: number) {
    this.range = range
    this.asOfMs = asOfMs
    this.calendar = getUsageActivityPeriod(asOfMs, range)
    this.startMs = range === UsageRange.ALL ? 0 : this.calendar.startMs
  }

  async load(retry: boolean = false): Promise<void> {
    if (this.loading || this.report !== null || (this.failed && !retry)) return
    this.loading = true
    this.failed = false
    try {
      this.report = await getDatabaseService().getUsageRangeReport(this.startMs, this.asOfMs + 1, this.calendar.startMs)
    } catch (error) {
      this.failed = true
      console.error('UsageStatsPage', `Failed to load usage for ${this.range}: ${String(error)}`)
    } finally {
      this.loading = false
    }
  }
}

@ComponentV2
export struct UsageRangePanel {
  @Require @Param period: UsagePeriod
  @Param active: boolean = false
  @Require @Param maxWidth: number
  @Param topInset: number = 0
  @Param bottomInset: number = 0
  @Param byAssistant: boolean = false
  @Event onGroupChange: (byAssistant: boolean) => void = () => {}
  @Event onCalendarTouch: (touching: boolean) => void = () => {}
  @Local private rankingExpanded: boolean = false

  private get title(): string {
    if (this.period.range === UsageRange.WEEK) return pickLocalizedText('最近一周的消息', 'Messages in the past week')
    if (this.period.range === UsageRange.MONTH) return pickLocalizedText('最近一月的消息', 'Messages in the past month')
    return pickLocalizedText('累计消息', 'All-time messages')
  }

  private get dateCaption(): string {
    const end = getUsageActivityDayKey(this.period.asOfMs)
    return this.period.range === UsageRange.ALL ? pickLocalizedText(`截至 ${end}`, `Through ${end}`) :
      `${getUsageActivityDayKey(this.period.startMs)} — ${end}`
  }

  @Computed
  private get visibleRanking(): ModelUsageRankingItem[] {
    const items = this.period.report?.ranking ?? []
    return this.rankingExpanded ? items : items.slice(0, COLLAPSED_RANKING_COUNT)
  }

  private getRankingPercent(count: number): number {
    const highest = this.period.report?.ranking[0]?.count ?? 0
    if (!Number.isFinite(count) || !Number.isFinite(highest) || highest <= 0) return 0
    return Math.min(100, Math.max(0, count / highest * 100))
  }

  @Builder
  private Metric(label: ResourceStr, value: number) {
    Column({ space: 3 }) {
      Text(value.toLocaleString('en-US'))
        .fontSize(21)
        .minFontSize(12)
        .maxFontSize(21)
        .maxLines(1)
        .fontWeight(FontWeight.Medium)
        .fontFeature('tnum')
        .fontColor(getAppUiState().themeTextPrimary)
        .width('100%')
      Text(label)
        .font(getSettingsTypography().subtitle)
        .fontColor(getAppUiState().themeTextSecondary)
        .maxLines(2)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .accessibilityGroup(true)
  }

  @Builder
  private OverviewCard() {
    ImmersiveListSurface({ isImmersive: true }) {
      Column({ space: 6 }) {
        Row({ space: 7 }) {
          SymbolGlyph($r('sys.symbol.ellipsis_message'))
            .fontSize(17)
            .fontColor([getAppUiState().themePrimary])
            .accessibilityLevel('no')
          Text(this.title)
            .layoutWeight(1)
            .font(getSettingsTypography().sectionTitle)
            .fontColor(getAppUiState().themeTextPrimary)
        }.width('100%')
        if (this.period.report !== null) {
          Text(this.period.report.overview.messageCount.toLocaleString('en-US'))
            .width('100%')
            .fontSize(38)
            .minFontSize(20)
            .maxFontSize(38)
            .maxLines(1)
            .fontWeight(FontWeight.Bold)
            .fontFeature('tnum')
            .fontColor(getAppUiState().themePrimary)
        }
        Text(this.dateCaption)
          .font(getSettingsTypography().subtitle)
          .fontColor(getAppUiState().themeTextSecondary)
          .fontFeature('tnum')

        if (this.period.report !== null) {
          Divider().color(getAppUiState().themeDivider).margin({ top: 6, bottom: 6 })
          Row({ space: 12 }) {
            this.Metric($r('app.string.usage_stats_metric_sessions'), this.period.report.overview.sessionCount)
            this.Metric($r('app.string.usage_stats_metric_models'), this.period.report.overview.distinctModelCount)
            this.Metric($r('app.string.usage_stats_metric_active_days'), this.period.report.overview.activeDayCount)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(18)
    }
  }

  @Builder
  private RankingRow(item: ModelUsageRankingItem, rank: number) {
    Row({ space: 10 }) {
      Text(rank.toString())
        .width(24)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontFeature('tnum')
        .fontColor(rank <= 3 ? getAppUiState().themePrimary : getAppUiState().themeTextSecondary)
        .textAlign(TextAlign.Center)

      Column({ space: 7 }) {
        Row({ space: 8 }) {
          Text(item.modelName || item.modelId || '—')
            .layoutWeight(1)
            .font(getSettingsTypography().itemTitle)
            .fontColor(getAppUiState().themeTextPrimary)
            .maxLines(2)
            .wordBreak(WordBreak.BREAK_WORD)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(item.count.toLocaleString('en-US'))
            .constraintSize({ maxWidth: '45%' })
            .maxLines(1)
            .textAlign(TextAlign.End)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontSize(14)
            .minFontSize(10)
            .maxFontSize(14)
            .fontFeature('tnum')
            .fontWeight(FontWeight.Medium)
            .fontColor(getAppUiState().themeTextPrimary)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Progress({ value: this.getRankingPercent(item.count), total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(5)
          .style({ strokeWidth: 5, enableSmoothEffect: true })
          .color(getAppUiState().themePrimary)
          .backgroundColor(getAppUiState().themePrimaryLight)
          .accessibilityLevel('no')
      }
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Top)
    .accessibilityGroup(true)
    .accessibilityText(`${rank}. ${item.modelName || item.modelId} · ${formatLocalizedCount(item.count, '条回复', 'reply', 'replies')}`)
  }

  @Builder
  private RankingSection() {
    Column() {
      SettingsSectionHeading({ title: $r('app.string.usage_stats_ranking_title'),
        subtitle: $r('app.string.usage_stats_ranking_subtitle') })
      ImmersiveListSurface({ isImmersive: true }) {
        Column() {
          ForEach(this.visibleRanking, (item: ModelUsageRankingItem, index: number) => {
            this.RankingRow(item, index + 1)
          }, (item: ModelUsageRankingItem): string => item.modelName)
          if ((this.period.report?.ranking.length ?? 0) > COLLAPSED_RANKING_COUNT) {
            Divider().color(getAppUiState().themeDivider)
            Button({ type: ButtonType.Normal }) {
              Row({ space: 6 }) {
                Text(this.rankingExpanded ? pickLocalizedText('收起排行', 'Show fewer models') :
                  pickLocalizedText(`展开前 ${this.period.report?.ranking.length} 名`,
                    `Show top ${this.period.report?.ranking.length}`))
                  .font(getSettingsTypography().fieldLabel)
                  .fontColor(getAppUiState().themePrimary)
                SymbolGlyph(this.rankingExpanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
                  .fontSize(12)
                  .fontColor([getAppUiState().themePrimary])
              }
            }
            .width('100%')
            .constraintSize({ minHeight: 40 })
            .backgroundColor(Color.Transparent)
            .onClick((): void => { this.rankingExpanded = !this.rankingExpanded })
          }
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 4, bottom: 4 })
      }
    }.width('100%')
  }

  @Builder
  private BillingTokens(label: string, tokens: number) {
    Column({ space: 3 }) {
      Text(label)
        .font(getSettingsTypography().subtitle)
        .fontColor(getAppUiState().themeTextSecondary)
      Text(formatTokenCount(tokens))
        .font(getSettingsTypography().itemTitle)
        .fontFeature('tnum')
        .fontColor(getAppUiState().themeTextPrimary)
        .maxLines(2)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .accessibilityText(`${label} ${tokens.toLocaleString('en-US')}`)
    .accessibilityGroup(true)
  }

  @Builder
  private BillingRow(item: UsageBillingSummary) {
    Column({ space: 8 }) {
      Text(formatBillingAmount(item.currency, item.estimatedCost))
        .width('100%')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontFeature('tnum')
        .fontColor(getAppUiState().themeTextPrimary)
        .wordBreak(WordBreak.BREAK_WORD)
      Text(`${item.currency} · ${formatLocalizedCount(item.messageCount, '条计费消息', 'billed reply', 'billed replies')}`)
        .font(getSettingsTypography().subtitle)
        .fontColor(getAppUiState().themeTextSecondary)
      Row({ space: 12 }) {
        this.BillingTokens(pickLocalizedText('输入 Token', 'Input tokens'), item.inputTokens)
        this.BillingTokens(pickLocalizedText('输出 Token', 'Output tokens'), item.outputTokens)
      }.width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 12, bottom: 12 })
  }

  @Builder
  private BillingSection() {
    Column() {
      SettingsSectionHeading({ title: $r('app.string.usage_stats_billing_title'),
        subtitle: $r('app.string.usage_stats_billing_subtitle') })
      ImmersiveListSurface({ isImmersive: true }) {
        Column() {
          if ((this.period.report?.billing.length ?? 0) === 0) {
            Text($r('app.string.usage_stats_billing_empty'))
              .width('100%')
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor(getAppUiState().themeTextSecondary)
              .padding({ top: 12, bottom: 12 })
          } else {
            ForEach(this.period.report?.billing, (item: UsageBillingSummary, index: number) => {
              if (index > 0) { Divider().color(getAppUiState().themeDivider) }
              this.BillingRow(item)
            }, (item: UsageBillingSummary): string => item.currency)
          }
        }.width('100%').padding({ left: 16, right: 16, top: 4, bottom: 4 })
      }
    }.width('100%')
  }

  @Builder
  private LoadState() {
    Column({ space: 10 }) {
      if (this.period.failed) {
        Text(pickLocalizedText('未能读取这段时间的统计', 'Could not load usage for this period'))
          .font(getSettingsTypography().itemTitle)
          .fontColor(getAppUiState().themeTextPrimary)
        InteractiveMaterialButton({
          surfaceWidth: 88, surfaceHeight: 36, accessibilityLabel: pickLocalizedText('重试', 'Retry'),
          onActivate: (): void => { this.period.load(true) }
        }) {
          Text(pickLocalizedText('重试', 'Retry'))
            .font(getSettingsTypography().fieldLabel)
            .fontColor(getAppUiState().themePrimary)
        }
      } else {
        LoadingProgress().width(24).height(24).color(getAppUiState().themePrimary)
          .accessibilityText($r('app.string.loading'))
      }
    }.width('100%').padding(24)
  }

  build() {
    Scroll() {
      Column({ space: 20 }) {
        this.OverviewCard()
        if (this.period.report === null) {
          this.LoadState()
        } else {
          if (this.period.report.overview.messageCount === 0 && this.period.report.overview.sessionCount === 0) {
            Text(pickLocalizedText('这段时间没有会话或消息。', 'No conversations or messages in this period.'))
              .width('100%')
              .font(getSettingsTypography().itemTitle)
              .fontColor(getAppUiState().themeTextSecondary)
          }
          if (this.period.report.ranking.length > 0) {
            this.RankingSection()
          }
          UsageActivityCard({
            days: this.period.report.activity, startMs: this.period.calendar.startMs, endMs: this.period.calendar.endMs,
            range: this.period.range, active: this.active,
            onHeatmapTouchChanged: this.onCalendarTouch
          })
          UsageTrendCard({ trend: this.period.report.tools, active: this.active })
          UsageTrendCard({
            trend: this.byAssistant ? this.period.report.replies.byAssistant : this.period.report.replies.byModel,
            messages: true, active: this.active, byAssistant: this.byAssistant, onGroupChange: this.onGroupChange
          })
          if (this.period.report.overview.messageCount > 0) {
            this.BillingSection()
          }
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: this.maxWidth })
      .alignItems(HorizontalAlign.Start)
      .padding({ left: USAGE_CONTENT_HORIZONTAL_INSET, right: USAGE_CONTENT_HORIZONTAL_INSET,
        top: this.topInset, bottom: 24 + this.bottomInset })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .edgeEffect(EdgeEffect.Spring)
    .scrollBar(BarState.Off)
  }
}
