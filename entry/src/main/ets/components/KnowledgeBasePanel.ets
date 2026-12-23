import { createAppImmersiveMaterial, createInteractiveControlMaterial } from '../utils/AppMaterial'
import { AdaptiveBindSheetSize, withAdaptiveSheetOptions } from '../utils/AdaptiveSheetOptions'
import { DRAWN_TITLE_ACTION_SIZE, shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import {
  APP_MENU_BORDER_RADIUS,
  APP_MENU_ITEM_FONT,
  createMenuSymbolIcon,
  getAppMenuOptions,
  shouldUseWrappedMaterial,
  WrappedMaterialModifier
} from '../utils/WrappedMaterialSupport'
import { KNOWLEDGE_FILE_TYPES, KnowledgeFileCatalog, KnowledgeFileEntry, KnowledgeFileSort,
  KnowledgeFileType } from '../utils/KnowledgeFileCatalog'
import { MANUSCRIPT_HEADING_FONT } from '../utils/ManuscriptVisualUtils'
import { KnowledgeFileRow } from './KnowledgeFileRow'
import { NavIcon } from './NavIcon'
import { NavIconKey } from '../config/NavIconConfig'
import { getListCardMargin } from './ImmersiveListSurface'
import { IMMERSIVE_MATERIAL_SHADOW_OUTSET } from './ImmersiveMaterialBackdrop'
import { ListMaterialScope } from './ListMaterialScope'
import { getAppPageBackgroundColor } from './AppThemeBackgroundLayer'
import {
  ChipGroupV2, ChipGroupV2Items, ChipGroupV2ItemConfig, ChipGroupV2ItemStyle,
  ChipGroupV2Padding, ChipGroupV2Space, ColorMetrics, curves, LengthMetrics, LengthUnit
} from '@kit.ArkUI'
import { vibrator } from '@kit.SensorServiceKit'
import { picker } from '@kit.CoreFileKit'
import { pdfService, pdfViewManager, PdfView } from '@kit.PDFKit'
import {
  KnowledgeDocument,
  KnowledgeDocumentService,
  KnowledgeDocumentStatus,
  KnowledgeImportResult,
  KnowledgeTextPreview
} from '../services/KnowledgeDocumentService'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { getPreferencesService } from '../services/PreferencesService'
import {
  bumpKnowledgeIconPlayEpoch,
  closeKnowledgeIconMountWindow,
  getAppUiState
} from '../state/AppUiState'
import { VisualEffectsMode } from '../models/ThemeColors'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { showSnackBar, SnackBarDisplayOptions, SnackBarTone } from '../utils/ToastUtil'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode } from '@kit.UIDesignKit'
import { getHdsStatusBarContentColor } from '../utils/HdsVisualEffectUtil'
import { formatWorkspaceFileSize } from '../utils/WorkspaceExplorerTree'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'
import { HdsSheetContainer } from './HdsSheetContainer'
import { EmailKnowledgeCategory } from './EmailKnowledgeCategory'
import { ManuscriptPageTitle } from './index/ManuscriptPageTitle'
import { MANUSCRIPT_TOP_ACTION_SIZE } from './index/ManuscriptTopArcButton'
import {
  OperationIconKind,
  resolveOperationAccentColor,
  resolveOperationIconResource
} from '../config/OperationIconConfig'
import { OperationIcon } from './OperationIcon'
import { preloadKnowledgeIcons } from '../utils/KnowledgeIconPreloadCache'

const FILE_TOOLBAR_ROW_GAP: number = 8
const FILE_TOOLBAR_ITEM_GAP: number = 4
const FILE_LIST_TOP_GAP: number = 8
const FILTER_CHIP_HEIGHT: number = 32
const FILTER_FONT_SIZE: number = 13
const FILTER_END_FADE: number = 16
const SWIPE_ACTION_BUTTON_SIZE: number = 52

interface SwipeRowVerticalBounds {
  windowY: number
  height: number
}

@ComponentV2
export struct KnowledgeBasePanel {
  @Param uploadRequestTick: number = 0
  @Param emailImportRequestTick: number = 0
  @Param refreshRequestTick: number = 0
  @Param listScroller: ListScroller = new ListScroller()
  @Param topSpacerHeight: number = 0
  @Param titleActionCenterY: number = -1
  @Param titleActionPitch: number = 0
  @Param bottomSpacerHeight: number = 100
  @Param splitPreviewMode: boolean = false
  @Param useCrossLayerSwipeUpdate: boolean = false
  @Param splitListPaneWidth: number = 340
  @Param leadingInsetVp: number = 0
  @Param splitTitleBarOptions: HdsNavigationTitleBarOptions | undefined = undefined
  @Local files: KnowledgeFileEntry[] = []
  @Local isLoading: boolean = true
  @Local isWorking: boolean = false
  @Local processingDocumentId: string = ''
  @Local recentlyReadyDocIds: string[] = []
  @Local showPreviewSheet: boolean = false
  @Local previewTitle: string = ''
  @Local previewKind: string = ''
  @Local previewPath: string = ''
  @Local previewText: string = ''
  @Local previewTextTruncated: boolean = false
  @Local previewLoading: boolean = false
  @Local previewError: string = ''
  @Local previewDocumentId: string = ''
  @Local selectedType: KnowledgeFileType = KnowledgeFileType.All
  @Local sortOrder: KnowledgeFileSort = KnowledgeFileSort.Recent
  @Local fileQuery: string = ''
  @Local private headerCollapsed: boolean = getPreferencesService().getKnowledgeHeaderCollapsedSync()
  @Local private paneWindowY: number = -1
  @Local private rootWindowY: number = -1
  @Local private filterViewportWidth: number = 0
  @Local private swipeOverlayDoc: KnowledgeDocument | null = null
  @Local private swipeOverlayTopY: number = 0
  @Local private swipeOverlayTranslateX: number = -SWIPE_ACTION_BUTTON_SIZE - 8
  @Local private swipeOverlayOpacity: number = 0
  @Local private swipeStartActiveId: string = ''
  @Local private swipeStartPlayTick: number = 0
  @Local private swipeEndActiveId: string = ''
  @Local private swipeEndPlayTick: number = 0
  private swipeStartOpenIds: Set<string> = new Set()
  private swipeEndOpenIds: Set<string> = new Set()
  private swipeAnimTimerId: number = -1
  private readyBadgeTimers: Map<string, number> = new Map()
  private swipeLastOffsetByDocId: Map<string, number> = new Map()
  private rowVerticalBoundsByDocId: Map<string, SwipeRowVerticalBounds> = new Map()

  private readonly sortOptions: SelectOption[] = [
    { value: $r('app.string.knowledge_sort_recent') },
    { value: $r('app.string.knowledge_sort_name') },
    { value: $r('app.string.knowledge_sort_size') },
    { value: $r('app.string.knowledge_sort_type') }
  ]
  private service: KnowledgeDocumentService = ServiceRegistry.knowledgeDocuments()
  private handledUploadRequestTick: number = 0
  private handledRefreshRequestTick: number = 0
  private hasToggledHeaderCollapsed: boolean = false
  private listRevision: number = 0
  private pdfPreviewController: pdfViewManager.PdfController = new pdfViewManager.PdfController()

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get listHorizontalPadding(): number {
    return this.isManuscriptMode ? 32 : 16
  }

  private get listLeadingPadding(): number {
    return this.leadingInsetVp + this.listHorizontalPadding
  }

  @Computed
  private get toolbarHeight(): number {
    if (this.isManuscriptMode) return MANUSCRIPT_TOP_ACTION_SIZE
    if (shouldUseDrawnNavigation()) return DRAWN_TITLE_ACTION_SIZE
    const height = LengthMetrics.resource($r('sys.float.titlebar_icon_background_height'))
    return height.unit === LengthUnit.PX ? this.getUIContext().px2vp(height.value) : height.value
  }

  private get expandedHeaderHeight(): number {
    return this.toolbarHeight + FILTER_CHIP_HEIGHT + FILE_TOOLBAR_ROW_GAP
  }

  private get baseHeaderHeight(): number {
    return this.headerCollapsed ? this.toolbarHeight : this.expandedHeaderHeight
  }

  private get headerHeight(): number {
    return this.baseHeaderHeight
  }

  private get toolbarTop(): number {
    if (this.isManuscriptMode || this.titleActionCenterY < 0 || this.paneWindowY < 0) return this.topSpacerHeight
    return Math.max(0, this.titleActionCenterY - this.paneWindowY + this.toolbarHeight / 2 + FILE_TOOLBAR_ROW_GAP)
  }

