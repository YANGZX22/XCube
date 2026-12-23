import { SegmentButtonV2Items } from '@kit.ArkUI'
import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode } from '@kit.UIDesignKit'
import { USAGE_CONTENT_HORIZONTAL_INSET, UsagePeriod, UsageRangePanel } from '../components/UsageRangePanel'
import { ImmersiveSegmentButton, IMMERSIVE_SEGMENT_TALL_HEIGHT } from '../components/settings/ImmersiveSegmentButton'
import { SETTINGS_COMPACT_TITLE_HEIGHT, SettingsCompactTitleBarContent } from '../components/settings/SettingsCompactPageHeader'
import { getAppUiState } from '../state/AppUiState'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import {
  buildHdsTopNavigationTitleBarOptionsForPage,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'
import { getSettingsPageContentMaxWidth } from '../utils/SettingsPageLayoutHelper'
import { UsageRange } from '../utils/UsageActivityUtils'

let usageStatsPagePathStack: NavPathStack | null = null

@Entry
@ComponentV2
struct UsageStatsPage {
  private readonly asOfMs: number = Date.now()
  private readonly periods: UsagePeriod[] = [
    new UsagePeriod(UsageRange.WEEK, this.asOfMs),
    new UsagePeriod(UsageRange.MONTH, this.asOfMs),
    new UsagePeriod(UsageRange.ALL, this.asOfMs)
  ]
  private readonly rangeItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.usage_stats_range_week') },
    { text: $r('app.string.usage_stats_range_month') },
    { text: $r('app.string.usage_stats_range_all') }
  ])
  private readonly pager: SwiperController = new SwiperController()
  @Local private activeIndex: number = 0
  @Local private calendarTouching: boolean = false
  @Local private byAssistant: boolean = false
  @Local private segmentHeight: number = IMMERSIVE_SEGMENT_TALL_HEIGHT

  private get contentMaxWidth(): number {
    const app = getAppUiState()
    return getSettingsPageContentMaxWidth(app.layoutSizeClass, app.windowWidthVp,
      app.settingsDetailPresentationMode, app.windowHeightVp)
  }

  private get segmentTopInset(): number {
    return this.getUIContext().px2vp(getAppUiState().topAvoidHeight) + SETTINGS_COMPACT_TITLE_HEIGHT + 4
  }

  aboutToAppear(): void {
    this.periods[this.activeIndex].load()
  }

  private selectPeriod(index: number): void {
    if (index === this.activeIndex || index < 0 || index >= this.periods.length) return
    this.activeIndex = index
    this.periods[index].load()
    this.pager.changeIndex(index, true)
  }

  private getTitleBarOptions(): HdsNavigationTitleBarOptions {
    const app = getAppUiState()
    return buildHdsTopNavigationTitleBarOptionsForPage(app.materialType, app.materialLevel,
      app.windowWidthVp, app.windowHeightVp, (): void => this.TitleContent(), [], this)
  }

  @Builder
  private TitleContent() {
    SettingsCompactTitleBarContent({
      title: $r('app.string.settings_usage_stats'),
      onBack: (): void => {
        if (usageStatsPagePathStack !== null && usageStatsPagePathStack.size() > 0) usageStatsPagePathStack.pop()
      }
    })
  }

  build() {
    HdsNavigation() {
      Stack({ alignContent: Alignment.Top }) {
        Swiper(this.pager) {
          ForEach(this.periods, (period: UsagePeriod, index: number) => {
            UsageRangePanel({
              period, active: this.activeIndex === index, maxWidth: this.contentMaxWidth,
              topInset: this.segmentTopInset + this.segmentHeight + 12,
              bottomInset: this.getUIContext().px2vp(getAppUiState().bottomAvoidHeight),
              byAssistant: this.byAssistant,
              onGroupChange: (value: boolean): void => { this.byAssistant = value },
              onCalendarTouch: (touching: boolean): void => { this.calendarTouching = touching }
            })
          }, (period: UsagePeriod): string => period.range)
        }
        .width('100%')
        .height('100%')
        .loop(false)
        .indicator(false)
        .cachedCount(2)
        .duration(280)
        .disableSwipe(this.calendarTouching)
        .onAnimationStart((_from: number, to: number): void => { this.periods[to]?.load() })
        .onChange((index: number): void => {
          this.activeIndex = index
          this.calendarTouching = false
          this.periods[index].load()
        })

        ImmersiveSegmentButton({
          items: this.rangeItems, selectedIndex: this.activeIndex, accentIndicator: true, selectedFontWeight: FontWeight.Bold,
          segmentHeight: IMMERSIVE_SEGMENT_TALL_HEIGHT,
          onSelectIndex: (index: number): void => this.selectPeriod(index)
        })
          .width(`calc(100% - ${2 * USAGE_CONTENT_HORIZONTAL_INSET}vp)`)
          .constraintSize({ maxWidth: this.contentMaxWidth - 2 * USAGE_CONTENT_HORIZONTAL_INSET })
          .margin({ top: this.segmentTopInset })
          .onSizeChange((_previous: SizeOptions, current: SizeOptions): void => {
            const height = Number(current.height)
            if (height > 0 && height !== this.segmentHeight) this.segmentHeight = height
          })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppPageBackgroundColor())
    .titleBar(this.getTitleBarOptions())
    .titleMode(HdsNavigationTitleMode.MINI)
    .systemBarStyle({ statusBarContentColor: getHdsStatusBarContentColor() },
      { statusBarContentColor: getHdsStatusBarContentColor() })
    .hideBackButton(shouldUseDrawnNavigation())
    .hideToolBar(true)
    .mode(NavigationMode.Stack)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
  }
}

@Builder
export function UsageStatsPageBuilder(name: string, param: Object) {
  NavDestination() {
    Stack() {
      AppThemeBackgroundLayer()
      UsageStatsPage()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    usageStatsPagePathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (usageStatsPagePathStack !== null && usageStatsPagePathStack.size() > 0) {
      usageStatsPagePathStack.pop()
    }
    return true
  })
}
