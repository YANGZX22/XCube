import { TextReader, ReadStateCode } from '@kit.SpeechKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { common, wantAgent, WantAgent } from '@kit.AbilityKit'
import { fileIo } from '@kit.CoreFileKit'
import { http } from '@kit.NetworkKit'
import { media } from '@kit.MediaKit'
import { audio } from '@kit.AudioKit'
import { avSession } from '@kit.AVSessionKit'
import { image } from '@kit.ImageKit'
import { util } from '@kit.ArkTS'
import { getPreferencesService, PreferenceKeys } from './PreferencesService'
import { getBackgroundRunGuardService } from './BackgroundRunGuardService'
import { getDatabaseService, ProviderConfig } from './DatabaseService'
import { getEffectiveApiKey } from '../config/PresetProviders'
import { readMiMoVoiceSample } from './MiMoVoiceSampleService'
import { DeepSeekProviderCredential, resolveConfiguredDeepSeekApiKey } from '../utils/DeepSeekWebSearchUtils'
import {
  buildDeepSeekTTSEndpoint,
  buildDeepSeekTTSRequest,
  DEEPSEEK_TTS_VOICES,
  DeepSeekTTSSettings,
  DEFAULT_DEEPSEEK_TTS_BASE_URL,
  DEFAULT_DEEPSEEK_TTS_VOICE,
  normalizeDeepSeekTTSVoice,
  normalizeWavAudioAndMeasureMs,
  parseWavDurationMs
} from '../utils/DeepSeekTTSUtils'
import {
  buildMiMoTTSEndpoint,
  buildMiMoTTSRequest,
  decodeMiMoTTSAudio,
  DEFAULT_MIMO_TTS_BASE_URL,
  DEFAULT_MIMO_TTS_VOICE,
  MiMoTTSModel,
  MiMoTTSSettings,
  normalizeMiMoTTSModel
} from '../utils/MiMoTTSUtils'

export enum TTSEngineType {
  LOCAL = 'local',
  ELEVENLABS = 'elevenlabs',
  MIMO = 'mimo',
  DEEPSEEK = 'deepseek'
}

export function normalizeTTSEngine(engine: string): TTSEngineType {
  if (engine === TTSEngineType.MIMO) {
    return TTSEngineType.MIMO
  }
  if (engine === TTSEngineType.DEEPSEEK) {
    return TTSEngineType.DEEPSEEK
  }
  return engine === TTSEngineType.ELEVENLABS ? TTSEngineType.ELEVENLABS : TTSEngineType.LOCAL
}

export const DEFAULT_ELEVENLABS_BASE_URL: string = 'https://api.elevenlabs.io'
export const DEFAULT_ELEVENLABS_MODEL_ID: string = 'eleven_multilingual_v2'
export const DEFAULT_ELEVENLABS_STABILITY: number = 0.5
export const DEFAULT_ELEVENLABS_SIMILARITY_BOOST: number = 0.75
export const DEFAULT_ELEVENLABS_SPEED: number = 1.0

// 首段短切块保证快速起播，后续切块适中并提前预取，避免长对话播报跟不上或触发单次长度上限。
const ELEVENLABS_FIRST_CHUNK_MAX_CHARS: number = 220
const ELEVENLABS_NEXT_CHUNK_MAX_CHARS: number = 800
const MIMO_FIRST_CHUNK_MAX_CHARS: number = 180
const MIMO_NEXT_CHUNK_MAX_CHARS: number = 450
const DEEPSEEK_FIRST_CHUNK_MAX_CHARS: number = 220
const DEEPSEEK_NEXT_CHUNK_MAX_CHARS: number = 650
const API_PREFETCH_MAX_CONCURRENCY: number = 2
const API_CHUNK_RETRY_DELAY_MS: number = 600

// 临时音频缓存默认配置：保存在应用 cacheDir 下，重复播报同一消息直接复用本地缓存，不重复消耗额度。
export const DEFAULT_TTS_BACKGROUND_PLAYBACK: boolean = true
export const DEFAULT_TTS_CACHE_ENABLED: boolean = true
const MEDIA_SESSION_BUNDLE_NAME: string = 'com.zixiao.xcube'
const MEDIA_SESSION_ABILITY_NAME: string = 'EntryAbility'
const TTS_ALBUM_COVER_RAWFILE: string = 'tts-album-cover.jpg'
const PAUSED_BACKGROUND_RELEASE_DELAY_MS: number = 30000
const MEDIA_STATE_SYNC_MIN_INTERVAL_MS: number = 1000
export const DEFAULT_TTS_CACHE_MAX_SIZE_MB: number = 50
export const DEFAULT_TTS_CACHE_RETENTION_HOURS: number = 24
export const TTS_CACHE_SIZE_OPTIONS_MB: number[] = [20, 50, 100, 200, 500]
export const TTS_CACHE_RETENTION_OPTIONS_HOURS: number[] = [6, 24, 72, 168, 720]
const TTS_CACHE_DIR_NAME: string = 'xcube_tts_cache'
const BYTES_PER_MB: number = 1024 * 1024
const MS_PER_HOUR: number = 60 * 60 * 1000

export class TTSCacheStats {
  fileCount: number
  totalBytes: number

  constructor(fileCount: number, totalBytes: number) {
    this.fileCount = fileCount
    this.totalBytes = totalBytes
  }
}

class CachedAudioEntry {
  cacheKey: string
  path: string
  sizeBytes: number
  lastAccessMs: number
  ephemeral: boolean
  durationMs: number

  constructor(
    cacheKey: string,
    path: string,
    sizeBytes: number,
    lastAccessMs: number,
    ephemeral: boolean = false,
    durationMs: number = 0
  ) {
    this.cacheKey = cacheKey
    this.path = path
    this.sizeBytes = sizeBytes
    this.lastAccessMs = lastAccessMs
    this.ephemeral = ephemeral
    this.durationMs = durationMs
  }
}

export class TTSPlaybackProgress {
  currentTimeMs: number = 0
  durationMs: number = 0
  progress: number = 0
  chunkIndex: number = 0
  chunkCount: number = 1
  loadedChunkCount: number = 0
  isPaused: boolean = false
  isLoading: boolean = false
  canSeek: boolean = false
  isDurationEstimated: boolean = false

  constructor(
    currentTimeMs: number = 0,
    durationMs: number = 0,
    progress: number = 0,
    chunkIndex: number = 0,
    chunkCount: number = 1,
    isPaused: boolean = false,
    isLoading: boolean = false,
    canSeek: boolean = false,
    isDurationEstimated: boolean = false,
    loadedChunkCount: number = 0
  ) {
    this.currentTimeMs = currentTimeMs
    this.durationMs = durationMs
    this.progress = progress
    this.chunkIndex = chunkIndex
    this.chunkCount = chunkCount
    this.loadedChunkCount = loadedChunkCount
    this.isPaused = isPaused
    this.isLoading = isLoading
    this.canSeek = canSeek
    this.isDurationEstimated = isDurationEstimated
  }
}

// TTS事件回调接口
export interface TTSCallback {
  onStart: () => void
  onComplete: () => void
  onError: (error: string) => void
  onProgress?: (progress: TTSPlaybackProgress) => void
}

class TTSSettingsSnapshot {
  enabled: boolean = true
  backgroundPlayback: boolean = DEFAULT_TTS_BACKGROUND_PLAYBACK
  engine: TTSEngineType = TTSEngineType.LOCAL
  elevenLabsBaseUrl: string = DEFAULT_ELEVENLABS_BASE_URL
  elevenLabsApiKey: string = ''
  elevenLabsVoiceId: string = ''
  elevenLabsModelId: string = DEFAULT_ELEVENLABS_MODEL_ID
  elevenLabsStability: number = DEFAULT_ELEVENLABS_STABILITY
  elevenLabsSimilarityBoost: number = DEFAULT_ELEVENLABS_SIMILARITY_BOOST
  elevenLabsSpeed: number = DEFAULT_ELEVENLABS_SPEED
  mimo: MiMoTTSSettings = new MiMoTTSSettings()
  deepseek: DeepSeekTTSSettings = new DeepSeekTTSSettings()
  cacheEnabled: boolean = DEFAULT_TTS_CACHE_ENABLED
  cacheMaxSizeMb: number = DEFAULT_TTS_CACHE_MAX_SIZE_MB
  cacheRetentionHours: number = DEFAULT_TTS_CACHE_RETENTION_HOURS
}

class ElevenLabsVoiceSettingsPayload {
  stability: number
  similarity_boost: number
  speed: number
  use_speaker_boost: boolean = true

  constructor(stability: number, similarityBoost: number, speed: number) {
    this.stability = stability
    this.similarity_boost = similarityBoost
    this.speed = speed
  }
}

class ElevenLabsTTSRequestPayload {
  text: string
  model_id: string
  voice_settings: ElevenLabsVoiceSettingsPayload
  previous_text?: string
  next_text?: string

  constructor(text: string, modelId: string, voiceSettings: ElevenLabsVoiceSettingsPayload) {
    this.text = text
    this.model_id = modelId
    this.voice_settings = voiceSettings
  }
}

interface ElevenLabsVoiceApiItem {
  voice_id: string
  name: string
  category?: string
}

interface ElevenLabsVoicesApiResponse {
  voices: ElevenLabsVoiceApiItem[]
  has_more: boolean
  next_page_token?: string | null
}

export class ElevenLabsVoiceInfo {
  voiceId: string
  name: string
  category: string

  constructor(voiceId: string, name: string, category: string) {
    this.voiceId = voiceId
    this.name = name
    this.category = category
  }
}

export class TTSService {
  private context: common.Context | null = null
  private localReaderInitialized: boolean = false
  private localReaderBackgroundPlayback: boolean | null = null
  private isReading: boolean = false
  private currentCallback: TTSCallback | null = null
  private currentReadId: string = ''
  private currentMediaTitle: string = 'AI 回复播报'
  private activeRequestToken: number = 0
  private activeEngine: TTSEngineType = TTSEngineType.LOCAL
  private localStopPromise: Promise<void> | null = null
  private apiBackgroundPlaybackEnabled: boolean = DEFAULT_TTS_BACKGROUND_PLAYBACK
  private pausedByAudioInterrupt: boolean = false
  private pausedBgReleaseTimerId: number = -1
  private mediaSession: avSession.AVSession | null = null
  private mediaSessionCreating: Promise<avSession.AVSession | null> | null = null
  private mediaSessionActive: boolean = false
  private mediaCoverPixelMap: image.PixelMap | null = null
  private lastOverallCurrentMs: number = 0
  private lastOverallDurationMs: number = 0
  private lastMediaMetadataDurationMs: number = -1
  private lastMediaMetadataTitle: string = ''
  private lastMediaStateSyncMs: number = 0
  private lastMediaPlaybackState: avSession.PlaybackState = avSession.PlaybackState.PLAYBACK_STATE_INITIAL

  private activeApiRequests: Set<http.HttpRequest> = new Set<http.HttpRequest>()
  private apiPlayer: media.AVPlayer | null = null
  private apiAudioFile: fileIo.File | null = null
  private apiChunks: string[] = []
  private apiChunkEstimatedMs: number[] = []
  private apiChunkActualMs: number[] = []
  private apiChunkLoadedFlags: boolean[] = []
  private apiInFlightChunkCount: number = 0
  private apiChunkIndex: number = 0
  private apiChunkCurrentMs: number = 0
  private apiChunkDurationMs: number = 0
  private apiIsPaused: boolean = false
  private apiIsLoadingChunk: boolean = false
  private apiPendingSeekRatio: number = -1
  private apiPlaySessionVersion: number = 0
  private apiStartNotified: boolean = false
  private apiSettings: TTSSettingsSnapshot | null = null
  private apiVoiceSampleHash: string = ''
  private apiChunkPromises: Map<number, Promise<CachedAudioEntry>> = new Map<number, Promise<CachedAudioEntry>>()
  private apiProtectedCacheKeys: Set<string> = new Set<string>()
  private apiEphemeralPaths: Set<string> = new Set<string>()
  private audioCacheInitialized: boolean = false
  private audioCacheIndex: Map<string, CachedAudioEntry> = new Map<string, CachedAudioEntry>()
  private cacheMaxBytes: number = DEFAULT_TTS_CACHE_MAX_SIZE_MB * BYTES_PER_MB
  private cacheMaxAgeMs: number = DEFAULT_TTS_CACHE_RETENTION_HOURS * MS_PER_HOUR
  private voiceListRequest: http.HttpRequest | null = null

  // 保存上下文；本地朗读引擎按需初始化，避免用户选择 API 时仍启动系统朗读控件。
  async init(context: common.Context): Promise<void> {
    this.context = context
  }

