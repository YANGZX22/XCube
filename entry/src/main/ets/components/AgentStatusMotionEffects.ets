import { curves } from '@kit.ArkUI'
import {
  AgentStatusFamily,
  AgentStatusKey,
  resolveAgentStatusAccentHex,
  resolveAgentStatusFamily
} from '../config/AgentStatusConfig'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'

/**
 * 单个跳动省略号点（Reasoning / Activity 家族 `as-wave`）：
 * 1200ms 周期，前 30% 向上跃起并提亮，60% 回落，尾段停顿，三点错开 150ms 形成波浪跳跃。
 */
@ComponentV2
struct WaveEllipsisDot {
  @Require @Param delayMs: number
  @Require @Param dotColor: ResourceColor
  @Param fontSize: number = 13
  @Local private offsetY: number = 0
  @Local private dotOpacity: number = 0.35
  private started: boolean = false

  private start(): void {
    if (this.started) {
      return
    }
    this.started = true
    try {
      this.getUIContext().keyframeAnimateTo({ delay: this.delayMs, iterations: -1 }, [
        {
          duration: 360,
          curve: Curve.EaseInOut,
          event: (): void => {
            this.offsetY = -3.2
            this.dotOpacity = 1.0
          }
        },
        {
          duration: 360,
          curve: Curve.EaseInOut,
          event: (): void => {
            this.offsetY = 0
            this.dotOpacity = 0.35
          }
        },
        {
          duration: 480,
          event: (): void => {
            this.offsetY = 0
            this.dotOpacity = 0.35
          }
        }
      ])
    } catch (_error) {
    }
  }

  build() {
    Text('.')
      .fontSize(this.fontSize)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.dotColor)
      .opacity(this.dotOpacity)
      .translate({ y: this.offsetY })
      .onSizeChange((): void => {
        this.start()
      })
  }
}

/**
 * 检索/搜索家族依次点亮点（Looking things up `as-seek`）：
 * 1200ms 周期，三点按 200ms 依次点亮并轻微放大，模拟检索命中扫描感。
 */
@ComponentV2
struct SeekEllipsisDot {
  @Require @Param delayMs: number
  @Require @Param dotColor: ResourceColor
  @Param fontSize: number = 13
  @Local private dotOpacity: number = 0.3
  @Local private dotScale: number = 1.0
  private started: boolean = false

  private start(): void {
    if (this.started) {
      return
    }
    this.started = true
    try {
      this.getUIContext().keyframeAnimateTo({ delay: this.delayMs, iterations: -1 }, [
        {
          duration: 300,
          curve: Curve.EaseInOut,
          event: (): void => {
            this.dotOpacity = 1.0
            this.dotScale = 1.18
          }
        },
        {
          duration: 420,
          curve: Curve.EaseInOut,
          event: (): void => {
            this.dotOpacity = 0.3
            this.dotScale = 1.0
          }
        },
        {
          duration: 480,
          event: (): void => {
            this.dotOpacity = 0.3
            this.dotScale = 1.0
          }
        }
      ])
    } catch (_error) {
    }
  }

  build() {
    Text('.')
      .fontSize(this.fontSize)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.dotColor)
      .opacity(this.dotOpacity)
      .scale({ x: this.dotScale, y: this.dotScale })
      .onSizeChange((): void => {
        this.start()
      })
  }
}

/**
 * 工具执行家族硬步进计数点（Running tools `as-c1/c2/c3`）：
 * 1200ms 周期，三个青色点分别在 25% / 50% / 75% 处干净利落地逐个点亮。
 */
@ComponentV2
struct StepCountDot {
  @Require @Param showAtMs: number
  @Require @Param dotColor: ResourceColor
  @Param fontSize: number = 13
  @Local private dotOpacity: number = 0
  private started: boolean = false

  private start(): void {
    if (this.started) {
      return
    }
    this.started = true
    const hiddenMs = Math.max(20, this.showAtMs - 16)
    const visibleMs = Math.max(40, 1200 - this.showAtMs - 16)
    try {
      this.getUIContext().keyframeAnimateTo({ iterations: -1 }, [
        {
          duration: hiddenMs,
          event: (): void => {
            this.dotOpacity = 0
          }
        },
        {
          duration: 16,
          curve: Curve.Linear,
          event: (): void => {
            this.dotOpacity = 1
          }
        },
        {
          duration: visibleMs,
          event: (): void => {
            this.dotOpacity = 1
          }
        },
        {
          duration: 16,
          curve: Curve.Linear,
          event: (): void => {
            this.dotOpacity = 0
          }
        }
      ])
    } catch (_error) {
    }
  }

