import { ChatMarkdownPalette } from '../models/ChatMarkdownPalette'
import { Markdown, MarkdownController, TextSelectionActionContext, TextSelectionActionItem } from '@luvi/lv-markdown-in'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { ChatMarkdownHybridRenderer } from './ChatMarkdownHybridRenderer'
import { chatRichContentBackdrop } from './ChatRichContentSurface'
import { chatMarkdownImageMaterial } from './MarkdownMediaMaterial'
import { chatMarkdownImageSpan, MarkdownImageFeedbackHost, PendingImageSpans } from './MarkdownImageFeedback'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { MarkdownRenderer } from '../services/PreferencesService'
import { getAppUiState, observeAppUiState } from '../state/AppUiState'
import { SettingsManager } from '../viewmodels/SettingsManager'
import { ensureLvMarkdownCodeFont } from '../utils/LvMarkdownFontUtils'
import { getLvMarkdownSelectionMenuOptions } from '../utils/LvMarkdownMenuUtils'
import {
  getMarkdownBlockSpacing,
  getMarkdownQuotePadding,
  getMarkdownTextLineHeight,
  getMarkdownTitleLineHeights,
  getMarkdownTitleSizes
} from '../utils/MarkdownTypographyUtils'

const CHAT_MARKDOWN_BACKDROP = wrapBuilder(chatRichContentBackdrop)
const CHAT_MARKDOWN_IMAGE = wrapBuilder(chatMarkdownImageMaterial)
const CHAT_MARKDOWN_IMAGE_SPAN = wrapBuilder(chatMarkdownImageSpan)

@ComponentV2
struct ChatLvMarkdownRenderer {
  @Provider('pendingMarkdownImages') pendingImages: PendingImageSpans = new PendingImageSpans()
  @Param useRichBlockMaterial: boolean = false
  @Param content: string = ''
  @Param isInputEnded: boolean = true
  @Param allowAnnotations: boolean = false
  @Event onAnnotateSelection: (quote: string) => void = () => {}
  @Param chatFontSize: number = 15
  @Param compact: boolean = false
  @Param latexFontSize: number = 0
  @Param textColorOverride: string = ''
  @Param titleColorOverride: string = ''
  @Param textTypeface: string = 'HarmonyOS Sans'
  @Param themeRenderKey: string = ''
  @Param paletteOverride: ChatMarkdownPalette | undefined = undefined
  @Param syncRender: boolean = false
  @Param disableSelection: boolean = false

  @Event onOpenLink: (title: string, url: string) => void =
    (_title: string, _url: string): void => {}
  @Event onImageClick: (src: string) => void = (_src: string): void => {}
  @Event onCopyText: (text: string) => void = (_text: string): void => {}
  @Event onCopyCode: (code: string) => void = (_code: string): void => {}

  private controller: MarkdownController = new MarkdownController()
  private configuredSignature: string = ''
  private codeFontFamily: string = ensureLvMarkdownCodeFont()
  @Local private themeRefreshVersion: number = 0
  private themeObserverDisposer: (() => void) | null = null
  private codeDisplayObserverDisposer: (() => void) | null = null

  aboutToAppear(): void {
    if (this.codeDisplayObserverDisposer === null) {
      this.codeDisplayObserverDisposer = observeAppUiState([
        AppStorageKeys.CODE_BLOCK_WRAP_LINES,
        AppStorageKeys.CODE_BLOCK_SHOW_LINE_NUMBERS
      ], (): void => {
        const state = getAppUiState()
        this.controller.setCodeBlockWrapState(state.codeBlockWrapLines)
        this.controller.setCodeBlockIdxState(state.codeBlockShowLineNumbers)
      })
    }
    if (this.paletteOverride || this.themeObserverDisposer !== null) {
      return
    }
    this.themeObserverDisposer = observeAppUiState([
      AppStorageKeys.IS_DARK_MODE,
      AppStorageKeys.THEME_MARKDOWN_TITLE,
      AppStorageKeys.THEME_MARKDOWN_TEXT,
      AppStorageKeys.THEME_MARKDOWN_LINK,
      AppStorageKeys.THEME_MARKDOWN_LINK_BG,
      AppStorageKeys.THEME_MARKDOWN_CODE_BG,
      AppStorageKeys.THEME_MARKDOWN_CODE_TEXT,
      AppStorageKeys.THEME_MARKDOWN_QUOTE_BG,
      AppStorageKeys.THEME_MARKDOWN_TABLE_BG,
      AppStorageKeys.THEME_MARKDOWN_TABLE_HEADER_BG,
      AppStorageKeys.THEME_MARKDOWN_TABLE_ALT_BG,
      AppStorageKeys.THEME_MARKDOWN_TABLE_BORDER
    ], (): void => {
      // lv 将主题保存在控制器里，列表复用或 Canvas 不重建时必须主动刷新控制器。
      this.configuredSignature = ''
      this.configureController()
      this.themeRefreshVersion++
    })
  }

