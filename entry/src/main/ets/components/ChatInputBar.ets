import { getSkillService } from '../services/SkillService'
import { SlashSkillReference, splitSkillReference } from '../utils/SlashCommandUtils'
import { ImmersiveInputSurface } from './ImmersiveInputSurface'
import { AttachmentPicker } from './AttachmentPicker'
import { InteractiveMaterialButton } from './InteractiveMaterialButton'
import { InteractiveMaterialRow } from './InteractiveMaterialRow'
import { getModelIconPath, buildIconResourcePath } from '../utils/ProviderIconUtils'
import { FileIcon } from './FileIcon'
import { formatLocalizedCount, pickLocalizedText } from '../utils/LocalizedTextUtils'
import {
  CHAT_ANNOTATION_BAR_HEIGHT_VP, CHAT_ANNOTATION_CHIP_HEIGHT_VP, CHAT_ANNOTATION_GAP_VP, CHAT_ATTACHMENT_PREVIEW_HEIGHT_VP
} from '../config/ChatLayout'
import { MessageAttachment, AttachmentType } from '../models/ChatModels'
import {
  BaseItemInfo,
  PhotoSource,
  RecentPhotoComponent,
  RecentPhotoOptions,
  photoAccessHelper
} from '@kit.MediaLibraryKit'
import { fileIo } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { getAttachmentStorageService } from '../services/AttachmentStorageService'
import { ChatInFlightSendAction, normalizeChatInFlightSendAction } from '../services/PreferencesService'
import { getAppUiState } from '../state/AppUiState'
import { showToast } from '../utils/ToastUtil'
import { canInvertCardMaterialColors } from '../utils/AppMaterial'
import {
  APP_MENU_BORDER_RADIUS,
  APP_MENU_ITEM_FONT,
  createMenuSymbolIcon,
  getAppMenuOptions
} from '../utils/WrappedMaterialSupport'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { ColorTheme, ThemeColorConfig, VisualEffectsMode } from '../models/ThemeColors'
import {
  ensureManuscriptFonts,
  MANUSCRIPT_BODY_FONT,
  MANUSCRIPT_HEADING_FONT
} from '../utils/ManuscriptVisualUtils'

const INPUT_FIELD_MIN_HEIGHT_VP: number = 40
const INPUT_FIELD_MAX_HEIGHT_VP: number = 120
const INPUT_ROW_INSET_VP: number = 6
const INPUT_BUTTON_DIAMETER_VP: number = 40
const THEME_PREVIEW_ROW_INSET_VP: number = 2
const THEME_PREVIEW_BUTTON_DIAMETER_VP: number = 32
const ANNOTATION_LABEL_PADDING_VP: number = 12
const LONG_PASTE_CHAR_THRESHOLD: number = 1500

@ComponentV2
export struct ChatInputBar {
  @Param previewOnly: boolean = false
  @Param previewColors: ThemeColorConfig | undefined = undefined
  // 图标动画触发器
  @Local iconTrigger: number = 0
  // pause 呼吸动效透明度
  @Local breathOpacity: number = 1
  // 按钮按下状态
  @Local sendBtnPressed: boolean = false
  @Local sendBtnScale: number = 1
  @Local sendBtnRotation: number = 0
  @Local modelBtnPressed: boolean = false
  @Local showInFlightSendMenu: boolean = false
  private readonly editingHeaderHeightVp: number = 28
  private isInputFocused: boolean = false
  private pasteAttachmentSeq: number = 0
  private lastHandledPasteText: string = ''
  private lastHandledPasteAt: number = 0
  @Param inputText: string = ''
  @Param composerController: TextAreaController | undefined = undefined
  @Event onInputTextChange: (value: string) => void = (_value: string): void => {}
  @Param annotationCount: number = 0
  @Event onReviewAnnotations: () => void = () => {}
  @Event onClearAnnotations: () => void = () => {}
  @Param attachments: MessageAttachment[] = []
  @Event onAttachmentsChange: (value: MessageAttachment[]) => void = (_value: MessageAttachment[]): void => {}
  @Param isSending: boolean = false
  @Param isSendDispatching: boolean = false
  @Param inFlightSendMenuAvailable: boolean = false
  @Param queuedMessageCount: number = 0
  // isSending 为 true 时，pause 在整个发送期都保留轻微呼吸感
  @Param isAwaitingResponse: boolean = false
  @Param currentModelId: string = ''
  @Param currentProviderId: string = ''
  @Param currentModelName: string = ''
  @Param currentProviderIconType: string = 'svg'
  @Param currentProviderIconPath: string = ''
  @Param currentProviderTextIcon: string = ''
  @Param currentProviderTextIconBgColor: string = ''
  @Param currentProviderCustomImagePath: string = ''
  @Param currentProviderBrandColor: ResourceColor = ''
  // 是否自动聚焦输入框
  @Param autoFocus: boolean = false
  // 主题颜色（从 ThemeService 同步）
  private get themePrimary(): string {
    return this.previewColors?.primary ?? getAppUiState().themePrimary
  }
  private get themeBackground(): string {
    return this.previewColors?.background ?? getAppUiState().themeBackground
  }
  private get themeDivider(): string {
    return this.previewColors?.divider ?? getAppUiState().themeDivider
  }
  private get inputButtonMaterialColor(): ResourceColor {
    if (this.invertInputColors) return Color.Transparent
    return withColorAlpha(this.previewColors?.userBubble ?? getAppUiState().themeUserBubble, '40')
  }
  private get chatInputEnterKeySend(): boolean {
    return getAppUiState().chatInputEnterKeySend
  }
  private get chatPasteLongTextAsAttachment(): boolean {
    return getAppUiState().chatPasteLongTextAsAttachment
  }
  private get isManuscriptMode(): boolean {
    return !this.previewColors && getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT
  }
  @Computed
  private get invertInputColors(): boolean {
    return this.previewColors === undefined && !this.isManuscriptMode && canInvertCardMaterialColors()
  }
  private get compactThemePreview(): boolean {
    return this.previewOnly && this.previewColors !== undefined
  }
  private get rowVerticalInset(): number {
    return this.compactThemePreview ? THEME_PREVIEW_ROW_INSET_VP : INPUT_ROW_INSET_VP
  }
  private get inputFieldMaxHeight(): number {
    return this.compactThemePreview ? INPUT_FIELD_MIN_HEIGHT_VP : INPUT_FIELD_MAX_HEIGHT_VP
  }
  private get inputButtonDiameter(): number {
    return this.compactThemePreview ? THEME_PREVIEW_BUTTON_DIAMETER_VP : INPUT_BUTTON_DIAMETER_VP
  }
  private buttonDetailSize(regularSize: number): number {
    return Math.round(regularSize * this.inputButtonDiameter / INPUT_BUTTON_DIAMETER_VP)
  }
  @Computed
  private get skillReference(): SlashSkillReference | undefined {
    return splitSkillReference(this.inputText, getSkillService().referenceCommands, true)
  }

