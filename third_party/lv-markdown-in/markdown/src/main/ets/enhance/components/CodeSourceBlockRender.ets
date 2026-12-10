import { markdownCodeThemeChangeEventName } from '../constant/CodeTheme'
import { CodeDialogController } from '../controller/CodeDialogController'
import { MDBaseController } from '../controller/BaseController'
import { CodeBlockImpl } from '../impl/CodeBlockImpl'
import { CodeSourceRender } from './CodeSourceRender'

@Component
export struct CodeSourceBlockRender {
  @Prop markdownUnion: string = ''
  @Prop lang: string = 'code'
  @Prop text: string = ''
  @Prop autoCollapse: boolean = true
  @Prop selectionUnion: string = ''
  @Prop selectable: boolean = false
  @Prop lineNumberWidth: number = 34
  @Prop contentBottomPadding: number = 12
  @Prop actionAreaVisible: boolean = true
  @Prop useBackdrop: boolean | undefined = undefined
  @State themeVersion: number = 0
  @State wrapLines: boolean = false
  @State showLineNumbers: boolean = false
  private codeThemeListener: (() => void) | null = null
  private codeTextStyleListener: (() => void) | null = null
  private codeDisplayOptionsListener: (() => void) | null = null

  aboutToAppear(): void {
    const mdController = MDBaseController.getMarkdownController(this.markdownUnion)
    this.wrapLines = mdController.getCodeBlockWrapState()
    this.showLineNumbers = mdController.getCodeBlockIdxState()
    this.codeThemeListener = (): void => {
      this.themeVersion++
    }
    getContext().eventHub.on(markdownCodeThemeChangeEventName, this.codeThemeListener)
    this.codeTextStyleListener = (): void => {
      this.themeVersion++
    }
    getContext().eventHub.on(
      CodeBlockImpl.getTextStyleChangeEventName(this.markdownUnion),
      this.codeTextStyleListener
    )
    this.codeDisplayOptionsListener = (): void => {
      const controller = MDBaseController.getMarkdownController(this.markdownUnion)
      this.wrapLines = controller.getCodeBlockWrapState()
      this.showLineNumbers = controller.getCodeBlockIdxState()
    }
    getContext().eventHub.on(
      CodeBlockImpl.getDisplayOptionsChangeEventName(this.markdownUnion),
      this.codeDisplayOptionsListener
    )
  }

  aboutToDisappear(): void {
    if (this.codeThemeListener) {
      getContext().eventHub.off(markdownCodeThemeChangeEventName, this.codeThemeListener)
      this.codeThemeListener = null
    }
    if (this.codeTextStyleListener) {
      getContext().eventHub.off(
        CodeBlockImpl.getTextStyleChangeEventName(this.markdownUnion),
        this.codeTextStyleListener
      )
      this.codeTextStyleListener = null
    }
    if (this.codeDisplayOptionsListener) {
      getContext().eventHub.off(
        CodeBlockImpl.getDisplayOptionsChangeEventName(this.markdownUnion),
        this.codeDisplayOptionsListener
      )
      this.codeDisplayOptionsListener = null
    }
  }

  private isDarkTheme(): boolean {
    return MDBaseController.getMarkdownController(this.markdownUnion).getCodeBlockTheme() == 'dark'
  }

  private getCodeFontFamily(): ResourceStr {
    return MDBaseController.getMarkdownController(this.markdownUnion).getCodeBlockFontFamily()
  }

  private getCodeFontSize(): ResourceStr | number {
    return MDBaseController.getMarkdownController(this.markdownUnion).getCodeBlockFontSize()
  }

  private getToggleButtonBackground(active: boolean): ResourceColor {
    if (!active) {
      return Color.Transparent
    }
    return this.isDarkTheme() ? '#363A42' : '#E2E6EC'
  }

  private getToggleIconColor(active: boolean): ResourceColor {
    if (active) {
      return this.isDarkTheme() ? '#F9FAFB' : '#111827'
    }
    return this.isDarkTheme() ? '#AEB4BC' : '#606366'
  }

  private openCodeDialog() {
    CodeDialogController.getInstance().openBindSheet(
      this.markdownUnion,
      this.lang || 'code',
      this.text || '',
      this.wrapLines,
      this.showLineNumbers
    )
  }

  private hasOwnBackdrop(): boolean {
    return this.useBackdrop !== undefined ? this.useBackdrop : CodeBlockImpl.hasBlockBackdrop(this.markdownUnion)
  }

  private resolveEmbeddedBackground(): ResourceColor {
    return CodeBlockImpl.embeddedBackground(this.markdownUnion, !this.hasOwnBackdrop())
  }

