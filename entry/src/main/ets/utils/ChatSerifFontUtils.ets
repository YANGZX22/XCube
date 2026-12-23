import { text } from '@kit.ArkGraphics2D'
import { common } from '@kit.AbilityKit'
import { fileIo } from '@kit.CoreFileKit'

export const CHAT_SERIF_FONT_SYSTEM: string = 'system'
export const CHAT_SERIF_FONT_COMMON: string = 'common'
export const CHAT_SERIF_FONT_CINZEL: string = 'cinzel'
export const CHAT_SERIF_FONT_DOMINE: string = 'domine'
export const CHAT_SERIF_FONT_LIBERTINUS: string = 'libertinus'
export const CHAT_SERIF_FONT_CMU: string = 'cmu'
export const CHAT_SERIF_FONT_CUSTOM: string = 'custom'

export const CHAT_SERIF_CJK_SOURCE_HAN: string = 'source_han'
export const CHAT_SERIF_CJK_SYSTEM: string = 'system'
export const CHAT_SERIF_CJK_CUSTOM: string = 'custom'

const COMMON_SERIF_ALIAS: string = 'XCubeCommonSerif'
const CINZEL_ALIAS: string = 'XCubeCinzel'
const DOMINE_ALIAS: string = 'XCubeDomine'
const LIBERTINUS_SERIF_ALIAS: string = 'XCubeLibertinusSerif'
const CMU_SERIF_ALIAS: string = 'XCubeCMUSerif'
const SOURCE_HAN_SERIF_SC_ALIAS: string = 'XCubeSourceHanSerifSC'
const IMPORTED_SERIF_ALIAS: string = 'XCubeImportedSerif'
const IMPORTED_SERIF_TTF_FILE: string = 'xcube_imported_serif.ttf'
const IMPORTED_SERIF_OTF_FILE: string = 'xcube_imported_serif.otf'
const IMPORTED_SERIF_NAME_FILE: string = 'xcube_imported_serif_name.txt'

const IMPORTED_CJK_SERIF_ALIAS: string = 'XCubeImportedCjkSerif'
const IMPORTED_CJK_SERIF_TTF_FILE: string = 'xcube_imported_cjk_serif.ttf'
const IMPORTED_CJK_SERIF_OTF_FILE: string = 'xcube_imported_cjk_serif.otf'
const IMPORTED_CJK_SERIF_NAME_FILE: string = 'xcube_imported_cjk_serif_name.txt'

export class ChatSerifFontAvailability {
  commonAvailable: boolean = true
  customAvailable: boolean = false
  customCjkAvailable: boolean = false
}

let cachedAvailability: ChatSerifFontAvailability | null = null
let commonSerifRegistered: boolean = false
let cinzelRegistered: boolean = false
let domineRegistered: boolean = false
let libertinusSerifRegistered: boolean = false
let cmuSerifRegistered: boolean = false
let sourceHanSerifRegistered: boolean = false
let importedSerifRegistered: boolean = false
let activeImportedSerifAlias: string = IMPORTED_SERIF_ALIAS
let activeImportedSerifName: string = ''
let importedCjkSerifRegistered: boolean = false
let activeImportedCjkSerifAlias: string = IMPORTED_CJK_SERIF_ALIAS
let activeImportedCjkSerifName: string = ''

function getStoredFontPath(context: common.UIAbilityContext, ttfFile: string, otfFile: string): string {
  const ttfPath = `${context.filesDir}/${ttfFile}`
  if (fileIo.accessSync(ttfPath)) {
    return ttfPath
  }
  const otfPath = `${context.filesDir}/${otfFile}`
  return fileIo.accessSync(otfPath) ? otfPath : ''
}

function readStoredFontName(context: common.UIAbilityContext, nameFile: string): string {
  const namePath = `${context.filesDir}/${nameFile}`
  if (!fileIo.accessSync(namePath)) {
    return ''
  }
  try {
    return fileIo.readTextSync(namePath).trim()
  } catch (error) {
    console.warn('ChatSerifFontUtils', `Imported serif font name unavailable: ${JSON.stringify(error)}`)
    return ''
  }
}

function writeStoredFontName(context: common.UIAbilityContext, nameFile: string, displayName: string): void {
  const namePath = `${context.filesDir}/${nameFile}`
  const file = fileIo.openSync(namePath,
    fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC)
  try {
    fileIo.writeSync(file.fd, displayName)
  } finally {
    fileIo.closeSync(file)
  }
}

