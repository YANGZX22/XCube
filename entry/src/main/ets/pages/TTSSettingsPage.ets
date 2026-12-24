import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { SettingsSectionHeading } from '../components/settings/SettingsSectionHeading'
import { getSettingsTypography, SETTINGS_HEADING_CONTENT_GAP, SETTINGS_SUBTITLE_LINE_HEIGHT } from '../components/settings/SettingsTypography'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from '../components/ImmersiveListSurface'
import { ImmersiveFieldSurface } from '../components/ImmersiveFieldSurface'
import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { shouldUseWrappedMaterial, SelectMaterialModifier } from '../utils/WrappedMaterialSupport'
import { ImmersiveButtonSurface } from '../components/ImmersiveButtonSurface'
import { ProviderIcon } from '../components/ProviderIcon'
import { resolveLobeProviderIconUrl } from '../utils/LobeIconResolver'
import { curves } from '@kit.ArkUI'
import { HdsNavigation, HdsNavigationTitleBarOptions, HdsNavigationTitleMode } from '@kit.UIDesignKit'
import { picker } from '@kit.CoreFileKit'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { SettingsPagePresentationMode } from '../config/SettingsDetailPresentation'
import { SettingsCompactTitleBarContent } from '../components/settings/SettingsCompactPageHeader'
import { getPreferencesService, PreferenceKeys } from '../services/PreferencesService'
import {
  DEFAULT_ELEVENLABS_BASE_URL,
  DEFAULT_ELEVENLABS_MODEL_ID,
  DEFAULT_ELEVENLABS_SIMILARITY_BOOST,
  DEFAULT_ELEVENLABS_SPEED,
  DEFAULT_ELEVENLABS_STABILITY,
  DEFAULT_TTS_BACKGROUND_PLAYBACK,
  DEFAULT_TTS_CACHE_ENABLED,
  DEFAULT_TTS_CACHE_MAX_SIZE_MB,
  DEFAULT_TTS_CACHE_RETENTION_HOURS,
  ElevenLabsVoiceInfo,
  getTTSService,
  normalizeTTSEngine,
  TTS_CACHE_RETENTION_OPTIONS_HOURS,
  TTS_CACHE_SIZE_OPTIONS_MB,
  TTSEngineType,
  TTSService
} from '../services/TTSService'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { hasMiMoVoiceSample, importMiMoVoiceSample } from '../services/MiMoVoiceSampleService'
import {
  DEFAULT_MIMO_TTS_BASE_URL,
  DEFAULT_MIMO_TTS_VOICE,
  MIMO_TTS_VOICES,
  MiMoTTSModel,
  normalizeMiMoTTSModel
} from '../utils/MiMoTTSUtils'
import {
  DEEPSEEK_TTS_VOICES,
  DEFAULT_DEEPSEEK_TTS_BASE_URL,
  DEFAULT_DEEPSEEK_TTS_VOICE,
  normalizeDeepSeekTTSVoice
} from '../utils/DeepSeekTTSUtils'
import { getAppUiState, setAppUiStateValue } from '../state/AppUiState'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import {
  buildHdsTopNavigationTitleBarOptionsForPage,
  getHdsStatusBarContentColor
} from '../utils/HdsVisualEffectUtil'
import {
  getSettingsPageCompactTabsTotalInset,
  getSettingsPageContentMaxWidth
} from '../utils/SettingsPageLayoutHelper'
import { showSnackBar, SnackBarDisplayOptions, SnackBarTone } from '../utils/ToastUtil'

let ttsSettingsPathStack: NavPathStack | null = null


@Entry
@ComponentV2
struct TTSSettingsPage {
  @Local ttsEnabled: boolean = true
  @Local backgroundPlaybackEnabled: boolean = DEFAULT_TTS_BACKGROUND_PLAYBACK
  @Local engine: TTSEngineType = TTSEngineType.LOCAL
  @Local elevenLabsBaseUrl: string = DEFAULT_ELEVENLABS_BASE_URL
  @Local elevenLabsApiKey: string = ''
  @Local elevenLabsVoiceId: string = ''
  @Local elevenLabsModelId: string = DEFAULT_ELEVENLABS_MODEL_ID
  @Local stability: number = DEFAULT_ELEVENLABS_STABILITY
  @Local similarityBoost: number = DEFAULT_ELEVENLABS_SIMILARITY_BOOST
  @Local speed: number = DEFAULT_ELEVENLABS_SPEED
  @Local isTesting: boolean = false
  @Local isLoadingVoices: boolean = false
  @Local voiceOptions: SelectOption[] = []
  @Local voiceIds: string[] = []
  @Local mimoBaseUrl: string = DEFAULT_MIMO_TTS_BASE_URL
  @Local mimoApiKey: string = ''
  @Local mimoModel: MiMoTTSModel = MiMoTTSModel.PRESET
  @Local mimoVoice: string = DEFAULT_MIMO_TTS_VOICE
  @Local mimoVoiceDescription: string = ''
  @Local mimoVoiceSampleName: string = ''
  @Local isImportingVoiceSample: boolean = false
  @Local deepseekUseConfiguredProvider: boolean = true
  @Local deepseekBaseUrl: string = DEFAULT_DEEPSEEK_TTS_BASE_URL
  @Local deepseekApiKey: string = ''
  @Local deepseekVoiceId: string = DEFAULT_DEEPSEEK_TTS_VOICE
  @Local deepseekFilterMarkdown: boolean = true
  @Local hasConfiguredDeepSeekKey: boolean = false
  @Local cacheEnabled: boolean = DEFAULT_TTS_CACHE_ENABLED
  @Local cacheMaxSizeMb: number = DEFAULT_TTS_CACHE_MAX_SIZE_MB
  @Local cacheRetentionHours: number = DEFAULT_TTS_CACHE_RETENTION_HOURS
  @Local cacheFileCount: number = 0
  @Local cacheTotalBytes: number = 0
  @Local savedSettingsSnapshot: string = ''
  @Local isSettingsLoaded: boolean = false

