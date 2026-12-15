import { ShellCommandOutput } from './PosixShellEngine'
import { TerminalVirtualFs } from './TerminalVirtualFs'

const MAX_AWK_LOOP_STEPS: number = 50000

class AwkToken {
  kind: 'num' | 'str' | 'regex' | 'ident' | 'op' | 'nl' | 'eof' = 'eof'
  value: string = ''

  constructor(kind: 'num' | 'str' | 'regex' | 'ident' | 'op' | 'nl' | 'eof', value: string) {
    this.kind = kind
    this.value = value
  }
}

class AwkExpr {
  kind:
    'num' | 'str' | 'regex' | 'var' | 'field' | 'index' | 'unary' | 'pre_inc' | 'post_inc' |
    'binary' | 'concat' | 'ternary' | 'assign' | 'call' | 'in_array' | 'getline' = 'num'
  numVal: number = 0
  strVal: string = ''
  op: string = ''
  left: AwkExpr | null = null
  right: AwkExpr | null = null
  third: AwkExpr | null = null
  args: AwkExpr[] = []
}

class AwkStmt {
  kind:
    'block' | 'expr' | 'if' | 'while' | 'do_while' | 'for' | 'for_in' |
    'print' | 'printf' | 'delete' | 'break' | 'continue' | 'next' | 'nextfile' | 'exit' = 'expr'
  stmts: AwkStmt[] = []
  expr: AwkExpr | null = null
  cond: AwkExpr | null = null
  thenStmt: AwkStmt | null = null
  elseStmt: AwkStmt | null = null
  initStmt: AwkStmt | null = null
  stepExpr: AwkExpr | null = null
  iterVar: string = ''
  arrayName: string = ''
  args: AwkExpr[] = []
  redirOp: '' | '>' | '>>' = ''
  redirTarget: AwkExpr | null = null
}

class AwkRule {
  isBegin: boolean = false
  isEnd: boolean = false
  pattern1: AwkExpr | null = null
  pattern2: AwkExpr | null = null
  inRange: boolean = false
  action: AwkStmt | null = null
}

class AwkSignal extends Error {
  readonly sigKind: 'break' | 'continue' | 'next' | 'nextfile' | 'exit'
  readonly exitCode: number

  constructor(sigKind: 'break' | 'continue' | 'next' | 'nextfile' | 'exit', exitCode: number = 0) {
    super(sigKind)
    this.sigKind = sigKind
    this.exitCode = exitCode
  }
}

function canPrecedeAwkRegex(prev: AwkToken | null): boolean {
  if (prev === null || prev.kind === 'nl') return true
  if (prev.kind === 'ident') {
    return prev.value === 'if' || prev.value === 'while' || prev.value === 'return' ||
      prev.value === 'print' || prev.value === 'printf'
  }
  if (prev.kind === 'op') {
    const disallowed: string[] = [')', ']', '++', '--']
    return !disallowed.includes(prev.value)
  }
  return false
}

function tokenizeAwk(src: string): AwkToken[] {
  const tokens: AwkToken[] = []
  let i = 0
  const n = src.length

  while (i < n) {
    const ch = src.charAt(i)
    if (ch === ' ' || ch === '\t' || ch === '\r') {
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
      tokens.push(new AwkToken('nl', '\n'))
      i++
      continue
    }

    // String literal
    if (ch === '"') {
      i++
      let s = ''
      while (i < n && src.charAt(i) !== '"') {
        if (src.charAt(i) === '\\' && i + 1 < n) {
          const esc = src.charAt(i + 1)
          if (esc === 'n') s += '\n'
          else if (esc === 't') s += '\t'
          else if (esc === 'r') s += '\r'
          else if (esc === '\\') s += '\\'
          else if (esc === '"') s += '"'
          else if (esc === '/') s += '/'
          else s += esc
          i += 2
          continue
        }
        s += src.charAt(i)
        i++
      }
      if (i < n) i++
      tokens.push(new AwkToken('str', s))
      continue
    }

    // Regex literal `/.../` when context expects primary expression, not division
    const prev = tokens.length > 0 ? tokens[tokens.length - 1] : null
    if (ch === '/' && canPrecedeAwkRegex(prev)) {
      i++
      let re = ''
      let inClass = false
      while (i < n) {
        const c = src.charAt(i)
        if (c === '\\' && i + 1 < n) {
          re += c + src.charAt(i + 1)
          i += 2
          continue
        }
        if (c === '[') inClass = true
        else if (c === ']') inClass = false
        else if (c === '/' && !inClass) {
          i++
          break
        }
        re += c
        i++
      }
      tokens.push(new AwkToken('regex', re))
      continue
    }

    // Number
    const numMatch = /^(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[eE][+-]?[0-9]+)?/.exec(src.substring(i))
    if (numMatch !== null) {
      tokens.push(new AwkToken('num', numMatch[0]))
      i += numMatch[0].length
      continue
    }

    // Identifier
    const idMatch = /^[A-Za-z_][A-Za-z0-9_]*/.exec(src.substring(i))
    if (idMatch !== null) {
      tokens.push(new AwkToken('ident', idMatch[0]))
      i += idMatch[0].length
      continue
    }

    // Multi-char operators
    const multiOps: string[] = [
      '!~', '==', '!=', '<=', '>=', '&&', '||', '++', '--',
      '+=', '-=', '*=', '/=', '%=', '^=', '**', '>>'
    ]
    let matchedOp = ''
    for (let m = 0; m < multiOps.length; m++) {
      if (src.startsWith(multiOps[m], i)) {
        matchedOp = multiOps[m]
        break
      }
    }
    if (matchedOp !== '') {
      tokens.push(new AwkToken('op', matchedOp))
      i += matchedOp.length
      continue
    }

    tokens.push(new AwkToken('op', ch))
    i++
  }

  tokens.push(new AwkToken('eof', ''))
  return tokens
}

class AwkParser {
  private tokens: AwkToken[]
  private pos: number = 0

  constructor(tokens: AwkToken[]) {
    this.tokens = tokens
  }

  private peek(off: number = 0): AwkToken {
    const idx = this.pos + off
    return idx < this.tokens.length ? this.tokens[idx] : this.tokens[this.tokens.length - 1]
  }

  private next(): AwkToken {
    const t = this.peek()
    if (this.pos < this.tokens.length - 1) this.pos++
    return t
  }

  private skipNl(): void {
    while (this.peek().kind === 'nl') this.next()
  }

  private skipSep(): void {
    while (this.peek().kind === 'nl' || (this.peek().kind === 'op' && this.peek().value === ';')) {
      this.next()
    }
  }

  private isOp(v: string, off: number = 0): boolean {
    const t = this.peek(off)
    return t.kind === 'op' && t.value === v
  }

  private isKw(v: string, off: number = 0): boolean {
    const t = this.peek(off)
    return t.kind === 'ident' && t.value === v
  }

  parseProgram(): AwkRule[] {
    const rules: AwkRule[] = []
    this.skipSep()
    while (this.peek().kind !== 'eof') {
      const rule = new AwkRule()
      if (this.isKw('BEGIN')) {
        this.next()
        this.skipNl()
        rule.isBegin = true
        rule.action = this.parseBlock()
      } else if (this.isKw('END')) {
        this.next()
        this.skipNl()
        rule.isEnd = true
        rule.action = this.parseBlock()
      } else if (this.isOp('{')) {
        rule.action = this.parseBlock()
      } else {
        rule.pattern1 = this.parseExpr(true)
        if (this.isOp(',')) {
          this.next()
          this.skipNl()
          rule.pattern2 = this.parseExpr(true)
        }
        if (this.isOp('{')) {
          rule.action = this.parseBlock()
        } else {
          // Default action for pattern without `{ ... }` is `{ print $0 }`
          const defPrint = new AwkStmt()
          defPrint.kind = 'print'
          rule.action = defPrint
        }
      }
      rules.push(rule)
      this.skipSep()
    }
    return rules
  }

