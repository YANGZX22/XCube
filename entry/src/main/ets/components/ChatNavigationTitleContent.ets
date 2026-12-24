import { canInvertChatMaterialColors } from '../utils/AppMaterial'
import { uiMaterial } from '@kit.ArkUI'
import { HdsNavigationTitleBarOptions } from '@kit.UIDesignKit'
import { InteractiveMaterialRow } from './InteractiveMaterialRow'
import { MaterialForegroundInk } from './MaterialForegroundInk'
import { NavigationBackIcon } from './NavigationBackIcon'
import { ChatMarkdownHybridRenderer } from './ChatMarkdownHybridRenderer'
import {
  ConversationIconKey,
  resolveConversationIconGlyphResource,
  resolveConversationIconKey
} from '../config/ConversationIconConfig'
import { getAppUiState } from '../state/AppUiState'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { formatSessionTitleForDisplay } from '../utils/ChatSessionDisplayHelper'
import { VisualEffectsMode } from '../models/ThemeColors'
import {
  APP_MENU_BORDER_RADIUS,
  APP_MENU_ITEM_FONT,
  createMenuSymbolIcon,
  getAppMenuOptions
} from '../utils/WrappedMaterialSupport'
import { buildHdsTopNavigationTitleBarOptions, createChatTitleBarBlurOptions } from '../utils/HdsVisualEffectUtil'
import {
  ensureManuscriptFonts,
  MANUSCRIPT_BODY_FONT,
  MANUSCRIPT_HEADING_FONT
} from '../utils/ManuscriptVisualUtils'

export const CHAT_NAVIGATION_TITLE_STACK_BUILDER_HEIGHT = 56
export const CHAT_NAVIGATION_MANUSCRIPT_STACK_BUILDER_HEIGHT = 88
export const CHAT_NAVIGATION_MANUSCRIPT_BOTTOM_EXTENSION_HEIGHT =
  CHAT_NAVIGATION_MANUSCRIPT_STACK_BUILDER_HEIGHT - CHAT_NAVIGATION_TITLE_STACK_BUILDER_HEIGHT
const CHAT_NAVIGATION_CONTENT_VERTICAL_OFFSET = -1
// 书稿标题比系统 56vp 标题槽高 32vp；自绘内容会被居中并向上溢出一半，需要整体下移 16vp 对齐槽顶。
const CHAT_NAVIGATION_MANUSCRIPT_CONTENT_VERTICAL_OFFSET =
  CHAT_NAVIGATION_MANUSCRIPT_BOTTOM_EXTENSION_HEIGHT / 2
// 标题栏尾部操作按钮尺寸，与 HDS 系统菜单图标保持一致
const CHAT_NAVIGATION_ACTION_BUTTON_SIZE = 40
const CHAT_NAVIGATION_ACTION_BUTTON_ICON_SIZE = 20
const CHAT_NAVIGATION_ACTION_BUTTON_SPACE = 4
const CHAT_NAVIGATION_MANUSCRIPT_ACTION_BUTTON_SIZE = 30
const CHAT_NAVIGATION_MANUSCRIPT_ACTION_BUTTON_ICON_SIZE = 16

@Builder
function ChatTitleExtension(height: number) {
  Column()
    .width('100%')
    .height(height)
    .backgroundColor(Color.Transparent)
    .hitTestBehavior(HitTestMode.None)
}

export function buildChatNavigationTitleBar(owner: Object, title: () => void, topInsetVp: number = 0): HdsNavigationTitleBarOptions {
  const options = createChatTitleBarBlurOptions(title)
  const extension = topInsetVp + (getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT ?
    CHAT_NAVIGATION_MANUSCRIPT_BOTTOM_EXTENSION_HEIGHT : 0)
  if (extension > 0) {
    options.bottomBuilder = ChatTitleExtension.bind(owner, extension)
    options.bottomBuilderHeightVp = extension
  }
  return buildHdsTopNavigationTitleBarOptions(options, owner)
}

