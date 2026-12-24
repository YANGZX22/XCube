import { accessibility } from '@kit.AccessibilityKit'
import { AppStorageV2, UIUtils } from '@kit.ArkUI'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { MaterialEffectPreset } from '../config/MaterialEffectPreset'
import { LayoutSizeClass } from '../config/LayoutProfile'
import { ThemeColorConfig } from '../models/ThemeColors'
import { SettingsPagePresentationMode } from '../config/SettingsDetailPresentation'
import {
  ChatInFlightSendAction,
  DEFAULT_CHAT_AUTO_ARCHIVE_DAYS,
  DEFAULT_CHAT_AUTO_ARCHIVE_ENABLED,
  DEFAULT_CHAT_INFLIGHT_SEND_ACTION,
  DEFAULT_MARKDOWN_RENDERER,
  MarkdownRenderer,
  normalizeChatAutoArchiveDays,
  normalizeChatInFlightSendAction,
  normalizeMarkdownRenderer
} from '../services/PreferencesService'

const APP_UI_STATE_KEY = 'chatbox_app_ui_state'

@ObservedV2
export class AppUiState {
  @Trace openNewChatTimestamp: number = 0
  @Trace openSessionPayload: string = ''
  @Trace sessionListRefreshAt: number = 0
  @Trace assistantAvatarRefreshAt: number = 0
  @Trace taskEventTick: number = 0
  @Trace inAppTaskAlertPayload: string = ''
  @Trace canvasDocumentRefreshAt: number = 0
  @Trace planRefreshAt: number = 0
  @Trace pythonWorkspaceRefreshAt: number = 0
  @Trace pendingToolApprovalCallId: string = ''
  @Trace appInBackground: boolean = false
  @Trace activeChatSessionId: string = ''
  @Trace isDarkMode: boolean = false
  @Trace topAvoidHeight: number = 0
  @Trace bottomAvoidHeight: number = 0
  @Trace ttsLoadingMessageId: string = ''
  @Trace speakingMessageId: string = ''
  @Trace windowWidthVp: number = 0
  @Trace windowHeightVp: number = 0
  @Trace layoutSizeClass: string = LayoutSizeClass.COMPACT
  @Trace expandedSidebarCollapsed: boolean = false
  @Trace expandedBrowserSidePaneWidthVp: number = 0
  @Trace settingsDetailPresentationMode: string = SettingsPagePresentationMode.PAGE
  @Trace settingsHandAdaptiveChangedAt: number = 0
  @Trace colorTheme: string = 'lavender'
  @Trace chatBackgroundDesign: string = ''
  @Trace dynamicDailySayingEnabled: boolean = false
  @Trace globalThemeWallpaperEnabled: boolean = false
  @Trace visualEffectsMode: string = 'off'
  @Trace themePrimary: string = '#7A68F0'
  @Trace themePrimaryLight: string = '#E6E1FD'
  @Trace themeBackground: string = '#F7F5FF'
  @Trace themeSurface: string = '#FDFCFF'
  @Trace themeDivider: string = '#E6E1FD'
  @Trace themeUserBubble: string = '#6D5CE0'
  @Trace themeUserBubbleText: string = '#F7F4FF'
  @Trace themeAiBubble: string = '#FDFCFF'
  @Trace themeTextPrimary: string = '#221E38'
  @Trace themeTextSecondary: string = '#666666'
  @Trace themeTextTertiary: string = '#8A8A8A'
  @Trace themeMarkdownTitle: string = '#221E38'
  @Trace themeMarkdownText: string = '#3B3554'
  @Trace themeMarkdownLink: string = '#7A68F0'
  @Trace themeMarkdownLinkBg: string = '#E6E1FD'
  @Trace themeMarkdownCodeBg: string = '#F0EDFD'
  @Trace themeMarkdownCodeText: string = '#5F50C7'
  @Trace themeMarkdownQuoteBg: string = '#F0EDFD'
  @Trace themeMarkdownTableBg: string = '#FDFCFF'
  @Trace themeMarkdownTableHeaderBg: string = '#F0EDFD'
  @Trace themeMarkdownTableAltBg: string = '#F8F6FF'
  @Trace themeMarkdownTableBorder: string = '#E6E1FD'
  @Trace chatFontSize: number = 15
  @Trace chatSerifFontEnabled: boolean = false
  @Trace chatSerifFontFamily: string = 'common'
  @Trace chatSerifCjkFontFamily: string = 'source_han'
  @Trace markdownRenderer: MarkdownRenderer = DEFAULT_MARKDOWN_RENDERER
  @Trace codeBlockWrapLines: boolean = false
  @Trace codeBlockShowLineNumbers: boolean = false
  @Trace workspaceCodeWrapLines: boolean = false
  @Trace workspaceCodeShowLineNumbers: boolean = false
  @Trace chatInputEnterKeySend: boolean = false
  @Trace chatHideThinking: boolean = false
  @Trace chatOrderedResponseHistory: boolean = false
  @Trace chatPasteLongTextAsAttachment: boolean = true
  @Trace chatInFlightSendAction: ChatInFlightSendAction = DEFAULT_CHAT_INFLIGHT_SEND_ACTION
  @Trace chatAutoArchiveEnabled: boolean = DEFAULT_CHAT_AUTO_ARCHIVE_ENABLED
  @Trace chatAutoArchiveDays: number = DEFAULT_CHAT_AUTO_ARCHIVE_DAYS
  @Trace ttsEnabled: boolean = true
  @Trace materialType: number = 100   // ADAPTIVE
  @Trace materialLevel: number = MaterialEffectPreset.STRONG   // HDS 导航栏
  @Trace cardMaterialPreset: number = MaterialEffectPreset.BALANCED
  @Trace lightColorMode: string = 'default'
  @Trace forceWrappedMaterialBlur: boolean = false
  @Trace animatedIconsEnabled: boolean = true
  @Trace reduceMotion: boolean = false
  @Trace personalizedConversationIconsEnabled: boolean = true
  @Trace tabletSidebarShowConversationIcons: boolean = false
  @Trace hideNavBarLabels: boolean = false
  @Trace suppressInitialChatAutoFocus: boolean = false
  @Trace isWindowActive: boolean = true
  @Trace windowEverInactiveSinceLaunch: boolean = false
  @Trace conversationIconPlayEpoch: number = 1
  @Trace conversationIconCacheVersion: number = 0
  @Trace knowledgeIconPlayEpoch: number = 1
  @Trace knowledgeIconCacheVersion: number = 0
  @Trace settingsIconPlayEpoch: number = 1
  @Trace navIconPlayEpoch: number = 1
}

let reduceMotionObserverInitialized: boolean = false

function ensureReduceMotionObserver(state: AppUiState): void {
  try {
    state.reduceMotion = accessibility.isAnimationReduceEnabledSync()
  } catch (_error) {
    state.reduceMotion = false
  }
  if (reduceMotionObserverInitialized) {
    return
  }
  reduceMotionObserverInitialized = true
  try {
    accessibility.onAnimationReduceStateChange((enabled: boolean): void => {
      getAppUiState().reduceMotion = enabled
    })
  } catch (_error) {
  }
}