  private parseBlock(): AwkStmt {
    if (!this.isOp('{')) {
      throw new Error(`awk 语法错误: 期望 '{'，实际为 '${this.peek().value}'`)
    }
    this.next()
    const block = new AwkStmt()
    block.kind = 'block'
    this.skipSep()
    while (this.peek().kind !== 'eof' && !this.isOp('}')) {
      block.stmts.push(this.parseStmt())
      this.skipSep()
    }
    if (!this.isOp('}')) {
      throw new Error('awk 语法错误: 缺少闭合 "}"')
    }
    this.next()
    return block
  }

  private consumeStmtEnd(): void {
    if (this.peek().kind === 'nl' || this.isOp(';')) {
      this.next()
    }
  }

  private parseStmt(): AwkStmt {
    this.skipSep()
    if (this.isOp('{')) return this.parseBlock()

    if (this.isKw('if')) {
      this.next()
      if (!this.isOp('(')) throw new Error('awk: if 缺少 "("')
      this.next()
      const cond = this.parseExpr(true)
      if (!this.isOp(')')) throw new Error('awk: if 缺少 ")"')
      this.next()
      this.skipNl()
      const thenS = this.parseStmt()
      this.skipSep()
      let elseS: AwkStmt | null = null
      if (this.isKw('else')) {
        this.next()
        this.skipNl()
        elseS = this.parseStmt()
      }
      const s = new AwkStmt()
      s.kind = 'if'
      s.cond = cond
      s.thenStmt = thenS
      s.elseStmt = elseS
      return s
    }

    if (this.isKw('while')) {
      this.next()
      if (!this.isOp('(')) throw new Error('awk: while 缺少 "("')
      this.next()
      const cond = this.parseExpr(true)
      if (!this.isOp(')')) throw new Error('awk: while 缺少 ")"')
      this.next()
      this.skipNl()
      const body = this.parseStmt()
      const s = new AwkStmt()
      s.kind = 'while'
      s.cond = cond
      s.thenStmt = body
      return s
    }

    if (this.isKw('do')) {
      this.next()
      this.skipNl()
      const body = this.parseStmt()
      this.skipSep()
      if (!this.isKw('while')) throw new Error('awk: do 缺少 while')
      this.next()
      if (!this.isOp('(')) throw new Error('awk: do-while 缺少 "("')
      this.next()
      const cond = this.parseExpr(true)
      if (!this.isOp(')')) throw new Error('awk: do-while 缺少 ")"')
      this.next()
      this.consumeStmtEnd()
      const s = new AwkStmt()
      s.kind = 'do_while'
      s.thenStmt = body
      s.cond = cond
      return s
    }

    if (this.isKw('for')) {
      this.next()
      if (!this.isOp('(')) throw new Error('awk: for 缺少 "("')
      this.next()
      // Check `for (k in arr)`
      if (this.peek(0).kind === 'ident' && this.isKw('in', 1) && this.peek(2).kind === 'ident' && this.isOp(')', 3)) {
        const kVar = this.next().value
        this.next() // in
        const arrName = this.next().value
        this.next() // )
        this.skipNl()
        const body = this.parseStmt()
        const s = new AwkStmt()
        s.kind = 'for_in'
        s.iterVar = kVar
        s.arrayName = arrName
        s.thenStmt = body
        return s
      }
      let initS: AwkStmt | null = null
      if (!this.isOp(';')) {
        initS = this.parseSimpleForClause()
      }
      if (!this.isOp(';')) throw new Error('awk: for 缺少第一个 ";"')
      this.next()
      let condE: AwkExpr | null = null
      if (!this.isOp(';')) {
        condE = this.parseExpr(true)
      }
      if (!this.isOp(';')) throw new Error('awk: for 缺少第二个 ";"')
      this.next()
      let stepE: AwkExpr | null = null
      if (!this.isOp(')')) {
        stepE = this.parseExpr(true)
      }
      if (!this.isOp(')')) throw new Error('awk: for 缺少 ")"')
      this.next()
      this.skipNl()
      const body = this.parseStmt()
      const s = new AwkStmt()
      s.kind = 'for'
      s.initStmt = initS
      s.cond = condE
      s.stepExpr = stepE
      s.thenStmt = body
      return s
    }

    if (this.isKw('delete')) {
      this.next()
      const target = this.parsePrimary(true)
      this.consumeStmtEnd()
      const s = new AwkStmt()
      s.kind = 'delete'
      s.expr = target
      return s
    }

    if (this.isKw('break') || this.isKw('continue') || this.isKw('next') || this.isKw('nextfile')) {
      const kw = this.next().value as 'break' | 'continue' | 'next' | 'nextfile'
      this.consumeStmtEnd()
      const s = new AwkStmt()
      s.kind = kw
      return s
    }

    if (this.isKw('exit')) {
      this.next()
      const s = new AwkStmt()
      s.kind = 'exit'
      if (this.peek().kind !== 'nl' && !this.isOp(';') && !this.isOp('}') && this.peek().kind !== 'eof') {
        s.expr = this.parseExpr(true)
      }
      this.consumeStmtEnd()
      return s
    }

    if (this.isKw('print') || this.isKw('printf')) {
      const isPrintf = this.next().value === 'printf'
      const s = new AwkStmt()
      s.kind = isPrintf ? 'printf' : 'print'
      // Special parenthesized form `print(a, b)` when followed by statement terminator or redir
      let parsedArgs = false
      if (this.isOp('(')) {
        const save = this.pos
        this.next()
        const tempArgs: AwkExpr[] = []
        if (!this.isOp(')')) {
          tempArgs.push(this.parseExpr(true))
          while (this.isOp(',')) {
            this.next()
            this.skipNl()
            tempArgs.push(this.parseExpr(true))
          }
        }
        if (this.isOp(')')) {
          this.next()
          const nxt = this.peek()
          if (nxt.kind === 'nl' || nxt.kind === 'eof' ||
            (nxt.kind === 'op' && (nxt.value === ';' || nxt.value === '}' || nxt.value === '>' || nxt.value === '>>'))) {
            s.args = tempArgs
            parsedArgs = true
          } else {
            this.pos = save
          }
        } else {
          this.pos = save
        }
      }
      if (!parsedArgs) {
        while (this.peek().kind !== 'nl' && this.peek().kind !== 'eof' &&
          !this.isOp(';') && !this.isOp('}') && !this.isOp('>') && !this.isOp('>>')) {
          s.args.push(this.parseExpr(false))
          if (this.isOp(',')) {
            this.next()
            this.skipNl()
          } else {
            break
          }
        }
      }
      if (this.isOp('>') || this.isOp('>>')) {
        s.redirOp = this.next().value as '>' | '>>'
        s.redirTarget = this.parseExpr(false)
      }
      this.consumeStmtEnd()
      return s
    }

    const expr = this.parseExpr(true)
    this.consumeStmtEnd()
    const s = new AwkStmt()
    s.kind = 'expr'
    s.expr = expr
    return s
  }

  private parseSimpleForClause(): AwkStmt {
    if (this.isKw('delete')) {
      this.next()
      const s = new AwkStmt()
      s.kind = 'delete'
      s.expr = this.parsePrimary(true)
      return s
    }
    const s = new AwkStmt()
    s.kind = 'expr'
    s.expr = this.parseExpr(true)
    return s
  }

  private parseExpr(allowGt: boolean): AwkExpr {
    return this.parseAssign(allowGt)
  }

