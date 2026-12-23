import { createAppImmersiveMaterial } from '../../utils/AppMaterial'
import { shouldUseWrappedMaterial } from '../../utils/WrappedMaterialSupport'
import { ToolPreviewEntry } from '../../utils/ToolPayloadSummaryUtils'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { getLocalizedBuiltinToolName, getLocalizedToolSourceLabel } from '../../utils/ToolDisplayTextUtils'
import { normalizeToolIconId, resolveToolSymbolResource } from '../../utils/ToolIconUtils'
import { DittoMood } from '../../models/DittoModels'
import { DittoAvatar } from '../ditto/DittoAvatar'
import { InteractiveMaterialButton } from '../InteractiveMaterialButton'
import { HdsSheetContainer } from '../HdsSheetContainer'

@ComponentV2
struct ApprovalImmersiveActionButton {
  @Param label: ResourceStr = ''
  @Param materialColor: ResourceColor = Color.Transparent
  @Param fallbackBackgroundColor: ResourceColor = Color.Transparent
  @Param textColor: ResourceColor = $r('app.color.text_primary')
  @Param surfaceHeight: number = 46
  @Event onActivate: () => void = (): void => {}
  @Local private measuredWidth: number = 0

  build() {
    Stack() {
      if (this.measuredWidth > 0) {
        InteractiveMaterialButton({
          surfaceWidth: this.measuredWidth,
          surfaceHeight: this.surfaceHeight,
          buttonType: ButtonType.Capsule,
          cornerRadius: this.surfaceHeight / 2,
          materialColor: this.materialColor,
          applyShadow: true,
          accessibilityLabel: this.label,
          onActivate: (): void => this.onActivate()
        }) {
          Row() {
            Text(this.label)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.textColor)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width(this.measuredWidth)
          .height(this.surfaceHeight)
          .borderRadius(this.surfaceHeight / 2)
          .backgroundColor(shouldUseWrappedMaterial() ? Color.Transparent : this.fallbackBackgroundColor)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
        }
      }
    }
    .width('100%')
    .height(this.surfaceHeight)
    .clip(false)
    .onSizeChange((_old: SizeOptions, size: SizeOptions): void => {
      const width = Number(size.width)
      if (Number.isFinite(width) && width > 0 && Math.abs(width - this.measuredWidth) > 0.5) {
        this.measuredWidth = width
      }
    })
  }
}

class ApprovalBadgeStyle {
  label: string = ''
  textColor: string = ''
  bgColor: string = ''
  iconTint: string = ''
  iconTileBg: string = ''

  constructor(label: string, textColor: string, bgColor: string, iconTint: string, iconTileBg: string) {
    this.label = label
    this.textColor = textColor
    this.bgColor = bgColor
    this.iconTint = iconTint
    this.iconTileBg = iconTileBg
  }
}

@ComponentV2
export struct ChatToolExecutionApprovalSheetContent {
  @Param toolId: string = ''
  @Param sourceLabel: string = ''
  @Param toolName: string = ''
  @Param titleText: string = ''
  @Param approvalMessage: string = ''
  @Param confirmLabel: string = ''
  @Param argumentSummary: string = ''
  @Param argumentEntries: ToolPreviewEntry[] = []
  @Param argumentsPreview: string = '{}'
  @Param argumentsTruncated: boolean = false
  @Param showRawArguments: boolean = false
  @Param showWriteSafetyUi: boolean = true
  @Param showRiskNotice: boolean = true
  @Param showReadScheduleRangeUi: boolean = false
  @Param readScheduleDaysBeforeText: string = '0'
  @Param readScheduleDaysAfterText: string = '7'
  @Param readScheduleLimitText: string = '80'
  @Param readScheduleIncludeDescription: boolean = false
  @Param readScheduleIncludeLocation: boolean = true
  @Param themePrimary: ResourceColor = ''
  @Param isDarkMode: boolean = false
  @Event onToggleShowRaw: () => void = (): void => {}
  @Event onReadScheduleDaysBeforeChange: (value: string) => void = (_value: string): void => {}
  @Event onReadScheduleDaysAfterChange: (value: string) => void = (_value: string): void => {}
  @Event onReadScheduleLimitChange: (value: string) => void = (_value: string): void => {}
  @Event onReadScheduleIncludeDescriptionChange: (value: boolean) => void = (_value: boolean): void => {}
  @Event onReadScheduleIncludeLocationChange: (value: boolean) => void = (_value: boolean): void => {}
  @Event onCancel: () => void = (): void => {}
  @Event onApprove: () => void = (): void => {}

