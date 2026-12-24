import { ThemeColorConfig } from '../models/ThemeColors'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'

export type ChatBackgroundThemeKey = 'stars' | 'horizon' | 'garden' | 'water' | 'words' | 'window'

export type ChatBackgroundDesignKey =
  | 'cut-stars'
  | 'star-mobile'
  | 'first-light'
  | 'still-lake'
  | 'tall-stems'
  | 'olive-branch'
  | 'raked-sand'
  | 'lily-pond'
  | 'open-quote'
  | 'punctuation'
  | 'morning-window'
  | 'archways'

export interface ChatBackgroundPalette {
  bg: string
  hi: string
  t1: string
  t2: string
  t3: string
  t4: string
  lit: string
  accent: string
  ink: string
  card: string
  mine: string
  mineInk: string
}

export interface ChatBackgroundQuietBox {
  x: number
  y: number
  w: number
  h: number
}

export interface ChatBackgroundQuote {
  text: string
  by: string
}

export interface ChatBackgroundPreset {
  design: ChatBackgroundDesignKey
  theme: ChatBackgroundThemeKey
  nameZh: string
  nameEn: string
  quote: ChatBackgroundQuote
  portraitQuiet: ChatBackgroundQuietBox
  landscapeQuiet: ChatBackgroundQuietBox
}

export interface ChatBackgroundThemeGroup {
  theme: ChatBackgroundThemeKey
  titleZh: string
  titleEn: string
  subtitleZh: string
  subtitleEn: string
  light: ChatBackgroundPalette
  dark: ChatBackgroundPalette
  designs: ChatBackgroundPreset[]
}

const STARS_LIGHT: ChatBackgroundPalette = {
  bg: '#DFDCD6',
  hi: '#EBE8E2',
  t1: '#D4D0CA',
  t2: '#C8C3C6',
  t3: '#B4AEBF',
  t4: '#8F87A6',
  lit: '#F1EEE9',
  accent: '#62558F',
  ink: '#2B2731',
  card: '#F8F6F2',
  mine: '#5D518A',
  mineInk: '#FFFFFF'
}

const STARS_DARK: ChatBackgroundPalette = {
  bg: '#1A1722',
  hi: '#14111B',
  t1: '#211D2B',
  t2: '#2A2537',
  t3: '#38314D',
  t4: '#544B74',
  lit: '#6C6292',
  accent: '#B0A2E2',
  ink: '#F0EDF7',
  card: '#292435',
  mine: '#6A5E9E',
  mineInk: '#FFFFFF'
}

const HORIZON_LIGHT: ChatBackgroundPalette = {
  bg: '#EFE1D5',
  hi: '#F7EDE4',
  t1: '#E6CFC0',
  t2: '#D3B0A6',
  t3: '#AE8C94',
  t4: '#75657F',
  lit: '#FCF7F2',
  accent: '#E9A268',
  ink: '#33283A',
  card: '#FCF7F2',
  mine: '#6B5A78',
  mineInk: '#FFFFFF'
}

const HORIZON_DARK: ChatBackgroundPalette = {
  bg: '#1B1E2E',
  hi: '#212539',
  t1: '#282D46',
  t2: '#2F3550',
  t3: '#22263A',
  t4: '#141622',
  lit: '#9A9BB4',
  accent: '#E3B78C',
  ink: '#F1ECEA',
  card: '#2A2F45',
  mine: '#7A678A',
  mineInk: '#FFFFFF'
}

const GARDEN_LIGHT: ChatBackgroundPalette = {
  bg: '#E6E8DB',
  hi: '#F1F2E9',
  t1: '#D5DBC7',
  t2: '#BAC6A8',
  t3: '#8FA283',
  t4: '#5F7660',
  lit: '#FAFAF5',
  accent: '#CC8A68',
  ink: '#263129',
  card: '#FAFAF5',
  mine: '#4F6852',
  mineInk: '#FFFFFF'
}

const GARDEN_DARK: ChatBackgroundPalette = {
  bg: '#151C18',
  hi: '#111713',
  t1: '#1C2620',
  t2: '#26342B',
  t3: '#36493B',
  t4: '#4E6652',
  lit: '#8FA592',
  accent: '#C98D6C',
  ink: '#EBF0E8',
  card: '#232E27',
  mine: '#4F6B55',
  mineInk: '#FFFFFF'
}

