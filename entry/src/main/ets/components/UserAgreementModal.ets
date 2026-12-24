import { util } from '@kit.ArkTS'
import {
  CURRENT_USER_AGREEMENT_CHANGE_NOTICE,
  CURRENT_USER_AGREEMENT_EFFECTIVE_DATE,
  CURRENT_USER_AGREEMENT_VERSION,
  InlineMarkdownSpan,
  ParsedTermsDocument,
  parseTermsMarkdown,
  TermsBlockKind,
  TermsMarkdownBlock,
  USER_AGREEMENT_RAWFILE_NAME,
  UserAgreementPresentationMode
} from '../config/UserAgreementConfig'
import { getAppUiState } from '../state/AppUiState'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { isChineseAppLanguage, pickLocalizedText } from '../utils/LocalizedTextUtils'
import { shouldUseWrappedMaterial, WrappedMaterialModifier } from '../utils/WrappedMaterialSupport'
import { HDS_SHEET_CONTENT_TOP_PADDING, HdsSheetContainer } from './HdsSheetContainer'
import { getSettingsTypography } from './settings/SettingsTypography'

const AGREEMENT_ACCENT_BLUE: string = '#0A59F7'

let cachedParsedTermsDoc: ParsedTermsDocument | null = null

/**
 * 可复用的用户协议正文内容组件：
 * 直接从 rawfile/TERMS.md（构建时由仓库根目录 TERMS.md 自动同步）原生解析并渲染，
 * 完整支持章节标题、1./2. 编号小标题、缩进列表与 **加粗** / `行内代码`。
 */
@ComponentV2
export struct UserAgreementDocumentBody {
  @Param showChangeHighlights: boolean = false
  @Param previousAcceptedVersion: string = ''

  @Local private parsedDoc: ParsedTermsDocument = {
    title: 'XCube 用户协议',
    version: CURRENT_USER_AGREEMENT_VERSION,
    effectiveDate: CURRENT_USER_AGREEMENT_EFFECTIVE_DATE,
    introParagraphs: [],
    blocks: []
  }

  aboutToAppear(): void {
    this.loadTermsMarkdown()
  }

