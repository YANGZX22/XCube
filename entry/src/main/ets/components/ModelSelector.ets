import { getSettingsTypography, SETTINGS_SUBTITLE_LINE_HEIGHT } from './settings/SettingsTypography'
import { ModelFilterSearchField } from './ModelFilterSearchField'
import { ModelListMaterialHost } from './ModelListMaterialHost'
import { ImmersiveButtonSurface } from './ImmersiveButtonSurface'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { createStaticMaterial } from '../utils/WrappedMaterialSupport'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { ModelProvider, ModelInfo } from '../models/ChatModels'
import {
  ModelRowGroupPosition,
  ModelRowRadius,
  ModelSelectorBuildResult,
  ModelSelectorModelRow,
  ModelSelectorProviderGroup,
  ModelSelectorRow,
  ModelSelectorRowType,
  buildModelSelectorRows
} from '../config/ModelListProjection'
import { FavoriteModelsService, getFavoriteModelsService } from '../services/FavoriteModelsService'
import { ProviderIcon } from './ProviderIcon'
import { buildModelIconRenderData, ModelIconRenderData } from '../utils/ModelIconRenderUtils'
import { getAppUiState } from '../state/AppUiState'

interface ProviderHeaderParams {
  provider: ModelProvider
  modelCount: number
  isFirst: boolean
}

interface SelectorRowParams {
  row: ModelSelectorModelRow
}

@ComponentV2
export struct ModelSelectorContent {
  @Param currentModelId: string = ''
  @Param currentProviderId: string = ''
  @Param providers: ModelProvider[] = []
  @Param showEditEntry: boolean = true
  @Param showFavoriteActions: boolean = true
  @Param showFavoriteFilter: boolean = true
  @Param showProviderChips: boolean = true
  @Param showClearSelectionOption: boolean = false
  @Param clearSelectionText: string | Resource = $r('app.string.default_model_clear_selection')
  @Param searchPlaceholder: string | Resource = $r('app.string.filter_models_placeholder')
  @Param includeModelIdInSearch: boolean = false
  @Param emptyStateMode: string = 'chat'
  @Param emptyTitleText: ResourceStr = ''
  @Param emptyDescriptionText: ResourceStr = ''
  @Param immersiveMaterial: boolean = false
  @Param hasListHeaderContent: boolean = false
  @BuilderParam listHeaderContent: () => void = this.EmptyListHeader

