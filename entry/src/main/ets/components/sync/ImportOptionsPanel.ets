import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { SettingsSectionHeading } from '../settings/SettingsSectionHeading'
import { getSettingsTypography, SETTINGS_SUBTITLE_LINE_HEIGHT } from '../settings/SettingsTypography'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../ImmersiveListSurface'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { getAppUiState } from '../../state/AppUiState'

export type ImportConflictStrategy = 'skip' | 'overwrite' | 'rename'

/**
 * 共享导入选项面板
 * 在 ImportDataPage / WebDAVSyncPage 之间复用，
 * 承载服务商与图标、知识库、工作区、偏好设置开关，以及冲突处理策略。
 */
@ComponentV2
export struct ImportOptionsPanel {
  @Param importProviders: boolean = true
  @Param importKnowledge: boolean = true
  @Param importWorkspaces: boolean = true
  @Param importPreferences: boolean = true
  @Param conflictStrategy: ImportConflictStrategy = 'skip'
  @Param hasConflicts: boolean = false
  @Param showConflictStrategyAlways: boolean = false
  @Param providersCount: number = -1
  @Param knowledgeCount: number = -1
  @Param workspacesCount: number = -1
  @Param preferencesCount: number = -1
  @Param radioGroup: string = 'conflictStrategy'
  @Event onImportProvidersChange: (value: boolean) => void = () => {}
  @Event onImportKnowledgeChange: (value: boolean) => void = () => {}
  @Event onImportWorkspacesChange: (value: boolean) => void = () => {}
  @Event onImportPreferencesChange: (value: boolean) => void = () => {}
  @Event onConflictStrategyChange: (value: ImportConflictStrategy) => void = () => {}

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get dividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  private formatCountSubtitle(count: number, fallback: string, zhUnit: string, enUnit: string): string {
    if (count < 0) {
      return fallback
    }
    if (count === 0) {
      return pickLocalizedText('此备份中不包含该项', 'Not included in this backup')
    }
    return pickLocalizedText(`备份中包含 ${count} ${zhUnit} · ${fallback}`, `${count} ${enUnit} in backup · ${fallback}`)
  }

