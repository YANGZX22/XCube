import { inspector } from '@kit.ArkUI'
import { util } from '@kit.ArkTS'
import { MarkdownImageSpanOptions } from '@luvi/lv-markdown-in'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'

const IMAGE_TIMEOUT_MS: number = 15000
const PLACEHOLDER_HEIGHT: number = 100
const WAVE_PERIOD_MS: number = 1800
const WAVE_STAGGER_MS: number = 90

enum ImagePhase { Loading, Ready, Failed, TimedOut }

@ObservedV2
export class PendingImageSpans {
  @Trace ids: string[] = []

  add(id: string): void {
    if (!this.ids.includes(id)) this.ids = this.ids.concat(id)
  }

  remove(id: string): void {
    if (this.ids.includes(id)) this.ids = this.ids.filter((value: string) => value !== id)
  }
}

interface WaveBounds {
  id: string
  x: number
  y: number
  width: number
  height: number
}

@ComponentV2
struct ImageLoadingWave {
  @Param delay: number = 0
  @Local private sweep: boolean = false

  build() {
    Stack() {
      Row()
        .width('100%').height('100%')
        .linearGradient({ angle: 105, colors: [
          ['#00FFFFFF', 0.25], [getAppUiState().isDarkMode ? '#26FFFFFF' : '#A6FFFFFF', 0.5], ['#00FFFFFF', 0.75]
        ] })
        .translate({ x: this.sweep ? '100%' : '-100%' })
    }
    .width('100%').height('100%')
    .backgroundColor(withColorAlpha(getAppUiState().themeTextSecondary, '24'))
    .borderRadius(10)
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no-hide-descendants')
    .onVisibleAreaChange([0], (visible: boolean): void => {
      if (visible) {
        this.getUIContext().animateTo({
          duration: WAVE_PERIOD_MS, delay: this.delay, iterations: -1, curve: Curve.Linear
        }, (): void => { this.sweep = true })
      } else {
        this.sweep = false
      }
    })
  }
}

// ImageSpan 参与原生文字排版。扫光绘在对应位置，只查询正在加载的节点。
@ComponentV2
export struct MarkdownImageFeedbackHost {
  @BuilderParam content: () => void
  @Require @Param pending: PendingImageSpans
  @Local private bounds: WaveBounds[] = []
  private readonly hostId: string = 'md_images_' + util.generateRandomUUID()
  private observer?: inspector.ComponentObserver
  private mounted: boolean = false
  private readonly onImageLayout = (): void => { this.measure() }

  @Monitor('pending.ids')
  private syncObserver(): void {
    if (!this.mounted || this.pending.ids.length === 0) {
      this.observer?.off('layout', this.onImageLayout)
      this.observer = undefined
      if (this.bounds.length > 0) this.bounds = []
      return
    }
    if (!this.observer) {
      this.observer = this.getUIContext().getUIInspector().createComponentObserver(this.hostId)
      this.observer.on('layout', this.onImageLayout)
    }
    this.measure()
  }

  private measure(): void {
    const ui = this.getUIContext()
    const origin = ui.getFrameNodeById(this.hostId)?.getPositionToWindow()
    if (!origin) return
    const next: WaveBounds[] = []
    for (const id of this.pending.ids) {
      const node = ui.getFrameNodeById(id)
      if (!node) continue
      const size = node.getMeasuredSize()
      if (size.width <= 0 || size.height <= 0) continue
      const position = node.getPositionToWindow()
      next.push({ id: id, x: Number(position.x) - Number(origin.x), y: Number(position.y) - Number(origin.y),
        width: ui.px2vp(size.width), height: ui.px2vp(size.height) })
    }
    if (next.length !== this.bounds.length || next.some((area: WaveBounds, index: number): boolean => {
      const old = this.bounds[index]
      return old.id !== area.id || Math.abs(old.x - area.x) > 0.1 || Math.abs(old.y - area.y) > 0.1 ||
        Math.abs(old.width - area.width) > 0.1 || Math.abs(old.height - area.height) > 0.1
    })) this.bounds = next
  }

  aboutToDisappear(): void {
    this.mounted = false
    this.syncObserver()
  }

