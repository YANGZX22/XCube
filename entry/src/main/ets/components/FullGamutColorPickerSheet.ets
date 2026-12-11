import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { getAppUiState } from '../state/AppUiState'
import { generateSoftColor, getAllSoftColors, TRANSPARENT_BG_COLOR } from '../utils/IconGeneratorUtils'
import { ImmersiveButtonSurface } from './ImmersiveButtonSurface'
import { ImmersiveFieldSurface } from './ImmersiveFieldSurface'
import { ImmersiveSheetHeader } from './ImmersiveSheetHeader'
import { getSettingsTypography } from './settings/SettingsTypography'

class RgbColor {
  r: number = 0
  g: number = 0
  b: number = 0

  constructor(r: number, g: number, b: number) {
    this.r = r
    this.g = g
    this.b = b
  }
}

class HsvColor {
  h: number = 0
  s: number = 0
  v: number = 0

  constructor(h: number, s: number, v: number) {
    this.h = h
    this.s = s
    this.v = v
  }
}

const SV_BOX_HEIGHT: number = 180
const SV_THUMB_SIZE: number = 22
const HUE_BAR_HEIGHT: number = 14
const HUE_THUMB_SIZE: number = 22
const HUE_GRADIENT_STOPS: Array<[ResourceColor, number]> = [
  ['#FF0000', 0.0],
  ['#FFFF00', 1 / 6],
  ['#00FF00', 2 / 6],
  ['#00FFFF', 3 / 6],
  ['#0000FF', 4 / 6],
  ['#FF00FF', 5 / 6],
  ['#FF0000', 1.0]
]
const SATURATION_OVERLAY_STOPS: Array<[ResourceColor, number]> = [
  ['#FFFFFFFF', 0.0],
  ['#00FFFFFF', 1.0]
]
const VALUE_OVERLAY_STOPS: Array<[ResourceColor, number]> = [
  ['#00000000', 0.0],
  ['#FF000000', 1.0]
]

function clampNumber(value: number, min: number, max: number): number {
  if (value < min) {
    return min
  }
  if (value > max) {
    return max
  }
  return value
}

function toHexByte(value: number): string {
  const clamped = Math.round(clampNumber(value, 0, 255))
  const hex = clamped.toString(16).toUpperCase()
  return hex.length === 1 ? `0${hex}` : hex
}

function hsvToRgb(h: number, s: number, v: number): RgbColor {
  const normalizedH = ((h % 360) + 360) % 360
  const clampedS = clampNumber(s, 0, 1)
  const clampedV = clampNumber(v, 0, 1)
  const c = clampedV * clampedS
  const x = c * (1 - Math.abs(((normalizedH / 60) % 2) - 1))
  const m = clampedV - c
  let rPrime = 0
  let gPrime = 0
  let bPrime = 0
  if (normalizedH < 60) {
    rPrime = c
    gPrime = x
  } else if (normalizedH < 120) {
    rPrime = x
    gPrime = c
  } else if (normalizedH < 180) {
    gPrime = c
    bPrime = x
  } else if (normalizedH < 240) {
    gPrime = x
    bPrime = c
  } else if (normalizedH < 300) {
    rPrime = x
    bPrime = c
  } else {
    rPrime = c
    bPrime = x
  }
  return new RgbColor(
    Math.round((rPrime + m) * 255),
    Math.round((gPrime + m) * 255),
    Math.round((bPrime + m) * 255)
  )
}

function rgbToHex(rgb: RgbColor): string {
  return `#${toHexByte(rgb.r)}${toHexByte(rgb.g)}${toHexByte(rgb.b)}`
}

function hsvToHex(h: number, s: number, v: number): string {
  return rgbToHex(hsvToRgb(h, s, v))
}