@ComponentV2
export struct ChatNavigationTitleContent {
  @Param sessionTitle: string = ''
  @Param sessionIconCategory: string = ''
  @Param currentModelId: string = ''
  @Param currentProviderId: string = ''
  @Param currentModelName: string = ''
  @Param currentProviderName: string = ''
  @Param currentProviderIconType: string = 'svg'
  @Param currentProviderIconPath: string = ''
  @Param currentProviderTextIcon: string = ''
  @Param currentProviderCustomImagePath: string = ''
  @Param isTitleGenerating: boolean = false
  @Param titleGenerateFailed: boolean = false
  @Param isSending: boolean = false
  @Param titleEndInset: number = 16
  // 上下文用量以基础类型传入，保证压缩后父组件重算能可靠触发按钮重绘。
  @Param showContextProgress: boolean = false
  @Param contextPercent: number = 0
  @Param contextOverThreshold: boolean = false
  @Param embeddedInExpandedLayout: boolean = false
  @Param expandedSidebarCollapsed: boolean = false
  @Param isSessionPinned: boolean = false
  @Param canCopySessionLink: boolean = false
  @Param showIncognitoToggle: boolean = false
  @Param isIncognito: boolean = false

  @Event onModelSelect: () => void = () => {}
  @Event onRegenerateTitle: () => void = () => {}
  @Event onTogglePinChat: () => void = () => {}
  @Event onCopySessionLink: () => void = () => {}
  @Event onToggleIncognito: () => void = () => {}
  @Event onExitIncognito: () => void = () => {}
  @Event onWillEditTitle: () => void = () => {}
  @Event onTitleChanged: (newTitle: string) => void = (_newTitle: string): void => {}
  @Event onNewChat: () => void = () => {}
  @Event onContextProgressClick: () => void = () => {}
  @Event onDeleteChat: () => void = () => {}
  @Event onBack: () => void = () => {}
  @Event onOpenSessionList: () => void = () => {}
  @Event onExpandSidebar: () => void = () => {}

  @Local private isEditingTitle: boolean = false
  @Local private editingTitleInput: string = ''
  @Local private titleMarqueeActive: boolean = false
  private readonly titleInputFocusId: string = 'chat_navigation_title_input'
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  @Computed
  private get invertNavigationColors(): boolean {
    return !this.isManuscriptMode && canInvertChatMaterialColors()
  }

  private get moreIconColor(): ResourceColor {
    if (this.isManuscriptMode) return getAppUiState().themeTextSecondary
    return this.invertNavigationColors ? $r('sys.color.icon_primary') : $r('app.color.text_primary')
  }

  private getActionButtonSize(): number {
    return this.isManuscriptMode
      ? CHAT_NAVIGATION_MANUSCRIPT_ACTION_BUTTON_SIZE : CHAT_NAVIGATION_ACTION_BUTTON_SIZE
  }

  private getActionButtonIconSize(): number {
    return this.isManuscriptMode
      ? CHAT_NAVIGATION_MANUSCRIPT_ACTION_BUTTON_ICON_SIZE : CHAT_NAVIGATION_ACTION_BUTTON_ICON_SIZE
  }

  aboutToAppear(): void {
    ensureManuscriptFonts()
  }

  @Computed
  private get effectiveTitleIconKey(): ConversationIconKey {
    if (!getAppUiState().personalizedConversationIconsEnabled) {
      return ConversationIconKey.CHAT
    }
    return resolveConversationIconKey(this.sessionIconCategory)
  }

  private getCurrentModelTitle(): string | Resource {
    if (this.currentModelName !== '') {
      return this.currentModelName
    }
    return $r('app.string.select_model')
  }

  private getDisplaySessionTitle(): string {
    return formatSessionTitleForDisplay(this.sessionTitle)
  }

  private titleContainsLatex(): boolean {
    const title = this.getDisplaySessionTitle()
    return /\$.+?\$/.test(title) ||
      title.includes('\\(') ||
      title.includes('\\[')
  }

