import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { getSettingsTypography } from '../settings/SettingsTypography'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../ImmersiveListSurface'
/**
 * 共享导出选项面板
 * 在 ExportDataPage / WebDAVSyncPage 之间复用,
 * 仅承载 includeAttachments / includeProviders / includePreferences 三个开关。
 */

import { getAppUiState } from '../../state/AppUiState'

@ComponentV2
export struct ExportOptionsPanel {
  @Param includeAttachments: boolean = true
  @Param includeProviders: boolean = true
  @Param includePreferences: boolean = true
  @Event onIncludeAttachmentsChange: (value: boolean) => void = () => {}
  @Event onIncludeProvidersChange: (value: boolean) => void = () => {}
  @Event onIncludePreferencesChange: (value: boolean) => void = () => {}

  build() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column() {
        this.OptionRow(
          $r('app.string.export_include_attachments'),
          this.includeAttachments,
          (value: boolean) => { this.onIncludeAttachmentsChange(value) }
        )
        Divider().color(getAppUiState().themePrimaryLight)
        this.OptionRow(
          $r('app.string.export_include_providers'),
          this.includeProviders,
          (value: boolean) => { this.onIncludeProvidersChange(value) }
        )
        Divider().color(getAppUiState().themePrimaryLight)
        this.OptionRow(
          $r('app.string.export_include_preferences'),
          this.includePreferences,
          (value: boolean) => { this.onIncludePreferencesChange(value) }
        )
      }
      .width('100%')
      .backgroundColor(Color.Transparent)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
    }
  }

  @Builder
  OptionRow(
    title: Resource,
    checked: boolean,
    onChange: (value: boolean) => void
  ) {
    Row() {
      Text(title)
        .font(getSettingsTypography().itemTitle)
        .fontColor(getAppUiState().themeTextPrimary)
        .layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: checked })
        .selectedColor(getAppUiState().themePrimary)
        .systemMaterial(createAppImmersiveMaterial())
        .switchPointColor(Color.White)
        .onChange(onChange)
    }
    .width('100%')
    .padding(16)
  }
}