  // 获取当前 ElevenLabs 账号可用的语音，供设置页的 Voice ID 选择器使用。
  async listElevenLabsVoices(baseUrl: string, apiKey: string): Promise<ElevenLabsVoiceInfo[]> {
    const normalizedApiKey = apiKey.trim()
    if (normalizedApiKey === '') {
      throw new Error('请先填写 ElevenLabs API Key')
    }

    const voices: ElevenLabsVoiceInfo[] = []
    const seenVoiceIds: Set<string> = new Set<string>()
    let nextPageToken: string = ''
    let hasMore: boolean = true
    let pageCount: number = 0

    while (hasMore && pageCount < 20) {
      const request = http.createHttp()
      this.voiceListRequest = request
      let endpoint = `${this.buildElevenLabsApiRoot(baseUrl)}/v2/voices` +
        '?page_size=100&sort=name&sort_direction=asc&include_total_count=false'
      if (nextPageToken !== '') {
        endpoint += `&next_page_token=${encodeURIComponent(nextPageToken)}`
      }

      try {
        const response = await request.request(endpoint, {
          method: http.RequestMethod.GET,
          header: {
            'Accept': 'application/json',
            'xi-api-key': normalizedApiKey
          },
          connectTimeout: 15000,
          readTimeout: 30000,
          expectDataType: http.HttpDataType.STRING
        })
        if (response.responseCode < 200 || response.responseCode >= 300) {
          const detail = this.decodeResponseBody(response.result)
          throw new Error(detail !== '' ?
            `获取 ElevenLabs 语音失败 (${response.responseCode}): ${detail}` :
            `获取 ElevenLabs 语音失败 (${response.responseCode})`)
        }
        if (typeof response.result !== 'string') {
          throw new Error('ElevenLabs 返回了无法识别的语音列表')
        }

        const parsed = JSON.parse(response.result) as ElevenLabsVoicesApiResponse
        if (!Array.isArray(parsed.voices)) {
          throw new Error('ElevenLabs 返回的语音列表格式无效')
        }
        for (let index = 0; index < parsed.voices.length; index++) {
          const item = parsed.voices[index]
          const voiceId = item.voice_id?.trim() ?? ''
          if (voiceId === '' || seenVoiceIds.has(voiceId)) {
            continue
          }
          seenVoiceIds.add(voiceId)
          voices.push(new ElevenLabsVoiceInfo(
            voiceId,
            item.name?.trim() ?? voiceId,
            item.category?.trim() ?? ''
          ))
        }

        hasMore = parsed.has_more === true
        nextPageToken = parsed.next_page_token ?? ''
        if (nextPageToken === '') {
          hasMore = false
        }
        pageCount += 1
      } catch (error) {
        if (error instanceof Error && error.message.startsWith('获取 ElevenLabs')) {
          throw error
        }
        const err = error as BusinessError
        throw new Error(`获取 ElevenLabs 语音失败: ${err.message ?? JSON.stringify(error)}`)
      } finally {
        if (this.voiceListRequest === request) {
          this.voiceListRequest = null
        }
        try {
          request.destroy()
        } catch (_error) {}
      }
    }
    return voices
  }

  cancelVoiceListRequest(): void {
    if (this.voiceListRequest === null) {
      return
    }
    try {
      this.voiceListRequest.destroy()
    } catch (_error) {}
    this.voiceListRequest = null
  }

  // 朗读文本。引擎配置每次读取，设置页修改后无需重建聊天页面。
  async speak(text: string, callback: TTSCallback, mediaTitle?: string): Promise<void> {
    if (this.context === null) {
      callback.onError('朗读服务未初始化')
      return
    }

    const settings = await this.loadSettings()
    if (!settings.enabled) {
      callback.onError('播报功能已关闭，请先在设置中开启')
      return
    }

    const processedText = this.preprocessTextForTTS(text)
    if (processedText === '') {
      callback.onError('没有可朗读的内容')
      return
    }

    this.stop()
    this.activeRequestToken += 1
    const requestToken = this.activeRequestToken
    this.currentCallback = callback
    this.activeEngine = settings.engine
    this.apiBackgroundPlaybackEnabled = settings.backgroundPlayback
    this.currentMediaTitle = this.resolveMediaTitle(mediaTitle, processedText)

    if (settings.engine === TTSEngineType.ELEVENLABS) {
      await this.speakWithElevenLabs(processedText, settings, requestToken)
      return
    }
    if (settings.engine === TTSEngineType.MIMO) {
      await this.speakWithMiMo(processedText, settings, requestToken)
      return
    }
    if (settings.engine === TTSEngineType.DEEPSEEK) {
      await this.speakWithDeepSeek(processedText, settings, requestToken)
      return
    }
    await this.speakWithLocalReader(processedText, settings.backgroundPlayback, requestToken)
  }

  onAppBackgroundChanged(inBackground: boolean): void {
    if (!inBackground) {
      return
    }
    if (this.activeEngine === TTSEngineType.LOCAL) {
      return
    }
    const hasActiveApiPlayback = this.isReading || this.apiIsLoadingChunk || this.apiPlayer !== null
    if (!hasActiveApiPlayback) {
      return
    }
    if (!this.apiBackgroundPlaybackEnabled) {
      // 用户关闭了后台播报：退到后台时自动暂停，切回前台可继续。
      if (!this.apiIsPaused) {
        this.pause()
      }
      return
    }
    if (!this.apiIsPaused) {
      getBackgroundRunGuardService().setAudioPlaybackActive(true)
    }
  }

  private resolveMediaTitle(mediaTitle: string | undefined, processedText: string): string {
    const trimmedTitle = mediaTitle?.trim() ?? ''
    if (trimmedTitle !== '') {
      return trimmedTitle.length > 48 ? `${trimmedTitle.slice(0, 48)}…` : trimmedTitle
    }
    const singleLine = processedText.replace(/\s+/g, ' ').trim()
    if (singleLine !== '') {
      return singleLine.length > 36 ? `${singleLine.slice(0, 36)}…` : singleLine
    }
    return 'AI 回复播报'
  }

  private resolveMediaArtist(engine: TTSEngineType): string {
    if (engine === TTSEngineType.ELEVENLABS) {
      return 'XCube · ElevenLabs'
    }
    if (engine === TTSEngineType.MIMO) {
      return 'XCube · MiMo TTS'
    }
    if (engine === TTSEngineType.DEEPSEEK) {
      return 'XCube · DeepSeek TTS'
    }
    return 'XCube 播报'
  }

  private clearPausedBgReleaseTimer(): void {
    if (this.pausedBgReleaseTimerId !== -1) {
      clearTimeout(this.pausedBgReleaseTimerId)
      this.pausedBgReleaseTimerId = -1
    }
  }

  private schedulePausedBgRelease(): void {
    this.clearPausedBgReleaseTimer()
    this.pausedBgReleaseTimerId = setTimeout((): void => {
      this.pausedBgReleaseTimerId = -1
      if (this.apiIsPaused || !this.isReading) {
        getBackgroundRunGuardService().setAudioPlaybackActive(false)
      }
    }, PAUSED_BACKGROUND_RELEASE_DELAY_MS)
  }

  private async ensureMediaSession(): Promise<avSession.AVSession | null> {
    if (this.context === null) {
      return null
    }
    try {
      if (!canIUse('SystemCapability.Multimedia.AVSession.Core')) {
        return null
      }
    } catch (_error) {
      return null
    }
    if (this.mediaSession !== null) {
      return this.mediaSession
    }
    if (this.mediaSessionCreating !== null) {
      return await this.mediaSessionCreating
    }

    const createTask = (async (): Promise<avSession.AVSession | null> => {
      if (this.context === null) {
        return null
      }
      try {
        const session = await avSession.createAVSession(this.context, 'XCubeTTS', 'audio')
        session.on('play', (): void => {
          this.resume()
        })
        session.on('pause', (): void => {
          this.pause()
        })
        session.on('stop', (): void => {
          this.handleExternalStop()
        })
        session.on('seek', (timeMs: number): void => {
          if (Number.isFinite(timeMs) && timeMs >= 0 && this.lastOverallDurationMs > 0) {
            this.seekToProgress(timeMs / this.lastOverallDurationMs)
          }
        })
        try {
          const launchAgent = await this.createMediaLaunchWantAgent()
          await session.setLaunchAbility(launchAgent)
        } catch (wantErr) {
          console.warn('TTSService', `setLaunchAbility skipped: ${JSON.stringify(wantErr)}`)
        }
        this.mediaSession = session
        return session
      } catch (error) {
        console.warn('TTSService', `createAVSession failed: ${JSON.stringify(error)}`)
        return null
      } finally {
        this.mediaSessionCreating = null
      }
    })()

    this.mediaSessionCreating = createTask
    return await createTask
  }

  private async createMediaLaunchWantAgent(): Promise<WantAgent> {
    const wantInfo: wantAgent.WantAgentInfo = {
      wants: [
        {
          bundleName: MEDIA_SESSION_BUNDLE_NAME,
          abilityName: MEDIA_SESSION_ABILITY_NAME
        }
      ],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: 101,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    }
    return await wantAgent.getWantAgent(wantInfo)
  }

  private handleExternalStop(): void {
    const callback = this.currentCallback
    this.stop()
    if (callback !== null) {
      callback.onComplete()
    }
  }

  private async ensureMediaCoverPixelMap(): Promise<image.PixelMap | undefined> {
    if (this.mediaCoverPixelMap !== null) {
      return this.mediaCoverPixelMap
    }
    if (this.context === null) {
      return undefined
    }
    let imageSource: image.ImageSource | null = null
    try {
      const rawBytes = await this.context.resourceManager.getRawFileContent(TTS_ALBUM_COVER_RAWFILE)
      const buffer = rawBytes.buffer.slice(rawBytes.byteOffset, rawBytes.byteOffset + rawBytes.byteLength)
      imageSource = image.createImageSource(buffer)
      const pixelMap = await imageSource.createPixelMap({
        desiredSize: { width: 256, height: 256 },
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888
      })
      this.mediaCoverPixelMap = pixelMap
      return pixelMap
    } catch (error) {
      console.warn('TTSService', `Failed to load TTS album cover: ${JSON.stringify(error)}`)
      return undefined
    } finally {
      if (imageSource !== null) {
        try {
          await imageSource.release()
        } catch (_releaseErr) {}
      }
    }
  }

  private async activateMediaSessionForApi(requestToken: number, durationMs: number): Promise<void> {
    if (this.activeEngine === TTSEngineType.LOCAL || requestToken !== this.activeRequestToken) {
      return
    }
    if (this.apiBackgroundPlaybackEnabled) {
      this.clearPausedBgReleaseTimer()
      getBackgroundRunGuardService().setAudioPlaybackActive(true)
    }
    const session = await this.ensureMediaSession()
    if (session === null || requestToken !== this.activeRequestToken) {
      return
    }
    const coverPixelMap = await this.ensureMediaCoverPixelMap()
    if (requestToken !== this.activeRequestToken) {
      return
    }
    try {
      const metadata: avSession.AVMetadata = {
        assetId: `xcube_tts_${requestToken}`,
        title: this.currentMediaTitle,
        artist: this.resolveMediaArtist(this.activeEngine),
        duration: Math.max(0, Math.round(durationMs)),
        mediaImage: coverPixelMap
      }
      this.lastMediaMetadataTitle = this.currentMediaTitle
      this.lastMediaMetadataDurationMs = metadata.duration ?? 0
      await session.setAVMetadata(metadata)
      if (requestToken !== this.activeRequestToken) {
        return
      }
      if (!this.mediaSessionActive) {
        await session.activate()
        this.mediaSessionActive = true
      }
      await this.pushMediaPlaybackState(
        this.apiIsPaused
          ? avSession.PlaybackState.PLAYBACK_STATE_PAUSE
          : (this.apiIsLoadingChunk
            ? avSession.PlaybackState.PLAYBACK_STATE_PREPARE
            : avSession.PlaybackState.PLAYBACK_STATE_PLAY),
        this.lastOverallCurrentMs,
        true
      )
    } catch (error) {
      console.warn('TTSService', `activateMediaSession failed: ${JSON.stringify(error)}`)
    }
  }

  private syncMediaSessionProgress(currentMs: number, durationMs: number, force: boolean): void {
    if (this.activeEngine === TTSEngineType.LOCAL || this.mediaSession === null || !this.mediaSessionActive) {
      return
    }
    const roundedDuration = Math.max(0, Math.round(durationMs))
    if (roundedDuration > 0 &&
      (this.lastMediaMetadataTitle !== this.currentMediaTitle ||
        Math.abs(roundedDuration - this.lastMediaMetadataDurationMs) >= 500)) {
      this.lastMediaMetadataTitle = this.currentMediaTitle
      this.lastMediaMetadataDurationMs = roundedDuration
      const metadata: avSession.AVMetadata = {
        assetId: `xcube_tts_${this.activeRequestToken}`,
        title: this.currentMediaTitle,
        artist: this.resolveMediaArtist(this.activeEngine),
        duration: roundedDuration,
        mediaImage: this.mediaCoverPixelMap ?? undefined
      }
      void this.mediaSession.setAVMetadata(metadata).catch(() => {})
    }
    const nextState = this.apiIsPaused
      ? avSession.PlaybackState.PLAYBACK_STATE_PAUSE
      : (this.apiIsLoadingChunk
        ? avSession.PlaybackState.PLAYBACK_STATE_PREPARE
        : avSession.PlaybackState.PLAYBACK_STATE_PLAY)
    void this.pushMediaPlaybackState(nextState, currentMs, force)
  }

