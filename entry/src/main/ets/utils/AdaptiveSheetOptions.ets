import { getAppUiState } from '../state/AppUiState'

export enum AdaptiveBindSheetSize {
  COMPACT = 'compact',
  STANDARD = 'standard',
  WIDE = 'wide'
}

const DUAL_FOLD_SHEET_MIN_WIDTH_VP: number = 600
const EXPANDED_SHEET_MIN_WIDTH_VP: number = 840
const SHEET_FLOOR_WIDTH_VP: number = 360
const SHEET_HORIZONTAL_BREATHING_VP: number = 32

// 双折叠展开态 / 中等方屏（600 <= width < 840，含竖屏与横屏）
const MEDIUM_COMPACT_MAX_WIDTH_VP: number = 440
const MEDIUM_COMPACT_RATIO: number = 0.72
const MEDIUM_STANDARD_MAX_WIDTH_VP: number = 540
const MEDIUM_STANDARD_RATIO: number = 0.80
const MEDIUM_WIDE_MAX_WIDTH_VP: number = 640
const MEDIUM_WIDE_RATIO: number = 0.88

// 平板 / 三折叠横屏宽屏（width >= 840 且 width > height）
const LANDSCAPE_COMPACT_MAX_WIDTH_VP: number = 500
const LANDSCAPE_COMPACT_RATIO: number = 0.54
const LANDSCAPE_STANDARD_MAX_WIDTH_VP: number = 600
const LANDSCAPE_STANDARD_RATIO: number = 0.62
const LANDSCAPE_WIDE_MAX_WIDTH_VP: number = 740
const LANDSCAPE_WIDE_RATIO: number = 0.72

// 平板竖屏大屏（width >= 840 且 width <= height）
const PORTRAIT_LARGE_COMPACT_MAX_WIDTH_VP: number = 480
const PORTRAIT_LARGE_COMPACT_RATIO: number = 0.64
const PORTRAIT_LARGE_STANDARD_MAX_WIDTH_VP: number = 580
const PORTRAIT_LARGE_STANDARD_RATIO: number = 0.72
const PORTRAIT_LARGE_WIDE_MAX_WIDTH_VP: number = 700
const PORTRAIT_LARGE_WIDE_RATIO: number = 0.82

/**
 * 为双折叠展开态（方屏 600–839vp）与平板/三折叠大屏（>= 840vp）计算合适的 bindSheet 弹窗宽度，
 * 避免半模态在双折叠方屏或大屏下铺满 100% 宽度；直板手机窄屏（< 600vp）返回 undefined 保持系统全宽表现。
 */
export function resolveAdaptiveBindSheetWidth(
  windowWidthVp: number,
  windowHeightVp: number,
  size: AdaptiveBindSheetSize = AdaptiveBindSheetSize.STANDARD
): number | undefined {
  if (windowWidthVp <= 0 || windowHeightVp <= 0) {
    return undefined
  }
  if (windowWidthVp < DUAL_FOLD_SHEET_MIN_WIDTH_VP) {
    return undefined
  }

  let maxWidthVp = MEDIUM_STANDARD_MAX_WIDTH_VP
  let maxRatio = MEDIUM_STANDARD_RATIO

  if (windowWidthVp < EXPANDED_SHEET_MIN_WIDTH_VP) {
    if (size === AdaptiveBindSheetSize.COMPACT) {
      maxWidthVp = MEDIUM_COMPACT_MAX_WIDTH_VP
      maxRatio = MEDIUM_COMPACT_RATIO
    } else if (size === AdaptiveBindSheetSize.WIDE) {
      maxWidthVp = MEDIUM_WIDE_MAX_WIDTH_VP
      maxRatio = MEDIUM_WIDE_RATIO
    } else {
      maxWidthVp = MEDIUM_STANDARD_MAX_WIDTH_VP
      maxRatio = MEDIUM_STANDARD_RATIO
    }
  } else if (windowWidthVp > windowHeightVp) {
    if (size === AdaptiveBindSheetSize.COMPACT) {
      maxWidthVp = LANDSCAPE_COMPACT_MAX_WIDTH_VP
      maxRatio = LANDSCAPE_COMPACT_RATIO
    } else if (size === AdaptiveBindSheetSize.WIDE) {
      maxWidthVp = LANDSCAPE_WIDE_MAX_WIDTH_VP
      maxRatio = LANDSCAPE_WIDE_RATIO
    } else {
      maxWidthVp = LANDSCAPE_STANDARD_MAX_WIDTH_VP
      maxRatio = LANDSCAPE_STANDARD_RATIO
    }
  } else {
    if (size === AdaptiveBindSheetSize.COMPACT) {
      maxWidthVp = PORTRAIT_LARGE_COMPACT_MAX_WIDTH_VP
      maxRatio = PORTRAIT_LARGE_COMPACT_RATIO
    } else if (size === AdaptiveBindSheetSize.WIDE) {
      maxWidthVp = PORTRAIT_LARGE_WIDE_MAX_WIDTH_VP
      maxRatio = PORTRAIT_LARGE_WIDE_RATIO
    } else {
      maxWidthVp = PORTRAIT_LARGE_STANDARD_MAX_WIDTH_VP
      maxRatio = PORTRAIT_LARGE_STANDARD_RATIO
    }
  }

  const maxWithinWindow = Math.max(SHEET_FLOOR_WIDTH_VP, Math.floor(windowWidthVp - SHEET_HORIZONTAL_BREATHING_VP))
  return Math.max(SHEET_FLOOR_WIDTH_VP, Math.min(maxWidthVp, maxWithinWindow, Math.floor(windowWidthVp * maxRatio)))
}

export function getAdaptiveBindSheetWidth(
  size: AdaptiveBindSheetSize = AdaptiveBindSheetSize.STANDARD
): Dimension | undefined {
  const state = getAppUiState()
  return resolveAdaptiveBindSheetWidth(state.windowWidthVp, state.windowHeightVp, size)
}

/**
 * 为 bindSheet 选项统一注入双折叠/大屏自适应宽度与底部形态约束（显式设置 preferType: SheetType.BOTTOM
 * 以确保 HarmonyOS API 12+ 在双折叠展开态与平板下 width 生效且保持拖拽条/分档高度/自适应高度一致）。
 */
export function withAdaptiveSheetOptions(
  options: SheetOptions,
  size: AdaptiveBindSheetSize = AdaptiveBindSheetSize.STANDARD
): SheetOptions {
  const adaptiveWidth = getAdaptiveBindSheetWidth(size)
  if (adaptiveWidth !== undefined) {
    if (options.width === undefined) {
      options.width = adaptiveWidth
    }
    if (options.preferType === undefined) {
      options.preferType = SheetType.BOTTOM
    }
  }
  return options
}
