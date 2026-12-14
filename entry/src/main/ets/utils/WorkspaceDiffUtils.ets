import { decodeWorkspaceText, getWorkspaceMimeType } from './WorkspaceFileCodec'

export type WorkspaceFileChangeKind = 'added' | 'modified' | 'deleted'

export type WorkspaceDiffLineKind = 'hunk' | 'add' | 'del' | 'context' | 'meta'

const DEFAULT_DIFF_CONTEXT_LINES: number = 2
const DEFAULT_MAX_DIFF_PREVIEW_LINES: number = 80
const DEFAULT_MAX_DIFF_PREVIEW_CHARS: number = 4800
const MAX_LCS_CELL_BUDGET: number = 360000

export class WorkspaceFileSnapshotItem {
  path: string = ''
  bytes: Uint8Array = new Uint8Array(0)
  size: number = 0
  modifiedAt: number = 0
  mimeType: string = ''
  text: string | undefined = undefined

  constructor(
    path: string,
    bytes: Uint8Array,
    modifiedAt: number = 0,
    mimeType: string = ''
  ) {
    this.path = path
    this.bytes = bytes
    this.size = bytes.byteLength
    this.modifiedAt = modifiedAt
    this.mimeType = mimeType !== '' ? mimeType : getWorkspaceMimeType(path)
    this.text = decodeWorkspaceText(bytes, path)
  }
}

export class WorkspaceFileChange {
  path: string = ''
  kind: WorkspaceFileChangeKind = 'modified'
  binary: boolean = false
  mimeType: string = ''
  beforeSize: number = 0
  afterSize: number = 0
  addedLines: number = 0
  removedLines: number = 0
  diffPreview: string = ''
  diffTruncated: boolean = false
}

export class WorkspaceDiffSummary {
  changes: WorkspaceFileChange[] = []
  addedCount: number = 0
  modifiedCount: number = 0
  deletedCount: number = 0
  totalAddedLines: number = 0
  totalRemovedLines: number = 0
}

export class TextDiffResult {
  addedLines: number = 0
  removedLines: number = 0
  diffPreview: string = ''
  truncated: boolean = false
}

export class WorkspaceDiffDisplayLine {
  kind: WorkspaceDiffLineKind = 'context'
  text: string = ''

  constructor(kind: WorkspaceDiffLineKind, text: string) {
    this.kind = kind
    this.text = text
  }
}

export type StructuredDiffLineType = 'context' | 'addition' | 'deletion' | 'hunk' | 'meta'

export class StructuredDiffLine {
  type: StructuredDiffLineType = 'context'
  oldLineNumber: number = 0
  newLineNumber: number = 0
  content: string = ''

  constructor(
    type: StructuredDiffLineType = 'context',
    content: string = '',
    oldLineNumber: number = 0,
    newLineNumber: number = 0
  ) {
    this.type = type
    this.content = content
    this.oldLineNumber = oldLineNumber
    this.newLineNumber = newLineNumber
  }
}

export type SplitDiffCellKind = 'context' | 'addition' | 'deletion' | 'empty'

export class SplitDiffRow {
  isMeta: boolean = false
  metaKind: 'hunk' | 'meta' = 'hunk'
  metaText: string = ''
  leftType: SplitDiffCellKind = 'empty'
  leftLineNumber: number = 0
  leftContent: string = ''
  rightType: SplitDiffCellKind = 'empty'
  rightLineNumber: number = 0
  rightContent: string = ''
}

class RawEditOp {
  kind: 'equal' | 'add' | 'del' = 'equal'
  text: string = ''
  oldLineNo: number = 0
  newLineNo: number = 0

  constructor(kind: 'equal' | 'add' | 'del', text: string, oldLineNo: number, newLineNo: number) {
    this.kind = kind
    this.text = text
    this.oldLineNo = oldLineNo
    this.newLineNo = newLineNo
  }
}

export function areWorkspaceBytesEqual(left: Uint8Array, right: Uint8Array): boolean {
  if (left.byteLength !== right.byteLength) {
    return false
  }
  for (let i = 0; i < left.byteLength; i++) {
    if (left[i] !== right[i]) {
      return false
    }
  }
  return true
}

function splitNormalizedLines(content: string): string[] {
  if (content === '') {
    return []
  }
  const normalized = content.replace(/\r\n/g, '\n')
  const lines = normalized.split('\n')
  if (lines.length > 0 && lines[lines.length - 1] === '' && normalized.endsWith('\n')) {
    lines.pop()
  }
  return lines
}