  private async pushMediaPlaybackState(
    state: avSession.PlaybackState,
    elapsedMs: number,
    force: boolean
  ): Promise<void> {
    if (this.mediaSession === null || !this.mediaSessionActive) {
      return
    }
    const now = Date.now()
    if (!force && state === this.lastMediaPlaybackState &&
      now - this.lastMediaStateSyncMs < MEDIA_STATE_SYNC_MIN_INTERVAL_MS) {
      return
    }
    this.lastMediaPlaybackState = state
    this.lastMediaStateSyncMs = now
    const speed = this.activeEngine === TTSEngineType.ELEVENLABS && this.apiSettings !== null
      ? this.apiSettings.elevenLabsSpeed
      : 1.0
    const playbackState: avSession.AVPlaybackState = {
      state: state,
      speed: speed,
      position: {
        elapsedTime: Math.max(0, Math.round(elapsedMs)),
        updateTime: now
      }
    }
    try {
      await this.mediaSession.setAVPlaybackState(playbackState)
    } catch (_error) {}
  }

  private endMediaSessionAndBackgroundGuard(): void {
    this.clearPausedBgReleaseTimer()
    this.pausedByAudioInterrupt = false
    getBackgroundRunGuardService().setAudioPlaybackActive(false)
    if (this.mediaSession !== null && this.mediaSessionActive) {
      const session = this.mediaSession
      this.mediaSessionActive = false
      this.lastMediaPlaybackState = avSession.PlaybackState.PLAYBACK_STATE_STOP
      void session.setAVPlaybackState({
        state: avSession.PlaybackState.PLAYBACK_STATE_STOP,
        position: {
          elapsedTime: 0,
          updateTime: Date.now()
        }
      }).catch(() => {}).then((): void => {
        if (!this.mediaSessionActive) {
          void session.deactivate().catch(() => {})
        }
      })
    }
  }

  async resolveConfiguredDeepSeekProviderApiKey(): Promise<string> {
    try {
      const providerId = await getPreferencesService().getCurrentProviderId()
      const providers = await getDatabaseService().getAllProviders()
      const credentials: DeepSeekProviderCredential[] = []
      for (let i = 0; i < providers.length; i++) {
        const provider: ProviderConfig = providers[i]
        credentials.push(new DeepSeekProviderCredential(
          provider.id,
          provider.type,
          provider.baseUrl,
          getEffectiveApiKey(provider.id, provider.apiKey),
          provider.isEnabled
        ))
      }
      return resolveConfiguredDeepSeekApiKey(providerId, credentials)
    } catch (_error) {
      return ''
    }
  }

  async hasConfiguredDeepSeekApiKey(): Promise<boolean> {
    return (await this.resolveConfiguredDeepSeekProviderApiKey()) !== ''
  }

  private async loadSettings(): Promise<TTSSettingsSnapshot> {
    const prefs = getPreferencesService()
    const settings = new TTSSettingsSnapshot()
    settings.enabled = await prefs.getBoolean(PreferenceKeys.TTS_ENABLED, true)
    settings.backgroundPlayback = await prefs.getBoolean(
      PreferenceKeys.TTS_BACKGROUND_PLAYBACK,
      DEFAULT_TTS_BACKGROUND_PLAYBACK
    )
    const engine = await prefs.getString(PreferenceKeys.TTS_ENGINE, TTSEngineType.LOCAL)
    settings.engine = normalizeTTSEngine(engine)
    settings.cacheEnabled = await prefs.getBoolean(PreferenceKeys.TTS_CACHE_ENABLED, DEFAULT_TTS_CACHE_ENABLED)
    settings.cacheMaxSizeMb = Math.round(this.clamp(
      await prefs.getNumber(PreferenceKeys.TTS_CACHE_MAX_SIZE_MB, DEFAULT_TTS_CACHE_MAX_SIZE_MB),
      10,
      1024
    ))
    settings.cacheRetentionHours = Math.round(this.clamp(
      await prefs.getNumber(PreferenceKeys.TTS_CACHE_RETENTION_HOURS, DEFAULT_TTS_CACHE_RETENTION_HOURS),
      1,
      720
    ))
    this.cacheMaxBytes = settings.cacheMaxSizeMb * BYTES_PER_MB
    this.cacheMaxAgeMs = settings.cacheRetentionHours * MS_PER_HOUR
    if (settings.engine === TTSEngineType.MIMO) {
      settings.mimo.baseUrl = await prefs.getString(PreferenceKeys.MIMO_TTS_BASE_URL, DEFAULT_MIMO_TTS_BASE_URL)
      settings.mimo.apiKey = await prefs.getString(PreferenceKeys.MIMO_TTS_API_KEY, '')
      settings.mimo.model = normalizeMiMoTTSModel(
        await prefs.getString(PreferenceKeys.MIMO_TTS_MODEL, MiMoTTSModel.PRESET))
      settings.mimo.voice = await prefs.getString(PreferenceKeys.MIMO_TTS_VOICE, DEFAULT_MIMO_TTS_VOICE)
      settings.mimo.voiceDescription = await prefs.getString(PreferenceKeys.MIMO_TTS_VOICE_DESCRIPTION, '')
      return settings
    }
    if (settings.engine === TTSEngineType.DEEPSEEK) {
      settings.deepseek.useConfiguredProvider = await prefs.getBoolean(
        PreferenceKeys.DEEPSEEK_TTS_USE_CONFIGURED_PROVIDER,
        true
      )
      settings.deepseek.baseUrl = await prefs.getString(
        PreferenceKeys.DEEPSEEK_TTS_BASE_URL,
        DEFAULT_DEEPSEEK_TTS_BASE_URL
      )
      settings.deepseek.apiKey = await prefs.getString(PreferenceKeys.DEEPSEEK_TTS_API_KEY, '')
      settings.deepseek.voiceId = normalizeDeepSeekTTSVoice(
        await prefs.getString(PreferenceKeys.DEEPSEEK_TTS_VOICE_ID, DEFAULT_DEEPSEEK_TTS_VOICE)
      )
      settings.deepseek.filterMarkdown = await prefs.getBoolean(
        PreferenceKeys.DEEPSEEK_TTS_FILTER_MARKDOWN,
        true
      )
      return settings
    }
    settings.elevenLabsBaseUrl = await prefs.getString(
      PreferenceKeys.ELEVENLABS_BASE_URL,
      DEFAULT_ELEVENLABS_BASE_URL
    )
    settings.elevenLabsApiKey = await prefs.getString(PreferenceKeys.ELEVENLABS_API_KEY, '')
    settings.elevenLabsVoiceId = await prefs.getString(PreferenceKeys.ELEVENLABS_VOICE_ID, '')
    settings.elevenLabsModelId = await prefs.getString(
      PreferenceKeys.ELEVENLABS_MODEL_ID,
      DEFAULT_ELEVENLABS_MODEL_ID
    )
    settings.elevenLabsStability = this.clamp(
      await prefs.getNumber(PreferenceKeys.ELEVENLABS_STABILITY, DEFAULT_ELEVENLABS_STABILITY),
      0,
      1
    )
    settings.elevenLabsSimilarityBoost = this.clamp(
      await prefs.getNumber(
        PreferenceKeys.ELEVENLABS_SIMILARITY_BOOST,
        DEFAULT_ELEVENLABS_SIMILARITY_BOOST
      ),
      0,
      1
    )
    settings.elevenLabsSpeed = this.clamp(
      await prefs.getNumber(PreferenceKeys.ELEVENLABS_SPEED, DEFAULT_ELEVENLABS_SPEED),
      0.7,
      1.2
    )
    return settings
  }

  private async ensureLocalReaderInitialized(keepBackgroundRunning: boolean): Promise<void> {
    if (this.localReaderInitialized && this.localReaderBackgroundPlayback === keepBackgroundRunning) {
      return
    }
    if (this.localReaderInitialized) {
      try {
        TextReader.off('stateChange')
        TextReader.off('stop')
      } catch (_offErr) {}
      await TextReader.release().catch(() => {})
      this.localReaderInitialized = false
      this.localReaderBackgroundPlayback = null
    }
    if (this.context === null) {
      throw new Error('应用上下文不可用')
    }

    const readerParams: TextReader.ReaderParam = {
      isVoiceBrandVisible: true,
      businessBrandInfo: {
        panelName: 'XCube 播报'
      },
      keepBackgroundRunning: keepBackgroundRunning,
      // 1 为系统离线合成，保证“本地 TTS”不依赖第三方 API。
      online: 1,
      person: {
        tone: 0,
        style: 'interaction-broadcast'
      }
    }

    try {
      await TextReader.init(this.context, readerParams)
      TextReader.on('stateChange', (state: TextReader.ReadState) => {
        if (state.id !== this.currentReadId || this.activeEngine !== TTSEngineType.LOCAL) {
          return
        }
        if (state.state === ReadStateCode.PLAYING) {
          this.isReading = true
          if (this.currentCallback !== null) {
            this.currentCallback.onStart()
            if (this.currentCallback.onProgress !== undefined) {
              this.currentCallback.onProgress(new TTSPlaybackProgress(0, 0, 0, 0, 1, false, false, false))
            }
          }
        } else if (state.state === ReadStateCode.PAUSED || state.state === ReadStateCode.COMPLETED) {
          this.finishCurrentRequest()
        }
      })
      // 用户从系统朗读面板关闭播放时，及时恢复消息工具栏的播报图标。
      TextReader.on('stop', () => {
        if (this.activeEngine === TTSEngineType.LOCAL && this.currentCallback !== null) {
          this.finishCurrentRequest()
        }
      })
      this.localReaderInitialized = true
      this.localReaderBackgroundPlayback = keepBackgroundRunning
      console.info('TTSService', `Local TextReader initialized (keepBackground=${keepBackgroundRunning})`)
    } catch (error) {
      const err = error as BusinessError
      console.error('TTSService', `Local TextReader init failed: ${err.code}, ${err.message}`)
      throw new Error(`本地 TTS 初始化失败: ${err.message}`)
    }
  }

  private async speakWithLocalReader(
    text: string,
    keepBackgroundRunning: boolean,
    requestToken: number
  ): Promise<void> {
    try {
      // 本地 TextReader 自行托管系统朗读播控，避免与自定义 AVSession 冲突。
      this.endMediaSessionAndBackgroundGuard()
      await this.waitForLocalStop()
      if (requestToken !== this.activeRequestToken) {
        return
      }
      await this.ensureLocalReaderInitialized(keepBackgroundRunning)
      if (requestToken !== this.activeRequestToken) {
        return
      }

      const coverPixelMap = await this.ensureMediaCoverPixelMap()
      if (requestToken !== this.activeRequestToken) {
        return
      }
      this.currentReadId = `xcube${Date.now()}`
      const readInfoList: TextReader.ReadInfo[] = [{
        id: this.currentReadId,
        title: { text: this.currentMediaTitle, isClickable: false },
        author: { text: 'XCube 播报', isClickable: false },
        image: coverPixelMap,
        bodyInfo: text
      }]
      await TextReader.start(readInfoList, this.currentReadId)
    } catch (error) {
      if (requestToken !== this.activeRequestToken) {
        return
      }
      const message = error instanceof Error ? error.message : JSON.stringify(error)
      this.failCurrentRequest(message.startsWith('本地 TTS') ? message : `朗读失败: ${message}`)
    }
  }

  private async speakWithElevenLabs(
    text: string,
    settings: TTSSettingsSnapshot,
    requestToken: number
  ): Promise<void> {
    if (settings.elevenLabsApiKey.trim() === '') {
      this.failCurrentRequest('请先在播报设置中填写 ElevenLabs API Key')
      return
    }
    if (settings.elevenLabsVoiceId.trim() === '') {
      this.failCurrentRequest('请先在播报设置中填写 ElevenLabs Voice ID')
      return
    }

    this.ensureAudioCacheInitialized()
    this.initApiChunkTracking(
      this.splitTextProgressive(text, ELEVENLABS_FIRST_CHUNK_MAX_CHARS, ELEVENLABS_NEXT_CHUNK_MAX_CHARS),
      settings,
      ''
    )
    this.emitApiProgress()
    void this.activateMediaSessionForApi(requestToken, this.lastOverallDurationMs)
    await this.playChunkAtIndex(0, requestToken, 1)
  }

