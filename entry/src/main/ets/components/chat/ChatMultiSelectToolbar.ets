import { createAppImmersiveMaterial, getCardMaterialPreset } from '../../utils/AppMaterial'
import { ImmersiveMaterialAnchor } from '../ImmersiveMaterialBackdrop'
import { InteractiveMaterialButton } from '../InteractiveMaterialButton'
import { getAppUiState } from '../../state/AppUiState'
import { VisualEffectsMode } from '../../models/ThemeColors'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import {
  MANUSCRIPT_BODY_FONT,
  MANUSCRIPT_HEADING_FONT,
  MANUSCRIPT_BOTTOM_TOOLBAR_HEIGHT
} from '../../utils/ManuscriptVisualUtils'

@ComponentV2
export struct ChatMultiSelectToolbar {
  private static readonly ACTION_SLOT_WIDTH: number = 60
  private static readonly PANEL_CORNER_RADIUS: number = 28

  @Param selectedCount: number = 0
  @Param totalCount: number = 0
  @Event onSelectAll: () => void = () => {}
  @Event onDelete: () => void = () => {}
  @Event onShare: () => void = () => {}
  @Event onCancel: () => void = () => {}

  @Local private panelWidthVp: number = 0
  @Local private panelHeightVp: number = 0

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  @Computed
  private get panelMaterialRenderKey(): string {
    return `${getCardMaterialPreset()}_${this.isDarkMode ? 'dark' : 'light'}`
  }

  private get destructiveButtonBackground(): string {
    return this.isDarkMode ? 'rgba(255, 107, 107, 0.22)' : 'rgba(255, 107, 107, 0.16)'
  }

  private isAllSelected(): boolean {
    return this.totalCount > 0 && this.selectedCount === this.totalCount
  }

  private canToggleSelectAll(): boolean {
    return this.totalCount > 0
  }

  private hasSelection(): boolean {
    return this.selectedCount > 0
  }

  private getSelectAllLabel(): string {
    return this.isAllSelected()
      ? pickLocalizedText('取消全选', 'Deselect')
      : pickLocalizedText('全选', 'Select All')
  }

  private getSelectedCountLabel(): string {
    return pickLocalizedText(`已选 ${this.selectedCount} 条`, `${this.selectedCount} selected`)
  }

  @Builder
  private ToolbarActionButton(
    symbol: Resource,
    label: ResourceStr,
    iconColor: ResourceColor,
    labelColor: ResourceColor,
    enabled: boolean,
    materialColor: ResourceColor,
    onTap: () => void
  ) {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        InteractiveMaterialButton({
          surfaceWidth: 42,
          surfaceHeight: 42,
          buttonType: ButtonType.Circle,
          isEnabled: enabled,
          interactive: true,
          materialColor: enabled ? materialColor : Color.Transparent,
          applyShadow: false,
          accessibilityLabel: label,
          onActivate: (): void => {
            onTap()
          }
        }) {
          SymbolGlyph(symbol)
            .fontSize(18)
            .fontColor([enabled ? iconColor : $r('app.color.text_tertiary')])
        }
      }
      .width(42)
      .height(42)
      .opacity(enabled ? 1 : 0.45)
      .clip(false)

