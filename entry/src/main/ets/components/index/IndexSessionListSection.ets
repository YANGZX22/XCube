import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { WrappedMaterialModifier } from '../../utils/WrappedMaterialSupport'
import { ListMaterialScope } from '../ListMaterialScope'
import { getListCardMargin, LIST_MATERIAL_CARD_RADIUS } from '../ImmersiveListSurface'
import { ChatSession } from '../../models/ChatModels'
import { SessionGroupData } from '../../pages/index/IndexPageTypes'
import { IndexSessionListItem } from './IndexSessionListItem'
import { closeConversationIconMountWindow, getAppUiState } from '../../state/AppUiState'
import { VisualEffectsMode } from '../../models/ThemeColors'
import {
  ensureManuscriptFonts,
  MANUSCRIPT_HEADING_FONT
} from '../../utils/ManuscriptVisualUtils'
import { ManuscriptPageTitle } from './ManuscriptPageTitle'
import {
  OperationIconKind,
  resolveOperationAccentColor,
  resolveOperationIconResource
} from '../../config/OperationIconConfig'
import { OperationIcon } from '../OperationIcon'
import { DittoCard, DittoCardStatus } from '../../models/DittoModels'
import { DittoState, getDittoState } from '../../services/DittoService'
import { requestOpenDittoDesk } from '../../services/DittoSignals'
import { DittoPinnedCardRow } from '../ditto/DittoPinnedCardRow'

class SessionGroupBlock {
  readonly kind: string
  readonly key: string
  readonly group: SessionGroupData

  constructor(kind: string, key: string, group: SessionGroupData) {
    this.kind = kind
    this.key = key
    this.group = group
  }
}

class SessionFlatRow {
  readonly kind: string
  readonly key: string
  readonly groupKey: string
  readonly groupCount: number
  readonly session: ChatSession | undefined
  readonly ordinal: number
  readonly indexInGroup: number