const WATER_LIGHT: ChatBackgroundPalette = {
  bg: '#DCE5E7',
  hi: '#EAF0F1',
  t1: '#CDD9DD',
  t2: '#B9CAD0',
  t3: '#92AAB3',
  t4: '#5F7E8A',
  lit: '#F9FBFB',
  accent: '#D89B8C',
  ink: '#1E2F37',
  card: '#F7FAFA',
  mine: '#3F6170',
  mineInk: '#FFFFFF'
}

const WATER_DARK: ChatBackgroundPalette = {
  bg: '#121B20',
  hi: '#0E161A',
  t1: '#19252C',
  t2: '#22323A',
  t3: '#31474F',
  t4: '#4A6772',
  lit: '#A9C1C8',
  accent: '#CF9384',
  ink: '#E8F0F2',
  card: '#1F2D34',
  mine: '#41636F',
  mineInk: '#FFFFFF'
}

const WORDS_LIGHT: ChatBackgroundPalette = {
  bg: '#F0DDD6',
  hi: '#F8ECE7',
  t1: '#E9CFC7',
  t2: '#DFB8AD',
  t3: '#CB9488',
  t4: '#A5655B',
  lit: '#FDF8F6',
  accent: '#8E3F3A',
  ink: '#3A2323',
  card: '#FDF8F6',
  mine: '#8E4B45',
  mineInk: '#FFFFFF'
}

const WORDS_DARK: ChatBackgroundPalette = {
  bg: '#211718',
  hi: '#1A1213',
  t1: '#2A1D1E',
  t2: '#372526',
  t3: '#4D3231',
  t4: '#744843',
  lit: '#9A6A63',
  accent: '#E0988A',
  ink: '#F6EBE8',
  card: '#332425',
  mine: '#8F514A',
  mineInk: '#FFFFFF'
}

const WINDOW_LIGHT: ChatBackgroundPalette = {
  bg: '#E9DEC6',
  hi: '#F7F0DE',
  t1: '#DFD1B3',
  t2: '#CFBC95',
  t3: '#B59C6D',
  t4: '#7F6A45',
  lit: '#FDFAF2',
  accent: '#C9793F',
  ink: '#33291A',
  card: '#FDFAF2',
  mine: '#735E3A',
  mineInk: '#FFFFFF'
}

const WINDOW_DARK: ChatBackgroundPalette = {
  bg: '#1C1915',
  hi: '#2D2820',
  t1: '#231F1A',
  t2: '#332D24',
  t3: '#4A4031',
  t4: '#6E5E44',
  lit: '#8D7A58',
  accent: '#DDA06A',
  ink: '#F4EEE2',
  card: '#2E2921',
  mine: '#786340',
  mineInk: '#FFFFFF'
}

