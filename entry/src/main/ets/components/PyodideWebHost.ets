import { webview } from '@kit.ArkWeb'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { getPyodideRuntimeService, PyodideHost } from '../services/PyodideRuntimeService'
import {
  buildPyodideHostHtml,
  PYTHON_CMU_SERIF_BOLD_FONT_URL,
  PYTHON_CMU_SERIF_BOLD_ITALIC_FONT_URL,
  PYTHON_CMU_SERIF_ITALIC_FONT_URL,
  PYTHON_CMU_SERIF_REGULAR_FONT_URL,
  PYTHON_JETBRAINS_MONO_FONT_URL,
  PYTHON_SOURCE_HAN_SERIF_BOLD_FONT_URL,
  PYTHON_SOURCE_HAN_SERIF_BOLD_ITALIC_FONT_URL,
  PYTHON_SOURCE_HAN_SERIF_ITALIC_FONT_URL,
  PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_URL
} from '../services/PyodideHostHtml'
import {
  getSystemFontRegistryService,
  SYSTEM_FONT_MANIFEST_URL,
  SYSTEM_FONT_URL_PREFIX
} from '../services/SystemFontRegistryService'
import {
  extractPyodideRelativePath,
  getPyodideAssetEncoding,
  getPyodideAssetMimeType,
  getPyodideRuntimeCacheService
} from '../services/PyodideRuntimeCacheService'

const DOMAIN = 0x0002
const TAG = 'PyodideWebHost'

// 注入到网页 window.PyodideBridge 的对象，方法由网页 JS 回调
class PyodideBridge {
  private adapter: PyodideHostAdapter

  constructor(adapter: PyodideHostAdapter) {
    this.adapter = adapter
  }

  onNodeReady(generation: number): void {
    if (this.adapter.isCurrent(generation)) getPyodideRuntimeService().onNodeReady()
  }

  onReady(generation: number): void {
    if (this.adapter.isCurrent(generation)) getPyodideRuntimeService().onReady()
  }

  onExecutionStart(requestId: string): void {
    getPyodideRuntimeService().onExecutionStart(requestId)
  }

  onPackageProgress(requestId: string, message: string): void {
    getPyodideRuntimeService().onPackageProgress(requestId, message)
  }

  onResult(requestId: string, json: string): void {
    getPyodideRuntimeService().onResult(requestId, json)
  }

  onError(generation: number, message: string): void {
    if (this.adapter.isCurrent(generation)) getPyodideRuntimeService().onError(message)
  }
}

// PyodideHost 实现：struct 无法 implements 接口，故由普通类承载，持有 WebView 控制器
class PyodideHostAdapter implements PyodideHost {
  private controller: webview.WebviewController | null = null
  private generation: number = 0
  private fullAccess: boolean = false

  isCurrent(generation: number): boolean {
    return this.controller !== null && this.generation === generation
  }

  getDataUrl(): string {
    return 'data:text/html;charset=utf-8,' + encodeURIComponent(buildPyodideHostHtml(this.fullAccess, this.generation))
  }

  setController(controller: webview.WebviewController): void {
    this.controller = controller
    if (this.generation > 0) controller.loadUrl(this.getDataUrl())
  }

  clearController(): void {
    this.controller = null
    this.fullAccess = false
    this.generation++
  }

  runPython(requestId: string, codeB64: string, varsB64: string, packagesB64: string,
    workspaceB64: string): void {
    const controller = this.controller
    if (controller === null) {
      getPyodideRuntimeService().onError('WebView 控制器未就绪')
      return
    }
    const script = `window.__runPythonB64("${requestId}","${codeB64}","${varsB64}",` +
      `"${packagesB64}","${workspaceB64}")`
    try {
      controller.runJavaScript(script)
    } catch (e) {
      hilog.error(DOMAIN, TAG, `runJavaScript failed: ${JSON.stringify(e)}`)
      getPyodideRuntimeService().onError('触发网页执行失败')
    }
  }

