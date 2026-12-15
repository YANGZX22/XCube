import { ChatMessage } from '../../models/ChatModels'

/**
 * 会话内对话树工具
 *
 * 数据模型：
 * - 每条消息用 parentId 指向其在对话链中的前驱消息（根消息 parentId 为空）。
 * - 同一 parentId 的多条消息互为"版本"（兄弟）。
 * - 会话用 activeLeafId 记录当前路径的叶子，从叶子沿 parentId 回溯得到当前展示路径。
 *
 * 所有函数都是纯函数，不修改入参。
 */

// 单条消息的版本信息（在其兄弟中的位置）
export interface MessageVersionInfo {
  index: number  // 0-based，在兄弟列表中的序号
  count: number  // 兄弟总数
}

// 旧数据线性建链的修复项
export interface LegacyChainFix {
  messageId: string
  parentId: string
}

export interface LegacyChainResult {
  fixes: LegacyChainFix[]
  leafId: string
}

/**
 * 判断会话是否仍需要旧数据线性建链。
 *
 * activeLeafId 是对话树已初始化的明确标记。多个根节点不能作为旧数据判据，
 * 因为编辑首条用户消息时，新旧版本会合法地共享空 parentId。
 */
export function shouldBuildLegacyChain(allMessages: ChatMessage[], activeLeafId: string): boolean {
  return allMessages.length > 0 && activeLeafId === ''
}

function buildMessageMap(allMessages: ChatMessage[]): Map<string, ChatMessage> {
  const map = new Map<string, ChatMessage>()
  for (let i = 0; i < allMessages.length; i++) {
    map.set(allMessages[i].id, allMessages[i])
  }
  return map
}

// 按 timestamp 升序排序（同毫秒用 id 兜底，保证稳定确定性）
function sortByTimestampAsc(messages: ChatMessage[]): ChatMessage[] {
  const sorted = messages.slice()
  sorted.sort((a: ChatMessage, b: ChatMessage): number => {
    if (a.timestamp !== b.timestamp) {
      return a.timestamp - b.timestamp
    }
    if (a.id < b.id) {
      return -1
    }
    if (a.id > b.id) {
      return 1
    }
    return 0
  })
  return sorted
}

// 获取某节点的直接子消息（即 parentId === node.id 的消息），按 timestamp 升序
export function getChildren(allMessages: ChatMessage[], nodeId: string): ChatMessage[] {
  const children: ChatMessage[] = []
  for (let i = 0; i < allMessages.length; i++) {
    if (allMessages[i].parentId === nodeId) {
      children.push(allMessages[i])
    }
  }
  return sortByTimestampAsc(children)
}

// 获取某消息的兄弟列表（含自身，相同 parentId），按 timestamp 升序
export function getSiblings(allMessages: ChatMessage[], message: ChatMessage): ChatMessage[] {
  return getChildren(allMessages, message.parentId)
}

// 计算某消息在其兄弟中的版本信息
export function getVersionInfo(allMessages: ChatMessage[], message: ChatMessage): MessageVersionInfo {
  const siblings = getSiblings(allMessages, message)
  let index = 0
  for (let i = 0; i < siblings.length; i++) {
    if (siblings[i].id === message.id) {
      index = i
      break
    }
  }
  return { index, count: siblings.length }
}

// 从某节点沿"最新 child"一路向下走到叶子
export function resolveLeafOfSubtree(allMessages: ChatMessage[], node: ChatMessage): ChatMessage {
  let current = node
  const visited = new Set<string>()
  while (!visited.has(current.id)) {
    visited.add(current.id)
    const children = getChildren(allMessages, current.id)
    if (children.length === 0) {
      break
    }
    // 取 timestamp 最大（最新）的 child
    current = children[children.length - 1]
  }
  return current
}

