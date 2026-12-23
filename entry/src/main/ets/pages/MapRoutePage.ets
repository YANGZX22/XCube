import { createAppImmersiveMaterial, getCardMaterialPreset } from '../utils/AppMaterial'
import { MaterialEffectPreset } from '../config/MaterialEffectPreset'
import { ImmersiveButtonSurface } from '../components/ImmersiveButtonSurface'
import { ImmersiveMaterialAnchor } from '../components/ImmersiveMaterialBackdrop'
import { NavigationBackIcon } from '../components/NavigationBackIcon'
import { uiMaterial } from '@kit.ArkUI'
import { MapVisualizationView } from '../components/map/MapVisualizationView'
import {
  MAP_ACTION_ROUTE,
  MapVisualizationData,
  MapVisualRoute,
  shouldDisplayCurrentLocationOnMap
} from '../services/MapKitService'
import { getAppUiState } from '../state/AppUiState'
import { AppThemeBackgroundLayer, getAppPageBackgroundColor } from '../components/AppThemeBackgroundLayer'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { withColorAlpha } from '../utils/ColorAlphaUtils'

export interface MapRoutePageParams {
  visualizationJson?: string
}

let mapRoutePagePathStack: NavPathStack | null = null

function resolveMapRoutePageParams(param: Object): MapRoutePageParams {
  return param as MapRoutePageParams
}

function popMapRoutePage(): boolean {
  if (mapRoutePagePathStack === null || mapRoutePagePathStack.size() <= 0) {
    return false
  }
  mapRoutePagePathStack.pop()
  return true
}

const MAP_ROUTE_BACK_BUTTON_SIZE: number = 40

@ComponentV2
struct MapRoutePageContent {
  @Param visualizationJson: string = ''
  @Event onClose: () => void = (): void => {}
  @Local isFollowing: boolean = false
  @Local followRequestId: number = 0
  @Local overviewRequestId: number = 0
  @Local selectedRouteIndex: number = 1
  @Local topPanelWidthVp: number = 0
  @Local topPanelHeightVp: number = 164
  private data: MapVisualizationData = new MapVisualizationData()

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get topInsetVp(): number {
    return this.px2vp(getAppUiState().topAvoidHeight)
  }

  private get bottomInsetVp(): number {
    return this.px2vp(getAppUiState().bottomAvoidHeight)
  }

  private get mapControlsTopInsetVp(): number {
    return this.topInsetVp + 8 + this.topPanelHeightVp + 12
  }

  private get mapControlsBottomInsetVp(): number {
    return this.bottomInsetVp + 12
  }



  private shouldApplyPanelShadow(): boolean {
    return getCardMaterialPreset() !== MaterialEffectPreset.WEAK
  }

  private getTopPanelMaterial(): uiMaterial.Material | undefined {
    return createAppImmersiveMaterial({
      materialColor: Color.Transparent,
      applyShadow: true,
      interactive: false,
      lightEffect: {}
    })
  }

  private getButtonMaterial(): uiMaterial.Material | undefined {
    return createAppImmersiveMaterial({
      materialColor: Color.Transparent,
      applyShadow: getCardMaterialPreset() === MaterialEffectPreset.STRONG,
      interactive: true,
      lightEffect: {}
    })
  }

  private shouldShowCurrentLocation(): boolean {
    return shouldDisplayCurrentLocationOnMap(this.data)
  }

  aboutToAppear(): void {
    try {
      this.data = JSON.parse(this.visualizationJson) as MapVisualizationData
      this.isFollowing = this.shouldShowCurrentLocation()
      const routes = this.getAvailableRoutes()
      if (routes.length > 0) {
        const preferred = this.data.highlightedRouteIndex > 0 ? this.data.highlightedRouteIndex : routes[0].index
        let matched = routes[0].index
        for (let i = 0; i < routes.length; i++) {
          if (routes[i].index === preferred) {
            matched = preferred
            break
          }
        }
        this.selectedRouteIndex = matched
      } else {
        this.selectedRouteIndex = this.data.highlightedRouteIndex > 0 ? this.data.highlightedRouteIndex : 1
      }
    } catch (_error) {
      this.data = new MapVisualizationData()
      this.isFollowing = false
      this.selectedRouteIndex = 1
    }
  }

  private getAvailableRoutes(): MapVisualRoute[] {
    return this.data.routes || []
  }

  private getSelectedRoute(): MapVisualRoute | null {
    const routes = this.getAvailableRoutes()
    for (let i = 0; i < routes.length; i++) {
      if (routes[i].index === this.selectedRouteIndex) {
        return routes[i]
      }
    }
    return routes.length > 0 ? routes[0] : null
  }

  private px2vp(value: number): number {
    const density = this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3
    return value / density * 160
  }

  private getTitle(): string {
    if (this.data.destination !== null && (this.data.destination.name || '').trim() !== '') {
      return this.data.destination.name
    }
    if ((this.data.query || '').trim() !== '') {
      return this.data.query
    }
    return pickLocalizedText('地图', 'Map')
  }

