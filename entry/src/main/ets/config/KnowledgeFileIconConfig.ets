import { KnowledgeFileType } from '../utils/KnowledgeFileCatalog'

export enum KnowledgeFileIconState {
  IDLE = 'idle',
  UPLOADING = 'uploading',
  READING = 'reading',
  READY = 'ready',
  FAILED = 'failed'
}

export enum KnowledgeFileIconKind {
  PDF = 'pdf',
  DOCX = 'docx',
  XLSX = 'xlsx',
  PPTX = 'pptx',
  TXT = 'txt',
  MD = 'md',
  EMAIL = 'email',
  JPG = 'jpg',
  PNG = 'png',
  WEBP = 'webp',
  BMP = 'bmp',
  FILE = 'file'
}

export function extractKnowledgeFileExtension(fileName: string): string {
  const trimmed = fileName.trim()
  const slashIndex = Math.max(trimmed.lastIndexOf('/'), trimmed.lastIndexOf('\\'))
  const base = slashIndex >= 0 ? trimmed.substring(slashIndex + 1) : trimmed
  const dotIndex = base.lastIndexOf('.')
  if (dotIndex <= 0 || dotIndex >= base.length - 1) {
    return ''
  }
  return base.substring(dotIndex + 1).toLowerCase()
}

export function resolveKnowledgeFileIconKind(
  fileName: string,
  mimeType: string,
  category: KnowledgeFileType
): KnowledgeFileIconKind {
  if (category === KnowledgeFileType.Email) {
    return KnowledgeFileIconKind.EMAIL
  }
  const ext = extractKnowledgeFileExtension(fileName)
  if (ext === 'pdf') return KnowledgeFileIconKind.PDF
  if (ext === 'docx' || ext === 'doc') return KnowledgeFileIconKind.DOCX
  if (ext === 'xlsx' || ext === 'xls' || ext === 'csv' || ext === 'tsv') return KnowledgeFileIconKind.XLSX
  if (ext === 'pptx' || ext === 'ppt') return KnowledgeFileIconKind.PPTX
  if (ext === 'txt' || ext === 'log') return KnowledgeFileIconKind.TXT
  if (ext === 'md' || ext === 'markdown') return KnowledgeFileIconKind.MD
  if (ext === 'jpg' || ext === 'jpeg') return KnowledgeFileIconKind.JPG
  if (ext === 'png') return KnowledgeFileIconKind.PNG
  if (ext === 'webp') return KnowledgeFileIconKind.WEBP
  if (ext === 'bmp') return KnowledgeFileIconKind.BMP

  const normalizedMime = mimeType.split(';')[0].trim().toLowerCase()
  if (normalizedMime === 'application/pdf') return KnowledgeFileIconKind.PDF
  if (normalizedMime === 'application/msword' ||
    normalizedMime === 'application/vnd.openxmlformats-officedocument.wordprocessingml.document') {
    return KnowledgeFileIconKind.DOCX
  }
  if (normalizedMime === 'application/vnd.ms-excel' || normalizedMime === 'text/csv' ||
    normalizedMime === 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet') {
    return KnowledgeFileIconKind.XLSX
  }
  if (normalizedMime === 'application/vnd.ms-powerpoint' ||
    normalizedMime === 'application/vnd.openxmlformats-officedocument.presentationml.presentation') {
    return KnowledgeFileIconKind.PPTX
  }
  if (normalizedMime === 'text/markdown' || normalizedMime === 'text/x-markdown') {
    return KnowledgeFileIconKind.MD
  }
  if (normalizedMime === 'text/plain') return KnowledgeFileIconKind.TXT
  if (normalizedMime === 'image/jpeg' || normalizedMime === 'image/jpg') return KnowledgeFileIconKind.JPG
  if (normalizedMime === 'image/png') return KnowledgeFileIconKind.PNG
  if (normalizedMime === 'image/webp') return KnowledgeFileIconKind.WEBP
  if (normalizedMime === 'image/bmp') return KnowledgeFileIconKind.BMP
  return KnowledgeFileIconKind.FILE
}

