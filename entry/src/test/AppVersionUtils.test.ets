import { describe, expect, it } from '@ohos/hypium'
import { AppUpdateInfo } from '../main/ets/services/AppUpdateService'
import { isAppVersionNewer, normalizeAppVersion } from '../main/ets/utils/AppVersionUtils'

export default function appVersionUtilsTest() {
  describe('appVersionUtilsTest', () => {
    it('normalizes_github_release_tags', 0, () => {
      expect(normalizeAppVersion('v1.2.2')).assertEqual('1.2.2')
      expect(normalizeAppVersion(' V1.3.0 ')).assertEqual('1.3.0')
    })

    it('compares_numeric_version_segments', 0, () => {
      expect(isAppVersionNewer('v1.2.3', '1.2.2')).assertTrue()
      expect(isAppVersionNewer('v1.10.0', '1.2.2')).assertTrue()
      expect(isAppVersionNewer('1.2.2', '1.2.2')).assertFalse()
      expect(isAppVersionNewer('1.2.1', '1.2.2')).assertFalse()
    })

    it('rejects_invalid_versions', 0, () => {
      expect(isAppVersionNewer('latest', '1.2.2')).assertFalse()
      expect(isAppVersionNewer('1.2.3', 'unknown')).assertFalse()
    })

    it('reads_the_appgallery_badge_from_each_release', 0, () => {
      const base = 'https://appgallery.huawei.com/link/invite-test-wap?taskId='
      const badge = `<a href="${base}first&amp;invitationCode=one"><img src="https://img.shields.io/badge/download-red" /></a>`
      const first = AppUpdateInfo.fromRelease({ tag_name: 'v2.1.1', body: badge }, '2.1.0')
      expect(first.invitationUrl).assertEqual(`${base}first&invitationCode=one`)
      expect(first.hasUpdate).assertTrue()
      const nextUrl = `${base}second&invitationCode=two`
      const next = AppUpdateInfo.fromRelease({ tag_name: 'v2.1.2', body: `[邀测](${nextUrl})` }, '2.1.2')
      expect(next.invitationUrl).assertEqual(nextUrl)
      expect(next.hasUpdate).assertFalse()
      const plain = AppUpdateInfo.fromRelease({ tag_name: 'v2.1.2', body: `邀测链接：${nextUrl}。` }, '2.1.1')
      expect(plain.invitationUrl).assertEqual(nextUrl)
    })

    it('falls_back_to_the_specific_release_without_a_valid_invitation', 0, () => {
      const unrelated = 'https://appgallery.huawei.com.example.org/link/invite-test-wap?taskId=other&invitationCode=no'
      const incomplete = 'https://appgallery.huawei.com/link/invite-test-wap?taskId=missing-code'
      const release = AppUpdateInfo.fromRelease({ tag_name: 'v2.2.0', body: unrelated + '\n' + incomplete }, '2.1.1')
      expect(release.invitationUrl).assertEqual('')
      expect(release.releaseUrl).assertEqual('https://github.com/YANGZX22/XCube/releases/tag/v2.2.0')
      expect(release.hasUpdate).assertTrue()
    })
  })
}
