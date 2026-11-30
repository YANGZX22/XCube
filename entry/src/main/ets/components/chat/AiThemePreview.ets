import { SegmentButtonV2Items } from '@kit.ArkUI'
import { ImmersiveSegmentButton } from '../settings/ImmersiveSegmentButton'
import { ThemeChatSample } from './ThemeChatSample'
import { ImmersiveListSurface } from '../ImmersiveListSurface'
import { ImmersiveButtonSurface } from '../ImmersiveButtonSurface'
import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { ColorTheme, getThemeById, ThemePalette, VisualEffectsMode } from '../../models/ThemeColors'
import { ServiceRegistry } from '../../services/ServiceRegistry'
import { getThemeService } from '../../services/ThemeService'
import { getAppUiState } from '../../state/AppUiState'
import { THEME_COLOR_ROLES, ThemeColorRole, themeRoleColor } from '../../utils/AiThemeUtils'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { showToast } from '../../utils/ToastUtil'

@ComponentV2
export struct AiThemePreview {
  @Param palette: ThemePalette = getThemeById(ColorTheme.LAVENDER)
  @Param inSheet: boolean = false
  @Event onApplied: () => void = (): void => {}
  @Local dark: boolean = getAppUiState().isDarkMode
  private modes: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.theme_light') }, { text: $r('app.string.theme_dark') }
  ])
  @Local expanded: boolean = false
  @Local saving: boolean = false

  @Computed
  private get active(): boolean {
    return getAppUiState().colorTheme === ColorTheme.AI && !this.manuscript &&
      JSON.stringify(getThemeService().aiTheme.palette) === JSON.stringify(this.palette)
  }

  private get manuscript(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private async approve(): Promise<void> {
    if (this.saving || this.active) return
    this.saving = true
    try {
      const settings = ServiceRegistry.settings()
      await settings.setColorTheme(ColorTheme.AI, this.inSheet ? undefined : this.palette)
      if (this.manuscript) await settings.setVisualEffectsMode(VisualEffectsMode.OFF)
      this.onApplied()
    } catch (error) {
      showToast(this.getUIContext(), pickLocalizedText('主题保存失败，请重试。', 'Could not save the theme. Try again.'))
    } finally {
      this.saving = false
    }
  }

  @Builder
  private ColorValue(color: string) {
    Row({ space: 4 }) {
      Column().width(10).height(10).borderRadius(5).backgroundColor(color)
        .border({ color: getAppUiState().themeDivider, width: 0.5 })
      Text(color).fontSize(10).fontColor(getAppUiState().themeTextSecondary)
    }
    .width(64)
  }

  private actionLabel(primary: boolean): string {
    if (!primary) return this.expanded ? pickLocalizedText('收起配色', 'Hide colors') : pickLocalizedText('查看配色', 'View colors')
    if (this.active) return pickLocalizedText('正在使用', 'In use')
    if (this.manuscript) return pickLocalizedText('退出手稿并使用', 'Exit manuscript and apply')
    return this.inSheet ? pickLocalizedText('使用主题', 'Use theme') : pickLocalizedText('批准并使用', 'Approve and apply')
  }

  @Builder
  private ActionButton(primary: boolean) {
    ImmersiveButtonSurface({
      cornerRadius: 17,
      fallbackShadow: false,
      materialFactory: () => createAppImmersiveMaterial({
        materialColor: primary ? withColorAlpha(getAppUiState().themePrimary, '24') : Color.Transparent,
        applyShadow: false, interactive: true, lightEffect: {}
      })
    }) {
      Button(this.actionLabel(primary))
        .height(34)
        .padding({ left: 12, right: 12 })
        .fontSize(13)
        .fontWeight(primary ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(primary ? getAppUiState().themePrimary : getAppUiState().themeTextSecondary)
        .backgroundColor(Color.Transparent)
        .enabled(!primary || (!this.saving && !this.active))
        .onClick((): void => {
          if (primary) this.approve()
          else this.expanded = !this.expanded
        })
    }
  }

  @Builder
  private PreviewContent() {
    Column({ space: 10 }) {
      Text(pickLocalizedText('主题预览', 'Theme preview'))
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(getAppUiState().themeTextPrimary)
        .width('100%')
        .textAlign(this.inSheet ? TextAlign.Center : TextAlign.Start)
      ImmersiveSegmentButton({
        items: this.modes, selectedIndex: this.dark ? 1 : 0,
        onSelectIndex: (index: number): void => { this.dark = index === 1 }
      })
      ThemeChatSample({ palette: this.palette, dark: this.dark })

      if (this.expanded) {
        Row({ space: 6 }) {
          Blank()
          Text(pickLocalizedText('浅色', 'Light')).width(64).fontSize(11).fontColor(getAppUiState().themeTextSecondary)
          Text(pickLocalizedText('深色', 'Dark')).width(64).fontSize(11).fontColor(getAppUiState().themeTextSecondary)
        }
        .width('100%')
        ForEach(THEME_COLOR_ROLES, (role: ThemeColorRole) => {
          Row({ space: 6 }) {
            Text(pickLocalizedText(role.zh, role.en))
              .fontSize(12)
              .fontColor(getAppUiState().themeTextPrimary)
              .layoutWeight(1)
            this.ColorValue(themeRoleColor(this.palette.light, role.key))
            this.ColorValue(themeRoleColor(this.palette.dark, role.key))
          }
          .width('100%')
        }, (role: ThemeColorRole): string => role.key)
      }
      Row({ space: 6 }) {
        this.ActionButton(false)
        Blank()
        this.ActionButton(true)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(12)
    .backgroundColor(Color.Transparent)
  }

  build() {
    if (this.inSheet) {
      this.PreviewContent()
    } else {
      Column() {
        ImmersiveListSurface({ isImmersive: true, receivePointLight: true, cornerRadius: 16 }) {
          this.PreviewContent()
        }
      }
      .margin({ top: 6, bottom: 4 })
    }
  }
}
