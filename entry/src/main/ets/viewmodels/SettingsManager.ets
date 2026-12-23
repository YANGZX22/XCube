import { ConfigurationConstant } from '@kit.AbilityKit'
import {
  getPreferencesService,
  ThemeMode,
  AppLanguage,
  ChatInFlightSendAction,
  DEFAULT_CHAT_AUTO_ARCHIVE_DAYS,
  DEFAULT_CHAT_AUTO_ARCHIVE_ENABLED,
  DEFAULT_CHAT_INFLIGHT_SEND_ACTION,
  DEFAULT_MARKDOWN_RENDERER,
  MarkdownRenderer,
  normalizeChatAutoArchiveDays,
  normalizeChatInFlightSendAction,
  PreferenceKeys
} from '../services/PreferencesService'
import {
  ColorTheme,
  ThemePalette,
  normalizeVisualEffectsMode,
  ThemeColorConfig,
  VisualEffectsMode
} from '../models/ThemeColors'
import { getThemeService } from '../services/ThemeService'
import { FIRST_STORY_BACKGROUND_DESIGN } from '../config/ChatBackgroundPresets'
import { getAppUiState, setAppUiStateValue } from '../state/AppUiState'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { MaterialEffectPreset, normalizeCardMaterialPreset, normalizeNavigationMaterialLevel } from '../config/MaterialEffectPreset'

// 设置变化回调接口
export interface SettingsChangeCallback {
  onThemeModeChanged: (mode: ThemeMode, colorMode: ConfigurationConstant.ColorMode) => void
  onLanguageChanged: (language: AppLanguage) => void
  onColorThemeChanged?: (theme: ColorTheme, colors: ThemeColorConfig) => void
  onVisualEffectsModeChanged?: (mode: VisualEffectsMode, colors: ThemeColorConfig) => void
  onNotificationSettingsChanged?: (enabled: boolean, notifyOnComplete: boolean, notifyOnFailed: boolean) => void
  onChatFontSizeChanged?: (size: number) => void
  onChatInputSettingsChanged?: (enterKeySend: boolean) => void
  onChatHideThinkingChanged?: (hideThinking: boolean) => void
  onChatDisplaySettingsChanged?: (orderedResponseHistory: boolean) => void
  onChatPasteLongTextAsAttachmentChanged?: (enabled: boolean) => void
  onChatInFlightSendActionChanged?: (action: ChatInFlightSendAction) => void
  onChatAutoArchiveChanged?: (enabled: boolean, days: number) => void
  onMaterialSettingsChanged?: (materialType: number, materialLevel: number, lightColorMode: string) => void
}

// 设置管理器 - 单例模式
export class SettingsManager {
  private static instance: SettingsManager | null = null
  private currentThemeMode: ThemeMode = ThemeMode.SYSTEM
  private currentLanguage: AppLanguage = AppLanguage.SYSTEM
  private visualEffectsMode: VisualEffectsMode = VisualEffectsMode.OFF
  private dynamicDailySayingEnabled: boolean = false
  private globalThemeWallpaperEnabled: boolean = false
  private notificationEnabled: boolean = true
  private notifyOnComplete: boolean = true
  private notifyOnFailed: boolean = true
  private chatFontSize: number = 15
  private chatSerifFontEnabled: boolean = false
  private chatSerifFontFamily: string = 'common'
  private chatSerifCjkFontFamily: string = 'source_han'
  private markdownRenderer: MarkdownRenderer = DEFAULT_MARKDOWN_RENDERER
  private chatInputEnterKeySend: boolean = false
  private chatHideThinking: boolean = false
  private chatOrderedResponseHistory: boolean = false
  private chatPasteLongTextAsAttachment: boolean = true
  private chatInFlightSendAction: ChatInFlightSendAction = DEFAULT_CHAT_INFLIGHT_SEND_ACTION
  private chatAutoArchiveEnabled: boolean = DEFAULT_CHAT_AUTO_ARCHIVE_ENABLED
  private chatAutoArchiveDays: number = DEFAULT_CHAT_AUTO_ARCHIVE_DAYS
  private ttsEnabled: boolean = true
  private animatedIconsEnabled: boolean = true
  private personalizedConversationIconsEnabled: boolean = true
  private tabletSidebarShowConversationIcons: boolean = false
  private hideNavBarLabels: boolean = false
  private materialType: number = 100    // ADAPTIVE
  private materialLevel: number = MaterialEffectPreset.STRONG
  private materialLevelSave: Promise<void> = Promise.resolve()
  private lightColorMode: string = 'default'
  private forceWrappedMaterialBlur: boolean = false
  private callbacks: SettingsChangeCallback[] = []
  private isInitialized: boolean = false
  private initPromise: Promise<void> | null = null

  private constructor() {
  }

  static getInstance(): SettingsManager {
    if (SettingsManager.instance === null) {
      SettingsManager.instance = new SettingsManager()
    }
    return SettingsManager.instance
  }

  // 初始化设置
  async initialize(): Promise<void> {
    if (this.isInitialized) {
      return
    }

    if (this.initPromise !== null) {
      return this.initPromise
    }

    this.initPromise = this.doInitialize()
    return this.initPromise
  }

