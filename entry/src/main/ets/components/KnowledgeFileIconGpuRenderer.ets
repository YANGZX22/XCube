import { KnowledgeFileIconKind } from '../config/KnowledgeFileIconConfig'
import {
  GpuLayerSpec,
  GpuOuterMotion,
  gpuPct,
  gpuSf,
  GpuVectorIcon,
  GpuVecTrack,
  gpuVf
} from './GpuVectorMotion'

const GLYPH_SCALE: number = 1.12
const GLYPH_ORIGIN_X: number = 16
const GLYPH_ORIGIN_Y: number = 12.4

function gxPct(gx: number): string {
  return gpuPct(GLYPH_ORIGIN_X + gx * GLYPH_SCALE, 32)
}

function gyPct(gy: number): string {
  return gpuPct(GLYPH_ORIGIN_Y + gy * GLYPH_SCALE, 32)
}

function gs(delta: number): number {
  return delta * GLYPH_SCALE
}

function buildDocxLineTrack(midGlyph: number, endGlyph: number): GpuVecTrack {
  const mid = gs(midGlyph)
  const end = gs(endGlyph)
  return {
    durMs: 2400,
    frames: [
      gpuVf(0, 0, 0),
      gpuVf(0.12, 0, 0, Curve.Linear),
      gpuVf(0.24, mid, 0, Curve.EaseInOut),
      gpuVf(0.40, mid, 0, Curve.Linear),
      gpuVf(0.52, end, 0, Curve.EaseInOut),
      gpuVf(0.68, end, 0, Curve.Linear),
      gpuVf(0.82, 0, 0, Curve.EaseInOut),
      gpuVf(1, 0, 0, Curve.Linear)
    ]
  }
}

function buildPptxBarLayer(
  id: string,
  media: Resource,
  barX: number,
  delayMs: number
): GpuLayerSpec {
  const totalMs = 2340
  const baseMs = 2200
  const mapT = (frac: number): number => Math.min(1, (delayMs + frac * baseMs) / totalMs)
  const scaleFrames = [gpuVf(0, 1, 1)]
  const opFrames = [gpuSf(0, 1)]
  if (delayMs > 0) {
    scaleFrames.push(gpuVf(mapT(0), 1, 1, Curve.Linear))
    opFrames.push(gpuSf(mapT(0), 1, Curve.Linear))
  }
  scaleFrames.push(
    gpuVf(mapT(0.06), 1, 1, Curve.Linear),
    gpuVf(mapT(0.12), 1, 1, Curve.Linear),
    gpuVf(mapT(0.13), 1, 0, Curve.Linear),
    gpuVf(mapT(0.30), 1, 0, Curve.Linear),
    gpuVf(mapT(0.44), 1, 1.15, Curve.EaseOut),
    gpuVf(mapT(0.52), 1, 1, Curve.EaseOut),
    gpuVf(1, 1, 1, Curve.Linear)
  )
  opFrames.push(
    gpuSf(mapT(0.06), 1, Curve.Linear),
    gpuSf(mapT(0.12), 0, Curve.EaseOut),
    gpuSf(mapT(0.13), 0, Curve.Linear),
    gpuSf(mapT(0.30), 1, Curve.EaseOut),
    gpuSf(1, 1, Curve.Linear)
  )
  return {
    id: id,
    media: media,
    cx: gxPct(barX),
    cy: gyPct(1.1),
    scale: { durMs: totalMs, frames: scaleFrames },
    opacity: { durMs: totalMs, frames: opFrames }
  }
}

function buildMdDashLayer(id: string, media: Resource, delayMs: number): GpuLayerSpec {
  const totalMs = 2680
  const baseMs = 2600
  const mapT = (frac: number): number => Math.min(1, (delayMs + frac * baseMs) / totalMs)
  const frames = [gpuSf(0, 1)]
  if (delayMs > 0) {
    frames.push(gpuSf(mapT(0), 1, Curve.Linear))
  }
  frames.push(
    gpuSf(mapT(0.20), 1, Curve.Linear),
    gpuSf(mapT(0.30), 0, Curve.EaseInOut),
    gpuSf(mapT(0.64), 0, Curve.Linear),
    gpuSf(mapT(0.74), 1, Curve.EaseInOut),
    gpuSf(1, 1, Curve.Linear)
  )
  return {
    id: id,
    media: media,
    opacity: { durMs: totalMs, frames: frames }
  }
}

