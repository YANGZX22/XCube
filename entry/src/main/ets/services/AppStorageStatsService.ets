import { common } from '@kit.AbilityKit'
import { fileIo, storageStatistics } from '@kit.CoreFileKit'
import { ServiceRegistry } from './ServiceRegistry'
import { IconDownloadCache } from './IconDownloadCache'
import { PYODIDE_CACHE_DIR_NAME } from './PyodideRuntimeCacheService'
import { getTTSService } from './TTSService'

const BYTES_PER_MB: number = 1024 * 1024
const BYTES_PER_GB: number = 1024 * 1024 * 1024
const OTHER_DATA_VISIBILITY_THRESHOLD_BYTES: number = 50 * 1024

export class StorageCategoryItem {
  id: string = ''
  icon: Resource = $r('sys.symbol.externaldrive')
  accentColor: string = '#6366F1'
  titleZh: string = ''
  titleEn: string = ''
  descriptionZh: string = ''
  descriptionEn: string = ''
  bytes: number = 0
  clearable: boolean = false

  constructor(
    id: string,
    icon: Resource,
    accentColor: string,
    titleZh: string,
    titleEn: string,
    descriptionZh: string,
    descriptionEn: string,
    bytes: number,
    clearable: boolean = false
  ) {
    this.id = id
    this.icon = icon
    this.accentColor = accentColor
    this.titleZh = titleZh
    this.titleEn = titleEn
    this.descriptionZh = descriptionZh
    this.descriptionEn = descriptionEn
    this.bytes = Math.max(0, bytes)
    this.clearable = clearable
  }
}

export class AppStorageSnapshot {
  totalBytes: number = 0
  appBytes: number = 0
  dataBytes: number = 0
  clearableCacheBytes: number = 0
  categories: StorageCategoryItem[] = []
  measuredAt: number = 0
}

export class AppCacheCleanupSummary {
  freedBytes: number = 0
  deletedFiles: number = 0
  failedFiles: number = 0
}

export class StorageBarSegment {
  id: string = ''
  color: string = '#6366F1'
  titleZh: string = ''
  titleEn: string = ''
  widthPercent: number = 0

  constructor(id: string, color: string, titleZh: string, titleEn: string, widthPercent: number) {
    this.id = id
    this.color = color
    this.titleZh = titleZh
    this.titleEn = titleEn
    this.widthPercent = widthPercent
  }
}

export function buildStorageBarSegments(categories: StorageCategoryItem[]): StorageBarSegment[] {
  const nonZero: StorageCategoryItem[] = []
  let sumBytes = 0
  for (let i = 0; i < categories.length; i++) {
    if (categories[i].bytes > 0) {
      nonZero.push(categories[i])
      sumBytes += categories[i].bytes
    }
  }
  if (nonZero.length === 0 || sumBytes <= 0) {
    return []
  }

  const minPercent = Math.min(3, 50 / nonZero.length)
  const rawPercents: number[] = []
  let deficit = 0
  let reducibleSum = 0
  for (let i = 0; i < nonZero.length; i++) {
    const pct = (nonZero[i].bytes / sumBytes) * 100
    rawPercents.push(pct)
    if (pct < minPercent) {
      deficit += minPercent - pct
    } else {
      reducibleSum += pct - minPercent
    }
  }

  const segments: StorageBarSegment[] = []
  let accumulated = 0
  for (let i = 0; i < nonZero.length; i++) {
    const item = nonZero[i]
    let pct = rawPercents[i]
    if (pct < minPercent) {
      pct = minPercent
    } else if (deficit > 0 && reducibleSum > 0) {
      pct = pct - deficit * ((pct - minPercent) / reducibleSum)
    }
    if (i === nonZero.length - 1) {
      pct = Math.max(0.1, 100 - accumulated)
    } else {
      pct = Math.max(0.1, Math.round(pct * 100) / 100)
      accumulated += pct
    }
    segments.push(new StorageBarSegment(item.id, item.accentColor, item.titleZh, item.titleEn, pct))
  }
  return segments
}

interface DirectoryCleanupCounters {
  freedBytes: number
  deletedFiles: number
  failedFiles: number
}

