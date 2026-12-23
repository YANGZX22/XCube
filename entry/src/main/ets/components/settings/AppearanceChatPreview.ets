import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode } from '@kit.UIDesignKit'
import { ChatMessage, MessageRole, ModelRole, ReasoningLevel } from '../../models/ChatModels'
import { VisualEffectsMode } from '../../models/ThemeColors'
import { getChatBackgroundRawfilePath } from '../../config/ChatBackgroundPresets'
import { ReasoningControlMode } from '../../services/ProviderCompatibilityRegistry'
import { ServiceRegistry } from '../../services/ServiceRegistry'
import { getAppUiState } from '../../state/AppUiState'
import {
  buildChatNavigationTitleBar, ChatNavigationTitleContent,
  CHAT_NAVIGATION_MANUSCRIPT_STACK_BUILDER_HEIGHT, CHAT_NAVIGATION_TITLE_STACK_BUILDER_HEIGHT
} from '../ChatNavigationTitleContent'
import { ChatInputAreaSection } from '../chat/ChatInputAreaSection'
import { ChatMessageListSection } from '../chat/ChatMessageListSection'
import { AppearancePreviewStatusBar, APPEARANCE_PREVIEW_STATUS_BAR_HEIGHT } from './AppearancePreviewStatusBar'

interface PreviewTurn {
  question: Resource
  answer: Resource
  reasoning?: Resource
  durationMs: number
}

const PREVIEW_TURNS: PreviewTurn[] = [
  {
    question: $r('app.string.font_preview_user_message'), answer: $r('app.string.font_preview_ai_message'),
    reasoning: $r('app.string.appearance_preview_reasoning'), durationMs: 4000
  },
  {
    question: $r('app.string.appearance_preview_plan_question'), answer: $r('app.string.appearance_preview_plan_answer'),
    durationMs: 6000
  },
  {
    question: $r('app.string.appearance_preview_notes_question'), answer: $r('app.string.appearance_preview_notes_answer'),
    durationMs: 3000
  }
]

@ComponentV2({ freezeWhenInactive: true })
export struct AppearanceChatPreview {
  @Param chatFontSize: number = 15
  @Local private composerHeight: number = 0
  @Local private reasoningPickerOpen: boolean = false
  @Local private reasoningLevel: string = ReasoningLevel.AUTO
  @Local private knowledgeEnabled: boolean = false
  @Local private previewWidthVp: number = 0
  @Local private previewHeightVp: number = 0
  private readonly model = ServiceRegistry.defaultModel().getModel(ModelRole.CHAT)
  @Local private messages: ChatMessage[] = []
  private title: string = ''

  aboutToAppear(): void {
    const resources = this.getUIContext().getHostContext()?.resourceManager
    if (!resources) return
    try {
      this.title = resources.getStringSync($r('app.string.appearance_preview_conversation').id)
      const messages: ChatMessage[] = []
      const start = Date.now() - PREVIEW_TURNS.length * 60000
      PREVIEW_TURNS.forEach((turn: PreviewTurn, index: number): void => {
        const user = new ChatMessage(`appearance-user-${index}`, MessageRole.USER, resources.getStringSync(turn.question.id))
        const reply = new ChatMessage(`appearance-reply-${index}`, MessageRole.ASSISTANT, resources.getStringSync(turn.answer.id),
          this.model.modelName, this.model.modelId)
        user.timestamp = start + index * 60000
        reply.timestamp = user.timestamp + turn.durationMs
        reply.generationDurationMs = turn.durationMs
        if (turn.reasoning) reply.reasoningContent = resources.getStringSync(turn.reasoning.id)
        messages.push(user, reply)
      })
      this.messages = messages
    } catch (error) {
      console.error('AppearanceChatPreview', 'Could not load example conversation: ' + String(error))
    }
  }

  @Computed
  private get themeRenderKey(): string {
    const state = getAppUiState()
    return `${state.colorTheme}_${state.chatBackgroundDesign}_${state.visualEffectsMode}_${state.isDarkMode ? '1' : '0'}_${state.chatSerifFontEnabled ? '1' : '0'}_${state.chatSerifFontFamily}_${state.chatSerifCjkFontFamily}`
  }

