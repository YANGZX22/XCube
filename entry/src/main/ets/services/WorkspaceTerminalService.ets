import { util } from '@kit.ArkTS'
import { AttachmentType, MessageAttachment } from '../models/ChatModels'
import {
  RegisteredDocumentAttachment
} from './DocumentAttachmentRegistryService'
import { getImageTextRecognitionService } from './ImageTextRecognitionService'
import { getModLensVisionService } from './ModLensVisionService'
import {
  canOfferNativeFileInput,
  pushNativeFileInput
} from './NativeFileInputService'
import { getOfficeDocumentTextExtractionService } from './OfficeDocumentTextExtractionService'
import { getPdfTextExtractionService } from './PdfTextExtractionService'
import {
  getPyodideRuntimeService,
  NodeSandboxRequestPayload,
  PyodideOutputArtifact,
  PyodideRunResult,
  PyodideWorkspaceRequest
} from './PyodideRuntimeService'
import {
  getPythonSandboxArtifactService,
  PythonSandboxFileReference,
  PythonSandboxImageReference
} from './PythonSandboxArtifactService'
import {
  normalizePythonPackageSpecs,
  PYTHON_MAX_OUTPUT_FILE_BYTES,
  PYTHON_MAX_OUTPUT_FILES,
  PYTHON_MAX_OUTPUT_IMAGE_BYTES,
  PYTHON_MAX_OUTPUT_IMAGES
} from './PythonSandboxRuntimePolicy'
import {
  getPythonWorkspaceService,
  normalizePythonWorkspacePath,
  PythonWorkspaceFileInfo,
  PythonWorkspaceService,
  WorkspaceHttpRequestOptions
} from './PythonWorkspaceService'
import { getSystemFontRegistryService, SandboxFontEntry } from './SystemFontRegistryService'
import { ToolExecutionContext } from './ToolRegistry'
import {
  computeUnifiedTextDiff,
  computeWorkspaceDiff,
  WorkspaceDiffSummary,
  WorkspaceFileChange
} from '../utils/WorkspaceDiffUtils'
import {
  decodeWorkspaceText,
  encodeWorkspaceBytes,
  getWorkspaceMimeType
} from '../utils/WorkspaceFileCodec'
import {
  clearVirtualSessionMemory,
  formatPosixMode,
  globPatternToRegExp,
  listSessionVirtualAttachments,
  ResolvedVirtualPath,
  resolveSessionVirtualAttachment,
  sanitizeVirtualAttachmentFileName,
  SUPPORTED_VIRTUAL_BINARIES,
  TerminalVirtualFs,
  VIRTUAL_ATTACHMENTS_ROOT,
  VIRTUAL_OUTPUT_ROOT,
  VIRTUAL_TMP_ROOT,
  VIRTUAL_WORKSPACE_ROOT,
  VirtualAttachmentItem,
  VirtualFileEntry
} from './terminal/TerminalVirtualFs'
import {
  decodeShellAnsiC,
  ExternalCommandDispatcher,
  PosixShellEngine,
  PosixShellState,
  ShellCommandOutput
} from './terminal/PosixShellEngine'
import { executeAwkCommand } from './terminal/TerminalAwkEngine'
import { executeJqCommand, executeYqCommand } from './terminal/TerminalJqYamlEngine'
import {
  executeGzipCommand,
  executeTarCommand,
  executeUnzipCommand,
  executeZipCommand
} from './terminal/TerminalArchiveEngine'
import {
  executeBaseEncodingCommand,
  executeBcCommand,
  executeColumnCommand,
  executeCommCommand,
  executeDdCommand,
  executeExprCommand,
  executeHashCommand,
  executeHexdumpCommand,
  executeJoinCommand,
  executePasteCommand,
  executePatchCommand,
  executePathUtilityCommand,
  executeSeqCommand,
  executeShufCommand,
  executeSimpleLineFilterCommand,
  executeSplitCommand,
  executeStringsCommand,
  executeSystemInspectionCommand,
  executeTrCommand,
  executeXargsCommand,
  executeXxdCommand,
  executeYesCommand,
  generateUuidV4,
  SubcommandInvoker
} from './terminal/TerminalDevToolsEngine'
import { executeGitCommand } from './terminal/TerminalGitEngine'

export {
  VIRTUAL_WORKSPACE_ROOT,
  VIRTUAL_TMP_ROOT,
  VIRTUAL_OUTPUT_ROOT,
  VIRTUAL_ATTACHMENTS_ROOT
}

const MAX_STDOUT_CHARACTERS: number = 48000
const MAX_PERSISTED_TERMINAL_RECORDS: number = 50
const MAX_PERSISTED_RECORD_OUTPUT_CHARS: number = 6000
const MAX_PERSISTED_DIFF_CHARS: number = 2400
const MAX_PERSISTED_HISTORY_ITEMS: number = 120

const UNSUPPORTED_HOST_DAEMONS: string[] = [
  'sudo', 'su', 'apt', 'apt-get', 'yum', 'dnf', 'apk', 'pacman', 'brew',
  'systemctl', 'service', 'journalctl', 'mount', 'umount', 'chroot',
  'docker', 'podman', 'kubectl',
  'ssh', 'scp', 'sftp', 'rsync', 'ping', 'nc', 'netcat', 'nmap', 'tcpdump', 'ifconfig', 'ip',
  'gcc', 'g++', 'clang', 'clang++', 'make', 'cmake', 'cargo', 'rustc', 'go', 'java', 'javac', 'mvn', 'gradle',
  'npm', 'npx', 'pnpm', 'yarn', 'bun', 'deno', 'conda', 'poetry', 'uv',
  'vim', 'vi', 'nvim', 'nano', 'emacs', 'less', 'more', 'man', 'tmux', 'screen'
]

const PROTECTED_ENV_KEYS: string[] = [
  'HOME', 'PYTHON_WORKSPACE_DIR', 'PYTHON_OUTPUT_DIR', 'XCUBE_PYTHON_OUTPUT_DIR',
  'ATTACHMENTS_DIR', 'XCUBE_ATTACHMENTS_DIR', 'TMPDIR'
]

export class WorkspaceTerminalRecord {
  id: string = ''
  actor: string = 'assistant'
  command: string = ''
  cwd: string = VIRTUAL_WORKSPACE_ROOT
  exitCode: number = 0
  stdout: string = ''
  stderr: string = ''
  warnings: string[] = []
  fileChanges: WorkspaceFileChange[] = []
  images: PythonSandboxImageReference[] = []
  files: PythonSandboxFileReference[] = []
  startedAt: number = 0
  durationMs: number = 0
}

class PersistedTerminalState {
  installedPackages: string[] = []
  records: WorkspaceTerminalRecord[] = []
  cwd: string = VIRTUAL_WORKSPACE_ROOT
  oldPwd: string = VIRTUAL_WORKSPACE_ROOT
  exportedEnv: Record<string, string> = {}
  aliases: Record<string, string> = {}
  fileModes: Record<string, number> = {}
  commandHistory: string[] = []
}

export class WorkspaceTerminalExecutionOptions {
  sessionId: string = ''
  command: string = ''
  cwd: string = ''
  packages: string[] = []
  actor: string = 'assistant'
  context?: ToolExecutionContext
}

export class WorkspaceTerminalExecutionResult {
  ok: boolean = true
  action: string = 'terminal'
  command: string = ''
  cwd: string = VIRTUAL_WORKSPACE_ROOT
  exitCode: number = 0
  stdout: string = ''
  stderr: string = ''
  warnings: string[] = []
  error: string = ''
  installedPackages: string[] = []
  fileChanges: WorkspaceFileChange[] = []
  changeSummary: WorkspaceDiffSummary = new WorkspaceDiffSummary()
  workspaceFiles: PythonWorkspaceFileInfo[] = []
  images: PythonSandboxImageReference[] = []
  imageAccess: string = ''
  files: PythonSandboxFileReference[] = []
  fileAccess: string = ''
  nativeInputAttached: boolean = false
  durationMs: number = 0
}

class ShellExecutionContext {
  sessionId: string = ''
  extraPackages: string[] = []
  stagedArtifacts: PyodideOutputArtifact[] = []
  warnings: string[] = []
  nativeInputAttached: boolean = false
  toolContext?: ToolExecutionContext
}

class WorkspaceRichViewOptions {
  forceText: boolean = false
  forceOcr: boolean = false
  asImages: boolean = false
  pageSpec: string = ''
  maxPages: number = 4
  maxChars: number = 12000
  prompt: string = ''
}

// ---- Compatibility Lightweight Chain Parser (Preserved for Existing Unit Tests) ----

class HeredocSpec {
  id: string = ''
  delimiter: string = ''
  quoted: boolean = false
  stripTabs: boolean = false
  body: string = ''
}

class WordPiece {
  text: string = ''
  quoteMode: 'none' | 'single' | 'double' = 'none'

  constructor(text: string, quoteMode: 'none' | 'single' | 'double') {
    this.text = text
    this.quoteMode = quoteMode
  }
}

class ShellWord {
  pieces: WordPiece[] = []
}

class ShellRedirection {
  kind: 'write' | 'append' | 'read' | 'err_write' | 'err_append' | 'err_to_out' | 'all_write' | 'heredoc' = 'write'
  target: ShellWord = new ShellWord()
  heredocBody: string = ''
  heredocQuoted: boolean = false
}

class ShellAssignment {
  name: string = ''
  value: ShellWord = new ShellWord()

  constructor(name: string, value: ShellWord) {
    this.name = name
    this.value = value
  }
}

export class VirtualShellStage {
  assignments: ShellAssignment[] = []
  words: ShellWord[] = []
  redirections: ShellRedirection[] = []
}

export class VirtualShellChainNode {
  condition: '' | ';' | '&&' | '||' = ''
  pipeline: VirtualShellStage[] = []
}

class LogicalLineItem {
  line: string = ''
  heredocs: Map<string, HeredocSpec> = new Map()
}

class RawToken {
  isOp: boolean = false
  op: string = ''
  word: ShellWord = new ShellWord()
  heredoc?: HeredocSpec
}

class HeredocHeaderMatch {
  nextIndex: number = 0
  spec: HeredocSpec = new HeredocSpec()

  constructor(nextIndex: number, spec: HeredocSpec) {
    this.nextIndex = nextIndex
    this.spec = spec
  }
}

function matchHeredocHeader(line: string, index: number): HeredocHeaderMatch | null {
  if (line.substring(index, index + 2) !== '<<' || line.charAt(index + 2) === '<') {
    return null
  }
  let cursor = index + 2
  let stripTabs = false
  if (line.charAt(cursor) === '-') {
    stripTabs = true
    cursor++
  }
  while (cursor < line.length && (line.charAt(cursor) === ' ' || line.charAt(cursor) === '\t')) {
    cursor++
  }
  if (cursor >= line.length) {
    return null
  }
  let quoted = false
  let delimiter = ''
  const first = line.charAt(cursor)
  if (first === '\'' || first === '"') {
    quoted = true
    cursor++
    while (cursor < line.length && line.charAt(cursor) !== first) {
      delimiter += line.charAt(cursor)
      cursor++
    }
    if (cursor < line.length && line.charAt(cursor) === first) {
      cursor++
    }
  } else {
    if (first === '\\') {
      quoted = true
      cursor++
    }
    while (cursor < line.length) {
      const ch = line.charAt(cursor)
      if (ch === ' ' || ch === '\t' || ch === ';' || ch === '&' || ch === '|' || ch === '<' || ch === '>') {
        break
      }
      delimiter += ch
      cursor++
    }
  }
  if (delimiter === '') {
    return null
  }
  const spec = new HeredocSpec()
  spec.delimiter = delimiter
  spec.quoted = quoted
  spec.stripTabs = stripTabs
  return new HeredocHeaderMatch(cursor, spec)
}

function splitLogicalLinesWithHeredocs(script: string): LogicalLineItem[] {
  const normalized = script.replace(/\r\n/g, '\n').replace(/\r/g, '\n')
  const rawLines = normalized.split('\n')
  const items: LogicalLineItem[] = []
  let idx = 0
  let heredocCounter = 0

  while (idx < rawLines.length) {
    let commandLine = rawLines[idx]
    idx++
    while (commandLine.endsWith('\\') && !commandLine.endsWith('\\\\') && idx < rawLines.length) {
      commandLine = commandLine.substring(0, commandLine.length - 1) + rawLines[idx]
      idx++
    }

    const item = new LogicalLineItem()
    const pending: HeredocSpec[] = []
    let rewritten = ''
    let c = 0
    let quote: '' | '\'' | '"' = ''

    while (c < commandLine.length) {
      const ch = commandLine.charAt(c)
      if (quote === '\'') {
        if (ch === '\'') quote = ''
        rewritten += ch
        c++
        continue
      }
      if (quote === '"') {
        if (ch === '\\' && c + 1 < commandLine.length) {
          rewritten += commandLine.substring(c, c + 2)
          c += 2
          continue
        }
        if (ch === '"') quote = ''
        rewritten += ch
        c++
        continue
      }
      if (ch === '#' && (c === 0 || commandLine.charAt(c - 1) === ' ' || commandLine.charAt(c - 1) === '\t')) {
        break
      }
      if (ch === '\'' || ch === '"') {
        quote = ch
        rewritten += ch
        c++
        continue
      }
      if (ch === '\\' && c + 1 < commandLine.length) {
        rewritten += commandLine.substring(c, c + 2)
        c += 2
        continue
      }
      if (ch === '<' && commandLine.charAt(c + 1) === '<') {
        const match = matchHeredocHeader(commandLine, c)
        if (match !== null) {
          heredocCounter++
          const id = `__XCUBE_HD_${heredocCounter}__`
          match.spec.id = id
          pending.push(match.spec)
          item.heredocs.set(id, match.spec)
          rewritten += ` ${id} `
          c = match.nextIndex
          continue
        }
      }
      rewritten += ch
      c++
    }

    for (let h = 0; h < pending.length; h++) {
      const spec = pending[h]
      const bodyLines: string[] = []
      while (idx < rawLines.length) {
        let bodyLine = rawLines[idx]
        idx++
        const checkLine = spec.stripTabs ? bodyLine.replace(/^\t+/, '') : bodyLine
        if (checkLine === spec.delimiter) {
          break
        }
        if (spec.stripTabs) {
          bodyLine = bodyLine.replace(/^\t+/, '')
        }
        bodyLines.push(bodyLine)
      }
      spec.body = bodyLines.length > 0 ? `${bodyLines.join('\n')}\n` : ''
    }

    if (rewritten.trim() !== '') {
      item.line = rewritten
      items.push(item)
    }
  }
  return items
}

function tokenizeLogicalLine(line: string, heredocs: Map<string, HeredocSpec>): RawToken[] {
  const tokens: RawToken[] = []
  let i = 0
  const n = line.length

  while (i < n) {
    while (i < n && (line.charAt(i) === ' ' || line.charAt(i) === '\t')) {
      i++
    }
    if (i >= n) break

    const rem = line.substring(i)
    if (rem.startsWith('2>&1')) {
      const t = new RawToken()
      t.isOp = true
      t.op = '2>&1'
      tokens.push(t)
      i += 4
      continue
    }
    if (rem.startsWith('2>>')) {
      const t = new RawToken()
      t.isOp = true
      t.op = '2>>'
      tokens.push(t)
      i += 3
      continue
    }
    const two = line.substring(i, i + 2)
    if (two === '&&' || two === '||' || two === '>>' || two === '2>' || two === '&>') {
      const t = new RawToken()
      t.isOp = true
      t.op = two
      tokens.push(t)
      i += 2
      continue
    }
    const one = line.charAt(i)
    if (one === '|' || one === ';' || one === '>' || one === '<') {
      const t = new RawToken()
      t.isOp = true
      t.op = one
      tokens.push(t)
      i++
      continue
    }
    if (one === '1' && line.charAt(i + 1) === '>') {
      const t = new RawToken()
      t.isOp = true
      if (line.charAt(i + 2) === '>') {
        t.op = '>>'
        i += 3
      } else {
        t.op = '>'
        i += 2
      }
      tokens.push(t)
      continue
    }

    const word = new ShellWord()
    let buf = ''
    let plainText = ''
    while (i < n) {
      const ch = line.charAt(i)
      if (ch === ' ' || ch === '\t' || ch === '|' || ch === ';' || ch === '>' || ch === '<') break
      if (ch === '&' && (line.charAt(i + 1) === '&' || line.charAt(i + 1) === '>')) break
      if ((ch === '1' || ch === '2') && buf === '' && word.pieces.length === 0 && line.charAt(i + 1) === '>') break
      if (ch === '$' && line.charAt(i + 1) === '\'') {
        if (buf !== '') {
          word.pieces.push(new WordPiece(buf, 'none'))
          plainText += buf
          buf = ''
        }
        i += 2
        let ansi = ''
        while (i < n && line.charAt(i) !== '\'') {
          if (line.charAt(i) === '\\' && i + 1 < n) {
            ansi += line.substring(i, i + 2)
            i += 2
            continue
          }
          ansi += line.charAt(i)
          i++
        }
        if (i < n && line.charAt(i) === '\'') i++
        const decoded = decodeShellAnsiC(ansi)
        word.pieces.push(new WordPiece(decoded, 'single'))
        plainText += decoded
        continue
      }
      if (ch === '\'') {
        if (buf !== '') {
          word.pieces.push(new WordPiece(buf, 'none'))
          plainText += buf
          buf = ''
        }
        i++
        let sq = ''
        while (i < n && line.charAt(i) !== '\'') {
          sq += line.charAt(i)
          i++
        }
        if (i < n && line.charAt(i) === '\'') i++
        word.pieces.push(new WordPiece(sq, 'single'))
        plainText += sq
        continue
      }
      if (ch === '"') {
        if (buf !== '') {
          word.pieces.push(new WordPiece(buf, 'none'))
          plainText += buf
          buf = ''
        }
        i++
        let dq = ''
        while (i < n && line.charAt(i) !== '"') {
          if (line.charAt(i) === '\\' && i + 1 < n) {
            const nxt = line.charAt(i + 1)
            if (nxt === '"' || nxt === '\\' || nxt === '$' || nxt === '`') {
              dq += nxt
              i += 2
              continue
            }
          }
          dq += line.charAt(i)
          i++
        }
        if (i < n && line.charAt(i) === '"') i++
        word.pieces.push(new WordPiece(dq, 'double'))
        plainText += dq
        continue
      }
      if (ch === '\\' && i + 1 < n) {
        buf += line.charAt(i + 1)
        i += 2
        continue
      }
      buf += ch
      i++
    }
    if (buf !== '') {
      word.pieces.push(new WordPiece(buf, 'none'))
      plainText += buf
    }
    if (word.pieces.length === 1 && word.pieces[0].quoteMode === 'none' && heredocs.has(plainText)) {
      const hdToken = new RawToken()
      hdToken.isOp = true
      hdToken.op = '<<'
      hdToken.heredoc = heredocs.get(plainText)
      tokens.push(hdToken)
    } else if (word.pieces.length > 0) {
      const wToken = new RawToken()
      wToken.isOp = false
      wToken.word = word
      tokens.push(wToken)
    }
  }
  return tokens
}

function trySplitAssignmentWord(word: ShellWord): ShellAssignment | null {
  if (word.pieces.length === 0 || word.pieces[0].quoteMode !== 'none') return null
  const firstText = word.pieces[0].text
  const eqIndex = firstText.indexOf('=')
  if (eqIndex <= 0) return null
  const varName = firstText.substring(0, eqIndex)
  if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(varName)) return null
  const valWord = new ShellWord()
  const restFirst = firstText.substring(eqIndex + 1)
  if (restFirst !== '' || word.pieces.length === 1) {
    valWord.pieces.push(new WordPiece(restFirst, 'none'))
  }
  for (let i = 1; i < word.pieces.length; i++) {
    valWord.pieces.push(word.pieces[i])
  }
  return new ShellAssignment(varName, valWord)
}

export function parseVirtualShellScript(script: string): VirtualShellChainNode[] {
  const items = splitLogicalLinesWithHeredocs(script)
  const nodes: VirtualShellChainNode[] = []

  for (let li = 0; li < items.length; li++) {
    const item = items[li]
    const tokens = tokenizeLogicalLine(item.line, item.heredocs)
    if (tokens.length === 0) continue

    let pendingCond: '' | ';' | '&&' | '||' = nodes.length === 0 ? '' : ';'
    let currentPipeline: VirtualShellStage[] = []
    let currentStage = new VirtualShellStage()

    const flushStage = (): void => {
      if (currentStage.words.length > 0 ||
        currentStage.assignments.length > 0 ||
        currentStage.redirections.length > 0) {
        currentPipeline.push(currentStage)
        currentStage = new VirtualShellStage()
      }
    }

    const flushPipeline = (): void => {
      flushStage()
      if (currentPipeline.length > 0) {
        const node = new VirtualShellChainNode()
        node.condition = pendingCond
        node.pipeline = currentPipeline
        nodes.push(node)
        currentPipeline = []
        pendingCond = ';'
      }
    }

    let t = 0
    while (t < tokens.length) {
      const tok = tokens[t]
      if (!tok.isOp) {
        if (currentStage.words.length === 0) {
          const assign = trySplitAssignmentWord(tok.word)
          if (assign !== null) {
            currentStage.assignments.push(assign)
            t++
            continue
          }
        }
        currentStage.words.push(tok.word)
        t++
        continue
      }

      const op = tok.op
      if (op === ';') {
        flushPipeline()
        pendingCond = ';'
        t++
        continue
      }
      if (op === '&&' || op === '||') {
        flushPipeline()
        pendingCond = op
        t++
        continue
      }
      if (op === '|') {
        flushStage()
        t++
        continue
      }
      if (op === '2>&1') {
        const redir = new ShellRedirection()
        redir.kind = 'err_to_out'
        currentStage.redirections.push(redir)
        t++
        continue
      }
      if (op === '<<') {
        const redir = new ShellRedirection()
        redir.kind = 'heredoc'
        redir.heredocBody = tok.heredoc !== undefined ? tok.heredoc.body : ''
        redir.heredocQuoted = tok.heredoc !== undefined ? tok.heredoc.quoted : true
        currentStage.redirections.push(redir)
        t++
        continue
      }
      if (op === '>' || op === '>>' || op === '<' || op === '2>' || op === '2>>' || op === '&>') {
        const redir = new ShellRedirection()
        redir.kind = op === '>' ? 'write' :
          op === '>>' ? 'append' :
            op === '<' ? 'read' :
              op === '2>' ? 'err_write' :
                op === '2>>' ? 'err_append' : 'all_write'
        if (t + 1 < tokens.length && !tokens[t + 1].isOp) {
          redir.target = tokens[t + 1].word
          t += 2
        } else {
          t++
        }
        currentStage.redirections.push(redir)
        continue
      }
      t++
    }
    flushPipeline()
  }
  return nodes
}