export function notifyConversationIconCacheUpdated(): void {
  getAppUiState().conversationIconCacheVersion += 1
}

export function notifyKnowledgeIconCacheUpdated(): void {
  getAppUiState().knowledgeIconCacheVersion += 1
}

function readStorageValue<T>(key: string, fallback: T): T {
  const value = AppStorage.get<T>(key)
  if (value === undefined || value === null) {
    return fallback
  }
  return value
}

function applyAppUiStateValue<T extends string | number | boolean>(state: AppUiState, key: string, value: T): void {
  switch (key) {
    case AppStorageKeys.OPEN_NEW_CHAT:
      state.openNewChatTimestamp = value as number
      return
    case AppStorageKeys.OPEN_SESSION_PAYLOAD:
      state.openSessionPayload = value as string
      return
    case AppStorageKeys.SESSION_LIST_REFRESH_AT:
      state.sessionListRefreshAt = value as number
      return
    case AppStorageKeys.ASSISTANT_AVATAR_REFRESH_AT:
      state.assistantAvatarRefreshAt = value as number
      return
    case AppStorageKeys.TASK_EVENT_TICK:
      state.taskEventTick = value as number
      return
    case AppStorageKeys.IN_APP_TASK_ALERT_PAYLOAD:
      state.inAppTaskAlertPayload = value as string
      return
    case AppStorageKeys.CANVAS_DOCUMENT_REFRESH_AT:
      state.canvasDocumentRefreshAt = value as number
      return
    case AppStorageKeys.PLAN_REFRESH_AT:
      state.planRefreshAt = value as number
      return
    case AppStorageKeys.PYTHON_WORKSPACE_REFRESH_AT:
      state.pythonWorkspaceRefreshAt = value as number
      return
    case AppStorageKeys.APP_IN_BACKGROUND:
      state.appInBackground = value as boolean
      return
    case AppStorageKeys.ACTIVE_CHAT_SESSION_ID:
      state.activeChatSessionId = value as string
      return
    case AppStorageKeys.IS_DARK_MODE:
      state.isDarkMode = value as boolean
      return
    case AppStorageKeys.TOP_AVOID_HEIGHT:
      state.topAvoidHeight = value as number
      return
    case AppStorageKeys.BOTTOM_AVOID_HEIGHT:
      state.bottomAvoidHeight = value as number
      return
    case AppStorageKeys.TTS_LOADING_MESSAGE_ID:
      state.ttsLoadingMessageId = value as string
      return
    case AppStorageKeys.SPEAKING_MESSAGE_ID:
      state.speakingMessageId = value as string
      return
    case AppStorageKeys.TTS_ENABLED:
      state.ttsEnabled = value as boolean
      return
    case AppStorageKeys.WINDOW_WIDTH_VP:
      state.windowWidthVp = value as number
      return
    case AppStorageKeys.WINDOW_HEIGHT_VP:
      state.windowHeightVp = value as number
      return
    case AppStorageKeys.LAYOUT_SIZE_CLASS:
      state.layoutSizeClass = value as string
      return
    case AppStorageKeys.SETTINGS_DETAIL_PRESENTATION_MODE:
      state.settingsDetailPresentationMode = value as string
      return
    case AppStorageKeys.SETTINGS_HAND_ADAPTIVE_CHANGED_AT:
      state.settingsHandAdaptiveChangedAt = value as number
      return
    case AppStorageKeys.COLOR_THEME:
      state.colorTheme = value as string
      return
    case AppStorageKeys.CHAT_BACKGROUND_DESIGN:
      state.chatBackgroundDesign = value as string
      return
    case AppStorageKeys.DYNAMIC_DAILY_SAYING_ENABLED:
      state.dynamicDailySayingEnabled = value as boolean
      return
    case AppStorageKeys.GLOBAL_THEME_WALLPAPER_ENABLED:
      state.globalThemeWallpaperEnabled = value as boolean
      return
    case AppStorageKeys.VISUAL_EFFECTS_MODE:
      state.visualEffectsMode = value as string
      return
    case AppStorageKeys.THEME_PRIMARY:
      state.themePrimary = value as string
      return
    case AppStorageKeys.THEME_PRIMARY_LIGHT:
      state.themePrimaryLight = value as string
      return
    case AppStorageKeys.THEME_BACKGROUND:
      state.themeBackground = value as string
      return
    case AppStorageKeys.THEME_SURFACE:
      state.themeSurface = value as string
      return
    case AppStorageKeys.THEME_DIVIDER:
      state.themeDivider = value as string
      return
    case AppStorageKeys.THEME_USER_BUBBLE:
      state.themeUserBubble = value as string
      return
    case AppStorageKeys.THEME_USER_BUBBLE_TEXT:
      state.themeUserBubbleText = value as string
      return
    case AppStorageKeys.THEME_AI_BUBBLE:
      state.themeAiBubble = value as string
      return
    case AppStorageKeys.THEME_TEXT_PRIMARY:
      state.themeTextPrimary = value as string
      return
    case AppStorageKeys.THEME_TEXT_SECONDARY:
      state.themeTextSecondary = value as string
      return
    case AppStorageKeys.THEME_TEXT_TERTIARY:
      state.themeTextTertiary = value as string
      return
    case AppStorageKeys.THEME_MARKDOWN_TITLE:
      state.themeMarkdownTitle = value as string
      return
    case AppStorageKeys.THEME_MARKDOWN_TEXT:
      state.themeMarkdownText = value as string
      return
    case AppStorageKeys.THEME_MARKDOWN_LINK:
      state.themeMarkdownLink = value as string
      return
    case AppStorageKeys.THEME_MARKDOWN_LINK_BG:
      state.themeMarkdownLinkBg = value as string
      return
    case AppStorageKeys.THEME_MARKDOWN_CODE_BG:
      state.themeMarkdownCodeBg = value as string
      return
    case AppStorageKeys.THEME_MARKDOWN_CODE_TEXT:
      state.themeMarkdownCodeText = value as string
      return
    case AppStorageKeys.THEME_MARKDOWN_QUOTE_BG:
      state.themeMarkdownQuoteBg = value as string
      return
    case AppStorageKeys.THEME_MARKDOWN_TABLE_BG:
      state.themeMarkdownTableBg = value as string
      return
    case AppStorageKeys.THEME_MARKDOWN_TABLE_HEADER_BG:
      state.themeMarkdownTableHeaderBg = value as string
      return
    case AppStorageKeys.THEME_MARKDOWN_TABLE_ALT_BG:
      state.themeMarkdownTableAltBg = value as string
      return
    case AppStorageKeys.THEME_MARKDOWN_TABLE_BORDER:
      state.themeMarkdownTableBorder = value as string
      return
    case AppStorageKeys.CHAT_FONT_SIZE:
      state.chatFontSize = value as number
      return
    case AppStorageKeys.CHAT_SERIF_FONT_ENABLED:
      state.chatSerifFontEnabled = value as boolean
      return
    case AppStorageKeys.CHAT_SERIF_FONT_FAMILY:
      state.chatSerifFontFamily = value as string
      return
    case AppStorageKeys.CHAT_SERIF_CJK_FONT_FAMILY:
      state.chatSerifCjkFontFamily = value as string
      return
    case AppStorageKeys.MARKDOWN_RENDERER:
      state.markdownRenderer = normalizeMarkdownRenderer(value as string)
      return
    case AppStorageKeys.CODE_BLOCK_WRAP_LINES:
      state.codeBlockWrapLines = value as boolean
      return
    case AppStorageKeys.CODE_BLOCK_SHOW_LINE_NUMBERS:
      state.codeBlockShowLineNumbers = value as boolean
      return
    case AppStorageKeys.WORKSPACE_CODE_WRAP_LINES:
      state.workspaceCodeWrapLines = value as boolean
      return
    case AppStorageKeys.WORKSPACE_CODE_SHOW_LINE_NUMBERS:
      state.workspaceCodeShowLineNumbers = value as boolean
      return
    case AppStorageKeys.CHAT_INPUT_ENTER_KEY_SEND:
      state.chatInputEnterKeySend = value as boolean
      return
    case AppStorageKeys.CHAT_HIDE_THINKING:
      state.chatHideThinking = value as boolean
      return
    case AppStorageKeys.CHAT_ORDERED_RESPONSE_HISTORY:
      state.chatOrderedResponseHistory = value as boolean
      return
    case AppStorageKeys.CHAT_PASTE_LONG_TEXT_AS_ATTACHMENT:
      state.chatPasteLongTextAsAttachment = value as boolean
      return
    case AppStorageKeys.CHAT_INFLIGHT_SEND_ACTION:
      state.chatInFlightSendAction = normalizeChatInFlightSendAction(value as string)
      return
    case AppStorageKeys.CHAT_AUTO_ARCHIVE_ENABLED:
      state.chatAutoArchiveEnabled = value as boolean
      return
    case AppStorageKeys.CHAT_AUTO_ARCHIVE_DAYS:
      state.chatAutoArchiveDays = normalizeChatAutoArchiveDays(value as number)
      return
    case AppStorageKeys.MATERIAL_TYPE:
      state.materialType = value as number
      return
    case AppStorageKeys.MATERIAL_LEVEL:
      state.materialLevel = value as number
      return
    case AppStorageKeys.CARD_MATERIAL_PRESET:
      state.cardMaterialPreset = value as number
      return
    case AppStorageKeys.LIGHT_COLOR_MODE:
      state.lightColorMode = value as string
      return
    case AppStorageKeys.FORCE_WRAPPED_MATERIAL_BLUR:
      state.forceWrappedMaterialBlur = value as boolean
      return
    case AppStorageKeys.ANIMATED_ICONS_ENABLED:
      state.animatedIconsEnabled = value as boolean
      return
    case AppStorageKeys.PERSONALIZED_CONVERSATION_ICONS_ENABLED:
      state.personalizedConversationIconsEnabled = value as boolean
      return
    case AppStorageKeys.TABLET_SIDEBAR_SHOW_CONVERSATION_ICONS:
      state.tabletSidebarShowConversationIcons = value as boolean
      return
    case AppStorageKeys.HIDE_NAV_BAR_LABELS:
      state.hideNavBarLabels = value as boolean
      return
    default:
      return
  }
}

