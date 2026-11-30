import { ThemeColorConfig } from '../../models/ThemeColors'

@ComponentV2
export struct ThemePaletteSwatches {
  @Require @Param colors: ThemeColorConfig

  @Builder
  private PreviewLine(color: string, widthValue: string) {
    Column()
      .width(widthValue)
      .height(8)
      .borderRadius(4)
      .backgroundColor(color)
  }

  build() {
    Column({ space: 14 }) {
      Row({ space: 10 }) {
        Column()
          .layoutWeight(1)
          .height(16)
          .borderRadius(8)
          .backgroundColor(this.colors.background)
          .border({ width: 1, color: this.colors.primaryLight })

        Column()
          .layoutWeight(1)
          .height(16)
          .borderRadius(8)
          .backgroundColor(this.colors.primaryLight)

        Column()
          .layoutWeight(1)
          .height(16)
          .borderRadius(8)
          .backgroundColor(this.colors.primary)
      }
      .width('100%')

      Row({ space: 12 }) {
        Column({ space: 8 }) {
          this.PreviewLine(this.colors.primary, '100%')
          this.PreviewLine(this.colors.primaryLight, '72%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column()
          .width(30)
          .height(30)
          .borderRadius(15)
          .backgroundColor(this.colors.userBubble)
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)
    }
    .width('100%')
    .padding(14)
    .backgroundColor(this.colors.background)
    .borderRadius(18)
    .border({ width: 1, color: this.colors.primaryLight })
  }
}
