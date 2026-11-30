import { getAppUiState } from '../../state/AppUiState'
import { InteractiveMaterialButton } from '../InteractiveMaterialButton'
import { NavigationBackIcon } from '../NavigationBackIcon'
import { getSettingsTypography } from '../settings/SettingsTypography'

export const SIDEBAR_HEADER_HEIGHT: number = 56
const CONTROL: number = 40
const GAP: number = 4
const SEARCH_INPUT_ID: string = 'sidebar_session_search_input'

@ComponentV2
export struct ChatSessionSidebarHeader {
  @Param expanded: boolean = false
  @Param favoritesOnly: boolean = false
  @Param query: string = ''
  @Event onExpand: (expanded: boolean) => void = () => {}
  @Event onQuery: (query: string) => void = () => {}
  @Event onFavorites: () => void = () => {}
  @Event onClose: () => void = () => {}
  @Local private headerWidth: number = 0
  private focusTimer: number = -1

  aboutToDisappear(): void {
    clearTimeout(this.focusTimer)
  }

  private focusSearch(): void {
    clearTimeout(this.focusTimer)
    this.focusTimer = setTimeout((): void => {
      if (this.expanded) this.getUIContext().getFocusController().requestFocus(SEARCH_INPUT_ID)
    }, 220)
  }

  private get searchWidth(): number {
    return this.expanded ? Math.max(this.controlSize, this.headerWidth - this.controlSize - GAP) : this.controlSize
  }

  private get controlSize(): number {
    return this.headerWidth > 0 ? Math.max(28, Math.min(CONTROL, (this.headerWidth - 54 - 3 * GAP) / 3)) : CONTROL
  }

  @Builder
  private SearchIcon() {
    Row() {
      Stack() {
        SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(20)
          .fontColor([this.expanded ? getAppUiState().themeTextSecondary : getAppUiState().themeTextPrimary])
      }
      .width(this.controlSize).height(this.controlSize)
    }
    .width('100%').accessibilityLevel('no')
  }

  @Builder
  private SearchCapsule() {
    Stack({ alignContent: Alignment.Start }) {
      InteractiveMaterialButton({
        surfaceWidth: this.searchWidth, surfaceHeight: this.controlSize, cornerRadius: this.controlSize / 2,
        buttonType: ButtonType.Capsule, interactive: !this.expanded,
        accessibilityLabel: $r('app.string.search_sessions_placeholder'),
        onActivate: (): void => this.onExpand(true),
        content: (): void => this.SearchIcon()
      })
      .hitTestBehavior(this.expanded ? HitTestMode.BLOCK_DESCENDANTS : HitTestMode.Transparent)
      .accessibilityLevel(this.expanded ? 'no-hide-descendants' : 'no')
      if (this.expanded) {
        TextInput({ text: this.query, placeholder: $r('app.string.search_sessions_placeholder') })
          .id(SEARCH_INPUT_ID).width('100%').height(this.controlSize).borderRadius(this.controlSize / 2)
          .padding({ left: this.controlSize, right: 10 }).backgroundColor(Color.Transparent)
          .fontSize(16).fontColor(getAppUiState().themeTextPrimary)
          .placeholderColor(getAppUiState().themeTextSecondary).caretColor(getAppUiState().themePrimary)
          .enterKeyType(EnterKeyType.Search).cancelButton({ style: CancelButtonStyle.INPUT })
          .onChange((text: string): void => this.onQuery(text))
          .onSubmit((): void => this.getUIContext().getFocusController().clearFocus())
          .onAppear((): void => this.focusSearch())
          .transition(TransitionEffect.OPACITY.animation({ duration: 140 }))
      }
    }
    .id('sidebar_session_search_capsule')
    .width(this.searchWidth).height(this.controlSize).clip(false)
    .translate({ x: this.expanded ? this.controlSize + GAP : Math.max(0, this.headerWidth - this.controlSize * 2 - GAP) })
  }

  build() {
    Row() {
      Stack({ alignContent: Alignment.Start }) {
        if (this.expanded) {
          Row() {
            InteractiveMaterialButton({
              surfaceWidth: this.controlSize, surfaceHeight: this.controlSize, buttonType: ButtonType.Circle,
              accessibilityLabel: $r('app.string.action_back'), onActivate: (): void => this.onExpand(false)
            }) {
              NavigationBackIcon()
            }
          }
          .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ x: -8 })))
        } else {
          Row({ space: GAP }) {
            Text($r('app.string.EntryAbility_label')).font(getSettingsTypography().pageTitle)
              .fontColor(getAppUiState().themeTextPrimary).layoutWeight(1)
              .minFontSize(13).maxFontSize(getSettingsTypography().pageTitle.size)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            InteractiveMaterialButton({
              surfaceWidth: this.controlSize, surfaceHeight: this.controlSize, buttonType: ButtonType.Circle,
              accessibilityLabel: this.favoritesOnly ? $r('app.string.favorite_filter_active') : $r('app.string.filter_favorite'),
              onActivate: this.onFavorites
            }) {
              SymbolGlyph(this.favoritesOnly ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart')).fontSize(20)
                .fontColor([this.favoritesOnly ? getAppUiState().themePrimary : getAppUiState().themeTextPrimary])
            }
            // 同一枚搜索胶囊在上层移动，在此为收起的位置留空。
            Blank().width(this.controlSize).layoutWeight(0)
            InteractiveMaterialButton({
              surfaceWidth: this.controlSize, surfaceHeight: this.controlSize, buttonType: ButtonType.Circle,
              accessibilityLabel: $r('app.string.action_close'), onActivate: this.onClose
            }) {
              SymbolGlyph($r('sys.symbol.open_sidebar')).fontSize(20).fontColor([getAppUiState().themeTextPrimary])
            }
          }
          .width('100%').transition(TransitionEffect.OPACITY.animation({ duration: 120 }))
        }
        if (this.headerWidth > 0) {
          this.SearchCapsule()
        }
      }
      .width('100%').height(CONTROL)
      .onSizeChange((_previous: SizeOptions, current: SizeOptions): void => {
        this.headerWidth = Number(current.width)
      })
    }
    .width('100%').height(SIDEBAR_HEADER_HEIGHT).padding({ left: 12, right: 8 })
  }
}
