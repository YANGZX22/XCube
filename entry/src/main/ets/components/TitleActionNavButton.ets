import { NavIconKey } from '../config/NavIconConfig'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { DRAWN_TITLE_ACTION_SIZE, PlainNavigationButtonModifier } from '../utils/DrawnNavigationSupport'
import { shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'
import { NavIcon } from './NavIcon'

@ComponentV2
export struct TitleActionNavButton {
  @Require @Param iconKey: NavIconKey
  @Param active: boolean = false
  @Param busy: boolean = false
  @Param playTick: number = 0
  @Param iconSize: number = 22
  @Param label: ResourceStr = ''
  @Event onActivate: () => void = (): void => {}
  @Local private replayOnActiveMount: boolean = false

  @Monitor('active')
  onActiveChanged(): void {
    this.replayOnActiveMount = this.active
  }

  build() {
    if (shouldUseWrappedMaterial()) {
      InteractiveMaterialButton({
        surfaceWidth: DRAWN_TITLE_ACTION_SIZE,
        surfaceHeight: DRAWN_TITLE_ACTION_SIZE,
        buttonType: ButtonType.Circle,
        activeState: this.active,
        materialColor: Color.Transparent,
        interactive: true,
        applyShadow: true,
        accessibilityLabel: this.label,
        onActivate: (): void => this.onActivate()
      }) {
        NavIcon({
          iconKey: this.iconKey,
          iconSize: this.iconSize,
          active: this.active,
          busy: this.busy,
          playOnMount: this.replayOnActiveMount,
          playTick: this.playTick
        })
      }
    } else {
      Button({ type: ButtonType.Circle, stateEffect: false }) {
        NavIcon({
          iconKey: this.iconKey,
          iconSize: this.iconSize,
          active: this.active,
          busy: this.busy,
          playTick: this.playTick
        })
      }
      .width(DRAWN_TITLE_ACTION_SIZE)
      .height(DRAWN_TITLE_ACTION_SIZE)
      .padding(0)
      .backgroundColor(withColorAlpha(getAppUiState().themePrimary, '12'))
      .borderRadius(DRAWN_TITLE_ACTION_SIZE / 2)
      .border({ width: 0.5, color: getAppUiState().isDarkMode ? '#40FFFFFF' : '#35FFFFFF' })
      .attributeModifier(new PlainNavigationButtonModifier())
      .accessibilityText(typeof this.label === 'string' ? this.label : '')
      .onClick((): void => this.onActivate())
    }
  }
}
