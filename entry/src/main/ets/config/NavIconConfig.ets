import {
  INDEX_TAB_ASSISTANTS,
  INDEX_TAB_CHAT,
  INDEX_TAB_KNOWLEDGE,
  INDEX_TAB_SETTINGS
} from '../pages/index/IndexTabsVisibilityHelper'

export enum NavIconKey {
  ASSISTANTS = 'assistants',
  CHATS = 'chats',
  KNOWLEDGE = 'knowledge',
  SETTINGS = 'settings',
  BALANCE = 'balance',
  SEARCH = 'search',
  EMBEDDING = 'embedding',
  RERANK = 'rerank',
  ARCHIVE = 'archive',
  REFRESH = 'refresh',
  INFO = 'info',
  ADD = 'add'
}

export function resolveNavIconResource(key: NavIconKey, active: boolean, white: boolean = false): Resource {
  if (key === NavIconKey.ADD && white) {
    return $r('app.media.nv_icon_add_white')
  }
  switch (key) {
    case NavIconKey.ASSISTANTS:
      return active ? $r('app.media.nv_icon_assistants_active') : $r('app.media.nv_icon_assistants')
    case NavIconKey.CHATS:
      return active ? $r('app.media.nv_icon_chats_active') : $r('app.media.nv_icon_chats')
    case NavIconKey.KNOWLEDGE:
      return active ? $r('app.media.nv_icon_knowledge_active') : $r('app.media.nv_icon_knowledge')
    case NavIconKey.SETTINGS:
      return active ? $r('app.media.nv_icon_settings_active') : $r('app.media.nv_icon_settings')
    case NavIconKey.BALANCE:
      return active ? $r('app.media.nv_icon_balance_active') : $r('app.media.nv_icon_balance')
    case NavIconKey.SEARCH:
      return active ? $r('app.media.nv_icon_search_active') : $r('app.media.nv_icon_search')
    case NavIconKey.EMBEDDING:
      return active ? $r('app.media.nv_icon_embedding_active') : $r('app.media.nv_icon_embedding')
    case NavIconKey.RERANK:
      return active ? $r('app.media.nv_icon_rerank_active') : $r('app.media.nv_icon_rerank')
    case NavIconKey.ARCHIVE:
      return active ? $r('app.media.nv_icon_archive_active') : $r('app.media.nv_icon_archive')
    case NavIconKey.REFRESH:
      return active ? $r('app.media.nv_icon_refresh_active') : $r('app.media.nv_icon_refresh')
    case NavIconKey.ADD:
      return active ? $r('app.media.nv_icon_add_active') : $r('app.media.nv_icon_add')
    case NavIconKey.INFO:
    default:
      return active ? $r('app.media.nv_icon_info_active') : $r('app.media.nv_icon_info')
  }
}

export function resolveNavIconActiveColor(key: NavIconKey, isDarkMode: boolean): string {
  switch (key) {
    case NavIconKey.ASSISTANTS:
    case NavIconKey.ADD:
      return isDarkMode ? '#B3A1FF' : '#5B3FE0'
    case NavIconKey.CHATS:
      return isDarkMode ? '#8FB2FF' : '#2458D6'
    case NavIconKey.KNOWLEDGE:
      return isDarkMode ? '#FFAD80' : '#C2410C'
    case NavIconKey.SETTINGS:
      return isDarkMode ? '#4FD8C6' : '#0D9488'
    case NavIconKey.BALANCE:
      return isDarkMode ? '#6FDCA6' : '#12804D'
    case NavIconKey.SEARCH:
      return isDarkMode ? '#7FDBFA' : '#0A7FAE'
    case NavIconKey.EMBEDDING:
      return isDarkMode ? '#FF94C2' : '#D02A72'
    case NavIconKey.RERANK:
    case NavIconKey.ARCHIVE:
      return isDarkMode ? '#FFCB7A' : '#A86400'
    case NavIconKey.REFRESH:
      return isDarkMode ? '#6FDCA6' : '#12804D'
    case NavIconKey.INFO:
    default:
      return isDarkMode ? '#AAB6C8' : '#475569'
  }
}

export function resolveNavIconAnimDurationMs(key: NavIconKey): number {
  switch (key) {
    case NavIconKey.ADD:
      return 1000
    case NavIconKey.SETTINGS:
    case NavIconKey.REFRESH:
      return 1100
    case NavIconKey.INFO:
      return 1200
    case NavIconKey.CHATS:
    case NavIconKey.SEARCH:
      return 1300
    case NavIconKey.ARCHIVE:
      return 1400
    case NavIconKey.EMBEDDING:
      return 1500
    case NavIconKey.ASSISTANTS:
    case NavIconKey.KNOWLEDGE:
    case NavIconKey.BALANCE:
    case NavIconKey.RERANK:
    default:
      return 1600
  }
}

export function resolveNavIconKeyByTabIndex(tabIndex: number): NavIconKey | undefined {
  if (tabIndex === INDEX_TAB_ASSISTANTS) return NavIconKey.ASSISTANTS
  if (tabIndex === INDEX_TAB_CHAT) return NavIconKey.CHATS
  if (tabIndex === INDEX_TAB_KNOWLEDGE) return NavIconKey.KNOWLEDGE
  if (tabIndex === INDEX_TAB_SETTINGS) return NavIconKey.SETTINGS
  return undefined
}
