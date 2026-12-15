import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { AdaptiveBindSheetSize, withAdaptiveSheetOptions } from '../utils/AdaptiveSheetOptions'
import { getSettingsTypography, SETTINGS_SUBTITLE_LINE_HEIGHT } from './settings/SettingsTypography'
import { ImmersiveFieldSurface } from './ImmersiveFieldSurface'
import { ImmersiveButtonSurface } from './ImmersiveButtonSurface'
import { ImmersiveListSurface } from './ImmersiveListSurface'
import { fileIo, fileUri } from '@kit.CoreFileKit'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import {
  ASSISTANT_AVATAR_MODE_MODEL,
  ASSISTANT_AVATAR_MODE_IMAGE,
  ASSISTANT_AVATAR_MODE_SYMBOL,
  AssistantAvatarView,
  buildAssistantModelAvatarValue,
  buildQqAssistantAvatarUrl,
  extractQqFromAssistantAvatar,
  getAssistantAvatarInputMode,
  isQqAssistantAvatar,
  isModelAssistantAvatar,
  normalizeAssistantAvatarValue,
  sanitizeAssistantQqNumber,
} from './AssistantAvatar'
import { getAppUiState } from '../state/AppUiState'
import { generateSoftColor, TRANSPARENT_BG_COLOR } from '../utils/IconGeneratorUtils'
import { HdsSheetContainer } from './HdsSheetContainer'
import { FullGamutColorPickerSheet } from './FullGamutColorPickerSheet'

const ASSISTANT_AVATAR_MODE_QQ: string = 'qq'
const ASSISTANT_AVATAR_MODE_GALLERY: string = 'gallery'
const ASSISTANT_AVATAR_DIR: string = 'assistant_avatars'
const QUICK_AVATAR_SWATCHES: string[] = [
  '#7A68F0',
  '#4A90E2',
  '#4CC790',
  '#F59E0B',
  '#F06A6A',
  '#EC4899'
]

