import { common } from '@kit.AbilityKit'
import { fileIo as fs } from '@kit.CoreFileKit'
import { image } from '@kit.ImageKit'
import { util } from '@kit.ArkTS'
import {
  ConversationIconKey,
  resolveConversationIconResource
} from '../config/ConversationIconConfig'
import { notifyConversationIconCacheUpdated } from '../state/AppUiState'

const PRELOAD_ICON_KEYS: ConversationIconKey[] = [
  ConversationIconKey.SPARK,
  ConversationIconKey.IDEA,
  ConversationIconKey.PLAN,
  ConversationIconKey.CODE,
  ConversationIconKey.BUG,
  ConversationIconKey.DATA,
  ConversationIconKey.MATH,
  ConversationIconKey.WRITE,
  ConversationIconKey.DOC,
  ConversationIconKey.MAIL,
  ConversationIconKey.TRANSLATE,
  ConversationIconKey.BOOK,
  ConversationIconKey.LEARN,
  ConversationIconKey.SCIENCE,
  ConversationIconKey.DESIGN,
  ConversationIconKey.IMAGE,
  ConversationIconKey.MUSIC,
  ConversationIconKey.TRAVEL,
  ConversationIconKey.FOOD,
  ConversationIconKey.HEALTH,
  ConversationIconKey.MONEY,
  ConversationIconKey.GAME,
  ConversationIconKey.HOME
]

const CACHE_SUBDIR: string = 'conv_icons_png_v1'
const ICON_TARGET_VP: number = 36
const BATCH_SIZE: number = 4
const MODE_RETRY_DELAY_MS: number = 160
const MAX_MODE_RETRIES: number = 2

const pngUriCache: Map<string, string> = new Map()
const inflightModes: Set<string> = new Set()
const completedModes: Set<string> = new Set()
const inflightChatKeys: Set<string> = new Set()

let tempFileSeq: number = 0

function modePrefix(isDarkMode: boolean): string {
  return isDarkMode ? 'd' : 'l'
}

function sanitizeColorToken(hex: string): string {
  return hex.replace(/[^a-zA-Z0-9]/g, '').toLowerCase()
}

function cacheKey(key: ConversationIconKey, isDarkMode: boolean, themePrimary: string = ''): string {
  if (key === ConversationIconKey.CHAT) {
    return `${modePrefix(isDarkMode)}_chat_${sanitizeColorToken(themePrimary)}`
  }
  return `${modePrefix(isDarkMode)}_${key}`
}

export function getPreloadedConversationIconUri(
  key: ConversationIconKey,
  isDarkMode: boolean,
  themePrimary: string = ''
): string | undefined {
  return pngUriCache.get(cacheKey(key, isDarkMode, themePrimary))
}

function chatBubbleLayerKey(themePrimary: string): string {
  return `chat_bubble_${sanitizeColorToken(themePrimary)}`
}

function chatSparkLayerKey(themePrimary: string): string {
  return `chat_spark_${sanitizeColorToken(themePrimary)}`
}

export function getPreloadedChatBubbleLayerUri(themePrimary: string): string | undefined {
  if (!themePrimary) {
    return undefined
  }
  return pngUriCache.get(chatBubbleLayerKey(themePrimary))
}

