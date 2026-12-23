import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { SettingsSectionHeading } from '../components/settings/SettingsSectionHeading'
import { getSettingsTypography, SETTINGS_SUBTITLE_LINE_HEIGHT } from '../components/settings/SettingsTypography'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../components/ImmersiveListSurface'
import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { ImmersiveButtonSurface } from '../components/ImmersiveButtonSurface'
import { picker, fileIo, fileUri } from '@kit.CoreFileKit'
import { getImportExportService, ImportOptions, ImportPreview } from '../services/ImportExportService'
import { showSnackBar, SnackBarDisplayOptions, SnackBarTone } from '../utils/ToastUtil'
import { SettingsPagePresentationMode } from '../config/SettingsDetailPresentation'
import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode } from '@kit.UIDesignKit'
import {
  getSettingsPageCompactTabsOverlayInset,
  getSettingsPageContentMaxWidth
} from '../utils/SettingsPageLayoutHelper'
import { getAppUiState } from '../state/AppUiState'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import { SettingsCompactTitleBarContent } from '../components/settings/SettingsCompactPageHeader'
import {
  buildHdsTopNavigationTitleBarOptionsForPage,
  getHdsTopNavigationContentTopPadding,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'
import { ImportOptionsPanel, ImportConflictStrategy } from '../components/sync/ImportOptionsPanel'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'

let importDataPathStack: NavPathStack | null = null

@Entry
@ComponentV2
struct ImportDataPage {
  private get topAvoidHeight(): number {
    return getAppUiState().topAvoidHeight
  }
  private get bottomAvoidHeight(): number {
    return getAppUiState().bottomAvoidHeight
  }
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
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

  @Local selectedFilePath: string = ''
  @Local selectedFileName: string = ''
  @Local preview: ImportPreview | null = null
  @Local conflictStrategy: ImportConflictStrategy = 'skip'
  @Local importProviders: boolean = true
  @Local importKnowledge: boolean = true
  @Local importWorkspaces: boolean = true
  @Local importPreferences: boolean = true
  @Local isLoadingPreview: boolean = false
  @Local isImporting: boolean = false
  @Local importProgress: number = 0
  @Local showPreview: boolean = false
  private compactScroller: Scroller = new Scroller()

  private get dividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  aboutToDisappear(): void {
    this.cleanupSelectedTempFile()
  }

  private cleanupSelectedTempFile(): void {
    if (this.selectedFilePath !== '') {
      try {
        if (fileIo.accessSync(this.selectedFilePath)) {
          fileIo.unlinkSync(this.selectedFilePath)
        }
      } catch (_err) {
      }
      this.selectedFilePath = ''
    }
  }

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  private getContentMaxWidth(): number {
    return getSettingsPageContentMaxWidth(this.layoutSizeClass, this.windowWidthVp, this.settingsDetailPresentationMode,
      this.windowHeightVp)
  }

  private isDetailPaneMode(): boolean {
    return this.settingsDetailPresentationMode === SettingsPagePresentationMode.DETAIL_PANE
  }

  private getBaseBottomInset(): number {
    return this.px2vp(this.bottomAvoidHeight)
  }

  private getCompactTabsOverlayInset(): number {
    return getSettingsPageCompactTabsOverlayInset(this.getBaseBottomInset(), this.settingsDetailPresentationMode)
  }

  private getScrollBottomPadding(): number {
    return 104 + this.getCompactTabsOverlayInset()
  }

  private getBottomActionBarPadding(): number {
    return 12 + this.getBaseBottomInset() + this.getCompactTabsOverlayInset()
  }

  private showImportToast(message: string | Resource, duration: number = 2000,
    tone: SnackBarTone = SnackBarTone.DEFAULT): void {
    const options: SnackBarDisplayOptions = new SnackBarDisplayOptions()
    options.message = message
    options.duration = duration
    options.tone = tone
    showSnackBar(this.getUIContext(), options)
  }

  private handleBack(): void {
    if (importDataPathStack !== null && importDataPathStack.size() > 0) {
      importDataPathStack.pop()
    }
  }

  private getCompactContentTopPadding(): number {
    return getHdsTopNavigationContentTopPadding(this.px2vp(this.topAvoidHeight), this.windowWidthVp,
      this.windowHeightVp)
  }

  private getCompactTitleBarOptions(): HdsNavigationTitleBarOptions {
    return buildHdsTopNavigationTitleBarOptionsForPage(
      this.materialType,
      this.materialLevel,
      this.windowWidthVp,
      this.windowHeightVp,
      (): void => this.CompactTitleStackBuilder(),
      [],
      this
    )
  }

  async selectFile(): Promise<void> {
    if (this.isLoadingPreview || this.isImporting) {
      return
    }
    try {
      const context = this.getUIContext().getHostContext()
      const documentViewPicker = context
        ? new picker.DocumentViewPicker(context)
        : new picker.DocumentViewPicker()
      const documentSelectOptions = new picker.DocumentSelectOptions()
      documentSelectOptions.maxSelectNumber = 1
      documentSelectOptions.fileSuffixFilters = ['ZIP|.zip']

      const uris = await documentViewPicker.select(documentSelectOptions)
      if (uris && uris.length > 0) {
        if (context) {
          this.isLoadingPreview = true
          const prevTemp = this.selectedFilePath
          const tempPath = `${context.cacheDir}/import_selected_${Date.now()}.zip`
          try {
            const srcFile = fileIo.openSync(uris[0], fileIo.OpenMode.READ_ONLY)
            const destFile = fileIo.openSync(tempPath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE)
            try {
              await fileIo.copyFile(srcFile.fd, destFile.fd)
            } finally {
              fileIo.closeSync(srcFile)
              fileIo.closeSync(destFile)
            }

            if (prevTemp !== '') {
              try {
                fileIo.unlinkSync(prevTemp)
              } catch (_err) {
              }
            }

            let displayName = 'backup.zip'
            try {
              const resolvedName = new fileUri.FileUri(uris[0]).name
              if (resolvedName && resolvedName.trim() !== '') {
                displayName = resolvedName.trim()
              }
            } catch (_nameErr) {
            }

            this.selectedFilePath = tempPath
            this.selectedFileName = displayName
            await this.loadPreview()
          } catch (copyError) {
            console.error('ImportDataPage', `File copy failed: ${JSON.stringify(copyError)}`)
            this.showImportToast($r('app.string.import_file_copy_failed'), 3000, SnackBarTone.ERROR)
          } finally {
            this.isLoadingPreview = false
          }
        }
      }
    } catch (error) {
      if (!/cancel/i.test(`${error}`)) {
        console.error('ImportDataPage', `File selection failed: ${JSON.stringify(error)}`)
        this.showImportToast($r('app.string.import_file_select_failed'), 2000, SnackBarTone.ERROR)
      }
    }
  }

  async loadPreview(): Promise<void> {
    if (this.selectedFilePath === '') {
      return
    }

    try {
      const exportService = getImportExportService()
      const context = this.getUIContext().getHostContext()
      if (context) {
        await exportService.initialize(context)
      }

      const nextPreview = await exportService.previewImport(this.selectedFilePath)
      this.preview = nextPreview
      this.importProviders = nextPreview.providersCount > 0
      this.importKnowledge = nextPreview.knowledgeCount > 0
      this.importWorkspaces = nextPreview.workspacesCount > 0
      this.importPreferences = nextPreview.preferencesCount > 0
      this.showPreview = true
    } catch (error) {
      console.error('ImportDataPage', `Preview failed: ${JSON.stringify(error)}`)
      this.showImportToast($r('app.string.import_file_parse_failed'), 3000, SnackBarTone.ERROR)
      this.cleanupSelectedTempFile()
      this.selectedFileName = ''
      this.preview = null
      this.showPreview = false
    }
  }

  async startImport(): Promise<void> {
    if (this.selectedFilePath === '' || this.preview === null || this.isImporting) {
      return
    }

    this.isImporting = true
    this.importProgress = 0

    try {
      const exportService = getImportExportService()
      const context = this.getUIContext().getHostContext()
      if (context) {
        await exportService.initialize(context)
      }

      const options: ImportOptions = {
        conflictStrategy: this.conflictStrategy,
        importProviders: this.importProviders,
        importKnowledge: this.importKnowledge,
        importWorkspaces: this.importWorkspaces,
        importPreferences: this.importPreferences
      }

      const result = await exportService.importData(this.selectedFilePath, options, (progress: number) => {
        this.importProgress = progress
      })

      const summaryParts: string[] = []
      if (result.imported > 0) {
        summaryParts.push(pickLocalizedText(`导入 ${result.imported} 个会话`, `Imported ${result.imported} chats`))
      }
      if (result.overwritten > 0) {
        summaryParts.push(pickLocalizedText(`覆盖 ${result.overwritten} 个`, `overwrote ${result.overwritten}`))
      }
      if (result.skipped > 0) {
        summaryParts.push(pickLocalizedText(`跳过 ${result.skipped} 个`, `skipped ${result.skipped}`))
      }
      if (result.knowledgeImported > 0) {
        summaryParts.push(pickLocalizedText(`知识库 ${result.knowledgeImported} 份`, `${result.knowledgeImported} KB docs`))
      }
      if (result.workspacesRestored > 0) {
        summaryParts.push(pickLocalizedText(`工作区 ${result.workspacesRestored} 个`, `${result.workspacesRestored} workspaces`))
      }
      if (result.preferencesRestored > 0) {
        summaryParts.push(pickLocalizedText(`偏好设置 ${result.preferencesRestored} 项`, `${result.preferencesRestored} settings`))
      }
      const summaryMessage = summaryParts.length > 0
        ? summaryParts.join('，')
        : pickLocalizedText('导入完成', 'Import completed')
      this.showImportToast(summaryMessage, 3200, SnackBarTone.SUCCESS)
      this.cleanupSelectedTempFile()
      this.handleBack()
    } catch (error) {
      console.error('ImportDataPage', `Import failed: ${JSON.stringify(error)}`)
      this.showImportToast($r('app.string.import_failed'), 2000, SnackBarTone.ERROR)
    } finally {
      this.isImporting = false
    }
  }

  private getImportStageLabel(): string {
    if (this.importProgress < 25) {
      return pickLocalizedText('正在解压备份文件...', 'Extracting backup archive...')
    } else if (this.importProgress < 55) {
      return pickLocalizedText('正在恢复会话与附件...', 'Restoring sessions and attachments...')
    } else if (this.importProgress < 65) {
      return pickLocalizedText('正在恢复服务商、模型与图标...', 'Restoring providers, models, and icons...')
    } else if (this.importProgress < 75) {
      return pickLocalizedText('正在恢复 Python 工作区...', 'Restoring Python workspaces...')
    } else if (this.importProgress < 82) {
      return pickLocalizedText('正在恢复应用设置与扩展...', 'Restoring preferences and extensions...')
    } else if (this.importProgress < 95) {
      return pickLocalizedText('正在导入知识库并重建检索索引...', 'Importing knowledge base and rebuilding index...')
    }
    return pickLocalizedText('正在完成收尾...', 'Finalizing import...')
  }

  private formatBackupMeta(): string {
    if (this.preview === null) {
      return ''
    }
    const parts: string[] = []
    if (this.preview.manifest.exportTime > 0) {
      parts.push(new Date(this.preview.manifest.exportTime).toLocaleString('zh-CN'))
    }
    if (this.preview.manifest.appVersion) {
      parts.push(`v${this.preview.manifest.appVersion}`)
    }
    return parts.join(' · ')
  }

  private buildProviderPreviewValue(preview: ImportPreview): string {
    const iconTotal = preview.providerIconsCount + preview.cachedIconsCount
    if (iconTotal > 0) {
      return pickLocalizedText(
        `${preview.providersCount} 个（含 ${iconTotal} 个图标）`,
        `${preview.providersCount} (${iconTotal} icons)`
      )
    }
    return pickLocalizedText(`${preview.providersCount} 个`, `${preview.providersCount}`)
  }

  @Builder
  private PageContent() {
    Column() {
      if (this.isImporting) {
        this.ImportingProgressView()
      } else if (!this.showPreview) {
        this.EmptyFilePickerView()
      } else {
        Scroll(this.compactScroller) {
          Row() {
            Column() {
              Blank()
                .width('100%')
                .height(this.getCompactContentTopPadding())

              this.SelectedFileHeaderCard()

              SettingsSectionHeading({ title: $r('app.string.import_preview'), topGap: 20 })
              this.PreviewSummaryCard()

              ImportOptionsPanel({
                importProviders: this.importProviders,
                importKnowledge: this.importKnowledge,
                importWorkspaces: this.importWorkspaces,
                importPreferences: this.importPreferences,
                conflictStrategy: this.conflictStrategy,
                hasConflicts: this.preview !== null && this.preview.conflicts.length > 0,
                providersCount: this.preview !== null ? this.preview.providersCount : -1,
                knowledgeCount: this.preview !== null ? this.preview.knowledgeCount : -1,
                workspacesCount: this.preview !== null ? this.preview.workspacesCount : -1,
                preferencesCount: this.preview !== null ? this.preview.preferencesCount : -1,
                radioGroup: 'importPageConflictStrategy',
                onImportProvidersChange: (value: boolean) => { this.importProviders = value },
                onImportKnowledgeChange: (value: boolean) => { this.importKnowledge = value },
                onImportWorkspacesChange: (value: boolean) => { this.importWorkspaces = value },
                onImportPreferencesChange: (value: boolean) => { this.importPreferences = value },
                onConflictStrategyChange: (value: ImportConflictStrategy) => { this.conflictStrategy = value }
              })
            }
            .width('100%')
            .constraintSize({ maxWidth: this.getContentMaxWidth() })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .padding({ left: 16, right: 16, bottom: this.getScrollBottomPadding() })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)

        this.BottomImportBar()
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  private EmptyFilePickerView() {
    Row() {
      Column() {
        ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
          Column({ space: 18 }) {
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.doc_zipper'))
                .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                .fontSize(30)
                .fontColor([this.themePrimary])
            }
            .width(64)
            .height(64)
            .borderRadius(20)
            .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))

            Column({ space: 6 }) {
              Text($r('app.string.import_select_file'))
                .font(getSettingsTypography().sectionTitle)
                .fontColor(getAppUiState().themeTextPrimary)
                .textAlign(TextAlign.Center)

              Text(pickLocalizedText(
                '支持导入由 XCube 导出的 .zip 备份包，可恢复对话、附件、服务商与图标、知识库、Python 工作区及应用设置。',
                'Select an XCube .zip backup to restore chats, attachments, providers & icons, knowledge base, Python workspaces, and preferences.'
              ))
                .fontSize(13)
                .lineHeight(19)
                .fontColor($r('app.color.text_caption'))
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Center)

            Stack({ alignContent: Alignment.TopStart }) {
              ImmersiveButtonSurface({
                materialFactory: () => (createAppImmersiveMaterial({
                  materialColor: withColorAlpha(this.themePrimary, '26'),
                  interactive: true,
                  lightEffect: { color: undefined }
                })),
                cornerRadius: 14
              }) {
                Button({ type: ButtonType.Normal, stateEffect: true }) {
                  Row({ space: 8 }) {
                    if (this.isLoadingPreview) {
                      LoadingProgress()
                        .width(18)
                        .height(18)
                        .color(this.themePrimary)
                    } else {
                      SymbolGlyph($r('sys.symbol.folder'))
                        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                        .fontSize(16)
                        .fontColor([this.themePrimary])
                    }
                    Text(this.isLoadingPreview
                      ? pickLocalizedText('正在解析备份...', 'Inspecting backup...')
                      : pickLocalizedText('选择 ZIP 备份文件', 'Choose ZIP Backup'))
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.themePrimary)
                  }
                  .justifyContent(FlexAlign.Center)
                  .alignItems(VerticalAlign.Center)
                }
                .width('100%')
                .height(48)
                .backgroundColor(Color.Transparent)
                .borderRadius(14)
                .enabled(!this.isLoadingPreview)
                .onClick(() => {
                  this.selectFile()
                })
              }
            }
            .width('100%')
            .height(48)
            .clip(false)
          }
          .width('100%')
          .padding({ left: 22, right: 22, top: 28, bottom: 24 })
          .alignItems(HorizontalAlign.Center)
          .backgroundColor(Color.Transparent)
          .borderRadius(LIST_MATERIAL_CARD_RADIUS)
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: Math.min(this.getContentMaxWidth(), 460) })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding({
      left: 16,
      right: 16,
      top: this.isDetailPaneMode() ? 0 : this.getCompactContentTopPadding(),
      bottom: this.getCompactTabsOverlayInset() + 24
    })
  }

  @Builder
  private SelectedFileHeaderCard() {
    Column() {
      ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.doc_zipper'))
              .renderingStrategy(SymbolRenderingStrategy.SINGLE)
              .fontSize(18)
              .fontColor([this.themePrimary])
          }
          .width(38)
          .height(38)
          .borderRadius(11)
          .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
          .flexShrink(0)

          Column({ space: 2 }) {
            Text(this.selectedFileName !== '' ? this.selectedFileName : 'backup.zip')
              .font(getSettingsTypography().itemTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')

            if (this.formatBackupMeta() !== '') {
              Text(this.formatBackupMeta())
                .fontSize(12)
                .fontColor($r('app.color.text_caption'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Button(pickLocalizedText('重选', 'Change'), { type: ButtonType.Capsule, stateEffect: true })
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themePrimary)
            .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
            .height(32)
            .padding({ left: 12, right: 12 })
            .onClick(() => {
              this.selectFile()
            })
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .alignItems(VerticalAlign.Center)
        .backgroundColor(Color.Transparent)
        .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      }
    }
    .width('100%')
    .margin({ top: 16 })
  }

  @Builder
  private PreviewSummaryCard() {
    if (this.preview !== null) {
      ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
        Column() {
          this.InfoRow(
            $r('sys.symbol.message'),
            pickLocalizedText('对话会话', 'Sessions'),
            pickLocalizedText(
              `${this.preview!.sessionsCount} 个 · ${this.preview!.messagesCount} 条消息`,
              `${this.preview!.sessionsCount} · ${this.preview!.messagesCount} msgs`
            )
          )

          if (this.preview!.attachmentsCount > 0) {
            Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 52 })
            this.InfoRow(
              $r('sys.symbol.paperclip'),
              pickLocalizedText('聊天附件', 'Attachments'),
              pickLocalizedText(`${this.preview!.attachmentsCount} 个`, `${this.preview!.attachmentsCount}`)
            )
          }

          if (this.preview!.providersCount > 0) {
            Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 52 })
            this.InfoRow(
              $r('sys.symbol.AI_model'),
              pickLocalizedText('服务商与图标', 'Providers & Icons'),
              this.buildProviderPreviewValue(this.preview!)
            )
          }

          if (this.preview!.assistantsCount > 0) {
            Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 52 })
            this.InfoRow(
              $r('sys.symbol.AI_retouch_agent'),
              pickLocalizedText('助手角色', 'Assistants'),
              pickLocalizedText(`${this.preview!.assistantsCount} 个`, `${this.preview!.assistantsCount}`)
            )
          }

          if (this.preview!.knowledgeCount > 0) {
            Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 52 })
            this.InfoRow(
              $r('sys.symbol.book_pages'),
              pickLocalizedText('知识库文档', 'Knowledge Docs'),
              pickLocalizedText(`${this.preview!.knowledgeCount} 份`, `${this.preview!.knowledgeCount}`)
            )
          }

          if (this.preview!.workspacesCount > 0) {
            Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 52 })
            this.InfoRow(
              $r('sys.symbol.folder'),
              pickLocalizedText('Python 工作区', 'Workspaces'),
              pickLocalizedText(
                `${this.preview!.workspacesCount} 个 · ${this.preview!.workspaceFilesCount} 个文件`,
                `${this.preview!.workspacesCount} · ${this.preview!.workspaceFilesCount} files`
              )
            )
          }

          if (this.preview!.preferencesCount > 0) {
            Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 52 })
            this.InfoRow(
              $r('sys.symbol.gearshape'),
              pickLocalizedText('偏好设置与扩展', 'Preferences'),
              pickLocalizedText(`${this.preview!.preferencesCount} 项`, `${this.preview!.preferencesCount}`)
            )
          }

          if (this.preview!.conflicts.length > 0) {
            Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 52 })
            Row({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) {
                SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
                  .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                  .fontSize(16)
                  .fontColor([$r('app.color.status_error')])
              }
              .width(28)
              .height(28)
              .borderRadius(8)
              .backgroundColor(withColorAlpha('#E84026', this.isDarkMode ? '26' : '14'))
              .flexShrink(0)

              Text(pickLocalizedText('检测到重复会话', 'Conflicting Sessions'))
                .font(getSettingsTypography().itemTitle)
                .fontColor($r('app.color.status_error'))
                .layoutWeight(1)

              Text(pickLocalizedText(`${this.preview!.conflicts.length} 个`, `${this.preview!.conflicts.length}`))
                .fontSize(14)
                .fontColor($r('app.color.status_error'))
                .fontWeight(FontWeight.Medium)
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 12, bottom: 12 })
            .alignItems(VerticalAlign.Center)
          }
        }
        .width('100%')
        .backgroundColor(Color.Transparent)
        .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      }
    }
  }

  @Builder
  private BottomImportBar() {
    Row() {
      Column() {
        Stack({ alignContent: Alignment.TopStart }) {
          ImmersiveButtonSurface({
            materialFactory: () => (createAppImmersiveMaterial({
              materialColor: withColorAlpha(this.themePrimary, '26'),
              interactive: true,
              lightEffect: { color: undefined }
            })),
            cornerRadius: 14
          }) {
            Button({ type: ButtonType.Normal, stateEffect: true }) {
              Row({ space: 8 }) {
                SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
                  .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                  .fontSize(16)
                  .fontColor([this.themePrimary])
                Text($r('app.string.import_start'))
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.themePrimary)
              }
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .height(48)
            .backgroundColor(Color.Transparent)
            .borderRadius(14)
            .onClick(() => {
              this.startImport()
            })
          }
        }
        .width('100%')
        .height(48)
        .clip(false)
      }
      .width('100%')
      .constraintSize({ maxWidth: this.getContentMaxWidth() })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 16, right: 16, top: 12, bottom: this.getBottomActionBarPadding() })
    .backgroundColor(getAppUiState().themeBackground)
    .border({ width: { top: 0.5 }, color: this.dividerColor })
  }

  @Builder
  private ImportingProgressView() {
    Row() {
      Column() {
        ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
          Column({ space: 18 }) {
            Stack({ alignContent: Alignment.Center }) {
              Progress({ value: this.importProgress, total: 100, type: ProgressType.Ring })
                .width(128)
                .height(128)
                .style({ strokeWidth: 9 })
                .color(this.themePrimary)

              Row({ space: 2 }) {
                Text(`${Math.floor(this.importProgress)}`)
                  .fontSize(32)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(getAppUiState().themeTextPrimary)
                Text('%')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_secondary'))
                  .margin({ top: 8 })
              }
              .alignItems(VerticalAlign.Center)
            }
            .width(128)
            .height(128)

            Column({ space: 4 }) {
              Text($r('app.string.import_progress'))
                .font(getSettingsTypography().sectionTitle)
                .fontColor(getAppUiState().themeTextPrimary)
                .textAlign(TextAlign.Center)

              Text(this.getImportStageLabel())
                .font(getSettingsTypography().subtitle)
                .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                .fontColor($r('app.color.text_caption'))
                .textAlign(TextAlign.Center)
            }
            .alignItems(HorizontalAlign.Center)
          }
          .width('100%')
          .padding({ left: 24, right: 24, top: 32, bottom: 32 })
          .alignItems(HorizontalAlign.Center)
          .backgroundColor(Color.Transparent)
          .borderRadius(LIST_MATERIAL_CARD_RADIUS)
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: Math.min(this.getContentMaxWidth(), 420) })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding({
      left: 16,
      right: 16,
      top: this.isDetailPaneMode() ? 0 : this.getCompactContentTopPadding()
    })
  }

  @Builder
  private CompactTitleStackBuilder() {
    SettingsCompactTitleBarContent({
      title: $r('app.string.import_title'),
      onBack: () => {
        this.handleBack()
      }
    })
  }

  build() {
    Stack() {
      AppThemeBackgroundLayer()

      Column() {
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
      .width('100%')
      .height('100%')
      .backgroundColor(getAppPageBackgroundColor())
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
  }

  @Builder
  InfoRow(icon: Resource, label: string, value: string) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(icon)
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
          .fontSize(15)
          .fontColor([this.themePrimary])
      }
      .width(28)
      .height(28)
      .borderRadius(8)
      .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '22' : '12'))
      .flexShrink(0)

      Text(label)
        .font(getSettingsTypography().itemTitle)
        .fontColor(getAppUiState().themeTextPrimary)
        .layoutWeight(1)

      Text(value)
        .fontSize(14)
        .fontColor($r('app.color.text_secondary'))
        .fontWeight(FontWeight.Medium)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
  }
}

@Builder
export function ImportDataPageBuilder(name: string, param: Object) {
  NavDestination() {
    ImportDataPage()
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    importDataPathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (importDataPathStack !== null && importDataPathStack.size() > 0) {
      importDataPathStack.pop()
    }
    return true
  })
}