  build() {
    Column() {
      if (this.actionAreaVisible) {
        Row() {
        Text(this.lang || 'code')
          .fontSize(this.getCodeFontSize())
          .fontFamily(this.getCodeFontFamily())
          .fontColor(this.isDarkTheme() ? '#F9FAFB' : '#cd000000')
          .fontWeight(FontWeight.Medium)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .margin({ right: 8 })

        Row({ space: 4 }) {
          Button() {
            SymbolGlyph($r('sys.symbol.return_down_left'))
              .fontSize(16)
              .fontColor([this.getToggleIconColor(this.wrapLines)])
          }
          .backgroundColor(this.getToggleButtonBackground(this.wrapLines))
          .width(30)
          .height(30)
          .borderRadius(8)
          .accessibilityText('换行显示')
          .accessibilitySelected(this.wrapLines)
          .onClick(() => {
            const nextWrap = !this.wrapLines
            this.getUIContext().animateTo({ duration: 180 }, () => {
              this.wrapLines = nextWrap
            })
            MDBaseController.getMarkdownController(this.markdownUnion).notifyCodeBlockWrapChange(nextWrap)
          })

          Button() {
            SymbolGlyph($r('sys.symbol.list_number'))
              .fontSize(16)
              .fontColor([this.getToggleIconColor(this.showLineNumbers)])
          }
          .backgroundColor(this.getToggleButtonBackground(this.showLineNumbers))
          .width(30)
          .height(30)
          .borderRadius(8)
          .accessibilityText('行数显示')
          .accessibilitySelected(this.showLineNumbers)
          .onClick(() => {
            const nextShow = !this.showLineNumbers
            this.getUIContext().animateTo({ duration: 180 }, () => {
              this.showLineNumbers = nextShow
            })
            MDBaseController.getMarkdownController(this.markdownUnion).notifyCodeBlockIdxChange(nextShow)
          })

          Button() {
            if (this.isDarkTheme()) {
              Image($rawfile('imgs/plus_square_on_square_fill_w.png')).width(16.6)
                .syncLoad(true)
                .interpolation(ImageInterpolation.Medium)
            } else {
              Image($rawfile('imgs/plus_square_on_square_fill_b.png')).width(16.6)
                .syncLoad(true)
                .interpolation(ImageInterpolation.Medium)
            }
          }
          .backgroundColor(Color.Transparent)
          .width(30)
          .height(30)
          .borderRadius(8)
          .onClick(() => {
            CodeBlockImpl.copyText(this.markdownUnion, this.text || '')
          })

          Button() {
            if (this.isDarkTheme()) {
              Image($rawfile('imgs/arrow_up_left_and_arrow_down_right_w.png'))
                .width(18)
                .height(18)
                .syncLoad(true)
                .interpolation(ImageInterpolation.Medium)
            } else {
              Image($rawfile('imgs/arrow_up_left_and_arrow_down_right_b.png'))
                .width(18)
                .height(18)
                .syncLoad(true)
                .interpolation(ImageInterpolation.Medium)
            }
          }
          .backgroundColor(Color.Transparent)
          .width(30)
          .height(30)
          .borderRadius(8)
          .onClick(() => {
            this.openCodeDialog()
          })
        }
      }
      .width('100%')
      .padding({
        left: 14,
        right: 10
      })
      .height(44)
      .margin({ bottom: 10 })
      .justifyContent(FlexAlign.SpaceBetween)
        .backgroundColor(this.isDarkTheme() ? '#24262B' : '#F3F4F6')
      }

      if (this.themeVersion >= 0) {
        CodeSourceRender({
          transparentBackground: this.hasOwnBackdrop(),
          markdownUnion: this.markdownUnion,
          text: this.text || '',
          lang: this.lang || 'code',
          autoCollapse: this.autoCollapse,
          selectable: this.selectable,
          wrapLines: this.wrapLines,
          showLineNumbers: this.showLineNumbers,
          selectionUnion: this.selectionUnion,
          lineNumberWidth: this.lineNumberWidth,
          contentBottomPadding: this.contentBottomPadding,
          contentTopPadding: this.actionAreaVisible ? 0 : 12
        })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .borderRadius(CodeBlockImpl.handleCodeBlockBorderRadius(this.markdownUnion))
    .clip(true)
    .backgroundColor(this.resolveEmbeddedBackground())
    .border({
      width: this.hasOwnBackdrop() ? 0 : 1,
      color: this.isDarkTheme() ? '#24262B' : '#F3F4F6'
    })
  }
}