  private async doInitialize(): Promise<void> {
    const preferencesService = getPreferencesService()
    this.currentThemeMode = await preferencesService.getThemeMode()
    this.currentLanguage = await preferencesService.getLanguage()
    const savedVisualEffects = normalizeVisualEffectsMode(await preferencesService.getVisualEffectsMode())
    if (savedVisualEffects === VisualEffectsMode.MANUSCRIPT) {
      await preferencesService.setVisualEffectsMode(VisualEffectsMode.OFF)
      await preferencesService.setChatBackgroundDesign(FIRST_STORY_BACKGROUND_DESIGN)
      setAppUiStateValue(AppStorageKeys.CHAT_BACKGROUND_DESIGN, FIRST_STORY_BACKGROUND_DESIGN)
    }
    this.visualEffectsMode = VisualEffectsMode.OFF
    this.dynamicDailySayingEnabled = await preferencesService.getDynamicDailySayingEnabled()
    this.globalThemeWallpaperEnabled = await preferencesService.getGlobalThemeWallpaperEnabled()
    this.notificationEnabled = await preferencesService.getNotifyEnabled()
    this.notifyOnComplete = await preferencesService.getNotifyOnComplete()
    this.notifyOnFailed = await preferencesService.getNotifyOnFailed()
    this.chatFontSize = await preferencesService.getChatFontSize()
    this.chatSerifFontEnabled = await preferencesService.getChatSerifFontEnabled()
    this.chatSerifFontFamily = await preferencesService.getChatSerifFontFamily()
    this.chatSerifCjkFontFamily = await preferencesService.getChatSerifCjkFontFamily()
    this.markdownRenderer = await preferencesService.getMarkdownRenderer()
    this.chatInputEnterKeySend = await preferencesService.getChatInputEnterKeySend()
    this.chatHideThinking = await preferencesService.getChatHideThinking()
    this.chatOrderedResponseHistory = await preferencesService.getChatOrderedResponseHistory()
    this.chatPasteLongTextAsAttachment = await preferencesService.getChatPasteLongTextAsAttachment()
    this.chatInFlightSendAction = await preferencesService.getChatInFlightSendAction()
    this.chatAutoArchiveEnabled = await preferencesService.getChatAutoArchiveEnabled()
    this.chatAutoArchiveDays = await preferencesService.getChatAutoArchiveDays()
    this.ttsEnabled = await preferencesService.getBoolean(PreferenceKeys.TTS_ENABLED, true)
    this.materialType = await preferencesService.getMaterialType()
    await this.loadMaterialLevels()
    this.lightColorMode = await preferencesService.getLightColorMode()
    this.forceWrappedMaterialBlur = await preferencesService.getForceWrappedMaterialBlur()
    this.animatedIconsEnabled = await preferencesService.getAnimatedIconsEnabled()
    this.personalizedConversationIconsEnabled = await preferencesService.getPersonalizedConversationIconsEnabled()
    this.tabletSidebarShowConversationIcons = await preferencesService.getTabletSidebarShowConversationIcons()
    this.hideNavBarLabels = await preferencesService.getHideNavBarLabels()
    const codeBlockWrapLines = await preferencesService.getCodeBlockWrapLines()
    const codeBlockShowLineNumbers = await preferencesService.getCodeBlockShowLineNumbers()
    const workspaceCodeWrapLines = await preferencesService.getWorkspaceCodeWrapLines()
    const workspaceCodeShowLineNumbers = await preferencesService.getWorkspaceCodeShowLineNumbers()
    setAppUiStateValue(AppStorageKeys.FORCE_WRAPPED_MATERIAL_BLUR, this.forceWrappedMaterialBlur)
    setAppUiStateValue(AppStorageKeys.ANIMATED_ICONS_ENABLED, this.animatedIconsEnabled)
    setAppUiStateValue(AppStorageKeys.PERSONALIZED_CONVERSATION_ICONS_ENABLED, this.personalizedConversationIconsEnabled)
    setAppUiStateValue(AppStorageKeys.TABLET_SIDEBAR_SHOW_CONVERSATION_ICONS, this.tabletSidebarShowConversationIcons)
    setAppUiStateValue(AppStorageKeys.HIDE_NAV_BAR_LABELS, this.hideNavBarLabels)
    setAppUiStateValue(AppStorageKeys.CHAT_SERIF_FONT_ENABLED, this.chatSerifFontEnabled)
    setAppUiStateValue(AppStorageKeys.VISUAL_EFFECTS_MODE, this.visualEffectsMode)
    setAppUiStateValue(AppStorageKeys.DYNAMIC_DAILY_SAYING_ENABLED, this.dynamicDailySayingEnabled)
    setAppUiStateValue(AppStorageKeys.GLOBAL_THEME_WALLPAPER_ENABLED, this.globalThemeWallpaperEnabled)
    setAppUiStateValue(AppStorageKeys.CHAT_SERIF_FONT_FAMILY, this.chatSerifFontFamily)
    setAppUiStateValue(AppStorageKeys.CHAT_SERIF_CJK_FONT_FAMILY, this.chatSerifCjkFontFamily)
    setAppUiStateValue(AppStorageKeys.MARKDOWN_RENDERER, this.markdownRenderer)
    setAppUiStateValue(AppStorageKeys.CODE_BLOCK_WRAP_LINES, codeBlockWrapLines)
    setAppUiStateValue(AppStorageKeys.CODE_BLOCK_SHOW_LINE_NUMBERS, codeBlockShowLineNumbers)
    setAppUiStateValue(AppStorageKeys.WORKSPACE_CODE_WRAP_LINES, workspaceCodeWrapLines)
    setAppUiStateValue(AppStorageKeys.WORKSPACE_CODE_SHOW_LINE_NUMBERS, workspaceCodeShowLineNumbers)
    setAppUiStateValue(AppStorageKeys.CHAT_INPUT_ENTER_KEY_SEND, this.chatInputEnterKeySend)
    setAppUiStateValue(AppStorageKeys.CHAT_HIDE_THINKING, this.chatHideThinking)
    setAppUiStateValue(AppStorageKeys.CHAT_ORDERED_RESPONSE_HISTORY, this.chatOrderedResponseHistory)
    setAppUiStateValue(AppStorageKeys.CHAT_PASTE_LONG_TEXT_AS_ATTACHMENT, this.chatPasteLongTextAsAttachment)
    setAppUiStateValue(AppStorageKeys.CHAT_INFLIGHT_SEND_ACTION, this.chatInFlightSendAction)
    setAppUiStateValue(AppStorageKeys.CHAT_AUTO_ARCHIVE_ENABLED, this.chatAutoArchiveEnabled)
    setAppUiStateValue(AppStorageKeys.CHAT_AUTO_ARCHIVE_DAYS, this.chatAutoArchiveDays)
    setAppUiStateValue(AppStorageKeys.TTS_ENABLED, this.ttsEnabled)
    this.isInitialized = true
  }

