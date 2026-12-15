import { util } from '@kit.ArkTS'
import { formatJsonStringToYaml, parseYamlDocsToJsonStrings } from '../../utils/TerminalCodecBridge'
import { ShellCommandOutput } from './PosixShellEngine'
import { TerminalVirtualFs } from './TerminalVirtualFs'

export type JqJson = null | boolean | number | string | JqJson[] | Record<string, Object>

class JqTok {
  kind: 'num' | 'str' | 'ident' | 'var' | 'fmt' | 'op' | 'eof' = 'eof'
  val: string = ''

  constructor(kind: 'num' | 'str' | 'ident' | 'var' | 'fmt' | 'op' | 'eof', val: string) {
    this.kind = kind
    this.val = val
  }
}

class JqObjEntry {
  keyExpr: JqAst | null = null
  keyLiteral: string = ''
  valExpr: JqAst | null = null
}

class JqElifArm {
  cond: JqAst
  thenExpr: JqAst

  constructor(cond: JqAst, thenExpr: JqAst) {
    this.cond = cond
    this.thenExpr = thenExpr
  }
}

class JqAst {
  kind:
    'identity' | 'recurse' | 'literal' | 'var' | 'field' | 'index' | 'slice' | 'iter' |
    'optional' | 'pipe' | 'comma' | 'array' | 'object' | 'unary' | 'binary' | 'assign' |
    'if' | 'try' | 'bind' | 'reduce' | 'call' | 'format' = 'identity'
  litVal: JqJson = null
  name: string = ''
  op: string = ''
  optional: boolean = false
  left: JqAst | null = null
  right: JqAst | null = null
  third: JqAst | null = null
  elifArms: JqElifArm[] = []
  args: JqAst[] = []
  objEntries: JqObjEntry[] = []
}

function tokenizeJq(src: string): JqTok[] {
  const toks: JqTok[] = []
  let i = 0
  const n = src.length
  while (i < n) {
    const ch = src.charAt(i)
    if (ch === ' ' || ch === '\t' || ch === '\n' || ch === '\r') {
      i++
      continue
    }
    if (ch === '#') {
      while (i < n && src.charAt(i) !== '\n') i++
      continue
    }
    if (ch === '"' || ch === '\'') {
      // Support both double-quoted JSON strings (with \(...) interpolation) and single-quoted convenience
      const q = ch
      i++
      let s = ''
      const interpParts: JqTok[][] = []
      let hasInterp = false
      while (i < n && src.charAt(i) !== q) {
        if (src.charAt(i) === '\\' && i + 1 < n) {
          const nxt = src.charAt(i + 1)
          if (q === '"' && nxt === '(') {
            hasInterp = true
            interpParts.push([new JqTok('str', s)])
            s = ''
            i += 2
            let depth = 1
            const exprStart = i
            while (i < n && depth > 0) {
              const ic = src.charAt(i)
              if (ic === '"' || ic === '\'') {
                const iq = ic
                i++
                while (i < n && src.charAt(i) !== iq) {
                  if (src.charAt(i) === '\\' && i + 1 < n) i += 2
                  else i++
                }
                if (i < n) i++
                continue
              }
              if (ic === '(') depth++
              else if (ic === ')') {
                depth--
                if (depth === 0) break
              }
              i++
            }
            const innerSrc = src.substring(exprStart, i)
            if (i < n && src.charAt(i) === ')') i++
            const innerToks = tokenizeJq(innerSrc).filter((tk: JqTok): boolean => tk.kind !== 'eof')
            const wrapped: JqTok[] = [new JqTok('op', '('), new JqTok('op', '(')]
              .concat(innerToks)
              .concat([new JqTok('op', ')'), new JqTok('op', '|'), new JqTok('ident', 'tostring'), new JqTok('op', ')')])
            interpParts.push(wrapped)
            continue
          }
          if (nxt === 'n') s += '\n'
          else if (nxt === 't') s += '\t'
          else if (nxt === 'r') s += '\r'
          else if (nxt === '\\' || nxt === '"' || nxt === '\'' || nxt === '/') s += nxt
          else if (nxt === 'u' && i + 5 < n) {
            const hex = src.substring(i + 2, i + 6)
            if (/^[0-9a-fA-F]{4}$/.test(hex)) {
              s += String.fromCharCode(Number.parseInt(hex, 16))
              i += 6
              continue
            }
            s += '\\u'
          } else s += `\\${nxt}`
          i += 2
          continue
        }
        s += src.charAt(i)
        i++
      }
      if (i < n) i++
      if (!hasInterp) {
        toks.push(new JqTok('str', s))
      } else {
        if (s !== '' || interpParts.length === 0) {
          interpParts.push([new JqTok('str', s)])
        }
        toks.push(new JqTok('op', '('))
        for (let p = 0; p < interpParts.length; p++) {
          if (p > 0) toks.push(new JqTok('op', '+'))
          const segToks = interpParts[p]
          for (let tIdx = 0; tIdx < segToks.length; tIdx++) {
            toks.push(segToks[tIdx])
          }
        }
        toks.push(new JqTok('op', ')'))
      }
      continue
    }
    const numM = /^(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[eE][+-]?[0-9]+)?/.exec(src.substring(i))
    if (numM !== null && !(ch === '.' && (i + 1 >= n || src.charAt(i + 1) < '0' || src.charAt(i + 1) > '9'))) {
      toks.push(new JqTok('num', numM[0]))
      i += numM[0].length
      continue
    }
    if (ch === '$' && i + 1 < n && /[A-Za-z_]/.test(src.charAt(i + 1))) {
      const m = /^\$[A-Za-z_][A-Za-z0-9_]*/.exec(src.substring(i))!
      toks.push(new JqTok('var', m[0].substring(1)))
      i += m[0].length
      continue
    }
    if (ch === '@' && i + 1 < n && /[A-Za-z_]/.test(src.charAt(i + 1))) {
      const m = /^@[A-Za-z_][A-Za-z0-9_]*/.exec(src.substring(i))!
      toks.push(new JqTok('fmt', m[0]))
      i += m[0].length
      continue
    }
    const idM = /^[A-Za-z_][A-Za-z0-9_]*/.exec(src.substring(i))
    if (idM !== null) {
      toks.push(new JqTok('ident', idM[0]))
      i += idM[0].length
      continue
    }
    const multi: string[] = ['..', '//=', '|=', '+=', '-=', '*=', '/=', '%=', '//', '==', '!=', '<=', '>=']
    let hit = ''
    for (let k = 0; k < multi.length; k++) {
      if (src.startsWith(multi[k], i)) {
        hit = multi[k]
        break
      }
    }
    if (hit !== '') {
      toks.push(new JqTok('op', hit))
      i += hit.length
      continue
    }
    toks.push(new JqTok('op', ch))
    i++
  }
  toks.push(new JqTok('eof', ''))
  return toks
}

class JqParser {
  private toks: JqTok[]
  private pos: number = 0

  constructor(toks: JqTok[]) {
    this.toks = toks
  }

  private peek(off: number = 0): JqTok {
    const idx = this.pos + off
    return idx < this.toks.length ? this.toks[idx] : this.toks[this.toks.length - 1]
  }

  private next(): JqTok {
    const t = this.peek()
    if (this.pos < this.toks.length - 1) this.pos++
    return t
  }

  private isOp(v: string, off: number = 0): boolean {
    return this.peek(off).kind === 'op' && this.peek(off).val === v
  }

  private isKw(v: string, off: number = 0): boolean {
    return this.peek(off).kind === 'ident' && this.peek(off).val === v
  }

  parse(): JqAst {
    if (this.peek().kind === 'eof') {
      const id = new JqAst()
      id.kind = 'identity'
      return id
    }
    const ast = this.parsePipe()
    if (this.peek().kind !== 'eof') {
      throw new Error(`jq 语法错误: 未预期的 '${this.peek().val}'`)
    }
    return ast
  }

  private parsePipe(): JqAst {
    let left = this.parseComma()
    if (this.isKw('as') && this.peek(1).kind === 'var') {
      this.next() // as
      const varName = this.next().val
      if (!this.isOp('|')) throw new Error('jq: "as $var" 后需要 "|"')
      this.next()
      const body = this.parsePipe()
      const b = new JqAst()
      b.kind = 'bind'
      b.name = varName
      b.left = left
      b.right = body
      return b
    }
    while (this.isOp('|')) {
      this.next()
      const right = this.parsePipe()
      const p = new JqAst()
      p.kind = 'pipe'
      p.left = left
      p.right = right
      return p
    }
    return left
  }

  private parseComma(): JqAst {
    let left = this.parseNoComma()
    while (this.isOp(',')) {
      this.next()
      const right = this.parseNoComma()
      const c = new JqAst()
      c.kind = 'comma'
      c.left = left
      c.right = right
      left = c
    }
    return left
  }

  private parseNoComma(): JqAst {
    return this.parseAssign()
  }

  private parseAssign(): JqAst {
    const left = this.parseAlt()
    const ops: string[] = ['=', '|=', '+=', '-=', '*=', '/=', '%=', '//=']
    if (this.peek().kind === 'op' && ops.includes(this.peek().val)) {
      const op = this.next().val
      const right = this.parseAssign()
      const a = new JqAst()
      a.kind = 'assign'
      a.op = op
      a.left = left
      a.right = right
      return a
    }
    return left
  }

  private parseAlt(): JqAst {
    let left = this.parseOr()
    while (this.isOp('//')) {
      this.next()
      const right = this.parseOr()
      const b = new JqAst()
      b.kind = 'binary'
      b.op = '//'
      b.left = left
      b.right = right
      left = b
    }
    return left
  }

  private parseOr(): JqAst {
    let left = this.parseAnd()
    while (this.isKw('or')) {
      this.next()
      const right = this.parseAnd()
      const b = new JqAst()
      b.kind = 'binary'
      b.op = 'or'
      b.left = left
      b.right = right
      left = b
    }
    return left
  }

  private parseAnd(): JqAst {
    let left = this.parseCmp()
    while (this.isKw('and')) {
      this.next()
      const right = this.parseCmp()
      const b = new JqAst()
      b.kind = 'binary'
      b.op = 'and'
      b.left = left
      b.right = right
      left = b
    }
    return left
  }