  private loadTermsMarkdown(): void {
    if (cachedParsedTermsDoc !== null) {
      this.parsedDoc = cachedParsedTermsDoc
      return
    }
    try {
      const hostContext = this.getUIContext().getHostContext()
      if (!hostContext) {
        return
      }
      const bytes = hostContext.resourceManager.getRawFileContentSync(USER_AGREEMENT_RAWFILE_NAME)
      const decoder = util.TextDecoder.create('utf-8')
      const markdown = decoder.decodeToString(bytes)
      const doc = parseTermsMarkdown(markdown)
      cachedParsedTermsDoc = doc
      this.parsedDoc = doc
    } catch (err) {
      console.error('UserAgreementDocumentBody', `Failed to load TERMS.md rawfile: ${JSON.stringify(err)}`)
    }
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get themeTextPrimary(): ResourceColor {
    return $r('sys.color.font_primary')
  }

  private get themeDivider(): ResourceColor {
    return $r('sys.color.comp_divider')
  }

  private get calloutBgColor(): ResourceColor {
    return withColorAlpha(this.themePrimary, this.isDarkMode ? '1E' : '10')
  }

  private get calloutBorderColor(): ResourceColor {
    return withColorAlpha(this.themePrimary, this.isDarkMode ? '44' : '28')
  }

  private get changeBullets(): string[] {
    const notice = CURRENT_USER_AGREEMENT_CHANGE_NOTICE
    return isChineseAppLanguage() ? notice.summaryZh : notice.summaryEn
  }

  @Builder
  private RichTextLine(
    spans: InlineMarkdownSpan[],
    fontSize: number,
    lineHeight: number,
    baseColor: ResourceColor,
    baseWeight: FontWeight = FontWeight.Regular
  ) {
    Text() {
      ForEach(spans, (span: InlineMarkdownSpan, idx: number) => {
        Span(span.text)
          .fontSize(span.code ? fontSize - 0.5 : fontSize)
          .fontWeight(span.bold ? FontWeight.Bold : baseWeight)
          .fontColor(span.bold ? this.themeTextPrimary : baseColor)
      }, (_span: InlineMarkdownSpan, idx: number) => `sp_${idx}`)
    }
    .fontSize(fontSize)
    .lineHeight(lineHeight)
    .width('100%')
  }

  build() {
    Column({ space: 10 }) {
      // 正文顶部标题 + 版本/生效日期（居中、无底色）
      Column({ space: 6 }) {
        Text(this.parsedDoc.title)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.themeTextPrimary)
          .textAlign(TextAlign.Center)
          .width('100%')

        Text(
          this.showChangeHighlights && this.previousAcceptedVersion !== ''
            ? pickLocalizedText(
              `协议版本：v${this.previousAcceptedVersion} → v${this.parsedDoc.version}　生效日期：${this.parsedDoc.effectiveDate}`,
              `Version: v${this.previousAcceptedVersion} → v${this.parsedDoc.version} · Effective: ${this.parsedDoc.effectiveDate}`
            )
            : pickLocalizedText(
              `协议版本：v${this.parsedDoc.version}　生效日期：${this.parsedDoc.effectiveDate}`,
              `Version: v${this.parsedDoc.version} · Effective: ${this.parsedDoc.effectiveDate}`
            )
        )
          .fontSize(13)
          .lineHeight(20)
          .fontColor($r('app.color.text_caption'))
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .margin({ bottom: 4 })

      // 协议变更要点高亮卡片（仅在 UPDATE_CONSENT 模式展示）
      if (this.showChangeHighlights && this.changeBullets.length > 0) {
        Column({ space: 8 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(14)
              .fontColor([this.themePrimary])
            Text(pickLocalizedText('本次主要变更', 'Summary of Changes'))
              .fontSize(13.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          ForEach(this.changeBullets, (bullet: string, index: number) => {
            Row({ space: 8 }) {
              Circle()
                .width(5)
                .height(5)
                .fill(this.themePrimary)
                .margin({ top: 7 })
              Text(bullet)
                .fontSize(13)
                .lineHeight(20)
                .fontColor(this.themeTextPrimary)
                .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          }, (_bullet: string, index: number) => `change_bullet_${index}`)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .borderRadius(14)
        .backgroundColor(this.calloutBgColor)
        .border({ width: 1, color: this.calloutBorderColor })
        .margin({ bottom: 4 })
      }

      // 引言正文（无底色，完整渲染 **加粗**）
      if (this.parsedDoc.introParagraphs.length > 0) {
        Column({ space: 8 }) {
          ForEach(this.parsedDoc.introParagraphs, (spans: InlineMarkdownSpan[], idx: number) => {
            this.RichTextLine(
              spans,
              idx === 0 ? 14.5 : 13.5,
              21,
              idx === 0 ? this.themeTextPrimary : $r('app.color.text_secondary'),
              idx === 0 ? FontWeight.Medium : FontWeight.Regular
            )
          }, (_spans: InlineMarkdownSpan[], idx: number) => `intro_${idx}`)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Divider()
          .color(this.themeDivider)
          .margin({ top: 4, bottom: 4 })
      }

      // 正文各块（与 TERMS.md 1:1 实时同步）
      ForEach(this.parsedDoc.blocks, (block: TermsMarkdownBlock) => {
        if (block.kind === TermsBlockKind.DIVIDER) {
          Divider()
            .color(this.themeDivider)
            .margin({ top: 6, bottom: 4 })
        } else if (block.kind === TermsBlockKind.SECTION_HEADING) {
          this.RichTextLine(block.spans, 16, 23, this.themeTextPrimary, FontWeight.Bold)
        } else if (block.kind === TermsBlockKind.NUMBERED_ITEM) {
          Column({ space: 4 }) {
            if (block.headingSpans !== undefined && block.headingSpans.length > 0) {
              Text() {
                Span(`${block.indexLabel ?? ''} `)
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.themeTextPrimary)
                ForEach(block.headingSpans, (span: InlineMarkdownSpan, hIdx: number) => {
                  Span(span.text)
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.themeTextPrimary)
                }, (_s: InlineMarkdownSpan, hIdx: number) => `${block.id}_h_${hIdx}`)
              }
              .fontSize(14)
              .lineHeight(21)
              .width('100%')

              if (block.spans.length > 0) {
                Column() {
                  this.RichTextLine(block.spans, 13.5, 21, $r('app.color.text_secondary'))
                }
                .width('100%')
                .padding({ left: 14 })
              }
            } else {
              Text() {
                Span(`${block.indexLabel ?? ''} `)
                  .fontSize(13.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.themeTextPrimary)
                ForEach(block.spans, (span: InlineMarkdownSpan, sIdx: number) => {
                  Span(span.text)
                    .fontSize(span.code ? 13 : 13.5)
                    .fontWeight(span.bold ? FontWeight.Bold : FontWeight.Regular)
                    .fontColor(span.bold ? this.themeTextPrimary : $r('app.color.text_secondary'))
                }, (_s: InlineMarkdownSpan, sIdx: number) => `${block.id}_s_${sIdx}`)
              }
              .fontSize(13.5)
              .lineHeight(21)
              .width('100%')
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        } else if (block.kind === TermsBlockKind.BULLET_ITEM) {
          Row({ space: 8 }) {
            Circle()
              .width(4.5)
              .height(4.5)
              .fill($r('app.color.text_tertiary'))
              .margin({ top: 8 })
            Column() {
              this.RichTextLine(block.spans, 13, 20, $r('app.color.text_secondary'))
            }
            .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 16 })
          .alignItems(VerticalAlign.Top)
        } else {
          this.RichTextLine(block.spans, 13.5, 21, $r('app.color.text_secondary'))
        }
      }, (block: TermsMarkdownBlock) => block.id)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}

/**
 * 原生 bindSheet + HdsNavigation 用户协议确认弹窗：
 * - 纯白底色（深色模式下自动适配深色背景）；
 * - 底部白色渐变淡出遮罩 + private_browsing_mode 图标 + 同意声明；
 * - 底部「暂不同意并退出」与「同意并继续」（#0A59F7）等宽沉浸光感按钮。
 */
@ComponentV2
export struct UserAgreementModal {
  @Param mode: UserAgreementPresentationMode = UserAgreementPresentationMode.INITIAL_CONSENT
  @Param previousAcceptedVersion: string = ''
  @Param bottomInsetVp: number = 0
  @Event onMounted: () => void = (): void => {}
  @Event onAccept: () => void = (): void => {}
  @Event onDeclineAndExit: () => void = (): void => {}

  aboutToAppear(): void {
    this.onMounted()
  }

  private get isUpdateMode(): boolean {
    return this.mode === UserAgreementPresentationMode.UPDATE_CONSENT
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get themeTextPrimary(): ResourceColor {
    return $r('sys.color.font_primary')
  }

  private get sheetBgColor(): ResourceColor {
    return $r('sys.color.background_secondary')
  }

  private get secondaryBtnBg(): ResourceColor {
    return this.isDarkMode ? '#22FFFFFF' : '#12000000'
  }

  private resolveSheetBgHex(): string {
    try {
      const hostContext = this.getUIContext().getHostContext()
      if (hostContext) {
        const argb = hostContext.resourceManager.getColorSync($r('sys.color.background_secondary').id)
        const rgb = (argb & 0x00FFFFFF).toString(16).padStart(6, '0').toUpperCase()
        return `#${rgb}`
      }
    } catch (_err) {
    }
    return this.isDarkMode ? '#191A1C' : '#F1F3F5'
  }

  private get footerFadeColors(): Array<[ResourceColor, number]> {
    // 依赖 isDarkMode 以在深浅模式切换时重新读取系统色
    const _darkMode = this.isDarkMode
    const baseHex = this.resolveSheetBgHex()
    return [
      [withColorAlpha(baseHex, '00'), 0.0],
      [withColorAlpha(baseHex, 'EB'), 0.38],
      [baseHex, 0.56],
      [baseHex, 1.0]
    ]
  }

  private get footerBottomPaddingVp(): number {
    return Math.max(16, this.bottomInsetVp + 10)
  }

  private get headerTitle(): string {
    if (this.isUpdateMode) {
      return pickLocalizedText('用户协议已更新', 'User Agreement Updated')
    }
    return pickLocalizedText('用户协议', 'User Agreement')
  }

  private get consentNoticeText(): string {
    if (this.isUpdateMode) {
      return pickLocalizedText(
        '点击「同意新版协议」即表明您确认已年满 18 周岁，并已阅读、理解且同意更新后的《XCube 用户协议》。',
        'By tapping "Accept Updates", you confirm you are 18+ and have read, understood, and agreed to the updated XCube User Agreement.'
      )
    }
    return pickLocalizedText(
      '点击「同意并继续」即表明您确认已年满 18 周岁，并已阅读、理解且同意上述《XCube 用户协议》。',
      'By tapping "Agree & Continue", you confirm you are 18+ and have read, understood, and agreed to the XCube User Agreement.'
    )
  }

  private get acceptButtonLabel(): string {
    if (this.isUpdateMode) {
      return pickLocalizedText('同意新版协议', 'Accept Updates')
    }
    return pickLocalizedText('同意并继续', 'Agree & Continue')
  }

  private get declineButtonMaterialModifier(): WrappedMaterialModifier | undefined {
    if (!shouldUseWrappedMaterial()) {
      return undefined
    }
    return new WrappedMaterialModifier(createAppImmersiveMaterial({
      materialColor: Color.Transparent,
      applyShadow: true,
      interactive: true,
      lightEffect: {}
    }))
  }

  private get acceptButtonMaterialModifier(): WrappedMaterialModifier | undefined {
    if (!shouldUseWrappedMaterial()) {
      return undefined
    }
    return new WrappedMaterialModifier(createAppImmersiveMaterial({
      materialColor: AGREEMENT_ACCENT_BLUE,
      applyShadow: true,
      interactive: true,
      lightEffect: {}
    }))
  }

  build() {
    HdsSheetContainer({
      title: this.headerTitle,
      titleFont: getSettingsTypography().pageTitle,
      titleColor: this.themeTextPrimary,
      showBackButton: false,
      fillHeight: true,
      overlayTitleBar: true,
      backgroundColorValue: this.sheetBgColor
    }) {
      Stack({ alignContent: Alignment.Bottom }) {
        Scroll() {
          Row() {
            Column() {
              UserAgreementDocumentBody({
                showChangeHighlights: this.isUpdateMode,
                previousAcceptedVersion: this.previousAcceptedVersion
              })
            }
            .width('100%')
            .constraintSize({ maxWidth: 720 })
            .padding({
              left: 20,
              right: 20,
              top: HDS_SHEET_CONTENT_TOP_PADDING,
              bottom: 228 + this.bottomInsetVp
            })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)

        // 底部白色渐变淡出层 + 隐私盾图标 + 同意说明 + 等宽沉浸光感按钮
        Column() {
          Column({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.private_browsing_mode'))
              .fontSize(24)
              .fontColor([AGREEMENT_ACCENT_BLUE])

            Text(this.consentNoticeText)
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.text_secondary'))
              .textAlign(TextAlign.Center)
              .width('100%')

            Row({ space: 12 }) {
              Button(pickLocalizedText('暂不同意并退出', 'Disagree & Exit'), { type: ButtonType.Capsule, stateEffect: true })
                .layoutWeight(1)
                .height(44)
                .fontSize(14.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.themeTextPrimary)
                .backgroundColor(shouldUseWrappedMaterial() ? Color.Transparent : this.secondaryBtnBg)
                .attributeModifier(this.declineButtonMaterialModifier)
                .onClick((): void => {
                  this.onDeclineAndExit()
                })

              Button(this.acceptButtonLabel, { type: ButtonType.Capsule, stateEffect: true })
                .layoutWeight(1)
                .height(44)
                .fontSize(14.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .backgroundColor(AGREEMENT_ACCENT_BLUE)
                .attributeModifier(this.acceptButtonMaterialModifier)
                .onClick((): void => {
                  this.onAccept()
                })
            }
            .width('100%')
            .margin({ top: 4 })
          }
          .width('100%')
          .constraintSize({ maxWidth: 720 })
          .alignItems(HorizontalAlign.Center)
          .padding({
            left: 20,
            right: 20,
            top: 68,
            bottom: this.footerBottomPaddingVp
          })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: this.footerFadeColors
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.sheetBgColor)
    }
  }
}