  // 重新加载设置（导入后刷新用）
  async reload(): Promise<void> {
    const preferencesService = getPreferencesService()
    this.currentThemeMode = await preferencesService.getThemeMode()
    this.currentLanguage = await preferencesService.getLanguage()
    const savedVisualEffects = normalizeVisualEffectsMode(await preferencesService.getVisualEffectsMode())
    if (savedVisualEffects === VisualEffectsMode.MANUSCRIPT) {
      await preferencesService.setVisualEffectsMode(VisualEffectsMode.OFF)
      await preferencesService.setChatBackgroundDesign(FIRST_STORY_BACKGROUND_DESIGN)
      setAppUiStateValue(AppStorageKeys.CHAT_BACKGROUND_DESIGN, FIRST_STORY_BACKGROUND_DESIGN)
    }
    this.visualEffectsMode = VisualEffectsMode.OFF
    this.dynamicDailySayingEnabled = await preferencesService.getDynamicDailySayingEnabled()
    this.globalThemeWallpaperEnabled = await preferencesService.getGlobalThemeWallpaperEnabled()
    this.notificationEnabled = await preferencesService.getNotifyEnabled()
    this.notifyOnComplete = await preferencesService.getNotifyOnComplete()
    this.notifyOnFailed = await preferencesService.getNotifyOnFailed()
    this.chatFontSize = await preferencesService.getChatFontSize()
    this.chatSerifFontEnabled = await preferencesService.getChatSerifFontEnabled()
    this.chatSerifFontFamily = await preferencesService.getChatSerifFontFamily()
    this.chatSerifCjkFontFamily = await preferencesService.getChatSerifCjkFontFamily()
    this.markdownRenderer = await preferencesService.getMarkdownRenderer()
    this.chatInputEnterKeySend = await preferencesService.getChatInputEnterKeySend()
    this.chatHideThinking = await preferencesService.getChatHideThinking()
    this.chatOrderedResponseHistory = await preferencesService.getChatOrderedResponseHistory()
    this.chatPasteLongTextAsAttachment = await preferencesService.getChatPasteLongTextAsAttachment()
    this.chatInFlightSendAction = await preferencesService.getChatInFlightSendAction()
    this.chatAutoArchiveEnabled = await preferencesService.getChatAutoArchiveEnabled()
    this.chatAutoArchiveDays = await preferencesService.getChatAutoArchiveDays()
    this.ttsEnabled = await preferencesService.getBoolean(PreferenceKeys.TTS_ENABLED, true)
    this.materialType = await preferencesService.getMaterialType()
    await this.loadMaterialLevels()
    this.lightColorMode = await preferencesService.getLightColorMode()
    this.forceWrappedMaterialBlur = await preferencesService.getForceWrappedMaterialBlur()
    this.animatedIconsEnabled = await preferencesService.getAnimatedIconsEnabled()
    this.personalizedConversationIconsEnabled = await preferencesService.getPersonalizedConversationIconsEnabled()
    this.tabletSidebarShowConversationIcons = await preferencesService.getTabletSidebarShowConversationIcons()
    this.hideNavBarLabels = await preferencesService.getHideNavBarLabels()
    const codeBlockWrapLines = await preferencesService.getCodeBlockWrapLines()
    const codeBlockShowLineNumbers = await preferencesService.getCodeBlockShowLineNumbers()
    const workspaceCodeWrapLines = await preferencesService.getWorkspaceCodeWrapLines()
    const workspaceCodeShowLineNumbers = await preferencesService.getWorkspaceCodeShowLineNumbers()
    setAppUiStateValue(AppStorageKeys.FORCE_WRAPPED_MATERIAL_BLUR, this.forceWrappedMaterialBlur)
    setAppUiStateValue(AppStorageKeys.ANIMATED_ICONS_ENABLED, this.animatedIconsEnabled)
    setAppUiStateValue(AppStorageKeys.PERSONALIZED_CONVERSATION_ICONS_ENABLED, this.personalizedConversationIconsEnabled)
    setAppUiStateValue(AppStorageKeys.TABLET_SIDEBAR_SHOW_CONVERSATION_ICONS, this.tabletSidebarShowConversationIcons)
    setAppUiStateValue(AppStorageKeys.HIDE_NAV_BAR_LABELS, this.hideNavBarLabels)
    setAppUiStateValue(AppStorageKeys.CHAT_SERIF_FONT_ENABLED, this.chatSerifFontEnabled)
    setAppUiStateValue(AppStorageKeys.VISUAL_EFFECTS_MODE, this.visualEffectsMode)
    setAppUiStateValue(AppStorageKeys.DYNAMIC_DAILY_SAYING_ENABLED, this.dynamicDailySayingEnabled)
    setAppUiStateValue(AppStorageKeys.GLOBAL_THEME_WALLPAPER_ENABLED, this.globalThemeWallpaperEnabled)
    setAppUiStateValue(AppStorageKeys.CHAT_SERIF_FONT_FAMILY, this.chatSerifFontFamily)
    setAppUiStateValue(AppStorageKeys.CHAT_SERIF_CJK_FONT_FAMILY, this.chatSerifCjkFontFamily)
    setAppUiStateValue(AppStorageKeys.MARKDOWN_RENDERER, this.markdownRenderer)
    setAppUiStateValue(AppStorageKeys.CODE_BLOCK_WRAP_LINES, codeBlockWrapLines)
    setAppUiStateValue(AppStorageKeys.CODE_BLOCK_SHOW_LINE_NUMBERS, codeBlockShowLineNumbers)
    setAppUiStateValue(AppStorageKeys.WORKSPACE_CODE_WRAP_LINES, workspaceCodeWrapLines)
    setAppUiStateValue(AppStorageKeys.WORKSPACE_CODE_SHOW_LINE_NUMBERS, workspaceCodeShowLineNumbers)
    setAppUiStateValue(AppStorageKeys.CHAT_INPUT_ENTER_KEY_SEND, this.chatInputEnterKeySend)
    setAppUiStateValue(AppStorageKeys.CHAT_HIDE_THINKING, this.chatHideThinking)
    setAppUiStateValue(AppStorageKeys.CHAT_ORDERED_RESPONSE_HISTORY, this.chatOrderedResponseHistory)
    setAppUiStateValue(AppStorageKeys.CHAT_PASTE_LONG_TEXT_AS_ATTACHMENT, this.chatPasteLongTextAsAttachment)
    setAppUiStateValue(AppStorageKeys.CHAT_INFLIGHT_SEND_ACTION, this.chatInFlightSendAction)
    setAppUiStateValue(AppStorageKeys.CHAT_AUTO_ARCHIVE_ENABLED, this.chatAutoArchiveEnabled)
    setAppUiStateValue(AppStorageKeys.CHAT_AUTO_ARCHIVE_DAYS, this.chatAutoArchiveDays)
    setAppUiStateValue(AppStorageKeys.TTS_ENABLED, this.ttsEnabled)
  }

