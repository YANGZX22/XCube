import { OperationIconKind } from '../config/OperationIconConfig'
import {
  GpuLayerSpec,
  gpuPct,
  gpuSf,
  GpuVectorIcon,
  gpuVf
} from './GpuVectorMotion'

function pct20(coord16: number): string {
  return gpuPct(coord16 + 2, 20)
}

function buildOperationGpuLayers(
  kind: OperationIconKind,
  white: boolean,
  busy: boolean
): GpuLayerSpec[] {
  switch (kind) {
    case OperationIconKind.DELETE:
      return [
        {
          id: 'sheet',
          media: white ? $r('app.media.op_gpu_delete_sheet_white') : $r('app.media.op_gpu_delete_sheet'),
          cx: pct20(8),
          cy: pct20(6.2),
          opacity: {
            durMs: 1400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.16, 0, Curve.Linear),
              gpuSf(0.24, 1, Curve.EaseOut),
              gpuSf(0.40, 1, Curve.Linear),
              gpuSf(0.46, 0, Curve.EaseIn),
              gpuSf(1, 0, Curve.Linear)
            ]
          },
          scale: {
            durMs: 1400,
            frames: [
              gpuVf(0, 0.6, 0.6),
              gpuVf(0.16, 0.6, 0.6, Curve.Linear),
              gpuVf(0.24, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          translate: {
            durMs: 1400,
            frames: [
              gpuVf(0, 1, -3.4),
              gpuVf(0.16, 1, -3.4, Curve.Linear),
              gpuVf(0.24, 1, -3.8, Curve.EaseOut),
              gpuVf(0.32, 1, -3.4, Curve.EaseIn),
              gpuVf(0.40, 0.6, -1.4, Curve.EaseIn),
              gpuVf(0.46, 0, 0.4, Curve.EaseIn),
              gpuVf(1, 0, 0.4, Curve.Linear)
            ]
          }
        },
        {
          id: 'can',
          media: white ? $r('app.media.op_gpu_delete_can_white') : $r('app.media.op_gpu_delete_can'),
          cx: pct20(8),
          cy: pct20(14.9),
          scale: {
            durMs: 1400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.58, 1, 1, Curve.Linear),
              gpuVf(0.64, 1.06, 0.9, Curve.EaseOut),
              gpuVf(0.74, 0.98, 1.03, Curve.EaseOut),
              gpuVf(0.84, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'lid',
          media: white ? $r('app.media.op_gpu_delete_lid_white') : $r('app.media.op_gpu_delete_lid'),
          cx: pct20(2),
          cy: pct20(4.2),
          translate: {
            durMs: 1400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.16, -0.6, -1.6, Curve.EaseInOut),
              gpuVf(0.48, -0.6, -1.6, Curve.Linear),
              gpuVf(0.58, 0, 0.4, Curve.EaseInOut),
              gpuVf(0.66, 0, -0.3, Curve.EaseInOut),
              gpuVf(0.74, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 1400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.16, -38, Curve.EaseInOut),
              gpuSf(0.48, -38, Curve.Linear),
              gpuSf(0.58, 0, Curve.EaseInOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        }
      ]

    case OperationIconKind.ARCHIVE:
      return [
        {
          id: 'sheet',
          media: $r('app.media.op_gpu_archive_sheet'),
          cx: pct20(8),
          cy: pct20(3.9),
          opacity: {
            durMs: 1400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.18, 0, Curve.Linear),
              gpuSf(0.26, 1, Curve.EaseOut),
              gpuSf(0.40, 1, Curve.Linear),
              gpuSf(0.45, 0, Curve.EaseIn),
              gpuSf(1, 0, Curve.Linear)
            ]
          },
          scale: {
            durMs: 1400,
            frames: [
              gpuVf(0, 0.6, 0.6),
              gpuVf(0.18, 0.6, 0.6, Curve.Linear),
              gpuVf(0.26, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          translate: {
            durMs: 1400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.32, 0, 0, Curve.Linear),
              gpuVf(0.40, 0, 1.8, Curve.EaseIn),
              gpuVf(0.45, 0, 3.0, Curve.EaseIn),
              gpuVf(1, 0, 3.0, Curve.Linear)
            ]
          }
        },
        {
          id: 'box',
          media: $r('app.media.op_gpu_archive_box'),
          cx: pct20(8),
          cy: pct20(14.2),
          scale: {
            durMs: 1400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.50, 1, 1, Curve.Linear),
              gpuVf(0.58, 1.05, 0.92, Curve.EaseOut),
              gpuVf(0.68, 0.98, 1.02, Curve.EaseOut),
              gpuVf(0.78, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'arrow',
          media: $r('app.media.op_gpu_archive_arrow'),
          translate: {
            durMs: 1400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.46, 0, 0, Curve.Linear),
              gpuVf(0.56, 0, 1.4, Curve.EaseInOut),
              gpuVf(0.68, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'lid',
          media: $r('app.media.op_gpu_archive_lid'),
          translate: {
            durMs: 1400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.16, 0, -3.2, Curve.EaseInOut),
              gpuVf(0.48, 0, -3.2, Curve.Linear),
              gpuVf(0.58, 0, 0.3, Curve.EaseInOut),
              gpuVf(0.66, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        }
      ]

    case OperationIconKind.UNARCHIVE:
      return [
        {
          id: 'sheet',
          media: $r('app.media.op_gpu_unarchive_sheet'),
          cx: pct20(8),
          cy: pct20(3.9),
          opacity: {
            durMs: 1400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.16, 0, Curve.Linear),
              gpuSf(0.28, 1, Curve.EaseOut),
              gpuSf(0.38, 1, Curve.Linear),
              gpuSf(0.50, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          },
          translate: {
            durMs: 1400,
            frames: [
              gpuVf(0, 0, 2.2),
              gpuVf(0.16, 0, 2.2, Curve.Linear),
              gpuVf(0.28, 0, 0, Curve.EaseOut),
              gpuVf(0.38, 0, 0, Curve.Linear),
              gpuVf(0.50, 4.4, -1.2, Curve.EaseOut),
              gpuVf(1, 4.4, -1.2, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 1400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.38, 0, Curve.Linear),
              gpuSf(0.50, 12, Curve.EaseOut),
              gpuSf(1, 12, Curve.Linear)
            ]
          }
        },
        {
          id: 'box',
          media: $r('app.media.op_gpu_unarchive_box'),
          cx: pct20(8),
          cy: pct20(14.2),
          scale: {
            durMs: 1400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.50, 1, 1, Curve.Linear),
              gpuVf(0.58, 1.05, 0.92, Curve.EaseOut),
              gpuVf(0.68, 0.98, 1.02, Curve.EaseOut),
              gpuVf(0.78, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'arrow',
          media: $r('app.media.op_gpu_unarchive_arrow'),
          translate: {
            durMs: 1400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.08, 0, 0, Curve.Linear),
              gpuVf(0.22, 0, -1.4, Curve.EaseInOut),
              gpuVf(0.36, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'lid',
          media: $r('app.media.op_gpu_unarchive_lid'),
          translate: {
            durMs: 1400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.12, 0, -3.2, Curve.EaseInOut),
              gpuVf(0.50, 0, -3.2, Curve.Linear),
              gpuVf(0.60, 0, 0.3, Curve.EaseInOut),
              gpuVf(0.68, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        }
      ]

    case OperationIconKind.REFRESH:
    default:
      if (busy) {
        return [
          {
            id: 'leaf_spin',
            media: $r('app.media.op_gpu_refresh_leaf'),
            cx: pct20(8),
            cy: pct20(8),
            rotate: {
              durMs: 1100,
              frames: [
                gpuSf(0, 0),
                gpuSf(1, 360, Curve.Linear)
              ]
            }
          }
        ]
      }
      return [
        {
          id: 'leaf',
          media: $r('app.media.op_gpu_refresh_leaf'),
          cx: pct20(8),
          cy: pct20(8),
          rotate: {
            durMs: 1100,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.20, -20, Curve.EaseInOut),
              gpuSf(0.80, 375, Curve.EaseInOut),
              gpuSf(1, 360, Curve.EaseInOut)
            ]
          },
          scale: {
            durMs: 1100,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.20, 0.92, 0.92, Curve.EaseInOut),
              gpuVf(0.80, 1.04, 1.04, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.EaseInOut)
            ]
          }
        }
      ]
  }
}

@ComponentV2
export struct OperationIconGpuAnimated {
  @Require @Param kind: OperationIconKind
  @Require @Param runId: number
  @Param iconSize: number = 20
  @Param white: boolean = false
  @Param busy: boolean = false

  @Computed
  private get layers(): GpuLayerSpec[] {
    return buildOperationGpuLayers(this.kind, this.white, this.busy)
  }

  build() {
    GpuVectorIcon({
      keyPrefix: `op:${this.kind}:${this.white ? 'w' : 'c'}:${this.busy ? 'b' : 'a'}:${this.runId}`,
      layers: this.layers,
      iconSize: this.iconSize,
      viewBoxSize: 20,
      iterations: this.busy ? -1 : 1,
      clipRoot: false,
      tileBackground: Color.Transparent,
      tileRadius: 0
    })
  }
}
