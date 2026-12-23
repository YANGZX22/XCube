/**
 * 分享服务
 * 提供消息分享功能：长图分享/保存相册、Markdown 分享、纯文本（去 Markdown 符号）分享
 */
import { systemShare } from '@kit.ShareKit'
import { uniformTypeDescriptor as utd } from '@kit.ArkData'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { fileUri, fileIo as fs } from '@kit.CoreFileKit'
import { image } from '@kit.ImageKit'
import { common } from '@kit.AbilityKit'
import { ChatMessage, MessageRole } from '../models/ChatModels'
import { getAnnotatedDisplayText, pickLocalizedText } from '../utils/LocalizedTextUtils'
import { stripMarkdownToPlainText } from '../utils/ChatSessionDisplayHelper'
import { skillReferenceText } from '../utils/SlashCommandUtils'
import { getSkillService } from './SkillService'

// 分享模式枚举
export enum ShareMode {
  IMAGE = 'image',       // 图片分享（长图卡片）
  MARKDOWN = 'markdown', // Markdown 格式
  TEXT = 'text'          // 纯文本格式（去除 Markdown 符号）
}

export interface ShareConvertOptions {
  conversationTitle?: string
  includeReasoning?: boolean
}

// 分享结果
export interface ShareResult {
  success: boolean
  errorMessage: string
}

export class ShareService {
  private context: common.UIAbilityContext | null = null
  private readonly snapshotRetryCount: number = 5
  private readonly snapshotRetryDelayMs: number = 200
  private readonly snapshotScale: number = 1
  private readonly snapshotBuilderDelayMs: number = 600

  init(context: common.UIAbilityContext): void {
    this.context = context
  }

  private resolveMeaningfulTitle(rawTitle?: string): string {
    const trimmed = (rawTitle ?? '').trim()
    if (trimmed === '' || trimmed === '新对话' || trimmed === 'New Chat') {
      return ''
    }
    return trimmed
  }

  private resolveSpeakerLabel(msg: ChatMessage, markdown: boolean): string {
    if (msg.role === MessageRole.USER) {
      return markdown
        ? pickLocalizedText('**用户**', '**User**')
        : pickLocalizedText('用户', 'User')
    }
    const modelName = msg.modelName.trim()
    const displayModel = modelName !== '' ? modelName : 'AI'
    return markdown ? `**${displayModel}**` : displayModel
  }

  // 将消息列表转换为 Markdown 格式
  convertToMarkdown(messages: ChatMessage[], options?: ShareConvertOptions): string {
    const includeReasoning = options?.includeReasoning !== false
    const customTitle = this.resolveMeaningfulTitle(options?.conversationTitle)
    const headerTitle = customTitle !== '' ? customTitle : pickLocalizedText('对话记录', 'Conversation')
    const commands = getSkillService().referenceCommands

    const lines: string[] = []
    lines.push(`# ${headerTitle}\n`)
    lines.push(`> ${pickLocalizedText('导出时间', 'Exported')}: ${this.formatDateTime(Date.now())} · XCube\n`)
    lines.push('---\n')

    for (let i = 0; i < messages.length; i++) {
      const msg = messages[i]
      const roleLabel = this.resolveSpeakerLabel(msg, true)
      const time = this.formatTime(msg.timestamp)

      lines.push(`### ${roleLabel} · ${time}\n`)

      if (includeReasoning && msg.reasoningContent.trim().length > 0) {
        lines.push('<details>')
        lines.push(`<summary>${pickLocalizedText('思考过程', 'Thinking Process')}</summary>\n`)
        lines.push(msg.reasoningContent.trim())
        lines.push('</details>\n')
      }

      const normalizedRaw = skillReferenceText(msg.content, commands)
      const content = getAnnotatedDisplayText(normalizedRaw, msg.replyAnnotations.length)
      if (content.trim().length > 0) {
        lines.push(content.trim())
        lines.push('')
      }

      if (i < messages.length - 1) {
        lines.push('---\n')
      }
    }

    return lines.join('\n').trim()
  }

