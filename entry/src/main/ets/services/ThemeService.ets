import {
  ALL_THEMES,
  ColorTheme,
  getManuscriptColors,
  getThemeById,
  getThemeColors,
  normalizeVisualEffectsMode,
  resolveColorThemeId,
  ThemeColorConfig,
  ThemeInfo,
  ThemePalette,
  VisualEffectsMode
} from '../models/ThemeColors'
import { getPreferencesService, PreferenceKeys } from './PreferencesService'
import { readAiThemePalette } from '../utils/AiThemeUtils'
import { AppStorageKeys } from '../config/AppStorageKeys'
import {
  buildThemeColorConfigFromBackground,
  FIRST_STORY_BACKGROUND_DESIGN,
  INCOGNITO_BACKGROUND_DESIGN,
  normalizeChatBackgroundDesign
} from '../config/ChatBackgroundPresets'
import { applyThemeToAppUiState, setAppUiStateValue } from '../state/AppUiState'
import { refreshAllThemeAwareForms } from '../utils/FormThemeSyncUtils'

// 主题变化回调接口
export interface ThemeColorChangeCallback {
  onColorThemeChanged: (theme: ColorTheme, colors: ThemeColorConfig) => void
}

// AppStorage 中的主题颜色键名
export class ThemeStorageKeys {
  static readonly COLOR_THEME: string = AppStorageKeys.COLOR_THEME
  static readonly THEME_PRIMARY: string = AppStorageKeys.THEME_PRIMARY
  static readonly THEME_PRIMARY_LIGHT: string = AppStorageKeys.THEME_PRIMARY_LIGHT
  static readonly THEME_BACKGROUND: string = AppStorageKeys.THEME_BACKGROUND
  static readonly THEME_SURFACE: string = AppStorageKeys.THEME_SURFACE
  static readonly THEME_DIVIDER: string = AppStorageKeys.THEME_DIVIDER
  static readonly THEME_USER_BUBBLE: string = AppStorageKeys.THEME_USER_BUBBLE
  static readonly THEME_USER_BUBBLE_TEXT: string = AppStorageKeys.THEME_USER_BUBBLE_TEXT
  static readonly THEME_AI_BUBBLE: string = AppStorageKeys.THEME_AI_BUBBLE
  static readonly THEME_TEXT_PRIMARY: string = AppStorageKeys.THEME_TEXT_PRIMARY
  static readonly THEME_TEXT_SECONDARY: string = AppStorageKeys.THEME_TEXT_SECONDARY
  static readonly THEME_TEXT_TERTIARY: string = AppStorageKeys.THEME_TEXT_TERTIARY
  static readonly THEME_MARKDOWN_TITLE: string = AppStorageKeys.THEME_MARKDOWN_TITLE
  static readonly THEME_MARKDOWN_TEXT: string = AppStorageKeys.THEME_MARKDOWN_TEXT
  static readonly THEME_MARKDOWN_LINK: string = AppStorageKeys.THEME_MARKDOWN_LINK
  static readonly THEME_MARKDOWN_LINK_BG: string = AppStorageKeys.THEME_MARKDOWN_LINK_BG
  static readonly THEME_MARKDOWN_CODE_BG: string = AppStorageKeys.THEME_MARKDOWN_CODE_BG
  static readonly THEME_MARKDOWN_CODE_TEXT: string = AppStorageKeys.THEME_MARKDOWN_CODE_TEXT
  static readonly THEME_MARKDOWN_QUOTE_BG: string = AppStorageKeys.THEME_MARKDOWN_QUOTE_BG
  static readonly THEME_MARKDOWN_TABLE_BG: string = AppStorageKeys.THEME_MARKDOWN_TABLE_BG
  static readonly THEME_MARKDOWN_TABLE_HEADER_BG: string = AppStorageKeys.THEME_MARKDOWN_TABLE_HEADER_BG
  static readonly THEME_MARKDOWN_TABLE_ALT_BG: string = AppStorageKeys.THEME_MARKDOWN_TABLE_ALT_BG
  static readonly THEME_MARKDOWN_TABLE_BORDER: string = AppStorageKeys.THEME_MARKDOWN_TABLE_BORDER
}

// 偏好设置键名
const PREF_KEY_COLOR_THEME = AppStorageKeys.COLOR_THEME
const PREF_KEY_VISUAL_EFFECTS_MODE = AppStorageKeys.VISUAL_EFFECTS_MODE

@ObservedV2
class ApprovedAiTheme {
  @Trace palette: ThemePalette | undefined = undefined
}

// 主题服务 - 单例模式
export class ThemeService {
  readonly aiTheme: ApprovedAiTheme = new ApprovedAiTheme()
  private pendingSelection: Promise<void> = Promise.resolve()

