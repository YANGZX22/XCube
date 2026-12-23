import { common } from '@kit.AbilityKit'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode } from '@kit.UIDesignKit'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../components/ImmersiveListSurface'
import { SETTINGS_COMPACT_TITLE_HEIGHT, SettingsCompactTitleBarContent } from '../components/settings/SettingsCompactPageHeader'
import { SETTINGS_HEADING_CONTENT_GAP } from '../components/settings/SettingsTypography'
import {
  AppStorageSnapshot,
  buildStorageBarSegments,
  collectAppStorageSnapshot,
  formatBytesAsMB,
  formatStorageSize,
  StorageBarSegment,
  StorageCategoryItem
} from '../services/AppStorageStatsService'
import { getAppUiState } from '../state/AppUiState'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import {
  buildHdsTopNavigationTitleBarOptionsForPage,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { getSettingsPageContentMaxWidth } from '../utils/SettingsPageLayoutHelper'

const TAG = 'StorageSpacePage'
let storageSpacePagePathStack: NavPathStack | null = null

@Entry
@ComponentV2
struct StorageSpacePage {
  @Local isLoading: boolean = false
  @Local snapshot: AppStorageSnapshot = new AppStorageSnapshot()
  @Local barSegments: StorageBarSegment[] = []
  private scroller: Scroller = new Scroller()

  private get topAvoidHeight(): number {
    return getAppUiState().topAvoidHeight
  }
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themeDivider(): string {
    return getAppUiState().themeDivider
  }
  private get layoutSizeClass(): string {
    return getAppUiState().layoutSizeClass
  }
  private get windowWidthVp(): number {
    return getAppUiState().windowWidthVp
  }
  private get windowHeightVp(): number {
    return getAppUiState().windowHeightVp
  }
  private get settingsDetailPresentationMode(): string {
    return getAppUiState().settingsDetailPresentationMode
  }
  private get materialType(): number {
    return getAppUiState().materialType
  }
  private get materialLevel(): number {
    return getAppUiState().materialLevel
  }

  aboutToAppear(): void {
    this.refreshStats()
  }

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  private getContentMaxWidth(): number {
    return getSettingsPageContentMaxWidth(
      this.layoutSizeClass,
      this.windowWidthVp,
      this.settingsDetailPresentationMode,
      this.windowHeightVp
    )
  }

  private getContentTopPadding(): number {
    return this.px2vp(this.topAvoidHeight) + SETTINGS_COMPACT_TITLE_HEIGHT + 8
  }

  private handleBack(): void {
    if (storageSpacePagePathStack !== null && storageSpacePagePathStack.size() > 0) {
      storageSpacePagePathStack.pop()
    }
  }

  private getTitleBarOptions(): HdsNavigationTitleBarOptions {
    return buildHdsTopNavigationTitleBarOptionsForPage(
      this.materialType,
      this.materialLevel,
      this.windowWidthVp,
      this.windowHeightVp,
      (): void => this.TitleStackBuilder(),
      [],
      this
    )
  }

  private applySnapshot(next: AppStorageSnapshot): void {
    this.snapshot = next
    this.barSegments = buildStorageBarSegments(next.categories)
  }

  private refreshStats(): void {
    if (this.isLoading) {
      return
    }
    const hostContext = this.getUIContext().getHostContext()
    if (!hostContext) {
      return
    }
    this.isLoading = true
    collectAppStorageSnapshot(hostContext as common.Context)
      .then((next: AppStorageSnapshot): void => {
        this.applySnapshot(next)
      })
      .catch((error: Object): void => {
        hilog.error(0x0000, TAG, 'Collect storage stats failed: %{public}s', `${error}`)
      })
      .finally((): void => {
        this.isLoading = false
      })
  }

  private getShareText(bytes: number): string {
    const total = this.snapshot.totalBytes
    if (total <= 0 || bytes <= 0) {
      return '0%'
    }
    const percent = (bytes / total) * 100
    if (percent < 0.1) {
      return '<0.1%'
    }
    return `${percent.toFixed(1)}%`
  }

  @Builder
  private TitleStackBuilder() {
    SettingsCompactTitleBarContent({
      title: $r('app.string.about_storage_space'),
      onBack: () => {
        this.handleBack()
      }
    })
  }

  @Builder
  private SectionTitle(title: ResourceStr) {
    Text(title)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_caption'))
      .textAlign(TextAlign.Start)
      .padding({ bottom: SETTINGS_HEADING_CONTENT_GAP })
      .width('100%')
  }

  @Builder
  private OverviewCard() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: 14 }) {
        Row() {
          Column({ space: 4 }) {
            Text(pickLocalizedText('XCube 总占用', 'Total Storage'))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_caption'))

            Text(this.isLoading && this.snapshot.measuredAt === 0
              ? '--'
              : formatStorageSize(this.snapshot.totalBytes))
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor(getAppUiState().themeTextPrimary)
              .fontFeature('tnum')
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Column({ space: 2 }) {
            Text(pickLocalizedText('可清理缓存', 'Cache'))
              .fontSize(11)
              .fontColor($r('app.color.text_caption'))
            Text(this.isLoading && this.snapshot.measuredAt === 0
              ? '--'
              : formatBytesAsMB(this.snapshot.clearableCacheBytes))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)
              .fontFeature('tnum')
          }
          .alignItems(HorizontalAlign.End)
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)

        // 分段占比条：按预过滤且总和严格为 100% 的百分比绘制，避免空项错位或细条塌陷。
        Row() {
          if (this.barSegments.length > 0) {
            ForEach(this.barSegments, (seg: StorageBarSegment, index: number) => {
              Row() {
                Blank()
                  .width('100%')
                  .height('100%')
                  .backgroundColor(seg.color)
                  .borderRadius(3)
              }
              .width(`${seg.widthPercent.toFixed(2)}%`)
              .height(10)
              .padding({ right: index < this.barSegments.length - 1 ? 2 : 0 })
            }, (seg: StorageBarSegment): string => `${seg.id}_${seg.widthPercent.toFixed(2)}`)
          } else {
            Blank()
              .width('100%')
              .height(10)
              .backgroundColor(this.themeDivider)
              .borderRadius(5)
          }
        }
        .width('100%')
        .height(10)
        .borderRadius(5)
        .clip(true)

        if (this.barSegments.length > 0) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.barSegments, (seg: StorageBarSegment) => {
              Row({ space: 5 }) {
                Circle()
                  .width(7)
                  .height(7)
                  .fill(seg.color)
                Text(pickLocalizedText(seg.titleZh, seg.titleEn))
                  .fontSize(11)
                  .fontColor($r('app.color.text_caption'))
              }
              .margin({ right: 12, bottom: 4 })
              .alignItems(VerticalAlign.Center)
            }, (seg: StorageBarSegment): string => seg.id)
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding(16)
      .backgroundColor(Color.Transparent)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
    }
  }

  @Builder
  private CategoryRow(item: StorageCategoryItem) {
    Row({ space: 12 }) {
      Column() {
        SymbolGlyph(item.icon)
          .fontSize(17)
          .fontColor([item.accentColor])
      }
      .width(30)
      .height(30)
      .borderRadius(10)
      .backgroundColor(withColorAlpha(item.accentColor, getAppUiState().isDarkMode ? '28' : '1A'))
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Column() {
        Row({ space: 8 }) {
          Text(pickLocalizedText(item.titleZh, item.titleEn))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          Row({ space: 6 }) {
            Text(item.clearable ? formatBytesAsMB(item.bytes) : formatStorageSize(item.bytes))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(getAppUiState().themeTextPrimary)
              .fontFeature('tnum')

            Text(this.getShareText(item.bytes))
              .fontSize(11)
              .fontColor($r('app.color.text_caption'))
              .fontFeature('tnum')
          }
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(pickLocalizedText(item.descriptionZh, item.descriptionEn))
          .fontSize(12)
          .fontColor($r('app.color.text_caption'))
          .maxLines(2)
          .wordBreak(WordBreak.BREAK_WORD)
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: 16, right: 14, top: 14, bottom: 14 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private PageContent() {
    Scroll(this.scroller) {
      Row() {
        Column({ space: 14 }) {
          this.OverviewCard()

          Column() {
            this.SectionTitle(pickLocalizedText('占用明细', 'Breakdown'))

            ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
              Column() {
                ForEach(this.snapshot.categories, (item: StorageCategoryItem, index: number) => {
                  if (index > 0) {
                    Divider()
                      .color(this.themeDivider)
                      .margin({ left: 58, right: 12 })
                  }
                  this.CategoryRow(item)
                }, (item: StorageCategoryItem): string => `${item.id}_${item.bytes}`)
              }
              .width('100%')
              .backgroundColor(Color.Transparent)
              .borderRadius(LIST_MATERIAL_CARD_RADIUS)
              .clip(true)
            }
          }
          .width('100%')
        }
        .width('100%')
        .constraintSize({ maxWidth: this.getContentMaxWidth() })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ left: 16, right: 16, top: this.getContentTopPadding(), bottom: 32 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  build() {
    Stack() {
      AppThemeBackgroundLayer()

      HdsNavigation() {
        this.PageContent()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(getAppPageBackgroundColor())
      .titleBar(this.getTitleBarOptions())
      .titleMode(HdsNavigationTitleMode.MINI)
      .systemBarStyle(
        { statusBarContentColor: getHdsStatusBarContentColor() },
        { statusBarContentColor: getHdsStatusBarContentColor() }
      )
      .hideBackButton(shouldUseDrawnNavigation())
      .hideToolBar(true)
      .mode(NavigationMode.Stack)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
  }
}

@Builder
export function StorageSpacePageBuilder(_name: string, _param: Object) {
  NavDestination() {
    StorageSpacePage()
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    storageSpacePagePathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (storageSpacePagePathStack !== null && storageSpacePagePathStack.size() > 0) {
      storageSpacePagePathStack.pop()
    }
    return true
  })
}
