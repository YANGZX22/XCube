import { util } from '@kit.ArkTS'
import { fileIo } from '@kit.CoreFileKit'
import { text } from '@kit.ArkGraphics2D'

export const VIRTUAL_FONTS_ROOT: string = '/usr/share/fonts'
export const VIRTUAL_XCUBE_FONTS_DIR: string = '/usr/share/fonts/xcube'
export const VIRTUAL_SYSTEM_FONTS_DIR: string = '/usr/share/fonts/system'
export const VIRTUAL_NATIVE_SYSTEM_FONTS_DIR: string = '/system/fonts'

export const SYSTEM_FONT_MANIFEST_URL: string = 'https://python-fonts.xcube.invalid/system-manifest.json'
export const SYSTEM_FONT_URL_PREFIX: string = 'https://python-fonts.xcube.invalid/system/'

const MAX_PRELOAD_SINGLE_FONT_BYTES: number = 48 * 1024 * 1024
const MAX_PRELOAD_TOTAL_FONT_BYTES: number = 160 * 1024 * 1024

export class SandboxFontEntry {
  fileName: string = ''
  sourceKind: 'system' | 'xcube' = 'system'
  hostPath: string = ''
  rawfilePath: string = ''
  virtualPath: string = ''
  nativeAliasPath: string = ''
  url: string = ''
  mimeType: string = 'font/ttf'
  size: number = 0
  family: string = ''
  subfamily: string = 'Regular'
  fullName: string = ''
  postScriptName: string = ''
  weight: number = 400
  italic: boolean = false
  monoSpace: boolean = false
  isCjk: boolean = false
  preloadInPython: boolean = false
}

class InferredFontStyle {
  family: string = ''
  subfamily: string = 'Regular'
  weight: number = 400
  italic: boolean = false
  monoSpace: boolean = false
  isCjk: boolean = false
}

function inferFontMimeType(fileName: string): string {
  const lower = fileName.toLowerCase()
  if (lower.endsWith('.otf')) {
    return 'font/otf'
  }
  if (lower.endsWith('.ttc') || lower.endsWith('.otc')) {
    return 'font/collection'
  }
  return 'font/ttf'
}

function isSupportedFontExtension(fileName: string): boolean {
  const lower = fileName.toLowerCase()
  return lower.endsWith('.ttf') || lower.endsWith('.otf') || lower.endsWith('.ttc') || lower.endsWith('.otc')
}

