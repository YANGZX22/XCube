// Ditto 卡片详情弹窗：展示完整正文、引用来源与操作栏（展开深聊 / 确认 / 少推此类 / 放回桌面 / 删除）。
import { LengthMetrics } from '@kit.ArkUI'
import { DittoCapability, DittoCard, DittoCardStatus, DittoSource } from '../../models/DittoModels'
import { formatDittoDeliveryLabel } from '../../services/DittoService'
import { getAppUiState } from '../../state/AppUiState'
import { isChineseAppLanguage } from '../../utils/LocalizedTextUtils'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { ChatMarkdownRenderer } from '../ChatMarkdownRenderer'
import { HDS_SHEET_CONTENT_TOP_PADDING, HdsSheetContainer } from '../HdsSheetContainer'
import { DittoWideMaterialButton } from './DittoMaterialButtons'
import {
  DITTO_BODY_FONT,
  DITTO_HEADING_FONT,
  DITTO_PINK,
  DITTO_SHEET_TITLE_FONT,
  ensureDittoFonts,
  formatDittoClock,
  formatDittoRelativeTime,
  getDittoCapabilitySymbol,
  getDittoCardGlyph,
  getDittoCardKindLabel,
  getDittoGlyphHue,
  getDittoGlyphResource,
  getDittoGlyphTile,
  stripDittoMarkdown
} from './DittoTheme'

@ComponentV2
export struct DittoCardDetailSheet {
  @Param card: DittoCard | null = null
  @Param bottomInsetVp: number = 0
  @Event onClose: () => void = (): void => {}
  @Event onCopy: (card: DittoCard) => void = (_card: DittoCard): void => {}
  @Event onCopyPlainText: (text: string) => void = (_text: string): void => {}
  @Event onOpenInChat: (card: DittoCard) => void = (_card: DittoCard): void => {}
  @Event onConfirmDone: (card: DittoCard) => void = (_card: DittoCard): void => {}
  @Event onFewer: (card: DittoCard) => void = (_card: DittoCard): void => {}
  @Event onRestore: (card: DittoCard) => void = (_card: DittoCard): void => {}
  @Event onDelete: (card: DittoCard) => void = (_card: DittoCard): void => {}
  @Event onDeliverNow: (card: DittoCard) => void = (_card: DittoCard): void => {}
  @Event onOpenSource: (kind: string, ref: string, title: string) => void = (_k: string, _r: string, _t: string): void => {}

  aboutToAppear(): void {
    ensureDittoFonts()
  }

  private get zh(): boolean {
    return isChineseAppLanguage()
  }

  private get dark(): boolean {
    return getAppUiState().isDarkMode
  }

  private get cardBg(): string {
    return this.dark ? '#14FFFFFF' : '#D9FFFFFF'
  }

  private get cardBorder(): string {
    return this.dark ? '#1AFFFFFF' : '#121E1433'
  }

  private get tileBg(): string {
    return this.dark ? '#14FFFFFF' : '#0D1E1433'
  }

  private get dividerColor(): string {
    return this.dark ? '#1CFFFFFF' : '#121E1433'
  }

  private getStatusMeta(card: DittoCard): string {
    if (card.status === DittoCardStatus.SCHEDULED && card.deliverAt > 0) {
      return this.zh ?
        `预定推送 · ${formatDittoDeliveryLabel(card.deliverAt, true)} · 更新于 ${formatDittoClock(card.createdAt)}` :
        `Scheduled · ${formatDittoDeliveryLabel(card.deliverAt, false)} · Updated ${formatDittoClock(card.createdAt)}`
    }
    const clock = `${formatDittoRelativeTime(card.createdAt, this.zh)} · ${formatDittoClock(card.createdAt)}`
    if (card.status === DittoCardStatus.DONE) {
      return `${this.zh ? '已完成' : 'Done'} · ${clock}`
    }
    if (card.status === DittoCardStatus.DISMISSED) {
      return `${this.zh ? '已收起' : 'Dismissed'} · ${clock}`
    }
    return clock
  }

  private get primaryPinkTint(): string {
    return withColorAlpha(DITTO_PINK, this.dark ? '38' : '28')
  }

  private get primaryPinkTextColor(): string {
    return this.dark ? '#FF9AC6' : '#C41D63'
  }