export function formatBytesAsMB(bytes: number): string {
  const safeBytes = Number.isFinite(bytes) && bytes > 0 ? bytes : 0
  return `${(safeBytes / BYTES_PER_MB).toFixed(2)} MB`
}

export function formatStorageSize(bytes: number): string {
  const safeBytes = Number.isFinite(bytes) && bytes > 0 ? bytes : 0
  if (safeBytes >= BYTES_PER_GB) {
    return `${(safeBytes / BYTES_PER_GB).toFixed(2)} GB`
  }
  return `${(safeBytes / BYTES_PER_MB).toFixed(2)} MB`
}

function measureFileSize(filePath: string): number {
  if (filePath === '') {
    return 0
  }
  try {
    const stat = fileIo.statSync(filePath)
    return stat.isFile() ? Math.max(0, stat.size) : 0
  } catch (_err) {
    return 0
  }
}

function measurePathBytes(targetPath: string): number {
  if (targetPath === '') {
    return 0
  }
  try {
    const stat = fileIo.statSync(targetPath)
    if (stat.isFile()) {
      return Math.max(0, stat.size)
    }
    if (!stat.isDirectory()) {
      return 0
    }
  } catch (_err) {
    return 0
  }

  let total = 0
  try {
    const entries = fileIo.listFileSync(targetPath)
    for (let i = 0; i < entries.length; i++) {
      total += measurePathBytes(`${targetPath}/${entries[i]}`)
    }
  } catch (_err) {
  }
  return total
}

function clearDirectoryContents(directoryPath: string, counters: DirectoryCleanupCounters): void {
  if (directoryPath === '') {
    return
  }
  let entries: string[] = []
  try {
    entries = fileIo.listFileSync(directoryPath)
  } catch (_err) {
    return
  }

  for (let i = 0; i < entries.length; i++) {
    const childPath = `${directoryPath}/${entries[i]}`
    deletePathRecursively(childPath, counters)
  }
}

function deletePathRecursively(targetPath: string, counters: DirectoryCleanupCounters): void {
  let stat: fileIo.Stat
  try {
    stat = fileIo.statSync(targetPath)
  } catch (_err) {
    return
  }

  if (stat.isFile()) {
    const size = Math.max(0, stat.size)
    try {
      fileIo.unlinkSync(targetPath)
      counters.freedBytes += size
      counters.deletedFiles += 1
    } catch (_err) {
      counters.failedFiles += 1
    }
    return
  }

  if (stat.isDirectory()) {
    try {
      const entries = fileIo.listFileSync(targetPath)
      for (let i = 0; i < entries.length; i++) {
        deletePathRecursively(`${targetPath}/${entries[i]}`, counters)
      }
      fileIo.rmdirSync(targetPath)
    } catch (_err) {
      counters.failedFiles += 1
    }
  }
}

async function readBundleStatsWithTimeout(timeoutMs: number = 2000): Promise<storageStatistics.BundleStats | null> {
  return new Promise<storageStatistics.BundleStats | null>((resolve) => {
    let settled = false
    const timer = setTimeout((): void => {
      if (!settled) {
        settled = true
        resolve(null)
      }
    }, timeoutMs)
    storageStatistics.getCurrentBundleStats()
      .then((stats: storageStatistics.BundleStats): void => {
        if (!settled) {
          settled = true
          clearTimeout(timer)
          resolve(stats)
        }
      })
      .catch((): void => {
        if (!settled) {
          settled = true
          clearTimeout(timer)
          resolve(null)
        }
      })
  })
}

