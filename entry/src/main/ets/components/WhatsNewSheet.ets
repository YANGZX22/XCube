import { webview } from '@kit.ArkWeb'
import { ReasoningLevel } from '../models/ChatModels'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'
import { KnowledgeFileType } from '../utils/KnowledgeFileCatalog'
import { NavIconKey } from '../config/NavIconConfig'
import { SettingsIconKey } from '../config/SettingsIconConfig'
import { ReasoningEffortIcon } from './chat/ReasoningEffortIcon'
import { ConversationIcon } from './ConversationIcon'
import { KnowledgeFileIcon } from './KnowledgeFileIcon'
import { NavIcon } from './NavIcon'
import { SettingsIcon } from './SettingsIcon'
import { ImmersiveInputSurface } from './ImmersiveInputSurface'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'

export const WHATS_NEW_TARGET_VERSION: string = '2.2.20'

const SLIDE_COUNT: number = 4
const SLIDE_DOT_INDICES: number[] = [0, 1, 2, 3]
const MAX_REASONING_OPTIONS: string[] = [
  ReasoningLevel.MINIMAL,
  ReasoningLevel.LOW,
  ReasoningLevel.MEDIUM,
  ReasoningLevel.HIGH,
  ReasoningLevel.XHIGH,
  ReasoningLevel.MAX
]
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
  @Local private iconsSlidePlayTick: number = 0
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
  private SlideAnimatedIconsContent() {
    Column({ space: 9 }) {
      Row({ space: 8 }) {
        Column({ space: 5 }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.currentIndex === 1) {
              ForEach([this.iconsSlidePlayTick], (_tick: number) => {
                ConversationIcon({
                  ownerId: 'whatsnew_spark',
                  iconCategory: 'spark',
                  iconSize: 34,
                  animated: true,
                  forceShowPersonalized: true,
                  syncWithListPlayEpoch: false
                })
              }, (tick: number) => `wn_conv_${tick}`)
            } else {
              ConversationIcon({
                ownerId: 'whatsnew_spark_static',
                iconCategory: 'spark',
                iconSize: 34,
                animated: false,
                forceShowPersonalized: true,
                syncWithListPlayEpoch: false
              })
            }
          }
          .width(44)
          .height(44)
          .borderRadius(13)
          .backgroundColor(this.cardSurfaceColor)
          .border({ width: 0.6, color: this.panelBorderColor })

          Text(pickLocalizedText('对话', 'Chats'))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeTextPrimary)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Column({ space: 5 }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.currentIndex === 1) {
              ForEach([this.iconsSlidePlayTick], (_tick: number) => {
                KnowledgeFileIcon({
                  ownerId: 'whatsnew_pptx',
                  fileName: 'slides.pptx',
                  category: KnowledgeFileType.Other,
                  iconSize: 34,
                  animated: true,
                  syncWithListPlayEpoch: false
                })
              }, (tick: number) => `wn_kb_${tick}`)
            } else {
              KnowledgeFileIcon({
                ownerId: 'whatsnew_pptx_static',
                fileName: 'slides.pptx',
                category: KnowledgeFileType.Other,
                iconSize: 34,
                animated: false,
                syncWithListPlayEpoch: false
              })
            }
          }
          .width(44)
          .height(44)
          .borderRadius(13)
          .backgroundColor(this.cardSurfaceColor)
          .border({ width: 0.6, color: this.panelBorderColor })

          Text(pickLocalizedText('知识库', 'Library'))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeTextPrimary)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Column({ space: 5 }) {
          Stack({ alignContent: Alignment.Center }) {
            NavIcon({
              iconKey: NavIconKey.BALANCE,
              iconSize: 24,
              active: true,
              animated: this.currentIndex === 1,
              syncWithEntryPlayEpoch: false,
              playTick: this.iconsSlidePlayTick
            })
          }
          .width(44)
          .height(44)
          .borderRadius(13)
          .backgroundColor(this.cardSurfaceColor)
          .border({ width: 0.6, color: this.panelBorderColor })

          Text(pickLocalizedText('导航与操作', 'Actions'))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeTextPrimary)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Column({ space: 5 }) {
          Stack({ alignContent: Alignment.Center }) {
            SettingsIcon({
              iconKey: SettingsIconKey.LANGUAGES,
              iconSize: 34,
              animated: this.currentIndex === 1,
              syncWithListPlayEpoch: false,
              tapPlayTick: this.iconsSlidePlayTick
            })
          }
          .width(44)
          .height(44)
          .borderRadius(13)
          .backgroundColor(this.cardSurfaceColor)
          .border({ width: 0.6, color: this.panelBorderColor })

          Text(pickLocalizedText('设置', 'Settings'))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeTextPrimary)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .padding({ left: 8, right: 8, top: 10, bottom: 9 })
      .borderRadius(18)
      .backgroundColor(this.panelBgColor)
      .border({ width: 0.7, color: this.panelBorderColor })
      .onClick(() => {
        this.iconsSlidePlayTick += 1
      })

      this.FeatureListItem(
        $r('sys.symbol.wand_and_stars'),
        this.themePrimary,
        this.themePrimaryLight,
        pickLocalizedText('23 类个性化对话图标', '23 Topic-Matched Chat Icons'),
        pickLocalizedText('起标题时自动匹配主题图标，支持长按自定义、重生成标题或一键批量更新',
          'Auto-matches an icon to each chat topic, with custom picker and one-tap batch update')
      )

      this.FeatureListItem(
        $r('sys.symbol.square_grid_2x2'),
        this.isDarkMode ? '#3FB950' : '#1A7F37',
        this.isDarkMode ? '#243FB950' : '#161A7F37',
        pickLocalizedText('覆盖导航、设置、侧滑与智能体', 'Unified Across Navigation & Actions'),
        pickLocalizedText('导航栏、文件库、设置入口、侧滑删除/归档/更新与子智能体全面换上原生动效',
          'Native animations across tabs, library files, settings, swipe actions and subagents')
      )

      this.FeatureListItem(
        $r('sys.symbol.gearshape_fill'),
        this.isDarkMode ? '#38BDF8' : '#0284C7',
        this.isDarkMode ? '#2438BDF8' : '#140284C7',
        pickLocalizedText('动态图标与个性化独立开关', 'Separate Motion & Icon Controls'),
        pickLocalizedText('可在外观里单独关闭动态播放或切回默认气泡图标',
          'Toggle icon animations and personalized icons independently')
      )
    }
    .width('100%')
  }

  @Builder
  private SlideScrollAndNavContent() {
    Column({ space: 9 }) {
      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.square_grid_2x2'))
              .fontSize(15)
              .fontColor([this.themePrimary])
          }
          .width(28)
          .height(28)
          .borderRadius(9)
          .backgroundColor(this.themePrimaryLight)

          Column({ space: 1 }) {
            Text(pickLocalizedText('外观新增「组件」标签页', 'New Components Tab in Appearance'))
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.themeTextPrimary)
              .maxLines(1)
            Text(pickLocalizedText('集中管理图标动效与导航栏样式，改动所见即所得',
              'Manage icon animations and navigation bar style in one place with live preview'))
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
            pickLocalizedText('滚动提速', 'Faster Scroll'),
            this.themePrimary,
            this.themePrimaryLight
          )
          this.HotfixBadgeItem(
            pickLocalizedText('隐藏导航文字', 'Icon-Only Nav'),
            this.isDarkMode ? '#3FB950' : '#1A7F37',
            this.isDarkMode ? '#243FB950' : '#161A7F37'
          )
          this.HotfixBadgeItem(
            pickLocalizedText('更轻薄底栏', 'Slimmer Bar'),
            this.isDarkMode ? '#F59E0B' : '#D97706',
            this.isDarkMode ? '#24F59E0B' : '#16D97706'
          )
          this.HotfixBadgeItem(
            pickLocalizedText('清缓存不丢图', 'Cache-Safe'),
            this.isDarkMode ? '#38BDF8' : '#0284C7',
            this.isDarkMode ? '#2438BDF8' : '#140284C7'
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
        $r('sys.symbol.bolt'),
        this.themePrimary,
        this.themePrimaryLight,
        pickLocalizedText('对话与知识库滑动更顺滑', 'Smoother Chat & Library Scrolling'),
        pickLocalizedText('静态图标离线预渲染并持久保存，清系统缓存也不空白，长列表翻滚告别卡顿与闪烁',
          'Pre-rendered icons survive system cache clears with recycled list rows and zero flash')
      )

      this.FeatureListItem(
        $r('sys.symbol.rectangle_on_rectangle'),
        this.isDarkMode ? '#3FB950' : '#1A7F37',
        this.isDarkMode ? '#243FB950' : '#161A7F37',
        pickLocalizedText('导航栏支持隐藏文字只留图标', 'Hide Navigation Bar Labels'),
        pickLocalizedText('一键切换纯净图标模式，首页、外观与服务商设置导航栏同步生效',
          'Switch to a clean icon-only navigation bar across home, appearance and provider pages')
      )

      this.FeatureListItem(
        $r('sys.symbol.paintbrush_pointed_waveform'),
        this.isDarkMode ? '#A371F7' : '#8250DF',
        this.isDarkMode ? '#24A371F7' : '#148250DF',
        pickLocalizedText('轻薄底栏与细节光影打磨', 'Slimmer Bars & Polished Shadows'),
        pickLocalizedText('降低外观与服务商悬浮底栏高度，聊天页右上角按钮阴影与左上角胶囊保持一致',
          'Slimmer 52vp sub-page bars and matching glass shadows across the chat title bar')
      )
    }
    .width('100%')
  }

  @Builder
  private SlideWorkspaceAndLibraryContent() {
    Column({ space: 9 }) {
      this.FeatureListItem(
        $r('sys.symbol.doc_text'),
        '#E05A1E',
        this.isDarkMode ? '#24FF7A30' : '#14FF7A30',
        pickLocalizedText('知识库新增 PPTX 导入支持', 'PowerPoint (PPTX) in Knowledge Base'),
        pickLocalizedText('可直接导入 .pptx 幻灯片提取内容检索，上传、解析、完成与失败状态一目了然',
          'Import .pptx decks directly into your library with live upload and indexing icons')
      )

      this.FeatureListItem(
        $r('sys.symbol.person_fill'),
        this.themePrimary,
        this.themePrimaryLight,
        pickLocalizedText('子智能体弹窗更直观易读', 'Clearer Subagent Preview Sheet'),
        pickLocalizedText('重新整理子智能体预览页，工具调用过程与回复内容层次清晰，配有角色动效头像',
          'Cleaner layout separating tool calls from final answers with animated role avatars')
      )

      this.FeatureListItem(
        $r('sys.symbol.arrow_down_layer'),
        this.isDarkMode ? '#38BDF8' : '#0284C7',
        this.isDarkMode ? '#2438BDF8' : '#140284C7',
        pickLocalizedText('自动压缩上下文修复与光感状态条', 'Context Compaction Fixes & Glass Bar'),
        pickLocalizedText('修复自动压缩触发与进度条同步问题，压缩状态栏接入沉浸光感材质',
          'Fixed automatic compaction and progress sync with an immersive light-sensing status bar')
      )

      this.FeatureListItem(
        $r('sys.symbol.code_square'),
        this.isDarkMode ? '#3FB950' : '#1A7F37',
        this.isDarkMode ? '#243FB950' : '#161A7F37',
        pickLocalizedText('工作区终端写文件与 Node 修复', 'Workspace Terminal & Node Fixes'),
        pickLocalizedText('修复终端重定向写文件报错并补齐 Node vm 模块，脚本运行与验证更稳定',
          'Fixed shell redirection/heredoc file writes and added a Node vm shim for local scripts')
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
        this.SlideAnimatedIconsContent()
      } else if (index === 2) {
        this.SlideScrollAndNavContent()
      } else {
        this.SlideWorkspaceAndLibraryContent()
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
          pickLocalizedText('全套原生动态图标焕新', 'Animated Icons Everywhere'),
          pickLocalizedText('从对话、知识库到导航与设置，处处都是顺滑原生动效',
            'Smooth GPU animations across chats, library, navigation and settings')
        )
        this.SlidePage(
          2,
          pickLocalizedText('滚动提速与导航栏定制', 'Smoother Lists & Nav Bar'),
          pickLocalizedText('长列表翻滚更跟手，外观新增「组件」页签自由定制导航栏',
            'Faster scrolling and a new Components tab to customize your nav bar')
        )
        this.SlidePage(
          3,
          pickLocalizedText('知识库 PPTX、子智能体与终端修复', 'PPTX, Subagents & Terminal'),
          pickLocalizedText('常用格式更全，协作预览更清晰，压缩与工作区更稳定',
            'PowerPoint import, clearer subagents and reliable compaction & shell')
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
        if (idx === 1) {
          this.iconsSlidePlayTick += 1
        }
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