  private async speakWithMiMo(text: string, settings: TTSSettingsSnapshot, requestToken: number): Promise<void> {
    try {
      if (settings.mimo.apiKey.trim() === '') {
        throw new Error('请先在播报设置中填写 MiMo TTS API Key')
      }
      if (settings.mimo.model === MiMoTTSModel.VOICE_CLONE && this.context !== null) {
        settings.mimo.voiceSample = readMiMoVoiceSample(this.context)
      }
      this.ensureAudioCacheInitialized()
      this.initApiChunkTracking(
        this.splitTextProgressive(text, MIMO_FIRST_CHUNK_MAX_CHARS, MIMO_NEXT_CHUNK_MAX_CHARS),
        settings,
        settings.mimo.voiceSample !== '' ? this.hashText64Hex(settings.mimo.voiceSample) : ''
      )
      this.emitApiProgress()
      void this.activateMediaSessionForApi(requestToken, this.lastOverallDurationMs)
      await this.playChunkAtIndex(0, requestToken, 1)
    } catch (error) {
      if (requestToken === this.activeRequestToken) {
        this.failCurrentRequest(error instanceof Error ? error.message : JSON.stringify(error))
      }
    }
  }

  private async speakWithDeepSeek(text: string, settings: TTSSettingsSnapshot, requestToken: number): Promise<void> {
    try {
      if (settings.deepseek.useConfiguredProvider) {
        const providerKey = await this.resolveConfiguredDeepSeekProviderApiKey()
        if (requestToken !== this.activeRequestToken) {
          return
        }
        if (providerKey === '') {
          throw new Error('未检测到已配置的 DeepSeek API Key，请先在服务商中配置 DeepSeek 或关闭复用开关手动填写')
        }
        settings.deepseek.apiKey = providerKey
        // 自动复用服务商密钥时固定请求 DeepSeek 官方端点，避免将官方密钥转发至自定义域名。
        settings.deepseek.baseUrl = DEFAULT_DEEPSEEK_TTS_BASE_URL
      } else if (settings.deepseek.apiKey.trim() === '') {
        throw new Error('请先在播报设置中填写 DeepSeek API Key')
      }
      if (!DEEPSEEK_TTS_VOICES.includes(normalizeDeepSeekTTSVoice(settings.deepseek.voiceId))) {
        settings.deepseek.voiceId = DEFAULT_DEEPSEEK_TTS_VOICE
      }
      this.ensureAudioCacheInitialized()
      this.initApiChunkTracking(
        this.splitTextProgressive(text, DEEPSEEK_FIRST_CHUNK_MAX_CHARS, DEEPSEEK_NEXT_CHUNK_MAX_CHARS),
        settings,
        ''
      )
      this.emitApiProgress()
      void this.activateMediaSessionForApi(requestToken, this.lastOverallDurationMs)
      await this.playChunkAtIndex(0, requestToken, 1)
    } catch (error) {
      if (requestToken === this.activeRequestToken) {
        this.failCurrentRequest(error instanceof Error ? error.message : JSON.stringify(error))
      }
    }
  }

  private initApiChunkTracking(chunks: string[], settings: TTSSettingsSnapshot, voiceSampleHash: string): void {
    const speed = settings.engine === TTSEngineType.ELEVENLABS ? settings.elevenLabsSpeed : 1.0
    this.apiChunks = chunks
    this.apiChunkEstimatedMs = chunks.map((chunk: string): number => this.estimateChunkDurationMs(chunk, speed))
    this.apiChunkActualMs = chunks.map((): number => 0)
    this.apiChunkLoadedFlags = chunks.map((): boolean => false)
    this.apiInFlightChunkCount = 0
    this.apiChunkIndex = 0
    this.apiChunkCurrentMs = 0
    this.apiChunkDurationMs = 0
    this.apiIsPaused = false
    this.apiIsLoadingChunk = true
    this.apiPendingSeekRatio = -1
    this.apiPlaySessionVersion += 1
    this.apiStartNotified = false
    this.apiSettings = settings
    this.apiVoiceSampleHash = voiceSampleHash
    this.apiChunkPromises.clear()
    this.apiProtectedCacheKeys.clear()
    this.cleanupEphemeralAudioFiles()

    // 若部分或全部分段已命中本地缓存，启动时即读取真实音频时长，直接得到更准确的总时长与比例。
    if (settings.cacheEnabled) {
      for (let i = 0; i < chunks.length; i++) {
        const cacheKey = this.buildChunkCacheKey(i, settings)
        const cached = this.getCachedAudio(cacheKey)
        if (cached !== null) {
          this.apiProtectedCacheKeys.add(cacheKey)
          this.apiChunkLoadedFlags[i] = true
          const durationMs = this.ensureEntryDurationMs(cached)
          if (durationMs > 0) {
            this.apiChunkActualMs[i] = durationMs
          }
        }
      }
    }
  }

  private estimateChunkDurationMs(chunk: string, speed: number): number {
    const normalizedSpeed = this.clamp(speed, 0.7, 1.5)
    let estimatedMs = 0
    for (let i = 0; i < chunk.length; i++) {
      const code = chunk.charCodeAt(i)
      if ((code >= 0x4E00 && code <= 0x9FFF) || (code >= 0x3400 && code <= 0x4DBF) ||
        (code >= 0x3040 && code <= 0x30FF) || (code >= 0xAC00 && code <= 0xD7AF)) {
        estimatedMs += 235
      } else if (code === 0x0A || code === 0x3002 || code === 0xFF01 || code === 0xFF1F ||
        code === 0x2E || code === 0x21 || code === 0x3F) {
        estimatedMs += 300
      } else if (code === 0xFF0C || code === 0xFF1B || code === 0x3001 || code === 0x2C || code === 0x3B) {
        estimatedMs += 140
      } else if (code > 0x20) {
        estimatedMs += 72
      } else {
        estimatedMs += 24
      }
    }
    return Math.max(1200, Math.round(estimatedMs / normalizedSpeed))
  }

  private getEstimatedDurationScale(): number {
    let actualSum = 0
    let estimatedSum = 0
    for (let i = 0; i < this.apiChunkActualMs.length && i < this.apiChunkEstimatedMs.length; i++) {
      if (this.apiChunkActualMs[i] > 0 && this.apiChunkEstimatedMs[i] > 0) {
        actualSum += this.apiChunkActualMs[i]
        estimatedSum += this.apiChunkEstimatedMs[i]
      }
    }
    if (estimatedSum <= 0 || actualSum <= 0) {
      return 1
    }
    return this.clamp(actualSum / estimatedSum, 0.5, 2.0)
  }

  private getEffectiveChunkDurationMs(index: number, scale: number): number {
    if (index < 0 || index >= this.apiChunks.length) {
      return 0
    }
    if (index < this.apiChunkActualMs.length && this.apiChunkActualMs[index] > 0) {
      return this.apiChunkActualMs[index]
    }
    const base = index < this.apiChunkEstimatedMs.length ? this.apiChunkEstimatedMs[index] : 1200
    return Math.max(1000, Math.round(base * scale))
  }

  private hasEstimatedChunksRemaining(): boolean {
    for (let i = 0; i < this.apiChunkActualMs.length; i++) {
      if (this.apiChunkActualMs[i] <= 0) {
        return true
      }
    }
    return this.apiChunkActualMs.length === 0
  }

  private recordChunkActualDuration(chunkIndex: number, durationMs: number, requestToken: number): void {
    if (requestToken !== this.activeRequestToken || durationMs <= 0 ||
      chunkIndex < 0 || chunkIndex >= this.apiChunkActualMs.length) {
      return
    }
    const rounded = Math.round(durationMs)
    if (Math.abs(this.apiChunkActualMs[chunkIndex] - rounded) < 50) {
      return
    }
    this.apiChunkActualMs[chunkIndex] = rounded
    if (chunkIndex === this.apiChunkIndex) {
      this.apiChunkDurationMs = rounded
    }
    this.emitApiProgress()
  }

  private getLoadedChunkCount(): number {
    let count = 0
    for (let i = 0; i < this.apiChunkLoadedFlags.length; i++) {
      if (this.apiChunkLoadedFlags[i]) {
        count += 1
      }
    }
    return count
  }

  private markChunkLoaded(chunkIndex: number, durationMs: number, requestToken: number): void {
    if (requestToken !== this.activeRequestToken ||
      chunkIndex < 0 || chunkIndex >= this.apiChunkLoadedFlags.length) {
      return
    }
    this.apiChunkLoadedFlags[chunkIndex] = true
    if (durationMs > 0 && chunkIndex < this.apiChunkActualMs.length) {
      const rounded = Math.round(durationMs)
      this.apiChunkActualMs[chunkIndex] = rounded
      if (chunkIndex === this.apiChunkIndex) {
        this.apiChunkDurationMs = rounded
      }
    }
    this.emitApiProgress()
  }

  private emitApiProgress(): void {
    const callback = this.currentCallback
    if (callback === null || callback.onProgress === undefined) {
      return
    }
    const scale = this.getEstimatedDurationScale()
    let totalDurationMs = 0
    let prefixDurationMs = 0
    for (let i = 0; i < this.apiChunks.length; i++) {
      const chunkDur = this.getEffectiveChunkDurationMs(i, scale)
      totalDurationMs += chunkDur
      if (i < this.apiChunkIndex) {
        prefixDurationMs += chunkDur
      }
    }

    const currentChunkDur = this.getEffectiveChunkDurationMs(this.apiChunkIndex, scale)
    let inChunkCurrentMs = 0
    if (this.apiIsLoadingChunk && this.apiPendingSeekRatio >= 0) {
      inChunkCurrentMs = Math.round(currentChunkDur * this.clamp(this.apiPendingSeekRatio, 0, 1))
    } else if (this.apiChunkDurationMs > 0) {
      const chunkRatio = this.clamp(this.apiChunkCurrentMs / this.apiChunkDurationMs, 0, 1)
      inChunkCurrentMs = Math.round(currentChunkDur * chunkRatio)
    } else {
      inChunkCurrentMs = Math.min(this.apiChunkCurrentMs, currentChunkDur)
    }

    const overallCurrentMs = Math.min(totalDurationMs, prefixDurationMs + inChunkCurrentMs)
    const overallProgress = totalDurationMs > 0 ? this.clamp(overallCurrentMs / totalDurationMs, 0, 1) : 0
    this.lastOverallCurrentMs = overallCurrentMs
    this.lastOverallDurationMs = totalDurationMs
    this.syncMediaSessionProgress(overallCurrentMs, totalDurationMs, false)
    callback.onProgress(new TTSPlaybackProgress(
      overallCurrentMs,
      totalDurationMs,
      overallProgress,
      this.apiChunkIndex,
      Math.max(1, this.apiChunks.length),
      this.apiIsPaused,
      this.apiIsLoadingChunk,
      true,
      this.hasEstimatedChunksRemaining(),
      this.getLoadedChunkCount()
    ))
  }

  pause(): void {
    if (this.activeEngine === TTSEngineType.LOCAL || this.apiPlayer === null || this.apiIsPaused) {
      return
    }
    this.pausedByAudioInterrupt = false
    this.apiIsPaused = true
    this.emitApiProgress()
    this.syncMediaSessionProgress(this.lastOverallCurrentMs, this.lastOverallDurationMs, true)
    this.schedulePausedBgRelease()
    this.apiPlayer.pause().catch((error: Error): void => {
      console.warn('TTSService', `AVPlayer pause failed: ${error.message}`)
    })
  }

  resume(): void {
    if (this.activeEngine === TTSEngineType.LOCAL || this.apiPlayer === null || !this.apiIsPaused) {
      return
    }
    this.pausedByAudioInterrupt = false
    this.clearPausedBgReleaseTimer()
    if (this.apiBackgroundPlaybackEnabled) {
      getBackgroundRunGuardService().setAudioPlaybackActive(true)
    }
    this.apiIsPaused = false
    this.emitApiProgress()
    this.syncMediaSessionProgress(this.lastOverallCurrentMs, this.lastOverallDurationMs, true)
    this.apiPlayer.play().catch((error: Error): void => {
      console.warn('TTSService', `AVPlayer resume failed: ${error.message}`)
    })
  }

  togglePause(): void {
    if (this.apiIsPaused) {
      this.resume()
    } else {
      this.pause()
    }
  }