  private updateComposerBody(value: string): void {
    const previousBody = this.skillReference?.body ?? this.inputText
    if (!this.previewOnly && this.isInputFocused && this.chatPasteLongTextAsAttachment &&
      value.length - previousBody.length >= LONG_PASTE_CHAR_THRESHOLD) {
      const inserted = this.extractInsertedSubstring(previousBody, value)
      if (inserted.length >= LONG_PASTE_CHAR_THRESHOLD) {
        const ref = this.skillReference
        const nextFull = ref ? ref.token + ' ' + value : value
        const previousFull = ref ? ref.token + ' ' + previousBody : previousBody
        this.attachLongPastedTextOnce(inserted)
        // 先让绑定的文本状态真正发生变化，下一帧再恢复为原值，强制原生 TextArea 重绘并清掉已写入缓冲区的长文本。
        this.onInputTextChange(nextFull)
        setTimeout((): void => {
          this.onInputTextChange(previousFull)
        }, 0)
        return
      }
    }
    const ref = this.skillReference
    this.onInputTextChange(ref ? ref.token + ' ' + value : value)
  }

  private handleTextAreaPaste(value: string, event: PasteEvent): void {
    if (this.previewOnly || !this.chatPasteLongTextAsAttachment) {
      return
    }
    if (value.length < LONG_PASTE_CHAR_THRESHOLD) {
      return
    }
    if (event.preventDefault !== undefined) {
      event.preventDefault()
    }
    this.attachLongPastedTextOnce(value)
  }

  private handleTextAreaWillInsert(info: InsertValue): boolean {
    if (this.previewOnly || !this.chatPasteLongTextAsAttachment) {
      return true
    }
    if (info.insertValue.length < LONG_PASTE_CHAR_THRESHOLD) {
      return true
    }
    this.attachLongPastedTextOnce(info.insertValue)
    return false
  }

  private handleTextAreaWillChange(info: EditableTextChangeValue): boolean {
    if (this.previewOnly || !this.isInputFocused || !this.chatPasteLongTextAsAttachment) {
      return true
    }
    const previousBody = this.skillReference?.body ?? this.inputText
    if (info.content.length - previousBody.length < LONG_PASTE_CHAR_THRESHOLD) {
      return true
    }
    const inserted = this.extractInsertedSubstring(previousBody, info.content)
    if (inserted.length < LONG_PASTE_CHAR_THRESHOLD) {
      return true
    }
    this.attachLongPastedTextOnce(inserted)
    return false
  }

  private attachLongPastedTextOnce(text: string): void {
    const now = Date.now()
    if (text === this.lastHandledPasteText && now - this.lastHandledPasteAt < 800) {
      return
    }
    this.attachLongPastedText(text)
  }

  private extractInsertedSubstring(previous: string, next: string): string {
    if (previous.length === 0) {
      return next
    }
    let prefix = 0
    const minLen = Math.min(previous.length, next.length)
    while (prefix < minLen && previous.charCodeAt(prefix) === next.charCodeAt(prefix)) {
      prefix += 1
    }
    let suffix = 0
    while (suffix < minLen - prefix &&
      previous.charCodeAt(previous.length - 1 - suffix) === next.charCodeAt(next.length - 1 - suffix)) {
      suffix += 1
    }
    return next.substring(prefix, next.length - suffix)
  }

  private buildPastedTextFileName(): string {
    const existingNames = new Set<string>()
    for (let i = 0; i < this.attachments.length; i++) {
      existingNames.add(this.attachments[i].name)
    }
    let index = this.pasteAttachmentSeq + 1
    let candidate = `pasted_${index}.txt`
    while (existingNames.has(candidate)) {
      index += 1
      candidate = `pasted_${index}.txt`
    }
    this.pasteAttachmentSeq = index
    return candidate
  }

  private attachLongPastedText(text: string): void {
    this.lastHandledPasteText = text
    this.lastHandledPasteAt = Date.now()
    this.createPastedTextAttachment(text).then((attachment: MessageAttachment | null): void => {
      if (attachment === null) {
        showToast(
          this.getUIContext(),
          pickLocalizedText('生成文本附件失败', 'Failed to create text attachment'),
          2000
        )
        return
      }
      this.onSelectAttachments([attachment])
      showToast(
        this.getUIContext(),
        pickLocalizedText(`已转为附件 ${attachment.name}`, `Attached as ${attachment.name}`),
        2000
      )
    }).catch((error: Object): void => {
      console.error('ChatInputBar', `Failed to attach pasted long text: ${JSON.stringify(error)}`)
    })
  }