  private get cardFillColor(): string {
    return this.isDarkMode ? '#14FFFFFF' : '#F2FFFFFF'
  }

  private get cardBorderColor(): string {
    return this.isDarkMode ? '#1FFFFFFF' : '#12000000'
  }

  private get hairlineColor(): string {
    return this.isDarkMode ? '#18FFFFFF' : '#0E000000'
  }

  private get fieldFillColor(): string {
    return this.isDarkMode ? '#1CFFFFFF' : '#0A000000'
  }

  private get normalizedToolId(): string {
    return normalizeToolIconId(this.toolId)
  }

  private get resolvedDisplayToolName(): string {
    if (this.normalizedToolId !== '') {
      return getLocalizedBuiltinToolName(this.normalizedToolId, this.toolName)
    }
    return this.toolName.trim() !== '' ? this.toolName.trim() : pickLocalizedText('未知工具', 'Unknown Tool')
  }

  private get resolvedDisplaySourceLabel(): string {
    const raw = this.sourceLabel.trim()
    if (raw === '') {
      return pickLocalizedText('内置工具', 'Built-in Tool')
    }
    return getLocalizedToolSourceLabel(raw)
  }

  private get resolvedConfirmText(): string {
    if (this.confirmLabel.trim() !== '') {
      return this.confirmLabel.trim()
    }
    return pickLocalizedText('继续执行', 'Continue')
  }

  private resolveBadgeStyle(): ApprovalBadgeStyle {
    const id = this.normalizedToolId
    if (id === 'ditto_create_reminder') {
      return new ApprovalBadgeStyle(
        pickLocalizedText('Ditto 伙伴', 'Ditto'),
        this.isDarkMode ? '#FF9AC6' : '#C41D63',
        this.isDarkMode ? '#2EFF4F9A' : '#1AFF4F9A',
        this.isDarkMode ? '#FFA25E' : '#BD5410',
        this.isDarkMode ? '#29FFA25E' : '#1FFF7A30'
      )
    }
    if (id === 'read_schedule' || id === 'email_read' || id === 'saved_places' || id === 'map_search_route') {
      return new ApprovalBadgeStyle(
        pickLocalizedText('隐私读取', 'Read Access'),
        this.isDarkMode ? '#7CC4FA' : '#0A59F7',
        this.isDarkMode ? '#293D7BFF' : '#180A59F7',
        this.isDarkMode ? '#7CC4FA' : '#0A59F7',
        this.isDarkMode ? '#263D7BFF' : '#140A59F7'
      )
    }
    if (id === 'use_skill') {
      return new ApprovalBadgeStyle(
        pickLocalizedText('导入 Skill', 'Import Skill'),
        this.isDarkMode ? '#C4B5FD' : '#6345EC',
        this.isDarkMode ? '#2B7C5CFF' : '#166345EC',
        this.isDarkMode ? '#C4B5FD' : '#6345EC',
        this.isDarkMode ? '#287C5CFF' : '#146345EC'
      )
    }
    if (id === 'builtin_browser' || id === 'python_sandbox' || id === 'open_map_route') {
      return new ApprovalBadgeStyle(
        pickLocalizedText('运行授权', 'Runtime'),
        this.isDarkMode ? '#C4B5FD' : '#6345EC',
        this.isDarkMode ? '#2B7C5CFF' : '#166345EC',
        this.isDarkMode ? '#C4B5FD' : '#6345EC',
        this.isDarkMode ? '#287C5CFF' : '#146345EC'
      )
    }
    return new ApprovalBadgeStyle(
      pickLocalizedText('写操作', 'Write'),
      this.isDarkMode ? '#FDA4AF' : '#D9485F',
      this.isDarkMode ? '#33D9485F' : '#18D9485F',
      this.isDarkMode ? '#FDA4AF' : '#D9485F',
      this.isDarkMode ? '#2ED9485F' : '#14D9485F'
    )
  }

