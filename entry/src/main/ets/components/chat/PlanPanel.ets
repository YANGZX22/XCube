import { curves } from '@kit.ArkUI'
import { accessibility } from '@kit.AccessibilityKit'
import { MaterialEffectPreset } from '../../config/MaterialEffectPreset'
import { VisualEffectsMode } from '../../models/ThemeColors'
import { countPlanStepsByStatus, PLAN_STEP_ACTIVE, PLAN_STEP_DONE, PlanStep } from '../../services/PlanService'
import { getAppUiState } from '../../state/AppUiState'
import { canInvertCardMaterialColors, getCardMaterialPreset } from '../../utils/AppMaterial'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { MANUSCRIPT_BODY_FONT, MANUSCRIPT_HEADING_FONT } from '../../utils/ManuscriptVisualUtils'
import { InteractiveMaterialButton } from '../InteractiveMaterialButton'
import { AgentStatusIcon } from '../AgentStatusIcon'
import { AgentStatusKey } from '../../config/AgentStatusConfig'

const ACTIVE_DOT_SIZE_VP: number = 4
const ACTIVE_DOT_GAP_VP: number = 2.5
const STEP_ICON_SLOT_VP: number = 18

@ComponentV2
struct PlanActiveHalo {
  @Param haloColor: ResourceColor = ''
  @Local private haloScale: number = 0.78
  @Local private haloOpacity: number = 0.14
  private started: boolean = false

  private start(): void {
    if (this.started) {
      return
    }
    this.started = true
    this.getUIContext().animateTo({
      duration: 900,
      curve: Curve.EaseInOut,
      iterations: -1,
      playMode: PlayMode.Alternate,
      expectedFrameRateRange: { min: 60, max: 120, expected: 120 }
    }, (): void => {
      this.haloScale = 1.15
      this.haloOpacity = 0.28
    })
  }

  build() {
    Circle({ width: STEP_ICON_SLOT_VP, height: STEP_ICON_SLOT_VP })
      .fill(this.haloColor !== '' ? this.haloColor : getAppUiState().themePrimary)
      .opacity(this.haloOpacity)
      .scale({ x: this.haloScale, y: this.haloScale })
      .onSizeChange((): void => {
        this.start()
      })
  }
}

@ComponentV2
struct PlanActiveDot {
  @Require @Param delayMs: number
  @Param dotColor: ResourceColor = ''
  @Local private dotOpacity: number = 0.22
  @Local private dotScale: number = 0.74
  private started: boolean = false

  private start(): void {
    if (this.started) {
      return
    }
    this.started = true
    this.getUIContext().keyframeAnimateTo({ delay: this.delayMs, iterations: -1 }, [
      {
        duration: 210,
        curve: curves.cubicBezierCurve(0.22, 0.9, 0.36, 1),
        event: (): void => {
          this.dotOpacity = 1.0
          this.dotScale = 1.18
        }
      },
      {
        duration: 130,
        event: (): void => {
          this.dotOpacity = 1.0
          this.dotScale = 1.12
        }
      },
      {
        duration: 300,
        curve: Curve.EaseInOut,
        event: (): void => {
          this.dotOpacity = 0.22
          this.dotScale = 0.74
        }
      },
      {
        duration: 160,
        event: (): void => {
          this.dotOpacity = 0.22
          this.dotScale = 0.74
        }
      }
    ])
  }

  build() {
    Circle()
      .width(ACTIVE_DOT_SIZE_VP)
      .height(ACTIVE_DOT_SIZE_VP)
      .fill(this.dotColor !== '' ? this.dotColor : getAppUiState().themePrimary)
      .opacity(this.dotOpacity)
      .scale({ x: this.dotScale, y: this.dotScale })
      .onSizeChange((): void => {
        this.start()
      })
  }
}

@ComponentV2
struct PlanActiveDotsIndicator {
  @Param dotColor: ResourceColor = ''
  @Param reduceMotion: boolean = false

  private get animateDots(): boolean {
    return !this.reduceMotion && getAppUiState().animatedIconsEnabled && !getAppUiState().appInBackground
  }

  private get resolvedColor(): ResourceColor {
    return this.dotColor !== '' ? this.dotColor : getAppUiState().themePrimary
  }