  aboutToDisappear(): void {
    if (this.codeDisplayObserverDisposer !== null) {
      this.codeDisplayObserverDisposer()
      this.codeDisplayObserverDisposer = null
    }
    if (this.themeObserverDisposer === null) {
      return
    }
    this.themeObserverDisposer()
    this.themeObserverDisposer = null
  }

  private parseThemeColor(value: string, fallback: number): number {
    let color = value.trim()
    if (color.startsWith('#')) {
      color = color.substring(1)
    }
    if (color.length === 3) {
      color = color[0] + color[0] + color[1] + color[1] + color[2] + color[2]
    }
    if (color.length === 6) {
      const parsed = Number.parseInt(color, 16)
      return Number.isNaN(parsed) ? fallback : 0xFF000000 + parsed
    }
    if (color.length === 8) {
      const parsed = Number.parseInt(color, 16)
      return Number.isNaN(parsed) ? fallback : parsed
    }
    return fallback
  }

  private buildConfigurationSignature(): string {
    const uiState = this.paletteOverride ?? getAppUiState()
    return [
      this.themeRenderKey,
      this.useRichBlockMaterial.toString(),
      this.chatFontSize.toString(),
      this.isInputEnded ? 'ended' : 'streaming',
      this.allowAnnotations ? pickLocalizedText('添加到对话', 'Add to chat') : '',
      this.compact ? 'compact' : 'normal',
      this.latexFontSize.toString(),
      this.textColorOverride,
      this.titleColorOverride,
      this.textTypeface,
      this.syncRender ? 'sync' : 'async',
      this.disableSelection ? 'nosel' : 'sel',
      uiState.isDarkMode ? 'dark' : 'light',
      uiState.themeMarkdownTitle,
      uiState.themeMarkdownText,
      uiState.themeMarkdownLink,
      uiState.themeMarkdownLinkBg,
      uiState.themeMarkdownCodeBg,
      uiState.themeMarkdownCodeText,
      uiState.themeMarkdownQuoteBg,
      uiState.themeMarkdownTableBg,
      uiState.themeMarkdownTableHeaderBg,
      uiState.themeMarkdownTableAltBg,
      uiState.themeMarkdownTableBorder
    ].join('|')
  }

