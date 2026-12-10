import { getReasoningLevelLabel } from '../utils/ReasoningLevelText'
import {
  APP_MENU_BORDER_RADIUS,
  APP_MENU_FONT_SIZE,
  createMenuSymbolIcon,
  getAppMenuOptions
} from '../utils/WrappedMaterialSupport'
import { getCinzelFontFamily } from '../utils/ChatSerifFontUtils'
import { ImmersiveFieldSurface } from './ImmersiveFieldSurface'
/**
 * 编辑消息半模态面板组件（重构版）
 * 支持完整输入功能：联网查询状态展示、推理开关、附件管理
 */

import { ReasoningLevel, MessageAttachment, AttachmentType } from '../models/ChatModels'
import { FileIcon } from './FileIcon'
import { getAppUiState } from '../state/AppUiState'
import { ReasoningControlMode } from '../services/ProviderCompatibilityRegistry'

@ComponentV2
export struct EditMessageSheet {
  @Param editText: string = ''
  @Event $editText: (value: string) => void = () => {}
  @Param attachments: MessageAttachment[] = []
  @Event $attachments: (value: MessageAttachment[]) => void = () => {}
  @Param hasSelectedTools: boolean = false
  @Param reasoningAvailable: boolean = false
  @Param reasoningControlMode: ReasoningControlMode = ReasoningControlMode.NONE
  @Param reasoningOptions: string[] = []
  @Param reasoningLevel: string = ReasoningLevel.OFF
  @Event $reasoningLevel: (value: string) => void = () => {}
  @Param isUserMessage: boolean = true
  // 原始内容（用于判断是否有修改）
  originalContent: string = ''
  originalAttachments: MessageAttachment[] = []

  // 回调
  @Event onSaveAndSend: () => void = () => {}
  @Event onSave: () => void = () => {}
  @Event onClose: () => void = () => {}
  @Event onAttachmentClick: () => void = () => {}
  @Event onDeleteAttachment: (index: number) => void = () => {}

  // 内部状态
  @Local private iconTrigger: number = 0
  @Local private sendBtnPressed: boolean = false
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get themeAiBubble(): string {
    return getAppUiState().themeAiBubble
  }

  private get themeDivider(): string {
    return getAppUiState().themeDivider
  }

  private withAlpha(color: string, alphaHex: string): string {
    if (color.startsWith('#') && color.length === 7) {
      return `#${alphaHex}${color.slice(1)}`
    }
    if (color.startsWith('#') && color.length === 9) {
      return `#${alphaHex}${color.slice(3)}`
    }
    return color
  }

