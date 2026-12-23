import { http } from '@kit.NetworkKit'
import { getPreferencesService, PreferenceKeys } from './PreferencesService'
import { isChineseAppLanguage } from '../utils/LocalizedTextUtils'

export interface DailySayingItem {
  content: string
  attribution: string
  author: string
  source: string
  dateKey: string
  langKey: string
}

interface RawSayingItemPayload {
  content?: string
  author?: string
  source?: string
}

interface RawSayingEnvelopePayload {
  content?: string
  author?: string
  source?: string
  item?: RawSayingItemPayload
}

interface CachedDailySayingPayload {
  content: string
  attribution: string
  author: string
  source: string
  dateKey: string
  langKey: string
}

const SAYING_API_BASE_URL: string = 'https://uapis.cn/api/v1/saying/random'
const SAYING_REQUEST_TIMEOUT_MS: number = 8000

function getLocalDateKey(): string {
  const now = new Date()
  const year = now.getFullYear().toString()
  const month = (now.getMonth() + 1).toString().padStart(2, '0')
  const day = now.getDate().toString().padStart(2, '0')
  return `${year}-${month}-${day}`
}

function getCurrentLangKey(): string {
  return isChineseAppLanguage() ? 'zh' : 'en'
}

function formatAttribution(author: string, source: string, isChinese: boolean): string {
  const cleanAuthor = author.trim()
  const cleanSource = source.trim()
  if (cleanAuthor !== '' && cleanSource !== '' && cleanAuthor !== cleanSource) {
    if (isChinese) {
      const wrappedSource = cleanSource.startsWith('《') && cleanSource.endsWith('》')
        ? cleanSource
        : `《${cleanSource}》`
      return `${cleanAuthor} · ${wrappedSource}`
    }
    return `${cleanAuthor} · ${cleanSource}`
  }
  if (cleanAuthor !== '') {
    return cleanAuthor
  }
  if (cleanSource !== '') {
    if (isChinese) {
      return cleanSource.startsWith('《') && cleanSource.endsWith('》')
        ? cleanSource
        : `《${cleanSource}》`
    }
    return cleanSource
  }
  return ''
}

function parseSayingResponse(rawBody: string, dateKey: string, langKey: string): DailySayingItem | null {
  try {
    const parsed = JSON.parse(rawBody) as RawSayingEnvelopePayload
    const item: RawSayingItemPayload = parsed.item !== undefined && parsed.item !== null ? parsed.item : parsed
    const content = typeof item.content === 'string' ? item.content.trim() : ''
    if (content === '') {
      return null
    }
    const author = typeof item.author === 'string' ? item.author.trim() : ''
    const source = typeof item.source === 'string' ? item.source.trim() : ''
    return {
      content: content,
      attribution: formatAttribution(author, source, langKey === 'zh'),
      author: author,
      source: source,
      dateKey: dateKey,
      langKey: langKey
    }
  } catch (error) {
    console.warn('DailySayingService', `Failed to parse saying response: ${String(error)}`)
    return null
  }
}

export class DailySayingService {
  private static instance: DailySayingService | null = null
  private memoryCache: DailySayingItem | null = null
  private inflightPromise: Promise<DailySayingItem | null> | null = null

  private constructor() {
  }

  static getInstance(): DailySayingService {
    if (DailySayingService.instance === null) {
      DailySayingService.instance = new DailySayingService()
    }
    return DailySayingService.instance
  }

  getCachedDailySayingSync(): DailySayingItem | null {
    const todayKey = getLocalDateKey()
    const langKey = getCurrentLangKey()
    if (this.memoryCache !== null &&
      this.memoryCache.dateKey === todayKey &&
      this.memoryCache.langKey === langKey &&
      this.memoryCache.content !== '') {
      return this.memoryCache
    }
    return null
  }