  private parseCmp(): JqAst {
    let left = this.parseAdd()
    const ops: string[] = ['==', '!=', '<', '<=', '>', '>=']
    while (this.peek().kind === 'op' && ops.includes(this.peek().val)) {
      const op = this.next().val
      const right = this.parseAdd()
      const b = new JqAst()
      b.kind = 'binary'
      b.op = op
      b.left = left
      b.right = right
      left = b
    }
    return left
  }

  private parseAdd(): JqAst {
    let left = this.parseMul()
    while (this.isOp('+') || this.isOp('-')) {
      const op = this.next().val
      const right = this.parseMul()
      const b = new JqAst()
      b.kind = 'binary'
      b.op = op
      b.left = left
      b.right = right
      left = b
    }
    return left
  }

  private parseMul(): JqAst {
    let left = this.parseUnary()
    while (this.isOp('*') || this.isOp('/') || this.isOp('%')) {
      const op = this.next().val
      const right = this.parseUnary()
      const b = new JqAst()
      b.kind = 'binary'
      b.op = op
      b.left = left
      b.right = right
      left = b
    }
    return left
  }

  private parseUnary(): JqAst {
    if (this.isOp('-')) {
      this.next()
      const u = new JqAst()
      u.kind = 'unary'
      u.op = '-'
      u.left = this.parseUnary()
      return u
    }
    return this.parsePostfix()
  }

  private parsePostfix(): JqAst {
    let expr = this.parsePrimary()
    while (true) {
      if (this.isOp('?')) {
        this.next()
        if (expr.kind === 'field' || expr.kind === 'index' || expr.kind === 'iter' || expr.kind === 'slice') {
          expr.optional = true
        } else {
          const opt = new JqAst()
          opt.kind = 'optional'
          opt.left = expr
          expr = opt
        }
        continue
      }
      if (this.isOp('.')) {
        this.next()
        if (this.peek().kind === 'ident' || this.peek().kind === 'str') {
          const fname = this.next().val
          const f = new JqAst()
          f.kind = 'field'
          f.name = fname
          f.left = expr
          expr = f
          continue
        }
        throw new Error('jq: "." 后需要字段名')
      }
      if (this.isOp('[')) {
        expr = this.parseBracketSuffix(expr)
        continue
      }
      break
    }
    return expr
  }

  private parseBracketSuffix(base: JqAst): JqAst {
    this.next() // '['
    if (this.isOp(']')) {
      this.next()
      const it = new JqAst()
      it.kind = 'iter'
      it.left = base
      return it
    }
    if (this.isOp(':')) {
      this.next()
      const endE = this.isOp(']') ? null : this.parsePipe()
      if (!this.isOp(']')) throw new Error('jq: 切片缺少 "]"')
      this.next()
      const sl = new JqAst()
      sl.kind = 'slice'
      sl.left = base
      sl.right = null
      sl.third = endE
      return sl
    }
    const idxOrStart = this.parsePipe()
    if (this.isOp(':')) {
      this.next()
      const endE = this.isOp(']') ? null : this.parsePipe()
      if (!this.isOp(']')) throw new Error('jq: 切片缺少 "]"')
      this.next()
      const sl = new JqAst()
      sl.kind = 'slice'
      sl.left = base
      sl.right = idxOrStart
      sl.third = endE
      return sl
    }
    if (!this.isOp(']')) throw new Error('jq: 索引缺少 "]"')
    this.next()
    const idx = new JqAst()
    idx.kind = 'index'
    idx.left = base
    idx.right = idxOrStart
    return idx
  }

  private parsePrimary(): JqAst {
    const t = this.peek()

    if (this.isOp('..')) {
      this.next()
      const rec = new JqAst()
      rec.kind = 'recurse'
      return rec
    }

    if (this.isOp('.')) {
      this.next()
      const id = new JqAst()
      id.kind = 'identity'
      if (this.peek().kind === 'ident' || this.peek().kind === 'str') {
        const fname = this.next().val
        const f = new JqAst()
        f.kind = 'field'
        f.name = fname
        f.left = id
        return f
      }
      if (this.isOp('[')) {
        return this.parseBracketSuffix(id)
      }
      return id
    }

    if (this.isOp('(')) {
      this.next()
      const inner = this.parsePipe()
      if (!this.isOp(')')) throw new Error('jq: 缺少闭合 ")"')
      this.next()
      return inner
    }

    if (this.isOp('[')) {
      this.next()
      const arr = new JqAst()
      arr.kind = 'array'
      if (!this.isOp(']')) {
        arr.left = this.parsePipe()
      }
      if (!this.isOp(']')) throw new Error('jq: 数组构造缺少 "]"')
      this.next()
      return arr
    }

    if (this.isOp('{')) {
      this.next()
      const obj = new JqAst()
      obj.kind = 'object'
      while (!this.isOp('}') && this.peek().kind !== 'eof') {
        const entry = new JqObjEntry()
        if (this.isOp('(')) {
          this.next()
          entry.keyExpr = this.parsePipe()
          if (!this.isOp(')')) throw new Error('jq: 动态键名缺少 ")"')
          this.next()
          if (!this.isOp(':')) throw new Error('jq: 动态键名后需要 ":"')
          this.next()
          entry.valExpr = this.parseObjValExpr()
        } else if (this.peek().kind === 'str') {
          const k = this.next().val
          entry.keyLiteral = k
          if (this.isOp(':')) {
            this.next()
            entry.valExpr = this.parseObjValExpr()
          } else {
            const f = new JqAst()
            f.kind = 'field'
            f.name = k
            const id = new JqAst()
            id.kind = 'identity'
            f.left = id
            entry.valExpr = f
          }
        } else if (this.peek().kind === 'ident') {
          const k = this.next().val
          entry.keyLiteral = k
          if (this.isOp(':')) {
            this.next()
            entry.valExpr = this.parseObjValExpr()
          } else {
            const f = new JqAst()
            f.kind = 'field'
            f.name = k
            const id = new JqAst()
            id.kind = 'identity'
            f.left = id
            entry.valExpr = f
          }
        } else if (this.peek().kind === 'var') {
          const vn = this.next().val
          entry.keyLiteral = vn
          const vAst = new JqAst()
          vAst.kind = 'var'
          vAst.name = vn
          entry.valExpr = vAst
        } else {
          throw new Error(`jq: 对象字面量键无效 '${this.peek().val}'`)
        }
        obj.objEntries.push(entry)
        if (this.isOp(',')) {
          this.next()
        } else {
          break
        }
      }
      if (!this.isOp('}')) throw new Error('jq: 对象构造缺少 "}"')
      this.next()
      return obj
    }

    if (t.kind === 'num') {
      this.next()
      const lit = new JqAst()
      lit.kind = 'literal'
      lit.litVal = Number.parseFloat(t.val)
      return lit
    }

    if (t.kind === 'str') {
      this.next()
      const lit = new JqAst()
      lit.kind = 'literal'
      lit.litVal = t.val
      return lit
    }

    if (t.kind === 'var') {
      this.next()
      const v = new JqAst()
      v.kind = 'var'
      v.name = t.val
      return v
    }

    if (t.kind === 'fmt') {
      this.next()
      const f = new JqAst()
      f.kind = 'format'
      f.name = t.val
      return f
    }

    if (t.kind === 'ident') {
      if (t.val === 'null' || t.val === 'true' || t.val === 'false') {
        this.next()
        const lit = new JqAst()
        lit.kind = 'literal'
        lit.litVal = t.val === 'null' ? null : (t.val === 'true')
        return lit
      }
      if (t.val === 'if') {
        this.next()
        const node = new JqAst()
        node.kind = 'if'
        node.left = this.parsePipe()
        if (!this.isKw('then')) throw new Error('jq: if 缺少 then')
        this.next()
        node.right = this.parsePipe()
        while (this.isKw('elif')) {
          this.next()
          const ec = this.parsePipe()
          if (!this.isKw('then')) throw new Error('jq: elif 缺少 then')
          this.next()
          const et = this.parsePipe()
          node.elifArms.push(new JqElifArm(ec, et))
        }
        if (this.isKw('else')) {
          this.next()
          node.third = this.parsePipe()
        }
        if (!this.isKw('end')) throw new Error('jq: if 缺少 end')
        this.next()
        return node
      }
      if (t.val === 'try') {
        this.next()
        const node = new JqAst()
        node.kind = 'try'
        node.left = this.parsePostfix()
        if (this.isKw('catch')) {
          this.next()
          node.right = this.parsePostfix()
        }
        return node
      }
      if (t.val === 'reduce') {
        this.next()
        const gen = this.parseNoComma()
        if (!this.isKw('as') || this.peek(1).kind !== 'var') {
          throw new Error('jq: reduce 需要 "as $var"')
        }
        this.next()
        const vName = this.next().val
        if (!this.isOp('(')) throw new Error('jq: reduce 需要 "(init; update)"')
        this.next()
        const initE = this.parsePipe()
        if (!this.isOp(';')) throw new Error('jq: reduce 缺少 ";"')
        this.next()
        const updE = this.parsePipe()
        if (!this.isOp(')')) throw new Error('jq: reduce 缺少 ")"')
        this.next()
        const node = new JqAst()
        node.kind = 'reduce'
        node.name = vName
        node.left = gen
        node.right = initE
        node.third = updE
        return node
      }

      const fnName = this.next().val
      const call = new JqAst()
      call.kind = 'call'
      call.name = fnName
      if (this.isOp('(')) {
        this.next()
        if (!this.isOp(')')) {
          call.args.push(this.parsePipe())
          while (this.isOp(';')) {
            this.next()
            call.args.push(this.parsePipe())
          }
        }
        if (!this.isOp(')')) throw new Error(`jq: 函数 ${fnName} 缺少 ")"`)
        this.next()
      }
      return call
    }

    throw new Error(`jq 语法错误: 无法识别 '${t.val}'`)
  }

  private parseObjValExpr(): JqAst {
    // Inside `{ k: expr }`, `,` separates object fields while `|` is allowed inside expr unless parenthesized
    let left = this.parseNoComma()
    while (this.isOp('|')) {
      this.next()
      const right = this.parseNoComma()
      const p = new JqAst()
      p.kind = 'pipe'
      p.left = left
      p.right = right
      left = p
    }
    return left
  }
}