function createAppUiStateFromStorage(): AppUiState {
  const state = new AppUiState()
  applyAppUiStateValue(state, AppStorageKeys.OPEN_NEW_CHAT, readStorageValue<number>(AppStorageKeys.OPEN_NEW_CHAT, 0))
  applyAppUiStateValue(state, AppStorageKeys.OPEN_SESSION_PAYLOAD,
    readStorageValue<string>(AppStorageKeys.OPEN_SESSION_PAYLOAD, ''))
  applyAppUiStateValue(state, AppStorageKeys.SESSION_LIST_REFRESH_AT,
    readStorageValue<number>(AppStorageKeys.SESSION_LIST_REFRESH_AT, 0))
  applyAppUiStateValue(state, AppStorageKeys.ASSISTANT_AVATAR_REFRESH_AT,
    readStorageValue<number>(AppStorageKeys.ASSISTANT_AVATAR_REFRESH_AT, 0))
  applyAppUiStateValue(state, AppStorageKeys.TASK_EVENT_TICK, readStorageValue<number>(AppStorageKeys.TASK_EVENT_TICK, 0))
  applyAppUiStateValue(state, AppStorageKeys.IN_APP_TASK_ALERT_PAYLOAD,
    readStorageValue<string>(AppStorageKeys.IN_APP_TASK_ALERT_PAYLOAD, ''))
  applyAppUiStateValue(state, AppStorageKeys.CANVAS_DOCUMENT_REFRESH_AT,
    readStorageValue<number>(AppStorageKeys.CANVAS_DOCUMENT_REFRESH_AT, 0))
  applyAppUiStateValue(state, AppStorageKeys.PLAN_REFRESH_AT,
    readStorageValue<number>(AppStorageKeys.PLAN_REFRESH_AT, 0))
  applyAppUiStateValue(state, AppStorageKeys.PYTHON_WORKSPACE_REFRESH_AT,
    readStorageValue<number>(AppStorageKeys.PYTHON_WORKSPACE_REFRESH_AT, 0))
  applyAppUiStateValue(state, AppStorageKeys.APP_IN_BACKGROUND,
    readStorageValue<boolean>(AppStorageKeys.APP_IN_BACKGROUND, false))
  applyAppUiStateValue(state, AppStorageKeys.ACTIVE_CHAT_SESSION_ID,
    readStorageValue<string>(AppStorageKeys.ACTIVE_CHAT_SESSION_ID, ''))
  applyAppUiStateValue(state, AppStorageKeys.IS_DARK_MODE, readStorageValue<boolean>(AppStorageKeys.IS_DARK_MODE, false))
  applyAppUiStateValue(state, AppStorageKeys.TOP_AVOID_HEIGHT, readStorageValue<number>(AppStorageKeys.TOP_AVOID_HEIGHT, 0))
  applyAppUiStateValue(state, AppStorageKeys.BOTTOM_AVOID_HEIGHT,
    readStorageValue<number>(AppStorageKeys.BOTTOM_AVOID_HEIGHT, 0))
  applyAppUiStateValue(state, AppStorageKeys.TTS_LOADING_MESSAGE_ID,
    readStorageValue<string>(AppStorageKeys.TTS_LOADING_MESSAGE_ID, ''))
  applyAppUiStateValue(state, AppStorageKeys.SPEAKING_MESSAGE_ID,
    readStorageValue<string>(AppStorageKeys.SPEAKING_MESSAGE_ID, ''))
  applyAppUiStateValue(state, AppStorageKeys.TTS_ENABLED,
    readStorageValue<boolean>(AppStorageKeys.TTS_ENABLED, true))
  applyAppUiStateValue(state, AppStorageKeys.WINDOW_WIDTH_VP, readStorageValue<number>(AppStorageKeys.WINDOW_WIDTH_VP, 0))
  applyAppUiStateValue(state, AppStorageKeys.WINDOW_HEIGHT_VP,
    readStorageValue<number>(AppStorageKeys.WINDOW_HEIGHT_VP, 0))
  applyAppUiStateValue(state, AppStorageKeys.LAYOUT_SIZE_CLASS,
    readStorageValue<string>(AppStorageKeys.LAYOUT_SIZE_CLASS, LayoutSizeClass.COMPACT))
  applyAppUiStateValue(state, AppStorageKeys.SETTINGS_DETAIL_PRESENTATION_MODE,
    readStorageValue<string>(AppStorageKeys.SETTINGS_DETAIL_PRESENTATION_MODE, SettingsPagePresentationMode.PAGE))
  applyAppUiStateValue(state, AppStorageKeys.SETTINGS_HAND_ADAPTIVE_CHANGED_AT,
    readStorageValue<number>(AppStorageKeys.SETTINGS_HAND_ADAPTIVE_CHANGED_AT, 0))
  applyAppUiStateValue(state, AppStorageKeys.COLOR_THEME, readStorageValue<string>(AppStorageKeys.COLOR_THEME, ''))
  applyAppUiStateValue(state, AppStorageKeys.CHAT_BACKGROUND_DESIGN,
    readStorageValue<string>(AppStorageKeys.CHAT_BACKGROUND_DESIGN, ''))
  applyAppUiStateValue(state, AppStorageKeys.DYNAMIC_DAILY_SAYING_ENABLED,
    readStorageValue<boolean>(AppStorageKeys.DYNAMIC_DAILY_SAYING_ENABLED, false))
  applyAppUiStateValue(state, AppStorageKeys.GLOBAL_THEME_WALLPAPER_ENABLED,
    readStorageValue<boolean>(AppStorageKeys.GLOBAL_THEME_WALLPAPER_ENABLED, false))
  applyAppUiStateValue(state, AppStorageKeys.VISUAL_EFFECTS_MODE,
    readStorageValue<string>(AppStorageKeys.VISUAL_EFFECTS_MODE, 'off'))
  applyAppUiStateValue(state, AppStorageKeys.THEME_PRIMARY,
    readStorageValue<string>(AppStorageKeys.THEME_PRIMARY, state.themePrimary))
  applyAppUiStateValue(state, AppStorageKeys.THEME_PRIMARY_LIGHT,
    readStorageValue<string>(AppStorageKeys.THEME_PRIMARY_LIGHT, state.themePrimaryLight))
  applyAppUiStateValue(state, AppStorageKeys.THEME_BACKGROUND,
    readStorageValue<string>(AppStorageKeys.THEME_BACKGROUND, state.themeBackground))
  applyAppUiStateValue(state, AppStorageKeys.THEME_SURFACE,
    readStorageValue<string>(AppStorageKeys.THEME_SURFACE, state.themeSurface))
  applyAppUiStateValue(state, AppStorageKeys.THEME_DIVIDER,
    readStorageValue<string>(AppStorageKeys.THEME_DIVIDER, state.themeDivider))
  applyAppUiStateValue(state, AppStorageKeys.THEME_USER_BUBBLE,
    readStorageValue<string>(AppStorageKeys.THEME_USER_BUBBLE, state.themeUserBubble))
  applyAppUiStateValue(state, AppStorageKeys.THEME_USER_BUBBLE_TEXT,
    readStorageValue<string>(AppStorageKeys.THEME_USER_BUBBLE_TEXT, state.themeUserBubbleText))
  applyAppUiStateValue(state, AppStorageKeys.THEME_AI_BUBBLE,
    readStorageValue<string>(AppStorageKeys.THEME_AI_BUBBLE, state.themeAiBubble))
  applyAppUiStateValue(state, AppStorageKeys.THEME_TEXT_PRIMARY,
    readStorageValue<string>(AppStorageKeys.THEME_TEXT_PRIMARY, state.themeTextPrimary))
  applyAppUiStateValue(state, AppStorageKeys.THEME_TEXT_SECONDARY,
    readStorageValue<string>(AppStorageKeys.THEME_TEXT_SECONDARY, state.themeTextSecondary))
  applyAppUiStateValue(state, AppStorageKeys.THEME_TEXT_TERTIARY,
    readStorageValue<string>(AppStorageKeys.THEME_TEXT_TERTIARY, state.themeTextTertiary))
  applyAppUiStateValue(state, AppStorageKeys.THEME_MARKDOWN_TITLE,
    readStorageValue<string>(AppStorageKeys.THEME_MARKDOWN_TITLE, state.themeMarkdownTitle))
  applyAppUiStateValue(state, AppStorageKeys.THEME_MARKDOWN_TEXT,
    readStorageValue<string>(AppStorageKeys.THEME_MARKDOWN_TEXT, state.themeMarkdownText))
  applyAppUiStateValue(state, AppStorageKeys.THEME_MARKDOWN_LINK,
    readStorageValue<string>(AppStorageKeys.THEME_MARKDOWN_LINK, state.themeMarkdownLink))
  applyAppUiStateValue(state, AppStorageKeys.THEME_MARKDOWN_LINK_BG,
    readStorageValue<string>(AppStorageKeys.THEME_MARKDOWN_LINK_BG, state.themeMarkdownLinkBg))
  applyAppUiStateValue(state, AppStorageKeys.THEME_MARKDOWN_CODE_BG,
    readStorageValue<string>(AppStorageKeys.THEME_MARKDOWN_CODE_BG, state.themeMarkdownCodeBg))
  applyAppUiStateValue(state, AppStorageKeys.THEME_MARKDOWN_CODE_TEXT,
    readStorageValue<string>(AppStorageKeys.THEME_MARKDOWN_CODE_TEXT, state.themeMarkdownCodeText))
  applyAppUiStateValue(state, AppStorageKeys.THEME_MARKDOWN_QUOTE_BG,
    readStorageValue<string>(AppStorageKeys.THEME_MARKDOWN_QUOTE_BG, state.themeMarkdownQuoteBg))
  applyAppUiStateValue(state, AppStorageKeys.THEME_MARKDOWN_TABLE_BG,
    readStorageValue<string>(AppStorageKeys.THEME_MARKDOWN_TABLE_BG, state.themeMarkdownTableBg))
  applyAppUiStateValue(state, AppStorageKeys.THEME_MARKDOWN_TABLE_HEADER_BG,
    readStorageValue<string>(AppStorageKeys.THEME_MARKDOWN_TABLE_HEADER_BG, state.themeMarkdownTableHeaderBg))
  applyAppUiStateValue(state, AppStorageKeys.THEME_MARKDOWN_TABLE_ALT_BG,
    readStorageValue<string>(AppStorageKeys.THEME_MARKDOWN_TABLE_ALT_BG, state.themeMarkdownTableAltBg))
  applyAppUiStateValue(state, AppStorageKeys.THEME_MARKDOWN_TABLE_BORDER,
    readStorageValue<string>(AppStorageKeys.THEME_MARKDOWN_TABLE_BORDER, state.themeMarkdownTableBorder))
  applyAppUiStateValue(state, AppStorageKeys.CHAT_FONT_SIZE, readStorageValue<number>(AppStorageKeys.CHAT_FONT_SIZE, 15))
  applyAppUiStateValue(state, AppStorageKeys.CHAT_SERIF_FONT_ENABLED,
    readStorageValue<boolean>(AppStorageKeys.CHAT_SERIF_FONT_ENABLED, false))
  applyAppUiStateValue(state, AppStorageKeys.CHAT_SERIF_FONT_FAMILY,
    readStorageValue<string>(AppStorageKeys.CHAT_SERIF_FONT_FAMILY, 'common'))
  applyAppUiStateValue(state, AppStorageKeys.CHAT_SERIF_CJK_FONT_FAMILY,
    readStorageValue<string>(AppStorageKeys.CHAT_SERIF_CJK_FONT_FAMILY, 'source_han'))
  applyAppUiStateValue(state, AppStorageKeys.MARKDOWN_RENDERER,
    readStorageValue<string>(AppStorageKeys.MARKDOWN_RENDERER, DEFAULT_MARKDOWN_RENDERER))
  applyAppUiStateValue(state, AppStorageKeys.CODE_BLOCK_WRAP_LINES,
    readStorageValue<boolean>(AppStorageKeys.CODE_BLOCK_WRAP_LINES, false))
  applyAppUiStateValue(state, AppStorageKeys.CODE_BLOCK_SHOW_LINE_NUMBERS,
    readStorageValue<boolean>(AppStorageKeys.CODE_BLOCK_SHOW_LINE_NUMBERS, false))
  applyAppUiStateValue(state, AppStorageKeys.WORKSPACE_CODE_WRAP_LINES,
    readStorageValue<boolean>(AppStorageKeys.WORKSPACE_CODE_WRAP_LINES, false))
  applyAppUiStateValue(state, AppStorageKeys.WORKSPACE_CODE_SHOW_LINE_NUMBERS,
    readStorageValue<boolean>(AppStorageKeys.WORKSPACE_CODE_SHOW_LINE_NUMBERS, false))
  applyAppUiStateValue(state, AppStorageKeys.CHAT_INPUT_ENTER_KEY_SEND,
    readStorageValue<boolean>(AppStorageKeys.CHAT_INPUT_ENTER_KEY_SEND, false))
  applyAppUiStateValue(state, AppStorageKeys.CHAT_HIDE_THINKING,
    readStorageValue<boolean>(AppStorageKeys.CHAT_HIDE_THINKING, false))
  applyAppUiStateValue(state, AppStorageKeys.CHAT_ORDERED_RESPONSE_HISTORY,
    readStorageValue<boolean>(AppStorageKeys.CHAT_ORDERED_RESPONSE_HISTORY, false))
  applyAppUiStateValue(state, AppStorageKeys.CHAT_PASTE_LONG_TEXT_AS_ATTACHMENT,
    readStorageValue<boolean>(AppStorageKeys.CHAT_PASTE_LONG_TEXT_AS_ATTACHMENT, true))
  applyAppUiStateValue(state, AppStorageKeys.CHAT_AUTO_ARCHIVE_ENABLED,
    readStorageValue<boolean>(AppStorageKeys.CHAT_AUTO_ARCHIVE_ENABLED, DEFAULT_CHAT_AUTO_ARCHIVE_ENABLED))
  applyAppUiStateValue(state, AppStorageKeys.CHAT_AUTO_ARCHIVE_DAYS,
    readStorageValue<number>(AppStorageKeys.CHAT_AUTO_ARCHIVE_DAYS, DEFAULT_CHAT_AUTO_ARCHIVE_DAYS))
  applyAppUiStateValue(state, AppStorageKeys.MATERIAL_TYPE,
    readStorageValue<number>(AppStorageKeys.MATERIAL_TYPE, 100))
  applyAppUiStateValue(state, AppStorageKeys.MATERIAL_LEVEL,
    readStorageValue<number>(AppStorageKeys.MATERIAL_LEVEL, MaterialEffectPreset.STRONG))
  applyAppUiStateValue(state, AppStorageKeys.CARD_MATERIAL_PRESET,
    readStorageValue<number>(AppStorageKeys.CARD_MATERIAL_PRESET, MaterialEffectPreset.BALANCED))
  applyAppUiStateValue(state, AppStorageKeys.LIGHT_COLOR_MODE,
    readStorageValue<string>(AppStorageKeys.LIGHT_COLOR_MODE, 'default'))
  applyAppUiStateValue(state, AppStorageKeys.FORCE_WRAPPED_MATERIAL_BLUR,
    readStorageValue<boolean>(AppStorageKeys.FORCE_WRAPPED_MATERIAL_BLUR, false))
  applyAppUiStateValue(state, AppStorageKeys.ANIMATED_ICONS_ENABLED,
    readStorageValue<boolean>(AppStorageKeys.ANIMATED_ICONS_ENABLED, true))
  applyAppUiStateValue(state, AppStorageKeys.PERSONALIZED_CONVERSATION_ICONS_ENABLED,
    readStorageValue<boolean>(AppStorageKeys.PERSONALIZED_CONVERSATION_ICONS_ENABLED, true))
  applyAppUiStateValue(state, AppStorageKeys.TABLET_SIDEBAR_SHOW_CONVERSATION_ICONS,
    readStorageValue<boolean>(AppStorageKeys.TABLET_SIDEBAR_SHOW_CONVERSATION_ICONS, false))
  applyAppUiStateValue(state, AppStorageKeys.HIDE_NAV_BAR_LABELS,
    readStorageValue<boolean>(AppStorageKeys.HIDE_NAV_BAR_LABELS, false))
  ensureReduceMotionObserver(state)
  return state
}

