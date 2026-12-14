import { MDBaseController } from '../controller/BaseController';
import { TextImpl } from '../impl/TextImpl';
import { DetailsNode, InlineCodeNode, LinkNode, TextNode, TreeNode } from '../model/TreeNode';
import { getDetailsDefaultSummary } from '../utils/CalloutStyleUtil';
import { IntactRender } from './IntactRender';
import { RichBlockSurface } from './RichBlockSurface';

function flattenInlineNodeText(node: TreeNode): string {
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
    text += flattenInlineNodeText(children[i]);
  }
  return text;
}

@Component
export struct DetailsRender {
  @Consume markdownUnion: string
  @Prop insideSurface: boolean = false
  @Prop @Watch('onBaseChanged') base: TreeNode | undefined = undefined
  @State private expanded: boolean = false
  private userToggled: boolean = false

  aboutToAppear(): void {
    const detailsNode = this.getDetailsNode();
    this.expanded = Boolean(detailsNode?.open);
  }

  private onBaseChanged(): void {
    if (!this.userToggled) {
      const detailsNode = this.getDetailsNode();
      this.expanded = Boolean(detailsNode?.open);
    }
  }

  private getDetailsNode(): DetailsNode | undefined {
    return this.base as DetailsNode | undefined;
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

  private getDetailsCornerRadius(): number {
    const configured = MDBaseController.getMarkdownController(this.markdownUnion).getCodeBlockBorderRadius();
    return typeof configured === 'number' ? configured : 14;
  }

  private getSurfaceBackgroundColor(): string {
    return this.isDarkTheme() ? '#12FFFFFF' : '#07000000';
  }

  private getBorderColor(): string {
    return this.isDarkTheme() ? '#24FFFFFF' : '#18000000';
  }

  private getDividerColor(): string {
    return this.isDarkTheme() ? '#1CFFFFFF' : '#14000000';
  }

  private getChevronColor(): string {
    return this.isDarkTheme() ? '#B3FFFFFF' : '#8A000000';
  }

  private getSummaryChildren(): TreeNode[] {
    const node = this.getDetailsNode();
    return node?.summaryChildren ? node.summaryChildren : [];
  }

  private getSummaryFallbackText(): string {
    const summary = this.getDetailsNode()?.summary?.trim() || '';
    return summary.length > 0 ? summary : getDetailsDefaultSummary();
  }

  private getBodyChildren(): TreeNode[] {
    const node = this.getDetailsNode();
    return node?.children ? (node.children as TreeNode[]) : [];
  }

  private toggleExpanded(): void {
    this.userToggled = true;
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
      this.expanded = !this.expanded;
    });
  }

  @Builder
  private RenderSummarySpan(item: TreeNode) {
    if (item.type == 'inlineCode') {
      Span('\u200B')
      Span(TextImpl.formatPaddedInlineText((item as InlineCodeNode).text || ''))
        .fontColor(MDBaseController.getMarkdownController(this.markdownUnion).getInlineCodeColor())
        .fontSize(TextImpl.handleFontSize(this.markdownUnion))
        .fontFamily(TextImpl.handleFontFamily(this.markdownUnion))
        .textBackgroundStyle({
          color: MDBaseController.getMarkdownController(this.markdownUnion).getInlineCodeBackgroundColor(),
          radius: MDBaseController.getMarkdownController(this.markdownUnion).getInlineCodeBackgroundRadius()
        })
      Span('\u200B')
    } else if (item.type == 'bold' || item.type == 'bolditalic') {
      Span(flattenInlineNodeText(item))
        .fontWeight(FontWeight.Bold)
        .fontStyle(item.type == 'bolditalic' ? FontStyle.Italic : FontStyle.Normal)
        .fontColor(MDBaseController.getMarkdownController(this.markdownUnion).getTextColor())
        .fontSize(TextImpl.handleFontSize(this.markdownUnion))
        .fontFamily(TextImpl.handleFontFamily(this.markdownUnion))
    } else if (item.type == 'italic') {
      Span(flattenInlineNodeText(item))
        .fontStyle(FontStyle.Italic)
        .fontWeight(FontWeight.Medium)
        .fontColor(MDBaseController.getMarkdownController(this.markdownUnion).getTextColor())
        .fontSize(TextImpl.handleFontSize(this.markdownUnion))
        .fontFamily(TextImpl.handleFontFamily(this.markdownUnion))
    } else if (item.type == 'strikethrough') {
      Span(flattenInlineNodeText(item))
        .fontWeight(FontWeight.Medium)
        .fontColor(MDBaseController.getMarkdownController(this.markdownUnion).getTextColor())
        .fontSize(TextImpl.handleFontSize(this.markdownUnion))
        .fontFamily(TextImpl.handleFontFamily(this.markdownUnion))
        .decoration({
          type: TextDecorationType.LineThrough,
          color: MDBaseController.getMarkdownController(this.markdownUnion).getTextColor()
        })
    } else if (item.type == 'link') {
      Span(flattenInlineNodeText(item) || (item as LinkNode).url || '')
        .fontWeight(FontWeight.Medium)
        .fontColor(MDBaseController.getMarkdownController(this.markdownUnion).getHyperlinkTextColor())
        .fontSize(TextImpl.handleFontSize(this.markdownUnion))
        .fontFamily(TextImpl.handleFontFamily(this.markdownUnion))
    } else {
      Span(flattenInlineNodeText(item))
        .fontWeight(FontWeight.Medium)
        .fontColor(MDBaseController.getMarkdownController(this.markdownUnion).getTextColor())
        .fontSize(TextImpl.handleFontSize(this.markdownUnion))
        .fontFamily(TextImpl.handleFontFamily(this.markdownUnion))
    }
  }

  @Builder
  private RenderDetailsFace(withMaterial: boolean) {
    Column() {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(14)
          .fontColor([this.getChevronColor()])
          .rotate({ angle: this.expanded ? 90 : 0 })
          .animation({ duration: 200, curve: Curve.EaseOut })

        if (this.getSummaryChildren().length > 0) {
          Text() {
            ForEach(this.getSummaryChildren(), (item: TreeNode) => {
              this.RenderSummarySpan(item)
            }, (item: TreeNode, index: number) => `${item.type}_${index}_${flattenInlineNodeText(item)}`)
          }
          .layoutWeight(1)
          .lineHeight(TextImpl.handleLineHeight(this.markdownUnion))
        } else {
          Text(this.getSummaryFallbackText())
            .layoutWeight(1)
            .fontSize(TextImpl.handleFontSize(this.markdownUnion))
            .fontFamily(TextImpl.handleFontFamily(this.markdownUnion))
            .fontColor(MDBaseController.getMarkdownController(this.markdownUnion).getTextColor())
            .fontWeight(FontWeight.Medium)
            .lineHeight(TextImpl.handleLineHeight(this.markdownUnion))
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .onClick(() => {
        this.toggleExpanded();
      })

      if (this.expanded && this.getBodyChildren().length > 0) {
        Divider()
          .strokeWidth(0.6)
          .color(this.getDividerColor())
          .margin({ left: 12, right: 12 })

        Column() {
          IntactRender({ children: this.getBodyChildren(), insideSurface: this.getChildInsideSurface() })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(withMaterial ? Color.Transparent : this.getSurfaceBackgroundColor())
    .borderRadius(withMaterial ? Math.max(0, this.getDetailsCornerRadius() - 1) : this.getDetailsCornerRadius())
    .border({
      width: withMaterial ? 0 : 0.8,
      color: withMaterial ? Color.Transparent : this.getBorderColor(),
      style: BorderStyle.Solid
    })
  }

  build() {
    if (this.base) {
      Column() {
        if (this.shouldUseOwnBackdrop()) {
          RichBlockSurface({ inset: 1, radius: this.getDetailsCornerRadius(), showBackdrop: true }) {
            this.RenderDetailsFace(true)
          }
        } else {
          this.RenderDetailsFace(false)
        }
      }
      .width('100%')
      .margin({ top: 6, bottom: 6 })
      .clip(false)
    }
  }
}
