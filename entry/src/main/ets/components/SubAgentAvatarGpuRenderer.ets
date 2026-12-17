import {
  resolveSubAgentAvatarResource,
  SubAgentAvatarRole,
  SubAgentAvatarState
} from '../config/SubAgentAvatarConfig'
import {
  GpuLayerSpec,
  GpuOuterMotion,
  gpuPct,
  gpuSf,
  GpuVectorIcon,
  gpuVf
} from './GpuVectorMotion'

function pct36(coord: number): string {
  return gpuPct(coord, 36)
}

function resolveOrbitSparkResource(role: SubAgentAvatarRole): Resource {
  switch (role) {
    case SubAgentAvatarRole.EXPLORER:
      return $r('app.media.sa_gpu_explorer_orbit')
    case SubAgentAvatarRole.PLANNER:
      return $r('app.media.sa_gpu_planner_orbit')
    case SubAgentAvatarRole.CODER:
      return $r('app.media.sa_gpu_coder_orbit')
    case SubAgentAvatarRole.REVIEWER:
      return $r('app.media.sa_gpu_reviewer_orbit')
    case SubAgentAvatarRole.WRITER:
    default:
      return $r('app.media.sa_gpu_writer_orbit')
  }
}

function resolveDoneRingResource(role: SubAgentAvatarRole): Resource {
  switch (role) {
    case SubAgentAvatarRole.EXPLORER:
      return $r('app.media.sa_gpu_explorer_ring')
    case SubAgentAvatarRole.PLANNER:
      return $r('app.media.sa_gpu_planner_ring')
    case SubAgentAvatarRole.CODER:
      return $r('app.media.sa_gpu_coder_ring')
    case SubAgentAvatarRole.REVIEWER:
      return $r('app.media.sa_gpu_reviewer_ring')
    case SubAgentAvatarRole.WRITER:
    default:
      return $r('app.media.sa_gpu_writer_ring')
  }
}

function buildDoneLayers(role: SubAgentAvatarRole): GpuLayerSpec[] {
  const idleMedia = resolveSubAgentAvatarResource(role, SubAgentAvatarState.IDLE, false)
  return [
    {
      id: 'ring',
      media: resolveDoneRingResource(role),
      cx: pct36(18),
      cy: pct36(18),
      scale: {
        durMs: 1000,
        frames: [
          gpuVf(0, 0.86, 0.86),
          gpuVf(0.42, 1.04, 1.04, Curve.EaseOut),
          gpuVf(0.7, 1.08, 1.08, Curve.EaseOut),
          gpuVf(1, 1.08, 1.08, Curve.Linear)
        ]
      },
      opacity: {
        durMs: 1000,
        frames: [
          gpuSf(0, 0),
          gpuSf(0.18, 1, Curve.EaseOut),
          gpuSf(0.42, 1, Curve.Linear),
          gpuSf(0.7, 0, Curve.EaseOut),
          gpuSf(1, 0, Curve.Linear)
        ]
      }
    },
    {
      id: 'disc',
      media: idleMedia,
      cx: pct36(18),
      cy: pct36(18),
      scale: {
        durMs: 1000,
        frames: [
          gpuVf(0, 1, 1),
          gpuVf(0.3, 1, 1, Curve.Linear),
          gpuVf(0.52, 1.08, 1.08, Curve.EaseOut),
          gpuVf(0.85, 1, 1, Curve.EaseInOut),
          gpuVf(1, 1, 1, Curve.Linear)
        ]
      }
    },
    {
      id: 'badge_bg',
      media: $r('app.media.sa_gpu_badge_done_bg'),
      cx: pct36(29.2),
      cy: pct36(29.2),
      scale: {
        durMs: 1000,
        frames: [
          gpuVf(0, 0, 0),
          gpuVf(0.4, 0, 0, Curve.Linear),
          gpuVf(0.72, 1.12, 1.12, Curve.EaseOut),
          gpuVf(0.9, 1, 1, Curve.EaseInOut),
          gpuVf(1, 1, 1, Curve.Linear)
        ]
      }
    },
    {
      id: 'badge_check',
      media: $r('app.media.sa_gpu_badge_done_check'),
      cx: pct36(29.2),
      cy: pct36(29.2),
      clipWidth: {
        durMs: 1000,
        frames: [
          gpuSf(0, 25),
          gpuSf(0.68, 25, Curve.Linear),
          gpuSf(0.98, 34, Curve.EaseOut),
          gpuSf(1, 36, Curve.Linear)
        ]
      }
    }
  ]
}

