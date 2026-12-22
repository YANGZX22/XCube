// Ditto 通用沉浸光感按钮：自动测量宽度的胶囊主按钮、自适应内容宽度的光感胶囊、带图标的圆形按钮。
import { InteractiveMaterialButton } from '../InteractiveMaterialButton'
import { shouldUseWrappedMaterial } from '../../utils/WrappedMaterialSupport'
import { DittoTopBarIcon, DittoTopBarIconKind } from './DittoTopBarIcon'
import { DITTO_BODY_FONT, ensureDittoFonts } from './DittoTheme'

@ComponentV2
export struct DittoPillMaterialButton {
  @Param label: string = ''
  @Param symbol: Resource | undefined = undefined
  @Param imageResource: Resource | undefined = undefined
  @Param surfaceHeight: number = 44
  @Param horizontalPadding: number = 14
  @Param fontSize: number = 13.5
  @Param fontWeight: FontWeight = FontWeight.Medium
  @Param materialColor: ResourceColor = Color.Transparent
  @Param fallbackBackgroundColor: ResourceColor = Color.Transparent
  @Param textColor: ResourceColor = $r('app.color.text_primary')
  @Param iconColor: ResourceColor = $r('app.color.text_primary')
  @Param iconSize: number = 15
  @Param tabularNums: boolean = false
  @Param progress: number = -1
  @Param progressColors: Array<[ResourceColor, number]> = []
  @Param isEnabled: boolean = true
  @Param busy: boolean = false
  @Event onActivate: () => void = (): void => {}
  @Local private measuredWidth: number = 0

  aboutToAppear(): void {
    ensureDittoFonts()
  }

  @Builder
  private PillContent() {
    Row({ space: 6 }) {
      if (this.busy) {
        LoadingProgress()
          .width(this.iconSize)
          .height(this.iconSize)
          .color(this.iconColor)
      } else if (this.symbol !== undefined) {
        SymbolGlyph(this.symbol)
          .fontSize(this.iconSize)
          .fontColor([this.iconColor])
      } else if (this.imageResource !== undefined) {
        Image(this.imageResource)
          .width(this.iconSize)
          .height(this.iconSize)
      }
      Text(this.label)
        .fontFamily(DITTO_BODY_FONT)
        .fontSize(this.fontSize)
        .fontWeight(this.fontWeight)
        .fontColor(this.textColor)
        .fontFeature(this.tabularNums ? '"tnum" on' : 'normal')
        .maxLines(1)
    }
    .height(this.surfaceHeight)
    .padding({ left: this.horizontalPadding, right: this.horizontalPadding })
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 透明占位用于精确测量自适应胶囊宽度，避免固定宽度裁切多语言或大数字。
      Row() {
        this.PillContent()
      }
      .opacity(0)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no-hide-descendants')
      .onAreaChange((_old: Area, area: Area): void => {
        const width = Math.ceil(Number(area.width))
        if (Number.isFinite(width) && width > 0 && Math.abs(width - this.measuredWidth) > 0.5) {
          this.measuredWidth = width
        }
      })

      if (this.measuredWidth > 0) {
        InteractiveMaterialButton({
          surfaceWidth: this.measuredWidth,
          surfaceHeight: this.surfaceHeight,
          buttonType: ButtonType.Capsule,
          cornerRadius: this.surfaceHeight / 2,
          materialColor: this.materialColor,
          applyShadow: true,
          isEnabled: this.isEnabled && !this.busy,
          accessibilityLabel: this.label,
          onActivate: (): void => this.onActivate()
        }) {
          Stack({ alignContent: Alignment.Start }) {
            if (this.progress > 0) {
              Column()
                .width(`${Math.max(0, Math.min(1, this.progress)) * 100}%`)
                .height(this.surfaceHeight)
                .linearGradient({
                  direction: GradientDirection.Right,
                  colors: this.progressColors.length > 0 ? this.progressColors : [
                    ['#2E7C5CFF', 0],
                    ['#38FF4F9A', 0.6],
                    ['#33FFB23E', 1]
                  ]
                })
            }
            Row() {
              this.PillContent()
            }
            .width(this.measuredWidth)
            .height(this.surfaceHeight)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
          }
          .width(this.measuredWidth)
          .height(this.surfaceHeight)
          .borderRadius(this.surfaceHeight / 2)
          .clip(true)
          .backgroundColor(shouldUseWrappedMaterial() ? Color.Transparent : this.fallbackBackgroundColor)
          .opacity(this.isEnabled ? 1 : 0.5)
        }
      }
    }
    .height(this.surfaceHeight)
    .clip(false)
  }
}