class FormattedDiffPreview {
  preview: string = ''
  truncated: boolean = false

  constructor(preview: string, truncated: boolean) {
    this.preview = preview
    this.truncated = truncated
  }
}

function formatPreviewWithLimits(
  lines: string[],
  maxLines: number,
  maxChars: number,
  omittedCountHint: number = 0
): FormattedDiffPreview {
  const out: string[] = []
  let chars = 0
  let truncated = false

  for (let i = 0; i < lines.length; i++) {
    if (out.length >= maxLines) {
      truncated = true
      break
    }
    const line = lines[i]
    const extra = (out.length > 0 ? 1 : 0) + line.length
    if (chars + extra > maxChars) {
      if (out.length === 0) {
        out.push(`${line.substring(0, Math.max(0, maxChars - 3))}...`)
      }
      truncated = true
      break
    }
    out.push(line)
    chars += extra
  }

  if (truncated) {
    const remaining = Math.max(omittedCountHint, lines.length - out.length)
    if (remaining > 0) {
      out.push(`... (${remaining} more lines omitted)`)
    }
  }

  return new FormattedDiffPreview(out.join('\n'), truncated || omittedCountHint > 0)
}

function buildAddedTextDiff(
  newText: string,
  maxOutputLines: number,
  maxOutputChars: number
): TextDiffResult {
  const result = new TextDiffResult()
  const lines = splitNormalizedLines(newText)
  result.addedLines = lines.length
  result.removedLines = 0
  if (lines.length === 0) {
    result.diffPreview = '@@ -0,0 +0,0 @@'
    return result
  }
  const previewLines: string[] = [`@@ -0,0 +1,${lines.length} @@`]
  const limit = Math.min(lines.length, maxOutputLines)
  for (let i = 0; i < limit; i++) {
    previewLines.push(`+${lines[i]}`)
  }
  const formatted = formatPreviewWithLimits(
    previewLines,
    maxOutputLines + 1,
    maxOutputChars,
    Math.max(0, lines.length - limit)
  )
  result.diffPreview = formatted.preview
  result.truncated = formatted.truncated
  return result
}

function buildDeletedTextDiff(
  oldText: string,
  maxOutputLines: number,
  maxOutputChars: number
): TextDiffResult {
  const result = new TextDiffResult()
  const lines = splitNormalizedLines(oldText)
  result.addedLines = 0
  result.removedLines = lines.length
  if (lines.length === 0) {
    result.diffPreview = '@@ -0,0 +0,0 @@'
    return result
  }
  const previewLines: string[] = [`@@ -1,${lines.length} +0,0 @@`]
  const limit = Math.min(lines.length, maxOutputLines)
  for (let i = 0; i < limit; i++) {
    previewLines.push(`-${lines[i]}`)
  }
  const formatted = formatPreviewWithLimits(
    previewLines,
    maxOutputLines + 1,
    maxOutputChars,
    Math.max(0, lines.length - limit)
  )
  result.diffPreview = formatted.preview
  result.truncated = formatted.truncated
  return result
}