export function getAppUiState(): AppUiState {
  return AppStorageV2.connect(AppUiState, APP_UI_STATE_KEY, createAppUiStateFromStorage) ?? createAppUiStateFromStorage()
}

export function setAppUiStateValue<T extends string | number | boolean>(key: string, value: T): void {
  AppStorage.setOrCreate(key, value)
  applyAppUiStateValue(getAppUiState(), key, value)
}

export function syncAppUiStateFromStorage(): void {
  const state = getAppUiState()
  const freshState = createAppUiStateFromStorage()
  state.openNewChatTimestamp = freshState.openNewChatTimestamp
  state.openSessionPayload = freshState.openSessionPayload
  state.sessionListRefreshAt = freshState.sessionListRefreshAt
  state.assistantAvatarRefreshAt = freshState.assistantAvatarRefreshAt
  state.taskEventTick = freshState.taskEventTick
  state.inAppTaskAlertPayload = freshState.inAppTaskAlertPayload
  state.canvasDocumentRefreshAt = freshState.canvasDocumentRefreshAt
  state.planRefreshAt = freshState.planRefreshAt
  state.pythonWorkspaceRefreshAt = freshState.pythonWorkspaceRefreshAt
  state.appInBackground = freshState.appInBackground
  state.activeChatSessionId = freshState.activeChatSessionId
  state.isDarkMode = freshState.isDarkMode
  state.topAvoidHeight = freshState.topAvoidHeight
  state.bottomAvoidHeight = freshState.bottomAvoidHeight
  state.ttsLoadingMessageId = freshState.ttsLoadingMessageId
  state.speakingMessageId = freshState.speakingMessageId
  state.ttsEnabled = freshState.ttsEnabled
  state.windowWidthVp = freshState.windowWidthVp
  state.windowHeightVp = freshState.windowHeightVp
  state.layoutSizeClass = freshState.layoutSizeClass
  state.settingsDetailPresentationMode = freshState.settingsDetailPresentationMode
  state.settingsHandAdaptiveChangedAt = freshState.settingsHandAdaptiveChangedAt
  state.colorTheme = freshState.colorTheme
  state.chatBackgroundDesign = freshState.chatBackgroundDesign
  state.dynamicDailySayingEnabled = freshState.dynamicDailySayingEnabled
  state.globalThemeWallpaperEnabled = freshState.globalThemeWallpaperEnabled
  state.visualEffectsMode = freshState.visualEffectsMode
  state.themePrimary = freshState.themePrimary
  state.themePrimaryLight = freshState.themePrimaryLight
  state.themeBackground = freshState.themeBackground
  state.themeSurface = freshState.themeSurface
  state.themeDivider = freshState.themeDivider
  state.themeUserBubble = freshState.themeUserBubble
  state.themeUserBubbleText = freshState.themeUserBubbleText
  state.themeAiBubble = freshState.themeAiBubble
  state.themeTextPrimary = freshState.themeTextPrimary
  state.themeTextSecondary = freshState.themeTextSecondary
  state.themeTextTertiary = freshState.themeTextTertiary
  state.themeMarkdownTitle = freshState.themeMarkdownTitle
  state.themeMarkdownText = freshState.themeMarkdownText
  state.themeMarkdownLink = freshState.themeMarkdownLink
  state.themeMarkdownLinkBg = freshState.themeMarkdownLinkBg
  state.themeMarkdownCodeBg = freshState.themeMarkdownCodeBg
  state.themeMarkdownCodeText = freshState.themeMarkdownCodeText
  state.themeMarkdownQuoteBg = freshState.themeMarkdownQuoteBg
  state.themeMarkdownTableBg = freshState.themeMarkdownTableBg
  state.themeMarkdownTableHeaderBg = freshState.themeMarkdownTableHeaderBg
  state.themeMarkdownTableAltBg = freshState.themeMarkdownTableAltBg
  state.themeMarkdownTableBorder = freshState.themeMarkdownTableBorder
  state.chatFontSize = freshState.chatFontSize
  state.chatSerifFontEnabled = freshState.chatSerifFontEnabled
  state.chatSerifFontFamily = freshState.chatSerifFontFamily
  state.chatSerifCjkFontFamily = freshState.chatSerifCjkFontFamily
  state.markdownRenderer = freshState.markdownRenderer
  state.codeBlockWrapLines = freshState.codeBlockWrapLines
  state.codeBlockShowLineNumbers = freshState.codeBlockShowLineNumbers
  state.workspaceCodeWrapLines = freshState.workspaceCodeWrapLines
  state.workspaceCodeShowLineNumbers = freshState.workspaceCodeShowLineNumbers
  state.chatInputEnterKeySend = freshState.chatInputEnterKeySend
  state.chatHideThinking = freshState.chatHideThinking
  state.chatOrderedResponseHistory = freshState.chatOrderedResponseHistory
  state.chatPasteLongTextAsAttachment = freshState.chatPasteLongTextAsAttachment
  state.chatInFlightSendAction = freshState.chatInFlightSendAction
  state.chatAutoArchiveEnabled = freshState.chatAutoArchiveEnabled
  state.chatAutoArchiveDays = freshState.chatAutoArchiveDays
  state.materialType = freshState.materialType
  state.materialLevel = freshState.materialLevel
  state.cardMaterialPreset = freshState.cardMaterialPreset
  state.lightColorMode = freshState.lightColorMode
  state.forceWrappedMaterialBlur = freshState.forceWrappedMaterialBlur
  state.animatedIconsEnabled = freshState.animatedIconsEnabled
  state.personalizedConversationIconsEnabled = freshState.personalizedConversationIconsEnabled
  state.tabletSidebarShowConversationIcons = freshState.tabletSidebarShowConversationIcons
  state.hideNavBarLabels = freshState.hideNavBarLabels
}

