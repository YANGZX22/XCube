import { util } from '@kit.ArkTS'
import { decodeWorkspaceText } from '../../utils/WorkspaceFileCodec'
import { computeSha1Hex } from './TerminalDevToolsEngine'
import { ShellCommandOutput } from './PosixShellEngine'
import {
  globPatternToRegExp,
  readSessionGitStateJson,
  TerminalVirtualFs,
  VIRTUAL_WORKSPACE_ROOT,
  writeSessionGitStateJson
} from './TerminalVirtualFs'

class GitBlobJson {
  hash: string = ''
  encoding: string = 'utf8'
  data: string = ''
  size: number = 0
}

class GitTreeEntryJson {
  path: string = ''
  blobHash: string = ''
  mode: number = 0o644

  constructor(path: string = '', blobHash: string = '', mode: number = 0o644) {
    this.path = path
    this.blobHash = blobHash
    this.mode = mode
  }
}

class GitCommitJson {
  hash: string = ''
  parents: string[] = []
  authorName: string = 'Sandbox Developer'
  authorEmail: string = 'sandbox@xcube.local'
  timestampSec: number = 0
  message: string = ''
  tree: GitTreeEntryJson[] = []
}

class GitStashJson {
  message: string = ''
  baseCommit: string = ''
  branch: string = 'main'
  worktree: GitTreeEntryJson[] = []
  index: GitTreeEntryJson[] = []
}

class GitRepoStateJson {
  initialized: boolean = false
  headSymbolic: string = 'main'
  headDetachedHash: string = ''
  branches: Record<string, string> = {}
  tags: Record<string, string> = {}
  config: Record<string, string> = {}
  index: GitTreeEntryJson[] = []
  commits: GitCommitJson[] = []
  blobs: GitBlobJson[] = []
  stashes: GitStashJson[] = []
}

class ThreeWayMergeResult {
  mergedText: string = ''
  hasConflict: boolean = false

  constructor(mergedText: string, hasConflict: boolean) {
    this.mergedText = mergedText
    this.hasConflict = hasConflict
  }
}

class UnifiedDiffBlockResult {
  patchText: string = ''
  insertions: number = 0
  deletions: number = 0
}

class GitEngineRuntime {
  readonly vfs: TerminalVirtualFs
  readonly cwd: string
  state: GitRepoStateJson
  private blobMap: Map<string, GitBlobJson> = new Map()
  private commitMap: Map<string, GitCommitJson> = new Map()

  constructor(vfs: TerminalVirtualFs, cwd: string) {
    this.vfs = vfs
    this.cwd = cwd
    this.state = this.loadState()
    this.rebuildLookups()
  }

  private loadState(): GitRepoStateJson {
    const raw = readSessionGitStateJson(this.vfs.sessionId, this.vfs.workspace)
    if (raw.trim() === '') {
      return new GitRepoStateJson()
    }
    try {
      const parsed = JSON.parse(raw) as GitRepoStateJson
      const norm = new GitRepoStateJson()
      norm.initialized = parsed.initialized === true
      norm.headSymbolic = typeof parsed.headSymbolic === 'string' ? parsed.headSymbolic : 'main'
      norm.headDetachedHash = typeof parsed.headDetachedHash === 'string' ? parsed.headDetachedHash : ''
      norm.branches = parsed.branches ?? {}
      norm.tags = parsed.tags ?? {}
      norm.config = parsed.config ?? {}
      norm.index = Array.isArray(parsed.index) ? parsed.index : []
      norm.commits = Array.isArray(parsed.commits) ? parsed.commits : []
      norm.blobs = Array.isArray(parsed.blobs) ? parsed.blobs : []
      norm.stashes = Array.isArray(parsed.stashes) ? parsed.stashes : []
      return norm
    } catch (_e) {
      return new GitRepoStateJson()
    }
  }

  private rebuildLookups(): void {
    this.blobMap.clear()
    for (let i = 0; i < this.state.blobs.length; i++) {
      this.blobMap.set(this.state.blobs[i].hash, this.state.blobs[i])
    }
    this.commitMap.clear()
    for (let i = 0; i < this.state.commits.length; i++) {
      this.commitMap.set(this.state.commits[i].hash, this.state.commits[i])
    }
  }

  save(): void {
    writeSessionGitStateJson(this.vfs.sessionId, JSON.stringify(this.state), this.vfs.workspace)
  }

  ensureRepo(): void {
    if (!this.state.initialized) {
      throw new Error('fatal: not a git repository (or any of the parent directories): .git')
    }
  }

  storeBlob(bytes: Uint8Array): string {
    const header = new util.TextEncoder().encodeInto(`blob ${bytes.byteLength}\0`)
    const full = new Uint8Array(header.byteLength + bytes.byteLength)
    full.set(header, 0)
    full.set(bytes, header.byteLength)
    const hash = computeSha1Hex(full)
    if (!this.blobMap.has(hash)) {
      const blob = new GitBlobJson()
      blob.hash = hash
      blob.size = bytes.byteLength
      const txt = decodeWorkspaceText(bytes, 'blob.txt')
      if (txt !== undefined) {
        blob.encoding = 'utf8'
        blob.data = txt
      } else {
        blob.encoding = 'base64'
        blob.data = new util.Base64Helper().encodeToStringSync(bytes)
      }
      this.state.blobs.push(blob)
      this.blobMap.set(hash, blob)
    }
    return hash
  }

  computeBlobHashOnly(bytes: Uint8Array): string {
    const header = new util.TextEncoder().encodeInto(`blob ${bytes.byteLength}\0`)
    const full = new Uint8Array(header.byteLength + bytes.byteLength)
    full.set(header, 0)
    full.set(bytes, header.byteLength)
    return computeSha1Hex(full)
  }

  readBlobBytes(hash: string): Uint8Array {
    const b = this.blobMap.get(hash)
    if (b === undefined) {
      throw new Error(`fatal: missing git blob object ${hash}`)
    }
    if (b.encoding === 'base64') {
      return new util.Base64Helper().decodeSync(b.data)
    }
    return new util.TextEncoder().encodeInto(b.data)
  }

  readBlobText(hash: string): string | null {
    const b = this.blobMap.get(hash)
    if (b === undefined) return null
    if (b.encoding === 'utf8') return b.data
    return null
  }

  getHeadCommitHash(): string {
    if (this.state.headSymbolic !== '') {
      return this.state.branches[this.state.headSymbolic] ?? ''
    }
    return this.state.headDetachedHash
  }

  getCommit(hash: string): GitCommitJson | null {
    if (hash === '') return null
    return this.commitMap.get(hash) ?? null
  }

  resolveRev(revSpec: string): string {
    const spec = revSpec.trim()
    if (spec === '' || spec === 'HEAD' || spec === '@') {
      const h = this.getHeadCommitHash()
      if (h === '') throw new Error(`fatal: ambiguous argument '${revSpec}': unborn HEAD`)
      return h
    }

    // Handle rev~N or rev^
    const tildeMatch = /^(.+?)(~(\d*)|\^(\d*))$/.exec(spec)
    if (tildeMatch !== null) {
      const baseHash = this.resolveRev(tildeMatch[1])
      let cur = baseHash
      if (tildeMatch[2].startsWith('~')) {
        const steps = tildeMatch[3] === '' ? 1 : Number.parseInt(tildeMatch[3], 10)
        for (let s = 0; s < steps; s++) {
          const c = this.getCommit(cur)
          if (c === null || c.parents.length === 0) {
            throw new Error(`fatal: ambiguous argument '${spec}': unknown ancestor`)
          }
          cur = c.parents[0]
        }
        return cur
      }
      const parentIdx = tildeMatch[4] === '' ? 1 : Number.parseInt(tildeMatch[4], 10)
      const c = this.getCommit(cur)
      if (parentIdx === 0) return cur
      if (c === null || parentIdx > c.parents.length) {
        throw new Error(`fatal: ambiguous argument '${spec}': unknown parent`)
      }
      return c.parents[parentIdx - 1]
    }

    if (this.state.branches[spec] !== undefined && this.state.branches[spec] !== '') {
      return this.state.branches[spec]
    }
    if (this.state.tags[spec] !== undefined) {
      return this.state.tags[spec]
    }
    if (this.commitMap.has(spec)) {
      return spec
    }
    if (/^[0-9a-fA-F]{4,40}$/.test(spec)) {
      const lower = spec.toLowerCase()
      const matches: string[] = []
      for (let i = 0; i < this.state.commits.length; i++) {
        if (this.state.commits[i].hash.startsWith(lower)) {
          matches.push(this.state.commits[i].hash)
        }
      }
      if (matches.length === 1) return matches[0]
      if (matches.length > 1) throw new Error(`fatal: short SHA1 ${spec} is ambiguous`)
    }
    throw new Error(`fatal: ambiguous argument '${spec}': unknown revision or path not in the working tree`)
  }

  toRepoRelPath(rawArg: string): string {
    const resolved = this.vfs.resolve(rawArg, this.cwd)
    if (resolved.space !== 'workspace') {
      throw new Error(`fatal: '${rawArg}' is outside repository at '${VIRTUAL_WORKSPACE_ROOT}'`)
    }
    return resolved.relativePath
  }

  loadGitignoreRules(): RegExp[] {
    const regs: RegExp[] = []
    if (!this.vfs.isFile(`${VIRTUAL_WORKSPACE_ROOT}/.gitignore`, VIRTUAL_WORKSPACE_ROOT)) {
      return regs
    }
    const text = this.vfs.tryReadText(`${VIRTUAL_WORKSPACE_ROOT}/.gitignore`, VIRTUAL_WORKSPACE_ROOT) ?? ''
    const lines = text.split(/\r?\n/)
    for (let i = 0; i < lines.length; i++) {
      let pat = lines[i].trim()
      if (pat === '' || pat.startsWith('#') || pat.startsWith('!')) continue
      const isDirRule = pat.endsWith('/')
      if (isDirRule) pat = pat.substring(0, pat.length - 1)
      if (pat.startsWith('/')) {
        pat = pat.substring(1)
        regs.push(globPatternToRegExp(pat))
        if (isDirRule) regs.push(globPatternToRegExp(`${pat}/**`))
      } else {
        regs.push(globPatternToRegExp(pat))
        regs.push(globPatternToRegExp(`**/${pat}`))
        if (isDirRule) {
          regs.push(globPatternToRegExp(`${pat}/**`))
          regs.push(globPatternToRegExp(`**/${pat}/**`))
        }
      }
    }
    return regs
  }

  isIgnored(relPath: string, ignoreRegs: RegExp[]): boolean {
    for (let i = 0; i < ignoreRegs.length; i++) {
      if (ignoreRegs[i].test(relPath)) return true
    }
    return false
  }

  getIndexMap(): Map<string, GitTreeEntryJson> {
    const m = new Map<string, GitTreeEntryJson>()
    for (let i = 0; i < this.state.index.length; i++) {
      m.set(this.state.index[i].path, this.state.index[i])
    }
    return m
  }

