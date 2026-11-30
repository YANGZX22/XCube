import { getAppUiState } from '../../state/AppUiState'
import { getHdsStatusBarContentColor } from '../../utils/HdsVisualEffectUtil'

export const APPEARANCE_PREVIEW_STATUS_BAR_HEIGHT = 30

@ComponentV2
export struct AppearancePreviewStatusBar {
  @Builder
  private Icon(symbol: Resource) {
    SymbolGlyph(symbol)
      .fontSize('16vp')
      .renderingStrategy(SymbolRenderingStrategy.SINGLE)
      .fontColor([getHdsStatusBarContentColor()])
  }

  @Builder
  private CellularSignal() {
    Stack() {
      this.Icon($r('sys.symbol.statusbar_signal_short'))
      this.Icon($r('sys.symbol.statusbar_signal_left_top_5G'))
    }
  }

  build() {
    Row() {
      Text('08:08')
        .fontSize('16vp')
        .fontWeight(FontWeight.Medium)
        .fontColor(getHdsStatusBarContentColor())

      Blank().layoutWeight(1)

      Stack() {
        this.Icon($r('sys.symbol.statusbar_wifi_gap_plus_part'))
        this.Icon($r('sys.symbol.statusbar_badge_left_top_7_plus'))
        this.Icon($r('sys.symbol.statusbar_badge_right_bottom_data_lang'))
      }
      this.CellularSignal()
      this.CellularSignal()
      Stack() {
        this.Icon($r('sys.symbol.statusbar_battery_100percent'))
        Text('100')
          .fontSize('11vp')
          .fontWeight(FontWeight.Bold)
          .fontColor(getAppUiState().themeBackground)
          .translate({ x: -1.5 })
      }
    }
    .width('100%')
    .height(APPEARANCE_PREVIEW_STATUS_BAR_HEIGHT)
    .padding({ left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
    .accessibilityLevel('no-hide-descendants')
  }
}