export function applyThemeToAppUiState(themeId: string, colors: ThemeColorConfig): void {
  setAppUiStateValue(AppStorageKeys.COLOR_THEME, themeId)
  setAppUiStateValue(AppStorageKeys.THEME_PRIMARY, colors.primary)
  setAppUiStateValue(AppStorageKeys.THEME_PRIMARY_LIGHT, colors.primaryLight)
  setAppUiStateValue(AppStorageKeys.THEME_BACKGROUND, colors.background)
  setAppUiStateValue(AppStorageKeys.THEME_SURFACE, colors.surface)
  setAppUiStateValue(AppStorageKeys.THEME_DIVIDER, colors.divider)
  setAppUiStateValue(AppStorageKeys.THEME_USER_BUBBLE, colors.userBubble)
  setAppUiStateValue(AppStorageKeys.THEME_USER_BUBBLE_TEXT, colors.userBubbleText)
  setAppUiStateValue(AppStorageKeys.THEME_AI_BUBBLE, colors.aiBubble)
  setAppUiStateValue(AppStorageKeys.THEME_TEXT_PRIMARY, colors.textPrimary)
  setAppUiStateValue(AppStorageKeys.THEME_TEXT_SECONDARY, colors.textSecondary)
  setAppUiStateValue(AppStorageKeys.THEME_TEXT_TERTIARY, colors.textTertiary)
  setAppUiStateValue(AppStorageKeys.THEME_MARKDOWN_TITLE, colors.markdownTitle)
  setAppUiStateValue(AppStorageKeys.THEME_MARKDOWN_TEXT, colors.markdownText)
  setAppUiStateValue(AppStorageKeys.THEME_MARKDOWN_LINK, colors.markdownLink)
  setAppUiStateValue(AppStorageKeys.THEME_MARKDOWN_LINK_BG, colors.markdownLinkBg)
  setAppUiStateValue(AppStorageKeys.THEME_MARKDOWN_CODE_BG, colors.markdownCodeBg)
  setAppUiStateValue(AppStorageKeys.THEME_MARKDOWN_CODE_TEXT, colors.markdownCodeText)
  setAppUiStateValue(AppStorageKeys.THEME_MARKDOWN_QUOTE_BG, colors.markdownQuoteBg)
  setAppUiStateValue(AppStorageKeys.THEME_MARKDOWN_TABLE_BG, colors.markdownTableBg)
  setAppUiStateValue(AppStorageKeys.THEME_MARKDOWN_TABLE_HEADER_BG, colors.markdownTableHeaderBg)
  setAppUiStateValue(AppStorageKeys.THEME_MARKDOWN_TABLE_ALT_BG, colors.markdownTableAltBg)
  setAppUiStateValue(AppStorageKeys.THEME_MARKDOWN_TABLE_BORDER, colors.markdownTableBorder)
}

