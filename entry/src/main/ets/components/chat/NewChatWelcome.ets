import {
  ChatBackgroundPreset,
  ChatBackgroundQuietBox,
  getChatBackgroundPreset
} from '../../config/ChatBackgroundPresets'
import { VisualEffectsMode } from '../../models/ThemeColors'
import { DailySayingItem, getDailySayingService } from '../../services/DailySayingService'
import { getAppUiState } from '../../state/AppUiState'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { isChineseAppLanguage } from '../../utils/LocalizedTextUtils'
import {
  ensureManuscriptFonts,
  MANUSCRIPT_BODY_FONT,
  MANUSCRIPT_HEADING_FONT
} from '../../utils/ManuscriptVisualUtils'

export function getNewChatGreeting(openedAt: Date, variant: number, greetingName: string): Resource {
  const name = greetingName.trim()
  const chinese = isChineseAppLanguage()
  const suffix = name === '' ? '' : (chinese ? `，${name}` : `, ${name}`)
  const vocative = name !== '' && chinese ? `${name}，` : suffix
  const hour = openedAt.getHours()
  let choices: Resource[]
  if (hour < 5 || hour >= 22) {
    choices = [$r('app.string.welcome_late', suffix), $r('app.string.welcome_late_idea', suffix),
      $r('app.string.welcome_late_note', vocative), $r('app.string.welcome_late_company', suffix)]
  } else if (hour < 11) {
    choices = [$r('app.string.welcome_morning', suffix), $r('app.string.welcome_morning_idea', vocative),
      $r('app.string.welcome_morning_plan', vocative), $r('app.string.welcome_morning_read', suffix)]
  } else if (hour < 14) {
    choices = [$r('app.string.welcome_noon', suffix), $r('app.string.welcome_noon_break', suffix),
      $r('app.string.welcome_noon_catchup', suffix), $r('app.string.welcome_noon_next', vocative)]
  } else if (hour < 18) {
    choices = [$r('app.string.welcome_afternoon', suffix), $r('app.string.welcome_coffee', vocative),
      $r('app.string.welcome_afternoon_hand', suffix), $r('app.string.welcome_afternoon_detour', vocative)]
  } else {
    choices = [$r('app.string.welcome_evening', suffix), $r('app.string.welcome_evening_story', vocative),
      $r('app.string.welcome_evening_keep', vocative), $r('app.string.welcome_evening_tomorrow', suffix)]
  }
  choices.push($r('app.string.welcome_idea', vocative), $r('app.string.welcome_curious', suffix),
    $r('app.string.welcome_make', vocative))
  const weekend = openedAt.getDay() === 0 || openedAt.getDay() === 6
  choices.push(weekend ? $r('app.string.welcome_weekend', suffix) : $r('app.string.welcome_start', vocative))
  choices.push(weekend ? $r('app.string.welcome_weekend_project', vocative) : $r('app.string.welcome_weekday_pick', vocative))
  return choices[Math.floor(variant * choices.length)]
}

interface ResolvedQuoteBoxFrame {
  left: number
  top: number
  width: number
  height: number
}

@ComponentV2
export struct NewChatWelcome {
  @Require @Param openedAt: Date
  @Require @Param variant: number
  @Param greetingName: string = ''
  @Param topInset: number = 0
  @Param bottomInset: number = 0

  @Local private containerWidthVp: number = 0
  @Local private containerHeightVp: number = 0
  @Local private dynamicSaying: DailySayingItem | null = null
  private sayingLoadEpoch: number = 0

  @Computed
  private get activeChatBackgroundDesign(): string {
    const uiState = getAppUiState()
    return uiState.visualEffectsMode === VisualEffectsMode.MANUSCRIPT ? '' : uiState.chatBackgroundDesign
  }

  @Computed
  private get dynamicDailySayingEnabled(): boolean {
    return getAppUiState().dynamicDailySayingEnabled
  }

  aboutToAppear(): void {
    ensureManuscriptFonts()
    if (this.activeChatBackgroundDesign !== '' && this.dynamicDailySayingEnabled) {
      this.dynamicSaying = getDailySayingService().getCachedDailySayingSync()
      void this.loadDynamicDailySaying()
    }
  }

  @Monitor('activeChatBackgroundDesign', 'dynamicDailySayingEnabled')
  private onQuoteModeChanged(): void {
    if (this.activeChatBackgroundDesign !== '' && this.dynamicDailySayingEnabled) {
      const cached = getDailySayingService().getCachedDailySayingSync()
      if (cached !== null) {
        this.dynamicSaying = cached
      }
      void this.loadDynamicDailySaying()
    } else if (!this.dynamicDailySayingEnabled) {
      this.sayingLoadEpoch += 1
      this.dynamicSaying = null
    }
  }

  private async loadDynamicDailySaying(): Promise<void> {
    const epoch = ++this.sayingLoadEpoch
    const item = await getDailySayingService().getDailySaying(false)
    if (epoch !== this.sayingLoadEpoch) {
      return
    }
    if (item !== null) {
      this.dynamicSaying = item
    }
  }

  private getActivePreset(): ChatBackgroundPreset | undefined {
    return getChatBackgroundPreset(this.activeChatBackgroundDesign)
  }

