/**
 * 分享预览弹窗组件
 * 采用原生 ImmersiveSegmentButton 分段切换（长图卡片 / Markdown / 纯文本），
 * 支持思考过程开关、一键保存长图到相册 / 复制全文，以及系统分享。
 */
import { SegmentButtonV2Items, display } from '@kit.ArkUI'
import { pasteboard } from '@kit.BasicServicesKit'
import { common } from '@kit.AbilityKit'
import { fileIo } from '@kit.CoreFileKit'
import { ChatMessage } from '../models/ChatModels'
import { ShareService, ShareMode, getShareService } from '../services/ShareService'
import { ShareMessageCard, getSharePaperColor } from './ShareMessageCard'
import { ShareDocumentCard } from './ShareDocumentCard'
import { HdsSheetContainer } from './HdsSheetContainer'
import { ImmersiveSegmentButton } from './settings/ImmersiveSegmentButton'
import { ImmersiveButtonSurface } from './ImmersiveButtonSurface'
import { getSheetSectionCardBg, getSheetSectionCardBorder } from './settings/SettingsFormSelect'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { showToast } from '../utils/ToastUtil'
import { getAppUiState } from '../state/AppUiState'
import { preloadModelIcon, resolveShareModelIdentity } from '../utils/ProviderIconUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'

@ComponentV2
export struct SharePreviewSheet {
  @Param messages: ChatMessage[] = []
  @Param conversationTitle: string = ''
  @Param currentModelId: string = ''
  @Param documentMode: boolean = false
  @Param documentTitle: string = ''
  @Param documentContent: string = ''
  @Param documentUpdatedAt: number = 0
  @Event onClose: () => void = () => {}

  @Local selectedModeIndex: number = 0
  @Local includeReasoning: boolean = false
  @Local isSharing: boolean = false
  @Local isSavingOrCopying: boolean = false
  @Local copyCompleted: boolean = false
  @Local previewText: string = ''
  @Local iconRenderVersion: number = 0
  private cardContentHeight: number = 0
  private cardContentWidth: number = 0

  private shareService: ShareService = getShareService()
  private iconPreloadTask: Promise<void> | null = null
  private copyResetTimer: number = -1

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get dividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  private get selectedMode(): ShareMode {
    if (this.selectedModeIndex === 1) {
      return ShareMode.MARKDOWN
    }
    if (this.selectedModeIndex === 2) {
      return ShareMode.TEXT
    }
    return ShareMode.IMAGE
  }

