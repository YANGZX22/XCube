import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { getSettingsTypography, SETTINGS_SUBTITLE_LINE_HEIGHT } from './settings/SettingsTypography'
import { ImmersiveButtonSurface } from './ImmersiveButtonSurface'
import { ModelFilterSearchField } from './ModelFilterSearchField'
import { ModelListMaterialHost } from './ModelListMaterialHost'
import { ModelInfo } from '../models/ChatModels'
import {
  ModelRowGroupPosition,
  ModelRowRadius,
  ModelPickerBuildResult,
  buildModelPickerRows,
  resolveGroupPosition
} from '../config/ModelListProjection'
import { PickerModelGroup } from '../config/ProviderDetailShared'
import { buildModelIconRenderData, ModelIconRenderData } from '../utils/ModelIconRenderUtils'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { HdsSheetContainer } from './HdsSheetContainer'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'

interface PickerHeaderParams {
  group: PickerModelGroup
}

interface PickerRowParams {
  modelId: string
  groupPosition: ModelRowGroupPosition
}

@ComponentV2
export struct ModelPickerSheet {
  @Param availableModels: string[] = []
  @Param existingModels: ModelInfo[] = []
  @Param providerId: string = ''
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }
  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  @Local searchKeywords: string = ''
  @Local selectedIds: Set<string> = new Set<string>()
  @Local showSelectedOnly: boolean = false
  @Local activeGroupName: string = ''
  @Local selectAllEffectTrigger: number = 0
  @Local selectedOnlyEffectTrigger: number = 0

  @Event onConfirm: (selectedIds: string[]) => void = () => {}
  @Event onCancel: () => void = () => {}

  @Local private groups: PickerModelGroup[] = []
  @Local private filteredModelIds: string[] = []
  @Local private visibleModelIds: string[] = []
  private iconRenderCache: Map<string, ModelIconRenderData> = new Map<string, ModelIconRenderData>()

  @Computed
  private get activeGroup(): PickerModelGroup | undefined {
    return this.groups.find((group: PickerModelGroup) => group.name === this.activeGroupName)
  }

  @Computed
  private get displayedGroups(): PickerModelGroup[] {
    return this.activeGroup === undefined ? this.groups : [this.activeGroup]
  }

  private get displayedModelIds(): string[] {
    return this.activeGroup?.modelIds ?? this.visibleModelIds
  }

  aboutToAppear(): void {
    this.initializeSelection()
    this.rebuildRows()
  }

  private initializeSelection(): void {
    const selected = new Set<string>()
    const availableModelSet = new Set<string>(this.availableModels)
    for (let i = 0; i < this.existingModels.length; i++) {
      const modelId = this.existingModels[i].id
      if (availableModelSet.has(modelId)) {
        selected.add(modelId)
      }
    }
    this.selectedIds = selected
  }

  private rebuildRows(): void {
    const result: ModelPickerBuildResult = buildModelPickerRows(
      this.availableModels,
      this.selectedIds,
      this.searchKeywords,
      this.showSelectedOnly
    )
    this.groups = result.groups
    this.filteredModelIds = result.filteredModelIds
    this.visibleModelIds = result.visibleModelIds
    if (this.activeGroupName !== '' && !result.groups.some((group: PickerModelGroup) => group.name === this.activeGroupName)) {
      this.activeGroupName = ''
    }
  }

  private toggleModel(modelId: string): void {
    const newSet = new Set<string>(this.selectedIds)
    if (newSet.has(modelId)) {
      newSet.delete(modelId)
    } else {
      newSet.add(modelId)
    }
    this.selectedIds = newSet
    if (this.showSelectedOnly) {
      this.rebuildRows()
    }
  }

  private isSelected(modelId: string): boolean {
    return this.selectedIds.has(modelId)
  }

  private isAllSelected(): boolean {
    return this.showSelectedOnly ? this.displayedModelIds.length > 0 :
      this.filteredModelIds.length > 0 && this.selectedCountInFiltered === this.filteredModelIds.length
  }

  private toggleSelectAll(): void {
    const newSet = new Set<string>(this.selectedIds)
    const scopeModelIds = this.getSelectableModelIds()
    if (this.isAllSelected()) {
      for (let i = 0; i < scopeModelIds.length; i++) {
        newSet.delete(scopeModelIds[i])
      }
    } else {
      for (let i = 0; i < scopeModelIds.length; i++) {
        newSet.add(scopeModelIds[i])
      }
    }
    this.selectedIds = newSet
    if (this.showSelectedOnly) {
      this.rebuildRows()
    }
  }

  private toggleSelectedOnly(): void {
    if (!this.showSelectedOnly && this.selectedCountInFiltered === 0) {
      return
    }
    this.showSelectedOnly = !this.showSelectedOnly
    this.rebuildRows()
  }

  private getModelIconRenderData(modelId: string): ModelIconRenderData {
    const cached = this.iconRenderCache.get(modelId)
    if (cached !== undefined) {
      return cached
    }
    const renderData = buildModelIconRenderData(modelId, this.providerId, '')
    this.iconRenderCache.set(modelId, renderData)
    return renderData
  }

  private getListCachedCount(): number {
    if (this.displayedModelIds.length >= 120) {
      return 2
    }
    if (this.displayedModelIds.length >= 40) {
      return 3
    }
    return 4
  }

  private getSelectableModelIds(): string[] {
    return this.showSelectedOnly ? this.displayedModelIds : this.filteredModelIds
  }

  @Computed
  private get selectedCountInFiltered(): number {
    let count = 0
    const filtered = this.filteredModelIds
    const selected = this.selectedIds
    for (let i = 0; i < filtered.length; i++) {
      if (selected.has(filtered[i])) {
        count++
      }
    }
    return count
  }

  private getCurrentResultCount(): number {
    return this.showSelectedOnly ? this.displayedModelIds.length : this.filteredModelIds.length
  }

  private confirmSelection(): void {
    const selected: string[] = []
    this.selectedIds.forEach((id: string) => {
      selected.push(id)
    })
    this.onConfirm(selected)
  }

  build() {
    HdsSheetContainer({
      title: $r('app.string.select_models'),
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      showTrailing: true,
      trailingColor: this.themePrimary,
      fillHeight: true,
      onBack: (): void => {
        this.onCancel()
      },
      onTrailingClick: (): void => {
        this.confirmSelection()
      }
    }) {
      Column() {
        this.SearchBar()
        this.SelectionToolbar()
        this.GroupJumpTags()
        ModelListMaterialHost({ useMaterial: this.displayedGroups.length > 0 }) {
          this.ModelList()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
    }
  }

  @Builder
  SearchBar() {
    ModelFilterSearchField({
      value: this.searchKeywords,
      onChange: (value: string): void => {
        this.searchKeywords = value
        this.activeGroupName = ''
        this.rebuildRows()
      }
    })
  }

  private getSelectionCountText(): string {
    return pickLocalizedText(
      `已选 ${this.selectedIds.size} / ${this.availableModels.length}`,
      `${this.selectedIds.size} / ${this.availableModels.length} selected`
    )
  }

  private getNeutralDividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  private getActiveChipBackground(active: boolean): ResourceColor {
    return active ? withColorAlpha(this.themePrimary, this.isDarkMode ? '33' : '1F') : Color.Transparent
  }

  private getActiveChipBorderColor(active: boolean): ResourceColor {
    return active ? withColorAlpha(this.themePrimary, this.isDarkMode ? '70' : '4D') : Color.Transparent
  }

  @Builder
  private SelectAllToolbarButton() {
    Stack({ alignContent: Alignment.TopStart }) {
      ImmersiveButtonSurface({
        materialFactory: () => (createAppImmersiveMaterial({
          materialColor: Color.Transparent,
          applyShadow: false,
          interactive: true,
          lightEffect: { color: undefined }
        })),
        fallbackShadow: false,
        cornerRadius: 16
      }) {
        Button({ type: ButtonType.Capsule, stateEffect: false }) {
          Row({ space: 4 }) {
            SymbolGlyph(this.isAllSelected() ? $r('sys.symbol.xmark_circle') : $r('sys.symbol.checkmark_circle'))
              .fontSize(13)
              .fontColor([this.isAllSelected() ? this.themePrimary :
                (this.getCurrentResultCount() > 0 ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))])
              .symbolEffect(new ReplaceSymbolEffect(EffectScope.WHOLE), this.selectAllEffectTrigger)
              .animation({ duration: 220, curve: Curve.EaseOut })

            Text(this.isAllSelected()
              ? $r('app.string.model_picker_deselect_all')
              : $r('app.string.model_picker_select_filtered'))
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.isAllSelected() ? this.themePrimary :
                (this.getCurrentResultCount() > 0 ? $r('app.color.text_primary') : $r('app.color.text_tertiary')))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .animation({ duration: 220, curve: Curve.EaseOut })

            if (!this.isAllSelected() && this.getCurrentResultCount() > 0) {
              Text(`${this.getCurrentResultCount()}`)
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_tertiary'))
                .fontFeature('tnum')
                .maxLines(1)
            }
          }
          .alignItems(VerticalAlign.Center)
        }
        .height(32)
        .padding({ left: 11, right: 11 })
        .backgroundColor(this.getActiveChipBackground(this.isAllSelected()))
        .borderRadius(16)
        .border({
          width: 0.8,
          color: this.getActiveChipBorderColor(this.isAllSelected())
        })
        .animation({ duration: 220, curve: Curve.EaseOut })
        .enabled(this.getCurrentResultCount() > 0)
        .onClick(() => {
          if (this.getCurrentResultCount() > 0) {
            this.selectAllEffectTrigger++
            this.toggleSelectAll()
          }
        })
      }
    }
    .height(32)
    .opacity(this.getCurrentResultCount() > 0 ? 1 : 0.45)
    .clip(false)
  }

  @Builder
  private SelectedOnlyToolbarButton() {
    Stack({ alignContent: Alignment.TopStart }) {
      ImmersiveButtonSurface({
        materialFactory: () => (createAppImmersiveMaterial({
          materialColor: Color.Transparent,
          applyShadow: false,
          interactive: true,
          lightEffect: { color: undefined }
        })),
        fallbackShadow: false,
        cornerRadius: 16
      }) {
        Button({ type: ButtonType.Capsule, stateEffect: false }) {
          Row({ space: 4 }) {
            SymbolGlyph(this.showSelectedOnly ? $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.eye'))
              .fontSize(13)
              .fontColor([this.showSelectedOnly ? this.themePrimary :
                ((this.showSelectedOnly || this.selectedCountInFiltered > 0)
                  ? $r('app.color.text_primary')
                  : $r('app.color.text_tertiary'))])
              .symbolEffect(new ReplaceSymbolEffect(EffectScope.WHOLE), this.selectedOnlyEffectTrigger)
              .animation({ duration: 220, curve: Curve.EaseOut })

            Text(this.showSelectedOnly
              ? $r('app.string.model_picker_show_all')
              : $r('app.string.model_picker_show_selected'))
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.showSelectedOnly ? this.themePrimary :
                ((this.showSelectedOnly || this.selectedCountInFiltered > 0)
                  ? $r('app.color.text_primary')
                  : $r('app.color.text_tertiary')))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .animation({ duration: 220, curve: Curve.EaseOut })
          }
          .alignItems(VerticalAlign.Center)
        }
        .height(32)
        .padding({ left: 11, right: 11 })
        .backgroundColor(this.getActiveChipBackground(this.showSelectedOnly))
        .borderRadius(16)
        .border({
          width: 0.8,
          color: this.getActiveChipBorderColor(this.showSelectedOnly)
        })
        .animation({ duration: 220, curve: Curve.EaseOut })
        .enabled(this.showSelectedOnly || this.selectedCountInFiltered > 0)
        .onClick(() => {
          if (this.showSelectedOnly || this.selectedCountInFiltered > 0) {
            this.selectedOnlyEffectTrigger++
            this.toggleSelectedOnly()
          }
        })
      }
    }
    .height(32)
    .opacity(this.showSelectedOnly || this.selectedCountInFiltered > 0 ? 1 : 0.45)
    .clip(false)
  }

  @Builder
  SelectionToolbar() {
    Flex({
      wrap: FlexWrap.Wrap,
      justifyContent: FlexAlign.SpaceBetween,
      alignItems: ItemAlign.Center
    }) {
      Text(this.getSelectionCountText())
        .fontSize(13.5)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
        .fontFeature('tnum')
        .maxLines(1)
        .margin({ right: 8, top: 4, bottom: 4 })

      Row({ space: 8 }) {
        this.SelectAllToolbarButton()
        this.SelectedOnlyToolbarButton()
      }
      .alignItems(VerticalAlign.Center)
      .margin({ top: 4, bottom: 4 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4, bottom: 4 })
  }

  @Builder
  private GroupJumpChip(groupName: string, label: ResourceStr) {
    Stack({ alignContent: Alignment.TopStart }) {
      ImmersiveButtonSurface({
        materialFactory: () => (createAppImmersiveMaterial({
          materialColor: Color.Transparent,
          applyShadow: false,
          interactive: true,
          lightEffect: { color: undefined }
        })),
        fallbackShadow: false,
        cornerRadius: 16
      }) {
        Button({ type: ButtonType.Capsule, stateEffect: false }) {
          Text(label)
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.activeGroupName === groupName
              ? this.themePrimary
              : $r('app.color.text_secondary'))
            .maxLines(1)
            .animation({ duration: 220, curve: Curve.EaseOut })
        }
        .height(32)
        .padding({ left: 12, right: 12 })
        .backgroundColor(this.getActiveChipBackground(this.activeGroupName === groupName))
        .borderRadius(16)
        .border({
          width: 0.8,
          color: this.getActiveChipBorderColor(this.activeGroupName === groupName)
        })
        .animation({ duration: 220, curve: Curve.EaseOut })
        .onClick(() => {
          if (groupName === '') {
            this.activeGroupName = ''
          } else {
            this.activeGroupName = this.activeGroupName === groupName ? '' : groupName
          }
        })
      }
    }
    .height(32)
    .clip(false)
  }

  @Builder
  GroupJumpTags() {
    if (this.groups.length > 1) {
      Row() {
        Scroll() {
          Row({ space: 8 }) {
            this.GroupJumpChip('', pickLocalizedText('全部', 'All'))

            ForEach(this.groups, (group: PickerModelGroup) => {
              this.GroupJumpChip(group.name, group.name)
            }, (group: PickerModelGroup) => `jump::${group.name}`)
          }
          .padding({ left: 16, right: 16, top: 4, bottom: 4 })
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .align(Alignment.Start)
      }
      .width('100%')
      .height(40)
      .backgroundColor(Color.Transparent)
      .zIndex(1)
    }
  }

  @Builder
  GroupHeader($$: PickerHeaderParams) {
    Row({ space: 4 }) {
      Text($$.group.name)
        .font(getSettingsTypography().sectionTitle)
        .fontColor(getAppUiState().themeTextPrimary)

      Text(`(${$$.group.modelIds.length})`)
        .fontSize(12)
        .fontColor($r('app.color.text_tertiary'))
        .margin({ top: 1 })
    }
    .width('100%')
    .height(36)
    .padding({ left: 16, right: 16, top: 4 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  ModelList() {
    if (this.displayedGroups.length === 0) {
      this.EmptyState()
    } else {
      List() {
        Repeat<PickerModelGroup>(this.displayedGroups)
          .each((group: RepeatItem<PickerModelGroup>) => {
            ListItemGroup({ header: this.GroupHeader({ group: group.item }) }) {
              Repeat<string>(group.item.modelIds)
                .each((model: RepeatItem<string>) => {
                  ListItem() {
                    this.ModelRow({
                      modelId: model.item,
                      groupPosition: resolveGroupPosition(model.index, group.item.modelIds.length)
                    })
                  }
                })
                .key((modelId: string) => modelId)
                .virtualScroll()
            }
            .divider(null)
          })
          .key((group: PickerModelGroup) => group.name)
          .virtualScroll()
        ListItem() {
          Column().height(40)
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
  ModelRow($$: PickerRowParams) {
    Column() {
      Row() {
        Checkbox()
          .select(this.isSelected($$.modelId))
          .selectedColor(this.themePrimary)
          .hitTestBehavior(HitTestMode.None)

        Column() {
          if (this.getModelIconRenderData($$.modelId).hasIcon()) {
            if (this.getModelIconRenderData($$.modelId).isRawfile()) {
              Image($rawfile(this.getModelIconRenderData($$.modelId).resourcePath))
                .width(20)
                .height(20)
                .objectFit(ImageFit.Contain)
            } else {
              Image(this.getModelIconRenderData($$.modelId).resourcePath)
                .width(20)
                .height(20)
                .objectFit(ImageFit.Contain)
            }
          } else {
            SymbolGlyph($r('sys.symbol.ai_edit'))
              .fontSize(16)
              .fontColor([$r('app.color.text_tertiary')])
          }
        }
        .width(32)
        .height(32)
        .borderRadius(8)
        .backgroundColor($r('app.color.model_icon_bg'))
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .margin({ left: 12 })

        Column() {
          Text($$.modelId)
            .font(getSettingsTypography().itemTitle)
            .fontColor(getAppUiState().themeTextPrimary)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .margin({ left: 10 })
      }
      .width('100%')
      .constraintSize({ minHeight: 56 })
      .padding({ left: 12, right: 12, top: 12, bottom: 12 })
      .backgroundColor(this.isSelected($$.modelId)
        ? withColorAlpha(this.themePrimaryLight, '80')
        : Color.Transparent)
      .borderRadius(this.buildRowRadius($$.groupPosition))
      .onClick(() => {
        this.toggleModel($$.modelId)
      })

      if (this.shouldShowDivider($$.groupPosition)) {
        Divider()
          .color(this.getNeutralDividerColor())
          .margin({ left: 54, right: 12 })
      }
    }
  }

  @Builder
  EmptyState() {
    Column() {
      SymbolGlyph(this.showSelectedOnly ? $r('sys.symbol.checkmark_circle') : $r('sys.symbol.magnifyingglass'))
        .fontSize(48)
        .fontColor([$r('app.color.text_tertiary')])

      Text(this.showSelectedOnly
        ? $r('app.string.model_picker_selected_only_empty')
        : (this.availableModels.length === 0 ? $r('app.string.provider_no_models') : $r('app.string.provider_models_not_found')))
        .font(getSettingsTypography().itemTitle)
        .width('100%')
        .textAlign(TextAlign.Center)
        .fontColor(getAppUiState().themeTextPrimary)
        .margin({ top: 16 })

      Text(this.showSelectedOnly
        ? $r('app.string.model_picker_selected_only_empty_hint')
        : (this.availableModels.length === 0 ? $r('app.string.provider_no_models_hint') : $r('app.string.try_different_keyword')))
        .font(getSettingsTypography().subtitle)
        .width('100%')
        .textAlign(TextAlign.Center)
        .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
        .fontColor($r('app.color.text_caption'))
        .margin({ top: 4 })
    }
    .width('100%')
    .padding({ left: 12, right: 12 })
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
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

  private shouldShowDivider(groupPosition: ModelRowGroupPosition): boolean {
    return groupPosition === ModelRowGroupPosition.FIRST || groupPosition === ModelRowGroupPosition.MIDDLE
  }
}