// ---- JQ Evaluator ----

function isJqObject(v: JqJson): boolean {
  return v !== null && typeof v === 'object' && !Array.isArray(v)
}

function asJqRecord(v: JqJson): Record<string, Object> {
  return v as Record<string, Object>
}

function cloneJqJson(v: JqJson): JqJson {
  if (v === null || typeof v !== 'object') return v
  if (Array.isArray(v)) {
    const out: JqJson[] = []
    for (let i = 0; i < v.length; i++) out.push(cloneJqJson(v[i]))
    return out
  }
  const src = asJqRecord(v)
  const dst: Record<string, Object> = {}
  const keys = Object.keys(src)
  for (let i = 0; i < keys.length; i++) {
    const k = keys[i]
    dst[k] = cloneJqJson(src[k] as JqJson) as Object
  }
  return dst
}

function jqTruthy(v: JqJson): boolean {
  return v !== null && v !== false
}

function jqTypeRank(v: JqJson): number {
  if (v === null) return 0
  if (v === false) return 1
  if (v === true) return 2
  if (typeof v === 'number') return 3
  if (typeof v === 'string') return 4
  if (Array.isArray(v)) return 5
  return 6
}

function jqCompare(a: JqJson, b: JqJson): number {
  const ra = jqTypeRank(a)
  const rb = jqTypeRank(b)
  if (ra !== rb) return ra - rb
  if (a === null || typeof a === 'boolean') return 0
  if (typeof a === 'number' && typeof b === 'number') return a < b ? -1 : (a > b ? 1 : 0)
  if (typeof a === 'string' && typeof b === 'string') return a < b ? -1 : (a > b ? 1 : 0)
  if (Array.isArray(a) && Array.isArray(b)) {
    const len = Math.min(a.length, b.length)
    for (let i = 0; i < len; i++) {
      const c = jqCompare(a[i], b[i])
      if (c !== 0) return c
    }
    return a.length - b.length
  }
  const oa = asJqRecord(a)
  const ob = asJqRecord(b)
  const ka = Object.keys(oa).sort()
  const kb = Object.keys(ob).sort()
  const kCmp = jqCompare(ka, kb)
  if (kCmp !== 0) return kCmp
  for (let i = 0; i < ka.length; i++) {
    const c = jqCompare(oa[ka[i]] as JqJson, ob[ka[i]] as JqJson)
    if (c !== 0) return c
  }
  return 0
}

function jqContains(hay: JqJson, needle: JqJson): boolean {
  if (jqTypeRank(hay) !== jqTypeRank(needle)) return false
  if (typeof hay === 'string' && typeof needle === 'string') return hay.includes(needle)
  if (Array.isArray(hay) && Array.isArray(needle)) {
    for (let i = 0; i < needle.length; i++) {
      let ok = false
      for (let j = 0; j < hay.length; j++) {
        if (jqContains(hay[j], needle[i])) { ok = true; break }
      }
      if (!ok) return false
    }
    return true
  }
  if (isJqObject(hay) && isJqObject(needle)) {
    const oh = asJqRecord(hay)
    const on = asJqRecord(needle)
    const keys = Object.keys(on)
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i]
      if (!Object.keys(oh).includes(k) || !jqContains(oh[k] as JqJson, on[k] as JqJson)) {
        return false
      }
    }
    return true
  }
  return jqCompare(hay, needle) === 0
}

function jqAddValues(a: JqJson, b: JqJson): JqJson {
  if (a === null) return cloneJqJson(b)
  if (b === null) return cloneJqJson(a)
  if (typeof a === 'number' && typeof b === 'number') return a + b
  if (typeof a === 'string' && typeof b === 'string') return a + b
  if (Array.isArray(a) && Array.isArray(b)) return a.concat(b)
  if (isJqObject(a) && isJqObject(b)) {
    const out = cloneJqJson(a) as Record<string, Object>
    const ob = asJqRecord(b)
    const keys = Object.keys(ob)
    for (let i = 0; i < keys.length; i++) {
      out[keys[i]] = cloneJqJson(ob[keys[i]] as JqJson) as Object
    }
    return out
  }
  throw new Error('jq: 类型不支持 "+" 运算')
}

function jqDeepMerge(a: JqJson, b: JqJson): JqJson {
  if (isJqObject(a) && isJqObject(b)) {
    const out = cloneJqJson(a) as Record<string, Object>
    const ob = asJqRecord(b)
    const keys = Object.keys(ob)
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i]
      if (Object.keys(out).includes(k) && isJqObject(out[k] as JqJson) && isJqObject(ob[k] as JqJson)) {
        out[k] = jqDeepMerge(out[k] as JqJson, ob[k] as JqJson) as Object
      } else {
        out[k] = cloneJqJson(ob[k] as JqJson) as Object
      }
    }
    return out
  }
  if (typeof a === 'number' && typeof b === 'number') return a * b
  if (typeof a === 'string' && typeof b === 'number') {
    return b <= 0 ? null : a.repeat(Math.trunc(b))
  }
  throw new Error('jq: 类型不支持 "*" 运算')
}

