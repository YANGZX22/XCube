import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { AdaptiveBindSheetSize, withAdaptiveSheetOptions } from '../utils/AdaptiveSheetOptions'
import { getSettingsTypography, SETTINGS_HEADING_CONTENT_GAP, SETTINGS_SUBTITLE_LINE_HEIGHT } from '../components/settings/SettingsTypography'
import { ImmersiveFieldSurface } from '../components/ImmersiveFieldSurface'
import { AssistantGreetingNameField } from '../components/AssistantGreetingNameField'
import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import { getStaticSheetMaterial, shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'
import { Assistant, DEFAULT_ASSISTANT_ID } from '../models/AssistantModels'
import { ModelProvider } from '../models/ChatModels'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { AssistantService } from '../services/AssistantService'
import { ProviderViewModel } from '../viewmodels/ProviderViewModel'
import { ModelSelectorContent } from '../components/ModelSelector'
import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode } from '@kit.UIDesignKit'
import { SettingsCompactTitleBarContent } from '../components/settings/SettingsCompactPageHeader'
import { SettingsPagePresentationMode } from '../config/SettingsDetailPresentation'
import {
  AssistantAvatarView,
  buildAssistantModelAvatarValue,
  isModelAssistantAvatar,
  normalizeAssistantAvatarValue,
  refreshAssistantAvatarCache
} from '../components/AssistantAvatar'
import { AssistantAvatarEditorSheet } from '../components/AssistantAvatarEditorSheet'
import { getSettingsPageContentMaxWidth, getSettingsPageCompactTabsTotalInset } from '../utils/SettingsPageLayoutHelper'
import { showSnackBar, SnackBarDisplayOptions, SnackBarTone } from '../utils/ToastUtil'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { getAppUiState, observeAppUiState } from '../state/AppUiState'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import { TRANSPARENT_BG_COLOR } from '../utils/IconGeneratorUtils'
import { DEFAULT_PRIMARY_COLOR } from '../config/ThemeDefaults'
import {
  buildHdsTopNavigationTitleBarOptionsForPage,
  getHdsTopNavigationContentTopPadding,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'
import { HdsSheetContainer } from '../components/HdsSheetContainer'

let assistantManagePathStack: NavPathStack | null = null

class AssistantManageRouteParams {
  action: string = ''
}

function resolveAssistantManageRouteParams(param: Object | null | undefined): AssistantManageRouteParams {
  if (param === null || param === undefined) {
    return new AssistantManageRouteParams()
  }
  return param as AssistantManageRouteParams
}

@Entry
@ComponentV2
struct AssistantManagePage {
  @Param initialAction: string = ''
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

  @Computed
  get assistantAvatarRefreshAt(): number {
    return getAppUiState().assistantAvatarRefreshAt
  }

  @Monitor('assistantAvatarRefreshAt')
  onAssistantAvatarRefreshMonitor(): void {
    if (this.assistantAvatarRefreshAt > 0 && this.assistantAvatarRefreshAt !== this.handledAssistantAvatarRefreshAt) {
      this.handledAssistantAvatarRefreshAt = this.assistantAvatarRefreshAt
      this.bumpAssistantAvatarRenderTick()
    }
  }

  @Local assistants: Assistant[] = []
  @Local providers: ModelProvider[] = []
  @Local editorVisible: boolean = false
  @Local editingAssistantId: string = ''
  @Local editingCreatedAt: number = 0
  @Local editingSortOrder: number = 0
  @Local editingIsDefault: boolean = false
  @Local formName: string = ''
  @Local formGreetingName: string = ''
  @Local formAvatarSymbol: string = 'AI'
  @Local formColor: string = DEFAULT_PRIMARY_COLOR
  @Local formSystemPrompt: string = ''
  @Local formDefaultProviderId: string = ''
  @Local formDefaultModelId: string = ''
  @Local formDefaultModelName: string = ''
  @Local formTemperatureEnabled: boolean = false
  @Local formTemperature: number = 0.7
  @Local showModelSheet: boolean = false
  @Local showAvatarEditorSheet: boolean = false
  @Local assistantAvatarRenderTick: number = 0
  @Local consumedInitialAction: boolean = false

  private assistantService: AssistantService = ServiceRegistry.assistant()
  private providerViewModel: ProviderViewModel = ServiceRegistry.provider()
  private assistantAvatarObserverDisposer: (() => void) | null = null
  private handledAssistantAvatarRefreshAt: number = 0
  private assistantLoadSeq: number = 0
  private compactScroller: Scroller = new Scroller()

  aboutToAppear(): void {
    this.registerAssistantAvatarObserver()
    this.loadData()
  }

  aboutToDisappear(): void {
    if (this.assistantAvatarObserverDisposer !== null) {
      this.assistantAvatarObserverDisposer()
      this.assistantAvatarObserverDisposer = null
    }
  }

  private registerAssistantAvatarObserver(): void {
    if (this.assistantAvatarObserverDisposer === null) {
      this.assistantAvatarObserverDisposer = observeAppUiState(AppStorageKeys.ASSISTANT_AVATAR_REFRESH_AT, (): void => {
        this.onAssistantAvatarRefreshMonitor()
      })
    }
  }

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  private isDetailPaneMode(): boolean {
    return this.settingsDetailPresentationMode === SettingsPagePresentationMode.DETAIL_PANE
  }

  private getContentMaxWidth(): number {
    return getSettingsPageContentMaxWidth(this.layoutSizeClass, this.windowWidthVp, this.settingsDetailPresentationMode,
      this.windowHeightVp)
  }

  private getContentBottomPadding(): number {
    return 24 + getSettingsPageCompactTabsTotalInset(this.px2vp(this.bottomAvoidHeight),
      this.settingsDetailPresentationMode)
  }

  private showPageSnack(message: string | Resource, tone: SnackBarTone = SnackBarTone.DEFAULT): void {
    const options = new SnackBarDisplayOptions()
    options.message = message
    options.tone = tone
    showSnackBar(this.getUIContext(), options)
  }

  private handleBack(): void {
    if (assistantManagePathStack !== null && assistantManagePathStack.size() > 0) {
      assistantManagePathStack.pop()
    }
  }

  private getCompactContentTopPadding(): number {
    return getHdsTopNavigationContentTopPadding(this.px2vp(this.topAvoidHeight), this.windowWidthVp,
      this.windowHeightVp)
  }

  private getCompactTitleBarOptions(): HdsNavigationTitleBarOptions {
    return buildHdsTopNavigationTitleBarOptionsForPage(this.materialType, this.materialLevel, this.windowWidthVp, this.windowHeightVp, (): void => this.CompactTitleStackBuilder(), [], this)
  }

  private async loadData(): Promise<void> {
    const seq = this.assistantLoadSeq + 1
    this.assistantLoadSeq = seq
    this.providers = await this.providerViewModel.loadProviders()
    const assistants = await this.assistantService.getAllAssistants()
    if (seq !== this.assistantLoadSeq) {
      return
    }
    this.assistants = assistants
    this.bumpAssistantAvatarRenderTick()
    if (!this.consumedInitialAction && this.initialAction === 'new') {
      this.consumedInitialAction = true
      this.startNewAssistant()
      return
    }
    if (!this.editorVisible && this.assistants.length > 0) {
      this.selectAssistant(this.assistants[0])
    }
  }

  private selectAssistant(assistant: Assistant): void {
    this.editorVisible = true
    this.editingAssistantId = assistant.id
    this.editingCreatedAt = assistant.createdAt
    this.editingSortOrder = assistant.sortOrder
    this.editingIsDefault = assistant.id === DEFAULT_ASSISTANT_ID || assistant.isDefault
    this.formName = assistant.name
    this.formGreetingName = assistant.greetingName
    this.formAvatarSymbol = this.normalizeAvatarSymbol(assistant.avatarSymbol)
    this.formColor = assistant.color !== '' ? assistant.color : DEFAULT_PRIMARY_COLOR
    this.formSystemPrompt = assistant.systemPrompt
    this.formDefaultProviderId = assistant.defaultProviderId
    this.formDefaultModelId = assistant.defaultModelId
    this.formDefaultModelName = assistant.defaultModelName
    this.formTemperatureEnabled = assistant.temperatureEnabled
    this.formTemperature = assistant.temperature
  }

  private startNewAssistant(): void {
    this.editorVisible = true
    this.editingAssistantId = ''
    this.editingCreatedAt = 0
    this.editingSortOrder = 0
    this.editingIsDefault = false
    this.formName = ''
    this.formGreetingName = ''
    this.formAvatarSymbol = 'AI'
    this.formColor = DEFAULT_PRIMARY_COLOR
    this.formSystemPrompt = ''
    this.formDefaultProviderId = ''
    this.formDefaultModelId = ''
    this.formDefaultModelName = ''
    this.formTemperatureEnabled = false
    this.formTemperature = 0.7
  }

  private patchAssistantInMemory(assistant: Assistant): void {
    const nextAssistants: Assistant[] = []
    let replaced = false
    for (let i = 0; i < this.assistants.length; i++) {
      if (this.assistants[i].id === assistant.id) {
        nextAssistants.push(assistant)
        replaced = true
      } else {
        nextAssistants.push(this.assistants[i])
      }
    }
    if (replaced) {
      this.assistants = nextAssistants
      this.bumpAssistantAvatarRenderTick()
      return
    }
    nextAssistants.push(assistant)
    this.assistants = nextAssistants
    this.bumpAssistantAvatarRenderTick()
  }

  private buildAssistantAvatarStateKey(assistants: Assistant[]): string {
    const parts: string[] = []
    for (let i = 0; i < assistants.length; i++) {
      parts.push(`${assistants[i].id}:${assistants[i].avatarSymbol}:${assistants[i].color}`)
    }
    return parts.join('|')
  }

  private getAssistantRenderKey(assistant: Assistant): string {
    return `${assistant.id}:${assistant.name}:${assistant.greetingName}:${assistant.avatarSymbol}:${assistant.color}:` +
      `${assistant.defaultProviderId}:${assistant.defaultModelId}:${assistant.defaultModelName}:` +
      `${assistant.systemPrompt}:${assistant.temperatureEnabled ? '1' : '0'}:${assistant.temperature}:` +
      `${assistant.isDefault ? '1' : '0'}:${assistant.sortOrder}:${this.assistantAvatarRenderTick}`
  }

  private getAssistantAvatarRenderKey(symbol: string, color: string, size: number, radius: number,
    fontSize: number, providerId: string = '', modelId: string = '', modelName: string = ''): string {
    return `${symbol}:${color}:${size}:${radius}:${fontSize}:${providerId}:${modelId}:${modelName}:` +
      `${this.assistantAvatarRenderTick}`
  }

  private bumpAssistantAvatarRenderTick(): void {
    this.assistantAvatarRenderTick += 1
  }

  private getDefaultModelText(): ResourceStr {
    return this.formDefaultModelName !== '' ? this.formDefaultModelName : $r('app.string.assistant_model_follow_global')
  }

  private getAssistantDefaultModelText(assistant: Assistant): ResourceStr {
    return assistant.defaultModelName !== '' ? assistant.defaultModelName : $r('app.string.assistant_model_follow_global')
  }

  private getAssistantAccentColor(assistant: Assistant): string {
    return assistant.color !== '' && assistant.color !== TRANSPARENT_BG_COLOR ? assistant.color : this.themePrimary
  }

  private getAssistantAvatarColor(assistant: Assistant): string {
    return assistant.color !== '' ? assistant.color : this.themePrimary
  }

  private getCurrentFormAccentColor(): string {
    return this.formColor !== '' && this.formColor !== TRANSPARENT_BG_COLOR ? this.formColor : this.themePrimary
  }

  private getCurrentFormAvatarColor(): string {
    return this.formColor !== '' ? this.formColor : this.themePrimary
  }

  private normalizeAvatarSymbol(value: string): string {
    return normalizeAssistantAvatarValue(value)
  }

  private setFormAvatarSymbol(value: string): void {
    this.formAvatarSymbol = this.normalizeAvatarSymbol(value)
    this.bumpAssistantAvatarRenderTick()
    refreshAssistantAvatarCache(this.formAvatarSymbol)
  }

  private setFormAvatarColor(value: string): void {
    this.formColor = value !== '' ? value : this.themePrimary
    this.bumpAssistantAvatarRenderTick()
  }

  private getAssistantPromptStateText(assistant: Assistant): ResourceStr {
    return assistant.systemPrompt.trim() !== '' ? $r('app.string.assistant_prompt_configured') :
      $r('app.string.assistant_prompt_empty')
  }

  private getAssistantTemperatureText(assistant: Assistant): ResourceStr {
    return assistant.temperatureEnabled ? assistant.temperature.toFixed(1) : $r('app.string.assistant_temperature_global')
  }

  private getFormPromptStateText(): ResourceStr {
    return this.formSystemPrompt.trim() !== '' ? $r('app.string.assistant_prompt_configured') :
      $r('app.string.assistant_prompt_empty')
  }

  private getFormTemperatureText(): ResourceStr {
    return this.formTemperatureEnabled ? this.formTemperature.toFixed(1) : $r('app.string.assistant_temperature_global')
  }

  private clearDefaultModel(): void {
    this.formDefaultProviderId = ''
    this.formDefaultModelId = ''
    this.formDefaultModelName = ''
    if (isModelAssistantAvatar(this.formAvatarSymbol)) {
      this.formAvatarSymbol = buildAssistantModelAvatarValue('', '')
      this.bumpAssistantAvatarRenderTick()
    }
  }

  private async saveCurrentAssistant(): Promise<void> {
    const name = this.formName.trim()
    if (name === '') {
      this.showPageSnack($r('app.string.assistant_name_required'), SnackBarTone.ERROR)
      return
    }

    const assistant = new Assistant(this.editingAssistantId, name)
    assistant.avatarSymbol = isModelAssistantAvatar(this.formAvatarSymbol) ?
      buildAssistantModelAvatarValue(this.formDefaultProviderId, this.formDefaultModelId) :
      this.normalizeAvatarSymbol(this.formAvatarSymbol)
    assistant.color = this.formColor
    assistant.systemPrompt = this.formSystemPrompt.trim()
    assistant.greetingName = this.formGreetingName.trim()
    assistant.defaultProviderId = this.formDefaultProviderId
    assistant.defaultModelId = this.formDefaultModelId
    assistant.defaultModelName = this.formDefaultModelName
    assistant.temperatureEnabled = this.formTemperatureEnabled
    assistant.temperature = this.formTemperature
    assistant.createdAt = this.editingCreatedAt
    assistant.sortOrder = this.editingSortOrder
    assistant.isDefault = this.editingIsDefault

    if (assistant.id === '') {
      await this.assistantService.createAssistant(assistant)
    } else {
      await this.assistantService.saveAssistant(assistant)
    }
    this.assistantLoadSeq = this.assistantLoadSeq + 1
    this.patchAssistantInMemory(assistant)
    await this.loadData()
    const savedAssistant = this.assistants.find((item: Assistant) => item.id === assistant.id)
    this.selectAssistant(savedAssistant !== undefined ? savedAssistant : assistant)
    this.showPageSnack($r('app.string.assistant_saved'), SnackBarTone.SUCCESS)
  }

  private async deleteAssistantNow(assistant: Assistant): Promise<void> {
    const deleted = await this.assistantService.deleteAssistant(assistant.id)
    if (!deleted) {
      this.showPageSnack($r('app.string.assistant_delete_failed'), SnackBarTone.ERROR)
      return
    }
    await this.loadData()
    if (this.assistants.length > 0) {
      this.selectAssistant(this.assistants[0])
    } else {
      this.editorVisible = false
    }
    this.showPageSnack($r('app.string.assistant_deleted'), SnackBarTone.SUCCESS)
  }

  private async deleteAssistant(assistant: Assistant): Promise<void> {
    if (assistant.id === DEFAULT_ASSISTANT_ID || assistant.isDefault) {
      return
    }
    const sessionCount = await this.assistantService.getAssistantSessionCount(assistant.id)
    if (sessionCount <= 0) {
      await this.deleteAssistantNow(assistant)
      return
    }
    this.getUIContext().showAlertDialog({
      systemMaterial: createAppImmersiveMaterial(),
      title: $r('app.string.assistant_delete_with_chats_title'),
      message: $r('app.string.assistant_delete_with_chats_message'),
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: $r('app.color.status_error'),
        action: async () => {
          await this.deleteAssistantNow(assistant)
        }
      }
    })
  }

  private selectDefaultModel(providerId: string, modelId: string, modelName: string): void {
    this.formDefaultProviderId = providerId
    this.formDefaultModelId = modelId
    this.formDefaultModelName = modelName !== '' ? modelName : modelId
    if (isModelAssistantAvatar(this.formAvatarSymbol)) {
      this.formAvatarSymbol = buildAssistantModelAvatarValue(providerId, modelId)
      this.bumpAssistantAvatarRenderTick()
    }
    this.showModelSheet = false
  }

  @Builder
  private DetailPaneHeader() {
    Column() {
      Row() {
        Text($r('app.string.assistant_manage_title'))
          .font(getSettingsTypography().pageTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .layoutWeight(1)

        Button() {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(18)
            .fontColor([Color.White])
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .backgroundColor(this.themePrimary)
        .onClick(() => {
          this.startNewAssistant()
        })
      }
      .width('100%')
      .height(64)
      .padding({ left: 24, right: 24 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(getAppUiState().themeBackground)
    .border({ width: { bottom: 1 }, color: getAppUiState().isDarkMode ? '#1EFFFFFF' : '#12000000' })
  }

  @Builder
  private PageContent() {
    Scroll(this.compactScroller) {
      Row() {
        Column({ space: 16 }) {
          if (!this.isDetailPaneMode()) {
            Blank()
              .width('100%')
              .height(this.getCompactContentTopPadding())
          }

          if (!this.isDetailPaneMode()) {
            Column() {
              Row() {
                Text($r('app.string.assistant_manage_title'))
                  .font(getSettingsTypography().pageTitle)
                  .fontColor(getAppUiState().themeTextPrimary)
                  .layoutWeight(1)

                Button() {
                  SymbolGlyph($r('sys.symbol.plus'))
                    .fontSize(18)
                    .fontColor([Color.White])
                }
                .width(36)
                .height(36)
                .borderRadius(18)
                .backgroundColor(this.themePrimary)
                .onClick(() => {
                  this.startNewAssistant()
                })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }

          this.AssistantListCard()
          if (this.editorVisible) {
            this.AssistantEditorCard()
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: this.getContentMaxWidth() })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ left: 16, right: 16, bottom: this.getContentBottomPadding() })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  private CompactTitleStackBuilder() {
    SettingsCompactTitleBarContent({
      title: $r('app.string.assistant_manage_title'),
      onBack: () => {
        this.handleBack()
      }
    })
  }

  @Builder
  private AssistantListCard() {
    Column({ space: 10 }) {
      ForEach(this.assistants, (assistant: Assistant) => {
        this.AssistantRow(assistant)
      }, (assistant: Assistant) => this.getAssistantRenderKey(assistant))
    }
    .width('100%')
  }

  @Builder
  private AssistantRow(assistant: Assistant) {
    Column() {
      this.AssistantRowContent(assistant)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(getAppUiState().themeSurface)
    .borderRadius(16)
    .border({
      width: assistant.id === this.editingAssistantId ? 1.5 : 1,
      color: assistant.id === this.editingAssistantId ? this.themePrimary :
        (getAppUiState().isDarkMode ? '#22FFFFFF' : '#14000000')
    })
    .onClick(() => {
      this.selectAssistant(assistant)
    })
  }

  @Builder
  private AssistantRowContent(assistant: Assistant) {
    Column({ space: 10 }) {
      Row({ space: 12 }) {
        this.AssistantAvatarBadge(assistant.avatarSymbol, this.getAssistantAvatarColor(assistant), 44, 14, 22,
          assistant.defaultProviderId, assistant.defaultModelId, assistant.defaultModelName)

        Column({ space: 5 }) {
          Row({ space: 7 }) {
            Text(assistant.name)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(getAppUiState().themeTextPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: '72%' })

            Text(assistant.isDefault ? $r('app.string.assistant_default_badge') :
              $r('app.string.assistant_custom_badge'))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(assistant.isDefault ? this.themePrimary : getAppUiState().themeTextSecondary)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .backgroundColor(assistant.isDefault ? getAppUiState().themePrimaryLight :
                (getAppUiState().isDarkMode ? '#14FFFFFF' : '#0A000000'))
              .borderRadius(9)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.AI_model'))
              .fontSize(12)
              .fontColor([this.themePrimary])
            Text(this.getAssistantDefaultModelText(assistant))
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(getAppUiState().themeTextSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (assistant.id === this.editingAssistantId) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .fontSize(20)
            .fontColor([this.themePrimary])
        }

        if (assistant.id !== DEFAULT_ASSISTANT_ID && !assistant.isDefault) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.trash'))
              .fontSize(16)
              .fontColor([$r('app.color.status_error')])
          }
          .width(34)
          .height(34)
          .backgroundColor(getAppUiState().isDarkMode ? '#18FFFFFF' : '#0A000000')
          .onClick(() => {
            this.deleteAssistant(assistant)
          })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (assistant.systemPrompt.trim() !== '') {
        Stack({ alignContent: Alignment.TopStart }) {
          Column() {
            Row()
              .width(3)
              .height('100%')
              .borderRadius(1.5)
              .backgroundColor(this.getAssistantAccentColor(assistant))
          }
          .height(LayoutPolicy.matchParent)
          .padding({ left: 10, top: 8, bottom: 8 })
          .hitTestBehavior(HitTestMode.None)

          Text(assistant.systemPrompt.trim())
            .fontSize(13)
            .lineHeight(18)
            .fontColor(getAppUiState().themeTextSecondary)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .padding({ left: 20, right: 12, top: 7, bottom: 7 })
        }
        .width('100%')
        .height(LayoutPolicy.wrapContent)
        .borderRadius(10)
        .backgroundColor(getAppUiState().isDarkMode ? '#10FFFFFF' : '#06000000')
      }

      if (assistant.temperatureEnabled) {
        Row({ space: 6 }) {
          Row({ space: 3 }) {
            Text($r('app.string.assistant_temperature_override'))
              .fontSize(11)
              .fontColor(this.themePrimary)
            Text(assistant.temperature.toFixed(1))
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.themePrimary)
              .fontFeature('tnum')
          }
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(8)
          .backgroundColor(getAppUiState().themePrimaryLight)
        }
        .width('100%')
      }
    }
    .width('100%')
  }

  @Builder
  private AssistantEditorCard() {
    Column({ space: 14 }) {
      this.AssistantEditorPreview()

      this.NameAvatarRow()

      AssistantGreetingNameField({
        value: this.formGreetingName,
        onChange: (name: string): void => { this.formGreetingName = name }
      })

      Text($r('app.string.assistant_prompt'))
        .font(getSettingsTypography().fieldLabel)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')

      ImmersiveFieldSurface({ cornerRadius: 16 }) {
        TextArea({ text: this.formSystemPrompt, placeholder: $r('app.string.assistant_prompt_placeholder') })
          .width('100%')
          .backgroundColor(Color.Transparent)
          .height(150)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .borderRadius(16)
          .padding(14)
          .onChange((value: string) => {
            this.formSystemPrompt = value
          })
      }

      this.DefaultModelRow()
      this.TemperatureRow()

      Row({ space: 12 }) {
        Button($r('app.string.save'))
          .layoutWeight(1)
          .height(44)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(this.themePrimary)
          .borderRadius(22)
          .onClick(() => {
            this.saveCurrentAssistant()
          })

        if (!this.editingIsDefault && this.editingAssistantId !== '') {
          Button($r('app.string.delete'))
            .layoutWeight(1)
            .height(44)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.status_error'))
            .backgroundColor(getAppUiState().themeBackground)
            .borderRadius(22)
            .onClick(() => {
              const assistant = this.assistants.find((item: Assistant) => item.id === this.editingAssistantId)
              if (assistant !== undefined) {
                this.deleteAssistant(assistant)
              }
            })
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(getAppUiState().themeSurface)
    .borderRadius(20)
    .border({ width: 1, color: getAppUiState().isDarkMode ? '#22FFFFFF' : '#14000000' })
  }

  @Builder
  private AssistantEditorPreview() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        this.FormAssistantAvatarBadge(52, 18, 28)

        Column({ space: 5 }) {
          Row({ space: 6 }) {
            this.AssistantEditorStatusBadge(this.editingAssistantId === '' ? $r('app.string.new_assistant') :
              $r('app.string.edit_assistant'))

            Text(this.editingIsDefault ? $r('app.string.assistant_default_badge') :
              $r('app.string.assistant_custom_badge'))
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
              .height(22)
              .padding({ left: 8, right: 8 })
              .backgroundColor(getAppUiState().themeBackground)
              .borderRadius(11)
          }
          .width('100%')

          Text(this.formName.trim() !== '' ? this.formName.trim() : $r('app.string.assistant_name_placeholder'))
            .font(getSettingsTypography().sectionTitle)
            .fontColor(getAppUiState().themeTextPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        this.AssistantEditorMetric($r('app.string.assistant_model_label'), this.getDefaultModelText())
        this.AssistantEditorMetric($r('app.string.assistant_prompt_label'), this.getFormPromptStateText())
      }
      .width('100%')

      Row({ space: 8 }) {
        this.AssistantEditorMetric($r('app.string.assistant_temperature_override'), this.getFormTemperatureText())
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor(getAppUiState().themeBackground)
    .borderRadius(16)
  }

  @Builder
  private AssistantEditorMetric(label: ResourceStr, value: ResourceStr) {
    Column({ space: 3 }) {
      Text(value)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Text(label)
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .layoutWeight(1)
    .height(50)
    .padding({ left: 12, right: 12 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(getAppUiState().themeSurface)
    .borderRadius(12)
  }

  @Builder
  private AssistantEditorStatusBadge(label: ResourceStr) {
    Row({ space: 5 }) {
      Circle()
        .width(6)
        .height(6)
        .fill(this.getCurrentFormAccentColor())
      Text(label)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .height(22)
    .padding({ left: 8, right: 8 })
    .backgroundColor(getAppUiState().themeBackground)
    .borderRadius(11)
    .border({ width: 1, color: getAppUiState().isDarkMode ? '#22FFFFFF' : '#14000000' })
  }

  @Builder
  private AssistantAvatarBadge(symbol: string, color: string, size: number, radius: number, fontSize: number,
    modelProviderId: string = '', modelId: string = '', modelName: string = '') {
    Stack() {
      ForEach([this.getAssistantAvatarRenderKey(symbol, color, size, radius, fontSize, modelProviderId, modelId,
        modelName)], (_renderKey: string) => {
        AssistantAvatarView({
          value: symbol,
          color: color,
          avatarSize: size,
          radius: radius,
          fontSize: fontSize,
          cacheKey: this.assistantAvatarRenderTick,
          modelProviderId: modelProviderId,
          modelId: modelId,
          modelName: modelName
        })
      }, (renderKey: string) => renderKey)
    }
    .width(size)
    .height(size)
  }

  @Builder
  private FormAssistantAvatarBadge(size: number, radius: number, fontSize: number) {
    Stack() {
      ForEach([this.getAssistantAvatarRenderKey(this.formAvatarSymbol, this.getCurrentFormAvatarColor(), size, radius,
        fontSize, this.formDefaultProviderId, this.formDefaultModelId, this.formDefaultModelName)], (_renderKey: string) => {
        AssistantAvatarView({
          value: this.formAvatarSymbol,
          color: this.getCurrentFormAvatarColor(),
          avatarSize: size,
          radius: radius,
          fontSize: fontSize,
          cacheKey: this.assistantAvatarRenderTick,
          modelProviderId: this.formDefaultProviderId,
          modelId: this.formDefaultModelId,
          modelName: this.formDefaultModelName
        })
      }, (renderKey: string) => renderKey)
    }
    .width(size)
    .height(size)
  }

  @Builder
  private NameAvatarRow() {
    Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
      Text($r('app.string.assistant_name'))
        .font(getSettingsTypography().fieldLabel)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')

      Row({ space: 12 }) {
        ImmersiveFieldSurface({ cornerRadius: 18, layoutWeightValue: 1 }) {
          TextInput({ text: this.formName, placeholder: $r('app.string.assistant_name_placeholder') })
            .width('100%')
            .backgroundColor(Color.Transparent)
            .height(52)
            .fontSize(15)
            .fontColor($r('app.color.text_primary'))
            .placeholderColor($r('app.color.text_tertiary'))
            .borderRadius(18)
            .padding({ left: 14, right: 14 })
            .onChange((text: string) => {
              this.formName = text
            })
        }

        Stack({ alignContent: Alignment.BottomEnd }) {
          this.FormAssistantAvatarBadge(60, 20, 34)

          Row() {
            SymbolGlyph($r('sys.symbol.camera'))
              .fontSize(11)
              .fontColor([Color.White])
          }
          .width(22)
          .height(22)
          .borderRadius(11)
          .backgroundColor(this.themePrimary)
          .border({ width: 2, color: getAppUiState().themeSurface })
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .offset({ x: 3, y: 3 })
        }
        .width(60)
        .height(60)
        .clip(false)
        .onClick(() => {
          this.showAvatarEditorSheet = true
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
  }

  @Builder
  private AvatarEditorSheetBuilder() {
    AssistantAvatarEditorSheet({
      avatarValue: this.formAvatarSymbol,
      $avatarValue: (value: string): void => {
        this.setFormAvatarSymbol(value)
      },
      avatarColor: this.getCurrentFormAvatarColor(),
      $avatarColor: (value: string): void => {
        this.setFormAvatarColor(value)
      },
      defaultProviderId: this.formDefaultProviderId,
      defaultModelId: this.formDefaultModelId,
      defaultModelName: this.formDefaultModelName,
      onClose: (): void => {
        this.showAvatarEditorSheet = false
      }
    })
  }

  @Builder
  private DefaultModelRow() {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text($r('app.string.assistant_default_model'))
          .font(getSettingsTypography().itemTitle)
          .fontColor(getAppUiState().themeTextPrimary)
        Text(this.getDefaultModelText())
          .font(getSettingsTypography().subtitle)
          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .fontColor($r('app.color.text_caption'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (this.formDefaultModelId !== '') {
        Button() {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(16)
            .fontColor([$r('app.color.text_secondary')])
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(getAppUiState().themeBackground)
        .onClick(() => {
          this.clearDefaultModel()
        })
      }

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('app.color.text_tertiary')])
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 12, bottom: 12 })
    .backgroundColor(getAppUiState().themeBackground)
    .borderRadius(16)
    .onClick(() => {
      this.showModelSheet = true
    })
  }

  @Builder
  private TemperatureRow() {
    Column({ space: 10 }) {
      Row() {
        Text($r('app.string.assistant_temperature_override'))
          .font(getSettingsTypography().itemTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.formTemperatureEnabled })
          .systemMaterial(createAppImmersiveMaterial())
          .switchPointColor(Color.White)
          .onChange((value: boolean) => {
            this.formTemperatureEnabled = value
          })
      }
      .width('100%')

      if (this.formTemperatureEnabled) {
        Row({ space: 10 }) {
          Slider({ value: this.formTemperature, min: 0, max: 2, step: 0.1, style: SliderStyle.InSet })
            .layoutWeight(1)
            .systemMaterial(createAppImmersiveMaterial())
            .selectedColor(this.themePrimary)
            .onChange((value: number, _mode: SliderChangeMode) => {
              this.formTemperature = Math.round(value * 10) / 10
            })
          Text(this.formTemperature.toFixed(1))
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .width(34)
            .textAlign(TextAlign.End)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(getAppUiState().themeBackground)
    .borderRadius(16)
  }

  @Builder
  private ModelSheetBuilder() {
    HdsSheetContainer({
      title: $r('app.string.assistant_default_model'),
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      fillHeight: true,
      onBack: (): void => {
        this.showModelSheet = false
      }
    }) {
      ModelSelectorContent({
        currentModelId: this.formDefaultModelId,
        currentProviderId: this.formDefaultProviderId,
        providers: this.providers,
        showEditEntry: false,
        showFavoriteActions: false,
        showFavoriteFilter: false,
        showClearSelectionOption: true,
        clearSelectionText: $r('app.string.assistant_model_follow_global'),
        emptyStateMode: 'settings',
        immersiveMaterial: true,
        onSelectModel: (providerId: string, modelId: string, modelName: string): void => {
          this.selectDefaultModel(providerId, modelId, modelName)
        },
        onClearSelection: (): void => {
          this.clearDefaultModel()
          this.showModelSheet = false
        }
      })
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

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showModelSheet, this.ModelSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial()
        }, AdaptiveBindSheetSize.STANDARD))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showAvatarEditorSheet, this.AvatarEditorSheetBuilder(), withAdaptiveSheetOptions({
          systemMaterial: createAppImmersiveMaterial(),
          height: SheetSize.FIT_CONTENT,
          dragBar: true,
          showClose: false,
          backgroundColor: shouldUseWrappedMaterial() ? Color.Transparent : getAppUiState().themeBackground,
          preferType: SheetType.BOTTOM,
          onDisappear: () => {
            this.showAvatarEditorSheet = false
          }
        }, AdaptiveBindSheetSize.COMPACT))
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppPageBackgroundColor())
  }
}

@Builder
export function AssistantManagePageBuilder(name: string, param: Object) {
  NavDestination() {
    Stack() {
      AppThemeBackgroundLayer()
      AssistantManagePage({
        initialAction: resolveAssistantManageRouteParams(param).action ?? ''
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    assistantManagePathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (assistantManagePathStack !== null && assistantManagePathStack.size() > 0) {
      assistantManagePathStack.pop()
    }
    return true
  })
}
