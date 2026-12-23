import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode, HdsSideBar } from '@kit.UIDesignKit'
import { ChatSession } from '../../models/ChatModels'
import { VisualEffectsMode } from '../../models/ThemeColors'
import { SessionFilterType } from '../../pages/index/IndexPageTypes'
import { buildSessionGroupsForIndex, getFilteredSessionsForIndex, getSessionGroupTitle } from '../../pages/index/IndexSessionGroupHelper'
import { rebuildSessionListGroupViewModels, SessionListGroupViewModel, SessionListItemData } from '../../pages/index/IndexSessionListDataSource'
import { getAppUiState } from '../../state/AppUiState'
import { getAppPageBackgroundColor } from '../AppThemeBackgroundLayer'
import { formatSessionTitleForDisplay, getSessionPreviewBodyText } from '../../utils/ChatSessionDisplayHelper'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { buildHdsTopNavigationTitleBarOptions, createChatTitleBarBlurOptions } from '../../utils/HdsVisualEffectUtil'
import { ensureManuscriptFonts, MANUSCRIPT_BODY_FONT, MANUSCRIPT_HEADING_FONT } from '../../utils/ManuscriptVisualUtils'
import {
  APP_MENU_BORDER_RADIUS,
  APP_MENU_ITEM_FONT,
  createMenuSymbolIcon,
  getAppMenuOptions
} from '../../utils/WrappedMaterialSupport'
import { ChatSessionSidebarHeader, SIDEBAR_HEADER_HEIGHT } from './ChatSessionSidebarHeader'
import { ChatSidebarNavigation, SIDEBAR_DIVIDER_HEIGHT, SIDEBAR_TAB_HEIGHT, SIDEBAR_TAB_TRAVEL } from './ChatSidebarNavigation'
import { DittoCard, DittoCardStatus } from '../../models/DittoModels'
import { DittoState, getDittoState } from '../../services/DittoService'
import { requestOpenDittoDesk } from '../../services/DittoSignals'
import { DittoPinnedCardRow } from '../ditto/DittoPinnedCardRow'
import { ConversationIcon } from '../ConversationIcon'
import { getSettingsTypography } from '../settings/SettingsTypography'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'

const SESSION_ROW_HEIGHT: number = 58
const GROUP_HEADING_MIN_HEIGHT: number = 36
const STATUS_ROW_HEIGHT: number = 44
const SIDEBAR_WIDTH: string = '75%'

@ComponentV2
export struct ChatSessionSidebar {
  @Param visible: boolean = false
  @Param searchExpanded: boolean = false
  @Param activeSessionId: string = ''
  @Param topInset: number = 0
  @Param bottomInset: number = 0
  @BuilderParam content: () => void
  @Event loadSessions: () => Promise<ChatSession[]> = async (): Promise<ChatSession[]> => []
  @Event onSelect: (session: ChatSession) => void = () => {}
  @Event onVisibleChange: (visible: boolean) => void = () => {}
  @Event onSearchExpandedChange: (expanded: boolean) => void = () => {}
  @Event onOpenTab: (index: number) => void = () => {}
  @Event onTogglePin: (session: ChatSession, onToggled: (pinned: boolean) => void) => void = () => {}
  @Event onCopySessionLink: (session: ChatSession) => void = () => {}
  @Event onToggleFavorite: (session: ChatSession, onToggled: (archived: boolean) => void) => void = () => {}
  @Event onDelete: (session: ChatSession, onDeleted: () => void) => void = () => {}
  @Event onRegenerateTitle: (session: ChatSession) => void = () => {}
  @Event onCustomizeIcon: (session: ChatSession) => void = () => {}
  @Local private searchText: string = ''
  @Local private filter: SessionFilterType = SessionFilterType.ALL
  @Local private menuSessionId: string = ''
  @Local private groups: SessionListGroupViewModel[] = []
  @Local private loading: boolean = true
  @Local private loadFailed: boolean = false
  @Local private navigationOffset: number = 0
  @Local private listHeight: number = 0
  private readonly listScroller: ListScroller = new ListScroller()
  private loadVersion: number = 0
  private deferredRefreshTimer: number = -1
  private sessions: ChatSession[] = []
  private menuAnchor: Position | undefined = undefined

  private dittoState: DittoState = getDittoState()

