/**
 * 服务商余额弹层
 * 卡片式展示已开启余额/额度查询的各服务商状态，支持全局刷新与单项重试。
 */
import { getAppUiState } from '../state/AppUiState'
import { ProviderCategory } from '../models/ChatModels'
import { BalanceResult } from '../services/ProviderBalanceService'
import { ProviderIcon } from './ProviderIcon'
import { ImmersiveSheetHeader } from './ImmersiveSheetHeader'
import { ImmersiveListSurface } from './ImmersiveListSurface'
import { ImmersiveButtonSurface } from './ImmersiveButtonSurface'
import { createAppImmersiveMaterial } from '../utils/AppMaterial'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'

@ObservedV2
export class BalanceSheetState {
  @Trace results: BalanceResult[] = []
  @Trace loading: boolean = false
  @Trace lastUpdatedAt: number = 0
  @Trace revision: number = 0
}

@ComponentV2
export struct ProviderBalanceSheet {
  @Param state: BalanceSheetState = new BalanceSheetState()
  @Event onRefresh: () => void = (): void => {}
  @Event onRefreshProvider: (providerId: string) => void = (_providerId: string): void => {}
  @Event onClose: () => void = (): void => {}

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get themeDivider(): string {
    return getAppUiState().themeDivider
  }

  private getIconTileColor(): string {
    return this.isDarkMode ? '#18FFFFFF' : '#0A000000'
  }

  private getSkeletonFillColor(): string {
    return this.isDarkMode ? '#1AFFFFFF' : '#10000000'
  }

  private countByStatus(): number[] {
    let loaded = 0
    let succeeded = 0
    let failed = 0
    for (let i = 0; i < this.state.results.length; i++) {
      const item = this.state.results[i]
      if (!item.loading) {
        loaded++
        if (item.success) {
          succeeded++
        } else {
          failed++
        }
      }
    }
    return [loaded, succeeded, failed]
  }

  private isAnyItemLoading(): boolean {
    if (this.state.loading) {
      return true
    }
    for (let i = 0; i < this.state.results.length; i++) {
      if (this.state.results[i].loading) {
        return true
      }
    }
    return false
  }

  private formatUpdatedTime(timestamp: number): string {
    if (timestamp <= 0) {
      return ''
    }
    const date = new Date(timestamp)
    const hh = date.getHours().toString().padStart(2, '0')
    const mm = date.getMinutes().toString().padStart(2, '0')
    const ss = date.getSeconds().toString().padStart(2, '0')
    return `${hh}:${mm}:${ss}`
  }

  private buildSummaryLeftText(): string {
    const total = this.state.results.length
    const countLabel = pickLocalizedText(`共 ${total} 个服务商`, `${total} provider${total > 1 ? 's' : ''}`)
    const timeText = !this.isAnyItemLoading() ? this.formatUpdatedTime(this.state.lastUpdatedAt) : ''
    if (timeText === '') {
      return countLabel
    }
    return pickLocalizedText(`${countLabel} · 更新于 ${timeText}`, `${countLabel} · Updated ${timeText}`)
  }