  async getDailySaying(forceRandom: boolean = false): Promise<DailySayingItem | null> {
    const todayKey = getLocalDateKey()
    const langKey = getCurrentLangKey()

    if (!forceRandom) {
      const cachedSync = this.getCachedDailySayingSync()
      if (cachedSync !== null) {
        return cachedSync
      }

      const persisted = await this.readPersistedCache(todayKey, langKey)
      if (persisted !== null) {
        this.memoryCache = persisted
        return persisted
      }

      if (this.inflightPromise !== null) {
        return this.inflightPromise
      }
    }

    const requestPromise = this.fetchSayingFromApi(todayKey, langKey, forceRandom)
    if (!forceRandom) {
      this.inflightPromise = requestPromise
    }
    try {
      const result = await requestPromise
      if (result !== null) {
        this.memoryCache = result
        await this.writePersistedCache(result)
      }
      return result
    } finally {
      if (!forceRandom && this.inflightPromise === requestPromise) {
        this.inflightPromise = null
      }
    }
  }

  private async readPersistedCache(todayKey: string, langKey: string): Promise<DailySayingItem | null> {
    try {
      const raw = await getPreferencesService().getString(PreferenceKeys.DAILY_SAYING_CACHE_JSON, '')
      if (raw.trim() === '') {
        return null
      }
      const parsed = JSON.parse(raw) as CachedDailySayingPayload
      if (parsed.dateKey === todayKey && parsed.langKey === langKey &&
        typeof parsed.content === 'string' && parsed.content.trim() !== '') {
        return {
          content: parsed.content.trim(),
          attribution: typeof parsed.attribution === 'string' ? parsed.attribution : '',
          author: typeof parsed.author === 'string' ? parsed.author : '',
          source: typeof parsed.source === 'string' ? parsed.source : '',
          dateKey: parsed.dateKey,
          langKey: parsed.langKey
        }
      }
    } catch (_error) {
    }
    return null
  }

  private async writePersistedCache(item: DailySayingItem): Promise<void> {
    try {
      const payload: CachedDailySayingPayload = {
        content: item.content,
        attribution: item.attribution,
        author: item.author,
        source: item.source,
        dateKey: item.dateKey,
        langKey: item.langKey
      }
      await getPreferencesService().setString(PreferenceKeys.DAILY_SAYING_CACHE_JSON, JSON.stringify(payload))
    } catch (_error) {
    }
  }

  private buildCandidateUrls(langKey: string, forceRandom: boolean): string[] {
    const modeParam = forceRandom ? 'random' : 'daily'
    if (langKey === 'zh') {
      const zhCategory = encodeURIComponent('文学,诗词,哲学,影视')
      const zhSource = encodeURIComponent('综合句子语料库')
      return [
        `${SAYING_API_BASE_URL}?mode=${modeParam}&category=${zhCategory}`,
        `${SAYING_API_BASE_URL}?mode=${modeParam}&source=${zhSource}`,
        `${SAYING_API_BASE_URL}?mode=${modeParam}`
      ]
    }
    return [
      `${SAYING_API_BASE_URL}?mode=${modeParam}&source=Quotable`,
      `${SAYING_API_BASE_URL}?mode=${modeParam}`
    ]
  }

  private async fetchSayingFromApi(
    todayKey: string,
    langKey: string,
    forceRandom: boolean
  ): Promise<DailySayingItem | null> {
    const urls = this.buildCandidateUrls(langKey, forceRandom)
    for (let i = 0; i < urls.length; i++) {
      const item = await this.performSingleGet(urls[i], todayKey, langKey)
      if (item !== null) {
        return item
      }
    }
    return null
  }

  private async performSingleGet(url: string, todayKey: string, langKey: string): Promise<DailySayingItem | null> {
    const httpRequest = http.createHttp()
    try {
      const response = await httpRequest.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: SAYING_REQUEST_TIMEOUT_MS,
        readTimeout: SAYING_REQUEST_TIMEOUT_MS,
        expectDataType: http.HttpDataType.STRING,
        header: {
          'Accept': 'application/json'
        }
      })
      if (response.responseCode < 200 || response.responseCode >= 300) {
        console.warn('DailySayingService', `HTTP ${response.responseCode} for ${url}`)
        return null
      }
      const rawBody = typeof response.result === 'string' ? response.result : String(response.result ?? '')
      return parseSayingResponse(rawBody, todayKey, langKey)
    } catch (error) {
      console.warn('DailySayingService', `Request failed for ${url}: ${String(error)}`)
      return null
    } finally {
      try {
        httpRequest.destroy()
      } catch (_error) {
      }
    }
  }
}

export function getDailySayingService(): DailySayingService {
  return DailySayingService.getInstance()
}