function tryRegisterStoredImportedSerif(context: common.UIAbilityContext,
  fontCollection: text.FontCollection): boolean {
  const storedPath = getStoredFontPath(context, IMPORTED_SERIF_TTF_FILE, IMPORTED_SERIF_OTF_FILE)
  if (storedPath === '') {
    return false
  }
  try {
    fontCollection.loadFontSyncWithCheck(IMPORTED_SERIF_ALIAS, `file://${storedPath}`)
    activeImportedSerifAlias = IMPORTED_SERIF_ALIAS
    activeImportedSerifName = readStoredFontName(context, IMPORTED_SERIF_NAME_FILE)
    importedSerifRegistered = true
    return true
  } catch (error) {
    console.warn('ChatSerifFontUtils', `Imported serif font unavailable: ${JSON.stringify(error)}`)
    return false
  }
}

function tryRegisterStoredImportedCjkSerif(context: common.UIAbilityContext,
  fontCollection: text.FontCollection): boolean {
  const storedPath = getStoredFontPath(context, IMPORTED_CJK_SERIF_TTF_FILE, IMPORTED_CJK_SERIF_OTF_FILE)
  if (storedPath === '') {
    return false
  }
  try {
    fontCollection.loadFontSyncWithCheck(IMPORTED_CJK_SERIF_ALIAS, `file://${storedPath}`)
    activeImportedCjkSerifAlias = IMPORTED_CJK_SERIF_ALIAS
    activeImportedCjkSerifName = readStoredFontName(context, IMPORTED_CJK_SERIF_NAME_FILE)
    importedCjkSerifRegistered = true
    return true
  } catch (error) {
    console.warn('ChatSerifFontUtils', `Imported CJK serif font unavailable: ${JSON.stringify(error)}`)
    return false
  }
}

function copyFontToPath(sourceUri: string, destinationPath: string): void {
  const sourceFile = fileIo.openSync(sourceUri, fileIo.OpenMode.READ_ONLY)
  let destinationFile: fileIo.File | null = null
  try {
    destinationFile = fileIo.openSync(destinationPath,
      fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC)
    fileIo.copyFileSync(sourceFile.fd, destinationFile.fd)
  } finally {
    fileIo.closeSync(sourceFile)
    if (destinationFile !== null) {
      fileIo.closeSync(destinationFile)
    }
  }
}

function getImportedFontExtension(sourceUri: string): string {
  const normalizedUri = sourceUri.toLowerCase().split('?')[0]
  if (normalizedUri.endsWith('.otf')) {
    return '.otf'
  }
  if (normalizedUri.endsWith('.ttf')) {
    return '.ttf'
  }
  throw new Error('Only TTF and OTF font files are supported')
}

function getImportedFontDisplayName(sourceUri: string): string {
  const uriWithoutQuery = sourceUri.split('?')[0].split('#')[0]
  const parts = uriWithoutQuery.split('/')
  const encodedName = parts.length > 0 ? parts[parts.length - 1] : ''
  let decodedName = encodedName
  try {
    decodedName = decodeURIComponent(encodedName)
  } catch (_error) {
  }
  const displayName = decodedName.replace(/\.(ttf|otf)$/i, '').trim()
  return displayName !== '' ? displayName : 'Imported Font'
}

export function importChatSerifFont(uiContext: UIContext, sourceUri: string): void {
  const hostContext = uiContext.getHostContext() as common.UIAbilityContext | undefined
  if (hostContext === undefined || hostContext === null) {
    throw new Error('UI context unavailable')
  }

  const extension = getImportedFontExtension(sourceUri)
  const tempPath = `${hostContext.cacheDir}/xcube_imported_serif_${Date.now().toString()}${extension}`
  const destinationName = extension === '.otf' ? IMPORTED_SERIF_OTF_FILE : IMPORTED_SERIF_TTF_FILE
  const destinationPath = `${hostContext.filesDir}/${destinationName}`
  const otherPath = `${hostContext.filesDir}/${extension === '.otf' ? IMPORTED_SERIF_TTF_FILE : IMPORTED_SERIF_OTF_FILE}`
  const displayName = getImportedFontDisplayName(sourceUri)
  try {
    copyFontToPath(sourceUri, tempPath)
    const fontCollection = text.FontCollection.getGlobalInstance()
    const validationAlias = `${IMPORTED_SERIF_ALIAS}_${Date.now().toString()}`
    fontCollection.loadFontSyncWithCheck(validationAlias, `file://${tempPath}`)
    copyFontToPath(tempPath, destinationPath)
    if (fileIo.accessSync(otherPath)) {
      fileIo.unlinkSync(otherPath)
    }
    writeStoredFontName(hostContext, IMPORTED_SERIF_NAME_FILE, displayName)
    activeImportedSerifAlias = validationAlias
    activeImportedSerifName = displayName
    importedSerifRegistered = true
    if (cachedAvailability === null) {
      cachedAvailability = new ChatSerifFontAvailability()
    }
    cachedAvailability.customAvailable = true
  } finally {
    if (fileIo.accessSync(tempPath)) {
      fileIo.unlinkSync(tempPath)
    }
  }
}