  setIndexFromMap(m: Map<string, GitTreeEntryJson>): void {
    const keys = Array.from(m.keys()).sort()
    const list: GitTreeEntryJson[] = []
    for (let i = 0; i < keys.length; i++) {
      list.push(m.get(keys[i])!)
    }
    this.state.index = list
  }

  getHeadTreeMap(): Map<string, GitTreeEntryJson> {
    const m = new Map<string, GitTreeEntryJson>()
    const h = this.getHeadCommitHash()
    const c = this.getCommit(h)
    if (c === null) return m
    for (let i = 0; i < c.tree.length; i++) {
      m.set(c.tree[i].path, c.tree[i])
    }
    return m
  }

  getCommitTreeMap(commitHash: string): Map<string, GitTreeEntryJson> {
    const m = new Map<string, GitTreeEntryJson>()
    const c = this.getCommit(commitHash)
    if (c === null) return m
    for (let i = 0; i < c.tree.length; i++) {
      m.set(c.tree[i].path, c.tree[i])
    }
    return m
  }

  readWorktreeMap(): Map<string, Uint8Array> {
    const out = new Map<string, Uint8Array>()
    const files = this.vfs.listWorkspaceFiles()
    for (let i = 0; i < files.length; i++) {
      const p = files[i].path
      out.set(p, this.vfs.readBytes(`${VIRTUAL_WORKSPACE_ROOT}/${p}`, VIRTUAL_WORKSPACE_ROOT))
    }
    return out
  }

  writeTreeToWorktree(targetTree: Map<string, GitTreeEntryJson>, previousTracked: Set<string>): void {
    // Remove previously tracked files that are absent in targetTree
    previousTracked.forEach((oldPath: string) => {
      if (!targetTree.has(oldPath)) {
        this.vfs.remove(`${VIRTUAL_WORKSPACE_ROOT}/${oldPath}`, VIRTUAL_WORKSPACE_ROOT, false, true)
      }
    })
    targetTree.forEach((entry: GitTreeEntryJson, path: string) => {
      const fullPath = `${VIRTUAL_WORKSPACE_ROOT}/${path}`
      const slash = path.lastIndexOf('/')
      if (slash > 0) {
        this.vfs.mkdir(`${VIRTUAL_WORKSPACE_ROOT}/${path.substring(0, slash)}`, VIRTUAL_WORKSPACE_ROOT, true)
      }
      this.vfs.writeBytes(fullPath, VIRTUAL_WORKSPACE_ROOT, this.readBlobBytes(entry.blobHash))
      if ((entry.mode & 0o111) !== 0) {
        this.vfs.chmod(fullPath, VIRTUAL_WORKSPACE_ROOT, entry.mode.toString(8), false)
      }
    })
  }
}

function splitLinesForDiff(text: string): string[] {
  if (text === '') return []
  const norm = text.replace(/\r\n/g, '\n')
  const body = norm.endsWith('\n') ? norm.substring(0, norm.length - 1) : norm
  return body.split('\n')
}

function buildUnifiedDiffForText(
  pathA: string,
  textA: string | null,
  pathB: string,
  textB: string | null
): UnifiedDiffBlockResult {
  const res = new UnifiedDiffBlockResult()
  if (textA === textB) return res
  if ((textA !== null && textA === '__BINARY__') || (textB !== null && textB === '__BINARY__')) {
    res.patchText = `diff --git a/${pathA} b/${pathB}\nBinary files a/${pathA} and b/${pathB} differ\n`
    return res
  }

  const linesA = textA !== null ? splitLinesForDiff(textA) : []
  const linesB = textB !== null ? splitLinesForDiff(textB) : []
  const m = linesA.length
  const n = linesB.length

  // LCS matrix for accurate unified hunks (fallback to prefix/suffix trim on very large files)
  let prefix = 0
  while (prefix < m && prefix < n && linesA[prefix] === linesB[prefix]) {
    prefix++
  }
  let suffix = 0
  while (m - 1 - suffix >= prefix && n - 1 - suffix >= prefix && linesA[m - 1 - suffix] === linesB[n - 1 - suffix]) {
    suffix++
  }

  const midM = m - prefix - suffix
  const midN = n - prefix - suffix

  class DiffOp {
    op: ' ' | '+' | '-' = ' '
    line: string = ''
    oldIdx: number = 0
    newIdx: number = 0

    constructor(op: ' ' | '+' | '-', line: string, oldIdx: number, newIdx: number) {
      this.op = op
      this.line = line
      this.oldIdx = oldIdx
      this.newIdx = newIdx
    }
  }

  const ops: DiffOp[] = []
  for (let i = 0; i < prefix; i++) {
    ops.push(new DiffOp(' ', linesA[i], i + 1, i + 1))
  }

  if (midM * midN <= 250000) {
    const width = midN + 1
    const dp = new Int32Array((midM + 1) * width)
    for (let i = midM - 1; i >= 0; i--) {
      for (let j = midN - 1; j >= 0; j--) {
        if (linesA[prefix + i] === linesB[prefix + j]) {
          dp[i * width + j] = dp[(i + 1) * width + (j + 1)] + 1
        } else {
          const down = dp[(i + 1) * width + j]
          const right = dp[i * width + (j + 1)]
          dp[i * width + j] = down >= right ? down : right
        }
      }
    }
    let i = 0
    let j = 0
    while (i < midM && j < midN) {
      if (linesA[prefix + i] === linesB[prefix + j]) {
        ops.push(new DiffOp(' ', linesA[prefix + i], prefix + i + 1, prefix + j + 1))
        i++
        j++
      } else if (dp[(i + 1) * width + j] >= dp[i * width + (j + 1)]) {
        ops.push(new DiffOp('-', linesA[prefix + i], prefix + i + 1, prefix + j + 1))
        res.deletions++
        i++
      } else {
        ops.push(new DiffOp('+', linesB[prefix + j], prefix + i + 1, prefix + j + 1))
        res.insertions++
        j++
      }
    }
    while (i < midM) {
      ops.push(new DiffOp('-', linesA[prefix + i], prefix + i + 1, prefix + j + 1))
      res.deletions++
      i++
    }
    while (j < midN) {
      ops.push(new DiffOp('+', linesB[prefix + j], prefix + i + 1, prefix + j + 1))
      res.insertions++
      j++
    }
  } else {
    for (let i = 0; i < midM; i++) {
      ops.push(new DiffOp('-', linesA[prefix + i], prefix + i + 1, prefix + 1))
      res.deletions++
    }
    for (let j = 0; j < midN; j++) {
      ops.push(new DiffOp('+', linesB[prefix + j], prefix + midM + 1, prefix + j + 1))
      res.insertions++
    }
  }

  for (let s = 0; s < suffix; s++) {
    ops.push(new DiffOp(' ', linesA[m - suffix + s], m - suffix + s + 1, n - suffix + s + 1))
  }

  // Group changed ops with 3 lines of context into unified hunks
  const contextRadius = 3
  const changeIndices: number[] = []
  for (let k = 0; k < ops.length; k++) {
    if (ops[k].op !== ' ') changeIndices.push(k)
  }
  if (changeIndices.length === 0) return res

  const outLines: string[] = []
  outLines.push(`diff --git a/${pathA} b/${pathB}`)
  if (textA === null) outLines.push('new file mode 100644')
  else if (textB === null) outLines.push('deleted file mode 100644')
  outLines.push(`--- ${textA === null ? '/dev/null' : `a/${pathA}`}`)
  outLines.push(`+++ ${textB === null ? '/dev/null' : `b/${pathB}`}`)

  let cIdx = 0
  while (cIdx < changeIndices.length) {
    const startOp = Math.max(0, changeIndices[cIdx] - contextRadius)
    let endOp = Math.min(ops.length - 1, changeIndices[cIdx] + contextRadius)
    while (cIdx + 1 < changeIndices.length && changeIndices[cIdx + 1] - contextRadius <= endOp + 1) {
      cIdx++
      endOp = Math.min(ops.length - 1, changeIndices[cIdx] + contextRadius)
    }

    let oldCount = 0
    let newCount = 0
    let oldStart = 0
    let newStart = 0
    for (let k = startOp; k <= endOp; k++) {
      if (ops[k].op !== '+') {
        if (oldStart === 0) oldStart = ops[k].oldIdx
        oldCount++
      }
      if (ops[k].op !== '-') {
        if (newStart === 0) newStart = ops[k].newIdx
        newCount++
      }
    }
    if (oldCount === 0) oldStart = 0
    if (newCount === 0) newStart = 0

    outLines.push(`@@ -${oldStart},${oldCount} +${newStart},${newCount} @@`)
    for (let k = startOp; k <= endOp; k++) {
      outLines.push(`${ops[k].op}${ops[k].line}`)
    }
    cIdx++
  }

  res.patchText = `${outLines.join('\n')}\n`
  return res
}

function mergeThreeWayLines(
  baseText: string,
  oursText: string,
  theirsText: string,
  oursLabel: string,
  theirsLabel: string
): ThreeWayMergeResult {
  if (oursText === theirsText) return new ThreeWayMergeResult(oursText, false)
  if (baseText === oursText) return new ThreeWayMergeResult(theirsText, false)
  if (baseText === theirsText) return new ThreeWayMergeResult(oursText, false)

  const baseLines = splitLinesForDiff(baseText)
  const ourLines = splitLinesForDiff(oursText)
  const theirLines = splitLinesForDiff(theirsText)

  // Simple line-aligned region merge when line count matches or prefix/suffix shares clean regions
  let pre = 0
  while (
    pre < baseLines.length &&
    pre < ourLines.length &&
    pre < theirLines.length &&
    baseLines[pre] === ourLines[pre] &&
    baseLines[pre] === theirLines[pre]
  ) {
    pre++
  }

  let suf = 0
  while (
    baseLines.length - 1 - suf >= pre &&
    ourLines.length - 1 - suf >= pre &&
    theirLines.length - 1 - suf >= pre &&
    baseLines[baseLines.length - 1 - suf] === ourLines[ourLines.length - 1 - suf] &&
    baseLines[baseLines.length - 1 - suf] === theirLines[theirLines.length - 1 - suf]
  ) {
    suf++
  }

  const baseMid = baseLines.slice(pre, baseLines.length - suf)
  const ourMid = ourLines.slice(pre, ourLines.length - suf)
  const theirMid = theirLines.slice(pre, theirLines.length - suf)

  // Check if equal length and non-overlapping per-line edits
  if (baseMid.length === ourMid.length && baseMid.length === theirMid.length) {
    const mergedMid: string[] = []
    let conflict = false
    for (let i = 0; i < baseMid.length; i++) {
      if (ourMid[i] === theirMid[i]) mergedMid.push(ourMid[i])
      else if (ourMid[i] === baseMid[i]) mergedMid.push(theirMid[i])
      else if (theirMid[i] === baseMid[i]) mergedMid.push(ourMid[i])
      else {
        conflict = true
        break
      }
    }
    if (!conflict) {
      const full = baseLines.slice(0, pre).concat(mergedMid).concat(baseLines.slice(baseLines.length - suf))
      return new ThreeWayMergeResult(`${full.join('\n')}\n`, false)
    }
  }

  const out: string[] = []
  for (let i = 0; i < pre; i++) out.push(baseLines[i])
  out.push(`<<<<<<< ${oursLabel}`)
  for (let i = 0; i < ourMid.length; i++) out.push(ourMid[i])
  out.push('=======')
  for (let i = 0; i < theirMid.length; i++) out.push(theirMid[i])
  out.push(`>>>>>>> ${theirsLabel}`)
  for (let i = baseLines.length - suf; i < baseLines.length; i++) out.push(baseLines[i])
  return new ThreeWayMergeResult(`${out.join('\n')}\n`, true)
}