  // 等待初始化完成
  async waitForInitialization(): Promise<void> {
    if (this.isInitialized) {
      return
    }
    if (this.initPromise !== null) {
      return this.initPromise
    }
    // 如果还没开始初始化，等待一小段时间后重试
    return new Promise((resolve) => {
      const checkInit = (): void => {
        if (this.isInitialized) {
          resolve()
        } else {
          setTimeout(checkInit, 50)
        }
      }
      checkInit()
    })
  }

  // 注册设置变化回调
  registerCallback(callback: SettingsChangeCallback): void {
    this.callbacks.push(callback)
  }

  // 取消注册回调
  unregisterCallback(callback: SettingsChangeCallback): void {
    const index = this.callbacks.indexOf(callback)
    if (index >= 0) {
      this.callbacks.splice(index, 1)
    }
  }

  // 获取当前主题模式
  getThemeMode(): ThemeMode {
    return this.currentThemeMode
  }

  // 设置主题模式
  async setThemeMode(mode: ThemeMode): Promise<void> {
    if (this.currentThemeMode === mode) {
      return
    }

    this.currentThemeMode = mode
    await getPreferencesService().setThemeMode(mode)

    // 计算实际的颜色模式
    const colorMode = this.getColorModeFromTheme(mode)

    // 通知所有监听者
    for (let i = 0; i < this.callbacks.length; i++) {
      this.callbacks[i].onThemeModeChanged(mode, colorMode)
    }
  }

  // 根据主题模式获取系统颜色模式
  getColorModeFromTheme(mode: ThemeMode): ConfigurationConstant.ColorMode {
    if (mode === ThemeMode.LIGHT) {
      return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
    } else if (mode === ThemeMode.DARK) {
      return ConfigurationConstant.ColorMode.COLOR_MODE_DARK
    } else {
      return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET
    }
  }

  // 获取当前语言
  getLanguage(): AppLanguage {
    return this.currentLanguage
  }

  // 设置语言
  async setLanguage(language: AppLanguage): Promise<void> {
    if (this.currentLanguage === language) {
      return
    }

    this.currentLanguage = language
    await getPreferencesService().setLanguage(language)

    // 通知所有监听者
    for (let i = 0; i < this.callbacks.length; i++) {
      this.callbacks[i].onLanguageChanged(language)
    }
  }

  getVisualEffectsMode(): VisualEffectsMode {
    return getThemeService().getVisualEffectsMode()
  }

