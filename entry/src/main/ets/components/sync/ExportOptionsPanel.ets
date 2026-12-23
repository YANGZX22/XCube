import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { getSettingsTypography, SETTINGS_SUBTITLE_LINE_HEIGHT } from '../settings/SettingsTypography'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../ImmersiveListSurface'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { getAppUiState } from '../../state/AppUiState'

/**
 * 共享导出选项面板
 * 在 ExportDataPage / WebDAVSyncPage 之间复用，覆盖聊天附件、服务商与图标、知识库、工作区及应用设置。
 */
@ComponentV2
export struct ExportOptionsPanel {
  @Param includeAttachments: boolean = true
  @Param includeProviders: boolean = true
  @Param includeKnowledge: boolean = true
  @Param includeWorkspaces: boolean = true
  @Param includePreferences: boolean = true
  @Event onIncludeAttachmentsChange: (value: boolean) => void = () => {}
  @Event onIncludeProvidersChange: (value: boolean) => void = () => {}
  @Event onIncludeKnowledgeChange: (value: boolean) => void = () => {}
  @Event onIncludeWorkspacesChange: (value: boolean) => void = () => {}
  @Event onIncludePreferencesChange: (value: boolean) => void = () => {}

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get dividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  build() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column() {
        this.OptionRow(
          $r('sys.symbol.paperclip'),
          pickLocalizedText('聊天附件', 'Chat Attachments'),
          pickLocalizedText('对话中的图片、PDF 与文档文件', 'Images, PDFs, and files in chats'),
          this.includeAttachments,
          (value: boolean) => { this.onIncludeAttachmentsChange(value) }
        )
        Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 58 })

        this.OptionRow(
          $r('sys.symbol.AI_model'),
          pickLocalizedText('服务商、模型与图标', 'Providers, Models & Icons'),
          pickLocalizedText('API 配置、模型参数、自定义与缓存图标', 'API settings, models, custom & cached icons'),
          this.includeProviders,
          (value: boolean) => { this.onIncludeProvidersChange(value) }
        )
        Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 58 })

        this.OptionRow(
          $r('sys.symbol.book_pages'),
          pickLocalizedText('知识库', 'Knowledge Base'),
          pickLocalizedText('文档原文件，导入后自动重建检索索引', 'Source documents; search indexes rebuild on import'),
          this.includeKnowledge,
          (value: boolean) => { this.onIncludeKnowledgeChange(value) }
        )
        Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 58 })

        this.OptionRow(
          $r('sys.symbol.folder'),
          pickLocalizedText('Python 工作区', 'Python Workspaces'),
          pickLocalizedText('会话沙箱内的代码、数据与生成产物', 'Code, datasets, and outputs in session workspaces'),
          this.includeWorkspaces,
          (value: boolean) => { this.onIncludeWorkspacesChange(value) }
        )
        Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 58 })

        this.OptionRow(
          $r('sys.symbol.gearshape'),
          pickLocalizedText('应用设置与扩展', 'Preferences & Extensions'),
          pickLocalizedText('主题、字体、助手、Skill、MCP、Ditto 与记忆', 'Theme, fonts, assistants, Skills, MCP, Ditto & memory'),
          this.includePreferences,
          (value: boolean) => { this.onIncludePreferencesChange(value) }
        )
      }
      .width('100%')
      .backgroundColor(Color.Transparent)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
    }
  }

  @Builder
  OptionRow(
    icon: Resource,
    title: string,
    subtitle: string,
    checked: boolean,
    onChange: (value: boolean) => void
  ) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(icon)
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
          .fontSize(17)
          .fontColor([this.themePrimary])
      }
      .width(34)
      .height(34)
      .borderRadius(10)
      .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
      .flexShrink(0)

      Column({ space: 2 }) {
        Text(title)
          .font(getSettingsTypography().itemTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Text(subtitle)
          .fontSize(12)
          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .fontColor($r('app.color.text_caption'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn: checked })
        .selectedColor(this.themePrimary)
        .systemMaterial(createAppImmersiveMaterial())
        .switchPointColor(Color.White)
        .onChange((value: boolean) => {
          if (value === checked) {
            return
          }
          onChange(value)
        })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      onChange(!checked)
    })
  }
}
