import { describe, it, expect } from '@ohos/hypium'
import { AdaptiveBindSheetSize, resolveAdaptiveBindSheetWidth } from '../main/ets/utils/AdaptiveSheetOptions'

export default function adaptiveSheetOptionsTest() {
  describe('adaptiveSheetOptionsTest', () => {
    it('keeps_default_full_width_on_portrait_and_narrow_windows', 0, () => {
      expect(resolveAdaptiveBindSheetWidth(390, 844, AdaptiveBindSheetSize.STANDARD)).assertUndefined()
      expect(resolveAdaptiveBindSheetWidth(800, 1280, AdaptiveBindSheetSize.WIDE)).assertUndefined()
      expect(resolveAdaptiveBindSheetWidth(640, 480, AdaptiveBindSheetSize.STANDARD)).assertUndefined()
      expect(resolveAdaptiveBindSheetWidth(0, 0, AdaptiveBindSheetSize.STANDARD)).assertUndefined()
    })

    it('constrains_sheet_width_by_preset_on_tablet_landscape', 0, () => {
      expect(resolveAdaptiveBindSheetWidth(1280, 800, AdaptiveBindSheetSize.COMPACT)).assertEqual(500)
      expect(resolveAdaptiveBindSheetWidth(1280, 800, AdaptiveBindSheetSize.STANDARD)).assertEqual(600)
      expect(resolveAdaptiveBindSheetWidth(1280, 800, AdaptiveBindSheetSize.WIDE)).assertEqual(740)
    })

    it('scales_down_proportionally_on_smaller_landscape_windows', 0, () => {
      expect(resolveAdaptiveBindSheetWidth(840, 600, AdaptiveBindSheetSize.COMPACT)).assertEqual(453)
      expect(resolveAdaptiveBindSheetWidth(840, 600, AdaptiveBindSheetSize.STANDARD)).assertEqual(520)
      expect(resolveAdaptiveBindSheetWidth(840, 600, AdaptiveBindSheetSize.WIDE)).assertEqual(604)
    })
  })
}
