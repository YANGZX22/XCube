export enum LayoutSizeClass {
  COMPACT = 'compact',
  MEDIUM = 'medium',
  EXPANDED = 'expanded'
}

const COMPACT_MAX_WIDTH_VP = 600
const EXPANDED_MIN_WIDTH_VP = 840
const EXPANDED_MIN_HEIGHT_VP = 500

export const EXPANDED_PANE_SPLITTER_WIDTH_VP: number = 8
export const EXPANDED_SIDEBAR_MIN_WIDTH_VP: number = 200
export const EXPANDED_SIDEBAR_MAX_WIDTH_VP: number = 420
export const EXPANDED_RIGHT_PANE_MIN_WIDTH_VP: number = 300
export const EXPANDED_RIGHT_PANE_MAX_WIDTH_VP: number = 720
export const EXPANDED_MIN_CHAT_PANE_WIDTH_VP: number = 320
export const EXPANDED_SPLIT_LIST_MIN_WIDTH_VP: number = 280
export const EXPANDED_SPLIT_LIST_MAX_WIDTH_VP: number = 560
export const EXPANDED_SPLIT_DETAIL_MIN_WIDTH_VP: number = 320

export interface ResolvedExpandedPaneWidths {
  sidebarWidth: number
  rightPaneWidth: number
}

export function resolveLayoutSizeClass(widthVp: number, heightVp: number = 0): LayoutSizeClass {
  // 单屏手机横置或极矮分屏高度下禁止进入多栏宽屏，防止内容区与标题栏被挤压异常。
  if (heightVp > 0 && heightVp < EXPANDED_MIN_HEIGHT_VP) {
    return LayoutSizeClass.COMPACT
  }
  if (widthVp < COMPACT_MAX_WIDTH_VP) {
    return LayoutSizeClass.COMPACT
  }
  if (widthVp < EXPANDED_MIN_WIDTH_VP) {
    return LayoutSizeClass.MEDIUM
  }
  return LayoutSizeClass.EXPANDED
}

export function isExpandedLayoutClass(sizeClass: string): boolean {
  return sizeClass === LayoutSizeClass.EXPANDED
}

export function getIndexChatListPaneWidth(widthVp: number): number {
  if (widthVp >= 1360) {
    return 420
  }
  if (widthVp >= 1120) {
    return 380
  }
  if (widthVp >= 840) {
    return 340
  }
  // 双折叠展开横屏分栏（600–839vp）：收窄列表宽度，为右侧对话区留出充足阅读空间。
  return Math.max(260, Math.min(300, Math.round(widthVp * 0.40)))
}

export function getIndexPageHorizontalPadding(widthVp: number): number {
  if (widthVp >= 1360) {
    return 20
  }
  if (widthVp >= 1120) {
    return 16
  }
  return 12
}

export function getExpandedSidebarWidth(widthVp: number, hasRightPane: boolean = false): number {
  if (hasRightPane) {
    if (widthVp >= 1360) {
      return 260
    }
    if (widthVp >= 1120) {
      return 244
    }
    return 224
  }
  if (widthVp >= 1360) {
    return 280
  }
  if (widthVp >= 1120) {
    return 264
  }
  if (widthVp >= 840) {
    return 248
  }
  // 双折叠展开两栏模式（600–839vp）：侧边栏保持紧凑，为右侧对话/正文留出更宽阅读空间。
  return Math.max(220, Math.min(248, Math.round(widthVp * 0.34)))
}

export function getExpandedRightPaneWidth(widthVp: number, sidebarExpanded: boolean): number {
  const sidebarWidth = sidebarExpanded ? getExpandedSidebarWidth(widthVp, true) : 0
  const splitterSpace = (sidebarExpanded ? 2 : 1) * EXPANDED_PANE_SPLITTER_WIDTH_VP
  const availableWidth = Math.max(0, widthVp - sidebarWidth - splitterSpace)
  if (availableWidth <= 0) {
    return 380
  }
  const minChatPaneWidth = widthVp >= 1120 ? 380 : EXPANDED_MIN_CHAT_PANE_WIDTH_VP
  const maxAllowed = Math.max(EXPANDED_RIGHT_PANE_MIN_WIDTH_VP, availableWidth - minChatPaneWidth)
  const target = Math.round(availableWidth * (sidebarExpanded ? 0.44 : 0.42))
  return Math.max(EXPANDED_RIGHT_PANE_MIN_WIDTH_VP, Math.min(560, maxAllowed, target))
}

export function clampExpandedSidebarWidth(
  windowWidthVp: number,
  requestedWidthVp: number,
  rightPaneWidthVp: number = 0,
  visibleSplitterCount: number = 1
): number {
  const safeWindowWidth = Math.max(0, windowWidthVp)
  const splitterSpace = Math.max(0, visibleSplitterCount) * EXPANDED_PANE_SPLITTER_WIDTH_VP
  const availableForSidebar = safeWindowWidth - Math.max(0, rightPaneWidthVp) - splitterSpace - EXPANDED_MIN_CHAT_PANE_WIDTH_VP
  const maxAllowed = Math.min(EXPANDED_SIDEBAR_MAX_WIDTH_VP, Math.max(EXPANDED_SIDEBAR_MIN_WIDTH_VP, availableForSidebar))
  return Math.round(Math.max(EXPANDED_SIDEBAR_MIN_WIDTH_VP, Math.min(maxAllowed, requestedWidthVp)))
}