  private async restorePalette(savedTheme: string): Promise<ColorTheme> {
    this.aiTheme.palette = readAiThemePalette(await getPreferencesService().getString(PreferenceKeys.AI_THEME_PALETTE, ''))
    return savedTheme === ColorTheme.AI && !this.aiTheme.palette ? ColorTheme.LAVENDER : resolveColorThemeId(savedTheme)
  }
  private static instance: ThemeService | null = null
  private currentTheme: ColorTheme = ColorTheme.LAVENDER
  private currentChatBackgroundDesign: string = ''
  private currentVisualEffectsMode: VisualEffectsMode = VisualEffectsMode.OFF
  private currentIsDarkMode: boolean = false
  private incognitoVisualOverrideCount: number = 0
  private incognitoColorModeListener: ((active: boolean) => void) | null = null
  private callbacks: ThemeColorChangeCallback[] = []
  private isInitialized: boolean = false

  private constructor() {
  }

  static getInstance(): ThemeService {
    if (ThemeService.instance === null) {
      ThemeService.instance = new ThemeService()
    }
    return ThemeService.instance
  }

  // 初始化主题服务
  async initialize(isDarkMode: boolean): Promise<void> {
    if (this.isInitialized) {
      // 如果已初始化，只更新深浅模式
      if (this.currentIsDarkMode !== isDarkMode) {
        this.currentIsDarkMode = isDarkMode
        this.applyThemeToStorage(true)
        this.notifyCallbacks()
      }
      return
    }

    this.currentIsDarkMode = isDarkMode

    // 从偏好设置加载保存的主题（若旧版本曾开启手稿视觉效果，兼容退化至故事主题第一个预设）
    const savedTheme = await getPreferencesService().getString(PREF_KEY_COLOR_THEME, ColorTheme.LAVENDER)
    const savedBackgroundDesign = await getPreferencesService().getChatBackgroundDesign()
    const savedVisualEffectsMode = await getPreferencesService().getString(
      PREF_KEY_VISUAL_EFFECTS_MODE,
      VisualEffectsMode.OFF
    )

    this.currentTheme = await this.restorePalette(savedTheme)
    const normalizedVisualEffects = normalizeVisualEffectsMode(savedVisualEffectsMode)
    if (normalizedVisualEffects === VisualEffectsMode.MANUSCRIPT) {
      this.currentVisualEffectsMode = VisualEffectsMode.OFF
      this.currentChatBackgroundDesign = FIRST_STORY_BACKGROUND_DESIGN
      await getPreferencesService().setString(PREF_KEY_VISUAL_EFFECTS_MODE, VisualEffectsMode.OFF)
      await getPreferencesService().setChatBackgroundDesign(FIRST_STORY_BACKGROUND_DESIGN)
      console.info('ThemeService', `Downgraded legacy visual effects mode to story preset '${FIRST_STORY_BACKGROUND_DESIGN}'`)
    } else {
      this.currentVisualEffectsMode = VisualEffectsMode.OFF
      this.currentChatBackgroundDesign = normalizeChatBackgroundDesign(savedBackgroundDesign)
      if (this.currentChatBackgroundDesign !== savedBackgroundDesign) {
        await getPreferencesService().setChatBackgroundDesign(this.currentChatBackgroundDesign)
      }
    }
    if ((this.currentTheme as string) !== savedTheme) {
      console.info('ThemeService', `Migrating theme '${savedTheme}' to '${this.currentTheme}'`)
      await getPreferencesService().setString(PREF_KEY_COLOR_THEME, this.currentTheme)
    }

    // 应用主题到 AppStorage
    this.applyThemeToStorage()

    this.isInitialized = true
    console.info('ThemeService', `Initialized with theme: ${this.currentTheme}, isDarkMode: ${isDarkMode}`)
  }

  // 获取当前主题
  getColorTheme(): ColorTheme {
    return this.currentTheme
  }

  getChatBackgroundDesign(): string {
    return this.currentChatBackgroundDesign
  }

  getVisualEffectsMode(): VisualEffectsMode {
    return this.currentVisualEffectsMode
  }

  // 获取当前主题信息
  getThemeInfo(): ThemeInfo {
    return getThemeById(this.currentTheme, this.aiTheme.palette)
  }

  // 获取所有主题列表
  getAllThemes(): ThemeInfo[] {
    return ALL_THEMES.map((theme: ThemeInfo): ThemeInfo => theme.id === ColorTheme.AI ?
      getThemeById(theme.id, this.aiTheme.palette) : theme)
  }

