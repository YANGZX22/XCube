import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { WrappedMaterialModifier } from '../../utils/WrappedMaterialSupport'
import { ListMaterialScope } from '../ListMaterialScope'
import { getListCardMargin, LIST_MATERIAL_CARD_RADIUS } from '../ImmersiveListSurface'
import { ChatSession } from '../../models/ChatModels'
import { SessionGroupData } from '../../pages/index/IndexPageTypes'
import { IndexSessionListItem } from './IndexSessionListItem'
import { getAppUiState } from '../../state/AppUiState'
import { VisualEffectsMode } from '../../models/ThemeColors'
import {
  ensureManuscriptFonts,
  MANUSCRIPT_HEADING_FONT
} from '../../utils/ManuscriptVisualUtils'
import { ManuscriptPageTitle } from './ManuscriptPageTitle'

@ComponentV2
export struct IndexSessionListSection {
  @Param horizontalPadding: number = 16
  @Param sessionGroups: SessionGroupData[] = []
  @Param sessionListScroller: ListScroller = new ListScroller()
  @Param isMultiSelectMode: boolean = false
  @Param selectedSessionIds: string[] = []
  @Param activeSessionId: string = ''
  @Param topSpacerHeight: number = 0
  @Param bottomSpacerHeight: number = 100
  @Param showFavoriteFilterSummary: boolean = false
  @Param favoriteFilterCountText: string = '0'
  @Event onClearFavoriteFilter: () => void = (): void => {}
  @Event onGetGroupTitle: (groupKey: string) => Resource = (_groupKey: string): Resource => $r('app.string.group_older')
  @Event onToggleSelection: (sessionId: string) => void = (_sessionId: string): void => {}
  @Event onOpenSession: (session: ChatSession) => void = (_session: ChatSession): void => {}
  @Event onDeleteSession: (sessionId: string) => void = (_sessionId: string): void => {}
  @Event onEnterMultiSelect: (sessionId: string) => void = (_sessionId: string): void => {}
  @Event onShareSession: (session: ChatSession) => void = (_session: ChatSession): void => {}
  @Event onToggleFavorite: (session: ChatSession) => void = (_session: ChatSession): void => {}

  @Computed
  private get selectedIds(): Set<string> {
    return new Set<string>(this.selectedSessionIds)
  }

  @Computed
  private get swipeButtonMaterial(): WrappedMaterialModifier {
    return new WrappedMaterialModifier(createAppImmersiveMaterial({ interactive: true, lightEffect: {} }), true)
  }

  private getFavoriteSwipeColor(session: ChatSession): ResourceColor {
    if (session.isFavorite) {
      return $r('app.color.status_error')
    }
    return getAppUiState().themePrimary
  }