@ComponentV2
export struct DittoWideMaterialButton {
  @Param label: string = ''
  @Param symbol: Resource | undefined = undefined
  @Param surfaceHeight: number = 52
  @Param fontSize: number = 15.5
  @Param iconSize: number = 17
  @Param materialColor: ResourceColor = Color.Transparent
  @Param fallbackBackgroundColor: ResourceColor = Color.Transparent
  @Param textColor: ResourceColor = $r('app.color.text_primary')
  @Param iconColor: ResourceColor | undefined = undefined
  @Param isEnabled: boolean = true
  @Param busy: boolean = false
  @Event onActivate: () => void = (): void => {}
  @Local private measuredWidth: number = 0

  build() {
    Stack() {
      if (this.measuredWidth > 0) {
        InteractiveMaterialButton({
          surfaceWidth: this.measuredWidth,
          surfaceHeight: this.surfaceHeight,
          buttonType: ButtonType.Capsule,
          cornerRadius: this.surfaceHeight / 2,
          materialColor: this.materialColor,
          applyShadow: true,
          isEnabled: this.isEnabled && !this.busy,
          accessibilityLabel: this.label,
          onActivate: (): void => this.onActivate()
        }) {
          Row({ space: 6 }) {
            if (this.busy) {
              LoadingProgress()
                .width(this.iconSize)
                .height(this.iconSize)
                .color(this.iconColor ?? this.textColor)
            } else if (this.symbol !== undefined) {
              SymbolGlyph(this.symbol)
                .fontSize(this.iconSize)
                .fontColor([this.iconColor ?? this.textColor])
            }
            Text(this.label)
              .fontFamily(DITTO_BODY_FONT)
              .fontSize(this.fontSize)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.textColor)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width(this.measuredWidth)
          .height(this.surfaceHeight)
          .borderRadius(this.surfaceHeight / 2)
          .backgroundColor(shouldUseWrappedMaterial() ? Color.Transparent : this.fallbackBackgroundColor)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .opacity(this.isEnabled ? 1 : 0.5)
        }
      }
    }
    .width('100%')
    .height(this.surfaceHeight)
    .clip(false)
    .onSizeChange((_old: SizeOptions, size: SizeOptions): void => {
      const width = Number(size.width)
      if (Number.isFinite(width) && width > 0 && Math.abs(width - this.measuredWidth) > 0.5) {
        this.measuredWidth = width
      }
    })
  }
}

@ComponentV2
export struct DittoCircleMaterialButton {
  @Param symbol: Resource = $r('sys.symbol.xmark')
  @Param topBarIcon: DittoTopBarIconKind | undefined = undefined
  @Param iconPlayTick: number = 0
  @Param iconAppearDelayMs: number = 200
  @Param buttonSize: number = 40
  @Param iconSize: number = 18
  @Param iconColor: ResourceColor = $r('app.color.text_primary')
  @Param materialColor: ResourceColor = Color.Transparent
  @Param label: string = ''
  @Param badge: number = 0
  @Event onActivate: () => void = (): void => {}

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      InteractiveMaterialButton({
        surfaceWidth: this.buttonSize,
        surfaceHeight: this.buttonSize,
        buttonType: ButtonType.Circle,
        materialColor: this.materialColor,
        applyShadow: true,
        accessibilityLabel: this.label,
        onActivate: (): void => this.onActivate()
      }) {
        if (this.topBarIcon !== undefined) {
          DittoTopBarIcon({
            kind: this.topBarIcon,
            iconSize: this.iconSize,
            appearDelayMs: this.iconAppearDelayMs,
            playTick: this.iconPlayTick
          })
        } else {
          SymbolGlyph(this.symbol)
            .fontSize(this.iconSize)
            .fontColor([this.iconColor])
        }
      }
      if (this.badge > 0) {
        Text(this.badge > 9 ? '9+' : `${this.badge}`)
          .fontFamily(DITTO_BODY_FONT)
          .fontSize(9)
          .fontWeight(FontWeight.Bold)
          .fontColor('#22081A')
          .height(15)
          .constraintSize({ minWidth: 15 })
          .padding({ left: 4, right: 4 })
          .textAlign(TextAlign.Center)
          .borderRadius(8)
          .backgroundColor('#FF4F9A')
          .translate({ x: 3, y: -3 })
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .width(this.buttonSize)
    .height(this.buttonSize)
    .clip(false)
  }
}
