import { ChatRichContentSurface } from './ChatRichContentSurface'
import { FileIcon } from './FileIcon'
import { ImmersiveListSurface } from './ImmersiveListSurface'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'
import { WorkspaceDiffViewer } from './WorkspaceDiffViewer'
import { VisualEffectsMode } from '../models/ThemeColors'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { MANUSCRIPT_COMPACT_BAR_HEIGHT } from '../utils/ManuscriptVisualUtils'
import {
  buildTimelineBarExpandTransition,
  getTimelineBarExpandAnimation
} from '../utils/TimelineBarTransitionUtils'
import { WorkspaceFileChange } from '../utils/WorkspaceDiffUtils'
import { formatWorkspaceFileSize } from '../utils/WorkspaceExplorerTree'
import { AgentStatusIcon } from './AgentStatusIcon'
import { AgentStatusKey } from '../config/AgentStatusConfig'

export class MessageWorkspaceChangesPayload {
  id: string = ''
  changes: WorkspaceFileChange[] = []
  addedCount: number = 0
  modifiedCount: number = 0
  deletedCount: number = 0
  totalAddedLines: number = 0
  totalRemovedLines: number = 0

  constructor(id: string = '', changes: WorkspaceFileChange[] = []) {
    this.id = id
    this.changes = changes
    for (let i = 0; i < changes.length; i++) {
      const c = changes[i]
      if (c.kind === 'added') {
        this.addedCount++
      } else if (c.kind === 'deleted') {
        this.deletedCount++
      } else {
        this.modifiedCount++
      }
      this.totalAddedLines += c.addedLines
      this.totalRemovedLines += c.removedLines
    }
  }
}

interface RawToolResultWithChanges {
  fileChanges?: WorkspaceFileChange[]
}

export function extractWorkspaceChangesFromToolResults(
  payloadId: string,
  resultContents: string[]
): MessageWorkspaceChangesPayload | null {
  const mergedByPath = new Map<string, WorkspaceFileChange>()
  const order: string[] = []

  for (let r = 0; r < resultContents.length; r++) {
    const raw = resultContents[r].trim()
    if (raw === '' || !raw.includes('"fileChanges"')) {
      continue
    }
    let parsed: RawToolResultWithChanges | null = null
    try {
      parsed = JSON.parse(raw) as RawToolResultWithChanges
    } catch (_err) {
      parsed = null
    }
    if (parsed === null || !Array.isArray(parsed.fileChanges) || parsed.fileChanges.length === 0) {
      continue
    }
    for (let i = 0; i < parsed.fileChanges.length; i++) {
      const incoming = parsed.fileChanges[i]
      if (typeof incoming.path !== 'string' || incoming.path.trim() === '') {
        continue
      }
      const existing = mergedByPath.get(incoming.path)
      if (existing === undefined) {
        const copy = cloneWorkspaceFileChange(incoming)
        mergedByPath.set(copy.path, copy)
        order.push(copy.path)
        continue
      }
      // Temporary file created then deleted within the same tool segment/turn cancels out.
      if (existing.kind === 'added' && incoming.kind === 'deleted') {
        mergedByPath.delete(incoming.path)
        const idx = order.indexOf(incoming.path)
        if (idx >= 0) {
          order.splice(idx, 1)
        }
        continue
      }
      const combined = cloneWorkspaceFileChange(incoming)
      if (existing.kind === 'added' && incoming.kind === 'modified') {
        combined.kind = 'added'
        combined.beforeSize = 0
      } else if (existing.kind === 'deleted' && incoming.kind === 'added') {
        combined.kind = 'modified'
        combined.beforeSize = existing.beforeSize
      }
      combined.addedLines = existing.addedLines + incoming.addedLines
      combined.removedLines = existing.removedLines + incoming.removedLines
      if (existing.diffPreview !== '' && incoming.diffPreview !== '' && existing.kind !== 'deleted') {
        combined.diffPreview = incoming.diffPreview
      }
      mergedByPath.set(combined.path, combined)
    }
  }

  const finalChanges: WorkspaceFileChange[] = []
  for (let i = 0; i < order.length; i++) {
    const item = mergedByPath.get(order[i])
    if (item !== undefined) {
      finalChanges.push(item)
    }
  }
  if (finalChanges.length === 0) {
    return null
  }
  return new MessageWorkspaceChangesPayload(payloadId, finalChanges)
}

