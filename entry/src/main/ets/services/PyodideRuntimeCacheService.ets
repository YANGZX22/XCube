import { common } from '@kit.AbilityKit'
import { fileIo } from '@kit.CoreFileKit'
import { http } from '@kit.NetworkKit'
import { hilog } from '@kit.PerformanceAnalysisKit'

const DOMAIN = 0x0002
const TAG = 'PyodideRuntimeCache'

export const PYODIDE_CDN_ORIGIN_PREFIX: string = 'https://cdn.jsdelivr.net/pyodide/'

export const PYODIDE_MIRROR_BASES: readonly string[] = [
  'https://fastly.jsdelivr.net/pyodide/',
  'https://jsd.onmicrosoft.cn/pyodide/',
  'https://cdn.jsdelivr.net/pyodide/',
  'https://gcore.jsdelivr.net/pyodide/',
  'https://testingcf.jsdelivr.net/pyodide/'
]

export const PYODIDE_CACHE_DIR_NAME: string = 'pyodide_runtime_cache'
export const PYODIDE_HTTP_MAX_LIMIT: number = 100 * 1024 * 1024
const PYODIDE_CONNECT_TIMEOUT_MS: number = 6000
const PYODIDE_READ_TIMEOUT_MS: number = 45000
const PYODIDE_MAX_REL_PATH_LENGTH: number = 512
const SAFE_SEGMENT_PATTERN: RegExp = /^[A-Za-z0-9._@%+-]+$/

function stripQueryAndFragment(path: string): string {
  let end = path.length
  const qIdx = path.indexOf('?')
  if (qIdx >= 0 && qIdx < end) {
    end = qIdx
  }
  const hashIdx = path.indexOf('#')
  if (hashIdx >= 0 && hashIdx < end) {
    end = hashIdx
  }
  return path.substring(0, end)
}

export function extractPyodideRelativePath(url: string): string | null {
  if (typeof url !== 'string' || url === '') {
    return null
  }
  let rawRelative = ''
  if (url.startsWith(PYODIDE_CDN_ORIGIN_PREFIX)) {
    rawRelative = url.substring(PYODIDE_CDN_ORIGIN_PREFIX.length)
  } else {
    let matched = false
    for (let i = 0; i < PYODIDE_MIRROR_BASES.length; i++) {
      const base = PYODIDE_MIRROR_BASES[i]
      if (url.startsWith(base)) {
        rawRelative = url.substring(base.length)
        matched = true
        break
      }
    }
    if (!matched) {
      return null
    }
  }

  const clean = stripQueryAndFragment(rawRelative).replace(/^\/+/, '')
  if (clean === '' || clean.length > PYODIDE_MAX_REL_PATH_LENGTH || clean.includes('\\')) {
    return null
  }

  const segments = clean.split('/')
  const normalized: string[] = []
  for (let i = 0; i < segments.length; i++) {
    const seg = segments[i]
    if (seg === '' || seg === '.' || seg === '..' || !SAFE_SEGMENT_PATTERN.test(seg)) {
      return null
    }
    normalized.push(seg)
  }
  if (normalized.length === 0) {
    return null
  }
  return normalized.join('/')
}

export function getPyodideAssetMimeType(relPath: string): string {
  const lower = relPath.toLowerCase()
  if (lower.endsWith('.wasm')) {
    return 'application/wasm'
  }
  if (lower.endsWith('.js') || lower.endsWith('.mjs')) {
    return 'text/javascript'
  }
  if (lower.endsWith('.json')) {
    return 'application/json'
  }
  if (lower.endsWith('.zip') || lower.endsWith('.whl')) {
    return 'application/zip'
  }
  if (lower.endsWith('.tar')) {
    return 'application/x-tar'
  }
  if (lower.endsWith('.txt') || lower.endsWith('.md') || lower.endsWith('.py')) {
    return 'text/plain'
  }
  return 'application/octet-stream'
}

export function getPyodideAssetEncoding(mimeType: string): string {
  if (mimeType === 'text/javascript' || mimeType === 'application/json' || mimeType === 'text/plain') {
    return 'utf-8'
  }
  return ''
}

