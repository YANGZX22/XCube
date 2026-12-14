import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { getSettingsTypography, SETTINGS_SUBTITLE_LINE_HEIGHT } from '../settings/SettingsTypography'
import { ImmersiveButtonSurface } from '../ImmersiveButtonSurface'
import { ImmersiveSegmentButton } from '../settings/ImmersiveSegmentButton'
import { SegmentButtonV2Items } from '@kit.ArkUI'
import { HandAdaptiveFollowTarget } from '../../config/HandAdaptiveSettings'
import { VisualEffectsMode } from '../../models/ThemeColors'
import {
  ThemeMode,
  AppLanguage,
  CHAT_AUTO_ARCHIVE_DAYS_OPTIONS,
  ChatInFlightSendAction,
  DEFAULT_CHAT_AUTO_ARCHIVE_DAYS,
  DEFAULT_CHAT_AUTO_ARCHIVE_ENABLED,
  DEFAULT_CHAT_INFLIGHT_SEND_ACTION
} from '../../services/PreferencesService'
import { SettingsSheetType } from '../../pages/index/IndexPageTypes'
import { IndexSettingsSheetActionCallbacks } from '../../pages/index/IndexSettingsSheetCoordinator'
import { getAppUiState } from '../../state/AppUiState'

@ComponentV2
export struct IndexSettingsSheetContent {
  @Param settingsSheetType: SettingsSheetType = SettingsSheetType.NONE
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themeDivider(): string {
    return getAppUiState().themeDivider
  }
  @Param currentThemeMode: ThemeMode = ThemeMode.SYSTEM
  @Param currentLanguage: AppLanguage = AppLanguage.SYSTEM
  @Param notifyEnabled: boolean = true
  @Param notifyOnComplete: boolean = true
  @Param notifyOnFailed: boolean = true
  @Param chatInputEnterKeySend: boolean = false
  @Param chatHideThinking: boolean = false
  @Param chatOrderedResponseHistory: boolean = false
  @Param chatPasteLongTextAsAttachment: boolean = true
  @Param chatInFlightSendAction: ChatInFlightSendAction = DEFAULT_CHAT_INFLIGHT_SEND_ACTION
  @Param chatAutoArchiveEnabled: boolean = DEFAULT_CHAT_AUTO_ARCHIVE_ENABLED
  @Param chatAutoArchiveDays: number = DEFAULT_CHAT_AUTO_ARCHIVE_DAYS
  @Param handAdaptiveEnabled: boolean = false
  @Param handAdaptiveFollowTarget: HandAdaptiveFollowTarget = HandAdaptiveFollowTarget.PLUS
  @Param handAdaptiveUnsupported: boolean = false
  @Param callbacks: IndexSettingsSheetActionCallbacks = new IndexSettingsSheetActionCallbacks()
  private followTargetItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.hand_adaptive_follow_taskbar') },
    { text: $r('app.string.hand_adaptive_follow_plus') }
  ])
  private inFlightSendActionItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.chat_inflight_send_action_steer') },
    { text: $r('app.string.chat_inflight_send_action_queue') },
    { text: $r('app.string.chat_inflight_send_action_ask') }
  ])
  private autoArchiveDaysItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.chat_auto_archive_days_30') },
    { text: $r('app.string.chat_auto_archive_days_60') },
    { text: $r('app.string.chat_auto_archive_days_90') },
    { text: $r('app.string.chat_auto_archive_days_180') }
  ])

  private getAutoArchiveDaysIndex(): number {
    for (let i = 0; i < CHAT_AUTO_ARCHIVE_DAYS_OPTIONS.length; i++) {
      if (CHAT_AUTO_ARCHIVE_DAYS_OPTIONS[i] === this.chatAutoArchiveDays) {
        return i
      }
    }
    return 0
  }

  private selectAutoArchiveDays(index: number): void {
    if (index < 0 || index >= CHAT_AUTO_ARCHIVE_DAYS_OPTIONS.length) {
      return
    }
    const days = CHAT_AUTO_ARCHIVE_DAYS_OPTIONS[index]
    if (days === this.chatAutoArchiveDays) {
      return
    }
    void this.callbacks.onSelectChatAutoArchiveDays(days)
  }

  private getInFlightSendActionIndex(): number {
    if (this.chatInFlightSendAction === ChatInFlightSendAction.STEER) {
      return 0
    }
    if (this.chatInFlightSendAction === ChatInFlightSendAction.QUEUE) {
      return 1
    }
    return 2
  }

  private selectInFlightSendAction(index: number): void {
    let action = ChatInFlightSendAction.ASK
    if (index === 0) {
      action = ChatInFlightSendAction.STEER
    } else if (index === 1) {
      action = ChatInFlightSendAction.QUEUE
    } else if (index !== 2) {
      return
    }
    if (action === this.chatInFlightSendAction) {
      return
    }
    this.callbacks.onSelectChatInFlightSendAction(action)
  }

  private selectFollowTarget(index: number): void {
    if (index !== 0 && index !== 1) {
      return
    }
    const target = index === 0 ? HandAdaptiveFollowTarget.TASKBAR : HandAdaptiveFollowTarget.PLUS
    if (target === this.handAdaptiveFollowTarget) {
      return
    }
    // V2 自己处理点击和拖拽的选中动画，不再嵌套外层 animateTo。
    this.callbacks.onSelectHandAdaptiveFollowTarget(target)
  }

  @Builder
  private ThemeOptionItem(mode: ThemeMode, label: Resource) {
    Row() {
      Text(label)
        .font(getSettingsTypography().itemTitle)
        .fontColor(getAppUiState().themeTextPrimary)

      Blank()

      if (this.currentThemeMode === mode) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(20)
          .fontColor([this.themePrimary])
      }
    }
    .width('100%')
    .height(56)
    .padding({ left: 8, right: 8 })
    .onClick(() => {
      this.callbacks.onSelectTheme(mode)
    })
  }

  @Builder
  private LanguageOptionItem(language: AppLanguage, label: Resource) {
    Row() {
      Text(label)
        .font(getSettingsTypography().itemTitle)
        .fontColor(getAppUiState().themeTextPrimary)

      Blank()

      if (this.currentLanguage === language) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(20)
          .fontColor([this.themePrimary])
      }
    }
    .width('100%')
    .height(56)
    .padding({ left: 8, right: 8 })
    .onClick(() => {
      this.callbacks.onSelectLanguage(language)
    })
  }

  @Builder
  private HandAdaptiveToggleItem(title: Resource, desc: Resource, checked: boolean, enabled: boolean,
    onChanged: (value: boolean) => void) {
    Row() {
      Column() {
        Text(title)
          .font(getSettingsTypography().itemTitle)
          .fontColor(enabled ? getAppUiState().themeTextPrimary : $r('app.color.text_tertiary'))

        Text(desc)
          .font(getSettingsTypography().subtitle)
          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .fontColor(enabled ? $r('app.color.text_caption') : $r('app.color.text_tertiary'))
          .margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: checked })
        .selectedColor(this.themePrimary)
        .enabled(enabled)
        .systemMaterial(createAppImmersiveMaterial())
        .switchPointColor(Color.White)
        .onChange((value: boolean) => {
          onChanged(value)
        })
    }
    .width('100%')
    .padding({ left: 8, right: 8, top: 12, bottom: 12 })
  }

  @Builder
  private HandAdaptiveSheetContent() {
    Column() {
      this.HandAdaptiveToggleItem($r('app.string.hand_adaptive_master_title'),
        $r('app.string.hand_adaptive_master_desc'), this.handAdaptiveEnabled, true, (value: boolean) => {
          this.callbacks.onToggleHandAdaptiveEnabled(value)
        })

      if (this.handAdaptiveEnabled) {
        Divider().color(this.themeDivider)

        Column({ space: 10 }) {
          Text($r('app.string.hand_adaptive_follow_target_title'))
            .font(getSettingsTypography().itemTitle)
            .fontColor(getAppUiState().themeTextPrimary)

          ImmersiveSegmentButton({
            items: this.followTargetItems,
            selectedIndex: this.handAdaptiveFollowTarget === HandAdaptiveFollowTarget.TASKBAR ? 0 : 1,
            allowMaterial: getAppUiState().visualEffectsMode !== VisualEffectsMode.MANUSCRIPT,
            onSelectIndex: (index: number): void => this.selectFollowTarget(index)
          })

          Text($r('app.string.hand_adaptive_follow_target_desc'))
            .font(getSettingsTypography().subtitle)
            .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
            .fontColor($r('app.color.text_caption'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 8, right: 8, top: 16, bottom: 12 })

        if (this.handAdaptiveUnsupported) {
          Text($r('app.string.hand_adaptive_unsupported_tip'))
            .font(getSettingsTypography().subtitle)
            .width('100%')
            .textAlign(TextAlign.Start)
            .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
            .fontColor($r('app.color.status_error'))
            .margin({ top: 12 })
            .padding({ left: 8, right: 8 })
        }
      }
    }
    .width('100%')
  }

  @Builder
  private NotificationToggleItem(title: Resource, desc: Resource, checked: boolean, onChanged: (value: boolean) =>
    void) {
    Row() {
      Column() {
        Text(title)
          .font(getSettingsTypography().itemTitle)
          .fontColor(getAppUiState().themeTextPrimary)

        Text(desc)
          .font(getSettingsTypography().subtitle)
          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .fontColor($r('app.color.text_caption'))
          .margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: checked })
        .selectedColor(this.themePrimary)
        .systemMaterial(createAppImmersiveMaterial())
        .switchPointColor(Color.White)
        .onChange((value: boolean) => {
          onChanged(value)
        })
    }
    .width('100%')
    .padding({ left: 8, right: 8, top: 12, bottom: 12 })
  }

  @Builder
  private ChatInputSheetContent() {
    Column() {
      this.NotificationToggleItem($r('app.string.chat_input_independent_send_button_title'),
        $r('app.string.chat_input_independent_send_button_desc'), this.chatInputEnterKeySend, (value: boolean) => {
          this.callbacks.onToggleChatInputEnterKeySend(value)
        })

      Divider().color(this.themeDivider)

      this.NotificationToggleItem($r('app.string.chat_hide_thinking_title'),
        $r('app.string.chat_hide_thinking_desc'), this.chatHideThinking, (value: boolean) => {
          this.callbacks.onToggleChatHideThinking(value)
        })

      Divider().color(this.themeDivider)

      this.NotificationToggleItem($r('app.string.chat_ordered_response_history_title'),
        $r('app.string.chat_ordered_response_history_desc'), this.chatOrderedResponseHistory, (value: boolean) => {
          this.callbacks.onToggleChatOrderedResponseHistory(value)
        })

      Divider().color(this.themeDivider)

      this.NotificationToggleItem($r('app.string.chat_paste_long_text_as_attachment_title'),
        $r('app.string.chat_paste_long_text_as_attachment_desc'), this.chatPasteLongTextAsAttachment,
        (value: boolean) => {
          this.callbacks.onToggleChatPasteLongTextAsAttachment(value)
        })

      Divider().color(this.themeDivider)

      Column({ space: 10 }) {
        Column({ space: 4 }) {
          Text($r('app.string.chat_inflight_send_action_title'))
            .font(getSettingsTypography().itemTitle)
            .fontColor(getAppUiState().themeTextPrimary)

          Text($r('app.string.chat_inflight_send_action_desc'))
            .font(getSettingsTypography().subtitle)
            .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
            .fontColor($r('app.color.text_caption'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        ImmersiveSegmentButton({
          items: this.inFlightSendActionItems,
          selectedIndex: this.getInFlightSendActionIndex(),
          allowMaterial: getAppUiState().visualEffectsMode !== VisualEffectsMode.MANUSCRIPT,
          onSelectIndex: (index: number): void => this.selectInFlightSendAction(index)
        })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 8, right: 8, top: 14, bottom: 12 })

      Divider().color(this.themeDivider)

      this.NotificationToggleItem(
        $r('app.string.chat_auto_archive_title'),
        $r('app.string.chat_auto_archive_desc'),
        this.chatAutoArchiveEnabled,
        (value: boolean) => {
          void this.callbacks.onToggleChatAutoArchiveEnabled(value)
        }
      )

      if (this.chatAutoArchiveEnabled) {
        Column({ space: 10 }) {
          Text($r('app.string.chat_auto_archive_days_title'))
            .font(getSettingsTypography().subtitle)
            .fontColor($r('app.color.text_caption'))

          ImmersiveSegmentButton({
            items: this.autoArchiveDaysItems,
            selectedIndex: this.getAutoArchiveDaysIndex(),
            allowMaterial: getAppUiState().visualEffectsMode !== VisualEffectsMode.MANUSCRIPT,
            onSelectIndex: (index: number): void => this.selectAutoArchiveDays(index)
          })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 8, right: 8, top: 2, bottom: 12 })
      }
    }
    .width('100%')
  }

  @Builder
  private OpenSystemNotificationSettingsEntry() {
    Column() {
      Text($r('app.string.notification_system_settings_tip'))
        .font(getSettingsTypography().subtitle)
        .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
        .fontColor($r('app.color.text_caption'))
        .margin({ top: 10, bottom: 10 })

      Stack({ alignContent: Alignment.TopStart }) {
        ImmersiveButtonSurface({
          materialFactory: () => (createAppImmersiveMaterial({
              interactive: true,
              lightEffect: { color: undefined }
            })),
          cornerRadius: 12
        }) {
          Button($r('app.string.notification_open_system_settings'))
            .width('100%')
            .height(40)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themePrimary)
            .backgroundColor(Color.Transparent)
            .borderRadius(12)
            .onClick(() => {
              this.callbacks.onOpenSystemNotificationSettings()
            })
        }
      }
      .width('100%')
      .height(40)
      .clip(false)
    }
    .width('100%')
    .padding({ left: 8, right: 8, top: 2, bottom: 2 })
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      if (this.settingsSheetType === SettingsSheetType.THEME) {
        this.ThemeOptionItem(ThemeMode.SYSTEM, $r('app.string.theme_system'))
        Divider().color(this.themeDivider)
        this.ThemeOptionItem(ThemeMode.LIGHT, $r('app.string.theme_light'))
        Divider().color(this.themeDivider)
        this.ThemeOptionItem(ThemeMode.DARK, $r('app.string.theme_dark'))
      } else if (this.settingsSheetType === SettingsSheetType.LANGUAGE) {
        this.LanguageOptionItem(AppLanguage.SYSTEM, $r('app.string.language_system'))
        Divider().color(this.themeDivider)
        this.LanguageOptionItem(AppLanguage.ZH_CN, $r('app.string.language_zh_cn'))
        Divider().color(this.themeDivider)
        this.LanguageOptionItem(AppLanguage.EN_US, $r('app.string.language_en_us'))
      } else if (this.settingsSheetType === SettingsSheetType.HAND_ADAPTIVE) {
        this.HandAdaptiveSheetContent()
      } else if (this.settingsSheetType === SettingsSheetType.NOTIFICATION) {
        this.NotificationToggleItem($r('app.string.notification_enabled_title'),
          $r('app.string.notification_enabled_desc'), this.notifyEnabled, (value: boolean) => {
            this.callbacks.onToggleNotifyEnabled(value)
          })

        Divider().color(this.themeDivider)

        this.NotificationToggleItem($r('app.string.notification_on_complete_title'),
          $r('app.string.notification_on_complete_desc'), this.notifyOnComplete, (value: boolean) => {
            this.callbacks.onToggleNotifyOnComplete(value)
          })

        Divider().color(this.themeDivider)

        this.NotificationToggleItem($r('app.string.notification_on_failed_title'),
          $r('app.string.notification_on_failed_desc'), this.notifyOnFailed, (value: boolean) => {
            this.callbacks.onToggleNotifyOnFailed(value)
          })

        Divider().color(this.themeDivider).margin({ top: 6 })
        this.OpenSystemNotificationSettingsEntry()
      } else if (this.settingsSheetType === SettingsSheetType.CHAT_INPUT) {
        this.ChatInputSheetContent()
      } else {
        Column()
          .width('100%')
          .height(1)
      }
    }
    .width('100%')
    .padding({
      left: 16,
      right: 16,
      bottom: 32
    })
  }
}