  private get trailingControlWidth(): number {
    const size = this.toolbarHeight
    if (this.isManuscriptMode) return size * 2
    if (this.titleActionPitch > 0 && this.titleActionPitch < size * 2) return size + this.titleActionPitch
    return size * 2 + (shouldUseDrawnNavigation() ? FILE_TOOLBAR_ITEM_GAP : 8)
  }

  private get sortButtonLabel(): ResourceStr {
    if (this.sortOrder === KnowledgeFileSort.Recent) return $r('app.string.knowledge_sort_recent_short')
    if (this.sortOrder === KnowledgeFileSort.Size) return $r('app.string.knowledge_sort_size_short')
    return this.sortOptions[this.sortOrder].value
  }

  @Computed
  private get catalog(): KnowledgeFileCatalog {
    return new KnowledgeFileCatalog(this.files, this.sortOrder)
  }

  @Computed
  private get visibleFiles(): KnowledgeFileEntry[] {
    return this.catalog.files(this.selectedType, this.fileQuery)
  }

  @Computed
  private get emptySelectedType(): KnowledgeFileType {
    return this.catalog.hasCategory(this.selectedType) ? KnowledgeFileType.All : this.selectedType
  }

  @Computed
  private get filterTypes(): KnowledgeFileType[] {
    return KNOWLEDGE_FILE_TYPES.filter((type: KnowledgeFileType): boolean =>
      this.catalog.hasCategory(type) || type === this.emptySelectedType)
  }

  @Computed
  private get filterItems(): ChipGroupV2Items {
    const resources = this.getUIContext().getHostContext()?.resourceManager
    return new ChipGroupV2Items(this.filterTypes.map((type: KnowledgeFileType): ChipGroupV2ItemConfig => {
      const label = this.getTypeLabel(type)
      const text = typeof label === 'string' ? label : resources?.getStringSync(label.id) ?? ''
      return {
        label: {
          text: text,
          fontSize: LengthMetrics.fp(FILTER_FONT_SIZE),
          localizedLabelMargin: { start: LengthMetrics.vp(0), end: LengthMetrics.vp(0) }
        },
        allowClose: false
      }
    }))
  }

  @Computed
  private get filterChipWidth(): number {
    const context = this.getUIContext()
    const measure = context.getMeasureUtils()
    let width = 68
    for (const item of this.filterItems) {
      const label = measure.measureTextSize({
        textContent: item.label.text, fontSize: `${FILTER_FONT_SIZE}fp`, fontWeight: FontWeight.Medium
      })
      width = Math.max(width, Math.ceil(context.px2vp(Number(label.width))) + 44)
    }
    return width
  }

  private get showFilterEndFade(): boolean {
    const count = this.filterTypes.length
    const stripWidth = count * this.filterChipWidth +
      (count - 1) * FILE_TOOLBAR_ITEM_GAP + IMMERSIVE_MATERIAL_SHADOW_OUTSET
    return stripWidth > this.filterViewportWidth
  }

  @Computed
  private get filterStyle(): ChipGroupV2ItemStyle {
    const tint = withColorAlpha(this.themePrimary, this.isDarkMode ? '66' : '40')
    return new ChipGroupV2ItemStyle({
      size: { width: LengthMetrics.vp(this.filterChipWidth), height: LengthMetrics.vp(FILTER_CHIP_HEIGHT) },
      fontColor: ColorMetrics.resourceColor($r('sys.color.font_primary')),
      selectedFontColor: ColorMetrics.resourceColor($r('sys.color.font_primary')),
      backgroundColor: ColorMetrics.resourceColor(shouldUseWrappedMaterial() ?
        Color.Transparent : $r('sys.color.comp_background_tertiary')),
      selectedBackgroundColor: ColorMetrics.resourceColor(tint),
      backgroundSystemMaterial: createInteractiveControlMaterial(Color.Transparent, true),
      selectedBackgroundSystemMaterial: createInteractiveControlMaterial(tint, true)
    })
  }

  @Computed
  private get swipeMaterial(): WrappedMaterialModifier {
    return new WrappedMaterialModifier(createAppImmersiveMaterial({ interactive: true, lightEffect: {} }), true)
  }

  @Computed
  private get searchMaterial(): WrappedMaterialModifier {
    return new WrappedMaterialModifier(createInteractiveControlMaterial(), true)
  }

  private readonly handleOpenFile = (file: KnowledgeFileEntry): void => {
    this.openDocumentPreview(file)
  }

  private readonly handleRebuildDocument = (document: KnowledgeDocument): void => {
    this.rebuildDocument(document)
  }

  private readonly handleDeleteDocument = (document: KnowledgeDocument): void => {
    this.requestDeleteDocument(document)
  }

  aboutToAppear(): void {
    preloadKnowledgeIcons(this.getUIContext().getHostContext(), this.isDarkMode)
    bumpKnowledgeIconPlayEpoch()
    this.loadHeaderCollapsedPreference()
    this.loadKnowledgeBase()
  }

  private loadHeaderCollapsedPreference(): void {
    getPreferencesService().getKnowledgeHeaderCollapsed().then((saved: boolean): void => {
      if (!this.hasToggledHeaderCollapsed && this.headerCollapsed !== saved) {
        this.headerCollapsed = saved
      }
    }).catch((error: Object): void => {
      console.warn('KnowledgeBasePanel', `Failed to load header collapsed state: ${JSON.stringify(error)}`)
    })
  }

  aboutToDisappear(): void {
    if (this.swipeAnimTimerId !== -1) {
      clearTimeout(this.swipeAnimTimerId)
      this.swipeAnimTimerId = -1
    }
    this.readyBadgeTimers.forEach((timerId: number): void => {
      clearTimeout(timerId)
    })
    this.readyBadgeTimers.clear()
    this.closePreviewResources()
  }

  private markDocumentRecentlyReady(documentId: string): void {
    if (documentId === '') {
      return
    }
    const existingTimer = this.readyBadgeTimers.get(documentId)
    if (existingTimer !== undefined) {
      clearTimeout(existingTimer)
    }
    if (!this.recentlyReadyDocIds.includes(documentId)) {
      this.recentlyReadyDocIds = [...this.recentlyReadyDocIds, documentId]
    }
    const timerId = setTimeout((): void => {
      this.readyBadgeTimers.delete(documentId)
      this.recentlyReadyDocIds = this.recentlyReadyDocIds.filter((id: string): boolean => id !== documentId)
    }, 3000)
    this.readyBadgeTimers.set(documentId, timerId)
  }

  @Monitor('uploadRequestTick')
  onUploadRequestTickMonitor(): void {
    if (this.uploadRequestTick <= 0 || this.uploadRequestTick === this.handledUploadRequestTick) {
      return
    }
    this.handledUploadRequestTick = this.uploadRequestTick
    this.chooseDocuments()
  }

  @Monitor('refreshRequestTick')
  onRefreshRequestTickMonitor(): void {
    if (this.refreshRequestTick <= 0 || this.refreshRequestTick === this.handledRefreshRequestTick) {
      return
    }
    this.handledRefreshRequestTick = this.refreshRequestTick
    this.refreshAllDocuments()
  }

  private loadKnowledgeBase(): void {
    this.performLoadKnowledgeBase().catch((error: Object): void => {
      console.error('KnowledgeBasePanel', `Failed to load knowledge base: ${JSON.stringify(error)}`)
      this.showKnowledgeSnack(
        pickLocalizedText('加载知识库失败', 'Failed to load knowledge base'),
        SnackBarTone.ERROR
      )
      this.isLoading = false
    })
  }

  private async performLoadKnowledgeBase(): Promise<void> {
    if (!this.service.isReady()) {
      const context = this.getUIContext().getHostContext()
      if (context !== undefined) {
        await this.service.initialize(context)
      }
    }
    await this.reloadDocuments()
    this.isLoading = false
    if (this.files.length > 0) {
      bumpKnowledgeIconPlayEpoch(true)
    }
  }

  private async reloadDocuments(): Promise<void> {
    const revision = ++this.listRevision
    const documents = await this.service.listDocuments()
    if (revision === this.listRevision) {
      this.files = documents.map((document: KnowledgeDocument): KnowledgeFileEntry => new KnowledgeFileEntry(document))
    }
  }