function evalJq(node: JqAst, input: JqJson, envVars: Map<string, JqJson>, osEnv: Map<string, string>): JqJson[] {
  switch (node.kind) {
    case 'identity':
      return [input]
    case 'recurse': {
      const out: JqJson[] = []
      const walk = (v: JqJson): void => {
        out.push(v)
        if (Array.isArray(v)) {
          for (let i = 0; i < v.length; i++) walk(v[i])
        } else if (isJqObject(v)) {
          const rec = asJqRecord(v)
          const ks = Object.keys(rec)
          for (let i = 0; i < ks.length; i++) walk(rec[ks[i]] as JqJson)
        }
      }
      walk(input)
      return out
    }
    case 'literal':
      return [cloneJqJson(node.litVal)]
    case 'var': {
      if (node.name === 'ENV') {
        const eObj: Record<string, Object> = {}
        osEnv.forEach((val: string, key: string) => { eObj[key] = val })
        return [eObj]
      }
      if (!envVars.has(node.name)) throw new Error(`jq: 未定义变量 $${node.name}`)
      return [cloneJqJson(envVars.get(node.name)!)]
    }
    case 'field': {
      const bases = evalJq(node.left!, input, envVars, osEnv)
      const out: JqJson[] = []
      for (let i = 0; i < bases.length; i++) {
        const b = bases[i]
        if (b === null) {
          out.push(null)
        } else if (isJqObject(b)) {
          const rec = asJqRecord(b)
          out.push(Object.keys(rec).includes(node.name) ? (rec[node.name] as JqJson) : null)
        } else if (!node.optional) {
          throw new Error(`jq: 无法在非对象类型上索引字段 '${node.name}'`)
        }
      }
      return out
    }
    case 'index': {
      const bases = evalJq(node.left!, input, envVars, osEnv)
      const out: JqJson[] = []
      for (let i = 0; i < bases.length; i++) {
        const b = bases[i]
        const keys = evalJq(node.right!, input, envVars, osEnv)
        for (let k = 0; k < keys.length; k++) {
          const key = keys[k]
          if (b === null) {
            out.push(null)
          } else if (Array.isArray(b) && typeof key === 'number') {
            const idx = key < 0 ? b.length + Math.trunc(key) : Math.trunc(key)
            out.push(idx >= 0 && idx < b.length ? b[idx] : null)
          } else if (isJqObject(b) && typeof key === 'string') {
            const rec = asJqRecord(b)
            out.push(Object.keys(rec).includes(key) ? (rec[key] as JqJson) : null)
          } else if (!node.optional) {
            throw new Error('jq: 索引类型不匹配')
          }
        }
      }
      return out
    }
    case 'slice': {
      const bases = evalJq(node.left!, input, envVars, osEnv)
      const sVal = node.right !== null ? evalJq(node.right, input, envVars, osEnv)[0] : 0
      const eVal = node.third !== null ? evalJq(node.third, input, envVars, osEnv)[0] : null
      const out: JqJson[] = []
      for (let i = 0; i < bases.length; i++) {
        const b = bases[i]
        if (b === null) {
          out.push(null)
        } else if (Array.isArray(b) || typeof b === 'string') {
          const len = b.length
          let st = typeof sVal === 'number' ? Math.trunc(sVal) : 0
          let en = typeof eVal === 'number' ? Math.trunc(eVal) : len
          if (st < 0) st = Math.max(0, len + st)
          if (en < 0) en = Math.max(0, len + en)
          out.push(b.slice(st, en))
        } else if (!node.optional) {
          throw new Error('jq: 无法对当前类型执行切片')
        }
      }
      return out
    }
    case 'iter': {
      const bases = evalJq(node.left!, input, envVars, osEnv)
      const out: JqJson[] = []
      for (let i = 0; i < bases.length; i++) {
        const b = bases[i]
        if (Array.isArray(b)) {
          for (let j = 0; j < b.length; j++) out.push(b[j])
        } else if (isJqObject(b)) {
          const rec = asJqRecord(b)
          const ks = Object.keys(rec)
          for (let j = 0; j < ks.length; j++) out.push(rec[ks[j]] as JqJson)
        } else if (!node.optional) {
          throw new Error('jq: 无法对标量或 null 进行 .[] 迭代')
        }
      }
      return out
    }
    case 'optional': {
      try {
        return evalJq(node.left!, input, envVars, osEnv)
      } catch (_e) {
        return []
      }
    }
    case 'pipe': {
      const leftOut = evalJq(node.left!, input, envVars, osEnv)
      const out: JqJson[] = []
      for (let i = 0; i < leftOut.length; i++) {
        const sub = evalJq(node.right!, leftOut[i], envVars, osEnv)
        for (let j = 0; j < sub.length; j++) out.push(sub[j])
      }
      return out
    }
    case 'comma': {
      return evalJq(node.left!, input, envVars, osEnv).concat(evalJq(node.right!, input, envVars, osEnv))
    }
    case 'array': {
      if (node.left === null) return [[]]
      return [evalJq(node.left, input, envVars, osEnv)]
    }
    case 'object': {
      let currentObjs: Record<string, Object>[] = [{}]
      for (let i = 0; i < node.objEntries.length; i++) {
        const ent = node.objEntries[i]
        const keys: JqJson[] = ent.keyExpr !== null
          ? evalJq(ent.keyExpr, input, envVars, osEnv)
          : [ent.keyLiteral]
        const vals = evalJq(ent.valExpr!, input, envVars, osEnv)
        const nextObjs: Record<string, Object>[] = []
        for (let o = 0; o < currentObjs.length; o++) {
          for (let k = 0; k < keys.length; k++) {
            const keyStr = `${keys[k]}`
            for (let v = 0; v < vals.length; v++) {
              const copy = cloneJqJson(currentObjs[o]) as Record<string, Object>
              copy[keyStr] = cloneJqJson(vals[v]) as Object
              nextObjs.push(copy)
            }
          }
        }
        currentObjs = nextObjs
      }
      return currentObjs
    }
    case 'unary': {
      const vals = evalJq(node.left!, input, envVars, osEnv)
      const out: JqJson[] = []
      for (let i = 0; i < vals.length; i++) {
        const v = vals[i]
        if (typeof v !== 'number') throw new Error('jq: 一元 "-" 仅适用于数字')
        out.push(-v)
      }
      return out
    }
    case 'binary': {
      if (node.op === '//') {
        const lVals = evalJq(node.left!, input, envVars, osEnv)
        const truthyVals = lVals.filter((v: JqJson): boolean => jqTruthy(v))
        if (truthyVals.length > 0) return truthyVals
        return evalJq(node.right!, input, envVars, osEnv)
      }
      const lVals = evalJq(node.left!, input, envVars, osEnv)
      const rVals = evalJq(node.right!, input, envVars, osEnv)
      const out: JqJson[] = []
      for (let i = 0; i < lVals.length; i++) {
        const a = lVals[i]
        if (node.op === 'and' && !jqTruthy(a)) { out.push(false); continue }
        if (node.op === 'or' && jqTruthy(a)) { out.push(true); continue }
        for (let j = 0; j < rVals.length; j++) {
          const b = rVals[j]
          if (node.op === 'and') out.push(jqTruthy(b))
          else if (node.op === 'or') out.push(jqTruthy(b))
          else if (node.op === '+') out.push(jqAddValues(a, b))
          else if (node.op === '-') {
            if (typeof a === 'number' && typeof b === 'number') out.push(a - b)
            else if (Array.isArray(a) && Array.isArray(b)) {
              out.push(a.filter((item: JqJson): boolean => !b.some((rem: JqJson): boolean => jqCompare(item, rem) === 0)))
            } else throw new Error('jq: 类型不支持 "-"')
          } else if (node.op === '*') out.push(jqDeepMerge(a, b))
          else if (node.op === '/') {
            if (typeof a === 'number' && typeof b === 'number') {
              if (b === 0) throw new Error('jq: 除以 0')
              out.push(a / b)
            } else if (typeof a === 'string' && typeof b === 'string') {
              out.push(a.split(b))
            } else throw new Error('jq: 类型不支持 "/"')
          } else if (node.op === '%') {
            if (typeof a === 'number' && typeof b === 'number') out.push(a % b)
            else throw new Error('jq: 类型不支持 "%"')
          } else if (node.op === '==') out.push(jqCompare(a, b) === 0)
          else if (node.op === '!=') out.push(jqCompare(a, b) !== 0)
          else if (node.op === '<') out.push(jqCompare(a, b) < 0)
          else if (node.op === '<=') out.push(jqCompare(a, b) <= 0)
          else if (node.op === '>') out.push(jqCompare(a, b) > 0)
          else if (node.op === '>=') out.push(jqCompare(a, b) >= 0)
        }
      }
      return out
    }
    case 'assign':
      return [applyJqUpdate(node.left!, node.op, node.right!, input, input, envVars, osEnv)]
    case 'if': {
      const conds = evalJq(node.left!, input, envVars, osEnv)
      const out: JqJson[] = []
      for (let i = 0; i < conds.length; i++) {
        if (jqTruthy(conds[i])) {
          const r = evalJq(node.right!, input, envVars, osEnv)
          for (let k = 0; k < r.length; k++) out.push(r[k])
        } else {
          let hitElif = false
          for (let e = 0; e < node.elifArms.length; e++) {
            const arm = node.elifArms[e]
            const ecs = evalJq(arm.cond, input, envVars, osEnv)
            if (ecs.length > 0 && jqTruthy(ecs[0])) {
              const r = evalJq(arm.thenExpr, input, envVars, osEnv)
              for (let k = 0; k < r.length; k++) out.push(r[k])
              hitElif = true
              break
            }
          }
          if (!hitElif) {
            if (node.third !== null) {
              const r = evalJq(node.third, input, envVars, osEnv)
              for (let k = 0; k < r.length; k++) out.push(r[k])
            } else {
              out.push(input)
            }
          }
        }
      }
      return out
    }
    case 'try': {
      try {
        return evalJq(node.left!, input, envVars, osEnv)
      } catch (e) {
        if (node.right !== null) {
          const errMsg: JqJson = e instanceof Error ? e.message : `${e}`
          return evalJq(node.right, errMsg, envVars, osEnv)
        }
        return []
      }
    }
    case 'bind': {
      const vals = evalJq(node.left!, input, envVars, osEnv)
      const out: JqJson[] = []
      for (let i = 0; i < vals.length; i++) {
        const subVars = new Map<string, JqJson>(envVars)
        subVars.set(node.name, vals[i])
        const r = evalJq(node.right!, input, subVars, osEnv)
        for (let k = 0; k < r.length; k++) out.push(r[k])
      }
      return out
    }
    case 'reduce': {
      const items = evalJq(node.left!, input, envVars, osEnv)
      const inits = evalJq(node.right!, input, envVars, osEnv)
      let acc: JqJson = inits.length > 0 ? inits[0] : null
      for (let i = 0; i < items.length; i++) {
        const subVars = new Map<string, JqJson>(envVars)
        subVars.set(node.name, items[i])
        const nexts = evalJq(node.third!, acc, subVars, osEnv)
        if (nexts.length > 0) acc = nexts[0]
      }
      return [acc]
    }
    case 'format':
      return [applyJqFormat(node.name, input)]
    case 'call':
      return evalJqBuiltin(node.name, node.args, input, envVars, osEnv)
  }
}

function collectJqPaths(pathExpr: JqAst, rootInput: JqJson, envVars: Map<string, JqJson>, osEnv: Map<string, string>): (string | number)[][] {
  if (pathExpr.kind === 'identity') return [[]]
  if (pathExpr.kind === 'field') {
    const parents = collectJqPaths(pathExpr.left!, rootInput, envVars, osEnv)
    const out: (string | number)[][] = []
    for (let i = 0; i < parents.length; i++) out.push(parents[i].concat([pathExpr.name]))
    return out
  }
  if (pathExpr.kind === 'index') {
    const parents = collectJqPaths(pathExpr.left!, rootInput, envVars, osEnv)
    const keys = evalJq(pathExpr.right!, rootInput, envVars, osEnv)
    const out: (string | number)[][] = []
    for (let i = 0; i < parents.length; i++) {
      for (let k = 0; k < keys.length; k++) {
        const kv = keys[k]
        if (typeof kv === 'string' || typeof kv === 'number') {
          out.push(parents[i].concat([kv]))
        }
      }
    }
    return out
  }
  if (pathExpr.kind === 'iter') {
    const parents = collectJqPaths(pathExpr.left!, rootInput, envVars, osEnv)
    const out: (string | number)[][] = []
    for (let i = 0; i < parents.length; i++) {
      const cur = getJqAtPath(rootInput, parents[i])
      if (Array.isArray(cur)) {
        for (let j = 0; j < cur.length; j++) out.push(parents[i].concat([j]))
      } else if (isJqObject(cur)) {
        const ks = Object.keys(asJqRecord(cur))
        for (let j = 0; j < ks.length; j++) out.push(parents[i].concat([ks[j]]))
      }
    }
    return out
  }
  if (pathExpr.kind === 'pipe') {
    const leftPaths = collectJqPaths(pathExpr.left!, rootInput, envVars, osEnv)
    const out: (string | number)[][] = []
    for (let i = 0; i < leftPaths.length; i++) {
      const subVal = getJqAtPath(rootInput, leftPaths[i])
      if (pathExpr.right!.kind === 'call' && pathExpr.right!.name === 'select' && pathExpr.right!.args.length === 1) {
        const ok = evalJq(pathExpr.right!.args[0], subVal, envVars, osEnv)
        if (ok.some((v: JqJson): boolean => jqTruthy(v))) out.push(leftPaths[i])
      } else {
        const subPaths = collectJqPaths(pathExpr.right!, subVal, envVars, osEnv)
        for (let s = 0; s < subPaths.length; s++) out.push(leftPaths[i].concat(subPaths[s]))
      }
    }
    return out
  }
  throw new Error('jq: 赋值路径无效')
}

function getJqAtPath(root: JqJson, path: (string | number)[]): JqJson {
  let cur: JqJson = root
  for (let i = 0; i < path.length; i++) {
    const seg = path[i]
    if (cur === null) return null
    if (Array.isArray(cur) && typeof seg === 'number') {
      const idx = seg < 0 ? cur.length + seg : seg
      cur = idx >= 0 && idx < cur.length ? cur[idx] : null
    } else if (isJqObject(cur) && typeof seg === 'string') {
      const rec = asJqRecord(cur)
      cur = Object.keys(rec).includes(seg) ? (rec[seg] as JqJson) : null
    } else {
      return null
    }
  }
  return cur
}

function setJqAtPath(root: JqJson, path: (string | number)[], newVal: JqJson): JqJson {
  if (path.length === 0) return cloneJqJson(newVal)
  const seg = path[0]
  const rest = path.slice(1)
  if (typeof seg === 'string') {
    const base: Record<string, Object> = isJqObject(root)
      ? (cloneJqJson(root) as Record<string, Object>)
      : {}
    const prevChild: JqJson = Object.keys(base).includes(seg) ? (base[seg] as JqJson) : null
    base[seg] = setJqAtPath(prevChild, rest, newVal) as Object
    return base
  }
  const arr: JqJson[] = Array.isArray(root) ? (cloneJqJson(root) as JqJson[]) : []
  const idx = seg < 0 ? Math.max(0, arr.length + seg) : seg
  while (arr.length <= idx) arr.push(null)
  arr[idx] = setJqAtPath(arr[idx], rest, newVal)
  return arr
}

