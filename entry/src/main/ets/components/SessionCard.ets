import {
  APP_MENU_BORDER_RADIUS,
  APP_MENU_ITEM_FONT,
  createMenuSymbolIcon,
  getAppMenuOptions,
  WrappedMaterialModifier
} from '../utils/WrappedMaterialSupport'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { buildPointLightBorderEffect } from '../utils/HdsVisualEffectUtil'
import { LIST_MATERIAL_CARD_RADIUS } from './ImmersiveListSurface'
import { ChatSession } from '../models/ChatModels'
import {
  formatSessionTitleForDisplay,
  getSessionPreviewBodyText,
  hasSessionDraftContent,
  SESSION_DRAFT_TAG_TEXT
} from '../utils/ChatSessionDisplayHelper'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'

@ComponentV2
export struct SessionCard {
  @Param session: ChatSession = new ChatSession('', '', '')
  @Param enableAnimation: boolean = true
  @Param enableContextMenu: boolean = true
  @Local scaleValue: number = 1
  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }
  private get themeSurface(): string {
    return getAppUiState().themeSurface
  }
  private get themeDivider(): string {
    return getAppUiState().themeDivider
  }
  private get themeTextPrimary(): string {
    return getAppUiState().themeTextPrimary
  }
  private get themeTextSecondary(): string {
    return getAppUiState().themeTextSecondary
  }
  private get themeTextTertiary(): string {
    return getAppUiState().themeTextTertiary
  }
  @Event onTap: () => void = () => {}
  @Event onDelete: () => void = () => {}
  @Event onMultiSelect: () => void = () => {}
  @Event onShare: () => void = () => {}
  @Event onToggleFavorite: () => void = () => {}

  private getFavoriteMenuText(): Resource {
    if (this.session.isFavorite) {
      return $r('app.string.menu_unfavorite')
    }
    return $r('app.string.menu_favorite')
  }

  @Computed
  private get previewBody(): string {
    return getSessionPreviewBodyText(this.session)
  }

  @Computed
  private get cardMaterial(): WrappedMaterialModifier {
    return new WrappedMaterialModifier(createAppImmersiveMaterial({
      materialColor: Color.Transparent,
      applyShadow: true,
      interactive: false,
      lightEffect: null
    }), true)
  }

  @Builder
  private PreviewTextContent() {
    if (hasSessionDraftContent(this.session)) {
      Row({ space: 6 }) {
        Text(SESSION_DRAFT_TAG_TEXT)
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themePrimary)
          .padding({ left: 6, right: 6, top: 1, bottom: 1 })
          .backgroundColor(this.themePrimaryLight)
          .borderRadius(6)

        Text(this.previewBody)
          .fontSize(12)
          .fontColor($r('app.color.text_caption'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
    } else {
      Text(this.previewBody || $r('app.string.session_no_preview'))
        .fontSize(12)
        .fontColor($r('app.color.text_caption'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
  }

  @Builder
  SessionContextMenu() {
    Menu() {
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.checkmark_circle')),
        content: $r('app.string.menu_multi_select')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => {
          this.onMultiSelect()
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.share')),
        content: $r('app.string.menu_share')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => {
          this.onShare()
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon(
          this.session.isFavorite ? $r('sys.symbol.archivebox_fill') : $r('sys.symbol.archivebox')
        ),
        content: this.getFavoriteMenuText()
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => {
          this.onToggleFavorite()
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.trash'), $r('app.color.status_error')),
        content: $r('app.string.delete')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .contentFontColor($r('app.color.status_error'))
        .onClick(() => {
          this.onDelete()
        })
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  @Builder
  SessionPreview() {
    Row() {
      this.PrefixContent()

      Column() {
        Text(formatSessionTitleForDisplay(this.session.title))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themeTextPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Row() {
          this.PreviewTextContent()
        }
        .width('100%')
        .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 10 })
      .layoutWeight(1)
    }
    .width(290)
    .padding(12)
    .backgroundColor(this.themeSurface)
    .border({ width: 1, color: this.themeDivider })
    .borderRadius(LIST_MATERIAL_CARD_RADIUS)
  }

  @Builder
  private PrefixContent() {
    Column() {
      SymbolGlyph($r('sys.symbol.ellipsis_message_fill'))
        .fontSize(18)
        .fontColor([this.themePrimary])
    }
    .width(36)
    .height(36)
    .borderRadius(LIST_MATERIAL_CARD_RADIUS)
    .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '2E' : '1A'))
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private MiddleContent() {
    Column() {
      Row() {
        Text(formatSessionTitleForDisplay(this.session.title))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themeTextPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        this.RelativeTimeText()
      }
      .width('100%')

      Row() {
        Row() {
          this.PreviewTextContent()
        }
        .layoutWeight(1)

        Row() {
          SymbolGlyph($r('sys.symbol.message'))
            .fontSize(10)
            .fontColor([this.getMetaTextColor()])
          Text(this.session.messageCount.toString())
            .fontSize(10)
            .fontColor(this.getMetaTextColor())
            .margin({ left: 2 })

          if (this.session.isFavorite) {
            SymbolGlyph($r('sys.symbol.archivebox_fill'))
              .fontSize(10)
              .fontColor([this.themePrimary])
              .margin({ left: 6 })
          }
        }
        .margin({ left: 8 })
      }
      .width('100%')
      .margin({ top: 4 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private SuffixContent() {
    SymbolGlyph($r('sys.symbol.chevron_right'))
      .fontSize(14)
      .fontColor([this.getMetaTextColor()])
      .margin({ left: 8 })
  }

  private getMetaTextColor(): string {
    return this.isDarkMode ? this.themeTextSecondary : this.themeTextTertiary
  }

  @Builder
  private SessionCardContent() {
    this.PrefixContent()

    Column() {
      this.MiddleContent()
    }
    .layoutWeight(1)
    .margin({ left: 10 })

    this.SuffixContent()
  }

  @Builder
  private SessionCardRow() {
    Row() {
      this.SessionCardContent()
    }
    .width('100%')
    .borderRadius(LIST_MATERIAL_CARD_RADIUS)
    .clip(false)
    .border({ width: 0.5, color: this.themeDivider })
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor(Color.Transparent)
    .attributeModifier(this.cardMaterial)
    .onClick(() => {
      this.onTap()
    })
    .bindContextMenu(this.enableContextMenu ? this.SessionContextMenu : undefined, ResponseType.LongPress,
      getAppMenuOptions({ preview: this.SessionPreview.bind(this) }))
  }

  build() {
    Stack() {
      this.SessionCardRow()
    }
    .width('100%')
    .borderRadius(LIST_MATERIAL_CARD_RADIUS)
    .visualEffect(buildPointLightBorderEffect())
    .clip(false)
    .hitTestBehavior(HitTestMode.Transparent)
    .accessibilityLevel('no')
  }

  @Builder
  RelativeTimeText() {
    Row({ space: 0 }) {
      if (this.isJustNow(this.session.updatedAt)) {
        Text($r('app.string.time_just_now'))
          .fontSize(11)
          .fontColor(this.getMetaTextColor())
      } else if (this.isMinutesAgo(this.session.updatedAt)) {
        Text(this.getMinutesAgoValue(this.session.updatedAt))
          .fontSize(11)
          .fontColor(this.getMetaTextColor())
        Text($r('app.string.time_minutes_ago_suffix'))
          .fontSize(11)
          .fontColor(this.getMetaTextColor())
      } else if (this.isHoursAgo(this.session.updatedAt)) {
        Text(this.getHoursAgoValue(this.session.updatedAt))
          .fontSize(11)
          .fontColor(this.getMetaTextColor())
        Text($r('app.string.time_hours_ago_suffix'))
          .fontSize(11)
          .fontColor(this.getMetaTextColor())
      } else if (this.isDaysAgo(this.session.updatedAt)) {
        Text(this.getDaysAgoValue(this.session.updatedAt))
          .fontSize(11)
          .fontColor(this.getMetaTextColor())
        Text($r('app.string.time_days_ago_suffix'))
          .fontSize(11)
          .fontColor(this.getMetaTextColor())
      } else {
        Text(this.formatDateMMDD(this.session.updatedAt))
          .fontSize(11)
          .fontColor(this.getMetaTextColor())
      }
    }
    .margin({ left: 8 })
  }

  private formatDateMMDD(timestamp: number): string {
    const date = new Date(timestamp)
    const month = (date.getMonth() + 1).toString().padStart(2, '0')
    const dayNum = date.getDate().toString().padStart(2, '0')
    return `${month}-${dayNum}`
  }

  private getRelativeDiff(timestamp: number): number {
    const now = Date.now()
    return now > timestamp ? now - timestamp : 0
  }

  private isJustNow(timestamp: number): boolean {
    return this.getRelativeDiff(timestamp) < 60 * 1000
  }

  private isMinutesAgo(timestamp: number): boolean {
    const diff = this.getRelativeDiff(timestamp)
    return diff >= 60 * 1000 && diff < 60 * 60 * 1000
  }

  private isHoursAgo(timestamp: number): boolean {
    const diff = this.getRelativeDiff(timestamp)
    return diff >= 60 * 60 * 1000 && diff < 24 * 60 * 60 * 1000
  }

  private isDaysAgo(timestamp: number): boolean {
    const diff = this.getRelativeDiff(timestamp)
    return diff >= 24 * 60 * 60 * 1000 && diff < 7 * 24 * 60 * 60 * 1000
  }

  private getMinutesAgoValue(timestamp: number): string {
    return `${Math.floor(this.getRelativeDiff(timestamp) / (60 * 1000))}`
  }

  private getHoursAgoValue(timestamp: number): string {
    return `${Math.floor(this.getRelativeDiff(timestamp) / (60 * 60 * 1000))}`
  }

  private getDaysAgoValue(timestamp: number): string {
    return `${Math.floor(this.getRelativeDiff(timestamp) / (24 * 60 * 60 * 1000))}`
  }
}
