export const DEFAULT_DEEPSEEK_TTS_BASE_URL: string = 'https://api.deepseek.com'
export const DEFAULT_DEEPSEEK_TTS_VOICE: string = 'stella'
export const DEEPSEEK_TTS_VOICES: string[] = ['stella', 'tide']

export class DeepSeekTTSSettings {
  useConfiguredProvider: boolean = true
  baseUrl: string = DEFAULT_DEEPSEEK_TTS_BASE_URL
  apiKey: string = ''
  voiceId: string = DEFAULT_DEEPSEEK_TTS_VOICE
  filterMarkdown: boolean = true
}

export interface DeepSeekTTSRequest {
  text: string
  voice_id: string
  format: string
  filter_markdown: boolean
}

export class NormalizedWavAudio {
  audio: ArrayBuffer
  durationMs: number

  constructor(audio: ArrayBuffer, durationMs: number) {
    this.audio = audio
    this.durationMs = durationMs
  }
}

export function normalizeDeepSeekTTSVoice(voice: string): string {
  return voice.trim().toLowerCase() === 'tide' ? 'tide' : DEFAULT_DEEPSEEK_TTS_VOICE
}

export function buildDeepSeekTTSEndpoint(baseUrl: string): string {
  let root = baseUrl.trim()
  if (root === '') {
    root = DEFAULT_DEEPSEEK_TTS_BASE_URL
  }
  while (root.endsWith('/')) {
    root = root.substring(0, root.length - 1)
  }
  if (root.endsWith('/tools/tts')) {
    return root
  }
  return root.endsWith('/v1') ? `${root}/tools/tts` : `${root}/v1/tools/tts`
}

export function buildDeepSeekTTSRequest(text: string, settings: DeepSeekTTSSettings): DeepSeekTTSRequest {
  return {
    text: text,
    voice_id: normalizeDeepSeekTTSVoice(settings.voiceId),
    format: 'wav',
    filter_markdown: settings.filterMarkdown
  }
}

function isWavHeader(bytes: Uint8Array): boolean {
  return bytes.length >= 44 &&
    bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
    bytes[8] === 0x57 && bytes[9] === 0x41 && bytes[10] === 0x56 && bytes[11] === 0x45
}

// 解析 WAV 时长，并在流式返回的 WAV 头缺少真实大小（0 或 0xFFFFFFFF）时修补头部尺寸，保证 AVPlayer 稳定播放与定位。
export function normalizeWavAudioAndMeasureMs(buffer: ArrayBuffer): NormalizedWavAudio {
  const bytes = new Uint8Array(buffer)
  if (!isWavHeader(bytes)) {
    return new NormalizedWavAudio(buffer, 0)
  }

  const view = new DataView(buffer)
  let offset = 12
  let byteRate = 0
  let dataHeaderOffset = -1
  let declaredDataSize = 0

  while (offset + 8 <= bytes.length) {
    const id0 = bytes[offset]
    const id1 = bytes[offset + 1]
    const id2 = bytes[offset + 2]
    const id3 = bytes[offset + 3]
    const chunkSize = view.getUint32(offset + 4, true)

    // 'fmt '
    if (id0 === 0x66 && id1 === 0x6D && id2 === 0x74 && id3 === 0x20 && offset + 24 <= bytes.length) {
      const channels = view.getUint16(offset + 10, true)
      const sampleRate = view.getUint32(offset + 12, true)
      const headerByteRate = view.getUint32(offset + 16, true)
      const bitsPerSample = view.getUint16(offset + 22, true)
      byteRate = headerByteRate > 0 ? headerByteRate : Math.floor((sampleRate * channels * bitsPerSample) / 8)
    }

    // 'data'
    if (id0 === 0x64 && id1 === 0x61 && id2 === 0x74 && id3 === 0x61) {
      dataHeaderOffset = offset
      declaredDataSize = chunkSize
      break
    }

    if (chunkSize >= 0x7FFFFFF0 || offset + 8 + chunkSize > bytes.length) {
      break
    }
    offset += 8 + chunkSize + (chunkSize % 2)
  }

  if (dataHeaderOffset < 0) {
    return new NormalizedWavAudio(buffer, 0)
  }

  const maxDataSize = Math.max(0, bytes.length - (dataHeaderOffset + 8))
  const riffSize = view.getUint32(4, true)
  const expectedRiffSize = Math.max(0, bytes.length - 8)
  const needsDataPatch = declaredDataSize === 0 || declaredDataSize >= 0x7FFFFFF0 || declaredDataSize > maxDataSize
  const needsRiffPatch = riffSize === 0 || riffSize >= 0x7FFFFFF0 || riffSize > expectedRiffSize
  const actualDataSize = needsDataPatch ? maxDataSize : declaredDataSize
  const durationMs = byteRate > 0 && actualDataSize > 0 ? Math.round((actualDataSize * 1000) / byteRate) : 0

  if (!needsDataPatch && !needsRiffPatch) {
    return new NormalizedWavAudio(buffer, durationMs)
  }

  const patched = buffer.slice(0)
  const patchedView = new DataView(patched)
  if (needsRiffPatch) {
    patchedView.setUint32(4, expectedRiffSize, true)
  }
  if (needsDataPatch) {
    patchedView.setUint32(dataHeaderOffset + 4, maxDataSize, true)
  }
  return new NormalizedWavAudio(patched, durationMs)
}

export function parseWavDurationMs(buffer: ArrayBuffer): number {
  return normalizeWavAudioAndMeasureMs(buffer).durationMs
}
