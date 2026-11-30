import { getAppUiState } from '../../state/AppUiState'
import { ContextTokenCategory, ContextTokenSegment, ContextWindowState } from '../../utils/ContextWindowUtils'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { getSettingsSheetContentMaxHeight } from '../../utils/SettingsPageLayoutHelper'
import { ImmersiveSheetHeader } from '../ImmersiveSheetHeader'
import { getSettingsTypography } from '../settings/SettingsTypography'

interface CategoryStyle {
  zh: string
  en: string
  light: string
  dark: string
}

const CATEGORY_STYLES: Record<string, CategoryStyle> = {
  'messages': { zh: '消息', en: 'Messages', light: '#3285CC', dark: '#65B3FF' },
  'systemTools': { zh: '内置工具', en: 'Built-in tools', light: '#CA6126', dark: '#FF985C' },
  'mcpTools': { zh: 'MCP 工具', en: 'MCP tools', light: '#078A79', dark: '#38C9AA' },
  'systemPrompt': { zh: '系统提示词', en: 'System prompt', light: '#B7820C', dark: '#E5B348' },
  'skills': { zh: '技能', en: 'Skills', light: '#8174A0', dark: '#B6A6D2' },
  'other': { zh: '未分类', en: 'Unclassified', light: '#777D86', dark: '#A1A6AE' }
}

function compactCount(tokens: number): string {
  if (tokens < 1000) return tokens.toString()
  const thousands = Math.round(tokens / 100) / 10
  return thousands < 1000 ? `${thousands}K` : `${Math.round(tokens / 100000) / 10}M`
}

@ComponentV2
export struct ContextWindowDialog {
  @Require @Param state: ContextWindowState
  @Event onClose: () => void = () => {}

  @Computed
  private get segments(): ContextTokenSegment[] {
    const usage = this.state.usage
    return usage.breakdown.segmentsFor(usage.usedTokens)
  }

  private colorOf(category: ContextTokenCategory): string {
    const style = CATEGORY_STYLES[category]
    return getAppUiState().isDarkMode ? style.dark : style.light
  }

  private shareOf(tokens: number): string {
    const share = tokens * 100 / this.state.usage.limitTokens
    return share < 0.1 ? '<0.1%' : `${Math.round(share * 10) / 10}%`
  }

  private usageColor(): ResourceColor {
    if (this.state.usage.percent >= 100) return $r('app.color.status_error')
    return this.state.usage.overThreshold ? $r('app.color.status_warning') : getAppUiState().themePrimary
  }

  @Builder
  private UsageBar() {
    Row() {
      ForEach(this.segments, (part: ContextTokenSegment) => {
        Row().height('100%').layoutWeight(part.tokens).backgroundColor(this.colorOf(part.category))
      }, (part: ContextTokenSegment): string => `${part.category}-${part.tokens}`)
      if (this.state.usage.remainingTokens > 0) {
        Row().height('100%').layoutWeight(this.state.usage.remainingTokens)
      }
    }
    .width('100%').height(7).borderRadius(4).clip(true)
    .backgroundColor(getAppUiState().isDarkMode ? '#26FFFFFF' : '#16000000')
    .accessibilityLevel('no')
  }

  @Builder
  private BreakdownRow(part: ContextTokenSegment) {
    Row({ space: 8 }) {
      Row().width(10).height(10).borderRadius(3).backgroundColor(this.colorOf(part.category))
      Text(pickLocalizedText(CATEGORY_STYLES[part.category].zh, CATEGORY_STYLES[part.category].en))
        .fontSize(15).fontColor(getAppUiState().themeTextPrimary).layoutWeight(1)
      Text(compactCount(part.tokens))
        .fontSize(14).fontFeature('tnum').fontColor(getAppUiState().themeTextSecondary).textAlign(TextAlign.End)
        .accessibilityText(`${part.tokens.toLocaleString()} Token`)
      Text(this.shareOf(part.tokens))
        .fontSize(14).fontFeature('tnum').fontColor(getAppUiState().themeTextPrimary).textAlign(TextAlign.End)
        .constraintSize({ minWidth: 56 })
    }
    .width('100%').constraintSize({ minHeight: 30 }).accessibilityGroup(true)
  }

  build() {
    Column() {
      ImmersiveSheetHeader({
        title: pickLocalizedText('上下文窗口', 'Context window'),
        titleFont: getSettingsTypography().pageTitle,
        onLeadingClick: (): void => this.onClose()
      })
      Scroll() {
        Column({ space: 12 }) {
          if (this.state.usage.resolved) {
            Row({ space: 12 }) {
              Text(pickLocalizedText(`已用 ${this.state.usage.percent}%`, `${this.state.usage.percent}% used`))
                .fontSize(20).fontWeight(FontWeight.Medium).fontFeature('tnum').fontColor(this.usageColor())
                .layoutWeight(1)
              Text(`${compactCount(this.state.usage.usedTokens)} / ${compactCount(this.state.usage.limitTokens)}`)
                .fontSize(16).fontFeature('tnum').fontColor(getAppUiState().themeTextSecondary)
                .accessibilityText(pickLocalizedText(
                  `已用 ${this.state.usage.usedTokens} Token，输入上限 ${this.state.usage.limitTokens} Token`,
                  `${this.state.usage.usedTokens} tokens used out of ${this.state.usage.limitTokens}`
                ))
            }
            .width('100%').alignItems(VerticalAlign.Center)
            this.UsageBar()
            if (this.segments.length > 0) {
              Column({ space: 2 }) {
                Row({ space: 8 }) {
                  Text(pickLocalizedText('类别', 'Category')).layoutWeight(1)
                    .font(getSettingsTypography().subtitle).fontColor(getAppUiState().themeTextSecondary)
                  Text(pickLocalizedText('估算 Token', 'Est. tokens'))
                    .font(getSettingsTypography().subtitle).fontColor(getAppUiState().themeTextSecondary)
                  Text(pickLocalizedText('占窗口', 'Window %')).constraintSize({ minWidth: 56 }).textAlign(TextAlign.End)
                    .font(getSettingsTypography().subtitle).fontColor(getAppUiState().themeTextSecondary)
                }.width('100%').margin({ bottom: 3 })
                ForEach(this.segments, (part: ContextTokenSegment) => {
                  this.BreakdownRow(part)
                }, (part: ContextTokenSegment): string => `${part.category}-${part.tokens}`)
              }.width('100%')
            }
          } else {
            Text(pickLocalizedText('用量暂不可用', 'Usage unavailable'))
              .font(getSettingsTypography().itemTitle)
              .fontColor(getAppUiState().themeTextSecondary)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 22, right: 22, top: 4, bottom: 22 })
      }
      .width('100%')
      .constraintSize({ maxHeight: getSettingsSheetContentMaxHeight(getAppUiState().windowHeightVp) })
      .scrollBar(BarState.Auto)
    }
    .width('100%')
  }
}
