import { getChatBackgroundRawfilePath } from '../config/ChatBackgroundPresets'
import { VisualEffectsMode } from '../models/ThemeColors'
import { getAppUiState } from '../state/AppUiState'

export function hasActiveGlobalThemeBackground(chatScope: boolean = false): boolean {
  const uiState = getAppUiState()
  if (uiState.visualEffectsMode === VisualEffectsMode.MANUSCRIPT || uiState.chatBackgroundDesign === '') {
    return false
  }
  return chatScope || uiState.globalThemeWallpaperEnabled
}

export function getAppPageBackgroundColor(chatScope: boolean = false): ResourceColor {
  return hasActiveGlobalThemeBackground(chatScope) ? Color.Transparent : getAppUiState().themeBackground
}

@ComponentV2
export struct AppThemeBackgroundLayer {
  @Param chatScope: boolean = false
  @Local private measuredWidthVp: number = 0
  @Local private measuredHeightVp: number = 0

  @Computed
  private get activeDesign(): string {
    if (!hasActiveGlobalThemeBackground(this.chatScope)) {
      return ''
    }
    return getAppUiState().chatBackgroundDesign
  }

  // 在 KeyboardAvoidMode.RESIZE 下输入法抬起会压缩容器高度，但 windowHeightVp 保持物理窗口高度不变。
  // 锚定顶部并按稳定高度渲染插画，确保键盘弹起时背景不位移、不缩放、不误判横竖屏。
  @Computed
  private get stableHeightVp(): number {
    const windowH = getAppUiState().windowHeightVp
    if (windowH > 0) {
      return Math.max(windowH, this.measuredHeightVp)
    }
    return this.measuredHeightVp
  }

  @Computed
  private get isLandscape(): boolean {
    const uiState = getAppUiState()
    const stableW = this.measuredWidthVp > 0 ? this.measuredWidthVp : uiState.windowWidthVp
    const stableH = this.stableHeightVp
    return stableW > 0 && stableH > 0 && stableW > stableH
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.activeDesign !== '') {
        Image($rawfile(getChatBackgroundRawfilePath(
          this.activeDesign,
          this.isLandscape,
          getAppUiState().isDarkMode
        )))
          .width('100%')
          .height(this.stableHeightVp > 0 ? this.stableHeightVp : '100%')
          .objectFit(ImageFit.Cover)
          .backgroundColor(getAppUiState().themeBackground)
          .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.KEYBOARD], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .backgroundColor(getAppUiState().themeBackground)
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.KEYBOARD], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .hitTestBehavior(HitTestMode.None)
    .onSizeChange((_old: SizeOptions, size: SizeOptions): void => {
      const nextW = Number(size.width)
      const nextH = Number(size.height)
      if (nextW > 0 && Math.abs(nextW - this.measuredWidthVp) > 1) {
        this.measuredWidthVp = nextW
      }
      if (nextH > 0 && Math.abs(nextH - this.measuredHeightVp) > 1) {
        this.measuredHeightVp = nextH
      }
    })
  }
}

@ComponentV2
export struct AppThemePageBackdrop {
  @Param chatScope: boolean = false
  @BuilderParam content: () => void = this.EmptyBuilder

  @Builder
  private EmptyBuilder() {
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      AppThemeBackgroundLayer({ chatScope: this.chatScope })
      this.content()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
  }
}