function cloneWorkspaceFileChange(src: WorkspaceFileChange): WorkspaceFileChange {
  const c = new WorkspaceFileChange()
  c.path = src.path
  c.kind = src.kind === 'added' || src.kind === 'deleted' ? src.kind : 'modified'
  c.binary = src.binary === true
  c.mimeType = src.mimeType ?? ''
  c.beforeSize = typeof src.beforeSize === 'number' ? src.beforeSize : 0
  c.afterSize = typeof src.afterSize === 'number' ? src.afterSize : 0
  c.addedLines = typeof src.addedLines === 'number' ? src.addedLines : 0
  c.removedLines = typeof src.removedLines === 'number' ? src.removedLines : 0
  c.diffPreview = typeof src.diffPreview === 'string' ? src.diffPreview : ''
  c.diffTruncated = src.diffTruncated === true
  return c
}

function getSummaryFileBaseName(relativePath: string): string {
  const trimmed = relativePath.trim()
  const idx = trimmed.lastIndexOf('/')
  return idx >= 0 ? trimmed.substring(idx + 1) : trimmed
}

function getSummaryFileParentDir(relativePath: string): string {
  const trimmed = relativePath.trim()
  const idx = trimmed.lastIndexOf('/')
  return idx > 0 ? `/workspace/${trimmed.substring(0, idx)}` : '/workspace'
}

/**
 * 时间线内的可折叠“工作区文件变更”条：
 * - 与 ToolCallCard / SearchReferenceCard 同构（36vp 紧凑栏 + embedded 模式），可并入“执行过程 · N 项”折叠块
 * - 新增/删除徽章不带 +/- 前缀，文件名过长自动滚动，子栏明确区分“[ 打开 ↗ ]”与“详情 ⌄”
 */
@ComponentV2
export struct WorkspaceFileDiffCard {
  @Param payload: MessageWorkspaceChangesPayload = new MessageWorkspaceChangesPayload()
  @Param embedded: boolean = false
  @Event onOpenWorkspaceFile: (path: string) => void = (_path: string): void => {}
  @Event onOpenWorkspace: () => void = (): void => {}

  @Local isExpanded: boolean = false
  @Local expandedPaths: string[] = []
  private initializedDefaultSubExpansion: boolean = false

  aboutToAppear(): void {
    this.ensureDefaultSubExpansion()
  }