export function getPreloadedChatSparkLayerUri(themePrimary: string): string | undefined {
  if (!themePrimary) {
    return undefined
  }
  return pngUriCache.get(chatSparkLayerKey(themePrimary))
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

function doesSvgMatchThemeMode(bytes: Uint8Array, isDarkMode: boolean): boolean {
  try {
    const decoder = util.TextDecoder.create('utf-8')
    const headLen = Math.min(bytes.byteLength, 256)
    const head = decoder.decodeToString(bytes.subarray(0, headLen), { stream: false })
    if (isDarkMode) {
      return head.includes('fill-opacity="0.24"')
    }
    return head.includes('fill-opacity="0.14"')
  } catch (_error) {
    return true
  }
}

function buildThemedChatBubbleSvgBytes(themePrimary: string, isDarkMode: boolean): Uint8Array {
  const bgOpacity = isDarkMode ? '0.24' : '0.14'
  const svg =
    `<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32" fill="none">` +
    `<rect width="32" height="32" rx="9.5" fill="${themePrimary}" fill-opacity="${bgOpacity}"/>` +
    `<path d="M12.6 9.4H19.4A3.8 3.8 0 0 1 23.2 13.2V16.8A3.8 3.8 0 0 1 19.4 20.6H15.67L12.39 23.13A0.8 0.8 0 0 1 11.1 22.5V20.29A3.8 3.8 0 0 1 8.8 16.8V13.2A3.8 3.8 0 0 1 12.6 9.4ZM12.6 11A2.2 2.2 0 0 0 10.4 13.2V16.8A2.2 2.2 0 0 0 12.6 19L12.7 19.00V20.87L15.13 19H19.4A2.2 2.2 0 0 0 21.6 16.8V13.2A2.2 2.2 0 0 0 19.4 11H12.6Z" fill="${themePrimary}" fill-rule="evenodd"/>` +
    `<path d="M16 12.4Q16.39 14.61 18.6 15Q16.39 15.39 16 17.6Q15.61 15.39 13.4 15Q15.61 14.61 16 12.4Z" fill="${themePrimary}"/>` +
    `</svg>`
  const encoder = new util.TextEncoder()
  return encoder.encodeInto(svg)
}

function buildThemedChatBubbleLayerSvgBytes(themePrimary: string): Uint8Array {
  const svg =
    `<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32" fill="none">` +
    `<path d="M12.6 9.4H19.4A3.8 3.8 0 0 1 23.2 13.2V16.8A3.8 3.8 0 0 1 19.4 20.6H15.67L12.39 23.13A0.8 0.8 0 0 1 11.1 22.5V20.29A3.8 3.8 0 0 1 8.8 16.8V13.2A3.8 3.8 0 0 1 12.6 9.4ZM12.6 11A2.2 2.2 0 0 0 10.4 13.2V16.8A2.2 2.2 0 0 0 12.6 19L12.7 19.00V20.87L15.13 19H19.4A2.2 2.2 0 0 0 21.6 16.8V13.2A2.2 2.2 0 0 0 19.4 11H12.6Z" fill="${themePrimary}" fill-rule="evenodd"/>` +
    `</svg>`
  const encoder = new util.TextEncoder()
  return encoder.encodeInto(svg)
}

function buildThemedChatSparkLayerSvgBytes(themePrimary: string): Uint8Array {
  const svg =
    `<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32" fill="none">` +
    `<path d="M16 12.4Q16.39 14.61 18.6 15Q16.39 15.39 16 17.6Q15.61 15.39 13.4 15Q15.61 14.61 16 12.4Z" fill="${themePrimary}"/>` +
    `</svg>`
  const encoder = new util.TextEncoder()
  return encoder.encodeInto(svg)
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
    const tmpPath = `${ensureCacheDir(context)}/conv_icon_tmp_${++tempFileSeq}.svg`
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
    console.warn('ConversationIconPreloadCache', `PNG rasterize failed for ${pngPath}: ${JSON.stringify(error)}`)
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
  key: ConversationIconKey,
  isDarkMode: boolean,
  targetPx: number
): Promise<boolean> {
  const fullKey = cacheKey(key, isDarkMode)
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
    const res = resolveConversationIconResource(key, false)
    const bytes = await context.resourceManager.getMediaContent(res.id)
    if (!doesSvgMatchThemeMode(bytes, isDarkMode)) {
      return false
    }
    const ok = await rasterizeSvgToPngFile(context, bytes, targetPx, pngPath)
    if (ok) {
      pngUriCache.set(fullKey, `file://${pngPath}`)
    }
    return true
  } catch (error) {
    console.warn('ConversationIconPreloadCache', `Prepare failed for ${key}: ${JSON.stringify(error)}`)
    return true
  }
}

async function ensureThemedSvgPng(
  context: common.Context,
  cacheDir: string,
  entryKey: string,
  targetPx: number,
  buildBytes: () => Uint8Array
): Promise<boolean> {
  if (pngUriCache.has(entryKey)) {
    return false
  }
  const pngPath = `${cacheDir}/${entryKey}_${targetPx}.png`
  let exists = false
  try {
    exists = fs.accessSync(pngPath)
  } catch (_accessErr) {
    exists = false
  }
  if (!exists) {
    const ok = await rasterizeSvgToPngFile(context, buildBytes(), targetPx, pngPath)
    if (!ok) {
      return false
    }
  }
  pngUriCache.set(entryKey, `file://${pngPath}`)
  return true
}

