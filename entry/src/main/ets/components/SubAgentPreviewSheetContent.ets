import { pasteboard } from '@kit.BasicServicesKit'
import { LengthMetrics, promptAction, uiMaterial } from '@kit.ArkUI'
import {
  AgentStatusKey,
  resolveAgentStatusAccentHex,
  resolveExecutingStatusForToolId
} from '../config/AgentStatusConfig'
import {
  inferSubAgentAvatarRole,
  resolveSubAgentAvatarAccentHex,
  resolveSubAgentAvatarRoleLabel,
  SubAgentAvatarRole,
  SubAgentAvatarState
} from '../config/SubAgentAvatarConfig'
import {
  getSubAgentService,
  SubAgentLiveState,
  SubAgentPreviewState,
  SubAgentToolEventState,
  SUB_AGENT_STATUS_CANCELLED,
  SUB_AGENT_STATUS_FAILED,
  SUB_AGENT_STATUS_IDLE,
  SUB_AGENT_STATUS_RUNNING,
  SUB_AGENT_TOOL_EVENT_ERROR,
  SUB_AGENT_TOOL_EVENT_RUNNING
} from '../services/SubAgentService'
import { getAppUiState } from '../state/AppUiState'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import {
  buildTimelineBarExpandTransition,
  buildTimelineBarTransition,
  getTimelineBarExpandAnimation
} from '../utils/TimelineBarTransitionUtils'
import {
  extractWorkspaceTerminalCommandHeadline,
  getLocalizedBuiltinToolName,
  getLocalizedPythonSandboxActionLabel,
  resolvePythonSandboxAction
} from '../utils/ToolDisplayTextUtils'
import { normalizeToolIconId } from '../utils/ToolIconUtils'
import {
  buildToolArgumentsPreview,
  buildToolResultPreview,
  ToolPayloadPreview,
  ToolPreviewEntry
} from '../utils/ToolPayloadSummaryUtils'
import { AgentStatusIcon } from './AgentStatusIcon'
import { ChatMarkdownRenderer } from './ChatMarkdownRenderer'
import { HDS_SHEET_CONTENT_TOP_PADDING, HdsSheetContainer } from './HdsSheetContainer'
import { ImmersiveButtonSurface } from './ImmersiveButtonSurface'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from './ImmersiveListSurface'
import { SubAgentAvatarIcon } from './SubAgentAvatarIcon'
import { ThinkingStatusIndicator } from './ThinkingStatusIndicator'

class ParsedSubAgentTerminalView {
  command: string = ''
  cwd: string = ''
  exitCode: number = 0
  hasResult: boolean = false
  isError: boolean = false
  stdout: string = ''
  stderr: string = ''
}

function isTerminalLikeFunction(functionName: string): boolean {
  const normalized = normalizeToolIconId(functionName)
  return normalized === 'python_sandbox' || normalized === 'workspace_terminal'
}

function formatDurationBadge(durationMs: number): string {
  if (durationMs <= 0) {
    return ''
  }
  if (durationMs < 1000) {
    return `${Math.round(durationMs)}ms`
  }
  const seconds = durationMs / 1000
  if (seconds < 60) {
    return `${seconds.toFixed(seconds < 10 ? 1 : 0)}s`
  }
  const minutes = Math.floor(seconds / 60)
  const remSeconds = Math.round(seconds % 60)
  return `${minutes}m ${remSeconds}s`
}

function parseSubAgentTerminalEvent(event: SubAgentToolEventState): ParsedSubAgentTerminalView {
  const data = new ParsedSubAgentTerminalView()
  const rawArgs = (event.rawArguments !== '' ? event.rawArguments : event.argsPreview).trim()
  if (rawArgs !== '') {
    try {
      const parsedArgs = JSON.parse(rawArgs) as Record<string, Object>
      if (typeof parsedArgs['command'] === 'string' && `${parsedArgs['command']}`.trim() !== '') {
        data.command = `${parsedArgs['command']}`.trim()
      } else if (typeof parsedArgs['code'] === 'string' && `${parsedArgs['code']}`.trim() !== '') {
        data.command = `${parsedArgs['code']}`.trim()
      } else if (typeof parsedArgs['action'] === 'string' && `${parsedArgs['action']}`.trim() !== '') {
        const act = `${parsedArgs['action']}`.trim()
        const path = typeof parsedArgs['path'] === 'string' ? `${parsedArgs['path']}`.trim() : ''
        data.command = path !== '' ? `${act} ${path}` : act
      }
      if (typeof parsedArgs['cwd'] === 'string' && `${parsedArgs['cwd']}`.trim() !== '') {
        data.cwd = `${parsedArgs['cwd']}`.trim()
      }
    } catch (_err) {
      data.command = extractWorkspaceTerminalCommandHeadline(rawArgs)
    }
  }

  const rawRes = (event.rawResult !== '' ? event.rawResult : event.resultPreview).trim()
  if (event.status !== SUB_AGENT_TOOL_EVENT_RUNNING && rawRes !== '') {
    data.hasResult = true
    data.isError = event.status === SUB_AGENT_TOOL_EVENT_ERROR
    try {
      const parsedRes = JSON.parse(rawRes) as Record<string, Object>
      if (typeof parsedRes['exitCode'] === 'number') {
        data.exitCode = parsedRes['exitCode'] as number
      } else {
        data.exitCode = (parsedRes['ok'] === false || data.isError) ? 1 : 0
      }
      if (typeof parsedRes['stdout'] === 'string') {
        data.stdout = `${parsedRes['stdout']}`.trimEnd()
      } else if (Array.isArray(parsedRes['stdout'] as Array<Object>)) {
        data.stdout = (parsedRes['stdout'] as string[]).join('\n').trimEnd()
      } else if (typeof parsedRes['content'] === 'string' && `${parsedRes['content']}`.trim() !== '') {
        data.stdout = `${parsedRes['content']}`.trimEnd()
      } else if (typeof parsedRes['message'] === 'string' && `${parsedRes['message']}`.trim() !== '') {
        data.stdout = `${parsedRes['message']}`.trimEnd()
      }
      if (typeof parsedRes['stderr'] === 'string' && `${parsedRes['stderr']}`.trim() !== '') {
        data.stderr = `${parsedRes['stderr']}`.trimEnd()
      } else if (typeof parsedRes['error'] === 'string' && `${parsedRes['error']}`.trim() !== '') {
        data.stderr = `${parsedRes['error']}`.trimEnd()
      }
    } catch (_err) {
      if (data.isError) {
        data.stderr = rawRes
        data.exitCode = 1
      } else {
        data.stdout = rawRes
      }
    }
  }
  return data
}

