import { window } from '@kit.ArkUI'
import { getAppUiState } from '../state/AppUiState'

// Navigation can briefly keep two destinations mounted in the same window.
const previewWindows: Map<number, ImagePreviewWindow> = new Map()

export function applyImagePreviewWindowBackground(win: window.Window, themeColor: string): void {
  const open = (previewWindows.get(win.getWindowProperties().id)?.viewers ?? 0) > 0
  win.setWindowBackgroundColor(open ? '#000000' : themeColor)
}

class ImagePreviewWindow {
  viewers: number = 0
  galleries: number = 0
  private hiddenBars: Set<window.SpecificSystemBar> = new Set()
  private restoreEdgeBack: boolean = false
  private blackBackdrop: boolean = false
  private pending: Promise<void> = Promise.resolve()

  private async setBar(win: window.Window, bar: window.SpecificSystemBar, active: boolean): Promise<void> {
    if (active === this.hiddenBars.has(bar)) return
    if (active) {
      const visible = bar === 'status' ? !win.getWindowProperties().isFullScreen :
        win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR).bottomRect.height > 0
      if (!visible) return
    }
    await win.setSpecificSystemBarEnabled(bar, !active, false)
    if (active) this.hiddenBars.add(bar)
    else this.hiddenBars.delete(bar)
  }

  private async setEdgePaging(win: window.Window, active: boolean): Promise<void> {
    if (active === this.restoreEdgeBack || (active && !win.isGestureBackEnabled())) return
    await win.setGestureBackEnabled(!active)
    this.restoreEdgeBack = active
  }

  sync(win: window.Window, id: number): void {
    this.pending = this.pending.then(async (): Promise<void> => {
      const active = this.viewers > 0
      if (active !== this.blackBackdrop) {
        try {
          applyImagePreviewWindowBackground(win, getAppUiState().themeBackground)
          this.blackBackdrop = active
        } catch (error) {
          console.warn('ImagePreview', `Window background unavailable: ${error}`)
        }
      }
      // These controls are independent. A window can support the bars without supporting edge gestures.
      await Promise.allSettled([this.setBar(win, 'status', active), this.setBar(win, 'navigationIndicator', active),
        this.setEdgePaging(win, this.galleries > 0)])
      if (this.viewers === 0 && this.hiddenBars.size === 0 && !this.restoreEdgeBack && previewWindows.get(id) === this) {
        previewWindows.delete(id)
      }
    })
  }
}

export function enterImagePreviewWindow(win: window.Window, multipleImages: boolean): () => void {
  const id = win.getWindowProperties().id
  const state = previewWindows.get(id) ?? new ImagePreviewWindow()
  previewWindows.set(id, state)
  state.viewers++
  if (multipleImages) state.galleries++
  state.sync(win, id)
  let released = false
  return (): void => {
    if (released) return
    released = true
    state.viewers--
    if (multipleImages) state.galleries--
    state.sync(win, id)
  }
}