function buildMdBulletLayer(id: string, media: Resource, cyGlyph: number, delayMs: number): GpuLayerSpec {
  const totalMs = 2680
  const baseMs = 2600
  const mapT = (frac: number): number => Math.min(1, (delayMs + frac * baseMs) / totalMs)
  const opFrames = [gpuSf(0, 0)]
  const scaleFrames = [gpuVf(0, 0.3, 0.3)]
  if (delayMs > 0) {
    opFrames.push(gpuSf(mapT(0), 0, Curve.Linear))
    scaleFrames.push(gpuVf(mapT(0), 0.3, 0.3, Curve.Linear))
  }
  opFrames.push(
    gpuSf(mapT(0.20), 0, Curve.Linear),
    gpuSf(mapT(0.32), 1, Curve.EaseInOut),
    gpuSf(mapT(0.64), 1, Curve.Linear),
    gpuSf(mapT(0.74), 0, Curve.EaseInOut),
    gpuSf(1, 0, Curve.Linear)
  )
  scaleFrames.push(
    gpuVf(mapT(0.20), 0.3, 0.3, Curve.Linear),
    gpuVf(mapT(0.32), 1, 1, Curve.EaseInOut),
    gpuVf(mapT(0.64), 1, 1, Curve.Linear),
    gpuVf(mapT(0.74), 0.3, 0.3, Curve.EaseInOut),
    gpuVf(1, 0.3, 0.3, Curve.Linear)
  )
  return {
    id: id,
    media: media,
    cx: gxPct(-4.8),
    cy: gyPct(cyGlyph),
    opacity: { durMs: totalMs, frames: opFrames },
    scale: { durMs: totalMs, frames: scaleFrames }
  }
}

function buildBmpRowLayer(rowIndex: number, media: Resource): GpuLayerSpec {
  const totalMs = 2790
  const baseMs = 2400
  const delayMs = (3 - rowIndex) * 130
  const mapT = (frac: number): number => Math.min(1, (delayMs + frac * baseMs) / totalMs)
  const cyGlyph = -3.6 + rowIndex * 2.4
  const frames = [gpuVf(0, 1, 1)]
  if (delayMs > 0) {
    frames.push(gpuVf(mapT(0), 1, 1, Curve.Linear))
  }
  frames.push(
    gpuVf(mapT(0.04), 1, 1, Curve.Linear),
    gpuVf(mapT(0.12), 0.15, 0, Curve.EaseInOut),
    gpuVf(mapT(0.36), 0.15, 0, Curve.Linear),
    gpuVf(mapT(0.46), 1.06, 1.2, Curve.EaseOut),
    gpuVf(mapT(0.54), 1, 1, Curve.EaseInOut),
    gpuVf(1, 1, 1, Curve.Linear)
  )
  return {
    id: `r${rowIndex}`,
    media: media,
    cx: gxPct(0),
    cy: gyPct(cyGlyph),
    scale: { durMs: totalMs, frames: frames }
  }
}

