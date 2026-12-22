import { ToolCall, ToolResult } from '../models/ChatModels'
import { BROWSER_INSPECTION_ACTIONS, BUILTIN_BROWSER_TOOL_ID, parseBrowserRequest } from '../services/BuiltinBrowserPolicy'
import { getAppUiState } from '../state/AppUiState'
import { buildToolArgumentsPreview, buildToolResultPreview, ToolPayloadPreview } from '../utils/ToolPayloadSummaryUtils'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { AgentStatusIcon } from './AgentStatusIcon'
import { AgentStatusTrailingMotion } from './AgentStatusMotionEffects'
import {
  AgentStatusKey,
  resolveAgentStatusAccentHex,
  resolveExecutingStatusForToolId
} from '../config/AgentStatusConfig'
import { VisualEffectsMode } from '../models/ThemeColors'
import { MANUSCRIPT_COMPACT_BAR_HEIGHT } from '../utils/ManuscriptVisualUtils'
import {
  extractWorkspaceTerminalCommandHeadline,
  getLocalizedBuiltinToolName,
  getLocalizedPythonSandboxActionLabel,
  resolvePythonSandboxAction,
  getLocalizedToolSourceLabel,
  isBuiltinToolSourceLabel
} from '../utils/ToolDisplayTextUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import {
  buildTimelineBarExpandTransition,
  getTimelineBarExpandAnimation
} from '../utils/TimelineBarTransitionUtils'
import { normalizeToolIconId } from '../utils/ToolIconUtils'
import { DittoAvatar } from './ditto/DittoAvatar'
import { DittoMood } from '../models/DittoModels'

// 同一工具的单次调用（调用 + 对应结果），多次调用合并进同一张卡片
export class ToolCallCardEntry {
  toolCall: ToolCall = new ToolCall()
  toolResult: ToolResult | null = null

  constructor(toolCall: ToolCall, toolResult: ToolResult | null) {
    this.toolCall = toolCall
    this.toolResult = toolResult
  }
}

class ParsedTerminalEntryViewData {
  command: string = ''
  collapsedCommand: string = ''
  commandHasMore: boolean = false
  commandLineCount: number = 1
  cwd: string = '/workspace'
  exitCode: number = 0
  hasResult: boolean = false
  isError: boolean = false
  stdout: string = ''
  stderr: string = ''
  warnings: string[] = []
  changeSummaryText: string = ''
  durationMs: number = 0
}

function parseTerminalEntryViewData(entry: ToolCallCardEntry): ParsedTerminalEntryViewData {
  const data = new ParsedTerminalEntryViewData()
  const rawArgs = entry.toolCall.arguments.trim()
  if (rawArgs !== '') {
    try {
      const parsedArgs = JSON.parse(rawArgs) as Record<string, Object>
      if (typeof parsedArgs['command'] === 'string' && `${parsedArgs['command']}`.trim() !== '') {
        data.command = `${parsedArgs['command']}`.trim()
      } else if (parsedArgs['request_full_access'] === true || `${parsedArgs['request_full_access'] ?? ''}` === 'true') {
        const reason = typeof parsedArgs['reason'] === 'string' ? `${parsedArgs['reason']}`.trim() : ''
        data.command = reason !== '' ? `request-network-access # ${reason}` : 'request-network-access'
      } else if (typeof parsedArgs['action'] === 'string' && `${parsedArgs['action']}`.trim() !== '') {
        const act = `${parsedArgs['action']}`.trim()
        const path = typeof parsedArgs['path'] === 'string' ? `${parsedArgs['path']}`.trim() : ''
        data.command = path !== '' ? `${act} ${path}` : act
      } else if (typeof parsedArgs['code'] === 'string' && `${parsedArgs['code']}`.trim() !== '') {
        data.command = `python3 - << 'PY'\n${`${parsedArgs['code']}`.trim()}\nPY`
      }
      if (typeof parsedArgs['cwd'] === 'string' && `${parsedArgs['cwd']}`.trim() !== '') {
        const c = `${parsedArgs['cwd']}`.trim()
        data.cwd = c.startsWith('/') ? c : `/workspace/${c}`
      }
    } catch (_err) {
      data.command = extractWorkspaceTerminalCommandHeadline(rawArgs)
    }
  }

  if (entry.toolResult !== null) {
    data.hasResult = true
    data.isError = entry.toolResult.isError
    const rawRes = entry.toolResult.content.trim()
    try {
      const parsedRes = JSON.parse(rawRes) as Record<string, Object>
      if (data.command === '' && typeof parsedRes['command'] === 'string') {
        data.command = `${parsedRes['command']}`.trim()
      }
      if (typeof parsedRes['cwd'] === 'string' && `${parsedRes['cwd']}`.trim() !== '') {
        data.cwd = `${parsedRes['cwd']}`.trim()
      }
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
      if (Array.isArray(parsedRes['warnings'] as Array<Object>)) {
        const w = parsedRes['warnings'] as string[]
        for (let i = 0; i < w.length; i++) {
          if (typeof w[i] === 'string' && w[i].trim() !== '') {
            data.warnings.push(w[i].trim())
          }
        }
      }
      if (typeof parsedRes['changeSummaryText'] === 'string') {
        data.changeSummaryText = `${parsedRes['changeSummaryText']}`.trim()
      }
      if (typeof parsedRes['durationMs'] === 'number') {
        data.durationMs = parsedRes['durationMs'] as number
      }
      if (data.exitCode !== 0) {
        data.isError = true
      }
    } catch (_err) {
      data.stdout = rawRes
      data.exitCode = data.isError ? 1 : 0
    }
  }

  if (data.command === '') {
    data.command = pickLocalizedText('准备命令...', 'Preparing command...')
  }
  const cmdLines = data.command.replace(/\r\n/g, '\n').split('\n')
  data.commandLineCount = cmdLines.length
  if (cmdLines.length > 6) {
    data.collapsedCommand = `${cmdLines.slice(0, 5).join('\n')}\n... (${cmdLines.length - 5} lines)`
    data.commandHasMore = true
  } else {
    data.collapsedCommand = data.command
    data.commandHasMore = false
  }
  return data
}

