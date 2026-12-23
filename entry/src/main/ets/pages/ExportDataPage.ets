import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { SettingsSectionHeading } from '../components/settings/SettingsSectionHeading'
import { getSettingsTypography, SETTINGS_SUBTITLE_LINE_HEIGHT } from '../components/settings/SettingsTypography'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../components/ImmersiveListSurface'
import { ImmersiveFieldSurface } from '../components/ImmersiveFieldSurface'
import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { ImmersiveButtonSurface } from '../components/ImmersiveButtonSurface'
import {
  SETTINGS_FORM_FIELD_HEIGHT,
  SETTINGS_FORM_FIELD_RADIUS
} from '../components/settings/SettingsFormSelect'
import { picker, fileIo } from '@kit.CoreFileKit'
import { ChatSession } from '../models/ChatModels'
import { ChatViewModel } from '../viewmodels/ChatViewModel'
import { getImportExportService, ExportOptions } from '../services/ImportExportService'
import { ServiceRegistry } from '../services/ServiceRegistry'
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
import { ExportOptionsPanel } from '../components/sync/ExportOptionsPanel'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'

let exportDataPathStack: NavPathStack | null = null

@Entry
@ComponentV2
struct ExportDataPage {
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

  @Local sessions: ChatSession[] = []
  @Local selectedSessionIds: string[] = []
  @Local selectAll: boolean = true
  @Local isSessionListExpanded: boolean = true
  @Local sessionSearchQuery: string = ''
  @Local includeAttachments: boolean = true
  @Local includeProviders: boolean = true
  @Local includeKnowledge: boolean = true
  @Local includeWorkspaces: boolean = true
  @Local includePreferences: boolean = true
  @Local isExporting: boolean = false
  @Local exportProgress: number = 0
  private chatViewModel: ChatViewModel = ServiceRegistry.chat()
  private compactScroller: Scroller = new Scroller()

  private get dividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  private get filteredSessions(): ChatSession[] {
    const keyword = this.sessionSearchQuery.trim().toLowerCase()
    if (keyword === '') {
      return this.sessions
    }
    return this.sessions.filter((session: ChatSession): boolean =>
      session.title.toLowerCase().includes(keyword))
  }