  // 获取当前颜色配置
  getCurrentColors(): ThemeColorConfig {
    if (this.incognitoVisualOverrideCount > 0) {
      const incognitoColors = buildThemeColorConfigFromBackground(INCOGNITO_BACKGROUND_DESIGN, true)
      if (incognitoColors !== undefined) {
        return incognitoColors
      }
    }
    if (this.currentVisualEffectsMode === VisualEffectsMode.MANUSCRIPT) {
      return getManuscriptColors(this.currentIsDarkMode)
    }
    if (this.currentChatBackgroundDesign !== '') {
      const bgColors = buildThemeColorConfigFromBackground(this.currentChatBackgroundDesign, this.currentIsDarkMode)
      if (bgColors !== undefined) {
        return bgColors
      }
    }
    return getThemeColors(this.currentTheme, this.currentIsDarkMode, this.aiTheme.palette)
  }

  isIncognitoVisualOverrideActive(): boolean {
    return this.incognitoVisualOverrideCount > 0
  }

  setIncognitoColorModeListener(listener: ((active: boolean) => void) | null): void {
    this.incognitoColorModeListener = listener
  }

  acquireIncognitoVisualOverride(): void {
    this.incognitoVisualOverrideCount += 1
    if (this.incognitoVisualOverrideCount === 1) {
      this.incognitoColorModeListener?.(true)
      this.applyThemeToStorage(true, 260)
      this.notifyCallbacks()
    }
  }

  releaseIncognitoVisualOverride(): void {
    if (this.incognitoVisualOverrideCount <= 0) {
      return
    }
    this.incognitoVisualOverrideCount -= 1
    if (this.incognitoVisualOverrideCount === 0) {
      this.incognitoColorModeListener?.(false)
      this.applyThemeToStorage(true, 260)
      this.notifyCallbacks()
    }
  }

  async setVisualEffectsMode(mode: VisualEffectsMode): Promise<void> {
    const normalizedMode = normalizeVisualEffectsMode(mode as string)
    if (this.currentVisualEffectsMode === normalizedMode) {
      return
    }
    this.currentVisualEffectsMode = normalizedMode
    await getPreferencesService().setString(PREF_KEY_VISUAL_EFFECTS_MODE, normalizedMode)
    this.applyThemeToStorage(true, 550)
    this.notifyCallbacks()
  }

  // 设置主题
  setColorTheme(theme: ColorTheme, approvedPalette?: ThemePalette): Promise<void> {
    const selection = this.pendingSelection.then(() => this.selectTheme(theme, approvedPalette))
    this.pendingSelection = selection.catch((): void => {})
    return selection
  }

  // 设置图片主题预设（传入空字符串恢复色彩主题）
  setChatBackgroundDesign(designKey: string): Promise<void> {
    const selection = this.pendingSelection.then(() => this.selectChatBackgroundDesign(designKey))
    this.pendingSelection = selection.catch((): void => {})
    return selection
  }

  private async selectChatBackgroundDesign(designKey: string): Promise<void> {
    const normalized = normalizeChatBackgroundDesign(designKey)
    if (this.currentChatBackgroundDesign === normalized) {
      return
    }
    await getPreferencesService().setChatBackgroundDesign(normalized)
    this.currentChatBackgroundDesign = normalized
    this.applyThemeToStorage(true)
    await this.refreshDesktopForms()
    this.notifyCallbacks()
    console.info('ThemeService', `Chat background design changed to: '${normalized}'`)
  }

  private async selectTheme(theme: ColorTheme, approvedPalette?: ThemePalette): Promise<void> {
    if (approvedPalette) {
      const palette = readAiThemePalette(JSON.stringify(approvedPalette))
      if (!palette || theme !== ColorTheme.AI) throw new Error('Invalid AI theme')
      await getPreferencesService().saveAiThemeSelection(theme, JSON.stringify(palette))
      this.aiTheme.palette = palette
    } else {
      if (theme === ColorTheme.AI && !this.aiTheme.palette) throw new Error('An approved AI theme is required')
      if (this.currentTheme === theme && this.currentChatBackgroundDesign === '') return
      await getPreferencesService().setString(PREF_KEY_COLOR_THEME, theme, true)
    }
    if (this.currentChatBackgroundDesign !== '') {
      await getPreferencesService().setChatBackgroundDesign('')
      this.currentChatBackgroundDesign = ''
    }
    this.currentTheme = theme

    // 应用主题到 AppStorage
    this.applyThemeToStorage(true)
    await this.refreshDesktopForms()

    // 通知回调
    this.notifyCallbacks()

    console.info('ThemeService', `Theme changed to: ${theme}`)
  }