function resolveSubAgentAvatarState(agent: SubAgentLiveState): SubAgentAvatarState {
  if (agent.status === SUB_AGENT_STATUS_RUNNING) {
    return SubAgentAvatarState.WORKING
  }
  if (agent.status === SUB_AGENT_STATUS_FAILED) {
    return SubAgentAvatarState.FAILED
  }
  if (agent.status === SUB_AGENT_STATUS_CANCELLED) {
    return SubAgentAvatarState.IDLE
  }
  if (agent.status === SUB_AGENT_STATUS_IDLE) {
    return agent.rounds > 0 ? SubAgentAvatarState.DONE : SubAgentAvatarState.IDLE
  }
  return SubAgentAvatarState.DONE
}

function resolveSubAgentAvatarRoleForAgent(agent: SubAgentLiveState, index: number): SubAgentAvatarRole {
  const toolNames: string[] = []
  for (let i = 0; i < agent.toolEvents.length; i++) {
    toolNames.push(agent.toolEvents[i].functionName)
  }
  const promptText = agent.fullPrompt !== '' ? agent.fullPrompt : agent.promptPreview
  return inferSubAgentAvatarRole(agent.name, promptText, toolNames, index)
}

function resolveSubAgentLiveStatusKey(agent: SubAgentLiveState): AgentStatusKey {
  if (agent.status === SUB_AGENT_STATUS_RUNNING) {
    for (let i = agent.toolEvents.length - 1; i >= 0; i--) {
      if (agent.toolEvents[i].status === SUB_AGENT_TOOL_EVENT_RUNNING) {
        return resolveExecutingStatusForToolId(agent.toolEvents[i].functionName)
      }
    }
    if (agent.isStreamingReasoning) {
      return AgentStatusKey.THINKING
    }
    return AgentStatusKey.DELEGATING
  }
  if (agent.status === SUB_AGENT_STATUS_IDLE) {
    return AgentStatusKey.AWAITING
  }
  if (agent.status === SUB_AGENT_STATUS_FAILED) {
    return AgentStatusKey.FAILED
  }
  if (agent.status === SUB_AGENT_STATUS_CANCELLED) {
    return AgentStatusKey.STOPPED
  }
  return AgentStatusKey.DONE
}

function resolveSubAgentPhaseText(agent: SubAgentLiveState): string {
  if (agent.status === SUB_AGENT_STATUS_RUNNING) {
    for (let i = agent.toolEvents.length - 1; i >= 0; i--) {
      const ev = agent.toolEvents[i]
      if (ev.status === SUB_AGENT_TOOL_EVENT_RUNNING) {
        const toolName = getLocalizedBuiltinToolName(ev.functionName, ev.displayName)
        return pickLocalizedText(`正在执行 · ${toolName}`, `Running · ${toolName}`)
      }
    }
    if (agent.isStreamingReasoning) {
      return pickLocalizedText('思考中', 'Thinking')
    }
    if (agent.liveContent.trim() !== '') {
      return pickLocalizedText('输出中', 'Writing')
    }
    return pickLocalizedText('运行中', 'Running')
  }
  if (agent.status === SUB_AGENT_STATUS_IDLE) {
    return pickLocalizedText('已完成 · 可继续引导', 'Completed · Ready')
  }
  if (agent.status === SUB_AGENT_STATUS_FAILED) {
    return pickLocalizedText('执行失败', 'Failed')
  }
  if (agent.status === SUB_AGENT_STATUS_CANCELLED) {
    return pickLocalizedText('已取消', 'Cancelled')
  }
  return pickLocalizedText('已完成', 'Completed')
}

async function copyTextWithFeedback(text: string): Promise<void> {
  if (text.trim() === '') {
    return
  }
  try {
    const pasteboardData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)
    await pasteboard.getSystemPasteboard().setData(pasteboardData)
    promptAction.showToast({
      message: pickLocalizedText('已复制到剪贴板', 'Copied to clipboard'),
      duration: 1400
    })
  } catch (error) {
    console.warn('SubAgentPreviewSheet', `Copy failed: ${JSON.stringify(error)}`)
  }
}

@ComponentV2
struct SubAgentToolEventItem {
  @Require @Param event: SubAgentToolEventState
  @Param index: number = 0
  @Param playIntroAnimation: boolean = false
  @Param expandAllToken: number = 0
  @Param expandAllTarget: boolean = false
  @Local private isExpanded: boolean = false
  @Local private showRawArgs: boolean = false
  @Local private showRawResult: boolean = false
  @Local private hasObservedRunning: boolean = false

  aboutToAppear(): void {
    this.hasObservedRunning = this.event.status === SUB_AGENT_TOOL_EVENT_RUNNING
  }

  @Monitor('event.status')
  onEventStatusChange(): void {
    if (this.event.status === SUB_AGENT_TOOL_EVENT_RUNNING) {
      this.hasObservedRunning = true
    }
  }

