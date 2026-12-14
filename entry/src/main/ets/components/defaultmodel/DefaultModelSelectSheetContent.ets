import { getSettingsTypography } from '../settings/SettingsTypography'
import { ModelProvider } from '../../models/ChatModels'
import { ModelSelectorContent } from '../ModelSelector'
import { getAppUiState } from '../../state/AppUiState'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { HdsSheetContainer } from '../HdsSheetContainer'

@ComponentV2
export struct DefaultModelSelectSheetContent {
  @Param title: string | Resource = ''
  @Param currentSelectionText: string | Resource = ''
  @Param isProvidersLoaded: boolean = false
  @Param providers: ModelProvider[] = []
  @Param currentModelId: string = ''
  @Param currentProviderId: string = ''
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }
  @Event onSelectModel: (providerId: string, modelId: string, modelName: string) => void =
    (_providerId: string, _modelId: string, _modelName: string): void => {}
  @Event onClearSelection: () => void = (): void => {}
  @Event onClose: () => void = (): void => {}

  @Builder
  private CurrentSelectionBanner() {
    Column() {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
          .fontSize(14)
          .fontColor([this.themePrimary])

        Text($r('app.string.default_model_current_selection'))
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))

        Text(this.currentSelectionText)
          .fontSize(12.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.themePrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
      .borderRadius(12)
      .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '1E' : '0F'))
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 10, bottom: 2 })
  }

  build() {
    HdsSheetContainer({
      title: this.title,
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      fillHeight: true,
      onBack: (): void => {
        this.onClose()
      }
    }) {
      if (!this.isProvidersLoaded) {
        Column({ space: 12 }) {
          LoadingProgress()
            .width(34)
            .height(34)
            .color(this.themePrimary)
          Text($r('app.string.loading'))
            .fontSize(13.5)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        ModelSelectorContent({
          providers: this.providers,
          currentModelId: this.currentModelId,
          currentProviderId: this.currentProviderId,
          showEditEntry: false,
          showFavoriteActions: false,
          showFavoriteFilter: false,
          showClearSelectionOption: true,
          clearSelectionText: $r('app.string.default_model_clear_selection'),
          searchPlaceholder: $r('app.string.filter_models_placeholder'),
          includeModelIdInSearch: true,
          emptyStateMode: 'default',
          immersiveMaterial: true,
          hasListHeaderContent: true,
          listHeaderContent: (): void => this.CurrentSelectionBanner(),
          onSelectModel: (providerId: string, modelId: string, modelName: string): void => {
            this.onSelectModel(providerId, modelId, modelName)
          },
          onClearSelection: () => {
            this.onClearSelection()
          }
        })
      }
    }
  }
}
