import { webview } from '@kit.ArkWeb'
import { ReasoningLevel } from '../models/ChatModels'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'
import { ReasoningEffortIcon } from './chat/ReasoningEffortIcon'
import { ImmersiveInputSurface } from './ImmersiveInputSurface'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'

export const WHATS_NEW_TARGET_VERSION: string = '2.2.16'

const SLIDE_COUNT: number = 6
const SLIDE_DOT_INDICES: number[] = [0, 1, 2, 3, 4, 5]
const MAX_REASONING_OPTIONS: string[] = [
  ReasoningLevel.MINIMAL,
  ReasoningLevel.LOW,
  ReasoningLevel.MEDIUM,
  ReasoningLevel.HIGH,
  ReasoningLevel.XHIGH,
  ReasoningLevel.MAX
]
const TERMINAL_CLI_BADGES: string[] = ['Bash', 'git', 'jq', 'Node.js', 'SQLite3', 'curl']
const WELCOME_PROMPTS_ZH: string[] = [
  '帮我规划一次周末短途旅行',
  '用通俗易懂的方式解释黑洞',
  '写一封得体的项目跟进邮件',
  '把我的笔记整理成要点总结'
]
const WELCOME_PROMPTS_EN: string[] = [
  'Plan a weekend in Lisbon',
  'Explain black holes simply',
  'Draft a friendly follow-up email',
  'Turn my notes into a summary'
]
const WELCOME_ASK_REVEAL_SEC: number = 3.25
const WELCOME_TYPE_START_SEC: number = 4.2
const WELCOME_SLOT_SEC: number = 6.0
const WELCOME_SENT_SEC: number = 4.6
const WELCOME_GONE_SEC: number = 5.2

interface WelcomeAskRect {
  top?: number
  left?: number
  width?: number
  height?: number
}

@ComponentV2
export struct WhatsNewSheet {
  @Param versionName: string = WHATS_NEW_TARGET_VERSION
  @Param bottomInsetVp: number = 0
  @Event onClose: () => void = (): void => {}
  @Event onOpenMarkdownRenderer: () => void = (): void => {}

  @Local private currentIndex: number = 0
  @Local private demoThreePane: boolean = true
  @Local private welcomeAskTopVp: number = 0
  @Local private welcomeAskWidthVp: number = 0
  @Local private welcomeAskVisible: boolean = false
  @Local private welcomeTypedText: string = ''
  @Local private welcomeShowPlaceholder: boolean = true
  @Local private welcomeCaretVisible: boolean = true
  @Local private welcomeSendActive: boolean = false
  @Local private welcomeTextOffsetY: number = 0
  @Local private welcomeTextOpacity: number = 1
  @Local private welcomeSendScale: number = 1
  @Local private welcomeSendIconTrigger: number = 0
  private swiperController: SwiperController = new SwiperController()
  private welcomeWebController: webview.WebviewController = new webview.WebviewController()
  private isWelcomeWebReady: boolean = false
  private welcomeTimerId: number = -1
  private welcomeAnchorStartMs: number = 0
  private welcomePausedElapsedMs: number = 0
  private welcomePaused: boolean = false
  private welcomeHostWidthVp: number = 0
  private lastWelcomeSendActive: boolean = false

  aboutToDisappear(): void {
    this.stopWelcomeInputTicker()
    this.runWelcomeScript('window.__welcomeDestroy && window.__welcomeDestroy()')
  }

  private runWelcomeScript(script: string): void {
    if (!this.isWelcomeWebReady) {
      return
    }
    try {
      this.welcomeWebController.runJavaScript(script)
    } catch (_error) {
    }
  }

  private syncWelcomeAskRect(): void {
    if (!this.isWelcomeWebReady) {
      return
    }
    try {
      this.welcomeWebController.runJavaScript(
        'window.__welcomeGetAskRect ? window.__welcomeGetAskRect() : ""',
        (_error, result: string): void => {
          if (!result || result === '""' || result === 'null') {
            return
          }
          try {
            let decoded: string = result
            if (decoded.startsWith('"')) {
              decoded = JSON.parse(decoded) as string
            }
            const parsed = JSON.parse(decoded) as WelcomeAskRect
            if (typeof parsed.top === 'number' && Number.isFinite(parsed.top) && parsed.top > 0) {
              this.welcomeAskTopVp = parsed.top
            }
            if (typeof parsed.width === 'number' && Number.isFinite(parsed.width) && parsed.width > 120) {
              this.welcomeAskWidthVp = parsed.width
            }
          } catch (_parseErr) {
          }
        }
      )
    } catch (_err) {
    }
  }

  private get resolvedWelcomeAskTopVp(): number {
    if (this.welcomeAskTopVp > 0) {
      return this.welcomeAskTopVp
    }
    return Math.round(this.sheetHeightVp * 0.56)
  }