  private parseAssign(allowGt: boolean): AwkExpr {
    const left = this.parseTernary(allowGt)
    const assignOps: string[] = ['=', '+=', '-=', '*=', '/=', '%=', '^=']
    if (this.peek().kind === 'op' && assignOps.includes(this.peek().value)) {
      const op = this.next().value
      const right = this.parseAssign(allowGt)
      const e = new AwkExpr()
      e.kind = 'assign'
      e.op = op
      e.left = left
      e.right = right
      return e
    }
    return left
  }

  private parseTernary(allowGt: boolean): AwkExpr {
    const cond = this.parseOr(allowGt)
    if (this.isOp('?')) {
      this.next()
      const t = this.parseExpr(allowGt)
      if (!this.isOp(':')) throw new Error('awk: 三元表达式缺少 ":"')
      this.next()
      const f = this.parseTernary(allowGt)
      const e = new AwkExpr()
      e.kind = 'ternary'
      e.left = cond
      e.right = t
      e.third = f
      return e
    }
    return cond
  }

  private parseOr(allowGt: boolean): AwkExpr {
    let left = this.parseAnd(allowGt)
    while (this.isOp('||')) {
      this.next()
      this.skipNl()
      const right = this.parseAnd(allowGt)
      const e = new AwkExpr()
      e.kind = 'binary'
      e.op = '||'
      e.left = left
      e.right = right
      left = e
    }
    return left
  }

  private parseAnd(allowGt: boolean): AwkExpr {
    let left = this.parseInArray(allowGt)
    while (this.isOp('&&')) {
      this.next()
      this.skipNl()
      const right = this.parseInArray(allowGt)
      const e = new AwkExpr()
      e.kind = 'binary'
      e.op = '&&'
      e.left = left
      e.right = right
      left = e
    }
    return left
  }

  private parseInArray(allowGt: boolean): AwkExpr {
    let left = this.parseMatch(allowGt)
    while (this.isKw('in')) {
      this.next()
      if (this.peek().kind !== 'ident') {
        throw new Error('awk: "in" 右侧必须是数组名')
      }
      const arrName = this.next().value
      const e = new AwkExpr()
      e.kind = 'in_array'
      e.strVal = arrName
      e.left = left
      left = e
    }
    return left
  }

  private parseMatch(allowGt: boolean): AwkExpr {
    let left = this.parseComparison(allowGt)
    while (this.isOp('~') || this.isOp('!~')) {
      const op = this.next().value
      const right = this.parseComparison(allowGt)
      const e = new AwkExpr()
      e.kind = 'binary'
      e.op = op
      e.left = left
      e.right = right
      left = e
    }
    return left
  }

  private parseComparison(allowGt: boolean): AwkExpr {
    let left = this.parseConcat(allowGt)
    while (this.peek().kind === 'op') {
      const op = this.peek().value
      if (op === '<' || op === '<=' || op === '==' || op === '!=' || op === '>=' || (allowGt && op === '>')) {
        this.next()
        const right = this.parseConcat(allowGt)
        const e = new AwkExpr()
        e.kind = 'binary'
        e.op = op
        e.left = left
        e.right = right
        left = e
      } else {
        break
      }
    }
    return left
  }

  private canStartConcatTerm(): boolean {
    const t = this.peek()
    if (t.kind === 'num' || t.kind === 'str') return true
    if (t.kind === 'ident') {
      const nonExprKw: string[] = ['in', 'if', 'else', 'while', 'do', 'for', 'break', 'continue', 'next', 'nextfile', 'exit', 'delete', 'print', 'printf', 'BEGIN', 'END']
      return !nonExprKw.includes(t.value)
    }
    if (t.kind === 'op') {
      return t.value === '$' || t.value === '(' || t.value === '!' || t.value === '++' || t.value === '--'
    }
    return false
  }

  private parseConcat(allowGt: boolean): AwkExpr {
    let left = this.parseAdd(allowGt)
    while (this.canStartConcatTerm()) {
      const right = this.parseAdd(allowGt)
      const e = new AwkExpr()
      e.kind = 'concat'
      e.left = left
      e.right = right
      left = e
    }
    return left
  }

  private parseAdd(allowGt: boolean): AwkExpr {
    let left = this.parseMul(allowGt)
    while (this.isOp('+') || this.isOp('-')) {
      const op = this.next().value
      const right = this.parseMul(allowGt)
      const e = new AwkExpr()
      e.kind = 'binary'
      e.op = op
      e.left = left
      e.right = right
      left = e
    }
    return left
  }

  private parseMul(allowGt: boolean): AwkExpr {
    let left = this.parsePow(allowGt)
    while (this.isOp('*') || this.isOp('/') || this.isOp('%')) {
      const op = this.next().value
      const right = this.parsePow(allowGt)
      const e = new AwkExpr()
      e.kind = 'binary'
      e.op = op
      e.left = left
      e.right = right
      left = e
    }
    return left
  }

  private parsePow(allowGt: boolean): AwkExpr {
    const base = this.parseUnary(allowGt)
    if (this.isOp('^') || this.isOp('**')) {
      this.next()
      const exp = this.parsePow(allowGt)
      const e = new AwkExpr()
      e.kind = 'binary'
      e.op = '^'
      e.left = base
      e.right = exp
      return e
    }
    return base
  }

  private parseUnary(allowGt: boolean): AwkExpr {
    if (this.isOp('++') || this.isOp('--')) {
      const op = this.next().value
      const target = this.parseUnary(allowGt)
      const e = new AwkExpr()
      e.kind = 'pre_inc'
      e.op = op
      e.left = target
      return e
    }
    if (this.isOp('+') || this.isOp('-') || this.isOp('!')) {
      const op = this.next().value
      const inner = this.parseUnary(allowGt)
      const e = new AwkExpr()
      e.kind = 'unary'
      e.op = op
      e.left = inner
      return e
    }
    return this.parsePostfix(allowGt)
  }

  private parsePostfix(allowGt: boolean): AwkExpr {
    let expr = this.parsePrimary(allowGt)
    if (this.isOp('++') || this.isOp('--')) {
      const op = this.next().value
      const e = new AwkExpr()
      e.kind = 'post_inc'
      e.op = op
      e.left = expr
      expr = e
    }
    return expr
  }

