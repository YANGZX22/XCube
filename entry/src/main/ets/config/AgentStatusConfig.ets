import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { normalizeToolIconId } from '../utils/ToolIconUtils'

/**
 * 26-state Agent Status taxonomy matching the HarmonyOS SVG2 SMIL icon pack
 * (`resources/base/media/status_<key>[_active].svg` & `resources/dark/media/status_<key>[_active].svg`).
 */
export enum AgentStatusKey {
  // Reasoning (violet #7C5CFF)
  THINKING = 'thinking',
  PLANNING = 'planning',
  COMPACTING = 'compacting',

  // Looking things up (blue #3D7BFF)
  SEARCHING = 'searching',
  BROWSING = 'browsing',
  RETRIEVING = 'retrieving',
  SCANNING = 'scanning',
  PARSING = 'parsing',

  // Running tools (cyan #22C3F5)
  RUNNING = 'running',
  EXECUTING = 'executing',
  INVOKING = 'invoking',
  ROUTING = 'routing',
  DELEGATING = 'delegating',

  // Making things (pink #FF4F9A)
  DRAFTING = 'drafting',
  EDITING = 'editing',
  CHARTING = 'charting',
  MAILING = 'mailing',
  SCHEDULING = 'scheduling',

  // Waiting on you (amber #FFB23E)
  AWAITING = 'awaiting',
  APPROVAL = 'approval',

  // General (violet #7C5CFF)
  ACTIVITY = 'activity',

  // Outcomes
  DONE = 'done',
  ISSUES = 'issues',
  FAILED = 'failed',
  DECLINED = 'declined',
  STOPPED = 'stopped'
}

export enum AgentStatusFamily {
  THINK = 'think',
  FIND = 'find',
  ACT = 'act',
  MAKE = 'make',
  WAIT = 'wait',
  PULSE = 'pulse',
  END = 'end'
}

export function resolveAgentStatusFamily(status: AgentStatusKey): AgentStatusFamily {
  switch (status) {
    case AgentStatusKey.THINKING:
    case AgentStatusKey.PLANNING:
    case AgentStatusKey.COMPACTING:
      return AgentStatusFamily.THINK
    case AgentStatusKey.SEARCHING:
    case AgentStatusKey.BROWSING:
    case AgentStatusKey.RETRIEVING:
    case AgentStatusKey.SCANNING:
    case AgentStatusKey.PARSING:
      return AgentStatusFamily.FIND
    case AgentStatusKey.RUNNING:
    case AgentStatusKey.EXECUTING:
    case AgentStatusKey.INVOKING:
    case AgentStatusKey.ROUTING:
    case AgentStatusKey.DELEGATING:
      return AgentStatusFamily.ACT
    case AgentStatusKey.DRAFTING:
    case AgentStatusKey.EDITING:
    case AgentStatusKey.CHARTING:
    case AgentStatusKey.MAILING:
    case AgentStatusKey.SCHEDULING:
      return AgentStatusFamily.MAKE
    case AgentStatusKey.AWAITING:
    case AgentStatusKey.APPROVAL:
      return AgentStatusFamily.WAIT
    case AgentStatusKey.ACTIVITY:
      return AgentStatusFamily.PULSE
    case AgentStatusKey.DONE:
    case AgentStatusKey.ISSUES:
    case AgentStatusKey.FAILED:
    case AgentStatusKey.DECLINED:
    case AgentStatusKey.STOPPED:
    default:
      return AgentStatusFamily.END
  }
}

export function isAgentStatusOutcome(status: AgentStatusKey): boolean {
  return status === AgentStatusKey.DONE ||
    status === AgentStatusKey.ISSUES ||
    status === AgentStatusKey.FAILED ||
    status === AgentStatusKey.DECLINED ||
    status === AgentStatusKey.STOPPED
}

export function isAgentStatusWaiting(status: AgentStatusKey): boolean {
  return status === AgentStatusKey.AWAITING || status === AgentStatusKey.APPROVAL
}