  private chooseDocuments(): void {
    if (this.isWorking) {
      return
    }
    this.performChooseDocuments().catch((error: Object): void => {
      console.error('KnowledgeBasePanel', `Document picker failed: ${JSON.stringify(error)}`)
      this.showKnowledgeSnack(
        pickLocalizedText('无法打开文件选择器', 'Could not open the file picker'),
        SnackBarTone.ERROR
      )
      this.isWorking = false
    })
  }

  private async performChooseDocuments(): Promise<void> {
    const context = this.getUIContext().getHostContext()
    if (context === undefined) {
      this.showKnowledgeSnack(
        pickLocalizedText('当前页面上下文不可用', 'The current page context is unavailable'),
        SnackBarTone.ERROR
      )
      return
    }

    const options = new picker.DocumentSelectOptions()
    options.maxSelectNumber = 10
    options.fileSuffixFilters = [
      '.docx',
      '.xlsx',
      '.pptx',
      '.pdf',
      '.txt',
      '.md',
      '.markdown',
      '.jpg',
      '.jpeg',
      '.png',
      '.webp',
      '.bmp'
    ]
    const documentPicker = new picker.DocumentViewPicker(context)
    const uris = await documentPicker.select(options)
    if (uris.length === 0) {
      return
    }

    this.isWorking = true
    let succeeded = 0
    let failed = 0
    let vectorReady = 0
    let lastMessage = ''
    let lastVectorMessage = ''
    const baseTimestamp = Date.now()
    const pendingEntries: KnowledgeFileEntry[] = []
    for (let i = 0; i < uris.length; i++) {
      const name = this.getFileNameFromUri(uris[i])
      const pendingDoc = new KnowledgeDocument(
        `__pending_import_${baseTimestamp}_${i}`,
        name,
        name,
        '',
        '',
        0
      )
      pendingDoc.status = KnowledgeDocumentStatus.INDEXING
      pendingDoc.createdAt = baseTimestamp + (uris.length - i)
      pendingDoc.updatedAt = pendingDoc.createdAt
      pendingEntries.push(new KnowledgeFileEntry(pendingDoc, true))
    }
    if (this.selectedType !== KnowledgeFileType.All || this.fileQuery.trim() !== '') {
      this.selectedType = KnowledgeFileType.All
      this.fileQuery = ''
    }
    this.files = [...pendingEntries, ...this.files]
    try {
      for (let i = 0; i < uris.length; i++) {
        const uri = uris[i]
        const name = this.getFileNameFromUri(uri)
        const pendingId = pendingEntries[i].document.id
        const result = await this.service.importDocument(uri, name)
        const imported = result.document
        const remaining = this.files.filter((file: KnowledgeFileEntry): boolean => file.document.id !== pendingId)
        if (imported !== null) {
          const existing = remaining.find((file: KnowledgeFileEntry): boolean => file.document.id === imported.id)
          if (existing) {
            existing.updateIndex(imported)
            this.files = remaining
          } else {
            this.files = [new KnowledgeFileEntry(imported), ...remaining]
          }
          if (result.ok && imported.status === KnowledgeDocumentStatus.READY) {
            this.markDocumentRecentlyReady(imported.id)
          }
        } else {
          this.files = remaining
        }
        lastMessage = result.message
        if (result.ok) {
          succeeded += 1
          if (result.vectorReady) {
            vectorReady += 1
          } else if (result.vectorMessage.trim() !== '') {
            lastVectorMessage = result.vectorMessage
          }
        } else {
          failed += 1
        }
      }
    } finally {
      await this.reloadDocuments()
      this.isWorking = false
    }

    if (failed === 0 && vectorReady === succeeded) {
      this.showKnowledgeSnack(
        pickLocalizedText(
          `已处理 ${succeeded} 个知识文件，关键词索引与语义向量均已就绪`,
          `Processed ${succeeded} knowledge file(s); keyword indexes and semantic vectors are ready`
        ),
        SnackBarTone.SUCCESS
      )
      return
    }
    if (failed === 0) {
      const vectorDetail = lastVectorMessage.trim() === ''
        ? pickLocalizedText('未完成的文件继续使用关键词检索',
          'Files without vectors continue to use keyword retrieval')
        : lastVectorMessage
      this.showKnowledgeSnack(
        pickLocalizedText(
          `已处理 ${succeeded} 个知识文件；语义向量 ${vectorReady}/${succeeded}，${vectorDetail}`,
          `Processed ${succeeded} knowledge file(s); semantic vectors ${vectorReady}/${succeeded}, ` +
            `${vectorDetail}`
        ),
        SnackBarTone.DEFAULT
      )
      return
    }
    this.showKnowledgeSnack(
      pickLocalizedText(
        `成功 ${succeeded} 个，失败 ${failed} 个，语义向量 ${vectorReady}/${succeeded}：${lastMessage}`,
        `${succeeded} succeeded, ${failed} failed; semantic vectors ` +
          `${vectorReady}/${succeeded}: ${lastMessage}`
      ),
      SnackBarTone.ERROR
    )
  }

  private rebuildDocument(document: KnowledgeDocument): void {
    if (this.isWorking) {
      return
    }
    this.closeAllSwipeActions()
    this.performRebuildDocument(document).catch((error: Object): void => {
      console.error('KnowledgeBasePanel', `Rebuild failed: ${JSON.stringify(error)}`)
      this.showKnowledgeSnack(
        pickLocalizedText('重建知识索引失败', 'Failed to rebuild the knowledge index'),
        SnackBarTone.ERROR
      )
      this.processingDocumentId = ''
      this.isWorking = false
    })
  }

  private async performRebuildDocument(document: KnowledgeDocument): Promise<void> {
    this.isWorking = true
    this.processingDocumentId = document.id
    const result: KnowledgeImportResult = await this.service.rebuildDocument(document.id)
    await this.reloadDocuments()
    this.processingDocumentId = ''
    this.isWorking = false
    if (result.ok) {
      this.markDocumentRecentlyReady(document.id)
    }
    this.showKnowledgeSnack(
      result.message,
      result.ok ? SnackBarTone.SUCCESS : SnackBarTone.ERROR
    )
  }