  // 将消息列表转换为纯文本格式（彻底去除 Markdown 语法符号与自定义引用框标记）
  convertToPlainText(messages: ChatMessage[], options?: ShareConvertOptions): string {
    const includeReasoning = options?.includeReasoning === true
    const customTitle = this.resolveMeaningfulTitle(options?.conversationTitle)
    const headerTitle = customTitle !== '' ? customTitle : pickLocalizedText('对话记录', 'Conversation')
    const commands = getSkillService().referenceCommands

    const blocks: string[] = []
    blocks.push(`${headerTitle}\n${this.formatDateTime(Date.now())} · XCube`)

    for (let i = 0; i < messages.length; i++) {
      const msg = messages[i]
      const roleLabel = this.resolveSpeakerLabel(msg, false)
      const time = this.formatTime(msg.timestamp)
      const turnLines: string[] = [`${roleLabel}  ${time}`]

      if (includeReasoning && msg.reasoningContent.trim().length > 0) {
        const plainReasoning = stripMarkdownToPlainText(msg.reasoningContent)
        if (plainReasoning !== '') {
          turnLines.push(`${pickLocalizedText('思考过程：', 'Thinking:')}\n${plainReasoning}`)
        }
      }

      const normalizedRaw = skillReferenceText(msg.content, commands)
      const annotated = getAnnotatedDisplayText(normalizedRaw, msg.replyAnnotations.length)
      const plainContent = stripMarkdownToPlainText(annotated)
      if (plainContent !== '') {
        turnLines.push(plainContent)
      } else if (msg.attachments.length > 0) {
        const names: string[] = []
        for (let a = 0; a < msg.attachments.length; a++) {
          if (msg.attachments[a].name.trim() !== '') {
            names.push(msg.attachments[a].name.trim())
          }
        }
        if (names.length > 0) {
          turnLines.push(`${pickLocalizedText('附件：', 'Attachments: ')}${names.join(', ')}`)
        }
      }

      blocks.push(turnLines.join('\n'))
    }

    return blocks.join('\n\n').trim()
  }

  // 将 Canvas 文稿转换为 Markdown。标题单独存储，导出时补成一级标题。
  convertDocumentToMarkdown(title: string, content: string): string {
    const normalizedTitle = title.trim()
    if (normalizedTitle === '') {
      return content
    }
    const titleLine = `# ${normalizedTitle}`
    const normalizedContent = content.trim()
    if (normalizedContent === titleLine || normalizedContent.startsWith(`${titleLine}\n`)) {
      return content
    }
    if (normalizedContent === '') {
      return titleLine
    }
    return `${titleLine}\n\n${content}`
  }

  // 纯文本分享去除 Canvas 文稿中的全部 Markdown 语法符号，并在首部附上文稿标题。
  convertDocumentToPlainText(title: string, content: string): string {
    const normalizedTitle = stripMarkdownToPlainText(title.trim())
    const plainBody = stripMarkdownToPlainText(content)
    if (normalizedTitle === '') {
      return plainBody
    }
    if (plainBody === '') {
      return normalizedTitle
    }
    if (plainBody === normalizedTitle || plainBody.startsWith(`${normalizedTitle}\n`)) {
      return plainBody
    }
    return `${normalizedTitle}\n\n${plainBody}`
  }