export function resolveAgentStatusLabel(status: AgentStatusKey): string {
  switch (status) {
    case AgentStatusKey.THINKING:
      return pickLocalizedText('思考中', 'Thinking')
    case AgentStatusKey.PLANNING:
      return pickLocalizedText('规划中', 'Planning')
    case AgentStatusKey.COMPACTING:
      return pickLocalizedText('压缩中', 'Compacting')
    case AgentStatusKey.SEARCHING:
      return pickLocalizedText('搜索中', 'Searching')
    case AgentStatusKey.BROWSING:
      return pickLocalizedText('浏览中', 'Browsing')
    case AgentStatusKey.RETRIEVING:
      return pickLocalizedText('检索中', 'Retrieving')
    case AgentStatusKey.SCANNING:
      return pickLocalizedText('识图中', 'Scanning')
    case AgentStatusKey.PARSING:
      return pickLocalizedText('解析中', 'Parsing')
    case AgentStatusKey.RUNNING:
      return pickLocalizedText('执行中', 'Running')
    case AgentStatusKey.EXECUTING:
      return pickLocalizedText('运行中', 'Executing')
    case AgentStatusKey.INVOKING:
      return pickLocalizedText('调用中', 'Invoking')
    case AgentStatusKey.ROUTING:
      return pickLocalizedText('导航中', 'Routing')
    case AgentStatusKey.DELEGATING:
      return pickLocalizedText('协作中', 'Delegating')
    case AgentStatusKey.DRAFTING:
      return pickLocalizedText('撰写中', 'Drafting')
    case AgentStatusKey.EDITING:
      return pickLocalizedText('编辑中', 'Editing')
    case AgentStatusKey.CHARTING:
      return pickLocalizedText('绘图中', 'Charting')
    case AgentStatusKey.MAILING:
      return pickLocalizedText('邮件中', 'Mailing')
    case AgentStatusKey.SCHEDULING:
      return pickLocalizedText('日程中', 'Scheduling')
    case AgentStatusKey.AWAITING:
      return pickLocalizedText('等待回答', 'Awaiting')
    case AgentStatusKey.APPROVAL:
      return pickLocalizedText('等待确认', 'Approval')
    case AgentStatusKey.ACTIVITY:
      return pickLocalizedText('执行过程', 'Activity')
    case AgentStatusKey.DONE:
      return pickLocalizedText('已完成', 'Done')
    case AgentStatusKey.ISSUES:
      return pickLocalizedText('部分失败', 'Issues')
    case AgentStatusKey.FAILED:
      return pickLocalizedText('执行失败', 'Failed')
    case AgentStatusKey.DECLINED:
      return pickLocalizedText('已拒绝', 'Declined')
    case AgentStatusKey.STOPPED:
      return pickLocalizedText('已停止', 'Stopped')
    default:
      return pickLocalizedText('执行过程', 'Activity')
  }
}

/**
 * Returns a legible hex color for label text / shimmer matching the status's color family.
 * Returns empty string for neutral ink-only states (`declined`, `stopped`, `activity`).
 */
export function resolveAgentStatusAccentHex(status: AgentStatusKey, isDarkMode: boolean): string {
  switch (status) {
    case AgentStatusKey.THINKING:
    case AgentStatusKey.PLANNING:
    case AgentStatusKey.COMPACTING:
      return isDarkMode ? '#9B82FF' : '#6B4CE6'
    case AgentStatusKey.SEARCHING:
    case AgentStatusKey.BROWSING:
    case AgentStatusKey.RETRIEVING:
    case AgentStatusKey.SCANNING:
    case AgentStatusKey.PARSING:
      return isDarkMode ? '#60A5FA' : '#2563EB'
    case AgentStatusKey.RUNNING:
    case AgentStatusKey.EXECUTING:
    case AgentStatusKey.INVOKING:
    case AgentStatusKey.ROUTING:
    case AgentStatusKey.DELEGATING:
      return isDarkMode ? '#38BDF8' : '#0891B2'
    case AgentStatusKey.DRAFTING:
    case AgentStatusKey.EDITING:
    case AgentStatusKey.CHARTING:
    case AgentStatusKey.MAILING:
    case AgentStatusKey.SCHEDULING:
      return isDarkMode ? '#F472B6' : '#DB2777'
    case AgentStatusKey.AWAITING:
    case AgentStatusKey.APPROVAL:
    case AgentStatusKey.ISSUES:
      return isDarkMode ? '#FFB23E' : '#C97A10'
    case AgentStatusKey.DONE:
      return isDarkMode ? '#34D399' : '#15803D'
    case AgentStatusKey.FAILED:
      return isDarkMode ? '#F87171' : '#DC2626'
    case AgentStatusKey.ACTIVITY:
    case AgentStatusKey.DECLINED:
    case AgentStatusKey.STOPPED:
    default:
      return ''
  }
}