function resolveAppUiStatePath(path: string): string {
  switch (path) {
    case AppStorageKeys.OPEN_NEW_CHAT:
      return 'openNewChatTimestamp'
    case AppStorageKeys.OPEN_SESSION_PAYLOAD:
      return 'openSessionPayload'
    case AppStorageKeys.SESSION_LIST_REFRESH_AT:
      return 'sessionListRefreshAt'
    case AppStorageKeys.ASSISTANT_AVATAR_REFRESH_AT:
      return 'assistantAvatarRefreshAt'
    case AppStorageKeys.TASK_EVENT_TICK:
      return 'taskEventTick'
    case AppStorageKeys.IN_APP_TASK_ALERT_PAYLOAD:
      return 'inAppTaskAlertPayload'
    case AppStorageKeys.CANVAS_DOCUMENT_REFRESH_AT:
      return 'canvasDocumentRefreshAt'
    case AppStorageKeys.PLAN_REFRESH_AT:
      return 'planRefreshAt'
    case AppStorageKeys.PYTHON_WORKSPACE_REFRESH_AT:
      return 'pythonWorkspaceRefreshAt'
    case AppStorageKeys.APP_IN_BACKGROUND:
      return 'appInBackground'
    case AppStorageKeys.ACTIVE_CHAT_SESSION_ID:
      return 'activeChatSessionId'
    case AppStorageKeys.IS_DARK_MODE:
      return 'isDarkMode'
    case AppStorageKeys.TOP_AVOID_HEIGHT:
      return 'topAvoidHeight'
    case AppStorageKeys.BOTTOM_AVOID_HEIGHT:
      return 'bottomAvoidHeight'
    case AppStorageKeys.TTS_LOADING_MESSAGE_ID:
      return 'ttsLoadingMessageId'
    case AppStorageKeys.SPEAKING_MESSAGE_ID:
      return 'speakingMessageId'
    case AppStorageKeys.TTS_ENABLED:
      return 'ttsEnabled'
    case AppStorageKeys.WINDOW_WIDTH_VP:
      return 'windowWidthVp'
    case AppStorageKeys.WINDOW_HEIGHT_VP:
      return 'windowHeightVp'
    case AppStorageKeys.LAYOUT_SIZE_CLASS:
      return 'layoutSizeClass'
    case AppStorageKeys.SETTINGS_DETAIL_PRESENTATION_MODE:
      return 'settingsDetailPresentationMode'
    case AppStorageKeys.SETTINGS_HAND_ADAPTIVE_CHANGED_AT:
      return 'settingsHandAdaptiveChangedAt'
    case AppStorageKeys.COLOR_THEME:
      return 'colorTheme'
    case AppStorageKeys.CHAT_BACKGROUND_DESIGN:
      return 'chatBackgroundDesign'
    case AppStorageKeys.DYNAMIC_DAILY_SAYING_ENABLED:
      return 'dynamicDailySayingEnabled'
    case AppStorageKeys.GLOBAL_THEME_WALLPAPER_ENABLED:
      return 'globalThemeWallpaperEnabled'
    case AppStorageKeys.VISUAL_EFFECTS_MODE:
      return 'visualEffectsMode'
    case AppStorageKeys.THEME_PRIMARY:
      return 'themePrimary'
    case AppStorageKeys.THEME_PRIMARY_LIGHT:
      return 'themePrimaryLight'
    case AppStorageKeys.THEME_BACKGROUND:
      return 'themeBackground'
    case AppStorageKeys.THEME_SURFACE:
      return 'themeSurface'
    case AppStorageKeys.THEME_DIVIDER:
      return 'themeDivider'
    case AppStorageKeys.THEME_USER_BUBBLE:
      return 'themeUserBubble'
    case AppStorageKeys.THEME_USER_BUBBLE_TEXT:
      return 'themeUserBubbleText'
    case AppStorageKeys.THEME_AI_BUBBLE:
      return 'themeAiBubble'
    case AppStorageKeys.THEME_TEXT_PRIMARY:
      return 'themeTextPrimary'
    case AppStorageKeys.THEME_TEXT_SECONDARY:
      return 'themeTextSecondary'
    case AppStorageKeys.THEME_TEXT_TERTIARY:
      return 'themeTextTertiary'
    case AppStorageKeys.THEME_MARKDOWN_TITLE:
      return 'themeMarkdownTitle'
    case AppStorageKeys.THEME_MARKDOWN_TEXT:
      return 'themeMarkdownText'
    case AppStorageKeys.THEME_MARKDOWN_LINK:
      return 'themeMarkdownLink'
    case AppStorageKeys.THEME_MARKDOWN_LINK_BG:
      return 'themeMarkdownLinkBg'
    case AppStorageKeys.THEME_MARKDOWN_CODE_BG:
      return 'themeMarkdownCodeBg'
    case AppStorageKeys.THEME_MARKDOWN_CODE_TEXT:
      return 'themeMarkdownCodeText'
    case AppStorageKeys.THEME_MARKDOWN_QUOTE_BG:
      return 'themeMarkdownQuoteBg'
    case AppStorageKeys.THEME_MARKDOWN_TABLE_BG:
      return 'themeMarkdownTableBg'
    case AppStorageKeys.THEME_MARKDOWN_TABLE_HEADER_BG:
      return 'themeMarkdownTableHeaderBg'
    case AppStorageKeys.THEME_MARKDOWN_TABLE_ALT_BG:
      return 'themeMarkdownTableAltBg'
    case AppStorageKeys.THEME_MARKDOWN_TABLE_BORDER:
      return 'themeMarkdownTableBorder'
    case AppStorageKeys.CHAT_FONT_SIZE:
      return 'chatFontSize'
    case AppStorageKeys.CHAT_SERIF_FONT_ENABLED:
      return 'chatSerifFontEnabled'
    case AppStorageKeys.CHAT_SERIF_FONT_FAMILY:
      return 'chatSerifFontFamily'
    case AppStorageKeys.CHAT_SERIF_CJK_FONT_FAMILY:
      return 'chatSerifCjkFontFamily'
    case AppStorageKeys.MARKDOWN_RENDERER:
      return 'markdownRenderer'
    case AppStorageKeys.CODE_BLOCK_WRAP_LINES:
      return 'codeBlockWrapLines'
    case AppStorageKeys.CODE_BLOCK_SHOW_LINE_NUMBERS:
      return 'codeBlockShowLineNumbers'
    case AppStorageKeys.WORKSPACE_CODE_WRAP_LINES:
      return 'workspaceCodeWrapLines'
    case AppStorageKeys.WORKSPACE_CODE_SHOW_LINE_NUMBERS:
      return 'workspaceCodeShowLineNumbers'
    case AppStorageKeys.CHAT_INPUT_ENTER_KEY_SEND:
      return 'chatInputEnterKeySend'
    case AppStorageKeys.CHAT_HIDE_THINKING:
      return 'chatHideThinking'
    case AppStorageKeys.CHAT_ORDERED_RESPONSE_HISTORY:
      return 'chatOrderedResponseHistory'
    case AppStorageKeys.CHAT_PASTE_LONG_TEXT_AS_ATTACHMENT:
      return 'chatPasteLongTextAsAttachment'
    case AppStorageKeys.CHAT_INFLIGHT_SEND_ACTION:
      return 'chatInFlightSendAction'
    case AppStorageKeys.CHAT_AUTO_ARCHIVE_ENABLED:
      return 'chatAutoArchiveEnabled'
    case AppStorageKeys.CHAT_AUTO_ARCHIVE_DAYS:
      return 'chatAutoArchiveDays'
    case AppStorageKeys.MATERIAL_TYPE:
      return 'materialType'
    case AppStorageKeys.MATERIAL_LEVEL:
      return 'materialLevel'
    case AppStorageKeys.CARD_MATERIAL_PRESET:
      return 'cardMaterialPreset'
    case AppStorageKeys.LIGHT_COLOR_MODE:
      return 'lightColorMode'
    case AppStorageKeys.FORCE_WRAPPED_MATERIAL_BLUR:
      return 'forceWrappedMaterialBlur'
    case AppStorageKeys.ANIMATED_ICONS_ENABLED:
      return 'animatedIconsEnabled'
    case AppStorageKeys.PERSONALIZED_CONVERSATION_ICONS_ENABLED:
      return 'personalizedConversationIconsEnabled'
    case AppStorageKeys.TABLET_SIDEBAR_SHOW_CONVERSATION_ICONS:
      return 'tabletSidebarShowConversationIcons'
    case AppStorageKeys.HIDE_NAV_BAR_LABELS:
      return 'hideNavBarLabels'
    default:
      return path
  }
}

