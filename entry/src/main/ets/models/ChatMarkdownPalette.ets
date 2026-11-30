import { ThemeColorConfig } from './ThemeColors'

// A proposed palette is local to one preview. Normal messages read the same fields from AppUiState.
export class ChatMarkdownPalette {
  readonly isDarkMode: boolean
  readonly themeMarkdownTitle: string
  readonly themeMarkdownText: string
  readonly themeMarkdownLink: string
  readonly themeMarkdownLinkBg: string
  readonly themeMarkdownCodeBg: string
  readonly themeMarkdownCodeText: string
  readonly themeMarkdownQuoteBg: string
  readonly themeMarkdownTableBg: string
  readonly themeMarkdownTableHeaderBg: string
  readonly themeMarkdownTableAltBg: string
  readonly themeMarkdownTableBorder: string

  constructor(colors: ThemeColorConfig, isDarkMode: boolean) {
    this.isDarkMode = isDarkMode
    this.themeMarkdownTitle = colors.markdownTitle
    this.themeMarkdownText = colors.markdownText
    this.themeMarkdownLink = colors.markdownLink
    this.themeMarkdownLinkBg = colors.markdownLinkBg
    this.themeMarkdownCodeBg = colors.markdownCodeBg
    this.themeMarkdownCodeText = colors.markdownCodeText
    this.themeMarkdownQuoteBg = colors.markdownQuoteBg
    this.themeMarkdownTableBg = colors.markdownTableBg
    this.themeMarkdownTableHeaderBg = colors.markdownTableHeaderBg
    this.themeMarkdownTableAltBg = colors.markdownTableAltBg
    this.themeMarkdownTableBorder = colors.markdownTableBorder
  }
}
