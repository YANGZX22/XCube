import { NavIconKey } from '../config/NavIconConfig'
import {
  GpuLayerSpec,
  GpuOuterMotion,
  gpuPct,
  gpuSf,
  GpuVectorIcon,
  gpuVf
} from './GpuVectorMotion'

function pct20(coord16: number): string {
  return gpuPct(coord16 + 2, 20)
}

function buildEmbeddingPointLayer(
  id: string,
  media: Resource,
  px: number,
  py: number,
  index: number
): GpuLayerSpec {
  const dx = 4 - px
  const dy = 12 - py
  const tWait = (10 + index * 8) / 100
  const tShow = (14 + index * 8) / 100
  const tPeak = (44 + index * 10) / 100
  const tDone = (56 + index * 10) / 100
  return {
    id: id,
    media: media,
    cx: pct20(px),
    cy: pct20(py),
    opacity: {
      durMs: 1500,
      frames: [
        gpuSf(0, 1),
        gpuSf(0.06, 0, Curve.EaseOut),
        gpuSf(tWait, 0, Curve.Linear),
        gpuSf(tShow, 1, Curve.EaseOut),
        gpuSf(1, 1, Curve.Linear)
      ]
    },
    translate: {
      durMs: 1500,
      frames: [
        gpuVf(0, 0, 0),
        gpuVf(0.06, 0, 0, Curve.Linear),
        gpuVf(0.07, dx, dy, Curve.Linear),
        gpuVf(tShow, dx, dy, Curve.Linear),
        gpuVf(tPeak, 0, 0, Curve.EaseOut),
        gpuVf(1, 0, 0, Curve.Linear)
      ]
    },
    scale: {
      durMs: 1500,
      frames: [
        gpuVf(0, 1, 1),
        gpuVf(0.06, 1, 1, Curve.Linear),
        gpuVf(0.07, 0.3, 0.3, Curve.Linear),
        gpuVf(tShow, 0.5, 0.5, Curve.EaseOut),
        gpuVf(tPeak, 1.35, 1.35, Curve.EaseOut),
        gpuVf(tDone, 1, 1, Curve.EaseInOut),
        gpuVf(1, 1, 1, Curve.Linear)
      ]
    }
  }
}