  private get isManuscript(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get activeChatBackgroundDesign(): string {
    return this.isManuscript ? '' : getAppUiState().chatBackgroundDesign
  }

  private get previewIsLandscape(): boolean {
    return this.previewWidthVp > 0 && this.previewHeightVp > 0 && this.previewWidthVp > this.previewHeightVp
  }

  private get titleInset(): number {
    // The regular title already has 8 vp above its centered 40 vp buttons.
    return this.isManuscript ? APPEARANCE_PREVIEW_STATUS_BAR_HEIGHT : APPEARANCE_PREVIEW_STATUS_BAR_HEIGHT - 8
  }

  private getTitleBarOptions(): HdsNavigationTitleBarOptions {
    const options = buildChatNavigationTitleBar(this, (): void => this.Title(), this.titleInset)
    options.avoidLayoutSafeArea = false
    return options
  }

  @Builder
  private Title() {
    Stack() {
      ChatNavigationTitleContent({
        sessionTitle: this.title,
        currentModelId: this.model.modelId,
        currentProviderId: this.model.providerId,
        currentModelName: this.model.modelName,
        currentProviderName: this.model.providerName
      })
      .translate({ y: this.titleInset })
      .focusable(false)
      .accessibilityGroup(true)
      .accessibilityText(this.title)

      AppearancePreviewStatusBar()
        .position({ x: 0, y: 0 })
    }
    .width('100%')
    .height(CHAT_NAVIGATION_TITLE_STACK_BUILDER_HEIGHT)
    .clip(false)
    .hitTestBehavior(HitTestMode.BLOCK_DESCENDANTS)
  }

  build() {
    HdsNavigation() {
      Stack({ alignContent: Alignment.Bottom }) {
        if (this.activeChatBackgroundDesign !== '') {
          Image($rawfile(getChatBackgroundRawfilePath(
            this.activeChatBackgroundDesign,
            this.previewIsLandscape,
            getAppUiState().isDarkMode
          )))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
            .backgroundColor(getAppUiState().themeBackground)
            .hitTestBehavior(HitTestMode.None)
        }

        ChatMessageListSection({
          previewOnly: true,
          messages: this.messages,
          chatFontSize: this.chatFontSize,
          currentModelId: this.model.modelId,
          themeRenderKey: this.themeRenderKey,
          topInsetHeight: this.titleInset + (this.isManuscript ?
            CHAT_NAVIGATION_MANUSCRIPT_STACK_BUILDER_HEIGHT : CHAT_NAVIGATION_TITLE_STACK_BUILDER_HEIGHT),
          bottomPadding: this.composerHeight
        })
        ChatInputAreaSection({
          previewOnly: true,
          currentModelId: this.model.modelId,
          currentProviderId: this.model.providerId,
          currentModelName: this.model.modelName,
          toolSelectionAvailable: true,
          reasoningAvailable: true,
          reasoningControlMode: ReasoningControlMode.TOGGLE,
          reasoningOptions: [ReasoningLevel.OFF, ReasoningLevel.AUTO],
          reasoningLevel: this.reasoningLevel,
          reasoningPickerOpen: this.reasoningPickerOpen,
          onReasoningPickerChange: (open: boolean): void => { this.reasoningPickerOpen = open },
          onReasoningLevelChange: (level: string): void => { this.reasoningLevel = level },
          knowledgeAvailable: true,
          knowledgeEnabled: this.knowledgeEnabled,
          onKnowledgeToggle: (enabled: boolean): void => { this.knowledgeEnabled = enabled }
        })
          .onSizeChange((_old: SizeOptions, size: SizeOptions): void => { this.composerHeight = Number(size.height) })
      }
      .width('100%')
      .height('100%')
      .onSizeChange((_old: SizeOptions, size: SizeOptions): void => {
        const nextW = Number(size.width)
        const nextH = Number(size.height)
        if (Math.abs(nextW - this.previewWidthVp) > 1) {
          this.previewWidthVp = nextW
        }
        if (Math.abs(nextH - this.previewHeightVp) > 1) {
          this.previewHeightVp = nextH
        }
      })
    }
    .width('100%')
    .height('100%')
    .mode(NavigationMode.Stack)
    .titleBar(this.getTitleBarOptions())
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(true)
    .hideToolBar(true)
    .backgroundColor(getAppUiState().themeBackground)
    .clip(true)
  }
}