  private get resolvedWelcomeAskWidthVp(): number {
    if (this.welcomeAskWidthVp > 120) {
      return this.welcomeAskWidthVp
    }
    const maxAvail = this.welcomeHostWidthVp > 44 ? this.welcomeHostWidthVp - 44 : 320
    return Math.min(460, maxAvail)
  }

  private get welcomeSendButtonMaterialColor(): ResourceColor {
    return withColorAlpha(getAppUiState().themeUserBubble, '40')
  }

  private resetWelcomeInputAnimation(): void {
    this.welcomeAnchorStartMs = Date.now()
    this.welcomePausedElapsedMs = 0
    this.welcomePaused = false
    this.welcomeAskVisible = false
    this.welcomeTypedText = ''
    this.welcomeShowPlaceholder = true
    this.welcomeCaretVisible = true
    this.welcomeSendActive = false
    this.lastWelcomeSendActive = false
    this.welcomeTextOffsetY = 0
    this.welcomeTextOpacity = 1
    this.welcomeSendScale = 1
    this.startWelcomeInputTicker()
  }

  private startWelcomeInputTicker(): void {
    if (this.welcomeTimerId !== -1) {
      return
    }
    if (this.welcomeAnchorStartMs <= 0) {
      this.welcomeAnchorStartMs = Date.now()
    }
    this.welcomeTimerId = setInterval((): void => {
      this.stepWelcomeInputAnimation()
    }, 50)
  }

  private stopWelcomeInputTicker(): void {
    if (this.welcomeTimerId !== -1) {
      clearInterval(this.welcomeTimerId)
      this.welcomeTimerId = -1
    }
  }

  private stepWelcomeInputAnimation(): void {
    if (this.welcomePaused) {
      return
    }
    const elapsedSec = Math.max(0, (Date.now() - this.welcomeAnchorStartMs) / 1000)
    if (!this.welcomeAskVisible && elapsedSec >= WELCOME_ASK_REVEAL_SEC) {
      try {
        this.getUIContext().animateTo({ duration: 760, curve: Curve.EaseOut }, (): void => {
          this.welcomeAskVisible = true
        })
      } catch (_err) {
        this.welcomeAskVisible = true
      }
    }

    const blinkOn = Math.floor(elapsedSec * 2) % 2 === 0
    if (blinkOn !== this.welcomeCaretVisible) {
      this.welcomeCaretVisible = blinkOn
    }

    const isZh = pickLocalizedText('1', '0') === '1'
    const prompts = isZh ? WELCOME_PROMPTS_ZH : WELCOME_PROMPTS_EN
    let text = ''
    let go = 0
    let isEmpty = false
    if (elapsedSec < WELCOME_TYPE_START_SEC) {
      isEmpty = true
    } else {
      const slotIndex = Math.floor((elapsedSec - WELCOME_TYPE_START_SEC) / WELCOME_SLOT_SEC)
      const u = elapsedSec - WELCOME_TYPE_START_SEC - slotIndex * WELCOME_SLOT_SEC
      const prompt = prompts[slotIndex % prompts.length]
      const charInterval = isZh ? 0.08 : 0.045
      if (u < WELCOME_SENT_SEC) {
        text = prompt.slice(0, Math.floor(u / charInterval))
      } else if (u < WELCOME_GONE_SEC) {
        text = prompt
        go = (u - WELCOME_SENT_SEC) / (WELCOME_GONE_SEC - WELCOME_SENT_SEC)
      } else {
        isEmpty = true
      }
    }

    const outProgress = go > 0 ? 1 - Math.pow(1 - go, 3) : 0
    const nextSendActive = text.length > 0 && go < 0.5
    if (nextSendActive !== this.lastWelcomeSendActive) {
      this.lastWelcomeSendActive = nextSendActive
      this.welcomeSendIconTrigger += 1
    }
    this.welcomeTypedText = text
    this.welcomeShowPlaceholder = isEmpty
    this.welcomeSendActive = nextSendActive
    this.welcomeTextOffsetY = go > 0 ? -14 * outProgress : 0
    this.welcomeTextOpacity = go > 0 ? Math.max(0, 1 - outProgress) : 1
    this.welcomeSendScale = go > 0 && go < 0.5 ? 1 - 0.12 * Math.sin(go * Math.PI * 2) : 1
  }

  private replayWelcomeIntro(): void {
    this.runWelcomeScript('window.__welcomeReplay && window.__welcomeReplay()')
    this.syncWelcomeAskRect()
    this.resetWelcomeInputAnimation()
  }

  private syncWelcomePlayback(activeIndex: number): void {
    if (activeIndex === 0) {
      if (this.welcomePaused) {
        this.welcomeAnchorStartMs = Date.now() - this.welcomePausedElapsedMs
        this.welcomePaused = false
      }
      this.startWelcomeInputTicker()
      this.runWelcomeScript('window.__welcomePlay && window.__welcomePlay()')
    } else {
      if (!this.welcomePaused && this.welcomeAnchorStartMs > 0) {
        this.welcomePausedElapsedMs = Date.now() - this.welcomeAnchorStartMs
      }
      this.welcomePaused = true
      this.stopWelcomeInputTicker()
      this.runWelcomeScript('window.__welcomePause && window.__welcomePause()')
    }
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }

