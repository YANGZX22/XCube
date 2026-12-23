import { webview } from '@kit.ArkWeb'
import { getAppUiState } from '../state/AppUiState'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'
import { KnowledgeFileType } from '../utils/KnowledgeFileCatalog'
import { NavIconKey } from '../config/NavIconConfig'
import { SettingsIconKey } from '../config/SettingsIconConfig'
import { ConversationIcon } from './ConversationIcon'
import { KnowledgeFileIcon } from './KnowledgeFileIcon'
import { NavIcon } from './NavIcon'
import { SettingsIcon } from './SettingsIcon'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'

export const WHATS_NEW_TARGET_VERSION: string = '2.3.0'
export const WHATS_NEW_SHOWN_TOKEN: string = '2.3.0#1'

const SLIDE_COUNT: number = 4
const SLIDE_DOT_INDICES: number[] = [0, 1, 2, 3]

const INTRO_GROUND_LIGHT: string = '#D8D5CF'
const INTRO_GROUND_DARK: string = '#1A1722'
const INTRO_INK_LIGHT: string = '#2B2731'
const INTRO_INK_DARK: string = '#F2EFF8'
const INTRO_MARK_LIGHT: string = '#62558F'
const INTRO_MARK_DARK: string = '#B9ABE8'
const INTRO_DOT_INACTIVE_LIGHT: string = '#3D2B2731'
const INTRO_DOT_INACTIVE_DARK: string = '#42F2EFF8'

@ComponentV2
export struct WhatsNewSheet {
  @Param versionName: string = WHATS_NEW_TARGET_VERSION
  @Param bottomInsetVp: number = 0
  @Event onClose: () => void = (): void => {}
  @Event onOpenMarkdownRenderer: () => void = (): void => {}

  @Local private currentIndex: number = 0
  @Local private iconsSlidePlayTick: number = 0
  @Local private primaryButtonWidthVp: number = 0
  @Local private isWelcomeWebRevealed: boolean = false
  private swiperController: SwiperController = new SwiperController()
  private welcomeWebController: webview.WebviewController = new webview.WebviewController()
  private isWelcomeWebReady: boolean = false
  private welcomeRevealTimerId: number = -1
  private welcomeFallbackTimerId: number = -1

  aboutToAppear(): void {
    this.welcomeFallbackTimerId = setTimeout((): void => {
      this.welcomeFallbackTimerId = -1
      this.isWelcomeWebRevealed = true
    }, 450)
  }

  aboutToDisappear(): void {
    if (this.welcomeRevealTimerId !== -1) {
      clearTimeout(this.welcomeRevealTimerId)
      this.welcomeRevealTimerId = -1
    }
    if (this.welcomeFallbackTimerId !== -1) {
      clearTimeout(this.welcomeFallbackTimerId)
      this.welcomeFallbackTimerId = -1
    }
    this.runWelcomeScript('window.__welcomeDestroy && window.__welcomeDestroy()')
  }