  private getSwipeButtonHeight(): number {
    return 56
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private getEffectiveHorizontalPadding(): number {
    return this.isManuscriptMode ? 32 : this.horizontalPadding
  }

  aboutToAppear(): void {
    ensureManuscriptFonts()
  }

  @Builder
  private ManuscriptTitleBlock() {
    ManuscriptPageTitle({
      title: $r('app.string.manuscript_conversations'),
      subtitle: $r('app.string.manuscript_contents')
    })
  }

  @Builder
  private SessionGroupHeader(group: SessionGroupData) {
    if (!this.isManuscriptMode) {
      Row() {
        Text(this.onGetGroupTitle(group.key))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))

        Text(group.sessions.length.toString())
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .margin({ left: 8 })
      }
      .width('100%')
      .padding({ left: this.horizontalPadding, right: this.horizontalPadding, top: 6, bottom: 2 })
    }
  }

  @Builder
  private FavoriteSwipeContent(row: RepeatItem<ChatSession>) {
    Column() {
      SymbolGlyph(row.item.isFavorite ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
        .fontSize(18)
        .fontColor([this.getFavoriteSwipeColor(row.item)])

      Text(row.item.isFavorite ? $r('app.string.cancel') : $r('app.string.menu_favorite'))
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.getFavoriteSwipeColor(row.item))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .margin({ top: 2 })
    }
    .width('100%')
    .height(this.getSwipeButtonHeight())
    .padding({ left: 4, right: 4 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private FavoriteSwipeButton(row: RepeatItem<ChatSession>) {
    Row() {
      Button({ type: ButtonType.Circle, stateEffect: false }) {
        this.FavoriteSwipeContent(row)
      }
      .width(this.getSwipeButtonHeight())
      .height(this.getSwipeButtonHeight())
      .padding(0)
      .backgroundColor(Color.Transparent)
      .attributeModifier(this.swipeButtonMaterial)
      .clip(false)
      .onClick(() => {
        this.sessionListScroller.closeAllSwipeActions()
        this.onToggleFavorite(row.item)
      })
    }
    .width(this.getSwipeButtonHeight() + this.getEffectiveHorizontalPadding())
    .height('100%')
    .padding({ left: this.getEffectiveHorizontalPadding() })
    .justifyContent(FlexAlign.Start)
    .alignItems(VerticalAlign.Center)
    .clip(false)
  }

  @Builder
  private DeleteSwipeContent() {
    Column() {
      SymbolGlyph($r('sys.symbol.trash'))
        .fontSize(18)
        .fontColor([$r('app.color.status_error')])

      Text($r('app.string.delete'))
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.status_error'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .margin({ top: 2 })
    }
    .width('100%')
    .height(this.getSwipeButtonHeight())
    .padding({ left: 4, right: 4 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private DeleteSwipePanel(row: RepeatItem<ChatSession>) {
    Row() {
      Button({ type: ButtonType.Circle, stateEffect: false }) {
        this.DeleteSwipeContent()
      }
      .width(this.getSwipeButtonHeight())
      .height(this.getSwipeButtonHeight())
      .padding(0)
      .backgroundColor(Color.Transparent)
      .attributeModifier(this.swipeButtonMaterial)
      .clip(false)
      .onClick(() => {
        this.sessionListScroller.closeAllSwipeActions()
        this.onDeleteSession(row.item.id)
      })
    }
    .width(this.getSwipeButtonHeight() + this.getEffectiveHorizontalPadding())
    .height('100%')
    .padding({ right: this.getEffectiveHorizontalPadding() })
    .justifyContent(FlexAlign.End)
    .alignItems(VerticalAlign.Center)
    .clip(false)
  }

  @Builder
  private FavoriteFilterSummaryRow() {
    Row() {
      Row() {
        SymbolGlyph($r('sys.symbol.heart_fill'))
          .fontSize(14)
          .fontColor([getAppUiState().themePrimary])

        Text($r('app.string.favorite_filter_active'))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .margin({ left: 6 })

        Text(` · ${this.favoriteFilterCountText}`)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
      }
      .alignItems(VerticalAlign.Center)

      Blank()

      Text($r('app.string.filter_clear'))
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(getAppUiState().themePrimary)
        .onClick(() => {
          this.onClearFavoriteFilter()
        })
    }
    .width('100%')
    .height(32)
    .padding({ left: this.horizontalPadding, right: this.horizontalPadding })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private SessionGroup(group: SessionGroupData) {
    ListItemGroup({
      header: this.SessionGroupHeader(group)
    }) {
      Repeat<ChatSession>(group.sessions)
        .each((row: RepeatItem<ChatSession>) => {
          ListItem({ style: ListItemStyle.NONE }) {
            Column() {
              IndexSessionListItem({
                row: row,
                ordinal: group.firstOrdinal + row.index,
                isMultiSelectMode: this.isMultiSelectMode,
                isSelected: this.isMultiSelectMode && this.selectedIds.has(row.item.id),
                isActive: !this.isMultiSelectMode && row.item.id === this.activeSessionId,
                onToggleSelection: this.onToggleSelection,
                onOpenSession: this.onOpenSession,
                onDeleteSession: this.onDeleteSession,
                onEnterMultiSelect: this.onEnterMultiSelect,
                onShareSession: this.onShareSession,
                onToggleFavorite: this.onToggleFavorite
              })
            }
            .width('100%')
            .padding({ left: this.getEffectiveHorizontalPadding(), right: this.getEffectiveHorizontalPadding() })
          }
          .margin(getListCardMargin(this.isManuscriptMode, row.index))
          .swipeAction(this.isMultiSelectMode ? undefined : {
            start: this.FavoriteSwipeButton(row),
            end: this.DeleteSwipePanel(row)
          })
          .borderRadius(this.isManuscriptMode ? 0 : LIST_MATERIAL_CARD_RADIUS)
          .clip(false)
        })
        .key((session: ChatSession): string => session.id)
        .virtualScroll()
    }
    .divider(null)
  }

  @Builder
  private SessionList() {
    List({ scroller: this.sessionListScroller }) {
      if (this.topSpacerHeight > 0) {
        ListItem() {
          Column()
            .height(this.topSpacerHeight)
        }
        .focusable(false)
        .selectable(false)
      }

      if (this.isManuscriptMode && !this.isMultiSelectMode) {
        ListItem() {
          this.ManuscriptTitleBlock()
        }
        .focusable(false)
        .selectable(false)
      }

      if (this.showFavoriteFilterSummary && !this.isMultiSelectMode) {
        ListItem() {
          this.FavoriteFilterSummaryRow()
        }
        .focusable(false)
        .selectable(false)
      }

      ForEach(this.sessionGroups, (group: SessionGroupData) => {
        this.SessionGroup(group)
      }, (group: SessionGroupData): string => group.key)

      ListItem() {
        Column() {
          if (this.isManuscriptMode) {
            Text('❦')
              .fontFamily(MANUSCRIPT_HEADING_FONT)
              .fontSize(18)
              .fontColor(getAppUiState().isDarkMode ? '#C99A52' : '#B68235')
              .padding({ top: 18, bottom: 12 })
          }

          Column().height(this.bottomSpacerHeight)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      }
      .focusable(false)
      .selectable(false)
    }
    .sticky(StickyStyle.None)
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .cachedCount(4)
  }

  build() {
    ListMaterialScope({ content: (): void => this.SessionList() })
  }
}
