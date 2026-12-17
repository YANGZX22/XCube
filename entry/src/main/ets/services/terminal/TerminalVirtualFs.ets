import { util } from '@kit.ArkTS'
import { fileIo } from '@kit.CoreFileKit'
import { getAttachmentStorageService } from '../AttachmentStorageService'
import {
  getDocumentAttachmentRegistryService,
  RegisteredDocumentAttachment
} from '../DocumentAttachmentRegistryService'
import {
  normalizePythonWorkspacePath,
  PythonWorkspaceFileData,
  PythonWorkspaceFileInfo,
  PythonWorkspaceService
} from '../PythonWorkspaceService'
import {
  getSystemFontRegistryService,
  VIRTUAL_FONTS_ROOT,
  VIRTUAL_NATIVE_SYSTEM_FONTS_DIR,
  VIRTUAL_SYSTEM_FONTS_DIR,
  VIRTUAL_XCUBE_FONTS_DIR
} from '../SystemFontRegistryService'
import { WorkspaceFileSnapshotItem } from '../../utils/WorkspaceDiffUtils'
import {
  decodeWorkspaceContent,
  decodeWorkspaceText,
  encodeWorkspaceBytes,
  getWorkspaceMimeType
} from '../../utils/WorkspaceFileCodec'

export const VIRTUAL_WORKSPACE_ROOT: string = '/workspace'
export const VIRTUAL_TMP_ROOT: string = '/tmp'

/**
 * HarmonyOS `@kit.ArkTS` `util.TextEncoder.encodeInto('')` returns `undefined` for empty strings.
 * Always use this helper so empty text safely encodes to an empty `Uint8Array(0)`.
 */
export function encodeUtf8Bytes(text: string): Uint8Array {
  if (text.length === 0) {
    return new Uint8Array(0)
  }
  const encoded = new util.TextEncoder().encodeInto(text)
  return encoded !== undefined ? encoded : new Uint8Array(0)
}
export const VIRTUAL_OUTPUT_ROOT: string = '/output'
export const VIRTUAL_ATTACHMENTS_ROOT: string = '/attachments'

export type VirtualSpaceKind =
  'root' | 'workspace' | 'tmp' | 'output' | 'attachments' | 'dev' | 'etc' | 'proc' | 'bin' | 'usr' | 'fonts' | 'system'

export const SUPPORTED_VIRTUAL_BINARIES: string[] = [
  '[', 'alias', 'arch', 'attachments', 'awk', 'base32', 'base64', 'basename', 'bash', 'bc',
  'builtin', 'cat', 'cd', 'chmod', 'chown', 'cksum', 'clear', 'column', 'comm', 'command',
  'cp', 'curl', 'cut', 'date', 'dd', 'declare', 'df', 'diff', 'dirname', 'dirs', 'du',
  'echo', 'egrep', 'env', 'eval', 'exec', 'exit', 'expand', 'export', 'expr', 'false',
  'fc-list', 'fc-match', 'fgrep', 'file', 'find', 'fmt', 'fold', 'free', 'gawk', 'getopts', 'git', 'grep', 'groups',
  'gunzip', 'gzip', 'hash', 'head', 'help', 'hexdump', 'history', 'hostname', 'id',
  'import-attachment', 'inspect', 'jobs', 'join', 'jq', 'kill', 'let', 'ln', 'local', 'ls',
  'lscpu', 'md5sum', 'mkdir', 'mktemp', 'mv', 'nl', 'node', 'nproc', 'ocr', 'od', 'paste',
  'patch', 'pdftotext', 'pip', 'pip3', 'popd', 'printenv', 'printf', 'ps', 'pushd', 'pwd',
  'pytest', 'python', 'python3', 'read', 'readlink', 'readonly', 'realpath', 'return', 'rev',
  'rg', 'rm', 'rmdir', 'sed', 'seq', 'set', 'sh', 'sha1sum', 'sha256sum', 'sha512sum',
  'shift', 'shuf', 'sleep', 'sort', 'source', 'split', 'sqlite3', 'stat', 'strings', 'tac',
  'tail', 'tar', 'tee', 'test', 'time', 'timeout', 'top', 'touch', 'tr', 'trap', 'tree',
  'true', 'type', 'typeset', 'ulimit', 'umask', 'unalias', 'uname', 'unexpand', 'uniq',
  'unset', 'unzip', 'uptime', 'uuidgen', 'view', 'wc', 'wget', 'which', 'whoami', 'xargs',
  'xxd', 'yes', 'yq', 'zcat', 'zip'
]

export class ResolvedVirtualPath {
  space: VirtualSpaceKind = 'workspace'
  relativePath: string = ''
  virtualPath: string = VIRTUAL_WORKSPACE_ROOT
}

export class VirtualFileEntry {
  name: string = ''
  virtualPath: string = ''
  relativePath: string = ''
  space: VirtualSpaceKind = 'workspace'
  isDirectory: boolean = false
  size: number = 0
  modifiedAt: number = 0
  mode: number = 0o644
  extraNote: string = ''
}

export class VirtualAttachmentItem {
  virtualName: string = ''
  sanitizedWorkspaceName: string = ''
  attachment: RegisteredDocumentAttachment

  constructor(virtualName: string, sanitizedWorkspaceName: string, attachment: RegisteredDocumentAttachment) {
    this.virtualName = virtualName
    this.sanitizedWorkspaceName = sanitizedWorkspaceName
    this.attachment = attachment
  }
}

class InMemoryFileRecord {
  bytes: Uint8Array = new Uint8Array(0)
  modifiedAt: number = 0

  constructor(bytes: Uint8Array, modifiedAt: number) {
    const copy = new Uint8Array(bytes.byteLength)
    copy.set(bytes)
    this.bytes = copy
    this.modifiedAt = modifiedAt
  }
}

class InMemoryTreeStore {
  files: Map<string, InMemoryFileRecord> = new Map()
  directories: Set<string> = new Set()
}

const sessionTmpStores: Map<string, InMemoryTreeStore> = new Map()
const sessionFallbackWorkspaceStores: Map<string, InMemoryTreeStore> = new Map()
const sessionFallbackGitJson: Map<string, string> = new Map()
const bootTimestampMs: number = Date.now()
let prngSeed: number = (Date.now() ^ 0x9E3779B9) >>> 0

function nextPseudoRandomBytes(count: number): Uint8Array {
  const safeCount = Math.max(0, Math.min(count, 1024 * 1024))
  const out = new Uint8Array(safeCount)
  let s = (prngSeed ^ (Date.now() & 0xFFFFFFFF)) >>> 0
  if (s === 0) {
    s = 0x6D2B79F5
  }
  for (let i = 0; i < safeCount; i++) {
    s ^= (s << 13) >>> 0
    s ^= (s >>> 17) >>> 0
    s ^= (s << 5) >>> 0
    out[i] = s & 0xFF
  }
  prngSeed = s >>> 0
  return out
}

export function clearVirtualSessionMemory(sessionId: string): void {
  const key = sessionId.trim()
  if (key === '') {
    return
  }
  sessionTmpStores.delete(key)
  sessionFallbackWorkspaceStores.delete(key)
  sessionFallbackGitJson.delete(key)
}

export function readSessionGitStateJson(sessionId: string, workspace: PythonWorkspaceService): string {
  const key = sessionId.trim()
  if (key === '') {
    return ''
  }
  if (workspace.isReady()) {
    return workspace.readGitStateJson(key)
  }
  return sessionFallbackGitJson.get(key) ?? ''
}

export function writeSessionGitStateJson(sessionId: string, json: string, workspace: PythonWorkspaceService): void {
  const key = sessionId.trim()
  if (key === '') {
    return
  }
  if (workspace.isReady()) {
    workspace.writeGitStateJson(key, json)
  } else {
    sessionFallbackGitJson.set(key, json)
  }
}