  seekToProgress(ratio: number): void {
    if (this.activeEngine === TTSEngineType.LOCAL || this.apiChunks.length === 0 || this.apiSettings === null) {
      return
    }
    const clamped = this.clamp(ratio, 0, 1)
    const scale = this.getEstimatedDurationScale()
    let totalDurationMs = 0
    for (let i = 0; i < this.apiChunks.length; i++) {
      totalDurationMs += this.getEffectiveChunkDurationMs(i, scale)
    }

    let targetChunkIndex = 0
    let inChunkRatio = clamped
    if (this.apiChunks.length > 1 && totalDurationMs > 0) {
      const targetTotalMs = clamped * totalDurationMs
      let accMs = 0
      targetChunkIndex = this.apiChunks.length - 1
      inChunkRatio = 1
      for (let i = 0; i < this.apiChunks.length; i++) {
        const chunkDur = this.getEffectiveChunkDurationMs(i, scale)
        if (targetTotalMs <= accMs + chunkDur || i === this.apiChunks.length - 1) {
          targetChunkIndex = i
          inChunkRatio = chunkDur > 0 ? this.clamp((targetTotalMs - accMs) / chunkDur, 0, 1) : 0
          break
        }
        accMs += chunkDur
      }
    }

    if (targetChunkIndex === this.apiChunkIndex && this.apiPlayer !== null && !this.apiIsLoadingChunk) {
      if (this.apiChunkDurationMs > 0) {
        const targetMs = Math.round(this.apiChunkDurationMs * inChunkRatio)
        this.apiChunkCurrentMs = targetMs
        this.emitApiProgress()
        try {
          this.apiPlayer.seek(targetMs)
        } catch (error) {
          console.warn('TTSService', `AVPlayer seek failed: ${JSON.stringify(error)}`)
        }
        return
      }
      this.apiPendingSeekRatio = inChunkRatio
      this.emitApiProgress()
      return
    }

    // 跨段跳转：切到目标分段并定位到段内对应位置。
    this.apiPendingSeekRatio = inChunkRatio
    this.apiChunkIndex = targetChunkIndex
    this.apiChunkCurrentMs = 0
    this.apiChunkDurationMs = targetChunkIndex < this.apiChunkActualMs.length ? this.apiChunkActualMs[targetChunkIndex] : 0
    this.apiIsLoadingChunk = true
    this.emitApiProgress()
    void this.playChunkAtIndex(targetChunkIndex, this.activeRequestToken)
  }

  private schedulePrefetch(fromIndex: number, requestToken: number, maxStarts: number = API_PREFETCH_MAX_CONCURRENCY): void {
    if (requestToken !== this.activeRequestToken || this.apiSettings === null || maxStarts <= 0) {
      return
    }
    const total = this.apiChunks.length
    if (total <= 0) {
      return
    }
    const startIndex = Math.max(0, Math.min(total - 1, fromIndex))
    let started = 0
    // 优先预取当前播放段及之后尚未加载的分段，再补齐前面（如用户先跳转到了后段）。
    for (let step = 0; step < total; step++) {
      if (this.apiInFlightChunkCount >= API_PREFETCH_MAX_CONCURRENCY || started >= maxStarts) {
        break
      }
      const index = (startIndex + step) % total
      if (!this.apiChunkLoadedFlags[index] && !this.apiChunkPromises.has(index)) {
        started += 1
        this.ensureChunkAudio(index, requestToken).catch((): void => {
          // 后台预取失败时不立即中断当前段，待真正播放该段时再处理或重试。
          if (requestToken === this.activeRequestToken) {
            this.apiChunkPromises.delete(index)
          }
        })
      }
    }
  }

  private ensureChunkAudio(chunkIndex: number, requestToken: number): Promise<CachedAudioEntry> {
    const existing = this.apiChunkPromises.get(chunkIndex)
    if (existing !== undefined) {
      return existing
    }
    const task = this.loadOrFetchChunkAudio(chunkIndex, requestToken)
    this.apiChunkPromises.set(chunkIndex, task)
    return task
  }

  private async loadOrFetchChunkAudio(chunkIndex: number, requestToken: number): Promise<CachedAudioEntry> {
    const settings = this.apiSettings
    if (requestToken !== this.activeRequestToken || settings === null ||
      chunkIndex < 0 || chunkIndex >= this.apiChunks.length) {
      throw new Error('朗读请求已取消')
    }

    const cacheKey = this.buildChunkCacheKey(chunkIndex, settings)
    if (settings.cacheEnabled) {
      this.apiProtectedCacheKeys.add(cacheKey)
      const cached = this.getCachedAudio(cacheKey)
      if (cached !== null) {
        const cachedDurationMs = this.ensureEntryDurationMs(cached)
        this.markChunkLoaded(chunkIndex, cachedDurationMs, requestToken)
        this.schedulePrefetch(this.apiChunkIndex + 1, requestToken)
        return cached
      }
    }

    const chunkText = this.apiChunks[chunkIndex]
    const previousText = chunkIndex > 0 ? this.apiChunks[chunkIndex - 1] : ''
    const nextText = chunkIndex + 1 < this.apiChunks.length ? this.apiChunks[chunkIndex + 1] : ''

    this.apiInFlightChunkCount += 1
    try {
      let lastError: Error | null = null
      for (let attempt = 0; attempt < 2; attempt++) {
        if (requestToken !== this.activeRequestToken) {
          throw new Error('朗读请求已取消')
        }
        try {
          let audio: ArrayBuffer
          let measuredDurationMs = 0
          let fileExt = '.mp3'
          if (settings.engine === TTSEngineType.MIMO) {
            audio = await this.requestMiMoAudio(chunkText, settings.mimo, requestToken)
            measuredDurationMs = this.parseMp3DurationMs(audio)
          } else if (settings.engine === TTSEngineType.DEEPSEEK) {
            const rawWav = await this.requestDeepSeekAudio(chunkText, settings.deepseek, requestToken)
            const normalized = normalizeWavAudioAndMeasureMs(rawWav)
            audio = normalized.audio
            measuredDurationMs = normalized.durationMs
            fileExt = '.wav'
          } else {
            audio = await this.requestElevenLabsAudio(chunkText, previousText, nextText, settings, requestToken)
            measuredDurationMs = this.parseMp3DurationMs(audio)
          }
          if (settings.cacheEnabled) {
            // 已拉回的有效音频即使此时刚好被停止也写入缓存，避免再次点击重复消耗额度。
            const saved = this.writeAudioToCache(cacheKey, audio, requestToken, measuredDurationMs, fileExt)
            this.pruneAudioCache()
            if (requestToken !== this.activeRequestToken) {
              throw new Error('朗读请求已取消')
            }
            this.markChunkLoaded(chunkIndex, measuredDurationMs, requestToken)
            return saved
          }
          if (requestToken !== this.activeRequestToken) {
            throw new Error('朗读请求已取消')
          }
          const ephemeral = this.writeEphemeralAudio(chunkIndex, audio, requestToken, measuredDurationMs, fileExt)
          this.markChunkLoaded(chunkIndex, measuredDurationMs, requestToken)
          return ephemeral
        } catch (error) {
          if (requestToken !== this.activeRequestToken) {
            throw new Error('朗读请求已取消')
          }
          const errObj = error instanceof Error ? error : new Error(JSON.stringify(error))
          lastError = errObj
          if (attempt === 0 && this.shouldRetryApiChunkError(errObj.message)) {
            await this.delay(API_CHUNK_RETRY_DELAY_MS)
            continue
          }
          throw errObj
        }
      }
      throw lastError ?? new Error('朗读音频合成失败')
    } finally {
      if (requestToken === this.activeRequestToken) {
        this.apiInFlightChunkCount = Math.max(0, this.apiInFlightChunkCount - 1)
        this.schedulePrefetch(this.apiChunkIndex + 1, requestToken)
      }
    }
  }

  private shouldRetryApiChunkError(message: string): boolean {
    if (message.includes('已取消') || message.includes('未通过审核') || message.includes('长度限制') ||
      message.includes('(400)') || message.includes('(401)') || message.includes('(403)') ||
      message.includes('(404)') || message.includes('(422)')) {
      return false
    }
    return true
  }

