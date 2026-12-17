import { VisualEffectsMode } from '../../models/ThemeColors'
import { NavIconKey, resolveNavIconActiveColor, resolveNavIconKeyByTabIndex } from '../../config/NavIconConfig'
import { INDEX_NAVIGATION_TABS, IndexNavigationTab } from '../../pages/index/IndexNavigationTabs'
import { INDEX_TAB_CHAT } from '../../pages/index/IndexTabsVisibilityHelper'
import { getAppUiState } from '../../state/AppUiState'
import { NavIcon } from '../NavIcon'
import { getSettingsTypography } from '../settings/SettingsTypography'

export const SIDEBAR_TAB_HEIGHT: number = 44
export const SIDEBAR_TAB_TRAVEL: number = SIDEBAR_TAB_HEIGHT * (INDEX_NAVIGATION_TABS.length - 1)
export const SIDEBAR_DIVIDER_HEIGHT: number = 12
const ICON_WIDTH: number = 24

@ComponentV2
export struct ChatSidebarNavigation {
  @Param collapseDistance: number = 0
  @Event onOpenTab: (index: number) => void = () => {}
  @Local private widthVp: number = 0

  private get cellWidth(): number {
    return this.widthVp / INDEX_NAVIGATION_TABS.length
  }

  // 先把图标横向分开，随后四个按钮可以在各自的列内靠拢。
  private get spread(): number {
    return Math.min(1, 2 * this.collapseDistance / SIDEBAR_TAB_TRAVEL)
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get manuscriptAccentDeep(): string {
    return getAppUiState().isDarkMode ? '#D9B274' : '#8A6228'
  }

  private tabColor(index: number): string {
    if (index === INDEX_TAB_CHAT) {
      return this.isManuscriptMode
        ? this.manuscriptAccentDeep
        : resolveNavIconActiveColor(NavIconKey.CHATS, getAppUiState().isDarkMode)
    }
    return getAppUiState().themeTextPrimary
  }

  private resolveTabNavIconKey(index: number): NavIconKey {
    return resolveNavIconKeyByTabIndex(index) ?? NavIconKey.CHATS
  }

  @Builder
  private Tab(tab: IndexNavigationTab) {
    Button({ type: ButtonType.Normal, stateEffect: !this.isManuscriptMode }) {
      Row({ space: 8 }) {
        Stack() {
          if (this.isManuscriptMode) {
            SymbolGlyph(tab.index === INDEX_TAB_CHAT ? tab.activeIcon : tab.icon)
              .renderingStrategy(SymbolRenderingStrategy.SINGLE)
              .fontSize(18)
              .fontColor([this.tabColor(tab.index)])
          } else {
            NavIcon({
              iconKey: this.resolveTabNavIconKey(tab.index),
              iconSize: 21,
              active: tab.index === INDEX_TAB_CHAT,
              animated: false
            })
          }
        }
        .width(ICON_WIDTH).height(ICON_WIDTH).clip(false)
        if (this.spread < 1) {
          Text(tab.label)
            .font(getSettingsTypography().itemTitle)
            .fontColor(this.tabColor(tab.index))
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .opacity(1 - this.spread)
        }
      }
      .width('100%')
    }
    .id('chat_sidebar_tab_' + tab.index)
    .width(this.widthVp > 0 ? this.widthVp + (this.cellWidth - this.widthVp) * this.spread : '100%')
    .height(SIDEBAR_TAB_HEIGHT).borderRadius(this.isManuscriptMode ? 0 : 10).backgroundColor(Color.Transparent)
    .padding({ left: 12 * (1 - this.spread) + Math.max(0, (this.cellWidth - ICON_WIDTH) / 2) * this.spread, right: 0 })
    .position({ x: tab.index * this.cellWidth * this.spread,
      y: this.collapseDistance + tab.index * SIDEBAR_TAB_HEIGHT * (1 - this.collapseDistance / SIDEBAR_TAB_TRAVEL) })
    .accessibilityText(tab.label).accessibilitySelected(tab.index === INDEX_TAB_CHAT)
    .onClick((): void => this.onOpenTab(tab.index))
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        ForEach(INDEX_NAVIGATION_TABS, (tab: IndexNavigationTab) => {
          this.Tab(tab)
        }, (tab: IndexNavigationTab): string => tab.index.toString())
      }
      .width('100%').height(SIDEBAR_TAB_HEIGHT + SIDEBAR_TAB_TRAVEL)
      .onSizeChange((_previous: SizeOptions, current: SizeOptions): void => {
        this.widthVp = Number(current.width)
      })
      Row() {
        Divider().strokeWidth(this.isManuscriptMode ? 0.5 : 1).color(getAppUiState().themeDivider)
      }
      .width('100%').height(SIDEBAR_DIVIDER_HEIGHT).padding({ left: 12, right: 12 })
    }
    .width('100%')
  }
}