export function clampExpandedRightPaneWidth(
  windowWidthVp: number,
  requestedWidthVp: number,
  sidebarWidthVp: number = 0,
  visibleSplitterCount: number = 1
): number {
  const safeWindowWidth = Math.max(0, windowWidthVp)
  const splitterSpace = Math.max(0, visibleSplitterCount) * EXPANDED_PANE_SPLITTER_WIDTH_VP
  const availableForRight = safeWindowWidth - Math.max(0, sidebarWidthVp) - splitterSpace - EXPANDED_MIN_CHAT_PANE_WIDTH_VP
  const maxAllowed = Math.min(EXPANDED_RIGHT_PANE_MAX_WIDTH_VP, Math.max(EXPANDED_RIGHT_PANE_MIN_WIDTH_VP, availableForRight))
  return Math.round(Math.max(EXPANDED_RIGHT_PANE_MIN_WIDTH_VP, Math.min(maxAllowed, requestedWidthVp)))
}

export function resolveExpandedPaneWidths(
  windowWidthVp: number,
  sidebarVisible: boolean,
  rightPaneVisible: boolean,
  customSidebarWidthVp: number = 0,
  customRightPaneWidthVp: number = 0
): ResolvedExpandedPaneWidths {
  if (!sidebarVisible && !rightPaneVisible) {
    return { sidebarWidth: 0, rightPaneWidth: 0 }
  }
  const visibleSplitterCount = (sidebarVisible ? 1 : 0) + (rightPaneVisible ? 1 : 0)
  if (sidebarVisible && !rightPaneVisible) {
    const requestedSidebar = customSidebarWidthVp > 0
      ? customSidebarWidthVp
      : getExpandedSidebarWidth(windowWidthVp, false)
    return {
      sidebarWidth: clampExpandedSidebarWidth(windowWidthVp, requestedSidebar, 0, visibleSplitterCount),
      rightPaneWidth: 0
    }
  }
  if (!sidebarVisible && rightPaneVisible) {
    const requestedRight = customRightPaneWidthVp > 0
      ? customRightPaneWidthVp
      : getExpandedRightPaneWidth(windowWidthVp, false)
    return {
      sidebarWidth: 0,
      rightPaneWidth: clampExpandedRightPaneWidth(windowWidthVp, requestedRight, 0, visibleSplitterCount)
    }
  }
  const requestedSidebar = customSidebarWidthVp > 0
    ? customSidebarWidthVp
    : getExpandedSidebarWidth(windowWidthVp, true)
  const sidebarWidth = clampExpandedSidebarWidth(
    windowWidthVp,
    requestedSidebar,
    EXPANDED_RIGHT_PANE_MIN_WIDTH_VP,
    visibleSplitterCount
  )
  const requestedRight = customRightPaneWidthVp > 0
    ? customRightPaneWidthVp
    : getExpandedRightPaneWidth(windowWidthVp, true)
  const rightPaneWidth = clampExpandedRightPaneWidth(
    windowWidthVp,
    requestedRight,
    sidebarWidth,
    visibleSplitterCount
  )
  return {
    sidebarWidth: sidebarWidth,
    rightPaneWidth: rightPaneWidth
  }
}

export function clampExpandedSplitListWidth(hostWidthVp: number, requestedWidthVp: number): number {
  const safeHostWidth = Math.max(0, hostWidthVp)
  const availableForList = safeHostWidth - EXPANDED_SPLIT_DETAIL_MIN_WIDTH_VP
  const maxAllowed = Math.min(
    EXPANDED_SPLIT_LIST_MAX_WIDTH_VP,
    Math.max(EXPANDED_SPLIT_LIST_MIN_WIDTH_VP, availableForList)
  )
  return Math.round(Math.max(EXPANDED_SPLIT_LIST_MIN_WIDTH_VP, Math.min(maxAllowed, requestedWidthVp)))
}

export function getDefaultExpandedSplitListWidth(hostWidthVp: number): number {
  if (hostWidthVp <= 0) {
    return 380
  }
  return clampExpandedSplitListWidth(hostWidthVp, Math.round(hostWidthVp * 0.44))
}

export function resolveExpandedSplitListWidth(hostWidthVp: number, customWidthVp: number = 0): number {
  if (customWidthVp > 0) {
    return clampExpandedSplitListWidth(hostWidthVp, customWidthVp)
  }
  return getDefaultExpandedSplitListWidth(hostWidthVp)
}

export function getChatContentMaxWidth(widthVp: number): number {
  if (widthVp >= 1360) {
    return 760
  }
  if (widthVp >= 1120) {
    return 720
  }
  if (widthVp >= 840) {
    return 680
  }
  // 双折叠展开单栏对话（600–839vp）：限制正文与输入区最大宽度并居中，避免拉满方屏。
  return 640
}

export function getCenteredPageMaxWidth(widthVp: number): number {
  if (widthVp >= 1360) {
    return 980
  }
  if (widthVp >= 1120) {
    return 900
  }
  if (widthVp >= 840) {
    return 760
  }
  return 640
}