  private hasSummaryArguments(): boolean {
    if (this.argumentEntries.length > 0) {
      return true
    }
    const summary = this.argumentSummary.trim()
    return summary !== '' && summary !== '无参数' && summary !== 'No arguments'
  }

  @Builder
  private ApprovalToolIcon(badge: ApprovalBadgeStyle) {
    Stack({ alignContent: Alignment.Center }) {
      if (this.normalizedToolId === 'ditto_create_reminder') {
        DittoAvatar({
          avatarSize: 24,
          mood: DittoMood.AWAKE,
          circle: true,
          animateOnAppear: false,
          blink: false
        })
      } else if (this.normalizedToolId === 'docx_toolkit') {
        Image($r('app.media.doc_docx'))
          .width(20)
          .height(20)
          .fillColor(badge.iconTint)
      } else if (this.normalizedToolId === 'xlsx_toolkit') {
        Image($r('app.media.doc_xlsx'))
          .width(20)
          .height(20)
          .fillColor(badge.iconTint)
      } else {
        SymbolGlyph(resolveToolSymbolResource(this.normalizedToolId))
          .fontSize(20)
          .fontColor([badge.iconTint])
      }
    }
    .width(42)
    .height(42)
    .borderRadius(13)
    .backgroundColor(badge.iconTileBg)
    .flexShrink(0)
  }

