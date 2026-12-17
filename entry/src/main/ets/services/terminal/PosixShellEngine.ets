import {
  formatPosixMode,
  globPatternToRegExp,
  SUPPORTED_VIRTUAL_BINARIES,
  TerminalVirtualFs,
  VIRTUAL_ATTACHMENTS_ROOT,
  VIRTUAL_OUTPUT_ROOT,
  VIRTUAL_TMP_ROOT,
  VIRTUAL_WORKSPACE_ROOT
} from './TerminalVirtualFs'

const MAX_LOOP_ITERATIONS: number = 25000
const MAX_CALL_DEPTH: number = 64

export class ShellCommandOutput {
  exitCode: number = 0
  stdout: string = ''
  stderr: string = ''

  constructor(exitCode: number = 0, stdout: string = '', stderr: string = '') {
    this.exitCode = exitCode
    this.stdout = stdout
    this.stderr = stderr
  }
}

export class ShellOptionFlags {
  errexit: boolean = false
  nounset: boolean = false
  xtrace: boolean = false
  pipefail: boolean = false

  clone(): ShellOptionFlags {
    const c = new ShellOptionFlags()
    c.errexit = this.errexit
    c.nounset = this.nounset
    c.xtrace = this.xtrace
    c.pipefail = this.pipefail
    return c
  }

  formatFlags(): string {
    let s = 'B'
    if (this.errexit) s = `e${s}`
    if (this.nounset) s = `u${s}`
    if (this.xtrace) s = `x${s}`
    return s
  }
}

class ShellControlSignal extends Error {
  readonly signalKind: 'return' | 'break' | 'continue' | 'exit'
  readonly code: number
  levels: number
  stdout: string = ''
  stderr: string = ''

  constructor(
    kind: 'return' | 'break' | 'continue' | 'exit',
    code: number = 0,
    levels: number = 1,
    stdout: string = '',
    stderr: string = ''
  ) {
    super(`shell_${kind}`)
    this.signalKind = kind
    this.code = code
    this.levels = Math.max(1, levels)
    this.stdout = stdout
    this.stderr = stderr
  }
}

export type ExternalCommandDispatcher = (
  argv: string[],
  stdinData: string,
  state: PosixShellState,
  effectiveEnv: Map<string, string>
) => Promise<ShellCommandOutput>

export class ShellFunctionDef {
  name: string = ''
  body: ShellAstNode

  constructor(name: string, body: ShellAstNode) {
    this.name = name
    this.body = body
  }
}

export class PosixShellState {
  cwd: string = VIRTUAL_WORKSPACE_ROOT
  oldPwd: string = VIRTUAL_WORKSPACE_ROOT
  dirStack: string[] = []
  vars: Map<string, string> = new Map()
  exportedKeys: Set<string> = new Set()
  readonlyKeys: Set<string> = new Set()
  arrays: Map<string, string[]> = new Map()
  localFrames: Map<string, string | null>[] = []
  aliases: Map<string, string> = new Map()
  functions: Map<string, ShellFunctionDef> = new Map()
  traps: Map<string, string> = new Map()
  history: string[] = []
  positional: string[] = []
  scriptName: string = 'bash'
  lastExitCode: number = 0
  options: ShellOptionFlags = new ShellOptionFlags()
  callDepth: number = 0
  loopDepth: number = 0
  readonly vfs: TerminalVirtualFs
  readonly isCancelled: () => boolean
  readonly dispatcher: ExternalCommandDispatcher

  constructor(
    vfs: TerminalVirtualFs,
    dispatcher: ExternalCommandDispatcher,
    isCancelled: () => boolean
  ) {
    this.vfs = vfs
    this.dispatcher = dispatcher
    this.isCancelled = isCancelled
    this.setExportedVar('HOME', VIRTUAL_WORKSPACE_ROOT)
    this.setExportedVar('PWD', VIRTUAL_WORKSPACE_ROOT)
    this.setExportedVar('OLDPWD', VIRTUAL_WORKSPACE_ROOT)
    this.setExportedVar('USER', 'sandbox')
    this.setExportedVar('LOGNAME', 'sandbox')
    this.setExportedVar('SHELL', '/bin/bash')
    this.setExportedVar('PATH', '/usr/local/bin:/usr/bin:/bin:/workspace/bin')
    this.setExportedVar('TMPDIR', VIRTUAL_TMP_ROOT)
    this.setExportedVar('LANG', 'C.UTF-8')
    this.setExportedVar('TERM', 'xterm-256color')
    this.setExportedVar('PYTHON_WORKSPACE_DIR', VIRTUAL_WORKSPACE_ROOT)
    this.setExportedVar('PYTHON_OUTPUT_DIR', VIRTUAL_OUTPUT_ROOT)
    this.setExportedVar('XCUBE_PYTHON_OUTPUT_DIR', VIRTUAL_OUTPUT_ROOT)
    this.setExportedVar('ATTACHMENTS_DIR', VIRTUAL_ATTACHMENTS_ROOT)
    this.setExportedVar('XCUBE_ATTACHMENTS_DIR', VIRTUAL_ATTACHMENTS_ROOT)
  }

  setVar(name: string, value: string): void {
    if (this.readonlyKeys.has(name)) {
      throw new Error(`${name}: 只读变量`)
    }
    this.vars.set(name, value)
    if (name === 'PWD') {
      this.cwd = value
    }
  }

  setExportedVar(name: string, value: string): void {
    this.setVar(name, value)
    this.exportedKeys.add(name)
  }

  setLocalVar(name: string, value: string | null): void {
    if (this.localFrames.length > 0) {
      const top = this.localFrames[this.localFrames.length - 1]
      if (!top.has(name)) {
        top.set(name, this.vars.has(name) ? (this.vars.get(name) ?? '') : null)
      }
    }
    if (value !== null) {
      this.vars.set(name, value)
    } else if (!this.vars.has(name)) {
      this.vars.set(name, '')
    }
  }

  unsetVar(name: string): void {
    if (this.readonlyKeys.has(name)) {
      throw new Error(`${name}: 只读变量不可取消`)
    }
    this.vars.delete(name)
    this.exportedKeys.delete(name)
    this.arrays.delete(name)
  }

  getVar(name: string): string | undefined {
    if (name === '?') return `${this.lastExitCode}`
    if (name === '$') return '1000'
    if (name === '!') return '0'
    if (name === '#') return `${this.positional.length}`
    if (name === '0') return this.scriptName
    if (name === '-') return this.options.formatFlags()
    if (name === '*' || name === '@') return this.positional.join(' ')
    if (name === 'PWD') return this.cwd
    if (name === 'OLDPWD') return this.oldPwd
    if (name === 'RANDOM') return `${Math.floor(Math.random() * 32768)}`
    if (/^[1-9][0-9]*$/.test(name)) {
      const idx = Number.parseInt(name, 10) - 1
      return idx >= 0 && idx < this.positional.length ? this.positional[idx] : undefined
    }
    if (this.vars.has(name)) {
      return this.vars.get(name)
    }
    const arr = this.arrays.get(name)
    if (arr !== undefined) {
      return arr.length > 0 ? arr[0] : ''
    }
    return undefined
  }

  buildExportedEnv(extraOverrides?: Map<string, string>): Map<string, string> {
    const out = new Map<string, string>()
    this.exportedKeys.forEach((k: string) => {
      const v = this.vars.get(k)
      if (v !== undefined) {
        out.set(k, v)
      }
    })
    out.set('PWD', this.cwd)
    out.set('OLDPWD', this.oldPwd)
    if (extraOverrides !== undefined) {
      extraOverrides.forEach((v: string, k: string) => {
        out.set(k, v)
      })
    }
    return out
  }

  cloneForSubshell(): PosixShellState {
    const sub = new PosixShellState(this.vfs, this.dispatcher, this.isCancelled)
    sub.cwd = this.cwd
    sub.oldPwd = this.oldPwd
    sub.dirStack = this.dirStack.slice()
    sub.vars.clear()
    this.vars.forEach((v: string, k: string) => sub.vars.set(k, v))
    sub.exportedKeys.clear()
    this.exportedKeys.forEach((k: string) => sub.exportedKeys.add(k))
    this.readonlyKeys.forEach((k: string) => sub.readonlyKeys.add(k))
    this.arrays.forEach((arr: string[], k: string) => sub.arrays.set(k, arr.slice()))
    this.aliases.forEach((v: string, k: string) => sub.aliases.set(k, v))
    this.functions.forEach((fn: ShellFunctionDef, k: string) => sub.functions.set(k, fn))
    this.traps.forEach((cmd: string, sig: string) => sub.traps.set(sig, cmd))
    sub.history = this.history.slice()
    sub.positional = this.positional.slice()
    sub.scriptName = this.scriptName
    sub.lastExitCode = this.lastExitCode
    sub.options = this.options.clone()
    sub.callDepth = this.callDepth + 1
    return sub
  }
}

// ---- AST Nodes ----

class RedirNode {
  op: '>' | '>|' | '>>' | '<' | '<<' | '<<-' | '<<<' | '2>' | '2>>' | '2>&1' | '1>&2' | '&>' | '&>>' = '>'
  targetRaw: string = ''
  heredocQuoted: boolean = false
}

class AssignNode {
  name: string = ''
  append: boolean = false
  isArray: boolean = false
  valueRaw: string = ''
  arrayWordsRaw: string[] = []
}

class CaseArmNode {
  patternsRaw: string[] = []
  body: ShellAstNode | null = null
  fallthroughKind: ';;' | ';&' | ';;&' = ';;'
}

class ElifBranchNode {
  cond: ShellAstNode
  body: ShellAstNode

  constructor(cond: ShellAstNode, body: ShellAstNode) {
    this.cond = cond
    this.body = body
  }
}

class ListItemNode {
  node: ShellAstNode
  background: boolean = false

  constructor(node: ShellAstNode, background: boolean = false) {
    this.node = node
    this.background = background
  }
}

class AndOrStepNode {
  op: '&&' | '||'
  right: ShellAstNode

  constructor(op: '&&' | '||', right: ShellAstNode) {
    this.op = op
    this.right = right
  }
}

export class ShellAstNode {
  kind:
    'list' | 'and_or' | 'pipeline' | 'simple' | 'subshell' | 'brace_group' |
    'if' | 'for_in' | 'for_arith' | 'while' | 'until' | 'case' | 'func_def' |
    'arith_cmd' | 'cond_cmd' = 'simple'

  // list
  items: ListItemNode[] = []

  // and_or
  first: ShellAstNode | null = null
  steps: AndOrStepNode[] = []

  // pipeline
  negated: boolean = false
  stages: ShellAstNode[] = []

  // simple
  assignments: AssignNode[] = []
  wordsRaw: string[] = []
  redirs: RedirNode[] = []

  // subshell / brace_group / func_def
  body: ShellAstNode | null = null
  funcName: string = ''

  // if
  cond: ShellAstNode | null = null
  thenBody: ShellAstNode | null = null
  elifBranches: ElifBranchNode[] = []
  elseBody: ShellAstNode | null = null

  // for_in
  loopVar: string = ''
  inWordsRaw: string[] | null = null

  // for_arith / arith_cmd
  arithInit: string = ''
  arithCond: string = ''
  arithStep: string = ''
  arithExpr: string = ''

  // case
  caseWordRaw: string = ''
  caseArms: CaseArmNode[] = []

  // cond_cmd [[ ... ]]
  condTokensRaw: string[] = []
}

// ---- Lexer ----

class ShellToken {
  kind: 'word' | 'op' | 'eof' = 'word'
  value: string = ''
  heredocBody: string = ''
  heredocQuoted: boolean = false

  constructor(kind: 'word' | 'op' | 'eof', value: string) {
    this.kind = kind
    this.value = value
  }
}

class PendingHeredoc {
  token: ShellToken
  delimiter: string = ''
  stripTabs: boolean = false

  constructor(token: ShellToken, delimiter: string, stripTabs: boolean) {
    this.token = token
    this.delimiter = delimiter
    this.stripTabs = stripTabs
  }
}

function scanDoubleParenEnd(src: string, afterOpenIdx: number): number {
  const n = src.length
  let parenDepth = 0
  let i = afterOpenIdx
  while (i < n) {
    const ch = src.charAt(i)
    if (ch === '\\' && i + 1 < n) {
      i += 2
      continue
    }
    if (ch === '\'' || ch === '"' || ch === '`') {
      i = skipBalancedConstruct(src, i)
      continue
    }
    if (ch === '$' && i + 1 < n &&
      (src.charAt(i + 1) === '(' || src.charAt(i + 1) === '{' || src.charAt(i + 1) === '\'')) {
      i = skipBalancedConstruct(src, i)
      continue
    }
    if (parenDepth === 0 && src.startsWith('))', i)) {
      return i + 2
    }
    if (ch === '(') {
      parenDepth++
    } else if (ch === ')' && parenDepth > 0) {
      parenDepth--
    }
    i++
  }
  return i
}

function skipBalancedConstruct(src: string, startIdx: number): number {
  // Assumes src[startIdx..] begins at `$((` or `$(` or `${` or `` ` `` or `'...'` or `"..."` or `$'...'`
  const n = src.length
  if (src.startsWith('$((', startIdx)) {
    return scanDoubleParenEnd(src, startIdx + 3)
  }
  if (src.startsWith('$(', startIdx)) {
    let depth = 1
    let i = startIdx + 2
    while (i < n && depth > 0) {
      const ch = src.charAt(i)
      if (ch === '\\' && i + 1 < n) {
        i += 2
        continue
      }
      if (ch === '\'' || ch === '"') {
        i = skipQuotedSegment(src, i)
        continue
      }
      if (ch === '$' && i + 1 < n && (src.charAt(i + 1) === '(' || src.charAt(i + 1) === '{' || src.charAt(i + 1) === '\'')) {
        i = skipBalancedConstruct(src, i)
        continue
      }
      if (ch === '(') {
        depth++
      } else if (ch === ')') {
        depth--
        if (depth === 0) return i + 1
      }
      i++
    }
    return i
  }
  if (src.startsWith('${', startIdx)) {
    let depth = 1
    let i = startIdx + 2
    while (i < n && depth > 0) {
      const ch = src.charAt(i)
      if (ch === '\\' && i + 1 < n) {
        i += 2
        continue
      }
      if (ch === '\'' || ch === '"') {
        i = skipQuotedSegment(src, i)
        continue
      }
      if (ch === '{') depth++
      else if (ch === '}') {
        depth--
        if (depth === 0) return i + 1
      }
      i++
    }
    return i
  }
  if (src.startsWith('$\'', startIdx)) {
    let i = startIdx + 2
    while (i < n) {
      if (src.charAt(i) === '\\' && i + 1 < n) {
        i += 2
        continue
      }
      if (src.charAt(i) === '\'') return i + 1
      i++
    }
    return i
  }
  if (src.charAt(startIdx) === '`') {
    let i = startIdx + 1
    while (i < n) {
      if (src.charAt(i) === '\\' && i + 1 < n) {
        i += 2
        continue
      }
      if (src.charAt(i) === '`') return i + 1
      i++
    }
    return i
  }
  return skipQuotedSegment(src, startIdx)
}

function skipQuotedSegment(src: string, startIdx: number): number {
  const n = src.length
  const q = src.charAt(startIdx)
  let i = startIdx + 1
  if (q === '\'') {
    while (i < n && src.charAt(i) !== '\'') i++
    return i < n ? i + 1 : i
  }
  if (q === '"') {
    while (i < n) {
      const ch = src.charAt(i)
      if (ch === '\\' && i + 1 < n) {
        i += 2
        continue
      }
      if (ch === '$' && i + 1 < n && (src.charAt(i + 1) === '(' || src.charAt(i + 1) === '{')) {
        i = skipBalancedConstruct(src, i)
        continue
      }
      if (ch === '`') {
        i = skipBalancedConstruct(src, i)
        continue
      }
      if (ch === '"') return i + 1
      i++
    }
    return i
  }
  return i
}

class UnquotedDelimiter {
  delimiter: string = ''
  quoted: boolean = false

  constructor(delimiter: string, quoted: boolean) {
    this.delimiter = delimiter
    this.quoted = quoted
  }
}

class WordReadSlice {
  word: string = ''
  nextPos: number = 0

  constructor(word: string, nextPos: number) {
    this.word = word
    this.nextPos = nextPos
  }
}

class MutableStreamBox {
  data: string = ''

  constructor(data: string) {
    this.data = data
  }
}

function unquoteHeredocDelimiter(raw: string): UnquotedDelimiter {
  let out = ''
  let quoted = false
  let i = 0
  while (i < raw.length) {
    const ch = raw.charAt(i)
    if (ch === '\'' || ch === '"') {
      quoted = true
      const q = ch
      i++
      while (i < raw.length && raw.charAt(i) !== q) {
        out += raw.charAt(i)
        i++
      }
      if (i < raw.length) i++
      continue
    }
    if (ch === '\\' && i + 1 < raw.length) {
      quoted = true
      out += raw.charAt(i + 1)
      i += 2
      continue
    }
    out += ch
    i++
  }
  return new UnquotedDelimiter(out, quoted)
}