  @Computed
  private get pinnedDittoCards(): DittoCard[] {
    if (this.searchText.trim() !== '' || this.filter === SessionFilterType.FAVORITE) {
      return []
    }
    return this.dittoState.cards.filter((card: DittoCard) => card.status === DittoCardStatus.NEW)
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get manuscriptAccent(): string {
    return getAppUiState().isDarkMode ? '#C99A52' : '#B68235'
  }

  private get manuscriptAccentDeep(): string {
    return getAppUiState().isDarkMode ? '#D9B274' : '#8A6228'
  }

  aboutToAppear(): void {
    ensureManuscriptFonts()
    if (this.visible) void this.refreshSessions()
  }

  aboutToDisappear(): void {
    this.clearDeferredRefreshTimer()
    this.loadVersion++
  }

  private clearDeferredRefreshTimer(): void {
    if (this.deferredRefreshTimer !== -1) {
      clearTimeout(this.deferredRefreshTimer)
      this.deferredRefreshTimer = -1
    }
  }

  @Computed
  private get sessionListRefreshAt(): number {
    return getAppUiState().sessionListRefreshAt
  }

  @Monitor('sessionListRefreshAt')
  private onSessionListRefreshChanged(): void {
    if (this.visible && this.sessionListRefreshAt > 0) {
      void this.refreshSessions()
    }
  }

  @Monitor('visible')
  private onSidebarVisibilityChanged(): void {
    this.clearDeferredRefreshTimer()
    if (this.visible) {
      if (this.groups.length === 0) {
        void this.refreshSessions()
      } else {
        // 已有缓存列表时直接复用，待侧栏滑出动画结束后静默刷新，避免二次打开时整表拆建卡顿。
        this.deferredRefreshTimer = setTimeout((): void => {
          this.deferredRefreshTimer = -1
          if (this.visible) {
            void this.refreshSessions()
          }
        }, 240)
      }
    } else {
      this.loadVersion++
      this.menuSessionId = ''
    }
  }

  @Monitor('searchExpanded')
  private onSearchVisibilityChanged(): void {
    if (!this.searchExpanded && this.searchText !== '') this.setSearchText('')
  }

  private projectSessions(): void {
    const filtered = getFilteredSessionsForIndex(this.sessions, this.searchText, this.filter)
    this.groups = rebuildSessionListGroupViewModels(this.groups, buildSessionGroupsForIndex(filtered),
      [], false, this.activeSessionId)
  }

  private setSearchText(value: string): void {
    this.searchText = value
    this.projectSessions()
  }

  private toggleFilter(): void {
    this.filter = this.filter === SessionFilterType.FAVORITE ? SessionFilterType.ALL : SessionFilterType.FAVORITE
    this.projectSessions()
  }

  private requestTogglePin(session: ChatSession): void {
    this.menuSessionId = ''
    this.onTogglePin(session, (pinned: boolean): void => {
      const item = this.sessions.find((entry: ChatSession): boolean => entry.id === session.id)
      if (item !== undefined) {
        item.isPinned = pinned
        item.pinnedAt = pinned ? Date.now() : 0
        this.projectSessions()
      }
    })
  }

  private requestToggleArchive(session: ChatSession): void {
    this.menuSessionId = ''
    this.onToggleFavorite(session, (archived: boolean): void => {
      const item = this.sessions.find((entry: ChatSession): boolean => entry.id === session.id)
      if (item !== undefined) {
        item.isFavorite = archived
        this.projectSessions()
      }
    })
  }

  private requestDelete(session: ChatSession): void {
    this.menuSessionId = ''
    this.onDelete(session, (): void => {
      this.sessions = this.sessions.filter((entry: ChatSession): boolean => entry.id !== session.id)
      this.projectSessions()
    })
  }

  private async refreshSessions(): Promise<void> {
    const version = ++this.loadVersion
    const showLoadingSpinner = this.groups.length === 0
    if (showLoadingSpinner) {
      this.loading = true
    }
    this.loadFailed = false
    try {
      const sessions = await this.loadSessions()
      if (version === this.loadVersion) {
        this.sessions = sessions
        this.projectSessions()
      }
    } catch (error) {
      if (version === this.loadVersion) {
        console.error('ChatSessionSidebar', `Failed to load conversations: ${JSON.stringify(error)}`)
        if (showLoadingSpinner) {
          this.sessions = []
          this.groups = []
          this.loadFailed = true
        }
      }
    } finally {
      if (version === this.loadVersion) this.loading = false
    }
  }

  @Builder
  private SessionMenu(session: ChatSession) {
    Menu() {
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.message')),
        content: $r('app.string.menu_open')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => this.onSelect(session))
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.arrow_clockwise')),
        content: pickLocalizedText('重新生成标题', 'Regenerate Title')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => {
          this.menuSessionId = ''
          this.onRegenerateTitle(session)
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.paintbrush_pointed_waveform')),
        content: pickLocalizedText('自定义图标', 'Customize Icon')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => {
          this.menuSessionId = ''
          this.onCustomizeIcon(session)
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon(
          session.isPinned ? $r('sys.symbol.pin_slash') : $r('sys.symbol.pin')
        ),
        content: session.isPinned ? $r('app.string.menu_unpin') : $r('app.string.menu_pin')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => this.requestTogglePin(session))
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.link')),
        content: $r('app.string.menu_copy_link')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => {
          this.menuSessionId = ''
          this.onCopySessionLink(session)
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon(
          session.isFavorite ? $r('sys.symbol.archivebox_fill') : $r('sys.symbol.archivebox')
        ),
        content: session.isFavorite ? $r('app.string.menu_unfavorite') : $r('app.string.menu_favorite')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => this.requestToggleArchive(session))
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.trash'), $r('app.color.status_error')),
        content: $r('app.string.delete')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .contentFontColor($r('app.color.status_error'))
        .onClick((): void => this.requestDelete(session))
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  @Builder
  private SessionRow(session: ChatSession, preview: string) {
    Button({ type: ButtonType.Normal, stateEffect: !this.isManuscriptMode }) {
      Row({ space: 10 }) {
        if (this.isManuscriptMode && session.id === this.activeSessionId) {
          Column()
            .width(2)
            .height(28)
            .backgroundColor(this.manuscriptAccentDeep)
        }
        ConversationIcon({
          ownerId: session.id,
          iconCategory: session.iconCategory,
          fallbackTitle: session.title,
          iconSize: 30,
          animated: false
        })
        Column({ space: 3 }) {
          Text(formatSessionTitleForDisplay(session.title))
            .font(getSettingsTypography().itemTitle)
            .fontColor(this.isManuscriptMode && session.id === this.activeSessionId
              ? this.manuscriptAccentDeep
              : getAppUiState().themeTextPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (preview !== '') {
            Text(preview)
              .font(getSettingsTypography().subtitle)
              .fontColor(getAppUiState().themeTextSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (session.isPinned) {
          SymbolGlyph($r('sys.symbol.pin_fill')).fontSize(13)
            .fontColor([this.isManuscriptMode ? this.manuscriptAccentDeep : getAppUiState().themePrimary])
            .accessibilityText($r('app.string.menu_pin'))
        }
        if (session.isFavorite) {
          SymbolGlyph($r('sys.symbol.archivebox_fill')).fontSize(14)
            .fontColor([this.isManuscriptMode ? this.manuscriptAccentDeep : getAppUiState().themePrimary])
            .accessibilityText($r('app.string.menu_favorite'))
        }
        if (session.id === this.activeSessionId) {
          SymbolGlyph(this.isManuscriptMode ? $r('sys.symbol.bookmark_fill') : $r('sys.symbol.checkmark'))
            .fontSize(this.isManuscriptMode ? 14 : 17)
            .fontColor([this.isManuscriptMode ? this.manuscriptAccentDeep : getAppUiState().themePrimary])
            .accessibilityLevel('no')
        }
      }
      .width('100%')
    }
    .width('100%')
    .height(SESSION_ROW_HEIGHT)
    .padding({ left: 12, right: 12 })
    .borderRadius(this.isManuscriptMode ? 0 : 10)
    .backgroundColor(this.isManuscriptMode && session.id === this.activeSessionId
      ? withColorAlpha(this.manuscriptAccent, getAppUiState().isDarkMode ? '1E' : '14')
      : Color.Transparent)
    .accessibilitySelected(session.id === this.activeSessionId)
    .onClick((): void => {
      if (this.menuSessionId === '') this.onSelect(session)
    })
    .gesture(LongPressGesture().onAction((event: GestureEvent): void => {
      const touch = event.fingerList[0]
      this.menuAnchor = touch ? { x: touch.localX, y: touch.localY } : undefined
      this.menuSessionId = session.id
    }))
    // 长按上下文菜单会抢走宿主窗口焦点，导致沉浸侧栏切成不透明的失焦底色。
    .bindMenu(this.menuSessionId === session.id, this.SessionMenu(session), getAppMenuOptions({
      showInSubWindow: false, mask: false,
      anchorPosition: this.menuSessionId === session.id ? this.menuAnchor : undefined,
      onDisappear: (): void => {
        if (this.menuSessionId === session.id) this.menuSessionId = ''
      }
    }))
  }

  @Builder
  private Header() {
    ChatSessionSidebarHeader({
      expanded: this.searchExpanded,
      favoritesOnly: this.filter === SessionFilterType.FAVORITE,
      query: this.searchText,
      onExpand: (expanded: boolean): void => this.onSearchExpandedChange(expanded),
      onQuery: (text: string): void => this.setSearchText(text),
      onFavorites: (): void => this.toggleFilter(),
      onClose: (): void => this.onVisibleChange(false)
    })
  }

  @Builder
  private GroupHeading(key: string) {
    if (this.isManuscriptMode) {
      Text(getSessionGroupTitle(key))
        .fontFamily(MANUSCRIPT_BODY_FONT)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .letterSpacing(1.2)
        .fontColor(this.manuscriptAccentDeep)
        .width('100%')
        .padding({ left: 12, top: 14, bottom: 5 })
        .constraintSize({ minHeight: GROUP_HEADING_MIN_HEIGHT })
    } else {
      Text(getSessionGroupTitle(key))
        .font(getSettingsTypography().fieldLabel).fontColor(getAppUiState().themeTextSecondary)
        .width('100%').padding({ left: 12, top: 14, bottom: 5 })
        .constraintSize({ minHeight: GROUP_HEADING_MIN_HEIGHT })
    }
  }

  private getTitleBarOptions(): HdsNavigationTitleBarOptions {
    const options = createChatTitleBarBlurOptions((): void => this.Header())
    options.startPaddingVp = 0
    options.endPaddingVp = 0
    return buildHdsTopNavigationTitleBarOptions(options, this)
  }

  private get contentTop(): number {
    return this.isManuscriptMode ? 4 : this.topInset + SIDEBAR_HEADER_HEIGHT + 8
  }

  private get emptyLabel(): Resource {
    if (this.loadFailed) return $r('app.string.action_failed_retry')
    if (this.searchText.trim() !== '') return $r('app.string.no_search_results')
    return this.filter === SessionFilterType.FAVORITE ? $r('app.string.no_favorite_sessions') : $r('app.string.no_sessions')
  }

  private get listEndInset(): number {
    // 短列表也要能滑完导航的收拢行程。长列表只需留出底部安全区。
    const historyHeight = this.loading || this.groups.length === 0 ? STATUS_ROW_HEIGHT :
      this.groups.reduce((height: number, group: SessionListGroupViewModel): number =>
        height + GROUP_HEADING_MIN_HEIGHT + group.dataSource.totalCount() * SESSION_ROW_HEIGHT, 0)
    const minBottom = this.isManuscriptMode ? 12 : this.bottomInset + 8
    return Math.max(minBottom,
      this.listHeight - this.contentTop - SIDEBAR_TAB_HEIGHT - SIDEBAR_DIVIDER_HEIGHT - historyHeight)
  }

  @Builder
  private SessionListBody() {
    List({ scroller: this.listScroller }) {
      ListItem({ style: ListItemStyle.NONE }) {
        ChatSidebarNavigation({ collapseDistance: this.navigationOffset, onOpenTab: this.onOpenTab })
      }
      .padding({ top: this.contentTop })
      if (this.pinnedDittoCards.length > 0) {
        ForEach(this.pinnedDittoCards, (card: DittoCard) => {
          ListItem({ style: ListItemStyle.NONE }) {
            DittoPinnedCardRow({
              card: card,
              compact: true,
              onOpenCard: (cardId: string): void => {
                this.onVisibleChange(false)
                requestOpenDittoDesk(cardId)
              }
            })
          }
          .padding({ top: 4, bottom: 4 })
        }, (card: DittoCard): string => `${card.id}_${card.status}_${card.createdAt}`)
      }
      if (!this.loading && this.groups.length > 0) {
        ForEach(this.groups, (group: SessionListGroupViewModel) => {
          ListItemGroup({ header: this.GroupHeading(group.key) }) {
            LazyForEach(group.dataSource, (item: SessionListItemData) => {
              ListItem({ style: ListItemStyle.NONE }) {
                this.SessionRow(item.session, getSessionPreviewBodyText(item.session))
              }
            }, (item: SessionListItemData): string => item.key)
          }
          .divider({ strokeWidth: 0.5, color: getAppUiState().themeDivider, startMargin: 12, endMargin: 12 })
        }, (group: SessionListGroupViewModel): string => group.key)
        if (this.isManuscriptMode) {
          ListItem({ style: ListItemStyle.NONE }) {
            Row() {
              Text('❦')
                .fontFamily(MANUSCRIPT_HEADING_FONT)
                .fontSize(16)
                .fontColor(this.manuscriptAccent)
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ top: 14, bottom: 10 })
          }
        }
      } else if (this.visible) {
        ListItem({ style: ListItemStyle.NONE }) {
          Stack() {
            if (this.loading) {
              LoadingProgress().width(28).height(28).color(getAppUiState().themePrimary)
                .accessibilityText($r('app.string.loading'))
            } else {
              Text(this.emptyLabel)
                .font(getSettingsTypography().itemTitle).fontColor(getAppUiState().themeTextSecondary)
                .textAlign(TextAlign.Center)
            }
          }
          .width('100%').height(STATUS_ROW_HEIGHT)
        }
      }
    }
    .width('100%').height('100%').padding({ left: 12, right: 12 })
    .contentEndOffset(this.listEndInset)
    .cachedCount(6)
    .edgeEffect(EdgeEffect.Spring).scrollBar(BarState.Auto)
    .onSizeChange((_previous: SizeOptions, current: SizeOptions): void => { this.listHeight = Number(current.height) })
    .onDidScroll((): void => {
      const offset = Math.min(SIDEBAR_TAB_TRAVEL, Math.max(0, this.listScroller.currentOffset()?.yOffset ?? 0))
      if (offset !== this.navigationOffset) this.navigationOffset = offset
    })
  }

  @Builder
  private ManuscriptBookmarkSidebar() {
    // 手稿模式下弃用沉浸光感与外围投影，改为平铺通高的纸质书签面板。
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        this.Header()
        Divider()
          .strokeWidth(0.5)
          .color(getAppUiState().themeDivider)
          .margin({ left: 14, right: 14 })
        Column() {
          this.SessionListBody()
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .padding({
        top: this.topInset,
        bottom: this.bottomInset,
        left: 4,
        right: 4
      })

      // 左侧书脊金线
      Column()
        .width(3)
        .height('100%')
        .backgroundColor(this.manuscriptAccent)
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')

      // 右侧内缩双线边栏（手稿书签压纹线）
      Column()
        .width(0.5)
        .height('100%')
        .backgroundColor(withColorAlpha(this.manuscriptAccent, getAppUiState().isDarkMode ? '38' : '44'))
        .position({ x: '100%', y: 0 })
        .translate({ x: -5 })
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')

      // 顶部燕尾丝带书签标
      Polygon({ width: 12, height: 18 })
        .points([[0, 0], [12, 0], [12, 18], [6, 12], [0, 18]])
        .fill(this.manuscriptAccent)
        .position({ x: '100%', y: this.topInset })
        .translate({ x: -30 })
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeSurface)
    .border({
      width: { right: 1 },
      color: withColorAlpha(this.manuscriptAccent, getAppUiState().isDarkMode ? '66' : '88')
    })
    .clip(true)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  private SessionList() {
    if (this.isManuscriptMode) {
      this.ManuscriptBookmarkSidebar()
    } else {
      Column() {
        HdsNavigation() {
          this.SessionListBody()
        }
        .width('100%').height('100%').backgroundColor(Color.Transparent)
        .titleBar(this.getTitleBarOptions())
        .titleMode(HdsNavigationTitleMode.MINI)
        .hideBackButton(true).hideToolBar(true).mode(NavigationMode.Stack)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
      }
      .width('100%').height('100%').clip(true)
      .backgroundColor(getAppUiState().themeSurface)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .border({
        width: { right: 0.5 },
        color: getAppUiState().themeDivider
      })
    }
  }

  @Builder
  private ContentPanel() {
    Stack() {
      this.content()
      if (this.visible) {
        Button({ type: ButtonType.Normal, stateEffect: false })
          .width('100%').height('100%').borderRadius(0)
          .backgroundColor(this.isManuscriptMode
            ? (getAppUiState().isDarkMode ? '#7014110E' : '#2E3B2E1E')
            : (getAppUiState().isDarkMode ? '#661A1A1A' : '#33454545'))
          .accessibilityLevel('no')
          .onClick(() => this.onVisibleChange(false))
          .transition(TransitionEffect.OPACITY.animation({ duration: 180 }))
      }
    }
    .width('100%').height('100%')
  }

  build() {
    HdsSideBar({
      isShowSideBar: this.visible,
      $isShowSideBar: (visible: boolean): void => this.onVisibleChange(visible),
      sideBarContainerType: SideBarContainerType.Overlay,
      sideBarPosition: SideBarPosition.Start,
      sideBarWidth: SIDEBAR_WIDTH,
      minSideBarWidth: SIDEBAR_WIDTH,
      maxSideBarWidth: SIDEBAR_WIDTH,
      isSideBarBlur: false,
      contentAreaMask: false,
      scaleContentEnabled: false,
      sideBarColor: getAppUiState().themeSurface,
      contentColor: getAppPageBackgroundColor(true),
      sideBarPanelBuilder: (): void => this.SessionList(),
      contentPanelBuilder: (): void => this.ContentPanel()
    })
    .width('100%').height('100%')
  }
}
