import { FileIcon } from './FileIcon'
import { getAppUiState } from '../state/AppUiState'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import {
  buildSplitDiffRows,
  parseStructuredGitDiff,
  SplitDiffCellKind,
  SplitDiffRow,
  StructuredDiffLine
} from '../utils/WorkspaceDiffUtils'

const DIFF_CODE_FONT_SIZE: number = 11.5
const DIFF_ROW_HEIGHT: number = 20
const DIFF_HEADER_HEIGHT: number = 36

/**
 * Claude Design System (CDS) 风格代码差异查看器（参照 OpenClaudeUI v1/05 §5.5 · StreamingDiffViewer.tsx）：
 * - 12vp 圆角外壳 + 36vp 头部工具栏（文件名过长自动滚动、tabular-nums 增删计数、统一/分栏切换）
 * - --diffs-addition (12%/15% 绿底) 与 --diffs-deletion (12%/15% 红底) 行级高亮
 * - tabular-nums 等宽行号槽与物理锁死行高，支持统一视图 (Unified) 与左右分栏视图 (Split) 无缝切换
 */
@ComponentV2
export struct WorkspaceDiffViewer {
  @Param filename: string = ''
  @Param rawDiff: string = ''
  @Param addedLinesOverride: number = -1
  @Param removedLinesOverride: number = -1
  @Param isDeletedFile: boolean = false
  @Param canOpenFile: boolean = false
  @Param showOpenAction: boolean = false
  @Param openActionLabel: string = ''
  @Param maxBodyHeight: number = 280
  @Param defaultViewMode: string = 'unified'
  @Event onOpenFile: () => void = (): void => {}

  @Local viewMode: string = 'unified'
  @Local bodyViewportWidth: number = 320