function buildKnowledgeFileGpuLayers(kind: KnowledgeFileIconKind): GpuLayerSpec[] {
  switch (kind) {
    case KnowledgeFileIconKind.PDF:
      return [
        {
          id: 'base',
          media: $r('app.media.kb_gpu_pdf_base')
        },
        {
          id: 'sig',
          media: $r('app.media.kb_gpu_pdf_sig'),
          clipWidth: {
            durMs: 1900,
            frames: [
              gpuSf(0, 32),
              gpuSf(0.12, 32, Curve.Linear),
              gpuSf(0.13, 9.6, Curve.Linear),
              gpuSf(0.16, 9.6, Curve.Linear),
              gpuSf(0.64, 23.2, Curve.EaseInOut),
              gpuSf(1, 32, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 1900,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.06, 1, Curve.Linear),
              gpuSf(0.12, 0, Curve.EaseInOut),
              gpuSf(0.13, 0, Curve.Linear),
              gpuSf(0.16, 1, Curve.EaseOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case KnowledgeFileIconKind.DOCX:
      return [
        {
          id: 'l0',
          media: $r('app.media.kb_gpu_docx_l0'),
          translate: buildDocxLineTrack(2.0, 4.0)
        },
        {
          id: 'l1',
          media: $r('app.media.kb_gpu_docx_l1')
        },
        {
          id: 'l2',
          media: $r('app.media.kb_gpu_docx_l2'),
          translate: buildDocxLineTrack(1.5, 3.0)
        },
        {
          id: 'l3',
          media: $r('app.media.kb_gpu_docx_l3'),
          translate: buildDocxLineTrack(0.5, 1.0)
        }
      ]

    case KnowledgeFileIconKind.XLSX:
      return [
        {
          id: 'grid',
          media: $r('app.media.kb_gpu_xlsx_grid')
        },
        {
          id: 'sel',
          media: $r('app.media.kb_gpu_xlsx_sel'),
          opacity: {
            durMs: 2400,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.08, 1, Curve.EaseInOut),
              gpuSf(0.86, 1, Curve.Linear),
              gpuSf(0.96, 0, Curve.EaseInOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          },
          translate: {
            durMs: 2400,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.20, 0, 0, Curve.Linear),
              gpuVf(0.30, gs(4), 0, Curve.EaseInOut),
              gpuVf(0.42, gs(4), 0, Curve.Linear),
              gpuVf(0.52, gs(8), 0, Curve.EaseInOut),
              gpuVf(0.64, gs(8), 0, Curve.Linear),
              gpuVf(0.74, gs(8), gs(3), Curve.EaseInOut),
              gpuVf(1, gs(8), gs(3), Curve.Linear)
            ]
          }
        }
      ]

    case KnowledgeFileIconKind.PPTX: {
      const totalMs = 2340
      const baseMs = 2200
      const pt = (frac: number): number => Math.min(1, frac * baseMs / totalMs)
      return [
        {
          id: 'frame',
          media: $r('app.media.kb_gpu_pptx_frame')
        },
        {
          id: 'pie',
          media: $r('app.media.kb_gpu_pptx_pie'),
          cx: gxPct(-2.4),
          cy: gyPct(-0.7),
          scale: {
            durMs: totalMs,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(pt(0.06), 1, 1, Curve.Linear),
              gpuVf(pt(0.12), 1, 1, Curve.Linear),
              gpuVf(pt(0.13), 0.15, 0.15, Curve.Linear),
              gpuVf(pt(0.16), 0.2, 0.2, Curve.Linear),
              gpuVf(pt(0.50), 1, 1, Curve.EaseOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          rotate: {
            durMs: totalMs,
            frames: [
              gpuSf(0, 0),
              gpuSf(pt(0.12), 0, Curve.Linear),
              gpuSf(pt(0.13), -180, Curve.Linear),
              gpuSf(pt(0.16), -180, Curve.Linear),
              gpuSf(pt(0.50), 0, Curve.EaseOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: totalMs,
            frames: [
              gpuSf(0, 1),
              gpuSf(pt(0.06), 1, Curve.Linear),
              gpuSf(pt(0.12), 0, Curve.EaseOut),
              gpuSf(pt(0.13), 0, Curve.Linear),
              gpuSf(pt(0.16), 1, Curve.EaseOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        buildPptxBarLayer('b1', $r('app.media.kb_gpu_pptx_b1'), 1.6, 0),
        buildPptxBarLayer('b2', $r('app.media.kb_gpu_pptx_b2'), 3.7, 140)
      ]
    }

    case KnowledgeFileIconKind.TXT:
      return [
        {
          id: 'base',
          media: $r('app.media.kb_gpu_txt_base')
        },
        {
          id: 'line',
          media: $r('app.media.kb_gpu_txt_line'),
          clipWidth: {
            durMs: 2600,
            frames: [
              gpuSf(0, 13.5),
              gpuSf(0.14, 13.5, Curve.Linear),
              gpuSf(0.215, 14.95, Curve.EaseOut),
              gpuSf(0.29, 16.4, Curve.EaseOut),
              gpuSf(0.365, 17.85, Curve.EaseOut),
              gpuSf(0.44, 19.6, Curve.EaseOut),
              gpuSf(0.64, 19.6, Curve.Linear),
              gpuSf(0.705, 17.85, Curve.EaseOut),
              gpuSf(0.77, 16.4, Curve.EaseOut),
              gpuSf(0.835, 14.95, Curve.EaseOut),
              gpuSf(0.90, 13.5, Curve.EaseOut),
              gpuSf(1, 13.5, Curve.Linear)
            ]
          }
        },
        {
          id: 'cursor',
          media: $r('app.media.kb_gpu_txt_cursor'),
          translate: {
            durMs: 2600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.14, 0, 0, Curve.Linear),
              gpuVf(0.215, gs(1.255), 0, Curve.EaseOut),
              gpuVf(0.29, gs(2.51), 0, Curve.EaseOut),
              gpuVf(0.365, gs(3.765), 0, Curve.EaseOut),
              gpuVf(0.44, gs(5.02), 0, Curve.EaseOut),
              gpuVf(0.64, gs(5.02), 0, Curve.Linear),
              gpuVf(0.705, gs(3.765), 0, Curve.EaseOut),
              gpuVf(0.77, gs(2.51), 0, Curve.EaseOut),
              gpuVf(0.835, gs(1.255), 0, Curve.EaseOut),
              gpuVf(0.90, 0, 0, Curve.EaseOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          },
          opacity: {
            durMs: 2600,
            frames: [
              gpuSf(0, 1),
              gpuSf(0.05, 0, Curve.Linear),
              gpuSf(0.09, 0, Curve.Linear),
              gpuSf(0.13, 1, Curve.Linear),
              gpuSf(0.48, 1, Curve.Linear),
              gpuSf(0.52, 0, Curve.Linear),
              gpuSf(0.56, 1, Curve.Linear),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case KnowledgeFileIconKind.MD: {
      const totalMs = 2680
      const baseMs = 2600
      const mt = (frac: number): number => Math.min(1, frac * baseMs / totalMs)
      const headingTranslate: GpuVecTrack = {
        durMs: totalMs,
        frames: [
          gpuVf(0, 0, 0),
          gpuVf(mt(0.16), 0, 0, Curve.Linear),
          gpuVf(mt(0.32), gs(-4.9), 0, Curve.EaseInOut),
          gpuVf(mt(0.64), gs(-4.9), 0, Curve.Linear),
          gpuVf(mt(0.80), 0, 0, Curve.EaseInOut),
          gpuVf(1, 0, 0, Curve.Linear)
        ]
      }
      return [
        {
          id: 'base',
          media: $r('app.media.kb_gpu_md_base')
        },
        {
          id: 'hash',
          media: $r('app.media.kb_gpu_md_hash'),
          cx: gxPct(-4.15),
          cy: gyPct(-2.65),
          scale: {
            durMs: totalMs,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(mt(0.12), 1, 1, Curve.Linear),
              gpuVf(mt(0.26), 0.2, 0.2, Curve.EaseInOut),
              gpuVf(mt(0.64), 0.2, 0.2, Curve.Linear),
              gpuVf(mt(0.80), 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          opacity: {
            durMs: totalMs,
            frames: [
              gpuSf(0, 1),
              gpuSf(mt(0.12), 1, Curve.Linear),
              gpuSf(mt(0.26), 0, Curve.EaseInOut),
              gpuSf(mt(0.64), 0, Curve.Linear),
              gpuSf(mt(0.80), 1, Curve.EaseInOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'hd_thin',
          media: $r('app.media.kb_gpu_md_hd_thin'),
          translate: headingTranslate,
          opacity: {
            durMs: totalMs,
            frames: [
              gpuSf(0, 1),
              gpuSf(mt(0.16), 1, Curve.Linear),
              gpuSf(mt(0.32), 0, Curve.EaseInOut),
              gpuSf(mt(0.64), 0, Curve.Linear),
              gpuSf(mt(0.80), 1, Curve.EaseInOut),
              gpuSf(1, 1, Curve.Linear)
            ]
          }
        },
        {
          id: 'hd_bold',
          media: $r('app.media.kb_gpu_md_hd_bold'),
          translate: headingTranslate,
          opacity: {
            durMs: totalMs,
            frames: [
              gpuSf(0, 0),
              gpuSf(mt(0.16), 0, Curve.Linear),
              gpuSf(mt(0.32), 1, Curve.EaseInOut),
              gpuSf(mt(0.64), 1, Curve.Linear),
              gpuSf(mt(0.80), 0, Curve.EaseInOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        buildMdDashLayer('d1', $r('app.media.kb_gpu_md_d1'), 0),
        buildMdDashLayer('d2', $r('app.media.kb_gpu_md_d2'), 80),
        buildMdBulletLayer('o1', $r('app.media.kb_gpu_md_o1'), 1.4, 0),
        buildMdBulletLayer('o2', $r('app.media.kb_gpu_md_o2'), 4.0, 80)
      ]
    }

    case KnowledgeFileIconKind.EMAIL:
      return [
        {
          id: 'flap_open',
          media: $r('app.media.kb_gpu_email_flap_open'),
          cx: gxPct(0),
          cy: gyPct(-3.6),
          opacity: {
            durMs: 2600,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.14, 0, Curve.Linear),
              gpuSf(0.15, 1, Curve.Linear),
              gpuSf(0.85, 1, Curve.Linear),
              gpuSf(0.86, 0, Curve.Linear),
              gpuSf(1, 0, Curve.Linear)
            ]
          },
          scale: {
            durMs: 2600,
            frames: [
              gpuVf(0, 1, 0),
              gpuVf(0.15, 1, 0, Curve.Linear),
              gpuVf(0.25, 1, 1, Curve.EaseInOut),
              gpuVf(0.75, 1, 1, Curve.Linear),
              gpuVf(0.85, 1, 0, Curve.EaseInOut),
              gpuVf(1, 1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'back',
          media: $r('app.media.kb_gpu_email_back')
        },
        {
          id: 'letter',
          media: $r('app.media.kb_gpu_email_letter'),
          translate: {
            durMs: 2600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.22, 0, 0, Curve.Linear),
              gpuVf(0.40, 0, gs(-4.4), Curve.EaseInOut),
              gpuVf(0.58, 0, gs(-4.4), Curve.Linear),
              gpuVf(0.74, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'front',
          media: $r('app.media.kb_gpu_email_front')
        },
        {
          id: 'flap_closed',
          media: $r('app.media.kb_gpu_email_flap_closed'),
          cx: gxPct(0),
          cy: gyPct(-3.22),
          scale: {
            durMs: 2600,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.06, 1, 1, Curve.Linear),
              gpuVf(0.15, 1, 0, Curve.EaseInOut),
              gpuVf(0.85, 1, 0, Curve.Linear),
              gpuVf(0.94, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case KnowledgeFileIconKind.JPG:
      return [
        {
          id: 'sun',
          media: $r('app.media.kb_gpu_jpg_sun'),
          translate: {
            durMs: 2600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.10, 0, 0, Curve.Linear),
              gpuVf(0.38, 0, gs(4.8), Curve.EaseInOut),
              gpuVf(0.54, 0, gs(4.8), Curve.Linear),
              gpuVf(0.80, 0, gs(-0.5), Curve.EaseInOut),
              gpuVf(0.90, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'fg',
          media: $r('app.media.kb_gpu_jpg_fg')
        }
      ]

    case KnowledgeFileIconKind.PNG:
      return [
        {
          id: 'checker',
          media: $r('app.media.kb_gpu_png_checker')
        },
        {
          id: 'bg',
          media: $r('app.media.kb_gpu_png_bg'),
          cx: gxPct(-6),
          cy: gyPct(0),
          scale: {
            durMs: 2600,
            frames: [
              gpuVf(0, 0, 1),
              gpuVf(0.08, 0, 1, Curve.Linear),
              gpuVf(0.28, 1, 1, Curve.EaseInOut),
              gpuVf(0.46, 1, 1, Curve.Linear),
              gpuVf(0.72, 0, 1, Curve.EaseInOut),
              gpuVf(1, 0, 1, Curve.Linear)
            ]
          },
          translate: {
            durMs: 2600,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.46, 0, 0, Curve.Linear),
              gpuVf(0.72, gs(12), 0, Curve.EaseInOut),
              gpuVf(1, gs(12), 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'spark',
          media: $r('app.media.kb_gpu_png_spark'),
          cx: gxPct(0),
          cy: gyPct(0),
          scale: {
            durMs: 2600,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.72, 1, 1, Curve.Linear),
              gpuVf(0.82, 1.18, 1.18, Curve.EaseInOut),
              gpuVf(0.92, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          },
          rotate: {
            durMs: 2600,
            frames: [
              gpuSf(0, 0),
              gpuSf(0.72, 0, Curve.Linear),
              gpuSf(0.82, 20, Curve.EaseInOut),
              gpuSf(0.92, 0, Curve.EaseInOut),
              gpuSf(1, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'frame',
          media: $r('app.media.kb_gpu_png_frame')
        }
      ]

    case KnowledgeFileIconKind.WEBP:
      return [
        {
          id: 'cl',
          media: $r('app.media.kb_gpu_webp_cl'),
          translate: {
            durMs: 2200,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.12, 0, 0, Curve.Linear),
              gpuVf(0.30, gs(2.4), 0, Curve.EaseInOut),
              gpuVf(0.44, gs(2.4), 0, Curve.Linear),
              gpuVf(0.58, gs(-0.6), 0, Curve.EaseInOut),
              gpuVf(0.70, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'cr',
          media: $r('app.media.kb_gpu_webp_cr'),
          translate: {
            durMs: 2200,
            frames: [
              gpuVf(0, 0, 0),
              gpuVf(0.12, 0, 0, Curve.Linear),
              gpuVf(0.30, gs(-2.4), 0, Curve.EaseInOut),
              gpuVf(0.44, gs(-2.4), 0, Curve.Linear),
              gpuVf(0.58, gs(0.6), 0, Curve.EaseInOut),
              gpuVf(0.70, 0, 0, Curve.EaseInOut),
              gpuVf(1, 0, 0, Curve.Linear)
            ]
          }
        },
        {
          id: 'pic',
          media: $r('app.media.kb_gpu_webp_pic'),
          cx: gxPct(0),
          cy: gyPct(0),
          scale: {
            durMs: 2200,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.12, 1, 1, Curve.Linear),
              gpuVf(0.30, 0.6, 0.9, Curve.EaseInOut),
              gpuVf(0.44, 0.6, 0.9, Curve.Linear),
              gpuVf(0.58, 1.1, 1.03, Curve.EaseInOut),
              gpuVf(0.68, 0.97, 1, Curve.EaseInOut),
              gpuVf(0.76, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]

    case KnowledgeFileIconKind.BMP:
      return [
        buildBmpRowLayer(0, $r('app.media.kb_gpu_bmp_r0')),
        buildBmpRowLayer(1, $r('app.media.kb_gpu_bmp_r1')),
        buildBmpRowLayer(2, $r('app.media.kb_gpu_bmp_r2')),
        buildBmpRowLayer(3, $r('app.media.kb_gpu_bmp_r3'))
      ]

    case KnowledgeFileIconKind.FILE:
    default: {
      const pageLift: GpuOuterMotion = {
        cx: gxPct(0.15),
        cy: gyPct(4.5),
        translate: {
          durMs: 1800,
          frames: [
            gpuVf(0, 0, 0),
            gpuVf(0.08, 0, 0, Curve.Linear),
            gpuVf(0.30, 0, gs(-1.4), Curve.EaseInOut),
            gpuVf(0.50, 0, gs(-1.4), Curve.Linear),
            gpuVf(0.70, 0, gs(0.3), Curve.EaseInOut),
            gpuVf(0.82, 0, 0, Curve.EaseInOut),
            gpuVf(1, 0, 0, Curve.Linear)
          ]
        },
        rotate: {
          durMs: 1800,
          frames: [
            gpuSf(0, 0),
            gpuSf(0.08, 0, Curve.Linear),
            gpuSf(0.30, -6, Curve.EaseInOut),
            gpuSf(0.50, -6, Curve.Linear),
            gpuSf(0.70, 0, Curve.EaseInOut),
            gpuSf(1, 0, Curve.Linear)
          ]
        }
      }
      return [
        {
          id: 'page',
          media: $r('app.media.kb_gpu_file_page'),
          outer: pageLift
        },
        {
          id: 'corner',
          media: $r('app.media.kb_gpu_file_corner'),
          cx: gxPct(3.9),
          cy: gyPct(-4.5),
          outer: pageLift,
          scale: {
            durMs: 1800,
            frames: [
              gpuVf(0, 1, 1),
              gpuVf(0.14, 1, 1, Curve.Linear),
              gpuVf(0.34, 1.5, 1.5, Curve.EaseInOut),
              gpuVf(0.50, 1.5, 1.5, Curve.Linear),
              gpuVf(0.72, 1, 1, Curve.EaseInOut),
              gpuVf(1, 1, 1, Curve.Linear)
            ]
          }
        }
      ]
    }
  }
}

@ComponentV2
export struct KnowledgeFileIconGpuAnimated {
  @Require @Param kind: KnowledgeFileIconKind
  @Require @Param runId: number
  @Param iconSize: number = 36

  @Computed
  private get layers(): GpuLayerSpec[] {
    return buildKnowledgeFileGpuLayers(this.kind)
  }

  build() {
    GpuVectorIcon({
      keyPrefix: `kb:${this.kind}:${this.runId}`,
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
