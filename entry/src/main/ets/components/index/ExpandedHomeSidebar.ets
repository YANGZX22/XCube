import { ChatSession } from '../../models/ChatModels'
import { VisualEffectsMode } from '../../models/ThemeColors'
import { SessionFilterType, SessionGroupData } from '../../pages/index/IndexPageTypes'
import {
  buildSessionRenderKeyForIndex,
  getSessionGroupTitle
} from '../../pages/index/IndexSessionGroupHelper'
import {
  INDEX_TAB_ASSISTANTS,
  INDEX_TAB_CHAT,
  INDEX_TAB_KNOWLEDGE,
  INDEX_TAB_SETTINGS
} from '../../pages/index/IndexTabsVisibilityHelper'
import { getAppUiState } from '../../state/AppUiState'
import {
  formatSessionTitleForDisplay,
  getSessionPreviewBodyText,
  hasSessionDraftContent,
  SESSION_DRAFT_TAG_TEXT
} from '../../utils/ChatSessionDisplayHelper'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { MANUSCRIPT_BODY_FONT, MANUSCRIPT_HEADING_FONT } from '../../utils/ManuscriptVisualUtils'
import {
  APP_MENU_BORDER_RADIUS,
  APP_MENU_ITEM_FONT,
  createMenuSymbolIcon,
  getAppMenuOptions
} from '../../utils/WrappedMaterialSupport'

@ComponentV2
export struct ExpandedHomeSidebar {
  @Param widthVp: number = 264
  @Param topInsetVp: number = 0
  @Param bottomInsetVp: number = 0
  @Param currentTabIndex: number = INDEX_TAB_CHAT
  @Param activeSessionId: string = ''
  @Param sessionGroups: SessionGroupData[] = []
  @Param isLoading: boolean = false
  @Param searchText: string = ''
  @Param filterType: SessionFilterType = SessionFilterType.ALL
  @Param assistantName: string = ''
  @Param showAssistantSwitcher: boolean = false
  @Event onToggleCollapse: () => void = (): void => {}
  @Event onNewChat: () => void = (): void => {}
  @Event onSelectTab: (tabIndex: number) => void = (_tabIndex: number): void => {}
  @Event onOpenSession: (session: ChatSession) => void = (_session: ChatSession): void => {}
  @Event onSearchChange: (text: string) => void = (_text: string): void => {}
  @Event onToggleFilter: () => void = (): void => {}
  @Event onOpenBalance: () => void = (): void => {}
  @Event onOpenAssistantSwitcher: () => void = (): void => {}
  @Event onToggleFavorite: (session: ChatSession) => void = (_session: ChatSession): void => {}
  @Event onShareSession: (session: ChatSession) => void = (_session: ChatSession): void => {}
  @Event onDeleteSession: (sessionId: string) => void = (_sessionId: string): void => {}

  @Local private searchExpanded: boolean = false
  @Local private menuSessionId: string = ''
  private menuAnchor: Position | undefined = undefined

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get sidebarBackgroundColor(): ResourceColor {
    return getAppUiState().themeSurface
  }

  private get sidebarCardFillColor(): ResourceColor {
    if (this.isManuscriptMode) {
      return withColorAlpha(this.themePrimary, this.isDarkMode ? '1A' : '10')
    }
    return this.isDarkMode ? 'rgba(255,255,255,0.06)' : 'rgba(15,23,42,0.05)'
  }

  private get sidebarCardBorderColor(): ResourceColor {
    return getAppUiState().themeDivider
  }

  private get activeItemFillColor(): ResourceColor {
    if (this.isManuscriptMode) {
      return withColorAlpha(this.themePrimary, this.isDarkMode ? '22' : '16')
    }
    return this.isDarkMode ? 'rgba(255,255,255,0.09)' : withColorAlpha(this.themePrimary, '14')
  }