  // 分享文本内容
  async shareText(content: string, title: string = '分享对话'): Promise<ShareResult> {
    if (this.context === null) {
      console.error('ShareService', '[shareText] 服务未初始化')
      return { success: false, errorMessage: pickLocalizedText('服务未初始化', 'Share service not initialized') }
    }

    try {
      const shareData = new systemShare.SharedData({
        utd: utd.UniformDataType.PLAIN_TEXT,
        content: content,
        title: title
      })

      const controller = new systemShare.ShareController(shareData)
      await controller.show(this.context, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DETAIL
      })

      return { success: true, errorMessage: '' }
    } catch (error) {
      console.error('ShareService', `[shareText] 分享文本失败: ${JSON.stringify(error)}`)
      return { success: false, errorMessage: `${pickLocalizedText('分享失败', 'Share failed')}: ${error}` }
    }
  }

  // 分享图片
  async shareImage(imagePath: string, title: string = '分享对话',
    typeId: string = utd.UniformDataType.PNG): Promise<ShareResult> {
    if (this.context === null) {
      console.error('ShareService', '[shareImage] 服务未初始化')
      return { success: false, errorMessage: pickLocalizedText('服务未初始化', 'Share service not initialized') }
    }

    try {
      const uri = imagePath.startsWith('file://') ? imagePath : fileUri.getUriFromPath(imagePath)

      const shareData = new systemShare.SharedData({
        utd: typeId,
        uri: uri,
        title: title
      })

      const controller = new systemShare.ShareController(shareData)
      await controller.show(this.context, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DETAIL
      })

      return { success: true, errorMessage: '' }
    } catch (error) {
      console.error('ShareService', `[shareImage] 分享图片失败: ${JSON.stringify(error)}`)
      return { success: false, errorMessage: `${pickLocalizedText('分享失败', 'Share failed')}: ${error}` }
    }
  }

  // 将生成的分享长图保存到系统图库（使用系统安全创建弹窗，无需额外存储权限）
  async saveImageToAlbum(imagePath: string, titlePrefix: string = 'xcube_share'): Promise<ShareResult> {
    if (this.context === null) {
      return { success: false, errorMessage: pickLocalizedText('服务未初始化', 'Share service not initialized') }
    }
    try {
      const srcUri = imagePath.startsWith('file://') ? imagePath : fileUri.getUriFromPath(imagePath)
      const config: photoAccessHelper.PhotoCreationConfig = {
        title: `${titlePrefix}_${Date.now()}`,
        fileNameExtension: 'png',
        photoType: photoAccessHelper.PhotoType.IMAGE,
        subtype: photoAccessHelper.PhotoSubtype.DEFAULT
      }
      const phAccessHelper = photoAccessHelper.getPhotoAccessHelper(this.context)
      const destUris = await phAccessHelper.showAssetsCreationDialog([srcUri], [config])
      if (!destUris || destUris.length === 0) {
        return { success: false, errorMessage: 'cancelled' }
      }
      const rawPath = imagePath.startsWith('file://') ? new fileUri.FileUri(imagePath).path : imagePath
      const srcFile = fs.openSync(rawPath, fs.OpenMode.READ_ONLY)
      const destFile = fs.openSync(destUris[0], fs.OpenMode.WRITE_ONLY)
      try {
        fs.copyFileSync(srcFile.fd, destFile.fd)
      } finally {
        fs.closeSync(srcFile)
        fs.closeSync(destFile)
      }
      return { success: true, errorMessage: '' }
    } catch (error) {
      console.error('ShareService', `[saveImageToAlbum] 保存失败: ${JSON.stringify(error)}`)
      return { success: false, errorMessage: `${pickLocalizedText('保存失败', 'Save failed')}: ${error}` }
    }
  }

  // 通过离屏 Builder 渲染长图并保存，避免受当前页面滚动区域和父布局裁剪影响。
  async captureBuilderAsImage(builder: CustomBuilder, uiContext: UIContext,
    scale?: number): Promise<string> {
    let pixelMap: image.PixelMap | null = null
    const effectiveScale = scale ?? this.snapshotScale
    try {
      const snapshot = uiContext.getComponentSnapshot()
      let lastSnapshotError: Object | null = null

      for (let attempt = 0; attempt < this.snapshotRetryCount; attempt++) {
        try {
          pixelMap = await snapshot.createFromBuilder(
            builder,
            this.snapshotBuilderDelayMs,
            true,
            {
              scale: effectiveScale,
              waitUntilRenderFinished: true
            })
          break
        } catch (error) {
          lastSnapshotError = error
          console.error('ShareService',
            `[captureBuilderAsImage] snapshot attempt ${(attempt + 1).toString()} failed: ${this.describeError(error)}`)
          if (attempt < this.snapshotRetryCount - 1) {
            await this.sleep(this.snapshotRetryDelayMs)
          }
        }
      }

      if (pixelMap === null && this.isImageNotReadyError(lastSnapshotError)) {
        console.warn('ShareService',
          '[captureBuilderAsImage] falling back to snapshot without image-ready check')
        try {
          pixelMap = await snapshot.createFromBuilder(
            builder,
            this.snapshotBuilderDelayMs,
            false,
            {
              scale: effectiveScale,
              waitUntilRenderFinished: true
            })
        } catch (error) {
          lastSnapshotError = error
          console.error('ShareService',
            `[captureBuilderAsImage] fallback snapshot failed: ${this.describeError(error)}`)
        }
      }

      if (pixelMap === null) {
        throw new Error(`snapshot.createFromBuilder failed: ${this.describeError(lastSnapshotError)}`)
      }
      return await this.writePixelMapToImageFile(pixelMap)
    } catch (e) {
      const errorMsg = `截图失败: ${this.describeError(e)}`
      console.error('ShareService', errorMsg)
      throw new Error(errorMsg)
    } finally {
      if (pixelMap !== null) {
        pixelMap.release()
      }
    }
  }

  private async writePixelMapToImageFile(pixelMap: image.PixelMap): Promise<string> {
    let packer: image.ImagePacker | null = null
    try {
      packer = image.createImagePacker()
      const packOpts: image.PackingOption = {
        format: 'image/png',
        quality: 100
      }
      const arrayBuffer = await packer.packToData(pixelMap, packOpts)

      const fileName = `share_${Date.now()}.png`
      const imageDir = this.context?.cacheDir ?? this.context?.tempDir ?? ''
      const filePath = `${imageDir}/${fileName}`

      if (imageDir === '') {
        throw new Error('share image directory unavailable')
      }

      try {
        fs.accessSync(imageDir)
      } catch (_error) {
        fs.mkdirSync(imageDir, true)
      }

      const file = fs.openSync(filePath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY)
      fs.writeSync(file.fd, arrayBuffer)
      fs.closeSync(file)
      return filePath
    } finally {
      if (packer !== null) {
        packer.release()
      }
    }
  }

  private async sleep(delayMs: number): Promise<void> {
    await new Promise<void>((resolve) => {
      setTimeout(() => resolve(), delayMs)
    })
  }

  private describeError(error: Object | null): string {
    if (error === null) {
      return 'unknown error'
    }
    const text = `${error}`
    if (text !== '' && text !== '[object Object]') {
      return text
    }
    const json = JSON.stringify(error)
    if (json !== '' && json !== '{}') {
      return json
    }
    return 'unknown error'
  }

  private isImageNotReadyError(error: Object | null): boolean {
    return this.describeError(error).indexOf('160001') >= 0
  }

  private formatTime(timestamp: number): string {
    if (timestamp <= 0) {
      return ''
    }
    const date = new Date(timestamp)
    const hours = date.getHours().toString().padStart(2, '0')
    const minutes = date.getMinutes().toString().padStart(2, '0')
    return `${hours}:${minutes}`
  }

  private formatDateTime(timestamp: number): string {
    const date = new Date(timestamp)
    const year = date.getFullYear()
    const month = (date.getMonth() + 1).toString().padStart(2, '0')
    const day = date.getDate().toString().padStart(2, '0')
    const hours = date.getHours().toString().padStart(2, '0')
    const minutes = date.getMinutes().toString().padStart(2, '0')
    return `${year}-${month}-${day} ${hours}:${minutes}`
  }
}

let shareServiceInstance: ShareService | null = null

export function getShareService(): ShareService {
  if (shareServiceInstance === null) {
    shareServiceInstance = new ShareService()
  }
  return shareServiceInstance
}