  build() {
    Column() {
      this.content()
      Repeat<WaveBounds>(this.bounds)
        .each((item: RepeatItem<WaveBounds>) => {
          Stack() {
            ImageLoadingWave({ delay: (item.index * WAVE_STAGGER_MS) % WAVE_PERIOD_MS })
          }
          .width(item.item.width).height(item.item.height)
          .position({ x: item.item.x, y: item.item.y })
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no-hide-descendants')
        })
        .key((area: WaveBounds): string => area.id)
    }
    .id(this.hostId)
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .onAppear((): void => {
      this.mounted = true
      this.syncObserver()
    })
  }
}

@ComponentV2
struct MarkdownImageSpan {
  @Require @Param options: MarkdownImageSpanOptions
  @Require @Param url: string
  @Consumer('pendingMarkdownImages') pending: PendingImageSpans = new PendingImageSpans()
  @Local private phase: ImagePhase = ImagePhase.Loading
  @Local private attempt: number = 0
  private readonly anchorId: string = 'md_image_' + util.generateRandomUUID()
  private timer: number = -1

  aboutToAppear(): void { this.start() }

  @Monitor('url')
  private start(): void {
    this.clearTimer()
    const attempt = ++this.attempt
    this.phase = ImagePhase.Loading
    this.pending.add(this.anchorId)
    this.timer = setTimeout((): void => { this.finish(attempt, ImagePhase.TimedOut) }, IMAGE_TIMEOUT_MS)
  }

  private clearTimer(): void {
    if (this.timer !== -1) clearTimeout(this.timer)
    this.timer = -1
  }

  private finish(attempt: number, phase: ImagePhase): void {
    if (this.attempt !== attempt || this.phase !== ImagePhase.Loading) return
    this.clearTimer()
    this.phase = phase
    this.pending.remove(this.anchorId)
  }

  aboutToDisappear(): void {
    this.attempt++
    this.clearTimer()
    this.pending.remove(this.anchorId)
  }

  private get retryText(): Resource {
    return this.phase === ImagePhase.TimedOut ? $r('app.string.markdown_image_timeout_retry') :
      $r('app.string.markdown_image_failed_retry')
  }

  @Builder
  private RetryLabel() {
    Text(this.retryText)
      .fontSize(14)
      .fontColor($r('app.color.status_error'))
      .fontWeight(FontWeight.Medium)
      .textAlign(TextAlign.Center)
      .maxLines(2)
  }

  build() {
    ContainerSpan() {
      if (this.phase === ImagePhase.Failed || this.phase === ImagePhase.TimedOut) {
        // 错误提示也占一个 ImageSpan，保留后续正文的选区偏移及重试前后的排版。
        ImageSpan($r('app.media.markdown_image_placeholder'))
          .width(this.options.width ?? '100%')
          .height(this.options.height ?? PLACEHOLDER_HEIGHT)
          .constraintSize({ maxWidth: this.options.maxWidth, maxHeight: this.options.maxHeight })
          .margin({ top: 4, bottom: 4 })
          .background(this.RetryLabel(), { align: Alignment.Center })
          .accessibilityText(this.retryText)
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .onClick((): void => {
            if (this.phase === ImagePhase.Failed || this.phase === ImagePhase.TimedOut) this.start()
          })
      } else {
        ForEach([this.attempt], (attempt: number) => {
          ImageSpan(this.options.source)
            .id(this.anchorId)
            .width(this.options.width ?? (this.phase === ImagePhase.Loading ? '100%' : undefined))
            .height(this.options.height ?? (this.phase === ImagePhase.Loading ? PLACEHOLDER_HEIGHT : undefined))
            .constraintSize({ maxWidth: this.options.maxWidth, maxHeight: this.options.maxHeight })
            .objectFit(ImageFit.Contain)
            .borderRadius(this.options.radius)
            .margin({ top: 4, bottom: 4 })
            .accessibilityText(this.options.alt)
            .onComplete((result: ImageLoadResult): void => {
              if (result.loadingStatus === 1) this.finish(attempt, ImagePhase.Ready)
            })
            .onError((): void => { this.finish(attempt, ImagePhase.Failed) })
            .onClick((): void => {
              if (attempt === this.attempt && this.phase === ImagePhase.Ready) this.options.onOpen()
            })
        }, (attempt: number): string => attempt.toString())
      }
    }
  }
}

@Builder
export function chatMarkdownImageSpan(options: MarkdownImageSpanOptions) {
  MarkdownImageSpan({ options: options, url: options.url })
}