  private readonly modeSegmentItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: pickLocalizedText('长图卡片', 'Image Card') },
    { text: 'Markdown' },
    { text: pickLocalizedText('纯文本', 'Plain Text') }
  ])

  private showShareToast(message: string | Resource, duration: number = 2000): void {
    showToast(this.getUIContext(), message, duration)
  }

  aboutToAppear(): void {
    this.updatePreviewText()
    void this.ensureShareModelIconsReady()
  }

  aboutToDisappear(): void {
    if (this.copyResetTimer !== -1) {
      clearTimeout(this.copyResetTimer)
      this.copyResetTimer = -1
    }
  }

  @Monitor('messages', 'conversationTitle', 'documentMode', 'documentTitle', 'documentContent')
  private onShareInputChanged(): void {
    this.updatePreviewText()
    void this.ensureShareModelIconsReady()
  }

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  private getBottomSafeInsetVp(): number {
    const raw = this.px2vp(getAppUiState().bottomAvoidHeight)
    return Math.max(12, raw > 0 ? raw + 6 : 16)
  }

  private hasAnyReasoning(): boolean {
    if (this.documentMode) {
      return false
    }
    for (let i = 0; i < this.messages.length; i++) {
      if (this.messages[i].reasoningContent.trim().length > 0) {
        return true
      }
    }
    return false
  }

  private updatePreviewText(): void {
    if (this.selectedMode === ShareMode.MARKDOWN) {
      this.previewText = this.documentMode
        ? this.shareService.convertDocumentToMarkdown(this.documentTitle, this.documentContent)
        : this.shareService.convertToMarkdown(this.messages, {
          conversationTitle: this.conversationTitle,
          includeReasoning: this.includeReasoning
        })
    } else if (this.selectedMode === ShareMode.TEXT) {
      this.previewText = this.documentMode
        ? this.shareService.convertDocumentToPlainText(this.documentTitle, this.documentContent)
        : this.shareService.convertToPlainText(this.messages, {
          conversationTitle: this.conversationTitle,
          includeReasoning: this.includeReasoning
        })
    }
  }

  private hasShareContent(): boolean {
    return this.documentMode ? this.documentContent.trim() !== '' : this.messages.length > 0
  }

  private resolveDocumentTitle(): string {
    const normalizedTitle = this.documentTitle.trim()
    return normalizedTitle !== '' ? normalizedTitle : 'Canvas'
  }

  private resolveShareTitle(suffix: string = ''): string {
    if (!this.documentMode) {
      const custom = this.conversationTitle.trim()
      if (custom !== '' && custom !== '新对话' && custom !== 'New Chat') {
        const safe = custom.replace(/[\\/:*?"<>|]/g, '_').substring(0, 48)
        return suffix !== '' ? `${safe}${suffix}` : safe
      }
      return suffix === '.md' ? 'conversation.md' : 'conversation'
    }
    const safeTitle = this.resolveDocumentTitle().replace(/[\\/:*?"<>|]/g, '_')
    if (suffix !== '' && safeTitle.toLowerCase().endsWith(suffix)) {
      return safeTitle
    }
    return `${safeTitle}${suffix}`
  }

  private extractErrorText(error: Object): string {
    const text = `${error}`
    if (text !== '' && text !== '[object Object]') {
      return text
    }
    const json = JSON.stringify(error)
    if (json !== '' && json !== '{}') {
      return json
    }
    return 'unknown error'
  }

  private buildContextSummaryLabel(): string {
    if (this.documentMode) {
      const len = this.selectedMode === ShareMode.IMAGE ? this.documentContent.length : this.previewText.length
      return pickLocalizedText(`Canvas 文稿 · ${len} 字`, `Canvas · ${len} chars`)
    }
    if (this.selectedMode === ShareMode.IMAGE) {
      return pickLocalizedText(`共 ${this.messages.length} 条对话消息`, `${this.messages.length} messages`)
    }
    return pickLocalizedText(
      `共 ${this.messages.length} 条消息 · ${this.previewText.length} 字`,
      `${this.messages.length} msgs · ${this.previewText.length} chars`
    )
  }

  private getTextPreviewBadgeLabel(): string {
    if (this.selectedMode === ShareMode.MARKDOWN) {
      return pickLocalizedText('Markdown 源码', 'Markdown Source')
    }
    return pickLocalizedText('纯文本 · 已去除 Markdown 符号', 'Plain Text · Markdown Stripped')
  }

  build() {
    HdsSheetContainer({
      title: this.documentMode
        ? pickLocalizedText('分享 Canvas 文稿', 'Share Canvas Document')
        : $r('app.string.share_title'),
      fillHeight: true,
      enableScrollEffect: false,
      onBack: (): void => {
        this.onClose()
      }
    }) {
      Column() {
        // 顶部分段控制器 + 选项摘要条
        Column({ space: 10 }) {
          ImmersiveSegmentButton({
            items: this.modeSegmentItems,
            selectedIndex: this.selectedModeIndex,
            segmentHeight: 38,
            selectedFontWeight: FontWeight.Medium,
            onSelectIndex: (index: number): void => {
              if (index !== this.selectedModeIndex) {
                this.selectedModeIndex = index
                this.copyCompleted = false
                this.updatePreviewText()
              }
            }
          })

          if (this.hasShareContent()) {
            Row({ space: 8 }) {
              Text(this.buildContextSummaryLabel())
                .fontSize(12)
                .fontColor($r('app.color.text_caption'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)

              if (this.hasAnyReasoning()) {
                Row({ space: 5 }) {
                  SymbolGlyph($r('sys.symbol.AI_deep_thinking'))
                    .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                    .fontSize(13)
                    .fontColor([this.includeReasoning ? this.themePrimary : $r('app.color.text_secondary')])
                  Text(pickLocalizedText('包含思考', 'Thinking'))
                    .fontSize(12)
                    .fontWeight(this.includeReasoning ? FontWeight.Medium : FontWeight.Regular)
                    .fontColor(this.includeReasoning ? this.themePrimary : $r('app.color.text_secondary'))
                }
                .height(28)
                .padding({ left: 10, right: 10 })
                .borderRadius(14)
                .backgroundColor(this.includeReasoning
                  ? withColorAlpha(this.themePrimary, this.isDarkMode ? '28' : '16')
                  : getSheetSectionCardBg(this.isDarkMode))
                .border({
                  width: 0.5,
                  color: this.includeReasoning
                    ? withColorAlpha(this.themePrimary, '66')
                    : getSheetSectionCardBorder(this.isDarkMode)
                })
                .alignItems(VerticalAlign.Center)
                .onClick((): void => {
                  this.includeReasoning = !this.includeReasoning
                  this.updatePreviewText()
                })
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 8 })

        // 中部预览舞台（clip 严格隔离滚动内容，避免滑入上下沉浸材质外扩区引起逐帧重采样卡顿）
        Column() {
          if (!this.hasShareContent()) {
            this.EmptyStateView()
          } else if (this.selectedMode === ShareMode.IMAGE) {
            Column() {
              List() {
                ListItem() {
                  if (this.documentMode) {
                    ShareDocumentCard({
                      title: this.resolveDocumentTitle(),
                      content: this.documentContent,
                      updatedAt: this.documentUpdatedAt,
                      appName: 'XCube'
                    })
                      .onSizeChange((_old: SizeOptions, next: SizeOptions) => {
                        const h = Number(next.height)
                        const w = Number(next.width)
                        if (Number.isFinite(h) && h > 0) {
                          this.cardContentHeight = h
                        }
                        if (Number.isFinite(w) && w > 0) {
                          this.cardContentWidth = w
                        }
                      })
                  } else {
                    ShareMessageCard({
                      messages: this.messages,
                      conversationTitle: this.conversationTitle,
                      includeReasoning: this.includeReasoning,
                      appName: 'XCube',
                      currentModelId: this.currentModelId,
                      iconRenderVersion: this.iconRenderVersion
                    })
                      .onSizeChange((_old: SizeOptions, next: SizeOptions) => {
                        const h = Number(next.height)
                        const w = Number(next.width)
                        if (Number.isFinite(h) && h > 0) {
                          this.cardContentHeight = h
                        }
                        if (Number.isFinite(w) && w > 0) {
                          this.cardContentWidth = w
                        }
                      })
                  }
                }
                .width('100%')
              }
              .width('100%')
              .layoutWeight(1)
              .borderRadius(18)
              .clip(true)
              .scrollBar(BarState.Off)
              .edgeEffect(EdgeEffect.Spring)
            }
            .width('100%')
            .layoutWeight(1)
            .padding({ left: 16, right: 16, top: 4, bottom: 10 })
          } else {
            this.TextPreviewCard()
          }
        }
        .width('100%')
        .layoutWeight(1)
        .clip(true)

        // 底部沉浸光感双操作栏
        this.BottomActionBar()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
    }
  }

  @Builder
  private EmptyStateView() {
    Column({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
          .fontSize(26)
          .fontColor([$r('app.color.text_tertiary')])
      }
      .width(56)
      .height(56)
      .borderRadius(18)
      .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
      .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })

      Text($r('app.string.share_no_content'))
        .fontSize(15)
        .fontColor($r('app.color.text_secondary'))
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private TextPreviewCard() {
    Column() {
      Column() {
        Row({ space: 8 }) {
          SymbolGlyph(this.selectedMode === ShareMode.MARKDOWN
            ? $r('sys.symbol.doc_text')
            : $r('sys.symbol.text_alignleft'))
            .renderingStrategy(SymbolRenderingStrategy.SINGLE)
            .fontSize(14)
            .fontColor([this.themePrimary])

          Text(this.getTextPreviewBadgeLabel())
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 9 })
        .alignItems(VerticalAlign.Center)

        Divider()
          .strokeWidth(0.5)
          .color(this.dividerColor)

        Scroll() {
          Text(this.previewText)
            .fontSize(13.5)
            .fontColor($r('app.color.text_primary'))
            .lineHeight(21)
            .width('100%')
            .textAlign(TextAlign.Start)
            .copyOption(CopyOptions.LocalDevice)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 14, right: 14, top: 12, bottom: 14 })
        .align(Alignment.TopStart)
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .layoutWeight(1)
      .borderRadius(18)
      .clip(true)
      .backgroundColor(getSheetSectionCardBg(this.isDarkMode))
      .border({ width: 0.5, color: getSheetSectionCardBorder(this.isDarkMode) })
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 16, right: 16, top: 4, bottom: 10 })
  }

  @Builder
  private BottomActionBar() {
    Row({ space: 12 }) {
      // 次动作：图片模式下「保存图片」，文本模式下「复制全文」
      Stack({ alignContent: Alignment.TopStart }) {
        ImmersiveButtonSurface({
          materialFactory: () => (createAppImmersiveMaterial({
            materialColor: Color.Transparent,
            interactive: true,
            lightEffect: { color: undefined }
          })),
          cornerRadius: 23
        }) {
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Row({ space: 6 }) {
              if (this.isSavingOrCopying) {
                LoadingProgress()
                  .width(16)
                  .height(16)
                  .color(getAppUiState().themeTextPrimary)
              } else {
                SymbolGlyph(this.selectedMode === ShareMode.IMAGE
                  ? $r('sys.symbol.square_and_arrow_down')
                  : (this.copyCompleted ? $r('sys.symbol.checkmark') : $r('sys.symbol.plus_square_on_square')))
                  .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                  .fontSize(15)
                  .fontColor([this.copyCompleted ? this.themePrimary : getAppUiState().themeTextPrimary])
              }
              Text(this.selectedMode === ShareMode.IMAGE
                ? pickLocalizedText('保存图片', 'Save Image')
                : (this.copyCompleted
                  ? pickLocalizedText('已复制', 'Copied')
                  : pickLocalizedText('复制全文', 'Copy All')))
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.copyCompleted ? this.themePrimary : getAppUiState().themeTextPrimary)
            }
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .height(46)
          .backgroundColor(Color.Transparent)
          .borderRadius(23)
          .enabled(!this.isSharing && !this.isSavingOrCopying && this.hasShareContent())
          .onClick(() => {
            if (this.selectedMode === ShareMode.IMAGE) {
              void this.handleSaveImage()
            } else {
              void this.handleCopyText()
            }
          })
        }
      }
      .layoutWeight(1)
      .height(46)
      .opacity(this.hasShareContent() ? 1 : 0.45)
      .enabled(!this.isSharing && !this.isSavingOrCopying && this.hasShareContent())
      .clip(false)

      // 主动作：系统分享
      Stack({ alignContent: Alignment.TopStart }) {
        ImmersiveButtonSurface({
          materialFactory: () => (createAppImmersiveMaterial({
            materialColor: withColorAlpha(this.themePrimary, '28'),
            interactive: true,
            lightEffect: { color: undefined }
          })),
          cornerRadius: 23
        }) {
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Row({ space: 6 }) {
              if (this.isSharing) {
                LoadingProgress()
                  .width(16)
                  .height(16)
                  .color(this.themePrimary)
              } else {
                SymbolGlyph($r('sys.symbol.share'))
                  .renderingStrategy(SymbolRenderingStrategy.SINGLE)
                  .fontSize(15)
                  .fontColor([this.themePrimary])
              }
              Text(this.isSharing ? $r('app.string.sharing') : $r('app.string.share_button'))
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.themePrimary)
            }
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .height(46)
          .backgroundColor(Color.Transparent)
          .borderRadius(23)
          .enabled(!this.isSharing && !this.isSavingOrCopying && this.hasShareContent())
          .onClick(() => {
            void this.handleShare()
          })
        }
      }
      .layoutWeight(1)
      .height(46)
      .opacity(this.hasShareContent() ? 1 : 0.45)
      .enabled(!this.isSharing && !this.isSavingOrCopying && this.hasShareContent())
      .clip(false)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: this.getBottomSafeInsetVp() })
    .border({ width: { top: 0.5 }, color: this.dividerColor })
  }

  // 离屏截图专用 Builder：根组件设置显式高度，确保覆盖完整海报长图
  @Builder
  private ShareCaptureCard() {
    Column() {
      if (this.documentMode) {
        ShareDocumentCard({
          title: this.resolveDocumentTitle(),
          content: this.documentContent,
          updatedAt: this.documentUpdatedAt,
          appName: 'XCube',
          framed: false
        })
      } else {
        ShareMessageCard({
          messages: this.messages,
          conversationTitle: this.conversationTitle,
          includeReasoning: this.includeReasoning,
          appName: 'XCube',
          currentModelId: this.currentModelId,
          iconRenderVersion: this.iconRenderVersion,
          framed: false
        })
      }
    }
    .width(this.cardContentWidth > 0 ? this.cardContentWidth : '100%')
    .height(this.getCaptureHeight())
    .backgroundColor(getSharePaperColor(getAppUiState().isDarkMode))
  }

  private getCaptureHeight(): number {
    if (this.cardContentHeight <= 0) {
      return 2000
    }
    return this.cardContentHeight
  }

  private getCaptureScale(): number {
    const density = display.getDefaultDisplaySync().densityPixels
    const pixelHeight = this.getCaptureHeight() * density
    if (pixelHeight <= 8192) {
      return 1
    }
    return 8192 / pixelHeight
  }

  private collectShareModelIds(): string[] {
    if (this.documentMode) {
      return []
    }
    const ids: string[] = []
    for (let i = 0; i < this.messages.length; i++) {
      const message = this.messages[i]
      const id = resolveShareModelIdentity(message.modelId, this.currentModelId, message.modelName)
      if (id !== '' && !ids.includes(id)) {
        ids.push(id)
      }
    }
    return ids
  }

  private async ensureShareModelIconsReady(): Promise<void> {
    if (this.iconPreloadTask !== null) {
      await this.iconPreloadTask
      return
    }

    const modelIds = this.collectShareModelIds()
    if (modelIds.length === 0) {
      return
    }

    this.iconPreloadTask = this.preloadShareModelIcons(modelIds)
    try {
      await this.iconPreloadTask
    } finally {
      this.iconPreloadTask = null
    }
  }

  private async preloadShareModelIcons(modelIds: string[]): Promise<void> {
    try {
      await Promise.all(modelIds.map(async (modelId: string): Promise<void> => {
        await preloadModelIcon(modelId)
      }))
    } catch (error) {
      console.warn('SharePreviewSheet', `[preloadShareModelIcons] preload failed: ${this.extractErrorText(error)}`)
    } finally {
      this.iconRenderVersion += 1
    }
  }

  private async handleCopyText(): Promise<void> {
    if (!this.hasShareContent() || this.previewText === '') {
      return
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.previewText)
      await pasteboard.getSystemPasteboard().setData(data)
      this.copyCompleted = true
      if (this.copyResetTimer !== -1) {
        clearTimeout(this.copyResetTimer)
      }
      this.copyResetTimer = setTimeout((): void => {
        this.copyCompleted = false
        this.copyResetTimer = -1
      }, 1800)
      this.showShareToast($r('app.string.copy_success'))
    } catch (error) {
      console.error('SharePreviewSheet', `[handleCopyText] failed: ${JSON.stringify(error)}`)
      this.showShareToast(pickLocalizedText('复制失败', 'Copy failed'))
    }
  }

  private async handleSaveImage(): Promise<void> {
    if (!this.hasShareContent() || this.isSavingOrCopying || this.isSharing) {
      return
    }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    if (!context) {
      this.showShareToast($r('app.string.share_context_unavailable'))
      return
    }
    this.isSavingOrCopying = true
    let tempFilePath = ''
    try {
      this.shareService.init(context)
      await this.ensureShareModelIconsReady()
      const scale = this.getCaptureScale()
      tempFilePath = await this.shareService.captureBuilderAsImage((): void => {
        this.ShareCaptureCard()
      }, this.getUIContext(), scale)

      const result = await this.shareService.saveImageToAlbum(tempFilePath, 'xcube_share')
      if (result.success) {
        this.showShareToast(pickLocalizedText('已保存到相册', 'Saved to Gallery'))
      } else if (result.errorMessage !== 'cancelled') {
        this.showShareToast(result.errorMessage !== '' ? result.errorMessage : pickLocalizedText('保存失败', 'Save failed'))
      }
    } catch (e) {
      const errorMessage = this.extractErrorText(e)
      console.error('SharePreviewSheet', `[handleSaveImage] failed: ${errorMessage}`)
      if (errorMessage.indexOf('截图失败') >= 0) {
        this.showShareToast($r('app.string.share_snapshot_failed'))
      } else {
        this.showShareToast(pickLocalizedText('保存图片失败', 'Failed to save image'))
      }
    } finally {
      if (tempFilePath !== '') {
        try {
          fileIo.unlinkSync(tempFilePath)
        } catch (_err) {
        }
      }
      this.isSavingOrCopying = false
    }
  }

  private async handleShare(): Promise<void> {
    if (!this.hasShareContent() || this.isSharing) {
      this.showShareToast($r('app.string.share_no_content'))
      return
    }

    this.isSharing = true
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext
      if (!context) {
        this.showShareToast($r('app.string.share_context_unavailable'))
        this.isSharing = false
        return
      }
      this.shareService.init(context)

      if (this.selectedMode === ShareMode.IMAGE) {
        await this.shareAsImage()
      } else if (this.selectedMode === ShareMode.MARKDOWN) {
        const content = this.documentMode
          ? this.shareService.convertDocumentToMarkdown(this.documentTitle, this.documentContent)
          : this.shareService.convertToMarkdown(this.messages, {
            conversationTitle: this.conversationTitle,
            includeReasoning: this.includeReasoning
          })
        const result = await this.shareService.shareText(content, this.resolveShareTitle('.md'))
        if (!result.success) {
          this.showShareToast(result.errorMessage !== '' ? result.errorMessage : $r('app.string.share_failed'))
        }
      } else {
        const content = this.documentMode
          ? this.shareService.convertDocumentToPlainText(this.documentTitle, this.documentContent)
          : this.shareService.convertToPlainText(this.messages, {
            conversationTitle: this.conversationTitle,
            includeReasoning: this.includeReasoning
          })
        const result = await this.shareService.shareText(content, this.resolveShareTitle())
        if (!result.success) {
          this.showShareToast(result.errorMessage !== '' ? result.errorMessage : $r('app.string.share_failed'))
        }
      }
    } catch (e) {
      console.error('SharePreviewSheet', `分享失败: ${JSON.stringify(e)}`)
      this.showShareToast($r('app.string.share_failed'))
    } finally {
      this.isSharing = false
    }
  }

  private async shareAsImage(): Promise<void> {
    try {
      await this.ensureShareModelIconsReady()
      const scale = this.getCaptureScale()
      const filePath = await this.shareService.captureBuilderAsImage((): void => {
        this.ShareCaptureCard()
      }, this.getUIContext(), scale)

      const result = await this.shareService.shareImage(filePath, this.resolveShareTitle())
      if (!result.success) {
        this.showShareToast(result.errorMessage !== '' ? result.errorMessage : $r('app.string.share_failed'))
      }
    } catch (e) {
      const errorMessage = this.extractErrorText(e)
      console.error('SharePreviewSheet', `[shareAsImage] 图片分享失败: ${errorMessage}`)
      if (errorMessage.indexOf('截图失败') >= 0) {
        this.showShareToast($r('app.string.share_snapshot_failed'))
      } else {
        this.showShareToast($r('app.string.share_failed'))
      }
    }
  }
}