  private getQuoteText(preset: ChatBackgroundPreset): string {
    if (this.dynamicDailySayingEnabled && this.dynamicSaying !== null && this.dynamicSaying.content !== '') {
      return this.dynamicSaying.content
    }
    return preset.quote.text
  }

  private getQuoteAttribution(preset: ChatBackgroundPreset): string {
    if (this.dynamicDailySayingEnabled && this.dynamicSaying !== null && this.dynamicSaying.content !== '') {
      return this.dynamicSaying.attribution
    }
    return preset.quote.by
  }

  private getQuoteFontSize(text: string): number {
    if (text.length > 64) {
      return 18
    }
    if (text.length > 36) {
      return 20
    }
    return 23
  }

  private resolveQuietBoxFrame(preset: ChatBackgroundPreset): ResolvedQuoteBoxFrame | null {
    const uiState = getAppUiState()
    const w = this.containerWidthVp > 0 ? this.containerWidthVp : uiState.windowWidthVp
    // 输入法抬起时 KeyboardAvoidMode.RESIZE 会压缩容器高度，但 windowHeightVp 保持不变；
    // 按稳定全屏高度定位留白区，确保每日一言与背景插画始终严丝合缝、不随键盘上移。
    const h = uiState.windowHeightVp > 0
      ? Math.max(uiState.windowHeightVp, this.containerHeightVp)
      : this.containerHeightVp
    if (w <= 0 || h <= 0) {
      return null
    }
    const isLandscape = w > h
    const box: ChatBackgroundQuietBox = isLandscape ? preset.landscapeQuiet : preset.portraitQuiet
    const horizontalMargin = 20
    const rawWidth = Math.max(200, w * box.w)
    const width = Math.min(rawWidth, Math.max(160, w - horizontalMargin * 2))
    const rawLeft = w * box.x
    const left = Math.max(horizontalMargin, Math.min(rawLeft, w - horizontalMargin - width))

    const safeTop = this.topInset + 16
    const safeBottom = Math.max(safeTop + 88, h - this.bottomInset - 16)
    const rawTop = h * box.y
    const rawHeight = Math.max(92, h * box.h)
    const top = Math.max(safeTop, Math.min(rawTop, safeBottom - 88))
    const height = Math.max(88, Math.min(rawHeight, safeBottom - top))

    return {
      left: left,
      top: top,
      width: width,
      height: height
    }
  }

  @Builder
  private QuoteBody(preset: ChatBackgroundPreset) {
    Column({ space: 10 }) {
      Text(this.getQuoteText(preset))
        .fontFamily(MANUSCRIPT_HEADING_FONT)
        .fontSize(this.getQuoteFontSize(this.getQuoteText(preset)))
        .lineHeight(this.getQuoteFontSize(this.getQuoteText(preset)) + 10)
        .fontWeight(FontWeight.Medium)
        .fontColor(getAppUiState().themeTextPrimary)
        .textAlign(TextAlign.Center)
        .maxLines(5)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      if (this.getQuoteAttribution(preset) !== '') {
        Text(`— ${this.getQuoteAttribution(preset)}`)
          .fontFamily(MANUSCRIPT_BODY_FONT)
          .fontSize(13)
          .lineHeight(19)
          .fontColor(withColorAlpha(getAppUiState().themeTextPrimary, 'B3'))
          .textAlign(TextAlign.Center)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private IllustratedQuoteWelcome(preset: ChatBackgroundPreset) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.resolveQuietBoxFrame(preset) !== null) {
        Column() {
          this.QuoteBody(preset)
        }
        .width(this.resolveQuietBoxFrame(preset)!.width)
        .height(this.resolveQuietBoxFrame(preset)!.height)
        .position({
          x: this.resolveQuietBoxFrame(preset)!.left,
          y: this.resolveQuietBoxFrame(preset)!.top
        })
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        Column() {
          this.QuoteBody(preset)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 28, right: 28, top: this.topInset, bottom: this.bottomInset })
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .onSizeChange((_old: SizeOptions, size: SizeOptions): void => {
      const nextW = Number(size.width)
      const nextH = Number(size.height)
      if (Math.abs(nextW - this.containerWidthVp) > 1) {
        this.containerWidthVp = nextW
      }
      if (Math.abs(nextH - this.containerHeightVp) > 1) {
        this.containerHeightVp = nextH
      }
    })
    .hitTestBehavior(HitTestMode.None)
  }

  build() {
    if (this.getActivePreset() !== undefined) {
      this.IllustratedQuoteWelcome(this.getActivePreset()!)
    } else {
      Column({ space: 12 }) {
        Image($r('app.media.welcome_cube'))
          .width(64).height(64).objectFit(ImageFit.Contain)
          .accessibilityLevel('no')
        Text(getNewChatGreeting(this.openedAt, this.variant, this.greetingName))
          .fontFamily(MANUSCRIPT_HEADING_FONT)
          .fontSize(27).fontWeight(FontWeight.Medium)
          .fontColor(getAppUiState().themeTextPrimary)
          .textAlign(TextAlign.Center)
          .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%').height('100%')
      .padding({ left: 24, right: 24, top: this.topInset, bottom: this.bottomInset })
      .justifyContent(FlexAlign.Center)
      .hitTestBehavior(HitTestMode.None)
    }
  }
}
