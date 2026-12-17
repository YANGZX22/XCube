import { getAppUiState } from '../state/AppUiState'

export interface GpuScalarFrame {
  t: number
  v: number
  curve?: Curve
}

export interface GpuVecFrame {
  t: number
  x: number
  y: number
  curve?: Curve
}

export interface GpuScalarTrack {
  durMs: number
  frames: GpuScalarFrame[]
  subCycleRepeat?: number
}

export interface GpuVecTrack {
  durMs: number
  frames: GpuVecFrame[]
  subCycleRepeat?: number
}

export interface GpuOuterMotion {
  cx?: string
  cy?: string
  translate?: GpuVecTrack
  scale?: GpuVecTrack
  rotate?: GpuScalarTrack
  opacity?: GpuScalarTrack
}

export interface GpuLayerSpec {
  id: string
  media: ResourceStr
  cx?: string
  cy?: string
  translate?: GpuVecTrack
  scale?: GpuVecTrack
  rotate?: GpuScalarTrack
  opacity?: GpuScalarTrack
  clipWidth?: GpuScalarTrack
  outer?: GpuOuterMotion
}

export function gpuPct(coord: number, viewBoxSize: number): string {
  return `${(coord * 100 / viewBoxSize).toFixed(3)}%`
}

export function gpuSf(t: number, v: number, curve: Curve = Curve.Linear): GpuScalarFrame {
  return { t: t, v: v, curve: curve }
}

export function gpuVf(t: number, x: number, y: number, curve: Curve = Curve.Linear): GpuVecFrame {
  return { t: t, x: x, y: y, curve: curve }
}

@ComponentV2
struct GpuAnimatedLayer {
  @Require @Param spec: GpuLayerSpec
  @Require @Param iconSize: number
  @Param viewBoxSize: number = 24
  @Param iterations: number = -1

  @Local private tx: number = 0
  @Local private ty: number = 0
  @Local private sx: number = 1
  @Local private sy: number = 1
  @Local private angle: number = 0
  @Local private op: number = 1
  @Local private cw: number = 0
  @Local private otx: number = 0
  @Local private oty: number = 0
  @Local private osx: number = 1
  @Local private osy: number = 1
  @Local private oAngle: number = 0
  @Local private oOp: number = 1
  private startTimer: number = -1
  private started: boolean = false

  private get unit(): number {
    return this.iconSize / this.viewBoxSize
  }

  private get hasClipReveal(): boolean {
    return this.spec.clipWidth !== undefined
  }

  aboutToAppear(): void {
    this.applyInitialPose()
  }

  aboutToDisappear(): void {
    if (this.startTimer !== -1) {
      clearTimeout(this.startTimer)
      this.startTimer = -1
    }
  }

  private applyInitialPose(): void {
    const u = this.unit
    if (this.spec.translate !== undefined && this.spec.translate.frames.length > 0) {
      this.tx = this.spec.translate.frames[0].x * u
      this.ty = this.spec.translate.frames[0].y * u
    } else {
      this.tx = 0
      this.ty = 0
    }
    if (this.spec.scale !== undefined && this.spec.scale.frames.length > 0) {
      this.sx = this.spec.scale.frames[0].x
      this.sy = this.spec.scale.frames[0].y
    } else {
      this.sx = 1
      this.sy = 1
    }
    if (this.spec.rotate !== undefined && this.spec.rotate.frames.length > 0) {
      this.angle = this.spec.rotate.frames[0].v
    } else {
      this.angle = 0
    }
    if (this.spec.opacity !== undefined && this.spec.opacity.frames.length > 0) {
      this.op = this.spec.opacity.frames[0].v
    } else {
      this.op = 1
    }
    if (this.spec.clipWidth !== undefined && this.spec.clipWidth.frames.length > 0) {
      this.cw = this.spec.clipWidth.frames[0].v * u
    } else {
      this.cw = this.iconSize
    }
    const outer = this.spec.outer
    if (outer?.translate !== undefined && outer.translate.frames.length > 0) {
      this.otx = outer.translate.frames[0].x * u
      this.oty = outer.translate.frames[0].y * u
    } else {
      this.otx = 0
      this.oty = 0
    }
    if (outer?.scale !== undefined && outer.scale.frames.length > 0) {
      this.osx = outer.scale.frames[0].x
      this.osy = outer.scale.frames[0].y
    } else {
      this.osx = 1
      this.osy = 1
    }
    if (outer?.rotate !== undefined && outer.rotate.frames.length > 0) {
      this.oAngle = outer.rotate.frames[0].v
    } else {
      this.oAngle = 0
    }
    if (outer?.opacity !== undefined && outer.opacity.frames.length > 0) {
      this.oOp = outer.opacity.frames[0].v
    } else {
      this.oOp = 1
    }
  }

  private resolveIterations(subCycleRepeat?: number): number {
    if (this.iterations < 0) {
      return -1
    }
    return this.iterations * (subCycleRepeat ?? 1)
  }

  private submitVecTrack(
    track: GpuVecTrack | undefined,
    scaleByUnit: boolean,
    apply: (x: number, y: number) => void
  ): void {
    if (track === undefined || track.frames.length < 2) {
      return
    }
    const u = scaleByUnit ? this.unit : 1
    const keyframes: KeyframeState[] = []
    for (let i = 1; i < track.frames.length; i++) {
      const prev = track.frames[i - 1]
      const curr = track.frames[i]
      const dur = Math.max(16, Math.round((curr.t - prev.t) * track.durMs))
      const targetX = curr.x * u
      const targetY = curr.y * u
      keyframes.push({
        duration: dur,
        curve: curr.curve ?? Curve.Linear,
        event: (): void => {
          apply(targetX, targetY)
        }
      })
    }
    this.getUIContext().keyframeAnimateTo(
      { iterations: this.resolveIterations(track.subCycleRepeat) },
      keyframes
    )
  }