  private readonly mimoModels: string[] = [MiMoTTSModel.PRESET, MiMoTTSModel.VOICE_DESIGN, MiMoTTSModel.VOICE_CLONE]
  private readonly mimoModelOptions: SelectOption[] = this.mimoModels.map((value: string): SelectOption => ({ value }))
  private readonly mimoVoiceOptions: SelectOption[] = MIMO_TTS_VOICES.map((value: string): SelectOption => ({ value }))
  private readonly modelOptions: SelectOption[] = [
    { value: 'eleven_multilingual_v2' },
    { value: 'eleven_flash_v2_5' },
    { value: 'eleven_v3' }
  ]
  private preferences = getPreferencesService()
  private previewService: TTSService = getTTSService()
  private compactScroller: Scroller = new Scroller()
  private settingsLoadGeneration: number = 0
  private voiceLoadGeneration: number = 0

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

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }

  private get materialType(): number {
    return getAppUiState().materialType
  }

  private get materialLevel(): number {
    return getAppUiState().materialLevel
  }

  aboutToAppear(): void {
    const loadGeneration = this.settingsLoadGeneration + 1
    this.settingsLoadGeneration = loadGeneration
    this.loadSettings(loadGeneration)
  }

  aboutToDisappear(): void {
    // 返回动画期间不调用 TextReader.stop / HttpRequest.destroy，也不修改 @Local。
    // 共享 TTS 服务会在下一次朗读时接管当前任务，这里只让离页后的异步结果失效。
    this.settingsLoadGeneration += 1
    this.voiceLoadGeneration += 1
  }

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) *
      160
  }

  private async loadSettings(loadGeneration: number): Promise<void> {
    const ttsEnabled = await this.preferences.getBoolean(PreferenceKeys.TTS_ENABLED, true)
    const backgroundPlaybackEnabled = await this.preferences.getBoolean(
      PreferenceKeys.TTS_BACKGROUND_PLAYBACK,
      DEFAULT_TTS_BACKGROUND_PLAYBACK
    )
    const savedEngine = await this.preferences.getString(PreferenceKeys.TTS_ENGINE, TTSEngineType.LOCAL)
    const engine = normalizeTTSEngine(savedEngine)
    const elevenLabsBaseUrl = await this.preferences.getString(
      PreferenceKeys.ELEVENLABS_BASE_URL,
      DEFAULT_ELEVENLABS_BASE_URL
    )
    const elevenLabsApiKey = await this.preferences.getString(PreferenceKeys.ELEVENLABS_API_KEY, '')
    const elevenLabsVoiceId = await this.preferences.getString(PreferenceKeys.ELEVENLABS_VOICE_ID, '')
    const elevenLabsModelId = await this.preferences.getString(
      PreferenceKeys.ELEVENLABS_MODEL_ID,
      DEFAULT_ELEVENLABS_MODEL_ID
    )
    const stability = await this.preferences.getNumber(
      PreferenceKeys.ELEVENLABS_STABILITY,
      DEFAULT_ELEVENLABS_STABILITY
    )
    const similarityBoost = await this.preferences.getNumber(
      PreferenceKeys.ELEVENLABS_SIMILARITY_BOOST,
      DEFAULT_ELEVENLABS_SIMILARITY_BOOST
    )
    const speed = await this.preferences.getNumber(PreferenceKeys.ELEVENLABS_SPEED, DEFAULT_ELEVENLABS_SPEED)
    const mimoBaseUrl = await this.preferences.getString(PreferenceKeys.MIMO_TTS_BASE_URL, DEFAULT_MIMO_TTS_BASE_URL)
    const mimoApiKey = await this.preferences.getString(PreferenceKeys.MIMO_TTS_API_KEY, '')
    const mimoModel = normalizeMiMoTTSModel(
      await this.preferences.getString(PreferenceKeys.MIMO_TTS_MODEL, MiMoTTSModel.PRESET))
    const mimoVoice = await this.preferences.getString(PreferenceKeys.MIMO_TTS_VOICE, DEFAULT_MIMO_TTS_VOICE)
    const mimoVoiceDescription = await this.preferences.getString(PreferenceKeys.MIMO_TTS_VOICE_DESCRIPTION, '')
    const savedSampleName = await this.preferences.getString(PreferenceKeys.MIMO_TTS_VOICE_SAMPLE_NAME, '')
    const deepseekUseConfiguredProvider = await this.preferences.getBoolean(
      PreferenceKeys.DEEPSEEK_TTS_USE_CONFIGURED_PROVIDER,
      true
    )
    const deepseekBaseUrl = await this.preferences.getString(
      PreferenceKeys.DEEPSEEK_TTS_BASE_URL,
      DEFAULT_DEEPSEEK_TTS_BASE_URL
    )
    const deepseekApiKey = await this.preferences.getString(PreferenceKeys.DEEPSEEK_TTS_API_KEY, '')
    const deepseekVoiceId = normalizeDeepSeekTTSVoice(
      await this.preferences.getString(PreferenceKeys.DEEPSEEK_TTS_VOICE_ID, DEFAULT_DEEPSEEK_TTS_VOICE)
    )
    const deepseekFilterMarkdown = await this.preferences.getBoolean(
      PreferenceKeys.DEEPSEEK_TTS_FILTER_MARKDOWN,
      true
    )
    const hasConfiguredDeepSeekKey = await this.previewService.hasConfiguredDeepSeekApiKey()
    const cacheEnabled = await this.preferences.getBoolean(PreferenceKeys.TTS_CACHE_ENABLED, DEFAULT_TTS_CACHE_ENABLED)
    const cacheMaxSizeMb = await this.preferences.getNumber(
      PreferenceKeys.TTS_CACHE_MAX_SIZE_MB,
      DEFAULT_TTS_CACHE_MAX_SIZE_MB
    )
    const cacheRetentionHours = await this.preferences.getNumber(
      PreferenceKeys.TTS_CACHE_RETENTION_HOURS,
      DEFAULT_TTS_CACHE_RETENTION_HOURS
    )
    if (loadGeneration !== this.settingsLoadGeneration) {
      return
    }

    this.ttsEnabled = ttsEnabled
    this.backgroundPlaybackEnabled = backgroundPlaybackEnabled
    this.engine = engine
    this.elevenLabsBaseUrl = elevenLabsBaseUrl
    this.elevenLabsApiKey = elevenLabsApiKey
    this.elevenLabsVoiceId = elevenLabsVoiceId
    this.elevenLabsModelId = elevenLabsModelId
    this.stability = stability
    this.similarityBoost = similarityBoost
    this.speed = speed
    this.mimoBaseUrl = mimoBaseUrl
    this.mimoApiKey = mimoApiKey
    this.mimoModel = mimoModel
    this.mimoVoice = MIMO_TTS_VOICES.includes(mimoVoice) ? mimoVoice : DEFAULT_MIMO_TTS_VOICE
    this.mimoVoiceDescription = mimoVoiceDescription
    this.deepseekUseConfiguredProvider = deepseekUseConfiguredProvider
    this.deepseekBaseUrl = deepseekBaseUrl
    this.deepseekApiKey = deepseekApiKey
    this.deepseekVoiceId = deepseekVoiceId
    this.deepseekFilterMarkdown = deepseekFilterMarkdown
    this.hasConfiguredDeepSeekKey = hasConfiguredDeepSeekKey
    this.cacheEnabled = cacheEnabled
    this.cacheMaxSizeMb = TTS_CACHE_SIZE_OPTIONS_MB.includes(cacheMaxSizeMb) ?
      cacheMaxSizeMb : DEFAULT_TTS_CACHE_MAX_SIZE_MB
    this.cacheRetentionHours = TTS_CACHE_RETENTION_OPTIONS_HOURS.includes(cacheRetentionHours) ?
      cacheRetentionHours : DEFAULT_TTS_CACHE_RETENTION_HOURS
    const context = this.getUIContext().getHostContext()
    this.mimoVoiceSampleName = context !== undefined && hasMiMoVoiceSample(context) ? savedSampleName : ''
    this.refreshCacheStats()
    if (elevenLabsVoiceId !== '') {
      this.voiceOptions = [{ value: elevenLabsVoiceId }]
      this.voiceIds = [elevenLabsVoiceId]
    } else {
      this.voiceOptions = []
      this.voiceIds = []
    }
    this.savedSettingsSnapshot = this.buildSettingsSnapshot()
    this.isSettingsLoaded = true
  }

  private buildSettingsSnapshot(): string {
    const normalizedElevenBaseUrl = this.elevenLabsBaseUrl.trim() === '' ?
      DEFAULT_ELEVENLABS_BASE_URL : this.elevenLabsBaseUrl.trim()
    const normalizedMiMoBaseUrl = this.mimoBaseUrl.trim() === '' ?
      DEFAULT_MIMO_TTS_BASE_URL : this.mimoBaseUrl.trim()
    const normalizedDeepSeekBaseUrl = this.deepseekBaseUrl.trim() === '' ?
      DEFAULT_DEEPSEEK_TTS_BASE_URL : this.deepseekBaseUrl.trim()
    return JSON.stringify([
      this.engine,
      normalizedElevenBaseUrl,
      this.elevenLabsApiKey.trim(),
      this.elevenLabsVoiceId.trim(),
      this.elevenLabsModelId,
      this.stability,
      this.similarityBoost,
      this.speed,
      normalizedMiMoBaseUrl,
      this.mimoApiKey.trim(),
      this.mimoModel,
      this.mimoVoice,
      this.mimoVoiceDescription.trim(),
      this.deepseekUseConfiguredProvider,
      normalizedDeepSeekBaseUrl,
      this.deepseekApiKey.trim(),
      normalizeDeepSeekTTSVoice(this.deepseekVoiceId),
      this.deepseekFilterMarkdown
    ])
  }

  private hasUnsavedChanges(): boolean {
    if (!this.isSettingsLoaded) {
      return false
    }
    return this.buildSettingsSnapshot() !== this.savedSettingsSnapshot
  }

  private getSavedButtonAccentColor(): string {
    return getAppUiState().isDarkMode ? '#4ADE80' : '#16A34A'
  }

  private async loadVoices(showSuccess: boolean = true): Promise<void> {
    if (this.elevenLabsApiKey.trim() === '') {
      this.showMessage($r('app.string.tts_voice_api_key_required'), SnackBarTone.ERROR)
      return
    }

    const loadGeneration = this.voiceLoadGeneration + 1
    this.voiceLoadGeneration = loadGeneration
    this.isLoadingVoices = true
    try {
      const voices = await this.previewService.listElevenLabsVoices(
        this.elevenLabsBaseUrl,
        this.elevenLabsApiKey
      )
      if (loadGeneration !== this.voiceLoadGeneration) {
        return
      }
      this.applyVoiceOptions(voices)
      if (showSuccess) {
        this.showMessage(
          voices.length > 0 ? $r('app.string.tts_voices_loaded') : $r('app.string.tts_voices_empty'),
          voices.length > 0 ? SnackBarTone.SUCCESS : SnackBarTone.DEFAULT
        )
      }
    } catch (error) {
      if (loadGeneration !== this.voiceLoadGeneration) {
        return
      }
      const message = error instanceof Error ? error.message : JSON.stringify(error)
      if (showSuccess) {
        this.showMessage(message, SnackBarTone.ERROR)
      }
    } finally {
      if (loadGeneration === this.voiceLoadGeneration) {
        this.isLoadingVoices = false
      }
    }
  }

  private cancelVoiceLoading(): void {
    this.voiceLoadGeneration += 1
    this.previewService.cancelVoiceListRequest()
    this.isLoadingVoices = false
  }

  private applyVoiceOptions(voices: ElevenLabsVoiceInfo[]): void {
    const options: SelectOption[] = []
    const ids: string[] = []
    for (let index = 0; index < voices.length; index++) {
      const voice = voices[index]
      options.push({ value: `${voice.name} · ${voice.voiceId}` })
      ids.push(voice.voiceId)
    }

    if (this.elevenLabsVoiceId !== '' && !ids.includes(this.elevenLabsVoiceId)) {
      options.unshift({ value: this.elevenLabsVoiceId })
      ids.unshift(this.elevenLabsVoiceId)
    }
    if (this.elevenLabsVoiceId === '' && ids.length > 0) {
      this.elevenLabsVoiceId = ids[0]
    }
    this.voiceOptions = options
    this.voiceIds = ids
  }

  private async setEnabled(value: boolean): Promise<void> {
    this.ttsEnabled = value
    setAppUiStateValue(AppStorageKeys.TTS_ENABLED, value)
    await this.preferences.setBoolean(PreferenceKeys.TTS_ENABLED, value)
    if (!value && this.isTesting) {
      this.previewService.stop()
      this.isTesting = false
    }
  }

  private async setBackgroundPlaybackEnabled(value: boolean): Promise<void> {
    if (this.backgroundPlaybackEnabled === value) {
      return
    }
    this.backgroundPlaybackEnabled = value
    await this.preferences.setBoolean(PreferenceKeys.TTS_BACKGROUND_PLAYBACK, value)
  }

  private selectEngine(engine: TTSEngineType): void {
    if (this.engine === engine) {
      return
    }
    if (this.isTesting) {
      this.previewService.stop()
      this.isTesting = false
    }
    this.engine = engine
  }

  private async saveSettings(showSuccess: boolean = true): Promise<void> {
    const normalizedBaseUrl = this.elevenLabsBaseUrl.trim() === '' ?
      DEFAULT_ELEVENLABS_BASE_URL : this.elevenLabsBaseUrl.trim()
    this.elevenLabsBaseUrl = normalizedBaseUrl

    await this.preferences.setBoolean(PreferenceKeys.TTS_ENABLED, this.ttsEnabled)
    await this.preferences.setString(PreferenceKeys.TTS_ENGINE, this.engine)
    await this.preferences.setString(PreferenceKeys.ELEVENLABS_BASE_URL, normalizedBaseUrl)
    await this.preferences.setString(PreferenceKeys.ELEVENLABS_API_KEY, this.elevenLabsApiKey.trim())
    await this.preferences.setString(PreferenceKeys.ELEVENLABS_VOICE_ID, this.elevenLabsVoiceId.trim())
    await this.preferences.setString(PreferenceKeys.ELEVENLABS_MODEL_ID, this.elevenLabsModelId)
    await this.preferences.setNumber(PreferenceKeys.ELEVENLABS_STABILITY, this.stability)
    await this.preferences.setNumber(PreferenceKeys.ELEVENLABS_SIMILARITY_BOOST, this.similarityBoost)
    await this.preferences.setNumber(PreferenceKeys.ELEVENLABS_SPEED, this.speed)
    this.mimoBaseUrl = this.mimoBaseUrl.trim() || DEFAULT_MIMO_TTS_BASE_URL
    await this.preferences.setString(PreferenceKeys.MIMO_TTS_BASE_URL, this.mimoBaseUrl)
    await this.preferences.setString(PreferenceKeys.MIMO_TTS_API_KEY, this.mimoApiKey.trim())
    await this.preferences.setString(PreferenceKeys.MIMO_TTS_MODEL, this.mimoModel)
    await this.preferences.setString(PreferenceKeys.MIMO_TTS_VOICE, this.mimoVoice)
    await this.preferences.setString(PreferenceKeys.MIMO_TTS_VOICE_DESCRIPTION, this.mimoVoiceDescription.trim())
    this.deepseekBaseUrl = this.deepseekBaseUrl.trim() || DEFAULT_DEEPSEEK_TTS_BASE_URL
    await this.preferences.setBoolean(
      PreferenceKeys.DEEPSEEK_TTS_USE_CONFIGURED_PROVIDER,
      this.deepseekUseConfiguredProvider
    )
    await this.preferences.setString(PreferenceKeys.DEEPSEEK_TTS_BASE_URL, this.deepseekBaseUrl)
    await this.preferences.setString(PreferenceKeys.DEEPSEEK_TTS_API_KEY, this.deepseekApiKey.trim())
    await this.preferences.setString(PreferenceKeys.DEEPSEEK_TTS_VOICE_ID, normalizeDeepSeekTTSVoice(this.deepseekVoiceId))
    await this.preferences.setBoolean(PreferenceKeys.DEEPSEEK_TTS_FILTER_MARKDOWN, this.deepseekFilterMarkdown)
    await this.preferences.setBoolean(PreferenceKeys.TTS_CACHE_ENABLED, this.cacheEnabled)
    await this.preferences.setNumber(PreferenceKeys.TTS_CACHE_MAX_SIZE_MB, this.cacheMaxSizeMb)
    await this.preferences.setNumber(PreferenceKeys.TTS_CACHE_RETENTION_HOURS, this.cacheRetentionHours)
    this.refreshCacheStats()
    setAppUiStateValue(AppStorageKeys.TTS_ENABLED, this.ttsEnabled)
    this.savedSettingsSnapshot = this.buildSettingsSnapshot()

    if (showSuccess) {
      this.showMessage($r('app.string.tts_saved'), SnackBarTone.SUCCESS)
    }
  }

  private async testPlayback(): Promise<void> {
    if (this.isTesting) {
      this.previewService.stop()
      this.isTesting = false
      return
    }
    if (!this.ttsEnabled) {
      this.showMessage($r('app.string.tts_enable_before_test'), SnackBarTone.ERROR)
      return
    }
    if (this.engine === TTSEngineType.ELEVENLABS &&
      (this.elevenLabsApiKey.trim() === '' || this.elevenLabsVoiceId.trim() === '')) {
      this.showMessage($r('app.string.tts_elevenlabs_required'), SnackBarTone.ERROR)
      return
    }
    if (this.engine === TTSEngineType.MIMO) {
      if (this.mimoApiKey.trim() === '') {
        this.showMessage($r('app.string.tts_mimo_api_key_required'), SnackBarTone.ERROR)
        return
      }
      if (this.mimoModel === MiMoTTSModel.VOICE_DESIGN && this.mimoVoiceDescription.trim() === '') {
        this.showMessage($r('app.string.tts_mimo_description_required'), SnackBarTone.ERROR)
        return
      }
      if (this.mimoModel === MiMoTTSModel.VOICE_CLONE && this.mimoVoiceSampleName === '') {
        this.showMessage($r('app.string.tts_mimo_sample_required'), SnackBarTone.ERROR)
        return
      }
    }
    if (this.engine === TTSEngineType.DEEPSEEK) {
      if (this.deepseekUseConfiguredProvider) {
        const hasConfigured = await this.previewService.hasConfiguredDeepSeekApiKey()
        this.hasConfiguredDeepSeekKey = hasConfigured
        if (!hasConfigured) {
          this.showMessage(
            pickLocalizedText(
              '未检测到已配置的 DeepSeek API Key，请先在服务商中配置或关闭复用开关手动填写',
              'No configured DeepSeek API key found. Configure DeepSeek in Providers or disable reuse to enter one manually.'
            ),
            SnackBarTone.ERROR
          )
          return
        }
      } else if (this.deepseekApiKey.trim() === '') {
        this.showMessage(
          pickLocalizedText('请先填写 DeepSeek API Key', 'Please enter a DeepSeek API key'),
          SnackBarTone.ERROR
        )
        return
      }
    }

    const pageGeneration = this.settingsLoadGeneration
    await this.saveSettings(false)
    if (pageGeneration !== this.settingsLoadGeneration) {
      return
    }
    const context = this.getUIContext().getHostContext()
    if (context === undefined) {
      this.showMessage($r('app.string.tts_test_failed'), SnackBarTone.ERROR)
      return
    }

    this.isTesting = true
    await this.previewService.init(context)
    if (pageGeneration !== this.settingsLoadGeneration) {
      return
    }
    await this.previewService.speak('你好，欢迎使用 XCube 播报功能。Hello from XCube.', {
      onStart: (): void => {
        if (pageGeneration !== this.settingsLoadGeneration) {
          return
        }
        this.refreshCacheStats()
        this.showMessage($r('app.string.tts_test_started'), SnackBarTone.SUCCESS)
      },
      onComplete: (): void => {
        if (pageGeneration !== this.settingsLoadGeneration) {
          return
        }
        this.isTesting = false
        this.refreshCacheStats()
      },
      onError: (error: string): void => {
        if (pageGeneration !== this.settingsLoadGeneration) {
          return
        }
        this.isTesting = false
        this.showMessage(error, SnackBarTone.ERROR)
      }
    })
  }

  private showMessage(message: Resource | string, tone: SnackBarTone): void {
    const options = new SnackBarDisplayOptions()
    options.message = message
    options.tone = tone
    showSnackBar(this.getUIContext(), options)
  }

  private async chooseMiMoVoiceSample(): Promise<void> {
    const context = this.getUIContext().getHostContext()
    if (context === undefined || this.isImportingVoiceSample) {
      return
    }
    const generation = this.settingsLoadGeneration
    this.isImportingVoiceSample = true
    try {
      const options = new picker.DocumentSelectOptions()
      options.maxSelectNumber = 1
      options.fileSuffixFilters = ['.mp3', '.wav']
      const uris = await new picker.DocumentViewPicker(context).select(options)
      if (uris.length === 0 || generation !== this.settingsLoadGeneration) {
        return
      }
      const name = importMiMoVoiceSample(context, uris[0])
      // The imported file is durable; preferences only keep its display name, never the audio Base64.
      await this.preferences.setString(PreferenceKeys.MIMO_TTS_VOICE_SAMPLE_NAME, name)
      if (generation === this.settingsLoadGeneration) {
        this.mimoVoiceSampleName = name
      }
    } catch (error) {
      if (generation === this.settingsLoadGeneration) {
        this.showMessage(error instanceof Error ? error.message : JSON.stringify(error), SnackBarTone.ERROR)
      }
    } finally {
      if (generation === this.settingsLoadGeneration) {
        this.isImportingVoiceSample = false
      }
    }
  }

  private getModelSelectedIndex(): number {
    for (let index = 0; index < this.modelOptions.length; index++) {
      if (this.modelOptions[index].value === this.elevenLabsModelId) {
        return index
      }
    }
    return 0
  }

  private getVoiceSelectedIndex(): number {
    for (let index = 0; index < this.voiceIds.length; index++) {
      if (this.voiceIds[index] === this.elevenLabsVoiceId) {
        return index
      }
    }
    return 0
  }

  private getDeepSeekVoiceLabel(voiceId: string): string {
    if (voiceId === 'tide') {
      return pickLocalizedText('Tide（暗潮 · 男声）', 'Tide (Male)')
    }
    return pickLocalizedText('Stella（海星 · 女声，默认）', 'Stella (Female, Default)')
  }

  private getDeepSeekVoiceOptions(): SelectOption[] {
    return DEEPSEEK_TTS_VOICES.map((voiceId: string): SelectOption => ({
      value: this.getDeepSeekVoiceLabel(voiceId)
    }))
  }

  private getDeepSeekVoiceSelectedIndex(): number {
    const index = DEEPSEEK_TTS_VOICES.indexOf(normalizeDeepSeekTTSVoice(this.deepseekVoiceId))
    return index >= 0 ? index : 0
  }

  private getCacheSizeOptions(): SelectOption[] {
    return TTS_CACHE_SIZE_OPTIONS_MB.map((sizeMb: number): SelectOption => ({ value: `${sizeMb} MB` }))
  }

  private getCacheSizeSelectedIndex(): number {
    const index = TTS_CACHE_SIZE_OPTIONS_MB.indexOf(this.cacheMaxSizeMb)
    return index >= 0 ? index : 1
  }

  private formatRetentionLabel(hours: number): string {
    if (hours < 24 || hours % 24 !== 0) {
      return pickLocalizedText(`${hours} 小时`, `${hours} hours`)
    }
    if (hours === 24) {
      return pickLocalizedText('24 小时', '24 hours')
    }
    const days = Math.round(hours / 24)
    return pickLocalizedText(`${days} 天`, `${days} days`)
  }

  private getCacheRetentionOptions(): SelectOption[] {
    return TTS_CACHE_RETENTION_OPTIONS_HOURS.map((hours: number): SelectOption => ({
      value: this.formatRetentionLabel(hours)
    }))
  }

  private getCacheRetentionSelectedIndex(): number {
    const index = TTS_CACHE_RETENTION_OPTIONS_HOURS.indexOf(this.cacheRetentionHours)
    return index >= 0 ? index : 1
  }

  private formatCacheBytes(bytes: number): string {
    if (bytes < 1024) {
      return `${bytes} B`
    }
    if (bytes < 1024 * 1024) {
      return `${(bytes / 1024).toFixed(1)} KB`
    }
    return `${(bytes / (1024 * 1024)).toFixed(1)} MB`
  }

  private getCacheUsageText(): string {
    if (this.cacheFileCount <= 0 || this.cacheTotalBytes <= 0) {
      return pickLocalizedText('暂无缓存', 'No cached audio')
    }
    const sizeText = this.formatCacheBytes(this.cacheTotalBytes)
    return pickLocalizedText(
      `${sizeText} · ${this.cacheFileCount} 段音频`,
      `${sizeText} · ${this.cacheFileCount} clips`
    )
  }

  private refreshCacheStats(): void {
    const context = this.getUIContext().getHostContext()
    const stats = this.previewService.applyCacheLimits(this.cacheMaxSizeMb, this.cacheRetentionHours, context)
    this.cacheFileCount = stats.fileCount
    this.cacheTotalBytes = stats.totalBytes
  }

  private async setCacheEnabled(enabled: boolean): Promise<void> {
    this.cacheEnabled = enabled
    await this.preferences.setBoolean(PreferenceKeys.TTS_CACHE_ENABLED, enabled)
  }

  private async setCacheMaxSizeMb(sizeMb: number): Promise<void> {
    this.cacheMaxSizeMb = sizeMb
    await this.preferences.setNumber(PreferenceKeys.TTS_CACHE_MAX_SIZE_MB, sizeMb)
    this.refreshCacheStats()
  }

  private async setCacheRetentionHours(hours: number): Promise<void> {
    this.cacheRetentionHours = hours
    await this.preferences.setNumber(PreferenceKeys.TTS_CACHE_RETENTION_HOURS, hours)
    this.refreshCacheStats()
  }

  private handleClearCache(): void {
    if (this.isTesting) {
      this.previewService.stop()
      this.isTesting = false
    }
    const context = this.getUIContext().getHostContext()
    const stats = this.previewService.clearAudioCache(context)
    this.cacheFileCount = stats.fileCount
    this.cacheTotalBytes = stats.totalBytes
    this.showMessage(
      pickLocalizedText('已清空播报临时缓存', 'Temporary audio cache cleared'),
      SnackBarTone.SUCCESS
    )
  }

  private getContentMaxWidth(): number {
    return getSettingsPageContentMaxWidth(
      this.layoutSizeClass,
      this.windowWidthVp,
      this.settingsDetailPresentationMode,
      this.windowHeightVp
    )
  }

  private isDetailPaneMode(): boolean {
    return this.settingsDetailPresentationMode === SettingsPagePresentationMode.DETAIL_PANE
  }

  private getFloatingActionBarBottomPadding(): number {
    return 14 + getSettingsPageCompactTabsTotalInset(
      this.px2vp(this.bottomAvoidHeight),
      this.settingsDetailPresentationMode
    )
  }

  private getContentBottomPadding(): number {
    return 86 + this.getFloatingActionBarBottomPadding()
  }

  private getCompactContentTopPadding(): number {
    return this.px2vp(this.topAvoidHeight) + 56
  }

  private getCompactTitleBarOptions(): HdsNavigationTitleBarOptions {
    return buildHdsTopNavigationTitleBarOptionsForPage(this.materialType, this.materialLevel, this.windowWidthVp, this.windowHeightVp, (): void => this.CompactTitleStackBuilder(), [], this)
  }

  private handleBack(): void {
    if (ttsSettingsPathStack !== null && ttsSettingsPathStack.size() > 0) {
      ttsSettingsPathStack.pop()
    }
  }

  @Builder
  private EnableCardContent() {
    Column({ space: 12 }) {
      Row({ space: 14 }) {
        Column() {
          SymbolGlyph($r('sys.symbol.speaker_wave_2'))
            .fontSize(22)
            .fontColor([this.ttsEnabled ? Color.White : this.themePrimary])
        }
        .width(44)
        .height(44)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.ttsEnabled ? this.themePrimary : Color.Transparent)
        .borderRadius(14)
        .border({ width: 1, color: this.ttsEnabled ? this.themePrimary : this.themePrimaryLight })
        .scale({ x: this.ttsEnabled ? 1 : 0.92, y: this.ttsEnabled ? 1 : 0.92 })
        .animation({ duration: 320, curve: curves.springMotion(0.35, 0.82) })

        Text($r('app.string.tts_enabled_desc'))
          .font(getSettingsTypography().subtitle)
          .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
          .fontColor($r('app.color.text_caption'))
          .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.ttsEnabled })
          .accessibilityText($r('app.string.tts_enabled_title'))
          .selectedColor(this.themePrimary)
          .switchPointColor(Color.White)
          .systemMaterial(createAppImmersiveMaterial())
          .animation({ duration: 280, curve: curves.springMotion(0.35, 0.82) })
          .onChange((value: boolean): void => {
            this.setEnabled(value)
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Divider()
        .strokeWidth(0.5)
        .color(getAppUiState().themeDivider)

      Row({ space: 12 }) {
        Column({ space: 2 }) {
          Text(pickLocalizedText('允许后台播报', 'Background Playback'))
            .font(getSettingsTypography().itemTitle)
            .fontColor($r('app.color.text_primary'))
            .width('100%')

          Text(pickLocalizedText('退到后台或锁屏后继续播报，并支持锁屏与控制中心播控',
            'Keep speaking in the background or on lock screen with system media controls'))
            .font(getSettingsTypography().subtitle)
            .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
            .fontColor($r('app.color.text_caption'))
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Toggle({ type: ToggleType.Switch, isOn: this.backgroundPlaybackEnabled })
          .accessibilityText(pickLocalizedText('允许后台播报', 'Background Playback'))
          .selectedColor(this.themePrimary)
          .switchPointColor(Color.White)
          .systemMaterial(createAppImmersiveMaterial())
          .enabled(this.ttsEnabled)
          .animation({ duration: 280, curve: curves.springMotion(0.35, 0.82) })
          .onChange((value: boolean): void => {
            void this.setBackgroundPlaybackEnabled(value)
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .opacity(this.ttsEnabled ? 1 : 0.48)
    }
    .width('100%')
  }

  @Builder
  private EngineOption(
    engine: TTSEngineType,
    title: Resource
  ) {
    Column() {
      Column({ space: 8 }) {
        Row() {
          Stack({ alignContent: Alignment.Center }) {
            if (engine === TTSEngineType.LOCAL) {
              SymbolGlyph($r('sys.symbol.speaker_wave_2'))
                .fontSize(20)
                .fontColor([this.themePrimary])
            } else {
              ProviderIcon({
                iconType: 'image',
                customImagePath: resolveLobeProviderIconUrl(engine),
                iconSize: 20,
                radius: 0,
                textIcon: engine === TTSEngineType.ELEVENLABS ? 'EL' :
                  (engine === TTSEngineType.DEEPSEEK ? 'DS' : 'Mi'),
                tintColor: this.themePrimary,
                fallbackSymbol: $r('sys.symbol.speaker_wave_2'),
                fallbackColor: this.themePrimary
              })
            }
          }
          .width(32)
          .height(32)
          .flexShrink(0)
          .borderRadius(11)
          .backgroundColor(withColorAlpha(this.themePrimary, this.engine === engine ? '20' : '0E'))
          .accessibilityLevel('no-hide-descendants')

          Blank()

          SymbolGlyph(this.engine === engine ? $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.circle'))
            .fontSize(18)
            .fontColor([this.engine === engine ? this.themePrimary : $r('app.color.text_tertiary')])
            .opacity(this.engine === engine ? 1 : 0.45)
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(title)
          .font(getSettingsTypography().itemTitle)
          .fontSize(14)
          .lineHeight(19)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor(this.engine === engine ? this.themePrimary : getAppUiState().themeTextPrimary)
          .width('100%')
      }
      .width('100%')
      .height(82)
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .backgroundColor(this.engine === engine
        ? withColorAlpha(this.themePrimary, getAppUiState().isDarkMode ? '22' : '14')
        : withColorAlpha(getAppUiState().themeTextPrimary, getAppUiState().isDarkMode ? '0D' : '05'))
      .border({
        width: 1,
        color: this.engine === engine
          ? withColorAlpha(this.themePrimary, getAppUiState().isDarkMode ? '99' : '77')
          : getAppUiState().themeDivider,
        radius: LIST_MATERIAL_CARD_RADIUS
      })
      .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      .clip(true)
      .enabled(this.ttsEnabled)
      .accessibilityGroup(true)
      .accessibilityText(title)
      .accessibilityChecked(this.engine === engine)
      .onClick((): void => {
        this.selectEngine(engine)
      })
    }
    .layoutWeight(1)
  }

  @Builder
  private EngineCardContent() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        this.EngineOption(
          TTSEngineType.LOCAL,
          $r('app.string.tts_engine_local')
        )
        this.EngineOption(
          TTSEngineType.ELEVENLABS,
          $r('app.string.tts_engine_elevenlabs')
        )
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Row({ space: 10 }) {
        this.EngineOption(
          TTSEngineType.MIMO,
          $r('app.string.tts_engine_mimo')
        )
        this.EngineOption(
          TTSEngineType.DEEPSEEK,
          $r('app.string.tts_engine_deepseek')
        )
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .opacity(this.ttsEnabled ? 1 : 0.55)
    .animation({ duration: 220, curve: Curve.EaseOut })
  }

  @Builder
  private InputField(
    label: Resource,
    value: string,
    placeholder: Resource | string,
    password: boolean,
    onChange: (value: string) => void
  ) {
    Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
      Text(label)
        .font(getSettingsTypography().fieldLabel)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')

      ImmersiveFieldSurface({ cornerRadius: 16 }) {
        TextInput({ text: value, placeholder: placeholder })
          .width('100%')
          .backgroundColor(Color.Transparent)
          .type(password ? InputType.Password : InputType.Normal)
          .enableAutoFill(false)
          .height(46)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .borderRadius(16)
          .padding({ left: 12, right: 12 })
          .enabled(this.ttsEnabled)
          .onChange(onChange)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private VoiceSelector() {
    Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
      Row({ space: 10 }) {
        Text($r('app.string.tts_voice_id'))
          .font(getSettingsTypography().fieldLabel)
          .fontColor($r('app.color.text_secondary'))
          .layoutWeight(1)

        Stack({ alignContent: Alignment.TopStart }) {
          ImmersiveButtonSurface({
            materialFactory: () => (createAppImmersiveMaterial({
              materialColor: Color.Transparent,
              applyShadow: false,
              interactive: true,
              lightEffect: { color: undefined }
            })),
            fallbackShadow: false,
            cornerRadius: 14
          }) {
            Button() {
              Row({ space: 5 }) {
                SymbolGlyph($r('sys.symbol.arrow_2_circlepath'))
                  .fontSize(14)
                  .fontColor([this.themePrimary])
                  .rotate({ angle: this.isLoadingVoices ? 180 : 0 })
                  .animation({ duration: 250, curve: Curve.EaseOut })

                Text(this.isLoadingVoices ?
                  $r('app.string.tts_loading_voices') : $r('app.string.tts_load_voices'))
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.themePrimary)
              }
              .alignItems(VerticalAlign.Center)
            }
            .height(32)
            .padding({ left: 10, right: 10 })
            .backgroundColor(Color.Transparent)
            .borderRadius(14)
            .stateEffect(false)
            .enabled(this.ttsEnabled && !this.isLoadingVoices)
            .onClick((): void => {
              this.loadVoices()
            })
          }
        }
        .height(32)
        .enabled(this.ttsEnabled && !this.isLoadingVoices)
        .clip(false)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.voiceOptions.length > 0) {
        Select(this.voiceOptions)
          .selected(this.getVoiceSelectedIndex())
          .value(this.voiceOptions[this.getVoiceSelectedIndex()].value)
          .width('100%')
          .height(46)
          .font({ size: 13 })
          .fontColor($r('app.color.text_primary'))
          .selectedOptionFontColor(this.themePrimary)
          .borderRadius(14)
          .attributeModifier(new SelectMaterialModifier())
          .enabled(this.ttsEnabled)
          .onSelect((index: number, _value: string): void => {
            if (index >= 0 && index < this.voiceIds.length) {
              this.elevenLabsVoiceId = this.voiceIds[index]
            }
          })
      } else {
        Select([{
          value: this.isLoadingVoices ?
            $r('app.string.tts_loading_voices') : $r('app.string.tts_voice_fetch_first')
        }])
          .selected(0)
          .width('100%')
          .height(46)
          .font({ size: 13 })
          .fontColor($r('app.color.text_tertiary'))
          .borderRadius(14)
          .attributeModifier(new SelectMaterialModifier())
          .enabled(false)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private StabilitySlider() {
    Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
      Row() {
        Text($r('app.string.tts_stability'))
          .font(getSettingsTypography().itemTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .layoutWeight(1)

        Text(this.stability.toFixed(2))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_caption'))
          .width(52)
          .textAlign(TextAlign.End)
      }
      .width('100%')

      Slider({ value: this.stability, min: 0, max: 1, step: 0.05, style: SliderStyle.InSet })
        .width('100%')
        .trackThickness(8)
        .blockSize({ width: 22, height: 22 })
        .selectedColor(this.themePrimaryLight)
        .trackColor(Color.White)
        .blockColor(this.themePrimary)
        .blockBorderColor(this.themePrimary)
        .blockBorderWidth(1)
        .showSteps(false)
        .showTips(false)
        .systemMaterial(createAppImmersiveMaterial())
        .enabled(this.ttsEnabled)
        .onChange((value: number, _mode: SliderChangeMode): void => {
          this.stability = Math.round(value * 100) / 100
        })
    }
    .width('100%')
    .padding({ top: 4, bottom: 10 })
  }

  @Builder
  private SimilaritySlider() {
    Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
      Row() {
        Text($r('app.string.tts_similarity_boost'))
          .font(getSettingsTypography().itemTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .layoutWeight(1)

        Text(this.similarityBoost.toFixed(2))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_caption'))
          .width(52)
          .textAlign(TextAlign.End)
      }
      .width('100%')

      Slider({ value: this.similarityBoost, min: 0, max: 1, step: 0.05, style: SliderStyle.InSet })
        .width('100%')
        .trackThickness(8)
        .blockSize({ width: 22, height: 22 })
        .selectedColor(this.themePrimaryLight)
        .trackColor(Color.White)
        .blockColor(this.themePrimary)
        .blockBorderColor(this.themePrimary)
        .blockBorderWidth(1)
        .showSteps(false)
        .showTips(false)
        .systemMaterial(createAppImmersiveMaterial())
        .enabled(this.ttsEnabled)
        .onChange((value: number, _mode: SliderChangeMode): void => {
          this.similarityBoost = Math.round(value * 100) / 100
        })
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
  }

  @Builder
  private SpeedSlider() {
    Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
      Row() {
        Text($r('app.string.tts_speed'))
          .font(getSettingsTypography().itemTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .layoutWeight(1)

        Text(`${this.speed.toFixed(2)}×`)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_caption'))
          .width(52)
          .textAlign(TextAlign.End)
      }
      .width('100%')

      Slider({ value: this.speed, min: 0.7, max: 1.2, step: 0.05, style: SliderStyle.InSet })
        .width('100%')
        .trackThickness(8)
        .blockSize({ width: 22, height: 22 })
        .selectedColor(this.themePrimaryLight)
        .trackColor(Color.White)
        .blockColor(this.themePrimary)
        .blockBorderColor(this.themePrimary)
        .blockBorderWidth(1)
        .showSteps(false)
        .showTips(false)
        .systemMaterial(createAppImmersiveMaterial())
        .enabled(this.ttsEnabled)
        .onChange((value: number, _mode: SliderChangeMode): void => {
          this.speed = Math.round(value * 100) / 100
        })
    }
    .width('100%')
    .padding({ top: 10, bottom: 4 })
  }

  @Builder
  private ElevenLabsCardContent() {
    Column({ space: 16 }) {
      this.InputField(
        $r('app.string.tts_api_base_url'),
        this.elevenLabsBaseUrl,
        DEFAULT_ELEVENLABS_BASE_URL,
        false,
        (value: string): void => {
          if (value !== this.elevenLabsBaseUrl) {
            this.cancelVoiceLoading()
            this.voiceOptions = []
            this.voiceIds = []
          }
          this.elevenLabsBaseUrl = value
        }
      )
      this.InputField(
        $r('app.string.tts_api_key'),
        this.elevenLabsApiKey,
        'xi-api-key',
        true,
        (value: string): void => {
          if (value !== this.elevenLabsApiKey) {
            this.cancelVoiceLoading()
            this.voiceOptions = []
            this.voiceIds = []
          }
          this.elevenLabsApiKey = value
        }
      )
      this.VoiceSelector()

      Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
        Text($r('app.string.tts_model'))
          .font(getSettingsTypography().fieldLabel)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')

        Select(this.modelOptions)
          .selected(this.getModelSelectedIndex())
          .value(this.elevenLabsModelId)
          .width('100%')
          .height(46)
          .font({ size: 13 })
          .fontColor($r('app.color.text_primary'))
          .selectedOptionFontColor(this.themePrimary)
          .borderRadius(14)
          .attributeModifier(new SelectMaterialModifier())
          .enabled(this.ttsEnabled)
          .onSelect((_index: number, value: string): void => {
            this.elevenLabsModelId = value
          })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Divider()
        .color(getAppUiState().themePrimaryLight)

      ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
        Column() {
          this.StabilitySlider()

          Divider()
            .color(getAppUiState().themePrimaryLight)

          this.SimilaritySlider()

          Divider()
            .color(getAppUiState().themePrimaryLight)

          this.SpeedSlider()
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .backgroundColor(Color.Transparent)
        .borderRadius(LIST_MATERIAL_CARD_RADIUS)
      }

      Divider()
        .color(getAppUiState().themePrimaryLight)

      Text($r('app.string.tts_output_format_note'))
        .font(getSettingsTypography().subtitle)
        .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
        .fontColor($r('app.color.text_caption'))
        .width('100%')

      Text($r('app.string.tts_security_note'))
        .font(getSettingsTypography().subtitle)
        .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
        .fontColor($r('app.color.text_caption'))
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .opacity(this.ttsEnabled ? 1 : 0.5)
    .animation({ duration: 220, curve: Curve.EaseOut })
  }

  @Builder
  private MiMoSelector(
    label: Resource,
    options: SelectOption[],
    selected: number,
    value: string,
    onSelect: (index: number, value: string) => void
  ) {
    Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
      Text(label)
        .font(getSettingsTypography().fieldLabel)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
      Select(options)
        .selected(selected)
        .value(value)
        .width('100%')
        .height(46)
        .font({ size: 13 })
        .fontColor($r('app.color.text_primary'))
        .selectedOptionFontColor(this.themePrimary)
        .borderRadius(14)
        .attributeModifier(new SelectMaterialModifier())
        .enabled(this.ttsEnabled)
        .onSelect(onSelect)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private MiMoCardContent() {
    Column({ space: 16 }) {
      this.InputField($r('app.string.tts_api_base_url'), this.mimoBaseUrl, DEFAULT_MIMO_TTS_BASE_URL, false,
        (value: string): void => { this.mimoBaseUrl = value })
      this.InputField($r('app.string.tts_api_key'), this.mimoApiKey, 'api-key', true,
        (value: string): void => { this.mimoApiKey = value })
      this.MiMoSelector($r('app.string.tts_model'), this.mimoModelOptions,
        this.mimoModels.indexOf(this.mimoModel), this.mimoModel,
        (_index: number, value: string): void => { this.mimoModel = normalizeMiMoTTSModel(value) })

      if (this.mimoModel === MiMoTTSModel.PRESET) {
        this.MiMoSelector($r('app.string.tts_voice_id'), this.mimoVoiceOptions,
          MIMO_TTS_VOICES.indexOf(this.mimoVoice), this.mimoVoice,
          (_index: number, value: string): void => { this.mimoVoice = value })
      } else if (this.mimoModel === MiMoTTSModel.VOICE_DESIGN) {
        Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
          Text($r('app.string.tts_mimo_voice_description'))
            .font(getSettingsTypography().fieldLabel)
            .fontColor($r('app.color.text_secondary'))
          ImmersiveFieldSurface({ cornerRadius: 16 }) {
            TextArea({ text: this.mimoVoiceDescription, placeholder: $r('app.string.tts_mimo_description_placeholder') })
              .width('100%')
              .backgroundColor(Color.Transparent)
              .height(110)
              .fontSize(14)
              .fontColor($r('app.color.text_primary'))
              .placeholderColor($r('app.color.text_tertiary'))
              .borderRadius(16)
              .padding(12)
              .enabled(this.ttsEnabled)
              .onChange((value: string): void => { this.mimoVoiceDescription = value })
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      } else {
        Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
          Text($r('app.string.tts_mimo_voice_sample'))
            .font(getSettingsTypography().fieldLabel)
            .fontColor($r('app.color.text_secondary'))
          Button(this.isImportingVoiceSample ? $r('app.string.tts_mimo_importing_sample') :
            $r('app.string.tts_mimo_import_sample'))
            .width('100%')
            .height(46)
            .fontSize(14)
            .fontColor(this.themePrimary)
            .backgroundColor(Color.Transparent)
            .borderRadius(16)
            .border({ width: 1, color: this.themePrimaryLight })
            .enabled(this.ttsEnabled && !this.isImportingVoiceSample && !this.isTesting)
            .onClick((): void => { this.chooseMiMoVoiceSample() })
          if (this.mimoVoiceSampleName !== '') {
            Text(this.mimoVoiceSampleName)
              .fontSize(12)
              .fontColor($r('app.color.text_primary'))
              .maxLines(2)
          }
          Text($r('app.string.tts_mimo_sample_note'))
            .font(getSettingsTypography().subtitle)
            .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
            .fontColor($r('app.color.text_caption'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .opacity(this.ttsEnabled ? 1 : 0.5)
  }

  @Builder
  private DeepSeekCardContent() {
    Column({ space: 16 }) {
      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text(pickLocalizedText('直接使用已配置的 DeepSeek 密钥', 'Use Configured DeepSeek API Key'))
            .font(getSettingsTypography().itemTitle)
            .fontColor(getAppUiState().themeTextPrimary)
            .width('100%')

          Text(this.hasConfiguredDeepSeekKey
            ? pickLocalizedText('检测到已配置 DeepSeek 服务商密钥。', 'Configured DeepSeek provider key detected.')
            : pickLocalizedText('未检测到已配置的 DeepSeek 服务商密钥，可先在服务商中配置或关闭开关手动填写。', 'No configured DeepSeek provider key detected; configure it in Providers or disable to enter manually.'))
            .font(getSettingsTypography().subtitle)
            .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
            .fontColor(this.hasConfiguredDeepSeekKey ? this.themePrimary : $r('app.color.text_caption'))
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Toggle({ type: ToggleType.Switch, isOn: this.deepseekUseConfiguredProvider })
          .accessibilityText(pickLocalizedText('直接使用已配置的 DeepSeek 密钥', 'Use Configured DeepSeek API Key'))
          .selectedColor(this.themePrimary)
          .switchPointColor(Color.White)
          .systemMaterial(createAppImmersiveMaterial())
          .enabled(this.ttsEnabled)
          .animation({ duration: 280, curve: curves.springMotion(0.35, 0.82) })
          .onChange((value: boolean): void => {
            this.deepseekUseConfiguredProvider = value
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (!this.deepseekUseConfiguredProvider) {
        this.InputField(
          $r('app.string.tts_api_base_url'),
          this.deepseekBaseUrl,
          DEFAULT_DEEPSEEK_TTS_BASE_URL,
          false,
          (value: string): void => { this.deepseekBaseUrl = value }
        )

        this.InputField(
          $r('app.string.tts_api_key'),
          this.deepseekApiKey,
          'sk-...',
          true,
          (value: string): void => { this.deepseekApiKey = value }
        )
      }

      Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
        Text($r('app.string.tts_voice_id'))
          .font(getSettingsTypography().fieldLabel)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')

        Select(this.getDeepSeekVoiceOptions())
          .selected(this.getDeepSeekVoiceSelectedIndex())
          .value(this.getDeepSeekVoiceLabel(this.deepseekVoiceId))
          .width('100%')
          .height(46)
          .font({ size: 13 })
          .fontColor($r('app.color.text_primary'))
          .selectedOptionFontColor(this.themePrimary)
          .borderRadius(14)
          .attributeModifier(new SelectMaterialModifier())
          .enabled(this.ttsEnabled)
          .onSelect((index: number, _value: string): void => {
            if (index >= 0 && index < DEEPSEEK_TTS_VOICES.length) {
              this.deepseekVoiceId = DEEPSEEK_TTS_VOICES[index]
            }
          })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Divider()
        .color(getAppUiState().themePrimaryLight)

      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text(pickLocalizedText('自动过滤 Markdown', 'Filter Markdown'))
            .font(getSettingsTypography().itemTitle)
            .fontColor(getAppUiState().themeTextPrimary)
            .width('100%')

          Text(pickLocalizedText('在合成前由 DeepSeek 服务端自动滤除残留 Markdown 符号。', 'Automatically strip residual Markdown syntax on DeepSeek server before synthesis.'))
            .font(getSettingsTypography().subtitle)
            .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
            .fontColor($r('app.color.text_caption'))
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Toggle({ type: ToggleType.Switch, isOn: this.deepseekFilterMarkdown })
          .accessibilityText(pickLocalizedText('自动过滤 Markdown', 'Filter Markdown'))
          .selectedColor(this.themePrimary)
          .switchPointColor(Color.White)
          .systemMaterial(createAppImmersiveMaterial())
          .enabled(this.ttsEnabled)
          .animation({ duration: 280, curve: curves.springMotion(0.35, 0.82) })
          .onChange((value: boolean): void => {
            this.deepseekFilterMarkdown = value
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .opacity(this.ttsEnabled ? 1 : 0.5)
  }

  @Builder
  private CacheCardContent() {
    Column({ space: 16 }) {
      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text(pickLocalizedText('启用临时缓存', 'Enable Temporary Cache'))
            .font(getSettingsTypography().itemTitle)
            .fontColor(getAppUiState().themeTextPrimary)
            .width('100%')

          Text(pickLocalizedText(
            '缓存已合成的在线播报音频，重复播报同一消息时直接复用，不重复消耗额度。',
            'Cache synthesized online audio so replaying the same message reuses local clips without spending extra quota.'
          ))
            .font(getSettingsTypography().subtitle)
            .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
            .fontColor($r('app.color.text_caption'))
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Toggle({ type: ToggleType.Switch, isOn: this.cacheEnabled })
          .accessibilityText(pickLocalizedText('启用临时缓存', 'Enable Temporary Cache'))
          .selectedColor(this.themePrimary)
          .switchPointColor(Color.White)
          .systemMaterial(createAppImmersiveMaterial())
          .enabled(this.ttsEnabled)
          .animation({ duration: 280, curve: curves.springMotion(0.35, 0.82) })
          .onChange((value: boolean): void => {
            void this.setCacheEnabled(value)
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.cacheEnabled) {
        Divider()
          .color(getAppUiState().themePrimaryLight)

        Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
          Text(pickLocalizedText('缓存空间上限', 'Cache Size Limit'))
            .font(getSettingsTypography().fieldLabel)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')

          Select(this.getCacheSizeOptions())
            .selected(this.getCacheSizeSelectedIndex())
            .value(`${this.cacheMaxSizeMb} MB`)
            .width('100%')
            .height(46)
            .font({ size: 13 })
            .fontColor($r('app.color.text_primary'))
            .selectedOptionFontColor(this.themePrimary)
            .borderRadius(14)
            .attributeModifier(new SelectMaterialModifier())
            .enabled(this.ttsEnabled)
            .onSelect((index: number, _value: string): void => {
              if (index >= 0 && index < TTS_CACHE_SIZE_OPTIONS_MB.length) {
                void this.setCacheMaxSizeMb(TTS_CACHE_SIZE_OPTIONS_MB[index])
              }
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: SETTINGS_HEADING_CONTENT_GAP }) {
          Text(pickLocalizedText('缓存保留时长', 'Cache Retention'))
            .font(getSettingsTypography().fieldLabel)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')

          Select(this.getCacheRetentionOptions())
            .selected(this.getCacheRetentionSelectedIndex())
            .value(this.formatRetentionLabel(this.cacheRetentionHours))
            .width('100%')
            .height(46)
            .font({ size: 13 })
            .fontColor($r('app.color.text_primary'))
            .selectedOptionFontColor(this.themePrimary)
            .borderRadius(14)
            .attributeModifier(new SelectMaterialModifier())
            .enabled(this.ttsEnabled)
            .onSelect((index: number, _value: string): void => {
              if (index >= 0 && index < TTS_CACHE_RETENTION_OPTIONS_HOURS.length) {
                void this.setCacheRetentionHours(TTS_CACHE_RETENTION_OPTIONS_HOURS[index])
              }
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }

      Divider()
        .color(getAppUiState().themePrimaryLight)

      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text(pickLocalizedText('当前已缓存', 'Cached Audio'))
            .font(getSettingsTypography().itemTitle)
            .fontColor(getAppUiState().themeTextPrimary)
            .width('100%')

          Text(this.getCacheUsageText())
            .font(getSettingsTypography().subtitle)
            .lineHeight(SETTINGS_SUBTITLE_LINE_HEIGHT)
            .fontColor($r('app.color.text_caption'))
            .width('100%')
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
            cornerRadius: 14
          }) {
            Button() {
              Row({ space: 5 }) {
                SymbolGlyph($r('sys.symbol.trash'))
                  .fontSize(14)
                  .fontColor([this.cacheFileCount > 0 ? $r('app.color.status_error') : $r('app.color.text_tertiary')])

                Text(pickLocalizedText('清空缓存', 'Clear Cache'))
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.cacheFileCount > 0 ? $r('app.color.status_error') : $r('app.color.text_tertiary'))
              }
              .alignItems(VerticalAlign.Center)
            }
            .height(34)
            .padding({ left: 12, right: 12 })
            .backgroundColor(Color.Transparent)
            .borderRadius(14)
            .stateEffect(false)
            .enabled(this.cacheFileCount > 0)
            .onClick((): void => {
              this.handleClearCache()
            })
          }
        }
        .height(34)
        .opacity(this.cacheFileCount > 0 ? 1 : 0.5)
        .clip(false)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .opacity(this.ttsEnabled ? 1 : 0.55)
    .animation({ duration: 220, curve: Curve.EaseOut })
  }

  @Builder
  private ActionButtons() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.TopStart }) {
        ImmersiveButtonSurface({
          materialFactory: () => (createAppImmersiveMaterial({
              materialColor: Color.Transparent,
              applyShadow: true,
              interactive: true,
              lightEffect: { color: undefined }
            })),
          fallbackShadow: true,
          cornerRadius: 24
        }) {
          Button() {
            Row({ space: 7 }) {
              SymbolGlyph(this.isTesting ?
                $r('sys.symbol.xmark_circle_fill') : $r('sys.symbol.speaker_wave_2'))
                .fontSize(17)
                .fontColor([this.themePrimary])
                .scale({ x: this.isTesting ? 1.08 : 1, y: this.isTesting ? 1.08 : 1 })
                .animation({ duration: 280, curve: curves.springMotion(0.35, 0.82) })

              Text(this.isTesting ? $r('app.string.tts_stop_test') : $r('app.string.tts_test'))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.themePrimary)
            }
            .alignItems(VerticalAlign.Center)
          }
          .height(48)
          .backgroundColor(shouldUseWrappedMaterial()
            ? Color.Transparent
            : withColorAlpha(getAppUiState().themeSurface, 'E6'))
          .borderRadius(24)
          .border({ width: shouldUseWrappedMaterial() ? 0 : 1, color: this.themePrimaryLight, radius: 24 })
          .stateEffect(false)
          .onClick((): void => {
            this.testPlayback()
          })
          .width('100%')
        }
      }
      .layoutWeight(1)
      .height(48)
      .scale({ x: this.isTesting ? 0.98 : 1, y: this.isTesting ? 0.98 : 1 })
      .animation({ duration: 280, curve: curves.springMotion(0.35, 0.82) })
      .clip(false)

      Stack({ alignContent: Alignment.TopStart }) {
        if (this.hasUnsavedChanges()) {
          ImmersiveButtonSurface({
            materialFactory: () => (createAppImmersiveMaterial({
                materialColor: withColorAlpha(this.themePrimary, '26'),
                applyShadow: true,
                interactive: true,
                lightEffect: { color: undefined }
              })),
            fallbackShadow: true,
            cornerRadius: 24
          }) {
            Button() {
              Row({ space: 7 }) {
                SymbolGlyph($r('sys.symbol.save'))
                  .fontSize(17)
                  .fontColor([this.themePrimary])

                Text($r('app.string.tts_save'))
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.themePrimary)
              }
              .alignItems(VerticalAlign.Center)
            }
            .height(48)
            .backgroundColor(shouldUseWrappedMaterial()
              ? Color.Transparent
              : withColorAlpha(this.themePrimary, '24'))
            .borderRadius(24)
            .border({ width: shouldUseWrappedMaterial() ? 0 : 1, color: withColorAlpha(this.themePrimary, '55'), radius: 24 })
            .stateEffect(false)
            .onClick((): void => {
              this.saveSettings()
            })
            .width('100%')
          }
        } else {
          ImmersiveButtonSurface({
            materialFactory: () => (createAppImmersiveMaterial({
                materialColor: withColorAlpha('#22C55E', getAppUiState().isDarkMode ? '38' : '2E'),
                applyShadow: true,
                interactive: true,
                lightEffect: { color: undefined }
              })),
            fallbackShadow: true,
            cornerRadius: 24
          }) {
            Button() {
              Row({ space: 7 }) {
                SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                  .fontSize(17)
                  .fontColor([this.getSavedButtonAccentColor()])

                Text(pickLocalizedText('已保存', 'Saved'))
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.getSavedButtonAccentColor())
              }
              .alignItems(VerticalAlign.Center)
            }
            .height(48)
            .backgroundColor(shouldUseWrappedMaterial()
              ? Color.Transparent
              : withColorAlpha('#22C55E', getAppUiState().isDarkMode ? '36' : '28'))
            .borderRadius(24)
            .border({ width: shouldUseWrappedMaterial() ? 0 : 1, color: withColorAlpha('#22C55E', '66'), radius: 24 })
            .stateEffect(false)
            .width('100%')
          }
        }
      }
      .layoutWeight(1)
      .height(48)
      .clip(false)
    }
    .width('100%')
    .hitTestBehavior(HitTestMode.Transparent)
  }

  @Builder
  private PageContent(includeCompactTopSpacer: boolean) {
    Stack({ alignContent: Alignment.Bottom }) {
      Scroll(this.compactScroller) {
        Column() {
          Column() {
            if (includeCompactTopSpacer) {
              Blank()
                .width('100%')
                .height(this.getCompactContentTopPadding())
            }

          SettingsSectionHeading({
            title: $r('app.string.tts_enabled_title'),
            topGap: includeCompactTopSpacer ? 16 : 0
          })
          Stack() {
            ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
              Column() {
                this.EnableCardContent()
              }
              .width('100%')
              .padding(18)
              .backgroundColor(Color.Transparent)
              .borderRadius(LIST_MATERIAL_CARD_RADIUS)
              .animation({ duration: 320, curve: curves.springMotion(0.35, 0.82) })
            }
          }
          .width('100%')
          .scale({ x: this.ttsEnabled ? 1 : 0.99, y: this.ttsEnabled ? 1 : 0.99 })
          .animation({ duration: 320, curve: curves.springMotion(0.35, 0.82) })
          .clip(false)
          .hitTestBehavior(HitTestMode.Transparent)

          SettingsSectionHeading({
            title: $r('app.string.tts_engine_title'),
            topGap: 16
          })
            .opacity(this.ttsEnabled ? 1 : 0.55)
            .animation({ duration: 220, curve: Curve.EaseOut })
          ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
            Column() {
              this.EngineCardContent()
            }
            .width('100%')
            .padding(10)
            .backgroundColor(Color.Transparent)
            .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          }

          if (this.engine === TTSEngineType.ELEVENLABS ||
            this.engine === TTSEngineType.MIMO ||
            this.engine === TTSEngineType.DEEPSEEK) {
            Column() {
              SettingsSectionHeading({
                title: this.engine === TTSEngineType.MIMO ? $r('app.string.tts_mimo_config') :
                  (this.engine === TTSEngineType.DEEPSEEK ?
                    'DeepSeek TTS API' :
                    $r('app.string.tts_elevenlabs_config')),
                topGap: 16
              })
                .opacity(this.ttsEnabled ? 1 : 0.5)
              ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
                Column() {
                  if (this.engine === TTSEngineType.MIMO) {
                    this.MiMoCardContent()
                  } else if (this.engine === TTSEngineType.DEEPSEEK) {
                    this.DeepSeekCardContent()
                  } else {
                    this.ElevenLabsCardContent()
                  }
                }
                .width('100%')
                .padding(18)
                .backgroundColor(Color.Transparent)
                .borderRadius(LIST_MATERIAL_CARD_RADIUS)
              }
            }
            .width('100%')
            .transition(TransitionEffect.OPACITY.animation({ duration: 200, curve: Curve.EaseOut }))
            .clip(false)
            .hitTestBehavior(HitTestMode.Transparent)
          }

          SettingsSectionHeading({
            title: pickLocalizedText('临时缓存', 'Temporary Cache'),
            topGap: 16
          })
            .opacity(this.ttsEnabled ? 1 : 0.55)
            .animation({ duration: 220, curve: Curve.EaseOut })
          ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
            Column() {
              this.CacheCardContent()
            }
            .width('100%')
            .padding(18)
            .backgroundColor(Color.Transparent)
            .borderRadius(LIST_MATERIAL_CARD_RADIUS)
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: this.getContentMaxWidth() })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 16, right: 16, top: 2, bottom: this.getContentBottomPadding() })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
    .edgeEffect(EdgeEffect.Spring)

      Column() {
        Column() {
          this.ActionButtons()
        }
        .width('100%')
        .constraintSize({ maxWidth: this.getContentMaxWidth() })
        .hitTestBehavior(HitTestMode.Transparent)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 16, right: 16, bottom: this.getFloatingActionBarBottomPadding() })
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  private DetailPaneHeader() {
    Column() {
      Row() {
        Text($r('app.string.settings_tts'))
          .font(getSettingsTypography().pageTitle)
          .fontColor(getAppUiState().themeTextPrimary)
          .layoutWeight(1)
      }
      .width('100%')
      .height(56)
      .padding({ left: 24, right: 24 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(getAppUiState().themeBackground)
    .border({ width: { bottom: 1 }, color: getAppUiState().themePrimaryLight })
  }

  @Builder
  private CompactTitleStackBuilder() {
    SettingsCompactTitleBarContent({
      title: $r('app.string.settings_tts'),
      onBack: (): void => {
        this.handleBack()
      }
    })
  }

  build() {
    Stack() {
      AppThemeBackgroundLayer()

      Column() {
        if (this.isDetailPaneMode()) {
          HdsNavigation() {
            this.PageContent(true)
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
            this.PageContent(true)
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
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
  }
}

@Builder
export function TTSSettingsPageBuilder(name: string, param: Object) {
  NavDestination() {
    TTSSettingsPage()
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext): void => {
    ttsSettingsPathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (ttsSettingsPathStack !== null && ttsSettingsPathStack.size() > 0) {
      ttsSettingsPathStack.pop()
    }
    return true
  })
}