  @Builder
  private ToolIdentityCard() {
    Column({ space: 0 }) {
      Row({ space: 12 }) {
        this.ApprovalToolIcon(this.resolveBadgeStyle())

        Column({ space: 3 }) {
          Text(this.resolvedDisplayToolName)
            .fontSize(15.5)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(this.resolvedDisplaySourceLabel)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text(this.resolveBadgeStyle().label)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.resolveBadgeStyle().textColor)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius(999)
          .backgroundColor(this.resolveBadgeStyle().bgColor)
          .flexShrink(0)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.approvalMessage.trim() !== '') {
        Divider()
          .color(this.hairlineColor)
          .strokeWidth(0.5)
          .margin({ top: 12, bottom: 11 })

        Text(this.approvalMessage.trim())
          .fontSize(13)
          .lineHeight(20)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(18)
    .backgroundColor(this.cardFillColor)
    .border({ width: 0.5, color: this.cardBorderColor })
  }

  @Builder
  private RiskNoticeBanner() {
    Row({ space: 10 }) {
      SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
        .fontSize(16)
        .fontColor([this.isDarkMode ? '#FBBF24' : '#B85A00'])
        .margin({ top: 2 })
        .flexShrink(0)

      Text(pickLocalizedText(
        '该操作可能修改外部数据或状态。模型仅发起请求，实际执行前需由你明确确认。',
        'This action may change external data or state. The model only requests it and waits for your explicit approval.'
      ))
        .fontSize(12)
        .lineHeight(18)
        .fontColor(this.isDarkMode ? '#FDE68A' : '#8A4B08')
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
    .borderRadius(14)
    .backgroundColor(this.isDarkMode ? '#29B85A00' : '#FFF6E8')
    .border({ width: 0.5, color: this.isDarkMode ? '#44FBBF24' : '#26B85A00' })
  }

  @Builder
  private ReadScheduleRangeCard() {
    Column({ space: 12 }) {
      Column({ space: 3 }) {
        Text(pickLocalizedText('读取范围', 'Read Range'))
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))

        Text(pickLocalizedText(
          '只会把以下范围内的日程提供给模型。',
          'Only calendar events within this range will be shared with the model.'
        ))
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Row({ space: 8 }) {
        this.ReadScheduleNumberField(
          pickLocalizedText('向前天数', 'Days Back'),
          this.readScheduleDaysBeforeText,
          '0',
          (value: string): void => {
            this.onReadScheduleDaysBeforeChange(value)
          }
        )

        this.ReadScheduleNumberField(
          pickLocalizedText('向后天数', 'Days Ahead'),
          this.readScheduleDaysAfterText,
          '7',
          (value: string): void => {
            this.onReadScheduleDaysAfterChange(value)
          }
        )

        this.ReadScheduleNumberField(
          pickLocalizedText('数量上限', 'Limit'),
          this.readScheduleLimitText,
          '80',
          (value: string): void => {
            this.onReadScheduleLimitChange(value)
          }
        )
      }
      .width('100%')

      Column({ space: 0 }) {
        this.ReadScheduleToggleRow(
          pickLocalizedText('包含地点', 'Include Location'),
          this.readScheduleIncludeLocation,
          (value: boolean): void => {
            this.onReadScheduleIncludeLocationChange(value)
          }
        )

        Divider()
          .color(this.hairlineColor)
          .strokeWidth(0.5)

        this.ReadScheduleToggleRow(
          pickLocalizedText('包含备注', 'Include Notes'),
          this.readScheduleIncludeDescription,
          (value: boolean): void => {
            this.onReadScheduleIncludeDescriptionChange(value)
          }
        )
      }
      .width('100%')
      .padding({ left: 12, right: 10 })
      .borderRadius(12)
      .backgroundColor(this.fieldFillColor)
    }
    .width('100%')
    .padding(14)
    .borderRadius(18)
    .backgroundColor(this.cardFillColor)
    .border({ width: 0.5, color: this.cardBorderColor })
  }

  @Builder
  private ArgumentsSection() {
    Column({ space: 8 }) {
      Row() {
        Text(pickLocalizedText('调用详情', 'Call Details'))
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .padding({ left: 4 })

        Blank()

        Row({ space: 4 }) {
          Text(this.showRawArguments
            ? pickLocalizedText('收起原始参数', 'Hide Raw')
            : pickLocalizedText('原始参数', 'Raw JSON'))
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themePrimary)

          SymbolGlyph(this.showRawArguments ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
            .fontSize(11)
            .fontColor([this.themePrimary])
        }
        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .borderRadius(999)
        .backgroundColor(this.isDarkMode ? '#14FFFFFF' : '#0A000000')
        .onClick(() => {
          this.onToggleShowRaw()
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Column({ space: 0 }) {
        if (this.argumentEntries.length > 0) {
          ForEach(this.argumentEntries, (entry: ToolPreviewEntry, index: number) => {
            Column({ space: 0 }) {
              if (index > 0) {
                Divider()
                  .color(this.hairlineColor)
                  .strokeWidth(0.5)
              }

              Row({ space: 12 }) {
                Column({ space: 1 }) {
                  Text(this.resolveArgumentDisplayLabel(entry.label))
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_secondary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })

                  if (this.shouldShowRawKeyCaption(entry.label)) {
                    Text(entry.label)
                      .fontSize(10.5)
                      .fontColor($r('app.color.text_tertiary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                }
                .width(88)
                .alignItems(HorizontalAlign.Start)
                .flexShrink(0)

                Text(this.formatArgumentDisplayValue(entry.label, entry.value))
                  .layoutWeight(1)
                  .fontSize(13)
                  .lineHeight(19)
                  .fontColor($r('app.color.text_primary'))
                  .maxLines(3)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .width('100%')
              .padding({ top: 10, bottom: 10 })
              .alignItems(VerticalAlign.Top)
            }
            .width('100%')
          }, (entry: ToolPreviewEntry, index: number) => `${entry.label}_${index}`)
        } else {
          Text(this.hasSummaryArguments() ? this.argumentSummary : pickLocalizedText('本次调用无需额外参数', 'No additional arguments'))
            .width('100%')
            .fontSize(13)
            .lineHeight(19)
            .fontColor($r('app.color.text_secondary'))
            .padding({ top: 10, bottom: 10 })
        }

        if (this.showRawArguments) {
          Divider()
            .color(this.hairlineColor)
            .strokeWidth(0.5)
            .margin({ top: 2, bottom: 10 })

          Scroll() {
            Text(this.argumentsPreview)
              .width('100%')
              .fontSize(11.5)
              .lineHeight(17)
              .fontFamily('monospace')
              .fontColor($r('app.color.text_secondary'))
              .textAlign(TextAlign.Start)
          }
          .width('100%')
          .constraintSize({ maxHeight: 200 })
          .padding(10)
          .borderRadius(12)
          .backgroundColor(this.isDarkMode ? '#24000000' : '#0A000000')
          .margin({ bottom: 4 })

          if (this.argumentsTruncated) {
            Text(pickLocalizedText(
              '仅展示前 800 个字符，避免超长参数撑开确认面板。',
              'Showing the first 800 characters to keep this approval sheet readable.'
            ))
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
              .margin({ top: 4, bottom: 2 })
          }
        }
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 4, bottom: 4 })
      .borderRadius(18)
      .backgroundColor(this.cardFillColor)
      .border({ width: 0.5, color: this.cardBorderColor })
    }
    .width('100%')
  }

  @Builder
  private FloatingActionButtons() {
    Row({ space: 12 }) {
      ApprovalImmersiveActionButton({
        label: pickLocalizedText('取消', 'Cancel'),
        materialColor: Color.Transparent,
        fallbackBackgroundColor: this.isDarkMode ? '#26FFFFFF' : '#14000000',
        textColor: $r('app.color.text_primary'),
        surfaceHeight: 46,
        onActivate: (): void => {
          this.onCancel()
        }
      })
      .layoutWeight(1)

      ApprovalImmersiveActionButton({
        label: this.resolvedConfirmText,
        materialColor: this.themePrimary,
        fallbackBackgroundColor: this.themePrimary,
        textColor: Color.White,
        surfaceHeight: 46,
        onActivate: (): void => {
          this.onApprove()
        }
      })
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 20 })
    .clip(false)
    .hitTestBehavior(HitTestMode.Transparent)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      HdsSheetContainer({
        title: this.titleText.trim() !== ''
          ? this.titleText
          : pickLocalizedText('确认工具调用', 'Approve Tool Call'),
        fillHeight: false,
        initialFitHeight: 380,
        onBack: (): void => {
          this.onCancel()
        }
      }) {
        Column({ space: 14 }) {
          this.ToolIdentityCard()

          if (this.showWriteSafetyUi && this.showRiskNotice) {
            this.RiskNoticeBanner()
          }

          if (this.showReadScheduleRangeUi) {
            this.ReadScheduleRangeCard()
          }

          this.ArgumentsSection()
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 92 })
      }

      this.FloatingActionButtons()
    }
    .width('100%')
  }

  @Builder
  private ReadScheduleNumberField(
    label: string,
    value: string,
    placeholder: string,
    onChange: (value: string) => void
  ) {
    Column({ space: 6 }) {
      Text(label)
        .fontSize(11.5)
        .fontColor($r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      TextInput({ text: value, placeholder: placeholder })
        .width('100%')
        .height(38)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .placeholderColor($r('app.color.text_tertiary'))
        .backgroundColor(this.fieldFillColor)
        .borderRadius(12)
        .textAlign(TextAlign.Center)
        .onChange((input: string) => {
          onChange(input)
        })
    }
    .layoutWeight(1)
    .constraintSize({ minWidth: 0 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private ReadScheduleToggleRow(label: string, checked: boolean, onChange: (value: boolean) => void) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Toggle({ type: ToggleType.Switch, isOn: checked })
        .selectedColor(this.themePrimary)
        .systemMaterial(createAppImmersiveMaterial())
        .switchPointColor(Color.White)
        .onChange((isOn: boolean) => {
          onChange(isOn)
        })
    }
    .width('100%')
    .height(44)
    .alignItems(VerticalAlign.Center)
  }

  private shouldShowRawKeyCaption(label: string): boolean {
    return this.resolveKnownArgumentLabel(label) === ''
  }

  private resolveKnownArgumentLabel(label: string): string {
    switch (label) {
      case 'days_before':
      case 'daysBefore':
        return pickLocalizedText('向前天数', 'Days Back')
      case 'days_after':
      case 'daysAfter':
        return pickLocalizedText('向后天数', 'Days Ahead')
      case 'limit':
      case 'max_results':
        return pickLocalizedText('数量上限', 'Limit')
      case 'include_description':
      case 'includeDescription':
        return pickLocalizedText('包含备注', 'Include Notes')
      case 'include_location':
      case 'includeLocation':
        return pickLocalizedText('包含地点', 'Include Location')
      case 'title':
      case 'name':
        return pickLocalizedText('名称', 'Title')
      case 'kind':
        return pickLocalizedText('任务类型', 'Type')
      case 'instruction':
        return pickLocalizedText('关照要求', 'Instructions')
      case 'note':
      case 'description':
        return pickLocalizedText('说明', 'Notes')
      case 'capabilities':
        return pickLocalizedText('授权范围', 'Permissions')
      case 'search_query':
        return pickLocalizedText('检索关键词', 'Search Query')
      case 'watch_interval_minutes':
        return pickLocalizedText('巡检间隔', 'Patrol Interval')
      case 'watch_criteria':
        return pickLocalizedText('提醒条件', 'Alert Condition')
      case 'pre_prepare':
        return pickLocalizedText('提前静默备稿', 'Pre-prepare Draft')
      case 'max_output_tokens':
        return pickLocalizedText('输出上限', 'Output Cap')
      case 'schedule':
      case 'trigger':
      case 'repeat':
        return pickLocalizedText('时间安排', 'Schedule')
      case 'hour':
        return pickLocalizedText('小时', 'Hour')
      case 'minute':
        return pickLocalizedText('分钟', 'Minute')
      case 'time':
        return pickLocalizedText('时间', 'Time')
      case 'date':
      case 'once_date':
        return pickLocalizedText('日期', 'Date')
      case 'weekday':
        return pickLocalizedText('星期', 'Weekday')
      case 'day_of_month':
        return pickLocalizedText('每月日期', 'Day of Month')
      case 'duration_minutes':
      case 'countdown_minutes':
      case 'minutes':
      case 'duration':
        return pickLocalizedText('倒计时时长', 'Duration')
      case 'ring_alert':
      case 'ring':
        return pickLocalizedText('提醒方式', 'Alert Style')
      case 'hide_on_lock_screen':
      case 'hide_content':
        return pickLocalizedText('锁屏隐藏', 'Lock Screen Privacy')
      case 'start_time':
      case 'startTime':
        return pickLocalizedText('开始时间', 'Start Time')
      case 'end_time':
      case 'endTime':
        return pickLocalizedText('结束时间', 'End Time')
      case 'all_day':
      case 'allDay':
        return pickLocalizedText('全天事件', 'All Day')
      case 'location':
      case 'address':
        return pickLocalizedText('地点', 'Location')
      case 'reminder_minutes_before':
      case 'reminderMinutesBefore':
        return pickLocalizedText('提前提醒', 'Reminder')
      case 'to':
      case 'recipient':
      case 'recipients':
        return pickLocalizedText('收件人', 'To')
      case 'cc':
        return pickLocalizedText('抄送', 'CC')
      case 'bcc':
        return pickLocalizedText('密送', 'BCC')
      case 'subject':
        return pickLocalizedText('邮件主题', 'Subject')
      case 'body':
      case 'content':
      case 'text':
        return pickLocalizedText('内容', 'Content')
      case 'folder':
      case 'mailbox':
        return pickLocalizedText('文件夹', 'Folder')
      case 'unread_only':
        return pickLocalizedText('仅未读', 'Unread Only')
      case 'origin':
      case 'from':
        return pickLocalizedText('出发地', 'Origin')
      case 'destination':
      case 'dest':
        return pickLocalizedText('目的地', 'Destination')
      case 'mode':
        return this.normalizedToolId === 'ditto_create_reminder'
          ? pickLocalizedText('任务类型', 'Type')
          : pickLocalizedText('出行方式', 'Mode')
      case 'travel_mode':
        return pickLocalizedText('出行方式', 'Mode')
      case 'city':
        return pickLocalizedText('城市', 'City')
      case 'action':
        return pickLocalizedText('操作', 'Action')
      case 'query':
      case 'q':
      case 'keywords':
      case 'keyword':
        return pickLocalizedText('搜索内容', 'Query')
      case 'url':
        return pickLocalizedText('链接', 'URL')
      case 'selector':
      case 'ref':
        return pickLocalizedText('目标元素', 'Target')
      case 'page':
        return pickLocalizedText('页码', 'Page')
      case 'command':
        return pickLocalizedText('终端命令', 'Command')
      case 'reason':
        return pickLocalizedText('申请用途', 'Reason')
      case 'request_full_access':
        return pickLocalizedText('申请联网权限', 'Network Access')
      default:
        return ''
    }
  }

  private resolveArgumentDisplayLabel(label: string): string {
    const known = this.resolveKnownArgumentLabel(label)
    return known !== '' ? known : pickLocalizedText('参数', 'Argument')
  }

  private formatArgumentDisplayValue(label: string, rawValue: string): string {
    const trimmed = rawValue.trim()
    const lower = trimmed.toLowerCase()
    if (label === 'mode' || label === 'kind') {
      if (lower === 'ai_task' || lower === 'ai' || lower === 'routine' || lower === 'ai关照' || lower === 'ai 关照') {
        return pickLocalizedText('AI 关照', 'AI Routine')
      }
      if (lower === 'reminder' || lower === 'simple_reminder' || lower === '简单提醒' || lower === '普通提醒') {
        return pickLocalizedText('简单提醒', 'Reminder')
      }
      if (lower === 'countdown' || lower === 'timer' || lower === '倒计时') {
        return pickLocalizedText('倒计时', 'Timer')
      }
    }
    if (label === 'schedule' || label === 'trigger' || label === 'repeat') {
      if (lower === 'watch' || lower === 'monitor' || lower === '持续跟进' || lower === '持续关注') {
        return pickLocalizedText('持续跟进', 'Continuous Watch')
      }
      if (lower === 'on_open' || lower === 'open' || lower === '打开应用' || lower === '每次打开') {
        return pickLocalizedText('每次打开 XCube 时', 'On App Open')
      }
      if (lower === 'on_knowledge' || lower === 'knowledge' || lower === '知识库更新') {
        return pickLocalizedText('知识库导入新文档时', 'On New Knowledge Doc')
      }
      if (lower === 'countdown' || lower === 'timer' || lower === '倒计时') {
        return pickLocalizedText('倒计时', 'Countdown')
      }
      if (lower === 'once' || lower === 'single' || lower === 'one_time' || lower === '仅一次') {
        return pickLocalizedText('仅一次', 'Once')
      }
      if (lower === 'daily' || lower === '每天') {
        return pickLocalizedText('每天', 'Daily')
      }
      if (lower === 'workdays' || lower === 'weekdays' || lower === '工作日') {
        return pickLocalizedText('工作日', 'Workdays')
      }
      if (lower === 'weekly' || lower === '每周') {
        return pickLocalizedText('每周', 'Weekly')
      }
      if (lower === 'monthly' || lower === '每月') {
        return pickLocalizedText('每月', 'Monthly')
      }
    }
    if (label === 'ring_alert' || label === 'ring') {
      if (lower === 'true') {
        return pickLocalizedText('响铃提醒', 'Ring Alert')
      }
      if (lower === 'false') {
        return pickLocalizedText('普通通知', 'Notification')
      }
    }
    if (label === 'weekday') {
      const zhDays = ['', '周一', '周二', '周三', '周四', '周五', '周六', '周日']
      const enDays = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
      const idx = Number(trimmed)
      if (Number.isInteger(idx) && idx >= 1 && idx <= 7) {
        return pickLocalizedText(zhDays[idx], enDays[idx])
      }
    }
    if (label === 'hour') {
      const h = Number(trimmed)
      if (Number.isInteger(h) && h >= 0 && h <= 23) {
        return pickLocalizedText(`${h < 10 ? '0' + h : h} 时`, `${h < 10 ? '0' + h : h}h`)
      }
    }
    if (label === 'minute') {
      const m = Number(trimmed)
      if (Number.isInteger(m) && m >= 0 && m <= 59) {
        return pickLocalizedText(`${m < 10 ? '0' + m : m} 分`, `${m < 10 ? '0' + m : m}m`)
      }
    }
    if (label === 'day_of_month') {
      const d = Number(trimmed)
      if (Number.isInteger(d) && d >= 1 && d <= 31) {
        return pickLocalizedText(`每月 ${d} 日`, `Day ${d}`)
      }
    }
    if (label === 'duration_minutes' || label === 'countdown_minutes' || label === 'minutes' || label === 'duration') {
      const mins = Number(trimmed)
      if (Number.isFinite(mins) && mins > 0) {
        return pickLocalizedText(`${Math.round(mins)} 分钟`, `${Math.round(mins)} min`)
      }
    }
    if (label === 'watch_interval_minutes') {
      const mins = Math.round(Number(trimmed))
      if (Number.isFinite(mins) && mins > 0) {
        if (mins < 60) {
          return pickLocalizedText(`每 ${mins} 分钟`, `Every ${mins}m`)
        }
        const hrs = Math.floor(mins / 60)
        const rem = mins % 60
        if (rem === 0) {
          return pickLocalizedText(`每 ${hrs} 小时`, `Every ${hrs}h`)
        }
        return pickLocalizedText(`每 ${hrs} 小时 ${rem} 分`, `Every ${hrs}h ${rem}m`)
      }
    }
    if (label === 'max_output_tokens') {
      const n = Number(trimmed)
      if (Number.isFinite(n) && n > 0) {
        return `${Math.round(n)} tokens`
      }
    }
    if (label === 'capabilities') {
      const tokens = trimmed.replace(/[\[\]"']/g, '').split(/[,，、\s]+/).filter((t: string) => t.trim() !== '')
      if (tokens.length > 0) {
        const mapped = tokens.map((token: string): string => {
          const t = token.trim().toLowerCase()
          if (t === 'web') return pickLocalizedText('公开联网', 'Public Web')
          if (t === 'email') return pickLocalizedText('邮件(只读)', 'Email (read-only)')
          if (t === 'calendar') return pickLocalizedText('日程(只读)', 'Calendar (read-only)')
          if (t === 'knowledge') return pickLocalizedText('知识库(只读)', 'Knowledge (read-only)')
          if (t === 'conversations') return pickLocalizedText('最近对话(只读)', 'Chats (read-only)')
          return token.trim()
        })
        return mapped.join(' · ')
      }
    }
    if (label === 'pre_prepare') {
      if (lower === 'true') {
        return pickLocalizedText('开启（届前自动修订）', 'On (auto-refresh)')
      }
      if (lower === 'false') {
        return pickLocalizedText('关闭', 'Off')
      }
    }
    if (lower === 'true') {
      return pickLocalizedText('是', 'Yes')
    }
    if (lower === 'false') {
      return pickLocalizedText('否', 'No')
    }
    return trimmed
  }
}
