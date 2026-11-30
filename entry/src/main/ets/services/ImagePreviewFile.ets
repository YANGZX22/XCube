import { common } from '@kit.AbilityKit'
import { uniformTypeDescriptor as utd } from '@kit.ArkData'
import { util } from '@kit.ArkTS'
import { fileIo, fileUri } from '@kit.CoreFileKit'
import { image } from '@kit.ImageKit'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { getHttpService, HttpRequestController } from './HttpService'

export interface PreviewImageFile {
  uri: string
  typeId: string
  extension: string
  temporaryPath?: string
}

async function identifyImage(source: image.ImageSource): Promise<string> {
  try {
    const info = await source.getImageInfo()
    if (!info.mimeType.startsWith('image/')) throw new Error('Invalid image')
    return utd.getUniformDataTypeByMIMEType(info.mimeType, utd.UniformDataType.IMAGE)
  } finally {
    await source.release()
  }
}

function imageExtension(typeId: string): string {
  const extension = utd.getTypeDescriptor(typeId)?.filenameExtensions[0]?.replace(/^\./, '')
  if (!extension) throw new Error('Unknown image format')
  return extension
}

function decodeImageData(uri: string): ArrayBuffer {
  const comma = uri.indexOf(',')
  if (comma < 0) throw new Error('Invalid image data URI')
  const payload = uri.substring(comma + 1)
  const bytes = /;base64$/i.test(uri.substring(0, comma))
    ? new util.Base64Helper().decodeSync(payload) : new util.TextEncoder().encodeInto(decodeURIComponent(payload))
  return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer
}

export async function removePreviewTempFile(path?: string): Promise<void> {
  if (!path) return
  try {
    await fileIo.unlink(path)
  } catch (error) {
    console.warn('ImagePreview', `Temporary image cleanup failed: ${error}`)
  }
}

// Share Kit and the photo picker both take local file URIs. Keep the original encoded bytes and format.
export async function preparePreviewImage(context: common.UIAbilityContext, src: string,
  controller: HttpRequestController): Promise<PreviewImageFile> {
  if (/^https?:\/\//i.test(src) || /^data:image\//i.test(src)) {
    const bytes = /^data:/i.test(src) ? decodeImageData(src) :
      await getHttpService().getBinary(src, {}, undefined, { controller })
    const typeId = await identifyImage(image.createImageSource(bytes))
    const extension = imageExtension(typeId)
    const path = `${context.tempDir}/image_${util.generateRandomUUID()}.${extension}`
    const file = await fileIo.open(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY)
    try {
      try {
        if (await fileIo.write(file.fd, bytes) !== bytes.byteLength) throw new Error('Incomplete image write')
      } finally {
        await fileIo.close(file)
      }
      return { uri: fileUri.getUriFromPath(path), typeId, extension, temporaryPath: path }
    } catch (error) {
      await removePreviewTempFile(path)
      throw error as Error
    }
  }

  const uri = src.startsWith('file:///') ? fileUri.getUriFromPath(src.substring('file://'.length)) :
    src.startsWith('/') ? fileUri.getUriFromPath(src) : src
  const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY)
  try {
    const typeId = await identifyImage(image.createImageSource(file.fd))
    return { uri, typeId, extension: imageExtension(typeId) }
  } finally {
    await fileIo.close(file)
  }
}

export async function savePreviewImageToAlbum(context: common.UIAbilityContext, file: PreviewImageFile): Promise<boolean> {
  const config: photoAccessHelper.PhotoCreationConfig = {
    title: `IMG_${Date.now()}`,
    fileNameExtension: file.extension,
    photoType: photoAccessHelper.PhotoType.IMAGE,
    subtype: photoAccessHelper.PhotoSubtype.DEFAULT
  }
  const targets = await photoAccessHelper.getPhotoAccessHelper(context).showAssetsCreationDialog([file.uri], [config])
  if (targets.length === 0) return false
  const source = await fileIo.open(file.uri, fileIo.OpenMode.READ_ONLY)
  try {
    const destination = await fileIo.open(targets[0], fileIo.OpenMode.WRITE_ONLY)
    try {
      await fileIo.copyFile(source.fd, destination.fd)
    } finally {
      await fileIo.close(destination)
    }
  } finally {
    await fileIo.close(source)
  }
  return true
}