  private formatCompactRelativeTime(timestamp: number): string {
    if (timestamp <= 0) {
      return ''
    }
    const diffMs = Math.max(0, Date.now() - timestamp)
    const minutes = Math.floor(diffMs / 60000)
    if (minutes < 1) {
      return pickLocalizedText('刚刚', 'now')
    }
    if (minutes < 60) {
      return `${minutes}m`
    }
    const hours = Math.floor(minutes / 60)
    if (hours < 24) {
      return `${hours}h`
    }
    const days = Math.floor(hours / 24)
    if (days < 30) {
      return `${days}d`
    }
    const date = new Date(timestamp)
    return `${date.getMonth() + 1}/${date.getDate()}`
  }

  private isSessionActive(session: ChatSession): boolean {
    return this.currentTabIndex === INDEX_TAB_CHAT &&
      this.activeSessionId !== '' &&
      session.id === this.activeSessionId
  }

  private toggleSearchBar(): void {
    const next = !this.searchExpanded
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => {
      this.searchExpanded = next
    })
    if (!next && this.searchText !== '') {
      this.onSearchChange('')
    }
  }

  @Builder
  private HeaderIconButton(icon: () => Resource, active: () => boolean, label: ResourceStr, action: () => void) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      SymbolGlyph(icon())
        .fontSize(16)
        .fontColor([active() ? this.themePrimary : getAppUiState().themeTextSecondary])
    }
    .width(32)
    .height(32)
    .padding(0)
    .borderRadius(8)
    .backgroundColor(active() ? this.activeItemFillColor : Color.Transparent)
    .accessibilityText(typeof label === 'string' ? label : '')
    .onClick((): void => action())
  }

  @Builder
  private NavEntryRow(tabIndex: number, icon: Resource, activeIcon: Resource, label: Resource) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: 10 }) {
        SymbolGlyph(this.currentTabIndex === tabIndex ? activeIcon : icon)
          .fontSize(15)
          .fontColor([this.currentTabIndex === tabIndex ? this.themePrimary : getAppUiState().themeTextSecondary])

        Text(label)
          .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '')
          .fontSize(13.5)
          .fontWeight(this.currentTabIndex === tabIndex ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.currentTabIndex === tabIndex ? this.themePrimary : getAppUiState().themeTextPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(36)
    .padding({ left: 10, right: 10 })
    .borderRadius(9)
    .backgroundColor(this.currentTabIndex === tabIndex ? this.activeItemFillColor : Color.Transparent)
    .onClick((): void => {
      this.onSelectTab(tabIndex)
    })
  }

  @Builder
  private SessionContextMenu(session: ChatSession) {
    Menu() {
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.message')),
        content: $r('app.string.menu_open')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => {
          this.menuSessionId = ''
          this.onOpenSession(session)
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon(
          session.isFavorite ? $r('sys.symbol.archivebox_fill') : $r('sys.symbol.archivebox')
        ),
        content: session.isFavorite ? $r('app.string.menu_unfavorite') : $r('app.string.menu_favorite')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => {
          this.menuSessionId = ''
          this.onToggleFavorite(session)
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.share')),
        content: $r('app.string.menu_share')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => {
          this.menuSessionId = ''
          this.onShareSession(session)
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.trash'), $r('app.color.status_error')),
        content: $r('app.string.delete')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .contentFontColor($r('app.color.status_error'))
        .onClick((): void => {
          this.menuSessionId = ''
          this.onDeleteSession(session.id)
        })
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  @Builder
  private SessionRow(session: ChatSession) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Column({ space: 2 }) {
        Row({ space: 6 }) {
          Text(formatSessionTitleForDisplay(session.title))
            .fontFamily(this.isManuscriptMode ? MANUSCRIPT_HEADING_FONT : '')
            .fontSize(13.5)
            .fontWeight(this.isSessionActive(session) ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(this.isSessionActive(session) ? this.themePrimary : getAppUiState().themeTextPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          if (session.isFavorite) {
            SymbolGlyph($r('sys.symbol.archivebox_fill'))
              .fontSize(11)
              .fontColor([this.themePrimary])
          }

          Text(this.formatCompactRelativeTime(session.updatedAt))
            .fontSize(11)
            .fontColor(getAppUiState().themeTextTertiary)
            .maxLines(1)
            .flexShrink(0)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (hasSessionDraftContent(session) || getSessionPreviewBodyText(session) !== '') {
          Row({ space: 4 }) {
            if (hasSessionDraftContent(session)) {
              Text(SESSION_DRAFT_TAG_TEXT)
                .fontSize(9.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.themePrimary)
                .padding({ left: 4, right: 4, top: 0.5, bottom: 0.5 })
                .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '2A' : '1A'))
                .borderRadius(4)
                .flexShrink(0)
            }
            if (getSessionPreviewBodyText(session) !== '') {
              Text(getSessionPreviewBodyText(session))
                .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '')
                .fontSize(11.5)
                .fontColor(getAppUiState().themeTextSecondary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .borderRadius(9)
    .backgroundColor(this.isSessionActive(session) ? this.activeItemFillColor : Color.Transparent)
    .onClick((): void => {
      if (this.menuSessionId === '') {
        this.onOpenSession(session)
      }
    })
    .gesture(LongPressGesture().onAction((event: GestureEvent): void => {
      const touch = event.fingerList[0]
      this.menuAnchor = touch ? { x: touch.localX, y: touch.localY } : undefined
      this.menuSessionId = session.id
    }))
    .bindMenu(this.menuSessionId === session.id, this.SessionContextMenu(session), getAppMenuOptions({
      showInSubWindow: false,
      mask: false,
      anchorPosition: this.menuSessionId === session.id ? this.menuAnchor : undefined,
      onDisappear: (): void => {
        if (this.menuSessionId === session.id) {
          this.menuSessionId = ''
        }
      }
    }))
  }

  build() {
    Column() {
      // 顶部工具条：侧栏折叠、搜索、归档筛选与助手切换
      Row({ space: 4 }) {
        this.HeaderIconButton(
          (): Resource => $r('sys.symbol.open_sidebar'),
          (): boolean => false,
          pickLocalizedText('收起侧边栏', 'Collapse sidebar'),
          (): void => this.onToggleCollapse()
        )

        Blank().layoutWeight(1)

        if (this.showAssistantSwitcher && this.assistantName !== '') {
          Button({ type: ButtonType.Normal, stateEffect: true }) {
            Row({ space: 4 }) {
              Text(this.assistantName)
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(getAppUiState().themeTextSecondary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: 88 })
              SymbolGlyph($r('sys.symbol.chevron_down'))
                .fontSize(10)
                .fontColor([getAppUiState().themeTextTertiary])
            }
          }
          .height(28)
          .padding({ left: 8, right: 6 })
          .borderRadius(7)
          .backgroundColor(this.sidebarCardFillColor)
          .onClick((): void => this.onOpenAssistantSwitcher())
        }

        this.HeaderIconButton(
          (): Resource => $r('sys.symbol.creditcard'),
          (): boolean => false,
          pickLocalizedText('余额查询', 'Balance'),
          (): void => this.onOpenBalance()
        )

        this.HeaderIconButton(
          (): Resource => this.filterType === SessionFilterType.FAVORITE
            ? $r('sys.symbol.archivebox_fill')
            : $r('sys.symbol.archivebox'),
          (): boolean => this.filterType === SessionFilterType.FAVORITE,
          pickLocalizedText('归档对话', 'Archived chats'),
          (): void => this.onToggleFilter()
        )

        this.HeaderIconButton(
          (): Resource => $r('sys.symbol.magnifyingglass'),
          (): boolean => this.searchExpanded || this.searchText !== '',
          pickLocalizedText('搜索', 'Search'),
          (): void => this.toggleSearchBar()
        )
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: this.topInsetVp + 8, bottom: 8 })
      .alignItems(VerticalAlign.Center)

      // 顶部功能入口：新建对话、助手、知识库保持统一底色与排版
      Column({ space: 2 }) {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Row({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(15)
              .fontColor([getAppUiState().themeTextSecondary])

            Text($r('app.string.chat_new_conversation'))
              .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '')
              .fontSize(13.5)
              .fontWeight(FontWeight.Regular)
              .fontColor(getAppUiState().themeTextPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .height(36)
        .padding({ left: 10, right: 10 })
        .borderRadius(9)
        .backgroundColor(Color.Transparent)
        .onClick((): void => this.onNewChat())

        this.NavEntryRow(
          INDEX_TAB_ASSISTANTS,
          $r('sys.symbol.person'),
          $r('sys.symbol.person_fill'),
          $r('app.string.tab_assistants')
        )
        this.NavEntryRow(
          INDEX_TAB_KNOWLEDGE,
          $r('sys.symbol.externaldrive'),
          $r('sys.symbol.externaldrive_fill'),
          $r('app.string.tab_knowledge')
        )

        // 可展开搜索框
        if (this.searchExpanded) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(13)
              .fontColor([getAppUiState().themeTextTertiary])

            TextInput({
              text: this.searchText,
              placeholder: $r('app.string.search_sessions_placeholder')
            })
              .layoutWeight(1)
              .height(32)
              .fontSize(12.5)
              .fontColor(getAppUiState().themeTextPrimary)
              .placeholderColor(getAppUiState().themeTextTertiary)
              .backgroundColor(Color.Transparent)
              .padding({ left: 0, right: 0 })
              .onChange((value: string): void => this.onSearchChange(value))

            if (this.searchText !== '') {
              SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
                .fontSize(14)
                .fontColor([getAppUiState().themeTextTertiary])
                .onClick((): void => this.onSearchChange(''))
            }
          }
          .width('100%')
          .height(34)
          .margin({ top: 4 })
          .padding({ left: 10, right: 8 })
          .borderRadius(9)
          .backgroundColor(this.sidebarCardFillColor)
          .border({ width: 0.5, color: this.sidebarCardBorderColor })
          .alignItems(VerticalAlign.Center)
        }
      }
      .width('100%')
      .padding({ left: 10, right: 10, bottom: 8 })

      Divider()
        .strokeWidth(0.5)
        .color(getAppUiState().themeDivider)
        .margin({ left: 12, right: 12 })

      // 聊天历史列表
      List() {
        if (this.isLoading && this.sessionGroups.length === 0) {
          ListItem() {
            Row() {
              LoadingProgress()
                .width(24)
                .height(24)
                .color(this.themePrimary)
            }
            .width('100%')
            .height(64)
            .justifyContent(FlexAlign.Center)
          }
        } else if (this.sessionGroups.length === 0) {
          ListItem() {
            Text(this.searchText.trim() !== ''
              ? $r('app.string.no_search_results')
              : (this.filterType === SessionFilterType.FAVORITE
                ? $r('app.string.no_favorite_sessions')
                : $r('app.string.no_sessions')))
              .fontSize(12.5)
              .fontColor(getAppUiState().themeTextTertiary)
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ top: 32, bottom: 24, left: 16, right: 16 })
          }
        } else {
          ForEach(this.sessionGroups, (group: SessionGroupData) => {
            ListItem() {
              Text(getSessionGroupTitle(group.key))
                .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : '')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(getAppUiState().themeTextTertiary)
                .width('100%')
                .padding({ left: 10, right: 10, top: 10, bottom: 4 })
            }

            ForEach(group.sessions, (session: ChatSession) => {
              ListItem() {
                this.SessionRow(session)
              }
              .padding({ top: 1, bottom: 1 })
            }, (session: ChatSession): string =>
              `${buildSessionRenderKeyForIndex(session)}_${this.isSessionActive(session) ? '1' : '0'}`)
          }, (group: SessionGroupData): string =>
            `${group.key}_${group.sessions.length}_${this.activeSessionId}_${this.currentTabIndex}`)
        }
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 8, right: 8, top: 4, bottom: 8 })
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)

      // 底部常驻设置入口
      Divider()
        .strokeWidth(0.5)
        .color(getAppUiState().themeDivider)
        .margin({ left: 12, right: 12 })

      Column() {
        this.NavEntryRow(
          INDEX_TAB_SETTINGS,
          $r('sys.symbol.gearshape'),
          $r('sys.symbol.gearshape_fill'),
          $r('app.string.tab_settings')
        )
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 6, bottom: Math.max(10, this.bottomInsetVp) })
    }
    .width(this.widthVp)
    .height('100%')
    .backgroundColor(this.sidebarBackgroundColor)
  }
}
