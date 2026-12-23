import { MessageAttachment, ReasoningLevel } from '../../models/ChatModels'
import { ChatToolbar } from '../ChatToolbar'
import { ChatInputBar } from '../ChatInputBar'
import { ScreenshotBanner } from '../ScreenshotBanner'
import { SlashCommandPanel } from './SlashCommandPanel'
import { ReasoningControlMode } from '../../services/ProviderCompatibilityRegistry'
import { createSkillDraft, matchSlashCommands, SlashCommandItem } from '../../utils/SlashCommandUtils'
import { getAppUiState } from '../../state/AppUiState'
import { VisualEffectsMode } from '../../models/ThemeColors'
import { CHAT_COMPOSER_HORIZONTAL_INSET_VP } from '../../config/ChatLayout'

@ComponentV2
export struct ChatInputAreaSection {
  @Param previewOnly: boolean = false
  @Local isAiNoticeHidden: boolean = false
  @Local private aiNoticeHeightVp: number = 0
  @Param inputText: string = ''
  @Event onInputTextChange: (value: string) => void = (_value: string): void => {}
  @Param annotationCount: number = 0
  @Event onReviewAnnotations: () => void = () => {}
  @Event onClearAnnotations: () => void = () => {}
  @Param attachments: MessageAttachment[] = []
  @Event onAttachmentsChange: (value: MessageAttachment[]) => void = (_value: MessageAttachment[]): void => {}
  @Param isSending: boolean = false
  @Param isSendDispatching: boolean = false
  @Param inFlightSendMenuAvailable: boolean = false
  @Param queuedMessageCount: number = 0
  @Param isAwaitingResponse: boolean = false
  @Param currentModelId: string = ''
  @Param currentProviderId: string = ''
  @Param currentModelName: string = ''
  @Param currentConversationGoal: string = ''
  @Param skillCommands: SlashCommandItem[] = []
  @Param currentProviderIconType: string = ''
  @Param currentProviderIconPath: string = ''
  @Param currentProviderTextIcon: string = ''
  @Param currentProviderTextIconBgColor: string = ''
  @Param currentProviderCustomImagePath: string = ''
  @Param currentProviderBrandColor: ResourceColor = ''
  @Param autoFocus: boolean = false
  @Param isEditing: boolean = false
  @Param toolSelectionAvailable: boolean = false
  @Param hasSelectedTools: boolean = false
  @Event onOpenTools: () => void = (): void => {}
  @Param reasoningAvailable: boolean = false
  @Param reasoningControlMode: ReasoningControlMode = ReasoningControlMode.NONE
  @Param reasoningOptions: string[] = []
  @Param reasoningInProgress: boolean = false
  @Param reasoningLevel: string = ReasoningLevel.OFF
  @Param reasoningPickerOpen: boolean = false
  @Event onReasoningPickerChange: (open: boolean) => void = () => {}
  @Event onReasoningLevelChange: (value: string) => void =
    (_value: string): void => {}
  @Param knowledgeEnabled: boolean = false
  @Param knowledgeAvailable: boolean = false
  @Event onKnowledgeToggle: (enabled: boolean) => void =
    (_enabled: boolean): void => {}
  @Param workspaceActive: boolean = false
  @Param browserModelActive: boolean = false
  @Param browserActive: boolean = false
  @Param hasRecentScreenshot: boolean = false
  @Param bottomAvoidHeight: number = 0
  @Param inputLiftOffsetVp: number = 0
  @Param toolbarLiftOffsetVp: number = 0
  @Param contentMaxWidth: number = 99999
  @Event onCancelEdit: () => void = () => {}
  @Event onSend: () => void = () => {}
  @Event onStop: () => void = () => {}
  @Event onQueueSend: () => void = () => {}
  @Event onSteerSend: () => void = () => {}
  @Event onModelIconClick: () => void = () => {}
  @Event onSelectAttachments: (attachments: MessageAttachment[]) => void =
    (_attachments: MessageAttachment[]): void => {}
  @Event onVoiceInput: () => void = (): void => {}
  @Event onInputFocus: () => void = () => {}
  @Event onInputBlur: () => void = () => {}
  @Event onComposerContentChanged: () => void = () => {}
  @Event onRecentPhotoDetected: (detected: boolean) => void = (_detected: boolean): void => {}
  @Event onSlashCommand: (commandId: string) => void = (_commandId: string): void => {}
  private composerController: TextAreaController = new TextAreaController()
  @Param showManuscriptScrollTop: boolean = false
  @Param showManuscriptScrollBottom: boolean = false
  @Param manuscriptScrollBottomLoading: boolean = false
  @Param showManuscriptHistory: boolean = false
  @Param showManuscriptCanvas: boolean = false
  @Param showManuscriptPlan: boolean = false
  @Param historyPreviewExpanded: boolean = false
  @Param canvasPanelOpen: boolean = false
  @Param planPanelOpen: boolean = false
  @Param planRunning: boolean = false
  @Event onManuscriptScrollTop: () => void = () => {}
  @Event onManuscriptScrollBottom: () => void = () => {}
  @Event onManuscriptHistory: () => void = () => {}
  @Event onManuscriptCanvas: () => void = () => {}
  @Event onOpenWorkspace: () => void = () => {}
  @Event onOpenBrowser: () => void = () => {}
  @Event onManuscriptPlan: () => void = () => {}