  private submitScalarTrack(
    track: GpuScalarTrack | undefined,
    scaleByUnit: boolean,
    apply: (v: number) => void
  ): void {
    if (track === undefined || track.frames.length < 2) {
      return
    }
    const u = scaleByUnit ? this.unit : 1
    const keyframes: KeyframeState[] = []
    for (let i = 1; i < track.frames.length; i++) {
      const prev = track.frames[i - 1]
      const curr = track.frames[i]
      const dur = Math.max(16, Math.round((curr.t - prev.t) * track.durMs))
      const targetV = curr.v * u
      keyframes.push({
        duration: dur,
        curve: curr.curve ?? Curve.Linear,
        event: (): void => {
          apply(targetV)
        }
      })
    }
    this.getUIContext().keyframeAnimateTo(
      { iterations: this.resolveIterations(track.subCycleRepeat) },
      keyframes
    )
  }

  private startAnimationOnce(): void {
    if (this.started) {
      return
    }
    this.started = true
    this.startTimer = setTimeout((): void => {
      this.startTimer = -1
      try {
        this.submitVecTrack(this.spec.translate, true, (x: number, y: number): void => {
          this.tx = x
          this.ty = y
        })
        this.submitVecTrack(this.spec.scale, false, (x: number, y: number): void => {
          this.sx = x
          this.sy = y
        })
        this.submitScalarTrack(this.spec.rotate, false, (v: number): void => {
          this.angle = v
        })
        this.submitScalarTrack(this.spec.opacity, false, (v: number): void => {
          this.op = v
        })
        this.submitScalarTrack(this.spec.clipWidth, true, (v: number): void => {
          this.cw = v
        })
        const outer = this.spec.outer
        if (outer !== undefined) {
          this.submitVecTrack(outer.translate, true, (x: number, y: number): void => {
            this.otx = x
            this.oty = y
          })
          this.submitVecTrack(outer.scale, false, (x: number, y: number): void => {
            this.osx = x
            this.osy = y
          })
          this.submitScalarTrack(outer.rotate, false, (v: number): void => {
            this.oAngle = v
          })
          this.submitScalarTrack(outer.opacity, false, (v: number): void => {
            this.oOp = v
          })
        }
      } catch (_error) {
      }
    }, 16)
  }

  @Builder
  private LayerImage() {
    Image(this.spec.media)
      .width(this.iconSize)
      .height(this.iconSize)
      .objectFit(ImageFit.Contain)
      .syncLoad(true)
      .draggable(false)
      .scale({
        x: this.sx,
        y: this.sy,
        centerX: this.spec.cx ?? '50%',
        centerY: this.spec.cy ?? '50%'
      })
      .rotate({
        angle: this.angle,
        centerX: this.spec.cx ?? '50%',
        centerY: this.spec.cy ?? '50%'
      })
      .translate({ x: this.tx, y: this.ty })
      .opacity(this.op)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.hasClipReveal) {
        Stack({ alignContent: Alignment.TopStart }) {
          this.LayerImage()
        }
        .width(this.cw)
        .height(this.iconSize)
        .clip(true)
        .hitTestBehavior(HitTestMode.None)
      } else {
        this.LayerImage()
      }
    }
    .width(this.iconSize)
    .height(this.iconSize)
    .scale({
      x: this.osx,
      y: this.osy,
      centerX: this.spec.outer?.cx ?? '50%',
      centerY: this.spec.outer?.cy ?? '50%'
    })
    .rotate({
      angle: this.oAngle,
      centerX: this.spec.outer?.cx ?? '50%',
      centerY: this.spec.outer?.cy ?? '50%'
    })
    .translate({ x: this.otx, y: this.oty })
    .opacity(this.oOp)
    .hitTestBehavior(HitTestMode.None)
    .onAppear((): void => {
      this.startAnimationOnce()
    })
  }
}

@ComponentV2
export struct GpuVectorIcon {
  @Require @Param keyPrefix: string
  @Require @Param layers: GpuLayerSpec[]
  @Param iconSize: number = 24
  @Param viewBoxSize: number = 24
  @Param iterations: number = -1
  @Param clipRoot: boolean = false
  @Param tileBackground: ResourceColor = Color.Transparent
  @Param tileRadius: number = 0

  @Computed
  private get themeKey(): string {
    return getAppUiState().isDarkMode ? 'd' : 'l'
  }

  build() {
    Stack() {
      ForEach(this.layers, (layer: GpuLayerSpec) => {
        GpuAnimatedLayer({
          spec: layer,
          iconSize: this.iconSize,
          viewBoxSize: this.viewBoxSize,
          iterations: this.iterations
        })
      }, (layer: GpuLayerSpec) => `${this.keyPrefix}:${layer.id}:${this.iterations}:${this.themeKey}`)
    }
    .width(this.iconSize)
    .height(this.iconSize)
    .backgroundColor(this.tileBackground)
    .borderRadius(this.tileRadius)
    .clip(this.clipRoot || this.tileRadius > 0)
    .flexShrink(0)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }
}