  build() {
    Column() {
      ImmersiveSheetHeader({
        title: $r('app.string.balance_query'),
        trailingSymbol: $r('sys.symbol.arrow_clockwise'),
        showTrailing: true,
        trailingButtonEnabled: !this.isAnyItemLoading(),
        trailingLoading: this.state.loading,
        leadingColor: this.themePrimary,
        trailingColor: this.themePrimary,
        onLeadingClick: (): void => {
          this.onClose()
        },
        onTrailingClick: (): void => {
          this.onRefresh()
        }
      })

      if (this.state.results.length === 0 && this.state.loading) {
        this.LoadingStateCard()
      } else if (this.state.results.length === 0) {
        this.EmptyStateCard()
      } else {
        this.SummaryStrip()

        Scroll() {
          Column() {
            ImmersiveListSurface({ isImmersive: true, cornerRadius: 20 }) {
              Column() {
                ForEach(this.state.results, (item: BalanceResult, index: number) => {
                  Column() {
                    this.BalanceRow(item)

                    if (index < this.state.results.length - 1) {
                      Divider()
                        .color(this.themeDivider)
                        .margin({ left: 58, right: 16 })
                    }
                  }
                  .width('100%')
                }, (item: BalanceResult) =>
                  `${item.providerId}:${item.loading}:${item.success}:${item.displayText}:${item.balance}:${item.currency}:${item.error}`)
              }
              .width('100%')
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 2, bottom: 28 })
        }
        .width('100%')
        .constraintSize({ maxHeight: 460 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .padding({ bottom: 6 })
  }

  @Builder
  private SummaryStrip() {
    Row({ space: 8 }) {
      Text(this.buildSummaryLeftText())
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_tertiary'))
        .fontFeature('tnum')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)

      this.SummaryStatusBadge()
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 2, bottom: 10 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private SummaryStatusBadge() {
    if (this.isAnyItemLoading()) {
      Row({ space: 5 }) {
        LoadingProgress()
          .width(12)
          .height(12)
          .color(this.themePrimary)

        Text(pickLocalizedText(
          `查询中 ${this.countByStatus()[0]}/${this.state.results.length}`,
          `Checking ${this.countByStatus()[0]}/${this.state.results.length}`
        ))
          .fontSize(11.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themePrimary)
          .fontFeature('tnum')
      }
      .padding({ left: 9, right: 9, top: 3.5, bottom: 3.5 })
      .borderRadius(999)
      .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
    } else if (this.countByStatus()[2] > 0) {
      Row({ space: 5 }) {
        Column()
          .width(6)
          .height(6)
          .borderRadius(3)
          .backgroundColor($r('app.color.status_error'))

        Text(pickLocalizedText(
          `${this.countByStatus()[2]} 项失败`,
          `${this.countByStatus()[2]} failed`
        ))
          .fontSize(11.5)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.status_error'))
          .fontFeature('tnum')
      }
      .padding({ left: 9, right: 9, top: 3.5, bottom: 3.5 })
      .borderRadius(999)
      .backgroundColor(this.isDarkMode ? '#33FF4D4F' : '#18FF4D4F')
    } else {
      Row({ space: 5 }) {
        Column()
          .width(6)
          .height(6)
          .borderRadius(3)
          .backgroundColor('#22C55E')

        Text(pickLocalizedText('已全部更新', 'All updated'))
          .fontSize(11.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.isDarkMode ? '#6EE7B7' : '#15803D')
      }
      .padding({ left: 9, right: 9, top: 3.5, bottom: 3.5 })
      .borderRadius(999)
      .backgroundColor(this.isDarkMode ? '#2622C55E' : '#1622C55E')
    }
  }

  @Builder
  private LoadingStateCard() {
    Column() {
      ImmersiveListSurface({ isImmersive: true, cornerRadius: 22 }) {
        Column({ space: 12 }) {
          LoadingProgress()
            .width(30)
            .height(30)
            .color(this.themePrimary)

          Text($r('app.string.loading'))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .padding({ top: 34, bottom: 34, left: 20, right: 20 })
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4, bottom: 30 })
  }

  @Builder
  private EmptyStateCard() {
    Column() {
      ImmersiveListSurface({ isImmersive: true, cornerRadius: 22 }) {
        Column({ space: 10 }) {
          Column() {
            SymbolGlyph($r('sys.symbol.creditcard'))
              .fontSize(26)
              .fontColor([this.themePrimary])
          }
          .width(52)
          .height(52)
          .borderRadius(16)
          .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)

          Text($r('app.string.balance_query_empty'))
            .fontSize(14.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(getAppUiState().themeTextPrimary)
            .textAlign(TextAlign.Center)

          Text(pickLocalizedText(
            '在服务商详情中开启「余额查询」，即可在此统一查看余额与套餐额度',
            'Enable Balance Query in provider settings to view balances and plan quotas here'
          ))
            .fontSize(12.5)
            .lineHeight(18)
            .fontColor($r('app.color.text_tertiary'))
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .padding({ top: 28, bottom: 28, left: 22, right: 22 })
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4, bottom: 30 })
  }

  @Builder
  private BalanceRow(item: BalanceResult) {
    Column({ space: 10 }) {
      // 第一行：服务商身份 + 类型标签 + 状态/重试
      Row({ space: 10 }) {
        ProviderIcon({
          iconType: item.providerIconType,
          iconPath: item.providerIconPath,
          textIcon: item.providerTextIcon,
          textIconBgColor: item.providerTextIconBgColor,
          customImagePath: item.providerCustomImagePath,
          iconSize: 32,
          radius: 9,
          bgColor: this.getIconTileColor(),
          brandColor: item.providerBrandColor,
          fallbackSymbol: $r('sys.symbol.cloud'),
          fallbackColor: $r('app.color.text_secondary')
        })

        Row({ space: 6 }) {
          Text(item.providerName)
            .fontSize(14.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(getAppUiState().themeTextPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)

          if (item.providerCategory === ProviderCategory.CODING_PLAN) {
            Text('Coding Plan')
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(999)
              .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '26' : '14'))
              .flexShrink(0)
          }
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)

        if (item.loading) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(this.themePrimary)
        } else if (!item.success) {
          Stack({ alignContent: Alignment.TopStart }) {
            ImmersiveButtonSurface({
              materialFactory: () => (createAppImmersiveMaterial({
                materialColor: Color.Transparent,
                applyShadow: false,
                interactive: true,
                lightEffect: { color: undefined }
              })),
              fallbackShadow: false,
              cornerRadius: 14
            }) {
              Button({ type: ButtonType.Capsule, stateEffect: false }) {
                Row({ space: 4 }) {
                  SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                    .fontSize(11.5)
                    .fontColor([this.themePrimary])
                  Text(pickLocalizedText('重试', 'Retry'))
                    .fontSize(11.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.themePrimary)
                }
              }
              .height(28)
              .padding({ left: 10, right: 10 })
              .backgroundColor(Color.Transparent)
              .borderRadius(14)
              .onClick(() => {
                this.onRefreshProvider(item.providerId)
              })
            }
          }
          .height(28)
          .clip(false)
        } else {
          Column()
            .width(7)
            .height(7)
            .borderRadius(3.5)
            .backgroundColor('#22C55E')
            .margin({ right: 2 })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 第二行：独立宽幅余额/额度主体区（所有条目统一结构，避免左右挤压）
      if (item.loading) {
        Row({ space: 8 }) {
          Column()
            .width(120)
            .height(22)
            .borderRadius(7)
            .backgroundColor(this.getSkeletonFillColor())

          Column()
            .width(40)
            .height(14)
            .borderRadius(6)
            .backgroundColor(this.getSkeletonFillColor())
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)
        .padding({ left: 42, top: 1, bottom: 1 })
      } else if (item.success) {
        if (item.displayText !== '') {
          Text(item.displayText)
            .fontSize(18.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.themePrimary)
            .fontFeature('tnum')
            .lineHeight(24)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .padding({ left: 42 })
        } else {
          Row({ space: 6 }) {
            Text(item.balance)
              .fontSize(21)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.themePrimary)
              .fontFeature('tnum')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)

            if (item.currency !== '') {
              Text(item.currency)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_secondary'))
                .fontFeature('tnum')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ bottom: 2 })
                .flexShrink(0)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Bottom)
          .padding({ left: 42 })
        }
      } else {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.exclamationmark_circle_fill'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
            .margin({ top: 1 })

          Text(item.error !== '' ? item.error : $r('app.string.balance_query_failed'))
            .fontSize(12)
            .lineHeight(17)
            .fontColor($r('app.color.status_error'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 42 })
        .alignItems(VerticalAlign.Top)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 13, bottom: 13 })
    .alignItems(HorizontalAlign.Start)
  }
}
