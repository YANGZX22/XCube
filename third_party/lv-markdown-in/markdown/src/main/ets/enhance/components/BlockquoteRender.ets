import { MDBaseController } from '../controller/BaseController';
import { QuoteImpl } from '../impl/QuoteImpl';
import { TextImpl } from '../impl/TextImpl';
import { BlockquoteNode, InlineCodeNode, LinkNode, TextNode, TreeNode } from '../model/TreeNode';
import { CalloutStyleConfig, getCalloutDefaultTitle, getCalloutStyleConfig } from '../utils/CalloutStyleUtil';
import { IntactRender } from './IntactRender';
import { RichBlockSurface } from './RichBlockSurface';

function flattenCalloutInlineText(node: TreeNode): string {
  if (node.type == 'text') {
    return (node as TextNode).text || '';
  }
  if (node.type == 'inlineCode') {
    return (node as InlineCodeNode).text || '';
  }
  if (!node.children || node.children.length == 0) {
    return '';
  }
  let text = '';
  const children = node.children as TreeNode[];
  for (let i = 0; i < children.length; i++) {
    text += flattenCalloutInlineText(children[i]);
  }
  return text;
}

@Component
export struct BlockquoteRender {
  @Consume markdownUnion: string
  @Prop insideSurface: boolean = false
  @Prop @Watch('onBaseChanged') base: TreeNode | undefined = undefined
  @State private expanded: boolean = true
  private userToggled: boolean = false

  aboutToAppear(): void {
    this.syncBlockquoteState(true);
  }

  private onBaseChanged(): void {
    this.syncBlockquoteState(false);
  }

  private syncBlockquoteState(isInitial: boolean): void {
    const quoteNode = this.getBlockquoteNode();
    if (!quoteNode?.calloutType) {
      this.markQuoteNode(this.base);
    }
    if (isInitial || !this.userToggled) {
      this.expanded = quoteNode?.calloutFoldable !== 'collapsed';
    }
  }

  private getBlockquoteNode(): BlockquoteNode | undefined {
    return this.base as BlockquoteNode | undefined;
  }

  private isDarkTheme(): boolean {
    return MDBaseController.getMarkdownController(this.markdownUnion).getCodeBlockTheme() == 'dark';
  }

  private shouldUseOwnBackdrop(): boolean {
    return !this.insideSurface &&
      MDBaseController.getMarkdownController(this.markdownUnion).richBlockBackdrop !== undefined;
  }

  private getChildInsideSurface(): boolean {
    return this.insideSurface || this.shouldUseOwnBackdrop();
  }

  private getCalloutCornerRadius(): number {
    const configured = MDBaseController.getMarkdownController(this.markdownUnion).getCodeBlockBorderRadius();
    return typeof configured === 'number' ? configured : 14;
  }

  private getNestedPlainQuoteBackground(): ResourceColor {
    return this.isDarkTheme() ? '#12FFFFFF' : '#08000000';
  }

  private getNestedPlainQuoteBorder(): ResourceColor {
    return this.isDarkTheme() ? '#20FFFFFF' : '#14000000';
  }

  private getCalloutStyle(): CalloutStyleConfig | undefined {
    return getCalloutStyleConfig(this.getBlockquoteNode()?.calloutType, this.isDarkTheme());
  }

  private isFoldableCallout(): boolean {
    const foldable = this.getBlockquoteNode()?.calloutFoldable;
    return foldable == 'collapsed' || foldable == 'expanded';
  }