  build() {
    Text('.')
      .fontSize(this.fontSize)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.dotColor)
      .opacity(this.dotOpacity)
      .onSizeChange((): void => {
        this.start()
      })
  }
}

/**
 * 创作家族逐字打出点（Making things `as-w1/w2/w3`）：
 * 1600ms 周期，点宽度按 0 → 4vp 依次展开，推动后方的闪烁粉红光标右移。
 */
@ComponentV2
struct TypedEllipsisDot {
  @Require @Param showAtMs: number
  @Require @Param dotColor: ResourceColor
  @Param fontSize: number = 13
  @Local private dotWidth: number = 0
  private started: boolean = false

  private start(): void {
    if (this.started) {
      return
    }
    this.started = true
    const hiddenMs = Math.max(20, this.showAtMs - 16)
    const visibleMs = Math.max(40, 1600 - this.showAtMs - 16)
    try {
      this.getUIContext().keyframeAnimateTo({ iterations: -1 }, [
        {
          duration: hiddenMs,
          event: (): void => {
            this.dotWidth = 0
          }
        },
        {
          duration: 16,
          curve: Curve.Linear,
          event: (): void => {
            this.dotWidth = 4
          }
        },
        {
          duration: visibleMs,
          event: (): void => {
            this.dotWidth = 4
          }
        },
        {
          duration: 16,
          curve: Curve.Linear,
          event: (): void => {
            this.dotWidth = 0
          }
        }
      ])
    } catch (_error) {
    }
  }

  build() {
    Row() {
      Text('.')
        .fontSize(this.fontSize)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.dotColor)
    }
    .width(this.dotWidth)
    .clip(true)
    .onSizeChange((): void => {
      this.start()
    })
  }
}

/**
 * 创作家族闪烁光标（Making things `as-k` / `as-blink`）：
 * 2vp × 12vp 圆角竖线，1000ms 硬步进闪烁。
 */
@ComponentV2
struct BlinkingCaret {
  @Require @Param caretColor: ResourceColor
  @Local private caretOpacity: number = 1
  private started: boolean = false

  private start(): void {
    if (this.started) {
      return
    }
    this.started = true
    try {
      this.getUIContext().keyframeAnimateTo({ iterations: -1 }, [
        {
          duration: 484,
          event: (): void => {
            this.caretOpacity = 1
          }
        },
        {
          duration: 16,
          curve: Curve.Linear,
          event: (): void => {
            this.caretOpacity = 0
          }
        },
        {
          duration: 484,
          event: (): void => {
            this.caretOpacity = 0
          }
        },
        {
          duration: 16,
          curve: Curve.Linear,
          event: (): void => {
            this.caretOpacity = 1
          }
        }
      ])
    } catch (_error) {
    }
  }

  build() {
    Row()
      .width(2)
      .height(12)
      .borderRadius(1)
      .backgroundColor(this.caretColor)
      .opacity(this.caretOpacity)
      .margin({ left: 1.5 })
      .onSizeChange((): void => {
        this.start()
      })
  }
}

/**
 * 根据 26 态家族渲染对应的尾部省略号 / 光标动效：
 * - THINK：波浪跳跃三点（as-wave）
 * - PULSE：三色（紫/青/粉）波浪跳跃三点
 * - FIND：依次点亮三点（as-seek）
 * - ACT：青色硬步进计数三点（as-c1..c3）
 * - MAKE：逐点打出 + 闪烁粉红光标（as-w1..w3 + as-blink）
 * - WAIT（awaiting）：平静三点（随整行文字一起呼吸）
 * - WAIT（approval）& END：无点
 */
@ComponentV2
export struct AgentStatusTrailingMotion {
  @Require @Param statusKey: AgentStatusKey
  @Param active: boolean = true
  @Param tint: ResourceColor = ''
  @Param fontSize: number = 13
  @Param reduceMotion: boolean = false

  private get family(): AgentStatusFamily {
    return resolveAgentStatusFamily(this.statusKey)
  }

  private get animate(): boolean {
    return this.active && !this.reduceMotion && !getAppUiState().appInBackground
  }

  private get resolvedTintHex(): string {
    const familyHex = resolveAgentStatusAccentHex(this.statusKey, getAppUiState().isDarkMode)
    return familyHex !== '' ? familyHex : getAppUiState().themePrimary
  }

  private get resolvedTint(): ResourceColor {
    if (this.tint !== '') {
      return this.tint
    }
    return this.resolvedTintHex
  }

