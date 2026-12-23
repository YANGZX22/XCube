import { getSettingsTypography, SETTINGS_HEADING_CONTENT_GAP } from './SettingsTypography'
import { getAppUiState } from '../../state/AppUiState'
import { SelectMaterialModifier } from '../../utils/WrappedMaterialSupport'

export const SETTINGS_FORM_VALUE_FONT_SIZE: number = 14
export const SETTINGS_FORM_FIELD_HEIGHT: number = 44
export const SETTINGS_FORM_FIELD_RADIUS: number = 14
export const SETTINGS_FORM_FIELD_PADDING_X: number = 14
export const SETTINGS_SHEET_SECTION_GAP: number = 14
export const SETTINGS_SHEET_CARD_PADDING: number = 16
export const SETTINGS_SHEET_FIELD_GAP: number = 12
export const SETTINGS_SHEET_ACTION_BUTTON_HEIGHT: number = 44

export function getSheetSectionCardBg(isDarkMode: boolean): string {
  return isDarkMode ? '#14FFFFFF' : '#EBFFFFFF'
}

export function getSheetSectionCardBorder(isDarkMode: boolean): string {
  return isDarkMode ? '#1FFFFFFF' : '#12000000'
}

@ComponentV2
export struct SettingsFormSelect {
  @Require @Param label: ResourceStr
  @Require @Param options: SelectOption[]
  @Require @Param selectedIndex: number
  @Param displayValue: ResourceStr | undefined = undefined
  @Event onSelect: (index: number, value: string) => void = (_index: number, _value: string): void => {}

  build() {
    Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
      Text(this.label)
        .font(getSettingsTypography().fieldLabel)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')

      Select(this.options)
        .selected(this.selectedIndex)
        .value(this.displayValue ?? this.options[this.selectedIndex]?.value ?? '')
        .onSelect((index: number, value: string): void => this.onSelect(index, value))
        .font({ size: SETTINGS_FORM_VALUE_FONT_SIZE })
        .fontColor($r('app.color.text_primary'))
        .selectedOptionFontColor(getAppUiState().themePrimary)
        .width('100%')
        .height(SETTINGS_FORM_FIELD_HEIGHT)
        .align(Alignment.Start)
        .menuAlign(MenuAlignType.START)
        .borderRadius(SETTINGS_FORM_FIELD_RADIUS)
        .attributeModifier(new SelectMaterialModifier())
        .padding({ left: 10, right: 10 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