function skipBomAndWhitespace(bytes: Uint8Array): number {
  let offset = 0
  if (bytes.byteLength >= 3 && bytes[0] === 0xEF && bytes[1] === 0xBB && bytes[2] === 0xBF) {
    offset = 3
  }
  while (offset < bytes.byteLength) {
    const ch = bytes[offset]
    if (ch === 0x20 || ch === 0x09 || ch === 0x0A || ch === 0x0D) {
      offset += 1
    } else {
      break
    }
  }
  return offset
}

function readAsciiPrefixLower(bytes: Uint8Array, start: number, maxLen: number): string {
  let result = ''
  const limit = Math.min(bytes.byteLength, start + maxLen)
  for (let i = start; i < limit; i++) {
    result += String.fromCharCode(bytes[i])
  }
  return result.toLowerCase()
}

export function validatePyodideAssetBytes(relPath: string, data: ArrayBuffer): boolean {
  if (data.byteLength <= 0) {
    return false
  }
  const lower = relPath.toLowerCase()
  const bytes = new Uint8Array(data)

  if (lower.endsWith('.wasm')) {
    return bytes.byteLength >= 4 &&
      bytes[0] === 0x00 && bytes[1] === 0x61 && bytes[2] === 0x73 && bytes[3] === 0x6D
  }
  if (lower.endsWith('.zip') || lower.endsWith('.whl')) {
    return bytes.byteLength >= 4 && bytes[0] === 0x50 && bytes[1] === 0x4B
  }
  if (lower.endsWith('.tar')) {
    return bytes.byteLength >= 512
  }
  if (lower.endsWith('.json')) {
    const offset = skipBomAndWhitespace(bytes)
    if (offset >= bytes.byteLength) {
      return false
    }
    const first = bytes[offset]
    return first === 0x7B || first === 0x5B
  }
  if (lower.endsWith('.js') || lower.endsWith('.mjs')) {
    const offset = skipBomAndWhitespace(bytes)
    if (offset >= bytes.byteLength) {
      return false
    }
    const prefix = readAsciiPrefixLower(bytes, offset, 24)
    if (prefix.startsWith('<!doctype') || prefix.startsWith('<html') || prefix.startsWith('<?xml')) {
      return false
    }
    return true
  }
  return true
}

export function buildOrderedPyodideMirrorUrls(relPath: string, preferredBase: string = ''): string[] {
  const bases: string[] = []
  if (preferredBase !== '' && PYODIDE_MIRROR_BASES.includes(preferredBase)) {
    bases.push(preferredBase)
  }
  for (let i = 0; i < PYODIDE_MIRROR_BASES.length; i++) {
    const base = PYODIDE_MIRROR_BASES[i]
    if (!bases.includes(base)) {
      bases.push(base)
    }
  }
  const urls: string[] = []
  for (let i = 0; i < bases.length; i++) {
    urls.push(`${bases[i]}${relPath}`)
  }
  return urls
}

