import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { formatLocalizedCount, pickLocalizedText } from '../utils/LocalizedTextUtils'
import { formatBillingAmount } from '../utils/ModelBillingUtils'
import { DailyUsageActivity, UsageActivityCost } from '../utils/UsageActivityUtils'
import { getSettingsTypography } from './settings/SettingsTypography'

@ComponentV2
export struct UsageDayDetails {
  @Require @Param day: DailyUsageActivity

  private get maxHeight(): number {
    const height = getAppUiState().windowHeightVp
    return height > 0 ? Math.min(420, Math.max(100, height / 2 - 32)) : 360
  }

  private get dividerColor(): string {
    return withColorAlpha(getAppUiState().themePrimary, '50')
  }

  private formatTokens(count: number): string {
    return this.day.messageCount > 0 && this.day.totalTokens === 0 ? '—' : count.toLocaleString('en-US')
  }

  @Builder
  private SectionLabel(icon: Resource, title: string) {
    Row({ space: 6 }) {
      SymbolGlyph(icon)
        .fontSize(15)
        .fontColor([getAppUiState().themePrimary])
        .accessibilityLevel('no')
      Text(title)
        .font(getSettingsTypography().fieldLabel)
        .fontColor(getAppUiState().themeTextSecondary)
        .maxLines(2)
    }
  }

  @Builder
  private TokenCell(icon: Resource, title: string, count: number) {
    Column({ space: 3 }) {
      this.SectionLabel(icon, title)
      Text(this.formatTokens(count))
        .width('100%').maxLines(1)
        .fontSize(17).minFontSize(10).maxFontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontFeature('tnum')
        .fontColor(getAppUiState().themeTextPrimary)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .accessibilityGroup(true)
  }

  @Builder
  private CostSection() {
    Column({ space: 7 }) {
      this.SectionLabel($r('sys.symbol.creditcard'), pickLocalizedText('预估费用', 'Estimated cost'))
      if (this.day.messageCount === 0) {
        Text(pickLocalizedText('当日没有 AI 回复，预估费用为 0。', 'No AI replies. Estimated cost is 0.'))
          .font(getSettingsTypography().subtitle)
          .fontColor(getAppUiState().themeTextSecondary)
      } else {
        ForEach(this.day.costs, (cost: UsageActivityCost) => {
          Row({ space: 10 }) {
            Text(cost.currency)
              .font(getSettingsTypography().fieldLabel)
              .fontColor(getAppUiState().themeTextPrimary)
            Text(formatBillingAmount(cost.currency, cost.estimatedCost))
              .layoutWeight(1)
              .textAlign(TextAlign.End)
              .fontSize(16).minFontSize(11).maxFontSize(16)
              .maxLines(2)
              .fontWeight(FontWeight.Medium)
              .fontFeature('tnum')
              .fontColor(getAppUiState().themeTextPrimary)
          }
          .width('100%')
          .accessibilityGroup(true)
        }, (cost: UsageActivityCost): string => cost.currency)
        if (this.day.unpricedMessageCount > 0) {
          Text(formatLocalizedCount(this.day.unpricedMessageCount, '条回复没有计费记录',
            'reply without pricing data', 'replies without pricing data'))
            .font(getSettingsTypography().subtitle)
            .fontColor(getAppUiState().themeTextSecondary)
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.calendar'))
              .fontSize(17).fontColor([getAppUiState().themePrimary]).accessibilityLevel('no')
            Text(this.day.dayKey)
              .font(getSettingsTypography().sectionTitle)
              .fontFeature('tnum')
              .fontColor(getAppUiState().themeTextPrimary)
          }
          Text(formatLocalizedCount(this.day.messageCount, '条 AI 回复', 'AI reply', 'AI replies'))
            .font(getSettingsTypography().subtitle)
            .fontColor(getAppUiState().themeTextSecondary)
        }
        .width('100%')
        .accessibilityGroup(true)

        Divider().color(this.dividerColor)
        Column({ space: 8 }) {
          this.SectionLabel($r('sys.symbol.opticaldisc'), pickLocalizedText('Token 总计', 'Total tokens'))
          Text(this.formatTokens(this.day.totalTokens))
            .width('100%').maxLines(1)
            .fontSize(28).minFontSize(16).maxFontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontFeature('tnum')
            .fontColor(getAppUiState().themePrimary)

          Row({ space: 12 }) {
            this.TokenCell($r('sys.symbol.arrow_down'), pickLocalizedText('输入', 'Input'), this.day.inputTokens)
            Divider().vertical(true).height(32).color(this.dividerColor)
            this.TokenCell($r('sys.symbol.arrow_up'), pickLocalizedText('输出', 'Output'), this.day.outputTokens)
          }.width('100%')
          if (this.day.messageCount > 0 && this.day.totalTokens === 0) {
            Text(pickLocalizedText('当日回复未记录 Token 用量。', 'Token usage was not recorded for these replies.'))
              .font(getSettingsTypography().subtitle)
              .fontColor(getAppUiState().themeTextSecondary)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        Divider().color(this.dividerColor)
        this.CostSection()
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(16)
    }
    .width('100%')
    .constraintSize({ maxHeight: this.maxHeight })
    .scrollBar(BarState.Auto)
  }
}
