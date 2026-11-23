import { shouldUseDrawnNavigation } from '../utils/DrawnNavigationSupport'

@Builder
export function NavigationBackIcon() {
  if (shouldUseDrawnNavigation()) {
    SymbolGlyph($r('sys.symbol.chevron_left'))
      .fontSize(20)
      .fontColor([$r('app.color.text_primary')])
  } else {
    SymbolGlyph($r('sys.symbol.chevron_backward'))
      .fontSize('24vp')
      .fontWeight(FontWeight.Normal)
      .fontColor([$r('sys.color.icon_primary')])
  }
}
