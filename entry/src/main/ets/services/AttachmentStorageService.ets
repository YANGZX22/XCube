/**
 * 附件存储服务
 * 将附件文件保存到应用沙箱目录，便于未来 WebDAV 同步
 */

import { fileIo } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { Context } from '@kit.AbilityKit'
import { image } from '@kit.ImageKit'
import { MessageAttachment, AttachmentType } from '../models/ChatModels'

// 附件存储目录名
const ATTACHMENTS_DIR = 'attachments'
const IMAGES_DIR = 'images'
const FILES_DIR = 'files'
export const ATTACHMENT_CACHE_CLEANUP_GRACE_PERIOD_MS: number = 5 * 60 * 1000

export function isAttachmentCacheFileOldEnough(
  modifiedAt: number,
  cleanupStartedAt: number,
  gracePeriodMs: number = ATTACHMENT_CACHE_CLEANUP_GRACE_PERIOD_MS
): boolean {
  return modifiedAt > 0 && cleanupStartedAt > 0 && gracePeriodMs >= 0 &&
    modifiedAt <= cleanupStartedAt - gracePeriodMs
}

export function isAttachmentFilePathManaged(filePath: string, attachmentsDir: string): boolean {
  const normalizedFilePath = filePath.trim()
  let normalizedAttachmentsDir = attachmentsDir.trim()
  while (normalizedAttachmentsDir.endsWith('/')) {
    normalizedAttachmentsDir = normalizedAttachmentsDir.substring(0, normalizedAttachmentsDir.length - 1)
  }
  if (normalizedFilePath === '' || normalizedAttachmentsDir === '' ||
    !normalizedFilePath.startsWith(`${normalizedAttachmentsDir}/`)) {
    return false
  }

  const relativePath = normalizedFilePath.substring(normalizedAttachmentsDir.length + 1)
  if (relativePath === '') {
    return false
  }
  const segments = relativePath.split('/')
  for (let i = 0; i < segments.length; i++) {
    if (segments[i] === '..') {
      return false
    }
  }
  return true
}

export class AttachmentStorageService {
  private static instance: AttachmentStorageService | null = null
  private context: Context | null = null
  private baseDir: string = ''
  private isInitialized: boolean = false

  private constructor() {}

  static getInstance(): AttachmentStorageService {
    if (AttachmentStorageService.instance === null) {
      AttachmentStorageService.instance = new AttachmentStorageService()
    }
    return AttachmentStorageService.instance
  }

  // 初始化服务
  async initialize(context: Context): Promise<void> {
    if (this.isInitialized) {
      return
    }
    this.context = context
    this.baseDir = context.filesDir
    await this.ensureDirectories()
    this.isInitialized = true
    console.info('AttachmentStorageService', `Initialized with baseDir: ${this.baseDir}`)
  }

  // 检查是否已初始化
  isReady(): boolean {
    return this.isInitialized && this.baseDir !== ''
  }

  // 确保存储目录存在
  private async ensureDirectories(): Promise<void> {
    const attachmentsPath = `${this.baseDir}/${ATTACHMENTS_DIR}`
    const imagesPath = `${attachmentsPath}/${IMAGES_DIR}`
    const filesPath = `${attachmentsPath}/${FILES_DIR}`

    try {
      fileIo.mkdirSync(attachmentsPath)
    } catch (e) {
      // 目录创建失败或已存在，忽略异常
    }

    try {
      fileIo.mkdirSync(imagesPath)
    } catch (e) {
      // 目录创建失败或已存在，忽略异常
    }

    try {
      fileIo.mkdirSync(filesPath)
    } catch (e) {
      // 目录创建失败或已存在，忽略异常
    }
  }

  // 复用附件读写时已有的字节，只读图像元数据，不解码 PixelMap。
  private async readImageDimensions(attachment: MessageAttachment, data: ArrayBuffer): Promise<void> {
    if (attachment.type !== AttachmentType.IMAGE || (attachment.imageWidth > 0 && attachment.imageHeight > 0)) {
      return
    }
    try {
      const source = image.createImageSource(data)
      try {
        const info = await source.getImageInfo()
        attachment.imageWidth = info.size.width
        attachment.imageHeight = info.size.height
      } finally {
        await source.release()
      }
    } catch (_) {
      // 不支持的格式仍交给服务商处理；本地视觉预算使用缺省尺寸。
    }
  }

  // 保存附件到文件系统
  async saveAttachment(attachment: MessageAttachment): Promise<string> {
    if (!this.isInitialized || this.baseDir === '') {
      console.error('AttachmentStorageService', 'Service not initialized, baseDir is empty')
      return ''
    }

    try {
      const filePath = this.buildAttachmentFilePath(attachment)
      console.info('AttachmentStorageService', `Saving to path: ${filePath}`)

      // 如果有 base64 数据，从 base64 写入
      if (attachment.base64Data !== '') {
        const base64Helper = new util.Base64Helper()
        const data = base64Helper.decodeSync(attachment.base64Data)
        await this.readImageDimensions(attachment, data.buffer as ArrayBuffer)
        console.info('AttachmentStorageService', `Decoded data size: ${data.byteLength}`)
        const file = fileIo.openSync(filePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY)
        fileIo.writeSync(file.fd, data.buffer)
        fileIo.closeSync(file)
        console.info('AttachmentStorageService', `File saved successfully: ${filePath}`)
      } else {
        console.warn('AttachmentStorageService', 'No base64 data to save')
      }

      return filePath
    } catch (error) {
      console.error('AttachmentStorageService', `Failed to save attachment: ${JSON.stringify(error)}`)
      return ''
    }
  }