  private get themeTextPrimary(): string {
    return getAppUiState().themeTextPrimary
  }

  private get themeTextSecondary(): string {
    return getAppUiState().themeTextSecondary
  }

  private get themeSurface(): string {
    return getAppUiState().themeSurface
  }

  private get cardSurfaceColor(): string {
    if (shouldUseWrappedMaterial()) {
      return this.isDarkMode ? '#1AFFFFFF' : '#C8FFFFFF'
    }
    return this.themeSurface
  }

  private get panelBgColor(): string {
    return this.isDarkMode ? '#14FFFFFF' : '#08000000'
  }

  private get panelBorderColor(): string {
    return this.isDarkMode ? '#24FFFFFF' : '#14000000'
  }

  private get dotInactiveColor(): string {
    return this.isDarkMode ? '#30FFFFFF' : '#1F000000'
  }

  @Builder
  private FeatureListItem(
    icon: Resource,
    iconColor: string,
    iconBg: string,
    title: string,
    description: string
  ) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(icon)
          .fontSize(17)
          .fontColor([iconColor])
      }
      .width(36)
      .height(36)
      .borderRadius(11)
      .backgroundColor(iconBg)
      .flexShrink(0)

      Column({ space: 2.5 }) {
        Text(title)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themeTextPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(description)
          .fontSize(12)
          .lineHeight(17)
          .fontColor(this.themeTextSecondary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .borderRadius(15)
    .backgroundColor(this.cardSurfaceColor)
    .border({ width: 0.6, color: this.panelBorderColor })
  }

  @Builder
  private MiniPaneDivider() {
    Column() {
      Row()
        .width(2.5)
        .height(22)
        .borderRadius(2)
        .backgroundColor(this.themePrimary)
        .opacity(0.75)
    }
    .width(8)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private LabeledMiniPane(
    icon: Resource,
    label: string,
    sublabel: string,
    accent: boolean
  ) {
    Column({ space: 4 }) {
      SymbolGlyph(icon)
        .fontSize(15)
        .fontColor([accent ? this.themePrimary : this.themeTextSecondary])
      Text(label)
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(accent ? this.themePrimary : this.themeTextPrimary)
        .maxLines(1)
      Text(sublabel)
        .fontSize(10)
        .fontColor(this.themeTextSecondary)
        .maxLines(1)
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 6, right: 6 })
    .borderRadius(12)
    .backgroundColor(accent ? this.themePrimaryLight : this.cardSurfaceColor)
    .border({ width: 0.7, color: accent ? this.themePrimary : this.panelBorderColor })
  }

  @Builder
  private SlideTabletContent() {
    Column({ space: 10 }) {
      // 直观带文字标注的两栏 / 三栏交互示意
      Column({ space: 8 }) {
        Row({ space: 0 }) {
          if (this.demoThreePane) {
            Column({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.close_sidebar'))
                .fontSize(11)
                .fontColor([this.themePrimary])
              SymbolGlyph($r('sys.symbol.plus'))
                .fontSize(11)
                .fontColor([this.themeTextSecondary])
              SymbolGlyph($r('sys.symbol.externaldrive'))
                .fontSize(11)
                .fontColor([this.themeTextSecondary])
            }
            .width(30)
            .height('100%')
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .borderRadius(12)
            .backgroundColor(this.cardSurfaceColor)
            .border({ width: 0.7, color: this.panelBorderColor })
            .margin({ right: 6 })

            this.LabeledMiniPane(
              $r('sys.symbol.text_bubble_left_2'),
              pickLocalizedText('对话正文', 'Chat'),
              pickLocalizedText('居中限宽', 'Centered'),
              true
            )

            this.MiniPaneDivider()

            this.LabeledMiniPane(
              $r('sys.symbol.code_square'),
              pickLocalizedText('工作区 / 浏览器', 'Tools Pane'),
              pickLocalizedText('侧栏展开', 'Side Pane'),
              false
            )
          } else {
            this.LabeledMiniPane(
              $r('sys.symbol.open_sidebar'),
              pickLocalizedText('对话侧栏', 'Sidebar'),
              pickLocalizedText('常驻列表', 'Sessions'),
              false
            )

            this.MiniPaneDivider()

            this.LabeledMiniPane(
              $r('sys.symbol.text_bubble_left_2'),
              pickLocalizedText('对话正文', 'Chat'),
              pickLocalizedText('可拖宽窄', 'Resizable'),
              true
            )
          }
        }
        .width('100%')
        .height(74)

        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.rectangle_on_rectangle'))
            .fontSize(12)
            .fontColor([this.themePrimary])
          Text(this.demoThreePane
            ? pickLocalizedText('当前展示：三栏 + 竖向胶囊（点按切换两栏）', '3-Pane + Rail (Tap for 2-Pane)')
            : pickLocalizedText('当前展示：两栏 + 展开侧栏（点按切换三栏）', '2-Pane + Sidebar (Tap for 3-Pane)'))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themePrimary)
            .maxLines(1)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 5, bottom: 5 })
        .borderRadius(10)
        .backgroundColor(this.themePrimaryLight)
        .onClick(() => {
          this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, () => {
            this.demoThreePane = !this.demoThreePane
          })
        })
      }
      .width('100%')
      .padding(10)
      .borderRadius(18)
      .backgroundColor(this.panelBgColor)
      .border({ width: 0.7, color: this.panelBorderColor })

      this.FeatureListItem(
        $r('sys.symbol.open_sidebar'),
        this.themePrimary,
        this.themePrimaryLight,
        pickLocalizedText('分栏拖拽与宽度记忆', 'Resizable Multi-Pane Layout'),
        pickLocalizedText('对话、工作区、内置浏览器、知识库与设置分栏均可自由拖拽并记住宽度',
          'Drag splitters across chat, workspace, browser, library and settings')
      )

      this.FeatureListItem(
        $r('sys.symbol.square_stack_3d'),
        this.isDarkMode ? '#38BDF8' : '#0284C7',
        this.isDarkMode ? '#2438BDF8' : '#140284C7',
        pickLocalizedText('竖向悬浮胶囊与弹窗限宽', 'Vertical Rail & Adaptive Sheets'),
        pickLocalizedText('收起侧栏后左上角一键切页，平板下底部弹窗自动收敛至舒适宽度',
          'Quick-switch vertical rail when collapsed and properly sized sheets')
      )
    }
    .width('100%')
  }

  @Builder
  private SlideTerminalContent() {
    Column({ space: 10 }) {
      // 真实可读的终端与工具卡片
      Column({ space: 8 }) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.code_square'))
            .fontSize(14)
            .fontColor([this.themePrimary])
          Text('/workspace  ·  POSIX / Bash')
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeTextSecondary)
            .layoutWeight(1)
          Text(pickLocalizedText('联网权限', 'Network'))
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isDarkMode ? '#3FB950' : '#1A7F37')
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .borderRadius(99)
            .backgroundColor(this.isDarkMode ? '#243FB950' : '#161A7F37')
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Column({ space: 4 }) {
          Text('$ python3 plot.py && git diff --stat')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeTextPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(pickLocalizedText('✓ 已挂载 HarmonyOS Sans SC · 输出 /output/chart.png',
            '✓ Mounted HarmonyOS Sans SC · Saved /output/chart.png'))
            .fontSize(11)
            .fontColor(this.isDarkMode ? '#3FB950' : '#1A7F37')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 10, right: 10, top: 7, bottom: 7 })
        .borderRadius(11)
        .backgroundColor(this.cardSurfaceColor)

        Row({ space: 5 }) {
          ForEach(TERMINAL_CLI_BADGES, (tool: string) => {
            Text(tool)
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themeTextPrimary)
              .padding({ left: 7, right: 7, top: 3, bottom: 3 })
              .borderRadius(7)
              .backgroundColor(this.cardSurfaceColor)
              .border({ width: 0.5, color: this.panelBorderColor })
          }, (tool: string) => tool)
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
      }
      .width('100%')
      .padding(11)
      .borderRadius(18)
      .backgroundColor(this.panelBgColor)
      .border({ width: 0.7, color: this.panelBorderColor })

      this.FeatureListItem(
        $r('sys.symbol.doc_text'),
        this.themePrimary,
        this.themePrimaryLight,
        pickLocalizedText('有状态终端与文件变更 Diff', 'Stateful Shell & File Diff'),
        pickLocalizedText('持久保留目录、环境变量与命令历史，代码改动直观呈现增删对比卡',
          'Persists cwd, env and history with inline file diff summary cards')
      )

      this.FeatureListItem(
        $r('sys.symbol.folder'),
        this.isDarkMode ? '#3FB950' : '#1A7F37',
        this.isDarkMode ? '#243FB950' : '#161A7F37',
        pickLocalizedText('原生中文字体与无体积限制', 'Native Fonts & No Size Cap'),
        pickLocalizedText('自动挂载系统字体支持图表中文渲染，取消 16/32 MiB 文件大小上限',
          'Mounts system fonts for CJK charts and removes 16/32 MiB file caps')
      )
    }
    .width('100%')
  }

  @Builder
  private StatusPillItem(icon: Resource, label: string) {
    Column({ space: 4 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image(icon)
          .width(18)
          .height(18)
          .objectFit(ImageFit.Contain)
      }
      .width(34)
      .height(34)
      .borderRadius(10)
      .backgroundColor(this.themePrimaryLight)

      Text(label)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeTextPrimary)
        .maxLines(1)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private SlideStatusAndChatContent() {
    Column({ space: 9 }) {
      // 4 枚实装动态状态图标展示栏
      Row({ space: 6 }) {
        this.StatusPillItem($r('app.media.status_activity'), pickLocalizedText('执行过程', 'Activity'))
        this.StatusPillItem($r('app.media.status_browsing'), pickLocalizedText('网页浏览', 'Browsing'))
        this.StatusPillItem($r('app.media.status_editing'), pickLocalizedText('文件编辑', 'Editing'))
        this.StatusPillItem($r('app.media.status_executing'), pickLocalizedText('终端运行', 'Running'))
      }
      .width('100%')
      .padding({ left: 8, right: 8, top: 10, bottom: 9 })
      .borderRadius(18)
      .backgroundColor(this.panelBgColor)
      .border({ width: 0.7, color: this.panelBorderColor })

      this.FeatureListItem(
        $r('sys.symbol.dart_target'),
        this.themePrimary,
        this.themePrimaryLight,
        pickLocalizedText('首字延迟（TTFT）与隐藏思考', 'TTFT Stats & Hide Thinking'),
        pickLocalizedText('回复统计新增首字耗时，设置中可隐藏思维链并简洁显示「已完成思考」',
          'Track time-to-first-token and optionally hide chain-of-thought details')
      )

      this.FeatureListItem(
        $r('sys.symbol.list_checkmark'),
        this.isDarkMode ? '#A371F7' : '#8250DF',
        this.isDarkMode ? '#24A371F7' : '#148250DF',
        pickLocalizedText('沉浸 Plan 模式与自动归档', 'Immersive Plan & Auto-Archive'),
        pickLocalizedText('Plan 面板接入光感进度，支持 30–180 天自动归档与去 Markdown 概览',
          'Glass Plan panel, 30–180 day auto-archive and clean session previews')
      )

      this.FeatureListItem(
        $r('sys.symbol.arrow_clockwise'),
        this.isDarkMode ? '#3FB950' : '#1A7F37',
        this.isDarkMode ? '#243FB950' : '#161A7F37',
        pickLocalizedText('中断重连与重试内容稳定保存', 'Reliable Streams & Retries'),
        pickLocalizedText('加固多分支消息树，修复切模型重试后重进丢失回复与引导发图问题',
          'Hardened branching, stream reconnects and model-retry persistence')
      )
    }
    .width('100%')
  }

  @Builder
  private HotfixBadgeItem(label: string, accent: string, tint: string) {
    Text(label)
      .fontSize(10.5)
      .fontWeight(FontWeight.Medium)
      .fontColor(accent)
      .maxLines(1)
      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
      .borderRadius(8)
      .backgroundColor(tint)
  }

  @Builder
  private SlidePyodideHotfixContent() {
    Column({ space: 9 }) {
      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.wrench_and_screwdriver'))
              .fontSize(15)
              .fontColor([this.isDarkMode ? '#FF8B6A' : '#D94826'])
          }
          .width(28)
          .height(28)
          .borderRadius(9)
          .backgroundColor(this.isDarkMode ? '#28FF8B6A' : '#18D94826')

          Column({ space: 1 }) {
            Text(pickLocalizedText('修复部分操作或环境导致 Python 不可用的问题', 'Fixed Python Stopping Unexpectedly'))
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.themeTextPrimary)
              .maxLines(1)
            Text(pickLocalizedText('清理浏览数据或网络波动可能影响 Pyodide 运行环境',
              'Download once and keep using it through cache wipes or network hiccups'))
              .fontSize(11)
              .fontColor(this.themeTextSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 6 }) {
          this.HotfixBadgeItem(
            pickLocalizedText('独立保存', 'Saved Locally'),
            this.themePrimary,
            this.themePrimaryLight
          )
          this.HotfixBadgeItem(
            pickLocalizedText('多线路下载', 'Multi-Mirror'),
            this.isDarkMode ? '#3FB950' : '#1A7F37',
            this.isDarkMode ? '#243FB950' : '#161A7F37'
          )
          this.HotfixBadgeItem(
            pickLocalizedText('更快更稳', 'More Reliable'),
            this.isDarkMode ? '#F59E0B' : '#D97706',
            this.isDarkMode ? '#24F59E0B' : '#16D97706'
          )
          this.HotfixBadgeItem(
            pickLocalizedText('自动重试', 'Auto Retry'),
            this.isDarkMode ? '#A371F7' : '#8250DF',
            this.isDarkMode ? '#24A371F7' : '#148250DF'
          )
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
      }
      .width('100%')
      .padding({ left: 11, right: 11, top: 10, bottom: 10 })
      .borderRadius(18)
      .backgroundColor(this.panelBgColor)
      .border({ width: 0.7, color: this.panelBorderColor })

      this.FeatureListItem(
        $r('sys.symbol.externaldrive_fill'),
        this.themePrimary,
        this.themePrimaryLight,
        pickLocalizedText('清理浏览数据不再影响 Python', 'Safe from Browser Cleanup'),
        pickLocalizedText('Python 运行文件现在单独存放，清理浏览器数据或应用缓存不会误删 Python 环境',
          'Python files are stored separately so clearing browser data or app cache will not break it')
      )

      this.FeatureListItem(
        $r('sys.symbol.arrow_clockwise'),
        this.isDarkMode ? '#3FB950' : '#1A7F37',
        this.isDarkMode ? '#243FB950' : '#161A7F37',
        pickLocalizedText('多条高速线路，连不上自动切换', 'Multiple Fast Mirrors'),
        pickLocalizedText('内置多条镜像线路，当连接失败或偏慢时会自动切换',
          'Includes multiple download mirrors that switch automatically and remember the fastest one')
      )

      this.FeatureListItem(
        $r('sys.symbol.checkmark_circle_fill'),
        this.isDarkMode ? '#38BDF8' : '#0284C7',
        this.isDarkMode ? '#2438BDF8' : '#140284C7',
        pickLocalizedText('启动更稳定，失败后将自动重试', 'Reliable Startup & Auto Retry'),
        pickLocalizedText('修复了加载超时的问题；断网或失败后，下次运行会自动重新拉起，无需重启应用',
          'Fixed startup timeouts and stuck error states so the next run retries automatically')
      )
    }
    .width('100%')
  }

  @Builder
  private SlideEcosystemContent() {
    Column({ space: 9 }) {
      this.FeatureListItem(
        $r('sys.symbol.person_fill'),
        this.themePrimary,
        this.themePrimaryLight,
        pickLocalizedText('助手重设计与全色域取色器', 'Redesigned Assistants & Color Picker'),
        pickLocalizedText('全新助手卡片、左右侧滑操作与编辑面板，助手和服务商图标支持自由选色',
          'Refreshed assistant cards, swipe actions and full-gamut color picker')
      )

      this.FeatureListItem(
        $r('sys.symbol.creditcard'),
        this.isDarkMode ? '#F59E0B' : '#D97706',
        this.isDarkMode ? '#24F59E0B' : '#16D97706',
        pickLocalizedText('Coding Plan 预设与余额公式', 'Coding Plan & Balance Formulas'),
        pickLocalizedText('新增常用编码套餐预设，余额查询支持自定义请求头、表达式与 AI 一键补全',
          'Built-in Coding Plan presets, custom headers, formulas and AI auto-fill')
      )

      this.FeatureListItem(
        $r('sys.symbol.pdf_doc'),
        '#D9485F',
        this.isDarkMode ? '#24D9485F' : '#14D9485F',
        pickLocalizedText('知识库分栏预览与折叠搜索', 'Knowledge Split Preview'),
        pickLocalizedText('平板右侧实时查看文档内容，搜索筛选收起为常驻圆钮并支持沉浸加号导入',
          'Side-by-side document preview, collapsible search and glass import FAB')
      )

      this.FeatureListItem(
        $r('sys.symbol.square_and_pencil'),
        this.isDarkMode ? '#38BDF8' : '#0284C7',
        this.isDarkMode ? '#2438BDF8' : '#140284C7',
        pickLocalizedText('全屏提示词与统一 HDS 弹窗', 'Fullscreen Prompt & HDS Sheets'),
        pickLocalizedText('系统提示词支持全屏编辑，模型选择与邮件导入全面迁移至 HDS 导航容器',
          'Fullscreen system prompt editor and unified HDS sheet containers')
      )
    }
    .width('100%')
  }

  private get sheetHeightVp(): number {
    const windowHeight = getAppUiState().windowHeightVp
    const target = 560
    if (windowHeight > 0) {
      return Math.min(Math.max(460, Math.floor(windowHeight * 0.84)), target)
    }
    return target
  }

  private get bottomFooterPaddingVp(): number {
    return Math.max(16, this.bottomInsetVp + 10)
  }

  @Builder
  private WelcomeImmersiveInputBar() {
    Column() {
      ImmersiveInputSurface({
        minSurfaceHeight: 52,
        maxSurfaceHeight: 52,
        cornerRadius: 26,
        applyShadow: true
      }) {
        Row({ space: 8 }) {
          // 左侧使用最高推理档位（MAX）实装动态图标
          Stack({ alignContent: Alignment.Center }) {
            ReasoningEffortIcon({
              level: ReasoningLevel.MAX,
              options: MAX_REASONING_OPTIONS,
              iconSize: 24,
              animated: this.currentIndex === 0
            })
          }
          .width(28)
          .height(28)
          .margin({ left: 4 })
          .flexShrink(0)

          // 打字提示词展示区
          Stack({ alignContent: Alignment.Start }) {
            if (this.welcomeShowPlaceholder) {
              Text(pickLocalizedText('给 XCube 发消息', 'Message XCube'))
                .fontSize(15)
                .fontColor(this.themeTextSecondary)
                .opacity(0.75)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            } else {
              Row({ space: 1 }) {
                Text(this.welcomeTypedText)
                  .fontSize(15)
                  .fontColor(this.themeTextPrimary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .translate({ y: this.welcomeTextOffsetY })
                  .opacity(this.welcomeTextOpacity)
                  .flexShrink(1)

                if (this.welcomeTextOpacity > 0.6) {
                  Row()
                    .width(2)
                    .height(17)
                    .borderRadius(1)
                    .backgroundColor('#7C5CFF')
                    .opacity(this.welcomeCaretVisible ? 1 : 0)
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }
          }
          .layoutWeight(1)
          .height(36)
          .clip(true)

          // 右侧发送按钮：复用 ChatInputBar 同款 InteractiveMaterialButton + paperplane 动效
          Stack() {
            InteractiveMaterialButton({
              surfaceWidth: 40,
              surfaceHeight: 40,
              buttonType: ButtonType.Circle,
              interactive: true,
              materialColor: this.welcomeSendButtonMaterialColor,
              onActivate: (): void => {
                this.replayWelcomeIntro()
              }
            }) {
              Stack({ alignContent: Alignment.Center }) {
                SymbolGlyph(this.welcomeSendActive
                  ? $r('sys.symbol.paperplane_fill')
                  : $r('sys.symbol.paperplane'))
                  .fontSize(20)
                  .fontColor([this.welcomeSendActive ? this.themePrimary : this.themeTextSecondary])
                  .symbolEffect(
                    new ScaleSymbolEffect(EffectScope.WHOLE),
                    this.welcomeSendIconTrigger
                  )
              }
              .width(40)
              .height(40)
            }
          }
          .width(40)
          .height(40)
          .scale({ x: this.welcomeSendScale, y: this.welcomeSendScale })
          .clip(false)
          .flexShrink(0)
        }
        .width('100%')
        .height(52)
        .padding({ left: 10, right: 6 })
        .alignItems(VerticalAlign.Center)
      }
    }
    .width(this.resolvedWelcomeAskWidthVp)
    .position({ x: '50%', y: this.resolvedWelcomeAskTopVp })
    .translate({
      x: '-50%',
      y: this.welcomeAskVisible ? 0 : 16
    })
    .opacity(this.welcomeAskVisible ? 1 : 0)
    .clip(false)
    .zIndex(4)
  }

  @Builder
  private WelcomeCoverSlide() {
    // 第一页铺满整个弹窗：全尺寸透明承载动画背景，叠加与 ChatPage 一致的原生沉浸光感输入框
    Stack({ alignContent: Alignment.TopStart }) {
      Web({ src: $rawfile('welcome-intro.html'), controller: this.welcomeWebController })
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Transparent)
        .javaScriptAccess(true)
        .fileAccess(true)
        .domStorageAccess(false)
        .zoomAccess(false)
        .horizontalScrollBarAccess(false)
        .verticalScrollBarAccess(false)
        .hitTestBehavior(HitTestMode.None)
        .onControllerAttached(() => {
          this.isWelcomeWebReady = true
          this.syncWelcomePlayback(this.currentIndex)
        })
        .onPageEnd(() => {
          this.isWelcomeWebReady = true
          const isZh = pickLocalizedText('1', '0') === '1'
          this.runWelcomeScript(
            `window.__welcomeConfigure && window.__welcomeConfigure({` +
            `title: 'XCube ${this.versionName}', shortName: 'XCube', ` +
            `dark: ${this.isDarkMode ? 'true' : 'false'}, zh: ${isZh ? 'true' : 'false'}})`
          )
          this.syncWelcomeAskRect()
          this.resetWelcomeInputAnimation()
          this.syncWelcomePlayback(this.currentIndex)
          setTimeout((): void => {
            this.syncWelcomeAskRect()
          }, 180)
        })

      this.WelcomeImmersiveInputBar()
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, newArea: Area): void => {
      const width = Number(newArea.width)
      if (Number.isFinite(width) && width > 0) {
        this.welcomeHostWidthVp = width
      }
      if (this.isWelcomeWebReady) {
        this.syncWelcomeAskRect()
      }
    })
    .onClick(() => {
      this.replayWelcomeIntro()
    })
  }

  @Builder
  private SlidePage(index: number, title: string, subtitle: string) {
    Column({ space: 12 }) {
      Column({ space: 4 }) {
        Text(title)
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.themeTextPrimary)
          .textAlign(TextAlign.Start)
          .width('100%')

        Text(subtitle)
          .fontSize(12.5)
          .fontColor(this.themeTextSecondary)
          .textAlign(TextAlign.Start)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .width('100%')
      .padding({ left: 2, right: 2 })

      if (index === 1) {
        this.SlidePyodideHotfixContent()
      } else if (index === 2) {
        this.SlideTabletContent()
      } else if (index === 3) {
        this.SlideTerminalContent()
      } else if (index === 4) {
        this.SlideStatusAndChatContent()
      } else {
        this.SlideEcosystemContent()
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Start)
    .padding({
      left: 18,
      right: 18,
      top: 64,
      bottom: 88 + this.bottomFooterPaddingVp
    })
  }

  private handlePrimaryAction(): void {
    if (this.currentIndex < SLIDE_COUNT - 1) {
      this.swiperController.showNext()
    } else {
      this.onClose()
    }
  }

  @Builder
  private FloatingTopBar() {
    Row({ space: 12 }) {
      InteractiveMaterialButton({
        surfaceWidth: 36,
        surfaceHeight: 36,
        buttonType: ButtonType.Circle,
        materialColor: Color.Transparent,
        interactive: true,
        applyShadow: false,
        accessibilityLabel: pickLocalizedText('关闭', 'Close'),
        onActivate: (): void => {
          this.onClose()
        }
      }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(15)
          .fontColor([this.themeTextPrimary])
      }

      if (this.currentIndex > 0) {
        Text(pickLocalizedText(`v${this.versionName} 更新亮点`, `What's New in v${this.versionName}`))
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.themeTextPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseOut }))
      } else {
        Blank().layoutWeight(1)
      }
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16, top: 8 })
    .alignItems(VerticalAlign.Center)
    .position({ x: 0, y: 0 })
    .hitTestBehavior(HitTestMode.Transparent)
    .zIndex(10)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 全弹窗铺满轮播：第一页动画延伸至整个弹窗四边，其余页面按安全边距整齐排布
      Swiper(this.swiperController) {
        this.WelcomeCoverSlide()
        this.SlidePage(
          1,
          pickLocalizedText('Python 运行环境紧急修复', 'Python Runtime Fix'),
          pickLocalizedText('清理浏览数据或换网络后，Python 工具也能正常用',
            'Python keeps working even after clearing browser data or switching networks')
        )
        this.SlidePage(
          2,
          pickLocalizedText('平板横屏多栏工作台', 'Tablet Multi-Pane Workspace'),
          pickLocalizedText('两栏与三栏自由切换，所有分栏宽度均可拖拽定制',
            'Switch between 2-pane and 3-pane views with draggable splitters')
        )
        this.SlidePage(
          3,
          pickLocalizedText('Linux / Bash 虚拟终端', 'Stateful Linux / Bash Terminal'),
          pickLocalizedText('工作区升级为持久化沙箱终端，内置常用开发工具链',
            'Persistent virtual filesystem with full shell and developer tools')
        )
        this.SlidePage(
          4,
          pickLocalizedText('动态智能体状态与对话升级', 'Dynamic Status & Chat Upgrades'),
          pickLocalizedText('26 态实装动效图标，响应速度、思考展示与稳定性全面提升',
            '26-state status icons, TTFT metrics, hidden CoT and reliable retries')
        )
        this.SlidePage(
          5,
          pickLocalizedText('助手、余额与界面全面焕新', 'Assistants, Balance & UI Refresh'),
          pickLocalizedText('常用管理与编辑体验更统一、更顺手',
            'Cleaner, more cohesive workflows across assistants, models and library')
        )
      }
      .width('100%')
      .height('100%')
      .index(this.currentIndex)
      .loop(false)
      .indicator(false)
      .curve(Curve.FastOutSlowIn)
      .onChange((idx: number) => {
        this.currentIndex = idx
        this.syncWelcomePlayback(idx)
      })

      this.FloatingTopBar()

      // 悬浮底栏：第一页轻盈叠在点阵海上方，其余页紧贴卡片下方
      Column({ space: 12 }) {
        Row({ space: 6 }) {
          ForEach(SLIDE_DOT_INDICES, (dotIndex: number) => {
            Row()
              .width(this.currentIndex === dotIndex ? 22 : 6)
              .height(6)
              .borderRadius(3)
              .backgroundColor(this.currentIndex === dotIndex ? this.themePrimary : this.dotInactiveColor)
              .animation({ duration: 220, curve: Curve.EaseOut })
              .onClick(() => {
                this.swiperController.changeIndex(dotIndex, true)
              })
          }, (dotIndex: number) => `dot_${dotIndex}`)
        }
        .justifyContent(FlexAlign.Center)

        Button(
          this.currentIndex < SLIDE_COUNT - 1
            ? pickLocalizedText('继续', 'Next')
            : pickLocalizedText('开始体验', 'Get Started'),
          { type: ButtonType.Capsule, stateEffect: true }
        )
          .width('100%')
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(this.themePrimary)
          .onClick(() => {
            this.handlePrimaryAction()
          })
      }
      .width('100%')
      .padding({
        left: 18,
        right: 18,
        top: 6,
        bottom: this.bottomFooterPaddingVp
      })
      .hitTestBehavior(HitTestMode.Transparent)
      .zIndex(10)
    }
    .width('100%')
    .height(this.sheetHeightVp)
    .backgroundColor(Color.Transparent)
    .clip(true)
  }
}