  private scheduleRevealWelcomeWeb(delayMs: number): void {
    if (this.isWelcomeWebRevealed) {
      return
    }
    if (this.welcomeRevealTimerId !== -1) {
      clearTimeout(this.welcomeRevealTimerId)
    }
    this.welcomeRevealTimerId = setTimeout((): void => {
      this.welcomeRevealTimerId = -1
      if (this.welcomeFallbackTimerId !== -1) {
        clearTimeout(this.welcomeFallbackTimerId)
        this.welcomeFallbackTimerId = -1
      }
      this.isWelcomeWebRevealed = true
    }, delayMs)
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

  private configureWelcomeIntro(replayOnReady: boolean = false): void {
    const safeVersion = this.versionName.trim().length > 0 ? this.versionName.trim() : WHATS_NEW_TARGET_VERSION
    const titleLiteral = JSON.stringify(`XCube ${safeVersion}`)
    const script =
      `window.__welcomeConfigure && window.__welcomeConfigure({` +
      `title: ${titleLiteral}, dark: ${this.isDarkMode ? 'true' : 'false'}, replay: ${replayOnReady ? 'true' : 'false'}})`
    if (!this.isWelcomeWebReady) {
      return
    }
    try {
      this.welcomeWebController.runJavaScript(script).then((): void => {
        if (replayOnReady) {
          this.scheduleRevealWelcomeWeb(60)
        }
      }).catch((): void => {
        if (replayOnReady) {
          this.scheduleRevealWelcomeWeb(60)
        }
      })
    } catch (_error) {
      if (replayOnReady) {
        this.scheduleRevealWelcomeWeb(60)
      }
    }
  }

  private replayWelcomeIntro(): void {
    this.runWelcomeScript('window.__welcomeReplay && window.__welcomeReplay()')
  }

  private syncWelcomePlayback(activeIndex: number): void {
    if (activeIndex === 0) {
      this.runWelcomeScript('window.__welcomePlay && window.__welcomePlay()')
    } else {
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

  private get introGroundColor(): string {
    return this.isDarkMode ? INTRO_GROUND_DARK : INTRO_GROUND_LIGHT
  }

  private get dotInactiveColor(): string {
    if (this.currentIndex === 0) {
      return this.isDarkMode ? INTRO_DOT_INACTIVE_DARK : INTRO_DOT_INACTIVE_LIGHT
    }
    return this.isDarkMode ? '#30FFFFFF' : '#1F000000'
  }

  private get dotActiveColor(): string {
    return this.isDarkMode ? INTRO_MARK_DARK : INTRO_MARK_LIGHT
  }

  private get primaryActionTextColor(): string {
    return this.isDarkMode ? INTRO_MARK_DARK : INTRO_MARK_LIGHT
  }

  private get closeIconColor(): string {
    if (this.currentIndex === 0) {
      return this.isDarkMode ? INTRO_INK_DARK : INTRO_INK_LIGHT
    }
    return this.themeTextPrimary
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

  @Builder
  private WelcomeCoverSlide() {
    Stack({ alignContent: Alignment.TopStart }) {
      Web({ src: $rawfile('welcome-intro.html'), controller: this.welcomeWebController })
        .width('100%')
        .height('100%')
        .backgroundColor(this.introGroundColor)
        .darkMode(this.isDarkMode ? WebDarkMode.On : WebDarkMode.Off)
        .forceDarkAccess(false)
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
          this.configureWelcomeIntro(!this.isWelcomeWebRevealed)
          this.syncWelcomePlayback(this.currentIndex)
        })

      // 遮罩盖住 ArkWeb 首次初始化时的瞬时白底纹理，待深/浅主题与首帧绘制完成后平滑消隐
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.introGroundColor)
        .opacity(this.isWelcomeWebRevealed ? 0 : 1)
        .animation({ duration: 180, curve: Curve.EaseOut })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.introGroundColor)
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
          .fontColor([this.closeIconColor])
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

      Column({ space: 12 }) {
        Row({ space: 6 }) {
          ForEach(SLIDE_DOT_INDICES, (dotIndex: number) => {
            Row()
              .width(this.currentIndex === dotIndex ? 22 : 6)
              .height(6)
              .borderRadius(3)
              .backgroundColor(this.currentIndex === dotIndex ? this.dotActiveColor : this.dotInactiveColor)
              .animation({ duration: 220, curve: Curve.EaseOut })
              .onClick(() => {
                this.swiperController.changeIndex(dotIndex, true)
              })
          }, (dotIndex: number) => `dot_${dotIndex}`)
        }
        .justifyContent(FlexAlign.Center)

        Stack({ alignContent: Alignment.Center }) {
          if (this.primaryButtonWidthVp > 0) {
            InteractiveMaterialButton({
              surfaceWidth: this.primaryButtonWidthVp,
              surfaceHeight: 44,
              cornerRadius: 22,
              buttonType: ButtonType.Capsule,
              interactive: true,
              materialColor: Color.Transparent,
              applyShadow: true,
              accessibilityLabel: this.currentIndex < SLIDE_COUNT - 1
                ? pickLocalizedText('继续', 'Next')
                : pickLocalizedText('开始体验', 'Get Started'),
              onActivate: (): void => {
                this.handlePrimaryAction()
              }
            }) {
              Text(
                this.currentIndex < SLIDE_COUNT - 1
                  ? pickLocalizedText('继续', 'Next')
                  : pickLocalizedText('开始体验', 'Get Started')
              )
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.primaryActionTextColor)
            }
          }
        }
        .width('100%')
        .height(44)
        .clip(false)
        .onSizeChange((_oldSize: SizeOptions, newSize: SizeOptions): void => {
          const w = Number(newSize.width)
          if (Number.isFinite(w) && w > 0 && Math.abs(w - this.primaryButtonWidthVp) > 0.1) {
            this.primaryButtonWidthVp = w
          }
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