  @Builder
  private StaticDot(opacity: number) {
    Circle()
      .width(ACTIVE_DOT_SIZE_VP)
      .height(ACTIVE_DOT_SIZE_VP)
      .fill(this.resolvedColor)
      .opacity(opacity)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.animateDots) {
        PlanActiveHalo({ haloColor: this.resolvedColor })
      }
      Column({ space: ACTIVE_DOT_GAP_VP }) {
        if (this.animateDots) {
          Row({ space: ACTIVE_DOT_GAP_VP }) {
            PlanActiveDot({ delayMs: 0, dotColor: this.resolvedColor })
            PlanActiveDot({ delayMs: 180, dotColor: this.resolvedColor })
          }
          Row({ space: ACTIVE_DOT_GAP_VP }) {
            PlanActiveDot({ delayMs: 540, dotColor: this.resolvedColor })
            PlanActiveDot({ delayMs: 360, dotColor: this.resolvedColor })
          }
        } else {
          Row({ space: ACTIVE_DOT_GAP_VP }) {
            this.StaticDot(0.36)
            this.StaticDot(0.95)
          }
          Row({ space: ACTIVE_DOT_GAP_VP }) {
            this.StaticDot(0.36)
            this.StaticDot(0.95)
          }
        }
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
    .width(STEP_ICON_SLOT_VP)
    .height(STEP_ICON_SLOT_VP)
    .hitTestBehavior(HitTestMode.BLOCK_DESCENDANTS)
    .accessibilityLevel('no-hide-descendants')
  }
}

@ComponentV2
export struct PlanPanel {
  @Param planTitle: string = 'Plan'
  @Param steps: PlanStep[] = []
  @Event onClosePanel: () => void = (): void => {}
  @Local private reduceMotion: boolean = false
  @Local private hasObservedIncomplete: boolean = false

  private readonly onReducedMotionChange = (enabled: boolean): void => {
    this.reduceMotion = enabled
  }

  aboutToAppear(): void {
    this.reduceMotion = accessibility.isAnimationReduceEnabledSync()
    accessibility.onAnimationReduceStateChange(this.onReducedMotionChange)
    if (this.getPlanHeaderStatusKey() === AgentStatusKey.PLANNING) {
      this.hasObservedIncomplete = true
    }
  }

  @Monitor('steps')
  onPlanStepsChange(): void {
    if (this.getPlanHeaderStatusKey() === AgentStatusKey.PLANNING) {
      this.hasObservedIncomplete = true
    }
  }

