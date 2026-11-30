import { getAppUiState } from '../../state/AppUiState'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import {
  SLASH_COMMAND_CANVAS,
  SLASH_COMMAND_COMPACT,
  SLASH_COMMAND_GOAL,
  SLASH_COMMAND_PLAN,
  SLASH_COMMAND_MODELS,
  SLASH_COMMAND_REASONING,
  SlashCommandItem
} from '../../utils/SlashCommandUtils'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { VisualEffectsMode } from '../../models/ThemeColors'
import { buildModelIconRenderData, ModelIconRenderData } from '../../utils/ModelIconRenderUtils'
import { MANUSCRIPT_BODY_FONT } from '../../utils/ManuscriptVisualUtils'
import { ImmersiveListSurface } from '../ImmersiveListSurface'

@ComponentV2
export struct SlashCommandPanel {
  @Param commands: SlashCommandItem[] = []
  @Param currentModelId: string = ''
  @Param currentProviderId: string = ''
  @Param currentModelName: string = ''
  @Param currentConversationGoal: string = ''
  @Event onSelectCommand: (command: SlashCommandItem) => void = (_command: SlashCommandItem): void => {}
  @Local pressedCommandId: string = ''

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get themeUserBubble(): string {
    return getAppUiState().themeUserBubble
  }
  private get isManuscriptMode(): boolean {
    return getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }

  private getCommandSymbol(commandId: string): Resource {
    if (commandId === SLASH_COMMAND_COMPACT) {
      return $r('sys.symbol.doc_zipper')
    }
    if (commandId === SLASH_COMMAND_REASONING) {
      return $r('sys.symbol.lightbulb')
    }
    if (commandId === SLASH_COMMAND_CANVAS) {
      return $r('sys.symbol.paintbrush_pointed_waveform')
    }
    if (commandId === SLASH_COMMAND_PLAN) {
      return $r('sys.symbol.list_checkmark')
    }
    if (commandId === SLASH_COMMAND_GOAL) {
      return $r('sys.symbol.checkmark_circle')
    }
    return $r('sys.symbol.bolt')
  }

  private getCurrentModelIcon(): ModelIconRenderData {
    return buildModelIconRenderData(this.currentModelId, this.currentProviderId, this.currentModelName)
  }

  private getCurrentGoalPreview(): string {
    return this.currentConversationGoal.trim().replace(/\s+/g, ' ')
  }

  private getCommandTitle(commandId: string): string {
    if (commandId === SLASH_COMMAND_COMPACT) {
      return pickLocalizedText('压缩上下文', 'Compact context')
    }
    if (commandId === SLASH_COMMAND_MODELS) {
      return pickLocalizedText('选择模型', 'Select model')
    }
    if (commandId === SLASH_COMMAND_REASONING) {
      return pickLocalizedText('调整推理强度', 'Adjust reasoning effort')
    }
    if (commandId === SLASH_COMMAND_CANVAS) {
      return pickLocalizedText('打开 Canvas', 'Open Canvas')
    }
    if (commandId === SLASH_COMMAND_PLAN) {
      return pickLocalizedText('打开计划面板', 'Open the plan panel')
    }
    if (commandId === SLASH_COMMAND_GOAL) {
      return this.getCurrentGoalPreview() !== ''
        ? pickLocalizedText('修改会话目标', 'Edit conversation goal')
        : pickLocalizedText('设置会话目标', 'Set conversation goal')
    }
    return commandId
  }

  private getRowBackgroundColor(commandId: string): ResourceColor {
    return this.pressedCommandId === commandId
      ? withColorAlpha(this.themeUserBubble, '33') : Color.Transparent
  }

  private getCommandDescription(commandId: string): string {
    if (commandId === SLASH_COMMAND_COMPACT) {
      return pickLocalizedText(
        '把更早的对话压缩成摘要，聊天记录不受影响',
        'Summarize earlier turns; your chat records stay unchanged'
      )
    }
    if (commandId === SLASH_COMMAND_MODELS) {
      return pickLocalizedText('打开当前对话的模型选择面板', 'Open the model picker for this chat')
    }
    if (commandId === SLASH_COMMAND_REASONING) {
      return pickLocalizedText('设置当前模型的推理级别', 'Set the reasoning level for the current model')
    }
    if (commandId === SLASH_COMMAND_CANVAS) {
      return pickLocalizedText('激活并展开当前对话的 Canvas', 'Activate and expand Canvas for this chat')
    }
    if (commandId === SLASH_COMMAND_PLAN) {
      return pickLocalizedText(
        '让模型列出多步任务的计划，并在完成时逐条勾选',
        'Let the model lay out a multi-step plan and tick steps off as it goes'
      )
    }
    if (commandId === SLASH_COMMAND_GOAL) {
      const currentGoal = this.getCurrentGoalPreview()
      if (currentGoal !== '') {
        // 取消目标只有"发送空的 /goal"一个入口，这里是它唯一的可发现位置。
        return pickLocalizedText(
          `当前目标：${currentGoal}（点击修改；清空正文后发送即取消）`,
          `Current goal: ${currentGoal} (tap to edit; send a bare /goal to cancel)`
        )
      }
      return pickLocalizedText(
        '持久保存目标，并在每轮请求中重新注入',
        'Persist a goal and reinject it on every turn'
      )
    }
    return ''
  }