  private refreshAllDocuments(): void {
    if (this.isWorking) {
      this.showKnowledgeSnack(
        pickLocalizedText('知识库正在处理，请稍后再试', 'The knowledge base is busy. Try again shortly.')
      )
      return
    }
    if (this.files.length === 0) {
      this.showKnowledgeSnack(
        pickLocalizedText('暂无知识文件可更新', 'There are no knowledge files to update.')
      )
      return
    }
    this.getUIContext().showAlertDialog({
      title: pickLocalizedText('确认更新知识库', 'Update knowledge base?'),
      backgroundColor: Color.Transparent,
      backgroundBlurStyle: BlurStyle.NONE,
      systemMaterial: createAppImmersiveMaterial(),
      message: pickLocalizedText(
        `将重新处理全部 ${this.files.length} 个知识文件，并重建关键词索引与语义向量。是否继续？`,
        `This will process all ${this.files.length} knowledge file(s) again and rebuild their ` +
          'keyword indexes and semantic vectors. Continue?'
      ),
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: pickLocalizedText('确认更新', 'Update'),
        action: () => {
          this.startRefreshAllDocuments()
        }
      }
    })
  }

  private startRefreshAllDocuments(): void {
    if (this.isWorking) {
      this.showKnowledgeSnack(
        pickLocalizedText('知识库正在处理，请稍后再试', 'The knowledge base is busy. Try again shortly.')
      )
      return
    }
    this.performRefreshAllDocuments().catch((error: Object): void => {
      console.error('KnowledgeBasePanel', `Refresh all documents failed: ${JSON.stringify(error)}`)
      this.processingDocumentId = ''
      this.isWorking = false
      this.showKnowledgeSnack(
        pickLocalizedText('更新知识库失败', 'Failed to update the knowledge base'),
        SnackBarTone.ERROR
      )
    })
  }

  private async performRefreshAllDocuments(): Promise<void> {
    this.closeAllSwipeActions()
    this.isWorking = true
    const pendingFiles = this.files.slice()
    let succeeded = 0
    let failed = 0
    let vectorReady = 0
    let lastMessage = ''
    let lastVectorMessage = ''
    try {
      for (let index = 0; index < pendingFiles.length; index++) {
        const file = pendingFiles[index]
        const document = file.document
        this.processingDocumentId = document.id
        try {
          const result = await this.service.rebuildDocument(document.id)
          if (result.document !== null) file.updateIndex(result.document)
          lastMessage = result.message
          if (result.ok) {
            succeeded += 1
            this.markDocumentRecentlyReady(document.id)
            if (result.vectorReady) {
              vectorReady += 1
            } else if (result.vectorMessage.trim() !== '') {
              lastVectorMessage = result.vectorMessage
            }
          } else {
            failed += 1
          }
        } catch (error) {
          failed += 1
          lastMessage = error instanceof Error && error.message.trim() !== ''
            ? error.message
            : pickLocalizedText('更新知识文件失败', 'Failed to update a knowledge file')
          console.error(
            'KnowledgeBasePanel',
            `Failed to refresh document ${document.id}: ${JSON.stringify(error)}`
          )
        }
      }
    } finally {
      await this.reloadDocuments()
      this.processingDocumentId = ''
      this.isWorking = false
    }

    if (failed === 0 && vectorReady === succeeded) {
      this.showKnowledgeSnack(
        pickLocalizedText(
          `已更新 ${succeeded} 个知识文件，关键词索引与语义向量均已就绪`,
          `Updated ${succeeded} knowledge file(s); keyword indexes and semantic vectors are ready`
        ),
        SnackBarTone.SUCCESS
      )
      return
    }
    if (failed === 0) {
      const vectorDetail = lastVectorMessage.trim() === ''
        ? pickLocalizedText('未完成的文件继续使用关键词检索',
          'Files without vectors continue to use keyword retrieval')
        : lastVectorMessage
      this.showKnowledgeSnack(
        pickLocalizedText(
          `已更新 ${succeeded} 个知识文件；语义向量 ${vectorReady}/${succeeded}，${vectorDetail}`,
          `Updated ${succeeded} knowledge file(s); semantic vectors ${vectorReady}/${succeeded}, ` +
            `${vectorDetail}`
        ),
        SnackBarTone.DEFAULT
      )
      return
    }
    this.showKnowledgeSnack(
      pickLocalizedText(
        `知识索引成功 ${succeeded} 个、失败 ${failed} 个，语义向量 ${vectorReady}/${succeeded}：${lastMessage}`,
        `Knowledge indexes: ${succeeded} succeeded, ${failed} failed; semantic vectors ` +
          `${vectorReady}/${succeeded}: ${lastMessage}`
      ),
      succeeded > 0 ? SnackBarTone.DEFAULT : SnackBarTone.ERROR
    )
  }

  private requestDeleteDocument(document: KnowledgeDocument): void {
    if (this.isWorking) {
      return
    }
    this.closeAllSwipeActions()
    this.getUIContext().showAlertDialog({
      systemMaterial: createAppImmersiveMaterial(),
      title: pickLocalizedText('删除知识文件', 'Delete knowledge file'),
      message: pickLocalizedText(
        `将删除“${document.originalName}”及其本地索引。`,
        `This removes “${document.originalName}” and its local index.`
      ),
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: Color.Red,
        action: () => {
          this.deleteDocument(document)
        }
      }
    })
  }

  private deleteDocument(document: KnowledgeDocument): void {
    this.performDeleteDocument(document).catch((error: Object): void => {
      console.error('KnowledgeBasePanel', `Delete failed: ${JSON.stringify(error)}`)
      this.showKnowledgeSnack(
        pickLocalizedText('删除知识文件失败', 'Failed to delete the knowledge file'),
        SnackBarTone.ERROR
      )
      this.processingDocumentId = ''
      this.isWorking = false
    })
  }

  private async performDeleteDocument(document: KnowledgeDocument): Promise<void> {
    this.isWorking = true
    this.processingDocumentId = document.id
    if (this.previewDocumentId === document.id) {
      this.closeDocumentPreview()
    }
    const deleted = await this.service.deleteDocument(document.id)
    await this.reloadDocuments()
    this.processingDocumentId = ''
    this.isWorking = false
    this.showKnowledgeSnack(
      deleted
        ? pickLocalizedText('知识文件已删除', 'Knowledge file deleted')
        : pickLocalizedText('删除知识文件失败', 'Failed to delete the knowledge file'),
      deleted ? SnackBarTone.SUCCESS : SnackBarTone.ERROR
    )
  }

  private openDocumentPreview(file: KnowledgeFileEntry): void {
    this.closeAllSwipeActions()
    const document = file.document
    this.closePreviewResources()
    this.previewDocumentId = document.id
    this.previewTitle = document.originalName
    this.previewPath = document.filePath
    this.previewText = ''
    this.previewTextTruncated = false
    this.previewError = ''
    this.previewLoading = false

    if (file.fileType === KnowledgeFileType.Image) {
      this.previewKind = 'image'
      this.showPreviewSheet = true
      return
    }
    if (file.fileType === KnowledgeFileType.PDF) {
      this.previewKind = 'pdf'
      this.previewLoading = true
      this.showPreviewSheet = true
      this.loadPdfPreview(document).catch((error: Object): void => {
        console.error('KnowledgeBasePanel', `PDF preview failed: ${JSON.stringify(error)}`)
        if (this.previewDocumentId === document.id) {
          this.previewError = pickLocalizedText('PDF 预览失败', 'Failed to preview PDF')
          this.previewLoading = false
        }
      })
      return
    }

    this.previewKind = 'text'
    this.previewLoading = true
    this.showPreviewSheet = true
    this.loadTextPreview(document).catch((error: Object): void => {
      console.error('KnowledgeBasePanel', `Text preview failed: ${JSON.stringify(error)}`)
      if (this.previewDocumentId === document.id) {
        this.previewError = pickLocalizedText('文本预览失败', 'Failed to preview text')
        this.previewLoading = false
      }
    })
  }

  private async loadPdfPreview(document: KnowledgeDocument): Promise<void> {
    const result = await this.pdfPreviewController.loadDocument(document.filePath)
    if (this.previewDocumentId !== document.id) {
      return
    }
    if (result !== pdfService.ParseResult.PARSE_SUCCESS) {
      this.previewError = pickLocalizedText(`PDF 加载失败 (${result})`, `Failed to load PDF (${result})`)
    }
    this.previewLoading = false
  }

  private async loadTextPreview(document: KnowledgeDocument): Promise<void> {
    const result: KnowledgeTextPreview = await this.service.loadTextPreview(document.id)
    if (this.previewDocumentId !== document.id) {
      return
    }
    this.previewText = result.text
    this.previewTextTruncated = result.truncated
    this.previewLoading = false
  }

  private closeDocumentPreview(): void {
    this.closePreviewResources()
    this.showPreviewSheet = false
    this.previewDocumentId = ''
    this.previewTitle = ''
    this.previewKind = ''
    this.previewPath = ''
    this.previewText = ''
    this.previewTextTruncated = false
    this.previewLoading = false
    this.previewError = ''
  }

  private closePreviewResources(): void {
    try {
      this.pdfPreviewController.releaseDocument()
    } catch (_error) {
    }
  }

  private getImagePreviewSource(): string {
    if (this.previewPath.startsWith('file://')) {
      return this.previewPath
    }
    return `file://${this.previewPath}`
  }

  private getFileNameFromUri(uri: string): string {
    const parts = uri.split('/')
    const encodedName = parts[parts.length - 1] || 'knowledge-file'
    try {
      return decodeURIComponent(encodedName)
    } catch (_error) {
      return encodedName
    }
  }

  private showKnowledgeSnack(
    message: string | Resource,
    tone: SnackBarTone = SnackBarTone.DEFAULT
  ): void {
    const options = new SnackBarDisplayOptions()
    options.message = message
    options.duration = tone === SnackBarTone.ERROR ? 3000 : 2200
    options.tone = tone
    showSnackBar(this.getUIContext(), options)
  }

  private closeAllSwipeActions(): void {
    this.clearSwipeUpdateOverlay()
    try {
      this.listScroller.closeAllSwipeActions()
    } catch (_error) {
      // The scroller can be detached while changing the split layout.
    }
  }

  private getTypeLabel(type: KnowledgeFileType): ResourceStr {
    switch (type) {
      case KnowledgeFileType.All: return $r('app.string.filter_all')
      case KnowledgeFileType.PDF: return 'PDF'
      case KnowledgeFileType.Word: return 'Word'
      case KnowledgeFileType.Spreadsheet: return $r('app.string.knowledge_spreadsheets')
      case KnowledgeFileType.Presentation: return $r('app.string.knowledge_presentations')
      case KnowledgeFileType.Text: return $r('app.string.knowledge_text_files')
      case KnowledgeFileType.Image: return $r('app.string.knowledge_images')
      case KnowledgeFileType.Email: return $r('app.string.knowledge_email_files')
      default: return $r('app.string.knowledge_other_files')
    }
  }

  private setFileType(type: KnowledgeFileType): void {
    if (this.selectedType === type) return
    this.resetListPosition()
    this.selectedType = type
  }

  private resetListPosition(): void {
    this.closeAllSwipeActions()
    this.listScroller.scrollTo({ xOffset: 0, yOffset: 0 })
  }

  private get hasActiveHeaderFilter(): boolean {
    return this.fileQuery.trim() !== '' || this.selectedType !== KnowledgeFileType.All
  }

  private toggleHeaderCollapsed(): void {
    const nextCollapsed = !this.headerCollapsed
    this.hasToggledHeaderCollapsed = true
    vibrator.startVibration({ type: 'preset', effectId: 'haptic.slide' }, { usage: 'touch' }).catch(() => {})
    if (nextCollapsed) {
      try {
        this.getUIContext().getFocusController().clearFocus()
      } catch (_error) {
      }
    }
    this.getUIContext().animateTo({ curve: curves.springMotion(0.32, 0.88) }, (): void => {
      this.headerCollapsed = nextCollapsed
    })
    getPreferencesService().setKnowledgeHeaderCollapsed(nextCollapsed).catch((error: Object): void => {
      console.warn('KnowledgeBasePanel', `Failed to persist header collapsed state: ${JSON.stringify(error)}`)
    })
  }

  @Builder
  private HeaderToggleButton() {
    Button({ type: ButtonType.Circle }) {
      if (this.headerCollapsed) {
        NavIcon({
          iconKey: NavIconKey.SEARCH,
          iconSize: 18,
          active: this.hasActiveHeaderFilter,
          syncWithEntryPlayEpoch: !this.hasToggledHeaderCollapsed
        })
      } else {
        SymbolGlyph($r('sys.symbol.chevron_up'))
          .fontSize(15)
          .fontColor([$r('sys.color.icon_secondary')])
      }
    }
    .width(this.toolbarHeight)
    .height(this.toolbarHeight)
    .padding(0)
    .backgroundColor(Color.Transparent)
    .borderRadius(this.toolbarHeight / 2)
    .attributeModifier(this.searchMaterial)
    .hitTestBehavior(HitTestMode.Default)
    .accessibilityText(this.headerCollapsed
      ? pickLocalizedText('展开搜索与分类', 'Expand search and filters')
      : pickLocalizedText('收起搜索与分类', 'Collapse search and filters'))
    .onClick((): void => {
      this.toggleHeaderCollapsed()
    })
  }

  @Builder
  private FileBrowserHeader() {
    Column({ space: FILE_TOOLBAR_ROW_GAP }) {
      Column({ space: FILE_TOOLBAR_ROW_GAP }) {
        Row({ space: FILE_TOOLBAR_ROW_GAP }) {
          if (!this.headerCollapsed) {
            Search({ value: this.fileQuery, placeholder: $r('app.string.knowledge_search_files') })
              .layoutWeight(1)
              .height('100%')
              .textFont({ size: 14 })
              .placeholderFont({ size: 14 })
              .fontColor(getAppUiState().themeTextPrimary)
              .backgroundColor(Color.Transparent)
              .borderRadius(this.toolbarHeight / 2)
              .attributeModifier(this.searchMaterial)
              .onChange((value: string): void => {
                if (this.fileQuery === value) return
                this.resetListPosition()
                this.fileQuery = value
              })
              .transition(
                TransitionEffect.OPACITY.combine(
                  TransitionEffect.scale({ x: 0.85, y: 0.92, centerX: '100%', centerY: '50%' })
                ).animation({ curve: curves.springMotion(0.32, 0.88) })
              )
          }

          this.HeaderToggleButton()
        }
        .width('100%')
        .height(this.toolbarHeight)
        .justifyContent(FlexAlign.End)
        .alignItems(VerticalAlign.Center)
        .clip(false)
        .hitTestBehavior(this.headerCollapsed ? HitTestMode.None : HitTestMode.Default)

        if (!this.headerCollapsed) {
          Row({ space: FILE_TOOLBAR_ITEM_GAP }) {
            this.CategoryFilters()
            this.SortSelect()
          }
          .width('100%')
          .height(FILTER_CHIP_HEIGHT)
          .alignItems(VerticalAlign.Center)
          .clip(false)
          .transition(
            TransitionEffect.OPACITY.combine(
              TransitionEffect.translate({ y: -12 })
            ).animation({ curve: curves.springMotion(0.32, 0.88) })
          )
        }
      }
      .width('100%')
      .height(this.baseHeaderHeight)
      .clip(false)
      .hitTestBehavior(this.headerCollapsed ? HitTestMode.None : HitTestMode.Default)
    }
    .width('100%')
    .padding({ left: this.listLeadingPadding, right: this.listHorizontalPadding })
    .clip(false)
    .hitTestBehavior(this.headerCollapsed ? HitTestMode.None : HitTestMode.Default)
  }

  @Builder
  private CategoryFilters() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.End }) {
        ChipGroupV2({
          items: this.filterItems,
          itemStyle: this.filterStyle,
          multiple: false,
          selectedIndexes: [this.filterTypes.indexOf(this.selectedType)],
          onChange: (indexes: number[]): void => {
            const type = this.filterTypes[indexes[0]]
            if (type !== undefined) this.setFileType(type)
          },
          chipGroupSpace: new ChipGroupV2Space({
            itemSpace: FILE_TOOLBAR_ITEM_GAP, startSpace: this.listHorizontalPadding,
            endSpace: IMMERSIVE_MATERIAL_SHADOW_OUTSET
          }),
          chipGroupPadding: new ChipGroupV2Padding({
            top: IMMERSIVE_MATERIAL_SHADOW_OUTSET, bottom: IMMERSIVE_MATERIAL_SHADOW_OUTSET
          })
        })
        .width('100%')
        .clip(false)

        if (this.showFilterEndFade) {
          Column()
            .position({ x: 0, y: 0 })
            .width(this.listHorizontalPadding)
            .height('100%')
            .linearGradient({ angle: 90, colors: [[Color.Transparent, 0], [Color.White, 1]] })
            .blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
          Column()
            .width(FILTER_END_FADE)
            .height('100%')
            .linearGradient({ angle: 90, colors: [[Color.White, 0], [Color.Transparent, 1]] })
            .blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
        }
      }
      // 首个 Chip 与卡片共用左边线，向外扩出的空间只用于边缘渐隐和阴影。
      .width(`calc(100% + ${this.listHorizontalPadding}vp)`)
      .height(FILTER_CHIP_HEIGHT + 2 * IMMERSIVE_MATERIAL_SHADOW_OUTSET)
      .position({ x: -this.listHorizontalPadding, y: -IMMERSIVE_MATERIAL_SHADOW_OUTSET })
      .responseRegion({ x: this.listHorizontalPadding, y: IMMERSIVE_MATERIAL_SHADOW_OUTSET,
        width: `calc(100% - ${this.listHorizontalPadding}vp)`, height: FILTER_CHIP_HEIGHT })
      .blendMode(this.showFilterEndFade ? BlendMode.SRC_OVER : undefined,
        this.showFilterEndFade ? BlendApplyType.OFFSCREEN : undefined)
      .clip(this.showFilterEndFade)
    }
    .layoutWeight(1)
    .height(FILTER_CHIP_HEIGHT)
    .clip(false)
    .onSizeChange((_previous: SizeOptions, current: SizeOptions): void => {
      this.filterViewportWidth = Number(current.width)
    })
  }

  private getSortOptionSymbol(index: number): Resource {
    if (index === KnowledgeFileSort.Name) return $r('sys.symbol.textformat')
    if (index === KnowledgeFileSort.Size) return $r('sys.symbol.externaldrive')
    if (index === KnowledgeFileSort.Type) return $r('sys.symbol.square_grid_2x2')
    return $r('sys.symbol.clock')
  }

  @Builder
  private SortMenu() {
    Menu() {
      ForEach(this.sortOptions, (option: SelectOption, index: number) => {
        MenuItem({
          symbolStartIcon: createMenuSymbolIcon(
            this.getSortOptionSymbol(index),
            this.sortOrder === index ? this.themePrimary : undefined
          ),
          content: option.value,
          symbolEndIcon: this.sortOrder === index
            ? createMenuSymbolIcon($r('sys.symbol.checkmark'), this.themePrimary)
            : undefined
        })
          .contentFont(APP_MENU_ITEM_FONT)
          .contentFontColor(this.sortOrder === index ? this.themePrimary : $r('sys.color.font_primary'))
          .onClick((): void => {
            if (this.sortOrder === index) return
            this.resetListPosition()
            this.sortOrder = index
          })
      }, (_option: SelectOption, index: number): string => `${index}`)
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  @Builder
  private SortSelect() {
    Button({ type: ButtonType.Capsule }) {
      Row({ space: 4 }) {
        Text(this.sortButtonLabel)
          .fontSize(13)
          .fontColor($r('sys.color.font_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
        SymbolGlyph($r('sys.symbol.arrowtriangle_down_fill'))
          .fontSize(10)
          .fontColor([$r('sys.color.icon_secondary')])
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
    }
    .width(this.trailingControlWidth)
    .height(FILTER_CHIP_HEIGHT)
    .padding({ left: 10, right: 10 })
    .backgroundColor(Color.Transparent)
    .borderRadius(FILTER_CHIP_HEIGHT / 2)
    .attributeModifier(this.searchMaterial)
    .bindMenu(this.SortMenu(), getAppMenuOptions({
      placement: Placement.BottomRight,
      offset: { x: 0, y: 4 }
    }))
  }

  private clearSwipeUpdateOverlay(): void {
    if (this.swipeAnimTimerId !== -1) {
      clearTimeout(this.swipeAnimTimerId)
      this.swipeAnimTimerId = -1
    }
    this.swipeOverlayDoc = null
    this.swipeOverlayTranslateX = -SWIPE_ACTION_BUTTON_SIZE - 8
    this.swipeOverlayOpacity = 0
  }

  private shouldUseCrossLayerSwipeUpdate(): boolean {
    return this.splitPreviewMode || this.useCrossLayerSwipeUpdate
  }

  private getSwipeUpdateTargetX(): number {
    return this.leadingInsetVp + this.listHorizontalPadding
  }

  private recordRowVerticalBounds(docId: string, area: Area): void {
    if (!this.shouldUseCrossLayerSwipeUpdate()) {
      return
    }
    const y = Number(area.globalPosition.y)
    const height = Number(area.height)
    if (!Number.isFinite(y) || !Number.isFinite(height) || height <= 0) {
      return
    }
    this.rowVerticalBoundsByDocId.set(docId, { windowY: y, height: height })
    if (this.swipeOverlayDoc !== null && this.swipeOverlayDoc.id === docId) {
      this.syncSwipeOverlayTopY(docId)
    }
  }

  private syncSwipeOverlayTopY(docId: string): boolean {
    const bounds = this.rowVerticalBoundsByDocId.get(docId)
    const baseWindowY = this.rootWindowY >= 0 ? this.rootWindowY : this.paneWindowY
    if (bounds === undefined || baseWindowY < 0) {
      return false
    }
    this.swipeOverlayTopY = Math.max(0, bounds.windowY - baseWindowY + (bounds.height - SWIPE_ACTION_BUTTON_SIZE) / 2)
    return true
  }

  private handleFileSwipeOffsetChange(document: KnowledgeDocument, offset: number): void {
    const docId = document.id
    if (offset > 12) {
      if (!this.swipeStartOpenIds.has(docId)) {
        this.swipeStartOpenIds.add(docId)
        this.swipeStartActiveId = docId
        this.swipeStartPlayTick += 1
      }
    } else if (offset <= 4) {
      this.swipeStartOpenIds.delete(docId)
      if (this.swipeStartActiveId === docId) {
        this.swipeStartActiveId = ''
      }
    }
    if (offset < -12) {
      if (!this.swipeEndOpenIds.has(docId)) {
        this.swipeEndOpenIds.add(docId)
        this.swipeEndActiveId = docId
        this.swipeEndPlayTick += 1
      }
    } else if (offset >= -4) {
      this.swipeEndOpenIds.delete(docId)
      if (this.swipeEndActiveId === docId) {
        this.swipeEndActiveId = ''
      }
    }

    // 在宽屏扩展布局（双折叠/三折叠/平板）下使用跨层滑入动画，竖屏保持原生 swipeAction 动画不变。
    if (!this.shouldUseCrossLayerSwipeUpdate()) {
      return
    }
    const previousOffset = this.swipeLastOffsetByDocId.get(docId) ?? 0
    this.swipeLastOffsetByDocId.set(docId, offset)
    if (offset > 6) {
      const isSameDoc = this.swipeOverlayDoc !== null && this.swipeOverlayDoc.id === docId
      if (!isSameDoc) {
        if (!this.syncSwipeOverlayTopY(docId)) {
          return
        }
        if (this.swipeAnimTimerId !== -1) {
          clearTimeout(this.swipeAnimTimerId)
          this.swipeAnimTimerId = -1
        }
        this.swipeOverlayDoc = document
        this.swipeOverlayTranslateX = -SWIPE_ACTION_BUTTON_SIZE - 8
        this.swipeOverlayOpacity = 1
        this.swipeAnimTimerId = setTimeout((): void => {
          this.swipeAnimTimerId = -1
          if (this.swipeOverlayDoc === null || this.swipeOverlayDoc.id !== docId) {
            return
          }
          const targetX = this.getSwipeUpdateTargetX()
          try {
            this.getUIContext().animateTo({ duration: 280, curve: Curve.EaseOut }, (): void => {
              this.swipeOverlayTranslateX = targetX
            })
          } catch (_error) {
            this.swipeOverlayTranslateX = targetX
          }
        }, 16)
        return
      }
      this.syncSwipeOverlayTopY(docId)
      if (offset < previousOffset && offset < 42) {
        this.swipeOverlayOpacity = Math.max(0, Math.min(1, (offset - 6) / 36))
      } else if (offset >= 42 && this.swipeOverlayOpacity < 1) {
        this.swipeOverlayOpacity = 1
      }
      return
    }
    if (offset <= 6 && this.swipeOverlayDoc !== null && this.swipeOverlayDoc.id === docId) {
      this.clearSwipeUpdateOverlay()
    }
  }

  @Builder
  private FileSwipeStartPlaceholder() {
    Row()
      .width(SWIPE_ACTION_BUTTON_SIZE + this.listHorizontalPadding)
      .height('100%')
      .backgroundColor(Color.Transparent)
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  private FileSwipeStartAction(row: RepeatItem<KnowledgeFileEntry>) {
    if (this.shouldUseCrossLayerSwipeUpdate()) {
      this.FileSwipeStartPlaceholder()
    } else {
      this.FileSwipeAction(row, false)
    }
  }

  @Builder
  private SwipeUpdateOverlayButton() {
    if (this.shouldUseCrossLayerSwipeUpdate() && this.swipeOverlayDoc !== null) {
      Column() {
        InteractiveMaterialButton({
          surfaceWidth: SWIPE_ACTION_BUTTON_SIZE,
          surfaceHeight: SWIPE_ACTION_BUTTON_SIZE,
          buttonType: ButtonType.Circle,
          applyShadow: true,
          isEnabled: !this.isWorking,
          accessibilityLabel: pickLocalizedText('更新', 'Update'),
          onActivate: (): void => {
            const target = this.swipeOverlayDoc
            this.closeAllSwipeActions()
            if (target !== null) {
              this.rebuildDocument(target)
            }
          }
        }) {
          Column({ space: 2 }) {
            OperationIcon({
              kind: OperationIconKind.REFRESH,
              iconSize: 20,
              busy: this.isWorking,
              playOnAppear: true,
              playTick: this.swipeOverlayDoc !== null && this.swipeStartActiveId === this.swipeOverlayDoc.id
                ? this.swipeStartPlayTick : 0
            })
            Text(pickLocalizedText('更新', 'Update'))
              .fontSize(11)
              .fontColor(resolveOperationAccentColor(OperationIconKind.REFRESH, this.isDarkMode))
              .maxLines(1)
          }
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }
      }
      .width(SWIPE_ACTION_BUTTON_SIZE)
      .height(SWIPE_ACTION_BUTTON_SIZE)
      .clip(false)
      .opacity(this.swipeOverlayOpacity)
      .position({ x: 0, y: this.swipeOverlayTopY })
      .translate({ x: this.swipeOverlayTranslateX })
      .zIndex(8)
    }
  }

  private findPreviewEntry(): KnowledgeFileEntry | undefined {
    if (this.previewDocumentId === '') {
      return undefined
    }
    for (let i = 0; i < this.files.length; i++) {
      if (this.files[i].document.id === this.previewDocumentId) {
        return this.files[i]
      }
    }
    return undefined
  }

  private getPreviewSubtitleText(): string {
    const entry = this.findPreviewEntry()
    if (entry === undefined) {
      return ''
    }
    const parts: string[] = []
    if (entry.document.size > 0) {
      parts.push(formatWorkspaceFileSize(entry.document.size))
    }
    if (entry.document.createdAt > 0) {
      const date = new Date(entry.document.createdAt)
      parts.push(`${date.getFullYear()}/${date.getMonth() + 1}/${date.getDate()}`)
    }
    if (entry.chunkCount > 0) {
      parts.push(pickLocalizedText(`${entry.chunkCount} 个切片`, `${entry.chunkCount} chunks`))
    }
    return parts.join(' · ')
  }

  @Builder
  private FileSwipeAction(row: RepeatItem<KnowledgeFileEntry>, remove: boolean) {
    Row() {
      Button({ type: ButtonType.Circle }) {
        Column({ space: 2 }) {
          if (remove
            ? (this.swipeEndActiveId === row.item.document.id)
            : (this.swipeStartActiveId === row.item.document.id || this.processingDocumentId === row.item.document.id)) {
            OperationIcon({
              kind: remove ? OperationIconKind.DELETE : OperationIconKind.REFRESH,
              iconSize: 20,
              busy: !remove && this.processingDocumentId === row.item.document.id,
              playOnAppear: true,
              playTick: remove ? this.swipeEndPlayTick : this.swipeStartPlayTick
            })
          } else {
            Image(resolveOperationIconResource(remove ? OperationIconKind.DELETE : OperationIconKind.REFRESH, false))
              .width(20)
              .height(20)
              .objectFit(ImageFit.Contain)
              .syncLoad(true)
              .draggable(false)
              .hitTestBehavior(HitTestMode.None)
              .accessibilityLevel('no')
          }
          Text(remove ? $r('app.string.delete') : pickLocalizedText('更新', 'Update'))
            .fontSize(11)
            .fontColor(resolveOperationAccentColor(
              remove ? OperationIconKind.DELETE : OperationIconKind.REFRESH,
              this.isDarkMode
            ))
            .maxLines(1)
        }
      }
      .width(SWIPE_ACTION_BUTTON_SIZE)
      .height(SWIPE_ACTION_BUTTON_SIZE)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .attributeModifier(this.swipeMaterial)
      .enabled(!this.isWorking)
      .onClick((): void => {
        if (remove) this.requestDeleteDocument(row.item.document)
        else this.rebuildDocument(row.item.document)
      })
    }
    .height('100%')
    .padding({ left: remove ? 0 : this.listHorizontalPadding, right: remove ? this.listHorizontalPadding : 0 })
  }

  @Builder
  private PreviewBodyContent() {
    Column() {
      if (this.previewError !== '') {
        Column({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
            .fontSize(28)
            .fontColor([$r('app.color.status_error')])

          Text(this.previewError)
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .padding(24)
      } else if (this.previewLoading) {
        Column({ space: 10 }) {
          LoadingProgress()
            .width(28)
            .height(28)
            .color(this.themePrimary)

          Text(pickLocalizedText('正在加载预览...', 'Loading preview...'))
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else if (this.previewKind === 'image' && this.previewPath !== '') {
        Stack() {
          Image(this.getImagePreviewSource())
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .draggable(false)
            .onError(() => {
              this.previewError = pickLocalizedText('图片预览失败', 'Failed to preview image')
            })
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(Color.Black)
      } else if (this.previewKind === 'pdf' && this.previewPath !== '') {
        PdfView({
          controller: this.pdfPreviewController,
          pageLayout: pdfService.PageLayout.LAYOUT_SINGLE,
          isContinuous: true,
          showScroll: true,
          pageFit: pdfService.PageFit.FIT_WIDTH
        })
          .width('100%')
          .layoutWeight(1)
      } else if (this.previewKind === 'text') {
        Scroll() {
          Column({ space: 12 }) {
            Text(this.previewText)
              .width('100%')
              .fontSize(14)
              .fontColor($r('app.color.text_primary'))
              .lineHeight(22)

            if (this.previewTextTruncated) {
              Text(pickLocalizedText(
                '预览已达到 200 万字符上限，索引同样只使用此前内容。',
                'Preview reached the 2,000,000-character limit; the index uses the same prefix.'
              ))
                .width('100%')
                .fontSize(12)
                .fontColor($r('app.color.text_tertiary'))
                .padding({ top: 8, bottom: 16 })
            }
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 16, bottom: 28 })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private PreviewSheetContent() {
    HdsSheetContainer({
      title: this.previewTitle !== '' ? this.previewTitle : pickLocalizedText('文件预览', 'File preview'),
      fillHeight: true,
      backgroundColorValue: getAppUiState().themeBackground,
      onBack: (): void => {
        this.closeDocumentPreview()
      }
    }) {
      this.PreviewBodyContent()
    }
  }

  @Builder
  private EmptyFileList() {
    Column({ space: 10 }) {
      SymbolGlyph(this.fileQuery.trim() !== '' ? $r('sys.symbol.magnifyingglass') : $r('sys.symbol.folder'))
        .fontSize(36)
        .fontColor([getAppUiState().themeTextTertiary])
      Text(this.fileQuery.trim() !== '' ? $r('app.string.no_search_results') :
        (this.selectedType === KnowledgeFileType.All ? $r('app.string.knowledge_empty_title') :
          $r('app.string.knowledge_no_files_in_category')))
        .fontFamily(this.isManuscriptMode ? MANUSCRIPT_HEADING_FONT : undefined)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(getAppUiState().themeTextPrimary)
      if (this.fileQuery.trim() !== '' || this.selectedType !== KnowledgeFileType.All) {
        Button($r('app.string.knowledge_view_all'))
          .height(36)
          .fontSize(13)
          .fontColor(this.themePrimary)
          .backgroundColor(Color.Transparent)
          .onClick((): void => {
            this.fileQuery = ''
            this.setFileType(KnowledgeFileType.All)
          })
      } else {
        Text($r('app.string.knowledge_empty_hint'))
          .fontSize(13)
          .fontColor(getAppUiState().themeTextSecondary)
          .textAlign(TextAlign.Center)
      }
    }
    .width('100%')
    .padding({ top: 44, bottom: 36, left: 24, right: 24 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private FileBrowserPane() {
    Stack({ alignContent: Alignment.TopStart }) {
      this.KnowledgeDocumentList()
      Column() {
        this.FileBrowserHeader()
      }
      .width('100%')
      .margin({ top: this.toolbarTop })
      .clip(false)
      .hitTestBehavior(this.headerCollapsed ? HitTestMode.None : HitTestMode.Default)
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_previous: Area, current: Area): void => {
      const y = Number(current.globalPosition.y)
      if (Number.isFinite(y)) this.paneWindowY = y
    })
  }

  @Builder
  private KnowledgeDocumentList() {
    List({ scroller: this.listScroller }) {
      ListItem({ style: ListItemStyle.NONE }) {
        Column().height(this.toolbarTop + this.headerHeight + FILE_LIST_TOP_GAP)
      }
      .selectable(false)
      .focusable(false)
      .accessibilityLevel('no')

      if (this.isManuscriptMode) {
        ListItem({ style: ListItemStyle.NONE }) {
          Column() {
            ManuscriptPageTitle({
              title: $r('app.string.tab_knowledge'),
              subtitle: pickLocalizedText('参考书目', 'REFERENCE LIBRARY'),
              topPadding: FILE_TOOLBAR_ROW_GAP,
              bottomPadding: 8
            })
          }
          .width('100%')
          .padding({ left: this.leadingInsetVp })
        }
      }

      if (this.isLoading) {
        ListItem() {
          Row() { LoadingProgress().width(28).height(28).color(this.themePrimary) }
            .width('100%').height(144).padding({ left: this.leadingInsetVp }).justifyContent(FlexAlign.Center)
        }
      } else {
        if (this.visibleFiles.length === 0) {
          ListItem() {
            Column() {
              this.EmptyFileList()
            }
            .width('100%')
            .padding({ left: this.leadingInsetVp })
          }
        } else {
          Repeat<KnowledgeFileEntry>(this.visibleFiles)
            .each((row: RepeatItem<KnowledgeFileEntry>) => {
              ListItem({ style: ListItemStyle.NONE }) {
                Column() {
                  KnowledgeFileRow({
                    row: row,
                    working: this.isWorking,
                    processing: this.processingDocumentId === row.item.document.id,
                    justCompleted: this.recentlyReadyDocIds.includes(row.item.document.id),
                    selected: this.splitPreviewMode && this.previewDocumentId === row.item.document.id,
                    compactMetadata: this.splitPreviewMode,
                    onOpen: this.handleOpenFile,
                    onRebuild: this.handleRebuildDocument,
                    onDelete: this.handleDeleteDocument
                  })
                }
                .width('100%')
                .padding({ left: this.listLeadingPadding, right: this.listHorizontalPadding })
              }
              .margin(getListCardMargin(this.isManuscriptMode, row.index))
              .onAreaChange((_oldArea: Area, newArea: Area): void => {
                this.recordRowVerticalBounds(row.item.document.id, newArea)
              })
              .swipeAction(row.item.isPendingImport ? undefined : {
                start: this.FileSwipeStartAction(row),
                end: this.FileSwipeAction(row, true),
                onOffsetChange: (offset: number): void =>
                  this.handleFileSwipeOffsetChange(row.item.document, offset)
              })
              .clip(false)
            })
            .key((file: KnowledgeFileEntry): string => file.document.id)
            .templateId((): string => 'file')
            .template('file', (row: RepeatItem<KnowledgeFileEntry>) => {
              ListItem({ style: ListItemStyle.NONE }) {
                Column() {
                  KnowledgeFileRow({
                    row: row,
                    working: this.isWorking,
                    processing: this.processingDocumentId === row.item.document.id,
                    justCompleted: this.recentlyReadyDocIds.includes(row.item.document.id),
                    selected: this.splitPreviewMode && this.previewDocumentId === row.item.document.id,
                    compactMetadata: this.splitPreviewMode,
                    onOpen: this.handleOpenFile,
                    onRebuild: this.handleRebuildDocument,
                    onDelete: this.handleDeleteDocument
                  })
                }
                .width('100%')
                .padding({ left: this.listLeadingPadding, right: this.listHorizontalPadding })
              }
              .margin(getListCardMargin(this.isManuscriptMode, row.index))
              .onAreaChange((_oldArea: Area, newArea: Area): void => {
                this.recordRowVerticalBounds(row.item.document.id, newArea)
              })
              .swipeAction(row.item.isPendingImport ? undefined : {
                start: this.FileSwipeStartAction(row),
                end: this.FileSwipeAction(row, true),
                onOffsetChange: (offset: number): void =>
                  this.handleFileSwipeOffsetChange(row.item.document, offset)
              })
              .clip(false)
            }, { cachedCount: 6 })
            .virtualScroll({ reusable: true })
        }
      }
      if (this.bottomSpacerHeight > 0) {
        ListItem() { Column().height(this.bottomSpacerHeight) }
          .focusable(false)
          .selectable(false)
      }
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Auto)
    .edgeEffect(EdgeEffect.Spring)
    .cachedCount(4)
    .onScrollStart((): void => {
      closeKnowledgeIconMountWindow()
    })
    .onDidScroll((): void => {
      if (this.swipeOverlayDoc !== null) {
        this.syncSwipeOverlayTopY(this.swipeOverlayDoc.id)
      }
    })
  }

  @Builder
  private SplitPreviewPlaceholder() {
    Column({ space: 12 }) {
      Column() {
        SymbolGlyph($r('sys.symbol.doc_text_badge_magnifyingglass'))
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
          .fontSize(30)
          .fontColor([this.themePrimary])
      }
      .width(64)
      .height(64)
      .borderRadius(20)
      .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '12'))
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Text(pickLocalizedText('选择知识文件以预览', 'Select a knowledge file to preview'))
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .textAlign(TextAlign.Center)

      Text(pickLocalizedText(
        '点击左侧列表中的文件，预览内容将在这里显示。',
        'Choose a file from the list on the left to show its preview here.'
      ))
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
        .constraintSize({ maxWidth: 320 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding(24)
  }

  @Builder
  private SplitPreviewHeader() {
    Row({ space: 10 }) {
      InteractiveMaterialButton({
        surfaceWidth: 36,
        surfaceHeight: 36,
        buttonType: ButtonType.Circle,
        applyShadow: true,
        accessibilityLabel: pickLocalizedText('关闭预览', 'Close preview'),
        onActivate: (): void => this.closeDocumentPreview()
      }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(17)
          .fontColor([getAppUiState().themeTextPrimary])
      }

      Column({ space: 2 }) {
        Text(this.previewTitle !== '' ? this.previewTitle : pickLocalizedText('文件预览', 'File preview'))
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(getAppUiState().themeTextPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.getPreviewSubtitleText() !== '') {
          Text(this.getPreviewSubtitleText())
            .fontSize(11.5)
            .fontFeature('tnum')
            .fontColor(getAppUiState().themeTextSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (this.findPreviewEntry() !== undefined) {
        InteractiveMaterialButton({
          surfaceWidth: 36,
          surfaceHeight: 36,
          buttonType: ButtonType.Circle,
          applyShadow: true,
          isEnabled: !this.isWorking,
          accessibilityLabel: $r('app.string.knowledge_rebuild_index'),
          onActivate: (): void => {
            const entry = this.findPreviewEntry()
            if (entry !== undefined) {
              this.rebuildDocument(entry.document)
            }
          }
        }) {
          OperationIcon({
            kind: OperationIconKind.REFRESH,
            iconSize: 20,
            busy: this.processingDocumentId === this.previewDocumentId && this.previewDocumentId !== '',
            playOnAppear: false
          })
        }
      }
    }
    .width('100%')
    .height(56)
    .padding({ left: 14, right: 14 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private SplitPreviewPane() {
    Column() {
      if (this.showPreviewSheet) {
        this.SplitPreviewHeader()

        Column() {
          Column() {
            this.PreviewBodyContent()
          }
          .width('100%')
          .height('100%')
          .borderRadius(16)
          .clip(true)
          .backgroundColor(this.previewKind === 'image' ? Color.Black : getAppUiState().themeSurface)
          .border({ width: 0.5, color: getAppUiState().themeDivider })
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 12, right: 12, top: 4, bottom: 12 })
      } else {
        this.SplitPreviewPlaceholder()
      }
    }
    .height('100%')
    .layoutWeight(1)
    .padding({ top: this.getUIContext().px2vp(getAppUiState().topAvoidHeight) })
    .backgroundColor(getAppPageBackgroundColor())
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.splitPreviewMode) {
        Row() {
          Column() {
            if (this.splitTitleBarOptions !== undefined) {
              HdsNavigation() {
                ListMaterialScope({ content: (): void => this.FileBrowserPane() })
              }
              .width('100%')
              .height('100%')
              .backgroundColor(getAppPageBackgroundColor())
              .titleBar(this.splitTitleBarOptions)
              .titleMode(HdsNavigationTitleMode.MINI)
              .systemBarStyle(
                { statusBarContentColor: getHdsStatusBarContentColor() },
                { statusBarContentColor: getHdsStatusBarContentColor() }
              )
              .hideBackButton(true)
              .hideToolBar(true)
              .mode(NavigationMode.Stack)
              .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
            } else {
              ListMaterialScope({ content: (): void => this.FileBrowserPane() })
            }
          }
          .width(this.leadingInsetVp + this.splitListPaneWidth)
          .height('100%')

          this.SplitPreviewPane()
        }
        .width('100%')
        .height('100%')
      } else {
        ListMaterialScope({ content: (): void => this.FileBrowserPane() })

        Column()
          .width(0)
          .height(0)
          .bindSheet($$this.showPreviewSheet, this.PreviewSheetContent(), withAdaptiveSheetOptions({
            systemMaterial: createAppImmersiveMaterial(),
            height: SheetSize.LARGE,
            detents: [SheetSize.LARGE],
            dragBar: true,
            showClose: false,
            onDisappear: () => {
              if (!this.splitPreviewMode) {
                this.closeDocumentPreview()
              }
            }
          }, AdaptiveBindSheetSize.WIDE))
      }

      this.SwipeUpdateOverlayButton()

      EmailKnowledgeCategory({
        openRequestTick: this.emailImportRequestTick,
        knowledgeWorking: this.isWorking,
        onImported: (): void => this.loadKnowledgeBase()
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppPageBackgroundColor())
    .clip(true)
    .onAreaChange((_previous: Area, current: Area): void => {
      const y = Number(current.globalPosition.y)
      if (Number.isFinite(y)) {
        this.rootWindowY = y
      }
    })
  }
}