  runNode(requestId: string, payloadB64: string): void {
    const controller = this.controller
    if (controller === null) {
      getPyodideRuntimeService().onError('WebView 控制器未就绪')
      return
    }
    const script = `window.__runNodeB64("${requestId}","${payloadB64}")`
    try {
      controller.runJavaScript(script)
    } catch (e) {
      hilog.error(DOMAIN, TAG, `runNode runJavaScript failed: ${JSON.stringify(e)}`)
      getPyodideRuntimeService().onError('触发 Node.js 网页执行失败')
    }
  }

  resetPython(fullAccess: boolean): boolean {
    this.generation++
    this.fullAccess = fullAccess
    try {
      // Navigating tears down the previous worker and applies the new document's download policy.
      this.controller?.loadUrl(this.getDataUrl())
      return true
    } catch (e) {
      hilog.error(DOMAIN, TAG, `reset Python worker failed: ${JSON.stringify(e)}`)
      return false
    }
  }
}

@ComponentV2
export struct PyodideWebHost {
  private controller: webview.WebviewController = new webview.WebviewController()
  private adapter: PyodideHostAdapter = new PyodideHostAdapter()
  private bridge: PyodideBridge = new PyodideBridge(this.adapter)
  private initialUrl: string = this.adapter.getDataUrl()

  private createFontResponse(resource: Resource, mimeType: string): WebResourceResponse {
    const response = new WebResourceResponse()
    response.setResponseData(resource)
    response.setResponseEncoding('binary')
    response.setResponseMimeType(mimeType)
    response.setResponseHeader([
      { headerKey: 'Access-Control-Allow-Origin', headerValue: '*' },
      { headerKey: 'Cache-Control', headerValue: 'public, max-age=31536000, immutable' }
    ])
    response.setResponseCode(200)
    response.setReasonMessage('OK')
    response.setResponseIsReady(true)
    return response
  }

  private createBufferResponse(data: ArrayBuffer, mimeType: string): WebResourceResponse {
    const response = new WebResourceResponse()
    response.setResponseData(data)
    response.setResponseEncoding('binary')
    response.setResponseMimeType(mimeType)
    response.setResponseHeader([
      { headerKey: 'Access-Control-Allow-Origin', headerValue: '*' },
      { headerKey: 'Cache-Control', headerValue: 'public, max-age=31536000, immutable' }
    ])
    response.setResponseCode(200)
    response.setReasonMessage('OK')
    response.setResponseIsReady(true)
    return response
  }

  private createNotFoundResponse(): WebResourceResponse {
    const response = new WebResourceResponse()
    response.setResponseData('')
    response.setResponseEncoding('utf-8')
    response.setResponseMimeType('text/plain')
    response.setResponseHeader([
      { headerKey: 'Access-Control-Allow-Origin', headerValue: '*' }
    ])
    response.setResponseCode(404)
    response.setReasonMessage('Not Found')
    response.setResponseIsReady(true)
    return response
  }

  private createCorsPreflightResponse(): WebResourceResponse {
    const response = new WebResourceResponse()
    response.setResponseData('')
    response.setResponseEncoding('utf-8')
    response.setResponseMimeType('text/plain')
    response.setResponseHeader([
      { headerKey: 'Access-Control-Allow-Origin', headerValue: '*' },
      { headerKey: 'Access-Control-Allow-Methods', headerValue: 'GET, HEAD, OPTIONS' },
      { headerKey: 'Access-Control-Allow-Headers', headerValue: '*' },
      { headerKey: 'Access-Control-Max-Age', headerValue: '86400' }
    ])
    response.setResponseCode(204)
    response.setReasonMessage('No Content')
    response.setResponseIsReady(true)
    return response
  }

  private populatePyodideSuccessResponse(response: WebResourceResponse, data: ArrayBuffer, mimeType: string): void {
    const encoding = getPyodideAssetEncoding(mimeType)
    response.setResponseData(data)
    response.setResponseEncoding(encoding)
    response.setResponseMimeType(mimeType)
    response.setResponseHeader([
      { headerKey: 'Content-Length', headerValue: `${data.byteLength}` },
      { headerKey: 'Access-Control-Allow-Origin', headerValue: '*' },
      { headerKey: 'Cross-Origin-Resource-Policy', headerValue: 'cross-origin' },
      { headerKey: 'Cache-Control', headerValue: 'no-store' }
    ])
    response.setResponseCode(200)
    response.setReasonMessage('OK')
    response.setResponseIsReady(true)
  }

