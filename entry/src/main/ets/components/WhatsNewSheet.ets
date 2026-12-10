import { MarkdownRenderer } from '../services/PreferencesService'
import { getAppUiState } from '../state/AppUiState'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { shouldUseWrappedMaterial } from '../utils/WrappedMaterialSupport'

export const WHATS_NEW_TARGET_VERSION: string = '2.2.10'

const SLIDE_COUNT: number = 4
const WAVE_BAR_HEIGHTS: number[] = [12, 22, 34, 24, 42, 30, 48, 36, 50, 32, 40, 22, 32, 18, 12]
const WHEEL_TICK_WIDTHS: number[] = [8, 10, 13, 18, 28, 18, 13, 10, 8]

@ComponentV2
export struct WhatsNewSheet {
  @Param versionName: string = WHATS_NEW_TARGET_VERSION
  @Param bottomInsetVp: number = 0
  @Event onClose: () => void = (): void => {}
  @Event onOpenMarkdownRenderer: () => void = (): void => {}

  @Local private currentIndex: number = 0
  @Local private demoDetailsOpen: boolean = false
  private swiperController: SwiperController = new SwiperController()

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get isUsingLvMarkdown(): boolean {
    return getAppUiState().markdownRenderer === MarkdownRenderer.LV_MARKDOWN_IN
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }

  private get themeTextPrimary(): string {
    return getAppUiState().themeTextPrimary
  }

  private get themeTextSecondary(): string {
    return getAppUiState().themeTextSecondary
  }

  private get themeSurface(): string {
    return getAppUiState().themeSurface
  }

  private get cardSurfaceColor(): string {
    if (shouldUseWrappedMaterial()) {
      return this.isDarkMode ? '#1AFFFFFF' : '#B8FFFFFF'
    }
    return this.themeSurface
  }

  private get stageBgColor(): string {
    return this.isDarkMode ? '#12FFFFFF' : '#08000000'
  }

  private get stageBorderColor(): string {
    return this.isDarkMode ? '#22FFFFFF' : '#12000000'
  }

  private get skeletonColor(): string {
    return this.isDarkMode ? '#2EFFFFFF' : '#1A000000'
  }

  private get skeletonSoftColor(): string {
    return this.isDarkMode ? '#1CFFFFFF' : '#10000000'
  }

  @Builder
  private MiniCalloutBadge(
    label: string,
    accent: string,
    bg: string,
    badgeNumber: string,
    symbolIcon?: Resource
  ) {
    Row({ space: 5 }) {
      if (badgeNumber.length > 0) {
        Stack({ alignContent: Alignment.Center }) {
          Text(badgeNumber)
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .fontColor(accent)
        }
        .width(15)
        .height(15)
        .borderRadius(8)
        .border({ width: 1, color: accent })
      } else if (symbolIcon !== undefined) {
        SymbolGlyph(symbolIcon)
          .fontSize(13)
          .fontColor([accent])
      }

      Text(label)
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(accent)
        .maxLines(1)
    }
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .padding({ left: 8, right: 8, top: 8, bottom: 8 })
    .borderRadius(12)
    .backgroundColor(bg)
    .border({ width: 0.6, color: this.isDarkMode ? '#24FFFFFF' : '#12000000' })
  }

  @Builder
  private SlideMarkdownVisual() {
    Column({ space: 8 }) {
      // [!IMPORTANT] 卡片预览
      Stack({ alignContent: Alignment.TopStart }) {
        Column() {
          Row()
            .width(3.5)
            .height('100%')
            .borderRadius(2)
            .backgroundColor(this.isDarkMode ? '#A371F7' : '#8250DF')
        }
        .height(LayoutPolicy.matchParent)
        .padding({ left: 8, top: 9, bottom: 9 })

        Column({ space: 6 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
              .fontSize(14)
              .fontColor([this.isDarkMode ? '#A371F7' : '#8250DF'])
            Text(pickLocalizedText('重要', 'Important'))
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.isDarkMode ? '#A371F7' : '#8250DF')
          }

          Row()
            .width('86%')
            .height(6)
            .borderRadius(3)
            .backgroundColor(this.skeletonColor)
          Row()
            .width('58%')
            .height(6)
            .borderRadius(3)
            .backgroundColor(this.skeletonSoftColor)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 20, right: 14, top: 9, bottom: 9 })
      }
      .width('100%')
      .height(LayoutPolicy.wrapContent)
      .borderRadius(14)
      .backgroundColor(this.isDarkMode ? '#26A371F7' : '#168250DF')
      .border({ width: 0.6, color: this.isDarkMode ? '#3CA371F7' : '#268250DF' })

