import { common } from '@kit.AbilityKit'
import { i18n } from '@kit.LocalizationKit'
import { LengthMetrics, uiMaterial } from '@kit.ArkUI'
import { getAppUiState } from '../state/AppUiState'
import { HttpRequestController } from '../services/HttpService'
import { preparePreviewImage, PreviewImageFile, removePreviewTempFile, savePreviewImageToAlbum } from '../services/ImagePreviewFile'
import { getShareService } from '../services/ShareService'
import { canInvertCardMaterialColors } from '../utils/AppMaterial'
import { getImageViewport, ImageViewport } from '../utils/ImageViewport'
import { showToast } from '../utils/ToastUtil'
import { shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'
import { InteractiveMaterialRow } from './InteractiveMaterialRow'
import { MaterialForegroundInk } from './MaterialForegroundInk'

const CURRENT_PAGE_SIZE: number = 22
const TOTAL_PAGES_SIZE: number = 13
const TAP_TRAVEL_VP: number = 8
const OVERVIEW_INSET_VP: number = 6
const DOT_SLOT_VP: number = 18
const DOT_TOUCH_HEIGHT: number = 44
const DOT_INSET: number = 20
const SELECTED_DOT_WIDTH: number = 16
const DOT_BAR_GAP: number = 4
const PAGE_ANIMATION_MS: number = 300

// The gallery is a snapshot of the current conversation when the user opens an image.
class PreviewPages implements IDataSource {
  private readonly count: number
  constructor(count: number) { this.count = count }
  totalCount(): number { return this.count }
  getData(index: number): number { return index }
  registerDataChangeListener(_listener: DataChangeListener): void {}
  unregisterDataChangeListener(_listener: DataChangeListener): void {}
}

enum ImageAction {
  SHARE = 'share',
  SAVE = 'save'
}

@ComponentV2
export struct ImagePreview {
  @Param images: string[] = []
  @Param currentIndex: number = 0
  @Param topSafeAreaVp: number = 0
  @Param bottomSafeAreaVp: number = 0
  @Event onClose: () => void = () => {}
  @Event onPageChange: (index: number) => void = () => {}

  @Local displayIndex: number = 0
  @Local imageScale: number = 1
  @Local offsetX: number = 0
  @Local offsetY: number = 0
  @Local viewWidth: number = 0
  @Local viewHeight: number = 0
  @Local aspect: number = 0
  @Local pinching: boolean = false
  @Local dragScale: number = 1
  @Local backgroundOpacity: number = 1
  @Local fileAction: ImageAction | undefined = undefined
  private pages: PreviewPages = new PreviewPages(0)
  private pager: SwiperController = new SwiperController()
  private requestedPage?: number
  private indicatorTapX?: number
  private indicatorTapPage: number = 0
  private pageIndicator: IndicatorComponentController = new IndicatorComponentController()
  private ratios: Map<number, number> = new Map()
  private fileRequest?: HttpRequestController
  private mounted: boolean = false
  private isDismissing: boolean = false
  private panning: boolean = false
  private verticalDrag: boolean = false
  private tapEligible: boolean = false
  private pageSwiped: boolean = false
  private overviewDragCenterX: number = 0.5
  private overviewDragCenterY: number = 0.5
  private startScale: number = 1
  private startX: number = 0
  private startY: number = 0
  private pinchX: number = 0
  private pinchY: number = 0
  private readonly horizontalInset: number = 16
  private readonly actionsHeight: number = 48

  aboutToAppear(): void {
    this.mounted = true
    this.displayIndex = this.currentIndex
    this.pages = new PreviewPages(this.images.length)
  }

  aboutToDisappear(): void {
    this.mounted = false
    this.cancelFileAction()
  }

  private get actionsBottom(): number {
    return this.bottomSafeAreaVp + 20
  }

  private get actionsWidth(): number {
    return this.counterWidth + 1 + 2 * 48 + 8
  }

  private get dotBarWidth(): number {
    const ideal = Math.max(64, 2 * DOT_INSET + (this.images.length - 1) * DOT_SLOT_VP)
    return Math.max(0, Math.min(ideal, this.viewWidth - 2 * this.horizontalInset))
  }

  private get dotPitch(): number {
    return Math.max(0, this.dotBarWidth - 2 * DOT_INSET) / Math.max(1, this.images.length - 1)
  }

  private get dotWidth(): number { return Math.min(5, this.dotPitch * 0.6) }

  @Computed
  private get pageDotStyle(): DotIndicator {
    return Indicator.dot().itemWidth(this.dotWidth).itemHeight(Math.max(2, this.dotWidth))
      .selectedItemWidth(SELECTED_DOT_WIDTH).selectedItemHeight(5).space(LengthMetrics.vp(this.dotPitch - this.dotWidth))
      .color('#66000000').selectedColor(Color.Black).mask(false)
  }

  private get overviewWidth(): number {
    return Math.min(112, this.viewWidth * 0.32, Math.min(92, this.viewHeight * 0.2) * this.aspect)
  }

  private get overviewHeight(): number {
    return this.aspect > 0 ? this.overviewWidth / this.aspect : 0
  }

  @Computed
  get visibleRect(): ImageViewport {
    return getImageViewport(this.viewWidth, this.viewHeight, this.aspect, this.imageScale, this.offsetX, this.offsetY)
  }

  @Computed
  private get zoomed(): boolean {
    return this.imageScale > 1
  }

  private get invertColors(): boolean {
    return canInvertCardMaterialColors()
  }

  private get controlInk(): ResourceColor {
    return shouldUseWrappedMaterial() ? $r('sys.color.icon_primary') : Color.White
  }

  @Computed
  private get counterWidth(): number {
    const ui = this.getUIContext()
    const measure = ui.getMeasureUtils()
    const total = this.images.length.toString()
    const currentSize = measure.measureTextSize({ textContent: '8'.repeat(total.length),
      fontSize: CURRENT_PAGE_SIZE, fontWeight: FontWeight.Bold })
    const totalSize = measure.measureTextSize({ textContent: ' / ' + total, fontSize: TOTAL_PAGES_SIZE })
    return Math.ceil(ui.px2vp(Number(currentSize.width) + Number(totalSize.width))) + 24
  }

  private dismiss(dragged: boolean = false): void {
    if (this.isDismissing) return
    this.isDismissing = true
    this.cancelFileAction()
    this.getUIContext().animateTo({
      duration: dragged ? 280 : 200, curve: dragged ? Curve.FastOutLinearIn : Curve.EaseOut,
      onFinish: () => { if (this.mounted) this.onClose() }
    }, () => {
      this.backgroundOpacity = 0
      if (dragged) {
        this.offsetY = this.viewHeight
        this.dragScale = 0.6
      }
    })
  }

  private changePage(index: number): void {
    if (this.requestedPage === index) this.requestedPage = undefined
    if (this.displayIndex === index) return
    this.cancelFileAction()
    this.tapEligible = false
    this.displayIndex = index
    this.panning = false
    this.aspect = this.ratios.get(index) ?? 0
    this.resetTransform()
    this.onPageChange(index)
  }

  private trackIndicatorTap(event: TouchEvent): void {
    const touch = event.touches[0]
    if (event.type === TouchType.Down && event.touches.length === 1 && this.dotPitch > 0) {
      this.indicatorTapX = touch.x
      const x = i18n.isRTL(i18n.System.getAppPreferredLanguage()) ? this.dotBarWidth - touch.x : touch.x
      const offset = x - DOT_INSET - this.displayIndex * this.dotPitch
      // The wide selected marker shifts the centers of the dots on either side.
      const shift = (SELECTED_DOT_WIDTH - this.dotWidth) / 2
      const steps = Math.round(Math.max(0, Math.abs(offset) - shift) / this.dotPitch)
      this.indicatorTapPage = Math.max(0, Math.min(this.images.length - 1, this.displayIndex + Math.sign(offset) * steps))
    } else if (event.type === TouchType.Cancel || event.touches.length > 1 ||
      (event.type === TouchType.Move && touch && this.indicatorTapX !== undefined &&
        Math.abs(touch.x - this.indicatorTapX) > TAP_TRAVEL_VP)) {
      this.indicatorTapX = undefined
    }
  }

  private selectFromIndicator(value: number, mode: SliderChangeMode): void {
    if (mode === SliderChangeMode.Begin) return
    if (mode === SliderChangeMode.Moving) this.indicatorTapX = undefined
    const index = this.indicatorTapX !== undefined ? this.indicatorTapPage :
      Math.max(0, Math.min(this.images.length - 1, Math.round(value)))
    if (mode === SliderChangeMode.End) this.indicatorTapX = undefined
    if (index === (this.requestedPage ?? this.displayIndex)) return
    this.requestedPage = index
    this.pager.changeIndex(index, mode !== SliderChangeMode.Moving)
  }

  private resetTransform(): void {
    this.imageScale = 1
    this.offsetX = 0
    this.offsetY = 0
    this.dragScale = 1
    this.backgroundOpacity = 1
  }

  private setPan(x: number, y: number): void {
    const rect = getImageViewport(this.viewWidth, this.viewHeight, this.aspect, this.imageScale, x, y)
    this.offsetX = rect.offsetX
    this.offsetY = rect.offsetY
  }

  private pinchStart(event: GestureEvent): void {
    this.tapEligible = false
    this.pinching = true
    this.panning = false
    this.startScale = this.imageScale
    this.startX = this.offsetX
    this.startY = this.offsetY
    this.pinchX = event.pinchCenterX - this.viewWidth / 2
    this.pinchY = event.pinchCenterY - this.viewHeight / 2
    this.dragScale = 1
    this.backgroundOpacity = 1
  }

  private pinchUpdate(event: GestureEvent): void {
    this.imageScale = Math.max(0.5, Math.min(4, this.startScale * event.scale))
    const ratio = this.imageScale / this.startScale
    this.setPan(event.pinchCenterX - this.viewWidth / 2 - (this.pinchX - this.startX) * ratio,
      event.pinchCenterY - this.viewHeight / 2 - (this.pinchY - this.startY) * ratio)
  }

  private pinchEnd(): void {
    this.pinching = false
    if (this.imageScale < 1) {
      this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => this.resetTransform())
    }
  }

  private notePageSwipe(): void {
    this.tapEligible = false
    this.pageSwiped = true
    if (this.imageScale === 1 && this.dragScale !== 1) this.resetTransform()
  }

  private panUpdate(event: GestureEvent): void {
    if (!this.panning || this.pinching || this.isDismissing) return
    if (this.imageScale > 1) {
      this.setPan(this.startX + event.offsetX, this.startY + event.offsetY)
    } else {
      if (this.pageSwiped) return
      if (Math.abs(event.offsetX) >= 12 && Math.abs(event.offsetX) >= Math.abs(event.offsetY)) {
        this.notePageSwipe()
        return
      }
      if (!this.verticalDrag) {
        if (Math.max(Math.abs(event.offsetX), Math.abs(event.offsetY)) < 6) return
        if (Math.abs(event.offsetY) <= Math.abs(event.offsetX) * 1.5) return
        this.verticalDrag = true
      }
      const distance = Math.max(0, event.offsetY)
      this.offsetY = distance * 0.55 / (1 + distance / 500)
      this.dragScale = 1 - Math.min(distance / 600, 0.2)
      this.backgroundOpacity = Math.max(0.15, 1 - distance / 450)
    }
  }

  private panEnd(event?: GestureEvent): void {
    if (!this.panning || this.pinching || this.isDismissing) return
    this.panning = false
    if (this.imageScale > 1) {
      // A new outward swipe at an image edge can turn the page without sacrificing detail panning.
      if (event && Math.abs(event.offsetX) > Math.max(60, Math.abs(event.offsetY) * 1.5)) {
        const start = getImageViewport(this.viewWidth, this.viewHeight, this.aspect, this.imageScale, this.startX, this.startY)
        if (event.offsetX > 0 && start.left < 0.001 && this.displayIndex > 0) {
          this.pager.showPrevious()
        } else if (event.offsetX < 0 && start.left + start.width > 0.999 && this.displayIndex < this.images.length - 1) {
          this.pager.showNext()
        }
      }
      return
    }
    if (this.pageSwiped || !this.verticalDrag) return
    if (event && this.offsetY > 70 && event.offsetY > Math.abs(event.offsetX) * 1.5) {
      this.dismiss(true)
    } else {
      this.getUIContext().animateTo({ duration: 260, curve: Curve.EaseOut }, () => this.resetTransform())
    }
  }

  private doubleTap(event: GestureEvent): void {
    const point = event.fingerList[0]
    this.getUIContext().animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
      if (this.imageScale > 1) {
        this.resetTransform()
      } else {
        this.imageScale = 2
        this.setPan(point ? this.viewWidth / 2 - point.localX : 0, point ? this.viewHeight / 2 - point.localY : 0)
      }
    })
  }

  private centerFromOverview(x: number, y: number): void {
    if (!this.zoomed || this.overviewWidth <= 0 || this.overviewHeight <= 0) return
    const rect = this.visibleRect
    this.setPan((0.5 - x) * this.viewWidth / rect.width, (0.5 - y) * this.viewHeight / rect.height)
  }

  private overviewTap(event: GestureEvent): void {
    const point = event.fingerList[0]
    if (!point) return
    this.centerFromOverview((point.localX - OVERVIEW_INSET_VP) / this.overviewWidth,
      (point.localY - OVERVIEW_INSET_VP) / this.overviewHeight)
  }

  private beginOverviewDrag(event: GestureEvent): void {
    const point = event.fingerList[0]
    if (!point) return
    const x = (point.localX - event.offsetX - OVERVIEW_INSET_VP) / this.overviewWidth
    const y = (point.localY - event.offsetY - OVERVIEW_INSET_VP) / this.overviewHeight
    const rect = this.visibleRect
    const inside = x >= rect.left && x <= rect.left + rect.width && y >= rect.top && y <= rect.top + rect.height
    // Grabbing inside the rectangle preserves the finger's position relative to its center.
    this.overviewDragCenterX = inside ? rect.left + rect.width / 2 : x
    this.overviewDragCenterY = inside ? rect.top + rect.height / 2 : y
    this.updateOverviewDrag(event)
  }

  private updateOverviewDrag(event: GestureEvent): void {
    this.centerFromOverview(this.overviewDragCenterX + event.offsetX / this.overviewWidth,
      this.overviewDragCenterY + event.offsetY / this.overviewHeight)
  }

  @Builder
  private Photo(index: number) {
    Stack() {
      Stack() {
        Image(this.images[index])
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
          .draggable(false)
          .onComplete((event) => {
            if (!event || event.width <= 0 || event.height <= 0) return
            const ratio = event.contentWidth > 0 && event.contentHeight > 0 ?
              event.contentWidth / event.contentHeight : event.width / event.height
            this.ratios.set(index, ratio)
            if (index === this.displayIndex) {
              this.aspect = ratio
              if (this.imageScale > 1) this.setPan(this.offsetX, this.offsetY)
            }
          })
          .scale({ x: index === this.displayIndex ? this.imageScale * this.dragScale : 1,
            y: index === this.displayIndex ? this.imageScale * this.dragScale : 1 })
      }
      .width('100%')
      .height('100%')
      .translate({ x: index === this.displayIndex ? this.offsetX : 0, y: index === this.displayIndex ? this.offsetY : 0 })
    }
    .width('100%')
    .height('100%')
    .clip(true)
  }

  @Builder
  private ImageStage() {
    Stack() {
      Swiper(this.pager) {
        LazyForEach(this.pages, (index: number) => {
          this.Photo(index)
        }, (index: number): string => index.toString())
      }
      .width('100%')
      .height('100%')
      .index(this.displayIndex)
      .cachedCount(1)
      .loop(false)
      .disableSwipe(this.pinching || this.zoomed)
      .indicator(this.images.length > 1 ? this.pageIndicator : false)
      .indicatorInteractive(false)
      .duration(PAGE_ANIMATION_MS)
      .curve(Curve.EaseOut)
      .onGestureSwipe((_index: number, info: SwiperAnimationEvent) => {
        if (Math.abs(info.currentOffset ?? 0) > TAP_TRAVEL_VP) {
          this.requestedPage = undefined
          this.notePageSwipe()
        }
      })
      .onChange((index: number) => this.changePage(index))
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_old: Area, area: Area) => {
      this.viewWidth = Number(area.width)
      this.viewHeight = Number(area.height)
      if (this.imageScale > 1) this.setPan(this.offsetX, this.offsetY)
    })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.tapEligible = event.touches.length === 1
        if (this.tapEligible) this.pageSwiped = false
      } else if (event.type === TouchType.Cancel) {
        this.tapEligible = false
      }
    })
    // At fit size the Swiper owns horizontal gestures. The stationary stage handles zoom and pull-to-close.
    .parallelGesture(
      GestureGroup(GestureMode.Parallel,
        PinchGesture()
          .onActionStart((event: GestureEvent) => this.pinchStart(event))
          .onActionUpdate((event: GestureEvent) => this.pinchUpdate(event))
          .onActionEnd(() => this.pinchEnd())
          .onActionCancel(() => this.pinchEnd()),
        GestureGroup(GestureMode.Exclusive,
          PanGesture({ fingers: 1, distance: 12 })
            .onActionStart(() => {
              this.tapEligible = false
              if (!this.pinching) {
                this.panning = true
                this.verticalDrag = false
                this.startX = this.offsetX
                this.startY = this.offsetY
              }
            })
            .onActionUpdate((event: GestureEvent) => this.panUpdate(event))
            .onActionEnd((event: GestureEvent) => this.panEnd(event))
            .onActionCancel(() => this.panEnd()),
          TapGesture({ count: 2, distanceThreshold: TAP_TRAVEL_VP }).onAction((event: GestureEvent) => {
            if (this.tapEligible && !this.pageSwiped) this.doubleTap(event)
          }),
          TapGesture({ count: 1, distanceThreshold: TAP_TRAVEL_VP }).onAction(() => {
            if (this.tapEligible && !this.pageSwiped && !this.zoomed) this.dismiss()
          })
        )
      )
    )
  }

  @Builder
  private ViewportStroke(width: Length, height: Length) {
    Image($r('app.media.title_foreground_fill'))
      .width(width)
      .height(height)
      .objectFit(ImageFit.Fill)
      .fillColor(this.controlInk)
      .draggable(false)
  }

  @Builder
  private OverviewContents() {
    Stack({ alignContent: Alignment.TopStart }) {
      Image(this.images[this.displayIndex])
        .width(this.overviewWidth)
        .height(this.overviewHeight)
        .objectFit(ImageFit.Contain)
        .renderMode(ImageRenderMode.Original)
        .draggable(false)
      // Image.fillColor participates in native inversion. Layout keeps the four strokes equally thick.
      Stack() {
        Column() {
          this.ViewportStroke('100%', 1.5)
          this.ViewportStroke('100%', 1.5)
        }.width('100%').height('100%').justifyContent(FlexAlign.SpaceBetween)
        Row() {
          this.ViewportStroke(1.5, '100%')
          this.ViewportStroke(1.5, '100%')
        }.width('100%').height('100%').justifyContent(FlexAlign.SpaceBetween)
      }
      .width(this.overviewWidth * this.visibleRect.width)
      .height(this.overviewHeight * this.visibleRect.height)
      .position({ x: this.overviewWidth * this.visibleRect.left, y: this.overviewHeight * this.visibleRect.top })
    }
    .width(this.overviewWidth)
    .height(this.overviewHeight)
    .borderRadius(5)
    .clip(true)
  }

  @Builder
  private Overview() {
    Stack() {
      InteractiveMaterialRow({
        surfaceWidth: this.overviewWidth + 2 * OVERVIEW_INSET_VP, surfaceHeight: this.overviewHeight + 2 * OVERVIEW_INSET_VP,
        cornerRadius: 10, horizontalPadding: OVERVIEW_INSET_VP, interactive: false, colorInvert: this.invertColors,
        content: (): void => this.OverviewContents()
      })
        .accessibilityLevel('no-hide-descendants')
      // This stationary hit target owns the gesture even when the viewport moves under the finger.
      Stack() {}
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Block)
        .accessibilityText($r('app.string.preview_image_navigator'))
        .accessibilityLevel('yes')
        .gesture(GestureGroup(GestureMode.Exclusive,
          PanGesture({ fingers: 1, distance: 4 })
            .onActionStart((event: GestureEvent) => this.beginOverviewDrag(event))
            .onActionUpdate((event: GestureEvent) => this.updateOverviewDrag(event))
            .onActionEnd((event: GestureEvent) => this.updateOverviewDrag(event)),
          TapGesture({ distanceThreshold: 4 }).onAction((event: GestureEvent) => this.overviewTap(event))
        ))
    }
    .width(this.overviewWidth + 2 * OVERVIEW_INSET_VP)
    .height(this.overviewHeight + 2 * OVERVIEW_INSET_VP)
    .position({ x: '100%', y: '100%' })
    .translate({ x: -(this.overviewWidth + 2 * OVERVIEW_INSET_VP + this.horizontalInset),
      y: -(this.overviewHeight + 2 * OVERVIEW_INSET_VP + this.actionsBottom + this.actionsHeight + 12 +
        (this.images.length > 1 ? DOT_TOUCH_HEIGHT + DOT_BAR_GAP : 0)) })
  }

  @Builder
  private IndicatorInk() {
    MaterialForegroundInk({ colorInvert: this.invertColors })
  }

  @Builder
  private PageDots() {
    Stack() {
      Stack() {
        // The window overlay needs a bottom TabBar for ArkUI's system foreground inversion.
        if (this.invertColors) {
          Tabs({ barPosition: BarPosition.End }) {
            TabContent() {}.tabBar(this.IndicatorInk())
          }
          .width('100%').height('100%').barHeight(DOT_TOUCH_HEIGHT)
          .scrollable(false).fadingEdge(false).divider(null)
          .backgroundColor(Color.Transparent).barBackgroundColor(Color.Transparent).barBackgroundBlurStyle(BlurStyle.NONE)
        } else {
          this.IndicatorInk()
        }
        Stack() {
          IndicatorComponent(this.pageIndicator)
            .style(this.pageDotStyle)
        }
        .width('100%').height('100%')
        .systemMaterial(uiMaterial.Material.empty)
        .blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)
      }
      .width(this.dotBarWidth).height(DOT_TOUCH_HEIGHT)
      .clip(true).blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
      .hitTestBehavior(HitTestMode.BLOCK_DESCENDANTS).accessibilityLevel('no-hide-descendants')

      // A single native input owns the whole strip, including the gaps between dots.
      Slider({ value: this.displayIndex, min: 0, max: this.images.length - 1, step: 1, style: SliderStyle.NONE })
        .width(this.dotBarWidth).height(DOT_TOUCH_HEIGHT)
        .padding({ left: DOT_INSET, right: DOT_INSET })
        .systemMaterial(uiMaterial.Material.empty)
        .trackColor(Color.Transparent).selectedColor(Color.Transparent).blockColor(Color.Transparent).trackThickness(1)
        .opacity(0)
        .showSteps(false).showTips(false)
        .sliderInteractionMode(SliderInteraction.SLIDE_AND_CLICK_UP).minResponsiveDistance(0)
        .hitTestBehavior(HitTestMode.Block)
        .accessibilityText($r('app.string.preview_image_position', this.displayIndex + 1, this.images.length))
        .onTouch((event: TouchEvent): void => this.trackIndicatorTap(event))
        .onChange((value: number, mode: SliderChangeMode): void => this.selectFromIndicator(value, mode))
    }
    .width(this.dotBarWidth)
    .height(DOT_TOUCH_HEIGHT)
    .zIndex(1)
    .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
  }

  @Builder
  private PageCounter() {
    Flex({ justifyContent: FlexAlign.Center, alignItems: ItemAlign.Baseline }) {
      Text((this.displayIndex + 1).toString())
        .fontSize(CURRENT_PAGE_SIZE)
        .fontWeight(FontWeight.Bold)
        .fontFeature('tnum')
        .fontColor(shouldUseWrappedMaterial() ? $r('sys.color.font_primary') : Color.White)
      Text(' / ' + this.images.length.toString())
        .fontSize(TOTAL_PAGES_SIZE)
        .fontFeature('tnum')
        .fontColor(this.invertColors ? $r('sys.color.font_tertiary') : getAppUiState().themeTextTertiary)
    }
    .width(this.counterWidth)
    .height(LayoutPolicy.wrapContent)
    .accessibilityGroup(true)
    .accessibilityText($r('app.string.preview_image_position', this.displayIndex + 1, this.images.length))
  }

  @Builder
  private CloseButton() {
    Stack() {
      InteractiveMaterialButton({
        surfaceWidth: 40, surfaceHeight: 40, buttonType: ButtonType.Circle, colorInvert: this.invertColors,
        accessibilityLabel: $r('app.string.action_close'), onActivate: (): void => this.dismiss()
      }) {
        SymbolGlyph($r('sys.symbol.xmark')).fontSize(20).fontColor([this.controlInk])
      }
    }
    .width(40)
    .height(40)
    .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
    .position({ x: this.horizontalInset, y: this.topSafeAreaVp + 22 })
  }

  @Builder
  private ActionButton(action: ImageAction, symbol: Resource, label: Resource) {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      if (this.fileAction === action) {
        LoadingProgress().width(18).height(18).color(this.controlInk)
      } else {
        SymbolGlyph(symbol).fontSize(20).fontColor([this.controlInk])
      }
    }
    .width(48)
    .height(40)
    .padding(0)
    .backgroundColor(Color.Transparent)
    .accessibilityText(label)
    .enabled(this.fileAction === undefined)
    .onClick(() => { this.runFileAction(action) })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column().width('100%').height('100%').backgroundColor(Color.Black).opacity(this.backgroundOpacity)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
        .hitTestBehavior(HitTestMode.None)
      this.ImageStage()
      if (this.imageScale > 1 && this.aspect > 0 && this.overviewWidth > 0) {
        this.Overview()
      }
      this.CloseButton()
      Column({ space: DOT_BAR_GAP }) {
        if (this.images.length > 1 && this.dotBarWidth > 2 * DOT_INSET) {
          this.PageDots()
        }
        Stack() {
          InteractiveMaterialRow({
            surfaceWidth: this.actionsWidth, surfaceHeight: this.actionsHeight, horizontalPadding: 4,
            spacing: 0, colorInvert: this.invertColors
          }) {
            this.PageCounter()
            Image($r('app.media.title_foreground_fill'))
              .objectFit(ImageFit.Fill)
              .width(1)
              .height(17)
              .fillColor(this.controlInk)
              .opacity(0.25)
              .draggable(false)
              .accessibilityLevel('no')
            this.ActionButton(ImageAction.SHARE, $r('sys.symbol.share'), $r('app.string.share_button'))
            this.ActionButton(ImageAction.SAVE, $r('sys.symbol.square_and_arrow_down'), $r('app.string.save'))
          }
        }
        .width(this.actionsWidth).height(this.actionsHeight)
        .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
      }
      .alignItems(HorizontalAlign.Center)
      .margin({ bottom: this.actionsBottom })
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
  }

  private cancelFileAction(): void {
    this.fileRequest?.cancelAll()
    this.fileRequest = undefined
    this.fileAction = undefined
  }

  private async runFileAction(action: ImageAction): Promise<void> {
    if (this.fileRequest || this.isDismissing) return
    const src = this.images[this.displayIndex]
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    if (!src || !context) return
    const request = new HttpRequestController()
    this.fileRequest = request
    this.fileAction = action
    let file: PreviewImageFile | undefined
    let shared = false
    try {
      file = await preparePreviewImage(context, src, request)
      if (request.isCancelled()) return
      if (action === ImageAction.SHARE) {
        const service = getShareService()
        service.init(context)
        const title = context.resourceManager.getStringSync($r('app.string.share_mode_image').id)
        const result = await service.shareImage(file.uri, title, file.typeId)
        if (!result.success) throw new Error(result.errorMessage)
        shared = true
      } else if (await savePreviewImageToAlbum(context, file) && !request.isCancelled()) {
        showToast(this.getUIContext(), $r('app.string.image_saved_to_album'))
      }
    } catch (error) {
      if (!request.isCancelled()) {
        console.error('ImagePreview', `Image action failed: ${error}`)
        showToast(this.getUIContext(), action === ImageAction.SHARE ? $r('app.string.share_failed') : $r('app.string.image_save_failed'))
      }
    } finally {
      // A receiving app can open the URI after the share panel returns. Its copy lives in the app's temporary directory.
      if (!shared) await removePreviewTempFile(file?.temporaryPath)
      if (this.fileRequest === request) {
        this.fileRequest = undefined
        this.fileAction = undefined
      }
    }
  }
}
