import { AiThemeCard } from '../components/settings/AiThemeCard'
import { ThemePaletteSwatches } from '../components/settings/ThemePaletteSwatches'
import { AppearanceChatPreview } from '../components/settings/AppearanceChatPreview'
import { SettingsSectionHeading } from '../components/settings/SettingsSectionHeading'
import { ImmersiveSegmentButton } from '../components/settings/ImmersiveSegmentButton'
import { getSettingsTypography, SETTINGS_HEADING_CONTENT_GAP, SETTINGS_SUBTITLE_LINE_HEIGHT } from '../components/settings/SettingsTypography'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../components/ImmersiveListSurface'
import { DrawnFloatingTabBar } from '../components/DrawnFloatingTabBar'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { getDrawnNavigationBorder, shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import { ImmersiveButtonSurface } from '../components/ImmersiveButtonSurface'
import { getBlurBottomShadow } from '../utils/BlurShadowUtils'
import { isWrappedMaterialApiAvailable, shouldUseWrappedMaterial, SelectMaterialModifier } from '../utils/WrappedMaterialSupport'
import {
  HdsNavigation,
  HdsNavigationTitleBarOptions,
  HdsNavigationTitleMode,
  HdsTabs,
  HdsTabsController,
  HdsTabsFloatingStyle
} from '@kit.UIDesignKit'
import { getHdsSystemMaterialEffect, HdsTabsBlurModifier, DrawnTabsContentModifier } from '../utils/HdsMaterialSupport'
import { createAppImmersiveMaterial, getCardMaterialPreset, getArkUiHardwareLevel, supportsArkUiMaterialStyles,
  supportsHdsImmersiveMaterial, supportsHdsNavigationMaterial } from '../utils/AppMaterial'
import { curves, FrameCallback, SegmentButtonV2Items } from '@kit.ArkUI'
import { picker } from '@kit.CoreFileKit'
import {
  ALL_THEMES,
  ColorTheme,
  ThemeColorConfig,
  ThemeInfo,
  VisualEffectsMode
} from '../models/ThemeColors'
import { DEFAULT_MARKDOWN_RENDERER, MarkdownRenderer, ThemeMode } from '../services/PreferencesService'
import { CARD_MATERIAL_PRESETS, NAVIGATION_MATERIAL_LEVELS } from '../config/MaterialEffectPreset'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { SettingsCompactTitleBarContent } from '../components/settings/SettingsCompactPageHeader'
import { getSettingsPageContentMaxWidth, getSettingsPageCompactTabsTotalInset } from '../utils/SettingsPageLayoutHelper'
import { SettingsPagePresentationMode } from '../config/SettingsDetailPresentation'
import { LayoutSizeClass } from '../config/LayoutProfile'
import {
  bumpConversationIconPlayEpoch,
  bumpKnowledgeIconPlayEpoch,
  bumpNavIconPlayEpoch,
  bumpSettingsIconPlayEpoch,
  getAppUiState,
  setAppUiStateValue
} from '../state/AppUiState'
import { NavIconKey } from '../config/NavIconConfig'
import { NavIcon } from '../components/NavIcon'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { DefaultModelService } from '../services/DefaultModelService'
import { BatchIconUpdateProgress, getAITaskService } from '../services/AITaskService'
import { getDatabaseService } from '../services/DatabaseService'
import {
  buildHdsTopNavigationTitleBarOptionsForPage,
  getHdsTopNavigationMaskExtraHeight,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'
import { IndexBottomTabItem } from '../components/index/IndexBottomTabItem'
import { showToast } from '../utils/ToastUtil'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import {
  CHAT_SERIF_FONT_CINZEL,
  CHAT_SERIF_FONT_CMU,
  CHAT_SERIF_FONT_COMMON,
  CHAT_SERIF_FONT_CUSTOM,
  CHAT_SERIF_FONT_DOMINE,
  CHAT_SERIF_FONT_LIBERTINUS,
  ChatSerifFontAvailability,
  detectAndRegisterChatSerifFonts,
  getImportedChatSerifFontName,
  importChatSerifFont,
  resolveChatSerifFontFamily
} from '../utils/ChatSerifFontUtils'
import {
  ensureManuscriptFonts,
  MANUSCRIPT_BODY_FONT,
  MANUSCRIPT_HEADING_FONT
} from '../utils/ManuscriptVisualUtils'

let themeModeSettingsPathStack: NavPathStack | null = null

const TAB_INDEX_THEME = 0
const TAB_INDEX_COMPONENTS = 1
const TAB_INDEX_FONT = 2
const TAB_INDEX_MATERIAL = 3

export const THEME_SETTINGS_TAB_FONT: number = TAB_INDEX_FONT

export class ThemeModeSettingsRouteParams {
  initialTabIndex: number = TAB_INDEX_THEME
  focusMarkdownRenderer: boolean = false

  constructor(initialTabIndex: number = TAB_INDEX_THEME, focusMarkdownRenderer: boolean = false) {
    this.initialTabIndex = initialTabIndex
    this.focusMarkdownRenderer = focusMarkdownRenderer
  }
}

const PREVIEW_TAB_INDEX_ASSISTANTS = 0
const PREVIEW_TAB_INDEX_CHAT = 1
const PREVIEW_TAB_INDEX_KNOWLEDGE = 2
const PREVIEW_TAB_INDEX_SETTINGS = 3
const APPEARANCE_BLOCK_GAP = 16
const APPEARANCE_FLOATING_TAB_BAR_HEIGHT = 52
const APPEARANCE_FLOATING_TAB_BAR_WIDTH = 316
const APPEARANCE_FLOATING_TAB_BAR_SIDE_MARGIN = 16
const APPEARANCE_FLOATING_TAB_BAR_BOTTOM_MARGIN = 12
const APPEARANCE_FLOATING_TAB_BAR_SAFE_BOTTOM_MARGIN = 24
const PREVIEW_FLOATING_TAB_BAR_HEIGHT = 52
const PREVIEW_FLOATING_TAB_CONTAINER_HEIGHT = 76
const PREVIEW_FLOATING_TAB_BOTTOM_MARGIN = 8
const PREVIEW_FLOATING_TAB_MAX_CONTAINER_WIDTH = 320
const PREVIEW_FLOATING_TAB_HORIZONTAL_PADDING = 16
const PREVIEW_FLOATING_TAB_ITEM_GAP = 8
const PREVIEW_FLOATING_ADD_BUTTON_SIZE = 52
const PREVIEW_FLOATING_TAB_BAR_WIDTH_ADJUSTMENT = 4

class AppearanceTabIdleFrame extends FrameCallback {
  private readonly ready: () => void

  constructor(ready: () => void) {
    super()
    this.ready = ready
  }

  onIdle(_timeLeftInNano: number): void {
    this.ready()
  }
}

function buildNavigationMaterialItems(): SegmentButtonV2Items {
  const supportsImmersive = supportsHdsImmersiveMaterial()
  return new SegmentButtonV2Items([
    { text: $r('app.string.material_level_adaptive') },
    { text: $r('app.string.material_level_exquisite'), enabled: supportsImmersive },
    { text: $r('app.string.material_level_gentle'), enabled: supportsImmersive },
    { text: $r('app.string.material_level_smooth') }
  ])
}

@ComponentV2
export struct ThemeAppearanceSettingsView {
  private get topAvoidHeight(): number {
    return getAppUiState().topAvoidHeight
  }
  private get bottomAvoidHeight(): number {
    return getAppUiState().bottomAvoidHeight
  }
  private get layoutSizeClass(): string {
    return getAppUiState().layoutSizeClass
  }
  private get windowWidthVp(): number {
    return getAppUiState().windowWidthVp
  }
  private get windowHeightVp(): number {
    return getAppUiState().windowHeightVp
  }
  private get settingsDetailPresentationMode(): string {
    return getAppUiState().settingsDetailPresentationMode
  }
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }
  private get themeBackground(): string {
    return getAppUiState().themeBackground
  }
  private get themeSurface(): string {
    return getAppUiState().themeSurface
  }
  private get themeTextPrimary(): string {
    return getAppUiState().themeTextPrimary
  }
  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }
  private get themeCardTypeface(): string {
    return resolveChatSerifFontFamily(this.chatSerifFontFamily)
  }
  private get themeCardTitleTypeface(): string {
    return resolveChatSerifFontFamily(CHAT_SERIF_FONT_CINZEL)
  }

  @Param compactTitle: string | Resource = $r('app.string.settings_appearance')
  @Param initialTabIndex: number = TAB_INDEX_THEME
  @Param focusMarkdownRenderer: boolean = false
  @Event onCompactBack: () => void = () => {}

  @Local currentThemeMode: ThemeMode = ThemeMode.SYSTEM
  @Local visualEffectsMode: VisualEffectsMode = VisualEffectsMode.OFF
  @Local chatFontSize: number = 15
  @Local chatSerifFontEnabled: boolean = false
  @Local chatSerifFontFamily: string = CHAT_SERIF_FONT_COMMON
  @Local markdownRenderer: MarkdownRenderer = DEFAULT_MARKDOWN_RENDERER
  @Local customSerifAvailable: boolean = false
  @Local customSerifName: string = ''
  @Local serifFontSelectRevision: number = 0
  @Local materialType: number = 100
  private navigationMaterialItems: SegmentButtonV2Items = buildNavigationMaterialItems()
  private cardMaterialItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.card_material_strong'), enabled: supportsArkUiMaterialStyles() },
    { text: $r('app.string.card_material_balanced') },
    { text: $r('app.string.card_material_weak') }
  ])
  @Local pendingForceBlur: boolean | undefined = undefined
  @Local checkingPersonalizedPrompt: boolean = false
  @Local animatedIconsToggleOn: boolean = true
  @Local hideNavBarLabelsToggleOn: boolean = false
  @Local tabletSidebarIconsExpanded: boolean = false
  @Local personalizedIconsToggleOn: boolean = true
  @Local batchUpdatingIcons: boolean = false
  @Local batchIconUpdateCompleted: number = 0
  @Local batchIconUpdateTotal: number = 0

  private get materialLevel(): number {
    return getAppUiState().materialLevel
  }
  private get forceWrappedMaterialBlur(): boolean {
    return this.pendingForceBlur ?? getAppUiState().forceWrappedMaterialBlur
  }
  @Computed
  private get animatedIconsEnabled(): boolean {
    return getAppUiState().animatedIconsEnabled
  }
  @Computed
  private get hideNavBarLabels(): boolean {
    return getAppUiState().hideNavBarLabels
  }
  @Computed
  private get personalizedConversationIconsEnabled(): boolean {
    return getAppUiState().personalizedConversationIconsEnabled
  }
  @Computed
  private get tabletSidebarShowConversationIcons(): boolean {
    return getAppUiState().tabletSidebarShowConversationIcons
  }

  @Monitor('animatedIconsEnabled')
  private onAnimatedIconsStateChanged(): void {
    const target = this.animatedIconsEnabled
    if (this.animatedIconsToggleOn !== target) {
      this.getUIContext().animateTo({ duration: 280, curve: curves.springMotion(0.38, 0.86) }, () => {
        this.animatedIconsToggleOn = target
      })
    }
  }

  @Monitor('hideNavBarLabels')
  private onHideNavBarLabelsStateChanged(): void {
    const target = this.hideNavBarLabels
    if (this.hideNavBarLabelsToggleOn !== target) {
      this.getUIContext().animateTo({ duration: 280, curve: curves.springMotion(0.38, 0.86) }, () => {
        this.hideNavBarLabelsToggleOn = target
      })
    }
  }

  @Monitor('tabletSidebarShowConversationIcons')
  private onTabletSidebarIconsStateChanged(): void {
    const target = this.tabletSidebarShowConversationIcons
    if (this.tabletSidebarIconsExpanded === target) {
      return
    }
    this.getUIContext().animateTo({ duration: 300, curve: curves.springMotion(0.38, 0.86) }, () => {
      this.tabletSidebarIconsExpanded = target
    })
  }

  @Monitor('personalizedConversationIconsEnabled')
  private onPersonalizedIconsStateChanged(): void {
    const target = this.personalizedConversationIconsEnabled
    if (this.personalizedIconsToggleOn !== target) {
      this.getUIContext().animateTo({ duration: 280, curve: curves.springMotion(0.38, 0.86) }, () => {
        this.personalizedIconsToggleOn = target
      })
    }
  }

  @Local currentTabIndex: number = TAB_INDEX_THEME
  @Local previewTabIndex: number = PREVIEW_TAB_INDEX_CHAT
  @Local livePreviewExpanded: boolean = false
  @Local private preparedPreviewTabs: number[] = []
  @Local private previewWidthVp: number = 0
  private readonly appearanceTabsController: HdsTabsController = new HdsTabsController()
  private tabWarmupVersion: number = 0

  private settingsManager = ServiceRegistry.settings()
  private themeScroller: Scroller = new Scroller()
  private fontScroller: Scroller = new Scroller()

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  aboutToAppear(): void {
    ensureManuscriptFonts()
    const fontAvailability: ChatSerifFontAvailability = detectAndRegisterChatSerifFonts(this.getUIContext())
    this.customSerifAvailable = fontAvailability.customAvailable
    this.customSerifName = getImportedChatSerifFontName()
    this.currentThemeMode = this.settingsManager.getThemeMode()
    this.visualEffectsMode = this.settingsManager.getVisualEffectsMode()
    this.animatedIconsToggleOn = this.settingsManager.getAnimatedIconsEnabled()
    this.hideNavBarLabelsToggleOn = this.settingsManager.getHideNavBarLabels()
    this.tabletSidebarIconsExpanded = this.settingsManager.getTabletSidebarShowConversationIcons()
    this.personalizedIconsToggleOn = this.settingsManager.getPersonalizedConversationIconsEnabled()
    this.chatFontSize = this.settingsManager.getChatFontSize()
    this.chatSerifFontEnabled = this.settingsManager.getChatSerifFontEnabled()
    this.markdownRenderer = this.settingsManager.getMarkdownRenderer()
    const savedSerifFont = this.settingsManager.getChatSerifFontFamily()
    if (savedSerifFont === CHAT_SERIF_FONT_CINZEL || savedSerifFont === CHAT_SERIF_FONT_DOMINE ||
      savedSerifFont === CHAT_SERIF_FONT_LIBERTINUS || savedSerifFont === CHAT_SERIF_FONT_CMU) {
      this.chatSerifFontFamily = savedSerifFont
    } else {
      this.chatSerifFontFamily = savedSerifFont === CHAT_SERIF_FONT_CUSTOM && this.customSerifAvailable ?
        CHAT_SERIF_FONT_CUSTOM : CHAT_SERIF_FONT_COMMON
    }
    this.materialType = this.settingsManager.getMaterialType()
    if (this.initialTabIndex === TAB_INDEX_COMPONENTS ||
      this.initialTabIndex === TAB_INDEX_FONT ||
      this.initialTabIndex === TAB_INDEX_MATERIAL) {
      this.currentTabIndex = this.initialTabIndex
      this.preparePreviewTab(this.currentTabIndex)
    }
    if (this.focusMarkdownRenderer) {
      this.currentTabIndex = TAB_INDEX_FONT
      this.preparePreviewTab(TAB_INDEX_FONT)
      setTimeout((): void => {
        try {
          this.fontScroller.scrollTo({ xOffset: 0, yOffset: 160, animation: true })
        } catch (_err) {
        }
      }, 150)
    }
  }

  private getContentMaxWidth(): number {
    return getSettingsPageContentMaxWidth(this.layoutSizeClass, this.windowWidthVp, this.settingsDetailPresentationMode,
      this.windowHeightVp)
  }

  private isDetailPaneMode(): boolean {
    return this.settingsDetailPresentationMode === SettingsPagePresentationMode.DETAIL_PANE
  }

  private shouldUsePreviewNavigationRail(): boolean {
    return this.layoutSizeClass === LayoutSizeClass.EXPANDED && this.windowWidthVp > this.windowHeightVp &&
      this.previewWidthVp >= 480
  }

  private getLivePreviewHeight(): number {
    return this.windowHeightVp > 0 ? Math.min(580, Math.max(440, Math.round(this.windowHeightVp * 0.72))) : 520
  }

  private toggleLivePreview(): void {
    this.getUIContext().animateTo({ duration: 300, curve: Curve.EaseInOut }, () => {
      this.livePreviewExpanded = !this.livePreviewExpanded
      this.preparedPreviewTabs = this.livePreviewExpanded ? [this.currentTabIndex] : []
    })
    this.warmAppearanceTabs()
  }

  private preparePreviewTab(index: number): void {
    if (this.livePreviewExpanded && !this.preparedPreviewTabs.includes(index)) {
      this.preparedPreviewTabs = [...this.preparedPreviewTabs, index]
    }
  }

  private async warmAppearanceTabs(): Promise<void> {
    const version = ++this.tabWarmupVersion
    for (const tab of [TAB_INDEX_THEME, TAB_INDEX_COMPONENTS, TAB_INDEX_FONT, TAB_INDEX_MATERIAL]) {
      if (version !== this.tabWarmupVersion) return
      if (tab === this.currentTabIndex) continue
      await new Promise<void>((resolve: () => void): void => {
        this.getUIContext().postFrameCallback(new AppearanceTabIdleFrame(resolve))
      })
      if (version !== this.tabWarmupVersion) return
      this.preparePreviewTab(tab)
      try {
        await this.appearanceTabsController.preloadItems([tab])
      } catch (error) {
        console.warn('ThemeAppearanceSettingsView', 'Could not preload appearance tab: ' + String(error))
      }
    }
  }

  private getScrollBottomPadding(): number {
    return 96 + getSettingsPageCompactTabsTotalInset(this.px2vp(this.bottomAvoidHeight),
      this.settingsDetailPresentationMode)
  }

  private getCompactTitleBarMaskExtraHeight(): number {
    return getHdsTopNavigationMaskExtraHeight(this.windowWidthVp, this.windowHeightVp)
  }

  private getCompactContentTopPadding(): number {
    return this.px2vp(this.topAvoidHeight) + 56 + this.getCompactTitleBarMaskExtraHeight()
  }

  private getCompactTitleBarOptions(): HdsNavigationTitleBarOptions {
    return buildHdsTopNavigationTitleBarOptionsForPage(this.materialType, this.materialLevel, this.windowWidthVp, this.windowHeightVp, (): void => this.CompactTitleStackBuilder(), [], this)
  }

  private getResolvedDarkMode(mode: ThemeMode = this.currentThemeMode): boolean {
    if (mode === ThemeMode.DARK) {
      return true
    }
    if (mode === ThemeMode.LIGHT) {
      return false
    }
    return this.isDarkMode
  }

  private getPreviewColors(theme: ThemeInfo): ThemeColorConfig {
    return this.getResolvedDarkMode() ? theme.dark : theme.light
  }

  private getThemeName(themeId: ColorTheme): Resource {
    if (themeId === ColorTheme.ATELIER) {
      return $r('app.string.theme_color_atelier')
    }
    if (themeId === ColorTheme.LAVENDER) {
      return $r('app.string.theme_color_lavender')
    }
    if (themeId === ColorTheme.CLAUDE) {
      return $r('app.string.theme_color_claude')
    }
    if (themeId === ColorTheme.PORCELAIN) {
      return $r('app.string.theme_color_porcelain')
    }
    if (themeId === ColorTheme.HERBARIUM) {
      return $r('app.string.theme_color_herbarium')
    }
    if (themeId === ColorTheme.SALON) {
      return $r('app.string.theme_color_salon')
    }
    if (themeId === ColorTheme.GALLERY) {
      return $r('app.string.theme_color_gallery')
    }
    if (themeId === ColorTheme.NOCTURNE) {
      return $r('app.string.theme_color_nocturne')
    }
    if (themeId === ColorTheme.HARMONY) {
      return $r('app.string.theme_color_harmony')
    }
    return $r('app.string.theme_color_lavender')
  }

  private getThemeDescription(themeId: ColorTheme): Resource {
    if (themeId === ColorTheme.ATELIER) {
      return $r('app.string.theme_color_atelier_desc')
    }
    if (themeId === ColorTheme.LAVENDER) {
      return $r('app.string.theme_color_lavender_desc')
    }
    if (themeId === ColorTheme.CLAUDE) {
      return $r('app.string.theme_color_claude_desc')
    }
    if (themeId === ColorTheme.PORCELAIN) {
      return $r('app.string.theme_color_porcelain_desc')
    }
    if (themeId === ColorTheme.HERBARIUM) {
      return $r('app.string.theme_color_herbarium_desc')
    }
    if (themeId === ColorTheme.SALON) {
      return $r('app.string.theme_color_salon_desc')
    }
    if (themeId === ColorTheme.GALLERY) {
      return $r('app.string.theme_color_gallery_desc')
    }
    if (themeId === ColorTheme.NOCTURNE) {
      return $r('app.string.theme_color_nocturne_desc')
    }
    if (themeId === ColorTheme.HARMONY) {
      return $r('app.string.theme_color_harmony_desc')
    }
    return $r('app.string.theme_color_lavender_desc')
  }

  private getFontSizeText(size: number): Resource {
    if (size <= 13) {
      return $r('app.string.font_size_small')
    }
    if (size <= 15) {
      return $r('app.string.font_size_default')
    }
    if (size <= 17) {
      return $r('app.string.font_size_large')
    }
    return $r('app.string.font_size_extra_large')
  }

  private async handleThemeModeSelected(mode: ThemeMode): Promise<void> {
    const previousMode = this.currentThemeMode
    this.currentThemeMode = mode
    try {
      await this.settingsManager.setThemeMode(mode)
    } catch (error) {
      console.error('ThemeAppearanceSettingsView', `Failed to set theme mode: ${JSON.stringify(error)}`)
      this.currentThemeMode = previousMode
    }
  }

  private async handleColorThemeSelected(theme: ColorTheme): Promise<void> {
    if (this.visualEffectsMode === VisualEffectsMode.MANUSCRIPT) {
      return
    }
    try {
      await this.settingsManager.setColorTheme(theme)
      if (theme === ColorTheme.ATELIER && !this.chatSerifFontEnabled) {
        await this.handleChatSerifFontChanged(true)
      }
    } catch (error) {
      console.error('ThemeAppearanceSettingsView', `Failed to set color theme: ${JSON.stringify(error)}`)
      showToast(this.getUIContext(), pickLocalizedText('无法切换主题，请重试。', 'Could not switch themes. Try again.'))
    }
  }

  private handleFontSizeChanged(size: number): void {
    this.chatFontSize = size
    this.settingsManager.setChatFontSize(size).catch((error: Error): void => {
      console.error('ThemeAppearanceSettingsView', `Failed to update chat font size: ${JSON.stringify(error)}`)
    })
  }

  private async handleChatSerifFontChanged(enabled: boolean): Promise<void> {
    if (this.visualEffectsMode === VisualEffectsMode.MANUSCRIPT) {
      return
    }
    const previous = this.chatSerifFontEnabled
    animateTo({ duration: 280, curve: curves.springMotion(0.35, 0.8) }, () => {
      this.chatSerifFontEnabled = enabled
    })
    try {
      if (enabled) {
        const availability = detectAndRegisterChatSerifFonts(this.getUIContext())
        this.customSerifAvailable = availability.customAvailable
      }
      await this.settingsManager.setChatSerifFontEnabled(enabled)
    } catch (error) {
      console.error('ThemeAppearanceSettingsView',
        `Failed to update chat serif font setting: ${JSON.stringify(error)}`)
      animateTo({ duration: 280, curve: curves.springMotion(0.35, 0.8) }, () => {
        this.chatSerifFontEnabled = previous
      })
    }
  }

  private async handleVisualEffectsModeChanged(enabled: boolean): Promise<void> {
    const previousMode = this.visualEffectsMode
    const nextMode = enabled ? VisualEffectsMode.MANUSCRIPT : VisualEffectsMode.OFF
    animateTo({ duration: 400, curve: Curve.EaseInOut }, () => {
      this.visualEffectsMode = nextMode
    })
    try {
      await this.settingsManager.setVisualEffectsMode(nextMode)
    } catch (error) {
      console.error('ThemeAppearanceSettingsView',
        `Failed to update visual effects mode: ${JSON.stringify(error)}`)
      animateTo({ duration: 400, curve: Curve.EaseInOut }, () => {
        this.visualEffectsMode = previousMode
      })
    }
  }

  private getSerifFontOptions(): SelectOption[] {
    const options: SelectOption[] = [
      { value: $r('app.string.chat_serif_font_common') },
      { value: $r('app.string.chat_serif_font_cinzel') },
      { value: $r('app.string.chat_serif_font_domine') },
      { value: $r('app.string.chat_serif_font_libertinus') },
      { value: $r('app.string.chat_serif_font_cmu') }
    ]
    if (this.customSerifAvailable) {
      options.push({ value: this.customSerifName !== '' ? this.customSerifName :
        pickLocalizedText('已导入字体', 'Imported font') })
    }
    options.push({ value: $r('app.string.chat_serif_font_import') })
    return options
  }

  private getSerifFontSelectedIndex(): number {
    if (this.chatSerifFontFamily === CHAT_SERIF_FONT_CINZEL) {
      return 1
    }
    if (this.chatSerifFontFamily === CHAT_SERIF_FONT_DOMINE) {
      return 2
    }
    if (this.chatSerifFontFamily === CHAT_SERIF_FONT_LIBERTINUS) {
      return 3
    }
    if (this.chatSerifFontFamily === CHAT_SERIF_FONT_CMU) {
      return 4
    }
    return this.chatSerifFontFamily === CHAT_SERIF_FONT_CUSTOM && this.customSerifAvailable ? 5 : 0
  }

  private async handleChatSerifFontFamilyChanged(index: number): Promise<void> {
    const importOptionIndex = this.customSerifAvailable ? 6 : 5
    if (index === importOptionIndex) {
      await this.importCustomSerifFont()
      return
    }
    let nextFontFamily = CHAT_SERIF_FONT_COMMON
    if (index === 1) {
      nextFontFamily = CHAT_SERIF_FONT_CINZEL
    } else if (index === 2) {
      nextFontFamily = CHAT_SERIF_FONT_DOMINE
    } else if (index === 3) {
      nextFontFamily = CHAT_SERIF_FONT_LIBERTINUS
    } else if (index === 4) {
      nextFontFamily = CHAT_SERIF_FONT_CMU
    } else if (index === 5 && this.customSerifAvailable) {
      nextFontFamily = CHAT_SERIF_FONT_CUSTOM
    }
    const previous = this.chatSerifFontFamily
    this.chatSerifFontFamily = nextFontFamily
    try {
      await this.settingsManager.setChatSerifFontFamily(nextFontFamily)
    } catch (error) {
      console.error('ThemeAppearanceSettingsView',
        `Failed to update chat serif font family: ${JSON.stringify(error)}`)
      this.chatSerifFontFamily = previous
    }
  }

  private async importCustomSerifFont(): Promise<void> {
    const previous = this.chatSerifFontFamily
    try {
      const context = this.getUIContext().getHostContext()
      if (context === undefined || context === null) {
        throw new Error('UI context unavailable')
      }
      const options = new picker.DocumentSelectOptions()
      options.maxSelectNumber = 1
      options.fileSuffixFilters = ['.ttf', '.otf']
      const documentPicker = new picker.DocumentViewPicker(context)
      const uris = await documentPicker.select(options)
      if (uris.length === 0) {
        return
      }
      importChatSerifFont(this.getUIContext(), uris[0])
      this.customSerifAvailable = true
      this.customSerifName = getImportedChatSerifFontName()
      this.chatSerifFontFamily = CHAT_SERIF_FONT_CUSTOM
      await this.settingsManager.setChatSerifFontFamily(CHAT_SERIF_FONT_CUSTOM)
      showToast(this.getUIContext(), pickLocalizedText('字体导入成功', 'Font imported successfully'))
    } catch (error) {
      console.error('ThemeAppearanceSettingsView', `Failed to import serif font: ${JSON.stringify(error)}`)
      this.chatSerifFontFamily = previous
      showToast(this.getUIContext(), pickLocalizedText(
        '字体导入失败，请选择有效的 TTF 或 OTF 文件',
        'Could not import the font. Select a valid TTF or OTF file.'
      ))
    } finally {
      // “从本机导入”是操作项；取消选择器后也要恢复当前字体对应的选中项。
      this.serifFontSelectRevision += 1
    }
  }

  private getMarkdownRendererOptions(): SelectOption[] {
    return [
      { value: $r('app.string.markdown_renderer_cangjie') },
      { value: $r('app.string.markdown_renderer_lv') }
    ]
  }

  private getMarkdownRendererSelectedIndex(): number {
    return this.markdownRenderer === MarkdownRenderer.LV_MARKDOWN_IN ? 1 : 0
  }

  private async handleMarkdownRendererChanged(index: number): Promise<void> {
    const nextRenderer = index === 1 ? MarkdownRenderer.LV_MARKDOWN_IN : MarkdownRenderer.CANGJIE
    const previous = this.markdownRenderer
    this.markdownRenderer = nextRenderer
    try {
      await this.settingsManager.setMarkdownRenderer(nextRenderer)
    } catch (error) {
      console.error('ThemeAppearanceSettingsView',
        `Failed to update Markdown renderer: ${JSON.stringify(error)}`)
      this.markdownRenderer = previous
    }
  }

  private shouldShowTabletSidebarIconToggle(): boolean {
    return this.layoutSizeClass === LayoutSizeClass.EXPANDED || this.windowWidthVp >= 840
  }

  private async handleAnimatedIconsChanged(enabled: boolean): Promise<void> {
    if (enabled === this.animatedIconsEnabled && enabled === this.animatedIconsToggleOn) {
      return
    }
    this.getUIContext().animateTo({ duration: 280, curve: curves.springMotion(0.38, 0.86) }, () => {
      this.animatedIconsToggleOn = enabled
    })
    try {
      await this.settingsManager.setAnimatedIconsEnabled(enabled)
      if (enabled) {
        bumpConversationIconPlayEpoch(true)
        bumpKnowledgeIconPlayEpoch(true)
        bumpSettingsIconPlayEpoch(true)
        bumpNavIconPlayEpoch(true)
      }
    } catch (_error) {
      this.getUIContext().animateTo({ duration: 260, curve: Curve.EaseOut }, () => {
        this.animatedIconsToggleOn = this.animatedIconsEnabled
      })
      showToast(this.getUIContext(), pickLocalizedText('设置保存失败，请重试', 'Could not save setting. Try again.'))
    }
  }

  private async handleHideNavBarLabelsChanged(enabled: boolean): Promise<void> {
    if (enabled === this.hideNavBarLabels && enabled === this.hideNavBarLabelsToggleOn) {
      return
    }
    this.getUIContext().animateTo({ duration: 280, curve: curves.springMotion(0.38, 0.86) }, () => {
      this.hideNavBarLabelsToggleOn = enabled
    })
    try {
      await this.settingsManager.setHideNavBarLabels(enabled)
    } catch (_error) {
      this.getUIContext().animateTo({ duration: 260, curve: Curve.EaseOut }, () => {
        this.hideNavBarLabelsToggleOn = this.hideNavBarLabels
      })
      showToast(this.getUIContext(), pickLocalizedText('设置保存失败，请重试', 'Could not save setting. Try again.'))
    }
  }

  private async handleTabletSidebarIconsChanged(enabled: boolean): Promise<void> {
    if (enabled === this.tabletSidebarShowConversationIcons && enabled === this.tabletSidebarIconsExpanded) {
      return
    }
    this.getUIContext().animateTo({ duration: 300, curve: curves.springMotion(0.38, 0.86) }, () => {
      this.tabletSidebarIconsExpanded = enabled
    })
    try {
      await this.settingsManager.setTabletSidebarShowConversationIcons(enabled)
      if (enabled && this.animatedIconsEnabled) {
        bumpConversationIconPlayEpoch()
      }
    } catch (_error) {
      this.getUIContext().animateTo({ duration: 260, curve: Curve.EaseOut }, () => {
        this.tabletSidebarIconsExpanded = this.tabletSidebarShowConversationIcons
      })
      showToast(this.getUIContext(), pickLocalizedText('设置保存失败，请重试', 'Could not save setting. Try again.'))
    }
  }

  private async handlePersonalizedIconsChanged(enabled: boolean): Promise<void> {
    if (this.checkingPersonalizedPrompt || enabled === this.personalizedConversationIconsEnabled) {
      return
    }
    this.getUIContext().animateTo({ duration: 280, curve: curves.springMotion(0.38, 0.86) }, () => {
      this.personalizedIconsToggleOn = enabled
    })
    if (!enabled) {
      try {
        await this.settingsManager.setPersonalizedConversationIconsEnabled(false)
      } catch (_error) {
        this.getUIContext().animateTo({ duration: 260, curve: Curve.EaseOut }, () => {
          this.personalizedIconsToggleOn = true
        })
        showToast(this.getUIContext(), pickLocalizedText('设置保存失败，请重试', 'Could not save setting. Try again.'))
      }
      return
    }

    // 开启个性化对话图标前必须先检验标题提示词是否包含 {{icon_category}}
    this.checkingPersonalizedPrompt = true
    try {
      const defaultModelService = ServiceRegistry.defaultModel()
      await defaultModelService.initialize()
      const currentPrompt = defaultModelService.getTitlePromptTemplate()
      if (DefaultModelService.hasRequiredIconCategoryToken(currentPrompt)) {
        await this.settingsManager.setPersonalizedConversationIconsEnabled(true)
        bumpConversationIconPlayEpoch()
        return
      }

      // 校验未通过：平滑回弹开关并弹出沉浸光感确认弹窗，引导用户更新提示词或取消
      this.getUIContext().animateTo({ duration: 260, curve: Curve.EaseOut }, () => {
        this.personalizedIconsToggleOn = false
      })
      this.getUIContext().showAlertDialog({
        systemMaterial: createAppImmersiveMaterial(),
        title: pickLocalizedText('需校验标题提示词', 'Title Prompt Check Required'),
        message: pickLocalizedText(
          '当前标题提示词未包含 {{icon_category}} 变量，无法开启个性化对话图标。是否自动切换为包含 {{icon_category}} 的默认提示词（当前提示词将被存档）并开启？',
          'Your current title prompt does not include {{icon_category}}, which is required for personalized conversation icons. Switch to the default icon prompt (archiving your current prompt) and enable it?'
        ),
        autoCancel: true,
        alignment: DialogAlignment.Center,
        primaryButton: {
          value: $r('app.string.cancel'),
          action: (): void => {
            this.personalizedIconsToggleOn = false
          }
        },
        secondaryButton: {
          value: pickLocalizedText('更新并开启', 'Update & Enable'),
          fontColor: this.themePrimary,
          action: (): void => {
            void this.confirmUpdatePromptAndEnablePersonalizedIcons()
          }
        }
      })
    } catch (_error) {
      this.personalizedIconsToggleOn = false
      showToast(this.getUIContext(), pickLocalizedText('提示词校验失败，请重试', 'Prompt validation failed. Try again.'))
    } finally {
      this.checkingPersonalizedPrompt = false
    }
  }

  private async confirmUpdatePromptAndEnablePersonalizedIcons(): Promise<void> {
    try {
      const defaultModelService = ServiceRegistry.defaultModel()
      await defaultModelService.archiveCurrentAndResetToIconPrompt()
      this.personalizedIconsToggleOn = true
      await this.settingsManager.setPersonalizedConversationIconsEnabled(true)
      bumpConversationIconPlayEpoch()
      showToast(
        this.getUIContext(),
        pickLocalizedText('已存档原提示词并开启个性化对话图标', 'Previous prompt archived and personalized icons enabled')
      )
    } catch (_error) {
      this.personalizedIconsToggleOn = false
      showToast(this.getUIContext(), pickLocalizedText('开启失败，请重试', 'Failed to enable. Try again.'))
    }
  }

  private async requestBatchUpdateAllConversationIcons(): Promise<void> {
    if (this.batchUpdatingIcons) {
      return
    }
    try {
      const sessions = await getDatabaseService().getAllSessions(false)
      const eligibleCount = sessions.filter(s => s.title.trim() !== '').length
      if (eligibleCount === 0) {
        showToast(this.getUIContext(), pickLocalizedText('暂无可更新图标的对话', 'No conversations available to update'))
        return
      }
      this.getUIContext().showAlertDialog({
        systemMaterial: createAppImmersiveMaterial(),
        title: pickLocalizedText('一键更新所有对话图标', 'Update All Conversation Icons'),
        message: pickLocalizedText(
          `将向标题生成模型发送全部 ${eligibleCount} 个对话的当前标题（仅发送标题，不发送聊天正文），要求模型返回对应图标名。\n\n注意：批量调用模型可能消耗大量 Token；所有对话标题均保持不变。确定继续吗？`,
          `This will send the current titles of ${eligibleCount} conversations (titles only, no chat content) to the title model to assign icon names.\n\nWarning: Batch model calls may consume significant tokens. Conversation titles will remain unchanged. Continue?`
        ),
        autoCancel: true,
        alignment: DialogAlignment.Center,
        primaryButton: {
          value: $r('app.string.cancel'),
          action: (): void => {}
        },
        secondaryButton: {
          value: pickLocalizedText('确认更新', 'Continue'),
          fontColor: this.themePrimary,
          action: (): void => {
            void this.executeBatchUpdateAllConversationIcons()
          }
        }
      })
    } catch (_error) {
      showToast(this.getUIContext(), pickLocalizedText('读取对话列表失败，请重试', 'Failed to load conversations. Try again.'))
    }
  }

  private async executeBatchUpdateAllConversationIcons(): Promise<void> {
    if (this.batchUpdatingIcons) {
      return
    }
    this.batchUpdatingIcons = true
    this.batchIconUpdateCompleted = 0
    this.batchIconUpdateTotal = 0
    try {
      const sessions = await getDatabaseService().getAllSessions(false)
      const eligible = sessions.filter(s => s.title.trim() !== '')
      this.batchIconUpdateTotal = eligible.length
      if (eligible.length === 0) {
        showToast(this.getUIContext(), pickLocalizedText('暂无可更新图标的对话', 'No conversations available to update'))
        return
      }
      const summary = await getAITaskService().batchUpdateSessionIconsByTitles(
        eligible,
        (progress: BatchIconUpdateProgress): void => {
          this.batchIconUpdateCompleted = progress.completed
          this.batchIconUpdateTotal = progress.total
        }
      )
      setAppUiStateValue(AppStorageKeys.SESSION_LIST_REFRESH_AT, Date.now())
      bumpConversationIconPlayEpoch()
      if (summary.failed === 0) {
        showToast(
          this.getUIContext(),
          pickLocalizedText(
            `更新完成：${summary.updated} 个图标已更新，${summary.unchanged} 个保持不变`,
            `Done: ${summary.updated} icons updated, ${summary.unchanged} unchanged`
          )
        )
      } else {
        showToast(
          this.getUIContext(),
          pickLocalizedText(
            `更新完成：${summary.updated} 个已更新，${summary.unchanged} 个未变，${summary.failed} 个失败`,
            `Done: ${summary.updated} updated, ${summary.unchanged} unchanged, ${summary.failed} failed`
          )
        )
      }
    } catch (_error) {
      showToast(this.getUIContext(), pickLocalizedText('批量更新失败，请检查标题模型配置', 'Batch update failed. Check your title model settings.'))
    } finally {
      this.batchUpdatingIcons = false
    }
  }

  @Builder
  private ConversationIconsSettingsSection() {
    Column() {
      SettingsSectionHeading({
        title: pickLocalizedText('图标', 'Icons'),
        subtitle: pickLocalizedText(
          '管理全局动态图标播放与对话图标个性化定制',
          'Control animated icons across the app and personalized conversation icons'
        )
      })

      ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
        Column() {
          Row({ space: 12 }) {
            Column({ space: 4 }) {
              Text(pickLocalizedText('动态图标', 'Animated Icons'))
                .font(getSettingsTypography().itemTitle)
                .fontColor(getAppUiState().themeTextPrimary)
                .width('100%')

              Text(pickLocalizedText(
                '开启后播放对话、文件库、设置、滑动操作与执行状态等图标动效；关闭后全部静态展示',
                'Play animations for conversation, library, settings, action, and status icons. Show static icons when off'
              ))
                .font(getSettingsTypography().subtitle)
                .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                .fontColor($r('app.color.text_caption'))
                .width('100%')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Toggle({ type: ToggleType.Switch, isOn: this.animatedIconsToggleOn })
              .selectedColor(this.themePrimary)
              .systemMaterial(createAppImmersiveMaterial())
              .switchPointColor(Color.White)
              .animation({ duration: 280, curve: curves.springMotion(0.35, 0.8) })
              .onChange((enabled: boolean) => {
                void this.handleAnimatedIconsChanged(enabled)
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 14 })
          .alignItems(VerticalAlign.Center)

          if (this.shouldShowTabletSidebarIconToggle()) {
            Divider()
              .strokeWidth(0.5)
              .color(getAppUiState().themeDivider)
              .margin({ left: 16, right: 16 })

            Row({ space: 12 }) {
              Column({ space: 4 }) {
                Text(pickLocalizedText('侧边栏列表展示图标', 'Show Icons in Sidebar List'))
                  .font(getSettingsTypography().itemTitle)
                  .fontColor(getAppUiState().themeTextPrimary)
                  .width('100%')

                Text(pickLocalizedText(
                  '在平板端左侧会话列表中展示对话图标',
                  'Display conversation icons in the tablet sidebar list'
                ))
                  .font(getSettingsTypography().subtitle)
                  .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                  .fontColor($r('app.color.text_caption'))
                  .width('100%')
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Toggle({ type: ToggleType.Switch, isOn: this.tabletSidebarIconsExpanded })
                .selectedColor(this.themePrimary)
                .systemMaterial(createAppImmersiveMaterial())
                .switchPointColor(Color.White)
                .animation({ duration: 280, curve: curves.springMotion(0.35, 0.8) })
                .onChange((enabled: boolean) => {
                  void this.handleTabletSidebarIconsChanged(enabled)
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
            .alignItems(VerticalAlign.Center)
          }

          if (!this.shouldShowTabletSidebarIconToggle() || this.tabletSidebarIconsExpanded) {
            Column() {
              Divider()
                .strokeWidth(0.5)
                .color(getAppUiState().themeDivider)
                .margin({ left: 16, right: 16 })

              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text(pickLocalizedText('个性化对话图标', 'Personalized Conversation Icons'))
                    .font(getSettingsTypography().itemTitle)
                    .fontColor(getAppUiState().themeTextPrimary)
                    .width('100%')

                  Text(pickLocalizedText(
                    '开启后按对话主题定制专属图标（提示词需包含图标分类变量）；关闭后统一使用默认主题气泡图标',
                    'Assign topic-matched icons to conversations (requires icon category variable in title prompt). Use the default chat icon when off'
                  ))
                    .font(getSettingsTypography().subtitle)
                    .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                    .fontColor($r('app.color.text_caption'))
                    .width('100%')
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Toggle({ type: ToggleType.Switch, isOn: this.personalizedIconsToggleOn })
                  .selectedColor(this.themePrimary)
                  .systemMaterial(createAppImmersiveMaterial())
                  .switchPointColor(Color.White)
                  .animation({ duration: 280, curve: curves.springMotion(0.35, 0.8) })
                  .onChange((enabled: boolean) => {
                    void this.handlePersonalizedIconsChanged(enabled)
                  })
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 14, bottom: 14 })
              .alignItems(VerticalAlign.Center)

              if (this.personalizedIconsToggleOn) {
                Column() {
                  Divider()
                    .strokeWidth(0.5)
                    .color(getAppUiState().themeDivider)
                    .margin({ left: 16, right: 16 })

                  Row({ space: 12 }) {
                    Column({ space: 4 }) {
                      Text(pickLocalizedText('更新所有对话图标', 'Update All Conversation Icons'))
                        .font(getSettingsTypography().itemTitle)
                        .fontColor(getAppUiState().themeTextPrimary)
                        .width('100%')

                      Text(this.batchUpdatingIcons
                        ? pickLocalizedText(
                          `正在匹配图标（${this.batchIconUpdateCompleted}/${this.batchIconUpdateTotal}）...`,
                          `Matching icons (${this.batchIconUpdateCompleted}/${this.batchIconUpdateTotal})...`
                        )
                        : pickLocalizedText(
                          '向指定的模型发送现有标题生成模型匹配图标，对话标题保持不变',
                          'Match icons from all existing titles; titles stay unchanged'
                        ))
                        .font(getSettingsTypography().subtitle)
                        .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                        .fontColor($r('app.color.text_caption'))
                        .width('100%')
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    if (this.batchUpdatingIcons) {
                      LoadingProgress()
                        .width(22)
                        .height(22)
                        .color(this.themePrimary)
                    } else {
                      SymbolGlyph($r('sys.symbol.chevron_right'))
                        .fontSize(18)
                        .fontColor([$r('app.color.text_tertiary')])
                    }
                  }
                  .width('100%')
                  .padding({ left: 16, right: 16, top: 14, bottom: 14 })
                  .alignItems(VerticalAlign.Center)
                  .enabled(!this.batchUpdatingIcons)
                  .onClick((): void => {
                    void this.requestBatchUpdateAllConversationIcons()
                  })
                }
                .width('100%')
                .transition(
                  TransitionEffect.OPACITY
                    .combine(TransitionEffect.translate({ y: -8 }))
                    .animation({ duration: 240, curve: Curve.EaseOut })
                )
              }
            }
            .width('100%')
            .transition(
              TransitionEffect.OPACITY
                .combine(TransitionEffect.translate({ y: -8 }))
                .animation({ duration: 260, curve: Curve.EaseOut })
            )
          }
        }
        .width('100%')
        .backgroundColor(Color.Transparent)
        .borderRadius(LIST_MATERIAL_CARD_RADIUS)
        .clip(true)
      }
    }
    .width('100%')
  }

  @Builder
  private NavigationBarSettingsSection() {
    Column() {
      SettingsSectionHeading({
        title: pickLocalizedText('导航栏', 'Navigation Bar'),
        subtitle: pickLocalizedText(
          '自定义底部导航栏与侧边导轨的展示方式',
          'Customize how the bottom bar and navigation rail are displayed'
        )
      })

      ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
        Column() {
          Row({ space: 12 }) {
            Column({ space: 4 }) {
              Text(pickLocalizedText('隐藏导航栏文字', 'Hide Navigation Labels'))
                .font(getSettingsTypography().itemTitle)
                .fontColor(getAppUiState().themeTextPrimary)
                .width('100%')

              Text(pickLocalizedText(
                '导航栏仅显示图标，隐藏底部与侧边导轨文字标签',
                'Show icons only on the navigation bar and hide text labels'
              ))
                .font(getSettingsTypography().subtitle)
                .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                .fontColor($r('app.color.text_caption'))
                .width('100%')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Toggle({ type: ToggleType.Switch, isOn: this.hideNavBarLabelsToggleOn })
              .selectedColor(this.themePrimary)
              .systemMaterial(createAppImmersiveMaterial())
              .switchPointColor(Color.White)
              .animation({ duration: 280, curve: curves.springMotion(0.35, 0.8) })
              .onChange((enabled: boolean) => {
                void this.handleHideNavBarLabelsChanged(enabled)
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 14 })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .backgroundColor(Color.Transparent)
        .borderRadius(LIST_MATERIAL_CARD_RADIUS)
        .clip(true)
      }
    }
    .width('100%')
  }

  private async handleWrappedMaterialFallbackChanged(enabled: boolean): Promise<void> {
    if (this.pendingForceBlur !== undefined || enabled === this.forceWrappedMaterialBlur) {
      return
    }
    this.pendingForceBlur = enabled
    try {
      await this.settingsManager.setForceWrappedMaterialBlur(enabled)
    } catch (_error) {
      showToast(this.getUIContext(), pickLocalizedText('材质设置保存失败，请重试', 'Could not save material settings. Try again.'))
    } finally {
      this.pendingForceBlur = undefined
    }
  }

  private async selectMaterialLevel(forCards: boolean, index: number): Promise<void> {
    const level = (forCards ? CARD_MATERIAL_PRESETS : NAVIGATION_MATERIAL_LEVELS)[index]
    const items = forCards ? this.cardMaterialItems : this.navigationMaterialItems
    if (level === undefined || this.forceWrappedMaterialBlur || items[index].enabled === false) return
    try {
      if (forCards) {
        await this.settingsManager.setCardMaterialPreset(level)
      } else {
        await this.settingsManager.setMaterialLevel(level)
      }
    } catch (_error) {
      showToast(this.getUIContext(), pickLocalizedText('材质设置保存失败，请重试', 'Could not save material settings. Try again.'))
    }
  }

  private getWrappedMaterialStatus(): Resource {
    if (this.forceWrappedMaterialBlur) {
      return $r('app.string.wrapped_material_status_forced')
    }
    if (!isWrappedMaterialApiAvailable()) return $r('app.string.wrapped_material_status_fallback')
    return getArkUiHardwareLevel() !== undefined || supportsHdsNavigationMaterial() ? $r('app.string.wrapped_material_status_available') :
      $r('app.string.wrapped_material_status_device_fallback')
  }

  private buildPreviewFloatingStyle(): HdsTabsFloatingStyle {
    return {
      barSideMargin: 8,
      barBottomMargin: PREVIEW_FLOATING_TAB_BOTTOM_MARGIN,
      barWidth: {
        smallWidth: this.getPreviewFloatingTabBarWidth(),
        mediumWidth: this.getPreviewFloatingTabBarWidth(),
        largeWidth: this.getPreviewFloatingTabBarWidth()
      },
      gradientMask: { maskColor: Color.Transparent },
      systemMaterialEffect: getHdsSystemMaterialEffect()
    }
  }

  private getPreviewBottomNavigationWidth(): number {
    return this.previewWidthVp > 0 ?
      Math.min(PREVIEW_FLOATING_TAB_MAX_CONTAINER_WIDTH, this.previewWidthVp) : PREVIEW_FLOATING_TAB_MAX_CONTAINER_WIDTH
  }

  private getPreviewFloatingTabHostWidth(): number {
    return this.getPreviewBottomNavigationWidth() - PREVIEW_FLOATING_TAB_HORIZONTAL_PADDING -
      PREVIEW_FLOATING_TAB_ITEM_GAP - PREVIEW_FLOATING_ADD_BUTTON_SIZE
  }

  private getPreviewFloatingTabBarWidth(): number {
    return this.getPreviewFloatingTabHostWidth() - PREVIEW_FLOATING_TAB_BAR_WIDTH_ADJUSTMENT
  }

  private getAppearanceFloatingTabBottomMargin(): number {
    return this.px2vp(this.bottomAvoidHeight) > 0 ? APPEARANCE_FLOATING_TAB_BAR_SAFE_BOTTOM_MARGIN :
      APPEARANCE_FLOATING_TAB_BAR_BOTTOM_MARGIN
  }

  private buildAppearanceFloatingStyle(): HdsTabsFloatingStyle {
    return {
      barSideMargin: APPEARANCE_FLOATING_TAB_BAR_SIDE_MARGIN,
      barBottomMargin: this.getAppearanceFloatingTabBottomMargin(),
      barWidth: {
        smallWidth: APPEARANCE_FLOATING_TAB_BAR_WIDTH,
        mediumWidth: APPEARANCE_FLOATING_TAB_BAR_WIDTH,
        largeWidth: APPEARANCE_FLOATING_TAB_BAR_WIDTH
      },
      gradientMask: { maskColor: Color.Transparent },
      systemMaterialEffect: getHdsSystemMaterialEffect()
    }
  }

  private getThemeRowStartIndexes(): number[] {
    const indexes: number[] = []
    for (let index = 0; index < ALL_THEMES.length; index += 2) {
      indexes.push(index)
    }
    return indexes
  }

  private isManuscriptMode(): boolean {
    return this.visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private getManuscriptAccent(): string {
    return this.isDarkMode ? '#C99A52' : '#B68235'
  }

  private getManuscriptAccentDeep(): string {
    return this.isDarkMode ? '#D9B274' : '#8A6228'
  }

  @Builder
  private ManuscriptVignette() {
    Column({ space: 5 }) {
      Text('A')
        .fontFamily(MANUSCRIPT_HEADING_FONT)
        .fontSize(25)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.isDarkMode ? '#ECEAE5' : '#201F1D')

      Divider()
        .width(28)
        .strokeWidth(1)
        .color(this.getManuscriptAccent())

      Column().width(31).height(2).backgroundColor(this.isDarkMode ? '#7B766D' : '#98938A')
      Column().width(24).height(2).backgroundColor(this.isDarkMode ? '#7B766D' : '#98938A')
    }
    .width(54)
    .height(72)
    .padding({ top: 7, bottom: 6 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.isDarkMode ? '#242320' : '#FBFAF8')
    .border({ width: 1, color: this.getManuscriptAccent() })
    .shadow({
      radius: 0,
      color: this.isDarkMode ? '#4A3B27' : '#E8D8BE',
      offsetX: 2,
      offsetY: 2
    })
  }

  @Builder
  private VisualEffectsEntryCard() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: 0 }) {
        Row({ space: 14 }) {
          this.ManuscriptVignette()

          Column({ space: 4 }) {
            Row({ space: 7 }) {
              Text($r('app.string.visual_effects_title'))
                .font(getSettingsTypography().itemTitle)
                .fontColor(getAppUiState().themeTextPrimary)

              Text($r('app.string.visual_effects_new'))
                .fontSize(9)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .letterSpacing(1)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor('#8A6228')
                .borderRadius(5)
            }
            .width('100%')

            Text($r('app.string.visual_effects_manuscript'))
              .fontFamily(MANUSCRIPT_HEADING_FONT)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getManuscriptAccentDeep())

            Text($r('app.string.visual_effects_desc'))
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontFamily(MANUSCRIPT_BODY_FONT)
              .fontColor($r('app.color.text_caption'))
              .maxLines(3)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.isManuscriptMode() })
            .systemMaterial(createAppImmersiveMaterial())
            .selectedColor(this.getManuscriptAccentDeep())
            .switchPointColor(Color.White)
            .onChange((enabled: boolean) => {
              this.handleVisualEffectsModeChanged(enabled)
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.isManuscriptMode()) {
          Text($r('app.string.visual_effects_themes_locked'))
            .width('100%')
            .font(getSettingsTypography().subtitle)
            .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
            .fontFamily(MANUSCRIPT_BODY_FONT)
            .fontStyle(FontStyle.Italic)
            .fontColor($r('app.color.text_caption'))
            .padding({ top: 12 })
            .transition(
              TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -6 }))
                .animation({ duration: 400, curve: Curve.EaseOut })
            )
        }
      }
      .width('100%')
      .padding(18)
      .backgroundColor(Color.Transparent)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .animation({ duration: 400, curve: Curve.EaseInOut })
    }
  }

  @Builder
  private ModeRadioRow(mode: ThemeMode, title: Resource) {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(title)
          .font(getSettingsTypography().itemTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Radio({ value: mode, group: 'appearanceThemeMode' })
        .checked(this.currentThemeMode === mode)
        .radioStyle({
          checkedBackgroundColor: this.themePrimary,
          indicatorColor: Color.White
        })
        .onChange((isChecked: boolean) => {
          if (isChecked && this.currentThemeMode !== mode) {
            this.handleThemeModeSelected(mode)
          }
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .backgroundColor(Color.Transparent)
    .onClick(() => {
      if (this.currentThemeMode !== mode) {
        this.handleThemeModeSelected(mode)
      }
    })
  }

  @Builder
  private ModeRadioGroup() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column() {
        this.ModeRadioRow(ThemeMode.SYSTEM, $r('app.string.theme_system'))
        Divider().color(this.themePrimaryLight).margin({ left: 16, right: 16 })
        this.ModeRadioRow(ThemeMode.LIGHT, $r('app.string.theme_light'))
        Divider().color(this.themePrimaryLight).margin({ left: 16, right: 16 })
        this.ModeRadioRow(ThemeMode.DARK, $r('app.string.theme_dark'))
      }
      .width('100%')
      .backgroundColor(Color.Transparent)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .padding({ top: 6, bottom: 6 })
    }
  }

  @Builder
  private ThemeCard(theme: ThemeInfo) {
    if (theme.id === ColorTheme.AI) {
      AiThemeCard({ darkMode: this.getResolvedDarkMode(), titleFamily: this.themeCardTitleTypeface })
        .layoutWeight(1)
    } else {
      this.PresetThemeCard(theme)
    }
  }

  @Builder
  private PresetThemeCard(theme: ThemeInfo) {
    Stack() {
      ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
        Column() {
          Column({ space: 12 }) {
            ThemePaletteSwatches({ colors: this.getPreviewColors(theme) })

            Row({ space: 8 }) {
              Column({ space: 2 }) {
                Text(this.getThemeName(theme.id))
                  .font(getSettingsTypography().itemTitle)
                  .fontFamily(this.themeCardTitleTypeface)
                  .fontColor(getAppUiState().themeTextPrimary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })

                Text(this.getThemeDescription(theme.id))
                  .font(getSettingsTypography().subtitle)
                  .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                  .fontFamily(this.themeCardTypeface)
                  .fontColor($r('app.color.text_caption'))
                  .width('100%')
                  .constraintSize({ minHeight: 18 })
                  .textOverflow({ overflow: TextOverflow.MARQUEE })
                  .marqueeOptions({
                    start: true,
                    step: 3,
                    loop: -1,
                    fromStart: true,
                    delay: 1200,
                    fadeout: true
                  })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              if (getAppUiState().colorTheme === theme.id) {
                SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                  .fontSize(18)
                  .fontColor([this.themePrimary])
                  .transition(
                    TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.6, y: 0.6 }))
                      .animation({ duration: 350, curve: curves.springMotion(0.35, 0.8) })
                  )
              }
            }
            .width('100%')
          }
          .width('100%')
          .padding(10)
          .backgroundColor(Color.Transparent)
          .borderRadius(20)
          .onClick((): void => { this.handleColorThemeSelected(theme.id) })
        }
        .width('100%')
        .padding(2)
        .backgroundColor(Color.Transparent)
        .borderRadius(LIST_MATERIAL_CARD_RADIUS)
        .enabled(!this.isManuscriptMode())
      }
    }
    .layoutWeight(1)
    .opacity(this.isManuscriptMode() ? 0.45 : 1)
    .clip(false)
    .hitTestBehavior(HitTestMode.Transparent)
  }

  @Builder
  private FontPresetButton(label: Resource, size: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      ImmersiveButtonSurface({
        materialFactory: () => (createAppImmersiveMaterial({
            materialColor: this.chatFontSize === size ? withColorAlpha(this.themePrimary, '26') : Color.Transparent,
            applyShadow: false,
            interactive: true,
            lightEffect: { color: undefined }
          })),
        fallbackShadow: false,
        cornerRadius: 18
      }) {
        Button(label)
          .height(36)
          .fontSize(13)
          .fontWeight(shouldUseWrappedMaterial() && this.chatFontSize === size ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.themePrimary)
          .backgroundColor(Color.Transparent)
          .borderRadius(18)
          .border({
            width: shouldUseWrappedMaterial() ? 0 : 1,
            color: this.chatFontSize === size ? this.themePrimary : this.themePrimaryLight
          })
          .onClick(() => {
            this.handleFontSizeChanged(size)
          })
        .width('100%')
      }
    }
    .height(36)
    .layoutWeight(1)
    .clip(false)
  }

  @Builder
  private MiniTabBarAssistants() {
    IndexBottomTabItem({
      disablePressScale: shouldUseDrawnNavigation(),
      active: this.previewTabIndex === PREVIEW_TAB_INDEX_ASSISTANTS,
      navIconKey: NavIconKey.ASSISTANTS,
      activeIcon: $r('sys.symbol.person_fill'),
      inactiveIcon: $r('sys.symbol.person'),
      label: $r('app.string.tab_assistants'),
      manuscriptLabel: $r('app.string.manuscript_tab_assistants')
    })
  }

  @Builder
  private MiniTabBarChat() {
    IndexBottomTabItem({
      disablePressScale: shouldUseDrawnNavigation(),
      active: this.previewTabIndex === PREVIEW_TAB_INDEX_CHAT,
      navIconKey: NavIconKey.CHATS,
      activeIcon: $r('sys.symbol.ellipsis_message_fill'),
      inactiveIcon: $r('sys.symbol.ellipsis_message'),
      label: $r('app.string.tab_chat'),
      manuscriptLabel: $r('app.string.manuscript_tab_chat')
    })
  }

  @Builder
  private MiniTabBarSettings() {
    IndexBottomTabItem({
      disablePressScale: shouldUseDrawnNavigation(),
      active: this.previewTabIndex === PREVIEW_TAB_INDEX_SETTINGS,
      navIconKey: NavIconKey.SETTINGS,
      activeIcon: $r('sys.symbol.gearshape_fill'),
      inactiveIcon: $r('sys.symbol.gearshape'),
      label: $r('app.string.tab_settings'),
      manuscriptLabel: $r('app.string.manuscript_tab_settings')
    })
  }

  @Builder
  private MiniTabBarKnowledge() {
    IndexBottomTabItem({
      disablePressScale: shouldUseDrawnNavigation(),
      active: this.previewTabIndex === PREVIEW_TAB_INDEX_KNOWLEDGE,
      navIconKey: NavIconKey.KNOWLEDGE,
      activeIcon: $r('sys.symbol.externaldrive_fill'),
      inactiveIcon: $r('sys.symbol.externaldrive'),
      label: $r('app.string.tab_knowledge'),
      manuscriptLabel: $r('app.string.manuscript_tab_knowledge')
    })
  }

  @Builder
  private MiniPreviewTab(index: number) {
    Row() {
      if (index === PREVIEW_TAB_INDEX_ASSISTANTS) {
        this.MiniTabBarAssistants()
      } else if (index === PREVIEW_TAB_INDEX_CHAT) {
        this.MiniTabBarChat()
      } else if (index === PREVIEW_TAB_INDEX_KNOWLEDGE) {
        this.MiniTabBarKnowledge()
      } else {
        this.MiniTabBarSettings()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private MiniPreviewTabButton(index: number) {
    Row() {
      this.MiniPreviewTab(index)
    }
    .layoutWeight(1)
    .height('100%')
    .onClick(() => {
      this.previewTabIndex = index
    })
  }

  @Builder
  private PreviewAddButton() {
    if (this.isManuscriptMode()) {
      Button({ type: ButtonType.Normal, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.plus'))
          .fontSize(20)
          .fontColor([this.getManuscriptAccentDeep()])
      }
      .width(40)
      .height(40)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .borderRadius(0)
    } else {
      Stack({ alignContent: Alignment.TopStart }) {
        ImmersiveButtonSurface({
          materialFactory: () => (createAppImmersiveMaterial({
            materialColor: Color.Transparent,
            applyShadow: true,
            interactive: false,
            lightEffect: { color: Color.White }
          })),
          fallbackShadow: false,
          cornerRadius: 26
        }) {
          Button({ type: ButtonType.Circle, stateEffect: false }) {
            NavIcon({
              iconKey: NavIconKey.ADD,
              iconSize: 22,
              active: true
            })
          }
          .width(52)
          .height(52)
          .padding(0)
          .backgroundColor(Color.Transparent)
          .borderRadius(26)
          .border(shouldUseDrawnNavigation() ? getDrawnNavigationBorder() : undefined)
          .shadow(shouldUseWrappedMaterial() ? undefined : getBlurBottomShadow())
        }
      }
      .width(52)
      .height(52)
      .clip(false)
    }
  }

  @Builder
  private MiniManuscriptBottomNavigation() {
    Stack() {
      Row() {
        this.MiniPreviewTabButton(PREVIEW_TAB_INDEX_ASSISTANTS)
        this.MiniPreviewTabButton(PREVIEW_TAB_INDEX_CHAT)
        this.MiniPreviewTabButton(PREVIEW_TAB_INDEX_KNOWLEDGE)
        this.MiniPreviewTabButton(PREVIEW_TAB_INDEX_SETTINGS)
      }
      .width('100%')
      .height(52)
      .backgroundColor(this.themeSurface)
      .position({ x: 0, y: 24 })

      Row() {
        Blank()

        this.PreviewAddButton()
      }
      .width('100%')
      .height(40)
      .padding({ right: 12 })
      .position({ x: 0, y: 0 })
    }
    .width('100%')
    .height(PREVIEW_FLOATING_TAB_CONTAINER_HEIGHT)
    .clip(false)
  }

  @Builder
  private DrawnPreviewTab(index: number) {
    if (index === 0) {
      this.MiniPreviewTab(PREVIEW_TAB_INDEX_ASSISTANTS)
    }
    else if (index === 1) {
      this.MiniPreviewTab(PREVIEW_TAB_INDEX_CHAT)
    }
    else if (index === 2) {
      this.MiniPreviewTab(PREVIEW_TAB_INDEX_KNOWLEDGE)
    }
    else {
      this.MiniPreviewTab(PREVIEW_TAB_INDEX_SETTINGS)
    }
  }

  @Builder
  private MiniFloatingBottomNavigation() {
    Row() {
      Stack({ alignContent: Alignment.Bottom }) {
        HdsTabs({ barPosition: BarPosition.End, index: this.previewTabIndex }) {
          TabContent() {
            Column()
          }
          .tabBar(this.MiniPreviewTab(PREVIEW_TAB_INDEX_ASSISTANTS))

          TabContent() {
            Column()
          }
          .tabBar(this.MiniPreviewTab(PREVIEW_TAB_INDEX_CHAT))

          TabContent() {
            Column()
          }
          .tabBar(this.MiniPreviewTab(PREVIEW_TAB_INDEX_KNOWLEDGE))

          TabContent() {
            Column()
          }
          .tabBar(this.MiniPreviewTab(PREVIEW_TAB_INDEX_SETTINGS))
        }
        .width(this.getPreviewFloatingTabHostWidth())
        .height(PREVIEW_FLOATING_TAB_CONTAINER_HEIGHT)
        .barMode(BarMode.Fixed)
        .barHeight(shouldUseDrawnNavigation() ? 0 : PREVIEW_FLOATING_TAB_BAR_HEIGHT)
        .barOverlap(true)
        .barPosition(BarPosition.End)
        .vertical(false)
        .scrollable(false)
        .animationDuration(260)
        .barFloatingStyle(shouldUseDrawnNavigation() ? undefined : this.buildPreviewFloatingStyle())
        .attributeModifier(shouldUseDrawnNavigation() ? new DrawnTabsContentModifier() : new HdsTabsBlurModifier())
        .backgroundColor(Color.Transparent)
        .clip(false)
        .onChange((index: number) => {
          this.previewTabIndex = index
        })
        if (shouldUseDrawnNavigation()) {
          DrawnFloatingTabBar({
            tabCount: 4,
            selectedIndex: this.previewTabIndex,
            showSelectionBubble: false,
            barWidth: this.getPreviewFloatingTabBarWidth(),
            barHeight: PREVIEW_FLOATING_TAB_BAR_HEIGHT,
            itemContent: (index: number): void => this.DrawnPreviewTab(index),
            onSelect: (index: number) => {
              this.previewTabIndex = index
            }
          })
          .margin({ bottom: PREVIEW_FLOATING_TAB_BOTTOM_MARGIN })
        }
      }
      .width(this.getPreviewFloatingTabHostWidth())
      .height(PREVIEW_FLOATING_TAB_CONTAINER_HEIGHT)

      Blank()
        .layoutWeight(1)
        .constraintSize({ minWidth: PREVIEW_FLOATING_TAB_ITEM_GAP })

      Row() {
        this.PreviewAddButton()
      }
      .margin({ bottom: PREVIEW_FLOATING_TAB_BOTTOM_MARGIN })
    }
    .width('100%')
    .height(PREVIEW_FLOATING_TAB_CONTAINER_HEIGHT)
    .padding({ left: 8, right: 8 })
    .alignItems(VerticalAlign.Bottom)
    .clip(false)
  }

  @Builder
  private MiniCurrentBottomNavigation() {
    if (this.isManuscriptMode()) {
      this.MiniManuscriptBottomNavigation()
    } else {
      this.MiniFloatingBottomNavigation()
    }
  }

  @Builder
  private MiniPreviewNavigationRail() {
    Column({ space: 4 }) {
      this.MiniPreviewRailTab(PREVIEW_TAB_INDEX_ASSISTANTS)
      this.MiniPreviewRailTab(PREVIEW_TAB_INDEX_CHAT)
      this.MiniPreviewRailTab(PREVIEW_TAB_INDEX_KNOWLEDGE)
      this.MiniPreviewRailTab(PREVIEW_TAB_INDEX_SETTINGS)

      Blank()
      this.PreviewAddButton()
    }
    .width(64)
    .height('100%')
    .padding({ left: 6, right: 6, top: 8, bottom: 8 })
    .backgroundColor(this.themeSurface)
    .borderRadius({
      topLeft: this.isManuscriptMode() ? 3 : 22,
      bottomLeft: this.isManuscriptMode() ? 3 : 22
    })
    .clip(true)
  }

  @Builder
  private MiniPreviewRailTab(index: number) {
    Column() {
      this.MiniPreviewTab(index)
    }
    .width('100%')
    .height(58)
    .borderRadius(this.isManuscriptMode() ? 0 : 16)
    .backgroundColor(this.previewTabIndex === index && !this.isManuscriptMode() ?
      this.themePrimaryLight : Color.Transparent)
    .onClick(() => {
      this.previewTabIndex = index
    })
  }

  @Builder
  private PreviewNavigationDivider(vertical: boolean) {
    Divider()
      .vertical(vertical)
      .width(vertical ? 1 : '100%')
      .height(vertical ? '100%' : 1)
      .strokeWidth(1)
      .color(getAppUiState().themeDivider)
      .flexShrink(0)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
  }

  @Builder
  private CurrentAppearancePreview() {
    Row() {
      if (this.shouldUsePreviewNavigationRail()) {
        this.MiniPreviewNavigationRail()
        this.PreviewNavigationDivider(true)
      }
      Column() {
        AppearanceChatPreview({ chatFontSize: this.chatFontSize })
          .width('100%')
          .layoutWeight(1)
        if (!this.shouldUsePreviewNavigationRail()) {
          this.PreviewNavigationDivider(false)
          this.MiniCurrentBottomNavigation()
        }
      }
      .layoutWeight(1)
      .height('100%')
    }
    .width('100%')
    .height(this.getLivePreviewHeight())
    .onSizeChange((_old: SizeOptions, size: SizeOptions): void => { this.previewWidthVp = Number(size.width) })
    .backgroundColor(this.themeBackground)
    .borderRadius(this.isManuscriptMode() ? 3 : 22)
    .border({ width: 1, color: getAppUiState().themeDivider })
    .clip(true)
    .transition(TransitionEffect.OPACITY)
  }

  @Builder
  private LivePreviewHeader() {
    Row({ space: 12 }) {
      Column({ space: 4 }) {
        Text($r('app.string.appearance_live_preview_title'))
          .font(getSettingsTypography().sectionTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .width('100%')

        Text($r('app.string.appearance_live_preview_desc'))
          .font(getSettingsTypography().subtitle)
          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .fontColor($r('app.color.text_caption'))
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
        this.toggleLivePreview()
      })

      ImmersiveButtonSurface({
        materialFactory: () => createAppImmersiveMaterial({
          materialColor: Color.Transparent,
          applyShadow: true,
          interactive: true,
          lightEffect: {}
        }),
        cornerRadius: 16
      }) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          Row({ space: 3 }) {
            Text(this.livePreviewExpanded ? $r('app.string.common_collapse') : $r('app.string.common_expand'))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)

            SymbolGlyph($r('sys.symbol.chevron_down'))
              .fontSize(12)
              .fontColor([this.themePrimary])
              .rotate({ angle: this.livePreviewExpanded ? 180 : 0 })
              .animation({ duration: 220, curve: Curve.EaseOut })
          }
        }
        .height(32)
        .padding({ left: 10, right: 8 })
        .borderRadius(16)
        .backgroundColor(Color.Transparent)
        .onClick(() => {
          this.toggleLivePreview()
        })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private LivePreviewSection(tabIndex: number) {
    Column({ space: 0 }) {
      this.LivePreviewHeader()

      Blank()
        .width('100%')
        .height(this.livePreviewExpanded ? SETTINGS_HEADING_CONTENT_GAP : 0)

      Column() {
        if (this.livePreviewExpanded && this.preparedPreviewTabs.includes(tabIndex)) {
          this.CurrentAppearancePreview()
        }
      }
      .width('100%')
      .height(this.livePreviewExpanded ? this.getLivePreviewHeight() : 0)
      .opacity(this.livePreviewExpanded ? 1 : 0)
      .translate({ y: this.livePreviewExpanded ? 0 : -10 })
      .clip(true)
    }
    .width('100%')
  }

  @Builder
  private AppearanceFloatingTab(index: number, icon: Resource, label: Resource) {
    Column({ space: this.hideNavBarLabels ? 0 : 2 }) {
      SymbolGlyph(icon)
        .fontSize(this.hideNavBarLabels ? 24 : 21)
        .fontColor([this.currentTabIndex === index ? (shouldUseDrawnNavigation() ? Color.White : this.themePrimary) : $r('app.color.text_secondary')])

      Text(label)
        .height(this.hideNavBarLabels ? 0 : undefined)
        .opacity(this.hideNavBarLabels ? 0 : 1)
        .fontSize(10)
        .minFontSize(8)
        .maxFontSize(10)
        .fontWeight(this.currentTabIndex === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.currentTabIndex === index ? (shouldUseDrawnNavigation() ? Color.White : this.themePrimary) : $r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private ThemeTabContent() {
    Scroll(this.themeScroller) {
      Row() {
        Column() {
          Column({ space: APPEARANCE_BLOCK_GAP }) {
            this.LivePreviewSection(TAB_INDEX_THEME)
            this.VisualEffectsEntryCard()
          }
          .width('100%')

          SettingsSectionHeading({
            title: $r('app.string.appearance_display_mode_title'),
            subtitle: $r('app.string.appearance_display_mode_desc'),
            topGap: APPEARANCE_BLOCK_GAP
          })
          this.ModeRadioGroup()

          SettingsSectionHeading({
            title: $r('app.string.settings_color_theme'),
            subtitle: $r('app.string.appearance_color_theme_desc'),
            topGap: APPEARANCE_BLOCK_GAP
          })

          ForEach(this.getThemeRowStartIndexes(), (startIndex: number) => {
            Row({ space: APPEARANCE_BLOCK_GAP }) {
              this.ThemeCard(ALL_THEMES[startIndex])

              if (startIndex + 1 < ALL_THEMES.length) {
                this.ThemeCard(ALL_THEMES[startIndex + 1])
              } else {
                Blank()
                  .layoutWeight(1)
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
            .margin({ top: startIndex === 0 ? 0 : APPEARANCE_BLOCK_GAP })
          }, (startIndex: number) => `theme_row_${startIndex}`)
        }
        .width('100%')
        .constraintSize({ maxWidth: this.getContentMaxWidth() })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({
        left: 16,
        right: 16,
        top: this.getCompactContentTopPadding() + 16,
        bottom: this.getScrollBottomPadding()
      })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
  }

  @Builder
  private ComponentsTabContent() {
    Scroll() {
      Row() {
        Column({ space: APPEARANCE_BLOCK_GAP }) {
          this.LivePreviewSection(TAB_INDEX_COMPONENTS)
          this.ConversationIconsSettingsSection()
          this.NavigationBarSettingsSection()
        }
        .width('100%')
        .constraintSize({ maxWidth: this.getContentMaxWidth() })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({
        left: 16,
        right: 16,
        top: this.getCompactContentTopPadding() + 16,
        bottom: this.getScrollBottomPadding()
      })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
  }

  @Builder
  private FontTabContent() {
    Scroll(this.fontScroller) {
      Row() {
        Column({ space: APPEARANCE_BLOCK_GAP }) {
          this.LivePreviewSection(TAB_INDEX_FONT)

          Column() {
            SettingsSectionHeading({
              title: $r('app.string.appearance_tab_font'),
              subtitle: $r('app.string.settings_chat_font_desc')
            })
            ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
              Column({ space: 16 }) {
                Row() {
                  Column({ space: 2 }) {
                    Text($r('app.string.settings_font_size'))
                      .font(getSettingsTypography().itemTitle)
                      .fontColor(getAppUiState().themeTextPrimary)

                    Text(this.getFontSizeText(this.chatFontSize))
                      .font(getSettingsTypography().subtitle)
                      .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                      .fontColor($r('app.color.text_caption'))
                  }
                  .alignItems(HorizontalAlign.Start)

                  Blank()

                  Text(`${this.chatFontSize} fp`)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_caption'))
                }
                .width('100%')

                Row({ space: 10 }) {
                  Text('A')
                    .fontSize(14)
                    .fontColor($r('app.color.text_secondary'))

                  Slider({ value: this.chatFontSize, min: 12, max: 22, step: 1, style: SliderStyle.InSet })
                    .systemMaterial(createAppImmersiveMaterial())
                    .selectedColor(this.themePrimary)
                    .trackThickness(20)
                    .layoutWeight(1)
                    .onChange((value: number, _mode: SliderChangeMode) => {
                      this.handleFontSizeChanged(Math.round(value))
                    })

                  Text('A')
                    .fontSize(24)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.text_secondary'))
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)

                Row({ space: 8 }) {
                  this.FontPresetButton($r('app.string.font_size_small'), 13)
                  this.FontPresetButton($r('app.string.font_size_default'), 15)
                  this.FontPresetButton($r('app.string.font_size_large'), 17)
                  this.FontPresetButton($r('app.string.font_size_extra_large'), 19)
                }
                .width('100%')
              }
              .width('100%')
              .padding(18)
              .backgroundColor(Color.Transparent)
              .borderRadius(LIST_MATERIAL_CARD_RADIUS)
            }
          }
          .width('100%')

          ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
            Column({ space: 10 }) {
              Text($r('app.string.settings_markdown_renderer'))
                .font(getSettingsTypography().itemTitle)
                .fontColor(getAppUiState().themeTextPrimary)
                .width('100%')

              Text($r('app.string.settings_markdown_renderer_desc'))
                .font(getSettingsTypography().subtitle)
                .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                .fontColor($r('app.color.text_caption'))
                .width('100%')

              Select(this.getMarkdownRendererOptions())
                .selected(this.getMarkdownRendererSelectedIndex())
                .value(this.getMarkdownRendererOptions()[this.getMarkdownRendererSelectedIndex()].value)
                .width('100%')
                .height(46)
                .font({ size: 13 })
                .fontColor($r('app.color.text_primary'))
                .selectedOptionFontColor(this.themePrimary)
                .borderRadius(16)
                .attributeModifier(new SelectMaterialModifier())
                .onSelect((index: number, _value: string): void => {
                  this.handleMarkdownRendererChanged(index)
                })
            }
            .width('100%')
            .padding(18)
            .alignItems(HorizontalAlign.Start)
            .backgroundColor(Color.Transparent)
            .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          }

          ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
            Row({ space: 16 }) {
              Column({ space: 4 }) {
                Text($r('app.string.settings_chat_serif_font'))
                  .font(getSettingsTypography().itemTitle)
                  .fontColor(getAppUiState().themeTextPrimary)
                  .width('100%')

                Text($r('app.string.settings_chat_serif_font_desc'))
                  .font(getSettingsTypography().subtitle)
                  .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                  .fontColor($r('app.color.text_caption'))
                  .width('100%')
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Toggle({ type: ToggleType.Switch, isOn: this.chatSerifFontEnabled })
                .selectedColor(this.themePrimary)
                .systemMaterial(createAppImmersiveMaterial())
                .switchPointColor(Color.White)
                .animation({ duration: 280, curve: curves.springMotion(0.35, 0.8) })
                .enabled(!this.isManuscriptMode())
                .opacity(this.isManuscriptMode() ? 0.45 : 1)
                .onChange((enabled: boolean) => {
                  this.handleChatSerifFontChanged(enabled)
                })
            }
            .width('100%')
            .padding(18)
            .alignItems(VerticalAlign.Center)
            .backgroundColor(Color.Transparent)
            .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          }

          ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
            Column({ space: 10 }) {
              Text($r('app.string.settings_chat_serif_font_family'))
                .font(getSettingsTypography().itemTitle)
                .fontColor(getAppUiState().themeTextPrimary)
                .width('100%')

              Select(this.getSerifFontOptions())
                .key(`serif_font_select_${this.serifFontSelectRevision.toString()}`)
                .selected(this.getSerifFontSelectedIndex())
                .value(this.getSerifFontOptions()[this.getSerifFontSelectedIndex()].value)
                .width('100%')
                .height(46)
                .font({ size: 13 })
                .fontColor($r('app.color.text_primary'))
                .selectedOptionFontColor(this.themePrimary)
                .borderRadius(16)
                .attributeModifier(new SelectMaterialModifier())
                .enabled(this.chatSerifFontEnabled && !this.isManuscriptMode())
                .opacity(this.isManuscriptMode() ? 0.45 : 1)
                .onSelect((index: number, _value: string): void => {
                  this.handleChatSerifFontFamilyChanged(index)
                })
            }
            .width('100%')
            .padding(18)
            .alignItems(HorizontalAlign.Start)
            .backgroundColor(Color.Transparent)
            .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: this.getContentMaxWidth() })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({
        left: 16,
        right: 16,
        top: this.getCompactContentTopPadding() + 16,
        bottom: this.getScrollBottomPadding()
      })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
  }

  @Builder
  private MaterialLevelPicker(forCards: boolean) {
    Divider().color(getAppUiState().themeDivider)
    Column({ space: 4 }) {
      Text(forCards ? $r('app.string.card_material_title') : $r('app.string.material_level_title'))
        .font(getSettingsTypography().itemTitle)
        .fontColor(getAppUiState().themeTextPrimary)
      Text(forCards ? $r('app.string.card_material_desc') : $r('app.string.material_level_desc'))
        .font(getSettingsTypography().subtitle)
        .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
        .fontColor($r('app.color.text_caption'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)

    ImmersiveSegmentButton({
      items: forCards ? this.cardMaterialItems : this.navigationMaterialItems,
      selectedIndex: forCards ? CARD_MATERIAL_PRESETS.indexOf(getCardMaterialPreset()) :
        NAVIGATION_MATERIAL_LEVELS.indexOf(getHdsSystemMaterialEffect().materialLevel ?? this.materialLevel),
      onSelectIndex: (index: number): void => { this.selectMaterialLevel(forCards, index) }
    })
      .enabled(this.pendingForceBlur === undefined)
  }

  @Builder
  private MaterialCompatibilitySection() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
        Text($r('app.string.wrapped_material_compatibility_title'))
          .font(getSettingsTypography().sectionTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .width('100%')

        Row({ space: 16 }) {
          Column({ space: 4 }) {
            Text($r('app.string.wrapped_material_force_blur_title'))
              .font(getSettingsTypography().itemTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .width('100%')
            Text($r('app.string.wrapped_material_force_blur_desc'))
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .width('100%')
          }
          .layoutWeight(1)

          Toggle({ type: ToggleType.Switch, isOn: this.forceWrappedMaterialBlur })
            .systemMaterial(createAppImmersiveMaterial())
            .selectedColor(this.themePrimary)
            .switchPointColor(Color.White)
            .enabled(this.pendingForceBlur === undefined)
            .onChange((enabled: boolean) => {
              this.handleWrappedMaterialFallbackChanged(enabled)
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(this.getWrappedMaterialStatus())
          .font(getSettingsTypography().subtitle)
          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .fontColor($r('app.color.text_caption'))
          .width('100%')

        if (!this.forceWrappedMaterialBlur && getArkUiHardwareLevel() !== undefined) {
          this.MaterialLevelPicker(true)
        }
        if (!this.forceWrappedMaterialBlur && supportsHdsNavigationMaterial()) {
          this.MaterialLevelPicker(false)
        }
      }
      .width('100%')
      .padding(18)
      .backgroundColor(Color.Transparent)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
    }
  }

  @Builder
  private MaterialTabContent() {
    Scroll() {
      Row() {
        Column({ space: APPEARANCE_BLOCK_GAP }) {
          this.LivePreviewSection(TAB_INDEX_MATERIAL)
          this.MaterialCompatibilitySection()

          if (this.isManuscriptMode()) {
            Text(pickLocalizedText(
              '手稿模式保留纸面样式；切回普通模式后应用上述材质设置。',
              'Manuscript mode keeps its paper style. These material settings apply in standard mode.'
            ))
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .width('100%')
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: this.getContentMaxWidth() })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({
        left: 16,
        right: 16,
        top: this.getCompactContentTopPadding() + 16,
        bottom: this.getScrollBottomPadding()
      })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
  }

  @Builder
  private DrawnAppearanceTab(index: number) {
    if (index === TAB_INDEX_THEME) {
      this.AppearanceFloatingTab(TAB_INDEX_THEME, $r('sys.symbol.paintbrush_pointed_waveform'),
        $r('app.string.appearance_tab_theme'))
    }
    else if (index === TAB_INDEX_COMPONENTS) {
      this.AppearanceFloatingTab(TAB_INDEX_COMPONENTS, $r('sys.symbol.square_grid_2x2'),
        $r('app.string.appearance_tab_components'))
    }
    else if (index === TAB_INDEX_FONT) {
      this.AppearanceFloatingTab(TAB_INDEX_FONT, $r('sys.symbol.textformat'),
        $r('app.string.appearance_tab_font'))
    }
    else {
      this.AppearanceFloatingTab(TAB_INDEX_MATERIAL, $r('sys.symbol.circle_on_square'),
        $r('app.string.appearance_tab_material'))
    }
  }

  @Builder
  private PageBody() {
    Column() {
      Stack({ alignContent: Alignment.Bottom }) {
        HdsTabs({ barPosition: BarPosition.End, index: this.currentTabIndex, controller: this.appearanceTabsController }) {
          TabContent() {
            this.ThemeTabContent()
          }
          .width('100%')
          .height('100%')
          .tabBar(this.AppearanceFloatingTab(TAB_INDEX_THEME, $r('sys.symbol.paintbrush_pointed_waveform'),
            $r('app.string.appearance_tab_theme')))

          TabContent() {
            this.ComponentsTabContent()
          }
          .width('100%')
          .height('100%')
          .tabBar(this.AppearanceFloatingTab(TAB_INDEX_COMPONENTS, $r('sys.symbol.square_grid_2x2'),
            $r('app.string.appearance_tab_components')))

          TabContent() {
            this.FontTabContent()
          }
          .width('100%')
          .height('100%')
          .tabBar(this.AppearanceFloatingTab(TAB_INDEX_FONT, $r('sys.symbol.textformat'),
            $r('app.string.appearance_tab_font')))

          TabContent() {
            this.MaterialTabContent()
          }
          .width('100%')
          .height('100%')
          .tabBar(this.AppearanceFloatingTab(TAB_INDEX_MATERIAL, $r('sys.symbol.circle_on_square'),
            $r('app.string.appearance_tab_material')))
        }
        .width('100%')
        .height('100%')
        .barMode(BarMode.Fixed)
        .barHeight(shouldUseDrawnNavigation() ? 0 : APPEARANCE_FLOATING_TAB_BAR_HEIGHT)
        .barOverlap(true)
        .barPosition(BarPosition.End)
        .vertical(false)
        .scrollable(true)
        .cachedMaxCount(3, TabsCacheMode.CACHE_BOTH_SIDE)
        .animationDuration(280)
        .barFloatingStyle(shouldUseDrawnNavigation() ? undefined : this.buildAppearanceFloatingStyle())
        .attributeModifier(shouldUseDrawnNavigation() ? new DrawnTabsContentModifier() : new HdsTabsBlurModifier())
        .backgroundColor(Color.Transparent)
        .clip(false)
        .onAppear(() => { this.warmAppearanceTabs() })
        .onDisAppear(() => { this.tabWarmupVersion++ })
        .onContentWillChange((_from: number, to: number): boolean => {
          this.preparePreviewTab(to)
          return true
        })
        .onChange((index: number) => {
          this.preparePreviewTab(index)
          this.currentTabIndex = index
        })
        if (shouldUseDrawnNavigation()) {
          DrawnFloatingTabBar({
            tabCount: 4,
            selectedIndex: this.currentTabIndex,
            barWidth: APPEARANCE_FLOATING_TAB_BAR_WIDTH,
            barHeight: APPEARANCE_FLOATING_TAB_BAR_HEIGHT,
            itemContent: (index: number): void => this.DrawnAppearanceTab(index),
            onSelect: (index: number) => {
              this.currentTabIndex = index
            }
          })
          .margin({ bottom: this.getAppearanceFloatingTabBottomMargin() })
        }
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(Color.Transparent)
    .clip(false)
  }

  @Builder
  private CompactBody() {
    Column() {
      this.PageBody()
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private CompactTitleStackBuilder() {
    SettingsCompactTitleBarContent({
      title: this.compactTitle,
      onBack: this.onCompactBack
    })
  }

  @Builder
  private DetailPaneHeader() {
    Column() {
      Row() {
        Text($r('app.string.settings_appearance'))
          .font(getSettingsTypography().pageTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .layoutWeight(1)
      }
      .width('100%')
      .height(64)
      .padding({ left: 24, right: 24 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(this.themeBackground)
    .border({ width: { bottom: 1 }, color: this.themePrimaryLight })
  }

  build() {
    Column() {
      if (this.isDetailPaneMode()) {
        HdsNavigation() {
          this.CompactBody()
        }
        .width('100%')
        .height('100%')
        .backgroundColor(this.themeBackground)
        .titleBar(this.getCompactTitleBarOptions())
        .titleMode(HdsNavigationTitleMode.MINI)
        .systemBarStyle(
          { statusBarContentColor: getHdsStatusBarContentColor() },
          { statusBarContentColor: getHdsStatusBarContentColor() }
        )
        .hideBackButton(shouldUseDrawnNavigation())
        .hideToolBar(true)
        .mode(NavigationMode.Stack)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
      } else {
        HdsNavigation() {
          this.CompactBody()
        }
        .width('100%')
        .height('100%')
        .backgroundColor(this.themeBackground)
        .titleBar(this.getCompactTitleBarOptions())
        .titleMode(HdsNavigationTitleMode.MINI)
        .systemBarStyle(
          { statusBarContentColor: getHdsStatusBarContentColor() },
          { statusBarContentColor: getHdsStatusBarContentColor() }
        )
        .hideBackButton(shouldUseDrawnNavigation())
        .hideToolBar(true)
        .mode(NavigationMode.Stack)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeBackground)
  }
}

@Entry
@ComponentV2
struct ThemeModeSettingsPage {
  @Param initialTabIndex: number = TAB_INDEX_THEME
  @Param focusMarkdownRenderer: boolean = false

  private handleBack(): void {
    if (themeModeSettingsPathStack !== null && themeModeSettingsPathStack.size() > 0) {
      themeModeSettingsPathStack.pop()
    }
  }

  build() {
    Column() {
      ThemeAppearanceSettingsView({
        compactTitle: $r('app.string.settings_appearance'),
        initialTabIndex: this.initialTabIndex,
        focusMarkdownRenderer: this.focusMarkdownRenderer,
        onCompactBack: () => {
          this.handleBack()
        }
      })
    }
    .width('100%')
    .height('100%')
  }
}

@Builder
export function ThemeModeSettingsPageBuilder(name: string, param: Object) {
  NavDestination() {
    ThemeModeSettingsPage({
      initialTabIndex: param instanceof ThemeModeSettingsRouteParams ? param.initialTabIndex : TAB_INDEX_THEME,
      focusMarkdownRenderer: param instanceof ThemeModeSettingsRouteParams ? param.focusMarkdownRenderer : false
    })
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    themeModeSettingsPathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (themeModeSettingsPathStack !== null && themeModeSettingsPathStack.size() > 0) {
      themeModeSettingsPathStack.pop()
    }
    return true
  })
}