export function looksLikeRawPythonScript(command: string): boolean {
  const lines = command.replace(/\r\n/g, '\n').split('\n')
  for (let i = 0; i < lines.length; i++) {
    const trimmed = lines[i].trim()
    if (trimmed === '') {
      continue
    }
    if (trimmed.startsWith('#!')) {
      return trimmed.includes('python')
    }
    if (trimmed.startsWith('#')) {
      continue
    }
    if (/^(import\s+[A-Za-z0-9_.,\s]+|from\s+[A-Za-z0-9_.]+\s+import\s+.+|def\s+[A-Za-z_][A-Za-z0-9_]*\s*\(|class\s+[A-Za-z_][A-Za-z0-9_]*[\s(:]|print\s*\(|async\s+def\s+)/.test(trimmed)) {
      return true
    }
    if (/^[A-Za-z_][A-Za-z0-9_]*\s*=\s*(?:open|pd\.|np\.|plt\.|FPDF|Image\.|\[|\{|f?["']|[0-9])/.test(trimmed) &&
      lines.length > 1) {
      // Exclude obvious bash scripts (`x="hello"\necho $x`)
      let hasShellFollowup = false
      for (let k = i + 1; k < lines.length; k++) {
        const sub = lines[k].trim()
        if (/^(echo|printf|ls|cd|cat|grep|awk|sed|jq|git|tar|zip|curl|fi|done|esac|export)\b/.test(sub)) {
          hasShellFollowup = true
          break
        }
      }
      return !hasShellFollowup
    }
    return false
  }
  return false
}

export function sanitizeAttachmentWorkspaceFileName(rawName: string, fallbackId: string): string {
  return sanitizeVirtualAttachmentFileName(rawName, fallbackId)
}

function detectArtifactKind(bytes: Uint8Array): string {
  if (bytes.byteLength >= 8 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4E && bytes[3] === 0x47) {
    return 'image/png'
  }
  if (bytes.byteLength >= 3 && bytes[0] === 0xFF && bytes[1] === 0xD8 && bytes[2] === 0xFF) {
    return 'image/jpeg'
  }
  if (bytes.byteLength >= 6 && bytes[0] === 0x47 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x38) {
    return 'image/gif'
  }
  if (bytes.byteLength >= 12 && bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
    bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50) {
    return 'image/webp'
  }
  return ''
}

function formatHumanBytes(bytes: number): string {
  if (bytes < 1024) {
    return `${bytes}B`
  }
  if (bytes < 1024 * 1024) {
    return `${(bytes / 1024).toFixed(1)}K`
  }
  return `${(bytes / (1024 * 1024)).toFixed(1)}M`
}

function formatLsTimestamp(ms: number): string {
  const d = new Date(ms > 0 ? ms : Date.now())
  const months: string[] = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
  const mon = months[d.getMonth()] ?? 'Jan'
  const day = `${d.getDate()}`.padStart(2, ' ')
  const hh = `${d.getHours()}`.padStart(2, '0')
  const mm = `${d.getMinutes()}`.padStart(2, '0')
  return `${mon} ${day} ${hh}:${mm}`
}

function boundTerminalText(text: string, maxChars: number = MAX_STDOUT_CHARACTERS): string {
  if (text.length <= maxChars) {
    return text
  }
  const headChars = Math.floor(maxChars * 0.65)
  const tailChars = maxChars - headChars
  const omitted = text.length - maxChars
  return `${text.substring(0, headChars)}\n... [终端输出过长，已省略中间 ${omitted} 个字符] ...\n${text.substring(text.length - tailChars)}`
}

function parseHumanNumber(raw: string): number {
  const m = /^([+-]?[0-9]+(?:\.[0-9]+)?)([KMGTPEkmgtpe]?)/.exec(raw.trim())
  if (m === null) return 0
  const base = Number.parseFloat(m[1]) || 0
  const unit = (m[2] ?? '').toUpperCase()
  if (unit === 'K') return base * 1024
  if (unit === 'M') return base * 1024 * 1024
  if (unit === 'G') return base * 1024 * 1024 * 1024
  if (unit === 'T') return base * 1024 * 1024 * 1024 * 1024
  return base
}

function compareNaturalVersion(a: string, b: string): number {
  const re = /(\d+|\D+)/g
  const pa = a.match(re) ?? []
  const pb = b.match(re) ?? []
  const len = Math.min(pa.length, pb.length)
  for (let i = 0; i < len; i++) {
    if (pa[i] === pb[i]) continue
    const na = /^\d+$/.test(pa[i])
    const nb = /^\d+$/.test(pb[i])
    if (na && nb) {
      const diff = Number.parseInt(pa[i], 10) - Number.parseInt(pb[i], 10)
      if (diff !== 0) return diff
    }
    return pa[i].localeCompare(pb[i])
  }
  return pa.length - pb.length
}

// ---- WorkspaceTerminalService ----

export class WorkspaceTerminalService {
  private static instance: WorkspaceTerminalService | null = null
  private stateCache: Map<string, PersistedTerminalState> = new Map()
  private recordSeq: number = 0

  static getInstance(): WorkspaceTerminalService {
    if (WorkspaceTerminalService.instance === null) {
      WorkspaceTerminalService.instance = new WorkspaceTerminalService()
    }
    return WorkspaceTerminalService.instance
  }

  getInstalledPackages(sessionId: string): string[] {
    if (sessionId.trim() === '') {
      return []
    }
    return this.loadSessionState(sessionId).installedPackages.slice()
  }

  getSessionRecords(sessionId: string): WorkspaceTerminalRecord[] {
    if (sessionId.trim() === '') {
      return []
    }
    return this.loadSessionState(sessionId).records.slice()
  }

  getSessionCwd(sessionId: string): string {
    if (sessionId.trim() === '') {
      return VIRTUAL_WORKSPACE_ROOT
    }
    const cwd = this.loadSessionState(sessionId).cwd.trim()
    return cwd !== '' ? cwd : VIRTUAL_WORKSPACE_ROOT
  }

  getCommandHistory(sessionId: string): string[] {
    if (sessionId.trim() === '') {
      return []
    }
    return this.loadSessionState(sessionId).commandHistory.slice()
  }

  clearSessionRecords(sessionId: string): void {
    if (sessionId.trim() === '') {
      return
    }
    const state = this.loadSessionState(sessionId)
    state.records = []
    this.saveSessionState(sessionId, state)
  }

  resetSessionEnvironment(sessionId: string): void {
    const key = sessionId.trim()
    if (key === '') {
      return
    }
    clearVirtualSessionMemory(key)
    const state = this.loadSessionState(key)
    state.cwd = VIRTUAL_WORKSPACE_ROOT
    state.oldPwd = VIRTUAL_WORKSPACE_ROOT
    state.exportedEnv = {}
    state.aliases = {}
    state.fileModes = {}
    state.commandHistory = []
    this.saveSessionState(key, state)
  }

  recordExternalMutation(
    sessionId: string,
    commandDisplay: string,
    stdoutText: string,
    stderrText: string,
    exitCode: number,
    diffSummary: WorkspaceDiffSummary,
    images: PythonSandboxImageReference[] = [],
    files: PythonSandboxFileReference[] = [],
    durationMs: number = 0,
    actor: string = 'assistant'
  ): void {
    if (sessionId.trim() === '') {
      return
    }
    const record = new WorkspaceTerminalRecord()
    record.id = `term_${Date.now()}_${++this.recordSeq}`
    record.actor = actor
    record.command = commandDisplay
    record.cwd = this.getSessionCwd(sessionId)
    record.exitCode = exitCode
    record.stdout = boundTerminalText(stdoutText, MAX_PERSISTED_RECORD_OUTPUT_CHARS)
    record.stderr = boundTerminalText(stderrText, MAX_PERSISTED_RECORD_OUTPUT_CHARS)
    record.fileChanges = this.cloneChangesForPersistence(diffSummary.changes)
    record.images = images
    record.files = files
    record.startedAt = Date.now() - durationMs
    record.durationMs = durationMs
    this.appendSessionRecord(sessionId, record)
  }

  async executeCommand(options: WorkspaceTerminalExecutionOptions): Promise<WorkspaceTerminalExecutionResult> {
    const startTime = Date.now()
    const result = new WorkspaceTerminalExecutionResult()
    const sessionId = options.sessionId.trim()
    const rawCommand = options.command
    result.command = rawCommand

    if (rawCommand.trim() === '') {
      result.ok = false
      result.exitCode = 2
      result.error = 'command 不能为空'
      return result
    }

    const workspace = getPythonWorkspaceService()
    const persisted = this.loadSessionState(sessionId)

    const fileModesMap = new Map<string, number>()
    const modeKeys = Object.keys(persisted.fileModes)
    for (let i = 0; i < modeKeys.length; i++) {
      const k = modeKeys[i]
      const v = persisted.fileModes[k]
      if (typeof v === 'number') {
        fileModesMap.set(k, v)
      }
    }

    const execCtx = new ShellExecutionContext()
    execCtx.sessionId = sessionId
    execCtx.extraPackages = options.packages.slice()
    execCtx.toolContext = options.context

    let activeShellState: PosixShellState | null = null

    const vfs = new TerminalVirtualFs(
      sessionId,
      workspace,
      fileModesMap,
      (relPath: string, bytes: Uint8Array): void => {
        this.stageArtifactBytes(relPath, bytes, execCtx)
      },
      (): Map<string, string> => {
        return activeShellState !== null ? activeShellState.buildExportedEnv() : new Map<string, string>()
      },
      (): string => {
        return activeShellState !== null ? activeShellState.cwd : VIRTUAL_WORKSPACE_ROOT
      }
    )

    const beforeSnapshots = vfs.captureWorkspaceSnapshots()
    const isCancelled = (): boolean => options.context !== undefined ? options.context.isCancelled() : false

    const dispatcher: ExternalCommandDispatcher = async (
      argv: string[],
      stdinData: string,
      state: PosixShellState,
      effectiveEnv: Map<string, string>
    ): Promise<ShellCommandOutput> => {
      return await this.dispatchExternalCommand(argv, stdinData, state, effectiveEnv, vfs, execCtx, workspace)
    }

    const shellState = new PosixShellState(vfs, dispatcher, isCancelled)
    activeShellState = shellState

    // Hydrate persisted session environment, aliases, cwd, and history
    const savedEnvKeys = Object.keys(persisted.exportedEnv)
    for (let i = 0; i < savedEnvKeys.length; i++) {
      const k = savedEnvKeys[i]
      if (!PROTECTED_ENV_KEYS.includes(k) && typeof persisted.exportedEnv[k] === 'string') {
        shellState.setExportedVar(k, persisted.exportedEnv[k])
      }
    }
    const aliasKeys = Object.keys(persisted.aliases)
    for (let i = 0; i < aliasKeys.length; i++) {
      const k = aliasKeys[i]
      if (typeof persisted.aliases[k] === 'string') {
        shellState.aliases.set(k, persisted.aliases[k])
      }
    }

    let startCwd = persisted.cwd.trim() !== '' ? persisted.cwd.trim() : VIRTUAL_WORKSPACE_ROOT
    if (!vfs.isDirectory(startCwd, VIRTUAL_WORKSPACE_ROOT)) {
      startCwd = VIRTUAL_WORKSPACE_ROOT
    }
    let startOldPwd = persisted.oldPwd.trim() !== '' ? persisted.oldPwd.trim() : VIRTUAL_WORKSPACE_ROOT
    if (!vfs.isDirectory(startOldPwd, VIRTUAL_WORKSPACE_ROOT)) {
      startOldPwd = VIRTUAL_WORKSPACE_ROOT
    }
    shellState.cwd = startCwd
    shellState.oldPwd = startOldPwd
    shellState.setExportedVar('PWD', startCwd)
    shellState.setExportedVar('OLDPWD', startOldPwd)

    shellState.history = persisted.commandHistory.slice()
    const trimmedHistCmd = rawCommand.trim()
    if (trimmedHistCmd !== '' &&
      (shellState.history.length === 0 || shellState.history[shellState.history.length - 1] !== trimmedHistCmd)) {
      shellState.history.push(trimmedHistCmd)
      if (shellState.history.length > MAX_PERSISTED_HISTORY_ITEMS) {
        shellState.history = shellState.history.slice(shellState.history.length - MAX_PERSISTED_HISTORY_ITEMS)
      }
    }

    // Explicit per-call cwd override if provided
    if (options.cwd.trim() !== '') {
      try {
        const resolved = vfs.resolve(options.cwd, shellState.cwd)
        if (!vfs.isDirectory(resolved.virtualPath, VIRTUAL_WORKSPACE_ROOT)) {
          result.ok = false
          result.exitCode = 1
          result.stderr = `cd: ${options.cwd}: 没有那个目录\n`
          result.error = result.stderr.trim()
          return result
        }
        shellState.oldPwd = shellState.cwd
        shellState.cwd = resolved.virtualPath
        shellState.setExportedVar('OLDPWD', shellState.oldPwd)
        shellState.setExportedVar('PWD', shellState.cwd)
      } catch (err) {
        result.ok = false
        result.exitCode = 1
        result.stderr = err instanceof Error ? err.message : `${err}`
        result.error = result.stderr
        return result
      }
    }

    const effectiveScript = looksLikeRawPythonScript(rawCommand)
      ? `python3 - << '__XCUBE_AUTO_PY__'\n${rawCommand}\n__XCUBE_AUTO_PY__`
      : rawCommand

    const engine = new PosixShellEngine()
    const shellOut = await engine.executeScript(effectiveScript, shellState)

    // Persist updated stateful shell environment back to session state
    if (sessionId !== '') {
      const latestState = this.loadSessionState(sessionId)
      latestState.cwd = shellState.cwd
      latestState.oldPwd = shellState.oldPwd

      const nextExported: Record<string, string> = {}
      const exportedMap = shellState.buildExportedEnv()
      exportedMap.forEach((val: string, key: string) => {
        if (!PROTECTED_ENV_KEYS.includes(key) && key !== 'PWD' && key !== 'OLDPWD') {
          nextExported[key] = val
        }
      })
      latestState.exportedEnv = nextExported

      const nextAliases: Record<string, string> = {}
      shellState.aliases.forEach((val: string, key: string) => {
        nextAliases[key] = val
      })
      latestState.aliases = nextAliases

      const nextModes: Record<string, number> = {}
      vfs.fileModes.forEach((modeVal: number, vPath: string) => {
        nextModes[vPath] = modeVal
      })
      latestState.fileModes = nextModes

      latestState.commandHistory = shellState.history.slice(-MAX_PERSISTED_HISTORY_ITEMS)
      this.saveSessionState(sessionId, latestState)
    }

    const joinedOut = boundTerminalText(shellOut.stdout)
    const joinedErr = boundTerminalText(shellOut.stderr)
    const afterSnapshots = vfs.captureWorkspaceSnapshots()
    const diffSummary = computeWorkspaceDiff(beforeSnapshots, afterSnapshots)

    if (execCtx.stagedArtifacts.length > 0 && sessionId !== '') {
      try {
        const saved = await getPythonSandboxArtifactService().saveForSession(sessionId, execCtx.stagedArtifacts)
        for (let w = 0; w < saved.warnings.length; w++) {
          execCtx.warnings.push(saved.warnings[w])
        }
        result.images = saved.images
        result.files = saved.files
        if (result.images.length > 0) {
          result.imageAccess = '图片已保存到当前会话附件沙箱。要向用户展示图片，必须在最终回复的目标位置原样输出 ' +
            'images 里的 markdown 字段（Markdown 图片语法 ![说明](xcube-image://attachmentId)），不要只描述文件名，' +
            '也不要臆造 attachmentId 或内部链接；图片不会在气泡顶部自动展示。需要自检或查看图片内容时，请将图片保存在 ' +
            '/workspace 下并直接在本终端执行 view <相对路径>（或在同一命令中 python3 script.py && view out.png），无需调用外部视觉或图片工具。'
        }
        if (result.files.length > 0) {
          result.fileAccess = '普通文件已保存到当前会话附件沙箱。请在最终回复中原样输出 files 里的 markdown 字段；' +
            '用户点击链接后可选择保存到本地的位置。需要自检 PDF 版面或内容时，可在 /workspace 下执行 view --pages 1-4 <file.pdf> 或 pdftotext <file.pdf>。'
        }
      } catch (artErr) {
        execCtx.warnings.push(`交付产物保存失败: ${artErr instanceof Error ? artErr.message : `${artErr}`}`)
      }
    }

    result.durationMs = Date.now() - startTime
    result.cwd = shellState.cwd
    result.exitCode = shellOut.exitCode
    result.ok = shellOut.exitCode === 0
    result.stdout = joinedOut
    result.stderr = joinedErr
    result.warnings = execCtx.warnings
    result.installedPackages = this.getInstalledPackages(sessionId)
    result.changeSummary = diffSummary
    result.fileChanges = diffSummary.changes
    result.workspaceFiles = vfs.listWorkspaceFiles()
    result.nativeInputAttached = execCtx.nativeInputAttached
    if (!result.ok) {
      result.error = joinedErr.trim() !== '' ? joinedErr.trim() : `命令退出码 ${shellOut.exitCode}`
    }

    if (sessionId !== '' && workspace.isReady()) {
      const record = new WorkspaceTerminalRecord()
      record.id = `term_${Date.now()}_${++this.recordSeq}`
      record.actor = options.actor
      record.command = rawCommand
      record.cwd = result.cwd
      record.exitCode = result.exitCode
      record.stdout = boundTerminalText(result.stdout, MAX_PERSISTED_RECORD_OUTPUT_CHARS)
      record.stderr = boundTerminalText(result.stderr, MAX_PERSISTED_RECORD_OUTPUT_CHARS)
      record.warnings = result.warnings.slice()
      record.fileChanges = this.cloneChangesForPersistence(diffSummary.changes)
      record.images = result.images
      record.files = result.files
      record.startedAt = startTime
      record.durationMs = result.durationMs
      this.appendSessionRecord(sessionId, record)
    }

    return result
  }

  private stageArtifactBytes(relativeName: string, bytes: Uint8Array, ctx: ShellExecutionContext): void {
    if (bytes.byteLength <= 0) {
      return
    }
    const imageMime = detectArtifactKind(bytes)
    const isImage = imageMime !== ''
    const maxBytes = isImage ? PYTHON_MAX_OUTPUT_IMAGE_BYTES : PYTHON_MAX_OUTPUT_FILE_BYTES
    const maxCount = isImage ? PYTHON_MAX_OUTPUT_IMAGES : PYTHON_MAX_OUTPUT_FILES
    let existingKindCount = 0
    for (let i = 0; i < ctx.stagedArtifacts.length; i++) {
      if (ctx.stagedArtifacts[i].kind === (isImage ? 'image' : 'file')) {
        existingKindCount++
      }
    }
    if (existingKindCount >= maxCount) {
      ctx.warnings.push(`输出目录 ${isImage ? '图片' : '文件'}数量超过上限 ${maxCount}，已忽略 ${relativeName}`)
      return
    }
    if (bytes.byteLength > maxBytes) {
      ctx.warnings.push(`输出文件 ${relativeName} 超过单文件大小上限，已忽略`)
      return
    }
    const artifact = new PyodideOutputArtifact()
    artifact.kind = isImage ? 'image' : 'file'
    artifact.name = relativeName
    artifact.mimeType = isImage ? imageMime : getWorkspaceMimeType(relativeName)
    artifact.size = bytes.byteLength
    artifact.data = encodeWorkspaceBytes(bytes)
    ctx.stagedArtifacts.push(artifact)
  }

  // ---- Comprehensive Linux / POSIX External Command Dispatcher ----

  private async dispatchExternalCommand(
    argv: string[],
    stdinData: string,
    state: PosixShellState,
    effectiveEnv: Map<string, string>,
    vfs: TerminalVirtualFs,
    execCtx: ShellExecutionContext,
    workspace: PythonWorkspaceService
  ): Promise<ShellCommandOutput> {
    if (argv.length === 0) {
      return new ShellCommandOutput(0, '', '')
    }
    const cmd = argv[0]
    const args = argv.slice(1)

    const subInvoker: SubcommandInvoker = async (
      subArgv: string[],
      subStdin: string
    ): Promise<ShellCommandOutput> => {
      if (subArgv.length === 0) {
        return new ShellCommandOutput(0, '', '')
      }
      if (subArgv[0].includes('/') || subArgv[0] === 'sh' || subArgv[0] === 'bash' ||
        subArgv[0] === 'test' || subArgv[0] === '[') {
        const quoted = subArgv.map((w: string): string => `'${w.replace(/'/g, `'\\''`)}'`).join(' ')
        return await new PosixShellEngine().executeScript(quoted, state, subStdin)
      }
      return await this.dispatchExternalCommand(subArgv, subStdin, state, effectiveEnv, vfs, execCtx, workspace)
    }

    switch (cmd) {
      // Basic shell & environment utilities
      case 'echo':
        return this.cmdEcho(args)
      case 'printf':
        return this.cmdPrintf(args)
      case 'env':
      case 'printenv':
        return await this.cmdEnv(cmd, args, effectiveEnv, state, vfs, execCtx, workspace)
      case 'whoami':
        return new ShellCommandOutput(0, `${effectiveEnv.get('USER') ?? 'sandbox'}\n`, '')
      case 'which':
        return this.cmdWhich(args, effectiveEnv, vfs, state.cwd)
      case 'clear':
        return new ShellCommandOutput(0, '', '')
      case 'help':
        return new ShellCommandOutput(0, this.buildHelpText(), '')

      // Virtual filesystem coreutils
      case 'ls':
        return this.cmdLs(args, vfs, state.cwd)
      case 'tree':
        return this.cmdTree(args, vfs, state.cwd)
      case 'mkdir':
        return this.cmdMkdir(args, vfs, state.cwd)
      case 'touch':
        return this.cmdTouch(args, vfs, state.cwd)
      case 'rm':
        return this.cmdRm(args, vfs, state.cwd)
      case 'cp':
        return this.cmdCp(args, vfs, state.cwd)
      case 'mv':
        return this.cmdMv(args, vfs, state.cwd)
      case 'basename':
      case 'dirname':
      case 'realpath':
      case 'readlink':
      case 'mktemp':
      case 'rmdir':
      case 'chmod':
      case 'chown':
      case 'ln':
        return executePathUtilityCommand(cmd, args, vfs, state.cwd)
      case 'stat':
      case 'file':
        return this.cmdStatFile(cmd, args, vfs, state.cwd, execCtx, workspace)
      case 'diff':
        return this.cmdDiff(args, vfs, state.cwd)

      // System inspection & process/timer utilities
      case 'uname':
      case 'hostname':
      case 'arch':
      case 'nproc':
      case 'id':
      case 'groups':
      case 'uptime':
      case 'lscpu':
      case 'free':
      case 'df':
      case 'du':
      case 'date':
      case 'sleep':
      case 'time':
      case 'timeout':
      case 'ps':
      case 'top':
      case 'jobs':
      case 'kill':
        return await executeSystemInspectionCommand(cmd, args, vfs, state, subInvoker)

      // Text reading, filtering & Unix stream processing
      case 'cat':
        return await this.cmdCat(args, stdinData, vfs, state.cwd, execCtx, workspace)
      case 'nl':
        return await this.cmdCat(['-n'].concat(args), stdinData, vfs, state.cwd, execCtx, workspace)
      case 'tee':
        return this.cmdTee(args, stdinData, vfs, state.cwd)
      case 'head':
        return this.cmdHeadTail(args, stdinData, true, vfs, state.cwd)
      case 'tail':
        return this.cmdHeadTail(args, stdinData, false, vfs, state.cwd)
      case 'wc':
        return this.cmdWc(args, stdinData, vfs, state.cwd)
      case 'grep':
      case 'egrep':
      case 'fgrep':
      case 'rg':
        return this.cmdGrep(cmd, args, stdinData, vfs, state.cwd)
      case 'find':
        return await this.cmdFind(args, vfs, state.cwd, subInvoker)
      case 'sed':
        return this.cmdSed(args, stdinData, vfs, state.cwd)
      case 'awk':
      case 'gawk':
        return executeAwkCommand(args, stdinData, state.cwd, effectiveEnv, vfs)
      case 'jq':
        return executeJqCommand(args, stdinData, state.cwd, effectiveEnv, vfs)
      case 'yq':
        return executeYqCommand(args, stdinData, state.cwd, effectiveEnv, vfs)
      case 'sort':
        return this.cmdSort(args, stdinData, vfs, state.cwd)
      case 'uniq':
        return this.cmdUniq(args, stdinData, vfs, state.cwd)
      case 'cut':
        return this.cmdCut(args, stdinData, vfs, state.cwd)
      case 'tr':
        return executeTrCommand(args, stdinData)
      case 'paste':
        return executePasteCommand(args, stdinData, vfs, state.cwd)
      case 'column':
        return executeColumnCommand(args, stdinData, vfs, state.cwd)
      case 'comm':
        return executeCommCommand(args, stdinData, vfs, state.cwd)
      case 'join':
        return executeJoinCommand(args, stdinData, vfs, state.cwd)
      case 'tac':
      case 'rev':
      case 'fold':
      case 'expand':
      case 'unexpand':
      case 'fmt':
        return executeSimpleLineFilterCommand(cmd, args, stdinData, vfs, state.cwd)
      case 'split':
        return executeSplitCommand(args, stdinData, vfs, state.cwd)
      case 'patch':
        return executePatchCommand(args, stdinData, vfs, state.cwd)
      case 'xargs':
        return await executeXargsCommand(args, stdinData, subInvoker)

      // Archives & compression
      case 'tar':
        return executeTarCommand(args, stdinData, vfs, state.cwd)
      case 'gzip':
      case 'gunzip':
      case 'zcat':
        return executeGzipCommand(cmd, args, stdinData, vfs, state.cwd)
      case 'zip':
        return executeZipCommand(args, vfs, state.cwd)
      case 'unzip':
        return executeUnzipCommand(args, vfs, state.cwd)

      // Hashing, binary inspection, encoding, math & sequence generators
      case 'md5sum':
      case 'sha1sum':
      case 'sha256sum':
      case 'sha512sum':
      case 'cksum':
        return executeHashCommand(cmd, args, stdinData, vfs, state.cwd)
      case 'base64':
      case 'base32':
        return executeBaseEncodingCommand(cmd, args, stdinData, vfs, state.cwd)
      case 'xxd':
        return executeXxdCommand(args, stdinData, vfs, state.cwd)
      case 'hexdump':
      case 'od':
        return executeHexdumpCommand(cmd, args, stdinData, vfs, state.cwd)
      case 'strings':
        return executeStringsCommand(args, stdinData, vfs, state.cwd)
      case 'dd':
        return executeDdCommand(args, stdinData, vfs, state.cwd)
      case 'uuidgen':
        return new ShellCommandOutput(0, `${generateUuidV4()}\n`, '')
      case 'bc':
        return executeBcCommand(args, stdinData, vfs, state.cwd)
      case 'expr':
        return executeExprCommand(args)
      case 'seq':
        return executeSeqCommand(args)
      case 'shuf':
        return executeShufCommand(args, stdinData, vfs, state.cwd)
      case 'yes':
        return executeYesCommand(args)

      // Version control, runtimes, databases & HTTP clients
      case 'git':
        return executeGitCommand(args, vfs, state.cwd)
      case 'python':
      case 'python3':
        return await this.cmdPython(args, stdinData, state.cwd, effectiveEnv, vfs, execCtx, workspace)
      case 'pytest':
        return await this.cmdPython(
          ['-m', 'pytest'].concat(args),
          stdinData,
          state.cwd,
          effectiveEnv,
          vfs,
          execCtx,
          workspace,
          ['pytest']
        )
      case 'pip':
      case 'pip3':
        return await this.cmdPip(args, state.cwd, vfs, execCtx, workspace)
      case 'node':
        return await this.cmdNode(args, stdinData, state.cwd, effectiveEnv, vfs, execCtx)
      case 'sqlite3':
        return await this.cmdSqlite3(args, stdinData, state.cwd, effectiveEnv, vfs, execCtx, workspace)
      case 'curl':
        return await this.cmdCurl(args, stdinData, state.cwd, vfs, execCtx, workspace)
      case 'wget':
        return await this.cmdWget(args, state.cwd, vfs, execCtx, workspace)

      // XCube Multimodal, System Font & Session Attachment Commands
      case 'fc-list':
        return this.cmdFcList(args)
      case 'fc-match':
        return this.cmdFcMatch(args)
      case 'attachments':
      case 'import-attachment':
        return this.cmdAttachments(cmd, args, vfs, state.cwd)
      case 'view':
      case 'inspect':
        return await this.cmdView(args, vfs, state.cwd, execCtx, workspace)
      case 'pdftotext':
        return await this.cmdPdfToText(args, vfs, state.cwd, execCtx, workspace)
      case 'ocr':
        return await this.cmdView(['--ocr'].concat(args), vfs, state.cwd, execCtx, workspace)
      default:
        break
    }

    // Check executable script in PATH (e.g. `/workspace/bin/<cmd>`)
    const pathVar = effectiveEnv.get('PATH') ?? '/usr/local/bin:/usr/bin:/bin:/workspace/bin'
    const pathDirs = pathVar.split(':')
    for (let i = 0; i < pathDirs.length; i++) {
      const dir = pathDirs[i].trim()
      if (dir === '' || dir === '/bin' || dir === '/usr/bin' || dir === '/usr/local/bin') continue
      const candidate = `${dir.replace(/\/+$/, '')}/${cmd}`
      if (vfs.isFile(candidate, state.cwd)) {
        const quoted = [candidate].concat(args).map((w: string): string => `'${w.replace(/'/g, `'\\''`)}'`).join(' ')
        return await new PosixShellEngine().executeScript(quoted, state, stdinData)
      }
    }

    if (cmd.endsWith('.py') && vfs.isFile(cmd, state.cwd)) {
      return await this.cmdPython([cmd].concat(args), stdinData, state.cwd, effectiveEnv, vfs, execCtx, workspace)
    }
    if ((cmd.endsWith('.js') || cmd.endsWith('.cjs')) && vfs.isFile(cmd, state.cwd)) {
      return await this.cmdNode([cmd].concat(args), stdinData, state.cwd, effectiveEnv, vfs, execCtx)
    }

    if (UNSUPPORTED_HOST_DAEMONS.includes(cmd)) {
      return new ShellCommandOutput(
        127,
        '',
        `bash: ${cmd}: 受 HarmonyOS 应用沙箱隔离保护，不支持宿主系统级守护进程或原生编译器 '${cmd}'。` +
          `当前终端已内置完整 Bash 脚本引擎、Git、Python 3 (Pyodide)、Node.js (V8)、SQLite3、jq/yq、awk/sed/grep/rg/find/xargs/patch、tar/gzip/zip/unzip、哈希编解码及多模态 view 工具（输入 help 查看完整清单）。\n`
      )
    }

    return new ShellCommandOutput(
      127,
      '',
      `bash: ${cmd}: 未找到命令（输入 'help' 查看沙箱 Linux 终端支持的全部命令）\n`
    )
  }

  private buildHelpText(): string {
    return [
      'XCube Linux 沙箱终端 (有状态 Bash 5.2 兼容 Shell + 虚拟 Linux 文件系统 + 多语言运行时)',
      '  文件系统挂载: /workspace (持久化工作区, ~), /tmp (会话高速暂存), /attachments (只读输入附件),',
      '                /output ($PYTHON_OUTPUT_DIR 交付产物), /usr/share/fonts/{system,xcube} (鸿蒙原生与内置字体, 同 /system/fonts),',
      '                /etc, /proc, /dev/{null,zero,urandom}, /bin',
      '  Bash 语法   : if/elif/else/fi, for/while/until, case/esac, 函数与 local, $(...) 命令替换, $((...)) 算术,',
      '                ${var:-def}/${var#pat}/${var/a/b}/数组, {a,b}/{1..10}, [[ =~ ]], 管道 |, <<EOF, <<<, 2>&1, &>, #! 脚本',
      '  浏览与权限  : pwd, cd [-], pushd/popd, ls [-lahtrRS], tree [-aL], find [-exec/-delete], stat, file, du, df,',
      '                mkdir [-p], rmdir, touch, cp [-r], mv, rm [-rf], ln [-s], chmod [+x/755], mktemp, realpath',
      '  文本与流处理: cat [-ns], head, tail [-n +K/-c], grep/egrep/fgrep/rg [-EFiwovclABC], sed [-E/-n/-i],',
      '                awk/gawk, tr, cut, paste, column [-t], sort [-k/-t/-n/-h/-V/-u], uniq [-cdu], comm, join,',
      '                tac, rev, fold, expand/unexpand, fmt, split, wc [-lwcL], tee [-a], diff [-uqr], patch, xargs',
      '  JSON / YAML : jq [-r/-c/-s/-e/-n/--arg] <filter> [file], yq [-i/-o=json/-P] <filter> [file.yaml]',
      '  归档与压缩  : tar [-c/-x/-t/-z/-f/-C/--exclude], gzip/gunzip/zcat, zip [-rq], unzip [-l/-d/-o]',
      '  编码与校验  : base64/base32 [-d], md5sum/sha1sum/sha256sum/sha512sum [-c], cksum, xxd [-r/-p], hexdump/od,',
      '                strings, dd, uuidgen, bc [-l], expr, seq, shuf, yes',
      '  Git 版本控制: git init/status/add/commit/log/diff/show/branch/checkout/switch/restore/reset/merge/tag/stash/blame',
      '  编程与数据库: python3 (CPython 3.12 + 科学计算栈), pytest, pip, node (V8 CommonJS + fs/path/crypto), sqlite3',
      '  系统与字体  : fc-list [:lang=zh|family], fc-match [-a|-s|-v] <family>, uname, lscpu, free, ps, date, timeout',
      '  网络与多模态: curl [-X/-H/-d/-i/-I/-o/-O] / wget (需开启工作区联网权限);',
      '                view [--pages 1-4|--images|--text|--ocr] <img|pdf|docx|xlsx>, pdftotext, ocr, attachments [list|import]',
      ''
    ].join('\n')
  }

  private formatFontConfigTemplate(fmt: string, font: SandboxFontEntry): string {
    let out = fmt
      .replace(/\\n/g, '\n')
      .replace(/\\t/g, '\t')
    out = out.replace(/%\{file\}/g, font.virtualPath)
    out = out.replace(/%\{family\}/g, font.family)
    out = out.replace(/%\{style\}/g, font.subfamily)
    out = out.replace(/%\{fullname\}/g, font.fullName)
    out = out.replace(/%\{postscriptname\}/g, font.postScriptName)
    out = out.replace(/%\{weight\}/g, `${font.weight}`)
    out = out.replace(/%\{slant\}/g, font.italic ? '100' : '0')
    return out
  }

  private cmdFcList(args: string[]): ShellCommandOutput {
    let quiet = false
    let briefFamilyOnly = false
    let customFmt = ''
    const patterns: string[] = []

    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-q' || a === '--quiet') {
        quiet = true
        i++
      } else if ((a === '-f' || a === '--format') && i + 1 < args.length) {
        customFmt = args[i + 1]
        i += 2
      } else if (a.startsWith('--format=')) {
        customFmt = a.substring('--format='.length)
        i++
      } else if (a === '-b' || a === '--brief' || a === '-v' || a === '--verbose') {
        i++
      } else if (a === ':' || a.toLowerCase() === 'family') {
        if (a.toLowerCase() === 'family') briefFamilyOnly = true
        i++
      } else if (!a.startsWith('-')) {
        patterns.push(a)
        i++
      } else {
        i++
      }
    }

    let fonts = getSystemFontRegistryService().listAllFonts()
    for (let p = 0; p < patterns.length; p++) {
      const pat = patterns[p].trim()
      if (pat === '' || pat === ':') continue
      const lower = pat.toLowerCase()
      if (lower === ':family' || lower === 'family') {
        briefFamilyOnly = true
        continue
      }
      if (lower.includes('lang=zh')) {
        fonts = fonts.filter((f: SandboxFontEntry): boolean => f.isCjk)
        const colon = pat.indexOf(':')
        const famPart = colon > 0 ? pat.substring(0, colon).trim().toLowerCase() : ''
        if (famPart !== '') {
          fonts = fonts.filter((f: SandboxFontEntry): boolean =>
            f.family.toLowerCase().includes(famPart) || f.fileName.toLowerCase().includes(famPart))
        }
        continue
      }
      const cleanQ = lower.replace(/^:+/, '').replace(/^family=/, '').replace(/["']/g, '')
      if (cleanQ !== '') {
        fonts = fonts.filter((f: SandboxFontEntry): boolean =>
          f.family.toLowerCase().includes(cleanQ) ||
          f.fullName.toLowerCase().includes(cleanQ) ||
          f.fileName.toLowerCase().includes(cleanQ.replace(/\s+/g, '_'))
        )
      }
    }

    if (quiet) {
      return new ShellCommandOutput(fonts.length > 0 ? 0 : 1, '', '')
    }
    if (briefFamilyOnly && customFmt === '') {
      const fams = Array.from(new Set<string>(fonts.map((f: SandboxFontEntry): string => f.family))).sort()
      return new ShellCommandOutput(0, fams.length > 0 ? `${fams.join('\n')}\n` : '', '')
    }

    const lines: string[] = []
    for (let k = 0; k < fonts.length; k++) {
      const f = fonts[k]
      if (customFmt !== '') {
        lines.push(this.formatFontConfigTemplate(customFmt, f))
      } else {
        lines.push(`${f.virtualPath}: ${f.family}:style=${f.subfamily}`)
      }
    }
    const body = customFmt !== '' ? lines.join('') : (lines.length > 0 ? `${lines.join('\n')}\n` : '')
    return new ShellCommandOutput(0, body, '')
  }

  private cmdFcMatch(args: string[]): ShellCommandOutput {
    let showAll = false
    let verbose = false
    let customFmt = ''
    let query = ''

    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-a' || a === '--all' || a === '-s' || a === '--sort') {
        showAll = true
        i++
      } else if (a === '-v' || a === '--verbose') {
        verbose = true
        i++
      } else if ((a === '-f' || a === '--format') && i + 1 < args.length) {
        customFmt = args[i + 1]
        i += 2
      } else if (a.startsWith('--format=')) {
        customFmt = a.substring('--format='.length)
        i++
      } else if (!a.startsWith('-') && query === '') {
        query = a
        i++
      } else {
        i++
      }
    }

    const ranked = getSystemFontRegistryService().matchFontQuery(query)
    if (ranked.length === 0) {
      return new ShellCommandOutput(1, '', 'fc-match: 未找到可用字体\n')
    }
    const selected = showAll ? ranked : [ranked[0]]
    const out: string[] = []
    for (let k = 0; k < selected.length; k++) {
      const f = selected[k]
      if (customFmt !== '') {
        out.push(this.formatFontConfigTemplate(customFmt, f))
      } else if (verbose) {
        out.push(
          `Pattern has 7 elts:\n` +
          `\tfamily: "${f.family}"(s)\n` +
          `\tstyle: "${f.subfamily}"(s)\n` +
          `\tfullname: "${f.fullName}"(s)\n` +
          `\tfile: "${f.virtualPath}"(s)\n` +
          `\tweight: ${f.weight}(i)\n` +
          `\tslant: ${f.italic ? 100 : 0}(i)\n` +
          `\tmonospace: ${f.monoSpace ? 'True' : 'False'}(w)\n`
        )
      } else {
        out.push(`${f.fileName}: "${f.family}" "${f.subfamily}"`)
      }
    }
    const textOut = customFmt !== '' ? out.join('') : `${out.join('\n')}\n`
    return new ShellCommandOutput(0, textOut, '')
  }

  private cmdWhich(
    args: string[],
    env: Map<string, string>,
    vfs: TerminalVirtualFs,
    cwd: string
  ): ShellCommandOutput {
    let showAll = false
    const names: string[] = []
    for (let i = 0; i < args.length; i++) {
      if (args[i] === '-a') showAll = true
      else if (!args[i].startsWith('-')) names.push(args[i])
    }
    if (names.length === 0) {
      return new ShellCommandOutput(1, '', '')
    }
    const pathDirs = (env.get('PATH') ?? '/usr/local/bin:/usr/bin:/bin:/workspace/bin').split(':')
    const lines: string[] = []
    let allFound = true
    for (let n = 0; n < names.length; n++) {
      const target = names[n]
      let foundThis = false
      if (target.includes('/')) {
        const st = vfs.stat(target, cwd)
        if (st !== null && !st.isDirectory) {
          lines.push(st.virtualPath)
          foundThis = true
        }
      } else {
        for (let d = 0; d < pathDirs.length; d++) {
          const dir = pathDirs[d].trim().replace(/\/+$/, '')
          if (dir === '') continue
          if ((dir === '/bin' || dir === '/usr/bin') && SUPPORTED_VIRTUAL_BINARIES.includes(target)) {
            lines.push(`${dir}/${target}`)
            foundThis = true
            if (!showAll) break
          } else if (dir !== '/bin' && dir !== '/usr/bin' && dir !== '/usr/local/bin') {
            const cand = `${dir}/${target}`
            if (vfs.isFile(cand, cwd)) {
              lines.push(vfs.resolve(cand, cwd).virtualPath)
              foundThis = true
              if (!showAll) break
            }
          }
        }
      }
      if (!foundThis) {
        allFound = false
      }
    }
    return new ShellCommandOutput(allFound ? 0 : 1, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
  }

  private async cmdEnv(
    cmd: string,
    args: string[],
    effectiveEnv: Map<string, string>,
    state: PosixShellState,
    vfs: TerminalVirtualFs,
    execCtx: ShellExecutionContext,
    workspace: PythonWorkspaceService
  ): Promise<ShellCommandOutput> {
    if (cmd === 'printenv') {
      if (args.length === 0) {
        const lines: string[] = []
        effectiveEnv.forEach((val: string, key: string) => lines.push(`${key}=${val}`))
        lines.sort()
        return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
      }
      const out: string[] = []
      let code = 0
      for (let i = 0; i < args.length; i++) {
        if (effectiveEnv.has(args[i])) {
          out.push(effectiveEnv.get(args[i]) ?? '')
        } else {
          code = 1
        }
      }
      return new ShellCommandOutput(code, out.length > 0 ? `${out.join('\n')}\n` : '', '')
    }

    const modified = new Map<string, string>()
    effectiveEnv.forEach((v: string, k: string) => modified.set(k, v))
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-i' || a === '--ignore-environment') {
        modified.clear()
        i++
        continue
      }
      if ((a === '-u' || a === '--unset') && i + 1 < args.length) {
        modified.delete(args[i + 1])
        i += 2
        continue
      }
      if (a === '--') {
        i++
        break
      }
      const eq = a.indexOf('=')
      if (eq > 0 && /^[A-Za-z_][A-Za-z0-9_]*$/.test(a.substring(0, eq))) {
        modified.set(a.substring(0, eq), a.substring(eq + 1))
        i++
        continue
      }
      break
    }
    if (i < args.length) {
      return await this.dispatchExternalCommand(args.slice(i), '', state, modified, vfs, execCtx, workspace)
    }
    const lines: string[] = []
    modified.forEach((value: string, key: string) => lines.push(`${key}=${value}`))
    lines.sort()
    return new ShellCommandOutput(0, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
  }

  private cmdEcho(args: string[]): ShellCommandOutput {
    let newline = true
    let interpretEscapes = false
    let start = 0
    while (start < args.length && args[start].startsWith('-') && args[start].length > 1) {
      const flag = args[start].substring(1)
      if (/^[neE]+$/.test(flag)) {
        if (flag.includes('n')) newline = false
        if (flag.includes('e')) interpretEscapes = true
        if (flag.includes('E')) interpretEscapes = false
        start++
      } else {
        break
      }
    }
    let body = args.slice(start).join(' ')
    if (interpretEscapes) {
      const cIdx = body.indexOf('\\c')
      if (cIdx >= 0) {
        body = body.substring(0, cIdx)
        newline = false
      }
      body = decodeShellAnsiC(body)
    }
    return new ShellCommandOutput(0, newline ? `${body}\n` : body, '')
  }

  private cmdPrintf(args: string[]): ShellCommandOutput {
    if (args.length === 0) {
      return new ShellCommandOutput(0, '', '')
    }
    let startIdx = 0
    if (args[0] === '--') startIdx = 1
    if (startIdx >= args.length) return new ShellCommandOutput(0, '', '')
    const fmt = decodeShellAnsiC(args[startIdx])
    const values = args.slice(startIdx + 1)
    let valIdx = 0
    let out = ''

    const renderOnce = (): number => {
      let consumedSpecs = 0
      let p = 0
      while (p < fmt.length) {
        if (fmt.charAt(p) !== '%') {
          out += fmt.charAt(p)
          p++
          continue
        }
        if (p + 1 < fmt.length && fmt.charAt(p + 1) === '%') {
          out += '%'
          p += 2
          continue
        }
        p++
        let leftAlign = false
        let zeroPad = false
        let plusSign = false
        while (p < fmt.length && '-+0 #'.includes(fmt.charAt(p))) {
          if (fmt.charAt(p) === '-') leftAlign = true
          if (fmt.charAt(p) === '0') zeroPad = true
          if (fmt.charAt(p) === '+') plusSign = true
          p++
        }
        let widthStr = ''
        while (p < fmt.length && fmt.charAt(p) >= '0' && fmt.charAt(p) <= '9') {
          widthStr += fmt.charAt(p)
          p++
        }
        let prec = -1
        if (p < fmt.length && fmt.charAt(p) === '.') {
          p++
          let precStr = ''
          while (p < fmt.length && fmt.charAt(p) >= '0' && fmt.charAt(p) <= '9') {
            precStr += fmt.charAt(p)
            p++
          }
          prec = precStr !== '' ? Number.parseInt(precStr, 10) : 0
        }
        const spec = p < fmt.length ? fmt.charAt(p++) : 's'
        consumedSpecs++
        const rawArg = valIdx < values.length ? values[valIdx++] : ''
        let piece = ''
        if (spec === 's' || spec === 'b' || spec === 'q') {
          piece = spec === 'b' ? decodeShellAnsiC(rawArg) :
            (spec === 'q' ? `'${rawArg.replace(/'/g, `'\\''`)}'` : rawArg)
          if (prec >= 0 && piece.length > prec) {
            piece = piece.substring(0, prec)
          }
        } else if (spec === 'c') {
          piece = rawArg.length > 0 ? rawArg.charAt(0) : ''
        } else if ('diouxX'.includes(spec)) {
          const n = Math.trunc(Number(rawArg) || 0)
          if (spec === 'o') piece = Math.abs(n).toString(8)
          else if (spec === 'x') piece = Math.abs(n).toString(16)
          else if (spec === 'X') piece = Math.abs(n).toString(16).toUpperCase()
          else if (spec === 'u') piece = `${n >>> 0}`
          else piece = n >= 0 && plusSign ? `+${n}` : `${n}`
        } else if ('feEgG'.includes(spec)) {
          const f = Number.parseFloat(rawArg) || 0
          const digits = prec >= 0 ? prec : 6
          if (spec === 'e' || spec === 'E') {
            piece = f.toExponential(digits)
            if (spec === 'E') piece = piece.toUpperCase()
          } else if (spec === 'g' || spec === 'G') {
            piece = f.toPrecision(Math.max(1, digits))
            if (spec === 'G') piece = piece.toUpperCase()
          } else {
            piece = f.toFixed(digits)
          }
          if (f >= 0 && plusSign && !piece.startsWith('+')) piece = `+${piece}`
        } else {
          piece = rawArg
        }
        const width = widthStr !== '' ? Number.parseInt(widthStr, 10) : 0
        if (width > piece.length) {
          const padChar = zeroPad && !leftAlign && 'diouxXfeEgG'.includes(spec) ? '0' : ' '
          if (leftAlign) {
            piece = piece.padEnd(width, ' ')
          } else if (padChar === '0' && (piece.startsWith('-') || piece.startsWith('+'))) {
            piece = piece.charAt(0) + piece.substring(1).padStart(width - 1, '0')
          } else {
            piece = piece.padStart(width, padChar)
          }
        }
        out += piece
      }
      return consumedSpecs
    }

    const firstSpecs = renderOnce()
    while (firstSpecs > 0 && valIdx < values.length) {
      renderOnce()
    }
    return new ShellCommandOutput(0, out, '')
  }

  private cmdLs(args: string[], vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    let longFmt = false
    let human = false
    let recursive = false
    let showAll = false
    let showAlmostAll = false
    let dirItself = false
    let sortBySize = false
    let sortByTime = false
    let reverseSort = false
    const targets: string[] = []

    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a.startsWith('-') && a.length > 1 && a !== '--') {
        if (a.includes('l')) longFmt = true
        if (a.includes('h')) human = true
        if (a.includes('R')) recursive = true
        if (a.includes('a')) showAll = true
        if (a.includes('A')) showAlmostAll = true
        if (a.includes('d')) dirItself = true
        if (a.includes('S')) sortBySize = true
        if (a.includes('t')) sortByTime = true
        if (a.includes('r')) reverseSort = true
      } else if (a !== '--') {
        targets.push(a)
      }
    }
    if (targets.length === 0) {
      targets.push('.')
    }

    const outLines: string[] = []
    const errLines: string[] = []
    let exitCode = 0

    const formatSingleEntry = (entry: VirtualFileEntry, displayName: string): string => {
      const suffix = entry.isDirectory && !displayName.endsWith('/') && displayName !== '.' && displayName !== '..'
        ? '/'
        : ''
      if (!longFmt) {
        return `${displayName}${suffix}`
      }
      const modeStr = formatPosixMode(entry.mode, entry.isDirectory)
      const sz = entry.isDirectory
        ? '-'.padStart(9, ' ')
        : (human ? formatHumanBytes(entry.size) : `${entry.size}`).padStart(9, ' ')
      const timeStr = formatLsTimestamp(entry.modifiedAt)
      const note = entry.extraNote !== '' ? `  ${entry.extraNote}` : ''
      return `${modeStr} 1 sandbox sandbox ${sz} ${timeStr} ${displayName}${suffix}${note}`
    }

    const sortEntries = (items: VirtualFileEntry[]): VirtualFileEntry[] => {
      const sorted = items.slice()
      sorted.sort((a: VirtualFileEntry, b: VirtualFileEntry): number => {
        let cmp = 0
        if (sortBySize) {
          cmp = b.size - a.size
        } else if (sortByTime) {
          cmp = b.modifiedAt - a.modifiedAt
        }
        if (cmp === 0) {
          if (a.isDirectory !== b.isDirectory && !sortBySize && !sortByTime) {
            cmp = a.isDirectory ? -1 : 1
          } else {
            cmp = a.name.localeCompare(b.name)
          }
        }
        return reverseSort ? -cmp : cmp
      })
      return sorted
    }

    const renderDirectory = (dirPath: string, header: string): void => {
      if (header !== '') {
        if (outLines.length > 0) outLines.push('')
        outLines.push(`${header}:`)
      }
      const rawChildren = vfs.listDirectory(dirPath, cwd)
      const visible: VirtualFileEntry[] = []
      if (showAll) {
        const selfSt = vfs.stat(dirPath, cwd)
        if (selfSt !== null) {
          const dot = new VirtualFileEntry()
          dot.name = '.'
          dot.isDirectory = true
          dot.mode = selfSt.mode
          dot.modifiedAt = selfSt.modifiedAt
          visible.push(dot)
          const dotDot = new VirtualFileEntry()
          dotDot.name = '..'
          dotDot.isDirectory = true
          dotDot.mode = 0o755
          dotDot.modifiedAt = selfSt.modifiedAt
          visible.push(dotDot)
        }
      }
      const sorted = sortEntries(rawChildren)
      for (let i = 0; i < sorted.length; i++) {
        if (!showAll && !showAlmostAll && sorted[i].name.startsWith('.')) {
          continue
        }
        visible.push(sorted[i])
      }
      for (let i = 0; i < visible.length; i++) {
        outLines.push(formatSingleEntry(visible[i], visible[i].name))
      }
      if (recursive) {
        for (let i = 0; i < sorted.length; i++) {
          if (sorted[i].isDirectory && sorted[i].name !== '.' && sorted[i].name !== '..') {
            if (!showAll && !showAlmostAll && sorted[i].name.startsWith('.')) continue
            renderDirectory(sorted[i].virtualPath, sorted[i].virtualPath)
          }
        }
      }
    }

    for (let t = 0; t < targets.length; t++) {
      const target = targets[t]
      const st = vfs.stat(target, cwd)
      if (st === null) {
        exitCode = 1
        errLines.push(`ls: 无法访问 '${target}': 没有那个文件或目录`)
        continue
      }
      if (st.isDirectory && !dirItself) {
        const showHeader = targets.length > 1 || recursive
        renderDirectory(st.virtualPath, showHeader ? target : '')
      } else {
        const disp = st.space === 'attachments' && st.relativePath !== '' ? st.name : target
        outLines.push(formatSingleEntry(st, disp))
      }
    }

    return new ShellCommandOutput(
      exitCode,
      outLines.length > 0 ? `${outLines.join('\n')}\n` : '',
      errLines.length > 0 ? `${errLines.join('\n')}\n` : ''
    )
  }

  private cmdTree(args: string[], vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    let maxDepth = 8
    let showHidden = false
    let dirsOnly = false
    let targetRaw = '.'
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-L' && i + 1 < args.length) {
        const parsed = Number.parseInt(args[i + 1], 10)
        if (!Number.isNaN(parsed) && parsed > 0) maxDepth = parsed
        i += 2
        continue
      }
      if (a === '-a') {
        showHidden = true
        i++
        continue
      }
      if (a === '-d') {
        dirsOnly = true
        i++
        continue
      }
      if (!a.startsWith('-')) {
        targetRaw = a
      }
      i++
    }

    const st = vfs.stat(targetRaw, cwd)
    if (st === null) {
      return new ShellCommandOutput(1, '', `tree: '${targetRaw}': 没有那个文件或目录\n`)
    }
    if (!st.isDirectory) {
      return new ShellCommandOutput(0, `${targetRaw}\n\n0 directories, 1 file\n`, '')
    }

    const lines: string[] = [targetRaw]
    let dirCount = 0
    let fileCount = 0

    const walk = (dirVPath: string, indent: string, depth: number): void => {
      if (depth > maxDepth) return
      const children = vfs.listDirectory(dirVPath, cwd).filter((item: VirtualFileEntry): boolean => {
        if (!showHidden && item.name.startsWith('.')) return false
        if (dirsOnly && !item.isDirectory) return false
        return true
      })
      for (let idx = 0; idx < children.length; idx++) {
        const child = children[idx]
        const isLast = idx === children.length - 1
        if (child.isDirectory) {
          lines.push(`${indent}${isLast ? '└── ' : '├── '}${child.name}/`)
          dirCount++
          walk(child.virtualPath, `${indent}${isLast ? '    ' : '│   '}`, depth + 1)
        } else {
          lines.push(`${indent}${isLast ? '└── ' : '├── '}${child.name} (${formatHumanBytes(child.size)})`)
          fileCount++
        }
      }
    }

    walk(st.virtualPath, '', 1)
    lines.push(dirsOnly ? `\n${dirCount} directories` : `\n${dirCount} directories, ${fileCount} files`)
    return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
  }

  private cmdMkdir(args: string[], vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    let parents = false
    let modeSpec = ''
    const targets: string[] = []
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-p' || a === '--parents') {
        parents = true
        i++
        continue
      }
      if ((a === '-m' || a === '--mode') && i + 1 < args.length) {
        modeSpec = args[i + 1]
        i += 2
        continue
      }
      if (a.startsWith('-') && a.length > 1 && a !== '--') {
        if (a.includes('p')) parents = true
        i++
        continue
      }
      if (a !== '--') targets.push(a)
      i++
    }
    if (targets.length === 0) {
      return new ShellCommandOutput(1, '', 'mkdir: 缺少目录操作数\n')
    }
    for (let t = 0; t < targets.length; t++) {
      try {
        vfs.mkdir(targets[t], cwd, parents)
        if (modeSpec !== '') {
          vfs.chmod(targets[t], cwd, modeSpec, false)
        }
      } catch (err) {
        return new ShellCommandOutput(1, '', `mkdir: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new ShellCommandOutput(0, '', '')
  }

  private cmdTouch(args: string[], vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    let noCreate = false
    const targets: string[] = []
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if ((a === '-t' || a === '-d' || a === '-r') && i + 1 < args.length) {
        i += 2
        continue
      }
      if (a.startsWith('-') && a !== '--') {
        if (a.includes('c')) noCreate = true
        i++
        continue
      }
      if (a !== '--') targets.push(a)
      i++
    }
    if (targets.length === 0) {
      return new ShellCommandOutput(1, '', 'touch: 缺少文件操作数\n')
    }
    for (let t = 0; t < targets.length; t++) {
      try {
        const st = vfs.stat(targets[t], cwd)
        if (st !== null) {
          if (!st.isDirectory) {
            const bytes = vfs.readBytes(targets[t], cwd)
            vfs.writeBytes(targets[t], cwd, bytes)
          }
        } else if (!noCreate) {
          vfs.writeText(targets[t], cwd, '', false)
        }
      } catch (err) {
        return new ShellCommandOutput(1, '', `touch: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new ShellCommandOutput(0, '', '')
  }

  private cmdRm(args: string[], vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    let recursive = false
    let force = false
    const targets: string[] = []
    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a.startsWith('-') && a.length > 1 && a !== '--') {
        if (a.includes('r') || a.includes('R') || a.includes('d')) recursive = true
        if (a.includes('f')) force = true
      } else if (a !== '--') {
        targets.push(a)
      }
    }
    if (targets.length === 0) {
      return force ? new ShellCommandOutput(0, '', '') : new ShellCommandOutput(1, '', 'rm: 缺少操作数\n')
    }
    for (let i = 0; i < targets.length; i++) {
      try {
        vfs.remove(targets[i], cwd, recursive, force)
      } catch (err) {
        const msg = err instanceof Error ? err.message : `${err}`
        if (!force || msg.includes('只读')) {
          return new ShellCommandOutput(1, '', `rm: ${msg}\n`)
        }
      }
    }
    return new ShellCommandOutput(0, '', '')
  }

  private cmdCp(args: string[], vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    let recursive = false
    const positional: string[] = []
    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a.startsWith('-') && a.length > 1 && a !== '--') {
        if (a.includes('r') || a.includes('R') || a.includes('a')) recursive = true
      } else if (a !== '--') {
        positional.push(a)
      }
    }
    if (positional.length < 2) {
      return new ShellCommandOutput(1, '', 'cp: 需要源路径与目标路径\n')
    }
    const dstRaw = positional[positional.length - 1]
    const sources = positional.slice(0, positional.length - 1)

    try {
      const dstResolved = vfs.resolve(dstRaw, cwd)
      if (dstResolved.space === 'attachments') {
        return new ShellCommandOutput(1, '', `cp: 目标 '${dstRaw}' 位于只读目录 ${VIRTUAL_ATTACHMENTS_ROOT}\n`)
      }
      const dstStat = vfs.stat(dstRaw, cwd)
      const dstIsDir = (dstStat !== null && dstStat.isDirectory) || dstRaw.endsWith('/') || dstRaw === '.' || dstRaw === '..'
      if (sources.length > 1 && !dstIsDir) {
        return new ShellCommandOutput(1, '', `cp: 目标 '${dstRaw}' 不是目录\n`)
      }

      const copyTree = (srcVPath: string, dstVPath: string): void => {
        const st = vfs.stat(srcVPath, cwd)
        if (st === null) {
          throw new Error(`无法获取 '${srcVPath}' 的状态: 没有那个文件或目录`)
        }
        if (!st.isDirectory) {
          const bytes = vfs.readBytes(srcVPath, cwd)
          vfs.writeBytes(dstVPath, cwd, bytes)
          if (vfs.fileModes.has(st.virtualPath)) {
            const dstRes = vfs.resolve(dstVPath, cwd)
            if (dstRes.space === 'workspace' || dstRes.space === 'tmp') {
              vfs.fileModes.set(dstRes.virtualPath, st.mode)
            }
          }
          return
        }
        if (!recursive) {
          throw new Error(`略过目录 '${srcVPath}'（需使用 -r）`)
        }
        const dstCheck = vfs.resolve(dstVPath, cwd)
        if (dstCheck.space === 'workspace' || dstCheck.space === 'tmp') {
          vfs.mkdir(dstVPath, cwd, true)
        }
        const children = vfs.listDirectory(srcVPath, cwd)
        for (let c = 0; c < children.length; c++) {
          const child = children[c]
          copyTree(child.virtualPath, `${dstVPath.replace(/\/+$/, '')}/${child.name}`)
        }
      }

      for (let s = 0; s < sources.length; s++) {
        const srcRaw = sources[s]
        const srcResolved = vfs.resolve(srcRaw, cwd)
        if (srcResolved.space === 'attachments' && srcResolved.relativePath !== '') {
          const att = resolveSessionVirtualAttachment(vfs.sessionId, srcResolved.relativePath)
          if (att === null) {
            return new ShellCommandOutput(
              1,
              '',
              `cp: 未找到输入附件 '${srcRaw}'（可执行 ls -la ${VIRTUAL_ATTACHMENTS_ROOT} 查看可用附件）\n`
            )
          }
          const bytes = vfs.readAttachmentBytes(att)
          const baseName = sources.length > 1 ? att.virtualName : att.sanitizedWorkspaceName
          const targetPath = dstIsDir ? `${dstResolved.virtualPath.replace(/\/+$/, '')}/${baseName}` : dstResolved.virtualPath
          vfs.writeBytes(targetPath, cwd, bytes)
          continue
        }
        const srcStat = vfs.stat(srcRaw, cwd)
        if (srcStat === null) {
          return new ShellCommandOutput(1, '', `cp: 无法访问 '${srcRaw}': 没有那个文件或目录\n`)
        }
        const baseName = srcStat.name === '/' ? 'root' : srcStat.name
        const finalDst = dstIsDir
          ? (srcStat.space === 'attachments' && srcStat.relativePath === ''
            ? dstResolved.virtualPath
            : `${dstResolved.virtualPath.replace(/\/+$/, '')}/${baseName}`)
          : dstResolved.virtualPath
        copyTree(srcStat.virtualPath, finalDst)
      }
      return new ShellCommandOutput(0, '', '')
    } catch (err) {
      return new ShellCommandOutput(1, '', `cp: ${err instanceof Error ? err.message : `${err}`}\n`)
    }
  }

  private cmdMv(args: string[], vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    const positional: string[] = []
    for (let i = 0; i < args.length; i++) {
      if (!args[i].startsWith('-') || args[i] === '--') {
        if (args[i] !== '--') positional.push(args[i])
      }
    }
    if (positional.length < 2) {
      return new ShellCommandOutput(1, '', 'mv: 需要源路径与目标路径\n')
    }
    for (let i = 0; i < positional.length - 1; i++) {
      try {
        const src = vfs.resolve(positional[i], cwd)
        if (src.space === 'attachments') {
          return new ShellCommandOutput(
            1,
            '',
            `mv: '${positional[i]}' 位于只读输入附件目录 ${VIRTUAL_ATTACHMENTS_ROOT}，请改用 cp 导入工作区\n`
          )
        }
      } catch (_err) {
      }
    }
    const copyRes = this.cmdCp(['-r'].concat(positional), vfs, cwd)
    if (copyRes.exitCode !== 0) {
      return new ShellCommandOutput(copyRes.exitCode, copyRes.stdout, copyRes.stderr.replace(/^cp:/, 'mv:'))
    }
    const sources = positional.slice(0, positional.length - 1)
    return this.cmdRm(['-rf'].concat(sources), vfs, cwd)
  }

  private cmdAttachments(
    invokedAs: string,
    args: string[],
    vfs: TerminalVirtualFs,
    cwd: string
  ): ShellCommandOutput {
    const sub = invokedAs === 'import-attachment'
      ? 'import'
      : (args.length > 0 && !args[0].startsWith('-') ? args[0].toLowerCase() : 'list')
    const rest = invokedAs === 'import-attachment'
      ? args
      : (args.length > 0 && !args[0].startsWith('-') ? args.slice(1) : args)

    const entries = listSessionVirtualAttachments(vfs.sessionId)
    if (sub === 'list' || sub === 'ls') {
      if (entries.length === 0) {
        return new ShellCommandOutput(0, '当前会话没有已登记的输入附件。\n', '')
      }
      const lines: string[] = [`当前会话输入附件（共 ${entries.length} 个，挂载于 ${VIRTUAL_ATTACHMENTS_ROOT}）：`]
      for (let i = 0; i < entries.length; i++) {
        const e = entries[i]
        const mime = e.attachment.mimeType !== '' ? e.attachment.mimeType : getWorkspaceMimeType(e.sanitizedWorkspaceName)
        lines.push(`  - ${VIRTUAL_ATTACHMENTS_ROOT}/${e.virtualName}  (attachmentId: ${e.attachment.attachmentId}, ${mime}, ${formatHumanBytes(e.attachment.size)})`)
      }
      lines.push(`提示: 执行 cp "${VIRTUAL_ATTACHMENTS_ROOT}/<文件名>" ${VIRTUAL_WORKSPACE_ROOT}/ 或 attachments import <文件名|attachmentId|--all> [目标路径] 即可导入工作区。`)
      return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
    }

    if (sub === 'import' || sub === 'cp' || sub === 'add') {
      if (vfs.sessionId === '') {
        return new ShellCommandOutput(1, '', 'attachments import: 当前没有活动会话工作区\n')
      }
      let importAll = false
      const positional: string[] = []
      for (let i = 0; i < rest.length; i++) {
        if (rest[i] === '--all' || rest[i] === '-a') importAll = true
        else if (!rest[i].startsWith('-')) positional.push(rest[i])
      }
      if (importAll) {
        if (entries.length === 0) {
          return new ShellCommandOutput(1, '', 'attachments import: 当前会话没有可导入的输入附件\n')
        }
        const dstRaw = positional.length > 0 ? positional[0] : VIRTUAL_WORKSPACE_ROOT
        try {
          const dst = vfs.resolve(dstRaw, cwd)
          if (dst.space !== 'workspace' && dst.space !== 'tmp') {
            return new ShellCommandOutput(1, '', `attachments import: 目标路径必须位于 ${VIRTUAL_WORKSPACE_ROOT} 或 ${VIRTUAL_TMP_ROOT}\n`)
          }
          const importedLines: string[] = []
          for (let i = 0; i < entries.length; i++) {
            const entry = entries[i]
            const bytes = vfs.readAttachmentBytes(entry)
            const targetVPath = `${dst.virtualPath.replace(/\/+$/, '')}/${entry.virtualName}`
            vfs.writeBytes(targetVPath, cwd, bytes)
            importedLines.push(`[attachments] 已导入 ${VIRTUAL_ATTACHMENTS_ROOT}/${entry.virtualName} -> ${targetVPath} (${formatHumanBytes(bytes.byteLength)})`)
          }
          return new ShellCommandOutput(0, `${importedLines.join('\n')}\n`, '')
        } catch (err) {
          return new ShellCommandOutput(1, '', `attachments import: ${err instanceof Error ? err.message : `${err}`}\n`)
        }
      }

      if (positional.length === 0) {
        return new ShellCommandOutput(1, '', '用法: attachments [list | import <文件名|attachmentId|--all> [目标路径]]\n')
      }
      let selector = positional[0]
      if (selector.startsWith(`${VIRTUAL_ATTACHMENTS_ROOT}/`)) {
        selector = selector.substring(VIRTUAL_ATTACHMENTS_ROOT.length + 1)
      }
      const entry = resolveSessionVirtualAttachment(vfs.sessionId, selector)
      if (entry === null) {
        return new ShellCommandOutput(1, '', `attachments import: 未找到输入附件 '${positional[0]}'（执行 attachments list 查看可用附件）\n`)
      }
      try {
        const bytes = vfs.readAttachmentBytes(entry)
        const dstRaw = positional.length >= 2 ? positional[1] : (cwd.startsWith(VIRTUAL_WORKSPACE_ROOT) ? '.' : VIRTUAL_WORKSPACE_ROOT)
        const dst = vfs.resolve(dstRaw, cwd)
        if (dst.space !== 'workspace' && dst.space !== 'tmp') {
          return new ShellCommandOutput(1, '', `attachments import: 目标路径必须位于 ${VIRTUAL_WORKSPACE_ROOT} 或 ${VIRTUAL_TMP_ROOT}\n`)
        }
        const dstIsDir = vfs.isDirectory(dstRaw, cwd) || dstRaw.endsWith('/') || dstRaw === '.'
        const targetVPath = dstIsDir
          ? `${dst.virtualPath.replace(/\/+$/, '')}/${entry.sanitizedWorkspaceName}`
          : dst.virtualPath
        vfs.writeBytes(targetVPath, cwd, bytes)
        return new ShellCommandOutput(
          0,
          `[attachments] 已导入 ${VIRTUAL_ATTACHMENTS_ROOT}/${entry.virtualName} -> ${targetVPath} (${formatHumanBytes(bytes.byteLength)})\n`,
          ''
        )
      } catch (err) {
        return new ShellCommandOutput(1, '', `attachments import: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }

    return new ShellCommandOutput(1, '', `attachments: 未知子命令 '${sub}'（支持: list, import）\n`)
  }

  // ---- Multimodal View / OCR / PDF Inspection ----

  private maybeAttachNativeMultimodal(
    relPath: string,
    bytes: Uint8Array,
    ctx: ShellExecutionContext,
    workspace: PythonWorkspaceService,
    overrideRegistered?: RegisteredDocumentAttachment,
    isWorkspaceDiskFile: boolean = true
  ): string {
    const mime = overrideRegistered !== undefined && overrideRegistered.mimeType !== ''
      ? overrideRegistered.mimeType
      : getWorkspaceMimeType(relPath)
    if (ctx.toolContext === undefined ||
      !canOfferNativeFileInput(ctx.toolContext, relPath, mime, bytes.byteLength)) {
      return ''
    }
    let id = ''
    let diskPath = ''
    if (overrideRegistered !== undefined) {
      id = overrideRegistered.attachmentId
      diskPath = overrideRegistered.filePath
    } else if (isWorkspaceDiskFile && ctx.sessionId !== '' && workspace.isReady()) {
      let modifiedAt = 0
      const list = workspace.listFiles(ctx.sessionId)
      for (let i = 0; i < list.length; i++) {
        if (list[i].path === relPath) {
          modifiedAt = list[i].modifiedAt
          break
        }
      }
      id = `workspace:${relPath}:${modifiedAt}`
      try {
        diskPath = workspace.getFilePath(ctx.sessionId, relPath)
      } catch (_e) {
        diskPath = ''
      }
    } else {
      id = `tmp:${relPath}:${Date.now()}`
    }
    const accepted = pushNativeFileInput(
      ctx.toolContext,
      id,
      relPath,
      mime,
      bytes.byteLength,
      encodeWorkspaceBytes(bytes),
      diskPath
    )
    if (accepted) {
      ctx.nativeInputAttached = true
      return '；原文件已随本轮作为原生多模态输入附上，可直接查看无需转文本'
    }
    return ''
  }

  private buildRegisteredVirtualAttachment(
    relPath: string,
    bytes: Uint8Array,
    ctx: ShellExecutionContext,
    workspace: PythonWorkspaceService,
    isWorkspaceDiskFile: boolean
  ): RegisteredDocumentAttachment {
    const mime = getWorkspaceMimeType(relPath)
    let modifiedAt = Date.now()
    let filePath = ''
    if (isWorkspaceDiskFile && ctx.sessionId !== '' && workspace.isReady()) {
      const list = workspace.listFiles(ctx.sessionId)
      for (let i = 0; i < list.length; i++) {
        if (list[i].path === relPath) {
          modifiedAt = list[i].modifiedAt
          break
        }
      }
      try {
        filePath = workspace.getFilePath(ctx.sessionId, relPath)
      } catch (_e) {
        filePath = ''
      }
    }
    const attachment = new MessageAttachment(
      `workspace:${relPath}:${modifiedAt}`,
      mime.startsWith('image/') ? AttachmentType.IMAGE : AttachmentType.FILE,
      relPath,
      filePath,
      mime,
      bytes.byteLength
    )
    if (filePath === '') {
      attachment.base64Data = encodeWorkspaceBytes(bytes)
    }
    return new RegisteredDocumentAttachment(ctx.sessionId, attachment)
  }

  private isRichMediaOrOfficeFile(relPath: string, mime: string): boolean {
    const lower = relPath.toLowerCase()
    if (mime.startsWith('image/') && mime !== 'image/svg+xml') {
      return true
    }
    if (mime === 'application/pdf') {
      return true
    }
    return lower.endsWith('.docx') || lower.endsWith('.xlsx')
  }

  private async inspectWorkspaceRichFile(
    relPath: string,
    displayLabel: string,
    bytes: Uint8Array,
    opts: WorkspaceRichViewOptions,
    ctx: ShellExecutionContext,
    workspace: PythonWorkspaceService,
    overrideRegistered?: RegisteredDocumentAttachment,
    isWorkspaceDiskFile: boolean = true
  ): Promise<ShellCommandOutput> {
    const mime = overrideRegistered !== undefined &&
      overrideRegistered.mimeType.trim() !== '' &&
      overrideRegistered.mimeType.trim().toLowerCase() !== 'application/octet-stream'
      ? overrideRegistered.mimeType.trim().toLowerCase()
      : getWorkspaceMimeType(relPath)
    const lower = relPath.toLowerCase()
    const resolveRegistered = (): RegisteredDocumentAttachment => {
      return overrideRegistered !== undefined
        ? overrideRegistered
        : this.buildRegisteredVirtualAttachment(relPath, bytes, ctx, workspace, isWorkspaceDiskFile)
    }

    if (mime.startsWith('image/') && mime !== 'image/svg+xml') {
      if (!opts.forceText && !opts.forceOcr) {
        const mmHint = this.maybeAttachNativeMultimodal(
          relPath,
          bytes,
          ctx,
          workspace,
          overrideRegistered,
          isWorkspaceDiskFile
        )
        if (mmHint !== '') {
          return new ShellCommandOutput(
            0,
            `[view] ${displayLabel} (${mime}, ${formatHumanBytes(bytes.byteLength)}): 原始图片已随本轮结果作为原生视觉输入附上 (nativeInput=true)，请直接查看图片内容作答，无需再调用外部视觉或图片工具。\n`,
            ''
          )
        }
        const registered = resolveRegistered()
        if (await getModLensVisionService().isConfigured()) {
          const modLensJson = await getModLensVisionService().analyzeAttachment(registered, opts.prompt)
          try {
            const parsed = JSON.parse(modLensJson) as Record<string, Object>
            if (parsed['ok'] === true) {
              return new ShellCommandOutput(0, `[view · 视觉分析] ${displayLabel}:\n${modLensJson}\n`, '')
            }
          } catch (_err) {
          }
        }
        const ocrRes = await getImageTextRecognitionService().recognizeAttachment(registered, opts.maxChars)
        if (ocrRes.ok && ocrRes.text.trim() !== '') {
          const truncNote = ocrRes.truncated ? `\n... [OCR 文本已截断至 ${opts.maxChars} 字符]` : ''
          return new ShellCommandOutput(
            0,
            `[view · 本地 OCR] ${displayLabel} (${mime}, ${formatHumanBytes(bytes.byteLength)}):\n${ocrRes.text}${truncNote}\n`,
            ''
          )
        }
        return new ShellCommandOutput(
          0,
          `[view] ${displayLabel} (${mime}, ${formatHumanBytes(bytes.byteLength)}): ${ocrRes.message}\n`,
          ''
        )
      }
      const registered = resolveRegistered()
      const ocrRes = await getImageTextRecognitionService().recognizeAttachment(registered, opts.maxChars)
      if (ocrRes.ok && ocrRes.text.trim() !== '') {
        const truncNote = ocrRes.truncated ? `\n... [OCR 文本已截断至 ${opts.maxChars} 字符]` : ''
        return new ShellCommandOutput(0, `${ocrRes.text}${truncNote}\n`, '')
      }
      return new ShellCommandOutput(0, `[${displayLabel}: ${ocrRes.message}]\n`, '')
    }

    if (mime === 'application/pdf') {
      const registered = resolveRegistered()
      const wantPageImages = opts.asImages || opts.pageSpec !== ''
      if (wantPageImages) {
        const clampedMaxPages = Math.min(8, Math.max(1, opts.maxPages))
        const useNativeVision = !opts.forceText && !opts.forceOcr &&
          canOfferNativeFileInput(ctx.toolContext, 'page.jpg', 'image/jpeg', 0)
        const render = await getPdfTextExtractionService()
          .renderPages(registered, opts.pageSpec, clampedMaxPages, !useNativeVision)
        if (!render.ok) {
          return new ShellCommandOutput(1, '', `view: ${displayLabel}: ${render.message}\n`)
        }
        const renderedNums: number[] = []
        const pageTexts: string[] = []
        let attachedAny = false
        for (let i = 0; i < render.pages.length; i++) {
          const pageImage = render.pages[i]
          renderedNums.push(pageImage.pageNumber)
          if (useNativeVision && ctx.toolContext !== undefined) {
            const ok = pushNativeFileInput(
              ctx.toolContext,
              `pdfpage:${registered.attachmentId}:${pageImage.pageNumber}`,
              `${relPath} 第 ${pageImage.pageNumber} 页`,
              pageImage.mimeType,
              0,
              pageImage.base64Data,
              '',
              pageImage.width,
              pageImage.height
            )
            if (ok) {
              attachedAny = true
              ctx.nativeInputAttached = true
            }
          } else if (pageImage.text.trim() !== '') {
            pageTexts.push(`[第 ${pageImage.pageNumber} 页]\n${pageImage.text}`)
          }
        }
        if (attachedAny) {
          return new ShellCommandOutput(
            0,
            `[view · PDF 页面图] ${displayLabel}: 共 ${render.pageCount} 页，已渲染第 [${renderedNums.join(', ')}] 页并作为本轮原生图片输入附上 (nativeInput=true)，可直接查看版面、图表、表格与公式，无需调用外部 PDF 或视觉工具。\n`,
            ''
          )
        }
        const body = pageTexts.length > 0 ? pageTexts.join('\n\n') : '[未识别到页面文字]'
        return new ShellCommandOutput(
          0,
          `[view · PDF 页面 OCR] ${displayLabel} (共 ${render.pageCount} 页，第 [${renderedNums.join(', ')}] 页):\n${body}\n`,
          ''
        )
      }

      if (!opts.forceText && !opts.forceOcr) {
        const mmHint = this.maybeAttachNativeMultimodal(
          relPath,
          bytes,
          ctx,
          workspace,
          overrideRegistered,
          isWorkspaceDiskFile
        )
        if (mmHint !== '') {
          return new ShellCommandOutput(
            0,
            `[view] ${displayLabel} (application/pdf, ${formatHumanBytes(bytes.byteLength)}): 原始 PDF 已随本轮结果作为原生文档输入附上 (nativeInput=true)，可直接阅读作答；如需逐页查看版面或图表细节，可执行 view --pages 1-4 ${displayLabel}。\n`,
            ''
          )
        }
      }

      const pdfService = getPdfTextExtractionService()
      let pdfRes = await pdfService.extractAttachment(registered, opts.maxChars, opts.forceOcr)
      if (!opts.forceOcr && !pdfRes.ok && pdfRes.fileName !== '') {
        pdfRes = await pdfService.extractAttachment(registered, opts.maxChars, true)
      }
      const canSeePageImages = canOfferNativeFileInput(ctx.toolContext, 'page.jpg', 'image/jpeg', 0)
      const visionTip = (!opts.forceText && canSeePageImages)
        ? `\n[提示: 如需查看该 PDF 的版面、图表或公式视觉效果，可执行 view --pages 1-4 ${displayLabel}]`
        : ''
      if (pdfRes.ok && pdfRes.text.trim() !== '') {
        const truncNote = pdfRes.truncated ? `\n... [PDF 文本已截断至 ${opts.maxChars} 字符]` : ''
        return new ShellCommandOutput(0, `${pdfRes.text}${truncNote}${visionTip}\n`, '')
      }
      return new ShellCommandOutput(1, '', `view: ${displayLabel}: ${pdfRes.message}${visionTip}\n`)
    }

    if (lower.endsWith('.docx') || lower.endsWith('.xlsx')) {
      const ext = lower.endsWith('.xlsx') ? '.xlsx' : '.docx'
      if (!opts.forceText && !opts.forceOcr) {
        const mmHint = this.maybeAttachNativeMultimodal(
          relPath,
          bytes,
          ctx,
          workspace,
          overrideRegistered,
          isWorkspaceDiskFile
        )
        if (mmHint !== '') {
          return new ShellCommandOutput(
            0,
            `[view] ${displayLabel} (${mime}, ${formatHumanBytes(bytes.byteLength)}): 原始文档已随本轮结果作为原生文档输入附上 (nativeInput=true)，可直接阅读。\n`,
            ''
          )
        }
      }
      const registered = resolveRegistered()
      const officeRes = await getOfficeDocumentTextExtractionService()
        .extractAttachment(registered, ext, opts.maxChars)
      if (officeRes.ok) {
        const truncNote = officeRes.truncated ? `\n... [文档文本已截断至 ${opts.maxChars} 字符]` : ''
        return new ShellCommandOutput(0, `${officeRes.text}${truncNote}\n`, '')
      }
      return new ShellCommandOutput(1, '', `view: ${displayLabel}: ${officeRes.message}\n`)
    }

    const text = decodeWorkspaceText(bytes, relPath)
    if (text !== undefined) {
      return new ShellCommandOutput(0, text === '' || text.endsWith('\n') ? text : `${text}\n`, '')
    }
    const mmHint = this.maybeAttachNativeMultimodal(
      relPath,
      bytes,
      ctx,
      workspace,
      overrideRegistered,
      isWorkspaceDiskFile
    )
    return new ShellCommandOutput(0, `[二进制文件: ${relPath} | ${mime} | ${bytes.byteLength} 字节${mmHint}]\n`, '')
  }

  private async cmdView(
    args: string[],
    vfs: TerminalVirtualFs,
    cwd: string,
    ctx: ShellExecutionContext,
    workspace: PythonWorkspaceService
  ): Promise<ShellCommandOutput> {
    const opts = new WorkspaceRichViewOptions()
    const targets: string[] = []
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if ((a === '--pages' || a === '--page-range' || a === '-p') && i + 1 < args.length) {
        opts.pageSpec = args[i + 1].trim()
        opts.asImages = true
        i += 2
        continue
      }
      if (a.startsWith('--pages=')) {
        opts.pageSpec = a.substring('--pages='.length).trim()
        opts.asImages = true
        i++
        continue
      }
      if (a === '--images' || a === '--render' || a === '--as-images') {
        opts.asImages = true
        i++
        continue
      }
      if (a === '--max-pages' && i + 1 < args.length) {
        const parsed = Number.parseInt(args[i + 1], 10)
        if (!Number.isNaN(parsed) && parsed > 0) opts.maxPages = parsed
        i += 2
        continue
      }
      if (a.startsWith('--max-pages=')) {
        const parsed = Number.parseInt(a.substring('--max-pages='.length), 10)
        if (!Number.isNaN(parsed) && parsed > 0) opts.maxPages = parsed
        i++
        continue
      }
      if (a === '--text' || a === '--force-text' || a === '--no-native') {
        opts.forceText = true
        i++
        continue
      }
      if (a === '--ocr') {
        opts.forceOcr = true
        i++
        continue
      }
      if ((a === '--max-chars' || a === '-c') && i + 1 < args.length) {
        const parsed = Number.parseInt(args[i + 1], 10)
        if (!Number.isNaN(parsed) && parsed > 0) opts.maxChars = parsed
        i += 2
        continue
      }
      if ((a === '--prompt' || a === '--focus') && i + 1 < args.length) {
        opts.prompt = args[i + 1].trim()
        i += 2
        continue
      }
      if (!a.startsWith('-')) targets.push(a)
      i++
    }

    if (targets.length === 0) {
      return new ShellCommandOutput(
        1,
        '',
        '用法: view [--pages 1-4] [--images] [--text] [--ocr] [--prompt "关注点"] <文件...>\n'
      )
    }

    const outChunks: string[] = []
    const errChunks: string[] = []
    let exitCode = 0
    for (let t = 0; t < targets.length; t++) {
      try {
        const resolved = vfs.resolve(targets[t], cwd)
        let bytes: Uint8Array
        let effectiveRel = resolved.relativePath !== '' ? resolved.relativePath : targets[t]
        let overrideReg: RegisteredDocumentAttachment | undefined = undefined
        const isWsDisk = resolved.space === 'workspace'
        if (resolved.space === 'attachments') {
          if (resolved.relativePath === '') {
            exitCode = 1
            errChunks.push(`view: ${targets[t]}: 请指定具体的输入附件文件名或 attachmentId\n`)
            continue
          }
          const entry: VirtualAttachmentItem | null = resolveSessionVirtualAttachment(vfs.sessionId, resolved.relativePath)
          if (entry === null) {
            exitCode = 1
            errChunks.push(`view: ${targets[t]}: 未找到该输入附件\n`)
            continue
          }
          bytes = vfs.readAttachmentBytes(entry)
          effectiveRel = entry.sanitizedWorkspaceName
          overrideReg = entry.attachment
        } else {
          bytes = vfs.readBytes(targets[t], cwd)
        }
        if (targets.length > 1) {
          outChunks.push(`${t > 0 ? '\n' : ''}==> ${targets[t]} <==\n`)
        }
        const sub = await this.inspectWorkspaceRichFile(
          effectiveRel,
          targets[t],
          bytes,
          opts,
          ctx,
          workspace,
          overrideReg,
          isWsDisk
        )
        if (sub.exitCode !== 0) exitCode = sub.exitCode
        if (sub.stdout !== '') outChunks.push(sub.stdout)
        if (sub.stderr !== '') errChunks.push(sub.stderr)
      } catch (err) {
        exitCode = 1
        errChunks.push(`view: ${targets[t]}: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new ShellCommandOutput(exitCode, outChunks.join(''), errChunks.join(''))
  }

  private async cmdPdfToText(
    args: string[],
    vfs: TerminalVirtualFs,
    cwd: string,
    ctx: ShellExecutionContext,
    workspace: PythonWorkspaceService
  ): Promise<ShellCommandOutput> {
    const opts = new WorkspaceRichViewOptions()
    opts.forceText = true
    const positional: string[] = []
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '--ocr') {
        opts.forceOcr = true
        i++
        continue
      }
      if ((a === '--max-chars' || a === '-l') && i + 1 < args.length) {
        const parsed = Number.parseInt(args[i + 1], 10)
        if (!Number.isNaN(parsed) && parsed > 0) opts.maxChars = parsed
        i += 2
        continue
      }
      if (!a.startsWith('-') || a === '-') positional.push(a)
      i++
    }
    if (positional.length === 0 || positional[0] === '-') {
      return new ShellCommandOutput(1, '', '用法: pdftotext [--ocr] <input.pdf> [output.txt|-]\n')
    }
    try {
      const src = vfs.resolve(positional[0], cwd)
      let bytes: Uint8Array
      let effectiveRel = src.relativePath
      let overrideReg: RegisteredDocumentAttachment | undefined = undefined
      if (src.space === 'attachments' && src.relativePath !== '') {
        const entry = resolveSessionVirtualAttachment(vfs.sessionId, src.relativePath)
        if (entry === null) {
          return new ShellCommandOutput(1, '', `pdftotext: ${positional[0]}: 未找到该输入附件\n`)
        }
        bytes = vfs.readAttachmentBytes(entry)
        effectiveRel = entry.sanitizedWorkspaceName
        overrideReg = entry.attachment
      } else {
        bytes = vfs.readBytes(positional[0], cwd)
      }
      const extracted = await this.inspectWorkspaceRichFile(
        effectiveRel,
        positional[0],
        bytes,
        opts,
        ctx,
        workspace,
        overrideReg,
        src.space === 'workspace'
      )
      if (extracted.exitCode !== 0) {
        return new ShellCommandOutput(extracted.exitCode, extracted.stdout, extracted.stderr.replace(/^view:/, 'pdftotext:'))
      }
      if (positional.length >= 2 && positional[1] !== '-') {
        vfs.writeText(positional[1], cwd, extracted.stdout, false)
        return new ShellCommandOutput(0, '', '')
      }
      return extracted
    } catch (err) {
      return new ShellCommandOutput(1, '', `pdftotext: ${err instanceof Error ? err.message : `${err}`}\n`)
    }
  }

  // ---- Upgraded VFS Text & Stream Coreutils ----

  private async cmdCat(
    args: string[],
    stdinData: string,
    vfs: TerminalVirtualFs,
    cwd: string,
    ctx: ShellExecutionContext,
    workspace: PythonWorkspaceService
  ): Promise<ShellCommandOutput> {
    let numberAll = false
    let numberNonBlank = false
    let squeezeBlank = false
    let showEnds = false
    const files: string[] = []

    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a.startsWith('-') && a.length > 1 && a !== '--') {
        if (a.includes('n')) numberAll = true
        if (a.includes('b')) numberNonBlank = true
        if (a.includes('s')) squeezeBlank = true
        if (a.includes('E') || a.includes('A')) showEnds = true
      } else if (a !== '--') {
        files.push(a)
      }
    }
    if (numberNonBlank) numberAll = false

    let currentLineNum = 1
    const formatText = (content: string): string => {
      if (!numberAll && !numberNonBlank && !squeezeBlank && !showEnds) {
        return content
      }
      if (content === '') return ''
      const hasTrail = content.endsWith('\n')
      const raw = hasTrail ? content.substring(0, content.length - 1) : content
      const lines = raw.split('\n')
      const out: string[] = []
      let prevBlank = false
      for (let i = 0; i < lines.length; i++) {
        const line = lines[i]
        const isBlank = line === ''
        if (squeezeBlank && isBlank && prevBlank) {
          continue
        }
        prevBlank = isBlank
        let rendered = showEnds ? `${line}$` : line
        if (numberAll || (numberNonBlank && !isBlank)) {
          rendered = `${`${currentLineNum++}`.padStart(6, ' ')}\t${rendered}`
        }
        out.push(rendered)
      }
      return out.join('\n') + (hasTrail ? '\n' : '')
    }

    if (files.length === 0) {
      return new ShellCommandOutput(0, formatText(stdinData), '')
    }

    const chunks: string[] = []
    for (let i = 0; i < files.length; i++) {
      if (files[i] === '-') {
        chunks.push(formatText(stdinData))
        continue
      }
      try {
        const st = vfs.stat(files[i], cwd)
        if (st === null) {
          return new ShellCommandOutput(1, chunks.join(''), `cat: ${files[i]}: 没有那个文件或目录\n`)
        }
        if (st.isDirectory) {
          return new ShellCommandOutput(1, chunks.join(''), `cat: ${files[i]}: 是一个目录\n`)
        }
        let overrideReg: RegisteredDocumentAttachment | undefined = undefined
        let effectiveRel = st.relativePath !== '' ? st.relativePath : st.name
        let bytes: Uint8Array
        if (st.space === 'attachments') {
          const entry = resolveSessionVirtualAttachment(vfs.sessionId, st.relativePath)
          if (entry === null) {
            return new ShellCommandOutput(1, chunks.join(''), `cat: ${files[i]}: 未找到该输入附件\n`)
          }
          bytes = vfs.readAttachmentBytes(entry)
          effectiveRel = entry.sanitizedWorkspaceName
          overrideReg = entry.attachment
        } else {
          bytes = vfs.readBytes(files[i], cwd)
        }
        const text = decodeWorkspaceText(bytes, effectiveRel)
        if (text === undefined) {
          const mime = getWorkspaceMimeType(effectiveRel)
          if (this.isRichMediaOrOfficeFile(effectiveRel, mime)) {
            const richOut = await this.inspectWorkspaceRichFile(
              effectiveRel,
              files[i],
              bytes,
              new WorkspaceRichViewOptions(),
              ctx,
              workspace,
              overrideReg,
              st.space === 'workspace'
            )
            if (richOut.stdout !== '') chunks.push(richOut.stdout)
            if (richOut.exitCode !== 0 && richOut.stderr !== '') {
              return new ShellCommandOutput(richOut.exitCode, chunks.join(''), richOut.stderr)
            }
          } else {
            const mmHint = this.maybeAttachNativeMultimodal(
              effectiveRel,
              bytes,
              ctx,
              workspace,
              overrideReg,
              st.space === 'workspace'
            )
            chunks.push(`[二进制文件: ${effectiveRel} | ${mime} | ${bytes.byteLength} 字节${mmHint}]\n`)
          }
        } else {
          chunks.push(formatText(text))
        }
      } catch (err) {
        return new ShellCommandOutput(1, chunks.join(''), `cat: ${files[i]}: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new ShellCommandOutput(0, chunks.join(''), '')
  }

  private cmdTee(args: string[], stdinData: string, vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    let append = false
    const targets: string[] = []
    for (let i = 0; i < args.length; i++) {
      if (args[i] === '-a' || args[i] === '--append') append = true
      else if (args[i] === '-i') continue
      else if (!args[i].startsWith('-')) targets.push(args[i])
    }
    try {
      for (let i = 0; i < targets.length; i++) {
        vfs.writeText(targets[i], cwd, stdinData, append)
      }
      return new ShellCommandOutput(0, stdinData, '')
    } catch (err) {
      return new ShellCommandOutput(1, stdinData, `tee: ${err instanceof Error ? err.message : `${err}`}\n`)
    }
  }

  private cmdHeadTail(
    args: string[],
    stdinData: string,
    isHead: boolean,
    vfs: TerminalVirtualFs,
    cwd: string
  ): ShellCommandOutput {
    let count = 10
    let fromStartPlus = false
    let excludeLastMinus = false
    let byteMode = false
    let quietHeaders = false
    let verboseHeaders = false
    const files: string[] = []
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if ((a === '-n' || a === '--lines') && i + 1 < args.length) {
        const spec = args[i + 1]
        if (!isHead && spec.startsWith('+')) {
          fromStartPlus = true
          count = Math.max(1, Number.parseInt(spec.substring(1), 10) || 1)
        } else if (isHead && spec.startsWith('-')) {
          excludeLastMinus = true
          count = Math.max(0, Number.parseInt(spec.substring(1), 10) || 0)
        } else {
          count = Math.max(0, Math.abs(Number.parseInt(spec, 10) || 0))
        }
        i += 2
        continue
      }
      if ((a === '-c' || a === '--bytes') && i + 1 < args.length) {
        byteMode = true
        count = Math.max(0, Math.abs(Number.parseInt(args[i + 1], 10) || 0))
        i += 2
        continue
      }
      if (/^-[0-9]+$/.test(a)) {
        count = Number.parseInt(a.substring(1), 10)
        i++
        continue
      }
      if (a === '-q' || a === '--quiet' || a === '--silent') {
        quietHeaders = true
        i++
        continue
      }
      if (a === '-v' || a === '--verbose') {
        verboseHeaders = true
        i++
        continue
      }
      if (!a.startsWith('-') || a === '-') {
        files.push(a)
      }
      i++
    }

    const sliceContent = (content: string): string => {
      if (content === '' || (count === 0 && !fromStartPlus && !excludeLastMinus)) return ''
      if (byteMode) {
        return isHead ? content.substring(0, count) : content.substring(Math.max(0, content.length - count))
      }
      const normalized = content.replace(/\r\n/g, '\n')
      const hasTrail = normalized.endsWith('\n')
      const lines = (hasTrail ? normalized.substring(0, normalized.length - 1) : normalized).split('\n')
      let selected: string[]
      if (isHead) {
        selected = excludeLastMinus ? lines.slice(0, Math.max(0, lines.length - count)) : lines.slice(0, count)
      } else {
        selected = fromStartPlus ? lines.slice(Math.max(0, count - 1)) : lines.slice(Math.max(0, lines.length - count))
      }
      return selected.length > 0 ? `${selected.join('\n')}\n` : ''
    }

    if (files.length === 0) {
      return new ShellCommandOutput(0, sliceContent(stdinData), '')
    }

    const out: string[] = []
    const cmdName = isHead ? 'head' : 'tail'
    const showHdr = verboseHeaders || (!quietHeaders && files.length > 1)
    for (let f = 0; f < files.length; f++) {
      try {
        let text: string
        if (files[f] === '-') {
          text = stdinData
        } else if (byteMode) {
          const rawBytes = vfs.readBytes(files[f], cwd, Math.max(4096, count))
          const sliced = isHead
            ? rawBytes.slice(0, count)
            : rawBytes.slice(Math.max(0, rawBytes.byteLength - count))
          const decoded = decodeWorkspaceText(sliced, files[f])
          if (decoded !== undefined) {
            if (showHdr) out.push(`${f > 0 ? '\n' : ''}==> ${files[f]} <==\n`)
            out.push(decoded)
            continue
          }
          let latin = ''
          for (let b = 0; b < sliced.byteLength; b++) latin += String.fromCharCode(sliced[b])
          if (showHdr) out.push(`${f > 0 ? '\n' : ''}==> ${files[f]} <==\n`)
          out.push(latin)
          continue
        } else {
          const maybeText = vfs.tryReadText(files[f], cwd)
          if (maybeText === undefined) {
            return new ShellCommandOutput(1, out.join(''), `${cmdName}: ${files[f]}: 二进制文件无法按行截取\n`)
          }
          text = maybeText
        }
        if (showHdr) {
          out.push(`${f > 0 ? '\n' : ''}==> ${files[f]} <==\n`)
        }
        out.push(sliceContent(text))
      } catch (err) {
        return new ShellCommandOutput(1, out.join(''), `${cmdName}: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new ShellCommandOutput(0, out.join(''), '')
  }

  private cmdWc(args: string[], stdinData: string, vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    let showLines = false
    let showWords = false
    let showBytes = false
    let showChars = false
    let showMaxLine = false
    const files: string[] = []

    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a.startsWith('-') && a.length > 1 && a !== '--') {
        if (a.includes('l')) showLines = true
        if (a.includes('w')) showWords = true
        if (a.includes('c')) showBytes = true
        if (a.includes('m')) showChars = true
        if (a.includes('L')) showMaxLine = true
      } else if (a !== '--') {
        files.push(a)
      }
    }
    if (!showLines && !showWords && !showBytes && !showChars && !showMaxLine) {
      showLines = true
      showWords = true
      showBytes = true
    }

    const activeFlagCount =
      (showLines ? 1 : 0) + (showWords ? 1 : 0) + (showBytes ? 1 : 0) + (showChars ? 1 : 0) + (showMaxLine ? 1 : 0)

    const formatStats = (l: number, w: number, b: number, c: number, maxL: number, label: string): string => {
      const cols: string[] = []
      const pad = (n: number): string => activeFlagCount === 1 && label === '' ? `${n}` : `${n}`.padStart(7, ' ')
      if (showLines) cols.push(pad(l))
      if (showWords) cols.push(pad(w))
      if (showChars) cols.push(pad(c))
      if (showBytes) cols.push(pad(b))
      if (showMaxLine) cols.push(pad(maxL))
      return label !== '' ? `${cols.join(' ')} ${label}` : cols.join(' ').trim()
    }

    const measure = (text: string, byteLen: number): number[] => {
      let lc = 0
      for (let i = 0; i < text.length; i++) {
        if (text.charCodeAt(i) === 10) lc++
      }
      const trimmed = text.trim()
      const wc = trimmed === '' ? 0 : trimmed.split(/\s+/).length
      let maxL = 0
      const splitLines = text.replace(/\r\n/g, '\n').split('\n')
      for (let i = 0; i < splitLines.length; i++) {
        if (splitLines[i].length > maxL) maxL = splitLines[i].length
      }
      return [lc, wc, byteLen, text.length, maxL]
    }

    if (files.length === 0) {
      const bLen = new util.TextEncoder().encodeInto(stdinData).byteLength
      const m = measure(stdinData, bLen)
      return new ShellCommandOutput(0, `${formatStats(m[0], m[1], m[2], m[3], m[4], '')}\n`, '')
    }

    const outLines: string[] = []
    let totL = 0
    let totW = 0
    let totB = 0
    let totC = 0
    let totMax = 0
    for (let i = 0; i < files.length; i++) {
      try {
        const bytes = files[i] === '-'
          ? new util.TextEncoder().encodeInto(stdinData)
          : vfs.readBytes(files[i], cwd)
        const text = files[i] === '-' ? stdinData : (decodeWorkspaceText(bytes, files[i]) ?? '')
        const m = measure(text, bytes.byteLength)
        totL += m[0]
        totW += m[1]
        totB += m[2]
        totC += m[3]
        if (m[4] > totMax) totMax = m[4]
        outLines.push(formatStats(m[0], m[1], m[2], m[3], m[4], files[i]))
      } catch (err) {
        return new ShellCommandOutput(1, '', `wc: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    if (files.length > 1) {
      outLines.push(formatStats(totL, totW, totB, totC, totMax, 'total'))
    }
    return new ShellCommandOutput(0, `${outLines.join('\n')}\n`, '')
  }

  private cmdGrep(
    cmd: string,
    args: string[],
    stdinData: string,
    vfs: TerminalVirtualFs,
    cwd: string
  ): ShellCommandOutput {
    let ignoreCase = false
    let showLineNum = cmd === 'rg'
    let recursive = cmd === 'rg'
    let invert = false
    let countOnly = false
    let filesWithMatch = false
    let filesWithoutMatch = false
    let fixedStrings = cmd === 'fgrep'
    let onlyMatching = false
    let wordRegexp = false
    let lineRegexp = false
    let quiet = false
    let forceNoFilename = false
    let forceWithFilename = false
    let maxCount = 0
    let beforeCtx = 0
    let afterCtx = 0
    const includeGlobs: RegExp[] = []
    const excludeGlobs: RegExp[] = []
    const patterns: string[] = []
    const positional: string[] = []

    let i = 0
    while (i < args.length) {
      const a = args[i]
      if ((a === '-C' || a === '-A' || a === '-B' || a === '-m') && i + 1 < args.length) {
        const n = Math.max(0, Number.parseInt(args[i + 1], 10) || 0)
        if (a === '-C') {
          beforeCtx = n
          afterCtx = n
        } else if (a === '-A') afterCtx = n
        else if (a === '-B') beforeCtx = n
        else maxCount = n
        i += 2
        continue
      }
      if (a === '-e' && i + 1 < args.length) {
        patterns.push(args[i + 1])
        i += 2
        continue
      }
      if (a === '-f' && i + 1 < args.length) {
        try {
          const pText = vfs.readText(args[i + 1], cwd)
          const pLines = pText.replace(/\r\n/g, '\n').split('\n')
          for (let k = 0; k < pLines.length; k++) {
            if (pLines[k] !== '') patterns.push(pLines[k])
          }
        } catch (err) {
          return new ShellCommandOutput(2, '', `${cmd}: ${err instanceof Error ? err.message : `${err}`}\n`)
        }
        i += 2
        continue
      }
      if (a.startsWith('--include=')) {
        includeGlobs.push(globPatternToRegExp(a.substring('--include='.length)))
        i++
        continue
      }
      if (a.startsWith('--exclude=')) {
        excludeGlobs.push(globPatternToRegExp(a.substring('--exclude='.length)))
        i++
        continue
      }
      if ((a === '-g' || a === '--glob') && i + 1 < args.length) {
        const g = args[i + 1]
        if (g.startsWith('!')) excludeGlobs.push(globPatternToRegExp(g.substring(1)))
        else includeGlobs.push(globPatternToRegExp(g))
        i += 2
        continue
      }
      if (a === '--') {
        for (let k = i + 1; k < args.length; k++) positional.push(args[k])
        break
      }
      if (a.startsWith('--')) {
        if (a === '--ignore-case') ignoreCase = true
        else if (a === '--line-number') showLineNum = true
        else if (a === '--recursive') recursive = true
        else if (a === '--invert-match') invert = true
        else if (a === '--count') countOnly = true
        else if (a === '--files-with-matches') filesWithMatch = true
        else if (a === '--files-without-match') filesWithoutMatch = true
        else if (a === '--fixed-strings') fixedStrings = true
        else if (a === '--only-matching') onlyMatching = true
        else if (a === '--word-regexp') wordRegexp = true
        else if (a === '--line-regexp') lineRegexp = true
        else if (a === '--quiet' || a === '--silent') quiet = true
        else if (a === '--no-filename') forceNoFilename = true
        else if (a === '--with-filename') forceWithFilename = true
        i++
        continue
      }
      if (a.startsWith('-') && a.length > 1) {
        for (let c = 1; c < a.length; c++) {
          const ch = a.charAt(c)
          if (ch === 'i') ignoreCase = true
          else if (ch === 'n') showLineNum = true
          else if (ch === 'r' || ch === 'R') recursive = true
          else if (ch === 'v') invert = true
          else if (ch === 'c') countOnly = true
          else if (ch === 'l') filesWithMatch = true
          else if (ch === 'L') filesWithoutMatch = true
          else if (ch === 'F') fixedStrings = true
          else if (ch === 'o') onlyMatching = true
          else if (ch === 'w') wordRegexp = true
          else if (ch === 'x') lineRegexp = true
          else if (ch === 'q' || ch === 's') quiet = ch === 'q' ? true : quiet
          else if (ch === 'h') forceNoFilename = true
          else if (ch === 'H') forceWithFilename = true
        }
        i++
        continue
      }
      positional.push(a)
      i++
    }

    if (patterns.length === 0) {
      if (positional.length === 0) {
        return new ShellCommandOutput(2, '', `${cmd}: 缺少匹配模式\n`)
      }
      patterns.push(positional[0])
      positional.splice(0, 1)
    }

    const compiledParts: string[] = []
    for (let p = 0; p < patterns.length; p++) {
      let src = fixedStrings ? patterns[p].replace(/[.*+?^${}()|[\]\\]/g, '\\$&') : patterns[p]
      if (wordRegexp) src = `\\b(?:${src})\\b`
      if (lineRegexp) src = `^(?:${src})$`
      compiledParts.push(`(?:${src})`)
    }
    const unionSrc = compiledParts.join('|')
    let lineRegex: RegExp
    let globalRegex: RegExp
    try {
      lineRegex = new RegExp(unionSrc, ignoreCase ? 'i' : '')
      globalRegex = new RegExp(unionSrc, ignoreCase ? 'gi' : 'g')
    } catch (_err) {
      const safe = patterns[0].replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
      lineRegex = new RegExp(safe, ignoreCase ? 'i' : '')
      globalRegex = new RegExp(safe, ignoreCase ? 'gi' : 'g')
    }

    const outLines: string[] = []
    let matchedAny = false

    const scanContent = (content: string, displayLabel: string, showFilePrefix: boolean): void => {
      const raw = content.replace(/\r\n/g, '\n')
      if (raw === '') {
        if (filesWithoutMatch && displayLabel !== '') outLines.push(displayLabel)
        if (countOnly) outLines.push(showFilePrefix ? `${displayLabel}:0` : '0')
        return
      }
      const lines = (raw.endsWith('\n') ? raw.substring(0, raw.length - 1) : raw).split('\n')
      const hitIndices: number[] = []
      for (let idx = 0; idx < lines.length; idx++) {
        const hit = lineRegex.test(lines[idx])
        if (invert ? !hit : hit) {
          hitIndices.push(idx)
          if (maxCount > 0 && hitIndices.length >= maxCount) break
        }
      }
      if (hitIndices.length > 0) {
        matchedAny = true
        if (quiet) return
      }
      if (filesWithMatch) {
        if (hitIndices.length > 0 && displayLabel !== '') outLines.push(displayLabel)
        return
      }
      if (filesWithoutMatch) {
        if (hitIndices.length === 0 && displayLabel !== '') outLines.push(displayLabel)
        return
      }
      if (countOnly) {
        outLines.push(showFilePrefix ? `${displayLabel}:${hitIndices.length}` : `${hitIndices.length}`)
        return
      }
      if (onlyMatching && !invert) {
        for (let h = 0; h < hitIndices.length; h++) {
          const ln = hitIndices[h]
          const matches = lines[ln].match(globalRegex)
          if (matches !== null) {
            for (let m = 0; m < matches.length; m++) {
              let prefix = ''
              if (showFilePrefix && displayLabel !== '') prefix += `${displayLabel}:`
              if (showLineNum) prefix += `${ln + 1}:`
              outLines.push(`${prefix}${matches[m]}`)
            }
          }
        }
        return
      }
      const emitted = new Set<number>()
      for (let h = 0; h < hitIndices.length; h++) {
        const center = hitIndices[h]
        const from = Math.max(0, center - beforeCtx)
        const to = Math.min(lines.length - 1, center + afterCtx)
        for (let ln = from; ln <= to; ln++) {
          if (emitted.has(ln)) continue
          emitted.add(ln)
          let prefix = ''
          if (showFilePrefix && displayLabel !== '') prefix += `${displayLabel}:`
          if (showLineNum) prefix += `${ln + 1}:`
          outLines.push(`${prefix}${lines[ln]}`)
        }
      }
    }

    if (positional.length === 0 && !recursive) {
      scanContent(stdinData, '', false)
      if (quiet) return new ShellCommandOutput(matchedAny ? 0 : 1, '', '')
      return new ShellCommandOutput(matchedAny ? 0 : 1, outLines.length > 0 ? `${outLines.join('\n')}\n` : '', '')
    }

    const targets = positional.length > 0 ? positional : ['.']
    class SearchFileTarget {
      vPath: string = ''
      label: string = ''
      constructor(vPath: string, label: string) {
        this.vPath = vPath
        this.label = label
      }
    }
    const collected: SearchFileTarget[] = []

    const passesFileFilter = (fileName: string): boolean => {
      for (let e = 0; e < excludeGlobs.length; e++) {
        if (excludeGlobs[e].test(fileName)) return false
      }
      if (includeGlobs.length > 0) {
        for (let inc = 0; inc < includeGlobs.length; inc++) {
          if (includeGlobs[inc].test(fileName)) return true
        }
        return false
      }
      return true
    }

    const walkDir = (dirVPath: string, labelPrefix: string): void => {
      const children = vfs.listDirectory(dirVPath, cwd)
      for (let c = 0; c < children.length; c++) {
        const child = children[c]
        if (child.name === '.git') continue
        const childLabel = labelPrefix === '' || labelPrefix === '.'
          ? child.name
          : `${labelPrefix.replace(/\/+$/, '')}/${child.name}`
        if (child.isDirectory) {
          walkDir(child.virtualPath, childLabel)
        } else if (passesFileFilter(child.name)) {
          collected.push(new SearchFileTarget(child.virtualPath, childLabel))
        }
      }
    }

    for (let t = 0; t < targets.length; t++) {
      const target = targets[t]
      if (target === '-') {
        collected.push(new SearchFileTarget('-', '(standard input)'))
        continue
      }
      const st = vfs.stat(target, cwd)
      if (st === null) {
        return new ShellCommandOutput(2, '', `${cmd}: ${target}: 没有那个文件或目录\n`)
      }
      if (st.isDirectory) {
        if (!recursive) {
          return new ShellCommandOutput(2, '', `${cmd}: ${target}: 是一个目录\n`)
        }
        walkDir(st.virtualPath, target)
      } else {
        collected.push(new SearchFileTarget(st.virtualPath, target))
      }
    }

    const showFilePrefix = !forceNoFilename && (forceWithFilename || collected.length > 1 || recursive)
    for (let f = 0; f < collected.length; f++) {
      if (quiet && matchedAny) break
      try {
        const text = collected[f].vPath === '-' ? stdinData : vfs.tryReadText(collected[f].vPath, cwd)
        if (text !== undefined) {
          scanContent(text, collected[f].label, showFilePrefix)
        }
      } catch (_err) {
      }
    }

    if (quiet) {
      return new ShellCommandOutput(matchedAny ? 0 : 1, '', '')
    }
    return new ShellCommandOutput(matchedAny ? 0 : 1, outLines.length > 0 ? `${outLines.join('\n')}\n` : '', '')
  }

  private async cmdFind(
    args: string[],
    vfs: TerminalVirtualFs,
    cwd: string,
    subInvoker: SubcommandInvoker
  ): Promise<ShellCommandOutput> {
    const startPaths: string[] = []
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a.startsWith('-') || a === '!' || a === '(') break
      startPaths.push(a)
      i++
    }
    if (startPaths.length === 0) {
      startPaths.push('.')
    }

    class FindPredicate {
      negate: boolean = false
      orWithPrev: boolean = false
      kind: 'name' | 'path' | 'regex' | 'type' | 'size' | 'empty' | 'perm' = 'name'
      regex: RegExp | null = null
      typeVal: string = ''
      sizeOp: '=' | '+' | '-' = '='
      sizeBytes: number = 0
      permMask: number = 0
    }

    let minDepth = 0
    let maxDepth = 64
    let printZero = false
    let deleteAction = false
    let execTemplate: string[] = []
    let execBatch = false
    const preds: FindPredicate[] = []
    let nextNegate = false
    let nextOr = false

    while (i < args.length) {
      const a = args[i]
      if (a === '(' || a === ')') {
        i++
        continue
      }
      if (a === '!' || a === '-not') {
        nextNegate = !nextNegate
        i++
        continue
      }
      if (a === '-o' || a === '-or') {
        nextOr = true
        i++
        continue
      }
      if (a === '-a' || a === '-and' || a === '-print') {
        i++
        continue
      }
      if (a === '-print0') {
        printZero = true
        i++
        continue
      }
      if (a === '-delete') {
        deleteAction = true
        i++
        continue
      }
      if (a === '-maxdepth' && i + 1 < args.length) {
        maxDepth = Math.max(0, Number.parseInt(args[i + 1], 10) || 0)
        i += 2
        continue
      }
      if (a === '-mindepth' && i + 1 < args.length) {
        minDepth = Math.max(0, Number.parseInt(args[i + 1], 10) || 0)
        i += 2
        continue
      }
      if ((a === '-name' || a === '-iname' || a === '-path' || a === '-ipath' || a === '-regex') && i + 1 < args.length) {
        const p = new FindPredicate()
        p.negate = nextNegate
        p.orWithPrev = nextOr
        nextNegate = false
        nextOr = false
        const pat = args[i + 1]
        if (a === '-regex') {
          p.kind = 'regex'
          p.regex = new RegExp(pat)
        } else {
          p.kind = (a === '-path' || a === '-ipath') ? 'path' : 'name'
          const baseRe = globPatternToRegExp(pat)
          p.regex = new RegExp(baseRe.source, (a === '-iname' || a === '-ipath') ? 'i' : '')
        }
        preds.push(p)
        i += 2
        continue
      }
      if (a === '-type' && i + 1 < args.length) {
        const p = new FindPredicate()
        p.negate = nextNegate
        p.orWithPrev = nextOr
        nextNegate = false
        nextOr = false
        p.kind = 'type'
        p.typeVal = args[i + 1]
        preds.push(p)
        i += 2
        continue
      }
      if (a === '-empty') {
        const p = new FindPredicate()
        p.negate = nextNegate
        p.orWithPrev = nextOr
        nextNegate = false
        nextOr = false
        p.kind = 'empty'
        preds.push(p)
        i++
        continue
      }
      if (a === '-perm' && i + 1 < args.length) {
        const p = new FindPredicate()
        p.negate = nextNegate
        p.orWithPrev = nextOr
        nextNegate = false
        nextOr = false
        p.kind = 'perm'
        const rawPerm = args[i + 1].replace(/^[-/]/, '')
        p.permMask = Number.parseInt(rawPerm, 8) || 0
        preds.push(p)
        i += 2
        continue
      }
      if (a === '-size' && i + 1 < args.length) {
        const p = new FindPredicate()
        p.negate = nextNegate
        p.orWithPrev = nextOr
        nextNegate = false
        nextOr = false
        p.kind = 'size'
        let spec = args[i + 1]
        if (spec.startsWith('+') || spec.startsWith('-')) {
          p.sizeOp = spec.charAt(0) as '+' | '-'
          spec = spec.substring(1)
        }
        const m = /^([0-9]+)([bcwkMG]?)$/.exec(spec)
        if (m !== null) {
          const num = Number.parseInt(m[1], 10) || 0
          const u = m[2]
          const mult = u === 'c' ? 1 : u === 'w' ? 2 : u === 'k' ? 1024 :
            u === 'M' ? 1024 * 1024 : u === 'G' ? 1024 * 1024 * 1024 : 512
          p.sizeBytes = num * mult
        }
        preds.push(p)
        i += 2
        continue
      }
      if (a === '-exec' && i + 1 < args.length) {
        i++
        const tpl: string[] = []
        while (i < args.length && args[i] !== ';' && args[i] !== '\\;' && args[i] !== '+') {
          tpl.push(args[i])
          i++
        }
        if (i < args.length && args[i] === '+') {
          execBatch = true
        }
        execTemplate = tpl
        i++
        continue
      }
      i++
    }

    const evalPredicates = (entry: VirtualFileEntry, displayPath: string): boolean => {
      if (preds.length === 0) return true
      let acc = true
      for (let k = 0; k < preds.length; k++) {
        const p = preds[k]
        let ok = false
        if (p.kind === 'name') {
          const base = displayPath.split('/').pop() ?? entry.name
          ok = p.regex !== null ? p.regex.test(base) : true
        } else if (p.kind === 'path' || p.kind === 'regex') {
          ok = p.regex !== null ? p.regex.test(displayPath) : true
        } else if (p.kind === 'type') {
          ok = (p.typeVal === 'd' && entry.isDirectory) || (p.typeVal === 'f' && !entry.isDirectory)
        } else if (p.kind === 'empty') {
          ok = entry.isDirectory
            ? vfs.listDirectory(entry.virtualPath, cwd).length === 0
            : entry.size === 0
        } else if (p.kind === 'perm') {
          ok = (entry.mode & p.permMask) === p.permMask
        } else if (p.kind === 'size') {
          if (p.sizeOp === '+') ok = entry.size > p.sizeBytes
          else if (p.sizeOp === '-') ok = entry.size < p.sizeBytes
          else ok = entry.size === p.sizeBytes
        }
        if (p.negate) ok = !ok
        if (k === 0) acc = ok
        else if (p.orWithPrev) acc = acc || ok
        else acc = acc && ok
      }
      return acc
    }

    class MatchedFindItem {
      entry: VirtualFileEntry
      display: string
      constructor(entry: VirtualFileEntry, display: string) {
        this.entry = entry
        this.display = display
      }
    }
    const matched: MatchedFindItem[] = []

    const walk = (vPath: string, disp: string, depth: number): void => {
      const st = vfs.stat(vPath, cwd)
      if (st === null) return
      if (depth >= minDepth && depth <= maxDepth) {
        if (evalPredicates(st, disp)) {
          matched.push(new MatchedFindItem(st, disp))
        }
      }
      if (st.isDirectory && depth < maxDepth) {
        const children = vfs.listDirectory(st.virtualPath, cwd)
        for (let c = 0; c < children.length; c++) {
          const child = children[c]
          const nextDisp = disp === '.' ? `./${child.name}` :
            (disp === '/' ? `/${child.name}` : `${disp.replace(/\/+$/, '')}/${child.name}`)
          walk(child.virtualPath, nextDisp, depth + 1)
        }
      }
    }

    for (let s = 0; s < startPaths.length; s++) {
      const sp = startPaths[s]
      const st = vfs.stat(sp, cwd)
      if (st === null) {
        return new ShellCommandOutput(1, '', `find: '${sp}': 没有那个文件或目录\n`)
      }
      const cleanDisp = sp.length > 1 && sp.endsWith('/') ? sp.substring(0, sp.length - 1) : sp
      walk(st.virtualPath, cleanDisp, 0)
    }

    if (deleteAction) {
      // Delete deepest paths first so directories become empty before deletion
      for (let m = matched.length - 1; m >= 0; m--) {
        try {
          vfs.remove(matched[m].entry.virtualPath, cwd, true, true)
        } catch (err) {
          return new ShellCommandOutput(1, '', `find: ${err instanceof Error ? err.message : `${err}`}\n`)
        }
      }
      return new ShellCommandOutput(0, '', '')
    }

    if (execTemplate.length > 0) {
      const outChunks: string[] = []
      const errChunks: string[] = []
      let code = 0
      if (execBatch) {
        if (matched.length > 0) {
          const paths = matched.map((m: MatchedFindItem): string => m.display)
          const built: string[] = []
          let replaced = false
          for (let t = 0; t < execTemplate.length; t++) {
            if (execTemplate[t] === '{}') {
              for (let p = 0; p < paths.length; p++) built.push(paths[p])
              replaced = true
            } else {
              built.push(execTemplate[t])
            }
          }
          if (!replaced) {
            for (let p = 0; p < paths.length; p++) built.push(paths[p])
          }
          const sub = await subInvoker(built, '')
          if (sub.exitCode !== 0) code = sub.exitCode
          if (sub.stdout !== '') outChunks.push(sub.stdout)
          if (sub.stderr !== '') errChunks.push(sub.stderr)
        }
      } else {
        for (let m = 0; m < matched.length; m++) {
          const disp = matched[m].display
          const built = execTemplate.map((tok: string): string => tok.replace(/\{\}/g, disp))
          const sub = await subInvoker(built, '')
          if (sub.exitCode !== 0) code = sub.exitCode
          if (sub.stdout !== '') outChunks.push(sub.stdout)
          if (sub.stderr !== '') errChunks.push(sub.stderr)
        }
      }
      return new ShellCommandOutput(code, outChunks.join(''), errChunks.join(''))
    }

    if (matched.length === 0) {
      return new ShellCommandOutput(0, '', '')
    }
    const labels = matched.map((m: MatchedFindItem): string => m.display)
    return new ShellCommandOutput(0, printZero ? labels.join('\0') : `${labels.join('\n')}\n`, '')
  }

  private cmdSed(args: string[], stdinData: string, vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    let quiet = false
    let inPlace = false
    const scriptParts: string[] = []
    const files: string[] = []
    let hasExplicitExpr = false
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-n' || a === '--quiet' || a === '--silent') {
        quiet = true
        i++
        continue
      }
      if (a === '-i' || a.startsWith('-i')) {
        inPlace = true
        if (a === '-i' && i + 1 < args.length && args[i + 1] === '') {
          i += 2
        } else {
          i++
        }
        continue
      }
      if (a === '-e' && i + 1 < args.length) {
        scriptParts.push(args[i + 1])
        hasExplicitExpr = true
        i += 2
        continue
      }
      if (a === '-f' && i + 1 < args.length) {
        try {
          scriptParts.push(vfs.readText(args[i + 1], cwd))
          hasExplicitExpr = true
        } catch (err) {
          return new ShellCommandOutput(1, '', `sed: ${err instanceof Error ? err.message : `${err}`}\n`)
        }
        i += 2
        continue
      }
      if (a === '-E' || a === '-r' || a === '--regexp-extended') {
        i++
        continue
      }
      if (!hasExplicitExpr && scriptParts.length === 0) {
        scriptParts.push(a)
      } else {
        files.push(a)
      }
      i++
    }

    if (scriptParts.length === 0) {
      return new ShellCommandOutput(1, '', 'sed: 缺少脚本表达式\n')
    }

    // Split multi-command sed program safely outside regex/s-delimiters
    const commands: string[] = []
    const fullScript = scriptParts.join('\n')
    let cur = ''
    let s = 0
    while (s < fullScript.length) {
      const ch = fullScript.charAt(s)
      if (ch === '\\' && s + 1 < fullScript.length) {
        cur += fullScript.substring(s, s + 2)
        s += 2
        continue
      }
      if ((ch === ';' || ch === '\n') && cur.trim() !== '') {
        commands.push(cur.trim())
        cur = ''
        s++
        continue
      }
      if (ch === 's' && (cur.trim() === '' || /[0-9$/\s]$/.test(cur)) && s + 1 < fullScript.length &&
        !/[A-Za-z0-9\s]/.test(fullScript.charAt(s + 1))) {
        const delim = fullScript.charAt(s + 1)
        cur += 's' + delim
        s += 2
        let seenDelims = 0
        while (s < fullScript.length && seenDelims < 2) {
          if (fullScript.charAt(s) === '\\' && s + 1 < fullScript.length) {
            cur += fullScript.substring(s, s + 2)
            s += 2
            continue
          }
          if (fullScript.charAt(s) === delim) seenDelims++
          cur += fullScript.charAt(s)
          s++
        }
        while (s < fullScript.length && /[A-Za-z0-9]/.test(fullScript.charAt(s))) {
          cur += fullScript.charAt(s)
          s++
        }
        continue
      }
      cur += ch
      s++
    }
    if (cur.trim() !== '') commands.push(cur.trim())

    const applySed = (text: string): string => {
      if (text === '') return ''
      const normalized = text.replace(/\r\n/g, '\n')
      const hasTrail = normalized.endsWith('\n')
      const lines = (hasTrail ? normalized.substring(0, normalized.length - 1) : normalized).split('\n')
      const outLines: string[] = []
      const inRangeState: boolean[] = new Array<boolean>(commands.length).fill(false)

      const matchAddr = (addr: string, ln: number, total: number, content: string): boolean => {
        if (addr === '$') return ln === total
        if (/^[0-9]+$/.test(addr)) return ln === Number.parseInt(addr, 10)
        if (addr.startsWith('/') && addr.endsWith('/') && addr.length >= 2) {
          try {
            return new RegExp(addr.substring(1, addr.length - 1)).test(content)
          } catch (_e) {
            return false
          }
        }
        return false
      }

      for (let idx = 0; idx < lines.length; idx++) {
        const ln = idx + 1
        let patternSpace = lines[idx]
        let deleted = false
        let quitNow = false
        const appends: string[] = []

        for (let c = 0; c < commands.length; c++) {
          let rawCmd = commands[c]
          let addr1 = ''
          let addr2 = ''
          let invertAddr = false

          // Parse optional address or range
          const parseSingleAddr = (str: string): string[] => {
            const t = str.trimStart()
            if (t.startsWith('$')) return ['$', t.substring(1).trimStart()]
            const numM = /^([0-9]+)(.*)$/.exec(t)
            if (numM !== null) return [numM[1], numM[2].trimStart()]
            if (t.startsWith('/')) {
              let k = 1
              while (k < t.length) {
                if (t.charAt(k) === '\\' && k + 1 < t.length) {
                  k += 2
                  continue
                }
                if (t.charAt(k) === '/') {
                  return [t.substring(0, k + 1), t.substring(k + 1).trimStart()]
                }
                k++
              }
            }
            return ['', t]
          }

          const a1 = parseSingleAddr(rawCmd)
          if (a1[0] !== '') {
            addr1 = a1[0]
            rawCmd = a1[1]
            if (rawCmd.startsWith(',')) {
              const a2 = parseSingleAddr(rawCmd.substring(1))
              addr2 = a2[0]
              rawCmd = a2[1]
            }
          }
          if (rawCmd.startsWith('!')) {
            invertAddr = true
            rawCmd = rawCmd.substring(1).trimStart()
          }

          let active = true
          if (addr1 !== '' && addr2 === '') {
            active = matchAddr(addr1, ln, lines.length, patternSpace)
          } else if (addr1 !== '' && addr2 !== '') {
            if (!inRangeState[c]) {
              if (matchAddr(addr1, ln, lines.length, patternSpace)) {
                active = true
                if (!matchAddr(addr2, ln, lines.length, patternSpace)) {
                  inRangeState[c] = true
                }
              } else {
                active = false
              }
            } else {
              active = true
              if (matchAddr(addr2, ln, lines.length, patternSpace)) {
                inRangeState[c] = false
              }
            }
          }
          if (invertAddr) active = !active
          if (!active || rawCmd === '') continue

          const op = rawCmd.charAt(0)
          if (op === 'd') {
            deleted = true
            break
          }
          if (op === 'p') {
            outLines.push(patternSpace)
            continue
          }
          if (op === 'q') {
            quitNow = true
            break
          }
          if (op === '=') {
            outLines.push(`${ln}`)
            continue
          }
          if (op === 'a' || op === 'i' || op === 'c') {
            let payload = rawCmd.substring(1)
            if (payload.startsWith('\\')) payload = payload.substring(1)
            else if (payload.startsWith(' ')) payload = payload.substring(1)
            const decoded = decodeShellAnsiC(payload)
            if (op === 'i') outLines.push(decoded)
            else if (op === 'a') appends.push(decoded)
            else {
              patternSpace = decoded
            }
            continue
          }
          if (op === 'y' && rawCmd.length >= 4) {
            const delim = rawCmd.charAt(1)
            const segs = rawCmd.substring(2).split(delim)
            if (segs.length >= 2) {
              const srcSet = segs[0]
              const dstSet = segs[1]
              let trLine = ''
              for (let chIdx = 0; chIdx < patternSpace.length; chIdx++) {
                const pos = srcSet.indexOf(patternSpace.charAt(chIdx))
                trLine += pos >= 0 && pos < dstSet.length ? dstSet.charAt(pos) : patternSpace.charAt(chIdx)
              }
              patternSpace = trLine
            }
            continue
          }
          if (op === 's' && rawCmd.length >= 4) {
            const delim = rawCmd.charAt(1)
            const parts: string[] = []
            let buf = ''
            let p = 2
            while (p < rawCmd.length) {
              if (rawCmd.charAt(p) === '\\' && p + 1 < rawCmd.length && rawCmd.charAt(p + 1) === delim) {
                buf += delim
                p += 2
                continue
              }
              if (rawCmd.charAt(p) === delim) {
                parts.push(buf)
                buf = ''
                p++
                continue
              }
              buf += rawCmd.charAt(p)
              p++
            }
            parts.push(buf)
            if (parts.length >= 2) {
              const pat = parts[0]
              const rep = decodeShellAnsiC(parts[1])
                .replace(/&/g, '$$&')
                .replace(/\\([1-9])/g, '$$$1')
              const flagsStr = parts.length >= 3 ? parts[2] : ''
              let jsFlags = ''
              if (flagsStr.includes('g')) jsFlags += 'g'
              if (flagsStr.includes('i') || flagsStr.includes('I')) jsFlags += 'i'
              try {
                const re = new RegExp(pat, jsFlags)
                const matched = re.test(patternSpace)
                if (matched) {
                  patternSpace = patternSpace.replace(new RegExp(pat, jsFlags), rep)
                  if (flagsStr.includes('p')) {
                    outLines.push(patternSpace)
                  }
                }
              } catch (_e) {
              }
            }
          }
        }

        if (!deleted && !quiet) {
          outLines.push(patternSpace)
        }
        for (let ap = 0; ap < appends.length; ap++) {
          outLines.push(appends[ap])
        }
        if (quitNow) break
      }

      if (outLines.length === 0) return ''
      return `${outLines.join('\n')}${hasTrail || quiet ? '\n' : ''}`
    }

    if (files.length === 0) {
      return new ShellCommandOutput(0, applySed(stdinData), '')
    }

    const out: string[] = []
    for (let f = 0; f < files.length; f++) {
      try {
        const text = files[f] === '-' ? stdinData : vfs.tryReadText(files[f], cwd)
        if (text === undefined) {
          return new ShellCommandOutput(1, '', `sed: ${files[f]}: 不支持编辑二进制文件\n`)
        }
        const updated = applySed(text)
        if (inPlace && files[f] !== '-') {
          vfs.writeText(files[f], cwd, updated, false)
        } else {
          out.push(updated)
        }
      } catch (err) {
        return new ShellCommandOutput(1, '', `sed: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new ShellCommandOutput(0, out.join(''), '')
  }

  private cmdSort(args: string[], stdinData: string, vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    let reverse = false
    let unique = false
    let numeric = false
    let humanNumeric = false
    let versionSort = false
    let ignoreCase = false
    let ignoreLeadingBlanks = false
    let checkOnly = false
    let outFile = ''
    let fieldSep = ''
    let keyCol = 0
    let keyNumeric = false
    let keyReverse = false
    const files: string[] = []

    let i = 0
    while (i < args.length) {
      const a = args[i]
      if ((a === '-t' || a === '--field-separator') && i + 1 < args.length) {
        fieldSep = args[i + 1]
        i += 2
        continue
      }
      if (a.startsWith('-t') && a.length > 2) {
        fieldSep = a.substring(2)
        i++
        continue
      }
      if ((a === '-o' || a === '--output') && i + 1 < args.length) {
        outFile = args[i + 1]
        i += 2
        continue
      }
      if ((a === '-k' || a === '--key') && i + 1 < args.length) {
        const spec = args[i + 1]
        const m = /^([0-9]+)(?:,[0-9]+)?([nrhVfb]*)/.exec(spec)
        if (m !== null) {
          keyCol = Math.max(1, Number.parseInt(m[1], 10))
          if ((m[2] ?? '').includes('n')) keyNumeric = true
          if ((m[2] ?? '').includes('r')) keyReverse = true
        }
        i += 2
        continue
      }
      if (a.startsWith('-k') && a.length > 2) {
        const spec = a.substring(2)
        const m = /^([0-9]+)(?:,[0-9]+)?([nrhVfb]*)/.exec(spec)
        if (m !== null) {
          keyCol = Math.max(1, Number.parseInt(m[1], 10))
          if ((m[2] ?? '').includes('n')) keyNumeric = true
          if ((m[2] ?? '').includes('r')) keyReverse = true
        }
        i++
        continue
      }
      if (a.startsWith('-') && a.length > 1 && a !== '--') {
        if (a.includes('r')) reverse = true
        if (a.includes('u')) unique = true
        if (a.includes('n')) numeric = true
        if (a.includes('h')) humanNumeric = true
        if (a.includes('V')) versionSort = true
        if (a.includes('f')) ignoreCase = true
        if (a.includes('b')) ignoreLeadingBlanks = true
        if (a.includes('c')) checkOnly = true
        i++
        continue
      }
      if (a !== '--') files.push(a)
      i++
    }

    let source = stdinData
    if (files.length > 0) {
      const parts: string[] = []
      for (let f = 0; f < files.length; f++) {
        try {
          const txt = files[f] === '-' ? stdinData : vfs.readText(files[f], cwd)
          parts.push(txt.endsWith('\n') ? txt.substring(0, txt.length - 1) : txt)
        } catch (err) {
          return new ShellCommandOutput(1, '', `sort: ${err instanceof Error ? err.message : `${err}`}\n`)
        }
      }
      source = parts.join('\n')
    }

    const norm = source.replace(/\r\n/g, '\n')
    if (norm === '') {
      if (outFile !== '') vfs.writeText(outFile, cwd, '', false)
      return new ShellCommandOutput(0, '', '')
    }
    let lines = (norm.endsWith('\n') ? norm.substring(0, norm.length - 1) : norm).split('\n')

    const extractKey = (line: string): string => {
      let val = line
      if (keyCol > 0) {
        const cols = fieldSep !== '' ? line.split(fieldSep) : line.trim().split(/\s+/)
        val = keyCol - 1 < cols.length ? cols[keyCol - 1] : ''
      }
      if (ignoreLeadingBlanks) val = val.trimStart()
      if (ignoreCase) val = val.toLowerCase()
      return val
    }

    const cmpLines = (a: string, b: string): number => {
      const ka = extractKey(a)
      const kb = extractKey(b)
      let cmp = 0
      if (numeric || keyNumeric) {
        cmp = (Number.parseFloat(ka) || 0) - (Number.parseFloat(kb) || 0)
      } else if (humanNumeric) {
        cmp = parseHumanNumber(ka) - parseHumanNumber(kb)
      } else if (versionSort) {
        cmp = compareNaturalVersion(ka, kb)
      }
      if (cmp === 0) {
        cmp = ka < kb ? -1 : (ka > kb ? 1 : 0)
      }
      const effRev = keyCol > 0 && keyReverse ? !reverse : reverse
      return effRev ? -cmp : cmp
    }

    if (checkOnly) {
      for (let k = 1; k < lines.length; k++) {
        if (cmpLines(lines[k - 1], lines[k]) > 0) {
          return new ShellCommandOutput(1, '', `sort: 第 ${k + 1} 行顺序无序: ${lines[k]}\n`)
        }
      }
      return new ShellCommandOutput(0, '', '')
    }

    lines.sort(cmpLines)
    if (unique) {
      const dedup: string[] = []
      for (let k = 0; k < lines.length; k++) {
        if (k === 0 || extractKey(lines[k]) !== extractKey(lines[k - 1])) {
          dedup.push(lines[k])
        }
      }
      lines = dedup
    }

    const rendered = `${lines.join('\n')}\n`
    if (outFile !== '') {
      try {
        vfs.writeText(outFile, cwd, rendered, false)
        return new ShellCommandOutput(0, '', '')
      } catch (err) {
        return new ShellCommandOutput(1, '', `sort: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new ShellCommandOutput(0, rendered, '')
  }

  private cmdUniq(args: string[], stdinData: string, vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    let countPrefix = false
    let onlyDuplicates = false
    let onlyUnique = false
    let ignoreCase = false
    const files: string[] = []

    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a.startsWith('-') && a.length > 1 && a !== '--') {
        if (a.includes('c')) countPrefix = true
        if (a.includes('d')) onlyDuplicates = true
        if (a.includes('u')) onlyUnique = true
        if (a.includes('i')) ignoreCase = true
      } else if (a !== '--') {
        files.push(a)
      }
    }

    let source = stdinData
    if (files.length > 0 && files[0] !== '-') {
      try {
        source = vfs.readText(files[0], cwd)
      } catch (err) {
        return new ShellCommandOutput(1, '', `uniq: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    const norm = source.replace(/\r\n/g, '\n')
    if (norm === '') {
      if (files.length >= 2) vfs.writeText(files[1], cwd, '', false)
      return new ShellCommandOutput(0, '', '')
    }
    const lines = (norm.endsWith('\n') ? norm.substring(0, norm.length - 1) : norm).split('\n')
    const out: string[] = []
    const eq = (x: string, y: string): boolean => ignoreCase ? x.toLowerCase() === y.toLowerCase() : x === y

    let idx = 0
    while (idx < lines.length) {
      let run = 1
      while (idx + run < lines.length && eq(lines[idx + run], lines[idx])) {
        run++
      }
      const keep = onlyDuplicates ? run > 1 : (onlyUnique ? run === 1 : true)
      if (keep) {
        out.push(countPrefix ? `${`${run}`.padStart(7, ' ')} ${lines[idx]}` : lines[idx])
      }
      idx += run
    }

    const rendered = out.length > 0 ? `${out.join('\n')}\n` : ''
    if (files.length >= 2 && files[1] !== '-') {
      try {
        vfs.writeText(files[1], cwd, rendered, false)
        return new ShellCommandOutput(0, '', '')
      } catch (err) {
        return new ShellCommandOutput(1, '', `uniq: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new ShellCommandOutput(0, rendered, '')
  }

  private cmdCut(args: string[], stdinData: string, vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    let delim = '\t'
    let outDelim = ''
    let fieldsSpec = ''
    let charsSpec = ''
    let suppressNonDelimited = false
    const files: string[] = []

    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-d' && i + 1 < args.length) {
        delim = args[i + 1]
        i += 2
        continue
      }
      if (a.startsWith('-d') && a.length > 2) {
        delim = a.substring(2)
        i++
        continue
      }
      if (a === '-f' && i + 1 < args.length) {
        fieldsSpec = args[i + 1]
        i += 2
        continue
      }
      if (a.startsWith('-f') && a.length > 2) {
        fieldsSpec = a.substring(2)
        i++
        continue
      }
      if ((a === '-c' || a === '-b') && i + 1 < args.length) {
        charsSpec = args[i + 1]
        i += 2
        continue
      }
      if ((a.startsWith('-c') || a.startsWith('-b')) && a.length > 2) {
        charsSpec = a.substring(2)
        i++
        continue
      }
      if (a === '-s' || a === '--only-delimited') {
        suppressNonDelimited = true
        i++
        continue
      }
      if (a.startsWith('--output-delimiter=')) {
        outDelim = a.substring('--output-delimiter='.length)
        i++
        continue
      }
      if (!a.startsWith('-') || a === '-') files.push(a)
      i++
    }

    let source = stdinData
    if (files.length > 0) {
      const parts: string[] = []
      for (let f = 0; f < files.length; f++) {
        try {
          const txt = files[f] === '-' ? stdinData : vfs.readText(files[f], cwd)
          parts.push(txt.endsWith('\n') ? txt.substring(0, txt.length - 1) : txt)
        } catch (err) {
          return new ShellCommandOutput(1, '', `cut: ${err instanceof Error ? err.message : `${err}`}\n`)
        }
      }
      source = `${parts.join('\n')}\n`
    }

    if (source === '' || (fieldsSpec === '' && charsSpec === '')) {
      return new ShellCommandOutput(0, source, '')
    }

    const selectPositions = (spec: string, totalLen: number): number[] => {
      const picked = new Set<number>()
      const segs = spec.split(',')
      for (let s = 0; s < segs.length; s++) {
        const seg = segs[s].trim()
        if (seg.includes('-')) {
          const pair = seg.split('-')
          const start = pair[0] === '' ? 1 : Math.max(1, Number.parseInt(pair[0], 10) || 1)
          const end = pair[1] === '' ? totalLen : Math.min(totalLen, Number.parseInt(pair[1], 10) || totalLen)
          for (let k = start; k <= end; k++) picked.add(k - 1)
        } else {
          const k = Number.parseInt(seg, 10)
          if (k >= 1 && k <= totalLen) picked.add(k - 1)
        }
      }
      return Array.from(picked).sort((a: number, b: number): number => a - b)
    }

    const norm = source.replace(/\r\n/g, '\n')
    const lines = (norm.endsWith('\n') ? norm.substring(0, norm.length - 1) : norm).split('\n')
    const out: string[] = []
    const joiner = outDelim !== '' ? outDelim : delim

    for (let l = 0; l < lines.length; l++) {
      const line = lines[l]
      if (charsSpec !== '') {
        const idxs = selectPositions(charsSpec, line.length)
        let s = ''
        for (let c = 0; c < idxs.length; c++) s += line.charAt(idxs[c])
        out.push(s)
      } else {
        if (!line.includes(delim)) {
          if (!suppressNonDelimited) out.push(line)
          continue
        }
        const cols = line.split(delim)
        const idxs = selectPositions(fieldsSpec, cols.length)
        const picked: string[] = []
        for (let c = 0; c < idxs.length; c++) picked.push(cols[idxs[c]])
        out.push(picked.join(joiner))
      }
    }
    return new ShellCommandOutput(0, out.length > 0 ? `${out.join('\n')}\n` : '', '')
  }

  private cmdStatFile(
    cmd: string,
    args: string[],
    vfs: TerminalVirtualFs,
    cwd: string,
    ctx: ShellExecutionContext,
    workspace: PythonWorkspaceService
  ): ShellCommandOutput {
    let formatSpec = ''
    let mimeOnly = false
    const targets: string[] = []
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if ((a === '-c' || a === '--format') && i + 1 < args.length && cmd === 'stat') {
        formatSpec = args[i + 1]
        i += 2
        continue
      }
      if ((a === '-i' || a === '--mime-type') && cmd === 'file') {
        mimeOnly = true
        i++
        continue
      }
      if (!a.startsWith('-')) targets.push(a)
      i++
    }
    if (targets.length === 0) {
      return new ShellCommandOutput(1, '', `${cmd}: 缺少文件操作数\n`)
    }

    const out: string[] = []
    for (let t = 0; t < targets.length; t++) {
      const target = targets[t]
      const st = vfs.stat(target, cwd)
      if (st === null) {
        return new ShellCommandOutput(1, '', `${cmd}: 无法访问 '${target}': 没有那个文件或目录\n`)
      }
      if (cmd === 'stat') {
        const oct = st.mode.toString(8).padStart(4, '0')
        const humanMode = formatPosixMode(st.mode, st.isDirectory)
        const fType = st.isDirectory ? 'directory' : (st.size === 0 ? 'regular empty file' : 'regular file')
        if (formatSpec !== '') {
          const rendered = formatSpec
            .replace(/%n/g, target)
            .replace(/%s/g, `${st.size}`)
            .replace(/%a/g, st.mode.toString(8))
            .replace(/%A/g, humanMode)
            .replace(/%F/g, fType)
            .replace(/%U/g, 'sandbox')
            .replace(/%G/g, 'sandbox')
            .replace(/%Y/g, `${Math.floor(st.modifiedAt / 1000)}`)
          out.push(rendered)
        } else {
          out.push(
            `  File: ${target}\n` +
              `  Size: ${st.size}\tType: ${fType}\n` +
              `Access: (${oct}/${humanMode})  Uid: ( 1000/ sandbox)   Gid: ( 1000/ sandbox)\n` +
              `Modify: ${new Date(st.modifiedAt || Date.now()).toISOString()}`
          )
        }
        continue
      }

      // `file` command
      if (st.isDirectory) {
        out.push(mimeOnly ? `${target}: inode/directory` : `${target}: directory`)
        continue
      }
      if (st.space === 'bin') {
        out.push(mimeOnly ? `${target}: application/x-executable` : `${target}: XCube Virtual Linux builtin executable`)
        continue
      }
      try {
        let overrideReg: RegisteredDocumentAttachment | undefined = undefined
        let effectiveName = st.relativePath !== '' ? st.relativePath : st.name
        let bytes: Uint8Array
        if (st.space === 'attachments') {
          const entry = resolveSessionVirtualAttachment(vfs.sessionId, st.relativePath)
          if (entry === null) {
            return new ShellCommandOutput(1, '', `file: '${target}': 未找到该输入附件\n`)
          }
          bytes = vfs.readAttachmentBytes(entry)
          effectiveName = entry.sanitizedWorkspaceName
          overrideReg = entry.attachment
        } else {
          bytes = vfs.readBytes(target, cwd, 512)
        }
        const mime = getWorkspaceMimeType(effectiveName)
        if (mimeOnly) {
          out.push(`${target}: ${mime}`)
          continue
        }
        const text = decodeWorkspaceText(bytes, effectiveName)
        const mmHint = text === undefined
          ? this.maybeAttachNativeMultimodal(effectiveName, bytes, ctx, workspace, overrideReg, st.space === 'workspace')
          : ''
        if (bytes.byteLength >= 2 && bytes[0] === 0x1F && bytes[1] === 0x8B) {
          out.push(`${target}: gzip compressed data, ${st.size} bytes`)
        } else if (bytes.byteLength >= 4 && bytes[0] === 0x50 && bytes[1] === 0x4B && bytes[2] === 0x03 && bytes[3] === 0x04) {
          out.push(`${target}: Zip archive data (${mime}), ${st.size} bytes${mmHint}`)
        } else if (bytes.byteLength >= 16 && decodeWorkspaceText(bytes.slice(0, 15), 'db.txt') === 'SQLite format 3') {
          out.push(`${target}: SQLite 3.x database, ${st.size} bytes`)
        } else if (text !== undefined) {
          const firstLine = text.split('\n')[0] ?? ''
          const shebang = firstLine.startsWith('#!') ? `, script (${firstLine})` : ''
          out.push(`${target}: UTF-8 Unicode text${shebang}, ${st.size} bytes`)
        } else {
          out.push(`${target}: binary data (${mime}), ${st.size} bytes${mmHint}`)
        }
      } catch (err) {
        return new ShellCommandOutput(1, '', `file: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new ShellCommandOutput(0, `${out.join('\n')}\n`, '')
  }

  private cmdDiff(args: string[], vfs: TerminalVirtualFs, cwd: string): ShellCommandOutput {
    let brief = false
    let reportIdentical = false
    let recursive = false
    let ignoreCase = false
    let ignoreSpace = false
    let contextLines = 3
    const files: string[] = []

    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-U' && i + 1 < args.length) {
        contextLines = Math.max(0, Number.parseInt(args[i + 1], 10) || 3)
        i += 2
        continue
      }
      if (a.startsWith('-') && a.length > 1 && a !== '--') {
        if (a.includes('q')) brief = true
        if (a.includes('s')) reportIdentical = true
        if (a.includes('r')) recursive = true
        if (a.includes('i')) ignoreCase = true
        if (a.includes('w') || a.includes('b')) ignoreSpace = true
        i++
        continue
      }
      if (a !== '--') files.push(a)
      i++
    }
    if (files.length < 2) {
      return new ShellCommandOutput(2, '', 'diff: 需要两个待比较路径\n')
    }

    const normalizeForCompare = (t: string): string => {
      let res = t
      if (ignoreSpace) {
        res = res.split('\n').map((ln: string): string => ln.trim().replace(/\s+/g, ' ')).join('\n')
      }
      if (ignoreCase) res = res.toLowerCase()
      return res
    }

    const outChunks: string[] = []
    let hasDiff = false

    const comparePair = (leftPath: string, rightPath: string, leftLabel: string, rightLabel: string): number => {
      const stL = vfs.stat(leftPath, cwd)
      const stR = vfs.stat(rightPath, cwd)
      if (stL === null) {
        outChunks.push(`diff: ${leftLabel}: 没有那个文件或目录\n`)
        return 2
      }
      if (stR === null) {
        outChunks.push(`diff: ${rightLabel}: 没有那个文件或目录\n`)
        return 2
      }
      if (stL.isDirectory && stR.isDirectory) {
        if (!recursive) {
          outChunks.push(`Common subdirectories: ${leftLabel} and ${rightLabel}\n`)
          return 0
        }
        const mapL = new Map<string, VirtualFileEntry>()
        const mapR = new Map<string, VirtualFileEntry>()
        const listL = vfs.listDirectory(stL.virtualPath, cwd)
        const listR = vfs.listDirectory(stR.virtualPath, cwd)
        const names = new Set<string>()
        for (let k = 0; k < listL.length; k++) {
          mapL.set(listL[k].name, listL[k])
          names.add(listL[k].name)
        }
        for (let k = 0; k < listR.length; k++) {
          mapR.set(listR[k].name, listR[k])
          names.add(listR[k].name)
        }
        const sorted = Array.from(names).sort()
        for (let k = 0; k < sorted.length; k++) {
          const nm = sorted[k]
          if (!mapR.has(nm)) {
            hasDiff = true
            outChunks.push(`Only in ${leftLabel}: ${nm}\n`)
          } else if (!mapL.has(nm)) {
            hasDiff = true
            outChunks.push(`Only in ${rightLabel}: ${nm}\n`)
          } else {
            const subCode = comparePair(
              mapL.get(nm)!.virtualPath,
              mapR.get(nm)!.virtualPath,
              `${leftLabel}/${nm}`,
              `${rightLabel}/${nm}`
            )
            if (subCode === 2) return 2
          }
        }
        return hasDiff ? 1 : 0
      }

      const bL = vfs.readBytes(leftPath, cwd)
      const bR = vfs.readBytes(rightPath, cwd)
      const tL = decodeWorkspaceText(bL, leftPath)
      const tR = decodeWorkspaceText(bR, rightPath)
      if (tL === undefined || tR === undefined) {
        let sameBin = bL.byteLength === bR.byteLength
        if (sameBin) {
          for (let b = 0; b < bL.byteLength; b++) {
            if (bL[b] !== bR[b]) {
              sameBin = false
              break
            }
          }
        }
        if (!sameBin) {
          hasDiff = true
          outChunks.push(`Binary files ${leftLabel} and ${rightLabel} differ\n`)
        } else if (reportIdentical) {
          outChunks.push(`Files ${leftLabel} and ${rightLabel} are identical\n`)
        }
        return hasDiff ? 1 : 0
      }

      const cL = ignoreCase || ignoreSpace ? normalizeForCompare(tL) : tL
      const cR = ignoreCase || ignoreSpace ? normalizeForCompare(tR) : tR
      if (cL === cR) {
        if (reportIdentical) {
          outChunks.push(`Files ${leftLabel} and ${rightLabel} are identical\n`)
        }
        return 0
      }
      hasDiff = true
      if (brief) {
        outChunks.push(`Files ${leftLabel} and ${rightLabel} differ\n`)
        return 1
      }
      const unified = computeUnifiedTextDiff(tL, tR, contextLines, 250, 24000)
      if (unified.diffPreview !== '') {
        outChunks.push(`--- a/${leftLabel}\n+++ b/${rightLabel}\n${unified.diffPreview}\n`)
      } else {
        outChunks.push(`Files ${leftLabel} and ${rightLabel} differ\n`)
      }
      return 1
    }

    try {
      const code = comparePair(files[0], files[1], files[0], files[1])
      if (code === 2) {
        return new ShellCommandOutput(2, '', outChunks.join(''))
      }
      return new ShellCommandOutput(hasDiff ? 1 : 0, outChunks.join(''), '')
    } catch (err) {
      return new ShellCommandOutput(2, '', `diff: ${err instanceof Error ? err.message : `${err}`}\n`)
    }
  }

  // ---- HTTP Clients (`curl` & `wget`) ----

  private async cmdCurl(
    args: string[],
    stdinData: string,
    cwd: string,
    vfs: TerminalVirtualFs,
    ctx: ShellExecutionContext,
    workspace: PythonWorkspaceService
  ): Promise<ShellCommandOutput> {
    let method = ''
    let outPath = ''
    let remoteName = false
    let includeHeaders = false
    let headOnly = false
    let failOnHttpError = false
    let writeOutFmt = ''
    let urlTarget = ''
    const headers: Record<string, string> = {}
    const dataParts: string[] = []

    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-V' || a === '--version') {
        return new ShellCommandOutput(0, 'curl 8.7.1 (harmonyos-xcube-sandbox) https\n', '')
      }
      if ((a === '-o' || a === '--output') && i + 1 < args.length) {
        outPath = args[i + 1]
        i += 2
        continue
      }
      if (a === '-O' || a === '--remote-name') {
        remoteName = true
        i++
        continue
      }
      if ((a === '-X' || a === '--request') && i + 1 < args.length) {
        method = args[i + 1].trim().toUpperCase()
        i += 2
        continue
      }
      if ((a === '-H' || a === '--header') && i + 1 < args.length) {
        const hdr = args[i + 1]
        const colon = hdr.indexOf(':')
        if (colon > 0) {
          headers[hdr.substring(0, colon).trim()] = hdr.substring(colon + 1).trim()
        }
        i += 2
        continue
      }
      if ((a === '-d' || a === '--data' || a === '--data-raw' || a === '--data-binary' || a === '--data-urlencode') &&
        i + 1 < args.length) {
        let payload = args[i + 1]
        if (a !== '--data-raw' && payload.startsWith('@')) {
          const srcFile = payload.substring(1)
          payload = srcFile === '-' ? stdinData : vfs.readText(srcFile, cwd)
        }
        dataParts.push(payload)
        i += 2
        continue
      }
      if ((a === '-u' || a === '--user') && i + 1 < args.length) {
        const b64 = new util.Base64Helper().encodeToStringSync(new util.TextEncoder().encodeInto(args[i + 1]))
        headers['Authorization'] = `Basic ${b64}`
        i += 2
        continue
      }
      if ((a === '-A' || a === '--user-agent') && i + 1 < args.length) {
        headers['User-Agent'] = args[i + 1]
        i += 2
        continue
      }
      if ((a === '-w' || a === '--write-out') && i + 1 < args.length) {
        writeOutFmt = decodeShellAnsiC(args[i + 1])
        i += 2
        continue
      }
      if ((a === '--connect-timeout' || a === '-m' || a === '--max-time') && i + 1 < args.length) {
        i += 2
        continue
      }
      if (a.startsWith('-') && a.length > 1 && !a.startsWith('--')) {
        if (a.includes('i')) includeHeaders = true
        if (a.includes('I')) headOnly = true
        if (a.includes('f')) failOnHttpError = true
        if (a.includes('O')) remoteName = true
        i++
        continue
      }
      if (a === '--head') {
        headOnly = true
        i++
        continue
      }
      if (a === '--include') {
        includeHeaders = true
        i++
        continue
      }
      if (a === '--fail') {
        failOnHttpError = true
        i++
        continue
      }
      if (!a.startsWith('-') && urlTarget === '') {
        urlTarget = a
      }
      i++
    }

    if (urlTarget === '') {
      return new ShellCommandOutput(2, '', 'curl: 缺少 HTTP(S) URL 参数\n')
    }
    if (!workspace.hasFullAccess(ctx.sessionId)) {
      return new ShellCommandOutput(
        1,
        '',
        'curl: 当前会话工作区尚未开启联网权限。请先调用本工具并传 request_full_access: true 与 reason 说明网络访问用途，待用户批准后再执行。\n'
      )
    }

    const isCancelled = (): boolean => ctx.toolContext !== undefined ? ctx.toolContext.isCancelled() : false
    try {
      if (remoteName && outPath === '') {
        const rawName = urlTarget.split('?')[0].split('#')[0].split('/').pop() ?? 'downloaded_file'
        outPath = rawName !== '' ? rawName : 'downloaded_file'
      }

      const reqOpts = new WorkspaceHttpRequestOptions()
      reqOpts.url = urlTarget
      reqOpts.headers = headers
      if (dataParts.length > 0) {
        const joinedBody = dataParts.join('&')
        reqOpts.bodyBytes = new util.TextEncoder().encodeInto(joinedBody)
        if (headers['Content-Type'] === undefined && headers['content-type'] === undefined) {
          const trimmedBody = joinedBody.trim()
          headers['Content-Type'] = (trimmedBody.startsWith('{') || trimmedBody.startsWith('['))
            ? 'application/json'
            : 'application/x-www-form-urlencoded'
        }
      }
      reqOpts.method = method !== '' ? method : (headOnly ? 'HEAD' : (dataParts.length > 0 ? 'POST' : 'GET'))

      const resp = await workspace.executeHttpRequest(ctx.sessionId, reqOpts, isCancelled)
      if (failOnHttpError && resp.statusCode >= 400) {
        return new ShellCommandOutput(22, '', `curl: (22) The requested URL returned error: ${resp.statusCode}\n`)
      }

      let headerBlock = ''
      if (includeHeaders || headOnly) {
        const hLines: string[] = [`HTTP/1.1 ${resp.statusCode}`]
        const hKeys = Object.keys(resp.headers)
        for (let k = 0; k < hKeys.length; k++) {
          hLines.push(`${hKeys[k]}: ${resp.headers[hKeys[k]]}`)
        }
        headerBlock = `${hLines.join('\r\n')}\r\n\r\n`
      }

      const formatWriteOut = (): string => {
        if (writeOutFmt === '') return ''
        const ct = resp.headers['content-type'] ?? resp.headers['Content-Type'] ?? ''
        return writeOutFmt
          .replace(/%\{http_code\}/g, `${resp.statusCode}`)
          .replace(/%\{response_code\}/g, `${resp.statusCode}`)
          .replace(/%\{size_download\}/g, `${resp.bodyBytes.byteLength}`)
          .replace(/%\{content_type\}/g, ct)
          .replace(/%\{url_effective\}/g, urlTarget)
      }

      if (outPath !== '' && outPath !== '-') {
        if (headOnly) {
          vfs.writeText(outPath, cwd, headerBlock, false)
        } else if (includeHeaders) {
          const hdrBytes = new util.TextEncoder().encodeInto(headerBlock)
          const merged = new Uint8Array(hdrBytes.byteLength + resp.bodyBytes.byteLength)
          merged.set(hdrBytes, 0)
          merged.set(resp.bodyBytes, hdrBytes.byteLength)
          vfs.writeBytes(outPath, cwd, merged)
        } else {
          vfs.writeBytes(outPath, cwd, resp.bodyBytes)
        }
        const wo = formatWriteOut()
        return new ShellCommandOutput(0, wo, '')
      }

      if (headOnly) {
        return new ShellCommandOutput(0, headerBlock + formatWriteOut(), '')
      }
      const text = decodeWorkspaceText(resp.bodyBytes, 'response.txt')
      if (text === undefined) {
        return new ShellCommandOutput(
          1,
          '',
          `curl: 响应为二进制数据（${resp.bodyBytes.byteLength} 字节），请使用 -o <文件名> 保存到工作区或 /tmp\n`
        )
      }
      return new ShellCommandOutput(0, headerBlock + text + formatWriteOut(), '')
    } catch (err) {
      return new ShellCommandOutput(1, '', `curl: ${err instanceof Error ? err.message : `${err}`}\n`)
    }
  }

  private async cmdWget(
    args: string[],
    cwd: string,
    vfs: TerminalVirtualFs,
    ctx: ShellExecutionContext,
    workspace: PythonWorkspaceService
  ): Promise<ShellCommandOutput> {
    let outPath = ''
    let quiet = false
    let urlTarget = ''
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if ((a === '-O' || a === '--output-document') && i + 1 < args.length) {
        outPath = args[i + 1]
        i += 2
        continue
      }
      if (a === '-q' || a === '--quiet') {
        quiet = true
        i++
        continue
      }
      if (!a.startsWith('-') && urlTarget === '') {
        urlTarget = a
      }
      i++
    }
    if (urlTarget === '') {
      return new ShellCommandOutput(2, '', 'wget: 缺少 HTTP(S) URL 参数\n')
    }
    if (outPath === '-') {
      return await this.cmdCurl([urlTarget], '', cwd, vfs, ctx, workspace)
    }
    if (outPath === '') {
      const rawName = urlTarget.split('?')[0].split('#')[0].split('/').pop() ?? 'index.html'
      outPath = rawName !== '' ? rawName : 'index.html'
    }
    const res = await this.cmdCurl(['-f', '-o', outPath, urlTarget], '', cwd, vfs, ctx, workspace)
    if (res.exitCode === 0 && !quiet) {
      const st = vfs.stat(outPath, cwd)
      return new ShellCommandOutput(0, `Saved '${outPath}' (${st !== null ? st.size : 0} bytes)\n`, '')
    }
    return res
  }

  // ---- Developer Runtimes: `pip`, `python3`, `node`, `sqlite3` ----

  private async cmdPip(
    args: string[],
    cwd: string,
    vfs: TerminalVirtualFs,
    ctx: ShellExecutionContext,
    workspace: PythonWorkspaceService
  ): Promise<ShellCommandOutput> {
    if (args.length === 0 || args[0] === '--version' || args[0] === '-V') {
      return new ShellCommandOutput(0, 'pip 24.0 from /usr/lib/python3.12/site-packages/pip (python 3.12, Pyodide micropip)\n', '')
    }
    const sub = args[0]
    const state = this.loadSessionState(ctx.sessionId)
    const fullAccess = workspace.hasFullAccess(ctx.sessionId)

    if (sub === 'list' || sub === 'freeze') {
      if (state.installedPackages.length === 0) {
        return new ShellCommandOutput(
          0,
          sub === 'list' ? 'Package (Pyodide stdlib + auto-loaded scientific stack active)\n' : '',
          ''
        )
      }
      return new ShellCommandOutput(0, `${state.installedPackages.join('\n')}\n`, '')
    }

    if (sub === 'uninstall') {
      const targets = args.slice(1).filter((a: string): boolean => !a.startsWith('-'))
      state.installedPackages = state.installedPackages.filter((pkg: string): boolean => {
        const base = pkg.split(/[=<>!]/)[0].trim().toLowerCase()
        for (let t = 0; t < targets.length; t++) {
          if (targets[t].trim().toLowerCase() === base) return false
        }
        return true
      })
      this.saveSessionState(ctx.sessionId, state)
      return new ShellCommandOutput(0, `Successfully uninstalled ${targets.join(' ')}\n`, '')
    }

    if (sub === 'install') {
      const specs: string[] = []
      let i = 1
      while (i < args.length) {
        const a = args[i]
        if (a === '-r' && i + 1 < args.length) {
          try {
            const reqText = vfs.readText(args[i + 1], cwd)
            const reqLines = reqText.split(/\r?\n/)
            for (let r = 0; r < reqLines.length; r++) {
              const clean = reqLines[r].split('#')[0].trim()
              if (clean !== '') specs.push(clean)
            }
          } catch (err) {
            return new ShellCommandOutput(1, '', `pip install: 无法读取 ${args[i + 1]}: ${err instanceof Error ? err.message : `${err}`}\n`)
          }
          i += 2
          continue
        }
        if (!a.startsWith('-')) specs.push(a)
        i++
      }
      if (specs.length === 0) {
        return new ShellCommandOutput(1, '', 'pip install: 请指定至少一个包名（如 pip install seaborn pypdf）\n')
      }
      const normalized = normalizePythonPackageSpecs(specs, fullAccess)
      for (let s = 0; s < specs.length; s++) {
        if (!normalized.includes(specs[s].trim())) {
          const hint = !fullAccess && specs[s].startsWith('http')
            ? '（外部 wheel 直链需先通过 request_full_access: true 申请工作区联网权限）'
            : ''
          return new ShellCommandOutput(1, '', `pip install: 不支持的依赖规范 '${specs[s]}'${hint}\n`)
        }
      }
      for (let n = 0; n < normalized.length; n++) {
        const spec = normalized[n]
        const distBase = spec.split(/[=<>!]/)[0].trim().toLowerCase()
        state.installedPackages = state.installedPackages.filter((existing: string): boolean =>
          existing.split(/[=<>!]/)[0].trim().toLowerCase() !== distBase
        )
        state.installedPackages.push(spec)
      }
      if (state.installedPackages.length > 8) {
        state.installedPackages = state.installedPackages.slice(state.installedPackages.length - 8)
      }
      this.saveSessionState(ctx.sessionId, state)
      return new ShellCommandOutput(0, `Successfully registered for session Python runtime: ${normalized.join(', ')}\n`, '')
    }

    return new ShellCommandOutput(1, '', `pip: 不支持的子命令 '${sub}'（支持 install / uninstall / list / freeze）\n`)
  }

  private async cmdPython(
    args: string[],
    stdinData: string,
    cwd: string,
    effectiveEnv: Map<string, string>,
    vfs: TerminalVirtualFs,
    ctx: ShellExecutionContext,
    workspace: PythonWorkspaceService,
    forcedPackages: string[] = []
  ): Promise<ShellCommandOutput> {
    let mode: 'version' | 'code' | 'module' | 'stdin' | 'script' = 'stdin'
    let targetPayload = ''
    let pyArgv: string[] = []

    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-V' || a === '--version') {
        mode = 'version'
        break
      }
      if (a === '-u' || a === '-B' || a === '-S' || a === '-E' || a === '-q' || a === '-I' || a === '-O' || a === '-OO') {
        i++
        continue
      }
      if ((a === '-W' || a === '-X') && i + 1 < args.length) {
        i += 2
        continue
      }
      if (a === '-c') {
        if (i + 1 >= args.length) {
          return new ShellCommandOutput(2, '', 'python3: -c 需要代码字符串参数\n')
        }
        mode = 'code'
        targetPayload = args[i + 1]
        pyArgv = ['-c'].concat(args.slice(i + 2))
        break
      }
      if (a === '-m') {
        if (i + 1 >= args.length) {
          return new ShellCommandOutput(2, '', 'python3: -m 需要模块名称参数\n')
        }
        const modName = args[i + 1]
        const modArgs = args.slice(i + 2)
        if (modName === 'pip') {
          return await this.cmdPip(modArgs, cwd, vfs, ctx, workspace)
        }
        mode = 'module'
        targetPayload = modName
        pyArgv = [modName].concat(modArgs)
        break
      }
      if (a === '-') {
        mode = 'stdin'
        pyArgv = ['-'].concat(args.slice(i + 1))
        break
      }
      if (a.startsWith('-')) {
        i++
        continue
      }
      mode = 'script'
      targetPayload = a
      pyArgv = [a].concat(args.slice(i + 1))
      break
    }

    if (mode === 'version') {
      return new ShellCommandOutput(0, 'Python 3.12 (Pyodide WebAssembly Sandbox)\n', '')
    }

    let scriptVirtualPath = ''
    if (mode === 'script') {
      try {
        const resolved: ResolvedVirtualPath = vfs.resolve(targetPayload, cwd)
        if (!vfs.isFile(targetPayload, cwd)) {
          return new ShellCommandOutput(2, '', `python3: 无法打开文件 '${targetPayload}': 没有那个文件\n`)
        }
        if (resolved.space === 'workspace' || resolved.space === 'tmp') {
          scriptVirtualPath = resolved.virtualPath
        } else {
          // Script resides in `/attachments` or `/etc` — read source and execute inline
          targetPayload = vfs.readText(targetPayload, cwd)
          mode = 'code'
        }
      } catch (err) {
        return new ShellCommandOutput(2, '', `python3: 无法打开文件 '${targetPayload}': ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    } else if (mode === 'stdin' && stdinData.trim() === '') {
      return new ShellCommandOutput(
        0,
        'Python 3.12 (非交互虚拟终端：请使用 python3 script.py、python3 -c "..." 或 python3 - << \'PY\')\n',
        ''
      )
    }

    const fullAccess = ctx.sessionId !== '' && workspace.isReady() && workspace.hasFullAccess(ctx.sessionId)
    const combinedPkgs: string[] = []
    const sessionPkgs = this.getInstalledPackages(ctx.sessionId)
    for (let p = 0; p < sessionPkgs.length; p++) combinedPkgs.push(sessionPkgs[p])
    for (let p = 0; p < ctx.extraPackages.length; p++) combinedPkgs.push(ctx.extraPackages[p])
    for (let p = 0; p < forcedPackages.length; p++) combinedPkgs.push(forcedPackages[p])
    if (mode === 'module' && targetPayload === 'pytest' && !combinedPkgs.includes('pytest')) {
      combinedPkgs.push('pytest')
    }
    const packageSpecs = normalizePythonPackageSpecs(combinedPkgs, fullAccess)

    const envRecord: Record<string, string> = {}
    effectiveEnv.forEach((val: string, key: string) => {
      if (key !== 'PYTHON_OUTPUT_DIR' && key !== 'XCUBE_PYTHON_OUTPUT_DIR' && key !== 'PYTHON_WORKSPACE_DIR') {
        envRecord[key] = val
      }
    })

    const runnerCode = this.buildPythonCliBootstrapCode(
      mode,
      mode === 'script' ? scriptVirtualPath : (mode === 'stdin' ? stdinData : targetPayload),
      cwd,
      pyArgv,
      mode === 'stdin' ? '' : stdinData,
      envRecord
    )

    const mounted = new PyodideWorkspaceRequest(
      vfs.snapshotWorkspaceData(),
      [],
      vfs.snapshotTmpData(),
      cwd
    )

    const pyResult: PyodideRunResult = await getPyodideRuntimeService().run(
      runnerCode,
      undefined,
      packageSpecs,
      mounted,
      ctx.sessionId
    )

    for (let w = 0; w < pyResult.warnings.length; w++) {
      ctx.warnings.push(pyResult.warnings[w])
    }

    if (pyResult.fallback) {
      return new ShellCommandOutput(1, '', `Python 运行时未就绪：${pyResult.error}\n`)
    }

    if (pyResult.workspaceCaptured) {
      try {
        vfs.syncWorkspaceData(pyResult.workspaceFiles)
      } catch (syncErr) {
        ctx.warnings.push(`工作区文件同步失败: ${syncErr instanceof Error ? syncErr.message : `${syncErr}`}`)
      }
    }
    if (pyResult.tmpCaptured) {
      try {
        vfs.syncTmpData(pyResult.tmpFiles)
      } catch (_tmpErr) {
      }
    }

    for (let a = 0; a < pyResult.artifacts.length; a++) {
      ctx.stagedArtifacts.push(pyResult.artifacts[a])
    }

    const outLines = pyResult.stdout.length > 0 ? `${pyResult.stdout.join('\n')}\n` : ''
    let exitCode = pyResult.ok ? 0 : 1
    let errText = ''

    if (!pyResult.ok) {
      errText = pyResult.error.endsWith('\n') ? pyResult.error : `${pyResult.error}\n`
    } else if (pyResult.result.startsWith('__XCUBE_EXIT__:')) {
      const codeStr = pyResult.result.substring('__XCUBE_EXIT__:'.length).trim()
      const parsed = Number.parseInt(codeStr, 10)
      exitCode = Number.isNaN(parsed) ? 1 : parsed
    } else if (mode === 'code' && pyResult.result !== '' && pyResult.result !== 'None' && outLines === '') {
      return new ShellCommandOutput(0, `${pyResult.result}\n`, '')
    }

    return new ShellCommandOutput(exitCode, outLines, errText)
  }

  private buildPythonCliBootstrapCode(
    mode: 'code' | 'module' | 'stdin' | 'script',
    payload: string,
    virtualCwd: string,
    pyArgv: string[],
    stdinText: string,
    extraEnv: Record<string, string>
  ): string {
    const preloadImportsComment = (mode === 'code' || mode === 'stdin') ? payload : ''
    const lines: string[] = []
    if (preloadImportsComment !== '') {
      lines.push('if False:')
      const rawLines = preloadImportsComment.replace(/\r\n/g, '\n').split('\n')
      let addedAny = false
      for (let i = 0; i < rawLines.length; i++) {
        const t = rawLines[i].trim()
        if (t.startsWith('import ') || t.startsWith('from ')) {
          lines.push(`    ${t}`)
          addedAny = true
        }
      }
      if (!addedAny) lines.push('    pass')
    }

    lines.push(
      'import io as _xcube_io',
      'import os as _xcube_os',
      'import runpy as _xcube_runpy',
      'import sys as _xcube_sys',
      'import traceback as _xcube_tb',
      `_xcube_ws_root = globals().get('PYTHON_WORKSPACE_DIR', '/workspace')`,
      `_xcube_vcwd = ${JSON.stringify(virtualCwd)}`,
      '_xcube_target_cwd = _xcube_vcwd if _xcube_os.path.isdir(_xcube_vcwd) else _xcube_ws_root',
      'if _xcube_os.path.isdir(_xcube_target_cwd):',
      '    _xcube_os.chdir(_xcube_target_cwd)',
      'for _xcube_p in (_xcube_target_cwd, _xcube_ws_root, "/workspace"):',
      '    if _xcube_os.path.isdir(_xcube_p) and _xcube_p not in _xcube_sys.path:',
      '        _xcube_sys.path.insert(0, _xcube_p)',
      `_xcube_extra_env = ${JSON.stringify(extraEnv)}`,
      'for _xcube_k, _xcube_v in _xcube_extra_env.items():',
      '    _xcube_os.environ[_xcube_k] = _xcube_v',
      '_xcube_prev_argv = _xcube_sys.argv[:]',
      '_xcube_prev_stdin = _xcube_sys.stdin',
      `_xcube_sys.argv = ${JSON.stringify(pyArgv.length > 0 ? pyArgv : ['python3'])}`,
      `_xcube_sys.stdin = _xcube_io.StringIO(${JSON.stringify(stdinText)})`,
      '_xcube_exit_code = 0',
      'try:'
    )

    if (mode === 'script') {
      lines.push(
        `    _xcube_script_full = ${JSON.stringify(payload)}`,
        '    if not _xcube_os.path.exists(_xcube_script_full) and _xcube_script_full.startswith("/workspace/"):',
        '        _xcube_script_full = _xcube_os.path.join(_xcube_ws_root, _xcube_script_full[len("/workspace/"):])',
        '    _xcube_script_dir = _xcube_os.path.dirname(_xcube_script_full)',
        '    if _xcube_script_dir and _xcube_script_dir not in _xcube_sys.path:',
        '        _xcube_sys.path.insert(0, _xcube_script_dir)',
        '    _xcube_init_g = {k: v for k, v in globals().items() if not k.startswith("_xcube_")}',
        '    _xcube_runpy.run_path(_xcube_script_full, init_globals=_xcube_init_g, run_name="__main__")'
      )
    } else if (mode === 'module') {
      lines.push(
        `    _xcube_runpy.run_module(${JSON.stringify(payload)}, run_name="__main__", alter_sys=True)`
      )
    } else {
      lines.push(
        `    _xcube_src = ${JSON.stringify(payload)}`,
        '    _xcube_exec_g = {k: v for k, v in globals().items() if not k.startswith("_xcube_")}',
        '    _xcube_exec_g["__name__"] = "__main__"',
        '    exec(compile(_xcube_src, "<terminal>", "exec"), _xcube_exec_g)'
      )
    }

    lines.push(
      'except SystemExit as _xcube_se:',
      '    if _xcube_se.code is None or _xcube_se.code is False or _xcube_se.code == 0:',
      '        _xcube_exit_code = 0',
      '    elif isinstance(_xcube_se.code, int):',
      '        _xcube_exit_code = _xcube_se.code',
      '    else:',
      '        print(_xcube_se.code, file=_xcube_sys.stderr)',
      '        _xcube_exit_code = 1',
      'except BaseException:',
      '    _xcube_tb.print_exc()',
      '    _xcube_exit_code = 1',
      'finally:',
      '    _xcube_sys.argv = _xcube_prev_argv',
      '    _xcube_sys.stdin = _xcube_prev_stdin',
      '"__XCUBE_EXIT__:" + str(_xcube_exit_code) if _xcube_exit_code != 0 else ""'
    )
    return lines.join('\n')
  }

  private async cmdNode(
    args: string[],
    stdinData: string,
    cwd: string,
    effectiveEnv: Map<string, string>,
    vfs: TerminalVirtualFs,
    ctx: ShellExecutionContext
  ): Promise<ShellCommandOutput> {
    let mode: 'version' | 'eval' | 'print' | 'check' | 'file' | 'stdin' = 'stdin'
    let codePayload = ''
    let entryFile = ''
    let nodeArgv: string[] = ['node']

    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-v' || a === '--version') {
        mode = 'version'
        break
      }
      if (a === '-e' || a === '--eval') {
        if (i + 1 >= args.length) {
          return new ShellCommandOutput(9, '', 'node: -e requires an argument\n')
        }
        mode = 'eval'
        codePayload = args[i + 1]
        nodeArgv = ['node'].concat(args.slice(i + 2))
        break
      }
      if (a === '-p' || a === '--print' || a === '-pe') {
        if (i + 1 >= args.length) {
          return new ShellCommandOutput(9, '', 'node: -p requires an argument\n')
        }
        mode = 'print'
        codePayload = args[i + 1]
        nodeArgv = ['node'].concat(args.slice(i + 2))
        break
      }
      if (a === '-c' || a === '--check') {
        if (i + 1 >= args.length) {
          return new ShellCommandOutput(9, '', 'node: -c requires a script path\n')
        }
        mode = 'check'
        entryFile = args[i + 1]
        break
      }
      if (a === '-') {
        mode = 'stdin'
        nodeArgv = ['node'].concat(args.slice(i + 1))
        break
      }
      if (a === '--') {
        if (i + 1 < args.length) {
          mode = 'file'
          entryFile = args[i + 1]
          nodeArgv = ['node', entryFile].concat(args.slice(i + 2))
        }
        break
      }
      if (a.startsWith('-')) {
        i++
        continue
      }
      mode = 'file'
      entryFile = a
      nodeArgv = ['node', a].concat(args.slice(i + 1))
      break
    }

    if (mode === 'version') {
      return new ShellCommandOutput(0, 'v20.16.0\n', '')
    }

    const req = new NodeSandboxRequestPayload()
    req.cwd = cwd
    req.stdin = mode === 'stdin' ? '' : stdinData
    req.argv = nodeArgv
    const envObj: Record<string, string> = {}
    effectiveEnv.forEach((v: string, k: string) => {
      envObj[k] = v
    })
    req.env = envObj

    if (mode === 'file' || mode === 'check') {
      const st = vfs.stat(entryFile, cwd)
      if (st === null || st.isDirectory) {
        return new ShellCommandOutput(1, '', `node: Cannot find module '${entryFile}'\n`)
      }
      if (st.space === 'workspace' || st.space === 'tmp') {
        req.mode = mode
        req.entryFile = st.virtualPath
        if (mode === 'check') {
          req.code = vfs.readText(entryFile, cwd)
        }
      } else {
        req.mode = mode === 'check' ? 'check' : 'eval'
        req.code = vfs.readText(entryFile, cwd)
      }
    } else if (mode === 'stdin') {
      if (stdinData.trim() === '') {
        return new ShellCommandOutput(0, 'Welcome to Node.js v20.16.0 (XCube V8 Sandbox: use node script.js or node -e "...")\n', '')
      }
      req.mode = 'eval'
      req.code = stdinData
    } else {
      req.mode = mode
      req.code = codePayload
    }

    req.files = vfs.snapshotWorkspaceData()
    req.tmpFiles = vfs.snapshotTmpData()

    const nodeRes: PyodideRunResult = await getPyodideRuntimeService().runNodeJs(req, ctx.sessionId)
    for (let w = 0; w < nodeRes.warnings.length; w++) {
      ctx.warnings.push(nodeRes.warnings[w])
    }
    if (nodeRes.fallback) {
      return new ShellCommandOutput(1, '', `Node.js 运行时未就绪：${nodeRes.error}\n`)
    }
    if (nodeRes.workspaceCaptured) {
      try {
        vfs.syncWorkspaceData(nodeRes.workspaceFiles)
      } catch (e) {
        ctx.warnings.push(`Node 工作区同步失败: ${e instanceof Error ? e.message : `${e}`}`)
      }
    }
    if (nodeRes.tmpCaptured) {
      try {
        vfs.syncTmpData(nodeRes.tmpFiles)
      } catch (_e) {
      }
    }
    for (let a = 0; a < nodeRes.artifacts.length; a++) {
      ctx.stagedArtifacts.push(nodeRes.artifacts[a])
    }

    const outStr = nodeRes.stdout.length > 0 ? `${nodeRes.stdout.join('\n')}\n` : ''
    const errStr = nodeRes.error !== ''
      ? (nodeRes.error.endsWith('\n') ? nodeRes.error : `${nodeRes.error}\n`)
      : ''
    let exitCode = nodeRes.ok ? 0 : 1
    if (nodeRes.result.startsWith('__XCUBE_EXIT__:')) {
      const parsed = Number.parseInt(nodeRes.result.substring('__XCUBE_EXIT__:'.length), 10)
      if (!Number.isNaN(parsed)) exitCode = parsed
    }
    return new ShellCommandOutput(exitCode, outStr, errStr)
  }

  private async cmdSqlite3(
    args: string[],
    stdinData: string,
    cwd: string,
    effectiveEnv: Map<string, string>,
    vfs: TerminalVirtualFs,
    ctx: ShellExecutionContext,
    workspace: PythonWorkspaceService
  ): Promise<ShellCommandOutput> {
    let outMode = 'list'
    let showHeader = false
    let separator = '|'
    let nullValue = ''
    let bailOnError = false
    let echoSql = false
    const preCmds: string[] = []
    const positional: string[] = []

    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-version' || a === '--version') {
        return new ShellCommandOutput(0, '3.46.0 2024-05-23 (Pyodide C SQLite Engine)\n', '')
      }
      if (a === '-header' || a === '--header') {
        showHeader = true
        i++
        continue
      }
      if (a === '-noheader' || a === '--noheader') {
        showHeader = false
        i++
        continue
      }
      if (a === '-column' || a === '--column') {
        outMode = 'column'
        showHeader = true
        i++
        continue
      }
      if (a === '-box' || a === '--box' || a === '-table' || a === '--table') {
        outMode = 'table'
        showHeader = true
        i++
        continue
      }
      if (a === '-markdown' || a === '--markdown') {
        outMode = 'markdown'
        showHeader = true
        i++
        continue
      }
      if (a === '-csv' || a === '--csv') {
        outMode = 'csv'
        separator = ','
        i++
        continue
      }
      if (a === '-tabs' || a === '--tabs') {
        outMode = 'tabs'
        separator = '\t'
        i++
        continue
      }
      if (a === '-json' || a === '--json') {
        outMode = 'json'
        i++
        continue
      }
      if (a === '-line' || a === '--line') {
        outMode = 'line'
        i++
        continue
      }
      if (a === '-list' || a === '--list') {
        outMode = 'list'
        i++
        continue
      }
      if ((a === '-separator' || a === '--separator') && i + 1 < args.length) {
        separator = decodeShellAnsiC(args[i + 1])
        i += 2
        continue
      }
      if ((a === '-nullvalue' || a === '--nullvalue') && i + 1 < args.length) {
        nullValue = args[i + 1]
        i += 2
        continue
      }
      if (a === '-bail' || a === '--bail') {
        bailOnError = true
        i++
        continue
      }
      if (a === '-echo' || a === '--echo') {
        echoSql = true
        i++
        continue
      }
      if ((a === '-cmd' || a === '--cmd') && i + 1 < args.length) {
        preCmds.push(args[i + 1])
        i += 2
        continue
      }
      if (a === '-batch' || a === '-interactive' || a === '-readonly') {
        i++
        continue
      }
      if (!a.startsWith('-')) {
        positional.push(a)
      }
      i++
    }

    let dbVirtualPath = ':memory:'
    let sqlArgs: string[] = []
    if (positional.length > 0) {
      const dbArg = positional[0]
      sqlArgs = positional.slice(1)
      if (dbArg !== '' && dbArg !== ':memory:') {
        try {
          const resolved = vfs.resolve(dbArg, cwd)
          if (resolved.space !== 'workspace' && resolved.space !== 'tmp') {
            return new ShellCommandOutput(1, '', `sqlite3: 数据库文件必须位于 /workspace 或 /tmp: '${dbArg}'\n`)
          }
          dbVirtualPath = resolved.virtualPath
        } catch (err) {
          return new ShellCommandOutput(1, '', `sqlite3: ${err instanceof Error ? err.message : `${err}`}\n`)
        }
      }
    }

    if (preCmds.length === 0 && sqlArgs.length === 0 && stdinData.trim() === '') {
      return new ShellCommandOutput(
        0,
        'SQLite version 3.46.0 (非交互模式: 请使用 sqlite3 app.db "SQL..." 或 sqlite3 app.db < query.sql)\n',
        ''
      )
    }

    const driverPy = [
      'import csv, io, json, os, sqlite3, sys',
      `_cfg = {`,
      `  "db": ${JSON.stringify(dbVirtualPath)},`,
      `  "mode": ${JSON.stringify(outMode)},`,
      `  "header": ${showHeader ? 'True' : 'False'},`,
      `  "sep": ${JSON.stringify(separator)},`,
      `  "null": ${JSON.stringify(nullValue)},`,
      `  "bail": ${bailOnError ? 'True' : 'False'},`,
      `  "echo": ${echoSql ? 'True' : 'False'},`,
      `  "cmds": ${JSON.stringify(preCmds.concat(sqlArgs))},`,
      `  "stdin": ${JSON.stringify(stdinData)}`,
      `}`,
      'if _cfg["db"] != ":memory:":',
      '    _db_dir = os.path.dirname(_cfg["db"])',
      '    if _db_dir:',
      '        os.makedirs(_db_dir, exist_ok=True)',
      '_conn = sqlite3.connect(_cfg["db"])',
      '_conn.isolation_level = None',
      '_out_sink = sys.stdout',
      '_once_sink = None',
      '_exit_rc = 0',
      'def _write_out(txt):',
      '    global _once_sink, _out_sink',
      '    target = _once_sink if _once_sink is not None else _out_sink',
      '    target.write(txt)',
      '    if _once_sink is not None:',
      '        _once_sink.close()',
      '        _once_sink = None',
      'def _fmt_val(v):',
      '    return _cfg["null"] if v is None else str(v)',
      'def _render_rows(cols, rows):',
      '    if not cols:',
      '        return',
      '    m = _cfg["mode"]',
      '    if m == "json":',
      '        objs = [{cols[i]: r[i] for i in range(len(cols))} for r in rows]',
      '        _write_out(json.dumps(objs, ensure_ascii=False) + "\\n")',
      '        return',
      '    if not rows and not _cfg["header"]:',
      '        return',
      '    if m == "csv":',
      '        buf = io.StringIO()',
      '        w = csv.writer(buf, lineterminator="\\n")',
      '        if _cfg["header"]:',
      '            w.writerow(cols)',
      '        for r in rows:',
      '            w.writerow(["" if v is None else v for v in r])',
      '        _write_out(buf.getvalue())',
      '        return',
      '    if m == "line":',
      '        pad = max(len(c) for c in cols)',
      '        blocks = []',
      '        for r in rows:',
      '            blocks.append("\\n".join(f"{cols[i].rjust(pad)} = {_fmt_val(r[i])}" for i in range(len(cols))))',
      '        if blocks:',
      '            _write_out("\\n\\n".join(blocks) + "\\n")',
      '        return',
      '    srows = [[_fmt_val(v) for v in r] for r in rows]',
      '    if m in ("column", "table", "markdown"):',
      '        widths = [max([len(cols[i])] + [len(sr[i]) for sr in srows]) for i in range(len(cols))]',
      '        if m == "markdown":',
      '            _write_out("| " + " | ".join(cols[i].ljust(widths[i]) for i in range(len(cols))) + " |\\n")',
      '            _write_out("| " + " | ".join("-" * max(3, widths[i]) for i in range(len(cols))) + " |\\n")',
      '            for sr in srows:',
      '                _write_out("| " + " | ".join(sr[i].ljust(widths[i]) for i in range(len(cols))) + " |\\n")',
      '        elif m == "table":',
      '            border = "+-" + "-+-".join("-" * w for w in widths) + "-+\\n"',
      '            _write_out(border)',
      '            _write_out("| " + " | ".join(cols[i].ljust(widths[i]) for i in range(len(cols))) + " |\\n")',
      '            _write_out(border)',
      '            for sr in srows:',
      '                _write_out("| " + " | ".join(sr[i].ljust(widths[i]) for i in range(len(cols))) + " |\\n")',
      '            _write_out(border)',
      '        else:',
      '            if _cfg["header"]:',
      '                _write_out("  ".join(cols[i].ljust(widths[i]) for i in range(len(cols))).rstrip() + "\\n")',
      '                _write_out("  ".join("-" * widths[i] for i in range(len(cols))) + "\\n")',
      '            for sr in srows:',
      '                _write_out("  ".join(sr[i].ljust(widths[i]) for i in range(len(cols))).rstrip() + "\\n")',
      '        return',
      '    sep = "\\t" if m == "tabs" else _cfg["sep"]',
      '    if _cfg["header"]:',
      '        _write_out(sep.join(cols) + "\\n")',
      '    for sr in srows:',
      '        _write_out(sep.join(sr) + "\\n")',
      'def _exec_sql(sql_stmt):',
      '    global _exit_rc',
      '    if not sql_stmt.strip():',
      '        return True',
      '    if _cfg["echo"]:',
      '        _write_out(sql_stmt.strip() + "\\n")',
      '    try:',
      '        cur = _conn.execute(sql_stmt)',
      '        if cur.description:',
      '            cols = [d[0] for d in cur.description]',
      '            _render_rows(cols, cur.fetchall())',
      '        return True',
      '    except Exception as e:',
      '        print(f"Error: {e}", file=sys.stderr)',
      '        _exit_rc = 1',
      '        return not _cfg["bail"]',
      'def _run_dot(line):',
      '    global _out_sink, _once_sink, _exit_rc',
      '    parts = line.strip().split()',
      '    if not parts:',
      '        return True',
      '    cmd = parts[0].lower()',
      '    if cmd in (".quit", ".exit"):',
      '        return False',
      '    if cmd == ".tables":',
      '        q = "SELECT name FROM sqlite_master WHERE type IN (\'table\',\'view\') AND name NOT LIKE \'sqlite_%\'"',
      '        params = ()',
      '        if len(parts) > 1:',
      '            q += " AND name LIKE ?"',
      '            params = (parts[1],)',
      '        names = [r[0] for r in _conn.execute(q + " ORDER BY name", params).fetchall()]',
      '        if names:',
      '            _write_out("  ".join(names) + "\\n")',
      '    elif cmd == ".schema":',
      '        q = "SELECT sql FROM sqlite_master WHERE sql IS NOT NULL AND name NOT LIKE \'sqlite_%\'"',
      '        params = ()',
      '        if len(parts) > 1:',
      '            q += " AND name LIKE ?"',
      '            params = (parts[1],)',
      '        for (sql_txt,) in _conn.execute(q, params).fetchall():',
      '            _write_out(sql_txt.rstrip(";") + ";\\n")',
      '    elif cmd == ".dump":',
      '        for dline in _conn.iterdump():',
      '            _write_out(dline + "\\n")',
      '    elif cmd == ".headers" and len(parts) > 1:',
      '        _cfg["header"] = parts[1].lower() in ("on", "1", "true", "yes")',
      '    elif cmd == ".mode" and len(parts) > 1:',
      '        _cfg["mode"] = "table" if parts[1].lower() == "box" else parts[1].lower()',
      '        if _cfg["mode"] in ("column", "table", "markdown"):',
      '            _cfg["header"] = True',
      '    elif cmd == ".separator" and len(parts) > 1:',
      '        _cfg["sep"] = parts[1]',
      '    elif cmd == ".nullvalue" and len(parts) > 1:',
      '        _cfg["null"] = parts[1]',
      '    elif cmd == ".databases":',
      '        for row in _conn.execute("PRAGMA database_list").fetchall():',
      '            _write_out(f"{row[1]}: {row[2] or \':memory:\'}\\n")',
      '    elif cmd == ".output":',
      '        if _out_sink is not sys.stdout:',
      '            _out_sink.close()',
      '        if len(parts) > 1 and parts[1] != "stdout":',
      '            _out_sink = open(parts[1], "w", encoding="utf-8")',
      '        else:',
      '            _out_sink = sys.stdout',
      '    elif cmd == ".once" and len(parts) > 1:',
      '        _once_sink = open(parts[1], "w", encoding="utf-8")',
      '    elif cmd == ".read" and len(parts) > 1:',
      '        with open(parts[1], "r", encoding="utf-8") as rf:',
      '            _process_block(rf.read())',
      '    elif cmd == ".import" and len(parts) >= 3:',
      '        csv_path, tbl = parts[1], parts[2]',
      '        delim = "," if _cfg["mode"] == "csv" else _cfg["sep"]',
      '        with open(csv_path, "r", encoding="utf-8") as cf:',
      '            rdr = list(csv.reader(cf, delimiter=delim))',
      '        if rdr:',
      '            exists = _conn.execute("SELECT 1 FROM sqlite_master WHERE type=\'table\' AND name=?", (tbl,)).fetchone()',
      '            start_i = 0',
      '            if not exists:',
      '                cols_def = ", ".join(f\'"{h}" TEXT\' for h in rdr[0])',
      '                _conn.execute(f\'CREATE TABLE "{tbl}" ({cols_def})\')',
      '                start_i = 1',
      '            if len(rdr) > start_i:',
      '                ph = ", ".join("?" for _ in rdr[start_i])',
      '                _conn.executemany(f\'INSERT INTO "{tbl}" VALUES ({ph})\', rdr[start_i:])',
      '    return True',
      'def _process_block(text):',
      '    buf = ""',
      '    for raw_ln in text.splitlines():',
      '        stripped = raw_ln.strip()',
      '        if not buf and stripped.startswith("."):',
      '            if not _run_dot(stripped):',
      '                return False',
      '            continue',
      '        if not buf and (not stripped or stripped.startswith("--")):',
      '            continue',
      '        buf += raw_ln + "\\n"',
      '        if sqlite3.complete_statement(buf):',
      '            stmt = buf',
      '            buf = ""',
      '            if not _exec_sql(stmt):',
      '                return False',
      '    if buf.strip():',
      '        stmt = buf.strip()',
      '        if not stmt.endswith(";"):',
      '            stmt += ";"',
      '        return _exec_sql(stmt)',
      '    return True',
      'for _item in _cfg["cmds"]:',
      '    if not _process_block(_item):',
      '        break',
      'else:',
      '    if _cfg["stdin"].strip():',
      '        _process_block(_cfg["stdin"])',
      'if _out_sink is not sys.stdout:',
      '    _out_sink.close()',
      '_conn.close()',
      'if _exit_rc != 0:',
      '    sys.exit(_exit_rc)'
    ].join('\n')

    return await this.cmdPython(['-c', driverPy], '', cwd, effectiveEnv, vfs, ctx, workspace)
  }

  // ---- Session State Persistence ----

  private cloneChangesForPersistence(changes: WorkspaceFileChange[]): WorkspaceFileChange[] {
    const out: WorkspaceFileChange[] = []
    for (let i = 0; i < changes.length; i++) {
      const src = changes[i]
      const copy = new WorkspaceFileChange()
      copy.path = src.path
      copy.kind = src.kind
      copy.binary = src.binary
      copy.mimeType = src.mimeType
      copy.beforeSize = src.beforeSize
      copy.afterSize = src.afterSize
      copy.addedLines = src.addedLines
      copy.removedLines = src.removedLines
      if (src.diffPreview.length > MAX_PERSISTED_DIFF_CHARS) {
        copy.diffPreview = `${src.diffPreview.substring(0, MAX_PERSISTED_DIFF_CHARS)}\n... (diff truncated)`
        copy.diffTruncated = true
      } else {
        copy.diffPreview = src.diffPreview
        copy.diffTruncated = src.diffTruncated
      }
      out.push(copy)
    }
    return out
  }

  private appendSessionRecord(sessionId: string, record: WorkspaceTerminalRecord): void {
    const state = this.loadSessionState(sessionId)
    state.records.push(record)
    if (state.records.length > MAX_PERSISTED_TERMINAL_RECORDS) {
      state.records = state.records.slice(state.records.length - MAX_PERSISTED_TERMINAL_RECORDS)
    }
    this.saveSessionState(sessionId, state)
  }

  private loadSessionState(sessionId: string): PersistedTerminalState {
    const key = sessionId.trim()
    if (key === '') {
      return new PersistedTerminalState()
    }
    const cached = this.stateCache.get(key)
    if (cached !== undefined) {
      return cached
    }
    const state = new PersistedTerminalState()
    const ws = getPythonWorkspaceService()
    const raw = ws.isReady() ? ws.readTerminalStateJson(key) : ''
    if (raw.trim() !== '') {
      try {
        const parsed = JSON.parse(raw) as PersistedTerminalState
        if (Array.isArray(parsed.installedPackages)) {
          state.installedPackages = parsed.installedPackages.filter((item: string): boolean => typeof item === 'string')
        }
        if (Array.isArray(parsed.records)) {
          state.records = parsed.records
        }
        if (typeof parsed.cwd === 'string' && parsed.cwd.trim() !== '') {
          state.cwd = parsed.cwd.trim()
        }
        if (typeof parsed.oldPwd === 'string' && parsed.oldPwd.trim() !== '') {
          state.oldPwd = parsed.oldPwd.trim()
        }
        if (parsed.exportedEnv !== undefined && parsed.exportedEnv !== null && typeof parsed.exportedEnv === 'object') {
          state.exportedEnv = parsed.exportedEnv
        }
        if (parsed.aliases !== undefined && parsed.aliases !== null && typeof parsed.aliases === 'object') {
          state.aliases = parsed.aliases
        }
        if (parsed.fileModes !== undefined && parsed.fileModes !== null && typeof parsed.fileModes === 'object') {
          state.fileModes = parsed.fileModes
        }
        if (Array.isArray(parsed.commandHistory)) {
          state.commandHistory = parsed.commandHistory.filter((item: string): boolean => typeof item === 'string')
        }
      } catch (_err) {
      }
    }
    this.stateCache.set(key, state)
    return state
  }

  private saveSessionState(sessionId: string, state: PersistedTerminalState): void {
    const key = sessionId.trim()
    if (key === '') {
      return
    }
    this.stateCache.set(key, state)
    const ws = getPythonWorkspaceService()
    if (ws.isReady()) {
      ws.writeTerminalStateJson(key, JSON.stringify(state))
    }
  }
}

export function getWorkspaceTerminalService(): WorkspaceTerminalService {
  return WorkspaceTerminalService.getInstance()
}
