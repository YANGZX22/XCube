import { TextImpl } from '../impl/TextImpl'
import { ImageBuilder } from './ImageBuilder'
import { LatexNode, PluginNode, TextNode, TreeNode } from '../model/TreeNode'
import {
  getCachedLatexImage,
  getLatexText,
  LatexBlockSpanBuilder,
  LatexInlineSpanBuilder,
  LatexTextFallbackSpanBuilder
} from './LatexBuilder'
import { hasPluginInlineOverlay, PluginInlinePlaceholderSpan } from '../components/PluginRenderHost'

function getSpanNodeKey(item: TreeNode, index: number): string {
  if (!item) {
    return `empty_${index}`
  }
  if (item.type == 'plugin') {
    const pluginNode = item as PluginNode
    return `plugin_${index}_${pluginNode.pluginKey}_${pluginNode.raw}`
  }
  if (item.type == 'text') {
    return `text_${index}_${(item as TextNode).text || ''}`
  }
  if (item.type == 'inlineCode' || item.type == 'inlineHtmlFont') {
    return `${item.type}_${index}_${(item as ESObject).text || ''}`
  }
  if (item.type == 'latex') {
    return `latex_${index}_${getLatexText(item as ESObject)}`
  }
  return `${item.type}_${index}_${JSON.stringify(item)}`
}

/**
 * ParagraphRender need use
 * @param data
 */
@Builder
export function SpanRenderBuilder(markdownUnion: string, pluginUnion: string, data: ESObject, ctx: UIContext,
  _refreshKey?: number, rootBase?: TreeNode) {
  if (data?.type == "text" || data?.type == "inlineCode" || data?.type == "footnoteRef" ||
    data?.type == "inlineHtmlFont") {
    BaseSpanRenderBuilder(markdownUnion, data, rootBase)
  } else if (data?.type == 'image') {
    ImageBuilder(markdownUnion, data)
  } else if (data?.type == 'plugin') {
    if (hasPluginInlineOverlay(pluginUnion, data as PluginNode)) {
      PluginInlinePlaceholderSpan(pluginUnion, data as PluginNode)
    } else {
      BaseSpanRenderBuilder(markdownUnion, { text: (data as PluginNode).raw, type: 'text' }, rootBase)
    }
  } else if (data?.type == "latex") {
    if (!getCachedLatexImage(markdownUnion, getLatexText(data))) {
      LatexTextFallbackSpanBuilder(getLatexText(data))
    } else if ((data as LatexNode).block) {
      LatexBlockSpanBuilder(markdownUnion, getLatexText(data),
        getCachedLatexImage(markdownUnion, getLatexText(data))!, ctx)
    } else {
      LatexInlineSpanBuilder(markdownUnion, getLatexText(data),
        getCachedLatexImage(markdownUnion, getLatexText(data))!, ctx)
    }
  } else {
    ForEach(data?.children, (item: TreeNode) => {
      if (item.type == "text") {
        BaseSpanRenderBuilder(markdownUnion, {
          text: item.text,
          type: data?.type,
          url: data?.type == "link" ? data?.url : undefined
        }, (rootBase || data) as TreeNode)
      } else if (item.type == 'plugin') {
        if (hasPluginInlineOverlay(pluginUnion, item as PluginNode)) {
          PluginInlinePlaceholderSpan(pluginUnion, item as PluginNode)
        } else {
          BaseSpanRenderBuilder(markdownUnion, { text: (item as PluginNode).raw, type: 'text' },
            (rootBase || data) as TreeNode)
        }
      } else {
        if (item?.type == "inlineCode") {
          BaseSpanRenderBuilder(markdownUnion, item, (rootBase || data) as TreeNode)
        } else if (item?.type == "latex" || item?.type == "image") {
          SpanRenderBuilder(markdownUnion, pluginUnion, item, ctx, _refreshKey, rootBase)
        } else {
          // 被其他语法包裹的文本
          ForEach(item.children, (item2: TreeNode) => {
            if (item2.type == 'plugin') {
              if (hasPluginInlineOverlay(pluginUnion, item2 as PluginNode)) {
                PluginInlinePlaceholderSpan(pluginUnion, item2 as PluginNode)
              } else {
                BaseSpanRenderBuilder(markdownUnion, { text: (item2 as PluginNode).raw, type: 'text' },
                  (rootBase || data) as TreeNode)
              }
            } else if (item2.type == 'latex' || item2.type == 'image') {
              SpanRenderBuilder(markdownUnion, pluginUnion, item2, ctx, _refreshKey, rootBase)
            } else if (item2.type == 'inlineCode') {
              // 保留嵌套强调/链接内的代码节点类型，避免丢失代码字体和背景。
              BaseSpanRenderBuilder(markdownUnion, item2, (rootBase || data) as TreeNode)
            } else {
              BaseSpanRenderBuilder(markdownUnion, {
                text: (item2 as TextNode).text,
                type: item.type,
                url: item.type == "link" ? item.url : undefined
              }, (rootBase || data) as TreeNode)
            }
          }, (item2: TreeNode, index: number) => getSpanNodeKey(item2, index))
        }
      }
    }, (item: TreeNode, index: number) => getSpanNodeKey(item, index))
  }
}

/**
 * 根文本渲染
 * @param data 节点数据
 * @param baseType 根节点类型
 */
@Builder
export function BaseSpanRenderBuilder(markdownUnion: string, data: ESObject, base?: TreeNode) {
  if (TextImpl.handleText(markdownUnion, data)) {
    if (TextImpl.hasBackgroundPadding(markdownUnion, data)) {
      Span('\u200B')
    }
    Span(TextImpl.handleText(markdownUnion, data))
      .fontWeight(TextImpl.handleFontWeight(markdownUnion, data, base))
      .fontStyle(TextImpl.handleFontStyle(markdownUnion, data, base))
      .fontColor(TextImpl.handleFontColor(markdownUnion, data, base))
      .textBackgroundStyle({
        color: TextImpl.handleBackgroundColor(markdownUnion, data),
        radius: TextImpl.handleBackgroundRadius(markdownUnion, data)
      })
      .decoration(TextImpl.handleDecoration(markdownUnion, data))
      .lineHeight(TextImpl.handleLineHeight(markdownUnion, base))
      .fontSize(TextImpl.handleFontSize(markdownUnion, data, base))
      .fontFamily(TextImpl.handleFontFamily(markdownUnion, data, base))
      .onClick(() => {
        TextImpl.handleClick(markdownUnion, data)
      })
    if (TextImpl.hasBackgroundPadding(markdownUnion, data)) {
      Span('\u200B')
    }
  }
}