  async setVisualEffectsMode(mode: VisualEffectsMode): Promise<void> {
    const normalizedMode = normalizeVisualEffectsMode(mode as string)
    if (this.visualEffectsMode === normalizedMode && getThemeService().getVisualEffectsMode() === normalizedMode) {
      return
    }
    await getThemeService().setVisualEffectsMode(normalizedMode)
    this.visualEffectsMode = normalizedMode
    const colors = getThemeService().getCurrentColors()
    for (let i = 0; i < this.callbacks.length; i++) {
      const callback = this.callbacks[i]
      if (callback.onVisualEffectsModeChanged !== undefined) {
        callback.onVisualEffectsModeChanged(normalizedMode, colors)
      }
    }
  }

  // 获取主题模式显示文本
  getThemeModeDisplayText(mode: ThemeMode): Resource {
    if (mode === ThemeMode.LIGHT) {
      return $r('app.string.theme_light')
    } else if (mode === ThemeMode.DARK) {
      return $r('app.string.theme_dark')
    } else {
      return $r('app.string.theme_system')
    }
  }

  // 获取语言显示文本
  getLanguageDisplayText(language: AppLanguage): Resource {
    if (language === AppLanguage.ZH_CN) {
      return $r('app.string.language_zh_cn')
    } else if (language === AppLanguage.EN_US) {
      return $r('app.string.language_en_us')
    } else {
      return $r('app.string.language_system')
    }
  }

  // ========== 通知设置相关方法 ==========

  getNotificationEnabled(): boolean {
    return this.notificationEnabled
  }

  getNotifyOnCompleteEnabled(): boolean {
    return this.notifyOnComplete
  }

  getNotifyOnFailedEnabled(): boolean {
    return this.notifyOnFailed
  }

  async setNotificationEnabled(enabled: boolean): Promise<void> {
    if (this.notificationEnabled === enabled) {
      return
    }

    this.notificationEnabled = enabled
    await getPreferencesService().setNotifyEnabled(enabled)
    this.notifyNotificationSettingsChanged()
  }

  async setNotifyOnCompleteEnabled(enabled: boolean): Promise<void> {
    if (this.notifyOnComplete === enabled) {
      return
    }

    this.notifyOnComplete = enabled
    await getPreferencesService().setNotifyOnComplete(enabled)
    this.notifyNotificationSettingsChanged()
  }

  async setNotifyOnFailedEnabled(enabled: boolean): Promise<void> {
    if (this.notifyOnFailed === enabled) {
      return
    }

    this.notifyOnFailed = enabled
    await getPreferencesService().setNotifyOnFailed(enabled)
    this.notifyNotificationSettingsChanged()
  }

  private notifyNotificationSettingsChanged(): void {
    for (let i = 0; i < this.callbacks.length; i++) {
      const callback = this.callbacks[i]
      if (callback.onNotificationSettingsChanged !== undefined) {
        callback.onNotificationSettingsChanged(
          this.notificationEnabled,
          this.notifyOnComplete,
          this.notifyOnFailed
        )
      }
    }
  }

  // ========== 聊天字体大小相关方法 ==========

  getChatFontSize(): number {
    return this.chatFontSize
  }

  async setChatFontSize(size: number): Promise<void> {
    if (this.chatFontSize === size) {
      return
    }

    this.chatFontSize = size
    await getPreferencesService().setChatFontSize(size)
    setAppUiStateValue(AppStorageKeys.CHAT_FONT_SIZE, size)

    for (let i = 0; i < this.callbacks.length; i++) {
      const callback = this.callbacks[i]
      if (callback.onChatFontSizeChanged !== undefined) {
        callback.onChatFontSizeChanged(size)
      }
    }
  }

  getChatSerifFontEnabled(): boolean {
    return this.chatSerifFontEnabled
  }

  async setChatSerifFontEnabled(enabled: boolean): Promise<void> {
    if (this.chatSerifFontEnabled === enabled) {
      return
    }

    await getPreferencesService().setChatSerifFontEnabled(enabled)
    this.chatSerifFontEnabled = enabled
    setAppUiStateValue(AppStorageKeys.CHAT_SERIF_FONT_ENABLED, enabled)
  }

  getChatSerifFontFamily(): string {
    return this.chatSerifFontFamily
  }

  async setChatSerifFontFamily(fontFamily: string): Promise<void> {
    if (this.chatSerifFontFamily === fontFamily) {
      return
    }

    await getPreferencesService().setChatSerifFontFamily(fontFamily)
    this.chatSerifFontFamily = fontFamily
    setAppUiStateValue(AppStorageKeys.CHAT_SERIF_FONT_FAMILY, fontFamily)
  }

  getChatSerifCjkFontFamily(): string {
    return this.chatSerifCjkFontFamily
  }

  async setChatSerifCjkFontFamily(fontFamily: string): Promise<void> {
    if (this.chatSerifCjkFontFamily === fontFamily) {
      return
    }

    await getPreferencesService().setChatSerifCjkFontFamily(fontFamily)
    this.chatSerifCjkFontFamily = fontFamily
    setAppUiStateValue(AppStorageKeys.CHAT_SERIF_CJK_FONT_FAMILY, fontFamily)
  }

  getMarkdownRenderer(): MarkdownRenderer {
    return this.markdownRenderer
  }

  async setMarkdownRenderer(renderer: MarkdownRenderer): Promise<void> {
    if (this.markdownRenderer === renderer) {
      return
    }

    await getPreferencesService().setMarkdownRenderer(renderer)
    this.markdownRenderer = renderer
    setAppUiStateValue(AppStorageKeys.MARKDOWN_RENDERER, renderer)
  }

