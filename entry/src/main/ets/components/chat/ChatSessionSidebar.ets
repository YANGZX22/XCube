import { uiMaterial } from '@kit.ArkUI'
import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode, HdsSideBar } from '@kit.UIDesignKit'
import { ChatSession } from '../../models/ChatModels'
import { SessionFilterType } from '../../pages/index/IndexPageTypes'
import { buildSessionGroupsForIndex, getFilteredSessionsForIndex, getSessionGroupTitle } from '../../pages/index/IndexSessionGroupHelper'
import { rebuildSessionListGroupViewModels, SessionListGroupViewModel, SessionListItemData } from '../../pages/index/IndexSessionListDataSource'
import { getAppUiState } from '../../state/AppUiState'
import { getSessionPreviewBodyText } from '../../utils/ChatSessionDisplayHelper'
import { buildHdsTopNavigationTitleBarOptions, createChatTitleBarBlurOptions } from '../../utils/HdsVisualEffectUtil'
import { getPopupMaterial } from '../../utils/WrappedMaterialSupport'
import { ImmersiveMaterialBackdrop } from '../ImmersiveMaterialBackdrop'
import { ChatSessionSidebarHeader, SIDEBAR_HEADER_HEIGHT } from './ChatSessionSidebarHeader'
import { getSettingsTypography } from '../settings/SettingsTypography'

const SESSION_ROW_HEIGHT: number = 58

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
  @Event onToggleFavorite: (id: string) => Promise<boolean> = async (): Promise<boolean> => false
  @Event onDelete: (session: ChatSession, onDeleted: () => void) => void = () => {}
  @Local private searchText: string = ''
  @Local private filter: SessionFilterType = SessionFilterType.ALL
  @Local private menuSessionId: string = ''
  @Local private groups: SessionListGroupViewModel[] = []
  @Local private loading: boolean = false
  @Local private loadFailed: boolean = false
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
    .bindMenu(this.menuSessionId === session.id, this.SessionMenu(session), {
      showInSubWindow: false, mask: false, systemMaterial: getPopupMaterial(),
      anchorPosition: this.menuSessionId === session.id ? this.menuAnchor : undefined,
      onDisappear: (): void => {
        if (this.menuSessionId === session.id) this.menuSessionId = ''
      }
    })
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
  }

  private getTitleBarOptions(): HdsNavigationTitleBarOptions {
    return buildHdsTopNavigationTitleBarOptions(createChatTitleBarBlurOptions((): void => this.Header()), this)
  }

  private get contentTop(): number {
    return this.topInset + SIDEBAR_HEADER_HEIGHT + 8
  }

  private get emptyLabel(): Resource {
    if (this.loadFailed) return $r('app.string.action_failed_retry')
    if (this.searchText.trim() !== '') return $r('app.string.no_search_results')
    return this.filter === SessionFilterType.FAVORITE ? $r('app.string.no_favorite_sessions') : $r('app.string.no_sessions')
  }

  @Builder
  private SessionListBody() {
    Stack({ alignContent: Alignment.Top }) {
      if (!this.loading && this.groups.length > 0) {
        List() {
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
        }
        .width('100%').height('100%').padding({ left: 12, right: 12 })
        .contentStartOffset(this.contentTop)
        .contentEndOffset(this.bottomInset + 8)
        .edgeEffect(EdgeEffect.Spring).scrollBar(BarState.Auto)
      } else if (this.loading) {
        LoadingProgress().width(28).height(28).color(getAppUiState().themePrimary)
          .align(Alignment.Top).margin({ top: this.contentTop + 8 })
          .accessibilityText($r('app.string.loading'))
      } else {
        Text(this.emptyLabel)
          .font(getSettingsTypography().itemTitle)
          .fontColor(getAppUiState().themeTextSecondary)
          .width('100%').textAlign(TextAlign.Center)
          .margin({ top: this.contentTop + 8 })
      }
    }
    .width('100%').height('100%')
  }

  @Builder
  private SessionList() {
    Stack() {
      ImmersiveMaterialBackdrop({ cornerRadius: 0, materialStyle: uiMaterial.ImmersiveStyle.REGULAR, applyShadow: false })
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
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  @Builder
  private ContentPanel() {
    Stack() {
      this.content()
      if (this.visible) {
        Button({ type: ButtonType.Normal, stateEffect: false })
          .width('100%').height('100%').borderRadius(0)
          .backgroundColor(getAppUiState().isDarkMode ? '#99222222' : '#66454545')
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
      sideBarWidth: '82%',
      maxSideBarWidth: 320,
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
