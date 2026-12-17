import { Context } from '@kit.AbilityKit'
import { fileIo } from '@kit.CoreFileKit'
import { url, util } from '@kit.ArkTS'
import { http } from '@kit.NetworkKit'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { getAppUiState, setAppUiStateValue } from '../state/AppUiState'
import { PythonWorkspaceSessionCoordinator } from './PythonWorkspaceSessionCoordinator'
import { decodeWorkspaceContent, decodeWorkspaceText, encodeWorkspaceBytes, getWorkspaceMimeType } from '../utils/WorkspaceFileCodec'
import { WorkspaceFileSnapshotItem } from '../utils/WorkspaceDiffUtils'
import {
  PYTHON_MAX_WORKSPACE_FILES
} from './PythonSandboxRuntimePolicy'
import { getSystemFontRegistryService } from './SystemFontRegistryService'

const PYTHON_WORKSPACES_DIRECTORY: string = 'python_workspaces'
const PYTHON_WORKSPACE_DIRECTORY_PREFIX: string = 'session_'
const FULL_ACCESS_PREFIX: string = 'grant_'
const TERMINAL_STATE_PREFIX: string = 'terminal_'
const GIT_STATE_PREFIX: string = 'git_'
const WORKSPACE_HTTP_DOWNLOAD_MAX_LIMIT: number = 100 * 1024 * 1024

export class WorkspaceHttpRequestOptions {
  url: string = ''
  method: string = 'GET'
  headers: Record<string, string> = {}
  bodyBytes?: Uint8Array
  followRedirects: boolean = true
}

export class WorkspaceHttpResponseData {
  statusCode: number = 0
  headers: Record<string, string> = {}
  bodyBytes: Uint8Array = new Uint8Array(0)
}
export const PYTHON_WORKSPACE_MAX_FILES: number = PYTHON_MAX_WORKSPACE_FILES
export const PYTHON_WORKSPACE_MAX_READ_LINES: number = 400
export const PYTHON_WORKSPACE_MAX_READ_CHARACTERS: number = 64 * 1024
export const PYTHON_WORKSPACE_CACHE_GRACE_PERIOD_MS: number = 5 * 60 * 1000
export const PYTHON_WORKSPACE_MAX_DIRECTORIES: number = 512
export const PYTHON_WORKSPACE_FILE_CONFLICT: string = 'PYTHON_WORKSPACE_FILE_CONFLICT'

export class PythonWorkspaceFileData {
  path: string = ''
  content: string = ''
  size: number = 0
  encoding: string = 'utf8'

  constructor(path: string = '', content: string = '', size: number = 0, encoding: string = 'utf8') {
    this.path = path
    this.content = content
    this.size = size
    this.encoding = encoding
  }
}

export class PythonWorkspaceFileInfo {
  path: string = ''
  size: number = 0
  modifiedAt: number = 0
  mimeType: string = ''

  constructor(path: string, size: number, modifiedAt: number) {
    this.path = path
    this.size = size
    this.modifiedAt = modifiedAt
    this.mimeType = getWorkspaceMimeType(path)
  }
}

export class PythonWorkspaceReadResult {
  path: string = ''
  content: string = ''
  modifiedAt: number = 0
  startLine: number = 1
  endLine: number = 0
  totalLines: number = 0
  truncated: boolean = false
  binary: boolean = false
  size: number = 0
  mimeType: string = ''
}

export class PythonWorkspaceCleanupResult {
  scannedFiles: number = 0
  deletedFiles: number = 0
  failedFiles: number = 0
  freedBytes: number = 0
}

