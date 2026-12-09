import { vibrator } from '@kit.SensorServiceKit'
import { VisualEffectsMode } from '../../models/ThemeColors'
import { getAppUiState } from '../../state/AppUiState'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { ImmersiveMaterialAnchor } from '../ImmersiveMaterialBackdrop'

export const CHAT_SIDE_SCROLL_PILL_WIDTH_VP: number = 40
export const CHAT_SIDE_SCROLL_PILL_HEIGHT_VP: number = 176
const PILL_CORNER_RADIUS_VP: number = 20
const PILL_BUTTON_HEIGHT_VP: number = 42

@ComponentV2
export struct ChatSideScrollPill {
  @Param isAtTop: boolean = false
  @Param isAtBottom: boolean = false
  @Event onScrollTop: () => void = (): void => {}
  @Event onScrollPrev: () => void = (): void => {}
  @Event onScrollNext: () => void = (): void => {}
  @Event onScrollBottom: () => void = (): void => {}

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get iconColor(): ResourceColor {
    return this.isDarkMode ? '#F3F4F6' : '#1F2329'
  }

  private triggerTapHaptic(): void {
    vibrator.startVibration({ type: 'preset', effectId: 'haptic.slide' }, { usage: 'touch' }).catch(() => {})
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (!this.isManuscriptMode) {
        ImmersiveMaterialAnchor({
          surfaceWidth: CHAT_SIDE_SCROLL_PILL_WIDTH_VP,
          surfaceHeight: CHAT_SIDE_SCROLL_PILL_HEIGHT_VP,
          cornerRadius: PILL_CORNER_RADIUS_VP
        })
      }

      Column() {
        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.arrow_up_to_line'))
            .fontSize(17)
            .fontColor([this.iconColor])
        }
        .width(CHAT_SIDE_SCROLL_PILL_WIDTH_VP)
        .height(PILL_BUTTON_HEIGHT_VP)
        .backgroundColor(Color.Transparent)
        .borderRadius(PILL_CORNER_RADIUS_VP)
        .enabled(!this.isAtTop)
        .opacity(this.isAtTop ? 0.3 : 0.92)
        .accessibilityText(pickLocalizedText('回到顶部', 'Scroll to top'))
        .onClick((): void => {
          this.triggerTapHaptic()
          this.onScrollTop()
        })

        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.chevron_up'))
            .fontSize(17)
            .fontColor([this.iconColor])
        }
        .width(CHAT_SIDE_SCROLL_PILL_WIDTH_VP)
        .height(PILL_BUTTON_HEIGHT_VP)
        .backgroundColor(Color.Transparent)
        .borderRadius(12)
        .enabled(!this.isAtTop)
        .opacity(this.isAtTop ? 0.3 : 0.92)
        .accessibilityText(pickLocalizedText('上一条消息', 'Previous message'))
        .onClick((): void => {
          this.triggerTapHaptic()
          this.onScrollPrev()
        })

        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(17)
            .fontColor([this.iconColor])
        }
        .width(CHAT_SIDE_SCROLL_PILL_WIDTH_VP)
        .height(PILL_BUTTON_HEIGHT_VP)
        .backgroundColor(Color.Transparent)
        .borderRadius(12)
        .enabled(!this.isAtBottom)
        .opacity(this.isAtBottom ? 0.3 : 0.92)
        .accessibilityText(pickLocalizedText('下一条消息', 'Next message'))
        .onClick((): void => {
          this.triggerTapHaptic()
          this.onScrollNext()
        })

        Button({ type: ButtonType.Normal }) {
          SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
            .fontSize(17)
            .fontColor([this.iconColor])
        }
        .width(CHAT_SIDE_SCROLL_PILL_WIDTH_VP)
        .height(PILL_BUTTON_HEIGHT_VP)
        .backgroundColor(Color.Transparent)
        .borderRadius(PILL_CORNER_RADIUS_VP)
        .enabled(!this.isAtBottom)
        .opacity(this.isAtBottom ? 0.3 : 0.92)
        .accessibilityText(pickLocalizedText('回到底部', 'Scroll to bottom'))
        .onClick((): void => {
          this.triggerTapHaptic()
          this.onScrollBottom()
        })
      }
      .width(CHAT_SIDE_SCROLL_PILL_WIDTH_VP)
      .height(CHAT_SIDE_SCROLL_PILL_HEIGHT_VP)
      .padding({ top: 4, bottom: 4 })
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(this.isManuscriptMode ? getAppUiState().themeSurface : Color.Transparent)
      .borderRadius(this.isManuscriptMode ? 3 : PILL_CORNER_RADIUS_VP)
      .border({
        width: this.isManuscriptMode ? 1 : 0,
        color: this.isManuscriptMode ? getAppUiState().themeDivider : Color.Transparent
      })
    }
    .width(CHAT_SIDE_SCROLL_PILL_WIDTH_VP)
    .height(CHAT_SIDE_SCROLL_PILL_HEIGHT_VP)
    .clip(false)
  }
}
