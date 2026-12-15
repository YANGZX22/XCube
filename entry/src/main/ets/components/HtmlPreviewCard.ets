import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { AdaptiveBindSheetSize, withAdaptiveSheetOptions } from '../utils/AdaptiveSheetOptions'
import { webview } from '@kit.ArkWeb'
import { pasteboard } from '@kit.BasicServicesKit'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { getAppUiState, observeAppUiState } from '../state/AppUiState'
import { HdsSheetContainer } from './HdsSheetContainer'
import { ChatRichContentSurface } from './ChatRichContentSurface'
import { VisualEffectsMode } from '../models/ThemeColors'
import { MANUSCRIPT_BODY_FONT, MANUSCRIPT_COMPACT_BAR_HEIGHT } from '../utils/ManuscriptVisualUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'

const DOMAIN = 0x0002
const TAG = 'HtmlPreviewCard'

@ComponentV2
export struct HtmlPreviewCard {
  @Param htmlCode: string = ''
  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }
  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }
  @Local activeTab: number = 1
  @Local showFullScreen: boolean = false
  @Local copyBtnPressed: boolean = false
  @Local fullScreenBtnPressed: boolean = false
  // Web 组件需要始终保持实例，避免被 if/else 销毁重建
  private previewWebController: webview.WebviewController = new webview.WebviewController()
  private fullScreenWebController: webview.WebviewController = new webview.WebviewController()
  private isPreviewWebReady: boolean = false
  private darkModeObserverDisposer: (() => void) | null = null
  @Event onCopyCode: (code: string) => void = () => {
  }

  private getWrappedHtml(): string {
    const bgColor = this.isDarkMode ? '#1a1a1a' : '#ffffff'
    const textColor = this.isDarkMode ? '#e0e0e0' : '#333333'
    return '<!DOCTYPE html><html><head>' +
      '<meta charset="utf-8">' +
      '<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">' +
      '<style>' +
      '* { box-sizing: border-box; margin: 0; padding: 0; }' +
      'html, body { padding: 12px; font-family: HarmonyOS Sans, -apple-system, sans-serif; ' +
      'background: ' + bgColor + '; color: ' + textColor + '; overflow-x: hidden; }' +
      'img { max-width: 100%; height: auto; }' +
      'table { border-collapse: collapse; width: 100%; }' +
      'th, td { border: 1px solid ' + (this.isDarkMode ? '#444' : '#ddd') + '; padding: 8px; text-align: left; }' +
      'th { background: ' + (this.isDarkMode ? '#2a2a2a' : '#f5f5f5') + '; }' +
      'a { color: ' + (this.isDarkMode ? '#A99DFF' : '#7A68F0') + '; }' +
      'pre, code { font-family: monospace; }' +
      'pre { padding: 12px; border-radius: 8px; overflow-x: auto; ' +
      'background: ' + (this.isDarkMode ? '#0d0d0d' : '#f6f8fa') + '; }' +
      '</style></head><body>' +
      this.htmlCode +
      '</body></html>'
  }

  private getDataUrl(): string {
    return 'data:text/html;charset=utf-8,' + encodeURIComponent(this.getWrappedHtml())
  }

  private reloadPreview(): void {
    if (this.isPreviewWebReady) {
      try {
        this.previewWebController.loadUrl(this.getDataUrl())
      } catch (e) {
        hilog.error(DOMAIN, TAG, 'Failed to reload preview')
      }
    }
  }

  @Monitor('htmlCode')
  onHtmlCodeChange(): void {
    this.reloadPreview()
  }

  onDarkModeChange(): void {
    this.reloadPreview()
  }

  aboutToAppear(): void {
    if (this.darkModeObserverDisposer === null) {
      this.darkModeObserverDisposer = observeAppUiState('isDarkMode', (): void => {
        this.onDarkModeChange()
      })
    }
  }

  aboutToDisappear(): void {
    if (this.darkModeObserverDisposer !== null) {
      this.darkModeObserverDisposer()
      this.darkModeObserverDisposer = null
    }
  }

  private copyToClipboard(text: string): void {
    try {
      const pasteboardData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)
      const systemPasteboard = pasteboard.getSystemPasteboard()
      systemPasteboard.setData(pasteboardData)
    } catch (error) {
      hilog.error(DOMAIN, TAG, `Copy to clipboard failed: ${JSON.stringify(error)}`)
    }
  }

  @Builder
  private ManuscriptTab(label: string, tab: number) {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      Text(label)
        .fontFamily(MANUSCRIPT_BODY_FONT)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.activeTab === tab ? this.themePrimary : getAppUiState().themeTextSecondary)
        .letterSpacing(2.2)
        .padding({ bottom: 4 })
        .border({
          width: this.activeTab === tab ? { bottom: 1 } : 0,
          color: this.themePrimary
        })
        .animation({ duration: 250, curve: Curve.EaseOut })
    }
    .height(MANUSCRIPT_COMPACT_BAR_HEIGHT)
    .padding({ left: 2, right: 2 })
    .backgroundColor(Color.Transparent)
    .borderRadius(0)
    .onClick(() => {
      this.getUIContext().animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
        this.activeTab = tab
      })
    })
  }

  @Builder
  private ManuscriptIconButton(symbol: Resource, pressed: boolean, onTap: () => void,
    onPressed: (pressed: boolean) => void) {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      SymbolGlyph(symbol)
        .fontSize(18)
        .fontColor([pressed ? this.themePrimary : getAppUiState().themeTextSecondary])
    }
    .width(MANUSCRIPT_COMPACT_BAR_HEIGHT)
    .height(MANUSCRIPT_COMPACT_BAR_HEIGHT)
    .padding(0)
    .backgroundColor(Color.Transparent)
    .borderRadius(0)
    .responseRegion({ x: -4, y: -4, width: 44, height: 44 })
    .onTouch((event: TouchEvent) => {
      onPressed(event.type === TouchType.Down)
    })
    .onClick(() => {
      onTap()
    })
  }

  @Builder
  private ManuscriptCodeView() {
    Scroll() {
      Column() {
        ForEach(this.htmlCode.split('\n'), (line: string, index: number) => {
          Row() {
            Text(`${index + 1}`)
              .width(34)
              .fontFamily('monospace')
              .fontSize(11)
              .fontColor(getAppUiState().themeTextTertiary)
              .fontFeature('tnum')
              .textAlign(TextAlign.End)
              .padding({ right: 10 })

            Text(line.length > 0 ? line : ' ')
              .layoutWeight(1)
              .fontFamily('monospace')
              .fontSize(12.5)
              .fontColor(getAppUiState().themeTextPrimary)
              .lineHeight(20)
              .padding({ left: 14 })
              .border({ width: { left: 1 }, color: getAppUiState().themeDivider })
          }
          .width('100%')
          .constraintSize({ minHeight: 20 })
          .alignItems(VerticalAlign.Top)
        }, (_line: string, index: number) => `${index}`)
      }
      .width('100%')
    }
    .width('100%')
    .constraintSize({ maxHeight: 320 })
    .padding({ left: 18, right: 18, top: 16, bottom: 16 })
    .scrollBar(BarState.Auto)
    .backgroundColor(Color.Transparent)
  }

  @Builder
  private ManuscriptCard() {
    Column() {
      Row({ space: 24 }) {
        this.ManuscriptTab('CODE', 0)
        this.ManuscriptTab('PREVIEW', 1)

        Blank()

        this.ManuscriptIconButton(
          $r('sys.symbol.checkmark_square_on_square'),
          this.copyBtnPressed,
          (): void => {
            this.copyToClipboard(this.htmlCode)
            this.onCopyCode(this.htmlCode)
          },
          (pressed: boolean): void => {
            this.copyBtnPressed = pressed
          }
        )
        this.ManuscriptIconButton(
          $r('sys.symbol.arrow_up_left_and_arrow_down_right'),
          this.fullScreenBtnPressed,
          (): void => {
            this.showFullScreen = true
          },
          (pressed: boolean): void => {
            this.fullScreenBtnPressed = pressed
          }
        )
      }
      .width('100%')
      .height(MANUSCRIPT_COMPACT_BAR_HEIGHT)
      .padding({ left: 14, right: 8 })
      .alignItems(VerticalAlign.Center)
      .border({ width: { bottom: 1 }, color: getAppUiState().themeDivider })

      if (this.activeTab === 0) {
        this.ManuscriptCodeView()
      }

      Column() {
        Web({ src: this.getDataUrl(), controller: this.previewWebController })
          .width('100%')
          .height(this.activeTab === 1 ? 300 : 0)
          .visibility(this.activeTab === 1 ? Visibility.Visible : Visibility.Hidden)
          .onControllerAttached(() => {
            this.isPreviewWebReady = true
          })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .backgroundColor(this.isDarkMode ? '#1a1a1a' : '#ffffff')
      }
      .width('100%')
      .height(this.activeTab === 1 ? 320 : 0)
      .padding(this.activeTab === 1 ? 10 : 0)
      .visibility(this.activeTab === 1 ? Visibility.Visible : Visibility.Hidden)
      .backgroundColor(getAppUiState().themeBackground)
      .animation({ duration: 250, curve: Curve.EaseOut })

      Row() {
        Text('— fig. 1 · HTML —')
          .fontFamily(MANUSCRIPT_BODY_FONT)
          .fontSize(10)
          .fontColor(getAppUiState().themeTextTertiary)
          .fontFeature('tnum')
          .letterSpacing(1.8)
      }
      .width('100%')
      .height(32)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .border({ width: { top: 1 }, color: getAppUiState().themeDivider })
    }
    .width('100%')
    .backgroundColor(getAppUiState().themeSurface)
    .borderRadius(3)
    .border({ width: 1, color: getAppUiState().themeDivider })
    .clip(true)
    .margin({ top: 18, bottom: 18 })
    .bindSheet($$this.showFullScreen, this.FullScreenBuilder(), withAdaptiveSheetOptions({
      systemMaterial: createAppImmersiveMaterial(),
      height: SheetSize.LARGE,
      detents: [SheetSize.LARGE],
      dragBar: true,
      showClose: false
    }, AdaptiveBindSheetSize.WIDE))
  }

  @Builder
  private PreviewCardContent() {
    Column() {
      // Tab 栏
      Row() {
        // 代码 Tab
        Row() {
          Text('</>')
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.activeTab === 0 ? this.themePrimary : $r('app.color.text_tertiary'))
          Text(pickLocalizedText('代码', 'Code'))
            .fontSize(13)
            .fontWeight(this.activeTab === 0 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.activeTab === 0 ? this.themePrimary : $r('app.color.text_secondary'))
            .margin({ left: 4 })
        }
        .height(30)
        .padding({ left: 10, right: 10 })
        .backgroundColor(this.activeTab === 0 ? this.themePrimaryLight : Color.Transparent)
        .borderRadius(8)
        .onClick(() => {
          this.activeTab = 0
        })

        // 预览 Tab
        Row() {
          SymbolGlyph($r('sys.symbol.eye'))
            .fontSize(14)
            .fontColor([this.activeTab === 1 ? this.themePrimary : $r('app.color.text_tertiary')])
          Text(pickLocalizedText('预览', 'Preview'))
            .fontSize(13)
            .fontWeight(this.activeTab === 1 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.activeTab === 1 ? this.themePrimary : $r('app.color.text_secondary'))
            .margin({ left: 4 })
        }
        .height(30)
        .padding({ left: 10, right: 10 })
        .backgroundColor(this.activeTab === 1 ? this.themePrimaryLight : Color.Transparent)
        .borderRadius(8)
        .margin({ left: 4 })
        .onClick(() => {
          this.activeTab = 1
        })

        Blank()

        // 复制按钮（仅代码模式）
        if (this.activeTab === 0) {
          Row() {
            SymbolGlyph($r('sys.symbol.checkmark_square_on_square'))
              .fontSize(14)
              .fontColor([$r('app.color.text_tertiary')])
          }
          .width(28)
          .height(28)
          .borderRadius(14)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.copyBtnPressed ? getAppUiState().themePrimaryLight : Color.Transparent)
          .scale({ x: this.copyBtnPressed ? 0.9 : 1, y: this.copyBtnPressed ? 0.9 : 1 })
          .animation({ duration: 150, curve: Curve.EaseOut })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.copyBtnPressed = true
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.copyBtnPressed = false
            }
          })
          .onClick(() => {
            this.copyToClipboard(this.htmlCode)
            this.onCopyCode(this.htmlCode)
          })
        }

        // 全屏按钮（仅预览模式）
        if (this.activeTab === 1) {
          Row() {
            SymbolGlyph($r('sys.symbol.arrow_up_left_and_arrow_down_right'))
              .fontSize(14)
              .fontColor([$r('app.color.text_tertiary')])
          }
          .width(28)
          .height(28)
          .borderRadius(14)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.fullScreenBtnPressed ? getAppUiState().themePrimaryLight : Color.Transparent)
          .scale({ x: this.fullScreenBtnPressed ? 0.9 : 1, y: this.fullScreenBtnPressed ? 0.9 : 1 })
          .animation({ duration: 150, curve: Curve.EaseOut })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.fullScreenBtnPressed = true
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.fullScreenBtnPressed = false
            }
          })
          .onClick(() => {
            this.showFullScreen = true
          })
        }
      }
      .width('100%')
      .padding({ left: 8, right: 8, top: 6, bottom: 6 })
      .backgroundColor($r('app.color.surface'))

      Divider()
        .color(getAppUiState().themePrimaryLight)

      // 代码视图（条件渲染，轻量组件无销毁问题）
      if (this.activeTab === 0) {
        Scroll() {
          Text(this.htmlCode)
            .fontSize(12)
            .fontFamily('monospace')
            .fontColor(this.isDarkMode ? '#E0E0E0' : '#333333')
            .lineHeight(18)
            .width('100%')
        }
        .width('100%')
        .constraintSize({ maxHeight: 300 })
        .padding(12)
        .scrollBar(BarState.Auto)
      }

      // 预览 Web 视图（始终渲染，用 visibility 切换，避免 WebView 销毁重建）
      Web({ src: this.getDataUrl(), controller: this.previewWebController })
        .width('100%')
        .height(this.activeTab === 1 ? 300 : 0)
        .visibility(this.activeTab === 1 ? Visibility.Visible : Visibility.Hidden)
        .onControllerAttached(() => {
          this.isPreviewWebReady = true
          hilog.info(DOMAIN, TAG, 'Preview Web controller attached')
        })
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .backgroundColor(this.isDarkMode ? '#1a1a1a' : '#ffffff')
    }
    .width('100%')
    .borderRadius(12)
    .clip(true)
  }

  build() {
    if (this.isManuscriptMode) {
      this.ManuscriptCard()
    } else {
      ChatRichContentSurface({ content: (): void => { this.PreviewCardContent() } })
        .margin({ top: 8, bottom: 4 })
        .bindSheet($$this.showFullScreen, this.FullScreenBuilder(), withAdaptiveSheetOptions({
          systemMaterial: createAppImmersiveMaterial(),
          height: SheetSize.LARGE,
          detents: [SheetSize.LARGE],
          dragBar: true,
          showClose: false
        }, AdaptiveBindSheetSize.WIDE))
    }
  }

  @Builder
  FullScreenBuilder() {
    HdsSheetContainer({
      title: pickLocalizedText('HTML 预览', 'HTML Preview'),
      fillHeight: true,
      backgroundColorValue: $r('app.color.background'),
      onBack: (): void => {
        this.showFullScreen = false
      }
    }) {
      Web({ src: this.getDataUrl(), controller: this.fullScreenWebController })
        .width('100%')
        .height('100%')
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .backgroundColor(this.isDarkMode ? '#1a1a1a' : '#ffffff')
    }
  }
}
