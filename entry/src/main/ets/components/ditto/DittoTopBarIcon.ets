// Ditto 顶栏动态图标（左上角收起 / 右上角管理）：沿用全站 GpuVectorIcon 分层矢量动效体系。
import { getAppUiState } from '../../state/AppUiState'
import {
  GpuLayerSpec,
  gpuPct,
  gpuSf,
  GpuVectorIcon,
  gpuVf
} from '../GpuVectorMotion'

export enum DittoTopBarIconKind {
  HIDE = 'hide',
  MANAGE = 'manage'
}

const GPU_SETTLE_BUFFER_MS: number = 60
const HIDE_ANIM_DURATION_MS: number = 1250
const MANAGE_ANIM_DURATION_MS: number = 1350

function pct20(coord16: number): string {
  return gpuPct(coord16 + 2, 20)
}

function resolveStaticResource(kind: DittoTopBarIconKind): Resource {
  switch (kind) {
    case DittoTopBarIconKind.MANAGE:
      return $r('app.media.ditto_tb_manage')
    case DittoTopBarIconKind.HIDE:
    default:
      return $r('app.media.ditto_tb_hide')
  }
}

function resolveAnimDurationMs(kind: DittoTopBarIconKind): number {
  return kind === DittoTopBarIconKind.MANAGE ? MANAGE_ANIM_DURATION_MS : HIDE_ANIM_DURATION_MS
}

