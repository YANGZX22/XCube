import { ConversationIconKey } from '../config/ConversationIconConfig'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import {
  GpuLayerSpec,
  GpuOuterMotion,
  gpuPct,
  gpuSf,
  GpuVectorIcon,
  GpuVecTrack,
  gpuVf
} from './GpuVectorMotion'

function pct32(coord16: number): string {
  return gpuPct(coord16 + 8, 32)
}

function popScaleTrack(durMs: number, startFrac: number, endFrac: number, overshoot: number = 1.16): GpuVecTrack {
  const midFrac = startFrac + (endFrac - startFrac) * 0.7
  const frames = [gpuVf(0, 0, 0)]
  if (startFrac > 0) {
    frames.push(gpuVf(startFrac, 0, 0, Curve.Linear))
  }
  frames.push(gpuVf(midFrac, overshoot, overshoot, Curve.EaseOut))
  frames.push(gpuVf(endFrac, 1, 1, Curve.EaseInOut))
  if (endFrac < 1) {
    frames.push(gpuVf(1, 1, 1, Curve.Linear))
  }
  return { durMs: durMs, frames: frames }
}

function popScaleYTrack(durMs: number, startFrac: number, endFrac: number, overshoot: number = 1.08): GpuVecTrack {
  const midFrac = startFrac + (endFrac - startFrac) * 0.72
  const frames = [gpuVf(0, 1, 0)]
  if (startFrac > 0) {
    frames.push(gpuVf(startFrac, 1, 0, Curve.Linear))
  }
  frames.push(gpuVf(midFrac, 1, overshoot, Curve.EaseOut))
  frames.push(gpuVf(endFrac, 1, 1, Curve.EaseInOut))
  if (endFrac < 1) {
    frames.push(gpuVf(1, 1, 1, Curve.Linear))
  }
  return { durMs: durMs, frames: frames }
}

export function resolveConversationIconTileColorHex(key: ConversationIconKey): string {
  switch (key) {
    case ConversationIconKey.SPARK:
    case ConversationIconKey.MATH:
    case ConversationIconKey.LEARN:
    case ConversationIconKey.MUSIC:
      return '#7C5CFF'
    case ConversationIconKey.DATA:
    case ConversationIconKey.DOC:
    case ConversationIconKey.IMAGE:
      return '#3D7BFF'
    case ConversationIconKey.CODE:
    case ConversationIconKey.MAIL:
    case ConversationIconKey.SCIENCE:
    case ConversationIconKey.TRAVEL:
      return '#22C3F5'
    case ConversationIconKey.PLAN:
    case ConversationIconKey.TRANSLATE:
    case ConversationIconKey.MONEY:
      return '#1FAE6B'
    case ConversationIconKey.IDEA:
    case ConversationIconKey.BOOK:
    case ConversationIconKey.FOOD:
      return '#FFB23E'
    case ConversationIconKey.WRITE:
    case ConversationIconKey.DESIGN:
    case ConversationIconKey.GAME:
      return '#FF4F9A'
    case ConversationIconKey.BUG:
    case ConversationIconKey.HEALTH:
      return '#F04438'
    case ConversationIconKey.HOME:
    case ConversationIconKey.CHAT:
    default:
      return '#64748B'
  }
}

