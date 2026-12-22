// 模型在普通对话中召唤 Ditto 伙伴创建提醒后弹出的主人公庆祝浮层动画。
import { curves } from '@kit.ArkUI'
import { DittoMood } from '../../models/DittoModels'
import {
  addDittoSignalListener,
  consumeLatestDittoCreatedReminder,
  DITTO_SIGNAL_REMINDER_CREATED,
  DittoCreatedReminderPayload,
  requestOpenDittoDesk
} from '../../services/DittoSignals'
import { getAppUiState } from '../../state/AppUiState'
import { isChineseAppLanguage } from '../../utils/LocalizedTextUtils'
import { DittoAvatar } from './DittoAvatar'
import {
  DITTO_BODY_FONT,
  DITTO_DAWN,
  DITTO_HEADING_FONT,
  DITTO_PINK,
  DITTO_PINK_INK,
  DITTO_PLUM,
  DITTO_SUN_TOP,
  ensureDittoFonts
} from './DittoTheme'

const SPRING_POP: ICurve = curves.springMotion(0.42, 0.72)

@ComponentV2
export struct DittoSummonCelebrationOverlay {
  @Local private visible: boolean = false
  @Local private cardScale: number = 0.76
  @Local private cardOffsetY: number = 28
  @Local private cardOpacity: number = 0
  @Local private haloScale: number = 0.6
  @Local private haloOpacity: number = 0
  @Local private playTick: number = 0
  @Local private payload: DittoCreatedReminderPayload | null = null

  private unsubscribe: (() => void) | null = null
  private dismissTimer: number = -1
  private hideTimer: number = -1
  private disposed: boolean = false

  private get zh(): boolean {
    return isChineseAppLanguage()
  }

  private get dark(): boolean {
    return getAppUiState().isDarkMode
  }

  aboutToAppear(): void {
    ensureDittoFonts()
    this.disposed = false
    this.unsubscribe = addDittoSignalListener((signal: string): void => {
      if (signal === DITTO_SIGNAL_REMINDER_CREATED) {
        const next = consumeLatestDittoCreatedReminder()
        if (next !== null) {
          this.present(next)
        }
      }
    })
  }

  aboutToDisappear(): void {
    this.disposed = true
    if (this.unsubscribe !== null) {
      this.unsubscribe()
      this.unsubscribe = null
    }
    this.clearTimers()
  }

  private clearTimers(): void {
    if (this.dismissTimer !== -1) {
      clearTimeout(this.dismissTimer)
      this.dismissTimer = -1
    }
    if (this.hideTimer !== -1) {
      clearTimeout(this.hideTimer)
      this.hideTimer = -1
    }
  }

  private present(next: DittoCreatedReminderPayload): void {
    if (this.disposed) {
      return
    }
    this.clearTimers()
    this.payload = next
    this.playTick += 1
    this.cardScale = 0.76
    this.cardOffsetY = 28
    this.cardOpacity = 0
    this.haloScale = 0.65
    this.haloOpacity = 0.55
    this.visible = true

    setTimeout((): void => {
      if (this.disposed) {
        return
      }
      try {
        this.getUIContext().animateTo({ duration: 520, curve: SPRING_POP }, (): void => {
          this.cardScale = 1
          this.cardOffsetY = 0
          this.cardOpacity = 1
        })
        this.getUIContext().animateTo({ duration: 1100, curve: Curve.EaseOut }, (): void => {
          this.haloScale = 1.55
          this.haloOpacity = 0
        })
      } catch (_error) {
        this.cardScale = 1
        this.cardOffsetY = 0
        this.cardOpacity = 1
        this.haloOpacity = 0
      }
    }, 20)

    this.dismissTimer = setTimeout((): void => {
      this.dismissTimer = -1
      this.dismiss()
    }, 3600)
  }

  private dismiss(): void {
    if (this.disposed || !this.visible) {
      return
    }
    this.clearTimers()
    try {
      this.getUIContext().animateTo({ duration: 260, curve: Curve.EaseIn }, (): void => {
        this.cardScale = 0.92
        this.cardOffsetY = -16
        this.cardOpacity = 0
      })
    } catch (_error) {
      this.cardOpacity = 0
    }
    this.hideTimer = setTimeout((): void => {
      this.hideTimer = -1
      if (!this.disposed) {
        this.visible = false
        this.payload = null
      }
    }, 270)
  }