  private async createPastedTextAttachment(text: string): Promise<MessageAttachment | null> {
    try {
      const storageService = getAttachmentStorageService()
      if (!storageService.isReady()) {
        const context = this.getUIContext().getHostContext()
        if (context !== undefined) {
          await storageService.initialize(context)
        }
      }
      const bytes = new util.TextEncoder().encodeInto(text)
      const base64Helper = new util.Base64Helper()
      const base64Data = base64Helper.encodeToStringSync(bytes)
      const fileName = this.buildPastedTextFileName()
      const attachmentId = `txt_${Date.now()}_${Math.floor(Math.random() * 1000)}`
      const attachment = new MessageAttachment(
        attachmentId,
        AttachmentType.FILE,
        fileName,
        '',
        'text/plain',
        bytes.byteLength
      )
      attachment.base64Data = base64Data
      const filePath = await storageService.saveAttachment(attachment)
      if (filePath === '') {
        return null
      }
      attachment.filePath = filePath
      return attachment
    } catch (error) {
      console.error('ChatInputBar', `createPastedTextAttachment failed: ${JSON.stringify(error)}`)
      return null
    }
  }

  private get contentAboveInputHeightVp(): number {
    const previewHeight = this.attachments.length > 0 ? CHAT_ATTACHMENT_PREVIEW_HEIGHT_VP : 0
    return previewHeight + (this.skillReference ? CHAT_ANNOTATION_BAR_HEIGHT_VP : 0) + (this.annotationCount > 0 ? CHAT_ANNOTATION_BAR_HEIGHT_VP : 0) + (this.isEditing ? this.editingHeaderHeightVp : 0)
  }
  private get manuscriptAccent(): string {
    return getAppUiState().isDarkMode ? '#C99A52' : '#B68235'
  }
  private get manuscriptAccentDeep(): string {
    return getAppUiState().isDarkMode ? '#D9B274' : '#8A6228'
  }
  private get manuscriptModelIconColor(): string {
    if (getAppUiState().isDarkMode) {
      return this.modelBtnPressed ? this.manuscriptAccent : this.themePrimary
    }
    return this.modelBtnPressed ? this.manuscriptAccentDeep : getAppUiState().themeTextSecondary
  }
  // ========== 最近截图相关 ==========
  private recentPhotoOptions: RecentPhotoOptions = new RecentPhotoOptions()
  @Local hasRecentPhoto: boolean = false // 当前是否存在符合时间条件的截图
  // ========== 编辑模式相关属性 ==========
  @Param isEditing: boolean = false // 是否编辑模式
  @Event onCancelEdit: () => void = () => {
  } // 取消编辑回调
  @Event onSend: () => void = () => {
  }
  @Event onStop: () => void = () => {
  }
  @Event onQueueSend: () => void = () => {
  }
  @Event onSteerSend: () => void = () => {
  }
  @Event onModelIconClick: () => void = () => {
  }
  @Event onSelectAttachments: (attachments: MessageAttachment[]) => void = () => {}
  @Event onVoiceInput: () => void = () => {}
  @Event onInputFocus: () => void = () => {
  } // 输入框获得焦点回调
  @Event onInputBlur: () => void = () => {
  } // 输入框失去焦点回调
  @Event onComposerContentChanged: () => void = () => {
  }
  // 书稿模式页脚快捷操作：由聊天页沿用原有显示条件与业务回调。
  @Param showManuscriptScrollTop: boolean = false
  @Param showManuscriptScrollBottom: boolean = false
  @Param manuscriptScrollBottomLoading: boolean = false
  @Param showManuscriptHistory: boolean = false
  @Param showManuscriptCanvas: boolean = false
  @Param showManuscriptPlan: boolean = false
  @Event onManuscriptScrollTop: () => void = () => {}
  @Event onManuscriptScrollBottom: () => void = () => {}
  @Event onManuscriptHistory: () => void = () => {}
  @Event onManuscriptCanvas: () => void = () => {}
  @Event onManuscriptPlan: () => void = () => {}
  // 最近截图检测回调（通知父组件渲染 banner）
  @Event onRecentPhotoDetected: (detected: boolean) => void = () => {
  }
  private lastHasContent: boolean = false
  private breatheTimerId: number = -1

  private getCurrentModelIconPath(): string {
    if (this.currentModelId === '' || this.currentProviderId === '') {
      return ''
    }
    return getModelIconPath(this.currentModelId, this.currentProviderId, '')
  }

  private getCurrentModelIconResourcePath(): string {
    const iconPath = this.getCurrentModelIconPath()
    if (iconPath === '') {
      return ''
    }
    return buildIconResourcePath(iconPath)
  }

  private hasCurrentModelIcon(): boolean {
    return this.getCurrentModelIconResourcePath() !== ''
  }

  aboutToAppear(): void {
    ensureManuscriptFonts()
    this.lastHasContent = this.computeHasContent()
    this.updateBreathing()
    if (!this.previewOnly) this.initRecentPhotoOptions()
  }

  aboutToDisappear(): void {
    this.stopBreathing()
  }

  // 监听 autoFocus 变化
  @Monitor('autoFocus')
  onAutoFocusChanged(): void {
    if (this.autoFocus && !this.previewOnly) {
      // 延迟聚焦，确保组件已渲染
      setTimeout(() => {
        focusControl.requestFocus(this.isManuscriptMode ? 'manuscriptChatInputTextArea' : 'chatInputTextArea')
      }, 50)
    }
  }