  private populatePyodideErrorResponse(response: WebResourceResponse, statusCode: number,
    reason: string, detail: string): void {
    response.setResponseData(detail)
    response.setResponseEncoding('utf-8')
    response.setResponseMimeType('text/plain')
    response.setResponseHeader([
      { headerKey: 'Access-Control-Allow-Origin', headerValue: '*' },
      { headerKey: 'Cache-Control', headerValue: 'no-store' }
    ])
    response.setResponseCode(statusCode)
    response.setReasonMessage(reason)
    response.setResponseIsReady(true)
  }

  private interceptPyodideAsset(url: string, method: string): WebResourceResponse | null {
    const relPath = extractPyodideRelativePath(url)
    if (relPath === null) {
      return null
    }
    const upperMethod = method.toUpperCase()
    if (upperMethod === 'OPTIONS') {
      return this.createCorsPreflightResponse()
    }
    if (upperMethod !== 'GET' && upperMethod !== 'HEAD') {
      return null
    }

    const mimeType = getPyodideAssetMimeType(relPath)
    const cacheService = getPyodideRuntimeCacheService()
    const cached = cacheService.readCachedAsset(relPath)
    if (cached !== null) {
      const response = new WebResourceResponse()
      this.populatePyodideSuccessResponse(response, cached, mimeType)
      return response
    }

    const response = new WebResourceResponse()
    response.setResponseMimeType(mimeType)
    response.setResponseEncoding(getPyodideAssetEncoding(mimeType))
    response.setResponseIsReady(false)
    cacheService.fetchAndCacheAsset(relPath).then((data: ArrayBuffer) => {
      try {
        this.populatePyodideSuccessResponse(response, data, mimeType)
      } catch (e) {
        hilog.warn(DOMAIN, TAG, `Failed to deliver Pyodide response for ${relPath}: ${JSON.stringify(e)}`)
      }
    }).catch((err: Object) => {
      const message = err instanceof Error && err.message !== '' ? err.message : `${err}`
      hilog.error(DOMAIN, TAG, `Pyodide asset fetch failed (${relPath}): ${message}`)
      try {
        this.populatePyodideErrorResponse(response, 502, 'Bad Gateway', message)
      } catch (_e) {
        // Ignore if the WebView was torn down while the request was in flight.
      }
    })
    return response
  }

  aboutToAppear(): void {
    const hostContext = this.getUIContext().getHostContext()
    getPyodideRuntimeCacheService().initialize(hostContext)
    getSystemFontRegistryService().initialize(hostContext)
    getPyodideRuntimeService().attachHost(this.adapter)
  }

  aboutToDisappear(): void {
    getPyodideRuntimeService().detachHost(this.adapter)
    this.adapter.clearController()
  }