  private parsePrimary(allowGt: boolean): AwkExpr {
    const t = this.peek()
    if (this.isOp('(')) {
      this.next()
      // Check `(a, b) in arr` multi-key tuple
      const first = this.parseExpr(true)
      if (this.isOp(',')) {
        const items: AwkExpr[] = [first]
        while (this.isOp(',')) {
          this.next()
          items.push(this.parseExpr(true))
        }
        if (!this.isOp(')')) throw new Error('awk: 缺少 ")"')
        this.next()
        // Fold with SUBSEP
        const call = new AwkExpr()
        call.kind = 'call'
        call.strVal = '__subsep_join__'
        call.args = items
        return call
      }
      if (!this.isOp(')')) throw new Error('awk: 缺少 ")"')
      this.next()
      return first
    }

    if (this.isOp('$')) {
      this.next()
      const idx = this.parsePrimary(allowGt)
      const e = new AwkExpr()
      e.kind = 'field'
      e.left = idx
      return e
    }

    if (t.kind === 'num') {
      this.next()
      const e = new AwkExpr()
      e.kind = 'num'
      e.numVal = Number.parseFloat(t.value)
      return e
    }

    if (t.kind === 'str') {
      this.next()
      const e = new AwkExpr()
      e.kind = 'str'
      e.strVal = t.value
      return e
    }

    if (t.kind === 'regex') {
      this.next()
      const e = new AwkExpr()
      e.kind = 'regex'
      e.strVal = t.value
      return e
    }

    if (t.kind === 'ident') {
      const name = this.next().value
      if (name === 'getline') {
        const g = new AwkExpr()
        g.kind = 'getline'
        if (this.peek().kind === 'ident') {
          g.strVal = this.next().value
        }
        return g
      }
      // Function call `fn(...)`
      if (this.isOp('(')) {
        this.next()
        const call = new AwkExpr()
        call.kind = 'call'
        call.strVal = name
        if (!this.isOp(')')) {
          call.args.push(this.parseExpr(true))
          while (this.isOp(',')) {
            this.next()
            this.skipNl()
            call.args.push(this.parseExpr(true))
          }
        }
        if (!this.isOp(')')) throw new Error(`awk: 函数 ${name} 缺少 ")"`)
        this.next()
        return call
      }
      // Array subscript `arr[k1, k2]`
      if (this.isOp('[')) {
        this.next()
        const idx = new AwkExpr()
        idx.kind = 'index'
        idx.strVal = name
        idx.args.push(this.parseExpr(true))
        while (this.isOp(',')) {
          this.next()
          idx.args.push(this.parseExpr(true))
        }
        if (!this.isOp(']')) throw new Error(`awk: 数组 ${name} 缺少 "]"`)
        this.next()
        return idx
      }
      const v = new AwkExpr()
      v.kind = 'var'
      v.strVal = name
      return v
    }

    throw new Error(`awk 语法错误: 意外符号 '${t.value}'`)
  }
}

class AwkVal {
  private sVal: string = ''
  private nVal: number = 0
  readonly isNumeric: boolean
  readonly isNumericString: boolean

  constructor(sVal: string, nVal: number, isNumeric: boolean, isNumericString: boolean = false) {
    this.sVal = sVal
    this.nVal = nVal
    this.isNumeric = isNumeric
    this.isNumericString = isNumericString
  }

  static fromNum(n: number): AwkVal {
    const clean = Number.isFinite(n) ? n : 0
    return new AwkVal(formatAwkNumber(clean), clean, true, false)
  }

  static fromStr(s: string, fromInput: boolean = false): AwkVal {
    const trimmed = s.trim()
    const looksNum = fromInput && trimmed !== '' && /^[+-]?(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$/.test(trimmed)
    const n = Number.parseFloat(trimmed)
    return new AwkVal(s, Number.isNaN(n) ? 0 : n, false, looksNum)
  }

  static uninitialized(): AwkVal {
    return new AwkVal('', 0, false, true)
  }

  toStr(): string {
    return this.isNumeric ? formatAwkNumber(this.nVal) : this.sVal
  }

  toNum(): number {
    if (this.isNumeric) return this.nVal
    const m = /^\s*[+-]?(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[eE][+-]?[0-9]+)?/.exec(this.sVal)
    if (m === null) return 0
    const parsed = Number.parseFloat(m[0])
    return Number.isNaN(parsed) ? 0 : parsed
  }

  toBool(): boolean {
    if (this.isNumeric) return this.nVal !== 0
    return this.sVal !== ''
  }
}

function formatAwkNumber(n: number): string {
  if (Number.isInteger(n)) return `${n}`
  return `${Number(n.toPrecision(6))}`
}

class AwkRuntime {
  private vars: Map<string, AwkVal> = new Map()
  private arrays: Map<string, Map<string, AwkVal>> = new Map()
  private fields: string[] = []
  private line0: string = ''
  private stdoutChunks: string[] = []
  private truncatedRedirs: Set<string> = new Set()
  private recordCursor: number = 0
  private currentRecords: string[] = []
  readonly vfs: TerminalVirtualFs
  readonly cwd: string

  constructor(vfs: TerminalVirtualFs, cwd: string, env: Map<string, string>) {
    this.vfs = vfs
    this.cwd = cwd
    this.vars.set('FS', AwkVal.fromStr(' '))
    this.vars.set('OFS', AwkVal.fromStr(' '))
    this.vars.set('ORS', AwkVal.fromStr('\n'))
    this.vars.set('RS', AwkVal.fromStr('\n'))
    this.vars.set('SUBSEP', AwkVal.fromStr('\x1C'))
    this.vars.set('NR', AwkVal.fromNum(0))
    this.vars.set('FNR', AwkVal.fromNum(0))
    this.vars.set('NF', AwkVal.fromNum(0))
    this.vars.set('FILENAME', AwkVal.fromStr(''))
    this.vars.set('RSTART', AwkVal.fromNum(0))
    this.vars.set('RLENGTH', AwkVal.fromNum(-1))
    const envArr = new Map<string, AwkVal>()
    env.forEach((v: string, k: string) => envArr.set(k, AwkVal.fromStr(v, true)))
    this.arrays.set('ENVIRON', envArr)
  }

  setInitialVar(name: string, val: string): void {
    this.vars.set(name, AwkVal.fromStr(decodeAwkEscapes(val), true))
  }

  getVar(name: string): AwkVal {
    return this.vars.get(name) ?? AwkVal.uninitialized()
  }

  setVar(name: string, val: AwkVal): void {
    this.vars.set(name, val)
    if (name === 'NF') {
      const nf = Math.max(0, Math.trunc(val.toNum()))
      while (this.fields.length < nf) this.fields.push('')
      if (this.fields.length > nf) this.fields = this.fields.slice(0, nf)
      this.line0 = this.fields.join(this.getVar('OFS').toStr())
    }
  }

  getArray(name: string): Map<string, AwkVal> {
    let arr = this.arrays.get(name)
    if (arr === undefined) {
      arr = new Map<string, AwkVal>()
      this.arrays.set(name, arr)
    }
    return arr
  }

  loadRecord(rawRecord: string): void {
    this.line0 = rawRecord
    const fs = this.getVar('FS').toStr()
    if (rawRecord === '') {
      this.fields = []
    } else if (fs === ' ') {
      const trimmed = rawRecord.replace(/^[ \t\n]+|[ \t\n]+$/g, '')
      this.fields = trimmed === '' ? [] : trimmed.split(/[ \t\n]+/)
    } else if (fs === '') {
      this.fields = rawRecord.split('')
    } else if (fs.length === 1) {
      this.fields = rawRecord.split(fs)
    } else {
      this.fields = rawRecord.split(new RegExp(fs))
    }
    this.vars.set('NF', AwkVal.fromNum(this.fields.length))
  }

  getField(idx: number): AwkVal {
    const k = Math.trunc(idx)
    if (k <= 0) return AwkVal.fromStr(this.line0, true)
    if (k > this.fields.length) return AwkVal.uninitialized()
    return AwkVal.fromStr(this.fields[k - 1], true)
  }

  setField(idx: number, val: AwkVal): void {
    const k = Math.trunc(idx)
    if (k <= 0) {
      this.loadRecord(val.toStr())
      return
    }
    while (this.fields.length < k) this.fields.push('')
    this.fields[k - 1] = val.toStr()
    this.vars.set('NF', AwkVal.fromNum(this.fields.length))
    this.line0 = this.fields.join(this.getVar('OFS').toStr())
  }

  emitOutput(text: string, redirOp: '' | '>' | '>>', redirFile: string): void {
    if (redirOp === '') {
      this.stdoutChunks.push(text)
      return
    }
    let append = redirOp === '>>'
    if (redirOp === '>') {
      if (this.truncatedRedirs.has(redirFile)) {
        append = true
      } else {
        this.truncatedRedirs.add(redirFile)
        append = false
      }
    }
    this.vfs.writeText(redirFile, this.cwd, text, append)
  }

  getStdout(): string {
    return this.stdoutChunks.join('')
  }

