import { ColorTheme, getThemeById, ThemeColorConfig, ThemePalette, VisualEffectsMode } from '../../models/ThemeColors'
import { getThemeService } from '../../services/ThemeService'
import { getAppUiState } from '../../state/AppUiState'
import { OPEN_THEME_DESIGN_CHAT } from '../../config/BuiltinSkillIds'
import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { AdaptiveBindSheetSize, withAdaptiveSheetOptions } from '../../utils/AdaptiveSheetOptions'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { shouldUseWrappedMaterial } from '../../utils/WrappedMaterialSupport'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../ImmersiveListSurface'
import { AiThemePreview } from '../chat/AiThemePreview'
import { getSettingsTypography, SETTINGS_SUBTITLE_LINE_HEIGHT } from './SettingsTypography'
import { ThemePaletteSwatches } from './ThemePaletteSwatches'
import { HdsSheetContainer } from '../HdsSheetContainer'

@ComponentV2
export struct AiThemeCard {
  @Param darkMode: boolean = false
  @Param titleFamily: string = ''
  @Local previewOpen: boolean = false

  @Computed
  private get approved(): ThemePalette | undefined {
    return getThemeService().aiTheme.palette
  }

  @Computed
  private get colors(): ThemeColorConfig {
    const palette = this.approved ?? getThemeById(getAppUiState().colorTheme)
    return this.darkMode ? palette.dark : palette.light
  }

  private openDesignChat(): void {
    this.getUIContext().getHostContext()?.eventHub.emit(OPEN_THEME_DESIGN_CHAT)
  }

  @Builder
  private SavedPreview() {
    if (this.approved) {
      HdsSheetContainer({
        title: $r('app.string.theme_color_ai'),
        titleFont: getSettingsTypography().pageTitle,
        titleColor: getAppUiState().themeTextPrimary,
        fillHeight: false,
        initialFitHeight: 420,
        maxFitHeightRatio: 0.78,
        onBack: (): void => {
          this.previewOpen = false
        }
      }) {
        Column() {
          AiThemePreview({
            palette: this.approved, inSheet: true,
            onApplied: (): void => { this.previewOpen = false }
          })
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 4, bottom: 16 })
      }
    }
  }

  build() {
    Column() {
      ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
        Column({ space: 2 }) {
          Column({ space: 12 }) {
            ThemePaletteSwatches({ colors: this.colors })
            Row({ space: 4 }) {
              Text($r('app.string.theme_color_ai'))
                .font(getSettingsTypography().itemTitle)
                .fontFamily(this.titleFamily)
                .fontColor(getAppUiState().themeTextPrimary)
                .layoutWeight(1)
              if (this.approved && getAppUiState().colorTheme === ColorTheme.AI &&
                getAppUiState().chatBackgroundDesign === '' &&
                getAppUiState().visualEffectsMode !== VisualEffectsMode.MANUSCRIPT) {
                SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                  .fontSize(18)
                  .fontColor([getAppUiState().themePrimary])
              }
            }
            .width('100%')
          }
          .width('100%')
          .focusable(true)
          .accessibilityGroup(true)
          .accessibilityText(this.approved ? pickLocalizedText('预览 AI 主题', 'Preview AI theme') : pickLocalizedText('创建 AI 主题', 'Create AI theme'))
          .onClick((): void => {
            if (this.approved) this.previewOpen = true
            else this.openDesignChat()
          })

          Button({ type: ButtonType.Normal, stateEffect: true }) {
            Row({ space: 4 }) {
              SymbolGlyph(this.approved ? $r('sys.symbol.arrow_clockwise') : $r('sys.symbol.plus'))
                .fontSize(14)
                .fontColor([getAppUiState().themePrimary])
              if (this.approved) {
                Text($r('app.string.ai_theme_regenerate'))
                  .font(getSettingsTypography().subtitle)
                  .fontColor(getAppUiState().themePrimary)
              }
            }
            .width('100%')
          }
          .width('100%')
          .height(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .padding(0)
          .backgroundColor(Color.Transparent)
          .borderRadius(6)
          .responseRegion({ x: 0, y: 0, width: '100%', height: '145%' })
          .accessibilityText(this.approved ? $r('app.string.ai_theme_regenerate') : $r('app.string.ai_theme_create'))
          .onClick((): void => { this.openDesignChat() })
        }
        .width('100%')
        .padding(12)
      }
    }
    .width('100%')
    .bindSheet($$this.previewOpen, this.SavedPreview(), withAdaptiveSheetOptions({
      height: SheetSize.FIT_CONTENT, dragBar: true, showClose: false,
      preferType: SheetType.BOTTOM, backgroundColor: Color.Transparent,
      blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
      systemMaterial: createAppImmersiveMaterial()
    }, AdaptiveBindSheetSize.STANDARD))
  }
}