  build() {
    Column() {
      ImmersiveListSurface({ isImmersive: true, cornerRadius: this.isManuscriptMode ? 0 : 20 }) {
        Scroll() {
          Column() {
            ForEach(this.commands, (command: SlashCommandItem) => {
              this.CommandRow(command)
            }, (command: SlashCommandItem): string =>
              JSON.stringify([command.id, command.name, command.skillName, command.description]))
          }.width('100%')
        }
        .width('100%')
        .constraintSize({ maxHeight: Math.min(300, (getAppUiState().windowHeightVp || 800) * 0.32) })
        .scrollBar(BarState.Auto)
        .borderRadius(this.isManuscriptMode ? 0 : 20)
        .clip(true)
      }
    }
    .width('100%')
    .border({
      width: this.isManuscriptMode ? { top: 1, bottom: 1 } : 0,
      color: getAppUiState().themeDivider
    })
    .margin({ bottom: 8 })
    // 输入 "/" 时从输入框上方浮出，删掉命令时淡出
    .transition(
      TransitionEffect.asymmetric(
        TransitionEffect.translate({ y: 12 }).combine(TransitionEffect.OPACITY),
        TransitionEffect.OPACITY
      ).animation({ duration: 180, curve: Curve.EaseOut })
    )
  }

  @Builder
  private CommandRow(command: SlashCommandItem) {
    Column() {
      if (command.id !== this.commands[0]?.id) {
        Divider()
          .strokeWidth(0.5)
          .color(withColorAlpha(this.themeUserBubble, '40'))
          .margin({ left: 52 })
      }

      Row() {
        Column() {
          if (command.id === SLASH_COMMAND_MODELS && this.getCurrentModelIcon().hasIcon()) {
            if (this.getCurrentModelIcon().isRawfile()) {
              Image($rawfile(this.getCurrentModelIcon().resourcePath))
                .width(16)
                .height(16)
                .objectFit(ImageFit.Contain)
                .fillColor(this.themePrimary)
            } else {
              Image(this.getCurrentModelIcon().resourcePath)
                .width(16)
                .height(16)
                .objectFit(ImageFit.Contain)
                .fillColor(this.themePrimary)
            }
          } else if (command.skillId) {
            SymbolGlyph($r('sys.symbol.doc_text_badge_magnifyingglass'))
              .fontSize(16)
              .fontColor([this.themePrimary])
          } else {
            SymbolGlyph(command.id === SLASH_COMMAND_MODELS
              ? $r('sys.symbol.ai_edit') : this.getCommandSymbol(command.id))
              .fontSize(16)
              .fontColor([this.themePrimary])
          }
        }
        .width(28)
        .height(28)
        .borderRadius(9)
        .backgroundColor(withColorAlpha(this.themeUserBubble, '40'))
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)

        Column() {
          Row() {
            Text(command.skillId ? command.skillName : command.name)
              .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : 'HarmonyOS Sans')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)
              .maxLines(1)
              .flexShrink(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            if (!command.skillId) {
              Text(this.getCommandTitle(command.id))
                .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : 'HarmonyOS Sans')
                .fontSize(13)
                .fontColor($r('app.color.text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
                .margin({ left: 6 })
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (!command.skillId || command.description) {
            Text(command.skillId ? command.description : this.getCommandDescription(command.id))
              .fontFamily(this.isManuscriptMode ? MANUSCRIPT_BODY_FONT : 'HarmonyOS Sans')
              .fontSize(11)
              .lineHeight(16)
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(command.id === SLASH_COMMAND_GOAL && this.getCurrentGoalPreview() !== '' ? 3 : 2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .margin({ top: 2 })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 10 })
      }
      .width('100%')
      .padding({
        left: 12,
        right: 12,
        top: 10,
        bottom: 10
      })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(this.getRowBackgroundColor(command.id))
    .animation({ duration: 120, curve: Curve.EaseOut })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressedCommandId = command.id
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedCommandId = ''
      }
    })
    .onClick(() => {
      this.pressedCommandId = ''
      this.onSelectCommand(command)
    })
  }
}