  runInputStream(filename: string, content: string, rules: AwkRule[]): void {
    this.setVar('FILENAME', AwkVal.fromStr(filename))
    this.setVar('FNR', AwkVal.fromNum(0))
    const rs = this.getVar('RS').toStr()
    let records: string[]
    if (content === '') {
      records = []
    } else if (rs === '\n') {
      const normalized = content.replace(/\r\n/g, '\n')
      records = normalized.endsWith('\n')
        ? normalized.substring(0, normalized.length - 1).split('\n')
        : normalized.split('\n')
    } else if (rs === '') {
      const trimmed = content.replace(/\r\n/g, '\n').trim()
      records = trimmed === '' ? [] : trimmed.split(/\n{2,}/)
    } else {
      records = content.split(new RegExp(rs))
      if (records.length > 0 && records[records.length - 1] === '') {
        records.pop()
      }
    }

    this.currentRecords = records
    this.recordCursor = 0

    while (this.recordCursor < this.currentRecords.length) {
      const rec = this.currentRecords[this.recordCursor++]
      this.setVar('NR', AwkVal.fromNum(this.getVar('NR').toNum() + 1))
      this.setVar('FNR', AwkVal.fromNum(this.getVar('FNR').toNum() + 1))
      this.loadRecord(rec)

      for (let r = 0; r < rules.length; r++) {
        const rule = rules[r]
        if (rule.isBegin || rule.isEnd) continue
        let shouldRun = false
        if (rule.pattern1 === null) {
          shouldRun = true
        } else if (rule.pattern2 === null) {
          shouldRun = this.evalPattern(rule.pattern1)
        } else {
          if (!rule.inRange && this.evalPattern(rule.pattern1)) {
            rule.inRange = true
          }
          if (rule.inRange) {
            shouldRun = true
            if (this.evalPattern(rule.pattern2)) {
              rule.inRange = false
            }
          }
        }
        if (shouldRun && rule.action !== null) {
          try {
            this.execStmt(rule.action)
          } catch (sig) {
            if (sig instanceof AwkSignal) {
              if (sig.sigKind === 'next') break
              if (sig.sigKind === 'nextfile') return
            }
            throw (sig instanceof Error ? sig : new Error(`${sig}`))
          }
        }
      }
    }
  }

  private evalPattern(pat: AwkExpr): boolean {
    if (pat.kind === 'regex') {
      return new RegExp(pat.strVal).test(this.line0)
    }
    return this.evalExpr(pat).toBool()
  }

  execStmt(stmt: AwkStmt): void {
    switch (stmt.kind) {
      case 'block': {
        for (let i = 0; i < stmt.stmts.length; i++) {
          this.execStmt(stmt.stmts[i])
        }
        return
      }
      case 'expr': {
        if (stmt.expr !== null) this.evalExpr(stmt.expr)
        return
      }
      case 'if': {
        if (this.evalExpr(stmt.cond!).toBool()) {
          if (stmt.thenStmt !== null) this.execStmt(stmt.thenStmt)
        } else if (stmt.elseStmt !== null) {
          this.execStmt(stmt.elseStmt)
        }
        return
      }
      case 'while': {
        let steps = 0
        while (this.evalExpr(stmt.cond!).toBool()) {
          if (steps++ >= MAX_AWK_LOOP_STEPS) throw new Error('awk: 循环超过安全上限')
          try {
            if (stmt.thenStmt !== null) this.execStmt(stmt.thenStmt)
          } catch (sig) {
            if (sig instanceof AwkSignal && sig.sigKind === 'break') break
            if (sig instanceof AwkSignal && sig.sigKind === 'continue') continue
            throw (sig instanceof Error ? sig : new Error(`${sig}`))
          }
        }
        return
      }
      case 'do_while': {
        let steps = 0
        do {
          if (steps++ >= MAX_AWK_LOOP_STEPS) throw new Error('awk: 循环超过安全上限')
          try {
            if (stmt.thenStmt !== null) this.execStmt(stmt.thenStmt)
          } catch (sig) {
            if (sig instanceof AwkSignal && sig.sigKind === 'break') break
            if (sig instanceof AwkSignal && sig.sigKind === 'continue') continue
            throw (sig instanceof Error ? sig : new Error(`${sig}`))
          }
        } while (this.evalExpr(stmt.cond!).toBool())
        return
      }
      case 'for': {
        if (stmt.initStmt !== null) this.execStmt(stmt.initStmt)
        let steps = 0
        while (stmt.cond === null || this.evalExpr(stmt.cond).toBool()) {
          if (steps++ >= MAX_AWK_LOOP_STEPS) throw new Error('awk: 循环超过安全上限')
          let broke = false
          try {
            if (stmt.thenStmt !== null) this.execStmt(stmt.thenStmt)
          } catch (sig) {
            if (sig instanceof AwkSignal && sig.sigKind === 'break') broke = true
            else if (sig instanceof AwkSignal && sig.sigKind === 'continue') { /* continue */ }
            else throw (sig instanceof Error ? sig : new Error(`${sig}`))
          }
          if (broke) break
          if (stmt.stepExpr !== null) this.evalExpr(stmt.stepExpr)
        }
        return
      }
      case 'for_in': {
        const arr = this.arrays.get(stmt.arrayName)
        if (arr === undefined) return
        const keys = Array.from(arr.keys())
        for (let i = 0; i < keys.length; i++) {
          this.setVar(stmt.iterVar, AwkVal.fromStr(keys[i], true))
          try {
            if (stmt.thenStmt !== null) this.execStmt(stmt.thenStmt)
          } catch (sig) {
            if (sig instanceof AwkSignal && sig.sigKind === 'break') break
            if (sig instanceof AwkSignal && sig.sigKind === 'continue') continue
            throw (sig instanceof Error ? sig : new Error(`${sig}`))
          }
        }
        return
      }
      case 'delete': {
        const target = stmt.expr!
        if (target.kind === 'var') {
          this.arrays.delete(target.strVal)
        } else if (target.kind === 'index') {
          const arr = this.arrays.get(target.strVal)
          if (arr !== undefined) {
            arr.delete(this.evalArrayKey(target.args))
          }
        }
        return
      }
      case 'print': {
        const ofs = this.getVar('OFS').toStr()
        const ors = this.getVar('ORS').toStr()
        let out = ''
        if (stmt.args.length === 0) {
          out = `${this.line0}${ors}`
        } else {
          const parts: string[] = []
          for (let i = 0; i < stmt.args.length; i++) {
            parts.push(this.evalExpr(stmt.args[i]).toStr())
          }
          out = `${parts.join(ofs)}${ors}`
        }
        const targetFile = stmt.redirTarget !== null ? this.evalExpr(stmt.redirTarget).toStr() : ''
        this.emitOutput(out, stmt.redirOp, targetFile)
        return
      }
      case 'printf': {
        if (stmt.args.length === 0) return
        const fmt = this.evalExpr(stmt.args[0]).toStr()
        const vals: AwkVal[] = []
        for (let i = 1; i < stmt.args.length; i++) {
          vals.push(this.evalExpr(stmt.args[i]))
        }
        const rendered = formatAwkPrintf(fmt, vals)
        const targetFile = stmt.redirTarget !== null ? this.evalExpr(stmt.redirTarget).toStr() : ''
        this.emitOutput(rendered, stmt.redirOp, targetFile)
        return
      }
      case 'break':
        throw new AwkSignal('break')
      case 'continue':
        throw new AwkSignal('continue')
      case 'next':
        throw new AwkSignal('next')
      case 'nextfile':
        throw new AwkSignal('nextfile')
      case 'exit': {
        const code = stmt.expr !== null ? Math.trunc(this.evalExpr(stmt.expr).toNum()) : 0
        throw new AwkSignal('exit', code)
      }
    }
  }