export function importChatSerifCjkFont(uiContext: UIContext, sourceUri: string): void {
  const hostContext = uiContext.getHostContext() as common.UIAbilityContext | undefined
  if (hostContext === undefined || hostContext === null) {
    throw new Error('UI context unavailable')
  }

  const extension = getImportedFontExtension(sourceUri)
  const tempPath = `${hostContext.cacheDir}/xcube_imported_cjk_serif_${Date.now().toString()}${extension}`
  const destinationName = extension === '.otf' ? IMPORTED_CJK_SERIF_OTF_FILE : IMPORTED_CJK_SERIF_TTF_FILE
  const destinationPath = `${hostContext.filesDir}/${destinationName}`
  const otherPath = `${hostContext.filesDir}/${extension === '.otf' ? IMPORTED_CJK_SERIF_TTF_FILE : IMPORTED_CJK_SERIF_OTF_FILE}`
  const displayName = getImportedFontDisplayName(sourceUri)
  try {
    copyFontToPath(sourceUri, tempPath)
    const fontCollection = text.FontCollection.getGlobalInstance()
    const validationAlias = `${IMPORTED_CJK_SERIF_ALIAS}_${Date.now().toString()}`
    fontCollection.loadFontSyncWithCheck(validationAlias, `file://${tempPath}`)
    copyFontToPath(tempPath, destinationPath)
    if (fileIo.accessSync(otherPath)) {
      fileIo.unlinkSync(otherPath)
    }
    writeStoredFontName(hostContext, IMPORTED_CJK_SERIF_NAME_FILE, displayName)
    activeImportedCjkSerifAlias = validationAlias
    activeImportedCjkSerifName = displayName
    importedCjkSerifRegistered = true
    if (cachedAvailability === null) {
      cachedAvailability = new ChatSerifFontAvailability()
    }
    cachedAvailability.customCjkAvailable = true
  } finally {
    if (fileIo.accessSync(tempPath)) {
      fileIo.unlinkSync(tempPath)
    }
  }
}

export function getCinzelFontFamily(): string {
  if (!cinzelRegistered) {
    const collection = text.FontCollection.getGlobalInstance()
    collection.loadFontSync(CINZEL_ALIAS, $rawfile('fonts/Cinzel/static/Cinzel-Regular.ttf'))
    collection.loadFontSync(CINZEL_ALIAS, $rawfile('fonts/Cinzel/static/Cinzel-Medium.ttf'))
    collection.loadFontSync(CINZEL_ALIAS, $rawfile('fonts/Cinzel/static/Cinzel-Bold.ttf'))
    cinzelRegistered = true
  }
  return CINZEL_ALIAS
}

export function ensureSharedSourceHanSerifSC(): string {
  if (!sourceHanSerifRegistered) {
    const fontCollection = text.FontCollection.getGlobalInstance()
    fontCollection.loadFontSync(SOURCE_HAN_SERIF_SC_ALIAS, $rawfile('fonts/SourceHanSerifSC-Regular.otf'))
    fontCollection.loadFontSync(SOURCE_HAN_SERIF_SC_ALIAS, $rawfile('fonts/SourceHanSerifSC-Bold.otf'))
    fontCollection.loadFontSync(SOURCE_HAN_SERIF_SC_ALIAS, $rawfile('fonts/SourceHanSerifSC-Italic.ttf'))
    fontCollection.loadFontSync(SOURCE_HAN_SERIF_SC_ALIAS, $rawfile('fonts/SourceHanSerifSC-ItalicBold.ttf'))
    sourceHanSerifRegistered = true
  }
  return SOURCE_HAN_SERIF_SC_ALIAS
}