  build() {
    if (this.active && this.family !== AgentStatusFamily.END && this.statusKey !== AgentStatusKey.APPROVAL) {
      Row({ space: 0.5 }) {
        if (!this.animate) {
          Text('...')
            .fontSize(this.fontSize)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.resolvedTint)
        } else if (this.family === AgentStatusFamily.THINK) {
          WaveEllipsisDot({ delayMs: 0, dotColor: this.resolvedTint, fontSize: this.fontSize })
          WaveEllipsisDot({ delayMs: 150, dotColor: this.resolvedTint, fontSize: this.fontSize })
          WaveEllipsisDot({ delayMs: 300, dotColor: this.resolvedTint, fontSize: this.fontSize })
        } else if (this.family === AgentStatusFamily.PULSE) {
          WaveEllipsisDot({ delayMs: 0, dotColor: '#7C5CFF', fontSize: this.fontSize })
          WaveEllipsisDot({ delayMs: 150, dotColor: '#22C3F5', fontSize: this.fontSize })
          WaveEllipsisDot({ delayMs: 300, dotColor: '#FF4F9A', fontSize: this.fontSize })
        } else if (this.family === AgentStatusFamily.FIND) {
          SeekEllipsisDot({ delayMs: 0, dotColor: this.resolvedTint, fontSize: this.fontSize })
          SeekEllipsisDot({ delayMs: 200, dotColor: this.resolvedTint, fontSize: this.fontSize })
          SeekEllipsisDot({ delayMs: 400, dotColor: this.resolvedTint, fontSize: this.fontSize })
        } else if (this.family === AgentStatusFamily.ACT) {
          StepCountDot({ showAtMs: 300, dotColor: this.resolvedTint, fontSize: this.fontSize })
          StepCountDot({ showAtMs: 600, dotColor: this.resolvedTint, fontSize: this.fontSize })
          StepCountDot({ showAtMs: 900, dotColor: this.resolvedTint, fontSize: this.fontSize })
        } else if (this.family === AgentStatusFamily.MAKE) {
          Row() {
            TypedEllipsisDot({ showAtMs: 400, dotColor: this.resolvedTint, fontSize: this.fontSize })
            TypedEllipsisDot({ showAtMs: 800, dotColor: this.resolvedTint, fontSize: this.fontSize })
            TypedEllipsisDot({ showAtMs: 1200, dotColor: this.resolvedTint, fontSize: this.fontSize })
            BlinkingCaret({ caretColor: this.resolvedTint })
          }
          .alignItems(VerticalAlign.Center)
        } else if (this.family === AgentStatusFamily.WAIT) {
          Text('...')
            .fontSize(this.fontSize)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.resolvedTint)
        }
      }
      .alignItems(VerticalAlign.Center)
      .flexShrink(0)
      .margin({ left: 1 })
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no-hide-descendants')
    }
  }
}

/**
 * 检索/搜索家族文字背景扫光（Looking things up `as-find`）：
 * 蓝色半透明高亮带横向掠过标题文字背景（2000ms），像搜索命中高光一样扫过。
 */
@ComponentV2
export struct AgentStatusSearchHighlight {
  @Param tintHex: string = '#3D7BFF'
  @Param reduceMotion: boolean = false
  @Local private hostWidth: number = 0
  @Local private bandX: number = -38
  private started: boolean = false

  private get canAnimate(): boolean {
    return !this.reduceMotion && !getAppUiState().appInBackground
  }

  private startIfReady(): void {
    if (!this.canAnimate || this.hostWidth <= 0 || this.started) {
      return
    }
    this.started = true
    this.bandX = -38
    const endX = this.hostWidth + 38
    try {
      this.getUIContext().animateTo({
        duration: 2000,
        curve: curves.cubicBezierCurve(0.45, 0, 0.55, 1),
        iterations: -1
      }, (): void => {
        this.bandX = endX
      })
    } catch (_error) {
    }
  }

  build() {
    Row() {
      if (this.canAnimate) {
        Row()
          .width(38)
          .height('100%')
          .translate({ x: this.bandX })
          .linearGradient({
            angle: 90,
            colors: [
              [Color.Transparent, 0],
              [withColorAlpha(this.tintHex, getAppUiState().isDarkMode ? '44' : '38'), 0.3],
              [withColorAlpha(this.tintHex, getAppUiState().isDarkMode ? '44' : '38'), 0.7],
              [Color.Transparent, 1]
            ]
          })
      }
    }
    .width('100%')
    .height('100%')
    .borderRadius(4)
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
    .onSizeChange((_oldSize: SizeOptions, newSize: SizeOptions): void => {
      const w = Number(newSize.width)
      if (Number.isFinite(w) && w > 0 && Math.abs(w - this.hostWidth) > 1) {
        this.hostWidth = w
        this.started = false
        this.startIfReady()
      }
    })
  }
}