  private get canStartExport(): boolean {
    return this.selectedSessionIds.length > 0 ||
      this.includeProviders ||
      this.includeKnowledge ||
      this.includeWorkspaces ||
      this.includePreferences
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

  private showExportToast(message: string | Resource, duration: number = 2000,
    tone: SnackBarTone = SnackBarTone.DEFAULT): void {
    const options: SnackBarDisplayOptions = new SnackBarDisplayOptions()
    options.message = message
    options.duration = duration
    options.tone = tone
    showSnackBar(this.getUIContext(), options)
  }

  private handleBack(): void {
    if (exportDataPathStack !== null && exportDataPathStack.size() > 0) {
      exportDataPathStack.pop()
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

  aboutToAppear(): void {
    this.loadSessions()
  }

  async loadSessions(): Promise<void> {
    this.sessions = await this.chatViewModel.getAllSessions()
    if (this.selectAll) {
      this.selectedSessionIds = this.sessions.map((s: ChatSession): string => s.id)
    }
    if (this.sessions.length === 0) {
      this.selectAll = false
    }
  }

  private setSelectAll(selected: boolean): void {
    if (this.selectAll === selected) {
      return
    }
    this.selectAll = selected
    if (selected) {
      this.selectedSessionIds = this.sessions.map((s: ChatSession): string => s.id)
    } else {
      this.selectedSessionIds = []
    }
  }

  private toggleSession(sessionId: string): void {
    const exists = this.selectedSessionIds.includes(sessionId)
    const nextIds = exists
      ? this.selectedSessionIds.filter((id: string): boolean => id !== sessionId)
      : [...this.selectedSessionIds, sessionId]
    this.selectedSessionIds = nextIds
    this.selectAll = this.sessions.length > 0 && nextIds.length === this.sessions.length
  }

  private buildExportSummaryLine(): string {
    const parts: string[] = []
    if (this.selectedSessionIds.length > 0) {
      parts.push(pickLocalizedText(`${this.selectedSessionIds.length} 个会话`, `${this.selectedSessionIds.length} chats`))
    }
    if (this.includeProviders) {
      parts.push(pickLocalizedText('服务商与图标', 'Providers & icons'))
    }
    if (this.includeKnowledge) {
      parts.push(pickLocalizedText('知识库', 'Knowledge'))
    }
    if (this.includeWorkspaces) {
      parts.push(pickLocalizedText('工作区', 'Workspaces'))
    }
    if (this.includePreferences) {
      parts.push(pickLocalizedText('设置与扩展', 'Settings'))
    }
    if (parts.length === 0) {
      return pickLocalizedText('请至少选择一项要导出的内容', 'Select at least one item to export')
    }
    return parts.join(' · ')
  }

  async startExport(): Promise<void> {
    if (!this.canStartExport) {
      this.showExportToast(
        pickLocalizedText('请至少选择一项要导出的内容', 'Please select at least one item to export'),
        2000,
        SnackBarTone.ERROR
      )
      return
    }

    this.isExporting = true
    this.exportProgress = 0

    try {
      const exportService = getImportExportService()
      const context = this.getUIContext().getHostContext()
      if (context) {
        await exportService.initialize(context)
      }

      const options: ExportOptions = {
        sessionIds: this.selectAll && this.sessions.length > 0 ? undefined : this.selectedSessionIds,
        includeAttachments: this.includeAttachments,
        includeProviders: this.includeProviders,
        includeApiKeys: true,
        includeKnowledge: this.includeKnowledge,
        includeWorkspaces: this.includeWorkspaces,
        includePreferences: this.includePreferences
      }

      const zipPath = await exportService.exportData(options, (progress: number) => {
        this.exportProgress = progress
      })

      const documentSaveOptions = new picker.DocumentSaveOptions()
      const timestamp = new Date().toISOString().replace(/[:.]/g, '-').substring(0, 19)
      documentSaveOptions.newFileNames = [`xcube_backup_${timestamp}.zip`]
      documentSaveOptions.fileSuffixChoices = ['.zip']

      if (context) {
        const documentViewPicker = new picker.DocumentViewPicker(context)
        const saveUris = await documentViewPicker.save(documentSaveOptions)

        if (saveUris && saveUris.length > 0) {
          const srcFile = fileIo.openSync(zipPath, fileIo.OpenMode.READ_ONLY)
          const destFile = fileIo.openSync(saveUris[0], fileIo.OpenMode.READ_WRITE)
          try {
            await fileIo.copyFile(srcFile.fd, destFile.fd)
          } finally {
            fileIo.closeSync(srcFile)
            fileIo.closeSync(destFile)
          }

          try {
            fileIo.unlinkSync(zipPath)
          } catch (_unlinkErr) {
          }

          this.showExportToast($r('app.string.export_success'), 2000, SnackBarTone.SUCCESS)
          this.handleBack()
        } else {
          try {
            fileIo.unlinkSync(zipPath)
          } catch (_unlinkErr) {
          }
        }
      }
    } catch (error) {
      console.error('ExportDataPage', `Export failed: ${JSON.stringify(error)}`)
      this.showExportToast($r('app.string.export_failed'), 2000, SnackBarTone.ERROR)
    } finally {
      this.isExporting = false
    }
  }

  @Builder
  private PageContent() {
    Column() {
      if (this.isExporting) {
        this.ExportingProgress()
      } else {
        Scroll(this.compactScroller) {
          Row() {
            Column() {
              Blank()
                .width('100%')
                .height(this.getCompactContentTopPadding())

              SettingsSectionHeading({ title: $r('app.string.export_options'), topGap: 16 })

              ExportOptionsPanel({
                includeAttachments: this.includeAttachments,
                includeProviders: this.includeProviders,
                includeKnowledge: this.includeKnowledge,
                includeWorkspaces: this.includeWorkspaces,
                includePreferences: this.includePreferences,
                onIncludeAttachmentsChange: (value: boolean) => { this.includeAttachments = value },
                onIncludeProvidersChange: (value: boolean) => { this.includeProviders = value },
                onIncludeKnowledgeChange: (value: boolean) => { this.includeKnowledge = value },
                onIncludeWorkspacesChange: (value: boolean) => { this.includeWorkspaces = value },
                onIncludePreferencesChange: (value: boolean) => { this.includePreferences = value }
              })

              SettingsSectionHeading({ title: $r('app.string.export_select_sessions'), topGap: 20 })
              this.SessionPickerCard()

              this.ExportSecurityNotice()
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

        this.BottomActionBar()
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  private BottomActionBar() {
    Row() {
      Column({ space: 8 }) {
        Text(this.buildExportSummaryLine())
          .fontSize(12)
          .fontColor($r('app.color.text_caption'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .textAlign(TextAlign.Center)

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
                SymbolGlyph($r('sys.symbol.arrow_up_to_line'))
                  .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                  .fontSize(16)
                  .fontColor([this.themePrimary])
                Text($r('app.string.export_start'))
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
            .enabled(this.canStartExport)
            .onClick(() => {
              this.startExport()
            })
          }
        }
        .width('100%')
        .height(48)
        .opacity(this.canStartExport ? 1 : 0.45)
        .enabled(this.canStartExport)
        .clip(false)
      }
      .width('100%')
      .constraintSize({ maxWidth: this.getContentMaxWidth() })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 16, right: 16, top: 10, bottom: this.getBottomActionBarPadding() })
    .backgroundColor(getAppUiState().themeBackground)
    .border({ width: { top: 0.5 }, color: this.dividerColor })
  }

  @Builder
  private SessionPickerCard() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column() {
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.message'))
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
            Text($r('app.string.export_select_all'))
              .font(getSettingsTypography().itemTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .width('100%')
            Text(this.sessions.length > 0
              ? pickLocalizedText(`已选 ${this.selectedSessionIds.length} / ${this.sessions.length} 个会话`,
                `${this.selectedSessionIds.length} / ${this.sessions.length} sessions selected`)
              : pickLocalizedText('当前暂无会话', 'No sessions available'))
              .fontSize(12)
              .fontColor($r('app.color.text_caption'))
              .width('100%')
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          if (this.sessions.length > 0) {
            SymbolGlyph($r('sys.symbol.chevron_down'))
              .renderingStrategy(SymbolRenderingStrategy.SINGLE)
              .fontSize(13)
              .fontColor([$r('app.color.text_secondary')])
              .rotate({ angle: this.isSessionListExpanded ? 180 : 0 })
              .animation({ duration: 180, curve: Curve.EaseOut })
              .padding({ left: 6, right: 4, top: 6, bottom: 6 })
              .onClick(() => {
                this.isSessionListExpanded = !this.isSessionListExpanded
              })
          }

          Toggle({ type: ToggleType.Switch, isOn: this.selectAll })
            .enabled(this.sessions.length > 0)
            .selectedColor(this.themePrimary)
            .systemMaterial(createAppImmersiveMaterial())
            .switchPointColor(Color.White)
            .onChange((value: boolean) => {
              if (value === this.selectAll) {
                return
              }
              this.setSelectAll(value)
            })
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          if (this.sessions.length > 0) {
            this.isSessionListExpanded = !this.isSessionListExpanded
          }
        })

        if (this.isSessionListExpanded && this.sessions.length > 0) {
          Divider().strokeWidth(0.5).color(this.dividerColor)

          if (this.sessions.length > 6) {
            Column() {
              ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
                Row({ space: 8 }) {
                  SymbolGlyph($r('sys.symbol.magnifyingglass'))
                    .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                    .fontSize(15)
                    .fontColor([$r('app.color.text_tertiary')])
                  TextInput({
                    text: this.sessionSearchQuery,
                    placeholder: pickLocalizedText('搜索会话标题...', 'Search sessions...')
                  })
                    .layoutWeight(1)
                    .height(SETTINGS_FORM_FIELD_HEIGHT - 6)
                    .fontSize(14)
                    .backgroundColor(Color.Transparent)
                    .padding(0)
                    .onChange((value: string) => {
                      this.sessionSearchQuery = value
                    })
                }
                .width('100%')
                .height(SETTINGS_FORM_FIELD_HEIGHT - 4)
                .padding({ left: 12, right: 12 })
                .alignItems(VerticalAlign.Center)
              }
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 10, bottom: 6 })
          }

          if (this.filteredSessions.length === 0) {
            Text(pickLocalizedText('未找到匹配的会话', 'No matching sessions'))
              .fontSize(13)
              .fontColor($r('app.color.text_caption'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 18, bottom: 18 })
          } else {
            ForEach(this.filteredSessions, (session: ChatSession) => {
              Column() {
                if (this.filteredSessions.length > 0 && this.filteredSessions[0].id !== session.id) {
                  Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 52 })
                }
                this.SessionRow(session)
              }
              .width('100%')
            }, (session: ChatSession) => session.id)
          }
        }
      }
      .width('100%')
      .backgroundColor(Color.Transparent)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
    }
  }

  @Builder
  private SessionRow(session: ChatSession) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.selectedSessionIds.includes(session.id)) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .renderingStrategy(SymbolRenderingStrategy.SINGLE)
            .fontSize(21)
            .fontColor([this.themePrimary])
        } else {
          SymbolGlyph($r('sys.symbol.circle'))
            .renderingStrategy(SymbolRenderingStrategy.SINGLE)
            .fontSize(21)
            .fontColor([$r('app.color.text_tertiary')])
        }
      }
      .width(26)
      .height(26)
      .flexShrink(0)

      Column({ space: 2 }) {
        Row({ space: 6 }) {
          Text(session.title)
            .font(getSettingsTypography().itemTitle)
            .fontColor(getAppUiState().themeTextPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)

          if (session.isPinned) {
            Text(pickLocalizedText('置顶', 'Pinned'))
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)
              .padding({ left: 6, right: 6, top: 1, bottom: 1 })
              .borderRadius(6)
              .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
              .flexShrink(0)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(this.buildSessionSubtitle(session))
          .fontSize(12)
          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .fontColor($r('app.color.text_caption'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.toggleSession(session.id)
    })
  }

  private buildSessionSubtitle(session: ChatSession): string {
    const parts: string[] = []
    if (session.messageCount > 0) {
      parts.push(pickLocalizedText(`${session.messageCount} 条消息`, `${session.messageCount} messages`))
    }
    const timeText = this.formatRelativeTime(session.updatedAt)
    if (timeText !== '') {
      parts.push(timeText)
    }
    return parts.join(' · ')
  }

  private formatRelativeTime(ts: number): string {
    if (ts <= 0) {
      return ''
    }
    const diffMs = Date.now() - ts
    if (diffMs < 60_000) {
      return pickLocalizedText('刚刚', 'Just now')
    }
    if (diffMs < 3_600_000) {
      const m = Math.floor(diffMs / 60_000)
      return pickLocalizedText(`${m} 分钟前`, `${m}m ago`)
    }
    if (diffMs < 86_400_000) {
      const h = Math.floor(diffMs / 3_600_000)
      return pickLocalizedText(`${h} 小时前`, `${h}h ago`)
    }
    if (diffMs < 604_800_000) {
      const d = Math.floor(diffMs / 86_400_000)
      return pickLocalizedText(`${d} 天前`, `${d}d ago`)
    }
    return new Date(ts).toLocaleDateString('zh-CN')
  }

  private getExportStageLabel(): Resource {
    if (this.exportProgress < 15) {
      return $r('app.string.export_stage_collecting')
    } else if (this.exportProgress < 30) {
      return $r('app.string.export_stage_processing')
    } else if (this.exportProgress < 65) {
      return $r('app.string.export_stage_writing')
    } else if (this.exportProgress < 90) {
      return $r('app.string.export_stage_archiving')
    }
    return $r('app.string.export_stage_finalizing')
  }

  @Builder
  private ExportingProgress() {
    Row() {
      Column() {
        ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
          Column({ space: 18 }) {
            Stack({ alignContent: Alignment.Center }) {
              Progress({ value: this.exportProgress, total: 100, type: ProgressType.Ring })
                .width(128)
                .height(128)
                .style({ strokeWidth: 9 })
                .color(this.themePrimary)

              Row({ space: 2 }) {
                Text(`${Math.floor(this.exportProgress)}`)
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
              Text($r('app.string.export_progress'))
                .font(getSettingsTypography().sectionTitle)
                .fontColor(getAppUiState().themeTextPrimary)
                .textAlign(TextAlign.Center)

              Text(this.getExportStageLabel())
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
      title: $r('app.string.export_title'),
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
  ExportSecurityNotice() {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.info_circle'))
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        .fontSize(14)
        .fontColor([$r('app.color.text_tertiary')])
        .margin({ top: 2 })
        .flexShrink(0)

      Text($r('app.string.export_security_note'))
        .fontSize(12)
        .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
        .fontColor($r('app.color.text_caption'))
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 4, right: 4, top: 12 })
  }
}

@Builder
export function ExportDataPageBuilder(name: string, param: Object) {
  NavDestination() {
    ExportDataPage()
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    exportDataPathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (exportDataPathStack !== null && exportDataPathStack.size() > 0) {
      exportDataPathStack.pop()
    }
    return true
  })
}