  // 重新从偏好设置加载主题（导入后刷新用）
  async reloadTheme(): Promise<void> {
    const savedTheme = await getPreferencesService().getString(PREF_KEY_COLOR_THEME, ColorTheme.LAVENDER)
    const savedBackgroundDesign = await getPreferencesService().getChatBackgroundDesign()
    const savedVisualEffectsMode = await getPreferencesService().getString(
      PREF_KEY_VISUAL_EFFECTS_MODE,
      VisualEffectsMode.OFF
    )

    this.currentTheme = await this.restorePalette(savedTheme)
    const normalizedVisualEffects = normalizeVisualEffectsMode(savedVisualEffectsMode)
    if (normalizedVisualEffects === VisualEffectsMode.MANUSCRIPT) {
      this.currentVisualEffectsMode = VisualEffectsMode.OFF
      this.currentChatBackgroundDesign = FIRST_STORY_BACKGROUND_DESIGN
      await getPreferencesService().setString(PREF_KEY_VISUAL_EFFECTS_MODE, VisualEffectsMode.OFF)
      await getPreferencesService().setChatBackgroundDesign(FIRST_STORY_BACKGROUND_DESIGN)
      console.info('ThemeService', `Reload downgraded legacy visual effects mode to story preset '${FIRST_STORY_BACKGROUND_DESIGN}'`)
    } else {
      this.currentVisualEffectsMode = VisualEffectsMode.OFF
      this.currentChatBackgroundDesign = normalizeChatBackgroundDesign(savedBackgroundDesign)
      if (this.currentChatBackgroundDesign !== savedBackgroundDesign) {
        await getPreferencesService().setChatBackgroundDesign(this.currentChatBackgroundDesign)
      }
    }
    if ((this.currentTheme as string) !== savedTheme) {
      console.info('ThemeService', `Reload migrated theme '${savedTheme}' to '${this.currentTheme}'`)
      await getPreferencesService().setString(PREF_KEY_COLOR_THEME, this.currentTheme)
    }

    // 强制刷新 AppStorage 和通知回调
    this.applyThemeToStorage(true)
    await this.refreshDesktopForms()
    this.notifyCallbacks()

    console.info('ThemeService', `Theme reloaded: ${this.currentTheme}, bg=${this.currentChatBackgroundDesign}`)
  }

  // 更新深浅模式（由系统或用户设置触发）
  updateDarkMode(isDarkMode: boolean): void {
    if (this.currentIsDarkMode === isDarkMode) {
      return
    }

    this.currentIsDarkMode = isDarkMode

    // 重新应用主题到 AppStorage
    this.applyThemeToStorage(true)
    void this.refreshDesktopForms()

    // 通知回调
    this.notifyCallbacks()

    console.info('ThemeService', `Dark mode updated: ${isDarkMode}`)
  }

  // 注册主题变化回调
  registerCallback(callback: ThemeColorChangeCallback): void {
    this.callbacks.push(callback)
  }

  // 取消注册回调
  unregisterCallback(callback: ThemeColorChangeCallback): void {
    const index = this.callbacks.indexOf(callback)
    if (index >= 0) {
      this.callbacks.splice(index, 1)
    }
  }

  // 应用主题颜色到 AppStorage
  private applyThemeToStorage(animated: boolean = false, duration: number = 450): void {
    const colors = this.getCurrentColors()
    const isIncognito = this.incognitoVisualOverrideCount > 0
    const effectiveVisualMode = isIncognito ? VisualEffectsMode.OFF : this.currentVisualEffectsMode
    const effectiveBackground = isIncognito ? INCOGNITO_BACKGROUND_DESIGN : this.currentChatBackgroundDesign
    const effectiveDarkMode = isIncognito ? true : this.currentIsDarkMode
    if (animated) {
      animateTo({ duration: duration, curve: Curve.EaseInOut }, () => {
        setAppUiStateValue(AppStorageKeys.IS_DARK_MODE, effectiveDarkMode)
        setAppUiStateValue(AppStorageKeys.VISUAL_EFFECTS_MODE, effectiveVisualMode)
        setAppUiStateValue(AppStorageKeys.CHAT_BACKGROUND_DESIGN, effectiveBackground)
        applyThemeToAppUiState(this.currentTheme, colors)
      })
      return
    }
    setAppUiStateValue(AppStorageKeys.IS_DARK_MODE, effectiveDarkMode)
    setAppUiStateValue(AppStorageKeys.VISUAL_EFFECTS_MODE, effectiveVisualMode)
    setAppUiStateValue(AppStorageKeys.CHAT_BACKGROUND_DESIGN, effectiveBackground)
    applyThemeToAppUiState(this.currentTheme, colors)
  }

  private async refreshDesktopForms(): Promise<void> {
    await refreshAllThemeAwareForms(this.currentTheme)
  }

  // 通知所有回调
  private notifyCallbacks(): void {
    const colors = this.getCurrentColors()
    for (let i = 0; i < this.callbacks.length; i++) {
      this.callbacks[i].onColorThemeChanged(this.currentTheme, colors)
    }
  }
}

// 导出单例获取方法
export function getThemeService(): ThemeService {
  return ThemeService.getInstance()
}