  constructor(
    kind: string,
    key: string,
    groupKey: string,
    groupCount: number,
    session: ChatSession | undefined,
    ordinal: number,
    indexInGroup: number
  ) {
    this.kind = kind
    this.key = key
    this.groupKey = groupKey
    this.groupCount = groupCount
    this.session = session
    this.ordinal = ordinal
    this.indexInGroup = indexInGroup
  }
}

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
  @Event onGetGroupTitle: (groupKey: string) => Resource = (_groupKey: string): Resource => $r('app.string.group_older')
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
  @Local private swipeStartActiveId: string = ''
  @Local private swipeStartPlayTick: number = 0
  @Local private swipeEndActiveId: string = ''
  @Local private swipeEndPlayTick: number = 0
  private swipeStartOpenIds: Set<string> = new Set()
  private swipeEndOpenIds: Set<string> = new Set()
  private dittoState: DittoState = getDittoState()

  @Computed
  private get pinnedDittoCards(): DittoCard[] {
    if (this.isMultiSelectMode || this.showFavoriteFilterSummary) {
      return []
    }
    return this.dittoState.cards.filter((card: DittoCard) => card.status === DittoCardStatus.NEW)
  }

  @Computed
  private get selectedIds(): Set<string> {
    return new Set<string>(this.selectedSessionIds)
  }

  @Computed
  private get groupBlocks(): SessionGroupBlock[] {
    const blocks: SessionGroupBlock[] = []
    for (let g = 0; g < this.sessionGroups.length; g++) {
      const group = this.sessionGroups[g]
      blocks.push(new SessionGroupBlock('header', `gh:${group.key}`, group))
      blocks.push(new SessionGroupBlock('group', `gg:${group.key}`, group))
    }
    return blocks
  }

  @Computed
  private get flatRows(): SessionFlatRow[] {
    const rows: SessionFlatRow[] = []
    for (let g = 0; g < this.sessionGroups.length; g++) {
      const group = this.sessionGroups[g]
      if (!this.isManuscriptMode) {
        rows.push(new SessionFlatRow(
          'header',
          `h:${group.key}`,
          group.key,
          group.sessions.length,
          undefined,
          0,
          0
        ))
      }
      for (let i = 0; i < group.sessions.length; i++) {
        const session = group.sessions[i]
        rows.push(new SessionFlatRow(
          'session',
          session.id,
          group.key,
          group.sessions.length,
          session,
          group.firstOrdinal + i,
          i
        ))
      }
    }
    return rows
  }

  @Computed
  private get swipeButtonMaterial(): WrappedMaterialModifier {
    return new WrappedMaterialModifier(createAppImmersiveMaterial({ interactive: true, lightEffect: {} }), true)
  }

  @Computed
  private get groupCardMaterial(): WrappedMaterialModifier {
    const state = getAppUiState()
    const _key = `${state.cardMaterialPreset}:${state.visualEffectsMode}:${state.isDarkMode ? 'd' : 'l'}:${state.forceWrappedMaterialBlur ? '1' : '0'}`
    if (_key.length < 0) {
      return new WrappedMaterialModifier(undefined, false)
    }
    return new WrappedMaterialModifier(createAppImmersiveMaterial({
      materialColor: Color.Transparent,
      preferRegularInBalanced: true,
      applyShadow: true,
      interactive: false,
      lightEffect: null
    }), true)
  }

  private getFavoriteSwipeColor(session: ChatSession): string {
    return resolveOperationAccentColor(
      session.isFavorite ? OperationIconKind.UNARCHIVE : OperationIconKind.ARCHIVE,
      getAppUiState().isDarkMode
    )
  }

  private getDeleteSwipeColor(): string {
    return resolveOperationAccentColor(OperationIconKind.DELETE, getAppUiState().isDarkMode)
  }

  private getSwipeButtonHeight(): number {
    return this.isManuscriptMode ? 56 : 48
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
  private SessionGroupHeaderRow(groupKey: string, count: number) {
    Row() {
      Text(this.onGetGroupTitle(groupKey))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))

      Text(count.toString())
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .margin({ left: 8 })
    }
    .width('100%')
    .padding({ left: this.horizontalPadding, right: this.horizontalPadding, top: 6, bottom: 2 })
  }

  private handleSessionSwipeOffsetChange(sessionId: string, offset: number): void {
    if (offset > 12) {
      if (!this.swipeStartOpenIds.has(sessionId)) {
        this.swipeStartOpenIds.add(sessionId)
        this.swipeStartActiveId = sessionId
        this.swipeStartPlayTick += 1
      }
    } else if (offset <= 4) {
      this.swipeStartOpenIds.delete(sessionId)
      if (this.swipeStartActiveId === sessionId) {
        this.swipeStartActiveId = ''
      }
    }
    if (offset < -12) {
      if (!this.swipeEndOpenIds.has(sessionId)) {
        this.swipeEndOpenIds.add(sessionId)
        this.swipeEndActiveId = sessionId
        this.swipeEndPlayTick += 1
      }
    } else if (offset >= -4) {
      this.swipeEndOpenIds.delete(sessionId)
      if (this.swipeEndActiveId === sessionId) {
        this.swipeEndActiveId = ''
      }
    }
  }

  @Builder
  private FavoriteSwipeContent(session: ChatSession) {
    Column() {
      if (this.swipeStartActiveId === session.id) {
        OperationIcon({
          kind: session.isFavorite ? OperationIconKind.UNARCHIVE : OperationIconKind.ARCHIVE,
          iconSize: this.isManuscriptMode ? 20 : 18,
          playOnAppear: true,
          playTick: this.swipeStartPlayTick
        })
      } else {
        Image(resolveOperationIconResource(
          session.isFavorite ? OperationIconKind.UNARCHIVE : OperationIconKind.ARCHIVE,
          false
        ))
          .width(this.isManuscriptMode ? 20 : 18)
          .height(this.isManuscriptMode ? 20 : 18)
          .objectFit(ImageFit.Contain)
          .draggable(false)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
      }

      Text(session.isFavorite ? $r('app.string.menu_unarchive_short') : $r('app.string.menu_favorite'))
        .fontSize(this.isManuscriptMode ? 11 : 10.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.getFavoriteSwipeColor(session))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .margin({ top: 2 })
    }
    .width('100%')
    .height(this.getSwipeButtonHeight())
    .padding({ left: 3, right: 3 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private FavoriteSwipeButton(session: ChatSession) {
    Row() {
      Button({ type: ButtonType.Circle, stateEffect: false }) {
        this.FavoriteSwipeContent(session)
      }
      .width(this.getSwipeButtonHeight())
      .height(this.getSwipeButtonHeight())
      .padding(0)
      .backgroundColor(Color.Transparent)
      .attributeModifier(this.swipeButtonMaterial)
      .clip(false)
      .onClick(() => {
        this.sessionListScroller.closeAllSwipeActions()
        this.onToggleFavorite(session)
      })
    }
    .width(this.getSwipeButtonHeight() + (this.isManuscriptMode ? this.getEffectiveHorizontalPadding() : 18))
    .height('100%')
    .padding(this.isManuscriptMode ? { left: this.getEffectiveHorizontalPadding() } : { left: 10, right: 8, bottom: 2 })
    .justifyContent(this.isManuscriptMode ? FlexAlign.Start : FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .clip(false)
  }

  @Builder
  private DeleteSwipeContent(sessionId: string) {
    Column() {
      if (this.swipeEndActiveId === sessionId) {
        OperationIcon({
          kind: OperationIconKind.DELETE,
          iconSize: this.isManuscriptMode ? 20 : 18,
          playOnAppear: true,
          playTick: this.swipeEndPlayTick
        })
      } else {
        Image(resolveOperationIconResource(OperationIconKind.DELETE, false))
          .width(this.isManuscriptMode ? 20 : 18)
          .height(this.isManuscriptMode ? 20 : 18)
          .objectFit(ImageFit.Contain)
          .draggable(false)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
      }

      Text($r('app.string.delete'))
        .fontSize(this.isManuscriptMode ? 11 : 10.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.getDeleteSwipeColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .margin({ top: 2 })
    }
    .width('100%')
    .height(this.getSwipeButtonHeight())
    .padding({ left: 3, right: 3 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private DeleteSwipePanel(session: ChatSession) {
    Row() {
      Button({ type: ButtonType.Circle, stateEffect: false }) {
        this.DeleteSwipeContent(session.id)
      }
      .width(this.getSwipeButtonHeight())
      .height(this.getSwipeButtonHeight())
      .padding(0)
      .backgroundColor(Color.Transparent)
      .attributeModifier(this.swipeButtonMaterial)
      .clip(false)
      .onClick(() => {
        this.sessionListScroller.closeAllSwipeActions()
        this.onDeleteSession(session.id)
      })
    }
    .width(this.getSwipeButtonHeight() + (this.isManuscriptMode ? this.getEffectiveHorizontalPadding() : 18))
    .height('100%')
    .padding(this.isManuscriptMode ? { right: this.getEffectiveHorizontalPadding() } : { left: 8, right: 10, bottom: 2 })
    .justifyContent(this.isManuscriptMode ? FlexAlign.End : FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .clip(false)
  }

  @Builder
  private FavoriteFilterSummaryRow() {
    Row() {
      Row() {
        SymbolGlyph($r('sys.symbol.archivebox_fill'))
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
    }
    .width('100%')
    .height(32)
    .padding({ left: this.horizontalPadding, right: this.horizontalPadding })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private GroupedSessionHeaderRow(block: RepeatItem<SessionGroupBlock>) {
    Row() {
      Text(this.onGetGroupTitle(block.item.group.key))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))

      Text(block.item.group.sessions.length.toString())
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .margin({ left: 8 })
    }
    .width('100%')
    .padding({ left: this.horizontalPadding, right: this.horizontalPadding, top: 6, bottom: 2 })
  }

  @Builder
  private GroupedSessionRowItem(
    item: RepeatItem<ChatSession>,
    block: RepeatItem<SessionGroupBlock>
  ) {
    ListItem({ style: ListItemStyle.NONE }) {
      IndexSessionListItem({
        session: item.item,
        ordinal: block.item.group.firstOrdinal + item.index,
        isMultiSelectMode: this.isMultiSelectMode,
        isSelected: this.isMultiSelectMode && this.selectedIds.has(item.item.id),
        isActive: !this.isMultiSelectMode && item.item.id === this.activeSessionId,
        grouped: true,
        isFirstInGroup: item.index === 0,
        isLastInGroup: item.index === block.item.group.sessions.length - 1,
        onToggleSelection: this.onToggleSelection,
        onOpenSession: this.onOpenSession,
        onDeleteSession: this.onDeleteSession,
        onEnterMultiSelect: this.onEnterMultiSelect,
        onShareSession: this.onShareSession,
        onCopySessionLink: this.onCopySessionLink,
        onTogglePin: this.onTogglePin,
        onToggleFavorite: this.onToggleFavorite,
        onRegenerateTitle: this.onRegenerateTitle,
        onCustomizeIcon: this.onCustomizeIcon
      })
    }
    .swipeAction(this.isMultiSelectMode ? undefined : {
      start: {
        builder: (): void => {
          this.FavoriteSwipeButton(item.item)
        }
      },
      end: {
        builder: (): void => {
          this.DeleteSwipePanel(item.item)
        }
      },
      edgeEffect: SwipeEdgeEffect.None,
      onOffsetChange: (offset: number): void => {
        this.handleSessionSwipeOffsetChange(item.item.id, offset)
      }
    })
    .clip(false)
  }

  @Builder
  private SessionRowItem(row: RepeatItem<SessionFlatRow>) {
    ListItem({ style: ListItemStyle.NONE }) {
      if (row.item.session !== undefined) {
        Column() {
          IndexSessionListItem({
            session: row.item.session,
            ordinal: row.item.ordinal,
            isMultiSelectMode: this.isMultiSelectMode,
            isSelected: this.isMultiSelectMode && this.selectedIds.has(row.item.session.id),
            isActive: !this.isMultiSelectMode && row.item.session.id === this.activeSessionId,
            onToggleSelection: this.onToggleSelection,
            onOpenSession: this.onOpenSession,
            onDeleteSession: this.onDeleteSession,
            onEnterMultiSelect: this.onEnterMultiSelect,
            onShareSession: this.onShareSession,
            onCopySessionLink: this.onCopySessionLink,
            onTogglePin: this.onTogglePin,
            onToggleFavorite: this.onToggleFavorite,
            onRegenerateTitle: this.onRegenerateTitle,
            onCustomizeIcon: this.onCustomizeIcon
          })
        }
        .width('100%')
        .padding({ left: this.getEffectiveHorizontalPadding(), right: this.getEffectiveHorizontalPadding() })
      }
    }
    .margin(getListCardMargin(this.isManuscriptMode, row.item.indexInGroup))
    .swipeAction(this.isMultiSelectMode || row.item.session === undefined ? undefined : {
      start: {
        builder: (): void => {
          if (row.item.session !== undefined) {
            this.FavoriteSwipeButton(row.item.session)
          }
        }
      },
      end: {
        builder: (): void => {
          if (row.item.session !== undefined) {
            this.DeleteSwipePanel(row.item.session)
          }
        }
      },
      onOffsetChange: (offset: number): void => {
        if (row.item.session !== undefined) {
          this.handleSessionSwipeOffsetChange(row.item.session.id, offset)
        }
      }
    })
    .borderRadius(this.isManuscriptMode ? 0 : LIST_MATERIAL_CARD_RADIUS)
    .clip(false)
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

      if (this.pinnedDittoCards.length > 0) {
        ForEach(this.pinnedDittoCards, (card: DittoCard, index: number) => {
          ListItem({ style: ListItemStyle.NONE }) {
            Column() {
              DittoPinnedCardRow({
                card: card,
                compact: false,
                onOpenCard: (cardId: string): void => {
                  requestOpenDittoDesk(cardId)
                }
              })
            }
            .width('100%')
            .padding({ left: this.getEffectiveHorizontalPadding(), right: this.getEffectiveHorizontalPadding() })
          }
          .margin(getListCardMargin(this.isManuscriptMode, index))
          .borderRadius(this.isManuscriptMode ? 0 : LIST_MATERIAL_CARD_RADIUS)
          .clip(false)
        }, (card: DittoCard): string => `${card.id}_${card.status}_${card.createdAt}`)
      }

      if (this.isManuscriptMode) {
        Repeat<SessionFlatRow>(this.flatRows)
          .each((row: RepeatItem<SessionFlatRow>) => {
            this.SessionRowItem(row)
          })
          .key((item: SessionFlatRow): string => item.key)
          .templateId((item: SessionFlatRow): string => item.kind)
          .template('header', (row: RepeatItem<SessionFlatRow>) => {
            ListItem({ style: ListItemStyle.NONE }) {
              this.SessionGroupHeaderRow(row.item.groupKey, row.item.groupCount)
            }
            .focusable(false)
            .selectable(false)
          }, { cachedCount: 4 })
          .template('session', (row: RepeatItem<SessionFlatRow>) => {
            this.SessionRowItem(row)
          }, { cachedCount: 6 })
          .virtualScroll({ totalCount: this.flatRows.length, reusable: true })
      } else {
        Repeat<SessionGroupBlock>(this.groupBlocks)
          .each((block: RepeatItem<SessionGroupBlock>) => {
            if (block.item.kind === 'header') {
              ListItem({ style: ListItemStyle.NONE }) {
                this.GroupedSessionHeaderRow(block)
              }
              .focusable(false)
              .selectable(false)
            } else {
              // 每个日期/置顶分组共用一块大沉浸光感背板，显著减少同时渲染的 systemMaterial 材质节点数
              ListItemGroup({ style: ListItemGroupStyle.NONE }) {
                Repeat<ChatSession>(block.item.group.sessions)
                  .each((item: RepeatItem<ChatSession>) => {
                    this.GroupedSessionRowItem(item, block)
                  })
                  .key((session: ChatSession): string => session.id)
                  .virtualScroll({ totalCount: block.item.group.sessions.length, reusable: false })
              }
              .margin({
                left: this.getEffectiveHorizontalPadding(),
                right: this.getEffectiveHorizontalPadding(),
                top: 4,
                bottom: 12
              })
              .borderRadius(LIST_MATERIAL_CARD_RADIUS)
              .border({ width: 0.5, color: getAppUiState().themeDivider })
              .backgroundColor(Color.Transparent)
              .attributeModifier(this.groupCardMaterial)
              .divider({
                strokeWidth: 0.5,
                color: getAppUiState().themeDivider,
                startMargin: 58,
                endMargin: 12
              })
              .clip(true)
            }
          })
          .key((block: SessionGroupBlock): string => block.key)
      }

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
    .onScrollStart((): void => {
      closeConversationIconMountWindow()
    })
  }

  build() {
    ListMaterialScope({ content: (): void => this.SessionList() })
  }
}