// 获取工具显示名称
function getToolDisplayName(toolCall: ToolCall): string | Resource {
  const raw = toolCall.functionName as string | null | undefined
  const fallback = toolCall.displayName.trim() !== '' ? toolCall.displayName : (raw ?? '')
  const lookupId = raw !== undefined && raw !== null && raw.trim() !== '' ? raw : toolCall.toolId
  if (lookupId.trim() === '') {
    return pickLocalizedText('未知工具', 'Unknown Tool')
  }
  if (normalizeToolIconId(lookupId) === 'web_search') {
    return $r('app.string.web_search')
  }
  return getLocalizedBuiltinToolName(lookupId, fallback)
}

// 工具调用卡片组件（同一工具的多次调用合并为一张卡片，标题居中显示 x N）
@ComponentV2
export struct ToolCallCard {
  @Param entries: ToolCallCardEntry[] = []
  @Param isExecuting: boolean = false
  // 合并进条目块时由外层统一提供边框、材质与投影，卡片自身只出内容
  @Param embedded: boolean = false
  @Param playIntroAnimation: boolean = false
  // 子智能体卡片点击“实时预览”时触发（由宿主打开 bindSheet）
  @Event onSubAgentPreview: () => void = (): void => {}
  // 工作区终端卡片点击“终端”时触发（由宿主打开工作区终端面板）
  @Event onWorkspaceTerminalOpen: () => void = (): void => {}
  @Local isExpanded: boolean = false
  @Local rawArgumentIndices: number[] = []
  @Local rawResultIndices: number[] = []
  @Local private hasObservedExecuting: boolean = false

  aboutToAppear(): void {
    this.hasObservedExecuting = this.isExecuting
  }

