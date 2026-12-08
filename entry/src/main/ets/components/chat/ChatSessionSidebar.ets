import { uiMaterial } from '@kit.ArkUI'
import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode, HdsSideBar } from '@kit.UIDesignKit'
import { ChatSession } from '../../models/ChatModels'
import { SessionFilterType } from '../../pages/index/IndexPageTypes'
import { buildSessionGroupsForIndex, getFilteredSessionsForIndex, getSessionGroupTitle } from '../../pages/index/IndexSessionGroupHelper'
import { rebuildSessionListGroupViewModels, SessionListGroupViewModel, SessionListItemData } from '../../pages/index/IndexSessionListDataSource'
import { getAppUiState } from '../../state/AppUiState'
import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { getSessionPreviewBodyText } from '../../utils/ChatSessionDisplayHelper'
import { buildHdsTopNavigationTitleBarOptions, createChatTitleBarBlurOptions } from '../../utils/HdsVisualEffectUtil'
import { getAppMenuOptions, shouldUseWrappedMaterial } from '../../utils/WrappedMaterialSupport'
import { ImmersiveMaterialBackdrop } from '../ImmersiveMaterialBackdrop'
import { ChatSessionSidebarHeader, SIDEBAR_HEADER_HEIGHT } from './ChatSessionSidebarHeader'
import { ChatSidebarNavigation, SIDEBAR_DIVIDER_HEIGHT, SIDEBAR_TAB_HEIGHT, SIDEBAR_TAB_TRAVEL } from './ChatSidebarNavigation'
import { getSettingsTypography } from '../settings/SettingsTypography'

