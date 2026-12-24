import {
  MODEL_CONFIG_SKILL,
  OPEN_MODEL_CONFIG_CHAT,
  OPEN_THEME_DESIGN_CHAT,
  THEME_DESIGN_SKILL
} from '../config/BuiltinSkillIds'
import { createSkillDraft } from '../utils/SlashCommandUtils'
import { createAppImmersiveMaterial, getCardMaterialPreset, isAppMaterialEnabled } from '../utils/AppMaterial'
import { AdaptiveBindSheetSize, withAdaptiveSheetOptions } from '../utils/AdaptiveSheetOptions'
import { MaterialEffectPreset } from '../config/MaterialEffectPreset'
import { getSettingsTypography } from '../components/settings/SettingsTypography'
import { ImmersiveFieldSurface } from '../components/ImmersiveFieldSurface'
import { getAppPromptLanguage } from '../utils/LocalizedTextUtils'
import { ImmersiveButtonSurface } from '../components/ImmersiveButtonSurface'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../components/ImmersiveListSurface'
import { getBlurBottomShadow, getBlurFloatingActionShadow } from '../utils/BlurShadowUtils'
import { curves, KeyboardAvoidMode, SymbolGlyphModifier } from '@kit.ArkUI'
import { ConfigurationConstant, common, bundleManager } from '@kit.AbilityKit'
import { privacyManager } from '@kit.AppGalleryKit'
import { notificationManager } from '@kit.NotificationKit'
import { motion } from '@kit.MultimodalAwarenessKit'
import { BusinessError, commonEventManager } from '@kit.BasicServicesKit'
import abilityAccessCtrl, { Permissions, PermissionRequestResult } from '@ohos.abilityAccessCtrl'
import {
  HdsNavigation,
  HdsNavigationMenuItemOptions,
  HdsNavigationTitleBarOptions,
  HdsNavigationTitleMode,
  HdsTabs,
  HdsTabsFloatingStyle
} from '@kit.UIDesignKit'
import { getHdsMaterialLightColor, getHdsSystemMaterialEffect, HdsTabsBlurModifier, DrawnTabsContentModifier } from '../utils/HdsMaterialSupport'
import {
  ApiStyle,
  ChatSession,
  ChatMessage,
  ModelInfo,
  ModelProvider,
  ModelType,
  ProviderType
} from '../models/ChatModels'
import { Assistant, DEFAULT_ASSISTANT_ID } from '../models/AssistantModels'
import { ChatViewModel, TitleUpdateDetails } from '../viewmodels/ChatViewModel'
import { SettingsChangeCallback } from '../viewmodels/SettingsManager'
import {
  ThemeMode,
  AppLanguage,
  ChatInFlightSendAction,
  DEFAULT_CHAT_AUTO_ARCHIVE_DAYS,
  DEFAULT_CHAT_AUTO_ARCHIVE_ENABLED,
  DEFAULT_CHAT_INFLIGHT_SEND_ACTION,
  PreferenceKeys,
  getPreferencesService
} from '../services/PreferencesService'
import { dismissActiveSnackBarOnBack, showSnackBar, SnackBarDisplayOptions, SnackBarTone } from '../utils/ToastUtil'
import { copySessionDeepLink } from '../utils/SessionDeepLinkUtils'
import { MultiSelectToolbar } from '../components/MultiSelectToolbar'
import { SharePreviewSheet } from '../components/SharePreviewSheet'
import { WhatsNewSheet, WHATS_NEW_SHOWN_TOKEN, WHATS_NEW_TARGET_VERSION } from '../components/WhatsNewSheet'
import { DittoOnboardingCover } from '../components/DittoOnboardingCover'
import { DittoDeskCover } from '../components/ditto/DittoDeskCover'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import { DittoAvatar } from '../components/ditto/DittoAvatar'
import { DittoPinnedCardRow } from '../components/ditto/DittoPinnedCardRow'
import { getDittoService, getDittoState, DittoState } from '../services/DittoService'
import {
  addDittoSignalListener,
  consumePendingDittoFocusCardId,
  consumePendingDittoOpenDesk,
  DITTO_SIGNAL_GUIDE_ENTRY,
  DITTO_SIGNAL_OPEN_DESK,
  requestOpenDittoDesk
} from '../services/DittoSignals'
import { DittoCard, DittoCardStatus, DittoRunReason } from '../models/DittoModels'
import { UserAgreementModal, UserAgreementUpdateDialog } from '../components/UserAgreementModal'
import {
  CURRENT_USER_AGREEMENT_VERSION,
  resolvePendingUserAgreementMode,
  UserAgreementPresentationMode
} from '../config/UserAgreementConfig'
import { OperationIconKind } from '../config/OperationIconConfig'
import { OperationIcon } from '../components/OperationIcon'
import { THEME_SETTINGS_TAB_FONT, ThemeModeSettingsRouteParams } from './ThemeModeSettingsPage'
import { ProviderBalanceSheet, BalanceSheetState } from '../components/ProviderBalanceSheet'
import { ColorTheme, ThemeColorConfig, VisualEffectsMode } from '../models/ThemeColors'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { detectAndRegisterChatSerifFonts } from '../utils/ChatSerifFontUtils'
import { BalanceResult, getProviderBalanceService, ProviderBalanceService } from '../services/ProviderBalanceService'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { SettingsRouteName } from '../config/SettingsRouteName'
import {
  clampExpandedRightPaneWidth,
  clampExpandedSidebarWidth,
  clampExpandedSplitListWidth,
  EXPANDED_PANE_SPLITTER_WIDTH_VP,
  EXPANDED_SPLIT_DETAIL_MIN_WIDTH_VP,
  EXPANDED_SPLIT_LIST_MAX_WIDTH_VP,
  EXPANDED_SPLIT_LIST_MIN_WIDTH_VP,
  getIndexChatListPaneWidth,
  LayoutSizeClass,
  resolveExpandedPaneWidths,
  resolveExpandedSplitListWidth
} from '../config/LayoutProfile'
import { isLandscapeExpandedLayout } from '../utils/SettingsPageLayoutHelper'
import { createButtonTouchHandler, getButtonScale } from '../utils/ButtonAnimationUtils'
import {
  countSelectedIdsInCandidates,
  mergeSelectAllIds,
  removeCandidateIds,
  toggleSelectionById
} from '../utils/SelectionHelper'
import { ChatTaskStatus } from '../models/ChatTaskModels'
import {
  parseInAppTaskAlertPayload,
  parseOpenSessionPayload
} from '../utils/TaskAlertUtils'
import { IndexBottomTabItem } from '../components/index/IndexBottomTabItem'
import { DRAWN_TITLE_ACTION_SIZE, getDrawnNavigationBorder, PlainNavigationButtonModifier, shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import { NavIcon } from '../components/NavIcon'
import { NavigationBackIcon } from '../components/NavigationBackIcon'
import { TitleActionNavButton } from '../components/TitleActionNavButton'
import { NavIconKey, resolveNavIconKeyByTabIndex } from '../config/NavIconConfig'
import { preloadConversationIcons } from '../utils/ConversationIconPreloadCache'
import { preloadKnowledgeIcons } from '../utils/KnowledgeIconPreloadCache'
import { IndexEmptyStateCard } from '../components/index/IndexEmptyStateCard'
import { IndexSettingsPanel } from '../components/index/IndexSettingsPanel'
import { IndexSettingsSheetContent } from '../components/index/IndexSettingsSheetContent'
import { IndexSessionListSection } from '../components/index/IndexSessionListSection'
import { ManuscriptPageTitle } from '../components/index/ManuscriptPageTitle'
import { ManuscriptTopArcButton } from '../components/index/ManuscriptTopArcButton'
import { ChatMultiSelectToolbar } from '../components/chat/ChatMultiSelectToolbar'
import { ChatFloatingImmersiveButton } from '../components/ChatFloatingImmersiveButton'
import { InteractiveMaterialButton } from '../components/InteractiveMaterialButton'
import {
  APP_MENU_BORDER_RADIUS,
  APP_MENU_ITEM_FONT,
  createMenuSymbolIcon,
  getStaticSheetMaterial,
  getAppMenuOptions,
  shouldUseWrappedMaterial
} from '../utils/WrappedMaterialSupport'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { ImmersiveTaskAlertBanner } from '../components/ImmersiveTaskAlertBanner'
import { PyodideWebHost } from '../components/PyodideWebHost'
import { BuiltinBrowserHost } from '../components/BuiltinBrowserHost'
import { ChatWindowOverlay, ChatWindowOverlays } from '../components/chat/ChatWindowOverlay'
import { BuiltinBrowserManagerState, getBuiltinBrowserManager } from '../services/BuiltinBrowserManager'
import { BuiltinBrowserService } from '../services/BuiltinBrowserService'
import { KnowledgeBasePanel } from '../components/KnowledgeBasePanel'
import { KnowledgeEmbeddingSelectSheetContent } from '../components/KnowledgeEmbeddingSelectSheetContent'
import { ModelSelectorContent } from '../components/ModelSelector'
import {
  AssistantAvatarView,
  buildAssistantModelAvatarValue,
  isImageAssistantAvatar,
  isModelAssistantAvatar,
  normalizeAssistantAvatarValue,
  refreshAssistantAvatarCache
} from '../components/AssistantAvatar'
import { AssistantAvatarEditorSheet } from '../components/AssistantAvatarEditorSheet'
import { ConversationIconPickerSheet } from '../components/ConversationIconPickerSheet'
import { SettingsSheetType, SessionFilterType, SessionGroupData } from './index/IndexPageTypes'
import { getFilteredSessionsForIndex, buildSessionGroupsForIndex, getSessionGroupTitle } from './index/IndexSessionGroupHelper'
import {
  getFabOffsetXForIndex,
  getFabOffsetYForIndex,
  INDEX_NEW_CHAT_FAB_BOTTOM_SPACING,
  INDEX_NEW_CHAT_FAB_STACK_HEIGHT,
  INDEX_NEW_CHAT_FAB_SIZE,
  isHandAdaptiveActiveForIndex,
  shouldPlaceFabOnLeftForIndex,
  shouldPlaceCompactPlusOnLeftForIndex
} from './index/IndexHandAdaptiveHelper'
import { HandAdaptiveFollowTarget, normalizeHandAdaptiveFollowTarget } from '../config/HandAdaptiveSettings'
import {
  INDEX_TAB_ASSISTANTS,
  INDEX_TAB_CHAT,
  INDEX_TAB_KNOWLEDGE,
  INDEX_TAB_SETTINGS,
  shouldHideCompactTabsBarForIndex,
  shouldHideCompactTabsHostForIndex
} from './index/IndexTabsVisibilityHelper'
import {
  CLOSE_WORKSPACE_SPLIT_PANE,
  INDEX_NAVIGATION_TABS,
  IndexNavigationTab,
  OPEN_TAB_FROM_CHAT_SIDEBAR,
  OPEN_WORKSPACE_SPLIT_PANE,
  TOGGLE_EXPANDED_SIDEBAR,
  WINDOW_BECAME_ACTIVE_EVENT,
  WorkspaceSplitPaneRequest
} from './index/IndexNavigationTabs'
import { ExpandedHomeSidebar } from '../components/index/ExpandedHomeSidebar'
import { ExpandedPaneSplitter } from '../components/index/ExpandedPaneSplitter'
import { ExpandedCollapsedSidebarRail } from '../components/index/ExpandedCollapsedSidebarRail'
import { PythonWorkspacePageContent } from './PythonWorkspacePage'
import {
  getSettingsSheetTitleText
} from './index/IndexSettingsTextHelper'
import { ChatPageRouteParams } from './chat/ChatPageRouteTypes'
import { getSessionsForAssistant } from '../utils/ChatSessionDisplayHelper'
import {
  IndexSettingsSheetActionCallbacks
} from './index/IndexSettingsSheetCoordinator'
import {
  buildHdsTopNavigationTitleBarOptions,
  getHdsTopNavigationBlurEffectiveEndOffset,
  getHdsTopNavigationContentTopPadding,
  getHdsTopNavigationMaskExtraHeight,
  HdsTopNavigationBlurOptions,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'
import {
  normalizeSystemPromptTemplate,
  getDefaultSystemPromptTemplate
} from '../utils/SystemPromptTemplateUtils'
import { SettingsPagePresentationMode } from '../config/SettingsDetailPresentation'
import {
  bumpConversationIconPlayEpoch,
  bumpKnowledgeIconPlayEpoch,
  bumpNavIconPlayEpoch,
  bumpSettingsIconPlayEpoch,
  closeSettingsIconMountWindow,
  getAppUiState,
  observeAppUiState,
  setAppUiStateValue
} from '../state/AppUiState'
import { tryHandleProviderDetailInternalBack } from '../components/ProviderDetailSheet'
import { tryHandleModelManageInternalBack } from './ModelManagePage'
import { TRANSPARENT_BG_COLOR } from '../utils/IconGeneratorUtils'
import { DEFAULT_PRIMARY_COLOR } from '../config/ThemeDefaults'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import {
  buildKnowledgeEmbeddingEndpointFingerprint,
  getKnowledgeEmbeddingService,
  KnowledgeEmbeddingBackend,
  KnowledgeEmbeddingSelection
} from '../services/KnowledgeEmbeddingService'
import { KnowledgeEmbeddingMigrationResult } from '../services/KnowledgeDocumentService'
import {
  buildKnowledgeRerankEndpointFingerprint,
  getKnowledgeRerankService,
  KnowledgeRerankSelection
} from '../services/KnowledgeRerankService'
import { KnowledgeRerankSelectSheetContent } from '../components/KnowledgeRerankSelectSheetContent'
import { HDS_SHEET_CONTENT_TOP_PADDING, HdsSheetContainer } from '../components/HdsSheetContainer'
import { PromptTemplateEditor, SYSTEM_PROMPT_VARIABLES } from '../components/settings/PromptTemplateEditor'
import { SystemPromptActions } from '../components/settings/PromptEditorButton'
import {
  MANUSCRIPT_BODY_FONT,
  MANUSCRIPT_HEADING_FONT,
  toRomanNumeral
} from '../utils/ManuscriptVisualUtils'

type SessionListLoadState = 'unloaded' | 'loading' | 'ready'

interface AssistantSwipeRowBounds {
  windowY: number
  height: number
}

@Entry
@ComponentV2
struct Index {
  @Provider('chatWindowOverlays') private chatOverlays: ChatWindowOverlays = new ChatWindowOverlays()
  @Local browserManagerState: BuiltinBrowserManagerState = getBuiltinBrowserManager().state
  @Local private expandedWorkspacePaneOpen: boolean = false
  @Local private expandedBrowserPaneOpen: boolean = false
  @Local private expandedRootWidthVp: number = 0
  @Local private expandedWorkspaceSessionId: string = ''
  @Local private expandedWorkspaceSessionTitle: string = ''
  @Local private expandedWorkspaceInitialPath: string = ''
  @Local private expandedWorkspaceInitialView: string = ''
  @Local private expandedWorkspaceRequestTick: number = 0
  @Local private customExpandedSidebarWidthVp: number = 0
  @Local private customExpandedRightPaneWidthVp: number = 0
  @Local private customExpandedSplitListWidthVp: number = 0
  private sidebarDragStartWidthVp: number = 0
  private sidebarDragRightPaneWidthVp: number = 0
  private rightPaneDragStartWidthVp: number = 0
  private rightPaneDragSidebarWidthVp: number = 0
  private splitListDragStartWidthVp: number = 0
  private static readonly COMPACT_TABS_BAR_HEIGHT: number = 56
  private static readonly ASSISTANT_SWIPE_ACTION_WIDTH: number = 76
  private static readonly ASSISTANT_SWIPE_ACTION_GAP: number = 10
  private static readonly TAB_TITLE_BAR_HEIGHT: number = 56
  private static readonly TAB_TITLE_FONT_SIZE: number = 22
  private static readonly TAB_TITLE_VERTICAL_OFFSET: number = -2
  private static readonly TAB_CONTENT_HORIZONTAL_PADDING: number = 16
  private static readonly TAB_TITLE_BAR_HORIZONTAL_PADDING: number = 16
  private static readonly TAB_TITLE_CONTENT_HORIZONTAL_PADDING: number = 8
  private static readonly COMPACT_TABS_FLOATING_SIDE_MARGIN: number = 16
  private static readonly COMPACT_TABS_FLOATING_TAB_OUTER_MARGIN: number = Index.COMPACT_TABS_FLOATING_SIDE_MARGIN
  private static readonly COMPACT_TABS_WITH_ACTION_SMALL_WIDTH: number = 284
  private static readonly COMPACT_TABS_WITH_ACTION_MEDIUM_WIDTH: number = 316
  private static readonly COMPACT_TABS_WITH_ACTION_LARGE_WIDTH: number = 348
  private static readonly COMPACT_MINI_BAR_WIDTH: number = 56
  private static readonly COMPACT_ACTION_GAP: number = 8
  private static readonly COMPACT_DRAWN_TAB_PADDING: number = 12
  private static readonly EXPANDED_NAVIGATION_RAIL_WIDTH: number = 72
  private static readonly EXPANDED_FLOATING_NAVIGATION_RADIUS: number = 28
  private static readonly EXPANDED_COLLAPSED_SIDEBAR_GUARD_WIDTH: number = 60
  private static readonly TAB_ASSISTANTS: number = INDEX_TAB_ASSISTANTS
  private static readonly TAB_CHAT: number = INDEX_TAB_CHAT
  private static readonly TAB_KNOWLEDGE: number = INDEX_TAB_KNOWLEDGE
  private static readonly TAB_SETTINGS: number = INDEX_TAB_SETTINGS
  @Local currentTabIndex: number = Index.TAB_CHAT
  @Local taskAlertVisible: boolean = false
  @Local taskAlertMessage: string = ''
  @Local taskAlertFailed: boolean = false
  private taskAlertSessionId: string = ''
  private taskAlertTimerId: number = -1
  @Local knowledgeUploadRequestTick: number = 0
  @Local knowledgeEmailImportRequestTick: number = 0
  @Local knowledgeRefreshRequestTick: number = 0
  @Local showKnowledgeImportMenu: boolean = false
  @Local showKnowledgeTitleOverflowMenu: boolean = false
  @Local private knowledgeUpdateIconX: number = -1
  @Local private knowledgeUsageIconX: number = -1
  @Local private knowledgeActionCenterY: number = -1
  @Local private balanceIconPlayTick: number = 0
  @Local private archiveIconPlayTick: number = 0
  @Local private searchIconPlayTick: number = 0
  @Local private embeddingIconPlayTick: number = 0
  @Local private rerankIconPlayTick: number = 0
  @Local private knowledgeRefreshIconPlayTick: number = 0
  @Local private knowledgeInfoIconPlayTick: number = 0
  @Local private addIconPlayTick: number = 0
  @Local showKnowledgeEmbeddingSheet: boolean = false
  @Local knowledgeEmbeddingProviders: ModelProvider[] = []
  @Local knowledgeEmbeddingSelection: KnowledgeEmbeddingSelection =
    KnowledgeEmbeddingSelection.createLocal()
  @Local knowledgeEmbeddingLoading: boolean = false
  @Local knowledgeEmbeddingApplying: boolean = false
  @Local showKnowledgeRerankSheet: boolean = false
  @Local knowledgeRerankProviders: ModelProvider[] = []
  @Local knowledgeRerankSelection: KnowledgeRerankSelection =
    KnowledgeRerankSelection.createDisabled()
  @Local knowledgeRerankLoading: boolean = false
  @Local knowledgeRerankApplying: boolean = false
  @Local sessions: ChatSession[] = []
  @Local private sessionListLoadState: SessionListLoadState = 'unloaded'
  @Local currentThemeMode: ThemeMode = ThemeMode.SYSTEM
  @Local currentLanguage: AppLanguage = AppLanguage.SYSTEM
  @Local notifyEnabled: boolean = true
  @Local notifyOnComplete: boolean = true
  @Local notifyOnFailed: boolean = true
  @Local handAdaptiveEnabled: boolean = false
  @Local handAdaptiveFollowTarget: HandAdaptiveFollowTarget = HandAdaptiveFollowTarget.PLUS
  @Local handAdaptiveUnsupported: boolean = false
  @Local compactBottomBarsWidthVp: number = 0
  @Local compactNavigationCollapsed: boolean = false
  @Local navigationTabBounceTriggers: number[] = [-1, -1, -1, -1]
  private readonly compactTabs: IndexNavigationTab[] = INDEX_NAVIGATION_TABS
  private get handAdaptiveSettingsChangedAt(): number {
    return getAppUiState().settingsHandAdaptiveChangedAt
  }
  @Local currentHoldingHand: motion.HoldingHandStatus = motion.HoldingHandStatus.UNKNOWN_STATUS
  @Local fabPressed: boolean = false
  @Local currentColorTheme: ColorTheme = ColorTheme.LAVENDER
  @Local showSettingsSheet: boolean = false
  @Local activeSettingsSheetType: SettingsSheetType = SettingsSheetType.NONE
  @Local showSystemPromptSheet: boolean = false
  @Local showWhatsNewSheet: boolean = false
  @Local showDittoOnboarding: boolean = false
  @Local showDittoDesk: boolean = false
  @Local showDittoEntryGuide: boolean = false
  @Local dittoFocusCardId: string = ''
  @Local private indexRootOriginX: number = 0
  @Local private indexRootOriginY: number = 0
  @Local private dittoEntryButtonX: number = 0
  @Local private dittoEntryButtonY: number = 0
  @Local private dittoEntryButtonWidth: number = 0
  @Local private dittoEntryButtonHeight: number = 0
  private dittoState: DittoState = getDittoState()
  private dittoSignalUnsubscribe: (() => void) | null = null
  private dittoGuideTimerId: number = -1
  @Local whatsNewVersionName: string = WHATS_NEW_TARGET_VERSION
  private whatsNewTimerId: number = -1
  private whatsNewWatchdogTimerId: number = -1
  private whatsNewRetryCount: number = 0
  private pendingWhatsNewPresentation: boolean = false
  private whatsNewAppearedOnScreen: boolean = false
  private whatsNewPersistedThisSession: boolean = false
  @Local showUserAgreementModal: boolean = false
  @Local showUserAgreementUpdateDialog: boolean = false
  @Local userAgreementModalMode: UserAgreementPresentationMode = UserAgreementPresentationMode.INITIAL_CONSENT
  @Local previousAcceptedAgreementVersion: string = ''
  private userAgreementUpdateExpandedToSheet: boolean = false
  private pendingUserAgreementMode: UserAgreementPresentationMode | null = null
  private userAgreementTimerId: number = -1
  private userAgreementWatchdogTimerId: number = -1
  private userAgreementRetryCount: number = 0
  private userAgreementAppearedOnScreen: boolean = false
  private pendingWhatsNewAfterAgreement: boolean = false
  private hostedPrivacyPollTimerId: number = -1
  private hostedPrivacyTransientRetryCount: number = 0
  private hostedPrivacyEventSubscriber: commonEventManager.CommonEventSubscriber | null = null
  @Local customSystemPrompt: string = ''
  @Local searchText: string = ''
  @Local isSearchExpanded: boolean = false
  @Local private chatHeaderContentWidth: number = 0
  @Local currentSessionFilter: SessionFilterType = SessionFilterType.ALL
  @Local assistants: Assistant[] = []
  @Local private assistantSwipeOverlayTarget: Assistant | null = null
  @Local private assistantSwipeOverlaySide: 'start' | 'end' = 'start'
  @Local private assistantSwipeOverlayTopY: number = 0
  @Local private assistantSwipeOverlayHeight: number = 76
  @Local private assistantSwipeOverlayTranslateX: number = 0
  @Local private assistantSwipeOverlayOpacity: number = 0
  @Local private assistantDeleteSwipeActiveId: string = ''
  @Local private assistantDeleteSwipePlayTick: number = 0
  private assistantEndSwipeOpenIds: Set<string> = new Set()
  private assistantHostWindowY: number = -1
  private assistantHostWidthVp: number = 0
  private assistantSwipeAnimTimerId: number = -1
  private assistantSwipeLastOffsetById: Map<string, number> = new Map()
  private assistantRowBoundsById: Map<string, AssistantSwipeRowBounds> = new Map()
  @Local currentAssistantName: string = '默认助手'
  @Local currentAssistantAvatarSymbol: string = 'AI'
  @Local currentAssistantColor: string = DEFAULT_PRIMARY_COLOR
  @Local assistantProviders: ModelProvider[] = []
  @Local currentAssistantId: string = DEFAULT_ASSISTANT_ID
  @Local showAssistantSwitchSheet: boolean = false
  @Local openingAssistantId: string = ''
  @Local showAssistantEditorSheet: boolean = false
  @Local showAssistantModelSheet: boolean = false
  @Local showAssistantAvatarEditorSheet: boolean = false
  @Local assistantAvatarRenderTick: number = 0
  @Local editingAssistantId: string = ''
  @Local editingAssistantCreatedAt: number = 0
  @Local editingAssistantSortOrder: number = 0
  @Local editingAssistantIsDefault: boolean = false
  @Local assistantFormName: string = ''
  @Local assistantFormGreetingName: string = ''
  @Local assistantFormAvatarSymbol: string = 'AI'
  @Local assistantFormColor: string = DEFAULT_PRIMARY_COLOR
  @Local assistantFormSystemPrompt: string = ''
  @Local assistantFormDefaultProviderId: string = ''
  @Local assistantFormDefaultModelId: string = ''
  @Local assistantFormDefaultModelName: string = ''
  @Local assistantFormTemperatureEnabled: boolean = false
  @Local assistantFormTemperature: number = 0.7
  @Local currentChatRouteName: string = ''
  @Local chatTabTopSessionId: string = ''
  private get activeChatSessionId(): string {
    return getAppUiState().activeChatSessionId
  }
  // 避让区域高度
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
  // 主题颜色
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }
  private get themeBackground(): string {
    return getAppUiState().themeBackground
  }
  private get pageBackgroundColor(): ResourceColor {
    return getAppPageBackgroundColor()
  }
  private get themeSurface(): string {
    return getAppUiState().themeSurface
  }
  private get themeDivider(): string {
    return getAppUiState().themeDivider
  }
  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }
  private get fabShadowColor(): string {
    return this.isDarkMode ? 'rgba(0, 0, 0, 0.24)' : 'rgba(15, 23, 42, 0.14)'
  }

  private getFabShadow(radius: number = 14): ShadowOptions {
    if (!shouldUseWrappedMaterial() || getCardMaterialPreset() === MaterialEffectPreset.WEAK) {
      return getBlurFloatingActionShadow()
    }
    return {
      radius: radius,
      color: this.fabShadowColor,
      offsetX: 0,
      offsetY: 8
    }
  }
  private get sessionListThemeRenderKey(): string {
    const uiState = getAppUiState()
    return `${this.currentColorTheme}_${uiState.isDarkMode ? '1' : '0'}`
  }
  @Local chatFontSize: number = 15
  @Local chatInputEnterKeySend: boolean = false
  @Local chatHideThinking: boolean = false
  @Local chatOrderedResponseHistory: boolean = false
  @Local chatPasteLongTextAsAttachment: boolean = true
  @Local chatInFlightSendAction: ChatInFlightSendAction = DEFAULT_CHAT_INFLIGHT_SEND_ACTION
  @Local chatAutoArchiveEnabled: boolean = DEFAULT_CHAT_AUTO_ARCHIVE_ENABLED
  @Local chatAutoArchiveDays: number = DEFAULT_CHAT_AUTO_ARCHIVE_DAYS
  @Local materialType: number = 100
  private get materialLevel(): number {
    return getAppUiState().materialLevel
  }
  @Local lightColorMode: string = 'default'
  // 监听从服务卡片打开新聊天的事件
  private get openNewChatTimestamp(): number {
    return getAppUiState().openNewChatTimestamp
  }
  private get openSessionPayload(): string {
    return getAppUiState().openSessionPayload
  }
  private get taskEventTick(): number {
    return getAppUiState().taskEventTick
  }
  @Computed
  get inAppTaskAlertPayload(): string {
    return getAppUiState().inAppTaskAlertPayload
  }

  @Monitor('inAppTaskAlertPayload')
  onInAppAlertPayloadMonitor(): void {
    const payload = this.inAppTaskAlertPayload
    if (payload === '') {
      return
    }
    this.handleInAppTaskAlertPayload(payload)
  }
  @Local private assistantSessionCount: number = 0
  @Local filteredSessionCount: number = 0
  @Local sessionListGroups: SessionGroupData[] = []
  @Local showConversationIconPickerSheet: boolean = false
  @Local iconPickerTargetSession: ChatSession | null = null
  @Local regeneratingSessionId: string = ''
  // 监听会话列表刷新信号（标题更新、创建、删除等）
  @Computed
  get sessionListRefreshAt(): number {
    return getAppUiState().sessionListRefreshAt
  }

  @Monitor('sessionListRefreshAt')
  onSessionListRefreshMonitor(): void {
    this.onSessionListRefresh()
  }

  @Computed
  get assistantAvatarRefreshAt(): number {
    return getAppUiState().assistantAvatarRefreshAt
  }

  @Monitor('assistantAvatarRefreshAt')
  onAssistantAvatarRefreshMonitor(): void {
    if (this.assistantAvatarRefreshAt > 0 && this.assistantAvatarRefreshAt !== this.handledAssistantAvatarRefreshAt) {
      this.handledAssistantAvatarRefreshAt = this.assistantAvatarRefreshAt
      this.bumpAssistantAvatarRenderTick()
      this.loadAssistants()
    }
  }
  @Monitor('isMultiSelectMode')
  onMultiSelectModeMonitor(): void {
    this.compactMultiSelectToolbarHeightVp = 0
  }
  // 多选模式状态
  @Local isMultiSelectMode: boolean = false
  @Local selectedSessionIds: Array<string> = []
  @Local compactMultiSelectToolbarHeightVp: number = 0
  // 分享预览弹窗状态
  @Local showSharePreview: boolean = false
  @Local shareMessages: ChatMessage[] = []
  @Local shareSessionTitle: string = ''
  @Local shareModelId: string = ''
  // 服务商余额查询弹窗状态
  @Local showBalanceSheet: boolean = false
  @Local balanceSheetState: BalanceSheetState = new BalanceSheetState()
  // Settings Sheet 关闭动画期间的状态机（避免“关闭回调晚到”误关新弹窗）
  private settingsSheetClosing: boolean = false
  private pendingSettingsSheetType: SettingsSheetType = SettingsSheetType.NONE
  private chatTabNavStack: NavPathStack = new NavPathStack()
  private initialChatOpened: boolean = false
  private settingsNavPathStack: NavPathStack = new NavPathStack()
  private static readonly CHAT_DETAIL_EMPTY_ROUTE: string = 'ChatDetailEmpty'
  private static readonly CHAT_PAGE_ROUTE: string = 'ChatPage'
  private static readonly MAP_ROUTE_PAGE_ROUTE: string = 'MapRoutePage'
  private static readonly PYTHON_WORKSPACE_PAGE_ROUTE: string = 'PythonWorkspacePage'
  private settingsReturnTabIndex: number = Index.TAB_SETTINGS
  @Local currentSettingsRouteName: string = ''
  // 返回键退出控制
  private lastBackPressTime: number = 0
  private chatViewModel: ChatViewModel = ServiceRegistry.chat()
  private settingsManager = ServiceRegistry.settings()
  private preferencesService = ServiceRegistry.preferences()
  private assistantService = ServiceRegistry.assistant()
  private providerViewModel = ServiceRegistry.provider()
  private providerBalanceService: ProviderBalanceService = getProviderBalanceService()
  private assistantListScroller: ListScroller = new ListScroller()
  private sessionListScroller: ListScroller = new ListScroller()
  private knowledgeScroller: ListScroller = new ListScroller()
  private settingsRootScroller: Scroller = new Scroller()
  private settingsCallback: SettingsChangeCallback | null = null
  private holdingHandSubscribed: boolean = false
  private handAdaptiveLoadSeq: number = 0
  private sessionLoadSeq: number = 0
  private assistantLoadSeq: number = 0
  private balanceQuerySeq: number = 0
  private assistantAvatarStateKey: string = ''
  private appUiStateDisposers: Array<() => void> = []
  private handledAssistantAvatarRefreshAt: number = 0
  private searchInputFocusId: string = 'index_session_search_input'
  private searchFocusTimer: number = -1
  private previousSearchKeyboardAvoidMode: KeyboardAvoidMode | undefined = undefined
  private searchKeyboardRestoreTimer: number = -1
  private holdingHandCallback: (status: motion.HoldingHandStatus) => void = (status: motion.HoldingHandStatus): void => {
    if (this.currentHoldingHand !== status) {
      this.getUIContext().animateTo({ duration: 420, curve: curves.springMotion(0.75, 0.86) }, () => {
        this.currentHoldingHand = status
      })
    }
  }

  private showIndexSnack(message: string | Resource, duration: number = 2000,
    tone: SnackBarTone = SnackBarTone.DEFAULT): void {
    const options: SnackBarDisplayOptions = new SnackBarDisplayOptions()
    options.message = message
    options.duration = duration
    options.tone = tone
    showSnackBar(this.getUIContext(), options)
  }

  onLayoutSizeClassChanged(): void {
    this.syncExpandedBrowserSidePaneWidth()
    if (this.currentTabIndex === Index.TAB_SETTINGS && this.settingsNavPathStack.size() > 0) {
      this.syncSettingsDetailPresentationMode()
    }
    if (this.isSettingsSplitMode()) {
      this.dismissSettingsSheetForNavigation()
      if (this.currentTabIndex === Index.TAB_SETTINGS) {
        this.ensureSettingsSplitLandingRoute()
      }
      return
    }
    this.syncChatDetailPlaceholder()
    this.refreshSessionListProjection()
  }

  private isExpandedLayout(): boolean {
    return isLandscapeExpandedLayout(this.layoutSizeClass, this.windowWidthVp, this.windowHeightVp)
  }

  // 仅平板/三折叠宽屏（>= 840vp 横屏）允许三栏；双折叠展开态（MEDIUM）最多同时显示左右两栏。
  private canShowThreePaneExpandedLayout(): boolean {
    return this.layoutSizeClass === LayoutSizeClass.EXPANDED && this.isLandscapeWindow()
  }

  onWindowMetricsChanged(): void {
    if (!this.isExpandedLayout() && this.expandedWorkspacePaneOpen) {
      this.expandedWorkspacePaneOpen = false
    }
    if (this.isExpandedLayout() && !this.canShowThreePaneExpandedLayout() &&
      !this.isExpandedSidebarCollapsed && this.hasExpandedRightPane()) {
      getAppUiState().expandedSidebarCollapsed = true
    }
    this.syncExpandedBrowserSidePaneWidth()
    if (this.currentTabIndex === Index.TAB_SETTINGS) {
      this.syncSettingsDetailPresentationMode()
      if (this.isSettingsSplitMode()) {
        this.dismissSettingsSheetForNavigation()
        this.ensureSettingsSplitLandingRoute()
      }
    }
    if (this.currentTabIndex === Index.TAB_CHAT) {
      this.syncChatDetailPlaceholder()
      this.refreshSessionListProjection()
    }
  }

  private isLandscapeWindow(): boolean {
    if (this.windowWidthVp <= 0 || this.windowHeightVp <= 0) {
      return false
    }
    return this.windowWidthVp > this.windowHeightVp
  }

  private getExpandedChatListWidth(): number {
    return getIndexChatListPaneWidth(this.windowWidthVp)
  }

  private getExpandedSettingsListWidth(): number {
    return this.getExpandedSplitListPaneWidth()
  }

  private get isExpandedSidebarCollapsed(): boolean {
    return getAppUiState().expandedSidebarCollapsed
  }

  private hasVisibleBuiltinBrowser(): boolean {
    const sessions = this.browserManagerState.sessions
    for (let i = 0; i < sessions.length; i++) {
      if (sessions[i].state.visible && sessions[i].state.sessionId !== '') {
        return true
      }
    }
    return false
  }

  private isExpandedBrowserPaneVisible(): boolean {
    return this.isExpandedLayout() && this.currentTabIndex === Index.TAB_CHAT && this.expandedBrowserPaneOpen
  }

  private isExpandedWorkspacePaneVisible(): boolean {
    return this.isExpandedLayout() && this.currentTabIndex === Index.TAB_CHAT &&
      this.expandedWorkspacePaneOpen && !this.expandedBrowserPaneOpen
  }

  private hasExpandedRightPane(): boolean {
    return this.isExpandedBrowserPaneVisible() || this.isExpandedWorkspacePaneVisible()
  }

  private getExpandedLayoutWidthVp(): number {
    return this.expandedRootWidthVp > 0 ? this.expandedRootWidthVp : this.windowWidthVp
  }

  private getExpandedVisibleSplitterCount(): number {
    return (this.isExpandedSidebarCollapsed ? 0 : 1) + (this.hasExpandedRightPane() ? 1 : 0)
  }

  private getExpandedSidebarPaneWidth(): number {
    if (this.isExpandedSidebarCollapsed) {
      return 0
    }
    return resolveExpandedPaneWidths(
      this.getExpandedLayoutWidthVp(),
      true,
      this.hasExpandedRightPane(),
      this.customExpandedSidebarWidthVp,
      this.customExpandedRightPaneWidthVp
    ).sidebarWidth
  }

  private getExpandedRightPaneWidthValue(): number {
    const effectiveWidth = Math.max(0, this.getExpandedLayoutWidthVp() - this.getExpandedCollapsedSidebarGuardWidth())
    return resolveExpandedPaneWidths(
      effectiveWidth,
      !this.isExpandedSidebarCollapsed,
      true,
      this.customExpandedSidebarWidthVp,
      this.customExpandedRightPaneWidthVp
    ).rightPaneWidth
  }

  private syncExpandedBrowserSidePaneWidth(): void {
    const nextWidth = this.isExpandedLayout() ? this.getExpandedRightPaneWidthValue() : 0
    if (getAppUiState().expandedBrowserSidePaneWidthVp !== nextWidth) {
      getAppUiState().expandedBrowserSidePaneWidthVp = nextWidth
    }
  }

  private async loadExpandedPaneWidths(): Promise<void> {
    const prefs = getPreferencesService()
    const savedSidebar = await prefs.getNumber(PreferenceKeys.EXPANDED_SIDEBAR_WIDTH_VP, 0)
    const savedRightPane = await prefs.getNumber(PreferenceKeys.EXPANDED_RIGHT_PANE_WIDTH_VP, 0)
    const savedSplitList = await prefs.getNumber(PreferenceKeys.EXPANDED_SPLIT_LIST_WIDTH_VP, 0)
    if (savedSidebar > 0) {
      this.customExpandedSidebarWidthVp = savedSidebar
    }
    if (savedRightPane > 0) {
      this.customExpandedRightPaneWidthVp = savedRightPane
    }
    if (savedSplitList > 0) {
      this.customExpandedSplitListWidthVp = savedSplitList
    }
    this.syncExpandedBrowserSidePaneWidth()
  }

  private persistExpandedSidebarWidth(widthVp: number): void {
    getPreferencesService().setNumber(PreferenceKeys.EXPANDED_SIDEBAR_WIDTH_VP, widthVp).catch((err: Error): void => {
      console.warn('Index', `Failed to save expanded sidebar width: ${err.message}`)
    })
  }

  private persistExpandedRightPaneWidth(widthVp: number): void {
    getPreferencesService().setNumber(PreferenceKeys.EXPANDED_RIGHT_PANE_WIDTH_VP, widthVp).catch((err: Error): void => {
      console.warn('Index', `Failed to save expanded right pane width: ${err.message}`)
    })
  }

  private persistExpandedSplitListWidth(widthVp: number): void {
    getPreferencesService().setNumber(PreferenceKeys.EXPANDED_SPLIT_LIST_WIDTH_VP, widthVp).catch((err: Error): void => {
      console.warn('Index', `Failed to save expanded split list width: ${err.message}`)
    })
  }

  private handleSplitListSplitterDragStart(): void {
    this.splitListDragStartWidthVp = this.getExpandedSplitListPaneWidth()
  }

  private handleSplitListSplitterDragDelta(deltaX: number): void {
    const nextWidth = clampExpandedSplitListWidth(
      this.getExpandedKnowledgeHostWidth(),
      this.splitListDragStartWidthVp + deltaX
    )
    if (this.customExpandedSplitListWidthVp !== nextWidth) {
      this.customExpandedSplitListWidthVp = nextWidth
      if (this.showKnowledgeTitleOverflowMenu && this.getKnowledgeTitleMenuMaxCount() >= 4) {
        this.showKnowledgeTitleOverflowMenu = false
      }
    }
  }

  private handleSplitListSplitterDragEnd(): void {
    if (this.customExpandedSplitListWidthVp > 0) {
      this.persistExpandedSplitListWidth(this.customExpandedSplitListWidthVp)
    }
  }

  private resetExpandedSplitListWidth(): void {
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => {
      this.customExpandedSplitListWidthVp = 0
    })
    this.persistExpandedSplitListWidth(0)
  }

  private handleSidebarSplitterDragStart(): void {
    this.sidebarDragStartWidthVp = this.getExpandedSidebarPaneWidth()
    this.sidebarDragRightPaneWidthVp = this.hasExpandedRightPane() ? this.getExpandedRightPaneWidthValue() : 0
  }

  private handleSidebarSplitterDragDelta(deltaX: number): void {
    const nextWidth = clampExpandedSidebarWidth(
      this.getExpandedLayoutWidthVp(),
      this.sidebarDragStartWidthVp + deltaX,
      this.sidebarDragRightPaneWidthVp,
      this.getExpandedVisibleSplitterCount()
    )
    if (this.customExpandedSidebarWidthVp !== nextWidth) {
      this.customExpandedSidebarWidthVp = nextWidth
      this.syncExpandedBrowserSidePaneWidth()
    }
  }

  private handleSidebarSplitterDragEnd(): void {
    if (this.customExpandedSidebarWidthVp > 0) {
      this.persistExpandedSidebarWidth(this.customExpandedSidebarWidthVp)
    }
  }

  private resetExpandedSidebarWidth(): void {
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => {
      this.customExpandedSidebarWidthVp = 0
      this.syncExpandedBrowserSidePaneWidth()
    })
    this.persistExpandedSidebarWidth(0)
  }

  private handleRightPaneSplitterDragStart(): void {
    this.rightPaneDragStartWidthVp = this.getExpandedRightPaneWidthValue()
    this.rightPaneDragSidebarWidthVp = this.getExpandedSidebarPaneWidth()
  }

  private handleRightPaneSplitterDragDelta(deltaX: number): void {
    const effectiveWidth = Math.max(0, this.getExpandedLayoutWidthVp() - this.getExpandedCollapsedSidebarGuardWidth())
    const nextWidth = clampExpandedRightPaneWidth(
      effectiveWidth,
      this.rightPaneDragStartWidthVp - deltaX,
      this.rightPaneDragSidebarWidthVp,
      this.getExpandedVisibleSplitterCount()
    )
    if (this.customExpandedRightPaneWidthVp !== nextWidth) {
      this.customExpandedRightPaneWidthVp = nextWidth
      this.syncExpandedBrowserSidePaneWidth()
    }
  }

  private handleRightPaneSplitterDragEnd(): void {
    if (this.customExpandedRightPaneWidthVp > 0) {
      this.persistExpandedRightPaneWidth(this.customExpandedRightPaneWidthVp)
    }
  }

  private resetExpandedRightPaneWidth(): void {
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => {
      this.customExpandedRightPaneWidthVp = 0
      this.syncExpandedBrowserSidePaneWidth()
    })
    this.persistExpandedRightPaneWidth(0)
  }

  private toggleExpandedSidebar(): void {
    if (this.assistantSwipeOverlayTarget !== null) {
      this.clearAssistantSwipeOverlay()
      this.assistantListScroller.closeAllSwipeActions()
    }
    const nextCollapsed = !getAppUiState().expandedSidebarCollapsed
    this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, (): void => {
      if (!nextCollapsed && !this.canShowThreePaneExpandedLayout() && this.hasExpandedRightPane()) {
        this.expandedWorkspacePaneOpen = false
        this.hideVisibleBuiltinBrowsers()
        this.expandedBrowserPaneOpen = false
      }
      getAppUiState().expandedSidebarCollapsed = nextCollapsed
      this.syncExpandedBrowserSidePaneWidth()
    })
    if (!nextCollapsed && getAppUiState().tabletSidebarShowConversationIcons) {
      bumpConversationIconPlayEpoch()
    }
    bumpNavIconPlayEpoch()
  }

  private closeExpandedWorkspacePane(): void {
    if (!this.expandedWorkspacePaneOpen) {
      return
    }
    this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, (): void => {
      this.expandedWorkspacePaneOpen = false
    })
  }

  private readonly handleToggleExpandedSidebar = (): void => {
    this.toggleExpandedSidebar()
  }

  private hideVisibleBuiltinBrowsers(): void {
    const sessions = this.browserManagerState.sessions
    for (let i = 0; i < sessions.length; i++) {
      if (sessions[i].state.visible) {
        sessions[i].hide()
      }
    }
  }

  private readonly handleBuiltinBrowserSidePaneVisibleChange = (visible: boolean): void => {
    if (visible) {
      if (!this.canShowThreePaneExpandedLayout() && !this.isExpandedSidebarCollapsed) {
        getAppUiState().expandedSidebarCollapsed = true
      }
      this.expandedWorkspacePaneOpen = false
      this.expandedBrowserPaneOpen = true
      this.syncExpandedBrowserSidePaneWidth()
    } else {
      this.expandedBrowserPaneOpen = this.hasVisibleBuiltinBrowser()
    }
  }

  private readonly handleOpenWorkspaceSplitPane = (request?: WorkspaceSplitPaneRequest): void => {
    if (!this.isExpandedLayout()) {
      return
    }
    this.hideVisibleBuiltinBrowsers()
    const nextSessionId = request?.sessionId ?? this.getActiveSessionIdForChatList()
    const nextSessionTitle = request?.sessionTitle ?? ''
    const nextInitialPath = request?.initialPath ?? ''
    const nextInitialView = request?.initialView ?? ''
    this.expandedWorkspaceSessionId = nextSessionId
    this.expandedWorkspaceSessionTitle = nextSessionTitle
    this.expandedWorkspaceInitialPath = nextInitialPath
    this.expandedWorkspaceInitialView = nextInitialView
    this.expandedWorkspaceRequestTick += 1
    this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, (): void => {
      if (!this.canShowThreePaneExpandedLayout() && !this.isExpandedSidebarCollapsed) {
        getAppUiState().expandedSidebarCollapsed = true
      }
      this.expandedBrowserPaneOpen = false
      this.expandedWorkspacePaneOpen = true
    })
  }

  private readonly handleCloseWorkspaceSplitPane = (): void => {
    this.closeExpandedWorkspacePane()
  }

  private getExpandedCollapsedSidebarGuardWidth(): number {
    return this.isExpandedSidebarCollapsed
      ? Index.EXPANDED_COLLAPSED_SIDEBAR_GUARD_WIDTH
      : 0
  }

  private getExpandedKnowledgeHostWidth(): number {
    const leftOccupiedWidth = this.isExpandedSidebarCollapsed
      ? this.getExpandedCollapsedSidebarGuardWidth()
      : this.getExpandedSidebarPaneWidth() + EXPANDED_PANE_SPLITTER_WIDTH_VP
    return Math.max(0, this.getExpandedLayoutWidthVp() - leftOccupiedWidth)
  }

  private getExpandedSplitListPaneWidth(): number {
    return resolveExpandedSplitListWidth(
      this.getExpandedKnowledgeHostWidth(),
      this.customExpandedSplitListWidthVp
    )
  }

  private getExpandedKnowledgeListPaneWidth(): number {
    return this.getExpandedSplitListPaneWidth()
  }

  private getExpandedKnowledgePreviewPaneWidth(): number {
    return Math.max(0, this.getExpandedKnowledgeHostWidth() - this.getExpandedKnowledgeListPaneWidth())
  }

  private isSettingsSplitMode(): boolean {
    return this.canShowThreePaneExpandedLayout()
  }

  private syncSettingsDetailPresentationMode(): void {
    setAppUiStateValue(
      AppStorageKeys.SETTINGS_DETAIL_PRESENTATION_MODE,
      this.isSettingsSplitMode() ? SettingsPagePresentationMode.DETAIL_PANE : SettingsPagePresentationMode.PAGE
    )
  }

  private dismissSettingsSheetForNavigation(): void {
    this.pendingSettingsSheetType = SettingsSheetType.NONE
    if (this.showSettingsSheet) {
      this.settingsSheetClosing = true
      this.showSettingsSheet = false
      return
    }
    if (!this.settingsSheetClosing) {
      this.activeSettingsSheetType = SettingsSheetType.NONE
    }
  }

  private openSettingsPanelEntry(routeName: SettingsRouteName, sheetType: SettingsSheetType): void {
    if (this.isSettingsSplitMode()) {
      this.openSettingsDestination(routeName)
      return
    }
    this.openSettingsSheet(sheetType)
  }

  private getDefaultSettingsSplitRoute(): SettingsRouteName {
    return SettingsRouteName.MODEL_MANAGE
  }

  private ensureSettingsSplitLandingRoute(): void {
    if (!this.isSettingsSplitMode()) {
      return
    }
    if (this.currentSettingsRouteName !== '' || this.settingsNavPathStack.size() > 0) {
      return
    }
    const routeName = this.getDefaultSettingsSplitRoute()
    this.currentSettingsRouteName = routeName
    this.syncSettingsDetailPresentationMode()
    this.settingsNavPathStack.pushPath({ name: routeName })
  }

  private switchToTab(
    index: number,
    shouldEnsureSettingsSplitLanding: boolean = true,
    replayListIcons: boolean = true
  ): void {
    if (index !== Index.TAB_CHAT && this.isExpandedLayout()) {
      this.expandedWorkspacePaneOpen = false
      this.expandedBrowserPaneOpen = false
      this.hideVisibleBuiltinBrowsers()
    }
    if (index !== Index.TAB_SETTINGS) {
      this.dismissSettingsSheetForNavigation()
    }
    if (index !== Index.TAB_ASSISTANTS) {
      this.clearAssistantSwipeOverlay()
      this.dismissDittoEntryGuide()
    }
    if (index !== Index.TAB_KNOWLEDGE) {
      this.showKnowledgeImportMenu = false
      this.showKnowledgeTitleOverflowMenu = false
    }
    this.currentTabIndex = index
    if (index === Index.TAB_CHAT) {
      this.loadSessions()
      this.syncChatDetailPlaceholder()
      if (replayListIcons && !this.isExpandedLayout() && !this.isChatDetailRouteActive()) {
        bumpConversationIconPlayEpoch()
        this.balanceIconPlayTick += 1
        this.archiveIconPlayTick += 1
        this.searchIconPlayTick += 1
      }
      return
    }
    if (index === Index.TAB_ASSISTANTS) {
      this.loadAssistants()
      this.loadSessions()
      return
    }
    if (index === Index.TAB_KNOWLEDGE) {
      if (replayListIcons) {
        bumpKnowledgeIconPlayEpoch()
        this.embeddingIconPlayTick += 1
        this.rerankIconPlayTick += 1
        this.knowledgeRefreshIconPlayTick += 1
        this.knowledgeInfoIconPlayTick += 1
      }
      return
    }
    if (index === Index.TAB_SETTINGS) {
      if (shouldEnsureSettingsSplitLanding) {
        setAppUiStateValue(
          AppStorageKeys.SETTINGS_DETAIL_PRESENTATION_MODE,
          this.isSettingsSplitMode() ? SettingsPagePresentationMode.DETAIL_PANE : SettingsPagePresentationMode.PAGE
        )
        this.ensureSettingsSplitLandingRoute()
      }
      if (replayListIcons) {
        bumpSettingsIconPlayEpoch()
      }
    }
  }

  private readonly openThemeDesignChat = (): void => {
    this.settingsReturnTabIndex = Index.TAB_SETTINGS
    this.clearSettingsDestination(false)
    this.openChatRoute({ initialDraft: createSkillDraft(THEME_DESIGN_SKILL, THEME_DESIGN_SKILL) })
  }

  private readonly openModelConfigChat = (): void => {
    this.settingsReturnTabIndex = Index.TAB_SETTINGS
    this.clearSettingsDestination(false)
    this.openChatRoute({
      initialDraft: createSkillDraft(
        MODEL_CONFIG_SKILL,
        MODEL_CONFIG_SKILL,
        pickLocalizedText('你好👋，请帮我完善已配置的模型配置。',
          'Hi 👋, please help me complete the settings for my configured models.')
      )
    })
  }

  private readonly openTabFromChatSidebar = (index: number): void => {
    if (!this.compactTabs.some((tab: IndexNavigationTab): boolean => tab.index === index)) return
    this.chatTabNavStack.clear(false)
    this.currentChatRouteName = ''
    this.chatTabTopSessionId = ''
    this.activateNavigationTab(index)
  }

  private openChatRoute(params: ChatPageRouteParams): void {
    this.switchToTab(Index.TAB_CHAT, true, false)
    if (this.isSearchExpanded) {
      this.collapseSearchBeforeRouteChange((): void => {
        this.openChatRouteAfterSearchReset(params)
      })
      return
    }
    this.resetSearchBeforeRouteChange()
    this.openChatRouteAfterSearchReset(params)
  }

  private openChatRouteAfterSearchReset(params: ChatPageRouteParams, animated: boolean = true): void {
    this.currentChatRouteName = Index.CHAT_PAGE_ROUTE
    if (this.isExpandedLayout()) {
      const targetSessionId = params.sessionId ?? ''
      if (this.expandedWorkspacePaneOpen) {
        if (targetSessionId === '') {
          this.expandedWorkspacePaneOpen = false
        } else {
          this.expandedWorkspaceSessionId = targetSessionId
          this.expandedWorkspaceSessionTitle = params.sessionTitle ?? ''
          this.expandedWorkspaceInitialPath = ''
          this.expandedWorkspaceInitialView = ''
        }
      }
      if (this.chatTabNavStack.size() > 0) {
        this.chatTabNavStack.replacePath({ name: Index.CHAT_PAGE_ROUTE, param: params }, false)
        return
      }
      this.chatTabNavStack.pushPath({ name: Index.CHAT_PAGE_ROUTE, param: params }, false)
      return
    }
    if (this.isChatSplitLayout() && this.chatTabNavStack.size() > 0) {
      this.chatTabNavStack.replacePath({ name: Index.CHAT_PAGE_ROUTE, param: params }, animated)
      return
    }
    this.chatTabNavStack.pushPath({ name: Index.CHAT_PAGE_ROUTE, param: params }, animated)
  }

  private openInitialChat(): void {
    if (this.initialChatOpened) return
    this.initialChatOpened = true
    const payload = parseOpenSessionPayload(this.openSessionPayload)
    if (this.openSessionPayload !== '') setAppUiStateValue(AppStorageKeys.OPEN_SESSION_PAYLOAD, '')
    if (this.openNewChatTimestamp > 0) setAppUiStateValue(AppStorageKeys.OPEN_NEW_CHAT, 0)
    const params: ChatPageRouteParams = payload ? { sessionId: payload.sessionId } : {}
    this.openChatRouteAfterSearchReset(params, false)
  }

  private isChatSplitLayout(): boolean {
    return !this.isExpandedLayout() && this.layoutSizeClass !== LayoutSizeClass.COMPACT && this.isLandscapeWindow()
  }

  private getChatNavigationMode(): NavigationMode {
    return this.isChatSplitLayout() ? NavigationMode.Split : NavigationMode.Stack
  }

  private syncChatDetailPlaceholder(): void {
    if (this.currentTabIndex !== Index.TAB_CHAT) {
      return
    }
    const stackSize = this.chatTabNavStack.size()
    if (this.isExpandedLayout()) {
      if (stackSize === 0) {
        this.currentChatRouteName = Index.CHAT_PAGE_ROUTE
        this.chatTabNavStack.pushPath({ name: Index.CHAT_PAGE_ROUTE, param: {} as ChatPageRouteParams }, false)
      } else if (stackSize === 1 && this.isChatTabTopPlaceholder()) {
        this.currentChatRouteName = Index.CHAT_PAGE_ROUTE
        this.chatTabNavStack.replacePath({ name: Index.CHAT_PAGE_ROUTE, param: {} as ChatPageRouteParams }, false)
      }
      return
    }
    const wantsPlaceholder = this.isChatSplitLayout()
    if (wantsPlaceholder) {
      if (stackSize === 0) {
        this.currentChatRouteName = Index.CHAT_DETAIL_EMPTY_ROUTE
        this.chatTabNavStack.pushPath({ name: Index.CHAT_DETAIL_EMPTY_ROUTE })
      }
      return
    }
    if (stackSize === 0) {
      this.currentChatRouteName = ''
      return
    }
    if (stackSize === 1 && this.isChatTabTopPlaceholder()) {
      this.currentChatRouteName = ''
      this.chatTabNavStack.clear(false)
    }
  }

  private isChatTabTopPlaceholder(): boolean {
    const size = this.chatTabNavStack.size()
    if (size === 0) {
      return false
    }
    const names = this.chatTabNavStack.getAllPathName()
    return names[size - 1] === Index.CHAT_DETAIL_EMPTY_ROUTE
  }

  private isChatDetailRouteActive(): boolean {
    return this.currentChatRouteName === Index.CHAT_PAGE_ROUTE
  }

  private isChatFullScreenDestinationActive(): boolean {
    return this.currentChatRouteName === Index.CHAT_PAGE_ROUTE ||
      this.currentChatRouteName === Index.MAP_ROUTE_PAGE_ROUTE ||
      this.currentChatRouteName === Index.PYTHON_WORKSPACE_PAGE_ROUTE
  }

  private openSettingsDestination(routeName: SettingsRouteName, param: Object | null = null): void {
    this.settingsReturnTabIndex = this.currentTabIndex !== Index.TAB_SETTINGS ? this.currentTabIndex : Index.TAB_SETTINGS
    this.switchToTab(Index.TAB_SETTINGS, false)
    this.dismissSettingsSheetForNavigation()
    this.currentSettingsRouteName = routeName
    this.syncSettingsDetailPresentationMode()
    if (this.isSettingsSplitMode() && this.settingsNavPathStack.size() > 0) {
      if (param !== null) {
        this.settingsNavPathStack.replacePath({ name: routeName, param: param })
      } else {
        this.settingsNavPathStack.replacePath({ name: routeName })
      }
      return
    }
    if (param !== null) {
      this.settingsNavPathStack.pushPath({ name: routeName, param: param })
    } else {
      this.settingsNavPathStack.pushPath({ name: routeName })
    }
  }

  private clearSettingsDestination(animated: boolean = false): void {
    if (this.settingsNavPathStack.size() > 0) {
      this.settingsNavPathStack.clear(animated)
    }
    this.currentSettingsRouteName = ''
    setAppUiStateValue(AppStorageKeys.SETTINGS_DETAIL_PRESENTATION_MODE, SettingsPagePresentationMode.PAGE)
  }

  onOpenNewChat(): void {
    if (this.openNewChatTimestamp > 0) {
      setAppUiStateValue(AppStorageKeys.OPEN_NEW_CHAT, 0)
      this.openChatRoute({} as ChatPageRouteParams)
    }
  }

  onOpenSessionPayloadChanged(): void {
    this.handleOpenSessionPayload(this.openSessionPayload)
  }

  onTaskEventTickChanged(): void {
    if (this.taskEventTick > 0) {
      this.loadSessions()
    }
  }

  onSessionListRefresh(): void {
    if (this.sessionListRefreshAt > 0) {
      this.loadAssistants()
      this.loadSessions()
    }
  }

  onHandAdaptiveSettingsTickChanged(): void {
    if (this.handAdaptiveSettingsChangedAt > 0) {
      this.loadHandAdaptiveSettings()
    }
  }

  private registerAppUiStateObservers(): void {
    if (this.appUiStateDisposers.length > 0) {
      return
    }
    this.appUiStateDisposers = [
      observeAppUiState(AppStorageKeys.LAYOUT_SIZE_CLASS, (): void => this.onLayoutSizeClassChanged()),
      observeAppUiState([AppStorageKeys.WINDOW_WIDTH_VP, AppStorageKeys.WINDOW_HEIGHT_VP],
        (): void => this.onWindowMetricsChanged()),
      observeAppUiState(AppStorageKeys.OPEN_NEW_CHAT, (): void => this.onOpenNewChat()),
      observeAppUiState(AppStorageKeys.OPEN_SESSION_PAYLOAD, (): void => this.onOpenSessionPayloadChanged()),
      observeAppUiState(AppStorageKeys.ASSISTANT_AVATAR_REFRESH_AT,
        (): void => this.onAssistantAvatarRefreshMonitor()),
      observeAppUiState(AppStorageKeys.TASK_EVENT_TICK, (): void => this.onTaskEventTickChanged()),
      observeAppUiState(AppStorageKeys.SETTINGS_HAND_ADAPTIVE_CHANGED_AT,
        (): void => this.onHandAdaptiveSettingsTickChanged()),
      observeAppUiState([AppStorageKeys.IS_DARK_MODE, AppStorageKeys.THEME_PRIMARY], (): void => {
        const hostContext = this.getUIContext().getHostContext()
        preloadConversationIcons(hostContext, this.isDarkMode, this.themePrimary)
        preloadKnowledgeIcons(hostContext, this.isDarkMode)
      })
    ]
  }

  private unregisterAppUiStateObservers(): void {
    for (let i = 0; i < this.appUiStateDisposers.length; i++) {
      this.appUiStateDisposers[i]()
    }
    this.appUiStateDisposers = []
  }

  aboutToAppear(): void {
    const hostContext = this.getUIContext().getHostContext()
    preloadConversationIcons(hostContext, this.isDarkMode, this.themePrimary)
    preloadKnowledgeIcons(hostContext, this.isDarkMode)
    try {
      if (this.settingsManager.getChatSerifFontEnabled()) {
        detectAndRegisterChatSerifFonts(this.getUIContext())
      }
    } catch (error) {
      console.warn('Index', `Failed to register chat serif fonts: ${JSON.stringify(error)}`)
    }
    this.chatTabNavStack.setInterception({
      didShow: (from: NavDestinationContext | "navBar", to: NavDestinationContext | "navBar",
        operation: NavigationOperation, isAnimated: boolean): void => {
        const size = this.chatTabNavStack.size()
        if (to === 'navBar' && size > 0 && this.sessionListLoadState === 'unloaded' && !this.isChatSplitLayout()) return
        if (to === 'navBar' || size <= 0) {
          this.currentChatRouteName = ''
          this.chatTabTopSessionId = ''
          this.refreshSessionListProjection()
          this.loadSessions()
          bumpConversationIconPlayEpoch()
          bumpNavIconPlayEpoch()
          this.processInAppTaskAlertPayload(this.inAppTaskAlertPayload)
          return
        }
        const names = this.chatTabNavStack.getAllPathName()
        const topName = names[size - 1]
        this.currentChatRouteName = topName
        if (topName === Index.CHAT_PAGE_ROUTE) {
          const topParam = this.chatTabNavStack.getParamByIndex(size - 1) as ChatPageRouteParams | undefined
          this.chatTabTopSessionId = topParam?.sessionId ?? ''
          if (this.sessionListLoadState === 'unloaded') this.loadSessions(true)
        } else {
          this.chatTabTopSessionId = ''
        }
        this.refreshSessionListProjection()
        this.processInAppTaskAlertPayload(this.inAppTaskAlertPayload)
      }
    })
    this.settingsNavPathStack.setInterception({
      didShow: (from: NavDestinationContext | "navBar", to: NavDestinationContext | "navBar",
        operation: NavigationOperation, isAnimated: boolean): void => {
        if (to === 'navBar' || this.settingsNavPathStack.size() <= 0) {
          this.currentSettingsRouteName = ''
          setAppUiStateValue(AppStorageKeys.SETTINGS_DETAIL_PRESENTATION_MODE, SettingsPagePresentationMode.PAGE)
          const returnTabIndex = this.settingsReturnTabIndex
          this.settingsReturnTabIndex = Index.TAB_SETTINGS
          if (returnTabIndex !== Index.TAB_SETTINGS) {
            this.switchToTab(returnTabIndex, false)
            bumpNavIconPlayEpoch()
          } else {
            bumpSettingsIconPlayEpoch()
            bumpNavIconPlayEpoch()
          }
        }
      }
    })

    this.getUIContext().getHostContext()?.eventHub.on(OPEN_TAB_FROM_CHAT_SIDEBAR, this.openTabFromChatSidebar)
    this.getUIContext().getHostContext()?.eventHub.on(TOGGLE_EXPANDED_SIDEBAR, this.handleToggleExpandedSidebar)
    this.getUIContext().getHostContext()?.eventHub.on(OPEN_WORKSPACE_SPLIT_PANE, this.handleOpenWorkspaceSplitPane)
    this.getUIContext().getHostContext()?.eventHub.on(CLOSE_WORKSPACE_SPLIT_PANE, this.handleCloseWorkspaceSplitPane)
    this.getUIContext().getHostContext()?.eventHub.on(OPEN_THEME_DESIGN_CHAT, this.openThemeDesignChat)
    this.getUIContext().getHostContext()?.eventHub.on(OPEN_MODEL_CONFIG_CHAT, this.openModelConfigChat)
    this.getUIContext().getHostContext()?.eventHub.on(WINDOW_BECAME_ACTIVE_EVENT, this.handleWindowBecameActive)
    this.openInitialChat()
    this.syncExpandedBrowserSidePaneWidth()
    this.registerAppUiStateObservers()
    this.loadAssistants()
    this.loadSessions()
    this.loadSettings()
    this.refreshKnowledgeEmbeddingSelection()
    this.refreshKnowledgeRerankSelection()
    this.registerSettingsCallback()
    this.handleInAppTaskAlertPayload(this.inAppTaskAlertPayload)
    this.checkAndPresentWhatsNewSheet()
    bumpNavIconPlayEpoch(true)
    this.initDitto()
  }

  private initDitto(): void {
    const service = getDittoService()
    const hostContext = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined
    service.setAbilityContext(hostContext)
    service.bindSignals()
    void service.ensureLoaded()
    this.dittoSignalUnsubscribe = addDittoSignalListener((signal: string): void => {
      if (signal === DITTO_SIGNAL_OPEN_DESK) {
        this.openDittoEntry()
      } else if (signal === DITTO_SIGNAL_GUIDE_ENTRY) {
        this.navigateToAssistantsAndGuideDitto()
      }
    })
    if (consumePendingDittoOpenDesk()) {
      setTimeout((): void => this.openDittoEntry(), 600)
    }
    // 冷启动后低优先级静默追赶到期的关照项（内部已节流）。
    service.scheduleCatchUp(DittoRunReason.OPEN, 2000)
  }

  private dismissDittoEntryGuide(): void {
    if (this.dittoGuideTimerId !== -1) {
      clearTimeout(this.dittoGuideTimerId)
      this.dittoGuideTimerId = -1
    }
    if (this.showDittoEntryGuide) {
      this.showDittoEntryGuide = false
    }
  }

  private navigateToAssistantsAndGuideDitto(): void {
    this.dismissDittoEntryGuide()
    this.clearSettingsDestination(false)
    if (!this.isExpandedLayout() && this.chatTabNavStack.size() > 0) {
      this.chatTabNavStack.clear(false)
      this.currentChatRouteName = ''
      this.chatTabTopSessionId = ''
    }
    this.switchToTab(Index.TAB_ASSISTANTS)
    this.dittoGuideTimerId = setTimeout((): void => {
      this.dittoGuideTimerId = -1
      if (this.currentTabIndex === Index.TAB_ASSISTANTS && !this.showDittoDesk && !this.showDittoOnboarding) {
        this.showDittoEntryGuide = true
      }
    }, 280)
  }

  private openDittoEntry(): void {
    const focusCardId = consumePendingDittoFocusCardId()
    getDittoService().ensureLoaded().then((): void => {
      if (this.dittoState.settings.onboarded) {
        this.dittoFocusCardId = focusCardId
        this.showDittoOnboarding = false
        this.showDittoDesk = true
      } else {
        this.showDittoDesk = false
        this.showDittoOnboarding = true
      }
    })
  }

  onPageShow(): void {
    this.loadAssistants()
    this.loadSessions()
    if ((!this.isExpandedLayout() && this.currentTabIndex === Index.TAB_CHAT && !this.isChatDetailRouteActive()) ||
      (this.isExpandedLayout() && !this.isExpandedSidebarCollapsed && getAppUiState().tabletSidebarShowConversationIcons)) {
      bumpConversationIconPlayEpoch()
    }
    if (this.currentTabIndex === Index.TAB_KNOWLEDGE) {
      bumpKnowledgeIconPlayEpoch()
    }
    if (this.currentTabIndex === Index.TAB_SETTINGS) {
      bumpSettingsIconPlayEpoch()
    }
    bumpNavIconPlayEpoch()
    this.refreshSettingsState()
    this.loadHandAdaptiveSettings()
    this.refreshKnowledgeEmbeddingSelection()
    this.refreshKnowledgeRerankSelection()
    this.processInAppTaskAlertPayload(this.inAppTaskAlertPayload)
    this.resumePendingStartupSheets(280)
  }

  aboutToDisappear(): void {
    this.dismissDittoEntryGuide()
    this.stopWaitingForHostedPrivacyConsent()
    if (this.dittoSignalUnsubscribe !== null) {
      this.dittoSignalUnsubscribe()
      this.dittoSignalUnsubscribe = null
    }
    this.getUIContext().getHostContext()?.eventHub.off(OPEN_TAB_FROM_CHAT_SIDEBAR, this.openTabFromChatSidebar)
    this.getUIContext().getHostContext()?.eventHub.off(TOGGLE_EXPANDED_SIDEBAR, this.handleToggleExpandedSidebar)
    this.getUIContext().getHostContext()?.eventHub.off(OPEN_WORKSPACE_SPLIT_PANE, this.handleOpenWorkspaceSplitPane)
    this.getUIContext().getHostContext()?.eventHub.off(CLOSE_WORKSPACE_SPLIT_PANE, this.handleCloseWorkspaceSplitPane)
    this.getUIContext().getHostContext()?.eventHub.off(OPEN_THEME_DESIGN_CHAT, this.openThemeDesignChat)
    this.getUIContext().getHostContext()?.eventHub.off(OPEN_MODEL_CONFIG_CHAT, this.openModelConfigChat)
    this.getUIContext().getHostContext()?.eventHub.off(WINDOW_BECAME_ACTIVE_EVENT, this.handleWindowBecameActive)
    this.clearTaskAlertTimer()
    this.clearSearchFocusTimer()
    this.releaseSearchKeyboardAvoidNone(true)
    if (this.whatsNewTimerId !== -1) {
      clearTimeout(this.whatsNewTimerId)
      this.whatsNewTimerId = -1
    }
    if (this.whatsNewWatchdogTimerId !== -1) {
      clearTimeout(this.whatsNewWatchdogTimerId)
      this.whatsNewWatchdogTimerId = -1
    }
    if (this.userAgreementTimerId !== -1) {
      clearTimeout(this.userAgreementTimerId)
      this.userAgreementTimerId = -1
    }
    if (this.userAgreementWatchdogTimerId !== -1) {
      clearTimeout(this.userAgreementWatchdogTimerId)
      this.userAgreementWatchdogTimerId = -1
    }
    this.clearAssistantSwipeOverlay()
    this.taskAlertVisible = false
    this.unregisterAppUiStateObservers()
    this.unsubscribeHoldingHand()
    if (this.settingsCallback !== null) {
      this.settingsManager.unregisterCallback(this.settingsCallback)
      this.settingsCallback = null
    }
  }

  // 处理返回键/返回手势
  onBackPress(): boolean {
    if (this.showUserAgreementModal || this.showUserAgreementUpdateDialog) {
      return true
    }
    if (getBuiltinBrowserManager().dismissOnBack()) {
      return true
    }
    if (this.isExpandedWorkspacePaneVisible()) {
      this.closeExpandedWorkspacePane()
      return true
    }
    if (this.chatOverlays.page?.gallery) {
      if (this.chatOverlays.page.questions.length === 0) this.chatOverlays.page.onCloseGallery()
      return true
    }
    if (this.chatOverlays.page?.historyWheelVisible) {
      this.chatOverlays.page.onHistoryWheelClose()
      return true
    }
    if (this.taskAlertVisible) {
      this.dismissTaskAlert()
      return true
    }
    if (this.showDittoEntryGuide) {
      this.dismissDittoEntryGuide()
      return true
    }
    if (this.showDittoDesk) {
      this.showDittoDesk = false
      return true
    }
    if (this.showDittoOnboarding) {
      this.showDittoOnboarding = false
      return true
    }
    if (this.showWhatsNewSheet) {
      this.showWhatsNewSheet = false
      return true
    }
    // 如果分享预览弹窗打开，关闭弹窗
    if (this.showSharePreview) {
      this.showSharePreview = false
      return true
    }

    // 如果余额查询弹窗打开，关闭弹窗
    if (this.showBalanceSheet) {
      this.showBalanceSheet = false
      return true
    }

    if (this.showKnowledgeEmbeddingSheet) {
      if (!this.knowledgeEmbeddingApplying) {
        this.showKnowledgeEmbeddingSheet = false
      }
      return true
    }

    if (this.showKnowledgeRerankSheet) {
      if (!this.knowledgeRerankApplying) {
        this.showKnowledgeRerankSheet = false
      }
      return true
    }

    // 如果系统提示词弹窗打开，关闭弹窗
    if (this.showSystemPromptSheet) {
      this.showSystemPromptSheet = false
      return true
    }

    // 如果设置弹窗打开，关闭弹窗
    if (this.isAnySettingsSheetOpen()) {
      this.closeAllSettingsSheets()
      return true
    }

    if (this.currentTabIndex === Index.TAB_SETTINGS && this.settingsNavPathStack.size() > 0) {
      const topSettingsRouteName = this.getTopSettingsRouteName()
      if (topSettingsRouteName === 'ProviderDetailPage' && tryHandleProviderDetailInternalBack()) {
        return true
      }
      if (topSettingsRouteName === SettingsRouteName.MODEL_MANAGE &&
        tryHandleModelManageInternalBack()) {
        return true
      }
      if (this.isSettingsSplitMode()) {
        this.clearSettingsDestination(false)
      } else {
        this.settingsNavPathStack.pop()
      }
      return true
    }

    // 如果在多选模式，退出多选模式
    if (this.isMultiSelectMode) {
      this.handleExitMultiSelectMode()
      return true
    }

    // 如果搜索框展开，收起搜索框
    if (this.isSearchExpanded) {
      this.collapseSearch()
      return true
    }

    if (this.currentTabIndex === Index.TAB_CHAT && this.isChatSplitLayout() && this.isChatDetailRouteActive()) {
      this.currentChatRouteName = Index.CHAT_DETAIL_EMPTY_ROUTE
      this.chatTabNavStack.replacePath({ name: Index.CHAT_DETAIL_EMPTY_ROUTE })
      return true
    }

    if (dismissActiveSnackBarOnBack()) {
      return true
    }

    // 双击返回退出应用
    const currentTime = Date.now()
    if (currentTime - this.lastBackPressTime < 2000) {
      // 两次返回间隔小于 2 秒，退出应用
      return false
    } else {
      // 第一次返回，提示再按一次退出
      this.lastBackPressTime = currentTime
      this.showIndexSnack($r('app.string.back_press_exit_hint'), 2000)
      return true
    }
  }

  private getTopSettingsRouteName(): string {
    const routeNames = this.settingsNavPathStack.getAllPathName()
    if (routeNames.length <= 0) {
      return ''
    }
    return routeNames[routeNames.length - 1]
  }

  private registerSettingsCallback(): void {
    if (this.settingsCallback !== null) {
      return
    }

    this.settingsCallback = {
      onThemeModeChanged: (mode: ThemeMode, _colorMode: ConfigurationConstant.ColorMode): void => {
        this.currentThemeMode = mode
        this.syncSettingsSummaryToStorage()
      },
      onLanguageChanged: (language: AppLanguage): void => {
        this.currentLanguage = language
        this.syncSettingsSummaryToStorage()
      },
      onColorThemeChanged: (theme: ColorTheme, _colors: ThemeColorConfig): void => {
        this.currentColorTheme = theme
        this.syncSettingsSummaryToStorage()
      },
      onNotificationSettingsChanged: (enabled: boolean, notifyOnComplete: boolean, notifyOnFailed: boolean): void => {
        this.notifyEnabled = enabled
        this.notifyOnComplete = notifyOnComplete
        this.notifyOnFailed = notifyOnFailed
        this.syncSettingsSummaryToStorage()
      },
      onChatFontSizeChanged: (size: number): void => {
        this.chatFontSize = size
        this.syncSettingsSummaryToStorage()
      },
      onChatInputSettingsChanged: (enterKeySend: boolean): void => {
        this.chatInputEnterKeySend = enterKeySend
        this.syncSettingsSummaryToStorage()
      },
      onChatHideThinkingChanged: (hideThinking: boolean): void => {
        this.chatHideThinking = hideThinking
        this.syncSettingsSummaryToStorage()
      },
      onChatDisplaySettingsChanged: (orderedResponseHistory: boolean): void => {
        this.chatOrderedResponseHistory = orderedResponseHistory
        this.syncSettingsSummaryToStorage()
      },
      onChatPasteLongTextAsAttachmentChanged: (enabled: boolean): void => {
        this.chatPasteLongTextAsAttachment = enabled
        this.syncSettingsSummaryToStorage()
      },
      onChatInFlightSendActionChanged: (action: ChatInFlightSendAction): void => {
        this.chatInFlightSendAction = action
        this.syncSettingsSummaryToStorage()
      },
      onChatAutoArchiveChanged: (enabled: boolean, days: number): void => {
        this.chatAutoArchiveEnabled = enabled
        this.chatAutoArchiveDays = days
        this.syncSettingsSummaryToStorage()
        if (enabled) {
          void this.loadSessions()
        }
      },
      onMaterialSettingsChanged: (materialType: number, _materialLevel: number, lightColorMode: string): void => {
        this.materialType = materialType
        this.lightColorMode = lightColorMode
        this.syncSettingsSummaryToStorage()
      }
    }
    this.settingsManager.registerCallback(this.settingsCallback)
  }

  async loadSettings(): Promise<void> {
    // 等待 SettingsManager 初始化完成
    await this.settingsManager.waitForInitialization()
    this.currentThemeMode = this.settingsManager.getThemeMode()
    this.currentLanguage = this.settingsManager.getLanguage()
    this.currentColorTheme = this.settingsManager.getColorTheme()
    this.notifyEnabled = this.settingsManager.getNotificationEnabled()
    this.notifyOnComplete = this.settingsManager.getNotifyOnCompleteEnabled()
    this.notifyOnFailed = this.settingsManager.getNotifyOnFailedEnabled()
    this.chatFontSize = this.settingsManager.getChatFontSize()
    this.chatInputEnterKeySend = this.settingsManager.getChatInputEnterKeySend()
    this.chatHideThinking = this.settingsManager.getChatHideThinking()
    this.chatOrderedResponseHistory = this.settingsManager.getChatOrderedResponseHistory()
    this.chatPasteLongTextAsAttachment = this.settingsManager.getChatPasteLongTextAsAttachment()
    this.chatInFlightSendAction = this.settingsManager.getChatInFlightSendAction()
    this.chatAutoArchiveEnabled = this.settingsManager.getChatAutoArchiveEnabled()
    this.chatAutoArchiveDays = this.settingsManager.getChatAutoArchiveDays()
    this.materialType = this.settingsManager.getMaterialType()
    this.lightColorMode = this.settingsManager.getLightColorMode()
    await this.loadHandAdaptiveSettings()
    await this.loadExpandedPaneWidths()
    this.syncSettingsSummaryToStorage()
  }

  private patchAssistantInMemory(assistant: Assistant): void {
    const nextAssistants: Assistant[] = []
    let replaced = false
    const previousAvatarStateKey = this.assistantAvatarStateKey
    for (let i = 0; i < this.assistants.length; i++) {
      if (this.assistants[i].id === assistant.id) {
        nextAssistants.push(assistant)
        replaced = true
      } else {
        nextAssistants.push(this.assistants[i])
      }
    }
    if (!replaced) {
      nextAssistants.push(assistant)
    }
    this.assistants = nextAssistants
    if (assistant.id === this.currentAssistantId || this.currentAssistantId === '') {
      this.currentAssistantId = assistant.id !== '' ? assistant.id : DEFAULT_ASSISTANT_ID
      this.applyCurrentAssistantSnapshot(assistant)
    }
    this.assistantAvatarStateKey = this.buildAssistantAvatarStateKey(nextAssistants)
    if (this.assistantAvatarStateKey !== previousAvatarStateKey) {
      this.bumpAssistantAvatarRenderTick()
    }
    this.refreshSessionListProjection()
  }

  private mergeLoadedAssistants(loadedAssistants: Assistant[]): Assistant[] {
    return loadedAssistants
  }

  private applyCurrentAssistantSnapshot(assistant: Assistant | null): void {
    if (assistant === null) {
      this.currentAssistantName = '默认助手'
      this.currentAssistantAvatarSymbol = 'AI'
      this.currentAssistantColor = this.themePrimary
      return
    }
    this.currentAssistantName = assistant.name
    this.currentAssistantAvatarSymbol = this.normalizeAssistantAvatarSymbol(assistant.avatarSymbol)
    this.currentAssistantColor = assistant.color !== '' ? assistant.color : this.themePrimary
  }

  private buildAssistantAvatarStateKey(assistants: Assistant[]): string {
    const parts: string[] = []
    for (let i = 0; i < assistants.length; i++) {
      parts.push(`${assistants[i].id}:${assistants[i].avatarSymbol}:${assistants[i].color}`)
    }
    return parts.join('|')
  }

  private buildAssistantListStateKey(assistants: Assistant[]): string {
    const parts: string[] = []
    for (let i = 0; i < assistants.length; i++) {
      const assistant = assistants[i]
      parts.push(`${assistant.id}:${assistant.name}:${assistant.greetingName}:${assistant.avatarSymbol}:${assistant.color}:` +
        `${assistant.defaultProviderId}:${assistant.defaultModelId}:${assistant.defaultModelName}:` +
        `${assistant.systemPrompt}:${assistant.temperatureEnabled ? '1' : '0'}:${assistant.temperature}:` +
        `${assistant.isDefault ? '1' : '0'}:${assistant.sortOrder}`)
    }
    return parts.join('|')
  }

  private bumpAssistantAvatarRenderTick(): void {
    this.assistantAvatarRenderTick += 1
  }

  private async loadAssistants(): Promise<void> {
    const seq = this.assistantLoadSeq + 1
    this.assistantLoadSeq = seq
    try {
      const assistants = await this.assistantService.getAllAssistants()
      const current = await this.assistantService.getCurrentAssistant()
      if (seq !== this.assistantLoadSeq) {
        return
      }
      const nextAssistants = this.mergeLoadedAssistants(assistants)
      const nextAvatarStateKey = this.buildAssistantAvatarStateKey(nextAssistants)
      const avatarStateChanged = nextAvatarStateKey !== this.assistantAvatarStateKey
      if (this.buildAssistantListStateKey(nextAssistants) !== this.buildAssistantListStateKey(this.assistants)) {
        this.assistants = nextAssistants
      }
      this.assistantAvatarStateKey = nextAvatarStateKey
      if (avatarStateChanged) {
        this.bumpAssistantAvatarRenderTick()
      }
      this.currentAssistantId = current.id !== '' ? current.id : DEFAULT_ASSISTANT_ID
      const currentAssistant = this.findAssistantById(this.currentAssistantId)
      this.applyCurrentAssistantSnapshot(currentAssistant !== null ? currentAssistant : current)
      this.refreshSessionListProjection()
    } catch (error) {
      if (seq !== this.assistantLoadSeq) {
        return
      }
      console.error('Index', `Failed to load assistants: ${JSON.stringify(error)}`)
      this.currentAssistantId = DEFAULT_ASSISTANT_ID
      this.applyCurrentAssistantSnapshot(null)
      this.refreshSessionListProjection()
    }
  }

  private async loadAssistantProvidersIfNeeded(): Promise<void> {
    if (this.assistantProviders.length > 0) {
      return
    }
    try {
      this.assistantProviders = await this.providerViewModel.loadProviders()
    } catch (error) {
      console.error('Index', `Failed to load assistant providers: ${JSON.stringify(error)}`)
      this.assistantProviders = []
    }
  }

  private async switchAssistant(assistantId: string): Promise<void> {
    const previousAssistantId = this.currentAssistantId
    const assistant = await this.assistantService.setCurrentAssistantId(assistantId)
    this.currentAssistantId = assistant.id !== '' ? assistant.id : DEFAULT_ASSISTANT_ID
    this.patchAssistantInMemory(assistant)
    this.selectedSessionIds = []
    this.isMultiSelectMode = false
    if (this.isSearchExpanded) {
      this.searchText = ''
      this.isSearchExpanded = false
      this.clearSearchFocusTimer()
      this.clearSearchInputFocus()
      this.releaseSearchKeyboardAvoidNone(false)
    }
    if (previousAssistantId !== this.currentAssistantId && (this.isExpandedLayout() || this.isChatSplitLayout()) && this.isChatDetailRouteActive()) {
      if (this.isExpandedLayout()) {
        this.expandedWorkspacePaneOpen = false
        this.currentChatRouteName = Index.CHAT_PAGE_ROUTE
        this.chatTabNavStack.replacePath({ name: Index.CHAT_PAGE_ROUTE, param: {} as ChatPageRouteParams }, false)
      } else {
        this.currentChatRouteName = Index.CHAT_DETAIL_EMPTY_ROUTE
        this.chatTabNavStack.replacePath({ name: Index.CHAT_DETAIL_EMPTY_ROUTE })
      }
    }
    this.refreshSessionListProjection()
  }

  private refreshSettingsState(): void {
    this.currentThemeMode = this.settingsManager.getThemeMode()
    this.currentLanguage = this.settingsManager.getLanguage()
    this.currentColorTheme = this.settingsManager.getColorTheme()
    this.notifyEnabled = this.settingsManager.getNotificationEnabled()
    this.notifyOnComplete = this.settingsManager.getNotifyOnCompleteEnabled()
    this.notifyOnFailed = this.settingsManager.getNotifyOnFailedEnabled()
    this.chatFontSize = this.settingsManager.getChatFontSize()
    this.chatInputEnterKeySend = this.settingsManager.getChatInputEnterKeySend()
    this.chatHideThinking = this.settingsManager.getChatHideThinking()
    this.chatOrderedResponseHistory = this.settingsManager.getChatOrderedResponseHistory()
    this.chatPasteLongTextAsAttachment = this.settingsManager.getChatPasteLongTextAsAttachment()
    this.chatInFlightSendAction = this.settingsManager.getChatInFlightSendAction()
    this.chatAutoArchiveEnabled = this.settingsManager.getChatAutoArchiveEnabled()
    this.chatAutoArchiveDays = this.settingsManager.getChatAutoArchiveDays()
    this.materialType = this.settingsManager.getMaterialType()
    this.lightColorMode = this.settingsManager.getLightColorMode()
    this.syncSettingsSummaryToStorage()
  }

  private syncSettingsSummaryToStorage(): void {
    AppStorage.setOrCreate('setting_theme_mode', this.currentThemeMode)
    AppStorage.setOrCreate('setting_language', this.currentLanguage)
    setAppUiStateValue(AppStorageKeys.COLOR_THEME, this.currentColorTheme)
    AppStorage.setOrCreate('setting_notify_enabled', this.notifyEnabled)
    AppStorage.setOrCreate('setting_notify_on_complete', this.notifyOnComplete)
    AppStorage.setOrCreate('setting_notify_on_failed', this.notifyOnFailed)
    AppStorage.setOrCreate(AppStorageKeys.SETTING_HAND_ADAPTIVE_ENABLED, this.handAdaptiveEnabled)
    AppStorage.setOrCreate(AppStorageKeys.SETTING_HAND_ADAPTIVE_FOLLOW_TARGET, this.handAdaptiveFollowTarget)
    AppStorage.setOrCreate(AppStorageKeys.SETTING_HAND_ADAPTIVE_UNSUPPORTED, this.handAdaptiveUnsupported)
    setAppUiStateValue(AppStorageKeys.CHAT_FONT_SIZE, this.chatFontSize)
    setAppUiStateValue(AppStorageKeys.CHAT_INPUT_ENTER_KEY_SEND, this.chatInputEnterKeySend)
    setAppUiStateValue(AppStorageKeys.CHAT_HIDE_THINKING, this.chatHideThinking)
    setAppUiStateValue(AppStorageKeys.CHAT_ORDERED_RESPONSE_HISTORY, this.chatOrderedResponseHistory)
    setAppUiStateValue(AppStorageKeys.CHAT_PASTE_LONG_TEXT_AS_ATTACHMENT, this.chatPasteLongTextAsAttachment)
    setAppUiStateValue(AppStorageKeys.CHAT_INFLIGHT_SEND_ACTION, this.chatInFlightSendAction)
    setAppUiStateValue(AppStorageKeys.CHAT_AUTO_ARCHIVE_ENABLED, this.chatAutoArchiveEnabled)
    setAppUiStateValue(AppStorageKeys.CHAT_AUTO_ARCHIVE_DAYS, this.chatAutoArchiveDays)
    setAppUiStateValue(AppStorageKeys.MATERIAL_TYPE, this.materialType)
    setAppUiStateValue(AppStorageKeys.LIGHT_COLOR_MODE, this.lightColorMode)
  }

  private async loadHandAdaptiveSettings(): Promise<void> {
    const seq = this.handAdaptiveLoadSeq + 1
    this.handAdaptiveLoadSeq = seq
    const enabled = await this.preferencesService.getBoolean(PreferenceKeys.HAND_ADAPTIVE_ENABLED, false)
    const followTarget = await this.preferencesService.getString(PreferenceKeys.HAND_ADAPTIVE_FOLLOW_TARGET,
      HandAdaptiveFollowTarget.PLUS)
    if (seq !== this.handAdaptiveLoadSeq) {
      return
    }

    this.handAdaptiveEnabled = enabled
    this.handAdaptiveFollowTarget = normalizeHandAdaptiveFollowTarget(followTarget)
    if (!enabled) {
      this.handAdaptiveUnsupported = false
      this.currentHoldingHand = motion.HoldingHandStatus.UNKNOWN_STATUS
    }

    this.updateHoldingHandSubscription()
    this.syncSettingsSummaryToStorage()
  }

  private isHandAdaptiveActive(): boolean {
    return isHandAdaptiveActiveForIndex(this.handAdaptiveEnabled)
  }

  private updateHoldingHandSubscription(): void {
    if (!this.isHandAdaptiveActive()) {
      this.unsubscribeHoldingHand()
      return
    }
    this.subscribeHoldingHand()
  }

  private subscribeHoldingHand(): void {
    if (this.holdingHandSubscribed || this.handAdaptiveUnsupported) {
      return
    }
    try {
      motion.on('holdingHandChanged', this.holdingHandCallback)
      this.holdingHandSubscribed = true
      this.currentHoldingHand = motion.HoldingHandStatus.UNKNOWN_STATUS
    } catch (err) {
      const error = err as BusinessError
      if (error.code === 801) {
        this.handAdaptiveUnsupported = true
      }
      console.error('Index', `Failed to subscribe holdingHandChanged, code: ${error.code}`)
      this.holdingHandSubscribed = false
      this.currentHoldingHand = motion.HoldingHandStatus.UNKNOWN_STATUS
      this.syncSettingsSummaryToStorage()
    }
  }

  private unsubscribeHoldingHand(): void {
    if (!this.holdingHandSubscribed) {
      return
    }
    try {
      motion.off('holdingHandChanged', this.holdingHandCallback)
    } catch (err) {
      const error = err as BusinessError
      console.error('Index', `Failed to unsubscribe holdingHandChanged, code: ${error.code}`)
    }
    this.holdingHandSubscribed = false
    this.currentHoldingHand = motion.HoldingHandStatus.UNKNOWN_STATUS
  }

  private requestDetectGesturePermission(): Promise<boolean> {
    return new Promise<boolean>((resolve) => {
      const hostContext = this.getUIContext().getHostContext()
      if (hostContext === undefined) {
        resolve(false)
        return
      }
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager()
      const permissions: Permissions[] = ['ohos.permission.DETECT_GESTURE']
      atManager.requestPermissionsFromUser(
        hostContext as common.UIAbilityContext,
        permissions,
        (err: BusinessError, data: PermissionRequestResult): void => {
          if (err) {
            console.error('Index', `Failed to request DETECT_GESTURE permission: ${JSON.stringify(err)}`)
            resolve(false)
            return
          }
          resolve(data.authResults.length > 0 && data.authResults[0] === 0)
        }
      )
    })
  }

  private shouldPlaceFabOnLeft(): boolean {
    return shouldPlaceFabOnLeftForIndex(this.handAdaptiveEnabled, this.handAdaptiveFollowTarget, this.handAdaptiveUnsupported,
      this.currentHoldingHand)
  }

  private getFabOffsetX(): number {
    return getFabOffsetXForIndex(this.shouldPlaceFabOnLeft())
  }

  private getFabBaseBottomInset(): number {
    if (!this.isExpandedLayout()) {
      return this.getCompactTabsBottomInset()
    }
    return this.px2vp(this.bottomAvoidHeight)
  }

  private getChatListBottomSpacerHeight(): number {
    const cardBottomBreathingRoom = 12
    return this.getFabBaseBottomInset() + INDEX_NEW_CHAT_FAB_STACK_HEIGHT +
      INDEX_NEW_CHAT_FAB_BOTTOM_SPACING + cardBottomBreathingRoom
  }

  private getCompactMultiSelectToolbarBottomInsetVp(): number {
    return Math.max(this.px2vp(this.bottomAvoidHeight) + 10, 20)
  }

  private getSessionListBottomSpacerHeight(): number {
    if (!this.isMultiSelectMode) {
      return this.getChatListBottomSpacerHeight()
    }
    if (this.compactMultiSelectToolbarHeightVp > 0) {
      return this.compactMultiSelectToolbarHeightVp
    }
    return this.getCompactMultiSelectToolbarBottomInsetVp() + 118
  }

  private getFabOffsetY(): number {
    return getFabOffsetYForIndex(this.getFabBaseBottomInset())
  }

  private getCompactChatHeaderDefaultHeight(): number {
    return this.px2vp(this.topAvoidHeight) + Index.TAB_TITLE_BAR_HEIGHT
  }

  private getCompactChatHeaderOverlayHeight(): number {
    return this.getCompactChatHeaderDefaultHeight()
  }

  private getChatListTopSpacerHeight(): number {
    // 顶部模糊蒙版会向下渐变 maskExtraHeight，列表第一项需让出这一段，
    // 否则会落在模糊带上（卡片时间被模糊、筛选汇总行无法点击）。
    return this.getCompactChatHeaderOverlayHeight() + this.getCompactChatTitleBarMaskExtraHeight()
  }

  private getCompactSettingsHeaderDefaultHeight(): number {
    return this.px2vp(this.topAvoidHeight) + Index.TAB_TITLE_BAR_HEIGHT
  }

  private getCompactSettingsTitleBarMaskExtraHeight(): number {
    return getHdsTopNavigationMaskExtraHeight(this.windowWidthVp, this.windowHeightVp)
  }

  private getSettingsListTopSpacerHeight(): number {
    return this.getCompactSettingsHeaderDefaultHeight() + this.getCompactSettingsTitleBarMaskExtraHeight()
  }

  private readMeasuredAreaHeight(area: Area): number {
    const height = area.height
    if (typeof height !== 'number' || Number.isNaN(height)) {
      return 0
    }
    return height
  }

  private handleCompactMultiSelectToolbarAreaChange(area: Area): void {
    const nextHeight = this.readMeasuredAreaHeight(area)
    if (nextHeight <= 0 || Math.abs(nextHeight - this.compactMultiSelectToolbarHeightVp) < 0.5) {
      return
    }
    this.compactMultiSelectToolbarHeightVp = nextHeight
  }

  private async persistHandAdaptiveSettings(): Promise<void> {
    await this.preferencesService.setBoolean(PreferenceKeys.HAND_ADAPTIVE_ENABLED, this.handAdaptiveEnabled)
    await this.preferencesService.setString(PreferenceKeys.HAND_ADAPTIVE_FOLLOW_TARGET, this.handAdaptiveFollowTarget)
  }

  private async handleHandAdaptiveEnabledChanged(value: boolean): Promise<void> {
    this.handAdaptiveLoadSeq = this.handAdaptiveLoadSeq + 1
    if (value && !await this.requestDetectGesturePermission()) {
      this.handAdaptiveEnabled = false
      this.handAdaptiveUnsupported = true
      this.currentHoldingHand = motion.HoldingHandStatus.UNKNOWN_STATUS
      this.syncSettingsSummaryToStorage()
      await this.persistHandAdaptiveSettings()
      this.unsubscribeHoldingHand()
      return
    }
    this.handAdaptiveEnabled = value
    if (value) {
      this.handAdaptiveUnsupported = false
    } else {
      this.handAdaptiveUnsupported = false
      this.currentHoldingHand = motion.HoldingHandStatus.UNKNOWN_STATUS
    }
    this.syncSettingsSummaryToStorage()
    await this.persistHandAdaptiveSettings()
    this.updateHoldingHandSubscription()
  }

  private async handleHandAdaptiveFollowTargetChanged(value: HandAdaptiveFollowTarget): Promise<void> {
    if (this.handAdaptiveFollowTarget === value) {
      return
    }
    this.handAdaptiveLoadSeq = this.handAdaptiveLoadSeq + 1
    this.handAdaptiveFollowTarget = value
    this.syncSettingsSummaryToStorage()
    await this.persistHandAdaptiveSettings()
    this.updateHoldingHandSubscription()
  }

  private handleOpenSessionPayload(payloadText: string): void {
    if (payloadText === '') {
      return
    }
    const payload = parseOpenSessionPayload(payloadText)
    if (payload === null) {
      console.error('Index', 'Failed to parse openSession payload')
      return
    }
    this.openChatRoute({ sessionId: payload.sessionId } as ChatPageRouteParams)
    setAppUiStateValue(AppStorageKeys.OPEN_SESSION_PAYLOAD, '')
  }

  private handleInAppTaskAlertPayload(payloadText: string): void {
    if (payloadText === '') {
      return
    }
    if (!this.shouldHandleInAppTaskAlert()) {
      return
    }
    this.processInAppTaskAlertPayload(payloadText)
  }

  // 不含 shouldHandleInAppTaskAlert 守卫的处理逻辑，供 didShow 等确定可见的时机直接调用
  private processInAppTaskAlertPayload(payloadText: string): void {
    if (payloadText === '') {
      return
    }
    const payload = parseInAppTaskAlertPayload(payloadText)
    if (payload === null) {
      console.error('Index', 'Failed to parse in-app alert payload')
      return
    }
    this.showTaskAlert(
      payload.message,
      payload.status === ChatTaskStatus.FAILED,
      payload.sessionId
    )
    setAppUiStateValue(AppStorageKeys.IN_APP_TASK_ALERT_PAYLOAD, '')
  }

  private showTaskAlert(message: string, failed: boolean, sessionId: string): void {
    this.clearTaskAlertTimer()
    this.taskAlertMessage = message
    this.taskAlertFailed = failed
    this.taskAlertSessionId = sessionId
    if (!this.taskAlertVisible) {
      this.getUIContext().animateTo({ duration: 260, curve: Curve.EaseOut }, (): void => {
        this.taskAlertVisible = true
      })
    }
    this.taskAlertTimerId = setTimeout((): void => {
      this.taskAlertTimerId = -1
      this.dismissTaskAlert()
    }, 5000)
  }

  private clearTaskAlertTimer(): void {
    if (this.taskAlertTimerId < 0) {
      return
    }
    clearTimeout(this.taskAlertTimerId)
    this.taskAlertTimerId = -1
  }

  private dismissTaskAlert(): void {
    this.clearTaskAlertTimer()
    if (!this.taskAlertVisible) {
      return
    }
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseIn }, (): void => {
      this.taskAlertVisible = false
    })
  }

  private viewTaskAlertSession(): void {
    const sessionId = this.taskAlertSessionId
    this.dismissTaskAlert()
    if (sessionId !== '') {
      this.openChatRoute({ sessionId: sessionId } as ChatPageRouteParams)
    }
  }

  private shouldHandleInAppTaskAlert(): boolean {
    if (this.isChatDetailRouteActive()) {
      return false
    }
    return true
  }

  private openSettingsSheet(type: SettingsSheetType): void {
    if (type === SettingsSheetType.NONE) {
      return
    }
    // 关闭动画期间的点击：排队到 onDisappear 后再打开，避免 show 状态与可见状态不同步。
    if (this.settingsSheetClosing) {
      this.pendingSettingsSheetType = type
      return
    }
    // 弹窗已打开时，直接切换内容类型，避免“先关后开”造成的点击延迟/吞点击。
    if (this.showSettingsSheet) {
      this.activeSettingsSheetType = type
      return
    }

    this.activeSettingsSheetType = type
    this.showSettingsSheet = true
  }

  private closeAllSettingsSheets(): void {
    if (!this.showSettingsSheet) {
      return
    }
    // 仅当弹窗当前处于打开状态时进入 Closing，避免重复 close 干扰排队打开逻辑。
    this.settingsSheetClosing = true
    this.showSettingsSheet = false
  }

  private isAnySettingsSheetOpen(): boolean {
    return this.showSettingsSheet || this.settingsSheetClosing
  }

  private handleSettingsSheetWillDismiss(dismissAction: DismissSheetAction): void {
    if (dismissAction.reason === DismissReason.PRESS_BACK || dismissAction.reason === DismissReason.SLIDE_DOWN) {
      dismissAction.dismiss()
    }
  }

  private handleSettingsSheetWillSpringBackWhenDismiss(_springBackAction: SpringBackAction): void {
    // ArkUI defaults to a spring-back before dismiss once onWillDismiss is registered.
    // Keep drag-to-close single-phase for this compact settings sheet.
  }

  async loadSessions(afterFirstChatShown: boolean = false): Promise<void> {
    // 首个聊天页显示后备好返回列表。后续刷新避开聊天转场，由 didShow 触发。
    if (!afterFirstChatShown && !this.isExpandedLayout() && !this.isChatSplitLayout() && this.isChatDetailRouteActive()) {
      return
    }
    this.sessionLoadSeq = this.sessionLoadSeq + 1
    const loadSeq = this.sessionLoadSeq
    if (this.sessionListLoadState === 'unloaded') this.sessionListLoadState = 'loading'
    try {
      const activeSessionId = this.getActiveSessionIdForChatList()
      const excludedIds: string[] = activeSessionId !== '' ? [activeSessionId] : []
      await this.chatViewModel.applyAutoArchiveIfEnabled(excludedIds)
      const newSessions = await this.chatViewModel.getAllSessions()
      if (loadSeq !== this.sessionLoadSeq) {
        return
      }
      this.mergeSessions(newSessions)
    } catch (error) {
      console.error('Index', `Failed to load sessions: ${JSON.stringify(error)}`)
    } finally {
      if (loadSeq === this.sessionLoadSeq) {
        const wasReady = this.sessionListLoadState === 'ready'
        this.sessionListLoadState = 'ready'
        if (!wasReady &&
          ((!this.isExpandedLayout() && this.currentTabIndex === Index.TAB_CHAT && !this.isChatDetailRouteActive()) ||
            (this.isExpandedLayout() && !this.isExpandedSidebarCollapsed && getAppUiState().tabletSidebarShowConversationIcons))) {
          bumpConversationIconPlayEpoch(true)
        }
      }
    }
  }

  /**
   * 合并 sessions：
   * 1) id 集合相同：复用旧对象并按新顺序重建数组，保证排序变化可见；
   * 2) id 集合不同：全量替换。
   */
  private mergeSessions(newSessions: ChatSession[]): void {
    if (this.sessions.length === newSessions.length) {
      const oldMap: Map<string, ChatSession> = new Map()
      for (let i = 0; i < this.sessions.length; i++) {
        oldMap.set(this.sessions[i].id, this.sessions[i])
      }
      let allExist = true
      for (let i = 0; i < newSessions.length; i++) {
        if (!oldMap.has(newSessions[i].id)) {
          allExist = false
          break
        }
      }
      if (allExist) {
        const reorderedSessions: ChatSession[] = []
        for (let i = 0; i < newSessions.length; i++) {
          const fresh = newSessions[i]
          const existing = oldMap.get(fresh.id)
          if (existing !== undefined) {
            existing.title = fresh.title
            existing.iconCategory = fresh.iconCategory
            existing.updatedAt = fresh.updatedAt
            existing.lastMessagePreview = fresh.lastMessagePreview
            existing.messageCount = fresh.messageCount
            existing.draftText = fresh.draftText
            existing.draftAnnotations = [...fresh.draftAnnotations]
            existing.draftAttachments = [...fresh.draftAttachments]
            existing.isFavorite = fresh.isFavorite
            existing.modelId = fresh.modelId
            existing.providerId = fresh.providerId
            existing.reasoningLevel = fresh.reasoningLevel
            existing.assistantId = this.normalizeSessionAssistantId(fresh.assistantId)
            reorderedSessions.push(existing)
          }
        }
        this.sessions = reorderedSessions
        this.refreshSessionListProjection()
        return
      }
    }
    // id 列表不同（新增或删除了会话），全量替换
    this.sessions = newSessions
    this.refreshSessionListProjection()
  }

  private confirmDeleteSession(sessionId: string): void {
    const target = this.sessions.find((session: ChatSession): boolean => session.id === sessionId)
    const title = target?.title?.trim() ?? ''
    this.getUIContext().showAlertDialog({
      title: $r('app.string.delete_chat'),
      message: title !== '' ? $r('app.string.delete_named_chat_confirm', title) : $r('app.string.delete_session_confirm'),
      systemMaterial: createAppImmersiveMaterial(),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: $r('app.color.status_error'),
        action: async () => {
          await this.deleteSession(sessionId)
        }
      }
    })
  }

  async deleteSession(sessionId: string): Promise<void> {
    await this.chatViewModel.deleteSession(sessionId)
    this.sessions = this.sessions.filter((session: ChatSession): boolean => session.id !== sessionId)
    this.selectedSessionIds = this.selectedSessionIds.filter((selectedId: string): boolean => selectedId !== sessionId)
    if (this.expandedWorkspaceSessionId === sessionId) {
      this.expandedWorkspacePaneOpen = false
      this.expandedWorkspaceSessionId = ''
    }
    if (this.chatTabTopSessionId === sessionId) {
      if (this.isExpandedLayout()) {
        this.currentChatRouteName = Index.CHAT_PAGE_ROUTE
        this.chatTabNavStack.replacePath({ name: Index.CHAT_PAGE_ROUTE, param: {} as ChatPageRouteParams }, false)
      } else if (this.isChatSplitLayout()) {
        this.currentChatRouteName = Index.CHAT_DETAIL_EMPTY_ROUTE
        this.chatTabNavStack.replacePath({ name: Index.CHAT_DETAIL_EMPTY_ROUTE })
      } else {
        this.currentChatRouteName = ''
        this.chatTabNavStack.clear(false)
      }
    }
    if (this.activeChatSessionId === sessionId) {
      setAppUiStateValue(AppStorageKeys.ACTIVE_CHAT_SESSION_ID, '')
    }
    this.refreshSessionListProjection()
    this.showIndexSnack($r('app.string.conversation_deleted'), 2000, SnackBarTone.SUCCESS)
  }

  private refreshSessionListProjection(): void {
    const scopedSessions = getSessionsForAssistant(this.sessions, this.currentAssistantId)
    const filteredSessions = getFilteredSessionsForIndex(scopedSessions, this.searchText, this.currentSessionFilter)
    this.assistantSessionCount = scopedSessions.length
    this.filteredSessionCount = filteredSessions.length
    this.sessionListGroups = buildSessionGroupsForIndex(filteredSessions, this.sessionListGroups)
  }

  private getFilterCountText(): string {
    return this.filteredSessionCount.toString()
  }

  private shouldApplyCompactContentTopInset(): boolean {
    return false
  }

  private shouldApplyExpandedContentTopInset(): boolean {
    // Every expanded tab uses HDS Navigation, which owns the status-bar safe-area layout. Applying another
    // inset to the shared host starts the navigation below the status bar and clips its immersive blur mask.
    return false
  }

  private getActiveSessionIdForChatList(): string {
    if (!this.isExpandedLayout() && !this.isChatSplitLayout()) {
      return ''
    }
    if (this.activeChatSessionId !== '') {
      return this.activeChatSessionId
    }
    return this.chatTabTopSessionId
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      AppThemeBackgroundLayer()

      if (this.isExpandedLayout()) {
        this.ExpandedRoot()
      } else {
        this.CompactRoot()
      }

      if (this.taskAlertVisible) {
        ImmersiveTaskAlertBanner({
          message: this.taskAlertMessage,
          failed: this.taskAlertFailed,
          actionText: $r('app.string.task_alert_view'),
          bottomInset: this.px2vp(this.bottomAvoidHeight),
          accentColor: this.themePrimary,
          cardStrokeColor: this.themeDivider,
          darkMode: this.isDarkMode,
          onView: (): void => {
            this.viewTaskAlertSession()
          },
          onDismiss: (): void => {
            this.dismissTaskAlert()
          }
        })
      }

      // bindSheet 宿主：每个 bindSheet 必须挂在独立组件上，避免多 bindSheet 冲突
      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showSharePreview, this.SharePreviewBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          systemMaterial: createAppImmersiveMaterial({
            materialColor: Color.Transparent,
            applyShadow: true,
            interactive: false,
            lightEffect: { color: undefined }
          }),
          preferType: SheetType.BOTTOM,
          onDisappear: () => {
            this.showSharePreview = false
          }
        }, AdaptiveBindSheetSize.WIDE))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showBalanceSheet, this.BalanceSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.FIT_CONTENT,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          systemMaterial: createAppImmersiveMaterial(),
          preferType: SheetType.BOTTOM,
          onDisappear: () => {
            this.showBalanceSheet = false
          }
        }, AdaptiveBindSheetSize.COMPACT))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showKnowledgeEmbeddingSheet, this.KnowledgeEmbeddingSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial(),
          preferType: SheetType.BOTTOM,
          maskColor: '#66000000',
          onDisappear: () => {
            this.showKnowledgeEmbeddingSheet = false
          }
        }, AdaptiveBindSheetSize.STANDARD))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showKnowledgeRerankSheet, this.KnowledgeRerankSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial(),
          preferType: SheetType.BOTTOM,
          maskColor: '#66000000',
          onDisappear: () => {
            this.showKnowledgeRerankSheet = false
          }
        }, AdaptiveBindSheetSize.STANDARD))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showSettingsSheet, this.SettingsSheetBuilder(), withAdaptiveSheetOptions({
          height: this.getActiveSettingsSheetHeight(),
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          systemMaterial: createAppImmersiveMaterial(),
          preferType: SheetType.BOTTOM,
          maskColor: '#66000000',
          onWillDismiss: (dismissAction: DismissSheetAction) => {
            this.handleSettingsSheetWillDismiss(dismissAction)
          },
          onWillSpringBackWhenDismiss: (springBackAction: SpringBackAction) => {
            this.handleSettingsSheetWillSpringBackWhenDismiss(springBackAction)
          },
          onDisappear: () => {
            // Closing 结束：如果有排队的打开请求，直接重开并切换内容。
            this.settingsSheetClosing = false
            if (this.pendingSettingsSheetType !== SettingsSheetType.NONE) {
              const nextType = this.pendingSettingsSheetType
              this.pendingSettingsSheetType = SettingsSheetType.NONE
              this.activeSettingsSheetType = nextType
              this.showSettingsSheet = true
              return
            }
            this.activeSettingsSheetType = SettingsSheetType.NONE
          }
        }, AdaptiveBindSheetSize.STANDARD))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showSystemPromptSheet, this.SystemPromptSheetBuilder(), withAdaptiveSheetOptions({
          systemMaterial: createAppImmersiveMaterial(),
          height: SheetSize.LARGE,
          dragBar: true,
          showClose: false,
          backgroundColor: shouldUseWrappedMaterial() ? Color.Transparent : this.themeBackground,
          preferType: SheetType.BOTTOM,
          onDisappear: () => {
            this.showSystemPromptSheet = false
          }
        }, AdaptiveBindSheetSize.WIDE))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showAssistantSwitchSheet, this.AssistantSwitchSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.MEDIUM,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          systemMaterial: createAppImmersiveMaterial(),
          preferType: SheetType.BOTTOM,
          onDisappear: () => {
            this.showAssistantSwitchSheet = false
          }
        }, AdaptiveBindSheetSize.COMPACT))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showAssistantEditorSheet, this.AssistantEditorSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          systemMaterial: createAppImmersiveMaterial(),
          preferType: SheetType.BOTTOM,
          onDisappear: () => {
            this.showAssistantEditorSheet = false
            this.showAssistantModelSheet = false
            this.showAssistantAvatarEditorSheet = false
          }
        }, AdaptiveBindSheetSize.STANDARD))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showAssistantAvatarEditorSheet, this.AssistantAvatarEditorSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.FIT_CONTENT,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          systemMaterial: createAppImmersiveMaterial(),
          preferType: SheetType.BOTTOM,
          onDisappear: () => {
            this.showAssistantAvatarEditorSheet = false
          }
        }, AdaptiveBindSheetSize.COMPACT))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showAssistantModelSheet, this.AssistantModelSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial(),
          preferType: SheetType.BOTTOM
        }, AdaptiveBindSheetSize.STANDARD))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showConversationIconPickerSheet, this.ConversationIconPickerSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: getStaticSheetMaterial(),
          preferType: SheetType.BOTTOM,
          onDisappear: () => {
            this.showConversationIconPickerSheet = false
            this.iconPickerTargetSession = null
          }
        }, AdaptiveBindSheetSize.STANDARD))

      Column()
        .width(0)
        .height(0)
        .bindContentCover($$this.showDittoDesk, this.DittoDeskCoverBuilder(), {
          modalTransition: ModalTransition.DEFAULT,
          onDisappear: () => {
            this.showDittoDesk = false
          }
        })

      Column()
        .width(0)
        .height(0)
        .bindContentCover($$this.showDittoOnboarding, this.DittoOnboardingCoverBuilder(), {
          modalTransition: ModalTransition.DEFAULT,
          onDisappear: () => {
            this.showDittoOnboarding = false
          }
        })

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showWhatsNewSheet, this.WhatsNewSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.FIT_CONTENT,
          dragBar: true,
          showClose: false,
          mode: SheetMode.OVERLAY,
          backgroundColor: shouldUseWrappedMaterial() ? Color.Transparent : this.themeBackground,
          blurStyle: shouldUseWrappedMaterial() ? undefined : BlurStyle.Regular,
          systemMaterial: createAppImmersiveMaterial(),
          preferType: SheetType.BOTTOM,
          maskColor: '#66000000',
          onWillAppear: () => {
            this.markWhatsNewPresented()
          },
          onAppear: () => {
            this.markWhatsNewPresented()
          },
          onDisappear: () => {
            this.showWhatsNewSheet = false
            if (this.pendingWhatsNewPresentation && !this.whatsNewAppearedOnScreen) {
              this.scheduleWhatsNewPresentation(350)
            }
          }
        }, AdaptiveBindSheetSize.STANDARD))

      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showUserAgreementModal, this.UserAgreementSheetBuilder(), withAdaptiveSheetOptions({
          height: SheetSize.LARGE,
          detents: [SheetSize.LARGE],
          dragBar: false,
          showClose: false,
          mode: SheetMode.OVERLAY,
          backgroundColor: $r('sys.color.background_secondary'),
          preferType: SheetType.BOTTOM,
          maskColor: '#66000000',
          onWillAppear: (): void => {
            this.markUserAgreementPresented()
          },
          onAppear: (): void => {
            this.markUserAgreementPresented()
          },
          onWillDismiss: (_dismissAction: DismissSheetAction): void => {
            // 必须勾选同意或选择退出应用，禁止通过下滑、点击遮罩或返回键跳过。
          },
          onWillSpringBackWhenDismiss: (springBackAction: SpringBackAction): void => {
            springBackAction.springBack()
          },
          onDisappear: (): void => {
            this.showUserAgreementModal = false
            this.userAgreementAppearedOnScreen = false
            if (this.pendingUserAgreementMode !== null) {
              this.scheduleUserAgreementPresentation(this.pendingUserAgreementMode, 220)
            }
          }
        }, AdaptiveBindSheetSize.STANDARD))

      if (this.chatOverlays.page &&
        (this.chatOverlays.page.gallery !== null ||
          this.chatOverlays.page.questions.length > 0 ||
          this.chatOverlays.page.ttsBarVisible ||
          this.chatOverlays.page.historyWheelMounted)) {
        ChatWindowOverlay({
          page: this.chatOverlays.page,
          topInset: this.getUIContext().px2vp(this.topAvoidHeight),
          bottomInset: this.getUIContext().px2vp(this.bottomAvoidHeight)
        })
      }

      // Python 运行时必须跨导航常驻。如果挂在 ChatPage，用户打开工作区等子页时
      // WebView 会被销毁，正在加载包的请求只能等到超时。
      PyodideWebHost()
      ForEach(this.browserManagerState.sessions, (browser: BuiltinBrowserService) => {
        BuiltinBrowserHost({
          browser: browser,
          state: browser.state,
          onSidePaneVisibleChange: this.handleBuiltinBrowserSidePaneVisibleChange
        })
      }, (browser: BuiltinBrowserService): string => `${browser.instanceId}`)

      if (this.showDittoEntryGuide) {
        this.DittoEntrySpotlightOverlay()
      }

      if (this.showUserAgreementUpdateDialog) {
        UserAgreementUpdateDialog({
          onMounted: (): void => {
            this.markUserAgreementPresented()
          },
          onViewTerms: (): void => {
            this.handleOpenFullUserAgreementFromUpdateDialog()
          },
          onAccept: (): void => {
            void this.handleUserAgreementAccepted()
          },
          onDeclineAndExit: (): void => {
            void this.handleUserAgreementDeclined()
          }
        })
          .zIndex(900)
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, newArea: Area): void => {
      const rx = Number(newArea.globalPosition.x)
      const ry = Number(newArea.globalPosition.y)
      if (Number.isFinite(rx) && Math.abs(rx - this.indexRootOriginX) > 0.5) {
        this.indexRootOriginX = rx
      }
      if (Number.isFinite(ry) && Math.abs(ry - this.indexRootOriginY) > 0.5) {
        this.indexRootOriginY = ry
      }
    })
    .backgroundColor(this.chatOverlays.page?.gallery ? Color.Black : Color.Transparent)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], this.chatOverlays.page?.gallery
      ? [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM, LayoutSafeAreaEdge.START, LayoutSafeAreaEdge.END] : [])
  }

  @Builder
  CompactRoot() {
    Column() {
      if (this.shouldApplyCompactContentTopInset()) {
        Column()
          .width('100%')
          .height(this.px2vp(this.topAvoidHeight))
      }

      if (this.shouldHideCompactTabsHost()) {
        Column() {
          this.CompactCurrentTabContent()
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        Stack() {
          HdsTabs({ barPosition: BarPosition.End, index: this.currentTabIndex }) {
            TabContent() {
              this.AssistantsTab()
            }
            .tabBar(this.CompactTabItem(this.compactTabs[Index.TAB_ASSISTANTS]))

            TabContent() {
              this.ChatTab()
            }
            .tabBar(this.CompactTabItem(this.compactTabs[Index.TAB_CHAT]))

            TabContent() {
              this.KnowledgeTab()
            }
            .tabBar(this.CompactTabItem(this.compactTabs[Index.TAB_KNOWLEDGE]))

            TabContent() {
              this.SettingsTab()
            }
            .tabBar(this.CompactTabItem(this.compactTabs[Index.TAB_SETTINGS]))
          }
          .width('100%')
          .height('100%')
          .barMode(BarMode.Fixed)
          .barHeight(0)
          .attributeModifier(shouldUseDrawnNavigation() ? new DrawnTabsContentModifier() : undefined)
          .barOverlap(false)
          .barPosition(BarPosition.End)
          .vertical(false)
          .barBackgroundColor(Color.Transparent)
          .scrollable(false)
          .cachedMaxCount(4, TabsCacheMode.CACHE_LATEST_SWITCHED)
          .onChange((index: number) => {
            if (this.currentTabIndex !== index) {
              this.switchToTab(index)
            }
          })

          if (!this.shouldHideCompactTabsBar()) {
            this.CompactBottomBarsOverlay()
          }
        }
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageBackgroundColor)
  }

  private shouldHideCompactTabsHost(): boolean {
    return shouldHideCompactTabsHostForIndex(this.currentTabIndex, this.isMultiSelectMode)
  }

  private shouldHideCompactTabsBar(): boolean {
    return shouldHideCompactTabsBarForIndex(this.currentTabIndex, this.currentSettingsRouteName,
      this.isChatFullScreenDestinationActive())
  }

  @Builder
  private CompactCurrentTabContent() {
    if (this.currentTabIndex === Index.TAB_CHAT) {
      this.ChatTab()
    } else if (this.currentTabIndex === Index.TAB_ASSISTANTS) {
      this.AssistantsTab()
    } else if (this.currentTabIndex === Index.TAB_KNOWLEDGE) {
      this.KnowledgeTab()
    } else {
      this.SettingsTab()
    }
  }

  private getCompactTabsHostBarHeight(): number {
    return this.shouldHideCompactTabsBar() ? 0 : this.getCompactTabsBarHeight()
  }

  @Builder
  ExpandedRoot() {
    Row() {
      // 第一栏：左侧常驻可折叠侧边栏（新建对话、功能入口、会话列表、底部设置）
      if (!this.isExpandedSidebarCollapsed) {
        ExpandedHomeSidebar({
          widthVp: this.getExpandedSidebarPaneWidth(),
          topInsetVp: this.px2vp(this.topAvoidHeight),
          bottomInsetVp: this.px2vp(this.bottomAvoidHeight),
          currentTabIndex: this.currentTabIndex,
          activeSessionId: this.getActiveSessionIdForChatList(),
          sessionGroups: this.sessionListGroups,
          isLoading: this.sessionListLoadState !== 'ready',
          searchText: this.searchText,
          filterType: this.currentSessionFilter,
          assistantName: this.currentAssistantName,
          showAssistantSwitcher: this.assistants.length > 1,
          onToggleCollapse: (): void => this.toggleExpandedSidebar(),
          onNewChat: (): void => this.openChatRoute({} as ChatPageRouteParams),
          onSelectTab: (tabIndex: number): void => this.activateNavigationTab(tabIndex),
          onOpenSession: (session: ChatSession): void => {
            this.openChatRoute({
              sessionId: session.id,
              sessionTitle: session.title,
              modelId: session.modelId,
              providerId: session.providerId
            } as ChatPageRouteParams)
          },
          onSearchChange: (text: string): void => {
            this.searchText = text
            this.refreshSessionListProjection()
          },
          onToggleFilter: (): void => {
            this.currentSessionFilter = this.currentSessionFilter === SessionFilterType.FAVORITE
              ? SessionFilterType.ALL
              : SessionFilterType.FAVORITE
            this.refreshSessionListProjection()
          },
          onOpenBalance: (): void => {
            this.openBalanceSheet()
          },
          onOpenAssistantSwitcher: (): void => {
            this.showAssistantSwitchSheet = true
          },
          onTogglePin: (session: ChatSession): void => {
            void this.handleTogglePinSession(session)
          },
          onToggleFavorite: (session: ChatSession): void => {
            this.handleToggleFavoriteSession(session)
          },
          onCopySessionLink: (session: ChatSession): void => {
            this.handleCopySessionLink(session)
          },
          onShareSession: (session: ChatSession): void => {
            this.handleShareSession(session)
          },
          onDeleteSession: (sessionId: string): void => {
            this.confirmDeleteSession(sessionId)
          },
          onRegenerateTitle: (session: ChatSession): void => {
            void this.handleRegenerateSessionTitle(session)
          },
          onCustomizeIcon: (session: ChatSession): void => {
            this.openSessionIconPicker(session)
          }
        })

        ExpandedPaneSplitter({
          accessibilityLabel: pickLocalizedText('拖动调整侧边栏宽度', 'Drag to resize sidebar'),
          leftSurfaceColor: this.themeSurface,
          rightSurfaceColor: this.themeBackground,
          onResizeStart: (): void => this.handleSidebarSplitterDragStart(),
          onResizeDelta: (deltaX: number): void => this.handleSidebarSplitterDragDelta(deltaX),
          onResizeEnd: (): void => this.handleSidebarSplitterDragEnd(),
          onReset: (): void => this.resetExpandedSidebarWidth()
        })
      }

      // 第二栏：聊天内容区 / 助手 / 知识库 / 设置
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.currentTabIndex === Index.TAB_CHAT) {
          AppThemeBackgroundLayer({ chatScope: true })
        }

        Column() {
          if (this.currentTabIndex === Index.TAB_CHAT) {
            Column() {
              this.ChatTab()
            }
            .width('100%')
            .layoutWeight(1)
          } else if (this.currentTabIndex === Index.TAB_ASSISTANTS) {
            this.ExpandedAssistantsTab()
          } else if (this.currentTabIndex === Index.TAB_KNOWLEDGE) {
            this.ExpandedKnowledgeTab()
          } else {
            this.ExpandedSettingsTab()
          }
        }
        .width('100%')
        .height('100%')
        .padding({
          left: (this.currentTabIndex === Index.TAB_KNOWLEDGE || this.currentTabIndex === Index.TAB_ASSISTANTS)
            ? 0
            : this.getExpandedCollapsedSidebarGuardWidth()
        })
        .backgroundColor(this.currentTabIndex === Index.TAB_CHAT ? Color.Transparent : this.pageBackgroundColor)

        if (this.isExpandedSidebarCollapsed) {
          Column() {
            ExpandedCollapsedSidebarRail({
              currentTabIndex: this.currentTabIndex,
              topInsetVp: this.px2vp(this.topAvoidHeight),
              bottomInsetVp: this.px2vp(this.bottomAvoidHeight),
              onExpandSidebar: (): void => this.toggleExpandedSidebar(),
              onNewChat: (): void => this.openChatRoute({} as ChatPageRouteParams),
              onSelectTab: (tabIndex: number): void => this.activateNavigationTab(tabIndex)
            })
          }
          .width(Index.EXPANDED_COLLAPSED_SIDEBAR_GUARD_WIDTH)
          .height('100%')
          .backgroundColor(Color.Transparent)
          .hitTestBehavior(HitTestMode.None)
          .clip(false)
          .zIndex(20)
        }
      }
      .layoutWeight(1)
      .height('100%')
      .backgroundColor(this.currentTabIndex === Index.TAB_CHAT
        ? getAppPageBackgroundColor(true)
        : this.pageBackgroundColor)
      .clip(false)

      // 第三栏：打开工作区或内置浏览器时自动切换为三段式
      if (this.hasExpandedRightPane()) {
        ExpandedPaneSplitter({
          accessibilityLabel: pickLocalizedText('拖动调整右侧面板宽度', 'Drag to resize right pane'),
          leftSurfaceColor: this.themeBackground,
          rightSurfaceColor: this.themeBackground,
          onResizeStart: (): void => this.handleRightPaneSplitterDragStart(),
          onResizeDelta: (deltaX: number): void => this.handleRightPaneSplitterDragDelta(deltaX),
          onResizeEnd: (): void => this.handleRightPaneSplitterDragEnd(),
          onReset: (): void => this.resetExpandedRightPaneWidth()
        })

        Column() {
          if (this.isExpandedWorkspacePaneVisible()) {
            PythonWorkspacePageContent({
              sessionId: this.expandedWorkspaceSessionId,
              sessionTitle: this.expandedWorkspaceSessionTitle,
              initialPath: this.expandedWorkspaceInitialPath,
              initialView: this.expandedWorkspaceInitialView,
              embeddedInSidePane: true,
              openRequestTick: this.expandedWorkspaceRequestTick,
              onClose: (): void => this.closeExpandedWorkspacePane()
            })
          }
        }
        .width(this.getExpandedRightPaneWidthValue())
        .height('100%')
        .backgroundColor(this.pageBackgroundColor)
        .transition(TransitionEffect.move(TransitionEdge.END).animation({ duration: 220, curve: Curve.EaseOut }))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageBackgroundColor)
    .onSizeChange((_oldSize: SizeOptions, newSize: SizeOptions): void => {
      const nextWidth = Number(newSize.width)
      if (nextWidth > 0 && Math.abs(nextWidth - this.expandedRootWidthVp) >= 1) {
        this.expandedRootWidthVp = nextWidth
        this.syncExpandedBrowserSidePaneWidth()
      }
    })
  }

  @Builder
  ExpandedNavigationRail() {
    Column() {
      Column() {
        Blank()

        Column({ space: 6 }) {
          this.RailTabButton(Index.TAB_ASSISTANTS, $r('sys.symbol.person_fill'), $r('sys.symbol.person'),
            $r('app.string.tab_assistants'))
          this.RailTabButton(Index.TAB_CHAT, $r('sys.symbol.message_fill'), $r('sys.symbol.message'),
            $r('app.string.tab_chat'))
          this.RailTabButton(Index.TAB_KNOWLEDGE, $r('sys.symbol.externaldrive_fill'), $r('sys.symbol.externaldrive'),
            $r('app.string.tab_knowledge'))
          this.RailTabButton(Index.TAB_SETTINGS, $r('sys.symbol.gearshape_fill'), $r('sys.symbol.gearshape'),
            $r('app.string.tab_settings'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)

        Blank()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
      .borderRadius(Index.EXPANDED_FLOATING_NAVIGATION_RADIUS)
      .clip(false)
      .backdropBlur(24)
      .shadow(getBlurBottomShadow())
    }
    .width(Index.EXPANDED_NAVIGATION_RAIL_WIDTH)
    .height('100%')
    .padding({
      left: 4,
      right: 4,
      top: 12 + this.px2vp(this.topAvoidHeight),
      bottom: 12
    })
    .backgroundColor(Color.Transparent)
    .clip(false)
    .zIndex(2)
  }

  @Builder
  ExpandedSettingsTab() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        this.SettingsTab()
      }
      .width('100%')
      .height('100%')

      if (this.isSettingsSplitMode()) {
        Column() {
          ExpandedPaneSplitter({
            accessibilityLabel: pickLocalizedText('拖动调整设置列表宽度', 'Drag to resize settings list'),
            overlayMode: true,
            onResizeStart: (): void => this.handleSplitListSplitterDragStart(),
            onResizeDelta: (deltaX: number): void => this.handleSplitListSplitterDragDelta(deltaX),
            onResizeEnd: (): void => this.handleSplitListSplitterDragEnd(),
            onReset: (): void => this.resetExpandedSplitListWidth()
          })
        }
        .height('100%')
        .position({
          x: this.getExpandedSplitListPaneWidth() - EXPANDED_PANE_SPLITTER_WIDTH_VP / 2,
          y: 0
        })
        .zIndex(10)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(this.pageBackgroundColor)
    .clip(true)
  }

  @Builder
  RailTabButton(index: number, activeIcon: Resource, inactiveIcon: Resource, label: Resource, badgeCount: number = 0) {
    Column() {
      IndexBottomTabItem({
        active: this.isTabActive(index),
        bounceTrigger: this.navigationTabBounceTriggers[index],
        navIconKey: resolveNavIconKeyByTabIndex(index),
        activeIcon: activeIcon,
        inactiveIcon: inactiveIcon,
        label: label,
        manuscriptLabel: this.getManuscriptTabLabel(index),
        badgeCount: badgeCount
      })
    }
    .width('100%')
    .height(64)
    .borderRadius(18)
    .backgroundColor(Color.Transparent)
    .onClick(() => {
      this.activateNavigationTab(index)
    })
  }

  @Builder
  SharePreviewBuilder() {
    SharePreviewSheet({
      messages: this.shareMessages,
      conversationTitle: this.shareSessionTitle,
      currentModelId: this.shareModelId,
      onClose: () => {
        this.showSharePreview = false
      }
    })
  }

  @Builder
  BalanceSheetBuilder() {
    ProviderBalanceSheet({
      state: this.balanceSheetState,
      onRefresh: () => {
        this.refreshBalanceResults()
      },
      onRefreshProvider: (providerId: string) => {
        this.refreshSingleProviderBalance(providerId)
      },
      onClose: () => {
        this.showBalanceSheet = false
      }
    })
  }

  // px 转 vp
  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  private normalizeSessionAssistantId(assistantId: string): string {
    return assistantId !== '' ? assistantId : DEFAULT_ASSISTANT_ID
  }

  private findAssistantById(assistantId: string): Assistant | null {
    for (let i = 0; i < this.assistants.length; i++) {
      if (this.assistants[i].id === assistantId) {
        return this.assistants[i]
      }
    }
    return null
  }

  private getCurrentAssistant(): Assistant | null {
    const assistant = this.findAssistantById(this.currentAssistantId)
    if (assistant !== null) {
      return assistant
    }
    return this.assistants.length > 0 ? this.assistants[0] : null
  }

  private getWorkspaceCurrentAssistant(): Assistant {
    const current = this.getCurrentAssistant()
    if (current !== null) {
      return current
    }
    return this.assistants[0]
  }

  private hasOtherAssistantsForWorkspace(): boolean {
    const currentId = this.getWorkspaceCurrentAssistant().id
    for (let i = 0; i < this.assistants.length; i++) {
      if (this.assistants[i].id !== currentId) {
        return true
      }
    }
    return false
  }

  private getOtherAssistantsForWorkspace(): Assistant[] {
    const result: Assistant[] = []
    const currentId = this.getWorkspaceCurrentAssistant().id
    for (let i = 0; i < this.assistants.length; i++) {
      if (this.assistants[i].id !== currentId) {
        result.push(this.assistants[i])
      }
    }
    return result
  }

  private getCurrentAssistantName(): string {
    return this.currentAssistantName
  }

  private getCurrentAssistantSymbol(): string {
    return this.currentAssistantAvatarSymbol
  }

  private getCurrentAssistantColor(): string {
    return this.currentAssistantColor !== '' ? this.currentAssistantColor : this.themePrimary
  }

  private normalizeAssistantAvatarSymbol(value: string): string {
    return normalizeAssistantAvatarValue(value)
  }

  private getAssistantRenderKey(assistant: Assistant): string {
    return `${assistant.id}:${assistant.name}:${assistant.greetingName}:${assistant.avatarSymbol}:${assistant.color}:` +
      `${assistant.defaultProviderId}:${assistant.defaultModelId}:${assistant.defaultModelName}:` +
      `${assistant.systemPrompt}:${assistant.temperatureEnabled ? '1' : '0'}:${assistant.temperature}:` +
      `${assistant.isDefault ? '1' : '0'}:${assistant.sortOrder}:${this.assistantAvatarRenderTick}`
  }

  private getAssistantAvatarRenderKey(symbol: string, color: string, size: number, radius: number,
    fontSize: number, providerId: string = '', modelId: string = '', modelName: string = ''): string {
    return `${symbol}:${color}:${size}:${radius}:${fontSize}:${providerId}:${modelId}:${modelName}:` +
      `${this.assistantAvatarRenderTick}`
  }

  private getCurrentAssistantSwitchRenderKey(): string {
    return `${this.currentAssistantId}:${this.currentAssistantName}:${this.currentAssistantAvatarSymbol}:` +
      `${this.currentAssistantColor}:${this.assistantAvatarRenderTick}`
  }

  private getTabTitleHorizontalPadding(): number {
    return this.isManuscriptMode() ? Index.TAB_TITLE_CONTENT_HORIZONTAL_PADDING :
      Index.TAB_TITLE_BAR_HORIZONTAL_PADDING
  }

  private getAssistantSwitchMaxWidth(): number {
    if (this.isManuscriptMode()) {
      if (this.windowWidthVp <= 0) {
        return 188
      }
      const manuscriptActionWidth = this.isMultiSelectMode ? 44 : 132
      return Math.max(112, this.windowWidthVp - manuscriptActionWidth - 56)
    }
    const contentWidth = this.getChatHeaderContentWidth()
    const actionsWidth = DRAWN_TITLE_ACTION_SIZE * 3 + 8 * 2
    if (contentWidth <= 0) {
      return 174
    }
    return Math.max(96, contentWidth - actionsWidth - 8)
  }

  private getAssistantSwitchNameMaxWidth(): number {
    return Math.max(48, this.getAssistantSwitchMaxWidth() - (this.isManuscriptMode() ? 82 : 69))
  }

  private isTabActive(index: number): boolean {
    return this.currentTabIndex === index
  }

  private activateNavigationTab(index: number): void {
    if (index < 0 || index >= this.compactTabs.length) return
    this.navigationTabBounceTriggers[index]++
    this.switchToTab(index)
  }

  private isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private getManuscriptTabLabel(index: number): Resource {
    switch (index) {
      case Index.TAB_ASSISTANTS:
        return $r('app.string.manuscript_tab_assistants')
      case Index.TAB_KNOWLEDGE:
        return $r('app.string.manuscript_tab_knowledge')
      case Index.TAB_SETTINGS:
        return $r('app.string.manuscript_tab_settings')
      case Index.TAB_CHAT:
      default:
        return $r('app.string.manuscript_tab_chat')
    }
  }

  private getCompactTabsBottomInset(): number {
    if (this.isManuscriptMode() && !this.shouldHideCompactTabsBar()) {
      return this.getManuscriptBottomBarHeight() + 44
    }
    return this.getCompactTabsHostBarHeight() + this.getCompactTabsFloatingBottomMargin()
  }

  private getManuscriptBottomSafeInset(): number {
    return Math.max(0, this.px2vp(this.bottomAvoidHeight))
  }

  private getManuscriptBottomBarHeight(): number {
    return Index.COMPACT_TABS_BAR_HEIGHT + this.getManuscriptBottomSafeInset()
  }

  private getCompactTabsFloatingBottomMargin(): number {
    if (this.shouldHideCompactTabsBar()) {
      return 0
    }
    if (this.isManuscriptMode()) {
      return 0
    }
    return this.px2vp(this.bottomAvoidHeight) > 0 ? 24 : 12
  }

  private shouldPlaceCompactMiniBarOnLeft(): boolean {
    return shouldPlaceCompactPlusOnLeftForIndex(this.handAdaptiveEnabled, this.handAdaptiveFollowTarget,
      this.handAdaptiveUnsupported, this.currentHoldingHand)
  }

  private getCompactBottomTabBarWidth(): number {
    return this.compactNavigationCollapsed ? Index.COMPACT_TABS_BAR_HEIGHT : this.getExpandedCompactTabBarWidth()
  }

  private getExpandedCompactTabBarWidth(): number {
    let preferredWidth = Index.COMPACT_TABS_WITH_ACTION_SMALL_WIDTH
    if (this.windowWidthVp >= 840) {
      preferredWidth = Index.COMPACT_TABS_WITH_ACTION_LARGE_WIDTH
    } else if (this.windowWidthVp >= 440) {
      preferredWidth = Index.COMPACT_TABS_WITH_ACTION_MEDIUM_WIDTH
    }
    const availableHostWidth = this.windowWidthVp > 0 ? this.windowWidthVp : this.compactBottomBarsWidthVp
    if (availableHostWidth <= 0) {
      return preferredWidth
    }
    const maximumAvailableWidth = availableHostWidth -
      Index.COMPACT_TABS_FLOATING_SIDE_MARGIN -
      Index.COMPACT_TABS_FLOATING_TAB_OUTER_MARGIN -
      Index.COMPACT_MINI_BAR_WIDTH -
      Index.COMPACT_ACTION_GAP
    return Math.min(preferredWidth, Math.max(208, maximumAvailableWidth))
  }

  private getCompactBottomBarsWidth(): number {
    if (this.compactBottomBarsWidthVp > 0) {
      return this.compactBottomBarsWidthVp
    }
    return this.windowWidthVp
  }

  private getCompactMiniBarX(): number {
    if (this.shouldPlaceCompactMiniBarOnLeft()) {
      return Index.COMPACT_TABS_FLOATING_SIDE_MARGIN
    }
    return Math.max(Index.COMPACT_TABS_FLOATING_SIDE_MARGIN,
      this.getCompactBottomBarsWidth() - Index.COMPACT_TABS_FLOATING_SIDE_MARGIN - Index.COMPACT_MINI_BAR_WIDTH)
  }

  private handleCompactBottomBarsAreaChange(area: Area): void {
    const width = Number(area.width)
    if (!Number.isFinite(width) || width <= 0) {
      return
    }
    if (Math.abs(width - this.compactBottomBarsWidthVp) < 0.5) {
      return
    }
    this.compactBottomBarsWidthVp = width
  }

  private handleCompactBottomMiniBarClick(): void {
    if (this.currentTabIndex === Index.TAB_ASSISTANTS) {
      this.openAssistantManageForNew()
      return
    }
    if (this.currentTabIndex === Index.TAB_KNOWLEDGE) {
      this.showKnowledgeImportMenu = true
      return
    }
    if (this.currentTabIndex !== Index.TAB_CHAT) {
      this.switchToTab(Index.TAB_CHAT)
    }
    this.openChatRoute({} as ChatPageRouteParams)
  }

  private setCompactNavigationCollapsed(collapsed: boolean): void {
    if (this.compactNavigationCollapsed === collapsed) {
      return
    }
    this.getUIContext().animateTo({ duration: 420, curve: curves.springMotion(0.75, 0.86) }, () => {
      this.compactNavigationCollapsed = collapsed
    })
  }

  private getManuscriptNavigationWidth(): number | string {
    if (this.compactNavigationCollapsed) return Index.COMPACT_TABS_BAR_HEIGHT
    return this.compactBottomBarsWidthVp > 0 ? this.compactBottomBarsWidthVp : '100%'
  }

  private getManuscriptNavigationHeight(): number {
    return this.compactNavigationCollapsed ? Index.COMPACT_TABS_BAR_HEIGHT : this.getManuscriptBottomBarHeight()
  }

  @Builder
  private CompactBottomMiniBarControl() {
    Stack() {
      this.CompactBottomMiniBarBuilder()
    }
    .width(this.isManuscriptMode() ? 40 : Index.COMPACT_MINI_BAR_WIDTH)
    .height(this.isManuscriptMode() ? 40 : Index.COMPACT_TABS_BAR_HEIGHT)
    .clip(false)
    .onTouchIntercept((event: TouchEvent): HitTestMode => {
      const touch = event.changedTouches.length > 0 ? event.changedTouches[0] : event.touches[0]
      const size = this.isManuscriptMode() ? 40 : Index.COMPACT_MINI_BAR_WIDTH
      return touch && touch.x >= 0 && touch.x < size && touch.y >= 0 && touch.y < size ?
        HitTestMode.BLOCK_HIERARCHY : HitTestMode.BLOCK_DESCENDANTS
    })
    // 长按与子 Button 的短按互斥，避免松手时继续触发新建／上传。
    .priorityGesture(
      LongPressGesture({ duration: 500, repeat: false })
        .onAction(() => {
          this.setCompactNavigationCollapsed(!this.compactNavigationCollapsed)
        })
    )
    .accessibilityDescription($r('app.string.navigation_collapse_hint'))
    .bindMenu(
      this.currentTabIndex === Index.TAB_KNOWLEDGE && this.showKnowledgeImportMenu,
      this.KnowledgeImportMenu(),
      getAppMenuOptions({
        placement: this.shouldPlaceCompactMiniBarOnLeft() ? Placement.TopLeft : Placement.TopRight,
        offset: { x: 0, y: -8 },
        onDisappear: (): void => {
          this.showKnowledgeImportMenu = false
        }
      })
    )
  }

  private compactFloatingStyle(width: number): HdsTabsFloatingStyle {
    return {
      barWidth: { smallWidth: width, mediumWidth: width, largeWidth: width },
      barBottomMargin: 0,
      barSideMargin: 0,
      gradientMask: { maskColor: Color.Transparent },
      // lightColor: getHdsMaterialLightColor(this.lightColorMode === 'theme' ? this.themePrimary : Color.White),
      systemMaterialEffect: getHdsSystemMaterialEffect()
    }
  }

  @Builder
  private CompactBottomBarsOverlay() {
    if (this.isManuscriptMode()) {
      Stack() {
        Row() {
          Row() {
            this.CompactBottomTabBarBuilder()
          }
          .width(this.getManuscriptNavigationWidth())
          .height(this.getManuscriptNavigationHeight())
          .alignItems(VerticalAlign.Top)
        }
        .width('100%')
        .height(this.getManuscriptBottomBarHeight())
        .direction(Direction.Ltr)
        .justifyContent(this.shouldPlaceCompactMiniBarOnLeft() ? FlexAlign.End : FlexAlign.Start)
        .alignItems(VerticalAlign.Top)
        .padding({ left: this.compactNavigationCollapsed ? Index.COMPACT_TABS_FLOATING_TAB_OUTER_MARGIN : 0,
          right: this.compactNavigationCollapsed ? Index.COMPACT_TABS_FLOATING_TAB_OUTER_MARGIN : 0 })
        .hitTestBehavior(HitTestMode.Transparent)

        Row() {
          this.CompactBottomMiniBarControl()
        }
        .width(40)
        .height(40)
        .position({
          x: this.shouldPlaceCompactMiniBarOnLeft() ? 12 : Math.max(12, this.getCompactBottomBarsWidth() - 52),
          y: -46
        })
        .animation({ duration: 420, curve: curves.springMotion(0.75, 0.86) })
        .zIndex(1)
      }
      .height(this.getManuscriptBottomBarHeight())
      .width('100%')
      .clip(false)
      .position({ x: 0, y: '100%' })
      .translate({
        x: 0,
        y: -this.getManuscriptBottomBarHeight()
      })
      .hitTestBehavior(HitTestMode.Default)
      .zIndex(10)
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.handleCompactBottomBarsAreaChange(newArea)
      })
    } else {
      Stack() {
        Row() {
          this.CompactBottomTabBarBuilder()
        }
        // 收展固定在握持侧，选中图标从页签的实际位置过渡到圆钮中心。
        .direction(Direction.Ltr)
        .width('100%')
        .height(Index.COMPACT_TABS_BAR_HEIGHT)
        .padding({ left: Index.COMPACT_TABS_FLOATING_TAB_OUTER_MARGIN, right: Index.COMPACT_TABS_FLOATING_TAB_OUTER_MARGIN })
        .justifyContent(this.shouldPlaceCompactMiniBarOnLeft() ? FlexAlign.End : FlexAlign.Start)
        .clip(false)
        .hitTestBehavior(HitTestMode.Transparent)

        Row() {
          this.CompactBottomMiniBarControl()
        }
        .width(Index.COMPACT_MINI_BAR_WIDTH)
        .height(Index.COMPACT_TABS_BAR_HEIGHT)
        .position({ x: this.getCompactMiniBarX(), y: 0 })
        .animation({ duration: 420, curve: curves.springMotion(0.75, 0.86) })
        .zIndex(1)
      }
      .width('100%')
      .height(Index.COMPACT_TABS_BAR_HEIGHT)
      .clip(false)
      .position({ x: 0, y: '100%' })
      .translate({
        x: 0,
        y: -(Index.COMPACT_TABS_BAR_HEIGHT + this.getCompactTabsFloatingBottomMargin())
      })
      .hitTestBehavior(HitTestMode.Default)
      .zIndex(10)
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.handleCompactBottomBarsAreaChange(newArea)
      })
    }
  }

  @Builder
  private CompactBottomMiniBarBuilder() {
    if (this.isManuscriptMode()) {
      Button({ type: ButtonType.Normal, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.plus'))
          .fontSize(20)
          .fontColor([this.themePrimary])
      }
      .width(40)
      .height(40)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .borderRadius(0)
      .border({ width: 0, color: Color.Transparent })
      .clip(false)
      .onClick(() => {
        this.handleCompactBottomMiniBarClick()
      })
    } else if (shouldUseDrawnNavigation()) {
      Button({ type: ButtonType.Circle, stateEffect: false }) {
        NavIcon({
          iconKey: NavIconKey.ADD,
          iconSize: 24,
          active: true,
          playTick: this.addIconPlayTick
        })
      }
      .width(Index.COMPACT_MINI_BAR_WIDTH)
      .height(Index.COMPACT_TABS_BAR_HEIGHT)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .backdropBlur(24)
      .borderRadius(Index.COMPACT_TABS_BAR_HEIGHT / 2)
      .border(getDrawnNavigationBorder())
      .shadow(getBlurBottomShadow())
      .clip(false)
      .attributeModifier(new PlainNavigationButtonModifier())
      .onClick(() => {
        this.addIconPlayTick += 1
        this.handleCompactBottomMiniBarClick()
      })
    } else {
      ChatFloatingImmersiveButton({
        barWidth: Index.COMPACT_MINI_BAR_WIDTH,
        barHeight: Index.COMPACT_TABS_BAR_HEIGHT,
        iconResource: $r('sys.symbol.plus'),
        iconSize: 28,
        iconColor: [this.themePrimary],
        iconOffsetY: 0,
        responsePadding: 0,
        enableMaterialInteraction: true,
        enableShadow: true,
        shadowRadius: 18,
        shadowColor: this.fabShadowColor,
        shadowOffsetY: 7,
        onButtonClick: (): void => {
          this.addIconPlayTick += 1
          this.handleCompactBottomMiniBarClick()
        }
      }) {
        Stack({ alignContent: Alignment.Center }) {
          NavIcon({
            iconKey: NavIconKey.ADD,
            iconSize: 24,
            active: true,
            playTick: this.addIconPlayTick
          })
        }
        .width(Index.COMPACT_MINI_BAR_WIDTH)
        .height(Index.COMPACT_TABS_BAR_HEIGHT)
        .clip(false)
      }
    }
  }

  @Builder
  private CompactBottomTabBarBuilder() {
    if (this.isManuscriptMode()) {
      Row() {
        this.CompactBottomTabBarContent()
      }
      .width('100%')
      .height(this.getManuscriptNavigationHeight())
      .alignItems(VerticalAlign.Top)
      .backgroundColor(this.themeSurface)
      .borderRadius(this.compactNavigationCollapsed ? Index.COMPACT_TABS_BAR_HEIGHT / 2 : 0)
      .border({ width: { top: 1, bottom: this.compactNavigationCollapsed ? 1 : 0,
        left: this.compactNavigationCollapsed ? 1 : 0, right: this.compactNavigationCollapsed ? 1 : 0 },
        color: this.themeDivider })
    } else if (!isAppMaterialEnabled()) {
      // 降级时不用 HDS 悬浮宿主：材质 NONE 不等同于禁用其形变/选中态交互。
      // 将原有 24vp 透明背景模糊直接交给实际可见的 Row，不额外叠加模糊层。
      Row() {
        this.CompactBottomTabBarContent()
      }
      .width(this.getCompactBottomTabBarWidth())
      .height(Index.COMPACT_TABS_BAR_HEIGHT)
      .backgroundColor(Color.Transparent)
      .backdropBlur(24)
      .borderRadius(Index.COMPACT_TABS_BAR_HEIGHT / 2)
      .border(getDrawnNavigationBorder())
      .shadow(getBlurBottomShadow())
      .clip(false)
    } else {
      HdsTabs() {
        TabContent()
          .tabBar(this.CompactBottomTabBarContent())
      }
      .barHeight(Index.COMPACT_TABS_BAR_HEIGHT)
      .barOverlap(true)
      .barPosition(BarPosition.End)
      .vertical(false)
      .width(this.getCompactBottomTabBarWidth())
      .height(Index.COMPACT_TABS_BAR_HEIGHT)
      .backgroundColor(Color.Transparent)
      .borderRadius(Index.COMPACT_TABS_BAR_HEIGHT / 2)
      .clip(false)
      .barFloatingStyle(this.compactFloatingStyle(this.getCompactBottomTabBarWidth()))
      .attributeModifier(new HdsTabsBlurModifier(true))
    }
  }

  @Builder
  private CompactBottomTabBarContent() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.compactNavigationCollapsed) {
        Button({ type: ButtonType.Circle, stateEffect: false }) {
          this.CompactTabItem(this.compactTabs[this.currentTabIndex], true, true)
        }
        .width(Index.COMPACT_TABS_BAR_HEIGHT)
        .height(Index.COMPACT_TABS_BAR_HEIGHT)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.navigation_expand'))
        .onClick(() => this.setCompactNavigationCollapsed(false))
      } else {
        Row() {
          ForEach(this.compactTabs, (tab: IndexNavigationTab) => {
            Row() {
              this.CompactTabItem(tab, true)
            }
            .layoutWeight(1)
            .height('100%')
            .focusable(true)
            .accessibilityText(tab.label)
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilitySelected(this.isTabActive(tab.index))
            .onClick(() => this.activateNavigationTab(tab.index))
          }, (tab: IndexNavigationTab): string => tab.index.toString())
        }
        // 原导航在 HDS 内容区内分配四个页签，外层胶囊宽度包含材质留边。
        .width('100%')
        .height(Index.COMPACT_TABS_BAR_HEIGHT)
        .padding({ left: shouldUseDrawnNavigation() ? Index.COMPACT_DRAWN_TAB_PADDING : 0,
          right: shouldUseDrawnNavigation() ? Index.COMPACT_DRAWN_TAB_PADDING : 0 })
        .backgroundColor(Color.Transparent)
      }
    }
    .width('100%')
    .height(Index.COMPACT_TABS_BAR_HEIGHT)
    .translate({ y: this.isManuscriptMode() || shouldUseDrawnNavigation() ? 0 : -3 })
    .clip(true)
  }

  @Builder
  private CompactTabItem(tab: IndexNavigationTab, inBottomBar: boolean = false, collapsed: boolean = false) {
    IndexBottomTabItem({
      active: this.isTabActive(tab.index),
      collapsed: collapsed,
      navigationTransitionId: inBottomBar ? `index-bottom-tab-${tab.index}` : '',
      bounceTrigger: inBottomBar ? this.navigationTabBounceTriggers[tab.index] : -1,
      disablePressScale: shouldUseDrawnNavigation(),
      navIconKey: resolveNavIconKeyByTabIndex(tab.index),
      activeIcon: tab.activeIcon,
      inactiveIcon: tab.icon,
      label: tab.label,
      manuscriptLabel: this.getManuscriptTabLabel(tab.index)
    })
  }

  private clearSearchFocusTimer(): void {
    if (this.searchFocusTimer !== -1) {
      clearTimeout(this.searchFocusTimer)
      this.searchFocusTimer = -1
    }
  }

  private clearSearchKeyboardRestoreTimer(): void {
    if (this.searchKeyboardRestoreTimer !== -1) {
      clearTimeout(this.searchKeyboardRestoreTimer)
      this.searchKeyboardRestoreTimer = -1
    }
  }

  private acquireSearchKeyboardAvoidNone(): void {
    this.clearSearchKeyboardRestoreTimer()
    if (this.previousSearchKeyboardAvoidMode !== undefined) {
      try {
        this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.NONE)
      } catch (_error) {
      }
      return
    }
    try {
      const currentMode = this.getUIContext().getKeyboardAvoidMode()
      if (currentMode !== KeyboardAvoidMode.NONE) {
        this.previousSearchKeyboardAvoidMode = currentMode
        this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.NONE)
      }
    } catch (_error) {
    }
  }

  private releaseSearchKeyboardAvoidNone(immediate: boolean): void {
    this.clearSearchKeyboardRestoreTimer()
    if (this.previousSearchKeyboardAvoidMode === undefined) {
      return
    }
    const restore = (): void => {
      if (this.isSearchExpanded || this.previousSearchKeyboardAvoidMode === undefined) {
        return
      }
      const modeToRestore = this.previousSearchKeyboardAvoidMode
      this.previousSearchKeyboardAvoidMode = undefined
      try {
        this.getUIContext().setKeyboardAvoidMode(modeToRestore)
      } catch (_error) {
      }
    }
    if (immediate) {
      restore()
      return
    }
    this.searchKeyboardRestoreTimer = setTimeout((): void => {
      this.searchKeyboardRestoreTimer = -1
      restore()
    }, 280)
  }

  private expandSearch(): void {
    this.acquireSearchKeyboardAvoidNone()
    if (this.isSearchExpanded) {
      this.scheduleSearchInputFocus(60)
      return
    }
    this.getUIContext().animateTo({
      duration: 260,
      curve: Curve.FastOutSlowIn
    }, (): void => {
      this.isSearchExpanded = true
    })
    this.scheduleSearchInputFocus(220)
  }

  private scheduleSearchInputFocus(delayMs: number): void {
    this.clearSearchFocusTimer()
    this.searchFocusTimer = setTimeout(() => {
      this.searchFocusTimer = -1
      this.requestSearchInputFocusSafely()
    }, delayMs)
  }

  private requestSearchInputFocusSafely(): void {
    if (!this.isSearchExpanded) {
      return
    }
    try {
      this.getUIContext().getFocusController().requestFocus(this.searchInputFocusId)
    } catch (error) {
      console.warn('Index', `request search focus skipped: ${JSON.stringify(error)}`)
    }
  }

  private collapseSearch(): void {
    this.clearSearchFocusTimer()
    this.clearSearchInputFocus()
    if (!this.isSearchExpanded && this.searchText === '') {
      this.releaseSearchKeyboardAvoidNone(false)
      return
    }
    this.getUIContext().animateTo({
      duration: 260,
      curve: Curve.FastOutSlowIn
    }, (): void => {
      this.searchText = ''
      this.isSearchExpanded = false
      this.refreshSessionListProjection()
    })
    this.releaseSearchKeyboardAvoidNone(false)
  }

  private resetSearchBeforeRouteChange(): void {
    this.clearSearchFocusTimer()
    if (!this.isSearchExpanded && this.searchText === '') {
      this.releaseSearchKeyboardAvoidNone(true)
      return
    }
    this.searchText = ''
    this.isSearchExpanded = false
    this.refreshSessionListProjection()
    this.clearSearchInputFocus()
    this.releaseSearchKeyboardAvoidNone(true)
  }

  private collapseSearchBeforeRouteChange(onFinish: () => void): void {
    this.clearSearchFocusTimer()
    this.clearSearchInputFocus()
    this.getUIContext().animateTo({
      duration: 180,
      curve: Curve.EaseOut
    }, () => {
      this.searchText = ''
      this.isSearchExpanded = false
      this.refreshSessionListProjection()
    })
    setTimeout(() => {
      this.releaseSearchKeyboardAvoidNone(true)
      onFinish()
    }, 190)
  }

  private isFavoriteFilterActive(): boolean {
    return this.currentSessionFilter === SessionFilterType.FAVORITE
  }

  private setSessionFilter(filterType: SessionFilterType): void {
    if (this.currentSessionFilter === filterType) {
      return
    }
    this.currentSessionFilter = filterType
    this.refreshSessionListProjection()
  }

  private toggleFavoriteFilter(): void {
    this.setSessionFilter(this.isFavoriteFilterActive() ? SessionFilterType.ALL : SessionFilterType.FAVORITE)
  }

  private openBalanceSheet(): void {
    this.showBalanceSheet = true
    this.refreshBalanceResults()
  }

  private async refreshBalanceResults(): Promise<void> {
    if (this.balanceSheetState.loading) {
      return
    }

    const querySeq = ++this.balanceQuerySeq
    this.balanceSheetState.loading = true
    this.balanceSheetState.results = []
    this.balanceSheetState.revision += 1
    try {
      const providers = await this.providerViewModel.loadAllProviders()
      this.balanceSheetState.results = this.providerBalanceService.createLoadingResults(providers)
      this.balanceSheetState.revision += 1
      await this.providerBalanceService.queryEnabledConcurrently(providers, (result: BalanceResult): void => {
        if (querySeq !== this.balanceQuerySeq) {
          return
        }
        const nextResults = this.balanceSheetState.results.slice()
        for (let i = 0; i < nextResults.length; i++) {
          if (nextResults[i].providerId === result.providerId) {
            nextResults[i] = result
            break
          }
        }
        this.balanceSheetState.results = nextResults
        this.balanceSheetState.revision += 1
      })
    } catch (error) {
      if (querySeq !== this.balanceQuerySeq) {
        return
      }
      console.error('Index', `Failed to query provider balances: ${JSON.stringify(error)}`)
      this.balanceSheetState.results = []
      this.balanceSheetState.revision += 1
      this.showIndexSnack($r('app.string.balance_query_failed'), 2000, SnackBarTone.ERROR)
    } finally {
      if (querySeq === this.balanceQuerySeq) {
        this.balanceSheetState.loading = false
        this.balanceSheetState.lastUpdatedAt = Date.now()
      }
    }
  }

  private async refreshSingleProviderBalance(providerId: string): Promise<void> {
    if (providerId === '' || this.balanceSheetState.loading) {
      return
    }
    const currentIndex = this.balanceSheetState.results.findIndex(
      (item: BalanceResult): boolean => item.providerId === providerId
    )
    if (currentIndex < 0 || this.balanceSheetState.results[currentIndex].loading) {
      return
    }
    const querySeq = this.balanceQuerySeq
    const currentItem = this.balanceSheetState.results[currentIndex]
    const loadingList = this.balanceSheetState.results.slice()
    loadingList[currentIndex] = {
      providerId: currentItem.providerId,
      providerName: currentItem.providerName,
      providerCategory: currentItem.providerCategory,
      providerIconType: currentItem.providerIconType,
      providerIconPath: currentItem.providerIconPath,
      providerTextIcon: currentItem.providerTextIcon,
      providerTextIconBgColor: currentItem.providerTextIconBgColor,
      providerCustomImagePath: currentItem.providerCustomImagePath,
      providerBrandColor: currentItem.providerBrandColor,
      loading: true,
      success: false,
      balance: '',
      currency: '',
      displayText: '',
      error: '',
      updatedAt: currentItem.updatedAt
    }
    this.balanceSheetState.results = loadingList
    this.balanceSheetState.revision += 1

    try {
      const providers = await this.providerViewModel.loadAllProviders()
      const target = providers.find((p: ModelProvider): boolean => p.id === providerId)
      if (target === undefined || querySeq !== this.balanceQuerySeq) {
        return
      }
      const updated = await this.providerBalanceService.queryBalance(target)
      if (querySeq !== this.balanceQuerySeq) {
        return
      }
      const nextList = this.balanceSheetState.results.slice()
      const idx = nextList.findIndex((item: BalanceResult): boolean => item.providerId === providerId)
      if (idx >= 0) {
        nextList[idx] = updated
        this.balanceSheetState.results = nextList
        this.balanceSheetState.lastUpdatedAt = Date.now()
        this.balanceSheetState.revision += 1
      }
    } catch (error) {
      console.error('Index', `Failed to refresh provider balance ${providerId}: ${JSON.stringify(error)}`)
    }
  }

  private buildCompactChatTitleBarMenuIcon(symbol: Resource, color: ResourceColor): SymbolGlyphModifier {
    const icon = new SymbolGlyphModifier(symbol)
    icon.fontSize(20)
    icon.fontColor([color])
    return icon
  }

  private getCompactChatTitleBarMenuItems(): Array<HdsNavigationMenuItemOptions> {
    if (this.isMultiSelectMode) {
      return [
        {
          content: {
            label: $r('app.string.delete'),
            icon: this.buildCompactChatTitleBarMenuIcon($r('sys.symbol.trash'),
              $r('app.color.status_error')),
            action: () => {
              this.handleDeleteSelectedSessions()
            }
          }
        }
      ]
    }

    const menus: Array<HdsNavigationMenuItemOptions> = [
      {
        content: {
          label: $r('app.string.balance_query'),
          icon: this.buildCompactChatTitleBarMenuIcon($r('sys.symbol.creditcard'),
            this.isManuscriptMode() ? this.themePrimary : $r('app.color.text_primary')),
          action: () => {
            this.openBalanceSheet()
          }
        }
      },
      {
        content: {
          label: $r('app.string.filter_favorite'),
          icon: this.buildCompactChatTitleBarMenuIcon(
            this.isFavoriteFilterActive() ? $r('sys.symbol.archivebox_fill') : $r('sys.symbol.archivebox'),
            this.isFavoriteFilterActive() || this.isManuscriptMode() ? this.themePrimary :
              $r('app.color.text_primary')
          ),
          action: () => {
            this.toggleFavoriteFilter()
          }
        }
      },
      {
        content: {
          label: $r('app.string.search_sessions_placeholder'),
          icon: this.buildCompactChatTitleBarMenuIcon($r('sys.symbol.magnifyingglass'),
            this.isSearchExpanded || this.isManuscriptMode() ? this.themePrimary : $r('app.color.text_primary')),
          action: () => {
            if (this.isSearchExpanded) {
              this.collapseSearch()
            } else {
              this.expandSearch()
            }
          }
        }
      }
    ]
    return menus
  }

  @Builder
  ChatTab() {
    HdsNavigation(this.chatTabNavStack) {
      if (this.showChatListRoot) {
        this.ChatListPanel()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.isExpandedLayout() ? Color.Transparent : this.pageBackgroundColor)
    .titleBar(this.getCompactChatTitleBarOptions())
    .hideTitleBar(!this.showChatListRoot)
    .hideNavBar(this.isExpandedLayout())
    .titleMode(HdsNavigationTitleMode.MINI)
    .systemBarStyle(
      { statusBarContentColor: getHdsStatusBarContentColor() },
      { statusBarContentColor: getHdsStatusBarContentColor() }
    )
    .hideBackButton(true)
    .hideToolBar(true)
    .mode(this.getChatNavigationMode())
    .navBarWidth(this.isChatSplitLayout() ? this.getExpandedChatListWidth() : this.windowWidthVp)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
  }

  private get showChatListRoot(): boolean {
    if (this.isExpandedLayout()) {
      return false
    }
    return this.isChatSplitLayout() || this.sessionListLoadState !== 'unloaded'
  }

  private getCompactChatTitleBarOptions(): HdsNavigationTitleBarOptions {
    const options = new HdsTopNavigationBlurOptions()
    options.startPaddingVp = Index.TAB_TITLE_BAR_HORIZONTAL_PADDING
    options.endPaddingVp = Index.TAB_TITLE_BAR_HORIZONTAL_PADDING
    options.materialType = this.materialType
    options.materialLevel = this.materialLevel
    options.windowWidthVp = this.windowWidthVp
    options.windowHeightVp = this.windowHeightVp
    options.maskExtraHeightVp = this.getCompactChatTitleBarMaskExtraHeight()
    options.blurEffectiveEndOffsetVp = getHdsTopNavigationBlurEffectiveEndOffset(this.windowWidthVp,
      this.windowHeightVp)
    options.menuItems = (this.isManuscriptMode() || !this.isMultiSelectMode)
      ? []
      : this.getCompactChatTitleBarMenuItems()
    options.stackBuilder = (): void => this.CompactChatTitleStackBuilder()
    return buildHdsTopNavigationTitleBarOptions(options, this)
  }

  private getCompactChatTitleBarMaskExtraHeight(): number {
    return getHdsTopNavigationMaskExtraHeight(this.windowWidthVp, this.windowHeightVp)
  }

  private getChatHeaderContentWidth(): number {
    if (this.chatHeaderContentWidth > 0) {
      return this.chatHeaderContentWidth
    }
    const hostWidth = this.isChatSplitLayout() ? this.getExpandedChatListWidth() : this.windowWidthVp
    return Math.max(0, hostWidth - this.getTabTitleHorizontalPadding() * 2)
  }

  private getChatHeaderSearchCapsuleWidth(): number {
    const contentWidth = this.getChatHeaderContentWidth()
    return this.isSearchExpanded
      ? Math.max(DRAWN_TITLE_ACTION_SIZE, contentWidth - DRAWN_TITLE_ACTION_SIZE - 8)
      : DRAWN_TITLE_ACTION_SIZE
  }

  private getChatHeaderSearchCapsuleOffsetX(): number {
    const contentWidth = this.getChatHeaderContentWidth()
    return this.isSearchExpanded
      ? DRAWN_TITLE_ACTION_SIZE + 8
      : Math.max(0, contentWidth - DRAWN_TITLE_ACTION_SIZE)
  }

  @Builder
  private CompactChatTitleStackBuilder() {
    Column() {
      this.ChatListHeaderMainRow()
    }
    .width('100%')
    .height(Index.TAB_TITLE_BAR_HEIGHT)
    .translate({ y: Index.TAB_TITLE_VERTICAL_OFFSET })
    .clip(false)
    .renderGroup(false)
  }

  private getAssistantSessionCount(assistantId: string): number {
    const normalizedId = this.normalizeSessionAssistantId(assistantId)
    let count = 0
    for (let i = 0; i < this.sessions.length; i++) {
      if (this.normalizeSessionAssistantId(this.sessions[i].assistantId) === normalizedId) {
        count++
      }
    }
    return count
  }

  private getAssistantLastChatTimestamp(assistantId: string): number {
    const normalizedId = this.normalizeSessionAssistantId(assistantId)
    let timestamp = 0
    for (let i = 0; i < this.sessions.length; i++) {
      const session = this.sessions[i]
      if (this.normalizeSessionAssistantId(session.assistantId) === normalizedId && session.updatedAt > timestamp) {
        timestamp = session.updatedAt
      }
    }
    return timestamp
  }

  private getTotalAssistantSessionCount(): number {
    let count = 0
    for (let i = 0; i < this.sessions.length; i++) {
      if (this.normalizeSessionAssistantId(this.sessions[i].assistantId) !== '') {
        count++
      }
    }
    return count
  }

  private getAssistantAccentColor(assistant: Assistant): string {
    return assistant.color !== '' && assistant.color !== TRANSPARENT_BG_COLOR ? assistant.color : this.themePrimary
  }

  private getAssistantAvatarColor(assistant: Assistant): string {
    return assistant.color !== '' ? assistant.color : this.themePrimary
  }

  private getAssistantPromptStateText(assistant: Assistant): ResourceStr {
    return assistant.systemPrompt.trim() !== '' ? $r('app.string.assistant_prompt_configured') :
      $r('app.string.assistant_prompt_empty')
  }

  private getAssistantPromptPreviewText(assistant: Assistant): ResourceStr {
    return assistant.systemPrompt.trim() !== '' ? assistant.systemPrompt.trim() : $r('app.string.assistant_prompt_empty')
  }

  private getAssistantTemperatureText(assistant: Assistant): ResourceStr {
    return assistant.temperatureEnabled ? assistant.temperature.toFixed(1) : $r('app.string.assistant_temperature_global')
  }

  private getRelativeDiff(timestamp: number): number {
    const now = Date.now()
    return now > timestamp ? now - timestamp : 0
  }

  private isJustNow(timestamp: number): boolean {
    return timestamp > 0 && this.getRelativeDiff(timestamp) < 60 * 1000
  }

  private isMinutesAgo(timestamp: number): boolean {
    const diff = this.getRelativeDiff(timestamp)
    return timestamp > 0 && diff >= 60 * 1000 && diff < 60 * 60 * 1000
  }

  private isHoursAgo(timestamp: number): boolean {
    const diff = this.getRelativeDiff(timestamp)
    return timestamp > 0 && diff >= 60 * 60 * 1000 && diff < 24 * 60 * 60 * 1000
  }

  private isDaysAgo(timestamp: number): boolean {
    const diff = this.getRelativeDiff(timestamp)
    return timestamp > 0 && diff >= 24 * 60 * 60 * 1000 && diff < 7 * 24 * 60 * 60 * 1000
  }

  private getMinutesAgoValue(timestamp: number): string {
    return `${Math.floor(this.getRelativeDiff(timestamp) / (60 * 1000))}`
  }

  private getHoursAgoValue(timestamp: number): string {
    return `${Math.floor(this.getRelativeDiff(timestamp) / (60 * 60 * 1000))}`
  }

  private getDaysAgoValue(timestamp: number): string {
    return `${Math.floor(this.getRelativeDiff(timestamp) / (24 * 60 * 60 * 1000))}`
  }

  private formatDateMMDD(timestamp: number): string {
    const date = new Date(timestamp)
    const month = (date.getMonth() + 1).toString().padStart(2, '0')
    const dayNum = date.getDate().toString().padStart(2, '0')
    return `${month}-${dayNum}`
  }

  private getAssistantDefaultModelText(assistant: Assistant): ResourceStr {
    return assistant.defaultModelName !== '' ? assistant.defaultModelName : $r('app.string.assistant_model_follow_global')
  }

  private getAssistantTabBottomSpacerHeight(): number {
    return this.isExpandedLayout() ? 16 : this.getCompactTabsBottomInset() + 12
  }

  private getAssistantsListHorizontalPadding(): number {
    return Index.TAB_CONTENT_HORIZONTAL_PADDING
  }

  private openAssistantManageForNew(): void {
    this.openAssistantEditorForNew()
  }

  private async openAssistantSessions(assistant: Assistant): Promise<void> {
    if (this.openingAssistantId !== '') {
      return
    }
    this.getUIContext().animateTo({
      duration: 120,
      curve: Curve.EaseOut
    }, () => {
      this.openingAssistantId = assistant.id
    })
    setTimeout(async () => {
      try {
        await this.switchAssistant(assistant.id)
        this.getUIContext().animateTo({
          duration: 240,
          curve: Curve.EaseOut
        }, () => {
          this.switchToTab(Index.TAB_CHAT)
        })
      } finally {
        setTimeout(() => {
          this.openingAssistantId = ''
        }, 260)
      }
    }, 90)
  }

  private async openAssistantNewChat(assistant: Assistant): Promise<void> {
    await this.switchAssistant(assistant.id)
    this.openChatRoute({} as ChatPageRouteParams)
  }

  private resetAssistantEditorForm(): void {
    this.editingAssistantId = ''
    this.editingAssistantCreatedAt = 0
    this.editingAssistantSortOrder = 0
    this.editingAssistantIsDefault = false
    this.assistantFormName = ''
    this.assistantFormGreetingName = ''
    this.assistantFormAvatarSymbol = 'AI'
    this.assistantFormColor = DEFAULT_PRIMARY_COLOR
    this.assistantFormSystemPrompt = ''
    this.assistantFormDefaultProviderId = ''
    this.assistantFormDefaultModelId = ''
    this.assistantFormDefaultModelName = ''
    this.assistantFormTemperatureEnabled = false
    this.assistantFormTemperature = 0.7
  }

  private fillAssistantEditorForm(assistant: Assistant): void {
    this.editingAssistantId = assistant.id
    this.editingAssistantCreatedAt = assistant.createdAt
    this.editingAssistantSortOrder = assistant.sortOrder
    this.editingAssistantIsDefault = assistant.id === DEFAULT_ASSISTANT_ID || assistant.isDefault
    this.assistantFormName = assistant.name
    this.assistantFormGreetingName = assistant.greetingName
    this.assistantFormAvatarSymbol = this.normalizeAssistantAvatarSymbol(assistant.avatarSymbol)
    this.assistantFormColor = assistant.color !== '' ? assistant.color : DEFAULT_PRIMARY_COLOR
    this.assistantFormSystemPrompt = assistant.systemPrompt
    this.assistantFormDefaultProviderId = assistant.defaultProviderId
    this.assistantFormDefaultModelId = assistant.defaultModelId
    this.assistantFormDefaultModelName = assistant.defaultModelName
    this.assistantFormTemperatureEnabled = assistant.temperatureEnabled
    this.assistantFormTemperature = assistant.temperature
  }

  private setAssistantFormAvatarSymbol(value: string): void {
    this.assistantFormAvatarSymbol = this.normalizeAssistantAvatarSymbol(value)
    this.bumpAssistantAvatarRenderTick()
    refreshAssistantAvatarCache(this.assistantFormAvatarSymbol)
  }

  private setAssistantFormAvatarColor(value: string): void {
    this.assistantFormColor = value !== '' ? value : this.themePrimary
    this.bumpAssistantAvatarRenderTick()
  }

  private async openAssistantEditorForNew(): Promise<void> {
    this.resetAssistantEditorForm()
    this.showAssistantEditorSheet = true
    await this.loadAssistantProvidersIfNeeded()
  }

  private async openAssistantEditor(assistant: Assistant): Promise<void> {
    this.fillAssistantEditorForm(assistant)
    this.showAssistantEditorSheet = true
    await this.loadAssistantProvidersIfNeeded()
  }

  private getAssistantEditorTitle(): Resource {
    return this.editingAssistantId === '' ? $r('app.string.new_assistant') : $r('app.string.edit_assistant')
  }

  private getAssistantFormDefaultModelText(): ResourceStr {
    return this.assistantFormDefaultModelName !== '' ? this.assistantFormDefaultModelName :
      $r('app.string.assistant_model_follow_global')
  }

  private clearAssistantDefaultModel(): void {
    this.assistantFormDefaultProviderId = ''
    this.assistantFormDefaultModelId = ''
    this.assistantFormDefaultModelName = ''
    if (isModelAssistantAvatar(this.assistantFormAvatarSymbol)) {
      this.assistantFormAvatarSymbol = buildAssistantModelAvatarValue('', '')
      this.bumpAssistantAvatarRenderTick()
    }
  }

  private selectAssistantDefaultModel(providerId: string, modelId: string, modelName: string): void {
    this.assistantFormDefaultProviderId = providerId
    this.assistantFormDefaultModelId = modelId
    this.assistantFormDefaultModelName = modelName !== '' ? modelName : modelId
    if (isModelAssistantAvatar(this.assistantFormAvatarSymbol)) {
      this.assistantFormAvatarSymbol = buildAssistantModelAvatarValue(providerId, modelId)
      this.bumpAssistantAvatarRenderTick()
    }
    this.showAssistantModelSheet = false
  }

  private async saveAssistantEditor(): Promise<void> {
    const name = this.assistantFormName.trim()
    if (name === '') {
      this.showIndexSnack($r('app.string.assistant_name_required'), 2000, SnackBarTone.ERROR)
      return
    }

    const assistant = new Assistant(this.editingAssistantId, name)
    assistant.avatarSymbol = isModelAssistantAvatar(this.assistantFormAvatarSymbol) ?
      buildAssistantModelAvatarValue(this.assistantFormDefaultProviderId, this.assistantFormDefaultModelId) :
      this.normalizeAssistantAvatarSymbol(this.assistantFormAvatarSymbol)
    assistant.color = this.assistantFormColor
    assistant.systemPrompt = this.assistantFormSystemPrompt.trim()
    assistant.greetingName = this.assistantFormGreetingName.trim()
    assistant.defaultProviderId = this.assistantFormDefaultProviderId
    assistant.defaultModelId = this.assistantFormDefaultModelId
    assistant.defaultModelName = this.assistantFormDefaultModelName
    assistant.temperatureEnabled = this.assistantFormTemperatureEnabled
    assistant.temperature = this.assistantFormTemperature
    assistant.createdAt = this.editingAssistantCreatedAt
    assistant.sortOrder = this.editingAssistantSortOrder
    assistant.isDefault = this.editingAssistantIsDefault

    if (assistant.id === '') {
      await this.assistantService.createAssistant(assistant)
    } else {
      await this.assistantService.saveAssistant(assistant)
    }
    this.assistantLoadSeq = this.assistantLoadSeq + 1
    this.patchAssistantInMemory(assistant)
    await this.loadAssistants()
    this.showAssistantEditorSheet = false
    this.showIndexSnack($r('app.string.assistant_saved'), 1500, SnackBarTone.SUCCESS)
  }

  private async deleteAssistantNow(assistant: Assistant): Promise<void> {
    const deleted = await this.assistantService.deleteAssistant(assistant.id)
    await this.loadAssistants()
    this.showIndexSnack(deleted ? $r('app.string.assistant_deleted') : $r('app.string.assistant_delete_failed'), 1800,
      deleted ? SnackBarTone.SUCCESS : SnackBarTone.ERROR)
  }

  private async deleteAssistantFromTab(assistant: Assistant): Promise<void> {
    if (assistant.id === DEFAULT_ASSISTANT_ID || assistant.isDefault) {
      return
    }
    if (this.getAssistantSessionCount(assistant.id) <= 0) {
      await this.deleteAssistantNow(assistant)
      return
    }
    this.getUIContext().showAlertDialog({
      systemMaterial: createAppImmersiveMaterial(),
      title: $r('app.string.assistant_delete_with_chats_title'),
      message: $r('app.string.assistant_delete_with_chats_message'),
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: $r('app.color.status_error'),
        action: async () => {
          await this.deleteAssistantNow(assistant)
        }
      }
    })
  }

  private async moveAssistant(from: number, to: number): Promise<void> {
    if (from === to || from < 0 || to < 0 || from >= this.assistants.length || to >= this.assistants.length) {
      return
    }
    const reordered: Assistant[] = [...this.assistants]
    const moving = reordered[from]
    reordered.splice(from, 1)
    reordered.splice(to, 0, moving)
    for (let i = 0; i < reordered.length; i++) {
      reordered[i].sortOrder = i
    }
    this.assistants = reordered
    await this.assistantService.reorderAssistants(reordered)
  }

  private getAssistantsContentTopPadding(): number {
    const topAvoidHeightVp = this.px2vp(this.topAvoidHeight)
    return getHdsTopNavigationContentTopPadding(topAvoidHeightVp, this.windowWidthVp, this.windowHeightVp,
      Index.TAB_TITLE_BAR_HEIGHT)
  }

  private getAssistantsTitleBarOptions(): HdsNavigationTitleBarOptions {
    const options = new HdsTopNavigationBlurOptions()
    options.startPaddingVp = Index.TAB_TITLE_BAR_HORIZONTAL_PADDING
    options.endPaddingVp = Index.TAB_TITLE_BAR_HORIZONTAL_PADDING
    options.materialType = this.materialType
    options.materialLevel = this.materialLevel
    options.windowWidthVp = this.windowWidthVp
    options.windowHeightVp = this.windowHeightVp
    options.maskExtraHeightVp = getHdsTopNavigationMaskExtraHeight(this.windowWidthVp, this.windowHeightVp)
    options.blurEffectiveEndOffsetVp = getHdsTopNavigationBlurEffectiveEndOffset(this.windowWidthVp,
      this.windowHeightVp)
    options.stackBuilder = (): void => this.AssistantsHeader()
    return buildHdsTopNavigationTitleBarOptions(options, this)
  }

  private getAssistantsCardHorizontalPadding(): number {
    return this.isManuscriptMode() ? 32 : this.getAssistantsListHorizontalPadding()
  }

  private getExpandedAssistantsLeadingPadding(): number {
    return (this.isExpandedLayout() ? this.getExpandedCollapsedSidebarGuardWidth() : 0) +
      this.getAssistantsCardHorizontalPadding()
  }

  private getAssistantsListContainerHorizontalPadding(): number {
    return this.isExpandedLayout() ? 0 : this.getAssistantsCardHorizontalPadding()
  }

  private getAssistantsRowLeadingPadding(): number {
    return this.isExpandedLayout() ? this.getExpandedAssistantsLeadingPadding() : 0
  }

  private getAssistantsRowTrailingPadding(): number {
    return this.isExpandedLayout() ? this.getAssistantsCardHorizontalPadding() : 0
  }

  private clearAssistantSwipeOverlay(): void {
    if (this.assistantSwipeAnimTimerId !== -1) {
      clearTimeout(this.assistantSwipeAnimTimerId)
      this.assistantSwipeAnimTimerId = -1
    }
    this.assistantSwipeOverlayTarget = null
    this.assistantSwipeOverlayOpacity = 0
  }

  private recordAssistantRowBounds(assistantId: string, area: Area): void {
    const y = Number(area.globalPosition.y)
    const height = Number(area.height)
    if (!Number.isFinite(y) || !Number.isFinite(height) || height <= 0) {
      return
    }
    this.assistantRowBoundsById.set(assistantId, { windowY: y, height: height })
    if (this.assistantSwipeOverlayTarget !== null && this.assistantSwipeOverlayTarget.id === assistantId) {
      this.syncAssistantSwipeOverlayMetrics(assistantId)
    }
  }

  private syncAssistantSwipeOverlayMetrics(assistantId: string): boolean {
    const bounds = this.assistantRowBoundsById.get(assistantId)
    if (bounds === undefined || this.assistantHostWindowY < 0) {
      return false
    }
    const verticalInset = this.isManuscriptMode() ? 6 : 0
    this.assistantSwipeOverlayTopY = Math.max(0, bounds.windowY - this.assistantHostWindowY + verticalInset)
    this.assistantSwipeOverlayHeight = Math.max(44, bounds.height - verticalInset * 2)
    return true
  }

  private handleAssistantSwipeOffsetChange(assistant: Assistant, offset: number): void {
    const assistantId = assistant.id
    if (offset < -12 && this.canDeleteAssistant(assistant)) {
      if (!this.assistantEndSwipeOpenIds.has(assistantId)) {
        this.assistantEndSwipeOpenIds.add(assistantId)
        this.assistantDeleteSwipeActiveId = assistantId
        this.assistantDeleteSwipePlayTick += 1
      }
    } else if (offset >= -4) {
      this.assistantEndSwipeOpenIds.delete(assistantId)
    }
    if (!this.isExpandedLayout()) {
      return
    }
    const previousOffset = this.assistantSwipeLastOffsetById.get(assistantId) ?? 0
    this.assistantSwipeLastOffsetById.set(assistantId, offset)
    const isStart = offset > 6
    const isEnd = offset < -6 && this.canDeleteAssistant(assistant)
    if (isStart || isEnd) {
      const side: 'start' | 'end' = isStart ? 'start' : 'end'
      const isSameActive = this.assistantSwipeOverlayTarget !== null &&
        this.assistantSwipeOverlayTarget.id === assistantId &&
        this.assistantSwipeOverlaySide === side
      if (!isSameActive) {
        if (!this.syncAssistantSwipeOverlayMetrics(assistantId)) {
          return
        }
        if (this.assistantSwipeAnimTimerId !== -1) {
          clearTimeout(this.assistantSwipeAnimTimerId)
          this.assistantSwipeAnimTimerId = -1
        }
        const startX = side === 'start'
          ? -Index.ASSISTANT_SWIPE_ACTION_WIDTH - 8
          : this.assistantHostWidthVp + 8
        const targetX = side === 'start'
          ? this.getExpandedAssistantsLeadingPadding()
          : Math.max(0, this.assistantHostWidthVp - this.getAssistantsCardHorizontalPadding() -
            Index.ASSISTANT_SWIPE_ACTION_WIDTH)
        this.assistantSwipeOverlayTarget = assistant
        this.assistantSwipeOverlaySide = side
        this.assistantSwipeOverlayTranslateX = startX
        this.assistantSwipeOverlayOpacity = 1
        this.assistantSwipeAnimTimerId = setTimeout((): void => {
          this.assistantSwipeAnimTimerId = -1
          if (this.assistantSwipeOverlayTarget === null ||
            this.assistantSwipeOverlayTarget.id !== assistantId ||
            this.assistantSwipeOverlaySide !== side) {
            return
          }
          try {
            this.getUIContext().animateTo({ duration: 280, curve: Curve.EaseOut }, (): void => {
              this.assistantSwipeOverlayTranslateX = targetX
            })
          } catch (_error) {
            this.assistantSwipeOverlayTranslateX = targetX
          }
        }, 16)
        return
      }
      this.syncAssistantSwipeOverlayMetrics(assistantId)
      const absOffset = Math.abs(offset)
      const absPrev = Math.abs(previousOffset)
      if (absOffset < absPrev && absOffset < 48) {
        this.assistantSwipeOverlayOpacity = Math.max(0, Math.min(1, (absOffset - 6) / 42))
      } else if (absOffset >= 48 && this.assistantSwipeOverlayOpacity < 1) {
        this.assistantSwipeOverlayOpacity = 1
      }
      return
    }
    if (Math.abs(offset) <= 6 &&
      this.assistantSwipeOverlayTarget !== null &&
      this.assistantSwipeOverlayTarget.id === assistantId) {
      this.clearAssistantSwipeOverlay()
    }
  }

  @Builder
  private AssistantSwipePlaceholder() {
    Row()
      .width(Index.ASSISTANT_SWIPE_ACTION_WIDTH + Index.ASSISTANT_SWIPE_ACTION_GAP)
      .height('100%')
      .backgroundColor(Color.Transparent)
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  private AssistantStartSwipeAction(assistant: Assistant) {
    if (this.isExpandedLayout()) {
      this.AssistantSwipePlaceholder()
    } else {
      this.AssistantStartSwipePanel(assistant)
    }
  }

  @Builder
  private AssistantEndSwipeAction(assistant: Assistant) {
    if (this.isExpandedLayout()) {
      this.AssistantSwipePlaceholder()
    } else {
      this.AssistantEndSwipePanel(assistant)
    }
  }

  @Builder
  private AssistantSwipeOverlayButton() {
    if (this.isExpandedLayout() && this.assistantSwipeOverlayTarget !== null) {
      Column() {
        if (this.assistantSwipeOverlaySide === 'start') {
          this.AssistantSwipeButton($r('sys.symbol.square_and_pencil'), $r('app.string.edit_assistant_short'),
            this.themePrimary, (): void => {
              const target = this.assistantSwipeOverlayTarget
              this.clearAssistantSwipeOverlay()
              this.assistantListScroller.closeAllSwipeActions()
              if (target !== null) {
                this.openAssistantEditor(target)
              }
            })
        } else {
          this.AssistantSwipeButton($r('sys.symbol.trash'), $r('app.string.delete'), '#EF4444', (): void => {
            const target = this.assistantSwipeOverlayTarget
            this.clearAssistantSwipeOverlay()
            this.assistantListScroller.closeAllSwipeActions()
            if (target !== null) {
              this.deleteAssistantFromTab(target)
            }
          }, OperationIconKind.DELETE,
            this.assistantSwipeOverlayTarget !== null &&
              this.assistantDeleteSwipeActiveId === this.assistantSwipeOverlayTarget.id
              ? this.assistantDeleteSwipePlayTick : 0)
        }
      }
      .width(Index.ASSISTANT_SWIPE_ACTION_WIDTH)
      .height(this.assistantSwipeOverlayHeight)
      .clip(false)
      .opacity(this.assistantSwipeOverlayOpacity)
      .position({ x: 0, y: this.assistantSwipeOverlayTopY })
      .translate({ x: this.assistantSwipeOverlayTranslateX })
      .zIndex(8)
    }
  }

  @Builder
  private AssistantsTabContent() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      HdsNavigation() {
        Column() {
          this.AssistantsList()
        }
        .width('100%')
        .height('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.pageBackgroundColor)
      .titleBar(this.getAssistantsTitleBarOptions())
      .titleMode(HdsNavigationTitleMode.MINI)
      .systemBarStyle(
        { statusBarContentColor: getHdsStatusBarContentColor() },
        { statusBarContentColor: getHdsStatusBarContentColor() }
      )
      .hideBackButton(true)
      .hideToolBar(true)
      .mode(NavigationMode.Stack)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])

      this.AssistantSwipeOverlayButton()

      if (this.isExpandedLayout()) {
        this.AssistantFloatingActionButton()
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .onAreaChange((_oldArea: Area, newArea: Area): void => {
      const y = Number(newArea.globalPosition.y)
      const width = Number(newArea.width)
      if (Number.isFinite(y)) {
        this.assistantHostWindowY = y
      }
      if (Number.isFinite(width) && width > 0) {
        this.assistantHostWidthVp = width
      }
    })
  }

  @Builder
  AssistantsTab() {
    this.AssistantsTabContent()
  }

  @Builder
  ExpandedAssistantsTab() {
    Column() {
      this.AssistantsTabContent()
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(this.pageBackgroundColor)
  }

  private getKnowledgeTabBottomSpacerHeight(): number {
    return this.isExpandedLayout()
      ? INDEX_NEW_CHAT_FAB_STACK_HEIGHT + INDEX_NEW_CHAT_FAB_BOTTOM_SPACING
      : this.getCompactTabsBottomInset() + 12
  }

  private requestKnowledgeUpload(): void {
    this.knowledgeUploadRequestTick += 1
  }

  private requestKnowledgeEmailImport(): void {
    this.knowledgeEmailImportRequestTick += 1
  }

  private requestKnowledgeRefresh(): void {
    this.knowledgeRefreshRequestTick += 1
  }

  @Builder
  private KnowledgeImportMenu() {
    Menu() {
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.envelope')),
        content: $r('app.string.knowledge_import_email')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => {
          this.showKnowledgeImportMenu = false
          this.requestKnowledgeEmailImport()
        })

      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.folder')),
        content: $r('app.string.knowledge_import_local')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => {
          this.showKnowledgeImportMenu = false
          this.requestKnowledgeUpload()
        })
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  private showKnowledgeUsageInfo(): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.tab_knowledge'),
      backgroundColor: Color.Transparent,
      backgroundBlurStyle: BlurStyle.NONE,
      systemMaterial: createAppImmersiveMaterial(),
      message: $r('app.string.knowledge_usage_message'),
      primaryButton: {
        value: $r('app.string.knowledge_usage_acknowledge'),
        action: () => {
        }
      }
    })
  }

  private openKnowledgeEmbeddingSelector(): void {
    this.showKnowledgeEmbeddingSheet = true
    this.loadKnowledgeEmbeddingOptions()
  }

  private refreshKnowledgeEmbeddingSelection(): void {
    this.performRefreshKnowledgeEmbeddingSelection().catch((error: Object): void => {
      console.warn('Index', `[refreshKnowledgeEmbeddingSelection] Failed: ${JSON.stringify(error)}`)
    })
  }

  private async performRefreshKnowledgeEmbeddingSelection(): Promise<void> {
    const embeddingService = getKnowledgeEmbeddingService()
    await embeddingService.initialize()
    this.knowledgeEmbeddingSelection = embeddingService.getSelection()
  }

  private loadKnowledgeEmbeddingOptions(): void {
    this.performLoadKnowledgeEmbeddingOptions().catch((error: Object): void => {
      console.error('Index', `[loadKnowledgeEmbeddingOptions] Failed: ${JSON.stringify(error)}`)
      this.knowledgeEmbeddingLoading = false
      this.showIndexSnack(
        pickLocalizedText('加载向量模型失败', 'Failed to load embedding models'),
        2400,
        SnackBarTone.ERROR
      )
    })
  }

  private async performLoadKnowledgeEmbeddingOptions(): Promise<void> {
    this.knowledgeEmbeddingLoading = true
    const embeddingService = getKnowledgeEmbeddingService()
    await embeddingService.initialize()
    this.knowledgeEmbeddingSelection = embeddingService.getSelection()
    const providers = await this.providerViewModel.loadProviders()
    this.knowledgeEmbeddingProviders = this.buildKnowledgeEmbeddingProviderProjection(providers)
    this.knowledgeEmbeddingLoading = false
  }

  private buildKnowledgeEmbeddingProviderProjection(providers: ModelProvider[]): ModelProvider[] {
    const projectedProviders: ModelProvider[] = []
    for (let index = 0; index < providers.length; index++) {
      const provider = providers[index]
      if (provider.apiStyle !== ApiStyle.OPENAI ||
        provider.type === ProviderType.AZURE ||
        provider.baseUrl.trim() === '') {
        continue
      }
      const likelyEmbeddingModels: ModelInfo[] = []
      const otherModels: ModelInfo[] = []
      for (let modelIndex = 0; modelIndex < provider.models.length; modelIndex++) {
        const model = provider.models[modelIndex]
        if (!model.isEnabled) {
          continue
        }
        if (model.modelType === ModelType.EMBEDDING || this.isLikelyEmbeddingModel(model)) {
          likelyEmbeddingModels.push(model)
        } else {
          otherModels.push(model)
        }
      }
      if (likelyEmbeddingModels.length === 0 && otherModels.length === 0) {
        continue
      }

      const projected = new ModelProvider(
        provider.id,
        provider.name,
        provider.type,
        provider.iconSymbol,
        provider.brandColor,
        provider.baseUrl,
        provider.apiStyle
      )
      this.providerViewModel.syncProviderProperties(projected, provider)
      projected.models = likelyEmbeddingModels.concat(otherModels)
      projectedProviders.push(projected)
    }
    return projectedProviders
  }

  private isLikelyEmbeddingModel(model: ModelInfo): boolean {
    const identity = `${model.id} ${model.name}`.toLowerCase()
    const markers: string[] = [
      'embedding',
      'embed',
      'bge',
      'm3e',
      'mxbai',
      'nomic',
      'jina',
      'gte-',
      '/gte',
      'e5-',
      '/e5'
    ]
    for (let index = 0; index < markers.length; index++) {
      if (identity.includes(markers[index])) {
        return true
      }
    }
    return false
  }

  // ===================== 重排序模型 =====================

  private openKnowledgeRerankSelector(): void {
    this.showKnowledgeRerankSheet = true
    this.loadKnowledgeRerankOptions()
  }

  private refreshKnowledgeRerankSelection(): void {
    this.performRefreshKnowledgeRerankSelection().catch((error: Object): void => {
      console.warn('Index', `[refreshKnowledgeRerankSelection] Failed: ${JSON.stringify(error)}`)
    })
  }

  private async performRefreshKnowledgeRerankSelection(): Promise<void> {
    const rerankService = getKnowledgeRerankService()
    await rerankService.initialize()
    this.knowledgeRerankSelection = rerankService.getSelection()
  }

  private loadKnowledgeRerankOptions(): void {
    this.performLoadKnowledgeRerankOptions().catch((error: Object): void => {
      console.error('Index', `[loadKnowledgeRerankOptions] Failed: ${JSON.stringify(error)}`)
      this.knowledgeRerankLoading = false
      this.showIndexSnack(
        pickLocalizedText('加载重排序模型失败', 'Failed to load rerank models'),
        2400,
        SnackBarTone.ERROR
      )
    })
  }

  private async performLoadKnowledgeRerankOptions(): Promise<void> {
    this.knowledgeRerankLoading = true
    const rerankService = getKnowledgeRerankService()
    await rerankService.initialize()
    this.knowledgeRerankSelection = rerankService.getSelection()
    const providers = await this.providerViewModel.loadProviders()
    this.knowledgeRerankProviders = this.buildKnowledgeRerankProviderProjection(providers)
    this.knowledgeRerankLoading = false
  }

  // 与向量模型选择器同样的投影方式：疑似 Rerank 的模型排在前面，
  // 其余模型仍然可选，避免服务商命名不规范时选不到。
  private buildKnowledgeRerankProviderProjection(providers: ModelProvider[]): ModelProvider[] {
    const projectedProviders: ModelProvider[] = []
    for (let index = 0; index < providers.length; index++) {
      const provider = providers[index]
      if (provider.apiStyle !== ApiStyle.OPENAI ||
        provider.type === ProviderType.AZURE ||
        provider.baseUrl.trim() === '') {
        continue
      }
      const likelyRerankModels: ModelInfo[] = []
      const otherModels: ModelInfo[] = []
      for (let modelIndex = 0; modelIndex < provider.models.length; modelIndex++) {
        const model = provider.models[modelIndex]
        if (!model.isEnabled) {
          continue
        }
        if (this.isLikelyRerankModel(model)) {
          likelyRerankModels.push(model)
        } else {
          otherModels.push(model)
        }
      }
      if (likelyRerankModels.length === 0 && otherModels.length === 0) {
        continue
      }

      const projected = new ModelProvider(
        provider.id,
        provider.name,
        provider.type,
        provider.iconSymbol,
        provider.brandColor,
        provider.baseUrl,
        provider.apiStyle
      )
      this.providerViewModel.syncProviderProperties(projected, provider)
      projected.models = likelyRerankModels.concat(otherModels)
      projectedProviders.push(projected)
    }
    return projectedProviders
  }

  private isLikelyRerankModel(model: ModelInfo): boolean {
    const identity = `${model.id} ${model.name}`.toLowerCase()
    const markers: string[] = [
      'rerank',
      're-rank',
      'reranker',
      'cross-encoder'
    ]
    for (let index = 0; index < markers.length; index++) {
      if (identity.includes(markers[index])) {
        return true
      }
    }
    return false
  }

  private selectApiKnowledgeRerank(providerId: string, modelId: string, modelName: string): void {
    let provider: ModelProvider | null = null
    for (let index = 0; index < this.knowledgeRerankProviders.length; index++) {
      if (this.knowledgeRerankProviders[index].id === providerId) {
        provider = this.knowledgeRerankProviders[index]
        break
      }
    }
    if (provider === null) {
      this.showIndexSnack(
        pickLocalizedText('未找到所选服务商', 'The selected provider was not found'),
        2400,
        SnackBarTone.ERROR
      )
      return
    }
    const selection = new KnowledgeRerankSelection(
      provider.id,
      provider.name,
      modelId,
      modelName,
      buildKnowledgeRerankEndpointFingerprint(
        provider.baseUrl,
        provider.apiPath,
        provider.customHeadersJson
      )
    )
    this.applyKnowledgeRerankSelection(selection)
  }

  private applyKnowledgeRerankSelection(selection: KnowledgeRerankSelection): void {
    if (this.knowledgeRerankApplying) {
      return
    }
    this.performApplyKnowledgeRerankSelection(selection).catch((error: Object): void => {
      const message: string = error instanceof Error && error.message.trim() !== ''
        ? error.message
        : pickLocalizedText('切换重排序模型失败', 'Failed to switch rerank model')
      console.error('Index', `[applyKnowledgeRerankSelection] Failed: ${JSON.stringify(error)}`)
      this.knowledgeRerankApplying = false
      this.showIndexSnack(message, 3600, SnackBarTone.ERROR)
    })
  }

  // 重排序只影响召回之后的排序，不涉及任何索引重建，因此切换后立即生效
  private async performApplyKnowledgeRerankSelection(
    selection: KnowledgeRerankSelection
  ): Promise<void> {
    this.knowledgeRerankApplying = true
    let changed = false
    try {
      changed = await getKnowledgeRerankService().applySelection(selection)
    } finally {
      this.knowledgeRerankSelection = getKnowledgeRerankService().getSelection()
      this.knowledgeRerankApplying = false
    }
    this.showKnowledgeRerankSheet = false

    if (!changed) {
      this.showIndexSnack(
        pickLocalizedText('重排序设置未变化', 'The rerank setting is unchanged'),
        2400,
        SnackBarTone.SUCCESS
      )
      return
    }
    this.showIndexSnack(
      selection.isEnabled()
        ? pickLocalizedText(
          `已启用重排序：${selection.displayName()}`,
          `Reranking enabled: ${selection.displayName()}`
        )
        : pickLocalizedText('已关闭重排序', 'Reranking disabled'),
      2800,
      SnackBarTone.SUCCESS
    )
  }

  // ===================== 向量模型 =====================

  private selectLocalKnowledgeEmbedding(): void {
    this.applyKnowledgeEmbeddingSelection(KnowledgeEmbeddingSelection.createLocal())
  }

  private selectApiKnowledgeEmbedding(providerId: string, modelId: string, modelName: string): void {
    let provider: ModelProvider | null = null
    for (let index = 0; index < this.knowledgeEmbeddingProviders.length; index++) {
      if (this.knowledgeEmbeddingProviders[index].id === providerId) {
        provider = this.knowledgeEmbeddingProviders[index]
        break
      }
    }
    if (provider === null) {
      this.showIndexSnack(
        pickLocalizedText('未找到所选服务商', 'The selected provider was not found'),
        2400,
        SnackBarTone.ERROR
      )
      return
    }
    const selection = new KnowledgeEmbeddingSelection(
      KnowledgeEmbeddingBackend.API,
      provider.id,
      provider.name,
      modelId,
      modelName,
      buildKnowledgeEmbeddingEndpointFingerprint(
        provider.baseUrl,
        provider.apiPath,
        provider.customHeadersJson
      )
    )
    this.applyKnowledgeEmbeddingSelection(selection)
  }

  private applyKnowledgeEmbeddingSelection(selection: KnowledgeEmbeddingSelection): void {
    if (this.knowledgeEmbeddingApplying) {
      return
    }
    this.performApplyKnowledgeEmbeddingSelection(selection).catch((error: Object): void => {
      const message: string = error instanceof Error && error.message.trim() !== ''
        ? error.message
        : pickLocalizedText('切换向量模型失败', 'Failed to switch embedding model')
      console.error('Index', `[applyKnowledgeEmbeddingSelection] Failed: ${JSON.stringify(error)}`)
      this.knowledgeEmbeddingApplying = false
      this.showIndexSnack(message, 3600, SnackBarTone.ERROR)
    })
  }

  private async performApplyKnowledgeEmbeddingSelection(
    selection: KnowledgeEmbeddingSelection
  ): Promise<void> {
    this.knowledgeEmbeddingApplying = true
    const result: KnowledgeEmbeddingMigrationResult =
      await ServiceRegistry.knowledgeDocuments().switchEmbeddingSelection(selection)
    this.knowledgeEmbeddingSelection = getKnowledgeEmbeddingService().getSelection()
    this.knowledgeEmbeddingApplying = false
    this.showKnowledgeEmbeddingSheet = false

    if (!result.changed && !result.repaired) {
      this.showIndexSnack(
        pickLocalizedText('当前向量模型和索引均已就绪', 'The current embedding model and indexes are ready'),
        2600,
        SnackBarTone.SUCCESS
      )
      return
    }
    if (result.cancelled) {
      this.showIndexSnack(
        pickLocalizedText('向量重建已被新的任务替代',
          'The vector rebuild was superseded by a newer task'),
        3200
      )
      return
    }
    if (result.failedDocuments > 0) {
      const failureDetail = result.lastVectorMessage.trim() === ''
        ? ''
        : `；${result.lastVectorMessage}`
      this.showIndexSnack(
        pickLocalizedText(
          `${result.repaired ? '向量修复' : '向量模型已切换'}：` +
            `知识索引 ${result.keywordReadyDocuments}/${result.totalDocuments}，` +
            `语义向量 ${result.vectorReadyDocuments}/${result.totalDocuments}${failureDetail}`,
          `${result.repaired ? 'Vector repair' : 'Embedding model switched'}: ` +
            `knowledge index ${result.keywordReadyDocuments}/${result.totalDocuments}, ` +
            `semantic vectors ${result.vectorReadyDocuments}/${result.totalDocuments}${failureDetail}`
        ),
        4200,
        SnackBarTone.DEFAULT
      )
      return
    }
    if (result.totalDocuments > 0 && result.vectorReadyDocuments < result.totalDocuments) {
      const vectorDetail = result.lastVectorMessage.trim() === ''
        ? pickLocalizedText('未完成的文件继续使用关键词检索',
          'Files without vectors continue to use keyword retrieval')
        : result.lastVectorMessage
      this.showIndexSnack(
        pickLocalizedText(
          `${result.repaired ? '向量修复' : '向量模型已切换'}：` +
            `知识索引 ${result.keywordReadyDocuments}/${result.totalDocuments}，` +
            `语义向量 ${result.vectorReadyDocuments}/${result.totalDocuments}；${vectorDetail}`,
          `${result.repaired ? 'Vector repair' : 'Embedding model switched'}: ` +
            `knowledge index ${result.keywordReadyDocuments}/${result.totalDocuments}, ` +
            `semantic vectors ${result.vectorReadyDocuments}/${result.totalDocuments}; ${vectorDetail}`
        ),
        4600,
        SnackBarTone.DEFAULT
      )
      return
    }
    const successMessage: string = result.totalDocuments > 0
      ? pickLocalizedText(
        result.repaired
          ? `已修复 ${result.vectorReadyDocuments} 个文件的知识索引与语义向量`
          : `已切换向量模型：${result.vectorReadyDocuments} 个文件的知识索引与语义向量均已就绪`,
        result.repaired
          ? `Repaired knowledge indexes and semantic vectors for ${result.vectorReadyDocuments} file(s)`
          : `Embedding model switched: knowledge indexes and semantic vectors are ready for ` +
            `${result.vectorReadyDocuments} file(s)`
      )
      : pickLocalizedText('已切换向量模型', 'Embedding model switched')
    this.showIndexSnack(successMessage, 3000, SnackBarTone.SUCCESS)
  }

  @Builder
  private KnowledgeEmbeddingSheetBuilder() {
    KnowledgeEmbeddingSelectSheetContent({
      providers: this.knowledgeEmbeddingProviders,
      currentSelection: this.knowledgeEmbeddingSelection,
      isLoading: this.knowledgeEmbeddingLoading,
      isApplying: this.knowledgeEmbeddingApplying,
      onSelectLocal: (): void => {
        this.selectLocalKnowledgeEmbedding()
      },
      onSelectApi: (providerId: string, modelId: string, modelName: string): void => {
        this.selectApiKnowledgeEmbedding(providerId, modelId, modelName)
      },
      onClose: (): void => {
        if (!this.knowledgeEmbeddingApplying) {
          this.showKnowledgeEmbeddingSheet = false
        }
      }
    })
  }

  @Builder
  private KnowledgeRerankSheetBuilder() {
    KnowledgeRerankSelectSheetContent({
      providers: this.knowledgeRerankProviders,
      currentSelection: this.knowledgeRerankSelection,
      isLoading: this.knowledgeRerankLoading,
      isApplying: this.knowledgeRerankApplying,
      onSelectNone: (): void => {
        this.applyKnowledgeRerankSelection(KnowledgeRerankSelection.createDisabled())
      },
      onSelectApi: (providerId: string, modelId: string, modelName: string): void => {
        this.selectApiKnowledgeRerank(providerId, modelId, modelName)
      },
      onClose: (): void => {
        if (!this.knowledgeRerankApplying) {
          this.showKnowledgeRerankSheet = false
        }
      }
    })
  }

  private getKnowledgeContentTopPadding(): number {
    return this.px2vp(this.topAvoidHeight) + Index.TAB_TITLE_BAR_HEIGHT
  }

  private knowledgeTrailingActionIcon(symbol: Resource, isLast: boolean): SymbolGlyphModifier {
    const icon = this.buildCompactChatTitleBarMenuIcon(symbol, $r('app.color.text_primary'))
    icon.onAreaChange((_previous: Area, area: Area): void => {
      const width = Number(area.width)
      const height = Number(area.height)
      const x = Number(area.globalPosition.x) + width / 2
      const y = Number(area.globalPosition.y) + height / 2
      if (width <= 0 || height <= 0 || !Number.isFinite(x) || !Number.isFinite(y)) return
      if (isLast) {
        this.knowledgeUsageIconX = x
        this.knowledgeActionCenterY = y
      } else {
        this.knowledgeUpdateIconX = x
      }
    })
    return icon
  }

  @Builder
  private ManuscriptKnowledgeHeaderActions() {
    Row({ space: 0 }) {
      ManuscriptTopArcButton({
        symbol: this.knowledgeEmbeddingSelection.isApi()
          ? $r('sys.symbol.square_stack_3d_fill') : $r('sys.symbol.square_stack_3d'),
        active: this.knowledgeEmbeddingSelection.isApi(),
        onTap: (): void => {
          this.openKnowledgeEmbeddingSelector()
        }
      })

      ManuscriptTopArcButton({
        symbol: this.knowledgeRerankSelection.isEnabled()
          ? $r('sys.symbol.ranking_fill') : $r('sys.symbol.ranking'),
        active: this.knowledgeRerankSelection.isEnabled(),
        onTap: (): void => {
          this.openKnowledgeRerankSelector()
        }
      })

      ManuscriptTopArcButton({
        symbol: $r('sys.symbol.doc_text_badge_leaf'),
        onTap: (): void => {
          this.requestKnowledgeRefresh()
        }
      })

      ManuscriptTopArcButton({
        symbol: $r('sys.symbol.info_circle'),
        onTap: (): void => {
          this.showKnowledgeUsageInfo()
        }
      })
    }
    .height(44)
    .alignItems(VerticalAlign.Center)
  }

  private getKnowledgeTitleMenuMaxCount(): number {
    if (!this.canShowThreePaneExpandedLayout()) {
      return 4
    }
    const listWidth = this.getExpandedKnowledgeListPaneWidth()
    if (listWidth >= 320) {
      return 4
    }
    if (listWidth >= 272) {
      return 3
    }
    return 2
  }

  private getKnowledgeTitleRightSafePadding(): number {
    if (!this.canShowThreePaneExpandedLayout()) {
      return this.getTabTitleHorizontalPadding()
    }
    return this.getTabTitleHorizontalPadding() + this.getKnowledgeTitleMenuMaxCount() * 48 + 4
  }

  private recordKnowledgeTrailingActionArea(area: Area, isLast: boolean): void {
    const width = Number(area.width)
    const height = Number(area.height)
    const x = Number(area.globalPosition.x) + width / 2
    const y = Number(area.globalPosition.y) + height / 2
    if (width <= 0 || height <= 0 || !Number.isFinite(x) || !Number.isFinite(y)) return
    if (isLast) {
      this.knowledgeUsageIconX = x
      this.knowledgeActionCenterY = y
    } else {
      this.knowledgeUpdateIconX = x
    }
  }

  @Builder
  private TitleActionSymbolButton(
    symbol: Resource,
    color: ResourceColor,
    label: ResourceStr,
    action: () => void
  ) {
    if (shouldUseWrappedMaterial()) {
      InteractiveMaterialButton({
        surfaceWidth: DRAWN_TITLE_ACTION_SIZE,
        surfaceHeight: DRAWN_TITLE_ACTION_SIZE,
        buttonType: ButtonType.Circle,
        materialColor: Color.Transparent,
        interactive: true,
        applyShadow: true,
        accessibilityLabel: label,
        onActivate: (): void => action()
      }) {
        SymbolGlyph(symbol)
          .fontSize(20)
          .fontColor([color])
      }
    } else {
      Button({ type: ButtonType.Circle, stateEffect: false }) {
        SymbolGlyph(symbol)
          .fontSize(20)
          .fontColor([color])
      }
      .width(DRAWN_TITLE_ACTION_SIZE)
      .height(DRAWN_TITLE_ACTION_SIZE)
      .padding(0)
      .backgroundColor(withColorAlpha(this.themePrimary, '12'))
      .borderRadius(DRAWN_TITLE_ACTION_SIZE / 2)
      .border({ width: 0.5, color: getAppUiState().isDarkMode ? '#40FFFFFF' : '#35FFFFFF' })
      .attributeModifier(new PlainNavigationButtonModifier())
      .accessibilityText(typeof label === 'string' ? label : '')
      .onClick((): void => action())
    }
  }

  @Builder
  private StandardKnowledgeHeaderActions() {
    Row({ space: 8 }) {
      TitleActionNavButton({
        iconKey: NavIconKey.EMBEDDING,
        active: this.knowledgeEmbeddingSelection.isApi(),
        busy: this.knowledgeEmbeddingApplying,
        playTick: this.embeddingIconPlayTick,
        label: pickLocalizedText('选择向量模型', 'Select embedding model'),
        onActivate: (): void => {
          this.embeddingIconPlayTick += 1
          this.openKnowledgeEmbeddingSelector()
        }
      })

      if (this.getKnowledgeTitleMenuMaxCount() >= 3) {
        TitleActionNavButton({
          iconKey: NavIconKey.RERANK,
          active: this.knowledgeRerankSelection.isEnabled(),
          busy: this.knowledgeRerankApplying,
          playTick: this.rerankIconPlayTick,
          label: pickLocalizedText('选择重排序模型', 'Select rerank model'),
          onActivate: (): void => {
            this.rerankIconPlayTick += 1
            this.openKnowledgeRerankSelector()
          }
        })
      }

      if (this.getKnowledgeTitleMenuMaxCount() >= 4) {
        Stack({ alignContent: Alignment.Center }) {
          TitleActionNavButton({
            iconKey: NavIconKey.REFRESH,
            active: false,
            busy: false,
            playTick: this.knowledgeRefreshIconPlayTick,
            label: pickLocalizedText('更新知识库', 'Update knowledge base'),
            onActivate: (): void => {
              this.knowledgeRefreshIconPlayTick += 1
              this.requestKnowledgeRefresh()
            }
          })
        }
        .width(DRAWN_TITLE_ACTION_SIZE)
        .height(DRAWN_TITLE_ACTION_SIZE)
        .clip(false)
        .onAreaChange((_previous: Area, area: Area): void => {
          this.recordKnowledgeTrailingActionArea(area, false)
        })

        Stack({ alignContent: Alignment.Center }) {
          TitleActionNavButton({
            iconKey: NavIconKey.INFO,
            active: false,
            busy: false,
            playTick: this.knowledgeInfoIconPlayTick,
            label: $r('app.string.knowledge_usage_label'),
            onActivate: (): void => {
              this.knowledgeInfoIconPlayTick += 1
              this.showKnowledgeUsageInfo()
            }
          })
        }
        .width(DRAWN_TITLE_ACTION_SIZE)
        .height(DRAWN_TITLE_ACTION_SIZE)
        .clip(false)
        .onAreaChange((_previous: Area, area: Area): void => {
          this.recordKnowledgeTrailingActionArea(area, true)
        })
      } else {
        Stack({ alignContent: Alignment.Center }) {
          this.TitleActionSymbolButton(
            $r('sys.symbol.more'),
            $r('app.color.text_primary'),
            pickLocalizedText('更多', 'More'),
            (): void => {
              this.showKnowledgeTitleOverflowMenu = true
            }
          )
        }
        .width(DRAWN_TITLE_ACTION_SIZE)
        .height(DRAWN_TITLE_ACTION_SIZE)
        .clip(false)
        .onAreaChange((_previous: Area, area: Area): void => {
          this.recordKnowledgeTrailingActionArea(area, true)
        })
      }
    }
    .height(DRAWN_TITLE_ACTION_SIZE)
    .alignItems(VerticalAlign.Center)
    .clip(false)
  }

  @Builder
  private KnowledgeTitleStackBuilder() {
    if (this.isManuscriptMode()) {
      Row() {
        Blank()
        this.ManuscriptKnowledgeHeaderActions()
      }
        .width('100%')
        .height(Index.TAB_TITLE_BAR_HEIGHT)
        .padding({
          left: this.getTabTitleHorizontalPadding(),
          right: this.getTabTitleHorizontalPadding()
        })
        .alignItems(VerticalAlign.Center)
        .translate({ y: Index.TAB_TITLE_VERTICAL_OFFSET })
    } else {
      Row({ space: 8 }) {
        Text($r('app.string.tab_knowledge'))
          .fontSize(Index.TAB_TITLE_FONT_SIZE)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .textAlign(TextAlign.Start)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        this.StandardKnowledgeHeaderActions()
      }
      .width('100%')
      .height(Index.TAB_TITLE_BAR_HEIGHT)
      .padding({
        left: this.getTabTitleHorizontalPadding() +
          (this.isExpandedLayout() ? this.getExpandedCollapsedSidebarGuardWidth() : 0),
        right: this.getTabTitleHorizontalPadding()
      })
      .alignItems(VerticalAlign.Center)
      .translate({ y: Index.TAB_TITLE_VERTICAL_OFFSET })
      .clip(false)
      .renderGroup(false)
    }
  }

  private getKnowledgeTitleBarOptions(): HdsNavigationTitleBarOptions {
    const options = new HdsTopNavigationBlurOptions()
    options.startPaddingVp = Index.TAB_TITLE_BAR_HORIZONTAL_PADDING
    options.endPaddingVp = Index.TAB_TITLE_BAR_HORIZONTAL_PADDING
    options.materialType = this.materialType
    options.materialLevel = this.materialLevel
    options.windowWidthVp = this.windowWidthVp
    options.windowHeightVp = this.windowHeightVp
    options.maskExtraHeightVp = 0
    options.blurEffectiveEndOffsetVp = getHdsTopNavigationBlurEffectiveEndOffset(this.windowWidthVp,
      this.windowHeightVp)
    options.menuMaxCount = 4
    options.menuItems = []
    options.stackBuilder = (): void => this.KnowledgeTitleStackBuilder()
    return buildHdsTopNavigationTitleBarOptions(options, this)
  }

  private getExpandedKnowledgeSplitBoundaryX(): number {
    return this.getExpandedCollapsedSidebarGuardWidth() + this.getExpandedKnowledgeListPaneWidth()
  }

  @Builder
  private KnowledgeTabScrollableContent(includeSplitTitleBar: boolean = false) {
    KnowledgeBasePanel({
      uploadRequestTick: this.knowledgeUploadRequestTick,
      emailImportRequestTick: this.knowledgeEmailImportRequestTick,
      refreshRequestTick: this.knowledgeRefreshRequestTick,
      listScroller: this.knowledgeScroller,
      topSpacerHeight: this.getKnowledgeContentTopPadding(),
      titleActionCenterY: this.knowledgeActionCenterY,
      titleActionPitch: this.knowledgeUsageIconX >= 0 && this.knowledgeUpdateIconX >= 0 ?
        Math.abs(this.knowledgeUsageIconX - this.knowledgeUpdateIconX) : 0,
      bottomSpacerHeight: this.getKnowledgeTabBottomSpacerHeight(),
      splitPreviewMode: this.canShowThreePaneExpandedLayout(),
      useCrossLayerSwipeUpdate: this.isExpandedLayout(),
      splitListPaneWidth: this.getExpandedKnowledgeListPaneWidth(),
      leadingInsetVp: this.isExpandedLayout() ? this.getExpandedCollapsedSidebarGuardWidth() : 0,
      splitTitleBarOptions: includeSplitTitleBar && this.canShowThreePaneExpandedLayout()
        ? this.getKnowledgeTitleBarOptions()
        : undefined
    })
  }

  @Builder
  KnowledgeTab() {
    HdsNavigation() {
      this.KnowledgeTabScrollableContent()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageBackgroundColor)
    .titleBar(this.getKnowledgeTitleBarOptions())
    .titleMode(HdsNavigationTitleMode.MINI)
    .systemBarStyle(
      { statusBarContentColor: getHdsStatusBarContentColor() },
      { statusBarContentColor: getHdsStatusBarContentColor() }
    )
    .hideBackButton(true)
    .hideToolBar(true)
    .mode(NavigationMode.Stack)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
  }

  @Builder
  private KnowledgeUploadFloatingActionButton() {
    Column() {
      if (this.isManuscriptMode()) {
        Button({ type: ButtonType.Circle, stateEffect: false }) {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(22)
            .fontColor([this.themePrimary])
        }
        .width(INDEX_NEW_CHAT_FAB_SIZE)
        .height(INDEX_NEW_CHAT_FAB_SIZE)
        .padding(0)
        .backgroundColor(this.themeSurface)
        .border({ width: 0.5, color: this.themeDivider })
        .onClick(() => {
          this.fabPressed = false
          this.showKnowledgeImportMenu = true
        })
      } else {
        InteractiveMaterialButton({
          surfaceWidth: INDEX_NEW_CHAT_FAB_SIZE,
          surfaceHeight: INDEX_NEW_CHAT_FAB_SIZE,
          buttonType: ButtonType.Circle,
          materialColor: Color.Transparent,
          interactive: true,
          applyShadow: true,
          accessibilityLabel: $r('app.string.knowledge_import_local'),
          onActivate: (): void => {
            this.fabPressed = false
            this.addIconPlayTick += 1
            this.showKnowledgeImportMenu = true
          }
        }) {
          NavIcon({
            iconKey: NavIconKey.ADD,
            iconSize: 24,
            active: true,
            playTick: this.addIconPlayTick
          })
        }
      }
    }
    .width(INDEX_NEW_CHAT_FAB_SIZE)
    .height(INDEX_NEW_CHAT_FAB_SIZE)
    .clip(false)
    .position({
      x: this.shouldPlaceFabOnLeft()
        ? this.getExpandedCollapsedSidebarGuardWidth()
        : (this.canShowThreePaneExpandedLayout() ? this.getExpandedKnowledgeSplitBoundaryX() : '100%'),
      y: '100%'
    })
    .translate({ x: this.getFabOffsetX(), y: this.getFabOffsetY() })
    .scale(getButtonScale(this.fabPressed))
    .animation({
      duration: 420,
      curve: curves.springMotion(0.75, 0.86)
    })
    .onTouch(createButtonTouchHandler((pressed: boolean) => {
      this.fabPressed = pressed
    }))
    .bindMenu(this.showKnowledgeImportMenu, this.KnowledgeImportMenu(), getAppMenuOptions({
      placement: this.shouldPlaceFabOnLeft() ? Placement.TopLeft : Placement.TopRight,
      offset: { x: 0, y: -8 },
      onDisappear: (): void => {
        this.showKnowledgeImportMenu = false
      }
    }))
  }

  @Builder
  private KnowledgeTitleOverflowMenu() {
    Menu() {
      if (this.getKnowledgeTitleMenuMaxCount() <= 2) {
        MenuItem({
          symbolStartIcon: createMenuSymbolIcon(
            this.knowledgeRerankSelection.isEnabled()
              ? $r('sys.symbol.ranking_fill')
              : $r('sys.symbol.ranking'),
            this.knowledgeRerankSelection.isEnabled()
              ? this.themePrimary
              : $r('app.color.text_primary')
          ),
          content: pickLocalizedText('选择重排序模型', 'Select rerank model')
        })
          .contentFont(APP_MENU_ITEM_FONT)
          .onClick((): void => {
            this.showKnowledgeTitleOverflowMenu = false
            this.openKnowledgeRerankSelector()
          })
      }
      if (this.getKnowledgeTitleMenuMaxCount() <= 3) {
        MenuItem({
          symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.doc_text_badge_leaf')),
          content: pickLocalizedText('更新知识库', 'Update knowledge base')
        })
          .contentFont(APP_MENU_ITEM_FONT)
          .onClick((): void => {
            this.showKnowledgeTitleOverflowMenu = false
            this.requestKnowledgeRefresh()
          })
        MenuItem({
          symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.info_circle')),
          content: $r('app.string.knowledge_usage_label')
        })
          .contentFont(APP_MENU_ITEM_FONT)
          .onClick((): void => {
            this.showKnowledgeTitleOverflowMenu = false
            this.showKnowledgeUsageInfo()
          })
      }
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  @Builder
  ExpandedKnowledgeTab() {
    Row() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Column() {
          if (this.canShowThreePaneExpandedLayout()) {
            this.KnowledgeTabScrollableContent(true)
          } else {
            this.KnowledgeTab()
          }
        }
        .width('100%')
        .height('100%')

        this.KnowledgeUploadFloatingActionButton()

        if (this.canShowThreePaneExpandedLayout() && !this.isManuscriptMode() &&
          this.getKnowledgeTitleMenuMaxCount() < 4) {
          Column()
            .width(1)
            .height(1)
            .position({
              x: Math.max(0, this.getExpandedKnowledgeSplitBoundaryX() - Index.TAB_TITLE_BAR_HORIZONTAL_PADDING - 20),
              y: this.px2vp(this.topAvoidHeight) + Index.TAB_TITLE_BAR_HEIGHT
            })
            .hitTestBehavior(HitTestMode.None)
            .bindMenu(
              this.showKnowledgeTitleOverflowMenu,
              this.KnowledgeTitleOverflowMenu(),
              getAppMenuOptions({
                placement: Placement.BottomRight,
                offset: { x: 20, y: 4 },
                onDisappear: (): void => {
                  this.showKnowledgeTitleOverflowMenu = false
                }
              })
            )
        }

        if (this.canShowThreePaneExpandedLayout()) {
          Column() {
            ExpandedPaneSplitter({
              accessibilityLabel: pickLocalizedText('拖动调整知识库列表宽度', 'Drag to resize knowledge list'),
              overlayMode: true,
              onResizeStart: (): void => this.handleSplitListSplitterDragStart(),
              onResizeDelta: (deltaX: number): void => this.handleSplitListSplitterDragDelta(deltaX),
              onResizeEnd: (): void => this.handleSplitListSplitterDragEnd(),
              onReset: (): void => this.resetExpandedSplitListWidth()
            })
          }
          .height('100%')
          .position({
            x: this.getExpandedKnowledgeSplitBoundaryX() - EXPANDED_PANE_SPLITTER_WIDTH_VP / 2,
            y: 0
          })
          .zIndex(10)
        }
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private AssistantsHeader() {
    if (this.isManuscriptMode()) {
      Column()
        .width('100%')
        .height(Index.TAB_TITLE_BAR_HEIGHT)
    } else {
      Row() {
        Text($r('app.string.assistant_manage_title'))
          .fontSize(Index.TAB_TITLE_FONT_SIZE)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .textAlign(TextAlign.Start)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        this.DittoHeaderEntryButton()
      }
      .width('100%')
      .height(Index.TAB_TITLE_BAR_HEIGHT)
      .padding({
        left: this.getTabTitleHorizontalPadding() +
          (this.isExpandedLayout() ? this.getExpandedCollapsedSidebarGuardWidth() : 0),
        right: this.getTabTitleHorizontalPadding()
      })
      .alignItems(VerticalAlign.Center)
      .translate({ y: Index.TAB_TITLE_VERTICAL_OFFSET })
      .clip(false)
      .renderGroup(false)
    }
  }

  private getDittoSpotlightWidth(): number {
    return this.dittoEntryButtonWidth > 0 ? this.dittoEntryButtonWidth : 98
  }

  private getDittoSpotlightHeight(): number {
    return this.dittoEntryButtonHeight > 0 ? this.dittoEntryButtonHeight : 38
  }

  private getDittoSpotlightX(): number {
    if (this.dittoEntryButtonWidth > 0) {
      return Math.max(0, this.dittoEntryButtonX - this.indexRootOriginX)
    }
    const w = this.windowWidthVp > 0 ? this.windowWidthVp : 360
    return Math.max(16, w - this.getTabTitleHorizontalPadding() - 98)
  }

  private getDittoSpotlightY(): number {
    if (this.dittoEntryButtonHeight > 0) {
      return Math.max(0, this.dittoEntryButtonY - this.indexRootOriginY)
    }
    return this.px2vp(this.topAvoidHeight) + Math.max(0, (Index.TAB_TITLE_BAR_HEIGHT - 38) / 2)
  }

  private getDittoSpotlightCardWidth(): number {
    const w = this.windowWidthVp > 0 ? this.windowWidthVp : 360
    return Math.min(264, Math.max(204, w - 32))
  }

  private getDittoSpotlightCardX(): number {
    const w = this.windowWidthVp > 0 ? this.windowWidthVp : 360
    const cardW = this.getDittoSpotlightCardWidth()
    const preferred = this.getDittoSpotlightX() + this.getDittoSpotlightWidth() - cardW
    return Math.max(16, Math.min(preferred, w - cardW - 16))
  }

  @Builder
  private DittoEntrySpotlightOverlay() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 全屏暗幕，仅突出右上角 Ditto 入口
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.isDarkMode ? '#BD000000' : '#A6000000')
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .onClick((): void => {
          this.dismissDittoEntryGuide()
        })

      // 柔和的聚光光晕圈
      Row()
        .width(this.getDittoSpotlightWidth() + 14)
        .height(this.getDittoSpotlightHeight() + 14)
        .borderRadius((this.getDittoSpotlightHeight() + 14) / 2)
        .backgroundColor('#2EFFFFFF')
        .border({ width: 1.5, color: '#B8FFFFFF' })
        .shadow({
          radius: 30,
          color: '#99FFB86C',
          offsetX: 0,
          offsetY: 0
        })
        .position({
          x: this.getDittoSpotlightX() - 7,
          y: this.getDittoSpotlightY() - 7
        })
        .hitTestBehavior(HitTestMode.None)

      // 唯一亮起的 Ditto 胶囊入口
      Stack({ alignContent: Alignment.TopEnd }) {
        Row({ space: 6 }) {
          DittoAvatar({
            avatarSize: 24,
            mood: 'happy',
            circle: true,
            animateOnAppear: true,
            blink: true,
            busy: this.dittoState.running
          })

          Image($r('app.media.ditto_wordmark_dusk'))
            .width(48)
            .height(18)
            .objectFit(ImageFit.Contain)
        }
        .width(this.getDittoSpotlightWidth())
        .height(this.getDittoSpotlightHeight())
        .padding({ left: 7, right: 10 })
        .borderRadius(this.getDittoSpotlightHeight() / 2)
        .backgroundColor(this.isDarkMode ? '#332C44' : '#FFFFFF')
        .border({ width: 1, color: this.isDarkMode ? '#70FFFFFF' : '#FFFFFFFF' })
        .shadow({
          radius: 22,
          color: '#7A000000',
          offsetX: 0,
          offsetY: 6
        })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)

        if (this.dittoState.newCardCount > 0) {
          Text(this.dittoState.newCardCount > 9 ? '9+' : `${this.dittoState.newCardCount}`)
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .fontColor('#22081A')
            .height(15)
            .constraintSize({ minWidth: 15 })
            .padding({ left: 4, right: 4 })
            .textAlign(TextAlign.Center)
            .borderRadius(8)
            .backgroundColor('#FF4F9A')
            .translate({ x: 3, y: -3 })
            .hitTestBehavior(HitTestMode.None)
        }
      }
      .width(this.getDittoSpotlightWidth())
      .height(this.getDittoSpotlightHeight())
      .clip(false)
      .position({
        x: this.getDittoSpotlightX(),
        y: this.getDittoSpotlightY()
      })
      .onClick((): void => {
        this.dismissDittoEntryGuide()
        this.openDittoEntry()
      })

      // 指向 Ditto 的小三角尖角
      Row()
        .width(12)
        .height(12)
        .rotate({ angle: 45 })
        .borderRadius(2)
        .backgroundColor(this.isDarkMode ? '#262232' : '#FFFFFF')
        .position({
          x: this.getDittoSpotlightX() + this.getDittoSpotlightWidth() / 2 - 6,
          y: this.getDittoSpotlightY() + this.getDittoSpotlightHeight() + 14
        })
        .hitTestBehavior(HitTestMode.None)

      // 引导提示气泡卡
      Row({ space: 10 }) {
        DittoAvatar({
          avatarSize: 30,
          mood: 'happy',
          circle: true,
          animateOnAppear: true,
          blink: true
        })

        Column({ space: 2 }) {
          Text(pickLocalizedText('点这里认识 Ditto', 'Tap here to meet Ditto'))
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(getAppUiState().themeTextPrimary)
            .maxLines(1)
          Text(pickLocalizedText('开启你的主动式 AI 关照、提醒与倒计时',
            'Try proactive AI care, reminders & timers'))
            .fontSize(11.5)
            .lineHeight(16)
            .fontColor(getAppUiState().themeTextSecondary)
            .maxLines(2)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(13)
          .fontColor([this.themePrimary])
      }
      .width(this.getDittoSpotlightCardWidth())
      .padding({ left: 13, right: 12, top: 12, bottom: 12 })
      .borderRadius(18)
      .backgroundColor(this.isDarkMode ? '#262232' : '#FFFFFF')
      .border({ width: 0.7, color: this.isDarkMode ? '#33FFFFFF' : '#14000000' })
      .shadow({
        radius: 26,
        color: '#66000000',
        offsetX: 0,
        offsetY: 10
      })
      .alignItems(VerticalAlign.Center)
      .position({
        x: this.getDittoSpotlightCardX(),
        y: this.getDittoSpotlightY() + this.getDittoSpotlightHeight() + 19
      })
      .onClick((): void => {
        this.dismissDittoEntryGuide()
        this.openDittoEntry()
      })
    }
    .width('100%')
    .height('100%')
    .zIndex(999)
    .transition(TransitionEffect.OPACITY.animation({ duration: 240, curve: Curve.EaseOut }))
  }

  @Builder
  private DittoHeaderEntryButton() {
    Stack({ alignContent: Alignment.TopEnd }) {
      InteractiveMaterialButton({
        surfaceWidth: 98,
        surfaceHeight: 38,
        buttonType: ButtonType.Capsule,
        cornerRadius: 19,
        materialColor: Color.Transparent,
        interactive: true,
        applyShadow: true,
        accessibilityLabel: 'Ditto',
        onActivate: (): void => {
          this.dismissDittoEntryGuide()
          this.openDittoEntry()
        }
      }) {
        Row({ space: 6 }) {
          DittoAvatar({
            avatarSize: 24,
            mood: this.dittoState.running ? 'happy' : 'awake',
            circle: true,
            busy: this.dittoState.running
          })

          Image($r('app.media.ditto_wordmark_dusk'))
            .width(48)
            .height(18)
            .objectFit(ImageFit.Contain)
        }
        .padding({ left: 7, right: 10 })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
      }

      if (this.dittoState.newCardCount > 0) {
        Text(this.dittoState.newCardCount > 9 ? '9+' : `${this.dittoState.newCardCount}`)
          .fontSize(9)
          .fontWeight(FontWeight.Bold)
          .fontColor('#22081A')
          .height(15)
          .constraintSize({ minWidth: 15 })
          .padding({ left: 4, right: 4 })
          .textAlign(TextAlign.Center)
          .borderRadius(8)
          .backgroundColor('#FF4F9A')
          .translate({ x: 3, y: -3 })
          .hitTestBehavior(HitTestMode.None)
          .transition(TransitionEffect.scale({ x: 0, y: 0 }).animation({ duration: 320, curve: Curve.Friction }))
      }
    }
    .width(98)
    .height(38)
    .clip(false)
    .onAreaChange((_oldArea: Area, newArea: Area): void => {
      const bx = Number(newArea.globalPosition.x)
      const by = Number(newArea.globalPosition.y)
      const bw = Number(newArea.width)
      const bh = Number(newArea.height)
      if (Number.isFinite(bx) && Number.isFinite(by) && Number.isFinite(bw) && Number.isFinite(bh) && bw > 0 && bh > 0) {
        if (Math.abs(bx - this.dittoEntryButtonX) > 0.5) {
          this.dittoEntryButtonX = bx
        }
        if (Math.abs(by - this.dittoEntryButtonY) > 0.5) {
          this.dittoEntryButtonY = by
        }
        if (Math.abs(bw - this.dittoEntryButtonWidth) > 0.5) {
          this.dittoEntryButtonWidth = bw
        }
        if (Math.abs(bh - this.dittoEntryButtonHeight) > 0.5) {
          this.dittoEntryButtonHeight = bh
        }
      }
    })
  }

  @Builder
  private AssistantStatusBadge(label: ResourceStr, color: ResourceColor) {
    Row({ space: 4 }) {
      Circle()
        .width(6)
        .height(6)
        .fill(color)
      Text(label)
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.themePrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .height(21)
    .padding({ left: 7, right: 8 })
    .backgroundColor(getAppUiState().themePrimaryLight)
    .borderRadius(10.5)
    .border({ width: 0.6, color: withColorAlpha(this.themePrimary, '33') })
  }

  @Builder
  private AssistantsList() {
    if (this.assistants.length === 0) {
      if (this.isManuscriptMode()) {
        List({ scroller: this.assistantListScroller }) {
          ListItem() {
            Column()
              .height(this.getAssistantsContentTopPadding())
          }
          .focusable(false)
          .selectable(false)

          ListItem() {
            ManuscriptPageTitle({
              title: $r('app.string.assistant_manage_title'),
              subtitle: pickLocalizedText('助手名录', 'ASSISTANT CATALOGUE')
            })
          }
          .focusable(false)
          .selectable(false)

          ListItem() {
            Column({ space: 10 }) {
              Text('❦')
                .fontFamily(MANUSCRIPT_HEADING_FONT)
                .fontSize(22)
                .fontColor(getAppUiState().isDarkMode ? '#C99A52' : '#B68235')

              Text($r('app.string.loading'))
                .fontFamily(MANUSCRIPT_BODY_FONT)
                .fontSize(13)
                .fontStyle(FontStyle.Italic)
                .fontColor(getAppUiState().themeTextSecondary)
            }
            .width('100%')
            .height(180)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
          }
          .focusable(false)
          .selectable(false)

          ListItem() {
            Column()
              .height(this.getAssistantTabBottomSpacerHeight())
          }
          .focusable(false)
          .selectable(false)
        }
        .width('100%')
        .height(0)
        .layoutWeight(1)
        .padding({ left: 32, right: 32 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      } else {
        Column() {
          IndexEmptyStateCard({
            icon: $r('sys.symbol.person'),
            title: $r('app.string.assistant_manage_title'),
            description: $r('app.string.loading')
          })
        }
        .width('100%')
        .layoutWeight(1)
      }
    } else {
      List({ space: 0, scroller: this.assistantListScroller }) {
        ListItem() {
          Column()
            .height(this.getAssistantsContentTopPadding())
        }
        .focusable(false)
        .selectable(false)

        if (this.isManuscriptMode()) {
          ListItem() {
            Column() {
              ManuscriptPageTitle({
                title: $r('app.string.assistant_manage_title'),
                subtitle: pickLocalizedText('助手名录', 'ASSISTANT CATALOGUE')
              })
            }
            .width('100%')
            .padding({
              left: this.getAssistantsRowLeadingPadding(),
              right: this.getAssistantsRowTrailingPadding()
            })
          }
          .focusable(false)
          .selectable(false)
        }

        ListItem() {
          Column() {
            this.AssistantSectionHeader($r('app.string.assistant_current_section'), true)
          }
          .width('100%')
          .padding({
            left: this.getAssistantsRowLeadingPadding(),
            right: this.getAssistantsRowTrailingPadding()
          })
        }
        .focusable(false)
        .selectable(false)

        ForEach([this.getWorkspaceCurrentAssistant()], (assistant: Assistant) => {
          ListItem({ style: ListItemStyle.NONE }) {
            Column() {
              this.AssistantJumpCard(assistant, true)
            }
            .width('100%')
            .padding({
              left: this.getAssistantsRowLeadingPadding(),
              right: this.getAssistantsRowTrailingPadding()
            })
          }
          .onAreaChange((_oldArea: Area, newArea: Area): void => {
            this.recordAssistantRowBounds(assistant.id, newArea)
          })
          .swipeAction({
            start: this.AssistantStartSwipeAction(assistant),
            end: this.canDeleteAssistant(assistant) ? {
              builder: () => {
                this.AssistantEndSwipeAction(assistant)
              }
            } : undefined,
            onOffsetChange: (offset: number): void => {
              this.handleAssistantSwipeOffsetChange(assistant, offset)
            }
          })
          .margin({ bottom: this.isManuscriptMode() ? 0 : 10 })
          .borderRadius(this.isManuscriptMode() ? 0 : LIST_MATERIAL_CARD_RADIUS)
          .clip(false)
        }, (assistant: Assistant) => this.getAssistantRenderKey(assistant))

        if (this.hasOtherAssistantsForWorkspace()) {
          ListItem() {
            Column() {
              this.AssistantSectionHeader($r('app.string.assistant_others_section'))
            }
            .width('100%')
            .padding({
              left: this.getAssistantsRowLeadingPadding(),
              right: this.getAssistantsRowTrailingPadding()
            })
          }
          .focusable(false)
          .selectable(false)
        }

        ForEach(this.getOtherAssistantsForWorkspace(), (assistant: Assistant) => {
          ListItem({ style: ListItemStyle.NONE }) {
            Column() {
              this.AssistantJumpCard(assistant, false)
            }
            .width('100%')
            .padding({
              left: this.getAssistantsRowLeadingPadding(),
              right: this.getAssistantsRowTrailingPadding()
            })
          }
          .onAreaChange((_oldArea: Area, newArea: Area): void => {
            this.recordAssistantRowBounds(assistant.id, newArea)
          })
          .swipeAction({
            start: this.AssistantStartSwipeAction(assistant),
            end: this.canDeleteAssistant(assistant) ? {
              builder: () => {
                this.AssistantEndSwipeAction(assistant)
              }
            } : undefined,
            onOffsetChange: (offset: number): void => {
              this.handleAssistantSwipeOffsetChange(assistant, offset)
            }
          })
          .margin({ bottom: this.isManuscriptMode() ? 0 : 10 })
          .borderRadius(this.isManuscriptMode() ? 0 : LIST_MATERIAL_CARD_RADIUS)
          .clip(false)
        }, (assistant: Assistant) => this.getAssistantRenderKey(assistant))

        if (this.isManuscriptMode()) {
          ListItem() {
            Text('❦')
              .fontFamily(MANUSCRIPT_HEADING_FONT)
              .fontSize(18)
              .fontColor(getAppUiState().isDarkMode ? '#C99A52' : '#B68235')
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({
                left: this.isExpandedLayout() ? this.getExpandedCollapsedSidebarGuardWidth() : 0,
                top: 18,
                bottom: 12
              })
          }
          .focusable(false)
          .selectable(false)
        }

        ListItem() {
          Column()
            .height(this.getAssistantTabBottomSpacerHeight())
        }
        .focusable(false)
        .selectable(false)
      }
      .width('100%')
      .height(0)
      .layoutWeight(1)
      .padding({
        left: this.getAssistantsListContainerHorizontalPadding(),
        right: this.getAssistantsListContainerHorizontalPadding(),
        top: 0
      })
      .clip(false)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .cachedCount(4)
      .onDidScroll((): void => {
        if (this.assistantSwipeOverlayTarget !== null) {
          this.syncAssistantSwipeOverlayMetrics(this.assistantSwipeOverlayTarget.id)
        }
      })
    }
  }

  @Builder
  private AssistantSectionHeader(title: ResourceStr, isFirst: boolean = false) {
    Text(title)
      .fontFamily(this.isManuscriptMode() ? MANUSCRIPT_BODY_FONT : undefined)
      .fontSize(this.isManuscriptMode() ? 10 : 13)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.isManuscriptMode() ? (getAppUiState().isDarkMode ? '#D9B274' : '#8A6228') :
        $r('app.color.text_secondary'))
      .letterSpacing(this.isManuscriptMode() ? 1.4 : 0)
      .textCase(this.isManuscriptMode() ? TextCase.UpperCase : TextCase.Normal)
      .width('100%')
      .padding({
        left: this.isManuscriptMode() ? 4 : 0,
        right: this.isManuscriptMode() ? 4 : 0,
        top: this.isManuscriptMode() ? 14 : (isFirst ? 6 : 8),
        bottom: this.isManuscriptMode() ? 5 : 6
      })
  }

  private canDeleteAssistant(assistant: Assistant): boolean {
    return assistant.id !== DEFAULT_ASSISTANT_ID && !assistant.isDefault
  }

  @Builder
  private AssistantStartSwipePanel(assistant: Assistant) {
    Row() {
      this.AssistantSwipeButton($r('sys.symbol.square_and_pencil'), $r('app.string.edit_assistant_short'),
        this.themePrimary, (): void => {
          this.assistantListScroller.closeAllSwipeActions()
          this.openAssistantEditor(assistant)
        })
    }
    .width(Index.ASSISTANT_SWIPE_ACTION_WIDTH + Index.ASSISTANT_SWIPE_ACTION_GAP)
    .height('100%')
    .padding({
      right: Index.ASSISTANT_SWIPE_ACTION_GAP,
      top: this.isManuscriptMode() ? 6 : 0,
      bottom: this.isManuscriptMode() ? 6 : 0
    })
    .justifyContent(FlexAlign.Start)
    .alignItems(VerticalAlign.Center)
    .clip(false)
  }

  @Builder
  private AssistantEndSwipePanel(assistant: Assistant) {
    Row() {
      this.AssistantSwipeButton($r('sys.symbol.trash'), $r('app.string.delete'), '#EF4444', (): void => {
        this.assistantListScroller.closeAllSwipeActions()
        this.deleteAssistantFromTab(assistant)
      }, OperationIconKind.DELETE,
        this.assistantDeleteSwipeActiveId === assistant.id ? this.assistantDeleteSwipePlayTick : 0)
    }
    .width(Index.ASSISTANT_SWIPE_ACTION_WIDTH + Index.ASSISTANT_SWIPE_ACTION_GAP)
    .height('100%')
    .padding({
      left: Index.ASSISTANT_SWIPE_ACTION_GAP,
      top: this.isManuscriptMode() ? 6 : 0,
      bottom: this.isManuscriptMode() ? 6 : 0
    })
    .justifyContent(FlexAlign.End)
    .alignItems(VerticalAlign.Center)
    .clip(false)
  }

  @Builder
  private AssistantSwipeButton(symbol: Resource, label: ResourceStr, surfaceColor: string,
    onTap: () => void, operationKind?: OperationIconKind, playTick: number = 0) {
    Stack({ alignContent: Alignment.TopStart }) {
      ImmersiveButtonSurface({
        materialFactory: () => (createAppImmersiveMaterial({
          materialColor: surfaceColor,
          applyShadow: true,
          interactive: true,
          lightEffect: { color: undefined }
        })),
        fallbackShadow: true,
        cornerRadius: this.isManuscriptMode() ? 12 : LIST_MATERIAL_CARD_RADIUS
      }) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          Column({ space: 6 }) {
            if (operationKind !== undefined) {
              OperationIcon({
                kind: operationKind,
                iconSize: 22,
                white: true,
                playOnAppear: true,
                playTick: playTick
              })
            } else {
              SymbolGlyph(symbol)
                .fontSize(20)
                .fontColor([Color.White])
            }

            Text(label)
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .height('100%')
          .padding({ left: 6, right: 6 })
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .height('100%')
        .borderRadius(this.isManuscriptMode() ? 12 : LIST_MATERIAL_CARD_RADIUS)
        .backgroundColor(Color.Transparent)
        .padding(0)
        .onClick(() => {
          onTap()
        })
      }
    }
    .width(Index.ASSISTANT_SWIPE_ACTION_WIDTH)
    .height('100%')
    .clip(false)
  }

  @Builder
  private AssistantFloatingActionButton() {
    Stack({ alignContent: Alignment.TopStart }) {
      ImmersiveButtonSurface({
        materialFactory: () => (createAppImmersiveMaterial({
          materialColor: this.themePrimary,
          applyShadow: true,
          interactive: true,
          lightEffect: { color: undefined }
        })),
        fallbackShadow: false,
        cornerRadius: INDEX_NEW_CHAT_FAB_SIZE / 2
      }) {
        Button() {
          NavIcon({
            iconKey: NavIconKey.ADD,
            iconSize: 24,
            white: true,
            playTick: this.addIconPlayTick
          })
        }
        .width(INDEX_NEW_CHAT_FAB_SIZE)
        .height(INDEX_NEW_CHAT_FAB_SIZE)
        .borderRadius(INDEX_NEW_CHAT_FAB_SIZE / 2)
        .backgroundColor(Color.Transparent)
        .type(ButtonType.Circle)
        .stateEffect(false)
        .padding(0)
        .clip(false)
        .shadow(this.getFabShadow(this.fabPressed ? 20 : 14))
        .onTouch(createButtonTouchHandler((pressed: boolean) => {
          this.fabPressed = pressed
        }))
        .onClick(() => {
          this.fabPressed = false
          this.openAssistantManageForNew()
        })
      }
    }
    .width(INDEX_NEW_CHAT_FAB_SIZE)
    .height(INDEX_NEW_CHAT_FAB_SIZE)
    .position({
      x: this.shouldPlaceFabOnLeft() ? this.getExpandedCollapsedSidebarGuardWidth() : '100%',
      y: '100%'
    })
    .translate({ x: this.getFabOffsetX(), y: this.getFabOffsetY() })
    .scale(getButtonScale(this.fabPressed))
    .animation({
      duration: 420,
      curve: curves.springMotion(0.75, 0.86)
    })
    .clip(false)
  }

  private getAssistantOrdinal(assistant: Assistant): number {
    for (let index = 0; index < this.assistants.length; index++) {
      if (this.assistants[index].id === assistant.id) {
        return index + 1
      }
    }
    return 1
  }

  @Builder
  private ManuscriptAssistantAction(label: ResourceStr, primary: boolean, onTap: () => void) {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      Text(label)
        .fontFamily(MANUSCRIPT_BODY_FONT)
        .fontSize(10)
        .fontWeight(FontWeight.Medium)
        .fontColor(primary ? (getAppUiState().isDarkMode ? '#D9B274' : '#8A6228') :
          getAppUiState().themeTextSecondary)
        .letterSpacing(1)
        .textCase(TextCase.UpperCase)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .height(28)
    .padding({ left: 2, right: 2 })
    .backgroundColor(Color.Transparent)
    .borderRadius(0)
    .border({
      width: { bottom: primary ? 1 : 0 },
      color: getAppUiState().isDarkMode ? '#C99A52' : '#B68235'
    })
    .onClick(() => {
      onTap()
    })
  }

  @Builder
  private ManuscriptAssistantActions(assistant: Assistant) {
    Row({ space: 20 }) {
      this.ManuscriptAssistantAction($r('app.string.new_chat'), true, (): void => {
        this.openAssistantNewChat(assistant)
      })

      this.ManuscriptAssistantAction($r('app.string.assistant_view_chats'), false, (): void => {
        this.openAssistantSessions(assistant)
      })

      Blank()

      Button({ type: ButtonType.Normal, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.more'))
          .fontSize(16)
          .fontColor([getAppUiState().themeTextSecondary])
      }
      .width(36)
      .height(28)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .borderRadius(0)
      .bindMenu(this.AssistantCardMoreMenu(assistant), getAppMenuOptions({
        placement: Placement.BottomRight,
        offset: { x: 0, y: 8 }
      }))
    }
    .width('100%')
    .height(30)
    .padding({ left: 34 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private ManuscriptAssistantRow(assistant: Assistant) {
    Column({ space: 5 }) {
      Row({ space: 8 }) {
        Text(toRomanNumeral(this.getAssistantOrdinal(assistant)))
          .width(26)
          .fontFamily(MANUSCRIPT_HEADING_FONT)
          .fontSize(15)
          .fontWeight(600)
          .fontColor(getAppUiState().isDarkMode ? '#D9B274' : '#8A6228')
          .fontFeature('tnum')

        Text(assistant.name)
          .fontFamily(MANUSCRIPT_HEADING_FONT)
          .fontSize(19)
          .fontWeight(600)
          .fontColor(getAppUiState().themeTextPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '55%' })

        Column()
          .height(1)
          .border({
            width: { top: 1 },
            color: getAppUiState().isDarkMode ? '#4A463F' : '#C9C4BB',
            style: BorderStyle.Dotted
          })
          .layoutWeight(1)
          .constraintSize({ minWidth: 18 })

        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.message'))
            .fontSize(11)
            .fontColor([getAppUiState().themeTextTertiary])

          Text(this.getAssistantSessionCount(assistant.id).toString())
            .fontFamily(MANUSCRIPT_BODY_FONT)
            .fontSize(11.5)
            .fontColor(getAppUiState().themeTextTertiary)
            .fontFeature('tnum')
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        Text(this.getAssistantDefaultModelText(assistant))
          .fontFamily(MANUSCRIPT_BODY_FONT)
          .fontSize(12.5)
          .fontStyle(FontStyle.Italic)
          .fontColor(getAppUiState().themeTextSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        if (assistant.id === this.currentAssistantId) {
          Text($r('app.string.assistant_active_badge'))
            .fontFamily(MANUSCRIPT_BODY_FONT)
            .fontSize(9.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(getAppUiState().isDarkMode ? '#D9B274' : '#8A6228')
            .letterSpacing(1)
            .textCase(TextCase.UpperCase)
        } else {
          this.AssistantRelativeTimeText(this.getAssistantLastChatTimestamp(assistant.id))
        }
      }
      .width('100%')
      .padding({ left: 34 })
      .alignItems(VerticalAlign.Center)

      this.ManuscriptAssistantActions(assistant)
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 12, bottom: 8 })
    .backgroundColor(this.openingAssistantId === assistant.id ?
      (getAppUiState().isDarkMode ? '#33291B' : '#F5EDE0') : Color.Transparent)
    .border({
      width: {
        bottom: 0.5,
        left: assistant.id === this.currentAssistantId ? 2 : 0
      },
      color: assistant.id === this.currentAssistantId ? this.themePrimary : getAppUiState().themeDivider
    })
    .opacity(this.openingAssistantId === assistant.id ? 0.92 : 1)
    .animation({ duration: 180, curve: Curve.EaseOut })
    .onClick(() => {
      this.openAssistantSessions(assistant)
    })
  }

  @Builder
  private AssistantJumpCard(assistant: Assistant, featured: boolean = false) {
    if (this.isManuscriptMode()) {
      this.ManuscriptAssistantRow(assistant)
    } else {
      Column() {
        // 仅外层使用一层沉浸光感背板，内部全部使用高对比扁平元素，避免玻璃叠玻璃导致模糊不清晰。
        ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
          Column() {
            this.AssistantJumpCardContent(assistant, featured)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: featured ? 16 : 14, bottom: featured ? 15 : 14 })
          .backgroundColor(Color.Transparent)
          .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          .border({
            width: assistant.id === this.currentAssistantId ? 1 : 0,
            color: assistant.id === this.currentAssistantId ? withColorAlpha(this.themePrimary, '44') : Color.Transparent
          })
          .clip(false)
        }
      }
      .width('100%')
      .clip(false)
      .scale({
        x: this.openingAssistantId === assistant.id ? 0.985 : 1,
        y: this.openingAssistantId === assistant.id ? 0.985 : 1
      })
      .opacity(this.openingAssistantId === assistant.id ? 0.92 : 1)
      .animation({ duration: 180, curve: Curve.EaseOut })
      .onClick(() => {
        this.openAssistantSessions(assistant)
      })
    }
  }

  @Builder
  private AssistantJumpCardContent(assistant: Assistant, featured: boolean) {
    Column({ space: 12 }) {
      // 头部：头像 + 名称/当前标识/模型 + 右上角更多菜单
      Row({ space: 12 }) {
        this.AssistantAvatarBadge(assistant.avatarSymbol, this.getAssistantAvatarColor(assistant), featured ? 48 : 44,
          featured ? 15 : 14, featured ? 24 : 22, assistant.defaultProviderId, assistant.defaultModelId,
          assistant.defaultModelName)

        Column({ space: 5 }) {
          Row({ space: 7 }) {
            Text(assistant.name)
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(getAppUiState().themeTextPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: assistant.id === this.currentAssistantId ? '72%' : '100%' })

            if (assistant.id === this.currentAssistantId) {
              this.AssistantStatusBadge($r('app.string.assistant_active_badge'), this.getAssistantAccentColor(assistant))
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.AI_model'))
              .fontSize(12)
              .fontColor([this.themePrimary])
            Text(this.getAssistantDefaultModelText(assistant))
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(getAppUiState().themeTextSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Stack({ alignContent: Alignment.TopStart }) {
          ImmersiveButtonSurface({
            materialFactory: () => (createAppImmersiveMaterial({
              materialColor: Color.Transparent,
              applyShadow: false,
              interactive: true,
              lightEffect: { color: undefined }
            })),
            fallbackShadow: false,
            cornerRadius: 16
          }) {
            Button({ type: ButtonType.Circle, stateEffect: false }) {
              SymbolGlyph($r('sys.symbol.more'))
                .fontSize(16)
                .fontColor([getAppUiState().themeTextSecondary])
            }
            .width(32)
            .height(32)
            .padding(0)
            .borderRadius(16)
            .backgroundColor(Color.Transparent)
            .bindMenu(this.AssistantCardMoreMenu(assistant), getAppMenuOptions({
              placement: Placement.BottomRight,
              offset: { x: 0, y: 8 }
            }))
          }
        }
        .width(32)
        .height(32)
        .clip(false)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 角色提示词预览（仅自定义提示词时展示清晰摘录，避免空内容重复占位）
      if (assistant.systemPrompt.trim() !== '') {
        Stack({ alignContent: Alignment.TopStart }) {
          Column() {
            Row()
              .width(3)
              .height('100%')
              .borderRadius(1.5)
              .backgroundColor(this.getAssistantAccentColor(assistant))
          }
          .height(LayoutPolicy.matchParent)
          .padding({ left: 10, top: 9, bottom: 9 })
          .hitTestBehavior(HitTestMode.None)

          Text(assistant.systemPrompt.trim())
            .fontSize(13)
            .lineHeight(19)
            .fontColor(getAppUiState().themeTextSecondary)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .padding({ left: 20, right: 12, top: 8, bottom: 8 })
        }
        .width('100%')
        .height(LayoutPolicy.wrapContent)
        .borderRadius(12)
        .backgroundColor(getAppUiState().isDarkMode ? '#12FFFFFF' : '#07000000')
      }

      // 元信息条：对话数、最近活跃时间与自定义参数胶囊
      Row({ space: 8 }) {
        Row({ space: 5 }) {
          SymbolGlyph($r('sys.symbol.message'))
            .fontSize(12)
            .fontColor([getAppUiState().themeTextSecondary])
          Text(this.getAssistantSessionCount(assistant.id).toString())
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(getAppUiState().themeTextSecondary)
            .fontFeature('tnum')

          Text('·')
            .fontSize(12)
            .fontColor(getAppUiState().themeTextTertiary)

          this.AssistantRelativeTimeText(this.getAssistantLastChatTimestamp(assistant.id))
        }
        .alignItems(VerticalAlign.Center)
        .layoutWeight(1)

        if (assistant.temperatureEnabled) {
          Row({ space: 3 }) {
            Text($r('app.string.assistant_temperature_override'))
              .fontSize(11)
              .fontColor(this.themePrimary)
            Text(assistant.temperature.toFixed(1))
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.themePrimary)
              .fontFeature('tnum')
          }
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(8)
          .backgroundColor(getAppUiState().themePrimaryLight)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Divider()
        .strokeWidth(0.5)
        .color(getAppUiState().themeDivider)
        .width('100%')

      this.AssistantCardActions(assistant)
    }
    .width('100%')
  }

  @Builder
  private AssistantCardActions(assistant: Assistant) {
    Row({ space: 10 }) {
      this.AssistantCardActionButton($r('sys.symbol.plus'), $r('app.string.new_chat'), true, (): void => {
        this.openAssistantNewChat(assistant)
      })

      this.AssistantCardActionButton($r('sys.symbol.message'), $r('app.string.assistant_view_chats'), false, (): void => {
        this.openAssistantSessions(assistant)
      })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private AssistantCardActionButton(symbol: Resource, label: ResourceStr, primary: boolean, onTap: () => void) {
    Stack({ alignContent: Alignment.TopStart }) {
      ImmersiveButtonSurface({
        materialFactory: () => (createAppImmersiveMaterial({
          materialColor: primary ? this.themePrimary : Color.Transparent,
          applyShadow: false,
          interactive: true,
          lightEffect: { color: undefined }
        })),
        fallbackShadow: false,
        cornerRadius: 18
      }) {
        Button({ type: ButtonType.Capsule, stateEffect: false }) {
          Row({ space: 6 }) {
            SymbolGlyph(symbol)
              .fontSize(14)
              .fontColor([primary ? Color.White : getAppUiState().themeTextPrimary])

            Text(label)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(primary ? Color.White : getAppUiState().themeTextPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .width('100%')
        }
        .width('100%')
        .height(36)
        .padding({ left: 12, right: 12 })
        .backgroundColor(Color.Transparent)
        .borderRadius(18)
        .onClick(() => {
          onTap()
        })
      }
    }
    .layoutWeight(1)
    .height(36)
    .clip(false)
  }

  @Builder
  private AssistantCardMoreMenu(assistant: Assistant) {
    Menu() {
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.square_and_pencil')),
        content: $r('app.string.edit_assistant_short')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => {
          this.openAssistantEditor(assistant)
        })

      if (assistant.id !== DEFAULT_ASSISTANT_ID && !assistant.isDefault) {
        MenuItem({
          symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.trash'), $r('app.color.status_error')),
          content: $r('app.string.delete')
        })
          .contentFont(APP_MENU_ITEM_FONT)
          .contentFontColor($r('app.color.status_error'))
          .onClick(() => {
            this.deleteAssistantFromTab(assistant)
          })
      }
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  @Builder
  private AssistantRelativeTimeText(timestamp: number) {
    Row({ space: 0 }) {
      if (timestamp <= 0) {
        Text($r('app.string.assistant_no_chat_time'))
          .fontSize(12)
          .fontColor(getAppUiState().themeTextSecondary)
      } else if (this.isJustNow(timestamp)) {
        Text($r('app.string.time_just_now'))
          .fontSize(12)
          .fontColor(getAppUiState().themeTextSecondary)
      } else if (this.isMinutesAgo(timestamp)) {
        Text(this.getMinutesAgoValue(timestamp))
          .fontSize(12)
          .fontColor(getAppUiState().themeTextSecondary)
        Text($r('app.string.time_minutes_ago_suffix'))
          .fontSize(12)
          .fontColor(getAppUiState().themeTextSecondary)
      } else if (this.isHoursAgo(timestamp)) {
        Text(this.getHoursAgoValue(timestamp))
          .fontSize(12)
          .fontColor(getAppUiState().themeTextSecondary)
        Text($r('app.string.time_hours_ago_suffix'))
          .fontSize(12)
          .fontColor(getAppUiState().themeTextSecondary)
      } else if (this.isDaysAgo(timestamp)) {
        Text(this.getDaysAgoValue(timestamp))
          .fontSize(12)
          .fontColor(getAppUiState().themeTextSecondary)
        Text($r('app.string.time_days_ago_suffix'))
          .fontSize(12)
          .fontColor(getAppUiState().themeTextSecondary)
      } else {
        Text(this.formatDateMMDD(timestamp))
          .fontSize(12)
          .fontColor(getAppUiState().themeTextSecondary)
      }
    }
    .justifyContent(FlexAlign.End)
  }

  private getAssistantEditorDividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  @Builder
  private AssistantEditorSheetBuilder() {
    HdsSheetContainer({
      title: this.getAssistantEditorTitle(),
      showTrailing: true,
      trailingColor: this.themePrimary,
      fillHeight: true,
      overlayTitleBar: true,
      onBack: (): void => {
        this.showAssistantEditorSheet = false
      },
      onTrailingClick: (): void => {
        this.saveAssistantEditor()
      }
    }) {
      Scroll() {
        Row() {
          Column({ space: 14 }) {
            this.AssistantEditorHeroAvatar()
            this.AssistantIdentityCard()
            this.AssistantPromptEditor()
            this.AssistantBehaviorCard()
          }
          .width('100%')
          .constraintSize({ maxWidth: 640 })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ left: 18, right: 18, top: HDS_SHEET_CONTENT_TOP_PADDING, bottom: 32 })
      }
      .align(Alignment.Top)
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
  }

  @Builder
  private AssistantEditorHeroAvatar() {
    Column({ space: 8 }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Stack() {
          this.AssistantFormAvatarBadge(76, 24, 36)
        }
        .width(76)
        .height(76)
        .borderRadius(24)
        .shadow({
          radius: 18,
          color: this.isDarkMode ? '#3D000000' : '#18000000',
          offsetX: 0,
          offsetY: 5
        })

        Row() {
          SymbolGlyph($r('sys.symbol.camera'))
            .fontSize(12)
            .fontColor([Color.White])
        }
        .width(24)
        .height(24)
        .borderRadius(12)
        .backgroundColor(this.themePrimary)
        .border({ width: 2, color: this.themeBackground })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .offset({ x: 3, y: 3 })
      }
      .width(76)
      .height(76)
      .clip(false)

      Text($r('app.string.assistant_avatar_tap_to_edit'))
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      this.showAssistantAvatarEditorSheet = true
    })
  }

  @Builder
  private AssistantIdentityCard() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: 14 }) {
        Column({ space: 7 }) {
          Text($r('app.string.assistant_name'))
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')

          ImmersiveFieldSurface({ cornerRadius: 14 }) {
            TextInput({ text: this.assistantFormName, placeholder: $r('app.string.assistant_name_placeholder') })
              .width('100%')
              .height(46)
              .fontSize(15)
              .fontColor($r('app.color.text_primary'))
              .placeholderColor($r('app.color.text_tertiary'))
              .backgroundColor(Color.Transparent)
              .borderRadius(14)
              .padding({ left: 14, right: 14 })
              .onChange((text: string) => {
                this.assistantFormName = text
              })
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Divider()
          .color(this.getAssistantEditorDividerColor())

        Column({ space: 7 }) {
          Text($r('app.string.assistant_greeting_name'))
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')

          ImmersiveFieldSurface({ cornerRadius: 14 }) {
            TextInput({
              text: this.assistantFormGreetingName,
              placeholder: $r('app.string.assistant_greeting_name_placeholder')
            })
              .width('100%')
              .height(46)
              .fontSize(15)
              .fontColor($r('app.color.text_primary'))
              .placeholderColor($r('app.color.text_tertiary'))
              .backgroundColor(Color.Transparent)
              .borderRadius(14)
              .padding({ left: 14, right: 14 })
              .accessibilityText($r('app.string.assistant_greeting_name'))
              .onChange((name: string) => {
                this.assistantFormGreetingName = name
              })
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding(16)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .backgroundColor(Color.Transparent)
    }
  }

  @Builder
  private AssistantAvatarBadge(symbol: string, color: string, size: number, radius: number, fontSize: number,
    modelProviderId: string = '', modelId: string = '', modelName: string = '') {
    Stack() {
      ForEach([this.getAssistantAvatarRenderKey(symbol, color, size, radius, fontSize, modelProviderId, modelId,
        modelName)], (_renderKey: string) => {
        AssistantAvatarView({
          value: symbol,
          color: color,
          avatarSize: size,
          radius: radius,
          fontSize: fontSize,
          cacheKey: this.assistantAvatarRenderTick,
          modelProviderId: modelProviderId,
          modelId: modelId,
          modelName: modelName
        })
      }, (renderKey: string) => renderKey)
    }
    .width(size)
    .height(size)
    .borderRadius(radius)
  }

  @Builder
  private AssistantFormAvatarBadge(size: number, radius: number, fontSize: number) {
    Stack() {
      ForEach([this.getAssistantAvatarRenderKey(this.assistantFormAvatarSymbol, this.assistantFormColor, size, radius,
        fontSize, this.assistantFormDefaultProviderId, this.assistantFormDefaultModelId,
        this.assistantFormDefaultModelName)], (_renderKey: string) => {
        AssistantAvatarView({
          value: this.assistantFormAvatarSymbol,
          color: this.assistantFormColor,
          avatarSize: size,
          radius: radius,
          fontSize: fontSize,
          cacheKey: this.assistantAvatarRenderTick,
          modelProviderId: this.assistantFormDefaultProviderId,
          modelId: this.assistantFormDefaultModelId,
          modelName: this.assistantFormDefaultModelName
        })
      }, (renderKey: string) => renderKey)
    }
    .width(size)
    .height(size)
  }

  @Builder
  private AssistantAvatarEditorSheetBuilder() {
    AssistantAvatarEditorSheet({
      avatarValue: this.assistantFormAvatarSymbol,
      $avatarValue: (value: string): void => {
        this.setAssistantFormAvatarSymbol(value)
      },
      avatarColor: this.assistantFormColor !== '' ? this.assistantFormColor : this.themePrimary,
      $avatarColor: (value: string): void => {
        this.setAssistantFormAvatarColor(value)
      },
      defaultProviderId: this.assistantFormDefaultProviderId,
      defaultModelId: this.assistantFormDefaultModelId,
      defaultModelName: this.assistantFormDefaultModelName,
      onClose: (): void => {
        this.showAssistantAvatarEditorSheet = false
      }
    })
  }

  @Builder
  private AssistantPromptEditor() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: 8 }) {
        Row() {
          Text($r('app.string.assistant_prompt'))
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)

          if (this.assistantFormSystemPrompt.trim().length > 0) {
            Text(this.assistantFormSystemPrompt.trim().length.toString())
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_tertiary'))
              .fontFeature('tnum')
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .borderRadius(8)
              .backgroundColor(this.isDarkMode ? '#18FFFFFF' : '#0D000000')
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        ImmersiveFieldSurface({ cornerRadius: 14 }) {
          TextArea({ text: this.assistantFormSystemPrompt, placeholder: $r('app.string.assistant_prompt_placeholder') })
            .width('100%')
            .height(148)
            .fontSize(14)
            .lineHeight(20)
            .fontColor($r('app.color.text_primary'))
            .placeholderColor($r('app.color.text_tertiary'))
            .backgroundColor(Color.Transparent)
            .borderRadius(14)
            .padding(12)
            .onChange((value: string) => {
              this.assistantFormSystemPrompt = value
            })
        }
      }
      .width('100%')
      .padding(16)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .backgroundColor(Color.Transparent)
    }
  }

  @Builder
  private AssistantBehaviorCard() {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Column({ space: 14 }) {
        // 默认模型
        Row({ space: 12 }) {
          Row() {
            SymbolGlyph($r('sys.symbol.AI_model'))
              .fontSize(17)
              .fontColor([this.themePrimary])
          }
          .width(36)
          .height(36)
          .borderRadius(10)
          .backgroundColor(this.themePrimaryLight)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)

          Column({ space: 2 }) {
            Text($r('app.string.assistant_default_model'))
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Text(this.getAssistantFormDefaultModelText())
              .fontSize(12.5)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          if (this.assistantFormDefaultModelId !== '') {
            Stack({ alignContent: Alignment.TopStart }) {
              ImmersiveButtonSurface({
                materialFactory: () => (createAppImmersiveMaterial({
                  materialColor: Color.Transparent,
                  applyShadow: false,
                  interactive: true,
                  lightEffect: { color: undefined }
                })),
                fallbackShadow: false,
                cornerRadius: 17
              }) {
                Button({ type: ButtonType.Circle, stateEffect: false }) {
                  SymbolGlyph($r('sys.symbol.xmark'))
                    .fontSize(15)
                    .fontColor([$r('app.color.text_secondary')])
                }
                .width(34)
                .height(34)
                .padding(0)
                .borderRadius(17)
                .backgroundColor(Color.Transparent)
                .onClick(() => {
                  this.clearAssistantDefaultModel()
                })
              }
            }
            .width(34)
            .height(34)
            .clip(false)
          }

          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(15)
            .fontColor([$r('app.color.text_tertiary')])
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.showAssistantModelSheet = true
          this.loadAssistantProvidersIfNeeded()
        })

        Divider()
          .color(this.getAssistantEditorDividerColor())

        // 覆盖温度
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            Text($r('app.string.assistant_temperature_override'))
              .fontSize(14.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))

            if (this.assistantFormTemperatureEnabled) {
              Text(this.assistantFormTemperature.toFixed(1))
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.themePrimary)
                .fontFeature('tnum')
                .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                .borderRadius(8)
                .backgroundColor(this.themePrimaryLight)
            }

            Blank().layoutWeight(1)

            Toggle({ type: ToggleType.Switch, isOn: this.assistantFormTemperatureEnabled })
              .selectedColor(this.themePrimary)
              .systemMaterial(createAppImmersiveMaterial())
              .switchPointColor(Color.White)
              .onChange((value: boolean) => {
                this.assistantFormTemperatureEnabled = value
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (this.assistantFormTemperatureEnabled) {
            Row({ space: 10 }) {
              Text('0.0')
                .fontSize(11.5)
                .fontColor($r('app.color.text_tertiary'))
                .fontFeature('tnum')

              Slider({ value: this.assistantFormTemperature, min: 0, max: 2, step: 0.1, style: SliderStyle.InSet })
                .layoutWeight(1)
                .systemMaterial(createAppImmersiveMaterial())
                .selectedColor(this.themePrimaryLight)
                .trackColor(Color.White)
                .blockColor(this.themePrimary)
                .blockBorderColor(this.themePrimary)
                .blockBorderWidth(1)
                .showSteps(false)
                .showTips(false)
                .onChange((value: number, _mode: SliderChangeMode) => {
                  this.assistantFormTemperature = Math.round(value * 10) / 10
                })

              Text('2.0')
                .fontSize(11.5)
                .fontColor($r('app.color.text_tertiary'))
                .fontFeature('tnum')
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
        }
        .width('100%')
      }
      .width('100%')
      .padding(16)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .backgroundColor(Color.Transparent)
    }
  }

  @Builder
  private AssistantModelSheetBuilder() {
    HdsSheetContainer({
      title: $r('app.string.assistant_default_model'),
      fillHeight: true,
      onBack: (): void => {
        this.showAssistantModelSheet = false
      }
    }) {
      ModelSelectorContent({
        currentModelId: this.assistantFormDefaultModelId,
        currentProviderId: this.assistantFormDefaultProviderId,
        providers: this.assistantProviders,
        showEditEntry: false,
        showFavoriteActions: false,
        showFavoriteFilter: false,
        showClearSelectionOption: true,
        clearSelectionText: $r('app.string.assistant_model_follow_global'),
        emptyStateMode: 'settings',
        immersiveMaterial: true,
        onSelectModel: (providerId: string, modelId: string, modelName: string): void => {
          this.selectAssistantDefaultModel(providerId, modelId, modelName)
        },
        onClearSelection: (): void => {
          this.clearAssistantDefaultModel()
          this.showAssistantModelSheet = false
        }
      })
    }
  }

  private async checkAndPresentWhatsNewSheet(): Promise<void> {
    let currentVersion = WHATS_NEW_TARGET_VERSION
    try {
      const info = await bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT)
      if (info.versionName && info.versionName.trim().length > 0) {
        currentVersion = info.versionName.trim()
      }
    } catch (_error) {
    }
    try {
      const prefs = getPreferencesService()
      const shownVersion = await prefs.getWhatsNewShownVersion()
      const acceptedAgreementVersion = await prefs.getUserAgreementAcceptedVersion()
      const pendingAgreementMode = resolvePendingUserAgreementMode(acceptedAgreementVersion)
      this.previousAcceptedAgreementVersion = acceptedAgreementVersion
      this.pendingUserAgreementMode = pendingAgreementMode

      const shouldShowWhatsNew = currentVersion === WHATS_NEW_TARGET_VERSION &&
        shownVersion !== WHATS_NEW_SHOWN_TOKEN
      this.whatsNewVersionName = currentVersion

      if (pendingAgreementMode !== null) {
        // 先等待官方托管隐私弹窗完成签署，再弹出 XCube 用户协议与新版本欢迎界面。
        this.pendingWhatsNewAfterAgreement = shouldShowWhatsNew
        if (this.isHostedPrivacyConsentPending()) {
          this.startWaitingForHostedPrivacyConsent()
        } else {
          this.scheduleUserAgreementPresentation(pendingAgreementMode, 360)
        }
      } else if (shouldShowWhatsNew) {
        this.pendingWhatsNewPresentation = true
        this.whatsNewAppearedOnScreen = false
        if (this.isHostedPrivacyConsentPending()) {
          this.startWaitingForHostedPrivacyConsent()
        } else {
          this.scheduleWhatsNewPresentation(650)
        }
      }
    } catch (error) {
      console.error('Index', `Failed to check startup sheets state: ${JSON.stringify(error)}`)
    }
  }

  private hasAgreedHostedPrivacyResults(results: privacyManager.AppPrivacyResult[] | undefined): boolean {
    if (!results || results.length === 0) {
      return false
    }
    for (let i = 0; i < results.length; i++) {
      if (results[i].result !== privacyManager.AppPrivacyResultType.FULL_MODE_AGREED) {
        return false
      }
    }
    return true
  }

  private isHostedPrivacyConsentPending(): boolean {
    try {
      if (!canIUse('SystemCapability.AppGalleryService.PrivacyManager') ||
        typeof privacyManager.getAppPrivacyMgmtInfo !== 'function' ||
        typeof privacyManager.getAppPrivacyResult !== 'function') {
        return false
      }
      const mgmtInfo = privacyManager.getAppPrivacyMgmtInfo()
      if (!mgmtInfo || mgmtInfo.type !== privacyManager.AppPrivacyMgmtType.FULL_MODE) {
        return false
      }
      const results = privacyManager.getAppPrivacyResult()
      // 首次安装未签署前 HarmonyOS 官方隐私托管会返回空数组或 DISAGREED，绝不提前放行抢占官方弹窗。
      return !this.hasAgreedHostedPrivacyResults(results)
    } catch (error) {
      const code = (error as BusinessError)?.code
      // 1006700003 表示未接入隐私托管（如模拟器）；其他瞬时异常最多短暂重试两次避免抢跑。
      if (code !== 1006700003 && this.hostedPrivacyTransientRetryCount < 2) {
        this.hostedPrivacyTransientRetryCount += 1
        return true
      }
      return false
    }
  }

  private startWaitingForHostedPrivacyConsent(): void {
    if (this.hostedPrivacyEventSubscriber === null) {
      try {
        const subscribeInfo: commonEventManager.CommonEventSubscribeInfo = {
          events: ['usual.event.PRIVACY_STATE_CHANGED']
        }
        const subscriber = commonEventManager.createSubscriberSync(subscribeInfo)
        this.hostedPrivacyEventSubscriber = subscriber
        commonEventManager.subscribe(subscriber, (err: BusinessError): void => {
          if (err) {
            return
          }
          this.onHostedPrivacyStatePossiblyChanged()
        })
      } catch (_subErr) {
        this.hostedPrivacyEventSubscriber = null
      }
    }
    if (this.hostedPrivacyPollTimerId === -1) {
      this.hostedPrivacyPollTimerId = setInterval((): void => {
        if (getAppUiState().appInBackground) {
          return
        }
        this.onHostedPrivacyStatePossiblyChanged()
      }, 350)
    }
  }

  private stopWaitingForHostedPrivacyConsent(): void {
    if (this.hostedPrivacyPollTimerId !== -1) {
      clearInterval(this.hostedPrivacyPollTimerId)
      this.hostedPrivacyPollTimerId = -1
    }
    if (this.hostedPrivacyEventSubscriber !== null) {
      const subscriber = this.hostedPrivacyEventSubscriber
      this.hostedPrivacyEventSubscriber = null
      try {
        commonEventManager.unsubscribe(subscriber)
      } catch (_unsubErr) {
      }
    }
  }

  private onHostedPrivacyStatePossiblyChanged(): void {
    if (this.isHostedPrivacyConsentPending()) {
      return
    }
    this.stopWaitingForHostedPrivacyConsent()
    getAppUiState().isWindowActive = true
    this.resumePendingStartupSheets(320)
  }

  private readonly handleWindowBecameActive = (): void => {
    if (this.isHostedPrivacyConsentPending()) {
      this.startWaitingForHostedPrivacyConsent()
      return
    }
    this.stopWaitingForHostedPrivacyConsent()
    this.resumePendingStartupSheets(240)
  }

  private resumePendingStartupSheets(delayMs: number): void {
    if (getAppUiState().appInBackground) {
      return
    }
    if (this.isHostedPrivacyConsentPending()) {
      this.startWaitingForHostedPrivacyConsent()
      return
    }
    this.stopWaitingForHostedPrivacyConsent()
    if (this.pendingUserAgreementMode !== null) {
      if (this.showUserAgreementModal && this.userAgreementAppearedOnScreen) {
        return
      }
      if (this.showUserAgreementModal && !this.userAgreementAppearedOnScreen) {
        // 真机系统托管隐私弹窗遮挡期间可能吞掉首次 bindSheet，先重置状态再重弹。
        this.showUserAgreementModal = false
      }
      this.userAgreementRetryCount = 0
      this.scheduleUserAgreementPresentation(this.pendingUserAgreementMode, delayMs)
      return
    }
    if (this.pendingWhatsNewPresentation && !this.whatsNewAppearedOnScreen) {
      if (this.showWhatsNewSheet) {
        this.showWhatsNewSheet = false
      }
      this.whatsNewRetryCount = 0
      this.scheduleWhatsNewPresentation(delayMs)
    }
  }

  private scheduleWhatsNewPresentation(delayMs: number): void {
    if (this.whatsNewTimerId !== -1) {
      clearTimeout(this.whatsNewTimerId)
    }
    this.whatsNewTimerId = setTimeout((): void => {
      this.whatsNewTimerId = -1
      if (this.showWhatsNewSheet || this.showUserAgreementModal || this.pendingUserAgreementMode !== null) {
        return
      }
      if (getAppUiState().appInBackground) {
        return
      }
      if (this.isHostedPrivacyConsentPending()) {
        this.startWaitingForHostedPrivacyConsent()
        return
      }
      try {
        this.getUIContext().getFocusController().clearFocus()
      } catch (_focusErr) {
      }
      this.whatsNewAppearedOnScreen = false
      this.showWhatsNewSheet = true
      if (this.whatsNewWatchdogTimerId !== -1) {
        clearTimeout(this.whatsNewWatchdogTimerId)
      }
      this.whatsNewWatchdogTimerId = setTimeout((): void => {
        this.whatsNewWatchdogTimerId = -1
        if (this.showWhatsNewSheet && !this.whatsNewAppearedOnScreen && this.pendingWhatsNewPresentation) {
          this.showWhatsNewSheet = false
          if (!getAppUiState().appInBackground && this.whatsNewRetryCount < 20) {
            this.whatsNewRetryCount += 1
            this.scheduleWhatsNewPresentation(this.whatsNewRetryCount === 1 ? 320 : 900)
          }
        }
      }, 900)
    }, delayMs)
  }

  private scheduleUserAgreementPresentation(mode: UserAgreementPresentationMode, delayMs: number): void {
    if (this.userAgreementTimerId !== -1) {
      clearTimeout(this.userAgreementTimerId)
    }
    this.userAgreementTimerId = setTimeout((): void => {
      this.userAgreementTimerId = -1
      if (this.pendingUserAgreementMode === null) {
        return
      }
      if ((this.showUserAgreementModal || this.showUserAgreementUpdateDialog) && this.userAgreementAppearedOnScreen) {
        return
      }
      if (getAppUiState().appInBackground) {
        return
      }
      if (this.isHostedPrivacyConsentPending()) {
        this.startWaitingForHostedPrivacyConsent()
        return
      }
      try {
        this.getUIContext().getFocusController().clearFocus()
      } catch (_focusErr) {
      }
      this.userAgreementAppearedOnScreen = false
      this.userAgreementModalMode = mode
      if (mode === UserAgreementPresentationMode.UPDATE_CONSENT && !this.userAgreementUpdateExpandedToSheet) {
        this.showUserAgreementModal = false
        this.showUserAgreementUpdateDialog = true
        return
      }
      this.showUserAgreementUpdateDialog = false
      this.showUserAgreementModal = true
      if (this.userAgreementWatchdogTimerId !== -1) {
        clearTimeout(this.userAgreementWatchdogTimerId)
      }
      this.userAgreementWatchdogTimerId = setTimeout((): void => {
        this.userAgreementWatchdogTimerId = -1
        if (this.showUserAgreementModal && !this.userAgreementAppearedOnScreen &&
          this.pendingUserAgreementMode !== null) {
          this.showUserAgreementModal = false
          if (!getAppUiState().appInBackground && this.userAgreementRetryCount < 20) {
            this.userAgreementRetryCount += 1
            this.scheduleUserAgreementPresentation(
              this.pendingUserAgreementMode,
              this.userAgreementRetryCount === 1 ? 320 : 900
            )
          }
        }
      }, 900)
    }, delayMs)
  }

  private handleOpenFullUserAgreementFromUpdateDialog(): void {
    this.userAgreementUpdateExpandedToSheet = true
    this.showUserAgreementUpdateDialog = false
    this.userAgreementAppearedOnScreen = false
    this.userAgreementRetryCount = 0
    this.scheduleUserAgreementPresentation(UserAgreementPresentationMode.UPDATE_CONSENT, 40)
  }

  private async handleUserAgreementAccepted(): Promise<void> {
    if (this.userAgreementWatchdogTimerId !== -1) {
      clearTimeout(this.userAgreementWatchdogTimerId)
      this.userAgreementWatchdogTimerId = -1
    }
    try {
      await getPreferencesService().setUserAgreementAccepted(CURRENT_USER_AGREEMENT_VERSION)
    } catch (err) {
      console.error('Index', `Failed to persist user agreement consent: ${JSON.stringify(err)}`)
    }
    this.pendingUserAgreementMode = null
    this.userAgreementAppearedOnScreen = false
    this.userAgreementUpdateExpandedToSheet = false
    this.showUserAgreementUpdateDialog = false
    this.showUserAgreementModal = false
    if (this.pendingWhatsNewAfterAgreement) {
      this.pendingWhatsNewAfterAgreement = false
      this.pendingWhatsNewPresentation = true
      this.whatsNewAppearedOnScreen = false
      this.whatsNewRetryCount = 0
      this.scheduleWhatsNewPresentation(260)
    }
  }

  private async handleUserAgreementDeclined(): Promise<void> {
    if (this.userAgreementModalMode !== UserAgreementPresentationMode.UPDATE_CONSENT) {
      try {
        await getPreferencesService().clearUserAgreementAccepted()
      } catch (err) {
        console.error('Index', `Failed to clear user agreement consent: ${JSON.stringify(err)}`)
      }
    }
    try {
      const hostContext = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined
      if (hostContext && typeof hostContext.terminateSelf === 'function') {
        await hostContext.terminateSelf()
      }
    } catch (error) {
      console.error('Index', `Failed to terminate ability: ${JSON.stringify(error)}`)
    }
  }

  private markWhatsNewPresented(): void {
    if (this.whatsNewTimerId !== -1) {
      clearTimeout(this.whatsNewTimerId)
      this.whatsNewTimerId = -1
    }
    if (this.whatsNewWatchdogTimerId !== -1) {
      clearTimeout(this.whatsNewWatchdogTimerId)
      this.whatsNewWatchdogTimerId = -1
    }
    this.whatsNewRetryCount = 0
    this.whatsNewAppearedOnScreen = true
    this.pendingWhatsNewPresentation = false
    if (!this.whatsNewPersistedThisSession) {
      this.whatsNewPersistedThisSession = true
      getPreferencesService().setWhatsNewShownVersion(WHATS_NEW_SHOWN_TOKEN).catch((err: Object): void => {
        console.error('Index', `Failed to persist whatsNew shown version: ${JSON.stringify(err)}`)
      })
    }
  }

  private markUserAgreementPresented(): void {
    if (this.userAgreementTimerId !== -1) {
      clearTimeout(this.userAgreementTimerId)
      this.userAgreementTimerId = -1
    }
    if (this.userAgreementWatchdogTimerId !== -1) {
      clearTimeout(this.userAgreementWatchdogTimerId)
      this.userAgreementWatchdogTimerId = -1
    }
    this.userAgreementRetryCount = 0
    this.userAgreementAppearedOnScreen = true
  }

  @Builder
  private UserAgreementSheetBuilder() {
    UserAgreementModal({
      mode: this.userAgreementModalMode,
      previousAcceptedVersion: this.previousAcceptedAgreementVersion,
      bottomInsetVp: this.getUIContext().px2vp(this.bottomAvoidHeight),
      onMounted: (): void => {
        this.markUserAgreementPresented()
      },
      onAccept: (): void => {
        void this.handleUserAgreementAccepted()
      },
      onDeclineAndExit: (): void => {
        void this.handleUserAgreementDeclined()
      }
    })
  }

  @Builder
  private DittoOnboardingCoverBuilder() {
    DittoOnboardingCover({
      topInsetVp: this.getUIContext().px2vp(this.topAvoidHeight),
      bottomInsetVp: this.getUIContext().px2vp(this.bottomAvoidHeight),
      onClose: (): void => {
        this.showDittoOnboarding = false
      },
      onComplete: (): void => {
        this.showDittoOnboarding = false
        getDittoService().markOnboarded().then((): void => {
          setTimeout((): void => {
            this.showDittoDesk = true
          }, 380)
        })
      }
    })
  }

  @Builder
  private DittoDeskCoverBuilder() {
    DittoDeskCover({
      topInsetVp: this.getUIContext().px2vp(this.topAvoidHeight),
      bottomInsetVp: this.getUIContext().px2vp(this.bottomAvoidHeight),
      initialFocusCardId: this.dittoFocusCardId,
      onClose: (): void => {
        this.showDittoDesk = false
        this.dittoFocusCardId = ''
      },
      onOpenInChat: (draft: string): void => {
        this.showDittoDesk = false
        setTimeout((): void => {
          this.openChatRoute({ initialDraft: draft })
        }, 320)
      },
      onOpenSession: (sessionId: string, title: string): void => {
        this.showDittoDesk = false
        setTimeout((): void => {
          this.openChatRoute({ sessionId: sessionId, sessionTitle: title })
        }, 320)
      },
      onReplayIntro: (): void => {
        this.showDittoDesk = false
        setTimeout((): void => {
          this.showDittoOnboarding = true
        }, 380)
      },
      onMessage: (text: string): void => {
        this.showIndexSnack(text)
      }
    })
  }

  @Builder
  private WhatsNewSheetBuilder() {
    WhatsNewSheet({
      versionName: this.whatsNewVersionName,
      bottomInsetVp: this.getUIContext().px2vp(this.bottomAvoidHeight),
      onMounted: (): void => {
        this.markWhatsNewPresented()
      },
      onClose: (): void => {
        this.markWhatsNewPresented()
        this.showWhatsNewSheet = false
      },
      onComplete: (): void => {
        this.markWhatsNewPresented()
        this.showWhatsNewSheet = false
        setTimeout((): void => {
          this.navigateToAssistantsAndGuideDitto()
        }, 220)
      },
      onOpenMarkdownRenderer: (): void => {
        this.markWhatsNewPresented()
        this.showWhatsNewSheet = false
        setTimeout((): void => {
          this.openSettingsDestination(
            SettingsRouteName.THEME_MODE,
            new ThemeModeSettingsRouteParams(THEME_SETTINGS_TAB_FONT, true)
          )
        }, 180)
      }
    })
  }

  private isCurrentAssistantMediaAvatar(): boolean {
    const symbol = this.getCurrentAssistantSymbol()
    return isImageAssistantAvatar(symbol) || isModelAssistantAvatar(symbol)
  }

  private getCurrentAssistantSwitchMaterialColor(): ResourceColor {
    if (this.isCurrentAssistantMediaAvatar() || this.getCurrentAssistantColor() === TRANSPARENT_BG_COLOR) {
      return Color.Transparent
    }
    return withColorAlpha(this.getCurrentAssistantColor(), 'CC')
  }

  @Builder
  private AssistantSwitchAvatar() {
    if (!this.isManuscriptMode() && shouldUseWrappedMaterial()) {
      InteractiveMaterialButton({
        surfaceWidth: 36,
        surfaceHeight: 36,
        cornerRadius: 12,
        // 图片/模型/透明头像不叠加底色染色，避免头像周围出现蓝色光晕边框。
        materialColor: this.getCurrentAssistantSwitchMaterialColor(),
        interactive: true,
        applyShadow: true,
        accessibilityLabel: this.getCurrentAssistantName(),
        onActivate: (): void => {
          this.showAssistantSwitchSheet = true
        }
      }) {
        AssistantAvatarView({
          value: this.getCurrentAssistantSymbol(),
          color: this.getCurrentAssistantColor(),
          avatarSize: 36,
          radius: 12,
          fontSize: 20,
          cacheKey: this.assistantAvatarRenderTick,
          contentOnly: !this.isCurrentAssistantMediaAvatar()
        })
      }
    } else {
      Stack() {
        this.AssistantAvatarBadge(this.getCurrentAssistantSymbol(), this.getCurrentAssistantColor(), 36, 12, 20)
      }
      .width(36)
      .height(36)
      .borderRadius(12)
      .backgroundColor(Color.Transparent)
      .backdropBlur(16)
      .shadow(getBlurBottomShadow())
    }
  }

  @Builder
  private AssistantSwitchPill() {
    Stack() {
      ForEach([this.getCurrentAssistantSwitchRenderKey()], (_renderKey: string) => {
        Row({ space: 8 }) {
          this.AssistantSwitchAvatar()

          Text(this.getCurrentAssistantName())
            .fontFamily(this.isManuscriptMode() ? MANUSCRIPT_HEADING_FONT : '')
            .fontSize(this.isManuscriptMode() ? 18 : Index.TAB_TITLE_FONT_SIZE)
            .fontWeight(this.isManuscriptMode() ? 600 : FontWeight.Bold)
            .fontColor(this.isManuscriptMode() ? this.themePrimary : $r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: this.getAssistantSwitchNameMaxWidth() })

          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(13)
            .fontColor([this.isManuscriptMode() ? this.themePrimary : $r('app.color.text_secondary')])
        }
        .alignItems(VerticalAlign.Center)
      }, (renderKey: string) => renderKey)
    }
    .height(44)
    .padding({ left: 0, right: this.isManuscriptMode() ? 10 : 4 })
    .constraintSize({ maxWidth: this.getAssistantSwitchMaxWidth() })
    .backgroundColor(Color.Transparent)
    .borderRadius(0)
    .border({ width: 0, color: Color.Transparent })
    .onClick(() => {
      this.showAssistantSwitchSheet = true
    })
    .transition(TransitionEffect.OPACITY.animation({
      duration: 200,
      curve: Curve.EaseOut
    }))
  }

  @Builder
  private AssistantSwitchSheetBuilder() {
    HdsSheetContainer({
      title: $r('app.string.assistant_switch_title'),
      fillHeight: true,
      overlayTitleBar: true,
      onBack: (): void => {
        this.showAssistantSwitchSheet = false
      }
    }) {
      if (this.assistants.length === 0) {
        Column() {
          IndexEmptyStateCard({
            icon: $r('sys.symbol.person'),
            title: $r('app.string.assistant_manage_title'),
            description: $r('app.string.loading')
          })
        }
        .width('100%')
        .height('100%')
        .padding({ top: HDS_SHEET_CONTENT_TOP_PADDING })
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 8 }) {
          ListItem() {
            Column()
              .height(HDS_SHEET_CONTENT_TOP_PADDING - 8)
          }
          .focusable(false)
          .selectable(false)

          ForEach(this.assistants, (assistant: Assistant) => {
            ListItem({ style: ListItemStyle.NONE }) {
              this.AssistantSwitchSheetRow(assistant)
            }
          }, (assistant: Assistant) => this.getAssistantRenderKey(assistant))

          ListItem() {
            Column()
              .height(24)
          }
          .focusable(false)
          .selectable(false)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .cachedCount(4)
      }
    }
  }

  private clearSearchInputFocus(): void {
    try {
      this.getUIContext().getFocusController().clearFocus()
    } catch (_error) {
    }
  }

  @Builder
  private AssistantSwitchSheetRow(assistant: Assistant) {
    ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
      Row({ space: 12 }) {
        this.AssistantAvatarBadge(assistant.avatarSymbol, this.getAssistantAvatarColor(assistant), 42, 14, 22,
          assistant.defaultProviderId, assistant.defaultModelId, assistant.defaultModelName)

        Column({ space: 5 }) {
          Row({ space: 6 }) {
            Text(assistant.name)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)

            if (assistant.id === this.currentAssistantId) {
              this.AssistantStatusBadge($r('app.string.assistant_active_badge'), this.getAssistantAccentColor(assistant))
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row({ space: 8 }) {
            Text(this.getAssistantDefaultModelText(assistant))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)

            Row({ space: 3 }) {
              SymbolGlyph($r('sys.symbol.message'))
                .fontSize(11)
                .fontColor([$r('app.color.text_tertiary')])
              Text(this.getAssistantSessionCount(assistant.id).toString())
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_secondary'))
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        SymbolGlyph(assistant.id === this.currentAssistantId ? $r('sys.symbol.checkmark_circle_fill') :
        $r('sys.symbol.chevron_right'))
          .fontSize(18)
          .fontColor([assistant.id === this.currentAssistantId ? this.getAssistantAccentColor(assistant) :
          $r('app.color.text_tertiary')])
      }
      .width('100%')
      .constraintSize({ minHeight: 70 })
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .backgroundColor(Color.Transparent)
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .onClick(() => {
        this.showAssistantSwitchSheet = false
        if (assistant.id !== this.currentAssistantId) {
          this.getUIContext().animateTo({
            duration: 180,
            curve: Curve.EaseOut
          }, () => {
            this.switchAssistant(assistant.id)
          })
        }
      })
    }
  }

  @Builder
  private ManuscriptChatHeaderActions() {
    Row({ space: 0 }) {
      if (this.isMultiSelectMode) {
        ManuscriptTopArcButton({
          symbol: $r('sys.symbol.trash'),
          destructive: true,
          onTap: (): void => {
            this.handleDeleteSelectedSessions()
          }
        })
      } else {
        ManuscriptTopArcButton({
          symbol: $r('sys.symbol.creditcard'),
          onTap: (): void => {
            this.openBalanceSheet()
          }
        })

        ManuscriptTopArcButton({
          symbol: this.isFavoriteFilterActive() ? $r('sys.symbol.archivebox_fill') : $r('sys.symbol.archivebox'),
          active: this.isFavoriteFilterActive(),
          onTap: (): void => {
            this.toggleFavoriteFilter()
          }
        })

        ManuscriptTopArcButton({
          symbol: $r('sys.symbol.magnifyingglass'),
          active: this.isSearchExpanded,
          onTap: (): void => {
            if (this.isSearchExpanded) {
              this.collapseSearch()
            } else {
              this.expandSearch()
            }
          }
        })
      }
    }
    .height(44)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private StandardChatHeaderActions() {
    Row({ space: 8 }) {
      TitleActionNavButton({
        iconKey: NavIconKey.BALANCE,
        active: this.showBalanceSheet,
        busy: this.balanceSheetState.loading,
        playTick: this.balanceIconPlayTick,
        label: $r('app.string.balance_query'),
        onActivate: (): void => {
          this.balanceIconPlayTick += 1
          this.openBalanceSheet()
        }
      })

      TitleActionNavButton({
        iconKey: NavIconKey.ARCHIVE,
        active: this.isFavoriteFilterActive(),
        busy: false,
        playTick: this.archiveIconPlayTick,
        label: $r('app.string.filter_favorite'),
        onActivate: (): void => {
          this.archiveIconPlayTick += 1
          this.toggleFavoriteFilter()
        }
      })

      // 同一枚搜索胶囊在上层展开与收起，在此为收起状态留出占位（不能用 Blank，ArkUI Row 不会在 Blank 旁插入 space）。
      Row()
        .width(DRAWN_TITLE_ACTION_SIZE)
        .height(DRAWN_TITLE_ACTION_SIZE)
        .accessibilityLevel('no')
    }
    .width(DRAWN_TITLE_ACTION_SIZE * 3 + 8 * 2)
    .height(DRAWN_TITLE_ACTION_SIZE)
    .alignItems(VerticalAlign.Center)
    .clip(false)
  }

  @Builder
  private ChatHeaderSearchBackButton() {
    if (shouldUseWrappedMaterial()) {
      InteractiveMaterialButton({
        surfaceWidth: DRAWN_TITLE_ACTION_SIZE,
        surfaceHeight: DRAWN_TITLE_ACTION_SIZE,
        buttonType: ButtonType.Circle,
        materialColor: Color.Transparent,
        interactive: true,
        applyShadow: true,
        accessibilityLabel: $r('app.string.action_back'),
        onActivate: (): void => {
          this.collapseSearch()
        }
      }) {
        NavigationBackIcon()
      }
    } else {
      Button({ type: ButtonType.Circle, stateEffect: false }) {
        NavigationBackIcon()
      }
      .width(DRAWN_TITLE_ACTION_SIZE)
      .height(DRAWN_TITLE_ACTION_SIZE)
      .padding(0)
      .backgroundColor(withColorAlpha(getAppUiState().themePrimary, '12'))
      .borderRadius(DRAWN_TITLE_ACTION_SIZE / 2)
      .border(getDrawnNavigationBorder())
      .attributeModifier(new PlainNavigationButtonModifier())
      .accessibilityText($r('app.string.action_back'))
      .onClick((): void => {
        this.collapseSearch()
      })
    }
  }

  @Builder
  private ChatHeaderSearchIcon() {
    Row() {
      Stack() {
        if (this.isSearchExpanded) {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontSize(20)
            .fontColor([getAppUiState().themeTextSecondary])
        } else {
          NavIcon({
            iconKey: NavIconKey.SEARCH,
            iconSize: 22,
            active: false,
            busy: false,
            playTick: this.searchIconPlayTick
          })
        }
      }
      .width(DRAWN_TITLE_ACTION_SIZE)
      .height(DRAWN_TITLE_ACTION_SIZE)
    }
    .width('100%')
    .accessibilityLevel('no')
  }

  @Builder
  private ChatHeaderSearchCapsule() {
    Stack({ alignContent: Alignment.Start }) {
      if (shouldUseWrappedMaterial()) {
        InteractiveMaterialButton({
          surfaceWidth: this.getChatHeaderSearchCapsuleWidth(),
          surfaceHeight: DRAWN_TITLE_ACTION_SIZE,
          cornerRadius: DRAWN_TITLE_ACTION_SIZE / 2,
          buttonType: ButtonType.Capsule,
          materialColor: Color.Transparent,
          interactive: !this.isSearchExpanded,
          applyShadow: true,
          accessibilityLabel: $r('app.string.search_sessions_placeholder'),
          onActivate: (): void => {
            this.searchIconPlayTick += 1
            this.expandSearch()
          },
          content: (): void => this.ChatHeaderSearchIcon()
        })
          .hitTestBehavior(this.isSearchExpanded ? HitTestMode.BLOCK_DESCENDANTS : HitTestMode.Transparent)
          .accessibilityLevel(this.isSearchExpanded ? 'no-hide-descendants' : 'no')
      } else {
        Button({ type: ButtonType.Capsule, stateEffect: false }) {
          this.ChatHeaderSearchIcon()
        }
        .width(this.getChatHeaderSearchCapsuleWidth())
        .height(DRAWN_TITLE_ACTION_SIZE)
        .padding(0)
        .backgroundColor(withColorAlpha(getAppUiState().themePrimary, '12'))
        .borderRadius(DRAWN_TITLE_ACTION_SIZE / 2)
        .border(getDrawnNavigationBorder())
        .attributeModifier(new PlainNavigationButtonModifier())
        .hitTestBehavior(this.isSearchExpanded ? HitTestMode.BLOCK_DESCENDANTS : HitTestMode.Default)
        .accessibilityLevel(this.isSearchExpanded ? 'no-hide-descendants' : 'yes')
        .onClick((): void => {
          if (!this.isSearchExpanded) {
            this.searchIconPlayTick += 1
            this.expandSearch()
          }
        })
      }

      if (this.isSearchExpanded) {
        TextInput({ text: this.searchText, placeholder: $r('app.string.search_sessions_placeholder') })
          .id(this.searchInputFocusId)
          .width('100%')
          .height(DRAWN_TITLE_ACTION_SIZE)
          .borderRadius(DRAWN_TITLE_ACTION_SIZE / 2)
          .padding({ left: DRAWN_TITLE_ACTION_SIZE, right: 10 })
          .backgroundColor(Color.Transparent)
          .fontSize(16)
          .fontColor(getAppUiState().themeTextPrimary)
          .placeholderColor(getAppUiState().themeTextSecondary)
          .caretColor(this.themePrimary)
          .enterKeyType(EnterKeyType.Search)
          .cancelButton({ style: CancelButtonStyle.INPUT })
          .onChange((value: string): void => {
            this.searchText = value
            this.refreshSessionListProjection()
          })
          .onSubmit((): void => {
            this.clearSearchInputFocus()
          })
          .onAppear((): void => {
            this.scheduleSearchInputFocus(220)
          })
          .transition(TransitionEffect.OPACITY.animation({ duration: 140 }))
      }
    }
    .id('index_session_search_capsule')
    .width(this.getChatHeaderSearchCapsuleWidth())
    .height(DRAWN_TITLE_ACTION_SIZE)
    .clip(false)
    .translate({ x: this.getChatHeaderSearchCapsuleOffsetX() })
  }

  @Builder
  private ManuscriptChatSearchHeaderRow() {
    Row({ space: 6 }) {
      Button({ type: ButtonType.Normal, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(16)
          .fontColor([this.themePrimary])
      }
      .width(30)
      .height(30)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .borderRadius(0)
      .accessibilityText($r('app.string.action_back'))
      .onClick((): void => {
        this.collapseSearch()
      })

      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(15)
          .fontColor([getAppUiState().themeTextSecondary])
          .accessibilityLevel('no')

        TextInput({ text: this.searchText, placeholder: $r('app.string.search_sessions_placeholder') })
          .id(this.searchInputFocusId)
          .layoutWeight(1)
          .height(30)
          .borderRadius(0)
          .padding({ left: 0, right: 4 })
          .backgroundColor(Color.Transparent)
          .fontFamily(MANUSCRIPT_BODY_FONT)
          .fontSize(14)
          .fontColor(getAppUiState().themeTextPrimary)
          .placeholderColor(getAppUiState().themeTextSecondary)
          .caretColor(this.themePrimary)
          .enterKeyType(EnterKeyType.Search)
          .cancelButton({ style: CancelButtonStyle.INPUT })
          .onChange((value: string): void => {
            this.searchText = value
            this.refreshSessionListProjection()
          })
          .onSubmit((): void => {
            this.clearSearchInputFocus()
          })
          .onAppear((): void => {
            this.scheduleSearchInputFocus(220)
          })
      }
      .layoutWeight(1)
      .height(30)
      .border({ width: { bottom: 1 }, color: this.themePrimary })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(Index.TAB_TITLE_BAR_HEIGHT)
    .padding({
      left: this.getTabTitleHorizontalPadding(),
      right: this.getTabTitleHorizontalPadding()
    })
    .alignItems(VerticalAlign.Center)
    .transition(TransitionEffect.OPACITY.animation({ duration: 140 }))
  }

  @Builder
  private ChatListHeaderMainRow() {
    if (!this.isMultiSelectMode) {
      if (this.isManuscriptMode()) {
        if (this.isSearchExpanded) {
          this.ManuscriptChatSearchHeaderRow()
        } else {
          Row({ space: 8 }) {
            this.AssistantSwitchPill()

            Blank()

            this.ManuscriptChatHeaderActions()
          }
          .width('100%')
          .height(Index.TAB_TITLE_BAR_HEIGHT)
          .padding({
            left: this.getTabTitleHorizontalPadding(),
            right: this.getTabTitleHorizontalPadding()
          })
          .alignItems(VerticalAlign.Center)
          .clip(false)
        }
      } else {
        Row() {
          Stack({ alignContent: Alignment.Start }) {
            if (this.isSearchExpanded) {
              Row() {
                this.ChatHeaderSearchBackButton()
              }
              .height(DRAWN_TITLE_ACTION_SIZE)
              .alignItems(VerticalAlign.Center)
              .clip(false)
              .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ x: -8 })))
            } else {
              Row({ space: 8 }) {
                Row() {
                  this.AssistantSwitchPill()
                }
                .layoutWeight(1)
                .alignItems(VerticalAlign.Center)

                this.StandardChatHeaderActions()
              }
              .width('100%')
              .height(Index.TAB_TITLE_BAR_HEIGHT)
              .alignItems(VerticalAlign.Center)
              .clip(false)
              .transition(TransitionEffect.OPACITY.animation({ duration: 120 }))
            }

            if (this.getChatHeaderContentWidth() > 0) {
              this.ChatHeaderSearchCapsule()
            }
          }
          .width('100%')
          .height(Index.TAB_TITLE_BAR_HEIGHT)
          .clip(false)
          .onSizeChange((_previous: SizeOptions, current: SizeOptions): void => {
            const measuredWidth = Number(current.width)
            if (Number.isFinite(measuredWidth) && measuredWidth > 0) {
              this.chatHeaderContentWidth = measuredWidth
            }
          })
        }
        .width('100%')
        .height(Index.TAB_TITLE_BAR_HEIGHT)
        .padding({
          left: this.getTabTitleHorizontalPadding(),
          right: this.getTabTitleHorizontalPadding()
        })
        .alignItems(VerticalAlign.Center)
        .clip(false)
      }
    } else {
      Row() {
        Text($r('app.string.select_conversations'))
          .fontSize(this.isManuscriptMode() ? 18 : Index.TAB_TITLE_FONT_SIZE)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))

        Blank()

        if (this.isManuscriptMode()) {
          this.ManuscriptChatHeaderActions()
        }
      }
      .width('100%')
      .height(Index.TAB_TITLE_BAR_HEIGHT)
      .padding({
        left: this.getTabTitleHorizontalPadding(),
        right: this.getTabTitleHorizontalPadding()
      })
      .alignItems(VerticalAlign.Center)
    }
  }

  @Builder
  private ChatListPanelContent(topSpacerHeight: number = 0) {
    Column() {
      if (this.sessionListLoadState !== 'ready') {
        Column() {
          if (topSpacerHeight > 0) {
            Column()
              .width('100%')
              .height(topSpacerHeight)
          }

          Column() {
            LoadingProgress()
              .width(48)
              .height(48)
              .color(this.themePrimary)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
      } else if (this.assistantSessionCount === 0) {
        Column() {
          if (topSpacerHeight > 0) {
            Column()
              .width('100%')
              .height(topSpacerHeight)
          }

          IndexEmptyStateCard({
            icon: $r('sys.symbol.ellipsis_message'),
            title: $r('app.string.no_sessions'),
            description: $r('app.string.start_new_chat'),
            showButton: true,
            buttonText: $r('app.string.new_chat'),
            onButtonClick: (): void => {
              this.openChatRoute({} as ChatPageRouteParams)
            }
          })
        }
        .width('100%')
        .layoutWeight(1)
      } else if (this.filteredSessionCount === 0) {
        Column() {
          if (topSpacerHeight > 0) {
            Column()
              .width('100%')
              .height(topSpacerHeight)
          }

          if (this.searchText.trim() === '' && !this.isFavoriteFilterActive() && this.dittoState.newCardCount > 0) {
            Column({ space: 10 }) {
              ForEach(
                this.dittoState.cards.filter((card: DittoCard) => card.status === DittoCardStatus.NEW),
                (card: DittoCard) => {
                  DittoPinnedCardRow({
                    card: card,
                    compact: false,
                    onOpenCard: (cardId: string): void => {
                      requestOpenDittoDesk(cardId)
                    }
                  })
                },
                (card: DittoCard): string => `${card.id}_${card.status}_${card.createdAt}`
              )
            }
            .width('100%')
            .padding({
              left: Index.TAB_CONTENT_HORIZONTAL_PADDING,
              right: Index.TAB_CONTENT_HORIZONTAL_PADDING,
              top: 4,
              bottom: 8
            })
          }

          if (this.searchText.trim() !== '') {
            IndexEmptyStateCard({
              icon: $r('sys.symbol.magnifyingglass'),
              title: $r('app.string.no_search_results'),
              description: $r('app.string.try_different_keyword')
            })
          } else if (this.isFavoriteFilterActive()) {
            IndexEmptyStateCard({
              icon: $r('sys.symbol.archivebox'),
              title: $r('app.string.no_favorite_sessions'),
              description: $r('app.string.favorite_sessions_hint')
            })
          } else {
            IndexEmptyStateCard({
              icon: $r('sys.symbol.ellipsis_message'),
              title: $r('app.string.no_sessions'),
              description: $r('app.string.start_new_chat'),
              showButton: true,
              buttonText: $r('app.string.new_chat'),
              onButtonClick: (): void => {
                this.openChatRoute({} as ChatPageRouteParams)
              }
            })
          }
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        Column() {
          IndexSessionListSection({
            horizontalPadding: Index.TAB_CONTENT_HORIZONTAL_PADDING,
            sessionGroups: this.sessionListGroups,
            sessionListScroller: this.sessionListScroller,
            isMultiSelectMode: this.isMultiSelectMode,
            selectedSessionIds: this.selectedSessionIds,
            activeSessionId: this.getActiveSessionIdForChatList(),
            topSpacerHeight: topSpacerHeight,
            bottomSpacerHeight: this.getSessionListBottomSpacerHeight(),
            showFavoriteFilterSummary: this.isFavoriteFilterActive(),
            favoriteFilterCountText: this.getFilterCountText(),
            onGetGroupTitle: (groupKey: string): Resource => {
              return getSessionGroupTitle(groupKey)
            },
            onToggleSelection: (sessionId: string): void => {
              this.handleSessionCardClick(sessionId)
            },
            onOpenSession: (session: ChatSession): void => {
              this.openChatRoute({
                sessionId: session.id,
                sessionTitle: session.title,
                modelId: session.modelId,
                providerId: session.providerId
              } as ChatPageRouteParams)
            },
            onDeleteSession: (sessionId: string): void => {
              this.confirmDeleteSession(sessionId)
            },
            onEnterMultiSelect: (sessionId: string): void => {
              this.handleEnterMultiSelectMode(sessionId)
            },
            onShareSession: (session: ChatSession): void => {
              this.handleShareSession(session)
            },
            onCopySessionLink: (session: ChatSession): void => {
              this.handleCopySessionLink(session)
            },
            onTogglePin: (session: ChatSession): void => {
              void this.handleTogglePinSession(session)
            },
            onToggleFavorite: (session: ChatSession): void => {
              this.handleToggleFavoriteSession(session)
            },
            onRegenerateTitle: (session: ChatSession): void => {
              void this.handleRegenerateSessionTitle(session)
            },
            onCustomizeIcon: (session: ChatSession): void => {
              this.openSessionIconPicker(session)
            }
          })
          .width('100%')
          .height('100%')
        }
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(this.pageBackgroundColor)
  }

  @Builder
  private ChatListViewportContent() {
    Column() {
      this.ChatListPanelContent(this.getChatListTopSpacerHeight())
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageBackgroundColor)
  }

  @Builder
  private CompactChatListViewport() {
    Column() {
      this.ChatListViewportContent()
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ChatListPanel() {
    if (this.isExpandedLayout()) {
      Stack({ alignContent: Alignment.Bottom }) {
        this.ChatListViewportContent()

        if (!this.isMultiSelectMode) {
          this.FloatingActionButton()
        }

        if (this.isMultiSelectMode) {
          Column() {
            MultiSelectToolbar({
              selectedCount: this.selectedSessionIds.length,
              totalCount: this.filteredSessionCount,
              onSelectAll: () => {
                this.handleSelectAllSessions()
              },
              onDelete: () => {
                this.handleDeleteSelectedSessions()
              },
              onShare: () => {
                this.handleShareSelectedSessions()
              },
              onCancel: () => {
                this.handleExitMultiSelectMode()
              }
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          .padding({ left: 12, right: 12, bottom: this.getCompactMultiSelectToolbarBottomInsetVp() })
          .hitTestBehavior(HitTestMode.Transparent)
          .onAreaChange((_oldArea: Area, newArea: Area) => {
            this.handleCompactMultiSelectToolbarAreaChange(newArea)
          })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.pageBackgroundColor)
    } else {
      Stack({ alignContent: Alignment.Bottom }) {
        this.CompactChatListViewport()

        if (this.isMultiSelectMode) {
          Column() {
            ChatMultiSelectToolbar({
              selectedCount: this.selectedSessionIds.length,
              totalCount: this.filteredSessionCount,
              onSelectAll: () => {
                this.handleSelectAllSessions()
              },
              onDelete: () => {
                this.handleDeleteSelectedSessions()
              },
              onShare: () => {
                this.handleShareSelectedSessions()
              },
              onCancel: () => {
                this.handleExitMultiSelectMode()
              }
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          .padding({ left: 12, right: 12, bottom: this.getCompactMultiSelectToolbarBottomInsetVp() })
          .position({ x: 0, y: '100%' })
          .translate({ y: '-100%', x: 0 })
          .hitTestBehavior(HitTestMode.Transparent)
          .onAreaChange((_oldArea: Area, newArea: Area) => {
            this.handleCompactMultiSelectToolbarAreaChange(newArea)
          })
        }
      }
      .width('100%')
      .height('100%')
    }
  }

  @Builder
  FloatingActionButton() {
    Stack() {
      InteractiveMaterialButton({
        surfaceWidth: INDEX_NEW_CHAT_FAB_SIZE,
        surfaceHeight: INDEX_NEW_CHAT_FAB_SIZE,
        buttonType: ButtonType.Circle,
        materialColor: this.themePrimary,
        applyShadow: true,
        buttonShadow: this.getFabShadow(14),
        onActivate: () => {
          this.fabPressed = false
          this.addIconPlayTick += 1
          this.openChatRoute({} as ChatPageRouteParams)
        }
      }) {
        NavIcon({
          iconKey: NavIconKey.ADD,
          iconSize: 24,
          white: true,
          playTick: this.addIconPlayTick
        })
      }
    }
    .width(INDEX_NEW_CHAT_FAB_SIZE)
    .height(INDEX_NEW_CHAT_FAB_SIZE)
    .clip(false)
    .position({ x: this.shouldPlaceFabOnLeft() ? 0 : '100%', y: '100%' })
    .translate({ x: this.getFabOffsetX(), y: this.getFabOffsetY() })
    .animation({
      duration: 420,
      curve: curves.springMotion(0.75, 0.86)
    })
  }

  // 多选模式下点击防抖
  private isProcessingClick: boolean = false

  private handleSessionCardClick(sessionId: string): void {
    // 防止重复点击
    if (this.isProcessingClick) {
      return
    }
    this.isProcessingClick = true

    // 执行切换
    this.handleToggleSessionSelection(sessionId)

    // 100ms 后重置标志
    setTimeout(() => {
      this.isProcessingClick = false
    }, 100)
  }

  @Builder
  SettingsNavigationContent() {
    IndexSettingsPanel({
      sidebarMode: this.isSettingsSplitMode(),
      selectedRouteName: this.currentSettingsRouteName,
      highlightSelection: this.isSettingsSplitMode(),
      onOpenModelManage: (): void => {
        this.openSettingsDestination(SettingsRouteName.MODEL_MANAGE)
      },
      onOpenDefaultModel: (): void => {
        this.openSettingsDestination(SettingsRouteName.DEFAULT_MODEL)
      },
      onOpenToolsCenter: (): void => {
        this.openSettingsDestination(SettingsRouteName.TOOLS_CENTER)
      },
      onOpenSystemPrompt: (): void => {
        this.openSettingsDestination(SettingsRouteName.SYSTEM_PROMPT)
      },
      onOpenChatInput: (): void => {
        this.openSettingsPanelEntry(SettingsRouteName.CHAT_INPUT, SettingsSheetType.CHAT_INPUT)
      },
      onOpenTTS: (): void => {
        this.openSettingsDestination(SettingsRouteName.TTS)
      },
      onOpenHandAdaptive: (): void => {
        this.openSettingsPanelEntry(SettingsRouteName.HAND_ADAPTIVE, SettingsSheetType.HAND_ADAPTIVE)
      },
      onOpenTheme: (): void => {
        this.openSettingsDestination(SettingsRouteName.THEME_MODE)
      },
      onOpenLanguage: (): void => {
        this.openSettingsPanelEntry(SettingsRouteName.LANGUAGE, SettingsSheetType.LANGUAGE)
      },
      onOpenNotification: (): void => {
        this.openSettingsPanelEntry(SettingsRouteName.NOTIFICATION, SettingsSheetType.NOTIFICATION)
      },
      onOpenExportData: (): void => {
        this.openSettingsDestination(SettingsRouteName.EXPORT_DATA)
      },
      onOpenImportData: (): void => {
        this.openSettingsDestination(SettingsRouteName.IMPORT_DATA)
      },
      onOpenWebDAVSync: (): void => {
        this.openSettingsDestination(SettingsRouteName.WEBDAV_SYNC)
      },
      onOpenUsageStats: (): void => {
        this.openSettingsDestination(SettingsRouteName.USAGE_STATS)
      },
      onOpenAbout: (): void => {
        this.openSettingsDestination(SettingsRouteName.ABOUT)
      }
    })
  }

  @Builder
  private SettingsNavigationScrollableContent() {
    Scroll(this.settingsRootScroller) {
      Column() {
        Blank()
          .width('100%')
          .height(this.getSettingsListTopSpacerHeight())

        if (this.isManuscriptMode()) {
          ManuscriptPageTitle({
            title: $r('app.string.tab_settings'),
            subtitle: pickLocalizedText('偏好目录', 'INDEX OF PREFERENCES'),
            subtitleColor: $r('app.color.text_caption')
          })
        }

        this.SettingsNavigationContent()

        if (!this.isSettingsSplitMode()) {
          Blank()
            .width('100%')
            .height(this.getCompactTabsBottomInset() + 12)
        }
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .backgroundColor(this.pageBackgroundColor)
    .onScrollStart((): void => {
      closeSettingsIconMountWindow()
    })
  }

  @Builder
  private CompactSettingsTitleStackBuilder() {
    if (this.isManuscriptMode()) {
      Column()
        .width('100%')
        .height(Index.TAB_TITLE_BAR_HEIGHT)
    } else {
      Row() {
        Text($r('app.string.tab_settings'))
          .fontSize(Index.TAB_TITLE_FONT_SIZE)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .textAlign(TextAlign.Start)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .height(Index.TAB_TITLE_BAR_HEIGHT)
      .padding({
        left: this.getTabTitleHorizontalPadding(),
        right: this.getTabTitleHorizontalPadding()
      })
      .alignItems(VerticalAlign.Center)
      .translate({ y: Index.TAB_TITLE_VERTICAL_OFFSET })
      .renderGroup(false)
    }
  }

  private getCompactSettingsTitleBarOptions(): HdsNavigationTitleBarOptions {
    const options = new HdsTopNavigationBlurOptions()
    options.startPaddingVp = Index.TAB_TITLE_BAR_HORIZONTAL_PADDING
    options.endPaddingVp = Index.TAB_TITLE_BAR_HORIZONTAL_PADDING
    options.materialType = this.materialType
    options.materialLevel = this.materialLevel
    options.windowWidthVp = this.windowWidthVp
    options.windowHeightVp = this.windowHeightVp
    options.maskExtraHeightVp = this.getCompactSettingsTitleBarMaskExtraHeight()
    options.blurEffectiveEndOffsetVp = getHdsTopNavigationBlurEffectiveEndOffset(this.windowWidthVp,
      this.windowHeightVp)
    options.stackBuilder = (): void => this.CompactSettingsTitleStackBuilder()
    return buildHdsTopNavigationTitleBarOptions(options, this)
  }

  @Builder
  private CompactSettingsRootContent() {
    Column() {
      Column() {
        this.SettingsNavigationScrollableContent()
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
  }

  private shouldIgnoreCompactSettingsTopSafeArea(): boolean {
    return true
  }

  private getCompactTabsBarHeight(): number {
    return Index.COMPACT_TABS_BAR_HEIGHT
  }

  @Builder
  SettingsTab() {
    if (this.isSettingsSplitMode()) {
      HdsNavigation(this.settingsNavPathStack) {
        this.SettingsNavigationScrollableContent()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.pageBackgroundColor)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
      .titleBar(this.getCompactSettingsTitleBarOptions())
      .titleMode(HdsNavigationTitleMode.MINI)
      .systemBarStyle(
        { statusBarContentColor: getHdsStatusBarContentColor() },
        { statusBarContentColor: getHdsStatusBarContentColor() }
      )
      .mode(NavigationMode.Split)
      .navBarWidth(this.getExpandedSettingsListWidth())
      .navBarWidthRange({
        minWidth: EXPANDED_SPLIT_LIST_MIN_WIDTH_VP,
        maxWidth: EXPANDED_SPLIT_LIST_MAX_WIDTH_VP
      })
      .minContentWidth(EXPANDED_SPLIT_DETAIL_MIN_WIDTH_VP)
      .hideBackButton(true)
      .hideToolBar(true)
      .onAppear(() => {
        this.ensureSettingsSplitLandingRoute()
      })
    } else {
      HdsNavigation(this.settingsNavPathStack) {
        this.CompactSettingsRootContent()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.pageBackgroundColor)
      .titleBar(this.getCompactSettingsTitleBarOptions())
      .titleMode(HdsNavigationTitleMode.MINI)
      .systemBarStyle(
        { statusBarContentColor: getHdsStatusBarContentColor() },
        { statusBarContentColor: getHdsStatusBarContentColor() }
      )
      .ignoreLayoutSafeArea(
        [LayoutSafeAreaType.SYSTEM],
        this.shouldIgnoreCompactSettingsTopSafeArea() ? [LayoutSafeAreaEdge.TOP] : []
      )
      .mode(NavigationMode.Stack)
      .navBarWidth(this.isExpandedLayout() ? '100%' : this.windowWidthVp)
      .hideBackButton(true)
      .hideToolBar(true)
    }
  }

  private getActiveSettingsSheetHeight(): SheetSize {
    return SheetSize.FIT_CONTENT
  }

  @Builder
  SettingsSheetBuilder() {
    HdsSheetContainer({
      title: getSettingsSheetTitleText(this.activeSettingsSheetType),
      titleFont: getSettingsTypography().pageTitle,
      titleColor: getAppUiState().themeTextPrimary,
      fillHeight: false,
      initialFitHeight: 280,
      onBack: (): void => {
        this.closeAllSettingsSheets()
      }
    }) {
      Column() {
        Column() {
          IndexSettingsSheetContent({
            settingsSheetType: this.activeSettingsSheetType,
            currentThemeMode: this.currentThemeMode,
            currentLanguage: this.currentLanguage,
            notifyEnabled: this.notifyEnabled,
            notifyOnComplete: this.notifyOnComplete,
            notifyOnFailed: this.notifyOnFailed,
            chatInputEnterKeySend: this.chatInputEnterKeySend,
            chatHideThinking: this.chatHideThinking,
            chatOrderedResponseHistory: this.chatOrderedResponseHistory,
            chatPasteLongTextAsAttachment: this.chatPasteLongTextAsAttachment,
            chatInFlightSendAction: this.chatInFlightSendAction,
            chatAutoArchiveEnabled: this.chatAutoArchiveEnabled,
            chatAutoArchiveDays: this.chatAutoArchiveDays,
            handAdaptiveEnabled: this.handAdaptiveEnabled,
            handAdaptiveFollowTarget: this.handAdaptiveFollowTarget,
            handAdaptiveUnsupported: this.handAdaptiveUnsupported,
            callbacks: this.buildSettingsSheetCallbacks()
          })
        }
        .width('100%')
        .constraintSize({ maxWidth: 560 })
        .backgroundColor(Color.Transparent)
      }
      .width('100%')
      .padding({ top: 4, bottom: 8 })
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(Color.Transparent)
    }
  }

  @Builder
  ThemeSheetBuilder() {
    IndexSettingsSheetContent({
      settingsSheetType: SettingsSheetType.THEME,
      currentThemeMode: this.currentThemeMode,
      currentLanguage: this.currentLanguage,
      notifyEnabled: this.notifyEnabled,
      notifyOnComplete: this.notifyOnComplete,
      notifyOnFailed: this.notifyOnFailed,
      chatInputEnterKeySend: this.chatInputEnterKeySend,
      chatOrderedResponseHistory: this.chatOrderedResponseHistory,
      handAdaptiveEnabled: this.handAdaptiveEnabled,
      handAdaptiveFollowTarget: this.handAdaptiveFollowTarget,
      handAdaptiveUnsupported: this.handAdaptiveUnsupported,
      callbacks: this.buildSettingsSheetCallbacks()
    })
  }

  @Builder
  NotificationSheetBuilder() {
    IndexSettingsSheetContent({
      settingsSheetType: SettingsSheetType.NOTIFICATION,
      currentThemeMode: this.currentThemeMode,
      currentLanguage: this.currentLanguage,
      notifyEnabled: this.notifyEnabled,
      notifyOnComplete: this.notifyOnComplete,
      notifyOnFailed: this.notifyOnFailed,
      chatInputEnterKeySend: this.chatInputEnterKeySend,
      chatOrderedResponseHistory: this.chatOrderedResponseHistory,
      handAdaptiveEnabled: this.handAdaptiveEnabled,
      handAdaptiveFollowTarget: this.handAdaptiveFollowTarget,
      handAdaptiveUnsupported: this.handAdaptiveUnsupported,
      callbacks: this.buildSettingsSheetCallbacks()
    })
  }

  @Builder
  HandAdaptiveSheetBuilder() {
    IndexSettingsSheetContent({
      settingsSheetType: SettingsSheetType.HAND_ADAPTIVE,
      currentThemeMode: this.currentThemeMode,
      currentLanguage: this.currentLanguage,
      notifyEnabled: this.notifyEnabled,
      notifyOnComplete: this.notifyOnComplete,
      notifyOnFailed: this.notifyOnFailed,
      chatInputEnterKeySend: this.chatInputEnterKeySend,
      chatOrderedResponseHistory: this.chatOrderedResponseHistory,
      handAdaptiveEnabled: this.handAdaptiveEnabled,
      handAdaptiveFollowTarget: this.handAdaptiveFollowTarget,
      handAdaptiveUnsupported: this.handAdaptiveUnsupported,
      callbacks: this.buildSettingsSheetCallbacks()
    })
  }

  private buildSettingsSheetCallbacks(): IndexSettingsSheetActionCallbacks {
    const callbacks = new IndexSettingsSheetActionCallbacks()
    callbacks.onSelectTheme = async (mode: ThemeMode): Promise<void> => {
      this.currentThemeMode = mode
      this.syncSettingsSummaryToStorage()
      this.closeAllSettingsSheets()
      try {
        await this.settingsManager.setThemeMode(mode)
      } catch (error) {
        console.error('Index', `Failed to set theme mode: ${JSON.stringify(error)}`)
        this.refreshSettingsState()
      }
    }
    callbacks.onSelectLanguage = async (language: AppLanguage): Promise<void> => {
      this.currentLanguage = language
      this.syncSettingsSummaryToStorage()
      this.closeAllSettingsSheets()
      try {
        await this.settingsManager.setLanguage(language)
      } catch (error) {
        console.error('Index', `Failed to set language: ${JSON.stringify(error)}`)
        this.refreshSettingsState()
      }
    }
    callbacks.onToggleHandAdaptiveEnabled = (value: boolean): void => {
      this.handleHandAdaptiveEnabledChanged(value)
    }
    callbacks.onSelectHandAdaptiveFollowTarget = (value: HandAdaptiveFollowTarget): void => {
      this.handleHandAdaptiveFollowTargetChanged(value)
    }
    callbacks.onToggleNotifyEnabled = async (value: boolean): Promise<void> => {
      this.notifyEnabled = value
      this.syncSettingsSummaryToStorage()
      await this.settingsManager.setNotificationEnabled(value)
    }
    callbacks.onToggleNotifyOnComplete = async (value: boolean): Promise<void> => {
      this.notifyOnComplete = value
      this.syncSettingsSummaryToStorage()
      await this.settingsManager.setNotifyOnCompleteEnabled(value)
    }
    callbacks.onToggleNotifyOnFailed = async (value: boolean): Promise<void> => {
      this.notifyOnFailed = value
      this.syncSettingsSummaryToStorage()
      await this.settingsManager.setNotifyOnFailedEnabled(value)
    }
    callbacks.onToggleChatInputEnterKeySend = async (value: boolean): Promise<void> => {
      this.chatInputEnterKeySend = value
      this.syncSettingsSummaryToStorage()
      await this.settingsManager.setChatInputEnterKeySend(value)
    }
    callbacks.onToggleChatHideThinking = async (value: boolean): Promise<void> => {
      this.chatHideThinking = value
      this.syncSettingsSummaryToStorage()
      await this.settingsManager.setChatHideThinking(value)
    }
    callbacks.onToggleChatOrderedResponseHistory = async (value: boolean): Promise<void> => {
      this.chatOrderedResponseHistory = value
      this.syncSettingsSummaryToStorage()
      await this.settingsManager.setChatOrderedResponseHistory(value)
    }
    callbacks.onToggleChatPasteLongTextAsAttachment = async (value: boolean): Promise<void> => {
      this.chatPasteLongTextAsAttachment = value
      this.syncSettingsSummaryToStorage()
      await this.settingsManager.setChatPasteLongTextAsAttachment(value)
    }
    callbacks.onSelectChatInFlightSendAction = async (action: ChatInFlightSendAction): Promise<void> => {
      this.chatInFlightSendAction = action
      this.syncSettingsSummaryToStorage()
      await this.settingsManager.setChatInFlightSendAction(action)
    }
    callbacks.onToggleChatAutoArchiveEnabled = async (value: boolean): Promise<void> => {
      this.chatAutoArchiveEnabled = value
      this.syncSettingsSummaryToStorage()
      await this.settingsManager.setChatAutoArchiveEnabled(value)
    }
    callbacks.onSelectChatAutoArchiveDays = async (days: number): Promise<void> => {
      this.chatAutoArchiveDays = days
      this.syncSettingsSummaryToStorage()
      await this.settingsManager.setChatAutoArchiveDays(days)
    }
    callbacks.onOpenSystemNotificationSettings = (): void => {
      this.openSystemNotificationSettings()
    }
    return callbacks
  }

  // ========== 系统提示词 ==========

  private async openSystemPromptSheet(): Promise<void> {
    const saved = await this.preferencesService.getString(
      PreferenceKeys.CUSTOM_SYSTEM_PROMPT,
      getDefaultSystemPromptTemplate(getAppPromptLanguage())
    )
    this.customSystemPrompt = normalizeSystemPromptTemplate(saved, getAppPromptLanguage())
    this.showSystemPromptSheet = true
  }

  private async saveSystemPrompt(): Promise<void> {
    const normalizedTemplate = normalizeSystemPromptTemplate(this.customSystemPrompt, getAppPromptLanguage())
    this.customSystemPrompt = normalizedTemplate
    await this.preferencesService.setString(PreferenceKeys.CUSTOM_SYSTEM_PROMPT, normalizedTemplate)
    this.showIndexSnack($r('app.string.system_prompt_saved'), 2000, SnackBarTone.SUCCESS)
    this.showSystemPromptSheet = false
  }

  private resetSystemPrompt(): void {
    this.customSystemPrompt = getDefaultSystemPromptTemplate(getAppPromptLanguage())
  }

  @Builder
  SystemPromptSheetBuilder() {
    HdsSheetContainer({
      title: $r('app.string.system_prompt_edit_title'),
      fillHeight: true,
      onBack: (): void => {
        this.showSystemPromptSheet = false
      }
    }) {
      Column() {
        Text($r('app.string.system_prompt_hint'))
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .textAlign(TextAlign.Start)
          .padding({ left: 16, right: 16, top: 4, bottom: 8 })
          .width('100%')

        PromptTemplateEditor({
          editorId: 'system_prompt_sheet_editor',
          text: this.customSystemPrompt,
          variables: SYSTEM_PROMPT_VARIABLES,
          placeholder: $r('app.string.system_prompt_placeholder'),
          onTextChange: (value: string): void => { this.customSystemPrompt = value }
        })
        .padding({ left: 16, right: 16 })
        .layoutWeight(1)

        SystemPromptActions({
          onReset: () => this.resetSystemPrompt(),
          onSave: () => { this.saveSystemPrompt() }
        })
          .padding({ left: 16, right: 16, top: 12, bottom: 12 + this.px2vp(this.bottomAvoidHeight) })
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // ========== 多选模式相关方法 ==========

  // 处理主题配色选择
  private async handleColorThemeSelected(theme: ColorTheme): Promise<void> {
    // 先本地更新，确保摘要先刷新，再持久化
    this.currentColorTheme = theme
    this.syncSettingsSummaryToStorage()
    this.closeAllSettingsSheets()
    try {
      await this.settingsManager.setColorTheme(theme)
      this.showIndexSnack($r('app.string.theme_switched'), 2000, SnackBarTone.SUCCESS)
    } catch (error) {
      console.error('Index', `Failed to set color theme: ${JSON.stringify(error)}`)
      this.refreshSettingsState()
    }
  }

  private async openSystemNotificationSettings(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext
      await notificationManager.openNotificationSettings(context)
    } catch (error) {
      console.error('Index', `Failed to open notification settings: ${JSON.stringify(error)}`)
      this.showIndexSnack($r('app.string.notification_open_settings_failed'), 2000, SnackBarTone.ERROR)
    }
  }

  // 进入多选模式
  private handleEnterMultiSelectMode(sessionId: string): void {
    this.clearSearchInputFocus()
    this.isMultiSelectMode = true
    this.selectedSessionIds = [sessionId]
  }

  // 退出多选模式
  private handleExitMultiSelectMode(): void {
    this.isMultiSelectMode = false
    this.selectedSessionIds = []
  }

  // 切换会话选中状态
  private handleToggleSessionSelection(sessionId: string): void {
    this.selectedSessionIds = toggleSelectionById(this.selectedSessionIds, sessionId)
  }

  // 全选/取消全选
  private handleSelectAllSessions(): void {
    if (this.filteredSessionCount === 0) {
      return
    }

    const filteredIds: string[] = []
    for (const group of this.sessionListGroups) {
      for (const session of group.sessions) {
        filteredIds.push(session.id)
      }
    }
    const selectedFilteredCount = countSelectedIdsInCandidates(this.selectedSessionIds, filteredIds)

    if (selectedFilteredCount === filteredIds.length) {
      this.selectedSessionIds = removeCandidateIds(this.selectedSessionIds, filteredIds)
    } else {
      this.selectedSessionIds = mergeSelectAllIds(this.selectedSessionIds, filteredIds)
    }
  }

  @Builder
  private ConversationIconPickerSheetBuilder() {
    ConversationIconPickerSheet({
      sessionTitle: this.iconPickerTargetSession !== null ? this.iconPickerTargetSession.title : '',
      initialIconCategory: this.iconPickerTargetSession !== null ? this.iconPickerTargetSession.iconCategory : '',
      onConfirm: (iconCategory: string): void => {
        void this.handleConfirmCustomSessionIcon(iconCategory)
      },
      onClose: (): void => {
        this.showConversationIconPickerSheet = false
        this.iconPickerTargetSession = null
      }
    })
  }

  private openSessionIconPicker(session: ChatSession): void {
    this.iconPickerTargetSession = session
    this.showConversationIconPickerSheet = true
  }

  private async handleConfirmCustomSessionIcon(iconCategory: string): Promise<void> {
    const target = this.iconPickerTargetSession
    this.showConversationIconPickerSheet = false
    this.iconPickerTargetSession = null
    if (target === null) {
      return
    }
    try {
      await this.chatViewModel.updateSessionIconCategory(target.id, iconCategory)
      target.iconCategory = iconCategory
      this.refreshSessionListProjection()
      this.showIndexSnack(pickLocalizedText('对话图标已更新', 'Conversation icon updated'), 2000, SnackBarTone.SUCCESS)
    } catch (_error) {
      this.showIndexSnack(pickLocalizedText('更新图标失败，请重试', 'Failed to update icon. Try again.'), 2000, SnackBarTone.ERROR)
    }
  }

  private async handleRegenerateSessionTitle(session: ChatSession): Promise<void> {
    if (this.regeneratingSessionId !== '') {
      this.showIndexSnack($r('app.string.generating_title'), 1800)
      return
    }
    this.regeneratingSessionId = session.id
    this.showIndexSnack($r('app.string.generating_title'), 2000)
    try {
      const details: TitleUpdateDetails = await this.chatViewModel.regenerateTitleForSession(session.id)
      session.title = details.title
      session.iconCategory = details.iconCategory
      this.refreshSessionListProjection()
      if (getAppUiState().personalizedConversationIconsEnabled) {
        const titleStatus = details.titleChanged
          ? pickLocalizedText('标题已更新', 'Title updated')
          : pickLocalizedText('标题未变化', 'Title unchanged')
        const iconStatus = details.iconChanged
          ? pickLocalizedText('图标已更新', 'icon updated')
          : pickLocalizedText('图标未变化', 'icon unchanged')
        const sep = pickLocalizedText('，', ', ')
        const tone = details.titleChanged || details.iconChanged ? SnackBarTone.SUCCESS : SnackBarTone.DEFAULT
        this.showIndexSnack(`${titleStatus}${sep}${iconStatus}`, 2500, tone)
      } else {
        const titleMsg = details.titleChanged
          ? pickLocalizedText('标题已更新', 'Title updated')
          : pickLocalizedText('标题未变化', 'Title unchanged')
        this.showIndexSnack(titleMsg, 2000, details.titleChanged ? SnackBarTone.SUCCESS : SnackBarTone.DEFAULT)
      }
    } catch (error) {
      const msg = error instanceof Error ? error.message : ''
      if (msg.includes('No chat messages')) {
        this.showIndexSnack($r('app.string.chat_empty'), 2000, SnackBarTone.ERROR)
      } else {
        this.showIndexSnack($r('app.string.title_generate_failed_config'), 2500, SnackBarTone.ERROR)
      }
    } finally {
      this.regeneratingSessionId = ''
    }
  }

  private async handleTogglePinSession(session: ChatSession): Promise<void> {
    const isPinned = await this.chatViewModel.toggleSessionPinned(session.id)
    session.isPinned = isPinned
    session.pinnedAt = isPinned ? Date.now() : 0
    this.sessions = [...this.sessions]
    this.refreshSessionListProjection()
    this.showIndexSnack(isPinned ? $r('app.string.conversation_pinned') :
      $r('app.string.conversation_unpinned'), 2000, SnackBarTone.SUCCESS)
    await this.loadSessions()
  }

  private handleCopySessionLink(session: ChatSession): void {
    if (copySessionDeepLink(session.id, session.title)) {
      this.showIndexSnack($r('app.string.conversation_link_copied'), 2000, SnackBarTone.SUCCESS)
    }
  }

  private handleToggleFavoriteSession(session: ChatSession): void {
    if (!session.isFavorite) {
      const title = session.title.trim()
      this.getUIContext().showAlertDialog({
        title: $r('app.string.archive_chat'),
        message: title !== '' ? $r('app.string.archive_named_chat_confirm', title) : $r('app.string.archive_session_confirm'),
        systemMaterial: createAppImmersiveMaterial(),
        autoCancel: true,
        alignment: DialogAlignment.Center,
        primaryButton: {
          value: $r('app.string.cancel'),
          action: () => {
          }
        },
        secondaryButton: {
          value: $r('app.string.menu_favorite'),
          fontColor: this.themePrimary,
          action: async () => {
            await this.executeToggleArchiveSession(session)
          }
        }
      })
      return
    }
    void this.executeToggleArchiveSession(session)
  }

  private async executeToggleArchiveSession(session: ChatSession): Promise<void> {
    const isArchived = await this.chatViewModel.toggleSessionFavorite(session.id)
    session.isFavorite = isArchived
    // 触发 sessions 的 @State 更新，确保列表与 swipeAction 立即按归档状态重渲染
    this.sessions = [...this.sessions]
    this.refreshSessionListProjection()
    this.showIndexSnack(isArchived ? $r('app.string.conversation_favorited') :
    $r('app.string.conversation_unfavorited'), 2000, SnackBarTone.SUCCESS)
    await this.loadSessions()
  }

  // 删除选中的会话
  private async handleDeleteSelectedSessions(): Promise<void> {
    if (this.selectedSessionIds.length === 0) {
      return
    }

    this.getUIContext().showAlertDialog({
      title: $r('app.string.delete_chat'),
      message: $r('app.string.delete_selected_conversations_confirm'),
      systemMaterial: createAppImmersiveMaterial(),
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: '#FF3B30',
        action: async () => {
          // 批量删除
          for (let i = 0; i < this.selectedSessionIds.length; i++) {
            await this.chatViewModel.deleteSession(this.selectedSessionIds[i])
          }

          // 更新列表
          await this.loadSessions()

          // 退出多选模式
          this.handleExitMultiSelectMode()

          this.showIndexSnack($r('app.string.conversations_deleted'), 2000, SnackBarTone.SUCCESS)
        }
      }
    })
  }

  // 分享选中的会话
  private async handleShareSelectedSessions(): Promise<void> {
    if (this.selectedSessionIds.length === 0) {
      return
    }

    // 目前只支持单个会话分享，多个会话分享比较复杂
    if (this.selectedSessionIds.length > 1) {
      this.showIndexSnack($r('app.string.single_session_share_only'), 2000, SnackBarTone.ERROR)
      return
    }

    // 获取选中的会话
    const sessionId = this.selectedSessionIds[0]
    const session = this.sessions.find(s => s.id === sessionId)

    if (session === undefined) {
      return
    }

    // 加载会话消息
    const fullSession = await this.chatViewModel.loadSession(sessionId)
    if (fullSession === null || fullSession.messages.length === 0) {
      this.showIndexSnack($r('app.string.conversation_content_empty'), 2000, SnackBarTone.ERROR)
      return
    }

    // 设置分享消息并打开分享预览
    this.shareMessages = fullSession.messages
    this.shareSessionTitle = fullSession.title
    this.shareModelId = fullSession.modelId
    this.showSharePreview = true
  }

  // 分享单个会话
  private async handleShareSession(session: ChatSession): Promise<void> {
    // 加载会话消息
    const fullSession = await this.chatViewModel.loadSession(session.id)
    if (fullSession === null || fullSession.messages.length === 0) {
      this.showIndexSnack($r('app.string.conversation_content_empty'), 2000, SnackBarTone.ERROR)
      return
    }

    // 设置分享消息并打开分享预览
    this.shareMessages = fullSession.messages
    this.shareSessionTitle = fullSession.title
    this.shareModelId = fullSession.modelId
    this.showSharePreview = true
  }
}
