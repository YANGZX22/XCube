import { createAppImmersiveMaterial, createInteractiveControlMaterial } from '../utils/AppMaterial'
import { ImmersiveFieldSurface } from './ImmersiveFieldSurface'
import { ImmersiveButtonSurface } from './ImmersiveButtonSurface'
import { FileIcon } from './FileIcon'
import { ImmersiveListSurface, LIST_MATERIAL_CARD_RADIUS } from './ImmersiveListSurface'
import { getBlurBottomShadow } from '../utils/BlurShadowUtils'
import { uiMaterial } from '@kit.ArkUI'
import { WrappedMaterialModifier } from '../utils/WrappedMaterialSupport'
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
import { ImmersiveSheetHeader } from './ImmersiveSheetHeader'

@ComponentV2
export struct EmailKnowledgeCategory {
  @Require @Param buttonWidth: number = 0
  @Param knowledgeWorking: boolean = false
  @Event onImported: () => void = (): void => {}
  @Local account: EmailAccountConfig = new EmailAccountConfig()
  @Local messages: EmailMessageSummary[] = []
  @Local selectedUids: string[] = []
  @Local searchQuery: string = ''
  @Local isWorking: boolean = false
  @Local showSearchSheet: boolean = false
  @Local showPreviewSheet: boolean = false
  @Local previewLoading: boolean = false
  @Local previewMessage: EmailMessageDetail = new EmailMessageDetail()
  @Local previewError: string = ''
  private service: EmailService = ServiceRegistry.email()

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private getSearchSheetMaterial(interactive: boolean = false): uiMaterial.Material | undefined {
    return createAppImmersiveMaterial({
      materialColor: Color.Transparent,
      applyShadow: false,
      interactive: interactive,
      lightEffect: { color: undefined }
    })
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
    try {
      const request = new EmailListRequest()
      request.query = this.searchQuery
      request.sinceDays = 90
      request.limit = 50
      this.messages = [...await this.service.listMessages(request)]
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
      this.showMailSnack(this.errorMessage(error), SnackBarTone.ERROR)
    })
  }

  private async performImportSelected(): Promise<void> {
    this.isWorking = true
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

  @Builder
  private SearchAndSelectionRow() {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.envelope'))
          .fontSize(14)
          .fontColor([this.themePrimary])
        Text(this.account.emailAddress)
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(pickLocalizedText('近 90 天', 'Last 90 days'))
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')
      .padding({ left: 4, right: 4 })

      Row({ space: 6 }) {
        ImmersiveFieldSurface({ cornerRadius: 20, layoutWeightValue: 1 }) {
          Search({
            value: this.searchQuery,
            placeholder: pickLocalizedText('主题、正文或发件人', 'Subject, body, or sender')
          })
            .width('100%')
            .backgroundColor(Color.Transparent)
            .height(40)
            .borderRadius(20)
            .onChange((value: string): void => { this.searchQuery = value })
            .onSubmit((): void => { this.refreshInbox() })
        }

        Stack({ alignContent: Alignment.TopStart }) {
          ImmersiveButtonSurface({
            materialFactory: () => (this.getSearchSheetMaterial(!this.isWorking)),
            cornerRadius: undefined
          }) {
            Button({ type: ButtonType.Circle, stateEffect: false }) {
              if (this.isWorking) {
                LoadingProgress().width(17).height(17).color(this.themePrimary)
              } else {
                SymbolGlyph($r('sys.symbol.doc_plaintext_and_envelope_open'))
                  .fontSize(17)
                  .fontColor([this.themePrimary])
              }
            }
            .width(36)
            .height(36)
            .padding(0)
            .backgroundColor(Color.Transparent)
            .enabled(!this.isWorking)
            .onClick(() => this.refreshInbox())
          }
        }
        .width(36)
        .height(36)
        .enabled(!this.isWorking)
        .clip(false)
      }
      .width('100%')

      if (this.messages.length > 0) {
        Row() {
          Text(pickLocalizedText(`${this.messages.length} 封 · 已选 ${this.selectedUids.length} 封`,
            `${this.messages.length} messages · ${this.selectedUids.length} selected`))
            .fontSize(11)
            .fontColor(this.selectedUids.length > 0 ? this.themePrimary : $r('app.color.text_tertiary'))
          Blank()
          Button(this.selectedUids.length === this.messages.length
            ? pickLocalizedText('取消全选', 'Clear all') : pickLocalizedText('全选', 'Select all'))
            .height(28)
            .padding({ left: 10, right: 10 })
            .fontSize(11)
            .fontColor(this.themePrimary)
            .type(ButtonType.Capsule)
            .stateEffect(false)
            .backgroundColor(Color.Transparent)
            .onClick(() => this.toggleSelectAll())
        }
        .width('100%')
        .height(30)
        .padding({ left: 4, right: 2 })
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 6, bottom: 6 })
  }

  @Builder
  private MessageRow(row: RepeatItem<EmailMessageSummary>) {
    Column() {
      Row({ space: 8 }) {
        Button({ type: ButtonType.Circle, stateEffect: false }) {
          SymbolGlyph(this.isSelected(row.item.uid)
            ? $r('sys.symbol.checkmark_circle_fill')
            : (row.item.unread ? $r('sys.symbol.envelope') : $r('sys.symbol.envelope_open')))
            .fontSize(21)
            .fontColor([this.isSelected(row.item.uid) ? this.themePrimary : $r('app.color.text_tertiary')])
        }
        .width(32).height(32).padding(0).backgroundColor(Color.Transparent)
        .accessibilityText(row.item.subject)
        .accessibilityChecked(this.isSelected(row.item.uid))
        .onClick(() => this.toggleSelected(row.item.uid))

        Column({ space: 4 }) {
          Row({ space: 8 }) {
            if (row.item.unread) {
              Circle().width(6).height(6).fill(this.themePrimary)
            }
            Text(row.item.from).fontSize(12).fontWeight(row.item.unread ? FontWeight.Bold : FontWeight.Medium)
              .fontColor($r('app.color.text_primary')).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            Text(this.formatDate(row.item)).fontSize(10.5).fontColor($r('app.color.text_tertiary'))
          }.width('100%')
          Text(row.item.subject).fontSize(13.5).lineHeight(18)
            .fontWeight(row.item.unread ? FontWeight.Bold : FontWeight.Normal)
            .fontColor($r('app.color.text_primary')).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          Row({ space: 7 }) {
            SymbolGlyph($r('sys.symbol.envelope_open')).fontSize(11)
              .fontColor([$r('app.color.text_tertiary')])
            Text(this.formatSize(row.item.size)).fontSize(10).fontColor($r('app.color.text_tertiary'))
            Blank()
            Text(pickLocalizedText('查看详情', 'Preview'))
              .fontSize(10)
              .fontColor(this.themePrimary)
          }.width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .onClick(() => this.openPreview(row.item))
      }
      .width('100%')
      .padding({ left: 10, right: 12, top: 9, bottom: 9 })

      if (row.index < this.messages.length - 1) {
        Divider()
          .color(getAppUiState().themePrimaryLight)
          .margin({ left: 50, right: 12 })
      }
    }
    .width('100%')
    .backgroundColor(Color.Transparent)
  }

  @Builder
  private PreviewSheetContent() {
    Column() {
      ImmersiveSheetHeader({
        title: this.previewMessage.subject || pickLocalizedText('邮件预览', 'Email Preview'),
        onLeadingClick: (): void => { this.showPreviewSheet = false }
      })
      if (this.previewLoading) {
        Column() { LoadingProgress().width(30).height(30).color(this.themePrimary) }
          .width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
      } else if (this.previewError !== '') {
        Text(this.previewError).fontSize(14).fontColor($r('app.color.status_error'))
          .padding(24).layoutWeight(1).width('100%')
      } else {
        Scroll() {
          Column({ space: 8 }) {
            ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
              Column() {
                Column({ space: 5 }) {
                  Row({ space: 8 }) {
                    SymbolGlyph($r('sys.symbol.envelope')).fontSize(16).fontColor([this.themePrimary])
                    Text(this.previewMessage.from).fontSize(13).fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_primary')).width('100%').layoutWeight(1)
                  }.width('100%')
                  Text(this.previewMessage.date).fontSize(11).fontColor($r('app.color.text_tertiary')).width('100%')
                  if (this.previewMessage.to !== '') {
                    Text(pickLocalizedText(`收件人：${this.previewMessage.to}`, `To: ${this.previewMessage.to}`))
                      .fontSize(11).fontColor($r('app.color.text_secondary')).width('100%')
                  }
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 11, bottom: 10 })

                Divider().color(getAppUiState().themePrimaryLight).margin({ left: 12, right: 12 })

                Column({ space: 6 }) {
                  Text(pickLocalizedText('邮件正文', 'Message'))
                    .fontSize(12)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.text_secondary'))
                    .width('100%')
                  Text(this.previewMessage.bodyText || pickLocalizedText('(无可解析正文)', '(No readable body)'))
                    .fontSize(14).lineHeight(21).fontColor($r('app.color.text_primary')).width('100%')
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 10, bottom: 12 })
              }
              .width('100%')
              .borderRadius(LIST_MATERIAL_CARD_RADIUS)
              .backgroundColor(Color.Transparent)
            }

            if (this.previewMessage.attachments.length > 0) {
              ImmersiveListSurface({ isImmersive: true, cornerRadius: LIST_MATERIAL_CARD_RADIUS }) {
                Column() {
                  Text(pickLocalizedText('附件与内嵌图片', 'Attachments and Inline Images'))
                    .fontSize(12).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_secondary'))
                    .width('100%').padding({ left: 12, right: 12, top: 11, bottom: 7 })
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
                          Text(item.name).fontSize(13).fontColor($r('app.color.text_primary')).maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                          Text(`${item.mimeType} · ${this.formatSize(item.bytes.byteLength)}`)
                            .fontSize(10).fontColor($r('app.color.text_tertiary')).width('100%')
                        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                      }
                      .width('100%')
                      .padding({ left: 12, right: 12, top: 9, bottom: 9 })
                      if (index < this.previewMessage.attachments.length - 1) {
                        Divider().color(getAppUiState().themePrimaryLight).margin({ left: 40, right: 12 })
                      }
                    }
                    .width('100%')
                  }, (item: EmailAttachmentPart, index: number): string => `${item.name}_${index}`)
                }
                .width('100%')
                .borderRadius(LIST_MATERIAL_CARD_RADIUS)
                .backgroundColor(Color.Transparent)
              }
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 6, bottom: 16 })
          .alignItems(HorizontalAlign.Start)
        }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
      }
    }
    .width('100%').height('100%').backgroundColor(Color.Transparent)
  }

  @Builder
  private SearchSheetContent() {
    Column() {
      ImmersiveSheetHeader({
        title: pickLocalizedText('搜索并导入邮件', 'Search and Import Email'),
        showTrailing: this.messages.length > 0,
        trailingColor: this.selectedUids.length > 0 ? this.themePrimary : $r('app.color.text_tertiary'),
        trailingButtonEnabled: !this.isWorking && this.selectedUids.length > 0,
        trailingLoading: this.isWorking && this.selectedUids.length > 0,
        onTrailingClick: (): void => { this.importSelected() },
        onLeadingClick: (): void => { this.showSearchSheet = false }
      })

      this.SearchAndSelectionRow()

      List() {
        if (this.isWorking && this.messages.length === 0) {
          ListItem() {
            Column({ space: 10 }) {
              LoadingProgress().width(30).height(30).color(this.themePrimary)
              Text(pickLocalizedText('正在连接邮箱并搜索…', 'Connecting to your mailbox…'))
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            }
            .width('100%')
            .height(160)
            .justifyContent(FlexAlign.Center)
          }
        } else if (this.messages.length === 0) {
          ListItem() {
            Column({ space: 9 }) {
              SymbolGlyph($r('sys.symbol.doc_plaintext_and_envelope_open'))
                .fontSize(42)
                .fontColor([$r('app.color.text_tertiary')])
              Text(pickLocalizedText('搜索邮箱中的知识', 'Find knowledge in your mailbox'))
                .fontSize(15)
                .fontColor($r('app.color.text_secondary'))
              Text(pickLocalizedText('可按主题、正文或发件人搜索近 90 天邮件，预览后再选择导入。',
                'Search the last 90 days by subject, body, or sender. Preview messages before importing.'))
                .fontSize(11)
                .lineHeight(17)
                .fontColor($r('app.color.text_tertiary'))
                .textAlign(TextAlign.Center)
                .constraintSize({ maxWidth: 300 })
            }
            .width('100%')
            .height(180)
            .padding({ left: 20, right: 20 })
            .justifyContent(FlexAlign.Center)
          }
        } else {
          ListItemGroup() {
            Repeat<EmailMessageSummary>(this.messages)
              .each((row: RepeatItem<EmailMessageSummary>) => {
                ListItem({ style: ListItemStyle.NONE }) { this.MessageRow(row) }
              })
              .key((message: EmailMessageSummary): string => message.uid)
              .virtualScroll()
          }
          .divider(null)
          .margin({ left: 16, right: 16, top: 4, bottom: 8 })
          .borderRadius(16)
          .backgroundColor(Color.Transparent)
          .border({ width: 1, color: getAppUiState().themePrimaryLight })
          .backdropBlur(24)
          .shadow(getBlurBottomShadow())
        }
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ bottom: 12 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    .bindSheet($$this.showPreviewSheet, this.PreviewSheetContent(), {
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
    })
  }

  build() {
    Button({ type: ButtonType.Capsule }) {
      Row({ space: 4 }) {
        if (this.isWorking) {
          LoadingProgress().width(16).height(16).color(this.themePrimary)
        } else {
          SymbolGlyph($r('sys.symbol.envelope')).fontSize(16).fontColor([this.themePrimary])
        }
        Text($r('app.string.knowledge_import_email'))
          .fontSize(13)
          .minFontSize(10)
          .maxFontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themePrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
    }
    .width(this.buttonWidth)
    .height('100%')
    .padding({ left: 4, right: 4 })
    .accessibilityText($r('app.string.knowledge_import_email'))
    .backgroundColor(Color.Transparent)
    .attributeModifier(new WrappedMaterialModifier(createInteractiveControlMaterial(), true))
    .enabled(!this.isWorking && !this.knowledgeWorking)
    .onClick((): void => this.openSearchSheet())
    .bindSheet($$this.showSearchSheet, this.SearchSheetContent(), {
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
    })
  }
}
