import { canInvertCardMaterialColors, createAppImmersiveMaterial } from '../utils/AppMaterial'
import { getSettingsTypography, SETTINGS_SUBTITLE_LINE_HEIGHT } from '../components/settings/SettingsTypography'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../components/ImmersiveListSurface'
import { DrawnFloatingTabBar } from '../components/DrawnFloatingTabBar'
import { shouldUseDrawnNavigation, PlainNavigationButtonModifier } from '../utils/DrawnNavigationSupport'
import { ImmersiveButtonSurface } from '../components/ImmersiveButtonSurface'
import { InteractiveMaterialButton } from '../components/InteractiveMaterialButton'
import { NavigationBackIcon } from '../components/NavigationBackIcon'
import { SETTINGS_COMPACT_TITLE_HEIGHT } from '../components/settings/SettingsCompactPageHeader'
import { SymbolGlyphModifier } from '@kit.ArkUI'
import { ModelProvider, ModelInfo, ProviderType, ProviderCategory } from '../models/ChatModels'
import { ProviderViewModel } from '../viewmodels/ProviderViewModel'
import { showToast } from '../utils/ToastUtil'
import {
  ProviderDetailPanel,
  ProviderDetailPresentationMode,
  tryHandleProviderDetailInternalBack
} from '../components/ProviderDetailSheet'
import { ProviderIcon, resolveProviderTextIconDisplayMode } from '../components/ProviderIcon'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { ModelCapabilityMatcher } from '../services/ModelCapabilityMatcher'
import { IconDownloadCache } from '../services/IconDownloadCache'
import { resolveLobeModelIconUrl } from '../utils/LobeIconResolver'
import {
  HdsNavigation,
  HdsNavigationMenuItemOptions,
  HdsNavigationTitleBarOptions,
  HdsNavigationTitleMode,
  HdsTabs
} from '@kit.UIDesignKit'
import { getHdsSystemMaterialEffect, HdsTabsBlurModifier, DrawnTabsContentModifier } from '../utils/HdsMaterialSupport'
import {
  buildHdsTopNavigationTitleBarOptionsForPage,
  getHdsTopNavigationContentTopPadding,
  getHdsTopNavigationMaskExtraHeight,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { MODEL_CONFIG_UPDATED, OPEN_MODEL_CONFIG_CHAT } from '../config/BuiltinSkillIds'
import { LayoutSizeClass } from '../config/LayoutProfile'
import { SettingsPagePresentationMode } from '../config/SettingsDetailPresentation'
import { isSettingsPageExpandedLayout } from '../utils/SettingsPageLayoutHelper'
import { getAppUiState, observeAppUiState } from '../state/AppUiState'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import { ProviderDetailRouteParams } from './ProviderDetailPage'
import {
  ProviderManageTabKey,
  filterProvidersByTab,
  filterProvidersByTabAndCategory,
  reorderProvidersWithinTab,
  reorderProvidersWithinTabAndCategory
} from '../config/ProviderOrderUtils'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'

const MODEL_MANAGE_FLOATING_TAB_BAR_HEIGHT = 52
const MODEL_MANAGE_FLOATING_TAB_BAR_WIDTH = 280
const MODEL_MANAGE_FLOATING_TAB_BAR_SIDE_MARGIN = 20
const MODEL_MANAGE_FLOATING_TAB_BAR_BOTTOM_MARGIN = 12
const MODEL_MANAGE_FLOATING_TAB_BAR_SAFE_BOTTOM_MARGIN = 24
const MODEL_MANAGE_FLOATING_TAB_CONTENT_SPACING = 12

let modelManagePagePathStack: NavPathStack | null = null
let modelManageInternalBackHandler: (() => boolean) | null = null
let modelManageRefreshHandler: (() => void) | null = null

export function notifyModelManageRefresh(): void {
  if (modelManageRefreshHandler !== null) {
    modelManageRefreshHandler()
  }
}

@Entry
@ComponentV2
struct ModelManagePage {
  private get topAvoidHeight(): number {
    return getAppUiState().topAvoidHeight
  }
  private get bottomAvoidHeight(): number {
    return getAppUiState().bottomAvoidHeight
  }
  @Local allProviders: ModelProvider[] = []
  @Local isLoading: boolean = false
  @Local searchKeywords: string = ''
  @Local currentTabKey: ProviderManageTabKey = ProviderManageTabKey.ENABLED
  @Local selectedProviderId: string = ''
  @Local detailCreateMode: boolean = false
  @Local isMatchingIcons: boolean = false
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }
  private get themeUserBubbleText(): string {
    return getAppUiState().themeUserBubbleText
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
  private hasLoaded: boolean = false
  private providerViewModel: ProviderViewModel = ServiceRegistry.provider()
  private layoutObserverDisposer: (() => void) | null = null
  private providerListScroller: ListScroller = new ListScroller()
  private enabledProviderListScroller: ListScroller = new ListScroller()
  private disabledProviderListScroller: ListScroller = new ListScroller()

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  private showManageToast(message: string | Resource, duration: number = 2000): void {
    showToast(this.getUIContext(), message, duration)
  }

  private handleBackNavigation(): boolean {
    if (modelManagePagePathStack !== null && modelManagePagePathStack.size() > 0) {
      modelManagePagePathStack.pop()
      return true
    }
    return false
  }

  private handleBack(): void {
    this.handlePageBackPressed()
  }

  private handleInternalBackPressed(): boolean {
    if (tryHandleProviderDetailInternalBack()) {
      return true
    }
    if (this.showEmbeddedProviderDetailPage()) {
      this.requestCloseProviderDetail()
      return true
    }
    return false
  }

  private handlePageBackPressed(): boolean {
    if (this.handleInternalBackPressed()) {
      return true
    }
    return this.handleBackNavigation()
  }

  onLayoutSizeClassChanged(): void {
    this.ensureExpandedDetailSelection()
  }

  onBackPress(): boolean {
    return this.handlePageBackPressed()
  }

  private isEmbeddedSettingsDetailPane(): boolean {
    return this.settingsDetailPresentationMode === SettingsPagePresentationMode.DETAIL_PANE
  }

  private isExpandedLayout(): boolean {
    return isSettingsPageExpandedLayout(this.layoutSizeClass, this.settingsDetailPresentationMode, this.windowWidthVp,
      this.windowHeightVp)
  }

  private shouldUseFloatingStatusTabs(): boolean {
    if (this.windowWidthVp <= 0 || this.windowHeightVp <= 0) {
      return false
    }
    if (this.layoutSizeClass !== LayoutSizeClass.COMPACT) {
      return true
    }
    return this.windowHeightVp >= this.windowWidthVp
  }

  private getFloatingTabBottomMargin(): number {
    return this.px2vp(this.bottomAvoidHeight) > 0 ? MODEL_MANAGE_FLOATING_TAB_BAR_SAFE_BOTTOM_MARGIN :
      MODEL_MANAGE_FLOATING_TAB_BAR_BOTTOM_MARGIN
  }

  private getFloatingTabBottomInset(): number {
    return MODEL_MANAGE_FLOATING_TAB_BAR_HEIGHT + this.getFloatingTabBottomMargin() +
      MODEL_MANAGE_FLOATING_TAB_CONTENT_SPACING
  }

  private getFloatingListTopSpacerHeight(): number {
    return this.getCompactContentTopPadding()
  }

  private getCurrentTabIndex(): number {
    return this.currentTabKey === ProviderManageTabKey.ENABLED ? 0 : 1
  }

  private getTabKeyByIndex(index: number): ProviderManageTabKey {
    return index === 0 ? ProviderManageTabKey.ENABLED : ProviderManageTabKey.DISABLED
  }

  private getCompactTitleBarMaskExtraHeight(): number {
    return getHdsTopNavigationMaskExtraHeight(this.windowWidthVp, this.windowHeightVp)
  }

  private getCompactContentTopPadding(): number {
    return getHdsTopNavigationContentTopPadding(this.px2vp(this.topAvoidHeight), this.windowWidthVp,
      this.windowHeightVp)
  }

  private getCompactTitleBarOptions(): HdsNavigationTitleBarOptions {
    return buildHdsTopNavigationTitleBarOptionsForPage(this.materialType, this.materialLevel, this.windowWidthVp, this.windowHeightVp, (): void => this.CompactTitleStackBuilder(), this.getManageMenus(), this)
  }

  private hasExpandedDetailSelection(): boolean {
    return this.detailCreateMode || this.selectedProviderId !== ''
  }

  private ensureExpandedDetailSelection(): void {
    if (!this.isExpandedLayout()) {
      return
    }
    if (this.detailCreateMode || this.selectedProviderId !== '') {
      return
    }
    if (this.allProviders.length > 0) {
      this.selectedProviderId = this.allProviders[0].id
    }
  }

  private ensureVisibleProviderTab(): void {
    const enabledCount = filterProvidersByTab(this.allProviders, ProviderManageTabKey.ENABLED).length
    const disabledCount = filterProvidersByTab(this.allProviders, ProviderManageTabKey.DISABLED).length
    if (this.currentTabKey === ProviderManageTabKey.ENABLED && enabledCount === 0 && disabledCount > 0) {
      this.currentTabKey = ProviderManageTabKey.DISABLED
      return
    }
    if (this.currentTabKey === ProviderManageTabKey.DISABLED && disabledCount === 0 && enabledCount > 0) {
      this.currentTabKey = ProviderManageTabKey.ENABLED
    }
  }

  private openProviderDetail(providerId: string): void {
    if (this.isExpandedLayout()) {
      this.detailCreateMode = false
      this.selectedProviderId = providerId
      return
    }
    if (!this.isEmbeddedSettingsDetailPane()) {
      this.openProviderDetailPage(providerId, false)
      return
    }
    this.detailCreateMode = false
    this.selectedProviderId = providerId
  }

  private openCreateProvider(): void {
    if (this.isExpandedLayout()) {
      this.detailCreateMode = true
      this.selectedProviderId = ''
      return
    }
    if (!this.isEmbeddedSettingsDetailPane()) {
      this.openProviderDetailPage('', true)
      return
    }
    this.detailCreateMode = true
    this.selectedProviderId = ''
  }

  private openProviderDetailPage(providerId: string, isCreateMode: boolean): void {
    if (modelManagePagePathStack === null) {
      return
    }
    const routeParams: ProviderDetailRouteParams = {
      providerId,
      isCreateMode
    }
    modelManagePagePathStack.pushPath({
      name: 'ProviderDetailPage',
      param: routeParams
    })
  }

  private requestCloseProviderDetail(): void {
    this.finalizeProviderDetailClosed()
  }

  private finalizeProviderDetailClosed(): void {
    this.refreshFromCache()
    this.detailCreateMode = false
    this.selectedProviderId = ''
    if (this.isExpandedLayout()) {
      this.ensureExpandedDetailSelection()
    }
  }

  private showEmbeddedProviderDetailPage(): boolean {
    return this.isEmbeddedSettingsDetailPane() && this.hasExpandedDetailSelection()
  }

  private openModelBillingChat(): void {
    let enabledProviderCount = 0
    let enabledModelCount = 0
    for (let i = 0; i < this.allProviders.length; i++) {
      const provider = this.allProviders[i]
      if (!provider.isConnected) {
        continue
      }
      enabledProviderCount += 1
      for (let j = 0; j < provider.models.length; j++) {
        if (provider.models[j].isEnabled) {
          enabledModelCount += 1
        }
      }
    }

    const providerLabel = enabledProviderCount === 1
      ? '1 enabled provider'
      : `${enabledProviderCount} enabled providers`
    const modelLabel = enabledModelCount === 1
      ? '1 enabled model'
      : `${enabledModelCount} enabled models`
    const message = enabledModelCount > 0
      ? pickLocalizedText(
        `将打开一个新的对话窗口并调用 model-config 技能，读取当前 ${enabledProviderCount} 个已启用服务商（含 Coding Plan）的 ${enabledModelCount} 个模型，通过联网检索自动填写或更新配置（如最大上下文长度、计费与余额查询）。`,
        `Open a new chat with the model-config skill to read ${modelLabel} across ${providerLabel} (including Coding Plans), search online, and automatically fill in or update settings (such as max context length, billing, and balance query).`
      )
      : pickLocalizedText(
        '当前暂无已启用的模型。仍可新开一个对话并调用 model-config 技能，或先启用服务商 / Coding Plan 及模型后再使用。',
        'No models are enabled yet. You can still open a new chat with the model-config skill, or enable providers / Coding Plans and models first.'
      )

    this.getUIContext().showAlertDialog({
      systemMaterial: createAppImmersiveMaterial(),
      title: $r('app.string.ai_fill_model_billing'),
      message: message,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: pickLocalizedText('前往新对话', 'Go to New Chat'),
        fontColor: this.themePrimary,
        action: () => {
          this.getUIContext().getHostContext()?.eventHub.emit(OPEN_MODEL_CONFIG_CHAT)
        }
      }
    })
  }

  private readonly onModelBillingUpdated = (): void => {
    if (this.hasLoaded) {
      this.refreshFromDatabase()
    }
  }

  aboutToAppear(): void {
    modelManageInternalBackHandler = (): boolean => {
      return this.handleInternalBackPressed()
    }
    modelManageRefreshHandler = (): void => {
      this.refreshFromCache()
    }
    this.getUIContext().getHostContext()?.eventHub.on(MODEL_CONFIG_UPDATED, this.onModelBillingUpdated)
    if (this.layoutObserverDisposer === null) {
      this.layoutObserverDisposer = observeAppUiState(['layoutSizeClass', 'windowWidthVp', 'windowHeightVp',
        'settingsDetailPresentationMode'], (): void => {
        this.onLayoutSizeClassChanged()
      })
    }
    this.loadData()
  }

  aboutToDisappear(): void {
    modelManageInternalBackHandler = null
    modelManageRefreshHandler = null
    this.getUIContext().getHostContext()?.eventHub.off(MODEL_CONFIG_UPDATED, this.onModelBillingUpdated)
    if (this.layoutObserverDisposer !== null) {
      this.layoutObserverDisposer()
      this.layoutObserverDisposer = null
    }
  }

  onPageShow(): void {
    if (this.hasLoaded) {
      this.refreshFromDatabase()
    }
  }

  async loadData(): Promise<void> {
    if (this.isLoading) {
      return
    }
    this.isLoading = true

    // 首次加载时初始化所有预置服务商（如果数据库为空）
    await this.providerViewModel.initializeAllPresetProviders()

    // 从数据库加载已保存的服务商（已按 sort_order 排序，包括禁用的）
    const savedProviders = await this.providerViewModel.loadAllProviders()

    if (savedProviders.length > 0) {
      this.allProviders = savedProviders
      // 调试日志：打印每个供应商的模型数量
      for (let i = 0; i < savedProviders.length; i++) {
        const p = savedProviders[i]
        const enabledCount = p.models.filter(m => m.isEnabled).length
        console.info('ModelManagePage', `Loaded provider ${p.name}: ${enabledCount}/${p.models.length}`)
      }
    } else {
      // 使用默认服务商
      this.allProviders = this.providerViewModel.getDefaultProviders()
    }

    this.isLoading = false
    this.hasLoaded = true
    this.ensureVisibleProviderTab()
    this.ensureExpandedDetailSelection()
  }

  // 静默刷新数据（从 ViewModel 缓存同步，不访问数据库）
  // 复用现有对象引用以保持子组件 @Param 绑定稳定，但始终重新赋值数组以触发 @Local 响应式刷新——
  // 注意：providerViewModel.getCachedProviders() 返回的是内部缓存数组的同一引用，
  // 而 loadAllProviders/loadProviders 也会把该引用赋给 this.allProviders；
  // 当 saveProvider 通过 unshift 原地新增时，两个变量指向同一被修改的数组，
  // 单纯的 length / 顺序比较都会得出“无需重建”的错误结论，导致新建服务商后列表不刷新。
  private refreshFromCache(): void {
    const cachedProviders = this.providerViewModel.getCachedProviders()
    if (cachedProviders.length === 0) {
      return
    }

    // 构建当前列表的实例查找表，便于复用同 id 的现有实例
    const existingMap = new Map<string, ModelProvider>()
    for (let i = 0; i < this.allProviders.length; i++) {
      existingMap.set(this.allProviders[i].id, this.allProviders[i])
    }

    // 按缓存顺序构建新数组：能复用的就地同步属性（保持子组件绑定），新增项直接采用缓存实例
    const next: ModelProvider[] = []
    for (let i = 0; i < cachedProviders.length; i++) {
      const cached = cachedProviders[i]
      const existing = existingMap.get(cached.id)
      if (existing !== undefined && existing !== cached) {
        this.providerViewModel.syncProviderProperties(existing, cached)
        next.push(existing)
      } else {
        next.push(cached)
      }
    }

    // 始终重新赋值新数组，确保 @Local 检测到引用变化并触发列表刷新
    this.allProviders = next
    this.ensureVisibleProviderTab()
  }

  // 从数据库完整刷新（仅在从其他页面返回时使用）
  private async refreshFromDatabase(): Promise<void> {
    const savedProviders = await this.providerViewModel.loadAllProviders()
    if (savedProviders.length === 0) {
      return
    }

    const existingMap = new Map<string, ModelProvider>()
    for (let i = 0; i < this.allProviders.length; i++) {
      existingMap.set(this.allProviders[i].id, this.allProviders[i])
    }

    const next: ModelProvider[] = []
    for (let i = 0; i < savedProviders.length; i++) {
      const saved = savedProviders[i]
      const existing = existingMap.get(saved.id)
      if (existing !== undefined && existing !== saved) {
        this.providerViewModel.syncProviderProperties(existing, saved)
        next.push(existing)
      } else {
        next.push(saved)
      }
    }

    this.allProviders = next
    this.ensureVisibleProviderTab()
    this.ensureExpandedDetailSelection()
  }

  // 查找供应商在 allProviders 中的索引
  private findProviderIndex(providerId: string): number {
    for (let i = 0; i < this.allProviders.length; i++) {
      if (this.allProviders[i].id === providerId) {
        return i
      }
    }
    return -1
  }

  // 保存排序到数据库
  private async saveOrder(): Promise<void> {
    const providerIds: string[] = []
    for (let i = 0; i < this.allProviders.length; i++) {
      providerIds.push(this.allProviders[i].id)
    }
    await this.providerViewModel.saveProvidersOrder(providerIds)
  }

  // 获取过滤后的所有供应商
  private getFilteredProviders(): ModelProvider[] {
    return this.getFilteredProvidersByTab(this.currentTabKey)
  }

  private getFilteredProvidersByTab(tabKey: ProviderManageTabKey): ModelProvider[] {
    const tabProviders = filterProvidersByTab(this.allProviders, tabKey)
    if (this.searchKeywords.trim() === '') {
      return tabProviders
    }
    const result: ModelProvider[] = []
    for (let i = 0; i < tabProviders.length; i++) {
      if (this.matchesSearch(tabProviders[i])) {
        result.push(tabProviders[i])
      }
    }
    return result
  }

  private getFilteredProvidersByTabAndCategory(
    tabKey: ProviderManageTabKey,
    category: ProviderCategory
  ): ModelProvider[] {
    const groupProviders = filterProvidersByTabAndCategory(this.allProviders, tabKey, category)
    if (this.searchKeywords.trim() === '') {
      return groupProviders
    }
    const result: ModelProvider[] = []
    for (let i = 0; i < groupProviders.length; i++) {
      if (this.matchesSearch(groupProviders[i])) {
        result.push(groupProviders[i])
      }
    }
    return result
  }

  private getProviderListDataSource(): ModelProvider[] {
    return this.getFilteredProviders()
  }

  private getProviderListDataSourceByTab(tabKey: ProviderManageTabKey): ModelProvider[] {
    return this.getFilteredProvidersByTab(tabKey)
  }

  private getProviderListCachedCount(): number {
    const providerCount = this.getProviderListDataSource().length
    if (providerCount >= 60) {
      return 2
    }
    if (providerCount >= 20) {
      return 3
    }
    return 4
  }

  private getProviderListCachedCountByTab(tabKey: ProviderManageTabKey): number {
    const providerCount = this.getProviderListDataSourceByTab(tabKey).length
    if (providerCount >= 60) {
      return 2
    }
    if (providerCount >= 20) {
      return 3
    }
    return 4
  }

  build() {
    Stack() {
      AppThemeBackgroundLayer()

      Column() {
        if (this.showEmbeddedProviderDetailPage()) {
          this.EmbeddedProviderDetailPage()
        } else if (this.isEmbeddedSettingsDetailPane()) {
          HdsNavigation() {
            this.CompactManageBody()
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
            this.CompactManageBody()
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
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
  }

  private getQuickFillCapsuleWidth(): number {
    const context = this.getUIContext()
    const text = context.getHostContext()?.resourceManager.getStringSync(
      $r('app.string.ai_fill_model_billing_short').id
    ) ?? ''
    const size = context.getMeasureUtils().measureTextSize({
      textContent: text,
      fontSize: 13,
      fontWeight: FontWeight.Medium
    })
    const iconWidth = context.px2vp(context.fp2px(15))
    return Math.max(88, Math.ceil(context.px2vp(Number(size.width)) + iconWidth + 4 + 24))
  }

  @Builder
  private BillingQuickFillCapsuleContent(invertColors: boolean) {
    Row({ space: 4 }) {
      SymbolGlyph($r('sys.symbol.AI_retouch_agent'))
        .fontSize(15)
        .fontColor([this.themePrimary])

      Text($r('app.string.ai_fill_model_billing_short'))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(invertColors ? $r('sys.color.font_primary') : getAppUiState().themeTextPrimary)
        .maxLines(1)
    }
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .padding({ left: 11, right: 12 })
  }

  @Builder
  private BillingQuickFillCapsule(heightVp: number, useTitleBarSurface: boolean = false) {
    if (!shouldUseDrawnNavigation()) {
      InteractiveMaterialButton({
        surfaceWidth: this.getQuickFillCapsuleWidth(),
        surfaceHeight: heightVp,
        cornerRadius: heightVp / 2,
        buttonType: ButtonType.Capsule,
        interactive: true,
        colorInvert: useTitleBarSurface && canInvertCardMaterialColors(),
        applyShadow: true,
        accessibilityLabel: $r('app.string.ai_fill_model_billing'),
        onActivate: (): void => {
          this.openModelBillingChat()
        }
      }) {
        this.BillingQuickFillCapsuleContent(useTitleBarSurface && canInvertCardMaterialColors())
      }
    } else if (useTitleBarSurface) {
      Button({ type: ButtonType.Capsule, stateEffect: false }) {
        this.BillingQuickFillCapsuleContent(false)
      }
      .height(heightVp)
      .padding(0)
      .backgroundColor(withColorAlpha(this.themePrimary, '12'))
      .border({ width: 0.5, color: getAppUiState().isDarkMode ? '#40FFFFFF' : '#35FFFFFF' })
      .attributeModifier(new PlainNavigationButtonModifier())
      .accessibilityText($r('app.string.ai_fill_model_billing'))
      .onClick(() => {
        this.openModelBillingChat()
      })
    } else {
      Button({ type: ButtonType.Capsule, stateEffect: true }) {
        this.BillingQuickFillCapsuleContent(false)
      }
      .height(heightVp)
      .padding(0)
      .backgroundColor(this.themePrimaryLight)
      .accessibilityText($r('app.string.ai_fill_model_billing'))
      .onClick(() => {
        this.openModelBillingChat()
      })
    }
  }

  @Builder
  private DetailPaneHeader() {
    Column() {
      Row({ space: 10 }) {
        Text($r('app.string.model_manage_title'))
          .font(getSettingsTypography().pageTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .layoutWeight(1)

        this.BillingQuickFillCapsule(36, false)

        Button() {
          SymbolGlyph($r('sys.symbol.wand_and_stars'))
            .fontSize(18)
            .fontColor([$r('app.color.text_primary')])
        }
        .type(ButtonType.Circle)
        .width(36)
        .height(36)
        .backgroundColor(getAppUiState().themePrimaryLight)
        .onClick(() => {
          this.matchAllIcons()
        })

        Button() {
          SymbolGlyph($r('sys.symbol.plus_circle'))
            .fontSize(18)
            .fontColor([$r('app.color.text_primary')])
        }
        .type(ButtonType.Circle)
        .width(36)
        .height(36)
        .backgroundColor(getAppUiState().themePrimaryLight)
        .onClick(() => {
          this.openCreateProvider()
        })
      }
      .width('100%')
      .height(64)
      .padding({ left: 24, right: 24 })
      .alignItems(VerticalAlign.Center)
      .clip(false)
    }
    .width('100%')
    .clip(false)
    .backgroundColor(getAppUiState().themeBackground)
    .border({ width: { bottom: 1 }, color: getAppUiState().themePrimaryLight })
  }

  @Builder
  private CompactTitleStackBuilder() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row({ space: 8 }) {
        Text($r('app.string.model_manage_title'))
          .font(getSettingsTypography().pageTitle)
          .textAlign(TextAlign.Start)
          .fontColor(getAppUiState().themeTextPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        this.BillingQuickFillCapsule(40, true)
      }
      .width('100%')
      .height(SETTINGS_COMPACT_TITLE_HEIGHT)
      .padding({
        left: 64,
        right: shouldUseDrawnNavigation() ? 104 : 112
      })
      .alignItems(VerticalAlign.Center)
      .clip(false)
      .hitTestBehavior(HitTestMode.Transparent)

      if (shouldUseDrawnNavigation()) {
        Button({ type: ButtonType.Circle, stateEffect: false }) {
          NavigationBackIcon()
        }
        .width(40)
        .height(40)
        .padding(0)
        .backgroundColor(withColorAlpha(this.themePrimary, '12'))
        .borderRadius(20)
        .attributeModifier(new PlainNavigationButtonModifier())
        .position({ x: 16, y: 8 })
        .accessibilityText($r('app.string.action_back'))
        .onClick(() => this.handleBack())
      }
    }
    .width('100%')
    .height(SETTINGS_COMPACT_TITLE_HEIGHT)
    .clip(false)
    .hitTestBehavior(HitTestMode.Transparent)
  }

  @Builder
  private CompactPageHeader() {
    Column() {
      Column()
        .width('100%')
        .height(this.px2vp(this.topAvoidHeight))

      Row({ space: 6 }) {
        Button() {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(20)
            .fontColor([$r('app.color.text_primary')])
        }
        .type(ButtonType.Normal)
        .stateEffect(false)
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(Color.Transparent)
        .onClick(() => {
          this.handleBack()
        })

        Text($r('app.string.model_manage_title'))
          .font(getSettingsTypography().pageTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        this.BillingQuickFillCapsule(36, false)

        Button() {
          SymbolGlyph($r('sys.symbol.wand_and_stars'))
            .fontSize(18)
            .fontColor([$r('app.color.text_primary')])
        }
        .type(ButtonType.Circle)
        .width(36)
        .height(36)
        .backgroundColor(getAppUiState().themePrimaryLight)
        .onClick(() => {
          this.matchAllIcons()
        })

        Button() {
          SymbolGlyph($r('sys.symbol.plus_circle'))
            .fontSize(18)
            .fontColor([$r('app.color.text_primary')])
        }
        .type(ButtonType.Circle)
        .width(36)
        .height(36)
        .backgroundColor(getAppUiState().themePrimaryLight)
        .onClick(() => {
          this.openCreateProvider()
        })
      }
      .width('100%')
      .height(56)
      .padding({ left: 8, right: 12 })
      .alignItems(VerticalAlign.Center)

      Column()
        .width('100%')
        .height(this.getCompactTitleBarMaskExtraHeight())
        .backgroundColor(withColorAlpha(getAppUiState().themeBackground, '00'))
        .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
    }
    .width('100%')
    .backgroundColor(withColorAlpha(getAppUiState().themeBackground, 'E6'))
    .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
    .renderGroup(true)
  }

  @Builder
  CompactManageBody() {
    Column() {
      if (this.shouldUseFloatingStatusTabs()) {
        this.FloatingManageTabs()
      } else {
        this.ProviderListPane(false)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(getAppPageBackgroundColor())
  }

  @Builder
  private DrawnManageTab(index: number) {
    if (index === 0) {
      this.FloatingStatusTabBuilder(ProviderManageTabKey.ENABLED, $r('sys.symbol.checkmark_circle'),
        $r('app.string.provider_tab_enabled'))
    }
    else {
      this.FloatingStatusTabBuilder(ProviderManageTabKey.DISABLED, $r('sys.symbol.xmark_circle'),
        $r('app.string.provider_tab_disabled'))
    }
  }

  @Builder
  private FloatingManageTabs() {
    Stack({ alignContent: Alignment.Bottom }) {
      HdsTabs({ barPosition: BarPosition.End, index: this.getCurrentTabIndex() }) {
        TabContent() {
          this.FloatingProviderList(ProviderManageTabKey.ENABLED, this.enabledProviderListScroller)
        }
        .tabBar(this.FloatingStatusTabBuilder(ProviderManageTabKey.ENABLED, $r('sys.symbol.checkmark_circle'),
          $r('app.string.provider_tab_enabled')))

        TabContent() {
          this.FloatingProviderList(ProviderManageTabKey.DISABLED, this.disabledProviderListScroller)
        }
        .tabBar(this.FloatingStatusTabBuilder(ProviderManageTabKey.DISABLED, $r('sys.symbol.xmark_circle'),
          $r('app.string.provider_tab_disabled')))
      }
      .width('100%')
      .height('100%')
      .barMode(BarMode.Fixed)
      .barHeight(shouldUseDrawnNavigation() ? 0 : MODEL_MANAGE_FLOATING_TAB_BAR_HEIGHT)
      .barOverlap(true)
      .barPosition(BarPosition.End)
      .vertical(false)
      .scrollable(false)
      .animationDuration(300)
      .barFloatingStyle(shouldUseDrawnNavigation() ? undefined : {
        barBottomMargin: this.getFloatingTabBottomMargin(),
        barSideMargin: MODEL_MANAGE_FLOATING_TAB_BAR_SIDE_MARGIN,
        barWidth: {
          smallWidth: MODEL_MANAGE_FLOATING_TAB_BAR_WIDTH,
          mediumWidth: MODEL_MANAGE_FLOATING_TAB_BAR_WIDTH,
          largeWidth: MODEL_MANAGE_FLOATING_TAB_BAR_WIDTH
        },
        gradientMask: { maskColor: Color.Transparent },
        systemMaterialEffect: getHdsSystemMaterialEffect()
      })
      .attributeModifier(shouldUseDrawnNavigation() ? new DrawnTabsContentModifier() : new HdsTabsBlurModifier())
      .onChange((index: number) => {
        this.currentTabKey = this.getTabKeyByIndex(index)
      })
      if (shouldUseDrawnNavigation()) {
        DrawnFloatingTabBar({
          tabCount: 2,
          selectedIndex: this.getCurrentTabIndex(),
          barWidth: MODEL_MANAGE_FLOATING_TAB_BAR_WIDTH,
          barHeight: MODEL_MANAGE_FLOATING_TAB_BAR_HEIGHT,
          itemContent: (index: number): void => this.DrawnManageTab(index),
          onSelect: (index: number) => {
            this.currentTabKey = this.getTabKeyByIndex(index)
          }
        })
        .margin({ bottom: this.getFloatingTabBottomMargin() })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private FloatingStatusTabBuilder(tabKey: ProviderManageTabKey, icon: Resource, title: Resource) {
    Column({ space: getAppUiState().hideNavBarLabels ? 0 : 2 }) {
      SymbolGlyph(icon)
        .fontSize(getAppUiState().hideNavBarLabels ? 24 : 21)
        .fontColor([this.currentTabKey === tabKey ? (shouldUseDrawnNavigation() ? Color.White : this.themePrimary) : $r('app.color.text_secondary')])

      Text(title)
        .height(getAppUiState().hideNavBarLabels ? 0 : undefined)
        .opacity(getAppUiState().hideNavBarLabels ? 0 : 1)
        .fontSize(10)
        .fontWeight(this.currentTabKey === tabKey ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.currentTabKey === tabKey ? (shouldUseDrawnNavigation() ? Color.White : this.themePrimary) : $r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private ProviderSectionHeader(title: Resource, count: number, isFirstSection: boolean) {
    Row({ space: 6 }) {
      Text(title)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))

      Text(`${count}`)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_tertiary'))
        .fontFeature('tnum')
        .padding({ left: 7, right: 7, top: 2, bottom: 2 })
        .borderRadius(9)
        .backgroundColor(getAppUiState().isDarkMode ? '#18FFFFFF' : '#0B000000')
    }
    .width('100%')
    .padding({
      left: 20,
      right: 20,
      top: isFirstSection ? 4 : 12,
      bottom: 6
    })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private ProviderListCardRow(provider: ModelProvider) {
    ListItem({ style: ListItemStyle.NONE }) {
      ProviderCardItem({
        provider: provider,
        searchKeywords: this.searchKeywords,
        active: !this.detailCreateMode && this.selectedProviderId === provider.id,
        onCardClick: () => {
          this.openProviderDetail(provider.id)
        },
        onToggleEnabled: () => {
          this.toggleProviderEnabled(provider)
        }
      })
    }
    .margin({ left: 16, right: 16 })
    .borderRadius(LIST_MATERIAL_CARD_RADIUS)
    .clip(false)
  }

  @Builder
  private FloatingProviderList(tabKey: ProviderManageTabKey, scroller: ListScroller) {
    List({ space: 8, scroller: scroller }) {
      ListItem() {
        Column()
          .width('100%')
          .height(this.getFloatingListTopSpacerHeight())
      }
      .focusable(false)
      .selectable(false)

      if (this.isLoading) {
        ListItem() {
          this.LoadingView()
        }
      } else {
        if (tabKey === ProviderManageTabKey.ENABLED) {
          Repeat<ModelProvider>(this.getProviderListDataSourceByTab(tabKey))
            .each((obj: RepeatItem<ModelProvider>) => {
              this.ProviderListCardRow(obj.item)
            })
            .key((item: ModelProvider) => item.id)
            .virtualScroll({ totalCount: this.getProviderListDataSourceByTab(tabKey).length })
            .onMove((from: number, to: number) => {
              if (this.searchKeywords.trim() !== '') {
                return
              }
              this.allProviders = reorderProvidersWithinTab(this.allProviders, tabKey, from, to)
              this.saveOrder()
            })
        } else {
          if (this.getFilteredProvidersByTabAndCategory(tabKey, ProviderCategory.STANDARD).length > 0) {
            ListItem() {
              this.ProviderSectionHeader(
                $r('app.string.provider_section_standard'),
                this.getFilteredProvidersByTabAndCategory(tabKey, ProviderCategory.STANDARD).length,
                true
              )
            }
            .focusable(false)
            .selectable(false)

            ForEach(this.getFilteredProvidersByTabAndCategory(tabKey, ProviderCategory.STANDARD),
              (provider: ModelProvider) => {
                this.ProviderListCardRow(provider)
              }, (item: ModelProvider) => item.id)
              .onMove((from: number, to: number) => {
                if (this.searchKeywords.trim() !== '') {
                  return
                }
                this.allProviders = reorderProvidersWithinTabAndCategory(
                  this.allProviders, tabKey, ProviderCategory.STANDARD, from, to
                )
                this.saveOrder()
              })
          }

          if (this.getFilteredProvidersByTabAndCategory(tabKey, ProviderCategory.CODING_PLAN).length > 0) {
            ListItem() {
              this.ProviderSectionHeader(
                $r('app.string.provider_section_coding_plan'),
                this.getFilteredProvidersByTabAndCategory(tabKey, ProviderCategory.CODING_PLAN).length,
                this.getFilteredProvidersByTabAndCategory(tabKey, ProviderCategory.STANDARD).length === 0
              )
            }
            .focusable(false)
            .selectable(false)

            ForEach(this.getFilteredProvidersByTabAndCategory(tabKey, ProviderCategory.CODING_PLAN),
              (provider: ModelProvider) => {
                this.ProviderListCardRow(provider)
              }, (item: ModelProvider) => item.id)
              .onMove((from: number, to: number) => {
                if (this.searchKeywords.trim() !== '') {
                  return
                }
                this.allProviders = reorderProvidersWithinTabAndCategory(
                  this.allProviders, tabKey, ProviderCategory.CODING_PLAN, from, to
                )
                this.saveOrder()
              })
          }
        }

        if (this.searchKeywords.trim() !== '' && this.getFilteredProvidersByTab(tabKey).length === 0) {
          ListItem() {
            Column() {
              SymbolGlyph($r('sys.symbol.magnifyingglass'))
                .fontSize(48)
                .fontColor([$r('app.color.text_tertiary')])

              Text($r('app.string.provider_models_not_found'))
                .font(getSettingsTypography().itemTitle)
                .width('100%')
                .textAlign(TextAlign.Start)
                .fontColor(getAppUiState().themeTextPrimary)
                .margin({ top: 16 })

              Text($r('app.string.search_try_other_keywords'))
                .font(getSettingsTypography().subtitle)
                .width('100%')
                .textAlign(TextAlign.Start)
                .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                .fontColor($r('app.color.text_caption'))
                .margin({ top: 4 })
            }
            .width('100%')
            .padding({ top: 60, bottom: 60 })
            .justifyContent(FlexAlign.Center)
          }
        }
      }

      ListItem() {
        Column().height(this.getFloatingTabBottomInset())
      }
      .focusable(false)
      .selectable(false)
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .cachedCount(this.getProviderListCachedCountByTab(tabKey))
    .backgroundColor(getAppPageBackgroundColor())
  }

  @Builder
  ProviderListPane(isExpandedPane: boolean) {
    if (!isExpandedPane && !this.isEmbeddedSettingsDetailPane()) {
      List({ space: 8, scroller: this.providerListScroller }) {
        ListItem() {
          Column()
            .width('100%')
            .height(this.getCompactContentTopPadding())
        }
        .focusable(false)
        .selectable(false)

        ListItem() {
          this.ProviderStatusTabs(false)
        }
        .focusable(false)
        .selectable(false)

        if (this.isLoading) {
          ListItem() {
            this.LoadingView()
          }
        } else {
          if (this.currentTabKey === ProviderManageTabKey.ENABLED) {
            Repeat<ModelProvider>(this.getProviderListDataSource())
              .each((obj: RepeatItem<ModelProvider>) => {
                this.ProviderListCardRow(obj.item)
              })
              .key((item: ModelProvider) => item.id)
              .virtualScroll({ totalCount: this.getProviderListDataSource().length })
              .onMove((from: number, to: number) => {
                if (this.searchKeywords.trim() !== '') {
                  return
                }
                this.allProviders = reorderProvidersWithinTab(this.allProviders, this.currentTabKey, from, to)
                this.saveOrder()
              })
          } else {
            if (this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.STANDARD).length > 0) {
              ListItem() {
                this.ProviderSectionHeader(
                  $r('app.string.provider_section_standard'),
                  this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.STANDARD).length,
                  true
                )
              }
              .focusable(false)
              .selectable(false)

              ForEach(this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.STANDARD),
                (provider: ModelProvider) => {
                  this.ProviderListCardRow(provider)
                }, (item: ModelProvider) => item.id)
                .onMove((from: number, to: number) => {
                  if (this.searchKeywords.trim() !== '') {
                    return
                  }
                  this.allProviders = reorderProvidersWithinTabAndCategory(
                    this.allProviders, this.currentTabKey, ProviderCategory.STANDARD, from, to
                  )
                  this.saveOrder()
                })
            }

            if (this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.CODING_PLAN).length > 0) {
              ListItem() {
                this.ProviderSectionHeader(
                  $r('app.string.provider_section_coding_plan'),
                  this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.CODING_PLAN).length,
                  this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.STANDARD).length === 0
                )
              }
              .focusable(false)
              .selectable(false)

              ForEach(this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.CODING_PLAN),
                (provider: ModelProvider) => {
                  this.ProviderListCardRow(provider)
                }, (item: ModelProvider) => item.id)
                .onMove((from: number, to: number) => {
                  if (this.searchKeywords.trim() !== '') {
                    return
                  }
                  this.allProviders = reorderProvidersWithinTabAndCategory(
                    this.allProviders, this.currentTabKey, ProviderCategory.CODING_PLAN, from, to
                  )
                  this.saveOrder()
                })
            }
          }

          if (this.searchKeywords.trim() !== '' && this.getFilteredProviders().length === 0) {
            ListItem() {
              Column() {
                SymbolGlyph($r('sys.symbol.magnifyingglass'))
                  .fontSize(48)
                  .fontColor([$r('app.color.text_tertiary')])

                Text($r('app.string.provider_models_not_found'))
                  .font(getSettingsTypography().itemTitle)
                  .width('100%')
                  .textAlign(TextAlign.Start)
                  .fontColor(getAppUiState().themeTextPrimary)
                  .margin({ top: 16 })

                Text($r('app.string.search_try_other_keywords'))
                  .font(getSettingsTypography().subtitle)
                  .width('100%')
                  .textAlign(TextAlign.Start)
                  .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                  .fontColor($r('app.color.text_caption'))
                  .margin({ top: 4 })
              }
              .width('100%')
              .padding({ top: 60, bottom: 60 })
              .justifyContent(FlexAlign.Center)
            }
          }
        }

        ListItem() {
          Column().height(100)
        }
        .focusable(false)
        .selectable(false)
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .cachedCount(this.getProviderListCachedCount())
      .backgroundColor(getAppPageBackgroundColor())
    } else {
      this.ProviderListPaneContent(isExpandedPane)
    }
  }

  @Builder
  private ProviderListPaneContent(isExpandedPane: boolean) {
    Column() {
      this.ProviderStatusTabs(isExpandedPane)

      if (this.isLoading) {
        this.LoadingView()
      } else {
        List({ space: 8, scroller: this.providerListScroller }) {
          if (this.currentTabKey === ProviderManageTabKey.ENABLED) {
            Repeat<ModelProvider>(this.getProviderListDataSource())
              .each((obj: RepeatItem<ModelProvider>) => {
                this.ProviderListCardRow(obj.item)
              })
              .key((item: ModelProvider) => item.id)
              .virtualScroll({ totalCount: this.getProviderListDataSource().length })
              .onMove((from: number, to: number) => {
                if (this.searchKeywords.trim() !== '') {
                  return
                }
                this.allProviders = reorderProvidersWithinTab(this.allProviders, this.currentTabKey, from, to)
                this.saveOrder()
              })
          } else {
            if (this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.STANDARD).length > 0) {
              ListItem() {
                this.ProviderSectionHeader(
                  $r('app.string.provider_section_standard'),
                  this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.STANDARD).length,
                  true
                )
              }
              .focusable(false)
              .selectable(false)

              ForEach(this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.STANDARD),
                (provider: ModelProvider) => {
                  this.ProviderListCardRow(provider)
                }, (item: ModelProvider) => item.id)
                .onMove((from: number, to: number) => {
                  if (this.searchKeywords.trim() !== '') {
                    return
                  }
                  this.allProviders = reorderProvidersWithinTabAndCategory(
                    this.allProviders, this.currentTabKey, ProviderCategory.STANDARD, from, to
                  )
                  this.saveOrder()
                })
            }

            if (this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.CODING_PLAN).length > 0) {
              ListItem() {
                this.ProviderSectionHeader(
                  $r('app.string.provider_section_coding_plan'),
                  this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.CODING_PLAN).length,
                  this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.STANDARD).length === 0
                )
              }
              .focusable(false)
              .selectable(false)

              ForEach(this.getFilteredProvidersByTabAndCategory(this.currentTabKey, ProviderCategory.CODING_PLAN),
                (provider: ModelProvider) => {
                  this.ProviderListCardRow(provider)
                }, (item: ModelProvider) => item.id)
                .onMove((from: number, to: number) => {
                  if (this.searchKeywords.trim() !== '') {
                    return
                  }
                  this.allProviders = reorderProvidersWithinTabAndCategory(
                    this.allProviders, this.currentTabKey, ProviderCategory.CODING_PLAN, from, to
                  )
                  this.saveOrder()
                })
            }
          }

          if (this.searchKeywords.trim() !== '' && this.getFilteredProviders().length === 0) {
            ListItem() {
              Column() {
                SymbolGlyph($r('sys.symbol.magnifyingglass'))
                  .fontSize(48)
                  .fontColor([$r('app.color.text_tertiary')])

                Text($r('app.string.provider_models_not_found'))
                  .font(getSettingsTypography().itemTitle)
                  .width('100%')
                  .textAlign(TextAlign.Start)
                  .fontColor(getAppUiState().themeTextPrimary)
                  .margin({ top: 16 })

                Text($r('app.string.search_try_other_keywords'))
                  .font(getSettingsTypography().subtitle)
                  .width('100%')
                  .textAlign(TextAlign.Start)
                  .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                  .fontColor($r('app.color.text_caption'))
                  .margin({ top: 4 })
              }
              .width('100%')
              .padding({ top: 60, bottom: 60 })
              .justifyContent(FlexAlign.Center)
            }
          }

          ListItem() {
            Column().height(100)
          }
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .cachedCount(this.getProviderListCachedCount())
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppPageBackgroundColor())
  }

  @Builder
  private ProviderStatusTabBar(title: Resource, tabKey: ProviderManageTabKey) {
    Stack({ alignContent: Alignment.TopStart }) {
      ImmersiveButtonSurface({
        materialFactory: () => (createAppImmersiveMaterial({
          applyShadow: true,
          interactive: true,
          lightEffect: { color: Color.White }
        })),
        fallbackShadow: true,
        cornerRadius: 20
      }) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          Row() {
            Text(title)
              .fontSize(14)
              .fontWeight(this.currentTabKey === tabKey ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.currentTabKey === tabKey ? this.themeUserBubbleText : $r('app.color.text_secondary'))
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .borderRadius(20)
          .backgroundColor(this.currentTabKey === tabKey ? this.themePrimary : Color.Transparent)
        }
        .height(40)
        .padding(0)
        .borderRadius(20)
        .clip(true)
        .backgroundColor(Color.Transparent)
        .onClick(() => {
          if (this.currentTabKey !== tabKey) {
            this.currentTabKey = tabKey
          }
        })
        .width('100%')
      }
    }
    .layoutWeight(1)
    .height(40)
    .clip(false)
  }

  @Builder
  private ProviderStatusTabs(isExpandedPane: boolean) {
    Row() {
      Row({ space: 8 }) {
        this.ProviderStatusTabBar($r('app.string.provider_tab_enabled'), ProviderManageTabKey.ENABLED)
        this.ProviderStatusTabBar($r('app.string.provider_tab_disabled'), ProviderManageTabKey.DISABLED)
      }
      .width(this.windowWidthVp >= 600 ? 184 : 168)
      .height(40)
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(Color.Transparent)
    .padding({ top: isExpandedPane ? 16 : 8, bottom: 8 })
  }

  @Builder
  EmbeddedProviderDetailPage() {
    ProviderDetailPanel({
      providerId: this.selectedProviderId,
      isCreateMode: this.detailCreateMode,
      closeOnSave: true,
      closeOnModelsSelected: false,
      presentationMode: ProviderDetailPresentationMode.DETAIL_PANE,
      onProviderChanged: (providerId: string, wasCreateMode: boolean) => {
        this.refreshFromCache()
        if (wasCreateMode) {
          this.detailCreateMode = false
          this.selectedProviderId = providerId
        }
      },
      onClose: () => {
        this.requestCloseProviderDetail()
      }
    })
  }

  private getManageMenus(): Array<HdsNavigationMenuItemOptions> {
    const addIcon = new SymbolGlyphModifier($r('sys.symbol.plus_circle'))
    addIcon.fontSize(20)
    addIcon.fontColor([$r('app.color.text_primary')])

    const matchIconsIcon = new SymbolGlyphModifier($r('sys.symbol.wand_and_stars'))
    matchIconsIcon.fontSize(20)
    matchIconsIcon.fontColor([$r('app.color.text_primary')])

    const menus: Array<HdsNavigationMenuItemOptions> = [
      {
        content: {
          label: $r('app.string.match_icons'),
          icon: matchIconsIcon,
          isEnabled: !this.isMatchingIcons,
          action: () => {
            this.matchAllIcons()
          }
        }
      },
      {
        content: {
          label: $r('app.string.add_custom_provider'),
          icon: addIcon,
          action: () => {
            this.openCreateProvider()
          }
        }
      }
    ]
    return menus
  }

  @Builder
  LoadingView() {
    Column() {
      LoadingProgress()
        .width(48)
        .height(48)
        .color(this.themePrimary)

      Text($r('app.string.loading'))
        .fontSize(14)
        .fontColor($r('app.color.text_secondary'))
        .margin({ top: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  private getFilteredModels(models: ModelInfo[]): ModelInfo[] {
    if (!this.searchKeywords) {
      return models
    }
    return models.filter(m => m.name.toLowerCase().includes(this.searchKeywords.toLowerCase()))
  }

  // 检查供应商是否匹配搜索关键词
  private matchesSearch(provider: ModelProvider): boolean {
    if (this.searchKeywords.trim() === '') {
      return true
    }
    // 检查供应商名称或模型名称是否匹配
    if (provider.name.toLowerCase().includes(this.searchKeywords.toLowerCase())) {
      return true
    }
    return this.getFilteredModels(provider.models).length > 0
  }

  // 切换供应商启用/停用状态
  private async toggleProviderEnabled(provider: ModelProvider): Promise<void> {
    const newStatus = !provider.isConnected
    provider.isConnected = newStatus

    // 异步持久化到数据库
    await this.providerViewModel.updateProviderEnabled(provider.id, newStatus)

    this.showManageToast(newStatus ? $r('app.string.provider_enabled') : $r('app.string.provider_disabled'))
  }

  // 一键同步模型能力并匹配图标
  private async matchAllIcons(): Promise<void> {
    if (this.isMatchingIcons) {
      return
    }
    this.isMatchingIcons = true
    this.showManageToast($r('app.string.matching_icons'))

    const matcher = ModelCapabilityMatcher.getInstance()
    const capabilityCacheLoaded = await matcher.loadCache()

    const iconCache = IconDownloadCache.getInstance()
    let matchedCount = 0
    let capabilityMatchedCount = 0
    let totalModels = 0
    // 去重：同一 logoUrl 只下载一次
    const downloadedUrls = new Set<string>()

    for (let i = 0; i < this.allProviders.length; i++) {
      const provider = this.allProviders[i]
      let providerCapabilityMatched = 0
      for (let j = 0; j < provider.models.length; j++) {
        if (matcher.applyModelCapabilities(provider.models[j], provider, capabilityCacheLoaded)) providerCapabilityMatched++
        totalModels++
        const logoUrl = resolveLobeModelIconUrl(provider.models[j].id, provider.id)
        if (logoUrl !== '') {
          matchedCount++
          if (!downloadedUrls.has(logoUrl)) {
            downloadedUrls.add(logoUrl)
            const cached = iconCache.getCachedIconUri(logoUrl)
            if (cached === '') {
              await iconCache.downloadAndCache(logoUrl)
            }
          }
        }
      }

      capabilityMatchedCount += providerCapabilityMatched
      if (providerCapabilityMatched > 0) {
        await this.providerViewModel.saveProvider(provider)
      }
    }

    // 触发 UI 刷新
    this.allProviders = [...this.allProviders]
    this.showManageToast(`已同步 ${capabilityMatchedCount}/${totalModels} 个模型能力，匹配 ${matchedCount}/${totalModels} 个模型图标`)
    this.isMatchingIcons = false
  }
}

@ComponentV2
struct ProviderCardItem {
  @Param provider: ModelProvider = new ModelProvider('', '', ProviderType.CUSTOM, '', $r('app.color.brand_custom'))
  @Param searchKeywords: string = ''
  @Param active: boolean = false
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }
  @Event onCardClick: () => void = () => {}
  @Event onToggleEnabled: () => void = () => {}

  private getEnabledCount(): string {
    const enabled = this.provider.models.filter(m => m.isEnabled).length
    return `${enabled}/${this.provider.models.length}`
  }

  build() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column() {
        Row() {
          // ① 拖拽手柄 — 不消费长按，长按可穿透到 ListItem 触发拖拽
          if (this.searchKeywords.trim() === '') {
            Column() {
              SymbolGlyph($r('sys.symbol.line_3_horizontal'))
                .fontSize(16)
                .fontColor([$r('app.color.text_tertiary')])
            }
            .width(28)
            .height(28)
            .justifyContent(FlexAlign.Center)
            .margin({ right: 4 })
          }

          // ② 内容区域 — 消费长按事件，阻止拖拽穿透
          Row() {
            ProviderIcon({
              iconType: this.provider.iconType,
              iconPath: this.provider.iconPath,
              textIcon: this.provider.textIcon,
              textIconBgColor: this.provider.textIconBgColor,
              customImagePath: this.provider.customImagePath,
              textIconDisplayMode: resolveProviderTextIconDisplayMode(this.provider.isConnected),
              iconSize: 24,
              radius: 6,
              bgColor: getAppUiState().themePrimaryLight,
              brandColor: this.provider.brandColor,
              fallbackSymbol: $r('sys.symbol.cloud'),
              fallbackColor: $r('app.color.text_tertiary')
            })
              .margin({ right: 8 })

            Text(this.provider.name)
              .font(getSettingsTypography().itemTitle)
              .fontColor(this.provider.isConnected ? getAppUiState().themeTextPrimary : $r('app.color.text_tertiary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)

            Text(` (${this.getEnabledCount()})`)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_tertiary'))

            Blank()

            // Toggle 开关
            Toggle({ type: ToggleType.Switch, isOn: this.provider.isConnected })
              .selectedColor(this.themePrimary)
              .systemMaterial(createAppImmersiveMaterial())
              .switchPointColor(Color.White)
              .onChange((isOn: boolean) => {
                if (this.provider.isConnected !== isOn) {
                  this.onToggleEnabled()
                }
              })

            // 状态圆点：绿色=启用，灰色=停用
            Column()
              .width(8)
              .height(8)
              .borderRadius(4)
              .backgroundColor(this.provider.isConnected ? '#4CAF50' : '#BDBDBD')
              .margin({ left: 12 })

            // 跳转箭头
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(16)
              .fontColor([$r('app.color.text_tertiary')])
              .margin({ left: 4 })
          }
          .layoutWeight(1)
          .gesture(LongPressGesture().onAction(() => {
            // 空实现：仅消费长按事件，阻止穿透到 ListItem 触发拖拽
          }))
        }
        .width('100%')
        .padding({ left: 12, right: 16, top: 16, bottom: 16 })
        .onClick(() => {
          this.onCardClick()
        })
      }
      .width('100%')
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .clip(true)
      .backgroundColor(this.active ? withColorAlpha(this.themePrimary, '14') : Color.Transparent)
    }
  }
}

@Builder
export function ModelManagePageBuilder(name: string, param: Object) {
  NavDestination() {
    ModelManagePage()
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    modelManagePagePathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (tryHandleModelManageInternalBack()) {
      return true
    }
    if (modelManagePagePathStack !== null && modelManagePagePathStack.size() > 0) {
      modelManagePagePathStack.pop()
      return true
    }
    return false
  })
}

export function tryHandleModelManageInternalBack(): boolean {
  if (modelManageInternalBackHandler === null) {
    return false
  }
  return modelManageInternalBackHandler()
}
