import { getCenteredPageMaxWidth, LayoutSizeClass } from '../config/LayoutProfile'
import { SettingsPagePresentationMode } from '../config/SettingsDetailPresentation'

const INDEX_COMPACT_TABS_BAR_BASE_HEIGHT = 56

export function isLandscapeExpandedLayout(layoutSizeClass: string, windowWidthVp: number, windowHeightVp: number): boolean {
  if (windowWidthVp <= 0 || windowHeightVp <= 0) {
    return false
  }
  // 双折叠展开态（MEDIUM 600–839vp，方屏/竖屏/横屏均支持左右两栏，且高度 >= 500vp）
  if (layoutSizeClass === LayoutSizeClass.MEDIUM && windowWidthVp >= 600 && windowHeightVp >= 500) {
    return true
  }
  if (layoutSizeClass !== LayoutSizeClass.EXPANDED) {
    return false
  }
  return windowWidthVp > windowHeightVp
}

export function isSettingsPageExpandedLayout(layoutSizeClass: string, settingsDetailPresentationMode: string,
  windowWidthVp: number, windowHeightVp: number): boolean {
  if (settingsDetailPresentationMode === SettingsPagePresentationMode.DETAIL_PANE) {
    return false
  }
  // 仅完整横屏大屏（>= 840vp）在设置子页内部启用双列网格；双折叠展开态已处于右侧半栏，子页内部保持单列不挤压错位。
  return layoutSizeClass === LayoutSizeClass.EXPANDED && windowWidthVp > 0 && windowHeightVp > 0 &&
    windowWidthVp > windowHeightVp
}

export function getSettingsPageContentMaxWidth(layoutSizeClass: string, windowWidthVp: number,
  settingsDetailPresentationMode: string, windowHeightVp: number): number {
  if (settingsDetailPresentationMode === SettingsPagePresentationMode.DETAIL_PANE) {
    return 99999
  }
  // 双折叠展开态（MEDIUM）与平板大屏（EXPANDED，含竖屏/方屏）均应用居中最大宽度约束。
  if (layoutSizeClass === LayoutSizeClass.COMPACT || windowWidthVp < 600 || windowHeightVp <= 0) {
    return 99999
  }
  return getCenteredPageMaxWidth(windowWidthVp)
}

export function getSettingsSheetContentMaxHeight(windowHeightVp: number): number {
  return windowHeightVp > 0 ? Math.max(120, windowHeightVp * 0.8 - 80) : 520
}

export function getCompactTabsBarHeightForIndex(bottomAvoidHeightVp: number): number {
  // Keep the top-level tabs host stable. Inner settings drill-down belongs to Navigation, not HdsTabs layout.
  return INDEX_COMPACT_TABS_BAR_BASE_HEIGHT + bottomAvoidHeightVp
}

export function getSettingsPageCompactTabsOverlayInset(bottomAvoidHeightVp: number,
  settingsDetailPresentationMode: string): number {
  // Compact settings drill-down hides the top-level HdsTabs host.
  // Inner settings pages should not reserve any extra bottom tabs space.
  return 0
}

export function getSettingsPageCompactTabsTotalInset(bottomAvoidHeightVp: number,
  settingsDetailPresentationMode: string): number {
  // Compact settings drill-down hides the top-level HdsTabs host.
  // Inner settings pages should not reserve any extra bottom tabs space.
  return 0
}