export const CHAT_BACKGROUND_THEME_GROUPS: ChatBackgroundThemeGroup[] = [
  {
    theme: 'stars',
    titleZh: '剪纸星辰',
    titleEn: 'Cut paper',
    subtitleZh: '星河奇想',
    subtitleEn: 'Wonder',
    light: STARS_LIGHT,
    dark: STARS_DARK,
    designs: [
      {
        design: 'cut-stars',
        theme: 'stars',
        nameZh: '剪纸星夜',
        nameEn: 'Cut Stars',
        quote: {
          text: 'I have loved the stars too fondly to be fearful of the night.',
          by: 'Sarah Williams'
        },
        portraitQuiet: { x: 0.1, y: 0.26, w: 0.8, h: 0.3 },
        landscapeQuiet: { x: 0.25, y: 0.2, w: 0.5, h: 0.36 }
      },
      {
        design: 'star-mobile',
        theme: 'stars',
        nameZh: '星辰挂饰',
        nameEn: 'Star Mobile',
        quote: {
          text: 'To see a World in a Grain of Sand, and a Heaven in a Wild Flower.',
          by: 'William Blake'
        },
        portraitQuiet: { x: 0.1, y: 0.42, w: 0.8, h: 0.17 },
        landscapeQuiet: { x: 0.08, y: 0.22, w: 0.42, h: 0.34 }
      }
    ]
  },
  {
    theme: 'horizon',
    titleZh: '层叠远景',
    titleEn: 'Layered landscape',
    subtitleZh: '启程之光',
    subtitleEn: 'Beginnings',
    light: HORIZON_LIGHT,
    dark: HORIZON_DARK,
    designs: [
      {
        design: 'first-light',
        theme: 'horizon',
        nameZh: '破晓微光',
        nameEn: 'First Light',
        quote: {
          text: 'A journey of a thousand miles begins with a single step.',
          by: 'Lao Tzu'
        },
        portraitQuiet: { x: 0.1, y: 0.19, w: 0.8, h: 0.29 },
        landscapeQuiet: { x: 0.24, y: 0.14, w: 0.5, h: 0.34 }
      },
      {
        design: 'still-lake',
        theme: 'horizon',
        nameZh: '静湖倒影',
        nameEn: 'Still Lake',
        quote: {
          text: 'To strive, to seek, to find, and not to yield.',
          by: 'Alfred, Lord Tennyson'
        },
        portraitQuiet: { x: 0.1, y: 0.24, w: 0.8, h: 0.2 },
        landscapeQuiet: { x: 0.14, y: 0.12, w: 0.5, h: 0.2 }
      }
    ]
  },
  {
    theme: 'garden',
    titleZh: '版画草木',
    titleEn: 'Block print',
    subtitleZh: '生长诗意',
    subtitleEn: 'Growth',
    light: GARDEN_LIGHT,
    dark: GARDEN_DARK,
    designs: [
      {
        design: 'tall-stems',
        theme: 'garden',
        nameZh: '幽林高茎',
        nameEn: 'Tall Stems',
        quote: {
          text: 'The poetry of earth is never dead.',
          by: 'John Keats'
        },
        portraitQuiet: { x: 0.1, y: 0.16, w: 0.8, h: 0.34 },
        landscapeQuiet: { x: 0.25, y: 0.16, w: 0.5, h: 0.42 }
      },
      {
        design: 'olive-branch',
        theme: 'garden',
        nameZh: '橄榄新枝',
        nameEn: 'Olive Branch',
        quote: {
          text: 'Come forth into the light of things, let Nature be your teacher.',
          by: 'William Wordsworth'
        },
        portraitQuiet: { x: 0.1, y: 0.36, w: 0.8, h: 0.22 },
        landscapeQuiet: { x: 0.14, y: 0.2, w: 0.44, h: 0.36 }
      }
    ]
  },
  {
    theme: 'water',
    titleZh: '线描水境',
    titleEn: 'Line work',
    subtitleZh: '静水微澜',
    subtitleEn: 'Patience',
    light: WATER_LIGHT,
    dark: WATER_DARK,
    designs: [
      {
        design: 'raked-sand',
        theme: 'water',
        nameZh: '枯山砂纹',
        nameEn: 'Raked Sand',
        quote: {
          text: 'Learn to labor and to wait.',
          by: 'Henry Wadsworth Longfellow'
        },
        portraitQuiet: { x: 0.1, y: 0.18, w: 0.8, h: 0.34 },
        landscapeQuiet: { x: 0.22, y: 0.14, w: 0.52, h: 0.38 }
      },
      {
        design: 'lily-pond',
        theme: 'water',
        nameZh: '睡莲池畔',
        nameEn: 'Lily Pond',
        quote: {
          text: 'Forever is composed of nows.',
          by: 'Emily Dickinson'
        },
        portraitQuiet: { x: 0.1, y: 0.23, w: 0.8, h: 0.32 },
        landscapeQuiet: { x: 0.22, y: 0.2, w: 0.52, h: 0.36 }
      }
    ]
  },
  {
    theme: 'words',
    titleZh: '标点语境',
    titleEn: 'Big punctuation',
    subtitleZh: '思想火花',
    subtitleEn: 'Ideas',
    light: WORDS_LIGHT,
    dark: WORDS_DARK,
    designs: [
      {
        design: 'open-quote',
        theme: 'words',
        nameZh: '启言引号',
        nameEn: 'Open Quote',
        quote: {
          text: 'A word is dead when it is said, some say. I say it just begins to live that day.',
          by: 'Emily Dickinson'
        },
        portraitQuiet: { x: 0.1, y: 0.35, w: 0.8, h: 0.3 },
        landscapeQuiet: { x: 0.27, y: 0.22, w: 0.46, h: 0.42 }
      },
      {
        design: 'punctuation',
        theme: 'words',
        nameZh: '浮墨标点',
        nameEn: 'Punctuation',
        quote: {
          text: 'I am large, I contain multitudes.',
          by: 'Walt Whitman'
        },
        portraitQuiet: { x: 0.1, y: 0.28, w: 0.8, h: 0.27 },
        landscapeQuiet: { x: 0.28, y: 0.2, w: 0.44, h: 0.44 }
      }
    ]
  },
  {
    theme: 'window',
    titleZh: '窗格光影',
    titleEn: 'Light and rooms',
    subtitleZh: '静谧歇息',
    subtitleEn: 'Rest',
    light: WINDOW_LIGHT,
    dark: WINDOW_DARK,
    designs: [
      {
        design: 'morning-window',
        theme: 'window',
        nameZh: '晨窗斜影',
        nameEn: 'Morning Window',
        quote: {
          text: 'Rest is not idleness.',
          by: 'John Lubbock'
        },
        portraitQuiet: { x: 0.12, y: 0.16, w: 0.66, h: 0.4 },
        landscapeQuiet: { x: 0.25, y: 0.13, w: 0.42, h: 0.42 }
      },
      {
        design: 'archways',
        theme: 'window',
        nameZh: '廊拱静影',
        nameEn: 'Archways',
        quote: {
          text: 'What is this life if, full of care, we have no time to stand and stare.',
          by: 'W. H. Davies'
        },
        portraitQuiet: { x: 0.1, y: 0.16, w: 0.8, h: 0.22 },
        landscapeQuiet: { x: 0.13, y: 0.14, w: 0.5, h: 0.18 }
      }
    ]
  }
]

