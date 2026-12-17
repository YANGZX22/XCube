import { SettingsRouteName } from './SettingsRouteName'

export enum SettingsIconKey {
  PROVIDERS = 'providers',
  MODELS = 'models',
  APPEARANCE = 'appearance',
  TOOLS = 'tools',
  SYSTEM_PROMPT = 'system_prompt',
  CHAT = 'chat',
  READ_ALOUD = 'read_aloud',
  SMART_GRIP = 'smart_grip',
  LANGUAGES = 'languages',
  NOTIFICATIONS = 'notifications',
  EXPORT = 'export',
  IMPORT = 'import',
  WEBDAV = 'webdav',
  USAGE = 'usage',
  ABOUT = 'about'
}

export function resolveSettingsIconKeyByRoute(routeName: string): SettingsIconKey {
  switch (routeName) {
    case SettingsRouteName.MODEL_MANAGE: return SettingsIconKey.PROVIDERS
    case SettingsRouteName.DEFAULT_MODEL: return SettingsIconKey.MODELS
    case SettingsRouteName.THEME_MODE: return SettingsIconKey.APPEARANCE
    case SettingsRouteName.TOOLS_CENTER: return SettingsIconKey.TOOLS
    case SettingsRouteName.SYSTEM_PROMPT: return SettingsIconKey.SYSTEM_PROMPT
    case SettingsRouteName.CHAT_INPUT: return SettingsIconKey.CHAT
    case SettingsRouteName.TTS: return SettingsIconKey.READ_ALOUD
    case SettingsRouteName.HAND_ADAPTIVE: return SettingsIconKey.SMART_GRIP
    case SettingsRouteName.LANGUAGE: return SettingsIconKey.LANGUAGES
    case SettingsRouteName.NOTIFICATION: return SettingsIconKey.NOTIFICATIONS
    case SettingsRouteName.EXPORT_DATA: return SettingsIconKey.EXPORT
    case SettingsRouteName.IMPORT_DATA: return SettingsIconKey.IMPORT
    case SettingsRouteName.WEBDAV_SYNC: return SettingsIconKey.WEBDAV
    case SettingsRouteName.USAGE_STATS: return SettingsIconKey.USAGE
    case SettingsRouteName.ABOUT:
    default:
      return SettingsIconKey.ABOUT
  }
}

export function resolveSettingsIconResource(key: SettingsIconKey): Resource {
  switch (key) {
    case SettingsIconKey.PROVIDERS: return $r('app.media.set_icon_providers')
    case SettingsIconKey.MODELS: return $r('app.media.set_icon_models')
    case SettingsIconKey.APPEARANCE: return $r('app.media.set_icon_appearance')
    case SettingsIconKey.TOOLS: return $r('app.media.set_icon_tools')
    case SettingsIconKey.SYSTEM_PROMPT: return $r('app.media.set_icon_system_prompt')
    case SettingsIconKey.CHAT: return $r('app.media.set_icon_chat')
    case SettingsIconKey.READ_ALOUD: return $r('app.media.set_icon_read_aloud')
    case SettingsIconKey.SMART_GRIP: return $r('app.media.set_icon_smart_grip')
    case SettingsIconKey.LANGUAGES: return $r('app.media.set_icon_languages')
    case SettingsIconKey.NOTIFICATIONS: return $r('app.media.set_icon_notifications')
    case SettingsIconKey.EXPORT: return $r('app.media.set_icon_export')
    case SettingsIconKey.IMPORT: return $r('app.media.set_icon_import')
    case SettingsIconKey.WEBDAV: return $r('app.media.set_icon_webdav')
    case SettingsIconKey.USAGE: return $r('app.media.set_icon_usage')
    case SettingsIconKey.ABOUT:
    default:
      return $r('app.media.set_icon_about')
  }
}

export function resolveSettingsIconTileColorHex(key: SettingsIconKey): string {
  switch (key) {
    case SettingsIconKey.PROVIDERS:
    case SettingsIconKey.SYSTEM_PROMPT:
      return '#7C5CFF'
    case SettingsIconKey.MODELS:
    case SettingsIconKey.IMPORT:
      return '#3D7BFF'
    case SettingsIconKey.LANGUAGES:
    case SettingsIconKey.WEBDAV:
      return '#22C3F5'
    case SettingsIconKey.CHAT:
    case SettingsIconKey.EXPORT:
      return '#1FAE6B'
    case SettingsIconKey.APPEARANCE:
    case SettingsIconKey.USAGE:
      return '#FFB23E'
    case SettingsIconKey.SMART_GRIP:
      return '#FF7A30'
    case SettingsIconKey.READ_ALOUD:
      return '#FF4F9A'
    case SettingsIconKey.NOTIFICATIONS:
      return '#F04438'
    case SettingsIconKey.TOOLS:
    case SettingsIconKey.ABOUT:
    default:
      return '#64748B'
  }
}

export function resolveSettingsIconOpaqueTileHex(key: SettingsIconKey, isDarkMode: boolean): string {
  switch (key) {
    case SettingsIconKey.APPEARANCE:
      return isDarkMode ? '#54422A' : '#FFF4E4'
    case SettingsIconKey.TOOLS:
      return isDarkMode ? '#2F343D' : '#E9ECEF'
    case SettingsIconKey.CHAT:
      return isDarkMode ? '#1E4135' : '#E0F4EA'
    default:
      return ''
  }
}

export function resolveSettingsIconAnimDurationMs(key: SettingsIconKey): number {
  switch (key) {
    case SettingsIconKey.ABOUT: return 1200
    case SettingsIconKey.PROVIDERS:
    case SettingsIconKey.TOOLS:
      return 1300
    case SettingsIconKey.EXPORT:
    case SettingsIconKey.IMPORT:
      return 1400
    case SettingsIconKey.SYSTEM_PROMPT:
    case SettingsIconKey.NOTIFICATIONS:
      return 1600
    case SettingsIconKey.READ_ALOUD: return 1660
    case SettingsIconKey.CHAT: return 1680
    case SettingsIconKey.MODELS: return 1760
    case SettingsIconKey.LANGUAGES:
      return 1170
    case SettingsIconKey.USAGE:
      return 1800
    case SettingsIconKey.APPEARANCE:
    case SettingsIconKey.SMART_GRIP:
      return 2000
    case SettingsIconKey.WEBDAV: return 2100
    default:
      return 1600
  }
}
