import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { SettingsSectionHeading } from '../components/settings/SettingsSectionHeading'
import {
  getSettingsTypography,
  SETTINGS_HEADING_CONTENT_GAP,
  SETTINGS_SUBTITLE_LINE_HEIGHT
} from '../components/settings/SettingsTypography'
import {
  SETTINGS_FORM_FIELD_HEIGHT,
  SETTINGS_FORM_FIELD_PADDING_X,
  SETTINGS_FORM_FIELD_RADIUS,
  SETTINGS_FORM_VALUE_FONT_SIZE,
  getSheetSectionCardBg,
  getSheetSectionCardBorder
} from '../components/settings/SettingsFormSelect'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../components/ImmersiveListSurface'
import { ImmersiveFieldSurface } from '../components/ImmersiveFieldSurface'
import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { ImmersiveButtonSurface } from '../components/ImmersiveButtonSurface'
import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode } from '@kit.UIDesignKit'
import {
  ExportOptions,
  ImportOptions,
  ImportPreview,
  getImportExportService
} from '../services/ImportExportService'
import {
  getWebDAVSyncService,
  WebDAVSyncService,
  SyncStage
} from '../services/WebDAVSyncService'
import { getWebDAVService, RemoteInfo, DEFAULT_WEBDAV_FILE_NAME } from '../services/WebDAVService'
import { getPreferencesService, PreferenceKeys } from '../services/PreferencesService'
import { showSnackBar, SnackBarDisplayOptions, SnackBarTone } from '../utils/ToastUtil'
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
import { ImportOptionsPanel, ImportConflictStrategy } from '../components/sync/ImportOptionsPanel'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'

let webdavSyncPathStack: NavPathStack | null = null

@Entry
@ComponentV2
struct WebDAVSyncPage {
  private get topAvoidHeight(): number { return getAppUiState().topAvoidHeight }
  private get bottomAvoidHeight(): number { return getAppUiState().bottomAvoidHeight }
  private get themePrimary(): string { return getAppUiState().themePrimary }
  private get isDarkMode(): boolean { return getAppUiState().isDarkMode }
  private get layoutSizeClass(): string { return getAppUiState().layoutSizeClass }
  private get windowWidthVp(): number { return getAppUiState().windowWidthVp }
  private get windowHeightVp(): number { return getAppUiState().windowHeightVp }
  private get settingsDetailPresentationMode(): string { return getAppUiState().settingsDetailPresentationMode }
  private get materialType(): number { return getAppUiState().materialType }
  private get materialLevel(): number { return getAppUiState().materialLevel }

  // 配置
  @Local serverUrl: string = ''
  @Local username: string = ''
  @Local password: string = ''
  @Local remoteDir: string = ''
  @Local remoteFileName: string = DEFAULT_WEBDAV_FILE_NAME
  @Local isConfigExpanded: boolean = true

  // 同步模式: 0=上传到云端, 1=从云端恢复
  @Local activeSyncTab: number = 0

  // 导出选项
  @Local includeAttachments: boolean = true
  @Local includeProviders: boolean = true
  @Local includeKnowledge: boolean = true
  @Local includeWorkspaces: boolean = true
  @Local includePreferences: boolean = true

  // 导入选项
  @Local importProviders: boolean = true
  @Local importKnowledge: boolean = true
  @Local importWorkspaces: boolean = true
  @Local importPreferences: boolean = true
  @Local conflictStrategy: ImportConflictStrategy = 'skip'

  // 远端状态
  @Local lastSyncTime: number = 0
  @Local remoteExists: boolean = false
  @Local remoteFileSize: number = 0
  @Local hasRemoteStatus: boolean = false
  @Local refreshingStatus: boolean = false

  // 操作状态
  @Local isTesting: boolean = false
  @Local isSyncing: boolean = false
  @Local stage: SyncStage | '' = ''
  @Local progress: number = 0

  // 下载/预览状态
  @Local downloadedLocalPath: string = ''
  @Local showPreviewDialog: boolean = false
  @Local preview: ImportPreview | null = null

  private compactScroller: Scroller = new Scroller()
  private syncService: WebDAVSyncService = getWebDAVSyncService()

  private get dividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  aboutToAppear(): void {
    this.loadConfigFromPrefs()
  }

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  private getContentMaxWidth(): number {
    return getSettingsPageContentMaxWidth(this.layoutSizeClass, this.windowWidthVp, this.settingsDetailPresentationMode,
      this.windowHeightVp)
  }