function tokenizeShellScript(script: string): ShellToken[] {
  const src = script.replace(/\r\n/g, '\n')
  const n = src.length
  const tokens: ShellToken[] = []
  const pendingHeredocs: PendingHeredoc[] = []
  let inDoubleBracket = false
  let i = 0

  const consumePendingHeredocs = (afterNewlineIdx: number): number => {
    let cursor = afterNewlineIdx
    while (pendingHeredocs.length > 0) {
      const hd = pendingHeredocs.shift()!
      const bodyLines: string[] = []
      while (cursor < n) {
        let lineEnd = src.indexOf('\n', cursor)
        if (lineEnd < 0) lineEnd = n
        const rawLine = src.substring(cursor, lineEnd)
        cursor = lineEnd < n ? lineEnd + 1 : n
        const check = hd.stripTabs ? rawLine.replace(/^\t+/, '') : rawLine
        if (check === hd.delimiter) {
          break
        }
        bodyLines.push(check)
      }
      hd.token.heredocBody = bodyLines.length > 0 ? `${bodyLines.join('\n')}\n` : ''
    }
    return cursor
  }

  const readSingleWord = (startPos: number): WordReadSlice => {
    let p = startPos
    while (p < n) {
      const c = src.charAt(p)
      if (c === ' ' || c === '\t' || c === '\n' || c === ';' || c === '&' || c === '|' ||
        c === '(' || c === ')' || c === '<' || c === '>') {
        break
      }
      if (c === '\\') {
        if (p + 1 < n && src.charAt(p + 1) === '\n') {
          p += 2
          continue
        }
        p = Math.min(n, p + 2)
        continue
      }
      if (c === '\'' || c === '"' || c === '`') {
        p = skipBalancedConstruct(src, p)
        continue
      }
      if (c === '$' && p + 1 < n && (src.charAt(p + 1) === '(' || src.charAt(p + 1) === '{' || src.charAt(p + 1) === '\'')) {
        p = skipBalancedConstruct(src, p)
        continue
      }
      p++
    }
    // Strip line-continuation `\\\n` inside unquoted segments cleanly
    let raw = src.substring(startPos, p)
    if (raw.includes('\\\n')) {
      raw = stripUnquotedLineContinuations(raw)
    }
    return new WordReadSlice(raw, p)
  }

  const readDoubleBracketRegexWord = (startPos: number): WordReadSlice => {
    let p = startPos
    let parenDepth = 0
    let inCharClass = false
    while (p < n) {
      const c = src.charAt(p)
      if (!inCharClass && parenDepth === 0) {
        if (c === ' ' || c === '\t' || c === '\n' || c === ';') {
          break
        }
        if (src.startsWith('&&', p) || src.startsWith('||', p)) {
          break
        }
      }
      if (c === '\n') {
        break
      }
      if (c === '\\') {
        p = Math.min(n, p + 2)
        continue
      }
      if (!inCharClass && (c === '\'' || c === '"' || c === '`')) {
        p = skipBalancedConstruct(src, p)
        continue
      }
      if (!inCharClass && c === '$' && p + 1 < n &&
        (src.charAt(p + 1) === '(' || src.charAt(p + 1) === '{' || src.charAt(p + 1) === '\'')) {
        p = skipBalancedConstruct(src, p)
        continue
      }
      if (c === '[' && !inCharClass) {
        inCharClass = true
        p++
        continue
      }
      if (c === ']' && inCharClass) {
        inCharClass = false
        p++
        continue
      }
      if (!inCharClass) {
        if (c === '(') {
          parenDepth++
        } else if (c === ')') {
          if (parenDepth > 0) {
            parenDepth--
          } else {
            break
          }
        }
      }
      p++
    }
    return new WordReadSlice(src.substring(startPos, p), p)
  }

  while (i < n) {
    const ch = src.charAt(i)
    if (ch === ' ' || ch === '\t') {
      i++
      continue
    }
    if (ch === '\\' && i + 1 < n && src.charAt(i + 1) === '\n') {
      i += 2
      continue
    }
    if (ch === '#') {
      while (i < n && src.charAt(i) !== '\n') i++
      continue
    }
    if (ch === '\n') {
      tokens.push(new ShellToken('op', '\n'))
      i++
      if (pendingHeredocs.length > 0) {
        i = consumePendingHeredocs(i)
      }
      continue
    }

    // Check `((` arithmetic command or C-style `for ((` when in command position or after `for`
    if (src.startsWith('((', i)) {
      const prevTok = tokens.length > 0 ? tokens[tokens.length - 1] : null
      const inCmdPos = prevTok === null ||
        (prevTok.kind === 'op' && (prevTok.value === '\n' || prevTok.value === ';' ||
          prevTok.value === '&&' || prevTok.value === '||' || prevTok.value === '|' ||
          prevTok.value === '(' || prevTok.value === '{')) ||
        (prevTok.kind === 'word' && (prevTok.value === 'for' || prevTok.value === 'if' ||
          prevTok.value === 'elif' || prevTok.value === 'while' || prevTok.value === 'until' ||
          prevTok.value === 'then' || prevTok.value === 'do' || prevTok.value === 'else' || prevTok.value === '!'))
      if (inCmdPos) {
        const endPos = scanDoubleParenEnd(src, i + 2)
        const expr = endPos >= i + 4 && src.endsWith('))', endPos)
          ? src.substring(i + 2, endPos - 2)
          : src.substring(i + 2, endPos)
        const tok = new ShellToken('op', '((')
        tok.heredocBody = expr
        tokens.push(tok)
        i = endPos
        continue
      }
    }

    // Multi-char redirections & operators
    if (src.startsWith(';;&', i)) {
      tokens.push(new ShellToken('op', ';;&'))
      i += 3
      continue
    }
    if (src.startsWith(';;', i)) {
      tokens.push(new ShellToken('op', ';;'))
      i += 2
      continue
    }
    if (src.startsWith(';&', i)) {
      tokens.push(new ShellToken('op', ';&'))
      i += 2
      continue
    }
    if (src.startsWith('<<<', i)) {
      tokens.push(new ShellToken('op', '<<<'))
      i += 3
      continue
    }
    if (src.startsWith('<<-', i) || src.startsWith('<<', i)) {
      const stripTabs = src.startsWith('<<-', i)
      i += stripTabs ? 3 : 2
      while (i < n && (src.charAt(i) === ' ' || src.charAt(i) === '\t')) i++
      const delimRead = readSingleWord(i)
      const delimRaw = delimRead.word
      i = delimRead.nextPos
      const unq = unquoteHeredocDelimiter(delimRaw)
      const hdTok = new ShellToken('op', stripTabs ? '<<-' : '<<')
      hdTok.heredocQuoted = unq.quoted
      tokens.push(hdTok)
      if (unq.delimiter !== '') {
        pendingHeredocs.push(new PendingHeredoc(hdTok, unq.delimiter, stripTabs))
      }
      continue
    }
    if (src.startsWith('2>&1', i)) {
      tokens.push(new ShellToken('op', '2>&1'))
      i += 4
      continue
    }
    if (src.startsWith('1>&2', i)) {
      tokens.push(new ShellToken('op', '1>&2'))
      i += 4
      continue
    }
    if (src.startsWith('>&2', i)) {
      tokens.push(new ShellToken('op', '1>&2'))
      i += 3
      continue
    }
    if (src.startsWith('2>>', i)) {
      tokens.push(new ShellToken('op', '2>>'))
      i += 3
      continue
    }
    if (src.startsWith('&>>', i)) {
      tokens.push(new ShellToken('op', '&>>'))
      i += 3
      continue
    }
    if (src.startsWith('2>', i)) {
      tokens.push(new ShellToken('op', '2>'))
      i += 2
      continue
    }
    if (src.startsWith('1>>', i)) {
      tokens.push(new ShellToken('op', '>>'))
      i += 3
      continue
    }
    if (src.startsWith('1>', i)) {
      tokens.push(new ShellToken('op', '>'))
      i += 2
      continue
    }
    if (src.startsWith('&>', i)) {
      tokens.push(new ShellToken('op', '&>'))
      i += 2
      continue
    }
    if (src.startsWith('>|', i)) {
      tokens.push(new ShellToken('op', '>|'))
      i += 2
      continue
    }
    if (src.startsWith('>>', i)) {
      tokens.push(new ShellToken('op', '>>'))
      i += 2
      continue
    }
    if (src.startsWith('&&', i)) {
      tokens.push(new ShellToken('op', '&&'))
      i += 2
      continue
    }
    if (src.startsWith('||', i)) {
      tokens.push(new ShellToken('op', '||'))
      i += 2
      continue
    }
    if (inDoubleBracket && tokens.length > 0 &&
      tokens[tokens.length - 1].kind === 'word' && tokens[tokens.length - 1].value === '=~') {
      const rxRead = readDoubleBracketRegexWord(i)
      if (rxRead.nextPos > i) {
        tokens.push(new ShellToken('word', rxRead.word))
        i = rxRead.nextPos
        continue
      }
    }

    if (inDoubleBracket && (ch === '<' || ch === '>') &&
      !src.startsWith('<<', i) && !src.startsWith('>>', i)) {
      tokens.push(new ShellToken('word', ch))
      i++
      continue
    }

    if (ch === ';' || ch === '|' || ch === '&' || ch === '(' || ch === ')' || ch === '<' || ch === '>') {
      tokens.push(new ShellToken('op', ch))
      i++
      continue
    }

    const wordRead = readSingleWord(i)
    if (wordRead.nextPos === i) {
      i++
      continue
    }
    if (wordRead.word === '[[') {
      inDoubleBracket = true
    } else if (wordRead.word === ']]' && inDoubleBracket) {
      inDoubleBracket = false
    }
    tokens.push(new ShellToken('word', wordRead.word))
    i = wordRead.nextPos
  }

  tokens.push(new ShellToken('eof', ''))
  return tokens
}

function stripUnquotedLineContinuations(raw: string): string {
  let out = ''
  let i = 0
  let inSingle = false
  while (i < raw.length) {
    const ch = raw.charAt(i)
    if (inSingle) {
      out += ch
      if (ch === '\'') inSingle = false
      i++
      continue
    }
    if (ch === '\'') {
      inSingle = true
      out += ch
      i++
      continue
    }
    if (ch === '\\' && i + 1 < raw.length && raw.charAt(i + 1) === '\n') {
      i += 2
      continue
    }
    if (ch === '\\' && i + 1 < raw.length) {
      out += ch + raw.charAt(i + 1)
      i += 2
      continue
    }
    out += ch
    i++
  }
  return out
}

// ---- Parser ----

function isRedirOp(val: string): boolean {
  return val === '>' || val === '>|' || val === '>>' || val === '<' ||
    val === '<<' || val === '<<-' || val === '<<<' ||
    val === '2>' || val === '2>>' || val === '2>&1' || val === '1>&2' ||
    val === '&>' || val === '&>>'
}

class ShellParser {
  private tokens: ShellToken[]
  private pos: number = 0
  private aliases: Map<string, string>

  constructor(tokens: ShellToken[], aliases: Map<string, string>) {
    this.tokens = tokens
    this.aliases = aliases
  }

  private peek(offset: number = 0): ShellToken {
    const idx = this.pos + offset
    return idx < this.tokens.length ? this.tokens[idx] : this.tokens[this.tokens.length - 1]
  }

  private next(): ShellToken {
    const t = this.peek(0)
    if (this.pos < this.tokens.length - 1) {
      this.pos++
    }
    return t
  }

  private skipNewlines(): void {
    while (this.peek().kind === 'op' && this.peek().value === '\n') {
      this.next()
    }
  }

  private skipSeparators(): void {
    while (this.peek().kind === 'op' && (this.peek().value === '\n' || this.peek().value === ';')) {
      this.next()
    }
  }

  private isWord(val: string, offset: number = 0): boolean {
    const t = this.peek(offset)
    return t.kind === 'word' && t.value === val
  }

  private isOp(val: string, offset: number = 0): boolean {
    const t = this.peek(offset)
    return t.kind === 'op' && t.value === val
  }

  parseProgram(): ShellAstNode {
    const list = this.parseCompoundList(['eof'])
    return list
  }

  private isListStopper(stoppers: string[]): boolean {
    const t = this.peek()
    if (t.kind === 'eof') return true
    for (let i = 0; i < stoppers.length; i++) {
      const s = stoppers[i]
      if ((s === ')' || s === ';;' || s === ';&' || s === ';;&') && t.kind === 'op' && t.value === s) {
        return true
      }
      if (t.kind === 'word' && t.value === s) {
        return true
      }
    }
    return false
  }

  private parseCompoundList(stoppers: string[]): ShellAstNode {
    const node = new ShellAstNode()
    node.kind = 'list'
    this.skipSeparators()
    while (!this.isListStopper(stoppers)) {
      const andOr = this.parseAndOr()
      let bg = false
      if (this.isOp('&')) {
        this.next()
        bg = true
      } else if (this.isOp(';') || this.isOp('\n')) {
        this.next()
      }
      node.items.push(new ListItemNode(andOr, bg))
      this.skipSeparators()
    }
    return node
  }

  private parseAndOr(): ShellAstNode {
    const first = this.parsePipeline()
    const steps: AndOrStepNode[] = []
    while (this.isOp('&&') || this.isOp('||')) {
      const op = this.next().value as '&&' | '||'
      this.skipNewlines()
      const right = this.parsePipeline()
      steps.push(new AndOrStepNode(op, right))
    }
    if (steps.length === 0) {
      return first
    }
    const node = new ShellAstNode()
    node.kind = 'and_or'
    node.first = first
    node.steps = steps
    return node
  }

  private parsePipeline(): ShellAstNode {
    let negated = false
    if (this.isWord('!')) {
      negated = true
      this.next()
    }
    const stages: ShellAstNode[] = [this.parseCommand()]
    while (this.isOp('|')) {
      this.next()
      this.skipNewlines()
      stages.push(this.parseCommand())
    }
    if (!negated && stages.length === 1) {
      return stages[0]
    }
    const node = new ShellAstNode()
    node.kind = 'pipeline'
    node.negated = negated
    node.stages = stages
    return node
  }

  private parseTrailingRedirs(target: RedirNode[]): void {
    while (this.peek().kind === 'op' && isRedirOp(this.peek().value)) {
      target.push(this.parseSingleRedir())
    }
  }

  private parseSingleRedir(): RedirNode {
    const tok = this.next()
    const r = new RedirNode()
    r.op = tok.value as '>' | '>|' | '>>' | '<' | '<<' | '<<-' | '<<<' | '2>' | '2>>' | '2>&1' | '1>&2' | '&>' | '&>>'
    if (r.op === '<<' || r.op === '<<-') {
      r.targetRaw = tok.heredocBody
      r.heredocQuoted = tok.heredocQuoted
      return r
    }
    if (r.op === '2>&1' || r.op === '1>&2') {
      return r
    }
    if (this.peek().kind === 'word') {
      r.targetRaw = this.next().value
    } else {
      throw new Error(`语法错误: 重定向 '${r.op}' 缺少目标文件`)
    }
    return r
  }

  private parseCommand(): ShellAstNode {
    // Subshell `( ... )`
    if (this.isOp('(')) {
      this.next()
      const body = this.parseCompoundList([')'])
      if (!this.isOp(')')) {
        throw new Error('语法错误: 子 Shell 缺少闭合 ")"')
      }
      this.next()
      const node = new ShellAstNode()
      node.kind = 'subshell'
      node.body = body
      this.parseTrailingRedirs(node.redirs)
      return node
    }

    // Arithmetic command `(( expr ))`
    if (this.isOp('((')) {
      const tok = this.next()
      const node = new ShellAstNode()
      node.kind = 'arith_cmd'
      node.arithExpr = tok.heredocBody
      this.parseTrailingRedirs(node.redirs)
      return node
    }

    // Brace group `{ ...; }`
    if (this.isWord('{')) {
      this.next()
      const body = this.parseCompoundList(['}'])
      if (!this.isWord('}')) {
        throw new Error('语法错误: 代码块缺少闭合 "}"（注意 "}" 前需有分号或换行）')
      }
      this.next()
      const node = new ShellAstNode()
      node.kind = 'brace_group'
      node.body = body
      this.parseTrailingRedirs(node.redirs)
      return node
    }

    // Extended test `[[ ... ]]`
    if (this.isWord('[[')) {
      this.next()
      const condNode = new ShellAstNode()
      condNode.kind = 'cond_cmd'
      while (this.peek().kind !== 'eof' && !this.isWord(']]')) {
        const t = this.next()
        if (t.value !== '\n') {
          condNode.condTokensRaw.push(t.value)
        }
      }
      if (!this.isWord(']]')) {
        throw new Error('语法错误: "[[" 缺少闭合 "]]"')
      }
      this.next()
      this.parseTrailingRedirs(condNode.redirs)
      return condNode
    }

    if (this.isWord('if')) return this.parseIf()
    if (this.isWord('for')) return this.parseFor()
    if (this.isWord('while') || this.isWord('until')) return this.parseWhileUntil()
    if (this.isWord('case')) return this.parseCase()
    if (this.isWord('function')) return this.parseFunctionKeyword()

    // `name () { ... }` function definition
    if (this.peek(0).kind === 'word' && /^[A-Za-z_][A-Za-z0-9_-]*$/.test(this.peek(0).value) &&
      this.isOp('(', 1) && this.isOp(')', 2)) {
      const fnName = this.next().value
      this.next() // (
      this.next() // )
      this.skipNewlines()
      const fnBody = this.parseCommand()
      const fnNode = new ShellAstNode()
      fnNode.kind = 'func_def'
      fnNode.funcName = fnName
      fnNode.body = fnBody
      return fnNode
    }

    return this.parseSimpleCommand()
  }

  private parseFunctionKeyword(): ShellAstNode {
    this.next() // consume 'function'
    if (this.peek().kind !== 'word') {
      throw new Error('语法错误: function 后缺少函数名')
    }
    const fnName = this.next().value
    if (this.isOp('(') && this.isOp(')', 1)) {
      this.next()
      this.next()
    }
    this.skipNewlines()
    const body = this.parseCommand()
    const node = new ShellAstNode()
    node.kind = 'func_def'
    node.funcName = fnName
    node.body = body
    return node
  }

  private parseIf(): ShellAstNode {
    this.next() // 'if'
    const cond = this.parseCompoundList(['then'])
    if (!this.isWord('then')) {
      throw new Error('语法错误: if 语句缺少 "then"')
    }
    this.next()
    const thenBody = this.parseCompoundList(['elif', 'else', 'fi'])
    const node = new ShellAstNode()
    node.kind = 'if'
    node.cond = cond
    node.thenBody = thenBody

    while (this.isWord('elif')) {
      this.next()
      const eCond = this.parseCompoundList(['then'])
      if (!this.isWord('then')) {
        throw new Error('语法错误: elif 语句缺少 "then"')
      }
      this.next()
      const eBody = this.parseCompoundList(['elif', 'else', 'fi'])
      node.elifBranches.push(new ElifBranchNode(eCond, eBody))
    }

    if (this.isWord('else')) {
      this.next()
      node.elseBody = this.parseCompoundList(['fi'])
    }

    if (!this.isWord('fi')) {
      throw new Error('语法错误: if 语句缺少闭合 "fi"')
    }
    this.next()
    this.parseTrailingRedirs(node.redirs)
    return node
  }

  private parseFor(): ShellAstNode {
    this.next() // 'for'
    // C-style `for (( init; cond; step )); do ... done`
    if (this.isOp('((')) {
      const arithTok = this.next()
      const parts = splitForArithClauses(arithTok.heredocBody)
      this.skipSeparators()
      if (!this.isWord('do') && !this.isWord('{')) {
        throw new Error('语法错误: for ((...)) 缺少 "do"')
      }
      const closeKw = this.next().value === '{' ? '}' : 'done'
      const body = this.parseCompoundList([closeKw])
      if (!this.isWord(closeKw)) {
        throw new Error(`语法错误: for 循环缺少 "${closeKw}"`)
      }
      this.next()
      const node = new ShellAstNode()
      node.kind = 'for_arith'
      node.arithInit = parts[0]
      node.arithCond = parts[1]
      node.arithStep = parts[2]
      node.body = body
      this.parseTrailingRedirs(node.redirs)
      return node
    }

    if (this.peek().kind !== 'word' || !/^[A-Za-z_][A-Za-z0-9_]*$/.test(this.peek().value)) {
      throw new Error('语法错误: for 后需要合法变量名')
    }
    const varName = this.next().value
    this.skipNewlines()
    let inWords: string[] | null = null
    if (this.isWord('in')) {
      this.next()
      inWords = []
      while (this.peek().kind === 'word') {
        inWords.push(this.next().value)
      }
    }
    if (this.isOp(';') || this.isOp('\n')) {
      this.next()
    }
    this.skipNewlines()
    if (!this.isWord('do') && !this.isWord('{')) {
      throw new Error('语法错误: for 循环缺少 "do"')
    }
    const closeWord = this.next().value === '{' ? '}' : 'done'
    const body = this.parseCompoundList([closeWord])
    if (!this.isWord(closeWord)) {
      throw new Error(`语法错误: for 循环缺少 "${closeWord}"`)
    }
    this.next()
    const node = new ShellAstNode()
    node.kind = 'for_in'
    node.loopVar = varName
    node.inWordsRaw = inWords
    node.body = body
    this.parseTrailingRedirs(node.redirs)
    return node
  }