  private getEffectiveContentMaxWidth(): number {
    return this.contentMaxWidth > 0 ? this.contentMaxWidth : 99999
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  // 编辑既有消息时不接受斜杠命令：那次输入的目标是改写消息本身
  @Computed
  private get visibleSlashCommands(): SlashCommandItem[] {
    if (this.isEditing) {
      return []
    }
    return matchSlashCommands(this.inputText, this.skillCommands)
  }

  private selectCommand(command: SlashCommandItem): void {
    if (!command.skillId) {
      this.onSlashCommand(command.id)
      return
    }
    const draft = createSkillDraft(command.skillId, command.skillName)
    this.onInputTextChange(draft)
    this.getUIContext().getFocusController().requestFocus(this.isManuscriptMode ? 'manuscriptChatInputTextArea' : 'chatInputTextArea')
    setTimeout((): void => {
      if (this.inputText === draft) this.composerController.caretPosition(0)
    }, 0)
  }

  private getAiNoticeMinHeight(): number {
    return Math.max(24, this.bottomAvoidHeight)
  }

  private getAiNoticeBottomPadding(): number {
    if (this.bottomAvoidHeight <= 0) {
      return 6
    }
    return Math.min(10, Math.max(6, Math.round(this.bottomAvoidHeight * 0.28)))
  }

  private toggleAiGenerationNotice(): void {
    this.getUIContext().animateTo({ duration: 260, curve: Curve.EaseInOut }, () => {
      this.isAiNoticeHidden = !this.isAiNoticeHidden
    })
  }

  @Builder
  private AiGenerationNotice() {
    // 复用底部安全区并贴底裁剪，文案高度自适应；显隐时直接从屏幕最底部滑入滑出，不额外堆叠底部空白。
    Row() {
      Row({ space: 4 }) {
        SymbolGlyph($r('sys.symbol.AI_model'))
          .fontSize(12)
          .fontColor([getAppUiState().themePrimary])
          .accessibilityLevel('no')
          .hitTestBehavior(HitTestMode.None)

        Text($r('app.string.chat_ai_generation_notice'))
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(getAppUiState().themeTextTertiary)
          .textAlign(TextAlign.Center)
          .constraintSize({ maxWidth: '90%' })
          .hitTestBehavior(HitTestMode.None)
      }
      .padding({ left: 8, right: 8, top: 2, bottom: 2 })
      .alignItems(VerticalAlign.Center)
      .constraintSize({ maxWidth: '100%' })
      .translate({
        y: this.isAiNoticeHidden
          ? Math.max(this.aiNoticeHeightVp, this.getAiNoticeMinHeight()) + 6
          : 0
      })
      .opacity(this.isAiNoticeHidden ? 0 : 1)
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .constraintSize({ minHeight: this.getAiNoticeMinHeight() })
    .padding({ top: 2, bottom: this.getAiNoticeBottomPadding() })
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .clip(true)
    .onSizeChange((_oldSize: SizeOptions, newSize: SizeOptions): void => {
      const height = Number(newSize.height)
      if (Number.isFinite(height) && height > 0 && Math.abs(height - this.aiNoticeHeightVp) > 0.5) {
        this.aiNoticeHeightVp = height
      }
    })
    .accessibilityGroup(true)
    .accessibilityText($r('app.string.chat_ai_generation_notice'))
    .accessibilityDescription(this.isAiNoticeHidden ? $r('app.string.chat_ai_notice_show_hint') :
      $r('app.string.chat_ai_notice_hide_hint'))
    .gesture(
      LongPressGesture({ duration: 500, repeat: false })
        .onAction(() => {
          this.toggleAiGenerationNotice()
        })
    )
  }

  build() {
    Column() {
      Column() {
        Column() {
          Row() {
            if (!this.previewOnly) {
              ScreenshotBanner({
                attachments: this.attachments,
                hasRecentPhoto: this.hasRecentScreenshot,
                onAttachmentsChange: (value: MessageAttachment[]): void => {
                  this.onAttachmentsChange(value)
                }
              })
            }
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .padding({ bottom: 8 })

          if (this.visibleSlashCommands.length > 0) {
            SlashCommandPanel({
              commands: this.visibleSlashCommands,
              currentModelId: this.currentModelId,
              currentProviderId: this.currentProviderId,
              currentModelName: this.currentModelName,
              currentConversationGoal: this.currentConversationGoal,
              onSelectCommand: (command: SlashCommandItem): void => {
                this.selectCommand(command)
              }
            })
          }

          ChatToolbar({
          horizontalViewportOutsetVp: this.isManuscriptMode ? 0 : CHAT_COMPOSER_HORIZONTAL_INSET_VP,
          toolSelectionAvailable: this.toolSelectionAvailable,
          hasSelectedTools: this.hasSelectedTools,
          onOpenTools: (): void => {
            this.onOpenTools()
          },
          reasoningAvailable: this.reasoningAvailable,
          reasoningControlMode: this.reasoningControlMode,
          reasoningOptions: this.reasoningOptions,
          reasoningInProgress: this.reasoningInProgress,
          reasoningLevel: this.reasoningLevel,
          reasoningPickerOpen: this.reasoningPickerOpen,
          onReasoningPickerChange: (open: boolean) => this.onReasoningPickerChange(open),
          onReasoningLevelChange: (value: string): void => {
            this.onReasoningLevelChange(value)
          },
          knowledgeEnabled: this.knowledgeEnabled,
          knowledgeAvailable: this.knowledgeAvailable,
          onKnowledgeToggle: (enabled: boolean): void => {
            this.onKnowledgeToggle(enabled)
          },
          workspaceActive: this.workspaceActive,
          browserModelActive: this.browserModelActive,
          browserActive: this.browserActive,
          showScrollTopAction: this.showManuscriptScrollTop,
          showScrollBottomAction: this.showManuscriptScrollBottom,
          scrollBottomActionLoading: this.manuscriptScrollBottomLoading,
          showHistoryAction: this.showManuscriptHistory,
          showCanvasAction: this.showManuscriptCanvas,
          showPlanAction: this.showManuscriptPlan,
          historyPreviewExpanded: this.historyPreviewExpanded,
          canvasPanelOpen: this.canvasPanelOpen,
          planPanelOpen: this.planPanelOpen,
          planRunning: this.planRunning,
          onScrollTopAction: (): void => {
            this.onManuscriptScrollTop()
          },
          onScrollBottomAction: (): void => {
            this.onManuscriptScrollBottom()
          },
          onHistoryAction: (): void => {
            this.onManuscriptHistory()
          },
          onCanvasAction: (): void => {
            this.onManuscriptCanvas()
          },
          onOpenWorkspace: (): void => {
            this.onOpenWorkspace()
          },
          onOpenBrowser: (): void => this.onOpenBrowser(),
          onPlanAction: (): void => {
            this.onManuscriptPlan()
          }
        })
        }
        .width('100%')
        .clip(false)
        .zIndex(1)
        .translate({ x: 0, y: -this.toolbarLiftOffsetVp })

        Column() {
          ChatInputBar({
          previewOnly: this.previewOnly,
          composerController: this.composerController,
          annotationCount: this.annotationCount,
          onReviewAnnotations: this.onReviewAnnotations,
          onClearAnnotations: this.onClearAnnotations,
          inputText: this.inputText,
          onInputTextChange: (value: string): void => {
            this.onInputTextChange(value)
          },
          attachments: this.attachments,
          onAttachmentsChange: (value: MessageAttachment[]): void => {
            this.onAttachmentsChange(value)
          },
          isSending: this.isSending,
          isSendDispatching: this.isSendDispatching,
          inFlightSendMenuAvailable: this.inFlightSendMenuAvailable,
          queuedMessageCount: this.queuedMessageCount,
          isAwaitingResponse: this.isAwaitingResponse,
          currentModelId: this.currentModelId,
          currentProviderId: this.currentProviderId,
          currentModelName: this.currentModelName,
          currentProviderIconType: this.currentProviderIconType,
          currentProviderIconPath: this.currentProviderIconPath,
          currentProviderTextIcon: this.currentProviderTextIcon,
          currentProviderTextIconBgColor: this.currentProviderTextIconBgColor,
          currentProviderCustomImagePath: this.currentProviderCustomImagePath,
          currentProviderBrandColor: this.currentProviderBrandColor,
          autoFocus: this.autoFocus,
          isEditing: this.isEditing,
          onCancelEdit: (): void => {
            this.onCancelEdit()
          },
          onSend: (): void => {
            this.onSend()
          },
          onStop: (): void => {
            this.onStop()
          },
          onQueueSend: (): void => {
            this.onQueueSend()
          },
          onSteerSend: (): void => {
            this.onSteerSend()
          },
          onModelIconClick: (): void => {
            this.onModelIconClick()
          },
          onSelectAttachments: this.onSelectAttachments,
          onVoiceInput: this.onVoiceInput,
          onInputFocus: (): void => {
            this.onInputFocus()
          },
          onInputBlur: (): void => {
            this.onInputBlur()
          },
          onComposerContentChanged: (): void => {
            this.onComposerContentChanged()
          },
          onRecentPhotoDetected: (detected: boolean): void => {
            this.onRecentPhotoDetected(detected)
          },
          showManuscriptScrollTop: this.showManuscriptScrollTop,
          showManuscriptScrollBottom: this.showManuscriptScrollBottom,
          manuscriptScrollBottomLoading: this.manuscriptScrollBottomLoading,
          showManuscriptHistory: this.showManuscriptHistory,
          showManuscriptCanvas: this.showManuscriptCanvas,
          showManuscriptPlan: this.showManuscriptPlan,
          onManuscriptScrollTop: (): void => {
            this.onManuscriptScrollTop()
          },
          onManuscriptScrollBottom: (): void => {
            this.onManuscriptScrollBottom()
          },
          onManuscriptHistory: (): void => {
            this.onManuscriptHistory()
          },
          onManuscriptPlan: (): void => {
            this.onManuscriptPlan()
          },
          onManuscriptCanvas: (): void => {
            this.onManuscriptCanvas()
          }
        })
        .id(this.previewOnly ? 'appearance-preview-composer' : 'chat-composer-surface')
        .hitTestBehavior(this.previewOnly ? HitTestMode.BLOCK_DESCENDANTS : HitTestMode.Default)

        this.AiGenerationNotice()
        }
        .width('100%')
        .clip(false)
        .zIndex(2)
        .translate({ x: 0, y: -this.inputLiftOffsetVp })
      }
      .width('100%')
      .clip(false)
      .constraintSize({ maxWidth: this.getEffectiveContentMaxWidth() })
    }
    .width('100%')
    .clip(false)
    .alignItems(HorizontalAlign.Center)
    .padding(this.isManuscriptMode ? { left: 20, right: 20, top: 14 } : {
      left: CHAT_COMPOSER_HORIZONTAL_INSET_VP, right: CHAT_COMPOSER_HORIZONTAL_INSET_VP, top: 6
    })
    .backgroundColor(this.isManuscriptMode ? getAppUiState().themeBackground : Color.Transparent)
    .border({
      width: this.isManuscriptMode ? { top: 1 } : 0,
      color: getAppUiState().themeDivider
    })
  }
}