export function normalizePythonWorkspacePath(rawPath: string): string {
  let normalized = rawPath.trim().replace(/\\/g, '/')
  while (normalized.startsWith('./')) {
    normalized = normalized.substring(2)
  }
  if (normalized === '' || normalized.length > 240 || normalized.startsWith('/')) {
    throw new Error('工作区文件路径必须是长度不超过 240 的相对路径')
  }
  const segments = normalized.split('/')
  if (segments.length > 8) {
    throw new Error('工作区文件路径最多允许 8 层目录')
  }
  for (let i = 0; i < segments.length; i++) {
    const segment = segments[i]
    if (segment === '' || segment === '.' || segment === '..' ||
      /[\u0000-\u001F\u007F\\/:*?"<>|]/.test(segment)) {
      throw new Error('工作区路径包含空目录名、上级目录或系统不允许的字符')
    }
  }
  return segments.join('/')
}

export function encodePythonWorkspaceSessionDirectory(sessionId: string): string {
  const normalized = sessionId.trim()
  if (normalized === '') {
    throw new Error('当前没有活动会话，无法使用 Python 工作区')
  }
  const rawBytes = new util.TextEncoder().encodeInto(normalized)
  const bytes = rawBytes !== undefined ? rawBytes : new Uint8Array(0)
  if (bytes.byteLength > 128) {
    throw new Error('会话标识过长，无法创建 Python 工作区')
  }
  let encoded = ''
  for (let i = 0; i < bytes.length; i++) {
    encoded += bytes[i].toString(16).padStart(2, '0')
  }
  return `${PYTHON_WORKSPACE_DIRECTORY_PREFIX}${encoded}`
}

export function validatePythonWorkspaceReplacement(oldText: string, newText: string): void {
  if (oldText === '') {
    throw new Error('old_text 不能为空')
  }
  if (oldText === newText) {
    throw new Error('new_text 与 old_text 相同，未执行任何修改')
  }
}

// expectedModifiedAt=0 表示“仅当文件尚不存在时创建”；正数表示调用方基于该版本修改。
// 省略时保持旧调用的覆盖语义，供单一智能体和运行时快照回写兼容使用。
export function validatePythonWorkspaceExpectedModifiedAt(path: string, exists: boolean,
  actualModifiedAt: number, expectedModifiedAt?: number): void {
  if (expectedModifiedAt === undefined) {
    return
  }
  if (!Number.isFinite(expectedModifiedAt) || expectedModifiedAt < 0) {
    throw new Error('expected_modified_at 必须是大于等于 0 的有限数字')
  }
  if (expectedModifiedAt === 0) {
    if (exists) {
      throw new Error(`${PYTHON_WORKSPACE_FILE_CONFLICT}: ${path} 已存在；请重新读取并合并，不能盲目覆盖`)
    }
    return
  }
  if (!exists || actualModifiedAt !== expectedModifiedAt) {
    const actual = exists ? `${actualModifiedAt}` : '文件不存在'
    throw new Error(`${PYTHON_WORKSPACE_FILE_CONFLICT}: ${path} 已被其他智能体修改；` +
      `期望版本 ${expectedModifiedAt}，当前版本 ${actual}。请重新读取并合并，不能盲目重试`)
  }
}

export class PythonWorkspaceService {
  private static instance: PythonWorkspaceService | null = null
  private rootDirectory: string = ''
  private initialized: boolean = false
  private mutationBatchDepth: number = 0
  private mutationNotificationPending: boolean = false
  private sessionCoordinator: PythonWorkspaceSessionCoordinator = new PythonWorkspaceSessionCoordinator()
  private fileVersions: Map<string, number> = new Map()
  private downloads: Map<string, http.HttpRequest> = new Map()
  onFullAccessRevoked: (sessionId: string) => void = (_sessionId: string): void => {}

  private constructor() {}

  static getInstance(): PythonWorkspaceService {
    if (PythonWorkspaceService.instance === null) {
      PythonWorkspaceService.instance = new PythonWorkspaceService()
    }
    return PythonWorkspaceService.instance
  }

  initialize(context: Context): void {
    getSystemFontRegistryService().initialize(context)
    if (this.initialized) {
      return
    }
    this.rootDirectory = `${context.filesDir}/${PYTHON_WORKSPACES_DIRECTORY}`
    if (!this.pathExists(this.rootDirectory)) {
      fileIo.mkdirSync(this.rootDirectory, true)
    }
    this.initialized = true
  }

  isReady(): boolean {
    return this.initialized && this.rootDirectory !== ''
  }

  // The grant is a sibling of the workspace, outside every path available to model tools.
  hasFullAccess(sessionId: string): boolean {
    return this.isReady() && sessionId.trim() !== '' && !this.sessionCoordinator.isDeleted(sessionId) &&
      this.pathExists(this.getFullAccessMarker(sessionId))
  }

  setFullAccess(sessionId: string, enabled: boolean): void {
    this.ensureReady()
    this.assertSessionWritable(sessionId)
    if (this.hasFullAccess(sessionId) === enabled) return
    const marker = this.getFullAccessMarker(sessionId)
    if (enabled) {
      fileIo.closeSync(fileIo.openSync(marker, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY))
    } else {
      fileIo.unlinkSync(marker)
      this.stopFullAccess(sessionId)
    }
    this.notifyWorkspaceChanged()
  }

  private stopFullAccess(sessionId: string): void {
    this.onFullAccessRevoked(sessionId)
    const download = this.downloads.get(sessionId)
    if (download !== undefined) {
      this.downloads.delete(sessionId)
      download.destroy()
    }
  }

  private getFullAccessMarker(sessionId: string): string {
    const encodedId = encodePythonWorkspaceSessionDirectory(sessionId).slice(PYTHON_WORKSPACE_DIRECTORY_PREFIX.length)
    return `${this.rootDirectory}/${FULL_ACCESS_PREFIX}${encodedId}`
  }

  private getTerminalStateFile(sessionId: string): string {
    const encodedId = encodePythonWorkspaceSessionDirectory(sessionId).slice(PYTHON_WORKSPACE_DIRECTORY_PREFIX.length)
    return `${this.rootDirectory}/${TERMINAL_STATE_PREFIX}${encodedId}`
  }

  private getGitStateFile(sessionId: string): string {
    const encodedId = encodePythonWorkspaceSessionDirectory(sessionId).slice(PYTHON_WORKSPACE_DIRECTORY_PREFIX.length)
    return `${this.rootDirectory}/${GIT_STATE_PREFIX}${encodedId}`
  }

  private readSidecarJsonFile(target: string, maxBytes: number): string {
    try {
      if (!this.pathExists(target)) {
        return ''
      }
      const file = fileIo.openSync(target, fileIo.OpenMode.READ_ONLY)
      try {
        const size = fileIo.statSync(file.fd).size
        if (size <= 0 || size > maxBytes) {
          return ''
        }
        const buffer = new ArrayBuffer(size)
        const readCount = fileIo.readSync(file.fd, buffer)
        if (readCount <= 0) {
          return ''
        }
        return util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buffer, 0, readCount))
      } finally {
        fileIo.closeSync(file)
      }
    } catch (_error) {
      return ''
    }
  }

  private writeSidecarJsonFile(target: string, json: string): void {
    try {
      const bytes = this.encodeContent(json)
      const file = fileIo.openSync(
        target,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC
      )
      try {
        fileIo.writeSync(file.fd, bytes.buffer)
      } finally {
        fileIo.closeSync(file)
      }
      this.notifyWorkspaceChanged()
    } catch (_error) {
    }
  }

  readTerminalStateJson(sessionId: string): string {
    if (!this.isReady() || sessionId.trim() === '' || this.sessionCoordinator.isDeleted(sessionId)) {
      return ''
    }
    return this.readSidecarJsonFile(this.getTerminalStateFile(sessionId), 16 * 1024 * 1024)
  }

  writeTerminalStateJson(sessionId: string, json: string): void {
    if (!this.isReady() || sessionId.trim() === '' || this.sessionCoordinator.isDeleted(sessionId)) {
      return
    }
    this.writeSidecarJsonFile(this.getTerminalStateFile(sessionId), json)
  }

  readGitStateJson(sessionId: string): string {
    if (!this.isReady() || sessionId.trim() === '' || this.sessionCoordinator.isDeleted(sessionId)) {
      return ''
    }
    return this.readSidecarJsonFile(this.getGitStateFile(sessionId), 32 * 1024 * 1024)
  }

  writeGitStateJson(sessionId: string, json: string): void {
    if (!this.isReady() || sessionId.trim() === '' || this.sessionCoordinator.isDeleted(sessionId)) {
      return
    }
    this.writeSidecarJsonFile(this.getGitStateFile(sessionId), json)
  }

  clearGitState(sessionId: string): void {
    if (!this.isReady() || sessionId.trim() === '') {
      return
    }
    try {
      const target = this.getGitStateFile(sessionId)
      if (this.pathExists(target)) {
        fileIo.unlinkSync(target)
        this.notifyWorkspaceChanged()
      }
    } catch (_error) {
    }
  }

  async executeHttpRequest(
    sessionId: string,
    options: WorkspaceHttpRequestOptions,
    isCancelled: () => boolean
  ): Promise<WorkspaceHttpResponseData> {
    if (!this.hasFullAccess(sessionId)) {
      throw new Error('网络访问需要工作区联网权限，请先申请 request_full_access')
    }
    const target = url.URL.parseURL(options.url.trim())
    if ((target.protocol !== 'https:' && target.protocol !== 'http:') || !target.hostname ||
      target.username || target.password) {
      throw new Error('请求地址必须是 HTTP 或 HTTPS 网址')
    }
    if (isCancelled()) throw new Error('请求已取消')
    if (this.downloads.has(sessionId)) throw new Error('当前工作区已有网络请求正在进行')
    const request = http.createHttp()
    this.downloads.set(sessionId, request)
    try {
      const upperMethod = options.method.trim().toUpperCase()
      let reqMethod: http.RequestMethod = http.RequestMethod.GET
      if (upperMethod === 'POST') reqMethod = http.RequestMethod.POST
      else if (upperMethod === 'PUT') reqMethod = http.RequestMethod.PUT
      else if (upperMethod === 'DELETE') reqMethod = http.RequestMethod.DELETE
      else if (upperMethod === 'HEAD') reqMethod = http.RequestMethod.HEAD
      else if (upperMethod === 'OPTIONS') reqMethod = http.RequestMethod.OPTIONS
      else if (upperMethod === 'TRACE') reqMethod = http.RequestMethod.TRACE

      let extraData: ArrayBuffer | undefined = undefined
      if (options.bodyBytes !== undefined && options.bodyBytes.byteLength > 0) {
        const rawBuf = new ArrayBuffer(options.bodyBytes.byteLength)
        new Uint8Array(rawBuf).set(options.bodyBytes)
        extraData = rawBuf
      }

      const response = await request.request(target.href, {
        method: reqMethod,
        header: options.headers,
        extraData: extraData,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        maxLimit: WORKSPACE_HTTP_DOWNLOAD_MAX_LIMIT,
        usingCache: false,
        connectTimeout: 15000,
        readTimeout: 60000
      })
      if (this.downloads.get(sessionId) !== request || !this.hasFullAccess(sessionId) || isCancelled()) {
        throw new Error('请求已取消')
      }
      const out = new WorkspaceHttpResponseData()
      out.statusCode = response.responseCode
      if (response.header !== undefined && response.header !== null && typeof response.header === 'object') {
        const hdrObj = response.header as Record<string, Object>
        const keys = Object.keys(hdrObj)
        for (let i = 0; i < keys.length; i++) {
          const k = keys[i]
          const v = hdrObj[k]
          out.headers[k] = Array.isArray(v) ? v.join(', ') : `${v}`
        }
      }
      if (response.result instanceof ArrayBuffer) {
        out.bodyBytes = new Uint8Array(response.result)
      }
      return out
    } finally {
      if (this.downloads.get(sessionId) === request) {
        this.downloads.delete(sessionId)
        request.destroy()
      }
    }
  }

  clearTerminalState(sessionId: string): void {
    if (!this.isReady() || sessionId.trim() === '') {
      return
    }
    try {
      const target = this.getTerminalStateFile(sessionId)
      if (this.pathExists(target)) {
        fileIo.unlinkSync(target)
        this.notifyWorkspaceChanged()
      }
    } catch (_error) {
    }
  }

  async fetchExternalBytes(sessionId: string, source: string, isCancelled: () => boolean): Promise<Uint8Array> {
    if (!this.hasFullAccess(sessionId)) {
      throw new Error('网络访问需要工作区联网权限，请先申请 request_full_access')
    }
    const target = url.URL.parseURL(source.trim())
    if ((target.protocol !== 'https:' && target.protocol !== 'http:') || !target.hostname ||
      target.username || target.password) {
      throw new Error('请求地址必须是 HTTP 或 HTTPS 网址')
    }
    if (isCancelled()) throw new Error('下载已取消')
    if (this.downloads.has(sessionId)) throw new Error('当前工作区已有下载正在进行')
    const request = http.createHttp()
    this.downloads.set(sessionId, request)
    try {
      const response = await request.request(target.href, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        maxLimit: WORKSPACE_HTTP_DOWNLOAD_MAX_LIMIT,
        usingCache: false,
        connectTimeout: 15000,
        readTimeout: 60000
      })
      if (this.downloads.get(sessionId) !== request || !this.hasFullAccess(sessionId) || isCancelled()) {
        throw new Error('下载已取消')
      }
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error(`HTTP ${response.responseCode}`)
      }
      if (!(response.result instanceof ArrayBuffer)) {
        return new Uint8Array(0)
      }
      return new Uint8Array(response.result)
    } finally {
      if (this.downloads.get(sessionId) === request) {
        this.downloads.delete(sessionId)
        request.destroy()
      }
    }
  }

  async downloadFile(sessionId: string, rawPath: string, source: string, isCancelled: () => boolean,
    expectedModifiedAt?: number): Promise<PythonWorkspaceFileInfo> {
    if (!this.hasFullAccess(sessionId)) throw new Error('下载文件需要工作区联网权限，请先调用 request_full_access')
    const path = normalizePythonWorkspacePath(rawPath)
    const target = url.URL.parseURL(source.trim())
    if ((target.protocol !== 'https:' && target.protocol !== 'http:') || !target.hostname ||
      target.username || target.password) {
      throw new Error('下载地址必须是 HTTP 或 HTTPS 网址')
    }
    if (isCancelled()) throw new Error('下载已取消')
    if (this.downloads.has(sessionId)) throw new Error('当前工作区已有下载正在进行')
    const request = http.createHttp()
    this.downloads.set(sessionId, request)
    try {
      const response = await request.request(target.href, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        maxLimit: WORKSPACE_HTTP_DOWNLOAD_MAX_LIMIT,
        usingCache: false,
        connectTimeout: 15000,
        readTimeout: 60000
      })
      if (this.downloads.get(sessionId) !== request || !this.hasFullAccess(sessionId) || isCancelled()) {
        throw new Error('下载已取消')
      }
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error(`文件下载失败，HTTP ${response.responseCode}`)
      }
      if (!(response.result instanceof ArrayBuffer)) throw new Error('下载响应不含文件数据')
      return this.writeBytes(sessionId, path, new Uint8Array(response.result), expectedModifiedAt)
    } finally {
      if (this.downloads.get(sessionId) === request) {
        this.downloads.delete(sessionId)
        request.destroy()
      }
    }
  }

  async runSessionExclusive<T>(sessionId: string, task: () => Promise<T>): Promise<T> {
    return await this.sessionCoordinator.runExclusive(sessionId, task)
  }

  assertSessionWritable(sessionId: string): void {
    this.sessionCoordinator.assertWritable(sessionId)
  }

  writeFile(sessionId: string, rawPath: string, content: string,
    expectedModifiedAt?: number): PythonWorkspaceFileInfo {
    return this.writeBytes(sessionId, rawPath, this.encodeContent(content), expectedModifiedAt)
  }

  writeBytes(sessionId: string, rawPath: string, contentBytes: Uint8Array,
    expectedModifiedAt?: number): PythonWorkspaceFileInfo {
    this.ensureReady()
    this.assertSessionWritable(sessionId)
    const path = normalizePythonWorkspacePath(rawPath)
    const existing = this.listFiles(sessionId)
    let existingModifiedAt = 0
    let fileAlreadyExists = false
    for (let i = 0; i < existing.length; i++) {
      if (existing[i].path === path) {
        existingModifiedAt = existing[i].modifiedAt
        fileAlreadyExists = true
        break
      }
    }
    validatePythonWorkspaceExpectedModifiedAt(path, fileAlreadyExists, existingModifiedAt, expectedModifiedAt)
    if (existing.length >= PYTHON_WORKSPACE_MAX_FILES && !fileAlreadyExists) {
      throw new Error(`Python 工作区最多允许 ${PYTHON_WORKSPACE_MAX_FILES} 个文件`)
    }

    const sessionDirectory = this.ensureSessionDirectory(sessionId)
    const filePath = `${sessionDirectory}/${path}`
    const slashIndex = filePath.lastIndexOf('/')
    const parentDirectory = slashIndex > 0 ? filePath.substring(0, slashIndex) : ''
    if (parentDirectory !== '' && !this.pathExists(parentDirectory)) {
      fileIo.mkdirSync(parentDirectory, true)
    }
    const file = fileIo.openSync(
      filePath,
      fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC
    )
    try {
      let offset = 0
      while (offset < contentBytes.byteLength) {
        const written = fileIo.writeSync(file.fd, contentBytes.slice(offset, offset + 1024 * 1024).buffer)
        if (written <= 0) {
          throw new Error('工作区文件写入不完整')
        }
        offset += written
      }
    } finally {
      fileIo.closeSync(file)
    }
    const stat = fileIo.statSync(filePath)
    const modifiedAt = this.recordFileMutation(sessionId, path, stat.mtime)
    this.notifyWorkspaceChanged()
    return new PythonWorkspaceFileInfo(path, stat.size, modifiedAt)
  }

  appendFile(sessionId: string, rawPath: string, content: string,
    expectedModifiedAt?: number): PythonWorkspaceFileInfo {
    const path = normalizePythonWorkspacePath(rawPath)
    const existing = this.fileExists(sessionId, path) ? this.readWholeFile(sessionId, path) : ''
    return this.writeFile(sessionId, path, existing + content, expectedModifiedAt)
  }

  replaceInFile(sessionId: string, rawPath: string, oldText: string,
    newText: string, expectedModifiedAt?: number): PythonWorkspaceFileInfo {
    const path = normalizePythonWorkspacePath(rawPath)
    validatePythonWorkspaceReplacement(oldText, newText)
    const existing = this.readWholeFile(sessionId, path)
    const firstIndex = existing.indexOf(oldText)
    if (firstIndex < 0) {
      throw new Error('没有在文件中找到 old_text')
    }
    if (existing.indexOf(oldText, firstIndex + oldText.length) >= 0) {
      throw new Error('old_text 在文件中出现多次，请提供更精确的匹配片段')
    }
    const updated = existing.substring(0, firstIndex) + newText +
      existing.substring(firstIndex + oldText.length)
    return this.writeFile(sessionId, path, updated, expectedModifiedAt)
  }

  readFile(sessionId: string, rawPath: string, requestedStartLine: number = 1,
    requestedEndLine: number = 0): PythonWorkspaceReadResult {
    const path = normalizePythonWorkspacePath(rawPath)
    const bytes = this.readBytes(sessionId, path)
    const content = decodeWorkspaceText(bytes, path)
    const result = new PythonWorkspaceReadResult()
    result.path = path
    result.size = bytes.byteLength
    result.mimeType = getWorkspaceMimeType(path)
    result.modifiedAt = this.getFileModifiedAt(sessionId, path)
    if (content === undefined) {
      result.binary = true
      return result
    }
    const lines = content.split('\n')
    const startLine = Math.max(1, Math.floor(requestedStartLine))
    const defaultEndLine = startLine + PYTHON_WORKSPACE_MAX_READ_LINES - 1
    const requestedEnd = requestedEndLine > 0 ? Math.floor(requestedEndLine) : defaultEndLine
    const endLine = Math.min(lines.length, Math.max(startLine, requestedEnd), defaultEndLine)
    let selected = startLine <= lines.length ? lines.slice(startLine - 1, endLine).join('\n') : ''
    let truncatedByCharacters = false
    if (selected.length > PYTHON_WORKSPACE_MAX_READ_CHARACTERS) {
      selected = selected.substring(0, PYTHON_WORKSPACE_MAX_READ_CHARACTERS)
      truncatedByCharacters = true
    }
    result.path = path
    result.content = selected
    result.modifiedAt = this.getFileModifiedAt(sessionId, path)
    result.startLine = startLine
    result.endLine = endLine
    result.totalLines = lines.length
    result.truncated = truncatedByCharacters || endLine < lines.length
    return result
  }

  // 供工作区代码查看与编辑使用：按完整 UTF-8 文本读取全部行，不应用模型工具的截断上限。
  readFullTextFile(sessionId: string, rawPath: string): PythonWorkspaceReadResult {
    const path = normalizePythonWorkspacePath(rawPath)
    const bytes = this.readBytes(sessionId, path)
    const content = decodeWorkspaceText(bytes, path)
    const result = new PythonWorkspaceReadResult()
    result.path = path
    result.size = bytes.byteLength
    result.mimeType = getWorkspaceMimeType(path)
    result.modifiedAt = this.getFileModifiedAt(sessionId, path)
    if (content === undefined) {
      result.binary = true
      return result
    }
    const totalLines = content.split('\n').length
    result.content = content
    result.startLine = 1
    result.endLine = totalLines
    result.totalLines = totalLines
    result.truncated = false
    return result
  }

  listFiles(sessionId: string): PythonWorkspaceFileInfo[] {
    this.ensureReady()
    const sessionDirectory = this.getSessionDirectory(sessionId)
    if (!this.pathExists(sessionDirectory)) {
      return []
    }
    const files: PythonWorkspaceFileInfo[] = []
    this.collectFileInfo(sessionDirectory, '', 0, files)
    for (let i = 0; i < files.length; i++) {
      files[i].modifiedAt = this.observeFileVersion(sessionId, files[i].path, files[i].modifiedAt)
    }
    files.sort((left: PythonWorkspaceFileInfo, right: PythonWorkspaceFileInfo): number =>
      left.path.localeCompare(right.path))
    return files
  }

  listDirectories(sessionId: string): string[] {
    this.ensureReady()
    const sessionDirectory = this.getSessionDirectory(sessionId)
    if (!this.pathExists(sessionDirectory)) {
      return []
    }
    const directories: string[] = []
    this.collectDirectories(sessionDirectory, '', 0, directories)
    directories.sort((left: string, right: string): number => left.localeCompare(right))
    return directories
  }

  createDirectory(sessionId: string, rawPath: string): string {
    this.ensureReady()
    this.assertSessionWritable(sessionId)
    const path = normalizePythonWorkspacePath(rawPath)
    const directories = this.listDirectories(sessionId)
    if (directories.includes(path)) {
      throw new Error(`工作区文件夹已存在: ${path}`)
    }
    const sessionDirectory = this.ensureSessionDirectory(sessionId)
    const segments = path.split('/')
    let currentDirectory = sessionDirectory
    let missingDirectories = 0
    for (let i = 0; i < segments.length; i++) {
      currentDirectory = `${currentDirectory}/${segments[i]}`
      if (!this.pathExists(currentDirectory)) {
        missingDirectories += 1
      }
    }
    if (directories.length + missingDirectories > PYTHON_WORKSPACE_MAX_DIRECTORIES) {
      throw new Error(`Python 工作区最多允许 ${PYTHON_WORKSPACE_MAX_DIRECTORIES} 个文件夹`)
    }
    const targetPath = `${sessionDirectory}/${path}`
    if (this.pathExists(targetPath)) {
      throw new Error(`工作区路径已被文件占用: ${path}`)
    }
    fileIo.mkdirSync(targetPath, true)
    this.notifyWorkspaceChanged()
    return path
  }

  captureFileSnapshots(sessionId: string): WorkspaceFileSnapshotItem[] {
    const infos = this.listFiles(sessionId)
    const items: WorkspaceFileSnapshotItem[] = []
    for (let i = 0; i < infos.length; i++) {
      items.push(new WorkspaceFileSnapshotItem(
        infos[i].path,
        this.readBytes(sessionId, infos[i].path),
        infos[i].modifiedAt,
        infos[i].mimeType
      ))
    }
    return items
  }

  snapshot(sessionId: string): PythonWorkspaceFileData[] {
    const infos = this.listFiles(sessionId)
    const snapshot: PythonWorkspaceFileData[] = []
    for (let i = 0; i < infos.length; i++) {
      snapshot.push(new PythonWorkspaceFileData(
        infos[i].path,
        encodeWorkspaceBytes(this.readBytes(sessionId, infos[i].path)),
        infos[i].size,
        'base64'
      ))
    }
    return snapshot
  }

  syncSnapshot(sessionId: string, files: PythonWorkspaceFileData[]): void {
    this.assertSessionWritable(sessionId)
    this.validateSnapshot(files)
    this.mutationBatchDepth += 1
    try {
      const existing = this.listFiles(sessionId)
      const incomingPaths: string[] = []
      const incomingSizes: number[] = []
      for (let i = 0; i < files.length; i++) {
        incomingPaths.push(normalizePythonWorkspacePath(files[i].path))
        incomingSizes.push(decodeWorkspaceContent(files[i].content, files[i].encoding).byteLength)
      }
      for (let i = 0; i < existing.length; i++) {
        if (!incomingPaths.includes(existing[i].path)) {
          this.deleteFile(sessionId, existing[i].path)
        }
      }

      // 先写入体积缩小的文件，再写入新增或增长的文件。这样即使最终快照在总量限制内，
      // 也不会因回写顺序造成短暂超限，同时避免先清空整个工作区带来的数据丢失窗口。
      const writeOrder: number[] = []
      for (let i = 0; i < files.length; i++) {
        writeOrder.push(i)
      }
      writeOrder.sort((left: number, right: number): number =>
        this.fileSizeDelta(incomingPaths[left], incomingSizes[left], existing) -
          this.fileSizeDelta(incomingPaths[right], incomingSizes[right], existing))
      for (let i = 0; i < writeOrder.length; i++) {
        const index = writeOrder[i]
        this.writeBytes(sessionId, incomingPaths[index],
          decodeWorkspaceContent(files[index].content, files[index].encoding))
      }
    } finally {
      this.finishMutationBatch()
    }
  }

  deleteFile(sessionId: string, rawPath: string, expectedModifiedAt?: number): boolean {
    this.ensureReady()
    this.assertSessionWritable(sessionId)
    const path = normalizePythonWorkspacePath(rawPath)
    const sessionDirectory = this.getSessionDirectory(sessionId)
    const filePath = `${sessionDirectory}/${path}`
    const exists = this.pathExists(filePath)
    const modifiedAt = exists
      ? this.observeFileVersion(sessionId, path, fileIo.statSync(filePath).mtime) : 0
    validatePythonWorkspaceExpectedModifiedAt(path, exists, modifiedAt, expectedModifiedAt)
    if (!exists) {
      return false
    }
    fileIo.unlinkSync(filePath)
    this.fileVersions.delete(this.buildFileVersionKey(sessionId, path))
    this.notifyWorkspaceChanged()
    return true
  }

  deleteDirectory(sessionId: string, rawPath: string): boolean {
    this.ensureReady()
    this.assertSessionWritable(sessionId)
    const path = normalizePythonWorkspacePath(rawPath)
    const sessionDirectory = this.getSessionDirectory(sessionId)
    const directoryPath = `${sessionDirectory}/${path}`
    if (!this.pathExists(directoryPath) || !fileIo.statSync(directoryPath).isDirectory()) {
      return false
    }
    this.deleteRecursively(directoryPath)
    this.clearDirectoryFileVersions(sessionId, path)
    this.notifyWorkspaceChanged()
    return true
  }

  completeSessionDeletion(sessionId: string): boolean {
    this.ensureReady()
    this.sessionCoordinator.markDeleted(sessionId)
    this.clearSessionFileVersions(sessionId)
    const directory = this.getSessionDirectory(sessionId)
    this.stopFullAccess(sessionId)
    const marker = this.getFullAccessMarker(sessionId)
    const terminalState = this.getTerminalStateFile(sessionId)
    const gitState = this.getGitStateFile(sessionId)
    const granted = this.pathExists(marker)
    const hasTerminalState = this.pathExists(terminalState)
    const hasGitState = this.pathExists(gitState)
    const hasDirectory = this.pathExists(directory)
    if (granted) fileIo.unlinkSync(marker)
    if (hasTerminalState) fileIo.unlinkSync(terminalState)
    if (hasGitState) fileIo.unlinkSync(gitState)
    if (hasDirectory) this.deleteRecursively(directory)
    if (granted || hasTerminalState || hasGitState || hasDirectory) this.notifyWorkspaceChanged()
    return true
  }

  restoreSessionAfterFailedDeletion(sessionId: string): void {
    this.sessionCoordinator.restore(sessionId)
  }

  cleanupOrphanedWorkspaces(validSessionIds: string[], cleanupStartedAt: number): PythonWorkspaceCleanupResult {
    this.ensureReady()
    const result = new PythonWorkspaceCleanupResult()
    const validDirectories: string[] = []
    for (let i = 0; i < validSessionIds.length; i++) {
      validDirectories.push(encodePythonWorkspaceSessionDirectory(validSessionIds[i]))
    }
    const activeDirectories: string[] = []
    const activeSessionIds = this.sessionCoordinator.listActiveSessionIds()
    for (let i = 0; i < activeSessionIds.length; i++) {
      activeDirectories.push(encodePythonWorkspaceSessionDirectory(activeSessionIds[i]))
    }
    const entries = fileIo.listFileSync(this.rootDirectory)
    for (let i = 0; i < entries.length; i++) {
      const entryPath = `${this.rootDirectory}/${entries[i]}`
      const stat = fileIo.statSync(entryPath)
      const isGrant = stat.isFile() && entries[i].startsWith(FULL_ACCESS_PREFIX)
      const isTerminalState = stat.isFile() && entries[i].startsWith(TERMINAL_STATE_PREFIX)
      const isGitState = stat.isFile() && entries[i].startsWith(GIT_STATE_PREFIX)
      const isSidecarFile = isGrant || isTerminalState || isGitState
      if (!stat.isDirectory() && !isSidecarFile) {
        continue
      }
      const owner = isGrant
        ? PYTHON_WORKSPACE_DIRECTORY_PREFIX + entries[i].slice(FULL_ACCESS_PREFIX.length)
        : isTerminalState
          ? PYTHON_WORKSPACE_DIRECTORY_PREFIX + entries[i].slice(TERMINAL_STATE_PREFIX.length)
          : isGitState
            ? PYTHON_WORKSPACE_DIRECTORY_PREFIX + entries[i].slice(GIT_STATE_PREFIX.length)
            : entries[i]
      const fileCount = isSidecarFile ? 1 : this.countFiles(entryPath)
      result.scannedFiles += fileCount
      // fileIo.Stat.mtime is in seconds; cleanupStartedAt and the grace period are milliseconds.
      const modifiedAt = (isSidecarFile ? stat.mtime : this.getLatestModifiedAt(entryPath)) * 1000
      if (validDirectories.includes(owner) || activeDirectories.includes(owner) ||
        modifiedAt > cleanupStartedAt - PYTHON_WORKSPACE_CACHE_GRACE_PERIOD_MS) {
        continue
      }
      const entryBytes = isSidecarFile ? stat.size : this.computeDirectoryBytes(entryPath)
      try {
        if (isSidecarFile) fileIo.unlinkSync(entryPath)
        else this.deleteRecursively(entryPath)
        result.deletedFiles += fileCount
        result.freedBytes += entryBytes
      } catch (error) {
        console.error('PythonWorkspaceService', `Failed to clean orphan workspace: ${JSON.stringify(error)}`)
        result.failedFiles += Math.max(1, fileCount)
      }
    }
    if (result.deletedFiles > 0) {
      this.notifyWorkspaceChanged()
    }
    return result
  }

  estimateOrphanedWorkspacesBytes(validSessionIds: string[], asOfMs: number): number {
    if (!this.isReady()) {
      return 0
    }
    const validDirectories: string[] = []
    for (let i = 0; i < validSessionIds.length; i++) {
      validDirectories.push(encodePythonWorkspaceSessionDirectory(validSessionIds[i]))
    }
    const activeDirectories: string[] = []
    const activeSessionIds = this.sessionCoordinator.listActiveSessionIds()
    for (let i = 0; i < activeSessionIds.length; i++) {
      activeDirectories.push(encodePythonWorkspaceSessionDirectory(activeSessionIds[i]))
    }
    let totalBytes = 0
    try {
      const entries = fileIo.listFileSync(this.rootDirectory)
      for (let i = 0; i < entries.length; i++) {
        const entryPath = `${this.rootDirectory}/${entries[i]}`
        try {
          const stat = fileIo.statSync(entryPath)
          const isGrant = stat.isFile() && entries[i].startsWith(FULL_ACCESS_PREFIX)
          const isTerminalState = stat.isFile() && entries[i].startsWith(TERMINAL_STATE_PREFIX)
          const isGitState = stat.isFile() && entries[i].startsWith(GIT_STATE_PREFIX)
          const isSidecarFile = isGrant || isTerminalState || isGitState
          if (!stat.isDirectory() && !isSidecarFile) {
            continue
          }
          const owner = isGrant
            ? PYTHON_WORKSPACE_DIRECTORY_PREFIX + entries[i].slice(FULL_ACCESS_PREFIX.length)
            : isTerminalState
              ? PYTHON_WORKSPACE_DIRECTORY_PREFIX + entries[i].slice(TERMINAL_STATE_PREFIX.length)
              : isGitState
                ? PYTHON_WORKSPACE_DIRECTORY_PREFIX + entries[i].slice(GIT_STATE_PREFIX.length)
                : entries[i]
          const modifiedAt = (isSidecarFile ? stat.mtime : this.getLatestModifiedAt(entryPath)) * 1000
          if (validDirectories.includes(owner) || activeDirectories.includes(owner) ||
            modifiedAt > asOfMs - PYTHON_WORKSPACE_CACHE_GRACE_PERIOD_MS) {
            continue
          }
          totalBytes += isSidecarFile ? stat.size : this.computeDirectoryBytes(entryPath)
        } catch (_entryErr) {
        }
      }
    } catch (_err) {
    }
    return totalBytes
  }

  private computeDirectoryBytes(directoryPath: string): number {
    let total = 0
    try {
      const entries = fileIo.listFileSync(directoryPath)
      for (let i = 0; i < entries.length; i++) {
        const childPath = `${directoryPath}/${entries[i]}`
        try {
          const stat = fileIo.statSync(childPath)
          if (stat.isDirectory()) {
            total += this.computeDirectoryBytes(childPath)
          } else if (stat.isFile()) {
            total += stat.size
          }
        } catch (_entryErr) {
        }
      }
    } catch (_err) {
    }
    return total
  }

  private notifyWorkspaceChanged(): void {
    if (this.mutationBatchDepth > 0) {
      this.mutationNotificationPending = true
      return
    }
    this.publishWorkspaceChanged()
  }

  private finishMutationBatch(): void {
    this.mutationBatchDepth = Math.max(0, this.mutationBatchDepth - 1)
    if (this.mutationBatchDepth === 0 && this.mutationNotificationPending) {
      this.mutationNotificationPending = false
      this.publishWorkspaceChanged()
    }
  }

  private publishWorkspaceChanged(): void {
    const current = getAppUiState().pythonWorkspaceRefreshAt
    const now = Date.now()
    setAppUiStateValue(AppStorageKeys.PYTHON_WORKSPACE_REFRESH_AT, now > current ? now : current + 1)
  }

  private validateSnapshot(files: PythonWorkspaceFileData[]): void {
    if (files.length > PYTHON_WORKSPACE_MAX_FILES) {
      throw new Error(`Python 工作区最多允许 ${PYTHON_WORKSPACE_MAX_FILES} 个文件`)
    }
    const paths: string[] = []
    for (let i = 0; i < files.length; i++) {
      const path = normalizePythonWorkspacePath(files[i].path)
      if (paths.includes(path)) {
        throw new Error(`Python 工作区包含重复路径: ${path}`)
      }
      for (let j = 0; j < paths.length; j++) {
        if (paths[j].startsWith(path + '/') || path.startsWith(paths[j] + '/')) {
          throw new Error('工作区快照文件与文件夹路径冲突')
        }
      }
      paths.push(path)
      const size = decodeWorkspaceContent(files[i].content, files[i].encoding).byteLength
      if (files[i].encoding === 'base64' && files[i].size !== size) {
        throw new Error('工作区快照文件大小不匹配')
      }
    }
  }

  private collectFileInfo(directory: string, relativeDirectory: string, depth: number,
    files: PythonWorkspaceFileInfo[]): void {
    if (depth > 8 || files.length >= PYTHON_WORKSPACE_MAX_FILES) {
      return
    }
    const entries = fileIo.listFileSync(directory)
    for (let i = 0; i < entries.length && files.length < PYTHON_WORKSPACE_MAX_FILES; i++) {
      const fullPath = `${directory}/${entries[i]}`
      const relativePath = relativeDirectory === '' ? entries[i] : `${relativeDirectory}/${entries[i]}`
      const stat = fileIo.statSync(fullPath)
      if (stat.isDirectory()) {
        this.collectFileInfo(fullPath, relativePath, depth + 1, files)
      } else {
        files.push(new PythonWorkspaceFileInfo(relativePath, stat.size, stat.mtime))
      }
    }
  }

  private collectDirectories(directory: string, relativeDirectory: string, depth: number,
    directories: string[]): void {
    if (depth >= 8 || directories.length >= PYTHON_WORKSPACE_MAX_DIRECTORIES) {
      return
    }
    const entries = fileIo.listFileSync(directory)
    for (let i = 0; i < entries.length && directories.length < PYTHON_WORKSPACE_MAX_DIRECTORIES; i++) {
      const fullPath = `${directory}/${entries[i]}`
      const stat = fileIo.statSync(fullPath)
      if (!stat.isDirectory()) {
        continue
      }
      const relativePath = relativeDirectory === '' ? entries[i] : `${relativeDirectory}/${entries[i]}`
      directories.push(relativePath)
      this.collectDirectories(fullPath, relativePath, depth + 1, directories)
    }
  }

  private readWholeFile(sessionId: string, path: string): string {
    const content = decodeWorkspaceText(this.readBytes(sessionId, path), path)
    if (content === undefined) {
      throw new Error('此文件不是 UTF-8 文本；请使用 Python 二进制读写或对应的文档/图片工具')
    }
    return content
  }

  getFilePath(sessionId: string, path: string): string {
    this.ensureReady()
    this.assertSessionWritable(sessionId)
    const normalizedPath = normalizePythonWorkspacePath(path)
    const filePath = `${this.getSessionDirectory(sessionId)}/${normalizedPath}`
    if (!this.pathExists(filePath)) {
      throw new Error(`工作区文件不存在: ${normalizedPath}`)
    }
    const stat = fileIo.statSync(filePath)
    if (!stat.isFile()) {
      throw new Error('工作区路径不是普通文件')
    }
    return filePath
  }

  readBytes(sessionId: string, path: string): Uint8Array {
    const filePath = this.getFilePath(sessionId, path)
    const file = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY)
    try {
      const size = fileIo.statSync(file.fd).size
      const bytes = new Uint8Array(size)
      let offset = 0
      while (offset < size) {
        const chunk = new ArrayBuffer(Math.min(1024 * 1024, size - offset))
        const count = fileIo.readSync(file.fd, chunk)
        if (count <= 0) {
          throw new Error('工作区文件读取不完整')
        }
        bytes.set(new Uint8Array(chunk, 0, count), offset)
        offset += count
      }
      return bytes
    } finally {
      fileIo.closeSync(file)
    }
  }

  private fileExists(sessionId: string, path: string): boolean {
    return this.pathExists(`${this.getSessionDirectory(sessionId)}/${normalizePythonWorkspacePath(path)}`)
  }

  private getFileModifiedAt(sessionId: string, path: string): number {
    const normalizedPath = normalizePythonWorkspacePath(path)
    const filePath = `${this.getSessionDirectory(sessionId)}/${normalizedPath}`
    if (!this.pathExists(filePath)) {
      throw new Error(`工作区文件不存在: ${normalizedPath}`)
    }
    return this.observeFileVersion(sessionId, normalizedPath, fileIo.statSync(filePath).mtime)
  }

  private buildFileVersionKey(sessionId: string, path: string): string {
    return `${sessionId.trim()}\u0000${path}`
  }

  private observeFileVersion(sessionId: string, path: string, filesystemModifiedAt: number): number {
    const key = this.buildFileVersionKey(sessionId, path)
    const recorded = this.fileVersions.get(key)
    if (recorded !== undefined && recorded >= filesystemModifiedAt) {
      return recorded
    }
    this.fileVersions.set(key, filesystemModifiedAt)
    return filesystemModifiedAt
  }

  private recordFileMutation(sessionId: string, path: string, filesystemModifiedAt: number): number {
    const key = this.buildFileVersionKey(sessionId, path)
    const previous = this.fileVersions.get(key) ?? 0
    const next = Math.max(filesystemModifiedAt, Date.now(), previous + 1)
    this.fileVersions.set(key, next)
    return next
  }

  private clearDirectoryFileVersions(sessionId: string, directory: string): void {
    const prefix = `${sessionId.trim()}\u0000${directory}/`
    const keys = Array.from(this.fileVersions.keys())
    for (let i = 0; i < keys.length; i++) {
      if (keys[i].startsWith(prefix)) {
        this.fileVersions.delete(keys[i])
      }
    }
  }

  private clearSessionFileVersions(sessionId: string): void {
    const prefix = `${sessionId.trim()}\u0000`
    const keys = Array.from(this.fileVersions.keys())
    for (let i = 0; i < keys.length; i++) {
      if (keys[i].startsWith(prefix)) {
        this.fileVersions.delete(keys[i])
      }
    }
  }

  private fileSizeDelta(path: string, incomingSize: number, existing: PythonWorkspaceFileInfo[]): number {
    for (let i = 0; i < existing.length; i++) {
      if (existing[i].path === path) {
        return incomingSize - existing[i].size
      }
    }
    return incomingSize
  }

  private encodeContent(content: string): Uint8Array {
    if (content.length === 0) {
      return new Uint8Array(0)
    }
    const encoded = new util.TextEncoder().encodeInto(content)
    return encoded !== undefined ? encoded : new Uint8Array(0)
  }

  private ensureReady(): void {
    if (!this.isReady()) {
      throw new Error('Python 工作区存储尚未初始化')
    }
  }

  private getSessionDirectory(sessionId: string): string {
    this.ensureReady()
    return `${this.rootDirectory}/${encodePythonWorkspaceSessionDirectory(sessionId)}`
  }

  private ensureSessionDirectory(sessionId: string): string {
    const directory = this.getSessionDirectory(sessionId)
    if (!this.pathExists(directory)) {
      fileIo.mkdirSync(directory, true)
    }
    return directory
  }

  private pathExists(path: string): boolean {
    try {
      return fileIo.accessSync(path)
    } catch (_error) {
      return false
    }
  }

  private deleteRecursively(path: string): void {
    const children = fileIo.listFileSync(path)
    for (let i = 0; i < children.length; i++) {
      const childPath = `${path}/${children[i]}`
      const stat = fileIo.statSync(childPath)
      if (stat.isDirectory()) {
        this.deleteRecursively(childPath)
      } else {
        fileIo.unlinkSync(childPath)
      }
    }
    fileIo.rmdirSync(path)
  }

  private countFiles(path: string): number {
    let count = 0
    const entries = fileIo.listFileSync(path)
    for (let i = 0; i < entries.length; i++) {
      const childPath = `${path}/${entries[i]}`
      const stat = fileIo.statSync(childPath)
      count += stat.isDirectory() ? this.countFiles(childPath) : 1
    }
    return count
  }

  private getLatestModifiedAt(path: string): number {
    let latest = fileIo.statSync(path).mtime
    const entries = fileIo.listFileSync(path)
    for (let i = 0; i < entries.length; i++) {
      const childPath = `${path}/${entries[i]}`
      const stat = fileIo.statSync(childPath)
      latest = Math.max(latest, stat.isDirectory() ? this.getLatestModifiedAt(childPath) : stat.mtime)
    }
    return latest
  }
}

export function getPythonWorkspaceService(): PythonWorkspaceService {
  return PythonWorkspaceService.getInstance()
}
