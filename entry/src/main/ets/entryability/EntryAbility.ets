import { getBuiltinBrowserManager } from '../services/BuiltinBrowserManager'
import { AbilityConstant, bundleManager, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { display, window } from '@kit.ArkUI';
import { getPreferencesService, PreferenceKeys, ThemeMode, AppLanguage } from '../services/PreferencesService';
import { SettingsChangeCallback } from '../viewmodels/SettingsManager';
import { WindowManager } from '@kit.SpeechKit';
import { AppStorageKeys } from '../config/AppStorageKeys';
import { AppError } from '../models/AppError';
import { ServiceRegistry } from '../services/ServiceRegistry';
import { getTTSService } from '../services/TTSService';
import { IconDownloadCache } from '../services/IconDownloadCache';
import { isExpandedLayoutClass, resolveLayoutSizeClass } from '../config/LayoutProfile';
import { getAppUiState, setAppUiStateValue } from '../state/AppUiState';
import { WHATS_NEW_SHOWN_TOKEN, WHATS_NEW_TARGET_VERSION } from '../components/WhatsNewSheet';
import { resolvePendingUserAgreementMode } from '../config/UserAgreementConfig';
import { applyImagePreviewWindowBackground } from '../utils/ImagePreviewWindow';
import { DITTO_SIGNAL_APP_FOREGROUND, emitDittoSignal, requestOpenDittoDesk } from '../services/DittoSignals';
import { WINDOW_BECAME_ACTIVE_EVENT } from '../pages/index/IndexNavigationTabs';

const DOMAIN = 0x0000;

const STATUS_BAR_CONTENT_LIGHT = '#1F2329';
const STATUS_BAR_CONTENT_DARK = '#F5F7FA';

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;
  private windowStage: window.WindowStage | null = null;
  private settingsCallback: SettingsChangeCallback | null = null;
  private lastPreferredOrientation: window.Orientation | null = null;
  private foldStatusListenerRegistered: boolean = false;
  private readonly windowStageEventCallback = (event: window.WindowStageEventType): void => {
    this.handleWindowStageEvent(event);
  };
  private readonly windowEventCallback = (event: window.WindowEventType): void => {
    this.handleMainWindowEvent(event);
  };
  private readonly windowSizeChangeCallback = (size: window.Size): void => {
    this.updateLayoutProfile(size.width, size.height);
    this.applyAdaptiveWindowOrientation(Math.round(this.pxToVp(size.width)), Math.round(this.pxToVp(size.height)));
  };
  private readonly foldStatusChangeCallback = (_status: display.FoldStatus): void => {
    this.applyAdaptiveWindowOrientation();
  };
  // 启动时的关键初始化任务（偏好/数据库/主题等）。
  // 必须在 loadContent 之前完成，否则会出现“先默认主题后切换”的闪屏与设置项状态不同步。
  private servicesInitPromise: Promise<void> | null = null;
  // 记录系统真实色彩模式（不含应用层覆盖）。
  // 用于在切换到“跟随系统”瞬间正确判断深浅模式：此时 colorMode 参数为 NOT_SET，
  // 而 this.context.config.colorMode 在 setColorMode 异步生效前可能仍为旧的应用覆盖值。
  private systemColorMode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');

    this.handleChatWant(want)

    // 初始化服务
    this.servicesInitPromise = this.initializeServices();
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'testTag', 'Ability onNewWant');
    this.handleChatWant(want)
  }

  private handleChatWant(want: Want): void {
    if (want.parameters !== undefined && want.parameters !== null) {
      const action = want.parameters.action as string;
      if (action === 'newChat') {
        setAppUiStateValue(AppStorageKeys.OPEN_SESSION_PAYLOAD, '')
        setAppUiStateValue(AppStorageKeys.OPEN_NEW_CHAT, Date.now());
      } else if (action === 'openDitto') {
        const cardId = want.parameters.cardId as string
        requestOpenDittoDesk(cardId !== undefined ? cardId : '')
      } else if (action === 'openSession') {
        const payload = want.parameters.payload as string
        const sessionId = want.parameters.sessionId as string
        if (payload !== undefined && payload !== '') {
          setAppUiStateValue(AppStorageKeys.OPEN_SESSION_PAYLOAD, payload)
        } else if (sessionId !== undefined && sessionId !== '') {
          setAppUiStateValue(AppStorageKeys.OPEN_SESSION_PAYLOAD, JSON.stringify({
            sessionId: sessionId,
            taskId: '',
            source: 'notification',
            timestamp: Date.now()
          }))
        }
      }
    }
  }

  private async detectAppVersionUpgradeForStartupFocus(): Promise<void> {
    try {
      let currentVersionName = WHATS_NEW_TARGET_VERSION
      let currentVersionCode = 0
      try {
        const info = await bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT)
        if (info.versionName && info.versionName.trim().length > 0) {
          currentVersionName = info.versionName.trim()
        }
        if (typeof info.versionCode === 'number' && Number.isFinite(info.versionCode)) {
          currentVersionCode = info.versionCode
        }
      } catch (_bundleErr) {
      }
      const currentVersionKey = `${currentVersionName}#${currentVersionCode}`
      const prefs = getPreferencesService()
      const lastLaunchedVersion = await prefs.getLastLaunchedAppVersion()
      const whatsNewShownVersion = await prefs.getWhatsNewShownVersion()
      const acceptedAgreementVersion = await prefs.getUserAgreementAcceptedVersion()
      const isUpgradeOrFirstLaunch = lastLaunchedVersion !== currentVersionKey
      const hasPendingWhatsNew = currentVersionName === WHATS_NEW_TARGET_VERSION &&
        whatsNewShownVersion !== WHATS_NEW_SHOWN_TOKEN
      const hasPendingUserAgreement = resolvePendingUserAgreementMode(acceptedAgreementVersion) !== null
      if (isUpgradeOrFirstLaunch || hasPendingWhatsNew || hasPendingUserAgreement) {
        getAppUiState().suppressInitialChatAutoFocus = true
      }
      if (isUpgradeOrFirstLaunch) {
        await prefs.setLastLaunchedAppVersion(currentVersionKey)
      }
    } catch (error) {
      hilog.warn(DOMAIN, 'testTag', 'Failed to check startup app version: %{public}s', JSON.stringify(error))
    }
  }

  private async initializeServices(): Promise<void> {
    try {
      // 初始化偏好设置服务
      await ServiceRegistry.preferences().initialize(this.context);
      await this.detectAppVersionUpgradeForStartupFocus();
      ServiceRegistry.skill().initialize(this.context);
      hilog.info(DOMAIN, 'testTag', 'PreferencesService initialized successfully');
      await getBuiltinBrowserManager().initialize();

      await ServiceRegistry.language().migrateStoredLanguagePreference();
      hilog.info(DOMAIN, 'testTag', 'Language preference migrated successfully');

      // 初始化数据库服务
      await ServiceRegistry.database().initialize(this.context);
      hilog.info(DOMAIN, 'testTag', 'DatabaseService initialized successfully');

      // 初始化附件存储服务
      await ServiceRegistry.attachmentStorage().initialize(this.context);
      hilog.info(DOMAIN, 'testTag', 'AttachmentStorageService initialized successfully');

      ServiceRegistry.pythonWorkspace().initialize(this.context);
      hilog.info(DOMAIN, 'testTag', 'PythonWorkspaceService initialized successfully');

      ServiceRegistry.officeDocumentTextExtraction().initialize(this.context);
      hilog.info(DOMAIN, 'testTag', 'OfficeDocumentTextExtractionService initialized successfully');

      try {
        await ServiceRegistry.knowledgeDocuments().initialize(this.context);
        hilog.info(DOMAIN, 'testTag', 'KnowledgeDocumentService initialized successfully');
      } catch (error) {
        hilog.warn(
          DOMAIN,
          'testTag',
          'KnowledgeDocumentService unavailable: %{public}s',
          JSON.stringify(error)
        );
      }

      await ServiceRegistry.email().initialize(this.context);
      hilog.info(DOMAIN, 'testTag', 'EmailService initialized successfully');

      // 初始化图标下载缓存服务
      await IconDownloadCache.getInstance().initialize(this.context);
      hilog.info(DOMAIN, 'testTag', 'IconDownloadCache initialized successfully');

      // 初始化设置管理器
      await ServiceRegistry.settings().initialize();
      hilog.info(DOMAIN, 'testTag', 'SettingsManager initialized successfully');

      // 初始化默认模型服务
      await ServiceRegistry.defaultModel().initialize();
      hilog.info(DOMAIN, 'testTag', 'DefaultModelService initialized successfully');

      await ServiceRegistry.assistant().initialize();
      hilog.info(DOMAIN, 'testTag', 'AssistantService initialized successfully');

      // 应用保存的主题设置
      // 在调用 setAppColorMode 之前先记录系统色彩模式：
      // 此时 context.config.colorMode 反映的是系统真实值（应用尚未注入覆盖），
      // 后续切换到“跟随系统”时即使 context.config 还未刷新，也能依赖该缓存正确判断。
      this.systemColorMode = this.context.config.colorMode ?? ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
      void this.persistSystemDarkMode(this.systemColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      const themeMode = ServiceRegistry.settings().getThemeMode();
      const targetColorMode = ServiceRegistry.settings().getColorModeFromTheme(themeMode);
      this.setAppColorMode(targetColorMode);

      // 初始化主题配色服务（需要在主题设置应用后，获取当前深浅模式）
      const isDarkMode = this.resolveIsDarkMode(targetColorMode);
      await ServiceRegistry.theme().initialize(isDarkMode);
      hilog.info(DOMAIN, 'testTag', 'ThemeService initialized successfully');

      // 提前同步深浅模式到 AppStorage，避免页面首次 build 时读到默认值
      setAppUiStateValue(AppStorageKeys.IS_DARK_MODE, isDarkMode);

      // 应用保存的语言设置
      await this.applyLanguageSettings();

      // 注册设置变化回调
      this.registerSettingsCallback();

      // 初始化后台任务守护与通知服务
      ServiceRegistry.backgroundGuard().initialize(this.context)
      ServiceRegistry.backgroundGuard().onAppBackgroundChanged(false)
      ServiceRegistry.calendarWrite().initialize(this.context)
      ServiceRegistry.mapKit().initialize(this.context)
    } catch (error) {
      if (error instanceof AppError) {
        hilog.error(
          DOMAIN,
          'testTag',
          'Failed to initialize services. code=%{public}s, message=%{public}s, cause=%{public}s',
          error.code,
          error.message,
          error.causeDetail
        );
      } else {
        hilog.error(DOMAIN, 'testTag', 'Failed to initialize services: %{public}s', JSON.stringify(error));
      }
    }
  }

  // 应用语言设置
  private async applyLanguageSettings(): Promise<void> {
    await ServiceRegistry.language().applyStoredLanguage(this.context);
  }

  // 设置应用颜色模式
  private setAppColorMode(colorMode: ConfigurationConstant.ColorMode): void {
    try {
      this.context.getApplicationContext().setColorMode(colorMode);
      hilog.info(DOMAIN, 'testTag', 'Color mode set to: %{public}s', colorMode.toString());
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
  }

  // 注册设置变化回调
  private registerSettingsCallback(): void {
    this.settingsCallback = {
      onThemeModeChanged: (mode: ThemeMode, colorMode: ConfigurationConstant.ColorMode): void => {
        this.setAppColorMode(colorMode);
        // 立即同步深浅模式与主题服务，避免等待系统配置回调导致的短暂闪动/状态不同步。
        // 注意：此时 SettingsManager 已写入新的 mode，resolveIsDarkMode 内部读取
        // settings.getThemeMode() 即为新模式；当 mode=SYSTEM 时 colorMode=NOT_SET，
        // resolveIsDarkMode 会回退到记录的 systemColorMode 而非未及时刷新的 context.config。
        const isDarkMode = ServiceRegistry.theme().isIncognitoVisualOverrideActive()
      ? true
      : this.resolveIsDarkMode(colorMode);
        this.updateColorModeStorage(colorMode);
        ServiceRegistry.theme().updateDarkMode(isDarkMode);
        this.updateWindowAppearance(colorMode);
      },
      onLanguageChanged: (language: AppLanguage): void => {
        ServiceRegistry.language().applyLanguage(this.context, language);
      },
      onColorThemeChanged: (): void => {
        this.updateWindowAppearance();
      },
      onVisualEffectsModeChanged: (): void => {
        this.updateWindowAppearance();
      }
    };
    ServiceRegistry.settings().registerCallback(this.settingsCallback);
    ServiceRegistry.theme().setIncognitoColorModeListener((active: boolean): void => {
      if (active) {
        this.setAppColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
        this.updateWindowAppearance(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      } else {
        const themeMode = ServiceRegistry.settings().getThemeMode();
        const targetColorMode = ServiceRegistry.settings().getColorModeFromTheme(themeMode);
        this.setAppColorMode(targetColorMode);
        this.updateColorModeStorage(targetColorMode);
        this.updateWindowAppearance(targetColorMode);
      }
    });
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
    ServiceRegistry.theme().setIncognitoColorModeListener(null);
    getBuiltinBrowserManager().flush().catch((): void => {
      hilog.warn(DOMAIN, 'testTag', 'Could not finish saving browser state');
    });
    // 取消注册回调
    if (this.settingsCallback !== null) {
      ServiceRegistry.settings().unregisterCallback(this.settingsCallback);
    }
  }

  private handleWindowStageEvent(event: window.WindowStageEventType): void {
    hilog.info(DOMAIN, 'testTag', 'WindowStage event: %{public}d', event);
    if (event === window.WindowStageEventType.INACTIVE ||
      event === window.WindowStageEventType.HIDDEN ||
      event === window.WindowStageEventType.PAUSED) {
      getAppUiState().isWindowActive = false;
      getAppUiState().windowEverInactiveSinceLaunch = true;
      return;
    }
    if (event === window.WindowStageEventType.ACTIVE ||
      event === window.WindowStageEventType.RESUMED ||
      event === window.WindowStageEventType.SHOWN) {
      getAppUiState().isWindowActive = true;
      this.context.eventHub.emit(WINDOW_BECAME_ACTIVE_EVENT);
    }
  }

  private handleMainWindowEvent(event: window.WindowEventType): void {
    hilog.info(DOMAIN, 'testTag', 'MainWindow event: %{public}d', event);
    if (event === window.WindowEventType.WINDOW_INACTIVE ||
      event === window.WindowEventType.WINDOW_HIDDEN ||
      event === window.WindowEventType.WINDOW_DESTROYED) {
      getAppUiState().isWindowActive = false;
      getAppUiState().windowEverInactiveSinceLaunch = true;
      return;
    }
    if (event === window.WindowEventType.WINDOW_ACTIVE ||
      event === window.WindowEventType.WINDOW_SHOWN) {
      getAppUiState().isWindowActive = true;
      this.context.eventHub.emit(WINDOW_BECAME_ACTIVE_EVENT);
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');
    this.windowStage = windowStage;
    try {
      windowStage.on('windowStageEvent', this.windowStageEventCallback);
    } catch (error) {
      hilog.warn(DOMAIN, 'testTag', 'Failed to register windowStageEvent: %{public}s', JSON.stringify(error));
    }

    // 初始化 WindowManager（TextReader 需要）
    WindowManager.setWindowStage(windowStage);

    const pagePath = 'pages/Index';

    // 等待关键初始化完成后再 loadContent，避免冷启动时主题闪烁与设置项状态不同步
    const loadAfterInit = async (): Promise<void> => {
      if (this.servicesInitPromise !== null) {
        try {
          await this.servicesInitPromise;
        } catch (error) {
          if (error instanceof AppError) {
            hilog.error(
              DOMAIN,
              'testTag',
              'Services init failed before loadContent. code=%{public}s, message=%{public}s, cause=%{public}s',
              error.code,
              error.message,
              error.causeDetail
            );
          } else {
            hilog.error(DOMAIN, 'testTag', 'Services init failed before loadContent: %{public}s', JSON.stringify(error));
          }
          // 初始化失败时仍然尝试进入页面，避免卡死在启动窗口
        }
      }

      setAppUiStateValue(AppStorageKeys.ACTIVE_CHAT_SESSION_ID, '')
      windowStage.loadContent(pagePath, (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');

      this.mainWindow = windowStage.getMainWindowSync();

      // 设置窗口全屏布局，实现完全沉浸式效果
      this.mainWindow.setWindowLayoutFullScreen(true).then(() => {
        hilog.info(DOMAIN, 'testTag', 'Window layout set to full screen');
      }).catch((error: Error) => {
        hilog.error(DOMAIN, 'testTag', 'Failed to set full screen: %{public}s', JSON.stringify(error));
      });

      // 获取避让区域高度并存储到 AppStorage
      this.updateAvoidAreaHeight();
      this.updateLayoutProfileFromWindow();
      this.applyAdaptiveWindowOrientation();
      this.registerFoldStatusListener();

      // 监听避让区域变化
      this.mainWindow.on('avoidAreaChange', (data) => {
        if (data.type === window.AvoidAreaType.TYPE_SYSTEM) {
          const topHeight = data.area.topRect.height;
          setAppUiStateValue(AppStorageKeys.TOP_AVOID_HEIGHT, topHeight);
          hilog.info(DOMAIN, 'testTag', 'Top avoid area updated: %{public}d', topHeight);
        } else if (data.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
          const bottomHeight = data.area.bottomRect.height;
          setAppUiStateValue(AppStorageKeys.BOTTOM_AVOID_HEIGHT, bottomHeight);
          hilog.info(DOMAIN, 'testTag', 'Bottom avoid area updated: %{public}d', bottomHeight);
        }
      });
      this.mainWindow.on('windowSizeChange', this.windowSizeChangeCallback);
      try {
        this.mainWindow.on('windowEvent', this.windowEventCallback);
      } catch (error) {
        hilog.warn(DOMAIN, 'testTag', 'Failed to register windowEvent: %{public}s', JSON.stringify(error));
      }

      // 设置窗口背景色与系统栏样式，确保冷启动时状态栏图标颜色与当前主题一致
      this.updateWindowAppearance();

      // 初始化颜色模式到 AppStorage
      this.updateColorModeStorage();
      // 初始化后台状态到 AppStorage
      setAppUiStateValue(AppStorageKeys.APP_IN_BACKGROUND, false);
      setAppUiStateValue(AppStorageKeys.SPEAKING_MESSAGE_ID, '')

      // 首帧加载完成后再启动缺失向量的串行恢复，避免 OCR/切块抢占冷启动。
      ServiceRegistry.knowledgeDocuments().startDeferredVectorMigrations()
      });
    };
    loadAfterInit();
  }

  // 获取并更新避让区域高度
  private updateAvoidAreaHeight(): void {
    if (this.mainWindow === null) {
      return;
    }

    // 获取状态栏高度
    try {
      const systemAvoidArea = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const topHeight = systemAvoidArea.topRect.height;
      setAppUiStateValue(AppStorageKeys.TOP_AVOID_HEIGHT, topHeight);
      hilog.info(DOMAIN, 'testTag', 'Top avoid area height: %{public}d', topHeight);
    } catch (error) {
      hilog.error(DOMAIN, 'testTag', 'Failed to get system avoid area: %{public}s', JSON.stringify(error));
      setAppUiStateValue(AppStorageKeys.TOP_AVOID_HEIGHT, 0);
    }

    // 获取导航条高度
    try {
      const navAvoidArea = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const bottomHeight = navAvoidArea.bottomRect.height;
      setAppUiStateValue(AppStorageKeys.BOTTOM_AVOID_HEIGHT, bottomHeight);
      hilog.info(DOMAIN, 'testTag', 'Bottom avoid area height: %{public}d', bottomHeight);
    } catch (error) {
      hilog.error(DOMAIN, 'testTag', 'Failed to get navigation avoid area: %{public}s', JSON.stringify(error));
      setAppUiStateValue(AppStorageKeys.BOTTOM_AVOID_HEIGHT, 0);
    }
  }

  private updateLayoutProfileFromWindow(): void {
    if (this.mainWindow === null) {
      return;
    }
    try {
      const properties = this.mainWindow.getWindowProperties();
      this.updateLayoutProfile(properties.windowRect.width, properties.windowRect.height);
    } catch (error) {
      hilog.error(DOMAIN, 'testTag', 'Failed to get window properties: %{public}s', JSON.stringify(error));
    }
  }

  private registerFoldStatusListener(): void {
    if (this.foldStatusListenerRegistered) {
      return;
    }
    try {
      if (display.isFoldable()) {
        display.on('foldStatusChange', this.foldStatusChangeCallback);
        this.foldStatusListenerRegistered = true;
      }
    } catch (error) {
      hilog.warn(DOMAIN, 'testTag', 'Failed to register foldStatusChange listener: %{public}s', JSON.stringify(error));
    }
  }

  private unregisterFoldStatusListener(): void {
    if (!this.foldStatusListenerRegistered) {
      return;
    }
    try {
      display.off('foldStatusChange', this.foldStatusChangeCallback);
    } catch (error) {
      hilog.warn(DOMAIN, 'testTag', 'Failed to unregister foldStatusChange listener: %{public}s', JSON.stringify(error));
    } finally {
      this.foldStatusListenerRegistered = false;
    }
  }

  private resolvePreferredWindowOrientation(widthVp?: number, heightVp?: number): window.Orientation {
    try {
      if (display.isFoldable()) {
        const foldStatus = display.getFoldStatus();
        // 多折叠/双折叠手机在单屏折叠态禁止横屏，避免单屏横置布局异常；双屏/三屏展开态允许随系统旋转。
        if (foldStatus === display.FoldStatus.FOLD_STATUS_FOLDED) {
          return window.Orientation.PORTRAIT;
        }
        if (foldStatus === display.FoldStatus.FOLD_STATUS_UNKNOWN &&
          widthVp !== undefined && heightVp !== undefined &&
          Math.min(widthVp, heightVp) > 0 && Math.min(widthVp, heightVp) < 520) {
          return window.Orientation.PORTRAIT;
        }
        return window.Orientation.AUTO_ROTATION_RESTRICTED;
      }
    } catch (error) {
      hilog.warn(DOMAIN, 'testTag', 'Failed to query foldable status: %{public}s', JSON.stringify(error));
    }
    if (deviceInfo.deviceType === 'phone') {
      return window.Orientation.PORTRAIT;
    }
    return window.Orientation.AUTO_ROTATION_RESTRICTED;
  }

  private applyAdaptiveWindowOrientation(widthVp?: number, heightVp?: number): void {
    if (this.mainWindow === null) {
      return;
    }
    const targetOrientation = this.resolvePreferredWindowOrientation(widthVp, heightVp);
    if (this.lastPreferredOrientation === targetOrientation) {
      return;
    }
    this.lastPreferredOrientation = targetOrientation;
    this.mainWindow.setPreferredOrientation(targetOrientation).catch((error: Error): void => {
      this.lastPreferredOrientation = null;
      hilog.warn(DOMAIN, 'testTag', 'Failed to set preferred orientation: %{public}s', JSON.stringify(error));
    });
  }

  private updateLayoutProfile(widthPx: number, heightPx: number): void {
    const widthVp = Math.round(this.pxToVp(widthPx));
    const heightVp = Math.round(this.pxToVp(heightPx));
    const sizeClass = resolveLayoutSizeClass(widthVp, heightVp);
    setAppUiStateValue(AppStorageKeys.WINDOW_WIDTH_VP, widthVp);
    setAppUiStateValue(AppStorageKeys.WINDOW_HEIGHT_VP, heightVp);
    setAppUiStateValue(AppStorageKeys.LAYOUT_SIZE_CLASS, sizeClass);
    AppStorage.setOrCreate(AppStorageKeys.IS_EXPANDED_LAYOUT, isExpandedLayoutClass(sizeClass));
    hilog.info(
      DOMAIN,
      'testTag',
      'Layout profile updated. widthVp=%{public}d, heightVp=%{public}d, sizeClass=%{public}s',
      widthVp,
      heightVp,
      sizeClass
    );
  }

  private pxToVp(px: number): number {
    const density = this.context.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3;
    return px / density * 160;
  }

  // 监听配置变化（包括主题切换）
  onConfigurationUpdate(newConfig: Configuration): void {
    hilog.info(DOMAIN, 'testTag', 'Configuration updated: %{public}s', JSON.stringify(newConfig));
    // 无痕对话临时覆盖为深色模式期间，避免系统配置回传覆盖真实的系统色彩缓存或冲掉无痕主题。
    if (ServiceRegistry.theme().isIncognitoVisualOverrideActive()) {
      void ServiceRegistry.language().handleSystemConfigurationUpdate(this.context);
      return;
    }
    // 使用 newConfig.colorMode 获取最新系统深浅色，this.context.config 在回调时可能尚未更新
    const latestColorMode = newConfig.colorMode ?? this.context.config.colorMode;
    void this.persistSystemDarkMode(latestColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);

    // 仅在“跟随系统”模式下，latestColorMode 反映系统真实色彩模式（不含覆盖），可同步缓存。
    // 在其他模式下 latestColorMode 反映的是应用层覆盖值，不能用来更新 systemColorMode。
    const themeMode = ServiceRegistry.settings().getThemeMode();
    if (themeMode === ThemeMode.SYSTEM
      && latestColorMode !== undefined
      && latestColorMode !== ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) {
      this.systemColorMode = latestColorMode;
    }

    this.updateColorModeStorage(latestColorMode);

    void ServiceRegistry.language().handleSystemConfigurationUpdate(this.context);

    // 更新主题服务的深浅模式
    const isDarkMode = this.resolveIsDarkMode(latestColorMode);
    ServiceRegistry.theme().updateDarkMode(isDarkMode);
    this.updateWindowAppearance(latestColorMode);
  }

  // 更新颜色模式到 AppStorage
  private updateColorModeStorage(colorMode?: ConfigurationConstant.ColorMode): void {
    const isDarkMode = ServiceRegistry.theme().isIncognitoVisualOverrideActive()
      ? true
      : this.resolveIsDarkMode(colorMode);
    setAppUiStateValue(AppStorageKeys.IS_DARK_MODE, isDarkMode);
    hilog.info(DOMAIN, 'testTag', 'isDarkMode updated: %{public}s', isDarkMode.toString());
  }

  private resolveIsDarkMode(colorMode?: ConfigurationConstant.ColorMode): boolean {
    const themeMode = ServiceRegistry.settings().getThemeMode();
    if (themeMode === ThemeMode.DARK) {
      return true;
    }
    if (themeMode === ThemeMode.LIGHT) {
      return false;
    }
    // 跟随系统：当传入的 colorMode 是明确值（DARK/LIGHT）时直接使用；
    // 当 colorMode 为 NOT_SET 或未传入时（典型场景：用户刚切换到“跟随系统”），
    // 优先使用记录的系统色彩模式 systemColorMode，避免读取尚未刷新的 context.config。
    if (colorMode !== undefined && colorMode !== ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) {
      return colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    if (this.systemColorMode !== ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) {
      return this.systemColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    return this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }

  // 根据当前主题更新窗口背景色与系统栏样式
  private updateWindowAppearance(colorMode?: ConfigurationConstant.ColorMode): void {
    if (this.mainWindow === null) {
      return;
    }
    const isDarkMode = ServiceRegistry.theme().isIncognitoVisualOverrideActive()
      ? true
      : this.resolveIsDarkMode(colorMode);
    const backgroundColor = ServiceRegistry.theme().getCurrentColors().background;
    const statusBarContentColor = isDarkMode ? STATUS_BAR_CONTENT_DARK : STATUS_BAR_CONTENT_LIGHT;
    try {
      applyImagePreviewWindowBackground(this.mainWindow, backgroundColor);
      hilog.info(DOMAIN, 'testTag', 'Window background color set to: %{public}s', backgroundColor);
    } catch (error) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set window background color: %{public}s', JSON.stringify(error));
    }
    this.mainWindow.setWindowSystemBarProperties({
      statusBarContentColor: statusBarContentColor
    }).then(() => {
      hilog.info(
        DOMAIN,
        'testTag',
        'Window system bar updated. statusContent=%{public}s',
        statusBarContentColor
      );
    }).catch((error: Error) => {
      hilog.error(DOMAIN, 'testTag', 'Failed to set window system bar properties: %{public}s', JSON.stringify(error));
    });
  }

  private async persistSystemDarkMode(isDarkMode: boolean): Promise<void> {
    await getPreferencesService().setBoolean(PreferenceKeys.SYSTEM_DARK_MODE, isDarkMode)
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
    this.unregisterFoldStatusListener();
    this.lastPreferredOrientation = null;
    if (this.windowStage !== null) {
      try {
        this.windowStage.off('windowStageEvent', this.windowStageEventCallback);
      } catch (error) {
        hilog.error(DOMAIN, 'testTag', 'Failed to unregister windowStageEvent: %{public}s', JSON.stringify(error));
      }
      this.windowStage = null;
    }
    if (this.mainWindow !== null) {
      try {
        this.mainWindow.off('windowSizeChange', this.windowSizeChangeCallback);
        this.mainWindow.off('windowEvent', this.windowEventCallback);
      } catch (error) {
        hilog.error(DOMAIN, 'testTag', 'Failed to unregister windowSizeChange: %{public}s', JSON.stringify(error));
      }
    }
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
    setAppUiStateValue(AppStorageKeys.APP_IN_BACKGROUND, false);
    getAppUiState().isWindowActive = true;
    this.context.eventHub.emit(WINDOW_BECAME_ACTIVE_EVENT);
    getBuiltinBrowserManager().setForeground(true)
    this.updateWindowAppearance();
    ServiceRegistry.backgroundGuard().onAppBackgroundChanged(false)
    getTTSService().onAppBackgroundChanged(false)
    // Ditto L2：回到前台时低优先级静默追赶到期的关照项（服务内部节流，必须在服务初始化完成后）。
    void this.servicesInitPromise?.then((): void => {
      emitDittoSignal(DITTO_SIGNAL_APP_FOREGROUND)
    })
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
    setAppUiStateValue(AppStorageKeys.APP_IN_BACKGROUND, true);
    getBuiltinBrowserManager().setForeground(false)
    ServiceRegistry.backgroundGuard().onAppBackgroundChanged(true)
    getTTSService().onAppBackgroundChanged(true)
  }
}