  aboutToDisappear(): void {
    accessibility.offAnimationReduceStateChange(this.onReducedMotionChange)
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get accentColor(): string {
    if (!this.isManuscriptMode) {
      return this.themePrimary
    }
    return this.isDarkMode ? '#C99A52' : '#B68235'
  }

  @Computed
  private get invertCloseButtonColors(): boolean {
    return !this.isManuscriptMode && canInvertCardMaterialColors()
  }

  private getDoneCount(): number {
    return countPlanStepsByStatus(this.steps, PLAN_STEP_DONE)
  }

  private getActiveCount(): number {
    return countPlanStepsByStatus(this.steps, PLAN_STEP_ACTIVE)
  }

  private getPlanHeaderStatusKey(): AgentStatusKey {
    if (this.steps.length > 0 && this.getActiveCount() === 0 && this.getDoneCount() === this.steps.length) {
      return AgentStatusKey.DONE
    }
    return AgentStatusKey.PLANNING
  }

  private getProgressPrefixText(): string {
    if (this.steps.length === 0) {
      return pickLocalizedText('等待模型写入计划', 'Waiting for the model to lay out a plan')
    }
    const done = this.getDoneCount()
    const active = this.getActiveCount()
    if (active === 0 && done === this.steps.length) {
      return pickLocalizedText(
        `全部 ${this.steps.length} 步已完成`,
        `All ${this.steps.length} steps done`
      )
    }
    return pickLocalizedText(
      `已完成 ${done} / ${this.steps.length} 步`,
      `${done} of ${this.steps.length} steps done`
    )
  }

  private getActiveSuffixText(): string {
    const active = this.getActiveCount()
    if (active <= 0) {
      return ''
    }
    return pickLocalizedText(
      ` · ${active} 步执行中`,
      ` · ${active} running`
    )
  }

  private getActiveRowBackgroundColor(): ResourceColor {
    if (this.isManuscriptMode) {
      return withColorAlpha(this.accentColor, this.isDarkMode ? '22' : '14')
    }
    if (getCardMaterialPreset() === MaterialEffectPreset.WEAK) {
      return withColorAlpha(this.accentColor, this.isDarkMode ? '24' : '16')
    }
    return withColorAlpha(this.accentColor, this.isDarkMode ? '1E' : '12')
  }

  @Builder
  private StepStatusIconBuilder(status: string) {
    if (status === PLAN_STEP_ACTIVE) {
      PlanActiveDotsIndicator({
        dotColor: this.accentColor,
        reduceMotion: this.reduceMotion
      })
    } else if (status === PLAN_STEP_DONE) {
      Row() {
        SymbolGlyph($r('sys.symbol.checkmark_circle'))
          .fontSize(STEP_ICON_SLOT_VP)
          .fontColor([this.isManuscriptMode ? this.accentColor : $r('app.color.text_secondary')])
          .opacity(0.76)
      }
      .width(STEP_ICON_SLOT_VP)
      .height(STEP_ICON_SLOT_VP)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
    } else {
      Row() {
        SymbolGlyph($r('sys.symbol.circle'))
          .fontSize(STEP_ICON_SLOT_VP)
          .fontColor([$r('app.color.text_tertiary')])
          .opacity(0.85)
      }
      .width(STEP_ICON_SLOT_VP)
      .height(STEP_ICON_SLOT_VP)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
    }
  }

  @Builder
  private StepRowBuilder(step: PlanStep) {
    Row({ space: 10 }) {
      Column() {
        this.StepStatusIconBuilder(step.status)
      }
      .margin({ top: 1.5 })
      .flexShrink(0)

      Text(step.title)
        .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : 'HarmonyOS Sans')
        .fontSize(13)
        .lineHeight(19)
        .fontWeight(step.status === PLAN_STEP_ACTIVE ? FontWeight.Medium : FontWeight.Regular)
        // 已完成的步骤保留可读性即可，不划删除线以便回看长计划
        .fontColor(step.status === PLAN_STEP_DONE
          ? $r('app.color.text_tertiary') : $r('app.color.text_primary'))
        .decoration({ type: TextDecorationType.None })
        .layoutWeight(1)
        .maxLines(4)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 8, right: 8, top: 7, bottom: 7 })
    .borderRadius(this.isManuscriptMode ? 3 : 10)
    .backgroundColor(step.status === PLAN_STEP_ACTIVE
      ? this.getActiveRowBackgroundColor() : Color.Transparent)
    .animation({ duration: 220, curve: Curve.EaseOut })
  }

  @Builder
  private CloseButtonBuilder() {
    if (this.isManuscriptMode) {
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(14)
          .fontColor([$r('app.color.text_secondary')])
      }
      .width(32)
      .height(32)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .stateEffect(true)
      .accessibilityText(pickLocalizedText('关闭计划面板', 'Close plan panel'))
      .onClick((): void => {
        this.onClosePanel()
      })
    } else {
      InteractiveMaterialButton({
        surfaceWidth: 32,
        surfaceHeight: 32,
        buttonType: ButtonType.Circle,
        colorInvert: this.invertCloseButtonColors,
        applyShadow: false,
        accessibilityLabel: pickLocalizedText('关闭计划面板', 'Close plan panel'),
        onActivate: (): void => {
          this.onClosePanel()
        }
      }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(13)
          .fontColor([this.invertCloseButtonColors
            ? $r('sys.color.icon_secondary') : $r('app.color.text_secondary')])
      }
    }
  }

  build() {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        AgentStatusIcon({
          status: this.getPlanHeaderStatusKey(),
          animated: this.getActiveCount() > 0,
          playOutcomeAnimation: this.hasObservedIncomplete && this.getPlanHeaderStatusKey() === AgentStatusKey.DONE,
          iconSize: 18
        })

        Column({ space: 2 }) {
          Text(this.planTitle.trim() !== '' ? this.planTitle : pickLocalizedText('计划', 'Plan'))
            .fontFamily(this.isManuscriptMode ? MANUSCRIPT_HEADING_FONT : 'HarmonyOS Sans')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text() {
            Span(this.getProgressPrefixText())
              .fontColor($r('app.color.text_secondary'))
            if (this.getActiveSuffixText() !== '') {
              Span(this.getActiveSuffixText())
                .fontColor(this.accentColor)
                .fontWeight(FontWeight.Medium)
            }
          }
          .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : 'HarmonyOS Sans')
          .fontSize(11)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        this.CloseButtonBuilder()
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .clip(false)

      // 手稿模式只用线条语言分隔，不加边框或底板
      Divider()
        .strokeWidth(this.isManuscriptMode ? 0.8 : 0.5)
        .color(this.isManuscriptMode ? this.accentColor : getAppUiState().themeDivider)
        .opacity(this.isManuscriptMode ? 0.5 : 1)

      if (this.steps.length === 0) {
        Column() {
          Text(pickLocalizedText(
            '还没有计划步骤。\n让模型开始一个多步任务，或直接说明你的目标。',
            'No steps yet.\nAsk the model to start a multi-step task, or describe your goal.'
          ))
            .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : 'HarmonyOS Sans')
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_tertiary'))
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 2 }) {
          ForEach(this.steps, (step: PlanStep, index: number) => {
            ListItem({ style: ListItemStyle.NONE }) {
              this.StepRowBuilder(step)
            }
          }, (step: PlanStep, index: number): string => `${step.id}_${index}_${step.status}_${step.title}`)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(HorizontalAlign.Start)
    .clip(false)
  }
}