function deleteJqAtPath(root: JqJson, path: (string | number)[]): JqJson {
  if (path.length === 0) return null
  const seg = path[0]
  if (path.length === 1) {
    if (isJqObject(root) && typeof seg === 'string') {
      const copy = cloneJqJson(root) as Record<string, Object>
      const rebuilt: Record<string, Object> = {}
      const keys = Object.keys(copy)
      for (let i = 0; i < keys.length; i++) {
        if (keys[i] !== seg) rebuilt[keys[i]] = copy[keys[i]]
      }
      return rebuilt
    }
    if (Array.isArray(root) && typeof seg === 'number') {
      const copy = (cloneJqJson(root) as JqJson[])
      const idx = seg < 0 ? copy.length + seg : seg
      if (idx >= 0 && idx < copy.length) copy.splice(idx, 1)
      return copy
    }
    return root
  }
  if (isJqObject(root) && typeof seg === 'string') {
    const copy = cloneJqJson(root) as Record<string, Object>
    if (Object.keys(copy).includes(seg)) {
      copy[seg] = deleteJqAtPath(copy[seg] as JqJson, path.slice(1)) as Object
    }
    return copy
  }
  if (Array.isArray(root) && typeof seg === 'number') {
    const copy = cloneJqJson(root) as JqJson[]
    const idx = seg < 0 ? copy.length + seg : seg
    if (idx >= 0 && idx < copy.length) {
      copy[idx] = deleteJqAtPath(copy[idx], path.slice(1))
    }
    return copy
  }
  return root
}

function applyJqUpdate(
  pathExpr: JqAst,
  op: string,
  rhsExpr: JqAst,
  rootInput: JqJson,
  rhsContext: JqJson,
  envVars: Map<string, JqJson>,
  osEnv: Map<string, string>
): JqJson {
  const paths = collectJqPaths(pathExpr, rootInput, envVars, osEnv)
  let updated = cloneJqJson(rootInput)
  for (let i = 0; i < paths.length; i++) {
    const p = paths[i]
    const curVal = getJqAtPath(updated, p)
    if (op === '=') {
      const rVals = evalJq(rhsExpr, rhsContext, envVars, osEnv)
      if (rVals.length > 0) updated = setJqAtPath(updated, p, rVals[0])
    } else if (op === '|=') {
      const rVals = evalJq(rhsExpr, curVal, envVars, osEnv)
      if (rVals.length === 0) updated = deleteJqAtPath(updated, p)
      else updated = setJqAtPath(updated, p, rVals[0])
    } else {
      const rVals = evalJq(rhsExpr, curVal, envVars, osEnv)
      const rv = rVals.length > 0 ? rVals[0] : null
      let nextVal: JqJson = curVal
      if (op === '+=') nextVal = jqAddValues(curVal, rv)
      else if (op === '-=' && typeof curVal === 'number' && typeof rv === 'number') nextVal = curVal - rv
      else if (op === '*=') nextVal = jqDeepMerge(curVal, rv)
      else if (op === '/=' && typeof curVal === 'number' && typeof rv === 'number') nextVal = curVal / rv
      else if (op === '%=' && typeof curVal === 'number' && typeof rv === 'number') nextVal = curVal % rv
      else if (op === '//=') nextVal = jqTruthy(curVal) ? curVal : rv
      updated = setJqAtPath(updated, p, nextVal)
    }
  }
  return updated
}

function applyJqFormat(fmt: string, val: JqJson): string {
  const str = typeof val === 'string' ? val : JSON.stringify(val)
  if (fmt === '@text') return str
  if (fmt === '@json') return JSON.stringify(val)
  if (fmt === '@uri') return encodeURIComponent(str)
  if (fmt === '@sh') return `'${str.replace(/'/g, `'\\''`)}'`
  if (fmt === '@base64') {
    const bytes = new util.TextEncoder().encodeInto(str)
    return new util.Base64Helper().encodeToStringSync(bytes)
  }
  if (fmt === '@base64d') {
    const bytes = new util.Base64Helper().decodeSync(str.trim())
    return util.TextDecoder.create('utf-8').decodeToString(bytes)
  }
  if (fmt === '@csv' || fmt === '@tsv') {
    if (!Array.isArray(val)) throw new Error(`jq: ${fmt} 需要数组输入`)
    const cells: string[] = []
    for (let i = 0; i < val.length; i++) {
      const item = val[i]
      if (item === null) cells.push('')
      else if (typeof item === 'number' || typeof item === 'boolean') cells.push(`${item}`)
      else if (typeof item === 'string') {
        if (fmt === '@csv') {
          cells.push(`"${item.replace(/"/g, '""')}"`)
        } else {
          cells.push(item.replace(/\t/g, '\\t').replace(/\n/g, '\\n'))
        }
      } else {
        throw new Error(`jq: ${fmt} 数组元素必须是标量`)
      }
    }
    return cells.join(fmt === '@csv' ? ',' : '\t')
  }
  throw new Error(`jq: 未知格式化器 ${fmt}`)
}