  build() {
    // 1x1 极小隐藏宿主：仅用于在 WebView 内运行 Pyodide。
    // 用 1x1 而非 0 尺寸，确保 WebView 完成渲染初始化并执行 JS。
    Web({ src: this.initialUrl, controller: this.controller })
      .width(1)
      .height(1)
      .opacity(0)
      .hitTestBehavior(HitTestMode.None)
      .javaScriptAccess(true)
      .fileAccess(false)
      .domStorageAccess(false)
      .onInterceptRequest((event) => {
        if (!event) {
          return null
        }
        const url = event.request.getRequestUrl()
        if (url === PYTHON_CMU_SERIF_REGULAR_FONT_URL) {
          return this.createFontResponse(
            $rawfile('fonts/cmu-serif/fonts_/CMU Serif Roman.ttf'),
            'font/ttf'
          )
        }
        if (url === PYTHON_CMU_SERIF_BOLD_FONT_URL) {
          return this.createFontResponse(
            $rawfile('fonts/cmu-serif/fonts_/CMU Serif Bold Extended Roman.ttf'),
            'font/ttf'
          )
        }
        if (url === PYTHON_CMU_SERIF_ITALIC_FONT_URL) {
          return this.createFontResponse(
            $rawfile('fonts/cmu-serif/fonts_/CMU Serif Italic.ttf'),
            'font/ttf'
          )
        }
        if (url === PYTHON_CMU_SERIF_BOLD_ITALIC_FONT_URL) {
          return this.createFontResponse(
            $rawfile('fonts/cmu-serif/fonts_/CMU Serif Bold Extended Italic.ttf'),
            'font/ttf'
          )
        }
        if (url === PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_URL) {
          return this.createFontResponse($rawfile('fonts/SourceHanSerifSC-Regular.otf'), 'font/otf')
        }
        if (url === PYTHON_SOURCE_HAN_SERIF_BOLD_FONT_URL) {
          return this.createFontResponse($rawfile('fonts/SourceHanSerifSC-Bold.otf'), 'font/otf')
        }
        if (url === PYTHON_SOURCE_HAN_SERIF_ITALIC_FONT_URL) {
          return this.createFontResponse($rawfile('fonts/SourceHanSerifSC-Italic.ttf'), 'font/ttf')
        }
        if (url === PYTHON_SOURCE_HAN_SERIF_BOLD_ITALIC_FONT_URL) {
          return this.createFontResponse($rawfile('fonts/SourceHanSerifSC-ItalicBold.ttf'), 'font/ttf')
        }
        if (url === PYTHON_JETBRAINS_MONO_FONT_URL) {
          return this.createFontResponse($rawfile('fonts/JetBrainsMono-Regular.ttf'), 'font/ttf')
        }
        if (url === SYSTEM_FONT_MANIFEST_URL) {
          return this.createBufferResponse(
            getSystemFontRegistryService().buildManifestArrayBuffer(),
            'application/json'
          )
        }
        if (url.startsWith(SYSTEM_FONT_URL_PREFIX)) {
          let decodedName = ''
          try {
            decodedName = decodeURIComponent(url.substring(SYSTEM_FONT_URL_PREFIX.length))
          } catch (_err) {
            return this.createNotFoundResponse()
          }
          const fontEntry = getSystemFontRegistryService().getSystemFont(decodedName)
          if (fontEntry === null) {
            return this.createNotFoundResponse()
          }
          const fontBuf = getSystemFontRegistryService().readSystemFontArrayBuffer(decodedName)
          if (fontBuf === null) {
            return this.createNotFoundResponse()
          }
          return this.createBufferResponse(fontBuf, fontEntry.mimeType)
        }
        const pyodideResponse = this.interceptPyodideAsset(url, event.request.getRequestMethod())
        if (pyodideResponse !== null) {
          return pyodideResponse
        }
        return null
      })
      .onControllerAttached(() => {
        try {
          this.controller.registerJavaScriptProxy(
            this.bridge,
            'PyodideBridge',
            ['onNodeReady', 'onReady', 'onExecutionStart', 'onPackageProgress', 'onResult', 'onError']
          )
          this.adapter.setController(this.controller)
          hilog.info(DOMAIN, TAG, 'Pyodide web controller attached & proxy registered')
        } catch (e) {
          hilog.error(DOMAIN, TAG, `registerJavaScriptProxy failed: ${JSON.stringify(e)}`)
        }
      })
      .onPageEnd((event) => {
        hilog.info(DOMAIN, TAG, `onPageEnd url=${event ? event.url : 'n/a'}`)
      })
      .onConsole((event) => {
        if (event) {
          const msg = event.message
          hilog.info(DOMAIN, TAG, `[web console] ${msg.getMessage()}`)
        }
        return false
      })
      .onErrorReceive((event) => {
        if (event) {
          hilog.error(DOMAIN, TAG,
            `onErrorReceive: ${event.error.getErrorInfo()} url=${event.request.getRequestUrl()}`)
        }
      })
      .onHttpErrorReceive((event) => {
        if (event) {
          hilog.error(DOMAIN, TAG,
            `onHttpErrorReceive: code=${event.response.getResponseCode()} url=${event.request.getRequestUrl()}`)
        }
      })
  }
}