export function sanitizeVirtualAttachmentFileName(rawName: string, fallbackId: string): string {
  const trimmedName = rawName.trim()
  const baseSource = trimmedName !== '' ? trimmedName : (fallbackId.trim() !== '' ? fallbackId.trim() : 'attachment')
  const sepIdx = Math.max(baseSource.lastIndexOf('/'), baseSource.lastIndexOf('\\'), baseSource.lastIndexOf(':'))
  let fileName = (sepIdx >= 0 && sepIdx < baseSource.length - 1) ? baseSource.substring(sepIdx + 1) : baseSource
  fileName = fileName.replace(/[\u0000-\u001F\u007F\\/:*?"<>|]/g, '_').trim()
  while (fileName.startsWith('.') && fileName.length > 1 && fileName.charAt(1) === '.') {
    fileName = fileName.substring(1)
  }
  if (fileName === '' || fileName === '.' || fileName === '..') {
    fileName = fallbackId.trim() !== ''
      ? fallbackId.trim().replace(/[\u0000-\u001F\u007F\\/:*?"<>|]/g, '_')
      : 'attachment'
  }
  if (fileName.length > 180) {
    const dotIdx = fileName.lastIndexOf('.')
    const ext = dotIdx > 0 && fileName.length - dotIdx <= 16 ? fileName.substring(dotIdx) : ''
    fileName = `${fileName.substring(0, 180 - ext.length)}${ext}`
  }
  return fileName
}

export function listSessionVirtualAttachments(sessionId: string): VirtualAttachmentItem[] {
  if (sessionId.trim() === '') {
    return []
  }
  const inputList = getDocumentAttachmentRegistryService().listInputAttachments(sessionId)
  const entries: VirtualAttachmentItem[] = []
  const usedVirtualNames = new Set<string>()
  const assignedNames: string[] = new Array<string>(inputList.length)
  for (let i = inputList.length - 1; i >= 0; i--) {
    const att = inputList[i]
    const clean = sanitizeVirtualAttachmentFileName(att.name, att.attachmentId)
    let candidate = clean
    if (usedVirtualNames.has(candidate)) {
      const safeId = sanitizeVirtualAttachmentFileName(att.attachmentId, `att_${i}`)
      candidate = `${safeId}__${clean}`
    }
    usedVirtualNames.add(candidate)
    assignedNames[i] = candidate
  }
  for (let i = 0; i < inputList.length; i++) {
    const att = inputList[i]
    const clean = sanitizeVirtualAttachmentFileName(att.name, att.attachmentId)
    entries.push(new VirtualAttachmentItem(assignedNames[i], clean, att))
  }
  return entries
}

export function resolveSessionVirtualAttachment(sessionId: string, rawSelector: string): VirtualAttachmentItem | null {
  const selector = rawSelector.trim().replace(/^\/+|\/+$/g, '')
  if (sessionId.trim() === '' || selector === '') {
    return null
  }
  const entries = listSessionVirtualAttachments(sessionId)
  for (let i = 0; i < entries.length; i++) {
    if (entries[i].attachment.attachmentId === selector || entries[i].virtualName === selector) {
      return entries[i]
    }
  }
  for (let i = entries.length - 1; i >= 0; i--) {
    if (entries[i].attachment.name === selector || entries[i].sanitizedWorkspaceName === selector) {
      return entries[i]
    }
  }
  const lower = selector.toLowerCase()
  for (let i = entries.length - 1; i >= 0; i--) {
    if (entries[i].virtualName.toLowerCase() === lower ||
      entries[i].attachment.name.toLowerCase() === lower ||
      entries[i].sanitizedWorkspaceName.toLowerCase() === lower) {
      return entries[i]
    }
  }
  const direct = getDocumentAttachmentRegistryService().getAttachment(sessionId, selector)
  if (direct !== null) {
    const clean = sanitizeVirtualAttachmentFileName(direct.name, direct.attachmentId)
    return new VirtualAttachmentItem(clean, clean, direct)
  }
  return null
}

export function normalizePosixVirtualPath(rawInput: string, currentVirtualCwd: string): string {
  let raw = rawInput.trim().replace(/\\/g, '/')
  const baseCwd = currentVirtualCwd.trim() !== '' ? currentVirtualCwd.trim() : VIRTUAL_WORKSPACE_ROOT
  if (raw === '' || raw === '~') {
    return VIRTUAL_WORKSPACE_ROOT
  }
  if (raw.startsWith('~/')) {
    raw = `${VIRTUAL_WORKSPACE_ROOT}/${raw.substring(2)}`
  } else if (raw.startsWith('/tmp/xcube-python-workspace')) {
    const tail = raw.substring('/tmp/xcube-python-workspace'.length).replace(/^\/+/, '')
    raw = tail === '' ? VIRTUAL_WORKSPACE_ROOT : `${VIRTUAL_WORKSPACE_ROOT}/${tail}`
  } else if (raw.startsWith('/tmp/xcube-python-output')) {
    const tail = raw.substring('/tmp/xcube-python-output'.length).replace(/^\/+/, '')
    raw = tail === '' ? VIRTUAL_OUTPUT_ROOT : `${VIRTUAL_OUTPUT_ROOT}/${tail}`
  } else if (!raw.startsWith('/')) {
    raw = baseCwd === '/' ? `/${raw}` : `${baseCwd}/${raw}`
  }

  const parts = raw.split('/')
  const stack: string[] = []
  for (let i = 0; i < parts.length; i++) {
    const seg = parts[i]
    if (seg === '' || seg === '.') {
      continue
    }
    if (seg === '..') {
      if (stack.length > 0) {
        stack.pop()
      }
      continue
    }
    stack.push(seg)
  }
  return stack.length === 0 ? '/' : `/${stack.join('/')}`
}

export function classifyVirtualPath(rawInput: string, currentVirtualCwd: string): ResolvedVirtualPath {
  const trimmed = rawInput.trim().replace(/\\/g, '/')
  // Strict upward traversal guard when explicitly escaping /workspace via relative ../
  if (!trimmed.startsWith('/') && !trimmed.startsWith('~')) {
    const base = currentVirtualCwd.trim() !== '' ? currentVirtualCwd.trim() : VIRTUAL_WORKSPACE_ROOT
    if (base === VIRTUAL_WORKSPACE_ROOT || base.startsWith(`${VIRTUAL_WORKSPACE_ROOT}/`)) {
      const baseSegs = base.split('/').filter((s: string): boolean => s !== '')
      const relSegs = trimmed.split('/')
      const testStack: string[] = baseSegs.slice()
      for (let i = 0; i < relSegs.length; i++) {
        const s = relSegs[i]
        if (s === '' || s === '.') continue
        if (s === '..') {
          if (testStack.length <= 1 && testStack[0] === 'workspace') {
            // Allow `cd /tmp` or `ls /`, or `../tmp` resolving cleanly inside virtual root,
            // UNLESS attempting to climb above `/` itself!
            if (testStack.length === 0) {
              throw new Error(`权限拒绝: 路径不能越过根目录 /`)
            }
          }
          if (testStack.length === 0) {
            throw new Error(`权限拒绝: 路径不能越过根目录 /`)
          }
          testStack.pop()
        } else {
          testStack.push(s)
        }
      }
    }
  }

  const normalized = normalizePosixVirtualPath(rawInput, currentVirtualCwd)
  const out = new ResolvedVirtualPath()
  out.virtualPath = normalized

  if (normalized === '/') {
    out.space = 'root'
    out.relativePath = ''
    return out
  }

  const firstSlash = normalized.indexOf('/', 1)
  const top = firstSlash < 0 ? normalized.substring(1) : normalized.substring(1, firstSlash)
  const sub = firstSlash < 0 ? '' : normalized.substring(firstSlash + 1)

  if (top === 'workspace') {
    out.space = 'workspace'
    out.relativePath = sub === '' ? '' : normalizePythonWorkspacePath(sub)
    return out
  }
  if (top === 'tmp') {
    out.space = 'tmp'
    out.relativePath = sub === '' ? '' : normalizeRelativeScratchPath(sub)
    return out
  }
  if (top === 'output') {
    out.space = 'output'
    out.relativePath = sub === '' ? '' : normalizePythonWorkspacePath(sub)
    return out
  }
  if (top === 'attachments') {
    out.space = 'attachments'
    out.relativePath = sub
    return out
  }
  if (top === 'dev') {
    out.space = 'dev'
    out.relativePath = sub
    return out
  }
  if (top === 'etc') {
    out.space = 'etc'
    out.relativePath = sub
    return out
  }
  if (top === 'proc') {
    out.space = 'proc'
    out.relativePath = sub
    return out
  }
  if (top === 'bin') {
    out.space = 'bin'
    out.relativePath = sub
    return out
  }
  if (top === 'usr') {
    if (sub === '') {
      out.space = 'usr'
      out.relativePath = ''
      return out
    }
    if (sub === 'bin' || sub.startsWith('bin/')) {
      out.space = 'bin'
      out.relativePath = sub === 'bin' ? '' : sub.substring(4)
      return out
    }
    if (sub === 'share') {
      out.space = 'usr'
      out.relativePath = 'share'
      return out
    }
    if (sub === 'share/fonts' || sub.startsWith('share/fonts/')) {
      out.space = 'fonts'
      out.relativePath = sub === 'share/fonts' ? '' : sub.substring('share/fonts/'.length)
      return out
    }
  }
  if (top === 'system') {
    if (sub === '') {
      out.space = 'system'
      out.relativePath = ''
      return out
    }
    if (sub === 'fonts' || sub.startsWith('fonts/')) {
      out.space = 'fonts'
      out.relativePath = sub === 'fonts' ? 'system' : `system/${sub.substring('fonts/'.length)}`
      return out
    }
  }

  throw new Error(
    `权限拒绝: 沙箱不支持访问宿主路径 ${normalized}（可用挂载目录: /workspace、/tmp、/attachments、/output、/usr/share/fonts、/system/fonts、/dev、/etc、/proc、/bin）`
  )
}

function normalizeRelativeScratchPath(rawPath: string): string {
  const cleaned = rawPath.trim().replace(/^\/+|\/+$/g, '')
  if (cleaned === '') {
    return ''
  }
  if (cleaned.length > 320) {
    throw new Error('/tmp 路径过长')
  }
  const parts = cleaned.split('/')
  if (parts.length > 12) {
    throw new Error('/tmp 目录层级最多 12 层')
  }
  for (let i = 0; i < parts.length; i++) {
    const p = parts[i]
    if (p === '' || p === '.' || p === '..' || /[\u0000-\u001F\u007F\\:*?"<>|]/.test(p)) {
      throw new Error(`/tmp 路径包含非法段: ${p}`)
    }
  }
  return parts.join('/')
}

export function globPatternToRegExp(pattern: string): RegExp {
  let regex = '^'
  let i = 0
  while (i < pattern.length) {
    const ch = pattern.charAt(i)
    if (ch === '*') {
      if (i + 1 < pattern.length && pattern.charAt(i + 1) === '*') {
        regex += '.*'
        i += 2
        if (i < pattern.length && pattern.charAt(i) === '/') {
          i++
        }
        continue
      }
      regex += '[^/]*'
      i++
      continue
    }
    if (ch === '?') {
      regex += '[^/]'
      i++
      continue
    }
    if (ch === '[') {
      let close = i + 1
      if (close < pattern.length && (pattern.charAt(close) === '!' || pattern.charAt(close) === '^')) {
        close++
      }
      if (close < pattern.length && pattern.charAt(close) === ']') {
        close++
      }
      while (close < pattern.length && pattern.charAt(close) !== ']') {
        close++
      }
      if (close < pattern.length) {
        let cls = pattern.substring(i + 1, close)
        if (cls.startsWith('!')) {
          cls = `^${cls.substring(1)}`
        }
        regex += `[${cls}]`
        i = close + 1
        continue
      }
    }
    if ('\\^$.|+()[]{}'.includes(ch)) {
      regex += `\\${ch}`
    } else {
      regex += ch
    }
    i++
  }
  regex += '$'
  return new RegExp(regex)
}

export function formatPosixMode(mode: number, isDir: boolean): string {
  const prefix = isDir ? 'd' : '-'
  const bits: string[] = [
    (mode & 0o400) !== 0 ? 'r' : '-',
    (mode & 0o200) !== 0 ? 'w' : '-',
    (mode & 0o100) !== 0 ? 'x' : '-',
    (mode & 0o040) !== 0 ? 'r' : '-',
    (mode & 0o020) !== 0 ? 'w' : '-',
    (mode & 0o010) !== 0 ? 'x' : '-',
    (mode & 0o004) !== 0 ? 'r' : '-',
    (mode & 0o002) !== 0 ? 'w' : '-',
    (mode & 0o001) !== 0 ? 'x' : '-'
  ]
  return `${prefix}${bits.join('')}`
}

export function applyChmodSpec(currentMode: number, spec: string): number {
  const trimmed = spec.trim()
  if (/^[0-7]{3,4}$/.test(trimmed)) {
    const oct = trimmed.length === 4 ? trimmed.substring(1) : trimmed
    return Number.parseInt(oct, 8)
  }
  let mode = currentMode
  const clauses = trimmed.split(',')
  for (let c = 0; c < clauses.length; c++) {
    const clause = clauses[c].trim()
    const match = /^([ugoa]*)([+\-=])([rwxXst]+)$/.exec(clause)
    if (match === null) {
      throw new Error(`无效权限模式 '${spec}'`)
    }
    const whoRaw = match[1] === '' ? 'a' : match[1]
    const op = match[2]
    const perms = match[3]
    let mask = 0
    if (perms.includes('r')) mask |= 0o4
    if (perms.includes('w')) mask |= 0o2
    if (perms.includes('x') || (perms.includes('X') && (mode & 0o111) !== 0)) mask |= 0o1

    let fullMask = 0
    let clearMask = 0
    if (whoRaw.includes('u') || whoRaw.includes('a')) {
      fullMask |= (mask << 6)
      clearMask |= 0o700
    }
    if (whoRaw.includes('g') || whoRaw.includes('a')) {
      fullMask |= (mask << 3)
      clearMask |= 0o070
    }
    if (whoRaw.includes('o') || whoRaw.includes('a')) {
      fullMask |= mask
      clearMask |= 0o007
    }
    if (op === '+') {
      mode |= fullMask
    } else if (op === '-') {
      mode &= (~fullMask) & 0o777
    } else if (op === '=') {
      mode = (mode & ((~clearMask) & 0o777)) | fullMask
    }
  }
  return mode & 0o777
}

export class TerminalVirtualFs {
  readonly sessionId: string
  readonly workspace: PythonWorkspaceService
  readonly fileModes: Map<string, number>
  private stagedOutputs: Map<string, InMemoryFileRecord> = new Map()
  private onStageOutput: (relativePath: string, bytes: Uint8Array) => void
  private getEnvSnapshot: () => Map<string, string>
  private getCwdSnapshot: () => string

  constructor(
    sessionId: string,
    workspace: PythonWorkspaceService,
    fileModes: Map<string, number>,
    onStageOutput: (relativePath: string, bytes: Uint8Array) => void,
    getEnvSnapshot: () => Map<string, string>,
    getCwdSnapshot: () => string
  ) {
    this.sessionId = sessionId.trim()
    this.workspace = workspace
    this.fileModes = fileModes
    this.onStageOutput = onStageOutput
    this.getEnvSnapshot = getEnvSnapshot
    this.getCwdSnapshot = getCwdSnapshot
  }

  private getTmpStore(): InMemoryTreeStore {
    const key = this.sessionId !== '' ? this.sessionId : '__ephemeral__'
    let store = sessionTmpStores.get(key)
    if (store === undefined) {
      store = new InMemoryTreeStore()
      sessionTmpStores.set(key, store)
    }
    return store
  }

  private getFallbackWorkspaceStore(): InMemoryTreeStore {
    const key = this.sessionId !== '' ? this.sessionId : '__ephemeral__'
    let store = sessionFallbackWorkspaceStores.get(key)
    if (store === undefined) {
      store = new InMemoryTreeStore()
      sessionFallbackWorkspaceStores.set(key, store)
    }
    return store
  }

  private useDiskWorkspace(): boolean {
    return this.sessionId !== '' && this.workspace.isReady()
  }

  private ensureParentDirsInStore(store: InMemoryTreeStore, relPath: string): void {
    const parts = relPath.split('/')
    let acc = ''
    for (let i = 0; i < parts.length - 1; i++) {
      acc = acc === '' ? parts[i] : `${acc}/${parts[i]}`
      store.directories.add(acc)
    }
  }

  private collectStoreDirs(store: InMemoryTreeStore): string[] {
    const set = new Set<string>()
    store.directories.forEach((d: string) => set.add(d))
    store.files.forEach((_rec: InMemoryFileRecord, p: string) => {
      const parts = p.split('/')
      let acc = ''
      for (let i = 0; i < parts.length - 1; i++) {
        acc = acc === '' ? parts[i] : `${acc}/${parts[i]}`
        set.add(acc)
      }
    })
    const arr = Array.from(set)
    arr.sort((a: string, b: string): number => a.localeCompare(b))
    return arr
  }

  collectWorkspaceDirectories(): string[] {
    if (this.sessionId === '') {
      return []
    }
    if (!this.useDiskWorkspace()) {
      return this.collectStoreDirs(this.getFallbackWorkspaceStore())
    }
    const set = new Set<string>()
    const explicit = this.workspace.listDirectories(this.sessionId)
    for (let i = 0; i < explicit.length; i++) {
      set.add(explicit[i])
    }
    const files = this.workspace.listFiles(this.sessionId)
    for (let i = 0; i < files.length; i++) {
      const parts = files[i].path.split('/')
      let acc = ''
      for (let p = 0; p < parts.length - 1; p++) {
        acc = acc === '' ? parts[p] : `${acc}/${parts[p]}`
        set.add(acc)
      }
    }
    const list = Array.from(set)
    list.sort((a: string, b: string): number => a.localeCompare(b))
    return list
  }

  listWorkspaceFiles(): PythonWorkspaceFileInfo[] {
    if (this.sessionId === '') {
      return []
    }
    if (this.useDiskWorkspace()) {
      return this.workspace.listFiles(this.sessionId)
    }
    const store = this.getFallbackWorkspaceStore()
    const out: PythonWorkspaceFileInfo[] = []
    store.files.forEach((rec: InMemoryFileRecord, p: string) => {
      out.push(new PythonWorkspaceFileInfo(p, rec.bytes.byteLength, rec.modifiedAt))
    })
    out.sort((a: PythonWorkspaceFileInfo, b: PythonWorkspaceFileInfo): number => a.path.localeCompare(b.path))
    return out
  }

  captureWorkspaceSnapshots(): WorkspaceFileSnapshotItem[] {
    if (this.sessionId === '') {
      return []
    }
    if (this.useDiskWorkspace()) {
      return this.workspace.captureFileSnapshots(this.sessionId)
    }
    const store = this.getFallbackWorkspaceStore()
    const items: WorkspaceFileSnapshotItem[] = []
    const paths = Array.from(store.files.keys()).sort()
    for (let i = 0; i < paths.length; i++) {
      const p = paths[i]
      const rec = store.files.get(p)!
      const copy = new Uint8Array(rec.bytes.byteLength)
      copy.set(rec.bytes)
      items.push(new WorkspaceFileSnapshotItem(p, copy, rec.modifiedAt, getWorkspaceMimeType(p)))
    }
    return items
  }

  snapshotWorkspaceData(): PythonWorkspaceFileData[] {
    if (this.sessionId === '') {
      return []
    }
    if (this.useDiskWorkspace()) {
      return this.workspace.snapshot(this.sessionId)
    }
    const store = this.getFallbackWorkspaceStore()
    const out: PythonWorkspaceFileData[] = []
    const paths = Array.from(store.files.keys()).sort()
    for (let i = 0; i < paths.length; i++) {
      const p = paths[i]
      const rec = store.files.get(p)!
      out.push(new PythonWorkspaceFileData(p, encodeWorkspaceBytes(rec.bytes), rec.bytes.byteLength, 'base64'))
    }
    return out
  }

  syncWorkspaceData(files: PythonWorkspaceFileData[]): void {
    if (this.sessionId === '') {
      return
    }
    if (this.useDiskWorkspace()) {
      this.workspace.syncSnapshot(this.sessionId, files)
      return
    }
    const store = this.getFallbackWorkspaceStore()
    store.files.clear()
    for (let i = 0; i < files.length; i++) {
      const p = normalizePythonWorkspacePath(files[i].path)
      const bytes = decodeWorkspaceContent(files[i].content, files[i].encoding)
      this.ensureParentDirsInStore(store, p)
      store.files.set(p, new InMemoryFileRecord(bytes, Date.now()))
    }
  }

  snapshotTmpData(): PythonWorkspaceFileData[] {
    const store = this.getTmpStore()
    const out: PythonWorkspaceFileData[] = []
    const paths = Array.from(store.files.keys()).sort()
    for (let i = 0; i < paths.length; i++) {
      const p = paths[i]
      const rec = store.files.get(p)!
      out.push(new PythonWorkspaceFileData(p, encodeWorkspaceBytes(rec.bytes), rec.bytes.byteLength, 'base64'))
    }
    return out
  }

  syncTmpData(files: PythonWorkspaceFileData[]): void {
    const store = this.getTmpStore()
    store.files.clear()
    for (let i = 0; i < files.length; i++) {
      const p = normalizeRelativeScratchPath(files[i].path)
      if (p === '') continue
      const bytes = decodeWorkspaceContent(files[i].content, files[i].encoding)
      this.ensureParentDirsInStore(store, p)
      store.files.set(p, new InMemoryFileRecord(bytes, Date.now()))
    }
  }

  resolve(rawPath: string, currentVirtualCwd: string): ResolvedVirtualPath {
    return classifyVirtualPath(rawPath, currentVirtualCwd)
  }

  private getSyntheticFileText(space: VirtualSpaceKind, rel: string): string | null {
    if (space === 'etc') {
      if (rel === 'os-release') {
        return [
          'NAME="XCube Sandbox Linux"',
          'ID=xcube',
          'ID_LIKE=debian',
          'VERSION_ID="1.0"',
          'PRETTY_NAME="XCube Virtual Linux Sandbox (HarmonyOS NEXT)"',
          'HOME_URL="https://xcube.local/"',
          ''
        ].join('\n')
      }
      if (rel === 'hostname') return 'xcube-sandbox\n'
      if (rel === 'hosts') return '127.0.0.1\tlocalhost xcube-sandbox\n::1\t\tlocalhost ip6-localhost\n'
      if (rel === 'passwd') return 'sandbox:x:1000:1000:XCube Sandbox:/workspace:/bin/bash\nroot:x:0:0:root:/root:/bin/bash\n'
      if (rel === 'group') return 'sandbox:x:1000:sandbox\nroot:x:0:\n'
      if (rel === 'shells') return '/bin/sh\n/bin/bash\n/usr/bin/sh\n/usr/bin/bash\n'
      if (rel === 'issue') return 'XCube Virtual Linux Sandbox \\n \\l\n'
      if (rel === 'resolv.conf') return 'nameserver 127.0.0.53\n'
    }
    if (space === 'proc') {
      const upSec = ((Date.now() - bootTimestampMs) / 1000).toFixed(2)
      if (rel === 'version') {
        return 'Linux version 6.6.0-xcube-sandbox (sandbox@harmonyos) (Pyodide WASM / ArkWeb V8) #1 SMP PREEMPT_DYNAMIC\n'
      }
      if (rel === 'uptime') return `${upSec} ${upSec}\n`
      if (rel === 'loadavg') return '0.08 0.05 0.01 1/16 1001\n'
      if (rel === 'cpuinfo') {
        return [
          'processor\t: 0',
          'model name\t: HarmonyOS Virtual Sandbox CPU',
          'cpu cores\t: 4',
          'Features\t: fp asimd evtstrm aes pmull sha1 sha2 crc32',
          ''
        ].join('\n')
      }
      if (rel === 'meminfo') {
        return [
          'MemTotal:        4194304 kB',
          'MemFree:         2621440 kB',
          'MemAvailable:    3145728 kB',
          'Buffers:          131072 kB',
          'Cached:           524288 kB',
          'SwapTotal:             0 kB',
          'SwapFree:              0 kB',
          ''
        ].join('\n')
      }
      if (rel === 'mounts') {
        return [
          'workspace /workspace xcubefs rw,relatime 0 0',
          'tmpfs /tmp tmpfs rw,nosuid,nodev 0 0',
          'attachments /attachments rofs ro,relatime 0 0',
          'output /output outfs rw,relatime 0 0',
          'proc /proc proc ro,relatime 0 0',
          ''
        ].join('\n')
      }
      if (rel === 'self/cwd') return `${this.getCwdSnapshot()}\n`
      if (rel === 'self/environ') {
        const parts: string[] = []
        this.getEnvSnapshot().forEach((val: string, key: string) => {
          parts.push(`${key}=${val}`)
        })
        return `${parts.join('\n')}\n`
      }
    }
    return null
  }

  getMode(virtualPath: string, isDir: boolean, space: VirtualSpaceKind): number {
    if (isDir) {
      return (space === 'attachments' || space === 'etc' || space === 'proc' ||
        space === 'bin' || space === 'usr' || space === 'fonts' || space === 'system')
        ? 0o555 : 0o755
    }
    if (space === 'bin') return 0o755
    if (space === 'attachments' || space === 'etc' || space === 'proc' || space === 'fonts' || space === 'system') {
      return 0o444
    }
    if (space === 'dev') return 0o666
    const custom = this.fileModes.get(virtualPath)
    if (custom !== undefined) {
      return custom
    }
    if (virtualPath.endsWith('.sh') || virtualPath.endsWith('.py')) {
      return 0o644
    }
    return 0o644
  }

  stat(rawPath: string, currentCwd: string): VirtualFileEntry | null {
    let resolved: ResolvedVirtualPath
    try {
      resolved = this.resolve(rawPath, currentCwd)
    } catch (_e) {
      return null
    }
    const entry = new VirtualFileEntry()
    entry.virtualPath = resolved.virtualPath
    entry.relativePath = resolved.relativePath
    entry.space = resolved.space
    const slashIdx = resolved.virtualPath.lastIndexOf('/')
    entry.name = resolved.virtualPath === '/' ? '/' : resolved.virtualPath.substring(slashIdx + 1)

    if (resolved.space === 'root' || resolved.space === 'usr' || resolved.space === 'system') {
      if (resolved.space === 'usr' && resolved.relativePath !== '' && resolved.relativePath !== 'share') {
        return null
      }
      entry.isDirectory = true
      entry.mode = resolved.space === 'root' ? 0o755 : 0o555
      entry.modifiedAt = bootTimestampMs
      return entry
    }

    if (resolved.space === 'fonts') {
      const rel = resolved.relativePath
      if (rel === '' || rel === 'system' || rel === 'xcube') {
        entry.isDirectory = true
        entry.mode = 0o555
        entry.modifiedAt = bootTimestampMs
        return entry
      }
      if (rel === 'system/fonts.json') {
        const json = getSystemFontRegistryService().buildManifestJson()
        entry.isDirectory = false
        entry.mode = 0o444
        entry.size = encodeUtf8Bytes(json).byteLength
        entry.modifiedAt = bootTimestampMs
        return entry
      }
      if (rel.startsWith('system/') && !rel.substring(7).includes('/')) {
        const f = getSystemFontRegistryService().getSystemFont(rel.substring(7))
        if (f !== null) {
          entry.isDirectory = false
          entry.mode = 0o444
          entry.size = f.size
          entry.modifiedAt = bootTimestampMs
          entry.extraNote = `[${f.family}; ${f.subfamily}]`
          return entry
        }
      }
      if (rel.startsWith('xcube/') && !rel.substring(6).includes('/')) {
        const f = getSystemFontRegistryService().getXcubeFont(rel.substring(6))
        if (f !== null) {
          entry.isDirectory = false
          entry.mode = 0o444
          entry.size = f.size
          entry.modifiedAt = bootTimestampMs
          entry.extraNote = `[${f.family}; ${f.subfamily}]`
          return entry
        }
      }
      return null
    }

    if (resolved.space === 'bin') {
      if (resolved.relativePath === '') {
        entry.isDirectory = true
        entry.mode = 0o555
        entry.modifiedAt = bootTimestampMs
        return entry
      }
      if (SUPPORTED_VIRTUAL_BINARIES.includes(resolved.relativePath)) {
        entry.isDirectory = false
        entry.mode = 0o755
        entry.size = 0
        entry.modifiedAt = bootTimestampMs
        return entry
      }
      return null
    }

    if (resolved.space === 'dev') {
      if (resolved.relativePath === '') {
        entry.isDirectory = true
        entry.mode = 0o555
        return entry
      }
      const devs: string[] = ['null', 'zero', 'urandom', 'random', 'stdin', 'stdout', 'stderr']
      if (devs.includes(resolved.relativePath)) {
        entry.isDirectory = false
        entry.mode = 0o666
        return entry
      }
      return null
    }

    if (resolved.space === 'etc' || resolved.space === 'proc') {
      if (resolved.relativePath === '' || (resolved.space === 'proc' && resolved.relativePath === 'self')) {
        entry.isDirectory = true
        entry.mode = 0o555
        return entry
      }
      const txt = this.getSyntheticFileText(resolved.space, resolved.relativePath)
      if (txt !== null) {
        entry.isDirectory = false
        entry.mode = 0o444
        entry.size = encodeUtf8Bytes(txt).byteLength
        entry.modifiedAt = bootTimestampMs
        return entry
      }
      return null
    }

    if (resolved.space === 'attachments') {
      if (resolved.relativePath === '') {
        entry.isDirectory = true
        entry.mode = 0o555
        return entry
      }
      const att = resolveSessionVirtualAttachment(this.sessionId, resolved.relativePath)
      if (att === null) {
        return null
      }
      entry.name = att.virtualName
      entry.isDirectory = false
      entry.size = att.attachment.size
      entry.modifiedAt = bootTimestampMs
      entry.mode = 0o444
      entry.extraNote = `[id=${att.attachment.attachmentId}]`
      return entry
    }

    if (resolved.space === 'output') {
      if (resolved.relativePath === '') {
        entry.isDirectory = true
        entry.mode = 0o755
        return entry
      }
      const rec = this.stagedOutputs.get(resolved.relativePath)
      if (rec === undefined) {
        return null
      }
      entry.isDirectory = false
      entry.size = rec.bytes.byteLength
      entry.modifiedAt = rec.modifiedAt
      entry.mode = 0o644
      return entry
    }

    if (resolved.space === 'tmp') {
      const store = this.getTmpStore()
      if (resolved.relativePath === '') {
        entry.isDirectory = true
        entry.mode = 0o755
        return entry
      }
      const rec = store.files.get(resolved.relativePath)
      if (rec !== undefined) {
        entry.isDirectory = false
        entry.size = rec.bytes.byteLength
        entry.modifiedAt = rec.modifiedAt
        entry.mode = this.getMode(resolved.virtualPath, false, 'tmp')
        return entry
      }
      const dirs = this.collectStoreDirs(store)
      if (dirs.includes(resolved.relativePath)) {
        entry.isDirectory = true
        entry.mode = 0o755
        return entry
      }
      return null
    }

    // space === 'workspace'
    if (resolved.relativePath === '') {
      entry.isDirectory = true
      entry.mode = 0o755
      return entry
    }
    const files = this.listWorkspaceFiles()
    for (let i = 0; i < files.length; i++) {
      if (files[i].path === resolved.relativePath) {
        entry.isDirectory = false
        entry.size = files[i].size
        entry.modifiedAt = files[i].modifiedAt
        entry.mode = this.getMode(resolved.virtualPath, false, 'workspace')
        return entry
      }
    }
    const dirs = this.collectWorkspaceDirectories()
    if (dirs.includes(resolved.relativePath)) {
      entry.isDirectory = true
      entry.mode = 0o755
      return entry
    }
    return null
  }

  exists(rawPath: string, currentCwd: string): boolean {
    return this.stat(rawPath, currentCwd) !== null
  }

  isDirectory(rawPath: string, currentCwd: string): boolean {
    const s = this.stat(rawPath, currentCwd)
    return s !== null && s.isDirectory
  }

  isFile(rawPath: string, currentCwd: string): boolean {
    const s = this.stat(rawPath, currentCwd)
    return s !== null && !s.isDirectory
  }

  isExecutable(rawPath: string, currentCwd: string): boolean {
    const s = this.stat(rawPath, currentCwd)
    return s !== null && !s.isDirectory && (s.mode & 0o111) !== 0
  }

  isWritable(rawPath: string, currentCwd: string): boolean {
    let resolved: ResolvedVirtualPath
    try {
      resolved = this.resolve(rawPath, currentCwd)
    } catch (_e) {
      return false
    }
    if (resolved.space !== 'workspace' && resolved.space !== 'tmp' && resolved.space !== 'output' &&
      !(resolved.space === 'dev' && resolved.relativePath === 'null')) {
      return false
    }
    const s = this.stat(rawPath, currentCwd)
    if (s === null) {
      return true
    }
    return (s.mode & 0o222) !== 0
  }

  listDirectory(rawPath: string, currentCwd: string): VirtualFileEntry[] {
    const resolved = this.resolve(rawPath, currentCwd)
    const entries: VirtualFileEntry[] = []

    const pushChild = (
      name: string,
      vPath: string,
      relPath: string,
      space: VirtualSpaceKind,
      isDir: boolean,
      size: number,
      mtime: number,
      note: string = ''
    ): void => {
      const item = new VirtualFileEntry()
      item.name = name
      item.virtualPath = vPath
      item.relativePath = relPath
      item.space = space
      item.isDirectory = isDir
      item.size = size
      item.modifiedAt = mtime
      item.mode = this.getMode(vPath, isDir, space)
      item.extraNote = note
      entries.push(item)
    }

    if (resolved.space === 'root') {
      const roots: string[] = ['attachments', 'bin', 'dev', 'etc', 'output', 'proc', 'system', 'tmp', 'usr', 'workspace']
      for (let i = 0; i < roots.length; i++) {
        const r = roots[i]
        pushChild(r, `/${r}`, '', r as VirtualSpaceKind, true, 0, bootTimestampMs)
      }
      return entries
    }

    if (resolved.space === 'system') {
      pushChild('fonts', VIRTUAL_NATIVE_SYSTEM_FONTS_DIR, 'system', 'fonts', true, 0, bootTimestampMs)
      return entries
    }

    if (resolved.space === 'usr') {
      if (resolved.relativePath === 'share') {
        pushChild('fonts', VIRTUAL_FONTS_ROOT, '', 'fonts', true, 0, bootTimestampMs)
        return entries
      }
      pushChild('bin', '/usr/bin', '', 'bin', true, 0, bootTimestampMs)
      pushChild('share', '/usr/share', 'share', 'usr', true, 0, bootTimestampMs)
      return entries
    }

    if (resolved.space === 'fonts') {
      const rel = resolved.relativePath
      if (rel === '') {
        pushChild('system', VIRTUAL_SYSTEM_FONTS_DIR, 'system', 'fonts', true, 0, bootTimestampMs)
        pushChild('xcube', VIRTUAL_XCUBE_FONTS_DIR, 'xcube', 'fonts', true, 0, bootTimestampMs)
        return entries
      }
      if (rel === 'system') {
        const isNativeAlias = resolved.virtualPath.startsWith('/system/')
        const dirPrefix = isNativeAlias ? VIRTUAL_NATIVE_SYSTEM_FONTS_DIR : VIRTUAL_SYSTEM_FONTS_DIR
        const sysFonts = getSystemFontRegistryService().listSystemFonts()
        const manifestBytes = encodeUtf8Bytes(getSystemFontRegistryService().buildManifestJson())
        pushChild('fonts.json', `${dirPrefix}/fonts.json`, 'system/fonts.json', 'fonts', false, manifestBytes.byteLength, bootTimestampMs)
        for (let i = 0; i < sysFonts.length; i++) {
          const f = sysFonts[i]
          pushChild(
            f.fileName,
            `${dirPrefix}/${f.fileName}`,
            `system/${f.fileName}`,
            'fonts',
            false,
            f.size,
            bootTimestampMs,
            `[${f.family}; ${f.subfamily}]`
          )
        }
        return entries
      }
      if (rel === 'xcube') {
        const xFonts = getSystemFontRegistryService().listXcubeFonts()
        for (let i = 0; i < xFonts.length; i++) {
          const f = xFonts[i]
          pushChild(
            f.fileName,
            `${VIRTUAL_XCUBE_FONTS_DIR}/${f.fileName}`,
            `xcube/${f.fileName}`,
            'fonts',
            false,
            f.size,
            bootTimestampMs,
            `[${f.family}; ${f.subfamily}]`
          )
        }
        return entries
      }
      return entries
    }

    if (resolved.space === 'bin') {
      for (let i = 0; i < SUPPORTED_VIRTUAL_BINARIES.length; i++) {
        const b = SUPPORTED_VIRTUAL_BINARIES[i]
        pushChild(b, `/bin/${b}`, b, 'bin', false, 0, bootTimestampMs)
      }
      return entries
    }

    if (resolved.space === 'dev') {
      const devs: string[] = ['null', 'random', 'stderr', 'stdin', 'stdout', 'urandom', 'zero']
      for (let i = 0; i < devs.length; i++) {
        const d = devs[i]
        pushChild(d, `/dev/${d}`, d, 'dev', false, 0, bootTimestampMs)
      }
      return entries
    }

    if (resolved.space === 'etc') {
      const names: string[] = ['group', 'hostname', 'hosts', 'issue', 'os-release', 'passwd', 'resolv.conf', 'shells']
      for (let i = 0; i < names.length; i++) {
        const n = names[i]
        const txt = this.getSyntheticFileText('etc', n) ?? ''
        pushChild(n, `/etc/${n}`, n, 'etc', false, encodeUtf8Bytes(txt).byteLength, bootTimestampMs)
      }
      return entries
    }

    if (resolved.space === 'proc') {
      if (resolved.relativePath === 'self') {
        const names: string[] = ['cwd', 'environ']
        for (let i = 0; i < names.length; i++) {
          const n = names[i]
          const txt = this.getSyntheticFileText('proc', `self/${n}`) ?? ''
          pushChild(n, `/proc/self/${n}`, `self/${n}`, 'proc', false, txt.length, bootTimestampMs)
        }
        return entries
      }
      pushChild('self', '/proc/self', 'self', 'proc', true, 0, bootTimestampMs)
      const names: string[] = ['cpuinfo', 'loadavg', 'meminfo', 'mounts', 'uptime', 'version']
      for (let i = 0; i < names.length; i++) {
        const n = names[i]
        const txt = this.getSyntheticFileText('proc', n) ?? ''
        pushChild(n, `/proc/${n}`, n, 'proc', false, txt.length, bootTimestampMs)
      }
      return entries
    }

    if (resolved.space === 'attachments') {
      const attList = listSessionVirtualAttachments(this.sessionId)
      for (let i = 0; i < attList.length; i++) {
        const a = attList[i]
        pushChild(
          a.virtualName,
          `${VIRTUAL_ATTACHMENTS_ROOT}/${a.virtualName}`,
          a.virtualName,
          'attachments',
          false,
          a.attachment.size,
          bootTimestampMs,
          `[id=${a.attachment.attachmentId}]`
        )
      }
      return entries
    }

    if (resolved.space === 'output') {
      const prefix = resolved.relativePath === '' ? '' : `${resolved.relativePath}/`
      const childDirs = new Set<string>()
      this.stagedOutputs.forEach((rec: InMemoryFileRecord, p: string) => {
        if (prefix === '' || p.startsWith(prefix)) {
          const rem = prefix === '' ? p : p.substring(prefix.length)
          const slash = rem.indexOf('/')
          if (slash >= 0) {
            childDirs.add(rem.substring(0, slash))
          } else if (rem !== '') {
            pushChild(rem, `${VIRTUAL_OUTPUT_ROOT}/${p}`, p, 'output', false, rec.bytes.byteLength, rec.modifiedAt)
          }
        }
      })
      const sortedDirs = Array.from(childDirs).sort()
      const dirEntries: VirtualFileEntry[] = []
      for (let i = 0; i < sortedDirs.length; i++) {
        const dName = sortedDirs[i]
        const rel = prefix === '' ? dName : `${prefix}${dName}`
        const item = new VirtualFileEntry()
        item.name = dName
        item.virtualPath = `${VIRTUAL_OUTPUT_ROOT}/${rel}`
        item.relativePath = rel
        item.space = 'output'
        item.isDirectory = true
        item.mode = 0o755
        dirEntries.push(item)
      }
      entries.sort((a: VirtualFileEntry, b: VirtualFileEntry): number => a.name.localeCompare(b.name))
      return dirEntries.concat(entries)
    }

    if (resolved.space === 'tmp') {
      const store = this.getTmpStore()
      const dirs = this.collectStoreDirs(store)
      const prefix = resolved.relativePath === '' ? '' : `${resolved.relativePath}/`
      for (let i = 0; i < dirs.length; i++) {
        const d = dirs[i]
        if (prefix === '' ? !d.includes('/') : (d.startsWith(prefix) && !d.substring(prefix.length).includes('/'))) {
          const name = prefix === '' ? d : d.substring(prefix.length)
          pushChild(name, `${VIRTUAL_TMP_ROOT}/${d}`, d, 'tmp', true, 0, bootTimestampMs)
        }
      }
      const filePaths = Array.from(store.files.keys()).sort()
      for (let i = 0; i < filePaths.length; i++) {
        const p = filePaths[i]
        if (prefix === '' ? !p.includes('/') : (p.startsWith(prefix) && !p.substring(prefix.length).includes('/'))) {
          const name = prefix === '' ? p : p.substring(prefix.length)
          const rec = store.files.get(p)!
          pushChild(name, `${VIRTUAL_TMP_ROOT}/${p}`, p, 'tmp', false, rec.bytes.byteLength, rec.modifiedAt)
        }
      }
      return entries
    }

    // space === 'workspace'
    const dirs = this.collectWorkspaceDirectories()
    const files = this.listWorkspaceFiles()
    const prefix = resolved.relativePath === '' ? '' : `${resolved.relativePath}/`
    for (let i = 0; i < dirs.length; i++) {
      const d = dirs[i]
      if (prefix === '' ? !d.includes('/') : (d.startsWith(prefix) && !d.substring(prefix.length).includes('/'))) {
        const name = prefix === '' ? d : d.substring(prefix.length)
        pushChild(name, `${VIRTUAL_WORKSPACE_ROOT}/${d}`, d, 'workspace', true, 0, bootTimestampMs)
      }
    }
    for (let i = 0; i < files.length; i++) {
      const f = files[i]
      if (prefix === '' ? !f.path.includes('/') :
        (f.path.startsWith(prefix) && !f.path.substring(prefix.length).includes('/'))) {
        const name = prefix === '' ? f.path : f.path.substring(prefix.length)
        pushChild(name, `${VIRTUAL_WORKSPACE_ROOT}/${f.path}`, f.path, 'workspace', false, f.size, f.modifiedAt)
      }
    }
    return entries
  }

  readAttachmentBytes(entry: VirtualAttachmentItem): Uint8Array {
    const att = entry.attachment
    if (att.filePath.trim() !== '') {
      const f = fileIo.openSync(att.filePath, fileIo.OpenMode.READ_ONLY)
      try {
        const stat = fileIo.statSync(f.fd)
        if (stat.size <= 0) {
          return new Uint8Array(0)
        }
        const buf = new ArrayBuffer(stat.size)
        const n = fileIo.readSync(f.fd, buf)
        return new Uint8Array(buf, 0, Math.max(0, n))
      } finally {
        fileIo.closeSync(f)
      }
    }
    if (att.base64Data.trim() !== '') {
      let cleanB64 = att.base64Data.trim()
      const commaIdx = cleanB64.indexOf(',')
      if (cleanB64.startsWith('data:') && commaIdx >= 0) {
        cleanB64 = cleanB64.substring(commaIdx + 1)
      }
      return new util.Base64Helper().decodeSync(cleanB64)
    }
    throw new Error(`附件 '${entry.virtualName}' 缺少可读文件数据`)
  }

  readBytes(rawPath: string, currentCwd: string, maxDeviceBytes: number = 4096): Uint8Array {
    const resolved = this.resolve(rawPath, currentCwd)
    if (resolved.space === 'dev') {
      if (resolved.relativePath === 'null') {
        return new Uint8Array(0)
      }
      if (resolved.relativePath === 'zero') {
        return new Uint8Array(Math.max(0, Math.min(maxDeviceBytes, 1024 * 1024)))
      }
      if (resolved.relativePath === 'urandom' || resolved.relativePath === 'random') {
        return nextPseudoRandomBytes(maxDeviceBytes)
      }
      throw new Error(`${rawPath}: 不可直接按文件读取该设备节点`)
    }

    if (resolved.space === 'etc' || resolved.space === 'proc') {
      const txt = this.getSyntheticFileText(resolved.space, resolved.relativePath)
      if (txt === null) {
        throw new Error(`${rawPath}: 没有那个文件或目录`)
      }
      return encodeUtf8Bytes(txt)
    }

    if (resolved.space === 'fonts') {
      const rel = resolved.relativePath
      if (rel === '' || rel === 'system' || rel === 'xcube') {
        throw new Error(`${rawPath}: 是一个目录`)
      }
      if (rel === 'system/fonts.json') {
        return encodeUtf8Bytes(getSystemFontRegistryService().buildManifestJson())
      }
      if (rel.startsWith('system/') && !rel.substring(7).includes('/')) {
        const f = getSystemFontRegistryService().getSystemFont(rel.substring(7))
        if (f !== null) {
          return getSystemFontRegistryService().readFontBytes(f)
        }
      }
      if (rel.startsWith('xcube/') && !rel.substring(6).includes('/')) {
        const f = getSystemFontRegistryService().getXcubeFont(rel.substring(6))
        if (f !== null) {
          return getSystemFontRegistryService().readFontBytes(f)
        }
      }
      throw new Error(`${rawPath}: 没有那个文件或目录`)
    }

    if (resolved.space === 'attachments') {
      if (resolved.relativePath === '') {
        throw new Error(`${rawPath}: 是一个目录`)
      }
      const att = resolveSessionVirtualAttachment(this.sessionId, resolved.relativePath)
      if (att === null) {
        throw new Error(`${rawPath}: 未找到输入附件`)
      }
      return this.readAttachmentBytes(att)
    }

    if (resolved.space === 'output') {
      if (resolved.relativePath === '') {
        throw new Error(`${rawPath}: 是一个目录`)
      }
      const rec = this.stagedOutputs.get(resolved.relativePath)
      if (rec === undefined) {
        throw new Error(`${rawPath}: 没有那个文件或目录`)
      }
      const copy = new Uint8Array(rec.bytes.byteLength)
      copy.set(rec.bytes)
      return copy
    }

    if (resolved.space === 'tmp') {
      if (resolved.relativePath === '') {
        throw new Error(`${rawPath}: 是一个目录`)
      }
      const store = this.getTmpStore()
      const rec = store.files.get(resolved.relativePath)
      if (rec === undefined) {
        if (this.collectStoreDirs(store).includes(resolved.relativePath)) {
          throw new Error(`${rawPath}: 是一个目录`)
        }
        throw new Error(`${rawPath}: 没有那个文件或目录`)
      }
      const copy = new Uint8Array(rec.bytes.byteLength)
      copy.set(rec.bytes)
      return copy
    }

    if (resolved.space === 'workspace') {
      if (resolved.relativePath === '') {
        throw new Error(`${rawPath}: 是一个目录`)
      }
      if (this.sessionId === '') {
        throw new Error('当前没有活动会话工作区')
      }
      if (this.useDiskWorkspace()) {
        return this.workspace.readBytes(this.sessionId, resolved.relativePath)
      }
      const store = this.getFallbackWorkspaceStore()
      const rec = store.files.get(resolved.relativePath)
      if (rec === undefined) {
        if (this.collectStoreDirs(store).includes(resolved.relativePath)) {
          throw new Error(`${rawPath}: 是一个目录`)
        }
        throw new Error(`${rawPath}: 没有那个文件或目录`)
      }
      const copy = new Uint8Array(rec.bytes.byteLength)
      copy.set(rec.bytes)
      return copy
    }

    throw new Error(`${rawPath}: 是一个目录或不可读取`)
  }

  tryReadText(rawPath: string, currentCwd: string): string | undefined {
    const bytes = this.readBytes(rawPath, currentCwd)
    return decodeWorkspaceText(bytes, rawPath)
  }

  readText(rawPath: string, currentCwd: string): string {
    const txt = this.tryReadText(rawPath, currentCwd)
    if (txt === undefined) {
      throw new Error(`${rawPath}: 二进制文件不可作为 UTF-8 文本读取`)
    }
    return txt
  }

  writeBytes(rawPath: string, currentCwd: string, bytes: Uint8Array): void {
    const resolved = this.resolve(rawPath, currentCwd)
    if (resolved.space === 'dev' && resolved.relativePath === 'null') {
      return
    }
    if (resolved.space === 'attachments') {
      throw new Error(`只读目录: ${VIRTUAL_ATTACHMENTS_ROOT} 为对话输入附件目录，请先复制到 /workspace 或 /tmp 后再修改`)
    }
    if (resolved.space !== 'workspace' && resolved.space !== 'tmp' && resolved.space !== 'output') {
      throw new Error(`只读文件系统: 无法写入 ${resolved.virtualPath}`)
    }
    if (resolved.relativePath === '') {
      throw new Error(`${rawPath}: 是一个目录`)
    }

    if (resolved.space === 'output') {
      this.stagedOutputs.set(resolved.relativePath, new InMemoryFileRecord(bytes, Date.now()))
      this.onStageOutput(resolved.relativePath, bytes)
      return
    }

    if (resolved.space === 'tmp') {
      const store = this.getTmpStore()
      if (this.collectStoreDirs(store).includes(resolved.relativePath)) {
        throw new Error(`${rawPath}: 是一个目录`)
      }
      this.ensureParentDirsInStore(store, resolved.relativePath)
      store.files.set(resolved.relativePath, new InMemoryFileRecord(bytes, Date.now()))
      return
    }

    if (this.sessionId === '') {
      throw new Error('当前没有活动会话工作区，无法写入文件')
    }
    if (this.useDiskWorkspace()) {
      this.workspace.writeBytes(this.sessionId, resolved.relativePath, bytes)
      return
    }
    const store = this.getFallbackWorkspaceStore()
    if (this.collectStoreDirs(store).includes(resolved.relativePath)) {
      throw new Error(`${rawPath}: 是一个目录`)
    }
    this.ensureParentDirsInStore(store, resolved.relativePath)
    store.files.set(resolved.relativePath, new InMemoryFileRecord(bytes, Date.now()))
  }

  writeText(rawPath: string, currentCwd: string, content: string, append: boolean = false): void {
    const resolved = this.resolve(rawPath, currentCwd)
    if (resolved.space === 'dev' && resolved.relativePath === 'null') {
      return
    }
    if (append && resolved.space === 'workspace' && this.useDiskWorkspace()) {
      if (resolved.relativePath === '') {
        throw new Error(`${rawPath}: 是一个目录`)
      }
      this.workspace.appendFile(this.sessionId, resolved.relativePath, content)
      return
    }
    if (append && this.isFile(rawPath, currentCwd)) {
      const prev = this.readBytes(rawPath, currentCwd)
      const next = encodeUtf8Bytes(content)
      const merged = new Uint8Array(prev.byteLength + next.byteLength)
      merged.set(prev, 0)
      merged.set(next, prev.byteLength)
      this.writeBytes(rawPath, currentCwd, merged)
      return
    }
    this.writeBytes(rawPath, currentCwd, encodeUtf8Bytes(content))
  }

  mkdir(rawPath: string, currentCwd: string, parents: boolean): void {
    const resolved = this.resolve(rawPath, currentCwd)
    if (resolved.space === 'attachments') {
      throw new Error(`只读目录: ${VIRTUAL_ATTACHMENTS_ROOT} 不允许创建目录`)
    }
    if (resolved.space !== 'workspace' && resolved.space !== 'tmp') {
      if (parents && (resolved.space === 'output' || resolved.space === 'root')) {
        return
      }
      throw new Error(`只读文件系统: 无法在 ${resolved.virtualPath} 创建目录`)
    }
    if (resolved.relativePath === '') {
      if (parents) return
      throw new Error(`文件已存在: ${rawPath}`)
    }

    if (resolved.space === 'tmp') {
      const store = this.getTmpStore()
      if (store.files.has(resolved.relativePath)) {
        throw new Error(`文件已存在且不是目录: ${rawPath}`)
      }
      const dirs = this.collectStoreDirs(store)
      if (dirs.includes(resolved.relativePath)) {
        if (parents) return
        throw new Error(`目录已存在: ${rawPath}`)
      }
      const slash = resolved.relativePath.lastIndexOf('/')
      if (slash > 0 && !parents) {
        const parent = resolved.relativePath.substring(0, slash)
        if (!dirs.includes(parent)) {
          throw new Error(`父目录不存在: ${rawPath}`)
        }
      }
      this.ensureParentDirsInStore(store, `${resolved.relativePath}/__leaf__`)
      return
    }

    if (this.sessionId === '') {
      throw new Error('当前没有活动会话工作区')
    }
    const existingDirs = this.collectWorkspaceDirectories()
    if (existingDirs.includes(resolved.relativePath)) {
      if (parents) return
      throw new Error(`目录已存在: ${rawPath}`)
    }
    const slash = resolved.relativePath.lastIndexOf('/')
    if (slash > 0 && !parents) {
      const parent = resolved.relativePath.substring(0, slash)
      if (!existingDirs.includes(parent)) {
        throw new Error(`父目录不存在: ${rawPath}`)
      }
    }
    if (this.useDiskWorkspace()) {
      this.workspace.createDirectory(this.sessionId, resolved.relativePath)
    } else {
      const store = this.getFallbackWorkspaceStore()
      if (store.files.has(resolved.relativePath)) {
        throw new Error(`路径已被文件占用: ${rawPath}`)
      }
      this.ensureParentDirsInStore(store, `${resolved.relativePath}/__leaf__`)
    }
  }

  remove(rawPath: string, currentCwd: string, recursive: boolean, force: boolean): void {
    const resolved = this.resolve(rawPath, currentCwd)
    if (resolved.space === 'attachments') {
      throw new Error(`只读目录: ${VIRTUAL_ATTACHMENTS_ROOT} 为对话输入附件目录，不允许删除或修改原始附件`)
    }
    if (resolved.space !== 'workspace' && resolved.space !== 'tmp' && resolved.space !== 'output') {
      throw new Error(`只读文件系统: 不允许删除 ${resolved.virtualPath}`)
    }
    if (resolved.relativePath === '') {
      throw new Error(`拒绝直接删除挂载根目录 ${resolved.virtualPath}`)
    }

    if (resolved.space === 'output') {
      if (this.stagedOutputs.has(resolved.relativePath)) {
        this.stagedOutputs.delete(resolved.relativePath)
        return
      }
      if (!force) {
        throw new Error(`${rawPath}: 没有那个文件或目录`)
      }
      return
    }

    if (resolved.space === 'tmp') {
      const store = this.getTmpStore()
      if (store.files.has(resolved.relativePath)) {
        store.files.delete(resolved.relativePath)
        this.fileModes.delete(resolved.virtualPath)
        return
      }
      const dirs = this.collectStoreDirs(store)
      if (dirs.includes(resolved.relativePath)) {
        if (!recursive) {
          throw new Error(`无法删除 '${rawPath}': 是一个目录（请加 -r）`)
        }
        const prefix = `${resolved.relativePath}/`
        Array.from(store.files.keys()).forEach((k: string) => {
          if (k.startsWith(prefix)) {
            store.files.delete(k)
            this.fileModes.delete(`${VIRTUAL_TMP_ROOT}/${k}`)
          }
        })
        Array.from(store.directories).forEach((d: string) => {
          if (d === resolved.relativePath || d.startsWith(prefix)) {
            store.directories.delete(d)
          }
        })
        return
      }
      if (!force) {
        throw new Error(`无法删除 '${rawPath}': 没有那个文件或目录`)
      }
      return
    }

    // workspace
    const files = this.listWorkspaceFiles()
    let isFile = false
    for (let i = 0; i < files.length; i++) {
      if (files[i].path === resolved.relativePath) {
        isFile = true
        break
      }
    }
    if (isFile) {
      if (this.useDiskWorkspace()) {
        this.workspace.deleteFile(this.sessionId, resolved.relativePath)
      } else {
        this.getFallbackWorkspaceStore().files.delete(resolved.relativePath)
      }
      this.fileModes.delete(resolved.virtualPath)
      return
    }
    const dirs = this.collectWorkspaceDirectories()
    if (dirs.includes(resolved.relativePath)) {
      if (!recursive) {
        throw new Error(`无法删除 '${rawPath}': 是一个目录（请加 -r）`)
      }
      const prefix = `${resolved.relativePath}/`
      if (this.useDiskWorkspace()) {
        const deletedDir = this.workspace.deleteDirectory(this.sessionId, resolved.relativePath)
        if (!deletedDir) {
          for (let i = 0; i < files.length; i++) {
            if (files[i].path.startsWith(prefix)) {
              this.workspace.deleteFile(this.sessionId, files[i].path)
            }
          }
        }
      } else {
        const store = this.getFallbackWorkspaceStore()
        Array.from(store.files.keys()).forEach((k: string) => {
          if (k.startsWith(prefix)) store.files.delete(k)
        })
        Array.from(store.directories).forEach((d: string) => {
          if (d === resolved.relativePath || d.startsWith(prefix)) store.directories.delete(d)
        })
      }
      Array.from(this.fileModes.keys()).forEach((vp: string) => {
        if (vp === resolved.virtualPath || vp.startsWith(`${resolved.virtualPath}/`)) {
          this.fileModes.delete(vp)
        }
      })
      return
    }
    if (!force) {
      throw new Error(`无法删除 '${rawPath}': 没有那个文件或目录`)
    }
  }

  chmod(rawPath: string, currentCwd: string, modeSpec: string, recursive: boolean): void {
    const resolved = this.resolve(rawPath, currentCwd)
    if (resolved.space !== 'workspace' && resolved.space !== 'tmp') {
      throw new Error(`只读文件系统: 无法修改 ${resolved.virtualPath} 的权限`)
    }
    const st = this.stat(rawPath, currentCwd)
    if (st === null) {
      throw new Error(`${rawPath}: 没有那个文件或目录`)
    }
    if (!st.isDirectory) {
      const next = applyChmodSpec(st.mode, modeSpec)
      this.fileModes.set(st.virtualPath, next)
      return
    }
    if (!recursive) {
      return
    }
    const walk = (dirVPath: string): void => {
      const children = this.listDirectory(dirVPath, currentCwd)
      for (let i = 0; i < children.length; i++) {
        const child = children[i]
        if (child.isDirectory) {
          walk(child.virtualPath)
        } else {
          this.fileModes.set(child.virtualPath, applyChmodSpec(child.mode, modeSpec))
        }
      }
    }
    walk(st.virtualPath)
  }

  listAllRelativeEntriesInSpace(space: VirtualSpaceKind): string[] {
    const out: string[] = []
    if (space === 'workspace') {
      const dirs = this.collectWorkspaceDirectories()
      const files = this.listWorkspaceFiles()
      for (let i = 0; i < dirs.length; i++) out.push(dirs[i])
      for (let i = 0; i < files.length; i++) out.push(files[i].path)
    } else if (space === 'tmp') {
      const store = this.getTmpStore()
      const dirs = this.collectStoreDirs(store)
      for (let i = 0; i < dirs.length; i++) out.push(dirs[i])
      store.files.forEach((_r: InMemoryFileRecord, p: string) => out.push(p))
    } else if (space === 'attachments') {
      const att = listSessionVirtualAttachments(this.sessionId)
      for (let i = 0; i < att.length; i++) out.push(att[i].virtualName)
    } else if (space === 'etc' || space === 'proc' || space === 'bin' || space === 'dev') {
      const items = this.listDirectory(`/${space}`, '/')
      for (let i = 0; i < items.length; i++) out.push(items[i].name)
    }
    out.sort((a: string, b: string): number => a.localeCompare(b))
    return out
  }

  expandGlob(rawPattern: string, currentCwd: string): string[] {
    let pat = rawPattern.replace(/\\/g, '/')
    const hasLeadingDotSlash = pat.startsWith('./')
    while (pat.startsWith('./')) {
      pat = pat.substring(2)
    }
    let space: VirtualSpaceKind = 'workspace'
    let rootPrefix = ''
    let relPattern = pat
    let cwdRelInSpace = ''

    if (pat.startsWith('~/')) {
      space = 'workspace'
      rootPrefix = `${VIRTUAL_WORKSPACE_ROOT}/`
      relPattern = pat.substring(2)
    } else if (pat.startsWith('/')) {
      const firstSlash = pat.indexOf('/', 1)
      if (firstSlash < 0) {
        // top-level e.g. /*
        const regex = globPatternToRegExp(pat.substring(1))
        const topChildren = this.listDirectory('/', '/')
        const topMatches: string[] = []
        for (let i = 0; i < topChildren.length; i++) {
          if (regex.test(topChildren[i].name)) {
            topMatches.push(`/${topChildren[i].name}`)
          }
        }
        return topMatches
      }
      const top = pat.substring(1, firstSlash)
      const subPat = pat.substring(firstSlash + 1)
      if (top === 'workspace' || top === 'tmp' || top === 'attachments' || top === 'etc' ||
        top === 'proc' || top === 'bin' || top === 'dev') {
        space = top as VirtualSpaceKind
        rootPrefix = `/${top}/`
        relPattern = subPat
      } else if (top === 'usr' && subPat.startsWith('bin/')) {
        space = 'bin'
        rootPrefix = '/usr/bin/'
        relPattern = subPat.substring(4)
      } else {
        return []
      }
    } else {
      const cwdResolved = this.resolve('.', currentCwd)
      space = cwdResolved.space
      cwdRelInSpace = cwdResolved.relativePath
      if (cwdRelInSpace !== '') {
        relPattern = `${cwdRelInSpace}/${pat}`
      }
    }

    const regex = globPatternToRegExp(relPattern)
    const allEntries = this.listAllRelativeEntriesInSpace(space)
    const matches: string[] = []
    for (let i = 0; i < allEntries.length; i++) {
      const candidate = allEntries[i]
      if (regex.test(candidate)) {
        if (rootPrefix !== '') {
          matches.push(`${rootPrefix}${candidate}`)
        } else if (cwdRelInSpace !== '' && candidate.startsWith(`${cwdRelInSpace}/`)) {
          const stripped = candidate.substring(cwdRelInSpace.length + 1)
          matches.push(hasLeadingDotSlash ? `./${stripped}` : stripped)
        } else {
          matches.push(hasLeadingDotSlash ? `./${candidate}` : candidate)
        }
      }
    }
    return matches
  }
}
