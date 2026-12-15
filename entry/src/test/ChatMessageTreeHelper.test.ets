import { describe, it, expect } from '@ohos/hypium'
import { ChatMessage, MessageRole } from '../main/ets/models/ChatModels'
import {
  buildLegacyChain,
  computeActivePath,
  computeReparentFixesForDeletedIds,
  resolveActiveLeafAfterBatchDelete,
  resolveActiveLeafAfterSubtreeDelete,
  resolveDisplayLeafId,
  shouldBuildLegacyChain
} from '../main/ets/pages/chat/ChatMessageTreeHelper'

function createTreeMessage(
  id: string,
  role: MessageRole,
  parentId: string,
  timestamp: number
): ChatMessage {
  const message = new ChatMessage(id, role, id)
  message.parentId = parentId
  message.timestamp = timestamp
  return message
}

export default function chatMessageTreeHelperTest() {
  describe('chatMessageTreeHelperTest', () => {
    it('preserves_root_message_versions_after_reload', 0, () => {
      const originalUser = createTreeMessage('user-1', MessageRole.USER, '', 1)
      const originalAssistant = createTreeMessage('assistant-1', MessageRole.ASSISTANT, 'user-1', 2)
      const editedUser = createTreeMessage('user-2', MessageRole.USER, '', 3)
      const editedAssistant = createTreeMessage('assistant-2', MessageRole.ASSISTANT, 'user-2', 4)
      const allMessages = [originalUser, originalAssistant, editedUser, editedAssistant]

      expect(shouldBuildLegacyChain(allMessages, editedAssistant.id)).assertEqual(false)

      const activePath = computeActivePath(allMessages, editedAssistant.id)
      expect(activePath.length).assertEqual(2)
      expect(activePath[0].id).assertEqual(editedUser.id)
      expect(activePath[1].id).assertEqual(editedAssistant.id)
      expect(activePath[0].versionIndex).assertEqual(1)
      expect(activePath[0].versionCount).assertEqual(2)
      expect(editedUser.parentId).assertEqual('')
    })

    it('builds_a_linear_chain_only_for_uninitialized_legacy_sessions', 0, () => {
      const user = createTreeMessage('legacy-user', MessageRole.USER, '', 1)
      const assistant = createTreeMessage('legacy-assistant', MessageRole.ASSISTANT, '', 2)
      const legacyMessages = [user, assistant]

      expect(shouldBuildLegacyChain(legacyMessages, '')).assertEqual(true)
      expect(shouldBuildLegacyChain(legacyMessages, 'missing-leaf')).assertEqual(false)

      const migration = buildLegacyChain(legacyMessages)
      expect(migration.leafId).assertEqual(assistant.id)
      expect(migration.fixes.length).assertEqual(1)
      expect(migration.fixes[0].messageId).assertEqual(assistant.id)
      expect(migration.fixes[0].parentId).assertEqual(user.id)
    })

    it('keeps_streaming_reply_on_the_active_path_after_returning_to_the_page', 0, () => {
      // 生成途中离开页面：用户消息已落库（activeLeafId 停在它上面），AI 回答还在流式生成
      const user = createTreeMessage('user-1', MessageRole.USER, '', 1)
      const streaming = createTreeMessage('assistant-1', MessageRole.ASSISTANT, 'user-1', 2)
      const allMessages = [user, streaming]

      expect(computeActivePath(allMessages, user.id).length).assertEqual(1)

      const displayLeafId = resolveDisplayLeafId(allMessages, user.id, [streaming.id])
      expect(displayLeafId).assertEqual(streaming.id)

      const activePath = computeActivePath(allMessages, displayLeafId)
      expect(activePath.length).assertEqual(2)
      expect(activePath[1].id).assertEqual(streaming.id)
    })

    it('ignores_pending_messages_that_hang_off_another_branch', 0, () => {
      const user = createTreeMessage('user-1', MessageRole.USER, '', 1)
      const otherUser = createTreeMessage('user-2', MessageRole.USER, '', 3)
      const otherStreaming = createTreeMessage('assistant-2', MessageRole.ASSISTANT, 'user-2', 4)
      const allMessages = [user, otherUser, otherStreaming]

      expect(resolveDisplayLeafId(allMessages, user.id, [otherStreaming.id])).assertEqual(user.id)
      expect(resolveDisplayLeafId(allMessages, user.id, ['missing-id'])).assertEqual(user.id)
      expect(resolveDisplayLeafId(allMessages, '', [otherStreaming.id])).assertEqual('')
    })

    it('picks_the_newest_pending_descendant_of_the_current_leaf', 0, () => {
      const user = createTreeMessage('user-1', MessageRole.USER, '', 1)
      const earlier = createTreeMessage('assistant-1', MessageRole.ASSISTANT, 'user-1', 2)
      const later = createTreeMessage('assistant-2', MessageRole.ASSISTANT, 'user-1', 5)
      const allMessages = [user, earlier, later]

      expect(resolveDisplayLeafId(allMessages, user.id, [earlier.id, later.id])).assertEqual(later.id)
      expect(resolveDisplayLeafId(allMessages, user.id, [later.id, earlier.id])).assertEqual(later.id)
    })

    it('keeps_regenerated_streaming_reply_visible_when_active_leaf_is_previous_reply', 0, () => {
      const user1 = createTreeMessage('user-1', MessageRole.USER, '', 1)
      const previousReply = createTreeMessage('assistant-1', MessageRole.ASSISTANT, 'user-1', 2)
      const regeneratedReply = createTreeMessage('assistant-2', MessageRole.ASSISTANT, 'user-1', 5)
      const allMessages = [user1, previousReply, regeneratedReply]

      const displayLeafId = resolveDisplayLeafId(allMessages, previousReply.id, [regeneratedReply.id])
      expect(displayLeafId).assertEqual(regeneratedReply.id)

      const activePath = computeActivePath(allMessages, displayLeafId)
      expect(activePath.length).assertEqual(2)
      expect(activePath[0].id).assertEqual(user1.id)
      expect(activePath[1].id).assertEqual(regeneratedReply.id)
      expect(activePath[1].versionIndex).assertEqual(1)
      expect(activePath[1].versionCount).assertEqual(2)
    })

    it('keeps_mid_conversation_regenerated_reply_visible_after_returning_to_the_page', 0, () => {
      const user1 = createTreeMessage('user-1', MessageRole.USER, '', 1)
      const ai1 = createTreeMessage('assistant-1', MessageRole.ASSISTANT, 'user-1', 2)
      const user2 = createTreeMessage('user-2', MessageRole.USER, 'assistant-1', 3)
      const ai2 = createTreeMessage('assistant-2', MessageRole.ASSISTANT, 'user-2', 4)
      const regeneratedAi1 = createTreeMessage('assistant-1-v2', MessageRole.ASSISTANT, 'user-1', 10)
      const allMessages = [user1, ai1, user2, ai2, regeneratedAi1]

      const displayLeafId = resolveDisplayLeafId(allMessages, ai2.id, [regeneratedAi1.id])
      expect(displayLeafId).assertEqual(regeneratedAi1.id)

      const activePath = computeActivePath(allMessages, displayLeafId)
      expect(activePath.length).assertEqual(2)
      expect(activePath[0].id).assertEqual(user1.id)
      expect(activePath[1].id).assertEqual(regeneratedAi1.id)
    })

    it('recovers_earlier_history_when_parent_link_is_broken', 0, () => {
      const user1 = createTreeMessage('user-1', MessageRole.USER, '', 10)
      const ai1 = createTreeMessage('ai-1', MessageRole.ASSISTANT, 'user-1', 20)
      const user2 = createTreeMessage('user-2', MessageRole.USER, 'ai-1', 30)
      // 模拟中间某次异常 AI 气泡未落库，但下一条消息 user-3 的 parentId 指向了缺失的 ghost-ai-2
      const user3 = createTreeMessage('user-3', MessageRole.USER, 'ghost-ai-2', 50)
      const ai3 = createTreeMessage('ai-3', MessageRole.ASSISTANT, 'user-3', 60)
      const allMessages = [user1, ai1, user2, user3, ai3]

      const activePath = computeActivePath(allMessages, ai3.id)
      expect(activePath.length).assertEqual(5)
      expect(activePath[0].id).assertEqual(user1.id)
      expect(activePath[1].id).assertEqual(ai1.id)
      expect(activePath[2].id).assertEqual(user2.id)
      expect(activePath[3].id).assertEqual(user3.id)
      expect(activePath[4].id).assertEqual(ai3.id)
    })

    it('switches_to_surviving_sibling_subtree_after_deleting_regenerated_branch', 0, () => {
      const user1 = createTreeMessage('user-1', MessageRole.USER, '', 10)
      const ai1V1 = createTreeMessage('ai-1-v1', MessageRole.ASSISTANT, 'user-1', 20)
      const followUpUser = createTreeMessage('user-2', MessageRole.USER, 'ai-1-v1', 30)
      const followUpAi = createTreeMessage('ai-2', MessageRole.ASSISTANT, 'user-2', 40)
      const ai1V2 = createTreeMessage('ai-1-v2', MessageRole.ASSISTANT, 'user-1', 50)

      const remainingAfterDeletingV2 = [user1, ai1V1, followUpUser, followUpAi]
      const nextLeafId = resolveActiveLeafAfterSubtreeDelete(remainingAfterDeletingV2, ai1V2)
      expect(nextLeafId).assertEqual(followUpAi.id)

      const activePath = computeActivePath(remainingAfterDeletingV2, nextLeafId)
      expect(activePath.length).assertEqual(4)
      expect(activePath[1].id).assertEqual(ai1V1.id)
      expect(activePath[3].id).assertEqual(followUpAi.id)
    })

    it('reparents_surviving_children_when_batch_deleting_middle_messages', 0, () => {
      const user1 = createTreeMessage('user-1', MessageRole.USER, '', 10)
      const ai1 = createTreeMessage('ai-1', MessageRole.ASSISTANT, 'user-1', 20)
      const user2 = createTreeMessage('user-2', MessageRole.USER, 'ai-1', 30)
      const ai2 = createTreeMessage('ai-2', MessageRole.ASSISTANT, 'user-2', 40)
      const before = [user1, ai1, user2, ai2]
      const deletedSet = new Set<string>(['ai-1', 'user-2'])

      const fixes = computeReparentFixesForDeletedIds(before, deletedSet)
      expect(fixes.length).assertEqual(1)
      expect(fixes[0].messageId).assertEqual('ai-2')
      expect(fixes[0].parentId).assertEqual('user-1')

      ai2.parentId = fixes[0].parentId
      const remaining = [user1, ai2]
      const nextLeaf = resolveActiveLeafAfterBatchDelete(before, remaining, ai2.id, deletedSet)
      expect(nextLeaf).assertEqual(ai2.id)

      const path = computeActivePath(remaining, nextLeaf)
      expect(path.length).assertEqual(2)
      expect(path[0].id).assertEqual(user1.id)
      expect(path[1].id).assertEqual(ai2.id)
    })
  })
}