  build() {
    Column() {
      // 顶部工具栏（联网查询 + 推理）
      this.Toolbar()

      // 编辑区域
      ImmersiveFieldSurface({ cornerRadius: 16, fillHeight: true, layoutWeightValue: 1 }) {
        TextArea({ text: this.editText, placeholder: $r('app.string.edit_message_placeholder') })
          .width('100%')
          .height('100%')
          .backgroundColor(Color.Transparent)
          .borderRadius(16)
          .padding(12)
          .fontSize(16)
          .onChange((value: string) => {
            this.$editText(value)
          })
      }

      // 附件预览区域
      if (this.attachments.length > 0) {
        this.AttachmentPreview()
      }

      // 底部输入栏（模型图标 + 附件按钮 + 保存按钮）
      this.BottomBar()
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.background'))
  }

  @Builder
  Toolbar() {
    Row() {
      if (this.hasSelectedTools) {
        Row() {
          SymbolGlyph($r('sys.symbol.gearshape'))
            .fontSize(14)
            .fontColor([Color.White])
          Text('工具')
            .fontSize(13)
            .fontColor(Color.White)
            .margin({ left: 4 })
        }
        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .borderRadius(16)
        .backgroundColor(this.withAlpha(this.themeAiBubble, '33'))
        .backdropBlur(16)
        .border({ width: 0.5, color: this.themePrimary })
      }

      if (this.reasoningAvailable) {
        // 推理控制按钮
        Row() {
          SymbolGlyph($r('sys.symbol.lightbulb'))
            .fontSize(14)
            .fontColor([this.isReasoningEnabled() ? Color.White : $r('app.color.text_secondary')])
          Text($r('app.string.chat_toolbar_reasoning'))
            .fontSize(13)
            .fontColor(this.isReasoningEnabled() ? Color.White : $r('app.color.text_secondary'))
            .margin({ left: 4 })
          Text(this.getReasoningLevelText(this.reasoningLevel))
            .fontFamily(getCinzelFontFamily())
            .fontSize(11)
            .fontColor(this.isReasoningEnabled() ? Color.White : $r('app.color.text_secondary'))
            .margin({ left: 6 })
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(10)
            .fontColor([this.isReasoningEnabled() ? Color.White : $r('app.color.text_secondary')])
            .margin({ left: 2 })
        }
        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .borderRadius(16)
        .backgroundColor(this.withAlpha(this.themeAiBubble, '33'))
        .backdropBlur(16)
        .border({
          width: 0.5,
          color: this.isReasoningEnabled() ? this.themePrimary : this.themeDivider
        })
        .margin({ left: this.hasSelectedTools ? 8 : 0 })
        .animation({ duration: 200, curve: Curve.EaseOut })
        .bindMenu(this.ReasoningMenuBuilder(), getAppMenuOptions({
          placement: Placement.BottomLeft,
          offset: { x: 0, y: 8 }
        }))
      }

      Blank()

      Button() {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(16)
          .fontColor([Color.White])
      }
      .type(ButtonType.Circle)
      .width(32)
      .height(32)
      .backgroundColor(this.themePrimary)
      .onClick(() => this.onSave())
    }
    .width('100%')
    .height(48)
    .padding({ left: 12, right: 12 })
  }

  private isReasoningEnabled(): boolean {
    return this.reasoningLevel !== ReasoningLevel.OFF
  }

  private getReasoningLevelText(level: string): ResourceStr {
    return getReasoningLevelLabel(level, this.reasoningOptions[0] === ReasoningLevel.AUTO ||
      this.reasoningControlMode === ReasoningControlMode.LOW_HIGH_MAX)
  }

  @Builder
  private ReasoningMenuBuilder() {
    Menu() {
      ForEach(this.reasoningOptions, (level: string) => {
        this.ReasoningMenuItem(level)
      }, (level: string) => level)
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  @Builder
  private ReasoningMenuItem(level: string) {
    MenuItem({
      content: this.getReasoningLevelText(level),
      symbolEndIcon: this.reasoningLevel === level
        ? createMenuSymbolIcon($r('sys.symbol.checkmark'), getAppUiState().themePrimary)
        : undefined
    })
      .contentFont({ size: APP_MENU_FONT_SIZE, weight: FontWeight.Medium, family: getCinzelFontFamily() })
      .contentFontColor(this.reasoningLevel === level ? getAppUiState().themePrimary : $r('sys.color.font_primary'))
      .onClick(() => {
        this.$reasoningLevel(level)
      })
  }

  @Builder
  AttachmentPreview() {
    Scroll() {
      Row() {
        ForEach(this.attachments, (attachment: MessageAttachment, index: number) => {
          this.AttachmentItem(attachment, index)
        })
      }
      .justifyContent(FlexAlign.Start)
      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
    }
    .width('100%')
    .height(80)
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
  }

  @Builder
  AttachmentItem(attachment: MessageAttachment, index: number) {
    Stack({ alignContent: Alignment.TopEnd }) {
      // 图片或文件预览
      Column() {
        if (attachment.type === AttachmentType.IMAGE) {
          // 图片附件 - 使用与 ChatInputBar 和 MessageBubble 相同的加载逻辑
          if (attachment.filePath !== '') {
            Image('file://' + attachment.filePath)
              .width(64)
              .height(64)
              .objectFit(ImageFit.Cover)
              .borderRadius(8)
          } else if (attachment.base64Data !== '') {
            Image(`data:${attachment.mimeType};base64,${attachment.base64Data}`)
              .width(64)
              .height(64)
              .objectFit(ImageFit.Cover)
              .borderRadius(8)
          }
        } else {
          // 文件附件
          Column() {
            FileIcon({ fileName: attachment.name, mimeType: attachment.mimeType, iconSize: 24 })
            Text(this.getFileExtension(attachment.name))
              .fontSize(10)
              .fontColor($r('app.color.text_secondary'))
              .margin({ top: 4 })
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width(64)
          .height(64)
          .backgroundColor($r('app.color.surface'))
          .borderRadius(8)
          .justifyContent(FlexAlign.Center)
        }
      }

      // 删除按钮
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(10)
          .fontColor([Color.White])
      }
      .width(20)
      .height(20)
      .backgroundColor('rgba(0, 0, 0, 0.5)')
      .margin({ top: -4, right: -4 })
      .onClick(() => {
        this.onDeleteAttachment(index)
      })
    }
    .margin({ right: 8 })
  }

  // 获取文件扩展名
  private getFileExtension(fileName: string): string {
    const lastDotIndex = fileName.lastIndexOf('.')
    if (lastDotIndex > 0 && lastDotIndex < fileName.length - 1) {
      return fileName.substring(lastDotIndex + 1).toUpperCase()
    }
    return 'FILE'
  }

  @Builder
  BottomBar() {
    Row() {
      // 附件按钮
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.plus'))
          .fontSize(20)
          .fontColor([$r('app.color.text_secondary')])
      }
      .width(40)
      .height(40)
      .backgroundColor(Color.Transparent)
      .onClick(() => this.onAttachmentClick())

      Blank()

      // 保存并发送按钮（仅用户消息）
      if (this.isUserMessage) {
        Button({ type: ButtonType.Capsule }) {
          Text($r('app.string.save_and_send'))
            .fontSize(14)
            .fontColor(Color.White)
        }
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        .backgroundColor(this.themePrimary)
        .onClick(() => this.onSaveAndSend())
      }
    }
    .width('100%')
    .height(56)
    .padding({ left: 8, right: 16 })
  }
}