function buildConversationGpuLayers(key: ConversationIconKey): GpuLayerSpec[] {
  switch (key) {
    case ConversationIconKey.SPARK:
      return [
        {
          id: 'big',
          media: $r('app.media.conv_gpu_spark_big'),
          cx: pct32(6.8),
          cy: pct32(9.2),
          scale: {
            durMs: 800,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.4, 1.15, 1.15, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.EaseInOut)
            ]
          },
          rotate: {
            durMs: 800,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.4, 50, Curve.EaseInOut),
              gpuSf(1, 90, Curve.EaseInOut)
            ]
          }
        },
        {
          id: 'small',
          media: $r('app.media.conv_gpu_spark_small'),
          cx: pct32(12.6),
          cy: pct32(3.6),
          scale: popScaleTrack(800, 0.19, 0.94, 1.16),
          opacity: {
            durMs: 800,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.18, 0, Curve.Linear),
              gpuSf(0.24, 1, Curve.EaseOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case ConversationIconKey.IDEA:
      return [
        {
          id: 'glow',
          media: $r('app.media.conv_icon_idea_glow'),
          cx: pct32(8),
          cy: pct32(6.5),
          scale: {
            durMs: 800,
            frames: [
              gpuVf(0, 0.6, 0.6),
              gpuVf(0.35, 1.05, 1.05, Curve.EaseOut),
              gpuVf(1, 1.15, 1.15, Curve.EaseOut)
            ]
          },
          opacity: {
            durMs: 800,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.35, 0.38, Curve.EaseOut),
              gpuSf(1, 0, Curve.EaseOut)
            ]
          }
        },
        {
          id: 'bulb',
          media: $r('app.media.conv_icon_idea_bulb')
        },
        {
          id: 'rays',
          media: $r('app.media.conv_icon_idea_rays'),
          cx: pct32(8),
          cy: pct32(6.5),
          scale: {
            durMs: 800,
            frames: [
              gpuVf(0, 0.8, 0.8),
              gpuVf(0.3, 1, 1, Curve.EaseOut),
              gpuVf(0.6, 1, 1, Curve.Linear),
              gpuVf(1, 1.1, 1.1, Curve.EaseOut)
            ]
          },
          opacity: {
            durMs: 800,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.3, 1, Curve.EaseOut),
              gpuSf(0.6, 1, Curve.Linear),
              gpuSf(1, 0, Curve.EaseOut)
            ]
          }
        }
      ]

    case ConversationIconKey.PLAN:
      return [
        {
          id: 'lines',
          media: $r('app.media.conv_gpu_plan_lines')
        },
        {
          id: 't1',
          media: $r('app.media.conv_gpu_plan_t1'),
          clipWidth: {
            durMs: 900,
            frames: [
              gpuSf(0, 8.5),
              gpuSf(0.5, 14.5, Curve.EaseOut),
              gpuSf(1, 14.5, Curve.Linear)
            ]
          }
        },
        {
          id: 't2',
          media: $r('app.media.conv_gpu_plan_t2'),
          clipWidth: {
            durMs: 900,
            frames: [
              gpuSf(0, 8.5),
              gpuSf(0.22, 8.5, Curve.Linear),
              gpuSf(0.72, 14.5, Curve.EaseOut),
              gpuSf(1, 14.5, Curve.Linear)
            ]
          }
        },
        {
          id: 'dot',
          media: $r('app.media.conv_gpu_plan_dot'),
          cx: pct32(3.2),
          cy: pct32(12),
          scale: {
            durMs: 900,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.44, 1, 1, Curve.Linear),
              gpuVf(0.72, 1.35, 1.35, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.EaseOut)
            ]
          }
        }
      ]

    case ConversationIconKey.CODE:
      return [
        {
          id: 'l',
          media: $r('app.media.conv_gpu_code_l'),
          translate: {
            durMs: 650,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.4, -1.3, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.EaseInOut)
            ]
          }
        },
        {
          id: 'r',
          media: $r('app.media.conv_gpu_code_r'),
          translate: {
            durMs: 650,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.4, 1.3, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.EaseInOut)
            ]
          }
        },
        {
          id: 'slash',
          media: $r('app.media.conv_gpu_code_slash'),
          cx: pct32(8),
          cy: pct32(8),
          rotate: {
            durMs: 650,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.4, 16, Curve.EaseInOut),
              gpuSf(1, 0, Curve.EaseInOut)
            ]
          }
        }
      ]

    case ConversationIconKey.BUG: {
      const wiggleOuter: GpuOuterMotion = {
        cx: pct32(8),
        cy: pct32(8.2),
        rotate: {
          durMs: 700,
          frames: [
            gpuSf(0, 0),
            gpuSf(0.15, -10, Curve.EaseInOut),
            gpuSf(0.35, 9, Curve.EaseInOut),
            gpuSf(0.55, -6, Curve.EaseInOut),
            gpuSf(0.75, 3, Curve.EaseInOut),
            gpuSf(1, 0, Curve.EaseInOut)
          ]
        }
      }
      return [
        {
          id: 'body',
          media: $r('app.media.conv_gpu_bug_body'),
          outer: wiggleOuter
        },
        {
          id: 'ant',
          media: $r('app.media.conv_gpu_bug_ant'),
          cx: pct32(8),
          cy: pct32(3.9),
          outer: wiggleOuter,
          scale: {
            durMs: 700,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.25, 1, 0.65, Curve.EaseInOut),
              gpuVf(0.5, 1, 1, Curve.EaseInOut),
              gpuVf(0.75, 1, 0.65, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.EaseInOut)
            ]
          }
        }
      ]
    }

    case ConversationIconKey.DATA:
      return [
        {
          id: 'base',
          media: $r('app.media.conv_gpu_data_base')
        },
        {
          id: 'b1',
          media: $r('app.media.conv_gpu_data_b1'),
          cx: pct32(4),
          cy: pct32(12),
          scale: popScaleYTrack(720, 0, 0.76, 1.08)
        },
        {
          id: 'b2',
          media: $r('app.media.conv_gpu_data_b2'),
          cx: pct32(8),
          cy: pct32(12),
          scale: popScaleYTrack(720, 0.11, 0.88, 1.08)
        },
        {
          id: 'b3',
          media: $r('app.media.conv_gpu_data_b3'),
          cx: pct32(12),
          cy: pct32(12),
          scale: popScaleYTrack(720, 0.22, 1, 1.08)
        }
      ]

    case ConversationIconKey.MATH:
      return [
        {
          id: 'm1',
          media: $r('app.media.conv_gpu_math_m1'),
          cx: pct32(4.5),
          cy: pct32(4.5),
          scale: popScaleTrack(720, 0, 0.62, 1.15)
        },
        {
          id: 'm2',
          media: $r('app.media.conv_gpu_math_m2'),
          cx: pct32(11.5),
          cy: pct32(4.5),
          scale: popScaleTrack(720, 0.12, 0.75, 1.15)
        },
        {
          id: 'm3',
          media: $r('app.media.conv_gpu_math_m3'),
          cx: pct32(4.5),
          cy: pct32(11.4),
          scale: popScaleTrack(720, 0.24, 0.88, 1.15)
        },
        {
          id: 'm4',
          media: $r('app.media.conv_gpu_math_m4'),
          cx: pct32(11.5),
          cy: pct32(11.4),
          scale: popScaleTrack(720, 0.36, 1, 1.15)
        }
      ]

    case ConversationIconKey.WRITE:
      return [
        {
          id: 'pencil',
          media: $r('app.media.conv_gpu_write_pencil'),
          translate: {
            durMs: 700,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.2, -1.2, 0.6, Curve.EaseInOut),
              gpuVf(0.4, 0.6, -0.3, Curve.EaseInOut),
              gpuVf(0.6, -0.8, 0.4, Curve.EaseInOut),
              gpuVf(0.8, 0.4, -0.2, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.EaseInOut)
            ]
          }
        },
        {
          id: 'line',
          media: $r('app.media.conv_gpu_write_line'),
          cx: pct32(8.6),
          cy: pct32(14.4),
          scale: {
            durMs: 700,
            frames: [
              gpuVf(0, 0, 1),
              gpuVf(0.21, 0, 1, Curve.Linear),
              gpuVf(0.93, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case ConversationIconKey.DOC: {
      const hopOuter: GpuOuterMotion = {
        translate: {
          durMs: 650,
          frames: [
            gpuVf(0, 0, 0),
            gpuVf(0.35, 0, -1, Curve.EaseOut),
            gpuVf(1, 0, 0, Curve.EaseOut)
          ]
        }
      }
      return [
        {
          id: 'frame',
          media: $r('app.media.conv_gpu_doc_frame'),
          outer: hopOuter
        },
        {
          id: 'l1',
          media: $r('app.media.conv_gpu_doc_l1'),
          cx: pct32(5.6),
          cy: pct32(8.4),
          outer: hopOuter,
          scale: {
            durMs: 650,
            frames: [
              gpuVf(0, 0, 1),
              gpuVf(0.62, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'l2',
          media: $r('app.media.conv_gpu_doc_l2'),
          cx: pct32(5.6),
          cy: pct32(11.2),
          outer: hopOuter,
          scale: {
            durMs: 650,
            frames: [
              gpuVf(0, 0, 1),
              gpuVf(0.23, 0, 1, Curve.Linear),
              gpuVf(0.85, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]
    }

    case ConversationIconKey.MAIL: {
      const envHop: GpuOuterMotion = {
        translate: {
          durMs: 700,
          frames: [
            gpuVf(0, 0, 0),
            gpuVf(0.3, 0, -1, Curve.EaseInOut),
            gpuVf(1, 0, 0, Curve.EaseInOut)
          ]
        }
      }
      return [
        {
          id: 'env',
          media: $r('app.media.conv_gpu_mail_env'),
          outer: envHop
        },
        {
          id: 'flap',
          media: $r('app.media.conv_gpu_mail_flap'),
          cx: pct32(8),
          cy: pct32(4),
          outer: envHop,
          scale: {
            durMs: 700,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.4, 1, -0.9, Curve.EaseInOut),
              gpuVf(0.6, 1, -0.9, Curve.Linear),
              gpuVf(1, 1, 1, Curve.EaseInOut)
            ]
          }
        }
      ]
    }

    case ConversationIconKey.TRANSLATE:
      return [
        {
          id: 'a',
          media: $r('app.media.conv_gpu_translate_a'),
          translate: {
            durMs: 700,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.45, 1.4, 1, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.EaseInOut)
            ]
          },
          opacity: {
            durMs: 700,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.45, 0.35, Curve.EaseInOut),
              gpuSf(1, 1, Curve.EaseInOut)
            ]
          }
        },
        {
          id: 'b',
          media: $r('app.media.conv_gpu_translate_b'),
          translate: {
            durMs: 700,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.45, -1.4, -1, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.EaseInOut)
            ]
          },
          opacity: {
            durMs: 700,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.45, 0.35, Curve.EaseInOut),
              gpuSf(1, 1, Curve.EaseInOut)
            ]
          }
        }
      ]

    case ConversationIconKey.BOOK:
      return [
        {
          id: 'base',
          media: $r('app.media.conv_icon_book_base')
        },
        {
          id: 'page',
          media: $r('app.media.conv_icon_book_page'),
          cx: pct32(8),
          cy: pct32(8.4),
          scale: {
            durMs: 800,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.08, 0.92, 1, Curve.EaseOut),
              gpuVf(0.6, -1, 1, Curve.EaseInOut),
              gpuVf(1, -1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 800,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.08, 1, Curve.EaseOut),
              gpuSf(0.6, 1, Curve.Linear),
              gpuSf(1, 0, Curve.EaseInOut)
            ]
          }
        }
      ]

    case ConversationIconKey.LEARN: {
      const capToss: GpuOuterMotion = {
        cx: pct32(8),
        cy: pct32(7.7),
        translate: {
          durMs: 750,
          frames: [
            gpuVf(0, 0, 0),
            gpuVf(0.35, 0, -2.4, Curve.EaseOut),
            gpuVf(0.7, 0, 0.4, Curve.EaseOut),
            gpuVf(1, 0, 0, Curve.EaseOut)
          ]
        },
        rotate: {
          durMs: 750,
          frames: [
            gpuSf(0, 0),
            gpuSf(0.35, -10, Curve.EaseOut),
            gpuSf(0.7, 2, Curve.EaseOut),
            gpuSf(1, 0, Curve.EaseOut)
          ]
        }
      }
      return [
        {
          id: 'cap',
          media: $r('app.media.conv_gpu_learn_cap'),
          outer: capToss
        },
        {
          id: 'tassel',
          media: $r('app.media.conv_gpu_learn_tassel'),
          cx: pct32(14.8),
          cy: pct32(5.8),
          outer: capToss,
          rotate: {
            durMs: 750,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.3, 25, Curve.EaseInOut),
              gpuSf(0.65, -15, Curve.EaseInOut),
              gpuSf(1, 0, Curve.EaseInOut)
            ]
          }
        }
      ]
    }

    case ConversationIconKey.SCIENCE:
      return [
        {
          id: 'flask',
          media: $r('app.media.conv_gpu_science_flask')
        },
        {
          id: 'b1',
          media: $r('app.media.conv_gpu_science_b1'),
          translate: {
            durMs: 1000,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.54, 0, -6, Curve.EaseIn),
              gpuVf(0.57, 0, 0, Curve.Linear),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 1000,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.54, 0, Curve.EaseIn),
              gpuSf(0.57, 0, Curve.Linear),
              gpuSf(1, 1, Curve.EaseOut)
            ]
          }
        },
        {
          id: 'b2',
          media: $r('app.media.conv_gpu_science_b2'),
          translate: {
            durMs: 1000,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.2, 0, 0, Curve.Linear),
              gpuVf(0.74, 0, -6, Curve.EaseIn),
              gpuVf(0.77, 0, 0, Curve.Linear),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 1000,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.2, 1, Curve.Linear),
              gpuSf(0.74, 0, Curve.EaseIn),
              gpuSf(0.77, 0, Curve.Linear),
              gpuSf(1, 1, Curve.EaseOut)
            ]
          }
        }
      ]

    case ConversationIconKey.DESIGN: {
      const tiltOuter: GpuOuterMotion = {
        cx: pct32(8),
        cy: pct32(8),
        rotate: {
          durMs: 750,
          frames: [
            gpuSf(0, 0),
            gpuSf(0.4, -12, Curve.EaseInOut),
            gpuSf(1, 0, Curve.EaseInOut)
          ]
        }
      }
      return [
        {
          id: 'palette',
          media: $r('app.media.conv_gpu_design_palette'),
          outer: tiltOuter
        },
        {
          id: 'd1',
          media: $r('app.media.conv_gpu_design_d1'),
          cx: pct32(4.7),
          cy: pct32(7.6),
          outer: tiltOuter,
          scale: popScaleTrack(750, 0.12, 0.64, 1.18)
        },
        {
          id: 'd2',
          media: $r('app.media.conv_gpu_design_d2'),
          cx: pct32(6),
          cy: pct32(4.6),
          outer: tiltOuter,
          scale: popScaleTrack(750, 0.22, 0.74, 1.18)
        },
        {
          id: 'd3',
          media: $r('app.media.conv_gpu_design_d3'),
          cx: pct32(9.4),
          cy: pct32(4.2),
          outer: tiltOuter,
          scale: popScaleTrack(750, 0.32, 0.84, 1.18)
        },
        {
          id: 'd4',
          media: $r('app.media.conv_gpu_design_d4'),
          cx: pct32(11.9),
          cy: pct32(6.3),
          outer: tiltOuter,
          scale: popScaleTrack(750, 0.42, 0.94, 1.18)
        }
      ]
    }

    case ConversationIconKey.IMAGE:
      return [
        {
          id: 'base',
          media: $r('app.media.conv_icon_image_base')
        },
        {
          id: 'sun',
          media: $r('app.media.conv_icon_image_sun'),
          translate: {
            durMs: 700,
            frames: [
              gpuVf(0, 0, 3),
              gpuVf(0.5, 0, 0.45, Curve.EaseOut),
              gpuVf(0.74, 0, -0.3, Curve.EaseOut),
              gpuVf(1, 0, 0, Curve.EaseInOut)
            ]
          },
          opacity: {
            durMs: 700,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.5, 1, Curve.EaseOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case ConversationIconKey.MUSIC:
      return [
        {
          id: 'notes',
          media: $r('app.media.conv_gpu_music_notes'),
          cx: pct32(5.76),
          cy: pct32(14),
          outer: {
            translate: {
              durMs: 700,
              frames: [
                gpuVf(0, 0, 0),
                gpuVf(0.25, 0, -2, Curve.EaseInOut),
                gpuVf(0.5, 0, 0, Curve.EaseInOut),
                gpuVf(0.7, 0, -1, Curve.EaseInOut),
                gpuVf(1, 0, 0, Curve.EaseInOut)
              ]
            }
          },
          rotate: {
            durMs: 700,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.25, -8, Curve.EaseInOut),
              gpuSf(0.5, 0, Curve.EaseInOut),
              gpuSf(0.7, 5, Curve.EaseInOut),
              gpuSf(1, 0, Curve.EaseInOut)
            ]
          }
        }
      ]

    case ConversationIconKey.TRAVEL:
      return [
        {
          id: 'plane',
          media: $r('app.media.conv_gpu_travel_plane'),
          translate: {
            durMs: 900,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.4, 7, -7, Curve.EaseIn),
              gpuVf(0.43, -7, 7, Curve.Linear),
              gpuVf(1, 0, 0, Curve.EaseOut)
            ]
          },
          opacity: {
            durMs: 900,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.39, 0, Curve.EaseIn),
              gpuSf(0.44, 0, Curve.Linear),
              gpuSf(1, 1, Curve.EaseOut)
            ]
          }
        }
      ]

    case ConversationIconKey.FOOD:
      return [
        {
          id: 'cup',
          media: $r('app.media.conv_gpu_food_cup')
        },
        {
          id: 's1',
          media: $r('app.media.conv_gpu_food_s1'),
          translate: {
            durMs: 920,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.39, 0, -2.2, Curve.EaseInOut),
              gpuVf(0.42, 0, 1.2, Curve.Linear),
              gpuVf(0.87, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 920,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.39, 0, Curve.EaseIn),
              gpuSf(0.43, 0, Curve.Linear),
              gpuSf(0.87, 1, Curve.EaseOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 's2',
          media: $r('app.media.conv_gpu_food_s2'),
          translate: {
            durMs: 920,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.13, 0, 0, Curve.Linear),
              gpuVf(0.52, 0, -2.2, Curve.EaseInOut),
              gpuVf(0.55, 0, 1.2, Curve.Linear),
              gpuVf(1, 0, 0, Curve.EaseInOut)
            ]
          },
          opacity: {
            durMs: 920,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.13, 1, Curve.Linear),
              gpuSf(0.52, 0, Curve.EaseIn),
              gpuSf(0.56, 0, Curve.Linear),
              gpuSf(1, 1, Curve.EaseOut)
            ]
          }
        }
      ]

    case ConversationIconKey.HEALTH:
      return [
        {
          id: 'heart',
          media: $r('app.media.conv_gpu_health_heart'),
          cx: pct32(8),
          cy: pct32(8.2),
          scale: {
            durMs: 800,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.15, 1.18, 1.18, Curve.EaseInOut),
              gpuVf(0.3, 1, 1, Curve.EaseInOut),
              gpuVf(0.45, 1.12, 1.12, Curve.EaseInOut),
              gpuVf(0.6, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case ConversationIconKey.MONEY:
      return [
        {
          id: 'coin',
          media: $r('app.media.conv_gpu_money_coin'),
          cx: pct32(8),
          cy: pct32(8),
          scale: {
            durMs: 800,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.25, 0.05, 1, Curve.EaseInOut),
              gpuVf(0.5, 1, 1, Curve.EaseInOut),
              gpuVf(0.75, 0.05, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.EaseInOut)
            ]
          }
        }
      ]

    case ConversationIconKey.GAME: {
      const padWiggle: GpuOuterMotion = {
        cx: pct32(8),
        cy: pct32(8.6),
        rotate: {
          durMs: 750,
          frames: [
            gpuSf(0, 0),
            gpuSf(0.13, -6, Curve.EaseInOut),
            gpuSf(0.27, 5, Curve.EaseInOut),
            gpuSf(0.4, -3, Curve.EaseInOut),
            gpuSf(0.53, 2, Curve.EaseInOut),
            gpuSf(0.67, 0, Curve.EaseInOut),
            gpuSf(1, 0, Curve.Linear)
          ]
        }
      }
      return [
        {
          id: 'pad',
          media: $r('app.media.conv_gpu_game_pad'),
          outer: padWiggle
        },
        {
          id: 'k1',
          media: $r('app.media.conv_gpu_game_k1'),
          outer: padWiggle,
          opacity: {
            durMs: 750,
            frames: [
              gpuSf(0, 0.25),
              gpuSf(0.33, 0.25, Curve.Linear),
              gpuSf(0.38, 1, Curve.EaseOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'k2',
          media: $r('app.media.conv_gpu_game_k2'),
          outer: padWiggle,
          opacity: {
            durMs: 750,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.33, 0.25, Curve.Linear),
              gpuSf(0.66, 0.25, Curve.Linear),
              gpuSf(0.71, 1, Curve.EaseOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        }
      ]
    }

    case ConversationIconKey.HOME:
    default:
      return [
        {
          id: 'house',
          media: $r('app.media.conv_gpu_home_house'),
          cx: pct32(8),
          cy: pct32(14.2),
          outer: {
            translate: {
              durMs: 650,
              frames: [
                gpuVf(0, 0, 0),
                gpuVf(0.2, 0, 0, Curve.Linear),
                gpuVf(0.5, 0, -1.8, Curve.EaseInOut),
                gpuVf(0.8, 0, 0, Curve.EaseInOut),
                gpuVf(1, 0, 0, Curve.Linear)
              ]
            }
          },
          scale: {
            durMs: 650,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.2, 1.06, 0.9, Curve.EaseInOut),
              gpuVf(0.5, 0.97, 1.04, Curve.EaseInOut),
              gpuVf(0.8, 1.03, 0.97, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.EaseInOut)
            ]
          }
        }
      ]
  }
}

@ComponentV2
export struct ConversationIconGpuAnimated {
  @Require @Param iconKey: ConversationIconKey
  @Require @Param runId: number
  @Param iconSize: number = 36

  @Computed
  private get layers(): GpuLayerSpec[] {
    return buildConversationGpuLayers(this.iconKey)
  }

  @Computed
  private get tileBackground(): string {
    return withColorAlpha(
      resolveConversationIconTileColorHex(this.iconKey),
      getAppUiState().isDarkMode ? '3D' : '24'
    )
  }

  private get tileRadius(): number {
    return this.iconSize * 9.5 / 32
  }

  build() {
    GpuVectorIcon({
      keyPrefix: `conv:${this.iconKey}:${this.runId}`,
      layers: this.layers,
      iconSize: this.iconSize,
      viewBoxSize: 32,
      iterations: 1,
      clipRoot: true,
      tileBackground: this.tileBackground,
      tileRadius: this.tileRadius
    })
  }
}