  private configureController(): MarkdownController {
    const signature = this.buildConfigurationSignature()
    if (signature === this.configuredSignature) {
      return this.controller
    }

    const uiState = this.paletteOverride ?? getAppUiState()
    const textSize = Math.max(this.chatFontSize - (this.compact ? 2 : 1), 10)
    const codeTextSize = Math.max(textSize - 1, 10)
    const titleSizes = getMarkdownTitleSizes(textSize, this.compact)
    const textColor = this.textColorOverride !== '' ? this.textColorOverride : uiState.themeMarkdownText
    const titleColor = this.titleColorOverride !== '' ? this.titleColorOverride : uiState.themeMarkdownTitle
    const codeTheme = uiState.isDarkMode ? 'dark' : 'light'
    const shouldRefreshCodeTheme = this.controller.getCodeBlockTheme() !== codeTheme
    const shouldRefreshMermaidTheme = this.controller.getMermaidTheme() !== codeTheme
    const latexColor = this.parseThemeColor(textColor, uiState.isDarkMode ? 0xFFE7E0D4 : 0xFF3D3830)

    this.controller
      .setTitleColor(titleColor)
      .setTitleSize(titleSizes)
      .setTitleLineHeight(getMarkdownTitleLineHeights(titleSizes, this.compact))
      .setTitleFontFamily(this.textTypeface)
      .setTextColor(textColor)
      .setTextSize(textSize)
      .setTextLineHeight(getMarkdownTextLineHeight(textSize, this.compact))
      .setTextFontFamily(this.textTypeface)
      .setQuoteTextColor(textColor)
      .setQuoteBackgroundColor(uiState.themeMarkdownQuoteBg)
      .setQuoteBorderColor(uiState.themeMarkdownLink)
      .setQuotePadding(getMarkdownQuotePadding(textSize, this.compact))
      .setHyperlinkTextColor(uiState.themeMarkdownLink)
      .setHyperlinkTextSize(textSize)
      .setHyperlinkBackgroundColor(uiState.themeMarkdownLinkBg)
      .setInlineCodeColor(uiState.themeMarkdownCodeText)
      .setInlineCodeBackgroundColor(uiState.themeMarkdownCodeBg)
      .setCodeBlockFontFamily(this.codeFontFamily)
      .setCodeBlockTextStyle(
        codeTextSize,
        getMarkdownTextLineHeight(codeTextSize, this.compact)
      )
      .setCodeBlockWrapState(getAppUiState().codeBlockWrapLines)
      .setCodeBlockIdxState(getAppUiState().codeBlockShowLineNumbers)
      .setCodeBlockWrapChangeListener((wrap: boolean): void => {
        SettingsManager.getInstance().setCodeBlockWrapLines(wrap).catch((error: Object): void => {
          console.error('ChatMarkdownRenderer', `Failed to persist code wrap state: ${JSON.stringify(error)}`)
        })
      })
      .setCodeBlockIdxChangeListener((show: boolean): void => {
        SettingsManager.getInstance().setCodeBlockShowLineNumbers(show).catch((error: Object): void => {
          console.error('ChatMarkdownRenderer', `Failed to persist code line-number state: ${JSON.stringify(error)}`)
        })
      })
      .setCodeBlockAutoCollapseEnable(false)
      .setLatexMathTextColor(latexColor)
      .setLatexMathTextSize(this.latexFontSize > 0 ? this.latexFontSize : this.chatFontSize + (this.compact ? 0 : 2))
      .setTableBackgroundColor(uiState.themeMarkdownTableBg)
      .setTableTitleBackgroundColor(uiState.themeMarkdownTableHeaderBg)
      .setTableInterleaveBackgroundColor(uiState.themeMarkdownTableAltBg)
      .setTableTitleTextColor(titleColor)

    this.controller.setTableInterleaveTextColor(textColor)
    this.controller.setTableNormalTextColor(textColor)

    this.controller
      .setTableOuterBorderColor(this.useRichBlockMaterial ? Color.Transparent : uiState.themeMarkdownTableBorder)
      .setTableInnerBorderColor(uiState.themeMarkdownTableBorder)
      .setUlPointColor(textColor)
      .setLineColor(uiState.themeMarkdownTableBorder)
      .setFootnoteTextColor(uiState.themeMarkdownLink)
      .setTodoSelectedColor(uiState.themeMarkdownLink)
      .setMermaidEnable(true)
      .setSetextHeadingEnable(true)
      .setThreadRenderEnable(!this.syncRender)
      .setTextSelectionEnable(!this.syncRender && !this.disableSelection && this.isInputEnded)
      .setHyperlinkClickListener((title: string, src: string): boolean => {
        this.onOpenLink(title, src)
        return true
      })
      .setImageClickListener((src: string): boolean => {
        this.onImageClick(src)
        return true
      })
      .setCodeCopyListener((code: string): void => {
        this.onCopyCode(code)
      })
      .setTextSelectionCopyListener((text: string): void => {
        this.onCopyText(text)
      })
      .setBlockSpacing(getMarkdownBlockSpacing(textSize, this.compact))

    this.controller.richBlockBackdrop = this.useRichBlockMaterial ? CHAT_MARKDOWN_BACKDROP : undefined
    this.controller.imageSurface = this.useRichBlockMaterial ? CHAT_MARKDOWN_IMAGE : undefined
    this.controller.imageSpanBuilder = CHAT_MARKDOWN_IMAGE_SPAN
    this.controller.setTextSelectionActionItems(this.allowAnnotations ? [
      new TextSelectionActionItem(pickLocalizedText('复制', 'Copy'), (selection: TextSelectionActionContext) => selection.copy()),
      new TextSelectionActionItem(pickLocalizedText('添加到对话', 'Add to chat'), (selection: TextSelectionActionContext) => {
        const quote = selection.selectedText
        selection.clear()
        this.onAnnotateSelection(quote)
      }),
      new TextSelectionActionItem(pickLocalizedText('全选', 'Select all'), (selection: TextSelectionActionContext) => selection.selectAll()),
      new TextSelectionActionItem(pickLocalizedText('取消', 'Cancel'), (selection: TextSelectionActionContext) => selection.clear())
    ] : [])

    // 这两个 setter 会广播重绘事件，仅在主题方向改变时调用。
    if (shouldRefreshCodeTheme) {
      this.controller.setCodeBlockTheme(codeTheme)
    }
    if (shouldRefreshMermaidTheme) {
      this.controller.setMermaidTheme(codeTheme)
    }

    this.configuredSignature = signature
    return this.controller
  }

  build() {
    // 建立 themeRefreshVersion 的组件依赖，使非代码块节点也读取控制器中的新颜色。
    if (this.themeRefreshVersion >= 0) {
      MarkdownImageFeedbackHost({ pending: this.pendingImages }) {
        Markdown({
          controller: this.configureController(),
          selectionMenuOptions: getLvMarkdownSelectionMenuOptions,
          text: this.content
        })
          .width('100%')
          .backgroundColor(Color.Transparent)
      }
    }
  }
}