export function detectAndRegisterChatSerifFonts(uiContext: UIContext): ChatSerifFontAvailability {
  if (cachedAvailability !== null) {
    return cachedAvailability
  }

  const fontCollection = text.FontCollection.getGlobalInstance()
  if (!commonSerifRegistered) {
    fontCollection.loadFontSync(COMMON_SERIF_ALIAS, $rawfile('fonts/CommonSerif-Regular.ttf'))
    fontCollection.loadFontSync(COMMON_SERIF_ALIAS, $rawfile('fonts/CommonSerif-Bold.ttf'))
    fontCollection.loadFontSync(COMMON_SERIF_ALIAS, $rawfile('fonts/CommonSerif-Italic.ttf'))
    fontCollection.loadFontSync(COMMON_SERIF_ALIAS, $rawfile('fonts/CommonSerif-BoldItalic.ttf'))
    commonSerifRegistered = true
  }
  getCinzelFontFamily()
  if (!domineRegistered) {
    fontCollection.loadFontSync(DOMINE_ALIAS, $rawfile('fonts/Domine/static/Domine-Regular.ttf'))
    fontCollection.loadFontSync(DOMINE_ALIAS, $rawfile('fonts/Domine/static/Domine-Bold.ttf'))
    domineRegistered = true
  }
  if (!libertinusSerifRegistered) {
    fontCollection.loadFontSync(LIBERTINUS_SERIF_ALIAS, $rawfile('fonts/Libertinus/LibertinusSerif-Regular.ttf'))
    fontCollection.loadFontSync(LIBERTINUS_SERIF_ALIAS, $rawfile('fonts/Libertinus/LibertinusSerif-Bold.ttf'))
    fontCollection.loadFontSync(LIBERTINUS_SERIF_ALIAS, $rawfile('fonts/Libertinus/LibertinusSerif-Italic.ttf'))
    fontCollection.loadFontSync(LIBERTINUS_SERIF_ALIAS, $rawfile('fonts/Libertinus/LibertinusSerif-BoldItalic.ttf'))
    libertinusSerifRegistered = true
  }
  if (!cmuSerifRegistered) {
    fontCollection.loadFontSync(CMU_SERIF_ALIAS, $rawfile('fonts/cmu-serif/fonts_/CMU Serif Roman.ttf'))
    fontCollection.loadFontSync(CMU_SERIF_ALIAS, $rawfile('fonts/cmu-serif/fonts_/CMU Serif Bold Extended Roman.ttf'))
    fontCollection.loadFontSync(CMU_SERIF_ALIAS, $rawfile('fonts/cmu-serif/fonts_/CMU Serif Italic.ttf'))
    fontCollection.loadFontSync(CMU_SERIF_ALIAS, $rawfile('fonts/cmu-serif/fonts_/CMU Serif Bold Extended Italic.ttf'))
    cmuSerifRegistered = true
  }
  ensureSharedSourceHanSerifSC()

  const availability = new ChatSerifFontAvailability()
  const hostContext = uiContext.getHostContext() as common.UIAbilityContext | undefined
  if (hostContext !== undefined && hostContext !== null) {
    availability.customAvailable = importedSerifRegistered ||
      tryRegisterStoredImportedSerif(hostContext, fontCollection)
    availability.customCjkAvailable = importedCjkSerifRegistered ||
      tryRegisterStoredImportedCjkSerif(hostContext, fontCollection)
    cachedAvailability = availability
  }
  return availability
}

function resolveCjkSerifFontStack(cjkFontId: string): string {
  if (cjkFontId === CHAT_SERIF_CJK_CUSTOM && cachedAvailability?.customCjkAvailable === true) {
    return `${activeImportedCjkSerifAlias},${SOURCE_HAN_SERIF_SC_ALIAS}`
  }
  if (cjkFontId === CHAT_SERIF_CJK_SYSTEM) {
    return 'HarmonyOS Sans'
  }
  return SOURCE_HAN_SERIF_SC_ALIAS
}

export function resolveChatSerifFontFamily(
  fontId: string,
  cjkFontId: string = CHAT_SERIF_CJK_SOURCE_HAN
): string {
  const cjkStack = resolveCjkSerifFontStack(cjkFontId)
  if (fontId === CHAT_SERIF_FONT_SYSTEM) {
    return cjkStack === 'HarmonyOS Sans' ? 'HarmonyOS Sans' : `HarmonyOS Sans,${cjkStack}`
  }
  if (fontId === CHAT_SERIF_FONT_CUSTOM && cachedAvailability?.customAvailable === true) {
    return `${activeImportedSerifAlias},${cjkStack}`
  }
  if (fontId === CHAT_SERIF_FONT_CINZEL) {
    return `${CINZEL_ALIAS},${cjkStack}`
  }
  if (fontId === CHAT_SERIF_FONT_DOMINE) {
    return `${DOMINE_ALIAS},${cjkStack}`
  }
  if (fontId === CHAT_SERIF_FONT_LIBERTINUS) {
    return `${LIBERTINUS_SERIF_ALIAS},${cjkStack}`
  }
  if (fontId === CHAT_SERIF_FONT_CMU) {
    return `${CMU_SERIF_ALIAS},${cjkStack}`
  }
  return `${COMMON_SERIF_ALIAS},${cjkStack}`
}

export function getImportedChatSerifFontName(): string {
  return activeImportedSerifName
}

export function getImportedChatSerifCjkFontName(): string {
  return activeImportedCjkSerifName
}