function findLowestCommonAncestor(rt: GitEngineRuntime, hashA: string, hashB: string): string {
  const ancestorsA = new Set<string>()
  const queueA: string[] = [hashA]
  while (queueA.length > 0) {
    const cur = queueA.shift()!
    if (ancestorsA.has(cur)) continue
    ancestorsA.add(cur)
    const c = rt.getCommit(cur)
    if (c !== null) {
      for (let i = 0; i < c.parents.length; i++) queueA.push(c.parents[i])
    }
  }

  const visitedB = new Set<string>()
  const queueB: string[] = [hashB]
  while (queueB.length > 0) {
    const cur = queueB.shift()!
    if (ancestorsA.has(cur)) return cur
    if (visitedB.has(cur)) continue
    visitedB.add(cur)
    const c = rt.getCommit(cur)
    if (c !== null) {
      for (let i = 0; i < c.parents.length; i++) queueB.push(c.parents[i])
    }
  }
  return ''
}

function isAncestorCommit(rt: GitEngineRuntime, ancestor: string, descendant: string): boolean {
  if (ancestor === '' || descendant === '') return false
  if (ancestor === descendant) return true
  const visited = new Set<string>()
  const queue: string[] = [descendant]
  while (queue.length > 0) {
    const cur = queue.shift()!
    if (cur === ancestor) return true
    if (visited.has(cur)) continue
    visited.add(cur)
    const c = rt.getCommit(cur)
    if (c !== null) {
      for (let i = 0; i < c.parents.length; i++) queue.push(c.parents[i])
    }
  }
  return false
}

function formatGitTimestamp(epochSec: number): string {
  const d = new Date(epochSec * 1000)
  const days: string[] = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
  const months: string[] = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
  const pad2 = (n: number): string => (n < 10 ? `0${n}` : `${n}`)
  const offMin = -d.getTimezoneOffset()
  const sign = offMin >= 0 ? '+' : '-'
  const abs = Math.abs(offMin)
  const tz = `${sign}${pad2(Math.floor(abs / 60))}${pad2(abs % 60)}`
  return `${days[d.getDay()]} ${months[d.getMonth()]} ${d.getDate()} ${pad2(d.getHours())}:${pad2(d.getMinutes())}:${pad2(d.getSeconds())} ${d.getFullYear()} ${tz}`
}

