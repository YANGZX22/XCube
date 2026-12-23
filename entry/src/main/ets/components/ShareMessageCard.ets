/**
 * 分享对话长图：编辑排版风格。
 * 一张纸、衬线标题、发丝分隔线、无气泡/无渐变/无标签，靠字号与留白建立层级。
 */
import { getSkillService } from '../services/SkillService'
import { splitSkillReference } from '../utils/SlashCommandUtils'
import { SkillMentionSpans } from './chat/SkillMentionSpans'
import { getAnnotatedDisplayText, pickLocalizedText } from '../utils/LocalizedTextUtils'
import { stripMarkdownForPreview, stripMarkdownToPlainText } from '../utils/ChatSessionDisplayHelper'
import { ensureSharedSourceHanSerifSC } from '../utils/ChatSerifFontUtils'
import { FileIcon } from './FileIcon'
import { ChatMessage, MessageRole, MessageAttachment, AttachmentType } from '../models/ChatModels'
import { getCachedModelIconPath, buildIconResourcePath, resolveShareModelIdentity } from '../utils/ProviderIconUtils'
import { ChatMarkdownRenderer } from './ChatMarkdownRenderer'
import { getAppUiState } from '../state/AppUiState'

export function getSharePaperColor(isDark: boolean): string {
  return isDark ? '#161615' : '#FBFAF7'
}

export function getShareInkColor(isDark: boolean): string {
  return isDark ? '#ECEAE4' : '#1C1B19'
}

export function getShareMutedInk(isDark: boolean): string {
  return isDark ? '#8E8B84' : '#8A867E'
}

export function getShareHairline(isDark: boolean): string {
  return isDark ? '#2A2926' : '#E6E3DC'
}

@ComponentV2
export struct ShareMessageCard {
  @Param messages: ChatMessage[] = []
  @Param conversationTitle: string = ''
  @Param includeReasoning: boolean = false
  @Param appName: string = 'XCube'
  @Param currentModelId: string = ''
  @Param iconRenderVersion: number = 0
  // 预览时带圆角与发丝描边；导出长图时铺满纸张，避免 PNG 透明圆角
  @Param framed: boolean = true

  private serifFamily: string = ensureSharedSourceHanSerifSC()

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get ink(): string {
    return getShareInkColor(this.isDarkMode)
  }

  private get muted(): string {
    return getShareMutedInk(this.isDarkMode)
  }

  private get hairline(): string {
    return getShareHairline(this.isDarkMode)
  }

  private get accent(): string {
    return getAppUiState().themePrimary
  }

  private resolveHeadline(): string {
    const trimmed = this.conversationTitle.trim()
    if (trimmed !== '' && trimmed !== '新对话' && trimmed !== 'New Chat') {
      return trimmed
    }
    for (let i = 0; i < this.messages.length; i++) {
      if (this.messages[i].role === MessageRole.USER) {
        const preview = stripMarkdownForPreview(this.messages[i].content)
        if (preview !== '') {
          return preview.length > 40 ? `${preview.substring(0, 40)}…` : preview
        }
      }
    }
    return pickLocalizedText('一段对话', 'A Conversation')
  }

  private resolveTimestamp(): number {
    for (let i = this.messages.length - 1; i >= 0; i--) {
      if (this.messages[i].timestamp > 0) {
        return this.messages[i].timestamp
      }
    }
    return Date.now()
  }

  private resolveMetaLine(): string {
    const date = this.formatDate(this.resolveTimestamp())
    let turns = 0
    for (let i = 0; i < this.messages.length; i++) {
      if (this.messages[i].role === MessageRole.USER) {
        turns++
      }
    }
    const turnText = turns > 0 ? pickLocalizedText(`${turns} 轮问答`, `${turns} exchanges`) : ''
    return turnText !== '' ? `${date}  ·  ${turnText}` : date
  }

  private getModelIconResource(message: ChatMessage): string {
    const version = this.iconRenderVersion
    const id = resolveShareModelIdentity(message.modelId, this.currentModelId, message.modelName)
    if (id === '' || version < 0) {
      return ''
    }
    const path = getCachedModelIconPath(id)
    return path !== '' ? buildIconResourcePath(path) : ''
  }

  private getModelName(message: ChatMessage): string {
    const name = message.modelName.trim()
    if (name !== '') {
      return name
    }
    const fallback = this.currentModelId.trim()
    return fallback !== '' ? fallback : 'Assistant'
  }

  private isFirstOfTurn(index: number): boolean {
    return index > 0 && this.messages[index].role === MessageRole.USER
  }

