/**
 * Canvas 文稿长图：与对话长图同一套编辑排版语言。
 */
import { ChatMarkdownRenderer } from './ChatMarkdownRenderer'
import { getAppUiState } from '../state/AppUiState'
import { ensureSharedSourceHanSerifSC } from '../utils/ChatSerifFontUtils'
import { getShareHairline, getShareInkColor, getShareMutedInk, getSharePaperColor } from './ShareMessageCard'

@ComponentV2
export struct ShareDocumentCard {
  @Param title: string = 'Canvas'
  @Param content: string = ''
  @Param updatedAt: number = 0
  @Param appName: string = 'XCube'
  @Param framed: boolean = true

  private serifFamily: string = ensureSharedSourceHanSerifSC()

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  build() {
    Column() {
      Column() {
        Text(`Canvas  ·  ${this.formatDate(this.updatedAt > 0 ? this.updatedAt : Date.now())}`)
          .fontSize(11)
          .letterSpacing(0.6)
          .fontColor(getShareMutedInk(this.isDarkMode))
          .width('100%')

        Text(this.resolveTitle())
          .fontFamily(this.serifFamily)
          .fontSize(26)
          .fontWeight(FontWeight.Bold)
          .lineHeight(36)
          .fontColor(getShareInkColor(this.isDarkMode))
          .width('100%')
          .margin({ top: 10 })

        Row()
          .width(28)
          .height(2)
          .backgroundColor(getAppUiState().themePrimary)
          .margin({ top: 18 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 28, right: 28, top: 34, bottom: 8 })

      if (this.content.trim() !== '') {
        Column() {
          ChatMarkdownRenderer({
            useRichBlockMaterial: false,
            forceLvRenderer: true,
            syncRender: !this.framed,
            disableSelection: true,
            content: this.content,
            isInputEnded: true,
            incrementalAnalysis: false,
            chatFontSize: 15,
            textColorOverride: getShareInkColor(this.isDarkMode),
            titleColorOverride: getShareInkColor(this.isDarkMode),
            themeRenderKey: `canvas-share-${this.updatedAt}-${this.isDarkMode ? 'd' : 'l'}`,
            showCodeFullScreen: false
          })
            .width('100%')
            .backgroundColor(Color.Transparent)
        }
        .width('100%')
        .padding({ left: 28, right: 28, top: 22, bottom: 36 })
      }

      Column() {
        Divider().strokeWidth(0.5).color(getShareHairline(this.isDarkMode))
        Row() {
          Image($r('app.media.app_icon'))
            .width(16)
            .height(16)
            .borderRadius(4)
            .syncLoad(true)
          Text(this.appName)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(getShareInkColor(this.isDarkMode))
            .margin({ left: 7 })
          Blank()
          Text(this.formatDate(Date.now()))
            .fontSize(11)
            .fontColor(getShareMutedInk(this.isDarkMode))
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
    .border(this.framed ? { width: 0.5, color: getShareHairline(this.isDarkMode) } : { width: 0 })
    .clip(true)
  }

  private resolveTitle(): string {
    const normalizedTitle = this.title.trim()
    return normalizedTitle !== '' ? normalizedTitle : 'Canvas'
  }

  private formatDate(timestamp: number): string {
    const date = new Date(timestamp)
    const month = (date.getMonth() + 1).toString().padStart(2, '0')
    const day = date.getDate().toString().padStart(2, '0')
    return `${date.getFullYear()}.${month}.${day}`
  }
}