export async function collectAppStorageSnapshot(context: common.Context): Promise<AppStorageSnapshot> {
  let bundleAppBytes = 0
  let bundleDataBytes = 0
  let bundleCacheBytes = 0
  const stats = await readBundleStatsWithTimeout(2000)
  if (stats !== null) {
    bundleAppBytes = Math.max(0, stats.appSize)
    bundleDataBytes = Math.max(0, stats.dataSize)
    bundleCacheBytes = Math.max(0, stats.cacheSize)
  }

  const filesDir = context.filesDir ?? ''
  const cacheDir = context.cacheDir ?? ''
  const tempDir = context.tempDir ?? ''
  const databaseDir = context.databaseDir ?? ''
  const preferencesDir = context.preferencesDir ?? ''

  const orphanEstimate = await ServiceRegistry.database().estimateOrphanedCacheBytes()

  const databaseBytes = measurePathBytes(databaseDir) + measurePathBytes(preferencesDir)

  const rawAttachmentsBytes =
    measurePathBytes(filesDir !== '' ? `${filesDir}/attachments` : '') +
    measurePathBytes(filesDir !== '' ? `${filesDir}/map_visualizations` : '')
  const orphanAttachmentBytes = Math.min(rawAttachmentsBytes, Math.max(0, orphanEstimate.attachmentBytes))
  const activeAttachmentsBytes = Math.max(0, rawAttachmentsBytes - orphanAttachmentBytes)

  const knowledgeBytes = measurePathBytes(filesDir !== '' ? `${filesDir}/knowledge` : '')

  const rawWorkspaceBytes = measurePathBytes(filesDir !== '' ? `${filesDir}/python_workspaces` : '')
  const orphanWorkspaceBytes = Math.min(rawWorkspaceBytes, Math.max(0, orphanEstimate.workspaceBytes))
  const activeWorkspaceBytes = Math.max(0, rawWorkspaceBytes - orphanWorkspaceBytes)
  const pyodideRuntimeBytes = measurePathBytes(filesDir !== '' ? `${filesDir}/${PYODIDE_CACHE_DIR_NAME}` : '')
  const skillsBytes = measurePathBytes(filesDir !== '' ? `${filesDir}/skill_packages` : '')
  const voiceRefBytes = measurePathBytes(filesDir !== '' ? `${filesDir}/mimo_tts_reference_audio` : '')
  const customFontBytes =
    measureFileSize(filesDir !== '' ? `${filesDir}/xcube_imported_serif.ttf` : '') +
    measureFileSize(filesDir !== '' ? `${filesDir}/xcube_imported_serif.otf` : '') +
    measureFileSize(filesDir !== '' ? `${filesDir}/xcube_imported_serif_name.txt` : '') +
    measureFileSize(filesDir !== '' ? `${filesDir}/xcube_imported_cjk_serif.ttf` : '') +
    measureFileSize(filesDir !== '' ? `${filesDir}/xcube_imported_cjk_serif.otf` : '') +
    measureFileSize(filesDir !== '' ? `${filesDir}/xcube_imported_cjk_serif_name.txt` : '')
  const workspaceAndExtensionsBytes =
    activeWorkspaceBytes + pyodideRuntimeBytes + skillsBytes + voiceRefBytes + customFontBytes

  const cacheDirBytes = measurePathBytes(cacheDir)
  const tempDirBytes = measurePathBytes(tempDir)
  const emailTempBytes = measurePathBytes(filesDir !== '' ? `${filesDir}/email/import-tmp` : '')
  const iconCacheBytes = measurePathBytes(filesDir !== '' ? `${filesDir}/icon_cache` : '')
  const clearableCacheBytes =
    cacheDirBytes + tempDirBytes + emailTempBytes + iconCacheBytes + orphanAttachmentBytes + orphanWorkspaceBytes

  const knownCategoriesBytes =
    bundleAppBytes +
    databaseBytes +
    activeAttachmentsBytes +
    knowledgeBytes +
    workspaceAndExtensionsBytes +
    clearableCacheBytes

  const bundleTotalBytes = bundleAppBytes + bundleDataBytes + bundleCacheBytes
  const otherDataBytes = Math.max(0, bundleTotalBytes - knownCategoriesBytes)
  const totalBytes = Math.max(bundleTotalBytes, knownCategoriesBytes)

  const categories: StorageCategoryItem[] = [
    new StorageCategoryItem(
      'app',
      $r('sys.symbol.square_stack_3d'),
      '#6366F1',
      '应用本体',
      'App & Models',
      '安装包与内置离线语音模型',
      'App bundle and built-in offline ASR model',
      bundleAppBytes
    ),
    new StorageCategoryItem(
      'database',
      $r('sys.symbol.message'),
      '#3B82F6',
      '对话与配置',
      'Chats & Settings',
      '对话历史、助手模型与偏好设置',
      'Chat history, providers, and preferences',
      databaseBytes
    ),
    new StorageCategoryItem(
      'attachments',
      $r('sys.symbol.paperclip'),
      '#10B981',
      '附件与媒体',
      'Attachments & Media',
      '聊天图片、文件与地图卡片',
      'Chat images, files, and map cards',
      activeAttachmentsBytes
    ),
    new StorageCategoryItem(
      'knowledge',
      $r('sys.symbol.doc_text'),
      '#F59E0B',
      '知识库文档',
      'Knowledge Base',
      '导入的文档、图片与邮件源文件',
      'Imported documents, images, and emails',
      knowledgeBytes
    ),
    new StorageCategoryItem(
      'workspaces',
      $r('sys.symbol.wrench_and_screwdriver'),
      '#8B5CF6',
      '工作区与扩展',
      'Workspaces & Skills',
      'Python 工作区、Skill 与字体',
      'Python workspaces, Skills, and fonts',
      workspaceAndExtensionsBytes
    ),
    new StorageCategoryItem(
      'cache',
      $r('sys.symbol.trash'),
      '#EF4444',
      '缓存与临时文件',
      'Cache & Temp',
      '语音播报、图标、临时包与残留附件',
      'TTS audio, icons, temp files, and residuals',
      clearableCacheBytes,
      true
    )
  ]

  if (otherDataBytes >= OTHER_DATA_VISIBILITY_THRESHOLD_BYTES) {
    categories.push(new StorageCategoryItem(
      'other',
      $r('sys.symbol.ellipsis_circle'),
      '#64748B',
      '其他数据',
      'Other Data',
      'WebView 与系统运行时文件',
      'WebView and runtime sandbox files',
      otherDataBytes
    ))
  }

  const snapshot = new AppStorageSnapshot()
  snapshot.totalBytes = totalBytes
  snapshot.appBytes = bundleAppBytes
  snapshot.dataBytes = Math.max(0, totalBytes - bundleAppBytes - clearableCacheBytes)
  snapshot.clearableCacheBytes = clearableCacheBytes
  snapshot.categories = categories
  snapshot.measuredAt = Date.now()
  return snapshot
}