function buildEditOpsForWindow(
  oldMid: string[],
  newMid: string[],
  oldOffset: number,
  newOffset: number
): RawEditOp[] {
  const m = oldMid.length
  const n = newMid.length
  const ops: RawEditOp[] = []

  if (m === 0 && n === 0) {
    return ops
  }
  if (m === 0) {
    for (let j = 0; j < n; j++) {
      ops.push(new RawEditOp('add', newMid[j], oldOffset, newOffset + j + 1))
    }
    return ops
  }
  if (n === 0) {
    for (let i = 0; i < m; i++) {
      ops.push(new RawEditOp('del', oldMid[i], oldOffset + i + 1, newOffset))
    }
    return ops
  }

  // Large middle blocks fall back to linear replacement hunk to guarantee bounded CPU & memory.
  if (m * n > MAX_LCS_CELL_BUDGET) {
    for (let i = 0; i < m; i++) {
      ops.push(new RawEditOp('del', oldMid[i], oldOffset + i + 1, newOffset + 1))
    }
    for (let j = 0; j < n; j++) {
      ops.push(new RawEditOp('add', newMid[j], oldOffset + m, newOffset + j + 1))
    }
    return ops
  }

  const width = n + 1
  const dp = new Int32Array((m + 1) * width)
  for (let i = m - 1; i >= 0; i--) {
    const rowOffset = i * width
    const nextRowOffset = (i + 1) * width
    const oldLine = oldMid[i]
    for (let j = n - 1; j >= 0; j--) {
      if (oldLine === newMid[j]) {
        dp[rowOffset + j] = dp[nextRowOffset + j + 1] + 1
      } else {
        const down = dp[nextRowOffset + j]
        const right = dp[rowOffset + j + 1]
        dp[rowOffset + j] = down >= right ? down : right
      }
    }
  }

  let i = 0
  let j = 0
  while (i < m && j < n) {
    if (oldMid[i] === newMid[j]) {
      ops.push(new RawEditOp('equal', oldMid[i], oldOffset + i + 1, newOffset + j + 1))
      i++
      j++
    } else if (dp[(i + 1) * width + j] >= dp[i * width + j + 1]) {
      ops.push(new RawEditOp('del', oldMid[i], oldOffset + i + 1, newOffset + j + 1))
      i++
    } else {
      ops.push(new RawEditOp('add', newMid[j], oldOffset + i + 1, newOffset + j + 1))
      j++
    }
  }
  while (i < m) {
    ops.push(new RawEditOp('del', oldMid[i], oldOffset + i + 1, newOffset + n))
    i++
  }
  while (j < n) {
    ops.push(new RawEditOp('add', newMid[j], oldOffset + m, newOffset + j + 1))
    j++
  }

  return ops
}

export function computeUnifiedTextDiff(
  oldText: string,
  newText: string,
  contextLines: number = DEFAULT_DIFF_CONTEXT_LINES,
  maxOutputLines: number = DEFAULT_MAX_DIFF_PREVIEW_LINES,
  maxOutputChars: number = DEFAULT_MAX_DIFF_PREVIEW_CHARS
): TextDiffResult {
  const result = new TextDiffResult()
  const oldLines = splitNormalizedLines(oldText)
  const newLines = splitNormalizedLines(newText)

  let prefix = 0
  while (prefix < oldLines.length && prefix < newLines.length && oldLines[prefix] === newLines[prefix]) {
    prefix++
  }
  if (prefix === oldLines.length && prefix === newLines.length) {
    return result
  }

  let oldEnd = oldLines.length - 1
  let newEnd = newLines.length - 1
  while (oldEnd >= prefix && newEnd >= prefix && oldLines[oldEnd] === newLines[newEnd]) {
    oldEnd--
    newEnd--
  }

  // Include bounded context around the changed core so hunks look clean without scanning entire huge files.
  const preContextStart = Math.max(0, prefix - contextLines)
  const postOldEnd = Math.min(oldLines.length - 1, oldEnd + contextLines)
  const postNewEnd = Math.min(newLines.length - 1, newEnd + contextLines)

  const allOps: RawEditOp[] = []
  for (let idx = preContextStart; idx < prefix; idx++) {
    allOps.push(new RawEditOp('equal', oldLines[idx], idx + 1, idx + 1))
  }

  const midOps = buildEditOpsForWindow(
    oldLines.slice(prefix, oldEnd + 1),
    newLines.slice(prefix, newEnd + 1),
    prefix,
    prefix
  )
  for (let k = 0; k < midOps.length; k++) {
    if (midOps[k].kind === 'add') {
      result.addedLines++
    } else if (midOps[k].kind === 'del') {
      result.removedLines++
    }
    allOps.push(midOps[k])
  }

  const suffixCount = Math.min(postOldEnd - oldEnd, postNewEnd - newEnd)
  for (let s = 1; s <= suffixCount; s++) {
    allOps.push(new RawEditOp('equal', oldLines[oldEnd + s], oldEnd + s + 1, newEnd + s + 1))
  }

  // Group into unified diff hunks separated when > 2 * contextLines equal lines appear in between.
  const changeIndices: number[] = []
  for (let idx = 0; idx < allOps.length; idx++) {
    if (allOps[idx].kind !== 'equal') {
      changeIndices.push(idx)
    }
  }
  if (changeIndices.length === 0) {
    return result
  }

  const formattedLines: string[] = []
  let groupFirstChange = changeIndices[0]
  let groupLastChange = changeIndices[0]

  const flushHunk = (firstChangeIdx: number, lastChangeIdx: number): void => {
    const startIdx = Math.max(0, firstChangeIdx - contextLines)
    const endIdx = Math.min(allOps.length - 1, lastChangeIdx + contextLines)
    let oldCount = 0
    let newCount = 0
    let oldStart = allOps[startIdx].oldLineNo
    let newStart = allOps[startIdx].newLineNo
    for (let idx = startIdx; idx <= endIdx; idx++) {
      const op = allOps[idx]
      if (op.kind === 'equal') {
        oldCount++
        newCount++
      } else if (op.kind === 'del') {
        oldCount++
      } else {
        newCount++
      }
    }
    if (oldCount === 0) {
      oldStart = Math.max(0, oldStart)
    }
    if (newCount === 0) {
      newStart = Math.max(0, newStart)
    }
    formattedLines.push(`@@ -${oldStart},${oldCount} +${newStart},${newCount} @@`)
    for (let idx = startIdx; idx <= endIdx; idx++) {
      const op = allOps[idx]
      if (op.kind === 'equal') {
        formattedLines.push(` ${op.text}`)
      } else if (op.kind === 'del') {
        formattedLines.push(`-${op.text}`)
      } else {
        formattedLines.push(`+${op.text}`)
      }
    }
  }

  for (let c = 1; c < changeIndices.length; c++) {
    const idx = changeIndices[c]
    if (idx - groupLastChange <= contextLines * 2 + 1) {
      groupLastChange = idx
    } else {
      flushHunk(groupFirstChange, groupLastChange)
      groupFirstChange = idx
      groupLastChange = idx
    }
  }
  flushHunk(groupFirstChange, groupLastChange)

  const bounded = formatPreviewWithLimits(formattedLines, maxOutputLines, maxOutputChars)
  result.diffPreview = bounded.preview
  result.truncated = bounded.truncated
  return result
}