// 收集某节点及其全部后代的消息 id（用于删除整条子树）
export function collectSubtreeIds(allMessages: ChatMessage[], node: ChatMessage): string[] {
  const ids: string[] = []
  const stack: string[] = [node.id]
  const visited = new Set<string>()
  while (stack.length > 0) {
    const id = stack.pop() as string
    if (visited.has(id)) {
      continue
    }
    visited.add(id)
    ids.push(id)
    const children = getChildren(allMessages, id)
    for (let i = 0; i < children.length; i++) {
      stack.push(children[i].id)
    }
  }
  return ids
}

/**
 * 计算当前活跃路径：从 activeLeafId 沿 parentId 回溯到根，再反转。
 * - activeLeafId 为空或找不到对应消息时：
 *   - 若会话已存在树结构（任意消息有 parentId），回退到最新消息所在分支路径，避免把多分支混排成单列；
 *   - 若为未建链旧数据，回退为按 timestamp 升序的线性序列。
 * - 回溯途中若遇到断链（parentId 指向未落库或被旧版单条删除的节点），自动回退衔接时间线上最近的前驱节点，
 *   防止断链之前的整段历史对话丢失。
 */
export function computeActivePath(allMessages: ChatMessage[], activeLeafId: string): ChatMessage[] {
  if (allMessages.length === 0) {
    return []
  }
  const map = buildMessageMap(allMessages)
  const ordered = sortByTimestampAsc(allMessages)
  let leaf = activeLeafId !== '' ? map.get(activeLeafId) : undefined
  if (leaf === undefined) {
    const hasTreeStructure = activeLeafId !== '' && allMessages.some((m: ChatMessage) => m.parentId !== '')
    if (!hasTreeStructure) {
      // 回退：旧数据没有树结构，直接按时间线性返回全部消息
      stampVersionInfo(allMessages, ordered)
      return ordered
    }
    leaf = ordered[ordered.length - 1]
  }
  const reversed: ChatMessage[] = []
  let current: ChatMessage | undefined = leaf
  const visited = new Set<string>()
  while (current !== undefined && !visited.has(current.id)) {
    visited.add(current.id)
    reversed.push(current)
    if (current.parentId === '') {
      break
    }
    const directParent = map.get(current.parentId)
    if (directParent !== undefined) {
      current = directParent
    } else {
      current = recoverBrokenParent(ordered, current, visited)
    }
  }
  reversed.reverse()
  stampVersionInfo(allMessages, reversed)
  return reversed
}

// 当节点的 parentId 在消息表中缺失（断链）时，在时间线前驱中寻找最近的未访问节点进行自愈衔接
function recoverBrokenParent(
  orderedMessages: ChatMessage[],
  brokenNode: ChatMessage,
  visited: Set<string>
): ChatMessage | undefined {
  let brokenIndex = -1
  for (let i = 0; i < orderedMessages.length; i++) {
    if (orderedMessages[i].id === brokenNode.id) {
      brokenIndex = i
      break
    }
  }
  if (brokenIndex <= 0) {
    return undefined
  }
  for (let i = brokenIndex - 1; i >= 0; i--) {
    const candidate = orderedMessages[i]
    if (!visited.has(candidate.id)) {
      return candidate
    }
  }
  return undefined
}

// 给路径上的每条消息写入运行时版本信息（versionIndex / versionCount）
function stampVersionInfo(allMessages: ChatMessage[], path: ChatMessage[]): void {
  for (let i = 0; i < path.length; i++) {
    const info = getVersionInfo(allMessages, path[i])
    path[i].versionIndex = info.index
    path[i].versionCount = info.count
  }
}

/**
 * 旧数据惰性建链：当会话没有 activeLeafId（树结构未初始化）时，
 * 按 timestamp 升序把所有消息串成单链，返回需要回写的 parentId 修复项与叶子 id。
 * 已经具备 parentId / activeLeafId 的会话不应调用此函数。
 */
