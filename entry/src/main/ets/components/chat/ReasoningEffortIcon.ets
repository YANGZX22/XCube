import { ReasoningLevel } from '../../models/ChatModels'
import { getAppUiState } from '../../state/AppUiState'

const STILL: Resource[] = [
  $r('app.media.reasoning_minimal'), $r('app.media.reasoning_low'), $r('app.media.reasoning_medium'),
  $r('app.media.reasoning_high'), $r('app.media.reasoning_xhigh'), $r('app.media.reasoning_max')
]
const MOVING: Resource[] = [
  $r('app.media.reasoning_minimal_active'), $r('app.media.reasoning_low_active'), $r('app.media.reasoning_medium_active'),
  $r('app.media.reasoning_high_active'), $r('app.media.reasoning_xhigh_active'), $r('app.media.reasoning_max_active')
]
const EFFORTS: string[] = [ReasoningLevel.MINIMAL, ReasoningLevel.LOW, ReasoningLevel.MEDIUM,
  ReasoningLevel.HIGH, ReasoningLevel.XHIGH, ReasoningLevel.MAX]
const STILL_RINGS: Resource[] = [
  $r('app.media.reasoning_high_ring'), $r('app.media.reasoning_xhigh_ring'), $r('app.media.reasoning_max_ring')
]
const MOVING_RINGS: Resource[] = [
  $r('app.media.reasoning_high_ring_active'), $r('app.media.reasoning_xhigh_ring_active'),
  $r('app.media.reasoning_max_ring_active')
]

function iconIndex(level: string, options: string[]): number {
  if (level === ReasoningLevel.OFF) return 0
  const index = options.indexOf(level)
  if (index < 0 || options.length > STILL.length) {
    const named = EFFORTS.indexOf(level.toLowerCase())
    if (named >= 0) return named
  }
  if (index <= 0) return 0
  return Math.round(index * (STILL.length - 1) / (options.length - 1))
}

@Extend(Image)
function effortGlyph(size: number) {
  .width(size)
  .height(size)
  .objectFit(ImageFit.Contain)
  .supportSvg2(true)
  .syncLoad(true)
  .draggable(false)
  .hitTestBehavior(HitTestMode.None)
  .accessibilityLevel('no')
}

@Extend(Row)
function glyphPaint(size: number) {
  .width(size).height(size)
  .blendMode(BlendMode.SRC_IN)
  .accessibilityLevel('no')
}

@ComponentV2
export struct ReasoningEffortIcon {
  @Require @Param level: string
  @Require @Param options: string[]
  @Param iconSize: number = 24
  @Param animated: boolean = false
  @Param offColor: ResourceColor = $r('app.color.text_secondary')

  @Computed
  get tier(): number { return iconIndex(this.level, this.options) }

  @Computed
  get moving(): boolean { return this.animated && this.level !== ReasoningLevel.OFF }

  @Computed
  get imageKey(): string { return this.level + ':' + this.tier + (this.moving ? ':moving' : ':still') }

  build() {
    // 档位或动静状态切换时替换原生 Image，同时释放上一张 SVG 的动画。
    ForEach([this.imageKey], (_key: string) => {
      this.Glyph(this.moving ? MOVING[this.tier] : STILL[this.tier])
    }, (key: string) => key)
  }

  @Builder
  private Glyph(source: Resource) {
    if (this.level === ReasoningLevel.OFF) {
      Image(source).effortGlyph(this.iconSize).fillColor(this.offColor)
    } else if (this.tier < 3) {
      this.PaintedShape(source)
    } else {
      Stack() {
        this.PaintedShape((this.moving ? MOVING_RINGS : STILL_RINGS)[this.tier - 3])
        Image(source).effortGlyph(this.iconSize)
      }
      .width(this.iconSize).height(this.iconSize)
      .hitTestBehavior(HitTestMode.None)
    }
  }

  private getRingStops(): Array<[ResourceColor, number]> {
    return this.tier === 4 ? [['#7C5CFF', 1 / 6], ['#22C3F5', 5 / 6]] :
      [['#7C5CFF', 0.18], ['#FF4F9A', 0.53], ['#FFB23E', 0.82]]
  }

  @Builder
  private PaintedShape(mask: Resource) {
    // SVG 提供笔画、透明度和运动，原生色层覆盖描边和填充，中央星形可独立保留原配色。
    Stack() {
      Image(mask).effortGlyph(this.iconSize)
      if (this.tier < 4) {
        Row() {}
          .backgroundColor(getAppUiState().themePrimary)
          .glyphPaint(this.iconSize)
      } else {
        Row() {}
          .linearGradient({ angle: 135, colors: this.getRingStops() })
          .glyphPaint(this.iconSize)
      }
    }
    .width(this.iconSize).height(this.iconSize)
    .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }
}