  build() {
    HdsSheetContainer({
      title: this.card !== null ? getDittoCardKindLabel(this.card.kind, this.zh) : (this.zh ? '卡片详情' : 'Card'),
      titleFont: DITTO_SHEET_TITLE_FONT,
      titleColor: getAppUiState().themeTextPrimary,
      showBackButton: true,
      showTrailing: this.card !== null,
      trailingSymbol: $r('sys.symbol.rectangle_on_rectangle'),
      trailingColor: getAppUiState().themeTextPrimary,
      trailingLabel: this.zh ? '复制' : 'Copy',
      fillHeight: true,
      overlayTitleBar: true,
      onBack: (): void => this.onClose(),
      onTrailingClick: (): void => {
        if (this.card !== null) {
          this.onCopy(this.card)
        }
      }
    }) {
      if (this.card !== null) {
        Column({ space: 0 }) {
          List({ space: 14 }) {
            // 标题与正文卡片
            ListItem() {
              Column({ space: 14 }) {
                Row({ space: 12 }) {
                  Stack() {
                    Image(getDittoGlyphResource(getDittoCardGlyph(this.card.kind)))
                      .width(20)
                      .height(20)
                  }
                  .width(40)
                  .height(40)
                  .borderRadius(12)
                  .backgroundColor(getDittoGlyphTile(getDittoCardGlyph(this.card.kind), this.dark))

                  Column({ space: 3 }) {
                    Text(this.card.routineTitle)
                      .fontFamily(DITTO_BODY_FONT)
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(getDittoGlyphHue(getDittoCardGlyph(this.card.kind), this.dark))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(this.getStatusMeta(this.card))
                      .fontFamily(DITTO_BODY_FONT)
                      .fontSize(11.5)
                      .fontColor($r('app.color.text_secondary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)

                Text(stripDittoMarkdown(this.card.title))
                  .fontFamily(DITTO_HEADING_FONT)
                  .fontSize(19.5)
                  .lineHeight(27)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_primary'))
                  .width('100%')
                  .copyOption(CopyOptions.LocalDevice)

                Divider().color(this.dividerColor)

                ChatMarkdownRenderer({
                  useRichBlockMaterial: false,
                  content: this.card.body,
                  isInputEnded: true,
                  incrementalAnalysis: false,
                  chatFontSize: getAppUiState().chatFontSize > 0 ? getAppUiState().chatFontSize : 15,
                  textTypeface: DITTO_BODY_FONT,
                  compact: false,
                  latexFontSize: 15,
                  themeRenderKey: `ditto|${this.card.id}|${this.dark ? 'd' : 'l'}|${getAppUiState().themePrimary}|${DITTO_BODY_FONT}`,
                  onOpenLink: (title: string, url: string): void => {
                    this.onOpenSource(DittoCapability.WEB, url, title)
                  },
                  onCopyText: (text: string): void => {
                    this.onCopyPlainText(text)
                  },
                  onCopyCode: (code: string): void => {
                    this.onCopyPlainText(code)
                  }
                })
                  .width('100%')
              }
              .width('100%')
              .padding(16)
              .alignItems(HorizontalAlign.Start)
              .borderRadius(20)
              .backgroundColor(this.cardBg)
              .border({ width: 0.5, color: this.cardBorder })
            }
            .width('100%')
            .padding({ left: 16, right: 16 })

            // 参考来源
            if (this.card.sources.length > 0) {
              ListItem() {
                Column({ space: 10 }) {
                  Text(this.zh ? `参考来源 (${this.card.sources.length})` : `Sources (${this.card.sources.length})`)
                    .fontFamily(DITTO_HEADING_FONT)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_secondary'))

                  Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
                    ForEach(this.card.sources, (source: DittoSource) => {
                      Row({ space: 5 }) {
                        SymbolGlyph(getDittoCapabilitySymbol(source.kind))
                          .fontSize(12)
                          .fontColor([$r('app.color.text_secondary')])
                        Text(source.title)
                          .fontFamily(DITTO_BODY_FONT)
                          .fontSize(12)
                          .fontColor($r('app.color.text_primary'))
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .constraintSize({ maxWidth: 220 })
                      }
                      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                      .borderRadius(10)
                      .backgroundColor(this.tileBg)
                      .onClick((): void => this.onOpenSource(source.kind, source.ref, source.title))
                    }, (source: DittoSource, i: number) => `${i}_${source.ref}`)
                  }
                  .width('100%')
                }
                .width('100%')
                .padding(14)
                .alignItems(HorizontalAlign.Start)
                .borderRadius(20)
                .backgroundColor(this.cardBg)
                .border({ width: 0.5, color: this.cardBorder })
              }
              .width('100%')
              .padding({ left: 16, right: 16 })
            }
          }
          .width('100%')
          .layoutWeight(1)
          .clip(true)
          .contentStartOffset(HDS_SHEET_CONTENT_TOP_PADDING)
          .contentEndOffset(24)
          .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(36) })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)

          // 底部操作区独立于滚动视口之外，避免滚动简报时每帧重绘三枚沉浸光感按钮的实时背景模糊
          Column({ space: 10 }) {
            if (this.card.status === DittoCardStatus.NEW) {
              Row() {
                DittoWideMaterialButton({
                  label: this.zh ? '确认已读' : 'Confirm',
                  symbol: $r('sys.symbol.checkmark'),
                  surfaceHeight: 48,
                  fontSize: 15,
                  iconSize: 16,
                  materialColor: this.primaryPinkTint,
                  fallbackBackgroundColor: withColorAlpha(DITTO_PINK, this.dark ? '38' : '24'),
                  textColor: this.primaryPinkTextColor,
                  iconColor: this.primaryPinkTextColor,
                  onActivate: (): void => {
                    if (this.card !== null) {
                      this.onConfirmDone(this.card)
                    }
                  }
                })
                .layoutWeight(1)
              }
              .width('100%')
              .clip(false)

              Row({ space: 10 }) {
                DittoWideMaterialButton({
                  label: this.zh ? '展开深聊' : 'Open in chat',
                  symbol: $r('sys.symbol.message'),
                  surfaceHeight: 44,
                  fontSize: 13.5,
                  iconSize: 15,
                  materialColor: Color.Transparent,
                  fallbackBackgroundColor: this.tileBg,
                  textColor: $r('app.color.text_primary'),
                  onActivate: (): void => {
                    if (this.card !== null) {
                      this.onOpenInChat(this.card)
                    }
                  }
                })
                .layoutWeight(1)

                DittoWideMaterialButton({
                  label: this.zh ? '少推此类' : 'Fewer like this',
                  symbol: $r('sys.symbol.minus_circle'),
                  surfaceHeight: 44,
                  fontSize: 13.5,
                  iconSize: 15,
                  materialColor: Color.Transparent,
                  fallbackBackgroundColor: this.tileBg,
                  textColor: $r('app.color.text_primary'),
                  onActivate: (): void => {
                    if (this.card !== null) {
                      this.onFewer(this.card)
                    }
                  }
                })
                .layoutWeight(1)
              }
              .width('100%')
              .clip(false)
            } else if (this.card.status === DittoCardStatus.SCHEDULED) {
              Row() {
                DittoWideMaterialButton({
                  label: this.zh ? '提前查收' : 'Deliver now',
                  symbol: $r('sys.symbol.checkmark'),
                  surfaceHeight: 48,
                  fontSize: 15,
                  iconSize: 16,
                  materialColor: this.primaryPinkTint,
                  fallbackBackgroundColor: withColorAlpha(DITTO_PINK, this.dark ? '38' : '24'),
                  textColor: this.primaryPinkTextColor,
                  iconColor: this.primaryPinkTextColor,
                  onActivate: (): void => {
                    if (this.card !== null) {
                      this.onDeliverNow(this.card)
                    }
                  }
                })
                .layoutWeight(1)
              }
              .width('100%')
              .clip(false)
            } else {
              Row({ space: 8 }) {
                DittoWideMaterialButton({
                  label: this.zh ? '放回桌面' : 'Put back',
                  symbol: $r('sys.symbol.arrow_clockwise'),
                  surfaceHeight: 44,
                  fontSize: 13,
                  iconSize: 14,
                  materialColor: this.primaryPinkTint,
                  fallbackBackgroundColor: withColorAlpha(DITTO_PINK, this.dark ? '26' : '1A'),
                  textColor: this.primaryPinkTextColor,
                  iconColor: this.primaryPinkTextColor,
                  onActivate: (): void => {
                    if (this.card !== null) {
                      this.onRestore(this.card)
                    }
                  }
                })
                .layoutWeight(1)

                DittoWideMaterialButton({
                  label: this.zh ? '展开深聊' : 'Chat',
                  symbol: $r('sys.symbol.message'),
                  surfaceHeight: 44,
                  fontSize: 13,
                  iconSize: 14,
                  materialColor: Color.Transparent,
                  fallbackBackgroundColor: this.tileBg,
                  textColor: $r('app.color.text_primary'),
                  onActivate: (): void => {
                    if (this.card !== null) {
                      this.onOpenInChat(this.card)
                    }
                  }
                })
                .layoutWeight(1)

                DittoWideMaterialButton({
                  label: this.zh ? '删除' : 'Delete',
                  symbol: $r('sys.symbol.trash'),
                  surfaceHeight: 44,
                  fontSize: 13,
                  iconSize: 14,
                  materialColor: withColorAlpha('#E5484D', this.dark ? '2A' : '1C'),
                  fallbackBackgroundColor: this.dark ? '#1CE5484D' : '#12E5484D',
                  textColor: $r('app.color.status_error'),
                  iconColor: $r('app.color.status_error'),
                  onActivate: (): void => {
                    if (this.card !== null) {
                      this.onDelete(this.card)
                    }
                  }
                })
                .layoutWeight(1)
              }
              .width('100%')
              .clip(false)
            }
          }
          .width('100%')
          .clip(false)
          .padding({ left: 16, right: 16, top: 6, bottom: Math.max(16, this.bottomInsetVp + 8) })
        }
        .width('100%')
        .height('100%')
      }
    }
  }
}
