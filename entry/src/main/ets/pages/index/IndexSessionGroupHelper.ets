import { ChatSession } from '../../models/ChatModels'
import { SessionFilterType, SessionGroupData } from './IndexPageTypes'
import { getSessionDisplayPreviewText } from '../../utils/ChatSessionDisplayHelper'

export function getFilteredSessionsForIndex(sessions: ChatSession[], searchText: string,
  filterType: SessionFilterType): ChatSession[] {
  const filtered: ChatSession[] = []
  const keyword = searchText.trim().toLowerCase()

  for (let i = 0; i < sessions.length; i++) {
    const session = sessions[i]
    if (filterType === SessionFilterType.FAVORITE) {
      if (!session.isFavorite) {
        continue
      }
    } else if (session.isFavorite) {
      continue
    }
    if (keyword !== '' && !session.title.toLowerCase().includes(keyword) &&
      !getSessionDisplayPreviewText(session).toLowerCase().includes(keyword)) {
      continue
    }
    filtered.push(session)
  }

  filtered.sort((a: ChatSession, b: ChatSession) => {
    if (a.isPinned !== b.isPinned) {
      return a.isPinned ? -1 : 1
    }
    if (a.isPinned && b.isPinned) {
      const pinDiff = (b.pinnedAt > 0 ? b.pinnedAt : b.updatedAt) - (a.pinnedAt > 0 ? a.pinnedAt : a.updatedAt)
      if (pinDiff !== 0) {
        return pinDiff
      }
    }
    return b.updatedAt - a.updatedAt
  })

  return filtered
}

export function getSessionGroupTitle(key: string): Resource {
  if (key === 'pinned') return $r('app.string.group_pinned')
  if (key === 'today') return $r('app.string.group_today')
  if (key === 'yesterday') return $r('app.string.group_yesterday')
  if (key === 'last7days') return $r('app.string.group_last_7_days')
  return $r('app.string.group_older')
}

export function buildSessionGroupsForIndex(filteredSessions: ChatSession[], previous: SessionGroupData[] = []): SessionGroupData[] {
  const pinnedSessions: ChatSession[] = []
  const todaySessions: ChatSession[] = []
  const yesterdaySessions: ChatSession[] = []
  const last7DaysSessions: ChatSession[] = []
  const olderSessions: ChatSession[] = []

  const now = new Date()
  const year = now.getFullYear()
  const month = now.getMonth()
  const date = now.getDate()
  const today = new Date(year, month, date).getTime()
  const yesterday = new Date(year, month, date - 1).getTime()
  const weekStart = new Date(year, month, date - 6).getTime()
  for (let i = 0; i < filteredSessions.length; i++) {
    const session = filteredSessions[i]
    if (session.isPinned) {
      pinnedSessions.push(session)
    } else if (session.updatedAt >= today) {
      todaySessions.push(session)
    } else if (session.updatedAt >= yesterday) {
      yesterdaySessions.push(session)
    } else if (session.updatedAt >= weekStart) {
      last7DaysSessions.push(session)
    } else {
      olderSessions.push(session)
    }
  }

  const groups: SessionGroupData[] = []
  let firstOrdinal = 1
  const addGroup = (key: string, sessions: ChatSession[]): void => {
    if (sessions.length === 0) return
    const existing = previous.find((group: SessionGroupData): boolean => group.key === key)
    if (existing !== undefined) {
      existing.firstOrdinal = firstOrdinal
      const previousSessions = existing.sessions
      if (previousSessions.length !== sessions.length ||
        sessions.some((session: ChatSession, index: number): boolean => session !== previousSessions[index])) {
        existing.sessions = sessions
      }
      groups.push(existing)
    } else {
      groups.push(new SessionGroupData(key, sessions, firstOrdinal))
    }
    firstOrdinal += sessions.length
  }
  addGroup('pinned', pinnedSessions)
  addGroup('today', todaySessions)
  addGroup('yesterday', yesterdaySessions)
  addGroup('last7days', last7DaysSessions)
  addGroup('older', olderSessions)
  return groups
}

export function buildSessionRenderKeyForIndex(session: ChatSession): string {
  const favorite = session.isFavorite ? '1' : '0'
  const pinned = session.isPinned ? '1' : '0'
  const pinnedAt = session.pinnedAt.toString()
  const updatedAt = session.updatedAt.toString()
  const messageCount = session.messageCount.toString()
  const title = session.title
  const iconCategory = session.iconCategory
  const preview = getSessionDisplayPreviewText(session)
  return `${session.id}_${favorite}_${pinned}_${pinnedAt}_${updatedAt}_${messageCount}_${title}_${iconCategory}_${preview}`
}

export function buildSessionGroupRenderKey(group: SessionGroupData, filterType: SessionFilterType, searchText: string):
  string {
  let orderSignature = ''
  for (let i = 0; i < group.sessions.length; i++) {
    orderSignature += `${buildSessionRenderKeyForIndex(group.sessions[i])}|`
  }
  return `${group.key}_${filterType.toString()}_${searchText}_${orderSignature}`
}