  async importExistingAttachment(sourcePath: string, attachment: MessageAttachment): Promise<string> {
    if (!this.isInitialized || this.baseDir === '') {
      console.error('AttachmentStorageService', 'Service not initialized, baseDir is empty')
      return ''
    }

    try {
      const filePath = this.buildAttachmentFilePath(attachment)
      await fileIo.copyFile(sourcePath, filePath)
      return filePath
    } catch (error) {
      console.error('AttachmentStorageService', `Failed to import existing attachment: ${JSON.stringify(error)}`)
      return ''
    }
  }

  // 从文件路径同步读取原始字节（供虚拟终端将输入附件无损导入工作区）
  readBytesSync(filePath: string): Uint8Array {
    const file = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY)
    try {
      const stat = fileIo.statSync(file.fd)
      const buffer = new ArrayBuffer(stat.size)
      fileIo.readSync(file.fd, buffer)
      return new Uint8Array(buffer)
    } finally {
      fileIo.closeSync(file)
    }
  }

  // 从文件路径读取 base64 数据（用于发送 API）
  async readAsBase64(filePath: string, attachment?: MessageAttachment): Promise<string> {
    try {
      const file = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY)
      const stat = fileIo.statSync(file.fd)
      const buffer = new ArrayBuffer(stat.size)
      fileIo.readSync(file.fd, buffer)
      fileIo.closeSync(file)

      if (attachment !== undefined) {
        await this.readImageDimensions(attachment, buffer)
      }
      const base64Helper = new util.Base64Helper()
      const uint8Array = new Uint8Array(buffer)
      return base64Helper.encodeToStringSync(uint8Array)
    } catch (error) {
      console.error('AttachmentStorageService', `Failed to read file as base64: ${JSON.stringify(error)}`)
      return ''
    }
  }

  isManagedAttachmentPath(filePath: string): boolean {
    return this.isReady() && isAttachmentFilePathManaged(filePath, this.getAttachmentsDir())
  }

  // 只删除由本服务管理的应用沙箱附件，避免误删外部导入源文件
  async deleteAttachment(filePath: string): Promise<boolean> {
    if (!this.isManagedAttachmentPath(filePath)) {
      console.warn('AttachmentStorageService', `Skip unmanaged attachment path: ${filePath}`)
      return false
    }
    try {
      if (filePath !== '' && fileIo.accessSync(filePath)) {
        fileIo.unlinkSync(filePath)
      }
      return true
    } catch (error) {
      console.error('AttachmentStorageService', `Failed to delete attachment: ${JSON.stringify(error)}`)
      return false
    }
  }

  // 检查文件是否存在
  fileExists(filePath: string): boolean {
    try {
      return fileIo.accessSync(filePath)
    } catch (e) {
      return false
    }
  }

  listManagedAttachmentFiles(): string[] {
    const filePaths: string[] = []
    if (!this.isReady()) {
      return filePaths
    }
    const directories = [
      `${this.getAttachmentsDir()}/${IMAGES_DIR}`,
      `${this.getAttachmentsDir()}/${FILES_DIR}`
    ]
    for (let i = 0; i < directories.length; i++) {
      try {
        const fileNames = fileIo.listFileSync(directories[i])
        for (let j = 0; j < fileNames.length; j++) {
          const filePath = `${directories[i]}/${fileNames[j]}`
          const stat = fileIo.statSync(filePath)
          if (!stat.isDirectory()) {
            filePaths.push(filePath)
          }
        }
      } catch (error) {
        console.error('AttachmentStorageService', `Failed to list attachment cache: ${JSON.stringify(error)}`)
        throw new Error('无法扫描附件缓存目录')
      }
    }
    return filePaths
  }

  // 刚写入的文件可能尚未来得及登记到消息、草稿或运行时注册表，清理时先保留一段安全窗口。
  isOldEnoughForCacheCleanup(filePath: string, cleanupStartedAt: number): boolean {
    if (!this.isManagedAttachmentPath(filePath)) {
      return false
    }
    try {
      return isAttachmentCacheFileOldEnough(fileIo.statSync(filePath).mtime, cleanupStartedAt)
    } catch (error) {
      console.warn('AttachmentStorageService', `Failed to inspect cache file: ${JSON.stringify(error)}`)
      return false
    }
  }

  // 获取附件目录路径（用于 WebDAV 同步）
  getAttachmentsDir(): string {
    return `${this.baseDir}/${ATTACHMENTS_DIR}`
  }

  private buildAttachmentFilePath(attachment: MessageAttachment): string {
    const subDir = attachment.type === AttachmentType.IMAGE ? IMAGES_DIR : FILES_DIR
    const ext = this.getExtension(attachment.name, attachment.mimeType)
    const fileName = `${attachment.id}${ext}`
    return `${this.baseDir}/${ATTACHMENTS_DIR}/${subDir}/${fileName}`
  }

  // 获取文件扩展名
  private getExtension(fileName: string, mimeType: string): string {
    // 优先从文件名获取
    const dotIndex = fileName.lastIndexOf('.')
    if (dotIndex > 0) {
      return fileName.substring(dotIndex)
    }

    // 从 MIME 类型推断
    const mimeToExt: Record<string, string> = {
      'image/jpeg': '.jpg',
      'image/png': '.png',
      'image/gif': '.gif',
      'image/webp': '.webp',
      'application/pdf': '.pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document': '.docx',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': '.xlsx',
      'text/plain': '.txt',
      'text/markdown': '.md'
    }
    return mimeToExt[mimeType] || ''
  }
}

// 导出单例获取方法
export function getAttachmentStorageService(): AttachmentStorageService {
  return AttachmentStorageService.getInstance()
}