async function preloadThemedChatIcon(
  context: common.Context,
  isDarkMode: boolean,
  themePrimary: string
): Promise<void> {
  if (!themePrimary) {
    return
  }
  const fullKey = cacheKey(ConversationIconKey.CHAT, isDarkMode, themePrimary)
  const bubbleKey = chatBubbleLayerKey(themePrimary)
  const sparkKey = chatSparkLayerKey(themePrimary)
  if (pngUriCache.has(fullKey) && pngUriCache.has(bubbleKey) && pngUriCache.has(sparkKey)) {
    return
  }
  if (inflightChatKeys.has(fullKey)) {
    return
  }
  inflightChatKeys.add(fullKey)
  try {
    const targetPx = resolveTargetPixelSize(context)
    const cacheDir = ensureCacheDir(context)
    const results = await Promise.all([
      ensureThemedSvgPng(context, cacheDir, fullKey, targetPx,
        (): Uint8Array => buildThemedChatBubbleSvgBytes(themePrimary, isDarkMode)),
      ensureThemedSvgPng(context, cacheDir, bubbleKey, targetPx,
        (): Uint8Array => buildThemedChatBubbleLayerSvgBytes(themePrimary)),
      ensureThemedSvgPng(context, cacheDir, sparkKey, targetPx,
        (): Uint8Array => buildThemedChatSparkLayerSvgBytes(themePrimary))
    ])
    if (results[0] || results[1] || results[2]) {
      notifyConversationIconCacheUpdated()
    }
  } finally {
    inflightChatKeys.delete(fullKey)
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
    const firstMatched = await prepareOneIcon(context, cacheDir, PRELOAD_ICON_KEYS[0], isDarkMode, targetPx)
    if (!firstMatched) {
      inflightModes.delete(prefix)
      if (retryCount < MAX_MODE_RETRIES) {
        setTimeout((): void => {
          void runPreloadForMode(context, isDarkMode, retryCount + 1)
        }, MODE_RETRY_DELAY_MS)
      }
      return
    }
    for (let i = 1; i < PRELOAD_ICON_KEYS.length; i += BATCH_SIZE) {
      const batch = PRELOAD_ICON_KEYS.slice(i, i + BATCH_SIZE)
      await Promise.all(
        batch.map((iconKey: ConversationIconKey): Promise<boolean> =>
          prepareOneIcon(context, cacheDir, iconKey, isDarkMode, targetPx))
      )
    }
    completedModes.add(prefix)
    notifyConversationIconCacheUpdated()
  } finally {
    inflightModes.delete(prefix)
  }
}

function hydrateExistingDiskCacheSync(
  context: common.Context,
  isDarkMode: boolean,
  themePrimary: string
): boolean {
  const targetPx = resolveTargetPixelSize(context)
  const cacheDir = `${context.filesDir}/${CACHE_SUBDIR}`
  let changed = false
  if (themePrimary !== '') {
    const themedKeys = [
      cacheKey(ConversationIconKey.CHAT, isDarkMode, themePrimary),
      chatBubbleLayerKey(themePrimary),
      chatSparkLayerKey(themePrimary)
    ]
    for (let i = 0; i < themedKeys.length; i++) {
      const key = themedKeys[i]
      if (pngUriCache.has(key)) {
        continue
      }
      const pngPath = `${cacheDir}/${key}_${targetPx}.png`
      try {
        if (fs.accessSync(pngPath)) {
          pngUriCache.set(key, `file://${pngPath}`)
          changed = true
        }
      } catch (_err) {
      }
    }
  }
  const prefix = modePrefix(isDarkMode)
  if (!completedModes.has(prefix)) {
    let allPresent = true
    for (let i = 0; i < PRELOAD_ICON_KEYS.length; i++) {
      const fullKey = cacheKey(PRELOAD_ICON_KEYS[i], isDarkMode)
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
  }
  if (changed) {
    notifyConversationIconCacheUpdated()
  }
  return completedModes.has(prefix)
}

export function preloadConversationIcons(
  context: common.Context | undefined,
  isDarkMode: boolean,
  themePrimary: string = ''
): void {
  if (!context) {
    return
  }
  const modeReady = hydrateExistingDiskCacheSync(context, isDarkMode, themePrimary)
  if (themePrimary !== '') {
    const chatKey = cacheKey(ConversationIconKey.CHAT, isDarkMode, themePrimary)
    const bubbleKey = chatBubbleLayerKey(themePrimary)
    const sparkKey = chatSparkLayerKey(themePrimary)
    if (!pngUriCache.has(chatKey) || !pngUriCache.has(bubbleKey) || !pngUriCache.has(sparkKey)) {
      void preloadThemedChatIcon(context, isDarkMode, themePrimary)
    }
  }
  if (modeReady) {
    return
  }
  const prefix = modePrefix(isDarkMode)
  if (completedModes.has(prefix) || inflightModes.has(prefix)) {
    return
  }
  void runPreloadForMode(context, isDarkMode, 0)
}

export function invalidateConversationIconCache(
  key: ConversationIconKey,
  isDarkMode: boolean,
  themePrimary: string = '',
  context?: common.Context
): void {
  const fullKey = cacheKey(key, isDarkMode, themePrimary)
  const hadEntry = pngUriCache.delete(fullKey)
  const prefix = modePrefix(isDarkMode)
  const hadCompleted = completedModes.delete(prefix)
  if (hadEntry || hadCompleted) {
    notifyConversationIconCacheUpdated()
  }
  if (context !== undefined) {
    preloadConversationIcons(context, isDarkMode, themePrimary)
  }
}