  build() {
    Column() {
      if (this.hasConflicts || this.showConflictStrategyAlways) {
        SettingsSectionHeading({ title: $r('app.string.import_conflict_strategy'), topGap: 20 })
        ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
          Column() {
            this.StrategyRow(
              pickLocalizedText('跳过已有会话', 'Skip Existing'),
              pickLocalizedText('保留本地会话，仅导入新增内容', 'Keep local sessions and import only new ones'),
              this.conflictStrategy === 'skip',
              () => { this.onConflictStrategyChange('skip') }
            )
            Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 16 })
            this.StrategyRow(
              pickLocalizedText('覆盖本地会话', 'Overwrite Local'),
              pickLocalizedText('使用备份内容替换本地同 ID 会话', 'Replace local sessions with matching backup data'),
              this.conflictStrategy === 'overwrite',
              () => { this.onConflictStrategyChange('overwrite') }
            )
            Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 16 })
            this.StrategyRow(
              pickLocalizedText('保留两者（重命名）', 'Keep Both (Rename)'),
              pickLocalizedText('将冲突会话另存为新会话，避免覆盖', 'Save conflicting sessions as new copies'),
              this.conflictStrategy === 'rename',
              () => { this.onConflictStrategyChange('rename') }
            )
          }
          .width('100%')
          .backgroundColor(Color.Transparent)
          .borderRadius(LIST_MATERIAL_CARD_RADIUS)
        }
      }

      SettingsSectionHeading({ title: $r('app.string.import_options'), topGap: 20 })
      ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
        Column() {
          this.OptionRow(
            $r('sys.symbol.AI_model'),
            pickLocalizedText('服务商、模型与图标', 'Providers, Models & Icons'),
            this.formatCountSubtitle(
              this.providersCount,
              pickLocalizedText('恢复模型配置及自定义/缓存图标', 'Restore model configs and custom/cached icons'),
              '个服务商',
              'providers'
            ),
            this.importProviders,
            this.providersCount !== 0,
            (value: boolean) => { this.onImportProvidersChange(value) }
          )
          Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 58 })

          this.OptionRow(
            $r('sys.symbol.book_pages'),
            pickLocalizedText('知识库', 'Knowledge Base'),
            this.formatCountSubtitle(
              this.knowledgeCount,
              pickLocalizedText('导入文档并自动重建检索索引', 'Import documents and rebuild search indexes'),
              '份文档',
              'documents'
            ),
            this.importKnowledge,
            this.knowledgeCount !== 0,
            (value: boolean) => { this.onImportKnowledgeChange(value) }
          )
          Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 58 })

          this.OptionRow(
            $r('sys.symbol.folder'),
            pickLocalizedText('Python 工作区', 'Python Workspaces'),
            this.formatCountSubtitle(
              this.workspacesCount,
              pickLocalizedText('恢复会话对应的沙箱文件', 'Restore files in session sandboxes'),
              '个工作区',
              'workspaces'
            ),
            this.importWorkspaces,
            this.workspacesCount !== 0,
            (value: boolean) => { this.onImportWorkspacesChange(value) }
          )
          Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 58 })

          this.OptionRow(
            $r('sys.symbol.gearshape'),
            pickLocalizedText('应用设置与扩展', 'Preferences & Extensions'),
            this.formatCountSubtitle(
              this.preferencesCount,
              pickLocalizedText('主题、字体、Skill、MCP、Ditto 与记忆', 'Theme, fonts, Skills, MCP, Ditto & memory'),
              '项设置',
              'settings'
            ),
            this.importPreferences,
            this.preferencesCount !== 0,
            (value: boolean) => { this.onImportPreferencesChange(value) }
          )
        }
        .width('100%')
        .backgroundColor(Color.Transparent)
        .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      }
    }
    .width('100%')
  }

  @Builder
  OptionRow(
    icon: Resource,
    title: string,
    subtitle: string,
    checked: boolean,
    available: boolean,
    onChange: (value: boolean) => void
  ) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(icon)
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
          .fontSize(17)
          .fontColor([available ? this.themePrimary : $r('app.color.text_tertiary')])
      }
      .width(34)
      .height(34)
      .borderRadius(10)
      .backgroundColor(available
        ? withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14')
        : (this.isDarkMode ? '#14FFFFFF' : '#0A000000'))
      .flexShrink(0)

      Column({ space: 2 }) {
        Text(title)
          .font(getSettingsTypography().itemTitle)
          .fontColor(available ? getAppUiState().themeTextPrimary : $r('app.color.text_tertiary'))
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

      Toggle({ type: ToggleType.Switch, isOn: available ? checked : false })
        .enabled(available)
        .selectedColor(this.themePrimary)
        .systemMaterial(createAppImmersiveMaterial())
        .switchPointColor(Color.White)
        .onChange((value: boolean) => {
          if (!available || value === checked) {
            return
          }
          onChange(value)
        })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .opacity(available ? 1 : 0.65)
    .onClick(() => {
      if (available) {
        onChange(!checked)
      }
    })
  }

  @Builder
  StrategyRow(
    title: string,
    subtitle: string,
    checked: boolean,
    onSelect: () => void
  ) {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(title)
          .font(getSettingsTypography().itemTitle)
          .fontColor(checked ? this.themePrimary : getAppUiState().themeTextPrimary)
          .width('100%')
        Text(subtitle)
          .fontSize(12)
          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .fontColor($r('app.color.text_caption'))
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph(checked ? $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.circle'))
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        .fontSize(20)
        .fontColor([checked ? this.themePrimary : $r('app.color.text_tertiary')])
        .flexShrink(0)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .onClick(onSelect)
  }
}
