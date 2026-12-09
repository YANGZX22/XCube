import { describe, expect, it } from '@ohos/hypium'
import {
  buildImmediateDrivingRouteParams,
  getMapKitService,
  MAP_ACTION_ROUTE,
  MAP_ACTION_SEARCH,
  MapRouteAlternative,
  MapSearchRouteResult,
  MapVisualizationData,
  NonRetryableMapError,
  normalizeMapAction,
  normalizeMapTravelMode,
  resolveHighlightedRouteIndex,
  shouldDisplayCurrentLocationOnMap,
  shouldDisplayMapResult,
  shouldRetryMapOperation
} from '../main/ets/services/MapKitService'
import { formatToolExecutionError, requiresToolApproval } from '../main/ets/services/ToolExecutionService'
import { ToolConfig, ToolPermissionLevel } from '../main/ets/models/ChatModels'
import { collectSavedPlaceLabels, createSavedPlacesToolConfig } from '../main/ets/config/SavedPlacesTool'
import { SavedPlace } from '../main/ets/services/SavedPlacesService'
import {
  getBuiltinToolIds,
  MAP_SEARCH_ROUTE_TOOL_ID,
  OPEN_MAP_ROUTE_TOOL_ID,
  SAVED_PLACES_TOOL_ID
} from '../main/ets/config/BuiltinTools'
import {
  createMapSearchRouteToolDefinition,
  createOpenMapRouteToolDefinition
} from '../main/ets/config/MapTool'
import {
  parseMapSearchRouteToolArguments,
  parseOpenMapRouteToolArguments,
  repairTruncatedMapToolArguments
} from '../main/ets/services/MapToolArgumentParser'

// 旧版工具结果的载荷形状：只有当时存在的字段，没有 visualToken / destination 等后加的字段。
// ArkTS 不允许无类型的对象字面量，这里显式声明以保持 JSON 与线上旧数据一致。
class LegacyMapPlacePayload {
  name: string = ''
  address: string = ''
  latitude: number = 0
  longitude: number = 0
}

class LegacyMapToolResultPayload {
  ok: boolean = true
  action: string = ''
  query: string = ''
  usedCurrentLocation: boolean = false
  places: LegacyMapPlacePayload[] = []
  routes: MapRouteAlternative[] = []
}

class MapBusinessErrorPayload {
  code: number = 0
  message: string = ''

  constructor(code: number, message: string = '') {
    this.code = code
    this.message = message
  }
}

class MapCoordinatePayload {
  latitude: number = 0
  longitude: number = 0

  constructor(latitude: number, longitude: number) {
    this.latitude = latitude
    this.longitude = longitude
  }
}