function sanitizeFontVirtualFileName(rawName: string): string {
  const clean = rawName.trim().replace(/[\\/:*?"<>|\u0000-\u001F\u007F]/g, '_')
  return clean
}

function inferFontMetadataFromFileName(fileName: string): InferredFontStyle {
  const info = new InferredFontStyle()
  const dotIdx = fileName.lastIndexOf('.')
  const stem = dotIdx > 0 ? fileName.substring(0, dotIdx) : fileName
  const lowerStem = stem.toLowerCase()

  info.italic = lowerStem.includes('italic') || lowerStem.endsWith('it') || lowerStem.includes('_it_')
  info.monoSpace = lowerStem.includes('mono') || lowerStem.includes('code') || lowerStem.includes('courier')
  info.isCjk = lowerStem.includes('_sc') || lowerStem.includes('hans') || lowerStem.includes('cjk') ||
    lowerStem.includes('sourcehan') || lowerStem.includes('harmonyos_sans_sc') ||
    lowerStem.includes('harmonyossanssc') || lowerStem.includes('droidsansfallback') ||
    lowerStem.includes('_tc') || lowerStem.includes('hant')

  if (lowerStem.includes('thin') || lowerStem.includes('hairline')) {
    info.weight = 100
    info.subfamily = info.italic ? 'Thin Italic' : 'Thin'
  } else if (lowerStem.includes('extralight') || lowerStem.includes('ultralight')) {
    info.weight = 200
    info.subfamily = info.italic ? 'ExtraLight Italic' : 'ExtraLight'
  } else if (lowerStem.includes('light')) {
    info.weight = 300
    info.subfamily = info.italic ? 'Light Italic' : 'Light'
  } else if (lowerStem.includes('medium')) {
    info.weight = 500
    info.subfamily = info.italic ? 'Medium Italic' : 'Medium'
  } else if (lowerStem.includes('semibold') || lowerStem.includes('demibold')) {
    info.weight = 600
    info.subfamily = info.italic ? 'SemiBold Italic' : 'SemiBold'
  } else if (lowerStem.includes('extrabold') || lowerStem.includes('ultrabold')) {
    info.weight = 800
    info.subfamily = info.italic ? 'ExtraBold Italic' : 'ExtraBold'
  } else if (lowerStem.includes('black') || lowerStem.includes('heavy')) {
    info.weight = 900
    info.subfamily = info.italic ? 'Black Italic' : 'Black'
  } else if (lowerStem.includes('bold')) {
    info.weight = 700
    info.subfamily = info.italic ? 'Bold Italic' : 'Bold'
  } else {
    info.weight = 400
    info.subfamily = info.italic ? 'Italic' : 'Regular'
  }

  // Known HarmonyOS & common Linux/Android font stems
  if (lowerStem.startsWith('harmonyos_sans_sc') || lowerStem.startsWith('harmonyossanssc')) {
    info.family = 'HarmonyOS Sans SC'
    info.isCjk = true
  } else if (lowerStem.startsWith('harmonyos_sans_tc') || lowerStem.startsWith('harmonyossanstc')) {
    info.family = 'HarmonyOS Sans TC'
    info.isCjk = true
  } else if (lowerStem.startsWith('harmonyos_sans_condensed')) {
    info.family = 'HarmonyOS Sans Condensed'
  } else if (lowerStem.startsWith('harmonyos_sans_digit')) {
    info.family = 'HarmonyOS Sans Digit'
  } else if (lowerStem.startsWith('harmonyos_sans_naskh') || lowerStem.startsWith('harmonyos_sans_arabic')) {
    info.family = 'HarmonyOS Sans Naskh Arabic'
  } else if (lowerStem.startsWith('harmonyos_sans')) {
    info.family = 'HarmonyOS Sans'
  } else if (lowerStem.startsWith('notosanscjk') || lowerStem.startsWith('notosanssc')) {
    info.family = 'Noto Sans CJK SC'
    info.isCjk = true
  } else if (lowerStem.startsWith('notoserifcjk') || lowerStem.startsWith('notoserifsc')) {
    info.family = 'Noto Serif CJK SC'
    info.isCjk = true
  } else if (lowerStem.startsWith('notosansmono')) {
    info.family = 'Noto Sans Mono'
    info.monoSpace = true
  } else if (lowerStem.startsWith('droidsansmono')) {
    info.family = 'Droid Sans Mono'
    info.monoSpace = true
  } else if (lowerStem.includes('emoji')) {
    info.family = 'HarmonyOS Color Emoji'
  } else {
    let cleaned = stem
      .replace(/[-_](Thin|ExtraLight|UltraLight|Light|Regular|Roman|Medium|SemiBold|DemiBold|Bold|ExtraBold|Black|Heavy|Italic|BoldItalic)+$/gi, '')
      .replace(/_/g, ' ')
      .replace(/([a-z])([A-Z])/g, '$1 $2')
      .trim()
    if (cleaned === '') {
      cleaned = stem
    }
    info.family = cleaned
  }
  return info
}

function computePreloadPriority(entry: SandboxFontEntry): number {
  const lower = entry.fileName.toLowerCase()
  // Highest priority: HarmonyOS Sans SC (native Chinese + Latin UI font requested most often)
  if (lower.startsWith('harmonyos_sans_sc') || lower.startsWith('harmonyossanssc')) {
    if (entry.weight === 400 && !entry.italic) return 10
    if (entry.weight === 500 && !entry.italic) return 11
    if (entry.weight === 700 && !entry.italic) return 12
    if (entry.weight === 300 && !entry.italic) return 13
    return 15
  }
  // Second priority: HarmonyOS Sans Latin / Digit / Condensed
  if (lower.startsWith('harmonyos_sans.') || lower.startsWith('harmonyos_sans_regular') ||
    lower.startsWith('harmonyos_sans_medium') || lower.startsWith('harmonyos_sans_bold') ||
    lower.startsWith('harmonyos_sans_italic') || lower.startsWith('harmonyos_sans_light')) {
    return 20
  }
  if (lower.startsWith('harmonyos_sans_digit') || lower.startsWith('harmonyos_sans_condensed')) {
    return 30
  }
  // Third priority: System monospace or fallback CJK sans (if HarmonyOS Sans SC absent)
  if (entry.monoSpace) {
    return 40
  }
  if (lower.startsWith('notosanscjk') || lower.startsWith('notosanssc') || lower.startsWith('droidsansfallback')) {
    return 50
  }
  return 999
}

export class SystemFontManifestJsonItem {
  fileName: string = ''
  virtualPath: string = ''
  nativeAliasPath: string = ''
  url: string = ''
  family: string = ''
  subfamily: string = ''
  fullName: string = ''
  postScriptName: string = ''
  weight: number = 400
  italic: boolean = false
  monoSpace: boolean = false
  isCjk: boolean = false
  size: number = 0
  preload: boolean = false
}

export class SystemFontManifestPayload {
  systemFontDir: string = VIRTUAL_SYSTEM_FONTS_DIR
  defaultSansRegular: string = ''
  defaultSansMedium: string = ''
  defaultSansBold: string = ''
  defaultSansLight: string = ''
  defaultMono: string = `${VIRTUAL_XCUBE_FONTS_DIR}/JetBrainsMono-Regular.ttf`
  fonts: SystemFontManifestJsonItem[] = []
}

export class SystemFontRegistryService {
  private static instance: SystemFontRegistryService | null = null
  private hostContext: Context | null = null
  private scanned: boolean = false
  private descriptorEnrichStarted: boolean = false
  private systemFontsByName: Map<string, SandboxFontEntry> = new Map()
  private xcubeFontsByName: Map<string, SandboxFontEntry> = new Map()
  private customTestFonts: SandboxFontEntry[] = []

  private constructor() {
    this.initBundledXcubeFontMetadata()
  }

  static getInstance(): SystemFontRegistryService {
    if (SystemFontRegistryService.instance === null) {
      SystemFontRegistryService.instance = new SystemFontRegistryService()
    }
    return SystemFontRegistryService.instance
  }

  initialize(context: Context | null | undefined): void {
    if (context !== undefined && context !== null) {
      this.hostContext = context
      this.refreshBundledXcubeSizes()
    }
    this.ensureScanned()
    this.startAsyncDescriptorEnrichment()
  }

  /**
   * Used by headless unit tests to register mock system font entries without host `/system/fonts` access.
   */
  registerTestSystemFonts(entries: SandboxFontEntry[]): void {
    this.customTestFonts = entries.slice()
    this.scanned = false
    this.ensureScanned()
  }

  clearTestSystemFonts(): void {
    this.customTestFonts = []
    this.scanned = false
  }

  private initBundledXcubeFontMetadata(): void {
    const addBundled = (
      fileName: string,
      rawfilePath: string,
      family: string,
      subfamily: string,
      weight: number,
      italic: boolean,
      mono: boolean,
      isCjk: boolean,
      approxSize: number
    ): void => {
      const e = new SandboxFontEntry()
      e.fileName = fileName
      e.sourceKind = 'xcube'
      e.rawfilePath = rawfilePath
      e.virtualPath = `${VIRTUAL_XCUBE_FONTS_DIR}/${fileName}`
      e.url = `https://python-fonts.xcube.invalid/${fileName}`
      e.mimeType = inferFontMimeType(fileName)
      e.family = family
      e.subfamily = subfamily
      e.fullName = `${family} ${subfamily}`.trim()
      e.postScriptName = fileName.replace(/\.(ttf|otf|ttc)$/i, '')
      e.weight = weight
      e.italic = italic
      e.monoSpace = mono
      e.isCjk = isCjk
      e.size = approxSize
      e.preloadInPython = true
      this.xcubeFontsByName.set(fileName, e)
    }

    addBundled('CMUSerif-Regular.ttf', 'fonts/cmu-serif/fonts_/CMU Serif Roman.ttf', 'CMU Serif', 'Regular', 400, false, false, false, 391376)
    addBundled('CMUSerif-Bold.ttf', 'fonts/cmu-serif/fonts_/CMU Serif Bold Extended Roman.ttf', 'CMU Serif', 'Bold', 700, false, false, false, 362836)
    addBundled('CMUSerif-Italic.ttf', 'fonts/cmu-serif/fonts_/CMU Serif Italic.ttf', 'CMU Serif', 'Italic', 400, true, false, false, 326068)
    addBundled('CMUSerif-BoldItalic.ttf', 'fonts/cmu-serif/fonts_/CMU Serif Bold Extended Italic.ttf', 'CMU Serif', 'Bold Italic', 700, true, false, false, 349580)
    addBundled('SourceHanSerifSC-Regular.otf', 'fonts/SourceHanSerifSC-Regular.otf', 'Source Han Serif SC', 'Regular', 400, false, false, true, 24543332)
    addBundled('SourceHanSerifSC-Bold.otf', 'fonts/SourceHanSerifSC-Bold.otf', 'Source Han Serif SC', 'Bold', 700, false, false, true, 25521732)
    addBundled('SourceHanSerifSC-Italic.ttf', 'fonts/SourceHanSerifSC-Italic.ttf', 'Source Han Serif SC', 'Italic', 400, true, false, true, 13552540)
    addBundled('SourceHanSerifSC-BoldItalic.ttf', 'fonts/SourceHanSerifSC-ItalicBold.ttf', 'Source Han Serif SC', 'Bold Italic', 700, true, false, true, 13605452)
    addBundled('JetBrainsMono-Regular.ttf', 'fonts/JetBrainsMono-Regular.ttf', 'JetBrains Mono', 'Regular', 400, false, true, false, 273900)
  }

  private refreshBundledXcubeSizes(): void {
    const ctx = this.hostContext
    if (ctx === null) {
      return
    }
    this.xcubeFontsByName.forEach((entry: SandboxFontEntry) => {
      try {
        const desc = ctx.resourceManager.getRawFdSync(entry.rawfilePath)
        if (desc !== undefined && desc !== null && desc.length > 0) {
          entry.size = desc.length
        }
        ctx.resourceManager.closeRawFdSync(entry.rawfilePath)
      } catch (_err) {
      }
    })
  }

  ensureScanned(): void {
    if (this.scanned) {
      return
    }
    this.scanned = true
    this.systemFontsByName.clear()

    if (this.customTestFonts.length > 0) {
      for (let i = 0; i < this.customTestFonts.length; i++) {
        const src = this.customTestFonts[i]
        this.systemFontsByName.set(src.fileName, src)
      }
      this.assignPreloadFlags()
      return
    }

    const candidateHostPaths: string[] = []
    const seenRealPaths = new Set<string>()

    const pushCandidatePath = (p: string): void => {
      const trimmed = p.trim()
      if (trimmed === '' || seenRealPaths.has(trimmed)) {
        return
      }
      const slash = trimmed.lastIndexOf('/')
      const base = slash >= 0 ? trimmed.substring(slash + 1) : trimmed
      if (!isSupportedFontExtension(base)) {
        return
      }
      seenRealPaths.add(trimmed)
      candidateHostPaths.push(trimmed)
    }

    // 1. Official HarmonyOS ArkGraphics2D font path enumeration
    try {
      const apiPaths = text.getFontPathsByType(text.SystemFontType.ALL)
      if (Array.isArray(apiPaths)) {
        for (let i = 0; i < apiPaths.length; i++) {
          if (typeof apiPaths[i] === 'string') {
            pushCandidatePath(apiPaths[i])
          }
        }
      }
    } catch (_err) {
    }

    // 2. Direct directory scan fallback for standard HarmonyOS system font directories
    const fontDirs: string[] = ['/system/fonts', '/sys_prod/fonts']
    for (let d = 0; d < fontDirs.length; d++) {
      const dir = fontDirs[d]
      try {
        if (fileIo.accessSync(dir)) {
          const names = fileIo.listFileSync(dir)
          for (let i = 0; i < names.length; i++) {
            pushCandidatePath(`${dir}/${names[i]}`)
          }
        }
      } catch (_err) {
      }
    }

    candidateHostPaths.sort()

    for (let i = 0; i < candidateHostPaths.length; i++) {
      const hostPath = candidateHostPaths[i]
      try {
        if (!fileIo.accessSync(hostPath)) {
          continue
        }
        const st = fileIo.statSync(hostPath)
        if (!st.isFile() || st.size <= 0) {
          continue
        }
        const slash = hostPath.lastIndexOf('/')
        const rawBase = slash >= 0 ? hostPath.substring(slash + 1) : hostPath
        let virtualName = sanitizeFontVirtualFileName(rawBase)
        if (virtualName === '') {
          continue
        }
        if (this.systemFontsByName.has(virtualName)) {
          const existing = this.systemFontsByName.get(virtualName)!
          if (existing.hostPath === hostPath) {
            continue
          }
          virtualName = `alt_${i}_${virtualName}`
        }

        const inferred = inferFontMetadataFromFileName(virtualName)
        const entry = new SandboxFontEntry()
        entry.fileName = virtualName
        entry.sourceKind = 'system'
        entry.hostPath = hostPath
        entry.virtualPath = `${VIRTUAL_SYSTEM_FONTS_DIR}/${virtualName}`
        entry.nativeAliasPath = `${VIRTUAL_NATIVE_SYSTEM_FONTS_DIR}/${virtualName}`
        entry.url = `${SYSTEM_FONT_URL_PREFIX}${encodeURIComponent(virtualName)}`
        entry.mimeType = inferFontMimeType(virtualName)
        entry.size = st.size
        entry.family = inferred.family
        entry.subfamily = inferred.subfamily
        entry.fullName = `${inferred.family} ${inferred.subfamily}`.trim()
        entry.postScriptName = virtualName.replace(/\.(ttf|otf|ttc|otc)$/i, '')
        entry.weight = inferred.weight
        entry.italic = inferred.italic
        entry.monoSpace = inferred.monoSpace
        entry.isCjk = inferred.isCjk
        this.systemFontsByName.set(virtualName, entry)
      } catch (_err) {
      }
    }

    this.assignPreloadFlags()
  }

  private assignPreloadFlags(): void {
    const all = Array.from(this.systemFontsByName.values())
    let hasHarmonySansSc = false
    for (let i = 0; i < all.length; i++) {
      const lower = all[i].fileName.toLowerCase()
      if (lower.startsWith('harmonyos_sans_sc') || lower.startsWith('harmonyossanssc')) {
        hasHarmonySansSc = true
        break
      }
    }

    const candidates: SandboxFontEntry[] = []
    for (let i = 0; i < all.length; i++) {
      const e = all[i]
      e.preloadInPython = false
      if (e.size <= 0 || e.size > MAX_PRELOAD_SINGLE_FONT_BYTES) {
        continue
      }
      const prio = computePreloadPriority(e)
      if (prio >= 999) {
        continue
      }
      // If device already has native HarmonyOS Sans SC, skip preloading huge duplicate NotoSansCJK TTCs
      if (prio === 50 && hasHarmonySansSc) {
        continue
      }
      candidates.push(e)
    }

    candidates.sort((a: SandboxFontEntry, b: SandboxFontEntry): number => {
      const pa = computePreloadPriority(a)
      const pb = computePreloadPriority(b)
      if (pa !== pb) return pa - pb
      return a.fileName.localeCompare(b.fileName)
    })

    let usedBytes = 0
    for (let i = 0; i < candidates.length; i++) {
      const c = candidates[i]
      if (usedBytes + c.size <= MAX_PRELOAD_TOTAL_FONT_BYTES) {
        c.preloadInPython = true
        usedBytes += c.size
      }
    }
  }

  private startAsyncDescriptorEnrichment(): void {
    if (this.descriptorEnrichStarted || this.customTestFonts.length > 0) {
      return
    }
    this.descriptorEnrichStarted = true
    try {
      const emptyQuery: text.FontDescriptor = {}
      text.matchFontDescriptors(emptyQuery).then((descriptors: Array<text.FontDescriptor>): void => {
        if (!Array.isArray(descriptors) || descriptors.length === 0) {
          return
        }
        const byHostPath = new Map<string, SandboxFontEntry>()
        this.systemFontsByName.forEach((entry: SandboxFontEntry) => {
          if (entry.hostPath !== '') {
            byHostPath.set(entry.hostPath, entry)
          }
        })
        for (let i = 0; i < descriptors.length; i++) {
          const d = descriptors[i]
          const p = d.path ?? ''
          if (p === '' || !byHostPath.has(p)) {
            continue
          }
          const target = byHostPath.get(p)!
          if (d.fontFamily !== undefined && d.fontFamily.trim() !== '') {
            target.family = d.fontFamily.trim()
          }
          if (d.fontSubfamily !== undefined && d.fontSubfamily.trim() !== '') {
            target.subfamily = d.fontSubfamily.trim()
          }
          if (d.fullName !== undefined && d.fullName.trim() !== '') {
            target.fullName = d.fullName.trim()
          }
          if (d.postScriptName !== undefined && d.postScriptName.trim() !== '') {
            target.postScriptName = d.postScriptName.trim()
          }
          if (d.italic !== undefined) {
            target.italic = d.italic !== 0
          }
          if (d.monoSpace !== undefined) {
            target.monoSpace = d.monoSpace
          }
        }
      }).catch((): void => {})
    } catch (_err) {
    }
  }

  listSystemFonts(): SandboxFontEntry[] {
    this.ensureScanned()
    return Array.from(this.systemFontsByName.values())
      .sort((a: SandboxFontEntry, b: SandboxFontEntry): number => a.fileName.localeCompare(b.fileName))
  }

  listXcubeFonts(): SandboxFontEntry[] {
    return Array.from(this.xcubeFontsByName.values())
      .sort((a: SandboxFontEntry, b: SandboxFontEntry): number => a.fileName.localeCompare(b.fileName))
  }

  listAllFonts(): SandboxFontEntry[] {
    return this.listSystemFonts().concat(this.listXcubeFonts())
  }

  getSystemFont(fileName: string): SandboxFontEntry | null {
    this.ensureScanned()
    const clean = fileName.trim()
    return this.systemFontsByName.get(clean) ?? null
  }

  getXcubeFont(fileName: string): SandboxFontEntry | null {
    const clean = fileName.trim()
    return this.xcubeFontsByName.get(clean) ?? null
  }

  readFontBytes(entry: SandboxFontEntry): Uint8Array {
    if (entry.sourceKind === 'xcube') {
      const ctx = this.hostContext
      if (ctx === null) {
        throw new Error(`内置字体 '${entry.fileName}' 需在宿主初始化后读取`)
      }
      const raw = ctx.resourceManager.getRawFileContentSync(entry.rawfilePath)
      const copy = new Uint8Array(raw.byteLength)
      copy.set(raw)
      return copy
    }

    if (entry.hostPath === '') {
      // Headless unit test synthetic font bytes
      return new util.TextEncoder().encodeInto(`MOCK_FONT:${entry.fileName}`)
    }

    const f = fileIo.openSync(entry.hostPath, fileIo.OpenMode.READ_ONLY)
    try {
      const st = fileIo.statSync(f.fd)
      if (st.size <= 0) {
        return new Uint8Array(0)
      }
      const buf = new ArrayBuffer(st.size)
      const n = fileIo.readSync(f.fd, buf)
      return new Uint8Array(buf, 0, Math.max(0, n))
    } finally {
      fileIo.closeSync(f)
    }
  }

  readSystemFontArrayBuffer(fileName: string): ArrayBuffer | null {
    const entry = this.getSystemFont(fileName)
    if (entry === null) {
      return null
    }
    try {
      const bytes = this.readFontBytes(entry)
      const out = new ArrayBuffer(bytes.byteLength)
      new Uint8Array(out).set(bytes)
      return out
    } catch (_err) {
      return null
    }
  }

  buildManifestPayload(): SystemFontManifestPayload {
    const list = this.listSystemFonts()
    const payload = new SystemFontManifestPayload()

    let bestRegular = ''
    let bestMedium = ''
    let bestBold = ''
    let bestLight = ''
    let bestFallbackSans = ''

    for (let i = 0; i < list.length; i++) {
      const e = list[i]
      const item = new SystemFontManifestJsonItem()
      item.fileName = e.fileName
      item.virtualPath = e.virtualPath
      item.nativeAliasPath = e.nativeAliasPath
      item.url = e.url
      item.family = e.family
      item.subfamily = e.subfamily
      item.fullName = e.fullName
      item.postScriptName = e.postScriptName
      item.weight = e.weight
      item.italic = e.italic
      item.monoSpace = e.monoSpace
      item.isCjk = e.isCjk
      item.size = e.size
      item.preload = e.preloadInPython
      payload.fonts.push(item)

      if (!e.preloadInPython) {
        continue
      }
      const lower = e.fileName.toLowerCase()
      const isHarmonySc = lower.startsWith('harmonyos_sans_sc') || lower.startsWith('harmonyossanssc')
      const isHarmonyLatin = lower.startsWith('harmonyos_sans')
      if (isHarmonySc && !e.italic) {
        if (e.weight === 400 && bestRegular === '') bestRegular = e.virtualPath
        else if (e.weight === 500 && bestMedium === '') bestMedium = e.virtualPath
        else if (e.weight === 700 && bestBold === '') bestBold = e.virtualPath
        else if (e.weight === 300 && bestLight === '') bestLight = e.virtualPath
        if (bestFallbackSans === '') bestFallbackSans = e.virtualPath
      } else if (isHarmonyLatin && !e.italic && bestFallbackSans === '') {
        bestFallbackSans = e.virtualPath
      } else if (e.isCjk && bestFallbackSans === '') {
        bestFallbackSans = e.virtualPath
      }
    }

    const baseSans = bestRegular !== '' ? bestRegular : bestFallbackSans
    payload.defaultSansRegular = baseSans
    payload.defaultSansMedium = bestMedium !== '' ? bestMedium : baseSans
    payload.defaultSansBold = bestBold !== '' ? bestBold : baseSans
    payload.defaultSansLight = bestLight !== '' ? bestLight : baseSans
    return payload
  }

  buildManifestJson(): string {
    return JSON.stringify(this.buildManifestPayload())
  }

  buildManifestArrayBuffer(): ArrayBuffer {
    const bytes = new util.TextEncoder().encodeInto(this.buildManifestJson())
    const out = new ArrayBuffer(bytes.byteLength)
    new Uint8Array(out).set(bytes)
    return out
  }

  /**
   * Match best font entry for `fc-match [pattern]` queries (e.g. `HarmonyOS Sans SC`, `sans-serif`, `HarmonyOS Sans SC:weight=bold`).
   */
  matchFontQuery(rawPattern: string): SandboxFontEntry[] {
    const all = this.listAllFonts()
    if (all.length === 0) {
      return []
    }
    const trimmed = rawPattern.trim()
    let familyQuery = trimmed
    let requestedWeight = -1
    let requestedItalic: boolean | null = null
    let requestedLangZh = false

    const colonIdx = trimmed.indexOf(':')
    if (colonIdx >= 0) {
      familyQuery = trimmed.substring(0, colonIdx).trim()
      const props = trimmed.substring(colonIdx + 1).split(':')
      for (let i = 0; i < props.length; i++) {
        const kv = props[i].trim().toLowerCase()
        if (kv.startsWith('lang=zh')) {
          requestedLangZh = true
        } else if (kv === 'bold' || kv === 'weight=bold' || kv === 'weight=700' || kv === 'style=bold') {
          requestedWeight = 700
        } else if (kv === 'medium' || kv === 'weight=medium' || kv === 'weight=500' || kv === 'style=medium') {
          requestedWeight = 500
        } else if (kv === 'light' || kv === 'weight=light' || kv === 'weight=300' || kv === 'style=light') {
          requestedWeight = 300
        } else if (kv === 'regular' || kv === 'weight=regular' || kv === 'weight=400' || kv === 'style=regular') {
          requestedWeight = 400
        } else if (kv === 'italic' || kv === 'slant=italic' || kv === 'style=italic') {
          requestedItalic = true
        }
      }
    }

    const qLower = familyQuery.toLowerCase().replace(/["']/g, '')
    const wantSansAlias = qLower === '' || qLower === 'sans' || qLower === 'sans-serif' || qLower === 'system-ui' || qLower === 'ui-sans-serif'
    const wantSerifAlias = qLower === 'serif' || qLower === 'ui-serif'
    const wantMonoAlias = qLower === 'mono' || qLower === 'monospace' || qLower === 'ui-monospace'

    const scored: ScoredFontCandidate[] = []
    for (let i = 0; i < all.length; i++) {
      const f = all[i]
      let score = 0
      const famLower = f.family.toLowerCase()
      const fileLower = f.fileName.toLowerCase()

      if (wantSansAlias) {
        if (famLower === 'harmonyos sans sc') score += 1000
        else if (famLower === 'harmonyos sans') score += 850
        else if (famLower.includes('noto sans cjk')) score += 750
        else if (!f.monoSpace && f.sourceKind === 'system') score += 400
      } else if (wantSerifAlias) {
        if (famLower === 'source han serif sc') score += 950
        else if (famLower === 'cmu serif') score += 900
        else if (famLower.includes('serif')) score += 700
      } else if (wantMonoAlias) {
        if (famLower === 'jetbrains mono') score += 1000
        else if (f.monoSpace) score += 900
      } else {
        if (famLower === qLower || fileLower === qLower) score += 1200
        else if (f.fullName.toLowerCase() === qLower || f.postScriptName.toLowerCase() === qLower) score += 1100
        else if (famLower.startsWith(qLower)) score += 900
        else if (famLower.includes(qLower) || fileLower.includes(qLower.replace(/\s+/g, '_'))) score += 750
        else if (f.sourceKind === 'system' && famLower === 'harmonyos sans sc') score += 100
      }

      if (requestedLangZh && f.isCjk) {
        score += 300
      }
      if (requestedWeight > 0) {
        score -= Math.abs(f.weight - requestedWeight)
      } else {
        score -= Math.abs(f.weight - 400) * 0.2
      }
      if (requestedItalic !== null) {
        score += (f.italic === requestedItalic) ? 120 : -120
      } else if (!f.italic) {
        score += 30
      }

      scored.push(new ScoredFontCandidate(f, score))
    }

    scored.sort((a: ScoredFontCandidate, b: ScoredFontCandidate): number => {
      if (b.score !== a.score) return b.score - a.score
      return a.entry.fileName.localeCompare(b.entry.fileName)
    })

    const out: SandboxFontEntry[] = []
    for (let i = 0; i < scored.length; i++) {
      out.push(scored[i].entry)
    }
    return out
  }
}

class ScoredFontCandidate {
  entry: SandboxFontEntry
  score: number

  constructor(entry: SandboxFontEntry, score: number) {
    this.entry = entry
    this.score = score
  }
}

export function getSystemFontRegistryService(): SystemFontRegistryService {
  return SystemFontRegistryService.getInstance()
}