  private formatDistance(value: number): string {
    if (value <= 0) {
      return ''
    }
    return value >= 1000 ? `${(value / 1000).toFixed(1)} km` : `${Math.round(value)} m`
  }

  private formatDuration(value: number): string {
    if (value <= 0) {
      return ''
    }
    const minutes = Math.max(1, Math.round(value / 60))
    if (minutes < 60) {
      return `${minutes} min`
    }
    const hours = Math.floor(minutes / 60)
    const rest = minutes % 60
    return rest > 0 ? `${hours} h ${rest} min` : `${hours} h`
  }

  private getRouteMeta(): string {
    const values: string[] = []
    const routes = this.getAvailableRoutes()
    const selected = this.getSelectedRoute()
    if (routes.length > 1 && selected !== null) {
      values.push(pickLocalizedText(`方案 ${selected.index}`, `Route ${selected.index}`))
    }
    const distanceMeters = selected !== null ? selected.distanceMeters : (this.data.distanceMeters || 0)
    const durationSeconds = selected !== null ? selected.durationSeconds : (this.data.durationSeconds || 0)
    const distance = this.formatDistance(distanceMeters)
    const duration = this.formatDuration(durationSeconds)
    if (distance !== '') {
      values.push(distance)
    }
    if (duration !== '') {
      values.push(duration)
    }
    return values.join(' · ')
  }