function buildTopBarGpuLayers(kind: DittoTopBarIconKind): GpuLayerSpec[] {
  if (kind === DittoTopBarIconKind.MANAGE) {
    return [
      {
        id: 'tracks',
        media: $r('app.media.ditto_tb_gpu_manage_tracks')
      },
      {
        id: 'k1',
        media: $r('app.media.ditto_tb_gpu_manage_k1'),
        cx: pct20(5.2),
        cy: pct20(3),
        translate: {
          durMs: MANAGE_ANIM_DURATION_MS,
          frames: [
            gpuVf(0, 0, 0),
            gpuVf(0.06, -0.4, 0, Curve.EaseOut),
            gpuVf(0.38, 5.4, 0, Curve.EaseInOut),
            gpuVf(0.50, 5.4, 0, Curve.Linear),
            gpuVf(0.82, -0.35, 0, Curve.EaseInOut),
            gpuVf(0.92, 0, 0, Curve.EaseOut),
            gpuVf(1, 0, 0, Curve.Linear)
          ]
        },
        scale: {
          durMs: MANAGE_ANIM_DURATION_MS,
          frames: [
            gpuVf(0, 1, 1),
            gpuVf(0.28, 1, 1, Curve.Linear),
            gpuVf(0.38, 1.22, 1.22, Curve.EaseOut),
            gpuVf(0.48, 1, 1, Curve.EaseInOut),
            gpuVf(1, 1, 1, Curve.Linear)
          ]
        }
      },
      {
        id: 'k2',
        media: $r('app.media.ditto_tb_gpu_manage_k2'),
        cx: pct20(10.8),
        cy: pct20(8),
        translate: {
          durMs: MANAGE_ANIM_DURATION_MS,
          frames: [
            gpuVf(0, 0, 0),
            gpuVf(0.08, 0, 0, Curve.Linear),
            gpuVf(0.14, 0.4, 0, Curve.EaseOut),
            gpuVf(0.46, -5.6, 0, Curve.EaseInOut),
            gpuVf(0.58, -5.6, 0, Curve.Linear),
            gpuVf(0.88, 0.35, 0, Curve.EaseInOut),
            gpuVf(0.96, 0, 0, Curve.EaseOut),
            gpuVf(1, 0, 0, Curve.Linear)
          ]
        },
        scale: {
          durMs: MANAGE_ANIM_DURATION_MS,
          frames: [
            gpuVf(0, 1, 1),
            gpuVf(0.36, 1, 1, Curve.Linear),
            gpuVf(0.46, 1.24, 1.24, Curve.EaseOut),
            gpuVf(0.56, 1, 1, Curve.EaseInOut),
            gpuVf(1, 1, 1, Curve.Linear)
          ]
        }
      },
      {
        id: 'k3',
        media: $r('app.media.ditto_tb_gpu_manage_k3'),
        cx: pct20(6.2),
        cy: pct20(13),
        translate: {
          durMs: MANAGE_ANIM_DURATION_MS,
          frames: [
            gpuVf(0, 0, 0),
            gpuVf(0.15, 0, 0, Curve.Linear),
            gpuVf(0.21, -0.35, 0, Curve.EaseOut),
            gpuVf(0.52, 4.4, 0, Curve.EaseInOut),
            gpuVf(0.64, 4.4, 0, Curve.Linear),
            gpuVf(0.92, -0.3, 0, Curve.EaseInOut),
            gpuVf(1, 0, 0, Curve.EaseOut)
          ]
        },
        scale: {
          durMs: MANAGE_ANIM_DURATION_MS,
          frames: [
            gpuVf(0, 1, 1),
            gpuVf(0.42, 1, 1, Curve.Linear),
            gpuVf(0.52, 1.20, 1.20, Curve.EaseOut),
            gpuVf(0.62, 1, 1, Curve.EaseInOut),
            gpuVf(1, 1, 1, Curve.Linear)
          ]
        }
      }
    ]
  }

  return [
    {
      id: 'bar',
      media: $r('app.media.ditto_tb_gpu_hide_bar'),
      cx: pct20(8),
      cy: pct20(13.2),
      translate: {
        durMs: HIDE_ANIM_DURATION_MS,
        frames: [
          gpuVf(0, 0, 0),
          gpuVf(0.38, 0, 0, Curve.Linear),
          gpuVf(0.50, 0, 0.9, Curve.EaseOut),
          gpuVf(0.66, 0, -0.25, Curve.EaseInOut),
          gpuVf(0.80, 0, 0, Curve.EaseOut),
          gpuVf(1, 0, 0, Curve.Linear)
        ]
      },
      scale: {
        durMs: HIDE_ANIM_DURATION_MS,
        frames: [
          gpuVf(0, 1, 1),
          gpuVf(0.38, 1, 1, Curve.Linear),
          gpuVf(0.50, 1.12, 1, Curve.EaseOut),
          gpuVf(0.66, 0.97, 1, Curve.EaseInOut),
          gpuVf(0.80, 1, 1, Curve.EaseOut),
          gpuVf(1, 1, 1, Curve.Linear)
        ]
      }
    },
    {
      id: 'chev_top',
      media: $r('app.media.ditto_tb_gpu_hide_top'),
      cx: pct20(8),
      cy: pct20(4.6),
      translate: {
        durMs: HIDE_ANIM_DURATION_MS,
        frames: [
          gpuVf(0, 0, 0),
          gpuVf(0.14, 0, -0.7, Curve.EaseOut),
          gpuVf(0.40, 0, 1.8, Curve.EaseInOut),
          gpuVf(0.62, 0, -0.35, Curve.EaseOut),
          gpuVf(0.80, 0, 0, Curve.EaseInOut),
          gpuVf(1, 0, 0, Curve.Linear)
        ]
      },
      opacity: {
        durMs: HIDE_ANIM_DURATION_MS,
        frames: [
          gpuSf(0, 1),
          gpuSf(0.14, 1, Curve.Linear),
          gpuSf(0.40, 0.35, Curve.EaseInOut),
          gpuSf(0.66, 1, Curve.EaseOut),
          gpuSf(1, 1, Curve.Linear)
        ]
      }
    },
    {
      id: 'chev_bot',
      media: $r('app.media.ditto_tb_gpu_hide_bot'),
      cx: pct20(8),
      cy: pct20(8.6),
      translate: {
        durMs: HIDE_ANIM_DURATION_MS,
        frames: [
          gpuVf(0, 0, 0),
          gpuVf(0.08, 0, 0, Curve.Linear),
          gpuVf(0.20, 0, -0.45, Curve.EaseOut),
          gpuVf(0.48, 0, 1.8, Curve.EaseInOut),
          gpuVf(0.68, 0, -0.4, Curve.EaseOut),
          gpuVf(0.84, 0, 0, Curve.EaseInOut),
          gpuVf(1, 0, 0, Curve.Linear)
        ]
      },
      scale: {
        durMs: HIDE_ANIM_DURATION_MS,
        frames: [
          gpuVf(0, 1, 1),
          gpuVf(0.20, 1, 1, Curve.Linear),
          gpuVf(0.48, 0.94, 1.06, Curve.EaseInOut),
          gpuVf(0.68, 1.04, 0.96, Curve.EaseOut),
          gpuVf(0.84, 1, 1, Curve.EaseInOut),
          gpuVf(1, 1, 1, Curve.Linear)
        ]
      }
    }
  ]
}

