export const CHAT_NAVIGATION_BAR_DEFAULT_HEIGHT: number = 44
export const CHAT_NAVIGATION_BAR_MIN_HEIGHT: number = 44
export const CHAT_COMPOSER_HORIZONTAL_INSET_VP: number = 16
export const CHAT_ANNOTATION_CHIP_HEIGHT_VP: number = 32
export const CHAT_ANNOTATION_GAP_VP: number = 4
export const CHAT_ANNOTATION_BAR_HEIGHT_VP: number = CHAT_ANNOTATION_CHIP_HEIGHT_VP + CHAT_ANNOTATION_GAP_VP
export const CHAT_ATTACHMENT_PREVIEW_HEIGHT_VP: number = CHAT_ANNOTATION_CHIP_HEIGHT_VP + 8
// AI 提示高度由文案自适应，此值仅用于首帧测量前的兜底估算。
export const CHAT_AI_NOTICE_MIN_HEIGHT_VP: number = 24

export function getChatAiNoticeExtraInsetVp(bottomAvoidHeightVp: number): number {
  return Math.max(0, CHAT_AI_NOTICE_MIN_HEIGHT_VP - bottomAvoidHeightVp)
}
