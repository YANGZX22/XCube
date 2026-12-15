import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { AdaptiveBindSheetSize, withAdaptiveSheetOptions } from '../utils/AdaptiveSheetOptions'
import { ImmersiveFieldSurface } from './ImmersiveFieldSurface'
import { ImmersiveButtonSurface } from './ImmersiveButtonSurface'
import { FileIcon } from './FileIcon'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from './ImmersiveListSurface'
import { ModelListMaterialHost } from './ModelListMaterialHost'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { uiMaterial } from '@kit.ArkUI'
import {
  EmailAccountConfig,
  EmailAttachmentPart,
  EmailImportResult,
  EmailListRequest,
  EmailMessageDetail,
  EmailMessageSummary
} from '../models/EmailModels'
import { EmailService } from '../services/EmailService'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { getAppUiState } from '../state/AppUiState'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { showSnackBar, SnackBarDisplayOptions, SnackBarTone } from '../utils/ToastUtil'
import { HDS_SHEET_CONTENT_TOP_PADDING, HdsSheetContainer } from './HdsSheetContainer'

const EMAIL_RANGE_OPTIONS: number[] = [7, 30, 90]

@ComponentV2
export struct EmailKnowledgeCategory {
  @Param openRequestTick: number = 0
  @Param knowledgeWorking: boolean = false
  @Event onImported: () => void = (): void => {}
  @Local account: EmailAccountConfig = new EmailAccountConfig()
  @Local messages: EmailMessageSummary[] = []
  @Local selectedUids: string[] = []
  @Local searchQuery: string = ''
  @Local sinceDays: number = 90
  @Local hasSearched: boolean = false
  @Local isWorking: boolean = false
  @Local isImporting: boolean = false
  @Local showSearchSheet: boolean = false
  @Local showPreviewSheet: boolean = false
  @Local previewLoading: boolean = false
  @Local previewMessage: EmailMessageDetail = new EmailMessageDetail()
  @Local previewError: string = ''
  private service: EmailService = ServiceRegistry.email()
  private handledOpenRequestTick: number = 0

  aboutToAppear(): void {
    this.handledOpenRequestTick = this.openRequestTick
  }