  private ensureDefaultSubExpansion(): void {
    if (this.initializedDefaultSubExpansion || this.payload.changes.length === 0) {
      return
    }
    this.initializedDefaultSubExpansion = true
    if (this.payload.changes.length === 1) {
      const only = this.payload.changes[0]
      if (!only.binary && only.diffPreview !== '') {
        this.expandedPaths = [only.path]
      }
    }
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get addedColor(): string {
    return this.isDarkMode ? '#34D399' : '#10B981'
  }

  private get modifiedColor(): string {
    return this.isDarkMode ? '#60A5FA' : '#1D4ED8'
  }

  private get deletedColor(): string {
    return this.isDarkMode ? '#F87171' : '#EF4444'
  }

  private toggleCardExpanded(): void {
    this.ensureDefaultSubExpansion()
    this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
      this.isExpanded = !this.isExpanded
    })
  }

  private isPathExpanded(path: string): boolean {
    return this.expandedPaths.includes(path)
  }

  private togglePathExpanded(path: string): void {
    this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
      if (this.expandedPaths.includes(path)) {
        this.expandedPaths = this.expandedPaths.filter((p: string): boolean => p !== path)
      } else {
        this.expandedPaths = this.expandedPaths.concat([path])
      }
    })
  }

  private getChangeBadgeText(kind: string): string {
    if (kind === 'added') {
      return pickLocalizedText('新增', 'New')
    }
    if (kind === 'deleted') {
      return pickLocalizedText('删除', 'Del')
    }
    return pickLocalizedText('修改', 'Mod')
  }

  private getChangeBadgeColor(kind: string): string {
    if (kind === 'added') {
      return this.addedColor
    }
    if (kind === 'deleted') {
      return this.deletedColor
    }
    return this.modifiedColor
  }

  private getChangeBadgeBg(kind: string): string {
    if (kind === 'added') {
      return this.isDarkMode ? 'rgba(16, 185, 129, 0.15)' : 'rgba(16, 185, 129, 0.12)'
    }
    if (kind === 'deleted') {
      return this.isDarkMode ? 'rgba(239, 68, 68, 0.15)' : 'rgba(239, 68, 68, 0.12)'
    }
    return this.isDarkMode ? 'rgba(96, 165, 250, 0.16)' : 'rgba(29, 78, 216, 0.10)'
  }

  @Builder
  private SummaryBadges() {
    Row({ space: 5 }) {
      if (this.payload.addedCount > 0) {
        Text(pickLocalizedText(`${this.payload.addedCount} 新增`, `${this.payload.addedCount} new`))
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.addedColor)
          .padding({ left: 5, right: 5, top: 1.5, bottom: 1.5 })
          .borderRadius(5)
          .backgroundColor(this.getChangeBadgeBg('added'))
      }
      if (this.payload.modifiedCount > 0) {
        Text(pickLocalizedText(`${this.payload.modifiedCount} 修改`, `${this.payload.modifiedCount} edited`))
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.modifiedColor)
          .padding({ left: 5, right: 5, top: 1.5, bottom: 1.5 })
          .borderRadius(5)
          .backgroundColor(this.getChangeBadgeBg('modified'))
      }
      if (this.payload.deletedCount > 0) {
        Text(pickLocalizedText(`${this.payload.deletedCount} 删除`, `${this.payload.deletedCount} removed`))
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.deletedColor)
          .padding({ left: 5, right: 5, top: 1.5, bottom: 1.5 })
          .borderRadius(5)
          .backgroundColor(this.getChangeBadgeBg('deleted'))
      }
    }
    .margin({ left: 6 })
    .flexShrink(0)
  }

  @Builder
  private CardBody() {
    Column() {
      // 36vp 紧凑可折叠标题栏（与 ToolCallCard / SearchReferenceCard 对齐）
      Row() {
        Flex({ direction: FlexDirection.Row, alignItems: ItemAlign.Center }) {
          AgentStatusIcon({
            status: AgentStatusKey.EDITING,
            animated: false,
            iconSize: 16
          })

          Text(pickLocalizedText('工作区文件变更', 'Workspace Changes'))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isManuscriptMode ? this.themePrimary : $r('app.color.text_secondary'))
            .maxLines(1)
            .flexShrink(0)
            .margin({ left: 6 })

          this.SummaryBadges()

          Row({ space: 3 }) {
            Row()
              .width(1)
              .height(10)
              .backgroundColor(getAppUiState().themePrimaryLight)
              .margin({ right: 3 })

            Text(pickLocalizedText('工作区', 'Workspace'))
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)

            SymbolGlyph($r('sys.symbol.arrow_up_left_and_arrow_down_right'))
              .fontSize(10)
              .fontColor([this.themePrimary])
          }
          .flexShrink(0)
          .margin({ left: 8 })
          .onClick(() => {
            this.onOpenWorkspace()
          })
        }
        .layoutWeight(1)
        .height('100%')
        .clip(true)
        .onClick(() => {
          this.toggleCardExpanded()
        })

        Row() {
          Text(this.isExpanded ? $r('app.string.common_collapse') : $r('app.string.common_details'))
            .fontSize(11)
            .fontColor(this.isManuscriptMode ? this.themePrimary : $r('app.color.text_tertiary'))

          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([this.isManuscriptMode ? this.themePrimary : $r('app.color.text_tertiary')])
            .rotate({ angle: this.isExpanded ? 180 : 0 })
            .animation(getTimelineBarExpandAnimation())
            .margin({ left: 2 })
        }
        .justifyContent(FlexAlign.End)
        .margin({ left: 8 })
        .onClick(() => {
          this.toggleCardExpanded()
        })
      }
      .width('100%')
      .height(this.isManuscriptMode ? MANUSCRIPT_COMPACT_BAR_HEIGHT : 36)
      .padding({ left: this.isManuscriptMode ? 0 : 10, right: this.isManuscriptMode ? 0 : 10 })
      .alignItems(VerticalAlign.Center)

      // 展开后的文件子栏列表与内联 Diff 预览
      if (this.isExpanded) {
        Column() {
          ForEach(this.payload.changes, (change: WorkspaceFileChange) => {
            Column() {
              Row()
                .width('100%')
                .height(0.5)
                .backgroundColor(this.isManuscriptMode
                  ? getAppUiState().themeDivider
                  : withColorAlpha(this.themePrimary, this.isDarkMode ? '33' : '22'))

              Row({ space: 6 }) {
                Text(this.getChangeBadgeText(change.kind))
                  .fontSize(10)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.getChangeBadgeColor(change.kind))
                  .padding({ left: 5, right: 5, top: 1.5, bottom: 1.5 })
                  .borderRadius(5)
                  .backgroundColor(this.getChangeBadgeBg(change.kind))
                  .flexShrink(0)

                FileIcon({ fileName: change.path, iconSize: 15 })

                Text(change.path)
                  .fontFamily('monospace')
                  .fontSize(12)
                  .fontColor(change.kind === 'deleted' ? $r('app.color.text_tertiary') : $r('app.color.text_primary'))
                  .decoration({
                    type: change.kind === 'deleted' ? TextDecorationType.LineThrough : TextDecorationType.None
                  })
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.MARQUEE })
                  .marqueeOptions({
                    start: true,
                    step: 3,
                    loop: -1,
                    fromStart: true,
                    delay: 1000,
                    fadeout: true
                  })
                  .layoutWeight(1)

                if (change.binary) {
                  Text(formatWorkspaceFileSize(change.kind === 'deleted' ? change.beforeSize : change.afterSize))
                    .fontFamily('monospace')
                    .fontFeature('"tnum"')
                    .fontSize(10.5)
                    .fontColor($r('app.color.text_tertiary'))
                    .flexShrink(0)
                } else {
                  if (change.addedLines > 0 || change.removedLines > 0) {
                    Row({ space: 4 }) {
                      if (change.addedLines > 0) {
                        Text(`+${change.addedLines}`)
                          .fontFamily('monospace')
                          .fontFeature('"tnum"')
                          .fontSize(11)
                          .fontColor(this.addedColor)
                      }
                      if (change.removedLines > 0) {
                        Text(`-${change.removedLines}`)
                          .fontFamily('monospace')
                          .fontFeature('"tnum"')
                          .fontSize(11)
                          .fontColor(this.deletedColor)
                      }
                    }
                    .flexShrink(0)
                  }
                }

                // 明确区分“打开工作区文件”胶囊按钮与“展开内联 Diff 详情”折叠入口
                if (change.kind !== 'deleted') {
                  Row({ space: 3 }) {
                    Text(pickLocalizedText('打开', 'Open'))
                      .fontSize(10.5)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.themePrimary)
                    SymbolGlyph($r('sys.symbol.arrow_up_left_and_arrow_down_right'))
                      .fontSize(9.5)
                      .fontColor([this.themePrimary])
                  }
                  .padding({ left: 7, right: 6, top: 2.5, bottom: 2.5 })
                  .borderRadius(6)
                  .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '22' : '12'))
                  .border({
                    width: 0.5,
                    color: withColorAlpha(this.themePrimary, this.isDarkMode ? '44' : '28')
                  })
                  .flexShrink(0)
                  .onClick(() => {
                    this.onOpenWorkspaceFile(change.path)
                  })
                }

                if (!change.binary && change.diffPreview !== '') {
                  if (change.kind !== 'deleted') {
                    Row()
                      .width(1)
                      .height(11)
                      .backgroundColor(getAppUiState().themeDivider)
                      .flexShrink(0)
                  }

                  Row({ space: 2 }) {
                    Text(this.isPathExpanded(change.path)
                      ? $r('app.string.common_collapse')
                      : $r('app.string.common_details'))
                      .fontSize(10.5)
                      .fontColor(this.isManuscriptMode ? this.themePrimary : $r('app.color.text_tertiary'))

                    SymbolGlyph($r('sys.symbol.chevron_down'))
                      .fontSize(11.5)
                      .fontColor([this.isManuscriptMode ? this.themePrimary : $r('app.color.text_tertiary')])
                      .rotate({ angle: this.isPathExpanded(change.path) ? 180 : 0 })
                      .animation(getTimelineBarExpandAnimation())
                  }
                  .padding({ left: 2, right: 2, top: 2, bottom: 2 })
                  .flexShrink(0)
                }
              }
              .width('100%')
              .height(36)
              .padding({ left: this.isManuscriptMode ? 2 : 10, right: this.isManuscriptMode ? 2 : 10 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                if (!change.binary && change.diffPreview !== '') {
                  this.togglePathExpanded(change.path)
                } else if (change.kind !== 'deleted') {
                  this.onOpenWorkspaceFile(change.path)
                }
              })

              if (this.isPathExpanded(change.path) && !change.binary && change.diffPreview !== '') {
                Column() {
                  WorkspaceDiffViewer({
                    filename: change.path,
                    rawDiff: change.diffPreview,
                    addedLinesOverride: change.addedLines,
                    removedLinesOverride: change.removedLines,
                    isDeletedFile: change.kind === 'deleted',
                    canOpenFile: change.kind !== 'deleted',
                    showOpenAction: false,
                    maxBodyHeight: 260,
                    onOpenFile: (): void => {
                      this.onOpenWorkspaceFile(change.path)
                    }
                  })
                }
                .width('100%')
                .padding({
                  left: this.isManuscriptMode ? 0 : 10,
                  right: this.isManuscriptMode ? 0 : 10,
                  bottom: 8
                })
                .transition(buildTimelineBarExpandTransition())
              }
            }
            .width('100%')
          }, (change: WorkspaceFileChange) => `${this.payload.id}_${change.path}_${change.kind}_${change.afterSize}`)
        }
        .width('100%')
        .transition(buildTimelineBarExpandTransition())
      }
    }
    .width('100%')
    .border({
      width: this.embedded || !this.isManuscriptMode ? 0 : { top: 1, bottom: 1 },
      color: getAppUiState().themeDivider
    })
  }

  build() {
    if (this.embedded) {
      Column() {
        this.CardBody()
      }
      .width('100%')
    } else if (this.isManuscriptMode) {
      Column() {
        this.CardBody()
      }
      .width('100%')
      .margin({ bottom: 8 })
    } else {
      ChatRichContentSurface({
        cornerRadius: 12,
        content: (): void => {
          this.CardBody()
        }
      })
        .margin({ bottom: 8 })
    }
  }
}