function formatByteCount(bytes: number): string {
  if (bytes < 1024) {
    return `${bytes} B`
  }
  if (bytes < 1024 * 1024) {
    return `${(bytes / 1024).toFixed(1)} KB`
  }
  return `${(bytes / (1024 * 1024)).toFixed(2)} MB`
}

export function computeWorkspaceDiff(
  beforeItems: WorkspaceFileSnapshotItem[],
  afterItems: WorkspaceFileSnapshotItem[],
  maxPreviewLines: number = DEFAULT_MAX_DIFF_PREVIEW_LINES,
  maxPreviewChars: number = DEFAULT_MAX_DIFF_PREVIEW_CHARS
): WorkspaceDiffSummary {
  const summary = new WorkspaceDiffSummary()
  const beforeMap = new Map<string, WorkspaceFileSnapshotItem>()
  const afterMap = new Map<string, WorkspaceFileSnapshotItem>()
  const allPathsSet = new Set<string>()

  for (let i = 0; i < beforeItems.length; i++) {
    beforeMap.set(beforeItems[i].path, beforeItems[i])
    allPathsSet.add(beforeItems[i].path)
  }
  for (let i = 0; i < afterItems.length; i++) {
    afterMap.set(afterItems[i].path, afterItems[i])
    allPathsSet.add(afterItems[i].path)
  }

  const sortedPaths = Array.from(allPathsSet)
  sortedPaths.sort((a: string, b: string): number => a.localeCompare(b))

  for (let i = 0; i < sortedPaths.length; i++) {
    const path = sortedPaths[i]
    const prev = beforeMap.get(path)
    const next = afterMap.get(path)

    if (prev === undefined && next !== undefined) {
      const change = new WorkspaceFileChange()
      change.path = path
      change.kind = 'added'
      change.mimeType = next.mimeType
      change.beforeSize = 0
      change.afterSize = next.size
      if (next.text === undefined) {
        change.binary = true
        change.diffPreview = `[Binary file added · ${next.mimeType} · ${formatByteCount(next.size)}]`
      } else {
        const diff = buildAddedTextDiff(next.text, maxPreviewLines, maxPreviewChars)
        change.addedLines = diff.addedLines
        change.removedLines = 0
        change.diffPreview = diff.diffPreview
        change.diffTruncated = diff.truncated
      }
      summary.changes.push(change)
      summary.addedCount++
      summary.totalAddedLines += change.addedLines
      continue
    }

    if (prev !== undefined && next === undefined) {
      const change = new WorkspaceFileChange()
      change.path = path
      change.kind = 'deleted'
      change.mimeType = prev.mimeType
      change.beforeSize = prev.size
      change.afterSize = 0
      if (prev.text === undefined) {
        change.binary = true
        change.diffPreview = `[Binary file deleted · ${prev.mimeType} · ${formatByteCount(prev.size)}]`
      } else {
        const diff = buildDeletedTextDiff(prev.text, maxPreviewLines, maxPreviewChars)
        change.addedLines = 0
        change.removedLines = diff.removedLines
        change.diffPreview = diff.diffPreview
        change.diffTruncated = diff.truncated
      }
      summary.changes.push(change)
      summary.deletedCount++
      summary.totalRemovedLines += change.removedLines
      continue
    }

    if (prev !== undefined && next !== undefined && !areWorkspaceBytesEqual(prev.bytes, next.bytes)) {
      const change = new WorkspaceFileChange()
      change.path = path
      change.kind = 'modified'
      change.mimeType = next.mimeType
      change.beforeSize = prev.size
      change.afterSize = next.size
      if (prev.text === undefined || next.text === undefined) {
        change.binary = true
        change.diffPreview =
          `[Binary file updated · ${next.mimeType} · ${formatByteCount(prev.size)} -> ${formatByteCount(next.size)}]`
      } else {
        const diff = computeUnifiedTextDiff(
          prev.text,
          next.text,
          DEFAULT_DIFF_CONTEXT_LINES,
          maxPreviewLines,
          maxPreviewChars
        )
        change.addedLines = diff.addedLines
        change.removedLines = diff.removedLines
        change.diffPreview = diff.diffPreview
        change.diffTruncated = diff.truncated
      }
      summary.changes.push(change)
      summary.modifiedCount++
      summary.totalAddedLines += change.addedLines
      summary.totalRemovedLines += change.removedLines
    }
  }

  return summary
}

