import {
  CONVERSATION_ICON_CATEGORIES,
  getConversationIconDisplayLabel,
  resolveConversationIconKey
} from '../config/ConversationIconConfig'
import { getAppUiState } from '../state/AppUiState'
import { formatSessionTitleForDisplay } from '../utils/ChatSessionDisplayHelper'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { ConversationIcon } from './ConversationIcon'
import { HdsSheetContainer } from './HdsSheetContainer'
import { getSettingsTypography } from './settings/SettingsTypography'

@ComponentV2
export struct ConversationIconPickerSheet {
  @Param sessionTitle: string = ''
  @Param initialIconCategory: string = ''
  @Event onConfirm: (iconCategory: string) => void = (_iconCategory: string): void => {}
  @Event onClose: () => void = (): void => {}

  @Local private selectedCategory: string = 'chat'

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get personalizedIconsEnabled(): boolean {
    return getAppUiState().personalizedConversationIconsEnabled
  }

  private get columnCount(): number {
    return getAppUiState().windowWidthVp >= 720 ? 6 : 4
  }

  aboutToAppear(): void {
    this.selectedCategory = resolveConversationIconKey(this.initialIconCategory)
  }

  @Monitor('initialIconCategory')
  private onInitialCategoryChanged(): void {
    this.selectedCategory = resolveConversationIconKey(this.initialIconCategory)
  }

  private getGridRows(): string[][] {
    const cols = this.columnCount
    const rows: string[][] = []
    for (let i = 0; i < CONVERSATION_ICON_CATEGORIES.length; i += cols) {
      rows.push(CONVERSATION_ICON_CATEGORIES.slice(i, i + cols))
    }
    return rows
  }

  @Builder
  private IconCell(category: string) {
    Column({ space: 6 }) {
      ConversationIcon({
        iconCategory: category,
        iconSize: 38,
        animated: false,
        forceShowPersonalized: true
      })

      Text(getConversationIconDisplayLabel(category))
        .fontSize(11.5)
        .lineHeight(15)
        .fontWeight(this.selectedCategory === category ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.selectedCategory === category ? this.themePrimary : getAppUiState().themeTextSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height(78)
    .padding({ top: 8, bottom: 8, left: 4, right: 4 })
    .borderRadius(14)
    .backgroundColor(this.selectedCategory === category
      ? withColorAlpha(this.themePrimary, this.isDarkMode ? '28' : '16')
      : Color.Transparent)
    .border({
      width: 1.5,
      color: this.selectedCategory === category ? this.themePrimary : Color.Transparent
    })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .onClick((): void => {
      this.selectedCategory = category
    })
  }

  build() {
    HdsSheetContainer({
      title: pickLocalizedText('自定义对话图标', 'Customize Icon'),
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      showTrailing: true,
      trailingColor: this.themePrimary,
      fillHeight: true,
      onBack: (): void => { this.onClose() },
      onTrailingClick: (): void => { this.onConfirm(this.selectedCategory) }
    }) {
      Column({ space: 14 }) {
        // 顶部实时预览区（点击不同分类立即播放该图标动效一次）
        Row({ space: 12 }) {
          ConversationIcon({
            iconCategory: this.selectedCategory,
            iconSize: 44,
            animated: true,
            forceShowPersonalized: true,
            syncWithListPlayEpoch: false
          })

          Column({ space: 3 }) {
            Text(formatSessionTitleForDisplay(this.sessionTitle))
              .fontSize(15)
              .lineHeight(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(getAppUiState().themeTextPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Text(pickLocalizedText(
              `当前选择：${getConversationIconDisplayLabel(this.selectedCategory)}`,
              `Selected: ${getConversationIconDisplayLabel(this.selectedCategory)}`
            ))
              .fontSize(12.5)
              .lineHeight(18)
              .fontColor($r('app.color.text_caption'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .borderRadius(16)
        .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '1E' : '10'))
        .alignItems(VerticalAlign.Center)

        if (!this.personalizedIconsEnabled) {
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
              .fontSize(14)
              .fontColor([$r('app.color.status_warning')])

            Text(pickLocalizedText(
              '当前已关闭“个性化对话图标”，保存后会记录该图标，重新开启开关后立即生效。',
              'Personalized conversation icons are currently off. Your choice will be saved and shown once enabled in Appearance.'
            ))
              .fontSize(12)
              .lineHeight(17)
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .borderRadius(12)
          .backgroundColor(withColorAlpha('#F59E0B', '18'))
          .alignItems(VerticalAlign.Center)
        }

        Scroll() {
          Column({ space: 8 }) {
            ForEach(this.getGridRows(), (row: string[], rowIndex: number) => {
              Row({ space: 8 }) {
                ForEach(row, (category: string) => {
                  this.IconCell(category)
                }, (category: string) => category)
              }
              .width('100%')
            }, (_row: string[], rowIndex: number) => `icon_row_${rowIndex}_${this.columnCount}`)
          }
          .width('100%')
          .padding({ bottom: 16 })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 12 })
      .alignItems(HorizontalAlign.Start)
    }
  }
}
