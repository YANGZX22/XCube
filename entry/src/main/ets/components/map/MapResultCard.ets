import { getAppUiState } from '../../state/AppUiState'
import {
  getMapKitService,
  MAP_ACTION_ROUTE,
  MapSearchRouteResult,
  MapVisualizationData,
  shouldDisplayCurrentLocationOnMap
} from '../../services/MapKitService'
import { pickLocalizedText } from '../../utils/LocalizedTextUtils'
import { MapVisualizationView } from './MapVisualizationView'
import { ChatRichContentSurface } from '../ChatRichContentSurface'
import { VisualEffectsMode } from '../../models/ThemeColors'

@ComponentV2
export struct MapResultCard {
  @Param toolResultContent: string = ''
  @Event onOpenMap: (visualizationJson: string) => void = (_visualizationJson: string): void => {}
  @Local visualizationJson: string = ''
  private result: MapSearchRouteResult = new MapSearchRouteResult()
  private visualization: MapVisualizationData = new MapVisualizationData()

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get cardBackground(): string {
    return getAppUiState().isDarkMode ? '#202127' : '#FFFFFF'
  }

  aboutToAppear(): void {
    try {
      this.result = JSON.parse(this.toolResultContent) as MapSearchRouteResult
    } catch (_error) {
      this.result = new MapSearchRouteResult()
    }
    this.visualizationJson = getMapKitService().getVisualizationJson(this.toolResultContent)
    if (this.visualizationJson !== '') {
      try {
        this.visualization = JSON.parse(this.visualizationJson) as MapVisualizationData
      } catch (_error) {
        this.visualization = new MapVisualizationData()
      }
    }
  }

  private shouldShowCurrentLocation(): boolean {
    return shouldDisplayCurrentLocationOnMap(this.visualization)
  }

  private getTitle(): string {
    const destinationName = this.visualization.destination !== null ?
      (this.visualization.destination.name || '').trim() : ''
    if (this.visualization.action === MAP_ACTION_ROUTE && !this.shouldShowCurrentLocation()) {
      const originName = this.visualization.origin !== null ? (this.visualization.origin.name || '').trim() : ''
      if (originName !== '' && originName !== '起点' && originName !== '当前位置' && destinationName !== '') {
        return `${originName} → ${destinationName}`
      }
    }
    if (destinationName !== '') {
      return destinationName
    }
    if ((this.result.query || '').trim() !== '') {
      return this.result.query
    }
    return pickLocalizedText('地图结果', 'Map result')
  }

  private formatDistance(value: number): string {
    if (value <= 0) {
      return ''
    }
    if (value >= 1000) {
      return `${(value / 1000).toFixed(1)} km`
    }
    return `${Math.round(value)} m`
  }

  private formatDuration(value: number): string {
    if (value <= 0) {
      return ''
    }
    const minutes = Math.max(1, Math.round(value / 60))
    if (minutes >= 60) {
      const hours = Math.floor(minutes / 60)
      const rest = minutes % 60
      return rest > 0 ? `${hours} h ${rest} min` : `${hours} h`
    }
    return `${minutes} min`
  }

  private getRouteMeta(): string {
    const parts: string[] = []
    const visualRoutes = this.visualization.routes || []
    if (this.visualization.action === MAP_ACTION_ROUTE && visualRoutes.length > 1) {
      const highlightedIndex = this.visualization.highlightedRouteIndex > 0
        ? this.visualization.highlightedRouteIndex
        : visualRoutes[0].index
      parts.push(pickLocalizedText(`高亮方案 ${highlightedIndex}`, `Route ${highlightedIndex}`))
    }
    const distance = this.formatDistance(this.visualization.distanceMeters)
    const duration = this.formatDuration(this.visualization.durationSeconds)
    if (distance !== '') {
      parts.push(distance)
    }
    if (duration !== '') {
      parts.push(duration)
    }
    if (this.shouldShowCurrentLocation()) {
      parts.push(pickLocalizedText('含实时位置', 'Live location'))
    }
    return parts.join(' · ')
  }

  @Builder
  private CardContent() {
    Column() {
      Stack({ alignContent: Alignment.TopEnd }) {
        MapVisualizationView({
          visualizationJson: this.visualizationJson,
          compact: true,
          followMode: false
        })
          .width('100%')
          .height(184)

        if (this.shouldShowCurrentLocation()) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.location_north_up_right'))
              .fontSize(11)
              .fontColor([this.themePrimary])

            Text(pickLocalizedText('当前位置', 'Current location'))
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)
          }
          .padding({ left: 8, right: 8, top: 5, bottom: 5 })
          .borderRadius(12)
          .backgroundColor(this.cardBackground)
          .margin({ top: 10, right: 10 })
        }
      }
      .width('100%')
      .height(184)
      .clip(true)

      Row() {
        Column({ space: 3 }) {
          Text(this.getTitle())
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          if (this.getRouteMeta() !== '') {
            Text(this.getRouteMeta())
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .width('100%')
          } else if (this.visualization.summary.trim() !== '') {
            Text(this.visualization.summary)
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Row({ space: 4 }) {
          Text(pickLocalizedText('查看地图', 'Open map'))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themePrimary)

          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(12)
            .fontColor([this.themePrimary])
        }
        .margin({ left: 12 })
        .onClick((): void => {
          if (this.visualizationJson !== '') {
            this.onOpenMap(this.visualizationJson)
          }
        })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .borderRadius(14)
    .clip(true)
    .backgroundColor(getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT ?
      this.cardBackground : Color.Transparent)
    .border({
      width: getAppUiState().visualEffectsMode === VisualEffectsMode.MANUSCRIPT ? 0.5 : 0,
      color: getAppUiState().themePrimaryLight
    })
  }

  build() {
    ChatRichContentSurface({ cornerRadius: 14 }) {
      this.CardContent()
    }
  }
}
