import { getSettingsTypography } from '../components/settings/SettingsTypography'
import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import { AppStorageKeys } from '../config/AppStorageKeys'
import {
  ChatInFlightSendAction,
  DEFAULT_CHAT_AUTO_ARCHIVE_DAYS,
  DEFAULT_CHAT_AUTO_ARCHIVE_ENABLED,
  DEFAULT_CHAT_INFLIGHT_SEND_ACTION
} from '../services/PreferencesService'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { IndexSettingsSheetContent } from '../components/index/IndexSettingsSheetContent'
import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode } from '@kit.UIDesignKit'
import { SettingsCompactTitleBarContent } from '../components/settings/SettingsCompactPageHeader'
import { IndexSettingsSheetActionCallbacks } from './index/IndexSettingsSheetCoordinator'
import { SettingsSheetType } from './index/IndexPageTypes'
import { getSettingsPageContentMaxWidth, getSettingsPageCompactTabsTotalInset } from '../utils/SettingsPageLayoutHelper'
import { SettingsPagePresentationMode } from '../config/SettingsDetailPresentation'
import { getAppUiState, setAppUiStateValue } from '../state/AppUiState'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import {
  buildHdsTopNavigationTitleBarOptionsForPage,
  getHdsTopNavigationContentTopPadding,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'

let chatInputSettingsPathStack: NavPathStack | null = null

@Entry
@ComponentV2
struct ChatInputSettingsPage {
  private get topAvoidHeight(): number {
    return getAppUiState().topAvoidHeight
  }
  private get bottomAvoidHeight(): number {
    return getAppUiState().bottomAvoidHeight
  }
  private get layoutSizeClass(): string {
    return getAppUiState().layoutSizeClass
  }
  private get windowWidthVp(): number {
    return getAppUiState().windowWidthVp
  }
  private get windowHeightVp(): number {
    return getAppUiState().windowHeightVp
  }
  private get settingsDetailPresentationMode(): string {
    return getAppUiState().settingsDetailPresentationMode
  }
  private get materialType(): number {
    return getAppUiState().materialType
  }
  private get materialLevel(): number {
    return getAppUiState().materialLevel
  }

  @Local chatInputEnterKeySend: boolean = false
  @Local chatHideThinking: boolean = false
  @Local chatOrderedResponseHistory: boolean = false
  @Local chatPasteLongTextAsAttachment: boolean = true
  @Local chatInFlightSendAction: ChatInFlightSendAction = DEFAULT_CHAT_INFLIGHT_SEND_ACTION
  @Local chatAutoArchiveEnabled: boolean = DEFAULT_CHAT_AUTO_ARCHIVE_ENABLED
  @Local chatAutoArchiveDays: number = DEFAULT_CHAT_AUTO_ARCHIVE_DAYS

  private settingsManager = ServiceRegistry.settings()
  private compactScroller: Scroller = new Scroller()

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  aboutToAppear(): void {
    this.reloadSettings()
  }

  private reloadSettings(): void {
    this.chatInputEnterKeySend = this.settingsManager.getChatInputEnterKeySend()
    this.chatHideThinking = this.settingsManager.getChatHideThinking()
    this.chatOrderedResponseHistory = this.settingsManager.getChatOrderedResponseHistory()
    this.chatPasteLongTextAsAttachment = this.settingsManager.getChatPasteLongTextAsAttachment()
    this.chatInFlightSendAction = this.settingsManager.getChatInFlightSendAction()
    this.chatAutoArchiveEnabled = this.settingsManager.getChatAutoArchiveEnabled()
    this.chatAutoArchiveDays = this.settingsManager.getChatAutoArchiveDays()
  }

  private getContentMaxWidth(): number {
    return getSettingsPageContentMaxWidth(this.layoutSizeClass, this.windowWidthVp, this.settingsDetailPresentationMode,
      this.windowHeightVp)
  }

  private isDetailPaneMode(): boolean {
    return this.settingsDetailPresentationMode === SettingsPagePresentationMode.DETAIL_PANE
  }

  private getScrollBottomPadding(): number {
    return 24 + getSettingsPageCompactTabsTotalInset(this.px2vp(this.bottomAvoidHeight),
      this.settingsDetailPresentationMode)
  }

  private handleBack(): void {
    if (chatInputSettingsPathStack !== null && chatInputSettingsPathStack.size() > 0) {
      chatInputSettingsPathStack.pop()
    }
  }

  private getCompactContentTopPadding(): number {
    return getHdsTopNavigationContentTopPadding(this.px2vp(this.topAvoidHeight), this.windowWidthVp,
      this.windowHeightVp)
  }

  private getCompactTitleBarOptions(): HdsNavigationTitleBarOptions {
    return buildHdsTopNavigationTitleBarOptionsForPage(this.materialType, this.materialLevel, this.windowWidthVp, this.windowHeightVp, (): void => this.CompactTitleStackBuilder(), [], this)
  }

  private buildCallbacks(): IndexSettingsSheetActionCallbacks {
    const callbacks = new IndexSettingsSheetActionCallbacks()
    callbacks.onToggleChatInputEnterKeySend = async (value: boolean): Promise<void> => {
      const previousValue = this.chatInputEnterKeySend
      this.chatInputEnterKeySend = value
      setAppUiStateValue(AppStorageKeys.CHAT_INPUT_ENTER_KEY_SEND, value)
      try {
        await this.settingsManager.setChatInputEnterKeySend(value)
      } catch (error) {
        console.error('ChatInputSettingsPage', `Failed to set enter key behavior: ${JSON.stringify(error)}`)
        this.chatInputEnterKeySend = previousValue
        setAppUiStateValue(AppStorageKeys.CHAT_INPUT_ENTER_KEY_SEND, previousValue)
      }
    }
    callbacks.onToggleChatHideThinking = async (value: boolean): Promise<void> => {
      const previousValue = this.chatHideThinking
      this.chatHideThinking = value
      setAppUiStateValue(AppStorageKeys.CHAT_HIDE_THINKING, value)
      try {
        await this.settingsManager.setChatHideThinking(value)
      } catch (error) {
        console.error('ChatInputSettingsPage', `Failed to set hide thinking: ${JSON.stringify(error)}`)
        this.chatHideThinking = previousValue
        setAppUiStateValue(AppStorageKeys.CHAT_HIDE_THINKING, previousValue)
      }
    }
    callbacks.onToggleChatOrderedResponseHistory = async (value: boolean): Promise<void> => {
      const previousValue = this.chatOrderedResponseHistory
      this.chatOrderedResponseHistory = value
      setAppUiStateValue(AppStorageKeys.CHAT_ORDERED_RESPONSE_HISTORY, value)
      try {
        await this.settingsManager.setChatOrderedResponseHistory(value)
      } catch (error) {
        console.error('ChatInputSettingsPage', `Failed to set response history display: ${JSON.stringify(error)}`)
        this.chatOrderedResponseHistory = previousValue
        setAppUiStateValue(AppStorageKeys.CHAT_ORDERED_RESPONSE_HISTORY, previousValue)
      }
    }
    callbacks.onToggleChatPasteLongTextAsAttachment = async (value: boolean): Promise<void> => {
      const previousValue = this.chatPasteLongTextAsAttachment
      this.chatPasteLongTextAsAttachment = value
      setAppUiStateValue(AppStorageKeys.CHAT_PASTE_LONG_TEXT_AS_ATTACHMENT, value)
      try {
        await this.settingsManager.setChatPasteLongTextAsAttachment(value)
      } catch (error) {
        console.error('ChatInputSettingsPage', `Failed to set paste long text attachment: ${JSON.stringify(error)}`)
        this.chatPasteLongTextAsAttachment = previousValue
        setAppUiStateValue(AppStorageKeys.CHAT_PASTE_LONG_TEXT_AS_ATTACHMENT, previousValue)
      }
    }
    callbacks.onSelectChatInFlightSendAction = async (action: ChatInFlightSendAction): Promise<void> => {
      const previousValue = this.chatInFlightSendAction
      this.chatInFlightSendAction = action
      setAppUiStateValue(AppStorageKeys.CHAT_INFLIGHT_SEND_ACTION, action)
      try {
        await this.settingsManager.setChatInFlightSendAction(action)
      } catch (error) {
        console.error('ChatInputSettingsPage', `Failed to set in-flight send action: ${JSON.stringify(error)}`)
        this.chatInFlightSendAction = previousValue
        setAppUiStateValue(AppStorageKeys.CHAT_INFLIGHT_SEND_ACTION, previousValue)
      }
    }
    callbacks.onToggleChatAutoArchiveEnabled = async (value: boolean): Promise<void> => {
      const previousValue = this.chatAutoArchiveEnabled
      this.chatAutoArchiveEnabled = value
      setAppUiStateValue(AppStorageKeys.CHAT_AUTO_ARCHIVE_ENABLED, value)
      try {
        await this.settingsManager.setChatAutoArchiveEnabled(value)
      } catch (error) {
        console.error('ChatInputSettingsPage', `Failed to set auto-archive enabled: ${JSON.stringify(error)}`)
        this.chatAutoArchiveEnabled = previousValue
        setAppUiStateValue(AppStorageKeys.CHAT_AUTO_ARCHIVE_ENABLED, previousValue)
      }
    }
    callbacks.onSelectChatAutoArchiveDays = async (days: number): Promise<void> => {
      const previousValue = this.chatAutoArchiveDays
      this.chatAutoArchiveDays = days
      setAppUiStateValue(AppStorageKeys.CHAT_AUTO_ARCHIVE_DAYS, days)
      try {
        await this.settingsManager.setChatAutoArchiveDays(days)
      } catch (error) {
        console.error('ChatInputSettingsPage', `Failed to set auto-archive days: ${JSON.stringify(error)}`)
        this.chatAutoArchiveDays = previousValue
        setAppUiStateValue(AppStorageKeys.CHAT_AUTO_ARCHIVE_DAYS, previousValue)
      }
    }
    return callbacks
  }

  @Builder
  private PageContent() {
    Scroll(this.compactScroller) {
      Row() {
        Column() {
          if (!this.isDetailPaneMode()) {
            Blank()
              .width('100%')
              .height(this.getCompactContentTopPadding())
          }

          IndexSettingsSheetContent({
            settingsSheetType: SettingsSheetType.CHAT_INPUT,
            chatInputEnterKeySend: this.chatInputEnterKeySend,
            chatHideThinking: this.chatHideThinking,
            chatOrderedResponseHistory: this.chatOrderedResponseHistory,
            chatPasteLongTextAsAttachment: this.chatPasteLongTextAsAttachment,
            chatInFlightSendAction: this.chatInFlightSendAction,
            chatAutoArchiveEnabled: this.chatAutoArchiveEnabled,
            chatAutoArchiveDays: this.chatAutoArchiveDays,
            callbacks: this.buildCallbacks()
          })
        }
        .width('100%')
        .constraintSize({ maxWidth: this.getContentMaxWidth() })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ left: 16, right: 16, bottom: this.getScrollBottomPadding() })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  @Builder
  private DetailPaneHeader() {
    Column() {
      Row() {
        Text($r('app.string.settings_chat_input'))
          .font(getSettingsTypography().pageTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .layoutWeight(1)
      }
      .width('100%')
      .height(64)
      .padding({ left: 24, right: 24 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(getAppUiState().themeBackground)
    .border({ width: { bottom: 1 }, color: getAppUiState().themeDivider })
  }

  @Builder
  private CompactTitleStackBuilder() {
    SettingsCompactTitleBarContent({
      title: $r('app.string.settings_chat_input'),
      onBack: () => {
        this.handleBack()
      }
    })
  }

  build() {
    Column() {
      if (this.isDetailPaneMode()) {
        HdsNavigation() {
          Column() {
            Blank()
              .width('100%')
              .height(this.getCompactContentTopPadding())

            this.PageContent()
          }
          .width('100%')
          .height('100%')
        }
        .width('100%')
        .height('100%')
        .backgroundColor(getAppPageBackgroundColor())
        .titleBar(this.getCompactTitleBarOptions())
        .titleMode(HdsNavigationTitleMode.MINI)
        .systemBarStyle(
          { statusBarContentColor: getHdsStatusBarContentColor() },
          { statusBarContentColor: getHdsStatusBarContentColor() }
        )
        .hideBackButton(shouldUseDrawnNavigation())
        .hideToolBar(true)
        .mode(NavigationMode.Stack)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
      } else {
        HdsNavigation() {
          this.PageContent()
        }
        .width('100%')
        .height('100%')
        .backgroundColor(getAppPageBackgroundColor())
        .titleBar(this.getCompactTitleBarOptions())
        .titleMode(HdsNavigationTitleMode.MINI)
        .systemBarStyle(
          { statusBarContentColor: getHdsStatusBarContentColor() },
          { statusBarContentColor: getHdsStatusBarContentColor() }
        )
        .hideBackButton(shouldUseDrawnNavigation())
        .hideToolBar(true)
        .mode(NavigationMode.Stack)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppPageBackgroundColor())
  }
}

@Builder
export function ChatInputSettingsPageBuilder(name: string, param: Object) {
  NavDestination() {
    Stack() {
      AppThemeBackgroundLayer()
      ChatInputSettingsPage()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    chatInputSettingsPathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (chatInputSettingsPathStack !== null && chatInputSettingsPathStack.size() > 0) {
      chatInputSettingsPathStack.pop()
    }
    return true
  })
}