export const ALL_CHAT_BACKGROUND_PRESETS: ChatBackgroundPreset[] = (() => {
  const list: ChatBackgroundPreset[] = []
  for (let i = 0; i < CHAT_BACKGROUND_THEME_GROUPS.length; i++) {
    const group = CHAT_BACKGROUND_THEME_GROUPS[i]
    for (let j = 0; j < group.designs.length; j++) {
      list.push(group.designs[j])
    }
  }
  return list
})()

export const FIRST_STORY_BACKGROUND_DESIGN: ChatBackgroundDesignKey = 'cut-stars'

export function normalizeChatBackgroundDesign(value: string): string {
  const trimmed = value.trim()
  if (trimmed === '') {
    return ''
  }
  for (let i = 0; i < ALL_CHAT_BACKGROUND_PRESETS.length; i++) {
    if (ALL_CHAT_BACKGROUND_PRESETS[i].design === trimmed) {
      return trimmed
    }
  }
  return ''
}

export function isChatBackgroundDesignValid(value: string): boolean {
  return normalizeChatBackgroundDesign(value) !== ''
}

export function getChatBackgroundPreset(designKey: string): ChatBackgroundPreset | undefined {
  const normalized = normalizeChatBackgroundDesign(designKey)
  if (normalized === '') {
    return undefined
  }
  for (let i = 0; i < ALL_CHAT_BACKGROUND_PRESETS.length; i++) {
    if (ALL_CHAT_BACKGROUND_PRESETS[i].design === normalized) {
      return ALL_CHAT_BACKGROUND_PRESETS[i]
    }
  }
  return undefined
}

export function getChatBackgroundThemeGroup(themeKey: ChatBackgroundThemeKey): ChatBackgroundThemeGroup {
  for (let i = 0; i < CHAT_BACKGROUND_THEME_GROUPS.length; i++) {
    if (CHAT_BACKGROUND_THEME_GROUPS[i].theme === themeKey) {
      return CHAT_BACKGROUND_THEME_GROUPS[i]
    }
  }
  return CHAT_BACKGROUND_THEME_GROUPS[0]
}

export const INCOGNITO_BACKGROUND_DESIGN: string = 'incognito'

export const INCOGNITO_PALETTE: ChatBackgroundPalette = {
  bg: '#17171B',
  hi: '#0F0F12',
  t1: '#1E1E23',
  t2: '#27272D',
  t3: '#33333B',
  t4: '#4B4B56',
  lit: '#8F8F9C',
  accent: '#C7AE7C',
  ink: '#EEEEF2',
  card: '#2A2A31',
  mine: '#555563',
  mineInk: '#FFFFFF'
}

export const INCOGNITO_PORTRAIT_QUIET: ChatBackgroundQuietBox = { x: 0.1, y: 0.18, w: 0.8, h: 0.34 }
export const INCOGNITO_LANDSCAPE_QUIET: ChatBackgroundQuietBox = { x: 0.24, y: 0.16, w: 0.52, h: 0.4 }

