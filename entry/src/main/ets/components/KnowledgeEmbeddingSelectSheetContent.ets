import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from './ImmersiveListSurface'
import { deviceInfo } from '@kit.BasicServicesKit'
import { ModelProvider } from '../models/ChatModels'
import { KnowledgeEmbeddingSelection } from '../services/KnowledgeEmbeddingService'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { ModelSelectorContent } from './ModelSelector'
import { HdsSheetContainer } from './HdsSheetContainer'

@ComponentV2
export struct KnowledgeEmbeddingSelectSheetContent {
  @Param providers: ModelProvider[] = []
  @Param currentSelection: KnowledgeEmbeddingSelection = KnowledgeEmbeddingSelection.createLocal()
  @Param isLoading: boolean = false
  @Param isApplying: boolean = false
  @Event onSelectLocal: () => void = (): void => {}
  @Event onSelectApi: (providerId: string, modelId: string, modelName: string) => void =
    (_providerId: string, _modelId: string, _modelName: string): void => {}
  @Event onClose: () => void = (): void => {}

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get isLocalEmbeddingSupported(): boolean {
    return deviceInfo.deviceType === deviceInfo.DeviceTypes.TYPE_2IN1
  }

  private get neutralDividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  @Builder
  private CurrentSelectionBanner() {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
        .fontSize(14)
        .fontColor([this.themePrimary])

      Text(pickLocalizedText('当前使用', 'Active'))
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))

      Text(this.currentSelection.displayName())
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

  @Builder
  private LocalModelRow() {
    Row({ space: 10 }) {
      Column() {
        SymbolGlyph($r('sys.symbol.square_stack_3d'))
          .fontSize(19)
          .fontColor([this.themePrimary])
      }
      .width(34)
      .height(34)
      .borderRadius(10)
      .backgroundColor($r('app.color.model_icon_bg'))
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Column({ space: 2 }) {
        Row({ space: 6 }) {
          Text(pickLocalizedText('本地 ArkData', 'Local ArkData'))
            .fontSize(14.5)
            .fontWeight(!this.currentSelection.isApi() ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.currentSelection.isApi() ? getAppUiState().themeTextPrimary : this.themePrimary)

          Text(pickLocalizedText(
            this.isLocalEmbeddingSupported ? '端侧离线' : '仅 PC / 2in1',
            this.isLocalEmbeddingSupported ? 'On-device' : '2-in-1 only'
          ))
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isLocalEmbeddingSupported ? this.themePrimary : $r('app.color.text_tertiary'))
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(999)
            .backgroundColor(this.isLocalEmbeddingSupported
              ? withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14')
              : (this.isDarkMode ? '#14FFFFFF' : '#0A000000'))
        }
        .alignItems(VerticalAlign.Center)

        Text(pickLocalizedText(
          this.isLocalEmbeddingSupported
            ? '在设备侧生成向量，不上传文档片段'
            : 'ArkData 文本向量仅支持 PC/2in1，当前设备请选择服务商 API 模型',
          this.isLocalEmbeddingSupported
            ? 'Generate vectors on device without uploading document chunks'
            : 'ArkData text embeddings require a 2-in-1 device; select an API model below'
        ))
          .fontSize(11.5)
          .lineHeight(16)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(2)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (!this.currentSelection.isApi()) {
        SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
          .fontSize(20)
          .fontColor([this.themePrimary])
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 10, right: 10, top: 10, bottom: 10 })
    .borderRadius(14)
    .backgroundColor(!this.currentSelection.isApi()
      ? withColorAlpha(this.themePrimary, this.isDarkMode ? '24' : '12')
      : (this.isDarkMode ? '#10FFFFFF' : '#07000000'))
    .border({
      width: !this.currentSelection.isApi() ? 0.5 : 0,
      color: !this.currentSelection.isApi()
        ? withColorAlpha(this.themePrimary, this.isDarkMode ? '48' : '2A')
        : Color.Transparent
    })
    .opacity(this.isApplying || !this.isLocalEmbeddingSupported ? 0.55 : 1)
    .onClick(() => {
      if (!this.isApplying && this.isLocalEmbeddingSupported) {
        this.onSelectLocal()
      }
    })
  }

  @Builder
  private ApiNoticeStrip() {
    Row({ space: 7 }) {
      SymbolGlyph($r('sys.symbol.info_circle'))
        .fontSize(14)
        .fontColor([$r('app.color.text_tertiary')])
        .margin({ top: 1 })

      Text(pickLocalizedText(
        'API 模式会将文档片段发往所选服务商重建向量，检索 query 仅在调用知识库工具时发送，可能产生费用。',
        'API mode sends document chunks to the provider to rebuild vectors. Queries are sent only when the knowledge tool runs; charges may apply.'
      ))
        .fontSize(11)
        .lineHeight(16)
        .fontColor($r('app.color.text_tertiary'))
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 4, right: 4, top: 2, bottom: 2 })
  }

  @Builder
  private ListHeaderContent() {
    Column({ space: 8 }) {
      this.CurrentSelectionBanner()
      this.LocalModelRow()
      this.ApiNoticeStrip()

      Divider()
        .strokeWidth(0.5)
        .color(this.neutralDividerColor)
        .margin({ left: 4, right: 4, top: 2 })
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 10, bottom: 2 })
  }

  @Builder
  private ApplyingOverlay() {
    ImmersiveListSurface({ isImmersive: true, layoutWidth: 248, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: 12 }) {
        LoadingProgress()
          .width(34)
          .height(34)
          .color(this.themePrimary)

        Text(pickLocalizedText(
          '正在检查并重建语义向量…',
          'Checking and rebuilding semantic vectors…'
        ))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .textAlign(TextAlign.Center)

        Text(pickLocalizedText(
          '重建期间关键词检索仍可使用',
          'Keyword retrieval remains available during the rebuild'
        ))
          .fontSize(11.5)
          .fontColor($r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)
      }
      .width(248)
      .padding({ left: 20, right: 20, top: 22, bottom: 22 })
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .backgroundColor(Color.Transparent)
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      HdsSheetContainer({
        title: pickLocalizedText('向量模型', 'Embedding model'),
        backEnabled: !this.isApplying,
        fillHeight: true,
        onBack: (): void => {
          this.onClose()
        }
      }) {
        if (this.isLoading) {
          Column({ space: 10 }) {
            LoadingProgress()
              .width(30)
              .height(30)
              .color(this.themePrimary)

            Text(pickLocalizedText('正在加载模型…', 'Loading models…'))
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        } else {
          ModelSelectorContent({
            providers: this.providers,
            currentModelId: this.currentSelection.isApi() ? this.currentSelection.modelId : '',
            currentProviderId: this.currentSelection.isApi() ? this.currentSelection.providerId : '',
            showEditEntry: false,
            showFavoriteActions: false,
            showFavoriteFilter: false,
            searchPlaceholder: pickLocalizedText('搜索 API Embedding 模型', 'Search API embedding models'),
            includeModelIdInSearch: true,
            emptyStateMode: 'default',
            emptyTitleText: pickLocalizedText('暂无可选 API 模型', 'No API models available'),
            emptyDescriptionText: pickLocalizedText(
              '请先在设置中启用 OpenAI 兼容服务商并添加 Embedding 模型。',
              'Enable an OpenAI-compatible provider and add an embedding model in Settings first.'
            ),
            immersiveMaterial: true,
            hasListHeaderContent: true,
            listHeaderContent: (): void => this.ListHeaderContent(),
            onSelectModel: (providerId: string, modelId: string, modelName: string): void => {
              if (!this.isApplying) {
                this.onSelectApi(providerId, modelId, modelName)
              }
            }
          })
          .enabled(!this.isApplying)
          .opacity(this.isApplying ? 0.45 : 1)
        }
      }

      if (this.isApplying) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.isDarkMode ? '#52000000' : '#33000000')

        this.ApplyingOverlay()
      }
    }
    .width('100%')
    .height('100%')
  }
}
