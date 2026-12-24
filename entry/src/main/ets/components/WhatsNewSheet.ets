import { webview } from '@kit.ArkWeb'
import { FIRST_STORY_BACKGROUND_DESIGN } from '../config/ChatBackgroundPresets'
import { DittoMood } from '../models/DittoModels'
import { getThemeService } from '../services/ThemeService'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { showToast } from '../utils/ToastUtil'
import { shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'
import { DittoAvatar } from './ditto/DittoAvatar'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'

export const WHATS_NEW_TARGET_VERSION: string = '2.3.0'
export const WHATS_NEW_SHOWN_TOKEN: string = '2.3.0#2'

const SLIDE_COUNT: number = 5
const SLIDE_DOT_INDICES: number[] = [0, 1, 2, 3, 4]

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
  @Event onMounted: () => void = (): void => {}
  @Event onClose: () => void = (): void => {}
  @Event onComplete: () => void = (): void => {}
  @Event onOpenMarkdownRenderer: () => void = (): void => {}

  @Local private currentIndex: number = 0
  @Local private dittoSlidePlayTick: number = 0
  @Local private isApplyingStoryTheme: boolean = false
  @Local private primaryButtonWidthVp: number = 0
  @Local private isWelcomeWebRevealed: boolean = false
  private swiperController: SwiperController = new SwiperController()
  private welcomeWebController: webview.WebviewController = new webview.WebviewController()
  private isWelcomeWebReady: boolean = false
  private welcomeRevealTimerId: number = -1
  private welcomeFallbackTimerId: number = -1

  aboutToAppear(): void {
    this.onMounted()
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

  private get themeTextTertiary(): string {
    return getAppUiState().themeTextTertiary
  }

  private get themeSurface(): string {
    return getAppUiState().themeSurface
  }

  private get elevatedCardColor(): string {
    if (shouldUseWrappedMaterial()) {
      return this.isDarkMode ? '#22FFFFFF' : '#E0FFFFFF'
    }
    return this.themeSurface
  }

  private get hairlineBorderColor(): string {
    return this.isDarkMode ? '#2AFFFFFF' : '#16000000'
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
      return Math.min(Math.max(470, Math.floor(windowHeight * 0.84)), target)
    }
    return target
  }

  private get isCompactHeight(): boolean {
    return this.sheetHeightVp < 520
  }

  private get heroStageHeightVp(): number {
    return this.isCompactHeight ? 138 : 164
  }

  private get bottomFooterPaddingVp(): number {
    return Math.max(16, this.bottomInsetVp + 10)
  }

  private get isFirstStoryApplied(): boolean {
    return getAppUiState().chatBackgroundDesign === FIRST_STORY_BACKGROUND_DESIGN
  }

  private applyFirstStoryTheme(): void {
    if (this.isApplyingStoryTheme) {
      return
    }
    this.isApplyingStoryTheme = true
    getThemeService().setChatBackgroundDesign(FIRST_STORY_BACKGROUND_DESIGN).then((): void => {
      this.isApplyingStoryTheme = false
      showToast(
        this.getUIContext(),
        pickLocalizedText('已装扮「剪纸星夜」故事主题', 'Applied Cut Stars story theme')
      )
    }).catch((): void => {
      this.isApplyingStoryTheme = false
    })
  }

  @Builder
  private StoryFanCard(
    rawPath: string,
    cardWidth: number,
    cardHeight: number,
    offsetX: number,
    offsetY: number,
    angleDeg: number,
    cropAlignment: Alignment,
    elevated: boolean
  ) {
    Stack({ alignContent: cropAlignment }) {
      Image($rawfile(rawPath))
        .width('100%')
        .height(cardHeight * 1.45)
        .objectFit(ImageFit.Cover)
    }
    .width(cardWidth)
    .height(cardHeight)
    .borderRadius(16)
    .clip(true)
    .border({
      width: elevated ? 1 : 0.7,
      color: this.isDarkMode ? '#38FFFFFF' : '#66FFFFFF'
    })
    .shadow({
      radius: elevated ? 22 : 14,
      color: this.isDarkMode ? '#52000000' : '#24000000',
      offsetX: 0,
      offsetY: elevated ? 8 : 5
    })
    .rotate({ angle: angleDeg })
    .translate({ x: offsetX, y: offsetY })
  }

  @Builder
  private StoryThemesHero() {
    Stack({ alignContent: Alignment.Center }) {
      this.StoryFanCard(
        this.isDarkMode
          ? 'chat-backgrounds/horizon/first-light-portrait-dark.webp'
          : 'chat-backgrounds/horizon/first-light-portrait-light.webp',
        this.isCompactHeight ? 74 : 84,
        this.isCompactHeight ? 98 : 112,
        this.isCompactHeight ? -68 : -78,
        10,
        -8,
        Alignment.Bottom,
        false
      )

      this.StoryFanCard(
        this.isDarkMode
          ? 'chat-backgrounds/garden/olive-branch-portrait-dark.webp'
          : 'chat-backgrounds/garden/olive-branch-portrait-light.webp',
        this.isCompactHeight ? 74 : 84,
        this.isCompactHeight ? 98 : 112,
        this.isCompactHeight ? 68 : 78,
        10,
        8,
        Alignment.Top,
        false
      )

      this.StoryFanCard(
        this.isDarkMode
          ? 'chat-backgrounds/stars/cut-stars-portrait-dark.webp'
          : 'chat-backgrounds/stars/cut-stars-portrait-light.webp',
        this.isCompactHeight ? 90 : 104,
        this.isCompactHeight ? 118 : 136,
        0,
        -4,
        0,
        Alignment.Bottom,
        true
      )
    }
    .width('100%')
    .height(this.heroStageHeightVp)
    .clip(false)
  }

  @Builder
  private DittoHero() {
    Stack({ alignContent: Alignment.Center }) {
      Circle()
        .width(this.isCompactHeight ? 128 : 148)
        .height(this.isCompactHeight ? 128 : 148)
        .fill(withColorAlpha(this.themePrimary, this.isDarkMode ? '16' : '0E'))

      Circle()
        .width(this.isCompactHeight ? 98 : 114)
        .height(this.isCompactHeight ? 98 : 114)
        .fill(withColorAlpha(this.themePrimary, this.isDarkMode ? '22' : '16'))
        .stroke(withColorAlpha(this.themePrimary, this.isDarkMode ? '40' : '28'))
        .strokeWidth(0.8)

      DittoAvatar({
        avatarSize: this.isCompactHeight ? 74 : 86,
        mood: DittoMood.AWAKE,
        circle: true,
        animateOnAppear: true,
        blink: true,
        playTick: this.dittoSlidePlayTick
      })
    }
    .width('100%')
    .height(this.heroStageHeightVp)
    .onClick((): void => {
      this.dittoSlidePlayTick += 1
    })
  }

  @Builder
  private ChatAndShareHero() {
    Stack({ alignContent: Alignment.Center }) {
      // 后层柔和叠影卡，呈现纸感长图与跨对话串联层次
      Column()
        .width(this.isCompactHeight ? 184 : 204)
        .height(this.isCompactHeight ? 104 : 118)
        .borderRadius(18)
        .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '18' : '10'))
        .border({ width: 0.7, color: withColorAlpha(this.themePrimary, this.isDarkMode ? '34' : '24') })
        .rotate({ angle: -4 })
        .translate({ x: -10, y: 6 })

      // 前层极简编辑社卡片预览
      Column({ space: 10 }) {
        Row({ space: 7 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.link'))
              .fontSize(12)
              .fontColor([this.themePrimary])
          }
          .width(24)
          .height(24)
          .borderRadius(8)
          .backgroundColor(this.themePrimaryLight)

          Row()
            .width(86)
            .height(7)
            .borderRadius(4)
            .backgroundColor(this.isDarkMode ? '#40FFFFFF' : '#26000000')

          Blank()

          SymbolGlyph($r('sys.symbol.pin_fill'))
            .fontSize(12)
            .fontColor([this.themePrimary])
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        // 模拟纸感长图内的主题引用条
        Row({ space: 8 }) {
          Column()
            .width(2.5)
            .height(26)
            .borderRadius(2)
            .backgroundColor(this.themePrimary)

          Column({ space: 6 }) {
            Row()
              .width('88%')
              .height(6)
              .borderRadius(3)
              .backgroundColor(this.isDarkMode ? '#33FFFFFF' : '#1E000000')
            Row()
              .width('64%')
              .height(6)
              .borderRadius(3)
              .backgroundColor(this.isDarkMode ? '#22FFFFFF' : '#14000000')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ left: 8, right: 8, top: 7, bottom: 7 })
        .borderRadius(10)
        .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '18' : '0D'))

        Row({ space: 6 }) {
          Row()
            .width(44)
            .height(5)
            .borderRadius(3)
            .backgroundColor(this.isDarkMode ? '#24FFFFFF' : '#14000000')
          Blank()
          SymbolGlyph($r('sys.symbol.share'))
            .fontSize(12)
            .fontColor([this.themeTextTertiary])
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width(this.isCompactHeight ? 196 : 218)
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .borderRadius(18)
      .backgroundColor(this.elevatedCardColor)
      .border({ width: 0.8, color: this.hairlineBorderColor })
      .shadow({
        radius: 20,
        color: this.isDarkMode ? '#4A000000' : '#1C000000',
        offsetX: 0,
        offsetY: 8
      })
      .translate({ x: 4, y: -2 })
    }
    .width('100%')
    .height(this.heroStageHeightVp)
    .clip(false)
  }

  @Builder
  private OrbMedallion(
    icon: Resource,
    orbSize: number,
    iconSize: number,
    accent: string,
    offsetX: number,
    offsetY: number,
    elevated: boolean
  ) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(icon)
        .fontSize(iconSize)
        .fontColor([accent])
    }
    .width(orbSize)
    .height(orbSize)
    .borderRadius(orbSize / 2)
    .backgroundColor(this.elevatedCardColor)
    .border({
      width: elevated ? 1 : 0.7,
      color: withColorAlpha(accent, this.isDarkMode ? '48' : '30')
    })
    .shadow({
      radius: elevated ? 22 : 14,
      color: this.isDarkMode ? '#48000000' : '#1A000000',
      offsetX: 0,
      offsetY: elevated ? 8 : 5
    })
    .translate({ x: offsetX, y: offsetY })
  }

  @Builder
  private SkillsAndSyncHero() {
    Stack({ alignContent: Alignment.Center }) {
      Circle()
        .width(this.isCompactHeight ? 116 : 134)
        .height(this.isCompactHeight ? 116 : 134)
        .fill(withColorAlpha(this.themePrimary, this.isDarkMode ? '14' : '0B'))

      this.OrbMedallion(
        $r('sys.symbol.folder_fill'),
        this.isCompactHeight ? 48 : 54,
        this.isCompactHeight ? 20 : 22,
        this.isDarkMode ? '#3FB950' : '#1A7F37',
        this.isCompactHeight ? -68 : -78,
        14,
        false
      )

      this.OrbMedallion(
        $r('sys.symbol.externaldrive_fill'),
        this.isCompactHeight ? 48 : 54,
        this.isCompactHeight ? 20 : 22,
        this.isDarkMode ? '#38BDF8' : '#0284C7',
        this.isCompactHeight ? 68 : 78,
        -10,
        false
      )

      this.OrbMedallion(
        $r('sys.symbol.wand_and_stars'),
        this.isCompactHeight ? 66 : 74,
        this.isCompactHeight ? 28 : 32,
        this.themePrimary,
        0,
        -2,
        true
      )
    }
    .width('100%')
    .height(this.heroStageHeightVp)
    .clip(false)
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
  private EditorialSlide(
    index: number,
    eyebrow: string,
    headline: string,
    summary: string,
    whisperTags: string
  ) {
    Column() {
      Column({ space: this.isCompactHeight ? 16 : 22 }) {
        if (index === 1) {
          this.StoryThemesHero()
        } else if (index === 2) {
          this.DittoHero()
        } else if (index === 3) {
          this.ChatAndShareHero()
        } else {
          this.SkillsAndSyncHero()
        }

        Column({ space: 8 }) {
          Text(eyebrow)
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .letterSpacing(1.2)
            .fontColor(this.dotActiveColor)
            .textAlign(TextAlign.Center)
            .maxLines(1)

          Text(headline)
            .fontSize(this.isCompactHeight ? 20 : 22)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.themeTextPrimary)
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(summary)
            .fontSize(13.5)
            .lineHeight(21)
            .fontColor(this.themeTextSecondary)
            .textAlign(TextAlign.Center)
            .constraintSize({ maxWidth: 296 })
            .margin({ top: 2 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)

        if (index === 1) {
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Row({ space: 5 }) {
              SymbolGlyph(this.isFirstStoryApplied
                ? $r('sys.symbol.checkmark_circle_fill')
                : $r('sys.symbol.wand_and_stars'))
                .fontSize(13)
                .fontColor([this.isFirstStoryApplied ? this.themePrimary : '#FFFFFF'])

              Text(this.isFirstStoryApplied
                ? pickLocalizedText('已装扮「剪纸星夜」', 'Cut Stars Applied')
                : pickLocalizedText('一键装扮「剪纸星夜」', 'Try Cut Stars Theme'))
                .fontSize(12.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.isFirstStoryApplied ? this.themePrimary : '#FFFFFF')
                .maxLines(1)
            }
            .padding({ left: 14, right: 15 })
          }
          .height(34)
          .backgroundColor(this.isFirstStoryApplied ? this.themePrimaryLight : this.themePrimary)
          .enabled(!this.isApplyingStoryTheme)
          .onClick((): void => {
            this.applyFirstStoryTheme()
          })
        } else if (whisperTags.length > 0) {
          Text(whisperTags)
            .fontSize(11.5)
            .fontColor(this.themeTextTertiary)
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({
      left: 24,
      right: 24,
      top: 52,
      bottom: 88 + this.bottomFooterPaddingVp
    })
  }

  private handlePrimaryAction(): void {
    if (this.currentIndex < SLIDE_COUNT - 1) {
      this.swiperController.showNext()
    } else {
      this.onComplete()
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

      Blank().layoutWeight(1)

      if (this.currentIndex > 0) {
        Text(`v${this.versionName}`)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themeTextTertiary)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius(999)
          .backgroundColor(this.isDarkMode ? '#14FFFFFF' : '#0A000000')
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseOut }))
      }
    }
    .width('100%')
    .height(52)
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

        this.EditorialSlide(
          1,
          pickLocalizedText('故事主题 · 字体', 'STORIES & TYPOGRAPHY'),
          pickLocalizedText('十二幅故事，伴你落笔', 'Twelve Stories, Framed in Calm'),
          pickLocalizedText(
            '全新故事主题、每日一言与自定义字体，\n让每次打开都有恰到好处的留白与温度。',
            'Illustrated themes, daily quotes, and custom fonts\nthat give every blank page warmth and space.'
          ),
          ''
        )

        this.EditorialSlide(
          2,
          pickLocalizedText('主动式 AI 伙伴', 'MEET DITTO'),
          pickLocalizedText('认识 Ditto，安静守望', 'Quietly Looking Out for You'),
          pickLocalizedText(
            '持续跟进关心的事、定时轻声提醒，\n严格只读不越界，到了关键节点再出现。',
            'Follows what matters and nudges right on time —\nstrictly read-only, never in your way.'
          ),
          pickLocalizedText('AI 关照  ·  简单提醒  ·  倒计时', 'AI Care  ·  Reminders  ·  Timers')
        )

        this.EditorialSlide(
          3,
          pickLocalizedText('串联 · 分享', 'CHATS & SHARING'),
          pickLocalizedText('串联灵感，体面分享', 'Link Thoughts, Share with Grace'),
          pickLocalizedText(
            '置顶重要话题、跨对话按需深度引用，\n一键生成质感纸感长图与纯净文本。',
            'Pin key threads, reference past chats on demand,\nand export clean editorial long cards.'
          ),
          pickLocalizedText('置顶对话  ·  深度链接  ·  纸感长图', 'Pin Chats  ·  Deep Links  ·  Long Cards')
        )

        this.EditorialSlide(
          4,
          pickLocalizedText('技能 · 同步', 'SKILLS & SYNC'),
          pickLocalizedText('技能自生长，数据全同步', 'Open Skills, Complete Sync'),
          pickLocalizedText(
            'AI 可联网发现并导入新 Skill，\n全量同步现已完整覆盖知识库与工作区。',
            'Let AI discover and import web Skills,\nwith full sync across Library and Workspace.'
          ),
          pickLocalizedText('Skill 发现  ·  Skill Tree  ·  v2.0 同步', 'Skill Discovery  ·  Skill Tree  ·  v2.0 Sync')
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
        if (idx === 2) {
          this.dittoSlidePlayTick += 1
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
        left: 20,
        right: 20,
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