export default function mapToolTest() {
  describe('mapToolTest', () => {
    it('normalizes_map_actions', 0, () => {
      expect(normalizeMapAction('route')).assertEqual(MAP_ACTION_ROUTE)
      expect(normalizeMapAction('route_plan')).assertEqual(MAP_ACTION_ROUTE)
      expect(normalizeMapAction('unknown')).assertEqual(MAP_ACTION_SEARCH)
    })

    it('normalizes_travel_modes', 0, () => {
      expect(normalizeMapTravelMode('walk')).assertEqual('walking')
      expect(normalizeMapTravelMode('bike')).assertEqual('cycling')
      expect(normalizeMapTravelMode('public_transit')).assertEqual('transit')
      expect(normalizeMapTravelMode(undefined)).assertEqual('driving')
      expect(normalizeMapTravelMode(undefined)).assertEqual(normalizeMapTravelMode('driving'))
    })

    it('omits_departure_timestamp_for_immediate_driving_routes', 0, () => {
      const origin = new MapCoordinatePayload(30.623852430715218, 104.07162581667365)
      const destination = new MapCoordinatePayload(30.572815000000001, 104.06680100000001)
      const params = buildImmediateDrivingRouteParams(origin, destination, 'zh_CN')
      expect(params.departAt === undefined).assertTrue()
      expect(params.alternatives).assertTrue()
      expect(params.origins[0].latitude).assertEqual(origin.latitude)
    })

    it('includes_map_tools_in_builtin_catalog', 0, () => {
      const ids = getBuiltinToolIds()
      expect(ids.includes(MAP_SEARCH_ROUTE_TOOL_ID)).assertTrue()
      expect(ids.includes(OPEN_MAP_ROUTE_TOOL_ID)).assertTrue()
      expect(ids.includes(SAVED_PLACES_TOOL_ID)).assertTrue()
    })

    it('uses_provider_safe_flat_coordinate_fields_in_map_schemas', 0, () => {
      const searchDefinition = createMapSearchRouteToolDefinition()
      const openDefinition = createOpenMapRouteToolDefinition()
      const searchSchema = JSON.stringify(searchDefinition.function.parameters.toJsonObject())
      const openSchema = JSON.stringify(openDefinition.function.parameters.toJsonObject())
      expect(searchSchema.includes('center_latitude')).assertTrue()
      expect(searchSchema.includes('origin_latitude')).assertTrue()
      expect(searchSchema.includes('destination_longitude')).assertTrue()
      expect(searchSchema.includes('show_map')).assertTrue()
      expect(searchSchema.includes('highlight_route_index')).assertTrue()
      expect(searchSchema.includes('"center":{"type":"object"')).assertFalse()
      expect(openSchema.includes('destination_latitude')).assertTrue()
      expect(openSchema.includes('origin_longitude')).assertTrue()
      expect(openSchema.includes('"destination_location":{"type":"object"')).assertFalse()
      expect(searchDefinition.function.description.includes('{"action":"search_places"')).assertTrue()
      expect(searchDefinition.function.description.includes('{action:')).assertFalse()
      expect(searchDefinition.function.description.includes('<家.')).assertFalse()
      expect(openDefinition.function.description.includes('{"action":"navigation"')).assertTrue()
      expect(openDefinition.function.description.includes('<返回值>')).assertFalse()
    })

    it('parses_flat_double_encoded_and_legacy_nested_map_coordinates', 0, () => {
      const flat = parseMapSearchRouteToolArguments(
        '{"action":"plan_route","use_current_location":true,' +
          '"destination_latitude":31.2,"destination_longitude":121.4,"coordinate_type":"gcj02"}'
      )
      expect(flat.destination_location?.latitude).assertEqual(31.2)
      expect(flat.destination_location?.longitude).assertEqual(121.4)

      const nestedJson = '{"action":"search_places","query":"咖啡店",' +
        '"center":{"latitude":30.6,"longitude":104.1}}'
      const doubleEncoded = parseMapSearchRouteToolArguments(JSON.stringify(nestedJson))
      expect(doubleEncoded.center?.latitude).assertEqual(30.6)
      expect(doubleEncoded.center?.longitude).assertEqual(104.1)

      const stringCoordinate = parseOpenMapRouteToolArguments(
        '{"action":"navigation","destination_location":' +
          '"{\\"latitude\\":22.5,\\"longitude\\":114.1}"}'
      )
      expect(stringCoordinate.destination_location?.latitude).assertEqual(22.5)
      expect(stringCoordinate.destination_location?.longitude).assertEqual(114.1)
    })

    it('recovers_fenced_trailing_and_repeated_map_argument_snapshots', 0, () => {
      const fenced = parseMapSearchRouteToolArguments(
        '```json\n{"action":"search_places","query":"博物馆"}\n```'
      )
      expect(fenced.query).assertEqual('博物馆')

      const truncated = '{"action":"plan_route","destination":"上海博物馆"'
      expect(repairTruncatedMapToolArguments(truncated)).assertEqual(`${truncated}}`)
      expect(parseMapSearchRouteToolArguments(truncated).destination).assertEqual('上海博物馆')

      const snapshots = '{"action":"search_places","query":"旧地点"}' +
        '{"action":"search_places","query":"新地点"}'
      expect(parseMapSearchRouteToolArguments(snapshots).query).assertEqual('新地点')
    })

    it('rejects_map_arguments_cut_off_inside_a_string', 0, () => {
      let rejected = false
      try {
        parseMapSearchRouteToolArguments('{"action":"search_places","query":"半截地点')
      } catch (_error) {
        rejected = true
      }
      expect(rejected).assertTrue()
    })

    it('requires_approval_only_when_resolving_saved_place_coordinates', 0, () => {
      const config = createSavedPlacesToolConfig()
      expect(config.permissionLevel).assertEqual(ToolPermissionLevel.READ)
      expect(config.requiresUserApproval).assertFalse()
      expect(requiresToolApproval(config, '{}')).assertFalse()
      expect(requiresToolApproval(config, '{"action":"list"}')).assertFalse()
      expect(requiresToolApproval(config, '{"action":"resolve","label":"家"}')).assertTrue()
      expect(requiresToolApproval(new ToolConfig())).assertFalse()
    })

    it('exposes_saved_place_labels_without_coordinates', 0, () => {
      const place = new SavedPlace()
      place.label = '家'
      place.address = '隐私地址'
      place.latitude = 30.623852
      place.longitude = 104.071626
      const labels = collectSavedPlaceLabels([place])
      expect(labels.length).assertEqual(1)
      expect(labels[0]).assertEqual('家')
      expect(JSON.stringify(labels).includes('隐私地址')).assertFalse()
      expect(JSON.stringify(labels).includes('30.623852')).assertFalse()
    })

    it('retries_only_transient_map_and_location_failures', 0, () => {
      expect(shouldRetryMapOperation(new MapBusinessErrorPayload(1002600010), 0)).assertTrue()
      expect(shouldRetryMapOperation(new MapBusinessErrorPayload(1002600003), 0)).assertTrue()
      expect(shouldRetryMapOperation(new MapBusinessErrorPayload(3301200), 1)).assertTrue()
      expect(shouldRetryMapOperation(new Error('SDK failure without code'), 0)).assertTrue()
      expect(shouldRetryMapOperation(new Object(), 1)).assertTrue()
      expect(shouldRetryMapOperation(new MapBusinessErrorPayload(1002600010), 2)).assertFalse()

      expect(shouldRetryMapOperation(new MapBusinessErrorPayload(1002600004), 0)).assertFalse()
      expect(shouldRetryMapOperation(new MapBusinessErrorPayload(1002600006), 0)).assertFalse()
      expect(shouldRetryMapOperation(new MapBusinessErrorPayload(3301100), 0)).assertFalse()
      expect(shouldRetryMapOperation(new NonRetryableMapError('经纬度超出 Map Kit 支持范围'), 0)).assertFalse()
    })

    it('preserves_non_enumerable_tool_error_details', 0, () => {
      expect(formatToolExecutionError(new Error('地图路线服务超时'))).assertEqual('地图路线服务超时')
      expect(formatToolExecutionError(new MapBusinessErrorPayload(1002600010, 'Server busy')))
        .assertEqual('code=1002600010, message=Server busy')
      expect(formatToolExecutionError(new Object()))
        .assertEqual('未知错误（工具未提供错误码或错误信息）')
    })

    it('builds_map_visualization_for_legacy_tool_results', 0, () => {
      const place = new LegacyMapPlacePayload()
      place.name = '测试咖啡店'
      place.address = '测试地址'
      place.latitude = 31.2304
      place.longitude = 121.4737

      const payload = new LegacyMapToolResultPayload()
      payload.ok = true
      payload.action = MAP_ACTION_SEARCH
      payload.query = '咖啡店'
      payload.usedCurrentLocation = false
      payload.places = [place]

      const content = JSON.stringify(payload)
      const visualization = JSON.parse(getMapKitService().getVisualizationJson(content)) as MapVisualizationData
      expect(visualization.destination?.name).assertEqual('测试咖啡店')
      expect(visualization.places.length).assertEqual(1)
      expect(shouldDisplayMapResult(content)).assertTrue()
    })

    it('supports_show_map_toggle_for_output_area', 0, () => {
      const hiddenRequest = parseMapSearchRouteToolArguments(
        '{"action":"plan_route","origin":"北京站","destination":"首都国际机场","show_map":false}'
      )
      expect(hiddenRequest.show_map).assertEqual(false)

      const hiddenResult = new MapSearchRouteResult()
      hiddenResult.action = MAP_ACTION_ROUTE
      hiddenResult.showMap = false
      hiddenResult.summary = '已规划 1 条路线'
      const hiddenJson = JSON.stringify(hiddenResult)
      expect(shouldDisplayMapResult(hiddenJson)).assertFalse()
      expect(getMapKitService().getVisualizationJson(hiddenJson)).assertEqual('')

      const shownResult = new MapSearchRouteResult()
      shownResult.action = MAP_ACTION_ROUTE
      shownResult.showMap = true
      expect(shouldDisplayMapResult(JSON.stringify(shownResult))).assertTrue()
    })

    it('hides_current_location_when_route_or_search_did_not_use_current_location', 0, () => {
      const remoteRoute = new MapVisualizationData()
      remoteRoute.action = MAP_ACTION_ROUTE
      remoteRoute.usedCurrentLocation = false
      remoteRoute.showCurrentLocation = true
      expect(shouldDisplayCurrentLocationOnMap(remoteRoute)).assertFalse()

      const fromHereRoute = new MapVisualizationData()
      fromHereRoute.action = MAP_ACTION_ROUTE
      fromHereRoute.usedCurrentLocation = true
      fromHereRoute.showCurrentLocation = true
      expect(shouldDisplayCurrentLocationOnMap(fromHereRoute)).assertTrue()
    })

    it('resolves_highlighted_route_index_for_multi_route_maps', 0, () => {
      const request = parseMapSearchRouteToolArguments(
        '{"action":"plan_route","origin":"尖沙咀","destination":"香港大学站","highlight_route_index":2}'
      )
      expect(request.highlight_route_index).assertEqual(2)
      expect(resolveHighlightedRouteIndex([1, 2, 3], 2)).assertEqual(2)
      expect(resolveHighlightedRouteIndex([1, 2, 3], undefined)).assertEqual(1)
      expect(resolveHighlightedRouteIndex([1, 2, 3], 9)).assertEqual(1)
      expect(resolveHighlightedRouteIndex([], 1)).assertEqual(0)
    })
  })
}