export async function clearAppCache(context: common.Context): Promise<AppCacheCleanupSummary> {
  const summary = new AppCacheCleanupSummary()

  // 1. 清理已删除会话遗留的孤立附件与过期 Python 工作区
  try {
    const dbResult = await ServiceRegistry.database().cleanupOrphanedAttachmentCache()
    summary.freedBytes += dbResult.freedBytes
    summary.deletedFiles += dbResult.deletedFiles
    summary.failedFiles += dbResult.failedFiles
  } catch (_err) {
    summary.failedFiles += 1
  }

  // 2. 清理在线语音播报临时音频缓存（同步更新 TTSService 统计）
  try {
    const ttsService = getTTSService()
    const beforeTts = ttsService.getAudioCacheStats(context)
    const afterTts = ttsService.clearAudioCache(context)
    const ttsFreed = Math.max(0, beforeTts.totalBytes - afterTts.totalBytes)
    const ttsRemoved = Math.max(0, beforeTts.fileCount - afterTts.fileCount)
    summary.freedBytes += ttsFreed
    summary.deletedFiles += ttsRemoved
  } catch (_err) {
  }

  // 3. 清理已下载的服务商图标缓存并同步重置内存索引
  try {
    const iconFreed = IconDownloadCache.getInstance().clearCache()
    if (iconFreed > 0) {
      summary.freedBytes += iconFreed
      summary.deletedFiles += 1
    }
  } catch (_err) {
  }

  // 4. 清理 cacheDir、tempDir 以及邮件导入临时目录中的其余临时文件
  const counters: DirectoryCleanupCounters = {
    freedBytes: 0,
    deletedFiles: 0,
    failedFiles: 0
  }
  clearDirectoryContents(context.cacheDir ?? '', counters)
  clearDirectoryContents(context.tempDir ?? '', counters)
  if ((context.filesDir ?? '') !== '') {
    clearDirectoryContents(`${context.filesDir}/email/import-tmp`, counters)
  }

  summary.freedBytes += counters.freedBytes
  summary.deletedFiles += counters.deletedFiles
  summary.failedFiles += counters.failedFiles
  return summary
}
