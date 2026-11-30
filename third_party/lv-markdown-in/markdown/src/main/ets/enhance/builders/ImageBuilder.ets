import { ImageImpl } from '../impl/ImageImpl';
import { ImageNode } from '../model/TreeNode';
import { MDBaseController } from '../controller/BaseController'

@Builder
export function ImageBuilder(markdownUnion: string, item: ImageNode) {
  if (MDBaseController.getMarkdownController(markdownUnion).imageSpanBuilder) {
    MDBaseController.getMarkdownController(markdownUnion).imageSpanBuilder!.builder({
      source: ImageImpl.handleImageSrc(markdownUnion, item.url), url: item.url, alt: item.alt ?? '',
      width: ImageImpl.handleImageWidth(markdownUnion, item) ?? undefined,
      height: ImageImpl.handleImageHeight(markdownUnion, item) ?? undefined,
      maxWidth: ImageImpl.handleImageMaxWidth(markdownUnion, item) ?? undefined,
      maxHeight: ImageImpl.handleImageMaxHeight(markdownUnion, item) ?? undefined,
      radius: ImageImpl.handleImageBorderRadius(markdownUnion),
      onOpen: (): void => { ImageImpl.handleClick(markdownUnion, item.url) }
    })
  } else {
    ImageSpan(ImageImpl.handleImageSrc(markdownUnion, item.url))
      .width(ImageImpl.handleImageWidth(markdownUnion, item))
      .height(ImageImpl.handleImageHeight(markdownUnion, item))
      .constraintSize({
        maxWidth: ImageImpl.handleImageMaxWidth(markdownUnion, item),
        maxHeight: ImageImpl.handleImageMaxHeight(markdownUnion, item)
      })
      .objectFit(ImageFit.Contain)
      .borderRadius(ImageImpl.handleImageBorderRadius(markdownUnion))
      .margin({ top: 4, bottom: 4 })
      .onClick(() => {
        ImageImpl.handleClick(markdownUnion, item.url)
      })
  }
}