function evalJqBuiltin(
  name: string,
  args: JqAst[],
  input: JqJson,
  envVars: Map<string, JqJson>,
  osEnv: Map<string, string>
): JqJson[] {
  if (name === 'empty') return []
  if (name === 'not') return [!jqTruthy(input)]
  if (name === 'error') {
    const msg = args.length > 0 ? evalJq(args[0], input, envVars, osEnv)[0] : input
    throw new Error(typeof msg === 'string' ? msg : JSON.stringify(msg))
  }
  if (name === 'env') {
    const obj: Record<string, Object> = {}
    osEnv.forEach((v: string, k: string) => { obj[k] = v })
    return [obj]
  }
  if (name === 'type') {
    if (input === null) return ['null']
    if (typeof input === 'boolean') return ['boolean']
    if (typeof input === 'number') return ['number']
    if (typeof input === 'string') return ['string']
    if (Array.isArray(input)) return ['array']
    return ['object']
  }
  if (name === 'length') {
    if (input === null) return [0]
    if (typeof input === 'string' || Array.isArray(input)) return [input.length]
    if (typeof input === 'number') return [Math.abs(input)]
    if (isJqObject(input)) return [Object.keys(asJqRecord(input)).length]
    throw new Error('jq: boolean 没有 length')
  }
  if (name === 'utf8bytelength') {
    if (typeof input !== 'string') throw new Error('jq: utf8bytelength 需要字符串')
    return [new util.TextEncoder().encodeInto(input).byteLength]
  }
  if (name === 'keys' || name === 'keys_unsorted') {
    if (Array.isArray(input)) {
      const indices: JqJson[] = []
      for (let i = 0; i < input.length; i++) indices.push(i)
      return [indices]
    }
    if (isJqObject(input)) {
      const ks = Object.keys(asJqRecord(input))
      if (name === 'keys') ks.sort()
      return [ks]
    }
    throw new Error(`jq: ${name} 需要数组或对象`)
  }
  if (name === 'values') {
    return input === null ? [] : [input]
  }
  if (name === 'nulls') return input === null ? [input] : []
  if (name === 'booleans') return typeof input === 'boolean' ? [input] : []
  if (name === 'numbers') return typeof input === 'number' ? [input] : []
  if (name === 'strings') return typeof input === 'string' ? [input] : []
  if (name === 'arrays') return Array.isArray(input) ? [input] : []
  if (name === 'objects') return isJqObject(input) ? [input] : []
  if (name === 'scalars') return (!Array.isArray(input) && !isJqObject(input)) ? [input] : []
  if (name === 'iterables') return (Array.isArray(input) || isJqObject(input)) ? [input] : []

  if (name === 'has' && args.length === 1) {
    const keys = evalJq(args[0], input, envVars, osEnv)
    const out: JqJson[] = []
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i]
      if (Array.isArray(input) && typeof k === 'number') out.push(k >= 0 && k < input.length && Number.isInteger(k))
      else if (isJqObject(input) && typeof k === 'string') out.push(Object.keys(asJqRecord(input)).includes(k))
      else out.push(false)
    }
    return out
  }
  if (name === 'in' && args.length === 1) {
    const objs = evalJq(args[0], input, envVars, osEnv)
    const out: JqJson[] = []
    for (let i = 0; i < objs.length; i++) {
      const o = objs[i]
      if (Array.isArray(o) && typeof input === 'number') out.push(input >= 0 && input < o.length && Number.isInteger(input))
      else if (isJqObject(o) && typeof input === 'string') out.push(Object.keys(asJqRecord(o)).includes(input))
      else out.push(false)
    }
    return out
  }
  if (name === 'select' && args.length === 1) {
    const conds = evalJq(args[0], input, envVars, osEnv)
    return conds.some((c: JqJson): boolean => jqTruthy(c)) ? [input] : []
  }
  if (name === 'map' && args.length === 1) {
    if (!Array.isArray(input) && !isJqObject(input)) throw new Error('jq: map 需要数组或对象')
    const items: JqJson[] = Array.isArray(input)
      ? input
      : Object.keys(asJqRecord(input)).map((k: string): JqJson => asJqRecord(input)[k] as JqJson)
    const out: JqJson[] = []
    for (let i = 0; i < items.length; i++) {
      const sub = evalJq(args[0], items[i], envVars, osEnv)
      for (let j = 0; j < sub.length; j++) out.push(sub[j])
    }
    return [out]
  }
  if (name === 'map_values' && args.length === 1) {
    if (Array.isArray(input)) {
      const out: JqJson[] = []
      for (let i = 0; i < input.length; i++) {
        const sub = evalJq(args[0], input[i], envVars, osEnv)
        if (sub.length > 0) out.push(sub[0])
      }
      return [out]
    }
    if (isJqObject(input)) {
      const src = asJqRecord(input)
      const out: Record<string, Object> = {}
      const ks = Object.keys(src)
      for (let i = 0; i < ks.length; i++) {
        const sub = evalJq(args[0], src[ks[i]] as JqJson, envVars, osEnv)
        if (sub.length > 0) out[ks[i]] = sub[0] as Object
      }
      return [out]
    }
    throw new Error('jq: map_values 需要数组或对象')
  }
  if (name === 'del' && args.length === 1) {
    const paths = collectJqPaths(args[0], input, envVars, osEnv)
    // Sort reverse index order for arrays so deletion indices don't shift prematurely
    paths.sort((a: (string | number)[], b: (string | number)[]): number => {
      const la = a.length > 0 ? a[a.length - 1] : 0
      const lb = b.length > 0 ? b[b.length - 1] : 0
      if (typeof la === 'number' && typeof lb === 'number') return lb - la
      return 0
    })
    let cur = cloneJqJson(input)
    for (let i = 0; i < paths.length; i++) cur = deleteJqAtPath(cur, paths[i])
    return [cur]
  }
  if (name === 'to_entries') {
    if (!isJqObject(input) && !Array.isArray(input)) throw new Error('jq: to_entries 需要对象或数组')
    const out: JqJson[] = []
    if (Array.isArray(input)) {
      for (let i = 0; i < input.length; i++) {
        const ent: Record<string, Object> = { 'key': i, 'value': cloneJqJson(input[i]) as Object }
        out.push(ent)
      }
    } else {
      const src = asJqRecord(input)
      const ks = Object.keys(src)
      for (let i = 0; i < ks.length; i++) {
        const ent: Record<string, Object> = { 'key': ks[i], 'value': cloneJqJson(src[ks[i]] as JqJson) as Object }
        out.push(ent)
      }
    }
    return [out]
  }
  if (name === 'from_entries') {
    if (!Array.isArray(input)) throw new Error('jq: from_entries 需要数组')
    const out: Record<string, Object> = {}
    for (let i = 0; i < input.length; i++) {
      if (!isJqObject(input[i])) continue
      const ent = asJqRecord(input[i])
      const entKeys = Object.keys(ent)
      const rawKey = entKeys.includes('key') ? ent['key'] :
        (entKeys.includes('name') ? ent['name'] : ent['Key'])
      const val = entKeys.includes('value') ? (ent['value'] as JqJson) : null
      out[`${rawKey}`] = cloneJqJson(val) as Object
    }
    return [out]
  }
  if (name === 'with_entries' && args.length === 1) {
    const entries = evalJqBuiltin('to_entries', [], input, envVars, osEnv)[0] as JqJson[]
    const mapped: JqJson[] = []
    for (let i = 0; i < entries.length; i++) {
      const sub = evalJq(args[0], entries[i], envVars, osEnv)
      for (let j = 0; j < sub.length; j++) mapped.push(sub[j])
    }
    return evalJqBuiltin('from_entries', [], mapped, envVars, osEnv)
  }
  if (name === 'add') {
    if (!Array.isArray(input)) throw new Error('jq: add 需要数组')
    if (input.length === 0) return [null]
    let acc: JqJson = input[0]
    for (let i = 1; i < input.length; i++) acc = jqAddValues(acc, input[i])
    return [acc]
  }
  if (name === 'any' || name === 'all') {
    const isAll = name === 'all'
    if (!Array.isArray(input)) throw new Error(`jq: ${name} 需要数组`)
    for (let i = 0; i < input.length; i++) {
      const vals = args.length > 0 ? evalJq(args[0], input[i], envVars, osEnv) : [input[i]]
      const ok = vals.some((v: JqJson): boolean => jqTruthy(v))
      if (!isAll && ok) return [true]
      if (isAll && !ok) return [false]
    }
    return [isAll]
  }
  if (name === 'flatten') {
    if (!Array.isArray(input)) throw new Error('jq: flatten 需要数组')
    const depth = args.length > 0 ? (evalJq(args[0], input, envVars, osEnv)[0] as number) : 1e9
    const flat = (arr: JqJson[], d: number): JqJson[] => {
      const out: JqJson[] = []
      for (let i = 0; i < arr.length; i++) {
        if (Array.isArray(arr[i]) && d > 0) {
          const sub = flat(arr[i] as JqJson[], d - 1)
          for (let j = 0; j < sub.length; j++) out.push(sub[j])
        } else {
          out.push(arr[i])
        }
      }
      return out
    }
    return [flat(input, depth)]
  }
  if (name === 'reverse') {
    if (Array.isArray(input)) return [input.slice().reverse()]
    if (typeof input === 'string') return [input.split('').reverse().join('')]
    throw new Error('jq: reverse 需要数组或字符串')
  }
  if (name === 'sort' || name === 'sort_by') {
    if (!Array.isArray(input)) throw new Error(`jq: ${name} 需要数组`)
    const copy = input.slice()
    copy.sort((a: JqJson, b: JqJson): number => {
      const ka = args.length > 0 ? evalJq(args[0], a, envVars, osEnv) : a
      const kb = args.length > 0 ? evalJq(args[0], b, envVars, osEnv) : b
      return jqCompare(ka, kb)
    })
    return [copy]
  }
  if (name === 'unique' || name === 'unique_by') {
    const sorted = evalJqBuiltin(args.length > 0 ? 'sort_by' : 'sort', args, input, envVars, osEnv)[0] as JqJson[]
    const out: JqJson[] = []
    for (let i = 0; i < sorted.length; i++) {
      if (out.length === 0) {
        out.push(sorted[i])
      } else {
        const ka = args.length > 0 ? evalJq(args[0], out[out.length - 1], envVars, osEnv) : out[out.length - 1]
        const kb = args.length > 0 ? evalJq(args[0], sorted[i], envVars, osEnv) : sorted[i]
        if (jqCompare(ka, kb) !== 0) out.push(sorted[i])
      }
    }
    return [out]
  }
  if (name === 'group_by' && args.length === 1) {
    const sorted = evalJqBuiltin('sort_by', args, input, envVars, osEnv)[0] as JqJson[]
    const groups: JqJson[][] = []
    for (let i = 0; i < sorted.length; i++) {
      const curKey = evalJq(args[0], sorted[i], envVars, osEnv)
      if (groups.length === 0) {
        groups.push([sorted[i]])
      } else {
        const prevGroup = groups[groups.length - 1]
        const prevKey = evalJq(args[0], prevGroup[0], envVars, osEnv)
        if (jqCompare(prevKey, curKey) === 0) prevGroup.push(sorted[i])
        else groups.push([sorted[i]])
      }
    }
    return [groups]
  }
  if (name === 'min' || name === 'max' || name === 'min_by' || name === 'max_by') {
    if (!Array.isArray(input)) throw new Error(`jq: ${name} 需要数组`)
    if (input.length === 0) return [null]
    const isMax = name.startsWith('max')
    let best = input[0]
    let bestKey = args.length > 0 ? evalJq(args[0], best, envVars, osEnv) : best
    for (let i = 1; i < input.length; i++) {
      const candKey = args.length > 0 ? evalJq(args[0], input[i], envVars, osEnv) : input[i]
      const cmp = jqCompare(candKey, bestKey)
      if (isMax ? cmp > 0 : cmp < 0) {
        best = input[i]
        bestKey = candKey
      }
    }
    return [best]
  }
  if (name === 'range') {
    let from = 0
    let to = 0
    let step = 1
    if (args.length === 1) {
      to = evalJq(args[0], input, envVars, osEnv)[0] as number
    } else if (args.length >= 2) {
      from = evalJq(args[0], input, envVars, osEnv)[0] as number
      to = evalJq(args[1], input, envVars, osEnv)[0] as number
      if (args.length >= 3) step = evalJq(args[2], input, envVars, osEnv)[0] as number
    }
    if (step === 0) return []
    const out: JqJson[] = []
    for (let v = from; step > 0 ? v < to : v > to; v += step) {
      out.push(v)
      if (out.length >= 50000) break
    }
    return out
  }
  if (name === 'first') {
    if (args.length === 0) return Array.isArray(input) && input.length > 0 ? [input[0]] : [null]
    const g = evalJq(args[0], input, envVars, osEnv)
    return g.length > 0 ? [g[0]] : []
  }
  if (name === 'last') {
    if (args.length === 0) return Array.isArray(input) && input.length > 0 ? [input[input.length - 1]] : [null]
    const g = evalJq(args[0], input, envVars, osEnv)
    return g.length > 0 ? [g[g.length - 1]] : []
  }
  if (name === 'nth' && args.length >= 1) {
    const n = Math.trunc(evalJq(args[0], input, envVars, osEnv)[0] as number)
    const seq = args.length > 1 ? evalJq(args[1], input, envVars, osEnv) : (Array.isArray(input) ? input : [])
    return n >= 0 && n < seq.length ? [seq[n]] : []
  }
  if (name === 'limit' && args.length === 2) {
    const n = Math.max(0, Math.trunc(evalJq(args[0], input, envVars, osEnv)[0] as number))
    return evalJq(args[1], input, envVars, osEnv).slice(0, n)
  }
  if (name === 'contains' && args.length === 1) {
    const rhs = evalJq(args[0], input, envVars, osEnv)[0]
    return [jqContains(input, rhs)]
  }
  if (name === 'inside' && args.length === 1) {
    const rhs = evalJq(args[0], input, envVars, osEnv)[0]
    return [jqContains(rhs, input)]
  }
  if (name === 'startswith' && args.length === 1) {
    const s = evalJq(args[0], input, envVars, osEnv)[0]
    if (typeof input !== 'string' || typeof s !== 'string') throw new Error('jq: startswith 需要字符串')
    return [input.startsWith(s)]
  }
  if (name === 'endswith' && args.length === 1) {
    const s = evalJq(args[0], input, envVars, osEnv)[0]
    if (typeof input !== 'string' || typeof s !== 'string') throw new Error('jq: endswith 需要字符串')
    return [input.endsWith(s)]
  }
  if (name === 'ltrimstr' && args.length === 1) {
    const s = evalJq(args[0], input, envVars, osEnv)[0]
    if (typeof input === 'string' && typeof s === 'string' && input.startsWith(s)) {
      return [input.substring(s.length)]
    }
    return [input]
  }
  if (name === 'rtrimstr' && args.length === 1) {
    const s = evalJq(args[0], input, envVars, osEnv)[0]
    if (typeof input === 'string' && typeof s === 'string' && s !== '' && input.endsWith(s)) {
      return [input.substring(0, input.length - s.length)]
    }
    return [input]
  }
  if (name === 'trim') {
    if (typeof input !== 'string') throw new Error('jq: trim 需要字符串')
    return [input.trim()]
  }
  if (name === 'split' && args.length >= 1) {
    const sep = evalJq(args[0], input, envVars, osEnv)[0]
    if (typeof input !== 'string' || typeof sep !== 'string') throw new Error('jq: split 需要字符串')
    return [input.split(sep)]
  }
  if (name === 'join' && args.length === 1) {
    const sep = evalJq(args[0], input, envVars, osEnv)[0]
    if (!Array.isArray(input) || typeof sep !== 'string') throw new Error('jq: join 需要数组与字符串分隔符')
    const strs: string[] = []
    for (let i = 0; i < input.length; i++) {
      const v = input[i]
      if (v === null) continue
      strs.push(typeof v === 'string' ? v : `${v}`)
    }
    return [strs.join(sep)]
  }
  if (name === 'ascii_downcase') {
    if (typeof input !== 'string') throw new Error('jq: ascii_downcase 需要字符串')
    return [input.toLowerCase()]
  }
  if (name === 'ascii_upcase') {
    if (typeof input !== 'string') throw new Error('jq: ascii_upcase 需要字符串')
    return [input.toUpperCase()]
  }
  if (name === 'tostring') return [typeof input === 'string' ? input : JSON.stringify(input)]
  if (name === 'tonumber') {
    if (typeof input === 'number') return [input]
    if (typeof input === 'string') {
      const n = Number(input.trim())
      if (Number.isNaN(n)) throw new Error(`jq: 无法转换为数字: '${input}'`)
      return [n]
    }
    throw new Error('jq: tonumber 仅支持字符串或数字')
  }
  if (name === 'tojson') return [JSON.stringify(input)]
  if (name === 'fromjson') {
    if (typeof input !== 'string') throw new Error('jq: fromjson 需要字符串')
    return [JSON.parse(input) as JqJson]
  }
  if (name === 'floor') return [Math.floor(input as number)]
  if (name === 'ceil') return [Math.ceil(input as number)]
  if (name === 'round') return [Math.round(input as number)]
  if (name === 'sqrt') return [Math.sqrt(input as number)]
  if (name === 'fabs') return [Math.abs(input as number)]
  if (name === 'test' && args.length >= 1) {
    if (typeof input !== 'string') throw new Error('jq: test 需要字符串输入')
    const pat = `${evalJq(args[0], input, envVars, osEnv)[0]}`
    const flags = args.length > 1 ? `${evalJq(args[1], input, envVars, osEnv)[0]}` : ''
    return [new RegExp(pat, sanitizeRegexFlags(flags)).test(input)]
  }
  if (name === 'scan' && args.length >= 1) {
    if (typeof input !== 'string') throw new Error('jq: scan 需要字符串输入')
    const pat = `${evalJq(args[0], input, envVars, osEnv)[0]}`
    const flags = args.length > 1 ? `${evalJq(args[1], input, envVars, osEnv)[0]}` : ''
    const re = new RegExp(pat, `${sanitizeRegexFlags(flags).replace('g', '')}g`)
    const out: JqJson[] = []
    let m: RegExpExecArray | null
    while ((m = re.exec(input)) !== null) {
      if (m.length > 1) out.push(m.slice(1))
      else out.push(m[0])
      if (m[0].length === 0) re.lastIndex++
    }
    return out
  }
  if ((name === 'sub' || name === 'gsub') && args.length >= 2) {
    if (typeof input !== 'string') throw new Error(`jq: ${name} 需要字符串输入`)
    const pat = `${evalJq(args[0], input, envVars, osEnv)[0]}`
    const rep = `${evalJq(args[1], input, envVars, osEnv)[0]}`
    const flags = args.length > 2 ? sanitizeRegexFlags(`${evalJq(args[2], input, envVars, osEnv)[0]}`) : ''
    const effFlags = name === 'gsub' ? `${flags.replace('g', '')}g` : flags.replace('g', '')
    return [input.replace(new RegExp(pat, effFlags), rep)]
  }
  if (name === 'paths' || name === 'leaf_paths') {
    const out: JqJson[] = []
    const onlyLeaves = name === 'leaf_paths'
    const walk = (v: JqJson, curPath: JqJson[]): void => {
      if (Array.isArray(v)) {
        if (!onlyLeaves && curPath.length > 0) out.push(curPath)
        for (let i = 0; i < v.length; i++) walk(v[i], curPath.concat([i]))
        if (onlyLeaves && v.length === 0 && curPath.length > 0) out.push(curPath)
      } else if (isJqObject(v)) {
        const rec = asJqRecord(v)
        const ks = Object.keys(rec)
        if (!onlyLeaves && curPath.length > 0) out.push(curPath)
        for (let i = 0; i < ks.length; i++) walk(rec[ks[i]] as JqJson, curPath.concat([ks[i]]))
        if (onlyLeaves && ks.length === 0 && curPath.length > 0) out.push(curPath)
      } else if (curPath.length > 0) {
        out.push(curPath)
      }
    }
    walk(input, [])
    return out
  }
  if (name === 'getpath' && args.length === 1) {
    const pVal = evalJq(args[0], input, envVars, osEnv)[0]
    if (!Array.isArray(pVal)) throw new Error('jq: getpath 需要路径数组')
    const segs: (string | number)[] = []
    for (let i = 0; i < pVal.length; i++) {
      const s = pVal[i]
      if (typeof s === 'string' || typeof s === 'number') segs.push(s)
    }
    return [getJqAtPath(input, segs)]
  }

  throw new Error(`jq: 未支持的过滤器或函数 '${name}'`)
}