  private normalizeLatexInTitle(title: string): string {
    let result = title
    result = result.replace(/\\\[([\s\S]*?)\\\]/g, (_match: string, p1: string): string => `$$${p1}$$`)
    result = result.replace(/\\\(([\s\S]*?)\\\)/g, (_match: string, p1: string): string => `$${p1}$`)
    return result
  }

  private startEditingTitle(): void {
    if (this.isEditingTitle || this.isIncognito) {
      return
    }
    this.onWillEditTitle()
    this.editingTitleInput = this.getDisplaySessionTitle()
    this.isEditingTitle = true
    setTimeout(() => {
      if (this.isEditingTitle) {
        this.getUIContext().getFocusController().requestFocus(this.titleInputFocusId)
      }
    }, 60)
  }

  private finishEditingTitle(): void {
    this.isEditingTitle = false
    const nextTitle = this.editingTitleInput.trim()
    if (nextTitle !== '' && nextTitle !== this.getDisplaySessionTitle()) {
      this.onTitleChanged(nextTitle)
    }
  }

  @Builder
  private IdentityIconBuilder() {
    Stack() {
      if (this.isIncognito) {
        SymbolGlyph($r('sys.symbol.private_browsing_mode'))
          .fontSize(17)
          .fontColor([Color.Black])
      } else {
        Image(resolveConversationIconGlyphResource(this.effectiveTitleIconKey))
          .width(17)
          .height(17)
          .objectFit(ImageFit.Contain)
          .syncLoad(true)
          .draggable(false)
      }
    }
    .width(22)
    .height(22)
  }

  // 上下文接近或超出窗口时用警示色，其余沿用主题色
  private getContextProgressColor(): ResourceColor {
    if (this.contextPercent >= 100) {
      return $r('app.color.status_error')
    }
    if (this.contextOverThreshold) {
      return $r('app.color.status_warning')
    }
    return this.themePrimary
  }

  // 超窗时进度环填满，具体数值由颜色和对话框呈现
  private getContextProgressValue(): number {
    return Math.min(100, Math.max(0, this.contextPercent))
  }