@ComponentV2
struct DittoTopBarIconGpuAnimated {
  @Require @Param kind: DittoTopBarIconKind
  @Require @Param runId: number
  @Param iconSize: number = 22

  @Computed
  private get layers(): GpuLayerSpec[] {
    return buildTopBarGpuLayers(this.kind)
  }

  build() {
    GpuVectorIcon({
      keyPrefix: `dtb:${this.kind}:${this.runId}`,
      layers: this.layers,
      iconSize: this.iconSize,
      viewBoxSize: 20,
      iterations: 1,
      clipRoot: false,
      tileBackground: Color.Transparent,
      tileRadius: 0
    })
  }
}

@ComponentV2
export struct DittoTopBarIcon {
  @Require @Param kind: DittoTopBarIconKind
  @Param iconSize: number = 22
  @Param playOnAppear: boolean = true
  @Param appearDelayMs: number = 200
  @Param playTick: number = 0

  @Local private isPlaying: boolean = false
  @Local private activeRunId: number = 0
  private startTimer: number = -1
  private settleTimer: number = -1
  private handledPlayTick: number = 0

  @Computed
  private get reduceMotion(): boolean {
    return getAppUiState().reduceMotion
  }

  @Computed
  private get animatedIconsEnabled(): boolean {
    return getAppUiState().animatedIconsEnabled
  }

  @Computed
  private get appInBackground(): boolean {
    return getAppUiState().appInBackground
  }

  private get motionBlocked(): boolean {
    return !this.animatedIconsEnabled || this.reduceMotion || this.appInBackground
  }

  aboutToAppear(): void {
    this.handledPlayTick = this.playTick
    this.isPlaying = false
    if (!this.motionBlocked && this.playOnAppear) {
      this.schedulePlayOnce(Math.max(16, this.appearDelayMs))
    }
  }

  aboutToDisappear(): void {
    this.clearTimers()
  }

  @Monitor('reduceMotion')
  onReduceMotionChanged(): void {
    if (this.reduceMotion) {
      this.stopPlayback()
    }
  }

  @Monitor('animatedIconsEnabled')
  onAnimatedIconsEnabledChanged(): void {
    if (this.motionBlocked) {
      this.stopPlayback()
    }
  }

  @Monitor('appInBackground')
  onAppBackgroundChanged(): void {
    if (this.appInBackground) {
      this.stopPlayback()
    }
  }

  @Monitor('playTick')
  onPlayTickChanged(): void {
    if (this.playTick <= 0 || this.playTick === this.handledPlayTick) {
      return
    }
    this.handledPlayTick = this.playTick
    if (!this.motionBlocked) {
      this.schedulePlayOnce(16)
    }
  }

  private clearTimers(): void {
    if (this.startTimer !== -1) {
      clearTimeout(this.startTimer)
      this.startTimer = -1
    }
    if (this.settleTimer !== -1) {
      clearTimeout(this.settleTimer)
      this.settleTimer = -1
    }
  }

  private stopPlayback(): void {
    this.clearTimers()
    this.isPlaying = false
  }

  private schedulePlayOnce(delayMs: number): void {
    this.clearTimers()
    this.isPlaying = false
    if (this.motionBlocked) {
      return
    }
    this.startTimer = setTimeout((): void => {
      this.startTimer = -1
      this.beginPlaybackNow()
    }, delayMs)
  }

  private beginPlaybackNow(): void {
    if (this.motionBlocked) {
      return
    }
    this.activeRunId += 1
    this.isPlaying = true
    const durationMs = resolveAnimDurationMs(this.kind)
    this.settleTimer = setTimeout((): void => {
      this.settleTimer = -1
      this.isPlaying = false
    }, durationMs + GPU_SETTLE_BUFFER_MS)
  }

  build() {
    Stack() {
      if (this.isPlaying) {
        DittoTopBarIconGpuAnimated({
          kind: this.kind,
          runId: this.activeRunId,
          iconSize: this.iconSize
        })
      } else {
        ForEach([`${this.kind}:${getAppUiState().isDarkMode ? 'd' : 'l'}`], (_key: string) => {
          Image(resolveStaticResource(this.kind))
            .width(this.iconSize)
            .height(this.iconSize)
            .objectFit(ImageFit.Contain)
            .syncLoad(true)
            .draggable(false)
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
        }, (key: string) => key)
      }
    }
    .width(this.iconSize)
    .height(this.iconSize)
    .clip(false)
    .flexShrink(0)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }
}
