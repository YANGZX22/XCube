import { common } from '@kit.AbilityKit'
import { fileIo as fs } from '@kit.CoreFileKit'
import { image } from '@kit.ImageKit'
import { util } from '@kit.ArkTS'
import {
  KnowledgeFileIconKind,
  resolveKnowledgeFileIconResource,
  resolveKnowledgeFileTagFillHex
} from '../config/KnowledgeFileIconConfig'
import { notifyKnowledgeIconCacheUpdated } from '../state/AppUiState'

const PRELOAD_KNOWLEDGE_ICON_KINDS: KnowledgeFileIconKind[] = [
  KnowledgeFileIconKind.PDF,
  KnowledgeFileIconKind.DOCX,
  KnowledgeFileIconKind.XLSX,
  KnowledgeFileIconKind.PPTX,
  KnowledgeFileIconKind.TXT,
  KnowledgeFileIconKind.MD,
  KnowledgeFileIconKind.EMAIL,
  KnowledgeFileIconKind.JPG,
  KnowledgeFileIconKind.PNG,
  KnowledgeFileIconKind.WEBP,
  KnowledgeFileIconKind.BMP,
  KnowledgeFileIconKind.FILE
]

const CACHE_SUBDIR: string = 'kb_icons_png_v1'
const ICON_TARGET_VP: number = 36
const BATCH_SIZE: number = 4
const MODE_RETRY_DELAY_MS: number = 160
const MAX_MODE_RETRIES: number = 2

const pngUriCache: Map<string, string> = new Map()
const inflightModes: Set<string> = new Set()
const completedModes: Set<string> = new Set()

let tempFileSeq: number = 0

function modePrefix(isDarkMode: boolean): string {
  return isDarkMode ? 'd' : 'l'
}

function cacheKey(kind: KnowledgeFileIconKind, isDarkMode: boolean): string {
  return `${modePrefix(isDarkMode)}_${kind}`
}

export function getPreloadedKnowledgeIconUri(
  kind: KnowledgeFileIconKind,
  isDarkMode: boolean
): string | undefined {
  return pngUriCache.get(cacheKey(kind, isDarkMode))
}

function resolveTargetPixelSize(context: common.Context): number {
  try {
    const density = context.resourceManager.getDeviceCapabilitySync().screenDensity ?? 480
    const scale = density > 0 ? density / 160 : 3
    return Math.max(72, Math.min(144, Math.round(ICON_TARGET_VP * scale)))
  } catch (_error) {
    return 108
  }
}

function ensureCacheDir(context: common.Context): string {
  // 存放在应用私有 filesDir 而非 cacheDir，避免在系统设置里点击「清除缓存」时清掉预光栅化的静态图标 PNG。
  const dir = `${context.filesDir}/${CACHE_SUBDIR}`
  try {
    if (!fs.accessSync(dir)) {
      fs.mkdirSync(dir, true)
    }
  } catch (_error) {
    try {
      fs.mkdirSync(dir, true)
    } catch (_mkdirErr) {
    }
  }
  return dir
}

function doesSvgMatchThemeMode(
  bytes: Uint8Array,
  kind: KnowledgeFileIconKind,
  isDarkMode: boolean
): boolean {
  try {
    const decoder = util.TextDecoder.create('utf-8')
    const headLen = Math.min(bytes.byteLength, 256)
    const head = decoder.decodeToString(bytes.subarray(0, headLen), { stream: false }).toUpperCase()
    const lightStrokeHex = resolveKnowledgeFileTagFillHex(kind).toUpperCase()
    const isLightSvg = head.includes(lightStrokeHex)
    return isDarkMode ? !isLightSvg : isLightSvg
  } catch (_error) {
    return true
  }
}

async function decodeSvgBytesToPixelMap(
  context: common.Context,
  bytes: Uint8Array,
  targetPx: number
): Promise<image.PixelMap | null> {
  let imageSource: image.ImageSource | null = null
  try {
    const copyBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength)
    imageSource = image.createImageSource(copyBuffer)
    await imageSource.getImageInfo()
    const decodingOptions: image.DecodingOptions = {
      desiredSize: { width: targetPx, height: targetPx }
    }
    return await imageSource.createPixelMap(decodingOptions)
  } catch (_bufferError) {
    const tmpPath = `${ensureCacheDir(context)}/kb_icon_tmp_${++tempFileSeq}.svg`
    let fileSource: image.ImageSource | null = null
    try {
      const f = fs.openSync(tmpPath, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY)
      try {
        const copyBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength)
        fs.writeSync(f.fd, copyBuffer)
      } finally {
        fs.closeSync(f)
      }
      fileSource = image.createImageSource(tmpPath)
      await fileSource.getImageInfo()
      const decodingOptions: image.DecodingOptions = {
        desiredSize: { width: targetPx, height: targetPx }
      }
      return await fileSource.createPixelMap(decodingOptions)
    } catch (_fileError) {
      return null
    } finally {
      if (fileSource !== null) {
        fileSource.release().catch(() => {})
      }
      try {
        fs.unlinkSync(tmpPath)
      } catch (_unlinkErr) {
      }
    }
  } finally {
    if (imageSource !== null) {
      imageSource.release().catch(() => {})
    }
  }
}