export function parseDiffPreviewLines(diffPreview: string): WorkspaceDiffDisplayLine[] {
  const trimmed = diffPreview.trimEnd()
  if (trimmed === '') {
    return []
  }
  const rawLines = trimmed.split('\n')
  const result: WorkspaceDiffDisplayLine[] = []
  for (let i = 0; i < rawLines.length; i++) {
    const line = rawLines[i]
    if (line.startsWith('@@')) {
      result.push(new WorkspaceDiffDisplayLine('hunk', line))
    } else if (line.startsWith('[Binary ') || line.startsWith('... (')) {
      result.push(new WorkspaceDiffDisplayLine('meta', line))
    } else if (line.startsWith('+')) {
      result.push(new WorkspaceDiffDisplayLine('add', line))
    } else if (line.startsWith('-')) {
      result.push(new WorkspaceDiffDisplayLine('del', line))
    } else {
      result.push(new WorkspaceDiffDisplayLine('context', line))
    }
  }
  return result
}

export function parseStructuredGitDiff(rawDiff: string): StructuredDiffLine[] {
  const normalized = rawDiff.replace(/\r\n/g, '\n').trimEnd()
  if (normalized === '') {
    return []
  }
  const lines = normalized.split('\n')
  const result: StructuredDiffLine[] = []
  let oldLine = 1
  let newLine = 1
  let inHunk = false
  let hasEmittedCodeLine = false

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i]
    if (line.startsWith('diff --git')) {
      inHunk = false
      continue
    }
    if (line.startsWith('[Binary ') || line.startsWith('... (')) {
      result.push(new StructuredDiffLine('meta', line, 0, 0))
      continue
    }
    if (line.startsWith('@@')) {
      inHunk = true
      const match = /@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@/.exec(line)
      if (match !== null) {
        oldLine = Math.max(1, Number.parseInt(match[1], 10))
        newLine = Math.max(1, Number.parseInt(match[2], 10))
      }
      if (hasEmittedCodeLine) {
        result.push(new StructuredDiffLine('hunk', line, 0, 0))
      }
      continue
    }
    if (!inHunk) {
      if (line.startsWith('--- ') || line.startsWith('+++ ') || line.startsWith('index ')) {
        continue
      }
      // Tolerate hunk-less diff snippets by treating +/-/context directly.
      inHunk = true
    }
    if (line.startsWith('\\ No newline')) {
      continue
    }
    if (line.startsWith('+')) {
      result.push(new StructuredDiffLine('addition', line.substring(1), 0, newLine++))
      hasEmittedCodeLine = true
    } else if (line.startsWith('-')) {
      result.push(new StructuredDiffLine('deletion', line.substring(1), oldLine++, 0))
      hasEmittedCodeLine = true
    } else {
      const clean = line.startsWith(' ') ? line.substring(1) : line
      result.push(new StructuredDiffLine('context', clean, oldLine++, newLine++))
      hasEmittedCodeLine = true
    }
  }
  return result
}