  private toggleCalloutExpanded(): void {
    if (!this.isFoldableCallout()) {
      return;
    }
    this.userToggled = true;
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
      this.expanded = !this.expanded;
    });
  }

  private getCalloutTitleChildren(): TreeNode[] {
    const node = this.getBlockquoteNode();
    return node?.calloutTitleChildren ? node.calloutTitleChildren : [];
  }

  private getCalloutTitleFallback(config: CalloutStyleConfig): string {
    const customTitle = this.getBlockquoteNode()?.calloutTitle?.trim() || '';
    return customTitle.length > 0 ? customTitle : getCalloutDefaultTitle(config);
  }

  private getBodyChildren(): TreeNode[] {
    return this.base?.children ? (this.base.children as TreeNode[]) : [];
  }

  private markQuoteNode(node?: TreeNode) {
    if (!node) {
      return;
    }
    if (!node.extend) {
      node.extend = new Map<string, ESObject>();
    }
    node.extend.set("blockquote", true);
    if (!node.children) {
      return;
    }
    for (let i = 0; i < node.children.length; i++) {
      this.markQuoteNode(node.children[i] as TreeNode);
    }
  }

  @Builder
  private RenderCalloutIcon(config: CalloutStyleConfig) {
    if (config.badgeText.length > 0) {
      Stack({ alignContent: Alignment.Center }) {
        Text(config.badgeText)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(config.accentColor)
      }
      .width(18)
      .height(18)
      .borderRadius(9)
      .backgroundColor(config.badgeBgColor)
      .border({
        width: 1.2,
        color: config.accentColor,
        style: BorderStyle.Solid
      })
    } else if (config.symbolIcon) {
      SymbolGlyph(config.symbolIcon)
        .fontSize(16)
        .fontColor([config.accentColor])
    }
  }

  @Builder
  private RenderCalloutTitleSpan(item: TreeNode, accentColor: string) {
    if (item.type == 'inlineCode') {
      Span('\u200B')
      Span(TextImpl.formatPaddedInlineText((item as InlineCodeNode).text || ''))
        .fontColor(accentColor)
        .fontWeight(FontWeight.Medium)
        .fontSize(TextImpl.handleFontSize(this.markdownUnion))
        .fontFamily(TextImpl.handleFontFamily(this.markdownUnion))
        .textBackgroundStyle({
          color: MDBaseController.getMarkdownController(this.markdownUnion).getInlineCodeBackgroundColor(),
          radius: MDBaseController.getMarkdownController(this.markdownUnion).getInlineCodeBackgroundRadius()
        })
      Span('\u200B')
    } else if (item.type == 'italic' || item.type == 'bolditalic') {
      Span(flattenCalloutInlineText(item))
        .fontStyle(FontStyle.Italic)
        .fontWeight(FontWeight.Bold)
        .fontColor(accentColor)
        .fontSize(TextImpl.handleFontSize(this.markdownUnion))
        .fontFamily(TextImpl.handleFontFamily(this.markdownUnion))
    } else if (item.type == 'strikethrough') {
      Span(flattenCalloutInlineText(item))
        .fontWeight(FontWeight.Bold)
        .fontColor(accentColor)
        .fontSize(TextImpl.handleFontSize(this.markdownUnion))
        .fontFamily(TextImpl.handleFontFamily(this.markdownUnion))
        .decoration({
          type: TextDecorationType.LineThrough,
          color: accentColor
        })
    } else if (item.type == 'link') {
      Span(flattenCalloutInlineText(item) || (item as LinkNode).url || '')
        .fontWeight(FontWeight.Bold)
        .fontColor(accentColor)
        .fontSize(TextImpl.handleFontSize(this.markdownUnion))
        .fontFamily(TextImpl.handleFontFamily(this.markdownUnion))
    } else {
      Span(flattenCalloutInlineText(item))
        .fontWeight(FontWeight.Bold)
        .fontColor(accentColor)
        .fontSize(TextImpl.handleFontSize(this.markdownUnion))
        .fontFamily(TextImpl.handleFontFamily(this.markdownUnion))
    }
  }

  @Builder
  private RenderCalloutHeaderRow(config: CalloutStyleConfig) {
    Row({ space: 7 }) {
      this.RenderCalloutIcon(config)

      if (this.getCalloutTitleChildren().length > 0) {
        Text() {
          ForEach(this.getCalloutTitleChildren(), (item: TreeNode) => {
            this.RenderCalloutTitleSpan(item, config.accentColor)
          }, (item: TreeNode, index: number) => `${item.type}_${index}_${flattenCalloutInlineText(item)}`)
        }
        .layoutWeight(1)
        .lineHeight(TextImpl.handleLineHeight(this.markdownUnion))
      } else {
        Text(this.getCalloutTitleFallback(config))
          .layoutWeight(1)
          .fontSize(TextImpl.handleFontSize(this.markdownUnion))
          .fontFamily(TextImpl.handleFontFamily(this.markdownUnion))
          .fontColor(config.accentColor)
          .fontWeight(FontWeight.Bold)
          .lineHeight(TextImpl.handleLineHeight(this.markdownUnion))
      }

      if (this.isFoldableCallout()) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(14)
          .fontColor([config.accentColor])
          .rotate({ angle: this.expanded ? 90 : 0 })
          .animation({ duration: 200, curve: Curve.EaseOut })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private RenderCalloutFace(config: CalloutStyleConfig, withMaterial: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        Row()
          .width(3.5)
          .height('100%')
          .borderRadius(2)
          .backgroundColor(config.accentColor)
      }
      .height(LayoutPolicy.matchParent)
      .padding({ left: 8, top: 10, bottom: 10 })
      .hitTestBehavior(HitTestMode.None)

      Column() {
        if (this.isFoldableCallout()) {
          Column() {
            this.RenderCalloutHeaderRow(config)
          }
          .width('100%')
          .onClick(() => {
            this.toggleCalloutExpanded();
          })
        } else {
          this.RenderCalloutHeaderRow(config)
        }

        if (this.getBodyChildren().length > 0 && (!this.isFoldableCallout() || this.expanded)) {
          Column() {
            IntactRender({ children: this.getBodyChildren(), insideSurface: this.getChildInsideSurface() })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ top: 6 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding({ left: 20, right: 12, top: 10, bottom: 10 })
    }
    .width('100%')
    .height(LayoutPolicy.wrapContent)
    .backgroundColor(config.backgroundColor)
    .borderRadius(withMaterial ? Math.max(0, this.getCalloutCornerRadius() - 1) : this.getCalloutCornerRadius())
    .border({
      color: withMaterial ? Color.Transparent : config.borderColor,
      style: BorderStyle.Solid,
      width: withMaterial ? 0 : 0.6
    })
  }

  @Builder
  private RenderCalloutBlock(config: CalloutStyleConfig) {
    Column() {
      if (this.shouldUseOwnBackdrop()) {
        RichBlockSurface({ inset: 1, radius: this.getCalloutCornerRadius(), showBackdrop: true }) {
          this.RenderCalloutFace(config, true)
        }
      } else {
        this.RenderCalloutFace(config, false)
      }
    }
    .width('100%')
    .margin({ top: 6, bottom: 6 })
    .clip(false)
  }

  @Builder
  private RenderPlainQuoteFace(withMaterial: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        Row()
          .width(3.5)
          .height('100%')
          .borderRadius(2)
          .backgroundColor(QuoteImpl.handleBorderColor(this.markdownUnion))
      }
      .height(LayoutPolicy.matchParent)
      .padding({ left: 8, top: 9, bottom: 9 })
      .hitTestBehavior(HitTestMode.None)

      Column() {
        IntactRender({ children: this.getBodyChildren(), insideSurface: this.getChildInsideSurface() })
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding({ left: 20, right: 12, top: 9, bottom: 9 })
    }
    .width('100%')
    .height(LayoutPolicy.wrapContent)
    .backgroundColor(withMaterial ? Color.Transparent :
      (this.insideSurface ? this.getNestedPlainQuoteBackground() :
        QuoteImpl.handleBackgroundColor(this.markdownUnion)))
    .borderRadius(withMaterial ? Math.max(0, this.getCalloutCornerRadius() - 1) : this.getCalloutCornerRadius())
    .border({
      color: !withMaterial && this.insideSurface ? this.getNestedPlainQuoteBorder() : Color.Transparent,
      style: BorderStyle.Solid,
      width: !withMaterial && this.insideSurface ? 0.6 : 0
    })
  }

  build() {
    if (this.base) {
      if (this.getCalloutStyle()) {
        this.RenderCalloutBlock(this.getCalloutStyle()!)
      } else if (this.base.children) {
        Column() {
          if (this.shouldUseOwnBackdrop()) {
            RichBlockSurface({ inset: 1, radius: this.getCalloutCornerRadius(), showBackdrop: true }) {
              this.RenderPlainQuoteFace(true)
            }
          } else {
            this.RenderPlainQuoteFace(false)
          }
        }
        .width('100%')
        .margin({ top: 6, bottom: 6 })
        .clip(false)
      }
    }
  }
}