const EDITING_INTRO_ANIMATION_DURATION_MS: number = 2400

/**
 * 对话回合结束时的文件变更汇总卡片：
 * - 头部：[Editing 图标] N 个文件变更 +总新增行 -总删除行 ⌄   [ 📄 审阅 ]
 * - 列表：文件图标 + 文件名 + 所在工作区路径 + 该文件 +新增/-删除行（点击行可展开内联 Diff 或在工作区打开）
 */
@ComponentV2
export struct WorkspaceTurnSummaryCard {
  @Param payload: MessageWorkspaceChangesPayload = new MessageWorkspaceChangesPayload()
  @Event onOpenWorkspaceFile: (path: string) => void = (_path: string): void => {}
  @Event onOpenWorkspace: () => void = (): void => {}

  @Local isListExpanded: boolean = true
  @Local expandedDiffPaths: string[] = []
  @Local private isEditingIntroAnimating: boolean = false
  private editingIntroTimer: number = -1

  aboutToAppear(): void {
    this.startEditingIntroAnimation()
  }

  aboutToDisappear(): void {
    this.clearEditingIntroTimer()
  }

  private clearEditingIntroTimer(): void {
    if (this.editingIntroTimer !== -1) {
      clearTimeout(this.editingIntroTimer)
      this.editingIntroTimer = -1
    }
  }