  @Local searchKeywords: string = ''
  @Local showFavoritesOnly: boolean = false
  @Local activeProviderId: string = ''
  @Local hasEnabledModels: boolean = false
  @Local hasFavoriteModels: boolean = false
  @Local hasFilteredModels: boolean = false

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }
  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }
  private get favoriteAccentColor(): Resource {
    return $r('app.color.status_error')
  }
  private get favoriteFilterActiveBackground(): string {
    return this.isDarkMode ? 'rgba(239, 68, 68, 0.20)' : 'rgba(239, 68, 68, 0.10)'
  }

  @Event onSelectModel: (providerId: string, modelId: string, modelName: string) => void =
    (_providerId: string, _modelId: string, _modelName: string): void => {}
  @Event onLongPressModel: (model: ModelInfo, provider: ModelProvider) => void =
    (_model: ModelInfo, _provider: ModelProvider): void => {}
  @Event onClearSelection: () => void = (): void => {}

  private favoriteService: FavoriteModelsService = getFavoriteModelsService()
  @Local private rows: ModelSelectorRow[] = []
  @Local private providerGroups: ModelSelectorProviderGroup[] = []
  @Local private favoriteKeySet: Set<string> = new Set<string>()
  private iconRenderCache: Map<string, ModelIconRenderData> = new Map<string, ModelIconRenderData>()
  private favoriteLoadRequestId: number = 0
  private favoriteMutationVersion: number = 0

  @Builder
  private EmptyListHeader() {}

  @Computed
  private get displayedGroups(): ModelSelectorProviderGroup[] {
    if (this.activeProviderId === '') {
      return this.providerGroups
    }
    return this.providerGroups.filter((group: ModelSelectorProviderGroup): boolean =>
      group.provider.id === this.activeProviderId)
  }

  @Computed
  private get displayedRows(): ModelSelectorRow[] {
    if (this.activeProviderId === '') {
      return this.rows
    }
    return this.rows.filter((row: ModelSelectorRow): boolean => row.provider.id === this.activeProviderId)
  }

  private isModelFavorite(providerId: string, modelId: string): boolean {
    return this.favoriteKeySet.has(`${providerId}::${modelId}`)
  }

  aboutToAppear(): void {
    if (!this.showFavoriteFilter) {
      this.showFavoritesOnly = false
    }
    this.rebuildRows()
    if (this.showFavoriteActions || this.showFavoriteFilter) {
      this.loadFavorites()
    }
  }

  @Monitor('providers')
  onProvidersChanged(): void {
    this.iconRenderCache.clear()
    this.rebuildRows()
  }

  private async loadFavorites(): Promise<void> {
    const requestId = this.favoriteLoadRequestId + 1
    this.favoriteLoadRequestId = requestId
    const mutationVersionAtStart = this.favoriteMutationVersion
    await this.favoriteService.load()
    if (requestId !== this.favoriteLoadRequestId) {
      return
    }
    if (mutationVersionAtStart !== this.favoriteMutationVersion) {
      return
    }
    this.syncFavoriteKeysFromService()
  }

  private async toggleFavorite(model: ModelInfo, provider: ModelProvider): Promise<void> {
    this.favoriteMutationVersion = this.favoriteMutationVersion + 1
    const key = this.favoriteService.getFavoriteKey(provider.id, model.id)
    const previousSet = this.favoriteKeySet
    const nextSet = new Set<string>(this.favoriteKeySet)
    const willFavorite = !nextSet.has(key)
    if (willFavorite) {
      nextSet.add(key)
    } else {
      nextSet.delete(key)
    }
    this.setFavoriteKeys(nextSet)

    try {
      if (willFavorite) {
        await this.favoriteService.addFavorite(model.id, provider.id, model.name, provider.name)
      } else {
        await this.favoriteService.removeFavorite(model.id, provider.id)
      }
      this.syncFavoriteKeysFromService()
    } catch (error) {
      console.error('ModelSelectorContent', `[toggleFavorite] failed: ${JSON.stringify(error)}`)
      this.setFavoriteKeys(previousSet)
    }
  }

  private syncFavoriteKeysFromService(): void {
    const keys = this.favoriteService.getFavoriteKeys()
    if (keys.length !== this.favoriteKeySet.size || keys.some((key: string) => !this.favoriteKeySet.has(key))) {
      this.setFavoriteKeys(new Set<string>(keys))
    }
  }

  private setFavoriteKeys(keys: Set<string>): void {
    this.favoriteKeySet = keys
    if (this.showFavoritesOnly) {
      this.rebuildRows()
    }
  }

  private rebuildRows(): void {
    const result: ModelSelectorBuildResult = buildModelSelectorRows(
      this.providers,
      this.searchKeywords,
      this.favoriteKeySet,
      this.showFavoritesOnly,
      this.includeModelIdInSearch
    )
    this.hasEnabledModels = result.hasEnabledModels
    this.hasFavoriteModels = result.hasFavoriteModels
    this.hasFilteredModels = result.hasFilteredModels
    this.rows = result.rows
    this.providerGroups = result.groups
    if (this.activeProviderId !== '' &&
      !result.groups.some((group: ModelSelectorProviderGroup): boolean => group.provider.id === this.activeProviderId)) {
      this.activeProviderId = ''
    }
  }

  private getModelIconRenderData(modelId: string, providerId: string, modelName: string): ModelIconRenderData {
    const cacheKey = `${providerId}::${modelId}::${modelName}`
    const cached = this.iconRenderCache.get(cacheKey)
    if (cached !== undefined) {
      return cached
    }
    const renderData = buildModelIconRenderData(modelId, providerId, modelName)
    this.iconRenderCache.set(cacheKey, renderData)
    return renderData
  }

  private getModelDisplayName(model: ModelInfo): string {
    return model.name !== '' ? model.name : model.id
  }

  private hasCapabilities(model: ModelInfo): boolean {
    const cap = model.capabilities
    return cap.supportsReasoning || cap.supportsVision || cap.supportsDocuments ||
      cap.supportsTools || cap.supportsWebSearch
  }

  private shouldShowModelIdSubtitle(model: ModelInfo): boolean {
    return this.includeModelIdInSearch && model.name !== '' && model.name !== model.id
  }

  private buildRowRadius(groupPosition: ModelRowGroupPosition): ModelRowRadius {
    if (groupPosition === ModelRowGroupPosition.SINGLE) {
      return { topLeft: 16, topRight: 16, bottomLeft: 16, bottomRight: 16 }
    }
    if (groupPosition === ModelRowGroupPosition.FIRST) {
      return { topLeft: 16, topRight: 16, bottomLeft: 0, bottomRight: 0 }
    }
    if (groupPosition === ModelRowGroupPosition.LAST) {
      return { topLeft: 0, topRight: 0, bottomLeft: 16, bottomRight: 16 }
    }
    return { topLeft: 0, topRight: 0, bottomLeft: 0, bottomRight: 0 }
  }

  private isSelectedModel(row: ModelSelectorModelRow): boolean {
    if (row.model.id !== this.currentModelId) {
      return false
    }
    return this.currentProviderId === '' || row.provider.id === this.currentProviderId
  }

  private getRowModelDisplayName(row: ModelSelectorModelRow): string {
    return this.getModelDisplayName(row.model)
  }

  private getRowModelIconRenderData(row: ModelSelectorModelRow): ModelIconRenderData {
    return this.getModelIconRenderData(row.model.id, row.provider.id, row.model.name)
  }

  private getListCachedCount(): number {
    if (this.rows.length >= 120) {
      return 2
    }
    if (this.rows.length >= 40) {
      return 3
    }
    return 4
  }

  private getNeutralDividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  private getSelectedRowBackground(): string {
    return withColorAlpha(this.themePrimary, this.isDarkMode ? '24' : '12')
  }

  private getSelectedRowBorder(): string {
    return withColorAlpha(this.themePrimary, this.isDarkMode ? '48' : '2A')
  }

  private getChipSurfaceBackground(active: boolean): ResourceColor {
    if (active) {
      return withColorAlpha(this.themePrimary, this.isDarkMode ? '33' : '1F')
    }
    return this.immersiveMaterial ? Color.Transparent : getAppUiState().themeSurface
  }

  private getChipBorderColor(active: boolean): ResourceColor {
    if (active) {
      return withColorAlpha(this.themePrimary, this.isDarkMode ? '70' : '4D')
    }
    return this.immersiveMaterial ? Color.Transparent : getAppUiState().themePrimaryLight
  }

  build() {
    Column() {
      this.SearchBar()
      this.ProviderFilterBar()
      ModelListMaterialHost({ useMaterial: this.immersiveMaterial }) {
        this.ModelList()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  SearchBar() {
    ModelFilterSearchField({
      value: this.searchKeywords,
      placeholder: this.searchPlaceholder,
      onChange: (value: string): void => {
        this.searchKeywords = value
        this.rebuildRows()
      }
    }) {
      if (this.showFavoriteFilter) {
        Stack({ alignContent: Alignment.TopStart }) {
          ImmersiveButtonSurface({
            materialFactory: this.immersiveMaterial ? () => createStaticMaterial(
              this.showFavoritesOnly ? this.favoriteFilterActiveBackground : Color.Transparent
            ) : undefined,
            cornerRadius: undefined
          }) {
            Button({ type: ButtonType.Capsule, stateEffect: false }) {
              Row() {
                SymbolGlyph(this.showFavoritesOnly ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
                  .fontSize(14)
                  .fontColor([this.showFavoritesOnly ? this.favoriteAccentColor : $r('app.color.text_secondary')])

                Text($r('app.string.menu_favorite'))
                  .fontSize(12)
                  .fontColor(this.showFavoritesOnly ? this.favoriteAccentColor : $r('app.color.text_secondary'))
                  .margin({ left: 4 })
              }
            }
            .height(32)
            .padding({ left: 10, right: 10 })
            .backgroundColor(this.immersiveMaterial ? Color.Transparent :
              (this.showFavoritesOnly ? this.favoriteFilterActiveBackground : getAppUiState().themeSurface))
            .border({
              width: this.immersiveMaterial ? 0 : (this.showFavoritesOnly ? 1 : 0.5),
              color: this.showFavoritesOnly ? this.favoriteAccentColor : getAppUiState().themePrimaryLight
            })
            .onClick(() => {
              this.showFavoritesOnly = !this.showFavoritesOnly
              this.rebuildRows()
            })
          }
        }
        .height(32)
        .margin({ right: 4 })
        .clip(false)
      }
    }
  }

  @Builder
  private ProviderChip(providerId: string, label: ResourceStr, provider: ModelProvider | null) {
    Stack({ alignContent: Alignment.TopStart }) {
      ImmersiveButtonSurface({
        materialFactory: this.immersiveMaterial ? () => createAppImmersiveMaterial({
          materialColor: Color.Transparent,
          applyShadow: false,
          interactive: true,
          lightEffect: { color: undefined }
        }) : undefined,
        fallbackShadow: false,
        cornerRadius: 15
      }) {
        Button({ type: ButtonType.Capsule, stateEffect: false }) {
          Row({ space: 5 }) {
            if (provider !== null) {
              ProviderIcon({
                iconType: provider.iconType,
                iconPath: provider.iconPath,
                textIcon: provider.textIcon,
                textIconBgColor: provider.textIconBgColor,
                customImagePath: provider.customImagePath,
                iconSize: 15,
                radius: 4,
                bgColor: provider.brandColor,
                brandColor: provider.brandColor,
                fallbackSymbol: $r('sys.symbol.cloud'),
                fallbackColor: Color.White
              })
            }

            Text(label)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.activeProviderId === providerId ? this.themePrimary : $r('app.color.text_secondary'))
              .maxLines(1)
              .animation({ duration: 220, curve: Curve.EaseOut })
          }
          .alignItems(VerticalAlign.Center)
        }
        .height(30)
        .padding({ left: provider !== null ? 8 : 12, right: 12 })
        .backgroundColor(this.getChipSurfaceBackground(this.activeProviderId === providerId))
        .borderRadius(15)
        .border({
          width: 0.8,
          color: this.getChipBorderColor(this.activeProviderId === providerId)
        })
        .animation({ duration: 220, curve: Curve.EaseOut })
        .onClick(() => {
          if (providerId === '') {
            this.activeProviderId = ''
          } else {
            this.activeProviderId = this.activeProviderId === providerId ? '' : providerId
          }
        })
      }
    }
    .height(30)
    .clip(false)
  }

  @Builder
  private ProviderFilterBar() {
    if (this.showProviderChips && this.providerGroups.length >= 2) {
      Row() {
        Scroll() {
          Row({ space: 8 }) {
            this.ProviderChip('', pickLocalizedText('全部', 'All'), null)

            ForEach(this.providerGroups, (group: ModelSelectorProviderGroup) => {
              this.ProviderChip(group.provider.id, group.provider.name, group.provider)
            }, (group: ModelSelectorProviderGroup): string => `chip::${group.provider.id}`)
          }
          .padding({ left: 16, right: 16, top: 2, bottom: 8 })
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .align(Alignment.Start)
      }
      .width('100%')
      .backgroundColor(Color.Transparent)
    }
  }

  @Builder
  private ClearSelectionRow() {
    Row({ space: 10 }) {
      Column() {
        SymbolGlyph($r('sys.symbol.xmark_circle'))
          .fontSize(17)
          .fontColor([$r('app.color.status_error')])
      }
      .width(32)
      .height(32)
      .borderRadius(9)
      .backgroundColor(this.isDarkMode ? 'rgba(239, 68, 68, 0.16)' : 'rgba(239, 68, 68, 0.10)')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Text(this.clearSelectionText)
        .fontSize(14.5)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.status_error'))
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 9, bottom: 9 })
    .borderRadius(14)
    .backgroundColor(this.immersiveMaterial
      ? (this.isDarkMode ? 'rgba(239, 68, 68, 0.08)' : 'rgba(239, 68, 68, 0.05)')
      : getAppUiState().themeSurface)
    .onClick(() => {
      this.onClearSelection()
    })
  }

  @Builder
  ModelList() {
    if (!this.hasListHeaderContent && (this.providers.length === 0 || !this.hasEnabledModels)) {
      this.EmptyState(false)
    } else if (!this.hasListHeaderContent && this.showFavoritesOnly && !this.hasFavoriteModels) {
      this.NoFavoriteState(false)
    } else if (!this.hasListHeaderContent && !this.hasFilteredModels) {
      this.NoResultState(false)
    } else {
      List() {
        if (this.hasListHeaderContent) {
          ListItem() {
            this.listHeaderContent()
          }
        }

        if (this.showClearSelectionOption && this.hasEnabledModels) {
          ListItem() {
            Column() {
              this.ClearSelectionRow()
            }
            .width('100%')
            .padding({
              left: this.immersiveMaterial ? 10 : 16,
              right: this.immersiveMaterial ? 10 : 16,
              top: 10,
              bottom: 4
            })
          }
        }

        if (this.providers.length === 0 || !this.hasEnabledModels) {
          ListItem() {
            this.EmptyState(true)
          }
        } else if (this.showFavoritesOnly && !this.hasFavoriteModels) {
          ListItem() {
            this.NoFavoriteState(true)
          }
        } else if (!this.hasFilteredModels || this.displayedGroups.length === 0) {
          ListItem() {
            this.NoResultState(true)
          }
        } else if (this.immersiveMaterial) {
          Repeat<ModelSelectorProviderGroup>(this.displayedGroups)
            .each((group: RepeatItem<ModelSelectorProviderGroup>) => {
              ListItemGroup({
                header: this.ProviderHeader({
                  provider: group.item.provider,
                  modelCount: group.item.modelRows.length,
                  isFirst: group.index === 0 && !this.hasListHeaderContent && !this.showClearSelectionOption
                })
              }) {
                Repeat<ModelSelectorModelRow>(group.item.modelRows)
                  .each((model: RepeatItem<ModelSelectorModelRow>) => {
                    ListItem() {
                      this.ModelRow({ row: model.item })
                    }
                  })
                  .key((row: ModelSelectorModelRow) => row.key)
                  .virtualScroll()
              }
              .divider(null)
              .margin({ bottom: 4 })
              .backgroundColor(Color.Transparent)
            })
            .key((group: ModelSelectorProviderGroup) => group.provider.id)
            .virtualScroll()
        } else {
          Repeat<ModelSelectorRow>(this.displayedRows)
            .each((entry: RepeatItem<ModelSelectorRow>) => {
              ListItem() {
                if (entry.item.type === ModelSelectorRowType.PROVIDER_HEADER) {
                  this.ProviderHeader({
                    provider: entry.item.provider,
                    modelCount: 0,
                    isFirst: entry.index === 0
                  })
                } else {
                  this.ModelRow({ row: entry.item as ModelSelectorModelRow })
                }
              }
            })
            .key((row: ModelSelectorRow) => row.key)
            .virtualScroll()
        }

        ListItem() {
          Column().height(16)
        }
      }
      .sticky(StickyStyle.None)
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .cachedCount(this.getListCachedCount())
      .nestedScroll({
        scrollForward: NestedScrollMode.SELF_ONLY,
        scrollBackward: NestedScrollMode.SELF_ONLY
      })
    }
  }

  @Builder
  ProviderHeader($$: ProviderHeaderParams) {
    Column() {
      if (!$$.isFirst && this.immersiveMaterial) {
        Divider()
          .strokeWidth(0.5)
          .color(this.getNeutralDividerColor())
          .margin({ left: 14, right: 14, bottom: 8 })
      }

      Row({ space: 8 }) {
        ProviderIcon({
          iconType: $$.provider.iconType,
          iconPath: $$.provider.iconPath,
          textIcon: $$.provider.textIcon,
          textIconBgColor: $$.provider.textIconBgColor,
          customImagePath: $$.provider.customImagePath,
          iconSize: 22,
          radius: 6,
          bgColor: $$.provider.brandColor,
          brandColor: $$.provider.brandColor,
          fallbackSymbol: $r('sys.symbol.cloud'),
          fallbackColor: Color.White
        })

        Text($$.provider.name)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        if ($$.modelCount > 0) {
          Text(`${$$.modelCount}`)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_tertiary'))
            .fontFeature('tnum')
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(999)
            .backgroundColor(this.isDarkMode ? '#14FFFFFF' : '#0B000000')
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({
      left: this.immersiveMaterial ? 14 : 20,
      right: this.immersiveMaterial ? 14 : 20,
      top: $$.isFirst ? 12 : 8,
      bottom: 6
    })
  }

  @Builder
  ModelRow($$: SelectorRowParams) {
    Column() {
      Row({ space: 8 }) {
        Row({ space: 10 }) {
          Column() {
            if (this.getRowModelIconRenderData($$.row).hasIcon()) {
              if (this.getRowModelIconRenderData($$.row).isRawfile()) {
                Image($rawfile(this.getRowModelIconRenderData($$.row).resourcePath))
                  .width(20)
                  .height(20)
                  .objectFit(ImageFit.Contain)
              } else {
                Image(this.getRowModelIconRenderData($$.row).resourcePath)
                  .width(20)
                  .height(20)
                  .objectFit(ImageFit.Contain)
              }
            } else {
              ProviderIcon({
                iconType: $$.row.provider.iconType,
                iconPath: $$.row.provider.iconPath,
                textIcon: $$.row.provider.textIcon,
                textIconBgColor: $$.row.provider.textIconBgColor,
                customImagePath: $$.row.provider.customImagePath,
                iconSize: 20,
                radius: 5,
                bgColor: $$.row.provider.brandColor,
                brandColor: $$.row.provider.brandColor,
                fallbackSymbol: $r('sys.symbol.ai_edit'),
                fallbackColor: $r('app.color.text_tertiary')
              })
            }
          }
          .width(34)
          .height(34)
          .borderRadius(10)
          .backgroundColor($r('app.color.model_icon_bg'))
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)

          Column({ space: 3 }) {
            Text(this.getRowModelDisplayName($$.row))
              .fontSize(14.5)
              .fontWeight(this.isSelectedModel($$.row) ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.isSelectedModel($$.row) ? this.themePrimary : getAppUiState().themeTextPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')

            if (this.shouldShowModelIdSubtitle($$.row.model)) {
              Text($$.row.model.id)
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }

            if (this.hasCapabilities($$.row.model)) {
              Row({ space: 5 }) {
                if ($$.row.model.capabilities.supportsReasoning) {
                  this.CapabilityIcon('sys.symbol.AI_deep_thinking')
                }
                if ($$.row.model.capabilities.supportsVision) {
                  this.CapabilityIcon('sys.symbol.ohos_photo')
                }
                if ($$.row.model.capabilities.supportsDocuments) {
                  this.CapabilityIcon('sys.symbol.pdf_doc')
                }
                if ($$.row.model.capabilities.supportsTools) {
                  this.CapabilityIcon('sys.symbol.wrench_and_screwdriver')
                }
                if ($$.row.model.capabilities.supportsWebSearch) {
                  this.CapabilityIcon('sys.symbol.ohos_wifi')
                }
              }
              .alignItems(VerticalAlign.Center)
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.onSelectModel($$.row.provider.id, $$.row.model.id, this.getRowModelDisplayName($$.row))
        })
        .gesture(LongPressGesture({ duration: 500 })
          .onAction(() => {
            if (this.showEditEntry) {
              this.onLongPressModel($$.row.model, $$.row.provider)
            }
          }))

        if (this.showEditEntry) {
          Button() {
            SymbolGlyph($r('sys.symbol.square_and_pencil'))
              .fontSize(16)
              .fontColor([$r('app.color.text_tertiary')])
          }
          .type(ButtonType.Circle)
          .width(30)
          .height(30)
          .stateEffect(false)
          .backgroundColor(Color.Transparent)
          .hitTestBehavior(HitTestMode.Block)
          .onClick(() => {
            this.onLongPressModel($$.row.model, $$.row.provider)
          })
        }

        if (this.showFavoriteActions) {
          Button() {
            SymbolGlyph(this.isModelFavorite($$.row.provider.id, $$.row.model.id)
              ? $r('sys.symbol.heart_fill')
              : $r('sys.symbol.heart'))
              .fontSize(17)
              .fontColor([this.isModelFavorite($$.row.provider.id, $$.row.model.id)
                ? $r('app.color.status_error')
                : $r('app.color.text_tertiary')])
          }
          .type(ButtonType.Circle)
          .width(30)
          .height(30)
          .stateEffect(false)
          .backgroundColor(Color.Transparent)
          .hitTestBehavior(HitTestMode.Block)
          .onClick(() => {
            this.toggleFavorite($$.row.model, $$.row.provider)
          })
        }

        if (this.isSelectedModel($$.row)) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .fontSize(20)
            .fontColor([this.themePrimary])
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 10, right: 10, top: 10, bottom: 10 })
      .backgroundColor(this.isSelectedModel($$.row)
        ? this.getSelectedRowBackground()
        : (this.immersiveMaterial ? Color.Transparent : getAppUiState().themeSurface))
      .borderRadius(this.immersiveMaterial ? 14 : this.buildRowRadius($$.row.groupPosition))
      .border({
        width: this.isSelectedModel($$.row) ? 0.5 : 0,
        color: this.isSelectedModel($$.row) ? this.getSelectedRowBorder() : Color.Transparent
      })

      if (!this.isSelectedModel($$.row) &&
        ($$.row.groupPosition === ModelRowGroupPosition.FIRST || $$.row.groupPosition === ModelRowGroupPosition.MIDDLE)) {
        Divider()
          .strokeWidth(0.5)
          .color(this.immersiveMaterial ? this.getNeutralDividerColor() : this.themePrimaryLight)
          .margin({ left: 54, right: 10 })
      }
    }
    .width('100%')
    .padding({
      left: this.immersiveMaterial ? 6 : 16,
      right: this.immersiveMaterial ? 6 : 16,
      top: this.immersiveMaterial && this.isSelectedModel($$.row) ? 2 : 0,
      bottom: this.immersiveMaterial && this.isSelectedModel($$.row) ? 2 : 0
    })
  }

  @Builder
  EmptyState(inlineInList: boolean) {
    Column({ space: 8 }) {
      Column() {
        SymbolGlyph(this.emptyStateMode === 'default'
          ? $r('sys.symbol.exclamationmark_circle')
          : $r('sys.symbol.message'))
          .fontSize(26)
          .fontColor([$r('app.color.text_tertiary')])
      }
      .width(52)
      .height(52)
      .borderRadius(16)
      .backgroundColor(this.isDarkMode ? '#14FFFFFF' : '#0A000000')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Text(this.emptyTitleText !== ''
        ? this.emptyTitleText
        : (this.emptyStateMode === 'default'
          ? $r('app.string.default_model_no_provider')
          : pickLocalizedText('暂无可用模型', 'No models available')))
        .font(getSettingsTypography().itemTitle)
        .textAlign(TextAlign.Center)
        .fontColor(getAppUiState().themeTextPrimary)
        .margin({ top: 4 })

      Text(this.emptyDescriptionText !== ''
        ? this.emptyDescriptionText
        : (this.emptyStateMode === 'default'
          ? $r('app.string.default_model_no_provider_hint')
          : pickLocalizedText('请先添加或启用 AI 服务商', 'Add or enable an AI provider first')))
        .font(getSettingsTypography().subtitle)
        .textAlign(TextAlign.Center)
        .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
        .fontColor($r('app.color.text_caption'))
        .constraintSize({ maxWidth: 280 })
    }
    .width('100%')
    .height(inlineInList ? 200 : '100%')
    .padding({ left: 24, right: 24 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  NoResultState(inlineInList: boolean) {
    Column({ space: 8 }) {
      Column() {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(26)
          .fontColor([$r('app.color.text_tertiary')])
      }
      .width(52)
      .height(52)
      .borderRadius(16)
      .backgroundColor(this.isDarkMode ? '#14FFFFFF' : '#0A000000')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Text(pickLocalizedText('未找到匹配的模型', 'No matching models'))
        .font(getSettingsTypography().itemTitle)
        .textAlign(TextAlign.Center)
        .fontColor(getAppUiState().themeTextPrimary)
        .margin({ top: 4 })

      Text(pickLocalizedText('请尝试其他关键词或切换服务商', 'Try another keyword or switch provider'))
        .font(getSettingsTypography().subtitle)
        .textAlign(TextAlign.Center)
        .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
        .fontColor($r('app.color.text_caption'))
    }
    .width('100%')
    .height(inlineInList ? 200 : '100%')
    .padding({ left: 24, right: 24 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  NoFavoriteState(inlineInList: boolean) {
    Column({ space: 8 }) {
      Column() {
        SymbolGlyph($r('sys.symbol.heart'))
          .fontSize(26)
          .fontColor([$r('app.color.text_tertiary')])
      }
      .width(52)
      .height(52)
      .borderRadius(16)
      .backgroundColor(this.isDarkMode ? '#14FFFFFF' : '#0A000000')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Text($r('app.string.favorite_models_empty_title'))
        .font(getSettingsTypography().itemTitle)
        .textAlign(TextAlign.Center)
        .fontColor(getAppUiState().themeTextPrimary)
        .margin({ top: 4 })

      Text($r('app.string.favorite_models_empty_desc'))
        .font(getSettingsTypography().subtitle)
        .textAlign(TextAlign.Center)
        .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
        .fontColor($r('app.color.text_caption'))
        .constraintSize({ maxWidth: 280 })
    }
    .width('100%')
    .height(inlineInList ? 200 : '100%')
    .padding({ left: 24, right: 24 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  CapabilityIcon(icon: string) {
    Column() {
      SymbolGlyph($r(icon))
        .fontSize(11)
        .fontColor([$r('app.color.text_tertiary')])
    }
    .width(19)
    .height(19)
    .borderRadius(6)
    .backgroundColor(this.isDarkMode ? '#12FFFFFF' : '#09000000')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }
}
