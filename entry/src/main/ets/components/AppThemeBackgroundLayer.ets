import {
  getChatBackgroundRawfilePath,
  INCOGNITO_BACKGROUND_DESIGN,
  INCOGNITO_PALETTE
} from '../config/ChatBackgroundPresets'
import { VisualEffectsMode } from '../models/ThemeColors'
import { getAppUiState } from '../state/AppUiState'

// 竖屏素材 1290×2796 (0.46)，宽屏素材 2560×1600 (1.60)，几何中点约 0.86。
// 双屏折叠态（如 2048×2232，宽高比 ~0.92）使用宽屏素材居中裁切，避免拉伸放大竖屏素材，
// 且展开/收起侧边栏时依据窗口宽高比保持同一张图不跳变。
const LANDSCAPE_CHAT_BACKGROUND_ASPECT_THRESHOLD: number = 0.78

export function shouldUseLandscapeChatBackground(
  containerWidthVp: number,
  containerHeightVp: number,
  windowWidthVp: number = 0,
  windowHeightVp: number = 0
): boolean {
  if (windowWidthVp > 0 && windowHeightVp > 0 &&
    windowWidthVp / windowHeightVp >= LANDSCAPE_CHAT_BACKGROUND_ASPECT_THRESHOLD) {
    return true
  }
  return containerWidthVp > 0 && containerHeightVp > 0 &&
    containerWidthVp / containerHeightVp >= LANDSCAPE_CHAT_BACKGROUND_ASPECT_THRESHOLD
}

export function hasActiveGlobalThemeBackground(chatScope: boolean = false): boolean {
  const uiState = getAppUiState()
  if (uiState.chatBackgroundDesign === INCOGNITO_BACKGROUND_DESIGN) {
    return chatScope
  }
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
  @Local private measuredGlobalYVp: number = -1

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
    return shouldUseLandscapeChatBackground(stableW, stableH, uiState.windowWidthVp, uiState.windowHeightVp)
  }

  @Computed
  private get isIncognitoDesign(): boolean {
    return this.activeDesign === INCOGNITO_BACKGROUND_DESIGN
  }

  private getTopAvoidHeightVp(): number {
    const topPx = getAppUiState().topAvoidHeight
    if (topPx <= 0) {
      return 0
    }
    try {
      return Math.max(0, this.getUIContext().px2vp(topPx))
    } catch (_) {
      return 0
    }
  }

  // 页面根容器在沉浸式窗口下仍可能从状态栏下方（y = topAvoidHeight）起算布局，
  // 将背景图上移对齐物理屏幕顶边（y = 0），消除状态栏下缘的硬裁切线。
  @Computed
  private get topSafeOffsetVp(): number {
    const maxTop = this.getTopAvoidHeightVp()
    if (maxTop <= 0) {
      return 0
    }
    if (this.measuredGlobalYVp >= 0) {
      return Math.min(maxTop, this.measuredGlobalYVp)
    }
    return maxTop
  }

  // 无痕背景底部有熟睡猫咪与脚印，适当上移避免被底部输入栏遮挡，底部由同色地板色（t1）无缝衔接。
  @Computed
  private get imageTranslateYVp(): number {
    if (!this.isIncognitoDesign) {
      return 0
    }
    const h = this.stableHeightVp > 0 ? this.stableHeightVp : 840
    return -Math.round(h * (this.isLandscape ? 0.095 : 0.125))
  }

  @Computed
  private get containerFillColor(): ResourceColor {
    if (this.isIncognitoDesign) {
      return INCOGNITO_PALETTE.t1
    }
    return getAppUiState().themeBackground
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
          .position({ x: 0, y: -this.topSafeOffsetVp })
          .objectFit(ImageFit.Cover)
          .translate({ y: this.imageTranslateYVp })
          .backgroundColor(this.containerFillColor)
          .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.KEYBOARD], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      }
    }
    .width('100%')
    .height('100%')
    .clip(false)
    .backgroundColor(this.containerFillColor)
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.KEYBOARD], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .hitTestBehavior(HitTestMode.None)
    .onAreaChange((_old: Area, area: Area): void => {
      const nextW = Number(area.width)
      const nextH = Number(area.height)
      const nextY = Number(area.globalPosition.y)
      if (nextW > 0 && Math.abs(nextW - this.measuredWidthVp) > 1) {
        this.measuredWidthVp = nextW
      }
      if (nextH > 0 && Math.abs(nextH - this.measuredHeightVp) > 1) {
        this.measuredHeightVp = nextH
      }
      if (Number.isFinite(nextY) && nextY >= 0 && Math.abs(nextY - this.measuredGlobalYVp) > 0.5) {
        this.measuredGlobalYVp = nextY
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