  // ========== 聊天输入设置相关方法 ==========

  getChatInputEnterKeySend(): boolean {
    return this.chatInputEnterKeySend
  }

  async setChatInputEnterKeySend(enabled: boolean): Promise<void> {
    if (this.chatInputEnterKeySend === enabled) {
      return
    }

    this.chatInputEnterKeySend = enabled
    await getPreferencesService().setChatInputEnterKeySend(enabled)
    setAppUiStateValue(AppStorageKeys.CHAT_INPUT_ENTER_KEY_SEND, enabled)

    for (let i = 0; i < this.callbacks.length; i++) {
      const callback = this.callbacks[i]
      if (callback.onChatInputSettingsChanged !== undefined) {
        callback.onChatInputSettingsChanged(enabled)
      }
    }
  }

  getChatHideThinking(): boolean {
    return this.chatHideThinking
  }

  async setChatHideThinking(enabled: boolean): Promise<void> {
    if (this.chatHideThinking === enabled) {
      return
    }

    this.chatHideThinking = enabled
    await getPreferencesService().setChatHideThinking(enabled)
    setAppUiStateValue(AppStorageKeys.CHAT_HIDE_THINKING, enabled)

    for (let i = 0; i < this.callbacks.length; i++) {
      const callback = this.callbacks[i]
      if (callback.onChatHideThinkingChanged !== undefined) {
        callback.onChatHideThinkingChanged(enabled)
      }
    }
  }

  getChatOrderedResponseHistory(): boolean {
    return this.chatOrderedResponseHistory
  }

  async setChatOrderedResponseHistory(enabled: boolean): Promise<void> {
    if (this.chatOrderedResponseHistory === enabled) {
      return
    }

    this.chatOrderedResponseHistory = enabled
    await getPreferencesService().setChatOrderedResponseHistory(enabled)
    setAppUiStateValue(AppStorageKeys.CHAT_ORDERED_RESPONSE_HISTORY, enabled)

    for (let i = 0; i < this.callbacks.length; i++) {
      const callback = this.callbacks[i]
      if (callback.onChatDisplaySettingsChanged !== undefined) {
        callback.onChatDisplaySettingsChanged(enabled)
      }
    }
  }

  getChatPasteLongTextAsAttachment(): boolean {
    return this.chatPasteLongTextAsAttachment
  }

  async setChatPasteLongTextAsAttachment(enabled: boolean): Promise<void> {
    if (this.chatPasteLongTextAsAttachment === enabled) {
      return
    }

    this.chatPasteLongTextAsAttachment = enabled
    await getPreferencesService().setChatPasteLongTextAsAttachment(enabled)
    setAppUiStateValue(AppStorageKeys.CHAT_PASTE_LONG_TEXT_AS_ATTACHMENT, enabled)

    for (let i = 0; i < this.callbacks.length; i++) {
      const callback = this.callbacks[i]
      if (callback.onChatPasteLongTextAsAttachmentChanged !== undefined) {
        callback.onChatPasteLongTextAsAttachmentChanged(enabled)
      }
    }
  }

  getChatInFlightSendAction(): ChatInFlightSendAction {
    return this.chatInFlightSendAction
  }

  async setChatInFlightSendAction(action: ChatInFlightSendAction): Promise<void> {
    const normalized = normalizeChatInFlightSendAction(action)
    if (this.chatInFlightSendAction === normalized) {
      return
    }

    this.chatInFlightSendAction = normalized
    await getPreferencesService().setChatInFlightSendAction(normalized)
    setAppUiStateValue(AppStorageKeys.CHAT_INFLIGHT_SEND_ACTION, normalized)

    for (let i = 0; i < this.callbacks.length; i++) {
      const callback = this.callbacks[i]
      if (callback.onChatInFlightSendActionChanged !== undefined) {
        callback.onChatInFlightSendActionChanged(normalized)
      }
    }
  }

  getChatAutoArchiveEnabled(): boolean {
    return this.chatAutoArchiveEnabled
  }

  async setChatAutoArchiveEnabled(enabled: boolean): Promise<void> {
    if (this.chatAutoArchiveEnabled === enabled) {
      return
    }

    this.chatAutoArchiveEnabled = enabled
    await getPreferencesService().setChatAutoArchiveEnabled(enabled)
    setAppUiStateValue(AppStorageKeys.CHAT_AUTO_ARCHIVE_ENABLED, enabled)

    for (let i = 0; i < this.callbacks.length; i++) {
      const callback = this.callbacks[i]
      if (callback.onChatAutoArchiveChanged !== undefined) {
        callback.onChatAutoArchiveChanged(this.chatAutoArchiveEnabled, this.chatAutoArchiveDays)
      }
    }
  }

  getChatAutoArchiveDays(): number {
    return this.chatAutoArchiveDays
  }

  async setChatAutoArchiveDays(days: number): Promise<void> {
    const normalized = normalizeChatAutoArchiveDays(days)
    if (this.chatAutoArchiveDays === normalized) {
      return
    }

    this.chatAutoArchiveDays = normalized
    await getPreferencesService().setChatAutoArchiveDays(normalized)
    setAppUiStateValue(AppStorageKeys.CHAT_AUTO_ARCHIVE_DAYS, normalized)

    for (let i = 0; i < this.callbacks.length; i++) {
      const callback = this.callbacks[i]
      if (callback.onChatAutoArchiveChanged !== undefined) {
        callback.onChatAutoArchiveChanged(this.chatAutoArchiveEnabled, this.chatAutoArchiveDays)
      }
    }
  }