async function rasterizeSvgToPngFile(
  context: common.Context,
  bytes: Uint8Array,
  targetPx: number,
  pngPath: string
): Promise<boolean> {
  let pixelMap: image.PixelMap | null = null
  let packer: image.ImagePacker | null = null
  try {
    pixelMap = await decodeSvgBytesToPixelMap(context, bytes, targetPx)
    if (pixelMap === null) {
      return false
    }
    packer = image.createImagePacker()
    const packOpts: image.PackingOption = {
      format: 'image/png',
      quality: 100
    }
    const pngBuffer = await packer.packToData(pixelMap, packOpts)
    const file = fs.openSync(pngPath, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY)
    try {
      fs.writeSync(file.fd, pngBuffer)
    } finally {
      fs.closeSync(file)
    }
    return true
  } catch (error) {
    console.warn('KnowledgeIconPreloadCache', `PNG rasterize failed for ${pngPath}: ${JSON.stringify(error)}`)
    return false
  } finally {
    if (packer !== null) {
      packer.release().catch(() => {})
    }
    if (pixelMap !== null) {
      pixelMap.release().catch(() => {})
    }
  }
}

async function prepareOneIcon(
  context: common.Context,
  cacheDir: string,
  kind: KnowledgeFileIconKind,
  isDarkMode: boolean,
  targetPx: number
): Promise<boolean> {
  const fullKey = cacheKey(kind, isDarkMode)
  if (pngUriCache.has(fullKey)) {
    return true
  }
  const pngPath = `${cacheDir}/${fullKey}_${targetPx}.png`
  try {
    if (fs.accessSync(pngPath)) {
      pngUriCache.set(fullKey, `file://${pngPath}`)
      return true
    }
  } catch (_accessErr) {
  }
  try {
    const res = resolveKnowledgeFileIconResource(kind)
    const bytes = await context.resourceManager.getMediaContent(res.id)
    if (!doesSvgMatchThemeMode(bytes, kind, isDarkMode)) {
      return false
    }
    const ok = await rasterizeSvgToPngFile(context, bytes, targetPx, pngPath)
    if (ok) {
      pngUriCache.set(fullKey, `file://${pngPath}`)
    }
    return true
  } catch (error) {
    console.warn('KnowledgeIconPreloadCache', `Prepare failed for ${kind}: ${JSON.stringify(error)}`)
    return true
  }
}

async function runPreloadForMode(
  context: common.Context,
  isDarkMode: boolean,
  retryCount: number
): Promise<void> {
  const prefix = modePrefix(isDarkMode)
  if (completedModes.has(prefix) || inflightModes.has(prefix)) {
    return
  }
  inflightModes.add(prefix)
  try {
    const targetPx = resolveTargetPixelSize(context)
    const cacheDir = ensureCacheDir(context)
    const firstMatched = await prepareOneIcon(context, cacheDir, PRELOAD_KNOWLEDGE_ICON_KINDS[0], isDarkMode, targetPx)
    if (!firstMatched) {
      inflightModes.delete(prefix)
      if (retryCount < MAX_MODE_RETRIES) {
        setTimeout((): void => {
          void runPreloadForMode(context, isDarkMode, retryCount + 1)
        }, MODE_RETRY_DELAY_MS)
      }
      return
    }
    for (let i = 1; i < PRELOAD_KNOWLEDGE_ICON_KINDS.length; i += BATCH_SIZE) {
      const batch = PRELOAD_KNOWLEDGE_ICON_KINDS.slice(i, i + BATCH_SIZE)
      await Promise.all(
        batch.map((kind: KnowledgeFileIconKind): Promise<boolean> =>
          prepareOneIcon(context, cacheDir, kind, isDarkMode, targetPx))
      )
    }
    completedModes.add(prefix)
    notifyKnowledgeIconCacheUpdated()
  } finally {
    inflightModes.delete(prefix)
  }
}

function hydrateExistingDiskCacheSync(
  context: common.Context,
  isDarkMode: boolean
): boolean {
  const prefix = modePrefix(isDarkMode)
  if (completedModes.has(prefix)) {
    return true
  }
  const targetPx = resolveTargetPixelSize(context)
  const cacheDir = `${context.filesDir}/${CACHE_SUBDIR}`
  let allPresent = true
  let changed = false
  for (let i = 0; i < PRELOAD_KNOWLEDGE_ICON_KINDS.length; i++) {
    const fullKey = cacheKey(PRELOAD_KNOWLEDGE_ICON_KINDS[i], isDarkMode)
    if (pngUriCache.has(fullKey)) {
      continue
    }
    const pngPath = `${cacheDir}/${fullKey}_${targetPx}.png`
    try {
      if (fs.accessSync(pngPath)) {
        pngUriCache.set(fullKey, `file://${pngPath}`)
        changed = true
      } else {
        allPresent = false
      }
    } catch (_err) {
      allPresent = false
    }
  }
  if (allPresent) {
    completedModes.add(prefix)
  }
  if (changed) {
    notifyKnowledgeIconCacheUpdated()
  }
  return allPresent
}

export function preloadKnowledgeIcons(
  context: common.Context | undefined,
  isDarkMode: boolean
): void {
  if (!context) {
    return
  }
  if (hydrateExistingDiskCacheSync(context, isDarkMode)) {
    return
  }
  const prefix = modePrefix(isDarkMode)
  if (completedModes.has(prefix) || inflightModes.has(prefix)) {
    return
  }
  void runPreloadForMode(context, isDarkMode, 0)
}

export function invalidateKnowledgeIconCache(
  kind: KnowledgeFileIconKind,
  isDarkMode: boolean,
  context?: common.Context
): void {
  const fullKey = cacheKey(kind, isDarkMode)
  const hadEntry = pngUriCache.delete(fullKey)
  const prefix = modePrefix(isDarkMode)
  const hadCompleted = completedModes.delete(prefix)
  if (hadEntry || hadCompleted) {
    notifyKnowledgeIconCacheUpdated()
  }
  if (context !== undefined) {
    preloadKnowledgeIcons(context, isDarkMode)
  }
}