  @Monitor('expandAllToken')
  onExpandAllChange(): void {
    if (this.expandAllToken <= 0 || this.isExpanded === this.expandAllTarget) {
      return
    }
    this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
      this.isExpanded = this.expandAllTarget
    })
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isRunning(): boolean {
    return this.event.status === SUB_AGENT_TOOL_EVENT_RUNNING
  }

  private get isError(): boolean {
    return this.event.status === SUB_AGENT_TOOL_EVENT_ERROR
  }

  private get isTerminalTool(): boolean {
    return isTerminalLikeFunction(this.event.functionName)
  }

  private get toolStatusKey(): AgentStatusKey {
    if (this.isError) {
      return AgentStatusKey.FAILED
    }
    return resolveExecutingStatusForToolId(this.event.functionName)
  }

  private get toolDisplayTitle(): string {
    const localized = getLocalizedBuiltinToolName(this.event.functionName, this.event.displayName)
    return localized !== '' ? localized : this.event.functionName
  }

  private get rawArgsSource(): string {
    return this.event.rawArguments !== '' ? this.event.rawArguments : this.event.argsPreview
  }

  private get rawResultSource(): string {
    return this.event.rawResult !== '' ? this.event.rawResult : this.event.resultPreview
  }

  private get collapsedSubtitle(): string {
    if (this.isTerminalTool) {
      const headline = extractWorkspaceTerminalCommandHeadline(this.rawArgsSource, this.rawResultSource)
      if (headline !== '') {
        return `$ ${headline}`
      }
      const action = resolvePythonSandboxAction(this.rawArgsSource, this.rawResultSource)
      const label = getLocalizedPythonSandboxActionLabel(action)
      if (label !== '') {
        return label
      }
    }
    const argsPreview = buildToolArgumentsPreview(this.rawArgsSource, 2, 300)
    if (argsPreview.summary !== '' && argsPreview.summary !== pickLocalizedText('无参数', 'No arguments')) {
      return argsPreview.summary
    }
    if (!this.isRunning && this.rawResultSource.trim() !== '') {
      return buildToolResultPreview(this.rawResultSource, 2, 300).summary
    }
    return ''
  }

  @Computed
  private get parsedTerminal(): ParsedSubAgentTerminalView {
    return parseSubAgentTerminalEvent(this.event)
  }

  private get collapsedErrorLine(): string {
    if (!this.isError) {
      return ''
    }
    if (this.isTerminalTool) {
      if (this.parsedTerminal.stderr !== '') {
        return this.parsedTerminal.stderr.split('\n')[0]
      }
    }
    const res = buildToolResultPreview(this.rawResultSource, 1, 240)
    return res.summary
  }

  private get accentHex(): string {
    const familyHex = resolveAgentStatusAccentHex(this.toolStatusKey, this.isDarkMode)
    return familyHex !== '' ? familyHex : this.themePrimary
  }

  private toggleExpanded(): void {
    this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
      this.isExpanded = !this.isExpanded
    })
  }

  @Builder
  private KeyValueRows(entries: ToolPreviewEntry[]) {
    Column({ space: 5 }) {
      ForEach(entries, (entry: ToolPreviewEntry, idx: number) => {
        Row({ space: 8 }) {
          Text(entry.label)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_tertiary'))
            .constraintSize({ minWidth: 52, maxWidth: 108 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(entry.value)
            .fontSize(11.5)
            .lineHeight(17)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
            .maxLines(4)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }, (entry: ToolPreviewEntry, idx: number) => `${this.index}_kv_${idx}_${entry.label}`)
    }
    .width('100%')
  }

  @Builder
  private ExpandedTerminalBody() {
    Column({ space: 8 }) {
      if (this.parsedTerminal.command !== '') {
        Column({ space: 4 }) {
          Row() {
            Text(pickLocalizedText('执行命令', 'Command'))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_tertiary'))
            if (this.parsedTerminal.cwd !== '') {
              Text(this.parsedTerminal.cwd)
                .fontSize(10.5)
                .fontFamily('monospace')
                .fontColor($r('app.color.text_tertiary'))
                .margin({ left: 8 })
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            } else {
              Blank().layoutWeight(1)
            }
            Text(pickLocalizedText('复制', 'Copy'))
              .fontSize(11)
              .fontColor(this.themePrimary)
              .onClick(() => {
                copyTextWithFeedback(this.parsedTerminal.command)
              })
          }
          .width('100%')

          Text(`$ ${this.parsedTerminal.command}`)
            .width('100%')
            .fontFamily('monospace')
            .fontSize(11.5)
            .lineHeight(17)
            .fontColor($r('app.color.text_primary'))
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .borderRadius(8)
            .backgroundColor(this.isDarkMode ? 'rgba(255,255,255,0.05)' : 'rgba(15,23,42,0.045)')
        }
        .width('100%')
      }

      if (this.isRunning) {
        ThinkingStatusIndicator({
          isActive: true,
          statusKey: AgentStatusKey.EXECUTING,
          label: pickLocalizedText('正在执行终端命令...', 'Running terminal command...'),
          fullWidth: true
        })
      } else if (this.parsedTerminal.hasResult) {
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Text(pickLocalizedText('输出', 'Output'))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_tertiary'))

            Text(`exit ${this.parsedTerminal.exitCode}`)
              .fontSize(10)
              .fontFamily('monospace')
              .fontWeight(FontWeight.Medium)
              .fontColor(this.parsedTerminal.exitCode === 0
                ? $r('app.color.status_success')
                : $r('app.color.status_error'))
              .padding({ left: 6, right: 6, top: 1, bottom: 1 })
              .borderRadius(6)
              .backgroundColor(this.parsedTerminal.exitCode === 0
                ? (this.isDarkMode ? 'rgba(52,211,153,0.14)' : 'rgba(21,128,61,0.10)')
                : (this.isDarkMode ? 'rgba(248,113,113,0.15)' : 'rgba(220,38,38,0.10)'))

            Blank().layoutWeight(1)

            Text(this.showRawResult
              ? pickLocalizedText('视图', 'Formatted')
              : pickLocalizedText('原始', 'Raw'))
              .fontSize(11)
              .fontColor(this.themePrimary)
              .onClick(() => {
                this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
                  this.showRawResult = !this.showRawResult
                })
              })
          }
          .width('100%')

          if (this.showRawResult) {
            Text(buildToolResultPreview(this.rawResultSource, 3, 2400).rawPreview)
              .width('100%')
              .fontFamily('monospace')
              .fontSize(11)
              .lineHeight(16)
              .fontColor($r('app.color.text_secondary'))
              .padding(8)
              .borderRadius(8)
              .backgroundColor(this.isDarkMode ? 'rgba(255,255,255,0.04)' : 'rgba(15,23,42,0.035)')
          } else {
            if (this.parsedTerminal.stdout !== '') {
              Text(this.parsedTerminal.stdout.length > 1600
                ? `${this.parsedTerminal.stdout.substring(0, 1600)}…`
                : this.parsedTerminal.stdout)
                .width('100%')
                .fontFamily('monospace')
                .fontSize(11.5)
                .lineHeight(17)
                .fontColor($r('app.color.text_secondary'))
                .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                .borderRadius(8)
                .backgroundColor(this.isDarkMode ? 'rgba(255,255,255,0.04)' : 'rgba(15,23,42,0.035)')
            }
            if (this.parsedTerminal.stderr !== '') {
              Text(this.parsedTerminal.stderr.length > 1200
                ? `${this.parsedTerminal.stderr.substring(0, 1200)}…`
                : this.parsedTerminal.stderr)
                .width('100%')
                .fontFamily('monospace')
                .fontSize(11.5)
                .lineHeight(17)
                .fontColor($r('app.color.status_error'))
                .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                .borderRadius(8)
                .backgroundColor(this.isDarkMode ? 'rgba(248,113,113,0.12)' : 'rgba(220,38,38,0.07)')
            }
            if (this.parsedTerminal.stdout === '' && this.parsedTerminal.stderr === '') {
              Text(pickLocalizedText('命令已执行，无标准输出', 'Command completed with no output'))
                .fontSize(11.5)
                .fontColor($r('app.color.text_tertiary'))
            }
          }
        }
        .width('100%')
      }
    }
    .width('100%')
  }

  @Builder
  private ExpandedGenericBody() {
    Column({ space: 8 }) {
      // 调用参数
      if (this.rawArgsSource.trim() !== '' && this.rawArgsSource.trim() !== '{}') {
        Column({ space: 5 }) {
          Row() {
            Text(pickLocalizedText('调用参数', 'Arguments'))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_tertiary'))
            Blank().layoutWeight(1)
            Text(this.showRawArgs
              ? pickLocalizedText('摘要', 'Summary')
              : pickLocalizedText('原始', 'Raw'))
              .fontSize(11)
              .fontColor(this.themePrimary)
              .onClick(() => {
                this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
                  this.showRawArgs = !this.showRawArgs
                })
              })
          }
          .width('100%')

          if (this.showRawArgs) {
            Text(buildToolArgumentsPreview(this.rawArgsSource, 5, 1600).rawPreview)
              .width('100%')
              .fontFamily('monospace')
              .fontSize(11)
              .lineHeight(16)
              .fontColor($r('app.color.text_secondary'))
              .padding(8)
              .borderRadius(8)
              .backgroundColor(this.isDarkMode ? 'rgba(255,255,255,0.04)' : 'rgba(15,23,42,0.035)')
          } else {
            this.GenericPayloadContent(buildToolArgumentsPreview(this.rawArgsSource, 5, 1600), false)
          }
        }
        .width('100%')
      }

      // 返回结果
      if (this.isRunning) {
        ThinkingStatusIndicator({
          isActive: true,
          statusKey: this.toolStatusKey,
          label: pickLocalizedText('正在等待工具返回...', 'Waiting for tool result...'),
          fullWidth: true
        })
      } else if (this.rawResultSource.trim() !== '') {
        Column({ space: 5 }) {
          Row({ space: 10 }) {
            Text(pickLocalizedText('返回结果', 'Result'))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.isError ? $r('app.color.status_error') : $r('app.color.text_tertiary'))
            Blank().layoutWeight(1)
            Text(pickLocalizedText('复制', 'Copy'))
              .fontSize(11)
              .fontColor(this.themePrimary)
              .onClick(() => {
                copyTextWithFeedback(this.rawResultSource)
              })
            Text(this.showRawResult
              ? pickLocalizedText('摘要', 'Summary')
              : pickLocalizedText('原始', 'Raw'))
              .fontSize(11)
              .fontColor(this.themePrimary)
              .onClick(() => {
                this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
                  this.showRawResult = !this.showRawResult
                })
              })
          }
          .width('100%')

          if (this.showRawResult) {
            Text(buildToolResultPreview(this.rawResultSource, 5, 2200).rawPreview)
              .width('100%')
              .fontFamily('monospace')
              .fontSize(11)
              .lineHeight(16)
              .fontColor(this.isError ? $r('app.color.status_error') : $r('app.color.text_secondary'))
              .padding(8)
              .borderRadius(8)
              .backgroundColor(this.isError
                ? (this.isDarkMode ? 'rgba(248,113,113,0.12)' : 'rgba(220,38,38,0.06)')
                : (this.isDarkMode ? 'rgba(255,255,255,0.04)' : 'rgba(15,23,42,0.035)'))
          } else {
            this.GenericPayloadContent(buildToolResultPreview(this.rawResultSource, 5, 2200), this.isError)
          }
        }
        .width('100%')
      }
    }
    .width('100%')
  }

  @Builder
  private GenericPayloadContent(preview: ToolPayloadPreview, isErrorTone: boolean) {
    Column({ space: 6 }) {
      if (preview.entries.length > 0) {
        this.KeyValueRows(preview.entries)
      } else {
        Text(preview.summary)
          .width('100%')
          .fontSize(11.5)
          .lineHeight(17)
          .fontColor(isErrorTone ? $r('app.color.status_error') : $r('app.color.text_secondary'))
      }
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .borderRadius(8)
    .backgroundColor(isErrorTone
      ? (this.isDarkMode ? 'rgba(248,113,113,0.12)' : 'rgba(220,38,38,0.06)')
      : (this.isDarkMode ? 'rgba(255,255,255,0.04)' : 'rgba(15,23,42,0.035)'))
  }

  build() {
    Column() {
      // 可点击的摘要行
      Row({ space: 8 }) {
        Column() {
          AgentStatusIcon({
            status: this.toolStatusKey,
            animated: this.isRunning,
            playOutcomeAnimation: this.hasObservedRunning && this.isError,
            playOnceOnAppear: (this.playIntroAnimation || this.hasObservedRunning) && !this.isRunning,
            iconSize: 16
          })
        }
        .margin({ top: 1 })
        .flexShrink(0)

        Column({ space: 3 }) {
          Row({ space: 6 }) {
            Text(this.toolDisplayTitle)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.isRunning ? this.accentHex : $r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)

            if (this.isRunning) {
              Text(pickLocalizedText('执行中', 'Running'))
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.accentHex)
                .padding({ left: 6, right: 6, top: 1.5, bottom: 1.5 })
                .borderRadius(6)
                .backgroundColor(withColorAlpha(this.accentHex, this.isDarkMode ? '24' : '16'))
            } else if (this.isError) {
              Text(pickLocalizedText('失败', 'Failed'))
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.status_error'))
                .padding({ left: 6, right: 6, top: 1.5, bottom: 1.5 })
                .borderRadius(6)
                .backgroundColor(this.isDarkMode ? 'rgba(248,113,113,0.16)' : 'rgba(220,38,38,0.10)')
            } else if (formatDurationBadge(this.event.durationMs) !== '') {
              Text(formatDurationBadge(this.event.durationMs))
                .fontSize(10.5)
                .fontFamily('monospace')
                .fontColor($r('app.color.text_tertiary'))
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (this.collapsedSubtitle !== '') {
            Text(this.collapsedSubtitle)
              .fontFamily(this.isTerminalTool ? 'monospace' : 'HarmonyOS Sans')
              .fontSize(this.isTerminalTool ? 11.5 : 12)
              .lineHeight(16)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }

          if (!this.isExpanded && this.collapsedErrorLine !== '') {
            Text(this.collapsedErrorLine)
              .fontSize(11.5)
              .lineHeight(16)
              .fontColor($r('app.color.status_error'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(12)
          .fontColor([$r('app.color.text_tertiary')])
          .rotate({ angle: this.isExpanded ? 180 : 0 })
          .animation(getTimelineBarExpandAnimation())
          .margin({ top: 3 })
          .flexShrink(0)
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .alignItems(VerticalAlign.Top)
      .onClick(() => {
        this.toggleExpanded()
      })

      if (this.isExpanded) {
        Column() {
          if (this.isTerminalTool) {
            this.ExpandedTerminalBody()
          } else {
            this.ExpandedGenericBody()
          }
        }
        .width('100%')
        .padding({ left: 12, right: 12, bottom: 12 })
        .transition(buildTimelineBarExpandTransition())
      }
    }
    .width('100%')
    .transition(buildTimelineBarTransition())
  }
}

// 子智能体实时预览面板：展示最近一批子智能体的并行状态、结构化工具调用时间线、思考过程与 Markdown 回答。
@ComponentV2
export struct SubAgentPreviewSheetContent {
  @Event onClose: () => void = (): void => {}
  @Local private previewState: SubAgentPreviewState = getSubAgentService().getPreviewState()
  @Local private selectedAgentKey: string = ''
  @Local private expandedPromptAgentKeys: string[] = []
  @Local private expandedReasoningAgentKeys: string[] = []
  @Local private toolExpandAllToken: number = 0
  @Local private toolExpandAllTarget: boolean = false
  @Local private copiedAnswerKey: string = ''
  @Local private hasObservedActive: boolean = false
  private copyResetTimer: number = -1

  aboutToAppear(): void {
    this.previewState = getSubAgentService().getPreviewState()
    this.hasObservedActive = this.previewState.active || this.hasAnyRunningAgent()
    if (this.previewState.agents.length > 0 && this.selectedAgentKey === '') {
      this.selectedAgentKey = this.getAgentKey(this.previewState.agents[0], 0)
    }
  }

  aboutToDisappear(): void {
    if (this.copyResetTimer !== -1) {
      clearTimeout(this.copyResetTimer)
      this.copyResetTimer = -1
    }
  }

  @Monitor('previewState.active')
  onPreviewActiveChange(): void {
    if (this.previewState.active) {
      this.hasObservedActive = true
    }
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get dividerColor(): string {
    return this.isDarkMode ? 'rgba(255,255,255,0.08)' : 'rgba(15,23,42,0.07)'
  }

  private getChipMaterial(selected: boolean): uiMaterial.Material | undefined {
    return createAppImmersiveMaterial({
      materialColor: selected
        ? withColorAlpha(this.themePrimary, this.isDarkMode ? '2C' : '18')
        : Color.Transparent,
      applyShadow: false,
      interactive: true,
      lightEffect: { color: undefined }
    })
  }

  private getActionButtonMaterial(): uiMaterial.Material | undefined {
    return createAppImmersiveMaterial({
      materialColor: Color.Transparent,
      applyShadow: false,
      interactive: true,
      lightEffect: { color: undefined }
    })
  }

  private getAgentKey(agent: SubAgentLiveState, index: number): string {
    return agent.agentId !== '' ? agent.agentId : `${index}_${agent.name}`
  }

  private resolveSelectedAgent(): SubAgentLiveState | null {
    const agents = this.previewState.agents
    if (agents.length === 0) {
      return null
    }
    for (let i = 0; i < agents.length; i++) {
      if (this.getAgentKey(agents[i], i) === this.selectedAgentKey) {
        return agents[i]
      }
    }
    return agents[0]
  }

  private resolveSelectedAgentKey(): string {
    const agents = this.previewState.agents
    if (agents.length === 0) {
      return ''
    }
    for (let i = 0; i < agents.length; i++) {
      const k = this.getAgentKey(agents[i], i)
      if (k === this.selectedAgentKey) {
        return k
      }
    }
    return this.getAgentKey(agents[0], 0)
  }

  private selectAgent(key: string): void {
    if (this.resolveSelectedAgentKey() === key) {
      return
    }
    this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, () => {
      this.selectedAgentKey = key
      this.toolExpandAllTarget = false
    })
  }

  private hasAnyRunningAgent(): boolean {
    const agents = this.previewState.agents
    for (let i = 0; i < agents.length; i++) {
      if (agents[i].status === SUB_AGENT_STATUS_RUNNING) {
        return true
      }
    }
    return false
  }

  private getRunningAgentCount(): number {
    let count = 0
    const agents = this.previewState.agents
    for (let i = 0; i < agents.length; i++) {
      if (agents[i].status === SUB_AGENT_STATUS_RUNNING) {
        count++
      }
    }
    return count
  }

  private getTotalToolCallCount(): number {
    let total = 0
    const agents = this.previewState.agents
    for (let i = 0; i < agents.length; i++) {
      total += agents[i].toolEvents.length
    }
    return total
  }

  private getBatchStatusKey(): AgentStatusKey {
    const agents = this.previewState.agents
    if (agents.length === 0) {
      return AgentStatusKey.DELEGATING
    }
    let running = 0
    let failed = 0
    let cancelled = 0
    for (let i = 0; i < agents.length; i++) {
      const s = agents[i].status
      if (s === SUB_AGENT_STATUS_RUNNING) running++
      else if (s === SUB_AGENT_STATUS_FAILED) failed++
      else if (s === SUB_AGENT_STATUS_CANCELLED) cancelled++
    }
    if (running > 0) {
      return AgentStatusKey.DELEGATING
    }
    if (failed === agents.length) {
      return AgentStatusKey.FAILED
    }
    if (failed > 0) {
      return AgentStatusKey.ISSUES
    }
    if (cancelled === agents.length) {
      return AgentStatusKey.STOPPED
    }
    return AgentStatusKey.DONE
  }

  private getBatchSummaryTitle(): string {
    const total = this.previewState.agents.length
    const running = this.getRunningAgentCount()
    if (running > 0) {
      return pickLocalizedText(
        `${running} / ${total} 个子智能体运行中`,
        `${running} of ${total} sub-agents running`
      )
    }
    const statusKey = this.getBatchStatusKey()
    if (statusKey === AgentStatusKey.FAILED) {
      return pickLocalizedText(`${total} 个子智能体执行失败`, `${total} sub-agent(s) failed`)
    }
    if (statusKey === AgentStatusKey.ISSUES) {
      return pickLocalizedText(`${total} 个子智能体部分失败`, `${total} sub-agents finished with issues`)
    }
    if (statusKey === AgentStatusKey.STOPPED) {
      return pickLocalizedText(`${total} 个子智能体已取消`, `${total} sub-agent(s) cancelled`)
    }
    return pickLocalizedText(`${total} 个子智能体已完成`, `${total} sub-agent(s) completed`)
  }

  private resolveSelectedAgentIndex(): number {
    const agents = this.previewState.agents
    for (let i = 0; i < agents.length; i++) {
      if (this.getAgentKey(agents[i], i) === this.selectedAgentKey) {
        return i
      }
    }
    return 0
  }

  private getAgentAccentHex(agent: SubAgentLiveState, index: number): string {
    const role = resolveSubAgentAvatarRoleForAgent(agent, index)
    const state = resolveSubAgentAvatarState(agent)
    return resolveSubAgentAvatarAccentHex(role, state, this.isDarkMode)
  }

  private getAgentElapsedText(agent: SubAgentLiveState): string {
    if (agent.startedAtMs <= 0 || agent.finishedAtMs <= agent.startedAtMs) {
      return ''
    }
    return formatDurationBadge(agent.finishedAtMs - agent.startedAtMs)
  }

  private isPromptExpanded(agentKey: string): boolean {
    return this.expandedPromptAgentKeys.includes(agentKey)
  }

  private togglePromptExpanded(agentKey: string): void {
    this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
      if (this.expandedPromptAgentKeys.includes(agentKey)) {
        this.expandedPromptAgentKeys = this.expandedPromptAgentKeys.filter((k: string): boolean => k !== agentKey)
      } else {
        this.expandedPromptAgentKeys = this.expandedPromptAgentKeys.concat([agentKey])
      }
    })
  }

  private isReasoningExpanded(agentKey: string, agent: SubAgentLiveState): boolean {
    if (this.expandedReasoningAgentKeys.includes(agentKey)) {
      return true
    }
    return agent.isStreamingReasoning
  }

  private toggleReasoningExpanded(agentKey: string): void {
    this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
      if (this.expandedReasoningAgentKeys.includes(agentKey)) {
        this.expandedReasoningAgentKeys = this.expandedReasoningAgentKeys.filter((k: string): boolean => k !== agentKey)
      } else {
        this.expandedReasoningAgentKeys = this.expandedReasoningAgentKeys.concat([agentKey])
      }
    })
  }

  private toggleExpandAllTools(): void {
    this.toolExpandAllTarget = !this.toolExpandAllTarget
    this.toolExpandAllToken += 1
  }

  private copyAgentAnswer(agentKey: string, text: string): void {
    copyTextWithFeedback(text)
    this.copiedAnswerKey = agentKey
    if (this.copyResetTimer !== -1) {
      clearTimeout(this.copyResetTimer)
    }
    this.copyResetTimer = setTimeout(() => {
      this.copyResetTimer = -1
      this.copiedAnswerKey = ''
    }, 1500)
  }

  private getRunningToolCount(agent: SubAgentLiveState): number {
    let count = 0
    for (let i = 0; i < agent.toolEvents.length; i++) {
      if (agent.toolEvents[i].status === SUB_AGENT_TOOL_EVENT_RUNNING) {
        count++
      }
    }
    return count
  }

  private getErrorToolCount(agent: SubAgentLiveState): number {
    let count = 0
    for (let i = 0; i < agent.toolEvents.length; i++) {
      if (agent.toolEvents[i].status === SUB_AGENT_TOOL_EVENT_ERROR) {
        count++
      }
    }
    return count
  }

  @Builder
  private MetricPill(label: string, accent: boolean = false) {
    Text(label)
      .fontSize(11)
      .fontWeight(accent ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(accent ? this.themePrimary : $r('app.color.text_secondary'))
      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
      .borderRadius(8)
      .backgroundColor(accent
        ? withColorAlpha(this.themePrimary, this.isDarkMode ? '24' : '14')
        : (this.isDarkMode ? 'rgba(255,255,255,0.06)' : 'rgba(15,23,42,0.045)'))
  }

  @Builder
  private BatchSummaryBar() {
    Row({ space: 8 }) {
      AgentStatusIcon({
        status: this.getBatchStatusKey(),
        animated: this.hasAnyRunningAgent(),
        playOutcomeAnimation: this.hasObservedActive && !this.hasAnyRunningAgent(),
        iconSize: 16
      })

      Text(this.getBatchSummaryTitle())
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)

      Text(pickLocalizedText(
        `${this.getTotalToolCallCount()} 次工具`,
        `${this.getTotalToolCallCount()} tools`
      ))
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .borderRadius(12)
    .backgroundColor(this.isDarkMode ? 'rgba(255,255,255,0.045)' : 'rgba(15,23,42,0.035)')
  }

  @Builder
  private AgentSwitcherRow() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.previewState.agents, (agent: SubAgentLiveState, index: number) => {
          this.AgentSwitcherChip(agent, index, this.getAgentKey(agent, index))
        }, (agent: SubAgentLiveState, index: number) => this.getAgentKey(agent, index))
      }
      .padding({ top: 2, bottom: 2 })
    }
    .width('100%')
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
  }

  @Builder
  private AgentSwitcherChip(agent: SubAgentLiveState, index: number, key: string) {
    ImmersiveButtonSurface({
      materialFactory: () => this.getChipMaterial(this.resolveSelectedAgentKey() === key),
      cornerRadius: 19
    }) {
      Row({ space: 6 }) {
        SubAgentAvatarIcon({
          role: resolveSubAgentAvatarRoleForAgent(agent, index),
          state: resolveSubAgentAvatarState(agent),
          animated: agent.status === SUB_AGENT_STATUS_RUNNING,
          playOutcomeAnimation: this.hasObservedActive && agent.status !== SUB_AGENT_STATUS_RUNNING,
          iconSize: 24
        })

        Text(agent.name)
          .fontSize(12.5)
          .fontWeight(this.resolveSelectedAgentKey() === key ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.resolveSelectedAgentKey() === key
            ? this.themePrimary
            : $r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 140 })

        if (agent.toolEvents.length > 0) {
          Text(`${agent.toolEvents.length}`)
            .fontSize(10.5)
            .fontFamily('monospace')
            .fontColor(this.resolveSelectedAgentKey() === key
              ? this.themePrimary
              : $r('app.color.text_tertiary'))
            .padding({ left: 5, right: 5, top: 1, bottom: 1 })
            .borderRadius(7)
            .backgroundColor(this.resolveSelectedAgentKey() === key
              ? withColorAlpha(this.themePrimary, this.isDarkMode ? '2A' : '1A')
              : (this.isDarkMode ? 'rgba(255,255,255,0.07)' : 'rgba(15,23,42,0.06)'))
        }
      }
      .height(38)
      .padding({ left: 8, right: 11 })
      .borderRadius(19)
      .border({
        width: this.resolveSelectedAgentKey() === key ? 1 : 0.5,
        color: this.resolveSelectedAgentKey() === key
          ? withColorAlpha(this.themePrimary, this.isDarkMode ? '88' : '66')
          : this.dividerColor
      })
      .animation({ duration: 180, curve: Curve.EaseOut })
      .onClick(() => {
        this.selectAgent(key)
      })
    }
  }

  @Builder
  private SelectedAgentDetail(agent: SubAgentLiveState, agentIndex: number, agentKey: string) {
    Column({ space: 12 }) {
      // 1. 子智能体身份、角色动画头像与任务目标卡
      ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
        Column({ space: 10 }) {
          Row({ space: 12 }) {
            SubAgentAvatarIcon({
              role: resolveSubAgentAvatarRoleForAgent(agent, agentIndex),
              state: resolveSubAgentAvatarState(agent),
              animated: agent.status === SUB_AGENT_STATUS_RUNNING,
              playOutcomeAnimation: this.hasObservedActive && agent.status !== SUB_AGENT_STATUS_RUNNING,
              iconSize: 40
            })

            Column({ space: 3 }) {
              Row({ space: 8 }) {
                Text(agent.name)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_primary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)

                Text(resolveSubAgentPhaseText(agent))
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.getAgentAccentHex(agent, agentIndex))
                  .padding({ left: 8, right: 8, top: 2.5, bottom: 2.5 })
                  .borderRadius(10)
                  .backgroundColor(withColorAlpha(this.getAgentAccentHex(agent, agentIndex), this.isDarkMode ? '26' : '16'))
                  .animation({ duration: 200, curve: Curve.EaseOut })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
                this.MetricPill(
                  resolveSubAgentAvatarRoleLabel(resolveSubAgentAvatarRoleForAgent(agent, agentIndex)),
                  true
                )
                this.MetricPill(pickLocalizedText(`对话 ${agent.conversationTurns} 轮`, `Turn ${agent.conversationTurns}`))
                this.MetricPill(pickLocalizedText(`模型 ${agent.rounds} 轮`, `${agent.rounds} rounds`))
                this.MetricPill(
                  pickLocalizedText(`工具 ${agent.toolEvents.length} 次`, `${agent.toolEvents.length} tools`)
                )
                if (this.getAgentElapsedText(agent) !== '') {
                  this.MetricPill(this.getAgentElapsedText(agent))
                }
              }
              .width('100%')
              .margin({ top: 2 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (agent.fullPrompt !== '' || agent.promptPreview !== '') {
            Column({ space: 4 }) {
              Row() {
                Text(pickLocalizedText('任务目标', 'Assigned Task'))
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_tertiary'))
                Blank().layoutWeight(1)
                if ((agent.fullPrompt !== '' ? agent.fullPrompt : agent.promptPreview).length > 80) {
                  Row({ space: 2 }) {
                    Text(this.isPromptExpanded(agentKey)
                      ? pickLocalizedText('收起', 'Less')
                      : pickLocalizedText('展开', 'More'))
                      .fontSize(11)
                      .fontColor(this.themePrimary)
                    SymbolGlyph($r('sys.symbol.chevron_down'))
                      .fontSize(11)
                      .fontColor([this.themePrimary])
                      .rotate({ angle: this.isPromptExpanded(agentKey) ? 180 : 0 })
                      .animation(getTimelineBarExpandAnimation())
                  }
                }
              }
              .width('100%')

              Text(this.isPromptExpanded(agentKey) && agent.fullPrompt !== ''
                ? agent.fullPrompt
                : (agent.promptPreview !== '' ? agent.promptPreview : agent.fullPrompt))
                .fontSize(12.5)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
                .maxLines(this.isPromptExpanded(agentKey) ? 999 : 2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .borderRadius(10)
            .backgroundColor(this.isDarkMode ? 'rgba(255,255,255,0.04)' : 'rgba(15,23,42,0.035)')
            .onClick(() => {
              this.togglePromptExpanded(agentKey)
            })
          }
        }
        .width('100%')
        .padding(14)
      }

      // 2. 工具调用区（结构化可展开，带 26 态图标动画与耗时）
      if (agent.toolEvents.length > 0) {
        Column({ space: 6 }) {
          Row({ space: 6 }) {
            Text(pickLocalizedText(
              `工具调用 · ${agent.toolEvents.length}`,
              `Tool Calls · ${agent.toolEvents.length}`
            ))
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))

            if (this.getRunningToolCount(agent) > 0) {
              Text(pickLocalizedText(
                `${this.getRunningToolCount(agent)} 执行中`,
                `${this.getRunningToolCount(agent)} active`
              ))
                .fontSize(11)
                .fontColor(this.themePrimary)
            } else if (this.getErrorToolCount(agent) > 0) {
              Text(pickLocalizedText(
                `${this.getErrorToolCount(agent)} 失败`,
                `${this.getErrorToolCount(agent)} failed`
              ))
                .fontSize(11)
                .fontColor($r('app.color.status_error'))
            }

            Blank().layoutWeight(1)

            if (agent.toolEvents.length > 1) {
              Text(this.toolExpandAllTarget
                ? pickLocalizedText('全部收起', 'Collapse all')
                : pickLocalizedText('全部展开', 'Expand all'))
                .fontSize(11.5)
                .fontColor(this.themePrimary)
                .onClick(() => {
                  this.toggleExpandAllTools()
                })
            }
          }
          .width('100%')
          .padding({ left: 4, right: 4 })

          ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
            Column() {
              ForEach(agent.toolEvents, (event: SubAgentToolEventState, eventIndex: number) => {
                Column() {
                  if (eventIndex > 0) {
                    Row()
                      .width('100%')
                      .height(0.5)
                      .padding({ left: 12, right: 12 })
                      .backgroundColor(this.dividerColor)
                  }
                  SubAgentToolEventItem({
                    event: event,
                    index: eventIndex,
                    playIntroAnimation: this.hasObservedActive,
                    expandAllToken: this.toolExpandAllToken,
                    expandAllTarget: this.toolExpandAllTarget
                  })
                }
                .width('100%')
              }, (event: SubAgentToolEventState, eventIndex: number) =>
                event.callId !== '' ? event.callId : `${agentKey}_ev_${eventIndex}`)
            }
            .width('100%')
          }
        }
        .width('100%')
      }

      // 3. 思考过程区（如有思考内容或正在思考）
      if (agent.isStreamingReasoning || agent.liveReasoning.trim() !== '') {
        ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
          Column() {
            Row() {
              ThinkingStatusIndicator({
                isActive: agent.isStreamingReasoning,
                showReasoningMotion: true,
                statusKey: AgentStatusKey.THINKING,
                label: agent.isStreamingReasoning
                  ? pickLocalizedText('正在思考', 'Thinking')
                  : pickLocalizedText('思考过程', 'Thought process')
              })
              Blank().layoutWeight(1)
              Row({ space: 2 }) {
                Text(this.isReasoningExpanded(agentKey, agent)
                  ? pickLocalizedText('收起', 'Collapse')
                  : pickLocalizedText('展开', 'Expand'))
                  .fontSize(11)
                  .fontColor($r('app.color.text_tertiary'))
                SymbolGlyph($r('sys.symbol.chevron_down'))
                  .fontSize(12)
                  .fontColor([$r('app.color.text_tertiary')])
                  .rotate({ angle: this.isReasoningExpanded(agentKey, agent) ? 180 : 0 })
                  .animation(getTimelineBarExpandAnimation())
              }
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
            .onClick(() => {
              this.toggleReasoningExpanded(agentKey)
            })

            if (this.isReasoningExpanded(agentKey, agent) && agent.liveReasoning.trim() !== '') {
              Column() {
                Row()
                  .width('100%')
                  .height(0.5)
                  .backgroundColor(this.dividerColor)
                  .margin({ bottom: 8 })
                Text(agent.liveReasoning.trim())
                  .width('100%')
                  .fontSize(12.5)
                  .lineHeight(19)
                  .fontColor($r('app.color.text_secondary'))
              }
              .width('100%')
              .padding({ left: 12, right: 12, bottom: 12 })
              .transition(buildTimelineBarExpandTransition())
            }
          }
          .width('100%')
        }
      }

      // 4. 错误提示卡（失败时清晰呈现原因）
      if (agent.errorMessage !== '') {
        Row({ space: 8 }) {
          AgentStatusIcon({
            status: AgentStatusKey.FAILED,
            animated: false,
            playOnceOnAppear: this.hasObservedActive,
            iconSize: 16
          })
          Text(agent.errorMessage)
            .fontSize(12.5)
            .lineHeight(18)
            .fontColor($r('app.color.status_error'))
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .borderRadius(12)
        .backgroundColor(this.isDarkMode ? 'rgba(248,113,113,0.14)' : 'rgba(220,38,38,0.08)')
        .alignItems(VerticalAlign.Top)
      }

      // 5. 子智能体回答区（完整 Markdown 排版，自然舒展无嵌套滚动）
      Column({ space: 6 }) {
        Row({ space: 8 }) {
          Text(agent.status === SUB_AGENT_STATUS_RUNNING
            ? pickLocalizedText('实时回答', 'Live Response')
            : pickLocalizedText('子智能体回答', 'Sub-agent Response'))
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))

          Blank().layoutWeight(1)

          if (agent.liveContent.trim() !== '') {
            ImmersiveButtonSurface({
              materialFactory: () => this.getActionButtonMaterial(),
              cornerRadius: 12
            }) {
              Row({ space: 4 }) {
                SymbolGlyph(this.copiedAnswerKey === agentKey
                  ? $r('sys.symbol.checkmark_square_on_square_fill')
                  : $r('sys.symbol.plus_square_on_square'))
                  .fontSize(12)
                  .fontColor([this.copiedAnswerKey === agentKey
                    ? $r('app.color.status_success')
                    : $r('app.color.text_secondary')])
                Text(this.copiedAnswerKey === agentKey
                  ? pickLocalizedText('已复制', 'Copied')
                  : pickLocalizedText('复制回答', 'Copy'))
                  .fontSize(11)
                  .fontColor(this.copiedAnswerKey === agentKey
                    ? $r('app.color.status_success')
                    : $r('app.color.text_secondary'))
              }
              .padding({ left: 9, right: 9, top: 4, bottom: 4 })
              .borderRadius(12)
              .onClick(() => {
                this.copyAgentAnswer(agentKey, agent.liveContent)
              })
            }
          }
        }
        .width('100%')
        .padding({ left: 4, right: 4 })

        ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
          Column({ space: 8 }) {
            if (agent.liveContent.trim() !== '') {
              ChatMarkdownRenderer({
                useRichBlockMaterial: false,
                content: agent.liveContent.trim(),
                isInputEnded: agent.status !== SUB_AGENT_STATUS_RUNNING,
                incrementalAnalysis: agent.status === SUB_AGENT_STATUS_RUNNING,
                chatFontSize: 14,
                compact: false,
                latexFontSize: 14,
                themeRenderKey: `subagent|${agentKey}|${this.isDarkMode ? 'd' : 'l'}|${this.themePrimary}`,
                onCopyText: (text: string): void => {
                  copyTextWithFeedback(text)
                },
                onCopyCode: (code: string): void => {
                  copyTextWithFeedback(code)
                }
              })
                .width('100%')
            } else if (agent.status === SUB_AGENT_STATUS_RUNNING) {
              Row() {
                ThinkingStatusIndicator({
                  isActive: true,
                  statusKey: resolveSubAgentLiveStatusKey(agent),
                  label: resolveSubAgentPhaseText(agent),
                  detailText: pickLocalizedText('等待回答输出...', 'Waiting for response...'),
                  fullWidth: true
                })
              }
              .width('100%')
              .padding({ top: 6, bottom: 6 })
            } else {
              Text(agent.status === SUB_AGENT_STATUS_CANCELLED
                ? pickLocalizedText('任务已取消，无输出内容', 'Task cancelled with no output')
                : pickLocalizedText('子智能体本轮未输出正文内容', 'No response text returned'))
                .fontSize(12.5)
                .fontColor($r('app.color.text_tertiary'))
                .padding({ top: 6, bottom: 6 })
            }
          }
          .width('100%')
          .padding(14)
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
    }
    .width('100%')
    .transition(TransitionEffect.OPACITY.animation({ duration: 180 }))
  }

  build() {
    HdsSheetContainer({
      title: pickLocalizedText('子智能体协作', 'Sub-agent Activity'),
      fillHeight: true,
      overlayTitleBar: true,
      onBack: (): void => {
        this.onClose()
      }
    }) {
      if (this.previewState.agents.length === 0) {
        Column({ space: 12 }) {
          Row({ space: 8 }) {
            SubAgentAvatarIcon({ role: SubAgentAvatarRole.EXPLORER, state: SubAgentAvatarState.IDLE, iconSize: 28 })
            SubAgentAvatarIcon({ role: SubAgentAvatarRole.PLANNER, state: SubAgentAvatarState.IDLE, iconSize: 28 })
            SubAgentAvatarIcon({ role: SubAgentAvatarRole.CODER, state: SubAgentAvatarState.IDLE, iconSize: 28 })
            SubAgentAvatarIcon({ role: SubAgentAvatarRole.REVIEWER, state: SubAgentAvatarState.IDLE, iconSize: 28 })
            SubAgentAvatarIcon({ role: SubAgentAvatarRole.WRITER, state: SubAgentAvatarState.IDLE, iconSize: 28 })
          }
          .justifyContent(FlexAlign.Center)

          Text(this.previewState.hasEverRun
            ? pickLocalizedText('子智能体运行记录已失效', 'Sub-agent activity is no longer available')
            : pickLocalizedText('当前还没有运行过子智能体', 'No sub-agents have run yet'))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))

          Text(pickLocalizedText(
            '模型派出子智能体后，这里会实时展示每个子智能体的工具调用、思考过程与完整回答',
            'Once sub-agents are dispatched, their live tool calls, reasoning, and responses will appear here.'
          ))
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_tertiary'))
            .textAlign(TextAlign.Center)
            .padding({ left: 32, right: 32 })
        }
        .width('100%')
        .height('100%')
        .padding({ top: HDS_SHEET_CONTENT_TOP_PADDING })
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column({ space: 12 }) {
            if (this.previewState.agents.length > 1) {
              this.BatchSummaryBar()
              this.AgentSwitcherRow()
            }

            ForEach([this.resolveSelectedAgentKey()], (activeKey: string) => {
              if (this.resolveSelectedAgent() !== null) {
                this.SelectedAgentDetail(
                  this.resolveSelectedAgent() as SubAgentLiveState,
                  this.resolveSelectedAgentIndex(),
                  activeKey
                )
              }
            }, (activeKey: string) => activeKey)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: HDS_SHEET_CONTENT_TOP_PADDING, bottom: 28 })
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Auto)
        .align(Alignment.Top)
      }
    }
  }
}