  // ========== 材质效果相关方法 ==========

  getMaterialType(): number {
    return this.materialType
  }

  getMaterialLevel(): number {
    return this.materialLevel
  }

  getLightColorMode(): string {
    return this.lightColorMode
  }

  getForceWrappedMaterialBlur(): boolean {
    return this.forceWrappedMaterialBlur
  }

  async setForceWrappedMaterialBlur(enabled: boolean): Promise<void> {
    if (this.forceWrappedMaterialBlur === enabled) {
      return
    }
    await getPreferencesService().setForceWrappedMaterialBlur(enabled)
    this.forceWrappedMaterialBlur = enabled
    setAppUiStateValue(AppStorageKeys.FORCE_WRAPPED_MATERIAL_BLUR, enabled)
  }

  getAnimatedIconsEnabled(): boolean {
    return this.animatedIconsEnabled
  }

  async setAnimatedIconsEnabled(enabled: boolean): Promise<void> {
    if (this.animatedIconsEnabled === enabled) {
      return
    }
    await getPreferencesService().setAnimatedIconsEnabled(enabled)
    this.animatedIconsEnabled = enabled
    setAppUiStateValue(AppStorageKeys.ANIMATED_ICONS_ENABLED, enabled)
  }

  getPersonalizedConversationIconsEnabled(): boolean {
    return this.personalizedConversationIconsEnabled
  }

  async setPersonalizedConversationIconsEnabled(enabled: boolean): Promise<void> {
    if (this.personalizedConversationIconsEnabled === enabled) {
      return
    }
    await getPreferencesService().setPersonalizedConversationIconsEnabled(enabled)
    this.personalizedConversationIconsEnabled = enabled
    setAppUiStateValue(AppStorageKeys.PERSONALIZED_CONVERSATION_ICONS_ENABLED, enabled)
  }

  getTabletSidebarShowConversationIcons(): boolean {
    return this.tabletSidebarShowConversationIcons
  }

  async setTabletSidebarShowConversationIcons(enabled: boolean): Promise<void> {
    if (this.tabletSidebarShowConversationIcons === enabled) {
      return
    }
    await getPreferencesService().setTabletSidebarShowConversationIcons(enabled)
    this.tabletSidebarShowConversationIcons = enabled
    setAppUiStateValue(AppStorageKeys.TABLET_SIDEBAR_SHOW_CONVERSATION_ICONS, enabled)
  }

  getHideNavBarLabels(): boolean {
    return this.hideNavBarLabels
  }

  async setHideNavBarLabels(enabled: boolean): Promise<void> {
    if (this.hideNavBarLabels === enabled) {
      return
    }
    await getPreferencesService().setHideNavBarLabels(enabled)
    this.hideNavBarLabels = enabled
    setAppUiStateValue(AppStorageKeys.HIDE_NAV_BAR_LABELS, enabled)
  }

  async setMaterialType(materialType: number): Promise<void> {
    if (this.materialType === materialType) {
      return
    }

    this.materialType = materialType
    await getPreferencesService().setMaterialType(materialType)
    setAppUiStateValue(AppStorageKeys.MATERIAL_TYPE, materialType)
    this.notifyMaterialSettingsChanged()
  }

  setMaterialLevel(materialLevel: number): Promise<void> {
    return this.queueMaterialChange(async (): Promise<void> => {
      const level = normalizeNavigationMaterialLevel(materialLevel)
      if (this.materialLevel === level) return
      await getPreferencesService().setMaterialLevel(level)
      this.materialLevel = level
      setAppUiStateValue(AppStorageKeys.MATERIAL_LEVEL, level)
      this.notifyMaterialSettingsChanged()
    })
  }

  setCardMaterialPreset(preset: number): Promise<void> {
    return this.queueMaterialChange(async (): Promise<void> => {
      const value = normalizeCardMaterialPreset(preset)
      if (getAppUiState().cardMaterialPreset === value) return
      await getPreferencesService().setCardMaterialPreset(value)
      setAppUiStateValue(AppStorageKeys.CARD_MATERIAL_PRESET, value)
    })
  }

  async setCodeBlockWrapLines(enabled: boolean): Promise<void> {
    if (getAppUiState().codeBlockWrapLines === enabled) {
      return
    }
    setAppUiStateValue(AppStorageKeys.CODE_BLOCK_WRAP_LINES, enabled)
    await getPreferencesService().setCodeBlockWrapLines(enabled)
  }

  async setCodeBlockShowLineNumbers(enabled: boolean): Promise<void> {
    if (getAppUiState().codeBlockShowLineNumbers === enabled) {
      return
    }
    setAppUiStateValue(AppStorageKeys.CODE_BLOCK_SHOW_LINE_NUMBERS, enabled)
    await getPreferencesService().setCodeBlockShowLineNumbers(enabled)
  }

  async setWorkspaceCodeWrapLines(enabled: boolean): Promise<void> {
    if (getAppUiState().workspaceCodeWrapLines === enabled) {
      return
    }
    setAppUiStateValue(AppStorageKeys.WORKSPACE_CODE_WRAP_LINES, enabled)
    await getPreferencesService().setWorkspaceCodeWrapLines(enabled)
  }