export function buildLegacyChain(allMessages: ChatMessage[]): LegacyChainResult {
  const ordered = sortByTimestampAsc(allMessages)
  const fixes: LegacyChainFix[] = []
  let prevId = ''
  for (let i = 0; i < ordered.length; i++) {
    const msg = ordered[i]
    if (msg.parentId !== prevId) {
      fixes.push({ messageId: msg.id, parentId: prevId })
    }
    prevId = msg.id
  }
  return { fixes, leafId: ordered.length > 0 ? ordered[ordered.length - 1].id : '' }
}

/**
 * 解析用于展示的叶子消息 id。
 *
 * 生成中的 AI 回答要等流式结束才落库：
 * - 普通发送时，activeLeafId 停在刚落库的用户消息上，候选 AI 挂在其下方；
 * - 重新生成或换模型重试时，activeLeafId 仍停在旧回复上，候选 AI 挂在当前活跃路径某个祖先（被复用的用户消息）下方。
 * 直接按 activeLeafId 回溯会把这条生成中的消息排除在活跃路径之外——表现为"离开页面再回来时看不到新回复"。
 * 这里在候选消息里挑出挂在当前叶子之下或从当前活跃路径祖先分叉出的最新一条作为展示叶子，
 * 仍忽略挂在完全无关分支上的候选。
 *
 * candidateIds 为尚未落库的消息 id（顺序不限）。没有可用候选时返回原 activeLeafId。
 */
export function resolveDisplayLeafId(
  allMessages: ChatMessage[],
  activeLeafId: string,
  candidateIds: string[]
): string {
  if (activeLeafId === '' || candidateIds.length === 0) {
    return activeLeafId
  }
  const map = buildMessageMap(allMessages)
  const activeLeaf = map.get(activeLeafId)
  if (activeLeaf === undefined) {
    return activeLeafId
  }
  let best: ChatMessage | null = null
  for (let i = 0; i < candidateIds.length; i++) {
    const candidate = map.get(candidateIds[i])
    if (candidate === undefined || candidate.id === activeLeafId) {
      continue
    }
    const hangsUnderActiveLeaf = isDescendantOf(map, candidate, activeLeafId)
    const forksFromActivePathAncestor =
      candidate.parentId !== '' && isDescendantOf(map, activeLeaf, candidate.parentId)
    if (!hangsUnderActiveLeaf && !forksFromActivePathAncestor) {
      continue
    }
    if (best === null || isNewerMessage(candidate, best)) {
      best = candidate
    }
  }
  return best !== null ? best.id : activeLeafId
}

// 沿 parentId 上溯，判断 node 是否为 ancestorId 的后代
function isDescendantOf(map: Map<string, ChatMessage>, node: ChatMessage, ancestorId: string): boolean {
  const visited = new Set<string>()
  visited.add(node.id)
  let parentId = node.parentId
  while (parentId !== '' && !visited.has(parentId)) {
    if (parentId === ancestorId) {
      return true
    }
    visited.add(parentId)
    const parent = map.get(parentId)
    if (parent === undefined) {
      return false
    }
    parentId = parent.parentId
  }
  return false
}

// 与 sortByTimestampAsc 同序：timestamp 优先，同毫秒用 id 兜底
function isNewerMessage(candidate: ChatMessage, current: ChatMessage): boolean {
  if (candidate.timestamp !== current.timestamp) {
    return candidate.timestamp > current.timestamp
  }
  return candidate.id > current.id
}

/**
 * 删除某条消息子树后，解析新的 activeLeafId：
 * 1. 若被删消息存在存活的兄弟版本（同一 parentId），优先切到前一个兄弟版本所在子树的最新叶子（若无前驱兄弟则取第一个后继兄弟），
 *    避免把 activeLeafId 停在父节点上导致其余存活兄弟分支在 UI 上隐藏且无法切换回来；
 * 2. 若无存活兄弟且父节点仍存在，回退到父节点；
 * 3. 否则回退到剩余消息中时间线最新的一条（无剩余消息则为空串）。
 */