function buildFailedLayers(role: SubAgentAvatarRole): GpuLayerSpec[] {
  const idleMedia = resolveSubAgentAvatarResource(role, SubAgentAvatarState.IDLE, false)
  return [
    {
      id: 'disc',
      media: idleMedia,
      translate: {
        durMs: 650,
        frames: [
          gpuVf(0, 0, 0),
          gpuVf(0.15, -1.4, 0, Curve.EaseInOut),
          gpuVf(0.31, 1.4, 0, Curve.EaseInOut),
          gpuVf(0.46, -0.9, 0, Curve.EaseInOut),
          gpuVf(0.62, 0.5, 0, Curve.EaseInOut),
          gpuVf(0.77, 0, 0, Curve.EaseInOut),
          gpuVf(1, 0, 0, Curve.Linear)
        ]
      }
    },
    {
      id: 'badge',
      media: $r('app.media.sa_gpu_badge_failed'),
      cx: pct36(29.2),
      cy: pct36(29.2),
      scale: {
        durMs: 650,
        frames: [
          gpuVf(0, 0, 0),
          gpuVf(0.31, 0, 0, Curve.Linear),
          gpuVf(0.75, 1.12, 1.12, Curve.EaseOut),
          gpuVf(1, 1, 1, Curve.EaseInOut)
        ]
      }
    }
  ]
}

function buildOrbitLayer(role: SubAgentAvatarRole): GpuLayerSpec {
  return {
    id: 'orbit',
    media: resolveOrbitSparkResource(role),
    cx: pct36(18),
    cy: pct36(18),
    rotate: {
      durMs: 2400,
      frames: [
        gpuSf(0, 0),
        gpuSf(1, 360, Curve.Linear)
      ]
    }
  }
}

