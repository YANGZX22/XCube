import { SettingsIconKey } from '../config/SettingsIconConfig'
import {
  GpuLayerSpec,
  GpuOuterMotion,
  gpuPct,
  gpuSf,
  GpuVectorIcon,
  gpuVf
} from './GpuVectorMotion'

function pct32(coord16: number): string {
  return gpuPct(coord16 + 8, 32)
}

function buildModelPinLayer(id: string, media: Resource, index: number): GpuLayerSpec {
  const totalMs = 1760
  const baseMs = 1400
  const delayMs = index * 120
  const mt = (frac: number): number => Math.min(1, (delayMs + frac * baseMs) / totalMs)
  const frames = [gpuSf(0, 1)]
  if (delayMs > 0) {
    frames.push(gpuSf(mt(0), 1, Curve.Linear))
  }
  frames.push(
    gpuSf(mt(0.06), 1, Curve.Linear),
    gpuSf(mt(0.16), 0.2, Curve.EaseInOut),
    gpuSf(mt(0.34), 1, Curve.EaseInOut),
    gpuSf(1, 1, Curve.Linear)
  )
  return {
    id: id,
    media: media,
    opacity: { durMs: totalMs, frames: frames }
  }
}

function buildChatDotLayer(id: string, media: Resource, index: number): GpuLayerSpec {
  const totalMs = 1680
  const baseMs = 1400
  const delayMs = index * 140
  const ct = (frac: number): number => Math.min(1, (delayMs + frac * baseMs) / totalMs)
  const frames = [gpuVf(0, 0, 0)]
  if (delayMs > 0) {
    frames.push(gpuVf(ct(0), 0, 0, Curve.Linear))
  }
  frames.push(
    gpuVf(ct(0.10), 0, 0, Curve.Linear),
    gpuVf(ct(0.22), 0, -1.3, Curve.EaseInOut),
    gpuVf(ct(0.34), 0, 0, Curve.EaseInOut),
    gpuVf(1, 0, 0, Curve.Linear)
  )
  return {
    id: id,
    media: media,
    translate: { durMs: totalMs, frames: frames }
  }
}

function buildWaveLayer(id: string, media: Resource, delayMs: number): GpuLayerSpec {
  const totalMs = 1660
  const baseMs = 1500
  const wt = (frac: number): number => Math.min(1, (delayMs + frac * baseMs) / totalMs)
  const txFrames = [gpuVf(0, 0, 0)]
  const opFrames = [gpuSf(0, 1)]
  if (delayMs > 0) {
    txFrames.push(gpuVf(wt(0), 0, 0, Curve.Linear))
    opFrames.push(gpuSf(wt(0), 1, Curve.Linear))
  }
  txFrames.push(
    gpuVf(wt(0.06), 0, 0, Curve.Linear),
    gpuVf(wt(0.14), -1.4, 0, Curve.EaseOut),
    gpuVf(wt(0.36), 0.5, 0, Curve.EaseOut),
    gpuVf(wt(0.50), 0, 0, Curve.EaseOut),
    gpuVf(1, 0, 0, Curve.Linear)
  )
  opFrames.push(
    gpuSf(wt(0.06), 1, Curve.Linear),
    gpuSf(wt(0.14), 0, Curve.EaseOut),
    gpuSf(wt(0.36), 1, Curve.EaseOut),
    gpuSf(1, 1, Curve.Linear)
  )
  return {
    id: id,
    media: media,
    translate: { durMs: totalMs, frames: txFrames },
    opacity: { durMs: totalMs, frames: opFrames }
  }
}