  @Monitor('openRequestTick')
  onOpenRequestTickMonitor(): void {
    if (this.openRequestTick <= 0 || this.openRequestTick === this.handledOpenRequestTick) {
      return
    }
    this.handledOpenRequestTick = this.openRequestTick
    this.openSearchSheet()
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get neutralDividerColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  private getRangeLabel(days: number): string {
    return pickLocalizedText(`近 ${days} 天`, `${days}d`)
  }

  private getSearchSheetMaterial(interactive: boolean = false): uiMaterial.Material | undefined {
    return createAppImmersiveMaterial({
      materialColor: Color.Transparent,
      applyShadow: false,
      interactive: interactive,
      lightEffect: { color: undefined }
    })
  }

  private selectSinceDays(days: number): void {
    if (this.isWorking || this.sinceDays === days) {
      return
    }
    this.sinceDays = days
    if (this.hasSearched || this.messages.length > 0) {
      this.refreshInbox()
    }
  }

  private refreshInbox(): void {
    if (this.isWorking) {
      return
    }
    this.service.loadConfig()
      .then((config: EmailAccountConfig): void => {
        this.account = config
        if (!config.configured) {
          this.showMailSnack(
            pickLocalizedText('请先在设置 → 工具 → 邮件中完成授权',
              'Authorize a mailbox under Settings → Tools → Email first.')
          )
          return
        }
        this.performRefreshInbox().catch((error: Object): void => {
          this.isWorking = false
          this.showMailSnack(this.errorMessage(error), SnackBarTone.ERROR)
        })
      })
      .catch((error: Object): void => {
        this.showMailSnack(this.errorMessage(error), SnackBarTone.ERROR)
      })
  }

  private openSearchSheet(): void {
    if (this.isWorking || this.knowledgeWorking) {
      return
    }
    this.isWorking = true
    this.service.loadConfig()
      .then((config: EmailAccountConfig): void => {
        this.account = config
        if (!config.configured) {
          this.showMailSnack(
            pickLocalizedText('请先在设置 → 工具 → 邮件中完成授权',
              'Authorize a mailbox under Settings → Tools → Email first.')
          )
          return
        }
        this.showSearchSheet = true
      })
      .catch((error: Object): void => {
        this.showMailSnack(this.errorMessage(error), SnackBarTone.ERROR)
      })
      .finally((): void => { this.isWorking = false })
  }

  private async performRefreshInbox(): Promise<void> {
    this.isWorking = true
    this.isImporting = false
    try {
      const request = new EmailListRequest()
      request.query = this.searchQuery
      request.sinceDays = this.sinceDays
      request.limit = 50
      this.messages = [...await this.service.listMessages(request)]
      this.hasSearched = true
      this.selectedUids = []
      if (this.messages.length === 0) {
        this.showMailSnack(pickLocalizedText('没有找到匹配邮件', 'No matching email found'))
      }
    } finally {
      this.isWorking = false
    }
  }

  private isSelected(uid: string): boolean {
    return this.selectedUids.includes(uid)
  }

  private toggleSelected(uid: string): void {
    const next = [...this.selectedUids]
    const index = next.indexOf(uid)
    if (index >= 0) {
      next.splice(index, 1)
    } else {
      next.push(uid)
    }
    this.selectedUids = next
  }

  private toggleSelectAll(): void {
    if (this.messages.length > 0 && this.selectedUids.length === this.messages.length) {
      this.selectedUids = []
      return
    }
    this.selectedUids = this.messages.map((message: EmailMessageSummary): string => message.uid)
  }

  private importSelected(): void {
    if (this.isWorking || this.selectedUids.length === 0) {
      return
    }
    this.performImportSelected().catch((error: Object): void => {
      this.isWorking = false
      this.isImporting = false
      this.showMailSnack(this.errorMessage(error), SnackBarTone.ERROR)
    })
  }

  private async performImportSelected(): Promise<void> {
    this.isWorking = true
    this.isImporting = true
    try {
      const result: EmailImportResult = await this.service.importMessagesToKnowledge(this.selectedUids)
      if (result.importedDocuments > 0) {
        this.selectedUids = []
        this.onImported()
      }
      if (result.ok && result.failedParts === 0) {
        this.showSearchSheet = false
      }
      const tone = result.failedParts > 0 ? SnackBarTone.ERROR :
        (result.ok ? SnackBarTone.SUCCESS : SnackBarTone.ERROR)
      this.showMailSnack(result.message, tone, 5200)
    } finally {
      this.isWorking = false
      this.isImporting = false
    }
  }

  private openPreview(message: EmailMessageSummary): void {
    if (this.previewLoading) {
      return
    }
    this.previewMessage = new EmailMessageDetail(message.uid)
    this.previewMessage.subject = message.subject
    this.previewMessage.from = message.from
    this.previewMessage.date = message.date
    this.previewError = ''
    this.previewLoading = true
    this.showPreviewSheet = true
    this.service.fetchMessage(message.uid)
      .then((detail: EmailMessageDetail): void => {
        if (this.previewMessage.uid === detail.uid) {
          this.previewMessage = detail
          this.previewLoading = false
        }
      })
      .catch((error: Object): void => {
        this.previewError = this.errorMessage(error)
        this.previewLoading = false
      })
  }

  private formatDate(message: EmailMessageSummary): string {
    if (message.timestamp <= 0) {
      return message.date
    }
    const date = new Date(message.timestamp)
    const now = new Date()
    if (date.getFullYear() === now.getFullYear() && date.getMonth() === now.getMonth() &&
      date.getDate() === now.getDate()) {
      return `${date.getHours().toString().padStart(2, '0')}:${date.getMinutes().toString().padStart(2, '0')}`
    }
    return `${date.getMonth() + 1}/${date.getDate()}`
  }

  private formatSize(bytes: number): string {
    if (bytes < 1024) {
      return `${bytes} B`
    }
    if (bytes < 1024 * 1024) {
      return `${(bytes / 1024).toFixed(1)} KB`
    }
    return `${(bytes / (1024 * 1024)).toFixed(1)} MB`
  }

  private errorMessage(error: Object): string {
    return error instanceof Error && error.message.trim() !== ''
      ? error.message
      : pickLocalizedText('邮件操作失败', 'Email operation failed')
  }

  private showMailSnack(message: string | Resource, tone: SnackBarTone = SnackBarTone.DEFAULT,
    duration: number = 3000): void {
    const options = new SnackBarDisplayOptions()
    options.message = message
    options.duration = duration
    options.tone = tone
    showSnackBar(this.getUIContext(), options)
  }

  private getActiveChipBackground(active: boolean): ResourceColor {
    return active ? withColorAlpha(this.themePrimary, this.isDarkMode ? '33' : '1F') : Color.Transparent
  }

  private getActiveChipBorderColor(active: boolean): ResourceColor {
    return active ? withColorAlpha(this.themePrimary, this.isDarkMode ? '70' : '4D') : Color.Transparent
  }

  @Builder
  private RangeChip(days: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      ImmersiveButtonSurface({
        materialFactory: () => this.getSearchSheetMaterial(!this.isWorking),
        fallbackShadow: false,
        cornerRadius: 14
      }) {
        Button({ type: ButtonType.Capsule, stateEffect: false }) {
          Text(this.getRangeLabel(days))
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.sinceDays === days ? this.themePrimary : $r('app.color.text_secondary'))
            .animation({ duration: 220, curve: Curve.EaseOut })
        }
        .height(28)
        .padding({ left: 10, right: 10 })
        .backgroundColor(this.getActiveChipBackground(this.sinceDays === days))
        .borderRadius(14)
        .border({
          width: 0.8,
          color: this.getActiveChipBorderColor(this.sinceDays === days)
        })
        .animation({ duration: 220, curve: Curve.EaseOut })
        .enabled(!this.isWorking)
        .onClick(() => this.selectSinceDays(days))
      }
    }
    .height(28)
    .clip(false)
  }

  @Builder
  private SearchControlsHeader() {
    Column({ space: 8 }) {
      // 搜索输入框 + 明确胶囊搜索按钮
      Row({ space: 8 }) {
        ImmersiveFieldSurface({ cornerRadius: 20, layoutWeightValue: 1 }) {
          Row() {
            Search({
              value: this.searchQuery,
              placeholder: pickLocalizedText('搜索主题、正文或发件人', 'Search subject, body, or sender')
            })
              .layoutWeight(1)
              .height(40)
              .margin(0)
              .textFont({ size: 14 })
              .placeholderFont({ size: 14 })
              .backgroundColor(Color.Transparent)
              .borderRadius(20)
              .onChange((value: string): void => { this.searchQuery = value })
              .onSubmit((): void => { this.refreshInbox() })
          }
          .width('100%')
          .height(40)
          .alignItems(VerticalAlign.Center)
        }

        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          Row({ space: 5 }) {
            if (this.isWorking && !this.isImporting) {
              LoadingProgress().width(14).height(14).color(Color.White)
            } else {
              SymbolGlyph($r('sys.symbol.magnifyingglass'))
                .fontSize(14)
                .fontColor([Color.White])
            }
            Text(pickLocalizedText('搜索', 'Search'))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .alignItems(VerticalAlign.Center)
        }
        .height(40)
        .padding({ left: 14, right: 14 })
        .backgroundColor(this.themePrimary)
        .enabled(!this.isWorking)
        .opacity(this.isWorking ? 0.65 : 1)
        .onClick(() => this.refreshInbox())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 邮箱账号 + 时间范围快捷胶囊
      Row({ space: 8 }) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.envelope'))
            .fontSize(13)
            .fontColor([this.themePrimary])
          Text(this.account.emailAddress)
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)

        Row({ space: 6 }) {
          ForEach(EMAIL_RANGE_OPTIONS, (days: number) => {
            this.RangeChip(days)
          }, (days: number): string => `range::${days}`)
        }
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 列表结果工具条
      if (this.messages.length > 0) {
        Row({ space: 8 }) {
          Text(this.selectedUids.length > 0
            ? pickLocalizedText(`已选 ${this.selectedUids.length} / ${this.messages.length} 封`,
              `${this.selectedUids.length} of ${this.messages.length} selected`)
            : pickLocalizedText(`找到 ${this.messages.length} 封邮件`,
              `${this.messages.length} emails found`))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.selectedUids.length > 0 ? this.themePrimary : $r('app.color.text_secondary'))
            .fontFeature('tnum')
            .layoutWeight(1)

          Stack({ alignContent: Alignment.TopStart }) {
            ImmersiveButtonSurface({
              materialFactory: () => this.getSearchSheetMaterial(!this.isWorking),
              fallbackShadow: false,
              cornerRadius: 14
            }) {
              Button({ type: ButtonType.Capsule, stateEffect: false }) {
                Row({ space: 4 }) {
                  SymbolGlyph(this.selectedUids.length === this.messages.length
                    ? $r('sys.symbol.checkmark_circle_fill')
                    : $r('sys.symbol.checkmark_circle'))
                    .fontSize(13)
                    .fontColor([this.selectedUids.length === this.messages.length
                      ? this.themePrimary
                      : $r('app.color.text_secondary')])
                    .animation({ duration: 220, curve: Curve.EaseOut })
                  Text(this.selectedUids.length === this.messages.length
                    ? pickLocalizedText('取消全选', 'Clear all')
                    : pickLocalizedText('全选', 'Select all'))
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.selectedUids.length === this.messages.length
                      ? this.themePrimary
                      : $r('app.color.text_secondary'))
                    .animation({ duration: 220, curve: Curve.EaseOut })
                }
                .alignItems(VerticalAlign.Center)
              }
              .height(28)
              .padding({ left: 10, right: 10 })
              .backgroundColor(this.getActiveChipBackground(this.selectedUids.length === this.messages.length))
              .borderRadius(14)
              .border({
                width: 0.8,
                color: this.getActiveChipBorderColor(this.selectedUids.length === this.messages.length)
              })
              .animation({ duration: 220, curve: Curve.EaseOut })
              .enabled(!this.isWorking)
              .onClick(() => this.toggleSelectAll())
            }
          }
          .height(28)
          .clip(false)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4, bottom: 8 })
  }

  @Builder
  private MessageRow(row: RepeatItem<EmailMessageSummary>) {
    Column() {
      Row({ space: 10 }) {
        Button({ type: ButtonType.Circle, stateEffect: false }) {
          SymbolGlyph(this.isSelected(row.item.uid)
            ? $r('sys.symbol.checkmark_circle_fill')
            : $r('sys.symbol.circle'))
            .fontSize(21)
            .fontColor([this.isSelected(row.item.uid) ? this.themePrimary : $r('app.color.text_tertiary')])
        }
        .width(34)
        .height(34)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .enabled(!this.isWorking)
        .accessibilityText(row.item.subject)
        .accessibilityChecked(this.isSelected(row.item.uid))
        .onClick(() => this.toggleSelected(row.item.uid))

        Column({ space: 4 }) {
          Row({ space: 6 }) {
            if (row.item.unread) {
              Circle().width(6).height(6).fill(this.themePrimary)
            }
            Text(row.item.from)
              .fontSize(12.5)
              .fontWeight(row.item.unread ? FontWeight.Bold : FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text(this.formatDate(row.item))
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .fontFeature('tnum')
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text(row.item.subject.trim() !== ''
            ? row.item.subject
            : pickLocalizedText('（无主题）', '(No subject)'))
            .fontSize(14.5)
            .lineHeight(20)
            .fontWeight(row.item.unread || this.isSelected(row.item.uid) ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.isSelected(row.item.uid) ? this.themePrimary : getAppUiState().themeTextPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          Row({ space: 6 }) {
            Text(this.formatSize(row.item.size))
              .fontSize(10.5)
              .fontColor($r('app.color.text_tertiary'))
              .fontFeature('tnum')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor(this.isDarkMode ? '#14FFFFFF' : '#09000000')

            Blank()

            Row({ space: 2 }) {
              Text(pickLocalizedText('预览', 'Preview'))
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.themePrimary)
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(10)
                .fontColor([this.themePrimary])
            }
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .onClick(() => this.openPreview(row.item))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 8, right: 12, top: 10, bottom: 10 })
      .borderRadius(14)
      .backgroundColor(this.isSelected(row.item.uid)
        ? withColorAlpha(this.themePrimary, this.isDarkMode ? '24' : '12')
        : Color.Transparent)
      .border({
        width: this.isSelected(row.item.uid) ? 0.5 : 0,
        color: this.isSelected(row.item.uid)
          ? withColorAlpha(this.themePrimary, this.isDarkMode ? '48' : '2A')
          : Color.Transparent
      })

      if (!this.isSelected(row.item.uid) && row.index < this.messages.length - 1) {
        Divider()
          .strokeWidth(0.5)
          .color(this.neutralDividerColor)
          .margin({ left: 52, right: 12 })
      }
    }
    .width('100%')
    .padding({
      left: 6,
      right: 6,
      top: this.isSelected(row.item.uid) ? 2 : 0,
      bottom: this.isSelected(row.item.uid) ? 2 : 0
    })
  }

  @Builder
  private EmptyOrLoadingState() {
    if (this.isWorking && !this.isImporting) {
      Column({ space: 12 }) {
        LoadingProgress()
          .width(34)
          .height(34)
          .color(this.themePrimary)

        Text(pickLocalizedText('正在连接邮箱并拉取邮件…', 'Connecting to mailbox…'))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(getAppUiState().themeTextPrimary)

        if (this.account.emailAddress !== '') {
          Text(this.account.emailAddress)
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 24, right: 24 })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    } else {
      Column({ space: 10 }) {
        Column() {
          SymbolGlyph(this.hasSearched
            ? $r('sys.symbol.magnifyingglass')
            : $r('sys.symbol.doc_plaintext_and_envelope_open'))
            .fontSize(28)
            .fontColor([this.themePrimary])
        }
        .width(56)
        .height(56)
        .borderRadius(18)
        .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '22' : '12'))
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)

        Text(this.hasSearched
          ? pickLocalizedText('没有找到匹配邮件', 'No matching emails')
          : pickLocalizedText('从邮箱搜索并导入知识', 'Import knowledge from your mailbox'))
          .fontSize(15.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(getAppUiState().themeTextPrimary)
          .margin({ top: 4 })

        Text(this.hasSearched
          ? pickLocalizedText('可尝试调整关键词或切换时间范围后重新搜索。',
            'Try different keywords or expand the date range and search again.')
          : pickLocalizedText(`支持按主题、正文或发件人检索近 ${this.sinceDays} 天邮件，预览正文与附件后再批量导入。`,
            `Search the last ${this.sinceDays} days by subject, body, or sender, then preview and batch import.`))
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)
          .constraintSize({ maxWidth: 290 })

        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(14)
              .fontColor([Color.White])
            Text(this.hasSearched
              ? pickLocalizedText('重新搜索', 'Search again')
              : pickLocalizedText(`加载近 ${this.sinceDays} 天邮件`, `Load last ${this.sinceDays} days`))
              .fontSize(13.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .alignItems(VerticalAlign.Center)
        }
        .height(38)
        .padding({ left: 18, right: 18 })
        .margin({ top: 8 })
        .backgroundColor(this.themePrimary)
        .enabled(!this.isWorking)
        .onClick(() => this.refreshInbox())
      }
      .width('100%')
      .height('100%')
      .padding({ left: 24, right: 24 })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
  }

  @Builder
  private BottomImportBar() {
    if (this.selectedUids.length > 0) {
      Column() {
        ImmersiveListSurface({ isImmersive: true, cornerRadius: 20 }) {
          Row({ space: 10 }) {
            Column({ space: 2 }) {
              Text(pickLocalizedText(`已选 ${this.selectedUids.length} 封邮件`,
                `${this.selectedUids.length} email${this.selectedUids.length > 1 ? 's' : ''} selected`))
                .fontSize(13.5)
                .fontWeight(FontWeight.Bold)
                .fontColor(getAppUiState().themeTextPrimary)
                .fontFeature('tnum')

              Text(pickLocalizedText('正文与支持的附件将导入知识库', 'Body & supported attachments will be imported'))
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Button({ type: ButtonType.Capsule, stateEffect: true }) {
              Row({ space: 6 }) {
                if (this.isImporting) {
                  LoadingProgress().width(15).height(15).color(Color.White)
                } else {
                  SymbolGlyph($r('sys.symbol.plus'))
                    .fontSize(14)
                    .fontColor([Color.White])
                }
                Text(this.isImporting
                  ? pickLocalizedText('导入中…', 'Importing…')
                  : pickLocalizedText('导入知识库', 'Import'))
                  .fontSize(13.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(Color.White)
              }
              .alignItems(VerticalAlign.Center)
            }
            .height(38)
            .padding({ left: 16, right: 16 })
            .backgroundColor(this.themePrimary)
            .enabled(!this.isWorking)
            .onClick(() => this.importSelected())
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ left: 14, right: 12, top: 10, bottom: 10 })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 14 })
    }
  }

  @Builder
  private PreviewSheetContent() {
    HdsSheetContainer({
      title: this.previewMessage.subject || pickLocalizedText('邮件预览', 'Email Preview'),
      showTrailing: this.previewMessage.uid !== '',
      trailingSymbol: this.isSelected(this.previewMessage.uid)
        ? $r('sys.symbol.checkmark_circle_fill')
        : $r('sys.symbol.plus_circle'),
      trailingColor: this.isSelected(this.previewMessage.uid) ? this.themePrimary : $r('app.color.text_primary'),
      trailingLabel: this.isSelected(this.previewMessage.uid)
        ? pickLocalizedText('取消选中', 'Unselect')
        : pickLocalizedText('选中导入', 'Select for import'),
      fillHeight: true,
      overlayTitleBar: true,
      onTrailingClick: (): void => {
        if (this.previewMessage.uid !== '') {
          this.toggleSelected(this.previewMessage.uid)
        }
      },
      onBack: (): void => { this.showPreviewSheet = false }
    }) {
      if (this.previewLoading) {
        Column({ space: 10 }) {
          LoadingProgress().width(32).height(32).color(this.themePrimary)
          Text(pickLocalizedText('正在加载邮件正文…', 'Loading message content…'))
            .fontSize(12.5)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .height('100%')
        .padding({ top: HDS_SHEET_CONTENT_TOP_PADDING })
        .justifyContent(FlexAlign.Center)
      } else if (this.previewError !== '') {
        Column({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
            .fontSize(28)
            .fontColor([$r('app.color.status_error')])
          Text(this.previewError)
            .fontSize(13.5)
            .fontColor($r('app.color.status_error'))
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 24, right: 24, top: HDS_SHEET_CONTENT_TOP_PADDING })
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column({ space: 12 }) {
            ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
              Column() {
                Column({ space: 6 }) {
                  if (this.previewMessage.subject.trim() !== '') {
                    Text(this.previewMessage.subject)
                      .fontSize(16)
                      .fontWeight(FontWeight.Bold)
                      .lineHeight(22)
                      .fontColor(getAppUiState().themeTextPrimary)
                      .width('100%')
                  }

                  Row({ space: 8 }) {
                    Column() {
                      SymbolGlyph($r('sys.symbol.envelope'))
                        .fontSize(14)
                        .fontColor([this.themePrimary])
                    }
                    .width(26)
                    .height(26)
                    .borderRadius(8)
                    .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '22' : '12'))
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)

                    Column({ space: 2 }) {
                      Text(this.previewMessage.from)
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')

                      Text(this.previewMessage.date)
                        .fontSize(11)
                        .fontColor($r('app.color.text_tertiary'))
                        .width('100%')
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)
                  .margin({ top: 2 })

                  if (this.previewMessage.to !== '') {
                    Text(pickLocalizedText(`收件人：${this.previewMessage.to}`, `To: ${this.previewMessage.to}`))
                      .fontSize(11.5)
                      .fontColor($r('app.color.text_secondary'))
                      .width('100%')
                  }
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 14, bottom: 12 })

                Divider().strokeWidth(0.5).color(this.neutralDividerColor).margin({ left: 14, right: 14 })

                Column({ space: 6 }) {
                  Text(this.previewMessage.bodyText !== '' ? this.previewMessage.bodyText
                    : pickLocalizedText('该邮件没有可显示的纯文本正文。', 'This email has no plain text body.'))
                    .fontSize(14)
                    .lineHeight(22)
                    .fontColor($r('app.color.text_primary'))
                    .width('100%')
                    .copyOption(CopyOptions.LocalDevice)
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 12, bottom: 16 })
              }
              .width('100%')
              .borderRadius(LIST_MATERIAL_CARD_RADIUS)
              .backgroundColor(Color.Transparent)
            }

            if (this.previewMessage.attachments.length > 0) {
              ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
                Column() {
                  Row({ space: 6 }) {
                    Text(pickLocalizedText('附件与内嵌图片', 'Attachments & Inline Images'))
                      .fontSize(12.5)
                      .fontWeight(FontWeight.Bold)
                      .fontColor($r('app.color.text_secondary'))
                      .layoutWeight(1)
                    Text(`${this.previewMessage.attachments.length}`)
                      .fontSize(11)
                      .fontColor($r('app.color.text_tertiary'))
                      .fontFeature('tnum')
                  }
                  .width('100%')
                  .padding({ left: 14, right: 14, top: 12, bottom: 8 })

                  ForEach(this.previewMessage.attachments, (item: EmailAttachmentPart, index: number) => {
                    Column() {
                      Row({ space: 10 }) {
                        FileIcon({
                          fileName: item.name,
                          mimeType: item.mimeType,
                          iconSize: 18,
                          tintColor: '#C97936'
                        })
                        Column({ space: 2 }) {
                          Text(item.name)
                            .fontSize(13)
                            .fontColor($r('app.color.text_primary'))
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .width('100%')
                          Text(`${item.mimeType} · ${this.formatSize(item.bytes.byteLength)}`)
                            .fontSize(10.5)
                            .fontColor($r('app.color.text_tertiary'))
                            .width('100%')
                        }
                        .layoutWeight(1)
                        .alignItems(HorizontalAlign.Start)
                      }
                      .width('100%')
                      .padding({ left: 14, right: 14, top: 9, bottom: 9 })

                      if (index < this.previewMessage.attachments.length - 1) {
                        Divider().strokeWidth(0.5).color(this.neutralDividerColor).margin({ left: 42, right: 14 })
                      }
                    }
                    .width('100%')
                  }, (item: EmailAttachmentPart, index: number): string => `${item.name}_${index}`)
                }
                .width('100%')
                .padding({ bottom: 6 })
                .borderRadius(LIST_MATERIAL_CARD_RADIUS)
                .backgroundColor(Color.Transparent)
              }
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: HDS_SHEET_CONTENT_TOP_PADDING, bottom: 28 })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .nestedScroll({
          scrollForward: NestedScrollMode.SELF_ONLY,
          scrollBackward: NestedScrollMode.SELF_ONLY
        })
      }
    }
  }

  @Builder
  private SearchSheetContent() {
    HdsSheetContainer({
      title: pickLocalizedText('导入邮件', 'Import Emails'),
      showTrailing: this.messages.length > 0,
      trailingSymbol: $r('sys.symbol.arrow_clockwise'),
      trailingColor: this.themePrimary,
      trailingEnabled: !this.isWorking,
      trailingLoading: this.isWorking && !this.isImporting,
      trailingLabel: pickLocalizedText('刷新邮件', 'Refresh emails'),
      fillHeight: true,
      onTrailingClick: (): void => { this.refreshInbox() },
      onBack: (): void => { this.showSearchSheet = false }
    }) {
      Column() {
        this.SearchControlsHeader()

        ModelListMaterialHost({ useMaterial: true }) {
          if (this.messages.length === 0) {
            this.EmptyOrLoadingState()
          } else {
            List() {
              ListItem() {
                Column().height(6)
              }

              Repeat<EmailMessageSummary>(this.messages)
                .each((row: RepeatItem<EmailMessageSummary>) => {
                  ListItem({ style: ListItemStyle.NONE }) {
                    this.MessageRow(row)
                  }
                })
                .key((message: EmailMessageSummary): string => message.uid)
                .virtualScroll()

              ListItem() {
                Column().height(12)
              }
            }
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
            .nestedScroll({
              scrollForward: NestedScrollMode.SELF_ONLY,
              scrollBackward: NestedScrollMode.SELF_ONLY
            })
          }
        }

        this.BottomImportBar()
      }
      .width('100%')
      .height('100%')
      .bindSheet($$this.showPreviewSheet, this.PreviewSheetContent(), withAdaptiveSheetOptions({
        height: SheetSize.LARGE,
        detents: [SheetSize.LARGE],
        dragBar: true,
        showClose: false,
        backgroundColor: Color.Transparent,
        systemMaterial: createAppImmersiveMaterial(),
        preferType: SheetType.BOTTOM,
        onDisappear: (): void => {
          this.previewLoading = false
          this.previewError = ''
        }
      }, AdaptiveBindSheetSize.WIDE))
    }
  }

  build() {
    Column()
      .width(0)
      .height(0)
      .bindSheet($$this.showSearchSheet, this.SearchSheetContent(), withAdaptiveSheetOptions({
        height: SheetSize.LARGE,
        detents: [SheetSize.LARGE],
        dragBar: true,
        showClose: false,
        backgroundColor: Color.Transparent,
        systemMaterial: createAppImmersiveMaterial(),
        preferType: SheetType.BOTTOM,
        onDisappear: (): void => {
          this.showPreviewSheet = false
          this.previewLoading = false
          this.previewError = ''
        }
      }, AdaptiveBindSheetSize.STANDARD))
  }
}
