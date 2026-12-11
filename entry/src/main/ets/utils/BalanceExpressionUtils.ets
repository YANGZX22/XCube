/**
 * 余额/额度安全表达式与展示模板求值器
 * 支持：
 * - 纯 JSON 路径（点分隔与数组下标，如 balance_infos[0].total_balance）
 * - 四则运算、取余、括号、一元正负号（如 data.balance + data.gift、data.quota / 500000）
 * - 比较与逻辑/三元/空值合并（> >= < <= == != && || ! ? : ??）
 * - 常用函数：sum(...)、round(v, digits?)、floor(v)、ceil(v)、abs(v)、min(...)、max(...)、coalesce(...)、num(v)
 * - 模板占位符与小数精度：{value}、{extra}、{data.balance + data.gift:.2f}
 */
import { resolveJsonValue } from './JsonPathUtils'

export interface BalanceEvalContext {
  primaryValue: string
  secondaryValue: string
}

export interface BalanceEvalResult {
  found: boolean
  text: string
  numericValue: number | null
}

enum TokenKind {
  NUMBER = 0,
  STRING = 1,
  IDENT = 2,
  OP = 3,
  LPAREN = 4,
  RPAREN = 5,
  COMMA = 6,
  QUESTION = 7,
  COLON = 8,
  EOF = 9
}

class ExprToken {
  kind: TokenKind
  text: string
  numValue: number

  constructor(kind: TokenKind, text: string, numValue: number = 0) {
    this.kind = kind
    this.text = text
    this.numValue = numValue
  }
}

enum EvalValueKind {
  MISSING = 0,
  NUMBER = 1,
  STRING = 2,
  BOOLEAN = 3
}

class EvalValue {
  kind: EvalValueKind
  numValue: number
  strValue: string
  boolValue: boolean

  constructor(
    kind: EvalValueKind,
    numValue: number = 0,
    strValue: string = '',
    boolValue: boolean = false
  ) {
    this.kind = kind
    this.numValue = numValue
    this.strValue = strValue
    this.boolValue = boolValue
  }

  static missing(): EvalValue {
    return new EvalValue(EvalValueKind.MISSING)
  }

  static number(v: number): EvalValue {
    if (!Number.isFinite(v)) {
      return EvalValue.missing()
    }
    return new EvalValue(EvalValueKind.NUMBER, v, '', false)
  }

  static string(v: string): EvalValue {
    return new EvalValue(EvalValueKind.STRING, 0, v, false)
  }

  static boolean(v: boolean): EvalValue {
    return new EvalValue(EvalValueKind.BOOLEAN, 0, '', v)
  }
}

