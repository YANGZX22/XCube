import { http } from '@kit.NetworkKit'
import { util } from '@kit.ArkTS'
import { unzipSync } from 'fflate'
import {
  checkSkillPath,
  DiscoveredSkillPackage,
  isSkillPackagingNoise,
  MAX_SKILL_BYTES,
  MAX_SKILL_FILES,
  normalizeSkillBundle,
  readSkillMetadata,
  SKILL_ENTRY,
  SkillFile,
  skillFileText,
  skillTextFile,
  unpackSkill,
  unpackSkillTree
} from '../utils/SkillPackage'
import { getWebSearchService } from './WebSearchService'
import { getPreferencesService, PreferenceKeys } from './PreferencesService'
import { getAppPromptLanguage } from '../utils/LocalizedTextUtils'
import { pickPromptText, PromptLanguage } from '../utils/PromptLanguageUtils'

const USER_AGENT: string = 'XCube-Skill-Importer/2.3'
const DEFAULT_SEARCH_LIMIT: number = 8
const MAX_SEARCH_LIMIT: number = 15
const MAX_GITHUB_RAW_FILES: number = 64
const MAX_PREVIEW_CHARS: number = 1800
const HTTP_CONNECT_TIMEOUT_MS: number = 12000
const HTTP_READ_TIMEOUT_MS: number = 25000

export interface OnlineSkillCandidate {
  title: string
  url: string
  source: string
  description: string
  stars?: number
  default_branch?: string
  updated_at?: string
}

export interface OnlineSkillSearchOutput {
  ok: boolean
  action: string
  query: string
  count: number
  sources_used: string[]
  results: OnlineSkillCandidate[]
  tip: string
  warnings?: string[]
}

export interface OnlineSkillCollectionItem {
  name: string
  subpath: string
  url: string
  description?: string
  file_count?: number
}

export interface OnlineSkillInspectOutput {
  ok: boolean
  action: string
  kind: string
  source_url: string
  name?: string
  description?: string
  subpath?: string
  file_count?: number
  files?: string[]
  preview_content?: string
  preview_truncated?: boolean
  skill_count?: number
  skills?: OnlineSkillCollectionItem[]
  message: string
}

export interface DownloadedOnlineSkill {
  name: string
  description: string
  manualOnly: boolean
  files: SkillFile[]
  sourceUrl: string
  resolvedSubpath: string
  groupName?: string
}

export interface DownloadedOnlineSkillBatch {
  skills: DownloadedOnlineSkill[]
  groupName: string
  sourceUrl: string
}

interface HttpBytesResponse {
  statusCode: number
  contentType: string
  bytes: Uint8Array
}

interface GitHubRepoTarget {
  owner: string
  repo: string
  kind: 'repo' | 'tree' | 'blob'
  branch: string
  path: string
}

interface GitHubSearchRepoItem {
  full_name?: string
  name?: string
  html_url?: string
  description?: string
  stargazers_count?: number
  default_branch?: string
  updated_at?: string
}

interface GitHubSearchResponse {
  items?: GitHubSearchRepoItem[]
}

interface GitHubRepoInfo {
  default_branch?: string
  description?: string
}

interface GitHubTreeEntry {
  path?: string
  type?: string
  size?: number
}

interface GitHubTreeResponse {
  tree?: GitHubTreeEntry[]
  truncated?: boolean
}

function isBlockedPrivateHost(host: string): boolean {
  const lower = host.trim().toLowerCase()
  if (lower === '' || lower === 'localhost' || lower === '0.0.0.0' || lower === '::1' || lower === '[::1]') {
    return true
  }
  if (lower.endsWith('.local') || lower.endsWith('.internal') || lower.endsWith('.localhost')) {
    return true
  }
  const ipv4Match = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(lower)
  if (ipv4Match !== null) {
    const a = Number.parseInt(ipv4Match[1], 10)
    const b = Number.parseInt(ipv4Match[2], 10)
    if (a === 10 || a === 127 || a === 0) return true
    if (a === 169 && b === 254) return true
    if (a === 192 && b === 168) return true
    if (a === 172 && b >= 16 && b <= 31) return true
    if (a === 100 && b >= 64 && b <= 127) return true
  }
  if (lower.startsWith('[') && (lower.startsWith('[fc') || lower.startsWith('[fd') || lower.startsWith('[fe80'))) {
    return true
  }
  return false
}