      // 特色引用类型行
      Row({ space: 8 }) {
        this.MiniCalloutBadge(
          pickLocalizedText('第一', 'First'),
          this.isDarkMode ? '#FBBF24' : '#B45309',
          this.isDarkMode ? '#24FBBF24' : '#16D97706',
          '1'
        )
        this.MiniCalloutBadge(
          pickLocalizedText('技巧', 'Tip'),
          this.isDarkMode ? '#818CF8' : '#4F46E5',
          this.isDarkMode ? '#24818CF8' : '#164F46E5',
          '',
          $r('sys.symbol.fast')
        )
        this.MiniCalloutBadge(
          pickLocalizedText('总结', 'Summary'),
          this.isDarkMode ? '#2DD4BF' : '#0F766E',
          this.isDarkMode ? '#242DD4BF' : '#160D9488',
          '',
          $r('sys.symbol.AI_pencil')
        )
      }
      .width('100%')

      // 可点击体验的迷你折叠栏
      Column() {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(13)
            .fontColor([this.themeTextSecondary])
            .rotate({ angle: this.demoDetailsOpen ? 90 : 0 })
            .animation({ duration: 200, curve: Curve.EaseOut })

          Text(pickLocalizedText('点按体验折叠栏', 'Tap to preview fold'))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeTextPrimary)
            .layoutWeight(1)

