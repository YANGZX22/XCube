import { ImmersiveFieldSurface } from './ImmersiveFieldSurface'
import { getSettingsTypography, SETTINGS_HEADING_CONTENT_GAP } from './settings/SettingsTypography'

@ComponentV2
export struct AssistantGreetingNameField {
  @Param value: string = ''
  @Event onChange: (name: string) => void = () => {}

  build() {
    Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
      Text($r('app.string.assistant_greeting_name'))
        .font(getSettingsTypography().fieldLabel)
        .fontColor($r('app.color.text_secondary'))
      ImmersiveFieldSurface({ cornerRadius: 16 }) {
        TextInput({ text: this.value, placeholder: $r('app.string.assistant_greeting_name_placeholder') })
          .width('100%').height(52).borderRadius(16)
          .fontSize(15).fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .backgroundColor(Color.Transparent)
          .padding({ left: 14, right: 14 })
          .accessibilityText($r('app.string.assistant_greeting_name'))
          .onChange((value: string) => this.onChange(value))
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
