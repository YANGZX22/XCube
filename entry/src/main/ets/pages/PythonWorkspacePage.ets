import { SegmentButtonV2Items } from '@kit.ArkUI'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import {
  APP_MENU_BORDER_RADIUS,
  APP_MENU_ITEM_FONT,
  createMenuSymbolIcon,
  getAppMenuOptions
} from '../utils/WrappedMaterialSupport'
import { ImmersiveFieldSurface } from '../components/ImmersiveFieldSurface'
import { InteractiveMaterialButton } from '../components/InteractiveMaterialButton'
import { ImmersiveSegmentButton } from '../components/settings/ImmersiveSegmentButton'
import { VisualEffectsMode } from '../models/ThemeColors'
import { AppStorageKeys } from '../config/AppStorageKeys'
/**
 * Python 工作区页面。
 *
 * 从工具栏的"工作区"按钮进入，是一个独立页面而不是半屏面板：
 * 文件多、路径深的时候半屏容纳不下，代码也需要整屏来读。
 *
 * 布局参照 PC IDE：左侧资源管理器（可折叠的目录树 + 文件过滤），
 * 右侧只读编辑器（带行号槽）。宽屏左右并排，窄屏则由列表推进到编辑器。
 */

import {
  PythonWorkspaceFileInfo,
  PYTHON_WORKSPACE_FILE_CONFLICT,
  PYTHON_WORKSPACE_MAX_FILES,
  PythonWorkspaceReadResult,
  PythonWorkspaceService,
  normalizePythonWorkspacePath
} from '../services/PythonWorkspaceService'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { getAppUiState, observeAppUiState } from '../state/AppUiState'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import { SettingsManager } from '../viewmodels/SettingsManager'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { showToast } from '../utils/ToastUtil'
import { pasteboard } from '@kit.BasicServicesKit'
import { fileIo, picker } from '@kit.CoreFileKit'
import { pdfService, pdfViewManager, PdfView } from '@kit.PDFKit'
import { getWorkspaceMimeType } from '../utils/WorkspaceFileCodec'
import {
  buildWorkspaceExplorerRows,
  describeWorkspaceDirectory,
  formatWorkspaceFileSize,
  formatWorkspaceModifiedAt,
  getWorkspaceFileExtension,
  getWorkspaceFileName,
  WorkspaceExplorerRow
} from '../utils/WorkspaceExplorerTree'
import { FileIcon } from '../components/FileIcon'
import { WorkspaceDiffViewer } from '../components/WorkspaceDiffViewer'
import {
  getWorkspaceTerminalService,
  WorkspaceTerminalExecutionOptions,
  WorkspaceTerminalRecord
} from '../services/WorkspaceTerminalService'
import { WorkspaceFileChange } from '../utils/WorkspaceDiffUtils'

export interface PythonWorkspacePageParams {
  sessionId?: string
  sessionTitle?: string
  initialPath?: string
  initialView?: string
}

let pythonWorkspacePagePathStack: NavPathStack | null = null
let pythonWorkspaceBackHandler: (() => boolean) | null = null

function resolvePythonWorkspacePageParams(param: Object): PythonWorkspacePageParams {
  return param as PythonWorkspacePageParams
}

function popPythonWorkspacePage(): boolean {
  if (pythonWorkspacePagePathStack === null || pythonWorkspacePagePathStack.size() <= 0) {
    return false
  }
  pythonWorkspacePagePathStack.pop()
  return true
}

function handlePythonWorkspaceBackPressed(): boolean {
  if (pythonWorkspaceBackHandler !== null && pythonWorkspaceBackHandler()) {
    return true
  }
  return popPythonWorkspacePage()
}

// 宽到能并排放下资源管理器和编辑器时才分栏，否则窄屏由列表推进到编辑器
const WIDE_LAYOUT_MIN_WIDTH_VP: number = 720
const EXPLORER_PANE_WIDTH_VP: number = 292
const EXPLORER_INDENT_VP: number = 14
const CODE_FONT_SIZE: number = 12.5
const CODE_LINE_HEIGHT: number = 20

class WorkspaceCodeLine {
  lineNumber: number = 0
  text: string = ''

  constructor(lineNumber: number, text: string) {
    this.lineNumber = lineNumber
    this.text = text
  }
}

class WorkspaceCodeLineDataSource implements IDataSource {
  private items: WorkspaceCodeLine[] = []
  private listeners: DataChangeListener[] = []

  totalCount(): number {
    return this.items.length
  }

  getData(index: number): WorkspaceCodeLine {
    return this.items[index]
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener)
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener)
    if (index >= 0) {
      this.listeners.splice(index, 1)
    }
  }

  replaceAll(lines: WorkspaceCodeLine[]): void {
    this.items = lines
    for (let i = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded()
    }
  }
}

class WorkspaceUploadData {
  path: string = ''
  bytes: Uint8Array = new Uint8Array(0)

  constructor(path: string, bytes: Uint8Array) {
    this.path = path
    this.bytes = bytes
  }
}

function composeEditableTextWithPreview(value: string, previewText?: PreviewText): string {
  const preview = previewText?.value ?? ''
  if (preview.length === 0) {
    return value
  }
  const rawOffset = previewText?.offset ?? value.length
  const offset = Math.max(0, Math.min(value.length, rawOffset))
  return `${value.substring(0, offset)}${preview}${value.substring(offset)}`
}

@ComponentV2
struct CreateWorkspaceItemDialogView {
  @Param itemKind: string = 'file'
  @Param itemDirectory: string = ''
  @Param themePrimary: string = '#2563EB'
  @Event onCancel: () => void = (): void => {}
  @Event onConfirm: (name: string) => void = (_name: string): void => {}

  @Local itemName: string = ''
  @Local itemPreviewText: string = ''
  @Local itemPreviewOffset: number = 0

  private getEffectiveItemName(): string {
    if (this.itemPreviewText.length === 0) {
      return this.itemName
    }
    const offset = Math.max(0, Math.min(this.itemName.length, this.itemPreviewOffset))
    return `${this.itemName.substring(0, offset)}${this.itemPreviewText}${this.itemName.substring(offset)}`
  }

  private hasItemText(): boolean {
    return this.itemName.length > 0 || this.itemPreviewText.length > 0
  }

  build() {
    Column({ space: 16 }) {
      Text(this.itemKind === 'directory'
        ? pickLocalizedText('新建文件夹', 'New folder')
        : pickLocalizedText('新建文件', 'New file'))
        .width('100%')
        .textAlign(TextAlign.Center)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))

      Text(pickLocalizedText(
        `位置：${describeWorkspaceDirectory(this.itemDirectory)}`,
        `Location: ${describeWorkspaceDirectory(this.itemDirectory)}`))
        .width('100%')
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .maxLines(2)

      ImmersiveFieldSurface({ cornerRadius: 16 }) {
        TextInput({
          text: this.itemName,
          placeholder: this.itemKind === 'directory'
            ? pickLocalizedText('文件夹名称', 'Folder name')
            : pickLocalizedText('文件名，例如 main.py', 'File name, e.g. main.py')
        })
          .width('100%')
          .backgroundColor(Color.Transparent)
          .borderRadius(16)
          .height(44)
          .fontSize(14)
          .caretColor(this.themePrimary)
          .onChange((value: string, previewText?: PreviewText): void => {
            this.itemName = value
            this.itemPreviewText = previewText?.value ?? ''
            this.itemPreviewOffset = previewText?.offset ?? value.length
          })
          .onSubmit((): void => {
            const effective = this.getEffectiveItemName()
            if (effective.length > 0) {
              this.onConfirm(effective)
            }
          })
      }