  build() {
    if (this.visible && this.payload !== null) {
      Stack({ alignContent: Alignment.Center }) {
        Column({ space: 12 }) {
          // Ditto 主人公日出动画 + 柔和光环扩散
          Stack({ alignContent: Alignment.Center }) {
            Stack()
              .width(104)
              .height(104)
              .borderRadius(52)
              .radialGradient({
                center: ['50%', '50%'],
                radius: 52,
                colors: [
                  [this.dark ? '#52FF9A4D' : '#55FFD27A', 0],
                  [this.dark ? '#1EFF7A30' : '#20FFB23E', 0.58],
                  ['#00FF7A30', 1]
                ]
              })

            Rect({ width: 76, height: 76 })
              .radius(22)
              .fill(Color.Transparent)
              .stroke(DITTO_SUN_TOP)
              .strokeWidth(2.5)
              .scale({ x: this.haloScale, y: this.haloScale })
              .opacity(this.haloOpacity)

            DittoAvatar({
              avatarSize: 72,
              mood: DittoMood.HAPPY,
              circle: false,
              animateOnAppear: true,
              busy: true,
              playTick: this.playTick
            })
          }
          .width(104)
          .height(96)

          Column({ space: 4 }) {
            Text(this.payload.isAiTask === true ?
              (this.zh ? 'Ditto 伙伴已接手' : 'Ditto is on it!') :
              (this.zh ? 'Ditto 伙伴已记下' : 'Ditto got it!'))
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.dark ? '#FF85B8' : '#C41D63')

            Text(this.payload.title)
              .fontFamily(DITTO_HEADING_FONT)
              .fontSize(17.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.dark ? '#F4F1FA' : DITTO_PLUM)
              .maxLines(2)
              .textAlign(TextAlign.Center)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Text(this.payload.detailText !== undefined && this.payload.detailText !== '' ?
              this.payload.detailText :
              `${this.payload.scheduleText} · ${this.payload.ringAlert ? (this.zh ? '响铃提醒' : 'Ring') : (this.zh ? '普通通知' : 'Notification')}`)
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(12.5)
              .fontColor(this.dark ? '#CDC5DF' : '#5B4E78')
              .maxLines(2)
              .textAlign(TextAlign.Center)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Center)
          .width('100%')

          Row({ space: 10 }) {
            Text(this.zh ? '知道了' : 'Got it')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(13)
              .fontColor(this.dark ? '#CDC5DF' : '#5B4E78')
              .padding({ left: 16, right: 16, top: 8, bottom: 8 })
              .borderRadius(999)
              .backgroundColor(this.dark ? '#1CFFFFFF' : '#121E1433')
              .onClick((): void => this.dismiss())

            Text(this.zh ? '去 Ditto 看看' : 'Open Ditto')
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(DITTO_PINK_INK)
              .padding({ left: 16, right: 16, top: 8, bottom: 8 })
              .borderRadius(999)
              .backgroundColor(DITTO_PINK)
              .onClick((): void => {
                this.dismiss()
                setTimeout((): void => requestOpenDittoDesk(''), 120)
              })
          }
          .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Center)
        .width(268)
        .padding({ left: 20, right: 20, top: 18, bottom: 18 })
        .borderRadius(26)
        .linearGradient({
          angle: 145,
          colors: this.dark ?
            [['#2F1F52', 0], ['#21153B', 0.62], [DITTO_PLUM, 1]] :
            [[DITTO_DAWN, 0], ['#FDEAF3', 0.62], ['#F3ECFF', 1]]
        })
        .border({ width: 1, color: this.dark ? '#55FF4F9A' : '#40FF4F9A' })
        .shadow({
          radius: 32,
          color: this.dark ? '#66000000' : '#2E3A1C6B',
          offsetX: 0,
          offsetY: 12
        })
        .scale({ x: this.cardScale, y: this.cardScale })
        .translate({ y: this.cardOffsetY })
        .opacity(this.cardOpacity)
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.Transparent)
    }
  }
}