export function executeGitCommand(
  args: string[],
  vfs: TerminalVirtualFs,
  cwd: string
): ShellCommandOutput {
  // Handle global -C <dir> prefix before subcommand
  let effectiveCwd = cwd
  let cursor = 0
  while (cursor < args.length) {
    if (args[cursor] === '-C' && cursor + 1 < args.length) {
      effectiveCwd = vfs.resolve(args[cursor + 1], effectiveCwd).virtualPath
      cursor += 2
    } else if (args[cursor] === '--no-pager' || args[cursor] === '-p') {
      cursor++
    } else if (args[cursor] === '-c' && cursor + 1 < args.length) {
      cursor += 2
    } else {
      break
    }
  }

  if (cursor >= args.length || args[cursor] === '--help' || args[cursor] === '-h' || args[cursor] === 'help') {
    const help = [
      'usage: git [-C <path>] <command> [<args>]',
      '',
      '沙箱内置 Git 支持的常用子命令:',
      '  init, config, status, add, rm, mv, commit, log, diff, show',
      '  branch, checkout, switch, restore, reset, merge, tag, stash',
      '  clean, rev-parse, blame'
    ].join('\n')
    return new ShellCommandOutput(0, `${help}\n`, '')
  }

  const sub = args[cursor]
  const subArgs = args.slice(cursor + 1)

  if (sub === '--version' || sub === 'version') {
    return new ShellCommandOutput(0, 'git version 2.45.0 (xcube-sandbox)\n', '')
  }

  const rt = new GitEngineRuntime(vfs, effectiveCwd)

  try {
    if (sub === 'init') {
      let defaultBranch = 'main'
      let quiet = false
      for (let i = 0; i < subArgs.length; i++) {
        if ((subArgs[i] === '-b' || subArgs[i] === '--initial-branch') && i + 1 < subArgs.length) {
          defaultBranch = subArgs[++i]
        } else if (subArgs[i] === '-q' || subArgs[i] === '--quiet') {
          quiet = true
        }
      }
      const reinit = rt.state.initialized
      if (!reinit) {
        rt.state = new GitRepoStateJson()
        rt.state.initialized = true
        rt.state.headSymbolic = defaultBranch
        rt.state.branches[defaultBranch] = ''
        rt.state.config['user.name'] = 'Sandbox Developer'
        rt.state.config['user.email'] = 'sandbox@xcube.local'
      }
      rt.save()
      if (quiet) return new ShellCommandOutput(0, '', '')
      const msg = reinit
        ? `Reinitialized existing Git repository in ${VIRTUAL_WORKSPACE_ROOT}/.git/\n`
        : `Initialized empty Git repository in ${VIRTUAL_WORKSPACE_ROOT}/.git/\n`
      return new ShellCommandOutput(0, msg, '')
    }

    if (sub === 'config') {
      let listAll = false
      const pos: string[] = []
      for (let i = 0; i < subArgs.length; i++) {
        const a = subArgs[i]
        if (a === '-l' || a === '--list') listAll = true
        else if (a === '--global' || a === '--local' || a === '--get') { /* ok */ }
        else if (!a.startsWith('-')) pos.push(a)
      }
      if (listAll) {
        const keys = Object.keys(rt.state.config).sort()
        const lines = keys.map((k: string): string => `${k}=${rt.state.config[k]}`)
        return new ShellCommandOutput(0, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
      }
      if (pos.length === 1) {
        const val = rt.state.config[pos[0]]
        if (val === undefined) return new ShellCommandOutput(1, '', '')
        return new ShellCommandOutput(0, `${val}\n`, '')
      }
      if (pos.length >= 2) {
        rt.state.config[pos[0]] = pos[1]
        if (rt.state.initialized) rt.save()
        return new ShellCommandOutput(0, '', '')
      }
      return new ShellCommandOutput(0, '', '')
    }

    rt.ensureRepo()

    if (sub === 'status') {
      let shortFmt = false
      let showBranch = false
      for (let i = 0; i < subArgs.length; i++) {
        const a = subArgs[i]
        if (a === '-s' || a === '--short' || a === '--porcelain') shortFmt = true
        else if (a === '-b' || a === '--branch') showBranch = true
        else if (a === '-sb' || a === '-bs') { shortFmt = true; showBranch = true }
      }

      const headTree = rt.getHeadTreeMap()
      const indexMap = rt.getIndexMap()
      const worktree = rt.readWorktreeMap()
      const ignoreRegs = rt.loadGitignoreRules()

      const allPathsSet = new Set<string>()
      headTree.forEach((_v: GitTreeEntryJson, p: string) => allPathsSet.add(p))
      indexMap.forEach((_v: GitTreeEntryJson, p: string) => allPathsSet.add(p))
      worktree.forEach((_v: Uint8Array, p: string) => allPathsSet.add(p))
      const allPaths = Array.from(allPathsSet).sort()

      const stagedLines: string[] = []
      const unstagedLines: string[] = []
      const untrackedLines: string[] = []
      const shortLines: string[] = []

      for (let i = 0; i < allPaths.length; i++) {
        const p = allPaths[i]
        const headEntry = headTree.get(p)
        const idxEntry = indexMap.get(p)
        const wtBytes = worktree.get(p)
        const wtHash = wtBytes !== undefined ? rt.computeBlobHashOnly(wtBytes) : ''

        if (headEntry === undefined && idxEntry === undefined && wtBytes !== undefined) {
          if (!rt.isIgnored(p, ignoreRegs)) {
            untrackedLines.push(`\t${p}`)
            shortLines.push(`?? ${p}`)
          }
          continue
        }

        let x = ' '
        let y = ' '
        if (headEntry === undefined && idxEntry !== undefined) {
          x = 'A'
          stagedLines.push(`\tnew file:   ${p}`)
        } else if (headEntry !== undefined && idxEntry === undefined) {
          x = 'D'
          stagedLines.push(`\tdeleted:    ${p}`)
        } else if (headEntry !== undefined && idxEntry !== undefined && headEntry.blobHash !== idxEntry.blobHash) {
          x = 'M'
          stagedLines.push(`\tmodified:   ${p}`)
        }

        if (idxEntry !== undefined && wtBytes === undefined) {
          y = 'D'
          unstagedLines.push(`\tdeleted:    ${p}`)
        } else if (idxEntry !== undefined && wtBytes !== undefined && idxEntry.blobHash !== wtHash) {
          y = 'M'
          unstagedLines.push(`\tmodified:   ${p}`)
        }

        if (x !== ' ' || y !== ' ') {
          shortLines.push(`${x}${y} ${p}`)
        }
      }

      if (shortFmt) {
        const out: string[] = []
        if (showBranch) {
          const br = rt.state.headSymbolic !== '' ? rt.state.headSymbolic : `HEAD (no branch)`
          out.push(`## ${br}`)
        }
        for (let i = 0; i < shortLines.length; i++) out.push(shortLines[i])
        return new ShellCommandOutput(0, out.length > 0 ? `${out.join('\n')}\n` : '', '')
      }

      const out: string[] = []
      if (rt.state.headSymbolic !== '') {
        out.push(`On branch ${rt.state.headSymbolic}`)
        if (rt.getHeadCommitHash() === '') {
          out.push('\nNo commits yet\n')
        }
      } else {
        out.push(`HEAD detached at ${rt.state.headDetachedHash.substring(0, 7)}`)
      }

      if (stagedLines.length > 0) {
        out.push('Changes to be committed:')
        out.push('  (use "git restore --staged <file>..." to unstage)')
        for (let i = 0; i < stagedLines.length; i++) out.push(stagedLines[i])
        out.push('')
      }
      if (unstagedLines.length > 0) {
        out.push('Changes not staged for commit:')
        out.push('  (use "git add <file>..." to update what will be committed)')
        for (let i = 0; i < unstagedLines.length; i++) out.push(unstagedLines[i])
        out.push('')
      }
      if (untrackedLines.length > 0) {
        out.push('Untracked files:')
        out.push('  (use "git add <file>..." to include in what will be committed)')
        for (let i = 0; i < untrackedLines.length; i++) out.push(untrackedLines[i])
        out.push('')
      }
      if (stagedLines.length === 0 && unstagedLines.length === 0 && untrackedLines.length === 0) {
        out.push('nothing to commit, working tree clean')
      }
      return new ShellCommandOutput(0, `${out.join('\n')}\n`, '')
    }

    if (sub === 'add') {
      let addAll = false
      let updateTracked = false
      let forceIgnored = false
      const specs: string[] = []

      for (let i = 0; i < subArgs.length; i++) {
        const a = subArgs[i]
        if (a === '-A' || a === '--all') addAll = true
        else if (a === '-u' || a === '--update') updateTracked = true
        else if (a === '-f' || a === '--force') forceIgnored = true
        else if (a === '--') {
          for (let j = i + 1; j < subArgs.length; j++) specs.push(subArgs[j])
          break
        } else if (!a.startsWith('-')) {
          specs.push(a)
        }
      }

      if (!addAll && !updateTracked && specs.length === 0) {
        return new ShellCommandOutput(128, '', 'Nothing specified, nothing added.\n')
      }

      const indexMap = rt.getIndexMap()
      const worktree = rt.readWorktreeMap()
      const ignoreRegs = forceIgnored ? [] : rt.loadGitignoreRules()

      const stageWorktreeFile = (relPath: string, explicitMatch: boolean): void => {
        const bytes = worktree.get(relPath)
        if (bytes === undefined) {
          indexMap.delete(relPath)
          return
        }
        if (!explicitMatch && !indexMap.has(relPath) && rt.isIgnored(relPath, ignoreRegs)) {
          return
        }
        const blobHash = rt.storeBlob(bytes)
        const st = vfs.stat(`${VIRTUAL_WORKSPACE_ROOT}/${relPath}`, VIRTUAL_WORKSPACE_ROOT)
        const mode = st !== null && (st.mode & 0o111) !== 0 ? 0o755 : 0o644
        indexMap.set(relPath, new GitTreeEntryJson(relPath, blobHash, mode))
      }

      if (addAll) {
        worktree.forEach((_b: Uint8Array, p: string) => stageWorktreeFile(p, false))
        Array.from(indexMap.keys()).forEach((p: string) => {
          if (!worktree.has(p)) indexMap.delete(p)
        })
      } else if (updateTracked) {
        Array.from(indexMap.keys()).forEach((p: string) => {
          if (worktree.has(p)) stageWorktreeFile(p, true)
          else indexMap.delete(p)
        })
      } else {
        for (let s = 0; s < specs.length; s++) {
          const specRel = rt.toRepoRelPath(specs[s])
          if (specRel === '') {
            worktree.forEach((_b: Uint8Array, p: string) => stageWorktreeFile(p, false))
            Array.from(indexMap.keys()).forEach((p: string) => {
              if (!worktree.has(p)) indexMap.delete(p)
            })
            continue
          }
          let matchedAny = false
          const prefix = `${specRel}/`
          worktree.forEach((_b: Uint8Array, p: string) => {
            if (p === specRel) {
              stageWorktreeFile(p, true)
              matchedAny = true
            } else if (p.startsWith(prefix)) {
              stageWorktreeFile(p, false)
              matchedAny = true
            }
          })
          Array.from(indexMap.keys()).forEach((p: string) => {
            if ((p === specRel || p.startsWith(prefix)) && !worktree.has(p)) {
              indexMap.delete(p)
              matchedAny = true
            }
          })
          if (!matchedAny) {
            return new ShellCommandOutput(128, '', `fatal: pathspec '${specs[s]}' did not match any files\n`)
          }
        }
      }

      rt.setIndexFromMap(indexMap)
      rt.save()
      return new ShellCommandOutput(0, '', '')
    }

    if (sub === 'rm') {
      let cachedOnly = false
      let recursive = false
      const targets: string[] = []
      for (let i = 0; i < subArgs.length; i++) {
        const a = subArgs[i]
        if (a === '--cached') cachedOnly = true
        else if (a === '-r') recursive = true
        else if (a === '-f' || a === '-rf' || a === '-fr') {
          if (a.includes('r')) recursive = true
        } else if (!a.startsWith('-')) targets.push(a)
      }
      if (targets.length === 0) return new ShellCommandOutput(128, '', 'usage: git rm [-rf] [--cached] <file>...\n')
      const indexMap = rt.getIndexMap()
      for (let t = 0; t < targets.length; t++) {
        const rel = rt.toRepoRelPath(targets[t])
        const prefix = rel === '' ? '' : `${rel}/`
        let hit = false
        Array.from(indexMap.keys()).forEach((p: string) => {
          if (p === rel || (recursive && (prefix === '' || p.startsWith(prefix)))) {
            indexMap.delete(p)
            if (!cachedOnly) {
              vfs.remove(`${VIRTUAL_WORKSPACE_ROOT}/${p}`, VIRTUAL_WORKSPACE_ROOT, false, true)
            }
            hit = true
          }
        })
        if (!hit) {
          return new ShellCommandOutput(128, '', `fatal: pathspec '${targets[t]}' did not match any files\n`)
        }
      }
      rt.setIndexFromMap(indexMap)
      rt.save()
      return new ShellCommandOutput(0, '', '')
    }

    if (sub === 'mv') {
      const pos = subArgs.filter((a: string): boolean => !a.startsWith('-'))
      if (pos.length < 2) return new ShellCommandOutput(128, '', 'usage: git mv <source> <destination>\n')
      const srcRel = rt.toRepoRelPath(pos[0])
      let dstRel = rt.toRepoRelPath(pos[1])
      if (vfs.isDirectory(`${VIRTUAL_WORKSPACE_ROOT}/${dstRel}`, VIRTUAL_WORKSPACE_ROOT)) {
        const slash = srcRel.lastIndexOf('/')
        const base = slash >= 0 ? srcRel.substring(slash + 1) : srcRel
        dstRel = dstRel === '' ? base : `${dstRel}/${base}`
      }
      const bytes = vfs.readBytes(`${VIRTUAL_WORKSPACE_ROOT}/${srcRel}`, VIRTUAL_WORKSPACE_ROOT)
      const dstSlash = dstRel.lastIndexOf('/')
      if (dstSlash > 0) {
        vfs.mkdir(`${VIRTUAL_WORKSPACE_ROOT}/${dstRel.substring(0, dstSlash)}`, VIRTUAL_WORKSPACE_ROOT, true)
      }
      vfs.writeBytes(`${VIRTUAL_WORKSPACE_ROOT}/${dstRel}`, VIRTUAL_WORKSPACE_ROOT, bytes)
      vfs.remove(`${VIRTUAL_WORKSPACE_ROOT}/${srcRel}`, VIRTUAL_WORKSPACE_ROOT, false, true)
      const indexMap = rt.getIndexMap()
      const prev = indexMap.get(srcRel)
      indexMap.delete(srcRel)
      const blobHash = prev !== undefined ? prev.blobHash : rt.storeBlob(bytes)
      const mode = prev !== undefined ? prev.mode : 0o644
      indexMap.set(dstRel, new GitTreeEntryJson(dstRel, blobHash, mode))
      rt.setIndexFromMap(indexMap)
      rt.save()
      return new ShellCommandOutput(0, '', '')
    }

    if (sub === 'commit') {
      let autoStageTracked = false
      let amend = false
      let allowEmpty = false
      const messages: string[] = []

      let i = 0
      while (i < subArgs.length) {
        const a = subArgs[i]
        if (a === '-a' || a === '--all') autoStageTracked = true
        else if (a === '--amend') amend = true
        else if (a === '--allow-empty') allowEmpty = true
        else if ((a === '-m' || a === '--message') && i + 1 < subArgs.length) {
          messages.push(subArgs[++i])
        } else if (a.startsWith('-m') && a.length > 2) {
          messages.push(a.substring(2))
        } else if (a === '-am' && i + 1 < subArgs.length) {
          autoStageTracked = true
          messages.push(subArgs[++i])
        }
        i++
      }

      if (autoStageTracked) {
        const indexMap = rt.getIndexMap()
        const wt = rt.readWorktreeMap()
        Array.from(indexMap.keys()).forEach((p: string) => {
          const b = wt.get(p)
          if (b === undefined) {
            indexMap.delete(p)
          } else {
            const st = vfs.stat(`${VIRTUAL_WORKSPACE_ROOT}/${p}`, VIRTUAL_WORKSPACE_ROOT)
            const mode = st !== null && (st.mode & 0o111) !== 0 ? 0o755 : 0o644
            indexMap.set(p, new GitTreeEntryJson(p, rt.storeBlob(b), mode))
          }
        })
        rt.setIndexFromMap(indexMap)
      }

      const prevHeadHash = rt.getHeadCommitHash()
      const prevHeadCommit = rt.getCommit(prevHeadHash)
      if (messages.length === 0 && amend && prevHeadCommit !== null) {
        messages.push(prevHeadCommit.message)
      }
      if (messages.length === 0) {
        return new ShellCommandOutput(1, '', 'Aborting commit due to empty commit message. (请使用 -m "提交说明")\n')
      }

      const compareBaseTree = amend && prevHeadCommit !== null
        ? (prevHeadCommit.parents.length > 0 ? rt.getCommitTreeMap(prevHeadCommit.parents[0]) : new Map<string, GitTreeEntryJson>())
        : rt.getHeadTreeMap()
      const indexMap = rt.getIndexMap()

      let changedCount = 0
      let insertions = 0
      let deletions = 0
      const unionPaths = new Set<string>()
      compareBaseTree.forEach((_v: GitTreeEntryJson, p: string) => unionPaths.add(p))
      indexMap.forEach((_v: GitTreeEntryJson, p: string) => unionPaths.add(p))
      unionPaths.forEach((p: string) => {
        const oldE = compareBaseTree.get(p)
        const newE = indexMap.get(p)
        if (oldE === undefined || newE === undefined || oldE.blobHash !== newE.blobHash) {
          changedCount++
          const oldTxt = oldE !== undefined ? rt.readBlobText(oldE.blobHash) : null
          const newTxt = newE !== undefined ? rt.readBlobText(newE.blobHash) : null
          const diffInfo = buildUnifiedDiffForText(p, oldTxt, p, newTxt)
          insertions += diffInfo.insertions
          deletions += diffInfo.deletions
        }
      })

      if (changedCount === 0 && !allowEmpty && !amend) {
        return new ShellCommandOutput(1, 'nothing to commit, working tree clean\n', '')
      }

      const commit = new GitCommitJson()
      commit.parents = amend && prevHeadCommit !== null
        ? prevHeadCommit.parents.slice()
        : (prevHeadHash !== '' ? [prevHeadHash] : [])
      commit.authorName = rt.state.config['user.name'] ?? 'Sandbox Developer'
      commit.authorEmail = rt.state.config['user.email'] ?? 'sandbox@xcube.local'
      commit.timestampSec = Math.floor(Date.now() / 1000)
      commit.message = messages.join('\n\n')
      commit.tree = rt.state.index.map((item: GitTreeEntryJson): GitTreeEntryJson =>
        new GitTreeEntryJson(item.path, item.blobHash, item.mode)
      )

      const treeFingerprint = commit.tree.map((e: GitTreeEntryJson): string => `${e.mode} ${e.blobHash} ${e.path}`).join('\n')
      const rawCommitPayload = `tree ${treeFingerprint}\nparents ${commit.parents.join(',')}\nauthor ${commit.authorName} <${commit.authorEmail}> ${commit.timestampSec}\n\n${commit.message}`
      commit.hash = computeSha1Hex(new util.TextEncoder().encodeInto(rawCommitPayload))

      rt.state.commits.push(commit)
      if (rt.state.headSymbolic !== '') {
        rt.state.branches[rt.state.headSymbolic] = commit.hash
      } else {
        rt.state.headDetachedHash = commit.hash
      }
      rt.save()

      const branchLabel = rt.state.headSymbolic !== '' ? rt.state.headSymbolic : 'detached HEAD'
      const rootTag = commit.parents.length === 0 ? ' (root-commit)' : ''
      const firstLine = commit.message.split('\n')[0]
      const summary = `[${branchLabel}${rootTag} ${commit.hash.substring(0, 7)}] ${firstLine}\n` +
        ` ${changedCount} file${changedCount === 1 ? '' : 's'} changed, ${insertions} insertion${insertions === 1 ? '' : 's'}(+), ${deletions} deletion${deletions === 1 ? '' : 's'}(-)\n`
      return new ShellCommandOutput(0, summary, '')
    }

    if (sub === 'log') {
      let maxCount = 50
      let oneline = false
      let showStat = false
      let showPatch = false
      let showGraph = false
      let startRev = ''

      let i = 0
      while (i < subArgs.length) {
        const a = subArgs[i]
        if (a === '--oneline') oneline = true
        else if (a === '--stat') showStat = true
        else if (a === '-p' || a === '--patch') showPatch = true
        else if (a === '--graph') showGraph = true
        else if ((a === '-n' || a === '--max-count') && i + 1 < subArgs.length) {
          maxCount = Math.max(1, Number.parseInt(subArgs[++i], 10) || 50)
        } else if (/^-[0-9]+$/.test(a)) {
          maxCount = Math.max(1, Number.parseInt(a.substring(1), 10) || 50)
        } else if (!a.startsWith('-')) {
          startRev = a
        }
        i++
      }

      const startHash = startRev !== '' ? rt.resolveRev(startRev) : rt.getHeadCommitHash()
      if (startHash === '') {
        return new ShellCommandOutput(128, '', `fatal: your current branch '${rt.state.headSymbolic}' does not have any commits yet\n`)
      }

      // Build decoration labels
      const decorations = new Map<string, string[]>()
      const addDec = (hash: string, label: string): void => {
        if (hash === '') return
        let list = decorations.get(hash)
        if (list === undefined) {
          list = []
          decorations.set(hash, list)
        }
        list.push(label)
      }
      if (rt.state.headSymbolic !== '') {
        const h = rt.state.branches[rt.state.headSymbolic] ?? ''
        addDec(h, `HEAD -> ${rt.state.headSymbolic}`)
      } else if (rt.state.headDetachedHash !== '') {
        addDec(rt.state.headDetachedHash, 'HEAD')
      }
      const brNames = Object.keys(rt.state.branches).sort()
      for (let b = 0; b < brNames.length; b++) {
        if (brNames[b] === rt.state.headSymbolic) continue
        addDec(rt.state.branches[brNames[b]], brNames[b])
      }
      const tagNames = Object.keys(rt.state.tags).sort()
      for (let t = 0; t < tagNames.length; t++) {
        addDec(rt.state.tags[tagNames[t]], `tag: ${tagNames[t]}`)
      }

      // Walk commit ancestry ordered by reverse timestamp / topological parent walk
      const visited = new Set<string>()
      const ordered: GitCommitJson[] = []
      const queue: string[] = [startHash]
      while (queue.length > 0 && ordered.length < maxCount) {
        const h = queue.shift()!
        if (visited.has(h)) continue
        visited.add(h)
        const c = rt.getCommit(h)
        if (c === null) continue
        ordered.push(c)
        for (let p = 0; p < c.parents.length; p++) {
          if (!visited.has(c.parents[p])) queue.push(c.parents[p])
        }
      }

      const blocks: string[] = []
      for (let idx = 0; idx < ordered.length; idx++) {
        const c = ordered[idx]
        const decList = decorations.get(c.hash)
        const decSuffix = decList !== undefined && decList.length > 0 ? ` (${decList.join(', ')})` : ''
        const graphPrefix = showGraph ? '* ' : ''

        if (oneline) {
          blocks.push(`${graphPrefix}${c.hash.substring(0, 7)}${decSuffix} ${c.message.split('\n')[0]}`)
          continue
        }

        const lines: string[] = []
        lines.push(`${graphPrefix}commit ${c.hash}${decSuffix}`)
        if (c.parents.length > 1) {
          lines.push(`Merge: ${c.parents.map((p: string): string => p.substring(0, 7)).join(' ')}`)
        }
        lines.push(`Author: ${c.authorName} <${c.authorEmail}>`)
        lines.push(`Date:   ${formatGitTimestamp(c.timestampSec)}`)
        lines.push('')
        const msgLines = c.message.split('\n')
        for (let m = 0; m < msgLines.length; m++) {
          lines.push(`    ${msgLines[m]}`)
        }

        if (showStat || showPatch) {
          const parentTree = c.parents.length > 0 ? rt.getCommitTreeMap(c.parents[0]) : new Map<string, GitTreeEntryJson>()
          const curTree = rt.getCommitTreeMap(c.hash)
          const paths = new Set<string>()
          parentTree.forEach((_v: GitTreeEntryJson, p: string) => paths.add(p))
          curTree.forEach((_v: GitTreeEntryJson, p: string) => paths.add(p))
          const sortedPaths = Array.from(paths).sort()
          lines.push('')
          for (let pIdx = 0; pIdx < sortedPaths.length; pIdx++) {
            const p = sortedPaths[pIdx]
            const oldE = parentTree.get(p)
            const newE = curTree.get(p)
            if (oldE !== undefined && newE !== undefined && oldE.blobHash === newE.blobHash) continue
            const oldTxt = oldE !== undefined ? (rt.readBlobText(oldE.blobHash) ?? '__BINARY__') : null
            const newTxt = newE !== undefined ? (rt.readBlobText(newE.blobHash) ?? '__BINARY__') : null
            const diffObj = buildUnifiedDiffForText(p, oldTxt, p, newTxt)
            if (showStat) {
              const tot = diffObj.insertions + diffObj.deletions
              const plus = '+'.repeat(Math.min(20, diffObj.insertions))
              const minus = '-'.repeat(Math.min(20, diffObj.deletions))
              lines.push(` ${p} | ${tot} ${plus}${minus}`)
            }
            if (showPatch && diffObj.patchText !== '') {
              lines.push(diffObj.patchText.trimEnd())
            }
          }
        }

        blocks.push(lines.join('\n'))
      }

      return new ShellCommandOutput(0, blocks.length > 0 ? `${blocks.join(oneline ? '\n' : '\n\n')}\n` : '', '')
    }

    if (sub === 'diff') {
      let staged = false
      let statOnly = false
      let nameOnly = false
      let nameStatus = false
      const revsAndPaths: string[] = []
      const filterPaths: string[] = []
      let afterDoubleDash = false

      for (let i = 0; i < subArgs.length; i++) {
        const a = subArgs[i]
        if (afterDoubleDash) {
          filterPaths.push(rt.toRepoRelPath(a))
          continue
        }
        if (a === '--') {
          afterDoubleDash = true
          continue
        }
        if (a === '--staged' || a === '--cached') staged = true
        else if (a === '--stat') statOnly = true
        else if (a === '--name-only') nameOnly = true
        else if (a === '--name-status') nameStatus = true
        else if (!a.startsWith('-')) revsAndPaths.push(a)
      }

      // Distinguish revisions from file paths when `--` was omitted
      const revs: string[] = []
      for (let i = 0; i < revsAndPaths.length; i++) {
        const candidate = revsAndPaths[i]
        if (candidate.includes('..') && !candidate.startsWith('.')) {
          const dotIdx = candidate.indexOf('..')
          const r1 = candidate.substring(0, dotIdx)
          const r2 = candidate.substring(dotIdx + (candidate.includes('...') ? 3 : 2))
          revs.push(r1 !== '' ? r1 : 'HEAD')
          revs.push(r2 !== '' ? r2 : 'HEAD')
          continue
        }
        try {
          rt.resolveRev(candidate)
          revs.push(candidate)
        } catch (_e) {
          filterPaths.push(rt.toRepoRelPath(candidate))
        }
      }

      const leftTextMap = new Map<string, string>()
      const rightTextMap = new Map<string, string>()

      if (revs.length >= 2) {
        const t1 = rt.getCommitTreeMap(rt.resolveRev(revs[0]))
        const t2 = rt.getCommitTreeMap(rt.resolveRev(revs[1]))
        t1.forEach((e: GitTreeEntryJson, p: string) => leftTextMap.set(p, rt.readBlobText(e.blobHash) ?? '__BINARY__'))
        t2.forEach((e: GitTreeEntryJson, p: string) => rightTextMap.set(p, rt.readBlobText(e.blobHash) ?? '__BINARY__'))
      } else if (revs.length === 1) {
        const t1 = rt.getCommitTreeMap(rt.resolveRev(revs[0]))
        t1.forEach((e: GitTreeEntryJson, p: string) => leftTextMap.set(p, rt.readBlobText(e.blobHash) ?? '__BINARY__'))
        if (staged) {
          rt.getIndexMap().forEach((e: GitTreeEntryJson, p: string) => rightTextMap.set(p, rt.readBlobText(e.blobHash) ?? '__BINARY__'))
        } else {
          const idx = rt.getIndexMap()
          const wt = rt.readWorktreeMap()
          idx.forEach((_e: GitTreeEntryJson, p: string) => {
            const b = wt.get(p)
            if (b !== undefined) rightTextMap.set(p, decodeWorkspaceText(b, p) ?? '__BINARY__')
          })
          t1.forEach((_e: GitTreeEntryJson, p: string) => {
            const b = wt.get(p)
            if (b !== undefined) rightTextMap.set(p, decodeWorkspaceText(b, p) ?? '__BINARY__')
          })
        }
      } else if (staged) {
        rt.getHeadTreeMap().forEach((e: GitTreeEntryJson, p: string) => leftTextMap.set(p, rt.readBlobText(e.blobHash) ?? '__BINARY__'))
        rt.getIndexMap().forEach((e: GitTreeEntryJson, p: string) => rightTextMap.set(p, rt.readBlobText(e.blobHash) ?? '__BINARY__'))
      } else {
        const idx = rt.getIndexMap()
        const wt = rt.readWorktreeMap()
        idx.forEach((e: GitTreeEntryJson, p: string) => {
          leftTextMap.set(p, rt.readBlobText(e.blobHash) ?? '__BINARY__')
          const b = wt.get(p)
          if (b !== undefined) {
            const wtHash = rt.computeBlobHashOnly(b)
            if (wtHash === e.blobHash) {
              rightTextMap.set(p, leftTextMap.get(p)!)
            } else {
              rightTextMap.set(p, decodeWorkspaceText(b, p) ?? '__BINARY__')
            }
          }
        })
      }

      const allPathsSet = new Set<string>()
      leftTextMap.forEach((_v: string, p: string) => allPathsSet.add(p))
      rightTextMap.forEach((_v: string, p: string) => allPathsSet.add(p))
      const sortedPaths = Array.from(allPathsSet).sort()

      const outChunks: string[] = []
      for (let i = 0; i < sortedPaths.length; i++) {
        const p = sortedPaths[i]
        if (filterPaths.length > 0) {
          let hit = false
          for (let f = 0; f < filterPaths.length; f++) {
            if (filterPaths[f] === '' || p === filterPaths[f] || p.startsWith(`${filterPaths[f]}/`)) {
              hit = true
              break
            }
          }
          if (!hit) continue
        }
        const aTxt = leftTextMap.has(p) ? leftTextMap.get(p)! : null
        const bTxt = rightTextMap.has(p) ? rightTextMap.get(p)! : null
        if (aTxt === bTxt) continue

        if (nameOnly) {
          outChunks.push(`${p}\n`)
          continue
        }
        if (nameStatus) {
          const st = aTxt === null ? 'A' : (bTxt === null ? 'D' : 'M')
          outChunks.push(`${st}\t${p}\n`)
          continue
        }
        const diffRes = buildUnifiedDiffForText(p, aTxt, p, bTxt)
        if (statOnly) {
          const tot = diffRes.insertions + diffRes.deletions
          outChunks.push(` ${p} | ${tot} ${'+'.repeat(Math.min(20, diffRes.insertions))}${'-'.repeat(Math.min(20, diffRes.deletions))}\n`)
        } else if (diffRes.patchText !== '') {
          outChunks.push(diffRes.patchText)
        }
      }

      return new ShellCommandOutput(0, outChunks.join(''), '')
    }

    if (sub === 'show') {
      const target = subArgs.find((a: string): boolean => !a.startsWith('-')) ?? 'HEAD'
      const colonIdx = target.indexOf(':')
      if (colonIdx > 0) {
        const revPart = target.substring(0, colonIdx)
        const filePart = target.substring(colonIdx + 1).replace(/^\/+/, '')
        const commitHash = rt.resolveRev(revPart)
        const treeMap = rt.getCommitTreeMap(commitHash)
        const entry = treeMap.get(filePart)
        if (entry === undefined) {
          return new ShellCommandOutput(128, '', `fatal: path '${filePart}' does not exist in '${revPart}'\n`)
        }
        const txt = rt.readBlobText(entry.blobHash)
        if (txt === null) return new ShellCommandOutput(0, '[binary blob]\n', '')
        return new ShellCommandOutput(0, txt, '')
      }
      const extraFlags: string[] = ['-n', '1', '-p']
      for (let i = 0; i < subArgs.length; i++) {
        if (subArgs[i].startsWith('-')) extraFlags.push(subArgs[i])
      }
      extraFlags.push(target)
      return executeGitCommand(['log'].concat(extraFlags), vfs, effectiveCwd)
    }

    if (sub === 'branch') {
      let deleteMode = false
      let renameMode = false
      let verbose = false
      const pos: string[] = []
      for (let i = 0; i < subArgs.length; i++) {
        const a = subArgs[i]
        if (a === '-d' || a === '-D' || a === '--delete') deleteMode = true
        else if (a === '-m' || a === '-M' || a === '--move') renameMode = true
        else if (a === '-v' || a === '-vv') verbose = true
        else if (a === '-a' || a === '--all' || a === '--list') { /* list */ }
        else if (!a.startsWith('-')) pos.push(a)
      }

      if (deleteMode) {
        if (pos.length === 0) return new ShellCommandOutput(128, '', 'fatal: branch name required\n')
        const out: string[] = []
        for (let i = 0; i < pos.length; i++) {
          const name = pos[i]
          if (name === rt.state.headSymbolic) {
            return new ShellCommandOutput(1, '', `error: Cannot delete branch '${name}' checked out at '${VIRTUAL_WORKSPACE_ROOT}'\n`)
          }
          const h = rt.state.branches[name]
          if (h === undefined) {
            return new ShellCommandOutput(1, '', `error: branch '${name}' not found.\n`)
          }
          const nextBranches: Record<string, string> = {}
          const keys = Object.keys(rt.state.branches)
          for (let k = 0; k < keys.length; k++) {
            if (keys[k] !== name) nextBranches[keys[k]] = rt.state.branches[keys[k]]
          }
          rt.state.branches = nextBranches
          out.push(`Deleted branch ${name} (was ${h.substring(0, 7) || 'unborn'}).`)
        }
        rt.save()
        return new ShellCommandOutput(0, `${out.join('\n')}\n`, '')
      }

      if (renameMode) {
        if (pos.length === 0) return new ShellCommandOutput(128, '', 'fatal: branch name required\n')
        const oldName = pos.length >= 2 ? pos[0] : rt.state.headSymbolic
        const newName = pos.length >= 2 ? pos[1] : pos[0]
        if (oldName === '' || rt.state.branches[oldName] === undefined) {
          return new ShellCommandOutput(128, '', `fatal: Invalid branch name: '${oldName}'\n`)
        }
        const hash = rt.state.branches[oldName]
        const nextBranches: Record<string, string> = {}
        const keys = Object.keys(rt.state.branches)
        for (let k = 0; k < keys.length; k++) {
          if (keys[k] !== oldName) nextBranches[keys[k]] = rt.state.branches[keys[k]]
        }
        nextBranches[newName] = hash
        rt.state.branches = nextBranches
        if (rt.state.headSymbolic === oldName) {
          rt.state.headSymbolic = newName
        }
        rt.save()
        return new ShellCommandOutput(0, '', '')
      }

      if (pos.length === 0) {
        const names = Object.keys(rt.state.branches).sort()
        const lines: string[] = []
        if (rt.state.headSymbolic === '' && rt.state.headDetachedHash !== '') {
          lines.push(`* (HEAD detached at ${rt.state.headDetachedHash.substring(0, 7)})`)
        }
        for (let i = 0; i < names.length; i++) {
          const n = names[i]
          const star = n === rt.state.headSymbolic ? '* ' : '  '
          if (verbose) {
            const h = rt.state.branches[n]
            const c = rt.getCommit(h)
            const msg = c !== null ? c.message.split('\n')[0] : '(no commits)'
            lines.push(`${star}${n.padEnd(16, ' ')} ${(h || '0000000').substring(0, 7)} ${msg}`)
          } else {
            lines.push(`${star}${n}`)
          }
        }
        return new ShellCommandOutput(0, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
      }

      const newBranch = pos[0]
      if (rt.state.branches[newBranch] !== undefined) {
        return new ShellCommandOutput(128, '', `fatal: A branch named '${newBranch}' already exists.\n`)
      }
      const startHash = pos.length >= 2 ? rt.resolveRev(pos[1]) : rt.getHeadCommitHash()
      if (startHash === '') {
        return new ShellCommandOutput(128, '', 'fatal: Not a valid object name: \'HEAD\' (尚无提交记录)\n')
      }
      rt.state.branches[newBranch] = startHash
      rt.save()
      return new ShellCommandOutput(0, '', '')
    }

    if (sub === 'checkout' || sub === 'switch') {
      let createBranch = ''
      let forceCreate = false
      let detach = false
      let afterDash = false
      const pos: string[] = []
      const pathArgs: string[] = []

      let i = 0
      while (i < subArgs.length) {
        const a = subArgs[i]
        if (afterDash) {
          pathArgs.push(a)
          i++
          continue
        }
        if (a === '--') {
          afterDash = true
          i++
          continue
        }
        if ((a === '-b' || a === '-c') && i + 1 < subArgs.length) {
          createBranch = subArgs[++i]
        } else if ((a === '-B' || a === '-C') && i + 1 < subArgs.length) {
          createBranch = subArgs[++i]
          forceCreate = true
        } else if (a === '-d' || a === '--detach') {
          detach = true
        } else if (a === '-f' || a === '--force') {
          // ok
        } else if (!a.startsWith('-')) {
          pos.push(a)
        }
        i++
      }

      if (createBranch !== '') {
        if (!forceCreate && rt.state.branches[createBranch] !== undefined) {
          return new ShellCommandOutput(128, '', `fatal: A branch named '${createBranch}' already exists.\n`)
        }
        const startHash = pos.length > 0 ? rt.resolveRev(pos[0]) : rt.getHeadCommitHash()
        rt.state.branches[createBranch] = startHash
        if (startHash !== '' && startHash !== rt.getHeadCommitHash()) {
          const prevTracked = new Set<string>(rt.getIndexMap().keys())
          const targetTree = rt.getCommitTreeMap(startHash)
          rt.writeTreeToWorktree(targetTree, prevTracked)
          rt.setIndexFromMap(targetTree)
        }
        rt.state.headSymbolic = createBranch
        rt.state.headDetachedHash = ''
        rt.save()
        return new ShellCommandOutput(0, '', `Switched to a new branch '${createBranch}'\n`)
      }

      if (afterDash || (sub === 'checkout' && pos.length > 0 && rt.state.branches[pos[0]] === undefined && vfs.exists(pos[0], effectiveCwd))) {
        const restorePaths = afterDash ? pathArgs : pos
        const idx = rt.getIndexMap()
        for (let p = 0; p < restorePaths.length; p++) {
          const rel = rt.toRepoRelPath(restorePaths[p])
          const entry = idx.get(rel)
          if (entry === undefined) {
            return new ShellCommandOutput(1, '', `error: pathspec '${restorePaths[p]}' did not match any file(s) known to git\n`)
          }
          vfs.writeBytes(`${VIRTUAL_WORKSPACE_ROOT}/${rel}`, VIRTUAL_WORKSPACE_ROOT, rt.readBlobBytes(entry.blobHash))
        }
        return new ShellCommandOutput(0, '', '')
      }

      if (pos.length === 0) {
        return new ShellCommandOutput(128, '', `fatal: missing branch or commit argument\n`)
      }

      const targetName = pos[0]
      if (!detach && rt.state.branches[targetName] !== undefined) {
        const targetHash = rt.state.branches[targetName]
        const prevTracked = new Set<string>(rt.getIndexMap().keys())
        if (targetHash !== '') {
          const targetTree = rt.getCommitTreeMap(targetHash)
          rt.writeTreeToWorktree(targetTree, prevTracked)
          rt.setIndexFromMap(targetTree)
        }
        rt.state.headSymbolic = targetName
        rt.state.headDetachedHash = ''
        rt.save()
        return new ShellCommandOutput(0, '', `Switched to branch '${targetName}'\n`)
      }

      const commitHash = rt.resolveRev(targetName)
      const prevTracked = new Set<string>(rt.getIndexMap().keys())
      const targetTree = rt.getCommitTreeMap(commitHash)
      rt.writeTreeToWorktree(targetTree, prevTracked)
      rt.setIndexFromMap(targetTree)
      rt.state.headSymbolic = ''
      rt.state.headDetachedHash = commitHash
      rt.save()
      return new ShellCommandOutput(0, '', `HEAD is now at ${commitHash.substring(0, 7)}\n`)
    }

    if (sub === 'restore') {
      let restoreStaged = false
      let restoreWorktree = false
      let sourceRev = ''
      const paths: string[] = []

      let i = 0
      while (i < subArgs.length) {
        const a = subArgs[i]
        if (a === '-S' || a === '--staged') restoreStaged = true
        else if (a === '-W' || a === '--worktree') restoreWorktree = true
        else if ((a === '-s' || a === '--source') && i + 1 < subArgs.length) sourceRev = subArgs[++i]
        else if (a !== '--' && !a.startsWith('-')) paths.push(a)
        i++
      }
      if (!restoreStaged && !restoreWorktree) restoreWorktree = true
      if (paths.length === 0) return new ShellCommandOutput(128, '', 'fatal: you must specify path(s) to restore\n')

      const indexMap = rt.getIndexMap()
      const headTree = sourceRev !== '' ? rt.getCommitTreeMap(rt.resolveRev(sourceRev)) : rt.getHeadTreeMap()

      for (let p = 0; p < paths.length; p++) {
        const rel = rt.toRepoRelPath(paths[p])
        if (restoreStaged) {
          const he = headTree.get(rel)
          if (he !== undefined) indexMap.set(rel, new GitTreeEntryJson(he.path, he.blobHash, he.mode))
          else indexMap.delete(rel)
        }
        if (restoreWorktree) {
          const srcEntry = sourceRev !== '' ? headTree.get(rel) : indexMap.get(rel)
          if (srcEntry !== undefined) {
            const slash = rel.lastIndexOf('/')
            if (slash > 0) vfs.mkdir(`${VIRTUAL_WORKSPACE_ROOT}/${rel.substring(0, slash)}`, VIRTUAL_WORKSPACE_ROOT, true)
            vfs.writeBytes(`${VIRTUAL_WORKSPACE_ROOT}/${rel}`, VIRTUAL_WORKSPACE_ROOT, rt.readBlobBytes(srcEntry.blobHash))
          }
        }
      }
      if (restoreStaged) {
        rt.setIndexFromMap(indexMap)
        rt.save()
      }
      return new ShellCommandOutput(0, '', '')
    }

    if (sub === 'reset') {
      let mode: 'soft' | 'mixed' | 'hard' = 'mixed'
      const pos: string[] = []
      const pathArgs: string[] = []
      let afterDash = false

      for (let i = 0; i < subArgs.length; i++) {
        const a = subArgs[i]
        if (afterDash) {
          pathArgs.push(a)
          continue
        }
        if (a === '--') {
          afterDash = true
          continue
        }
        if (a === '--soft') mode = 'soft'
        else if (a === '--mixed') mode = 'mixed'
        else if (a === '--hard') mode = 'hard'
        else if (!a.startsWith('-')) pos.push(a)
      }

      // Path-specific unstaging: `git reset HEAD file.txt` or `git reset file.txt`
      let targetRev = 'HEAD'
      if (pos.length > 0) {
        try {
          rt.resolveRev(pos[0])
          targetRev = pos[0]
          for (let k = 1; k < pos.length; k++) pathArgs.push(pos[k])
        } catch (_e) {
          for (let k = 0; k < pos.length; k++) pathArgs.push(pos[k])
        }
      }

      if (pathArgs.length > 0) {
        const headTree = rt.getHeadCommitHash() !== '' ? rt.getCommitTreeMap(rt.resolveRev(targetRev)) : new Map<string, GitTreeEntryJson>()
        const indexMap = rt.getIndexMap()
        for (let p = 0; p < pathArgs.length; p++) {
          const rel = rt.toRepoRelPath(pathArgs[p])
          const he = headTree.get(rel)
          if (he !== undefined) indexMap.set(rel, new GitTreeEntryJson(he.path, he.blobHash, he.mode))
          else indexMap.delete(rel)
        }
        rt.setIndexFromMap(indexMap)
        rt.save()
        return new ShellCommandOutput(0, '', '')
      }

      const targetHash = rt.getHeadCommitHash() === '' && targetRev === 'HEAD' ? '' : rt.resolveRev(targetRev)
      if (targetHash !== '') {
        if (rt.state.headSymbolic !== '') rt.state.branches[rt.state.headSymbolic] = targetHash
        else rt.state.headDetachedHash = targetHash
        const targetTree = rt.getCommitTreeMap(targetHash)
        if (mode === 'hard') {
          const prevTracked = new Set<string>(rt.getIndexMap().keys())
          rt.writeTreeToWorktree(targetTree, prevTracked)
          rt.setIndexFromMap(targetTree)
        } else if (mode === 'mixed') {
          rt.setIndexFromMap(targetTree)
        }
      } else if (mode !== 'soft') {
        rt.state.index = []
      }
      rt.save()
      if (mode === 'hard' && targetHash !== '') {
        const c = rt.getCommit(targetHash)
        return new ShellCommandOutput(0, `HEAD is now at ${targetHash.substring(0, 7)} ${c !== null ? c.message.split('\n')[0] : ''}\n`, '')
      }
      return new ShellCommandOutput(0, '', '')
    }

    if (sub === 'merge') {
      let noCommit = false
      let targetSpec = ''
      for (let i = 0; i < subArgs.length; i++) {
        const a = subArgs[i]
        if (a === '--no-commit') noCommit = true
        else if (!a.startsWith('-')) targetSpec = a
      }
      if (targetSpec === '') {
        return new ShellCommandOutput(128, '', 'fatal: No commit specified and merge.defaultToUpstream not set.\n')
      }

      const oursHash = rt.getHeadCommitHash()
      const theirsHash = rt.resolveRev(targetSpec)
      if (oursHash === theirsHash || isAncestorCommit(rt, theirsHash, oursHash)) {
        return new ShellCommandOutput(0, 'Already up to date.\n', '')
      }

      // Fast-forward merge
      if (oursHash === '' || isAncestorCommit(rt, oursHash, theirsHash)) {
        const prevTracked = new Set<string>(rt.getIndexMap().keys())
        const targetTree = rt.getCommitTreeMap(theirsHash)
        rt.writeTreeToWorktree(targetTree, prevTracked)
        rt.setIndexFromMap(targetTree)
        if (rt.state.headSymbolic !== '') rt.state.branches[rt.state.headSymbolic] = theirsHash
        else rt.state.headDetachedHash = theirsHash
        rt.save()
        return new ShellCommandOutput(
          0,
          `Updating ${(oursHash || '0000000').substring(0, 7)}..${theirsHash.substring(0, 7)}\nFast-forward\n`,
          ''
        )
      }

      // 3-way merge
      const baseHash = findLowestCommonAncestor(rt, oursHash, theirsHash)
      const baseTree = baseHash !== '' ? rt.getCommitTreeMap(baseHash) : new Map<string, GitTreeEntryJson>()
      const oursTree = rt.getCommitTreeMap(oursHash)
      const theirsTree = rt.getCommitTreeMap(theirsHash)

      const unionPaths = new Set<string>()
      baseTree.forEach((_v: GitTreeEntryJson, p: string) => unionPaths.add(p))
      oursTree.forEach((_v: GitTreeEntryJson, p: string) => unionPaths.add(p))
      theirsTree.forEach((_v: GitTreeEntryJson, p: string) => unionPaths.add(p))

      const mergedTree = new Map<string, GitTreeEntryJson>()
      const conflictPaths: string[] = []
      const sortedPaths = Array.from(unionPaths).sort()

      for (let i = 0; i < sortedPaths.length; i++) {
        const p = sortedPaths[i]
        const bEntry = baseTree.get(p)
        const oEntry = oursTree.get(p)
        const tEntry = theirsTree.get(p)
        const bHash = bEntry !== undefined ? bEntry.blobHash : ''
        const oHash = oEntry !== undefined ? oEntry.blobHash : ''
        const tHash = tEntry !== undefined ? tEntry.blobHash : ''

        if (oHash === tHash) {
          if (oEntry !== undefined) mergedTree.set(p, oEntry)
          continue
        }
        if (oHash === bHash) {
          if (tEntry !== undefined) mergedTree.set(p, tEntry)
          continue
        }
        if (tHash === bHash) {
          if (oEntry !== undefined) mergedTree.set(p, oEntry)
          continue
        }

        const bTxt = bHash !== '' ? (rt.readBlobText(bHash) ?? '') : ''
        const oTxt = oHash !== '' ? (rt.readBlobText(oHash) ?? '') : ''
        const tTxt = tHash !== '' ? (rt.readBlobText(tHash) ?? '') : ''
        const mergeRes = mergeThreeWayLines(bTxt, oTxt, tTxt, 'HEAD', targetSpec)
        const newBlobHash = rt.storeBlob(new util.TextEncoder().encodeInto(mergeRes.mergedText))
        const mode = oEntry !== undefined ? oEntry.mode : (tEntry !== undefined ? tEntry.mode : 0o644)
        mergedTree.set(p, new GitTreeEntryJson(p, newBlobHash, mode))
        if (mergeRes.hasConflict) {
          conflictPaths.push(p)
        }
      }

      const prevTracked = new Set<string>(rt.getIndexMap().keys())
      rt.writeTreeToWorktree(mergedTree, prevTracked)
      rt.setIndexFromMap(mergedTree)

      if (conflictPaths.length > 0) {
        rt.save()
        const conflictMsg = conflictPaths.map((p: string): string => `CONFLICT (content): Merge conflict in ${p}`).join('\n')
        return new ShellCommandOutput(
          1,
          `${conflictMsg}\nAutomatic merge failed; fix conflicts and then commit the result.\n`,
          ''
        )
      }

      if (noCommit) {
        rt.save()
        return new ShellCommandOutput(0, 'Automatic merge went well; stopped before committing as requested\n', '')
      }

      const mergeCommit = new GitCommitJson()
      mergeCommit.parents = [oursHash, theirsHash]
      mergeCommit.authorName = rt.state.config['user.name'] ?? 'Sandbox Developer'
      mergeCommit.authorEmail = rt.state.config['user.email'] ?? 'sandbox@xcube.local'
      mergeCommit.timestampSec = Math.floor(Date.now() / 1000)
      mergeCommit.message = `Merge branch '${targetSpec}'`
      mergeCommit.tree = rt.state.index.map((e: GitTreeEntryJson): GitTreeEntryJson =>
        new GitTreeEntryJson(e.path, e.blobHash, e.mode)
      )
      const rawPayload = `merge ${oursHash},${theirsHash} ${mergeCommit.timestampSec} ${mergeCommit.message}`
      mergeCommit.hash = computeSha1Hex(new util.TextEncoder().encodeInto(rawPayload))
      rt.state.commits.push(mergeCommit)
      if (rt.state.headSymbolic !== '') rt.state.branches[rt.state.headSymbolic] = mergeCommit.hash
      else rt.state.headDetachedHash = mergeCommit.hash
      rt.save()
      return new ShellCommandOutput(0, `Merge made by the 'ort' strategy.\n`, '')
    }

    if (sub === 'tag') {
      let deleteTag = false
      const pos: string[] = []
      for (let i = 0; i < subArgs.length; i++) {
        const a = subArgs[i]
        if (a === '-d' || a === '--delete') deleteTag = true
        else if ((a === '-m' || a === '--message') && i + 1 < subArgs.length) i++
        else if (a === '-a' || a === '-l' || a === '--list') { /* ok */ }
        else if (!a.startsWith('-')) pos.push(a)
      }
      if (deleteTag) {
        if (pos.length === 0) return new ShellCommandOutput(128, '', 'fatal: tag name required\n')
        const name = pos[0]
        if (rt.state.tags[name] === undefined) {
          return new ShellCommandOutput(1, '', `error: tag '${name}' not found.\n`)
        }
        const h = rt.state.tags[name]
        const nextTags: Record<string, string> = {}
        const keys = Object.keys(rt.state.tags)
        for (let k = 0; k < keys.length; k++) {
          if (keys[k] !== name) nextTags[keys[k]] = rt.state.tags[keys[k]]
        }
        rt.state.tags = nextTags
        rt.save()
        return new ShellCommandOutput(0, `Deleted tag '${name}' (was ${h.substring(0, 7)})\n`, '')
      }
      if (pos.length === 0) {
        const names = Object.keys(rt.state.tags).sort()
        return new ShellCommandOutput(0, names.length > 0 ? `${names.join('\n')}\n` : '', '')
      }
      const tagName = pos[0]
      const targetHash = pos.length >= 2 ? rt.resolveRev(pos[1]) : rt.resolveRev('HEAD')
      rt.state.tags[tagName] = targetHash
      rt.save()
      return new ShellCommandOutput(0, '', '')
    }

    if (sub === 'stash') {
      const action = subArgs.length > 0 && !subArgs[0].startsWith('-') ? subArgs[0] : 'push'
      if (action === 'list') {
        const lines: string[] = []
        for (let i = 0; i < rt.state.stashes.length; i++) {
          const st = rt.state.stashes[i]
          lines.push(`stash@{${i}}: ${st.message}`)
        }
        return new ShellCommandOutput(0, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
      }
      if (action === 'clear') {
        rt.state.stashes = []
        rt.save()
        return new ShellCommandOutput(0, '', '')
      }
      if (action === 'push' || action === 'save') {
        let customMsg = ''
        let includeUntracked = false
        for (let i = 0; i < subArgs.length; i++) {
          if ((subArgs[i] === '-m' || subArgs[i] === '--message') && i + 1 < subArgs.length) {
            customMsg = subArgs[++i]
          } else if (subArgs[i] === '-u' || subArgs[i] === '--include-untracked') {
            includeUntracked = true
          }
        }
        const headHash = rt.getHeadCommitHash()
        if (headHash === '') {
          return new ShellCommandOutput(1, '', 'You do not have the initial commit yet\n')
        }
        const headTree = rt.getHeadTreeMap()
        const indexMap = rt.getIndexMap()
        const wt = rt.readWorktreeMap()
        const ignoreRegs = rt.loadGitignoreRules()

        const wtEntries: GitTreeEntryJson[] = []
        let hasChanges = false
        wt.forEach((bytes: Uint8Array, p: string) => {
          const isTracked = indexMap.has(p) || headTree.has(p)
          if (!isTracked && (!includeUntracked || rt.isIgnored(p, ignoreRegs))) return
          const blobHash = rt.storeBlob(bytes)
          const st = vfs.stat(`${VIRTUAL_WORKSPACE_ROOT}/${p}`, VIRTUAL_WORKSPACE_ROOT)
          const mode = st !== null && (st.mode & 0o111) !== 0 ? 0o755 : 0o644
          wtEntries.push(new GitTreeEntryJson(p, blobHash, mode))
          const he = headTree.get(p)
          if (he === undefined || he.blobHash !== blobHash) hasChanges = true
        })
        headTree.forEach((_e: GitTreeEntryJson, p: string) => {
          if (!wt.has(p)) hasChanges = true
        })

        if (!hasChanges) {
          return new ShellCommandOutput(0, 'No local changes to save\n', '')
        }

        const stash = new GitStashJson()
        const br = rt.state.headSymbolic || 'HEAD'
        const headCommit = rt.getCommit(headHash)
        const subject = headCommit !== null ? headCommit.message.split('\n')[0] : ''
        stash.branch = br
        stash.baseCommit = headHash
        stash.message = customMsg !== '' ? `On ${br}: ${customMsg}` : `WIP on ${br}: ${headHash.substring(0, 7)} ${subject}`
        stash.worktree = wtEntries
        stash.index = rt.state.index.map((e: GitTreeEntryJson): GitTreeEntryJson =>
          new GitTreeEntryJson(e.path, e.blobHash, e.mode)
        )
        rt.state.stashes.unshift(stash)

        // Reset worktree and index back to HEAD
        const trackedToClean = new Set<string>()
        wtEntries.forEach((e: GitTreeEntryJson) => trackedToClean.add(e.path))
        indexMap.forEach((_e: GitTreeEntryJson, p: string) => trackedToClean.add(p))
        rt.writeTreeToWorktree(headTree, trackedToClean)
        rt.setIndexFromMap(headTree)
        rt.save()
        return new ShellCommandOutput(0, `Saved working directory and index state ${stash.message}\n`, '')
      }
      if (action === 'pop' || action === 'apply' || action === 'drop') {
        if (rt.state.stashes.length === 0) {
          return new ShellCommandOutput(1, '', 'No stash entries found.\n')
        }
        let idx = 0
        if (subArgs.length > 1) {
          const m = /stash@\{(\d+)\}/.exec(subArgs[1])
          idx = m !== null ? Number.parseInt(m[1], 10) : (Number.parseInt(subArgs[1], 10) || 0)
        }
        if (idx < 0 || idx >= rt.state.stashes.length) {
          return new ShellCommandOutput(1, '', `error: stash@{${idx}} is not a valid reference\n`)
        }
        const chosen = rt.state.stashes[idx]
        if (action !== 'drop') {
          const wtMap = new Map<string, GitTreeEntryJson>()
          for (let k = 0; k < chosen.worktree.length; k++) {
            wtMap.set(chosen.worktree[k].path, chosen.worktree[k])
          }
          const curTracked = new Set<string>(rt.getIndexMap().keys())
          rt.writeTreeToWorktree(wtMap, curTracked)
          const idxMap = new Map<string, GitTreeEntryJson>()
          for (let k = 0; k < chosen.index.length; k++) {
            idxMap.set(chosen.index[k].path, chosen.index[k])
          }
          rt.setIndexFromMap(idxMap)
        }
        if (action === 'pop' || action === 'drop') {
          rt.state.stashes.splice(idx, 1)
        }
        rt.save()
        const msg = action === 'drop'
          ? `Dropped stash@{${idx}}\n`
          : `Restored ${chosen.message}${action === 'pop' ? `\nDropped stash@{${idx}}` : ''}\n`
        return new ShellCommandOutput(0, msg, '')
      }
      return new ShellCommandOutput(1, '', `git stash: 不支持的操作 '${action}'\n`)
    }

    if (sub === 'clean') {
      let force = false
      let dryRun = false
      for (let i = 0; i < subArgs.length; i++) {
        const a = subArgs[i]
        if (a.includes('f')) force = true
        if (a.includes('n') || a === '--dry-run') dryRun = true
      }
      if (!force && !dryRun) {
        return new ShellCommandOutput(128, '', 'fatal: clean.requireForce defaults to true and neither -i, -n, nor -f given; refusing to clean\n')
      }
      const indexMap = rt.getIndexMap()
      const headTree = rt.getHeadTreeMap()
      const wt = rt.readWorktreeMap()
      const ignoreRegs = rt.loadGitignoreRules()
      const out: string[] = []
      wt.forEach((_b: Uint8Array, p: string) => {
        if (!indexMap.has(p) && !headTree.has(p) && !rt.isIgnored(p, ignoreRegs)) {
          if (dryRun) {
            out.push(`Would remove ${p}`)
          } else {
            vfs.remove(`${VIRTUAL_WORKSPACE_ROOT}/${p}`, VIRTUAL_WORKSPACE_ROOT, false, true)
            out.push(`Removing ${p}`)
          }
        }
      })
      return new ShellCommandOutput(0, out.length > 0 ? `${out.join('\n')}\n` : '', '')
    }

    if (sub === 'rev-parse') {
      if (subArgs.includes('--show-toplevel')) {
        return new ShellCommandOutput(0, `${VIRTUAL_WORKSPACE_ROOT}\n`, '')
      }
      if (subArgs.includes('--is-inside-work-tree')) {
        return new ShellCommandOutput(0, 'true\n', '')
      }
      const shortMode = subArgs.includes('--short')
      const abbrevRef = subArgs.includes('--abbrev-ref')
      const revArg = subArgs.find((a: string): boolean => !a.startsWith('-')) ?? 'HEAD'
      if (abbrevRef && revArg === 'HEAD') {
        return new ShellCommandOutput(0, `${rt.state.headSymbolic !== '' ? rt.state.headSymbolic : 'HEAD'}\n`, '')
      }
      const full = rt.resolveRev(revArg)
      return new ShellCommandOutput(0, `${shortMode ? full.substring(0, 7) : full}\n`, '')
    }

    if (sub === 'blame') {
      let rangeStart = 1
      let rangeEnd = 999999
      let filePath = ''
      let i = 0
      while (i < subArgs.length) {
        const a = subArgs[i]
        if (a === '-L' && i + 1 < subArgs.length) {
          const parts = subArgs[++i].split(',')
          rangeStart = Math.max(1, Number.parseInt(parts[0], 10) || 1)
          if (parts.length > 1) rangeEnd = Math.max(rangeStart, Number.parseInt(parts[1], 10) || rangeEnd)
        } else if (!a.startsWith('-')) {
          filePath = a
        }
        i++
      }
      if (filePath === '') return new ShellCommandOutput(128, '', 'usage: git blame [-L start,end] <file>\n')
      const rel = rt.toRepoRelPath(filePath)
      const content = vfs.readText(`${VIRTUAL_WORKSPACE_ROOT}/${rel}`, VIRTUAL_WORKSPACE_ROOT)
      const lines = splitLinesForDiff(content)
      const headHash = rt.getHeadCommitHash()
      const headCommit = rt.getCommit(headHash)
      const shortSha = headHash !== '' ? headHash.substring(0, 8) : '00000000'
      const author = headCommit !== null ? headCommit.authorName : 'Not Committed Yet'
      const ts = headCommit !== null
        ? new Date(headCommit.timestampSec * 1000).toISOString().substring(0, 19).replace('T', ' ')
        : new Date().toISOString().substring(0, 19).replace('T', ' ')
      const out: string[] = []
      const endLine = Math.min(lines.length, rangeEnd)
      for (let ln = rangeStart; ln <= endLine; ln++) {
        out.push(`${shortSha} (${author} ${ts} ${`${ln}`.padStart(4, ' ')}) ${lines[ln - 1]}`)
      }
      return new ShellCommandOutput(0, out.length > 0 ? `${out.join('\n')}\n` : '', '')
    }

    return new ShellCommandOutput(1, '', `git: '${sub}' is not a git command. See 'git --help'.\n`)
  } catch (e) {
    const msg = e instanceof Error ? e.message : `${e}`
    return new ShellCommandOutput(128, '', `${msg.endsWith('\n') ? msg : `${msg}\n`}`)
  }
}