export function buildSplitDiffRows(lines: StructuredDiffLine[]): SplitDiffRow[] {
  const rows: SplitDiffRow[] = []
  let idx = 0
  while (idx < lines.length) {
    const current = lines[idx]
    if (current.type === 'hunk' || current.type === 'meta') {
      const metaRow = new SplitDiffRow()
      metaRow.isMeta = true
      metaRow.metaKind = current.type
      metaRow.metaText = current.content
      rows.push(metaRow)
      idx++
      continue
    }
    if (current.type === 'context') {
      const ctxRow = new SplitDiffRow()
      ctxRow.leftType = 'context'
      ctxRow.leftLineNumber = current.oldLineNumber
      ctxRow.leftContent = current.content
      ctxRow.rightType = 'context'
      ctxRow.rightLineNumber = current.newLineNumber
      ctxRow.rightContent = current.content
      rows.push(ctxRow)
      idx++
      continue
    }
    const dels: StructuredDiffLine[] = []
    while (idx < lines.length && lines[idx].type === 'deletion') {
      dels.push(lines[idx])
      idx++
    }
    const adds: StructuredDiffLine[] = []
    while (idx < lines.length && lines[idx].type === 'addition') {
      adds.push(lines[idx])
      idx++
    }
    const pairCount = Math.max(dels.length, adds.length)
    for (let k = 0; k < pairCount; k++) {
      const row = new SplitDiffRow()
      if (k < dels.length) {
        row.leftType = 'deletion'
        row.leftLineNumber = dels[k].oldLineNumber
        row.leftContent = dels[k].content
      } else {
        row.leftType = 'empty'
      }
      if (k < adds.length) {
        row.rightType = 'addition'
        row.rightLineNumber = adds[k].newLineNumber
        row.rightContent = adds[k].content
      } else {
        row.rightType = 'empty'
      }
      rows.push(row)
    }
  }
  return rows
}

export function inferDiffLanguageBadge(path: string): string {
  const trimmed = path.trim()
  const base = trimmed.substring(trimmed.lastIndexOf('/') + 1)
  const dot = base.lastIndexOf('.')
  if (dot < 0 || dot === base.length - 1) {
    return 'TEXT'
  }
  const ext = base.substring(dot + 1).toLowerCase()
  switch (ext) {
    case 'py':
      return 'PYTHON'
    case 'ts':
    case 'ets':
      return ext.toUpperCase()
    case 'tsx':
      return 'TSX'
    case 'js':
    case 'mjs':
    case 'cjs':
      return 'JS'
    case 'jsx':
      return 'JSX'
    case 'json':
    case 'json5':
      return 'JSON'
    case 'md':
    case 'markdown':
      return 'MD'
    case 'sh':
    case 'bash':
    case 'zsh':
      return 'SHELL'
    case 'yml':
    case 'yaml':
      return 'YAML'
    case 'htm':
    case 'html':
      return 'HTML'
    default:
      return ext.length <= 8 ? ext.toUpperCase() : 'CODE'
  }
}

export function summarizeWorkspaceChangesText(changes: WorkspaceFileChange[], isZh: boolean): string {
  if (changes.length === 0) {
    return ''
  }
  let added = 0
  let modified = 0
  let deleted = 0
  let plusLines = 0
  let minusLines = 0
  for (let i = 0; i < changes.length; i++) {
    const c = changes[i]
    if (c.kind === 'added') {
      added++
    } else if (c.kind === 'deleted') {
      deleted++
    } else {
      modified++
    }
    plusLines += c.addedLines
    minusLines += c.removedLines
  }
  const parts: string[] = []
  if (added > 0) {
    parts.push(isZh ? `新增 ${added}` : `${added} added`)
  }
  if (modified > 0) {
    parts.push(isZh ? `修改 ${modified}` : `${modified} modified`)
  }
  if (deleted > 0) {
    parts.push(isZh ? `删除 ${deleted}` : `${deleted} deleted`)
  }
  const lineTokens: string[] = []
  if (plusLines > 0) {
    lineTokens.push(`+${plusLines}`)
  }
  if (minusLines > 0) {
    lineTokens.push(`-${minusLines}`)
  }
  const linePart = lineTokens.length > 0 ? ` (${lineTokens.join(' ')})` : ''
  return `${parts.join(' · ')}${linePart}`
}
