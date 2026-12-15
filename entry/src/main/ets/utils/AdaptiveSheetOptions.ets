import { getAppUiState } from '../state/AppUiState'

export enum AdaptiveBindSheetSize {
  COMPACT = 'compact',
  STANDARD = 'standard',
  WIDE = 'wide'
}

const LANDSCAPE_SHEET_MIN_WIDTH_VP: number = 680
const LANDSCAPE_SHEET_FLOOR_WIDTH_VP: number = 360

const COMPACT_SHEET_MAX_WIDTH_VP: number = 500
const COMPACT_SHEET_MAX_RATIO: number = 0.54

const STANDARD_SHEET_MAX_WIDTH_VP: number = 600
const STANDARD_SHEET_MAX_RATIO: number = 0.62

const WIDE_SHEET_MAX_WIDTH_VP: number = 740
const WIDE_SHEET_MAX_RATIO: number = 0.72

/**
 * 在平板横屏 / 宽屏横置窗口下为 bindSheet 计算合理的内容宽度，避免底部半模态铺满整屏宽度。
 * 竖屏或窄屏窗口返回 undefined，保持系统默认全宽表现。
 */
export function resolveAdaptiveBindSheetWidth(
  windowWidthVp: number,
  windowHeightVp: number,
  size: AdaptiveBindSheetSize = AdaptiveBindSheetSize.STANDARD
): number | undefined {
  if (windowWidthVp <= 0 || windowHeightVp <= 0 || windowWidthVp <= windowHeightVp) {
    return undefined
  }
  if (windowWidthVp < LANDSCAPE_SHEET_MIN_WIDTH_VP) {
    return undefined
  }
  let maxWidthVp = STANDARD_SHEET_MAX_WIDTH_VP
  let maxRatio = STANDARD_SHEET_MAX_RATIO
  if (size === AdaptiveBindSheetSize.COMPACT) {
    maxWidthVp = COMPACT_SHEET_MAX_WIDTH_VP
    maxRatio = COMPACT_SHEET_MAX_RATIO
  } else if (size === AdaptiveBindSheetSize.WIDE) {
    maxWidthVp = WIDE_SHEET_MAX_WIDTH_VP
    maxRatio = WIDE_SHEET_MAX_RATIO
  }
  return Math.max(LANDSCAPE_SHEET_FLOOR_WIDTH_VP, Math.min(maxWidthVp, Math.floor(windowWidthVp * maxRatio)))
}

export function getAdaptiveBindSheetWidth(
  size: AdaptiveBindSheetSize = AdaptiveBindSheetSize.STANDARD
): Dimension | undefined {
  const state = getAppUiState()
  return resolveAdaptiveBindSheetWidth(state.windowWidthVp, state.windowHeightVp, size)
}

/**
 * 为 bindSheet 选项统一注入横屏自适应宽度与底部形态约束（显式设置 preferType: SheetType.BOTTOM
 * 以确保 HarmonyOS API 12+ 平板横屏下 width 生效且保持拖拽条/分档高度/自适应高度一致）。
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
