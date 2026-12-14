import { util } from '@kit.ArkTS'
import { AttachmentType, MessageAttachment } from '../models/ChatModels'
import { getAttachmentStorageService } from './AttachmentStorageService'
import {
  getDocumentAttachmentRegistryService,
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
  PythonWorkspaceService
} from './PythonWorkspaceService'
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

const VIRTUAL_WORKSPACE_ROOT: string = '/workspace'
const VIRTUAL_OUTPUT_ROOT: string = '/output'
const VIRTUAL_ATTACHMENTS_ROOT: string = '/attachments'
const MAX_STDOUT_CHARACTERS: number = 48000
const MAX_PERSISTED_TERMINAL_RECORDS: number = 50
const MAX_PERSISTED_RECORD_OUTPUT_CHARS: number = 6000
const MAX_PERSISTED_DIFF_CHARS: number = 2400

const UNSUPPORTED_NATIVE_BINARIES: string[] = [
  'bash', 'sh', 'zsh', 'fish', 'git', 'node', 'npm', 'npx', 'pnpm', 'yarn', 'bun', 'deno',
  'gcc', 'g++', 'clang', 'make', 'cmake', 'cargo', 'rustc', 'go', 'java', 'javac', 'mvn', 'gradle',
  'apt', 'apt-get', 'yum', 'dnf', 'apk', 'brew', 'conda', 'poetry', 'uv',
  'docker', 'kubectl', 'ssh', 'scp', 'rsync', ' ping', 'ping', 'nc', 'netstat', 'lsof', 'ps', 'top', 'kill', 'sudo', 'su',
  'tar', 'unzip', 'zip', 'gzip', 'gunzip', 'jq', 'awk'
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

// ---- Virtual Shell AST ----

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

  hasUnquotedGlob(): boolean {
    for (let i = 0; i < this.pieces.length; i++) {
      if (this.pieces[i].quoteMode === 'none') {
        const text = this.pieces[i].text
        if (text.includes('*') || text.includes('?')) {
          return true
        }
      }
    }
    return false
  }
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

class StageOutput {
  exitCode: number = 0
  stdout: string = ''
  stderr: string = ''

  constructor(exitCode: number = 0, stdout: string = '', stderr: string = '') {
    this.exitCode = exitCode
    this.stdout = stdout
    this.stderr = stderr
  }
}

class ShellRuntimeContext {
  sessionId: string = ''
  cwd: string = ''
  env: Map<string, string> = new Map()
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

// ---- Pure Shell Parser ----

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
    while (cursor < line.length) {
      const ch = line.charAt(cursor)
      if (ch === ' ' || ch === '\t' || ch === ';' || ch === '&' || ch === '|' || ch === '>' || ch === '<') {
        break
      }
      if (ch === '\\' && cursor + 1 < line.length) {
        quoted = true
        cursor++
        delimiter += line.charAt(cursor)
        cursor++
        continue
      }
      if (ch === '\'' || ch === '"') {
        quoted = true
        const q = ch
        cursor++
        while (cursor < line.length && line.charAt(cursor) !== q) {
          delimiter += line.charAt(cursor)
          cursor++
        }
        if (cursor < line.length) {
          cursor++
        }
        continue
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

function splitScriptIntoLogicalLines(script: string): LogicalLineItem[] {
  const normalized = script.replace(/\r\n/g, '\n')
  const rawLines = normalized.split('\n')
  const items: LogicalLineItem[] = []
  let lineIdx = 0
  let heredocCounter = 0

  while (lineIdx < rawLines.length) {
    let buffer = ''
    let inSingle = false
    let inDouble = false
    let pendingContinuation = true

    while (lineIdx < rawLines.length && pendingContinuation) {
      const physical = rawLines[lineIdx]
      lineIdx++
      let i = 0
      let escapedAtEnd = false
      while (i < physical.length) {
        const ch = physical.charAt(i)
        if (inSingle) {
          if (ch === '\'') {
            inSingle = false
          }
          i++
          continue
        }
        if (inDouble) {
          if (ch === '\\' && i + 1 < physical.length) {
            i += 2
            continue
          }
          if (ch === '"') {
            inDouble = false
          }
          i++
          continue
        }
        if (ch === '\\') {
          if (i === physical.length - 1) {
            escapedAtEnd = true
            break
          }
          i += 2
          continue
        }
        if (ch === '\'') {
          inSingle = true
          i++
          continue
        }
        if (ch === '"') {
          inDouble = true
          i++
          continue
        }
        if (ch === '#' && (i === 0 || physical.charAt(i - 1) === ' ' || physical.charAt(i - 1) === '\t')) {
          break
        }
        i++
      }

      if (escapedAtEnd && !inSingle && !inDouble) {
        buffer += physical.substring(0, physical.length - 1)
        pendingContinuation = true
        continue
      }

      buffer += (buffer !== '' ? '\n' : '') + physical
      if (inSingle || inDouble) {
        pendingContinuation = true
        continue
      }
      const trimmedRight = buffer.trimEnd()
      if (trimmedRight.endsWith('&&') || trimmedRight.endsWith('||') ||
        (trimmedRight.endsWith('|') && !trimmedRight.endsWith('||'))) {
        pendingContinuation = true
        continue
      }
      pendingContinuation = false
    }

    if (buffer.trim() === '') {
      continue
    }

    // Scan buffer for heredoc operators outside quotes & comments, and consume their bodies immediately.
    const item = new LogicalLineItem()
    let rewritten = ''
    let sSingle = false
    let sDouble = false
    const queuedSpecs: HeredocSpec[] = []
    let pos = 0
    while (pos < buffer.length) {
      const ch = buffer.charAt(pos)
      if (sSingle) {
        rewritten += ch
        if (ch === '\'') {
          sSingle = false
        }
        pos++
        continue
      }
      if (sDouble) {
        rewritten += ch
        if (ch === '\\' && pos + 1 < buffer.length) {
          rewritten += buffer.charAt(pos + 1)
          pos += 2
          continue
        }
        if (ch === '"') {
          sDouble = false
        }
        pos++
        continue
      }
      if (ch === '\\' && pos + 1 < buffer.length) {
        rewritten += ch + buffer.charAt(pos + 1)
        pos += 2
        continue
      }
      if (ch === '\'') {
        sSingle = true
        rewritten += ch
        pos++
        continue
      }
      if (ch === '"') {
        sDouble = true
        rewritten += ch
        pos++
        continue
      }
      if (ch === '#' && (pos === 0 || buffer.charAt(pos - 1) === ' ' || buffer.charAt(pos - 1) === '\t' ||
        buffer.charAt(pos - 1) === '\n')) {
        while (pos < buffer.length && buffer.charAt(pos) !== '\n') {
          pos++
        }
        continue
      }
      const matched = matchHeredocHeader(buffer, pos)
      if (matched !== null) {
        const id = `__XCUBE_HD_${heredocCounter++}__`
        matched.spec.id = id
        queuedSpecs.push(matched.spec)
        item.heredocs.set(id, matched.spec)
        rewritten += ` << ${id} `
        pos = matched.nextIndex
        continue
      }
      rewritten += ch
      pos++
    }

    for (let q = 0; q < queuedSpecs.length; q++) {
      const spec = queuedSpecs[q]
      const bodyLines: string[] = []
      while (lineIdx < rawLines.length) {
        const candidate = rawLines[lineIdx]
        lineIdx++
        const checkLine = spec.stripTabs ? candidate.replace(/^\t+/, '') : candidate
        if (checkLine === spec.delimiter) {
          break
        }
        bodyLines.push(spec.stripTabs ? candidate.replace(/^\t+/, '') : candidate)
      }
      spec.body = bodyLines.length > 0 ? `${bodyLines.join('\n')}\n` : ''
    }

    item.line = rewritten
    if (item.line.trim() !== '') {
      items.push(item)
    }
  }

  return items
}

function decodeAnsiCQuote(raw: string): string {
  let out = ''
  let i = 0
  while (i < raw.length) {
    const ch = raw.charAt(i)
    if (ch !== '\\' || i + 1 >= raw.length) {
      out += ch
      i++
      continue
    }
    const next = raw.charAt(i + 1)
    if (next === 'n') {
      out += '\n'
    } else if (next === 't') {
      out += '\t'
    } else if (next === 'r') {
      out += '\r'
    } else if (next === '\\') {
      out += '\\'
    } else if (next === '\'') {
      out += '\''
    } else if (next === '"') {
      out += '"'
    } else {
      out += next
    }
    i += 2
  }
  return out
}

function tokenizeLogicalLine(line: string, heredocs: Map<string, HeredocSpec>): RawToken[] {
  const tokens: RawToken[] = []
  let i = 0
  let currentWord: ShellWord | null = null

  const flushWord = (): void => {
    if (currentWord !== null && currentWord.pieces.length > 0) {
      const tok = new RawToken()
      tok.isOp = false
      tok.word = currentWord
      tokens.push(tok)
    }
    currentWord = null
  }

  const pushOp = (op: string, hd?: HeredocSpec): void => {
    flushWord()
    const tok = new RawToken()
    tok.isOp = true
    tok.op = op
    tok.heredoc = hd
    tokens.push(tok)
  }

  while (i < line.length) {
    const ch = line.charAt(i)
    if (ch === ' ' || ch === '\t') {
      flushWord()
      i++
      continue
    }
    if (ch === '\n' || ch === ';') {
      pushOp(';')
      i++
      continue
    }
    if (ch === '#' && currentWord === null) {
      while (i < line.length && line.charAt(i) !== '\n') {
        i++
      }
      continue
    }
    if (line.substring(i, i + 4) === '2>&1' && currentWord === null) {
      pushOp('2>&1')
      i += 4
      continue
    }
    if (line.substring(i, i + 3) === '2>>' && currentWord === null) {
      pushOp('2>>')
      i += 3
      continue
    }
    if (line.substring(i, i + 2) === '2>' && currentWord === null) {
      pushOp('2>')
      i += 2
      continue
    }
    if (line.substring(i, i + 2) === '&>' && currentWord === null) {
      pushOp('&>')
      i += 2
      continue
    }
    if (line.substring(i, i + 2) === '&&') {
      pushOp('&&')
      i += 2
      continue
    }
    if (line.substring(i, i + 2) === '||') {
      pushOp('||')
      i += 2
      continue
    }
    if (ch === '|') {
      pushOp('|')
      i++
      continue
    }
    if (line.substring(i, i + 2) === '>>') {
      pushOp('>>')
      i += 2
      continue
    }
    if (line.substring(i, i + 2) === '<<') {
      i += 2
      while (i < line.length && (line.charAt(i) === ' ' || line.charAt(i) === '\t')) {
        i++
      }
      let id = ''
      while (i < line.length && line.charAt(i) !== ' ' && line.charAt(i) !== '\t' && line.charAt(i) !== '\n') {
        id += line.charAt(i)
        i++
      }
      pushOp('<<', heredocs.get(id))
      continue
    }
    if (ch === '>') {
      pushOp('>')
      i++
      continue
    }
    if (ch === '<') {
      pushOp('<')
      i++
      continue
    }

    if (currentWord === null) {
      currentWord = new ShellWord()
    }

    // ANSI-C quoting $'...'
    if (ch === '$' && i + 1 < line.length && line.charAt(i + 1) === '\'') {
      i += 2
      let raw = ''
      while (i < line.length && line.charAt(i) !== '\'') {
        if (line.charAt(i) === '\\' && i + 1 < line.length) {
          raw += line.charAt(i) + line.charAt(i + 1)
          i += 2
          continue
        }
        raw += line.charAt(i)
        i++
      }
      if (i < line.length && line.charAt(i) === '\'') {
        i++
      }
      currentWord.pieces.push(new WordPiece(decodeAnsiCQuote(raw), 'single'))
      continue
    }

    if (ch === '\'') {
      i++
      let lit = ''
      while (i < line.length && line.charAt(i) !== '\'') {
        lit += line.charAt(i)
        i++
      }
      if (i < line.length && line.charAt(i) === '\'') {
        i++
      }
      currentWord.pieces.push(new WordPiece(lit, 'single'))
      continue
    }

    if (ch === '"') {
      i++
      let dbl = ''
      while (i < line.length && line.charAt(i) !== '"') {
        if (line.charAt(i) === '\\' && i + 1 < line.length) {
          const nxt = line.charAt(i + 1)
          if (nxt === '"' || nxt === '\\' || nxt === '$' || nxt === '`') {
            dbl += nxt
            i += 2
            continue
          }
        }
        dbl += line.charAt(i)
        i++
      }
      if (i < line.length && line.charAt(i) === '"') {
        i++
      }
      currentWord.pieces.push(new WordPiece(dbl, 'double'))
      continue
    }

    let plain = ''
    while (i < line.length) {
      const c = line.charAt(i)
      if (c === ' ' || c === '\t' || c === '\n' || c === ';' || c === '|' || c === '&' ||
        c === '>' || c === '<' || c === '\'' || c === '"') {
        break
      }
      if (c === '$' && i + 1 < line.length && line.charAt(i + 1) === '\'') {
        break
      }
      if (c === '\\' && i + 1 < line.length) {
        // Quoted character shouldn't trigger globbing
        if (plain !== '') {
          currentWord.pieces.push(new WordPiece(plain, 'none'))
          plain = ''
        }
        currentWord.pieces.push(new WordPiece(line.charAt(i + 1), 'single'))
        i += 2
        continue
      }
      plain += c
      i++
    }
    if (plain !== '') {
      currentWord.pieces.push(new WordPiece(plain, 'none'))
    }
  }

  flushWord()
  return tokens
}

function trySplitAssignment(word: ShellWord): ShellAssignment | null {
  if (word.pieces.length === 0 || word.pieces[0].quoteMode !== 'none') {
    return null
  }
  const firstText = word.pieces[0].text
  const eqIndex = firstText.indexOf('=')
  if (eqIndex <= 0) {
    return null
  }
  const name = firstText.substring(0, eqIndex)
  if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(name)) {
    return null
  }
  const valueWord = new ShellWord()
  const afterEq = firstText.substring(eqIndex + 1)
  if (afterEq !== '' || word.pieces.length === 1) {
    valueWord.pieces.push(new WordPiece(afterEq, 'none'))
  }
  for (let i = 1; i < word.pieces.length; i++) {
    valueWord.pieces.push(word.pieces[i])
  }
  return new ShellAssignment(name, valueWord)
}

export function parseVirtualShellScript(script: string): VirtualShellChainNode[] {
  const logicalLines = splitScriptIntoLogicalLines(script)
  const nodes: VirtualShellChainNode[] = []

  for (let l = 0; l < logicalLines.length; l++) {
    const tokens = tokenizeLogicalLine(logicalLines[l].line, logicalLines[l].heredocs)
    let condition: '' | ';' | '&&' | '||' = nodes.length === 0 ? '' : ';'
    let currentPipeline: VirtualShellStage[] = []
    let currentStage = new VirtualShellStage()

    const stageHasContent = (st: VirtualShellStage): boolean => {
      return st.words.length > 0 || st.assignments.length > 0 || st.redirections.length > 0
    }

    const flushPipeline = (): void => {
      if (stageHasContent(currentStage)) {
        currentPipeline.push(currentStage)
        currentStage = new VirtualShellStage()
      }
      if (currentPipeline.length > 0) {
        const node = new VirtualShellChainNode()
        node.condition = condition
        node.pipeline = currentPipeline
        nodes.push(node)
        currentPipeline = []
      }
    }

    let t = 0
    while (t < tokens.length) {
      const tok = tokens[t]
      if (!tok.isOp) {
        if (currentStage.words.length === 0) {
          const assign = trySplitAssignment(tok.word)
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
      if (op === ';' || op === '&&' || op === '||') {
        flushPipeline()
        condition = op as ';' | '&&' | '||'
        t++
        continue
      }
      if (op === '|') {
        if (stageHasContent(currentStage)) {
          currentPipeline.push(currentStage)
        }
        currentStage = new VirtualShellStage()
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
    if (trimmed === '' || trimmed.startsWith('#')) {
      continue
    }
    if (/^(import\s+[A-Za-z0-9_.,\s]+|from\s+[A-Za-z0-9_.]+\s+import\s+.+|def\s+[A-Za-z_][A-Za-z0-9_]*\s*\(|class\s+[A-Za-z_][A-Za-z0-9_]*[\s(:]|print\s*\(|async\s+def\s+)/.test(trimmed)) {
      return true
    }
    if (/^[A-Za-z_][A-Za-z0-9_]*\s*=\s*(?:open|pd\.|np\.|plt\.|FPDF|Image\.|\[|\{|f?["']|[0-9])/.test(trimmed) &&
      lines.length > 1) {
      return true
    }
    return false
  }
  return false
}

// ---- Environment & Globbing ----

function expandEnvVariablesInText(text: string, env: Map<string, string>): string {
  return text.replace(/\$\{([A-Za-z_][A-Za-z0-9_]*)\}|\$([A-Za-z_][A-Za-z0-9_]*)/g,
    (_full: string, braced?: string, plain?: string): string => {
      const key = braced !== undefined && braced !== '' ? braced : (plain ?? '')
      return env.get(key) ?? ''
    })
}

function expandShellWordToString(word: ShellWord, env: Map<string, string>): string {
  let out = ''
  for (let i = 0; i < word.pieces.length; i++) {
    const piece = word.pieces[i]
    if (piece.quoteMode === 'single') {
      out += piece.text
    } else {
      out += expandEnvVariablesInText(piece.text, env)
    }
  }
  return out
}

function globToRegExp(pattern: string): RegExp {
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

class ResolvedVirtualTarget {
  space: 'workspace' | 'output' | 'attachments' | 'devnull' = 'workspace'
  relativePath: string = ''
}

class VirtualAttachmentEntry {
  virtualName: string = ''
  sanitizedWorkspaceName: string = ''
  attachment: RegisteredDocumentAttachment

  constructor(virtualName: string, sanitizedWorkspaceName: string, attachment: RegisteredDocumentAttachment) {
    this.virtualName = virtualName
    this.sanitizedWorkspaceName = sanitizedWorkspaceName
    this.attachment = attachment
  }
}

export function sanitizeAttachmentWorkspaceFileName(rawName: string, fallbackId: string): string {
  const trimmedName = rawName.trim()
  const baseSource = trimmedName !== '' ? trimmedName : (fallbackId.trim() !== '' ? fallbackId.trim() : 'attachment')
  const slashIdx = Math.max(baseSource.lastIndexOf('/'), baseSource.lastIndexOf('\\'))
  let fileName = slashIdx >= 0 ? baseSource.substring(slashIdx + 1) : baseSource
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

function listSessionVirtualAttachments(sessionId: string): VirtualAttachmentEntry[] {
  if (sessionId.trim() === '') {
    return []
  }
  const inputList = getDocumentAttachmentRegistryService().listInputAttachments(sessionId)
  const entries: VirtualAttachmentEntry[] = []
  const usedVirtualNames = new Set<string>()
  // 倒序分配优先名，让最新上传的同名附件直接使用原文件名，旧同名附件加上 id 前缀消歧
  const assignedNames: string[] = new Array<string>(inputList.length)
  for (let i = inputList.length - 1; i >= 0; i--) {
    const att = inputList[i]
    const clean = sanitizeAttachmentWorkspaceFileName(att.name, att.attachmentId)
    let candidate = clean
    if (usedVirtualNames.has(candidate)) {
      const safeId = sanitizeAttachmentWorkspaceFileName(att.attachmentId, `att_${i}`)
      candidate = `${safeId}__${clean}`
    }
    usedVirtualNames.add(candidate)
    assignedNames[i] = candidate
  }
  for (let i = 0; i < inputList.length; i++) {
    const att = inputList[i]
    const clean = sanitizeAttachmentWorkspaceFileName(att.name, att.attachmentId)
    entries.push(new VirtualAttachmentEntry(assignedNames[i], clean, att))
  }
  return entries
}

function resolveSessionVirtualAttachment(sessionId: string, rawSelector: string): VirtualAttachmentEntry | null {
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
    const clean = sanitizeAttachmentWorkspaceFileName(direct.name, direct.attachmentId)
    return new VirtualAttachmentEntry(clean, clean, direct)
  }
  return null
}

function resolveVirtualPath(rawInput: string, currentCwdRelative: string): ResolvedVirtualTarget {
  const result = new ResolvedVirtualTarget()
  const trimmed = rawInput.trim().replace(/\\/g, '/')
  if (trimmed === '/dev/null') {
    result.space = 'devnull'
    return result
  }
  if (trimmed === VIRTUAL_OUTPUT_ROOT || trimmed.startsWith(`${VIRTUAL_OUTPUT_ROOT}/`)) {
    result.space = 'output'
    const sub = trimmed === VIRTUAL_OUTPUT_ROOT ? '' : trimmed.substring(VIRTUAL_OUTPUT_ROOT.length + 1)
    result.relativePath = sub === '' ? '' : normalizePythonWorkspacePath(sub)
    return result
  }
  if (trimmed === VIRTUAL_ATTACHMENTS_ROOT || trimmed.startsWith(`${VIRTUAL_ATTACHMENTS_ROOT}/`)) {
    result.space = 'attachments'
    const sub = trimmed === VIRTUAL_ATTACHMENTS_ROOT
      ? ''
      : trimmed.substring(VIRTUAL_ATTACHMENTS_ROOT.length + 1).replace(/^\/+|\/+$/g, '')
    if (sub !== '') {
      const parts = sub.split('/')
      for (let i = 0; i < parts.length; i++) {
        if (parts[i] === '..') {
          throw new Error(`权限拒绝: 路径不能越过附件挂载目录 ${VIRTUAL_ATTACHMENTS_ROOT}`)
        }
      }
    }
    result.relativePath = sub
    return result
  }

  let candidate = trimmed
  if (candidate === '' || candidate === '~' || candidate === VIRTUAL_WORKSPACE_ROOT) {
    result.space = 'workspace'
    result.relativePath = ''
    return result
  }
  if (candidate.startsWith('~/')) {
    candidate = candidate.substring(2)
  } else if (candidate.startsWith(`${VIRTUAL_WORKSPACE_ROOT}/`)) {
    candidate = candidate.substring(VIRTUAL_WORKSPACE_ROOT.length + 1)
  } else if (candidate.startsWith('/tmp/xcube-python-workspace')) {
    candidate = candidate.substring('/tmp/xcube-python-workspace'.length).replace(/^\/+/, '')
  } else if (candidate.startsWith('/tmp/xcube-python-output')) {
    result.space = 'output'
    const sub = candidate.substring('/tmp/xcube-python-output'.length).replace(/^\/+/, '')
    result.relativePath = sub === '' ? '' : normalizePythonWorkspacePath(sub)
    return result
  } else if (candidate.startsWith('/')) {
    throw new Error(`权限拒绝: 沙箱不支持访问外部绝对路径 ${trimmed}（工作区根目录为 ${VIRTUAL_WORKSPACE_ROOT}，输入附件目录为 ${VIRTUAL_ATTACHMENTS_ROOT}）`)
  } else if (currentCwdRelative !== '') {
    candidate = `${currentCwdRelative}/${candidate}`
  }

  const rawSegments = candidate.split('/')
  const resolved: string[] = []
  for (let i = 0; i < rawSegments.length; i++) {
    const seg = rawSegments[i]
    if (seg === '' || seg === '.') {
      continue
    }
    if (seg === '..') {
      if (resolved.length === 0) {
        throw new Error(`权限拒绝: 路径不能越过工作区根目录 ${VIRTUAL_WORKSPACE_ROOT}`)
      }
      resolved.pop()
      continue
    }
    resolved.push(seg)
  }

  result.space = 'workspace'
  result.relativePath = resolved.length === 0 ? '' : normalizePythonWorkspacePath(resolved.join('/'))
  return result
}

function formatVirtualCwd(relativeCwd: string): string {
  return relativeCwd === '' ? VIRTUAL_WORKSPACE_ROOT : `${VIRTUAL_WORKSPACE_ROOT}/${relativeCwd}`
}

function expandShellWords(
  words: ShellWord[],
  ctx: ShellRuntimeContext,
  workspace: PythonWorkspaceService
): string[] {
  if (words.length === 0) {
    return []
  }
  const expanded: string[] = []
  let cachedEntries: string[] | null = null

  const getAllEntries = (): string[] => {
    if (cachedEntries !== null) {
      return cachedEntries
    }
    const entries: string[] = []
    const files = workspace.listFiles(ctx.sessionId)
    const dirs = workspace.listDirectories(ctx.sessionId)
    for (let i = 0; i < dirs.length; i++) {
      entries.push(dirs[i])
    }
    for (let i = 0; i < files.length; i++) {
      entries.push(files[i].path)
    }
    entries.sort((a: string, b: string): number => a.localeCompare(b))
    cachedEntries = entries
    return entries
  }

  for (let i = 0; i < words.length; i++) {
    const word = words[i]
    const value = expandShellWordToString(word, ctx.env)
    if (i === 0 || !word.hasUnquotedGlob()) {
      expanded.push(value)
      continue
    }
    let patternRel = value.replace(/\\/g, '/')
    if (patternRel.startsWith(`${VIRTUAL_ATTACHMENTS_ROOT}/`)) {
      const subPattern = patternRel.substring(VIRTUAL_ATTACHMENTS_ROOT.length + 1)
      const attRegex = globToRegExp(subPattern)
      const attEntries = listSessionVirtualAttachments(ctx.sessionId)
      const attMatches: string[] = []
      for (let a = 0; a < attEntries.length; a++) {
        if (attRegex.test(attEntries[a].virtualName)) {
          attMatches.push(`${VIRTUAL_ATTACHMENTS_ROOT}/${attEntries[a].virtualName}`)
        }
      }
      if (attMatches.length > 0) {
        for (let m = 0; m < attMatches.length; m++) {
          expanded.push(attMatches[m])
        }
      } else {
        expanded.push(value)
      }
      continue
    }
    let stripPrefix = ''
    if (patternRel.startsWith(`${VIRTUAL_WORKSPACE_ROOT}/`)) {
      patternRel = patternRel.substring(VIRTUAL_WORKSPACE_ROOT.length + 1)
      stripPrefix = `${VIRTUAL_WORKSPACE_ROOT}/`
    } else if (!patternRel.startsWith('/') && ctx.cwd !== '') {
      while (patternRel.startsWith('./')) {
        patternRel = patternRel.substring(2)
      }
      patternRel = `${ctx.cwd}/${patternRel}`
      stripPrefix = ''
    } else {
      while (patternRel.startsWith('./')) {
        patternRel = patternRel.substring(2)
      }
    }
    const regex = globToRegExp(patternRel)
    const entries = getAllEntries()
    const matches: string[] = []
    for (let e = 0; e < entries.length; e++) {
      const candidate = entries[e]
      if (regex.test(candidate)) {
        if (stripPrefix !== '') {
          matches.push(`${stripPrefix}${candidate}`)
        } else if (ctx.cwd !== '' && candidate.startsWith(`${ctx.cwd}/`)) {
          matches.push(candidate.substring(ctx.cwd.length + 1))
        } else {
          matches.push(candidate)
        }
      }
    }
    if (matches.length > 0) {
      for (let m = 0; m < matches.length; m++) {
        expanded.push(matches[m])
      }
    } else {
      expanded.push(value)
    }
  }
  return expanded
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

function boundTerminalText(text: string, maxChars: number = MAX_STDOUT_CHARACTERS): string {
  if (text.length <= maxChars) {
    return text
  }
  const headChars = Math.floor(maxChars * 0.65)
  const tailChars = maxChars - headChars
  const omitted = text.length - maxChars
  return `${text.substring(0, headChars)}\n... [终端输出过长，已省略中间 ${omitted} 个字符] ...\n${text.substring(text.length - tailChars)}`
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

  clearSessionRecords(sessionId: string): void {
    if (sessionId.trim() === '') {
      return
    }
    const state = this.loadSessionState(sessionId)
    state.records = []
    this.saveSessionState(sessionId, state)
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
    record.cwd = VIRTUAL_WORKSPACE_ROOT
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
    const beforeSnapshots = sessionId !== '' && workspace.isReady()
      ? workspace.captureFileSnapshots(sessionId)
      : []

    let initialRelCwd = ''
    if (options.cwd.trim() !== '') {
      try {
        const resolved = resolveVirtualPath(options.cwd, '')
        if (resolved.space === 'workspace') {
          initialRelCwd = resolved.relativePath
        }
      } catch (err) {
        result.ok = false
        result.exitCode = 1
        result.stderr = err instanceof Error ? err.message : `${err}`
        result.error = result.stderr
        return result
      }
    }

    const ctx = new ShellRuntimeContext()
    ctx.sessionId = sessionId
    ctx.cwd = initialRelCwd
    ctx.extraPackages = options.packages.slice()
    ctx.toolContext = options.context
    ctx.env.set('HOME', VIRTUAL_WORKSPACE_ROOT)
    ctx.env.set('PWD', formatVirtualCwd(initialRelCwd))
    ctx.env.set('PYTHON_WORKSPACE_DIR', VIRTUAL_WORKSPACE_ROOT)
    ctx.env.set('PYTHON_OUTPUT_DIR', VIRTUAL_OUTPUT_ROOT)
    ctx.env.set('XCUBE_PYTHON_OUTPUT_DIR', VIRTUAL_OUTPUT_ROOT)
    ctx.env.set('ATTACHMENTS_DIR', VIRTUAL_ATTACHMENTS_ROOT)
    ctx.env.set('XCUBE_ATTACHMENTS_DIR', VIRTUAL_ATTACHMENTS_ROOT)

    const effectiveScript = looksLikeRawPythonScript(rawCommand)
      ? `python3 - << '__XCUBE_AUTO_PY__'\n${rawCommand}\n__XCUBE_AUTO_PY__`
      : rawCommand

    const stdoutChunks: string[] = []
    const stderrChunks: string[] = []
    let lastExitCode = 0

    try {
      const chainNodes = parseVirtualShellScript(effectiveScript)
      for (let n = 0; n < chainNodes.length; n++) {
        if (options.context !== undefined && options.context.isCancelled()) {
          throw new Error('命令执行已取消')
        }
        const node = chainNodes[n]
        if (node.condition === '&&' && lastExitCode !== 0) {
          continue
        }
        if (node.condition === '||' && lastExitCode === 0) {
          continue
        }
        const pipeOut = await this.executePipeline(node.pipeline, ctx, workspace)
        lastExitCode = pipeOut.exitCode
        if (pipeOut.stdout !== '') {
          stdoutChunks.push(pipeOut.stdout)
        }
        if (pipeOut.stderr !== '') {
          stderrChunks.push(pipeOut.stderr)
        }
      }
    } catch (err) {
      lastExitCode = lastExitCode !== 0 ? lastExitCode : 1
      stderrChunks.push(err instanceof Error ? err.message : `${err}`)
    }

    const joinedOut = boundTerminalText(stdoutChunks.join(''))
    const joinedErr = boundTerminalText(stderrChunks.join(''))
    const afterSnapshots = sessionId !== '' && workspace.isReady()
      ? workspace.captureFileSnapshots(sessionId)
      : []
    const diffSummary = computeWorkspaceDiff(beforeSnapshots, afterSnapshots)

    if (ctx.stagedArtifacts.length > 0) {
      const saved = await getPythonSandboxArtifactService().saveForSession(sessionId, ctx.stagedArtifacts)
      for (let w = 0; w < saved.warnings.length; w++) {
        ctx.warnings.push(saved.warnings[w])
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
    }

    result.durationMs = Date.now() - startTime
    result.cwd = formatVirtualCwd(ctx.cwd)
    result.exitCode = lastExitCode
    result.ok = lastExitCode === 0
    result.stdout = joinedOut
    result.stderr = joinedErr
    result.warnings = ctx.warnings
    result.installedPackages = this.getInstalledPackages(sessionId)
    result.changeSummary = diffSummary
    result.fileChanges = diffSummary.changes
    result.workspaceFiles = sessionId !== '' && workspace.isReady() ? workspace.listFiles(sessionId) : []
    result.nativeInputAttached = ctx.nativeInputAttached
    if (!result.ok) {
      result.error = joinedErr.trim() !== '' ? joinedErr.trim() : `命令退出码 ${lastExitCode}`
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

  // ---- Pipeline & Redirection Execution ----

  private async executePipeline(
    stages: VirtualShellStage[],
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): Promise<StageOutput> {
    let upstreamStdin = ''
    let lastOut = new StageOutput(0, '', '')
    const collectedStderr: string[] = []

    for (let s = 0; s < stages.length; s++) {
      const stage = stages[s]
      const isSingleStage = stages.length === 1
      const stageOut = await this.executeSingleStage(stage, upstreamStdin, isSingleStage, ctx, workspace)
      upstreamStdin = stageOut.stdout
      if (stageOut.stderr !== '') {
        collectedStderr.push(stageOut.stderr)
      }
      lastOut = stageOut
    }

    return new StageOutput(lastOut.exitCode, lastOut.stdout, collectedStderr.join(''))
  }

  private async executeSingleStage(
    stage: VirtualShellStage,
    pipedStdin: string,
    persistEnvAndCwd: boolean,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): Promise<StageOutput> {
    const argv = expandShellWords(stage.words, ctx, workspace)

    // Standalone variable assignment
    if (argv.length === 0 && stage.assignments.length > 0 && stage.redirections.length === 0) {
      if (persistEnvAndCwd) {
        for (let i = 0; i < stage.assignments.length; i++) {
          const val = expandShellWordToString(stage.assignments[i].value, ctx.env)
          ctx.env.set(stage.assignments[i].name, val)
        }
      }
      return new StageOutput(0, '', '')
    }

    const savedEnv = new Map<string, string>()
    ctx.env.forEach((value: string, key: string) => {
      savedEnv.set(key, value)
    })
    for (let i = 0; i < stage.assignments.length; i++) {
      const val = expandShellWordToString(stage.assignments[i].value, ctx.env)
      ctx.env.set(stage.assignments[i].name, val)
    }

    let stdinData = pipedStdin
    let errToOut = false

    // Input redirections & heredocs
    try {
      for (let r = 0; r < stage.redirections.length; r++) {
        const redir = stage.redirections[r]
        if (redir.kind === 'err_to_out') {
          errToOut = true
        } else if (redir.kind === 'heredoc') {
          stdinData = redir.heredocQuoted ? redir.heredocBody : expandEnvVariablesInText(redir.heredocBody, ctx.env)
        } else if (redir.kind === 'read') {
          const targetPathStr = expandShellWordToString(redir.target, ctx.env)
          const resolved = resolveVirtualPath(targetPathStr, ctx.cwd)
          if (resolved.space === 'devnull') {
            stdinData = ''
          } else if (resolved.space === 'workspace' && resolved.relativePath !== '') {
            const bytes = workspace.readBytes(ctx.sessionId, resolved.relativePath)
            const text = decodeWorkspaceText(bytes, resolved.relativePath)
            if (text === undefined) {
              throw new Error(`${targetPathStr}: 二进制文件无法作为文本标准输入重定向`)
            }
            stdinData = text
          } else {
            throw new Error(`${targetPathStr}: 无法读取输入重定向目标`)
          }
        }
      }
    } catch (redirErr) {
      if (!persistEnvAndCwd) {
        ctx.env = savedEnv
      }
      const msg = redirErr instanceof Error ? redirErr.message : `${redirErr}`
      return new StageOutput(1, '', `${msg}\n`)
    }

    let rawResult: StageOutput
    if (argv.length === 0) {
      // Bare redirection like `> empty.txt` or `<< 'EOF' > file.txt`
      rawResult = new StageOutput(0, stdinData, '')
    } else {
      const savedCwd = ctx.cwd
      rawResult = await this.dispatchCommand(argv, stdinData, ctx, workspace)
      if (!persistEnvAndCwd) {
        ctx.cwd = savedCwd
      }
    }

    if (!persistEnvAndCwd || argv.length > 0) {
      // Command-prefixed `FOO=1 cmd` should not leak into subsequent commands unless `export` ran.
      if (argv.length > 0 && argv[0] !== 'export') {
        ctx.env = savedEnv
        ctx.env.set('PWD', formatVirtualCwd(ctx.cwd))
      }
    }

    let finalOut = rawResult.stdout
    let finalErr = rawResult.stderr
    if (errToOut && finalErr !== '') {
      finalOut = finalOut + finalErr
      finalErr = ''
    }

    // Apply output redirections
    try {
      for (let r = 0; r < stage.redirections.length; r++) {
        const redir = stage.redirections[r]
        if (redir.kind === 'write' || redir.kind === 'append') {
          const targetStr = expandShellWordToString(redir.target, ctx.env)
          this.writeRedirectionTarget(targetStr, finalOut, redir.kind === 'append', ctx, workspace)
          finalOut = ''
        } else if (redir.kind === 'err_write' || redir.kind === 'err_append') {
          const targetStr = expandShellWordToString(redir.target, ctx.env)
          this.writeRedirectionTarget(targetStr, finalErr, redir.kind === 'err_append', ctx, workspace)
          finalErr = ''
        } else if (redir.kind === 'all_write') {
          const targetStr = expandShellWordToString(redir.target, ctx.env)
          this.writeRedirectionTarget(targetStr, finalOut + finalErr, false, ctx, workspace)
          finalOut = ''
          finalErr = ''
        }
      }
    } catch (outErr) {
      const msg = outErr instanceof Error ? outErr.message : `${outErr}`
      return new StageOutput(1, finalOut, `${finalErr}${msg}\n`)
    }

    return new StageOutput(rawResult.exitCode, finalOut, finalErr)
  }

  private writeRedirectionTarget(
    rawTarget: string,
    content: string,
    append: boolean,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): void {
    const resolved = resolveVirtualPath(rawTarget, ctx.cwd)
    if (resolved.space === 'devnull') {
      return
    }
    if (resolved.space === 'attachments') {
      throw new Error(`只读目录: ${VIRTUAL_ATTACHMENTS_ROOT} 为对话输入附件目录，请先用 cp ${VIRTUAL_ATTACHMENTS_ROOT}/<文件> ${VIRTUAL_WORKSPACE_ROOT}/ 导入工作区后再修改`)
    }
    if (resolved.relativePath === '') {
      throw new Error(`重定向失败: ${rawTarget} 是目录路径`)
    }
    if (resolved.space === 'output') {
      const bytes = new util.TextEncoder().encodeInto(content)
      this.stageArtifactBytes(resolved.relativePath, bytes, ctx)
      return
    }
    if (ctx.sessionId === '' || !workspace.isReady()) {
      throw new Error('当前没有活动会话工作区，无法写入文件')
    }
    if (append) {
      workspace.appendFile(ctx.sessionId, resolved.relativePath, content)
    } else {
      workspace.writeFile(ctx.sessionId, resolved.relativePath, content)
    }
  }

  private stageArtifactBytes(relativeName: string, bytes: Uint8Array, ctx: ShellRuntimeContext): void {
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

  // ---- Built-in Command Dispatcher ----

  private async dispatchCommand(
    argv: string[],
    stdinData: string,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): Promise<StageOutput> {
    const cmd = argv[0]
    const args = argv.slice(1)

    switch (cmd) {
      case 'true':
      case ':':
      case 'chmod':
      case 'chown':
        return new StageOutput(0, '', '')
      case 'false':
        return new StageOutput(1, '', '')
      case 'pwd':
        return new StageOutput(0, `${formatVirtualCwd(ctx.cwd)}\n`, '')
      case 'whoami':
        return new StageOutput(0, 'sandbox\n', '')
      case 'uname':
        return new StageOutput(0, 'XCube-VirtualTerminal Pyodide-WASM HarmonyOS\n', '')
      case 'date':
        return new StageOutput(0, `${new Date().toISOString()}\n`, '')
      case 'which':
        return this.cmdWhich(args)
      case 'help':
        return new StageOutput(0, this.buildHelpText(), '')
      case 'clear':
        return new StageOutput(0, '', '')
      case 'env':
        return this.cmdEnv(ctx)
      case 'export':
        return this.cmdExport(args, ctx)
      case 'echo':
        return this.cmdEcho(args)
      case 'printf':
        return this.cmdPrintf(args)
      case 'cd':
        return this.cmdCd(args, ctx, workspace)
      case 'ls':
        return this.cmdLs(args, ctx, workspace)
      case 'tree':
        return this.cmdTree(args, ctx, workspace)
      case 'mkdir':
        return this.cmdMkdir(args, ctx, workspace)
      case 'touch':
        return this.cmdTouch(args, ctx, workspace)
      case 'rm':
        return this.cmdRm(args, ctx, workspace)
      case 'cp':
        return this.cmdCp(args, ctx, workspace)
      case 'mv':
        return this.cmdMv(args, ctx, workspace)
      case 'attachments':
      case 'import-attachment':
        return this.cmdAttachments(cmd, args, ctx, workspace)
      case 'cat':
        return await this.cmdCat(args, stdinData, ctx, workspace)
      case 'nl':
        return await this.cmdCat(['-n'].concat(args), stdinData, ctx, workspace)
      case 'view':
      case 'inspect':
        return await this.cmdView(args, ctx, workspace)
      case 'pdftotext':
        return await this.cmdPdfToText(args, ctx, workspace)
      case 'ocr':
        return await this.cmdView(['--ocr'].concat(args), ctx, workspace)
      case 'tee':
        return this.cmdTee(args, stdinData, ctx, workspace)
      case 'head':
        return this.cmdHeadTail(args, stdinData, true, ctx, workspace)
      case 'tail':
        return this.cmdHeadTail(args, stdinData, false, ctx, workspace)
      case 'wc':
        return this.cmdWc(args, stdinData, ctx, workspace)
      case 'grep':
      case 'rg':
        return this.cmdGrep(cmd, args, stdinData, ctx, workspace)
      case 'find':
        return this.cmdFind(args, ctx, workspace)
      case 'sed':
        return this.cmdSed(args, stdinData, ctx, workspace)
      case 'sort':
        return this.cmdSort(args, stdinData, ctx, workspace)
      case 'uniq':
        return this.cmdUniq(args, stdinData, ctx, workspace)
      case 'cut':
        return this.cmdCut(args, stdinData, ctx, workspace)
      case 'stat':
      case 'file':
        return this.cmdStatFile(cmd, args, ctx, workspace)
      case 'diff':
        return this.cmdDiff(args, ctx, workspace)
      case 'pip':
      case 'pip3':
        return await this.cmdPip(args, ctx, workspace)
      case 'curl':
        return await this.cmdCurl(args, ctx, workspace)
      case 'wget':
        return await this.cmdWget(args, ctx, workspace)
      case 'python':
      case 'python3':
        return await this.cmdPython(args, stdinData, ctx, workspace)
      case 'pytest':
        return await this.cmdPython(['-m', 'pytest'].concat(args), stdinData, ctx, workspace, ['pytest'])
      default:
        break
    }

    // Support `./script.py` direct execution if it ends with .py
    if (cmd.endsWith('.py')) {
      return await this.cmdPython([cmd].concat(args), stdinData, ctx, workspace)
    }

    if (UNSUPPORTED_NATIVE_BINARIES.includes(cmd)) {
      return new StageOutput(
        127,
        '',
        `xcube-sh: ${cmd}: 受移动设备沙箱限制，虚拟终端无法运行原生系统进程 '${cmd}'。` +
          `可使用内置文件与多模态查看命令（ls/tree/cat/view/pdftotext/ocr/head/tail/sed/grep/find/wc/diff/mkdir/cp/mv/rm/curl/pip）与 Python 3（python3 script.py / python3 -c / python3 -m unittest）。\n`
      )
    }

    return new StageOutput(
      127,
      '',
      `xcube-sh: ${cmd}: 未找到命令（输入 'help' 查看虚拟终端支持的内置命令与 Python 3 用法）\n`
    )
  }

  private buildHelpText(): string {
    return [
      'XCube 虚拟终端 (受设备沙箱保护，内置 POSIX 常用文件命令 + 多模态查看 + Pyodide CPython 3)',
      '  浏览与检索: pwd, cd, ls [-laR], tree [-L N], find, stat, file, grep/rg [-rniC], wc, diff [-u]',
      '  读取与编辑: cat [-n], head [-n N], tail [-n N], sed [-n/-i], sort, uniq, cut, tee [-a], echo, printf',
      '  图片与文档: view [--pages 1-4|--images|--text|--ocr] <img|pdf|docx|xlsx>, pdftotext <pdf> [out|-], ocr <img|pdf>',
      '  写入长文件: cat << \'EOF\' > path/to/file.py ... EOF  (支持 > 覆盖、>> 追加与管道 |)',
      '  文件与目录: mkdir [-p], touch, cp [-r], mv, rm [-rf]',
      '  输入附件  : ls -la /attachments, cp "/attachments/<文件或attachmentId>" /workspace/, attachments [list|import <名称|id|--all> [目标路径]]',
      '  Python 运行: python3 script.py [args], python3 -m unittest, python3 -c "code", python3 - << \'PY\'',
      '  依赖与网络: pip install <pkg>, pip list; 开启完全权限后可用 curl [-o path] <url> / wget [-O path] <url>',
      '  交付文件  : 写入 $PYTHON_OUTPUT_DIR（如 cp report.pdf $PYTHON_OUTPUT_DIR/ 或在 Python 中写 PYTHON_OUTPUT_DIR）',
      ''
    ].join('\n')
  }

  private cmdWhich(args: string[]): StageOutput {
    const supported: string[] = [
      'pwd', 'cd', 'ls', 'tree', 'mkdir', 'touch', 'rm', 'cp', 'mv', 'attachments', 'import-attachment',
      'cat', 'nl', 'view', 'inspect',
      'pdftotext', 'ocr', 'tee', 'head', 'tail',
      'wc', 'grep', 'rg', 'find', 'sed', 'sort', 'uniq', 'cut', 'stat', 'file', 'diff', 'echo', 'printf',
      'env', 'export', 'pip', 'pip3', 'curl', 'wget', 'python', 'python3', 'pytest', 'help'
    ]
    const lines: string[] = []
    let code = 0
    for (let i = 0; i < args.length; i++) {
      if (supported.includes(args[i])) {
        lines.push(`/usr/bin/${args[i]}`)
      } else {
        code = 1
      }
    }
    return new StageOutput(code, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
  }

  private cmdEnv(ctx: ShellRuntimeContext): StageOutput {
    const lines: string[] = []
    ctx.env.forEach((value: string, key: string) => {
      lines.push(`${key}=${value}`)
    })
    lines.sort()
    return new StageOutput(0, `${lines.join('\n')}\n`, '')
  }

  private cmdExport(args: string[], ctx: ShellRuntimeContext): StageOutput {
    if (args.length === 0) {
      return this.cmdEnv(ctx)
    }
    for (let i = 0; i < args.length; i++) {
      const eq = args[i].indexOf('=')
      if (eq > 0) {
        const key = args[i].substring(0, eq)
        const val = args[i].substring(eq + 1)
        if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(key)) {
          ctx.env.set(key, val)
        }
      }
    }
    return new StageOutput(0, '', '')
  }

  private cmdEcho(args: string[]): StageOutput {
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
      body = decodeAnsiCQuote(body)
    }
    return new StageOutput(0, newline ? `${body}\n` : body, '')
  }

  private cmdPrintf(args: string[]): StageOutput {
    if (args.length === 0) {
      return new StageOutput(0, '', '')
    }
    const format = decodeAnsiCQuote(args[0])
    let argIdx = 1
    const rendered = format.replace(/%[sdif%]/g, (spec: string): string => {
      if (spec === '%%') {
        return '%'
      }
      const val = argIdx < args.length ? args[argIdx++] : ''
      return val
    })
    return new StageOutput(0, rendered, '')
  }

  private cmdCd(args: string[], ctx: ShellRuntimeContext, workspace: PythonWorkspaceService): StageOutput {
    const target = args.length === 0 ? '' : args[0]
    try {
      const resolved = resolveVirtualPath(target, ctx.cwd)
      if (resolved.space !== 'workspace') {
        return new StageOutput(1, '', `cd: ${target}: 不能切换到工作区之外的目录\n`)
      }
      if (resolved.relativePath !== '') {
        const dirs = this.collectAllWorkspaceDirectories(ctx.sessionId, workspace)
        const files = workspace.listFiles(ctx.sessionId)
        for (let i = 0; i < files.length; i++) {
          if (files[i].path === resolved.relativePath) {
            return new StageOutput(1, '', `cd: ${target}: 不是目录\n`)
          }
        }
        if (!dirs.includes(resolved.relativePath)) {
          return new StageOutput(1, '', `cd: ${target}: 没有那个文件或目录\n`)
        }
      }
      ctx.cwd = resolved.relativePath
      ctx.env.set('PWD', formatVirtualCwd(ctx.cwd))
      return new StageOutput(0, '', '')
    } catch (err) {
      return new StageOutput(1, '', `cd: ${err instanceof Error ? err.message : `${err}`}\n`)
    }
  }

  private collectAllWorkspaceDirectories(sessionId: string, workspace: PythonWorkspaceService): string[] {
    if (sessionId === '' || !workspace.isReady()) {
      return []
    }
    const set = new Set<string>()
    const explicit = workspace.listDirectories(sessionId)
    for (let i = 0; i < explicit.length; i++) {
      set.add(explicit[i])
    }
    const files = workspace.listFiles(sessionId)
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

  private cmdLs(args: string[], ctx: ShellRuntimeContext, workspace: PythonWorkspaceService): StageOutput {
    let longFmt = false
    let human = false
    let recursive = false
    const targets: string[] = []

    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a.startsWith('-') && a.length > 1 && a !== '--') {
        if (a.includes('l')) longFmt = true
        if (a.includes('h')) human = true
        if (a.includes('R')) recursive = true
      } else if (a !== '--') {
        targets.push(a)
      }
    }
    if (targets.length === 0) {
      targets.push('.')
    }

    if (ctx.sessionId === '' || !workspace.isReady()) {
      return new StageOutput(0, '', '')
    }

    const files = workspace.listFiles(ctx.sessionId)
    const dirs = this.collectAllWorkspaceDirectories(ctx.sessionId, workspace)
    const fileMap = new Map<string, PythonWorkspaceFileInfo>()
    for (let i = 0; i < files.length; i++) {
      fileMap.set(files[i].path, files[i])
    }
    const dirSet = new Set<string>(dirs)

    const outLines: string[] = []
    let exitCode = 0

    const renderDirectory = (dirRel: string, header: string): void => {
      if (header !== '') {
        if (outLines.length > 0) {
          outLines.push('')
        }
        outLines.push(`${header}:`)
      }
      const prefix = dirRel === '' ? '' : `${dirRel}/`
      const childDirs: string[] = []
      const childFiles: PythonWorkspaceFileInfo[] = []

      for (let i = 0; i < dirs.length; i++) {
        const d = dirs[i]
        if (prefix === '' ? !d.includes('/') : (d.startsWith(prefix) && !d.substring(prefix.length).includes('/'))) {
          childDirs.push(d)
        }
      }
      for (let i = 0; i < files.length; i++) {
        const f = files[i]
        if (prefix === '' ? !f.path.includes('/') :
          (f.path.startsWith(prefix) && !f.path.substring(prefix.length).includes('/'))) {
          childFiles.push(f)
        }
      }

      if (longFmt) {
        for (let i = 0; i < childDirs.length; i++) {
          const name = prefix === '' ? childDirs[i] : childDirs[i].substring(prefix.length)
          outLines.push(`drwxr-xr-x         -  ${name}/`)
        }
        for (let i = 0; i < childFiles.length; i++) {
          const cf = childFiles[i]
          const name = prefix === '' ? cf.path : cf.path.substring(prefix.length)
          const sizeText = (human ? formatHumanBytes(cf.size) : `${cf.size}`).padStart(9, ' ')
          outLines.push(`-rw-r--r-- ${sizeText}  ${name}`)
        }
      } else {
        const names: string[] = []
        for (let i = 0; i < childDirs.length; i++) {
          const name = prefix === '' ? childDirs[i] : childDirs[i].substring(prefix.length)
          names.push(`${name}/`)
        }
        for (let i = 0; i < childFiles.length; i++) {
          const name = prefix === '' ? childFiles[i].path : childFiles[i].path.substring(prefix.length)
          names.push(name)
        }
        if (names.length > 0) {
          outLines.push(names.join('\n'))
        }
      }

      if (recursive) {
        for (let i = 0; i < childDirs.length; i++) {
          renderDirectory(childDirs[i], formatVirtualCwd(childDirs[i]))
        }
      }
    }

    for (let t = 0; t < targets.length; t++) {
      try {
        const resolved = resolveVirtualPath(targets[t], ctx.cwd)
        if (resolved.space === 'attachments') {
          const attEntries = listSessionVirtualAttachments(ctx.sessionId)
          if (resolved.relativePath === '') {
            if (targets.length > 1) {
              if (outLines.length > 0) outLines.push('')
              outLines.push(`${targets[t]}:`)
            }
            if (longFmt) {
              for (let a = 0; a < attEntries.length; a++) {
                const entry = attEntries[a]
                const sz = (human ? formatHumanBytes(entry.attachment.size) : `${entry.attachment.size}`).padStart(9, ' ')
                outLines.push(`-r--r--r-- ${sz}  ${entry.virtualName}  [id=${entry.attachment.attachmentId}]`)
              }
            } else if (attEntries.length > 0) {
              const names: string[] = []
              for (let a = 0; a < attEntries.length; a++) {
                names.push(attEntries[a].virtualName)
              }
              outLines.push(names.join('\n'))
            }
            continue
          }
          const matchedEntry = resolveSessionVirtualAttachment(ctx.sessionId, resolved.relativePath)
          if (matchedEntry === null) {
            exitCode = 1
            return new StageOutput(1, outLines.length > 0 ? `${outLines.join('\n')}\n` : '',
              `ls: 无法访问 '${targets[t]}': 未找到该输入附件\n`)
          }
          if (longFmt) {
            const sz = (human ? formatHumanBytes(matchedEntry.attachment.size) : `${matchedEntry.attachment.size}`).padStart(9, ' ')
            outLines.push(`-r--r--r-- ${sz}  ${matchedEntry.virtualName}  [id=${matchedEntry.attachment.attachmentId}]`)
          } else {
            outLines.push(matchedEntry.virtualName)
          }
          continue
        }
        if (resolved.space !== 'workspace') {
          continue
        }
        const rel = resolved.relativePath
        if (rel === '' || dirSet.has(rel)) {
          const showHeader = targets.length > 1 || recursive
          renderDirectory(rel, showHeader ? targets[t] : '')
        } else if (fileMap.has(rel)) {
          const info = fileMap.get(rel)!
          if (longFmt) {
            const sizeText = (human ? formatHumanBytes(info.size) : `${info.size}`).padStart(9, ' ')
            outLines.push(`-rw-r--r-- ${sizeText}  ${targets[t]}`)
          } else {
            outLines.push(targets[t])
          }
        } else {
          exitCode = 1
          return new StageOutput(1, outLines.length > 0 ? `${outLines.join('\n')}\n` : '',
            `ls: 无法访问 '${targets[t]}': 没有那个文件或目录\n`)
        }
      } catch (err) {
        exitCode = 1
        return new StageOutput(1, '', `ls: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }

    return new StageOutput(exitCode, outLines.length > 0 ? `${outLines.join('\n')}\n` : '', '')
  }

  private cmdTree(args: string[], ctx: ShellRuntimeContext, workspace: PythonWorkspaceService): StageOutput {
    let maxDepth = 8
    let targetRaw = '.'
    let i = 0
    while (i < args.length) {
      if (args[i] === '-L' && i + 1 < args.length) {
        const parsed = Number.parseInt(args[i + 1], 10)
        if (!Number.isNaN(parsed) && parsed > 0) {
          maxDepth = parsed
        }
        i += 2
        continue
      }
      if (!args[i].startsWith('-')) {
        targetRaw = args[i]
      }
      i++
    }

    try {
      const resolved = resolveVirtualPath(targetRaw, ctx.cwd)
      const rootRel = resolved.relativePath
      const files = workspace.listFiles(ctx.sessionId)
      const dirs = this.collectAllWorkspaceDirectories(ctx.sessionId, workspace)
      const lines: string[] = [rootRel === '' ? '.' : rootRel]
      let dirCount = 0
      let fileCount = 0

      const walk = (parentRel: string, indent: string, depth: number): void => {
        if (depth > maxDepth) {
          return
        }
        const prefix = parentRel === '' ? '' : `${parentRel}/`
        const childDirs: string[] = []
        for (let d = 0; d < dirs.length; d++) {
          const path = dirs[d]
          if (prefix === '' ? !path.includes('/') :
            (path.startsWith(prefix) && !path.substring(prefix.length).includes('/'))) {
            childDirs.push(path)
          }
        }
        const childFiles: PythonWorkspaceFileInfo[] = []
        for (let f = 0; f < files.length; f++) {
          const info = files[f]
          if (prefix === '' ? !info.path.includes('/') :
            (info.path.startsWith(prefix) && !info.path.substring(prefix.length).includes('/'))) {
            childFiles.push(info)
          }
        }
        const total = childDirs.length + childFiles.length
        let idx = 0
        for (let d = 0; d < childDirs.length; d++) {
          idx++
          const isLast = idx === total
          const name = prefix === '' ? childDirs[d] : childDirs[d].substring(prefix.length)
          lines.push(`${indent}${isLast ? '└── ' : '├── '}${name}/`)
          dirCount++
          walk(childDirs[d], `${indent}${isLast ? '    ' : '│   '}`, depth + 1)
        }
        for (let f = 0; f < childFiles.length; f++) {
          idx++
          const isLast = idx === total
          const cf = childFiles[f]
          const name = prefix === '' ? cf.path : cf.path.substring(prefix.length)
          lines.push(`${indent}${isLast ? '└── ' : '├── '}${name} (${formatHumanBytes(cf.size)})`)
          fileCount++
        }
      }

      walk(rootRel, '', 1)
      lines.push(`\n${dirCount} directories, ${fileCount} files`)
      return new StageOutput(0, `${lines.join('\n')}\n`, '')
    } catch (err) {
      return new StageOutput(1, '', `tree: ${err instanceof Error ? err.message : `${err}`}\n`)
    }
  }

  private cmdMkdir(args: string[], ctx: ShellRuntimeContext, workspace: PythonWorkspaceService): StageOutput {
    let parents = false
    const targets: string[] = []
    for (let i = 0; i < args.length; i++) {
      if (args[i] === '-p' || args[i] === '--parents') {
        parents = true
      } else if (!args[i].startsWith('-')) {
        targets.push(args[i])
      }
    }
    if (targets.length === 0) {
      return new StageOutput(1, '', 'mkdir: 缺少目录操作数\n')
    }
    const existingDirs = new Set<string>(this.collectAllWorkspaceDirectories(ctx.sessionId, workspace))
    for (let i = 0; i < targets.length; i++) {
      try {
        const resolved = resolveVirtualPath(targets[i], ctx.cwd)
        if (resolved.space === 'attachments') {
          return new StageOutput(1, '', `rm: 不能删除只读输入附件 '${targets[i]}'（/attachments 为只读目录）\n`)
        }
        if (resolved.space !== 'workspace' || resolved.relativePath === '') {
          if (parents && resolved.space === 'workspace') {
            continue
          }
          return new StageOutput(1, '', `mkdir: 无法创建目录 '${targets[i]}'\n`)
        }
        if (existingDirs.has(resolved.relativePath)) {
          if (parents) {
            continue
          }
          return new StageOutput(1, '', `mkdir: 无法创建目录 '${targets[i]}': 文件已存在\n`)
        }
        workspace.createDirectory(ctx.sessionId, resolved.relativePath)
        existingDirs.add(resolved.relativePath)
      } catch (err) {
        if (parents && `${err}`.includes('已存在')) {
          continue
        }
        return new StageOutput(1, '', `mkdir: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new StageOutput(0, '', '')
  }

  private cmdTouch(args: string[], ctx: ShellRuntimeContext, workspace: PythonWorkspaceService): StageOutput {
    const targets = args.filter((a: string): boolean => !a.startsWith('-'))
    if (targets.length === 0) {
      return new StageOutput(1, '', 'touch: 缺少文件操作数\n')
    }
    const existing = new Map<string, PythonWorkspaceFileInfo>()
    const files = workspace.listFiles(ctx.sessionId)
    for (let i = 0; i < files.length; i++) {
      existing.set(files[i].path, files[i])
    }
    for (let i = 0; i < targets.length; i++) {
      try {
        const resolved = resolveVirtualPath(targets[i], ctx.cwd)
        if (resolved.space === 'attachments') {
          return new StageOutput(1, '', `rm: 不能删除只读输入附件 '${targets[i]}'（/attachments 为只读目录）\n`)
        }
        if (resolved.space !== 'workspace' || resolved.relativePath === '') {
          return new StageOutput(1, '', `touch: 无效文件路径 '${targets[i]}'\n`)
        }
        if (existing.has(resolved.relativePath)) {
          const bytes = workspace.readBytes(ctx.sessionId, resolved.relativePath)
          workspace.writeBytes(ctx.sessionId, resolved.relativePath, bytes)
        } else {
          workspace.writeFile(ctx.sessionId, resolved.relativePath, '')
        }
      } catch (err) {
        return new StageOutput(1, '', `touch: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new StageOutput(0, '', '')
  }

  private cmdRm(args: string[], ctx: ShellRuntimeContext, workspace: PythonWorkspaceService): StageOutput {
    let recursive = false
    let force = false
    const targets: string[] = []
    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a.startsWith('-') && a.length > 1) {
        if (a.includes('r') || a.includes('R') || a.includes('d')) recursive = true
        if (a.includes('f')) force = true
      } else {
        targets.push(a)
      }
    }
    if (targets.length === 0) {
      return force ? new StageOutput(0, '', '') : new StageOutput(1, '', 'rm: 缺少操作数\n')
    }
    const dirs = new Set<string>(this.collectAllWorkspaceDirectories(ctx.sessionId, workspace))
    for (let i = 0; i < targets.length; i++) {
      try {
        const resolved = resolveVirtualPath(targets[i], ctx.cwd)
        if (resolved.space === 'attachments') {
          return new StageOutput(1, '', `rm: 不能删除只读输入附件 '${targets[i]}'（/attachments 为只读目录）\n`)
        }
        if (resolved.space !== 'workspace' || resolved.relativePath === '') {
          return new StageOutput(1, '', `rm: 不能删除工作区根目录 '${targets[i]}'\n`)
        }
        const rel = resolved.relativePath
        if (dirs.has(rel)) {
          if (!recursive) {
            return new StageOutput(1, '', `rm: 无法删除 '${targets[i]}': 是一个目录（请加 -r）\n`)
          }
          // Delete all files under directory + directory itself
          const currentFiles = workspace.listFiles(ctx.sessionId)
          for (let f = 0; f < currentFiles.length; f++) {
            if (currentFiles[f].path.startsWith(`${rel}/`)) {
              workspace.deleteFile(ctx.sessionId, currentFiles[f].path)
            }
          }
          workspace.deleteDirectory(ctx.sessionId, rel)
          continue
        }
        const deleted = workspace.deleteFile(ctx.sessionId, rel)
        if (!deleted && !force) {
          return new StageOutput(1, '', `rm: 无法删除 '${targets[i]}': 没有那个文件或目录\n`)
        }
      } catch (err) {
        if (!force) {
          return new StageOutput(1, '', `rm: ${err instanceof Error ? err.message : `${err}`}\n`)
        }
      }
    }
    return new StageOutput(0, '', '')
  }

  private readRegisteredAttachmentBytes(att: RegisteredDocumentAttachment): Uint8Array {
    if (att.filePath.trim() !== '') {
      return getAttachmentStorageService().readBytesSync(att.filePath)
    }
    if (att.base64Data.trim() !== '') {
      const helper = new util.Base64Helper()
      return helper.decodeSync(att.base64Data)
    }
    throw new Error(`附件 '${att.name !== '' ? att.name : att.attachmentId}' 缺少可读取的本地文件数据`)
  }

  private readVirtualFileBytes(
    resolved: ResolvedVirtualTarget,
    rawLabel: string,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): Uint8Array {
    if (resolved.space === 'attachments') {
      if (resolved.relativePath === '') {
        throw new Error(`'${rawLabel}' 是输入附件挂载目录`)
      }
      const entry = resolveSessionVirtualAttachment(ctx.sessionId, resolved.relativePath)
      if (entry === null) {
        throw new Error(`未找到输入附件 '${rawLabel}'（可执行 ls -la ${VIRTUAL_ATTACHMENTS_ROOT} 查看可用附件）`)
      }
      return this.readRegisteredAttachmentBytes(entry.attachment)
    }
    if (resolved.space !== 'workspace' || resolved.relativePath === '') {
      throw new Error(`无效文件路径 '${rawLabel}'`)
    }
    return workspace.readBytes(ctx.sessionId, resolved.relativePath)
  }

  private cmdAttachments(
    invokedAs: string,
    args: string[],
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): StageOutput {
    const sub = invokedAs === 'import-attachment'
      ? 'import'
      : (args.length > 0 && !args[0].startsWith('-') ? args[0].toLowerCase() : 'list')
    const rest = invokedAs === 'import-attachment'
      ? args
      : (args.length > 0 && !args[0].startsWith('-') ? args.slice(1) : args)

    const entries = listSessionVirtualAttachments(ctx.sessionId)
    if (sub === 'list' || sub === 'ls') {
      if (entries.length === 0) {
        return new StageOutput(0, '当前会话没有已登记的输入附件。\n', '')
      }
      const lines: string[] = [`当前会话输入附件（共 ${entries.length} 个，挂载于 ${VIRTUAL_ATTACHMENTS_ROOT}）：`]
      for (let i = 0; i < entries.length; i++) {
        const e = entries[i]
        const mime = e.attachment.mimeType !== '' ? e.attachment.mimeType : getWorkspaceMimeType(e.sanitizedWorkspaceName)
        lines.push(`  - ${VIRTUAL_ATTACHMENTS_ROOT}/${e.virtualName}  (attachmentId: ${e.attachment.attachmentId}, ${mime}, ${formatHumanBytes(e.attachment.size)})`)
      }
      lines.push(`提示: 执行 cp "${VIRTUAL_ATTACHMENTS_ROOT}/<文件名>" ${VIRTUAL_WORKSPACE_ROOT}/ 或 attachments import <文件名|attachmentId|--all> [目标路径] 即可导入工作区。`)
      return new StageOutput(0, `${lines.join('\n')}\n`, '')
    }

    if (sub === 'import' || sub === 'cp' || sub === 'add') {
      if (ctx.sessionId === '' || !workspace.isReady()) {
        return new StageOutput(1, '', 'attachments import: 当前没有活动会话工作区\n')
      }
      let importAll = false
      const positional: string[] = []
      for (let i = 0; i < rest.length; i++) {
        if (rest[i] === '--all' || rest[i] === '-a') {
          importAll = true
        } else if (!rest[i].startsWith('-')) {
          positional.push(rest[i])
        }
      }
      if (importAll) {
        if (entries.length === 0) {
          return new StageOutput(1, '', 'attachments import: 当前会话没有可导入的输入附件\n')
        }
        const dstRaw = positional.length > 0 ? positional[0] : '.'
        try {
          const dst = resolveVirtualPath(dstRaw, ctx.cwd)
          if (dst.space !== 'workspace') {
            return new StageOutput(1, '', `attachments import: 目标路径必须位于 ${VIRTUAL_WORKSPACE_ROOT}\n`)
          }
          const importedLines: string[] = []
          for (let i = 0; i < entries.length; i++) {
            const entry = entries[i]
            const bytes = this.readRegisteredAttachmentBytes(entry.attachment)
            const targetRel = dst.relativePath === ''
              ? entry.virtualName
              : `${dst.relativePath}/${entry.virtualName}`
            const normalizedTarget = normalizePythonWorkspacePath(targetRel)
            workspace.writeBytes(ctx.sessionId, normalizedTarget, bytes)
            importedLines.push(`[attachments] 已导入 ${VIRTUAL_ATTACHMENTS_ROOT}/${entry.virtualName} -> ${VIRTUAL_WORKSPACE_ROOT}/${normalizedTarget} (${formatHumanBytes(bytes.byteLength)})`)
          }
          return new StageOutput(0, `${importedLines.join('\n')}\n`, '')
        } catch (err) {
          return new StageOutput(1, '', `attachments import: ${err instanceof Error ? err.message : `${err}`}\n`)
        }
      }

      if (positional.length === 0) {
        return new StageOutput(1, '', '用法: attachments [list | import <文件名|attachmentId|--all> [目标路径]]\n')
      }
      let selector = positional[0]
      if (selector.startsWith(`${VIRTUAL_ATTACHMENTS_ROOT}/`)) {
        selector = selector.substring(VIRTUAL_ATTACHMENTS_ROOT.length + 1)
      }
      const entry = resolveSessionVirtualAttachment(ctx.sessionId, selector)
      if (entry === null) {
        return new StageOutput(1, '', `attachments import: 未找到输入附件 '${positional[0]}'（执行 attachments list 查看可用附件）\n`)
      }
      try {
        const bytes = this.readRegisteredAttachmentBytes(entry.attachment)
        const dstRaw = positional.length >= 2 ? positional[1] : '.'
        const dst = resolveVirtualPath(dstRaw, ctx.cwd)
        if (dst.space !== 'workspace') {
          return new StageOutput(1, '', `attachments import: 目标路径必须位于 ${VIRTUAL_WORKSPACE_ROOT}\n`)
        }
        const dirs = new Set<string>(this.collectAllWorkspaceDirectories(ctx.sessionId, workspace))
        const dstIsDir = dst.relativePath === '' || dirs.has(dst.relativePath) || dstRaw.endsWith('/') || dstRaw === '.'
        const targetRel = dstIsDir
          ? (dst.relativePath === '' ? entry.sanitizedWorkspaceName : `${dst.relativePath}/${entry.sanitizedWorkspaceName}`)
          : dst.relativePath
        const normalizedTarget = normalizePythonWorkspacePath(targetRel)
        workspace.writeBytes(ctx.sessionId, normalizedTarget, bytes)
        return new StageOutput(
          0,
          `[attachments] 已导入 ${VIRTUAL_ATTACHMENTS_ROOT}/${entry.virtualName} -> ${VIRTUAL_WORKSPACE_ROOT}/${normalizedTarget} (${formatHumanBytes(bytes.byteLength)})\n`,
          ''
        )
      } catch (err) {
        return new StageOutput(1, '', `attachments import: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }

    return new StageOutput(1, '', `attachments: 未知子命令 '${sub}'（支持: list, import）\n`)
  }

  private cmdCp(args: string[], ctx: ShellRuntimeContext, workspace: PythonWorkspaceService): StageOutput {
    let recursive = false
    const positional: string[] = []
    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a.startsWith('-') && a.length > 1) {
        if (a.includes('r') || a.includes('R') || a.includes('a')) recursive = true
      } else {
        positional.push(a)
      }
    }
    if (positional.length < 2) {
      return new StageOutput(1, '', 'cp: 需要源路径与目标路径\n')
    }
    const dstRaw = positional[positional.length - 1]
    const sources = positional.slice(0, positional.length - 1)
    try {
      const dst = resolveVirtualPath(dstRaw, ctx.cwd)
      if (dst.space === 'attachments') {
        return new StageOutput(1, '', `cp: 目标 '${dstRaw}' 位于只读目录 ${VIRTUAL_ATTACHMENTS_ROOT}\n`)
      }
      const dirs = new Set<string>(this.collectAllWorkspaceDirectories(ctx.sessionId, workspace))
      const dstIsDir = dst.space === 'output'
        ? (dst.relativePath === '' || dstRaw.endsWith('/'))
        : (dst.relativePath === '' || dirs.has(dst.relativePath) || dstRaw.endsWith('/') || dstRaw === '.')

      if (sources.length > 1 && !dstIsDir) {
        return new StageOutput(1, '', `cp: 目标 '${dstRaw}' 不是目录\n`)
      }

      for (let s = 0; s < sources.length; s++) {
        const src = resolveVirtualPath(sources[s], ctx.cwd)
        if (src.space === 'attachments') {
          if (src.relativePath === '') {
            if (!recursive) {
              return new StageOutput(1, '', `cp: 略过目录 '${sources[s]}'（需使用 -r 或 attachments import --all）\n`)
            }
            const attEntries = listSessionVirtualAttachments(ctx.sessionId)
            for (let a = 0; a < attEntries.length; a++) {
              const entry = attEntries[a]
              const bytes = this.readRegisteredAttachmentBytes(entry.attachment)
              const destRel = dstIsDir
                ? (dst.relativePath === '' ? entry.virtualName : `${dst.relativePath}/${entry.virtualName}`)
                : `${dst.relativePath}/${entry.virtualName}`
              const normalizedDest = normalizePythonWorkspacePath(destRel)
              if (dst.space === 'output') {
                this.stageArtifactBytes(normalizedDest, bytes, ctx)
              } else {
                workspace.writeBytes(ctx.sessionId, normalizedDest, bytes)
              }
            }
            continue
          }
          const entry = resolveSessionVirtualAttachment(ctx.sessionId, src.relativePath)
          if (entry === null) {
            return new StageOutput(1, '', `cp: 未找到输入附件 '${sources[s]}'（可执行 ls -la ${VIRTUAL_ATTACHMENTS_ROOT} 查看可用附件）\n`)
          }
          const bytes = this.readRegisteredAttachmentBytes(entry.attachment)
          const baseName = sources.length > 1 ? entry.virtualName : entry.sanitizedWorkspaceName
          const targetRel = dstIsDir
            ? (dst.relativePath === '' ? baseName : `${dst.relativePath}/${baseName}`)
            : dst.relativePath
          const normalizedTarget = normalizePythonWorkspacePath(targetRel)
          if (dst.space === 'output') {
            this.stageArtifactBytes(normalizedTarget, bytes, ctx)
          } else {
            workspace.writeBytes(ctx.sessionId, normalizedTarget, bytes)
          }
          continue
        }
        if (src.space !== 'workspace' || src.relativePath === '') {
          return new StageOutput(1, '', `cp: 无效源路径 '${sources[s]}'\n`)
        }
        if (dirs.has(src.relativePath)) {
          if (!recursive) {
            return new StageOutput(1, '', `cp: 略过目录 '${sources[s]}'（需使用 -r）\n`)
          }
          const srcBase = src.relativePath.substring(src.relativePath.lastIndexOf('/') + 1)
          const allFiles = workspace.listFiles(ctx.sessionId)
          for (let f = 0; f < allFiles.length; f++) {
            if (allFiles[f].path.startsWith(`${src.relativePath}/`)) {
              const tail = allFiles[f].path.substring(src.relativePath.length + 1)
              const destRel = dstIsDir
                ? (dst.relativePath === '' ? `${srcBase}/${tail}` : `${dst.relativePath}/${srcBase}/${tail}`)
                : `${dst.relativePath}/${tail}`
              const bytes = workspace.readBytes(ctx.sessionId, allFiles[f].path)
              if (dst.space === 'output') {
                this.stageArtifactBytes(destRel, bytes, ctx)
              } else {
                workspace.writeBytes(ctx.sessionId, destRel, bytes)
              }
            }
          }
          continue
        }
        const bytes = workspace.readBytes(ctx.sessionId, src.relativePath)
        const baseName = src.relativePath.substring(src.relativePath.lastIndexOf('/') + 1)
        const targetRel = dstIsDir
          ? (dst.relativePath === '' ? baseName : `${dst.relativePath}/${baseName}`)
          : dst.relativePath
        if (dst.space === 'output') {
          this.stageArtifactBytes(targetRel, bytes, ctx)
        } else {
          workspace.writeBytes(ctx.sessionId, targetRel, bytes)
        }
      }
      return new StageOutput(0, '', '')
    } catch (err) {
      return new StageOutput(1, '', `cp: ${err instanceof Error ? err.message : `${err}`}\n`)
    }
  }

  private cmdMv(args: string[], ctx: ShellRuntimeContext, workspace: PythonWorkspaceService): StageOutput {
    const positional = args.filter((a: string): boolean => !a.startsWith('-'))
    if (positional.length < 2) {
      return new StageOutput(1, '', 'mv: 需要源路径与目标路径\n')
    }
    for (let i = 0; i < positional.length - 1; i++) {
      try {
        const src = resolveVirtualPath(positional[i], ctx.cwd)
        if (src.space === 'attachments') {
          return new StageOutput(1, '', `mv: '${positional[i]}' 位于只读输入附件目录 ${VIRTUAL_ATTACHMENTS_ROOT}，请改用 cp 导入工作区\n`)
        }
      } catch (_err) {}
    }
    const copyRes = this.cmdCp(['-r'].concat(positional), ctx, workspace)
    if (copyRes.exitCode !== 0) {
      return new StageOutput(copyRes.exitCode, copyRes.stdout, copyRes.stderr.replace(/^cp:/, 'mv:'))
    }
    const sources = positional.slice(0, positional.length - 1)
    return this.cmdRm(['-rf'].concat(sources), ctx, workspace)
  }

  private maybeAttachNativeMultimodal(
    relPath: string,
    bytes: Uint8Array,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService,
    overrideRegistered?: RegisteredDocumentAttachment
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
    } else {
      let modifiedAt = 0
      const list = workspace.listFiles(ctx.sessionId)
      for (let i = 0; i < list.length; i++) {
        if (list[i].path === relPath) {
          modifiedAt = list[i].modifiedAt
          break
        }
      }
      id = `workspace:${relPath}:${modifiedAt}`
      diskPath = workspace.getFilePath(ctx.sessionId, relPath)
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

  private buildRegisteredWorkspaceAttachment(
    relPath: string,
    bytes: Uint8Array,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): RegisteredDocumentAttachment {
    const mime = getWorkspaceMimeType(relPath)
    let modifiedAt = 0
    const list = workspace.listFiles(ctx.sessionId)
    for (let i = 0; i < list.length; i++) {
      if (list[i].path === relPath) {
        modifiedAt = list[i].modifiedAt
        break
      }
    }
    const filePath = workspace.getFilePath(ctx.sessionId, relPath)
    const attachment = new MessageAttachment(
      `workspace:${relPath}:${modifiedAt}`,
      mime.startsWith('image/') ? AttachmentType.IMAGE : AttachmentType.FILE,
      relPath,
      filePath,
      mime,
      bytes.byteLength
    )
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
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService,
    overrideRegistered?: RegisteredDocumentAttachment
  ): Promise<StageOutput> {
    const mime = overrideRegistered !== undefined &&
      overrideRegistered.mimeType.trim() !== '' &&
      overrideRegistered.mimeType.trim().toLowerCase() !== 'application/octet-stream'
      ? overrideRegistered.mimeType.trim().toLowerCase()
      : getWorkspaceMimeType(relPath)
    const lower = relPath.toLowerCase()
    const resolveRegistered = (): RegisteredDocumentAttachment => {
      return overrideRegistered !== undefined
        ? overrideRegistered
        : this.buildRegisteredWorkspaceAttachment(relPath, bytes, ctx, workspace)
    }

    // 1. Images: native vision -> ModLens gateway -> local CoreVisionKit OCR
    if (mime.startsWith('image/') && mime !== 'image/svg+xml') {
      if (!opts.forceText && !opts.forceOcr) {
        const mmHint = this.maybeAttachNativeMultimodal(relPath, bytes, ctx, workspace, overrideRegistered)
        if (mmHint !== '') {
          return new StageOutput(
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
              return new StageOutput(0, `[view · 视觉分析] ${displayLabel}:\n${modLensJson}\n`, '')
            }
          } catch (_err) {
          }
        }
        const ocrRes = await getImageTextRecognitionService().recognizeAttachment(registered, opts.maxChars)
        if (ocrRes.ok && ocrRes.text.trim() !== '') {
          const truncNote = ocrRes.truncated ? `\n... [OCR 文本已截断至 ${opts.maxChars} 字符]` : ''
          return new StageOutput(
            0,
            `[view · 本地 OCR] ${displayLabel} (${mime}, ${formatHumanBytes(bytes.byteLength)}):\n${ocrRes.text}${truncNote}\n`,
            ''
          )
        }
        return new StageOutput(
          0,
          `[view] ${displayLabel} (${mime}, ${formatHumanBytes(bytes.byteLength)}): ${ocrRes.message}\n`,
          ''
        )
      }

      const registered = resolveRegistered()
      const ocrRes = await getImageTextRecognitionService().recognizeAttachment(registered, opts.maxChars)
      if (ocrRes.ok && ocrRes.text.trim() !== '') {
        const truncNote = ocrRes.truncated ? `\n... [OCR 文本已截断至 ${opts.maxChars} 字符]` : ''
        return new StageOutput(0, `${ocrRes.text}${truncNote}\n`, '')
      }
      return new StageOutput(0, `[${displayLabel}: ${ocrRes.message}]\n`, '')
    }

    // 2. PDF: page-image rendering (`--pages` / `--images`) OR native PDF / text-layer + auto-OCR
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
          return new StageOutput(1, '', `view: ${displayLabel}: ${render.message}\n`)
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
          return new StageOutput(
            0,
            `[view · PDF 页面图] ${displayLabel}: 共 ${render.pageCount} 页，已渲染第 [${renderedNums.join(', ')}] 页并作为本轮原生图片输入附上 (nativeInput=true)，可直接查看版面、图表、表格与公式，无需调用外部 PDF 或视觉工具。\n`,
            ''
          )
        }
        const body = pageTexts.length > 0 ? pageTexts.join('\n\n') : '[未识别到页面文字]'
        return new StageOutput(
          0,
          `[view · PDF 页面 OCR] ${displayLabel} (共 ${render.pageCount} 页，第 [${renderedNums.join(', ')}] 页):\n${body}\n`,
          ''
        )
      }

      if (!opts.forceText && !opts.forceOcr) {
        const mmHint = this.maybeAttachNativeMultimodal(relPath, bytes, ctx, workspace, overrideRegistered)
        if (mmHint !== '') {
          return new StageOutput(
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
        return new StageOutput(0, `${pdfRes.text}${truncNote}${visionTip}\n`, '')
      }
      return new StageOutput(1, '', `view: ${displayLabel}: ${pdfRes.message}${visionTip}\n`)
    }

    // 3. Office documents (.docx / .xlsx): native document input -> local OOXML structured extraction
    if (lower.endsWith('.docx') || lower.endsWith('.xlsx')) {
      const ext = lower.endsWith('.xlsx') ? '.xlsx' : '.docx'
      if (!opts.forceText && !opts.forceOcr) {
        const mmHint = this.maybeAttachNativeMultimodal(relPath, bytes, ctx, workspace, overrideRegistered)
        if (mmHint !== '') {
          return new StageOutput(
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
        return new StageOutput(0, `${officeRes.text}${truncNote}\n`, '')
      }
      return new StageOutput(1, '', `view: ${displayLabel}: ${officeRes.message}\n`)
    }

    // 4. Plain UTF-8 text or generic binary fallback
    const text = decodeWorkspaceText(bytes, relPath)
    if (text !== undefined) {
      return new StageOutput(0, text === '' || text.endsWith('\n') ? text : `${text}\n`, '')
    }
    const mmHint = this.maybeAttachNativeMultimodal(relPath, bytes, ctx, workspace, overrideRegistered)
    return new StageOutput(0, `[二进制文件: ${relPath} | ${mime} | ${bytes.byteLength} 字节${mmHint}]\n`, '')
  }

  private async cmdView(
    args: string[],
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): Promise<StageOutput> {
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
        if (!Number.isNaN(parsed) && parsed > 0) {
          opts.maxPages = parsed
        }
        i += 2
        continue
      }
      if (a.startsWith('--max-pages=')) {
        const parsed = Number.parseInt(a.substring('--max-pages='.length), 10)
        if (!Number.isNaN(parsed) && parsed > 0) {
          opts.maxPages = parsed
        }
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
        if (!Number.isNaN(parsed) && parsed > 0) {
          opts.maxChars = parsed
        }
        i += 2
        continue
      }
      if ((a === '--prompt' || a === '--focus') && i + 1 < args.length) {
        opts.prompt = args[i + 1].trim()
        i += 2
        continue
      }
      if (!a.startsWith('-')) {
        targets.push(a)
      }
      i++
    }

    if (targets.length === 0) {
      return new StageOutput(
        1,
        '',
        '用法: view [--pages 1-4] [--images] [--text] [--ocr] [--prompt "关注点"] <文件...>\n'
      )
    }
    if (ctx.sessionId === '' || !workspace.isReady()) {
      return new StageOutput(1, '', 'view: 当前没有活动会话工作区\n')
    }

    const outChunks: string[] = []
    const errChunks: string[] = []
    let exitCode = 0
    for (let t = 0; t < targets.length; t++) {
      try {
        const resolved = resolveVirtualPath(targets[t], ctx.cwd)
        let bytes: Uint8Array
        let effectiveRel = resolved.relativePath
        let overrideReg: RegisteredDocumentAttachment | undefined = undefined
        if (resolved.space === 'attachments') {
          if (resolved.relativePath === '') {
            exitCode = 1
            errChunks.push(`view: ${targets[t]}: 请指定具体的输入附件文件名或 attachmentId\n`)
            continue
          }
          const entry = resolveSessionVirtualAttachment(ctx.sessionId, resolved.relativePath)
          if (entry === null) {
            exitCode = 1
            errChunks.push(`view: ${targets[t]}: 未找到该输入附件\n`)
            continue
          }
          bytes = this.readRegisteredAttachmentBytes(entry.attachment)
          effectiveRel = entry.sanitizedWorkspaceName
          overrideReg = entry.attachment
        } else if (resolved.space === 'workspace' && resolved.relativePath !== '') {
          bytes = workspace.readBytes(ctx.sessionId, resolved.relativePath)
        } else {
          exitCode = 1
          errChunks.push(`view: ${targets[t]}: 请提供有效的文件路径\n`)
          continue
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
          overrideReg
        )
        if (sub.exitCode !== 0) {
          exitCode = sub.exitCode
        }
        if (sub.stdout !== '') {
          outChunks.push(sub.stdout)
        }
        if (sub.stderr !== '') {
          errChunks.push(sub.stderr)
        }
      } catch (err) {
        exitCode = 1
        errChunks.push(`view: ${targets[t]}: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new StageOutput(exitCode, outChunks.join(''), errChunks.join(''))
  }

  private async cmdPdfToText(
    args: string[],
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): Promise<StageOutput> {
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
        if (!Number.isNaN(parsed) && parsed > 0) {
          opts.maxChars = parsed
        }
        i += 2
        continue
      }
      if (!a.startsWith('-') || a === '-') {
        positional.push(a)
      }
      i++
    }
    if (positional.length === 0 || positional[0] === '-') {
      return new StageOutput(1, '', '用法: pdftotext [--ocr] <input.pdf> [output.txt|-]\n')
    }
    if (ctx.sessionId === '' || !workspace.isReady()) {
      return new StageOutput(1, '', 'pdftotext: 当前没有活动会话工作区\n')
    }
    try {
      const src = resolveVirtualPath(positional[0], ctx.cwd)
      let bytes: Uint8Array
      let effectiveRel = src.relativePath
      let overrideReg: RegisteredDocumentAttachment | undefined = undefined
      if (src.space === 'attachments' && src.relativePath !== '') {
        const entry = resolveSessionVirtualAttachment(ctx.sessionId, src.relativePath)
        if (entry === null) {
          return new StageOutput(1, '', `pdftotext: ${positional[0]}: 未找到该输入附件\n`)
        }
        bytes = this.readRegisteredAttachmentBytes(entry.attachment)
        effectiveRel = entry.sanitizedWorkspaceName
        overrideReg = entry.attachment
      } else if (src.space === 'workspace' && src.relativePath !== '') {
        bytes = workspace.readBytes(ctx.sessionId, src.relativePath)
      } else {
        return new StageOutput(1, '', `pdftotext: ${positional[0]}: 无效的 PDF 路径\n`)
      }
      const extracted = await this.inspectWorkspaceRichFile(
        effectiveRel,
        positional[0],
        bytes,
        opts,
        ctx,
        workspace,
        overrideReg
      )
      if (extracted.exitCode !== 0) {
        return new StageOutput(extracted.exitCode, extracted.stdout, extracted.stderr.replace(/^view:/, 'pdftotext:'))
      }
      if (positional.length >= 2 && positional[1] !== '-') {
        this.writeRedirectionTarget(positional[1], extracted.stdout, false, ctx, workspace)
        return new StageOutput(0, '', '')
      }
      return extracted
    } catch (err) {
      return new StageOutput(1, '', `pdftotext: ${err instanceof Error ? err.message : `${err}`}\n`)
    }
  }

  private async cmdCat(
    args: string[],
    stdinData: string,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): Promise<StageOutput> {
    let numberLines = false
    const files: string[] = []
    for (let i = 0; i < args.length; i++) {
      if (args[i] === '-n' || args[i] === '-b') {
        numberLines = true
      } else if (!args[i].startsWith('-') || args[i] === '-') {
        files.push(args[i])
      }
    }

    let currentLineNum = 1

    const applyNumbering = (content: string): string => {
      if (!numberLines || content === '') {
        return content
      }
      const hasTrailingNewline = content.endsWith('\n')
      const raw = hasTrailingNewline ? content.substring(0, content.length - 1) : content
      const lines = raw.split('\n')
      const numbered: string[] = []
      for (let i = 0; i < lines.length; i++) {
        const num = `${currentLineNum++}`.padStart(6, ' ')
        numbered.push(`${num}\t${lines[i]}`)
      }
      return numbered.join('\n') + (hasTrailingNewline ? '\n' : '')
    }

    if (files.length === 0) {
      return new StageOutput(0, applyNumbering(stdinData), '')
    }

    const chunks: string[] = []
    for (let i = 0; i < files.length; i++) {
      if (files[i] === '-') {
        chunks.push(applyNumbering(stdinData))
        continue
      }
      try {
        const resolved = resolveVirtualPath(files[i], ctx.cwd)
        if ((resolved.space !== 'workspace' && resolved.space !== 'attachments') || resolved.relativePath === '') {
          return new StageOutput(1, chunks.join(''), `cat: ${files[i]}: 是一个目录\n`)
        }
        let bytes: Uint8Array
        let effectiveRel = resolved.relativePath
        let overrideReg: RegisteredDocumentAttachment | undefined = undefined
        if (resolved.space === 'attachments') {
          const entry = resolveSessionVirtualAttachment(ctx.sessionId, resolved.relativePath)
          if (entry === null) {
            return new StageOutput(1, chunks.join(''), `cat: ${files[i]}: 未找到该输入附件\n`)
          }
          bytes = this.readRegisteredAttachmentBytes(entry.attachment)
          effectiveRel = entry.sanitizedWorkspaceName
          overrideReg = entry.attachment
        } else {
          bytes = workspace.readBytes(ctx.sessionId, resolved.relativePath)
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
              overrideReg
            )
            if (richOut.stdout !== '') {
              chunks.push(richOut.stdout)
            }
            if (richOut.exitCode !== 0 && richOut.stderr !== '') {
              return new StageOutput(richOut.exitCode, chunks.join(''), richOut.stderr)
            }
          } else {
            const mmHint = this.maybeAttachNativeMultimodal(effectiveRel, bytes, ctx, workspace, overrideReg)
            chunks.push(`[二进制文件: ${effectiveRel} | ${mime} | ${bytes.byteLength} 字节${mmHint}]\n`)
          }
        } else {
          chunks.push(applyNumbering(text))
        }
      } catch (err) {
        return new StageOutput(1, chunks.join(''), `cat: ${files[i]}: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new StageOutput(0, chunks.join(''), '')
  }

  private cmdTee(
    args: string[],
    stdinData: string,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): StageOutput {
    let append = false
    const targets: string[] = []
    for (let i = 0; i < args.length; i++) {
      if (args[i] === '-a' || args[i] === '--append') {
        append = true
      } else if (!args[i].startsWith('-')) {
        targets.push(args[i])
      }
    }
    try {
      for (let i = 0; i < targets.length; i++) {
        this.writeRedirectionTarget(targets[i], stdinData, append, ctx, workspace)
      }
      return new StageOutput(0, stdinData, '')
    } catch (err) {
      return new StageOutput(1, stdinData, `tee: ${err instanceof Error ? err.message : `${err}`}\n`)
    }
  }

  private cmdHeadTail(
    args: string[],
    stdinData: string,
    isHead: boolean,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): StageOutput {
    let count = 10
    const files: string[] = []
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-n' && i + 1 < args.length) {
        const parsed = Number.parseInt(args[i + 1], 10)
        if (!Number.isNaN(parsed) && parsed >= 0) count = parsed
        i += 2
        continue
      }
      if (/^-[0-9]+$/.test(a)) {
        count = Number.parseInt(a.substring(1), 10)
        i++
        continue
      }
      if (!a.startsWith('-')) {
        files.push(a)
      }
      i++
    }

    const sliceLines = (content: string): string => {
      if (content === '' || count === 0) return ''
      const normalized = content.replace(/\r\n/g, '\n')
      const hasTrail = normalized.endsWith('\n')
      const lines = (hasTrail ? normalized.substring(0, normalized.length - 1) : normalized).split('\n')
      const selected = isHead ? lines.slice(0, count) : lines.slice(Math.max(0, lines.length - count))
      return `${selected.join('\n')}\n`
    }

    if (files.length === 0) {
      return new StageOutput(0, sliceLines(stdinData), '')
    }

    const out: string[] = []
    const cmdName = isHead ? 'head' : 'tail'
    for (let f = 0; f < files.length; f++) {
      try {
        const resolved = resolveVirtualPath(files[f], ctx.cwd)
        const bytes = this.readVirtualFileBytes(resolved, files[f], ctx, workspace)
        const nameHint = resolved.space === 'attachments'
          ? (resolveSessionVirtualAttachment(ctx.sessionId, resolved.relativePath)?.sanitizedWorkspaceName ?? resolved.relativePath)
          : resolved.relativePath
        const text = decodeWorkspaceText(bytes, nameHint)
        if (text === undefined) {
          return new StageOutput(1, out.join(''), `${cmdName}: ${files[f]}: 二进制文件无法按行截取\n`)
        }
        if (files.length > 1) {
          out.push(`${f > 0 ? '\n' : ''}==> ${files[f]} <==\n`)
        }
        out.push(sliceLines(text))
      } catch (err) {
        return new StageOutput(1, out.join(''), `${cmdName}: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new StageOutput(0, out.join(''), '')
  }

  private cmdWc(
    args: string[],
    stdinData: string,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): StageOutput {
    let showLines = false
    let showWords = false
    let showBytes = false
    const files: string[] = []
    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a.startsWith('-') && a.length > 1) {
        if (a.includes('l')) showLines = true
        if (a.includes('w')) showWords = true
        if (a.includes('c') || a.includes('m')) showBytes = true
      } else {
        files.push(a)
      }
    }
    if (!showLines && !showWords && !showBytes) {
      showLines = true
      showWords = true
      showBytes = true
    }

    const formatStats = (lines: number, words: number, bytes: number, label: string): string => {
      const cols: string[] = []
      if (showLines) cols.push(`${lines}`.padStart(7, ' '))
      if (showWords) cols.push(`${words}`.padStart(7, ' '))
      if (showBytes) cols.push(`${bytes}`.padStart(7, ' '))
      return label !== '' ? `${cols.join(' ')} ${label}` : cols.join(' ').trim()
    }

    const countText = (text: string, byteLen: number, label: string): string => {
      let lineCount = 0
      for (let i = 0; i < text.length; i++) {
        if (text.charCodeAt(i) === 10) lineCount++
      }
      const trimmed = text.trim()
      const wordCount = trimmed === '' ? 0 : trimmed.split(/\s+/).length
      return formatStats(lineCount, wordCount, byteLen, label)
    }

    if (files.length === 0) {
      const bytes = new util.TextEncoder().encodeInto(stdinData).byteLength
      return new StageOutput(0, `${countText(stdinData, bytes, '')}\n`, '')
    }

    const outLines: string[] = []
    let totalL = 0
    let totalW = 0
    let totalB = 0
    for (let i = 0; i < files.length; i++) {
      try {
        const resolved = resolveVirtualPath(files[i], ctx.cwd)
        const bytes = this.readVirtualFileBytes(resolved, files[i], ctx, workspace)
        const nameHint = resolved.space === 'attachments'
          ? (resolveSessionVirtualAttachment(ctx.sessionId, resolved.relativePath)?.sanitizedWorkspaceName ?? resolved.relativePath)
          : resolved.relativePath
        const text = decodeWorkspaceText(bytes, nameHint) ?? ''
        let lc = 0
        for (let c = 0; c < text.length; c++) {
          if (text.charCodeAt(c) === 10) lc++
        }
        const wc = text.trim() === '' ? 0 : text.trim().split(/\s+/).length
        totalL += lc
        totalW += wc
        totalB += bytes.byteLength
        outLines.push(formatStats(lc, wc, bytes.byteLength, files[i]))
      } catch (err) {
        return new StageOutput(1, '', `wc: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    if (files.length > 1) {
      outLines.push(formatStats(totalL, totalW, totalB, 'total'))
    }
    return new StageOutput(0, `${outLines.join('\n')}\n`, '')
  }

  private cmdGrep(
    cmd: string,
    args: string[],
    stdinData: string,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): StageOutput {
    let ignoreCase = false
    let showLineNum = cmd === 'rg'
    let recursive = cmd === 'rg'
    let invert = false
    let countOnly = false
    let filesOnly = false
    let fixedStrings = false
    let beforeCtx = 0
    let afterCtx = 0
    const positional: string[] = []

    let i = 0
    while (i < args.length) {
      const a = args[i]
      if ((a === '-C' || a === '-A' || a === '-B') && i + 1 < args.length) {
        const n = Math.max(0, Number.parseInt(args[i + 1], 10) || 0)
        if (a === '-C') {
          beforeCtx = n
          afterCtx = n
        } else if (a === '-A') {
          afterCtx = n
        } else {
          beforeCtx = n
        }
        i += 2
        continue
      }
      if (a === '-e' && i + 1 < args.length) {
        positional.push(args[i + 1])
        i += 2
        continue
      }
      if (a.startsWith('-') && a.length > 1 && a !== '--') {
        if (a.includes('i')) ignoreCase = true
        if (a.includes('n')) showLineNum = true
        if (a.includes('r') || a.includes('R')) recursive = true
        if (a.includes('v')) invert = true
        if (a.includes('c')) countOnly = true
        if (a.includes('l')) filesOnly = true
        if (a.includes('F')) fixedStrings = true
        i++
        continue
      }
      if (a !== '--') {
        positional.push(a)
      }
      i++
    }

    if (positional.length === 0) {
      return new StageOutput(2, '', `${cmd}: 缺少匹配模式\n`)
    }

    const patternRaw = positional[0]
    const targetArgs = positional.slice(1)
    const escapedPattern = fixedStrings ? patternRaw.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') : patternRaw
    let regex: RegExp
    try {
      regex = new RegExp(escapedPattern, ignoreCase ? 'i' : '')
    } catch (_err) {
      const fallbackEsc = patternRaw.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
      regex = new RegExp(fallbackEsc, ignoreCase ? 'i' : '')
    }

    const outLines: string[] = []
    let matchedAny = false

    const scanContent = (content: string, displayLabel: string, showFilePrefix: boolean): void => {
      const raw = content.replace(/\r\n/g, '\n')
      const lines = (raw.endsWith('\n') ? raw.substring(0, raw.length - 1) : raw).split('\n')
      if (raw === '') return
      const hitIndices: number[] = []
      for (let idx = 0; idx < lines.length; idx++) {
        const hit = regex.test(lines[idx])
        if (invert ? !hit : hit) {
          hitIndices.push(idx)
        }
      }
      if (hitIndices.length > 0) {
        matchedAny = true
      }
      if (filesOnly) {
        if (hitIndices.length > 0 && displayLabel !== '') {
          outLines.push(displayLabel)
        }
        return
      }
      if (countOnly) {
        outLines.push(showFilePrefix ? `${displayLabel}:${hitIndices.length}` : `${hitIndices.length}`)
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
          if (showFilePrefix && displayLabel !== '') {
            prefix += `${displayLabel}:`
          }
          if (showLineNum) {
            prefix += `${ln + 1}:`
          }
          outLines.push(`${prefix}${lines[ln]}`)
        }
      }
    }

    if (targetArgs.length === 0 && !recursive) {
      scanContent(stdinData, '', false)
      return new StageOutput(matchedAny ? 0 : 1, outLines.length > 0 ? `${outLines.join('\n')}\n` : '', '')
    }

    const effectiveTargets = targetArgs.length > 0 ? targetArgs : ['.']
    const allFiles = workspace.listFiles(ctx.sessionId)
    const dirs = new Set<string>(this.collectAllWorkspaceDirectories(ctx.sessionId, workspace))

    class SearchPair {
      rel: string = ''
      label: string = ''
      constructor(rel: string, label: string) {
        this.rel = rel
        this.label = label
      }
    }
    const pairs: SearchPair[] = []

    for (let t = 0; t < effectiveTargets.length; t++) {
      try {
        const resolved = resolveVirtualPath(effectiveTargets[t], ctx.cwd)
        const rel = resolved.relativePath
        if (rel === '' || dirs.has(rel)) {
          if (!recursive) {
            return new StageOutput(2, '', `${cmd}: ${effectiveTargets[t]}: 是一个目录\n`)
          }
          const pfx = rel === '' ? '' : `${rel}/`
          for (let f = 0; f < allFiles.length; f++) {
            if (pfx === '' || allFiles[f].path.startsWith(pfx)) {
              const display = ctx.cwd !== '' && allFiles[f].path.startsWith(`${ctx.cwd}/`)
                ? allFiles[f].path.substring(ctx.cwd.length + 1)
                : allFiles[f].path
              pairs.push(new SearchPair(allFiles[f].path, display))
            }
          }
        } else {
          pairs.push(new SearchPair(rel, effectiveTargets[t]))
        }
      } catch (err) {
        return new StageOutput(2, '', `${cmd}: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }

    const showPrefix = pairs.length > 1 || recursive
    for (let p = 0; p < pairs.length; p++) {
      try {
        const bytes = workspace.readBytes(ctx.sessionId, pairs[p].rel)
        const text = decodeWorkspaceText(bytes, pairs[p].rel)
        if (text !== undefined) {
          scanContent(text, pairs[p].label, showPrefix)
        }
      } catch (_err) {
      }
    }

    return new StageOutput(matchedAny ? 0 : 1, outLines.length > 0 ? `${outLines.join('\n')}\n` : '', '')
  }

  private cmdFind(args: string[], ctx: ShellRuntimeContext, workspace: PythonWorkspaceService): StageOutput {
    let startRaw = '.'
    let nameGlob = ''
    let ignoreCaseName = false
    let filterType = ''
    let maxDepth = 99
    let i = 0
    if (args.length > 0 && !args[0].startsWith('-')) {
      startRaw = args[0]
      i = 1
    }
    while (i < args.length) {
      const a = args[i]
      if ((a === '-name' || a === '-iname') && i + 1 < args.length) {
        nameGlob = args[i + 1]
        ignoreCaseName = a === '-iname'
        i += 2
        continue
      }
      if (a === '-type' && i + 1 < args.length) {
        filterType = args[i + 1]
        i += 2
        continue
      }
      if (a === '-maxdepth' && i + 1 < args.length) {
        maxDepth = Math.max(0, Number.parseInt(args[i + 1], 10) || 0)
        i += 2
        continue
      }
      i++
    }

    try {
      const resolved = resolveVirtualPath(startRaw, ctx.cwd)
      const rootRel = resolved.relativePath
      const prefix = rootRel === '' ? '' : `${rootRel}/`
      const files = workspace.listFiles(ctx.sessionId)
      const dirs = this.collectAllWorkspaceDirectories(ctx.sessionId, workspace)
      const nameRegex = nameGlob !== ''
        ? new RegExp(globToRegExp(nameGlob).source, ignoreCaseName ? 'i' : '')
        : null

      const out: string[] = []
      const cleanStart = startRaw.endsWith('/') && startRaw.length > 1
        ? startRaw.substring(0, startRaw.length - 1)
        : startRaw

      if (filterType !== 'f' && (nameRegex === null || nameRegex.test(cleanStart.split('/').pop() ?? '.'))) {
        out.push(cleanStart)
      }

      for (let d = 0; d < dirs.length; d++) {
        const path = dirs[d]
        if (prefix !== '' && !path.startsWith(prefix)) continue
        const sub = prefix === '' ? path : path.substring(prefix.length)
        const depth = sub.split('/').length
        if (depth > maxDepth || filterType === 'f') continue
        const base = sub.substring(sub.lastIndexOf('/') + 1)
        if (nameRegex !== null && !nameRegex.test(base)) continue
        out.push(cleanStart === '.' ? `./${sub}` : `${cleanStart}/${sub}`)
      }

      for (let f = 0; f < files.length; f++) {
        const path = files[f].path
        if (prefix !== '' && !path.startsWith(prefix) && path !== rootRel) continue
        const sub = path === rootRel ? '' : (prefix === '' ? path : path.substring(prefix.length))
        const depth = sub === '' ? 0 : sub.split('/').length
        if (depth > maxDepth || filterType === 'd') continue
        const base = path.substring(path.lastIndexOf('/') + 1)
        if (nameRegex !== null && !nameRegex.test(base)) continue
        out.push(sub === '' ? cleanStart : (cleanStart === '.' ? `./${sub}` : `${cleanStart}/${sub}`))
      }

      out.sort()
      return new StageOutput(0, out.length > 0 ? `${out.join('\n')}\n` : '', '')
    } catch (err) {
      return new StageOutput(1, '', `find: ${err instanceof Error ? err.message : `${err}`}\n`)
    }
  }

  private cmdSed(
    args: string[],
    stdinData: string,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): StageOutput {
    let quiet = false
    let inPlace = false
    let expr = ''
    const files: string[] = []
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
        // Handle macOS style `sed -i '' 's/a/b/' file`
        if (a === '-i' && i + 1 < args.length && args[i + 1] === '') {
          i += 2
        } else {
          i++
        }
        continue
      }
      if (a === '-e' && i + 1 < args.length) {
        expr = args[i + 1]
        i += 2
        continue
      }
      if (a === '-E' || a === '-r') {
        i++
        continue
      }
      if (expr === '') {
        expr = a
      } else {
        files.push(a)
      }
      i++
    }

    if (expr === '') {
      return new StageOutput(1, '', 'sed: 缺少脚本表达式\n')
    }

    const applySed = (text: string): string => {
      const normalized = text.replace(/\r\n/g, '\n')
      const hasTrail = normalized.endsWith('\n')
      const lines = normalized === '' ? [] :
        (hasTrail ? normalized.substring(0, normalized.length - 1) : normalized).split('\n')

      // Range print: `10,30p` or `15p` or `10,$p`
      const rangeMatch = /^([0-9]+)(?:,([0-9]+|\$))?p$/.exec(expr.trim())
      if (rangeMatch !== null) {
        const startLn = Math.max(1, Number.parseInt(rangeMatch[1], 10))
        const endLn = rangeMatch[2] === undefined
          ? startLn
          : (rangeMatch[2] === '$' ? lines.length : Number.parseInt(rangeMatch[2], 10))
        const picked: string[] = []
        for (let idx = 0; idx < lines.length; idx++) {
          const ln = idx + 1
          if (!quiet) {
            picked.push(lines[idx])
          }
          if (ln >= startLn && ln <= endLn) {
            picked.push(lines[idx])
          }
        }
        return picked.length > 0 ? `${picked.join('\n')}\n` : ''
      }

      // Substitute: `s/pat/rep/flags` with arbitrary delimiter
      if (expr.startsWith('s') && expr.length >= 4) {
        const delim = expr.charAt(1)
        const parts: string[] = []
        let buf = ''
        let p = 2
        while (p < expr.length) {
          if (expr.charAt(p) === '\\' && p + 1 < expr.length && expr.charAt(p + 1) === delim) {
            buf += delim
            p += 2
            continue
          }
          if (expr.charAt(p) === delim) {
            parts.push(buf)
            buf = ''
            p++
            continue
          }
          buf += expr.charAt(p)
          p++
        }
        parts.push(buf)
        if (parts.length >= 2) {
          const pat = parts[0]
          const rep = decodeAnsiCQuote(parts[1]).replace(/\\([0-9])/g, '$$$1')
          const flagsStr = parts.length >= 3 ? parts[2] : ''
          let jsFlags = ''
          if (flagsStr.includes('g')) jsFlags += 'g'
          if (flagsStr.includes('i')) jsFlags += 'i'
          const re = new RegExp(pat, jsFlags)
          const transformed: string[] = []
          for (let idx = 0; idx < lines.length; idx++) {
            transformed.push(lines[idx].replace(re, rep))
          }
          return transformed.length > 0 ? `${transformed.join('\n')}${hasTrail ? '\n' : ''}` : ''
        }
      }

      return quiet ? '' : text
    }

    if (files.length === 0) {
      return new StageOutput(0, applySed(stdinData), '')
    }

    const out: string[] = []
    for (let f = 0; f < files.length; f++) {
      try {
        const resolved = resolveVirtualPath(files[f], ctx.cwd)
        const bytes = this.readVirtualFileBytes(resolved, files[f], ctx, workspace)
        const nameHint = resolved.space === 'attachments'
          ? (resolveSessionVirtualAttachment(ctx.sessionId, resolved.relativePath)?.sanitizedWorkspaceName ?? resolved.relativePath)
          : resolved.relativePath
        const text = decodeWorkspaceText(bytes, nameHint)
        if (text === undefined) {
          return new StageOutput(1, '', `sed: ${files[f]}: 不支持编辑二进制文件\n`)
        }
        const updated = applySed(text)
        if (inPlace) {
          workspace.writeFile(ctx.sessionId, resolved.relativePath, updated)
        } else {
          out.push(updated)
        }
      } catch (err) {
        return new StageOutput(1, '', `sed: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new StageOutput(0, out.join(''), '')
  }

  private cmdSort(
    args: string[],
    stdinData: string,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): StageOutput {
    let reverse = false
    let unique = false
    let numeric = false
    const files: string[] = []
    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a.startsWith('-') && a.length > 1) {
        if (a.includes('r')) reverse = true
        if (a.includes('u')) unique = true
        if (a.includes('n')) numeric = true
      } else {
        files.push(a)
      }
    }
    let source = stdinData
    if (files.length > 0) {
      const parts: string[] = []
      for (let i = 0; i < files.length; i++) {
        try {
          const resolved = resolveVirtualPath(files[i], ctx.cwd)
          parts.push(decodeWorkspaceText(workspace.readBytes(ctx.sessionId, resolved.relativePath), resolved.relativePath) ?? '')
        } catch (err) {
          return new StageOutput(1, '', `sort: ${err instanceof Error ? err.message : `${err}`}\n`)
        }
      }
      source = parts.join('\n')
    }
    const norm = source.replace(/\r\n/g, '\n')
    if (norm === '') return new StageOutput(0, '', '')
    let lines = (norm.endsWith('\n') ? norm.substring(0, norm.length - 1) : norm).split('\n')
    lines.sort((a: string, b: string): number => {
      const cmp = numeric ? ((Number.parseFloat(a) || 0) - (Number.parseFloat(b) || 0)) : a.localeCompare(b)
      return reverse ? -cmp : cmp
    })
    if (unique) {
      const dedup: string[] = []
      for (let i = 0; i < lines.length; i++) {
        if (i === 0 || lines[i] !== lines[i - 1]) dedup.push(lines[i])
      }
      lines = dedup
    }
    return new StageOutput(0, `${lines.join('\n')}\n`, '')
  }

  private cmdUniq(
    args: string[],
    stdinData: string,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): StageOutput {
    let countPrefix = false
    const files: string[] = []
    for (let i = 0; i < args.length; i++) {
      if (args[i] === '-c') countPrefix = true
      else if (!args[i].startsWith('-')) files.push(args[i])
    }
    let source = stdinData
    if (files.length > 0) {
      try {
        const resolved = resolveVirtualPath(files[0], ctx.cwd)
        source = decodeWorkspaceText(workspace.readBytes(ctx.sessionId, resolved.relativePath), resolved.relativePath) ?? ''
      } catch (err) {
        return new StageOutput(1, '', `uniq: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    const norm = source.replace(/\r\n/g, '\n')
    if (norm === '') return new StageOutput(0, '', '')
    const lines = (norm.endsWith('\n') ? norm.substring(0, norm.length - 1) : norm).split('\n')
    const out: string[] = []
    let idx = 0
    while (idx < lines.length) {
      let run = 1
      while (idx + run < lines.length && lines[idx + run] === lines[idx]) {
        run++
      }
      out.push(countPrefix ? `${`${run}`.padStart(7, ' ')} ${lines[idx]}` : lines[idx])
      idx += run
    }
    return new StageOutput(0, `${out.join('\n')}\n`, '')
  }

  private cmdCut(
    args: string[],
    stdinData: string,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): StageOutput {
    let delim = '\t'
    let fieldsSpec = ''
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
      if (!a.startsWith('-')) files.push(a)
      i++
    }
    let source = stdinData
    if (files.length > 0) {
      try {
        const resolved = resolveVirtualPath(files[0], ctx.cwd)
        source = decodeWorkspaceText(workspace.readBytes(ctx.sessionId, resolved.relativePath), resolved.relativePath) ?? ''
      } catch (err) {
        return new StageOutput(1, '', `cut: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    if (source === '' || fieldsSpec === '') {
      return new StageOutput(0, source, '')
    }
    const indices: number[] = []
    const segs = fieldsSpec.split(',')
    for (let s = 0; s < segs.length; s++) {
      if (segs[s].includes('-')) {
        const pair = segs[s].split('-')
        const start = Math.max(1, Number.parseInt(pair[0], 10) || 1)
        const end = Math.min(64, Number.parseInt(pair[1], 10) || 64)
        for (let k = start; k <= end; k++) indices.push(k - 1)
      } else {
        const k = Number.parseInt(segs[s], 10)
        if (k >= 1) indices.push(k - 1)
      }
    }
    const norm = source.replace(/\r\n/g, '\n')
    const lines = (norm.endsWith('\n') ? norm.substring(0, norm.length - 1) : norm).split('\n')
    const out: string[] = []
    for (let l = 0; l < lines.length; l++) {
      const cols = lines[l].split(delim)
      const picked: string[] = []
      for (let c = 0; c < indices.length; c++) {
        if (indices[c] < cols.length) picked.push(cols[indices[c]])
      }
      out.push(picked.join(delim))
    }
    return new StageOutput(0, `${out.join('\n')}\n`, '')
  }

  private cmdStatFile(
    cmd: string,
    args: string[],
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): StageOutput {
    const targets = args.filter((a: string): boolean => !a.startsWith('-'))
    if (targets.length === 0) {
      return new StageOutput(1, '', `${cmd}: 缺少文件操作数\n`)
    }
    const dirs = new Set<string>(this.collectAllWorkspaceDirectories(ctx.sessionId, workspace))
    const out: string[] = []
    for (let i = 0; i < targets.length; i++) {
      try {
        const resolved = resolveVirtualPath(targets[i], ctx.cwd)
        if (resolved.relativePath === '' || (resolved.space === 'workspace' && dirs.has(resolved.relativePath))) {
          out.push(`${targets[i]}: directory`)
          continue
        }
        let bytes: Uint8Array
        let effectiveRel = resolved.relativePath
        let overrideReg: RegisteredDocumentAttachment | undefined = undefined
        if (resolved.space === 'attachments') {
          const entry = resolveSessionVirtualAttachment(ctx.sessionId, resolved.relativePath)
          if (entry === null) {
            return new StageOutput(1, '', `${cmd}: 无法访问 '${targets[i]}': 未找到该输入附件\n`)
          }
          bytes = this.readRegisteredAttachmentBytes(entry.attachment)
          effectiveRel = entry.sanitizedWorkspaceName
          overrideReg = entry.attachment
        } else {
          bytes = workspace.readBytes(ctx.sessionId, resolved.relativePath)
        }
        const mime = getWorkspaceMimeType(effectiveRel)
        const text = decodeWorkspaceText(bytes, effectiveRel)
        const mmHint = text === undefined
          ? this.maybeAttachNativeMultimodal(effectiveRel, bytes, ctx, workspace, overrideReg)
          : ''
        if (cmd === 'file') {
          const kindDesc = text !== undefined ? `UTF-8 text (${text.split('\n').length} lines)` : `binary (${mime})`
          out.push(`${targets[i]}: ${kindDesc}, ${bytes.byteLength} bytes${mmHint}`)
        } else {
          out.push(`  File: ${targets[i]}\n  Size: ${bytes.byteLength}  Type: ${mime}${text !== undefined ? ' (UTF-8)' : ' (binary)'}${mmHint}`)
        }
      } catch (err) {
        return new StageOutput(1, '', `${cmd}: ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    }
    return new StageOutput(0, `${out.join('\n')}\n`, '')
  }

  private cmdDiff(args: string[], ctx: ShellRuntimeContext, workspace: PythonWorkspaceService): StageOutput {
    const files = args.filter((a: string): boolean => !a.startsWith('-'))
    if (files.length < 2) {
      return new StageOutput(2, '', 'diff: 需要两个待比较文件路径\n')
    }
    try {
      const left = resolveVirtualPath(files[0], ctx.cwd)
      const right = resolveVirtualPath(files[1], ctx.cwd)
      const leftText = decodeWorkspaceText(workspace.readBytes(ctx.sessionId, left.relativePath), left.relativePath)
      const rightText = decodeWorkspaceText(workspace.readBytes(ctx.sessionId, right.relativePath), right.relativePath)
      if (leftText === undefined || rightText === undefined) {
        return new StageOutput(1, `Binary files ${files[0]} and ${files[1]} differ\n`, '')
      }
      const diff = computeUnifiedTextDiff(leftText, rightText, 3, 200, 16000)
      if (diff.diffPreview === '') {
        return new StageOutput(0, '', '')
      }
      return new StageOutput(1, `--- a/${files[0]}\n+++ b/${files[1]}\n${diff.diffPreview}\n`, '')
    } catch (err) {
      return new StageOutput(2, '', `diff: ${err instanceof Error ? err.message : `${err}`}\n`)
    }
  }

  private async cmdPip(
    args: string[],
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): Promise<StageOutput> {
    if (args.length === 0 || args[0] === '--version' || args[0] === '-V') {
      return new StageOutput(0, 'pip 24.0 (Pyodide micropip virtual environment)\n', '')
    }
    const sub = args[0]
    const state = this.loadSessionState(ctx.sessionId)
    const fullAccess = workspace.hasFullAccess(ctx.sessionId)

    if (sub === 'list' || sub === 'freeze') {
      if (state.installedPackages.length === 0) {
        return new StageOutput(0,
          sub === 'list' ? 'Package (Pyodide stdlib + auto-loaded scientific stack active)\n' : '', '')
      }
      return new StageOutput(0, `${state.installedPackages.join('\n')}\n`, '')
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
      return new StageOutput(0, `Successfully uninstalled ${targets.join(' ')}\n`, '')
    }

    if (sub === 'install') {
      const specs: string[] = []
      let i = 1
      while (i < args.length) {
        const a = args[i]
        if (a === '-r' && i + 1 < args.length) {
          try {
            const reqPath = resolveVirtualPath(args[i + 1], ctx.cwd)
            const reqText = decodeWorkspaceText(
              workspace.readBytes(ctx.sessionId, reqPath.relativePath),
              reqPath.relativePath
            ) ?? ''
            const reqLines = reqText.split(/\r?\n/)
            for (let r = 0; r < reqLines.length; r++) {
              const clean = reqLines[r].split('#')[0].trim()
              if (clean !== '') specs.push(clean)
            }
          } catch (err) {
            return new StageOutput(1, '', `pip install: 无法读取 ${args[i + 1]}: ${err instanceof Error ? err.message : `${err}`}\n`)
          }
          i += 2
          continue
        }
        if (!a.startsWith('-')) {
          specs.push(a)
        }
        i++
      }
      if (specs.length === 0) {
        return new StageOutput(1, '', 'pip install: 请指定至少一个包名（如 pip install seaborn pypdf）\n')
      }
      const normalized = normalizePythonPackageSpecs(specs, fullAccess)
      for (let s = 0; s < specs.length; s++) {
        if (!normalized.includes(specs[s].trim())) {
          const hint = !fullAccess && specs[s].startsWith('http')
            ? '（外部 wheel 直链需先通过 request_full_access: true 申请工作区完全网络权限）'
            : ''
          return new StageOutput(1, '', `pip install: 不支持的依赖规范 '${specs[s]}'${hint}\n`)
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
      return new StageOutput(0, `Successfully registered for session Python runtime: ${normalized.join(', ')}\n`, '')
    }

    return new StageOutput(1, '', `pip: 不支持的子命令 '${sub}'（支持 install / uninstall / list / freeze）\n`)
  }

  private async cmdCurl(
    args: string[],
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): Promise<StageOutput> {
    let outPath = ''
    let remoteName = false
    let urlTarget = ''
    let i = 0
    while (i < args.length) {
      const a = args[i]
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
      if ((a === '-H' || a === '-X' || a === '-d' || a === '--data' || a === '-A') && i + 1 < args.length) {
        i += 2
        continue
      }
      if (!a.startsWith('-') && urlTarget === '') {
        urlTarget = a
      }
      i++
    }
    if (urlTarget === '') {
      return new StageOutput(2, '', 'curl: 缺少 HTTP(S) URL 参数\n')
    }
    if (!workspace.hasFullAccess(ctx.sessionId)) {
      return new StageOutput(
        1,
        '',
        'curl: 当前会话工作区尚未开启完全网络权限。请先调用本工具并传 request_full_access: true 与 reason 说明下载用途，待用户批准后再下载。\n'
      )
    }
    const isCancelled = (): boolean => ctx.toolContext !== undefined ? ctx.toolContext.isCancelled() : false
    try {
      if (remoteName && outPath === '') {
        const rawName = urlTarget.split('?')[0].split('#')[0].split('/').pop() ?? 'downloaded_file'
        outPath = rawName !== '' ? rawName : 'downloaded_file'
      }
      if (outPath !== '') {
        const resolved = resolveVirtualPath(outPath, ctx.cwd)
        if (resolved.space !== 'workspace' || resolved.relativePath === '') {
          return new StageOutput(1, '', `curl: 无效保存路径 '${outPath}'\n`)
        }
        const saved = await workspace.downloadFile(ctx.sessionId, resolved.relativePath, urlTarget, isCancelled)
        return new StageOutput(0, `Saved ${saved.path} (${saved.size} bytes)\n`, '')
      }
      const bytes = await workspace.fetchExternalBytes(ctx.sessionId, urlTarget, isCancelled)
      const text = decodeWorkspaceText(bytes, 'response.txt')
      if (text === undefined) {
        return new StageOutput(1, '', `curl: 响应为二进制数据（${bytes.byteLength} 字节），请使用 -o <文件名> 保存到工作区\n`)
      }
      return new StageOutput(0, text, '')
    } catch (err) {
      return new StageOutput(1, '', `curl: ${err instanceof Error ? err.message : `${err}`}\n`)
    }
  }

  private async cmdWget(
    args: string[],
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService
  ): Promise<StageOutput> {
    let outPath = ''
    let urlTarget = ''
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if ((a === '-O' || a === '--output-document') && i + 1 < args.length) {
        outPath = args[i + 1]
        i += 2
        continue
      }
      if (!a.startsWith('-') && urlTarget === '') {
        urlTarget = a
      }
      i++
    }
    if (urlTarget === '') {
      return new StageOutput(2, '', 'wget: 缺少 HTTP(S) URL 参数\n')
    }
    if (outPath === '-') {
      return await this.cmdCurl([urlTarget], ctx, workspace)
    }
    if (outPath === '') {
      const rawName = urlTarget.split('?')[0].split('#')[0].split('/').pop() ?? 'index.html'
      outPath = rawName !== '' ? rawName : 'index.html'
    }
    return await this.cmdCurl(['-o', outPath, urlTarget], ctx, workspace)
  }

  private async cmdPython(
    args: string[],
    stdinData: string,
    ctx: ShellRuntimeContext,
    workspace: PythonWorkspaceService,
    forcedPackages: string[] = []
  ): Promise<StageOutput> {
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
          return new StageOutput(2, '', 'python3: -c 需要代码字符串参数\n')
        }
        mode = 'code'
        targetPayload = args[i + 1]
        pyArgv = ['-c'].concat(args.slice(i + 2))
        break
      }
      if (a === '-m') {
        if (i + 1 >= args.length) {
          return new StageOutput(2, '', 'python3: -m 需要模块名称参数\n')
        }
        const modName = args[i + 1]
        const modArgs = args.slice(i + 2)
        if (modName === 'pip') {
          return await this.cmdPip(modArgs, ctx, workspace)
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
      return new StageOutput(0, 'Python 3.12 (Pyodide WebAssembly Sandbox)\n', '')
    }

    let scriptRelativePath = ''
    if (mode === 'script') {
      try {
        const resolved = resolveVirtualPath(targetPayload, ctx.cwd)
        if (resolved.space !== 'workspace' || resolved.relativePath === '') {
          return new StageOutput(2, '', `python3: 无法打开脚本 '${targetPayload}'\n`)
        }
        scriptRelativePath = resolved.relativePath
        // Verify file exists before booting Pyodide
        workspace.getFilePath(ctx.sessionId, scriptRelativePath)
      } catch (err) {
        return new StageOutput(2, '', `python3: 无法打开文件 '${targetPayload}': ${err instanceof Error ? err.message : `${err}`}\n`)
      }
    } else if (mode === 'stdin' && stdinData.trim() === '') {
      return new StageOutput(0, 'Python 3.12 (非交互虚拟终端：请使用 python3 script.py、python3 -c "..." 或 python3 - << \'PY\')\n', '')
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
    ctx.env.forEach((val: string, key: string) => {
      if (key !== 'PYTHON_OUTPUT_DIR' && key !== 'XCUBE_PYTHON_OUTPUT_DIR' && key !== 'PYTHON_WORKSPACE_DIR') {
        envRecord[key] = val
      }
    })

    const runnerCode = this.buildPythonCliBootstrapCode(
      mode,
      mode === 'script' ? scriptRelativePath : (mode === 'stdin' ? stdinData : targetPayload),
      ctx.cwd,
      pyArgv,
      mode === 'stdin' ? '' : stdinData,
      envRecord
    )

    const mounted = ctx.sessionId !== '' && workspace.isReady()
      ? new PyodideWorkspaceRequest(workspace.snapshot(ctx.sessionId), [])
      : undefined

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
      return new StageOutput(1, '', `Python 运行时未就绪：${pyResult.error}\n`)
    }

    if (mounted !== undefined && pyResult.workspaceCaptured) {
      try {
        workspace.syncSnapshot(ctx.sessionId, pyResult.workspaceFiles)
      } catch (syncErr) {
        ctx.warnings.push(`工作区文件同步失败: ${syncErr instanceof Error ? syncErr.message : `${syncErr}`}`)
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
      // Helpful when someone runs `python -c "1 + 2"` expecting expression output
      return new StageOutput(0, `${pyResult.result}\n`, '')
    }

    return new StageOutput(exitCode, outLines, errText)
  }

  private buildPythonCliBootstrapCode(
    mode: 'code' | 'module' | 'stdin' | 'script',
    payload: string,
    relativeCwd: string,
    pyArgv: string[],
    stdinText: string,
    extraEnv: Record<string, string>
  ): string {
    // Embed code/script source directly so Pyodide's `loadPackagesFromImports` also scans inline `-c` / stdin imports!
    const preloadImportsComment = (mode === 'code' || mode === 'stdin')
      ? payload
      : ''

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
      if (!addedAny) {
        lines.push('    pass')
      }
    }

    lines.push(
      'import io as _xcube_io',
      'import os as _xcube_os',
      'import runpy as _xcube_runpy',
      'import sys as _xcube_sys',
      'import traceback as _xcube_tb',
      `_xcube_ws_root = globals().get('PYTHON_WORKSPACE_DIR', _xcube_os.getcwd())`,
      `_xcube_rel_cwd = ${JSON.stringify(relativeCwd)}`,
      '_xcube_target_cwd = _xcube_os.path.join(_xcube_ws_root, _xcube_rel_cwd) if _xcube_rel_cwd else _xcube_ws_root',
      'if _xcube_os.path.isdir(_xcube_target_cwd):',
      '    _xcube_os.chdir(_xcube_target_cwd)',
      'for _xcube_p in (_xcube_target_cwd, _xcube_ws_root):',
      '    if _xcube_p not in _xcube_sys.path:',
      '        _xcube_sys.path.insert(0, _xcube_p)',
      `_xcube_extra_env = ${JSON.stringify(extraEnv)}`,
      'for _xcube_k, _xcube_v in _xcube_extra_env.items():',
      '    _xcube_os.environ[_xcube_k] = _xcube_v',
      `_xcube_prev_argv = _xcube_sys.argv[:]`,
      `_xcube_prev_stdin = _xcube_sys.stdin`,
      `_xcube_sys.argv = ${JSON.stringify(pyArgv.length > 0 ? pyArgv : ['python3'])}`,
      `_xcube_sys.stdin = _xcube_io.StringIO(${JSON.stringify(stdinText)})`,
      '_xcube_exit_code = 0',
      '_xcube_last_expr = None',
      'try:'
    )

    if (mode === 'script') {
      lines.push(
        `    _xcube_script_full = _xcube_os.path.join(_xcube_ws_root, ${JSON.stringify(payload)})`,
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
    if (sessionId === '') {
      return new PersistedTerminalState()
    }
    const cached = this.stateCache.get(sessionId)
    if (cached !== undefined) {
      return cached
    }
    const state = new PersistedTerminalState()
    const raw = getPythonWorkspaceService().readTerminalStateJson(sessionId)
    if (raw.trim() !== '') {
      try {
        const parsed = JSON.parse(raw) as PersistedTerminalState
        if (Array.isArray(parsed.installedPackages)) {
          state.installedPackages = parsed.installedPackages.filter((item: string): boolean => typeof item === 'string')
        }
        if (Array.isArray(parsed.records)) {
          state.records = parsed.records
        }
      } catch (_err) {
      }
    }
    this.stateCache.set(sessionId, state)
    return state
  }

  private saveSessionState(sessionId: string, state: PersistedTerminalState): void {
    if (sessionId === '') {
      return
    }
    this.stateCache.set(sessionId, state)
    getPythonWorkspaceService().writeTerminalStateJson(sessionId, JSON.stringify(state))
  }
}

export function getWorkspaceTerminalService(): WorkspaceTerminalService {
  return WorkspaceTerminalService.getInstance()
}
