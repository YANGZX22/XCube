import { getSettingsTypography } from '../components/settings/SettingsTypography'
import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import { motion } from '@kit.MultimodalAwarenessKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { common } from '@kit.AbilityKit'
import abilityAccessCtrl, { Permissions, PermissionRequestResult } from '@ohos.abilityAccessCtrl'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { HandAdaptiveFollowTarget, normalizeHandAdaptiveFollowTarget } from '../config/HandAdaptiveSettings'
import { setAppUiStateValue } from '../state/AppUiState'
import { LayoutSizeClass } from '../config/LayoutProfile'
import { PreferenceKeys } from '../services/PreferencesService'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { IndexSettingsSheetContent } from '../components/index/IndexSettingsSheetContent'
import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode } from '@kit.UIDesignKit'
import { SettingsCompactTitleBarContent } from '../components/settings/SettingsCompactPageHeader'
import { IndexSettingsSheetActionCallbacks } from './index/IndexSettingsSheetCoordinator'
import { SettingsSheetType } from './index/IndexPageTypes'
import { getSettingsPageContentMaxWidth, getSettingsPageCompactTabsTotalInset } from '../utils/SettingsPageLayoutHelper'
import { SettingsPagePresentationMode } from '../config/SettingsDetailPresentation'
import { getAppUiState } from '../state/AppUiState'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import {
  buildHdsTopNavigationTitleBarOptionsForPage,
  getHdsTopNavigationContentTopPadding,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'

let handAdaptiveSettingsPathStack: NavPathStack | null = null

@Entry
@ComponentV2
struct HandAdaptiveSettingsPage {
  private get topAvoidHeight(): number {
    return getAppUiState().topAvoidHeight
  }
  private get bottomAvoidHeight(): number {
    return getAppUiState().bottomAvoidHeight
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

  @Local handAdaptiveEnabled: boolean = false
  @Local handAdaptiveFollowTarget: HandAdaptiveFollowTarget = HandAdaptiveFollowTarget.PLUS
  @Local handAdaptiveUnsupported: boolean = false

  private preferencesService = ServiceRegistry.preferences()
  private readonly probeHoldingHandCallback = (_status: motion.HoldingHandStatus): void => {}
  private compactScroller: Scroller = new Scroller()

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  aboutToAppear(): void {
    this.loadSettings()
  }

  private getContentMaxWidth(): number {
    return getSettingsPageContentMaxWidth(this.layoutSizeClass, this.windowWidthVp, this.settingsDetailPresentationMode,
      this.windowHeightVp)
  }

  private isDetailPaneMode(): boolean {
    return this.settingsDetailPresentationMode === SettingsPagePresentationMode.DETAIL_PANE
  }

  private getScrollBottomPadding(): number {
    return 24 + getSettingsPageCompactTabsTotalInset(this.px2vp(this.bottomAvoidHeight),
      this.settingsDetailPresentationMode)
  }

  private handleBack(): void {
    if (handAdaptiveSettingsPathStack !== null && handAdaptiveSettingsPathStack.size() > 0) {
      handAdaptiveSettingsPathStack.pop()
    }
  }

  private getCompactContentTopPadding(): number {
    return getHdsTopNavigationContentTopPadding(this.px2vp(this.topAvoidHeight), this.windowWidthVp,
      this.windowHeightVp)
  }

  private getCompactTitleBarOptions(): HdsNavigationTitleBarOptions {
    return buildHdsTopNavigationTitleBarOptionsForPage(this.materialType, this.materialLevel, this.windowWidthVp, this.windowHeightVp, (): void => this.CompactTitleStackBuilder(), [], this)
  }

  private async loadSettings(): Promise<void> {
    const enabled = await this.preferencesService.getBoolean(PreferenceKeys.HAND_ADAPTIVE_ENABLED, false)
    const followTarget = await this.preferencesService.getString(PreferenceKeys.HAND_ADAPTIVE_FOLLOW_TARGET,
      HandAdaptiveFollowTarget.PLUS)
    this.handAdaptiveEnabled = enabled
    this.handAdaptiveFollowTarget = normalizeHandAdaptiveFollowTarget(followTarget)
    this.handAdaptiveUnsupported = enabled ? !this.isHoldingHandSupported() : false
  }

  private isHoldingHandSupported(): boolean {
    try {
      motion.on('holdingHandChanged', this.probeHoldingHandCallback)
      motion.off('holdingHandChanged', this.probeHoldingHandCallback)
      return true
    } catch (error) {
      const businessError = error as BusinessError
      console.error('HandAdaptiveSettingsPage',
        `Failed to probe holding hand support: ${JSON.stringify(businessError)}`)
      return false
    }
  }

  private async persistSettings(): Promise<void> {
    await this.preferencesService.setBoolean(PreferenceKeys.HAND_ADAPTIVE_ENABLED, this.handAdaptiveEnabled)
    await this.preferencesService.setString(PreferenceKeys.HAND_ADAPTIVE_FOLLOW_TARGET, this.handAdaptiveFollowTarget)
    AppStorage.setOrCreate(AppStorageKeys.SETTING_HAND_ADAPTIVE_ENABLED, this.handAdaptiveEnabled)
    AppStorage.setOrCreate(AppStorageKeys.SETTING_HAND_ADAPTIVE_FOLLOW_TARGET, this.handAdaptiveFollowTarget)
    AppStorage.setOrCreate(AppStorageKeys.SETTING_HAND_ADAPTIVE_UNSUPPORTED, this.handAdaptiveUnsupported)
    setAppUiStateValue(AppStorageKeys.SETTINGS_HAND_ADAPTIVE_CHANGED_AT, Date.now())
  }

  private requestDetectGesturePermission(): Promise<boolean> {
    return new Promise<boolean>((resolve) => {
      const hostContext = this.getUIContext().getHostContext()
      if (hostContext === undefined) {
        resolve(false)
        return
      }
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager()
      const permissions: Permissions[] = ['ohos.permission.DETECT_GESTURE']
      atManager.requestPermissionsFromUser(
        hostContext as common.UIAbilityContext,
        permissions,
        (err: BusinessError, data: PermissionRequestResult): void => {
          if (err) {
            console.error('HandAdaptiveSettingsPage',
              `Failed to request DETECT_GESTURE permission: ${JSON.stringify(err)}`)
            resolve(false)
            return
          }
          resolve(data.authResults.length > 0 && data.authResults[0] === 0)
        }
      )
    })
  }

  private buildCallbacks(): IndexSettingsSheetActionCallbacks {
    const callbacks = new IndexSettingsSheetActionCallbacks()
    callbacks.onToggleHandAdaptiveEnabled = (value: boolean): void => {
      this.applyMasterSetting(value).catch((error: Error): void => {
        console.error('HandAdaptiveSettingsPage', `Failed to apply master setting: ${JSON.stringify(error)}`)
      })
    }
    callbacks.onSelectHandAdaptiveFollowTarget = (value: HandAdaptiveFollowTarget): void => {
      this.applyFollowTargetSetting(value)
    }
    return callbacks
  }

  private async applyMasterSetting(value: boolean): Promise<void> {
    if (value && !await this.requestDetectGesturePermission()) {
      this.handAdaptiveEnabled = false
      this.handAdaptiveUnsupported = true
      await this.persistSettings()
      return
    }
    this.handAdaptiveEnabled = value
    if (value) {
      this.handAdaptiveUnsupported = !this.isHoldingHandSupported()
    } else {
      this.handAdaptiveUnsupported = false
    }
    await this.persistSettings()
  }

  private applyFollowTargetSetting(value: HandAdaptiveFollowTarget): void {
    if (this.handAdaptiveFollowTarget === value) {
      return
    }
    this.handAdaptiveFollowTarget = value
    this.persistSettings().catch((error: Error): void => {
      console.error('HandAdaptiveSettingsPage', `Failed to persist follow target: ${JSON.stringify(error)}`)
    })
  }

  @Builder
  private PageContent() {
    Scroll(this.compactScroller) {
      Row() {
        Column() {
          if (!this.isDetailPaneMode()) {
            Blank()
              .width('100%')
              .height(this.getCompactContentTopPadding())
          }

          IndexSettingsSheetContent({
            settingsSheetType: SettingsSheetType.HAND_ADAPTIVE,
            handAdaptiveEnabled: this.handAdaptiveEnabled,
            handAdaptiveFollowTarget: this.handAdaptiveFollowTarget,
            handAdaptiveUnsupported: this.handAdaptiveUnsupported,
            callbacks: this.buildCallbacks()
          })
        }
        .width('100%')
        .constraintSize({ maxWidth: this.getContentMaxWidth() })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ left: 16, right: 16, bottom: this.getScrollBottomPadding() })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  @Builder
  private DetailPaneHeader() {
    Column() {
      Row() {
        Text($r('app.string.hand_adaptive_title'))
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
    .border({ width: { bottom: 1 }, color: getAppUiState().themeDivider })
  }

  @Builder
  private CompactTitleStackBuilder() {
    SettingsCompactTitleBarContent({
      title: $r('app.string.hand_adaptive_title'),
      onBack: () => {
        this.handleBack()
      }
    })
  }

  build() {
    Column() {
      if (this.isDetailPaneMode()) {
        HdsNavigation() {
          Column() {
            Blank()
              .width('100%')
              .height(this.getCompactContentTopPadding())

            this.PageContent()
          }
          .width('100%')
          .height('100%')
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
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppPageBackgroundColor())
  }
}

@Builder
export function HandAdaptiveSettingsPageBuilder(name: string, param: Object) {
  NavDestination() {
    Stack() {
      AppThemeBackgroundLayer()
      HandAdaptiveSettingsPage()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    handAdaptiveSettingsPathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (handAdaptiveSettingsPathStack !== null && handAdaptiveSettingsPathStack.size() > 0) {
      handAdaptiveSettingsPathStack.pop()
    }
    return true
  })
}