@ComponentV2
export struct AssistantAvatarEditorSheet {
  @Param avatarValue: string = 'AI'
  @Event $avatarValue: (value: string) => void = (_value: string) => {}
  @Param avatarColor: string = '#7A68F0'
  @Event $avatarColor: (value: string) => void = (_value: string) => {}
  @Param defaultProviderId: string = ''
  @Param defaultModelId: string = ''
  @Param defaultModelName: string = ''
  @Event onClose: () => void = () => {}
  @Local editMode: string = ASSISTANT_AVATAR_MODE_SYMBOL
  @Local textValue: string = 'AI'
  @Local linkValue: string = ''
  @Local qqAvatarValue: string = ''
  @Local qqNumberValue: string = ''
  @Local galleryValue: string = ''
  @Local tempAvatarColor: string = '#7A68F0'
  @Local showColorPicker: boolean = false
  @Local isPickingImage: boolean = false

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }

  private get neutralBorderColor(): string {
    return this.isDarkMode ? '#22FFFFFF' : '#14000000'
  }

  private get neutralDividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  aboutToAppear(): void {
    const normalized = normalizeAssistantAvatarValue(this.avatarValue)
    const normalizedLower = normalized.toLowerCase()
    this.tempAvatarColor = this.avatarColor !== '' ? this.avatarColor : this.themePrimary
    if (isModelAssistantAvatar(normalized)) {
      this.editMode = ASSISTANT_AVATAR_MODE_MODEL
      this.textValue = 'AI'
      this.linkValue = ''
      this.qqAvatarValue = ''
      this.qqNumberValue = ''
      this.galleryValue = ''
    } else if (isQqAssistantAvatar(normalized)) {
      this.editMode = ASSISTANT_AVATAR_MODE_QQ
      this.qqAvatarValue = normalized
      this.qqNumberValue = extractQqFromAssistantAvatar(normalized)
      this.textValue = 'AI'
      this.linkValue = ''
      this.galleryValue = ''
    } else if (normalizedLower.startsWith('file://')) {
      this.editMode = ASSISTANT_AVATAR_MODE_GALLERY
      this.galleryValue = normalized
      this.textValue = 'AI'
      this.linkValue = ''
      this.qqAvatarValue = ''
      this.qqNumberValue = ''
    } else if (getAssistantAvatarInputMode(normalized) === ASSISTANT_AVATAR_MODE_IMAGE) {
      this.editMode = ASSISTANT_AVATAR_MODE_IMAGE
      this.linkValue = normalized
      this.textValue = 'AI'
      this.qqAvatarValue = ''
      this.qqNumberValue = ''
      this.galleryValue = ''
    } else {
      this.editMode = ASSISTANT_AVATAR_MODE_SYMBOL
      this.textValue = normalized
      this.linkValue = ''
      this.qqAvatarValue = ''
      this.qqNumberValue = ''
      this.galleryValue = ''
    }
  }

  private getPreviewValue(): string {
    if (this.editMode === ASSISTANT_AVATAR_MODE_MODEL) {
      return buildAssistantModelAvatarValue(this.defaultProviderId, this.defaultModelId)
    }
    if (this.editMode === ASSISTANT_AVATAR_MODE_IMAGE) {
      return this.linkValue !== '' ? this.linkValue : 'AI'
    }
    if (this.editMode === ASSISTANT_AVATAR_MODE_QQ) {
      return this.qqAvatarValue !== '' ? this.qqAvatarValue : 'AI'
    }
    if (this.editMode === ASSISTANT_AVATAR_MODE_GALLERY) {
      return this.galleryValue !== '' ? this.galleryValue : this.avatarValue
    }
    return this.textValue !== '' ? this.textValue : 'AI'
  }

  private getFileExtension(uri: string): string {
    const cleanUri = uri.split('?')[0].toLowerCase()
    const dotIndex = cleanUri.lastIndexOf('.')
    if (dotIndex >= 0) {
      const ext = cleanUri.substring(dotIndex)
      if (ext === '.jpg' || ext === '.jpeg' || ext === '.png' || ext === '.webp' || ext === '.gif' ||
        ext === '.bmp') {
        return ext
      }
    }
    return '.jpg'
  }

  private ensureAvatarDirectory(baseDir: string): string {
    const dir = `${baseDir}/${ASSISTANT_AVATAR_DIR}`
    try {
      fileIo.mkdirSync(dir, true)
    } catch (error) {
      console.error('AssistantAvatarEditorSheet', `Failed to create avatar dir: ${JSON.stringify(error)}`)
    }
    return dir
  }

  private async copyPickedImageToSandbox(uri: string): Promise<string> {
    const context = this.getUIContext().getHostContext()
    if (context === undefined) {
      return ''
    }
    const dir = this.ensureAvatarDirectory(context.filesDir)
    const targetPath = `${dir}/avatar_${Date.now()}_${Math.random().toString(36).substring(2, 8)}${this.getFileExtension(uri)}`
    try {
      const srcFile = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY)
      try {
        const destFile = fileIo.openSync(targetPath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE)
        try {
          await fileIo.copyFile(srcFile.fd, destFile.fd)
        } finally {
          fileIo.closeSync(destFile)
        }
      } finally {
        fileIo.closeSync(srcFile)
      }
      return fileUri.getUriFromPath(targetPath)
    } catch (error) {
      console.error('AssistantAvatarEditorSheet', `Failed to copy picked image: ${JSON.stringify(error)}`)
      return ''
    }
  }

  private async pickGalleryImage(): Promise<void> {
    if (this.isPickingImage) {
      return
    }
    this.isPickingImage = true
    try {
      const photoSelectOptions = new photoAccessHelper.PhotoSelectOptions()
      photoSelectOptions.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
      photoSelectOptions.maxSelectNumber = 1
      const photoPicker = new photoAccessHelper.PhotoViewPicker()
      const photoSelectResult = await photoPicker.select(photoSelectOptions)
      if (photoSelectResult.photoUris.length <= 0) {
        return
      }
      const imageUri = await this.copyPickedImageToSandbox(photoSelectResult.photoUris[0])
      if (imageUri !== '') {
        this.editMode = ASSISTANT_AVATAR_MODE_GALLERY
        this.galleryValue = imageUri
        this.linkValue = ''
        this.qqAvatarValue = ''
        this.qqNumberValue = ''
      }
    } catch (error) {
      console.error('AssistantAvatarEditorSheet', `Failed to pick gallery image: ${JSON.stringify(error)}`)
    } finally {
      this.isPickingImage = false
    }
  }

  private randomQqNumber(): string {
    const length = 5 + Math.floor(Math.random() * 8)
    let result = ''
    for (let i = 0; i < length; i++) {
      if (i === 0) {
        result += (1 + Math.floor(Math.random() * 9)).toString()
      } else {
        result += Math.floor(Math.random() * 10).toString()
      }
    }
    return result
  }

  private useRandomQqAvatar(): void {
    const qqNumber = this.randomQqNumber()
    const link = buildQqAssistantAvatarUrl(qqNumber)
    this.editMode = ASSISTANT_AVATAR_MODE_QQ
    this.qqAvatarValue = link
    this.qqNumberValue = ''
    this.linkValue = ''
    this.galleryValue = ''
  }

  private useCustomQqAvatar(value: string): void {
    const qqNumber = sanitizeAssistantQqNumber(value).substring(0, 12)
    this.qqNumberValue = qqNumber
    this.qqAvatarValue = qqNumber !== '' ? buildQqAssistantAvatarUrl(qqNumber) : ''
    this.linkValue = ''
    this.galleryValue = ''
  }

  private isColorMatch(color: string): boolean {
    return this.tempAvatarColor.trim().toUpperCase() === color.trim().toUpperCase()
  }

  private confirmAvatarValue(): void {
    const nextValue = normalizeAssistantAvatarValue(this.getPreviewValue())
    const nextColor = this.tempAvatarColor !== '' ? this.tempAvatarColor : this.themePrimary
    const applyAvatarValue = this.$avatarValue
    const applyAvatarColor = this.$avatarColor
    applyAvatarValue(nextValue)
    applyAvatarColor(nextColor)
    this.onClose()
    setTimeout(() => {
      applyAvatarValue(nextValue)
      applyAvatarColor(nextColor)
    }, 30)
  }

  build() {
    HdsSheetContainer({
      title: $r('app.string.assistant_avatar_edit_title'),
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      showTrailing: true,
      trailingColor: this.themePrimary,
      fillHeight: false,
      initialFitHeight: 460,
      onBack: (): void => {
        this.onClose()
      },
      onTrailingClick: (): void => {
        this.confirmAvatarValue()
      }
    }) {
      Column({ space: 18 }) {
        // 顶部无蓝框预览区
        Stack() {
          AssistantAvatarView({
            value: this.getPreviewValue(),
            color: this.tempAvatarColor,
            avatarSize: 88,
            radius: 26,
            fontSize: 40,
            modelProviderId: this.defaultProviderId,
            modelId: this.defaultModelId,
            modelName: this.defaultModelName
          })
        }
        .width(88)
        .height(88)
        .borderRadius(26)
        .shadow({
          radius: 20,
          color: this.isDarkMode ? '#40000000' : '#1A000000',
          offsetX: 0,
          offsetY: 6
        })
        .alignSelf(ItemAlign.Center)

        // 单行分段模式切换栏（沉浸光感交互按钮）
        ImmersiveListSurface({ isImmersive: true, cornerRadius: 18 }) {
          Row({ space: 4 }) {
            this.SourceTab(ASSISTANT_AVATAR_MODE_SYMBOL, $r('sys.symbol.textformat'),
              $r('app.string.assistant_avatar_source_text'))
            this.SourceTab(ASSISTANT_AVATAR_MODE_MODEL, $r('sys.symbol.AI_model'),
              $r('app.string.assistant_avatar_source_model'))
            this.SourceTab(ASSISTANT_AVATAR_MODE_IMAGE, $r('sys.symbol.link'),
              $r('app.string.assistant_avatar_source_link'))
            this.SourceTab(ASSISTANT_AVATAR_MODE_QQ, $r('sys.symbol.person'),
              $r('app.string.assistant_avatar_type_qq'))
            this.SourceTab(ASSISTANT_AVATAR_MODE_GALLERY, $r('sys.symbol.ohos_photo'),
              $r('app.string.assistant_avatar_source_gallery'))
          }
          .width('100%')
          .padding(4)
          .borderRadius(18)
          .backgroundColor(Color.Transparent)
        }

        // 当前模式配置面板（沉浸光感卡片）
        if (this.editMode === ASSISTANT_AVATAR_MODE_SYMBOL) {
          this.TextAvatarPanel()
        } else if (this.editMode === ASSISTANT_AVATAR_MODE_MODEL) {
          this.ModelAvatarPanel()
        } else if (this.editMode === ASSISTANT_AVATAR_MODE_IMAGE) {
          this.LinkAvatarPanel()
        } else if (this.editMode === ASSISTANT_AVATAR_MODE_QQ) {
          this.QqAvatarPanel()
        } else {
          this.GalleryAvatarPanel()
        }

        // 独立宿主节点：全色域背景色选择器
        Column()
          .width(0)
          .height(0)
          .bindSheet($$this.showColorPicker, this.ColorPickerSheet(), withAdaptiveSheetOptions({
            height: SheetSize.FIT_CONTENT,
            dragBar: true,
            showClose: false,
            backgroundColor: Color.Transparent,
            systemMaterial: createAppImmersiveMaterial(),
            preferType: SheetType.BOTTOM,
            onDisappear: () => {
              this.showColorPicker = false
            }
          }, AdaptiveBindSheetSize.COMPACT))
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 10, bottom: 26 })
    }
  }

  @Builder
  private SourceTab(mode: string, icon: Resource, label: ResourceStr) {
    Stack({ alignContent: Alignment.TopStart }) {
      ImmersiveButtonSurface({
        materialFactory: () => (createAppImmersiveMaterial({
          materialColor: this.editMode === mode ? this.themePrimary : Color.Transparent,
          applyShadow: false,
          interactive: true,
          lightEffect: { color: undefined }
        })),
        fallbackShadow: false,
        cornerRadius: 14
      }) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          Column({ space: 3 }) {
            SymbolGlyph(icon)
              .fontSize(15)
              .fontColor([this.editMode === mode ? Color.White : $r('app.color.text_secondary')])
            Text(label)
              .fontSize(11)
              .fontWeight(this.editMode === mode ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.editMode === mode ? Color.White : $r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .height(48)
        .padding(0)
        .borderRadius(14)
        .backgroundColor(Color.Transparent)
        .onClick(() => {
          this.editMode = mode
          if (mode === ASSISTANT_AVATAR_MODE_SYMBOL && this.textValue === '') {
            this.textValue = 'AI'
          }
        })
      }
    }
    .layoutWeight(1)
    .height(48)
    .clip(false)
  }

  @Builder
  private TextAvatarPanel() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: 20 }) {
      Column({ space: 14 }) {
        Column({ space: 8 }) {
          Text($r('app.string.assistant_avatar_text_label'))
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')

          ImmersiveFieldSurface({ cornerRadius: 14 }) {
            TextInput({ text: this.textValue, placeholder: $r('app.string.assistant_avatar_text_placeholder') })
              .width('100%')
              .height(44)
              .maxLength(8)
              .fontSize(15)
              .fontColor($r('app.color.text_primary'))
              .placeholderColor($r('app.color.text_tertiary'))
              .backgroundColor(Color.Transparent)
              .borderRadius(14)
              .padding({ left: 14, right: 14 })
              .onChange((text: string) => {
                this.textValue = text
              })
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Divider()
          .color(this.neutralDividerColor)

        Column({ space: 12 }) {
          Row({ space: 10 }) {
            if (this.tempAvatarColor === TRANSPARENT_BG_COLOR) {
              Column() {
                Text($r('app.string.icon_none'))
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_tertiary'))
              }
              .width(36)
              .height(36)
              .borderRadius(10)
              .backgroundColor(Color.Transparent)
              .border({ width: 1, color: this.neutralBorderColor })
              .justifyContent(FlexAlign.Center)
            } else {
              Column()
                .width(36)
                .height(36)
                .borderRadius(10)
                .backgroundColor(this.tempAvatarColor)
                .border({ width: 1, color: this.neutralBorderColor })
            }

            Column({ space: 2 }) {
              Text($r('app.string.assistant_avatar_background_color'))
                .fontSize(13.5)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Text(this.tempAvatarColor === TRANSPARENT_BG_COLOR ? $r('app.string.icon_transparent_hint') :
                this.tempAvatarColor.toUpperCase())
                .fontSize(12)
                .fontColor($r('app.color.text_tertiary'))
                .maxLines(1)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            // 随机颜色（沉浸光感按钮）
            Stack({ alignContent: Alignment.TopStart }) {
              ImmersiveButtonSurface({
                materialFactory: () => (createAppImmersiveMaterial({
                  materialColor: Color.Transparent,
                  applyShadow: false,
                  interactive: true,
                  lightEffect: { color: undefined }
                })),
                fallbackShadow: false,
                cornerRadius: 17
              }) {
                Button({ type: ButtonType.Circle, stateEffect: false }) {
                  SymbolGlyph($r('sys.symbol.wand_and_stars'))
                    .fontSize(15)
                    .fontColor([$r('app.color.text_primary')])
                }
                .width(34)
                .height(34)
                .padding(0)
                .backgroundColor(Color.Transparent)
                .borderRadius(17)
                .onClick(() => {
                  this.tempAvatarColor = generateSoftColor()
                })
              }
            }
            .width(34)
            .height(34)
            .clip(false)

            // 打开全色域调色盘（沉浸光感按钮）
            Stack({ alignContent: Alignment.TopStart }) {
              ImmersiveButtonSurface({
                materialFactory: () => (createAppImmersiveMaterial({
                  materialColor: Color.Transparent,
                  applyShadow: false,
                  interactive: true,
                  lightEffect: { color: undefined }
                })),
                fallbackShadow: false,
                cornerRadius: 17
              }) {
                Button({ type: ButtonType.Normal, stateEffect: false }) {
                  Row({ space: 4 }) {
                    SymbolGlyph($r('sys.symbol.paintbrush_pointed_waveform'))
                      .fontSize(13)
                      .fontColor([this.themePrimary])
                    Text($r('app.string.icon_select_color'))
                      .fontSize(12.5)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.themePrimary)
                  }
                  .alignItems(VerticalAlign.Center)
                }
                .height(34)
                .padding({ left: 12, right: 12 })
                .borderRadius(17)
                .backgroundColor(Color.Transparent)
                .onClick(() => {
                  this.showColorPicker = true
                })
              }
            }
            .height(34)
            .clip(false)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          // 快捷推荐色圆点 + 无背景 + 更多入口
          Row({ space: 8 }) {
            Column() {
              Text($r('app.string.icon_none'))
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.tempAvatarColor === TRANSPARENT_BG_COLOR ? this.themePrimary :
                  $r('app.color.text_tertiary'))
            }
            .width(28)
            .height(28)
            .borderRadius(14)
            .backgroundColor(Color.Transparent)
            .border({
              width: this.tempAvatarColor === TRANSPARENT_BG_COLOR ? 2 : 1,
              color: this.tempAvatarColor === TRANSPARENT_BG_COLOR ? this.themePrimary : this.neutralBorderColor
            })
            .justifyContent(FlexAlign.Center)
            .onClick(() => {
              this.tempAvatarColor = TRANSPARENT_BG_COLOR
            })

            ForEach(QUICK_AVATAR_SWATCHES, (color: string) => {
              Stack() {
                Column()
                  .width(28)
                  .height(28)
                  .borderRadius(14)
                  .backgroundColor(color)
                  .border({
                    width: this.isColorMatch(color) ? 2 : 1,
                    color: this.isColorMatch(color) ? this.themePrimary : this.neutralBorderColor
                  })

                if (this.isColorMatch(color)) {
                  SymbolGlyph($r('sys.symbol.checkmark'))
                    .fontSize(12)
                    .fontColor([Color.White])
                }
              }
              .width(28)
              .height(28)
              .onClick(() => {
                this.tempAvatarColor = color
              })
            }, (color: string) => color)

            Blank().layoutWeight(1)

            Stack({ alignContent: Alignment.TopStart }) {
              ImmersiveButtonSurface({
                materialFactory: () => (createAppImmersiveMaterial({
                  materialColor: Color.Transparent,
                  applyShadow: false,
                  interactive: true,
                  lightEffect: { color: undefined }
                })),
                fallbackShadow: false,
                cornerRadius: 14
              }) {
                Button({ type: ButtonType.Circle, stateEffect: false }) {
                  SymbolGlyph($r('sys.symbol.chevron_right'))
                    .fontSize(13)
                    .fontColor([$r('app.color.text_secondary')])
                }
                .width(28)
                .height(28)
                .padding(0)
                .borderRadius(14)
                .backgroundColor(Color.Transparent)
                .onClick(() => {
                  this.showColorPicker = true
                })
              }
            }
            .width(28)
            .height(28)
            .clip(false)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .backgroundColor(Color.Transparent)
    }
  }

  @Builder
  private ModelAvatarPanel() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: 20 }) {
      Column({ space: 10 }) {
        Row({ space: 10 }) {
          Row() {
            SymbolGlyph($r('sys.symbol.AI_model'))
              .fontSize(18)
              .fontColor([this.themePrimary])
          }
          .width(36)
          .height(36)
          .borderRadius(10)
          .backgroundColor(this.themePrimaryLight)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)

          Column({ space: 2 }) {
            Text(this.defaultModelName !== '' ? this.defaultModelName :
              $r('app.string.assistant_avatar_model_missing'))
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.defaultModelName !== '' ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text($r('app.string.assistant_avatar_model_hint'))
              .fontSize(12)
              .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
              .fontColor($r('app.color.text_tertiary'))
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .backgroundColor(Color.Transparent)
    }
  }

  @Builder
  private LinkAvatarPanel() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: 20 }) {
      Column({ space: 8 }) {
        Text($r('app.string.assistant_avatar_link_label'))
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')

        ImmersiveFieldSurface({ cornerRadius: 14 }) {
          Row({ space: 8 }) {
            TextInput({ text: this.linkValue, placeholder: $r('app.string.assistant_avatar_link_placeholder') })
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .fontColor($r('app.color.text_primary'))
              .placeholderColor($r('app.color.text_tertiary'))
              .backgroundColor(Color.Transparent)
              .padding({ left: 14, right: 8 })
              .onChange((text: string) => {
                this.linkValue = text
              })

            if (this.linkValue !== '') {
              Row() {
                SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
                  .fontSize(16)
                  .fontColor([$r('app.color.text_tertiary')])
              }
              .width(34)
              .height(34)
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.linkValue = ''
              })
            }
          }
          .width('100%')
          .height(44)
          .borderRadius(14)
          .backgroundColor(Color.Transparent)
          .alignItems(VerticalAlign.Center)
        }
      }
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .backgroundColor(Color.Transparent)
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  private QqAvatarPanel() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: 20 }) {
      Column({ space: 8 }) {
        Text($r('app.string.assistant_avatar_qq_number'))
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')

        Row({ space: 10 }) {
          ImmersiveFieldSurface({ cornerRadius: 14, layoutWeightValue: 1 }) {
            TextInput({ text: this.qqNumberValue, placeholder: $r('app.string.assistant_avatar_qq_placeholder') })
              .width('100%')
              .height(44)
              .maxLength(12)
              .fontSize(14)
              .fontColor($r('app.color.text_primary'))
              .placeholderColor($r('app.color.text_tertiary'))
              .backgroundColor(Color.Transparent)
              .borderRadius(14)
              .padding({ left: 14, right: 14 })
              .onChange((text: string) => {
                this.useCustomQqAvatar(text)
              })
          }

          Stack({ alignContent: Alignment.TopStart }) {
            ImmersiveButtonSurface({
              materialFactory: () => (createAppImmersiveMaterial({
                materialColor: Color.Transparent,
                applyShadow: false,
                interactive: true,
                lightEffect: { color: undefined }
              })),
              fallbackShadow: false,
              cornerRadius: 14
            }) {
              Button({ type: ButtonType.Normal, stateEffect: false }) {
                Row({ space: 5 }) {
                  SymbolGlyph($r('sys.symbol.wand_and_stars'))
                    .fontSize(14)
                    .fontColor([this.themePrimary])
                  Text($r('app.string.assistant_avatar_random_qq'))
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.themePrimary)
                }
                .alignItems(VerticalAlign.Center)
              }
              .height(44)
              .padding({ left: 14, right: 14 })
              .borderRadius(14)
              .backgroundColor(Color.Transparent)
              .onClick(() => {
                this.useRandomQqAvatar()
              })
            }
          }
          .height(44)
          .clip(false)
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .backgroundColor(Color.Transparent)
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  private GalleryAvatarPanel() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: 20 }) {
      Column({ space: 12 }) {
        Text($r('app.string.assistant_avatar_gallery_hint'))
          .fontSize(13)
          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')

        Stack({ alignContent: Alignment.TopStart }) {
          ImmersiveButtonSurface({
            materialFactory: () => (createAppImmersiveMaterial({
              materialColor: this.themePrimary,
              applyShadow: false,
              interactive: true,
              lightEffect: { color: undefined }
            })),
            fallbackShadow: false,
            cornerRadius: 23
          }) {
            Button({ type: ButtonType.Normal, stateEffect: false }) {
              Row({ space: 8 }) {
                SymbolGlyph($r('sys.symbol.ohos_photo'))
                  .fontSize(17)
                  .fontColor([Color.White])
                Text(this.isPickingImage ? $r('app.string.loading') : $r('app.string.assistant_avatar_pick_gallery'))
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
              }
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .height(46)
            .borderRadius(23)
            .backgroundColor(Color.Transparent)
            .hitTestBehavior(this.isPickingImage ? HitTestMode.None : HitTestMode.Block)
            .onClick(() => {
              this.pickGalleryImage()
            })
          }
        }
        .width('100%')
        .height(46)
        .opacity(this.isPickingImage ? 0.55 : 1)
        .clip(false)
      }
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .backgroundColor(Color.Transparent)
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  private ColorPickerSheet() {
    FullGamutColorPickerSheet({
      initialColor: this.tempAvatarColor,
      allowTransparent: true,
      onCancel: (): void => {
        this.showColorPicker = false
      },
      onConfirm: (color: string): void => {
        this.tempAvatarColor = color
        this.showColorPicker = false
      }
    })
  }
}
