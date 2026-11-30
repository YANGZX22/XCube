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
    result.releaseName = (payload.name ?? '').trim()
    result.releaseNotes = (payload.body ?? '').trim()
    result.releaseUrl = `${XCUBE_RELEASES_URL}/tag/${encodeURIComponent(tag)}`
    result.invitationUrl = findInvitationUrl(result.releaseNotes)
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