  private handleTopPanelAreaChange(area: Area): void {
    const width = Number(area.width)
    const height = Number(area.height)
    if (Number.isFinite(width) && width > 0 && Math.abs(width - this.topPanelWidthVp) >= 0.5) {
      this.topPanelWidthVp = width
    }
    if (Number.isFinite(height) && height > 0 && Math.abs(height - this.topPanelHeightVp) >= 0.5) {
      this.topPanelHeightVp = height
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      MapVisualizationView({
        visualizationJson: this.visualizationJson,
        compact: false,
        followMode: this.isFollowing,
        followRequestId: this.followRequestId,
        overviewRequestId: this.overviewRequestId,
        selectedRouteIndex: this.selectedRouteIndex,
        controlsTopInsetVp: this.mapControlsTopInsetVp,
        controlsBottomInsetVp: this.mapControlsBottomInsetVp,
        onMapGesture: (): void => {
          this.isFollowing = false
        }
      })
        .width('100%')
        .height('100%')

      Stack({ alignContent: Alignment.TopStart }) {
        if (this.topPanelWidthVp > 0 && this.topPanelHeightVp > 0) {
          ImmersiveMaterialAnchor({
            surfaceWidth: this.topPanelWidthVp,
            surfaceHeight: this.topPanelHeightVp,
            cornerRadius: 24,
            materialFactory: () => this.getTopPanelMaterial(),
            fallbackShadow: this.shouldApplyPanelShadow()
          })
        }

        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Stack({ alignContent: Alignment.TopStart }) {
              ImmersiveButtonSurface({
                materialFactory: () => this.getButtonMaterial(),
                fallbackShadow: false,
                cornerRadius: MAP_ROUTE_BACK_BUTTON_SIZE / 2
              }) {
                Button({ type: ButtonType.Circle, stateEffect: false }) {
                  NavigationBackIcon()
                }
                .width(MAP_ROUTE_BACK_BUTTON_SIZE)
                .height(MAP_ROUTE_BACK_BUTTON_SIZE)
                .padding(0)
                .backgroundColor(Color.Transparent)
                .borderRadius(MAP_ROUTE_BACK_BUTTON_SIZE / 2)
                .border({ width: 0, color: Color.Transparent })
                .accessibilityText($r('app.string.action_back'))
                .onClick((): void => {
                  this.onClose()
                })
              }
            }
            .width(MAP_ROUTE_BACK_BUTTON_SIZE)
            .height(MAP_ROUTE_BACK_BUTTON_SIZE)
            .clip(false)

            Column({ space: 2 }) {
              Text(this.data.action === MAP_ACTION_ROUTE
                ? pickLocalizedText('路线规划', 'Route plan')
                : pickLocalizedText('搜索结果', 'Search results'))
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')

              Text(this.isFollowing
                ? pickLocalizedText('正在跟随实时位置与朝向', 'Following live location and heading')
                : pickLocalizedText('结果概览', 'Result overview'))
                .fontSize(11)
                .fontColor($r('app.color.text_secondary'))
                .maxLines(1)
                .width('100%')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            .padding({ right: 12 })
          }
          .width('100%')
          .height(MAP_ROUTE_BACK_BUTTON_SIZE)
          .alignItems(VerticalAlign.Center)

          Column({ space: 3 }) {
            if (this.getRouteMeta() !== '') {
              Text(this.getRouteMeta())
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
            }

            Text((this.data.summary || '').trim() !== '' ? this.data.summary : this.getTitle())
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          if (this.getAvailableRoutes().length > 1) {
            Row({ space: 6 }) {
              ForEach(this.getAvailableRoutes(), (route: MapVisualRoute) => {
                Column({ space: 1 }) {
                  Text(pickLocalizedText(`方案 ${route.index}`, `Route ${route.index}`))
                    .fontSize(12)
                    .fontWeight(this.selectedRouteIndex === route.index ? FontWeight.Medium : FontWeight.Regular)
                    .fontColor(this.selectedRouteIndex === route.index
                      ? this.themePrimary
                      : $r('app.color.text_primary'))
                    .maxLines(1)

                  Text(`${this.formatDistance(route.distanceMeters)} · ${this.formatDuration(route.durationSeconds)}`)
                    .fontSize(10)
                    .fontColor(this.selectedRouteIndex === route.index
                      ? this.themePrimary
                      : $r('app.color.text_secondary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .layoutWeight(1)
                .padding({ left: 8, right: 8, top: 6, bottom: 6 })
                .borderRadius(14)
                .backgroundColor(this.selectedRouteIndex === route.index
                  ? withColorAlpha(this.themePrimary, getAppUiState().isDarkMode ? '28' : '18')
                  : withColorAlpha(getAppUiState().themeTextPrimary, getAppUiState().isDarkMode ? '0E' : '06'))
                .border({
                  width: 1,
                  color: this.selectedRouteIndex === route.index
                    ? withColorAlpha(this.themePrimary, '77')
                    : Color.Transparent,
                  radius: 14
                })
                .alignItems(HorizontalAlign.Center)
                .onClick((): void => {
                  this.selectedRouteIndex = route.index
                })
              }, (route: MapVisualRoute) => `${route.index}`)
            }
            .width('100%')
          }

          Row({ space: 10 }) {
            if (this.shouldShowCurrentLocation()) {
              Stack({ alignContent: Alignment.TopStart }) {
                ImmersiveButtonSurface({
                  materialFactory: () => this.getButtonMaterial(),
                  fallbackShadow: false,
                  cornerRadius: 20
                }) {
                  Button({ stateEffect: false }) {
                    Row({ space: 6 }) {
                      SymbolGlyph($r('sys.symbol.route'))
                        .fontSize(16)
                        .fontColor([this.isFollowing ? this.themePrimary : $r('app.color.text_secondary')])
                      Text(pickLocalizedText('回到当前位置', 'My location'))
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.isFollowing ? this.themePrimary : $r('app.color.text_secondary'))
                    }
                  }
                  .height(40)
                  .borderRadius(20)
                  .backgroundColor(Color.Transparent)
                  .border({ width: 0, color: Color.Transparent })
                  .onClick((): void => {
                    this.isFollowing = true
                    this.followRequestId += 1
                  })
                  .width('100%')
                }
              }
              .height(40)
              .layoutWeight(1)
              .clip(false)
            }

            Stack({ alignContent: Alignment.TopStart }) {
              ImmersiveButtonSurface({
                materialFactory: () => this.getButtonMaterial(),
                fallbackShadow: false,
                cornerRadius: 20
              }) {
                Button({ stateEffect: false }) {
                  Row({ space: 6 }) {
                    SymbolGlyph($r('sys.symbol.map'))
                      .fontSize(16)
                      .fontColor([!this.isFollowing ? this.themePrimary : $r('app.color.text_secondary')])
                    Text(pickLocalizedText('结果概览', 'Result overview'))
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(!this.isFollowing ? this.themePrimary : $r('app.color.text_secondary'))
                  }
                }
                .height(40)
                .borderRadius(20)
                .backgroundColor(Color.Transparent)
                .border({ width: 0, color: Color.Transparent })
                .onClick((): void => {
                  this.isFollowing = false
                  this.overviewRequestId += 1
                })
                .width('100%')
              }
            }
            .height(40)
            .layoutWeight(1)
            .clip(false)
          }
          .width('100%')
        }
        .width('100%')
        .padding(12)
        .borderRadius(24)
        .backgroundColor(Color.Transparent)
        .clip(false)
        .onAreaChange((_oldArea: Area, newArea: Area): void => {
          this.handleTopPanelAreaChange(newArea)
        })
      }
      .width('calc(100% - 24vp)')
      .margin({ top: this.topInsetVp + 8 })
      .clip(false)
      .hitTestBehavior(HitTestMode.Default)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppPageBackgroundColor())
  }
}

@Builder
export function MapRoutePageBuilder(name: string, param: Object) {
  NavDestination() {
    Stack() {
      AppThemeBackgroundLayer()
      MapRoutePageContent({
        visualizationJson: resolveMapRoutePageParams(param).visualizationJson ?? '',
        onClose: (): void => {
          popMapRoutePage()
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(getAppUiState().themeBackground)
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext): void => {
    mapRoutePagePathStack = context.pathStack
  })
  .onBackPressed((): boolean => popMapRoutePage())
}
