// Ditto 角色头像：日出小太阳，与设计包 ts/ditto-icon.ts 完全同构（100 单位画布、同一套色板与五官）。
// 分层原生绘制以便播放动效：太阳升起 → 腮红浮现 → 眨眼 → 星芒弹出；之后按需周期眨眼，工作时轻轻浮动。
import { curves } from '@kit.ArkUI'
import { DittoMood } from '../../models/DittoModels'
import { getAppUiState } from '../../state/AppUiState'

const RISE_CURVE: ICurve = curves.cubicBezierCurve(0.2, 0.7, 0.2, 1)
const POP_CURVE: ICurve = curves.cubicBezierCurve(0.2, 0.7, 0.2, 1.4)

@ComponentV2
export struct DittoAvatar {
  @Param avatarSize: number = 40
  @Param mood: string = DittoMood.AWAKE
  @Param circle: boolean = false
  @Param animateOnAppear: boolean = true
  @Param blink: boolean = true
  @Param busy: boolean = false
  @Param playTick: number = 0

  @Local private sunOffset: number = 0
  @Local private eyesScale: number = 1
  @Local private cheekOpacity: number = 1
  @Local private sparkScale: number = 1
  @Local private bobOffset: number = 0
  private timers: number[] = []
  private blinkTimer: number = -1
  private bobTimer: number = -1
  private disposed: boolean = false

  private get motionBlocked(): boolean {
    const state = getAppUiState()
    return state.reduceMotion || !state.animatedIconsEnabled
  }

  aboutToAppear(): void {
    if (this.animateOnAppear && !this.motionBlocked) {
      this.sunOffset = this.avatarSize * 0.24
      this.cheekOpacity = 0
      this.sparkScale = 0
      this.schedule(16, (): void => this.playRise())
    }
    this.scheduleIdleBlink(2400)
    if (this.busy) {
      this.startBob()
    }
  }

  aboutToDisappear(): void {
    this.disposed = true
    for (let i = 0; i < this.timers.length; i++) {
      clearTimeout(this.timers[i])
    }
    this.timers = []
    if (this.blinkTimer !== -1) {
      clearTimeout(this.blinkTimer)
      this.blinkTimer = -1
    }
    this.stopBob()
  }

  @Monitor('playTick')
  onPlayTickChanged(): void {
    if (this.motionBlocked) {
      return
    }
    this.sunOffset = this.avatarSize * 0.24
    this.cheekOpacity = 0
    this.sparkScale = 0
    this.schedule(16, (): void => this.playRise())
  }

  @Monitor('busy')
  onBusyChanged(): void {
    if (this.busy) {
      this.startBob()
    } else {
      this.stopBob()
    }
  }

  private schedule(delay: number, task: () => void): void {
    const id = setTimeout((): void => {
      this.timers = this.timers.filter((item: number) => item !== id)
      if (!this.disposed) {
        task()
      }
    }, delay)
    this.timers.push(id)
  }

  private animate(duration: number, curve: ICurve | Curve, delay: number, update: () => void): void {
    try {
      this.getUIContext().animateTo({ duration: duration, curve: curve, delay: delay }, update)
    } catch (_error) {
      update()
    }
  }

  private playRise(): void {
    this.animate(900, RISE_CURVE, 100, (): void => {
      this.sunOffset = 0
    })
    this.animate(500, Curve.EaseOut, 950, (): void => {
      this.cheekOpacity = 1
    })
    this.animate(600, POP_CURVE, 1300, (): void => {
      this.sparkScale = 1
    })
    this.schedule(1100, (): void => this.playBlink())
  }

  private playBlink(): void {
    if (this.mood === DittoMood.ASLEEP || this.motionBlocked) {
      return
    }
    this.animate(170, Curve.EaseInOut, 0, (): void => {
      this.eyesScale = 0.12
    })
    this.schedule(170, (): void => {
      this.animate(170, Curve.EaseInOut, 0, (): void => {
        this.eyesScale = 1
      })
    })
  }

  private scheduleIdleBlink(delay: number): void {
    if (!this.blink) {
      return
    }
    this.blinkTimer = setTimeout((): void => {
      this.blinkTimer = -1
      if (this.disposed) {
        return
      }
      this.playBlink()
      this.scheduleIdleBlink(4200 + Math.round(Math.random() * 1800))
    }, delay)
  }

  private startBob(): void {
    if (this.bobTimer !== -1 || this.motionBlocked) {
      return
    }
    let up = true
    const step = (): void => {
      if (this.disposed) {
        return
      }
      const target = up ? -this.avatarSize * 0.05 : this.avatarSize * 0.02
      up = !up
      this.animate(620, Curve.EaseInOut, 0, (): void => {
        this.bobOffset = target
      })
      this.bobTimer = setTimeout(step, 640)
    }
    step()
  }

  private stopBob(): void {
    if (this.bobTimer !== -1) {
      clearTimeout(this.bobTimer)
      this.bobTimer = -1
    }
    if (!this.disposed && this.bobOffset !== 0) {
      this.animate(360, Curve.EaseOut, 0, (): void => {
        this.bobOffset = 0
      })
    }
  }

  private getEyesResource(): Resource {
    if (this.mood === DittoMood.HAPPY) {
      return $r('app.media.ditto_av_eyes_happy')
    }
    if (this.mood === DittoMood.ASLEEP) {
      return $r('app.media.ditto_av_eyes_asleep')
    }
    return $r('app.media.ditto_av_eyes_awake')
  }

  @Builder
  private Layer(resource: Resource) {
    Image(resource)
      .width(this.avatarSize)
      .height(this.avatarSize)
      .objectFit(ImageFit.Fill)
      .draggable(false)
      .syncLoad(true)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      this.Layer($r('app.media.ditto_av_sky'))

      Stack({ alignContent: Alignment.TopStart }) {
        this.Layer($r('app.media.ditto_av_sun'))
        Image($r('app.media.ditto_av_cheeks'))
          .width(this.avatarSize)
          .height(this.avatarSize)
          .objectFit(ImageFit.Fill)
          .opacity(this.cheekOpacity)
          .syncLoad(true)
        Image(this.getEyesResource())
          .width(this.avatarSize)
          .height(this.avatarSize)
          .objectFit(ImageFit.Fill)
          .scale({ x: 1, y: this.eyesScale, centerX: '50%', centerY: '53%' })
          .syncLoad(true)
        Image(this.mood === DittoMood.ASLEEP ? $r('app.media.ditto_av_mouth_asleep') : $r('app.media.ditto_av_mouth_smile'))
          .width(this.avatarSize)
          .height(this.avatarSize)
          .objectFit(ImageFit.Fill)
          .draggable(false)
          .syncLoad(true)
      }
      .width(this.avatarSize)
      .height(this.avatarSize)
      .translate({ y: this.sunOffset + this.bobOffset })

      this.Layer($r('app.media.ditto_av_hills'))

      if (this.avatarSize > 40) {
        Image($r('app.media.ditto_av_spark'))
          .width(this.avatarSize)
          .height(this.avatarSize)
          .objectFit(ImageFit.Fill)
          .scale({ x: this.sparkScale, y: this.sparkScale, centerX: '80%', centerY: '23.5%' })
          .syncLoad(true)
      }
    }
    .width(this.avatarSize)
    .height(this.avatarSize)
    .borderRadius(this.circle ? this.avatarSize / 2 : this.avatarSize * 0.225)
    .clip(true)
    .accessibilityText('Ditto')
  }
}