const NUMERIC_STRING_PATTERN: RegExp = /^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/
const TRAILING_FIXED_FORMAT_PATTERN: RegExp = /:\.(\d+)f$/
const HAS_EXPRESSION_SYNTAX_PATTERN: RegExp = /[\s+*\/%()?:<>=!&|,'"]/

function stripLeadingDollarPath(path: string): string {
  let normalized = path.trim()
  if (normalized.startsWith('$.')) {
    normalized = normalized.slice(2).trim()
  } else if (normalized.startsWith('$') && normalized.length > 1) {
    normalized = normalized.slice(1).trim()
    if (normalized.startsWith('.')) {
      normalized = normalized.slice(1).trim()
    }
  }
  return normalized
}

export function formatCleanNumber(value: number, fixedDecimals?: number): string {
  if (!Number.isFinite(value)) {
    return ''
  }
  const normalized = value === 0 ? 0 : value
  if (fixedDecimals !== undefined) {
    const digits = Math.max(0, Math.min(8, Math.floor(fixedDecimals)))
    const fixed = normalized.toFixed(digits)
    return fixed === '-0' || (fixed.startsWith('-0.') && Number(fixed) === 0)
      ? (0).toFixed(digits)
      : fixed
  }
  const rounded = Number(normalized.toFixed(6))
  return `${rounded === 0 ? 0 : rounded}`
}

function tryParseNumericString(raw: string): number | null {
  const trimmed = raw.trim()
  if (trimmed === '' || !NUMERIC_STRING_PATTERN.test(trimmed)) {
    return null
  }
  const parsed = Number(trimmed)
  return Number.isFinite(parsed) ? parsed : null
}

function toNumberForMath(val: EvalValue): number | null {
  if (val.kind === EvalValueKind.NUMBER) {
    return val.numValue
  }
  if (val.kind === EvalValueKind.MISSING) {
    return 0
  }
  if (val.kind === EvalValueKind.BOOLEAN) {
    return val.boolValue ? 1 : 0
  }
  return tryParseNumericString(val.strValue)
}

function isTruthy(val: EvalValue): boolean {
  if (val.kind === EvalValueKind.MISSING) {
    return false
  }
  if (val.kind === EvalValueKind.BOOLEAN) {
    return val.boolValue
  }
  if (val.kind === EvalValueKind.NUMBER) {
    return val.numValue !== 0
  }
  return val.strValue.trim() !== '' && val.strValue.trim().toLowerCase() !== 'false'
}

function evalValueToString(val: EvalValue, fixedDecimals?: number): string {
  if (val.kind === EvalValueKind.MISSING) {
    return ''
  }
  if (val.kind === EvalValueKind.NUMBER) {
    return formatCleanNumber(val.numValue, fixedDecimals)
  }
  if (val.kind === EvalValueKind.BOOLEAN) {
    return val.boolValue ? 'true' : 'false'
  }
  if (fixedDecimals !== undefined) {
    const parsed = tryParseNumericString(val.strValue)
    if (parsed !== null) {
      return formatCleanNumber(parsed, fixedDecimals)
    }
  }
  return val.strValue
}

function evalValueFromJsonObject(obj: Object | null): EvalValue {
  if (obj === null) {
    return EvalValue.missing()
  }
  if (typeof obj === 'number') {
    return EvalValue.number(obj as number)
  }
  if (typeof obj === 'string') {
    return EvalValue.string(obj as string)
  }
  if (typeof obj === 'boolean') {
    return EvalValue.boolean(obj as boolean)
  }
  return EvalValue.missing()
}

function isIdentStart(ch: string): boolean {
  return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch === '_' || ch === '$'
}

function isIdentPart(ch: string): boolean {
  return isIdentStart(ch) || (ch >= '0' && ch <= '9') || ch === '.' || ch === '[' || ch === ']'
}

function tokenizeExpression(input: string): ExprToken[] {
  const tokens: ExprToken[] = []
  let i = 0
  const len = input.length

  while (i < len) {
    const ch = input.charAt(i)
    if (ch === ' ' || ch === '\t' || ch === '\n' || ch === '\r') {
      i++
      continue
    }

    // String literal
    if (ch === '\'' || ch === '"') {
      const quote = ch
      i++
      let text = ''
      while (i < len && input.charAt(i) !== quote) {
        if (input.charAt(i) === '\\' && i + 1 < len) {
          i++
          text += input.charAt(i)
        } else {
          text += input.charAt(i)
        }
        i++
      }
      if (i >= len || input.charAt(i) !== quote) {
        throw new Error('Unterminated string literal')
      }
      i++
      tokens.push(new ExprToken(TokenKind.STRING, text))
      continue
    }

    // Number literal
    if ((ch >= '0' && ch <= '9') || (ch === '.' && i + 1 < len && input.charAt(i + 1) >= '0' && input.charAt(i + 1) <= '9')) {
      const start = i
      let hasDot = false
      while (i < len) {
        const c = input.charAt(i)
        if (c >= '0' && c <= '9') {
          i++
        } else if (c === '.' && !hasDot) {
          hasDot = true
          i++
        } else {
          break
        }
      }
      const rawNum = input.slice(start, i)
      const numVal = Number(rawNum)
      if (!Number.isFinite(numVal)) {
        throw new Error(`Invalid number literal: ${rawNum}`)
      }
      tokens.push(new ExprToken(TokenKind.NUMBER, rawNum, numVal))
      continue
    }

    // Identifier / JSON path (e.g. balance_infos[0].total_balance, $.data.quota)
    if (isIdentStart(ch)) {
      const start = i
      let bracketDepth = 0
      while (i < len) {
        const c = input.charAt(i)
        if (c === '[') {
          bracketDepth++
          i++
        } else if (c === ']') {
          if (bracketDepth > 0) {
            bracketDepth--
            i++
          } else {
            break
          }
        } else if (bracketDepth > 0 && ((c >= '0' && c <= '9') || c === ' ')) {
          i++
        } else if (isIdentPart(c)) {
          i++
        } else {
          break
        }
      }
      tokens.push(new ExprToken(TokenKind.IDENT, input.slice(start, i)))
      continue
    }

    // Two-char operators
    const two = i + 1 < len ? input.slice(i, i + 2) : ''
    if (
      two === '??' || two === '||' || two === '&&' ||
      two === '==' || two === '!=' || two === '<=' || two === '>='
    ) {
      tokens.push(new ExprToken(TokenKind.OP, two))
      i += 2
      continue
    }

    // Single-char tokens
    if (ch === '(') {
      tokens.push(new ExprToken(TokenKind.LPAREN, ch))
      i++
      continue
    }
    if (ch === ')') {
      tokens.push(new ExprToken(TokenKind.RPAREN, ch))
      i++
      continue
    }
    if (ch === ',') {
      tokens.push(new ExprToken(TokenKind.COMMA, ch))
      i++
      continue
    }
    if (ch === '?') {
      tokens.push(new ExprToken(TokenKind.QUESTION, ch))
      i++
      continue
    }
    if (ch === ':') {
      tokens.push(new ExprToken(TokenKind.COLON, ch))
      i++
      continue
    }
    if (
      ch === '+' || ch === '-' || ch === '*' || ch === '/' || ch === '%' ||
      ch === '<' || ch === '>' || ch === '!'
    ) {
      tokens.push(new ExprToken(TokenKind.OP, ch))
      i++
      continue
    }

    throw new Error(`Unexpected character in balance expression: ${ch}`)
  }

  tokens.push(new ExprToken(TokenKind.EOF, ''))
  return tokens
}

class BalanceExpressionParser {
  private tokens: ExprToken[]
  private pos: number = 0
  private root: Object | null
  private context: BalanceEvalContext | null
  referencedPaths: number = 0
  resolvedPaths: number = 0

  constructor(tokens: ExprToken[], root: Object | null, context: BalanceEvalContext | null) {
    this.tokens = tokens
    this.root = root
    this.context = context
  }

  private peek(): ExprToken {
    return this.tokens[this.pos]
  }

  private advance(): ExprToken {
    const token = this.tokens[this.pos]
    if (this.pos < this.tokens.length - 1) {
      this.pos++
    }
    return token
  }

  private matchOp(op: string): boolean {
    const tok = this.peek()
    if (tok.kind === TokenKind.OP && tok.text === op) {
      this.advance()
      return true
    }
    return false
  }

  parse(): EvalValue {
    const result = this.parseTernary()
    if (this.peek().kind !== TokenKind.EOF) {
      throw new Error(`Unexpected token: ${this.peek().text}`)
    }
    return result
  }

  private parseTernary(): EvalValue {
    const cond = this.parseNullish()
    if (this.peek().kind === TokenKind.QUESTION) {
      this.advance()
      const whenTrue = this.parseTernary()
      if (this.peek().kind !== TokenKind.COLON) {
        throw new Error('Expected : in ternary expression')
      }
      this.advance()
      const whenFalse = this.parseTernary()
      return isTruthy(cond) ? whenTrue : whenFalse
    }
    return cond
  }

  private parseNullish(): EvalValue {
    let left = this.parseLogicalOr()
    while (this.matchOp('??')) {
      const right = this.parseLogicalOr()
      if (left.kind === EvalValueKind.MISSING || (left.kind === EvalValueKind.STRING && left.strValue.trim() === '')) {
        left = right
      }
    }
    return left
  }

  private parseLogicalOr(): EvalValue {
    let left = this.parseLogicalAnd()
    while (this.matchOp('||')) {
      const right = this.parseLogicalAnd()
      left = isTruthy(left) ? left : right
    }
    return left
  }

  private parseLogicalAnd(): EvalValue {
    let left = this.parseEquality()
    while (this.matchOp('&&')) {
      const right = this.parseEquality()
      left = isTruthy(left) ? right : left
    }
    return left
  }

  private parseEquality(): EvalValue {
    let left = this.parseComparison()
    while (true) {
      if (this.matchOp('==')) {
        const right = this.parseComparison()
        left = EvalValue.boolean(this.valuesEqual(left, right))
      } else if (this.matchOp('!=')) {
        const right = this.parseComparison()
        left = EvalValue.boolean(!this.valuesEqual(left, right))
      } else {
        break
      }
    }
    return left
  }

  private valuesEqual(left: EvalValue, right: EvalValue): boolean {
    if (left.kind === EvalValueKind.MISSING && right.kind === EvalValueKind.MISSING) {
      return true
    }
    const leftNum = toNumberForMath(left)
    const rightNum = toNumberForMath(right)
    if (
      left.kind !== EvalValueKind.MISSING && right.kind !== EvalValueKind.MISSING &&
      leftNum !== null && rightNum !== null
    ) {
      return Math.abs(leftNum - rightNum) < 1e-9
    }
    return evalValueToString(left) === evalValueToString(right)
  }

  private parseComparison(): EvalValue {
    let left = this.parseAdditive()
    while (true) {
      const tok = this.peek()
      if (tok.kind === TokenKind.OP && (tok.text === '<' || tok.text === '<=' || tok.text === '>' || tok.text === '>=')) {
        this.advance()
        const right = this.parseAdditive()
        const a = toNumberForMath(left)
        const b = toNumberForMath(right)
        if (a === null || b === null) {
          left = EvalValue.boolean(false)
        } else if (tok.text === '<') {
          left = EvalValue.boolean(a < b)
        } else if (tok.text === '<=') {
          left = EvalValue.boolean(a <= b)
        } else if (tok.text === '>') {
          left = EvalValue.boolean(a > b)
        } else {
          left = EvalValue.boolean(a >= b)
        }
      } else {
        break
      }
    }
    return left
  }

  private parseAdditive(): EvalValue {
    let left = this.parseMultiplicative()
    while (true) {
      if (this.matchOp('+')) {
        const right = this.parseMultiplicative()
        const leftNum = toNumberForMath(left)
        const rightNum = toNumberForMath(right)
        if (leftNum !== null && rightNum !== null) {
          left = EvalValue.number(leftNum + rightNum)
        } else {
          left = EvalValue.string(evalValueToString(left) + evalValueToString(right))
        }
      } else if (this.matchOp('-')) {
        const right = this.parseMultiplicative()
        const leftNum = toNumberForMath(left)
        const rightNum = toNumberForMath(right)
        if (leftNum === null || rightNum === null) {
          left = EvalValue.missing()
        } else {
          left = EvalValue.number(leftNum - rightNum)
        }
      } else {
        break
      }
    }
    return left
  }

  private parseMultiplicative(): EvalValue {
    let left = this.parseUnary()
    while (true) {
      const tok = this.peek()
      if (tok.kind === TokenKind.OP && (tok.text === '*' || tok.text === '/' || tok.text === '%')) {
        this.advance()
        const right = this.parseUnary()
        const leftNum = toNumberForMath(left)
        const rightNum = toNumberForMath(right)
        if (leftNum === null || rightNum === null) {
          left = EvalValue.missing()
        } else if (tok.text === '*') {
          left = EvalValue.number(leftNum * rightNum)
        } else if (tok.text === '/') {
          left = rightNum === 0 ? EvalValue.missing() : EvalValue.number(leftNum / rightNum)
        } else {
          left = rightNum === 0 ? EvalValue.missing() : EvalValue.number(leftNum % rightNum)
        }
      } else {
        break
      }
    }
    return left
  }

  private parseUnary(): EvalValue {
    if (this.matchOp('-')) {
      const operand = this.parseUnary()
      const num = toNumberForMath(operand)
      return num === null ? EvalValue.missing() : EvalValue.number(-num)
    }
    if (this.matchOp('+')) {
      const operand = this.parseUnary()
      const num = toNumberForMath(operand)
      return num === null ? EvalValue.missing() : EvalValue.number(num)
    }
    if (this.matchOp('!')) {
      const operand = this.parseUnary()
      return EvalValue.boolean(!isTruthy(operand))
    }
    return this.parsePrimary()
  }

  private parsePrimary(): EvalValue {
    const tok = this.peek()
    if (tok.kind === TokenKind.NUMBER) {
      this.advance()
      return EvalValue.number(tok.numValue)
    }
    if (tok.kind === TokenKind.STRING) {
      this.advance()
      return EvalValue.string(tok.text)
    }
    if (tok.kind === TokenKind.LPAREN) {
      this.advance()
      const inner = this.parseTernary()
      if (this.peek().kind !== TokenKind.RPAREN) {
        throw new Error('Expected )')
      }
      this.advance()
      return inner
    }
    if (tok.kind === TokenKind.IDENT) {
      this.advance()
      if (this.peek().kind === TokenKind.LPAREN) {
        return this.parseFunctionCall(tok.text)
      }
      return this.resolveIdentifier(tok.text)
    }
    throw new Error(`Unexpected token: ${tok.text || 'EOF'}`)
  }

  private parseFunctionCall(rawName: string): EvalValue {
    this.advance() // consume '('
    const args: EvalValue[] = []
    if (this.peek().kind !== TokenKind.RPAREN) {
      args.push(this.parseTernary())
      while (this.peek().kind === TokenKind.COMMA) {
        this.advance()
        args.push(this.parseTernary())
      }
    }
    if (this.peek().kind !== TokenKind.RPAREN) {
      throw new Error(`Expected ) after arguments of ${rawName}`)
    }
    this.advance() // consume ')'

    const fn = rawName.trim().toLowerCase()
    if (fn === 'sum') {
      let total = 0
      for (let i = 0; i < args.length; i++) {
        const n = toNumberForMath(args[i])
        if (n !== null) {
          total += n
        }
      }
      return EvalValue.number(total)
    }
    if (fn === 'round') {
      if (args.length === 0) {
        return EvalValue.missing()
      }
      const n = toNumberForMath(args[0])
      if (n === null) {
        return EvalValue.missing()
      }
      const digits = args.length >= 2 ? (toNumberForMath(args[1]) ?? 0) : 0
      const clampedDigits = Math.max(0, Math.min(8, Math.floor(digits)))
      const factor = Math.pow(10, clampedDigits)
      return EvalValue.number(Math.round(n * factor) / factor)
    }
    if (fn === 'floor') {
      const n = args.length > 0 ? toNumberForMath(args[0]) : null
      return n === null ? EvalValue.missing() : EvalValue.number(Math.floor(n))
    }
    if (fn === 'ceil') {
      const n = args.length > 0 ? toNumberForMath(args[0]) : null
      return n === null ? EvalValue.missing() : EvalValue.number(Math.ceil(n))
    }
    if (fn === 'abs') {
      const n = args.length > 0 ? toNumberForMath(args[0]) : null
      return n === null ? EvalValue.missing() : EvalValue.number(Math.abs(n))
    }
    if (fn === 'min' || fn === 'max') {
      let best: number | null = null
      for (let i = 0; i < args.length; i++) {
        const n = toNumberForMath(args[i])
        if (n === null) {
          continue
        }
        if (best === null || (fn === 'min' ? n < best : n > best)) {
          best = n
        }
      }
      return best === null ? EvalValue.missing() : EvalValue.number(best)
    }
    if (fn === 'coalesce') {
      for (let i = 0; i < args.length; i++) {
        const item = args[i]
        if (item.kind !== EvalValueKind.MISSING && !(item.kind === EvalValueKind.STRING && item.strValue.trim() === '')) {
          return item
        }
      }
      return EvalValue.missing()
    }
    if (fn === 'num') {
      const n = args.length > 0 ? toNumberForMath(args[0]) : 0
      return EvalValue.number(n ?? 0)
    }
    throw new Error(`Unsupported function in balance expression: ${rawName}`)
  }

  private resolveIdentifier(ident: string): EvalValue {
    const trimmed = ident.trim()
    const lower = trimmed.toLowerCase()
    if (lower === 'true') {
      return EvalValue.boolean(true)
    }
    if (lower === 'false') {
      return EvalValue.boolean(false)
    }
    if (lower === 'null') {
      return EvalValue.missing()
    }

    // 显式以 $ 开头（$.xxx）时总是按 JSON 路径解析，避免与上下文变量冲突
    const forceJsonPath = trimmed.startsWith('$.') || (trimmed.startsWith('$') && trimmed.length > 1)
    if (!forceJsonPath && this.context !== null) {
      if (lower === 'value' || lower === 'main' || lower === 'x') {
        this.referencedPaths++
        if (this.context.primaryValue !== '') {
          this.resolvedPaths++
          return EvalValue.string(this.context.primaryValue)
        }
        return EvalValue.missing()
      }
      if (lower === 'extra' || lower === 'sub' || lower === 'y') {
        this.referencedPaths++
        if (this.context.secondaryValue !== '') {
          this.resolvedPaths++
          return EvalValue.string(this.context.secondaryValue)
        }
        return EvalValue.missing()
      }
    }

    const path = stripLeadingDollarPath(trimmed)
    this.referencedPaths++
    const raw = resolveJsonValue(this.root, path)
    if (raw !== null) {
      const evaluated = evalValueFromJsonObject(raw)
      if (evaluated.kind !== EvalValueKind.MISSING) {
        this.resolvedPaths++
        return evaluated
      }
    }

    // 兜底：模板中写了 {currency} 且根对象没有 currency 字段时，回退到上下文副值
    if (!forceJsonPath && this.context !== null && lower === 'currency' && this.context.secondaryValue !== '') {
      this.resolvedPaths++
      return EvalValue.string(this.context.secondaryValue)
    }

    return EvalValue.missing()
  }
}

export function evaluateBalanceExpression(
  root: Object | null,
  rawExpression: string,
  context: BalanceEvalContext | null = null,
  fixedDecimals?: number
): BalanceEvalResult {
  const trimmed = rawExpression.trim()
  if (trimmed === '') {
    return { found: false, text: '', numericValue: null }
  }

  // 快速路径：如果不含表达式操作符（且未指定 context 专用变量），直接按 JSON 路径取值，兼容带连字符的键名并保留原始字符串精度。
  if (!HAS_EXPRESSION_SYNTAX_PATTERN.test(trimmed)) {
    const lower = trimmed.toLowerCase()
    const isContextVar = context !== null && (
      lower === 'value' || lower === 'main' || lower === 'x' ||
      lower === 'extra' || lower === 'sub' || lower === 'y'
    )
    if (!isContextVar) {
      const direct = evalValueFromJsonObject(resolveJsonValue(root, stripLeadingDollarPath(trimmed)))
      if (direct.kind !== EvalValueKind.MISSING) {
        const text = evalValueToString(direct, fixedDecimals)
        return {
          found: text !== '',
          text: text,
          numericValue: toNumberForMath(direct)
        }
      }
    }
  }

  try {
    const tokens = tokenizeExpression(trimmed)
    const parser = new BalanceExpressionParser(tokens, root, context)
    const value = parser.parse()
    if (parser.referencedPaths > 0 && parser.resolvedPaths === 0) {
      return { found: false, text: '', numericValue: null }
    }
    if (value.kind === EvalValueKind.MISSING) {
      return { found: false, text: '', numericValue: null }
    }
    const text = evalValueToString(value, fixedDecimals)
    return {
      found: text !== '',
      text: text,
      numericValue: toNumberForMath(value)
    }
  } catch (_error) {
    return { found: false, text: '', numericValue: null }
  }
}

export function validateBalanceExpressionSyntax(rawExpression: string, fieldName: string): void {
  const trimmed = rawExpression.trim()
  if (trimmed === '') {
    return
  }
  if (trimmed.includes('*') && !/\S\s*\*\s*\S/.test(trimmed)) {
    // Allow multiplication `a * b`, reject wildcard-like `items[*].x`
    if (trimmed.includes('[*]')) {
      throw new Error(`Unsupported wildcard syntax in ${fieldName}`)
    }
  }
  if (trimmed.includes('[*]') || trimmed.includes('..') || trimmed.includes('@')) {
    throw new Error(`Unsupported JSONPath wildcard syntax in ${fieldName}`)
  }
  // If it looks like a hyphenated plain key with no other operators, skip tokenizer validation.
  if (!HAS_EXPRESSION_SYNTAX_PATTERN.test(trimmed)) {
    return
  }
  try {
    const tokens = tokenizeExpression(trimmed)
    const parser = new BalanceExpressionParser(tokens, null, { primaryValue: '1', secondaryValue: '1' })
    parser.parse()
  } catch (error) {
    const msg = error instanceof Error ? error.message : 'invalid expression'
    throw new Error(`Invalid expression in ${fieldName}: ${msg}`)
  }
}

// 渲染 displayFormat 模板：替换 {expr} 与 {expr:.2f} 占位符；返回渲染文本与是否至少命中一个有效值。
export interface BalanceTemplateRenderResult {
  text: string
  resolvedAnyExpression: boolean
}

export function renderBalanceDisplayTemplate(
  root: Object | null,
  displayFormat: string,
  context: BalanceEvalContext
): BalanceTemplateRenderResult {
  const template = displayFormat.trim()
  if (template === '') {
    return { text: '', resolvedAnyExpression: false }
  }

  let output = ''
  let i = 0
  let resolvedAny = false
  const len = template.length

  while (i < len) {
    const ch = template.charAt(i)
    if (ch === '{') {
      const closeIndex = template.indexOf('}', i + 1)
      if (closeIndex > i + 1) {
        let inner = template.slice(i + 1, closeIndex).trim()
        let fixedDecimals: number | undefined = undefined
        const fmtMatch = inner.match(TRAILING_FIXED_FORMAT_PATTERN)
        if (fmtMatch !== null) {
          fixedDecimals = Number.parseInt(fmtMatch[1], 10)
          inner = inner.slice(0, inner.length - fmtMatch[0].length).trim()
        }
        const evaluated = evaluateBalanceExpression(root, inner, context, fixedDecimals)
        if (evaluated.found) {
          resolvedAny = true
          output += evaluated.text
        }
        i = closeIndex + 1
        continue
      }
    }
    output += ch
    i++
  }

  const cleaned = output.replace(/\s{2,}/g, ' ').trim()
  return {
    text: cleaned,
    resolvedAnyExpression: resolvedAny
  }
}