  private evalArrayKey(args: AwkExpr[]): string {
    if (args.length === 1) return this.evalExpr(args[0]).toStr()
    const sep = this.getVar('SUBSEP').toStr()
    const parts: string[] = []
    for (let i = 0; i < args.length; i++) {
      parts.push(this.evalExpr(args[i]).toStr())
    }
    return parts.join(sep)
  }

  private readLValue(target: AwkExpr): AwkVal {
    if (target.kind === 'var') return this.getVar(target.strVal)
    if (target.kind === 'field') return this.getField(this.evalExpr(target.left!).toNum())
    if (target.kind === 'index') {
      const key = this.evalArrayKey(target.args)
      return this.getArray(target.strVal).get(key) ?? AwkVal.uninitialized()
    }
    throw new Error('awk: 无效左值')
  }

  private writeLValue(target: AwkExpr, val: AwkVal): void {
    if (target.kind === 'var') {
      this.setVar(target.strVal, val)
      return
    }
    if (target.kind === 'field') {
      this.setField(this.evalExpr(target.left!).toNum(), val)
      return
    }
    if (target.kind === 'index') {
      const key = this.evalArrayKey(target.args)
      this.getArray(target.strVal).set(key, val)
      return
    }
    throw new Error('awk: 无效赋值目标')
  }

  evalExpr(expr: AwkExpr): AwkVal {
    switch (expr.kind) {
      case 'num':
        return AwkVal.fromNum(expr.numVal)
      case 'str':
        return AwkVal.fromStr(expr.strVal, false)
      case 'regex':
        return AwkVal.fromNum(new RegExp(expr.strVal).test(this.line0) ? 1 : 0)
      case 'var':
        return this.getVar(expr.strVal)
      case 'field':
        return this.getField(this.evalExpr(expr.left!).toNum())
      case 'index': {
        const arr = this.getArray(expr.strVal)
        const key = this.evalArrayKey(expr.args)
        if (!arr.has(key)) {
          const uninit = AwkVal.uninitialized()
          arr.set(key, uninit)
          return uninit
        }
        return arr.get(key)!
      }
      case 'getline': {
        if (this.recordCursor >= this.currentRecords.length) {
          return AwkVal.fromNum(0)
        }
        const rec = this.currentRecords[this.recordCursor++]
        this.setVar('NR', AwkVal.fromNum(this.getVar('NR').toNum() + 1))
        this.setVar('FNR', AwkVal.fromNum(this.getVar('FNR').toNum() + 1))
        if (expr.strVal !== '') {
          this.setVar(expr.strVal, AwkVal.fromStr(rec, true))
        } else {
          this.loadRecord(rec)
        }
        return AwkVal.fromNum(1)
      }
      case 'unary': {
        const v = this.evalExpr(expr.left!)
        if (expr.op === '+') return AwkVal.fromNum(v.toNum())
        if (expr.op === '-') return AwkVal.fromNum(-v.toNum())
        return AwkVal.fromNum(v.toBool() ? 0 : 1)
      }
      case 'pre_inc': {
        const cur = this.readLValue(expr.left!).toNum()
        const nxt = AwkVal.fromNum(expr.op === '++' ? cur + 1 : cur - 1)
        this.writeLValue(expr.left!, nxt)
        return nxt
      }
      case 'post_inc': {
        const cur = this.readLValue(expr.left!).toNum()
        const nxt = AwkVal.fromNum(expr.op === '++' ? cur + 1 : cur - 1)
        this.writeLValue(expr.left!, nxt)
        return AwkVal.fromNum(cur)
      }
      case 'assign': {
        const rhs = this.evalExpr(expr.right!)
        if (expr.op === '=') {
          this.writeLValue(expr.left!, rhs)
          return rhs
        }
        const cur = this.readLValue(expr.left!).toNum()
        const r = rhs.toNum()
        let res = 0
        if (expr.op === '+=') res = cur + r
        else if (expr.op === '-=') res = cur - r
        else if (expr.op === '*=') res = cur * r
        else if (expr.op === '/=') res = cur / r
        else if (expr.op === '%=') res = cur % r
        else if (expr.op === '^=') res = Math.pow(cur, r)
        const val = AwkVal.fromNum(res)
        this.writeLValue(expr.left!, val)
        return val
      }
      case 'concat': {
        const l = this.evalExpr(expr.left!).toStr()
        const r = this.evalExpr(expr.right!).toStr()
        return AwkVal.fromStr(l + r, false)
      }
      case 'ternary': {
        return this.evalExpr(expr.left!).toBool()
          ? this.evalExpr(expr.right!)
          : this.evalExpr(expr.third!)
      }
      case 'in_array': {
        const k = this.evalExpr(expr.left!).toStr()
        const arr = this.arrays.get(expr.strVal)
        return AwkVal.fromNum(arr !== undefined && arr.has(k) ? 1 : 0)
      }
      case 'binary': {
        if (expr.op === '&&') {
          if (!this.evalExpr(expr.left!).toBool()) return AwkVal.fromNum(0)
          return AwkVal.fromNum(this.evalExpr(expr.right!).toBool() ? 1 : 0)
        }
        if (expr.op === '||') {
          if (this.evalExpr(expr.left!).toBool()) return AwkVal.fromNum(1)
          return AwkVal.fromNum(this.evalExpr(expr.right!).toBool() ? 1 : 0)
        }
        if (expr.op === '~' || expr.op === '!~') {
          const s = this.evalExpr(expr.left!).toStr()
          const pat = expr.right!.kind === 'regex' ? expr.right!.strVal : this.evalExpr(expr.right!).toStr()
          const matched = new RegExp(pat).test(s)
          return AwkVal.fromNum((expr.op === '~' ? matched : !matched) ? 1 : 0)
        }
        const lv = this.evalExpr(expr.left!)
        const rv = this.evalExpr(expr.right!)
        if (expr.op === '+') return AwkVal.fromNum(lv.toNum() + rv.toNum())
        if (expr.op === '-') return AwkVal.fromNum(lv.toNum() - rv.toNum())
        if (expr.op === '*') return AwkVal.fromNum(lv.toNum() * rv.toNum())
        if (expr.op === '/') {
          const d = rv.toNum()
          if (d === 0) throw new Error('awk: 除以 0')
          return AwkVal.fromNum(lv.toNum() / d)
        }
        if (expr.op === '%') {
          const d = rv.toNum()
          if (d === 0) throw new Error('awk: 模 0')
          return AwkVal.fromNum(lv.toNum() % d)
        }
        if (expr.op === '^') return AwkVal.fromNum(Math.pow(lv.toNum(), rv.toNum()))

        // Comparison: POSIX numeric vs string comparison rule
        const bothNum = (lv.isNumeric || lv.isNumericString) && (rv.isNumeric || rv.isNumericString)
        let cmp = 0
        if (bothNum) {
          const a = lv.toNum()
          const b = rv.toNum()
          cmp = a < b ? -1 : (a > b ? 1 : 0)
        } else {
          const a = lv.toStr()
          const b = rv.toStr()
          cmp = a < b ? -1 : (a > b ? 1 : 0)
        }
        if (expr.op === '==') return AwkVal.fromNum(cmp === 0 ? 1 : 0)
        if (expr.op === '!=') return AwkVal.fromNum(cmp !== 0 ? 1 : 0)
        if (expr.op === '<') return AwkVal.fromNum(cmp < 0 ? 1 : 0)
        if (expr.op === '<=') return AwkVal.fromNum(cmp <= 0 ? 1 : 0)
        if (expr.op === '>') return AwkVal.fromNum(cmp > 0 ? 1 : 0)
        if (expr.op === '>=') return AwkVal.fromNum(cmp >= 0 ? 1 : 0)
        return AwkVal.fromNum(0)
      }
      case 'call':
        return this.evalBuiltinCall(expr.strVal, expr.args)
    }
  }