  private parseWhileUntil(): ShellAstNode {
    const kw = this.next().value // 'while' | 'until'
    const cond = this.parseCompoundList(['do'])
    if (!this.isWord('do')) {
      throw new Error(`语法错误: ${kw} 循环缺少 "do"`)
    }
    this.next()
    const body = this.parseCompoundList(['done'])
    if (!this.isWord('done')) {
      throw new Error(`语法错误: ${kw} 循环缺少 "done"`)
    }
    this.next()
    const node = new ShellAstNode()
    node.kind = kw === 'until' ? 'until' : 'while'
    node.cond = cond
    node.body = body
    this.parseTrailingRedirs(node.redirs)
    return node
  }

  private parseCase(): ShellAstNode {
    this.next() // 'case'
    if (this.peek().kind !== 'word') {
      throw new Error('语法错误: case 后缺少匹配表达式')
    }
    const subjectRaw = this.next().value
    this.skipSeparators()
    if (!this.isWord('in')) {
      throw new Error('语法错误: case 语句缺少 "in"')
    }
    this.next()
    this.skipSeparators()

    const node = new ShellAstNode()
    node.kind = 'case'
    node.caseWordRaw = subjectRaw

    while (this.peek().kind !== 'eof' && !this.isWord('esac')) {
      if (this.isOp('(')) {
        this.next()
      }
      const arm = new CaseArmNode()
      while (this.peek().kind === 'word') {
        arm.patternsRaw.push(this.next().value)
        if (this.isOp('|')) {
          this.next()
        } else {
          break
        }
      }
      if (!this.isOp(')')) {
        throw new Error('语法错误: case 分支模式缺少 ")"')
      }
      this.next()
      this.skipNewlines()
      arm.body = this.parseCompoundList([';;', ';&', ';;&', 'esac'])
      if (this.isOp(';;') || this.isOp(';&') || this.isOp(';;&')) {
        arm.fallthroughKind = this.next().value as ';;' | ';&' | ';;&'
      }
      node.caseArms.push(arm)
      this.skipSeparators()
    }

    if (!this.isWord('esac')) {
      throw new Error('语法错误: case 语句缺少 "esac"')
    }
    this.next()
    this.parseTrailingRedirs(node.redirs)
    return node
  }

  private parseSimpleCommand(): ShellAstNode {
    const node = new ShellAstNode()
    node.kind = 'simple'

    while (this.peek().kind !== 'eof') {
      const t = this.peek()
      if (t.kind === 'op') {
        if (isRedirOp(t.value)) {
          node.redirs.push(this.parseSingleRedir())
          continue
        }
        // Array literal assignment `ARR=(a b c)` when preceded immediately by `ARR=`
        break
      }

      // t.kind === 'word'
      if (node.wordsRaw.length === 0) {
        const assign = this.tryConsumeAssignment()
        if (assign !== null) {
          node.assignments.push(assign)
          continue
        }
      }

      node.wordsRaw.push(this.next().value)
    }

    // Alias expansion on unquoted first word
    if (node.wordsRaw.length > 0 && this.aliases.size > 0) {
      let guard = 0
      const seen = new Set<string>()
      while (guard < 8 && node.wordsRaw.length > 0) {
        const first = node.wordsRaw[0]
        if (!/^[A-Za-z0-9_.-]+$/.test(first) || seen.has(first) || !this.aliases.has(first)) {
          break
        }
        seen.add(first)
        const replacement = this.aliases.get(first)!
        const subToks = tokenizeShellScript(replacement)
        const repWords: string[] = []
        for (let k = 0; k < subToks.length; k++) {
          if (subToks[k].kind === 'word') {
            repWords.push(subToks[k].value)
          }
        }
        if (repWords.length === 0) break
        node.wordsRaw = repWords.concat(node.wordsRaw.slice(1))
        guard++
      }
    }

    return node
  }

  private tryConsumeAssignment(): AssignNode | null {
    const raw = this.peek().value
    const match = /^([A-Za-z_][A-Za-z0-9_]*)(\+?=)([\s\S]*)$/.exec(raw)
    if (match === null) {
      return null
    }
    const name = match[1]
    const op = match[2]
    const rhs = match[3]
    this.next()
    const assign = new AssignNode()
    assign.name = name
    assign.append = op === '+='

    // Array assignment: `ARR=(a b c)` where `rhs === ''` and next token is `(`
    if (rhs === '' && this.isOp('(')) {
      this.next() // (
      assign.isArray = true
      while (this.peek().kind !== 'eof' && !this.isOp(')')) {
        if (this.isOp('\n')) {
          this.next()
          continue
        }
        if (this.peek().kind === 'word') {
          assign.arrayWordsRaw.push(this.next().value)
        } else {
          this.next()
        }
      }
      if (this.isOp(')')) {
        this.next()
      }
      return assign
    }

    assign.valueRaw = rhs
    return assign
  }
}

function splitForArithClauses(raw: string): string[] {
  const parts: string[] = []
  let cur = ''
  let depth = 0
  for (let i = 0; i < raw.length; i++) {
    const c = raw.charAt(i)
    if (c === '(') depth++
    else if (c === ')') depth = Math.max(0, depth - 1)
    if (c === ';' && depth === 0) {
      parts.push(cur.trim())
      cur = ''
    } else {
      cur += c
    }
  }
  parts.push(cur.trim())
  return [
    parts.length > 0 ? parts[0] : '',
    parts.length > 1 ? parts[1] : '',
    parts.length > 2 ? parts[2] : ''
  ]
}

// ---- Arithmetic Expression Evaluator `$(( ... ))` & `(( ... ))` ----

class ArithParser {
  private src: string
  private pos: number = 0
  private state: PosixShellState

  constructor(src: string, state: PosixShellState) {
    this.src = src
    this.state = state
  }

  private skipWs(): void {
    while (this.pos < this.src.length) {
      const c = this.src.charAt(this.pos)
      if (c === ' ' || c === '\t' || c === '\n' || c === '\r') this.pos++
      else break
    }
  }

  private match(op: string): boolean {
    this.skipWs()
    if (this.src.startsWith(op, this.pos)) {
      // Prevent matching `=` when next char is `=`, `|` when `||`, `&` when `&&`, `<` when `<<` or `<=`, etc.
      const nextPos = this.pos + op.length
      const nextCh = nextPos < this.src.length ? this.src.charAt(nextPos) : ''
      if ((op === '=' || op === '!' || op === '<' || op === '>') && nextCh === '=') return false
      if (op === '<' && nextCh === '<') return false
      if (op === '>' && nextCh === '>') return false
      if (op === '&' && (nextCh === '&' || nextCh === '=')) return false
      if (op === '|' && (nextCh === '|' || nextCh === '=')) return false
      if (op === '+' && (nextCh === '+' || nextCh === '=')) return false
      if (op === '-' && (nextCh === '-' || nextCh === '=')) return false
      if (op === '*' && (nextCh === '*' || nextCh === '=')) return false
      if ((op === '/' || op === '%' || op === '^') && nextCh === '=') return false
      this.pos = nextPos
      return true
    }
    return false
  }

  evaluate(): number {
    this.skipWs()
    if (this.pos >= this.src.length) return 0
    let val = this.parseComma()
    this.skipWs()
    return Math.trunc(val)
  }

  private parseComma(): number {
    let v = this.parseAssign()
    while (this.match(',')) {
      v = this.parseAssign()
    }
    return v
  }

  private parseAssign(): number {
    const savePos = this.pos
    this.skipWs()
    const idMatch = /^\$?([A-Za-z_][A-Za-z0-9_]*)/.exec(this.src.substring(this.pos))
    if (idMatch !== null) {
      const varName = idMatch[1]
      const afterId = this.pos + idMatch[0].length
      let p = afterId
      while (p < this.src.length && (this.src.charAt(p) === ' ' || this.src.charAt(p) === '\t')) p++
      const assignOps: string[] = ['<<=', '>>=', '+=', '-=', '*=', '/=', '%=', '&=', '|=', '^=', '=']
      for (let i = 0; i < assignOps.length; i++) {
        const op = assignOps[i]
        if (this.src.startsWith(op, p)) {
          if (op === '=' && p + 1 < this.src.length && this.src.charAt(p + 1) === '=') {
            break
          }
          this.pos = p + op.length
          const rhs = Math.trunc(this.parseAssign())
          const cur = this.readVarInt(varName)
          let res = rhs
          if (op === '+=') res = cur + rhs
          else if (op === '-=') res = cur - rhs
          else if (op === '*=') res = cur * rhs
          else if (op === '/=') {
            if (rhs === 0) throw new Error('算术错误: 除以 0')
            res = Math.trunc(cur / rhs)
          } else if (op === '%=') {
            if (rhs === 0) throw new Error('算术错误: 模 0')
            res = cur % rhs
          } else if (op === '&=') res = cur & rhs
          else if (op === '|=') res = cur | rhs
          else if (op === '^=') res = cur ^ rhs
          else if (op === '<<=') res = cur << rhs
          else if (op === '>>=') res = cur >> rhs
          this.state.setVar(varName, `${Math.trunc(res)}`)
          return Math.trunc(res)
        }
      }
    }
    this.pos = savePos
    return this.parseTernary()
  }

  private parseTernary(): number {
    const cond = this.parseLogicalOr()
    if (this.match('?')) {
      const tVal = this.parseAssign()
      if (!this.match(':')) {
        throw new Error('算术语法错误: 三元运算符缺少 ":"')
      }
      const fVal = this.parseTernary()
      return cond !== 0 ? tVal : fVal
    }
    return cond
  }

  private parseLogicalOr(): number {
    let left = this.parseLogicalAnd()
    while (this.match('||')) {
      const right = this.parseLogicalAnd()
      left = (left !== 0 || right !== 0) ? 1 : 0
    }
    return left
  }

  private parseLogicalAnd(): number {
    let left = this.parseBitOr()
    while (this.match('&&')) {
      const right = this.parseBitOr()
      left = (left !== 0 && right !== 0) ? 1 : 0
    }
    return left
  }

  private parseBitOr(): number {
    let left = this.parseBitXor()
    while (this.match('|')) left = left | this.parseBitXor()
    return left
  }

  private parseBitXor(): number {
    let left = this.parseBitAnd()
    while (this.match('^')) left = left ^ this.parseBitAnd()
    return left
  }

  private parseBitAnd(): number {
    let left = this.parseEquality()
    while (this.match('&')) left = left & this.parseEquality()
    return left
  }

  private parseEquality(): number {
    let left = this.parseRelational()
    while (true) {
      if (this.match('==')) left = left === this.parseRelational() ? 1 : 0
      else if (this.match('!=')) left = left !== this.parseRelational() ? 1 : 0
      else break
    }
    return left
  }

  private parseRelational(): number {
    let left = this.parseShift()
    while (true) {
      if (this.match('<=')) left = left <= this.parseShift() ? 1 : 0
      else if (this.match('>=')) left = left >= this.parseShift() ? 1 : 0
      else if (this.match('<')) left = left < this.parseShift() ? 1 : 0
      else if (this.match('>')) left = left > this.parseShift() ? 1 : 0
      else break
    }
    return left
  }

  private parseShift(): number {
    let left = this.parseAdd()
    while (true) {
      if (this.match('<<')) left = left << this.parseAdd()
      else if (this.match('>>')) left = left >> this.parseAdd()
      else break
    }
    return left
  }

  private parseAdd(): number {
    let left = this.parseMul()
    while (true) {
      if (this.match('+')) left = left + this.parseMul()
      else if (this.match('-')) left = left - this.parseMul()
      else break
    }
    return left
  }

  private parseMul(): number {
    let left = this.parsePower()
    while (true) {
      if (this.match('*')) {
        left = left * this.parsePower()
      } else if (this.match('/')) {
        const r = this.parsePower()
        if (r === 0) throw new Error('算术错误: 除以 0')
        left = Math.trunc(left / r)
      } else if (this.match('%')) {
        const r = this.parsePower()
        if (r === 0) throw new Error('算术错误: 模 0')
        left = left % r
      } else {
        break
      }
    }
    return left
  }

  private parsePower(): number {
    const base = this.parseUnary()
    if (this.match('**')) {
      const exp = this.parsePower()
      if (exp < 0) throw new Error('算术错误: 负指数')
      return Math.trunc(Math.pow(base, exp))
    }
    return base
  }

  private parseUnary(): number {
    this.skipWs()
    if (this.src.startsWith('++', this.pos)) {
      this.pos += 2
      this.skipWs()
      const m = /^\$?([A-Za-z_][A-Za-z0-9_]*)/.exec(this.src.substring(this.pos))
      if (m !== null) {
        this.pos += m[0].length
        const nxt = this.readVarInt(m[1]) + 1
        this.state.setVar(m[1], `${nxt}`)
        return nxt
      }
    }
    if (this.src.startsWith('--', this.pos)) {
      this.pos += 2
      this.skipWs()
      const m = /^\$?([A-Za-z_][A-Za-z0-9_]*)/.exec(this.src.substring(this.pos))
      if (m !== null) {
        this.pos += m[0].length
        const nxt = this.readVarInt(m[1]) - 1
        this.state.setVar(m[1], `${nxt}`)
        return nxt
      }
    }
    if (this.match('+')) return this.parseUnary()
    if (this.match('-')) return -this.parseUnary()
    if (this.match('!')) return this.parseUnary() === 0 ? 1 : 0
    if (this.match('~')) return ~this.parseUnary()
    return this.parsePrimary()
  }

  private parsePrimary(): number {
    this.skipWs()
    if (this.match('(')) {
      const v = this.parseComma()
      if (!this.match(')')) {
        throw new Error('算术语法错误: 缺少 ")"')
      }
      return v
    }
    const tail = this.src.substring(this.pos)
    const hexMatch = /^0[xX]([0-9a-fA-F]+)/.exec(tail)
    if (hexMatch !== null) {
      this.pos += hexMatch[0].length
      return Number.parseInt(hexMatch[1], 16)
    }
    const numMatch = /^[0-9]+/.exec(tail)
    if (numMatch !== null) {
      this.pos += numMatch[0].length
      if (numMatch[0].length > 1 && numMatch[0].startsWith('0') && /^[0-7]+$/.test(numMatch[0])) {
        return Number.parseInt(numMatch[0], 8)
      }
      return Number.parseInt(numMatch[0], 10)
    }
    const varMatch = /^\$?([A-Za-z_][A-Za-z0-9_]*|[0-9]+|\?|#)/.exec(tail)
    if (varMatch !== null) {
      this.pos += varMatch[0].length
      const name = varMatch[1]
      const cur = this.readVarInt(name)
      this.skipWs()
      if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(name)) {
        if (this.src.startsWith('++', this.pos)) {
          this.pos += 2
          this.state.setVar(name, `${cur + 1}`)
          return cur
        }
        if (this.src.startsWith('--', this.pos)) {
          this.pos += 2
          this.state.setVar(name, `${cur - 1}`)
          return cur
        }
      }
      return cur
    }
    throw new Error(`算术表达式无法解析: '${tail.substring(0, 20)}'`)
  }

  private readVarInt(name: string): number {
    const raw = this.state.getVar(name)
    if (raw === undefined) {
      if (this.state.options.nounset) {
        throw new Error(`${name}: 未绑定变量`)
      }
      return 0
    }
    const trimmed = raw.trim()
    if (trimmed === '') return 0
    const parsed = Number.parseInt(trimmed, 10)
    return Number.isNaN(parsed) ? 0 : parsed
  }
}

// ---- Brace Expansion & ANSI-C Decoding ----

export function decodeShellAnsiC(raw: string): string {
  let out = ''
  let i = 0
  while (i < raw.length) {
    const ch = raw.charAt(i)
    if (ch !== '\\' || i + 1 >= raw.length) {
      out += ch
      i++
      continue
    }
    const nxt = raw.charAt(i + 1)
    if (nxt === 'n') { out += '\n'; i += 2 }
    else if (nxt === 't') { out += '\t'; i += 2 }
    else if (nxt === 'r') { out += '\r'; i += 2 }
    else if (nxt === 'a') { out += '\x07'; i += 2 }
    else if (nxt === 'b') { out += '\b'; i += 2 }
    else if (nxt === 'f') { out += '\f'; i += 2 }
    else if (nxt === 'v') { out += '\v'; i += 2 }
    else if (nxt === 'e' || nxt === 'E') { out += '\x1B'; i += 2 }
    else if (nxt === '\\' || nxt === '\'' || nxt === '"') { out += nxt; i += 2 }
    else if (nxt === 'x' && i + 2 < raw.length) {
      const hex = /^[0-9a-fA-F]{1,2}/.exec(raw.substring(i + 2))
      if (hex !== null) {
        out += String.fromCharCode(Number.parseInt(hex[0], 16))
        i += 2 + hex[0].length
      } else {
        out += '\\x'; i += 2
      }
    } else if (nxt === 'u' && i + 2 < raw.length) {
      const hex = /^[0-9a-fA-F]{1,4}/.exec(raw.substring(i + 2))
      if (hex !== null) {
        out += String.fromCharCode(Number.parseInt(hex[0], 16))
        i += 2 + hex[0].length
      } else {
        out += '\\u'; i += 2
      }
    } else if (/^[0-7]$/.test(nxt)) {
      const oct = /^[0-7]{1,3}/.exec(raw.substring(i + 1))!
      out += String.fromCharCode(Number.parseInt(oct[0], 8))
      i += 1 + oct[0].length
    } else {
      out += `\\${nxt}`
      i += 2
    }
  }
  return out
}