  build() {
    Column() {
      // 页眉
      Column() {
        Text(this.resolveMetaLine())
          .fontSize(11)
          .letterSpacing(0.6)
          .fontColor(this.muted)
          .width('100%')

        Text(this.resolveHeadline())
          .fontFamily(this.serifFamily)
          .fontSize(25)
          .fontWeight(FontWeight.Bold)
          .lineHeight(35)
          .fontColor(this.ink)
          .width('100%')
          .margin({ top: 10 })

        Row()
          .width(28)
          .height(2)
          .backgroundColor(this.accent)
          .margin({ top: 18 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 28, right: 28, top: 34, bottom: 8 })

      // 正文
      Column() {
        ForEach(this.messages, (message: ChatMessage, index: number) => {
          Column() {
            if (this.isFirstOfTurn(index)) {
              Divider()
                .strokeWidth(0.5)
                .color(this.hairline)
                .margin({ top: 30, bottom: 30 })
            }
            if (message.role === MessageRole.USER) {
              this.UserBlock(message)
            } else {
              this.AssistantBlock(message, index > 0 && this.messages[index - 1].role === MessageRole.USER)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }, (message: ChatMessage) => message.id)
      }
      .width('100%')
      .padding({ left: 28, right: 28, top: 22, bottom: 36 })

      // 页脚
      Column() {
        Divider().strokeWidth(0.5).color(this.hairline)
        Row() {
          Image($r('app.media.app_icon'))
            .width(16)
            .height(16)
            .borderRadius(4)
            .syncLoad(true)
          Text(this.appName)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.ink)
            .margin({ left: 7 })
          Blank()
          Text(this.formatDate(Date.now()))
            .fontSize(11)
            .fontColor(this.muted)
        }
        .width('100%')
        .padding({ top: 16, bottom: 22 })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: 28, right: 28 })
    }
    .width('100%')
    .backgroundColor(getSharePaperColor(this.isDarkMode))
    .borderRadius(this.framed ? 18 : 0)
    .border(this.framed ? { width: 0.5, color: this.hairline } : { width: 0 })
    .clip(true)
  }

  @Builder
  UserBlock(message: ChatMessage) {
    Column() {
      if (message.hasAttachments()) {
        this.Attachments(message)
      }
      if (message.content.trim().length > 0) {
        Text() {
          SkillMentionSpans({
            content: message.content,
            reference: splitSkillReference(message.content, getSkillService().referenceCommands),
            accent: this.accent
          })
        }
        .fontFamily(this.serifFamily)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .lineHeight(27)
        .fontColor(this.ink)
        .width('100%')
      }
      if (message.replyAnnotations.length > 0) {
        Text(getAnnotatedDisplayText('', message.replyAnnotations.length))
          .fontSize(11)
          .fontColor(this.muted)
          .margin({ top: 6 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 14 })
    .border({ width: { left: 2 }, color: { left: this.accent } })
  }

  @Builder
  AssistantBlock(message: ChatMessage, followsQuestion: boolean) {
    Column() {
      Row() {
        if (this.getModelIconResource(message) !== '') {
          Image(this.getModelIconResource(message))
            .width(13)
            .height(13)
            .objectFit(ImageFit.Contain)
            .syncLoad(true)
            .margin({ right: 6 })
        }
        Text(this.getModelName(message))
          .fontSize(11)
          .letterSpacing(0.4)
          .fontColor(this.muted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(VerticalAlign.Center)
      .margin({ top: followsQuestion ? 22 : 14, bottom: 10 })

      if (this.includeReasoning && message.reasoningContent.trim().length > 0) {
        Text(stripMarkdownToPlainText(message.reasoningContent))
          .fontSize(12.5)
          .lineHeight(20)
          .fontColor(this.muted)
          .width('100%')
          .padding({ left: 12 })
          .border({ width: { left: 1 }, color: { left: this.hairline } })
          .margin({ bottom: 14 })
      }

      if (message.hasAttachments()) {
        this.Attachments(message)
      }

      if (message.content.trim().length > 0) {
        ChatMarkdownRenderer({
          useRichBlockMaterial: false,
          forceLvRenderer: true,
          syncRender: !this.framed,
          disableSelection: true,
          content: message.content,
          isInputEnded: true,
          incrementalAnalysis: false,
          chatFontSize: 15,
          textColorOverride: this.ink,
          titleColorOverride: this.ink,
          themeRenderKey: `share_${message.id}_${this.isDarkMode ? 'd' : 'l'}`,
          showCodeFullScreen: false
        })
          .width('100%')
          .backgroundColor(Color.Transparent)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  Attachments(message: ChatMessage) {
    Column({ space: 8 }) {
      ForEach(message.attachments, (attachment: MessageAttachment) => {
        if (attachment.type === AttachmentType.IMAGE) {
          if (attachment.filePath !== '') {
            Image('file://' + attachment.filePath)
              .constraintSize({ maxWidth: '100%', maxHeight: 260 })
              .objectFit(ImageFit.Contain)
              .borderRadius(6)
              .syncLoad(true)
          } else if (attachment.base64Data !== '') {
            Image(`data:${attachment.mimeType};base64,${attachment.base64Data}`)
              .constraintSize({ maxWidth: '100%', maxHeight: 260 })
              .objectFit(ImageFit.Contain)
              .borderRadius(6)
              .syncLoad(true)
          }
        } else {
          Row({ space: 8 }) {
            FileIcon({ fileName: attachment.name, mimeType: attachment.mimeType, iconSize: 16, synchronousLoad: true })
            Text(attachment.name)
              .fontSize(12.5)
              .fontColor(this.muted)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ top: 8, bottom: 8 })
          .border({ width: { top: 0.5, bottom: 0.5 }, color: this.hairline })
        }
      }, (attachment: MessageAttachment) => attachment.id || attachment.filePath)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ bottom: 10 })
  }

  private formatDate(timestamp: number): string {
    const date = new Date(timestamp)
    const month = (date.getMonth() + 1).toString().padStart(2, '0')
    const day = date.getDate().toString().padStart(2, '0')
    return `${date.getFullYear()}.${month}.${day}`
  }
}

@Builder
export function ShareMessageCardBuilder(messages: ChatMessage[], appName: string) {
  ShareMessageCard({
    messages: messages,
    appName: appName
  })
}
