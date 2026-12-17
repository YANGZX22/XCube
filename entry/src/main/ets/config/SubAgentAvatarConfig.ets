import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { normalizeToolIconId } from '../utils/ToolIconUtils'

export enum SubAgentAvatarRole {
  EXPLORER = 'explorer',
  PLANNER = 'planner',
  CODER = 'coder',
  REVIEWER = 'reviewer',
  WRITER = 'writer'
}

export enum SubAgentAvatarState {
  IDLE = 'idle',
  WORKING = 'working',
  DONE = 'done',
  FAILED = 'failed'
}

const DEFAULT_ROLE_ROTATION: SubAgentAvatarRole[] = [
  SubAgentAvatarRole.EXPLORER,
  SubAgentAvatarRole.CODER,
  SubAgentAvatarRole.WRITER,
  SubAgentAvatarRole.PLANNER,
  SubAgentAvatarRole.REVIEWER
]

export function isSubAgentAvatarOutcome(state: SubAgentAvatarState): boolean {
  return state === SubAgentAvatarState.DONE || state === SubAgentAvatarState.FAILED
}

export function resolveSubAgentAvatarRoleLabel(role: SubAgentAvatarRole): string {
  switch (role) {
    case SubAgentAvatarRole.EXPLORER:
      return pickLocalizedText('探索', 'Explorer')
    case SubAgentAvatarRole.PLANNER:
      return pickLocalizedText('规划', 'Planner')
    case SubAgentAvatarRole.CODER:
      return pickLocalizedText('编码', 'Coder')
    case SubAgentAvatarRole.REVIEWER:
      return pickLocalizedText('审查', 'Reviewer')
    case SubAgentAvatarRole.WRITER:
      return pickLocalizedText('撰写', 'Writer')
  }
}

export function resolveSubAgentAvatarAccentHex(
  role: SubAgentAvatarRole,
  state: SubAgentAvatarState,
  isDarkMode: boolean
): string {
  if (state === SubAgentAvatarState.FAILED) {
    return isDarkMode ? '#F87171' : '#DC2626'
  }
  if (state === SubAgentAvatarState.DONE) {
    return isDarkMode ? '#34D399' : '#15803D'
  }
  switch (role) {
    case SubAgentAvatarRole.EXPLORER:
      return isDarkMode ? '#60A5FA' : '#2563EB'
    case SubAgentAvatarRole.PLANNER:
      return isDarkMode ? '#9B82FF' : '#6B4CE6'
    case SubAgentAvatarRole.CODER:
      return isDarkMode ? '#38BDF8' : '#0891B2'
    case SubAgentAvatarRole.REVIEWER:
      return isDarkMode ? '#FFB23E' : '#C97A10'
    case SubAgentAvatarRole.WRITER:
      return isDarkMode ? '#F472B6' : '#DB2777'
  }
}

export function resolveSubAgentAvatarCycleDurationMs(
  role: SubAgentAvatarRole,
  state: SubAgentAvatarState
): number {
  if (state === SubAgentAvatarState.DONE) {
    return 1000
  }
  if (state === SubAgentAvatarState.FAILED) {
    return 650
  }
  if (state === SubAgentAvatarState.IDLE) {
    return 0
  }
  switch (role) {
    case SubAgentAvatarRole.EXPLORER:
    case SubAgentAvatarRole.PLANNER:
      return 3000
    case SubAgentAvatarRole.CODER:
    case SubAgentAvatarRole.WRITER:
      return 2400
    case SubAgentAvatarRole.REVIEWER:
      return 3200
  }
}