function expandBracesRawWord(raw: string): string[] {
  // Find first top-level unquoted `{...}` that is NOT `${...}`
  let i = 0
  const n = raw.length
  while (i < n) {
    const ch = raw.charAt(i)
    if (ch === '\\' && i + 1 < n) {
      i += 2
      continue
    }
    if (ch === '\'' || ch === '"' || ch === '`') {
      i = skipBalancedConstruct(raw, i)
      continue
    }
    if (ch === '$' && i + 1 < n && (raw.charAt(i + 1) === '{' || raw.charAt(i + 1) === '(' || raw.charAt(i + 1) === '\'')) {
      i = skipBalancedConstruct(raw, i)
      continue
    }
    if (ch === '{') {
      // Scan matching `}` tracking top-level commas
      let depth = 1
      let p = i + 1
      const commaPositions: number[] = []
      while (p < n && depth > 0) {
        const c = raw.charAt(p)
        if (c === '\\' && p + 1 < n) { p += 2; continue }
        if (c === '\'' || c === '"' || c === '`') { p = skipBalancedConstruct(raw, p); continue }
        if (c === '$' && p + 1 < n && (raw.charAt(p + 1) === '{' || raw.charAt(p + 1) === '(' || raw.charAt(p + 1) === '\'')) {
          p = skipBalancedConstruct(raw, p); continue
        }
        if (c === '{') depth++
        else if (c === '}') {
          depth--
          if (depth === 0) break
        } else if (c === ',' && depth === 1) {
          commaPositions.push(p)
        }
        p++
      }
      if (depth === 0 && p < n) {
        const prefix = raw.substring(0, i)
        const inner = raw.substring(i + 1, p)
        const suffix = raw.substring(p + 1)
        if (commaPositions.length > 0) {
          const items: string[] = []
          let prev = i + 1
          for (let k = 0; k < commaPositions.length; k++) {
            items.push(raw.substring(prev, commaPositions[k]))
            prev = commaPositions[k] + 1
          }
          items.push(raw.substring(prev, p))
          const results: string[] = []
          for (let k = 0; k < items.length; k++) {
            const subExpanded = expandBracesRawWord(`${prefix}${items[k]}${suffix}`)
            for (let s = 0; s < subExpanded.length; s++) {
              results.push(subExpanded[s])
            }
          }
          return results
        }
        // Sequence `{start..end[..step]}`
        const seqMatch = /^(-?[0-9]+)\.\.(-?[0-9]+)(?:\.\.(-?[0-9]+))?$/.exec(inner)
        if (seqMatch !== null) {
          const aStr = seqMatch[1]
          const bStr = seqMatch[2]
          const a = Number.parseInt(aStr, 10)
          const b = Number.parseInt(bStr, 10)
          let step = seqMatch[3] !== undefined ? Math.abs(Number.parseInt(seqMatch[3], 10)) : 1
          if (step === 0) step = 1
          const padLen = ((aStr.replace('-', '').startsWith('0') && aStr.replace('-', '').length > 1) ||
            (bStr.replace('-', '').startsWith('0') && bStr.replace('-', '').length > 1))
            ? Math.max(aStr.length, bStr.length) : 0
          const count = Math.floor(Math.abs(b - a) / step) + 1
          if (count <= 2000) {
            const results: string[] = []
            const dir = a <= b ? 1 : -1
            for (let k = 0; k < count; k++) {
              const v = a + dir * k * step
              let formatted = `${v}`
              if (padLen > 0) {
                formatted = v < 0
                  ? `-${Math.abs(v).toString().padStart(padLen - 1, '0')}`
                  : v.toString().padStart(padLen, '0')
              }
              const sub = expandBracesRawWord(`${prefix}${formatted}${suffix}`)
              for (let s = 0; s < sub.length; s++) results.push(sub[s])
            }
            return results
          }
        }
        const alphaMatch = /^([a-zA-Z])\.\.([a-zA-Z])(?:\.\.(-?[0-9]+))?$/.exec(inner)
        if (alphaMatch !== null) {
          const aCode = alphaMatch[1].charCodeAt(0)
          const bCode = alphaMatch[2].charCodeAt(0)
          let step = alphaMatch[3] !== undefined ? Math.abs(Number.parseInt(alphaMatch[3], 10)) : 1
          if (step === 0) step = 1
          const dir = aCode <= bCode ? 1 : -1
          const results: string[] = []
          for (let code = aCode; dir > 0 ? code <= bCode : code >= bCode; code += dir * step) {
            const sub = expandBracesRawWord(`${prefix}${String.fromCharCode(code)}${suffix}`)
            for (let s = 0; s < sub.length; s++) results.push(sub[s])
          }
          return results
        }
      }
    }
    i++
  }
  return [raw]
}

// ---- Expanded Word Piece Model (Tracks Quoted vs Unquoted for IFS Splitting & Globbing) ----

class ExpandedSegment {
  text: string = ''
  quoted: boolean = false

  constructor(text: string, quoted: boolean) {
    this.text = text
    this.quoted = quoted
  }
}

class ExpandedCompositeWord {
  segments: ExpandedSegment[] = []

  hasAnyQuoted(): boolean {
    for (let i = 0; i < this.segments.length; i++) {
      if (this.segments[i].quoted) return true
    }
    return false
  }