function sanitizeRegexFlags(raw: string): string {
  let out = ''
  for (let i = 0; i < raw.length; i++) {
    const c = raw.charAt(i)
    if ('gimsuy'.includes(c) && !out.includes(c)) out += c
  }
  return out
}

function sortJsonKeysDeep(v: JqJson): JqJson {
  if (v === null || typeof v !== 'object') return v
  if (Array.isArray(v)) return v.map((item: JqJson): JqJson => sortJsonKeysDeep(item))
  const src = asJqRecord(v)
  const sorted: Record<string, Object> = {}
  const keys = Object.keys(src).sort()
  for (let i = 0; i < keys.length; i++) {
    sorted[keys[i]] = sortJsonKeysDeep(src[keys[i]] as JqJson) as Object
  }
  return sorted
}

function parseJsonStream(raw: string): JqJson[] {
  const trimmed = raw.trim()
  if (trimmed === '') return []
  try {
    return [JSON.parse(trimmed) as JqJson]
  } catch (_singleErr) {
    // Support NDJSON / concatenated JSON objects & values!
    const docs: JqJson[] = []
    let i = 0
    const n = raw.length
    while (i < n) {
      while (i < n && /\s/.test(raw.charAt(i))) i++
      if (i >= n) break
      const start = i
      const ch = raw.charAt(i)
      if (ch === '{' || ch === '[') {
        let depth = 0
        let inStr = false
        while (i < n) {
          const c = raw.charAt(i)
          if (inStr) {
            if (c === '\\' && i + 1 < n) { i += 2; continue }
            if (c === '"') inStr = false
            i++
            continue
          }
          if (c === '"') { inStr = true; i++; continue }
          if (c === '{' || c === '[') depth++
          else if (c === '}' || c === ']') {
            depth--
            if (depth === 0) { i++; break }
          }
          i++
        }
        docs.push(JSON.parse(raw.substring(start, i)) as JqJson)
      } else if (ch === '"') {
        i++
        while (i < n) {
          if (raw.charAt(i) === '\\' && i + 1 < n) { i += 2; continue }
          if (raw.charAt(i) === '"') { i++; break }
          i++
        }
        docs.push(JSON.parse(raw.substring(start, i)) as JqJson)
      } else {
        while (i < n && !/\s/.test(raw.charAt(i))) i++
        docs.push(JSON.parse(raw.substring(start, i)) as JqJson)
      }
    }
    return docs
  }
}

