import { window } from '@kit.ArkUI'
import { webview } from '@kit.ArkWeb'
import { getAppUiState } from '../state/AppUiState'
import { getHdsStatusBarContentColor } from '../utils/HdsVisualEffectUtil'
import { isChineseAppLanguage } from '../utils/LocalizedTextUtils'

const DITTO_PLUM_BG: string = '#1E1433'

@ComponentV2
export struct DittoOnboardingCover {
  @Param topInsetVp: number = 0
  @Param bottomInsetVp: number = 0
  @Event onClose: () => void = (): void => {}
  @Event onComplete: () => void = (): void => {}

  private webController: webview.WebviewController = new webview.WebviewController()
  private isWebReady: boolean = false

  aboutToAppear(): void {
    this.applySystemBarColors(true)
  }

  aboutToDisappear(): void {
    this.applySystemBarColors(false)
  }

  private applySystemBarColors(forceWhite: boolean): void {
    try {
      const hostContext = this.getUIContext().getHostContext()
      if (hostContext === undefined) {
        return
      }
      const statusColor = forceWhite ? '#FFFFFF' : getHdsStatusBarContentColor()
      const navColor = forceWhite ? '#FFFFFF' : (getAppUiState().isDarkMode ? '#FFFFFF' : '#000000')
      window.getLastWindow(hostContext).then((win: window.Window): void => {
        win.setWindowSystemBarProperties({
          statusBarContentColor: statusColor,
          navigationBarContentColor: navColor
        }).catch((): void => {})
      }).catch((): void => {})
    } catch (_error) {
    }
  }

  private applyWebConfiguration(): void {
    if (!this.isWebReady) {
      return
    }
    const lang = isChineseAppLanguage() ? 'zh' : 'en'
    const top = Math.max(0, Math.round(this.topInsetVp))
    const bottom = Math.max(0, Math.round(this.bottomInsetVp))
    try {
      this.webController.runJavaScript(
        `window.__dittoConfigure && window.__dittoConfigure({lang:'${lang}',top:${top},bottom:${bottom}})`
      )
    } catch (_error) {
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Web({ src: $rawfile('ditto-onboarding.html'), controller: this.webController })
        .width('100%')
        .height('100%')
        .backgroundColor(DITTO_PLUM_BG)
        .javaScriptAccess(true)
        .fileAccess(true)
        .domStorageAccess(false)
        .zoomAccess(false)
        .horizontalScrollBarAccess(false)
        .verticalScrollBarAccess(false)
        .onControllerAttached(() => {
          this.isWebReady = true
        })
        .onPageEnd(() => {
          this.isWebReady = true
          this.applyWebConfiguration()
          this.applySystemBarColors(true)
        })
        .onLoadIntercept((event) => {
          const url = event?.data?.getRequestUrl() ?? ''
          if (url.startsWith('ditto://close')) {
            this.applySystemBarColors(false)
            this.onClose()
            return true
          }
          if (url.startsWith('ditto://complete')) {
            this.applySystemBarColors(false)
            this.onComplete()
            return true
          }
          return false
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DITTO_PLUM_BG)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