function buildNavGpuLayers(key: NavIconKey, active: boolean, busy: boolean, white: boolean = false): GpuLayerSpec[] {
  switch (key) {
    case NavIconKey.ASSISTANTS: {
      const botNod: GpuOuterMotion = {
        cx: pct20(8),
        cy: pct20(14.4),
        rotate: {
          durMs: 1600,
          frames: [
            gpuSf(0, 0),
            gpuSf(0.58, 0, Curve.Linear),
            gpuSf(0.68, -7, Curve.EaseInOut),
            gpuSf(0.80, 4, Curve.EaseInOut),
            gpuSf(0.90, 0, Curve.EaseInOut),
            gpuSf(1, 0, Curve.Linear)
          ]
        }
      }
      return [
        {
          id: 'body',
          media: active ? $r('app.media.nv_gpu_assistants_body_active') : $r('app.media.nv_gpu_assistants_body'),
          outer: botNod
        },
        {
          id: 'ant',
          media: active ? $r('app.media.nv_gpu_assistants_ant_active') : $r('app.media.nv_gpu_assistants_ant'),
          cx: pct20(8),
          cy: pct20(2),
          outer: botNod,
          scale: {
            durMs: 1600,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.62, 1, 1, Curve.Linear),
              gpuVf(0.70, 1.5, 1.5, Curve.EaseOut),
              gpuVf(0.78, 1.3, 1.3, Curve.EaseOut),
              gpuVf(0.86, 1.4, 1.4, Curve.EaseOut),
              gpuVf(0.94, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 1600,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.62, 1, Curve.Linear),
              gpuSf(0.70, 0.4, Curve.EaseOut),
              gpuSf(0.78, 1, Curve.EaseOut),
              gpuSf(0.86, 0.5, Curve.EaseOut),
              gpuSf(0.94, 1, Curve.EaseOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'eyes',
          media: active ? $r('app.media.nv_gpu_assistants_eyes_active') : $r('app.media.nv_gpu_assistants_eyes'),
          cx: pct20(8),
          cy: pct20(9.7),
          outer: botNod,
          translate: {
            durMs: 1600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.14, -1.4, 0, Curve.EaseInOut),
              gpuVf(0.28, -1.4, 0, Curve.Linear),
              gpuVf(0.40, 1.4, 0, Curve.EaseInOut),
              gpuVf(0.52, 1.4, 0, Curve.Linear),
              gpuVf(0.62, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          scale: {
            durMs: 1600,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.64, 1, 1, Curve.Linear),
              gpuVf(0.70, 1, 0.12, Curve.EaseInOut),
              gpuVf(0.76, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]
    }

    case NavIconKey.CHATS:
      return [
        {
          id: 'bubble',
          media: active ? $r('app.media.nv_gpu_chats_bubble_active') : $r('app.media.nv_gpu_chats_bubble'),
          cx: pct20(4),
          cy: pct20(14.4),
          scale: {
            durMs: 1300,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.14, 0.8, 0.8, Curve.EaseOut),
              gpuVf(0.32, 1.08, 1.08, Curve.EaseOut),
              gpuVf(0.46, 0.97, 0.97, Curve.EaseOut),
              gpuVf(0.56, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 't1',
          media: active ? $r('app.media.nv_gpu_chats_t1_active') : $r('app.media.nv_gpu_chats_t1'),
          clipWidth: {
            durMs: 1300,
            frames: [
              gpuSf(0, 20),
              gpuSf(0.02, 5.8, Curve.Linear),
              gpuSf(0.30, 5.8, Curve.Linear),
              gpuSf(0.60, 14.6, Curve.EaseOut),
              gpuSf(1, 20, Curve.Linear)
            ]
          }
        },
        {
          id: 't2',
          media: active ? $r('app.media.nv_gpu_chats_t2_active') : $r('app.media.nv_gpu_chats_t2'),
          clipWidth: {
            durMs: 1300,
            frames: [
              gpuSf(0, 20),
              gpuSf(0.02, 5.8, Curve.Linear),
              gpuSf(0.52, 5.8, Curve.Linear),
              gpuSf(0.80, 11.8, Curve.EaseOut),
              gpuSf(1, 20, Curve.Linear)
            ]
          }
        }
      ]

    case NavIconKey.KNOWLEDGE: {
      const bookBounce: GpuOuterMotion = {
        cx: pct20(8),
        cy: pct20(13.6),
        scale: {
          durMs: 1600,
          frames: [
            gpuVf(0, 1, 1),
            gpuVf(0.10, 1.06, 0.94, Curve.EaseOut),
            gpuVf(0.22, 0.98, 1.02, Curve.EaseOut),
            gpuVf(0.32, 1, 1, Curve.EaseOut),
            gpuVf(1, 1, 1, Curve.Linear)
          ]
        }
      }
      const pageMedia = active ? $r('app.media.nv_gpu_knowledge_page_active') : $r('app.media.nv_gpu_knowledge_page')
      return [
        {
          id: 'book',
          media: active ? $r('app.media.nv_gpu_knowledge_book_active') : $r('app.media.nv_gpu_knowledge_book'),
          outer: bookBounce
        },
        {
          id: 'pg',
          media: pageMedia,
          cx: pct20(8),
          cy: pct20(8),
          outer: bookBounce,
          opacity: {
            durMs: 1600,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.12, 0, Curve.Linear),
              gpuSf(0.18, 1, Curve.EaseOut),
              gpuSf(0.54, 1, Curve.Linear),
              gpuSf(0.62, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          },
          scale: {
            durMs: 1600,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.18, 1, 1, Curve.Linear),
              gpuVf(0.36, 0, 1, Curve.EaseInOut),
              gpuVf(0.54, -1, 1, Curve.EaseInOut),
              gpuVf(1, -1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'ph',
          media: pageMedia,
          cx: pct20(8),
          cy: pct20(8),
          outer: bookBounce,
          opacity: {
            durMs: 1600,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.38, 0, Curve.Linear),
              gpuSf(0.44, 1, Curve.EaseOut),
              gpuSf(0.80, 1, Curve.Linear),
              gpuSf(0.88, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          },
          scale: {
            durMs: 1600,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.44, 1, 1, Curve.Linear),
              gpuVf(0.62, 0, 1, Curve.EaseInOut),
              gpuVf(0.80, -1, 1, Curve.EaseInOut),
              gpuVf(1, -1, 1, Curve.Linear)
            ]
          }
        }
      ]
    }

    case NavIconKey.SETTINGS:
      return [
        {
          id: 'gear',
          media: active ? $r('app.media.nv_gpu_settings_gear_active') : $r('app.media.nv_gpu_settings_gear'),
          cx: pct20(8),
          cy: pct20(8),
          rotate: busy
            ? {
                durMs: 1100,
                frames: [gpuSf(0, 0), gpuSf(1, 90, Curve.Linear)]
              }
            : {
                durMs: 1100,
                frames: [
                  gpuSf(0, 0),
                  gpuSf(0.14, -10, Curve.EaseInOut),
                  gpuSf(0.74, 100, Curve.EaseInOut),
                  gpuSf(1, 90, Curve.EaseInOut)
                ]
              }
        }
      ]

    case NavIconKey.BALANCE:
      return [
        {
          id: 'coin',
          media: active ? $r('app.media.nv_gpu_balance_coin_active') : $r('app.media.nv_gpu_balance_coin'),
          cx: pct20(8),
          cy: pct20(3.2),
          opacity: {
            durMs: 1600,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.14, 1, Curve.EaseOut),
              gpuSf(0.74, 1, Curve.Linear),
              gpuSf(0.88, 0, Curve.EaseIn),
              gpuSf(1, 0, Curve.Linear)
            ]
          },
          translate: {
            durMs: 1600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.14, 0, -0.8, Curve.EaseOut),
              gpuVf(0.22, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          scale: {
            durMs: 1600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.14, 1.05, 1.05, Curve.EaseOut),
              gpuVf(0.22, 1, 1, Curve.EaseInOut),
              gpuVf(0.36, -1, 1, Curve.EaseInOut),
              gpuVf(0.50, 1, 1, Curve.EaseInOut),
              gpuVf(0.64, -1, 1, Curve.EaseInOut),
              gpuVf(0.74, 1, 1, Curve.EaseInOut),
              gpuVf(0.88, 0, 0, Curve.EaseIn),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'wallet',
          media: active ? $r('app.media.nv_gpu_balance_wallet_active') : $r('app.media.nv_gpu_balance_wallet'),
          cx: pct20(8),
          cy: pct20(13.5),
          scale: {
            durMs: 1600,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.84, 1, 1, Curve.Linear),
              gpuVf(0.90, 1.04, 0.93, Curve.EaseOut),
              gpuVf(0.96, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case NavIconKey.SEARCH: {
      if (busy) {
        return [
          {
            id: 'glass_busy',
            media: active ? $r('app.media.nv_gpu_search_glass_active') : $r('app.media.nv_gpu_search_glass'),
            translate: {
              durMs: 1000,
              frames: [
                gpuVf(0, 0.9, 0),
                gpuVf(0.25, 0, 0.9, Curve.Linear),
                gpuVf(0.50, -0.9, 0, Curve.Linear),
                gpuVf(0.75, 0, -0.9, Curve.Linear),
                gpuVf(1, 0.9, 0, Curve.Linear)
              ]
            }
          }
        ]
      }
      const glassSweep: GpuOuterMotion = {
        cx: pct20(6.6),
        cy: pct20(6.6),
        translate: {
          durMs: 1300,
          frames: [
            gpuVf(0, 0, 0),
            gpuVf(0.22, -1.6, 0, Curve.EaseInOut),
            gpuVf(0.52, 1.4, 0, Curve.EaseInOut),
            gpuVf(0.72, -0.3, 0, Curve.EaseInOut),
            gpuVf(0.84, 0, 0, Curve.EaseInOut),
            gpuVf(1, 0, 0, Curve.Linear)
          ]
        },
        rotate: {
          durMs: 1300,
          frames: [
            gpuSf(0, 0),
            gpuSf(0.22, -8, Curve.EaseInOut),
            gpuSf(0.52, 6, Curve.EaseInOut),
            gpuSf(0.72, 0, Curve.EaseInOut),
            gpuSf(1, 0, Curve.Linear)
          ]
        }
      }
      return [
        {
          id: 'glass',
          media: active ? $r('app.media.nv_gpu_search_glass_active') : $r('app.media.nv_gpu_search_glass'),
          outer: glassSweep
        },
        {
          id: 'glint',
          media: active ? $r('app.media.nv_gpu_search_glint_active') : $r('app.media.nv_gpu_search_glint'),
          outer: glassSweep,
          opacity: {
            durMs: 1300,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.66, 0, Curve.Linear),
              gpuSf(0.74, 1, Curve.EaseOut),
              gpuSf(0.92, 1, Curve.Linear),
              gpuSf(1, 0, Curve.EaseOut)
            ]
          },
          translate: {
            durMs: 1300,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.74, 0, 0, Curve.Linear),
              gpuVf(0.92, 1.6, -0.6, Curve.EaseOut),
              gpuVf(1, 2.0, -0.8, Curve.EaseOut)
            ]
          }
        }
      ]
    }

    case NavIconKey.EMBEDDING:
      return [
        {
          id: 'axes',
          media: active ? $r('app.media.nv_gpu_embedding_axes_active') : $r('app.media.nv_gpu_embedding_axes')
        },
        buildEmbeddingPointLayer(
          'p0',
          active ? $r('app.media.nv_gpu_embedding_p0_active') : $r('app.media.nv_gpu_embedding_p0'),
          8.4, 4.6, 0
        ),
        buildEmbeddingPointLayer(
          'p1',
          active ? $r('app.media.nv_gpu_embedding_p1_active') : $r('app.media.nv_gpu_embedding_p1'),
          12.2, 6.6, 1
        ),
        buildEmbeddingPointLayer(
          'p2',
          active ? $r('app.media.nv_gpu_embedding_p2_active') : $r('app.media.nv_gpu_embedding_p2'),
          9.2, 9.2, 2
        )
      ]

    case NavIconKey.RERANK:
      return [
        {
          id: 'r1',
          media: active ? $r('app.media.nv_gpu_rerank_r1_active') : $r('app.media.nv_gpu_rerank_r1'),
          translate: {
            durMs: 1600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.12, 0, 0, Curve.Linear),
              gpuVf(0.28, 0, 9.2, Curve.EaseInOut),
              gpuVf(0.48, 0, 9.2, Curve.Linear),
              gpuVf(0.72, 0, -0.7, Curve.EaseInOut),
              gpuVf(0.80, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 1600,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.12, 1, Curve.Linear),
              gpuSf(0.20, 0.5, Curve.EaseInOut),
              gpuSf(0.28, 1, Curve.EaseInOut),
              gpuSf(0.48, 1, Curve.Linear),
              gpuSf(0.60, 0.5, Curve.EaseInOut),
              gpuSf(0.72, 1, Curve.EaseInOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'r2',
          media: active ? $r('app.media.nv_gpu_rerank_r2_active') : $r('app.media.nv_gpu_rerank_r2'),
          translate: {
            durMs: 1600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.08, 0, 0, Curve.Linear),
              gpuVf(0.18, 1.4, 0, Curve.EaseInOut),
              gpuVf(0.28, 0, 0, Curve.EaseInOut),
              gpuVf(0.44, 0, 0, Curve.Linear),
              gpuVf(0.56, 1.4, 0, Curve.EaseInOut),
              gpuVf(0.68, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'r3',
          media: active ? $r('app.media.nv_gpu_rerank_r3_active') : $r('app.media.nv_gpu_rerank_r3'),
          translate: {
            durMs: 1600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.04, 0, 0, Curve.Linear),
              gpuVf(0.20, 0, -9.2, Curve.EaseInOut),
              gpuVf(0.40, 0, -9.2, Curve.Linear),
              gpuVf(0.62, 0, 0.5, Curve.EaseInOut),
              gpuVf(0.72, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 1600,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.04, 1, Curve.Linear),
              gpuSf(0.12, 0.5, Curve.EaseInOut),
              gpuSf(0.20, 1, Curve.EaseInOut),
              gpuSf(0.40, 1, Curve.Linear),
              gpuSf(0.50, 0.5, Curve.EaseInOut),
              gpuSf(0.62, 1, Curve.EaseInOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'arrow',
          media: active ? $r('app.media.nv_gpu_rerank_arrow_active') : $r('app.media.nv_gpu_rerank_arrow'),
          translate: {
            durMs: 1600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.44, 0, 0, Curve.Linear),
              gpuVf(0.60, 0, -1.4, Curve.EaseInOut),
              gpuVf(0.74, 0, 0.3, Curve.EaseInOut),
              gpuVf(0.84, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        }
      ]

    case NavIconKey.ARCHIVE:
      return [
        {
          id: 'sheet',
          media: active ? $r('app.media.nv_gpu_archive_sheet_active') : $r('app.media.nv_gpu_archive_sheet'),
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
          media: active ? $r('app.media.nv_gpu_archive_box_active') : $r('app.media.nv_gpu_archive_box'),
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
          media: active ? $r('app.media.nv_gpu_archive_arrow_active') : $r('app.media.nv_gpu_archive_arrow'),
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
          media: active ? $r('app.media.nv_gpu_archive_lid_active') : $r('app.media.nv_gpu_archive_lid'),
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

    case NavIconKey.REFRESH:
      if (busy) {
        return [
          {
            id: 'leaf_spin',
            media: active ? $r('app.media.nv_gpu_refresh_leaf_active') : $r('app.media.nv_gpu_refresh_leaf'),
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
          media: active ? $r('app.media.nv_gpu_refresh_leaf_active') : $r('app.media.nv_gpu_refresh_leaf'),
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
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case NavIconKey.ADD: {
      const plusMedia: Resource = white
        ? $r('app.media.nv_gpu_add_plus_white')
        : (active ? $r('app.media.nv_gpu_add_plus_active') : $r('app.media.nv_gpu_add_plus'))
      if (busy) {
        return [
          {
            id: 'plus_busy',
            media: plusMedia,
            cx: pct20(8),
            cy: pct20(8),
            rotate: {
              durMs: 800,
              frames: [
                gpuSf(0, 0),
                gpuSf(0.10, 0, Curve.Linear),
                gpuSf(0.80, 90, Curve.EaseInOut),
                gpuSf(1, 90, Curve.Linear)
              ]
            }
          }
        ]
      }
      const sparkDirs: Array<[number, number]> = [[-1, -1], [1, -1], [1, 1], [-1, 1]]
      const sparkMedias: Resource[] = white
        ? [
          $r('app.media.nv_gpu_add_s0_white'),
          $r('app.media.nv_gpu_add_s1_white'),
          $r('app.media.nv_gpu_add_s2_white'),
          $r('app.media.nv_gpu_add_s3_white')
        ]
        : (active
          ? [
            $r('app.media.nv_gpu_add_s0_active'),
            $r('app.media.nv_gpu_add_s1_active'),
            $r('app.media.nv_gpu_add_s2_active'),
            $r('app.media.nv_gpu_add_s3_active')
          ]
          : [
            $r('app.media.nv_gpu_add_s0'),
            $r('app.media.nv_gpu_add_s1'),
            $r('app.media.nv_gpu_add_s2'),
            $r('app.media.nv_gpu_add_s3')
          ])
      const layers: GpuLayerSpec[] = []
      for (let i = 0; i < sparkDirs.length; i++) {
        const dx = sparkDirs[i][0]
        const dy = sparkDirs[i][1]
        layers.push({
          id: `s${i}`,
          media: sparkMedias[i],
          cx: pct20(8 + dx * 5),
          cy: pct20(8 + dy * 5),
          opacity: {
            durMs: 1000,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.30, 0, Curve.Linear),
              gpuSf(0.40, 1, Curve.EaseOut),
              gpuSf(0.72, 1, Curve.Linear),
              gpuSf(0.88, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          },
          scale: {
            durMs: 1000,
            frames: [
              gpuVf(0, 0.4, 0.4),
              gpuVf(0.30, 0.4, 0.4, Curve.Linear),
              gpuVf(0.40, 1, 1, Curve.EaseOut),
              gpuVf(0.72, 1, 1, Curve.Linear),
              gpuVf(0.88, 0.4, 0.4, Curve.EaseOut),
              gpuVf(1, 0.4, 0.4, Curve.Linear)
            ]
          },
          translate: {
            durMs: 1000,
            frames: [
              gpuVf(0, -dx * 4, -dy * 4),
              gpuVf(0.30, -dx * 4, -dy * 4, Curve.Linear),
              gpuVf(0.72, dx * 0.6, dy * 0.6, Curve.EaseOut),
              gpuVf(0.88, dx * 1.2, dy * 1.2, Curve.EaseOut),
              gpuVf(1, dx * 1.2, dy * 1.2, Curve.Linear)
            ]
          }
        })
      }
      layers.push({
        id: 'plus',
        media: plusMedia,
        cx: pct20(8),
        cy: pct20(8),
        scale: {
          durMs: 1000,
          frames: [
            gpuVf(0, 1, 1),
            gpuVf(0.24, 0.72, 0.72, Curve.EaseInOut),
            gpuVf(0.46, 1.16, 1.16, Curve.EaseInOut),
            gpuVf(0.64, 0.96, 0.96, Curve.EaseInOut),
            gpuVf(0.80, 1, 1, Curve.EaseInOut),
            gpuVf(1, 1, 1, Curve.Linear)
          ]
        },
        rotate: {
          durMs: 1000,
          frames: [
            gpuSf(0, 0),
            gpuSf(0.24, 0, Curve.Linear),
            gpuSf(0.46, 90, Curve.EaseInOut),
            gpuSf(1, 90, Curve.Linear)
          ]
        }
      })
      return layers
    }

    case NavIconKey.INFO:
    default:
      return [
        {
          id: 'ring',
          media: active ? $r('app.media.nv_gpu_info_ring_active') : $r('app.media.nv_gpu_info_ring')
        },
        {
          id: 'stem',
          media: active ? $r('app.media.nv_gpu_info_stem_active') : $r('app.media.nv_gpu_info_stem'),
          cx: pct20(8),
          cy: pct20(11.6),
          scale: {
            durMs: 1200,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.36, 1, 1, Curve.Linear),
              gpuVf(0.44, 1, 0.8, Curve.EaseInOut),
              gpuVf(0.56, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'dot',
          media: active ? $r('app.media.nv_gpu_info_dot_active') : $r('app.media.nv_gpu_info_dot'),
          translate: {
            durMs: 1200,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.08, 0, 0, Curve.Linear),
              gpuVf(0.26, 0, -2.4, Curve.EaseInOut),
              gpuVf(0.42, 0, 0, Curve.EaseInOut),
              gpuVf(0.52, 0, -0.7, Curve.EaseInOut),
              gpuVf(0.62, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        }
      ]
  }
}

@ComponentV2
export struct NavIconGpuAnimated {
  @Require @Param iconKey: NavIconKey
  @Require @Param runId: number
  @Param iconSize: number = 22
  @Param active: boolean = false
  @Param busy: boolean = false
  @Param white: boolean = false

  @Computed
  private get layers(): GpuLayerSpec[] {
    return buildNavGpuLayers(this.iconKey, this.active, this.busy, this.white)
  }

  build() {
    GpuVectorIcon({
      keyPrefix: `nv:${this.iconKey}:${this.white ? 'w' : (this.active ? 'a' : 'n')}:${this.busy ? 'b' : 'o'}:${this.runId}`,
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
