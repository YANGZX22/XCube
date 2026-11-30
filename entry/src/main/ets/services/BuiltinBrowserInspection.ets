import { BROWSER_SOURCE_LIMIT, BrowserRequest } from './BuiltinBrowserPolicy'

interface BrowserResource {
  resource_id: string
  kind: string
  url: string
  inline: boolean
  readable: boolean
  element_id: string
  initiator: string
  duration_ms: number
  transfer_bytes: number
}

export interface BrowserInspection {
  url: string
  title: string
  start: number
  next_start: number
  has_more: boolean
  limited: boolean
  format?: string
  representation?: string
  resource_id?: string
  text?: string
  resources?: BrowserResource[]
}

interface InspectionCommand {
  action: string
  scope: string
  job: number
  deadline: number
  sourceLimit: number
  start: number
  max_chars: number
  limit: number
  selector: string
  resource_id: string
  resource_type: string
}

let inspectionSequence: number = 0
const inspectionErrors: Record<string, string> = {
  'expired': '网页检查超时',
  'no_page': '请先用 open 打开 HTTP/HTTPS 网页',
  'invalid_selector': 'CSS 选择器无效',
  'no_match': '当前文档中没有匹配该选择器的元素',
  'stale_resource': '页面或资源已变更，请重新 list_resources 获取当前页的编号',
  'metadata_only': '该资源只提供加载信息，可用 read_source 查看脚本和样式表',
  'not_code': '资源响应的内容类型不是文本代码',
  'fetch_blocked': '浏览器无法读取该资源正文，可能受跨域、内容安全策略或网络限制'
}

function decodeReply(raw: string): Record<string, Object> {
  if (raw.length > 360000) throw new Error('网页检查结果过大')
  let value: Object = JSON.parse(raw) as Object
  if (typeof value === 'string') value = JSON.parse(value) as Object
  if (value === null || typeof value !== 'object' || Array.isArray(value)) throw new Error('网页检查结果无效')
  const data = value as Record<string, Object>
  if (typeof data['error'] === 'string') {
    const code = data['error'] as string
    if (/^http_\d{3}$/.test(code)) throw new Error('资源读取失败，HTTP ' + code.slice(5))
    throw new Error(inspectionErrors[code] ?? '网页检查失败')
  }
  return data
}

function boundedString(value: Object, max: number): string {
  if (typeof value !== 'string' || value.length > max) throw new Error('网页检查结果无效')
  return value
}

function inspectionResult(data: Record<string, Object>, request: BrowserRequest, scope: string): BrowserInspection {
  if (data['start'] !== request.start || typeof data['has_more'] !== 'boolean' || typeof data['limited'] !== 'boolean') {
    throw new Error('网页检查结果无效')
  }
  const result: BrowserInspection = { url: boundedString(data['url'], 8192), title: boundedString(data['title'], 1000),
    start: request.start, next_start: request.start, has_more: data['has_more'] === true, limited: data['limited'] === true }
  if (request.action === 'list_resources') {
    const rows = data['resources']
    if (!Array.isArray(rows) || rows.length > request.limit) throw new Error('网页资源列表无效')
    const resources: BrowserResource[] = []
    for (const row of rows as Record<string, Object>[]) {
      const id = boundedString(row['resource_id'], 96)
      if (!id.startsWith('r-' + scope + ':')) throw new Error('资源不属于当前页面')
      resources.push({ resource_id: id, kind: boundedString(row['kind'], 20), url: boundedString(row['url'], 1024),
        inline: row['inline'] === true, readable: row['readable'] === true, element_id: boundedString(row['element_id'], 160),
        initiator: boundedString(row['initiator'], 40),
        duration_ms: typeof row['duration_ms'] === 'number' ? row['duration_ms'] as number : 0,
        transfer_bytes: typeof row['transfer_bytes'] === 'number' ? row['transfer_bytes'] as number : 0 })
    }
    result.resources = resources
    result.next_start += resources.length
  } else {
    result.text = boundedString(data['text'], request.max_chars)
    result.format = boundedString(data['format'], 16)
    result.representation = boundedString(data['representation'], 20)
    if (request.action === 'read_source') {
      if (data['resource_id'] !== request.resource_id) throw new Error('资源编号不匹配')
      result.resource_id = request.resource_id
    }
    result.next_start += result.text.length
  }
  result.has_more = result.has_more && result.next_start > result.start
  return result
}

// Fetch promises do not serialize across runJavaScript. Collect only this document's outstanding read.
function pendingScript(scope: string, job: number, abort: boolean): string {
  return `(() => {
    const state = document[Symbol.for('xcube.browser.inspection')];
    const pending = state && state.scope === ${JSON.stringify(scope)} && state.pending;
    if (!pending || pending.id !== ${job}) return '{"error":"stale_resource"}';
    if (${abort}) { pending.abort(); state.pending = null; return ''; }
    if (pending.result === null) return '{"pending":true}';
    state.pending = null;
    return pending.result;
  })()`
}

export async function inspectBrowserPage(request: BrowserRequest, scope: string, script: string,
  run: (script: string) => Promise<string>, isCurrent: () => boolean): Promise<BrowserInspection> {
  const job = ++inspectionSequence
  const deadline = Date.now() + 8000
  const command: InspectionCommand = { action: request.action, scope: scope, job: job, deadline: deadline,
    sourceLimit: BROWSER_SOURCE_LIMIT, start: request.start, max_chars: request.max_chars, limit: request.limit,
    selector: request.selector, resource_id: request.resource_id, resource_type: request.resource_type }
  const ensureCurrent = (): void => {
    if (!isCurrent()) throw new Error('网页或控制权已变更，本次读取已取消')
    if (Date.now() >= deadline) throw new Error(inspectionErrors['expired'])
  }
  let timer = -1
  const timeout = new Promise<string>((_resolve, reject) => {
    timer = setTimeout(() => reject(new Error(inspectionErrors['expired'])), 8000)
  })
  let completed = false
  try {
    ensureCurrent()
    let raw = await Promise.race([run(`(${script})(${JSON.stringify(command)})`), timeout])
    while (true) {
      ensureCurrent()
      const reply = decodeReply(raw)
      if (reply['pending'] !== true) {
        completed = true
        return inspectionResult(reply, request, scope)
      }
      await new Promise<void>((resolve) => { setTimeout(resolve, 80) })
      ensureCurrent()
      raw = await Promise.race([run(pendingScript(scope, job, false)), timeout])
    }
  } finally {
    clearTimeout(timer)
    if (!completed && request.action === 'read_source') {
      run(pendingScript(scope, job, true)).catch((_error: Error): void => {})
    }
  }
}