export function resolveExecutingStatusForToolId(toolId: string): AgentStatusKey {
  const normalized = normalizeToolIconId(toolId)
  switch (normalized) {
    case 'plan_mode':
      return AgentStatusKey.PLANNING
    case 'compact_context':
      return AgentStatusKey.COMPACTING
    case 'web_search':
      return AgentStatusKey.SEARCHING
    case 'builtin_browser':
      return AgentStatusKey.BROWSING
    case 'knowledge_search':
    case 'read_linked_conversation':
      return AgentStatusKey.RETRIEVING
    case 'vision_read_image':
      return AgentStatusKey.SCANNING
    case 'pdf_toolkit':
    case 'docx_toolkit':
    case 'xlsx_toolkit':
      return AgentStatusKey.PARSING
    case 'python_sandbox':
    case 'workspace_terminal':
      return AgentStatusKey.EXECUTING
    case 'use_skill':
      return AgentStatusKey.INVOKING
    case 'map_search_route':
    case 'open_map_route':
    case 'saved_places':
      return AgentStatusKey.ROUTING
    case 'sub_agent':
    case 'ditto_create_reminder':
      return AgentStatusKey.DELEGATING
    case 'canvas_document':
      return AgentStatusKey.DRAFTING
    case 'image_toolkit':
      return AgentStatusKey.EDITING
    case 'math_chart':
      return AgentStatusKey.CHARTING
    case 'email_read':
    case 'email_send':
      return AgentStatusKey.MAILING
    case 'read_schedule':
    case 'write_schedule':
      return AgentStatusKey.SCHEDULING
    case 'ask_user':
      return AgentStatusKey.AWAITING
    default:
      return AgentStatusKey.RUNNING
  }
}

