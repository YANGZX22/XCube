import { SettingsSectionHeading } from '../components/settings/SettingsSectionHeading'
import { getSettingsTypography, SETTINGS_SUBTITLE_LINE_HEIGHT } from '../components/settings/SettingsTypography'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../components/ImmersiveListSurface'
import { PromptTemplateEditor, PromptVariable } from '../components/settings/PromptTemplateEditor'
import { ImmersiveButtonSurface } from '../components/ImmersiveButtonSurface'
import { HdsSheetContainer } from '../components/HdsSheetContainer'
import { AdaptiveBindSheetSize, withAdaptiveSheetOptions } from '../utils/AdaptiveSheetOptions'
import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
// 默认模型配置页面
import { DefaultModelService } from '../services/DefaultModelService'
import { ProviderViewModel } from '../viewmodels/ProviderViewModel'
import { DefaultModelConfig, ModelRole, ModelProvider } from '../models/ChatModels'
import { DefaultPrompts } from '../config/DefaultPrompts'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { DefaultModelSelectSheetContent } from '../components/defaultmodel/DefaultModelSelectSheetContent'
import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode } from '@kit.UIDesignKit'
import { SettingsCompactTitleBarContent } from '../components/settings/SettingsCompactPageHeader'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { LayoutSizeClass } from '../config/LayoutProfile'
import { SettingsPagePresentationMode } from '../config/SettingsDetailPresentation'
import { getSettingsPageContentMaxWidth, isSettingsPageExpandedLayout } from '../utils/SettingsPageLayoutHelper'
import { getAppUiState } from '../state/AppUiState'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import {
  buildHdsTopNavigationTitleBarOptionsForPage,
  getHdsTopNavigationContentTopPadding,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'
import { createStaticMaterial, getStaticSheetMaterial, shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { showToast } from '../utils/ToastUtil'
import { withColorAlpha } from '../utils/ColorAlphaUtils'

let defaultModelPagePathStack: NavPathStack | null = null
const TITLE_PROMPT_VARIABLES: PromptVariable[] = [
  { label: $r('app.string.default_model_variable_icon_category'), token: DefaultPrompts.TITLE_ICON_CATEGORY_TOKEN },
  { label: $r('app.string.default_model_variable_content'), token: '{content}' },
  { label: $r('app.string.default_model_variable_locale'), token: '{locale}' }
]

@Entry
@ComponentV2
struct DefaultModelPage {
  // 主题颜色
  private get topAvoidHeight(): number {
    return getAppUiState().topAvoidHeight
  }
  private get themePrimary(): string {
    return getAppUiState().themePrimary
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
  private get materialType(): number {
    return getAppUiState().materialType
  }
  private get materialLevel(): number {
    return getAppUiState().materialLevel
  }

  @Local chatModel: DefaultModelConfig = new DefaultModelConfig()
  @Local titleModel: DefaultModelConfig = new DefaultModelConfig()
  @Local searchOptimizationModel: DefaultModelConfig = new DefaultModelConfig()
  @Local dittoModel: DefaultModelConfig = new DefaultModelConfig()

  @Local providers: ModelProvider[] = []
  @Local isProvidersLoaded: boolean = false
  @Local showModelSheet: boolean = false
  @Local currentEditRole: ModelRole = ModelRole.CHAT
  @Local showPromptSheet: boolean = false
  @Local showArchivedPromptSheet: boolean = false
  @Local currentPrompt: string = ''
  @Local archivedTitlePrompt: string = ''
  @Local isDefaultTitlePrompt: boolean = true
  private defaultModelService: DefaultModelService = ServiceRegistry.defaultModel()
  private providerViewModel: ProviderViewModel = ServiceRegistry.provider()
  private compactScroller: Scroller = new Scroller()

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  private isExpandedLayout(): boolean {
    return isSettingsPageExpandedLayout(this.layoutSizeClass, this.settingsDetailPresentationMode, this.windowWidthVp,
      this.windowHeightVp)
  }

  private getContentMaxWidth(): number {
    return getSettingsPageContentMaxWidth(this.layoutSizeClass, this.windowWidthVp, this.settingsDetailPresentationMode,
      this.windowHeightVp)
  }

  private isDetailPaneMode(): boolean {
    return this.settingsDetailPresentationMode === SettingsPagePresentationMode.DETAIL_PANE
  }

  private handleBack(): void {
    if (defaultModelPagePathStack !== null && defaultModelPagePathStack.size() > 0) {
      defaultModelPagePathStack.pop()
    }
  }

  private getCompactContentTopPadding(): number {
    return getHdsTopNavigationContentTopPadding(this.px2vp(this.topAvoidHeight), this.windowWidthVp,
      this.windowHeightVp)
  }

  private getCompactTitleBarOptions(): HdsNavigationTitleBarOptions {
    return buildHdsTopNavigationTitleBarOptionsForPage(this.materialType, this.materialLevel, this.windowWidthVp, this.windowHeightVp, (): void => this.CompactTitleStackBuilder(), [], this)
  }

  aboutToAppear(): void {
    this.loadConfig()
    this.loadProviders()
  }

  async loadConfig(): Promise<void> {
    await this.defaultModelService.loadConfig()
    this.chatModel = this.defaultModelService.getModel(ModelRole.CHAT)
    this.titleModel = this.defaultModelService.getModel(ModelRole.TITLE)
    this.searchOptimizationModel = this.defaultModelService.getModel(ModelRole.SEARCH_OPTIMIZATION)
    this.dittoModel = this.defaultModelService.getModel(ModelRole.DITTO)
    this.archivedTitlePrompt = this.defaultModelService.getArchivedTitlePrompt()
    this.isDefaultTitlePrompt = this.defaultModelService.isDefaultTitlePrompt()
  }

  async loadProviders(): Promise<void> {
    // 只加载启用的供应商（不包括禁用的）
    this.providers = await this.providerViewModel.loadProviders()
    this.isProvidersLoaded = true
    console.info(`[DefaultModelPage] Loaded ${this.providers.length} enabled providers`)
  }

  @Builder
  private PageContent() {
    Scroll(this.compactScroller) {
      Row() {
        Column() {
          Blank()
            .width('100%')
            .height(this.getCompactContentTopPadding())

          if (this.isExpandedLayout()) {
            this.ExpandedModelSections()
          } else {
            this.CompactModelSections()
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: this.getContentMaxWidth() })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  private DetailPaneHeader() {
    Column() {
      Row() {
        Text($r('app.string.settings_default_model'))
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
    .backgroundColor(getAppUiState().themeBackground)
    .border({ width: { bottom: 1 }, color: getAppUiState().themePrimaryLight })
  }

  @Builder
  private CompactTitleStackBuilder() {
    SettingsCompactTitleBarContent({
      title: $r('app.string.settings_default_model'),
      onBack: () => {
        this.handleBack()
      }
    })
  }

  build() {
    Stack() {
      AppThemeBackgroundLayer()

      Column() {
        if (this.isDetailPaneMode()) {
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
          .bindSheet($$this.showModelSheet, this.ModelSelectSheet(), withAdaptiveSheetOptions({
            height: SheetSize.LARGE,
            dragBar: true,
            showClose: false,
            backgroundColor: Color.Transparent,
            blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
            systemMaterial: getStaticSheetMaterial(),
            preferType: SheetType.BOTTOM
          }, AdaptiveBindSheetSize.STANDARD))

        Column()
          .width(0)
          .height(0)
          .bindSheet($$this.showPromptSheet, this.PromptEditSheet(), withAdaptiveSheetOptions({
            height: SheetSize.LARGE,
            dragBar: true,
            showClose: false,
            backgroundColor: Color.Transparent,
            blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
            systemMaterial: getStaticSheetMaterial(),
            preferType: SheetType.BOTTOM,
            keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
            onDisappear: () => {
              this.showPromptSheet = false
              this.showArchivedPromptSheet = false
            }
          }, AdaptiveBindSheetSize.WIDE))

        Column()
          .width(0)
          .height(0)
          .bindSheet($$this.showArchivedPromptSheet, this.ArchivedPromptSheet(), withAdaptiveSheetOptions({
            height: SheetSize.MEDIUM,
            dragBar: true,
            showClose: false,
            backgroundColor: Color.Transparent,
            blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
            systemMaterial: getStaticSheetMaterial(),
            preferType: SheetType.BOTTOM,
            onDisappear: () => {
              this.showArchivedPromptSheet = false
            }
          }, AdaptiveBindSheetSize.STANDARD))
      }
      .width('100%')
      .height('100%')
      .backgroundColor(getAppPageBackgroundColor())
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
  }

  @Builder
  CompactModelSections() {
    Column() {
      this.ChatModelSection()
      this.TitleModelSection()
      this.SearchOptimizationModelSection()
      this.DittoModelSection()
      Column().height(40)
    }
    .width('100%')
  }

  @Builder
  ExpandedModelSections() {
    Column({ space: 20 }) {
      Row({ space: 16 }) {
        Column() {
          this.ChatModelSection()
        }
        .layoutWeight(1)

        Column() {
          this.TitleModelSection()
        }
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Row({ space: 16 }) {
        Column() {
          this.SearchOptimizationModelSection()
        }
        .layoutWeight(1)

        Column() {
          this.DittoModelSection()
        }
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Column().height(40)
    }
    .width('100%')
  }

  @Builder
  ChatModelSection() {
    Column() {
      SettingsSectionHeading({ title: $r('app.string.default_model_section_chat'), topGap: 24 })
      ModelConfigCard({
        roleName: $r('app.string.default_model_role_chat'),
        description: $r('app.string.default_model_desc_chat'),
        showPromptEdit: false,
        isConfigured: this.chatModel.isConfigured(),
        displayName: this.chatModel.getDisplayName(),
        isDefaultPrompt: true,
        onCardClick: () => {
          this.showPromptSheet = false
          this.currentEditRole = ModelRole.CHAT
          this.showModelSheet = true
        },
        onPromptClick: () => {}
      })
    }
    .width('100%')
  }

  @Builder
  TitleModelSection() {
    Column() {
      SettingsSectionHeading({ title: $r('app.string.default_model_section_title_generation'), topGap: 24 })
      ModelConfigCard({
        roleName: $r('app.string.default_model_role_title_generation'),
        description: $r('app.string.default_model_desc_title_generation'),
        showPromptEdit: true,
        isConfigured: this.titleModel.isConfigured(),
        displayName: this.titleModel.getDisplayName(),
        isDefaultPrompt: this.isDefaultTitlePrompt,
        onCardClick: () => {
          this.showPromptSheet = false
          this.currentEditRole = ModelRole.TITLE
          this.showModelSheet = true
        },
        onPromptClick: () => {
          this.openPromptEditor()
        }
      })
    }
    .width('100%')
  }

  @Builder
  SearchOptimizationModelSection() {
    Column() {
      SettingsSectionHeading({ title: $r('app.string.search_optimization_model'), topGap: 24 })
      ModelConfigCard({
        roleName: $r('app.string.search_optimization_model'),
        description: $r('app.string.search_optimization_desc'),
        showPromptEdit: false,
        isConfigured: this.searchOptimizationModel.isConfigured(),
        displayName: this.searchOptimizationModel.getDisplayName(),
        isDefaultPrompt: true,
        onCardClick: () => {
          this.showPromptSheet = false
          this.currentEditRole = ModelRole.SEARCH_OPTIMIZATION
          this.showModelSheet = true
        },
        onPromptClick: () => {}
      })
    }
    .width('100%')
  }

  @Builder
  DittoModelSection() {
    Column() {
      SettingsSectionHeading({ title: $r('app.string.default_model_section_ditto'), topGap: 24 })
      ModelConfigCard({
        roleName: $r('app.string.default_model_role_ditto'),
        description: $r('app.string.default_model_desc_ditto'),
        showPromptEdit: false,
        isConfigured: this.dittoModel.isConfigured(),
        displayName: this.dittoModel.getDisplayName(),
        isDefaultPrompt: true,
        onCardClick: () => {
          this.showPromptSheet = false
          this.currentEditRole = ModelRole.DITTO
          this.showModelSheet = true
        },
        onPromptClick: () => {}
      })
    }
    .width('100%')
  }

  @Builder
  ModelSelectSheet() {
    DefaultModelSelectSheetContent({
      title: this.getSheetTitle(),
      currentSelectionText: this.getCurrentModelDisplayName(),
      isProvidersLoaded: this.isProvidersLoaded,
      providers: this.providers,
      currentModelId: this.currentModelConfig.modelId,
      currentProviderId: this.currentModelConfig.providerId,
      onSelectModel: (providerId: string, modelId: string, modelName: string): void => {
        this.selectModel(providerId, modelId, modelName)
      },
      onClearSelection: () => {
        this.clearModelSelection()
      },
      onClose: () => {
        this.showModelSheet = false
      }
    })
  }

  private get requireIconCategoryToken(): boolean {
    return getAppUiState().personalizedConversationIconsEnabled
  }

  private isCurrentPromptValid(): boolean {
    if (!this.requireIconCategoryToken) {
      return true
    }
    return DefaultModelService.hasRequiredIconCategoryToken(this.currentPrompt)
  }

  private appendRequiredIconCategoryToken(): void {
    if (this.isCurrentPromptValid()) {
      return
    }
    const separator = this.currentPrompt.endsWith('\n') || this.currentPrompt === '' ? '' : '\n\n'
    const addition = pickLocalizedText(
      `可选图标分类（仅限以下标识之一）：\n${DefaultPrompts.TITLE_ICON_CATEGORY_TOKEN}\n请严格按 "<icon_category>|<标题>" 格式输出。`,
      `Allowed icon categories (pick one):\n${DefaultPrompts.TITLE_ICON_CATEGORY_TOKEN}\nOutput strictly as "<icon_category>|<title>".`
    )
    this.currentPrompt = `${this.currentPrompt}${separator}${addition}`
  }

  @Builder
  PromptEditSheet() {
    HdsSheetContainer({
      title: $r('app.string.default_model_prompt_edit_title_title'),
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      showTrailing: true,
      trailingColor: this.isCurrentPromptValid() ? this.themePrimary : $r('app.color.text_tertiary'),
      showSecondaryTrailing: this.archivedTitlePrompt.trim() !== '',
      secondaryTrailingSymbol: $r('sys.symbol.archivebox'),
      secondaryTrailingColor: this.themePrimary,
      secondaryTrailingLabel: pickLocalizedText('原提示词存档', 'Archived Prompt'),
      fillHeight: true,
      onBack: (): void => {
        this.showArchivedPromptSheet = false
        this.showPromptSheet = false
      },
      onTrailingClick: (): void => { this.savePrompt() },
      onSecondaryTrailingClick: (): void => {
        this.showArchivedPromptSheet = true
      }
    }) {
      Column() {
        if (!this.isCurrentPromptValid()) {
          Row({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
              .fontSize(16)
              .fontColor([$r('app.color.status_warning')])

            Text(pickLocalizedText(
              '必须包含 {{icon_category}} 变量后才能保存。',
              'Must include {{icon_category}} before saving.'
            ))
              .fontSize(13)
              .lineHeight(18)
              .fontColor(getAppUiState().themeTextPrimary)
              .layoutWeight(1)

            Text(pickLocalizedText('补充变量', 'Insert'))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .borderRadius(999)
              .backgroundColor(withColorAlpha(this.themePrimary, '18'))
              .onClick(() => {
                this.appendRequiredIconCategoryToken()
              })
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 10, bottom: 10 })
          .margin({ bottom: 10 })
          .borderRadius(12)
          .backgroundColor(withColorAlpha('#F59E0B', '1A'))
          .alignItems(VerticalAlign.Center)
        }

        PromptTemplateEditor({
          editorId: 'default_model_prompt_editor',
          text: this.currentPrompt,
          variables: TITLE_PROMPT_VARIABLES,
          onTextChange: (value: string): void => { this.currentPrompt = value }
        })
          .layoutWeight(1)

        Row() {
          ImmersiveButtonSurface({ materialFactory: () => createStaticMaterial() }) {
            Button($r('app.string.default_model_reset_prompt'), { type: ButtonType.Capsule, stateEffect: false })
              .backgroundColor(Color.Transparent)
              .height(40)
              .padding({ left: 14, right: 14 })
              .focusOnTouch(false)
              .fontSize(15)
              .fontColor(this.themePrimary)
              .onClick(() => { this.resetPrompt() })
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .margin({ top: 12 })
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
  }

  @Builder
  ArchivedPromptSheet() {
    HdsSheetContainer({
      title: pickLocalizedText('原提示词存档', 'Archived Prompt'),
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      showTrailing: false,
      fillHeight: true,
      onBack: (): void => { this.showArchivedPromptSheet = false }
    }) {
      Column({ space: 12 }) {
        Text(pickLocalizedText(
          '系统已切换至带图标分类的标题提示词，并为您保留了升级前的原提示词。导入后需编辑并补充 {{icon_category}} 变量才能保存。',
          'Your previous title prompt has been archived after switching to icon-aware title generation. After importing, add {{icon_category}} before saving.'
        ))
          .fontSize(13)
          .lineHeight(19)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')

        Scroll() {
          Text(this.archivedTitlePrompt)
            .fontSize(14)
            .lineHeight(21)
            .fontColor(getAppUiState().themeTextPrimary)
            .width('100%')
            .copyOption(CopyOptions.LocalDevice)
        }
        .width('100%')
        .layoutWeight(1)
        .padding(14)
        .borderRadius(14)
        .backgroundColor($r('app.color.surface'))
        .align(Alignment.TopStart)
        .scrollBar(BarState.Auto)

        Button(pickLocalizedText('导入到编辑器', 'Import to Editor'), { type: ButtonType.Capsule, stateEffect: true })
          .width('100%')
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(this.themePrimary)
          .onClick(() => {
            this.importArchivedPrompt()
          })
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
      .alignItems(HorizontalAlign.Start)
    }
  }

  private openPromptEditor(): void {
    this.showModelSheet = false
    this.showArchivedPromptSheet = false
    this.currentPrompt = this.defaultModelService.getTitlePromptTemplate()
    this.archivedTitlePrompt = this.defaultModelService.getArchivedTitlePrompt()
    this.showPromptSheet = true
  }

  private importArchivedPrompt(): void {
    if (this.archivedTitlePrompt.trim() === '') {
      this.showArchivedPromptSheet = false
      return
    }
    this.currentPrompt = this.archivedTitlePrompt
    this.showArchivedPromptSheet = false
    if (!this.isCurrentPromptValid()) {
      showToast(
        this.getUIContext(),
        pickLocalizedText(
          '已导入原提示词，请编辑并添加 {{icon_category}} 后保存',
          'Archived prompt imported. Add {{icon_category}} before saving.'
        )
      )
    } else {
      showToast(
        this.getUIContext(),
        pickLocalizedText('已导入原提示词', 'Archived prompt imported')
      )
    }
  }

  private getSheetTitle(): Resource {
    if (this.currentEditRole === ModelRole.CHAT) {
      return $r('app.string.default_model_select_chat_model')
    } else if (this.currentEditRole === ModelRole.TITLE) {
      return $r('app.string.default_model_select_title_model')
    } else if (this.currentEditRole === ModelRole.DITTO) {
      return $r('app.string.default_model_select_ditto_model')
    }
    return $r('app.string.default_model_select_search_model')
  }

  // 获取当前选择的模型显示名称
  private getCurrentModelDisplayName(): string | Resource {
    const config = this.currentModelConfig

    if (config.isConfigured()) {
      return config.getDisplayName()
    }
    return $r('app.string.default_model_unconfigured')
  }

  private get currentModelConfig(): DefaultModelConfig {
    if (this.currentEditRole === ModelRole.CHAT) {
      return this.chatModel
    }
    if (this.currentEditRole === ModelRole.TITLE) {
      return this.titleModel
    }
    if (this.currentEditRole === ModelRole.DITTO) {
      return this.dittoModel
    }
    return this.searchOptimizationModel
  }

  private getProviderNameById(providerId: string): string {
    for (let i = 0; i < this.providers.length; i++) {
      if (this.providers[i].id === providerId) {
        return this.providers[i].name
      }
    }
    return ''
  }

  private async selectModel(providerId: string, modelId: string, modelName: string): Promise<void> {
    console.info(`[DefaultModelPage] Selecting model: ${modelId} from provider: ${providerId} for role: ${this.currentEditRole}`)
    const resolvedModelName = modelName !== '' ? modelName : modelId
    const providerName = this.getProviderNameById(providerId)
    const config = new DefaultModelConfig(modelId, providerId, resolvedModelName, providerName)
    await this.defaultModelService.setModel(this.currentEditRole, config)
    console.info(`[DefaultModelPage] Model saved, updating UI...`)

    // 立即更新状态变量
    if (this.currentEditRole === ModelRole.CHAT) {
      this.chatModel = new DefaultModelConfig(config.modelId, config.providerId, config.modelName, config.providerName)
    } else if (this.currentEditRole === ModelRole.TITLE) {
      this.titleModel = new DefaultModelConfig(config.modelId, config.providerId, config.modelName, config.providerName)
    } else if (this.currentEditRole === ModelRole.DITTO) {
      this.dittoModel = new DefaultModelConfig(config.modelId, config.providerId, config.modelName, config.providerName)
    } else {
      this.searchOptimizationModel = new DefaultModelConfig(config.modelId, config.providerId, config.modelName, config.providerName)
    }

    // 关闭 sheet
    this.showModelSheet = false
    console.info(`[DefaultModelPage] Model selection complete`)
  }

  private async clearModelSelection(): Promise<void> {
    console.info(`[DefaultModelPage] Clearing model selection for role: ${this.currentEditRole}`)
    const config = new DefaultModelConfig()
    await this.defaultModelService.setModel(this.currentEditRole, config)

    // 立即更新状态变量
    if (this.currentEditRole === ModelRole.CHAT) {
      this.chatModel = new DefaultModelConfig()
    } else if (this.currentEditRole === ModelRole.TITLE) {
      this.titleModel = new DefaultModelConfig()
    } else if (this.currentEditRole === ModelRole.DITTO) {
      this.dittoModel = new DefaultModelConfig()
    } else {
      this.searchOptimizationModel = new DefaultModelConfig()
    }

    // 关闭 sheet
    this.showModelSheet = false
  }

  private async resetPrompt(): Promise<void> {
    await this.defaultModelService.resetTitlePrompt()
    this.currentPrompt = DefaultPrompts.TITLE_PROMPT
    this.isDefaultTitlePrompt = this.defaultModelService.isDefaultTitlePrompt()
  }

  private async savePrompt(): Promise<void> {
    if (!this.isCurrentPromptValid()) {
      showToast(
        this.getUIContext(),
        pickLocalizedText(
          '保存失败：提示词必须包含 {{icon_category}}',
          'Cannot save: prompt must include {{icon_category}}'
        )
      )
      return
    }
    try {
      await this.defaultModelService.setTitlePromptTemplate(this.currentPrompt, this.requireIconCategoryToken)
      this.isDefaultTitlePrompt = this.defaultModelService.isDefaultTitlePrompt()
      this.showArchivedPromptSheet = false
      this.showPromptSheet = false
    } catch (_error) {
      showToast(
        this.getUIContext(),
        pickLocalizedText(
          '保存失败：提示词必须包含 {{icon_category}}',
          'Cannot save: prompt must include {{icon_category}}'
        )
      )
    }
  }

}

// 独立的模型配置卡片组件，解决 @Builder 响应式问题
@ComponentV2
struct ModelConfigCard {
  @Param roleName: string | Resource = ''
  @Param description: string | Resource = ''
  @Param showPromptEdit: boolean = false
  @Param isDefaultPrompt: boolean = true

  // 使用基本类型避免对象响应式问题
  @Param isConfigured: boolean = false
  @Param displayName: string = ''

  @Event onCardClick: () => void = () => {}
  @Event onPromptClick: () => void = () => {}

  build() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column() {
        Row() {
          Column() {
            Row() {
              Text(this.roleName)
                .font(getSettingsTypography().itemTitle)
                .fontColor(getAppUiState().themeTextPrimary)

              if (this.isConfigured) {
                Text(this.displayName)
                  .fontSize(13)
                  .fontColor($r('app.color.text_caption'))
                  .margin({ left: 8 })
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
              } else {
                Text($r('app.string.default_model_unconfigured'))
                  .fontSize(13)
                  .fontColor($r('app.color.text_tertiary'))
                  .margin({ left: 8 })
              }
            }
            .width('100%')

            Text(this.description)
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .margin({ top: 4 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(18)
            .fontColor([$r('app.color.text_tertiary')])
        }
        .width('100%')
        .padding(16)
        .onClick(() => {
          this.onCardClick()
        })

        if (this.showPromptEdit) {
          Divider().color(getAppUiState().themePrimaryLight).margin({ left: 16 })

          Row() {
            Text($r('app.string.default_model_prompt_template'))
              .font(getSettingsTypography().itemTitle)
              .fontColor(getAppUiState().themeTextPrimary)

            Blank()

            Text(this.isDefaultPrompt ?
              $r('app.string.default_model_prompt_template_default') :
              $r('app.string.default_model_prompt_template_custom'))
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))

            SymbolGlyph($r('sys.symbol.gearshape'))
              .fontSize(16)
              .fontColor([$r('app.color.text_tertiary')])
              .margin({ left: 8 })
          }
          .width('100%')
          .padding(16)
          .onClick(() => {
            this.onPromptClick()
          })
        }
      }
      .width('100%')
      .backgroundColor(Color.Transparent)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
    }
  }
}

@Builder
export function DefaultModelPageBuilder(name: string, param: Object) {
  NavDestination() {
    DefaultModelPage()
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    defaultModelPagePathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (defaultModelPagePathStack !== null && defaultModelPagePathStack.size() > 0) {
      defaultModelPagePathStack.pop()
    }
    return true
  })
}