const SESSION_ROW_HEIGHT: number = 58
const GROUP_HEADING_MIN_HEIGHT: number = 36
const STATUS_ROW_HEIGHT: number = 44
const SIDEBAR_WIDTH: string = '75%'
// 向左、上、下适度外扩并由父容器裁切，仅保留沉浸光感材质右侧的高光白边。
const SIDEBAR_EDGE_OVERBLEED: number = 8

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
  @Event onToggleFavorite: (id: string) => Promise<boolean> = async (): Promise<boolean> => false
  @Event onDelete: (session: ChatSession, onDeleted: () => void) => void = () => {}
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
  private sessions: ChatSession[] = []
  private menuAnchor: Position | undefined = undefined

  aboutToAppear(): void {
    if (this.visible) void this.refreshSessions()
  }

  aboutToDisappear(): void {
    this.loadVersion++
  }

  @Monitor('visible')
  private onSidebarVisibilityChanged(): void {
    if (this.visible) void this.refreshSessions()
    else {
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

  private async toggleFavorite(session: ChatSession): Promise<void> {
    this.menuSessionId = ''
    const favorite = await this.onToggleFavorite(session.id)
    const item = this.sessions.find((entry: ChatSession): boolean => entry.id === session.id)
    if (item !== undefined) {
      item.isFavorite = favorite
      this.projectSessions()
    }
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
    this.loading = true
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
        this.sessions = []
        this.groups = []
        this.loadFailed = true
      }
    } finally {
      if (version === this.loadVersion) this.loading = false
    }
  }

  @Builder
  private SessionMenu(session: ChatSession) {
    Menu() {
      MenuItem({ startIcon: $r('sys.symbol.message'), content: $r('app.string.menu_open') })
        .onClick((): void => this.onSelect(session))
      MenuItem({ startIcon: session.isFavorite ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'),
        content: session.isFavorite ? $r('app.string.menu_unfavorite') : $r('app.string.menu_favorite') })
        .onClick((): void => { void this.toggleFavorite(session) })
      MenuItem({ startIcon: $r('sys.symbol.trash'), content: $r('app.string.delete') })
        .contentFontColor($r('app.color.status_error'))
        .onClick((): void => this.requestDelete(session))
    }
  }

  @Builder
  private SessionRow(session: ChatSession, preview: string) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text(session.title || $r('app.string.widget_new_chat_name'))
            .font(getSettingsTypography().itemTitle)
            .fontColor(getAppUiState().themeTextPrimary)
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

        if (session.isFavorite) {
          SymbolGlyph($r('sys.symbol.heart_fill')).fontSize(14)
            .fontColor([$r('app.color.status_error')]).accessibilityText($r('app.string.menu_favorite'))
        }
        if (session.id === this.activeSessionId) {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(17)
            .fontColor([getAppUiState().themePrimary])
            .accessibilityLevel('no')
        }
      }
      .width('100%')
    }
    .width('100%')
    .height(SESSION_ROW_HEIGHT)
    .padding({ left: 12, right: 12 })
    .borderRadius(10)
    .backgroundColor(Color.Transparent)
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
    Text(getSessionGroupTitle(key))
      .font(getSettingsTypography().fieldLabel).fontColor(getAppUiState().themeTextSecondary)
      .width('100%').padding({ left: 12, top: 14, bottom: 5 })
      .constraintSize({ minHeight: GROUP_HEADING_MIN_HEIGHT })
  }

  private getTitleBarOptions(): HdsNavigationTitleBarOptions {
    const options = createChatTitleBarBlurOptions((): void => this.Header())
    options.startPaddingVp = 0
    options.endPaddingVp = 0
    return buildHdsTopNavigationTitleBarOptions(options, this)
  }

  private get contentTop(): number {
    return this.topInset + SIDEBAR_HEADER_HEIGHT + 8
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
    return Math.max(this.bottomInset + 8,
      this.listHeight - this.contentTop - SIDEBAR_TAB_HEIGHT - SIDEBAR_DIVIDER_HEIGHT - historyHeight)
  }

  @Builder
  private SessionListBody() {
    List({ scroller: this.listScroller }) {
      ListItem({ style: ListItemStyle.NONE }) {
        ChatSidebarNavigation({ collapseDistance: this.navigationOffset, onOpenTab: this.onOpenTab })
      }
      .padding({ top: this.contentTop })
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
    .edgeEffect(EdgeEffect.Spring).scrollBar(BarState.Auto)
    .onSizeChange((_previous: SizeOptions, current: SizeOptions): void => { this.listHeight = Number(current.height) })
    .onDidScroll((): void => {
      const offset = Math.min(SIDEBAR_TAB_TRAVEL, Math.max(0, this.listScroller.currentOffset()?.yOffset ?? 0))
      if (offset !== this.navigationOffset) this.navigationOffset = offset
    })
  }

  private get topBackdropOverbleed(): number {
    return Math.ceil(Math.max(0, this.topInset)) + SIDEBAR_EDGE_OVERBLEED
  }

  private get bottomBackdropOverbleed(): number {
    return Math.ceil(Math.max(0, this.bottomInset)) + SIDEBAR_EDGE_OVERBLEED
  }

  private createSidebarMaterial(): uiMaterial.Material | undefined {
    // 厚度与光感统一跟随「卡片与按钮」的强 / 均衡 / 弱预设。
    return createAppImmersiveMaterial({
      materialColor: Color.Transparent,
      applyShadow: false,
      lightEffect: {}
    })
  }

  @Builder
  private SessionList() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack() {
        ImmersiveMaterialBackdrop({
          cornerRadius: 0,
          applyShadow: false,
          materialFactory: (): uiMaterial.Material | undefined => this.createSidebarMaterial()
        })
      }
      .width(`calc(100% + ${SIDEBAR_EDGE_OVERBLEED}vp)`)
      .height(`calc(100% + ${this.topBackdropOverbleed + this.bottomBackdropOverbleed}vp)`)
      .position({ x: -SIDEBAR_EDGE_OVERBLEED, y: -this.topBackdropOverbleed })
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no-hide-descendants')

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
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .border(shouldUseWrappedMaterial() ? undefined : {
      width: { right: 0.5 },
      color: getAppUiState().isDarkMode ? '#29FFFFFF' : '#40FFFFFF'
    })
  }

  @Builder
  private ContentPanel() {
    Stack() {
      this.content()
      if (this.visible) {
        Button({ type: ButtonType.Normal, stateEffect: false })
          .width('100%').height('100%').borderRadius(0)
          .backgroundColor(getAppUiState().isDarkMode ? '#661A1A1A' : '#33454545')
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
      sideBarColor: Color.Transparent,
      contentColor: getAppUiState().themeBackground,
      sideBarPanelBuilder: (): void => this.SessionList(),
      contentPanelBuilder: (): void => this.ContentPanel()
    })
    .width('100%').height('100%')
  }
}