@ComponentV2
export struct ChatMarkdownRenderer {
  @Param useRichBlockMaterial: boolean = false
  @Param content: string = ''
  @Param isInputEnded: boolean = true
  @Param allowAnnotations: boolean = false
  @Event onAnnotateSelection: (quote: string) => void = () => {}
  @Param incrementalAnalysis: boolean = false
  @Param chatFontSize: number = 15
  @Param compact: boolean = false
  @Param latexFontSize: number = 0
  @Param textColorOverride: string = ''
  @Param titleColorOverride: string = ''
  @Param textTypeface: string = 'HarmonyOS Sans'
  @Param themeRenderKey: string = ''
  @Param paletteOverride: ChatMarkdownPalette | undefined = undefined
  @Param showCodeFullScreen: boolean = true
  @Param forceLvRenderer: boolean = false
  @Param syncRender: boolean = false
  @Param disableSelection: boolean = false

  @Event onOpenLink: (title: string, url: string) => void =
    (_title: string, _url: string): void => {}
  @Event onImageClick: (src: string) => void = (_src: string): void => {}
  @Event onCopyText: (text: string) => void = (_text: string): void => {}
  @Event onCopyCode: (code: string) => void = (_code: string): void => {}
  @Event onCodeFullScreen: (code: string, codeType: string) => void =
    (_code: string, _codeType: string): void => {}

  @Builder
  private LvMarkdownContent(themeMode: string) {
    ChatLvMarkdownRenderer({
      useRichBlockMaterial: this.useRichBlockMaterial,
      paletteOverride: this.paletteOverride,
      allowAnnotations: this.allowAnnotations,
      onAnnotateSelection: this.onAnnotateSelection,
      content: this.content,
      isInputEnded: this.isInputEnded,
      chatFontSize: this.chatFontSize,
      compact: this.compact,
      latexFontSize: this.latexFontSize,
      textColorOverride: this.textColorOverride,
      titleColorOverride: this.titleColorOverride,
      textTypeface: this.textTypeface,
      themeRenderKey: `${this.themeRenderKey}|${themeMode}`,
      syncRender: this.syncRender,
      disableSelection: this.disableSelection,
      onOpenLink: (title: string, url: string): void => {
        this.onOpenLink(title, url)
      },
      onImageClick: (src: string): void => {
        this.onImageClick(src)
      },
      onCopyText: (text: string): void => {
        this.onCopyText(text)
      },
      onCopyCode: (code: string): void => {
        this.onCopyCode(code)
      }
    })
  }

  @Builder
  private CangjieMarkdownContent(renderPhase: string) {
    ChatMarkdownHybridRenderer({
      useRichBlockMaterial: this.useRichBlockMaterial,
      paletteOverride: this.paletteOverride,
      content: this.content,
      isInputEnded: this.isInputEnded,
      incrementalAnalysis: this.incrementalAnalysis,
      chatFontSize: this.chatFontSize,
      compact: this.compact,
      latexFontSize: this.latexFontSize,
      textColorOverride: this.textColorOverride,
      titleColorOverride: this.titleColorOverride,
      textTypeface: this.textTypeface,
      themeRenderKey: `${this.themeRenderKey}|${renderPhase}`,
      showCodeFullScreen: this.showCodeFullScreen,
      onOpenLink: (title: string, url: string): void => {
        this.onOpenLink(title, url)
      },
      onImageClick: (src: string): void => {
        this.onImageClick(src)
      },
      onCopyText: (text: string): void => {
        this.onCopyText(text)
      },
      onCopyCode: (code: string): void => {
        this.onCopyCode(code)
      },
      onCodeFullScreen: (code: string, codeType: string): void => {
        this.onCodeFullScreen(code, codeType)
      }
    })
  }

  @Builder
  private MarkdownContent(renderPhase: string) {
    if (this.forceLvRenderer || getAppUiState().markdownRenderer === MarkdownRenderer.LV_MARKDOWN_IN) {
      // lv 的已生成节点会缓存代码染色；用两个独立分支确保深浅切换时完整重建子树。
      if (this.paletteOverride?.isDarkMode ?? getAppUiState().isDarkMode) {
        this.LvMarkdownContent(`dark|${renderPhase}`)
      } else {
        this.LvMarkdownContent(`light|${renderPhase}`)
      }
    } else {
      this.CangjieMarkdownContent(renderPhase)
    }
  }

  build() {
    // 生成结束时切换独立分支，重建选区与复制能力，避免沿用 streaming 阶段的禁用状态。
    if (this.isInputEnded) {
      this.MarkdownContent('ended')
    } else {
      this.MarkdownContent('streaming')
    }
  }
}