export function getChatBackgroundPalette(designKey: string, isDarkMode: boolean): ChatBackgroundPalette | undefined {
  if (designKey === INCOGNITO_BACKGROUND_DESIGN) {
    return INCOGNITO_PALETTE
  }
  const preset = getChatBackgroundPreset(designKey)
  if (preset === undefined) {
    return undefined
  }
  const group = getChatBackgroundThemeGroup(preset.theme)
  return isDarkMode ? group.dark : group.light
}

export function getChatBackgroundRawfilePath(
  designKey: string,
  isLandscape: boolean,
  isDarkMode: boolean
): string {
  const orientation = isLandscape ? 'landscape' : 'portrait'
  if (designKey === INCOGNITO_BACKGROUND_DESIGN) {
    return `chat-backgrounds/incognito/incognito-${orientation}.webp`
  }
  const preset = getChatBackgroundPreset(designKey)
  if (preset === undefined) {
    return ''
  }
  const scheme = isDarkMode ? 'dark' : 'light'
  return `chat-backgrounds/${preset.theme}/${preset.design}-${orientation}-${scheme}.webp`
}

export function getChatBackgroundPresetDisplayName(preset: ChatBackgroundPreset): string {
  return pickLocalizedText(preset.nameZh, preset.nameEn)
}

export function getChatBackgroundGroupTitle(group: ChatBackgroundThemeGroup): string {
  return pickLocalizedText(group.titleZh, group.titleEn)
}

export function getChatBackgroundGroupSubtitle(group: ChatBackgroundThemeGroup): string {
  return pickLocalizedText(group.subtitleZh, group.subtitleEn)
}

function parseHexChannel(hex: string, offset: number): number {
  const value = parseInt(hex.substring(offset, offset + 2), 16)
  return Number.isNaN(value) ? 0 : value
}

function toHexByte(value: number): string {
  const clamped = Math.max(0, Math.min(255, Math.round(value)))
  const text = clamped.toString(16).toUpperCase()
  return text.length === 1 ? `0${text}` : text
}

function blendHexColor(hexA: string, hexB: string, ratioA: number): string {
  const cleanA = hexA.startsWith('#') ? hexA.substring(1) : hexA
  const cleanB = hexB.startsWith('#') ? hexB.substring(1) : hexB
  if (cleanA.length !== 6 || cleanB.length !== 6) {
    return hexA
  }
  const ratioB = 1 - ratioA
  const r = parseHexChannel(cleanA, 0) * ratioA + parseHexChannel(cleanB, 0) * ratioB
  const g = parseHexChannel(cleanA, 2) * ratioA + parseHexChannel(cleanB, 2) * ratioB
  const b = parseHexChannel(cleanA, 4) * ratioA + parseHexChannel(cleanB, 4) * ratioB
  return `#${toHexByte(r)}${toHexByte(g)}${toHexByte(b)}`
}

export function buildThemeColorConfigFromBackground(
  designKey: string,
  isDarkMode: boolean
): ThemeColorConfig | undefined {
  const p = getChatBackgroundPalette(designKey, isDarkMode)
  if (p === undefined) {
    return undefined
  }
  const primary = isDarkMode ? p.accent : p.mine
  const primaryLight = isDarkMode ? p.t3 : p.t1
  const textSecondary = blendHexColor(p.ink, p.bg, isDarkMode ? 0.72 : 0.68)
  const textTertiary = blendHexColor(p.ink, p.bg, isDarkMode ? 0.52 : 0.48)
  const codeBg = isDarkMode ? p.t2 : p.t1
  const quoteBg = isDarkMode ? p.t2 : p.hi
  const tableHeaderBg = isDarkMode ? p.t2 : p.t1
  const tableAltBg = isDarkMode ? p.t1 : p.hi

  return {
    primary: primary,
    primaryLight: primaryLight,
    background: p.bg,
    surface: p.card,
    divider: p.t2,
    userBubble: p.mine,
    userBubbleText: p.mineInk,
    aiBubble: p.card,
    textPrimary: p.ink,
    textSecondary: textSecondary,
    textTertiary: textTertiary,
    markdownTitle: p.ink,
    markdownText: p.ink,
    markdownLink: primary,
    markdownLinkBg: primaryLight,
    markdownCodeBg: codeBg,
    markdownCodeText: primary,
    markdownQuoteBg: quoteBg,
    markdownTableBg: p.card,
    markdownTableHeaderBg: tableHeaderBg,
    markdownTableAltBg: tableAltBg,
    markdownTableBorder: p.t2
  }
}