  hasUnquotedGlob(): boolean {
    for (let i = 0; i < this.segments.length; i++) {
      if (!this.segments[i].quoted && /[*?\[]/.test(this.segments[i].text)) {
        return true
      }
    }
    return false
  }

  toPlainString(): string {
    let s = ''
    for (let i = 0; i < this.segments.length; i++) s += this.segments[i].text
    return s
  }

  toGlobPatternString(): string {
    let s = ''
    for (let i = 0; i < this.segments.length; i++) {
      const seg = this.segments[i]
      if (seg.quoted) {
        s += seg.text.replace(/([*?\[\\])/g, '\\$1')
      } else {
        s += seg.text
      }
    }
    return s
  }
}

// ---- Main POSIX Shell Engine ----

export class PosixShellEngine {
  async executeScript(
    script: string,
    state: PosixShellState,
    initialStdin: string = ''
  ): Promise<ShellCommandOutput> {
    let mainOut = new ShellCommandOutput(0, '', '')
    try {
      const tokens = tokenizeShellScript(script)
      const parser = new ShellParser(tokens, state.aliases)
      const ast = parser.parseProgram()
      mainOut = await this.evalNode(ast, state, initialStdin)
    } catch (err) {
      if (err instanceof ShellControlSignal) {
        if (err.signalKind === 'exit' || err.signalKind === 'return') {
          state.lastExitCode = err.code
          mainOut = new ShellCommandOutput(err.code, err.stdout, err.stderr)
        } else {
          state.lastExitCode = 1
          mainOut = new ShellCommandOutput(1, err.stdout, `${err.stderr}bash: ${err.signalKind}: 只能在循环内部使用\n`)
        }
      } else {
        const code = state.lastExitCode !== 0 ? state.lastExitCode : 2
        state.lastExitCode = code
        const msg = err instanceof Error ? err.message : `${err}`
        mainOut = new ShellCommandOutput(code, '', msg.endsWith('\n') ? msg : `bash: ${msg}\n`)
      }
    }

    // Run EXIT trap at top-level shell exit if configured
    if (state.callDepth === 0 && state.traps.has('EXIT')) {
      const trapCmd = state.traps.get('EXIT') ?? ''
      state.traps.delete('EXIT')
      if (trapCmd.trim() !== '') {
        const savedCode = mainOut.exitCode
        const trapRes = await this.executeScript(trapCmd, state, '')
        mainOut.stdout += trapRes.stdout
        mainOut.stderr += trapRes.stderr
        state.lastExitCode = savedCode
        mainOut.exitCode = savedCode
      }
    }
    return mainOut
  }

  private async evalNode(
    node: ShellAstNode,
    state: PosixShellState,
    stdinData: string,
    inConditionContext: boolean = false
  ): Promise<ShellCommandOutput> {
    if (state.isCancelled()) {
      throw new Error('命令执行已取消')
    }

    switch (node.kind) {
      case 'list':
        return await this.evalList(node, state, stdinData, inConditionContext)
      case 'and_or':
        return await this.evalAndOr(node, state, stdinData, inConditionContext)
      case 'pipeline':
        return await this.evalPipeline(node, state, stdinData, inConditionContext)
      case 'simple':
        return await this.evalSimple(node, state, stdinData, inConditionContext)
      case 'subshell':
        return await this.evalWithCompoundRedirs(node, state, stdinData, async (effStdin: string): Promise<ShellCommandOutput> => {
          const sub = state.cloneForSubshell()
          try {
            const res = await this.evalNode(node.body!, sub, effStdin, inConditionContext)
            state.lastExitCode = res.exitCode
            return res
          } catch (sig) {
            if (sig instanceof ShellControlSignal && sig.signalKind === 'exit') {
              state.lastExitCode = sig.code
              return new ShellCommandOutput(sig.code, sig.stdout, sig.stderr)
            }
            throw (sig instanceof Error ? sig : new Error(`${sig}`))
          }
        })
      case 'brace_group':
        return await this.evalWithCompoundRedirs(node, state, stdinData, async (effStdin: string): Promise<ShellCommandOutput> => {
          return await this.evalNode(node.body!, state, effStdin, inConditionContext)
        })
      case 'if':
        return await this.evalWithCompoundRedirs(node, state, stdinData, async (effStdin: string): Promise<ShellCommandOutput> => {
          return await this.evalIf(node, state, effStdin, inConditionContext)
        })
      case 'for_in':
        return await this.evalWithCompoundRedirs(node, state, stdinData, async (effStdin: string): Promise<ShellCommandOutput> => {
          return await this.evalForIn(node, state, effStdin, inConditionContext)
        })
      case 'for_arith':
        return await this.evalWithCompoundRedirs(node, state, stdinData, async (effStdin: string): Promise<ShellCommandOutput> => {
          return await this.evalForArith(node, state, effStdin, inConditionContext)
        })
      case 'while':
      case 'until':
        return await this.evalWithCompoundRedirs(node, state, stdinData, async (effStdin: string): Promise<ShellCommandOutput> => {
          return await this.evalWhileUntil(node, state, effStdin, inConditionContext)
        })
      case 'case':
        return await this.evalWithCompoundRedirs(node, state, stdinData, async (effStdin: string): Promise<ShellCommandOutput> => {
          return await this.evalCase(node, state, effStdin, inConditionContext)
        })
      case 'func_def': {
        state.functions.set(node.funcName, new ShellFunctionDef(node.funcName, node.body!))
        state.lastExitCode = 0
        return new ShellCommandOutput(0, '', '')
      }
      case 'arith_cmd':
        return await this.evalWithCompoundRedirs(node, state, stdinData, async (_effStdin: string): Promise<ShellCommandOutput> => {
          const expandedExpr = await this.expandText(node.arithExpr, state, false)
          const val = new ArithParser(expandedExpr, state).evaluate()
          const code = val !== 0 ? 0 : 1
          state.lastExitCode = code
          if (code !== 0 && state.options.errexit && !inConditionContext) {
            throw new ShellControlSignal('exit', code)
          }
          return new ShellCommandOutput(code, '', '')
        })
      case 'cond_cmd':
        return await this.evalWithCompoundRedirs(node, state, stdinData, async (_effStdin: string): Promise<ShellCommandOutput> => {
          const ok = await this.evalDoubleBracketCond(node.condTokensRaw, state)
          const code = ok ? 0 : 1
          state.lastExitCode = code
          if (code !== 0 && state.options.errexit && !inConditionContext) {
            throw new ShellControlSignal('exit', code)
          }
          return new ShellCommandOutput(code, '', '')
        })
    }
  }

  private async evalList(
    node: ShellAstNode,
    state: PosixShellState,
    stdinData: string,
    inConditionContext: boolean
  ): Promise<ShellCommandOutput> {
    let out = ''
    let err = ''
    let code = 0
    for (let i = 0; i < node.items.length; i++) {
      let res: ShellCommandOutput
      try {
        res = await this.evalNode(node.items[i].node, state, stdinData, inConditionContext)
      } catch (sig) {
        if (sig instanceof ShellControlSignal) {
          sig.stdout = out + sig.stdout
          sig.stderr = err + sig.stderr
        }
        throw (sig instanceof Error ? sig : new Error(`${sig}`))
      }
      out += res.stdout
      err += res.stderr
      code = res.exitCode
      state.lastExitCode = code
      if (code !== 0 && state.options.errexit && !inConditionContext && node.items[i].node.kind !== 'and_or') {
        throw new ShellControlSignal('exit', code, 1, out, err)
      }
    }
    return new ShellCommandOutput(code, out, err)
  }

  private async evalAndOr(
    node: ShellAstNode,
    state: PosixShellState,
    stdinData: string,
    inConditionContext: boolean
  ): Promise<ShellCommandOutput> {
    const firstRes = await this.evalNode(node.first!, state, stdinData, true)
    let out = firstRes.stdout
    let err = firstRes.stderr
    let code = firstRes.exitCode
    state.lastExitCode = code

    for (let i = 0; i < node.steps.length; i++) {
      const step = node.steps[i]
      const isLast = i === node.steps.length - 1
      if (step.op === '&&' && code !== 0) {
        continue
      }
      if (step.op === '||' && code === 0) {
        continue
      }
      let r: ShellCommandOutput
      try {
        r = await this.evalNode(step.right, state, stdinData, isLast ? inConditionContext : true)
      } catch (sig) {
        if (sig instanceof ShellControlSignal) {
          sig.stdout = out + sig.stdout
          sig.stderr = err + sig.stderr
        }
        throw (sig instanceof Error ? sig : new Error(`${sig}`))
      }
      out += r.stdout
      err += r.stderr
      code = r.exitCode
      state.lastExitCode = code
    }
    if (code !== 0 && state.options.errexit && !inConditionContext) {
      throw new ShellControlSignal('exit', code, 1, out, err)
    }
    return new ShellCommandOutput(code, out, err)
  }

  private async evalPipeline(
    node: ShellAstNode,
    state: PosixShellState,
    stdinData: string,
    inConditionContext: boolean
  ): Promise<ShellCommandOutput> {
    if (node.stages.length === 1) {
      const single = await this.evalNode(node.stages[0], state, stdinData, node.negated ? true : inConditionContext)
      const finalCode = node.negated ? (single.exitCode === 0 ? 1 : 0) : single.exitCode
      state.lastExitCode = finalCode
      return new ShellCommandOutput(finalCode, single.stdout, single.stderr)
    }

    let currentInput = stdinData
    let combinedErr = ''
    const stageCodes: number[] = []

    for (let i = 0; i < node.stages.length; i++) {
      // Multi-stage pipeline stages run in subshell semantics on POSIX so `echo a | read x` or `(cd ..) | cat` isolates state
      const isLast = i === node.stages.length - 1
      const stageState = state.cloneForSubshell()
      let res: ShellCommandOutput
      try {
        res = await this.evalNode(node.stages[i], stageState, currentInput, true)
      } catch (sig) {
        if (sig instanceof ShellControlSignal && sig.signalKind === 'exit') {
          res = new ShellCommandOutput(sig.code, sig.stdout, sig.stderr)
        } else {
          throw (sig instanceof Error ? sig : new Error(`${sig}`))
        }
      }
      combinedErr += res.stderr
      stageCodes.push(res.exitCode)
      if (isLast) {
        currentInput = res.stdout
      } else {
        currentInput = res.stdout
      }
    }

    let exitCode = stageCodes[stageCodes.length - 1]
    if (state.options.pipefail) {
      for (let i = stageCodes.length - 1; i >= 0; i--) {
        if (stageCodes[i] !== 0) {
          exitCode = stageCodes[i]
          break
        }
      }
    }
    if (node.negated) {
      exitCode = exitCode === 0 ? 1 : 0
    }
    state.lastExitCode = exitCode
    if (exitCode !== 0 && state.options.errexit && !inConditionContext && !node.negated) {
      throw new ShellControlSignal('exit', exitCode, 1, currentInput, combinedErr)
    }
    return new ShellCommandOutput(exitCode, currentInput, combinedErr)
  }

  private async evalIf(
    node: ShellAstNode,
    state: PosixShellState,
    stdinData: string,
    inConditionContext: boolean
  ): Promise<ShellCommandOutput> {
    let out = ''
    let err = ''
    const condRes = await this.evalNode(node.cond!, state, stdinData, true)
    out += condRes.stdout
    err += condRes.stderr
    if (condRes.exitCode === 0) {
      const bodyRes = await this.evalNode(node.thenBody!, state, stdinData, inConditionContext)
      return new ShellCommandOutput(bodyRes.exitCode, out + bodyRes.stdout, err + bodyRes.stderr)
    }
    for (let i = 0; i < node.elifBranches.length; i++) {
      const br = node.elifBranches[i]
      const eCond = await this.evalNode(br.cond, state, stdinData, true)
      out += eCond.stdout
      err += eCond.stderr
      if (eCond.exitCode === 0) {
        const bRes = await this.evalNode(br.body, state, stdinData, inConditionContext)
        return new ShellCommandOutput(bRes.exitCode, out + bRes.stdout, err + bRes.stderr)
      }
    }
    if (node.elseBody !== null) {
      const elseRes = await this.evalNode(node.elseBody, state, stdinData, inConditionContext)
      return new ShellCommandOutput(elseRes.exitCode, out + elseRes.stdout, err + elseRes.stderr)
    }
    state.lastExitCode = 0
    return new ShellCommandOutput(0, out, err)
  }

  private async evalForIn(
    node: ShellAstNode,
    state: PosixShellState,
    stdinData: string,
    inConditionContext: boolean
  ): Promise<ShellCommandOutput> {
    const items = node.inWordsRaw === null
      ? state.positional.slice()
      : await this.expandWordList(node.inWordsRaw, state)

    let out = ''
    let err = ''
    let code = 0
    state.loopDepth++
    try {
      for (let i = 0; i < items.length; i++) {
        if (i >= MAX_LOOP_ITERATIONS) {
          throw new Error(`循环超过安全上限 (${MAX_LOOP_ITERATIONS} 次)`)
        }
        state.setVar(node.loopVar, items[i])
        try {
          const r = await this.evalNode(node.body!, state, stdinData, inConditionContext)
          out += r.stdout
          err += r.stderr
          code = r.exitCode
        } catch (sig) {
          if (sig instanceof ShellControlSignal) {
            if (sig.signalKind === 'break') {
              if (sig.levels > 1) {
                sig.levels--
                throw sig
              }
              break
            }
            if (sig.signalKind === 'continue') {
              if (sig.levels > 1) {
                sig.levels--
                throw sig
              }
              continue
            }
          }
          throw (sig instanceof Error ? sig : new Error(`${sig}`))
        }
      }
    } finally {
      state.loopDepth--
    }
    state.lastExitCode = code
    return new ShellCommandOutput(code, out, err)
  }

  private async evalForArith(
    node: ShellAstNode,
    state: PosixShellState,
    stdinData: string,
    inConditionContext: boolean
  ): Promise<ShellCommandOutput> {
    let out = ''
    let err = ''
    let code = 0
    if (node.arithInit !== '') {
      const initExpr = await this.expandText(node.arithInit, state, false)
      new ArithParser(initExpr, state).evaluate()
    }
    state.loopDepth++
    let iter = 0
    try {
      while (true) {
        if (iter++ >= MAX_LOOP_ITERATIONS) {
          throw new Error(`for 循环超过安全上限 (${MAX_LOOP_ITERATIONS} 次)`)
        }
        if (node.arithCond !== '') {
          const condExpr = await this.expandText(node.arithCond, state, false)
          const condVal = new ArithParser(condExpr, state).evaluate()
          if (condVal === 0) break
        }
        let broke = false
        try {
          const r = await this.evalNode(node.body!, state, stdinData, inConditionContext)
          out += r.stdout
          err += r.stderr
          code = r.exitCode
        } catch (sig) {
          if (sig instanceof ShellControlSignal) {
            if (sig.signalKind === 'break') {
              if (sig.levels > 1) {
                sig.levels--
                throw sig
              }
              broke = true
            } else if (sig.signalKind === 'continue') {
              if (sig.levels > 1) {
                sig.levels--
                throw sig
              }
            } else {
              throw sig
            }
          } else {
            throw (sig instanceof Error ? sig : new Error(`${sig}`))
          }
        }
        if (broke) break
        if (node.arithStep !== '') {
          const stepExpr = await this.expandText(node.arithStep, state, false)
          new ArithParser(stepExpr, state).evaluate()
        }
      }
    } finally {
      state.loopDepth--
    }
    state.lastExitCode = code
    return new ShellCommandOutput(code, out, err)
  }

  private async evalWhileUntil(
    node: ShellAstNode,
    state: PosixShellState,
    stdinData: string,
    inConditionContext: boolean
  ): Promise<ShellCommandOutput> {
    let out = ''
    let err = ''
    let code = 0
    // Maintain a shared stream cursor so `while read -r line; do ...; done < file.txt` consumes successive lines!
    const streamBuffer = new MutableStreamBox(stdinData)
    state.loopDepth++
    let iter = 0
    try {
      while (true) {
        if (iter++ >= MAX_LOOP_ITERATIONS) {
          throw new Error(`${node.kind} 循环超过安全上限 (${MAX_LOOP_ITERATIONS} 次)`)
        }
        const condRes = await this.evalNodeWithMutableStdin(node.cond!, state, streamBuffer, true)
        out += condRes.stdout
        err += condRes.stderr
        const shouldRun = node.kind === 'until' ? (condRes.exitCode !== 0) : (condRes.exitCode === 0)
        if (!shouldRun) break

        try {
          const bodyRes = await this.evalNodeWithMutableStdin(node.body!, state, streamBuffer, inConditionContext)
          out += bodyRes.stdout
          err += bodyRes.stderr
          code = bodyRes.exitCode
        } catch (sig) {
          if (sig instanceof ShellControlSignal) {
            if (sig.signalKind === 'break') {
              if (sig.levels > 1) {
                sig.levels--
                throw sig
              }
              break
            }
            if (sig.signalKind === 'continue') {
              if (sig.levels > 1) {
                sig.levels--
                throw sig
              }
              continue
            }
          }
          throw (sig instanceof Error ? sig : new Error(`${sig}`))
        }
      }
    } finally {
      state.loopDepth--
    }
    state.lastExitCode = code
    return new ShellCommandOutput(code, out, err)
  }

  private async evalNodeWithMutableStdin(
    node: ShellAstNode,
    state: PosixShellState,
    streamBuffer: MutableStreamBox,
    inConditionContext: boolean
  ): Promise<ShellCommandOutput> {
    // Special fast path when condition/body is a simple `read ...` command consuming lines from redirected loop stdin!
    if (node.kind === 'list' && node.items.length === 1 && !node.items[0].background) {
      return await this.evalNodeWithMutableStdin(node.items[0].node, state, streamBuffer, inConditionContext)
    }
    if (node.kind === 'simple' && node.redirs.length === 0 && node.wordsRaw.length > 0 && node.wordsRaw[0] === 'read') {
      const tempOverrides = new Map<string, string>()
      for (let i = 0; i < node.assignments.length; i++) {
        const a = node.assignments[i]
        if (!a.isArray) {
          const val = await this.expandAssignmentValue(a.valueRaw, state)
          tempOverrides.set(a.name, a.append ? `${state.getVar(a.name) ?? ''}${val}` : val)
        }
      }
      const argv = await this.expandWordList(node.wordsRaw, state)
      return this.builtinReadFromMutableStream(argv.slice(1), state, streamBuffer, tempOverrides)
    }
    return await this.evalNode(node, state, streamBuffer.data, inConditionContext)
  }

  private async evalCase(
    node: ShellAstNode,
    state: PosixShellState,
    stdinData: string,
    inConditionContext: boolean
  ): Promise<ShellCommandOutput> {
    const subject = await this.expandSingleScalar(node.caseWordRaw, state)
    let out = ''
    let err = ''
    let code = 0
    let forceMatchNext = false

    for (let i = 0; i < node.caseArms.length; i++) {
      const arm = node.caseArms[i]
      let matched = forceMatchNext
      forceMatchNext = false
      if (!matched) {
        for (let p = 0; p < arm.patternsRaw.length; p++) {
          const patComp = await this.expandToCompositeWords(arm.patternsRaw[p], state)
          const patStr = patComp.length > 0 ? patComp[0].toGlobPatternString() : ''
          if (patStr === '*' || globPatternToRegExp(patStr).test(subject)) {
            matched = true
            break
          }
        }
      }
      if (matched) {
        if (arm.body !== null) {
          const r = await this.evalNode(arm.body, state, stdinData, inConditionContext)
          out += r.stdout
          err += r.stderr
          code = r.exitCode
        }
        if (arm.fallthroughKind === ';;') {
          break
        }
        if (arm.fallthroughKind === ';&') {
          forceMatchNext = true
        }
      }
    }
    state.lastExitCode = code
    return new ShellCommandOutput(code, out, err)
  }

  private async evalWithCompoundRedirs(
    node: ShellAstNode,
    state: PosixShellState,
    stdinData: string,
    runner: (effectiveStdin: string) => Promise<ShellCommandOutput>
  ): Promise<ShellCommandOutput> {
    if (node.redirs.length === 0) {
      return await runner(stdinData)
    }
    const prep = await this.prepareInputRedirs(node.redirs, state, stdinData)
    if (prep.error !== '') {
      state.lastExitCode = 1
      return new ShellCommandOutput(1, '', prep.error)
    }
    const rawRes = await runner(prep.stdin)
    return await this.applyOutputRedirs(node.redirs, rawRes, state)
  }

  private async prepareInputRedirs(
    redirs: RedirNode[],
    state: PosixShellState,
    defaultStdin: string
  ): Promise<PreparedRedirInput> {
    const res = new PreparedRedirInput()
    res.stdin = defaultStdin
    for (let i = 0; i < redirs.length; i++) {
      const r = redirs[i]
      if (r.op === '<') {
        const target = await this.expandSingleScalar(r.targetRaw, state)
        try {
          res.stdin = state.vfs.tryReadText(target, state.cwd) ?? ''
        } catch (e) {
          res.error = `bash: ${target}: ${e instanceof Error ? e.message : `${e}`}\n`
          return res
        }
      } else if (r.op === '<<' || r.op === '<<-') {
        res.stdin = r.heredocQuoted ? r.targetRaw : await this.expandText(r.targetRaw, state, false)
      } else if (r.op === '<<<') {
        const str = await this.expandSingleScalar(r.targetRaw, state)
        res.stdin = `${str}\n`
      }
    }
    return res
  }

  private async applyOutputRedirs(
    redirs: RedirNode[],
    raw: ShellCommandOutput,
    state: PosixShellState
  ): Promise<ShellCommandOutput> {
    let fd1Target = '@stdout'
    let fd1Append = false
    let fd2Target = '@stderr'
    let fd2Append = false

    try {
      for (let i = 0; i < redirs.length; i++) {
        const r = redirs[i]
        if (r.op === '2>&1') {
          fd2Target = fd1Target
          fd2Append = fd1Append
        } else if (r.op === '1>&2') {
          fd1Target = fd2Target
          fd1Append = fd2Append
        } else if (r.op === '>' || r.op === '>|' || r.op === '>>') {
          const target = await this.expandSingleScalar(r.targetRaw, state)
          if (fd1Target !== '@stdout' && fd1Target !== '@stderr' && fd1Target !== target && !fd1Append) {
            state.vfs.writeText(fd1Target, state.cwd, '', false)
          }
          fd1Target = target
          fd1Append = r.op === '>>'
        } else if (r.op === '2>' || r.op === '2>>') {
          const target = await this.expandSingleScalar(r.targetRaw, state)
          if (fd2Target !== '@stdout' && fd2Target !== '@stderr' && fd2Target !== target && !fd2Append) {
            state.vfs.writeText(fd2Target, state.cwd, '', false)
          }
          fd2Target = target
          fd2Append = r.op === '2>>'
        } else if (r.op === '&>' || r.op === '&>>') {
          const target = await this.expandSingleScalar(r.targetRaw, state)
          const isAppend = r.op === '&>>'
          if (fd1Target !== '@stdout' && fd1Target !== '@stderr' && fd1Target !== target && !fd1Append) {
            state.vfs.writeText(fd1Target, state.cwd, '', false)
          }
          if (fd2Target !== '@stdout' && fd2Target !== '@stderr' && fd2Target !== target && !fd2Append) {
            state.vfs.writeText(fd2Target, state.cwd, '', false)
          }
          fd1Target = target
          fd1Append = isAppend
          fd2Target = target
          fd2Append = true
        }
      }

      let finalOut = ''
      let finalErr = ''

      if (fd1Target === '@stdout') {
        finalOut += raw.stdout
      } else if (fd1Target === '@stderr') {
        finalErr += raw.stdout
      } else if (!fd1Append || raw.stdout !== '') {
        state.vfs.writeText(fd1Target, state.cwd, raw.stdout, fd1Append)
      }

      if (fd2Target === '@stdout') {
        finalOut += raw.stderr
      } else if (fd2Target === '@stderr') {
        finalErr += raw.stderr
      } else {
        const appendErr = fd2Append || fd2Target === fd1Target
        if (!appendErr || raw.stderr !== '') {
          state.vfs.writeText(fd2Target, state.cwd, raw.stderr, appendErr)
        }
      }

      return new ShellCommandOutput(raw.exitCode, finalOut, finalErr)
    } catch (e) {
      return new ShellCommandOutput(1, raw.stdout, `${raw.stderr}bash: ${e instanceof Error ? e.message : `${e}`}\n`)
    }
  }

  private async evalSimple(
    node: ShellAstNode,
    state: PosixShellState,
    stdinData: string,
    inConditionContext: boolean
  ): Promise<ShellCommandOutput> {
    const prep = await this.prepareInputRedirs(node.redirs, state, stdinData)
    if (prep.error !== '') {
      state.lastExitCode = 1
      return new ShellCommandOutput(1, '', prep.error)
    }

    const argv = await this.expandWordList(node.wordsRaw, state)

    // Pure variable assignments with no command
    if (argv.length === 0) {
      for (let i = 0; i < node.assignments.length; i++) {
        const a = node.assignments[i]
        if (a.isArray) {
          const vals = await this.expandWordList(a.arrayWordsRaw, state)
          if (a.append) {
            const existing = state.arrays.get(a.name) ?? []
            state.arrays.set(a.name, existing.concat(vals))
          } else {
            state.arrays.set(a.name, vals)
          }
        } else {
          const val = await this.expandAssignmentValue(a.valueRaw, state)
          if (a.append) {
            const prev = state.getVar(a.name) ?? ''
            state.setVar(a.name, prev + val)
          } else {
            state.setVar(a.name, val)
          }
        }
      }
      const emptyRes = await this.applyOutputRedirs(node.redirs, new ShellCommandOutput(state.lastExitCode, '', ''), state)
      return emptyRes
    }

    // Temporary command-scoped environment overrides (`FOO=bar python3 app.py`)
    const tempOverrides = new Map<string, string>()
    for (let i = 0; i < node.assignments.length; i++) {
      const a = node.assignments[i]
      if (!a.isArray) {
        const val = await this.expandAssignmentValue(a.valueRaw, state)
        tempOverrides.set(a.name, a.append ? `${state.getVar(a.name) ?? ''}${val}` : val)
      }
    }

    let tracePrefix = ''
    if (state.options.xtrace) {
      tracePrefix = `+ ${argv.join(' ')}\n`
    }

    const rawOut = await this.invokeCommand(argv, prep.stdin, state, tempOverrides)
    if (tracePrefix !== '') {
      rawOut.stderr = tracePrefix + rawOut.stderr
    }
    const finalOut = await this.applyOutputRedirs(node.redirs, rawOut, state)
    state.lastExitCode = finalOut.exitCode

    if (finalOut.exitCode !== 0 && state.options.errexit && !inConditionContext) {
      throw new ShellControlSignal('exit', finalOut.exitCode)
    }
    return finalOut
  }

  private async invokeCommand(
    argv: string[],
    stdinData: string,
    state: PosixShellState,
    tempOverrides: Map<string, string>,
    bypassFunctions: boolean = false
  ): Promise<ShellCommandOutput> {
    const cmd = argv[0]
    const args = argv.slice(1)

    // 1. User-defined shell function
    if (!bypassFunctions && state.functions.has(cmd)) {
      if (state.callDepth >= MAX_CALL_DEPTH) {
        return new ShellCommandOutput(1, '', `bash: ${cmd}: 函数调用递归深度超过上限 (${MAX_CALL_DEPTH})\n`)
      }
      const fn = state.functions.get(cmd)!
      const savedPos = state.positional
      const savedVars = new Map<string, string | null>()
      tempOverrides.forEach((val: string, key: string) => {
        savedVars.set(key, state.vars.has(key) ? (state.vars.get(key) ?? '') : null)
        state.vars.set(key, val)
      })
      state.positional = args
      state.localFrames.push(new Map<string, string | null>())
      state.callDepth++
      try {
        return await this.evalNode(fn.body, state, stdinData, false)
      } catch (sig) {
        if (sig instanceof ShellControlSignal && sig.signalKind === 'return') {
          return new ShellCommandOutput(sig.code, sig.stdout, sig.stderr)
        }
        throw (sig instanceof Error ? sig : new Error(`${sig}`))
      } finally {
        state.callDepth--
        const localFrame = state.localFrames.pop()!
        localFrame.forEach((prevVal: string | null, key: string) => {
          if (prevVal === null) state.vars.delete(key)
          else state.vars.set(key, prevVal)
        })
        savedVars.forEach((prevVal: string | null, key: string) => {
          if (prevVal === null) state.vars.delete(key)
          else state.vars.set(key, prevVal)
        })
        state.positional = savedPos
      }
    }

    // 2. Shell builtins that mutate or inspect shell state
    const builtinOut = await this.tryRunShellBuiltin(cmd, args, stdinData, state, tempOverrides)
    if (builtinOut !== null) {
      return builtinOut
    }

    // 3. Direct path execution (`/bin/ls`, `/usr/bin/env`, `./build.sh`, `./script.py`, `/tmp/test.js`)
    if (cmd.includes('/')) {
      return await this.executePathCommand(cmd, args, stdinData, state, tempOverrides)
    }

    // 4. External / Virtual CLI command dispatcher
    return await state.dispatcher(argv, stdinData, state, state.buildExportedEnv(tempOverrides))
  }

  private async executePathCommand(
    cmdPath: string,
    args: string[],
    stdinData: string,
    state: PosixShellState,
    tempOverrides: Map<string, string>
  ): Promise<ShellCommandOutput> {
    let resolvedSpace = ''
    let resolvedRel = ''
    try {
      const res = state.vfs.resolve(cmdPath, state.cwd)
      resolvedSpace = res.space
      resolvedRel = res.relativePath
    } catch (e) {
      return new ShellCommandOutput(126, '', `bash: ${cmdPath}: ${e instanceof Error ? e.message : `${e}`}\n`)
    }

    if (resolvedSpace === 'bin' && resolvedRel !== '') {
      return await this.invokeCommand([resolvedRel].concat(args), stdinData, state, tempOverrides, true)
    }

    const st = state.vfs.stat(cmdPath, state.cwd)
    if (st === null) {
      return new ShellCommandOutput(127, '', `bash: ${cmdPath}: 没有那个文件或目录\n`)
    }
    if (st.isDirectory) {
      return new ShellCommandOutput(126, '', `bash: ${cmdPath}: 是一个目录\n`)
    }

    // Enforce explicit chmod -x if user set custom mode without execute bit
    if (state.vfs.fileModes.has(st.virtualPath) && (st.mode & 0o111) === 0) {
      return new ShellCommandOutput(126, '', `bash: ${cmdPath}: 权限不够 (可执行 chmod +x ${cmdPath})\n`)
    }

    const text = state.vfs.tryReadText(cmdPath, state.cwd)
    if (text === undefined) {
      return new ShellCommandOutput(126, '', `bash: ${cmdPath}: 无法执行二进制文件\n`)
    }

    // Check `#!` shebang
    const firstNewline = text.indexOf('\n')
    const firstLine = (firstNewline >= 0 ? text.substring(0, firstNewline) : text).trim()
    if (firstLine.startsWith('#!')) {
      const shebangSpec = firstLine.substring(2).trim()
      const parts = shebangSpec.split(/\s+/).filter((s: string): boolean => s !== '')
      if (parts.length > 0) {
        let interp = parts[0]
        let interpArgs = parts.slice(1)
        if ((interp === '/usr/bin/env' || interp === '/bin/env') && interpArgs.length > 0) {
          if (interpArgs[0] === '-S' && interpArgs.length > 1) {
            interp = interpArgs[1]
            interpArgs = interpArgs.slice(2)
          } else {
            interp = interpArgs[0]
            interpArgs = interpArgs.slice(1)
          }
        }
        const baseName = interp.substring(interp.lastIndexOf('/') + 1)
        return await this.invokeCommand(
          [baseName].concat(interpArgs).concat([st.virtualPath]).concat(args),
          stdinData,
          state,
          tempOverrides,
          true
        )
      }
    }

    if (cmdPath.endsWith('.py')) {
      return await this.invokeCommand(['python3', st.virtualPath].concat(args), stdinData, state, tempOverrides, true)
    }
    if (cmdPath.endsWith('.js') || cmdPath.endsWith('.mjs') || cmdPath.endsWith('.cjs')) {
      return await this.invokeCommand(['node', st.virtualPath].concat(args), stdinData, state, tempOverrides, true)
    }

    // Default: run as shell script if `+x` or `.sh`
    if ((st.mode & 0o111) !== 0 || cmdPath.endsWith('.sh') || cmdPath.endsWith('.bash')) {
      return await this.runSubshellScriptFile(st.virtualPath, text, args, stdinData, state, tempOverrides)
    }

    return new ShellCommandOutput(126, '', `bash: ${cmdPath}: 权限不够 (请先执行 chmod +x ${cmdPath})\n`)
  }

  private async runSubshellScriptFile(
    scriptPath: string,
    scriptContent: string,
    args: string[],
    stdinData: string,
    parentState: PosixShellState,
    tempOverrides: Map<string, string>,
    extraFlags: string[] = []
  ): Promise<ShellCommandOutput> {
    if (parentState.callDepth >= MAX_CALL_DEPTH) {
      return new ShellCommandOutput(1, '', `bash: 脚本嵌套层级超过上限 (${MAX_CALL_DEPTH})\n`)
    }
    const sub = new PosixShellState(parentState.vfs, parentState.dispatcher, parentState.isCancelled)
    sub.cwd = parentState.cwd
    sub.oldPwd = parentState.oldPwd
    const env = parentState.buildExportedEnv(tempOverrides)
    env.forEach((val: string, key: string) => sub.setExportedVar(key, val))
    sub.scriptName = scriptPath
    sub.positional = args
    sub.callDepth = parentState.callDepth + 1
    for (let i = 0; i < extraFlags.length; i++) {
      this.applySetFlag(extraFlags[i], sub)
    }
    return await this.executeScript(scriptContent, sub, stdinData)
  }

  private applySetFlag(flag: string, state: PosixShellState): void {
    if (flag === '-e') state.options.errexit = true
    else if (flag === '+e') state.options.errexit = false
    else if (flag === '-u') state.options.nounset = true
    else if (flag === '+u') state.options.nounset = false
    else if (flag === '-x') state.options.xtrace = true
    else if (flag === '+x') state.options.xtrace = false
    else if (flag === 'pipefail') state.options.pipefail = true
    else if (flag === '+pipefail') state.options.pipefail = false
  }

  private async tryRunShellBuiltin(
    cmd: string,
    args: string[],
    stdinData: string,
    state: PosixShellState,
    tempOverrides: Map<string, string>
  ): Promise<ShellCommandOutput | null> {
    switch (cmd) {
      case ':':
      case 'true':
        return new ShellCommandOutput(0, '', '')
      case 'false':
        return new ShellCommandOutput(1, '', '')
      case 'sh':
      case 'bash':
        return await this.builtinBash(cmd, args, stdinData, state, tempOverrides)
      case '.':
      case 'source':
        return await this.builtinSource(args, stdinData, state)
      case 'eval': {
        if (args.length === 0) return new ShellCommandOutput(0, '', '')
        return await this.executeScript(args.join(' '), state, stdinData)
      }
      case 'exec': {
        if (args.length === 0) return new ShellCommandOutput(0, '', '')
        const r = await this.invokeCommand(args, stdinData, state, tempOverrides)
        throw new ShellControlSignal('exit', r.exitCode)
      }
      case 'command': {
        if (args.length === 0) return new ShellCommandOutput(0, '', '')
        if (args[0] === '-v' || args[0] === '-V') {
          return this.builtinType(['-p'].concat(args.slice(1)), state, args[0] === '-V')
        }
        const start = args[0] === '-p' ? 1 : 0
        if (start >= args.length) return new ShellCommandOutput(0, '', '')
        return await this.invokeCommand(args.slice(start), stdinData, state, tempOverrides, true)
      }
      case 'builtin': {
        if (args.length === 0) return new ShellCommandOutput(0, '', '')
        const res = await this.tryRunShellBuiltin(args[0], args.slice(1), stdinData, state, tempOverrides)
        if (res === null) {
          return new ShellCommandOutput(1, '', `bash: builtin: ${args[0]}: 不是 Shell 内置命令\n`)
        }
        return res
      }
      case 'type':
        return this.builtinType(args, state, false)
      case 'cd':
        return this.builtinCd(args, state)
      case 'pushd':
        return this.builtinPushd(args, state)
      case 'popd':
        return this.builtinPopd(state)
      case 'dirs': {
        const stack = [state.cwd].concat(state.dirStack)
        return new ShellCommandOutput(0, `${stack.join(' ')}\n`, '')
      }
      case 'pwd':
        return new ShellCommandOutput(0, `${state.cwd}\n`, '')
      case 'export':
        return this.builtinExport(args, state)
      case 'local':
      case 'declare':
      case 'typeset':
        return this.builtinDeclareLocal(cmd === 'local', args, state)
      case 'readonly':
        return this.builtinReadonly(args, state)
      case 'unset':
        return this.builtinUnset(args, state)
      case 'set':
        return this.builtinSet(args, state)
      case 'shift': {
        const n = args.length > 0 ? Number.parseInt(args[0], 10) : 1
        if (Number.isNaN(n) || n < 0 || n > state.positional.length) {
          return new ShellCommandOutput(1, '', 'bash: shift: 参数越界\n')
        }
        state.positional = state.positional.slice(n)
        return new ShellCommandOutput(0, '', '')
      }
      case 'alias':
        return this.builtinAlias(args, state)
      case 'unalias': {
        if (args.includes('-a')) {
          state.aliases.clear()
          return new ShellCommandOutput(0, '', '')
        }
        for (let i = 0; i < args.length; i++) state.aliases.delete(args[i])
        return new ShellCommandOutput(0, '', '')
      }
      case 'read': {
        const buf = new MutableStreamBox(stdinData)
        return this.builtinReadFromMutableStream(args, state, buf, tempOverrides)
      }
      case 'let': {
        if (args.length === 0) {
          return new ShellCommandOutput(1, '', 'bash: let: 需要算术表达式\n')
        }
        let lastVal = 0
        for (let i = 0; i < args.length; i++) {
          lastVal = new ArithParser(args[i], state).evaluate()
        }
        return new ShellCommandOutput(lastVal !== 0 ? 0 : 1, '', '')
      }
      case 'test':
      case '[':
        return this.builtinTest(cmd, args, state)
      case 'return': {
        const code = args.length > 0 ? (Number.parseInt(args[0], 10) || 0) : state.lastExitCode
        throw new ShellControlSignal('return', code & 0xFF)
      }
      case 'break': {
        const lv = args.length > 0 ? Math.max(1, Number.parseInt(args[0], 10) || 1) : 1
        if (state.loopDepth <= 0) {
          return new ShellCommandOutput(0, '', 'bash: break: 仅在 for/while/until 循环中有效\n')
        }
        throw new ShellControlSignal('break', 0, lv)
      }
      case 'continue': {
        const lv = args.length > 0 ? Math.max(1, Number.parseInt(args[0], 10) || 1) : 1
        if (state.loopDepth <= 0) {
          return new ShellCommandOutput(0, '', 'bash: continue: 仅在 for/while/until 循环中有效\n')
        }
        throw new ShellControlSignal('continue', 0, lv)
      }
      case 'exit': {
        const code = args.length > 0 ? (Number.parseInt(args[0], 10) || 0) : state.lastExitCode
        throw new ShellControlSignal('exit', ((code % 256) + 256) % 256)
      }
      case 'trap': {
        if (args.length === 0 || args[0] === '-p') {
          const lines: string[] = []
          state.traps.forEach((action: string, sig: string) => {
            lines.push(`trap -- '${action}' ${sig}`)
          })
          return new ShellCommandOutput(0, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
        }
        if (args.length >= 2) {
          const action = args[0]
          for (let i = 1; i < args.length; i++) {
            const sig = args[i].toUpperCase().replace(/^SIG/, '')
            if (action === '-') state.traps.delete(sig)
            else state.traps.set(sig, action)
          }
        }
        return new ShellCommandOutput(0, '', '')
      }
      case 'history': {
        if (args.includes('-c')) {
          state.history = []
          return new ShellCommandOutput(0, '', '')
        }
        const lines: string[] = []
        for (let i = 0; i < state.history.length; i++) {
          lines.push(`${(i + 1).toString().padStart(5, ' ')}  ${state.history[i]}`)
        }
        return new ShellCommandOutput(0, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
      }
      case 'getopts':
        return this.builtinGetopts(args, state)
      case 'hash':
      case 'umask':
      case 'ulimit': {
        if (cmd === 'umask' && args.length === 0) return new ShellCommandOutput(0, '0022\n', '')
        if (cmd === 'ulimit' && args.length === 0) return new ShellCommandOutput(0, 'unlimited\n', '')
        return new ShellCommandOutput(0, '', '')
      }
      default:
        return null
    }
  }

  private async builtinBash(
    cmd: string,
    args: string[],
    stdinData: string,
    state: PosixShellState,
    tempOverrides: Map<string, string>
  ): Promise<ShellCommandOutput> {
    const flags: string[] = []
    let i = 0
    let inlineCmd: string | null = null
    let readStdin = false
    while (i < args.length) {
      const a = args[i]
      if (a === '--version') {
        return new ShellCommandOutput(0, 'GNU bash, version 5.2.0(1)-xcube (harmonyos-virtual-linux)\n', '')
      }
      if (a === '-c') {
        if (i + 1 >= args.length) {
          return new ShellCommandOutput(2, '', `${cmd}: -c: 需要命令字符串参数\n`)
        }
        inlineCmd = args[i + 1]
        i += 2
        break
      }
      if (a === '-s') {
        readStdin = true
        i++
        break
      }
      if ((a === '-o' || a === '+o') && i + 1 < args.length) {
        flags.push(a === '-o' ? args[i + 1] : `+${args[i + 1]}`)
        i += 2
        continue
      }
      if (a === '--') {
        i++
        break
      }
      if (a.startsWith('-') && a.length > 1) {
        for (let c = 1; c < a.length; c++) {
          const ch = a.charAt(c)
          if (ch === 'c') {
            if (i + 1 >= args.length) {
              return new ShellCommandOutput(2, '', `${cmd}: -c: 需要命令字符串参数\n`)
            }
            inlineCmd = args[i + 1]
            i += 2
            break
          }
          flags.push(`-${ch}`)
        }
        if (inlineCmd !== null) break
        i++
        continue
      }
      break
    }

    if (inlineCmd !== null) {
      const scriptName = i < args.length ? args[i] : cmd
      const scriptArgs = i + 1 <= args.length ? args.slice(i + 1) : []
      return await this.runSubshellScriptFile(scriptName, inlineCmd, scriptArgs, stdinData, state, tempOverrides, flags)
    }

    if (readStdin || i >= args.length) {
      if (stdinData.trim() === '') {
        return new ShellCommandOutput(0, '', '')
      }
      return await this.runSubshellScriptFile(cmd, stdinData, args.slice(i), '', state, tempOverrides, flags)
    }

    const scriptFile = args[i]
    const scriptArgs = args.slice(i + 1)
    let scriptText: string
    try {
      scriptText = state.vfs.readText(scriptFile, state.cwd)
    } catch (e) {
      return new ShellCommandOutput(127, '', `${cmd}: ${scriptFile}: ${e instanceof Error ? e.message : `${e}`}\n`)
    }
    return await this.runSubshellScriptFile(scriptFile, scriptText, scriptArgs, stdinData, state, tempOverrides, flags)
  }

  private async builtinSource(
    args: string[],
    stdinData: string,
    state: PosixShellState
  ): Promise<ShellCommandOutput> {
    if (args.length === 0) {
      return new ShellCommandOutput(2, '', 'bash: source: 需要文件名参数\n')
    }
    let scriptText: string
    try {
      scriptText = state.vfs.readText(args[0], state.cwd)
    } catch (e) {
      return new ShellCommandOutput(1, '', `bash: ${args[0]}: ${e instanceof Error ? e.message : `${e}`}\n`)
    }
    const savedPos = state.positional
    if (args.length > 1) {
      state.positional = args.slice(1)
    }
    state.callDepth++
    try {
      return await this.executeScript(scriptText, state, stdinData)
    } catch (sig) {
      if (sig instanceof ShellControlSignal && sig.signalKind === 'return') {
        return new ShellCommandOutput(sig.code, sig.stdout, sig.stderr)
      }
      throw (sig instanceof Error ? sig : new Error(`${sig}`))
    } finally {
      state.callDepth--
      if (args.length > 1) {
        state.positional = savedPos
      }
    }
  }

  private builtinType(args: string[], state: PosixShellState, verbose: boolean): ShellCommandOutput {
    let typeOnly = false
    let pathOnly = false
    const names: string[] = []
    for (let i = 0; i < args.length; i++) {
      if (args[i] === '-t') typeOnly = true
      else if (args[i] === '-p' || args[i] === '-P') pathOnly = true
      else if (!args[i].startsWith('-')) names.push(args[i])
    }
    const shellKeywords: string[] = ['if', 'then', 'elif', 'else', 'fi', 'for', 'in', 'while', 'until', 'do', 'done', 'case', 'esac', 'function', '[[', ']]', '{', '}', '!']
    const shellBuiltins: string[] = [':', 'true', 'false', 'cd', 'pwd', 'pushd', 'popd', 'dirs', 'export', 'local', 'declare', 'typeset', 'readonly', 'unset', 'set', 'shift', 'alias', 'unalias', 'read', 'let', 'test', '[', 'return', 'break', 'continue', 'exit', 'trap', 'source', '.', 'eval', 'exec', 'type', 'command', 'builtin', 'history', 'getopts', 'hash', 'umask', 'ulimit']
    const lines: string[] = []
    let code = 0
    for (let i = 0; i < names.length; i++) {
      const n = names[i]
      if (state.aliases.has(n)) {
        if (typeOnly) lines.push('alias')
        else if (pathOnly) lines.push(`alias ${n}='${state.aliases.get(n)}'`)
        else lines.push(`${n} is aliased to \`${state.aliases.get(n)}'`)
      } else if (state.functions.has(n)) {
        if (typeOnly) lines.push('function')
        else lines.push(`${n} is a function`)
      } else if (shellKeywords.includes(n)) {
        if (typeOnly) lines.push('keyword')
        else lines.push(`${n} is a shell keyword`)
      } else if (shellBuiltins.includes(n)) {
        if (typeOnly) lines.push('builtin')
        else if (pathOnly) lines.push(n)
        else lines.push(`${n} is a shell builtin`)
      } else if (SUPPORTED_VIRTUAL_BINARIES.includes(n)) {
        if (typeOnly) lines.push('file')
        else if (pathOnly && !verbose) lines.push(`/usr/bin/${n}`)
        else lines.push(`${n} is /usr/bin/${n}`)
      } else if (n.includes('/') && state.vfs.isFile(n, state.cwd)) {
        const resolved = state.vfs.resolve(n, state.cwd).virtualPath
        if (typeOnly) lines.push('file')
        else if (pathOnly) lines.push(resolved)
        else lines.push(`${n} is ${resolved}`)
      } else {
        code = 1
        if (!typeOnly && !pathOnly) {
          return new ShellCommandOutput(1, lines.length > 0 ? `${lines.join('\n')}\n` : '', `bash: type: ${n}: 未找到\n`)
        }
      }
    }
    return new ShellCommandOutput(code, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
  }

  private builtinCd(args: string[], state: PosixShellState): ShellCommandOutput {
    let targetRaw = args.length === 0 ? VIRTUAL_WORKSPACE_ROOT : args[0]
    let printNewDir = false
    if (targetRaw === '-') {
      targetRaw = state.oldPwd
      printNewDir = true
    }
    try {
      const resolved = state.vfs.resolve(targetRaw, state.cwd)
      const st = state.vfs.stat(resolved.virtualPath, state.cwd)
      if (st === null) {
        return new ShellCommandOutput(1, '', `bash: cd: ${targetRaw}: 没有那个文件或目录\n`)
      }
      if (!st.isDirectory) {
        return new ShellCommandOutput(1, '', `bash: cd: ${targetRaw}: 不是目录\n`)
      }
      state.oldPwd = state.cwd
      state.cwd = resolved.virtualPath
      state.setExportedVar('OLDPWD', state.oldPwd)
      state.setExportedVar('PWD', state.cwd)
      return new ShellCommandOutput(0, printNewDir ? `${state.cwd}\n` : '', '')
    } catch (e) {
      return new ShellCommandOutput(1, '', `bash: cd: ${targetRaw}: ${e instanceof Error ? e.message : `${e}`}\n`)
    }
  }

  private builtinPushd(args: string[], state: PosixShellState): ShellCommandOutput {
    if (args.length === 0) {
      if (state.dirStack.length === 0) {
        return new ShellCommandOutput(1, '', 'bash: pushd: 目录栈为空\n')
      }
      const top = state.dirStack[0]
      state.dirStack[0] = state.cwd
      const cdRes = this.builtinCd([top], state)
      if (cdRes.exitCode !== 0) return cdRes
    } else {
      const prev = state.cwd
      const cdRes = this.builtinCd([args[0]], state)
      if (cdRes.exitCode !== 0) return cdRes
      state.dirStack.unshift(prev)
    }
    const stack = [state.cwd].concat(state.dirStack)
    return new ShellCommandOutput(0, `${stack.join(' ')}\n`, '')
  }

  private builtinPopd(state: PosixShellState): ShellCommandOutput {
    if (state.dirStack.length === 0) {
      return new ShellCommandOutput(1, '', 'bash: popd: 目录栈为空\n')
    }
    const nextDir = state.dirStack.shift()!
    const cdRes = this.builtinCd([nextDir], state)
    if (cdRes.exitCode !== 0) return cdRes
    const stack = [state.cwd].concat(state.dirStack)
    return new ShellCommandOutput(0, `${stack.join(' ')}\n`, '')
  }

  private builtinExport(args: string[], state: PosixShellState): ShellCommandOutput {
    let unexport = false
    let printMode = args.length === 0
    const specs: string[] = []
    for (let i = 0; i < args.length; i++) {
      if (args[i] === '-p') printMode = true
      else if (args[i] === '-n') unexport = true
      else if (!args[i].startsWith('-')) specs.push(args[i])
    }
    if (printMode && specs.length === 0) {
      const lines: string[] = []
      const keys = Array.from(state.exportedKeys).sort()
      for (let i = 0; i < keys.length; i++) {
        const k = keys[i]
        const v = state.vars.get(k) ?? ''
        lines.push(`declare -x ${k}=${JSON.stringify(v)}`)
      }
      return new ShellCommandOutput(0, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
    }
    for (let i = 0; i < specs.length; i++) {
      const s = specs[i]
      const eq = s.indexOf('=')
      const name = eq >= 0 ? s.substring(0, eq) : s
      if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(name)) {
        return new ShellCommandOutput(1, '', `bash: export: '${s}': 不是有效的标识符\n`)
      }
      if (eq >= 0) {
        state.setVar(name, s.substring(eq + 1))
      } else if (!state.vars.has(name)) {
        state.setVar(name, '')
      }
      if (unexport) state.exportedKeys.delete(name)
      else state.exportedKeys.add(name)
    }
    return new ShellCommandOutput(0, '', '')
  }

  private builtinDeclareLocal(isLocal: boolean, args: string[], state: PosixShellState): ShellCommandOutput {
    let exportFlag = false
    let readonlyFlag = false
    let intFlag = false
    const specs: string[] = []
    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a.startsWith('-') && a.length > 1) {
        if (a.includes('x')) exportFlag = true
        if (a.includes('r')) readonlyFlag = true
        if (a.includes('i')) intFlag = true
      } else {
        specs.push(a)
      }
    }
    for (let i = 0; i < specs.length; i++) {
      const s = specs[i]
      const eq = s.indexOf('=')
      const name = eq >= 0 ? s.substring(0, eq) : s
      if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(name)) {
        return new ShellCommandOutput(1, '', `bash: ${isLocal ? 'local' : 'declare'}: '${s}': 无效标识符\n`)
      }
      let val: string | null = eq >= 0 ? s.substring(eq + 1) : null
      if (val !== null && intFlag) {
        val = `${new ArithParser(val, state).evaluate()}`
      }
      if (isLocal) {
        state.setLocalVar(name, val)
      } else if (val !== null) {
        state.setVar(name, val)
      } else if (!state.vars.has(name)) {
        state.setVar(name, '')
      }
      if (exportFlag) state.exportedKeys.add(name)
      if (readonlyFlag) state.readonlyKeys.add(name)
    }
    return new ShellCommandOutput(0, '', '')
  }

  private builtinReadonly(args: string[], state: PosixShellState): ShellCommandOutput {
    for (let i = 0; i < args.length; i++) {
      const s = args[i]
      if (s.startsWith('-')) continue
      const eq = s.indexOf('=')
      const name = eq >= 0 ? s.substring(0, eq) : s
      if (eq >= 0) {
        state.setVar(name, s.substring(eq + 1))
      }
      state.readonlyKeys.add(name)
    }
    return new ShellCommandOutput(0, '', '')
  }

  private builtinUnset(args: string[], state: PosixShellState): ShellCommandOutput {
    let fnOnly = false
    for (let i = 0; i < args.length; i++) {
      if (args[i] === '-f') fnOnly = true
      else if (args[i] === '-v') fnOnly = false
      else if (!args[i].startsWith('-')) {
        if (fnOnly) {
          state.functions.delete(args[i])
        } else {
          state.unsetVar(args[i])
          state.functions.delete(args[i])
        }
      }
    }
    return new ShellCommandOutput(0, '', '')
  }

  private builtinSet(args: string[], state: PosixShellState): ShellCommandOutput {
    if (args.length === 0) {
      const lines: string[] = []
      const keys = Array.from(state.vars.keys()).sort()
      for (let i = 0; i < keys.length; i++) {
        lines.push(`${keys[i]}=${state.vars.get(keys[i])}`)
      }
      return new ShellCommandOutput(0, `${lines.join('\n')}\n`, '')
    }
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '--') {
        state.positional = args.slice(i + 1)
        return new ShellCommandOutput(0, '', '')
      }
      if ((a === '-o' || a === '+o') && i + 1 < args.length) {
        this.applySetFlag(a === '-o' ? args[i + 1] : `+${args[i + 1]}`, state)
        i += 2
        continue
      }
      if ((a.startsWith('-') || a.startsWith('+')) && a.length > 1) {
        const sign = a.charAt(0)
        for (let c = 1; c < a.length; c++) {
          this.applySetFlag(`${sign}${a.charAt(c)}`, state)
        }
        i++
        continue
      }
      state.positional = args.slice(i)
      return new ShellCommandOutput(0, '', '')
    }
    return new ShellCommandOutput(0, '', '')
  }

