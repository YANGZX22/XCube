import { ChatSession } from '../../models/ChatModels'
import { SessionCard } from '../SessionCard'
import { LIST_MATERIAL_CARD_RADIUS } from '../ImmersiveListSurface'
import { getAppUiState } from '../../state/AppUiState'
import { VisualEffectsMode } from '../../models/ThemeColors'
import { getSessionDisplayPreviewText } from '../../utils/ChatSessionDisplayHelper'
import {
  MANUSCRIPT_BODY_FONT,
  MANUSCRIPT_HEADING_FONT,
  toRomanNumeral
} from '../../utils/ManuscriptVisualUtils'

@ComponentV2
export struct IndexSessionListItem {
  @Require @Param session: ChatSession
  @Param ordinal: number = 1
  @Param isSelected: boolean = false
  @Param isActive: boolean = false
  @Param isMultiSelectMode: boolean = false
  @Param grouped: boolean = false
  @Param isFirstInGroup: boolean = true
  @Param isLastInGroup: boolean = true
  @Event onToggleSelection: (sessionId: string) => void = (_sessionId: string): void => {}
  @Event onOpenSession: (session: ChatSession) => void = (_session: ChatSession): void => {}
  @Event onDeleteSession: (sessionId: string) => void = (_sessionId: string): void => {}
  @Event onEnterMultiSelect: (sessionId: string) => void = (_sessionId: string): void => {}
  @Event onShareSession: (session: ChatSession) => void = (_session: ChatSession): void => {}
  @Event onCopySessionLink: (session: ChatSession) => void = (_session: ChatSession): void => {}
  @Event onTogglePin: (session: ChatSession) => void = (_session: ChatSession): void => {}
  @Event onToggleFavorite: (session: ChatSession) => void = (_session: ChatSession): void => {}
  @Event onRegenerateTitle: (session: ChatSession) => void = (_session: ChatSession): void => {}
  @Event onCustomizeIcon: (session: ChatSession) => void = (_session: ChatSession): void => {}

  private readonly handleCardTap = (): void => {
    this.handleTap()
  }
  private readonly handleCardDelete = (): void => {
    this.onDeleteSession(this.session.id)
  }
  private readonly handleCardMultiSelect = (): void => {
    this.onEnterMultiSelect(this.session.id)
  }
  private readonly handleCardShare = (): void => {
    this.onShareSession(this.session)
  }
  private readonly handleCardCopyLink = (): void => {
    this.onCopySessionLink(this.session)
  }
  private readonly handleCardTogglePin = (): void => {
    this.onTogglePin(this.session)
  }
  private readonly handleCardToggleFavorite = (): void => {
    this.onToggleFavorite(this.session)
  }
  private readonly handleCardRegenerateTitle = (): void => {
    this.onRegenerateTitle(this.session)
  }
  private readonly handleCardCustomizeIcon = (): void => {
    this.onCustomizeIcon(this.session)
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private getTimeText(): string {
    const date = new Date(this.session.updatedAt)
    const now = new Date()
    const elapsedDays = Math.floor((now.getTime() - date.getTime()) / 86400000)
    if (elapsedDays >= 0 && elapsedDays < 7) {
      const weekdays: string[] = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
      return weekdays[date.getDay()]
    }
    const months: string[] = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
    return `${months[date.getMonth()]} ${date.getDate().toString()}`
  }

  private getExcerpt(): string | Resource {
    const preview = getSessionDisplayPreviewText(this.session)
    return preview !== '' ? preview : $r('app.string.session_no_preview')
  }

  @Builder
  private ManuscriptSessionRow() {
    Column({ space: 5 }) {
      Row({ space: 8 }) {
        Text(toRomanNumeral(this.ordinal))
          .width(26)
          .fontFamily(MANUSCRIPT_HEADING_FONT)
          .fontSize(15)
          .fontWeight(600)
          .fontColor(getAppUiState().isDarkMode ? '#D9B274' : '#8A6228')
          .fontFeature('tnum')

        if (this.session.isPinned) {
          SymbolGlyph($r('sys.symbol.pin_fill'))
            .fontSize(11)
            .fontColor([getAppUiState().isDarkMode ? '#D9B274' : '#8A6228'])
        }

        Text(this.session.title)
          .fontFamily(MANUSCRIPT_HEADING_FONT)
          .fontSize(19)
          .fontWeight(600)
          .fontColor(getAppUiState().themeTextPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '55%' })

        Column()
          .height(1)
          .border({
            width: { top: 1 },
            color: getAppUiState().isDarkMode ? '#4A463F' : '#C9C4BB',
            style: BorderStyle.Dotted
          })
          .layoutWeight(1)
          .constraintSize({ minWidth: 18 })

        Text(this.getTimeText())
          .fontFamily(MANUSCRIPT_BODY_FONT)
          .fontSize(11.5)
          .fontColor(getAppUiState().themeTextTertiary)
          .fontFeature('tnum')
          .maxLines(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.getExcerpt())
        .width('100%')
        .fontFamily(MANUSCRIPT_BODY_FONT)
        .fontSize(12.5)
        .fontStyle(FontStyle.Italic)
        .fontColor($r('app.color.text_caption'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ left: 34 })
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 14, bottom: 12 })
    .stateStyles({
      normal: { .backgroundColor(Color.Transparent) },
      pressed: { .backgroundColor(getAppUiState().isDarkMode ? '#33291B' : '#F5EDE0') }
    })
    .border({
      width: { bottom: 0.5, left: this.isSelected || this.isActive ? 2 : 0 },
      color: this.isSelected || this.isActive ? this.themePrimary : getAppUiState().themeDivider
    })
    .onClick(() => {
      this.handleTap()
    })
    .gesture(
      LongPressGesture()
        .onAction(() => {
          if (!this.isMultiSelectMode) {
            this.onEnterMultiSelect(this.session.id)
          }
        })
    )
  }

  private handleTap(): void {
    if (this.isMultiSelectMode) {
      this.onToggleSelection(this.session.id)
      return
    }
    this.onOpenSession(this.session)
  }

  build() {
    if (this.isManuscriptMode) {
      this.ManuscriptSessionRow()
    } else {
      SessionCard({
        session: this.session,
        enableAnimation: false,
        enableContextMenu: !this.isMultiSelectMode,
        isHighlighted: this.isSelected || this.isActive,
        grouped: this.grouped,
        isFirstInGroup: this.isFirstInGroup,
        isLastInGroup: this.isLastInGroup,
        onTap: this.handleCardTap,
        onDelete: this.handleCardDelete,
        onMultiSelect: this.handleCardMultiSelect,
        onShare: this.handleCardShare,
        onCopyLink: this.handleCardCopyLink,
        onTogglePin: this.handleCardTogglePin,
        onToggleFavorite: this.handleCardToggleFavorite,
        onRegenerateTitle: this.handleCardRegenerateTitle,
        onCustomizeIcon: this.handleCardCustomizeIcon
      })
      .width('100%')
      .borderRadius(this.grouped ? 0 : LIST_MATERIAL_CARD_RADIUS)
      .clip(false)
      .opacity(this.isMultiSelectMode && !this.isSelected ? 0.5 : 1)
    }
  }
}