export function observeAppUiState(paths: string | string[], callback: () => void): () => void {
  const monitorPaths = Array.isArray(paths)
    ? paths.map((path: string): string => resolveAppUiStatePath(path))
    : resolveAppUiStatePath(paths)
  const monitorCallback = (_monitorValue: Object): void => {
    callback()
  }
  UIUtils.addMonitor(getAppUiState(), monitorPaths, monitorCallback)
  return (): void => {
    UIUtils.clearMonitor(getAppUiState(), monitorPaths, monitorCallback)
  }
}

const CONVERSATION_ICON_TRANSITION_DEFER_MS: number = 360
const CONVERSATION_ICON_MOUNT_GRACE_MS: number = 60
let lastConversationIconBumpAtMs: number = 0
let conversationIconPlayTargetAtMs: number = 0
let conversationIconMountWindowOpen: boolean = false

export function bumpConversationIconPlayEpoch(force: boolean = false): void {
  const now = Date.now()
  if (!force && now - lastConversationIconBumpAtMs < 400) {
    return
  }
  lastConversationIconBumpAtMs = now
  conversationIconPlayTargetAtMs = now + CONVERSATION_ICON_TRANSITION_DEFER_MS
  conversationIconMountWindowOpen = true
  getAppUiState().conversationIconPlayEpoch += 1
}