  @Builder
  private MoreMenuBuilder() {
    Menu() {
      if (this.isIncognito) {
        MenuItem({
          symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.plus')),
          content: $r('app.string.chat_new_conversation')
        })
          .contentFont(APP_MENU_ITEM_FONT)
          .onClick(() => this.onNewChat())

        MenuItemGroup() {
          MenuItem({
            symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.trash'), $r('app.color.status_error')),
            content: pickLocalizedText('退出无痕对话', 'Leave Incognito')
          })
            .contentFont(APP_MENU_ITEM_FONT)
            .contentFontColor($r('app.color.status_error'))
            .onClick(() => {
              this.onExitIncognito()
            })
        }
      } else {
        MenuItem({
          symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.plus')),
          content: $r('app.string.chat_new_conversation')
        })
          .contentFont(APP_MENU_ITEM_FONT)
          .onClick(() => this.onNewChat())

        MenuItem({
          symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.square_and_pencil')),
          content: $r('app.string.edit_chat_title')
        })
          .contentFont(APP_MENU_ITEM_FONT)
          .onClick(() => {
            this.startEditingTitle()
          })

        MenuItem({
          symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.arrow_clockwise')),
          content: $r('app.string.regenerate_title')
        })
          .contentFont(APP_MENU_ITEM_FONT)
          .enabled(!this.isTitleGenerating)
          .onClick(() => {
            this.onRegenerateTitle()
          })

        if (this.canCopySessionLink) {
          MenuItem({
            symbolStartIcon: createMenuSymbolIcon(
              this.isSessionPinned ? $r('sys.symbol.pin_slash') : $r('sys.symbol.pin')
            ),
            content: this.isSessionPinned ? $r('app.string.menu_unpin') : $r('app.string.menu_pin')
          })
            .contentFont(APP_MENU_ITEM_FONT)
            .onClick(() => {
              this.onTogglePinChat()
            })

          MenuItem({
            symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.link')),
            content: $r('app.string.menu_copy_link')
          })
            .contentFont(APP_MENU_ITEM_FONT)
            .onClick(() => {
              this.onCopySessionLink()
            })
        }

        MenuItemGroup() {
          MenuItem({
            symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.trash'), $r('app.color.status_error')),
            content: $r('app.string.delete_chat')
          })
            .contentFont(APP_MENU_ITEM_FONT)
            .contentFontColor($r('app.color.status_error'))
            .onClick(() => {
              this.onDeleteChat()
            })
        }
      }
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  @Builder
  private ContextProgressButtonContent() {
    Button({ type: this.isManuscriptMode ? ButtonType.Normal : ButtonType.Circle,
      stateEffect: false }) {
      Progress({
        value: this.getContextProgressValue(),
        total: 100,
        type: ProgressType.Eclipse
      })
        .color(this.getContextProgressColor())
        .width(this.getActionButtonIconSize())
        .height(this.getActionButtonIconSize())
    }
    .width(this.getActionButtonSize())
    .height(this.getActionButtonSize())
    .padding(0)
    .backgroundColor(Color.Transparent)
    .borderRadius(this.isManuscriptMode ? 0 : this.getActionButtonSize() / 2)
    .accessibilityText(pickLocalizedText(`上下文窗口，已用 ${this.contextPercent}%`,
      `Context window, ${this.contextPercent}% used`))
    .onClick(() => {
      this.onContextProgressClick()
    })
  }

  @Builder
  private IncognitoToggleButtonContent() {
    Button({ type: this.isManuscriptMode ? ButtonType.Normal : ButtonType.Circle,
      stateEffect: false }) {
      SymbolGlyph($r('sys.symbol.private_browsing_mode'))
        .fontSize(this.getActionButtonIconSize())
        .fontColor([this.isIncognito ? this.themePrimary : this.moreIconColor])
    }
    .width(this.getActionButtonSize())
    .height(this.getActionButtonSize())
    .padding(0)
    .backgroundColor(Color.Transparent)
    .borderRadius(this.isManuscriptMode ? 0 : this.getActionButtonSize() / 2)
    .accessibilityText(this.isIncognito
      ? pickLocalizedText('关闭无痕对话', 'Disable Incognito')
      : pickLocalizedText('开启无痕对话', 'Enable Incognito'))
    .onClick(() => {
      this.onToggleIncognito()
    })
  }

  @Builder
  private MoreActionButtonContent() {
    Button({ type: this.isManuscriptMode ? ButtonType.Normal : ButtonType.Circle,
      stateEffect: false }) {
      SymbolGlyph($r('sys.symbol.dot_grid_2x2'))
        .fontSize(this.getActionButtonIconSize())
        .fontColor([this.moreIconColor])
    }
    .width(this.getActionButtonSize())
    .height(this.getActionButtonSize())
    .padding(0)
    .backgroundColor(Color.Transparent)
    .borderRadius(this.isManuscriptMode ? 0 : this.getActionButtonSize() / 2)
    .accessibilityText($r('app.string.action_more'))
    .bindMenu(this.MoreMenuBuilder(), getAppMenuOptions())
  }

  @Builder
  private TrailingActionsBuilder() {
    Row({ space: CHAT_NAVIGATION_ACTION_BUTTON_SPACE }) {
      if (this.showContextProgress) {
        if (this.isManuscriptMode) {
          this.ContextProgressButtonContent()
        } else {
          InteractiveMaterialRow({
            surfaceWidth: this.getActionButtonSize(),
            surfaceHeight: this.getActionButtonSize(),
            horizontalPadding: 0,
            spacing: 0,
            colorInvert: this.invertNavigationColors,
            content: (): void => this.ContextProgressButtonContent()
          })
        }
      }

      if (this.showIncognitoToggle) {
        if (this.isManuscriptMode) {
          this.IncognitoToggleButtonContent()
        } else {
          InteractiveMaterialRow({
            surfaceWidth: this.getActionButtonSize(),
            surfaceHeight: this.getActionButtonSize(),
            horizontalPadding: 0,
            spacing: 0,
            colorInvert: this.invertNavigationColors,
            content: (): void => this.IncognitoToggleButtonContent()
          })
        }
      }

      if (this.isManuscriptMode) {
        this.MoreActionButtonContent()
      } else {
        InteractiveMaterialRow({
          surfaceWidth: this.getActionButtonSize(),
          surfaceHeight: this.getActionButtonSize(),
          horizontalPadding: 0,
          spacing: 0,
          colorInvert: this.invertNavigationColors,
          content: (): void => this.MoreActionButtonContent()
        })
      }
    }
    .height(this.getActionButtonSize())
    .padding({ left: this.isManuscriptMode ? 2 : 0, right: this.isManuscriptMode ? 2 : 0 })
    .borderRadius(this.isManuscriptMode ? 0 : this.getActionButtonSize() / 2)
    .border({ width: 0, color: Color.Transparent })
    .clip(false)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private LeadingButton(back: boolean) {
    Button({ type: ButtonType.Normal }) {
      if (back) {
        NavigationBackIcon()
      } else {
        SymbolGlyph($r('sys.symbol.close_sidebar'))
          .fontSize(this.getActionButtonIconSize())
          .fontColor([this.invertNavigationColors ? $r('sys.color.icon_primary') :
            (this.isDarkMode ? Color.White : Color.Black)])
      }
    }
    .width(this.getActionButtonSize())
    .height(this.getActionButtonSize())
    .padding(0)
    .borderRadius(back ? { topLeft: this.getActionButtonSize() / 2, bottomLeft: this.getActionButtonSize() / 2 } :
      { topRight: this.getActionButtonSize() / 2, bottomRight: this.getActionButtonSize() / 2 })
    .backgroundColor(Color.Transparent)
    .accessibilityText(back ? $r('app.string.action_back') : $r('app.string.chat_session_list'))
    .onClick(() => {
      if (back) this.onBack()
      else this.onOpenSessionList()
    })
  }

  @Builder
  private LeadingActions() {
    this.LeadingButton(true)
    Divider().vertical(true).width(1).strokeWidth(1).height(this.getActionButtonIconSize())
      .color(getAppUiState().isDarkMode ? Color.White : Color.Black).opacity(0.24)
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    this.LeadingButton(false)
  }

  @Builder
  private NavigationCapsule() {
    if (this.embeddedInExpandedLayout) {
      // 宽屏收起侧边栏时由首页左侧竖向快捷胶囊统一承接展开入口，这里不再重复绘制按钮。
    } else if (this.isManuscriptMode) {
      Row({ space: CHAT_NAVIGATION_ACTION_BUTTON_SPACE }) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(this.getActionButtonIconSize())
            .fontColor([this.moreIconColor])
        }
        .width(this.getActionButtonSize())
        .height(this.getActionButtonSize())
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(0)
        .accessibilityText($r('app.string.action_back'))
        .onClick(() => this.onBack())

        Button({ type: ButtonType.Normal, stateEffect: false }) {
          SymbolGlyph($r('sys.symbol.close_sidebar'))
            .fontSize(this.getActionButtonIconSize())
            .fontColor([this.moreIconColor])
        }
        .width(this.getActionButtonSize())
        .height(this.getActionButtonSize())
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(0)
        .accessibilityText($r('app.string.chat_session_list'))
        .onClick(() => this.onOpenSessionList())
      }
      .height(this.getActionButtonSize())
      .padding({ left: 2, right: 2 })
      .borderRadius(0)
      .border({ width: 0, color: Color.Transparent })
      .alignItems(VerticalAlign.Center)
    } else {
      InteractiveMaterialRow({
        surfaceWidth: this.getActionButtonSize() * 2 + 1,
        surfaceHeight: this.getActionButtonSize(),
        horizontalPadding: 0,
        spacing: 0,
        colorInvert: this.invertNavigationColors,
        content: (): void => this.LeadingActions()
      }).margin({ right: 8 })
    }
  }

  @Builder
  private ManuscriptHeaderBuilder() {
    Column({ space: 0 }) {
      Row() {
        this.NavigationCapsule()

        Blank()

        this.TrailingActionsBuilder()
      }
      .width('100%')
      .height(32)
      .alignItems(VerticalAlign.Center)

      Column({ space: 0 }) {
        if (this.isEditingTitle) {
          TextInput({ text: this.editingTitleInput, placeholder: $r('app.string.chat_title_input_placeholder') })
            .id(this.titleInputFocusId)
            .defaultFocus(true)
            .fontFamily(MANUSCRIPT_HEADING_FONT)
            .fontSize(18)
            .fontColor(getAppUiState().themeTextPrimary)
            .placeholderColor(getAppUiState().themeTextTertiary)
            .backgroundColor(Color.Transparent)
            .border({ width: { bottom: 1 }, color: this.themePrimary })
            .borderRadius(0)
            .height(42)
            .width('100%')
            .textAlign(TextAlign.Center)
            .onChange((value: string) => {
              this.editingTitleInput = value
            })
            .onSubmit(() => {
              this.finishEditingTitle()
            })
            .onBlur(() => {
              this.finishEditingTitle()
            })
        } else {
          Text($r('app.string.manuscript_conversation_kicker'))
            .fontFamily(MANUSCRIPT_BODY_FONT)
            .fontSize(8)
            .fontWeight(FontWeight.Medium)
            .fontColor(getAppUiState().themeTextSecondary)
            .letterSpacing(1.5)
            .fontFeature('tnum')
            .maxLines(1)
            .onClick(() => {
              this.onModelSelect()
            })

          Stack({ alignContent: Alignment.End }) {
            Text(this.getDisplaySessionTitle())
              .fontFamily(MANUSCRIPT_HEADING_FONT)
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(getAppUiState().themeTextPrimary)
              .lineHeight(25)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.MARQUEE })
              .marqueeOptions({
                start: this.titleMarqueeActive,
                step: 3,
                loop: -1,
                fromStart: true,
                delay: 600,
                fadeout: true
              })
              .width('100%')
              .padding({ left: 16, right: 16 })
              .textAlign(TextAlign.Center)
              .onClick(() => {
                this.titleMarqueeActive = !this.titleMarqueeActive
              })

            if (this.isTitleGenerating) {
              LoadingProgress()
                .width(12)
                .height(12)
                .color(this.themePrimary)
                .margin({ right: 1 })
            }
          }
          .width('100%')
        }
      }
      .width('100%')
      .height(55)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .gesture(
        LongPressGesture()
          .onAction(() => {
            this.startEditingTitle()
          })
      )

      Divider()
        .width('100%')
        .strokeWidth(0.5)
        .color(getAppUiState().themeDivider)
    }
    .width('100%')
    .height(CHAT_NAVIGATION_MANUSCRIPT_STACK_BUILDER_HEIGHT)
    .padding({ left: 24, right: 24 })
    .translate({ y: CHAT_NAVIGATION_MANUSCRIPT_CONTENT_VERTICAL_OFFSET })
    .backgroundColor(Color.Transparent)
    .renderGroup(false)
  }

  @Builder
  private TitleGlyphMask() {
    Column() {
      if (this.isEditingTitle) {
        TextInput({ text: this.editingTitleInput, placeholder: $r('app.string.chat_title_input_placeholder') })
          .id(this.titleInputFocusId)
          .defaultFocus(true)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.Black)
          .placeholderColor(Color.Black)
          .backgroundColor(Color.Transparent)
          .systemMaterial(uiMaterial.Material.empty)
          .height('100%')
          .width('100%')
          .onChange((value: string) => {
            this.editingTitleInput = value
          })
          .onSubmit(() => {
            this.finishEditingTitle()
          })
          .onBlur(() => {
            this.finishEditingTitle()
          })
      } else {
        Row({ space: 8 }) {
          Row() {
            this.IdentityIconBuilder()
          }
          .margin({ top: 1 })

          Column({ space: 1 }) {
            Row() {
              if (this.titleContainsLatex()) {
                ChatMarkdownHybridRenderer({
                  content: this.normalizeLatexInTitle(this.getDisplaySessionTitle()),
                  isInputEnded: true,
                  incrementalAnalysis: false,
                  chatFontSize: 15,
                  compact: true,
                  latexFontSize: 15,
                  textColorOverride: '#000000',
                  titleColorOverride: '#000000',
                  themeRenderKey: this.getDisplaySessionTitle()
                })
                  .layoutWeight(1)
                  .constraintSize({ maxHeight: 22 })
                  .clip(true)
                  .backgroundColor(Color.Transparent)
              } else {
                Text(this.getDisplaySessionTitle())
                  .layoutWeight(1)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(Color.Black)
                  .maxLines(1)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.MARQUEE })
                  .marqueeOptions({
                    start: this.titleMarqueeActive,
                    step: 3,
                    loop: -1,
                    fromStart: true,
                    delay: 600,
                    fadeout: true
                  })
                  .onClick(() => {
                    this.titleMarqueeActive = !this.titleMarqueeActive
                  })
              }

              if (this.isTitleGenerating) {
                LoadingProgress()
                  .width(12)
                  .height(12)
                  .color(Color.Black)
                  .margin({ left: 4 })
              }

              if (this.titleGenerateFailed && !this.isTitleGenerating) {
                SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                  .fontSize(12)
                  .fontColor([Color.Black])
                  .margin({ left: 4 })
                  .onClick(() => {
                    this.onRegenerateTitle()
                  })
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .gesture(
              LongPressGesture()
                .onAction(() => {
                  this.startEditingTitle()
                })
            )

            Row({ space: 3 }) {
              Text(this.getCurrentModelTitle())
                .layoutWeight(1)
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.Black)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })

              SymbolGlyph($r('sys.symbol.chevron_down'))
                .fontSize(12)
                .fontColor([Color.Black])
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.onModelSelect()
            })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(Color.Transparent)
    .systemMaterial(uiMaterial.Material.empty)
    // 整个遮罩（包括字形之间的透明像素）一次参与合成，保留文字和图标的透明度。
    .blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)
  }

  build() {
    if (this.isManuscriptMode) {
      this.ManuscriptHeaderBuilder()
    } else {
      Row() {
        this.NavigationCapsule()

        Column() {
          Row() {
            Stack() {
              MaterialForegroundInk({
                colorInvert: this.invertNavigationColors, fallbackColor: this.isDarkMode ? Color.White : Color.Black
              })
              this.TitleGlyphMask()
            }
            .width('100%')
            .height('100%')
            .clip(true)
            .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
          }
          .width('100%')
          .height(this.isEditingTitle ? 36 : '100%')
          .border(this.isEditingTitle ? { width: { bottom: 1 }, color: this.themePrimary } : undefined)
        }
        .layoutWeight(1)
        .height(CHAT_NAVIGATION_TITLE_STACK_BUILDER_HEIGHT)
        .padding({
          left: this.isEditingTitle ? 6 : 4,
          right: this.isEditingTitle ? 8 : 6,
          top: this.isEditingTitle ? 4 : 2,
          bottom: this.isEditingTitle ? 4 : 2
        })
        .justifyContent(FlexAlign.Center)

        if (!this.isEditingTitle) {
          this.TrailingActionsBuilder()
        }
      }
      .width('100%')
      .height(CHAT_NAVIGATION_TITLE_STACK_BUILDER_HEIGHT)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: this.titleEndInset })
      .translate({ y: CHAT_NAVIGATION_CONTENT_VERTICAL_OFFSET })
      .backgroundColor(Color.Transparent)
      .renderGroup(false)
    }
  }
}