export function resolveActiveLeafAfterSubtreeDelete(
  remainingMessages: ChatMessage[],
  deletedMessage: ChatMessage
): string {
  if (remainingMessages.length === 0) {
    return ''
  }
  const parentId = deletedMessage.parentId
  const survivingSiblings = getChildren(remainingMessages, parentId)
  if (survivingSiblings.length > 0) {
    let chosenSibling: ChatMessage = survivingSiblings[0]
    for (let i = 0; i < survivingSiblings.length; i++) {
      if (isNewerMessage(deletedMessage, survivingSiblings[i])) {
        chosenSibling = survivingSiblings[i]
      } else {
        break
      }
    }
    return resolveLeafOfSubtree(remainingMessages, chosenSibling).id
  }
  if (parentId !== '') {
    for (let i = 0; i < remainingMessages.length; i++) {
      if (remainingMessages[i].id === parentId) {
        return parentId
      }
    }
  }
  const ordered = sortByTimestampAsc(remainingMessages)
  return ordered[ordered.length - 1].id
}

/**
 * 当按消息 ID 集合删除非完整子树（例如多选删除中间若干条消息）时，
 * 计算所有存活子消息需要重连到的最近存活祖先，防止产生断链导致前序历史丢失。
 */
export function computeReparentFixesForDeletedIds(
  allMessagesBeforeDelete: ChatMessage[],
  deletedIds: Set<string>
): LegacyChainFix[] {
  if (allMessagesBeforeDelete.length === 0 || deletedIds.size === 0) {
    return []
  }
  const map = buildMessageMap(allMessagesBeforeDelete)
  const fixes: LegacyChainFix[] = []
  for (let i = 0; i < allMessagesBeforeDelete.length; i++) {
    const msg = allMessagesBeforeDelete[i]
    if (deletedIds.has(msg.id)) {
      continue
    }
    if (msg.parentId === '' || !deletedIds.has(msg.parentId)) {
      continue
    }
    let candidateParentId = msg.parentId
    const visited = new Set<string>()
    visited.add(msg.id)
    while (candidateParentId !== '' && deletedIds.has(candidateParentId) && !visited.has(candidateParentId)) {
      visited.add(candidateParentId)
      const deletedNode = map.get(candidateParentId)
      candidateParentId = deletedNode !== undefined ? deletedNode.parentId : ''
    }
    if (candidateParentId !== '' && (!map.has(candidateParentId) || deletedIds.has(candidateParentId))) {
      candidateParentId = ''
    }
    if (candidateParentId !== msg.parentId) {
      fixes.push({ messageId: msg.id, parentId: candidateParentId })
    }
  }
  return fixes
}

/**
 * 多选删除若干节点（并完成重连）后，若原 activeLeafId 被删，计算新的 activeLeafId。
 */
export function resolveActiveLeafAfterBatchDelete(
  allMessagesBeforeDelete: ChatMessage[],
  remainingMessages: ChatMessage[],
  previousActiveLeafId: string,
  deletedIds: Set<string>
): string {
  if (remainingMessages.length === 0) {
    return ''
  }
  if (previousActiveLeafId !== '' && !deletedIds.has(previousActiveLeafId)) {
    const remainingMap = buildMessageMap(remainingMessages)
    if (remainingMap.has(previousActiveLeafId)) {
      return previousActiveLeafId
    }
  }
  const beforeMap = buildMessageMap(allMessagesBeforeDelete)
  const remainingMap = buildMessageMap(remainingMessages)
  let ancestorId = previousActiveLeafId
  const visited = new Set<string>()
  while (ancestorId !== '' && !visited.has(ancestorId)) {
    visited.add(ancestorId)
    const surviving = remainingMap.get(ancestorId)
    if (surviving !== undefined) {
      return resolveLeafOfSubtree(remainingMessages, surviving).id
    }
    const oldNode = beforeMap.get(ancestorId)
    ancestorId = oldNode !== undefined ? oldNode.parentId : ''
  }
  const ordered = sortByTimestampAsc(remainingMessages)
  return ordered[ordered.length - 1].id
}