export function closeConversationIconMountWindow(): void {
  conversationIconMountWindowOpen = false
}

export function getConversationIconEntryPlayDelayMs(): number {
  if (!conversationIconMountWindowOpen) {
    return -1
  }
  const remaining = conversationIconPlayTargetAtMs - Date.now()
  if (remaining < -CONVERSATION_ICON_MOUNT_GRACE_MS) {
    conversationIconMountWindowOpen = false
    return -1
  }
  return Math.max(0, remaining)
}

export function getConversationIconEpochPlayDelayMs(): number {
  const remaining = conversationIconPlayTargetAtMs - Date.now()
  return remaining > 0 ? remaining : CONVERSATION_ICON_TRANSITION_DEFER_MS
}

let lastKnowledgeIconBumpAtMs: number = 0
let knowledgeIconPlayTargetAtMs: number = 0
let knowledgeIconMountWindowOpen: boolean = false

export function bumpKnowledgeIconPlayEpoch(force: boolean = false): void {
  const now = Date.now()
  if (!force && now - lastKnowledgeIconBumpAtMs < 400) {
    return
  }
  lastKnowledgeIconBumpAtMs = now
  knowledgeIconPlayTargetAtMs = now + CONVERSATION_ICON_TRANSITION_DEFER_MS
  knowledgeIconMountWindowOpen = true
  getAppUiState().knowledgeIconPlayEpoch += 1
}

export function closeKnowledgeIconMountWindow(): void {
  knowledgeIconMountWindowOpen = false
}

export function getKnowledgeIconEntryPlayDelayMs(): number {
  if (!knowledgeIconMountWindowOpen) {
    return -1
  }
  const remaining = knowledgeIconPlayTargetAtMs - Date.now()
  if (remaining < -CONVERSATION_ICON_MOUNT_GRACE_MS) {
    knowledgeIconMountWindowOpen = false
    return -1
  }
  return Math.max(0, remaining)
}

export function getKnowledgeIconEpochPlayDelayMs(): number {
  const remaining = knowledgeIconPlayTargetAtMs - Date.now()
  return remaining > 0 ? remaining : CONVERSATION_ICON_TRANSITION_DEFER_MS
}

let lastSettingsIconBumpAtMs: number = 0
let settingsIconPlayTargetAtMs: number = 0
let settingsIconMountWindowOpen: boolean = false

export function bumpSettingsIconPlayEpoch(force: boolean = false): void {
  const now = Date.now()
  if (!force && now - lastSettingsIconBumpAtMs < 400) {
    return
  }
  lastSettingsIconBumpAtMs = now
  settingsIconPlayTargetAtMs = now + CONVERSATION_ICON_TRANSITION_DEFER_MS
  settingsIconMountWindowOpen = true
  getAppUiState().settingsIconPlayEpoch += 1
}

export function closeSettingsIconMountWindow(): void {
  settingsIconMountWindowOpen = false
}

export function getSettingsIconEntryPlayDelayMs(): number {
  if (!settingsIconMountWindowOpen) {
    return -1
  }
  const remaining = settingsIconPlayTargetAtMs - Date.now()
  if (remaining < -CONVERSATION_ICON_MOUNT_GRACE_MS) {
    settingsIconMountWindowOpen = false
    return -1
  }
  return Math.max(0, remaining)
}

export function getSettingsIconEpochPlayDelayMs(): number {
  const remaining = settingsIconPlayTargetAtMs - Date.now()
  return remaining > 0 ? remaining : CONVERSATION_ICON_TRANSITION_DEFER_MS
}

let lastNavIconBumpAtMs: number = 0
let navIconPlayTargetAtMs: number = 0
let navIconMountWindowOpen: boolean = false

export function bumpNavIconPlayEpoch(force: boolean = false): void {
  const now = Date.now()
  if (!force && now - lastNavIconBumpAtMs < 400) {
    return
  }
  lastNavIconBumpAtMs = now
  navIconPlayTargetAtMs = now + CONVERSATION_ICON_TRANSITION_DEFER_MS
  navIconMountWindowOpen = true
  getAppUiState().navIconPlayEpoch += 1
}

export function getNavIconEntryPlayDelayMs(): number {
  if (!navIconMountWindowOpen) {
    return -1
  }
  const remaining = navIconPlayTargetAtMs - Date.now()
  if (remaining < -CONVERSATION_ICON_MOUNT_GRACE_MS) {
    navIconMountWindowOpen = false
    return -1
  }
  return Math.max(0, remaining)
}

export function getNavIconEpochPlayDelayMs(): number {
  const remaining = navIconPlayTargetAtMs - Date.now()
  return remaining > 0 ? remaining : CONVERSATION_ICON_TRANSITION_DEFER_MS
}