  private getBaseBottomInset(): number {
    return this.px2vp(this.bottomAvoidHeight)
  }

  private getCompactTabsOverlayInset(): number {
    return getSettingsPageCompactTabsOverlayInset(this.getBaseBottomInset(), this.settingsDetailPresentationMode)
  }

  private getScrollBottomPadding(): number {
    return 36 + this.getCompactTabsOverlayInset()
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

  private showToast(message: string | Resource, duration: number = 2000,
    tone: SnackBarTone = SnackBarTone.DEFAULT): void {
    const options: SnackBarDisplayOptions = new SnackBarDisplayOptions()
    options.message = message
    options.duration = duration
    options.tone = tone
    showSnackBar(this.getUIContext(), options)
  }

  private handleBack(): void {
    if (webdavSyncPathStack !== null && webdavSyncPathStack.size() > 0) {
      webdavSyncPathStack.pop()
    }
  }

  private async loadConfigFromPrefs(): Promise<void> {
    const prefs = getPreferencesService()
    this.serverUrl = await prefs.getString(PreferenceKeys.WEBDAV_SERVER_URL, '')
    this.username = await prefs.getString(PreferenceKeys.WEBDAV_USERNAME, '')
    this.password = await prefs.getString(PreferenceKeys.WEBDAV_PASSWORD, '')
    this.remoteDir = await prefs.getString(PreferenceKeys.WEBDAV_REMOTE_DIR, '')
    const fileName = await prefs.getString(PreferenceKeys.WEBDAV_REMOTE_FILE_NAME, DEFAULT_WEBDAV_FILE_NAME)
    this.remoteFileName = fileName.length > 0 ? fileName : DEFAULT_WEBDAV_FILE_NAME
    this.lastSyncTime = await prefs.getNumber(PreferenceKeys.WEBDAV_LAST_SYNC_TIME, 0)
    this.remoteFileSize = await prefs.getNumber(PreferenceKeys.WEBDAV_LAST_BACKUP_SIZE, 0)
    // 已完成配置时默认折叠配置表单，聚焦同步操作；未配置时自动展开
    this.isConfigExpanded = !this.isConfigComplete()
  }

  private isConfigComplete(): boolean {
    return this.serverUrl.trim().length > 0 &&
      this.username.trim().length > 0 &&
      this.password.length > 0
  }

  private getServerHostSummary(): string {
    const raw = this.serverUrl.trim()
    if (raw === '') {
      return pickLocalizedText('尚未配置服务器', 'Server not configured')
    }
    const cleaned = raw.replace(/^https?:\/\//i, '').replace(/\/+$/, '')
    const dir = this.remoteDir.trim().replace(/^\/+|\/+$/g, '')
    return dir !== '' ? `${cleaned}/${dir}` : cleaned
  }

  private formatFileSize(bytes: number): string {
    if (bytes <= 0) {
      return ''
    }
    if (bytes < 1024) {
      return `${bytes} B`
    }
    if (bytes < 1024 * 1024) {
      return `${(bytes / 1024).toFixed(1)} KB`
    }
    return `${(bytes / (1024 * 1024)).toFixed(2)} MB`
  }

  private async persistConfigSilently(): Promise<void> {
    const prefs = getPreferencesService()
    await prefs.setString(PreferenceKeys.WEBDAV_SERVER_URL, this.serverUrl.trim())
    await prefs.setString(PreferenceKeys.WEBDAV_USERNAME, this.username.trim())
    await prefs.setString(PreferenceKeys.WEBDAV_PASSWORD, this.password)
    await prefs.setString(PreferenceKeys.WEBDAV_REMOTE_DIR, this.remoteDir.trim())
    const fileName = this.remoteFileName.trim().length > 0 ? this.remoteFileName.trim() : DEFAULT_WEBDAV_FILE_NAME
    await prefs.setString(PreferenceKeys.WEBDAV_REMOTE_FILE_NAME, fileName)
    this.remoteFileName = fileName
  }

  private async saveConfig(): Promise<void> {
    await this.persistConfigSilently()
    if (this.isConfigComplete()) {
      this.isConfigExpanded = false
    }
    this.showToast($r('app.string.webdav_config_saved'), 1500, SnackBarTone.SUCCESS)
  }

  private async testConnection(): Promise<void> {
    if (!this.isConfigComplete()) {
      this.showToast($r('app.string.webdav_config_incomplete'), 2000, SnackBarTone.ERROR)
      return
    }
    this.isTesting = true
    try {
      await this.persistConfigSilently()
      const result = await getWebDAVService().testConnection({
        serverUrl: this.serverUrl.trim(),
        username: this.username.trim(),
        password: this.password,
        remoteDir: this.remoteDir.trim()
      })
      if (result.ok) {
        this.showToast($r('app.string.webdav_test_success'), 2000, SnackBarTone.SUCCESS)
      } else {
        this.showToast(result.message, 3000, SnackBarTone.ERROR)
      }
    } finally {
      this.isTesting = false
    }
  }

  private async refreshRemoteStatus(): Promise<void> {
    if (!this.isConfigComplete()) {
      this.isConfigExpanded = true
      this.showToast($r('app.string.webdav_config_incomplete'), 2000, SnackBarTone.ERROR)
      return
    }
    this.refreshingStatus = true
    try {
      await this.persistConfigSilently()
      const info: RemoteInfo = await this.syncService.getRemoteStatus()
      this.hasRemoteStatus = true
      this.remoteExists = info.exists
      if (info.exists && info.size > 0) {
        this.remoteFileSize = info.size
      }
      if (!info.exists && info.statusCode !== 404 && info.message !== '') {
        this.showToast(info.message, 3000, SnackBarTone.ERROR)
      }
    } finally {
      this.refreshingStatus = false
    }
  }

  private async ensureContextInitialized(): Promise<boolean> {
    const context = this.getUIContext().getHostContext()
    if (!context) {
      this.showToast(pickLocalizedText('应用上下文不可用', 'Application context unavailable'), 2000, SnackBarTone.ERROR)
      return false
    }
    getWebDAVService().initialize(context)
    this.syncService.initialize(context)
    await getImportExportService().initialize(context)
    return true
  }

  private async startUpload(): Promise<void> {
    if (!this.isConfigComplete()) {
      this.isConfigExpanded = true
      this.showToast($r('app.string.webdav_config_incomplete'), 2000, SnackBarTone.ERROR)
      return
    }
    if (!await this.ensureContextInitialized()) {
      return
    }
    await this.persistConfigSilently()

    this.isSyncing = true
    this.stage = 'exporting'
    this.progress = 0

    const options: ExportOptions = {
      includeAttachments: this.includeAttachments,
      includeProviders: this.includeProviders,
      includeApiKeys: true,
      includeKnowledge: this.includeKnowledge,
      includeWorkspaces: this.includeWorkspaces,
      includePreferences: this.includePreferences
    }

    try {
      const result = await this.syncService.syncUp(options, (stage: SyncStage, ratio: number) => {
        this.stage = stage
        this.progress = Math.floor(ratio * 100)
      })
      if (result.ok) {
        this.lastSyncTime = Date.now()
        this.hasRemoteStatus = true
        this.remoteExists = true
        if (result.fileSize > 0) {
          this.remoteFileSize = result.fileSize
        }
        this.showToast($r('app.string.webdav_sync_success'), 2000, SnackBarTone.SUCCESS)
      } else {
        const message = result.message !== '' ? result.message : pickLocalizedText('同步失败', 'Sync failed')
        this.showToast(message, 3000, SnackBarTone.ERROR)
      }
    } finally {
      this.isSyncing = false
      this.stage = ''
      this.progress = 0
    }
  }

  private async startDownload(): Promise<void> {
    if (!this.isConfigComplete()) {
      this.isConfigExpanded = true
      this.showToast($r('app.string.webdav_config_incomplete'), 2000, SnackBarTone.ERROR)
      return
    }
    if (!await this.ensureContextInitialized()) {
      return
    }
    await this.persistConfigSilently()

    this.isSyncing = true
    this.stage = 'downloading'
    this.progress = 0

    try {
      const downloadResult = await this.syncService.downloadRemoteToLocal((stage: SyncStage, ratio: number) => {
        this.stage = stage
        this.progress = Math.floor(ratio * 100)
      })
      if (!downloadResult.ok) {
        const message = downloadResult.message !== '' ? downloadResult.message : pickLocalizedText('下载失败', 'Download failed')
        this.showToast(message, 3000, SnackBarTone.ERROR)
        return
      }
      this.downloadedLocalPath = downloadResult.localPath
      this.preview = await this.syncService.previewLocal(this.downloadedLocalPath)
      this.showPreviewDialog = true
    } catch (error) {
      console.error('WebDAVSyncPage', `Download/preview failed: ${JSON.stringify(error)}`)
      this.showToast(pickLocalizedText('下载或预览失败', 'Download or preview failed'), 3000, SnackBarTone.ERROR)
      this.cleanupDownload()
    } finally {
      this.isSyncing = false
      this.stage = ''
      this.progress = 0
    }
  }

  private cleanupDownload(): void {
    if (this.downloadedLocalPath !== '') {
      this.syncService.cleanupLocal(this.downloadedLocalPath)
      this.downloadedLocalPath = ''
    }
    this.preview = null
    this.showPreviewDialog = false
  }

  private async confirmImport(): Promise<void> {
    if (this.downloadedLocalPath === '' || this.preview === null) {
      this.showPreviewDialog = false
      return
    }
    this.showPreviewDialog = false
    this.isSyncing = true
    this.stage = 'importing'
    this.progress = 0

    const options: ImportOptions = {
      conflictStrategy: this.conflictStrategy,
      importProviders: this.importProviders,
      importKnowledge: this.importKnowledge,
      importWorkspaces: this.importWorkspaces,
      importPreferences: this.importPreferences
    }

    try {
      const result = await this.syncService.importLocal(this.downloadedLocalPath, options,
        (stage: SyncStage, ratio: number) => {
          this.stage = stage
          this.progress = Math.floor(ratio * 100)
        })
      if (result.ok && result.result !== null) {
        const r = result.result
        const parts: string[] = []
        if (r.imported > 0) {
          parts.push(pickLocalizedText(`导入 ${r.imported} 个会话`, `Imported ${r.imported} chats`))
        }
        if (r.overwritten > 0) {
          parts.push(pickLocalizedText(`覆盖 ${r.overwritten} 个`, `overwrote ${r.overwritten}`))
        }
        if (r.skipped > 0) {
          parts.push(pickLocalizedText(`跳过 ${r.skipped} 个`, `skipped ${r.skipped}`))
        }
        if (r.knowledgeImported > 0) {
          parts.push(pickLocalizedText(`知识库 ${r.knowledgeImported} 份`, `${r.knowledgeImported} KB docs`))
        }
        if (r.workspacesRestored > 0) {
          parts.push(pickLocalizedText(`工作区 ${r.workspacesRestored} 个`, `${r.workspacesRestored} workspaces`))
        }
        if (r.preferencesRestored > 0) {
          parts.push(pickLocalizedText(`偏好设置 ${r.preferencesRestored} 项`, `${r.preferencesRestored} settings`))
        }
        const summary = parts.length > 0 ? parts.join('，') : pickLocalizedText('导入完成', 'Import completed')
        this.lastSyncTime = Date.now()
        this.showToast(summary, 3200, SnackBarTone.SUCCESS)
      } else {
        this.showToast(result.message !== '' ? result.message : pickLocalizedText('导入失败', 'Import failed'),
          3000, SnackBarTone.ERROR)
      }
    } finally {
      this.downloadedLocalPath = ''
      this.preview = null
      this.isSyncing = false
      this.stage = ''
      this.progress = 0
    }
  }

  private getStageMessage(): Resource | string {
    if (this.stage === 'exporting') {
      return $r('app.string.webdav_stage_exporting')
    } else if (this.stage === 'uploading') {
      return $r('app.string.webdav_stage_uploading')
    } else if (this.stage === 'downloading') {
      return $r('app.string.webdav_stage_downloading')
    } else if (this.stage === 'importing') {
      return $r('app.string.webdav_stage_importing')
    }
    return ''
  }

  private formatDateTime(ts: number): string {
    if (ts <= 0) {
      return ''
    }
    return new Date(ts).toLocaleString('zh-CN')
  }

  @Builder
  private InputRow(label: Resource, value: string, placeholder: Resource | string, isPassword: boolean,
    onChange: (text: string) => void) {
    Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
      Text(label)
        .font(getSettingsTypography().fieldLabel)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
      ImmersiveFieldSurface({ cornerRadius: SETTINGS_FORM_FIELD_RADIUS }) {
        TextInput({ text: value, placeholder: placeholder })
          .width('100%')
          .height(SETTINGS_FORM_FIELD_HEIGHT)
          .backgroundColor(Color.Transparent)
          .type(isPassword ? InputType.Password : InputType.Normal)
          .fontSize(SETTINGS_FORM_VALUE_FONT_SIZE)
          .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
          .padding({ left: SETTINGS_FORM_FIELD_PADDING_X, right: SETTINGS_FORM_FIELD_PADDING_X })
          .onChange(onChange)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  @Builder
  private RemoteOverviewCard() {
    Column() {
      ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
        Column() {
          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.icloud'))
                .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                .fontSize(20)
                .fontColor([this.themePrimary])
            }
            .width(40)
            .height(40)
            .borderRadius(12)
            .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
            .flexShrink(0)

            Column({ space: 2 }) {
              Text(this.isConfigComplete()
                ? pickLocalizedText('WebDAV 云端备份', 'WebDAV Cloud Backup')
                : pickLocalizedText('未配置 WebDAV', 'WebDAV Not Configured'))
                .font(getSettingsTypography().sectionTitle)
                .fontColor(getAppUiState().themeTextPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')

              Text(this.getServerHostSummary())
                .fontSize(12)
                .fontColor($r('app.color.text_caption'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Button({ type: ButtonType.Circle, stateEffect: true }) {
              if (this.refreshingStatus) {
                LoadingProgress()
                  .width(16)
                  .height(16)
                  .color(this.themePrimary)
              } else {
                SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                  .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                  .fontSize(16)
                  .fontColor([this.themePrimary])
              }
            }
            .width(34)
            .height(34)
            .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '24' : '14'))
            .enabled(!this.refreshingStatus && !this.isSyncing)
            .onClick(() => {
              this.refreshRemoteStatus()
            })
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 14, bottom: 12 })
          .alignItems(VerticalAlign.Center)

          Divider().strokeWidth(0.5).color(this.dividerColor)

          Row() {
            Text($r('app.string.webdav_last_sync_time'))
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)
            if (this.lastSyncTime > 0) {
              Text(this.formatDateTime(this.lastSyncTime))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(getAppUiState().themeTextPrimary)
            } else {
              Text($r('app.string.webdav_last_sync_never'))
                .fontSize(13)
                .fontColor($r('app.color.text_caption'))
            }
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })

          Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 14 })

          Row() {
            Text($r('app.string.webdav_remote_file_size'))
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)
            if (!this.hasRemoteStatus) {
              Text(this.remoteFileSize > 0
                ? pickLocalizedText(`上次 ${this.formatFileSize(this.remoteFileSize)}`, `Last ${this.formatFileSize(this.remoteFileSize)}`)
                : '—')
                .fontSize(13)
                .fontColor($r('app.color.text_caption'))
            } else if (this.remoteExists) {
              Text(this.remoteFileSize > 0
                ? pickLocalizedText(`已有备份 · ${this.formatFileSize(this.remoteFileSize)}`, `Available · ${this.formatFileSize(this.remoteFileSize)}`)
                : $r('app.string.webdav_remote_backup_present'))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.themePrimary)
            } else {
              Text($r('app.string.webdav_no_remote_backup'))
                .fontSize(13)
                .fontColor($r('app.color.text_caption'))
            }
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: 12 })
        }
        .width('100%')
        .backgroundColor(Color.Transparent)
        .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      }
    }
    .width('100%')
    .margin({ top: 16 })
  }

  @Builder
  private SyncOperationSection() {
    SettingsSectionHeading({
      title: pickLocalizedText('备份与恢复', 'Backup & Restore'),
      topGap: 20
    })

    // 模式切换胶囊
    Row({ space: 6 }) {
      this.SyncModeTabButton(
        0,
        $r('sys.symbol.arrow_up_to_line'),
        pickLocalizedText('上传到云端', 'Upload Backup')
      )
      this.SyncModeTabButton(
        1,
        $r('sys.symbol.arrow_down_to_line'),
        pickLocalizedText('从云端恢复', 'Restore Backup')
      )
    }
    .width('100%')
    .padding(4)
    .borderRadius(14)
    .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
    .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })
    .margin({ bottom: 12 })

    if (this.activeSyncTab === 0) {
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
              Text($r('app.string.webdav_upload_backup'))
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
          .enabled(!this.isSyncing)
          .onClick(() => { this.startUpload() })
        }
      }
      .width('100%')
      .height(48)
      .margin({ top: 14 })
      .enabled(!this.isSyncing)
      .clip(false)
    } else {
      ImportOptionsPanel({
        importProviders: this.importProviders,
        importKnowledge: this.importKnowledge,
        importWorkspaces: this.importWorkspaces,
        importPreferences: this.importPreferences,
        conflictStrategy: this.conflictStrategy,
        hasConflicts: false,
        showConflictStrategyAlways: true,
        radioGroup: 'webdavConflictStrategy',
        onImportProvidersChange: (value: boolean) => { this.importProviders = value },
        onImportKnowledgeChange: (value: boolean) => { this.importKnowledge = value },
        onImportWorkspacesChange: (value: boolean) => { this.importWorkspaces = value },
        onImportPreferencesChange: (value: boolean) => { this.importPreferences = value },
        onConflictStrategyChange: (value: ImportConflictStrategy) => { this.conflictStrategy = value }
      })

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
              Text($r('app.string.webdav_download_backup'))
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
          .enabled(!this.isSyncing)
          .onClick(() => { this.startDownload() })
        }
      }
      .width('100%')
      .height(48)
      .margin({ top: 14 })
      .enabled(!this.isSyncing)
      .clip(false)
    }
  }

  @Builder
  private SyncModeTabButton(tabIndex: number, icon: Resource, label: string) {
    Row({ space: 6 }) {
      SymbolGlyph(icon)
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        .fontSize(15)
        .fontColor([this.activeSyncTab === tabIndex ? this.themePrimary : $r('app.color.text_secondary')])
      Text(label)
        .fontSize(14)
        .fontWeight(this.activeSyncTab === tabIndex ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.activeSyncTab === tabIndex ? this.themePrimary : $r('app.color.text_secondary'))
    }
    .layoutWeight(1)
    .height(38)
    .borderRadius(10)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.activeSyncTab === tabIndex
      ? withColorAlpha(this.themePrimary, this.isDarkMode ? '28' : '18')
      : Color.Transparent)
    .onClick(() => {
      this.activeSyncTab = tabIndex
    })
  }

  @Builder
  private ConfigSection() {
    SettingsSectionHeading({ title: $r('app.string.webdav_section_config'), topGap: 24 })

    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column() {
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.link'))
              .renderingStrategy(SymbolRenderingStrategy.SINGLE)
              .fontSize(16)
              .fontColor([this.themePrimary])
          }
          .width(34)
          .height(34)
          .borderRadius(10)
          .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
          .flexShrink(0)

          Column({ space: 2 }) {
            Text(pickLocalizedText('连接与路径配置', 'Connection & Path'))
              .font(getSettingsTypography().itemTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .width('100%')
            Text(this.isConfigComplete()
              ? `${this.username.trim()} · ${this.remoteFileName}`
              : pickLocalizedText('填写服务器地址、账号与应用密码', 'Enter server URL, username, and app password'))
              .fontSize(12)
              .fontColor($r('app.color.text_caption'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          SymbolGlyph($r('sys.symbol.chevron_down'))
            .renderingStrategy(SymbolRenderingStrategy.SINGLE)
            .fontSize(13)
            .fontColor([$r('app.color.text_secondary')])
            .rotate({ angle: this.isConfigExpanded ? 180 : 0 })
            .animation({ duration: 180, curve: Curve.EaseOut })
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.isConfigExpanded = !this.isConfigExpanded
        })

        if (this.isConfigExpanded) {
          Divider().strokeWidth(0.5).color(this.dividerColor)

          Column({ space: 12 }) {
            this.InputRow($r('app.string.webdav_server_url'), this.serverUrl,
              $r('app.string.webdav_server_url_placeholder'), false,
              (text: string) => { this.serverUrl = text })
            this.InputRow($r('app.string.webdav_username'), this.username,
              pickLocalizedText('账号或邮箱', 'Account or email'), false,
              (text: string) => { this.username = text })
            this.InputRow($r('app.string.webdav_password'), this.password,
              pickLocalizedText('应用专用密码', 'App-specific password'), true,
              (text: string) => { this.password = text })
            this.InputRow($r('app.string.webdav_remote_dir'), this.remoteDir,
              $r('app.string.webdav_remote_dir_placeholder'), false,
              (text: string) => { this.remoteDir = text })
            this.InputRow($r('app.string.webdav_remote_file_name'), this.remoteFileName,
              DEFAULT_WEBDAV_FILE_NAME, false,
              (text: string) => { this.remoteFileName = text })

            Row({ space: 10 }) {
              Stack({ alignContent: Alignment.TopStart }) {
                ImmersiveButtonSurface({
                  materialFactory: () => (createAppImmersiveMaterial({
                    materialColor: Color.Transparent,
                    interactive: true,
                    lightEffect: { color: undefined }
                  })),
                  cornerRadius: 12
                }) {
                  Button({ type: ButtonType.Normal, stateEffect: true }) {
                    Row({ space: 6 }) {
                      if (this.isTesting) {
                        LoadingProgress()
                          .width(15)
                          .height(15)
                          .color(this.themePrimary)
                      }
                      Text($r('app.string.webdav_test_connection'))
                        .fontSize(14)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.themePrimary)
                    }
                    .justifyContent(FlexAlign.Center)
                  }
                  .height(42)
                  .width('100%')
                  .backgroundColor(Color.Transparent)
                  .borderRadius(12)
                  .enabled(!this.isTesting && !this.isSyncing)
                  .onClick(() => { this.testConnection() })
                }
              }
              .layoutWeight(1)
              .height(42)
              .enabled(!this.isTesting && !this.isSyncing)
              .clip(false)

              Stack({ alignContent: Alignment.TopStart }) {
                ImmersiveButtonSurface({
                  materialFactory: () => (createAppImmersiveMaterial({
                    materialColor: withColorAlpha(this.themePrimary, '26'),
                    interactive: true,
                    lightEffect: { color: undefined }
                  })),
                  cornerRadius: 12
                }) {
                  Button($r('app.string.webdav_save_config'))
                    .height(42)
                    .width('100%')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .backgroundColor(Color.Transparent)
                    .fontColor(this.themePrimary)
                    .borderRadius(12)
                    .enabled(!this.isSyncing)
                    .onClick(() => { this.saveConfig() })
                }
              }
              .layoutWeight(1)
              .height(42)
              .enabled(!this.isSyncing)
              .clip(false)
            }
            .width('100%')
            .margin({ top: 4 })

            Column({ space: 6 }) {
              Text($r('app.string.webdav_directory_must_exist_note'))
                .fontSize(12)
                .width('100%')
                .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                .fontColor($r('app.color.text_caption'))

              Text($r('app.string.webdav_security_note'))
                .fontSize(12)
                .width('100%')
                .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
                .fontColor($r('app.color.text_caption'))
            }
            .width('100%')
            .margin({ top: 4 })
          }
          .width('100%')
          .padding(14)
        }
      }
      .width('100%')
      .backgroundColor(Color.Transparent)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
    }
  }

  @Builder
  private SyncProgress() {
    Row() {
      Column() {
        ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
          Column({ space: 18 }) {
            Stack({ alignContent: Alignment.Center }) {
              Progress({ value: this.progress, total: 100, type: ProgressType.Ring })
                .width(128)
                .height(128)
                .style({ strokeWidth: 9 })
                .color(this.themePrimary)

              Row({ space: 2 }) {
                Text(`${this.progress}`)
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

            Text(this.getStageMessage())
              .font(getSettingsTypography().sectionTitle)
              .fontColor(getAppUiState().themeTextPrimary)
              .textAlign(TextAlign.Center)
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
    .padding({ left: 16, right: 16 })
  }

  @Builder
  private PreviewDialog() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: 14 }) {
        Text($r('app.string.webdav_preview_title'))
          .font(getSettingsTypography().pageTitle)
          .width('100%')
          .textAlign(TextAlign.Center)
          .fontColor(getAppUiState().themeTextPrimary)

        if (this.preview !== null) {
          Column() {
            this.PreviewInfoRow(
              pickLocalizedText('对话会话', 'Sessions'),
              pickLocalizedText(
                `${this.preview!.sessionsCount} 个 · ${this.preview!.messagesCount} 条消息`,
                `${this.preview!.sessionsCount} · ${this.preview!.messagesCount} msgs`
              )
            )
            if (this.preview!.attachmentsCount > 0) {
              Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 14 })
              this.PreviewInfoRow(
                pickLocalizedText('聊天附件', 'Attachments'),
                pickLocalizedText(`${this.preview!.attachmentsCount} 个`, `${this.preview!.attachmentsCount}`)
              )
            }
            if (this.preview!.providersCount > 0) {
              Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 14 })
              this.PreviewInfoRow(
                pickLocalizedText('服务商与图标', 'Providers & Icons'),
                pickLocalizedText(
                  `${this.preview!.providersCount} 个` +
                    ((this.preview!.providerIconsCount + this.preview!.cachedIconsCount) > 0
                      ? `（含 ${this.preview!.providerIconsCount + this.preview!.cachedIconsCount} 个图标）`
                      : ''),
                  `${this.preview!.providersCount}`
                )
              )
            }
            if (this.preview!.knowledgeCount > 0) {
              Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 14 })
              this.PreviewInfoRow(
                pickLocalizedText('知识库文档', 'Knowledge Docs'),
                pickLocalizedText(`${this.preview!.knowledgeCount} 份`, `${this.preview!.knowledgeCount}`)
              )
            }
            if (this.preview!.workspacesCount > 0) {
              Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 14 })
              this.PreviewInfoRow(
                pickLocalizedText('Python 工作区', 'Workspaces'),
                pickLocalizedText(
                  `${this.preview!.workspacesCount} 个 · ${this.preview!.workspaceFilesCount} 个文件`,
                  `${this.preview!.workspacesCount} · ${this.preview!.workspaceFilesCount} files`
                )
              )
            }
            if (this.preview!.preferencesCount > 0) {
              Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 14 })
              this.PreviewInfoRow(
                pickLocalizedText('偏好设置与扩展', 'Preferences'),
                pickLocalizedText(`${this.preview!.preferencesCount} 项`, `${this.preview!.preferencesCount}`)
              )
            }
            if (this.preview!.conflicts.length > 0) {
              Divider().strokeWidth(0.5).color(this.dividerColor).margin({ left: 14 })
              Row({ space: 8 }) {
                SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
                  .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                  .fontSize(15)
                  .fontColor([$r('app.color.status_error')])
                Text(pickLocalizedText('检测到冲突会话', 'Conflicting Sessions'))
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.status_error'))
                  .layoutWeight(1)
                Text(pickLocalizedText(`${this.preview!.conflicts.length} 个`, `${this.preview!.conflicts.length}`))
                  .fontSize(14)
                  .fontColor($r('app.color.status_error'))
                  .fontWeight(FontWeight.Medium)
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 11, bottom: 11 })
              .alignItems(VerticalAlign.Center)
            }
          }
          .width('100%')
          .borderRadius(14)
          .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
          .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })
        }

        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.TopStart }) {
            ImmersiveButtonSurface({
              materialFactory: () => (createAppImmersiveMaterial({
                materialColor: Color.Transparent,
                interactive: true,
                lightEffect: { color: undefined }
              })),
              cornerRadius: 12
            }) {
              Button($r('app.string.webdav_preview_cancel'))
                .height(44)
                .width('100%')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .backgroundColor(Color.Transparent)
                .fontColor(getAppUiState().themeTextPrimary)
                .borderRadius(12)
                .onClick(() => { this.cleanupDownload() })
            }
          }
          .layoutWeight(1)
          .height(44)
          .clip(false)

          Stack({ alignContent: Alignment.TopStart }) {
            ImmersiveButtonSurface({
              materialFactory: () => (createAppImmersiveMaterial({
                materialColor: withColorAlpha(this.themePrimary, '26'),
                interactive: true,
                lightEffect: { color: undefined }
              })),
              cornerRadius: 12
            }) {
              Button($r('app.string.webdav_preview_confirm'))
                .fontColor(this.themePrimary)
                .height(44)
                .width('100%')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .backgroundColor(Color.Transparent)
                .borderRadius(12)
                .onClick(() => { this.confirmImport() })
            }
          }
          .layoutWeight(1)
          .height(44)
          .clip(false)
        }
        .width('100%')
        .margin({ top: 4 })
      }
      .width('100%')
      .padding(20)
      .backgroundColor(Color.Transparent)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
    }
  }

  @Builder
  private PreviewInfoRow(label: string, value: string) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor(getAppUiState().themeTextPrimary)
        .layoutWeight(1)
      Text(value)
        .fontSize(14)
        .fontColor($r('app.color.text_secondary'))
        .fontWeight(FontWeight.Medium)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
  }

  @Builder
  private MainContent() {
    Scroll(this.compactScroller) {
      Row() {
        Column() {
          Blank().width('100%').height(this.getCompactContentTopPadding())

          this.RemoteOverviewCard()
          this.SyncOperationSection()
          this.ConfigSection()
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
  }

  @Builder
  private PageContent() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.isSyncing) {
        this.SyncProgress()
      } else {
        this.MainContent()
      }
      if (this.showPreviewDialog) {
        Column() {
          Column() {
            this.PreviewDialog()
          }
          .width('90%')
          .constraintSize({ maxWidth: 440 })
          .onClick(() => {})
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor('#66000000')
        .onClick(() => {
          this.cleanupDownload()
        })
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  private CompactTitleStackBuilder() {
    SettingsCompactTitleBarContent({
      title: $r('app.string.settings_webdav_sync'),
      onBack: () => { this.handleBack() }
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
}

@Builder
export function WebDAVSyncPageBuilder(name: string, param: Object) {
  NavDestination() {
    WebDAVSyncPage()
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    webdavSyncPathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (webdavSyncPathStack !== null && webdavSyncPathStack.size() > 0) {
      webdavSyncPathStack.pop()
    }
    return true
  })
}
