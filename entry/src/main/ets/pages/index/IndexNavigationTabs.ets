import { INDEX_TAB_ASSISTANTS, INDEX_TAB_CHAT, INDEX_TAB_KNOWLEDGE, INDEX_TAB_SETTINGS } from './IndexTabsVisibilityHelper'

export const OPEN_TAB_FROM_CHAT_SIDEBAR: string = 'xcube.chatSidebar.openTab'
export const TOGGLE_EXPANDED_SIDEBAR: string = 'xcube.expanded.toggleSidebar'
export const OPEN_WORKSPACE_SPLIT_PANE: string = 'xcube.expanded.openWorkspaceSplitPane'
export const CLOSE_WORKSPACE_SPLIT_PANE: string = 'xcube.expanded.closeWorkspaceSplitPane'
export const WINDOW_BECAME_ACTIVE_EVENT: string = 'xcube.window.becameActive'

export interface WorkspaceSplitPaneRequest {
  sessionId: string
  sessionTitle: string
  initialPath: string
  initialView: string
}

export interface IndexNavigationTab {
  index: number
  icon: Resource
  activeIcon: Resource
  label: Resource
}

export const INDEX_NAVIGATION_TABS: IndexNavigationTab[] = [
  { index: INDEX_TAB_ASSISTANTS, icon: $r('sys.symbol.person'), activeIcon: $r('sys.symbol.person_fill'),
    label: $r('app.string.tab_assistants') },
  { index: INDEX_TAB_CHAT, icon: $r('sys.symbol.ellipsis_message'), activeIcon: $r('sys.symbol.ellipsis_message_fill'),
    label: $r('app.string.tab_chat') },
  { index: INDEX_TAB_KNOWLEDGE, icon: $r('sys.symbol.externaldrive'), activeIcon: $r('sys.symbol.externaldrive_fill'),
    label: $r('app.string.tab_knowledge') },
  { index: INDEX_TAB_SETTINGS, icon: $r('sys.symbol.gearshape'), activeIcon: $r('sys.symbol.gearshape_fill'),
    label: $r('app.string.tab_settings') }
]