  private builtinAlias(args: string[], state: PosixShellState): ShellCommandOutput {
    if (args.length === 0) {
      const lines: string[] = []
      state.aliases.forEach((v: string, k: string) => lines.push(`alias ${k}='${v}'`))
      lines.sort()
      return new ShellCommandOutput(0, lines.length > 0 ? `${lines.join('\n')}\n` : '', '')
    }
    const out: string[] = []
    let code = 0
    for (let i = 0; i < args.length; i++) {
      const a = args[i]
      if (a === '-p') continue
      const eq = a.indexOf('=')
      if (eq > 0) {
        state.aliases.set(a.substring(0, eq), a.substring(eq + 1))
      } else if (state.aliases.has(a)) {
        out.push(`alias ${a}='${state.aliases.get(a)}'`)
      } else {
        code = 1
      }
    }
    return new ShellCommandOutput(code, out.length > 0 ? `${out.join('\n')}\n` : '', '')
  }

  private builtinReadFromMutableStream(
    args: string[],
    state: PosixShellState,
    streamBuffer: MutableStreamBox,
    tempOverrides?: Map<string, string>
  ): ShellCommandOutput {
    let rawMode = false
    let delim = '\n'
    let arrayName = ''
    let maxChars = -1
    const names: string[] = []
    let i = 0
    while (i < args.length) {
      const a = args[i]
      if (a === '-r') { rawMode = true; i++; continue }
      if (a === '-s') { i++; continue }
      if (a === '-p' && i + 1 < args.length) { i += 2; continue }
      if (a === '-d' && i + 1 < args.length) {
        delim = args[i + 1].length > 0 ? args[i + 1].charAt(0) : '\0'
        i += 2
        continue
      }
      if (a === '-a' && i + 1 < args.length) {
        arrayName = args[i + 1]
        i += 2
        continue
      }
      if ((a === '-n' || a === '-N') && i + 1 < args.length) {
        maxChars = Number.parseInt(args[i + 1], 10)
        i += 2
        continue
      }
      if (!a.startsWith('-')) {
        names.push(a)
      }
      i++
    }
    if (names.length === 0 && arrayName === '') {
      names.push('REPLY')
    }

    const input = streamBuffer.data
    if (input === '') {
      for (let k = 0; k < names.length; k++) state.setVar(names[k], '')
      if (arrayName !== '') state.arrays.set(arrayName, [])
      return new ShellCommandOutput(1, '', '')
    }

    let line = ''
    let hitDelimiter = false
    if (maxChars > 0) {
      line = input.substring(0, maxChars)
      streamBuffer.data = input.substring(line.length)
      hitDelimiter = line.length > 0
    } else if (delim === '\0') {
      const idx = input.indexOf('\0')
      if (idx >= 0) {
        line = input.substring(0, idx)
        streamBuffer.data = input.substring(idx + 1)
        hitDelimiter = true
      } else {
        line = input
        streamBuffer.data = ''
      }
    } else {
      const idx = input.indexOf(delim)
      if (idx >= 0) {
        line = input.substring(0, idx)
        if (delim === '\n' && line.endsWith('\r')) {
          line = line.substring(0, line.length - 1)
        }
        streamBuffer.data = input.substring(idx + 1)
        hitDelimiter = true
      } else {
        line = input
        streamBuffer.data = ''
      }
    }

    if (!rawMode) {
      line = line.replace(/\\(.)/g, '$1')
    }

    const ifs = (tempOverrides !== undefined && tempOverrides.has('IFS'))
      ? tempOverrides.get('IFS')!
      : (state.vars.get('IFS') ?? ' \t\n')
    if (arrayName !== '') {
      const fields = splitStringByIfs(line, ifs, -1)
      state.arrays.set(arrayName, fields)
      return new ShellCommandOutput(hitDelimiter ? 0 : 1, '', '')
    }

    if (names.length === 1) {
      const trimmed = trimIfsWhitespace(line, ifs)
      state.setVar(names[0], names[0] === 'REPLY' && args.filter((x: string): boolean => !x.startsWith('-')).length === 0 ? line : trimmed)
    } else {
      const parts = splitStringByIfs(line, ifs, names.length)
      for (let k = 0; k < names.length; k++) {
        state.setVar(names[k], k < parts.length ? parts[k] : '')
      }
    }
    return new ShellCommandOutput(hitDelimiter ? 0 : 1, '', '')
  }