      Text(label)
        .fontSize(11)
        .fontColor(enabled ? labelColor : $r('app.color.text_tertiary'))
        .opacity(enabled ? 1 : 0.6)
        .maxLines(1)
    }
    .width(ChatMultiSelectToolbar.ACTION_SLOT_WIDTH)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private ManuscriptTextAction(label: ResourceStr, color: ResourceColor, primary: boolean,
    enabled: boolean, onTap: () => void) {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      Text(label)
        .fontFamily(primary ? MANUSCRIPT_HEADING_FONT : MANUSCRIPT_BODY_FONT)
        .fontSize(primary ? 13 : 12)
        .fontWeight(primary ? 600 : FontWeight.Medium)
        .fontColor(enabled ? color : getAppUiState().themeTextTertiary)
        .letterSpacing(primary ? 1.6 : 1.1)
        .padding({ left: 2, right: 2, bottom: primary ? 2 : 0 })
        .border({ width: primary ? { bottom: 1 } : 0, color: this.themePrimary })
    }
    .height(40)
    .padding({ left: 2, right: 2 })
    .backgroundColor(Color.Transparent)
    .borderRadius(0)
    .enabled(enabled)
    .opacity(enabled ? 1 : 0.45)
    .onClick(() => {
      onTap()
    })
  }

  @Builder
  private ManuscriptToolbar() {
    Row({ space: 0 }) {
      Text(`— ${this.selectedCount} selected —`)
        .fontFamily(MANUSCRIPT_BODY_FONT)
        .fontSize(11)
        .fontColor(getAppUiState().themeTextTertiary)
        .fontFeature('tnum')

      Blank()

      Row({ space: 20 }) {
        this.ManuscriptTextAction($r('app.string.cancel'), getAppUiState().themeTextPrimary, false,
          true, (): void => this.onCancel())
        this.ManuscriptTextAction(this.getSelectAllLabel(), this.themePrimary, true,
          this.canToggleSelectAll(), (): void => this.onSelectAll())
        this.ManuscriptTextAction($r('app.string.menu_share'), getAppUiState().themeTextPrimary, false,
          this.hasSelection(), (): void => this.onShare())
        this.ManuscriptTextAction($r('app.string.delete'), $r('app.color.status_error'), false,
          this.hasSelection(), (): void => this.onDelete())
      }
      .height(MANUSCRIPT_BOTTOM_TOOLBAR_HEIGHT)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(MANUSCRIPT_BOTTOM_TOOLBAR_HEIGHT)
    .padding({ left: 20, right: 20 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(getAppUiState().themeBackground)
    .border({ width: { top: 1 }, color: getAppUiState().themeDivider })
    .borderRadius(0)
    .hitTestBehavior(HitTestMode.Default)
    .onTouch((event: TouchEvent): void => {
      event.stopPropagation()
    })
  }

  build() {
    if (this.isManuscriptMode) {
      this.ManuscriptToolbar()
    } else {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.panelWidthVp > 0 && this.panelHeightVp > 0) {
          ForEach([this.panelMaterialRenderKey], (_key: string) => {
            ImmersiveMaterialAnchor({
              surfaceWidth: this.panelWidthVp,
              surfaceHeight: this.panelHeightVp,
              cornerRadius: ChatMultiSelectToolbar.PANEL_CORNER_RADIUS,
              materialFactory: () => createAppImmersiveMaterial({
                materialColor: Color.Transparent,
                applyShadow: true,
                interactive: false,
                lightEffect: {}
              }),
              fallbackShadow: true
            })
          }, (key: string): string => key)
        }

        Column({ space: 10 }) {
          Text(this.getSelectedCountLabel())
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .fontFeature('tnum')

          Row({ space: 10 }) {
            this.ToolbarActionButton(
              $r('sys.symbol.xmark'),
              $r('app.string.cancel'),
              $r('app.color.text_primary'),
              $r('app.color.text_secondary'),
              true,
              Color.Transparent,
              (): void => {
                this.onCancel()
              }
            )
            this.ToolbarActionButton(
              this.isAllSelected() ? $r('sys.symbol.minus_circle') : $r('sys.symbol.checkmark_circle'),
              this.getSelectAllLabel(),
              this.themePrimary,
              $r('app.color.text_secondary'),
              this.canToggleSelectAll(),
              Color.Transparent,
              (): void => {
                this.onSelectAll()
              }
            )
            this.ToolbarActionButton(
              $r('sys.symbol.share'),
              $r('app.string.menu_share'),
              $r('app.color.text_primary'),
              $r('app.color.text_secondary'),
              this.hasSelection(),
              Color.Transparent,
              (): void => {
                this.onShare()
              }
            )
            this.ToolbarActionButton(
              $r('sys.symbol.trash'),
              $r('app.string.delete'),
              $r('app.color.status_error'),
              $r('app.color.status_error'),
              this.hasSelection(),
              this.destructiveButtonBackground,
              (): void => {
                this.onDelete()
              }
            )
          }
          .alignItems(VerticalAlign.Top)
        }
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 16, right: 16, top: 14, bottom: 14 })
        .backgroundColor(Color.Transparent)
        .borderRadius(ChatMultiSelectToolbar.PANEL_CORNER_RADIUS)
        .clip(false)
        .hitTestBehavior(HitTestMode.Default)
        .onTouch((event: TouchEvent): void => {
          event.stopPropagation()
        })
        .onSizeChange((_oldSize: SizeOptions, newSize: SizeOptions): void => {
          const width = Number(newSize.width)
          const height = Number(newSize.height)
          if (Number.isFinite(width) && width > 0 && Math.abs(width - this.panelWidthVp) > 0.1) {
            this.panelWidthVp = width
          }
          if (Number.isFinite(height) && height > 0 && Math.abs(height - this.panelHeightVp) > 0.1) {
            this.panelHeightVp = height
          }
        })
      }
      .clip(false)
    }
  }
}