export function resolveKnowledgeFileBadgeText(fileName: string, kind: KnowledgeFileIconKind): string {
  const ext = extractKnowledgeFileExtension(fileName)
  if (ext !== '') {
    if (ext === 'markdown') {
      return 'MD'
    }
    return ext.substring(0, 4).toUpperCase()
  }
  switch (kind) {
    case KnowledgeFileIconKind.PDF: return 'PDF'
    case KnowledgeFileIconKind.DOCX: return 'DOCX'
    case KnowledgeFileIconKind.XLSX: return 'XLSX'
    case KnowledgeFileIconKind.PPTX: return 'PPTX'
    case KnowledgeFileIconKind.TXT: return 'TXT'
    case KnowledgeFileIconKind.MD: return 'MD'
    case KnowledgeFileIconKind.EMAIL: return 'MD'
    case KnowledgeFileIconKind.JPG: return 'JPG'
    case KnowledgeFileIconKind.PNG: return 'PNG'
    case KnowledgeFileIconKind.WEBP: return 'WEBP'
    case KnowledgeFileIconKind.BMP: return 'BMP'
    case KnowledgeFileIconKind.FILE:
    default:
      return ''
  }
}

export function resolveKnowledgeFileIconResource(kind: KnowledgeFileIconKind): Resource {
  switch (kind) {
    case KnowledgeFileIconKind.PDF: return $r('app.media.kb_icon_pdf')
    case KnowledgeFileIconKind.DOCX: return $r('app.media.kb_icon_docx')
    case KnowledgeFileIconKind.XLSX: return $r('app.media.kb_icon_xlsx')
    case KnowledgeFileIconKind.PPTX: return $r('app.media.kb_icon_pptx')
    case KnowledgeFileIconKind.TXT: return $r('app.media.kb_icon_txt')
    case KnowledgeFileIconKind.MD: return $r('app.media.kb_icon_md')
    case KnowledgeFileIconKind.EMAIL: return $r('app.media.kb_icon_email')
    case KnowledgeFileIconKind.JPG: return $r('app.media.kb_icon_jpg')
    case KnowledgeFileIconKind.PNG: return $r('app.media.kb_icon_png')
    case KnowledgeFileIconKind.WEBP: return $r('app.media.kb_icon_webp')
    case KnowledgeFileIconKind.BMP: return $r('app.media.kb_icon_bmp')
    case KnowledgeFileIconKind.FILE:
    default:
      return $r('app.media.kb_icon_file')
  }
}

export function resolveKnowledgeFileTileColorHex(kind: KnowledgeFileIconKind): string {
  switch (kind) {
    case KnowledgeFileIconKind.PDF: return '#F04438'
    case KnowledgeFileIconKind.DOCX: return '#3D7BFF'
    case KnowledgeFileIconKind.XLSX: return '#1FAE6B'
    case KnowledgeFileIconKind.PPTX: return '#FF7A30'
    case KnowledgeFileIconKind.MD: return '#7C5CFF'
    case KnowledgeFileIconKind.EMAIL: return '#22C3F5'
    case KnowledgeFileIconKind.JPG:
    case KnowledgeFileIconKind.PNG:
    case KnowledgeFileIconKind.WEBP:
    case KnowledgeFileIconKind.BMP:
      return '#FF4F9A'
    case KnowledgeFileIconKind.TXT:
    case KnowledgeFileIconKind.FILE:
    default:
      return '#64748B'
  }
}

export function resolveKnowledgeFileTagFillHex(kind: KnowledgeFileIconKind): string {
  switch (kind) {
    case KnowledgeFileIconKind.PDF: return '#C42B20'
    case KnowledgeFileIconKind.DOCX: return '#2458D6'
    case KnowledgeFileIconKind.XLSX: return '#12804D'
    case KnowledgeFileIconKind.PPTX: return '#C2410C'
    case KnowledgeFileIconKind.MD: return '#5B3FE0'
    case KnowledgeFileIconKind.EMAIL: return '#0A7FAE'
    case KnowledgeFileIconKind.JPG:
    case KnowledgeFileIconKind.PNG:
    case KnowledgeFileIconKind.WEBP:
    case KnowledgeFileIconKind.BMP:
      return '#D02A72'
    case KnowledgeFileIconKind.TXT:
    case KnowledgeFileIconKind.FILE:
    default:
      return '#475569'
  }
}

export function resolveKnowledgeFileAnimDurationMs(kind: KnowledgeFileIconKind): number {
  switch (kind) {
    case KnowledgeFileIconKind.FILE: return 1800
    case KnowledgeFileIconKind.PDF: return 1900
    case KnowledgeFileIconKind.WEBP: return 2200
    case KnowledgeFileIconKind.PPTX: return 2340
    case KnowledgeFileIconKind.DOCX:
    case KnowledgeFileIconKind.XLSX:
      return 2400
    case KnowledgeFileIconKind.TXT:
    case KnowledgeFileIconKind.EMAIL:
    case KnowledgeFileIconKind.JPG:
    case KnowledgeFileIconKind.PNG:
      return 2600
    case KnowledgeFileIconKind.MD: return 2680
    case KnowledgeFileIconKind.BMP: return 2790
    default:
      return 2200
  }
}
