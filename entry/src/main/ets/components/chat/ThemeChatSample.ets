import { CustomColors, CustomTheme } from '@kit.ArkUI'
import { ThemeColorConfig, ThemePalette } from '../../models/ThemeColors'
import { ChatMarkdownPalette } from '../../models/ChatMarkdownPalette'
import { getAppUiState } from '../../state/AppUiState'
import { resolveChatSerifFontFamily } from '../../utils/ChatSerifFontUtils'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { UserMessageSurface } from '../UserMessageSurface'
import { ChatMarkdownRenderer } from '../ChatMarkdownRenderer'
import { ChatInputBar } from '../ChatInputBar'

function previewComponentColors(colors: ThemeColorConfig): CustomColors {
  return {
    brand: colors.primary,
    backgroundPrimary: colors.background,
    backgroundSecondary: colors.background,
    fontPrimary: colors.textPrimary,
    fontSecondary: colors.textSecondary,
    fontTertiary: colors.textTertiary,
    iconPrimary: colors.textPrimary,
    iconSecondary: colors.textSecondary,
    compBackgroundPrimary: Color.Transparent,
    compBackgroundPrimaryTran: Color.Transparent,
    compBackgroundSecondary: Color.Transparent,
    compBackgroundTertiary: Color.Transparent
  }
}

@ComponentV2
export struct ThemeChatSample {
  @Require @Param palette: ThemePalette
  @Param dark: boolean = false

  @Computed
  private get colors(): ThemeColorConfig {
    return this.dark ? this.palette.dark : this.palette.light
  }

  @Computed
  private get componentTheme(): CustomTheme {
    return { colors: previewComponentColors(this.palette.light), darkColors: previewComponentColors(this.palette.dark) }
  }

  @Computed
  private get markdownPalette(): ChatMarkdownPalette {
    return new ChatMarkdownPalette(this.colors, this.dark)
  }

  private get typeface(): string {
    const state = getAppUiState()
    return state.chatSerifFontEnabled
      ? resolveChatSerifFontFamily(state.chatSerifFontFamily, state.chatSerifCjkFontFamily)
      : 'HarmonyOS Sans'
  }

  @Builder
  private UserQuestion() {
    Row() {
      UserMessageSurface() {
        Text(pickLocalizedText('怎么分享工作区里的周报？', 'How do I share the weekly report?'))
          .fontFamily(this.typeface)
          .fontSize(getAppUiState().chatFontSize)
          .fontColor(this.colors.textPrimary)
      }
    }
    .width('100%')
    .justifyContent(FlexAlign.End)
  }

  @Builder
  private Conversation() {
    Column({ space: 6 }) {
      this.UserQuestion()
      ChatMarkdownRenderer({
        content: pickLocalizedText('### 分享周报\n将 `周报.pdf` 保存到输出目录，再点回复中的 [周报.pdf](#report) 即可下载。',
          '### Share the report\nSave `report.pdf` to the output folder, then tap [report.pdf](#report) in the reply to download it.'),
        chatFontSize: getAppUiState().chatFontSize, textTypeface: this.typeface,
        useRichBlockMaterial: true, paletteOverride: this.markdownPalette, showCodeFullScreen: false
      })
        .width('100%')
        .backgroundColor(Color.Transparent)
      ChatInputBar({ previewOnly: true, previewColors: this.colors })
        .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors.background)
    .borderRadius(14)
    .border({ width: 1, color: this.colors.divider })
    .hitTestBehavior(HitTestMode.BLOCK_DESCENDANTS)
  }

  build() {
    // Use the actual window's material when it already matches. A separate branch mounts
    // fresh native TabBar material hosts when previewing the opposite color mode.
    if (this.dark === getAppUiState().isDarkMode) {
      this.Conversation()
    } else if (this.dark) {
      WithTheme({ theme: this.componentTheme, colorMode: ThemeColorMode.DARK }) {
        this.Conversation()
      }
    } else {
      WithTheme({ theme: this.componentTheme, colorMode: ThemeColorMode.LIGHT }) {
        this.Conversation()
      }
    }
  }
}
