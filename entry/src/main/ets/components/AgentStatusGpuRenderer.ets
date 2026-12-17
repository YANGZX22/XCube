import { AgentStatusKey } from '../config/AgentStatusConfig'
import {
  GpuLayerSpec,
  GpuOuterMotion,
  gpuPct,
  gpuSf,
  GpuVectorIcon,
  gpuVf
} from './GpuVectorMotion'

function pct24(coord: number): string {
  return gpuPct(coord, 24)
}

function buildStatusGpuLayers(status: AgentStatusKey): GpuLayerSpec[] {
  switch (status) {
    case AgentStatusKey.THINKING:
      return [
        {
          id: 'glow',
          media: $r('app.media.st_gpu_thinking_glow'),
          cx: pct24(10),
          cy: pct24(14),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0.6, 0.6),
              gpuVf(0.5, 1.25, 1.25, Curve.EaseInOut),
              gpuVf(1, 0.6, 0.6, Curve.EaseInOut)
            ]
          }
        },
        {
          id: 'main',
          media: $r('app.media.st_gpu_thinking_main'),
          cx: pct24(10),
          cy: pct24(14),
          scale: {
            durMs: 1200,
            subCycleRepeat: 2,
            frames: [
              gpuVf(0, 0.86, 0.86),
              gpuVf(0.5, 1, 1, Curve.EaseInOut),
              gpuVf(1, 0.86, 0.86, Curve.EaseInOut)
            ]
          }
        },
        {
          id: 's1',
          media: $r('app.media.st_gpu_thinking_s1'),
          cx: pct24(18.6),
          cy: pct24(5.4),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.24, 1.12, 1.12, Curve.EaseInOut),
              gpuVf(0.38, 1, 1, Curve.EaseInOut),
              gpuVf(0.5, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.24, 45, Curve.EaseInOut),
              gpuSf(0.38, 68, Curve.EaseInOut),
              gpuSf(0.5, 90, Curve.EaseInOut),
              gpuSf(1, 90, Curve.Linear)
            ]
          }
        },
        {
          id: 's2',
          media: $r('app.media.st_gpu_thinking_s2'),
          cx: pct24(19.4),
          cy: pct24(16.6),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.5, 0, 0, Curve.Linear),
              gpuVf(0.74, 1.12, 1.12, Curve.EaseInOut),
              gpuVf(0.88, 1, 1, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.EaseInOut)
            ]
          },
          rotate: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.5, 0, Curve.Linear),
              gpuSf(0.74, 45, Curve.EaseInOut),
              gpuSf(0.88, 68, Curve.EaseInOut),
              gpuSf(1, 90, Curve.EaseInOut)
            ]
          }
        }
      ]

    case AgentStatusKey.PLANNING:
      return [
        {
          id: 'l1',
          media: $r('app.media.st_gpu_planning_l1'),
          opacity: {
            durMs: 3000,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.3, 1, Curve.Linear),
              gpuSf(0.36, 0.4, Curve.EaseOut),
              gpuSf(0.94, 0.4, Curve.Linear),
              gpuSf(1, 1, Curve.EaseOut)
            ]
          }
        },
        {
          id: 'd1',
          media: $r('app.media.st_gpu_planning_dot1'),
          cx: pct24(5),
          cy: pct24(6),
          scale: {
            durMs: 3000,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.29, 0, 0, Curve.Linear),
              gpuVf(0.33, 1.25, 1.25, Curve.EaseOut),
              gpuVf(0.36, 1, 1, Curve.EaseInOut),
              gpuVf(0.94, 1, 1, Curve.Linear),
              gpuVf(0.99, 0, 0, Curve.EaseIn),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'l2',
          media: $r('app.media.st_gpu_planning_l2'),
          opacity: {
            durMs: 3000,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.63, 1, Curve.Linear),
              gpuSf(0.69, 0.4, Curve.EaseOut),
              gpuSf(0.94, 0.4, Curve.Linear),
              gpuSf(1, 1, Curve.EaseOut)
            ]
          }
        },
        {
          id: 'r2',
          media: $r('app.media.st_gpu_planning_ring2'),
          opacity: {
            durMs: 3000,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.31, 1, Curve.Linear),
              gpuSf(0.34, 0, Curve.Linear),
              gpuSf(0.96, 0, Curve.Linear),
              gpuSf(1, 1, Curve.EaseOut)
            ]
          }
        },
        {
          id: 'd2',
          media: $r('app.media.st_gpu_planning_dot2'),
          cx: pct24(5),
          cy: pct24(12),
          scale: {
            durMs: 3000,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.62, 0, 0, Curve.Linear),
              gpuVf(0.66, 1.25, 1.25, Curve.EaseOut),
              gpuVf(0.69, 1, 1, Curve.EaseInOut),
              gpuVf(0.94, 1, 1, Curve.Linear),
              gpuVf(0.99, 0, 0, Curve.EaseIn),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'l3',
          media: $r('app.media.st_gpu_planning_l3'),
          opacity: {
            durMs: 3000,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.88, 1, Curve.Linear),
              gpuSf(0.93, 0.4, Curve.EaseOut),
              gpuSf(0.95, 0.4, Curve.Linear),
              gpuSf(1, 1, Curve.EaseOut)
            ]
          }
        },
        {
          id: 'r3',
          media: $r('app.media.st_gpu_planning_ring3'),
          opacity: {
            durMs: 3000,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.64, 1, Curve.Linear),
              gpuSf(0.67, 0, Curve.Linear),
              gpuSf(0.96, 0, Curve.Linear),
              gpuSf(1, 1, Curve.EaseOut)
            ]
          }
        },
        {
          id: 'd3',
          media: $r('app.media.st_gpu_planning_dot3'),
          cx: pct24(5),
          cy: pct24(18),
          scale: {
            durMs: 3000,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.87, 0, 0, Curve.Linear),
              gpuVf(0.91, 1.25, 1.25, Curve.EaseOut),
              gpuVf(0.94, 1, 1, Curve.EaseInOut),
              gpuVf(0.99, 0, 0, Curve.EaseIn),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_planning_star'),
          cx: pct24(5),
          cy: pct24(6),
          translate: {
            durMs: 3000,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.28, 0, 0, Curve.Linear),
              gpuVf(0.36, 0, 6, Curve.EaseInOut),
              gpuVf(0.61, 0, 6, Curve.Linear),
              gpuVf(0.69, 0, 12, Curve.EaseInOut),
              gpuVf(1, 0, 12, Curve.Linear)
            ]
          },
          scale: {
            durMs: 3000,
            frames: [
              gpuVf(0, 0.2, 0.2),
              gpuVf(0.06, 1.12, 1.12, Curve.EaseOut),
              gpuVf(0.1, 1, 1, Curve.EaseInOut),
              gpuVf(0.28, 1, 1, Curve.Linear),
              gpuVf(0.32, 0.7, 0.7, Curve.EaseInOut),
              gpuVf(0.36, 1, 1, Curve.EaseInOut),
              gpuVf(0.61, 1, 1, Curve.Linear),
              gpuVf(0.65, 0.7, 0.7, Curve.EaseInOut),
              gpuVf(0.69, 1, 1, Curve.EaseInOut),
              gpuVf(0.86, 1, 1, Curve.Linear),
              gpuVf(0.92, 0.2, 0.2, Curve.EaseIn),
              gpuVf(1, 0.2, 0.2, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 3000,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.06, 1, Curve.EaseOut),
              gpuSf(0.86, 1, Curve.Linear),
              gpuSf(0.92, 0, Curve.EaseIn),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        }
      ]

    case AgentStatusKey.COMPACTING:
      return [
        {
          id: 'top',
          media: $r('app.media.st_gpu_compacting_top'),
          translate: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.35, 0, 2.6, Curve.EaseInOut),
              gpuVf(0.45, 0, 2.6, Curve.Linear),
              gpuVf(0.55, 0, -0.7, Curve.EaseOut),
              gpuVf(0.7, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'bot',
          media: $r('app.media.st_gpu_compacting_bot'),
          translate: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.35, 0, -2.6, Curve.EaseInOut),
              gpuVf(0.45, 0, -2.6, Curve.Linear),
              gpuVf(0.55, 0, 0.7, Curve.EaseOut),
              gpuVf(0.7, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'ring',
          media: $r('app.media.st_gpu_compacting_ring'),
          cx: pct24(12),
          cy: pct24(12),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0.6, 0.6),
              gpuVf(0.45, 0.6, 0.6, Curve.Linear),
              gpuVf(0.7, 1.7, 1.7, Curve.EaseOut),
              gpuVf(1, 1.7, 1.7, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.45, 0, Curve.Linear),
              gpuSf(0.49, 0.9, Curve.EaseOut),
              gpuSf(0.7, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_compacting_star'),
          cx: pct24(12),
          cy: pct24(12),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.35, 0.58, 0.58, Curve.EaseInOut),
              gpuVf(0.45, 0.58, 0.58, Curve.Linear),
              gpuVf(0.52, 1.18, 1.18, Curve.EaseOut),
              gpuVf(0.64, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case AgentStatusKey.SEARCHING: {
      const orbitOuter: GpuOuterMotion = {
        translate: {
          durMs: 2400,
          frames: [
            gpuVf(0, 1.5, 0),
            gpuVf(0.125, 1.061, 1.061, Curve.Linear),
            gpuVf(0.25, 0, 1.5, Curve.Linear),
            gpuVf(0.375, -1.061, 1.061, Curve.Linear),
            gpuVf(0.5, -1.5, 0, Curve.Linear),
            gpuVf(0.625, -1.061, -1.061, Curve.Linear),
            gpuVf(0.75, 0, -1.5, Curve.Linear),
            gpuVf(0.875, 1.061, -1.061, Curve.Linear),
            gpuVf(1, 1.5, 0, Curve.Linear)
          ]
        }
      }
      return [
        {
          id: 'glass',
          media: $r('app.media.st_gpu_searching_glass'),
          outer: orbitOuter
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_searching_star'),
          cx: pct24(10),
          cy: pct24(10),
          outer: orbitOuter,
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0.85, 0.85),
              gpuVf(0.3, 1.15, 1.15, Curve.EaseInOut),
              gpuVf(0.5, 0.85, 0.85, Curve.EaseInOut),
              gpuVf(0.8, 1.15, 1.15, Curve.EaseInOut),
              gpuVf(1, 0.85, 0.85, Curve.EaseInOut)
            ]
          },
          rotate: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.3, 45, Curve.EaseInOut),
              gpuSf(0.5, 90, Curve.EaseInOut),
              gpuSf(0.8, 135, Curve.EaseInOut),
              gpuSf(1, 180, Curve.EaseInOut)
            ]
          }
        }
      ]
    }

    case AgentStatusKey.BROWSING:
      return [
        {
          id: 'ripple',
          media: $r('app.media.st_gpu_browsing_ripple'),
          cx: pct24(9.6),
          cy: pct24(9.6),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.48, 1, 1, Curve.Linear),
              gpuVf(0.84, 1.3, 1.3, Curve.EaseOut),
              gpuVf(1, 1.3, 1.3, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.48, 0, Curve.Linear),
              gpuSf(0.52, 0.85, Curve.EaseOut),
              gpuSf(0.84, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'globe',
          media: $r('app.media.st_gpu_browsing_globe')
        },
        {
          id: 'grid_blue',
          media: $r('app.media.st_gpu_browsing_grid_blue'),
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.48, 0, Curve.Linear),
              gpuSf(0.56, 1, Curve.EaseOut),
              gpuSf(0.72, 1, Curve.Linear),
              gpuSf(0.92, 0, Curve.EaseInOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_browsing_star'),
          cx: pct24(9.6),
          cy: pct24(9.6),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.48, 1, 1, Curve.Linear),
              gpuVf(0.56, 1.5, 1.5, Curve.EaseOut),
              gpuVf(0.7, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.48, 0, Curve.Linear),
              gpuSf(0.56, 45, Curve.EaseOut),
              gpuSf(0.7, 90, Curve.EaseInOut),
              gpuSf(1, 90, Curve.Linear)
            ]
          }
        },
        {
          id: 'cursor',
          media: $r('app.media.st_gpu_browsing_cursor'),
          cx: pct24(14.4),
          cy: pct24(14.4),
          translate: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.3, 0, 0, Curve.Linear),
              gpuVf(0.42, -0.6, -0.6, Curve.EaseInOut),
              gpuVf(0.52, -0.6, -0.6, Curve.Linear),
              gpuVf(0.72, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.42, 1, 1, Curve.Linear),
              gpuVf(0.46, 0.8, 0.8, Curve.EaseIn),
              gpuVf(0.52, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case AgentStatusKey.RETRIEVING:
      return [
        {
          id: 'db',
          media: $r('app.media.st_gpu_retrieving_db')
        },
        {
          id: 'p1',
          media: $r('app.media.st_gpu_retrieving_dot'),
          translate: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.11, 1.75, -2.94, Curve.Linear),
              gpuVf(0.17, 4, -4.75, Curve.Linear),
              gpuVf(0.23, 6.75, -5.44, Curve.Linear),
              gpuVf(0.3, 10, -5, Curve.Linear),
              gpuVf(1, 10, -5, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.05, 1, Curve.EaseOut),
              gpuSf(0.28, 1, Curve.Linear),
              gpuSf(0.3, 0, Curve.EaseIn),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'p2',
          media: $r('app.media.st_gpu_retrieving_dot'),
          translate: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.18, 0, 0, Curve.Linear),
              gpuVf(0.29, 1.75, -2.94, Curve.Linear),
              gpuVf(0.35, 4, -4.75, Curve.Linear),
              gpuVf(0.41, 6.75, -5.44, Curve.Linear),
              gpuVf(0.48, 10, -5, Curve.Linear),
              gpuVf(1, 10, -5, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.18, 0, Curve.Linear),
              gpuSf(0.23, 1, Curve.EaseOut),
              gpuSf(0.46, 1, Curve.Linear),
              gpuSf(0.48, 0, Curve.EaseIn),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'p3',
          media: $r('app.media.st_gpu_retrieving_dot'),
          translate: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.36, 0, 0, Curve.Linear),
              gpuVf(0.47, 1.75, -2.94, Curve.Linear),
              gpuVf(0.53, 4, -4.75, Curve.Linear),
              gpuVf(0.59, 6.75, -5.44, Curve.Linear),
              gpuVf(0.66, 10, -5, Curve.Linear),
              gpuVf(1, 10, -5, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.36, 0, Curve.Linear),
              gpuSf(0.41, 1, Curve.EaseOut),
              gpuSf(0.64, 1, Curve.Linear),
              gpuSf(0.66, 0, Curve.EaseIn),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_retrieving_star'),
          cx: pct24(19.5),
          cy: pct24(4.5),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.28, 1, 1, Curve.Linear),
              gpuVf(0.32, 1.25, 1.25, Curve.EaseOut),
              gpuVf(0.38, 1, 1, Curve.EaseInOut),
              gpuVf(0.46, 1, 1, Curve.Linear),
              gpuVf(0.5, 1.25, 1.25, Curve.EaseOut),
              gpuVf(0.56, 1, 1, Curve.EaseInOut),
              gpuVf(0.64, 1, 1, Curve.Linear),
              gpuVf(0.68, 1.25, 1.25, Curve.EaseOut),
              gpuVf(0.74, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case AgentStatusKey.SCANNING: {
      const scanSweep: GpuOuterMotion = {
        translate: {
          durMs: 2800,
          frames: [
            gpuVf(0, 0, -6),
            gpuVf(0.5, 0, 6, Curve.EaseInOut),
            gpuVf(1, 0, -6, Curve.EaseInOut)
          ]
        }
      }
      return [
        {
          id: 'corners',
          media: $r('app.media.st_gpu_scanning_corners')
        },
        {
          id: 'beam',
          media: $r('app.media.st_gpu_scanning_beam'),
          outer: scanSweep
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_scanning_star'),
          cx: pct24(12),
          cy: pct24(12),
          outer: scanSweep,
          rotate: {
            durMs: 2800,
            frames: [
              gpuSf(0, 0),
              gpuSf(1, 90, Curve.Linear)
            ]
          }
        }
      ]
    }

    case AgentStatusKey.PARSING:
      return [
        {
          id: 'braces',
          media: $r('app.media.st_gpu_parsing_braces')
        },
        {
          id: 'd1g',
          media: $r('app.media.st_gpu_parsing_d1_gray'),
          cx: pct24(9.3),
          cy: pct24(16.2),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.1, 1, 1, Curve.Linear),
              gpuVf(0.14, 1.5, 1.5, Curve.EaseOut),
              gpuVf(0.2, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'd1b',
          media: $r('app.media.st_gpu_parsing_d1_blue'),
          cx: pct24(9.3),
          cy: pct24(16.2),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.1, 1, 1, Curve.Linear),
              gpuVf(0.14, 1.5, 1.5, Curve.EaseOut),
              gpuVf(0.2, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.1, 0, Curve.Linear),
              gpuSf(0.14, 1, Curve.EaseOut),
              gpuSf(0.84, 1, Curve.Linear),
              gpuSf(0.92, 0, Curve.EaseInOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'd2g',
          media: $r('app.media.st_gpu_parsing_d2_gray'),
          cx: pct24(12),
          cy: pct24(16.2),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.3, 1, 1, Curve.Linear),
              gpuVf(0.34, 1.5, 1.5, Curve.EaseOut),
              gpuVf(0.4, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'd2b',
          media: $r('app.media.st_gpu_parsing_d2_blue'),
          cx: pct24(12),
          cy: pct24(16.2),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.3, 1, 1, Curve.Linear),
              gpuVf(0.34, 1.5, 1.5, Curve.EaseOut),
              gpuVf(0.4, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.3, 0, Curve.Linear),
              gpuSf(0.34, 1, Curve.EaseOut),
              gpuSf(0.84, 1, Curve.Linear),
              gpuSf(0.92, 0, Curve.EaseInOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'd3g',
          media: $r('app.media.st_gpu_parsing_d3_gray'),
          cx: pct24(14.7),
          cy: pct24(16.2),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.5, 1, 1, Curve.Linear),
              gpuVf(0.54, 1.5, 1.5, Curve.EaseOut),
              gpuVf(0.6, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'd3b',
          media: $r('app.media.st_gpu_parsing_d3_blue'),
          cx: pct24(14.7),
          cy: pct24(16.2),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.5, 1, 1, Curve.Linear),
              gpuVf(0.54, 1.5, 1.5, Curve.EaseOut),
              gpuVf(0.6, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.5, 0, Curve.Linear),
              gpuSf(0.54, 1, Curve.EaseOut),
              gpuSf(0.84, 1, Curve.Linear),
              gpuSf(0.92, 0, Curve.EaseInOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_parsing_star'),
          cx: pct24(12),
          cy: pct24(9.4),
          rotate: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.1, 0, Curve.Linear),
              gpuSf(0.14, 30, Curve.EaseOut),
              gpuSf(0.3, 30, Curve.Linear),
              gpuSf(0.34, 60, Curve.EaseOut),
              gpuSf(0.5, 60, Curve.Linear),
              gpuSf(0.54, 90, Curve.EaseOut),
              gpuSf(1, 90, Curve.Linear)
            ]
          },
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.1, 1, 1, Curve.Linear),
              gpuVf(0.14, 1.15, 1.15, Curve.EaseOut),
              gpuVf(0.18, 1, 1, Curve.EaseInOut),
              gpuVf(0.3, 1, 1, Curve.Linear),
              gpuVf(0.34, 1.15, 1.15, Curve.EaseOut),
              gpuVf(0.38, 1, 1, Curve.EaseInOut),
              gpuVf(0.5, 1, 1, Curve.Linear),
              gpuVf(0.54, 1.15, 1.15, Curve.EaseOut),
              gpuVf(0.58, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case AgentStatusKey.RUNNING: {
      const bottomRowOuter: GpuOuterMotion = {
        translate: {
          durMs: 2400,
          frames: [
            gpuVf(0, 0, 0),
            gpuVf(0.72, 0, 0, Curve.Linear),
            gpuVf(0.84, 0, -5.5, Curve.EaseInOut),
            gpuVf(0.86, 0, 0, Curve.Linear),
            gpuVf(1, 0, 0, Curve.Linear)
          ]
        },
        opacity: {
          durMs: 2400,
          frames: [
            gpuSf(0, 1),
            gpuSf(0.72, 1, Curve.Linear),
            gpuSf(0.84, 0.4, Curve.EaseInOut),
            gpuSf(0.86, 0, Curve.Linear),
            gpuSf(0.93, 1, Curve.EaseOut),
            gpuSf(1, 1, Curve.Linear)
          ]
        }
      }
      return [
        {
          id: 'frame',
          media: $r('app.media.st_gpu_running_frame')
        },
        {
          id: 'top',
          media: $r('app.media.st_gpu_running_top'),
          translate: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.72, 0, 0, Curve.Linear),
              gpuVf(0.84, 0, -4, Curve.EaseInOut),
              gpuVf(0.86, 0, 0, Curve.Linear),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0.4),
              gpuSf(0.72, 0.4, Curve.Linear),
              gpuSf(0.84, 0, Curve.EaseInOut),
              gpuSf(0.86, 0.4, Curve.Linear),
              gpuSf(1, 0.4, Curve.Linear)
            ]
          }
        },
        {
          id: 'prompt',
          media: $r('app.media.st_gpu_running_prompt'),
          outer: bottomRowOuter
        },
        {
          id: 'cmd',
          media: $r('app.media.st_gpu_running_cmd'),
          cx: pct24(11),
          cy: pct24(15),
          outer: bottomRowOuter,
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 1),
              gpuVf(0.08, 0, 1, Curve.Linear),
              gpuVf(0.5, 1, 1, Curve.Linear),
              gpuVf(0.84, 1, 1, Curve.Linear),
              gpuVf(0.86, 0, 1, Curve.Linear),
              gpuVf(1, 0, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_running_star'),
          cx: pct24(17.6),
          cy: pct24(15),
          outer: bottomRowOuter,
          translate: {
            durMs: 2400,
            frames: [
              gpuVf(0, -4.5, 0),
              gpuVf(0.08, -4.5, 0, Curve.Linear),
              gpuVf(0.5, 0, 0, Curve.Linear),
              gpuVf(0.84, 0, 0, Curve.Linear),
              gpuVf(0.86, -4.5, 0, Curve.Linear),
              gpuVf(1, -4.5, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.5, 1, Curve.Linear),
              gpuSf(0.55, 0.15, Curve.Linear),
              gpuSf(0.61, 1, Curve.Linear),
              gpuSf(0.67, 0.15, Curve.Linear),
              gpuSf(0.72, 1, Curve.Linear),
              gpuSf(0.8, 0, Curve.Linear),
              gpuSf(0.88, 0, Curve.Linear),
              gpuSf(0.94, 1, Curve.EaseOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        }
      ]
    }

    case AgentStatusKey.EXECUTING:
      return [
        {
          id: 'gear',
          media: $r('app.media.st_gpu_executing_gear'),
          cx: pct24(12),
          cy: pct24(12),
          rotate: {
            durMs: 600,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.32, 49, Curve.EaseOut),
              gpuSf(0.48, 45, Curve.EaseInOut),
              gpuSf(1, 45, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_executing_star'),
          cx: pct24(12),
          cy: pct24(12),
          scale: {
            durMs: 600,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.28, 1.22, 1.22, Curve.EaseOut),
              gpuVf(0.6, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 600,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.28, -45, Curve.EaseOut),
              gpuSf(0.6, -90, Curve.EaseInOut),
              gpuSf(1, -90, Curve.Linear)
            ]
          }
        }
      ]

    case AgentStatusKey.INVOKING:
      return [
        {
          id: 'left',
          media: $r('app.media.st_gpu_invoking_left'),
          translate: {
            durMs: 2200,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.08, 0, 0, Curve.Linear),
              gpuVf(0.22, 1.7, 0, Curve.EaseInOut),
              gpuVf(0.32, -0.6, 0, Curve.EaseOut),
              gpuVf(0.42, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'right',
          media: $r('app.media.st_gpu_invoking_right'),
          translate: {
            durMs: 2200,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.08, 0, 0, Curve.Linear),
              gpuVf(0.22, -1.7, 0, Curve.EaseInOut),
              gpuVf(0.32, 0.6, 0, Curve.EaseOut),
              gpuVf(0.42, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'ring',
          media: $r('app.media.st_gpu_invoking_ring'),
          cx: pct24(12),
          cy: pct24(12),
          scale: {
            durMs: 2200,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.26, 1, 1, Curve.Linear),
              gpuVf(0.62, 2.15, 2.15, Curve.EaseOut),
              gpuVf(1, 2.15, 2.15, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2200,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.26, 0, Curve.Linear),
              gpuSf(0.29, 0.9, Curve.EaseOut),
              gpuSf(0.62, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_invoking_star'),
          cx: pct24(12),
          cy: pct24(12),
          scale: {
            durMs: 2200,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.18, 1, 1, Curve.Linear),
              gpuVf(0.22, 0.8, 0.8, Curve.EaseIn),
              gpuVf(0.3, 1.32, 1.32, Curve.EaseOut),
              gpuVf(0.44, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 2200,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.22, 0, Curve.Linear),
              gpuSf(0.3, 45, Curve.EaseOut),
              gpuSf(0.44, 90, Curve.EaseInOut),
              gpuSf(1, 90, Curve.Linear)
            ]
          }
        }
      ]

    case AgentStatusKey.ROUTING:
      return [
        {
          id: 'base',
          media: $r('app.media.st_gpu_routing_base')
        },
        {
          id: 'trunk',
          media: $r('app.media.st_gpu_routing_trunk'),
          clipWidth: {
            durMs: 3200,
            frames: [
              gpuSf(0, 3),
              gpuSf(0.04, 3, Curve.Linear),
              gpuSf(0.14, 11, Curve.Linear),
              gpuSf(0.48, 11, Curve.Linear),
              gpuSf(0.5, 3, Curve.Linear),
              gpuSf(0.54, 3, Curve.Linear),
              gpuSf(0.64, 11, Curve.Linear),
              gpuSf(1, 11, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 3200,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.42, 1, Curve.Linear),
              gpuSf(0.48, 0, Curve.EaseOut),
              gpuSf(0.5, 1, Curve.Linear),
              gpuSf(0.92, 1, Curve.Linear),
              gpuSf(0.98, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'top',
          media: $r('app.media.st_gpu_routing_top'),
          clipWidth: {
            durMs: 3200,
            frames: [
              gpuSf(0, 9.5),
              gpuSf(0.14, 9.5, Curve.Linear),
              gpuSf(0.34, 19.6, Curve.Linear),
              gpuSf(0.48, 19.6, Curve.Linear),
              gpuSf(0.5, 9.5, Curve.Linear),
              gpuSf(1, 9.5, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 3200,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.42, 1, Curve.Linear),
              gpuSf(0.48, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'bot',
          media: $r('app.media.st_gpu_routing_bot'),
          clipWidth: {
            durMs: 3200,
            frames: [
              gpuSf(0, 9.5),
              gpuSf(0.64, 9.5, Curve.Linear),
              gpuSf(0.84, 19.6, Curve.Linear),
              gpuSf(1, 19.6, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 3200,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.92, 1, Curve.Linear),
              gpuSf(0.98, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'd1',
          media: $r('app.media.st_gpu_routing_d1'),
          cx: pct24(20.3),
          cy: pct24(6),
          scale: {
            durMs: 3200,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.37, 0, 0, Curve.Linear),
              gpuVf(0.4, 1.3, 1.3, Curve.EaseOut),
              gpuVf(0.43, 1, 1, Curve.EaseInOut),
              gpuVf(0.48, 0, 0, Curve.EaseIn),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'd2',
          media: $r('app.media.st_gpu_routing_d2'),
          cx: pct24(20.3),
          cy: pct24(18),
          scale: {
            durMs: 3200,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.87, 0, 0, Curve.Linear),
              gpuVf(0.9, 1.3, 1.3, Curve.EaseOut),
              gpuVf(0.93, 1, 1, Curve.EaseInOut),
              gpuVf(0.98, 0, 0, Curve.EaseIn),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_routing_star'),
          cx: pct24(4),
          cy: pct24(12),
          translate: {
            durMs: 3200,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.04, 0, 0, Curve.Linear),
              gpuVf(0.14, 6, 0, Curve.Linear),
              gpuVf(0.19, 8.17, -0.94, Curve.Linear),
              gpuVf(0.24, 9.89, -3, Curve.Linear),
              gpuVf(0.29, 11.81, -5.06, Curve.Linear),
              gpuVf(0.34, 14.6, -6, Curve.Linear),
              gpuVf(0.37, 16.3, -6, Curve.Linear),
              gpuVf(0.46, 16.3, -6, Curve.Linear),
              gpuVf(0.5, 0, 0, Curve.Linear),
              gpuVf(0.54, 0, 0, Curve.Linear),
              gpuVf(0.64, 6, 0, Curve.Linear),
              gpuVf(0.69, 8.17, 0.94, Curve.Linear),
              gpuVf(0.74, 9.89, 3, Curve.Linear),
              gpuVf(0.79, 11.81, 5.06, Curve.Linear),
              gpuVf(0.84, 14.6, 6, Curve.Linear),
              gpuVf(0.87, 16.3, 6, Curve.Linear),
              gpuVf(0.96, 16.3, 6, Curve.Linear),
              gpuVf(0.98, 0, 0, Curve.Linear),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          scale: {
            durMs: 3200,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.04, 1, 1, Curve.EaseOut),
              gpuVf(0.37, 1, 1, Curve.Linear),
              gpuVf(0.4, 1.4, 1.4, Curve.EaseOut),
              gpuVf(0.43, 1, 1, Curve.EaseInOut),
              gpuVf(0.46, 0.5, 0.5, Curve.EaseIn),
              gpuVf(0.5, 0, 0, Curve.Linear),
              gpuVf(0.54, 1, 1, Curve.EaseOut),
              gpuVf(0.87, 1, 1, Curve.Linear),
              gpuVf(0.9, 1.4, 1.4, Curve.EaseOut),
              gpuVf(0.93, 1, 1, Curve.EaseInOut),
              gpuVf(0.96, 0.5, 0.5, Curve.EaseIn),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 3200,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.43, 1, Curve.Linear),
              gpuSf(0.46, 0, Curve.EaseIn),
              gpuSf(0.5, 0, Curve.Linear),
              gpuSf(0.52, 1, Curve.Linear),
              gpuSf(0.93, 1, Curve.Linear),
              gpuSf(0.96, 0, Curve.EaseIn),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        }
      ]

    case AgentStatusKey.DELEGATING:
      return [
        {
          id: 'c1',
          media: $r('app.media.st_gpu_delegating_c1'),
          cx: pct24(19.5),
          cy: pct24(4.8),
          translate: {
            durMs: 2800,
            frames: [
              gpuVf(0, -12, 7.2),
              gpuVf(0.2, 0, 0, Curve.EaseOut),
              gpuVf(0.78, 0, 0, Curve.Linear),
              gpuVf(0.94, -12, 7.2, Curve.EaseInOut),
              gpuVf(1, -12, 7.2, Curve.Linear)
            ]
          },
          scale: {
            durMs: 2800,
            frames: [
              gpuVf(0, 0.2, 0.2),
              gpuVf(0.2, 1.15, 1.15, Curve.EaseOut),
              gpuVf(0.26, 1, 1, Curve.EaseInOut),
              gpuVf(0.78, 1, 1, Curve.Linear),
              gpuVf(0.94, 0.2, 0.2, Curve.EaseInOut),
              gpuVf(1, 0.2, 0.2, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2800,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.05, 1, Curve.EaseOut),
              gpuSf(0.78, 1, Curve.Linear),
              gpuSf(0.94, 0, Curve.EaseIn),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'c2',
          media: $r('app.media.st_gpu_delegating_c2'),
          cx: pct24(20.6),
          cy: pct24(12),
          translate: {
            durMs: 2800,
            frames: [
              gpuVf(0, -13.1, 0),
              gpuVf(0.08, -13.1, 0, Curve.Linear),
              gpuVf(0.28, 0, 0, Curve.EaseOut),
              gpuVf(0.8, 0, 0, Curve.Linear),
              gpuVf(0.94, -13.1, 0, Curve.EaseInOut),
              gpuVf(1, -13.1, 0, Curve.Linear)
            ]
          },
          scale: {
            durMs: 2800,
            frames: [
              gpuVf(0, 0.2, 0.2),
              gpuVf(0.08, 0.2, 0.2, Curve.Linear),
              gpuVf(0.28, 1.15, 1.15, Curve.EaseOut),
              gpuVf(0.34, 1, 1, Curve.EaseInOut),
              gpuVf(0.8, 1, 1, Curve.Linear),
              gpuVf(0.94, 0.2, 0.2, Curve.EaseInOut),
              gpuVf(1, 0.2, 0.2, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2800,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.08, 0, Curve.Linear),
              gpuSf(0.13, 1, Curve.EaseOut),
              gpuSf(0.8, 1, Curve.Linear),
              gpuSf(0.94, 0, Curve.EaseIn),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'c3',
          media: $r('app.media.st_gpu_delegating_c3'),
          cx: pct24(19.5),
          cy: pct24(19.2),
          translate: {
            durMs: 2800,
            frames: [
              gpuVf(0, -12, -7.2),
              gpuVf(0.16, -12, -7.2, Curve.Linear),
              gpuVf(0.36, 0, 0, Curve.EaseOut),
              gpuVf(0.82, 0, 0, Curve.Linear),
              gpuVf(0.94, -12, -7.2, Curve.EaseInOut),
              gpuVf(1, -12, -7.2, Curve.Linear)
            ]
          },
          scale: {
            durMs: 2800,
            frames: [
              gpuVf(0, 0.2, 0.2),
              gpuVf(0.16, 0.2, 0.2, Curve.Linear),
              gpuVf(0.36, 1.15, 1.15, Curve.EaseOut),
              gpuVf(0.42, 1, 1, Curve.EaseInOut),
              gpuVf(0.82, 1, 1, Curve.Linear),
              gpuVf(0.94, 0.2, 0.2, Curve.EaseInOut),
              gpuVf(1, 0.2, 0.2, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2800,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.16, 0, Curve.Linear),
              gpuSf(0.21, 1, Curve.EaseOut),
              gpuSf(0.82, 1, Curve.Linear),
              gpuSf(0.94, 0, Curve.EaseIn),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'main',
          media: $r('app.media.st_gpu_delegating_main'),
          cx: pct24(7.5),
          cy: pct24(12),
          scale: {
            durMs: 2800,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.05, 0.84, 0.84, Curve.EaseInOut),
              gpuVf(0.18, 1.06, 1.06, Curve.EaseInOut),
              gpuVf(0.3, 1, 1, Curve.EaseInOut),
              gpuVf(0.84, 1, 1, Curve.Linear),
              gpuVf(0.94, 1.1, 1.1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.EaseInOut)
            ]
          }
        }
      ]

    case AgentStatusKey.DRAFTING:
      return [
        {
          id: 'l1',
          media: $r('app.media.st_gpu_drafting_l1'),
          cx: pct24(3),
          cy: pct24(6.5),
          scale: {
            durMs: 2600,
            frames: [
              gpuVf(0, 0.61, 1),
              gpuVf(0.11, 1, 1, Curve.Linear),
              gpuVf(0.79, 1, 1, Curve.Linear),
              gpuVf(0.83, 0, 1, Curve.Linear),
              gpuVf(1, 0.61, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2600,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.71, 1, Curve.Linear),
              gpuSf(0.79, 0, Curve.EaseOut),
              gpuSf(0.83, 1, Curve.Linear),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'l2',
          media: $r('app.media.st_gpu_drafting_l2'),
          cx: pct24(3),
          cy: pct24(12),
          scale: {
            durMs: 2600,
            frames: [
              gpuVf(0, 0, 1),
              gpuVf(0.14, 0, 1, Curve.Linear),
              gpuVf(0.41, 1, 1, Curve.Linear),
              gpuVf(0.79, 1, 1, Curve.Linear),
              gpuVf(0.83, 0, 1, Curve.Linear),
              gpuVf(1, 0, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2600,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.71, 1, Curve.Linear),
              gpuSf(0.79, 0, Curve.EaseOut),
              gpuSf(0.83, 1, Curve.Linear),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'l3',
          media: $r('app.media.st_gpu_drafting_l3'),
          cx: pct24(3),
          cy: pct24(17.5),
          scale: {
            durMs: 2600,
            frames: [
              gpuVf(0, 0, 1),
              gpuVf(0.44, 0, 1, Curve.Linear),
              gpuVf(0.61, 1, 1, Curve.Linear),
              gpuVf(0.79, 1, 1, Curve.Linear),
              gpuVf(0.83, 0, 1, Curve.Linear),
              gpuVf(1, 0, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2600,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.71, 1, Curve.Linear),
              gpuSf(0.79, 0, Curve.EaseOut),
              gpuSf(0.83, 1, Curve.Linear),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_drafting_star'),
          cx: pct24(3),
          cy: pct24(6.5),
          outer: {
            translate: {
              durMs: 2600,
              frames: [
                gpuVf(0, 10.5, 0),
                gpuVf(0.11, 17, 0, Curve.Linear),
                gpuVf(0.14, 0, 5.5, Curve.Linear),
                gpuVf(0.41, 14, 5.5, Curve.Linear),
                gpuVf(0.44, 0, 11, Curve.Linear),
                gpuVf(0.61, 8, 11, Curve.Linear),
                gpuVf(0.82, 8, 11, Curve.Linear),
                gpuVf(0.84, 0, 0, Curve.Linear),
                gpuVf(1, 10.5, 0, Curve.Linear)
              ]
            },
            opacity: {
              durMs: 2600,
              frames: [
                gpuSf(0, 1),
                gpuSf(0.71, 1, Curve.Linear),
                gpuSf(0.79, 0, Curve.EaseOut),
                gpuSf(0.83, 0, Curve.Linear),
                gpuSf(0.86, 1, Curve.EaseOut),
                gpuSf(1, 1, Curve.Linear)
              ]
            }
          },
          rotate: {
            durMs: 650,
            subCycleRepeat: 4,
            frames: [
              gpuSf(0, -14),
              gpuSf(0.5, 14, Curve.EaseInOut),
              gpuSf(1, -14, Curve.EaseInOut)
            ]
          }
        }
      ]

    case AgentStatusKey.EDITING:
      return [
        {
          id: 'wave',
          media: $r('app.media.st_gpu_editing_wave'),
          clipWidth: {
            durMs: 2600,
            frames: [
              gpuSf(0, 3),
              gpuSf(0.1, 3, Curve.Linear),
              gpuSf(0.55, 12, Curve.Linear),
              gpuSf(1, 12, Curve.Linear)
            ]
          }
        },
        {
          id: 'pencil',
          media: $r('app.media.st_gpu_editing_pencil'),
          translate: {
            durMs: 2600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.1, 0, 0, Curve.Linear),
              gpuVf(0.2125, 1.5, -0.9, Curve.EaseInOut),
              gpuVf(0.325, 3, 0, Curve.EaseInOut),
              gpuVf(0.4375, 4.5, 0.9, Curve.EaseInOut),
              gpuVf(0.55, 6, 0, Curve.EaseInOut),
              gpuVf(1, 6, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_editing_star'),
          cx: pct24(6),
          cy: pct24(6),
          scale: {
            durMs: 2600,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.52, 1, 1, Curve.Linear),
              gpuVf(0.61, 1.25, 1.25, Curve.EaseInOut),
              gpuVf(0.7, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 2600,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.52, 0, Curve.Linear),
              gpuSf(0.61, 45, Curve.EaseInOut),
              gpuSf(0.7, 90, Curve.EaseInOut),
              gpuSf(1, 90, Curve.Linear)
            ]
          }
        }
      ]

    case AgentStatusKey.CHARTING:
      return [
        {
          id: 'axes',
          media: $r('app.media.st_gpu_charting_axes')
        },
        {
          id: 'b1',
          media: $r('app.media.st_gpu_charting_b1'),
          cx: pct24(8),
          cy: pct24(17.6),
          scale: {
            durMs: 2600,
            frames: [
              gpuVf(0, 1, 0),
              gpuVf(0.04, 1, 0, Curve.Linear),
              gpuVf(0.22, 1, 1, Curve.EaseOut),
              gpuVf(0.8, 1, 1, Curve.Linear),
              gpuVf(0.9, 1, 0, Curve.EaseIn),
              gpuVf(1, 1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'b2',
          media: $r('app.media.st_gpu_charting_b2'),
          cx: pct24(12.5),
          cy: pct24(17.6),
          scale: {
            durMs: 2600,
            frames: [
              gpuVf(0, 1, 0),
              gpuVf(0.12, 1, 0, Curve.Linear),
              gpuVf(0.3, 1, 1, Curve.EaseOut),
              gpuVf(0.8, 1, 1, Curve.Linear),
              gpuVf(0.9, 1, 0, Curve.EaseIn),
              gpuVf(1, 1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'b3',
          media: $r('app.media.st_gpu_charting_b3'),
          cx: pct24(17),
          cy: pct24(17.6),
          scale: {
            durMs: 2600,
            frames: [
              gpuVf(0, 1, 0),
              gpuVf(0.2, 1, 0, Curve.Linear),
              gpuVf(0.38, 1, 1, Curve.EaseOut),
              gpuVf(0.8, 1, 1, Curve.Linear),
              gpuVf(0.9, 1, 0, Curve.EaseIn),
              gpuVf(1, 1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_charting_star'),
          cx: pct24(17),
          cy: pct24(3.2),
          scale: {
            durMs: 2600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.38, 0, 0, Curve.Linear),
              gpuVf(0.46, 1.3, 1.3, Curve.EaseOut),
              gpuVf(0.54, 1, 1, Curve.EaseInOut),
              gpuVf(0.78, 1, 1, Curve.Linear),
              gpuVf(0.86, 0, 0, Curve.EaseIn),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 2600,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.38, 0, Curve.Linear),
              gpuSf(0.46, 45, Curve.EaseOut),
              gpuSf(0.54, 90, Curve.EaseInOut),
              gpuSf(1, 90, Curve.Linear)
            ]
          }
        }
      ]

    case AgentStatusKey.MAILING: {
      const mailOuter: GpuOuterMotion = {
        translate: {
          durMs: 2800,
          frames: [
            gpuVf(0, 0, 0),
            gpuVf(0.36, 0, 0, Curve.Linear),
            gpuVf(0.54, 7, 0, Curve.EaseIn),
            gpuVf(0.56, -7, 0, Curve.Linear),
            gpuVf(0.74, 0, 0, Curve.EaseOut),
            gpuVf(1, 0, 0, Curve.Linear)
          ]
        },
        opacity: {
          durMs: 2800,
          frames: [
            gpuSf(0, 1),
            gpuSf(0.36, 1, Curve.Linear),
            gpuSf(0.53, 0, Curve.EaseIn),
            gpuSf(0.57, 0, Curve.Linear),
            gpuSf(0.74, 1, Curve.EaseOut),
            gpuSf(1, 1, Curve.Linear)
          ]
        }
      }
      return [
        {
          id: 'lines',
          media: $r('app.media.st_gpu_mailing_lines'),
          outer: mailOuter,
          translate: {
            durMs: 2800,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.38, 0, 0, Curve.Linear),
              gpuVf(0.54, -2, 0, Curve.EaseOut),
              gpuVf(1, -2, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2800,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.38, 0, Curve.Linear),
              gpuSf(0.44, 0.8, Curve.EaseOut),
              gpuSf(0.54, 0, Curve.EaseIn),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'body',
          media: $r('app.media.st_gpu_mailing_body'),
          outer: mailOuter
        },
        {
          id: 'flap',
          media: $r('app.media.st_gpu_mailing_flap'),
          cx: pct24(12),
          cy: pct24(7.6),
          outer: mailOuter,
          scale: {
            durMs: 2800,
            frames: [
              gpuVf(0, 1, -1),
              gpuVf(0.18, 1, 1, Curve.EaseInOut),
              gpuVf(0.54, 1, 1, Curve.Linear),
              gpuVf(0.56, 1, -1, Curve.Linear),
              gpuVf(1, 1, -1, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_mailing_star'),
          cx: pct24(12),
          cy: pct24(13.6),
          outer: mailOuter,
          scale: {
            durMs: 2800,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.18, 0, 0, Curve.Linear),
              gpuVf(0.25, 1.3, 1.3, Curve.EaseOut),
              gpuVf(0.31, 1, 1, Curve.EaseInOut),
              gpuVf(0.54, 1, 1, Curve.Linear),
              gpuVf(0.56, 0, 0, Curve.Linear),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 2800,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.18, 0, Curve.Linear),
              gpuSf(0.25, 45, Curve.EaseOut),
              gpuSf(0.31, 90, Curve.EaseInOut),
              gpuSf(0.54, 90, Curve.Linear),
              gpuSf(0.56, 0, Curve.Linear),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        }
      ]
    }

    case AgentStatusKey.SCHEDULING: {
      const hopOuter: GpuOuterMotion = {
        translate: {
          durMs: 2800,
          frames: [
            gpuVf(0, 0, 0),
            gpuVf(0.17, 0, 0, Curve.Linear),
            gpuVf(0.21, 2.25, -2.4, Curve.EaseInOut),
            gpuVf(0.25, 4.5, 4, Curve.EaseInOut),
            gpuVf(0.42, 4.5, 4, Curve.Linear),
            gpuVf(0.46, 0, 1.6, Curve.EaseInOut),
            gpuVf(0.5, -4.5, 4, Curve.EaseInOut),
            gpuVf(0.67, -4.5, 4, Curve.Linear),
            gpuVf(0.71, 0, -2.4, Curve.EaseInOut),
            gpuVf(0.75, 4.5, 0, Curve.EaseInOut),
            gpuVf(0.92, 4.5, 0, Curve.Linear),
            gpuVf(0.96, 2.25, -2.4, Curve.EaseInOut),
            gpuVf(1, 0, 0, Curve.EaseInOut)
          ]
        }
      }
      return [
        {
          id: 'cal',
          media: $r('app.media.st_gpu_scheduling_cal')
        },
        {
          id: 'box',
          media: $r('app.media.st_gpu_scheduling_box'),
          outer: hopOuter
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_scheduling_star'),
          cx: pct24(12),
          cy: pct24(13.5),
          outer: hopOuter,
          scale: {
            durMs: 2800,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.17, 1, 1, Curve.Linear),
              gpuVf(0.21, 0.72, 0.72, Curve.EaseInOut),
              gpuVf(0.25, 1, 1, Curve.EaseOut),
              gpuVf(0.42, 1, 1, Curve.Linear),
              gpuVf(0.46, 0.72, 0.72, Curve.EaseInOut),
              gpuVf(0.5, 1, 1, Curve.EaseOut),
              gpuVf(0.67, 1, 1, Curve.Linear),
              gpuVf(0.71, 0.72, 0.72, Curve.EaseInOut),
              gpuVf(0.75, 1, 1, Curve.EaseOut),
              gpuVf(0.92, 1, 1, Curve.Linear),
              gpuVf(0.96, 0.72, 0.72, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.EaseOut)
            ]
          }
        }
      ]
    }

    case AgentStatusKey.AWAITING:
      return [
        {
          id: 'track',
          media: $r('app.media.st_gpu_awaiting_track')
        },
        {
          id: 'arc',
          media: $r('app.media.st_gpu_awaiting_arc'),
          cx: pct24(12),
          cy: pct24(12),
          rotate: {
            durMs: 3200,
            frames: [
              gpuSf(0, 40),
              gpuSf(1, 400, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_awaiting_star'),
          cx: pct24(12),
          cy: pct24(12),
          scale: {
            durMs: 3200,
            frames: [
              gpuVf(0, 0.86, 0.86),
              gpuVf(0.5, 1, 1, Curve.EaseInOut),
              gpuVf(1, 0.86, 0.86, Curve.EaseInOut)
            ]
          }
        }
      ]

    case AgentStatusKey.APPROVAL: {
      const shieldSwing: GpuOuterMotion = {
        cx: pct24(12),
        cy: pct24(21.2),
        rotate: {
          durMs: 2400,
          frames: [
            gpuSf(0, 0),
            gpuSf(0.04, -7, Curve.EaseInOut),
            gpuSf(0.08, 6, Curve.EaseInOut),
            gpuSf(0.12, -3, Curve.EaseInOut),
            gpuSf(0.16, 0, Curve.EaseInOut),
            gpuSf(1, 0, Curve.Linear)
          ]
        }
      }
      return [
        {
          id: 'ripple',
          media: $r('app.media.st_gpu_approval_ripple'),
          cx: pct24(12),
          cy: pct24(12),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.03, 1, 1, Curve.Linear),
              gpuVf(0.44, 1.3, 1.3, Curve.EaseOut),
              gpuVf(1, 1.3, 1.3, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.03, 0, Curve.Linear),
              gpuSf(0.06, 0.9, Curve.EaseOut),
              gpuSf(0.44, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'shield',
          media: $r('app.media.st_gpu_approval_shield'),
          outer: shieldSwing
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_approval_star'),
          cx: pct24(12),
          cy: pct24(11.4),
          outer: shieldSwing,
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.07, 1.22, 1.22, Curve.EaseOut),
              gpuVf(0.18, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]
    }

    case AgentStatusKey.ACTIVITY:
      return [
        {
          id: 'wave',
          media: $r('app.media.st_gpu_activity_wave'),
          clipWidth: {
            durMs: 2400,
            frames: [
              gpuSf(0, 1.5),
              gpuSf(0.75, 20.5, Curve.Linear),
              gpuSf(1, 20.5, Curve.Linear)
            ]
          }
        },
        {
          id: 'glow',
          media: $r('app.media.st_gpu_activity_glow'),
          clipWidth: {
            durMs: 2400,
            frames: [
              gpuSf(0, 1.5),
              gpuSf(0.75, 20.5, Curve.Linear),
              gpuSf(1, 20.5, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0.85),
              gpuSf(0.75, 0.85, Curve.Linear),
              gpuSf(0.88, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.st_gpu_activity_star'),
          cx: pct24(19.4),
          cy: pct24(13),
          translate: {
            durMs: 2400,
            frames: [
              gpuVf(0, -17.4, 0),
              gpuVf(0.083, -13.4, 0, Curve.Linear),
              gpuVf(0.196, -11.2, -5, Curve.Linear),
              gpuVf(0.42, -8.6, 5.5, Curve.Linear),
              gpuVf(0.593, -6.2, -2.5, Curve.Linear),
              gpuVf(0.655, -4.6, 0, Curve.Linear),
              gpuVf(0.75, 0, 0, Curve.Linear),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0.3, 0.3),
              gpuVf(0.06, 1, 1, Curve.EaseOut),
              gpuVf(0.75, 1, 1, Curve.Linear),
              gpuVf(0.82, 1.32, 1.32, Curve.EaseOut),
              gpuVf(0.9, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case AgentStatusKey.DONE:
      return [
        {
          id: 'check',
          media: $r('app.media.status_done'),
          cx: pct24(12),
          cy: pct24(12),
          clipWidth: {
            durMs: 500,
            frames: [
              gpuSf(0, 3),
              gpuSf(0.84, 21.5, Curve.EaseOut),
              gpuSf(1, 24, Curve.Linear)
            ]
          },
          scale: {
            durMs: 500,
            frames: [
              gpuVf(0, 0.94, 0.94),
              gpuVf(0.78, 1.05, 1.05, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.EaseInOut)
            ]
          }
        }
      ]

    case AgentStatusKey.ISSUES:
      return [
        {
          id: 'tri',
          media: $r('app.media.st_gpu_issues_tri'),
          cx: pct24(12),
          cy: pct24(12.5),
          scale: {
            durMs: 820,
            frames: [
              gpuVf(0, 0.6, 0.6),
              gpuVf(0.5, 1.06, 1.06, Curve.EaseOut),
              gpuVf(0.68, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 820,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.32, 1, Curve.EaseOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'bar',
          media: $r('app.media.st_gpu_issues_bar'),
          cx: pct24(12),
          cy: pct24(9.6),
          scale: {
            durMs: 820,
            frames: [
              gpuVf(0, 1, 0),
              gpuVf(0.45, 1, 0, Curve.Linear),
              gpuVf(0.72, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'dot',
          media: $r('app.media.st_gpu_issues_dot'),
          cx: pct24(12),
          cy: pct24(16.5),
          scale: {
            durMs: 820,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.62, 0, 0, Curve.Linear),
              gpuVf(0.84, 1.22, 1.22, Curve.EaseOut),
              gpuVf(0.96, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 820,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.61, 0, Curve.Linear),
              gpuSf(0.66, 1, Curve.EaseOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case AgentStatusKey.FAILED: {
      const shakeOuter: GpuOuterMotion = {
        translate: {
          durMs: 840,
          frames: [
            gpuVf(0, 0, 0),
            gpuVf(0.5, 0, 0, Curve.Linear),
            gpuVf(0.6, -1.8, 0, Curve.EaseInOut),
            gpuVf(0.7, 1.6, 0, Curve.EaseInOut),
            gpuVf(0.8, -1, 0, Curve.EaseInOut),
            gpuVf(0.9, 0.5, 0, Curve.EaseInOut),
            gpuVf(1, 0, 0, Curve.EaseInOut)
          ]
        }
      }
      return [
        {
          id: 'd1',
          media: $r('app.media.st_gpu_failed_d1'),
          cx: pct24(7),
          cy: pct24(7),
          outer: shakeOuter,
          scale: {
            durMs: 840,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.31, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'd2',
          media: $r('app.media.st_gpu_failed_d2'),
          cx: pct24(17),
          cy: pct24(7),
          outer: shakeOuter,
          scale: {
            durMs: 840,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.19, 0, 0, Curve.Linear),
              gpuVf(0.5, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]
    }

    case AgentStatusKey.DECLINED:
      return [
        {
          id: 'ring',
          media: $r('app.media.st_gpu_declined_ring'),
          cx: pct24(12),
          cy: pct24(12),
          scale: {
            durMs: 680,
            frames: [
              gpuVf(0, 0.55, 0.55),
              gpuVf(0.52, 1.05, 1.05, Curve.EaseOut),
              gpuVf(0.66, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 680,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.35, 1, Curve.EaseOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'slash',
          media: $r('app.media.st_gpu_declined_slash'),
          cx: pct24(6.4),
          cy: pct24(6.4),
          scale: {
            durMs: 680,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.58, 0, 0, Curve.Linear),
              gpuVf(0.92, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case AgentStatusKey.STOPPED:
    default:
      return [
        {
          id: 'sq',
          media: $r('app.media.status_stopped'),
          cx: pct24(12),
          cy: pct24(12),
          scale: {
            durMs: 480,
            frames: [
              gpuVf(0, 0.3, 0.3),
              gpuVf(0.6, 1.14, 1.14, Curve.EaseOut),
              gpuVf(0.92, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 480,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.38, 1, Curve.EaseOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        }
      ]
  }
}

@ComponentV2
export struct AgentStatusGpuIcon {
  @Require @Param status: AgentStatusKey
  @Param iconSize: number = 16
  @Param iterations: number = -1

  @Computed
  private get layers(): GpuLayerSpec[] {
    return buildStatusGpuLayers(this.status)
  }

  build() {
    GpuVectorIcon({
      keyPrefix: `st:${this.status}`,
      layers: this.layers,
      iconSize: this.iconSize,
      viewBoxSize: 24,
      iterations: this.iterations,
      clipRoot: this.status === AgentStatusKey.RUNNING || this.status === AgentStatusKey.MAILING
    })
  }
}