      Row({ space: 12 }) {
        Button($r('app.string.cancel'))
          .layoutWeight(1)
          .height(40)
          .fontColor($r('app.color.text_secondary'))
          .backgroundColor(Color.Transparent)
          .onClick((): void => {
            this.onCancel()
          })

        Button(pickLocalizedText('创建', 'Create'))
          .layoutWeight(1)
          .height(40)
          .fontColor(this.hasItemText() ? Color.White : $r('app.color.text_tertiary'))
          .backgroundColor(this.hasItemText() ? this.themePrimary : withColorAlpha(this.themePrimary, '22'))
          .enabled(this.hasItemText())
          .onClick((): void => {
            this.onConfirm(this.getEffectiveItemName())
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(20)
    .alignItems(HorizontalAlign.Start)
  }
}

@ComponentV2
struct WorkspaceCompactIconButton {
  @Require @Param icon: Resource
  @Require @Param label: ResourceStr
  @Param active: boolean = false
  @Require @Param themePrimary: string
  @Require @Param isDarkMode: boolean
  @Event onActivate: () => void = (): void => {}

  build() {
    InteractiveMaterialButton({
      surfaceWidth: 34,
      surfaceHeight: 34,
      buttonType: ButtonType.Circle,
      accessibilityLabel: this.label,
      applyShadow: true,
      activeState: this.active,
      materialColor: this.active
        ? withColorAlpha(this.themePrimary, this.isDarkMode ? '44' : '32')
        : Color.Transparent,
      onActivate: (): void => {
        this.onActivate()
      }
    }) {
      SymbolGlyph(this.icon)
        .fontSize(16)
        .fontColor([this.active ? this.themePrimary : $r('app.color.text_primary')])
    }
  }
}

@ComponentV2
export struct PythonWorkspacePageContent {
  @Param sessionId: string = ''
  @Param sessionTitle: string = ''
  @Param initialPath: string = ''
  @Param initialView: string = ''
  @Param embeddedInSidePane: boolean = false
  @Param openRequestTick: number = 0
  @Event onClose: () => void = (): void => {}

  @Local files: PythonWorkspaceFileInfo[] = []
  @Local directories: string[] = []
  @Local isLoading: boolean = true
  @Local loadError: string = ''
  @Local fullAccess: boolean = false
  @Local filterText: string = ''
  @Local collapsedDirectories: string[] = []
  @Local selectedPath: string = ''
  @Local previewTotalLines: number = 0
  @Local previewError: string = ''
  @Local previewKind: string = 'text'
  @Local previewFilePath: string = ''
  @Local previewLoading: boolean = false
  @Local wrapLines: boolean = getAppUiState().workspaceCodeWrapLines
  @Local showLineNumbers: boolean = getAppUiState().workspaceCodeShowLineNumbers
  @Local isEditing: boolean = false
  @Local isSaving: boolean = false
  @Local editingContent: string = ''
  @Local editingPreviewText: string = ''
  @Local editingPreviewOffset: number = 0
  @Local editingLineCount: number = 0
  @Local editorViewportWidth: number = 0
  @Local editorViewportHeight: number = 0
  @Local previewRenderKey: number = 0
  @Local createItemName: string = ''
  @Local createItemDirectory: string = ''
  @Local createItemKind: string = 'file'
  @Local activeTab: string = 'files'
  @Local showWideTerminalPanel: boolean = false
  @Local terminalRecords: WorkspaceTerminalRecord[] = []
  @Local installedPackages: string[] = []
  @Local sessionCwd: string = '/workspace'
  @Local commandHistory: string[] = []
  @Local historyCursor: number = -1
  @Local terminalCommandInput: string = ''
  @Local terminalPreviewText: string = ''
  @Local terminalPreviewOffset: number = 0
  @Local isRunningTerminal: boolean = false
  @Local segmentSyncTick: number = 0
  @Local expandedRecordDiffKeys: string[] = []

  private historyDraftInput: string = ''

  private readonly modeSegmentItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: pickLocalizedText('文件', 'Files') },
    { text: pickLocalizedText('终端', 'Terminal') }
  ])
  private workspaceService: PythonWorkspaceService = ServiceRegistry.pythonWorkspace()
  private terminalScroller: Scroller = new Scroller()
  private stopObserving: (() => void) | null = null
  private stopObservingCodeDisplay: (() => void) | null = null
  private codeLineDataSource: WorkspaceCodeLineDataSource = new WorkspaceCodeLineDataSource()
  private previewContent: string = ''
  private loadedEditableContent: string = ''
  private loadedModifiedAt: number = 0
  private loadedHasBom: boolean = false
  private loadedUsesCrlf: boolean = false
  private previewUnwrappedCodeWidth: number = 0
  private editingUnwrappedCodeWidth: number = 0
  private createItemDialogId: number = -1
  private pdfPreviewController: pdfViewManager.PdfController = new pdfViewManager.PdfController()
  private previewSequence: number = 0

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  // 与 MapRoutePage 一致的 px→vp 换算（全局 px2vp 已废弃）
  private px2vp(value: number): number {
    const density = this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3
    return value / density * 160
  }

  private get topInsetVp(): number {
    return this.px2vp(getAppUiState().topAvoidHeight)
  }

  private get bottomInsetVp(): number {
    return this.px2vp(getAppUiState().bottomAvoidHeight)
  }

  private isWideLayout(): boolean {
    if (this.embeddedInSidePane) {
      return false
    }
    return getAppUiState().windowWidthVp >= WIDE_LAYOUT_MIN_WIDTH_VP
  }

  private applyInitialTarget(): void {
    const trimmedPath = this.initialPath.trim()
    if (trimmedPath !== '' && this.findFile(trimmedPath) !== null) {
      this.selectedPath = trimmedPath
      this.activeTab = 'files'
      this.readSelectedFile()
      return
    }
    if (this.initialView === 'terminal') {
      this.activeTab = 'terminal'
      this.showWideTerminalPanel = true
      this.segmentSyncTick += 1
    } else if (this.initialView === 'files') {
      this.activeTab = 'files'
      this.segmentSyncTick += 1
    }
  }

  aboutToAppear(): void {
    this.wrapLines = getAppUiState().workspaceCodeWrapLines
    this.showLineNumbers = getAppUiState().workspaceCodeShowLineNumbers
    if (this.initialView === 'terminal') {
      this.activeTab = 'terminal'
      this.showWideTerminalPanel = true
    }
    if (!this.embeddedInSidePane) {
      pythonWorkspaceBackHandler = (): boolean => this.handleSystemBackPressed()
    }
    this.stopObserving = observeAppUiState(AppStorageKeys.PYTHON_WORKSPACE_REFRESH_AT, (): void => {
      this.loadWorkspace(false)
    })
    this.stopObservingCodeDisplay = observeAppUiState([
      AppStorageKeys.WORKSPACE_CODE_WRAP_LINES,
      AppStorageKeys.WORKSPACE_CODE_SHOW_LINE_NUMBERS
    ], (): void => {
      const state = getAppUiState()
      this.wrapLines = state.workspaceCodeWrapLines
      this.showLineNumbers = state.workspaceCodeShowLineNumbers
    })
    this.loadWorkspace()
    this.applyInitialTarget()
  }

  aboutToDisappear(): void {
    if (!this.embeddedInSidePane) {
      pythonWorkspaceBackHandler = null
    }
    this.stopObserving?.()
    this.stopObserving = null
    this.stopObservingCodeDisplay?.()
    this.stopObservingCodeDisplay = null
    this.closeFile()
  }

  @Monitor('sessionId')
  onSessionIdChanged(): void {
    this.closeFile()
    this.loadWorkspace()
    this.applyInitialTarget()
  }

  @Monitor('openRequestTick')
  onOpenRequestTickChanged(): void {
    if (this.openRequestTick <= 0) {
      return
    }
    this.loadWorkspace(false)
    this.applyInitialTarget()
  }

  // 刷新保留当前打开的文件：还在就重新读，已经没了才退回空态
  private loadWorkspace(forcePreview: boolean = true): void {
    const previousFile = this.findFile(this.selectedPath)
    this.isLoading = true
    this.loadError = ''
    try {
      this.fullAccess = this.workspaceService.hasFullAccess(this.sessionId)
      this.files = this.sessionId.trim() === '' ? [] : this.workspaceService.listFiles(this.sessionId)
      this.directories = this.sessionId.trim() === '' ? [] : this.workspaceService.listDirectories(this.sessionId)
      this.terminalRecords = this.sessionId.trim() === ''
        ? []
        : getWorkspaceTerminalService().getSessionRecords(this.sessionId)
      this.installedPackages = this.sessionId.trim() === ''
        ? []
        : getWorkspaceTerminalService().getInstalledPackages(this.sessionId)
      this.sessionCwd = this.sessionId.trim() === ''
        ? '/workspace'
        : getWorkspaceTerminalService().getSessionCwd(this.sessionId)
      this.commandHistory = this.sessionId.trim() === ''
        ? []
        : getWorkspaceTerminalService().getCommandHistory(this.sessionId)
      this.historyCursor = -1
    } catch (error) {
      console.error('PythonWorkspacePage', `Failed to load workspace: ${JSON.stringify(error)}`)
      this.files = []
      this.directories = []
      this.terminalRecords = []
      this.installedPackages = []
      this.sessionCwd = '/workspace'
      this.commandHistory = []
      this.historyCursor = -1
      this.loadError = this.stringifyError(error)
    } finally {
      this.isLoading = false
    }

    if (this.selectedPath === '') {
      return
    }
    const selected = this.findFile(this.selectedPath)
    if (selected === null) {
      this.closeFile()
      return
    }
    if (!this.isEditing && (forcePreview || previousFile?.modifiedAt !== selected.modifiedAt)) {
      this.readSelectedFile()
    }
  }

  private findFile(path: string): PythonWorkspaceFileInfo | null {
    for (let i = 0; i < this.files.length; i++) {
      if (this.files[i].path === path) {
        return this.files[i]
      }
    }
    return null
  }

  private getSelectedFileSize(): number {
    const file = this.findFile(this.selectedPath)
    return file === null ? 0 : file.size
  }

  private getSelectedFileModifiedAt(): number {
    const file = this.findFile(this.selectedPath)
    return file === null ? 0 : file.modifiedAt
  }

  private openFile(path: string): void {
    if (this.selectedPath === path) {
      return
    }
    this.confirmDiscardUnsavedChanges((): void => {
      this.selectedPath = path
      this.readSelectedFile()
    })
  }

  private readSelectedFile(): void {
    this.releasePreview()
    this.previewKind = 'text'
    this.previewFilePath = ''
    this.previewError = ''
    this.previewContent = ''
    this.loadedEditableContent = ''
    this.loadedModifiedAt = 0
    this.loadedHasBom = false
    this.loadedUsesCrlf = false
    this.editingContent = ''
    this.editingPreviewText = ''
    this.editingPreviewOffset = 0
    this.editingLineCount = 0
    this.isEditing = false
    this.isSaving = false
    this.previewTotalLines = 0
    this.previewUnwrappedCodeWidth = 0
    this.editingUnwrappedCodeWidth = 0
    this.codeLineDataSource.replaceAll([])
    try {
      const mime = getWorkspaceMimeType(this.selectedPath)
      this.previewFilePath = this.workspaceService.getFilePath(this.sessionId, this.selectedPath)
      if (mime.startsWith('image/') && mime !== 'image/svg+xml') {
        this.previewKind = 'image'
        return
      }
      if (mime === 'application/pdf') {
        this.previewKind = 'pdf'
        this.previewLoading = true
        this.pdfPreviewController = new pdfViewManager.PdfController()
        this.loadPdfPreview(this.pdfPreviewController, this.previewFilePath, this.previewSequence)
        return
      }
      const result: PythonWorkspaceReadResult = this.workspaceService.readFullTextFile(this.sessionId, this.selectedPath)
      if (result.binary) {
        this.previewKind = 'binary'
        return
      }
      this.previewContent = result.content
      this.loadedModifiedAt = result.modifiedAt
      this.loadedHasBom = result.content.startsWith('\uFEFF')
      const withoutBom = this.loadedHasBom ? result.content.substring(1) : result.content
      this.loadedUsesCrlf = withoutBom.indexOf('\r\n') >= 0
      const normalizedEditable = this.loadedUsesCrlf ? withoutBom.replace(/\r\n/g, '\n') : withoutBom
      this.loadedEditableContent = normalizedEditable
      this.editingContent = normalizedEditable
      this.rebuildPreviewLines(normalizedEditable)
    } catch (error) {
      this.previewError = this.stringifyError(error)
    }
  }

  private async loadPdfPreview(controller: pdfViewManager.PdfController, path: string,
    sequence: number): Promise<void> {
    try {
      const result = await controller.loadDocument(path)
      if (sequence !== this.previewSequence) {
        controller.releaseDocument()
        return
      }
      if (result !== pdfService.ParseResult.PARSE_SUCCESS) {
        this.previewError = pickLocalizedText(`PDF 预览失败 (${result})`, `PDF preview failed (${result})`)
      }
    } catch (_error) {
      if (sequence === this.previewSequence) {
        this.previewError = pickLocalizedText('PDF 预览失败，原文件仍保留在工作区',
          'PDF preview failed; the original file remains in the workspace')
      }
    } finally {
      if (sequence === this.previewSequence) {
        this.previewLoading = false
      }
    }
  }

  private releasePreview(): void {
    this.previewSequence += 1
    this.previewLoading = false
    try {
      this.pdfPreviewController.releaseDocument()
    } catch (_error) {
    }
  }

  private computeLineDisplayUnits(text: string): number {
    let units = 0
    for (let i = 0; i < text.length; i++) {
      const code = text.charCodeAt(i)
      if (code === 9) {
        units += 4
      } else if (code > 0x7F) {
        units += 2
      } else {
        units += 1
      }
    }
    return units
  }

  private computeMaxLineWidthVp(content: string): number {
    let currentUnits = 0
    let maxUnits = 0
    for (let i = 0; i < content.length; i++) {
      const code = content.charCodeAt(i)
      if (code === 10) {
        if (currentUnits > maxUnits) {
          maxUnits = currentUnits
        }
        currentUnits = 0
      } else if (code === 9) {
        currentUnits += 4
      } else if (code > 0x7F) {
        currentUnits += 2
      } else {
        currentUnits += 1
      }
    }
    if (currentUnits > maxUnits) {
      maxUnits = currentUnits
    }
    return Math.ceil(maxUnits * (CODE_FONT_SIZE * 0.66)) + 36
  }

  private countLines(content: string): number {
    let count = 1
    for (let i = 0; i < content.length; i++) {
      if (content.charCodeAt(i) === 10) {
        count += 1
      }
    }
    return count
  }

  private rebuildPreviewLines(content: string): void {
    const rawLines = content.split('\n')
    const lines: WorkspaceCodeLine[] = []
    let maxUnits = 0
    for (let i = 0; i < rawLines.length; i++) {
      const text = rawLines[i]
      lines.push(new WorkspaceCodeLine(i + 1, text))
      const units = this.computeLineDisplayUnits(text)
      if (units > maxUnits) {
        maxUnits = units
      }
    }
    this.previewTotalLines = lines.length
    this.editingLineCount = lines.length
    this.previewUnwrappedCodeWidth = Math.ceil(maxUnits * (CODE_FONT_SIZE * 0.66)) + 36
    this.editingUnwrappedCodeWidth = this.previewUnwrappedCodeWidth
    this.codeLineDataSource.replaceAll(lines)
    this.previewRenderKey += 1
  }

  private closeFile(): void {
    this.releasePreview()
    this.previewFilePath = ''
    this.previewKind = 'text'
    this.selectedPath = ''
    this.previewContent = ''
    this.loadedEditableContent = ''
    this.loadedModifiedAt = 0
    this.loadedHasBom = false
    this.loadedUsesCrlf = false
    this.editingContent = ''
    this.editingPreviewText = ''
    this.editingPreviewOffset = 0
    this.editingLineCount = 0
    this.isEditing = false
    this.isSaving = false
    this.previewTotalLines = 0
    this.previewUnwrappedCodeWidth = 0
    this.editingUnwrappedCodeWidth = 0
    this.codeLineDataSource.replaceAll([])
    this.previewError = ''
  }

  private getEffectiveEditingContent(): string {
    if (this.editingPreviewText.length === 0) {
      return this.editingContent
    }
    const offset = Math.max(0, Math.min(this.editingContent.length, this.editingPreviewOffset))
    return `${this.editingContent.substring(0, offset)}${this.editingPreviewText}${this.editingContent.substring(offset)}`
  }

  private getEffectiveTerminalCommand(): string {
    if (this.terminalPreviewText.length === 0) {
      return this.terminalCommandInput
    }
    const offset = Math.max(0, Math.min(this.terminalCommandInput.length, this.terminalPreviewOffset))
    return `${this.terminalCommandInput.substring(0, offset)}${this.terminalPreviewText}${this.terminalCommandInput.substring(offset)}`
  }

  private hasTerminalInputText(): boolean {
    return this.terminalCommandInput.length > 0 || this.terminalPreviewText.length > 0
  }

  private hasUnsavedChanges(): boolean {
    if (!this.isEditing) {
      return false
    }
    const effective = this.getEffectiveEditingContent()
    return effective !== this.loadedEditableContent ||
      (this.loadedEditableContent === '' && effective.length > 0)
  }

  private getDisplayedLineCount(): number {
    return this.isEditing ? this.editingLineCount : this.previewTotalLines
  }

  private getUnwrappedRowWidth(): number {
    const gutterWidth = this.showLineNumbers ? this.getGutterWidth() : 0
    return Math.max(this.editorViewportWidth, gutterWidth + this.previewUnwrappedCodeWidth + 24)
  }

  private getEditingUnwrappedWidth(): number {
    return Math.max(this.editorViewportWidth, this.editingUnwrappedCodeWidth + 28)
  }

  private getEditorMinHeight(): number {
    return Math.max(120, this.editorViewportHeight - this.bottomInsetVp - 20)
  }

  private toggleWrapLines(): void {
    const next = !this.wrapLines
    if (this.isEditing && !next) {
      this.editingUnwrappedCodeWidth = this.computeMaxLineWidthVp(this.editingContent)
    }
    this.wrapLines = next
    SettingsManager.getInstance().setWorkspaceCodeWrapLines(next).catch((error: Object): void => {
      console.error('PythonWorkspacePage', `Failed to persist workspace code wrap state: ${JSON.stringify(error)}`)
    })
  }

  private toggleShowLineNumbers(): void {
    const next = !this.showLineNumbers
    this.showLineNumbers = next
    SettingsManager.getInstance().setWorkspaceCodeShowLineNumbers(next).catch((error: Object): void => {
      console.error('PythonWorkspacePage', `Failed to persist workspace code line-number state: ${JSON.stringify(error)}`)
    })
  }

  private enterEditMode(): void {
    if (this.previewKind !== 'text' || this.previewError !== '' || this.selectedPath === '') {
      return
    }
    this.editingContent = this.loadedEditableContent
    this.editingPreviewText = ''
    this.editingPreviewOffset = 0
    this.editingLineCount = this.previewTotalLines
    this.editingUnwrappedCodeWidth = this.previewUnwrappedCodeWidth
    this.isEditing = true
  }

  private cancelEditMode(): void {
    this.isEditing = false
    this.editingContent = this.loadedEditableContent
    this.editingPreviewText = ''
    this.editingPreviewOffset = 0
    this.editingLineCount = this.previewTotalLines
    this.editingUnwrappedCodeWidth = this.previewUnwrappedCodeWidth
  }

  private requestCancelEditMode(): void {
    this.confirmDiscardUnsavedChanges((): void => {
      this.cancelEditMode()
    })
  }

  private onEditingContentChanged(value: string, previewText?: PreviewText): void {
    this.editingContent = value
    this.editingPreviewText = previewText?.value ?? ''
    this.editingPreviewOffset = previewText?.offset ?? value.length
    const effective = composeEditableTextWithPreview(value, previewText)
    this.editingLineCount = this.countLines(effective)
    if (!this.wrapLines) {
      this.editingUnwrappedCodeWidth = this.computeMaxLineWidthVp(effective)
    }
  }

  private buildContentForSave(): string {
    const effectiveContent = this.getEffectiveEditingContent()
    const normalized = effectiveContent.replace(/\r\n/g, '\n')
    const withLineEndings = this.loadedUsesCrlf ? normalized.replace(/\n/g, '\r\n') : normalized
    return this.loadedHasBom ? `\uFEFF${withLineEndings}` : withLineEndings
  }

  private saveEditingFile(overwriteConflict: boolean = false): void {
    if (!this.isEditing || this.isSaving || this.selectedPath === '') {
      return
    }
    this.performSaveEditingFile(overwriteConflict).catch((error: Object): void => {
      showToast(this.getUIContext(), this.stringifyError(error))
    })
  }

  private async performSaveEditingFile(overwriteConflict: boolean): Promise<void> {
    const path = this.selectedPath
    const contentToSave = this.buildContentForSave()
    const expectedModifiedAt = overwriteConflict ? undefined : this.loadedModifiedAt
    this.isSaving = true
    try {
      const savedInfo = await this.workspaceService.runSessionExclusive(this.sessionId,
        async (): Promise<PythonWorkspaceFileInfo> => {
          this.workspaceService.assertSessionWritable(this.sessionId)
          return this.workspaceService.writeFile(this.sessionId, path, contentToSave, expectedModifiedAt)
        })
      const effectiveSaved = this.getEffectiveEditingContent()
      this.loadedModifiedAt = savedInfo.modifiedAt
      this.loadedEditableContent = effectiveSaved
      this.editingContent = effectiveSaved
      this.editingPreviewText = ''
      this.editingPreviewOffset = 0
      this.previewContent = contentToSave
      this.rebuildPreviewLines(effectiveSaved)
      this.isEditing = false
      this.loadWorkspace(false)
      showToast(this.getUIContext(), pickLocalizedText('已保存 (UTF-8)', 'Saved (UTF-8)'))
    } catch (error) {
      const message = this.stringifyError(error)
      if (!overwriteConflict && message.includes(PYTHON_WORKSPACE_FILE_CONFLICT)) {
        this.showSaveConflictDialog()
        return
      }
      showToast(this.getUIContext(), message)
    } finally {
      this.isSaving = false
    }
  }

  private showSaveConflictDialog(): void {
    this.getUIContext().showAlertDialog({
      systemMaterial: createAppImmersiveMaterial(),
      title: pickLocalizedText('文件已被外部修改', 'File changed externally'),
      message: pickLocalizedText(
        '编辑期间该文件已被工具更新。是否仍用当前编辑内容覆盖保存？',
        'This file was updated by a tool while you were editing. Overwrite it with your changes?'),
      primaryButton: {
        value: pickLocalizedText('重新加载', 'Reload'),
        action: (): void => {
          this.isEditing = false
          this.loadWorkspace(true)
        }
      },
      secondaryButton: {
        value: pickLocalizedText('覆盖保存', 'Overwrite'),
        fontColor: Color.Red,
        action: (): void => {
          this.saveEditingFile(true)
        }
      }
    })
  }

  private confirmDiscardUnsavedChanges(onProceed: () => void): void {
    if (!this.hasUnsavedChanges()) {
      onProceed()
      return
    }
    this.getUIContext().showAlertDialog({
      systemMaterial: createAppImmersiveMaterial(),
      title: pickLocalizedText('放弃未保存的修改？', 'Discard unsaved changes?'),
      message: pickLocalizedText(
        '当前文件有尚未保存的更改，离开后这些修改将丢失。',
        'You have unsaved changes in this file. Leaving will discard them.'),
      primaryButton: {
        value: pickLocalizedText('继续编辑', 'Keep editing'),
        action: (): void => {}
      },
      secondaryButton: {
        value: pickLocalizedText('放弃修改', 'Discard'),
        fontColor: Color.Red,
        action: (): void => {
          onProceed()
        }
      }
    })
  }

  private requestCloseFile(): void {
    this.confirmDiscardUnsavedChanges((): void => {
      this.closeFile()
    })
  }

  private requestClosePage(): void {
    this.confirmDiscardUnsavedChanges((): void => {
      this.onClose()
    })
  }

  private requestRefreshWorkspace(): void {
    this.confirmDiscardUnsavedChanges((): void => {
      this.isEditing = false
      this.loadWorkspace(true)
    })
  }

  private handleSystemBackPressed(): boolean {
    if (this.hasUnsavedChanges()) {
      this.confirmDiscardUnsavedChanges((): void => {
        this.cancelEditMode()
      })
      return true
    }
    if (this.isEditing) {
      this.cancelEditMode()
      return true
    }
    if (!this.isWideLayout() && this.activeTab === 'files' && this.selectedPath !== '') {
      this.closeFile()
      return true
    }
    return false
  }

  private toggleDirectory(path: string): void {
    const next = this.collapsedDirectories.slice()
    const index = next.indexOf(path)
    if (index >= 0) {
      next.splice(index, 1)
    } else {
      next.push(path)
    }
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => {
      this.collapsedDirectories = next
    })
  }

  private copyPreviewContent(): void {
    const textToCopy = this.isEditing ? this.editingContent : this.previewContent
    if (textToCopy === '') {
      return
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, textToCopy)
      pasteboard.getSystemPasteboard().setData(data)
      showToast(this.getUIContext(), $r('app.string.copy_success'))
    } catch (error) {
      console.error('PythonWorkspacePage', `Copy failed: ${JSON.stringify(error)}`)
    }
  }

  private stringifyError(error: Object): string {
    if (error instanceof Error) {
      return error.message
    }
    return JSON.stringify(error)
  }

  private getExplorerRows(): WorkspaceExplorerRow[] {
    return buildWorkspaceExplorerRows(this.files, this.directories, this.collapsedDirectories, this.filterText)
  }

  private buildChildPath(directory: string, name: string): string {
    const trimmedName = name.trim()
    return normalizePythonWorkspacePath(directory === '' ? trimmedName : `${directory}/${trimmedName}`)
  }

  private openCreateItemDialog(directory: string, kind: string): void {
    if (this.sessionId.trim() === '') {
      return
    }
    this.createItemDirectory = directory
    this.createItemKind = kind
    this.createItemName = ''
    this.getUIContext().getPromptAction().openCustomDialog({
      systemMaterial: createAppImmersiveMaterial(),
      builder: (): void => {
        this.CreateWorkspaceItemDialog()
      },
      autoCancel: true,
      alignment: DialogAlignment.Center,
      cornerRadius: 24,
      backgroundColor: this.getSurfaceColor()
    }).then((dialogId: number): void => {
      this.createItemDialogId = dialogId
    }).catch((error: Object): void => {
      console.error('PythonWorkspacePage', `Failed to open create dialog: ${JSON.stringify(error)}`)
    })
  }

  private closeCreateItemDialog(): void {
    if (this.createItemDialogId < 0) {
      return
    }
    this.getUIContext().getPromptAction().closeCustomDialog(this.createItemDialogId)
    this.createItemDialogId = -1
  }

  private createWorkspaceItem(submittedName?: string): void {
    if (submittedName !== undefined) {
      this.createItemName = submittedName
    }
    this.performCreateWorkspaceItem().catch((error: Object): void => {
      showToast(this.getUIContext(), this.stringifyError(error))
    })
  }

  private async performCreateWorkspaceItem(): Promise<void> {
    const path = this.buildChildPath(this.createItemDirectory, this.createItemName)
    await this.workspaceService.runSessionExclusive(this.sessionId, async (): Promise<void> => {
      this.workspaceService.assertSessionWritable(this.sessionId)
      if (this.createItemKind === 'directory') {
        this.workspaceService.createDirectory(this.sessionId, path)
      } else {
        this.workspaceService.writeFile(this.sessionId, path, '', 0)
      }
    })
    this.closeCreateItemDialog()
    this.loadWorkspace()
    if (this.createItemKind !== 'directory' && !this.hasUnsavedChanges()) {
      this.selectedPath = path
      this.readSelectedFile()
    }
    showToast(this.getUIContext(), this.createItemKind === 'directory'
      ? pickLocalizedText('文件夹已创建', 'Folder created')
      : pickLocalizedText('文件已创建', 'File created'))
  }

  private chooseWorkspaceFiles(directory: string): void {
    this.performChooseWorkspaceFiles(directory).catch((error: Object): void => {
      console.error('PythonWorkspacePage', `Workspace upload failed: ${JSON.stringify(error)}`)
      showToast(this.getUIContext(), this.stringifyError(error))
    })
  }

  private async performChooseWorkspaceFiles(directory: string): Promise<void> {
    const sessionId = this.sessionId
    const context = this.getUIContext().getHostContext()
    if (context === undefined) {
      throw new Error(pickLocalizedText('当前页面上下文不可用', 'The current page context is unavailable'))
    }
    const options = new picker.DocumentSelectOptions()
    options.maxSelectNumber = 10
    const uris = await new picker.DocumentViewPicker(context).select(options)
    if (uris.length === 0) {
      return
    }
    const uploads: WorkspaceUploadData[] = []
    for (let i = 0; i < uris.length; i++) {
      uploads.push(this.readWorkspaceUpload(uris[i], directory))
    }
    await this.workspaceService.runSessionExclusive(sessionId, async (): Promise<void> => {
      this.workspaceService.assertSessionWritable(sessionId)
      const existing = this.workspaceService.listFiles(sessionId)
      if (existing.length + uploads.length > PYTHON_WORKSPACE_MAX_FILES) {
        throw new Error(pickLocalizedText(`工作区最多 ${PYTHON_WORKSPACE_MAX_FILES} 个文件`,
          `The workspace supports up to ${PYTHON_WORKSPACE_MAX_FILES} files`))
      }
      const pendingPaths: string[] = []
      for (let i = 0; i < uploads.length; i++) {
        const path = uploads[i].path
        if (pendingPaths.includes(path)) {
          throw new Error(`选择的文件包含重复名称: ${path}`)
        }
        pendingPaths.push(path)
        for (let j = 0; j < existing.length; j++) {
          if (existing[j].path === path) {
            throw new Error(`工作区文件已存在: ${path}`)
          }
        }
      }
      for (let i = 0; i < uploads.length; i++) {
        this.workspaceService.writeBytes(sessionId, uploads[i].path, uploads[i].bytes, 0)
      }
    })
    this.loadWorkspace()
    showToast(this.getUIContext(), pickLocalizedText(
      `已上传 ${uploads.length} 个文件`, `Uploaded ${uploads.length} file(s)`))
  }

  private readWorkspaceUpload(uri: string, directory: string): WorkspaceUploadData {
    const fileName = this.getFileNameFromUri(uri)
    const path = this.buildChildPath(directory, fileName)
    const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY)
    try {
      const stat = fileIo.statSync(file.fd)
      const bytes = new Uint8Array(stat.size)
      let offset = 0
      while (offset < stat.size) {
        const chunk = new ArrayBuffer(Math.min(1024 * 1024, stat.size - offset))
        const count = fileIo.readSync(file.fd, chunk)
        if (count <= 0) {
          throw new Error(pickLocalizedText(`${fileName} 未读取完整，未导入`, `${fileName} was not read completely; not imported`))
        }
        bytes.set(new Uint8Array(chunk, 0, count), offset)
        offset += count
      }
      return new WorkspaceUploadData(path, bytes)
    } finally {
      fileIo.closeSync(file)
    }
  }

  private getFileNameFromUri(uri: string): string {
    const parts = uri.split('/')
    const encodedName = (parts[parts.length - 1] || 'workspace-file').split('?')[0].split('#')[0]
    try {
      return decodeURIComponent(encodedName)
    } catch (_error) {
      return encodedName
    }
  }

  private requestDeleteWorkspaceItem(row: WorkspaceExplorerRow): void {
    const itemKind = row.isDirectory
      ? pickLocalizedText('文件夹', 'folder') : pickLocalizedText('文件', 'file')
    this.getUIContext().showAlertDialog({
      systemMaterial: createAppImmersiveMaterial(),
      title: row.isDirectory
        ? pickLocalizedText('删除文件夹', 'Delete folder')
        : pickLocalizedText('删除文件', 'Delete file'),
      message: row.isDirectory
        ? pickLocalizedText(`将递归删除${itemKind}“${row.path}”及其中全部内容。`,
          `This recursively deletes ${itemKind} “${row.path}” and all of its contents.`)
        : pickLocalizedText(`将删除${itemKind}“${row.path}”。`, `This deletes ${itemKind} “${row.path}”.`),
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {}
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: Color.Red,
        action: () => {
          this.deleteWorkspaceItem(row)
        }
      }
    })
  }

  private deleteWorkspaceItem(row: WorkspaceExplorerRow): void {
    this.performDeleteWorkspaceItem(row).catch((error: Object): void => {
      showToast(this.getUIContext(), this.stringifyError(error))
      this.loadWorkspace()
    })
  }

  private async performDeleteWorkspaceItem(row: WorkspaceExplorerRow): Promise<void> {
    await this.workspaceService.runSessionExclusive(this.sessionId, async (): Promise<void> => {
      this.workspaceService.assertSessionWritable(this.sessionId)
      const deleted = row.isDirectory
        ? this.workspaceService.deleteDirectory(this.sessionId, row.path)
        : this.workspaceService.deleteFile(this.sessionId, row.path, row.modifiedAt)
      if (!deleted) {
        throw new Error(`${row.path} 已不存在`)
      }
    })
    if (this.selectedPath === row.path ||
      (row.isDirectory && this.selectedPath.startsWith(`${row.path}/`))) {
      this.closeFile()
    }
    this.loadWorkspace()
    showToast(this.getUIContext(), pickLocalizedText('已删除', 'Deleted'))
  }

  private requestSaveWorkspaceFileToLocal(relativePath: string): void {
    if (this.sessionId.trim() === '' || relativePath.trim() === '') {
      return
    }
    this.performSaveWorkspaceFileToLocal(relativePath).catch((error: Object): void => {
      console.error('PythonWorkspacePage', `Failed to save workspace file locally: ${JSON.stringify(error)}`)
      showToast(this.getUIContext(), this.stringifyError(error))
    })
  }

  private async performSaveWorkspaceFileToLocal(relativePath: string): Promise<void> {
    const sessionId = this.sessionId
    const verifiedSource = this.workspaceService.getFilePath(sessionId, relativePath)
    if (verifiedSource.trim() === '') {
      throw new Error(pickLocalizedText('工作区文件不存在', 'Workspace file does not exist'))
    }
    const context = this.getUIContext().getHostContext()
    if (context === undefined || context === null) {
      throw new Error(pickLocalizedText('无法打开文件保存器', 'Unable to open the file saver'))
    }

    const rawName = getWorkspaceFileName(relativePath).trim()
    const suggestedName = rawName !== '' ? rawName : 'workspace_file'
    const options = new picker.DocumentSaveOptions()
    options.newFileNames = [suggestedName]
    const dotIndex = suggestedName.lastIndexOf('.')
    if (dotIndex > 0 && suggestedName.length - dotIndex <= 16) {
      options.fileSuffixChoices = [suggestedName.substring(dotIndex)]
    }

    const saveUris = await new picker.DocumentViewPicker(context).save(options)
    if (saveUris === undefined || saveUris.length === 0) {
      return
    }

    await this.workspaceService.runSessionExclusive(sessionId, async (): Promise<void> => {
      const latestSourcePath = this.workspaceService.getFilePath(sessionId, relativePath)
      const sourceFile = fileIo.openSync(latestSourcePath, fileIo.OpenMode.READ_ONLY)
      try {
        const destinationFile = fileIo.openSync(saveUris[0], fileIo.OpenMode.READ_WRITE)
        try {
          await fileIo.copyFile(sourceFile.fd, destinationFile.fd)
        } finally {
          fileIo.closeSync(destinationFile)
        }
      } finally {
        fileIo.closeSync(sourceFile)
      }
    })

    showToast(this.getUIContext(), pickLocalizedText('文件已保存到本地', 'File saved to device'))
  }

  private getDisplaySessionTitle(): string {
    const title = this.sessionTitle.trim()
    if (title === '' || title === '新对话' || title === 'New Chat') {
      return title === '' ? pickLocalizedText('当前会话', 'Current conversation') : pickLocalizedText('新对话', 'New Chat')
    }
    return title
  }

  private getTotalSize(): number {
    let total = 0
    for (let i = 0; i < this.files.length; i++) {
      total += this.files[i].size
    }
    return total
  }

  // 行号槽宽度跟着最大行号走，位数变了也不会挤到代码
  private getGutterWidth(): number {
    const digits = Math.max(2, this.getDisplayedLineCount().toString().length)
    return 18 + digits * 8
  }

  private getSurfaceColor(): string {
    return getAppUiState().themeSurface
  }

  private getDividerColor(): string {
    return getAppUiState().themeDivider
  }

  private getSoftAccentColor(): string {
    return withColorAlpha(this.themePrimary, this.isDarkMode ? '24' : '12')
  }

  private isRowSelected(row: WorkspaceExplorerRow): boolean {
    return !row.isDirectory && this.selectedPath === row.path
  }

  // 与消息附件、知识库使用同一套 Material 文件类型图标。
  @Builder
  private FileTypeIcon(path: string, size: number) {
    FileIcon({ fileName: path, iconSize: size })
  }

  @Builder
  private IconButton(icon: Resource, label: ResourceStr, action: () => void) {
    InteractiveMaterialButton({
      surfaceWidth: 36, surfaceHeight: 36, buttonType: ButtonType.Circle,
      accessibilityLabel: label, applyShadow: true, onActivate: action
    }) {
      SymbolGlyph(icon)
        .fontSize(18)
        .fontColor([$r('app.color.text_primary')])
    }
  }

  private toggleFullAccess(): void {
    try {
      const enabled = !this.workspaceService.hasFullAccess(this.sessionId)
      this.workspaceService.setFullAccess(this.sessionId, enabled)
      this.fullAccess = enabled
      showToast(this.getUIContext(), enabled ?
        pickLocalizedText('已开启本工作区的联网权限', 'Network Access turned on for this workspace') :
        pickLocalizedText('已关闭本工作区的联网权限', 'Network Access turned off for this workspace'))
    } catch (error) {
      showToast(this.getUIContext(), this.stringifyError(error))
    }
  }

  @Builder
  private FullAccessButton() {
    InteractiveMaterialButton({
      surfaceWidth: 106,
      surfaceHeight: 36, buttonType: ButtonType.Capsule, applyShadow: true,
      isEnabled: this.sessionId.trim() !== '' && this.workspaceService.isReady(),
      activeState: this.fullAccess,
      materialColor: this.fullAccess ? withColorAlpha(this.themePrimary, '40') : Color.Transparent,
      accessibilityLabel: this.fullAccess ? pickLocalizedText('联网权限，已开启', 'Network Access, on') :
        pickLocalizedText('联网权限，已关闭', 'Network Access, off'),
      onActivate: (): void => this.toggleFullAccess()
    }) {
      Row({ space: 4 }) {
        SymbolGlyph(this.fullAccess ? $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.circle'))
          .fontSize(16)
          .fontColor([this.fullAccess ? this.themePrimary : $r('app.color.text_secondary')])
        Text(pickLocalizedText('联网权限', 'Network'))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.fullAccess ? this.themePrimary : $r('app.color.text_primary'))
          .maxLines(1)
      }
    }
  }

  @Builder
  private CreateWorkspaceItemDialog() {
    CreateWorkspaceItemDialogView({
      itemKind: this.createItemKind,
      itemDirectory: this.createItemDirectory,
      themePrimary: this.themePrimary,
      onCancel: (): void => {
        this.closeCreateItemDialog()
      },
      onConfirm: (name: string): void => {
        this.createWorkspaceItem(name)
      }
    })
  }

  @Builder
  private WorkspaceDirectoryContextMenu(directory: string) {
    Menu() {
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.paperclip')),
        content: pickLocalizedText('上传文件', 'Upload files')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => {
          this.chooseWorkspaceFiles(directory)
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.doc')),
        content: pickLocalizedText('新建文件', 'New file')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => {
          this.openCreateItemDialog(directory, 'file')
        })
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.folder')),
        content: pickLocalizedText('新建文件夹', 'New folder')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => {
          this.openCreateItemDialog(directory, 'directory')
        })
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  @Builder
  private WorkspaceItemContextMenu(row: WorkspaceExplorerRow) {
    Menu() {
      if (row.isDirectory) {
        MenuItem({
          symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.paperclip')),
          content: pickLocalizedText('上传到此文件夹', 'Upload to this folder')
        })
          .contentFont(APP_MENU_ITEM_FONT)
          .onClick((): void => {
            this.chooseWorkspaceFiles(row.path)
          })
        MenuItem({
          symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.doc')),
          content: pickLocalizedText('在此新建文件', 'New file here')
        })
          .contentFont(APP_MENU_ITEM_FONT)
          .onClick((): void => {
            this.openCreateItemDialog(row.path, 'file')
          })
        MenuItem({
          symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.folder')),
          content: pickLocalizedText('在此新建文件夹', 'New folder here')
        })
          .contentFont(APP_MENU_ITEM_FONT)
          .onClick((): void => {
            this.openCreateItemDialog(row.path, 'directory')
          })
      } else {
        MenuItem({
          symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.square_and_arrow_down')),
          content: pickLocalizedText('保存到本地', 'Save to device')
        })
          .contentFont(APP_MENU_ITEM_FONT)
          .onClick((): void => {
            this.requestSaveWorkspaceFileToLocal(row.path)
          })
        if (row.path.toLowerCase().endsWith('.py')) {
          MenuItem({
            symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.play_fill')),
            content: pickLocalizedText('在终端中运行', 'Run in terminal')
          })
            .contentFont(APP_MENU_ITEM_FONT)
            .onClick((): void => {
              const escaped = row.path.includes(' ') ? `"${row.path}"` : row.path
              this.runManualTerminalCommand(`python3 ${escaped}`)
            })
        }
      }
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.trash'), $r('app.color.status_error')),
        content: $r('app.string.delete')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .contentFontColor($r('app.color.status_error'))
        .onClick((): void => {
          this.requestDeleteWorkspaceItem(row)
        })
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  @Builder
  private TopBar() {
    Row({ space: 8 }) {
      this.IconButton(
        this.embeddedInSidePane ? $r('sys.symbol.xmark') : $r('sys.symbol.chevron_left'),
        this.embeddedInSidePane ? pickLocalizedText('关闭工作区', 'Close workspace') : $r('app.string.action_back'),
        (): void => {
          this.requestClosePage()
        }
      )

      Column({ space: 1 }) {
        Text(pickLocalizedText('工作区', 'Workspace'))
          .width('100%')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(this.getDisplaySessionTitle())
          .width('100%')
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (this.isWideLayout()) {
        InteractiveMaterialButton({
          surfaceWidth: 88,
          surfaceHeight: 36,
          buttonType: ButtonType.Capsule,
          applyShadow: true,
          activeState: this.showWideTerminalPanel,
          materialColor: this.showWideTerminalPanel ? withColorAlpha(this.themePrimary, '40') : Color.Transparent,
          accessibilityLabel: pickLocalizedText('切换虚拟终端面板', 'Toggle virtual terminal'),
          onActivate: (): void => {
            this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => {
              this.showWideTerminalPanel = !this.showWideTerminalPanel
            })
          }
        }) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.code_square'))
              .fontSize(15)
              .fontColor([this.showWideTerminalPanel ? this.themePrimary : $r('app.color.text_secondary')])
            Text(pickLocalizedText('终端', 'Terminal'))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.showWideTerminalPanel ? this.themePrimary : $r('app.color.text_primary'))
          }
        }
      }
      this.FullAccessButton()
      this.IconButton($r('sys.symbol.arrow_clockwise'), $r('app.string.tools_center_refresh'), (): void => {
        this.requestRefreshWorkspace()
      })
    }
    .width('100%')
    .height(52)
    .padding({ left: 8, right: 12 })
    .alignItems(VerticalAlign.Center)
  }

  private runManualTerminalCommand(rawCommand?: string): void {
    const cmd = (rawCommand !== undefined ? rawCommand : this.getEffectiveTerminalCommand()).trim()
    if (cmd === '' || this.isRunningTerminal || this.sessionId.trim() === '') {
      return
    }
    if (rawCommand === undefined) {
      this.terminalCommandInput = ''
      this.terminalPreviewText = ''
      this.terminalPreviewOffset = 0
    }
    if (!this.isWideLayout()) {
      this.activeTab = 'terminal'
    } else {
      this.showWideTerminalPanel = true
    }
    if (cmd === 'clear') {
      getWorkspaceTerminalService().clearSessionRecords(this.sessionId)
      this.loadWorkspace(false)
      return
    }
    this.performManualTerminalCommand(cmd).catch((err: Object): void => {
      showToast(this.getUIContext(), this.stringifyError(err))
    })
  }

  private async performManualTerminalCommand(cmd: string): Promise<void> {
    this.isRunningTerminal = true
    try {
      await this.workspaceService.runSessionExclusive(this.sessionId, async (): Promise<void> => {
        this.workspaceService.assertSessionWritable(this.sessionId)
        const options = new WorkspaceTerminalExecutionOptions()
        options.sessionId = this.sessionId
        options.command = cmd
        options.actor = 'user'
        await getWorkspaceTerminalService().executeCommand(options)
      })
      this.loadWorkspace(false)
      setTimeout((): void => {
        try {
          this.terminalScroller.scrollEdge(Edge.Bottom)
        } catch (_err) {
        }
      }, 60)
    } finally {
      this.isRunningTerminal = false
    }
  }

  private formatPromptCwd(rawCwd: string): string {
    const trimmed = rawCwd.trim()
    if (trimmed === '' || trimmed === '/workspace') {
      return '~'
    }
    const mapped = trimmed.startsWith('/workspace/')
      ? `~/${trimmed.substring('/workspace/'.length)}`
      : trimmed
    if (mapped.length <= 20) {
      return mapped
    }
    const lastSlash = mapped.lastIndexOf('/')
    if (lastSlash > 0) {
      const prefix = mapped.startsWith('~/') ? '~/' : '/'
      return `${prefix}…/${mapped.substring(lastSlash + 1)}`
    }
    return `…${mapped.substring(mapped.length - 18)}`
  }

  private navigateTerminalHistory(direction: -1 | 1): void {
    if (this.commandHistory.length === 0 || this.isRunningTerminal) {
      return
    }
    if (direction === -1) {
      if (this.historyCursor === -1) {
        this.historyDraftInput = this.getEffectiveTerminalCommand()
        this.historyCursor = this.commandHistory.length - 1
      } else if (this.historyCursor > 0) {
        this.historyCursor--
      }
      this.terminalCommandInput = this.commandHistory[this.historyCursor]
    } else {
      if (this.historyCursor === -1) {
        return
      }
      if (this.historyCursor < this.commandHistory.length - 1) {
        this.historyCursor++
        this.terminalCommandInput = this.commandHistory[this.historyCursor]
      } else {
        this.historyCursor = -1
        this.terminalCommandInput = this.historyDraftInput
      }
    }
    this.terminalPreviewText = ''
    this.terminalPreviewOffset = this.terminalCommandInput.length
  }

  private isRunnableScriptFile(path: string): boolean {
    const lower = path.toLowerCase()
    return lower.endsWith('.py') || lower.endsWith('.sh') || lower.endsWith('.bash') ||
      lower.endsWith('.js') || lower.endsWith('.cjs')
  }

  private runSelectedScriptFile(): void {
    if (this.selectedPath === '' || !this.isRunnableScriptFile(this.selectedPath) || this.isRunningTerminal) {
      return
    }
    this.confirmDiscardUnsavedChanges((): void => {
      const absTarget = `/workspace/${this.selectedPath}`
      const escaped = absTarget.includes(' ') ? `"${absTarget}"` : absTarget
      const lower = this.selectedPath.toLowerCase()
      if (lower.endsWith('.sh') || lower.endsWith('.bash')) {
        this.runManualTerminalCommand(`bash ${escaped}`)
      } else if (lower.endsWith('.js') || lower.endsWith('.cjs')) {
        this.runManualTerminalCommand(`node ${escaped}`)
      } else {
        this.runManualTerminalCommand(`python3 ${escaped}`)
      }
    })
  }

  private toggleTerminalRecordDiff(recordId: string, path: string): void {
    const key = `${recordId}:${path}`
    if (this.expandedRecordDiffKeys.includes(key)) {
      this.expandedRecordDiffKeys = this.expandedRecordDiffKeys.filter((k: string): boolean => k !== key)
    } else {
      this.expandedRecordDiffKeys = this.expandedRecordDiffKeys.concat([key])
    }
  }

  private isTerminalRecordDiffExpanded(recordId: string, path: string): boolean {
    return this.expandedRecordDiffKeys.includes(`${recordId}:${path}`)
  }

  private openFileFromTerminal(path: string): void {
    if (this.findFile(path) === null) {
      showToast(this.getUIContext(), pickLocalizedText('该文件当前已不存在于工作区', 'File no longer exists in workspace'))
      return
    }
    if (!this.isWideLayout()) {
      this.activeTab = 'files'
    }
    this.openFile(path)
  }

  private copyTerminalText(text: string): void {
    if (text.trim() === '') {
      return
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)
      pasteboard.getSystemPasteboard().setData(data)
      showToast(this.getUIContext(), $r('app.string.copy_success'))
    } catch (_err) {
    }
  }

  private handleModeSegmentSelect(index: number): void {
    const nextTab = index === 1 ? 'terminal' : 'files'
    if (nextTab === this.activeTab) {
      return
    }
    if (!this.hasUnsavedChanges()) {
      this.activeTab = nextTab
      return
    }
    this.getUIContext().showAlertDialog({
      systemMaterial: createAppImmersiveMaterial(),
      title: pickLocalizedText('放弃未保存的修改？', 'Discard unsaved changes?'),
      message: pickLocalizedText(
        '当前文件有尚未保存的更改，离开后这些修改将丢失。',
        'You have unsaved changes in this file. Leaving will discard them.'),
      primaryButton: {
        value: pickLocalizedText('继续编辑', 'Keep editing'),
        action: (): void => {
          this.segmentSyncTick += 1
        }
      },
      secondaryButton: {
        value: pickLocalizedText('放弃修改', 'Discard'),
        fontColor: Color.Red,
        action: (): void => {
          this.cancelEditMode()
          this.activeTab = nextTab
        }
      }
    })
  }

  @Builder
  private NarrowModeSwitcher() {
    Column() {
      ForEach([this.segmentSyncTick], (tick: number) => {
        ImmersiveSegmentButton({
          items: this.modeSegmentItems,
          selectedIndex: this.activeTab === 'terminal' ? 1 : 0,
          allowMaterial: getAppUiState().visualEffectsMode !== VisualEffectsMode.MANUSCRIPT,
          selectedFontWeight: FontWeight.Bold,
          onSelectIndex: (index: number): void => {
            this.handleModeSegmentSelect(index)
          }
        })
          .width('100%')
      }, (tick: number): string => `${tick}`)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 10 })
  }

  @Builder
  private ExplorerHeader() {
    Row() {
      Text(pickLocalizedText('资源管理器', 'Explorer'))
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .letterSpacing(0.8)
        .fontColor($r('app.color.text_tertiary'))

      Blank().layoutWeight(1)

      Text(`${this.files.length} / ${this.directories.length} · ${formatWorkspaceFileSize(this.getTotalSize())}`)
        .fontSize(10)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .height(28)
    .padding({ left: 14, right: 14 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private FilterField() {
    Row({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.magnifyingglass'))
        .fontSize(13)
        .fontColor([$r('app.color.text_tertiary')])

      TextInput({ text: this.filterText, placeholder: pickLocalizedText('过滤文件', 'Filter files') })
        .layoutWeight(1)
        .height(32)
        .padding(0)
        .borderRadius(0)
        .backgroundColor(Color.Transparent)
        .fontSize(12)
        .placeholderFont({ size: 12 })
        .placeholderColor($r('app.color.text_tertiary'))
        .caretColor(this.themePrimary)
        .onChange((value: string): void => {
          this.filterText = value
        })

      if (this.filterText !== '') {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(12)
          .fontColor([$r('app.color.text_tertiary')])
          .onClick((): void => {
            this.filterText = ''
          })
      }
    }
    .width('calc(100% - 24vp)')
    .height(34)
    .padding({ left: 10, right: 10 })
    .borderRadius(9)
    .backgroundColor(this.getSurfaceColor())
    .border({ width: 0.5, color: this.getDividerColor() })
    .margin({ left: 12, right: 12, bottom: 8 })
  }

  @Builder
  private ExplorerRowView(row: WorkspaceExplorerRow) {
    Row({ space: 6 }) {
      if (row.isDirectory) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(11)
          .fontColor([$r('app.color.text_tertiary')])
          .rotate({ angle: row.expanded ? 90 : 0 })
          .animation({ duration: 180, curve: Curve.EaseOut })

        SymbolGlyph(row.expanded ? $r('sys.symbol.folder') : $r('sys.symbol.folder_fill'))
          .fontSize(14)
          .fontColor([this.themePrimary])
      } else {
        // 文件行左侧留出与目录箭头等宽的位置，同级的名字才对得齐
        Row().width(11)

        this.FileTypeIcon(row.path, 16)
      }

      Column({ space: 1 }) {
        Text(row.name)
          .width('100%')
          .fontFamily(row.isDirectory ? '' : 'monospace')
          .fontSize(12.5)
          .fontWeight(row.isDirectory || this.isRowSelected(row) ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.isRowSelected(row) ? this.themePrimary : $r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        if (!row.isDirectory && this.filterText.trim() !== '') {
          Text(describeWorkspaceDirectory(row.parentPath))
            .width('100%')
            .fontSize(10)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (row.isDirectory) {
        Text(`${row.fileCount}`)
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
      } else {
        Text(formatWorkspaceFileSize(row.size))
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
      }
    }
    .width('100%')
    .height(!row.isDirectory && this.filterText.trim() !== '' ? 40 : 32)
    .padding({ left: 12 + row.depth * EXPLORER_INDENT_VP, right: 12 })
    .borderRadius(8)
    .alignItems(VerticalAlign.Center)
    .stateStyles({
      normal: {
        .backgroundColor(this.isRowSelected(row) ? this.getSoftAccentColor() : Color.Transparent)
      },
      pressed: {
        .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '1F' : '12'))
      }
    })
    .onClick((): void => {
      if (row.isDirectory) {
        this.toggleDirectory(row.path)
        return
      }
      this.openFile(row.path)
    })
    .bindContextMenu(this.WorkspaceItemContextMenu(row), ResponseType.LongPress, getAppMenuOptions())
  }

  @Builder
  private EmptyState(icon: Resource, title: ResourceStr, description: ResourceStr) {
    Column({ space: 10 }) {
      Column() {
        SymbolGlyph(icon)
          .fontSize(28)
          .fontColor([this.themePrimary])
      }
      .width(60)
      .height(60)
      .borderRadius(18)
      .backgroundColor(this.getSoftAccentColor())
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .textAlign(TextAlign.Center)

      if (description !== '') {
        Text(description)
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 28, right: 28, bottom: 32 })
  }

  @Builder
  private ExplorerPane() {
    Column() {
      this.ExplorerHeader()

      if (this.files.length > 0 || this.directories.length > 0 || this.filterText !== '') {
        this.FilterField()
      }

      if (this.sessionId.trim() === '') {
        this.EmptyState(
          $r('sys.symbol.ellipsis_message'),
          pickLocalizedText('暂无活动会话', 'No active conversation'),
          pickLocalizedText('请先打开一个会话，再查看对应工作区。',
            'Open a conversation first to view its workspace.')
        )
      } else if (this.isLoading) {
        Column({ space: 10 }) {
          LoadingProgress()
            .width(26)
            .height(26)
            .color(this.themePrimary)
          Text(pickLocalizedText('正在读取工作区...', 'Loading workspace...'))
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else if (this.loadError !== '') {
        this.EmptyState(
          $r('sys.symbol.exclamationmark_triangle'),
          pickLocalizedText('工作区读取失败', 'Unable to load workspace'),
          this.loadError
        )
      } else if (this.files.length === 0 && this.directories.length === 0) {
        this.EmptyState(
          $r('sys.symbol.folder'),
          pickLocalizedText('工作区暂无文件', 'Workspace is empty'),
          pickLocalizedText('可存放 PDF、图片及任意格式文件，供模型调用工具读取。长按空白处上传或新建。',
            'Store PDFs, images or any file for model tools. Long-press to upload or create.')
        )
      } else if (this.getExplorerRows().length === 0) {
        this.EmptyState(
          $r('sys.symbol.magnifyingglass'),
          pickLocalizedText('没有匹配的文件', 'No matching files'),
          pickLocalizedText('换个关键词再试试。', 'Try a different keyword.')
        )
      } else {
        List({ space: 2 }) {
          ForEach(this.getExplorerRows(), (row: WorkspaceExplorerRow) => {
            ListItem() {
              this.ExplorerRowView(row)
            }
            .focusable(true)
            .selectable(false)
          }, (row: WorkspaceExplorerRow): string => `${row.key}:${row.expanded}:${this.selectedPath === row.path}`)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 6, right: 6 })
        .contentEndOffset(this.bottomInsetVp + 12)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .cachedCount(8)
      }
    }
    .width('100%')
    .height('100%')
    .bindContextMenu(this.WorkspaceDirectoryContextMenu(''), ResponseType.LongPress, getAppMenuOptions())
  }

  private buildSelectedFileMetaSubtitle(): string {
    const parts: string[] = []
    if (this.selectedPath.includes('/')) {
      parts.push(this.selectedPath)
    }
    if (this.previewKind === 'text') {
      parts.push(pickLocalizedText(`${this.getDisplayedLineCount()} 行`, `${this.getDisplayedLineCount()} lines`))
    } else {
      const ext = getWorkspaceFileExtension(this.selectedPath).toUpperCase()
      if (ext !== '') {
        parts.push(ext)
      }
    }
    parts.push(formatWorkspaceFileSize(this.getSelectedFileSize()))
    if (!this.isEditing && this.isWideLayout()) {
      parts.push(formatWorkspaceModifiedAt(this.getSelectedFileModifiedAt()))
    }
    if (this.previewKind === 'text' && this.previewError === '') {
      parts.push('UTF-8')
    }
    return parts.join(' · ')
  }

  @Builder
  private EditorHeader() {
    Column({ space: 6 }) {
      // 第一行仅承载返回按钮 + 文件图标 + 完整文件名与路径元数据，右侧不放操作按钮，避免长文件名被挤压或光感背板遮挡
      Row({ space: 10 }) {
        if (!this.isWideLayout()) {
          this.IconButton($r('sys.symbol.chevron_left'), $r('app.string.action_back'), (): void => {
            this.requestCloseFile()
          })
        }

        this.FileTypeIcon(this.selectedPath, 18)

        Column({ space: 2 }) {
          Text(getWorkspaceFileName(this.selectedPath))
            .width('100%')
            .fontFamily('monospace')
            .fontSize(14.5)
            .lineHeight(19)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(2)
            .wordBreak(WordBreak.BREAK_ALL)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(this.buildSelectedFileMetaSubtitle())
            .width('100%')
            .fontFamily('monospace')
            .fontSize(10.5)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .constraintSize({ minWidth: 0 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .constraintSize({ minHeight: 46 })
      .padding({ left: this.isWideLayout() ? 16 : 10, right: 14, top: 8 })
      .alignItems(VerticalAlign.Center)

      // 第二行独立工具栏：左侧显示状态/视图开关，右侧放置沉浸光感操作按钮（运行、编辑、复制、保存到本地）
      Row({ space: 8 }) {
        if (this.previewKind === 'text' && this.previewError === '') {
          WorkspaceCompactIconButton({
            icon: $r('sys.symbol.return_down_left'),
            label: pickLocalizedText('换行显示', 'Word wrap'),
            active: this.wrapLines,
            themePrimary: this.themePrimary,
            isDarkMode: this.isDarkMode,
            onActivate: (): void => { this.toggleWrapLines() }
          })

          WorkspaceCompactIconButton({
            icon: $r('sys.symbol.list_number'),
            label: pickLocalizedText('行数显示', 'Line numbers'),
            active: this.showLineNumbers,
            themePrimary: this.themePrimary,
            isDarkMode: this.isDarkMode,
            onActivate: (): void => { this.toggleShowLineNumbers() }
          })

          if (this.hasUnsavedChanges()) {
            Text(pickLocalizedText('未保存', 'Unsaved'))
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)
              .padding({ left: 7, right: 7, top: 3, bottom: 3 })
              .borderRadius(8)
              .backgroundColor(this.getSoftAccentColor())
              .maxLines(1)
          }
        }

        Blank().layoutWeight(1)

        if (this.previewKind === 'text' && this.previewError === '' && this.isEditing) {
          WorkspaceCompactIconButton({
            icon: $r('sys.symbol.xmark'),
            label: $r('app.string.cancel'),
            themePrimary: this.themePrimary,
            isDarkMode: this.isDarkMode,
            onActivate: (): void => { this.requestCancelEditMode() }
          })

          InteractiveMaterialButton({
            surfaceWidth: 78,
            surfaceHeight: 34,
            buttonType: ButtonType.Capsule,
            applyShadow: true,
            isEnabled: this.hasUnsavedChanges() && !this.isSaving,
            activeState: this.hasUnsavedChanges() && !this.isSaving,
            materialColor: this.hasUnsavedChanges() && !this.isSaving
              ? withColorAlpha(this.themePrimary, this.isDarkMode ? '48' : '38')
              : Color.Transparent,
            accessibilityLabel: pickLocalizedText('保存文件', 'Save file'),
            onActivate: (): void => {
              this.saveEditingFile(false)
            }
          }) {
            if (this.isSaving) {
              LoadingProgress()
                .width(15)
                .height(15)
                .color(this.themePrimary)
            } else {
              Row({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.checkmark'))
                  .fontSize(14)
                  .fontColor([this.hasUnsavedChanges() ? this.themePrimary : $r('app.color.text_tertiary')])
                Text(pickLocalizedText('保存', 'Save'))
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.hasUnsavedChanges() ? this.themePrimary : $r('app.color.text_tertiary'))
              }
            }
          }
        } else {
          if (this.previewKind === 'text' && this.previewError === '' &&
            this.isRunnableScriptFile(this.selectedPath)) {
            InteractiveMaterialButton({
              surfaceWidth: 78,
              surfaceHeight: 34,
              buttonType: ButtonType.Capsule,
              applyShadow: true,
              isEnabled: !this.isRunningTerminal,
              materialColor: withColorAlpha(this.themePrimary, this.isDarkMode ? '44' : '34'),
              accessibilityLabel: pickLocalizedText('运行脚本文件', 'Run script file'),
              onActivate: (): void => {
                this.runSelectedScriptFile()
              }
            }) {
              Row({ space: 4 }) {
                if (this.isRunningTerminal) {
                  LoadingProgress()
                    .width(14)
                    .height(14)
                    .color(this.themePrimary)
                } else {
                  SymbolGlyph($r('sys.symbol.play_fill'))
                    .fontSize(13)
                    .fontColor([this.themePrimary])
                }
                Text(pickLocalizedText('运行', 'Run'))
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.themePrimary)
              }
            }
          }

          if (this.previewKind === 'text' && this.previewError === '') {
            WorkspaceCompactIconButton({
              icon: $r('sys.symbol.square_and_pencil'),
              label: pickLocalizedText('编辑', 'Edit'),
              themePrimary: this.themePrimary,
              isDarkMode: this.isDarkMode,
              onActivate: (): void => { this.enterEditMode() }
            })

            WorkspaceCompactIconButton({
              icon: $r('sys.symbol.checkmark_square_on_square'),
              label: $r('app.string.copy'),
              themePrimary: this.themePrimary,
              isDarkMode: this.isDarkMode,
              onActivate: (): void => { this.copyPreviewContent() }
            })
          }

          if (this.previewError === '') {
            WorkspaceCompactIconButton({
              icon: $r('sys.symbol.square_and_arrow_down'),
              label: pickLocalizedText('保存到本地', 'Save to device'),
              themePrimary: this.themePrimary,
              isDarkMode: this.isDarkMode,
              onActivate: (): void => { this.requestSaveWorkspaceFileToLocal(this.selectedPath) }
            })
          }
        }
      }
      .width('100%')
      .height(42)
      .padding({ left: this.isWideLayout() ? 16 : 12, right: 12, bottom: 4 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
  }

  @Builder
  private CodeLineRow(line: WorkspaceCodeLine, wrapped: boolean) {
    Row() {
      if (this.showLineNumbers) {
        Text(`${line.lineNumber}`)
          .width(this.getGutterWidth())
          .fontFamily('monospace')
          .fontSize(CODE_FONT_SIZE)
          .lineHeight(CODE_LINE_HEIGHT)
          .fontColor($r('app.color.text_tertiary'))
          .textAlign(TextAlign.End)
          .padding({ left: 6, right: 10 })
      }

      if (wrapped) {
        Text(line.text === '' ? ' ' : line.text)
          .layoutWeight(1)
          .fontFamily('monospace')
          .fontSize(CODE_FONT_SIZE)
          .lineHeight(CODE_LINE_HEIGHT)
          .fontColor($r('app.color.text_primary'))
          .wordBreak(WordBreak.BREAK_ALL)
          .padding({ left: this.showLineNumbers ? 10 : 14, right: 14 })
          .border(this.showLineNumbers ? {
            width: { left: 0.5 },
            color: this.getDividerColor()
          } : { width: 0 })
      } else {
        Text(line.text === '' ? ' ' : line.text)
          .layoutWeight(1)
          .fontFamily('monospace')
          .fontSize(CODE_FONT_SIZE)
          .lineHeight(CODE_LINE_HEIGHT)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .padding({ left: this.showLineNumbers ? 10 : 14, right: 14 })
          .border(this.showLineNumbers ? {
            width: { left: 0.5 },
            color: this.getDividerColor()
          } : { width: 0 })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  private CodeTextViewer() {
    Column() {
      if (this.isEditing) {
        if (this.wrapLines) {
          Scroll() {
            Column() {
              TextArea({
                text: this.editingContent,
                placeholder: pickLocalizedText('输入 UTF-8 代码内容...', 'Enter UTF-8 code...')
              })
                .width('100%')
                .constraintSize({ minHeight: this.getEditorMinHeight() })
                .fontFamily('monospace')
                .fontSize(CODE_FONT_SIZE)
                .lineHeight(CODE_LINE_HEIGHT)
                .fontColor($r('app.color.text_primary'))
                .placeholderColor($r('app.color.text_tertiary'))
                .caretColor(this.themePrimary)
                .backgroundColor(Color.Transparent)
                .borderRadius(0)
                .textAlign(TextAlign.Start)
                .wordBreak(WordBreak.BREAK_ALL)
                .padding({ left: 14, right: 14, top: 0, bottom: 0 })
                .onChange((value: string, previewText?: PreviewText): void => {
                  this.onEditingContentChanged(value, previewText)
                })
            }
            .width('100%')
            .padding({ top: 4, bottom: this.bottomInsetVp + 16 })
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
          .edgeEffect(EdgeEffect.Spring)
          .align(Alignment.TopStart)
        } else {
          Scroll() {
            Scroll() {
              Column() {
                TextArea({
                  text: this.editingContent,
                  placeholder: pickLocalizedText('输入 UTF-8 代码内容...', 'Enter UTF-8 code...')
                })
                  .width('100%')
                  .constraintSize({ minHeight: this.getEditorMinHeight() })
                  .fontFamily('monospace')
                  .fontSize(CODE_FONT_SIZE)
                  .lineHeight(CODE_LINE_HEIGHT)
                  .fontColor($r('app.color.text_primary'))
                  .placeholderColor($r('app.color.text_tertiary'))
                  .caretColor(this.themePrimary)
                  .backgroundColor(Color.Transparent)
                  .borderRadius(0)
                  .textAlign(TextAlign.Start)
                  .padding({ left: 14, right: 14, top: 0, bottom: 0 })
                  .onChange((value: string, previewText?: PreviewText): void => {
                    this.onEditingContentChanged(value, previewText)
                  })
              }
              .width(this.getEditingUnwrappedWidth())
              .constraintSize({ minWidth: '100%' })
              .padding({ top: 4, bottom: this.bottomInsetVp + 16 })
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Auto)
            .edgeEffect(EdgeEffect.Spring)
            .align(Alignment.TopStart)
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
          .edgeEffect(EdgeEffect.Spring)
          .align(Alignment.TopStart)
        }
      } else if (this.wrapLines) {
        List() {
          LazyForEach(this.codeLineDataSource, (line: WorkspaceCodeLine) => {
            ListItem() {
              this.CodeLineRow(line, true)
            }
            .focusable(false)
            .selectable(false)
          }, (line: WorkspaceCodeLine): string =>
            `${this.previewRenderKey}:w:${this.showLineNumbers ? 1 : 0}:${line.lineNumber}`)
        }
        .width('100%')
        .layoutWeight(1)
        .contentStartOffset(4)
        .contentEndOffset(this.bottomInsetVp + 16)
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring)
        .cachedCount(24)
      } else {
        Scroll() {
          List() {
            LazyForEach(this.codeLineDataSource, (line: WorkspaceCodeLine) => {
              ListItem() {
                this.CodeLineRow(line, false)
              }
              .focusable(false)
              .selectable(false)
            }, (line: WorkspaceCodeLine): string =>
              `${this.previewRenderKey}:nw:${this.showLineNumbers ? 1 : 0}:${line.lineNumber}`)
          }
          .width(this.getUnwrappedRowWidth())
          .constraintSize({ minWidth: '100%' })
          .height('100%')
          .contentStartOffset(4)
          .contentEndOffset(this.bottomInsetVp + 16)
          .scrollBar(BarState.Auto)
          .edgeEffect(EdgeEffect.Spring)
          .cachedCount(24)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring)
        .align(Alignment.TopStart)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .onAreaChange((_oldArea: Area, newArea: Area): void => {
      const width = Number(newArea.width)
      if (width > 0 && Math.abs(width - this.editorViewportWidth) > 0.5) {
        this.editorViewportWidth = width
      }
      const height = Number(newArea.height)
      if (height > 0 && Math.abs(height - this.editorViewportHeight) > 0.5) {
        this.editorViewportHeight = height
      }
    })
  }

  @Builder
  private EditorPane() {
    Column() {
      if (this.selectedPath === '') {
        this.EmptyState(
          $r('sys.symbol.doc_text'),
          pickLocalizedText('未打开文件', 'No file open'),
          pickLocalizedText('在左侧选择一个文件查看内容。', 'Pick a file on the left to read it.')
        )
      } else {
        this.EditorHeader()

        Divider()
          .strokeWidth(0.5)
          .color(this.getDividerColor())

        if (this.previewError !== '') {
          this.EmptyState(
            $r('sys.symbol.exclamationmark_triangle'),
            pickLocalizedText('无法读取文件', 'Unable to read file'),
            this.previewError
          )
        } else if (this.previewKind === 'image') {
          Image(`file://${this.previewFilePath}`)
            .width('100%')
            .layoutWeight(1)
            .objectFit(ImageFit.Contain)
            .draggable(false)
            .onError(() => {
              this.previewError = pickLocalizedText('图片预览失败，原文件仍保留在工作区',
                'Image preview failed; the original file remains in the workspace')
            })
        } else if (this.previewKind === 'pdf') {
          Stack() {
            PdfView({
              controller: this.pdfPreviewController,
              pageLayout: pdfService.PageLayout.LAYOUT_SINGLE,
              isContinuous: true,
              showScroll: true,
              pageFit: pdfService.PageFit.FIT_WIDTH
            })
              .width('100%')
              .height('100%')
            if (this.previewLoading) {
              LoadingProgress().width(28).height(28).color(this.themePrimary)
            }
          }
          .width('100%')
          .layoutWeight(1)
        } else if (this.previewKind === 'binary') {
          this.EmptyState($r('sys.symbol.doc'),
            pickLocalizedText('文件已按原始格式保存', 'Original file preserved'),
            pickLocalizedText('此格式不提供文本预览。模型可通过 Python 或已开启的相应工具读取和处理此文件。',
              'No text preview for this format. Model tools can read and process the original file.'))
        } else {
          this.CodeTextViewer()
        }
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private TerminalQuickChip(label: string, commandText: string, executeDirectly: boolean = false) {
    Text(label)
      .fontFamily('monospace')
      .fontSize(11)
      .fontColor($r('app.color.text_secondary'))
      .padding({ left: 9, right: 9, top: 4, bottom: 4 })
      .borderRadius(7)
      .backgroundColor(this.getSurfaceColor())
      .border({ width: 0.5, color: this.getDividerColor() })
      .onClick((): void => {
        if (executeDirectly) {
          this.runManualTerminalCommand(commandText)
        } else {
          this.terminalCommandInput = commandText
          this.terminalPreviewText = ''
          this.terminalPreviewOffset = commandText.length
        }
      })
  }

  @Builder
  private TerminalRecordCard(record: WorkspaceTerminalRecord) {
    Column({ space: 6 }) {
      // Meta row: Actor badge + cwd + duration + exit code + copy
      Row({ space: 6 }) {
        Text(record.actor === 'user'
          ? pickLocalizedText('手动', 'User')
          : pickLocalizedText('AI', 'AI'))
          .fontSize(9.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(record.actor === 'user' ? $r('app.color.text_secondary') : this.themePrimary)
          .padding({ left: 5, right: 5, top: 1.5, bottom: 1.5 })
          .borderRadius(5)
          .backgroundColor(record.actor === 'user' ? this.getDividerColor() : this.getSoftAccentColor())

        Text(record.cwd)
          .fontFamily('monospace')
          .fontSize(10.5)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        if (record.durationMs > 0) {
          Text(record.durationMs >= 1000 ? `${(record.durationMs / 1000).toFixed(1)}s` : `${record.durationMs}ms`)
            .fontFamily('monospace')
            .fontSize(10)
            .fontColor($r('app.color.text_tertiary'))
        }

        Text(record.exitCode === 0 ? 'Exit 0' : `Exit ${record.exitCode}`)
          .fontFamily('monospace')
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(record.exitCode === 0
            ? (this.isDarkMode ? '#4ADE80' : '#15803D')
            : (this.isDarkMode ? '#F87171' : '#B91C1C'))
          .padding({ left: 6, right: 6, top: 1.5, bottom: 1.5 })
          .borderRadius(5)
          .backgroundColor(record.exitCode === 0
            ? (this.isDarkMode ? 'rgba(74, 222, 128, 0.16)' : 'rgba(21, 128, 61, 0.10)')
            : (this.isDarkMode ? 'rgba(248, 113, 113, 0.16)' : 'rgba(185, 28, 28, 0.10)'))

        SymbolGlyph($r('sys.symbol.checkmark_square_on_square'))
          .fontSize(13)
          .fontColor([$r('app.color.text_tertiary')])
          .onClick((): void => {
            const combined = `$ ${record.command}\n${record.stdout}${record.stderr}`.trim()
            this.copyTerminalText(combined)
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // Command
      Text(`$ ${record.command}`)
        .width('100%')
        .fontFamily('monospace')
        .fontSize(12)
        .lineHeight(17.5)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))

      // Output
      if (record.stdout.trim() !== '' || record.stderr.trim() !== '' || record.warnings.length > 0) {
        Divider().strokeWidth(0.5).color(this.getDividerColor())

        Column({ space: 4 }) {
          if (record.stdout.trim() !== '') {
            Text(record.stdout.trimEnd())
              .width('100%')
              .fontFamily('monospace')
              .fontSize(11.5)
              .lineHeight(17)
              .fontColor($r('app.color.text_secondary'))
          }
          if (record.stderr.trim() !== '') {
            Text(record.stderr.trimEnd())
              .width('100%')
              .fontFamily('monospace')
              .fontSize(11.5)
              .lineHeight(17)
              .fontColor($r('app.color.status_error'))
          }
          if (record.warnings.length > 0) {
            Text(record.warnings.join('\n'))
              .width('100%')
              .fontFamily('monospace')
              .fontSize(11)
              .lineHeight(16)
              .fontColor($r('app.color.status_warning'))
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }

      // File change pills + expandable CDS Diff Viewer
      if (record.fileChanges.length > 0) {
        Divider().strokeWidth(0.5).color(this.getDividerColor())

        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(record.fileChanges, (change: WorkspaceFileChange) => {
            Row({ space: 4 }) {
              Text(change.kind === 'added' ? '+' : (change.kind === 'deleted' ? '-' : '~'))
                .fontFamily('monospace')
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(change.kind === 'added'
                  ? (this.isDarkMode ? '#34D399' : '#10B981')
                  : change.kind === 'deleted'
                    ? (this.isDarkMode ? '#F87171' : '#EF4444')
                    : (this.isDarkMode ? '#60A5FA' : '#1D4ED8'))

              Text(change.path)
                .fontFamily('monospace')
                .fontSize(10.5)
                .fontColor($r('app.color.text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })

              if (!change.binary && (change.addedLines > 0 || change.removedLines > 0)) {
                Row({ space: 3 }) {
                  if (change.addedLines > 0) {
                    Text(`+${change.addedLines}`)
                      .fontFamily('monospace')
                      .fontFeature('"tnum"')
                      .fontSize(9.5)
                      .fontColor(this.isDarkMode ? '#34D399' : '#10B981')
                  }
                  if (change.removedLines > 0) {
                    Text(`-${change.removedLines}`)
                      .fontFamily('monospace')
                      .fontFeature('"tnum"')
                      .fontSize(9.5)
                      .fontColor(this.isDarkMode ? '#F87171' : '#EF4444')
                  }
                }
              }
            }
            .padding({ left: 7, right: 7, top: 3, bottom: 3 })
            .margin({ right: 6, top: 4 })
            .borderRadius(6)
            .backgroundColor(this.isTerminalRecordDiffExpanded(record.id, change.path)
              ? this.getSoftAccentColor()
              : this.getSurfaceColor())
            .border({ width: 0.5, color: this.getDividerColor() })
            .onClick((): void => {
              if (!change.binary && change.diffPreview !== '') {
                this.toggleTerminalRecordDiff(record.id, change.path)
              } else if (change.kind !== 'deleted') {
                this.openFileFromTerminal(change.path)
              }
            })
          }, (change: WorkspaceFileChange) => `${record.id}_${change.path}_${change.kind}`)
        }
        .width('100%')

        ForEach(record.fileChanges, (change: WorkspaceFileChange) => {
          if (!change.binary && change.diffPreview !== '' && this.isTerminalRecordDiffExpanded(record.id, change.path)) {
            Column() {
              WorkspaceDiffViewer({
                filename: change.path,
                rawDiff: change.diffPreview,
                addedLinesOverride: change.addedLines,
                removedLinesOverride: change.removedLines,
                isDeletedFile: change.kind === 'deleted',
                canOpenFile: change.kind !== 'deleted',
                showOpenAction: change.kind !== 'deleted',
                openActionLabel: pickLocalizedText('打开', 'Open'),
                maxBodyHeight: 240,
                onOpenFile: (): void => {
                  this.openFileFromTerminal(change.path)
                }
              })
            }
            .width('100%')
            .margin({ top: 4 })
          }
        }, (change: WorkspaceFileChange) => `diff_${record.id}_${change.path}_${this.isTerminalRecordDiffExpanded(record.id, change.path)}`)
      }
    }
    .width('100%')
    .padding(11)
    .borderRadius(11)
    .backgroundColor(this.isDarkMode ? 'rgba(15, 23, 42, 0.65)' : 'rgba(248, 250, 252, 0.92)')
    .border({ width: 0.5, color: this.getDividerColor() })
  }

  @Builder
  private TerminalPane() {
    Column() {
      // Status header
      Row({ space: 8 }) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.code_square'))
            .fontSize(14)
            .fontColor([this.themePrimary])
            .flexShrink(0)

          Text(pickLocalizedText('Linux 沙箱终端', 'Linux Sandbox'))
            .fontSize(11.5)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)

          Text(this.formatPromptCwd(this.sessionCwd))
            .fontFamily('monospace')
            .fontSize(10)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 100 })
            .flexShrink(1)
            .padding({ left: 6, right: 6, top: 1, bottom: 1 })
            .borderRadius(6)
            .backgroundColor(this.getSurfaceColor())
            .border({ width: 0.5, color: this.getDividerColor() })

          if (this.installedPackages.length > 0) {
            Text(`pip: ${this.installedPackages.length}`)
              .fontFamily('monospace')
              .fontSize(10)
              .fontColor(this.themePrimary)
              .maxLines(1)
              .flexShrink(0)
              .padding({ left: 6, right: 6, top: 1, bottom: 1 })
              .borderRadius(6)
              .backgroundColor(this.getSoftAccentColor())
          }
        }
        .layoutWeight(1)
        .clip(true)
        .alignItems(VerticalAlign.Center)

        Row({ space: 2 }) {
          if (this.sessionId.trim() !== '' && (this.sessionCwd !== '/workspace' || this.commandHistory.length > 0)) {
            Text(pickLocalizedText('重置环境', 'Reset'))
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(1)
              .padding({ left: 6, right: 6, top: 3, bottom: 3 })
              .onClick((): void => {
                getWorkspaceTerminalService().resetSessionEnvironment(this.sessionId)
                this.loadWorkspace(false)
              })
          }

          if (this.terminalRecords.length > 0) {
            Text(pickLocalizedText('清空记录', 'Clear'))
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(1)
              .padding({ left: 6, right: 6, top: 3, bottom: 3 })
              .onClick((): void => {
                getWorkspaceTerminalService().clearSessionRecords(this.sessionId)
                this.loadWorkspace(false)
              })
          }
        }
        .flexShrink(0)
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .height(32)
      .padding({ left: 14, right: 12 })
      .alignItems(VerticalAlign.Center)

      Divider().strokeWidth(0.5).color(this.getDividerColor())

      if (this.sessionId.trim() === '') {
        this.EmptyState(
          $r('sys.symbol.ellipsis_message'),
          pickLocalizedText('暂无活动会话', 'No active conversation'),
          pickLocalizedText('请先打开一个会话，再使用工作区 Linux 沙箱终端。', 'Open a conversation first to use its Linux sandbox terminal.')
        )
      } else if (this.terminalRecords.length === 0) {
        Column({ space: 12 }) {
          this.EmptyState(
            $r('sys.symbol.code_square'),
            pickLocalizedText('Linux 沙箱终端已就绪', 'Linux Sandbox Terminal Ready'),
            pickLocalizedText('支持有状态 Bash 脚本、Git、Python 3、Node.js、SQLite3、jq/yq、awk/sed 与 tar/zip 归档',
              'Stateful Bash, Git, Python 3, Node.js, SQLite3, jq/yq, awk/sed, and tar/zip archives')
          )

          Row({ space: 8 }) {
            this.TerminalQuickChip('ls -la', 'ls -la', true)
            this.TerminalQuickChip('uname -a', 'uname -a', true)
            this.TerminalQuickChip('git status', 'git status', true)
            this.TerminalQuickChip('help', 'help', true)
          }
          .justifyContent(FlexAlign.Center)
          .padding({ bottom: 16 })
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        List({ space: 8, scroller: this.terminalScroller }) {
          ForEach(this.terminalRecords, (record: WorkspaceTerminalRecord) => {
            ListItem() {
              this.TerminalRecordCard(record)
            }
            .focusable(false)
            .selectable(false)
          }, (record: WorkspaceTerminalRecord): string => record.id)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring)
      }

      Divider().strokeWidth(0.5).color(this.getDividerColor())

      // Quick command insert chips + input bar
      Column({ space: 6 }) {
        Scroll() {
          Row({ space: 6 }) {
            this.TerminalQuickChip('ls -la', 'ls -la', true)
            this.TerminalQuickChip('git status', 'git status', true)
            this.TerminalQuickChip('python3 ', 'python3 ', false)
            this.TerminalQuickChip('node -e ', 'node -e ""', false)
            this.TerminalQuickChip('sqlite3 ', 'sqlite3 ', false)
            this.TerminalQuickChip('jq ', 'jq "." ', false)
            this.TerminalQuickChip('awk ', 'awk \'{print $1}\' ', false)
            this.TerminalQuickChip('rg ', 'rg "" .', false)
            this.TerminalQuickChip('tar -czf ', 'tar -czf archive.tar.gz ', false)
            this.TerminalQuickChip('view ', 'view ', false)
            this.TerminalQuickChip('pip list', 'pip list', true)
            this.TerminalQuickChip('help', 'help', true)
          }
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)

        Row({ space: 6 }) {
          Text(`${this.formatPromptCwd(this.sessionCwd)} $`)
            .fontFamily('monospace')
            .fontSize(12.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.themePrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 108 })

          if (this.commandHistory.length > 0) {
            Row({ space: 2 }) {
              SymbolGlyph($r('sys.symbol.chevron_up'))
                .fontSize(13)
                .fontColor([this.historyCursor === 0 ? $r('app.color.text_tertiary') : $r('app.color.text_secondary')])
                .padding(5)
                .onClick((): void => {
                  this.navigateTerminalHistory(-1)
                })
              SymbolGlyph($r('sys.symbol.chevron_down'))
                .fontSize(13)
                .fontColor([this.historyCursor === -1 ? $r('app.color.text_tertiary') : $r('app.color.text_secondary')])
                .padding(5)
                .onClick((): void => {
                  this.navigateTerminalHistory(1)
                })
            }
          }

          Column() {
            ImmersiveFieldSurface({ cornerRadius: 12 }) {
              TextInput({
                text: this.terminalCommandInput,
                placeholder: pickLocalizedText('输入 Linux / Bash 命令，如 git status、python3 main.py、jq...',
                  'Enter Linux / Bash command, e.g. git status, python3 main.py, jq...')
              })
                .width('100%')
                .height(38)
                .padding({ left: 10, right: 10 })
                .borderRadius(12)
                .backgroundColor(Color.Transparent)
                .fontFamily('monospace')
                .fontSize(12.5)
                .fontColor($r('app.color.text_primary'))
                .placeholderColor($r('app.color.text_tertiary'))
                .caretColor(this.themePrimary)
                .enabled(this.sessionId.trim() !== '' && !this.isRunningTerminal)
                .onChange((val: string, previewText?: PreviewText): void => {
                  this.terminalCommandInput = val
                  this.terminalPreviewText = previewText?.value ?? ''
                  this.terminalPreviewOffset = previewText?.offset ?? val.length
                })
                .onSubmit((): void => {
                  this.runManualTerminalCommand()
                })
            }
          }
          .layoutWeight(1)

          InteractiveMaterialButton({
            surfaceWidth: 44,
            surfaceHeight: 38,
            buttonType: ButtonType.Capsule,
            applyShadow: true,
            isEnabled: this.hasTerminalInputText() && !this.isRunningTerminal && this.sessionId.trim() !== '',
            activeState: this.hasTerminalInputText() && !this.isRunningTerminal && this.sessionId.trim() !== '',
            materialColor: this.hasTerminalInputText() && !this.isRunningTerminal && this.sessionId.trim() !== ''
              ? withColorAlpha(this.themePrimary, this.isDarkMode ? '48' : '38')
              : Color.Transparent,
            accessibilityLabel: pickLocalizedText('运行终端命令', 'Run command'),
            onActivate: (): void => {
              this.runManualTerminalCommand()
            }
          }) {
            if (this.isRunningTerminal) {
              LoadingProgress()
                .width(16)
                .height(16)
                .color(this.themePrimary)
            } else {
              SymbolGlyph($r('sys.symbol.play_fill'))
                .fontSize(15)
                .fontColor([this.hasTerminalInputText() && this.sessionId.trim() !== ''
                  ? this.themePrimary
                  : $r('app.color.text_tertiary')])
            }
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: this.bottomInsetVp + 10 })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Column() {
      this.TopBar()

      Divider()
        .strokeWidth(0.5)
        .color(this.getDividerColor())

      if (!this.isWideLayout()) {
        this.NarrowModeSwitcher()
        Divider()
          .strokeWidth(0.5)
          .color(this.getDividerColor())
      }

      if (this.isWideLayout()) {
        Row() {
          Column() {
            this.ExplorerPane()
          }
          .width(EXPLORER_PANE_WIDTH_VP)
          .height('100%')

          Divider()
            .vertical(true)
            .strokeWidth(0.5)
            .color(this.getDividerColor())

          Column() {
            Column() {
              this.EditorPane()
            }
            .width('100%')
            .layoutWeight(this.showWideTerminalPanel ? 56 : 100)

            if (this.showWideTerminalPanel) {
              Divider()
                .strokeWidth(0.5)
                .color(this.getDividerColor())

              Column() {
                this.TerminalPane()
              }
              .width('100%')
              .layoutWeight(44)
            }
          }
          .layoutWeight(1)
          .height('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .alignItems(VerticalAlign.Top)
      } else if (this.activeTab === 'terminal') {
        Column() {
          this.TerminalPane()
        }
        .width('100%')
        .layoutWeight(1)
      } else if (this.selectedPath === '') {
        Column() {
          this.ExplorerPane()
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        Column() {
          this.EditorPane()
        }
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    // NavDestination 已忽略上下系统安全区，这里只为自绘顶栏保留状态栏避让，
    // 底部由滚动容器的 contentEndOffset 避让手势条，避免代码区上下产生固定空白带。
    .padding({ top: this.topInsetVp })
    .backgroundColor(getAppPageBackgroundColor())
  }
}

@Builder
export function PythonWorkspacePageBuilder(name: string, param: Object) {
  NavDestination() {
    Stack() {
      AppThemeBackgroundLayer()
      PythonWorkspacePageContent({
        sessionId: resolvePythonWorkspacePageParams(param).sessionId ?? '',
        sessionTitle: resolvePythonWorkspacePageParams(param).sessionTitle ?? '',
        initialPath: resolvePythonWorkspacePageParams(param).initialPath ?? '',
        initialView: resolvePythonWorkspacePageParams(param).initialView ?? '',
        onClose: (): void => {
          popPythonWorkspacePage()
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
  // Overlay the chat so only the workspace participates in the vertical transition.
  .mode(NavDestinationMode.DIALOG)
  .backgroundColor(getAppUiState().themeBackground)
  .systemTransition(NavigationSystemTransitionType.SLIDE_BOTTOM)
  .onReady((context: NavDestinationContext): void => {
    pythonWorkspacePagePathStack = context.pathStack
  })
  .onBackPressed((): boolean => handlePythonWorkspaceBackPressed())
}
