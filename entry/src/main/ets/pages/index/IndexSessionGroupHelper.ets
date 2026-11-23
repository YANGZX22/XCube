import { ChatSession } from '../../models/ChatModels'
import { SessionFilterType, SessionGroupData } from './IndexPageTypes'
import { getSessionDisplayPreviewText } from '../../utils/ChatSessionDisplayHelper'

export function getFilteredSessionsForIndex(sessions: ChatSession[], searchText: string,
  filterType: SessionFilterType): ChatSession[] {
  const filtered: ChatSession[] = []
  const keyword = searchText.trim().toLowerCase()

  for (let i = 0; i < sessions.length; i++) {
    const session = sessions[i]
    if (filterType === SessionFilterType.FAVORITE && !session.isFavorite) {
      continue
    }
    if (keyword !== '') {
      const titleMatched = session.title.toLowerCase().includes(keyword)
      const previewMatched = getSessionDisplayPreviewText(session).toLowerCase().includes(keyword)
      if (!titleMatched && !previewMatched) {
        continue
      }
    }
    filtered.push(session)
  }

  filtered.sort((a: ChatSession, b: ChatSession) => {
    return b.updatedAt - a.updatedAt
  })

  return filtered
}

export function getSessionGroupTitle(key: string): Resource {
  if (key === 'today') return $r('app.string.group_today')
  if (key === 'yesterday') return $r('app.string.group_yesterday')
  if (key === 'last7days') return $r('app.string.group_last_7_days')
  return $r('app.string.group_older')
}

export function buildSessionGroupsForIndex(filteredSessions: ChatSession[]): SessionGroupData[] {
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
    if (session.updatedAt >= today) {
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
  if (todaySessions.length > 0) {
    groups.push(new SessionGroupData('today', todaySessions))
  }
  if (yesterdaySessions.length > 0) {
    groups.push(new SessionGroupData('yesterday', yesterdaySessions))
  }
  if (last7DaysSessions.length > 0) {
    groups.push(new SessionGroupData('last7days', last7DaysSessions))
  }
  if (olderSessions.length > 0) {
    groups.push(new SessionGroupData('older', olderSessions))
  }
  return groups
}

export function buildSessionRenderKeyForIndex(session: ChatSession): string {
  const favorite = session.isFavorite ? '1' : '0'
  const updatedAt = session.updatedAt.toString()
  const messageCount = session.messageCount.toString()
  const title = session.title
  const preview = getSessionDisplayPreviewText(session)
  return `${session.id}_${favorite}_${updatedAt}_${messageCount}_${title}_${preview}`
}

export function buildSessionGroupRenderKey(group: SessionGroupData, filterType: SessionFilterType, searchText: string):
  string {
  let orderSignature = ''
  for (let i = 0; i < group.sessions.length; i++) {
    orderSignature += `${buildSessionRenderKeyForIndex(group.sessions[i])}|`
  }
  return `${group.key}_${filterType.toString()}_${searchText}_${orderSignature}`
}
