// 对话列表顶部置顶的 Ditto 未确认卡片项：使用 Ditto 专属日出/暮紫配色，点击直达 Ditto 桌面，确认后自动消失。
import { DittoCard, DittoMood } from '../../models/DittoModels'
import { getAppUiState } from '../../state/AppUiState'
import { VisualEffectsMode } from '../../models/ThemeColors'
import { isChineseAppLanguage } from '../../utils/LocalizedTextUtils'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../ImmersiveListSurface'
import { DittoAvatar } from './DittoAvatar'
import {
  DITTO_BODY_FONT,
  DITTO_DAWN,
  DITTO_HEADING_FONT,
  DITTO_PINK,
  DITTO_PLUM,
  ensureDittoFonts,
  formatDittoRelativeTime,
  getDittoCardKindLabel,
  stripDittoMarkdown
} from './DittoTheme'

@ComponentV2
export struct DittoPinnedCardRow {
  @Require @Param card: DittoCard
  @Param compact: boolean = false
  @Event onOpenCard: (cardId: string) => void = (_cardId: string): void => {}

  aboutToAppear(): void {
    ensureDittoFonts()
  }

  private get zh(): boolean {
    return isChineseAppLanguage()
  }

  private get dark(): boolean {
    return getAppUiState().isDarkMode
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get previewText(): string {
    return stripDittoMarkdown(this.card.body)
  }

  @Builder
  private CardInner() {
    Row({ space: 10 }) {
      DittoAvatar({
        avatarSize: this.compact ? 30 : 36,
        mood: DittoMood.AWAKE,
        circle: false,
        animateOnAppear: false,
        blink: false
      })

      Column({ space: this.compact ? 2 : 4 }) {
        Row({ space: 6 }) {
          Text(stripDittoMarkdown(this.card.title))
            .fontFamily(DITTO_HEADING_FONT)
            .fontSize(this.compact ? 13 : 14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.dark ? '#F4F1FA' : DITTO_PLUM)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          Text(formatDittoRelativeTime(this.card.createdAt, this.zh))
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(this.compact ? 10 : 11)
            .fontColor(this.dark ? '#B9AECE' : '#7D6E99')
            .maxLines(1)
            .flexShrink(0)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 6 }) {
          Text(this.previewText !== '' ? this.previewText : getDittoCardKindLabel(this.card.kind, this.zh))
            .fontFamily(DITTO_BODY_FONT)
            .fontSize(this.compact ? 11.5 : 12)
            .fontColor(this.dark ? '#CDC5DF' : '#5B4E78')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (!this.compact) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(14)
          .fontColor([DITTO_PINK])
          .flexShrink(0)
      }
    }
    .width('100%')
    .padding(this.compact
      ? { left: 10, right: 10, top: 9, bottom: 9 }
      : { left: 12, right: 12, top: 10, bottom: 10 })
    .borderRadius(this.isManuscriptMode ? 0 : (this.compact ? 14 : LIST_MATERIAL_CARD_RADIUS))
    .linearGradient({
      angle: 135,
      colors: this.dark
        ? [['#302052', 0], ['#24173F', 0.62], [DITTO_PLUM, 1]]
        : [[DITTO_DAWN, 0], ['#FDEAF3', 0.62], ['#F3ECFF', 1]]
    })
    .border({
      width: this.isManuscriptMode ? { bottom: 0.8 } : 0.8,
      color: this.dark ? '#4DFF4F9A' : '#38FF4F9A'
    })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      if (this.compact) {
        this.CardInner()
      } else {
        ImmersiveListSurface({
          isImmersive: !this.isManuscriptMode,
          cornerRadius: LIST_MATERIAL_CARD_RADIUS
        }) {
          this.CardInner()
        }
      }
    }
    .width('100%')
    .onClick((): void => {
      this.onOpenCard(this.card.id)
    })
  }
}