  private delay(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      setTimeout((): void => resolve(), ms)
    })
  }

  private async playChunkAtIndex(
    chunkIndex: number,
    requestToken: number,
    initialPrefetchCount: number = API_PREFETCH_MAX_CONCURRENCY
  ): Promise<void> {
    if (requestToken !== this.activeRequestToken || this.apiSettings === null) {
      return
    }
    if (chunkIndex >= this.apiChunks.length) {
      await this.releaseApiResources(this.apiPlayer, this.apiAudioFile)
      this.apiPlayer = null
      this.apiAudioFile = null
      if (requestToken === this.activeRequestToken) {
        this.finishCurrentRequest()
      }
      return
    }

    this.apiChunkIndex = chunkIndex
    this.apiChunkCurrentMs = 0
    this.apiChunkDurationMs = chunkIndex < this.apiChunkActualMs.length ? this.apiChunkActualMs[chunkIndex] : 0
    this.apiIsLoadingChunk = true
    this.apiPlaySessionVersion += 1
    const playVersion = this.apiPlaySessionVersion
    this.emitApiProgress()
    const currentTask = this.ensureChunkAudio(chunkIndex, requestToken)
    this.schedulePrefetch(chunkIndex + 1, requestToken, initialPrefetchCount)
    try {
      const audioEntry = await currentTask
      if (requestToken !== this.activeRequestToken || playVersion !== this.apiPlaySessionVersion) {
        return
      }
      await this.playCachedApiAudio(audioEntry, requestToken, playVersion)
    } catch (error) {
      if (requestToken !== this.activeRequestToken || playVersion !== this.apiPlaySessionVersion) {
        return
      }
      const message = error instanceof Error ? error.message : JSON.stringify(error)
      this.failCurrentRequest(message)
    }
  }

  private async requestElevenLabsAudio(
    text: string,
    previousText: string,
    nextText: string,
    settings: TTSSettingsSnapshot,
    requestToken: number
  ): Promise<ArrayBuffer> {
    const request = http.createHttp()
    this.activeApiRequests.add(request)

    const voiceSettings = new ElevenLabsVoiceSettingsPayload(
      settings.elevenLabsStability,
      settings.elevenLabsSimilarityBoost,
      settings.elevenLabsSpeed
    )
    const payload = new ElevenLabsTTSRequestPayload(text, settings.elevenLabsModelId.trim(), voiceSettings)
    if (previousText !== '') {
      payload.previous_text = previousText
    }
    if (nextText !== '') {
      payload.next_text = nextText
    }

    const endpoint = this.buildElevenLabsEndpoint(settings.elevenLabsBaseUrl, settings.elevenLabsVoiceId)
    try {
      const response = await request.request(endpoint, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Accept': 'audio/mpeg',
          'xi-api-key': settings.elevenLabsApiKey.trim()
        },
        extraData: JSON.stringify(payload),
        connectTimeout: 15000,
        readTimeout: 180000,
        expectDataType: http.HttpDataType.ARRAY_BUFFER
      })

      if (response.responseCode < 200 || response.responseCode >= 300) {
        if (requestToken !== this.activeRequestToken) {
          throw new Error('朗读请求已取消')
        }
        const detail = this.decodeResponseBody(response.result)
        if (detail !== '') {
          throw new Error(`ElevenLabs 请求失败 (${response.responseCode}): ${detail}`)
        }
        throw new Error(`ElevenLabs 请求失败 (${response.responseCode})`)
      }
      if (!(response.result instanceof ArrayBuffer) || response.result.byteLength <= 0) {
        throw new Error('ElevenLabs 未返回有效音频')
      }
      return response.result
    } catch (error) {
      if (requestToken !== this.activeRequestToken) {
        throw new Error('朗读请求已取消')
      }
      if (error instanceof Error && error.message.startsWith('ElevenLabs')) {
        throw error
      }
      const err = error as BusinessError
      throw new Error(`ElevenLabs 请求失败: ${err.message ?? JSON.stringify(error)}`)
    } finally {
      this.activeApiRequests.delete(request)
      try {
        request.destroy()
      } catch (_error) {}
    }
  }

  private async requestMiMoAudio(
    text: string,
    settings: MiMoTTSSettings,
    requestToken: number
  ): Promise<ArrayBuffer> {
    const payload = buildMiMoTTSRequest(text, settings)
    const request = http.createHttp()
    this.activeApiRequests.add(request)
    try {
      const response = await request.request(buildMiMoTTSEndpoint(settings.baseUrl), {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'api-key': settings.apiKey.trim()
        },
        extraData: JSON.stringify(payload),
        connectTimeout: 15000,
        readTimeout: 180000,
        expectDataType: http.HttpDataType.STRING
      })
      if (response.responseCode < 200 || response.responseCode >= 300) {
        if (requestToken !== this.activeRequestToken) {
          throw new Error('朗读请求已取消')
        }
        const detail = this.decodeResponseBody(response.result)
        throw new Error(`MiMo TTS 请求失败 (${response.responseCode})${detail === '' ? '' : `: ${detail}`}`)
      }
      if (typeof response.result !== 'string') {
        throw new Error('MiMo TTS 返回的响应格式无效')
      }
      return decodeMiMoTTSAudio(response.result)
    } catch (error) {
      if (requestToken !== this.activeRequestToken) {
        throw new Error('朗读请求已取消')
      }
      if (error instanceof Error && error.message.startsWith('MiMo TTS')) {
        throw error
      }
      const err = error as BusinessError
      throw new Error(`MiMo TTS 请求失败: ${err.message ?? JSON.stringify(error)}`)
    } finally {
      this.activeApiRequests.delete(request)
      try {
        request.destroy()
      } catch (_error) {}
    }
  }

  private async requestDeepSeekAudio(
    text: string,
    settings: DeepSeekTTSSettings,
    requestToken: number
  ): Promise<ArrayBuffer> {
    const payload = buildDeepSeekTTSRequest(text, settings)
    const request = http.createHttp()
    this.activeApiRequests.add(request)
    try {
      const response = await request.request(buildDeepSeekTTSEndpoint(settings.baseUrl), {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Accept': 'audio/wav',
          'Authorization': `Bearer ${settings.apiKey.trim()}`
        },
        extraData: JSON.stringify(payload),
        connectTimeout: 15000,
        readTimeout: 180000,
        expectDataType: http.HttpDataType.ARRAY_BUFFER
      })
      if (response.responseCode < 200 || response.responseCode >= 300) {
        if (requestToken !== this.activeRequestToken) {
          throw new Error('朗读请求已取消')
        }
        const detail = this.decodeResponseBody(response.result)
        throw new Error(`DeepSeek TTS 请求失败 (${response.responseCode})${detail === '' ? '' : `: ${detail}`}`)
      }
      if (!(response.result instanceof ArrayBuffer) || response.result.byteLength <= 0) {
        throw new Error('DeepSeek TTS 未返回有效音频')
      }
      return response.result
    } catch (error) {
      if (requestToken !== this.activeRequestToken) {
        throw new Error('朗读请求已取消')
      }
      if (error instanceof Error && error.message.startsWith('DeepSeek TTS')) {
        throw error
      }
      const err = error as BusinessError
      throw new Error(`DeepSeek TTS 请求失败: ${err.message ?? JSON.stringify(error)}`)
    } finally {
      this.activeApiRequests.delete(request)
      try {
        request.destroy()
      } catch (_error) {}
    }
  }

  private async playCachedApiAudio(
    entry: CachedAudioEntry,
    requestToken: number,
    playVersion: number
  ): Promise<void> {
    if (this.context === null) {
      throw new Error('应用上下文不可用')
    }
    if (requestToken !== this.activeRequestToken || playVersion !== this.apiPlaySessionVersion) {
      return
    }

    let sourceFile: fileIo.File
    try {
      sourceFile = fileIo.openSync(entry.path, fileIo.OpenMode.READ_ONLY)
    } catch (error) {
      // 缓存文件若被系统清理，移除索引并报错。
      this.audioCacheIndex.delete(entry.cacheKey)
      throw new Error((error as BusinessError).message ?? JSON.stringify(error))
    }

    // 复用同一个 AVPlayer 实例切换下一段音频，减少段间创建与释放延迟。
    const existingPlayer = this.apiPlayer
    if (existingPlayer !== null) {
      try {
        await existingPlayer.reset()
        if (requestToken !== this.activeRequestToken ||
          playVersion !== this.apiPlaySessionVersion ||
          existingPlayer !== this.apiPlayer) {
          this.closeFileSafely(sourceFile)
          return
        }
        const previousFile = this.apiAudioFile
        this.apiAudioFile = sourceFile
        this.closeFileSafely(previousFile)
        existingPlayer.fdSrc = {
          fd: sourceFile.fd,
          offset: 0,
          length: entry.sizeBytes
        }
        return
      } catch (_resetError) {
        const stalePlayer = this.apiPlayer
        const staleFile = this.apiAudioFile
        this.apiPlayer = null
        this.apiAudioFile = null
        await this.releaseApiResources(stalePlayer, staleFile)
        if (requestToken !== this.activeRequestToken || playVersion !== this.apiPlaySessionVersion) {
          this.closeFileSafely(sourceFile)
          return
        }
      }
    }

    let createdPlayer: media.AVPlayer
    try {
      createdPlayer = await media.createAVPlayer()
    } catch (error) {
      this.closeFileSafely(sourceFile)
      throw new Error((error as BusinessError).message ?? JSON.stringify(error))
    }
    if (requestToken !== this.activeRequestToken || playVersion !== this.apiPlaySessionVersion) {
      this.closeFileSafely(sourceFile)
      await createdPlayer.release().catch(() => {})
      return
    }

    this.apiAudioFile = sourceFile
    this.apiPlayer = createdPlayer

    createdPlayer.on('error', (error: BusinessError) => {
      if (createdPlayer !== this.apiPlayer || requestToken !== this.activeRequestToken) {
        return
      }
      this.failCurrentRequest(`音频播放失败: ${error.message}`)
    })
    createdPlayer.on('durationUpdate', (duration: number) => {
      if (createdPlayer !== this.apiPlayer || requestToken !== this.activeRequestToken) {
        return
      }
      if (Number.isFinite(duration) && duration > 0) {
        this.apiChunkDurationMs = duration
        this.recordChunkActualDuration(this.apiChunkIndex, duration, requestToken)
        this.emitApiProgress()
      }
    })
    createdPlayer.on('timeUpdate', (time: number) => {
      if (createdPlayer !== this.apiPlayer || requestToken !== this.activeRequestToken) {
        return
      }
      if (Number.isFinite(time) && time >= 0) {
        this.apiChunkCurrentMs = time
        this.emitApiProgress()
      }
    })
    createdPlayer.on('seekDone', (seekDoneTime: number) => {
      if (createdPlayer !== this.apiPlayer || requestToken !== this.activeRequestToken) {
        return
      }
      if (Number.isFinite(seekDoneTime) && seekDoneTime >= 0) {
        this.apiChunkCurrentMs = seekDoneTime
        this.emitApiProgress()
        this.syncMediaSessionProgress(this.lastOverallCurrentMs, this.lastOverallDurationMs, true)
      }
    })
    createdPlayer.on('audioInterrupt', (info: audio.InterruptEvent) => {
      if (createdPlayer !== this.apiPlayer || requestToken !== this.activeRequestToken) {
        return
      }
      if (info.forceType === audio.InterruptForceType.INTERRUPT_FORCE) {
        if (info.hintType === audio.InterruptHint.INTERRUPT_HINT_PAUSE) {
          if (!this.apiIsPaused) {
            this.pausedByAudioInterrupt = true
            this.apiIsPaused = true
            this.emitApiProgress()
            this.syncMediaSessionProgress(this.lastOverallCurrentMs, this.lastOverallDurationMs, true)
            this.schedulePausedBgRelease()
          }
        } else if (info.hintType === audio.InterruptHint.INTERRUPT_HINT_STOP) {
          this.handleExternalStop()
        }
      } else if (info.forceType === audio.InterruptForceType.INTERRUPT_SHARE) {
        if (info.hintType === audio.InterruptHint.INTERRUPT_HINT_RESUME &&
          this.pausedByAudioInterrupt && this.apiIsPaused) {
          this.resume()
        }
      }
    })
    createdPlayer.on('stateChange', (state: media.AVPlayerState, _reason: media.StateChangeReason) => {
      if (createdPlayer !== this.apiPlayer || requestToken !== this.activeRequestToken) {
        return
      }
      if (state === 'initialized') {
        try {
          createdPlayer.audioRendererInfo = {
            usage: audio.StreamUsage.STREAM_USAGE_AUDIOBOOK,
            rendererFlags: 0
          }
        } catch (_infoErr) {}
        createdPlayer.prepare().catch((error: Error): void => {
          if (createdPlayer === this.apiPlayer && requestToken === this.activeRequestToken) {
            this.failCurrentRequest(`音频准备失败: ${error.message}`)
          }
        })
      } else if (state === 'prepared') {
        if (Number.isFinite(createdPlayer.duration) && createdPlayer.duration > 0) {
          this.apiChunkDurationMs = createdPlayer.duration
          this.recordChunkActualDuration(this.apiChunkIndex, createdPlayer.duration, requestToken)
        }
        if (this.apiPendingSeekRatio >= 0 && this.apiChunkDurationMs > 0) {
          const targetMs = Math.round(this.apiChunkDurationMs * this.clamp(this.apiPendingSeekRatio, 0, 1))
          this.apiPendingSeekRatio = -1
          this.apiChunkCurrentMs = targetMs
          try {
            createdPlayer.seek(targetMs)
          } catch (_seekError) {}
        } else {
          this.apiPendingSeekRatio = -1
        }
        if (this.apiIsPaused) {
          this.apiIsLoadingChunk = false
          this.emitApiProgress()
          return
        }
        createdPlayer.play().catch((error: Error): void => {
          if (createdPlayer === this.apiPlayer && requestToken === this.activeRequestToken) {
            this.failCurrentRequest(`音频播放失败: ${error.message}`)
          }
        })
      } else if (state === 'playing') {
        this.isReading = true
        this.apiIsPaused = false
        this.apiIsLoadingChunk = false
        this.clearPausedBgReleaseTimer()
        if (this.apiBackgroundPlaybackEnabled) {
          getBackgroundRunGuardService().setAudioPlaybackActive(true)
        }
        if (!this.apiStartNotified && this.currentCallback !== null) {
          this.apiStartNotified = true
          this.currentCallback.onStart()
        }
        this.emitApiProgress()
        this.syncMediaSessionProgress(this.lastOverallCurrentMs, this.lastOverallDurationMs, true)
        this.schedulePrefetch(this.apiChunkIndex + 1, requestToken)
      } else if (state === 'paused') {
        this.apiIsPaused = true
        this.emitApiProgress()
        this.syncMediaSessionProgress(this.lastOverallCurrentMs, this.lastOverallDurationMs, true)
      } else if (state === 'completed') {
        this.finishApiChunk(createdPlayer, requestToken)
      }
    })

    createdPlayer.fdSrc = {
      fd: sourceFile.fd,
      offset: 0,
      length: entry.sizeBytes
    }
  }

  private finishApiChunk(player: media.AVPlayer, requestToken: number): void {
    if (player !== this.apiPlayer || requestToken !== this.activeRequestToken) {
      return
    }
    const nextIndex = this.apiChunkIndex + 1
    if (nextIndex >= this.apiChunks.length) {
      this.apiPlayer = null
      const audioFile = this.apiAudioFile
      this.apiAudioFile = null
      this.releaseApiResources(player, audioFile).then((): void => {
        if (requestToken === this.activeRequestToken) {
          this.finishCurrentRequest()
        }
      })
      return
    }
    void this.playChunkAtIndex(nextIndex, requestToken)
  }

  private async releaseApiResources(
    player: media.AVPlayer | null,
    audioFile: fileIo.File | null
  ): Promise<void> {
    if (player !== null) {
      try {
        player.off('stateChange')
        player.off('error')
        player.off('durationUpdate')
        player.off('timeUpdate')
        player.off('seekDone')
        player.off('audioInterrupt')
        await player.release()
      } catch (_error) {}
    }
    this.closeFileSafely(audioFile)
  }

  private closeFileSafely(file: fileIo.File | null): void {
    if (file === null) {
      return
    }
    try {
      fileIo.closeSync(file)
    } catch (_error) {}
  }

  private cancelActiveApiRequests(): void {
    this.activeApiRequests.forEach((request: http.HttpRequest): void => {
      try {
        request.destroy()
      } catch (_error) {}
    })
    this.activeApiRequests.clear()
  }

  // 停止本地或 API 播报。
  stop(): void {
    const shouldStopLocalReader = this.localReaderInitialized &&
      this.activeEngine === TTSEngineType.LOCAL &&
      (this.isReading || this.currentCallback !== null)
    this.activeRequestToken += 1
    this.isReading = false
    this.currentCallback = null
    this.currentReadId = ''
    this.apiChunks = []
    this.apiChunkEstimatedMs = []
    this.apiChunkActualMs = []
    this.apiChunkLoadedFlags = []
    this.apiInFlightChunkCount = 0
    this.apiChunkIndex = 0
    this.apiChunkCurrentMs = 0
    this.apiChunkDurationMs = 0
    this.apiIsPaused = false
    this.apiIsLoadingChunk = false
    this.apiPendingSeekRatio = -1
    this.apiPlaySessionVersion += 1
    this.apiSettings = null
    this.apiVoiceSampleHash = ''
    this.apiChunkPromises.clear()
    this.apiProtectedCacheKeys.clear()
    this.cleanupEphemeralAudioFiles()
    this.lastOverallCurrentMs = 0
    this.lastOverallDurationMs = 0
    this.endMediaSessionAndBackgroundGuard()

    if (shouldStopLocalReader) {
      const stopPromise = TextReader.stop().catch((error: Error): void => {
        console.error('TTSService', `Local TextReader stop failed: ${error.message}`)
      })
      this.localStopPromise = stopPromise
      stopPromise.then((): void => {
        if (this.localStopPromise === stopPromise) {
          this.localStopPromise = null
        }
      })
    }
    this.cancelActiveApiRequests()

    const player = this.apiPlayer
    const audioFile = this.apiAudioFile
    this.apiPlayer = null
    this.apiAudioFile = null
    void this.releaseApiResources(player, audioFile)
  }

  getReadingStatus(): boolean {
    return this.isReading
  }

  private async waitForLocalStop(): Promise<void> {
    const pendingStop = this.localStopPromise
    if (pendingStop !== null) {
      await pendingStop
    }
  }

  async destroy(): Promise<void> {
    this.stop()
    await this.waitForLocalStop()
    if (this.localReaderInitialized) {
      try {
        TextReader.off('stateChange')
        TextReader.off('stop')
      } catch (error) {
        console.error('TTSService', `Local TextReader listener release failed: ${JSON.stringify(error)}`)
      }
      await TextReader.release().catch((error: Error): void => {
        console.error('TTSService', `Local TextReader release failed: ${JSON.stringify(error)}`)
      })
    }
    this.localReaderInitialized = false
    this.localReaderBackgroundPlayback = null
    if (this.mediaSession !== null) {
      const session = this.mediaSession
      this.mediaSession = null
      this.mediaSessionActive = false
      try {
        session.off('play')
        session.off('pause')
        session.off('stop')
        session.off('seek')
      } catch (_offErr) {}
      await session.destroy().catch(() => {})
    }
    if (this.mediaCoverPixelMap !== null) {
      const cover = this.mediaCoverPixelMap
      this.mediaCoverPixelMap = null
      await cover.release().catch(() => {})
    }
    this.context = null
  }

  private finishCurrentRequest(): void {
    this.isReading = false
    this.currentReadId = ''
    this.apiChunks = []
    this.apiChunkEstimatedMs = []
    this.apiChunkActualMs = []
    this.apiChunkLoadedFlags = []
    this.apiInFlightChunkCount = 0
    this.apiChunkIndex = 0
    this.apiChunkCurrentMs = 0
    this.apiChunkDurationMs = 0
    this.apiIsPaused = false
    this.apiIsLoadingChunk = false
    this.apiPendingSeekRatio = -1
    this.apiPlaySessionVersion += 1
    this.apiSettings = null
    this.apiVoiceSampleHash = ''
    this.apiChunkPromises.clear()
    this.apiProtectedCacheKeys.clear()
    this.cleanupEphemeralAudioFiles()
    this.lastOverallCurrentMs = 0
    this.lastOverallDurationMs = 0
    this.endMediaSessionAndBackgroundGuard()
    const callback = this.currentCallback
    this.currentCallback = null
    if (callback !== null) {
      callback.onComplete()
    }
  }

  private failCurrentRequest(message: string): void {
    this.isReading = false
    this.activeRequestToken += 1
    const callback = this.currentCallback
    this.currentCallback = null
    this.apiChunks = []
    this.apiChunkEstimatedMs = []
    this.apiChunkActualMs = []
    this.apiChunkLoadedFlags = []
    this.apiInFlightChunkCount = 0
    this.apiChunkIndex = 0
    this.apiChunkCurrentMs = 0
    this.apiChunkDurationMs = 0
    this.apiIsPaused = false
    this.apiIsLoadingChunk = false
    this.apiPendingSeekRatio = -1
    this.apiPlaySessionVersion += 1
    this.apiSettings = null
    this.apiVoiceSampleHash = ''
    this.apiChunkPromises.clear()
    this.apiProtectedCacheKeys.clear()
    this.cleanupEphemeralAudioFiles()
    this.lastOverallCurrentMs = 0
    this.lastOverallDurationMs = 0
    this.endMediaSessionAndBackgroundGuard()

    this.cancelActiveApiRequests()
    const player = this.apiPlayer
    const audioFile = this.apiAudioFile
    this.apiPlayer = null
    this.apiAudioFile = null
    void this.releaseApiResources(player, audioFile)

    if (callback !== null) {
      callback.onError(message)
    }
  }

  private getAudioCacheDir(): string {
    if (this.context === null) {
      return ''
    }
    return `${this.context.cacheDir}/${TTS_CACHE_DIR_NAME}`
  }

  private ensureAudioCacheInitialized(): void {
    const cacheDir = this.getAudioCacheDir()
    if (cacheDir === '') {
      return
    }
    try {
      if (!fileIo.accessSync(cacheDir)) {
        fileIo.mkdirSync(cacheDir, true)
      }
    } catch (_error) {
      try {
        fileIo.mkdirSync(cacheDir, true)
      } catch (_mkdirError) {
        return
      }
    }
    if (this.audioCacheInitialized) {
      return
    }
    this.audioCacheInitialized = true
    this.audioCacheIndex.clear()

    // 清理旧版本遗留的散落临时文件。
    if (this.context !== null) {
      try {
        const rootFiles = fileIo.listFileSync(this.context.cacheDir)
        for (let i = 0; i < rootFiles.length; i++) {
          const name = rootFiles[i]
          if (name.startsWith('xcube_tts_') && name.endsWith('.mp3')) {
            this.deleteFileSafely(`${this.context.cacheDir}/${name}`)
          }
        }
      } catch (_error) {}
    }

    // 扫描并重建临时音频缓存索引，同时清理未写完的 .tmp 文件。
    try {
      const files = fileIo.listFileSync(cacheDir)
      for (let i = 0; i < files.length; i++) {
        const name = files[i]
        const fullPath = `${cacheDir}/${name}`
        if (!name.endsWith('.mp3') && !name.endsWith('.wav')) {
          this.deleteFileSafely(fullPath)
          continue
        }
        try {
          const stat = fileIo.statSync(fullPath)
          if (stat.size <= 0) {
            this.deleteFileSafely(fullPath)
            continue
          }
          const cacheKey = name.substring(0, name.length - 4)
          const mtimeMs = stat.mtime > 1000000000000 ? stat.mtime : stat.mtime * 1000
          this.audioCacheIndex.set(cacheKey, new CachedAudioEntry(cacheKey, fullPath, stat.size, mtimeMs))
        } catch (_statError) {
          this.deleteFileSafely(fullPath)
        }
      }
      this.pruneAudioCache()
    } catch (_error) {}
  }

  private buildChunkCacheKey(chunkIndex: number, settings: TTSSettingsSnapshot): string {
    const chunkText = this.apiChunks[chunkIndex]
    let signature = ''
    if (settings.engine === TTSEngineType.MIMO) {
      signature = [
        'mimo',
        'v1',
        buildMiMoTTSEndpoint(settings.mimo.baseUrl),
        settings.mimo.model,
        settings.mimo.voice.trim(),
        settings.mimo.voiceDescription.trim(),
        this.apiVoiceSampleHash,
        chunkText
      ].join('|')
    } else if (settings.engine === TTSEngineType.DEEPSEEK) {
      signature = [
        'deepseek',
        'v1',
        buildDeepSeekTTSEndpoint(settings.deepseek.baseUrl),
        normalizeDeepSeekTTSVoice(settings.deepseek.voiceId),
        settings.deepseek.filterMarkdown ? '1' : '0',
        chunkText
      ].join('|')
    } else {
      signature = [
        'elevenlabs',
        'v1',
        this.buildElevenLabsEndpoint(settings.elevenLabsBaseUrl, settings.elevenLabsVoiceId),
        settings.elevenLabsModelId.trim(),
        settings.elevenLabsStability.toFixed(3),
        settings.elevenLabsSimilarityBoost.toFixed(3),
        settings.elevenLabsSpeed.toFixed(3),
        chunkText
      ].join('|')
    }
    return `tts_${this.hashText64Hex(signature)}`
  }

  private hashText64Hex(input: string): string {
    let h1 = 0x811c9dc5
    let h2 = 0x9e3779b9
    for (let i = 0; i < input.length; i++) {
      const code = input.charCodeAt(i)
      h1 = Math.imul(h1 ^ code, 0x01000193) >>> 0
      h2 = Math.imul(h2 ^ (code + i), 0x85ebca6b) >>> 0
    }
    return `${h1.toString(16).padStart(8, '0')}${h2.toString(16).padStart(8, '0')}_${input.length.toString(16)}`
  }

  private getCachedAudio(cacheKey: string): CachedAudioEntry | null {
    const entry = this.audioCacheIndex.get(cacheKey)
    if (entry === undefined) {
      return null
    }
    const now = Date.now()
    if (now - entry.lastAccessMs > this.cacheMaxAgeMs) {
      this.audioCacheIndex.delete(cacheKey)
      this.deleteFileSafely(entry.path)
      return null
    }
    try {
      if (!fileIo.accessSync(entry.path)) {
        this.audioCacheIndex.delete(cacheKey)
        return null
      }
      const stat = fileIo.statSync(entry.path)
      if (stat.size <= 0) {
        this.audioCacheIndex.delete(cacheKey)
        this.deleteFileSafely(entry.path)
        return null
      }
      entry.sizeBytes = stat.size
      entry.lastAccessMs = now
      return entry
    } catch (_error) {
      this.audioCacheIndex.delete(cacheKey)
      return null
    }
  }

  private ensureEntryDurationMs(entry: CachedAudioEntry): number {
    if (entry.durationMs > 0) {
      return entry.durationMs
    }
    if (entry.sizeBytes <= 0 || entry.sizeBytes > 24 * 1024 * 1024) {
      return 0
    }
    let file: fileIo.File | null = null
    try {
      file = fileIo.openSync(entry.path, fileIo.OpenMode.READ_ONLY)
      const buffer = new ArrayBuffer(entry.sizeBytes)
      const readLen = fileIo.readSync(file.fd, buffer)
      if (readLen > 0) {
        const sliced = readLen === entry.sizeBytes ? buffer : buffer.slice(0, readLen)
        const parsed = entry.path.endsWith('.wav') ? parseWavDurationMs(sliced) : this.parseMp3DurationMs(sliced)
        if (parsed > 0) {
          entry.durationMs = parsed
          return parsed
        }
      }
    } catch (_error) {
    } finally {
      this.closeFileSafely(file)
    }
    return 0
  }

  // 解析 MP3 帧头累加真实音频时长（兼容 CBR / VBR 与 MPEG 1/2/2.5），无需创建原生播放器即可秒得准确时长。
  private parseMp3DurationMs(buffer: ArrayBuffer): number {
    const bytes = new Uint8Array(buffer)
    const length = bytes.length
    if (length < 16) {
      return 0
    }

    let pos = 0
    if (bytes[0] === 0x49 && bytes[1] === 0x44 && bytes[2] === 0x33 && length >= 10) {
      const id3Size = ((bytes[6] & 0x7F) << 21) | ((bytes[7] & 0x7F) << 14) |
        ((bytes[8] & 0x7F) << 7) | (bytes[9] & 0x7F)
      const footerSize = (bytes[5] & 0x10) !== 0 ? 10 : 0
      pos = 10 + id3Size + footerSize
      if (pos >= length) {
        return 0
      }
    }

    const sampleRatesMpeg1: number[] = [44100, 48000, 32000]
    const sampleRatesMpeg2: number[] = [22050, 24000, 16000]
    const sampleRatesMpeg25: number[] = [11025, 12000, 8000]
    const bitratesMpeg1L3: number[] = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]
    const bitratesMpeg1L2: number[] = [0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384]
    const bitratesMpeg1L1: number[] = [0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448]
    const bitratesMpeg2L23: number[] = [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160]
    const bitratesMpeg2L1: number[] = [0, 32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256]

    let totalMs = 0
    let frameCount = 0

    while (pos + 4 <= length) {
      if (bytes[pos] !== 0xFF || (bytes[pos + 1] & 0xE0) !== 0xE0) {
        pos += 1
        continue
      }
      const versionBits = (bytes[pos + 1] >> 3) & 0x03
      const layerBits = (bytes[pos + 1] >> 1) & 0x03
      const bitrateIndex = (bytes[pos + 2] >> 4) & 0x0F
      const sampleRateIndex = (bytes[pos + 2] >> 2) & 0x03
      const padding = (bytes[pos + 2] >> 1) & 0x01

      if (versionBits === 1 || layerBits === 0 || bitrateIndex === 0 || bitrateIndex === 15 || sampleRateIndex === 3) {
        pos += 1
        continue
      }

      let sampleRate = 0
      if (versionBits === 3) {
        sampleRate = sampleRatesMpeg1[sampleRateIndex]
      } else if (versionBits === 2) {
        sampleRate = sampleRatesMpeg2[sampleRateIndex]
      } else {
        sampleRate = sampleRatesMpeg25[sampleRateIndex]
      }

      let bitrateKbps = 0
      if (versionBits === 3) {
        if (layerBits === 1) {
          bitrateKbps = bitratesMpeg1L3[bitrateIndex]
        } else if (layerBits === 2) {
          bitrateKbps = bitratesMpeg1L2[bitrateIndex]
        } else {
          bitrateKbps = bitratesMpeg1L1[bitrateIndex]
        }
      } else {
        bitrateKbps = layerBits === 3 ? bitratesMpeg2L1[bitrateIndex] : bitratesMpeg2L23[bitrateIndex]
      }

      if (sampleRate <= 0 || bitrateKbps <= 0) {
        pos += 1
        continue
      }

      const samplesPerFrame = layerBits === 3 ? 384 : (layerBits === 2 ? 1152 : (versionBits === 3 ? 1152 : 576))
      const bitrateBps = bitrateKbps * 1000
      const frameLength = layerBits === 3
        ? Math.floor((12 * bitrateBps / sampleRate + padding) * 4)
        : Math.floor(((samplesPerFrame / 8) * bitrateBps) / sampleRate) + padding

      if (frameLength < 4 || pos + frameLength > length) {
        if (frameCount > 0) {
          break
        }
        pos += 1
        continue
      }

      totalMs += (samplesPerFrame * 1000) / sampleRate
      frameCount += 1
      pos += frameLength
    }

    return frameCount >= 2 && totalMs > 0 ? Math.round(totalMs) : 0
  }

  private writeAudioToCache(
    cacheKey: string,
    audio: ArrayBuffer,
    requestToken: number,
    durationMs: number = 0,
    fileExt: string = '.mp3'
  ): CachedAudioEntry {
    const cacheDir = this.getAudioCacheDir()
    if (cacheDir === '') {
      throw new Error('应用上下文不可用')
    }
    try {
      if (!fileIo.accessSync(cacheDir)) {
        fileIo.mkdirSync(cacheDir, true)
      }
    } catch (_error) {
      fileIo.mkdirSync(cacheDir, true)
    }

    const finalPath = `${cacheDir}/${cacheKey}${fileExt}`
    const tmpPath = `${cacheDir}/${cacheKey}.tmp_${requestToken}_${Date.now()}`
    const outputFile = fileIo.openSync(
      tmpPath,
      fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC
    )
    try {
      fileIo.writeSync(outputFile.fd, audio)
    } catch (error) {
      this.closeFileSafely(outputFile)
      this.deleteFileSafely(tmpPath)
      throw new Error((error as BusinessError).message ?? JSON.stringify(error))
    }
    this.closeFileSafely(outputFile)

    try {
      fileIo.renameSync(tmpPath, finalPath)
    } catch (error) {
      this.deleteFileSafely(tmpPath)
      throw new Error((error as BusinessError).message ?? JSON.stringify(error))
    }

    const entry = new CachedAudioEntry(cacheKey, finalPath, audio.byteLength, Date.now(), false, durationMs)
    this.audioCacheIndex.set(cacheKey, entry)
    return entry
  }

  private writeEphemeralAudio(
    chunkIndex: number,
    audio: ArrayBuffer,
    requestToken: number,
    durationMs: number = 0,
    fileExt: string = '.mp3'
  ): CachedAudioEntry {
    const cacheDir = this.getAudioCacheDir()
    if (cacheDir === '') {
      throw new Error('应用上下文不可用')
    }
    try {
      if (!fileIo.accessSync(cacheDir)) {
        fileIo.mkdirSync(cacheDir, true)
      }
    } catch (_error) {
      fileIo.mkdirSync(cacheDir, true)
    }

    const tempPath = `${cacheDir}/ephemeral_${requestToken}_${chunkIndex}_${Date.now()}${fileExt}.tmp`
    const outputFile = fileIo.openSync(
      tempPath,
      fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC
    )
    try {
      fileIo.writeSync(outputFile.fd, audio)
    } catch (error) {
      this.closeFileSafely(outputFile)
      this.deleteFileSafely(tempPath)
      throw new Error((error as BusinessError).message ?? JSON.stringify(error))
    }
    this.closeFileSafely(outputFile)
    this.apiEphemeralPaths.add(tempPath)
    return new CachedAudioEntry('', tempPath, audio.byteLength, Date.now(), true, durationMs)
  }

  private cleanupEphemeralAudioFiles(): void {
    this.apiEphemeralPaths.forEach((path: string): void => {
      this.deleteFileSafely(path)
    })
    this.apiEphemeralPaths.clear()
  }

  private pruneAudioCache(): void {
    const now = Date.now()
    let totalBytes = 0
    const candidates: CachedAudioEntry[] = []

    this.audioCacheIndex.forEach((entry: CachedAudioEntry, key: string): void => {
      if (!this.apiProtectedCacheKeys.has(key) && now - entry.lastAccessMs > this.cacheMaxAgeMs) {
        this.audioCacheIndex.delete(key)
        this.deleteFileSafely(entry.path)
        return
      }
      totalBytes += entry.sizeBytes
      if (!this.apiProtectedCacheKeys.has(key)) {
        candidates.push(entry)
      }
    })

    if (totalBytes <= this.cacheMaxBytes) {
      return
    }
    candidates.sort((a: CachedAudioEntry, b: CachedAudioEntry): number => a.lastAccessMs - b.lastAccessMs)
    for (let i = 0; i < candidates.length && totalBytes > this.cacheMaxBytes; i++) {
      const victim = candidates[i]
      this.audioCacheIndex.delete(victim.cacheKey)
      this.deleteFileSafely(victim.path)
      totalBytes -= victim.sizeBytes
    }
  }

  getAudioCacheStats(context?: common.Context): TTSCacheStats {
    if (context !== undefined && this.context === null) {
      this.context = context
    }
    this.ensureAudioCacheInitialized()
    this.pruneAudioCache()
    let fileCount = 0
    let totalBytes = 0
    this.audioCacheIndex.forEach((entry: CachedAudioEntry, key: string): void => {
      try {
        if (!fileIo.accessSync(entry.path)) {
          this.audioCacheIndex.delete(key)
          return
        }
        fileCount += 1
        totalBytes += entry.sizeBytes
      } catch (_error) {
        this.audioCacheIndex.delete(key)
      }
    })
    return new TTSCacheStats(fileCount, totalBytes)
  }

  applyCacheLimits(maxSizeMb: number, retentionHours: number, context?: common.Context): TTSCacheStats {
    if (context !== undefined && this.context === null) {
      this.context = context
    }
    const clampedMb = Math.round(this.clamp(maxSizeMb, 10, 1024))
    const clampedHours = Math.round(this.clamp(retentionHours, 1, 720))
    this.cacheMaxBytes = clampedMb * BYTES_PER_MB
    this.cacheMaxAgeMs = clampedHours * MS_PER_HOUR
    return this.getAudioCacheStats(context)
  }

  clearAudioCache(context?: common.Context): TTSCacheStats {
    if (context !== undefined && this.context === null) {
      this.context = context
    }
    this.ensureAudioCacheInitialized()
    this.audioCacheIndex.forEach((entry: CachedAudioEntry, key: string): void => {
      if (this.apiProtectedCacheKeys.has(key)) {
        return
      }
      this.audioCacheIndex.delete(key)
      this.deleteFileSafely(entry.path)
    })
    return this.getAudioCacheStats(context)
  }

  private buildElevenLabsEndpoint(baseUrl: string, voiceId: string): string {
    const root = this.buildElevenLabsApiRoot(baseUrl)
    return `${root}/v1/text-to-speech/${encodeURIComponent(voiceId.trim())}?output_format=mp3_44100_128`
  }

  private buildElevenLabsApiRoot(baseUrl: string): string {
    let root = baseUrl.trim()
    if (root === '') {
      root = DEFAULT_ELEVENLABS_BASE_URL
    }
    while (root.endsWith('/')) {
      root = root.substring(0, root.length - 1)
    }
    if (root.endsWith('/v1') || root.endsWith('/v2')) {
      root = root.substring(0, root.length - 3)
    }
    return root
  }

  private decodeResponseBody(result: string | Object | ArrayBuffer): string {
    if (typeof result === 'string') {
      return result.length > 500 ? result.substring(0, 500) : result
    }
    if (result instanceof ArrayBuffer) {
      try {
        const text = new util.TextDecoder('utf-8').decodeToString(new Uint8Array(result))
        return text.length > 500 ? text.substring(0, 500) : text
      } catch (_error) {
        return ''
      }
    }
    return ''
  }

  private splitTextProgressive(text: string, firstMaxLength: number, nextMaxLength: number): string[] {
    const chunks: string[] = []
    let remaining = text.trim()
    while (remaining.length > 0) {
      const maxLength = chunks.length === 0 ? firstMaxLength : nextMaxLength
      if (remaining.length <= maxLength) {
        chunks.push(remaining)
        break
      }
      const candidate = remaining.substring(0, maxLength)
      const minBreakIndex = Math.floor(maxLength * 0.45)
      const separatorTiers: string[][] = [
        ['\n\n'],
        ['\n'],
        ['。', '！', '？', '. ', '! ', '? '],
        ['；', '; '],
        ['，', ', '],
        [' ']
      ]
      let breakIndex = -1
      let separatorLength = 0

      for (let tier = 0; tier < separatorTiers.length && breakIndex < 0; tier++) {
        const separators = separatorTiers[tier]
        for (let i = 0; i < separators.length; i++) {
          const separator = separators[i]
          const index = candidate.lastIndexOf(separator)
          if (index >= minBreakIndex && index > breakIndex) {
            breakIndex = index
            separatorLength = separator.length
          }
        }
      }
      if (breakIndex < 0) {
        breakIndex = maxLength
        separatorLength = 0
      }

      const endIndex = breakIndex + separatorLength
      const chunk = remaining.substring(0, endIndex).trim()
      if (chunk !== '') {
        chunks.push(chunk)
      }
      remaining = remaining.substring(endIndex).trim()
    }
    return chunks
  }

  private deleteFileSafely(path: string): void {
    if (path === '') {
      return
    }
    try {
      if (fileIo.accessSync(path)) {
        fileIo.unlinkSync(path)
      }
    } catch (_error) {}
  }

  private clamp(value: number, min: number, max: number): number {
    return Math.min(max, Math.max(min, value))
  }

  // 文本预处理：保留自然标点，移除不适合播报的 Markdown 和代码。
  private preprocessTextForTTS(markdown: string): string {
    if (markdown === '') {
      return ''
    }

    let text = markdown
    text = text.replace(/```[\s\S]*?```/g, '')
    text = text.replace(/`[^`]*`/g, '')
    text = text.replace(/<\/?(?:details|summary)(?:\s+[^<>]*)?>/gi, '')
    text = text.replace(
      /^[ \t]*(?:>[ \t]*)*\[!(?:IMPORTANT|NOTE|FIRST|SECOND|THIRD|NOTDO|SUMMARY|TIP|WARNING|CAUTION)\][+-]?[ \t]*/gim,
      ''
    )
    text = text.replace(
      /(^|\s)(?:>[ \t]*)*\[!(?:IMPORTANT|NOTE|FIRST|SECOND|THIRD|NOTDO|SUMMARY|TIP|WARNING|CAUTION)\][+-]?[ \t]*/gi,
      '$1'
    )
    text = text.replace(/\*\*\*([^*]+)\*\*\*/g, '$1')
    text = text.replace(/\*\*([^*]+)\*\*/g, '$1')
    text = text.replace(/\*([^*]+)\*/g, '$1')
    text = text.replace(/___([^_]+)___/g, '$1')
    text = text.replace(/__([^_]+)__/g, '$1')
    text = text.replace(/_([^_]+)_/g, '$1')
    text = text.replace(/~~([^~]+)~~/g, '$1')
    text = text.replace(/^#{1,6}\s+/gm, '')
    text = text.replace(/^[ \t]*(?:>[ \t]?)+/gm, '')
    text = text.replace(/!\[[^\]]*\]\([^)]+\)/g, '')
    text = text.replace(/\[([^\]]+)\]\([^)]+\)/g, '$1')
    text = text.replace(/^[-*+]\s+/gm, '')
    text = text.replace(/^\d+\.\s+/gm, '')
    text = text.replace(/^[-*_]{3,}\s*$/gm, '')
    text = text.replace(/\$\$[\s\S]*?\$\$/g, '公式')
    text = text.replace(/\$[^$]*\$/g, '公式')
    text = text.replace(/\n{3,}/g, '\n\n')
    return text.trim()
  }
}

let sharedTTSService: TTSService | null = null

export function getTTSService(): TTSService {
  if (sharedTTSService === null) {
    sharedTTSService = new TTSService()
  }
  return sharedTTSService
}