  async setWorkspaceCodeShowLineNumbers(enabled: boolean): Promise<void> {
    if (getAppUiState().workspaceCodeShowLineNumbers === enabled) {
      return
    }
    setAppUiStateValue(AppStorageKeys.WORKSPACE_CODE_SHOW_LINE_NUMBERS, enabled)
    await getPreferencesService().setWorkspaceCodeShowLineNumbers(enabled)
  }

  private loadMaterialLevels(): Promise<void> {
    return this.queueMaterialChange(async (): Promise<void> => {
      const preferences = getPreferencesService()
      const navigation = await preferences.getMaterialLevel()
      const cards = await preferences.getCardMaterialPreset()
      this.materialLevel = navigation
      setAppUiStateValue(AppStorageKeys.MATERIAL_LEVEL, navigation)
      setAppUiStateValue(AppStorageKeys.CARD_MATERIAL_PRESET, cards)
    })
  }

  private queueMaterialChange(change: () => Promise<void>): Promise<void> {
    const save = this.materialLevelSave.then(change)
    // 一次保存失败仍允许下一次切换。
    this.materialLevelSave = save.catch((): void => {})
    return save
  }

  async setLightColorMode(mode: string): Promise<void> {
    if (this.lightColorMode === mode) {
      return
    }

    this.lightColorMode = mode
    await getPreferencesService().setLightColorMode(mode)
    setAppUiStateValue(AppStorageKeys.LIGHT_COLOR_MODE, mode)
    this.notifyMaterialSettingsChanged()
  }

  private notifyMaterialSettingsChanged(): void {
    for (let i = 0; i < this.callbacks.length; i++) {
      const callback = this.callbacks[i]
      if (callback.onMaterialSettingsChanged !== undefined) {
        callback.onMaterialSettingsChanged(this.materialType, this.materialLevel, this.lightColorMode)
      }
    }
  }

  // ========== 主题配色相关方法 ==========

  // 获取当前主题配色
  getColorTheme(): ColorTheme {
    return getThemeService().getColorTheme()
  }

  getChatBackgroundDesign(): string {
    return getThemeService().getChatBackgroundDesign()
  }

  async setChatBackgroundDesign(designKey: string): Promise<void> {
    await getThemeService().setChatBackgroundDesign(designKey)

    const theme = getThemeService().getColorTheme()
    const colors = getThemeService().getCurrentColors()
    for (let i = 0; i < this.callbacks.length; i++) {
      const callback = this.callbacks[i]
      if (callback.onColorThemeChanged !== undefined) {
        callback.onColorThemeChanged(theme, colors)
      }
    }
  }

  getDynamicDailySayingEnabled(): boolean {
    return this.dynamicDailySayingEnabled
  }

  async setDynamicDailySayingEnabled(enabled: boolean): Promise<void> {
    if (this.dynamicDailySayingEnabled === enabled) {
      return
    }
    this.dynamicDailySayingEnabled = enabled
    await getPreferencesService().setDynamicDailySayingEnabled(enabled)
    setAppUiStateValue(AppStorageKeys.DYNAMIC_DAILY_SAYING_ENABLED, enabled)
  }

  getGlobalThemeWallpaperEnabled(): boolean {
    return this.globalThemeWallpaperEnabled
  }

  async setGlobalThemeWallpaperEnabled(enabled: boolean): Promise<void> {
    if (this.globalThemeWallpaperEnabled === enabled) {
      return
    }
    this.globalThemeWallpaperEnabled = enabled
    await getPreferencesService().setGlobalThemeWallpaperEnabled(enabled)
    setAppUiStateValue(AppStorageKeys.GLOBAL_THEME_WALLPAPER_ENABLED, enabled)
  }

  // 设置主题配色
  async setColorTheme(theme: ColorTheme, approvedPalette?: ThemePalette): Promise<void> {
    await getThemeService().setColorTheme(theme, approvedPalette)

    // 通知所有监听者
    const colors = getThemeService().getCurrentColors()
    for (let i = 0; i < this.callbacks.length; i++) {
      const callback = this.callbacks[i]
      if (callback.onColorThemeChanged !== undefined) {
        callback.onColorThemeChanged(theme, colors)
      }
    }
  }

  // 获取主题配色显示文本
  getColorThemeDisplayText(theme: ColorTheme): Resource {
    if (theme === ColorTheme.ATELIER) {
      return $r('app.string.theme_color_atelier')
    } else if (theme === ColorTheme.LAVENDER) {
      return $r('app.string.theme_color_lavender')
    } else if (theme === ColorTheme.CLAUDE) {
      return $r('app.string.theme_color_claude')
    } else if (theme === ColorTheme.PORCELAIN) {
      return $r('app.string.theme_color_porcelain')
    } else if (theme === ColorTheme.HERBARIUM) {
      return $r('app.string.theme_color_herbarium')
    } else if (theme === ColorTheme.SALON) {
      return $r('app.string.theme_color_salon')
    } else if (theme === ColorTheme.GALLERY) {
      return $r('app.string.theme_color_gallery')
    } else if (theme === ColorTheme.NOCTURNE) {
      return $r('app.string.theme_color_nocturne')
    } else if (theme === ColorTheme.HARMONY) {
      return $r('app.string.theme_color_harmony')
    } else if (theme === ColorTheme.AI) {
      return $r('app.string.theme_color_ai')
    } else {
      return $r('app.string.theme_color_lavender')
    }
  }
}

// 导出单例获取方法
export function getSettingsManager(): SettingsManager {
  return SettingsManager.getInstance()
}