  private startEditingIntroAnimation(): void {
    this.clearEditingIntroTimer()
    this.isEditingIntroAnimating = true
    this.editingIntroTimer = setTimeout((): void => {
      this.editingIntroTimer = -1
      this.isEditingIntroAnimating = false
    }, EDITING_INTRO_ANIMATION_DURATION_MS)
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get addedColor(): string {
    return this.isDarkMode ? '#34D399' : '#10B981'
  }

  private get deletedColor(): string {
    return this.isDarkMode ? '#F87171' : '#EF4444'
  }

  private toggleListExpanded(): void {
    this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
      this.isListExpanded = !this.isListExpanded
    })
  }

  private isRowDiffExpanded(path: string): boolean {
    return this.expandedDiffPaths.includes(path)
  }

  private toggleRowDiffExpanded(path: string): void {
    this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
      if (this.expandedDiffPaths.includes(path)) {
        this.expandedDiffPaths = this.expandedDiffPaths.filter((p: string): boolean => p !== path)
      } else {
        this.expandedDiffPaths = this.expandedDiffPaths.concat([path])
      }
    })
  }

  private handleReviewClick(): void {
    if (this.payload.changes.length === 1 && this.payload.changes[0].kind !== 'deleted') {
      this.onOpenWorkspaceFile(this.payload.changes[0].path)
      return
    }
    this.onOpenWorkspace()
  }

  @Builder
  private SummaryBody() {
    Column() {
      // 顶部汇总头：N 个文件变更 +A -D ⌄  |  沉浸光感 [ 📄 审阅 ] 按钮
      Row({ space: 8 }) {
        Row({ space: 6 }) {
          AgentStatusIcon({
            status: AgentStatusKey.EDITING,
            animated: this.isEditingIntroAnimating,
            iconSize: 16
          })

          Text(pickLocalizedText(
            `${this.payload.changes.length} 个文件变更`,
            `${this.payload.changes.length} ${this.payload.changes.length === 1 ? 'file' : 'files'} changed`
          ))
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.isManuscriptMode ? this.themePrimary : $r('app.color.text_primary'))
            .maxLines(1)

          if (this.payload.totalAddedLines > 0 || this.payload.totalRemovedLines > 0) {
            Row({ space: 5 }) {
              if (this.payload.totalAddedLines > 0) {
                Text(`+${this.payload.totalAddedLines}`)
                  .fontFamily('monospace')
                  .fontFeature('"tnum"')
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.addedColor)
              }

              if (this.payload.totalRemovedLines > 0) {
                Text(`-${this.payload.totalRemovedLines}`)
                  .fontFamily('monospace')
                  .fontFeature('"tnum"')
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.deletedColor)
              }
            }
          }

          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isListExpanded ? 0 : -90 })
            .animation(getTimelineBarExpandAnimation())
        }
        .layoutWeight(1)
        .height('100%')
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.toggleListExpanded()
        })

        if (this.isManuscriptMode) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.doc_text'))
              .fontSize(12)
              .fontColor([this.themePrimary])

            Text(pickLocalizedText('审阅', 'Review'))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)
          }
          .height(28)
          .padding({ left: 10, right: 10 })
          .border({ width: 1, color: getAppUiState().themeDivider })
          .flexShrink(0)
          .onClick(() => {
            this.handleReviewClick()
          })
        } else {
          InteractiveMaterialButton({
            surfaceWidth: 72,
            surfaceHeight: 28,
            cornerRadius: 8,
            buttonType: ButtonType.Normal,
            applyShadow: true,
            materialColor: withColorAlpha(this.themePrimary, this.isDarkMode ? '28' : '16'),
            accessibilityLabel: pickLocalizedText('审阅工作区变更', 'Review workspace changes'),
            onActivate: (): void => {
              this.handleReviewClick()
            }
          }) {
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.doc_text'))
                .fontSize(12)
                .fontColor([$r('app.color.text_secondary')])

              Text(pickLocalizedText('审阅', 'Review'))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
            }
          }
        }
      }
      .width('100%')
      .height(44)
      .padding({ left: this.isManuscriptMode ? 0 : 14, right: this.isManuscriptMode ? 0 : 12 })
      .alignItems(VerticalAlign.Center)

      if (this.isListExpanded) {
        Column() {
          ForEach(this.payload.changes, (change: WorkspaceFileChange) => {
            Column() {
              Row() {
                FileIcon({ fileName: change.path, iconSize: 15 })

                Text(getSummaryFileBaseName(change.path))
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(change.kind === 'deleted' ? $r('app.color.text_tertiary') : $r('app.color.text_primary'))
                  .decoration({
                    type: change.kind === 'deleted' ? TextDecorationType.LineThrough : TextDecorationType.None
                  })
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.MARQUEE })
                  .marqueeOptions({
                    start: true,
                    step: 3,
                    loop: -1,
                    fromStart: true,
                    delay: 1000,
                    fadeout: true
                  })
                  .constraintSize({ maxWidth: '52%' })
                  .flexShrink(0)
                  .margin({ left: 8 })

                Text(getSummaryFileParentDir(change.path))
                  .fontSize(11.5)
                  .fontColor($r('app.color.text_tertiary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.MARQUEE })
                  .marqueeOptions({
                    start: true,
                    step: 3,
                    loop: -1,
                    fromStart: true,
                    delay: 1200,
                    fadeout: true
                  })
                  .layoutWeight(1)
                  .margin({ left: 6 })

                if (change.binary || (change.addedLines === 0 && change.removedLines === 0)) {
                  Text(change.kind === 'added'
                    ? pickLocalizedText('新增', 'New')
                    : (change.kind === 'deleted'
                      ? pickLocalizedText('删除', 'Deleted')
                      : formatWorkspaceFileSize(change.afterSize)))
                    .fontFamily('monospace')
                    .fontFeature('"tnum"')
                    .fontSize(11.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(change.kind === 'added'
                      ? this.addedColor
                      : (change.kind === 'deleted' ? this.deletedColor : $r('app.color.text_tertiary')))
                    .flexShrink(0)
                    .margin({ left: 10 })
                } else {
                  Row({ space: 5 }) {
                    if (change.addedLines > 0) {
                      Text(`+${change.addedLines}`)
                        .fontFamily('monospace')
                        .fontFeature('"tnum"')
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.addedColor)
                    }

                    if (change.removedLines > 0) {
                      Text(`-${change.removedLines}`)
                        .fontFamily('monospace')
                        .fontFeature('"tnum"')
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.deletedColor)
                    }
                  }
                  .flexShrink(0)
                  .margin({ left: 10 })
                }
              }
              .width('100%')
              .height(32)
              .padding({ left: this.isManuscriptMode ? 0 : 14, right: this.isManuscriptMode ? 0 : 14 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                if (!change.binary && change.diffPreview !== '') {
                  this.toggleRowDiffExpanded(change.path)
                } else if (change.kind !== 'deleted') {
                  this.onOpenWorkspaceFile(change.path)
                }
              })

              if (this.isRowDiffExpanded(change.path) && !change.binary && change.diffPreview !== '') {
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
                    maxBodyHeight: 260,
                    onOpenFile: (): void => {
                      this.onOpenWorkspaceFile(change.path)
                    }
                  })
                }
                .width('100%')
                .padding({
                  left: this.isManuscriptMode ? 0 : 12,
                  right: this.isManuscriptMode ? 0 : 12,
                  top: 2,
                  bottom: 6
                })
                .transition(buildTimelineBarExpandTransition())
              }
            }
            .width('100%')
          }, (change: WorkspaceFileChange) => `sum_${this.payload.id}_${change.path}_${change.kind}_${change.afterSize}`)
        }
        .width('100%')
        .padding({ bottom: 6 })
        .transition(buildTimelineBarExpandTransition())
      }
    }
    .width('100%')
    .backgroundColor(Color.Transparent)
    .border({
      width: this.isManuscriptMode ? { top: 1, bottom: 1 } : 0,
      color: getAppUiState().themeDivider
    })
  }

  build() {
    if (this.isManuscriptMode) {
      Column() {
        this.SummaryBody()
      }
      .width('100%')
      .margin({ top: 4, bottom: 6 })
    } else {
      Column() {
        ImmersiveListSurface({
          isImmersive: true,
          receivePointLight: true,
          cornerRadius: 14
        }) {
          this.SummaryBody()
        }
      }
      .width('100%')
      .margin({ top: 6, bottom: 8 })
    }
  }
}
