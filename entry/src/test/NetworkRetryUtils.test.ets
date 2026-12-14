import { describe, it, expect } from '@ohos/hypium'
import { getAIApiService, RequestMessage } from '../main/ets/services/AIApiService'
import { AttachmentType, MessageAttachment } from '../main/ets/models/ChatModels'
import {
  computeRetryBackoffMs,
  extractHttpStatusFromError,
  isRetryableHttpStatus,
  isRetryableNetworkOrStreamError,
  sleepWithCancel
} from '../main/ets/utils/NetworkRetryUtils'

export default function networkRetryUtilsTest() {
  describe('networkRetryUtilsTest', () => {
    it('classifies_transient_netstack_and_http_errors_as_retryable', 0, () => {
      expect(isRetryableHttpStatus(408)).assertEqual(true)
      expect(isRetryableHttpStatus(429)).assertEqual(true)
      expect(isRetryableHttpStatus(502)).assertEqual(true)
      expect(isRetryableHttpStatus(503)).assertEqual(true)
      expect(isRetryableHttpStatus(504)).assertEqual(true)
      expect(isRetryableHttpStatus(529)).assertEqual(true)

      expect(isRetryableNetworkOrStreamError('连接超时，请检查网络或服务地址')).assertEqual(true)
      expect(isRetryableNetworkOrStreamError('网络数据接收失败 (2300056)')).assertEqual(true)
      expect(isRetryableNetworkOrStreamError('HTTP 502: Bad Gateway')).assertEqual(true)
      expect(isRetryableNetworkOrStreamError('HTTP Error: 429')).assertEqual(true)
      expect(isRetryableNetworkOrStreamError('Overloaded')).assertEqual(true)
    })

    it('rejects_permanent_auth_quota_and_validation_errors', 0, () => {
      expect(isRetryableHttpStatus(400)).assertEqual(false)
      expect(isRetryableHttpStatus(401)).assertEqual(false)
      expect(isRetryableHttpStatus(403)).assertEqual(false)
      expect(isRetryableHttpStatus(404)).assertEqual(false)

      expect(extractHttpStatusFromError('HTTP 401: Unauthorized')).assertEqual(401)
      expect(isRetryableNetworkOrStreamError('HTTP 401: Invalid API key')).assertEqual(false)
      expect(isRetryableNetworkOrStreamError('HTTP 429: insufficient_quota - please check billing')).assertEqual(false)
      expect(isRetryableNetworkOrStreamError('账户余额不足')).assertEqual(false)
      expect(isRetryableNetworkOrStreamError('context_length_exceeded: maximum context length is 128000')).assertEqual(false)
      expect(isRetryableNetworkOrStreamError('Request cancelled')).assertEqual(false)
    })

    it('computes_exponential_backoff_and_aborts_sleep_immediately_on_cancel', 0, async () => {
      const normalFirst = computeRetryBackoffMs(1, '连接超时', false)
      const normalSecond = computeRetryBackoffMs(2, '连接超时', false)
      const rateLimitFirst = computeRetryBackoffMs(1, 'HTTP 429: Too Many Requests', false)

      expect(normalFirst).assertEqual(900)
      expect(normalSecond).assertEqual(1800)
      expect(rateLimitFirst).assertEqual(2000)

      let cancelled = true
      const start = Date.now()
      const proceeded = await sleepWithCancel(5000, (): boolean => cancelled)
      const elapsed = Date.now() - start
      expect(proceeded).assertEqual(false)
      expect(elapsed < 200).assertEqual(true)
    })

    it('coalesces_consecutive_unanswered_user_messages_for_strict_providers', 0, () => {
      const apiService = getAIApiService()
      const sys = new RequestMessage('system', 'System prompt')
      const att1 = new MessageAttachment('att-1', AttachmentType.IMAGE, 'a.png', '/tmp/a.png', 'image/png', 120)
      const user1 = new RequestMessage('user', 'First unanswered prompt', [att1])
      user1.conversationUserId = 'u-1'
      const user2 = new RequestMessage('user', 'Follow-up after stopping and switching model')
      user2.conversationUserId = 'u-2'

      const merged = apiService.coalesceConsecutiveUserMessages([sys, user1, user2])
      expect(merged.length).assertEqual(2)
      expect(merged[0].role).assertEqual('system')
      expect(merged[1].role).assertEqual('user')
      expect(merged[1].content).assertEqual('First unanswered prompt\n\nFollow-up after stopping and switching model')
      expect(merged[1].attachments.length).assertEqual(1)
      expect(merged[1].conversationUserId).assertEqual('u-2')
    })
  })
}