export function executeJqCommand(
  args: string[],
  stdinData: string,
  cwd: string,
  env: Map<string, string>,
  vfs: TerminalVirtualFs
): ShellCommandOutput {
  let rawOut = false
  let rawIn = false
  let compact = false
  let sortKeys = false
  let slurp = false
  let nullInput = false
  let exitStatusFlag = false
  let joinOut = false
  let indentSpaces: number | string = 2
  let filterSrc: string | null = null
  const boundVars = new Map<string, JqJson>()
  const files: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (a === '--version' || a === '-V') {
      return new ShellCommandOutput(0, 'jq-1.7.1 (XCube Virtual Sandbox)\n', '')
    }
    if (a === '--') {
      i++
      while (i < args.length) {
        if (filterSrc === null) filterSrc = args[i]
        else files.push(args[i])
        i++
      }
      break
    }
    if (a === '--arg' && i + 2 < args.length) {
      boundVars.set(args[i + 1], args[i + 2])
      i += 3
      continue
    }
    if (a === '--argjson' && i + 2 < args.length) {
      try {
        boundVars.set(args[i + 1], JSON.parse(args[i + 2]) as JqJson)
      } catch (e) {
        return new ShellCommandOutput(2, '', `jq: --argjson '${args[i + 1]}' JSON 无效\n`)
      }
      i += 3
      continue
    }
    if (a === '--indent' && i + 1 < args.length) {
      indentSpaces = Math.max(0, Math.min(8, Number.parseInt(args[i + 1], 10) || 2))
      i += 2
      continue
    }
    if (a === '--tab') { indentSpaces = '\t'; i++; continue }
    if (a === '-f' || a === '--from-file') {
      if (i + 1 >= args.length) return new ShellCommandOutput(2, '', 'jq: -f 需要过滤脚本文件\n')
      try {
        filterSrc = vfs.readText(args[i + 1], cwd)
      } catch (e) {
        return new ShellCommandOutput(2, '', `jq: ${e instanceof Error ? e.message : `${e}`}\n`)
      }
      i += 2
      continue
    }
    if (a === '--raw-output') { rawOut = true; i++; continue }
    if (a === '--raw-input') { rawIn = true; i++; continue }
    if (a === '--compact-output') { compact = true; i++; continue }
    if (a === '--sort-keys') { sortKeys = true; i++; continue }
    if (a === '--slurp') { slurp = true; i++; continue }
    if (a === '--null-input') { nullInput = true; i++; continue }
    if (a === '--exit-status') { exitStatusFlag = true; i++; continue }
    if (a === '--join-output') { joinOut = true; rawOut = true; i++; continue }

    if (a.startsWith('-') && a.length > 1) {
      for (let c = 1; c < a.length; c++) {
        const ch = a.charAt(c)
        if (ch === 'r') rawOut = true
        else if (ch === 'R') rawIn = true
        else if (ch === 'c') compact = true
        else if (ch === 'S') sortKeys = true
        else if (ch === 's') slurp = true
        else if (ch === 'n') nullInput = true
        else if (ch === 'e') exitStatusFlag = true
        else if (ch === 'j') { joinOut = true; rawOut = true }
        else if (ch === 'M' || ch === 'C') { /* color flags ignored in plain text */ }
      }
      i++
      continue
    }
    if (filterSrc === null) filterSrc = a
    else files.push(a)
    i++
  }

  const effectiveFilter = filterSrc ?? '.'
  let ast: JqAst
  try {
    ast = new JqParser(tokenizeJq(effectiveFilter)).parse()
  } catch (e) {
    return new ShellCommandOutput(3, '', `jq: ${e instanceof Error ? e.message : `${e}`}\n`)
  }

  let inputs: JqJson[] = []
  try {
    if (nullInput) {
      inputs = [null]
    } else {
      const rawTexts: string[] = []
      if (files.length === 0) {
        rawTexts.push(stdinData)
      } else {
        for (let f = 0; f < files.length; f++) {
          rawTexts.push(files[f] === '-' ? stdinData : vfs.readText(files[f], cwd))
        }
      }
      if (rawIn) {
        const combined = rawTexts.join('')
        if (slurp) {
          inputs = [combined]
        } else {
          const lines = combined.replace(/\r\n/g, '\n').split('\n')
          if (lines.length > 0 && lines[lines.length - 1] === '' && combined.endsWith('\n')) lines.pop()
          inputs = lines
        }
      } else {
        for (let t = 0; t < rawTexts.length; t++) {
          const parsed = parseJsonStream(rawTexts[t])
          for (let p = 0; p < parsed.length; p++) inputs.push(parsed[p])
        }
        if (slurp) {
          inputs = [inputs]
        }
      }
    }
  } catch (e) {
    return new ShellCommandOutput(4, '', `jq: 输入解析失败: ${e instanceof Error ? e.message : `${e}`}\n`)
  }

  const outputs: JqJson[] = []
  try {
    for (let k = 0; k < inputs.length; k++) {
      const sub = evalJq(ast, inputs[k], boundVars, env)
      for (let s = 0; s < sub.length; s++) outputs.push(sub[s])
    }
  } catch (e) {
    return new ShellCommandOutput(5, '', `jq: ${e instanceof Error ? e.message : `${e}`}\n`)
  }

  const rendered: string[] = []
  for (let k = 0; k < outputs.length; k++) {
    const val = sortKeys ? sortJsonKeysDeep(outputs[k]) : outputs[k]
    if (rawOut && typeof val === 'string') {
      rendered.push(val)
    } else if (compact) {
      rendered.push(JSON.stringify(val))
    } else {
      rendered.push(JSON.stringify(val, null, indentSpaces))
    }
  }

  const outText = rendered.length === 0
    ? ''
    : (joinOut ? rendered.join('') : `${rendered.join('\n')}\n`)
  let code = 0
  if (exitStatusFlag) {
    if (outputs.length === 0) code = 4
    else if (!jqTruthy(outputs[outputs.length - 1])) code = 1
  }
  return new ShellCommandOutput(code, outText, '')
}

export function executeYqCommand(
  args: string[],
  stdinData: string,
  cwd: string,
  env: Map<string, string>,
  vfs: TerminalVirtualFs
): ShellCommandOutput {
  let outFormat: 'yaml' | 'json' = 'yaml'
  let inPlace = false
  let rawScalar = true
  let compactJson = false
  let nullInput = false
  let sortKeys = false
  let exitStatusFlag = false
  let indent = 2
  let filterSrc: string | null = null
  const files: string[] = []

  let i = 0
  while (i < args.length) {
    const a = args[i]
    if (a === '--version' || a === '-V') {
      return new ShellCommandOutput(0, 'yq 4.44 (XCube Virtual Sandbox · yaml 2.8 + jq engine)\n', '')
    }
    if ((a === 'eval' || a === 'e' || a === 'eval-all' || a === 'ea') && filterSrc === null && files.length === 0) {
      i++
      continue
    }
    if (a === '-i' || a === '--inplace') { inPlace = true; i++; continue }
    if (a === '-j' || a === '-o=json' || a === '--output-format=json') { outFormat = 'json'; i++; continue }
    if (a === '-o' && i + 1 < args.length) {
      outFormat = args[i + 1].toLowerCase() === 'json' ? 'json' : 'yaml'
      i += 2
      continue
    }
    if (a === '-P' || a === '-y' || a === '-Y' || a === '-o=yaml' || a === '--prettyPrint') {
      outFormat = 'yaml'
      i++
      continue
    }
    if (a === '-r' || a === '--unwrapScalar') { rawScalar = true; i++; continue }
    if (a === '--unwrapScalar=false') { rawScalar = false; i++; continue }
    if (a === '-I' && i + 1 < args.length) {
      indent = Math.max(1, Math.min(8, Number.parseInt(args[i + 1], 10) || 2))
      i += 2
      continue
    }
    if (a === '-c' || a === '-o=props') { compactJson = true; i++; continue }
    if (a === '-n' || a === '--null-input') { nullInput = true; i++; continue }
    if (a === '-S' || a === '--sort-keys') { sortKeys = true; i++; continue }
    if (a === '-e' || a === '--exit-status') { exitStatusFlag = true; i++; continue }
    if (a.startsWith('-') && a !== '-') {
      i++
      continue
    }
    if (filterSrc === null) filterSrc = a
    else files.push(a)
    i++
  }

  // Convenience: `yq config.yaml` with 1 arg that is an existing file treats filter as `.`
  if (filterSrc !== null && files.length === 0 && !nullInput && vfs.isFile(filterSrc, cwd)) {
    files.push(filterSrc)
    filterSrc = '.'
  }

  const effectiveFilter = filterSrc ?? '.'
  let ast: JqAst
  try {
    ast = new JqParser(tokenizeJq(effectiveFilter)).parse()
  } catch (e) {
    return new ShellCommandOutput(3, '', `yq: ${e instanceof Error ? e.message : `${e}`}\n`)
  }

  const parseYamlDocs = (raw: string): JqJson[] => {
    const jsonDocs = parseYamlDocsToJsonStrings(raw)
    const out: JqJson[] = []
    for (let d = 0; d < jsonDocs.length; d++) {
      out.push(JSON.parse(jsonDocs[d]) as JqJson)
    }
    return out
  }

  const renderDocs = (vals: JqJson[]): string => {
    if (vals.length === 0) return ''
    if (outFormat === 'json') {
      const chunks: string[] = []
      for (let k = 0; k < vals.length; k++) {
        const v = sortKeys ? sortJsonKeysDeep(vals[k]) : vals[k]
        if (rawScalar && typeof v === 'string') chunks.push(v)
        else chunks.push(compactJson ? JSON.stringify(v) : JSON.stringify(v, null, indent))
      }
      return `${chunks.join('\n')}\n`
    }
    const chunks: string[] = []
    for (let k = 0; k < vals.length; k++) {
      const v = sortKeys ? sortJsonKeysDeep(vals[k]) : vals[k]
      if (rawScalar && (v === null || typeof v === 'string' || typeof v === 'number' || typeof v === 'boolean')) {
        chunks.push(v === null ? 'null' : `${v}`)
      } else {
        chunks.push(formatJsonStringToYaml(JSON.stringify(v), indent).trimEnd())
      }
    }
    return chunks.length > 1 ? `${chunks.join('\n---\n')}\n` : `${chunks[0]}\n`
  }

  try {
    if (inPlace) {
      if (files.length === 0) {
        return new ShellCommandOutput(2, '', 'yq: -i 就地修改需要指定文件路径\n')
      }
      for (let f = 0; f < files.length; f++) {
        const docs = parseYamlDocs(vfs.readText(files[f], cwd))
        const res: JqJson[] = []
        for (let d = 0; d < docs.length; d++) {
          const sub = evalJq(ast, docs[d], new Map<string, JqJson>(), env)
          for (let s = 0; s < sub.length; s++) res.push(sub[s])
        }
        vfs.writeText(files[f], cwd, renderDocs(res), false)
      }
      return new ShellCommandOutput(0, '', '')
    }

    const docs: JqJson[] = []
    if (nullInput) {
      docs.push(null)
    } else if (files.length === 0) {
      const parsed = parseYamlDocs(stdinData)
      for (let p = 0; p < parsed.length; p++) docs.push(parsed[p])
    } else {
      for (let f = 0; f < files.length; f++) {
        const raw = files[f] === '-' ? stdinData : vfs.readText(files[f], cwd)
        const parsed = parseYamlDocs(raw)
        for (let p = 0; p < parsed.length; p++) docs.push(parsed[p])
      }
    }

    const outputs: JqJson[] = []
    for (let d = 0; d < docs.length; d++) {
      const sub = evalJq(ast, docs[d], new Map<string, JqJson>(), env)
      for (let s = 0; s < sub.length; s++) outputs.push(sub[s])
    }

    let code = 0
    if (exitStatusFlag && (outputs.length === 0 || !jqTruthy(outputs[outputs.length - 1]))) {
      code = 1
    }
    return new ShellCommandOutput(code, renderDocs(outputs), '')
  } catch (e) {
    return new ShellCommandOutput(1, '', `yq: ${e instanceof Error ? e.message : `${e}`}\n`)
  }
}
