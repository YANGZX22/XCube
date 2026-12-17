import { KnowledgeDocument, KnowledgeDocumentStatus } from '../services/KnowledgeDocumentService'
import { KnowledgeFileEntry } from '../utils/KnowledgeFileCatalog'
import { formatWorkspaceFileSize } from '../utils/WorkspaceExplorerTree'
import { getAppUiState } from '../state/AppUiState'
import { VisualEffectsMode } from '../models/ThemeColors'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import {
  APP_MENU_BORDER_RADIUS,
  APP_MENU_ITEM_FONT,
  createMenuSymbolIcon,
  getAppMenuOptions,
  WrappedMaterialModifier
} from '../utils/WrappedMaterialSupport'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { MANUSCRIPT_BODY_FONT, MANUSCRIPT_HEADING_FONT } from '../utils/ManuscriptVisualUtils'
import { LIST_MATERIAL_CARD_RADIUS } from './ImmersiveListSurface'
import { KnowledgeFileIconState } from '../config/KnowledgeFileIconConfig'
import { KnowledgeFileIcon } from './KnowledgeFileIcon'

let cachedKnowledgeRowMaterialKey: string = ''
let cachedKnowledgeRowMaterial: WrappedMaterialModifier | undefined = undefined

function getSharedKnowledgeRowMaterial(): WrappedMaterialModifier {
  const state = getAppUiState()
  const key = `${state.cardMaterialPreset}:${state.visualEffectsMode}:${state.isDarkMode ? 'd' : 'l'}:${state.forceWrappedMaterialBlur ? '1' : '0'}`
  if (cachedKnowledgeRowMaterial === undefined || key !== cachedKnowledgeRowMaterialKey) {
    cachedKnowledgeRowMaterialKey = key
    cachedKnowledgeRowMaterial = new WrappedMaterialModifier(createAppImmersiveMaterial({
      materialColor: Color.Transparent,
      preferRegularInBalanced: true,
      interactive: false,
      lightEffect: null,
      applyShadow: true
    }), true)
  }
  return cachedKnowledgeRowMaterial
}

@ComponentV2
export struct KnowledgeFileRow {
  @Require @Param row: RepeatItem<KnowledgeFileEntry>
  @Param working: boolean = false
  @Param processing: boolean = false
  @Param justCompleted: boolean = false
  @Param selected: boolean = false
  @Param compactMetadata: boolean = false
  @Local cardHeight: number = 0
  @Event onOpen: (file: KnowledgeFileEntry) => void = () => {}
  @Event onRebuild: (document: KnowledgeDocument) => void = () => {}
  @Event onDelete: (document: KnowledgeDocument) => void = () => {}

  private get document(): KnowledgeDocument {
    return this.row.item.document
  }