export function resolveSubAgentAvatarResource(
  role: SubAgentAvatarRole,
  state: SubAgentAvatarState,
  animated: boolean
): Resource {
  const active = animated && state !== SubAgentAvatarState.IDLE
  switch (role) {
    case SubAgentAvatarRole.EXPLORER:
      if (state === SubAgentAvatarState.WORKING) {
        return active ? $r('app.media.subagent_explorer_working_active') : $r('app.media.subagent_explorer_working')
      }
      if (state === SubAgentAvatarState.DONE) {
        return active ? $r('app.media.subagent_explorer_done_active') : $r('app.media.subagent_explorer_done')
      }
      if (state === SubAgentAvatarState.FAILED) {
        return active ? $r('app.media.subagent_explorer_failed_active') : $r('app.media.subagent_explorer_failed')
      }
      return $r('app.media.subagent_explorer_idle')

    case SubAgentAvatarRole.PLANNER:
      if (state === SubAgentAvatarState.WORKING) {
        return active ? $r('app.media.subagent_planner_working_active') : $r('app.media.subagent_planner_working')
      }
      if (state === SubAgentAvatarState.DONE) {
        return active ? $r('app.media.subagent_planner_done_active') : $r('app.media.subagent_planner_done')
      }
      if (state === SubAgentAvatarState.FAILED) {
        return active ? $r('app.media.subagent_planner_failed_active') : $r('app.media.subagent_planner_failed')
      }
      return $r('app.media.subagent_planner_idle')

    case SubAgentAvatarRole.CODER:
      if (state === SubAgentAvatarState.WORKING) {
        return active ? $r('app.media.subagent_coder_working_active') : $r('app.media.subagent_coder_working')
      }
      if (state === SubAgentAvatarState.DONE) {
        return active ? $r('app.media.subagent_coder_done_active') : $r('app.media.subagent_coder_done')
      }
      if (state === SubAgentAvatarState.FAILED) {
        return active ? $r('app.media.subagent_coder_failed_active') : $r('app.media.subagent_coder_failed')
      }
      return $r('app.media.subagent_coder_idle')

    case SubAgentAvatarRole.REVIEWER:
      if (state === SubAgentAvatarState.WORKING) {
        return active ? $r('app.media.subagent_reviewer_working_active') : $r('app.media.subagent_reviewer_working')
      }
      if (state === SubAgentAvatarState.DONE) {
        return active ? $r('app.media.subagent_reviewer_done_active') : $r('app.media.subagent_reviewer_done')
      }
      if (state === SubAgentAvatarState.FAILED) {
        return active ? $r('app.media.subagent_reviewer_failed_active') : $r('app.media.subagent_reviewer_failed')
      }
      return $r('app.media.subagent_reviewer_idle')

    case SubAgentAvatarRole.WRITER:
    default:
      if (state === SubAgentAvatarState.WORKING) {
        return active ? $r('app.media.subagent_writer_working_active') : $r('app.media.subagent_writer_working')
      }
      if (state === SubAgentAvatarState.DONE) {
        return active ? $r('app.media.subagent_writer_done_active') : $r('app.media.subagent_writer_done')
      }
      if (state === SubAgentAvatarState.FAILED) {
        return active ? $r('app.media.subagent_writer_failed_active') : $r('app.media.subagent_writer_failed')
      }
      return $r('app.media.subagent_writer_idle')
  }
}

function matchRoleFromText(text: string): SubAgentAvatarRole | null {
  const lower = text.toLowerCase()
  if (/(review|audit|verify|check|test|qa|validate|critic|审查|检查|验证|测试|校验|核对|对拍|复核)/.test(lower)) {
    return SubAgentAvatarRole.REVIEWER
  }
  if (/(plan|architect|strategy|outline|roadmap|design|规划|计划|方案|架构|拆解|路线)/.test(lower)) {
    return SubAgentAvatarRole.PLANNER
  }
  if (/(code|coder|dev|impl|fix|debug|script|python|node|terminal|algo|compute|calc|编码|代码|开发|实现|调试|脚本|运行|计算|算法|程序)/.test(lower)) {
    return SubAgentAvatarRole.CODER
  }
  if (/(write|writer|draft|summary|summarize|report|doc|article|translate|polish|copy|撰写|写作|总结|报告|文档|润色|翻译|整理|起草)/.test(lower)) {
    return SubAgentAvatarRole.WRITER
  }
  if (/(explor|search|find|research|browse|crawl|fetch|read|retrieve|investigat|探索|搜索|检索|调研|查找|浏览|阅读|收集|资料)/.test(lower)) {
    return SubAgentAvatarRole.EXPLORER
  }
  return null
}

export function inferSubAgentAvatarRole(
  name: string,
  prompt: string,
  toolFunctionNames: string[],
  fallbackIndex: number
): SubAgentAvatarRole {
  const byName = matchRoleFromText(name)
  if (byName !== null) {
    return byName
  }
  if (toolFunctionNames.length > 0) {
    let coderScore = 0
    let explorerScore = 0
    let plannerScore = 0
    let writerScore = 0
    for (let i = 0; i < toolFunctionNames.length; i++) {
      const normalized = normalizeToolIconId(toolFunctionNames[i])
      if (normalized === 'python_sandbox' || normalized === 'workspace_terminal') {
        coderScore += 2
      } else if (normalized === 'web_search' || normalized === 'knowledge_search' ||
        normalized === 'builtin_browser' || normalized === 'pdf_toolkit' ||
        normalized === 'docx_toolkit' || normalized === 'xlsx_toolkit') {
        explorerScore += 2
      } else if (normalized === 'plan_mode') {
        plannerScore += 2
      } else if (normalized === 'canvas_document' || normalized === 'email_send') {
        writerScore += 2
      }
    }
    const maxScore = Math.max(coderScore, explorerScore, plannerScore, writerScore)
    if (maxScore > 0) {
      if (coderScore === maxScore) return SubAgentAvatarRole.CODER
      if (explorerScore === maxScore) return SubAgentAvatarRole.EXPLORER
      if (plannerScore === maxScore) return SubAgentAvatarRole.PLANNER
      if (writerScore === maxScore) return SubAgentAvatarRole.WRITER
    }
  }
  const byPrompt = matchRoleFromText(prompt.substring(0, 240))
  if (byPrompt !== null) {
    return byPrompt
  }
  const safeIndex = Math.max(0, fallbackIndex) % DEFAULT_ROLE_ROTATION.length
  return DEFAULT_ROLE_ROTATION[safeIndex]
}