  aboutToAppear(): void {
    if (this.defaultViewMode === 'split') {
      this.viewMode = 'split'
    }
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  // ---- CDS Production Color Tokens ----
  private get surfaceBg(): string {
    return this.isDarkMode ? '#141413' : '#FFFFFF'
  }

  private get headerBg(): string {
    return this.isDarkMode ? '#1C1C1B' : '#F7F7F5'
  }

  private get borderSubtle(): string {
    return this.isDarkMode ? '#2A2A29' : '#E5E5E5'
  }

  private get gutterBorder(): string {
    return this.isDarkMode ? '#262625' : '#E5E5E5'
  }

  private get textPrimary(): string {
    return this.isDarkMode ? '#F0F0F0' : '#1A1A1A'
  }

  private get textMuted(): string {
    return '#8C8C8C'
  }

  private get alphaBadgeBg(): string {
    return this.isDarkMode ? 'rgba(255, 255, 255, 0.08)' : 'rgba(0, 0, 0, 0.06)'
  }

  private get switcherTrackBg(): string {
    return this.isDarkMode ? 'rgba(255, 255, 255, 0.06)' : 'rgba(0, 0, 0, 0.05)'
  }

  private get switcherTrackBorder(): string {
    return this.isDarkMode ? '#333332' : '#E5E5E5'
  }

  private get switcherThumbBg(): string {
    return this.isDarkMode ? '#2A2A29' : '#FFFFFF'
  }

  // --diffs-addition / --diffs-deletion
  private get additionRowBg(): string {
    return this.isDarkMode ? 'rgba(16, 185, 129, 0.15)' : 'rgba(16, 185, 129, 0.12)'
  }

  private get deletionRowBg(): string {
    return this.isDarkMode ? 'rgba(239, 68, 68, 0.15)' : 'rgba(239, 68, 68, 0.12)'
  }

  private get additionAccent(): string {
    return this.isDarkMode ? '#34D399' : '#10B981'
  }

  private get deletionAccent(): string {
    return this.isDarkMode ? '#F87171' : '#EF4444'
  }

  private get emptySplitBg(): string {
    return this.isDarkMode ? 'rgba(255, 255, 255, 0.025)' : 'rgba(0, 0, 0, 0.025)'
  }

  private get hunkRowBg(): string {
    return this.isDarkMode ? 'rgba(255, 255, 255, 0.04)' : 'rgba(0, 0, 0, 0.035)'
  }

  @Computed
  private get parsedLines(): StructuredDiffLine[] {
    return parseStructuredGitDiff(this.rawDiff)
  }

  @Computed
  private get splitRows(): SplitDiffRow[] {
    return buildSplitDiffRows(this.parsedLines)
  }

  @Computed
  private get additionsCount(): number {
    if (this.addedLinesOverride >= 0) {
      return this.addedLinesOverride
    }
    let count = 0
    const lines = this.parsedLines
    for (let i = 0; i < lines.length; i++) {
      if (lines[i].type === 'addition') {
        count++
      }
    }
    return count
  }

  @Computed
  private get deletionsCount(): number {
    if (this.removedLinesOverride >= 0) {
      return this.removedLinesOverride
    }
    let count = 0
    const lines = this.parsedLines
    for (let i = 0; i < lines.length; i++) {
      if (lines[i].type === 'deletion') {
        count++
      }
    }
    return count
  }

  @Computed
  private get gutterWidthVp(): number {
    let maxLineNo = 9
    const lines = this.parsedLines
    for (let i = 0; i < lines.length; i++) {
      if (lines[i].oldLineNumber > maxLineNo) {
        maxLineNo = lines[i].oldLineNumber
      }
      if (lines[i].newLineNumber > maxLineNo) {
        maxLineNo = lines[i].newLineNumber
      }
    }
    const digits = Math.max(2, `${maxLineNo}`.length)
    return 14 + digits * 7
  }

  private estimateCodeUnits(text: string): number {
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

  private getUnifiedContentWidthVp(): number {
    let maxUnits = 0
    const lines = this.parsedLines
    for (let i = 0; i < lines.length; i++) {
      const u = this.estimateCodeUnits(lines[i].content)
      if (u > maxUnits) {
        maxUnits = u
      }
    }
    const codeWidth = Math.ceil(maxUnits * (DIFF_CODE_FONT_SIZE * 0.66)) + 28
    return Math.max(this.bodyViewportWidth, this.gutterWidthVp * 2 + 22 + codeWidth)
  }

  private getSplitColumnWidthVp(isLeft: boolean): number {
    let maxUnits = 0
    const rows = this.splitRows
    for (let i = 0; i < rows.length; i++) {
      const text = rows[i].isMeta ? rows[i].metaText : (isLeft ? rows[i].leftContent : rows[i].rightContent)
      const u = this.estimateCodeUnits(text)
      if (u > maxUnits) {
        maxUnits = u
      }
    }
    const halfViewport = Math.max(120, (this.bodyViewportWidth - 1) / 2)
    const codeWidth = Math.ceil(maxUnits * (DIFF_CODE_FONT_SIZE * 0.66)) + 24
    return Math.max(halfViewport, this.gutterWidthVp + codeWidth)
  }

  private getUnifiedRowBg(line: StructuredDiffLine): ResourceColor {
    if (line.type === 'addition') {
      return this.additionRowBg
    }
    if (line.type === 'deletion') {
      return this.deletionRowBg
    }
    if (line.type === 'hunk' || line.type === 'meta') {
      return this.hunkRowBg
    }
    return Color.Transparent
  }

  private getSplitCellBg(kind: SplitDiffCellKind): ResourceColor {
    if (kind === 'addition') {
      return this.additionRowBg
    }
    if (kind === 'deletion') {
      return this.deletionRowBg
    }
    if (kind === 'empty') {
      return this.emptySplitBg
    }
    return Color.Transparent
  }

  @Builder
  private HeaderToolbar() {
    Row({ space: 8 }) {
      // 左侧：文件图标 + 文件名（过长时自动跑马灯滚动）
      Row({ space: 6 }) {
        FileIcon({ fileName: this.filename, iconSize: 14 })

        Text(this.filename)
          .fontFamily('monospace')
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isDeletedFile ? this.textMuted : this.textPrimary)
          .decoration({
            type: this.isDeletedFile ? TextDecorationType.LineThrough : TextDecorationType.None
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
      }
      .layoutWeight(1)
      .constraintSize({ minWidth: 0 })
      .alignItems(VerticalAlign.Center)
      .onClick((): void => {
        if (this.canOpenFile) {
          this.onOpenFile()
        }
      })

      // 右侧：tabular-nums 增删计数 + 统一/分栏切换器 (+ 可选打开入口)
      Row({ space: 6 }) {
        if (this.additionsCount > 0 || this.deletionsCount > 0) {
          Row({ space: 4 }) {
            if (this.additionsCount > 0) {
              Text(`+${this.additionsCount}`)
                .fontFamily('monospace')
                .fontFeature('"tnum"')
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.additionAccent)
            }

            if (this.deletionsCount > 0) {
              Text(`-${this.deletionsCount}`)
                .fontFamily('monospace')
                .fontFeature('"tnum"')
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.deletionAccent)
            }
          }
        }

        // 统一 / 分栏切换胶囊
        Row({ space: 1 }) {
          Text(pickLocalizedText('统一', 'Unified'))
            .fontSize(10.5)
            .fontWeight(this.viewMode === 'unified' ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(this.viewMode === 'unified' ? this.textPrimary : this.textMuted)
            .padding({ left: 7, right: 7, top: 2.5, bottom: 2.5 })
            .borderRadius(5)
            .backgroundColor(this.viewMode === 'unified' ? this.switcherThumbBg : Color.Transparent)
            .onClick((): void => {
              this.viewMode = 'unified'
            })

          Text(pickLocalizedText('分栏', 'Split'))
            .fontSize(10.5)
            .fontWeight(this.viewMode === 'split' ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(this.viewMode === 'split' ? this.textPrimary : this.textMuted)
            .padding({ left: 7, right: 7, top: 2.5, bottom: 2.5 })
            .borderRadius(5)
            .backgroundColor(this.viewMode === 'split' ? this.switcherThumbBg : Color.Transparent)
            .onClick((): void => {
              this.viewMode = 'split'
            })
        }
        .padding(2)
        .borderRadius(7)
        .backgroundColor(this.switcherTrackBg)
        .border({ width: 0.5, color: this.switcherTrackBorder })

        if (this.showOpenAction && this.canOpenFile) {
          Row({ space: 3 }) {
            Text(this.openActionLabel.trim() !== '' ? this.openActionLabel : pickLocalizedText('打开', 'Open'))
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.textPrimary)
            SymbolGlyph($r('sys.symbol.arrow_up_left_and_arrow_down_right'))
              .fontSize(10)
              .fontColor([this.textMuted])
          }
          .padding({ left: 6, right: 5, top: 2.5, bottom: 2.5 })
          .borderRadius(5)
          .backgroundColor(this.switcherTrackBg)
          .border({ width: 0.5, color: this.switcherTrackBorder })
          .onClick((): void => {
            this.onOpenFile()
          })
        }
      }
      .flexShrink(0)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(DIFF_HEADER_HEIGHT)
    .padding({ left: 11, right: 9 })
    .backgroundColor(this.headerBg)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private UnifiedDiffBody() {
    Scroll() {
      Column() {
        ForEach(this.parsedLines, (line: StructuredDiffLine, idx: number) => {
          if (line.type === 'hunk' || line.type === 'meta') {
            Row() {
              Text(line.content)
                .fontFamily('monospace')
                .fontSize(10.5)
                .lineHeight(DIFF_ROW_HEIGHT)
                .fontColor(this.textMuted)
                .maxLines(1)
                .padding({ left: 10, right: 12 })
            }
            .width('100%')
            .height(DIFF_ROW_HEIGHT)
            .backgroundColor(this.hunkRowBg)
            .alignItems(VerticalAlign.Center)
          } else {
            Row() {
              // 旧行号 (tabular-nums)
              Text(line.oldLineNumber > 0 ? `${line.oldLineNumber}` : '')
                .width(this.gutterWidthVp)
                .height(DIFF_ROW_HEIGHT)
                .fontFamily('monospace')
                .fontFeature('"tnum"')
                .fontSize(10)
                .lineHeight(DIFF_ROW_HEIGHT)
                .fontColor(this.textMuted)
                .textAlign(TextAlign.End)
                .padding({ left: 4, right: 6 })
                .border({ width: { right: 0.5 }, color: this.gutterBorder })

              // 新行号 (tabular-nums)
              Text(line.newLineNumber > 0 ? `${line.newLineNumber}` : '')
                .width(this.gutterWidthVp)
                .height(DIFF_ROW_HEIGHT)
                .fontFamily('monospace')
                .fontFeature('"tnum"')
                .fontSize(10)
                .lineHeight(DIFF_ROW_HEIGHT)
                .fontColor(this.textMuted)
                .textAlign(TextAlign.End)
                .padding({ left: 4, right: 6 })
                .border({ width: { right: 0.5 }, color: this.gutterBorder })

              // 增删符号列 (+ / - / 空)
              Text(line.type === 'addition' ? '+' : (line.type === 'deletion' ? '-' : ' '))
                .width(22)
                .height(DIFF_ROW_HEIGHT)
                .fontFamily('monospace')
                .fontSize(DIFF_CODE_FONT_SIZE)
                .lineHeight(DIFF_ROW_HEIGHT)
                .fontWeight(FontWeight.Bold)
                .fontColor(line.type === 'addition'
                  ? this.additionAccent
                  : (line.type === 'deletion' ? this.deletionAccent : this.textMuted))
                .textAlign(TextAlign.Center)

              // 代码内容
              Text(line.content === '' ? ' ' : line.content)
                .layoutWeight(1)
                .height(DIFF_ROW_HEIGHT)
                .fontFamily('monospace')
                .fontSize(DIFF_CODE_FONT_SIZE)
                .lineHeight(DIFF_ROW_HEIGHT)
                .fontColor(this.textPrimary)
                .opacity(line.type === 'deletion' ? 0.82 : 1.0)
                .maxLines(1)
                .padding({ left: 6, right: 14 })
            }
            .width('100%')
            .height(DIFF_ROW_HEIGHT)
            .backgroundColor(this.getUnifiedRowBg(line))
            .alignItems(VerticalAlign.Center)
          }
        }, (line: StructuredDiffLine, idx: number) => `u_${idx}_${line.type}_${line.oldLineNumber}_${line.newLineNumber}`)
      }
      .width(this.getUnifiedContentWidthVp())
      .constraintSize({ minWidth: '100%' })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Auto)
    .align(Alignment.TopStart)
  }

  @Builder
  private SplitDiffBody() {
    Row() {
      // 左分栏：修改前基线
      Column() {
        Scroll() {
          Column() {
            ForEach(this.splitRows, (row: SplitDiffRow, idx: number) => {
              if (row.isMeta) {
                Row() {
                  Text(row.metaText)
                    .fontFamily('monospace')
                    .fontSize(10)
                    .lineHeight(DIFF_ROW_HEIGHT)
                    .fontColor(this.textMuted)
                    .maxLines(1)
                    .padding({ left: 8, right: 8 })
                }
                .width('100%')
                .height(DIFF_ROW_HEIGHT)
                .backgroundColor(this.hunkRowBg)
                .alignItems(VerticalAlign.Center)
              } else {
                Row() {
                  Text(row.leftLineNumber > 0 ? `${row.leftLineNumber}` : '')
                    .width(this.gutterWidthVp)
                    .height(DIFF_ROW_HEIGHT)
                    .fontFamily('monospace')
                    .fontFeature('"tnum"')
                    .fontSize(10)
                    .lineHeight(DIFF_ROW_HEIGHT)
                    .fontColor(this.textMuted)
                    .textAlign(TextAlign.End)
                    .padding({ left: 4, right: 6 })
                    .border({
                      width: { right: row.leftType === 'empty' ? 0 : 0.5 },
                      color: this.gutterBorder
                    })

                  Text(row.leftContent === '' ? ' ' : row.leftContent)
                    .layoutWeight(1)
                    .height(DIFF_ROW_HEIGHT)
                    .fontFamily('monospace')
                    .fontSize(DIFF_CODE_FONT_SIZE)
                    .lineHeight(DIFF_ROW_HEIGHT)
                    .fontColor(this.textPrimary)
                    .opacity(row.leftType === 'deletion' ? 0.85 : 1.0)
                    .maxLines(1)
                    .padding({ left: 8, right: 12 })
                }
                .width('100%')
                .height(DIFF_ROW_HEIGHT)
                .backgroundColor(this.getSplitCellBg(row.leftType))
                .alignItems(VerticalAlign.Center)
              }
            }, (row: SplitDiffRow, idx: number) => `sl_${idx}_${row.leftType}_${row.leftLineNumber}`)
          }
          .width(this.getSplitColumnWidthVp(true))
          .constraintSize({ minWidth: '100%' })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
      }
      .layoutWeight(1)
      .border({ width: { right: 0.5 }, color: this.borderSubtle })

      // 右分栏：修改后新结果
      Column() {
        Scroll() {
          Column() {
            ForEach(this.splitRows, (row: SplitDiffRow, idx: number) => {
              if (row.isMeta) {
                Row() {
                  Text(row.metaText)
                    .fontFamily('monospace')
                    .fontSize(10)
                    .lineHeight(DIFF_ROW_HEIGHT)
                    .fontColor(this.textMuted)
                    .maxLines(1)
                    .padding({ left: 8, right: 8 })
                }
                .width('100%')
                .height(DIFF_ROW_HEIGHT)
                .backgroundColor(this.hunkRowBg)
                .alignItems(VerticalAlign.Center)
              } else {
                Row() {
                  Text(row.rightLineNumber > 0 ? `${row.rightLineNumber}` : '')
                    .width(this.gutterWidthVp)
                    .height(DIFF_ROW_HEIGHT)
                    .fontFamily('monospace')
                    .fontFeature('"tnum"')
                    .fontSize(10)
                    .lineHeight(DIFF_ROW_HEIGHT)
                    .fontColor(this.textMuted)
                    .textAlign(TextAlign.End)
                    .padding({ left: 4, right: 6 })
                    .border({
                      width: { right: row.rightType === 'empty' ? 0 : 0.5 },
                      color: this.gutterBorder
                    })

                  Text(row.rightContent === '' ? ' ' : row.rightContent)
                    .layoutWeight(1)
                    .height(DIFF_ROW_HEIGHT)
                    .fontFamily('monospace')
                    .fontSize(DIFF_CODE_FONT_SIZE)
                    .lineHeight(DIFF_ROW_HEIGHT)
                    .fontColor(this.textPrimary)
                    .maxLines(1)
                    .padding({ left: 8, right: 12 })
                }
                .width('100%')
                .height(DIFF_ROW_HEIGHT)
                .backgroundColor(this.getSplitCellBg(row.rightType))
                .alignItems(VerticalAlign.Center)
              }
            }, (row: SplitDiffRow, idx: number) => `sr_${idx}_${row.rightType}_${row.rightLineNumber}`)
          }
          .width(this.getSplitColumnWidthVp(false))
          .constraintSize({ minWidth: '100%' })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
      }
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  build() {
    Column() {
      this.HeaderToolbar()

      Row()
        .width('100%')
        .height(0.5)
        .backgroundColor(this.borderSubtle)

      Scroll() {
        Column() {
          if (this.viewMode === 'split') {
            this.SplitDiffBody()
          } else {
            this.UnifiedDiffBody()
          }
        }
        .width('100%')
      }
      .width('100%')
      .constraintSize({ maxHeight: this.maxBodyHeight })
      .scrollBar(BarState.Auto)
      .align(Alignment.TopStart)
      .onAreaChange((_oldArea: Area, newArea: Area): void => {
        const w = Number(newArea.width)
        if (w > 0 && Math.abs(w - this.bodyViewportWidth) > 0.5) {
          this.bodyViewportWidth = w
        }
      })
    }
    .width('100%')
    .borderRadius(12)
    .backgroundColor(this.surfaceBg)
    .border({ width: 1, color: this.borderSubtle })
    .clip(true)
  }
}