  private get manuscript(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  @Computed
  private get material(): WrappedMaterialModifier | undefined {
    if (this.manuscript) return undefined
    return getSharedKnowledgeRowMaterial()
  }

  @Computed
  private get contextMenuOptions(): ContextMenuOptions {
    return getAppMenuOptions()
  }

  @Computed
  private get buttonMenuOptions(): MenuOptions {
    return getAppMenuOptions({ placement: Placement.BottomRight })
  }

  @Computed
  private get details(): string {
    const size = formatWorkspaceFileSize(this.document.size)
    if (this.compactMetadata || this.document.createdAt <= 0) return size
    const date = new Date(this.document.createdAt)
    return `${size} · ${date.getMonth() + 1}/${date.getDate()}`
  }

  private get iconState(): KnowledgeFileIconState {
    if (this.row.item.isPendingImport) {
      return KnowledgeFileIconState.UPLOADING
    }
    if (this.processing || this.row.item.status === KnowledgeDocumentStatus.INDEXING) {
      return KnowledgeFileIconState.READING
    }
    if (this.row.item.status === KnowledgeDocumentStatus.FAILED) {
      return KnowledgeFileIconState.FAILED
    }
    if (this.justCompleted) {
      return KnowledgeFileIconState.READY
    }
    return KnowledgeFileIconState.IDLE
  }

  private get indexStatus(): ResourceStr {
    const file = this.row.item
    switch (file.status) {
      case KnowledgeDocumentStatus.READY:
        return file.chunkCount === 1 ? $r('app.string.knowledge_single_chunk') :
          $r('app.string.knowledge_chunks', file.chunkCount)
      case KnowledgeDocumentStatus.INDEXING: return $r('app.string.knowledge_indexing')
      case KnowledgeDocumentStatus.DELETING: return $r('app.string.knowledge_deleting')
      default: return file.errorMessage || $r('app.string.knowledge_index_failed')
    }
  }

  @Builder
  private Actions() {
    Menu() {
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.doc_text_badge_magnifyingglass')),
        content: $r('app.string.menu_open')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick((): void => this.onOpen(this.row.item))
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.doc_text_badge_leaf')),
        content: $r('app.string.knowledge_rebuild_index')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .enabled(!this.working)
        .onClick((): void => this.onRebuild(this.document))
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.trash'), $r('app.color.status_error')),
        content: $r('app.string.delete')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .contentFontColor($r('app.color.status_error'))
        .enabled(!this.working)
        .onClick((): void => this.onDelete(this.document))
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  @Builder
  private FileInfo() {
    Row({ space: 10 }) {
      KnowledgeFileIcon({
        ownerId: this.document.id,
        fileName: this.document.originalName,
        mimeType: this.document.mimeType,
        category: this.row.item.category,
        state: this.iconState,
        iconSize: 36
      })

      Column({ space: 3 }) {
        Text(this.document.originalName)
          .fontFamily(this.manuscript ? MANUSCRIPT_HEADING_FONT : undefined)
          .fontSize(this.manuscript ? 17 : 14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(getAppUiState().themeTextPrimary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (!this.row.item.isPendingImport) {
          Row({ space: 4 }) {
            Text(this.details)
              .fontFamily(this.manuscript ? MANUSCRIPT_BODY_FONT : undefined)
              .fontSize(11.5)
              .fontFeature('tnum')
              .fontColor(getAppUiState().themeTextSecondary)
              .maxLines(1)
              .flexShrink(0)
            Text('·')
              .fontSize(11.5)
              .fontColor(getAppUiState().themeTextTertiary)
              .flexShrink(0)
            Text(this.indexStatus)
              .fontFamily(this.manuscript ? MANUSCRIPT_BODY_FONT : undefined)
              .fontSize(11.5)
              .fontColor(this.row.item.status === KnowledgeDocumentStatus.FAILED ?
                $r('app.color.status_error') : getAppUiState().themeTextSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .padding({ top: 9, bottom: 9 })
    .accessibilityGroup(true)
    .onClick((): void => {
      if (!this.row.item.isPendingImport) {
        this.onOpen(this.row.item)
      }
    })
    .bindContextMenu(this.Actions, ResponseType.LongPress, this.contextMenuOptions)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row({ space: 4 }) {
        this.FileInfo()
        if (!this.row.item.isPendingImport) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.more')).fontSize(16).fontColor([getAppUiState().themeTextSecondary])
          }
          .width(32)
          .height(32)
          .padding(0)
          .backgroundColor(Color.Transparent)
          .enabled(!this.processing)
          .opacity(this.processing ? 0.35 : 1)
          .accessibilityText($r('app.string.knowledge_file_actions', this.document.originalName))
          .bindMenu(this.Actions, this.buttonMenuOptions)
        }
      }
      .width('100%')
      .constraintSize({ minHeight: 62 })
      .padding({ left: 10, right: 6 })
      .backgroundColor(Color.Transparent)
      .borderRadius(this.manuscript ? 0 : LIST_MATERIAL_CARD_RADIUS)
      .attributeModifier(this.material)
      .border({ width: { bottom: this.manuscript ? 0.5 : 0 }, color: getAppUiState().themeDivider })
      .onAreaChange((_oldArea: Area, newArea: Area): void => {
        if (!this.compactMetadata && !this.selected) {
          return
        }
        const nextHeight = Number(newArea.height)
        if (Number.isFinite(nextHeight) && nextHeight > 0 && Math.abs(nextHeight - this.cardHeight) > 0.2) {
          this.cardHeight = nextHeight
        }
      })

      // 选中高亮与描边放在脱离布局流的叠加层，避免切换 border 宽度导致卡片高度与内容位置跳动。
      if (this.selected && this.cardHeight > 0) {
        Row()
          .width('100%')
          .height(this.cardHeight)
          .position({ x: 0, y: 0 })
          .borderRadius(this.manuscript ? 0 : LIST_MATERIAL_CARD_RADIUS)
          .backgroundColor(withColorAlpha(
            getAppUiState().themePrimary,
            getAppUiState().isDarkMode ? '24' : '12'
          ))
          .border(this.manuscript
            ? { width: { left: 2 }, color: getAppUiState().themePrimary }
            : {
                width: 1,
                color: withColorAlpha(getAppUiState().themePrimary, getAppUiState().isDarkMode ? '66' : '4D')
              })
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .borderRadius(this.manuscript ? 0 : LIST_MATERIAL_CARD_RADIUS)
    .clip(false)
  }
}
