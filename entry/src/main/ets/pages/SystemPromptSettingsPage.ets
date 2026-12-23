import { curves, KeyboardAvoidMode, SymbolGlyphModifier } from '@kit.ArkUI'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { getSettingsTypography, SETTINGS_SUBTITLE_LINE_HEIGHT } from '../components/settings/SettingsTypography'
import { PromptTemplateEditor, SYSTEM_PROMPT_VARIABLES } from '../components/settings/PromptTemplateEditor'
import { SystemPromptActions } from '../components/settings/PromptEditorButton'
import { getAppPromptLanguage, pickLocalizedText } from '../utils/LocalizedTextUtils'
import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { PreferenceKeys } from '../services/PreferencesService'
import { normalizeSystemPromptTemplate, getDefaultSystemPromptTemplate } from '../utils/SystemPromptTemplateUtils'
import { getSettingsPageContentMaxWidth, getSettingsPageCompactTabsTotalInset } from '../utils/SettingsPageLayoutHelper'
import { showSnackBar, SnackBarDisplayOptions, SnackBarTone } from '../utils/ToastUtil'
import { SettingsPagePresentationMode } from '../config/SettingsDetailPresentation'
import { getAppUiState } from '../state/AppUiState'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import {
  HdsNavigation,
  HdsNavigationMenuItemOptions,
  HdsNavigationTitleBarOptions,
  HdsNavigationTitleMode
} from '@kit.UIDesignKit'
import { DrawnNavigationTitleBuilder } from '../components/DrawnNavigationTitle'
import { SettingsCompactTitleBarContent } from '../components/settings/SettingsCompactPageHeader'
import {
  buildHdsTopNavigationTitleBarOptionsForPage,
  getHdsTopNavigationContentTopPadding,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'

let systemPromptSettingsPathStack: NavPathStack | null = null
let systemPromptBackInterceptor: (() => boolean) | null = null

@Entry
@ComponentV2
struct SystemPromptSettingsPage {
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
  private get materialType(): number {
    return getAppUiState().materialType
  }
  private get materialLevel(): number {
    return getAppUiState().materialLevel
  }

  @Local customSystemPrompt: string = ''
  @Local systemPromptEnabled: boolean = true
  @Local promptLoaded: boolean = false
  @Local isFullScreenEditing: boolean = false

  private preferencesService = ServiceRegistry.preferences()
  private previousKeyboardAvoidMode: KeyboardAvoidMode | undefined = undefined

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  aboutToAppear(): void {
    systemPromptBackInterceptor = (): boolean => this.handleSystemBack()
    try {
      this.previousKeyboardAvoidMode = this.getUIContext().getKeyboardAvoidMode()
      this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)
    } catch (_error) {
    }
    this.loadSystemPrompt()
  }

  aboutToDisappear(): void {
    systemPromptBackInterceptor = null
    if (this.previousKeyboardAvoidMode !== undefined) {
      try {
        this.getUIContext().setKeyboardAvoidMode(this.previousKeyboardAvoidMode)
      } catch (_error) {
      }
      this.previousKeyboardAvoidMode = undefined
    }
  }

  private async loadSystemPrompt(): Promise<void> {
    this.systemPromptEnabled = await this.preferencesService.getBoolean(
      PreferenceKeys.SYSTEM_PROMPT_ENABLED,
      true
    )
    const saved = await this.preferencesService.getString(
      PreferenceKeys.CUSTOM_SYSTEM_PROMPT,
      getDefaultSystemPromptTemplate(getAppPromptLanguage())
    )
    this.customSystemPrompt = normalizeSystemPromptTemplate(saved, getAppPromptLanguage())
    this.promptLoaded = true
  }

  private getContentMaxWidth(): number {
    return getSettingsPageContentMaxWidth(this.layoutSizeClass, this.windowWidthVp, this.settingsDetailPresentationMode,
      this.windowHeightVp)
  }

  private isDetailPaneMode(): boolean {
    return this.settingsDetailPresentationMode === SettingsPagePresentationMode.DETAIL_PANE
  }

  private getContentBottomPadding(): number {
    if (this.isFullScreenEditing) {
      return 12 + getSettingsPageCompactTabsTotalInset(this.px2vp(this.bottomAvoidHeight),
        this.settingsDetailPresentationMode)
    }
    return 16 + getSettingsPageCompactTabsTotalInset(this.px2vp(this.bottomAvoidHeight),
      this.settingsDetailPresentationMode)
  }

  private setFullScreenEditing(enabled: boolean, requestEditorFocus: boolean = false): void {
    if (enabled && !this.systemPromptEnabled) {
      return
    }
    if (!enabled) {
      try {
        this.getUIContext().getFocusController().clearFocus()
      } catch (_error) {
      }
    }
    if (this.isFullScreenEditing !== enabled) {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.32, 0.88) }, (): void => {
        this.isFullScreenEditing = enabled
      })
    }
    if (enabled && requestEditorFocus) {
      try {
        this.getUIContext().getFocusController().requestFocus('system_prompt_editor')
      } catch (_error) {
      }
    }
  }

  private handleSystemBack(): boolean {
    if (this.isFullScreenEditing) {
      this.setFullScreenEditing(false)
      return true
    }
    if (systemPromptSettingsPathStack !== null && systemPromptSettingsPathStack.size() > 0) {
      systemPromptSettingsPathStack.pop()
    }
    return true
  }

  private saveSystemPrompt(exitFullScreen: boolean = false): void {
    const normalizedTemplate = normalizeSystemPromptTemplate(this.customSystemPrompt, getAppPromptLanguage())
    this.customSystemPrompt = normalizedTemplate
    this.preferencesService.setString(PreferenceKeys.CUSTOM_SYSTEM_PROMPT, normalizedTemplate).then((): void => {
      if (exitFullScreen && this.isFullScreenEditing) {
        this.setFullScreenEditing(false)
      }
      const options = new SnackBarDisplayOptions()
      options.message = $r('app.string.system_prompt_saved')
      options.tone = SnackBarTone.SUCCESS
      showSnackBar(this.getUIContext(), options)
    }).catch((error: Error): void => {
      console.error('SystemPromptSettingsPage', `Failed to save system prompt: ${JSON.stringify(error)}`)
    })
  }

  private resetSystemPrompt(): void {
    this.customSystemPrompt = getDefaultSystemPromptTemplate(getAppPromptLanguage())
  }

  private handleBack(): void {
    if (this.isFullScreenEditing) {
      this.setFullScreenEditing(false)
      return
    }
    if (systemPromptSettingsPathStack !== null && systemPromptSettingsPathStack.size() > 0) {
      systemPromptSettingsPathStack.pop()
    }
  }

  private getCompactContentTopPadding(): number {
    return getHdsTopNavigationContentTopPadding(this.px2vp(this.topAvoidHeight), this.windowWidthVp,
      this.windowHeightVp)
  }

  private buildTitleBarMenuItems(): Array<HdsNavigationMenuItemOptions> {
    if (this.isFullScreenEditing) {
      const collapseIcon = new SymbolGlyphModifier($r('sys.symbol.arrow_down_right_and_arrow_up_left'))
      collapseIcon.fontSize(20)
      collapseIcon.fontColor([$r('sys.color.icon_primary')])
      const saveIcon = new SymbolGlyphModifier($r('sys.symbol.checkmark'))
      saveIcon.fontSize(20)
      saveIcon.fontColor([this.themePrimary])
      return [
        {
          content: {
            label: pickLocalizedText('退出全屏', 'Exit full screen'),
            icon: collapseIcon,
            action: (): void => {
              this.setFullScreenEditing(false)
            }
          }
        },
        {
          content: {
            label: $r('app.string.save'),
            icon: saveIcon,
            action: (): void => {
              this.saveSystemPrompt(true)
            }
          }
        }
      ]
    }
    if (!this.systemPromptEnabled) {
      return []
    }
    const expandIcon = new SymbolGlyphModifier($r('sys.symbol.arrow_up_left_and_arrow_down_right'))
    expandIcon.fontSize(20)
    expandIcon.fontColor([$r('sys.color.icon_primary')])
    return [
      {
        content: {
          label: pickLocalizedText('全屏编辑', 'Full screen'),
          icon: expandIcon,
          action: (): void => {
            this.setFullScreenEditing(true, true)
          }
        }
      }
    ]
  }

  private getCompactTitleBarOptions(): HdsNavigationTitleBarOptions {
    const menuItems = this.buildTitleBarMenuItems()
    return buildHdsTopNavigationTitleBarOptionsForPage(
      this.materialType,
      this.materialLevel,
      this.windowWidthVp,
      this.windowHeightVp,
      (): void => this.CompactTitleStackBuilder(),
      shouldUseDrawnNavigation() ? [] : menuItems,
      this
    )
  }

  @Builder
  private PageContent() {
    Row() {
      Column({ space: this.isFullScreenEditing ? 0 : 12 }) {
        if (!this.isDetailPaneMode()) {
          Blank()
            .width('100%')
            .height(this.getCompactContentTopPadding())
        }

        if (!this.isFullScreenEditing) {
          Text($r('app.string.system_prompt_hint'))
            .font(getSettingsTypography().subtitle)
            .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
            .fontColor($r('app.color.text_caption'))
            .textAlign(TextAlign.Start)
            .width('100%')

          Row({ space: 12 }) {
            Text($r('app.string.system_prompt_enabled_label'))
              .font(getSettingsTypography().itemTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .textAlign(TextAlign.Start)
              .layoutWeight(1)

            Toggle({ type: ToggleType.Switch, isOn: this.systemPromptEnabled })
              .accessibilityText($r('app.string.system_prompt_enabled_label'))
              .selectedColor(this.themePrimary)
              .switchPointColor(Color.White)
              .systemMaterial(createAppImmersiveMaterial())
              .onChange((isOn: boolean) => {
                this.systemPromptEnabled = isOn
                if (!isOn && this.isFullScreenEditing) {
                  this.setFullScreenEditing(false)
                }
                this.preferencesService.setBoolean(PreferenceKeys.SYSTEM_PROMPT_ENABLED, isOn)
              })
          }
          .width('100%')
        }

        PromptTemplateEditor({
          editorId: 'system_prompt_editor',
          text: this.customSystemPrompt,
          variables: SYSTEM_PROMPT_VARIABLES,
          placeholder: $r('app.string.system_prompt_placeholder'),
          editable: this.systemPromptEnabled,
          cornerRadius: 20,
          compactVariables: this.isFullScreenEditing,
          onTextChange: (value: string): void => { this.customSystemPrompt = value },
          onFocusChange: (focused: boolean): void => {
            if (focused && this.systemPromptEnabled && !this.isFullScreenEditing) {
              this.setFullScreenEditing(true)
            }
          }
        })
          .layoutWeight(1)

        if (!this.isFullScreenEditing) {
          SystemPromptActions({
            onReset: () => this.resetSystemPrompt(),
            onSave: () => this.saveSystemPrompt()
          })
        }
      }
      .width('100%')
      .height('100%')
      .layoutWeight(1)
      .constraintSize({ maxWidth: this.getContentMaxWidth() })
      .alignItems(HorizontalAlign.Start)
      .clip(false)
      .enabled(this.promptLoaded)
    }
    .width('100%')
    .height(this.isDetailPaneMode() ? undefined : '100%')
    .layoutWeight(this.isDetailPaneMode() ? 1 : 0)
    .justifyContent(FlexAlign.Start)
    .alignItems(VerticalAlign.Top)
    .padding({ left: 16, right: 16, bottom: this.getContentBottomPadding() })
  }

  @Builder
  private DetailPaneHeader() {
    Column() {
      Row() {
        Text($r('app.string.system_prompt_edit_title'))
          .font(getSettingsTypography().pageTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .textAlign(TextAlign.Start)
          .layoutWeight(1)
      }
      .width('100%')
      .height(64)
      .padding({ left: 24, right: 24 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(getAppUiState().themeBackground)
    .border({ width: { bottom: 1 }, color: getAppUiState().themePrimaryLight })
  }

  @Builder
  private CompactTitleContentBuilder() {
    SettingsCompactTitleBarContent({
      title: $r('app.string.system_prompt_edit_title'),
      titleEndInset: this.isFullScreenEditing ? 112 : (this.systemPromptEnabled ? 64 : 16),
      onBack: () => {
        this.handleBack()
      }
    })
  }

  @Builder
  private CompactTitleStackBuilder() {
    if (shouldUseDrawnNavigation()) {
      DrawnNavigationTitleBuilder(
        (): void => this.CompactTitleContentBuilder(),
        this.buildTitleBarMenuItems(),
        16
      )
    } else {
      this.CompactTitleContentBuilder()
    }
  }

  build() {
    Column() {
      if (this.isDetailPaneMode()) {
        HdsNavigation() {
          Column() {
            Blank()
              .width('100%')
              .height(this.getCompactContentTopPadding())

            this.PageContent()
          }
          .width('100%')
          .height('100%')
        }
        .width('100%')
        .height('100%')
        .backgroundColor(getAppPageBackgroundColor())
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
          this.PageContent()
        }
        .width('100%')
        .height('100%')
        .backgroundColor(getAppPageBackgroundColor())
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
    .backgroundColor(getAppPageBackgroundColor())
  }
}

@Builder
export function SystemPromptSettingsPageBuilder(name: string, param: Object) {
  NavDestination() {
    Stack() {
      AppThemeBackgroundLayer()
      SystemPromptSettingsPage()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    systemPromptSettingsPathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (systemPromptBackInterceptor !== null) {
      return systemPromptBackInterceptor()
    }
    if (systemPromptSettingsPathStack !== null && systemPromptSettingsPathStack.size() > 0) {
      systemPromptSettingsPathStack.pop()
    }
    return true
  })
}
