import { uiMaterial } from '@kit.ArkUI'
import { VisualEffectsMode } from '../../models/ThemeColors'
import {
  INDEX_TAB_ASSISTANTS,
  INDEX_TAB_KNOWLEDGE,
  INDEX_TAB_SETTINGS
} from '../../pages/index/IndexTabsVisibilityHelper'
import { AppUiState, getAppUiState } from '../../state/AppUiState'
import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { shouldUseWrappedMaterial, WrappedMaterialModifier } from '../../utils/WrappedMaterialSupport'
import { NavIconKey, resolveNavIconActiveColor } from '../../config/NavIconConfig'
import { NavIcon } from '../NavIcon'
import { IMMERSIVE_MATERIAL_SHADOW_OUTSET } from '../ImmersiveMaterialBackdrop'

const RAIL_CAPSULE_WIDTH_VP: number = 44
const RAIL_LEFT_MARGIN_VP: number = 16
const RAIL_TOP_OFFSET_VP: number = 8
const RAIL_BUTTON_SIZE_VP: number = 36
const RAIL_VERTICAL_PADDING_VP: number = 6
const RAIL_BUTTON_SPACING_VP: number = 4
const RAIL_DIVIDER_BLOCK_HEIGHT_VP: number = 9
// 5 buttons (expand + assistants + new chat + knowledge + settings) + divider + 5 gaps + vertical padding
const RAIL_CAPSULE_HEIGHT_VP: number = RAIL_VERTICAL_PADDING_VP * 2 +
  RAIL_BUTTON_SIZE_VP * 5 +
  RAIL_DIVIDER_BLOCK_HEIGHT_VP +
  RAIL_BUTTON_SPACING_VP * 5

@ComponentV2
export struct ExpandedCollapsedSidebarRail {
  @Param currentTabIndex: number = INDEX_TAB_ASSISTANTS
  @Param topInsetVp: number = 0
  @Param bottomInsetVp: number = 0
  @Event onExpandSidebar: () => void = (): void => {}
  @Event onNewChat: () => void = (): void => {}
  @Event onSelectTab: (tabIndex: number) => void = (_tabIndex: number): void => {}

  @Local private appState: AppUiState = getAppUiState()
  @Local private newChatPlayTick: number = 0

