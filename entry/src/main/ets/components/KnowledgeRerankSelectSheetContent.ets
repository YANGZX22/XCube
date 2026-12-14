import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from './ImmersiveListSurface'
import { ModelProvider } from '../models/ChatModels'
import { KnowledgeRerankSelection } from '../services/KnowledgeRerankService'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { ModelSelectorContent } from './ModelSelector'
import { HdsSheetContainer } from './HdsSheetContainer'

@ComponentV2
export struct KnowledgeRerankSelectSheetContent {
  @Param providers: ModelProvider[] = []
  @Param currentSelection: KnowledgeRerankSelection = KnowledgeRerankSelection.createDisabled()
  @Param isLoading: boolean = false
  @Param isApplying: boolean = false
  @Event onSelectNone: () => void = (): void => {}
  @Event onSelectApi: (providerId: string, modelId: string, modelName: string) => void =
    (_providerId: string, _modelId: string, _modelName: string): void => {}
  @Event onClose: () => void = (): void => {}

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get neutralDividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  @Builder
  private CurrentSelectionBanner() {
    Row({ space: 8 }) {
      SymbolGlyph(this.currentSelection.isEnabled()
        ? $r('sys.symbol.checkmark_circle_fill')
        : $r('sys.symbol.ranking'))
        .fontSize(14)
        .fontColor([this.themePrimary])

      Text(pickLocalizedText('当前使用', 'Active'))
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))

      Text(this.currentSelection.isEnabled()
        ? this.currentSelection.displayName()
        : pickLocalizedText('不使用重排序', 'Rerank disabled'))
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
  private DisabledOptionRow() {
    Row({ space: 10 }) {
      Column() {
        SymbolGlyph($r('sys.symbol.ranking'))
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
          Text(pickLocalizedText('不使用重排序', 'No reranking'))
            .fontSize(14.5)
            .fontWeight(!this.currentSelection.isEnabled() ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.currentSelection.isEnabled() ? getAppUiState().themeTextPrimary : this.themePrimary)

          Text(pickLocalizedText('默认', 'Default'))
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themePrimary)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(999)
            .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
        }
        .alignItems(VerticalAlign.Center)

        Text(pickLocalizedText(
          '按关键词与向量融合排名返回，不额外调用模型',
          'Return keyword & vector fusion rank without extra model calls'
        ))
          .fontSize(11.5)
          .lineHeight(16)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(2)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (!this.currentSelection.isEnabled()) {
        SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
          .fontSize(20)
          .fontColor([this.themePrimary])
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 10, right: 10, top: 10, bottom: 10 })
    .borderRadius(14)
    .backgroundColor(!this.currentSelection.isEnabled()
      ? withColorAlpha(this.themePrimary, this.isDarkMode ? '24' : '12')
      : (this.isDarkMode ? '#10FFFFFF' : '#07000000'))
    .border({
      width: !this.currentSelection.isEnabled() ? 0.5 : 0,
      color: !this.currentSelection.isEnabled()
        ? withColorAlpha(this.themePrimary, this.isDarkMode ? '48' : '2A')
        : Color.Transparent
    })
    .opacity(this.isApplying ? 0.55 : 1)
    .onClick(() => {
      if (!this.isApplying) {
        this.onSelectNone()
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
        '开启后会在每次知识库检索后将 query 与召回片段发往所选服务商重新打分（可能产生费用），切换立即生效，失败时自动回退融合排序。',
        'Sends query and retrieved chunks to the provider for rescoring after each search (charges may apply). Takes effect immediately and falls back on failure.'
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
      this.DisabledOptionRow()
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
          '正在校验重排序模型…',
          'Validating the rerank model…'
        ))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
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
        title: pickLocalizedText('重排序模型', 'Rerank model'),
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
            currentModelId: this.currentSelection.isEnabled() ? this.currentSelection.modelId : '',
            currentProviderId: this.currentSelection.isEnabled() ? this.currentSelection.providerId : '',
            showEditEntry: false,
            showFavoriteActions: false,
            showFavoriteFilter: false,
            searchPlaceholder: pickLocalizedText('搜索 Rerank 模型', 'Search rerank models'),
            includeModelIdInSearch: true,
            emptyStateMode: 'default',
            emptyTitleText: pickLocalizedText('暂无可选 API 模型', 'No API models available'),
            emptyDescriptionText: pickLocalizedText(
              '请先在设置中启用 OpenAI 兼容服务商并添加 Rerank 模型。',
              'Enable an OpenAI-compatible provider and add a rerank model in Settings first.'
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