  private evalBuiltinCall(name: string, args: AwkExpr[]): AwkVal {
    if (name === '__subsep_join__') {
      return AwkVal.fromStr(this.evalArrayKey(args), false)
    }
    if (name === 'length') {
      if (args.length === 0) return AwkVal.fromNum(this.line0.length)
      if (args[0].kind === 'var' && this.arrays.has(args[0].strVal)) {
        return AwkVal.fromNum(this.arrays.get(args[0].strVal)!.size)
      }
      return AwkVal.fromNum(this.evalExpr(args[0]).toStr().length)
    }
    if (name === 'substr') {
      const s = args.length > 0 ? this.evalExpr(args[0]).toStr() : ''
      const m = args.length > 1 ? Math.max(1, Math.trunc(this.evalExpr(args[1]).toNum())) : 1
      const start = m - 1
      if (args.length > 2) {
        const len = Math.max(0, Math.trunc(this.evalExpr(args[2]).toNum()))
        return AwkVal.fromStr(s.substring(start, start + len))
      }
      return AwkVal.fromStr(s.substring(start))
    }
    if (name === 'index') {
      const s = args.length > 0 ? this.evalExpr(args[0]).toStr() : ''
      const t = args.length > 1 ? this.evalExpr(args[1]).toStr() : ''
      const idx = s.indexOf(t)
      return AwkVal.fromNum(idx >= 0 ? idx + 1 : 0)
    }
    if (name === 'tolower') {
      return AwkVal.fromStr((args.length > 0 ? this.evalExpr(args[0]).toStr() : this.line0).toLowerCase())
    }
    if (name === 'toupper') {
      return AwkVal.fromStr((args.length > 0 ? this.evalExpr(args[0]).toStr() : this.line0).toUpperCase())
    }
    if (name === 'split') {
      if (args.length < 2 || args[1].kind !== 'var') {
        throw new Error('awk: split(s, arr [, fs]) 第二个参数必须是数组变量名')
      }
      const s = this.evalExpr(args[0]).toStr()
      const arrName = args[1].strVal
      const fs = args.length > 2
        ? (args[2].kind === 'regex' ? args[2].strVal : this.evalExpr(args[2]).toStr())
        : this.getVar('FS').toStr()
      const arr = new Map<string, AwkVal>()
      this.arrays.set(arrName, arr)
      let parts: string[]
      if (s === '') parts = []
      else if (fs === ' ') {
        const tr = s.trim()
        parts = tr === '' ? [] : tr.split(/[ \t\n]+/)
      } else if (fs === '') parts = s.split('')
      else if (fs.length === 1 && (args.length <= 2 || args[2].kind !== 'regex')) parts = s.split(fs)
      else parts = s.split(new RegExp(fs))
      for (let i = 0; i < parts.length; i++) {
        arr.set(`${i + 1}`, AwkVal.fromStr(parts[i], true))
      }
      return AwkVal.fromNum(parts.length)
    }
    if (name === 'sub' || name === 'gsub') {
      if (args.length < 2) throw new Error(`awk: ${name} 需要至少 2 个参数`)
      const pat = args[0].kind === 'regex' ? args[0].strVal : this.evalExpr(args[0]).toStr()
      const repSpec = this.evalExpr(args[1]).toStr()
      const targetExpr: AwkExpr = args.length > 2 ? args[2] : createField0Expr()
      const current = this.readLValue(targetExpr).toStr()
      const re = new RegExp(pat, name === 'gsub' ? 'g' : '')
      let count = 0
      const updated = current.replace(re, (matched: string): string => {
        count++
        return repSpec.replace(/\\&|&/g, (tok: string): string => tok === '\\&' ? '&' : matched)
      })
      this.writeLValue(targetExpr, AwkVal.fromStr(updated))
      return AwkVal.fromNum(count)
    }
    if (name === 'match') {
      const s = args.length > 0 ? this.evalExpr(args[0]).toStr() : ''
      const pat = args.length > 1
        ? (args[1].kind === 'regex' ? args[1].strVal : this.evalExpr(args[1]).toStr())
        : ''
      const m = new RegExp(pat).exec(s)
      if (m === null) {
        this.setVar('RSTART', AwkVal.fromNum(0))
        this.setVar('RLENGTH', AwkVal.fromNum(-1))
        return AwkVal.fromNum(0)
      }
      this.setVar('RSTART', AwkVal.fromNum(m.index + 1))
      this.setVar('RLENGTH', AwkVal.fromNum(m[0].length))
      return AwkVal.fromNum(m.index + 1)
    }
    if (name === 'sprintf') {
      if (args.length === 0) return AwkVal.fromStr('')
      const fmt = this.evalExpr(args[0]).toStr()
      const vals: AwkVal[] = []
      for (let i = 1; i < args.length; i++) vals.push(this.evalExpr(args[i]))
      return AwkVal.fromStr(formatAwkPrintf(fmt, vals))
    }
    if (name === 'int') return AwkVal.fromNum(Math.trunc(args.length > 0 ? this.evalExpr(args[0]).toNum() : 0))
    if (name === 'sqrt') return AwkVal.fromNum(Math.sqrt(args.length > 0 ? this.evalExpr(args[0]).toNum() : 0))
    if (name === 'sin') return AwkVal.fromNum(Math.sin(args.length > 0 ? this.evalExpr(args[0]).toNum() : 0))
    if (name === 'cos') return AwkVal.fromNum(Math.cos(args.length > 0 ? this.evalExpr(args[0]).toNum() : 0))
    if (name === 'atan2') {
      const y = args.length > 0 ? this.evalExpr(args[0]).toNum() : 0
      const x = args.length > 1 ? this.evalExpr(args[1]).toNum() : 0
      return AwkVal.fromNum(Math.atan2(y, x))
    }
    if (name === 'log') return AwkVal.fromNum(Math.log(args.length > 0 ? this.evalExpr(args[0]).toNum() : 1))
    if (name === 'exp') return AwkVal.fromNum(Math.exp(args.length > 0 ? this.evalExpr(args[0]).toNum() : 0))
    if (name === 'rand') return AwkVal.fromNum(Math.random())
    if (name === 'srand') return AwkVal.fromNum(1)
    if (name === 'systime') return AwkVal.fromNum(Math.floor(Date.now() / 1000))
    throw new Error(`awk: 未定义的函数 '${name}'`)
  }
}

function createField0Expr(): AwkExpr {
  const zero = new AwkExpr()
  zero.kind = 'num'
  zero.numVal = 0
  const f = new AwkExpr()
  f.kind = 'field'
  f.left = zero
  return f
}

function decodeAwkEscapes(raw: string): string {
  return raw
    .replace(/\\n/g, '\n')
    .replace(/\\t/g, '\t')
    .replace(/\\r/g, '\r')
    .replace(/\\\\/g, '\\')
}

export function formatAwkPrintf(fmt: string, vals: AwkVal[]): string {
  let argIdx = 0
  return fmt.replace(/%(-?\+?[0 ]?[0-9]*(?:\.[0-9]+)?)([sdifegxXoc%])/g,
    (_full: string, spec: string, conv: string): string => {
      if (conv === '%') return '%'
      const v = argIdx < vals.length ? vals[argIdx++] : AwkVal.uninitialized()
      let formatted = ''
      const dotIdx = spec.indexOf('.')
      const precision = dotIdx >= 0 ? Number.parseInt(spec.substring(dotIdx + 1), 10) : -1
      const widthPart = dotIdx >= 0 ? spec.substring(0, dotIdx) : spec
      const leftAlign = widthPart.includes('-')
      const zeroPad = !leftAlign && /^[-+]?0[0-9]/.test(widthPart)
      const plusSign = widthPart.includes('+')
      const widthMatch = /[1-9][0-9]*/.exec(widthPart)
      const width = widthMatch !== null ? Number.parseInt(widthMatch[0], 10) : 0

      if (conv === 's') {
        formatted = v.toStr()
        if (precision >= 0) formatted = formatted.substring(0, precision)
      } else if (conv === 'c') {
        if (v.isNumeric || v.isNumericString) {
          formatted = String.fromCharCode(Math.trunc(v.toNum()) & 0xFFFF)
        } else {
          const s = v.toStr()
          formatted = s.length > 0 ? s.charAt(0) : ''
        }
      } else if (conv === 'd' || conv === 'i') {
        const num = Math.trunc(v.toNum())
        formatted = (plusSign && num >= 0 ? '+' : '') + `${num}`
      } else if (conv === 'x' || conv === 'X') {
        const num = Math.trunc(v.toNum()) >>> 0
        formatted = conv === 'X' ? num.toString(16).toUpperCase() : num.toString(16)
      } else if (conv === 'o') {
        const num = Math.trunc(v.toNum()) >>> 0
        formatted = num.toString(8)
      } else if (conv === 'f') {
        const num = v.toNum()
        const p = precision >= 0 ? precision : 6
        formatted = (plusSign && num >= 0 ? '+' : '') + num.toFixed(p)
      } else if (conv === 'e') {
        const num = v.toNum()
        const p = precision >= 0 ? precision : 6
        formatted = (plusSign && num >= 0 ? '+' : '') + num.toExponential(p)
      } else {
        const num = v.toNum()
        const p = precision > 0 ? precision : 6
        formatted = (plusSign && num >= 0 ? '+' : '') + `${Number(num.toPrecision(p))}`
      }

      if (width > formatted.length) {
        const padLen = width - formatted.length
        if (leftAlign) {
          formatted = formatted + ' '.repeat(padLen)
        } else if (zeroPad && conv !== 's') {
          if (formatted.startsWith('-') || formatted.startsWith('+')) {
            formatted = formatted.charAt(0) + '0'.repeat(padLen) + formatted.substring(1)
          } else {
            formatted = '0'.repeat(padLen) + formatted
          }
        } else {
          formatted = ' '.repeat(padLen) + formatted
        }
      }
      return formatted
    })
}

export function executeAwkCommand(
  args: string[],
  stdinData: string,
  cwd: string,
  env: Map<string, string>,
  vfs: TerminalVirtualFs
): ShellCommandOutput {
  let fieldSep: string | null = null
  const varAssigns: string[] = []
  const programChunks: string[] = []
  let i = 0

  while (i < args.length) {
    const a = args[i]
    if (a === '--version' || a === '-Wversion') {
      return new ShellCommandOutput(0, 'GNU Awk 5.2.0 (XCube Virtual Sandbox)\n', '')
    }
    if (a === '--') {
      i++
      break
    }
    if (a === '-F') {
      if (i + 1 >= args.length) return new ShellCommandOutput(2, '', 'awk: -F 需要分隔符参数\n')
      fieldSep = args[i + 1]
      i += 2
      continue
    }
    if (a.startsWith('-F') && a.length > 2) {
      fieldSep = a.substring(2)
      i++
      continue
    }
    if (a === '-v') {
      if (i + 1 >= args.length) return new ShellCommandOutput(2, '', 'awk: -v 需要 var=val 参数\n')
      varAssigns.push(args[i + 1])
      i += 2
      continue
    }
    if (a.startsWith('-v') && a.length > 2) {
      varAssigns.push(a.substring(2))
      i++
      continue
    }
    if (a === '-f') {
      if (i + 1 >= args.length) return new ShellCommandOutput(2, '', 'awk: -f 需要脚本文件参数\n')
      try {
        programChunks.push(vfs.readText(args[i + 1], cwd))
      } catch (e) {
        return new ShellCommandOutput(2, '', `awk: 无法读取脚本 '${args[i + 1]}': ${e instanceof Error ? e.message : `${e}`}\n`)
      }
      i += 2
      continue
    }
    if (a.startsWith('-') && a !== '-') {
      i++
      continue
    }
    break
  }

  if (programChunks.length === 0) {
    if (i >= args.length) {
      return new ShellCommandOutput(2, '', 'awk: 缺少程序源码（用法: awk [选项] \'program\' [文件...]）\n')
    }
    programChunks.push(args[i])
    i++
  }

  const remaining = args.slice(i)
  let rules: AwkRule[]
  try {
    const toks = tokenizeAwk(programChunks.join('\n'))
    rules = new AwkParser(toks).parseProgram()
  } catch (e) {
    return new ShellCommandOutput(2, '', `awk: ${e instanceof Error ? e.message : `${e}`}\n`)
  }

  const rt = new AwkRuntime(vfs, cwd, env)
  if (fieldSep !== null) {
    rt.setInitialVar('FS', fieldSep)
  }
  for (let v = 0; v < varAssigns.length; v++) {
    const eq = varAssigns[v].indexOf('=')
    if (eq > 0) {
      rt.setInitialVar(varAssigns[v].substring(0, eq), varAssigns[v].substring(eq + 1))
    }
  }

  const hasNonBeginRules = rules.some((r: AwkRule): boolean => !r.isBegin)
  let exitCode = 0
  let exitedEarly = false

  try {
    // 1. BEGIN rules
    for (let r = 0; r < rules.length; r++) {
      if (rules[r].isBegin && rules[r].action !== null) {
        rt.execStmt(rules[r].action!)
      }
    }

    // 2. Input files / inline var=val / stdin
    if (hasNonBeginRules) {
      let processedAnyFile = false
      for (let f = 0; f < remaining.length; f++) {
        const item = remaining[f]
        const assignMatch = /^([A-Za-z_][A-Za-z0-9_]*)=([\s\S]*)$/.exec(item)
        if (assignMatch !== null && !vfs.exists(item, cwd)) {
          rt.setInitialVar(assignMatch[1], assignMatch[2])
          continue
        }
        processedAnyFile = true
        if (item === '-') {
          rt.runInputStream('-', stdinData, rules)
        } else {
          const content = vfs.readText(item, cwd)
          rt.runInputStream(item, content, rules)
        }
      }
      if (!processedAnyFile) {
        rt.runInputStream('', stdinData, rules)
      }
    }
  } catch (sig) {
    if (sig instanceof AwkSignal && sig.sigKind === 'exit') {
      exitCode = sig.exitCode
      exitedEarly = true
    } else {
      return new ShellCommandOutput(2, rt.getStdout(), `awk: ${sig instanceof Error ? sig.message : `${sig}`}\n`)
    }
  }

  // 3. END rules (in POSIX awk, `exit` inside BEGIN/main still runs END unless `exit` happens inside END!)
  try {
    for (let r = 0; r < rules.length; r++) {
      if (rules[r].isEnd && rules[r].action !== null) {
        rt.execStmt(rules[r].action!)
      }
    }
  } catch (sig) {
    if (sig instanceof AwkSignal && sig.sigKind === 'exit') {
      exitCode = sig.exitCode
    } else if (!exitedEarly) {
      return new ShellCommandOutput(2, rt.getStdout(), `awk: ${sig instanceof Error ? sig.message : `${sig}`}\n`)
    }
  }

  return new ShellCommandOutput(exitCode, rt.getStdout(), '')
}