  private builtinGetopts(args: string[], state: PosixShellState): ShellCommandOutput {
    if (args.length < 2) {
      return new ShellCommandOutput(1, '', 'bash: getopts: 需要 optstring 和变量名\n')
    }
    const optstring = args[0]
    const varName = args[1]
    const argv = args.length > 2 ? args.slice(2) : state.positional
    let optind = Number.parseInt(state.getVar('OPTIND') ?? '1', 10)
    if (Number.isNaN(optind) || optind < 1) optind = 1
    const idx = optind - 1
    if (idx >= argv.length || !argv[idx].startsWith('-') || argv[idx] === '-') {
      return new ShellCommandOutput(1, '', '')
    }
    if (argv[idx] === '--') {
      state.setVar('OPTIND', `${optind + 1}`)
      return new ShellCommandOutput(1, '', '')
    }
    const optChar = argv[idx].charAt(1)
    const pos = optstring.indexOf(optChar)
    if (pos < 0) {
      state.setVar(varName, '?')
      state.setVar('OPTARG', optChar)
      state.setVar('OPTIND', `${optind + 1}`)
      return new ShellCommandOutput(0, '', '')
    }
    const needsArg = pos + 1 < optstring.length && optstring.charAt(pos + 1) === ':'
    if (needsArg) {
      if (argv[idx].length > 2) {
        state.setVar('OPTARG', argv[idx].substring(2))
        state.setVar('OPTIND', `${optind + 1}`)
      } else if (idx + 1 < argv.length) {
        state.setVar('OPTARG', argv[idx + 1])
        state.setVar('OPTIND', `${optind + 2}`)
      } else {
        state.setVar(varName, optstring.startsWith(':') ? ':' : '?')
        state.setVar('OPTIND', `${optind + 1}`)
        return new ShellCommandOutput(0, '', '')
      }
    } else {
      state.unsetVar('OPTARG')
      state.setVar('OPTIND', `${optind + 1}`)
    }
    state.setVar(varName, optChar)
    return new ShellCommandOutput(0, '', '')
  }

  private builtinTest(cmd: string, args: string[], state: PosixShellState): ShellCommandOutput {
    let tokens = args.slice()
    if (cmd === '[') {
      if (tokens.length === 0 || tokens[tokens.length - 1] !== ']') {
        return new ShellCommandOutput(2, '', 'bash: [: 缺少闭合 "]"\n')
      }
      tokens.pop()
    }
    try {
      const ok = evaluatePosixTestTokens(tokens, state, false)
      return new ShellCommandOutput(ok ? 0 : 1, '', '')
    } catch (e) {
      return new ShellCommandOutput(2, '', `bash: ${cmd}: ${e instanceof Error ? e.message : `${e}`}\n`)
    }
  }

