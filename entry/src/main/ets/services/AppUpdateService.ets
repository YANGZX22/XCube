import { url } from '@kit.ArkTS'
import { getHttpService, HttpResponse, HttpService } from './HttpService'
import { isAppVersionNewer, normalizeAppVersion } from '../utils/AppVersionUtils'

export const XCUBE_RELEASES_URL = 'https://github.com/YANGZX22/XCube/releases'
const XCUBE_LATEST_RELEASE_API_URL = 'https://api.github.com/repos/YANGZX22/XCube/releases/latest'

interface GitHubLatestReleasePayload {
  tag_name?: string
  name?: string
  body?: string
}

function findInvitationUrl(notes: string): string {
  const links = notes.match(/\bhttps?:\/\/[^\s<>"'`()[\]，。；！？、（）]+/gi) ?? []
  for (const link of links) {
    const candidate = link.replace(/&(?:amp|#0*38|#x0*26);/gi, '&').replace(/[.,;:!?]+$/, '')
    if (!/^https:\/\/appgallery\.huawei\.com\//i.test(candidate)) continue
    try {
      const target = url.URL.parseURL(candidate)
      if (target.hostname === 'appgallery.huawei.com' && /^\/link\/invite-test(?:-wap)?\/?$/.test(target.pathname) &&
        target.params.get('taskId')?.trim() && target.params.get('invitationCode')?.trim()) {
        return target.href
      }
    } catch (_) {
      // A malformed candidate should not hide a valid invitation later in the release notes.
    }
  }
  return ''
}

function extractVersionLogSection(rawBody: string): string {
  const normalized = rawBody.replace(/\r\n/g, '\n').replace(/\r/g, '\n')
  const lines = normalized.split('\n')
  let sectionLevel = 0
  let sectionStart = -1
  let sectionEnd = lines.length

  for (let i = 0; i < lines.length; i++) {
    const trimmed = lines[i].trim()
    const headingMatch = trimmed.match(/^(#{1,6})\s+(.+?)\s*#*$/)
    if (!headingMatch) {
      continue
    }
    const level = headingMatch[1].length
    const title = headingMatch[2].replace(/[:：]+$/, '').trim()
    if (sectionStart < 0) {
      if (/^version\s+log$/i.test(title)) {
        sectionLevel = level
        sectionStart = i + 1
      }
    } else if (level <= sectionLevel) {
      sectionEnd = i
      break
    }
  }

  if (sectionStart < 0) {
    return normalized
  }
  return lines.slice(sectionStart, sectionEnd).join('\n').trim()
}

function formatReleaseNotesPlainText(markdown: string): string {
  const rawLines = markdown.replace(/\r\n/g, '\n').replace(/\r/g, '\n').split('\n')
  const formattedLines: string[] = []

  for (let i = 0; i < rawLines.length; i++) {
    let line = rawLines[i].trim()
    // 跳过或清理自定义引用框 / GitHub Alert 标记头（如 > [!IMPORTANT]- 标题）
    if (/^>\s*\[![^\]]+\][+-]?\s*$/i.test(line)) {
      continue
    }
    line = line.replace(
      /^>\s*\[!(?:IMPORTANT|NOTE|FIRST|SECOND|THIRD|NOTDO|SUMMARY|TIP|WARNING|CAUTION)\][+-]?\s*/i,
      ''
    )
    line = line.replace(/^>\s?/, '')
    line = line.replace(/<[^>]+>/g, '')
    line = line.replace(/!\[([^\]]*)\]\([^)]*\)/g, '$1')
    line = line.replace(/\[([^\]]+)\]\([^)]*\)/g, '$1')
    line = line.replace(/^#{1,6}\s+/, '')
    line = line.replace(/^[-*+]\s+/, '• ')
    line = line.replace(/\*\*([^*]+)\*\*/g, '$1')
    line = line.replace(/__([^_]+)__/g, '$1')
    line = line.replace(/~~([^~]+)~~/g, '$1')
    line = line.replace(/`([^`]+)`/g, '$1')
    line = line.trim()

    if (line === '') {
      if (formattedLines.length > 0 && formattedLines[formattedLines.length - 1] !== '') {
        formattedLines.push('')
      }
      continue
    }
    formattedLines.push(line)
  }

  while (formattedLines.length > 0 && formattedLines[formattedLines.length - 1] === '') {
    formattedLines.pop()
  }
  return formattedLines.join('\n')
}

export class AppUpdateInfo {
  hasUpdate: boolean = false
  latestVersion: string = ''
  releaseName: string = ''
  releaseNotes: string = ''
  releaseUrl: string = XCUBE_RELEASES_URL
  invitationUrl: string = ''

  static fromRelease(payload: GitHubLatestReleasePayload, currentVersion: string): AppUpdateInfo {
    const tag = (payload.tag_name ?? '').trim()
    const result = new AppUpdateInfo()
    result.latestVersion = normalizeAppVersion(tag)
    if (result.latestVersion === '') {
      throw new Error('GitHub release response does not contain a version tag')
    }
    const rawBody = (payload.body ?? '').trim()
    result.releaseName = (payload.name ?? '').trim()
    result.invitationUrl = findInvitationUrl(rawBody)
    result.releaseNotes = formatReleaseNotesPlainText(extractVersionLogSection(rawBody))
    result.releaseUrl = `${XCUBE_RELEASES_URL}/tag/${encodeURIComponent(tag)}`
    result.hasUpdate = isAppVersionNewer(result.latestVersion, currentVersion)
    return result
  }
}

export class AppUpdateService {
  private static instance: AppUpdateService | null = null
  private httpService: HttpService = getHttpService()

  private constructor() {}

  static getInstance(): AppUpdateService {
    if (AppUpdateService.instance === null) {
      AppUpdateService.instance = new AppUpdateService()
    }
    return AppUpdateService.instance
  }

  async checkForUpdate(currentVersion: string): Promise<AppUpdateInfo> {
    const headers: Record<string, string> = {
      'Accept': 'application/vnd.github+json',
      'Cache-Control': 'no-cache',
      'X-GitHub-Api-Version': '2022-11-28',
      'User-Agent': `XCube/${currentVersion}`
    }
    const response: HttpResponse = await this.httpService.get(XCUBE_LATEST_RELEASE_API_URL, headers,
      { timeout: 15000 })
    if (!response.success) {
      const detail = response.errorMessage !== '' ? response.errorMessage : `HTTP ${response.statusCode}`
      throw new Error(`GitHub release request failed: ${detail}`)
    }

    let payload: GitHubLatestReleasePayload
    try {
      payload = JSON.parse(response.data) as GitHubLatestReleasePayload
    } catch (error) {
      throw new Error(`Invalid GitHub release response: ${JSON.stringify(error)}`)
    }

    return AppUpdateInfo.fromRelease(payload, currentVersion)
  }
}

export function getAppUpdateService(): AppUpdateService {
  return AppUpdateService.getInstance()
}