function buildWorkingLayers(role: SubAgentAvatarRole): GpuLayerSpec[] {
  const orbit = buildOrbitLayer(role)
  switch (role) {
    case SubAgentAvatarRole.EXPLORER:
      return [
        { id: 'base', media: $r('app.media.sa_gpu_explorer_base') },
        orbit,
        {
          id: 'needle',
          media: $r('app.media.sa_gpu_explorer_needle'),
          cx: pct36(18),
          cy: pct36(18),
          rotate: {
            durMs: 3000,
            frames: [
              gpuSf(0, 45),
              gpuSf(0.16, -65, Curve.EaseInOut),
              gpuSf(0.34, 155, Curve.EaseInOut),
              gpuSf(0.5, 20, Curve.EaseInOut),
              gpuSf(0.6, 56, Curve.EaseInOut),
              gpuSf(0.68, 45, Curve.EaseInOut),
              gpuSf(1, 45, Curve.Linear)
            ]
          }
        },
        {
          id: 'ripple',
          media: $r('app.media.sa_gpu_explorer_ripple'),
          cx: pct36(18),
          cy: pct36(18),
          scale: {
            durMs: 3000,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.64, 1, 1, Curve.Linear),
              gpuVf(0.92, 1.55, 1.55, Curve.EaseOut),
              gpuVf(1, 1.55, 1.55, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 3000,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.64, 0, Curve.Linear),
              gpuSf(0.67, 0.85, Curve.EaseOut),
              gpuSf(0.92, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        }
      ]

    case SubAgentAvatarRole.PLANNER:
      return [
        { id: 'base', media: $r('app.media.sa_gpu_planner_base') },
        orbit,
        {
          id: 'path',
          media: $r('app.media.sa_gpu_planner_path'),
          clipWidth: {
            durMs: 3000,
            frames: [
              gpuSf(0, 10.5),
              gpuSf(0.62, 26.5, Curve.Linear),
              gpuSf(0.96, 26.5, Curve.Linear),
              gpuSf(1, 10.5, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 3000,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.86, 1, Curve.Linear),
              gpuSf(0.96, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'mid_ring',
          media: $r('app.media.sa_gpu_planner_mid_ring'),
          cx: pct36(17.5),
          cy: pct36(12.5),
          scale: {
            durMs: 3000,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.31, 1, 1, Curve.Linear),
              gpuVf(0.36, 1.35, 1.35, Curve.EaseOut),
              gpuVf(0.42, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'mid_fill',
          media: $r('app.media.sa_gpu_planner_mid_fill'),
          cx: pct36(17.5),
          cy: pct36(12.5),
          scale: {
            durMs: 3000,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.31, 1, 1, Curve.Linear),
              gpuVf(0.36, 1.35, 1.35, Curve.EaseOut),
              gpuVf(0.42, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 3000,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.31, 0, Curve.Linear),
              gpuSf(0.36, 1, Curve.EaseOut),
              gpuSf(0.86, 1, Curve.Linear),
              gpuSf(0.96, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.sa_gpu_planner_star'),
          cx: pct36(25),
          cy: pct36(20),
          scale: {
            durMs: 3000,
            frames: [
              gpuVf(0, 0.55, 0.55),
              gpuVf(0.6, 0.55, 0.55, Curve.Linear),
              gpuVf(0.68, 1.3, 1.3, Curve.EaseOut),
              gpuVf(0.76, 1, 1, Curve.EaseInOut),
              gpuVf(0.88, 1, 1, Curve.Linear),
              gpuVf(0.96, 0.55, 0.55, Curve.EaseIn),
              gpuVf(1, 0.55, 0.55, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 3000,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.6, 0, Curve.Linear),
              gpuSf(0.68, 45, Curve.EaseOut),
              gpuSf(0.76, 90, Curve.EaseInOut),
              gpuSf(1, 90, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 3000,
            frames: [
              gpuSf(0, 0.5),
              gpuSf(0.6, 0.5, Curve.Linear),
              gpuSf(0.68, 1, Curve.EaseOut),
              gpuSf(0.88, 1, Curve.Linear),
              gpuSf(0.96, 0.5, Curve.EaseIn),
              gpuSf(1, 0.5, Curve.Linear)
            ]
          }
        }
      ]

    case SubAgentAvatarRole.CODER:
      return [
        { id: 'base', media: $r('app.media.sa_gpu_coder_base') },
        orbit,
        {
          id: 'l',
          media: $r('app.media.sa_gpu_coder_l'),
          translate: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.06, 1.3, 0, Curve.EaseOut),
              gpuVf(0.14, 0, 0, Curve.EaseInOut),
              gpuVf(0.5, 0, 0, Curve.Linear),
              gpuVf(0.56, 1.3, 0, Curve.EaseOut),
              gpuVf(0.64, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'r',
          media: $r('app.media.sa_gpu_coder_r'),
          translate: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.25, 0, 0, Curve.Linear),
              gpuVf(0.31, -1.3, 0, Curve.EaseOut),
              gpuVf(0.39, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.sa_gpu_coder_star'),
          cx: pct36(18),
          cy: pct36(18),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.1, 1.15, 1.15, Curve.EaseInOut),
              gpuVf(0.18, 1, 1, Curve.EaseInOut),
              gpuVf(0.25, 1, 1, Curve.Linear),
              gpuVf(0.35, 1.15, 1.15, Curve.EaseInOut),
              gpuVf(0.43, 1, 1, Curve.EaseInOut),
              gpuVf(0.5, 1, 1, Curve.Linear),
              gpuVf(0.6, 1.15, 1.15, Curve.EaseInOut),
              gpuVf(0.68, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.1, 50, Curve.EaseInOut),
              gpuSf(0.18, 90, Curve.EaseInOut),
              gpuSf(0.25, 90, Curve.Linear),
              gpuSf(0.35, 140, Curve.EaseInOut),
              gpuSf(0.43, 180, Curve.EaseInOut),
              gpuSf(0.5, 180, Curve.Linear),
              gpuSf(0.6, 230, Curve.EaseInOut),
              gpuSf(0.68, 270, Curve.EaseInOut),
              gpuSf(1, 270, Curve.Linear)
            ]
          }
        },
        {
          id: 'd1',
          media: $r('app.media.sa_gpu_coder_d1'),
          cx: pct36(13.4),
          cy: pct36(26.4),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 1),
              gpuVf(0.08, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.78, 1, Curve.Linear),
              gpuSf(0.9, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'd2',
          media: $r('app.media.sa_gpu_coder_d2'),
          cx: pct36(17.2),
          cy: pct36(26.4),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 1),
              gpuVf(0.25, 0, 1, Curve.Linear),
              gpuVf(0.33, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.25, 0, Curve.Linear),
              gpuSf(0.33, 1, Curve.EaseOut),
              gpuSf(0.78, 1, Curve.Linear),
              gpuSf(0.9, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'd3',
          media: $r('app.media.sa_gpu_coder_d3'),
          cx: pct36(21.4),
          cy: pct36(26.4),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 1),
              gpuVf(0.5, 0, 1, Curve.Linear),
              gpuVf(0.58, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.5, 0, Curve.Linear),
              gpuSf(0.58, 1, Curve.EaseOut),
              gpuSf(0.78, 1, Curve.Linear),
              gpuSf(0.9, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        }
      ]

    case SubAgentAvatarRole.REVIEWER: {
      const blinkOuter: GpuOuterMotion = {
        cx: pct36(18),
        cy: pct36(18),
        scale: {
          durMs: 3200,
          frames: [
            gpuVf(0, 1, 1),
            gpuVf(0.74, 1, 1, Curve.Linear),
            gpuVf(0.8, 1, 0.1, Curve.EaseInOut),
            gpuVf(0.88, 1, 1, Curve.EaseInOut),
            gpuVf(1, 1, 1, Curve.Linear)
          ]
        }
      }
      return [
        { id: 'base', media: $r('app.media.sa_gpu_reviewer_base') },
        orbit,
        {
          id: 'eye',
          media: $r('app.media.sa_gpu_reviewer_eye'),
          outer: blinkOuter
        },
        {
          id: 'iris',
          media: $r('app.media.sa_gpu_reviewer_iris'),
          outer: blinkOuter,
          translate: {
            durMs: 3200,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.08, 0, 0, Curve.Linear),
              gpuVf(0.18, -3.4, 0, Curve.EaseInOut),
              gpuVf(0.3, -3.4, 0, Curve.Linear),
              gpuVf(0.42, 3.4, 0, Curve.EaseInOut),
              gpuVf(0.54, 3.4, 0, Curve.Linear),
              gpuVf(0.64, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        }
      ]
    }

    case SubAgentAvatarRole.WRITER:
    default:
      return [
        { id: 'base', media: $r('app.media.sa_gpu_writer_base') },
        orbit,
        {
          id: 'wave',
          media: $r('app.media.sa_gpu_writer_wave'),
          clipWidth: {
            durMs: 2400,
            frames: [
              gpuSf(0, 8),
              gpuSf(0.66, 22.5, Curve.Linear),
              gpuSf(0.94, 22.5, Curve.Linear),
              gpuSf(1, 8, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.84, 1, Curve.Linear),
              gpuSf(0.94, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'star',
          media: $r('app.media.sa_gpu_writer_star'),
          cx: pct36(24.8),
          cy: pct36(26.4),
          scale: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.66, 0, 0, Curve.Linear),
              gpuVf(0.74, 1.25, 1.25, Curve.EaseOut),
              gpuVf(0.84, 1, 1, Curve.EaseInOut),
              gpuVf(0.94, 0, 0, Curve.EaseIn),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.66, 0, Curve.Linear),
              gpuSf(0.74, 45, Curve.EaseOut),
              gpuSf(0.84, 90, Curve.EaseInOut),
              gpuSf(1, 90, Curve.Linear)
            ]
          }
        },
        {
          id: 'nib',
          media: $r('app.media.sa_gpu_writer_nib'),
          translate: {
            durMs: 2400,
            frames: [
              gpuVf(0, -12, 0),
              gpuVf(0.07, -11.1, -1.29, Curve.Linear),
              gpuVf(0.13, -9.78, -2.13, Curve.Linear),
              gpuVf(0.2, -8.22, -2.13, Curve.Linear),
              gpuVf(0.26, -6.9, -1.29, Curve.Linear),
              gpuVf(0.33, -6, 0, Curve.Linear),
              gpuVf(0.4, -5.1, 1.29, Curve.Linear),
              gpuVf(0.46, -3.78, 2.13, Curve.Linear),
              gpuVf(0.53, -2.22, 2.13, Curve.Linear),
              gpuVf(0.59, -0.9, 1.29, Curve.Linear),
              gpuVf(0.66, 0, 0, Curve.Linear),
              gpuVf(0.74, 0.6, -1.8, Curve.EaseOut),
              gpuVf(0.84, 0.6, -1.8, Curve.Linear),
              gpuVf(0.97, -12, 0, Curve.EaseInOut),
              gpuVf(1, -12, 0, Curve.Linear)
            ]
          }
        }
      ]
  }
}

@ComponentV2
export struct SubAgentAvatarGpuIcon {
  @Require @Param role: SubAgentAvatarRole
  @Require @Param state: SubAgentAvatarState
  @Param iconSize: number = 32
  @Param iterations: number = -1

  @Computed
  private get layers(): GpuLayerSpec[] {
    if (this.state === SubAgentAvatarState.DONE) {
      return buildDoneLayers(this.role)
    }
    if (this.state === SubAgentAvatarState.FAILED) {
      return buildFailedLayers(this.role)
    }
    return buildWorkingLayers(this.role)
  }

  build() {
    GpuVectorIcon({
      keyPrefix: `sa:${this.role}:${this.state}`,
      layers: this.layers,
      iconSize: this.iconSize,
      viewBoxSize: 36,
      iterations: this.iterations
    })
  }
}