function parseHex6(raw: string): RgbColor | null {
  const cleaned = raw.trim().replace(/^#/, '').toUpperCase()
  if (!/^[0-9A-F]{6}$/.test(cleaned)) {
    return null
  }
  const r = parseInt(cleaned.substring(0, 2), 16)
  const g = parseInt(cleaned.substring(2, 4), 16)
  const b = parseInt(cleaned.substring(4, 6), 16)
  return new RgbColor(r, g, b)
}

function rgbToHsv(rgb: RgbColor): HsvColor {
  const r = clampNumber(rgb.r, 0, 255) / 255
  const g = clampNumber(rgb.g, 0, 255) / 255
  const b = clampNumber(rgb.b, 0, 255) / 255
  const maxVal = Math.max(r, g, b)
  const minVal = Math.min(r, g, b)
  const delta = maxVal - minVal
  let h = 0
  if (delta > 0) {
    if (maxVal === r) {
      h = 60 * (((g - b) / delta) % 6)
    } else if (maxVal === g) {
      h = 60 * (((b - r) / delta) + 2)
    } else {
      h = 60 * (((r - g) / delta) + 4)
    }
    if (h < 0) {
      h += 360
    }
  }
  const s = maxVal === 0 ? 0 : delta / maxVal
  return new HsvColor(h, s, maxVal)
}

@ComponentV2
export struct FullGamutColorPickerSheet {
  @Param initialColor: string = '#7A68F0'
  @Param allowTransparent: boolean = true
  @Event onConfirm: (color: string) => void = (_color: string) => {}
  @Event onCancel: () => void = () => {}

  @Local hsvHue: number = 248
  @Local hsvSaturation: number = 0.57
  @Local hsvValue: number = 0.94
  @Local isTransparent: boolean = false
  @Local hexInput: string = '7A68F0'
  @Local hexInvalid: boolean = false
  @Local svBoxWidth: number = 300
  @Local hueBarWidth: number = 300

  private lastSyncedHex: string = '7A68F0'

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get neutralBorderColor(): string {
    return this.isDarkMode ? '#24FFFFFF' : '#16000000'
  }

  @Computed
  get pureHueHex(): string {
    return hsvToHex(this.hsvHue, 1, 1)
  }

  @Computed
  get selectedHex(): string {
    return hsvToHex(this.hsvHue, this.hsvSaturation, this.hsvValue)
  }

  @Computed
  get currentResultColor(): string {
    return this.isTransparent ? TRANSPARENT_BG_COLOR : this.selectedHex
  }

  @Computed
  get svThumbX(): number {
    return clampNumber(this.hsvSaturation * this.svBoxWidth, 0, this.svBoxWidth) - SV_THUMB_SIZE / 2
  }

  @Computed
  get svThumbY(): number {
    return clampNumber((1 - this.hsvValue) * SV_BOX_HEIGHT, 0, SV_BOX_HEIGHT) - SV_THUMB_SIZE / 2
  }

  @Computed
  get hueThumbX(): number {
    const usable = Math.max(0, this.hueBarWidth - HUE_THUMB_SIZE)
    return clampNumber((this.hsvHue / 360) * usable, 0, usable)
  }

  aboutToAppear(): void {
    this.loadFromColor(this.initialColor)
  }

  private loadFromColor(color: string): void {
    if (color === TRANSPARENT_BG_COLOR && this.allowTransparent) {
      this.isTransparent = true
      const fallbackRgb = parseHex6(this.themePrimary) ?? new RgbColor(122, 104, 240)
      const hsv = rgbToHsv(fallbackRgb)
      this.hsvHue = hsv.h
      this.hsvSaturation = hsv.s
      this.hsvValue = hsv.v
      this.syncHexFromHsv()
      return
    }
    const parsed = parseHex6(color) ?? parseHex6(this.themePrimary) ?? new RgbColor(122, 104, 240)
    const hsv = rgbToHsv(parsed)
    this.isTransparent = false
    this.hsvHue = hsv.h
    this.hsvSaturation = hsv.s
    this.hsvValue = hsv.v
    this.syncHexFromHsv()
  }

  private syncHexFromHsv(): void {
    const hex6 = hsvToHex(this.hsvHue, this.hsvSaturation, this.hsvValue).substring(1)
    this.lastSyncedHex = hex6
    this.hexInput = hex6
    this.hexInvalid = false
  }

  private updateSvFromPoint(localX: number, localY: number): void {
    if (this.svBoxWidth <= 0) {
      return
    }
    this.isTransparent = false
    this.hsvSaturation = clampNumber(localX / this.svBoxWidth, 0, 1)
    this.hsvValue = clampNumber(1 - (localY / SV_BOX_HEIGHT), 0, 1)
    this.syncHexFromHsv()
  }

  private updateHueFromX(localX: number): void {
    if (this.hueBarWidth <= 0) {
      return
    }
    this.isTransparent = false
    const halfThumb = HUE_THUMB_SIZE / 2
    const trackSpan = Math.max(1, this.hueBarWidth - HUE_THUMB_SIZE)
    const ratio = clampNumber((localX - halfThumb) / trackSpan, 0, 1)
    this.hsvHue = ratio * 360
    this.syncHexFromHsv()
  }

  private handleHexTextChange(raw: string): void {
    const cleaned = raw.trim().replace(/^#+/, '').toUpperCase().substring(0, 6)
    if (cleaned === this.lastSyncedHex) {
      this.hexInvalid = false
      return
    }
    this.hexInput = cleaned
    if (cleaned.length === 0) {
      this.hexInvalid = false
      return
    }
    const parsed = parseHex6(cleaned)
    if (parsed !== null) {
      const hsv = rgbToHsv(parsed)
      this.isTransparent = false
      this.hsvHue = hsv.h
      this.hsvSaturation = hsv.s
      this.hsvValue = hsv.v
      this.lastSyncedHex = cleaned
      this.hexInvalid = false
    } else {
      this.hexInvalid = true
    }
  }

  private selectPresetColor(color: string): void {
    const parsed = parseHex6(color)
    if (parsed === null) {
      return
    }
    const hsv = rgbToHsv(parsed)
    this.isTransparent = false
    this.hsvHue = hsv.h
    this.hsvSaturation = hsv.s
    this.hsvValue = hsv.v
    this.syncHexFromHsv()
  }

  private pickRandomColor(): void {
    this.selectPresetColor(generateSoftColor())
  }

  private isPresetSelected(color: string): boolean {
    if (this.isTransparent) {
      return false
    }
    return this.selectedHex.toUpperCase() === color.trim().toUpperCase()
  }

  build() {
    Column() {
      ImmersiveSheetHeader({
        titleFont: getSettingsTypography().pageTitle,
        titleColor: getAppUiState().themeTextPrimary,
        title: $r('app.string.icon_color_picker_title'),
        showTrailing: true,
        trailingColor: this.themePrimary,
        onLeadingClick: (): void => {
          this.onCancel()
        },
        onTrailingClick: (): void => {
          this.onConfirm(this.currentResultColor)
        }
      })

      Column({ space: 16 }) {
        // 1. 全色域 2D 饱和度 × 明度色彩选择框
        Stack({ alignContent: Alignment.TopStart }) {
          Column()
            .width('100%')
            .height(SV_BOX_HEIGHT)
            .backgroundColor(this.pureHueHex)
            .borderRadius(16)

          Column()
            .width('100%')
            .height(SV_BOX_HEIGHT)
            .borderRadius(16)
            .linearGradient({
              direction: GradientDirection.Right,
              colors: SATURATION_OVERLAY_STOPS
            })

          Column()
            .width('100%')
            .height(SV_BOX_HEIGHT)
            .borderRadius(16)
            .linearGradient({
              direction: GradientDirection.Bottom,
              colors: VALUE_OVERLAY_STOPS
            })
            .border({ width: 1, color: this.neutralBorderColor })

          Column()
            .width(SV_THUMB_SIZE)
            .height(SV_THUMB_SIZE)
            .borderRadius(SV_THUMB_SIZE / 2)
            .backgroundColor(this.selectedHex)
            .border({ width: 2.5, color: Color.White })
            .shadow({ radius: 8, color: '#55000000', offsetX: 0, offsetY: 2 })
            .opacity(this.isTransparent ? 0.35 : 1)
            .position({ x: this.svThumbX, y: this.svThumbY })
            .hitTestBehavior(HitTestMode.None)
        }
        .width('100%')
        .height(SV_BOX_HEIGHT)
        .clip(false)
        .onAreaChange((_oldValue: Area, newValue: Area) => {
          if (typeof newValue.width === 'number' && newValue.width > 0) {
            this.svBoxWidth = newValue.width
          }
        })
        .onTouch((event: TouchEvent) => {
          if (event.touches.length > 0 &&
            (event.type === TouchType.Down || event.type === TouchType.Move)) {
            this.updateSvFromPoint(event.touches[0].x, event.touches[0].y)
          }
        })
        .gesture(
          PanGesture({ direction: PanDirection.All, distance: 1 })
            .onActionStart((event: GestureEvent) => {
              if (event.fingerList.length > 0) {
                this.updateSvFromPoint(event.fingerList[0].localX, event.fingerList[0].localY)
              }
            })
            .onActionUpdate((event: GestureEvent) => {
              if (event.fingerList.length > 0) {
                this.updateSvFromPoint(event.fingerList[0].localX, event.fingerList[0].localY)
              }
            })
        )

        // 2. 全光谱色相条（0° - 360°）
        Stack({ alignContent: Alignment.Start }) {
          Row()
            .width('100%')
            .height(HUE_BAR_HEIGHT)
            .borderRadius(HUE_BAR_HEIGHT / 2)
            .linearGradient({
              direction: GradientDirection.Right,
              colors: HUE_GRADIENT_STOPS
            })
            .border({ width: 0.5, color: this.neutralBorderColor })

          Column()
            .width(HUE_THUMB_SIZE)
            .height(HUE_THUMB_SIZE)
            .borderRadius(HUE_THUMB_SIZE / 2)
            .backgroundColor(this.pureHueHex)
            .border({ width: 2.5, color: Color.White })
            .shadow({ radius: 6, color: '#44000000', offsetX: 0, offsetY: 1 })
            .opacity(this.isTransparent ? 0.45 : 1)
            .position({ x: this.hueThumbX, y: (28 - HUE_THUMB_SIZE) / 2 })
            .hitTestBehavior(HitTestMode.None)
        }
        .width('100%')
        .height(28)
        .onAreaChange((_oldValue: Area, newValue: Area) => {
          if (typeof newValue.width === 'number' && newValue.width > 0) {
            this.hueBarWidth = newValue.width
          }
        })
        .onTouch((event: TouchEvent) => {
          if (event.touches.length > 0 &&
            (event.type === TouchType.Down || event.type === TouchType.Move)) {
            this.updateHueFromX(event.touches[0].x)
          }
        })
        .gesture(
          PanGesture({ direction: PanDirection.Horizontal, distance: 1 })
            .onActionStart((event: GestureEvent) => {
              if (event.fingerList.length > 0) {
                this.updateHueFromX(event.fingerList[0].localX)
              }
            })
            .onActionUpdate((event: GestureEvent) => {
              if (event.fingerList.length > 0) {
                this.updateHueFromX(event.fingerList[0].localX)
              }
            })
        )

        // 3. 实时预览 + 六位 RGB 色值输入 + 透明/随机（沉浸光感控件）
        Column({ space: 6 }) {
          Row({ space: 10 }) {
            if (this.isTransparent) {
              Column() {
                Text($r('app.string.icon_none'))
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_tertiary'))
              }
              .width(42)
              .height(42)
              .borderRadius(12)
              .backgroundColor(Color.Transparent)
              .border({ width: 1, color: this.neutralBorderColor })
              .justifyContent(FlexAlign.Center)
            } else {
              Column()
                .width(42)
                .height(42)
                .borderRadius(12)
                .backgroundColor(this.selectedHex)
                .border({ width: 1, color: this.neutralBorderColor })
            }

            // #RRGGBB 六位 RGB 输入框（沉浸光感输入面）
            ImmersiveFieldSurface({ cornerRadius: 14, layoutWeightValue: 1 }) {
              Row({ space: 2 }) {
                Text('#')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_secondary'))
                  .padding({ left: 12 })

                TextInput({ text: this.hexInput, placeholder: '7A68F0' })
                  .layoutWeight(1)
                  .height(42)
                  .backgroundColor(Color.Transparent)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                  .placeholderColor($r('app.color.text_tertiary'))
                  .maxLength(7)
                  .padding({ left: 2, right: 10 })
                  .onChange((value: string) => {
                    this.handleHexTextChange(value)
                  })
              }
              .width('100%')
              .height(42)
              .borderRadius(14)
              .backgroundColor(Color.Transparent)
              .border({
                width: this.hexInvalid ? 1 : 0,
                color: this.hexInvalid ? $r('app.color.status_error') : Color.Transparent
              })
              .alignItems(VerticalAlign.Center)
            }

            // 透明背景开关（沉浸光感按钮）
            if (this.allowTransparent) {
              Stack({ alignContent: Alignment.TopStart }) {
                ImmersiveButtonSurface({
                  materialFactory: () => (createAppImmersiveMaterial({
                    materialColor: this.isTransparent ? this.themePrimary : Color.Transparent,
                    applyShadow: false,
                    interactive: true,
                    lightEffect: { color: undefined }
                  })),
                  fallbackShadow: false,
                  cornerRadius: 14
                }) {
                  Button($r('app.string.color_picker_transparent_short'), { type: ButtonType.Normal, stateEffect: false })
                    .height(42)
                    .fontSize(12.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.isTransparent ? Color.White : $r('app.color.text_primary'))
                    .backgroundColor(Color.Transparent)
                    .borderRadius(14)
                    .padding({ left: 12, right: 12 })
                    .onClick(() => {
                      this.isTransparent = !this.isTransparent
                    })
                }
              }
              .height(42)
              .clip(false)
            }

            // 随机配色按钮（沉浸光感按钮）
            Stack({ alignContent: Alignment.TopStart }) {
              ImmersiveButtonSurface({
                materialFactory: () => (createAppImmersiveMaterial({
                  materialColor: Color.Transparent,
                  applyShadow: false,
                  interactive: true,
                  lightEffect: { color: undefined }
                })),
                fallbackShadow: false,
                cornerRadius: 14
              }) {
                Button({ type: ButtonType.Normal, stateEffect: false }) {
                  SymbolGlyph($r('sys.symbol.wand_and_stars'))
                    .fontSize(17)
                    .fontColor([$r('app.color.text_primary')])
                }
                .width(42)
                .height(42)
                .padding(0)
                .backgroundColor(Color.Transparent)
                .borderRadius(14)
                .onClick(() => {
                  this.pickRandomColor()
                })
              }
            }
            .width(42)
            .height(42)
            .clip(false)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (this.hexInvalid) {
            Text($r('app.string.color_picker_hex_invalid'))
              .fontSize(11.5)
              .fontColor($r('app.color.status_error'))
              .width('100%')
              .padding({ left: 52 })
          }
        }
        .width('100%')

        // 4. 常用推荐色板
        Column({ space: 8 }) {
          Text($r('app.string.color_picker_presets_label'))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')

          Scroll() {
            Row({ space: 10 }) {
              ForEach(getAllSoftColors(), (color: string) => {
                Stack() {
                  Column()
                    .width(30)
                    .height(30)
                    .borderRadius(15)
                    .backgroundColor(color)
                    .border({
                      width: this.isPresetSelected(color) ? 2.5 : 1,
                      color: this.isPresetSelected(color) ? this.themePrimary : this.neutralBorderColor
                    })

                  if (this.isPresetSelected(color)) {
                    SymbolGlyph($r('sys.symbol.checkmark'))
                      .fontSize(13)
                      .fontColor([Color.White])
                  }
                }
                .width(34)
                .height(34)
                .onClick(() => {
                  this.selectPresetColor(color)
                })
              }, (color: string) => color)
            }
            .padding({ top: 2, bottom: 2 })
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 24 })
    }
    .width('100%')
    .backgroundColor(Color.Transparent)
  }
}
