import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { AdaptiveBindSheetSize, withAdaptiveSheetOptions } from '../utils/AdaptiveSheetOptions'
import { MaterialEffectPreset } from '../config/MaterialEffectPreset'
import { SettingsSectionHeading } from '../components/settings/SettingsSectionHeading'
import { getSettingsTypography, SETTINGS_HEADING_CONTENT_GAP, SETTINGS_SUBTITLE_LINE_HEIGHT } from '../components/settings/SettingsTypography'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../components/ImmersiveListSurface'
import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import { InteractiveMaterialButton } from '../components/InteractiveMaterialButton'
import { Want, bundleManager, common } from '@kit.AbilityKit'
import { privacyManager, updateManager } from '@kit.AppGalleryKit'
import { BusinessError, pasteboard } from '@kit.BasicServicesKit'
import { LengthMetricsUnit } from '@kit.ArkUI'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode } from '@kit.UIDesignKit'
import { SettingsCompactTitleBarContent } from '../components/settings/SettingsCompactPageHeader'
import { HDS_SHEET_CONTENT_TOP_PADDING, HdsSheetContainer } from '../components/HdsSheetContainer'
import { WhatsNewSheet } from '../components/WhatsNewSheet'
import { requestGuideDittoEntry } from '../services/DittoSignals'
import { UserAgreementModal } from '../components/UserAgreementModal'
import {
  CURRENT_USER_AGREEMENT_VERSION,
  UserAgreementPresentationMode
} from '../config/UserAgreementConfig'
import { getPreferencesService } from '../services/PreferencesService'
import { THEME_SETTINGS_TAB_FONT, ThemeModeSettingsRouteParams } from './ThemeModeSettingsPage'
import { shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'
import { showToast } from '../utils/ToastUtil'
import { SettingsPagePresentationMode } from '../config/SettingsDetailPresentation'
import { SettingsRouteName } from '../config/SettingsRouteName'
import {
  ASSET_LICENSES,
  DEVELOPMENT_LICENSES,
  LicenseCatalogItem,
  RUNTIME_LICENSES
} from '../config/OpenSourceLicenseCatalog'
import { getSettingsPageContentMaxWidth } from '../utils/SettingsPageLayoutHelper'
import { getAppUiState } from '../state/AppUiState'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import { AppUpdateInfo, getAppUpdateService } from '../services/AppUpdateService'
import {
  AppStorageSnapshot,
  clearAppCache,
  collectAppStorageSnapshot,
  formatBytesAsMB,
  formatStorageSize
} from '../services/AppStorageStatsService'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import {
  buildHdsTopNavigationTitleBarOptionsForPage,
  getHdsTopNavigationContentTopPadding,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'

const TAG = 'AboutPage'
const GITHUB_URL = 'https://github.com/YANGZX22/XCube'
const CONTACT_EMAIL = 'xcube@mail.yangzixiao.com'
const CONTACT_MAILTO_URI = `mailto:${CONTACT_EMAIL}`
const APPTEST_BUNDLE_NAME = 'com.huawei.hmsapp.apptest'
const APPTEST_STORE_URI = `store://appgallery.huawei.com/app/detail?id=${APPTEST_BUNDLE_NAME}`
const APPTEST_STORE_WEB_URL = `https://appgallery.huawei.com/app/detail?id=${APPTEST_BUNDLE_NAME}`

enum AppGalleryUpdateCheckOutcome {
  DIALOG_SHOWN = 'dialog_shown',
  UP_TO_DATE = 'up_to_date',
  FALLBACK = 'fallback'
}
const APPTEST_INVITE_URL = 'https://appgallery.huawei.com/apptest/70LmFQDbucw'
const LOGO_CANVAS_SIZE = 96
const LOGO_VIEWBOX_SIZE = 1024
const LOGO_ANIMATION_FRAME_INTERVAL_MS = 16
const LOGO_ANIMATION_DURATION_MS = 2550

interface LogoPoint {
  x: number
  y: number
}

const LOGO_FRAME_POINTS: LogoPoint[] = [
  { x: 512, y: 174 }, { x: 792, y: 336 }, { x: 792, y: 660 }, { x: 512, y: 822 },
  { x: 232, y: 660 }, { x: 232, y: 336 }, { x: 512, y: 174 }
]
const LOGO_DETAIL_PATHS: LogoPoint[][] = [
  [{ x: 232, y: 336 }, { x: 360, y: 410 }],
  [{ x: 664, y: 410 }, { x: 792, y: 336 }],
  [{ x: 512, y: 674 }, { x: 512, y: 822 }]
]
const LOGO_X_POINTS: LogoPoint[] = [
  { x: 294, y: 310 }, { x: 390, y: 310 }, { x: 512, y: 438 }, { x: 634, y: 310 },
  { x: 730, y: 310 }, { x: 566, y: 512 }, { x: 730, y: 714 }, { x: 634, y: 714 },
  { x: 512, y: 586 }, { x: 390, y: 714 }, { x: 294, y: 714 }, { x: 458, y: 512 },
  { x: 294, y: 310 }
]
const LOGO_APERTURE_POINTS: LogoPoint[] = [
  { x: 512, y: 466 }, { x: 558, y: 512 }, { x: 512, y: 558 }, { x: 466, y: 512 },
  { x: 512, y: 466 }
]

let aboutPagePathStack: NavPathStack | null = null
let aboutPageRefreshStorageCallback: (() => void) | null = null
let aboutPageUserAgreementOpen: boolean = false

@Entry
@ComponentV2
struct AboutPage {
  @Local versionName: string = '2.3.0'
  @Local isCheckingUpdate: boolean = false
  @Local isCleaningCache: boolean = false
  @Local isRequestingPrivacyConsent: boolean = false
  @Local showLicensesSheet: boolean = false
  @Local showUserAgreementSheet: boolean = false
  @Local showWhatsNewSheet: boolean = false
  @Local isLoadingStorage: boolean = false
  @Local storageSnapshot: AppStorageSnapshot = new AppStorageSnapshot()
  @Local isLogoAnimating: boolean = false
  @Local logoCanvasOpacity: number = 1
  @Local logoStaticOpacity: number = 0

  private get topAvoidHeight(): number {
    return getAppUiState().topAvoidHeight
  }
  private get bottomAvoidHeight(): number {
    return getAppUiState().bottomAvoidHeight
  }
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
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
  private compactScroller: Scroller = new Scroller()
  private logoAnimationTimer: number = -1
  private logoAnimationSequence: number = 0
  private logoAnimationElapsedMs: number = 0
  private logoCanvasReady: boolean = false
  private logoCanvasSettings: RenderingContextSettings = new RenderingContextSettings(true)
  private logoCanvasContext: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.logoCanvasSettings,
    LengthMetricsUnit.DEFAULT)

  aboutToAppear(): void {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT)
      this.versionName = info.versionName
    } catch (error) {
      console.error(TAG, `Get version failed: ${JSON.stringify(error)}`)
    }
    aboutPageRefreshStorageCallback = (): void => {
      this.refreshStorageStats()
    }
    this.refreshStorageStats()
  }

  aboutToDisappear(): void {
    aboutPageRefreshStorageCallback = null
    this.logoAnimationSequence += 1
    this.clearLogoAnimationTimer()
    this.resetLogoAnimation()
  }

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  private pageToast(message: string | Resource): void {
    showToast(this.getUIContext(), message, 2000)
  }

  private getContentMaxWidth(): number {
    return getSettingsPageContentMaxWidth(this.layoutSizeClass, this.windowWidthVp, this.settingsDetailPresentationMode,
      this.windowHeightVp)
  }

  private isDetailPaneMode(): boolean {
    return this.settingsDetailPresentationMode === SettingsPagePresentationMode.DETAIL_PANE
  }

  private handleBack(): void {
    if (aboutPagePathStack !== null && aboutPagePathStack.size() > 0) {
      aboutPagePathStack.pop()
    }
  }

  private getCompactContentTopPadding(): number {
    return getHdsTopNavigationContentTopPadding(this.px2vp(this.topAvoidHeight), this.windowWidthVp,
      this.windowHeightVp)
  }

  private getCompactTitleBarOptions(): HdsNavigationTitleBarOptions {
    return buildHdsTopNavigationTitleBarOptionsForPage(this.materialType, this.materialLevel, this.windowWidthVp, this.windowHeightVp, (): void => this.CompactTitleStackBuilder(), [], this)
  }



  @Builder
  private AnimatedLogoBuilder() {
    Stack({ alignContent: Alignment.Center }) {
      Canvas(this.logoCanvasContext)
        .width(LOGO_CANVAS_SIZE)
        .height(LOGO_CANVAS_SIZE)
        .opacity(this.logoCanvasOpacity)
        .onReady((): void => {
          this.logoCanvasReady = true
          this.drawLogoCanvasFrame(this.logoAnimationElapsedMs)
        })

      Image($r('app.media.foreground'))
        .width(LOGO_CANVAS_SIZE)
        .height(LOGO_CANVAS_SIZE)
        .opacity(this.logoStaticOpacity)
    }
    .width(LOGO_CANVAS_SIZE)
    .height(LOGO_CANVAS_SIZE)
  }

  @Builder
  private AppLogoBuilder() {
    Stack({ alignContent: Alignment.TopStart }) {
      InteractiveMaterialButton({
        surfaceWidth: LOGO_CANVAS_SIZE,
        surfaceHeight: LOGO_CANVAS_SIZE,
        cornerRadius: 22,
        materialColor: '#17132E',
        materialPresetOverride: MaterialEffectPreset.BALANCED,
        interactive: true,
        applyShadow: false,
        buttonShadow: {
          radius: 22,
          color: 'rgba(23, 19, 46, 0.32)',
          offsetX: 0,
          offsetY: 8
        },
        accessibilityLabel: $r('app.string.about_play_logo_animation'),
        onActivate: (): void => {
          this.startLogoAnimation()
        }
      }) {
        if (this.isLogoAnimating) {
          this.AnimatedLogoBuilder()
        } else {
          Image($r('app.media.foreground'))
            .width(LOGO_CANVAS_SIZE)
            .height(LOGO_CANVAS_SIZE)
        }
      }
    }
    .width(LOGO_CANVAS_SIZE)
    .height(LOGO_CANVAS_SIZE)
    .clip(false)
  }

  @Builder
  private LicenseRow(item: LicenseCatalogItem) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Text(item.version !== '' ? `${item.name} · v${item.version}` : item.name)
          .font(getSettingsTypography().itemTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .layoutWeight(1)

        Text(item.licenseName)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_caption'))
          .textAlign(TextAlign.End)
          .constraintSize({ maxWidth: '48%' })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(pickLocalizedText(item.noticeZh, item.noticeEn))
        .font(getSettingsTypography().subtitle)
        .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
        .fontColor($r('app.color.text_caption'))
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 12, bottom: 12 })
  }

  @Builder
  private LicenseSection(title: ResourceStr, items: LicenseCatalogItem[]) {
    Column() {
      SettingsSectionHeading({ title: title })

      ForEach(items, (item: LicenseCatalogItem, index: number) => {
        if (index > 0) {
          Divider().color(this.themeDivider)
        }
        this.LicenseRow(item)
      }, (item: LicenseCatalogItem) => `${item.name}_${item.version}_${item.licenseName}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private UserAgreementSheetBuilder() {
    UserAgreementModal({
      mode: UserAgreementPresentationMode.INITIAL_CONSENT,
      bottomInsetVp: this.getUIContext().px2vp(this.bottomAvoidHeight),
      onAccept: (): void => {
        void this.handleUserAgreementAccepted()
      },
      onDeclineAndExit: (): void => {
        void this.handleUserAgreementDeclined()
      }
    })
  }

  private async handleUserAgreementAccepted(): Promise<void> {
    try {
      await getPreferencesService().setUserAgreementAccepted(CURRENT_USER_AGREEMENT_VERSION)
    } catch (_err) {
    }
    aboutPageUserAgreementOpen = false
    this.showUserAgreementSheet = false
  }

  private async handleUserAgreementDeclined(): Promise<void> {
    try {
      await getPreferencesService().clearUserAgreementAccepted()
    } catch (_err) {
    }
    try {
      const hostContext = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined
      if (hostContext && typeof hostContext.terminateSelf === 'function') {
        await hostContext.terminateSelf()
      }
    } catch (_err) {
    }
  }

  @Builder
  private LicensesSheetBuilder() {
    HdsSheetContainer({
      title: $r('app.string.about_license_sheet_title'),
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      fillHeight: true,
      overlayTitleBar: true,
      onBack: (): void => {
        this.showLicensesSheet = false
      }
    }) {
      Scroll() {
        Row() {
          Column({ space: 16 }) {
            Text($r('app.string.about_license_sheet_note'))
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
              .width('100%')

            this.LicenseSection($r('app.string.about_license_runtime_section'), RUNTIME_LICENSES)
            this.LicenseSection($r('app.string.about_license_assets_section'), ASSET_LICENSES)
            this.LicenseSection($r('app.string.about_license_development_section'), DEVELOPMENT_LICENSES)
          }
          .width('100%')
          .constraintSize({ maxWidth: 720 })
          .padding({ left: 20, right: 20, top: HDS_SHEET_CONTENT_TOP_PADDING, bottom: 32 })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
  }

  private getStorageSummarySubtitle(): string {
    if (this.isLoadingStorage && this.storageSnapshot.measuredAt === 0) {
      return pickLocalizedText('正在计算…', 'Calculating…')
    }
    return formatStorageSize(this.storageSnapshot.totalBytes)
  }

  private getClearCacheSubtitle(): ResourceStr {
    if (this.isCleaningCache) {
      return $r('app.string.about_clearing_cache')
    }
    if (this.isLoadingStorage && this.storageSnapshot.measuredAt === 0) {
      return pickLocalizedText('正在计算…', 'Calculating…')
    }
    return formatBytesAsMB(this.storageSnapshot.clearableCacheBytes)
  }

  private openStorageSpacePage(): void {
    if (aboutPagePathStack === null) {
      return
    }
    aboutPagePathStack.pushPath({ name: SettingsRouteName.STORAGE_SPACE })
  }

  private refreshStorageStats(): void {
    if (this.isLoadingStorage) {
      return
    }
    const hostContext = this.getUIContext().getHostContext()
    if (!hostContext) {
      return
    }
    this.isLoadingStorage = true
    collectAppStorageSnapshot(hostContext as common.Context)
      .then((snapshot: AppStorageSnapshot): void => {
        this.storageSnapshot = snapshot
      })
      .catch((error: Object): void => {
        hilog.error(0x0000, TAG, 'Collect storage stats failed: %{public}s', `${error}`)
      })
      .finally((): void => {
        this.isLoadingStorage = false
      })
  }

  @Builder
  private AboutSectionTitle(title: ResourceStr) {
    Text(title)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_caption'))
      .textAlign(TextAlign.Start)
      .padding({ bottom: SETTINGS_HEADING_CONTENT_GAP })
      .width('100%')
  }

  @Builder
  private AboutPrefixIcon(icon: Resource) {
    Column() {
      SymbolGlyph(icon)
        .fontSize(17)
        .fontColor([this.themePrimary])
    }
    .width(30)
    .height(30)
    .borderRadius(10)
    .backgroundColor(this.themePrimaryLight)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private AboutAppTestIcon() {
    Image($r('app.media.apptest'))
      .width(30)
      .height(30)
      .borderRadius(10)
      .clip(true)
      .objectFit(ImageFit.Cover)
      .draggable(false)
  }

  @Builder
  private AboutPrivacyIcon() {
    Column() {
      Stack({ alignContent: Alignment.Center }) {
        Image($r('app.media.privacy_policy'))
          .width(17)
          .height(17)
          .objectFit(ImageFit.Contain)
          .fillColor(this.themePrimary)
          .draggable(false)
        Image($r('app.media.privacy_policy_mark'))
          .width(17)
          .height(17)
          .objectFit(ImageFit.Contain)
          .draggable(false)
      }
      .width(17)
      .height(17)
    }
    .width(30)
    .height(30)
    .borderRadius(10)
    .backgroundColor(this.themePrimaryLight)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private AboutRowText(title: ResourceStr, subtitle: ResourceStr) {
    Column() {
      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(subtitle)
        .fontSize(12)
        .fontColor($r('app.color.text_caption'))
        .maxLines(2)
        .wordBreak(WordBreak.BREAK_WORD)
        .textOverflow({ overflow: TextOverflow.Clip })
        .margin({ top: 2 })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private AboutRowTrailing(loading: boolean = false) {
    if (loading) {
      LoadingProgress()
        .width(18)
        .height(18)
        .color(this.themePrimary)
    } else {
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('app.color.text_tertiary')])
    }
  }

  @Builder
  private PrivacyPolicyRow() {
    Row({ space: 12 }) {
      this.AboutPrivacyIcon()
      Column() {
        Text($r('app.string.about_view_privacy_policy'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text($r('app.string.about_privacy_policy_desc'))
          .fontSize(12)
          .fontColor($r('app.color.text_caption'))
          .maxLines(2)
          .wordBreak(WordBreak.BREAK_WORD)
          .textOverflow({ overflow: TextOverflow.Clip })
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (this.isRequestingPrivacyConsent) {
        LoadingProgress()
          .width(18)
          .height(18)
          .color(this.themePrimary)
      } else {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(16)
          .fontColor([$r('app.color.text_tertiary')])
      }
    }
    .width('100%')
    .padding({ left: 16, right: 12, top: 14, bottom: 14 })
    .borderRadius(14)
    .alignItems(VerticalAlign.Center)
    .enabled(!this.isRequestingPrivacyConsent)
    .onClick((): void => {
      this.openPrivacyPolicy()
    })
  }

  @Builder
  private PageContent() {
    Scroll(this.compactScroller) {
      Row() {
        Column() {
          Blank()
            .width('100%')
            .height(this.getCompactContentTopPadding())

          // Header: App icon + name + version + slogan
          Column({ space: 8 }) {
            this.AppLogoBuilder()

            Text('XCube')
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))

            Text(`v${this.versionName}`)
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))

            Text($r('app.string.about_page_slogan'))
              .font(getSettingsTypography().subtitle)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_caption'))
          }
          .width('100%')
          .padding({ top: 24, bottom: 24 })
          .alignItems(HorizontalAlign.Center)

          Column({ space: 14 }) {
            Column() {
              this.AboutSectionTitle($r('app.string.about_updates_section'))

              ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
                Column() {
                  Row({ space: 12 }) {
                    this.AboutPrefixIcon($r('sys.symbol.arrow_clockwise'))
                    Column() {
                      Text($r('app.string.about_check_for_updates'))
                        .fontSize(15)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(this.isCheckingUpdate ? $r('app.string.about_checking_for_updates') : `v${this.versionName}`)
                        .fontSize(12)
                        .fontColor($r('app.color.text_caption'))
                        .maxLines(2)
                        .wordBreak(WordBreak.BREAK_WORD)
                        .textOverflow({ overflow: TextOverflow.Clip })
                        .margin({ top: 2 })
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    if (this.isCheckingUpdate) {
                      LoadingProgress()
                        .width(18)
                        .height(18)
                        .color(this.themePrimary)
                    } else {
                      SymbolGlyph($r('sys.symbol.chevron_right'))
                        .fontSize(16)
                        .fontColor([$r('app.color.text_tertiary')])
                    }
                  }
                  .width('100%')
                  .padding({ left: 16, right: 12, top: 14, bottom: 14 })
                  .borderRadius(14)
                  .alignItems(VerticalAlign.Center)
                  .enabled(!this.isCheckingUpdate)
                  .onClick(() => {
                    this.handleCheckForUpdates()
                  })

                  Divider()
                    .color(this.themeDivider)
                    .margin({ left: 58, right: 12 })

                  Row({ space: 12 }) {
                    this.AboutPrefixIcon($r('sys.symbol.wand_and_stars'))
                    Column() {
                      Text($r('app.string.about_whats_new'))
                        .fontSize(15)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text($r('app.string.about_whats_new_subtitle'))
                        .fontSize(12)
                        .fontColor($r('app.color.text_caption'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .margin({ top: 2 })
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    SymbolGlyph($r('sys.symbol.chevron_right'))
                      .fontSize(16)
                      .fontColor([$r('app.color.text_tertiary')])
                  }
                  .width('100%')
                  .padding({ left: 16, right: 12, top: 14, bottom: 14 })
                  .borderRadius(14)
                  .alignItems(VerticalAlign.Center)
                  .onClick(() => {
                    this.showWhatsNewSheet = true
                  })
                }
                .width('100%')
                .backgroundColor(Color.Transparent)
                .borderRadius(LIST_MATERIAL_CARD_RADIUS)
                .clip(true)
              }
            }
            .width('100%')

            Column() {
              this.AboutSectionTitle($r('app.string.about_storage_section'))

              ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
                Column() {
                  Row({ space: 12 }) {
                    this.AboutPrefixIcon($r('sys.symbol.storagebox'))
                    Column() {
                      Text($r('app.string.about_storage_space'))
                        .fontSize(15)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(this.getStorageSummarySubtitle())
                        .fontSize(12)
                        .fontColor($r('app.color.text_caption'))
                        .fontFeature('tnum')
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .margin({ top: 2 })
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    if (this.isLoadingStorage && this.storageSnapshot.measuredAt === 0) {
                      LoadingProgress()
                        .width(18)
                        .height(18)
                        .color(this.themePrimary)
                    } else {
                      SymbolGlyph($r('sys.symbol.chevron_right'))
                        .fontSize(16)
                        .fontColor([$r('app.color.text_tertiary')])
                    }
                  }
                  .width('100%')
                  .padding({ left: 16, right: 12, top: 14, bottom: 14 })
                  .borderRadius(14)
                  .alignItems(VerticalAlign.Center)
                  .onClick((): void => {
                    this.openStorageSpacePage()
                  })

                  Divider()
                    .color(this.themeDivider)
                    .margin({ left: 58, right: 12 })

                  Row({ space: 12 }) {
                    this.AboutPrefixIcon($r('sys.symbol.trash'))
                    Column() {
                      Text($r('app.string.about_clear_cache'))
                        .fontSize(15)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(this.getClearCacheSubtitle())
                        .fontSize(12)
                        .fontColor($r('app.color.text_caption'))
                        .fontFeature('tnum')
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .margin({ top: 2 })
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    if (this.isCleaningCache) {
                      LoadingProgress()
                        .width(18)
                        .height(18)
                        .color(this.themePrimary)
                    } else {
                      SymbolGlyph($r('sys.symbol.chevron_right'))
                        .fontSize(16)
                        .fontColor([$r('app.color.text_tertiary')])
                    }
                  }
                  .width('100%')
                  .padding({ left: 16, right: 12, top: 14, bottom: 14 })
                  .borderRadius(14)
                  .alignItems(VerticalAlign.Center)
                  .enabled(!this.isCleaningCache)
                  .onClick((): void => {
                    this.showCacheCleanupWarning()
                  })
                }
                .width('100%')
                .backgroundColor(Color.Transparent)
                .borderRadius(LIST_MATERIAL_CARD_RADIUS)
                .clip(true)
              }
            }
            .width('100%')

            Column() {
              this.AboutSectionTitle($r('app.string.about_contact_section'))

              ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
                Column() {
                  Row({ space: 12 }) {
                    this.AboutAppTestIcon()
                    this.AboutRowText(
                      $r('app.string.about_apptest_store'),
                      $r('app.string.about_apptest_store_desc')
                    )
                    this.AboutRowTrailing(false)
                  }
                  .width('100%')
                  .padding({ left: 16, right: 12, top: 14, bottom: 14 })
                  .borderRadius(14)
                  .alignItems(VerticalAlign.Center)
                  .onClick(() => {
                    this.openAppTestInStore()
                  })

                  Divider()
                    .color(this.themeDivider)
                    .margin({ left: 58, right: 12 })

                  Row({ space: 12 }) {
                    this.AboutPrefixIcon($r('sys.symbol.paperplane'))
                    this.AboutRowText(
                      $r('app.string.about_apptest_invite'),
                      $r('app.string.about_apptest_invite_desc')
                    )
                    this.AboutRowTrailing(false)
                  }
                  .width('100%')
                  .padding({ left: 16, right: 12, top: 14, bottom: 14 })
                  .borderRadius(14)
                  .alignItems(VerticalAlign.Center)
                  .onClick(() => {
                    this.openAppTestInviteLink()
                  })

                  Divider()
                    .color(this.themeDivider)
                    .margin({ left: 58, right: 12 })

                  Row({ space: 12 }) {
                    this.AboutPrefixIcon($r('sys.symbol.link'))
                    this.AboutRowText($r('app.string.about_github'), 'YANGZX22/XCube')
                    this.AboutRowTrailing(false)
                  }
                  .width('100%')
                  .padding({ left: 16, right: 12, top: 14, bottom: 14 })
                  .borderRadius(14)
                  .alignItems(VerticalAlign.Center)
                  .onClick(() => {
                    this.openGitHubInBrowser()
                  })

                  Divider()
                    .color(this.themeDivider)
                    .margin({ left: 58, right: 12 })

                  Row({ space: 12 }) {
                    this.AboutPrefixIcon($r('sys.symbol.envelope'))
                    this.AboutRowText($r('app.string.about_email'), CONTACT_EMAIL)
                    this.AboutRowTrailing(false)
                  }
                  .width('100%')
                  .padding({ left: 16, right: 12, top: 14, bottom: 14 })
                  .borderRadius(14)
                  .alignItems(VerticalAlign.Center)
                  .onClick(() => {
                    this.openContactEmail()
                  })
                }
                .width('100%')
                .backgroundColor(Color.Transparent)
                .borderRadius(LIST_MATERIAL_CARD_RADIUS)
                .clip(true)
              }
            }
            .width('100%')

            Column() {
              this.AboutSectionTitle($r('app.string.about_legal_section'))

              ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
                Column() {
                  this.PrivacyPolicyRow()

                  Divider()
                    .color(this.themeDivider)
                    .margin({ left: 58, right: 12 })

                  Row({ space: 12 }) {
                    this.AboutPrefixIcon($r('sys.symbol.list_square_bill'))
                    this.AboutRowText(
                      $r('app.string.about_user_agreement'),
                      $r('app.string.about_user_agreement_desc')
                    )
                    this.AboutRowTrailing(false)
                  }
                  .width('100%')
                  .padding({ left: 16, right: 12, top: 14, bottom: 14 })
                  .borderRadius(14)
                  .alignItems(VerticalAlign.Center)
                  .onClick((): void => {
                    aboutPageUserAgreementOpen = true
                    this.showUserAgreementSheet = true
                  })

                  Divider()
                    .color(this.themeDivider)
                    .margin({ left: 58, right: 12 })

                  Row({ space: 12 }) {
                    this.AboutPrefixIcon($r('sys.symbol.doc_text'))
                    this.AboutRowText(
                      $r('app.string.about_open_source_licenses'),
                      $r('app.string.about_open_source_licenses_desc')
                    )
                    this.AboutRowTrailing(false)
                  }
                  .width('100%')
                  .padding({ left: 16, right: 12, top: 14, bottom: 14 })
                  .borderRadius(14)
                  .alignItems(VerticalAlign.Center)
                  .onClick(() => {
                    this.showLicensesSheet = true
                  })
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
        }
        .width('100%')
        .constraintSize({ maxWidth: this.getContentMaxWidth() })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ left: 16, right: 16, bottom: 32 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  private DetailPaneHeader() {
    Column() {
      Row() {
        Text($r('app.string.settings_about'))
          .font(getSettingsTypography().pageTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .layoutWeight(1)
      }
      .width('100%')
      .height(64)
      .padding({ left: 24, right: 24 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(getAppUiState().themeBackground)
    .border({ width: { bottom: 1 }, color: getAppUiState().themePrimaryLight })
  }

  @Builder
  private CompactTitleStackBuilder() {
    SettingsCompactTitleBarContent({
      title: $r('app.string.settings_about'),
      onBack: () => {
        this.handleBack()
      }
    })
  }

  build() {
    Stack() {
      AppThemeBackgroundLayer()

      Column() {
        if (this.isDetailPaneMode()) {
          HdsNavigation() {
            this.PageContent()
          }
          .width('100%')
          .height('100%')
          .backgroundColor(getAppPageBackgroundColor())
          .titleBar(this.getCompactTitleBarOptions())
          .titleMode(HdsNavigationTitleMode.MINI)
          .systemBarStyle(
            { statusBarContentColor: getHdsStatusBarContentColor() },
            { statusBarContentColor: getHdsStatusBarContentColor() }
          )
          .hideBackButton(shouldUseDrawnNavigation())
          .hideToolBar(true)
          .mode(NavigationMode.Stack)
          .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
        } else {
          HdsNavigation() {
            this.PageContent()
          }
          .width('100%')
          .height('100%')
          .backgroundColor(getAppPageBackgroundColor())
          .titleBar(this.getCompactTitleBarOptions())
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

        Column()
          .width(0)
          .height(0)
          .bindSheet($$this.showUserAgreementSheet, this.UserAgreementSheetBuilder(), withAdaptiveSheetOptions({
            height: SheetSize.LARGE,
            detents: [SheetSize.LARGE],
            dragBar: false,
            showClose: false,
            backgroundColor: $r('sys.color.background_secondary'),
            preferType: SheetType.BOTTOM,
            maskColor: '#66000000',
            onWillDismiss: (_dismissAction: DismissSheetAction): void => {
              // 仅允许通过「同意并继续」关闭或「暂不同意并退出」退出应用，禁止下滑/点遮罩/返回跳过。
            },
            onWillSpringBackWhenDismiss: (springBackAction: SpringBackAction): void => {
              springBackAction.springBack()
            },
            onDisappear: () => {
              aboutPageUserAgreementOpen = false
              this.showUserAgreementSheet = false
            }
          }, AdaptiveBindSheetSize.STANDARD))

        Column()
          .width(0)
          .height(0)
          .bindSheet($$this.showWhatsNewSheet, this.WhatsNewSheetBuilder(), withAdaptiveSheetOptions({
            height: SheetSize.FIT_CONTENT,
            dragBar: true,
            showClose: false,
            backgroundColor: shouldUseWrappedMaterial() ? Color.Transparent : getAppUiState().themeBackground,
            blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
            systemMaterial: createAppImmersiveMaterial({
              materialColor: Color.Transparent
            }),
            preferType: SheetType.BOTTOM,
            maskColor: '#66000000',
            onDisappear: () => {
              this.showWhatsNewSheet = false
            }
          }, AdaptiveBindSheetSize.STANDARD))
      }
      .width('100%')
      .height('100%')
      .backgroundColor(getAppPageBackgroundColor())
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
    .bindSheet($$this.showLicensesSheet, this.LicensesSheetBuilder(), withAdaptiveSheetOptions({
      height: SheetSize.LARGE,
      detents: [SheetSize.LARGE],
      dragBar: true,
      showClose: false,
      backgroundColor: Color.Transparent,
      systemMaterial: createAppImmersiveMaterial({
        materialColor: Color.Transparent
      }),
      preferType: SheetType.BOTTOM,
      onDisappear: () => {
        this.showLicensesSheet = false
      }
    }, AdaptiveBindSheetSize.WIDE))
  }

  @Builder
  private WhatsNewSheetBuilder() {
    WhatsNewSheet({
      versionName: this.versionName,
      bottomInsetVp: this.getUIContext().px2vp(this.bottomAvoidHeight),
      onClose: (): void => {
        this.showWhatsNewSheet = false
      },
      onComplete: (): void => {
        this.showWhatsNewSheet = false
        setTimeout((): void => {
          if (aboutPagePathStack !== null && aboutPagePathStack.size() > 0) {
            aboutPagePathStack.clear(false)
          }
          requestGuideDittoEntry()
        }, 180)
      },
      onOpenMarkdownRenderer: (): void => {
        this.showWhatsNewSheet = false
        setTimeout((): void => {
          if (aboutPagePathStack !== null) {
            aboutPagePathStack.pushPath({
              name: SettingsRouteName.THEME_MODE,
              param: new ThemeModeSettingsRouteParams(THEME_SETTINGS_TAB_FONT, true)
            })
          }
        }, 180)
      }
    })
  }

  private async openGitHubInBrowser(): Promise<void> {
    try {
      const hostContext = this.getUIContext().getHostContext()
      if (!hostContext) {
        throw new Error('UI context unavailable')
      }
      const context = hostContext as common.UIAbilityContext
      await this.startBrowsableAbility(context, GITHUB_URL)
    } catch (err) {
      hilog.error(0x0000, TAG, 'Open GitHub failed: %{public}s', JSON.stringify(err))
      this.pageToast('无法打开 GitHub 链接')
    }
  }

  private async openContactEmail(): Promise<void> {
    try {
      const hostContext = this.getUIContext().getHostContext()
      if (!hostContext) {
        throw new Error('UI context unavailable')
      }
      const context = hostContext as common.UIAbilityContext
      try {
        await context.openLink(CONTACT_MAILTO_URI)
        return
      } catch (_openErr) {
        const want: Want = {
          action: 'ohos.want.action.sendToData',
          uri: CONTACT_MAILTO_URI
        }
        await context.startAbility(want)
      }
    } catch (err) {
      hilog.error(0x0000, TAG, 'Open email composer failed: %{public}s', JSON.stringify(err))
      await this.copyLinkWithToast(
        CONTACT_EMAIL,
        pickLocalizedText('无法打开邮件应用，已复制邮箱地址',
          'Could not open Mail. Email address copied.'),
        pickLocalizedText('无法打开邮件应用', 'Could not open Mail')
      )
    }
  }

  private async openAppTestInStore(): Promise<void> {
    try {
      const hostContext = this.getUIContext().getHostContext()
      if (!hostContext) {
        throw new Error('UI context unavailable')
      }
      const context = hostContext as common.UIAbilityContext
      try {
        const want: Want = {
          action: 'ohos.want.action.appdetail',
          uri: APPTEST_STORE_URI
        }
        await context.startAbility(want)
        return
      } catch (_storeErr) {
        hilog.warn(0x0000, TAG, 'Direct AppGallery deep link failed, trying openLink')
      }
      try {
        await context.openLink(APPTEST_STORE_WEB_URL)
        return
      } catch (_openLinkErr) {
        hilog.warn(0x0000, TAG, 'AppTest store openLink failed, falling back to browser')
      }
      await this.startBrowsableAbility(context, APPTEST_STORE_WEB_URL)
    } catch (err) {
      hilog.error(0x0000, TAG, 'Open AppTest in AppGallery failed: %{public}s', JSON.stringify(err))
      await this.copyLinkWithToast(
        APPTEST_STORE_WEB_URL,
        pickLocalizedText('无法拉起应用市场，已复制 AppTest 链接',
          'Could not open AppGallery. AppTest link copied.'),
        pickLocalizedText('无法拉起应用市场', 'Could not open AppGallery')
      )
    }
  }

  private async openAppTestInviteLink(): Promise<void> {
    try {
      const hostContext = this.getUIContext().getHostContext()
      if (!hostContext) {
        throw new Error('UI context unavailable')
      }
      const context = hostContext as common.UIAbilityContext
      try {
        await context.openLink(APPTEST_INVITE_URL)
        return
      } catch (_openLinkErr) {
        hilog.warn(0x0000, TAG, 'AppTest invitation openLink failed, falling back to browser')
      }
      await this.startBrowsableAbility(context, APPTEST_INVITE_URL)
    } catch (err) {
      hilog.error(0x0000, TAG, 'Open AppTest invitation failed: %{public}s', JSON.stringify(err))
      await this.copyLinkWithToast(
        APPTEST_INVITE_URL,
        pickLocalizedText('无法打开邀测链接，已复制到剪贴板',
          'Could not open testing link. Copied to clipboard.'),
        pickLocalizedText('无法打开邀测链接', 'Could not open testing link')
      )
    }
  }

  private async copyLinkWithToast(text: string, copiedMessage: string, failedMessage: string): Promise<void> {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)
      await pasteboard.getSystemPasteboard().setData(data)
      this.pageToast(copiedMessage)
    } catch (_copyErr) {
      this.pageToast(failedMessage)
    }
  }

  private async openPrivacyPolicy(): Promise<void> {
    if (this.isRequestingPrivacyConsent) {
      return
    }
    this.isRequestingPrivacyConsent = true
    try {
      if (!canIUse('SystemCapability.AppGalleryService.PrivacyManager') ||
        typeof privacyManager.requestAppPrivacyConsent !== 'function') {
        this.pageToast($r('app.string.about_privacy_service_unavailable'))
        return
      }
      const hostContext = this.getUIContext().getHostContext()
      if (!hostContext) {
        throw new Error('UI context unavailable')
      }
      // 使用托管服务的标准化弹框；签署交互由系统处理，不撤销或伪造用户同意。
      await privacyManager.requestAppPrivacyConsent(hostContext as common.UIAbilityContext)
    } catch (error) {
      const code = (error as BusinessError)?.code
      hilog.error(0x0000, TAG, 'Request privacy dialog failed, code=%{public}d',
        typeof code === 'number' ? code : -1)
      this.pageToast(code === 1006700003 ? $r('app.string.about_privacy_service_unavailable') :
        $r('app.string.about_privacy_dialog_failed'))
    } finally {
      this.isRequestingPrivacyConsent = false
    }
  }

  private clearLogoAnimationTimer(): void {
    if (this.logoAnimationTimer !== -1) {
      clearInterval(this.logoAnimationTimer)
      this.logoAnimationTimer = -1
    }
  }

  private resetLogoAnimation(): void {
    this.isLogoAnimating = false
    this.logoAnimationElapsedMs = 0
    this.logoCanvasReady = false
    this.logoCanvasOpacity = 1
    this.logoStaticOpacity = 0
  }

  private startLogoAnimation(): void {
    if (this.isLogoAnimating) {
      return
    }

    this.clearLogoAnimationTimer()
    const sequence = this.logoAnimationSequence + 1
    this.logoAnimationSequence = sequence
    this.resetLogoAnimation()
    this.isLogoAnimating = true
    const startedAt = Date.now()
    this.updateLogoAnimationFrame(0)
    this.logoAnimationTimer = setInterval((): void => {
      if (sequence !== this.logoAnimationSequence || !this.isLogoAnimating) {
        this.clearLogoAnimationTimer()
        return
      }

      const elapsedMs = Date.now() - startedAt
      this.updateLogoAnimationFrame(elapsedMs)
      if (elapsedMs >= LOGO_ANIMATION_DURATION_MS) {
        this.clearLogoAnimationTimer()
        this.resetLogoAnimation()
      }
    }, LOGO_ANIMATION_FRAME_INTERVAL_MS)
  }

  private getLogoTimelineProgress(elapsedMs: number, startMs: number, endMs: number): number {
    if (elapsedMs <= startMs) {
      return 0
    }
    if (elapsedMs >= endMs) {
      return 1
    }
    return (elapsedMs - startMs) / (endMs - startMs)
  }

  private getLogoSmoothProgress(progress: number): number {
    return progress * progress * (3 - 2 * progress)
  }

  private updateLogoAnimationFrame(elapsedMs: number): void {
    this.logoAnimationElapsedMs = elapsedMs
    const restoreProgress = this.getLogoSmoothProgress(this.getLogoTimelineProgress(elapsedMs, 2250,
      LOGO_ANIMATION_DURATION_MS))
    this.logoCanvasOpacity = 1 - restoreProgress
    this.logoStaticOpacity = restoreProgress
    if (this.logoCanvasReady) {
      this.drawLogoCanvasFrame(elapsedMs)
    }
  }

  private drawLogoCanvasFrame(elapsedMs: number): void {
    const context = this.logoCanvasContext
    context.clearRect(0, 0, LOGO_CANVAS_SIZE, LOGO_CANVAS_SIZE)
    const frameProgress = this.getLogoTimelineProgress(elapsedMs, 0, 1000)
    const detailProgress = this.getLogoTimelineProgress(elapsedMs, 700, 1150)
    const xProgress = this.getLogoSmoothProgress(this.getLogoTimelineProgress(elapsedMs, 1000, 1700))
    const apertureProgress = this.getLogoSmoothProgress(this.getLogoTimelineProgress(elapsedMs, 1600, 1850))
    const xFillProgress = this.getLogoSmoothProgress(this.getLogoTimelineProgress(elapsedMs, 1850, 2250))
    this.drawLogoPolyline(LOGO_FRAME_POINTS, frameProgress, '#8576FF', 42)
    for (let index = 0; index < LOGO_DETAIL_PATHS.length; index += 1) {
      this.drawLogoPolyline(LOGO_DETAIL_PATHS[index], detailProgress, '#8576FF', 42)
    }
    this.drawLogoPolyline(LOGO_X_POINTS, xProgress, '#FFFFFF', 32)
    this.drawLogoPolyline(LOGO_APERTURE_POINTS, apertureProgress, '#FFFFFF', 32)
    this.drawLogoXFill(xFillProgress)
  }

  private drawLogoXFill(progress: number): void {
    if (progress <= 0) {
      return
    }
    const scale = LOGO_CANVAS_SIZE / LOGO_VIEWBOX_SIZE
    const context = this.logoCanvasContext
    context.beginPath()
    context.moveTo(LOGO_X_POINTS[0].x * scale, LOGO_X_POINTS[0].y * scale)
    for (let index = 1; index < LOGO_X_POINTS.length; index += 1) {
      context.lineTo(LOGO_X_POINTS[index].x * scale, LOGO_X_POINTS[index].y * scale)
    }
    context.closePath()
    context.moveTo(LOGO_APERTURE_POINTS[0].x * scale, LOGO_APERTURE_POINTS[0].y * scale)
    for (let index = 1; index < LOGO_APERTURE_POINTS.length; index += 1) {
      context.lineTo(LOGO_APERTURE_POINTS[index].x * scale, LOGO_APERTURE_POINTS[index].y * scale)
    }
    context.closePath()
    context.globalAlpha = Math.min(progress, 1)
    context.fillStyle = '#FFFFFF'
    context.fill('evenodd')
    context.globalAlpha = 1
  }

  private drawLogoPolyline(points: LogoPoint[], progress: number, color: string, svgStrokeWidth: number): void {
    if (progress <= 0 || points.length < 2) {
      return
    }
    let totalLength = 0
    for (let index = 1; index < points.length; index += 1) {
      totalLength += this.getLogoSegmentLength(points[index - 1], points[index])
    }
    const targetLength = totalLength * Math.min(progress, 1)
    let drawnLength = 0
    const scale = LOGO_CANVAS_SIZE / LOGO_VIEWBOX_SIZE
    const context = this.logoCanvasContext
    context.beginPath()
    context.moveTo(points[0].x * scale, points[0].y * scale)
    for (let index = 1; index < points.length; index += 1) {
      const from = points[index - 1]
      const to = points[index]
      const segmentLength = this.getLogoSegmentLength(from, to)
      if (drawnLength + segmentLength <= targetLength) {
        context.lineTo(to.x * scale, to.y * scale)
        drawnLength += segmentLength
        continue
      }
      const segmentProgress = Math.max(0, (targetLength - drawnLength) / segmentLength)
      context.lineTo((from.x + (to.x - from.x) * segmentProgress) * scale,
        (from.y + (to.y - from.y) * segmentProgress) * scale)
      break
    }
    context.strokeStyle = color
    context.lineWidth = svgStrokeWidth * scale
    context.lineCap = 'round'
    context.lineJoin = 'round'
    context.stroke()
  }

  private getLogoSegmentLength(from: LogoPoint, to: LogoPoint): number {
    const deltaX = to.x - from.x
    const deltaY = to.y - from.y
    return Math.sqrt(deltaX * deltaX + deltaY * deltaY)
  }

  private handleCheckForUpdates(): void {
    if (this.isCheckingUpdate) {
      return
    }
    this.isCheckingUpdate = true
    this.performCheckForUpdates().catch((error: Object): void => {
      hilog.error(0x0000, TAG, 'Check for updates failed: %{public}s', `${error}`)
      this.pageToast(this.formatUpdateStatusToast(
        $r('app.string.about_update_check_failed'),
        '检查更新失败，请稍后重试',
        'Unable to check for updates. Please try again later.',
        3
      ))
    })
  }

  private formatUpdateStatusToast(
    resource: Resource,
    fallbackZh: string,
    fallbackEn: string,
    statusCode: number
  ): string {
    try {
      const text = this.getUIContext().getHostContext()?.resourceManager.getStringSync(resource.id)
      if (text && text.trim() !== '') {
        return `${text} (${statusCode})`
      }
    } catch (_) {
    }
    return `${pickLocalizedText(fallbackZh, fallbackEn)} (${statusCode})`
  }

  private showCacheCleanupWarning(): void {
    if (this.isCleaningCache) {
      return
    }
    const cacheLabel = formatBytesAsMB(this.storageSnapshot.clearableCacheBytes)
    this.getUIContext().showAlertDialog({
      systemMaterial: createAppImmersiveMaterial(),
      title: $r('app.string.about_clear_cache_warning_title'),
      message: pickLocalizedText(
        `当前缓存约 ${cacheLabel}，将清理语音播报、图标、临时文件及已删除会话残留，不影响现有对话、设置与知识库。`,
        `About ${cacheLabel} of cache will be cleared, including TTS audio, icons, temp files, and deleted-chat residuals. Chats, settings, and knowledge files stay intact.`
      ),
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: $r('app.string.about_clear_cache_confirm'),
        fontColor: $r('app.color.status_error'),
        action: () => {
          this.startCacheCleanup()
        }
      }
    })
  }

  private startCacheCleanup(): void {
    if (this.isCleaningCache) {
      return
    }
    this.isCleaningCache = true
    this.performCacheCleanup().catch((error: Object): void => {
      hilog.error(0x0000, TAG, 'Cache cleanup failed: %{public}s', `${error}`)
      this.pageToast($r('app.string.about_clear_cache_failed'))
    })
  }

  private async performCacheCleanup(): Promise<void> {
    try {
      const hostContext = this.getUIContext().getHostContext()
      if (!hostContext) {
        throw new Error('UI context unavailable')
      }
      const result = await clearAppCache(hostContext as common.Context)
      this.storageSnapshot = await collectAppStorageSnapshot(hostContext as common.Context)
      if (result.deletedFiles === 0 && result.freedBytes === 0 && result.failedFiles === 0) {
        this.pageToast(pickLocalizedText('没有发现可清理的缓存文件', 'No cache files were found to clear'))
      } else if (result.failedFiles === 0) {
        const freedLabel = formatBytesAsMB(result.freedBytes)
        this.pageToast(pickLocalizedText(
          `缓存已清理，释放 ${freedLabel}`,
          `Cache cleared, freed ${freedLabel}`
        ))
      } else {
        const freedLabel = formatBytesAsMB(result.freedBytes)
        this.pageToast(pickLocalizedText(
          `清理完成：释放 ${freedLabel}，${result.failedFiles} 项失败`,
          `Cleanup finished: freed ${freedLabel}, ${result.failedFiles} failed`
        ))
      }
    } finally {
      this.isCleaningCache = false
    }
  }

  private async tryCheckAppGalleryUpdate(): Promise<AppGalleryUpdateCheckOutcome> {
    try {
      if (!canIUse('SystemCapability.AppGalleryService.Distribution.Update') ||
        typeof updateManager.checkAppUpdate !== 'function' ||
        typeof updateManager.showUpdateDialog !== 'function') {
        hilog.info(0x0000, TAG, 'AppGallery updateManager unavailable, falling back to GitHub')
        return AppGalleryUpdateCheckOutcome.FALLBACK
      }
      const hostContext = this.getUIContext().getHostContext()
      if (!hostContext) {
        return AppGalleryUpdateCheckOutcome.FALLBACK
      }
      const context = hostContext as common.UIAbilityContext
      const checkResult = await updateManager.checkAppUpdate(context)
      if (checkResult.updateAvailable === updateManager.UpdateAvailableCode.LATER_VERSION_EXIST) {
        hilog.info(0x0000, TAG, 'AppGallery update available, showing native update dialog')
        const showResult = await updateManager.showUpdateDialog(context)
        if (showResult === updateManager.ShowUpdateResultCode.SHOW_DIALOG_SUCCESS) {
          return AppGalleryUpdateCheckOutcome.DIALOG_SHOWN
        }
        hilog.warn(0x0000, TAG, 'AppGallery showUpdateDialog returned failure, falling back to GitHub')
        return AppGalleryUpdateCheckOutcome.FALLBACK
      }
      return AppGalleryUpdateCheckOutcome.UP_TO_DATE
    } catch (error) {
      const bizError = error as BusinessError
      const code = typeof bizError?.code === 'number' ? bizError.code : -1
      hilog.warn(0x0000, TAG, 'AppGallery update check failed (code=%{public}d): %{public}s, falling back to GitHub',
        code, `${error}`)
      return AppGalleryUpdateCheckOutcome.FALLBACK
    }
  }

  private async performCheckForUpdates(): Promise<void> {
    try {
      const agcOutcome = await this.tryCheckAppGalleryUpdate()
      if (agcOutcome === AppGalleryUpdateCheckOutcome.DIALOG_SHOWN) {
        return
      }
      if (agcOutcome === AppGalleryUpdateCheckOutcome.UP_TO_DATE) {
        this.pageToast(this.formatUpdateStatusToast(
          $r('app.string.about_already_latest'),
          '当前已是最新版本',
          "You're using the latest version",
          1
        ))
        return
      }
      const update = await getAppUpdateService().checkForUpdate(this.versionName)
      if (!update.hasUpdate) {
        this.pageToast(this.formatUpdateStatusToast(
          $r('app.string.about_already_latest'),
          '当前已是最新版本',
          "You're using the latest version",
          2
        ))
        return
      }
      this.showUpdateAvailableDialog(update)
    } finally {
      this.isCheckingUpdate = false
    }
  }

  private showUpdateAvailableDialog(update: AppUpdateInfo): void {
    const notesFallback = pickLocalizedText('请前往 GitHub Releases 查看本次更新内容。',
      'Open GitHub Releases to view what is included in this update.')
    let notes = update.releaseNotes !== '' ? update.releaseNotes : notesFallback
    if (notes.length > 1600) {
      notes = `${notes.substring(0, 1600)}…`
    }
    const versionSummary = pickLocalizedText(
      `当前版本 v${this.versionName}，最新版本 v${update.latestVersion}`,
      `Installed v${this.versionName}; latest v${update.latestVersion}`
    )
    const buttons: AlertDialogButtonOptions[] = []
    if (update.invitationUrl !== '') {
      buttons.push({
        value: $r('app.string.about_open_update_invitation'),
        primary: true,
        action: () => { this.openUpdateLink(update.releaseUrl, update.invitationUrl) }
      })
    }
    buttons.push({
      value: $r('app.string.about_view_releases'),
      action: () => { this.openUpdateLink(update.releaseUrl) }
    }, {
      value: $r('app.string.about_update_later'),
      action: () => {}
    })
    this.getUIContext().showAlertDialog({
      systemMaterial: createAppImmersiveMaterial(),
      title: pickLocalizedText(`发现新版本 v${update.latestVersion}`, `XCube v${update.latestVersion} is available`),
      message: `${versionSummary}\n\n${notes}`,
      buttons: buttons
    })
  }

  private async openUpdateLink(releaseUrl: string, invitationUrl: string = ''): Promise<void> {
    try {
      const hostContext = this.getUIContext().getHostContext()
      if (!hostContext) {
        throw new Error('UI context unavailable')
      }
      const context = hostContext as common.UIAbilityContext
      if (invitationUrl !== '') {
        try {
          await context.openLink(invitationUrl)
          return
        } catch (_) {
          hilog.warn(0x0000, TAG, 'Unable to open AppGallery invitation, opening release page')
        }
      }
      await this.startBrowsableAbility(context, releaseUrl)
    } catch (err) {
      hilog.error(0x0000, TAG, 'Open GitHub Releases failed: %{public}s', JSON.stringify(err))
      this.pageToast($r('app.string.about_open_releases_failed'))
    }
  }

  private async startBrowsableAbility(context: common.UIAbilityContext, url: string): Promise<void> {
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: url
    }
    await context.startAbility(want)
  }
}

@Builder
export function AboutPageBuilder(name: string, param: Object) {
  NavDestination() {
    AboutPage()
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    aboutPagePathStack = context.pathStack
  })
  .onShown((): void => {
    if (aboutPageRefreshStorageCallback !== null) {
      aboutPageRefreshStorageCallback()
    }
  })
  .onBackPressed((): boolean => {
    if (aboutPageUserAgreementOpen) {
      return true
    }
    if (aboutPagePathStack !== null && aboutPagePathStack.size() > 0) {
      aboutPagePathStack.pop()
    }
    return true
  })
}