function buildSettingsGpuLayers(key: SettingsIconKey): GpuLayerSpec[] {
  switch (key) {
    case SettingsIconKey.PROVIDERS:
      return [
        {
          id: 'plug',
          media: $r('app.media.set_gpu_providers_plug'),
          translate: {
            durMs: 1300,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.08, 0, 0, Curve.Linear),
              gpuVf(0.28, 0, -1.6, Curve.EaseInOut),
              gpuVf(0.40, 0, -1.0, Curve.EaseInOut),
              gpuVf(0.58, 0, -1.0, Curve.Linear),
              gpuVf(0.80, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'spark',
          media: $r('app.media.set_gpu_providers_spark'),
          cx: pct32(13),
          cy: pct32(3.4),
          scale: {
            durMs: 1300,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.24, 1, 1, Curve.Linear),
              gpuVf(0.34, 0.4, 0.4, Curve.EaseInOut),
              gpuVf(0.54, 1.3, 1.3, Curve.EaseInOut),
              gpuVf(0.74, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 1300,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.34, 0, Curve.Linear),
              gpuSf(0.54, 90, Curve.EaseInOut),
              gpuSf(1, 90, Curve.Linear)
            ]
          }
        }
      ]

    case SettingsIconKey.MODELS: {
      const totalMs = 1760
      const baseMs = 1400
      const st = (frac: number): number => Math.min(1, frac * baseMs / totalMs)
      return [
        {
          id: 'chip',
          media: $r('app.media.set_gpu_models_chip')
        },
        buildModelPinLayer('p0', $r('app.media.set_gpu_models_p0'), 0),
        buildModelPinLayer('p1', $r('app.media.set_gpu_models_p1'), 1),
        buildModelPinLayer('p2', $r('app.media.set_gpu_models_p2'), 2),
        buildModelPinLayer('p3', $r('app.media.set_gpu_models_p3'), 3),
        {
          id: 'spark',
          media: $r('app.media.set_gpu_models_spark'),
          cx: pct32(8),
          cy: pct32(8),
          scale: {
            durMs: totalMs,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(st(0.30), 1, 1, Curve.Linear),
              gpuVf(st(0.55), 1.3, 1.3, Curve.EaseInOut),
              gpuVf(st(0.80), 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          rotate: {
            durMs: totalMs,
            frames: [
              gpuSf(0, 0),
              gpuSf(st(0.30), 0, Curve.Linear),
              gpuSf(st(0.55), 90, Curve.EaseInOut),
              gpuSf(1, 90, Curve.Linear)
            ]
          }
        }
      ]
    }

    case SettingsIconKey.APPEARANCE:
      return [
        {
          id: 'rays',
          media: $r('app.media.set_gpu_appearance_rays'),
          cx: pct32(8),
          cy: pct32(8),
          scale: {
            durMs: 2000,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.08, 1, 1, Curve.Linear),
              gpuVf(0.28, 0.4, 0.4, Curve.EaseInOut),
              gpuVf(0.68, 0.4, 0.4, Curve.Linear),
              gpuVf(0.88, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 2000,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.08, 0, Curve.Linear),
              gpuSf(0.28, 45, Curve.EaseInOut),
              gpuSf(0.68, 45, Curve.Linear),
              gpuSf(0.88, 0, Curve.EaseInOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2000,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.08, 1, Curve.Linear),
              gpuSf(0.28, 0, Curve.EaseInOut),
              gpuSf(0.68, 0, Curve.Linear),
              gpuSf(0.88, 1, Curve.EaseInOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'sun',
          media: $r('app.media.set_gpu_appearance_sun'),
          cx: pct32(8),
          cy: pct32(8),
          scale: {
            durMs: 2000,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.14, 1, 1, Curve.Linear),
              gpuVf(0.36, 1.18, 1.18, Curve.EaseInOut),
              gpuVf(0.64, 1.18, 1.18, Curve.Linear),
              gpuVf(0.84, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'bite',
          media: $r('app.media.set_gpu_appearance_bite'),
          translate: {
            durMs: 2000,
            frames: [
              gpuVf(0, 3.4, -3.4),
              gpuVf(0.15, 3.4, -3.4, Curve.Linear),
              gpuVf(0.36, 0, 0, Curve.EaseInOut),
              gpuVf(0.64, 0, 0, Curve.Linear),
              gpuVf(0.84, 3.4, -3.4, Curve.EaseInOut),
              gpuVf(1, 3.4, -3.4, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2000,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.14, 0, Curve.Linear),
              gpuSf(0.15, 1, Curve.Linear),
              gpuSf(0.84, 1, Curve.Linear),
              gpuSf(0.85, 0, Curve.Linear),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        }
      ]

    case SettingsIconKey.TOOLS:
      return [
        {
          id: 'wrench',
          media: $r('app.media.set_gpu_tools_wrench'),
          cx: pct32(10.5),
          cy: pct32(5.5),
          rotate: {
            durMs: 1300,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.06, 0, Curve.Linear),
              gpuSf(0.22, -30, Curve.EaseInOut),
              gpuSf(0.38, 4, Curve.EaseInOut),
              gpuSf(0.54, -24, Curve.EaseInOut),
              gpuSf(0.70, 2, Curve.EaseInOut),
              gpuSf(0.84, 0, Curve.EaseInOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        }
      ]

    case SettingsIconKey.SYSTEM_PROMPT:
      return [
        {
          id: 'frame',
          media: $r('app.media.set_gpu_system_prompt_frame')
        },
        {
          id: 'ch',
          media: $r('app.media.set_gpu_system_prompt_ch'),
          translate: {
            durMs: 1600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.06, 0, 0, Curve.Linear),
              gpuVf(0.20, 1, 0, Curve.EaseInOut),
              gpuVf(0.34, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'ln',
          media: $r('app.media.set_gpu_system_prompt_ln'),
          clipWidth: {
            durMs: 1600,
            frames: [
              gpuSf(0, 32),
              gpuSf(0.16, 32, Curve.Linear),
              gpuSf(0.17, 15.8, Curve.Linear),
              gpuSf(0.22, 15.8, Curve.Linear),
              gpuSf(0.33, 17.5, Curve.EaseOut),
              gpuSf(0.43, 19.0, Curve.EaseOut),
              gpuSf(0.54, 21.0, Curve.EaseOut),
              gpuSf(1, 32, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 1600,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.10, 1, Curve.Linear),
              gpuSf(0.16, 0, Curve.Linear),
              gpuSf(0.17, 0, Curve.Linear),
              gpuSf(0.22, 1, Curve.Linear),
              gpuSf(0.62, 1, Curve.Linear),
              gpuSf(0.68, 0.2, Curve.Linear),
              gpuSf(0.74, 1, Curve.Linear),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case SettingsIconKey.CHAT: {
      const totalMs = 1680
      const baseMs = 1400
      const bt = (frac: number): number => Math.min(1, frac * baseMs / totalMs)
      return [
        {
          id: 'back',
          media: $r('app.media.set_gpu_chat_back'),
          translate: {
            durMs: totalMs,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(bt(0.08), 0, 0, Curve.Linear),
              gpuVf(bt(0.30), -0.5, -0.8, Curve.EaseInOut),
              gpuVf(bt(0.48), -0.5, -0.8, Curve.Linear),
              gpuVf(bt(0.70), 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'front',
          media: $r('app.media.set_gpu_chat_front')
        },
        buildChatDotLayer('d0', $r('app.media.set_gpu_chat_d0'), 0),
        buildChatDotLayer('d1', $r('app.media.set_gpu_chat_d1'), 1),
        buildChatDotLayer('d2', $r('app.media.set_gpu_chat_d2'), 2)
      ]
    }

    case SettingsIconKey.READ_ALOUD: {
      const totalMs = 1660
      const baseMs = 1500
      const st = (frac: number): number => Math.min(1, frac * baseMs / totalMs)
      return [
        {
          id: 'speaker',
          media: $r('app.media.set_gpu_read_aloud_speaker'),
          cx: pct32(1.8),
          cy: pct32(8),
          scale: {
            durMs: totalMs,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(st(0.06), 1, 1, Curve.Linear),
              gpuVf(st(0.16), 1.1, 1.1, Curve.EaseInOut),
              gpuVf(st(0.30), 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        buildWaveLayer('w1', $r('app.media.set_gpu_read_aloud_w1'), 0),
        buildWaveLayer('w2', $r('app.media.set_gpu_read_aloud_w2'), 160)
      ]
    }

    case SettingsIconKey.SMART_GRIP:
      return [
        {
          id: 'phone',
          media: $r('app.media.set_gpu_smart_grip_phone')
        },
        {
          id: 'zone',
          media: $r('app.media.set_gpu_smart_grip_zone'),
          cx: pct32(8),
          cy: pct32(8),
          scale: {
            durMs: 2000,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.10, 1, 1, Curve.Linear),
              gpuVf(0.34, -1, 1, Curve.EaseInOut),
              gpuVf(0.60, -1, 1, Curve.Linear),
              gpuVf(0.84, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case SettingsIconKey.LANGUAGES:
      return [
        {
          id: 'globe',
          media: $r('app.media.set_gpu_languages_globe')
        }
      ]

    case SettingsIconKey.NOTIFICATIONS: {
      const bellSwing: GpuOuterMotion = {
        cx: pct32(8),
        cy: pct32(1.8),
        rotate: {
          durMs: 1600,
          frames: [
            gpuSf(0, 0),
            gpuSf(0.04, 0, Curve.Linear),
            gpuSf(0.14, 16, Curve.EaseInOut),
            gpuSf(0.26, -13, Curve.EaseInOut),
            gpuSf(0.38, 9, Curve.EaseInOut),
            gpuSf(0.50, -5, Curve.EaseInOut),
            gpuSf(0.60, 0, Curve.EaseInOut),
            gpuSf(1, 0, Curve.Linear)
          ]
        }
      }
      return [
        {
          id: 'bell',
          media: $r('app.media.set_gpu_notifications_bell'),
          outer: bellSwing
        },
        {
          id: 'clapper',
          media: $r('app.media.set_gpu_notifications_clapper'),
          outer: bellSwing,
          translate: {
            durMs: 1600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.06, 0, 0, Curve.Linear),
              gpuVf(0.17, -1.2, 0, Curve.EaseInOut),
              gpuVf(0.29, 1.1, 0, Curve.EaseInOut),
              gpuVf(0.41, -0.7, 0, Curve.EaseInOut),
              gpuVf(0.53, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'dot',
          media: $r('app.media.set_gpu_notifications_dot'),
          cx: pct32(13.2),
          cy: pct32(3),
          scale: {
            durMs: 1600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.40, 0, 0, Curve.Linear),
              gpuVf(0.52, 1.25, 1.25, Curve.EaseOut),
              gpuVf(0.60, 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 1600,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.40, 0, Curve.Linear),
              gpuSf(0.52, 1, Curve.EaseOut),
              gpuSf(0.82, 1, Curve.Linear),
              gpuSf(0.96, 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        }
      ]
    }

    case SettingsIconKey.EXPORT:
      return [
        {
          id: 'tray',
          media: $r('app.media.set_gpu_export_tray'),
          cx: pct32(8),
          cy: pct32(14.2),
          scale: {
            durMs: 1400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.08, 1, 1, Curve.Linear),
              gpuVf(0.20, 1.05, 0.85, Curve.EaseInOut),
              gpuVf(0.34, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'arrow',
          media: $r('app.media.set_gpu_export_arrow'),
          translate: {
            durMs: 1400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.08, 0, 0, Curve.Linear),
              gpuVf(0.38, 0, -3.4, Curve.EaseInOut),
              gpuVf(0.39, 0, 3.4, Curve.Linear),
              gpuVf(0.76, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 1400,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.08, 1, Curve.Linear),
              gpuSf(0.38, 0, Curve.EaseInOut),
              gpuSf(0.39, 0, Curve.Linear),
              gpuSf(0.76, 1, Curve.EaseInOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case SettingsIconKey.IMPORT:
      return [
        {
          id: 'tray',
          media: $r('app.media.set_gpu_import_tray'),
          cx: pct32(8),
          cy: pct32(14.2),
          scale: {
            durMs: 1400,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.24, 1, 1, Curve.Linear),
              gpuVf(0.36, 1.05, 0.85, Curve.EaseInOut),
              gpuVf(0.50, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'arrow',
          media: $r('app.media.set_gpu_import_arrow'),
          translate: {
            durMs: 1400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.08, 0, 0, Curve.Linear),
              gpuVf(0.36, 0, 3.0, Curve.EaseInOut),
              gpuVf(0.37, 0, -3.4, Curve.Linear),
              gpuVf(0.76, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 1400,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.08, 1, Curve.Linear),
              gpuSf(0.36, 0, Curve.EaseInOut),
              gpuSf(0.37, 0, Curve.Linear),
              gpuSf(0.76, 1, Curve.EaseInOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case SettingsIconKey.WEBDAV: {
      const totalMs = 2100
      const baseMs = 1800
      const ut = (frac: number): number => Math.min(1, frac * baseMs / totalMs)
      const dt = (frac: number): number => Math.min(1, (300 + frac * baseMs) / totalMs)
      return [
        {
          id: 'cloud',
          media: $r('app.media.set_gpu_webdav_cloud'),
          translate: {
            durMs: totalMs,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(ut(0.20), 0, 0, Curve.Linear),
              gpuVf(ut(0.36), 0, -0.6, Curve.EaseInOut),
              gpuVf(ut(0.52), 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'up',
          media: $r('app.media.set_gpu_webdav_up'),
          translate: {
            durMs: totalMs,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(ut(0.06), 0, 0, Curve.Linear),
              gpuVf(ut(0.34), 0, -3, Curve.EaseInOut),
              gpuVf(ut(0.35), 0, 2, Curve.Linear),
              gpuVf(ut(0.66), 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: totalMs,
            frames: [
              gpuSf(0, 1),
              gpuSf(ut(0.06), 1, Curve.Linear),
              gpuSf(ut(0.34), 0, Curve.EaseInOut),
              gpuSf(ut(0.35), 0, Curve.Linear),
              gpuSf(ut(0.66), 1, Curve.EaseInOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'dn',
          media: $r('app.media.set_gpu_webdav_dn'),
          translate: {
            durMs: totalMs,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(dt(0.06), 0, 0, Curve.Linear),
              gpuVf(dt(0.34), 0, 2, Curve.EaseInOut),
              gpuVf(dt(0.35), 0, -3, Curve.Linear),
              gpuVf(dt(0.66), 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: totalMs,
            frames: [
              gpuSf(0, 1),
              gpuSf(dt(0.06), 1, Curve.Linear),
              gpuSf(dt(0.34), 0, Curve.EaseInOut),
              gpuSf(dt(0.35), 0, Curve.Linear),
              gpuSf(dt(0.66), 1, Curve.EaseInOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        }
      ]
    }

    case SettingsIconKey.USAGE:
      return [
        {
          id: 'gauge',
          media: $r('app.media.set_gpu_usage_gauge')
        },
        {
          id: 'needle',
          media: $r('app.media.set_gpu_usage_needle'),
          cx: pct32(8),
          cy: pct32(9.6),
          rotate: {
            durMs: 1800,
            frames: [
              gpuSf(0, -50),
              gpuSf(0.06, -50, Curve.Linear),
              gpuSf(0.32, 68, Curve.EaseInOut),
              gpuSf(0.42, 44, Curve.EaseInOut),
              gpuSf(0.52, 58, Curve.EaseInOut),
              gpuSf(0.62, 50, Curve.EaseInOut),
              gpuSf(0.86, -50, Curve.EaseInOut),
              gpuSf(1, -50, Curve.Linear)
            ]
          }
        }
      ]

    case SettingsIconKey.ABOUT:
    default:
      return [
        {
          id: 'ring',
          media: $r('app.media.set_gpu_about_ring')
        },
        {
          id: 'stem',
          media: $r('app.media.set_gpu_about_stem'),
          cx: pct32(8),
          cy: pct32(11.6),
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
          media: $r('app.media.set_gpu_about_dot'),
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

const LANGUAGES_GLOBE_FRAMES: Resource[] = [
  $r('app.media.set_gpu_languages_f0'),
  $r('app.media.set_gpu_languages_f1'),
  $r('app.media.set_gpu_languages_f2'),
  $r('app.media.set_gpu_languages_f3'),
  $r('app.media.set_gpu_languages_f4'),
  $r('app.media.set_gpu_languages_f5'),
  $r('app.media.set_gpu_languages_f6'),
  $r('app.media.set_gpu_languages_f7'),
  $r('app.media.set_gpu_languages_f8'),
  $r('app.media.set_gpu_languages_f9'),
  $r('app.media.set_gpu_languages_f10'),
  $r('app.media.set_gpu_languages_f11'),
  $r('app.media.set_gpu_languages_f12'),
  $r('app.media.set_gpu_languages_f13'),
  $r('app.media.set_gpu_languages_f14'),
  $r('app.media.set_gpu_languages_f15'),
  $r('app.media.set_gpu_languages_f16'),
  $r('app.media.set_gpu_languages_f17')
]

@ComponentV2
struct SettingsLanguagesGlobeAnimated {
  @Require @Param runId: number
  @Param iconSize: number = 36
  @Local private frameIndex: number = 0
  private stepTimer: number = -1

  aboutToAppear(): void {
    this.startTurn()
  }

  aboutToDisappear(): void {
    this.clearStepTimer()
  }

  @Monitor('runId')
  onRunIdChanged(): void {
    this.startTurn()
  }

  private clearStepTimer(): void {
    if (this.stepTimer !== -1) {
      clearInterval(this.stepTimer)
      this.stepTimer = -1
    }
  }

  private startTurn(): void {
    this.clearStepTimer()
    this.frameIndex = 0
    this.stepTimer = setInterval((): void => {
      if (this.frameIndex + 1 >= LANGUAGES_GLOBE_FRAMES.length) {
        this.frameIndex = 0
        this.clearStepTimer()
      } else {
        this.frameIndex += 1
      }
    }, 65)
  }

  build() {
    Stack() {
      Image($r('app.media.set_gpu_languages_globe'))
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Contain)
        .syncLoad(true)
        .draggable(false)
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')

      Image(LANGUAGES_GLOBE_FRAMES[this.frameIndex])
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Contain)
        .syncLoad(true)
        .draggable(false)
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')
    }
    .width(this.iconSize)
    .height(this.iconSize)
    .clip(true)
    .flexShrink(0)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }
}

@ComponentV2
export struct SettingsIconGpuAnimated {
  @Require @Param iconKey: SettingsIconKey
  @Require @Param runId: number
  @Param iconSize: number = 36

  @Computed
  private get layers(): GpuLayerSpec[] {
    return buildSettingsGpuLayers(this.iconKey)
  }

  build() {
    if (this.iconKey === SettingsIconKey.LANGUAGES) {
      SettingsLanguagesGlobeAnimated({
        runId: this.runId,
        iconSize: this.iconSize
      })
    } else {
      GpuVectorIcon({
        keyPrefix: `set:${this.iconKey}:${this.runId}`,
        layers: this.layers,
        iconSize: this.iconSize,
        viewBoxSize: 32,
        iterations: 1,
        clipRoot: true,
        tileBackground: Color.Transparent,
        tileRadius: 0
      })
    }
  }
}