          Text('<details>')
            .fontSize(10)
            .fontColor(this.themePrimary)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(6)
            .backgroundColor(this.themePrimaryLight)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 9, bottom: 9 })
        .onClick(() => {
          this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
            this.demoDetailsOpen = !this.demoDetailsOpen
          })
        })

        if (this.demoDetailsOpen) {
          Divider()
            .strokeWidth(0.5)
            .color(this.stageBorderColor)
            .margin({ left: 12, right: 12 })

          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.return_down_left'))
              .fontSize(12)
              .fontColor([this.themePrimary])
            SymbolGlyph($r('sys.symbol.list_number'))
              .fontSize(12)
              .fontColor([this.themePrimary])
            Text(pickLocalizedText('换行 · 行号 · UTF-8 编辑', 'Wrap · Line # · UTF-8'))
              .fontSize(11)
              .fontColor(this.themeTextSecondary)
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 9 })
        }
      }
      .width('100%')
      .borderRadius(14)
      .backgroundColor(this.cardSurfaceColor)
      .border({ width: 0.6, color: this.stageBorderColor })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private SlideHistoryVisual() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        Column({ space: 6 }) {
          ForEach(WHEEL_TICK_WIDTHS, (tickWidth: number, idx: number) => {
            Row()
              .width(tickWidth)
              .height(idx === 4 ? 3 : 2)
              .borderRadius(2)
              .backgroundColor(idx === 4 ? this.themePrimary : this.skeletonColor)
          }, (tickWidth: number, idx: number) => `${idx}_${tickWidth}`)
        }
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center)
        .padding({ left: 4 })

        Column({ space: 7 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.clock'))
              .fontSize(13)
              .fontColor([this.themePrimary])
            Text(pickLocalizedText('历史定位预览', 'History Preview'))
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.themePrimary)
              .layoutWeight(1)
            SymbolGlyph($r('sys.symbol.bookmark_fill'))
              .fontSize(12)
              .fontColor([this.themeTextSecondary])
          }
          .width('100%')

          Row()
            .width('92%')
            .height(6)
            .borderRadius(3)
            .backgroundColor(this.skeletonColor)
          Row()
            .width('74%')
            .height(6)
            .borderRadius(3)
            .backgroundColor(this.skeletonSoftColor)
          Row()
            .width('50%')
            .height(6)
            .borderRadius(3)
            .backgroundColor(this.skeletonSoftColor)
        }
        .layoutWeight(1)
        .padding(12)
        .borderRadius(16)
        .backgroundColor(this.cardSurfaceColor)
        .border({ width: 0.8, color: this.stageBorderColor })

        Column({ space: 12 }) {
          SymbolGlyph($r('sys.symbol.chevron_up'))
            .fontSize(14)
            .fontColor([this.themeTextPrimary])
          Divider()
            .width(14)
            .strokeWidth(0.6)
            .color(this.stageBorderColor)
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(14)
            .fontColor([this.themeTextPrimary])
        }
        .width(34)
        .padding({ top: 10, bottom: 10 })
        .borderRadius(99)
        .backgroundColor(this.cardSurfaceColor)
        .border({ width: 0.8, color: this.stageBorderColor })
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        Row({ space: 5 }) {
          SymbolGlyph($r('sys.symbol.archivebox'))
            .fontSize(13)
            .fontColor([this.isDarkMode ? '#4493F8' : '#0969DA'])
          Text(pickLocalizedText('归档确认', 'Archive'))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeTextPrimary)
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .borderRadius(99)
        .backgroundColor(this.cardSurfaceColor)
        .border({ width: 0.6, color: this.stageBorderColor })

        Row({ space: 5 }) {
          SymbolGlyph($r('sys.symbol.doc_text'))
            .fontSize(13)
            .fontColor([this.isDarkMode ? '#3FB950' : '#1A7F37'])
          Text(pickLocalizedText('长粘贴.txt', 'Paste .txt'))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeTextPrimary)
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .borderRadius(99)
        .backgroundColor(this.cardSurfaceColor)
        .border({ width: 0.6, color: this.stageBorderColor })

        Row({ space: 5 }) {
          SymbolGlyph($r('sys.symbol.bolt'))
            .fontSize(13)
            .fontColor([this.isDarkMode ? '#FBBF24' : '#B45309'])
          Text(pickLocalizedText('即时引导', 'Steer'))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeTextPrimary)
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .borderRadius(99)
        .backgroundColor(this.cardSurfaceColor)
        .border({ width: 0.6, color: this.stageBorderColor })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private SlideTtsVisual() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.speaker_wave_2'))
            .fontSize(14)
            .fontColor([this.themePrimary])
          Text('DeepSeek TTS')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.themeTextPrimary)
        }
        .padding({ left: 12, right: 12, top: 5, bottom: 5 })
        .borderRadius(99)
        .backgroundColor(this.cardSurfaceColor)
        .border({ width: 0.6, color: this.stageBorderColor })

        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .fontSize(12)
            .fontColor([this.isDarkMode ? '#3FB950' : '#1A7F37'])
          Text(pickLocalizedText('音频缓存', 'Cached'))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isDarkMode ? '#3FB950' : '#1A7F37')
        }
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .borderRadius(99)
        .backgroundColor(this.isDarkMode ? '#243FB950' : '#161A7F37')
      }
      .justifyContent(FlexAlign.Center)

      Row({ space: 5 }) {
        ForEach(WAVE_BAR_HEIGHTS, (barHeight: number, idx: number) => {
          Row()
            .width(4.5)
            .height(barHeight)
            .borderRadius(3)
            .backgroundColor(idx < 9 ? this.themePrimary : this.skeletonColor)
        }, (barHeight: number, idx: number) => `${idx}_${barHeight}`)
      }
      .height(52)
      .alignItems(VerticalAlign.Center)
      .justifyContent(FlexAlign.Center)

      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(11)
              .fontColor([Color.White])
            Text(pickLocalizedText('音频处理完成', 'Audio Ready'))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius(99)
          .backgroundColor(this.themePrimary)

          Blank()

          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.pause_fill'))
              .fontSize(12)
              .fontColor([this.themeTextPrimary])
          }
          .width(24)
          .height(24)
          .borderRadius(12)
          .backgroundColor(this.skeletonSoftColor)
        }
        .width('100%')

        Row({ space: 8 }) {
          Text('01:18')
            .fontSize(10)
            .fontColor(this.themeTextSecondary)
            .fontFeature('tnum')

          Stack({ alignContent: Alignment.Start }) {
            Row()
              .width('100%')
              .height(4)
              .borderRadius(2)
              .backgroundColor(this.skeletonColor)
            Row()
              .width('58%')
              .height(4)
              .borderRadius(2)
              .backgroundColor(this.themePrimary)
            Row()
              .width(12)
              .height(12)
              .borderRadius(6)
              .backgroundColor(Color.White)
              .border({ width: 2, color: this.themePrimary })
              .margin({ left: '55%' })
          }
          .layoutWeight(1)
          .height(14)

          Text('02:45')
            .fontSize(10)
            .fontColor(this.themeTextSecondary)
            .fontFeature('tnum')
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding(11)
      .borderRadius(16)
      .backgroundColor(this.cardSurfaceColor)
      .border({ width: 0.8, color: this.stageBorderColor })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private SlideEcosystemVisual() {
    Column({ space: 9 }) {
      Row({ space: 9 }) {
        Column({ space: 7 }) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.AI_retouch_agent'))
              .fontSize(13)
              .fontColor([Color.White])
            Text(pickLocalizedText('一键填写', 'Quick Fill'))
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(Color.White)
          }
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(99)
          .backgroundColor(this.themePrimary)

          Text(pickLocalizedText('上下文 · 计费 · 余额', 'Context · Pricing'))
            .fontSize(11)
            .fontColor(this.themeTextSecondary)
            .maxLines(1)
        }
        .layoutWeight(1)
        .height(82)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .padding(8)
        .borderRadius(16)
        .backgroundColor(this.cardSurfaceColor)
        .border({ width: 0.7, color: this.stageBorderColor })

        Column({ space: 7 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.map'))
              .fontSize(15)
              .fontColor([this.isDarkMode ? '#38BDF8' : '#0284C7'])
            Column({ space: 4 }) {
              Row()
                .width(44)
                .height(4)
                .borderRadius(2)
                .backgroundColor(this.isDarkMode ? '#38BDF8' : '#0284C7')
              Row()
                .width(32)
                .height(3)
                .borderRadius(2)
                .backgroundColor(this.skeletonColor)
            }
          }

          Text(pickLocalizedText('地图多路线高亮', 'Multi-Route Map'))
            .fontSize(11)
            .fontColor(this.themeTextSecondary)
            .maxLines(1)
        }
        .layoutWeight(1)
        .height(82)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .padding(8)
        .borderRadius(16)
        .backgroundColor(this.cardSurfaceColor)
        .border({ width: 0.7, color: this.stageBorderColor })
      }
      .width('100%')

      Row({ space: 9 }) {
        Column({ space: 8 }) {
          Row({ space: 2 }) {
            Row().layoutWeight(42).height(7).borderRadius(4).backgroundColor(this.themePrimary)
            Row().layoutWeight(28).height(7).borderRadius(4).backgroundColor(this.isDarkMode ? '#38BDF8' : '#0284C7')
            Row().layoutWeight(18).height(7).borderRadius(4).backgroundColor(this.isDarkMode ? '#3FB950' : '#1A7F37')
            Row().layoutWeight(12).height(7).borderRadius(4).backgroundColor(this.isDarkMode ? '#FBBF24' : '#D97706')
          }
          .width('100%')

          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.externaldrive'))
              .fontSize(13)
              .fontColor([this.isDarkMode ? '#2DD4BF' : '#0F766E'])
            Text(pickLocalizedText('储存空间明细', 'Storage Details'))
              .fontSize(11)
              .fontColor(this.themeTextSecondary)
              .maxLines(1)
          }
        }
        .layoutWeight(1)
        .height(82)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .padding(10)
        .borderRadius(16)
        .backgroundColor(this.cardSurfaceColor)
        .border({ width: 0.7, color: this.stageBorderColor })

        Column({ space: 7 }) {
          Row({ space: 6 }) {
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.magnifyingglass'))
                .fontSize(11)
                .fontColor([this.themeTextSecondary])
              Row()
                .width(26)
                .height(5)
                .borderRadius(3)
                .backgroundColor(this.skeletonColor)
            }
            .padding({ left: 8, right: 8, top: 5, bottom: 5 })
            .borderRadius(99)
            .backgroundColor(this.skeletonSoftColor)

            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.plus'))
                .fontSize(12)
                .fontColor([Color.White])
            }
            .width(24)
            .height(24)
            .borderRadius(12)
            .backgroundColor(this.themePrimary)
          }

          Text(pickLocalizedText('知识库与浏览器', 'Library & Browser'))
            .fontSize(11)
            .fontColor(this.themeTextSecondary)
            .maxLines(1)
        }
        .layoutWeight(1)
        .height(82)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .padding(8)
        .borderRadius(16)
        .backgroundColor(this.cardSurfaceColor)
        .border({ width: 0.7, color: this.stageBorderColor })
      }
      .width('100%')
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private MarkdownRendererGuidePill() {
    Row({ space: 6 }) {
      SymbolGlyph(this.isUsingLvMarkdown ? $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.wand_and_stars'))
        .fontSize(13)
        .fontColor([this.themePrimary])

      Text(this.isUsingLvMarkdown
        ? pickLocalizedText('已启用 lv-markdown-in · 前往渲染器设置', 'Using lv-markdown-in · Renderer Settings')
        : pickLocalizedText('需切换至 lv-markdown-in 体验 · 立即前往', 'Switch to lv-markdown-in to enable'))
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themePrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(12)
        .fontColor([this.themePrimary])
    }
    .padding({ left: 12, right: 10, top: 7, bottom: 7 })
    .borderRadius(99)
    .backgroundColor(this.themePrimaryLight)
    .border({ width: 0.7, color: this.themePrimary })
    .onClick(() => {
      this.onOpenMarkdownRenderer()
    })
  }

  @Builder
  private SlidePage(index: number, title: string, subtitle: string) {
    Column({ space: 14 }) {
      Column() {
        if (index === 0) {
          this.SlideMarkdownVisual()
        } else if (index === 1) {
          this.SlideHistoryVisual()
        } else if (index === 2) {
          this.SlideTtsVisual()
        } else {
          this.SlideEcosystemVisual()
        }
      }
      .width('100%')
      .height(210)
      .justifyContent(FlexAlign.Center)
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .borderRadius(22)
      .backgroundColor(this.stageBgColor)
      .border({ width: 0.8, color: this.stageBorderColor })

      Column({ space: 6 }) {
        Text(title)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.themeTextPrimary)
          .textAlign(TextAlign.Center)

        Text(subtitle)
          .fontSize(13)
          .fontColor(this.themeTextSecondary)
          .textAlign(TextAlign.Center)
          .maxLines(2)

        if (index === 0) {
          this.MarkdownRendererGuidePill()
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 8, right: 8 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 18, right: 18, top: 2, bottom: 4 })
  }

  private handlePrimaryAction(): void {
    if (this.currentIndex < SLIDE_COUNT - 1) {
      this.swiperController.showNext()
    } else {
      this.onClose()
    }
  }

  build() {
    Column() {
      // 精简顶栏
      Row() {
        Row({ space: 6 }) {
          Text(`v${this.versionName}`)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.themePrimary)
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .borderRadius(99)
            .backgroundColor(this.themePrimaryLight)

          Text(pickLocalizedText('新版本功能', "What's New"))
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.themeTextPrimary)
        }

        Blank()

        Button({ type: ButtonType.Circle, stateEffect: true }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(15)
            .fontColor([this.themeTextSecondary])
        }
        .width(30)
        .height(30)
        .backgroundColor(this.skeletonSoftColor)
        .onClick(() => {
          this.onClose()
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 18, right: 16, top: 10, bottom: 8 })

      // 紧凑视觉轮播区
      Swiper(this.swiperController) {
        this.SlidePage(
          0,
          pickLocalizedText('引用框与隐藏折叠栏', 'Callouts & Collapsibles'),
          pickLocalizedText('8 类特殊引用与折叠块，统一圆角与单层沉浸光感', '8 callout styles & fold blocks with single-layer glass')
        )
        this.SlidePage(
          1,
          pickLocalizedText('滚轮历史与流畅对话', 'Wheel History & Archive'),
          pickLocalizedText('滚轮快速定位、归档确认、超长粘贴自动转附件', 'Wheel scrub, archive confirm & auto .txt paste')
        )
        this.SlidePage(
          2,
          pickLocalizedText('DeepSeek 播报与进度条', 'DeepSeek TTS & Progress'),
          pickLocalizedText('复用 DeepSeek 密钥，支持音频缓存与进度拖拽', 'Direct DeepSeek key, audio cache & live slider')
        )
        this.SlidePage(
          3,
          pickLocalizedText('一键配置与多项焕新', 'Quick Fill & More'),
          pickLocalizedText('模型计费一键补全，地图、浏览器与储存空间升级', 'Auto model config, map routes, browser & storage')
        )
      }
      .width('100%')
      .height(344)
      .index(this.currentIndex)
      .loop(false)
      .indicator(false)
      .curve(Curve.FastOutSlowIn)
      .onChange((idx: number) => {
        this.currentIndex = idx
      })

      // 紧凑底栏
      Column({ space: 12 }) {
        Row({ space: 6 }) {
          ForEach([0, 1, 2, 3], (dotIndex: number) => {
            Row()
              .width(this.currentIndex === dotIndex ? 22 : 6)
              .height(6)
              .borderRadius(3)
              .backgroundColor(this.currentIndex === dotIndex ? this.themePrimary : this.skeletonColor)
              .animation({ duration: 220, curve: Curve.EaseOut })
              .onClick(() => {
                this.swiperController.changeIndex(dotIndex, true)
              })
          }, (dotIndex: number) => `dot_${dotIndex}`)
        }
        .justifyContent(FlexAlign.Center)

        Button(
          this.currentIndex < SLIDE_COUNT - 1
            ? pickLocalizedText('继续', 'Next')
            : pickLocalizedText('开始体验', 'Get Started'),
          { type: ButtonType.Capsule, stateEffect: true }
        )
          .width('100%')
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(this.themePrimary)
          .onClick(() => {
            this.handlePrimaryAction()
          })
      }
      .width('100%')
      .padding({
        left: 18,
        right: 18,
        top: 6,
        bottom: Math.max(14, this.bottomInsetVp + 8)
      })
    }
    .width('100%')
    .backgroundColor(Color.Transparent)
  }
}