function extractHostLabel(url: string): string {
  const withoutScheme = url.replace(/^https?:\/\//i, '')
  const slashIdx = withoutScheme.indexOf('/')
  return slashIdx >= 0 ? withoutScheme.substring(0, slashIdx) : withoutScheme
}

function formatErrorMessage(err: Object): string {
  if (err instanceof Error && err.message !== '') {
    return err.message
  }
  try {
    const raw = JSON.stringify(err)
    return raw !== undefined && raw !== '{}' ? raw : `${err}`
  } catch (_e) {
    return `${err}`
  }
}

export class PyodideRuntimeCacheService {
  private static instance: PyodideRuntimeCacheService | null = null

  private cacheRootDir: string = ''
  private preferredMirrorBase: string = ''
  private inFlight: Map<string, Promise<ArrayBuffer>> = new Map()
  private tempSeq: number = 0

  static getInstance(): PyodideRuntimeCacheService {
    if (PyodideRuntimeCacheService.instance === null) {
      PyodideRuntimeCacheService.instance = new PyodideRuntimeCacheService()
    }
    return PyodideRuntimeCacheService.instance
  }

  initialize(context: common.Context | undefined): void {
    if (context === undefined) {
      return
    }
    const filesDir = context.filesDir ?? ''
    if (filesDir === '') {
      return
    }
    const targetDir = `${filesDir}/${PYODIDE_CACHE_DIR_NAME}`
    if (this.cacheRootDir === targetDir) {
      return
    }
    this.cacheRootDir = targetDir
    this.ensureDirRecursive(targetDir)
    hilog.info(DOMAIN, TAG, `Initialized persistent Pyodide cache at ${targetDir}`)
  }

  getCacheRootDir(): string {
    return this.cacheRootDir
  }

  getPreferredMirrorBase(): string {
    return this.preferredMirrorBase
  }

  setPreferredMirrorBase(base: string): void {
    if (base === '' || PYODIDE_MIRROR_BASES.includes(base)) {
      this.preferredMirrorBase = base
    }
  }

  private resolveCacheFilePath(relPath: string): string {
    if (this.cacheRootDir === '' || relPath === '') {
      return ''
    }
    return `${this.cacheRootDir}/${relPath}`
  }

  private ensureDirRecursive(dirPath: string): void {
    if (dirPath === '') {
      return
    }
    try {
      if (fileIo.accessSync(dirPath)) {
        return
      }
    } catch (_e) {
      // Directory does not exist yet; create it below.
    }
    const lastSlash = dirPath.lastIndexOf('/')
    if (lastSlash > 0) {
      this.ensureDirRecursive(dirPath.substring(0, lastSlash))
    }
    try {
      fileIo.mkdirSync(dirPath)
    } catch (_e) {
      // Ignore concurrent mkdir races if the directory already exists.
    }
  }

  readCachedAsset(relPath: string): ArrayBuffer | null {
    const filePath = this.resolveCacheFilePath(relPath)
    if (filePath === '') {
      return null
    }
    try {
      if (!fileIo.accessSync(filePath)) {
        return null
      }
      const stat = fileIo.statSync(filePath)
      if (!stat.isFile() || stat.size <= 0 || stat.size > PYODIDE_HTTP_MAX_LIMIT) {
        this.safeUnlink(filePath)
        return null
      }
      const size = stat.size
      const buffer = new ArrayBuffer(size)
      const file = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY)
      try {
        let offset = fileIo.readSync(file.fd, buffer)
        if (offset < 0) {
          this.safeUnlink(filePath)
          return null
        }
        if (offset < size) {
          const target = new Uint8Array(buffer)
          const chunkSize = Math.min(1024 * 1024, size - offset)
          const chunkBuf = new ArrayBuffer(chunkSize)
          while (offset < size) {
            const toRead = Math.min(chunkSize, size - offset)
            const readLen = fileIo.readSync(file.fd, chunkBuf, { offset: offset, length: toRead })
            if (readLen <= 0) {
              break
            }
            target.set(new Uint8Array(chunkBuf, 0, readLen), offset)
            offset += readLen
          }
        }
        if (offset !== size) {
          this.safeUnlink(filePath)
          return null
        }
      } finally {
        fileIo.closeSync(file)
      }
      if (!validatePyodideAssetBytes(relPath, buffer)) {
        hilog.warn(DOMAIN, TAG, `Removing corrupted cached Pyodide asset: ${relPath}`)
        this.safeUnlink(filePath)
        return null
      }
      return buffer
    } catch (err) {
      hilog.warn(DOMAIN, TAG, `Read cached Pyodide asset failed (${relPath}): ${formatErrorMessage(err as Object)}`)
      return null
    }
  }

  private writeCachedAsset(relPath: string, data: ArrayBuffer): void {
    const filePath = this.resolveCacheFilePath(relPath)
    if (filePath === '' || data.byteLength <= 0) {
      return
    }
    const lastSlash = filePath.lastIndexOf('/')
    if (lastSlash > 0) {
      this.ensureDirRecursive(filePath.substring(0, lastSlash))
    }
    this.tempSeq += 1
    const tmpPath = `${filePath}.tmp.${Date.now()}.${this.tempSeq}`
    try {
      let written = 0
      const file = fileIo.openSync(
        tmpPath,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY
      )
      try {
        written = fileIo.writeSync(file.fd, data)
      } finally {
        fileIo.closeSync(file)
      }
      if (written !== data.byteLength) {
        this.safeUnlink(tmpPath)
        hilog.warn(DOMAIN, TAG, `Incomplete cache write for ${relPath}: ${written}/${data.byteLength}`)
        return
      }
      fileIo.renameSync(tmpPath, filePath)
    } catch (err) {
      this.safeUnlink(tmpPath)
      hilog.warn(DOMAIN, TAG, `Write cached Pyodide asset failed (${relPath}): ${formatErrorMessage(err as Object)}`)
    }
  }

  private safeUnlink(path: string): void {
    try {
      if (fileIo.accessSync(path)) {
        fileIo.unlinkSync(path)
      }
    } catch (_e) {
      // Ignore cleanup failures.
    }
  }

  fetchAndCacheAsset(relPath: string): Promise<ArrayBuffer> {
    const cached = this.readCachedAsset(relPath)
    if (cached !== null) {
      return Promise.resolve(cached)
    }
    const existing = this.inFlight.get(relPath)
    if (existing !== undefined) {
      return existing
    }
    const task = this.downloadWithMirrors(relPath).finally(() => {
      this.inFlight.delete(relPath)
    })
    this.inFlight.set(relPath, task)
    return task
  }

  private async downloadWithMirrors(relPath: string): Promise<ArrayBuffer> {
    const urls = buildOrderedPyodideMirrorUrls(relPath, this.preferredMirrorBase)
    const errors: string[] = []

    for (let i = 0; i < urls.length; i++) {
      const targetUrl = urls[i]
      const mirrorBase = targetUrl.substring(0, targetUrl.length - relPath.length)
      const host = extractHostLabel(targetUrl)
      try {
        const data = await this.fetchSingleUrl(targetUrl, relPath)
        this.preferredMirrorBase = mirrorBase
        this.writeCachedAsset(relPath, data)
        hilog.info(DOMAIN, TAG, `Fetched Pyodide asset (${data.byteLength} B) from ${host}: ${relPath}`)
        return data
      } catch (err) {
        const msg = formatErrorMessage(err as Object)
        errors.push(`${host}: ${msg}`)
        hilog.warn(DOMAIN, TAG, `Mirror ${host} failed for ${relPath}: ${msg}`)
      }
    }

    throw new Error(`无法下载 Pyodide 资源 ${relPath}（已尝试 ${urls.length} 个镜像源：${errors.join('；')}）`)
  }

  private async fetchSingleUrl(url: string, relPath: string): Promise<ArrayBuffer> {
    const request = http.createHttp()
    try {
      const response = await request.request(url, {
        method: http.RequestMethod.GET,
        header: {
          'Accept': '*/*',
          'User-Agent': 'XCube-Pyodide-Host/1.0'
        },
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        maxLimit: PYODIDE_HTTP_MAX_LIMIT,
        usingCache: false,
        connectTimeout: PYODIDE_CONNECT_TIMEOUT_MS,
        readTimeout: PYODIDE_READ_TIMEOUT_MS
      })
      if (response.responseCode !== 200) {
        throw new Error(`HTTP ${response.responseCode}`)
      }
      if (!(response.result instanceof ArrayBuffer)) {
        throw new Error('响应体不是二进制数据')
      }
      const data = response.result as ArrayBuffer
      if (!validatePyodideAssetBytes(relPath, data)) {
        throw new Error(`文件内容校验失败（${data.byteLength} B）`)
      }
      return data
    } finally {
      try {
        request.destroy()
      } catch (_e) {
        // Ignore destroy errors.
      }
    }
  }
}

export function getPyodideRuntimeCacheService(): PyodideRuntimeCacheService {
  return PyodideRuntimeCacheService.getInstance()
}
