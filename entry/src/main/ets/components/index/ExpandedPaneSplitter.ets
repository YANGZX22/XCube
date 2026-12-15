import { EXPANDED_PANE_SPLITTER_WIDTH_VP } from '../../config/LayoutProfile'
import { AppUiState, getAppUiState } from '../../state/AppUiState'

@ComponentV2
export struct ExpandedPaneSplitter {
  @Param accessibilityLabel: string = ''
  @Param leftSurfaceColor: string = ''
  @Param rightSurfaceColor: string = ''
  @Param overlayMode: boolean = false
  @Event onResizeStart: () => void = () => {}
  @Event onResizeDelta: (deltaX: number) => void = (_deltaX: number) => {}
  @Event onResizeEnd: () => void = () => {}
  @Event onReset: () => void = () => {}

  @Local private appState: AppUiState = getAppUiState()
  @Local private isDragging: boolean = false
  @Local private isHovered: boolean = false

  private dragStartGlobalX: number = 0
  private hasDragGlobalOrigin: boolean = false

  private get resolvedLeftSurfaceColor(): string {
    return this.leftSurfaceColor !== '' ? this.leftSurfaceColor : this.appState.themeBackground
  }

  private get resolvedRightSurfaceColor(): string {
    return this.rightSurfaceColor !== '' ? this.rightSurfaceColor : this.appState.themeBackground
  }

  private get hairlineWidth(): number {
    return this.isDragging ? 2 : 0.5
  }

  private get hairlineColor(): string {
    return this.isDragging ? this.appState.themePrimary : this.appState.themeDivider
  }

  private get handleColor(): string {
    return this.isDragging ? this.appState.themePrimary : this.appState.themeTextSecondary
  }

  private get handleOpacity(): number {
    if (this.isDragging) {
      return 0.95
    }
    if (this.isHovered) {
      return 0.65
    }
    return 0.28
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (!this.overlayMode) {
        Row() {
          Column()
            .width('50%')
            .height('100%')
            .backgroundColor(this.resolvedLeftSurfaceColor)
          Column()
            .width('50%')
            .height('100%')
            .backgroundColor(this.resolvedRightSurfaceColor)
        }
        .width('100%')
        .height('100%')
      }

      Column()
        .width(this.hairlineWidth)
        .height('100%')
        .backgroundColor(this.hairlineColor)

      Column()
        .width(this.isDragging || this.isHovered ? 4 : 3)
        .height(this.isDragging ? 44 : 32)
        .borderRadius(2)
        .backgroundColor(this.handleColor)
        .opacity(this.handleOpacity)
    }
    .width(EXPANDED_PANE_SPLITTER_WIDTH_VP)
    .height('100%')
    .zIndex(5)
    .responseRegion({
      x: -8,
      y: 0,
      width: EXPANDED_PANE_SPLITTER_WIDTH_VP + 14,
      height: '100%'
    })
    .accessibilityText(this.accessibilityLabel)
    .onHover((isHover: boolean): void => {
      this.isHovered = isHover
    })
    .gesture(
      GestureGroup(
        GestureMode.Exclusive,
        PanGesture({ direction: PanDirection.Horizontal, distance: 2 })
          .onActionStart((event: GestureEvent): void => {
            if (event.fingerList.length > 0) {
              this.dragStartGlobalX = event.fingerList[0].globalX
              this.hasDragGlobalOrigin = true
            } else {
              this.dragStartGlobalX = 0
              this.hasDragGlobalOrigin = false
            }
            this.isDragging = true
            this.onResizeStart()
          })
          .onActionUpdate((event: GestureEvent): void => {
            const deltaX = (this.hasDragGlobalOrigin && event.fingerList.length > 0)
              ? (event.fingerList[0].globalX - this.dragStartGlobalX)
              : event.offsetX
            this.onResizeDelta(deltaX)
          })
          .onActionEnd((): void => {
            this.isDragging = false
            this.hasDragGlobalOrigin = false
            this.onResizeEnd()
          })
          .onActionCancel((): void => {
            this.isDragging = false
            this.hasDragGlobalOrigin = false
            this.onResizeEnd()
          }),
        TapGesture({ count: 2 })
          .onAction((): void => {
            this.onReset()
          })
      )
    )
  }
}