  private get isManuscriptMode(): boolean {
    return this.appState.visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  @Computed
  private get capsuleMaterial(): uiMaterial.Material | undefined {
    return createAppImmersiveMaterial({
      materialColor: Color.Transparent,
      interactive: true,
      lightEffect: {},
      applyShadow: true
    })
  }

  private interceptSurfaceTouch(event: TouchEvent): HitTestMode {
    const touch = event.changedTouches.length > 0 ? event.changedTouches[0] : event.touches[0]
    if (touch &&
      touch.x >= 0 && touch.x < RAIL_CAPSULE_WIDTH_VP &&
      touch.y >= 0 && touch.y < RAIL_CAPSULE_HEIGHT_VP) {
      return HitTestMode.Transparent
    }
    return HitTestMode.BLOCK_DESCENDANTS
  }

  private get activeHighlightColor(): ResourceColor {
    return withColorAlpha(this.appState.themePrimary, this.appState.isDarkMode ? '28' : '18')
  }

  @Builder
  private RailActionButton(
    icon: Resource,
    label: ResourceStr,
    action: () => void
  ) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      SymbolGlyph(icon)
        .fontSize(18)
        .fontColor([this.appState.themeTextPrimary])
    }
    .width(RAIL_BUTTON_SIZE_VP)
    .height(RAIL_BUTTON_SIZE_VP)
    .padding(0)
    .backgroundColor(Color.Transparent)
    .accessibilityText(typeof label === 'string' ? label : '')
    .onClick((): void => action())
  }

  @Builder
  private RailTabButton(
    tabIndex: number,
    navIconKey: NavIconKey,
    label: ResourceStr
  ) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      NavIcon({
        iconKey: navIconKey,
        iconSize: 20,
        active: this.currentTabIndex === tabIndex
      })
    }
    .width(RAIL_BUTTON_SIZE_VP)
    .height(RAIL_BUTTON_SIZE_VP)
    .padding(0)
    .backgroundColor(this.currentTabIndex === tabIndex
      ? withColorAlpha(resolveNavIconActiveColor(navIconKey, this.appState.isDarkMode), this.appState.isDarkMode ? '28' : '18')
      : Color.Transparent)
    .accessibilityText(typeof label === 'string' ? label : '')
    .onClick((): void => this.onSelectTab(tabIndex))
  }

  @Builder
  private CapsuleContent() {
    Column({ space: RAIL_BUTTON_SPACING_VP }) {
      this.RailActionButton(
        $r('sys.symbol.close_sidebar'),
        pickLocalizedText('展开侧边栏', 'Expand sidebar'),
        (): void => this.onExpandSidebar()
      )

      Column() {
        Divider()
          .strokeWidth(0.5)
          .color(this.appState.themeDivider)
          .width(22)
      }
      .width('100%')
      .height(RAIL_DIVIDER_BLOCK_HEIGHT_VP)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      this.RailTabButton(
        INDEX_TAB_ASSISTANTS,
        NavIconKey.ASSISTANTS,
        $r('app.string.tab_assistants')
      )
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        NavIcon({
          iconKey: NavIconKey.ADD,
          iconSize: 20,
          playTick: this.newChatPlayTick
        })
      }
      .width(RAIL_BUTTON_SIZE_VP)
      .height(RAIL_BUTTON_SIZE_VP)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.chat_new_conversation'))
      .onClick((): void => {
        this.newChatPlayTick += 1
        this.onNewChat()
      })
      this.RailTabButton(
        INDEX_TAB_KNOWLEDGE,
        NavIconKey.KNOWLEDGE,
        $r('app.string.tab_knowledge')
      )
      this.RailTabButton(
        INDEX_TAB_SETTINGS,
        NavIconKey.SETTINGS,
        $r('app.string.tab_settings')
      )
    }
    .width(RAIL_CAPSULE_WIDTH_VP)
    .height(RAIL_CAPSULE_HEIGHT_VP)
    .padding({ top: RAIL_VERTICAL_PADDING_VP, bottom: RAIL_VERTICAL_PADDING_VP })
    .alignItems(HorizontalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .borderRadius(RAIL_CAPSULE_WIDTH_VP / 2)
    .backgroundColor(this.isManuscriptMode ? this.appState.themeSurface : Color.Transparent)
    .border(this.isManuscriptMode ? { width: 0.5, color: this.appState.themeDivider } : { width: 0 })
    .attributeModifier(this.isManuscriptMode ? undefined : new WrappedMaterialModifier(this.capsuleMaterial, true))
    .clip(false)
  }

  @Builder
  private MaterialBar() {
    Row() {
      this.CapsuleContent()
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(Color.Transparent)
    .clip(false)
    .hitTestBehavior(HitTestMode.Transparent)
    .accessibilityLevel('no')
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        if (!this.isManuscriptMode && shouldUseWrappedMaterial()) {
          Tabs() {
            TabContent() {}
              .tabBar(this.MaterialBar())
          }
          .barHeight(RAIL_CAPSULE_HEIGHT_VP + IMMERSIVE_MATERIAL_SHADOW_OUTSET * 2)
          .barOverlap(false)
          .barPosition(BarPosition.End)
          .vertical(false)
          .barMode(BarMode.Fixed)
          .scrollable(false)
          .fadingEdge(false)
          .width(RAIL_CAPSULE_WIDTH_VP + IMMERSIVE_MATERIAL_SHADOW_OUTSET * 2)
          .height(RAIL_CAPSULE_HEIGHT_VP + IMMERSIVE_MATERIAL_SHADOW_OUTSET * 2)
          .backgroundColor(Color.Transparent)
          .clip(false)
          .divider(null)
          .barBackgroundColor(Color.Transparent)
          .barBackgroundBlurStyle(BlurStyle.NONE)
          .hitTestBehavior(HitTestMode.Transparent)
          .accessibilityLevel('no')
          .position({ x: -IMMERSIVE_MATERIAL_SHADOW_OUTSET, y: -IMMERSIVE_MATERIAL_SHADOW_OUTSET })
        } else {
          this.CapsuleContent()
        }
      }
      .width(RAIL_CAPSULE_WIDTH_VP)
      .height(RAIL_CAPSULE_HEIGHT_VP)
      .clip(false)
      .hitTestBehavior(HitTestMode.Transparent)
      .onTouchIntercept((event: TouchEvent): HitTestMode => this.interceptSurfaceTouch(event))
    }
    .width('100%')
    .height('100%')
    .padding({ left: RAIL_LEFT_MARGIN_VP, top: this.topInsetVp + RAIL_TOP_OFFSET_VP, bottom: this.bottomInsetVp })
    .justifyContent(FlexAlign.Start)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(Color.Transparent)
    .hitTestBehavior(HitTestMode.None)
    .clip(false)
  }
}