  @Monitor('isExecuting')
  onExecutingStateChange(): void {
    if (this.isExecuting) {
      this.hasObservedExecuting = true
    }
  }
  // 主题颜色
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }
  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }
  private get themeAiBubble(): string {
    return getAppUiState().themeAiBubble
  }
  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private getTimelineRailColor(): string {
    return withColorAlpha(this.themePrimary, this.isDarkMode ? '88' : '55')
  }

  private getPrimaryCall(): ToolCall {
    return this.entries.length > 0 ? this.entries[0].toolCall : new ToolCall()
  }

  private isPythonSandboxCard(): boolean {
    return this.getToolIconId().trim().toLowerCase().replace(/[\s\-]+/g, '_') === 'python_sandbox'
  }

  private isDittoReminderCard(): boolean {
    return normalizeToolIconId(this.getToolIconId()) === 'ditto_create_reminder'
  }

  private getPythonEntryAction(entry: ToolCallCardEntry): string {
    return resolvePythonSandboxAction(
      entry.toolCall.arguments,
      entry.toolResult !== null ? entry.toolResult.content : ''
    )
  }

  private getPythonOperationLabel(): string {
    if (!this.isPythonSandboxCard()) {
      return ''
    }
    let targetEntry: ToolCallCardEntry | null = null
    if (this.isExecuting) {
      for (let i = this.entries.length - 1; i >= 0; i--) {
        if (this.entries[i].toolResult === null) {
          targetEntry = this.entries[i]
          break
        }
      }
    }
    if (targetEntry === null && this.entries.length > 0) {
      targetEntry = this.entries[this.entries.length - 1]
    }
    if (targetEntry !== null) {
      const headline = extractWorkspaceTerminalCommandHeadline(
        targetEntry.toolCall.arguments,
        targetEntry.toolResult !== null ? targetEntry.toolResult.content : ''
      )
      if (headline !== '') {
        return `$ ${headline}`
      }
    }
    const actions: string[] = []
    for (let i = 0; i < this.entries.length; i++) {
      const action = this.getPythonEntryAction(this.entries[i])
      if (action !== '' && !actions.includes(action)) {
        actions.push(action)
      }
    }
    const labels: string[] = []
    for (let i = 0; i < actions.length; i++) {
      const label = getLocalizedPythonSandboxActionLabel(actions[i])
      if (label !== '') {
        labels.push(label)
      }
    }
    return labels.join(' / ')
  }

  private getToolHeaderText(): string | Resource {
    if (this.isPythonSandboxCard()) {
      return getLocalizedBuiltinToolName('python_sandbox')
    }
    return getToolDisplayName(this.getPrimaryCall())
  }

  private isPythonOperationMonospace(label: string): boolean {
    return label.startsWith('$ ')
  }

  private shouldShowSourceLabel(): boolean {
    const label = this.getPrimaryCall().sourceLabel.trim()
    if (label === '') {
      return false
    }
    return !isBuiltinToolSourceLabel(label)
  }

  private hasAnyResult(): boolean {
    for (let i = 0; i < this.entries.length; i++) {
      if (this.entries[i].toolResult !== null) {
        return true
      }
    }
    return false
  }

  private isAwaitingApproval(): boolean {
    const pendingId = getAppUiState().pendingToolApprovalCallId
    if (pendingId === '') {
      return false
    }
    for (let i = 0; i < this.entries.length; i++) {
      if (this.entries[i].toolCall.id === pendingId) {
        return true
      }
    }
    return false
  }

  // 图标按工具身份解析：函数名优先，缺失时回落到工具 ID
  private getToolIconId(): string {
    const primaryCall = this.getPrimaryCall()
    const raw = primaryCall.functionName as string | null | undefined
    if (raw !== undefined && raw !== null && raw.trim() !== '') {
      return raw
    }
    return primaryCall.toolId
  }

  // 栏前状态图标：审批中 / 执行中显示对应动态状态图标；失败/部分失败/已拒绝显示结果图标；成功态保留该工具的静态状态图标
  private resolveLeadingStatusKey(): AgentStatusKey {
    if (this.isAwaitingApproval()) {
      return AgentStatusKey.APPROVAL
    }
    if (this.isExecuting) {
      return resolveExecutingStatusForToolId(this.getToolIconId())
    }
    if (this.hasAnyResult()) {
      if (this.hasUserRejectedResult()) {
        return AgentStatusKey.DECLINED
      }
      if (this.hasMixedResultStatus()) {
        return AgentStatusKey.ISSUES
      }
      if (this.haveAllResolvedResultsFailed()) {
        return AgentStatusKey.FAILED
      }
    }
    return resolveExecutingStatusForToolId(this.getToolIconId())
  }

  private isLeadingStatusAnimated(): boolean {
    return this.isAwaitingApproval() || this.isExecuting
  }

  private shouldPlayLeadingOutcomeAnimation(): boolean {
    return this.hasObservedExecuting && !this.isExecuting && !this.isAwaitingApproval()
  }

  private getActiveStatusAccentHex(): string {
    if (this.isManuscriptMode) {
      return this.themePrimary
    }
    const familyHex = resolveAgentStatusAccentHex(this.resolveLeadingStatusKey(), this.isDarkMode)
    return familyHex !== '' ? familyHex : this.themePrimary
  }

  private getHeaderTextColor(): ResourceColor {
    if (this.isAwaitingApproval() || this.isExecuting) {
      return this.getActiveStatusAccentHex()
    }
    return this.isManuscriptMode ? this.themePrimary : $r('app.color.text_secondary')
  }

  build() {
    Column() {
      // 标题栏
      Row() {
          // 左侧信息区只使用扣除右侧操作后的剩余宽度，避免长名称挤出操作按钮。
          Flex({ direction: FlexDirection.Row, alignItems: ItemAlign.Center }) {
            // 栏前动态状态图标：Ditto 提醒使用与 AgentStatusIcon 同尺寸的 Ditto 主人公头像，其余工具使用原生动态状态图标
            if (this.isDittoReminderCard() && !this.isAwaitingApproval() &&
              !this.hasUserRejectedResult() && !this.haveAllResolvedResultsFailed() && !this.hasMixedResultStatus()) {
              Stack({ alignContent: Alignment.Center }) {
                DittoAvatar({
                  avatarSize: 16,
                  mood: this.isExecuting ? DittoMood.HAPPY : DittoMood.AWAKE,
                  circle: true,
                  animateOnAppear: true,
                  blink: false,
                  busy: this.isExecuting
                })
              }
              .width(16)
              .height(16)
              .flexShrink(0)
            } else {
              AgentStatusIcon({
                status: this.resolveLeadingStatusKey(),
                animated: this.isLeadingStatusAnimated(),
                playOutcomeAnimation: this.shouldPlayLeadingOutcomeAnimation(),
                playOnceOnAppear: this.playIntroAnimation && !this.isLeadingStatusAnimated(),
                iconSize: 16
              })
            }

            // 工具名称与工作区终端等宽命令内容
            if (this.isPythonSandboxCard() && this.getPythonOperationLabel() !== '') {
              Text(`${getLocalizedBuiltinToolName('python_sandbox')} · `)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.getHeaderTextColor())
                .maxLines(1)
                .flexShrink(0)
                .margin({ left: 6 })

              Text(this.getPythonOperationLabel())
                .fontFamily(this.isPythonOperationMonospace(this.getPythonOperationLabel()) ? 'monospace' : '')
                .fontSize(this.isPythonOperationMonospace(this.getPythonOperationLabel()) ? 12 : 13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.getHeaderTextColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.MARQUEE })
                .marqueeOptions({
                  start: true,
                  step: 3,
                  loop: -1,
                  fromStart: true,
                  delay: 1200,
                  fadeout: true
                })
                .flexShrink(1)
            } else {
              Text(this.getToolHeaderText())
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.getHeaderTextColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.MARQUEE })
                .marqueeOptions({
                  start: true,
                  step: 3,
                  loop: -1,
                  fromStart: true,
                  delay: 1200,
                  fadeout: true
                })
                .flexShrink(1)
                .margin({ left: 6 })
            }

            // 执行中按工具所属家族展示尾部动效（波浪跳跃点 / 依次点亮 / 步进计数 / 粉红闪烁光标）
            if (this.isExecuting && !this.isAwaitingApproval()) {
              AgentStatusTrailingMotion({
                statusKey: this.resolveLeadingStatusKey(),
                active: true,
                tint: this.getActiveStatusAccentHex(),
                fontSize: 13
              })
            }

            if (this.shouldShowSourceLabel()) {
              Text(getLocalizedToolSourceLabel(this.getPrimaryCall().sourceLabel))
                .fontSize(10)
                .fontColor($r('app.color.text_tertiary'))
                .flexShrink(0)
                .margin({ left: 6 })
            }

          // 子智能体卡片：实时预览入口（bindSheet 由宿主 MessageBubble 承载）
          if (this.isSubAgentCard()) {
            Row({ space: 3 }) {
              Row()
                .width(1)
                .height(10)
                .backgroundColor(getAppUiState().themePrimaryLight)
                .margin({ right: 3 })

              Text(pickLocalizedText('预览', 'Preview'))
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.themePrimary)

              SymbolGlyph($r('sys.symbol.arrow_up_left_and_arrow_down_right'))
                .fontSize(10)
                .fontColor([this.themePrimary])
            }
              .flexShrink(0)
              .margin({ left: 8 })
              .onClick(() => {
                this.onSubAgentPreview()
              })
          }

          // 工作区终端卡片：一键进入工作区终端面板
          if (this.isPythonSandboxCard()) {
            Row({ space: 3 }) {
              Row()
                .width(1)
                .height(10)
                .backgroundColor(getAppUiState().themePrimaryLight)
                .margin({ right: 3 })

              Text(pickLocalizedText('终端', 'Terminal'))
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.themePrimary)

              SymbolGlyph($r('sys.symbol.arrow_up_left_and_arrow_down_right'))
                .fontSize(10)
                .fontColor([this.themePrimary])
            }
              .flexShrink(0)
              .margin({ left: 8 })
              .onClick(() => {
                this.onWorkspaceTerminalOpen()
              })
          }
        }
        .layoutWeight(1)
        .height('100%')
        .clip(true)

        // 多次调用合并显示：固定在详情按钮左侧。
        if (this.entries.length > 1) {
          Text(`× ${this.entries.length}`)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themePrimary)
            .textAlign(TextAlign.Center)
            .padding({ left: 7, right: 7, top: 1, bottom: 1 })
            .borderRadius(this.isManuscriptMode ? 0 : 9)
            .backgroundColor(this.isManuscriptMode ? Color.Transparent : this.themePrimaryLight)
            .border({ width: 0, color: this.themePrimary })
            .margin({ left: 8 })
        }

        // 右侧操作区按内容宽度占位，箭头始终贴右对齐，尽量把空间留给工具名称。
        if (this.hasAnyResult()) {
          Row() {
            Text(this.isExpanded ? $r('app.string.common_collapse') : $r('app.string.common_details'))
              .fontSize(11)
              .fontColor(this.isManuscriptMode ? this.themePrimary : $r('app.color.text_tertiary'))

            SymbolGlyph($r('sys.symbol.chevron_down'))
              .fontSize(12)
              .fontColor([this.isManuscriptMode ? this.themePrimary : $r('app.color.text_tertiary')])
              .rotate({ angle: this.isExpanded ? 180 : 0 })
              .animation(getTimelineBarExpandAnimation())
              .margin({ left: 2 })
          }
          .justifyContent(FlexAlign.End)
          .margin({ left: 8 })
          .onClick(() => {
            this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
              if (this.isExpanded) {
                this.rawArgumentIndices = []
                this.rawResultIndices = []
              }
              this.isExpanded = !this.isExpanded
            })
          })
        }
      }
      .width('100%')
      .height(this.isManuscriptMode ? MANUSCRIPT_COMPACT_BAR_HEIGHT : 36)
      .padding({ left: this.isManuscriptMode ? 0 : 10, right: this.isManuscriptMode ? 0 : 10 })

      // 展开的详情内容：所有调用合并在同一个展开面板里
      if (this.isExpanded && this.hasAnyResult()) {
        Column({ space: 8 }) {
          ForEach(this.entries, (entry: ToolCallCardEntry, index: number) => {
            if (this.isPythonSandboxCard()) {
              this.TerminalEntryDetail(entry, index)
            } else {
              this.EntryDetail(entry, index)
            }
          }, (entry: ToolCallCardEntry, index: number) => entry.toolCall.id + '_' + index.toString())
        }
        .width('100%')
        .padding({ left: this.isManuscriptMode ? 0 : 10, right: this.isManuscriptMode ? 0 : 10, bottom: 8 })
        .transition(buildTimelineBarExpandTransition())
      }
    }
    .width('100%')
    .backgroundColor(Color.Transparent)
    .borderRadius(this.embedded || this.isManuscriptMode ? 0 : 12)
    .border({
      width: this.embedded || !this.isManuscriptMode ? 0 : { top: 1, bottom: 1 },
      color: getAppUiState().themeDivider
    })
    .clip(false)
    .backdropBlur(this.embedded || this.isManuscriptMode ? 0 : 24)
    .shadow({
      radius: this.embedded || this.isManuscriptMode ? 0 : 12,
      color: this.embedded || this.isManuscriptMode ? Color.Transparent :
        (this.isDarkMode ? 'rgba(0, 0, 0, 0.32)' : 'rgba(15, 23, 42, 0.14)'),
      offsetX: 0,
      offsetY: 3
    })
  }

  @Builder
  TerminalEntryDetail(entry: ToolCallCardEntry, index: number) {
    this.TerminalEntryDetailView(parseTerminalEntryViewData(entry), index)
  }

  @Builder
  private TerminalEntryDetailView(view: ParsedTerminalEntryViewData, index: number) {
    Column({ space: 6 }) {
      Column({ space: 6 }) {
        // 顶部状态栏：工作目录 + 退出码与耗时
        Row({ space: 6 }) {
          if (this.entries.length > 1) {
            Text(`#${index + 1}`)
              .fontFamily('monospace')
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.themePrimary)
          }

          Text(view.cwd)
            .fontFamily('monospace')
            .fontSize(10.5)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          if (view.durationMs > 0) {
            Text(view.durationMs >= 1000 ? `${(view.durationMs / 1000).toFixed(1)}s` : `${view.durationMs}ms`)
              .fontFamily('monospace')
              .fontSize(10)
              .fontColor($r('app.color.text_tertiary'))
          }

          if (view.hasResult) {
            Text(view.exitCode === 0 ? 'Exit 0' : `Exit ${view.exitCode}`)
              .fontFamily('monospace')
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(view.exitCode === 0
                ? (this.isDarkMode ? '#4ADE80' : '#15803D')
                : (this.isDarkMode ? '#F87171' : '#B91C1C'))
              .padding({ left: 6, right: 6, top: 1.5, bottom: 1.5 })
              .borderRadius(5)
              .backgroundColor(view.exitCode === 0
                ? (this.isDarkMode ? 'rgba(74, 222, 128, 0.16)' : 'rgba(21, 128, 61, 0.10)')
                : (this.isDarkMode ? 'rgba(248, 113, 113, 0.16)' : 'rgba(185, 28, 28, 0.10)'))
          } else {
            Text(pickLocalizedText('运行中...', 'Running...'))
              .fontSize(10)
              .fontColor(this.themePrimary)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        // 命令行
        Text(`$ ${this.isRawArgumentsShown(index) ? view.command : view.collapsedCommand}`)
          .width('100%')
          .fontFamily('monospace')
          .fontSize(11.5)
          .lineHeight(17)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))

        if (view.commandHasMore) {
          Row() {
            Text(this.isRawArgumentsShown(index)
              ? pickLocalizedText('收起完整脚本', 'Collapse full script')
              : pickLocalizedText(`展开完整脚本（共 ${view.commandLineCount} 行）`,
                `Show full script (${view.commandLineCount} lines)`))
              .fontSize(10.5)
              .fontColor(this.themePrimary)
              .onClick(() => {
                this.toggleRawArguments(index)
              })
            Blank()
          }
          .width('100%')
        }

        // 标准输出 / 错误输出
        if (view.stdout !== '' || view.stderr !== '' || view.warnings.length > 0) {
          Row()
            .width('100%')
            .height(0.5)
            .backgroundColor(this.isManuscriptMode
              ? getAppUiState().themeDivider
              : withColorAlpha(this.themePrimary, this.isDarkMode ? '33' : '22'))

          Scroll() {
            Column({ space: 4 }) {
              if (view.stdout !== '') {
                Text(view.stdout)
                  .width('100%')
                  .fontFamily('monospace')
                  .fontSize(11)
                  .lineHeight(16.5)
                  .fontColor($r('app.color.text_secondary'))
              }
              if (view.stderr !== '') {
                Text(view.stderr)
                  .width('100%')
                  .fontFamily('monospace')
                  .fontSize(11)
                  .lineHeight(16.5)
                  .fontColor($r('app.color.status_error'))
              }
              if (view.warnings.length > 0) {
                Text(view.warnings.join('\n'))
                  .width('100%')
                  .fontFamily('monospace')
                  .fontSize(10.5)
                  .lineHeight(15.5)
                  .fontColor($r('app.color.status_warning'))
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .constraintSize({ maxHeight: 200 })
        }

        if (view.changeSummaryText !== '') {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.doc_text'))
              .fontSize(11)
              .fontColor([this.themePrimary])
            Text(view.changeSummaryText)
              .fontSize(10.5)
              .fontColor(this.themePrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .padding({ top: 2 })
        }
      }
      .width('100%')
      .padding(10)
      .borderRadius(this.isManuscriptMode ? 3 : 9)
      .backgroundColor(this.isDarkMode ? 'rgba(15, 23, 42, 0.55)' : 'rgba(248, 250, 252, 0.85)')
      .border({
        width: this.isManuscriptMode ? 1 : 0.5,
        color: this.isManuscriptMode
          ? getAppUiState().themeDivider
          : withColorAlpha(this.themePrimary, this.isDarkMode ? '45' : '28')
      })
    }
    .width('100%')
  }

  @Builder
  EntryDetail(entry: ToolCallCardEntry, index: number) {
    Column({ space: 8 }) {
      // 多次调用时用序号分隔各次调用
      if (this.entries.length > 1) {
        Row() {
          Text(`#${index + 1}`)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themePrimary)
            .padding({ left: 6, right: 6, top: 1, bottom: 1 })
            .borderRadius(this.isManuscriptMode ? 0 : 8)
            .backgroundColor(this.isManuscriptMode ? Color.Transparent : this.themePrimaryLight)
            .border({ width: 0, color: this.themePrimary })

          Row()
            .height(0.5)
            .layoutWeight(1)
            .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '55' : '33'))
            .margin({ left: 8 })
        }
        .width('100%')
        .margin({ top: index === 0 ? 0 : 4 })
      }

      Row() {
        Text($r('app.string.tool_call_args_label'))
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .width(56)

        Text(this.getEntryArgumentPreview(entry).summary)
          .fontSize(11)
          .lineHeight(16)
          .fontColor($r('app.color.text_secondary'))
          .layoutWeight(1)
      }
      .width('100%')

      Row() {
        Blank()
        Text(this.isRawArgumentsShown(index)
          ? pickLocalizedText('收起原始参数', 'Hide Raw Arguments')
          : pickLocalizedText('查看原始参数', 'Show Raw Arguments'))
          .fontSize(10)
          .fontColor(this.themePrimary)
          .onClick(() => {
            this.toggleRawArguments(index)
          })
      }
      .width('100%')

      if (this.isRawArgumentsShown(index)) {
        Scroll() {
          Text(this.getEntryArgumentPreview(entry).rawPreview)
            .width('100%')
            .fontSize(11)
            .lineHeight(16)
            .fontFamily('monospace')
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .constraintSize({ maxHeight: 160 })
        .padding(10)
        .borderRadius(this.isManuscriptMode ? 3 : 8)
        .backgroundColor(Color.Transparent)
        .border({
          width: this.isManuscriptMode ? 1 : 0.5,
          color: this.isManuscriptMode ? getAppUiState().themeDivider :
            withColorAlpha(this.themePrimary, this.isDarkMode ? '55' : '33')
        })
      }

      Row() {
        Text($r('app.string.tool_call_result_label'))
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .width(56)

        Text(this.getEntryResultPreview(entry).summary)
          .fontSize(11)
          .lineHeight(16)
          .fontColor(this.entryHasFailedResult(entry) ? $r('app.color.status_error') : $r('app.color.text_secondary'))
          .layoutWeight(1)
      }
      .width('100%')

      if (entry.toolResult !== null && !this.isBrowserInspectionEntry(entry)) {
        Row() {
          Blank()
          Text(this.isRawResultShown(index)
            ? pickLocalizedText('收起原始结果', 'Hide Raw Result')
            : pickLocalizedText('查看原始结果', 'Show Raw Result'))
            .fontSize(10)
            .fontColor(this.themePrimary)
            .onClick(() => {
              this.toggleRawResult(index)
            })
        }
        .width('100%')
      }

      if (this.isRawResultShown(index) && entry.toolResult !== null && !this.isBrowserInspectionEntry(entry)) {
        Scroll() {
          Text(this.getEntryResultPreview(entry).rawPreview)
            .width('100%')
            .fontSize(11)
            .lineHeight(16)
            .fontFamily('monospace')
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .constraintSize({ maxHeight: 180 })
        .padding(10)
        .borderRadius(this.isManuscriptMode ? 3 : 8)
        .backgroundColor(Color.Transparent)
        .border({
          width: this.isManuscriptMode ? 1 : 0.5,
          color: this.isManuscriptMode ? getAppUiState().themeDivider :
            withColorAlpha(this.themePrimary, this.isDarkMode ? '55' : '33')
        })
      }
    }
    .width('100%')
  }

  private isRawArgumentsShown(index: number): boolean {
    return this.rawArgumentIndices.includes(index)
  }

  private toggleRawArguments(index: number): void {
    this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
      this.rawArgumentIndices = this.isRawArgumentsShown(index)
        ? this.rawArgumentIndices.filter((value: number) => value !== index)
        : this.rawArgumentIndices.concat([index])
    })
  }

  private isRawResultShown(index: number): boolean {
    return this.rawResultIndices.includes(index)
  }

  private toggleRawResult(index: number): void {
    this.getUIContext().animateTo(getTimelineBarExpandAnimation(), () => {
      this.rawResultIndices = this.isRawResultShown(index)
        ? this.rawResultIndices.filter((value: number) => value !== index)
        : this.rawResultIndices.concat([index])
    })
  }

  private getEntryArgumentPreview(entry: ToolCallCardEntry): ToolPayloadPreview {
    return buildToolArgumentsPreview(entry.toolCall.arguments, 3, 600)
  }

  private isBrowserInspectionEntry(entry: ToolCallCardEntry): boolean {
    if (normalizeToolIconId(entry.toolCall.functionName || entry.toolCall.toolId) !== BUILTIN_BROWSER_TOOL_ID) return false
    try {
      return BROWSER_INSPECTION_ACTIONS.includes(parseBrowserRequest(entry.toolCall.arguments).action)
    } catch (_error) { return false }
  }

  private getEntryResultPreview(entry: ToolCallCardEntry): ToolPayloadPreview {
    if (entry.toolResult === null) {
      const executingText = pickLocalizedText('执行中...', 'Running...')
      return new ToolPayloadPreview(executingText, [], executingText, false)
    }
    if (this.isBrowserInspectionEntry(entry) && !entry.toolResult.isError) {
      try {
        const result = JSON.parse(entry.toolResult.content) as Record<string, Object>
        if (result['inspection'] !== undefined) {
          return new ToolPayloadPreview(pickLocalizedText('已读取网页', 'Page inspected'), [], '', false)
        }
      } catch (_error) {}
    }
    return buildToolResultPreview(entry.toolResult.content, 3, 900)
  }

  private entryHasFailedResult(entry: ToolCallCardEntry): boolean {
    if (entry.toolResult === null) {
      return false
    }
    if (entry.toolResult.isError) {
      return true
    }
    try {
      const parsed = JSON.parse(entry.toolResult.content) as Record<string, Object>
      const errorField = parsed.error
      const hasError = errorField !== undefined && errorField !== null && errorField !== ''
      return parsed.isError === true || hasError
    } catch (_error) {
      return false
    }
  }

  private entryWasRejectedByUser(entry: ToolCallCardEntry): boolean {
    if (entry.toolResult === null) {
      return false
    }
    try {
      const parsed = JSON.parse(entry.toolResult.content) as Record<string, Object>
      return parsed.rejected === true
    } catch (_error) {
      return false
    }
  }

  private hasUserRejectedResult(): boolean {
    for (let i = 0; i < this.entries.length; i++) {
      if (this.entryWasRejectedByUser(this.entries[i])) {
        return true
      }
    }
    return false
  }

  private getResolvedResultCount(): number {
    let count = 0
    for (let i = 0; i < this.entries.length; i++) {
      if (this.entries[i].toolResult !== null) {
        count++
      }
    }
    return count
  }

  private getFailedResultCount(): number {
    let count = 0
    for (let i = 0; i < this.entries.length; i++) {
      if (this.entryHasFailedResult(this.entries[i])) {
        count++
      }
    }
    return count
  }

  private hasMixedResultStatus(): boolean {
    const resolvedCount = this.getResolvedResultCount()
    const failedCount = this.getFailedResultCount()
    return failedCount > 0 && failedCount < resolvedCount
  }

  private haveAllResolvedResultsFailed(): boolean {
    const resolvedCount = this.getResolvedResultCount()
    return resolvedCount > 0 && this.getFailedResultCount() === resolvedCount
  }

  private isSubAgentCard(): boolean {
    const raw = this.getPrimaryCall().functionName as string | null | undefined
    if (raw === undefined || raw === null) {
      return false
    }
    const normalized = raw.toLowerCase().replace(/[\s\-]+/g, '_')
    return normalized === 'sub_agent' || normalized === 'sub_agent_message'
  }
}
