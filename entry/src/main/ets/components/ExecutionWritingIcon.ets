import { accessibility } from '@kit.AccessibilityKit'
import { getAppUiState } from '../state/AppUiState'

const ICON_SIZE: number = 15
const ORBIT_DIAMETER: number = 13.5
const GLYPH_SIZE: number = 12
const ORBIT_DURATION_MS: number = 1150
const RIPPLE_DURATION_MS: number = 1500

@Extend(Image)
function writingGlyph(tint: ResourceColor) {
  .width(GLYPH_SIZE)
  .height(GLYPH_SIZE)
  .supportSvg2(true)
  .colorFilter(tint)
  .draggable(false)
}

@ComponentV2
struct OrbitalExecutionEmblem {
  @Require @Param tint: ResourceColor
  @Local private orbitAngle: number = 0
  @Local private coreScale: number = 0.76
  @Local private coreOpacity: number = 0.7
  @Local private rippleScale: number = 0.55
  @Local private rippleOpacity: number = 0.42
  private started: boolean = false

  private start(): void {
    if (this.started) {
      return
    }
    this.started = true
    const uiContext = this.getUIContext()
    // 1. 外圈双弧轨道与先导光点 120Hz 顺滑旋转
    uiContext.animateTo({
      duration: ORBIT_DURATION_MS,
      curve: Curve.Linear,
      iterations: -1,
      playMode: PlayMode.Normal,
      expectedFrameRateRange: { min: 60, max: 120, expected: 120 }
    }, (): void => {
      this.orbitAngle = 360
    })

    // 2. 中心菱形光核柔和呼吸
    uiContext.animateTo({
      duration: 720,
      curve: Curve.EaseInOut,
      iterations: -1,
      playMode: PlayMode.Alternate,
      expectedFrameRateRange: { min: 60, max: 120, expected: 120 }
    }, (): void => {
      this.coreScale = 1.14
      this.coreOpacity = 1.0
    })

    // 3. 轻盈扩散涟漪环
    uiContext.animateTo({
      duration: RIPPLE_DURATION_MS,
      curve: Curve.EaseOut,
      iterations: -1,
      playMode: PlayMode.Normal,
      expectedFrameRateRange: { min: 60, max: 120, expected: 120 }
    }, (): void => {
      this.rippleScale = 1.16
      this.rippleOpacity = 0
    })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 底层微弱轨道轮廓
      Circle({ width: ORBIT_DIAMETER, height: ORBIT_DIAMETER })
        .fill(Color.Transparent)
        .stroke(this.tint)
        .strokeWidth(1.0)
        .strokeOpacity(0.18)

      // 扩散涟漪光环
      Circle({ width: ORBIT_DIAMETER, height: ORBIT_DIAMETER })
        .fill(Color.Transparent)
        .stroke(this.tint)
        .strokeWidth(1.1)
        .opacity(this.rippleOpacity)
        .scale({ x: this.rippleScale, y: this.rippleScale })

      // 旋转双弧与先导光点
      Stack({ alignContent: Alignment.Center }) {
        Circle({ width: ORBIT_DIAMETER, height: ORBIT_DIAMETER })
          .fill(Color.Transparent)
          .stroke(this.tint)
          .strokeWidth(1.6)
          .strokeLineCap(LineCapStyle.Round)
          .strokeDashArray([11, 32])

        Circle({ width: ORBIT_DIAMETER, height: ORBIT_DIAMETER })
          .fill(Color.Transparent)
          .stroke(this.tint)
          .strokeWidth(1.3)
          .strokeLineCap(LineCapStyle.Round)
          .strokeOpacity(0.36)
          .strokeDashArray([4.5, 38.5])
          .rotate({ angle: 180 })

        // 轨道头部的明亮先导点
        Circle({ width: 2.6, height: 2.6 })
          .fill(this.tint)
          .position({ x: (ICON_SIZE - 2.6) / 2, y: 0 })
      }
      .width(ICON_SIZE)
      .height(ICON_SIZE)
      .rotate({ angle: this.orbitAngle })

      // 中心菱形光核
      Column()
        .width(4.2)
        .height(4.2)
        .borderRadius(1.2)
        .backgroundColor(this.tint)
        .rotate({ angle: 45 })
        .opacity(this.coreOpacity)
        .scale({ x: this.coreScale, y: this.coreScale })
    }
    .width(ICON_SIZE)
    .height(ICON_SIZE)
    .onSizeChange((): void => { this.start() })
  }
}

@ComponentV2
export struct ExecutionWritingIcon {
  @Require @Param isActive: boolean
  @Require @Param tint: ResourceColor
  @Local private visible: boolean = false
  @Local private reduceMotion: boolean = false

  private readonly onReducedMotionChange = (enabled: boolean): void => {
    this.reduceMotion = enabled
  }

  aboutToAppear(): void {
    this.reduceMotion = accessibility.isAnimationReduceEnabledSync()
    accessibility.onAnimationReduceStateChange(this.onReducedMotionChange)
  }

  aboutToDisappear(): void {
    accessibility.offAnimationReduceStateChange(this.onReducedMotionChange)
  }

  private get shouldAnimate(): boolean {
    return this.isActive && this.visible && !this.reduceMotion &&
      getAppUiState().animatedIconsEnabled && !getAppUiState().appInBackground
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.shouldAnimate) {
        OrbitalExecutionEmblem({ tint: this.tint })
      } else if (this.isActive) {
        // 减弱动态效果或后台态时显示静态光核轨道
        Stack({ alignContent: Alignment.Center }) {
          Circle({ width: ORBIT_DIAMETER, height: ORBIT_DIAMETER })
            .fill(Color.Transparent)
            .stroke(this.tint)
            .strokeWidth(1.4)
            .strokeOpacity(0.45)
          Column()
            .width(4.2)
            .height(4.2)
            .borderRadius(1.2)
            .backgroundColor(this.tint)
            .rotate({ angle: 45 })
        }
        .width(ICON_SIZE)
        .height(ICON_SIZE)
      } else {
        Image($r('app.media.lucide_feather'))
          .writingGlyph(this.tint)
      }
    }
    .width(ICON_SIZE)
    .height(ICON_SIZE)
    .flexShrink(0)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no-hide-descendants')
    .onVisibleAreaChange([0.01], (visible: boolean): void => { this.visible = visible })
  }
}
