import {
  APP_MENU_BORDER_RADIUS,
  APP_MENU_ITEM_FONT,
  createMenuSymbolIcon,
  getAppMenuOptions,
  WrappedMaterialModifier
} from '../utils/WrappedMaterialSupport'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'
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
import { ConversationIcon } from './ConversationIcon'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'

let cachedSessionCardMaterialKey: string = ''
let cachedSessionCardMaterial: WrappedMaterialModifier | undefined = undefined

function getSharedSessionCardMaterial(): WrappedMaterialModifier {
  const state = getAppUiState()
  const key = `${state.cardMaterialPreset}:${state.visualEffectsMode}:${state.isDarkMode ? 'd' : 'l'}:${state.forceWrappedMaterialBlur ? '1' : '0'}`
  if (cachedSessionCardMaterial === undefined || key !== cachedSessionCardMaterialKey) {
    cachedSessionCardMaterialKey = key
    cachedSessionCardMaterial = new WrappedMaterialModifier(createAppImmersiveMaterial({
      materialColor: Color.Transparent,
      preferRegularInBalanced: true,
      applyShadow: true,
      interactive: false,
      lightEffect: null
    }), true)
  }
  return cachedSessionCardMaterial
}

@ComponentV2
export struct SessionCard {
  @Param session: ChatSession = new ChatSession('', '', '')
  @Param enableAnimation: boolean = true
  @Param enableContextMenu: boolean = true
  @Param isHighlighted: boolean = false
  @Param grouped: boolean = false
  @Param isFirstInGroup: boolean = true
  @Param isLastInGroup: boolean = true
  @Local scaleValue: number = 1
  @Local private cardWidthVp: number = 0
  @Local private cardHeightVp: number = 0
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
  @Event onCopyLink: () => void = () => {}
  @Event onTogglePin: () => void = () => {}
  @Event onToggleFavorite: () => void = () => {}
  @Event onRegenerateTitle: () => void = () => {}
  @Event onCustomizeIcon: () => void = () => {}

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
    return getSharedSessionCardMaterial()
  }

  @Computed
  private get contextMenuOptions(): MenuOptions {
    return getAppMenuOptions({ preview: this.SessionPreview.bind(this) })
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
        symbolStartIcon: createMenuSymbolIcon(
          this.session.isPinned ? $r('sys.symbol.pin_slash') : $r('sys.symbol.pin')
        ),
        content: this.session.isPinned ? $r('app.string.menu_unpin') : $r('app.string.menu_pin')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => {
          this.onTogglePin()
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.checkmark_circle')),
        content: $r('app.string.menu_multi_select')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => {
          this.onMultiSelect()
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.arrow_clockwise')),
        content: pickLocalizedText('重新生成标题', 'Regenerate Title')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => {
          this.onRegenerateTitle()
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.paintbrush_pointed_waveform')),
        content: pickLocalizedText('自定义图标', 'Customize Icon')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => {
          this.onCustomizeIcon()
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.link')),
        content: $r('app.string.menu_copy_link')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => {
          this.onCopyLink()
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
    ConversationIcon({
      ownerId: this.session.id,
      iconCategory: this.session.iconCategory,
      fallbackTitle: this.session.title,
      iconSize: 36
    })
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

          if (this.session.isPinned) {
            SymbolGlyph($r('sys.symbol.pin_fill'))
              .fontSize(10)
              .fontColor([this.themePrimary])
              .margin({ left: 6 })
          }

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

  private get rowBorderRadius(): BorderRadiuses {
    if (!this.grouped || (this.isFirstInGroup && this.isLastInGroup)) {
      return {
        topLeft: LIST_MATERIAL_CARD_RADIUS,
        topRight: LIST_MATERIAL_CARD_RADIUS,
        bottomLeft: LIST_MATERIAL_CARD_RADIUS,
        bottomRight: LIST_MATERIAL_CARD_RADIUS
      }
    }
    return {
      topLeft: this.isFirstInGroup ? LIST_MATERIAL_CARD_RADIUS : 0,
      topRight: this.isFirstInGroup ? LIST_MATERIAL_CARD_RADIUS : 0,
      bottomLeft: this.isLastInGroup ? LIST_MATERIAL_CARD_RADIUS : 0,
      bottomRight: this.isLastInGroup ? LIST_MATERIAL_CARD_RADIUS : 0
    }
  }

  private get groupedPressedBgColor(): string {
    return this.isDarkMode ? '#14FFFFFF' : '#0A000000'
  }

  @Builder
  private SessionCardRow() {
    if (this.grouped) {
      Row() {
        this.SessionCardContent()
      }
      .width('100%')
      .borderRadius(this.rowBorderRadius)
      .clip(true)
      .padding({ left: 12, right: 12, top: 11, bottom: 11 })
      .stateStyles({
        normal: { .backgroundColor(Color.Transparent) },
        pressed: { .backgroundColor(this.groupedPressedBgColor) }
      })
      .onSizeChange((_oldSize: SizeOptions, newSize: SizeOptions): void => {
        const w = Number(newSize.width)
        const h = Number(newSize.height)
        if (Number.isFinite(w) && w > 0 && Math.abs(w - this.cardWidthVp) > 0.1) {
          this.cardWidthVp = w
        }
        if (Number.isFinite(h) && h > 0 && Math.abs(h - this.cardHeightVp) > 0.1) {
          this.cardHeightVp = h
        }
      })
      .onClick(() => {
        this.onTap()
      })
      .bindContextMenu(this.enableContextMenu ? this.SessionContextMenu : undefined, ResponseType.LongPress,
        this.contextMenuOptions)
    } else {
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
      .onSizeChange((_oldSize: SizeOptions, newSize: SizeOptions): void => {
        const w = Number(newSize.width)
        const h = Number(newSize.height)
        if (Number.isFinite(w) && w > 0 && Math.abs(w - this.cardWidthVp) > 0.1) {
          this.cardWidthVp = w
        }
        if (Number.isFinite(h) && h > 0 && Math.abs(h - this.cardHeightVp) > 0.1) {
          this.cardHeightVp = h
        }
      })
      .onClick(() => {
        this.onTap()
      })
      .bindContextMenu(this.enableContextMenu ? this.SessionContextMenu : undefined, ResponseType.LongPress,
        this.contextMenuOptions)
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      this.SessionCardRow()

      if (this.isHighlighted && this.cardWidthVp > 0 && this.cardHeightVp > 0) {
        Row() {}
          .width(this.cardWidthVp)
          .height(this.cardHeightVp)
          .borderRadius(this.rowBorderRadius)
          .border({ width: 2, color: this.themePrimary })
          .backgroundColor(Color.Transparent)
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .borderRadius(this.rowBorderRadius)
    .clip(this.grouped)
    .hitTestBehavior(HitTestMode.Transparent)
    .accessibilityLevel('no')
  }

  @Computed
  private get relativeTimeParts(): [string, Resource | undefined] {
    const timestamp = this.session.updatedAt
    const now = Date.now()
    const diff = now > timestamp ? now - timestamp : 0
    if (diff < 60 * 1000) {
      return ['', $r('app.string.time_just_now')]
    }
    if (diff < 60 * 60 * 1000) {
      return [`${Math.floor(diff / (60 * 1000))}`, $r('app.string.time_minutes_ago_suffix')]
    }
    if (diff < 24 * 60 * 60 * 1000) {
      return [`${Math.floor(diff / (60 * 60 * 1000))}`, $r('app.string.time_hours_ago_suffix')]
    }
    if (diff < 7 * 24 * 60 * 60 * 1000) {
      return [`${Math.floor(diff / (24 * 60 * 60 * 1000))}`, $r('app.string.time_days_ago_suffix')]
    }
    return [this.formatDateMMDD(timestamp), undefined]
  }

  @Builder
  RelativeTimeText() {
    Row({ space: 0 }) {
      if (this.relativeTimeParts[0] !== '') {
        Text(this.relativeTimeParts[0])
          .fontSize(11)
          .fontColor(this.getMetaTextColor())
      }
      if (this.relativeTimeParts[1] !== undefined) {
        Text(this.relativeTimeParts[1]!)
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
}