  build() {
    Column() {
      // 隐藏的 RecentPhotoComponent 用于检测截图
      if (!this.previewOnly) {
        this.HiddenRecentPhotoDetector()
      }

      if (this.isManuscriptMode) {
        this.ManuscriptBar()
      } else {
        ImmersiveInputSurface({
          colorInvert: this.invertInputColors,
          minSurfaceHeight: INPUT_FIELD_MIN_HEIGHT_VP + this.rowVerticalInset * 2 + this.contentAboveInputHeightVp,
          maxSurfaceHeight: this.inputFieldMaxHeight + this.rowVerticalInset * 2 + this.contentAboveInputHeightVp
        }) {
          this.InputSurfaceContent()
        }
      }
    }
    .width('100%')
    .backgroundColor(Color.Transparent)
    .clip(false)
  }

  @Builder
  private ManuscriptFooterIconButton(icon: Resource, isLoading: boolean, onClick: () => void) {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      Stack({ alignContent: Alignment.Center }) {
        if (isLoading) {
          Progress({ value: 25, total: 100, type: ProgressType.Ring })
            .width(28)
            .height(28)
            .color(this.manuscriptAccent)
            .backgroundColor(Color.Transparent)
            .style({ strokeWidth: 1.5 })
            .hitTestBehavior(HitTestMode.None)
        }

        SymbolGlyph(icon)
          .fontSize(isLoading ? 14 : 16)
          .fontColor([this.manuscriptAccentDeep])
      }
      .width(36)
      .height(36)
    }
    .width(40)
    .height(40)
    .padding(0)
    .backgroundColor(Color.Transparent)
    .borderRadius(0)
    .border({ width: 0, color: Color.Transparent })
    .responseRegion({ x: -2, y: -2, width: 44, height: 44 })
    .onClick(onClick)
  }

  @Builder
  ManuscriptBar() {
    Column({ space: 9 }) {
      if (this.isEditing) {
        Row({ space: 5 }) {
          SymbolGlyph($r('sys.symbol.square_and_pencil'))
            .fontSize(11)
            .fontColor([this.manuscriptAccentDeep])
          Text($r('app.string.editing_message'))
            .fontFamily(MANUSCRIPT_BODY_FONT)
            .fontSize(11)
            .fontStyle(FontStyle.Italic)
            .fontColor(this.manuscriptAccentDeep)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.onCancelEdit()
        })
      }

      this.SkillChip()
      this.AnnotationBar()
      Row({ space: 8 }) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          if (this.currentModelId !== '' && this.hasCurrentModelIcon()) {
            Image(this.getCurrentModelIconResourcePath())
              .width(18)
              .height(18)
              .objectFit(ImageFit.Contain)
              .supportSvg2(true)
              .colorFilter(this.manuscriptModelIconColor)
          } else {
            SymbolGlyph($r('sys.symbol.ai_edit'))
              .fontSize(18)
              .fontColor([this.manuscriptModelIconColor])
          }
        }
        .width(44)
        .height(44)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(0)
        .onTouch((event: TouchEvent) => {
          this.modelBtnPressed = event.type === TouchType.Down
        })
        .onClick(() => {
          this.onModelIconClick()
        })

        Column() {
          this.AttachmentPreview()

          TextArea({ text: this.skillReference?.body ?? this.inputText, controller: this.composerController, placeholder: $r('app.string.manuscript_reply_placeholder') })
            .id(this.previewOnly ? 'appearance-preview-manuscript-input' : 'manuscriptChatInputTextArea')
            .focusable(!this.previewOnly)
            .enableKeyboardOnFocus(!this.previewOnly)
            .placeholderColor(getAppUiState().themeTextTertiary)
            .placeholderFont({ size: 15, style: FontStyle.Italic, family: MANUSCRIPT_BODY_FONT })
            .fontFamily(MANUSCRIPT_BODY_FONT)
            .fontSize(15)
            .fontColor(getAppUiState().themeTextPrimary)
            .caretColor(this.manuscriptAccentDeep)
            .enterKeyType(this.chatInputEnterKeySend ? EnterKeyType.Send : EnterKeyType.NEW_LINE)
            .backgroundColor(Color.Transparent)
            .borderRadius(0)
            .padding({ left: 0, right: 4, top: 8, bottom: 7 })
            .width('100%')
            .constraintSize({ minHeight: 44, maxHeight: 112 })
            .onWillInsert((info: InsertValue): boolean => {
              return this.handleTextAreaWillInsert(info)
            })
            .onWillChange((info: EditableTextChangeValue): boolean => {
              return this.handleTextAreaWillChange(info)
            })
            .onChange((value: string) => {
              this.updateComposerBody(value)
            })
            .onPaste((value: string, event: PasteEvent) => {
              this.handleTextAreaPaste(value, event)
            })
            .onSubmit(() => {
              if (!this.chatInputEnterKeySend || !this.computeHasContent()) {
                return
              }
              if (this.isSending) {
                this.triggerInFlightSend()
              } else if (!this.isSendDispatching) {
                this.onSend()
              }
            })
            .onFocus(() => {
              this.isInputFocused = true
              this.onInputFocus()
            })
            .onBlur(() => {
              this.isInputFocused = false
              this.onInputBlur()
            })
        }
        .layoutWeight(1)
        .border({ width: { bottom: 1 }, color: getAppUiState().themeTextSecondary })

        this.AttachmentSelect()

        if (this.isInFlightSendChoiceActive() && this.computeHasContent()) {
          Button({ type: ButtonType.Normal, stateEffect: false }) {
            Text($r('app.string.manuscript_stop'))
              .fontFamily(MANUSCRIPT_HEADING_FONT)
              .fontSize(12)
              .fontColor(this.manuscriptAccentDeep)
              .letterSpacing(1)
          }
          .width(48)
          .height(44)
          .padding(0)
          .backgroundColor(Color.Transparent)
          .borderRadius(0)
          .onClick(() => {
            this.onStop()
          })
        }

        Button({ type: ButtonType.Normal, stateEffect: false }) {
          Text(this.isSending && this.computeHasContent() ? $r('app.string.manuscript_send') :
            (this.isSending ? $r('app.string.manuscript_stop') : $r('app.string.manuscript_send')))
            .fontFamily(MANUSCRIPT_HEADING_FONT)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.sendBtnPressed ? this.manuscriptAccent : this.manuscriptAccentDeep)
            .letterSpacing(2)
            .padding({ left: 2, right: 2 })
        }
        .width(58)
        .height(44)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(0)
        .opacity(this.isSending || (!this.isSendDispatching && this.computeHasContent()) ? 1 : 0.45)
        .onTouch((event: TouchEvent) => {
          this.sendBtnPressed = event.type === TouchType.Down
        })
        .onClick(() => {
          if (this.isSending) {
            this.triggerInFlightSend()
          } else if (!this.isSendDispatching && this.computeHasContent()) {
            this.onSend()
          }
        })
        .bindMenu(this.showInFlightSendMenu, this.InFlightSendMenu(), getAppMenuOptions({
          onDisappear: (): void => { this.showInFlightSendMenu = false }
        }))
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)

      Row() {
        Text($r('app.string.manuscript_folio_label'))
          .fontFamily(MANUSCRIPT_BODY_FONT)
          .fontSize(10)
          .fontColor(getAppUiState().themeTextTertiary)
          .fontFeature('tnum')

        Blank()

        Row({ space: 4 }) {
          if (this.showManuscriptScrollTop) {
            this.ManuscriptFooterIconButton($r('sys.symbol.arrow_up_to_line'), false, () => {
              this.onManuscriptScrollTop()
            })
          }

          if (this.showManuscriptScrollBottom) {
            this.ManuscriptFooterIconButton($r('sys.symbol.arrow_down_to_line'),
              this.manuscriptScrollBottomLoading, () => {
                this.onManuscriptScrollBottom()
              })
          }

          if (this.showManuscriptHistory) {
            this.ManuscriptFooterIconButton($r('sys.symbol.ellipsis_message'), false, () => {
              this.onManuscriptHistory()
            })
          }

          if (this.showManuscriptCanvas) {
            this.ManuscriptFooterIconButton($r('sys.symbol.paintbrush_pointed_waveform'), false, () => {
              this.onManuscriptCanvas()
            })
          }

          if (this.showManuscriptPlan) {
            this.ManuscriptFooterIconButton($r('sys.symbol.list_checkmark'), false, () => {
              this.onManuscriptPlan()
            })
          }
        }
        .height(40)
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .height(44)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 4, bottom: 2 })
    .backgroundColor(Color.Transparent)
    .transition(
      TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 12 }))
        .animation({ duration: 550, curve: Curve.EaseInOut })
    )
  }

  @Builder
  private InputSurfaceContent() {
    if (this.isEditing) {
      Stack({ alignContent: Alignment.Top }) {
        Column() {
          Blank()
            .height(this.editingHeaderHeightVp)

          this.ImmersiveBar()
        }
        .width('100%')

        Row() {
          SymbolGlyph($r('sys.symbol.square_and_pencil'))
            .fontSize(12)
            .fontColor([this.themePrimary])

          Text($r('app.string.editing_message'))
            .fontSize(12)
            .fontColor(this.themePrimary)
            .margin({ left: 4 })
        }
        .width('100%')
        .height(this.editingHeaderHeightVp)
        .justifyContent(FlexAlign.Center)
      }
      .width('100%')
      .clip(false)
    } else {
      this.ImmersiveBar()
    }
  }

  // TextArea 保持原生内容测高，外层材质只跟随结果，不固定输入高度。
  @Builder
  ImmersiveBar() {
    Column() {
      this.SkillChip()
      this.AnnotationBar()
      this.AttachmentPreview()
      this.InputRow()
    }
    .width('100%')
    .backgroundColor(Color.Transparent)
    .borderRadius(24)
    .border({
      width: this.isEditing ? 2 : 0,
      color: this.isEditing ? this.themePrimary : Color.Transparent
    })
    .clip(false)
    .animation({ duration: 200, curve: Curve.EaseOut })
  }

  @Builder
  InputRow() {
    Row() {
      // 模型图标按钮 - 点击触发快速切换（编辑模式下也可点击切换模型）
      InteractiveMaterialButton({
        surfaceWidth: this.inputButtonDiameter,
        surfaceHeight: this.inputButtonDiameter,
        buttonType: ButtonType.Circle,
        interactive: true,
        colorInvert: this.invertInputColors,
        materialColor: this.inputButtonMaterialColor,
        onActivate: () => {
          this.onModelIconClick()
        }
      }) {
        Stack({ alignContent: Alignment.Center }) {
          if (this.currentModelId !== '') {
            if (this.hasCurrentModelIcon()) {
              Column() {
                Image(this.getCurrentModelIconResourcePath())
                  .width(this.buttonDetailSize(18))
                  .height(this.buttonDetailSize(18))
                  .objectFit(ImageFit.Contain)
                  .supportSvg2(true)
                  .colorFilter(this.themePrimary)
              }
              .width(this.buttonDetailSize(28))
              .height(this.buttonDetailSize(28))
              .borderRadius(this.buttonDetailSize(7))
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
            } else {
              Column() {
                SymbolGlyph($r('sys.symbol.ai_edit'))
                  .fontSize(this.buttonDetailSize(14))
                  .fontColor([this.themePrimary])
              }
              .width(this.buttonDetailSize(28))
              .height(this.buttonDetailSize(28))
              .borderRadius(this.buttonDetailSize(7))
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
            }
          } else {
            SymbolGlyph($r('sys.symbol.ai_edit'))
              .fontSize(this.buttonDetailSize(22))
              .fontColor([this.themePrimary])
          }
        }
        .width(this.inputButtonDiameter)
        .height(this.inputButtonDiameter)
      }

        // 输入框
        TextArea({ text: this.skillReference?.body ?? this.inputText, controller: this.composerController, placeholder: $r('app.string.input_placeholder') })
          .id(this.previewOnly ? 'appearance-preview-input' : 'chatInputTextArea')
          .focusable(!this.previewOnly)
          .enableKeyboardOnFocus(!this.previewOnly)
          .placeholderColor(this.invertInputColors ? $r('sys.color.font_tertiary') :
            (this.previewColors?.textTertiary ?? $r('app.color.text_tertiary')))
          .placeholderFont({ size: 16 })
          .enterKeyType(this.chatInputEnterKeySend ? EnterKeyType.Send : EnterKeyType.NEW_LINE)
          .fontSize(16)
          .fontColor(this.previewColors?.textPrimary ?? $r('app.color.text_primary'))
          .backgroundColor(Color.Transparent)
          .layoutWeight(1)
          .constraintSize({ minHeight: INPUT_FIELD_MIN_HEIGHT_VP, maxHeight: this.inputFieldMaxHeight })
          .padding({
            left: 12,
            right: 12,
            top: 10,
            bottom: 10
          })
          .onWillInsert((info: InsertValue): boolean => {
            return this.handleTextAreaWillInsert(info)
          })
          .onWillChange((info: EditableTextChangeValue): boolean => {
            return this.handleTextAreaWillChange(info)
          })
          .onChange((value: string) => {
            this.updateComposerBody(value)
          })
          .onPaste((value: string, event: PasteEvent) => {
            this.handleTextAreaPaste(value, event)
          })
          .onSubmit(() => {
            if (!this.chatInputEnterKeySend) {
              return
            }
            if (this.isSending && this.computeHasContent()) {
              this.triggerInFlightSend()
            } else if (!this.isSendDispatching && this.computeHasContent()) {
              this.onSend()
            }
          })
          .onFocus(() => {
            this.isInputFocused = true
            this.onInputFocus()
          })
          .onBlur(() => {
            this.isInputFocused = false
            this.onInputBlur()
          })

        this.AttachmentSelect()

        if (this.isInFlightSendChoiceActive() && this.computeHasContent()) {
          // 生成期间仍保留独立停止入口，发送按钮用于选择“引导”或“排队”。
          Button({ type: ButtonType.Circle, stateEffect: false }) {
            SymbolGlyph($r('sys.symbol.pause_round_triangle'))
              .fontSize(this.buttonDetailSize(18))
              .fontColor([$r('app.color.text_secondary')])
          }
          .width(this.buttonDetailSize(36))
          .height(this.buttonDetailSize(36))
          .padding(0)
          .backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.manuscript_stop'))
          .onClick(() => {
            this.onStop()
          })
        }

        // 发送/停止按钮（编辑模式下为"保存并发送"）
        Stack() {
          InteractiveMaterialButton({
            surfaceWidth: this.inputButtonDiameter,
            surfaceHeight: this.inputButtonDiameter,
            buttonType: ButtonType.Circle,
            interactive: true,
            colorInvert: this.invertInputColors,
            materialColor: this.inputButtonMaterialColor,
            onActivate: () => {
              if (this.isSending) {
                this.triggerInFlightSend()
              } else if (this.isSendDispatching) {
                return
              } else {
                if (!this.computeHasContent()) {
                  return
                }
                this.onSend()
              }
            }
          }) {
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph(this.getSendButtonSymbol())
                .fontSize(this.buttonDetailSize(this.isSending ? 20 : 22))
                .fontColor([this.themePrimary])
                .symbolEffect(
                  new ScaleSymbolEffect(EffectScope.WHOLE),
                  this.iconTrigger
                )

              if (this.queuedMessageCount > 0) {
                Text(this.queuedMessageCount > 9 ? '9+' : this.queuedMessageCount.toString())
                  .fontSize(this.buttonDetailSize(8))
                  .fontWeight(FontWeight.Bold)
                  .fontColor(Color.White)
                  .textAlign(TextAlign.Center)
                  .width(this.buttonDetailSize(16))
                  .height(this.buttonDetailSize(16))
                  .backgroundColor(this.themePrimary)
                  .borderRadius(this.buttonDetailSize(8))
                  .position({ x: this.buttonDetailSize(23), y: -this.buttonDetailSize(3) })
              }
            }
            .width(this.inputButtonDiameter)
            .height(this.inputButtonDiameter)
          }
        }
        .width(this.inputButtonDiameter)
        .height(this.inputButtonDiameter)
        .clip(false)
        .opacity(this.breathOpacity)
        // 按压形变交给原生材质，仅保留发送状态切换的缩放与呼吸动画。
        .scale({ x: this.sendBtnScale, y: this.sendBtnScale })
        .rotate({ angle: this.sendBtnRotation })
        .animation({ duration: 200, curve: Curve.EaseInOut })
        .bindMenu(this.showInFlightSendMenu, this.InFlightSendMenu(), getAppMenuOptions({
          onDisappear: (): void => { this.showInFlightSendMenu = false }
        }))
      }
      .width('100%')
      .constraintSize({ minHeight: INPUT_FIELD_MIN_HEIGHT_VP, maxHeight: this.inputFieldMaxHeight })
      .padding({ left: INPUT_ROW_INSET_VP, right: INPUT_ROW_INSET_VP })
      .margin({ top: this.annotationCount > 0 ? CHAT_ANNOTATION_GAP_VP : this.rowVerticalInset, bottom: this.rowVerticalInset })
  }

  @Builder
  AttachmentSelect() {
    AttachmentPicker({
      previewOnly: this.previewOnly,
      regularButtonDiameter: this.inputButtonDiameter,
      isManuscript: this.isManuscriptMode,
      invertIconColor: this.invertInputColors,
      pressedIconColor: this.manuscriptAccentDeep,
      onSelectAttachments: this.onSelectAttachments,
      onVoiceInput: this.onVoiceInput
    })
  }

  @Builder
  InFlightSendMenu() {
    Menu() {
      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.start_to_end_distance_fill')),
        content: $r('app.string.chat_inflight_steer')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => {
          this.showInFlightSendMenu = false
          this.onSteerSend()
        })

      MenuItem({
        symbolStartIcon: createMenuSymbolIcon($r('sys.symbol.paperplan_right_2')),
        content: $r('app.string.chat_inflight_queue')
      })
        .contentFont(APP_MENU_ITEM_FONT)
        .onClick(() => {
          this.showInFlightSendMenu = false
          this.onQueueSend()
        })
    }
    .borderRadius(APP_MENU_BORDER_RADIUS)
  }

  private get annotationLabel(): string {
    return formatLocalizedCount(this.annotationCount, '处注释', 'annotation', 'annotations')
  }

  private get annotationChipWidth(): number {
    const context = this.getUIContext()
    const measured = context.getMeasureUtils().measureTextSize({
      textContent: this.annotationLabel, fontSize: 12, fontWeight: FontWeight.Medium
    })
    return Math.ceil(context.px2vp(Number(measured.width))) + ANNOTATION_LABEL_PADDING_VP * 2 + CHAT_ANNOTATION_CHIP_HEIGHT_VP
  }

  @Builder
  private SkillChip() {
    if (this.skillReference) {
      Row() {
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.doc_text_badge_magnifyingglass'))
              .fontSize(13)
              .fontColor([this.themePrimary])
            Text(this.skillReference.name)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(10)
              .fontColor([this.themePrimary])
          }
        }
        .height(CHAT_ANNOTATION_CHIP_HEIGHT_VP)
        .padding({ left: 10, right: 10 })
        .backgroundColor(withColorAlpha(this.themePrimary, '1A'))
        .accessibilityText(pickLocalizedText('移除技能 ', 'Remove skill ') + this.skillReference.name)
        .onClick((): void => this.onInputTextChange(this.skillReference?.body ?? this.inputText))
      }
      .width('100%')
      .height(INPUT_ROW_INSET_VP + CHAT_ANNOTATION_CHIP_HEIGHT_VP)
      .padding({ left: this.isManuscriptMode ? 0 : INPUT_ROW_INSET_VP, top: INPUT_ROW_INSET_VP })
    }
  }

  @Builder
  private AnnotationBar() {
    if (this.annotationCount > 0) {
      Row() {
        InteractiveMaterialRow({
          surfaceWidth: this.annotationChipWidth,
          surfaceHeight: CHAT_ANNOTATION_CHIP_HEIGHT_VP,
          horizontalPadding: 0,
          spacing: 0
        }) {
          Button({ type: ButtonType.Normal, stateEffect: false }) {
            Text(this.annotationLabel)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.isManuscriptMode ? this.manuscriptAccentDeep : this.themePrimary)
              .maxLines(1)
          }
          .layoutWeight(1)
          .height(CHAT_ANNOTATION_CHIP_HEIGHT_VP)
          .padding(0)
          .backgroundColor(Color.Transparent)
          .accessibilityText(this.annotationLabel)
          .onClick(this.onReviewAnnotations)

          Button({ type: ButtonType.Circle, stateEffect: false }) {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(12)
              .fontColor([getAppUiState().themeTextSecondary])
          }
          .width(CHAT_ANNOTATION_CHIP_HEIGHT_VP)
          .height(CHAT_ANNOTATION_CHIP_HEIGHT_VP)
          .padding(0)
          .backgroundColor(Color.Transparent)
          .accessibilityText(pickLocalizedText('清空全部注释', 'Clear all annotations'))
          .onClick(this.onClearAnnotations)
        }
      }
      .width('100%')
      .height(INPUT_ROW_INSET_VP + CHAT_ANNOTATION_CHIP_HEIGHT_VP)
      .justifyContent(FlexAlign.Start)
      .padding({ left: this.isManuscriptMode ? 0 : INPUT_ROW_INSET_VP, top: INPUT_ROW_INSET_VP })
    }
  }

  @Builder
  AttachmentPreview() {
    if (this.attachments.length > 0) {
      Scroll() {
        Row() {
          ForEach(this.attachments, (attachment: MessageAttachment, index: number) => {
            this.AttachmentItem(attachment, index)
          })
        }
        .justifyContent(FlexAlign.Start)
        .padding({ left: 12, right: 12, top: 12, bottom: 8 })
      }
      .width('100%')
      .height(CHAT_ATTACHMENT_PREVIEW_HEIGHT_VP)
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start)
    }
  }

  // 隐藏的 RecentPhotoComponent 用于检测截图
  @Builder
  HiddenRecentPhotoDetector() {
    RecentPhotoComponent({
      recentPhotoOptions: this.recentPhotoOptions,
      onRecentPhotoClick: (info: BaseItemInfo): boolean => {
        // 无需处理，我们使用自定义UI
        return true
      },
      onRecentPhotoCheckResult: (exists: boolean): void => this.onReceiveCheckResult(exists)
    })
      .width(0)
      .height(0)
      .opacity(0)
  }

  @Builder
  AttachmentItem(attachment: MessageAttachment, index: number) {
    Stack({ alignContent: Alignment.TopEnd }) {
      if (attachment.type === AttachmentType.IMAGE) {
        // 图片预览 - 优先使用文件路径（需要 file:// 协议），备选使用 base64
        if (attachment.filePath !== '') {
          Image('file://' + attachment.filePath)
            .width(60)
            .height(60)
            .objectFit(ImageFit.Cover)
            .borderRadius(8)
        } else if (attachment.base64Data !== '') {
          Image(`data:${attachment.mimeType};base64,${attachment.base64Data}`)
            .width(60)
            .height(60)
            .objectFit(ImageFit.Cover)
            .borderRadius(8)
        }
      } else {
        // 文件预览
        Column() {
          FileIcon({ fileName: attachment.name, mimeType: attachment.mimeType, iconSize: 24 })

          Text(attachment.name)
            .fontSize(10)
            .fontColor(getAppUiState().colorTheme === ColorTheme.AI
              ? getAppUiState().themeTextPrimary
              : $r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 50 })
        }
        .width(60)
        .height(60)
        .borderRadius(8)
        .backgroundColor(this.themeBackground)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }

      // 删除按钮
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(10)
          .fontColor([Color.White])
      }
      .width(18)
      .height(18)
      .backgroundColor('rgba(0, 0, 0, 0.6)')
      .margin({ top: -4, right: -4 })
      .onClick(() => {
        this.removeAttachment(index)
      })
    }
    .margin({ right: 8 })
  }

  private removeAttachment(index: number): void {
    const newAttachments = [...this.attachments]
    newAttachments.splice(index, 1)
    this.onAttachmentsChange([...newAttachments])
  }

  // ========== 最近截图相关方法 ==========

  // 初始化最近截图组件配置
  private initRecentPhotoOptions(): void {
    // 只监听图片类型
    this.recentPhotoOptions.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
    // 时间范围：1分钟（60秒），适合刚截图的场景
    this.recentPhotoOptions.period = 60
    // 只监听截图来源
    this.recentPhotoOptions.photoSource = PhotoSource.SCREENSHOT
    console.info('ChatInputBar', 'RecentPhoto options initialized')
  }

  // 最近截图检查结果回调
  private onReceiveCheckResult(exists: boolean): void {
    console.info('ChatInputBar', `RecentPhoto check result: exists=${exists}`)
    this.hasRecentPhoto = exists
    // 通知父组件
    this.onRecentPhotoDetected(exists)
  }

  private computeHasContent(): boolean {
    return this.inputText.trim() !== '' || this.attachments.length > 0 || this.annotationCount > 0
  }

  private get chatInFlightSendAction(): ChatInFlightSendAction {
    return normalizeChatInFlightSendAction(getAppUiState().chatInFlightSendAction)
  }

  private triggerInFlightSend(): void {
    if (!this.computeHasContent()) {
      this.onStop()
      return
    }
    const action = this.chatInFlightSendAction
    if (action === ChatInFlightSendAction.QUEUE) {
      this.onQueueSend()
      return
    }
    if (action === ChatInFlightSendAction.STEER) {
      if (this.isInFlightSendChoiceActive()) {
        this.onSteerSend()
      } else {
        this.onQueueSend()
      }
      return
    }
    if (this.isInFlightSendChoiceActive()) {
      this.showInFlightSendMenu = true
    } else {
      // 回答已经结束、仅剩任务收尾时直接按默认队列发送，不再要求用户二次选择。
      this.onQueueSend()
    }
  }

  private isInFlightSendChoiceActive(): boolean {
    return this.isSending && this.inFlightSendMenuAvailable
  }

  private isSendBusy(): boolean {
    return this.isSending || this.isSendDispatching
  }

  private getSendButtonSymbol(): Resource {
    if (this.isSending && !this.computeHasContent()) {
      return $r('sys.symbol.pause_round_triangle')
    }

    if (this.computeHasContent()) {
      return $r('sys.symbol.paperplane_fill')
    }

    return $r('sys.symbol.paperplane')
  }

  @Monitor('inputText', 'attachments', 'annotationCount')
  onInputOrAttachmentsChanged(): void {
    if (!this.isSendDispatching) {
      this.onComposerContentChanged()
    }

    const hasContent = this.computeHasContent()
    if (hasContent === this.lastHasContent) {
      return
    }

    this.lastHasContent = hasContent
    this.iconTrigger++
  }

  @Monitor('isSending')
  onSendingChanged(): void {
    if (!this.isInFlightSendChoiceActive()) {
      this.showInFlightSendMenu = false
    }
    this.iconTrigger++
    this.lastHasContent = this.computeHasContent()
    this.updateBreathing()
    // 发送按钮状态切换动画
    this.animateSendButton()
  }

  @Monitor('inFlightSendMenuAvailable')
  onInFlightSendMenuAvailabilityChanged(): void {
    if (!this.isInFlightSendChoiceActive()) {
      this.showInFlightSendMenu = false
    }
  }

  @Monitor('isSendDispatching')
  onSendDispatchingChanged(): void {
    this.iconTrigger++
    this.updateBreathing()
    this.animateSendButton()
  }

  // 发送按钮状态切换动画
  private animateSendButton(): void {
    this.getUIContext().animateTo({
      duration: 200,
      curve: Curve.EaseOut
    }, () => {
      this.sendBtnScale = this.isSendBusy() ? 0.9 : 1
      this.sendBtnRotation = 0
    })
  }


  @Monitor('isAwaitingResponse')
  onAwaitingChanged(): void {
    this.updateBreathing()
  }

  private updateBreathing(): void {
    if (this.isSendBusy()) {
      this.startBreathing()
      return
    }

    this.stopBreathing()
  }

  private startBreathing(): void {
    if (this.breatheTimerId >= 0) {
      return
    }

    this.breathOpacity = 1
    this.breatheTimerId = setInterval(() => {
      this.breathOpacity = this.breathOpacity > 0.8 ? 0.35 : 1
    }, 850)
  }

  private stopBreathing(): void {
    if (this.breatheTimerId < 0) {
      this.breathOpacity = 1
      return
    }

    clearInterval(this.breatheTimerId)
    this.breatheTimerId = -1
    this.breathOpacity = 1
  }
}