export function resolveAgentStatusIconResource(status: AgentStatusKey, animated: boolean): Resource {
  switch (status) {
    case AgentStatusKey.THINKING:
      return animated ? $r('app.media.status_thinking_active') : $r('app.media.status_thinking')
    case AgentStatusKey.PLANNING:
      return animated ? $r('app.media.status_planning_active') : $r('app.media.status_planning')
    case AgentStatusKey.COMPACTING:
      return animated ? $r('app.media.status_compacting_active') : $r('app.media.status_compacting')
    case AgentStatusKey.SEARCHING:
      return animated ? $r('app.media.status_searching_active') : $r('app.media.status_searching')
    case AgentStatusKey.BROWSING:
      return animated ? $r('app.media.status_browsing_active') : $r('app.media.status_browsing')
    case AgentStatusKey.RETRIEVING:
      return animated ? $r('app.media.status_retrieving_active') : $r('app.media.status_retrieving')
    case AgentStatusKey.SCANNING:
      return animated ? $r('app.media.status_scanning_active') : $r('app.media.status_scanning')
    case AgentStatusKey.PARSING:
      return animated ? $r('app.media.status_parsing_active') : $r('app.media.status_parsing')
    case AgentStatusKey.RUNNING:
      return animated ? $r('app.media.status_running_active') : $r('app.media.status_running')
    case AgentStatusKey.EXECUTING:
      return animated ? $r('app.media.status_executing_active') : $r('app.media.status_executing')
    case AgentStatusKey.INVOKING:
      return animated ? $r('app.media.status_invoking_active') : $r('app.media.status_invoking')
    case AgentStatusKey.ROUTING:
      return animated ? $r('app.media.status_routing_active') : $r('app.media.status_routing')
    case AgentStatusKey.DELEGATING:
      return animated ? $r('app.media.status_delegating_active') : $r('app.media.status_delegating')
    case AgentStatusKey.DRAFTING:
      return animated ? $r('app.media.status_drafting_active') : $r('app.media.status_drafting')
    case AgentStatusKey.EDITING:
      return animated ? $r('app.media.status_editing_active') : $r('app.media.status_editing')
    case AgentStatusKey.CHARTING:
      return animated ? $r('app.media.status_charting_active') : $r('app.media.status_charting')
    case AgentStatusKey.MAILING:
      return animated ? $r('app.media.status_mailing_active') : $r('app.media.status_mailing')
    case AgentStatusKey.SCHEDULING:
      return animated ? $r('app.media.status_scheduling_active') : $r('app.media.status_scheduling')
    case AgentStatusKey.AWAITING:
      return animated ? $r('app.media.status_awaiting_active') : $r('app.media.status_awaiting')
    case AgentStatusKey.APPROVAL:
      return animated ? $r('app.media.status_approval_active') : $r('app.media.status_approval')
    case AgentStatusKey.ACTIVITY:
      return animated ? $r('app.media.status_activity_active') : $r('app.media.status_activity')
    case AgentStatusKey.DONE:
      return animated ? $r('app.media.status_done_active') : $r('app.media.status_done')
    case AgentStatusKey.ISSUES:
      return animated ? $r('app.media.status_issues_active') : $r('app.media.status_issues')
    case AgentStatusKey.FAILED:
      return animated ? $r('app.media.status_failed_active') : $r('app.media.status_failed')
    case AgentStatusKey.DECLINED:
      return animated ? $r('app.media.status_declined_active') : $r('app.media.status_declined')
    case AgentStatusKey.STOPPED:
      return animated ? $r('app.media.status_stopped_active') : $r('app.media.status_stopped')
    default:
      return animated ? $r('app.media.status_activity_active') : $r('app.media.status_activity')
  }
}

export function resolveAgentStatusCycleDurationMs(status: AgentStatusKey): number {
  switch (status) {
    case AgentStatusKey.THINKING:
      return 2400
    case AgentStatusKey.PLANNING:
      return 3000
    case AgentStatusKey.COMPACTING:
      return 2400
    case AgentStatusKey.SEARCHING:
      return 2400
    case AgentStatusKey.BROWSING:
      return 2400
    case AgentStatusKey.RETRIEVING:
      return 2400
    case AgentStatusKey.SCANNING:
      return 2800
    case AgentStatusKey.PARSING:
      return 2400
    case AgentStatusKey.RUNNING:
      return 2400
    case AgentStatusKey.EXECUTING:
      return 600
    case AgentStatusKey.INVOKING:
      return 2200
    case AgentStatusKey.ROUTING:
      return 3200
    case AgentStatusKey.DELEGATING:
      return 2800
    case AgentStatusKey.DRAFTING:
      return 2600
    case AgentStatusKey.EDITING:
      return 2600
    case AgentStatusKey.CHARTING:
      return 2600
    case AgentStatusKey.MAILING:
      return 2800
    case AgentStatusKey.SCHEDULING:
      return 2800
    case AgentStatusKey.AWAITING:
      return 3200
    case AgentStatusKey.APPROVAL:
      return 2400
    case AgentStatusKey.ACTIVITY:
      return 2400
    case AgentStatusKey.DONE:
      return 500
    case AgentStatusKey.ISSUES:
      return 820
    case AgentStatusKey.FAILED:
      return 840
    case AgentStatusKey.DECLINED:
      return 680
    case AgentStatusKey.STOPPED:
      return 480
    default:
      return 2400
  }
}