export function validateOnlineSkillUrl(rawUrl: string): string {
  const trimmed = rawUrl.trim()
  if (trimmed === '') {
    throw new Error('URL is required')
  }
  const clean = trimmed.split('#')[0].trim()
  const match = /^(https):\/\/([^\/:?#]+)(?::(\d+))?(\/[^\s]*)?$/i.exec(clean)
  if (match === null) {
    throw new Error('Only valid HTTPS URLs are supported for online Skill import')
  }
  const host = match[2]
  if (isBlockedPrivateHost(host)) {
    throw new Error('Local or private network URLs are not allowed')
  }
  return clean
}

function normalizeRelativeSubpath(raw: string): string {
  const trimmed = raw.trim().replace(/^\/+/, '').replace(/\/+$/, '')
  if (trimmed === '') {
    return ''
  }
  const normalized = trimmed.replace(/\/+/g, '/')
  checkSkillPath(normalized)
  return normalized
}

function parseGitHubUrl(cleanUrl: string): GitHubRepoTarget | null {
  const noQuery = cleanUrl.split('?')[0].replace(/\/+$/, '')
  const match = /^https:\/\/github\.com\/([^\/]+)\/([^\/]+)(?:\/(tree|blob)\/([^\/]+)(?:\/(.*))?)?$/i.exec(noQuery)
  if (match === null) {
    return null
  }
  const owner = match[1]
  const repo = match[2].replace(/\.git$/i, '')
  if (owner === '' || repo === '' || owner === 'search' || owner === 'topics' || owner === 'orgs') {
    return null
  }
  const kindRaw = (match[3] ?? '').toLowerCase()
  if (kindRaw === 'tree' || kindRaw === 'blob') {
    let decodedPath = match[5] ?? ''
    try {
      decodedPath = decodeURIComponent(decodedPath)
    } catch (_error) {
    }
    return {
      owner: owner,
      repo: repo,
      kind: kindRaw === 'blob' ? 'blob' : 'tree',
      branch: match[4] ?? '',
      path: decodedPath.replace(/^\/+/, '').replace(/\/+$/, '')
    }
  }
  // Ignore non-repo GitHub subpaths like /issues, /pulls, /releases/download (handled as direct download)
  if (/^https:\/\/github\.com\/[^\/]+\/[^\/]+\/.+/i.test(noQuery)) {
    return null
  }
  return {
    owner: owner,
    repo: repo,
    kind: 'repo',
    branch: '',
    path: ''
  }
}

function buildGitHubRawUrl(owner: string, repo: string, branch: string, filePath: string): string {
  const encodedPath = filePath.split('/').map((segment: string): string => encodeURIComponent(segment)).join('/')
  return `https://raw.githubusercontent.com/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/${encodeURIComponent(branch)}/${encodedPath}`
}

function buildGitHubTreeWebUrl(owner: string, repo: string, branch: string, subpath: string): string {
  const base = `https://github.com/${owner}/${repo}`
  if (subpath === '') {
    return base
  }
  const encodedPath = subpath.split('/').map((segment: string): string => encodeURIComponent(segment)).join('/')
  return `${base}/tree/${encodeURIComponent(branch)}/${encodedPath}`
}

function decodeUtf8(bytes: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(bytes, { stream: false })
}

function isZipBytes(bytes: Uint8Array): boolean {
  return bytes.length >= 4 && bytes[0] === 0x50 && bytes[1] === 0x4b &&
    (bytes[2] === 0x03 || bytes[2] === 0x05 || bytes[2] === 0x07) &&
    (bytes[3] === 0x04 || bytes[3] === 0x06 || bytes[3] === 0x08)
}

function looksLikeHtmlDocument(contentType: string, text: string): boolean {
  const lowerType = contentType.toLowerCase()
  const sample = text.trimStart().slice(0, 256).toLowerCase()
  if (sample.startsWith('<!doctype html') || sample.startsWith('<html') ||
    (sample.startsWith('<!--') && sample.includes('<html'))) {
    return true
  }
  if (lowerType.includes('text/html') && (sample.includes('<head') || sample.includes('<body') || sample.includes('<div'))) {
    return true
  }
  return false
}

function deriveFallbackNameFromUrl(cleanUrl: string, subpath: string = ''): string {
  if (subpath !== '') {
    const segs = subpath.split('/').filter((part: string): boolean => part.length > 0)
    if (segs.length > 0) {
      return segs[segs.length - 1]
    }
  }
  const noQuery = cleanUrl.split('?')[0].replace(/\/+$/, '')
  const parts = noQuery.split('/').filter((part: string): boolean => part.length > 0)
  let last = parts.length > 0 ? parts[parts.length - 1] : 'skill'
  try {
    last = decodeURIComponent(last)
  } catch (_error) {
  }
  if (last.toLowerCase() === 'skill.md' && parts.length >= 2) {
    last = parts[parts.length - 2]
  }
  const stripped = last.replace(/\.(zip|skill|md|markdown)$/i, '').trim()
  return stripped !== '' ? stripped : 'imported-skill'
}

function readHeaderValue(headers: Object | undefined, targetName: string): string {
  if (headers === undefined || headers === null) {
    return ''
  }
  const record = headers as Record<string, Object>
  const keys = Object.keys(record)
  const lowerTarget = targetName.toLowerCase()
  for (let i = 0; i < keys.length; i++) {
    if (keys[i].toLowerCase() === lowerTarget) {
      const value = record[keys[i]]
      if (typeof value === 'string') {
        return value
      }
      if (Array.isArray(value as Array<Object>) && (value as Array<Object>).length > 0) {
        return `${(value as Array<Object>)[0]}`
      }
      return `${value}`
    }
  }
  return ''
}

async function fetchHttpBytes(
  url: string,
  accept: string = '*/*',
  maxBytes: number = MAX_SKILL_BYTES + 1024 * 1024
): Promise<HttpBytesResponse> {
  const request = http.createHttp()
  try {
    const response = await request.request(url, {
      method: http.RequestMethod.GET,
      connectTimeout: HTTP_CONNECT_TIMEOUT_MS,
      readTimeout: HTTP_READ_TIMEOUT_MS,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      header: {
        'User-Agent': USER_AGENT,
        'Accept': accept
      }
    })
    const statusCode = response.responseCode
    const contentType = readHeaderValue(response.header, 'content-type')
    const rawResult = response.result
    let bytes: Uint8Array
    if (rawResult instanceof ArrayBuffer) {
      if (rawResult.byteLength > maxBytes) {
        throw new Error(`Remote payload exceeds size limit (${Math.round(maxBytes / (1024 * 1024))} MiB)`)
      }
      bytes = new Uint8Array(rawResult)
    } else if (typeof rawResult === 'string') {
      const encoded = util.TextEncoder.create('utf-8').encodeInto(rawResult)
      if (encoded.length > maxBytes) {
        throw new Error(`Remote payload exceeds size limit (${Math.round(maxBytes / (1024 * 1024))} MiB)`)
      }
      bytes = encoded
    } else {
      bytes = new Uint8Array(0)
    }
    return {
      statusCode: statusCode,
      contentType: contentType,
      bytes: bytes
    }
  } finally {
    request.destroy()
  }
}

async function fetchGitHubJson<T>(url: string): Promise<T | null> {
  const res = await fetchHttpBytes(url, 'application/vnd.github+json', 4 * 1024 * 1024)
  if (res.statusCode < 200 || res.statusCode >= 300 || res.bytes.length === 0) {
    return null
  }
  try {
    return JSON.parse(decodeUtf8(res.bytes)) as T
  } catch (_error) {
    return null
  }
}

function unpackZipWithOptionalSubpath(bytes: Uint8Array, subpath: string, fallbackName: string): DownloadedOnlineSkill {
  const cleanSubpath = normalizeRelativeSubpath(subpath)
  if (cleanSubpath === '') {
    const pkg = unpackSkill(bytes)
    const entryText = skillFileText(pkg.files[0])
    const meta = readSkillMetadata(entryText, pkg.name || fallbackName)
    return {
      name: meta.name,
      description: meta.description,
      manualOnly: meta.manualOnly,
      files: pkg.files,
      sourceUrl: '',
      resolvedSubpath: ''
    }
  }

  if (bytes.length > MAX_SKILL_BYTES + 1024 * 1024) {
    throw new Error('Skill archive exceeds 31 MiB')
  }
  let count = 0
  let total = 0
  const rawEntries = unzipSync(bytes, {
    filter: (entry): boolean => {
      if (++count > MAX_SKILL_FILES * 4) {
        throw new Error('Too many archive entries')
      }
      const name = entry.name.replace(/^(?:\.\/)+/, '')
      if (name === '' || name.endsWith('/')) {
        return false
      }
      if (isSkillPackagingNoise(name)) {
        return false
      }
      // Match either "<subpath>/..." or "<repo-branch-prefix>/<subpath>/..."
      const directPrefix = cleanSubpath + '/'
      const nestedMarker = '/' + cleanSubpath + '/'
      const matches = name.startsWith(directPrefix) || name.includes(nestedMarker)
      if (!matches) {
        return false
      }
      total += entry.originalSize
      if (total > MAX_SKILL_BYTES) {
        throw new Error('Selected skill folder exceeds 30 MiB')
      }
      return true
    }
  })

  const matchedFiles: SkillFile[] = []
  const keys = Object.keys(rawEntries)
  for (let i = 0; i < keys.length; i++) {
    const key = keys[i]
    const cleanKey = key.replace(/^(?:\.\/)+/, '')
    const directPrefix = cleanSubpath + '/'
    const nestedMarker = '/' + cleanSubpath + '/'
    let relativePath = ''
    if (cleanKey.startsWith(directPrefix)) {
      relativePath = cleanKey.slice(directPrefix.length)
    } else {
      const idx = cleanKey.indexOf(nestedMarker)
      if (idx >= 0) {
        relativePath = cleanKey.slice(idx + nestedMarker.length)
      }
    }
    if (relativePath === '') {
      continue
    }
    checkSkillPath(relativePath)
    matchedFiles.push(new SkillFile(relativePath, rawEntries[key]))
  }
  if (matchedFiles.length === 0) {
    throw new Error(`No skill files found under subpath "${cleanSubpath}"`)
  }
  const pkg = normalizeSkillBundle(matchedFiles)
  const entryText = skillFileText(pkg.files[0])
  const meta = readSkillMetadata(entryText, pkg.name || deriveFallbackNameFromUrl('', cleanSubpath))
  return {
    name: meta.name,
    description: meta.description,
    manualOnly: meta.manualOnly,
    files: pkg.files,
    sourceUrl: '',
    resolvedSubpath: cleanSubpath
  }
}

function normalizeUrlForDedupe(url: string): string {
  return url.trim().toLowerCase().replace(/^http:\/\//, 'https://').replace(/\/+$/, '')
}

function extractSkillSubpathsFromTree(tree: GitHubTreeEntry[], scopePrefix: string): string[] {
  const prefix = scopePrefix !== '' ? scopePrefix + '/' : ''
  const folders: string[] = []
  const seen = new Set<string>()
  for (let i = 0; i < tree.length; i++) {
    const entry = tree[i]
    if (entry.type !== 'blob' || typeof entry.path !== 'string') {
      continue
    }
    const p = entry.path
    if (prefix !== '' && !p.startsWith(prefix)) {
      continue
    }
    if (isSkillPackagingNoise(p)) {
      continue
    }
    const fileName = p.split('/').pop() ?? ''
    if (fileName !== SKILL_ENTRY) {
      continue
    }
    const dir = p.slice(0, p.length - SKILL_ENTRY.length).replace(/\/+$/, '')
    if (!seen.has(dir)) {
      seen.add(dir)
      folders.push(dir)
    }
  }
  folders.sort((a: string, b: string): number => a.localeCompare(b))
  return folders
}

export class SkillOnlineImportService {
  private static instance: SkillOnlineImportService | null = null

  static getInstance(): SkillOnlineImportService {
    if (SkillOnlineImportService.instance === null) {
      SkillOnlineImportService.instance = new SkillOnlineImportService()
    }
    return SkillOnlineImportService.instance
  }

  async searchOnlineSkills(query: string, rawLimit?: number): Promise<OnlineSkillSearchOutput> {
    const cleanQuery = query.trim()
    if (cleanQuery === '') {
      throw new Error('Provide search keywords in "query"')
    }
    const limit = Math.min(MAX_SEARCH_LIMIT, Math.max(1, Math.floor(rawLimit ?? DEFAULT_SEARCH_LIMIT)))
    const sourcesUsed: string[] = []
    const warnings: string[] = []
    const candidates: OnlineSkillCandidate[] = []
    const seen = new Set<string>()

    const addCandidate = (item: OnlineSkillCandidate): void => {
      const normalized = normalizeUrlForDedupe(item.url)
      if (normalized === '' || seen.has(normalized)) {
        return
      }
      seen.add(normalized)
      candidates.push(item)
    }

    const githubPromise = this.searchGitHubSkillRepos(cleanQuery, limit)
    const webPromise = this.searchWebForSkills(cleanQuery, limit)

    const results = await Promise.all([
      githubPromise.then((list: OnlineSkillCandidate[]): OnlineSkillCandidate[] => {
        if (list.length > 0) {
          sourcesUsed.push('github')
        }
        return list
      }).catch((err: Object): OnlineSkillCandidate[] => {
        warnings.push(`GitHub search: ${this.stringifyError(err)}`)
        return []
      }),
      webPromise.then((list: OnlineSkillCandidate[]): OnlineSkillCandidate[] => {
        if (list.length > 0) {
          sourcesUsed.push('web_search')
        }
        return list
      }).catch((err: Object): OnlineSkillCandidate[] => {
        warnings.push(`Web search: ${this.stringifyError(err)}`)
        return []
      })
    ])

    const ghResults = results[0]
    const webResults = results[1]
    // Interleave GitHub repos and open-web results so both direct SKILL.md links and repos surface cleanly
    const maxLen = Math.max(ghResults.length, webResults.length)
    for (let i = 0; i < maxLen && candidates.length < limit; i++) {
      if (i < ghResults.length && candidates.length < limit) {
        addCandidate(ghResults[i])
      }
      if (i < webResults.length && candidates.length < limit) {
        addCandidate(webResults[i])
      }
    }

    const language = getAppPromptLanguage()
    const tip = candidates.length > 0
      ? pickPromptText(
        language,
        '可先调用 use_skill(action="inspect_online", url=...) 预览仓库内包含的 Skill 或 SKILL.md 摘要，确认合适后再调用 use_skill(action="install_from_url", url=..., subpath=...) 请求用户批准并导入。',
        'Call use_skill(action="inspect_online", url=...) to inspect available skills or preview SKILL.md, then call use_skill(action="install_from_url", url=..., subpath=...) to request user approval and import.'
      )
      : pickPromptText(
        language,
        '未找到匹配的公开 Skill，可尝试更简洁的英文关键词（例如 "react", "pdf", "code-review", "frontend-design"）或直接提供 GitHub / SKILL.md / .skill URL。',
        'No matching public skills were found. Try broader English keywords (e.g. "react", "pdf", "frontend-design") or provide a direct GitHub / SKILL.md / .skill URL.'
      )

    const output: OnlineSkillSearchOutput = {
      ok: true,
      action: 'search_online',
      query: cleanQuery,
      count: candidates.length,
      sources_used: sourcesUsed,
      results: candidates,
      tip: tip
    }
    if (warnings.length > 0 && candidates.length === 0) {
      output.warnings = warnings
    }
    return output
  }

  private async searchGitHubSkillRepos(query: string, limit: number): Promise<OnlineSkillCandidate[]> {
    const primaryQuery = `${query} skill`
    const url = `https://api.github.com/search/repositories?q=${encodeURIComponent(primaryQuery)}&sort=stars&order=desc&per_page=${Math.min(12, limit + 4)}`
    const payload = await fetchGitHubJson<GitHubSearchResponse>(url)
    const items = payload?.items ?? []
    const output: OnlineSkillCandidate[] = []
    for (let i = 0; i < items.length; i++) {
      const item = items[i]
      const htmlUrl = (item.html_url ?? '').trim()
      if (htmlUrl === '') {
        continue
      }
      output.push({
        title: (item.full_name ?? item.name ?? htmlUrl).trim(),
        url: htmlUrl,
        source: 'github',
        description: (item.description ?? '').trim().slice(0, 240),
        stars: typeof item.stargazers_count === 'number' ? item.stargazers_count : undefined,
        default_branch: item.default_branch,
        updated_at: item.updated_at
      })
    }
    return output
  }

  private async searchWebForSkills(query: string, limit: number): Promise<OnlineSkillCandidate[]> {
    const enabled = await getPreferencesService().getBoolean(PreferenceKeys.SEARCH_SERVICE_ENABLED, false)
    if (!enabled) {
      return []
    }
    const webQuery = `${query} "SKILL.md" OR "agent skill" OR "claude skill" site:github.com`
    const result = await getWebSearchService().search(webQuery)
    if (!result.success || result.references.length === 0) {
      return []
    }
    const output: OnlineSkillCandidate[] = []
    for (let i = 0; i < result.references.length && output.length < limit; i++) {
      const ref = result.references[i]
      const url = (ref.url ?? '').trim()
      if (!/^https:\/\//i.test(url)) {
        continue
      }
      output.push({
        title: (ref.title ?? url).trim().slice(0, 140),
        url: url,
        source: 'web',
        description: (ref.snippet ?? '').trim().slice(0, 240)
      })
    }
    return output
  }

  async inspectOnlineSkill(rawUrl: string, rawSubpath: string = ''): Promise<OnlineSkillInspectOutput> {
    const cleanUrl = validateOnlineSkillUrl(rawUrl)
    const explicitSubpath = normalizeRelativeSubpath(rawSubpath)
    const gh = parseGitHubUrl(cleanUrl)
    const language = getAppPromptLanguage()

    if (gh !== null) {
      return await this.inspectGitHubSkill(gh, cleanUrl, explicitSubpath, language)
    }

    // Support multi-Skill .zip/.skill archives directly during inspection
    const directRes = await fetchHttpBytes(cleanUrl, 'application/zip, text/markdown, text/plain, */*', MAX_SKILL_BYTES * 2)
    if (directRes.statusCode < 200 || directRes.statusCode >= 300) {
      throw new Error(`Download failed (HTTP ${directRes.statusCode}) for ${cleanUrl}`)
    }
    if (directRes.bytes.length === 0) {
      throw new Error('Downloaded file is empty')
    }
    const lowerUrl = cleanUrl.split('?')[0].toLowerCase()
    if ((isZipBytes(directRes.bytes) || lowerUrl.endsWith('.zip') || lowerUrl.endsWith('.skill')) &&
      explicitSubpath === '') {
      if (!isZipBytes(directRes.bytes)) {
        throw new Error('URL ended with .zip/.skill but response is not a valid ZIP archive')
      }
      const tree = unpackSkillTree(directRes.bytes, deriveFallbackNameFromUrl(cleanUrl))
      if (tree.length > 1) {
        const items: OnlineSkillCollectionItem[] = tree.slice(0, 60).map((item: DiscoveredSkillPackage): OnlineSkillCollectionItem => {
          return {
            name: item.name,
            subpath: item.subpath,
            url: cleanUrl,
            description: item.description.slice(0, 180),
            file_count: item.files.length
          }
        })
        return {
          ok: true,
          action: 'inspect_online',
          kind: 'collection',
          source_url: cleanUrl,
          skill_count: tree.length,
          skills: items,
          message: pickPromptText(
            language,
            `该压缩包是一个 Skill Tree，共包含 ${tree.length} 个 Skill。可传入 subpath 单独导入，或传 subpaths / install_all=true 一次批量导入。`,
            `This archive is a Skill Tree containing ${tree.length} skills. Import one with "subpath", or batch-import with "subpaths" or "install_all": true.`
          )
        }
      }
      const single = tree[0]
      const entryText = skillFileText(single.files[0])
      return {
        ok: true,
        action: 'inspect_online',
        kind: 'skill',
        source_url: cleanUrl,
        name: single.name,
        description: single.description,
        subpath: single.subpath || undefined,
        file_count: single.files.length,
        files: single.files.map((f: SkillFile): string => f.path),
        preview_content: entryText.slice(0, MAX_PREVIEW_CHARS),
        preview_truncated: entryText.length > MAX_PREVIEW_CHARS,
        message: pickPromptText(
          language,
          `已解析外部 Skill「${single.name}」（共 ${single.files.length} 个文件）。可调用 install_from_url 导入。`,
          `Parsed external Skill "${single.name}" (${single.files.length} files). Call install_from_url to import it.`
        )
      }
    }

    const downloaded = this.parseDirectDownloadedPayload(directRes, cleanUrl, explicitSubpath)
    const entryText = skillFileText(downloaded.files[0])
    const truncated = entryText.length > MAX_PREVIEW_CHARS
    return {
      ok: true,
      action: 'inspect_online',
      kind: 'skill',
      source_url: cleanUrl,
      name: downloaded.name,
      description: downloaded.description,
      subpath: downloaded.resolvedSubpath || undefined,
      file_count: downloaded.files.length,
      files: downloaded.files.map((f: SkillFile): string => f.path),
      preview_content: entryText.slice(0, MAX_PREVIEW_CHARS),
      preview_truncated: truncated,
      message: pickPromptText(
        language,
        `已解析外部 Skill「${downloaded.name}」（共 ${downloaded.files.length} 个文件）。可调用 install_from_url 导入。`,
        `Parsed external Skill "${downloaded.name}" (${downloaded.files.length} files). Call install_from_url to import it.`
      )
    }
  }

  private async inspectGitHubSkill(
    gh: GitHubRepoTarget,
    originalUrl: string,
    explicitSubpath: string,
    language: PromptLanguage
  ): Promise<OnlineSkillInspectOutput> {
    const branch = await this.resolveGitHubBranch(gh)
    let scopePath = gh.path
    if (gh.kind === 'blob') {
      const fileName = scopePath.split('/').pop() ?? ''
      if (fileName.toLowerCase() === 'skill.md') {
        scopePath = scopePath.slice(0, scopePath.length - fileName.length).replace(/\/+$/, '')
      } else {
        // Direct markdown file via GitHub blob URL
        const rawUrl = buildGitHubRawUrl(gh.owner, gh.repo, branch, gh.path)
        const downloaded = await this.downloadDirectUrl(rawUrl, '')
        const entryText = skillFileText(downloaded.files[0])
        return {
          ok: true,
          action: 'inspect_online',
          kind: 'skill',
          source_url: originalUrl,
          name: downloaded.name,
          description: downloaded.description,
          file_count: downloaded.files.length,
          files: downloaded.files.map((f: SkillFile): string => f.path),
          preview_content: entryText.slice(0, MAX_PREVIEW_CHARS),
          preview_truncated: entryText.length > MAX_PREVIEW_CHARS,
          message: pickPromptText(
            language,
            `已解析 GitHub 文档「${downloaded.name}」。可调用 install_from_url 导入。`,
            `Parsed GitHub Skill "${downloaded.name}". Call install_from_url to import it.`
          )
        }
      }
    }
    const targetSubpath = explicitSubpath !== '' ? explicitSubpath : scopePath

    const treeData = await this.fetchGitHubTree(gh.owner, gh.repo, branch)
    if (treeData !== null && Array.isArray(treeData.tree)) {
      const folders = extractSkillSubpathsFromTree(treeData.tree, targetSubpath)
      if (folders.length > 1) {
        const skills: OnlineSkillCollectionItem[] = folders.slice(0, 40).map((folder: string): OnlineSkillCollectionItem => {
          const segs = folder.split('/').filter((s: string): boolean => s.length > 0)
          const label = segs.length > 0 ? segs[segs.length - 1] : gh.repo
          return {
            name: label,
            subpath: folder,
            url: buildGitHubTreeWebUrl(gh.owner, gh.repo, branch, folder)
          }
        })
        return {
          ok: true,
          action: 'inspect_online',
          kind: 'collection',
          source_url: originalUrl,
          skill_count: folders.length,
          skills: skills,
          message: pickPromptText(
            language,
            `该仓库包含 ${folders.length} 个 Skill。请从中挑选具体子目录，再调用 inspect_online 或 install_from_url（传入对应 url 或 subpath）。`,
            `This repository contains ${folders.length} skills. Pick a specific subdirectory and call inspect_online or install_from_url with its url or subpath.`
          )
        }
      }
      if (folders.length === 1) {
        const chosenDir = folders[0]
        const skillFiles = this.listTreeFilesInDir(treeData.tree, chosenDir)
        const entryRelPath = chosenDir !== '' ? `${chosenDir}/${SKILL_ENTRY}` : SKILL_ENTRY
        const rawEntryUrl = buildGitHubRawUrl(gh.owner, gh.repo, branch, entryRelPath)
        const entryRes = await fetchHttpBytes(rawEntryUrl, 'text/plain, text/markdown, */*', 2 * 1024 * 1024)
        if (entryRes.statusCode < 200 || entryRes.statusCode >= 300) {
          throw new Error(`Failed to fetch ${entryRelPath} (HTTP ${entryRes.statusCode})`)
        }
        const entryText = decodeUtf8(entryRes.bytes)
        const fallbackName = chosenDir !== '' ? deriveFallbackNameFromUrl('', chosenDir) : gh.repo
        const meta = readSkillMetadata(entryText, fallbackName)
        return {
          ok: true,
          action: 'inspect_online',
          kind: 'skill',
          source_url: buildGitHubTreeWebUrl(gh.owner, gh.repo, branch, chosenDir),
          name: meta.name,
          description: meta.description,
          subpath: chosenDir || undefined,
          file_count: skillFiles.length,
          files: skillFiles.map((f: string): string => chosenDir !== '' ? f.slice(chosenDir.length + 1) : f),
          preview_content: entryText.slice(0, MAX_PREVIEW_CHARS),
          preview_truncated: entryText.length > MAX_PREVIEW_CHARS,
          message: pickPromptText(
            language,
            `已预览 Skill「${meta.name}」（${skillFiles.length} 个文件）。可调用 install_from_url 请求用户批准并导入。`,
            `Previewed Skill "${meta.name}" (${skillFiles.length} files). Call install_from_url to request user approval and import.`
          )
        }
      }
      throw new Error(`No ${SKILL_ENTRY} found in ${gh.owner}/${gh.repo}${targetSubpath !== '' ? '/' + targetSubpath : ''}`)
    }

    // Fallback when GitHub API is rate-limited: try direct raw SKILL.md fetch
    const rawEntryPath = targetSubpath !== '' ? `${targetSubpath}/${SKILL_ENTRY}` : SKILL_ENTRY
    const rawEntryUrl = buildGitHubRawUrl(gh.owner, gh.repo, branch, rawEntryPath)
    const downloaded = await this.downloadDirectUrl(rawEntryUrl, '')
    const entryText = skillFileText(downloaded.files[0])
    return {
      ok: true,
      action: 'inspect_online',
      kind: 'skill',
      source_url: originalUrl,
      name: downloaded.name,
      description: downloaded.description,
      subpath: targetSubpath || undefined,
      file_count: downloaded.files.length,
      files: downloaded.files.map((f: SkillFile): string => f.path),
      preview_content: entryText.slice(0, MAX_PREVIEW_CHARS),
      preview_truncated: entryText.length > MAX_PREVIEW_CHARS,
      message: pickPromptText(
        language,
        `已预览 Skill「${downloaded.name}」。可调用 install_from_url 请求用户批准并导入。`,
        `Previewed Skill "${downloaded.name}". Call install_from_url to request user approval and import.`
      )
    }
  }

  async downloadOnlineSkillPackage(
    rawUrl: string,
    rawSubpath: string = '',
    overrideName: string = '',
    overrideDescription: string = ''
  ): Promise<DownloadedOnlineSkill> {
    const cleanUrl = validateOnlineSkillUrl(rawUrl)
    const explicitSubpath = normalizeRelativeSubpath(rawSubpath)
    const gh = parseGitHubUrl(cleanUrl)

    let downloaded: DownloadedOnlineSkill
    if (gh !== null) {
      downloaded = await this.downloadGitHubSkill(gh, cleanUrl, explicitSubpath)
    } else {
      downloaded = await this.downloadDirectUrl(cleanUrl, explicitSubpath)
    }

    const finalName = overrideName.trim() !== '' ? overrideName.trim() : downloaded.name.trim()
    if (finalName === '') {
      throw new Error('Could not determine Skill name; please provide "name"')
    }
    const finalDescription = overrideDescription.trim() !== ''
      ? overrideDescription.trim()
      : downloaded.description.trim()

    return {
      name: finalName,
      description: finalDescription,
      manualOnly: downloaded.manualOnly,
      files: downloaded.files,
      sourceUrl: cleanUrl,
      resolvedSubpath: downloaded.resolvedSubpath,
      groupName: downloaded.groupName
    }
  }

  async downloadOnlineSkillBatch(
    rawUrl: string,
    rawSubpaths: string[],
    installAll: boolean,
    overrideGroupName: string = ''
  ): Promise<DownloadedOnlineSkillBatch> {
    const cleanUrl = validateOnlineSkillUrl(rawUrl)
    const normalizedSubpaths: string[] = []
    const subpathSet = new Set<string>()
    for (let i = 0; i < rawSubpaths.length; i++) {
      const sp = normalizeRelativeSubpath(rawSubpaths[i])
      if (!subpathSet.has(sp)) {
        subpathSet.add(sp)
        normalizedSubpaths.push(sp)
      }
    }
    const maxBatchSize = 30
    const gh = parseGitHubUrl(cleanUrl)
    let defaultGroup = overrideGroupName.trim()
    let discovered: DiscoveredSkillPackage[] = []

    if (gh !== null) {
      if (defaultGroup === '') {
        defaultGroup = `${gh.owner}/${gh.repo}`
      }
      const branch = await this.resolveGitHubBranch(gh)
      const zipUrl = `https://codeload.github.com/${encodeURIComponent(gh.owner)}/${encodeURIComponent(gh.repo)}/zip/refs/heads/${encodeURIComponent(branch)}`
      const zipRes = await fetchHttpBytes(zipUrl, 'application/zip, */*', MAX_SKILL_BYTES * 2)
      if (zipRes.statusCode >= 200 && zipRes.statusCode < 300 && isZipBytes(zipRes.bytes)) {
        const allInTree = unpackSkillTree(zipRes.bytes, gh.repo)
        const baseScope = gh.kind === 'tree' ? normalizeRelativeSubpath(gh.path) : ''
        const scoped = baseScope !== ''
          ? allInTree.filter((item: DiscoveredSkillPackage): boolean =>
            item.subpath === baseScope || item.subpath.startsWith(baseScope + '/'))
          : allInTree
        discovered = this.selectBatchFromTree(scoped, normalizedSubpaths, installAll)
      } else {
        // Fallback when zipball fails: fetch requested subpaths individually via GitHub tree/raw API
        if (normalizedSubpaths.length === 0) {
          throw new Error(`Failed to download repository archive (HTTP ${zipRes.statusCode}). Specify explicit "subpaths" to import.`)
        }
        const results: DownloadedOnlineSkill[] = []
        for (let i = 0; i < normalizedSubpaths.length && i < maxBatchSize; i++) {
          const single = await this.downloadGitHubSkill(gh, cleanUrl, normalizedSubpaths[i])
          single.groupName = defaultGroup
          results.push(single)
        }
        return { skills: results, groupName: defaultGroup, sourceUrl: cleanUrl }
      }
    } else {
      if (defaultGroup === '') {
        defaultGroup = deriveFallbackNameFromUrl(cleanUrl)
      }
      const res = await fetchHttpBytes(cleanUrl, 'application/zip, */*', MAX_SKILL_BYTES * 2)
      if (res.statusCode < 200 || res.statusCode >= 300 || !isZipBytes(res.bytes)) {
        throw new Error('Batch Skill Tree install requires a GitHub repository URL or a .zip/.skill archive URL')
      }
      const allInTree = unpackSkillTree(res.bytes, defaultGroup)
      discovered = this.selectBatchFromTree(allInTree, normalizedSubpaths, installAll)
    }

    if (discovered.length === 0) {
      throw new Error('No matching Skills found in the Skill Tree')
    }
    if (discovered.length > maxBatchSize) {
      throw new Error(
        `Matched ${discovered.length} skills, exceeding single-batch limit (${maxBatchSize}). ` +
        'Pass a smaller list via "subpaths".'
      )
    }

    const finalGroup = discovered.length > 1 || overrideGroupName.trim() !== '' ? defaultGroup : ''
    const skills: DownloadedOnlineSkill[] = discovered.map((item: DiscoveredSkillPackage): DownloadedOnlineSkill => {
      return {
        name: item.name,
        description: item.description,
        manualOnly: item.manualOnly,
        files: item.files,
        sourceUrl: cleanUrl,
        resolvedSubpath: item.subpath,
        groupName: finalGroup
      }
    })
    return {
      skills: skills,
      groupName: finalGroup,
      sourceUrl: cleanUrl
    }
  }

  private selectBatchFromTree(
    tree: DiscoveredSkillPackage[],
    requestedSubpaths: string[],
    installAll: boolean
  ): DiscoveredSkillPackage[] {
    if (requestedSubpaths.length === 0) {
      if (!installAll && tree.length > 1) {
        const listed = tree.slice(0, 15).map((item: DiscoveredSkillPackage): string => item.subpath || item.name).join(', ')
        throw new Error(
          `Skill Tree contains ${tree.length} skills (${listed}${tree.length > 15 ? ', ...' : ''}). ` +
          'Specify "subpath", "subpaths", or "install_all": true.'
        )
      }
      return tree
    }
    const matched: DiscoveredSkillPackage[] = []
    const missing: string[] = []
    for (let i = 0; i < requestedSubpaths.length; i++) {
      const target = requestedSubpaths[i]
      const found = tree.find((item: DiscoveredSkillPackage): boolean =>
        item.subpath === target || item.name.toLowerCase() === target.toLowerCase())
      if (found !== undefined) {
        matched.push(found)
      } else {
        missing.push(target)
      }
    }
    if (matched.length === 0) {
      throw new Error(`None of the requested subpaths matched (${missing.join(', ')})`)
    }
    return matched
  }

  private async resolveGitHubBranch(gh: GitHubRepoTarget): Promise<string> {
    if (gh.branch !== '') {
      return gh.branch
    }
    const info = await fetchGitHubJson<GitHubRepoInfo>(
      `https://api.github.com/repos/${encodeURIComponent(gh.owner)}/${encodeURIComponent(gh.repo)}`
    )
    if (info !== null && typeof info.default_branch === 'string' && info.default_branch.trim() !== '') {
      return info.default_branch.trim()
    }
    // Fallback probe if GitHub API is rate-limited
    const mainProbe = await fetchHttpBytes(
      buildGitHubRawUrl(gh.owner, gh.repo, 'main', SKILL_ENTRY),
      'text/plain, */*',
      256 * 1024
    )
    if (mainProbe.statusCode >= 200 && mainProbe.statusCode < 300) {
      return 'main'
    }
    return 'master'
  }

  private async fetchGitHubTree(owner: string, repo: string, branch: string): Promise<GitHubTreeResponse | null> {
    const url = `https://api.github.com/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/git/trees/${encodeURIComponent(branch)}?recursive=1`
    return await fetchGitHubJson<GitHubTreeResponse>(url)
  }

  private listTreeFilesInDir(tree: GitHubTreeEntry[], dir: string): string[] {
    const prefix = dir !== '' ? dir + '/' : ''
    const matched: string[] = []
    for (let i = 0; i < tree.length; i++) {
      const entry = tree[i]
      if (entry.type !== 'blob' || typeof entry.path !== 'string') {
        continue
      }
      const p = entry.path
      if (prefix !== '' && !p.startsWith(prefix)) {
        continue
      }
      if (isSkillPackagingNoise(p)) {
        continue
      }
      matched.push(p)
    }
    return matched
  }

  private async downloadGitHubSkill(
    gh: GitHubRepoTarget,
    originalUrl: string,
    explicitSubpath: string
  ): Promise<DownloadedOnlineSkill> {
    const branch = await this.resolveGitHubBranch(gh)
    let scopePath = gh.path
    if (gh.kind === 'blob') {
      const fileName = scopePath.split('/').pop() ?? ''
      if (fileName.toLowerCase() === 'skill.md') {
        scopePath = scopePath.slice(0, scopePath.length - fileName.length).replace(/\/+$/, '')
      } else {
        const rawUrl = buildGitHubRawUrl(gh.owner, gh.repo, branch, gh.path)
        const single = await this.downloadDirectUrl(rawUrl, '')
        single.sourceUrl = originalUrl
        return single
      }
    }
    const targetSubpath = explicitSubpath !== '' ? explicitSubpath : scopePath

    const treeData = await this.fetchGitHubTree(gh.owner, gh.repo, branch)
    if (treeData !== null && Array.isArray(treeData.tree)) {
      const folders = extractSkillSubpathsFromTree(treeData.tree, targetSubpath)
      if (folders.length === 0) {
        throw new Error(`No ${SKILL_ENTRY} found in ${gh.owner}/${gh.repo}${targetSubpath !== '' ? '/' + targetSubpath : ''}`)
      }
      if (folders.length > 1) {
        const listed = folders.slice(0, 15).join(', ')
        throw new Error(
          `Repository contains ${folders.length} skills (${listed}${folders.length > 15 ? ', ...' : ''}). ` +
          'Specify one via "subpath" or its tree URL.'
        )
      }
      const chosenDir = folders[0]
      const repoFilePaths = this.listTreeFilesInDir(treeData.tree, chosenDir)
      if (repoFilePaths.length === 0) {
        throw new Error(`Skill directory is empty: ${chosenDir || '/'}`)
      }
      if (repoFilePaths.length > MAX_GITHUB_RAW_FILES) {
        // Large multi-file skill: download repo zipball in one request and extract chosenDir
        const zipUrl = `https://codeload.github.com/${encodeURIComponent(gh.owner)}/${encodeURIComponent(gh.repo)}/zip/refs/heads/${encodeURIComponent(branch)}`
        const zipRes = await fetchHttpBytes(zipUrl, 'application/zip, */*')
        if (zipRes.statusCode >= 200 && zipRes.statusCode < 300 && isZipBytes(zipRes.bytes)) {
          const pkg = unpackZipWithOptionalSubpath(zipRes.bytes, chosenDir, chosenDir !== '' ? deriveFallbackNameFromUrl('', chosenDir) : gh.repo)
          pkg.sourceUrl = originalUrl
          pkg.resolvedSubpath = chosenDir
          return pkg
        }
        throw new Error(`Skill folder has ${repoFilePaths.length} files (limit ${MAX_GITHUB_RAW_FILES} for raw fetch) and zipball download failed`)
      }

      const files: SkillFile[] = []
      let totalBytes = 0
      const batchSize = 4
      for (let start = 0; start < repoFilePaths.length; start += batchSize) {
        const batch = repoFilePaths.slice(start, start + batchSize)
        const downloadedBatch = await Promise.all(batch.map(async (repoPath: string): Promise<SkillFile> => {
          const rawUrl = buildGitHubRawUrl(gh.owner, gh.repo, branch, repoPath)
          const res = await fetchHttpBytes(rawUrl, '*/*', 8 * 1024 * 1024)
          if (res.statusCode < 200 || res.statusCode >= 300) {
            throw new Error(`Failed to download ${repoPath} (HTTP ${res.statusCode})`)
          }
          const relPath = chosenDir !== '' ? repoPath.slice(chosenDir.length + 1) : repoPath
          checkSkillPath(relPath)
          return new SkillFile(relPath, res.bytes)
        }))
        for (let j = 0; j < downloadedBatch.length; j++) {
          totalBytes += downloadedBatch[j].bytes.length
          if (totalBytes > MAX_SKILL_BYTES) {
            throw new Error('Skill exceeds 30 MiB size limit')
          }
          files.push(downloadedBatch[j])
        }
      }
      const normalized = normalizeSkillBundle(files)
      const entryText = skillFileText(normalized.files[0])
      const fallbackName = chosenDir !== '' ? deriveFallbackNameFromUrl('', chosenDir) : gh.repo
      const meta = readSkillMetadata(entryText, fallbackName)
      return {
        name: meta.name,
        description: meta.description,
        manualOnly: meta.manualOnly,
        files: normalized.files,
        sourceUrl: originalUrl,
        resolvedSubpath: chosenDir
      }
    }

    // Fallback when GitHub API is rate-limited: try zipball first (preserves companion files), then raw SKILL.md
    const zipUrl = `https://codeload.github.com/${encodeURIComponent(gh.owner)}/${encodeURIComponent(gh.repo)}/zip/refs/heads/${encodeURIComponent(branch)}`
    try {
      const zipRes = await fetchHttpBytes(zipUrl, 'application/zip, */*')
      if (zipRes.statusCode >= 200 && zipRes.statusCode < 300 && isZipBytes(zipRes.bytes)) {
        const pkg = unpackZipWithOptionalSubpath(
          zipRes.bytes,
          targetSubpath,
          targetSubpath !== '' ? deriveFallbackNameFromUrl('', targetSubpath) : gh.repo
        )
        pkg.sourceUrl = originalUrl
        pkg.resolvedSubpath = targetSubpath
        return pkg
      }
    } catch (_zipErr) {
    }

    const rawEntryPath = targetSubpath !== '' ? `${targetSubpath}/${SKILL_ENTRY}` : SKILL_ENTRY
    const rawEntryUrl = buildGitHubRawUrl(gh.owner, gh.repo, branch, rawEntryPath)
    const fallbackSingle = await this.downloadDirectUrl(rawEntryUrl, '')
    fallbackSingle.sourceUrl = originalUrl
    fallbackSingle.resolvedSubpath = targetSubpath
    return fallbackSingle
  }

  private async downloadDirectUrl(cleanUrl: string, subpath: string): Promise<DownloadedOnlineSkill> {
    const res = await fetchHttpBytes(cleanUrl, 'application/zip, text/markdown, text/plain, */*', MAX_SKILL_BYTES * 2)
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw new Error(`Download failed (HTTP ${res.statusCode}) for ${cleanUrl}`)
    }
    if (res.bytes.length === 0) {
      throw new Error('Downloaded file is empty')
    }
    return this.parseDirectDownloadedPayload(res, cleanUrl, subpath)
  }

  private parseDirectDownloadedPayload(
    res: HttpBytesResponse,
    cleanUrl: string,
    subpath: string
  ): DownloadedOnlineSkill {
    const fallbackName = deriveFallbackNameFromUrl(cleanUrl, subpath)
    const lowerUrl = cleanUrl.split('?')[0].toLowerCase()

    if (isZipBytes(res.bytes) || lowerUrl.endsWith('.zip') || lowerUrl.endsWith('.skill')) {
      if (!isZipBytes(res.bytes)) {
        throw new Error('URL ended with .zip/.skill but response is not a valid ZIP archive')
      }
      if (subpath === '') {
        const tree = unpackSkillTree(res.bytes, fallbackName)
        if (tree.length > 1) {
          const listed = tree.slice(0, 15).map((item: DiscoveredSkillPackage): string => item.subpath || item.name).join(', ')
          throw new Error(
            `Archive contains ${tree.length} skills (${listed}${tree.length > 15 ? ', ...' : ''}). ` +
            'Specify one via "subpath", multiple via "subpaths", or pass "install_all": true.'
          )
        }
        const only = tree[0]
        return {
          name: only.name,
          description: only.description,
          manualOnly: only.manualOnly,
          files: only.files,
          sourceUrl: cleanUrl,
          resolvedSubpath: only.subpath
        }
      }
      const unpacked = unpackZipWithOptionalSubpath(res.bytes, subpath, fallbackName)
      unpacked.sourceUrl = cleanUrl
      return unpacked
    }

    const text = decodeUtf8(res.bytes)
    if (text.includes('\u0000')) {
      throw new Error('Unsupported binary file. Provide a SKILL.md Markdown URL, a .zip/.skill archive, or a GitHub repo URL.')
    }
    if (looksLikeHtmlDocument(res.contentType, text)) {
      throw new Error(
        'URL returned an HTML webpage instead of a Skill package or Markdown file. ' +
        'Provide a GitHub repository/tree/blob URL, a raw SKILL.md URL, or a .zip/.skill download link.'
      )
    }
    if (text.trim() === '') {
      throw new Error('Downloaded SKILL.md is empty')
    }
    const meta = readSkillMetadata(text, fallbackName)
    return {
      name: meta.name,
      description: meta.description,
      manualOnly: meta.manualOnly,
      files: [skillTextFile(SKILL_ENTRY, text)],
      sourceUrl: cleanUrl,
      resolvedSubpath: subpath
    }
  }

  private stringifyError(error: Object): string {
    if (error instanceof Error) {
      return error.message
    }
    return JSON.stringify(error)
  }
}

export function getSkillOnlineImportService(): SkillOnlineImportService {
  return SkillOnlineImportService.getInstance()
}
