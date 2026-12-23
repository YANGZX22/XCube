import { createAppImmersiveMaterial, getCardMaterialPreset } from '../utils/AppMaterial'
import { ImmersiveMaterialAnchor } from './ImmersiveMaterialBackdrop'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'
import { getAppUiState } from '../state/AppUiState'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'

/**
 * 多选工具栏组件
 * 用于消息/会话多选模式下的批量操作，接入档位沉浸光感材质
 */
@ComponentV2
export struct MultiSelectToolbar {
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

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  @Computed
  private get panelMaterialRenderKey(): string {
    return `${getCardMaterialPreset()}_${this.isDarkMode ? 'dark' : 'light'}`
  }

  private get destructiveButtonMaterialColor(): string {
    return this.isDarkMode ? 'rgba(255, 107, 107, 0.22)' : 'rgba(255, 107, 107, 0.16)'
  }

  private isAllSelected(): boolean {
    return this.totalCount > 0 && this.selectedCount === this.totalCount
  }

  private hasSelection(): boolean {
    return this.selectedCount > 0
  }

  private canToggleSelectAll(): boolean {
    return this.totalCount > 0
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
  private ToolbarAction(symbol: Resource, label: ResourceStr, color: ResourceColor, enabled: boolean,
    destructive: boolean, onTap: () => void) {
    Column({ space: 5 }) {
      Stack({ alignContent: Alignment.Center }) {
        InteractiveMaterialButton({
          surfaceWidth: 42,
          surfaceHeight: 42,
          buttonType: ButtonType.Circle,
          isEnabled: enabled,
          interactive: true,
          materialColor: destructive && enabled ? this.destructiveButtonMaterialColor : Color.Transparent,
          applyShadow: false,
          accessibilityLabel: label,
          onActivate: (): void => {
            onTap()
          }
        }) {
          SymbolGlyph(symbol)
            .fontSize(18)
            .fontColor([enabled ? color : $r('app.color.text_tertiary')])
        }
      }
      .width(42)
      .height(42)
      .opacity(enabled ? 1 : 0.45)
      .clip(false)

      Text(label)
        .fontSize(11)
        .fontColor(enabled ? color : $r('app.color.text_tertiary'))
        .opacity(enabled ? 1 : 0.6)
        .maxLines(1)
    }
    .width(64)
    .alignItems(HorizontalAlign.Center)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.panelWidthVp > 0 && this.panelHeightVp > 0) {
        ForEach([this.panelMaterialRenderKey], (_key: string) => {
          ImmersiveMaterialAnchor({
            surfaceWidth: this.panelWidthVp,
            surfaceHeight: this.panelHeightVp,
            cornerRadius: MultiSelectToolbar.PANEL_CORNER_RADIUS,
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

      Column({ space: 8 }) {
        Text(this.getSelectedCountLabel())
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .fontFeature('tnum')

        Row({ space: 10 }) {
          this.ToolbarAction(
            $r('sys.symbol.xmark'),
            $r('app.string.cancel'),
            $r('app.color.text_secondary'),
            true,
            false,
            (): void => {
              this.onCancel()
            }
          )
          this.ToolbarAction(
            this.isAllSelected() ? $r('sys.symbol.minus_circle') : $r('sys.symbol.checkmark_circle'),
            this.getSelectAllLabel(),
            this.themePrimary,
            this.canToggleSelectAll(),
            false,
            (): void => {
              this.onSelectAll()
            }
          )
          this.ToolbarAction(
            $r('sys.symbol.share'),
            $r('app.string.menu_share'),
            $r('app.color.text_secondary'),
            this.hasSelection(),
            false,
            (): void => {
              this.onShare()
            }
          )
          this.ToolbarAction(
            $r('sys.symbol.trash'),
            $r('app.string.delete'),
            $r('app.color.status_error'),
            this.hasSelection(),
            true,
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
      .borderRadius(MultiSelectToolbar.PANEL_CORNER_RADIUS)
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