  private async evalDoubleBracketCond(rawTokens: string[], state: PosixShellState): Promise<boolean> {
    const expanded: string[] = []
    for (let i = 0; i < rawTokens.length; i++) {
      const t = rawTokens[i]
      if (t === '&&' || t === '||' || t === '!' || t === '(' || t === ')') {
        expanded.push(t)
      } else if (expanded.length > 0 && expanded[expanded.length - 1] === '=~') {
        if ((t.startsWith('"') && t.endsWith('"') && t.length >= 2) ||
          (t.startsWith('\'') && t.endsWith('\'') && t.length >= 2)) {
          const lit = await this.expandSingleScalar(t, state)
          expanded.push(lit.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'))
        } else {
          expanded.push(await this.expandText(t, state, false))
        }
      } else {
        // In `[[ ... ]]`, words do NOT undergo word splitting or pathname globbing, and pattern RHS keeps glob chars
        expanded.push(await this.expandSingleScalar(t, state))
      }
    }
    return evaluatePosixTestTokens(expanded, state, true)
  }

  // ---- Expansion Implementation ----

  private async expandWordList(rawWords: string[], state: PosixShellState): Promise<string[]> {
    const results: string[] = []
    const ifs = state.vars.get('IFS') ?? ' \t\n'

    for (let i = 0; i < rawWords.length; i++) {
      const braceItems = expandBracesRawWord(rawWords[i])
      for (let b = 0; b < braceItems.length; b++) {
        const composites = await this.expandToCompositeWords(braceItems[b], state)
        for (let c = 0; c < composites.length; c++) {
          const comp = composites[c]
          const splitWords = splitCompositeWordByIfs(comp, ifs)
          for (let s = 0; s < splitWords.length; s++) {
            const w = splitWords[s]
            if (w.hasUnquotedGlob()) {
              const pat = w.toGlobPatternString()
              const matches = state.vfs.expandGlob(pat, state.cwd)
              if (matches.length > 0) {
                for (let m = 0; m < matches.length; m++) {
                  results.push(matches[m])
                }
              } else {
                results.push(w.toPlainString())
              }
            } else {
              results.push(w.toPlainString())
            }
          }
        }
      }
    }
    return results
  }

  private async expandSingleScalar(rawWord: string, state: PosixShellState): Promise<string> {
    const comps = await this.expandToCompositeWords(rawWord, state)
    if (comps.length === 0) return ''
    const parts: string[] = []
    for (let i = 0; i < comps.length; i++) {
      parts.push(comps[i].toPlainString())
    }
    return parts.join(' ')
  }

  private async expandAssignmentValue(rawVal: string, state: PosixShellState): Promise<string> {
    let val = rawVal
    if (val === '~') {
      return VIRTUAL_WORKSPACE_ROOT
    }
    if (val.startsWith('~/')) {
      val = `${VIRTUAL_WORKSPACE_ROOT}/${val.substring(2)}`
    }
    return await this.expandSingleScalar(val, state)
  }

  private async expandToCompositeWords(raw: string, state: PosixShellState): Promise<ExpandedCompositeWord[]> {
    let words: ExpandedCompositeWord[] = [new ExpandedCompositeWord()]
    let i = 0
    const n = raw.length

    // Leading tilde expansion when unquoted
    if (raw === '~') {
      words[0].segments.push(new ExpandedSegment(VIRTUAL_WORKSPACE_ROOT, false))
      return words
    }
    if (raw.startsWith('~/')) {
      words[0].segments.push(new ExpandedSegment(`${VIRTUAL_WORKSPACE_ROOT}/`, false))
      i = 2
    }

    const appendSeg = (text: string, quoted: boolean): void => {
      words[words.length - 1].segments.push(new ExpandedSegment(text, quoted))
    }

    while (i < n) {
      const ch = raw.charAt(i)
      if (ch === '\\' && i + 1 < n) {
        appendSeg(raw.charAt(i + 1), true)
        i += 2
        continue
      }
      if (raw.startsWith('$\'', i)) {
        const end = skipBalancedConstruct(raw, i)
        const inner = raw.substring(i + 2, end > i + 2 && raw.charAt(end - 1) === '\'' ? end - 1 : end)
        appendSeg(decodeShellAnsiC(inner), true)
        i = end
        continue
      }
      if (ch === '\'') {
        const end = skipQuotedSegment(raw, i)
        const inner = raw.substring(i + 1, end > i + 1 && raw.charAt(end - 1) === '\'' ? end - 1 : end)
        appendSeg(inner, true)
        i = end
        continue
      }
      if (ch === '"') {
        const end = skipQuotedSegment(raw, i)
        const inner = raw.substring(i + 1, end > i + 1 && raw.charAt(end - 1) === '"' ? end - 1 : end)
        words = await this.expandInsideDoubleQuotes(inner, words, state)
        i = end
        continue
      }
      if (ch === '$' || ch === '`') {
        const subst = await this.expandDollarOrBacktickAt(raw, i, false, state)
        i = subst.nextIndex
        if (subst.multiWords !== null) {
          if (subst.multiWords.length === 0) {
            // Unquoted $@ with 0 args contributes nothing
          } else {
            appendSeg(subst.multiWords[0], false)
            for (let m = 1; m < subst.multiWords.length; m++) {
              const nw = new ExpandedCompositeWord()
              nw.segments.push(new ExpandedSegment(subst.multiWords[m], false))
              words.push(nw)
            }
          }
        } else {
          appendSeg(subst.text, false)
        }
        continue
      }

      let plain = ''
      while (i < n) {
        const c = raw.charAt(i)
        if (c === '\\' || c === '\'' || c === '"' || c === '$' || c === '`') break
        plain += c
        i++
      }
      if (plain !== '') {
        appendSeg(plain, false)
      }
    }

    return words
  }

  private async expandInsideDoubleQuotes(
    inner: string,
    words: ExpandedCompositeWord[],
    state: PosixShellState
  ): Promise<ExpandedCompositeWord[]> {
    let i = 0
    const n = inner.length
    let touched = false

    const appendQuoted = (txt: string): void => {
      touched = true
      words[words.length - 1].segments.push(new ExpandedSegment(txt, true))
    }

    while (i < n) {
      const ch = inner.charAt(i)
      if (ch === '\\' && i + 1 < n) {
        const nxt = inner.charAt(i + 1)
        if (nxt === '"' || nxt === '\\' || nxt === '$' || nxt === '`') {
          appendQuoted(nxt)
          i += 2
          continue
        }
        if (nxt === '\n') {
          i += 2
          continue
        }
        appendQuoted(`\\${nxt}`)
        i += 2
        continue
      }
      if (ch === '$' || ch === '`') {
        const subst = await this.expandDollarOrBacktickAt(inner, i, true, state)
        i = subst.nextIndex
        if (subst.multiWords !== null) {
          // "$@" inside double quotes!
          if (subst.multiWords.length === 0) {
            // If `"$@"` stands completely alone with 0 args and no surrounding text, return 0 words!
            if (!touched && i >= n && words.length === 1 && words[0].segments.length === 0) {
              return []
            }
          } else {
            appendQuoted(subst.multiWords[0])
            for (let m = 1; m < subst.multiWords.length; m++) {
              const nw = new ExpandedCompositeWord()
              nw.segments.push(new ExpandedSegment(subst.multiWords[m], true))
              words.push(nw)
            }
          }
        } else {
          appendQuoted(subst.text)
        }
        continue
      }
      appendQuoted(ch)
      i++
    }

    if (!touched) {
      words[words.length - 1].segments.push(new ExpandedSegment('', true))
    }
    return words
  }

  private async expandText(raw: string, state: PosixShellState, isDoubleQuoted: boolean): Promise<string> {
    let out = ''
    let i = 0
    const n = raw.length
    while (i < n) {
      const ch = raw.charAt(i)
      if (ch === '\\' && i + 1 < n) {
        const nxt = raw.charAt(i + 1)
        if (nxt === '$' || nxt === '`' || nxt === '\\' || (isDoubleQuoted && nxt === '"')) {
          out += nxt
          i += 2
          continue
        }
        if (nxt === '\n') {
          i += 2
          continue
        }
        out += `\\${nxt}`
        i += 2
        continue
      }
      if (ch === '$' || ch === '`') {
        const subst = await this.expandDollarOrBacktickAt(raw, i, isDoubleQuoted, state)
        i = subst.nextIndex
        if (subst.multiWords !== null) {
          out += subst.multiWords.join(' ')
        } else {
          out += subst.text
        }
        continue
      }
      out += ch
      i++
    }
    return out
  }

  private async expandDollarOrBacktickAt(
    src: string,
    idx: number,
    inDoubleQuotes: boolean,
    state: PosixShellState
  ): Promise<DollarExpansionResult> {
    const res = new DollarExpansionResult()

    // Backtick `cmd`
    if (src.charAt(idx) === '`') {
      const end = skipBalancedConstruct(src, idx)
      const innerRaw = src.substring(idx + 1, end > idx + 1 && src.charAt(end - 1) === '`' ? end - 1 : end)
      const innerCmd = innerRaw.replace(/\\([`\\$])/g, '$1')
      res.nextIndex = end
      res.text = await this.runCommandSubstitution(innerCmd, state)
      return res
    }

    // Arithmetic `$(( expr ))`
    if (src.startsWith('$((', idx)) {
      const end = skipBalancedConstruct(src, idx)
      const inner = src.substring(idx + 3, end >= idx + 5 && src.endsWith('))', end) ? end - 2 : end)
      const expandedInner = await this.expandText(inner, state, false)
      const val = new ArithParser(expandedInner, state).evaluate()
      res.nextIndex = end
      res.text = `${val}`
      return res
    }

    // Command substitution `$( cmd )`
    if (src.startsWith('$(', idx)) {
      const end = skipBalancedConstruct(src, idx)
      const innerCmd = src.substring(idx + 2, end > idx + 2 && src.charAt(end - 1) === ')' ? end - 1 : end)
      res.nextIndex = end
      res.text = await this.runCommandSubstitution(innerCmd, state)
      return res
    }

    // Braced parameter expansion `${...}`
    if (src.startsWith('${', idx)) {
      const end = skipBalancedConstruct(src, idx)
      const inner = src.substring(idx + 2, end > idx + 2 && src.charAt(end - 1) === '}' ? end - 1 : end)
      res.nextIndex = end
      const paramRes = await this.expandBracedParameter(inner, inDoubleQuotes, state)
      res.text = paramRes.text
      res.multiWords = paramRes.multiWords
      return res
    }

    // Simple `$VAR` / `$1` / `$?` / `$@` / `$*` / `$#` / `$$` / `$!` / `$-`
    if (idx + 1 < src.length) {
      const next = src.charAt(idx + 1)
      if (next === '@') {
        res.nextIndex = idx + 2
        res.multiWords = state.positional.slice()
        return res
      }
      if (next === '*') {
        res.nextIndex = idx + 2
        const ifs = state.vars.get('IFS') ?? ' \t\n'
        const sep = ifs.length > 0 ? ifs.charAt(0) : ''
        if (inDoubleQuotes) {
          res.text = state.positional.join(sep)
        } else {
          res.multiWords = state.positional.slice()
        }
        return res
      }
      if ('?$!#-0123456789'.includes(next)) {
        res.nextIndex = idx + 2
        const val = state.getVar(next)
        if (val === undefined && state.options.nounset) {
          throw new Error(`$${next}: 未绑定变量`)
        }
        res.text = val ?? ''
        return res
      }
      const nameMatch = /^[A-Za-z_][A-Za-z0-9_]*/.exec(src.substring(idx + 1))
      if (nameMatch !== null) {
        const name = nameMatch[0]
        res.nextIndex = idx + 1 + name.length
        const val = state.getVar(name)
        if (val === undefined && state.options.nounset) {
          throw new Error(`${name}: 未绑定变量`)
        }
        res.text = val ?? ''
        return res
      }
    }

    res.nextIndex = idx + 1
    res.text = '$'
    return res
  }

  private async runCommandSubstitution(cmd: string, state: PosixShellState): Promise<string> {
    const sub = state.cloneForSubshell()
    const out = await this.executeScript(cmd, sub, '')
    state.lastExitCode = out.exitCode
    return out.stdout.replace(/\n+$/, '')
  }

  private async expandBracedParameter(
    inner: string,
    inDoubleQuotes: boolean,
    state: PosixShellState
  ): Promise<DollarExpansionResult> {
    const res = new DollarExpansionResult()

    // `${#arr[@]}` / `${#VAR}`
    if (inner.startsWith('#') && inner.length > 1) {
      const rest = inner.substring(1)
      const arrLenMatch = /^([A-Za-z_][A-Za-z0-9_]*)\[([@*])\]$/.exec(rest)
      if (arrLenMatch !== null) {
        const arr = state.arrays.get(arrLenMatch[1])
        res.text = `${arr !== undefined ? arr.length : (state.vars.has(arrLenMatch[1]) ? 1 : 0)}`
        return res
      }
      if (rest === '@' || rest === '*') {
        res.text = `${state.positional.length}`
        return res
      }
      const val = state.getVar(rest) ?? ''
      res.text = `${val.length}`
      return res
    }

    // Array subscript `${arr[@]}` / `${arr[*]}` / `${arr[idx]}`
    const arrMatch = /^([A-Za-z_][A-Za-z0-9_]*)\[([^\]]+)\]$/.exec(inner)
    if (arrMatch !== null) {
      const arrName = arrMatch[1]
      const sub = arrMatch[2].trim()
      const arr = state.arrays.get(arrName)
      if (sub === '@') {
        res.multiWords = arr !== undefined ? arr.slice() : (state.vars.has(arrName) ? [state.vars.get(arrName)!] : [])
        return res
      }
      if (sub === '*') {
        const items = arr !== undefined ? arr : (state.vars.has(arrName) ? [state.vars.get(arrName)!] : [])
        const ifs = state.vars.get('IFS') ?? ' \t\n'
        const sep = ifs.length > 0 ? ifs.charAt(0) : ''
        if (inDoubleQuotes) res.text = items.join(sep)
        else res.multiWords = items.slice()
        return res
      }
      const idx = new ArithParser(await this.expandText(sub, state, false), state).evaluate()
      if (arr !== undefined) {
        const effIdx = idx < 0 ? arr.length + idx : idx
        res.text = effIdx >= 0 && effIdx < arr.length ? arr[effIdx] : ''
      } else if (idx === 0 && state.vars.has(arrName)) {
        res.text = state.vars.get(arrName)!
      } else {
        res.text = ''
      }
      return res
    }

    // Parse parameter name
    const paramMatch = /^([A-Za-z_][A-Za-z0-9_]*|[0-9]+|[@*?$!#-])([\s\S]*)$/.exec(inner)
    if (paramMatch === null) {
      throw new Error(`无效参数展开: \${${inner}}`)
    }
    const name = paramMatch[1]
    const tail = paramMatch[2]
    const rawVal = state.getVar(name)
    const isSet = rawVal !== undefined
    const val = rawVal ?? ''

    if (tail === '') {
      if (name === '@') {
        res.multiWords = state.positional.slice()
        return res
      }
      if (!isSet && state.options.nounset) {
        throw new Error(`${name}: 未绑定变量`)
      }
      res.text = val
      return res
    }

    // Case conversions `${VAR^^}`, `${VAR^}`, `${VAR,,}`, `${VAR,}`
    if (tail === '^^') { res.text = val.toUpperCase(); return res }
    if (tail === '^') { res.text = val.length > 0 ? val.charAt(0).toUpperCase() + val.substring(1) : ''; return res }
    if (tail === ',,') { res.text = val.toLowerCase(); return res }
    if (tail === ',') { res.text = val.length > 0 ? val.charAt(0).toLowerCase() + val.substring(1) : ''; return res }

    // Default / Assign / Alternate / Error: `:-`, `-`, `:=`, `=`, `:+`, `+`, `:?`, `?`
    const modMatch = /^(:?[-=+?])([\s\S]*)$/.exec(tail)
    if (modMatch !== null) {
      const op = modMatch[1]
      const wordRaw = modMatch[2]
      const checkNonEmpty = op.startsWith(':')
      const active = checkNonEmpty ? (isSet && val !== '') : isSet
      const baseOp = checkNonEmpty ? op.charAt(1) : op.charAt(0)
      if (baseOp === '-') {
        res.text = active ? val : await this.expandSingleScalar(wordRaw, state)
        return res
      }
      if (baseOp === '=') {
        if (active) {
          res.text = val
        } else {
          const assigned = await this.expandSingleScalar(wordRaw, state)
          state.setVar(name, assigned)
          res.text = assigned
        }
        return res
      }
      if (baseOp === '+') {
        res.text = active ? await this.expandSingleScalar(wordRaw, state) : ''
        return res
      }
      if (baseOp === '?') {
        if (active) {
          res.text = val
          return res
        }
        const errMsg = wordRaw !== '' ? await this.expandSingleScalar(wordRaw, state) : '参数为空或未设置'
        throw new Error(`${name}: ${errMsg}`)
      }
    }

    // Substring `${VAR:offset}` / `${VAR:offset:length}`
    if (tail.startsWith(':')) {
      const subSpec = tail.substring(1)
      const colonIdx = subSpec.indexOf(':')
      const offRaw = colonIdx >= 0 ? subSpec.substring(0, colonIdx) : subSpec
      const offset = new ArithParser(await this.expandText(offRaw, state, false), state).evaluate()
      let start = offset < 0 ? Math.max(0, val.length + offset) : Math.min(val.length, offset)
      if (colonIdx < 0) {
        res.text = val.substring(start)
        return res
      }
      const lenRaw = subSpec.substring(colonIdx + 1)
      const len = new ArithParser(await this.expandText(lenRaw, state, false), state).evaluate()
      if (len < 0) {
        const end = Math.max(start, val.length + len)
        res.text = val.substring(start, end)
      } else {
        res.text = val.substring(start, start + len)
      }
      return res
    }

    // Prefix strip `${VAR#pat}` / `${VAR##pat}`
    if (tail.startsWith('#')) {
      const greedy = tail.startsWith('##')
      const patRaw = tail.substring(greedy ? 2 : 1)
      const pat = await this.expandSingleScalar(patRaw, state)
      res.text = stripGlobAffix(val, pat, true, greedy)
      return res
    }

    // Suffix strip `${VAR%pat}` / `${VAR%%pat}`
    if (tail.startsWith('%')) {
      const greedy = tail.startsWith('%%')
      const patRaw = tail.substring(greedy ? 2 : 1)
      const pat = await this.expandSingleScalar(patRaw, state)
      res.text = stripGlobAffix(val, pat, false, greedy)
      return res
    }

    // Pattern substitution `${VAR/pat/rep}` / `${VAR//pat/rep}`
    if (tail.startsWith('/')) {
      const globalRep = tail.startsWith('//')
      const rest = tail.substring(globalRep ? 2 : 1)
      let sepIdx = -1
      for (let k = 0; k < rest.length; k++) {
        if (rest.charAt(k) === '\\' && k + 1 < rest.length) {
          k++
          continue
        }
        if (rest.charAt(k) === '/') {
          sepIdx = k
          break
        }
      }
      const patRaw = sepIdx >= 0 ? rest.substring(0, sepIdx) : rest
      const repRaw = sepIdx >= 0 ? rest.substring(sepIdx + 1) : ''
      const pat = await this.expandSingleScalar(patRaw, state)
      const rep = await this.expandSingleScalar(repRaw, state)
      res.text = replaceShellGlobPattern(val, pat, rep, globalRep)
      return res
    }

    res.text = val
    return res
  }
}

class PreparedRedirInput {
  stdin: string = ''
  error: string = ''
}

class DollarExpansionResult {
  nextIndex: number = 0
  text: string = ''
  multiWords: string[] | null = null
}

// ---- Word Splitting & Glob Helpers ----

function trimIfsWhitespace(input: string, ifs: string): string {
  const wsChars = new Set<string>()
  for (let i = 0; i < ifs.length; i++) {
    const c = ifs.charAt(i)
    if (c === ' ' || c === '\t' || c === '\n') wsChars.add(c)
  }
  let start = 0
  while (start < input.length && wsChars.has(input.charAt(start))) start++
  let end = input.length
  while (end > start && wsChars.has(input.charAt(end - 1))) end--
  return input.substring(start, end)
}

function splitStringByIfs(input: string, ifs: string, maxFields: number): string[] {
  if (ifs === '') {
    return input === '' ? [] : [input]
  }
  const wsSet = new Set<string>()
  const nonWsSet = new Set<string>()
  for (let i = 0; i < ifs.length; i++) {
    const c = ifs.charAt(i)
    if (c === ' ' || c === '\t' || c === '\n') wsSet.add(c)
    else nonWsSet.add(c)
  }
  const out: string[] = []
  let i = 0
  const n = input.length
  while (i < n && wsSet.has(input.charAt(i))) i++
  while (i < n) {
    if (maxFields > 0 && out.length === maxFields - 1) {
      let rest = input.substring(i)
      let rEnd = rest.length
      while (rEnd > 0 && wsSet.has(rest.charAt(rEnd - 1))) rEnd--
      out.push(rest.substring(0, rEnd))
      return out
    }
    let field = ''
    while (i < n && !wsSet.has(input.charAt(i)) && !nonWsSet.has(input.charAt(i))) {
      field += input.charAt(i)
      i++
    }
    out.push(field)
    while (i < n && wsSet.has(input.charAt(i))) i++
    if (i < n && nonWsSet.has(input.charAt(i))) {
      i++
      while (i < n && wsSet.has(input.charAt(i))) i++
    }
  }
  return out
}

function splitCompositeWordByIfs(comp: ExpandedCompositeWord, ifs: string): ExpandedCompositeWord[] {
  if (comp.segments.length === 0) {
    return []
  }
  if (ifs === '') {
    const hasContent = comp.toPlainString() !== '' || comp.hasAnyQuoted()
    return hasContent ? [comp] : []
  }
  const ifsSet = new Set<string>()
  const wsSet = new Set<string>()
  for (let i = 0; i < ifs.length; i++) {
    const c = ifs.charAt(i)
    ifsSet.add(c)
    if (c === ' ' || c === '\t' || c === '\n') wsSet.add(c)
  }

  const out: ExpandedCompositeWord[] = []
  let current: ExpandedCompositeWord | null = null

  const ensureCurrent = (): ExpandedCompositeWord => {
    if (current === null) {
      current = new ExpandedCompositeWord()
    }
    return current
  }

  const flushCurrent = (): void => {
    if (current !== null) {
      out.push(current)
      current = null
    }
  }

  for (let s = 0; s < comp.segments.length; s++) {
    const seg = comp.segments[s]
    if (seg.quoted) {
      ensureCurrent().segments.push(seg)
      continue
    }
    let buf = ''
    let idx = 0
    while (idx < seg.text.length) {
      const ch = seg.text.charAt(idx)
      if (ifsSet.has(ch)) {
        if (buf !== '') {
          ensureCurrent().segments.push(new ExpandedSegment(buf, false))
          buf = ''
        }
        const isWs = wsSet.has(ch)
        if (!isWs && current === null) {
          // Leading or consecutive non-whitespace delimiter produces an empty field
          out.push(new ExpandedCompositeWord())
        } else {
          flushCurrent()
        }
        idx++
        while (isWs && idx < seg.text.length && wsSet.has(seg.text.charAt(idx))) {
          idx++
        }
        continue
      }
      buf += ch
      idx++
    }
    if (buf !== '') {
      ensureCurrent().segments.push(new ExpandedSegment(buf, false))
    }
  }

  flushCurrent()
  return out
}

function shellWildcardToRegexSource(pattern: string): string {
  let regex = ''
  let i = 0
  while (i < pattern.length) {
    const ch = pattern.charAt(i)
    if (ch === '*') regex += '[\\s\\S]*'
    else if (ch === '?') regex += '[\\s\\S]'
    else if ('\\^$.|+()[]{}'.includes(ch)) regex += `\\${ch}`
    else regex += ch
    i++
  }
  return regex
}

function stripGlobAffix(val: string, pat: string, isPrefix: boolean, greedy: boolean): string {
  if (pat === '') return val
  const re = new RegExp(`^${shellWildcardToRegexSource(pat)}$`)
  if (isPrefix) {
    if (greedy) {
      for (let len = val.length; len >= 0; len--) {
        if (re.test(val.substring(0, len))) return val.substring(len)
      }
    } else {
      for (let len = 0; len <= val.length; len++) {
        if (re.test(val.substring(0, len))) return val.substring(len)
      }
    }
    return val
  }
  // Suffix
  if (greedy) {
    for (let start = 0; start <= val.length; start++) {
      if (re.test(val.substring(start))) return val.substring(0, start)
    }
  } else {
    for (let start = val.length; start >= 0; start--) {
      if (re.test(val.substring(start))) return val.substring(0, start)
    }
  }
  return val
}

function replaceShellGlobPattern(val: string, pat: string, rep: string, globalRep: boolean): string {
  if (pat === '') return val
  let anchorStart = false
  let anchorEnd = false
  let cleanPat = pat
  if (cleanPat.startsWith('#')) {
    anchorStart = true
    cleanPat = cleanPat.substring(1)
  } else if (cleanPat.startsWith('%')) {
    anchorEnd = true
    cleanPat = cleanPat.substring(1)
  }
  const src = (anchorStart ? '^' : '') + shellWildcardToRegexSource(cleanPat) + (anchorEnd ? '$' : '')
  const re = new RegExp(src, globalRep && !anchorStart && !anchorEnd ? 'g' : '')
  return val.replace(re, (): string => rep)
}

// ---- `test` / `[ ... ]` / `[[ ... ]]` Evaluator ----

class TestExprParser {
  private tokens: string[]
  private pos: number = 0
  private state: PosixShellState
  private extended: boolean

  constructor(tokens: string[], state: PosixShellState, extended: boolean) {
    this.tokens = tokens
    this.state = state
    this.extended = extended
  }

  private peek(off: number = 0): string | undefined {
    return this.pos + off < this.tokens.length ? this.tokens[this.pos + off] : undefined
  }

  private next(): string {
    return this.tokens[this.pos++]
  }

  parse(): boolean {
    if (this.tokens.length === 0) return false
    // POSIX special rules for 1, 2, 3 arguments in `[ ... ]` to avoid ambiguity with strings like `=` or `-f`
    if (!this.extended) {
      if (this.tokens.length === 1) {
        return this.tokens[0].length > 0
      }
      if (this.tokens.length === 2) {
        if (this.tokens[0] === '!') return this.tokens[1].length === 0
        if (isUnaryTestOperator(this.tokens[0])) {
          return this.evalUnary(this.tokens[0], this.tokens[1])
        }
      }
      if (this.tokens.length === 3 && isBinaryTestOperator(this.tokens[1], false)) {
        return this.evalBinary(this.tokens[0], this.tokens[1], this.tokens[2])
      }
    }
    return this.parseOr()
  }

  private parseOr(): boolean {
    let left = this.parseAnd()
    while (this.peek() === '-o' || (this.extended && this.peek() === '||')) {
      this.next()
      const right = this.parseAnd()
      left = left || right
    }
    return left
  }

  private parseAnd(): boolean {
    let left = this.parseNot()
    while (this.peek() === '-a' || (this.extended && this.peek() === '&&')) {
      this.next()
      const right = this.parseNot()
      left = left && right
    }
    return left
  }

  private parseNot(): boolean {
    if (this.peek() === '!') {
      this.next()
      return !this.parseNot()
    }
    return this.parsePrimary()
  }

  private parsePrimary(): boolean {
    const t = this.peek()
    if (t === undefined) return false
    if (t === '(') {
      this.next()
      const v = this.parseOr()
      if (this.peek() === ')') this.next()
      return v
    }
    if (isUnaryTestOperator(t) && this.peek(1) !== undefined && !isBinaryTestOperator(this.peek(1)!, this.extended)) {
      const op = this.next()
      const arg = this.next()
      return this.evalUnary(op, arg)
    }
    const left = this.next()
    const op = this.peek()
    if (op !== undefined && isBinaryTestOperator(op, this.extended)) {
      this.next()
      const right = this.peek() !== undefined ? this.next() : ''
      return this.evalBinary(left, op, right)
    }
    return left.length > 0
  }

  private evalUnary(op: string, arg: string): boolean {
    if (op === '-z') return arg.length === 0
    if (op === '-n') return arg.length > 0
    if (op === '-v') return this.state.getVar(arg) !== undefined
    const st = this.state.vfs.stat(arg, this.state.cwd)
    if (op === '-e' || op === '-a') return st !== null
    if (op === '-f') return st !== null && !st.isDirectory
    if (op === '-d') return st !== null && st.isDirectory
    if (op === '-s') return st !== null && st.size > 0
    if (op === '-r') return st !== null && (st.mode & 0o444) !== 0
    if (op === '-w') return st !== null && this.state.vfs.isWritable(arg, this.state.cwd)
    if (op === '-x') return st !== null && (st.isDirectory || (st.mode & 0o111) !== 0)
    if (op === '-L' || op === '-h') return false
    return false
  }

  private evalBinary(left: string, op: string, right: string): boolean {
    if (op === '=' || op === '==') {
      if (this.extended && /[*?\[]/.test(right)) {
        return new RegExp(`^${shellWildcardToRegexSource(right)}$`).test(left)
      }
      return left === right
    }
    if (op === '!=') {
      if (this.extended && /[*?\[]/.test(right)) {
        return !new RegExp(`^${shellWildcardToRegexSource(right)}$`).test(left)
      }
      return left !== right
    }
    if (op === '=~') {
      const re = new RegExp(right)
      const m = re.exec(left)
      if (m === null) {
        this.state.arrays.set('BASH_REMATCH', [])
        return false
      }
      const captures: string[] = []
      for (let i = 0; i < m.length; i++) captures.push(m[i] ?? '')
      this.state.arrays.set('BASH_REMATCH', captures)
      return true
    }
    if (op === '<') return left < right
    if (op === '>') return left > right
    if (op === '-nt' || op === '-ot' || op === '-ef') {
      const s1 = this.state.vfs.stat(left, this.state.cwd)
      const s2 = this.state.vfs.stat(right, this.state.cwd)
      if (s1 === null || s2 === null) return false
      if (op === '-ef') return s1.virtualPath === s2.virtualPath
      return op === '-nt' ? s1.modifiedAt > s2.modifiedAt : s1.modifiedAt < s2.modifiedAt
    }
    const a = Number.parseInt(left.trim(), 10)
    const b = Number.parseInt(right.trim(), 10)
    const na = Number.isNaN(a) ? 0 : a
    const nb = Number.isNaN(b) ? 0 : b
    if (op === '-eq') return na === nb
    if (op === '-ne') return na !== nb
    if (op === '-lt') return na < nb
    if (op === '-le') return na <= nb
    if (op === '-gt') return na > nb
    if (op === '-ge') return na >= nb
    return false
  }
}

function isUnaryTestOperator(op: string): boolean {
  const ops: string[] = ['-z', '-n', '-v', '-e', '-a', '-f', '-d', '-s', '-r', '-w', '-x', '-L', '-h', '-p', '-S', '-b', '-c']
  return ops.includes(op)
}

function isBinaryTestOperator(op: string, extended: boolean): boolean {
  const base: string[] = ['=', '==', '!=', '-eq', '-ne', '-lt', '-le', '-gt', '-ge', '-nt', '-ot', '-ef']
  if (base.includes(op)) return true
  if (extended && (op === '=~' || op === '<' || op === '>')) return true
  return false
}

function evaluatePosixTestTokens(tokens: string[], state: PosixShellState, extended: boolean): boolean {
  return new TestExprParser(tokens, state, extended).parse()
}
