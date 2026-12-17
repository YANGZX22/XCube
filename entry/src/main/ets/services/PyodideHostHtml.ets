import {
  PYTHON_MAX_OUTPUT_FILES,
  PYTHON_MAX_OUTPUT_FILE_BYTES,
  PYTHON_MAX_OUTPUT_FILE_TOTAL_BYTES,
  PYTHON_MAX_OUTPUT_IMAGES,
  PYTHON_MAX_OUTPUT_IMAGE_BYTES,
  PYTHON_MAX_OUTPUT_IMAGE_TOTAL_BYTES,
  PYTHON_MAX_WORKSPACE_FILES,
  PYTHON_MAX_WORKSPACE_RUN_FILES
} from './PythonSandboxRuntimePolicy'

export const PYODIDE_VERSION: string = '314.0.6'
export const PYODIDE_INDEX_URL: string = `https://cdn.jsdelivr.net/pyodide/v${PYODIDE_VERSION}/full/`
// 314.x requires module workers. ArkWeb versions that cannot load a cross-origin
// module from a Blob worker fall back to the newest pre-314 classic-worker runtime.
export const PYODIDE_COMPAT_VERSION: string = '0.29.4'
export const PYODIDE_COMPAT_INDEX_URL: string =
  `https://cdn.jsdelivr.net/pyodide/v${PYODIDE_COMPAT_VERSION}/full/`
export const PYTHON_CMU_SERIF_REGULAR_FONT_URL: string =
  'https://python-fonts.xcube.invalid/CMUSerif-Regular.ttf'
export const PYTHON_CMU_SERIF_BOLD_FONT_URL: string =
  'https://python-fonts.xcube.invalid/CMUSerif-Bold.ttf'
export const PYTHON_CMU_SERIF_ITALIC_FONT_URL: string =
  'https://python-fonts.xcube.invalid/CMUSerif-Italic.ttf'
export const PYTHON_CMU_SERIF_BOLD_ITALIC_FONT_URL: string =
  'https://python-fonts.xcube.invalid/CMUSerif-BoldItalic.ttf'
export const PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_URL: string =
  'https://python-fonts.xcube.invalid/SourceHanSerifSC-Regular.otf'
export const PYTHON_SOURCE_HAN_SERIF_BOLD_FONT_URL: string =
  'https://python-fonts.xcube.invalid/SourceHanSerifSC-Bold.otf'
export const PYTHON_SOURCE_HAN_SERIF_ITALIC_FONT_URL: string =
  'https://python-fonts.xcube.invalid/SourceHanSerifSC-Italic.ttf'
export const PYTHON_SOURCE_HAN_SERIF_BOLD_ITALIC_FONT_URL: string =
  'https://python-fonts.xcube.invalid/SourceHanSerifSC-BoldItalic.ttf'
export const PYTHON_CMU_SERIF_REGULAR_FONT_PATH: string =
  '/usr/share/fonts/xcube/CMUSerif-Regular.ttf'
export const PYTHON_CMU_SERIF_BOLD_FONT_PATH: string =
  '/usr/share/fonts/xcube/CMUSerif-Bold.ttf'
export const PYTHON_CMU_SERIF_ITALIC_FONT_PATH: string =
  '/usr/share/fonts/xcube/CMUSerif-Italic.ttf'
export const PYTHON_CMU_SERIF_BOLD_ITALIC_FONT_PATH: string =
  '/usr/share/fonts/xcube/CMUSerif-BoldItalic.ttf'
export const PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_PATH: string =
  '/usr/share/fonts/xcube/SourceHanSerifSC-Regular.otf'
export const PYTHON_SOURCE_HAN_SERIF_BOLD_FONT_PATH: string =
  '/usr/share/fonts/xcube/SourceHanSerifSC-Bold.otf'
export const PYTHON_SOURCE_HAN_SERIF_ITALIC_FONT_PATH: string =
  '/usr/share/fonts/xcube/SourceHanSerifSC-Italic.ttf'
export const PYTHON_SOURCE_HAN_SERIF_BOLD_ITALIC_FONT_PATH: string =
  '/usr/share/fonts/xcube/SourceHanSerifSC-BoldItalic.ttf'
export const PYTHON_JETBRAINS_MONO_FONT_URL: string =
  'https://python-fonts.xcube.invalid/JetBrainsMono-Regular.ttf'
export const PYTHON_JETBRAINS_MONO_FONT_PATH: string =
  '/usr/share/fonts/xcube/JetBrainsMono-Regular.ttf'
export const PYTHON_SYSTEM_FONT_ROOT_PATH: string =
  '/usr/share/fonts/system'
// Keep the original regular-font exports for source compatibility.
export const PYTHON_CMU_SERIF_FONT_URL: string = PYTHON_CMU_SERIF_REGULAR_FONT_URL
export const PYTHON_SOURCE_HAN_SERIF_FONT_URL: string = PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_URL
export const PYTHON_CMU_SERIF_FONT_PATH: string = PYTHON_CMU_SERIF_REGULAR_FONT_PATH
export const PYTHON_SOURCE_HAN_SERIF_FONT_PATH: string = PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_PATH
export const PYTHON_FPDF_IMPORT_NAME: string = 'fpdf'
export const PYTHON_FPDF_PACKAGE_NAME: string = 'fpdf2'

// The page itself only coordinates ArkTS and a dedicated worker. Python never runs on
// the WebView main thread, so a timed-out worker can be terminated without freezing the host.
export function buildPyodideHostHtml(fullAccess: boolean, generation: number): string {
  const downloadSources = fullAccess ? 'https:' :
    'https://cdn.jsdelivr.net https://pypi.org https://files.pythonhosted.org https://python-fonts.xcube.invalid'
  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta http-equiv="Content-Security-Policy" content="connect-src blob: data: ${downloadSources}; script-src 'unsafe-inline' 'unsafe-eval' blob: https://cdn.jsdelivr.net; worker-src blob:">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>XCube Python Host</title>
</head>
<body>
<script id="python-worker-source" type="javascript/worker">
  import { loadPyodide as runtimeLoader } from '${PYODIDE_INDEX_URL}pyodide.mjs';

  const PYODIDE_INDEX_URL = '${PYODIDE_INDEX_URL}';
  const PACKAGE_NETWORK_HOSTS = new Set(['cdn.jsdelivr.net', 'pypi.org', 'files.pythonhosted.org']);
  const WORKSPACE_FULL_ACCESS = ${fullAccess};
  const BUILTIN_FONT_URLS = new Set([
    '${PYTHON_CMU_SERIF_REGULAR_FONT_URL}',
    '${PYTHON_CMU_SERIF_BOLD_FONT_URL}',
    '${PYTHON_CMU_SERIF_ITALIC_FONT_URL}',
    '${PYTHON_CMU_SERIF_BOLD_ITALIC_FONT_URL}',
    '${PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_URL}',
    '${PYTHON_SOURCE_HAN_SERIF_BOLD_FONT_URL}',
    '${PYTHON_SOURCE_HAN_SERIF_ITALIC_FONT_URL}',
    '${PYTHON_SOURCE_HAN_SERIF_BOLD_ITALIC_FONT_URL}',
    '${PYTHON_JETBRAINS_MONO_FONT_URL}'
  ]);
  const BUILTIN_FONTS = [
    { url: '${PYTHON_CMU_SERIF_REGULAR_FONT_URL}', path: '${PYTHON_CMU_SERIF_REGULAR_FONT_PATH}' },
    { url: '${PYTHON_CMU_SERIF_BOLD_FONT_URL}', path: '${PYTHON_CMU_SERIF_BOLD_FONT_PATH}' },
    { url: '${PYTHON_CMU_SERIF_ITALIC_FONT_URL}', path: '${PYTHON_CMU_SERIF_ITALIC_FONT_PATH}' },
    { url: '${PYTHON_CMU_SERIF_BOLD_ITALIC_FONT_URL}', path: '${PYTHON_CMU_SERIF_BOLD_ITALIC_FONT_PATH}' },
    { url: '${PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_URL}', path: '${PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_PATH}' },
    { url: '${PYTHON_SOURCE_HAN_SERIF_BOLD_FONT_URL}', path: '${PYTHON_SOURCE_HAN_SERIF_BOLD_FONT_PATH}' },
    { url: '${PYTHON_SOURCE_HAN_SERIF_ITALIC_FONT_URL}', path: '${PYTHON_SOURCE_HAN_SERIF_ITALIC_FONT_PATH}' },
    { url: '${PYTHON_SOURCE_HAN_SERIF_BOLD_ITALIC_FONT_URL}', path: '${PYTHON_SOURCE_HAN_SERIF_BOLD_ITALIC_FONT_PATH}' },
    { url: '${PYTHON_JETBRAINS_MONO_FONT_URL}', path: '${PYTHON_JETBRAINS_MONO_FONT_PATH}' }
  ];
  const AUTO_PACKAGE_BY_IMPORT = new Map([
    ['${PYTHON_FPDF_IMPORT_NAME}', '${PYTHON_FPDF_PACKAGE_NAME}']
  ]);
  const PYTHON_FONT_ROOT = '/usr/share/fonts/xcube';
  const PYTHON_SYSTEM_FONT_ROOT = '${PYTHON_SYSTEM_FONT_ROOT_PATH}';
  const SYSTEM_FONT_MANIFEST_ENDPOINT = 'https://python-fonts.xcube.invalid/system-manifest.json';
  const PYTHON_OUTPUT_ROOT = '/tmp/xcube-python-output';
  const PYTHON_WORKSPACE_ROOT = '/tmp/xcube-python-workspace';
  const MAX_OUTPUT_IMAGES = ${PYTHON_MAX_OUTPUT_IMAGES};
  const MAX_OUTPUT_IMAGE_BYTES = ${PYTHON_MAX_OUTPUT_IMAGE_BYTES};
  const MAX_OUTPUT_IMAGE_TOTAL_BYTES = ${PYTHON_MAX_OUTPUT_IMAGE_TOTAL_BYTES};
  const MAX_OUTPUT_FILES = ${PYTHON_MAX_OUTPUT_FILES};
  const MAX_OUTPUT_FILE_BYTES = ${PYTHON_MAX_OUTPUT_FILE_BYTES};
  const MAX_OUTPUT_FILE_TOTAL_BYTES = ${PYTHON_MAX_OUTPUT_FILE_TOTAL_BYTES};
  const MAX_WORKSPACE_FILES = ${PYTHON_MAX_WORKSPACE_FILES};
  const MAX_WORKSPACE_RUN_FILES = ${PYTHON_MAX_WORKSPACE_RUN_FILES};
  const MAX_OUTPUT_DIRECTORY_ENTRIES = 64;
  const MAX_OUTPUT_DIRECTORY_DEPTH = 4;
  const MAX_WORKSPACE_DIRECTORY_ENTRIES = 640;

  const hostPostMessage = self.postMessage.bind(self);
  const nativeFetch = typeof self.fetch === 'function' ? self.fetch.bind(self) : null;
  let packageNetworkAllowed = true;
  let workspaceRunActive = false;
  let activePackageRequestId = '';
  let builtinFontNetworkAllowed = true;
  let controlToken = '';
  let pyodide = null;
  let initialGlobalKeys = null;
  let initialTmpEntries = new Set(['.', '..', 'xcube-python-output', 'xcube-python-workspace']);
  let builtinFontWarning = '';
  let matplotlibFontsConfigured = false;

  function postHostMessage(message) {
    message.controlToken = controlToken;
    hostPostMessage(message);
  }

  function b64ToUtf8(b64) {
    if (!b64) return '';
    const bin = atob(b64);
    const bytes = Uint8Array.from(bin, (char) => char.charCodeAt(0));
    return new TextDecoder('utf-8').decode(bytes);
  }

  function parseRequestedPackages(packagesB64) {
    if (!packagesB64) return [];
    try {
      const parsed = JSON.parse(b64ToUtf8(packagesB64));
      if (!Array.isArray(parsed)) return [];
      return parsed.filter((item) => typeof item === 'string' && item.length > 0 &&
        (WORKSPACE_FULL_ACCESS || (!item.includes('/') && !item.includes('\\\\') &&
          !item.includes('@') && !item.includes(':'))));
    } catch (e) {
      return [];
    }
  }

  function normalizeWorkspacePath(value) {
    let normalized = typeof value === 'string' ? value.trim().replace(/\\\\/g, '/') : '';
    while (normalized.startsWith('./')) normalized = normalized.substring(2);
    if (normalized === '' || normalized.length > 240 || normalized.startsWith('/')) return '';
    const segments = normalized.split('/');
    if (segments.length > 8) return '';
    for (const segment of segments) {
      if (segment === '' || segment === '.' || segment === '..' ||
          Array.from(segment).some((ch) => ch.charCodeAt(0) < 32 || ch.charCodeAt(0) === 127 ||
            '\\\\/:*?"<>|'.includes(ch))) {
        return '';
      }
    }
    return segments.join('/');
  }

  function workspaceFileBytes(source) {
    const content = source && typeof source.content === 'string' ? source.content : null;
    const encoding = source && source.encoding === undefined ? 'utf8' : source.encoding;
    if (content === null) throw new Error('工作区文件缺少内容');
    if (encoding === 'utf8') return new TextEncoder().encode(content);
    const padding = content.endsWith('==') ? 2 : content.endsWith('=') ? 1 : 0;
    const firstPadding = content.indexOf('=');
    if (encoding !== 'base64' || content.length % 4 !== 0 || /[^A-Za-z0-9+/=]/.test(content) ||
        (firstPadding >= 0 && firstPadding !== content.length - padding)) {
      throw new Error('工作区文件编码无效');
    }
    const bytes = Uint8Array.from(atob(content), (char) => char.charCodeAt(0));
    if (bytes.byteLength !== source.size) throw new Error('工作区文件大小不匹配');
    return bytes;
  }

  function parseWorkspacePayload(workspaceB64) {
    if (!workspaceB64) return null;
    let parsed = null;
    try {
      parsed = JSON.parse(b64ToUtf8(workspaceB64));
    } catch (e) {
      throw new Error('Python 工作区数据不是有效 JSON');
    }
    if (!parsed || !Array.isArray(parsed.files) || !Array.isArray(parsed.runFiles)) {
      throw new Error('Python 工作区数据结构无效');
    }
    if (parsed.files.length > MAX_WORKSPACE_FILES || parsed.runFiles.length > MAX_WORKSPACE_RUN_FILES) {
      throw new Error('Python 工作区文件数量超过限制');
    }
    const files = [];
    const paths = new Set();
    for (const source of parsed.files) {
      const path = normalizeWorkspacePath(source && source.path);
      if (path === '' || paths.has(path)) throw new Error('Python 工作区包含无效或重复路径');
      const bytes = workspaceFileBytes(source);
      const size = bytes.byteLength;
      paths.add(path);
      files.push({ path: path, bytes: bytes, size: size });
    }
    const runFiles = [];
    for (const sourcePath of parsed.runFiles) {
      const path = normalizeWorkspacePath(sourcePath);
      if (path === '' || !path.toLowerCase().endsWith('.py') || !paths.has(path)) {
        throw new Error('待运行的 .py 文件不存在于工作区');
      }
      if (!runFiles.includes(path)) runFiles.push(path);
    }
    const tmpFiles = [];
    const tmpPaths = new Set();
    if (Array.isArray(parsed.tmpFiles)) {
      for (const source of parsed.tmpFiles) {
        const path = normalizeWorkspacePath(source && source.path);
        if (path === '' || tmpPaths.has(path) || path.startsWith('xcube-')) continue;
        const bytes = workspaceFileBytes(source);
        tmpPaths.add(path);
        tmpFiles.push({ path: path, bytes: bytes, size: bytes.byteLength });
      }
    }
    const virtualCwd = typeof parsed.virtualCwd === 'string' ? parsed.virtualCwd.trim() : '';
    // An inline action=run mounts the same files, but has no .py entry list.
    return { files: files, runFiles: runFiles, tmpFiles: tmpFiles, virtualCwd: virtualCwd };
  }

  function isAllowedPackageRequest(input, init) {
    const externalDownloads = WORKSPACE_FULL_ACCESS && workspaceRunActive;
    if (!packageNetworkAllowed && !externalDownloads) return false;
    const method = String((init && init.method) || (input && input.method) || 'GET').toUpperCase();
    if (method !== 'GET' && method !== 'HEAD') return false;
    try {
      const rawUrl = typeof input === 'string' ? input : input.url || input.href;
      const url = new URL(rawUrl, PYODIDE_INDEX_URL);
      return url.protocol === 'https:' && !url.username && !url.password &&
        (externalDownloads || PACKAGE_NETWORK_HOSTS.has(url.hostname));
    } catch (e) {
      return false;
    }
  }

  function isAllowedBuiltinFontRequest(input, init) {
    if (!builtinFontNetworkAllowed) return false;
    const method = init && init.method ? String(init.method).toUpperCase() : 'GET';
    if (method !== 'GET' && method !== 'HEAD') return false;
    try {
      const rawUrl = typeof input === 'string' ? input : input.url;
      const parsed = new URL(rawUrl);
      if (BUILTIN_FONT_URLS.has(parsed.href)) return true;
      return parsed.origin === 'https://python-fonts.xcube.invalid' &&
        (parsed.pathname === '/system-manifest.json' || parsed.pathname.startsWith('/system/'));
    } catch (e) {
      return false;
    }
  }

  function packageRequestName(input) {
    try {
      const rawUrl = typeof input === 'string' ? input : input.url;
      const url = new URL(rawUrl, PYODIDE_INDEX_URL);
      const segments = url.pathname.split('/');
      return segments.length > 0 && segments[segments.length - 1] !== '' ?
        segments[segments.length - 1] : url.hostname;
    } catch (e) {
      return 'package';
    }
  }

  function postPackageProgress(requestId, message) {
    if (requestId === '') return;
    postHostMessage({
      type: 'packageMessage', requestId: requestId, message: String(message)
    });
  }

  function monitorPackageResponse(response, requestId, name) {
    if (!response || !response.ok || !response.body || typeof ReadableStream !== 'function') {
      postPackageProgress(requestId,
        'Package response ' + name + ': HTTP ' + String(response ? response.status : 'unknown'));
      return response;
    }
    const reader = response.body.getReader();
    let receivedBytes = 0;
    let lastReportedBytes = 0;
    let lastReportedAt = Date.now();
    const monitoredBody = new ReadableStream({
      pull(controller) {
        return reader.read().then((chunk) => {
          if (chunk.done) {
            postPackageProgress(requestId,
              'Downloaded ' + name + ' (' + String(receivedBytes) + ' bytes)');
            controller.close();
            return;
          }
          const value = chunk.value;
          receivedBytes += value && typeof value.byteLength === 'number' ? value.byteLength : 0;
          const now = Date.now();
          if (receivedBytes - lastReportedBytes >= 1024 * 1024 || now - lastReportedAt >= 2000) {
            lastReportedBytes = receivedBytes;
            lastReportedAt = now;
            postPackageProgress(requestId,
              'Downloading ' + name + ' (' + String(receivedBytes) + ' bytes)');
          }
          controller.enqueue(value);
        }).catch((error) => {
          postPackageProgress(requestId, 'Download failed ' + name + ': ' +
            (error && error.message ? error.message : String(error)));
          controller.error(error);
        });
      },
      cancel(reason) {
        return reader.cancel(reason);
      }
    });
    return new Response(monitoredBody, {
      status: response.status,
      statusText: response.statusText,
      headers: response.headers
    });
  }

  function isPyodideCdnAssetRequest(input) {
    try {
      const rawUrl = typeof input === 'string' ? input : (input && (input.url || input.href)) || '';
      const url = new URL(rawUrl, PYODIDE_INDEX_URL);
      return url.hostname === 'cdn.jsdelivr.net' && url.pathname.startsWith('/pyodide/');
    } catch (e) {
      return false;
    }
  }

  function ensureWasmMimeResponse(input, response) {
    if (!response || !response.ok) return response;
    const rawUrl = typeof input === 'string' ? input : (input && (input.url || input.href)) || '';
    if (!/\\.wasm(?:[?#]|$)/i.test(rawUrl)) return response;
    const ct = (response.headers && response.headers.get('content-type') || '').trim().toLowerCase();
    if (ct === 'application/wasm') return response;
    const headers = new Headers(response.headers);
    headers.set('content-type', 'application/wasm');
    return new Response(response.body, {
      status: response.status,
      statusText: response.statusText,
      headers: headers
    });
  }

  if (nativeFetch !== null) {
    self.fetch = function (input, init) {
      const isPackageRequest = isAllowedPackageRequest(input, init);
      if (!isPackageRequest && !isAllowedBuiltinFontRequest(input, init)) {
        return Promise.reject(new Error(WORKSPACE_FULL_ACCESS ? '工作区仅支持 HTTPS GET/HEAD 下载' :
          'Python 沙箱禁止用户代码直接访问网络；外部包源请先申请 request_full_access'));
      }
      const options = Object.assign({}, init, { credentials: 'omit' });
      // Pyodide CDN assets are cached persistently in app filesDir by PyodideWebHost.
      // Bypass ArkWeb's shared HTTP cache so upgraded 2.2.15 installs never read stale
      // browser cache entries and always populate the isolated runtime cache.
      if (isPackageRequest && isPyodideCdnAssetRequest(input)) {
        options.cache = 'no-store';
      }
      if (!isPackageRequest || activePackageRequestId === '') {
        return nativeFetch(input, options).then((response) =>
          ensureWasmMimeResponse(input, response)
        );
      }
      const requestId = activePackageRequestId;
      const name = packageRequestName(input);
      postPackageProgress(requestId, 'Downloading ' + name);
      return nativeFetch(input, options).then((response) =>
        monitorPackageResponse(ensureWasmMimeResponse(input, response), requestId, name)
      ).catch((error) => {
        postPackageProgress(requestId, 'Download failed ' + name + ': ' +
          (error && error.message ? error.message : String(error)));
        throw error;
      });
    };
  }

  function deniedCapability(name) {
    return function () {
      throw new Error('Python 沙箱不允许访问 ' + name);
    };
  }

  function hideGlobal(name) {
    try {
      Object.defineProperty(self, name, { configurable: false, writable: false, value: undefined });
    } catch (e) {
      try { self[name] = undefined; } catch (ignored) {}
    }
  }

  function lockWorkerCapabilities() {
    // Package downloads use the guarded fetch above. Other network, code-loading and
    // persistent browser APIs are unavailable to model-generated Python code.
    self.importScripts = deniedCapability('importScripts');
    self.XMLHttpRequest = deniedCapability('XMLHttpRequest');
    self.WebSocket = deniedCapability('WebSocket');
    self.EventSource = deniedCapability('EventSource');
    self.Worker = deniedCapability('Worker');
    self.SharedWorker = deniedCapability('SharedWorker');
    // Keep the JavaScript scheduler primitives intact: Pyodide's webloop and FFI
    // call them after initialization. Outbound messages are authenticated instead.
    hideGlobal('loadPyodide');
    hideGlobal('indexedDB');
    hideGlobal('caches');
  }

  function collectVariables() {
    if (!pyodide || !initialGlobalKeys) return {};
    let serialized = null;
    try {
      // Never call toJs() blindly on modules, DataFrames or arbitrary user objects.
      // Only bounded, exact built-in JSON types are copied out of the sandbox.
      const script = [
        'import json as _xcube_json',
        'import math as _xcube_math',
        '_xcube_skip = object()',
        '_xcube_baseline = set(' + JSON.stringify(Array.from(initialGlobalKeys)) + ')',
        'def _xcube_safe(value, depth=0):',
        '    value_type = type(value)',
        '    if value_type in (type(None), bool, int, str):',
        '        return value',
        '    if value_type is float:',
        '        return value if _xcube_math.isfinite(value) else str(value)',
        '    if depth >= 4:',
        '        return _xcube_skip',
        '    if value_type in (list, tuple):',
        '        if len(value) > 200:',
        '            return _xcube_skip',
        '        converted = []',
        '        for item in value:',
        '            safe_item = _xcube_safe(item, depth + 1)',
        '            if safe_item is _xcube_skip:',
        '                return _xcube_skip',
        '            converted.append(safe_item)',
        '        return converted',
        '    if value_type is dict:',
        '        if len(value) > 200:',
        '            return _xcube_skip',
        '        converted = {}',
        '        for key, item in value.items():',
        '            if type(key) is not str:',
        '                return _xcube_skip',
        '            safe_item = _xcube_safe(item, depth + 1)',
        '            if safe_item is _xcube_skip:',
        '                return _xcube_skip',
        '            converted[key] = safe_item',
        '        return converted',
        '    return _xcube_skip',
        '_xcube_out = {}',
        'for _xcube_name, _xcube_value in list(globals().items()):',
        '    if _xcube_name.startswith("_") or _xcube_name in _xcube_baseline:',
        '        continue',
        '    _xcube_value_safe = _xcube_safe(_xcube_value)',
        '    if _xcube_value_safe is not _xcube_skip:',
        '        _xcube_out[_xcube_name] = _xcube_value_safe',
        '_xcube_json.dumps(_xcube_out, ensure_ascii=False, allow_nan=False)'
      ].join('\\n');
      serialized = pyodide.runPython(script);
      return JSON.parse(String(serialized));
    } catch (e) {
      return {};
    } finally {
      if (serialized && typeof serialized.destroy === 'function') {
        try { serialized.destroy(); } catch (e) {}
      }
    }
  }

  function joinOutputPath(parent, child) {
    return parent.endsWith('/') ? parent + child : parent + '/' + child;
  }

  function removeOutputDirectory(path) {
    if (!pyodide || !pyodide.FS) return;
    let entries = [];
    try { entries = pyodide.FS.readdir(path); } catch (e) { return; }
    for (const name of entries) {
      if (name === '.' || name === '..') continue;
      const childPath = joinOutputPath(path, name);
      try {
        const stat = pyodide.FS.lstat(childPath);
        if (pyodide.FS.isDir(stat.mode) && !pyodide.FS.isLink(stat.mode)) {
          removeOutputDirectory(childPath);
        } else {
          pyodide.FS.unlink(childPath);
        }
      } catch (e) {}
    }
    try { pyodide.FS.rmdir(path); } catch (e) {}
  }

  function clearWorkspaceModuleCache() {
    if (!pyodide) return;
    pyodide.runPython([
      'import importlib as _xcube_cache_importlib',
      'import linecache as _xcube_cache_linecache',
      'import os as _xcube_cache_os',
      'import sys as _xcube_cache_sys',
      '_xcube_cache_root = _xcube_cache_os.path.realpath("' + PYTHON_WORKSPACE_ROOT + '")',
      '_xcube_cache_prefix = _xcube_cache_root + _xcube_cache_os.sep',
      'def _xcube_cache_is_workspace_path(value):',
      '    if not isinstance(value, str) or not value:',
      '        return False',
      '    try:',
      '        resolved = _xcube_cache_os.path.realpath(value)',
      '        return resolved == _xcube_cache_root or resolved.startswith(_xcube_cache_prefix)',
      '    except Exception:',
      '        return False',
      'for _xcube_cache_name, _xcube_cache_module in list(_xcube_cache_sys.modules.items()):',
      '    _xcube_cache_remove = _xcube_cache_is_workspace_path(',
      '        getattr(_xcube_cache_module, "__file__", None))',
      '    if not _xcube_cache_remove:',
      '        _xcube_cache_paths = getattr(_xcube_cache_module, "__path__", ()) or ()',
      '        try:',
      '            _xcube_cache_remove = any(',
      '                _xcube_cache_is_workspace_path(path) for path in _xcube_cache_paths)',
      '        except TypeError:',
      '            _xcube_cache_remove = False',
      '    if _xcube_cache_remove:',
      '        _xcube_cache_sys.modules.pop(_xcube_cache_name, None)',
      'for _xcube_cache_path in list(_xcube_cache_sys.path_importer_cache):',
      '    if _xcube_cache_is_workspace_path(_xcube_cache_path):',
      '        _xcube_cache_sys.path_importer_cache.pop(_xcube_cache_path, None)',
      '_xcube_cache_linecache.clearcache()',
      '_xcube_cache_importlib.invalidate_caches()',
      'del _xcube_cache_is_workspace_path'
    ].join('\\n'));
  }

  function clearUserTmpDirectory() {
    if (!pyodide || !pyodide.FS) return;
    let entries = [];
    try { entries = pyodide.FS.readdir('/tmp'); } catch (e) { return; }
    for (const name of entries) {
      if (name === '.' || name === '..' || initialTmpEntries.has(name) || name.startsWith('xcube-')) continue;
      const childPath = '/tmp/' + name;
      try {
        const stat = pyodide.FS.lstat(childPath);
        if (pyodide.FS.isDir(stat.mode) && !pyodide.FS.isLink(stat.mode)) {
          removeOutputDirectory(childPath);
        } else {
          pyodide.FS.unlink(childPath);
        }
      } catch (e) {}
    }
  }

  function collectUserTmpFiles() {
    const files = [];
    let visitedEntries = 0;
    function walk(path, relativePath, depth) {
      if (depth > 8 || files.length >= MAX_WORKSPACE_FILES || visitedEntries >= MAX_WORKSPACE_DIRECTORY_ENTRIES) return;
      let entries = [];
      try { entries = pyodide.FS.readdir(path).slice().sort(); } catch (e) { return; }
      for (const name of entries) {
        if (name === '.' || name === '..') continue;
        if (depth === 0 && (initialTmpEntries.has(name) || name.startsWith('xcube-'))) continue;
        if (files.length >= MAX_WORKSPACE_FILES || visitedEntries >= MAX_WORKSPACE_DIRECTORY_ENTRIES) return;
        visitedEntries += 1;
        const childPath = joinOutputPath(path, name);
        const childRel = relativePath === '' ? name : relativePath + '/' + name;
        try {
          const stat = pyodide.FS.lstat(childPath);
          if (pyodide.FS.isLink(stat.mode)) continue;
          if (pyodide.FS.isDir(stat.mode)) {
            walk(childPath, childRel, depth + 1);
          } else if (pyodide.FS.isFile(stat.mode) && normalizeWorkspacePath(childRel) !== '') {
            const bytes = pyodide.FS.readFile(childPath, { encoding: 'binary' });
            files.push({ path: childRel, content: bytesToBase64(bytes), size: bytes.byteLength, encoding: 'base64' });
          }
        } catch (e) {}
      }
    }
    walk('/tmp', '', 0);
    return files;
  }

  function prepareWorkspace(payload) {
    // 工作区文件会在同一 Pyodide 会话中被覆盖，但 Python 会持久缓存已 import 的模块。
    // 先移除上一次从工作区加载的模块，避免新源码与旧模块对象混用。
    clearWorkspaceModuleCache();
    removeOutputDirectory(PYTHON_WORKSPACE_ROOT);
    pyodide.FS.mkdirTree(PYTHON_WORKSPACE_ROOT);
    try { pyodide.FS.unlink('/workspace'); } catch (e) {}
    try { pyodide.FS.symlink(PYTHON_WORKSPACE_ROOT, '/workspace'); } catch (e) {}
    for (const file of payload.files) {
      const slashIndex = file.path.lastIndexOf('/');
      if (slashIndex > 0) {
        pyodide.FS.mkdirTree(joinOutputPath(PYTHON_WORKSPACE_ROOT, file.path.substring(0, slashIndex)));
      }
      pyodide.FS.writeFile(
        joinOutputPath(PYTHON_WORKSPACE_ROOT, file.path),
        file.bytes
      );
    }
    clearUserTmpDirectory();
    if (Array.isArray(payload.tmpFiles)) {
      for (const file of payload.tmpFiles) {
        const slashIndex = file.path.lastIndexOf('/');
        if (slashIndex > 0) {
          pyodide.FS.mkdirTree(joinOutputPath('/tmp', file.path.substring(0, slashIndex)));
        }
        pyodide.FS.writeFile(joinOutputPath('/tmp', file.path), file.bytes);
      }
    }
    pyodide.globals.set('PYTHON_WORKSPACE_DIR', PYTHON_WORKSPACE_ROOT);
    pyodide.globals.set('PYTHON_RUN_FILES', pyodide.toPy(payload.runFiles));
    let targetCwd = PYTHON_WORKSPACE_ROOT;
    if (payload.virtualCwd === '/tmp') {
      targetCwd = '/tmp';
    } else if (payload.virtualCwd && payload.virtualCwd.startsWith('/tmp/')) {
      const rel = normalizeWorkspacePath(payload.virtualCwd.substring(5));
      if (rel !== '') {
        targetCwd = joinOutputPath('/tmp', rel);
        try { pyodide.FS.mkdirTree(targetCwd); } catch (e) {}
      }
    } else if (payload.virtualCwd && payload.virtualCwd.startsWith('/workspace/')) {
      const rel = normalizeWorkspacePath(payload.virtualCwd.substring(11));
      if (rel !== '') {
        targetCwd = joinOutputPath(PYTHON_WORKSPACE_ROOT, rel);
        try { pyodide.FS.mkdirTree(targetCwd); } catch (e) {}
      }
    }
    pyodide.FS.chdir(targetCwd);
  }

  function collectWorkspaceFiles(warnings) {
    const files = [];
    let visitedEntries = 0;
    let complete = true;

    function walk(path, relativePath, depth) {
      if (depth > 8) {
        warnings.push('Python 工作区目录层级超过限制，已保留运行前版本: ' + relativePath);
        complete = false;
        return;
      }
      let entries = [];
      try {
        entries = pyodide.FS.readdir(path).slice().sort();
      } catch (e) {
        warnings.push('读取 Python 工作区目录失败: ' + relativePath);
        complete = false;
        return;
      }
      for (const name of entries) {
        if (name === '.' || name === '..') continue;
        if (files.length >= MAX_WORKSPACE_FILES ||
          visitedEntries >= MAX_WORKSPACE_DIRECTORY_ENTRIES) {
          warnings.push('Python 工作区超过可持久化的文件或目录数量，已保留运行前版本');
          complete = false;
          return;
        }
        visitedEntries += 1;
        const childPath = joinOutputPath(path, name);
        const childRelativePath = relativePath === '' ? name : relativePath + '/' + name;
        try {
          const stat = pyodide.FS.lstat(childPath);
          if (pyodide.FS.isLink(stat.mode)) {
            warnings.push('Python 工作区不支持持久化符号链接: ' + childRelativePath);
            complete = false;
            continue;
          }
          if (pyodide.FS.isDir(stat.mode)) {
            walk(childPath, childRelativePath, depth + 1);
          } else if (pyodide.FS.isFile(stat.mode)) {
            if (normalizeWorkspacePath(childRelativePath) === '') {
              warnings.push('Python 工作区包含不安全路径，已保留运行前版本: ' + childRelativePath);
              complete = false;
              continue;
            }
            const bytes = pyodide.FS.readFile(childPath, { encoding: 'binary' });
            files.push({ path: childRelativePath, content: bytesToBase64(bytes),
              size: bytes.byteLength, encoding: 'base64' });
          } else {
            warnings.push('Python 工作区包含不支持的文件类型: ' + childRelativePath);
            complete = false;
          }
        } catch (e) {
          warnings.push('读取 Python 工作区文件失败: ' + childRelativePath);
          complete = false;
        }
      }
    }

    walk(PYTHON_WORKSPACE_ROOT, '', 0);
    return { files: files, complete: complete };
  }

  function clearWorkspaceGlobals() {
    try { pyodide.globals.delete('PYTHON_WORKSPACE_DIR'); } catch (e) {}
    try { pyodide.globals.delete('PYTHON_RUN_FILES'); } catch (e) {}
  }

  function buildImportScanCode(code, workspacePayload) {
    if (workspacePayload === null) return code;
    let combined = code;
    for (const file of workspacePayload.files) {
      if (file.path.toLowerCase().endsWith('.py')) {
        combined += '\\n' + new TextDecoder('utf-8', { fatal: true }).decode(file.bytes);
      }
    }
    return combined;
  }

  function prepareOutputDirectory(requestId) {
    const safeRequestId = String(requestId || 'run').replace(/[^A-Za-z0-9_-]/g, '_');
    const outputDir = joinOutputPath(PYTHON_OUTPUT_ROOT, safeRequestId);
    const previousCwd = pyodide.FS.cwd();
    removeOutputDirectory(outputDir);
    pyodide.FS.mkdirTree(outputDir);
    pyodide.FS.chdir(outputDir);
    pyodide.globals.set('PYTHON_OUTPUT_DIR', outputDir);
    // runpy 的 init_globals 只覆盖入口脚本；被入口 import 的普通模块拥有独立 globals。
    // 同时注入 builtins 与环境变量，让模块复检/二次导入无需猜测内部 /tmp 路径。
    pyodide.runPython([
      'import builtins as _xcube_builtins',
      'import os as _xcube_os',
      "setattr(_xcube_builtins, 'PYTHON_OUTPUT_DIR', PYTHON_OUTPUT_DIR)",
      "_xcube_os.environ['XCUBE_PYTHON_OUTPUT_DIR'] = PYTHON_OUTPUT_DIR",
      "_xcube_os.environ['PYTHON_OUTPUT_DIR'] = PYTHON_OUTPUT_DIR"
    ].join('\\n'));
    return { outputDir: outputDir, previousCwd: previousCwd };
  }

  function clearOutputGlobals() {
    try { pyodide.globals.delete('PYTHON_OUTPUT_DIR'); } catch (e) {}
    try {
      pyodide.runPython([
        'import builtins as _xcube_builtins',
        'import os as _xcube_os',
        "if hasattr(_xcube_builtins, 'PYTHON_OUTPUT_DIR'): delattr(_xcube_builtins, 'PYTHON_OUTPUT_DIR')",
        "_xcube_os.environ.pop('XCUBE_PYTHON_OUTPUT_DIR', None)",
        "_xcube_os.environ.pop('PYTHON_OUTPUT_DIR', None)"
      ].join('\\n'));
    } catch (e) {}
  }

  function detectImageMime(bytes) {
    if (bytes.length >= 8 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e &&
      bytes[3] === 0x47 && bytes[4] === 0x0d && bytes[5] === 0x0a && bytes[6] === 0x1a &&
      bytes[7] === 0x0a) {
      return 'image/png';
    }
    if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
      return 'image/jpeg';
    }
    if (bytes.length >= 6 && bytes[0] === 0x47 && bytes[1] === 0x49 && bytes[2] === 0x46 &&
      bytes[3] === 0x38 && (bytes[4] === 0x37 || bytes[4] === 0x39) && bytes[5] === 0x61) {
      return 'image/gif';
    }
    if (bytes.length >= 12 && bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 &&
      bytes[3] === 0x46 && bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 &&
      bytes[11] === 0x50) {
      return 'image/webp';
    }
    return '';
  }

  function detectFileMime(bytes, name) {
    if (bytes.length >= 5 && bytes[0] === 0x25 && bytes[1] === 0x50 && bytes[2] === 0x44 &&
      bytes[3] === 0x46 && bytes[4] === 0x2d) {
      return 'application/pdf';
    }
    const normalizedName = String(name || '').toLowerCase();
    const dotIndex = normalizedName.lastIndexOf('.');
    const extension = dotIndex >= 0 ? normalizedName.substring(dotIndex + 1) : '';
    const mimeByExtension = {
      'pdf': 'application/pdf',
      'txt': 'text/plain',
      'md': 'text/markdown',
      'csv': 'text/csv',
      'json': 'application/json',
      'xml': 'application/xml',
      'html': 'text/html',
      'htm': 'text/html',
      'svg': 'image/svg+xml',
      'zip': 'application/zip',
      'gz': 'application/gzip',
      'tar': 'application/x-tar',
      'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation'
    };
    const detectedMime = mimeByExtension[extension];
    return typeof detectedMime === 'string' ? detectedMime : 'application/octet-stream';
  }

  function bytesToBase64(bytes) {
    let binary = '';
    const chunkSize = 0x8000;
    for (let offset = 0; offset < bytes.length; offset += chunkSize) {
      const end = Math.min(offset + chunkSize, bytes.length);
      let chunk = '';
      for (let index = offset; index < end; index++) {
        chunk += String.fromCharCode(bytes[index]);
      }
      binary += chunk;
    }
    return btoa(binary);
  }

  function collectOutputArtifacts(outputDir, warnings) {
    const candidates = [];
    let visitedEntries = 0;

    function walk(path, relativePath, depth) {
      if (depth > MAX_OUTPUT_DIRECTORY_DEPTH || visitedEntries >= MAX_OUTPUT_DIRECTORY_ENTRIES) return;
      let entries = [];
      try { entries = pyodide.FS.readdir(path).slice().sort(); } catch (e) { return; }
      for (const name of entries) {
        if (name === '.' || name === '..' || visitedEntries >= MAX_OUTPUT_DIRECTORY_ENTRIES) continue;
        visitedEntries += 1;
        const childPath = joinOutputPath(path, name);
        const childRelativePath = relativePath === '' ? name : relativePath + '/' + name;
        try {
          const stat = pyodide.FS.lstat(childPath);
          if (pyodide.FS.isLink(stat.mode)) continue;
          if (pyodide.FS.isDir(stat.mode)) {
            walk(childPath, childRelativePath, depth + 1);
          } else if (pyodide.FS.isFile(stat.mode)) {
            candidates.push({ path: childPath, name: childRelativePath, size: Number(stat.size) });
          }
        } catch (e) {}
      }
    }

    walk(outputDir, '', 0);
    if (visitedEntries >= MAX_OUTPUT_DIRECTORY_ENTRIES) {
      warnings.push('Python 输出目录文件过多，仅检查前 ' + MAX_OUTPUT_DIRECTORY_ENTRIES + ' 项');
    }

    const artifacts = [];
    let imageCount = 0;
    let imageTotalBytes = 0;
    let fileCount = 0;
    let fileTotalBytes = 0;
    let warnedImageCount = false;
    let warnedFileCount = false;
    for (const candidate of candidates) {
      if (candidate.size <= 0) continue;
      if (candidate.size > Math.max(MAX_OUTPUT_IMAGE_BYTES, MAX_OUTPUT_FILE_BYTES)) {
        warnings.push('文件 ' + candidate.name + ' 超过单文件大小限制，已忽略');
        continue;
      }
      try {
        const bytes = pyodide.FS.readFile(candidate.path, { encoding: 'binary' });
        const imageMimeType = detectImageMime(bytes);
        const isImage = imageMimeType !== '';
        if (isImage) {
          if (imageCount >= MAX_OUTPUT_IMAGES) {
            if (!warnedImageCount) {
              warnings.push('Python 最多保存 ' + MAX_OUTPUT_IMAGES + ' 张图片，其余图片已忽略');
              warnedImageCount = true;
            }
            continue;
          }
          if (bytes.byteLength > MAX_OUTPUT_IMAGE_BYTES) {
            warnings.push('图片 ' + candidate.name + ' 超过单图 ' + MAX_OUTPUT_IMAGE_BYTES + ' 字节限制，已忽略');
            continue;
          }
          if (imageTotalBytes + bytes.byteLength > MAX_OUTPUT_IMAGE_TOTAL_BYTES) {
            warnings.push('Python 图片总大小超过 ' + MAX_OUTPUT_IMAGE_TOTAL_BYTES + ' 字节限制，该图片已忽略');
            continue;
          }
        } else {
          if (fileCount >= MAX_OUTPUT_FILES) {
            if (!warnedFileCount) {
              warnings.push('Python 最多保存 ' + MAX_OUTPUT_FILES + ' 个普通文件，其余文件已忽略');
              warnedFileCount = true;
            }
            continue;
          }
          if (bytes.byteLength > MAX_OUTPUT_FILE_BYTES) {
            warnings.push('文件 ' + candidate.name + ' 超过单文件 ' + MAX_OUTPUT_FILE_BYTES + ' 字节限制，已忽略');
            continue;
          }
          if (fileTotalBytes + bytes.byteLength > MAX_OUTPUT_FILE_TOTAL_BYTES) {
            warnings.push('Python 文件总大小超过 ' + MAX_OUTPUT_FILE_TOTAL_BYTES + ' 字节限制，该文件已忽略');
            continue;
          }
        }
        artifacts.push({
          name: candidate.name,
          kind: isImage ? 'image' : 'file',
          mimeType: isImage ? imageMimeType : detectFileMime(bytes, candidate.name),
          size: bytes.byteLength,
          data: bytesToBase64(bytes)
        });
        if (isImage) {
          imageCount += 1;
          imageTotalBytes += bytes.byteLength;
        } else {
          fileCount += 1;
          fileTotalBytes += bytes.byteLength;
        }
      } catch (e) {
        warnings.push('读取 Python 产物 ' + candidate.name + ' 失败');
      }
    }
    return artifacts;
  }

  function packageCallbacks(requestId, warnings) {
    return {
      messageCallback: (message) => postPackageProgress(requestId, message),
      errorCallback: (message) => {
        warnings.push(String(message));
        postPackageProgress(requestId, 'Package error: ' + String(message));
      }
    };
  }

  function normalizeDistributionName(packageSpec) {
    const spec = String(packageSpec).trim();
    const name = spec.toLowerCase().startsWith('https://') ?
      new URL(spec).pathname.split('/').pop().split('-')[0] : spec;
    const match = name.match(/^[A-Za-z0-9][A-Za-z0-9._-]*/);
    return match ? match[0].replace(/[._-]+/g, '-').toLowerCase() : '';
  }

  function resolveAutoPackages(code, requestedPackages, warnings) {
    const packages = requestedPackages.slice();
    let codeModule = null;
    let importsProxy = null;
    try {
      codeModule = pyodide.pyimport('pyodide.code');
      importsProxy = codeModule.find_imports(code);
      const importedModules = importsProxy.toJs();
      AUTO_PACKAGE_BY_IMPORT.forEach((packageName, importName) => {
        if (!importedModules.includes(importName)) return;
        const alreadyRequested = packages.some((packageSpec) =>
          normalizeDistributionName(packageSpec) === normalizeDistributionName(packageName));
        if (!alreadyRequested) packages.push(packageName);
      });
    } catch (e) {
      warnings.push('自动解析 Python 第三方包失败: ' + (e && e.message ? e.message : String(e)));
    } finally {
      if (importsProxy && typeof importsProxy.destroy === 'function') importsProxy.destroy();
      if (codeModule && typeof codeModule.destroy === 'function') codeModule.destroy();
    }
    return packages;
  }

  async function installRequestedPackages(requestId, packages, warnings) {
    if (packages.length === 0) return;
    const callbacks = packageCallbacks(requestId, warnings);
    await pyodide.loadPackage('micropip', callbacks);
    const micropip = pyodide.pyimport('micropip');
    try {
      for (const packageSpec of packages) {
        postHostMessage({
          type: 'packageMessage', requestId: requestId, message: 'Installing ' +
            (packageSpec.toLowerCase().startsWith('https://') ? packageRequestName(packageSpec) : packageSpec)
        });
        await micropip.install(packageSpec);
      }
    } finally {
      if (micropip && typeof micropip.destroy === 'function') micropip.destroy();
    }
  }

  async function installBuiltinFonts() {
    if (nativeFetch === null) {
      throw new Error('当前 Worker 不支持读取内置字体');
    }
    pyodide.FS.mkdirTree(PYTHON_FONT_ROOT);
    pyodide.FS.mkdirTree(PYTHON_SYSTEM_FONT_ROOT);
    try {
      pyodide.FS.mkdirTree('/system');
      let hasSysFontsLink = false;
      try {
        pyodide.FS.lstat('/system/fonts');
        hasSysFontsLink = true;
      } catch (_e) {}
      if (!hasSysFontsLink) {
        pyodide.FS.symlink(PYTHON_SYSTEM_FONT_ROOT, '/system/fonts');
      }
    } catch (_e) {}

    const failures = [];
    for (const font of BUILTIN_FONTS) {
      try {
        const response = await self.fetch(font.url, { method: 'GET', cache: 'force-cache' });
        if (!response.ok) {
          throw new Error('HTTP ' + String(response.status));
        }
        const bytes = new Uint8Array(await response.arrayBuffer());
        if (bytes.byteLength === 0) {
          throw new Error('字体文件为空');
        }
        pyodide.FS.writeFile(font.path, bytes);
      } catch (e) {
        if (font.path !== '${PYTHON_JETBRAINS_MONO_FONT_PATH}') {
          failures.push(font.path + ': ' + (e && e.message ? e.message : String(e)));
        }
      }
    }

    // Discover and mount native HarmonyOS system fonts (e.g. HarmonyOS Sans SC / HarmonyOS Sans)
    let defaultSansRegular = '${PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_PATH}';
    let defaultSansMedium = '${PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_PATH}';
    let defaultSansBold = '${PYTHON_SOURCE_HAN_SERIF_BOLD_FONT_PATH}';
    let defaultSansLight = '${PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_PATH}';
    try {
      const manifestResp = await self.fetch(SYSTEM_FONT_MANIFEST_ENDPOINT, { method: 'GET', cache: 'no-store' });
      if (manifestResp.ok) {
        const manifestText = await manifestResp.text();
        pyodide.FS.writeFile(PYTHON_SYSTEM_FONT_ROOT + '/fonts.json', new TextEncoder().encode(manifestText));
        const manifest = JSON.parse(manifestText);
        const sysFonts = Array.isArray(manifest && manifest.fonts) ? manifest.fonts : [];
        for (const item of sysFonts) {
          if (!item || !item.preload || !item.url || !item.fileName) continue;
          try {
            const fResp = await self.fetch(item.url, { method: 'GET', cache: 'force-cache' });
            if (!fResp.ok) continue;
            const fBytes = new Uint8Array(await fResp.arrayBuffer());
            if (fBytes.byteLength > 0) {
              pyodide.FS.writeFile(PYTHON_SYSTEM_FONT_ROOT + '/' + item.fileName, fBytes);
            }
          } catch (_fontErr) {}
        }
        const existsMounted = (p) => {
          if (!p) return false;
          try { return Boolean(pyodide.FS.stat(p)); } catch (_e) { return false; }
        };
        if (existsMounted(manifest.defaultSansRegular)) defaultSansRegular = manifest.defaultSansRegular;
        if (existsMounted(manifest.defaultSansMedium)) defaultSansMedium = manifest.defaultSansMedium;
        else defaultSansMedium = defaultSansRegular;
        if (existsMounted(manifest.defaultSansBold)) defaultSansBold = manifest.defaultSansBold;
        else defaultSansBold = defaultSansRegular;
        if (existsMounted(manifest.defaultSansLight)) defaultSansLight = manifest.defaultSansLight;
        else defaultSansLight = defaultSansRegular;
      }
    } catch (_sysErr) {}

    const fontGlobals = {
      PYTHON_FONT_DIR: PYTHON_FONT_ROOT,
      PYTHON_SYSTEM_FONT_DIR: PYTHON_SYSTEM_FONT_ROOT,
      PYTHON_FONT_EN: '${PYTHON_CMU_SERIF_REGULAR_FONT_PATH}',
      PYTHON_FONT_CJK: '${PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_PATH}',
      PYTHON_FONT_EN_REGULAR: '${PYTHON_CMU_SERIF_REGULAR_FONT_PATH}',
      PYTHON_FONT_EN_BOLD: '${PYTHON_CMU_SERIF_BOLD_FONT_PATH}',
      PYTHON_FONT_EN_ITALIC: '${PYTHON_CMU_SERIF_ITALIC_FONT_PATH}',
      PYTHON_FONT_EN_BOLD_ITALIC: '${PYTHON_CMU_SERIF_BOLD_ITALIC_FONT_PATH}',
      PYTHON_FONT_CJK_REGULAR: '${PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_PATH}',
      PYTHON_FONT_CJK_BOLD: '${PYTHON_SOURCE_HAN_SERIF_BOLD_FONT_PATH}',
      PYTHON_FONT_CJK_ITALIC: '${PYTHON_SOURCE_HAN_SERIF_ITALIC_FONT_PATH}',
      PYTHON_FONT_CJK_BOLD_ITALIC: '${PYTHON_SOURCE_HAN_SERIF_BOLD_ITALIC_FONT_PATH}',
      PYTHON_FONT_SANS: defaultSansRegular,
      PYTHON_FONT_SANS_REGULAR: defaultSansRegular,
      PYTHON_FONT_SANS_MEDIUM: defaultSansMedium,
      PYTHON_FONT_SANS_BOLD: defaultSansBold,
      PYTHON_FONT_SANS_LIGHT: defaultSansLight,
      PYTHON_FONT_MONO: '${PYTHON_JETBRAINS_MONO_FONT_PATH}'
    };
    pyodide.globals.set('PYTHON_FONT_DIR', PYTHON_FONT_ROOT);
    pyodide.globals.set('PYTHON_SYSTEM_FONT_DIR', PYTHON_SYSTEM_FONT_ROOT);
    pyodide.globals.set('PYTHON_FONT_EN', '${PYTHON_CMU_SERIF_REGULAR_FONT_PATH}');
    pyodide.globals.set('PYTHON_FONT_CJK', '${PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_PATH}');
    pyodide.globals.set('PYTHON_FONT_EN_REGULAR', '${PYTHON_CMU_SERIF_REGULAR_FONT_PATH}');
    pyodide.globals.set('PYTHON_FONT_EN_BOLD', '${PYTHON_CMU_SERIF_BOLD_FONT_PATH}');
    pyodide.globals.set('PYTHON_FONT_EN_ITALIC', '${PYTHON_CMU_SERIF_ITALIC_FONT_PATH}');
    pyodide.globals.set('PYTHON_FONT_EN_BOLD_ITALIC', '${PYTHON_CMU_SERIF_BOLD_ITALIC_FONT_PATH}');
    pyodide.globals.set('PYTHON_FONT_CJK_REGULAR', '${PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_PATH}');
    pyodide.globals.set('PYTHON_FONT_CJK_BOLD', '${PYTHON_SOURCE_HAN_SERIF_BOLD_FONT_PATH}');
    pyodide.globals.set('PYTHON_FONT_CJK_ITALIC', '${PYTHON_SOURCE_HAN_SERIF_ITALIC_FONT_PATH}');
    pyodide.globals.set('PYTHON_FONT_CJK_BOLD_ITALIC', '${PYTHON_SOURCE_HAN_SERIF_BOLD_ITALIC_FONT_PATH}');
    pyodide.globals.set('PYTHON_FONT_SANS', defaultSansRegular);
    pyodide.globals.set('PYTHON_FONT_SANS_REGULAR', defaultSansRegular);
    pyodide.globals.set('PYTHON_FONT_SANS_MEDIUM', defaultSansMedium);
    pyodide.globals.set('PYTHON_FONT_SANS_BOLD', defaultSansBold);
    pyodide.globals.set('PYTHON_FONT_SANS_LIGHT', defaultSansLight);
    pyodide.globals.set('PYTHON_FONT_MONO', '${PYTHON_JETBRAINS_MONO_FONT_PATH}');

    const pySetupLines = [
      'import builtins as _xcube_builtins',
      'import os as _xcube_os',
      "_xcube_os.environ['XCUBE_PYTHON_FONT_DIR'] = '" + PYTHON_FONT_ROOT + "'",
      "_xcube_os.environ['XCUBE_PYTHON_SYSTEM_FONT_DIR'] = '" + PYTHON_SYSTEM_FONT_ROOT + "'",
      "_xcube_os.environ['XCUBE_PYTHON_FONT_EN'] = '${PYTHON_CMU_SERIF_REGULAR_FONT_PATH}'",
      "_xcube_os.environ['XCUBE_PYTHON_FONT_CJK'] = '${PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_PATH}'",
      "_xcube_os.environ['XCUBE_PYTHON_FONT_EN_REGULAR'] = '${PYTHON_CMU_SERIF_REGULAR_FONT_PATH}'",
      "_xcube_os.environ['XCUBE_PYTHON_FONT_EN_BOLD'] = '${PYTHON_CMU_SERIF_BOLD_FONT_PATH}'",
      "_xcube_os.environ['XCUBE_PYTHON_FONT_EN_ITALIC'] = '${PYTHON_CMU_SERIF_ITALIC_FONT_PATH}'",
      "_xcube_os.environ['XCUBE_PYTHON_FONT_EN_BOLD_ITALIC'] = '${PYTHON_CMU_SERIF_BOLD_ITALIC_FONT_PATH}'",
      "_xcube_os.environ['XCUBE_PYTHON_FONT_CJK_REGULAR'] = '${PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_PATH}'",
      "_xcube_os.environ['XCUBE_PYTHON_FONT_CJK_BOLD'] = '${PYTHON_SOURCE_HAN_SERIF_BOLD_FONT_PATH}'",
      "_xcube_os.environ['XCUBE_PYTHON_FONT_CJK_ITALIC'] = '${PYTHON_SOURCE_HAN_SERIF_ITALIC_FONT_PATH}'",
      "_xcube_os.environ['XCUBE_PYTHON_FONT_CJK_BOLD_ITALIC'] = '${PYTHON_SOURCE_HAN_SERIF_BOLD_ITALIC_FONT_PATH}'",
      "_xcube_os.environ['XCUBE_PYTHON_FONT_SANS'] = " + JSON.stringify(defaultSansRegular),
      "_xcube_os.environ['XCUBE_PYTHON_FONT_SANS_REGULAR'] = " + JSON.stringify(defaultSansRegular),
      "_xcube_os.environ['XCUBE_PYTHON_FONT_SANS_MEDIUM'] = " + JSON.stringify(defaultSansMedium),
      "_xcube_os.environ['XCUBE_PYTHON_FONT_SANS_BOLD'] = " + JSON.stringify(defaultSansBold),
      "_xcube_os.environ['XCUBE_PYTHON_FONT_SANS_LIGHT'] = " + JSON.stringify(defaultSansLight),
      "_xcube_os.environ['XCUBE_PYTHON_FONT_MONO'] = '${PYTHON_JETBRAINS_MONO_FONT_PATH}'"
    ];
    for (const [gKey, gVal] of Object.entries(fontGlobals)) {
      pySetupLines.push('setattr(_xcube_builtins, ' + JSON.stringify(gKey) + ', ' + JSON.stringify(gVal) + ')');
    }
    pyodide.runPython(pySetupLines.join('\\n'));
    if (failures.length > 0) {
      throw new Error(failures.join('; '));
    }
  }

  function configureMatplotlibFonts(warnings) {
    if (matplotlibFontsConfigured) return;
    let configured = null;
    try {
      configured = pyodide.runPython([
        'import importlib.util as _xcube_importlib_util',
        'import json as _xcube_json',
        'import os as _xcube_os',
        "_xcube_has_matplotlib = _xcube_importlib_util.find_spec('matplotlib') is not None",
        'if _xcube_has_matplotlib:',
        '    import matplotlib as _xcube_matplotlib',
        '    from matplotlib import font_manager as _xcube_font_manager',
        "    for _xcube_font_path in ('${PYTHON_CMU_SERIF_REGULAR_FONT_PATH}', '${PYTHON_CMU_SERIF_BOLD_FONT_PATH}', '${PYTHON_CMU_SERIF_ITALIC_FONT_PATH}', '${PYTHON_CMU_SERIF_BOLD_ITALIC_FONT_PATH}', '${PYTHON_SOURCE_HAN_SERIF_REGULAR_FONT_PATH}', '${PYTHON_SOURCE_HAN_SERIF_BOLD_FONT_PATH}', '${PYTHON_SOURCE_HAN_SERIF_ITALIC_FONT_PATH}', '${PYTHON_SOURCE_HAN_SERIF_BOLD_ITALIC_FONT_PATH}', '${PYTHON_JETBRAINS_MONO_FONT_PATH}'):",
        '        if _xcube_os.path.isfile(_xcube_font_path):',
        '            _xcube_font_manager.fontManager.addfont(_xcube_font_path)',
        '    _xcube_cjk_style_aliases = (',
        "        ('${PYTHON_SOURCE_HAN_SERIF_ITALIC_FONT_PATH}', 'italic', 400),",
        "        ('${PYTHON_SOURCE_HAN_SERIF_BOLD_ITALIC_FONT_PATH}', 'italic', 700),",
        '    )',
        '    for _xcube_font_path, _xcube_style, _xcube_weight in _xcube_cjk_style_aliases:',
        '        if _xcube_os.path.isfile(_xcube_font_path):',
        '            _xcube_font_manager.fontManager.ttflist.append(_xcube_font_manager.FontEntry(',
        "                fname=_xcube_font_path, name='Source Han Serif SC', style=_xcube_style,",
        "                variant='normal', weight=_xcube_weight, stretch='normal', size='scalable'))",
        "    _xcube_sys_dir = '${PYTHON_SYSTEM_FONT_ROOT_PATH}'",
        '    if _xcube_os.path.isdir(_xcube_sys_dir):',
        '        for _xcube_fn in sorted(_xcube_os.listdir(_xcube_sys_dir)):',
        "            if _xcube_fn.lower().endswith(('.ttf', '.otf', '.ttc')):",
        '                _xcube_fp = _xcube_os.path.join(_xcube_sys_dir, _xcube_fn)',
        '                try:',
        '                    _xcube_font_manager.fontManager.addfont(_xcube_fp)',
        '                except Exception:',
        '                    pass',
        "        _xcube_manifest_path = _xcube_os.path.join(_xcube_sys_dir, 'fonts.json')",
        '        if _xcube_os.path.isfile(_xcube_manifest_path):',
        '            try:',
        "                with open(_xcube_manifest_path, 'r', encoding='utf-8') as _xcube_mf:",
        '                    _xcube_mdata = _xcube_json.load(_xcube_mf)',
        '                _xcube_existing_pairs = set((e.name, e.weight, e.style) for e in _xcube_font_manager.fontManager.ttflist)',
        "                for _xcube_item in _xcube_mdata.get('fonts', []):",
        "                    _xcube_vp = _xcube_item.get('virtualPath', '')",
        "                    _xcube_fam = _xcube_item.get('family', '')",
        '                    if not _xcube_vp or not _xcube_fam or not _xcube_os.path.isfile(_xcube_vp):',
        '                        continue',
        "                    _xcube_st = 'italic' if _xcube_item.get('italic') else 'normal'",
        "                    _xcube_wt = int(_xcube_item.get('weight', 400))",
        '                    if (_xcube_fam, _xcube_wt, _xcube_st) not in _xcube_existing_pairs:',
        '                        _xcube_font_manager.fontManager.ttflist.append(_xcube_font_manager.FontEntry(',
        "                            fname=_xcube_vp, name=_xcube_fam, style=_xcube_st,",
        "                            variant='normal', weight=_xcube_wt, stretch='normal', size='scalable'))",
        '                        _xcube_existing_pairs.add((_xcube_fam, _xcube_wt, _xcube_st))',
        "                _xcube_hmos_base = _xcube_mdata.get('defaultSansRegular', '')",
        "                if _xcube_hmos_base and _xcube_os.path.isfile(_xcube_hmos_base) and 'harmonyos' in _xcube_hmos_base.lower():",
        '                    for _xcube_alias_fam in ("HarmonyOS Sans SC", "HarmonyOS Sans"):',
        '                        for _xcube_w in (100, 300, 400, 500, 700, 900):',
        "                            if (_xcube_alias_fam, _xcube_w, 'normal') not in _xcube_existing_pairs:",
        '                                _xcube_font_manager.fontManager.ttflist.append(_xcube_font_manager.FontEntry(',
        "                                    fname=_xcube_hmos_base, name=_xcube_alias_fam, style='normal',",
        "                                    variant='normal', weight=_xcube_w, stretch='normal', size='scalable'))",
        "                                _xcube_existing_pairs.add((_xcube_alias_fam, _xcube_w, 'normal'))",
        '            except Exception:',
        '                pass',
        "    _xcube_findfont_cache = getattr(_xcube_font_manager.fontManager, '_findfont_cached', None)",
        "    if _xcube_findfont_cache is not None and hasattr(_xcube_findfont_cache, 'cache_clear'):",
        '        _xcube_findfont_cache.cache_clear()',
        "    _xcube_matplotlib.rcParams['font.family'] = ['CMU Serif', 'Source Han Serif SC', 'DejaVu Serif']",
        "    _xcube_matplotlib.rcParams['font.serif'] = ['CMU Serif', 'Source Han Serif SC', 'DejaVu Serif']",
        "    _xcube_matplotlib.rcParams['font.sans-serif'] = ['HarmonyOS Sans SC', 'HarmonyOS Sans', 'Noto Sans CJK SC', 'Source Han Serif SC', 'DejaVu Sans']",
        "    _xcube_matplotlib.rcParams['font.monospace'] = ['JetBrains Mono', 'HarmonyOS Sans SC', 'DejaVu Sans Mono']",
        "    _xcube_matplotlib.rcParams['axes.unicode_minus'] = False",
        '_xcube_has_matplotlib'
      ].join('\\n'));
      matplotlibFontsConfigured = Boolean(configured);
    } catch (e) {
      warnings.push('配置 Matplotlib 中英文字体失败: ' + (e && e.message ? e.message : String(e)));
    } finally {
      if (configured && typeof configured.destroy === 'function') {
        try { configured.destroy(); } catch (e) {}
      }
    }
  }

  async function runPython(request) {
    const result = {
      ok: true, stdout: [], result: '', variables: {}, warnings: [], error: '', artifacts: [],
      workspaceFiles: [], workspaceCaptured: false
    };
    if (!pyodide) {
      result.ok = false;
      result.error = 'Pyodide 尚未就绪';
      postHostMessage({ type: 'result', requestId: request.requestId, result: result });
      return;
    }
    if (builtinFontWarning !== '') {
      result.warnings.push(builtinFontWarning);
    }

    const stdout = [];
    pyodide.setStdout({ batched: (message) => stdout.push(message) });
    pyodide.setStderr({ batched: (message) => stdout.push(message) });

    let outputContext = null;
    let workspacePayload = null;
    let workspacePrepared = false;
    try {
      const code = b64ToUtf8(request.codeB64);
      const variablesJson = b64ToUtf8(request.varsB64);
      const requestedPackages = parseRequestedPackages(request.packagesB64);
      workspacePayload = parseWorkspacePayload(request.workspaceB64);
      const importScanCode = buildImportScanCode(code, workspacePayload);
      const packagesToInstall = resolveAutoPackages(importScanCode, requestedPackages, result.warnings);

      workspaceRunActive = true;
      packageNetworkAllowed = true;
      activePackageRequestId = request.requestId;
      try {
        const wheels = packagesToInstall.filter((spec) => spec.toLowerCase().startsWith('https://'));
        const namedPackages = packagesToInstall.filter((spec) => !spec.toLowerCase().startsWith('https://'));
        await installRequestedPackages(request.requestId, wheels, result.warnings);
        await pyodide.loadPackagesFromImports(
          importScanCode,
          packageCallbacks(request.requestId, result.warnings)
        );
        await installRequestedPackages(request.requestId, namedPackages, result.warnings);
      } finally {
        activePackageRequestId = '';
        packageNetworkAllowed = false;
      }
      configureMatplotlibFonts(result.warnings);

      postHostMessage({ type: 'executionStarted', requestId: request.requestId });

      outputContext = prepareOutputDirectory(request.requestId);
      if (workspacePayload !== null) {
        prepareWorkspace(workspacePayload);
        workspacePrepared = true;
      }

      if (variablesJson) {
        let variables = {};
        try { variables = JSON.parse(variablesJson); } catch (e) { variables = {}; }
        for (const key of Object.keys(variables)) {
          if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(key)) {
            pyodide.globals.set(key, pyodide.toPy(variables[key]));
          }
        }
      }

      const returned = await pyodide.runPythonAsync(code);
      result.stdout = stdout;
      if (returned !== undefined && returned !== null) {
        result.result = typeof returned.toString === 'function' ? returned.toString() : String(returned);
        if (typeof returned.destroy === 'function') {
          try { returned.destroy(); } catch (e) {}
        }
      }
      result.variables = collectVariables();
    } catch (e) {
      activePackageRequestId = '';
      packageNetworkAllowed = false;
      result.ok = false;
      result.stdout = stdout;
      result.error = e && e.message ? e.message : String(e);
    } finally {
      workspaceRunActive = false;
      if (outputContext !== null) {
        try {
          result.artifacts = collectOutputArtifacts(outputContext.outputDir, result.warnings);
        } catch (e) {
          result.warnings.push('收集 Python 文件产物失败: ' + (e && e.message ? e.message : String(e)));
        }
        if (workspacePrepared) {
          try {
            const workspaceCapture = collectWorkspaceFiles(result.warnings);
            result.workspaceFiles = workspaceCapture.files;
            result.workspaceCaptured = workspaceCapture.complete;
          } catch (e) {
            result.warnings.push('同步 Python 工作区失败: ' + (e && e.message ? e.message : String(e)));
          }
          try {
            result.tmpFiles = collectUserTmpFiles();
            result.tmpCaptured = true;
          } catch (e) {}
          clearUserTmpDirectory();
        }
        try { pyodide.FS.chdir(outputContext.previousCwd); } catch (e) {}
        removeOutputDirectory(outputContext.outputDir);
      }
      clearOutputGlobals();
      clearWorkspaceGlobals();
      removeOutputDirectory(PYTHON_WORKSPACE_ROOT);
    }
    postHostMessage({ type: 'result', requestId: request.requestId, result: result });
  }

  async function initializeRuntime() {
    try {
      if (typeof runtimeLoader !== 'function') {
        throw new Error('pyodide.mjs 未在模块 Worker 内完成初始化');
      }
      pyodide = await runtimeLoader({ indexURL: PYODIDE_INDEX_URL });
      packageNetworkAllowed = false;
      lockWorkerCapabilities();
      try {
        await installBuiltinFonts();
      } catch (e) {
        builtinFontWarning = '内置绘图字体加载失败: ' + (e && e.message ? e.message : String(e));
      } finally {
        builtinFontNetworkAllowed = false;
      }
      // Do not report ready until the asynchronous Python/JavaScript bridge itself
      // has executed successfully. A synchronous load alone cannot catch webloop breakage.
      await pyodide.runPythonAsync('import math\\nassert math.sqrt(81) == 9');
      const keysProxy = pyodide.runPython('list(globals().keys())');
      initialGlobalKeys = new Set(keysProxy.toJs());
      initialGlobalKeys.add('PYTHON_OUTPUT_DIR');
      initialGlobalKeys.add('PYTHON_WORKSPACE_DIR');
      initialGlobalKeys.add('PYTHON_RUN_FILES');
      keysProxy.destroy();
      try {
        const tmpSnapshot = pyodide.FS.readdir('/tmp');
        initialTmpEntries = new Set(tmpSnapshot.concat(['xcube-python-output', 'xcube-python-workspace']));
      } catch (e) {}
      postHostMessage({ type: 'ready' });
    } catch (e) {
      packageNetworkAllowed = false;
      postHostMessage({ type: 'fatalError', message: 'Pyodide 加载失败: ' +
        (e && e.message ? e.message : String(e)) });
    }
  }

  self.addEventListener('message', (event) => {
    const message = event.data || {};
    if (message.type === 'initialize' && controlToken === '') {
      controlToken = String(message.controlToken || '');
      if (controlToken !== '') initializeRuntime();
      return;
    }
    if (message.controlToken !== controlToken || controlToken === '') return;
    if (message.type === 'run') runPython(message);
  });
</script>
<script id="node-worker-source" type="javascript/worker">
  const hostPost = self.postMessage.bind(self);
  let nodeToken = '';

  function lockNodeCapabilities() {
    const deny = (name) => function () {
      throw new Error('Node.js 沙箱禁止直接访问浏览器接口 ' + name);
    };
    self.fetch = deny('fetch');
    self.importScripts = deny('importScripts');
    self.XMLHttpRequest = deny('XMLHttpRequest');
    self.WebSocket = deny('WebSocket');
    self.EventSource = deny('EventSource');
    self.Worker = deny('Worker');
    self.SharedWorker = deny('SharedWorker');
    try { Object.defineProperty(self, 'indexedDB', { value: undefined }); } catch (e) {}
    try { Object.defineProperty(self, 'caches', { value: undefined }); } catch (e) {}
  }
  lockNodeCapabilities();

  function b64ToBytes(b64) {
    if (!b64) return new Uint8Array(0);
    const bin = atob(b64);
    const out = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  }

  function bytesToB64(bytes) {
    let bin = '';
    const step = 0x8000;
    for (let off = 0; off < bytes.length; off += step) {
      const end = Math.min(off + step, bytes.length);
      let s = '';
      for (let i = off; i < end; i++) s += String.fromCharCode(bytes[i]);
      bin += s;
    }
    return btoa(bin);
  }

  function b64ToUtf8(b64) {
    return new TextDecoder('utf-8').decode(b64ToBytes(b64));
  }

  function normPosix(p) {
    const str = String(p || '/').replace(/\\\\/g, '/');
    const abs = str.startsWith('/');
    const parts = str.split('/');
    const out = [];
    for (const seg of parts) {
      if (!seg || seg === '.') continue;
      if (seg === '..') {
        if (out.length > 0 && out[out.length - 1] !== '..') out.pop();
        else if (!abs) out.push('..');
      } else {
        out.push(seg);
      }
    }
    const joined = out.join('/');
    return abs ? '/' + joined : (joined || '.');
  }

  function resolvePosix(cwd, ...segments) {
    let resolved = '';
    let isAbs = false;
    for (let i = segments.length - 1; i >= 0 && !isAbs; i--) {
      const s = String(segments[i] || '');
      if (!s) continue;
      resolved = resolved ? s + '/' + resolved : s;
      isAbs = s.startsWith('/');
    }
    if (!isAbs) {
      resolved = String(cwd || '/workspace') + (resolved ? '/' + resolved : '');
    }
    return normPosix(resolved);
  }

  class SandboxBuffer extends Uint8Array {
    static from(input, encoding) {
      if (input instanceof Uint8Array) {
        const b = new SandboxBuffer(input.byteLength);
        b.set(input);
        return b;
      }
      if (Array.isArray(input)) {
        const b = new SandboxBuffer(input.length);
        for (let i = 0; i < input.length; i++) b[i] = input[i] & 0xFF;
        return b;
      }
      const str = String(input === undefined || input === null ? '' : input);
      const enc = String(encoding || 'utf8').toLowerCase();
      if (enc === 'base64') {
        const raw = b64ToBytes(str.replace(/\\s+/g, ''));
        const b = new SandboxBuffer(raw.byteLength);
        b.set(raw);
        return b;
      }
      if (enc === 'hex') {
        const clean = str.replace(/[^0-9a-fA-F]/g, '');
        const b = new SandboxBuffer(Math.floor(clean.length / 2));
        for (let i = 0; i < b.byteLength; i++) {
          b[i] = parseInt(clean.substring(i * 2, i * 2 + 2), 16);
        }
        return b;
      }
      if (enc === 'latin1' || enc === 'binary') {
        const b = new SandboxBuffer(str.length);
        for (let i = 0; i < str.length; i++) b[i] = str.charCodeAt(i) & 0xFF;
        return b;
      }
      const raw = new TextEncoder().encode(str);
      const b = new SandboxBuffer(raw.byteLength);
      b.set(raw);
      return b;
    }
    static alloc(size, fill) {
      const b = new SandboxBuffer(Math.max(0, size | 0));
      if (fill !== undefined) {
        if (typeof fill === 'number') b.fill(fill & 0xFF);
        else if (typeof fill === 'string' && fill.length > 0) b.fill(fill.charCodeAt(0) & 0xFF);
      }
      return b;
    }
    static allocUnsafe(size) {
      return new SandboxBuffer(Math.max(0, size | 0));
    }
    static isBuffer(obj) {
      return obj instanceof SandboxBuffer || obj instanceof Uint8Array;
    }
    static byteLength(str, encoding) {
      return SandboxBuffer.from(str, encoding).byteLength;
    }
    static concat(list, totalLength) {
      let len = totalLength;
      if (len === undefined) {
        len = 0;
        for (const item of list) len += item.byteLength;
      }
      const out = new SandboxBuffer(len);
      let off = 0;
      for (const item of list) {
        const take = Math.min(item.byteLength, len - off);
        if (take <= 0) break;
        out.set(item.subarray(0, take), off);
        off += take;
      }
      return out;
    }
    toString(encoding, start, end) {
      const sub = this.subarray(start || 0, end === undefined ? this.byteLength : end);
      const enc = String(encoding || 'utf8').toLowerCase();
      if (enc === 'base64') return bytesToB64(sub);
      if (enc === 'hex') {
        let h = '';
        for (let i = 0; i < sub.byteLength; i++) {
          const s = sub[i].toString(16);
          h += s.length === 1 ? '0' + s : s;
        }
        return h;
      }
      if (enc === 'latin1' || enc === 'binary') {
        let s = '';
        for (let i = 0; i < sub.byteLength; i++) s += String.fromCharCode(sub[i]);
        return s;
      }
      return new TextDecoder('utf-8').decode(sub);
    }
    equals(other) {
      if (!(other instanceof Uint8Array) || other.byteLength !== this.byteLength) return false;
      for (let i = 0; i < this.byteLength; i++) if (this[i] !== other[i]) return false;
      return true;
    }
    toJSON() {
      return { type: 'Buffer', data: Array.from(this) };
    }
  }

  function sha256BytesJs(input) {
    const K = [
      0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
      0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
      0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
      0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
      0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
      0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
      0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
      0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
    ];
    const rotr = (x, n) => ((x >>> n) | (x << (32 - n))) >>> 0;
    const bitLen = input.byteLength * 8;
    const padLen = ((56 - ((input.byteLength + 1) % 64)) + 64) % 64;
    const msg = new Uint8Array(input.byteLength + 1 + padLen + 8);
    msg.set(input, 0);
    msg[input.byteLength] = 0x80;
    const hi = Math.floor(bitLen / 0x100000000) >>> 0;
    const lo = bitLen >>> 0;
    const o = msg.byteLength - 8;
    msg[o] = (hi >>> 24) & 0xFF; msg[o+1] = (hi >>> 16) & 0xFF; msg[o+2] = (hi >>> 8) & 0xFF; msg[o+3] = hi & 0xFF;
    msg[o+4] = (lo >>> 24) & 0xFF; msg[o+5] = (lo >>> 16) & 0xFF; msg[o+6] = (lo >>> 8) & 0xFF; msg[o+7] = lo & 0xFF;
    let h0=0x6a09e667,h1=0xbb67ae85,h2=0x3c6ef372,h3=0xa54ff53a,h4=0x510e527f,h5=0x9b05688c,h6=0x1f83d9ab,h7=0x5be0cd19;
    const w = new Uint32Array(64);
    for (let off = 0; off < msg.byteLength; off += 64) {
      for (let j = 0; j < 16; j++) {
        const p = off + j * 4;
        w[j] = ((msg[p]<<24)|(msg[p+1]<<16)|(msg[p+2]<<8)|msg[p+3]) >>> 0;
      }
      for (let j = 16; j < 64; j++) {
        const s0 = (rotr(w[j-15],7)^rotr(w[j-15],18)^(w[j-15]>>>3))>>>0;
        const s1 = (rotr(w[j-2],17)^rotr(w[j-2],19)^(w[j-2]>>>10))>>>0;
        w[j] = (w[j-16] + s0 + w[j-7] + s1) >>> 0;
      }
      let a=h0,b=h1,c=h2,d=h3,e=h4,f=h5,g=h6,h=h7;
      for (let j = 0; j < 64; j++) {
        const S1 = (rotr(e,6)^rotr(e,11)^rotr(e,25))>>>0;
        const ch = ((e&f)^((~e)&g))>>>0;
        const t1 = (h + S1 + ch + K[j] + w[j]) >>> 0;
        const S0 = (rotr(a,2)^rotr(a,13)^rotr(a,22))>>>0;
        const maj = ((a&b)^(a&c)^(b&c))>>>0;
        const t2 = (S0 + maj) >>> 0;
        h=g; g=f; f=e; e=(d+t1)>>>0; d=c; c=b; b=a; a=(t1+t2)>>>0;
      }
      h0=(h0+a)>>>0; h1=(h1+b)>>>0; h2=(h2+c)>>>0; h3=(h3+d)>>>0;
      h4=(h4+e)>>>0; h5=(h5+f)>>>0; h6=(h6+g)>>>0; h7=(h7+h)>>>0;
    }
    const out = new SandboxBuffer(32);
    const words = [h0,h1,h2,h3,h4,h5,h6,h7];
    for (let i = 0; i < 8; i++) {
      out[i*4] = (words[i]>>>24)&0xFF;
      out[i*4+1] = (words[i]>>>16)&0xFF;
      out[i*4+2] = (words[i]>>>8)&0xFF;
      out[i*4+3] = words[i]&0xFF;
    }
    return out;
  }

  function formatInspect(val, depth) {
    if (depth === undefined) depth = 0;
    if (val === null) return 'null';
    if (val === undefined) return 'undefined';
    if (typeof val === 'string') return depth === 0 ? val : JSON.stringify(val);
    if (typeof val === 'number' || typeof val === 'boolean' || typeof val === 'bigint') return String(val);
    if (typeof val === 'function') return '[Function: ' + (val.name || 'anonymous') + ']';
    if (val instanceof Error) return val.stack || (val.name + ': ' + val.message);
    if (val instanceof Uint8Array) {
      const hex = [];
      for (let i = 0; i < Math.min(val.byteLength, 32); i++) {
        const h = val[i].toString(16);
        hex.push(h.length === 1 ? '0' + h : h);
      }
      return '<Buffer ' + hex.join(' ') + (val.byteLength > 32 ? ' ... ' + (val.byteLength - 32) + ' more bytes' : '') + '>';
    }
    if (depth > 4) return '[Object]';
    if (Array.isArray(val)) {
      return '[ ' + val.map((item) => formatInspect(item, depth + 1)).join(', ') + ' ]';
    }
    try {
      const keys = Object.keys(val);
      if (keys.length === 0) return '{}';
      return '{ ' + keys.map((k) => k + ': ' + formatInspect(val[k], depth + 1)).join(', ') + ' }';
    } catch (e) {
      return String(val);
    }
  }

  function utilFormat(...args) {
    if (args.length === 0) return '';
    if (typeof args[0] !== 'string') {
      return args.map((a) => formatInspect(a, 0)).join(' ');
    }
    const fmt = args[0];
    let idx = 1;
    let str = '';
    for (let i = 0; i < fmt.length; i++) {
      if (fmt[i] === '%' && i + 1 < fmt.length && idx < args.length) {
        const nx = fmt[i + 1];
        if (nx === 's') { str += String(args[idx++]); i++; continue; }
        if (nx === 'd' || nx === 'i') { str += Number(args[idx++]); i++; continue; }
        if (nx === 'f') { str += parseFloat(args[idx++]); i++; continue; }
        if (nx === 'j') {
          try { str += JSON.stringify(args[idx++]); } catch (e) { str += '[Circular]'; }
          i++; continue;
        }
        if (nx === 'o' || nx === 'O') { str += formatInspect(args[idx++], 1); i++; continue; }
        if (nx === '%') { str += '%'; i++; continue; }
      }
      str += fmt[i];
    }
    while (idx < args.length) {
      str += ' ' + formatInspect(args[idx++], 0);
    }
    return str;
  }

  function detectArtifactMime(bytes, name) {
    if (bytes.length >= 8 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) {
      return { kind: 'image', mimeType: 'image/png' };
    }
    if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
      return { kind: 'image', mimeType: 'image/jpeg' };
    }
    if (bytes.length >= 5 && bytes[0] === 0x25 && bytes[1] === 0x50 && bytes[2] === 0x44 && bytes[3] === 0x46) {
      return { kind: 'file', mimeType: 'application/pdf' };
    }
    const lower = String(name || '').toLowerCase();
    if (lower.endsWith('.svg')) return { kind: 'file', mimeType: 'image/svg+xml' };
    if (lower.endsWith('.json')) return { kind: 'file', mimeType: 'application/json' };
    if (lower.endsWith('.csv')) return { kind: 'file', mimeType: 'text/csv' };
    if (lower.endsWith('.md')) return { kind: 'file', mimeType: 'text/markdown' };
    if (lower.endsWith('.txt')) return { kind: 'file', mimeType: 'text/plain' };
    if (lower.endsWith('.html') || lower.endsWith('.htm')) return { kind: 'file', mimeType: 'text/html' };
    return { kind: 'file', mimeType: 'application/octet-stream' };
  }

  function stripVmLeadingUseStrict(src) {
    return src.replace(
      /^(\\s*(?:\\/\\/[^\\n]*\\n|\\/\\*[\\s\\S]*?\\*\\/\\s*)*)(["']use strict["']\\s*;?)/,
      '$1'
    );
  }

  function collectVmTopLevelDecls(src) {
    const varNames = [];
    const lexNames = [];
    const varSet = new Set();
    const lexSet = new Set();
    const len = src.length;
    const BACKTICK = String.fromCharCode(96);
    const SQUOTE = String.fromCharCode(39);
    const DQUOTE = '"';
    let i = 0;
    let braceDepth = 0;
    let parenDepth = 0;
    let bracketDepth = 0;
    const tplBraceStack = [];
    let prevTok = '';

    const isIdentStart = (c) => (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c === '_' || c === '$';
    const isIdentPart = (c) => isIdentStart(c) || (c >= '0' && c <= '9');
    const isSpace = (c) => c === ' ' || c === '\\t' || c === '\\r' || c === '\\n' || c === '\\f' || c === '\\v';
    const regexPrevKw = new Set([
      'return', 'throw', 'case', 'typeof', 'void', 'delete',
      'in', 'instanceof', 'new', 'yield', 'await', 'of', 'else', 'do'
    ]);
    const canStartRegex = () => {
      if (prevTok === '' || regexPrevKw.has(prevTok)) return true;
      return /^[(\\[{,;:=!?&|^~+\\-*%<>]$/.test(prevTok);
    };

    const skipWsAndComments = () => {
      while (i < len) {
        const ch = src[i];
        if (isSpace(ch)) { i++; continue; }
        if (ch === '/' && src[i + 1] === '/') {
          i += 2;
          while (i < len && src[i] !== '\\n') i++;
          continue;
        }
        if (ch === '/' && src[i + 1] === '*') {
          i += 2;
          while (i < len && !(src[i] === '*' && src[i + 1] === '/')) i++;
          i += 2;
          continue;
        }
        break;
      }
    };

    const readIdent = () => {
      const start = i;
      if (i < len && isIdentStart(src[i])) {
        i++;
        while (i < len && isIdentPart(src[i])) i++;
      }
      return src.slice(start, i);
    };

    const skipString = (quote) => {
      i++;
      while (i < len) {
        if (src[i] === '\\\\') { i += 2; continue; }
        if (src[i] === quote) { i++; break; }
        i++;
      }
    };

    const skipTemplateBody = () => {
      while (i < len) {
        if (src[i] === '\\\\') { i += 2; continue; }
        if (src[i] === BACKTICK) { i++; return; }
        if (src[i] === '$' && src[i + 1] === '{') {
          i += 2;
          tplBraceStack.push(braceDepth);
          braceDepth++;
          return;
        }
        i++;
      }
    };

    const skipRegex = () => {
      i++;
      let inClass = false;
      while (i < len) {
        const ch = src[i];
        if (ch === '\\\\') { i += 2; continue; }
        if (ch === '[') inClass = true;
        else if (ch === ']') inClass = false;
        else if (ch === '/' && !inClass) {
          i++;
          while (i < len && isIdentPart(src[i])) i++;
          break;
        } else if (ch === '\\n') break;
        i++;
      }
    };

    const addName = (name, isVar) => {
      if (!name || !/^[A-Za-z_$][A-Za-z0-9_$]*$/.test(name)) return;
      if (isVar) {
        if (!varSet.has(name)) { varSet.add(name); varNames.push(name); }
      } else {
        if (!lexSet.has(name)) { lexSet.add(name); lexNames.push(name); }
      }
    };

    const skipInitializerUntil = (stopChars, allowNewlineStop) => {
      let b = 0, p = 0, k = 0;
      let lastNonWs = '=';
      let sawValue = false;
      while (i < len) {
        const ch = src[i];
        if (ch === DQUOTE || ch === SQUOTE) { skipString(ch); lastNonWs = '"'; sawValue = true; continue; }
        if (ch === BACKTICK) {
          i++;
          let td = 0;
          while (i < len) {
            if (src[i] === '\\\\') { i += 2; continue; }
            if (src[i] === BACKTICK && td === 0) { i++; break; }
            if (src[i] === '$' && src[i + 1] === '{') { td++; i += 2; continue; }
            if (src[i] === '}' && td > 0) { td--; i++; continue; }
            i++;
          }
          lastNonWs = BACKTICK;
          sawValue = true;
          continue;
        }
        if (ch === '/' && src[i + 1] === '/') {
          while (i < len && src[i] !== '\\n') i++;
          continue;
        }
        if (ch === '/' && src[i + 1] === '*') {
          i += 2;
          while (i < len && !(src[i] === '*' && src[i + 1] === '/')) i++;
          i += 2;
          continue;
        }
        if (b === 0 && p === 0 && k === 0) {
          if (stopChars.indexOf(ch) !== -1) return;
          if (allowNewlineStop && ch === '\\n' && sawValue && !/^[=+\\-*\\/?:&|^.,(]$/.test(lastNonWs)) {
            let j = i + 1;
            while (j < len && (src[j] === ' ' || src[j] === '\\t' || src[j] === '\\r')) j++;
            const nextCh = j < len ? src[j] : '';
            if (nextCh === '' || !/^[.?:&|^+\\-*\\/]$/.test(nextCh)) {
              return;
            }
          }
        }
        if (ch === '{') b++;
        else if (ch === '}') { if (b === 0) return; b--; }
        else if (ch === '(') p++;
        else if (ch === ')') { if (p === 0) return; p--; }
        else if (ch === '[') k++;
        else if (ch === ']') { if (k === 0) return; k--; }
        if (!isSpace(ch)) { lastNonWs = ch; sawValue = true; }
        i++;
      }
    };

    const parseBindingPattern = (isVar) => {
      skipWsAndComments();
      if (i >= len) return;
      const ch = src[i];
      if (isIdentStart(ch)) {
        addName(readIdent(), isVar);
        return;
      }
      if (ch === '{') {
        i++;
        while (i < len) {
          skipWsAndComments();
          if (src[i] === '}') { i++; break; }
          if (src[i] === '.' && src[i + 1] === '.' && src[i + 2] === '.') {
            i += 3;
            parseBindingPattern(isVar);
          } else {
            let key = '';
            if (isIdentStart(src[i])) key = readIdent();
            else if (src[i] === DQUOTE || src[i] === SQUOTE) skipString(src[i]);
            else if (src[i] === '[') {
              let d = 1; i++;
              while (i < len && d > 0) {
                if (src[i] === '[') d++;
                else if (src[i] === ']') d--;
                i++;
              }
            }
            skipWsAndComments();
            if (src[i] === ':') {
              i++;
              parseBindingPattern(isVar);
            } else if (key) {
              addName(key, isVar);
            }
          }
          skipWsAndComments();
          if (src[i] === '=') {
            i++;
            skipInitializerUntil(',}', false);
          }
          skipWsAndComments();
          if (src[i] === ',') { i++; continue; }
          if (src[i] === '}') { i++; break; }
          break;
        }
        return;
      }
      if (ch === '[') {
        i++;
        while (i < len) {
          skipWsAndComments();
          if (src[i] === ']') { i++; break; }
          if (src[i] === ',') { i++; continue; }
          if (src[i] === '.' && src[i + 1] === '.' && src[i + 2] === '.') i += 3;
          parseBindingPattern(isVar);
          skipWsAndComments();
          if (src[i] === '=') {
            i++;
            skipInitializerUntil(',]', false);
          }
          skipWsAndComments();
          if (src[i] === ',') { i++; continue; }
          if (src[i] === ']') { i++; break; }
          break;
        }
      }
    };

    while (i < len) {
      const ch = src[i];
      if (isSpace(ch)) { i++; continue; }
      if (ch === '/' && src[i + 1] === '/') {
        i += 2;
        while (i < len && src[i] !== '\\n') i++;
        continue;
      }
      if (ch === '/' && src[i + 1] === '*') {
        i += 2;
        while (i < len && !(src[i] === '*' && src[i + 1] === '/')) i++;
        i += 2;
        continue;
      }
      if (ch === DQUOTE || ch === SQUOTE) { skipString(ch); prevTok = 'str'; continue; }
      if (ch === BACKTICK) { i++; skipTemplateBody(); prevTok = 'str'; continue; }
      if (ch === '/' && canStartRegex()) { skipRegex(); prevTok = 're'; continue; }

      if (ch === '{') { braceDepth++; i++; prevTok = '{'; continue; }
      if (ch === '}') {
        braceDepth = Math.max(0, braceDepth - 1);
        i++;
        if (tplBraceStack.length > 0 && tplBraceStack[tplBraceStack.length - 1] === braceDepth) {
          tplBraceStack.pop();
          skipTemplateBody();
          prevTok = 'str';
        } else {
          prevTok = '}';
        }
        continue;
      }
      if (ch === '(') { parenDepth++; i++; prevTok = '('; continue; }
      if (ch === ')') { parenDepth = Math.max(0, parenDepth - 1); i++; prevTok = ')'; continue; }
      if (ch === '[') { bracketDepth++; i++; prevTok = '['; continue; }
      if (ch === ']') { bracketDepth = Math.max(0, bracketDepth - 1); i++; prevTok = ']'; continue; }

      if (isIdentStart(ch)) {
        const word = readIdent();
        if (braceDepth === 0 && parenDepth === 0 && bracketDepth === 0 && prevTok !== '.') {
          if (word === 'function') {
            skipWsAndComments();
            if (src[i] === '*') { i++; skipWsAndComments(); }
            if (i < len && isIdentStart(src[i])) {
              addName(readIdent(), true);
            }
            prevTok = 'ident';
            continue;
          }
          if (word === 'class') {
            skipWsAndComments();
            if (i < len && isIdentStart(src[i])) {
              addName(readIdent(), false);
            }
            prevTok = 'ident';
            continue;
          }
          if (word === 'var' || word === 'let' || word === 'const') {
            const isVar = word === 'var';
            while (i < len) {
              parseBindingPattern(isVar);
              skipWsAndComments();
              if (src[i] === '=') {
                i++;
                skipInitializerUntil(',;', true);
              }
              skipWsAndComments();
              if (src[i] === ',') { i++; continue; }
              break;
            }
            prevTok = 'ident';
            continue;
          }
        }
        prevTok = word;
        continue;
      }
      prevTok = ch;
      i++;
    }
    return { varNames: varNames, lexNames: lexNames };
  }

  function runVmIsolatedEval(scopeProxy, targetObj, lexicalsObj, evalSource, varNames, lexNames) {
    const runner = new Function(
      '__vmScope', '__vmCode',
      'var __vmRes; with (__vmScope) { __vmRes = eval(__vmCode); } ' +
      'var __vmExp = typeof __vmExport === "function" ? __vmExport() : null; ' +
      'return { res: __vmRes, exp: __vmExp };'
    );
    const out = runner.call(targetObj, scopeProxy, evalSource);
    if (out && out.exp) {
      for (let i = 0; i < varNames.length; i++) {
        const k = varNames[i];
        if (Object.prototype.hasOwnProperty.call(out.exp, k)) {
          targetObj[k] = out.exp[k];
        }
      }
      for (let i = 0; i < lexNames.length; i++) {
        const k = lexNames[i];
        if (Object.prototype.hasOwnProperty.call(out.exp, k)) {
          lexicalsObj[k] = out.exp[k];
        }
      }
    }
    return out ? out.res : undefined;
  }

  async function executeNodeRequest(req) {
    const result = {
      ok: true,
      exitCode: 0,
      stdout: [],
      stderr: [],
      result: '',
      variables: {},
      warnings: [],
      error: '',
      artifacts: [],
      workspaceFiles: [],
      workspaceCaptured: false,
      tmpFiles: [],
      tmpCaptured: false
    };

    try {
      const payload = JSON.parse(b64ToUtf8(req.payloadB64));
      hostPost({ type: 'executionStarted', controlToken: nodeToken, requestId: req.requestId });

      const vfsFiles = new Map();
      const vfsDirs = new Set(['/', '/workspace', '/tmp', '/output', '/dev', '/etc']);

      const ensureDirsFor = (fullPath) => {
        const parts = fullPath.split('/').filter(Boolean);
        let acc = '';
        for (let i = 0; i < parts.length - 1; i++) {
          acc += '/' + parts[i];
          vfsDirs.add(acc);
        }
      };

      const decodeFileItem = (item) => {
        if (item.encoding === 'base64') return b64ToBytes(item.content);
        return new TextEncoder().encode(String(item.content || ''));
      };

      for (const f of (payload.files || [])) {
        const full = normPosix('/workspace/' + f.path);
        ensureDirsFor(full);
        vfsFiles.set(full, decodeFileItem(f));
      }
      for (const f of (payload.tmpFiles || [])) {
        const full = normPosix('/tmp/' + f.path);
        ensureDirsFor(full);
        vfsFiles.set(full, decodeFileItem(f));
      }

      let currentCwd = normPosix(payload.cwd || '/workspace');
      vfsDirs.add(currentCwd);

      let stdoutBuf = '';
      let stderrBuf = '';

      class ProcessExitSignal extends Error {
        constructor(code) {
          super('process.exit');
          this.exitCode = Number(code) || 0;
        }
      }

      const envObj = Object.assign({
        NODE_ENV: 'development',
        HOME: '/workspace',
        PWD: currentCwd,
        TMPDIR: '/tmp',
        PYTHON_WORKSPACE_DIR: '/workspace',
        PYTHON_OUTPUT_DIR: '/output',
        XCUBE_PYTHON_OUTPUT_DIR: '/output'
      }, payload.env || {});

      const pathMod = {
        sep: '/',
        delimiter: ':',
        normalize: (p) => normPosix(p),
        join: (...parts) => normPosix(parts.filter((x) => x !== '').join('/') || '.'),
        resolve: (...parts) => resolvePosix(currentCwd, ...parts),
        isAbsolute: (p) => String(p || '').startsWith('/'),
        dirname: (p) => {
          const n = normPosix(p).replace(/\\/+$/, '');
          if (!n || n === '/') return '/';
          const idx = n.lastIndexOf('/');
          if (idx < 0) return '.';
          if (idx === 0) return '/';
          return n.substring(0, idx);
        },
        basename: (p, ext) => {
          const n = normPosix(p).replace(/\\/+$/, '');
          const idx = n.lastIndexOf('/');
          let base = idx >= 0 ? n.substring(idx + 1) : n;
          if (ext && base.endsWith(ext)) base = base.substring(0, base.length - ext.length);
          return base;
        },
        extname: (p) => {
          const base = pathMod.basename(p);
          const dot = base.lastIndexOf('.');
          return dot > 0 ? base.substring(dot) : '';
        },
        relative: (from, to) => {
          const f = resolvePosix(currentCwd, from).split('/').filter(Boolean);
          const t = resolvePosix(currentCwd, to).split('/').filter(Boolean);
          let common = 0;
          while (common < f.length && common < t.length && f[common] === t[common]) common++;
          const ups = new Array(f.length - common).fill('..');
          return ups.concat(t.slice(common)).join('/') || '.';
        },
        parse: (p) => {
          const dir = pathMod.dirname(p);
          const base = pathMod.basename(p);
          const ext = pathMod.extname(p);
          return {
            root: String(p || '').startsWith('/') ? '/' : '',
            dir: dir === '.' ? '' : dir,
            base: base,
            ext: ext,
            name: ext ? base.substring(0, base.length - ext.length) : base
          };
        },
        format: (obj) => {
          const dir = obj.dir || obj.root || '';
          const base = obj.base || ((obj.name || '') + (obj.ext || ''));
          return dir ? (dir === '/' ? '/' + base : dir + '/' + base) : base;
        }
      };
      pathMod.posix = pathMod;

      const makeStat = (size, isDir) => ({
        size: size,
        mode: isDir ? 0o40755 : 0o100644,
        mtimeMs: Date.now(),
        mtime: new Date(),
        isFile: () => !isDir,
        isDirectory: () => isDir,
        isSymbolicLink: () => false
      });

      const fsMod = {
        existsSync: (p) => {
          const full = resolvePosix(currentCwd, p);
          return vfsFiles.has(full) || vfsDirs.has(full) || full === '/dev/null';
        },
        statSync: (p) => {
          const full = resolvePosix(currentCwd, p);
          if (vfsDirs.has(full)) return makeStat(0, true);
          if (vfsFiles.has(full)) return makeStat(vfsFiles.get(full).byteLength, false);
          const err = new Error('ENOENT: no such file or directory, stat ' + JSON.stringify(p));
          err.code = 'ENOENT';
          throw err;
        },
        lstatSync: (p) => fsMod.statSync(p),
        realpathSync: (p) => resolvePosix(currentCwd, p),
        readFileSync: (p, opts) => {
          const full = resolvePosix(currentCwd, p);
          if (full === '/dev/null') {
            return opts ? '' : SandboxBuffer.alloc(0);
          }
          if (vfsDirs.has(full)) {
            const err = new Error('EISDIR: illegal operation on a directory, read');
            err.code = 'EISDIR';
            throw err;
          }
          if (!vfsFiles.has(full)) {
            const err = new Error('ENOENT: no such file or directory, open ' + JSON.stringify(p));
            err.code = 'ENOENT';
            throw err;
          }
          const buf = SandboxBuffer.from(vfsFiles.get(full));
          const enc = typeof opts === 'string' ? opts : (opts && opts.encoding);
          return enc ? buf.toString(enc) : buf;
        },
        writeFileSync: (p, data, opts) => {
          const full = resolvePosix(currentCwd, p);
          if (full === '/dev/null') return;
          if (!full.startsWith('/workspace/') && !full.startsWith('/tmp/') && !full.startsWith('/output/')) {
            throw new Error('EROFS: read-only file system, open ' + JSON.stringify(full));
          }
          const enc = typeof opts === 'string' ? opts : (opts && opts.encoding) || 'utf8';
          const bytes = data instanceof Uint8Array ? new Uint8Array(data) : new Uint8Array(SandboxBuffer.from(data, enc));
          ensureDirsFor(full);
          vfsFiles.set(full, bytes);
        },
        appendFileSync: (p, data, opts) => {
          const full = resolvePosix(currentCwd, p);
          const enc = typeof opts === 'string' ? opts : (opts && opts.encoding) || 'utf8';
          const next = data instanceof Uint8Array ? data : SandboxBuffer.from(data, enc);
          const prev = vfsFiles.get(full) || new Uint8Array(0);
          const merged = new Uint8Array(prev.byteLength + next.byteLength);
          merged.set(prev, 0);
          merged.set(next, prev.byteLength);
          fsMod.writeFileSync(full, merged);
        },
        mkdirSync: (p, opts) => {
          const full = resolvePosix(currentCwd, p);
          const recursive = opts && opts.recursive;
          if (vfsDirs.has(full)) {
            if (recursive) return undefined;
            const err = new Error('EEXIST: file already exists, mkdir ' + JSON.stringify(p));
            err.code = 'EEXIST';
            throw err;
          }
          if (recursive) ensureDirsFor(full + '/__leaf__');
          else {
            const parent = pathMod.dirname(full);
            if (!vfsDirs.has(parent)) {
              const err = new Error('ENOENT: no such file or directory, mkdir ' + JSON.stringify(p));
              err.code = 'ENOENT';
              throw err;
            }
          }
          vfsDirs.add(full);
          return full;
        },
        readdirSync: (p, opts) => {
          const full = resolvePosix(currentCwd, p);
          if (!vfsDirs.has(full)) {
            const err = new Error('ENOENT: no such file or directory, scandir ' + JSON.stringify(p));
            err.code = 'ENOENT';
            throw err;
          }
          const prefix = full === '/' ? '/' : full + '/';
          const names = new Map();
          for (const d of vfsDirs) {
            if (d !== full && d.startsWith(prefix)) {
              const rem = d.substring(prefix.length);
              if (rem && !rem.includes('/')) names.set(rem, true);
            }
          }
          for (const f of vfsFiles.keys()) {
            if (f.startsWith(prefix)) {
              const rem = f.substring(prefix.length);
              if (rem && !rem.includes('/')) names.set(rem, false);
            }
          }
          const sorted = Array.from(names.keys()).sort();
          if (opts && opts.withFileTypes) {
            return sorted.map((name) => ({
              name: name,
              isDirectory: () => names.get(name) === true,
              isFile: () => names.get(name) === false,
              isSymbolicLink: () => false
            }));
          }
          return sorted;
        },
        unlinkSync: (p) => {
          const full = resolvePosix(currentCwd, p);
          if (!vfsFiles.delete(full)) {
            const err = new Error('ENOENT: no such file or directory, unlink ' + JSON.stringify(p));
            err.code = 'ENOENT';
            throw err;
          }
        },
        rmSync: (p, opts) => {
          const full = resolvePosix(currentCwd, p);
          const recursive = opts && opts.recursive;
          const force = opts && opts.force;
          if (vfsFiles.delete(full)) return;
          if (vfsDirs.has(full)) {
            if (!recursive) throw new Error('EISDIR: is a directory, rm ' + JSON.stringify(p));
            const prefix = full + '/';
            for (const k of Array.from(vfsFiles.keys())) if (k.startsWith(prefix)) vfsFiles.delete(k);
            for (const d of Array.from(vfsDirs)) if (d === full || d.startsWith(prefix)) vfsDirs.delete(d);
            return;
          }
          if (!force) {
            const err = new Error('ENOENT: no such file or directory, rm ' + JSON.stringify(p));
            err.code = 'ENOENT';
            throw err;
          }
        },
        rmdirSync: (p, opts) => fsMod.rmSync(p, Object.assign({ recursive: true }, opts || {})),
        renameSync: (oldP, newP) => {
          const src = resolvePosix(currentCwd, oldP);
          const dst = resolvePosix(currentCwd, newP);
          if (!vfsFiles.has(src)) throw new Error('ENOENT: no such file, rename ' + oldP);
          const bytes = vfsFiles.get(src);
          vfsFiles.delete(src);
          ensureDirsFor(dst);
          vfsFiles.set(dst, bytes);
        },
        copyFileSync: (srcP, dstP) => {
          const bytes = fsMod.readFileSync(srcP);
          fsMod.writeFileSync(dstP, bytes);
        },
        chmodSync: () => {}
      };

      const fsPromises = {
        readFile: async (p, o) => fsMod.readFileSync(p, o),
        writeFile: async (p, d, o) => fsMod.writeFileSync(p, d, o),
        appendFile: async (p, d, o) => fsMod.appendFileSync(p, d, o),
        mkdir: async (p, o) => fsMod.mkdirSync(p, o),
        readdir: async (p, o) => fsMod.readdirSync(p, o),
        stat: async (p) => fsMod.statSync(p),
        lstat: async (p) => fsMod.lstatSync(p),
        unlink: async (p) => fsMod.unlinkSync(p),
        rm: async (p, o) => fsMod.rmSync(p, o),
        rename: async (a, b) => fsMod.renameSync(a, b),
        copyFile: async (a, b) => fsMod.copyFileSync(a, b)
      };
      fsMod.promises = fsPromises;

      class EventEmitter {
        constructor() { this._events = new Map(); }
        on(ev, fn) {
          const arr = this._events.get(ev) || [];
          arr.push(fn);
          this._events.set(ev, arr);
          return this;
        }
        addListener(ev, fn) { return this.on(ev, fn); }
        once(ev, fn) {
          const wrap = (...args) => { this.off(ev, wrap); fn.apply(this, args); };
          return this.on(ev, wrap);
        }
        off(ev, fn) {
          const arr = this._events.get(ev);
          if (arr) this._events.set(ev, arr.filter((f) => f !== fn));
          return this;
        }
        removeListener(ev, fn) { return this.off(ev, fn); }
        removeAllListeners(ev) {
          if (ev === undefined) this._events.clear();
          else this._events.delete(ev);
          return this;
        }
        emit(ev, ...args) {
          const arr = this._events.get(ev);
          if (!arr || arr.length === 0) return false;
          for (const fn of arr.slice()) fn.apply(this, args);
          return true;
        }
        listenerCount(ev) { return (this._events.get(ev) || []).length; }
      }
      EventEmitter.EventEmitter = EventEmitter;

      const assertMod = (val, msg) => {
        if (!val) throw new Error(msg || 'AssertionError [ERR_ASSERTION]: ' + String(val) + ' == true');
      };
      assertMod.ok = assertMod;
      assertMod.equal = (a, b, m) => { if (a != b) throw new Error(m || 'AssertionError: ' + formatInspect(a) + ' == ' + formatInspect(b)); };
      assertMod.strictEqual = (a, b, m) => { if (a !== b) throw new Error(m || 'AssertionError: ' + formatInspect(a) + ' === ' + formatInspect(b)); };
      assertMod.notEqual = (a, b, m) => { if (a == b) throw new Error(m || 'AssertionError: ' + formatInspect(a) + ' != ' + formatInspect(b)); };
      assertMod.notStrictEqual = (a, b, m) => { if (a === b) throw new Error(m || 'AssertionError: ' + formatInspect(a) + ' !== ' + formatInspect(b)); };
      assertMod.deepStrictEqual = (a, b, m) => {
        if (JSON.stringify(a) !== JSON.stringify(b)) {
          throw new Error(m || 'AssertionError: ' + formatInspect(a) + ' deepStrictEqual ' + formatInspect(b));
        }
      };
      assertMod.deepEqual = assertMod.deepStrictEqual;
      assertMod.fail = (m) => { throw new Error(m || 'AssertionError: Failed'); };
      assertMod.throws = (fn, m) => {
        let threw = false;
        try { fn(); } catch (e) { threw = true; }
        if (!threw) throw new Error(m || 'AssertionError: Missing expected exception');
      };

      const osMod = {
        EOL: '\\n',
        platform: () => 'linux',
        arch: () => 'arm64',
        type: () => 'Linux',
        release: () => '6.6.0-xcube',
        hostname: () => 'xcube-sandbox',
        homedir: () => '/workspace',
        tmpdir: () => '/tmp',
        totalmem: () => 4 * 1024 * 1024 * 1024,
        freemem: () => 3 * 1024 * 1024 * 1024,
        cpus: () => new Array(4).fill({ model: 'XCube Sandbox V8 CPU', speed: 2400 }),
        userInfo: () => ({ username: 'sandbox', uid: 1000, gid: 1000, shell: '/bin/bash', homedir: '/workspace' })
      };

      const cryptoMod = {
        randomUUID: () => (self.crypto && self.crypto.randomUUID ? self.crypto.randomUUID() :
          'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
            const r = (Math.random() * 16) | 0;
            return (c === 'x' ? r : ((r & 0x3) | 0x8)).toString(16);
          })),
        randomBytes: (size) => {
          const b = SandboxBuffer.alloc(size);
          if (self.crypto && self.crypto.getRandomValues) self.crypto.getRandomValues(b);
          else for (let i = 0; i < b.byteLength; i++) b[i] = (Math.random() * 256) | 0;
          return b;
        },
        createHash: (alg) => {
          const name = String(alg || '').toLowerCase();
          if (name !== 'sha256' && name !== 'sha-256') {
            throw new Error('Node 沙箱同步 createHash 支持 sha256（其他算法请使用 crypto.subtle 或命令行 sha1sum/md5sum）');
          }
          const chunks = [];
          return {
            update(data, enc) {
              chunks.push(SandboxBuffer.from(data, enc));
              return this;
            },
            digest(enc) {
              const digestBuf = sha256BytesJs(SandboxBuffer.concat(chunks));
              return enc ? digestBuf.toString(enc) : digestBuf;
            }
          };
        }
      };

      const utilMod = {
        format: utilFormat,
        inspect: (v) => formatInspect(v, 1),
        TextEncoder: TextEncoder,
        TextDecoder: TextDecoder,
        promisify: (fn) => (...args) => new Promise((res, rej) => {
          fn(...args, (err, val) => (err ? rej(err) : res(val)));
        }),
        inherits: (ctor, superCtor) => {
          ctor.super_ = superCtor;
          Object.setPrototypeOf(ctor.prototype, superCtor.prototype);
        },
        types: {
          isDate: (v) => v instanceof Date,
          isRegExp: (v) => v instanceof RegExp,
          isPromise: (v) => Boolean(v && typeof v.then === 'function'),
          isUint8Array: (v) => v instanceof Uint8Array
        }
      };

      const urlMod = {
        URL: URL,
        URLSearchParams: URLSearchParams,
        fileURLToPath: (u) => {
          const obj = typeof u === 'string' ? new URL(u) : u;
          return decodeURIComponent(obj.pathname);
        },
        pathToFileURL: (p) => new URL('file://' + resolvePosix(currentCwd, p))
      };

      const qsMod = {
        parse: (s) => Object.fromEntries(new URLSearchParams(String(s || '')).entries()),
        stringify: (o) => new URLSearchParams(o || {}).toString(),
        escape: encodeURIComponent,
        unescape: decodeURIComponent
      };

      const processObj = {
        version: 'v20.16.0',
        versions: { node: '20.16.0', v8: '11.8.172', modules: '115' },
        platform: 'linux',
        arch: 'arm64',
        pid: 100,
        ppid: 1,
        argv: ['node'].concat(payload.entryFile ? [payload.entryFile] : []).concat(payload.argv || []),
        env: envObj,
        cwd: () => currentCwd,
        chdir: (dir) => {
          const target = resolvePosix(currentCwd, dir);
          if (!vfsDirs.has(target)) throw new Error('ENOENT: no such directory ' + dir);
          currentCwd = target;
          envObj.PWD = target;
        },
        exit: (code) => { throw new ProcessExitSignal(code); },
        nextTick: (fn, ...args) => Promise.resolve().then(() => fn(...args)),
        hrtime: Object.assign(
          (prev) => {
            const now = performance.now();
            let sec = Math.floor(now / 1000);
            let nsec = Math.floor((now % 1000) * 1e6);
            if (Array.isArray(prev)) {
              sec -= prev[0];
              nsec -= prev[1];
              if (nsec < 0) { sec -= 1; nsec += 1e9; }
            }
            return [sec, nsec];
          },
          { bigint: () => BigInt(Math.floor(performance.now() * 1e6)) }
        ),
        stdout: {
          isTTY: false,
          write: (chunk) => {
            stdoutBuf += chunk instanceof Uint8Array ? new TextDecoder().decode(chunk) : String(chunk);
            return true;
          }
        },
        stderr: {
          isTTY: false,
          write: (chunk) => {
            stderrBuf += chunk instanceof Uint8Array ? new TextDecoder().decode(chunk) : String(chunk);
            return true;
          }
        },
        stdin: {
          isTTY: false,
          read: () => payload.stdin || ''
        }
      };

      const timers = new Map();
      const sandboxConsole = {
        log: (...args) => { stdoutBuf += utilFormat(...args) + '\\n'; },
        info: (...args) => { stdoutBuf += utilFormat(...args) + '\\n'; },
        debug: (...args) => { stdoutBuf += utilFormat(...args) + '\\n'; },
        dir: (obj) => { stdoutBuf += formatInspect(obj, 1) + '\\n'; },
        warn: (...args) => { stderrBuf += utilFormat(...args) + '\\n'; },
        error: (...args) => { stderrBuf += utilFormat(...args) + '\\n'; },
        assert: (cond, ...args) => {
          if (!cond) stderrBuf += 'Assertion failed: ' + (args.length ? utilFormat(...args) : 'console.assert') + '\\n';
        },
        table: (data) => { stdoutBuf += JSON.stringify(data, null, 2) + '\\n'; },
        time: (label) => { timers.set(String(label || 'default'), performance.now()); },
        timeEnd: (label) => {
          const key = String(label || 'default');
          const t0 = timers.get(key);
          timers.delete(key);
          if (t0 !== undefined) stdoutBuf += key + ': ' + (performance.now() - t0).toFixed(3) + 'ms\\n';
        }
      };

      const sharedGlobalShim = { process: processObj, Buffer: SandboxBuffer, console: sandboxConsole };
      sharedGlobalShim.global = sharedGlobalShim;
      sharedGlobalShim.globalThis = sharedGlobalShim;

      const vmContexts = new WeakSet();
      const vmContextLexicals = new WeakMap();
      const vmSafeGlobals = {
        Object: Object, Function: Function, Array: Array, Number: Number, String: String,
        Boolean: Boolean, Symbol: Symbol, BigInt: BigInt, Math: Math, Date: Date, RegExp: RegExp,
        Error: Error, EvalError: EvalError, RangeError: RangeError, ReferenceError: ReferenceError,
        SyntaxError: SyntaxError, TypeError: TypeError, URIError: URIError,
        AggregateError: typeof AggregateError !== 'undefined' ? AggregateError : Error,
        JSON: JSON, Promise: Promise, Map: Map, Set: Set, WeakMap: WeakMap, WeakSet: WeakSet,
        Proxy: Proxy, Reflect: Reflect, Intl: typeof Intl !== 'undefined' ? Intl : undefined,
        ArrayBuffer: ArrayBuffer, DataView: DataView,
        Int8Array: Int8Array, Uint8Array: Uint8Array, Uint8ClampedArray: Uint8ClampedArray,
        Int16Array: Int16Array, Uint16Array: Uint16Array,
        Int32Array: Int32Array, Uint32Array: Uint32Array,
        Float32Array: Float32Array, Float64Array: Float64Array,
        BigInt64Array: typeof BigInt64Array !== 'undefined' ? BigInt64Array : undefined,
        BigUint64Array: typeof BigUint64Array !== 'undefined' ? BigUint64Array : undefined,
        parseInt: parseInt, parseFloat: parseFloat, isNaN: isNaN, isFinite: isFinite,
        NaN: NaN, Infinity: Infinity, undefined: undefined,
        encodeURI: encodeURI, decodeURI: decodeURI,
        encodeURIComponent: encodeURIComponent, decodeURIComponent: decodeURIComponent,
        escape: typeof escape !== 'undefined' ? escape : undefined,
        unescape: typeof unescape !== 'undefined' ? unescape : undefined,
        TextEncoder: TextEncoder, TextDecoder: TextDecoder,
        URL: URL, URLSearchParams: URLSearchParams,
        atob: atob, btoa: btoa,
        structuredClone: typeof structuredClone !== 'undefined' ? structuredClone : undefined,
        queueMicrotask: typeof queueMicrotask !== 'undefined' ? queueMicrotask : undefined,
        setTimeout: setTimeout, clearTimeout: clearTimeout,
        setInterval: setInterval, clearInterval: clearInterval,
        performance: performance,
        console: sandboxConsole
      };
      const vmBlockedGlobals = new Set([
        'self', 'postMessage', 'onmessage', 'onerror', 'close',
        'fetch', 'importScripts', 'XMLHttpRequest', 'WebSocket', 'EventSource',
        'Worker', 'SharedWorker', 'indexedDB', 'caches', 'location', 'navigator',
        'global', 'Buffer', 'process', 'require', 'module', 'exports', '__filename', '__dirname'
      ]);

      function getVmLexicals(ctxObj) {
        let lex = vmContextLexicals.get(ctxObj);
        if (!lex) {
          lex = Object.create(null);
          vmContextLexicals.set(ctxObj, lex);
        }
        return lex;
      }

      function createVmScopeProxy(targetObj, lexicalsObj) {
        return new Proxy(targetObj, {
          has: function (target, prop) {
            if (prop === Symbol.unscopables) return false;
            if (typeof prop === 'string' && prop.indexOf('__vm') === 0) return false;
            if (prop === 'eval') return Object.prototype.hasOwnProperty.call(target, 'eval');
            if (prop in target) return true;
            if (Object.prototype.hasOwnProperty.call(lexicalsObj, prop)) return true;
            if (prop === 'globalThis') return true;
            if (Object.prototype.hasOwnProperty.call(vmSafeGlobals, prop)) return true;
            if (vmBlockedGlobals.has(prop)) return true;
            return false;
          },
          get: function (target, prop) {
            if (prop in target) return target[prop];
            if (Object.prototype.hasOwnProperty.call(lexicalsObj, prop)) return lexicalsObj[prop];
            if (prop === 'globalThis') return target;
            if (Object.prototype.hasOwnProperty.call(vmSafeGlobals, prop)) return vmSafeGlobals[prop];
            if (vmBlockedGlobals.has(prop)) return undefined;
            return undefined;
          },
          set: function (target, prop, value) {
            if (Object.prototype.hasOwnProperty.call(lexicalsObj, prop) && !(prop in target)) {
              lexicalsObj[prop] = value;
              return true;
            }
            target[prop] = value;
            return true;
          }
        });
      }

      function executeVmCodeInObject(code, targetObj, options) {
        const src = String(code === undefined ? '' : code);
        const lexicalsObj = getVmLexicals(targetObj);
        const decls = collectVmTopLevelDecls(src);
        const allNames = decls.varNames.concat(decls.lexNames);
        let evalSrc = allNames.length > 0 ? stripVmLeadingUseStrict(src) : src;
        if (allNames.length > 0) {
          const lines = [];
          for (let i = 0; i < allNames.length; i++) {
            const n = allNames[i];
            lines.push('try { __o[' + JSON.stringify(n) + '] = ' + n + '; } catch (__e) {}');
          }
          evalSrc = evalSrc + '\\n;function __vmExport() { var __o = Object.create(null); ' + lines.join(' ') + ' return __o; }';
        }
        const filename = typeof options === 'string'
          ? options
          : (options && typeof options.filename === 'string' ? options.filename : '');
        if (filename !== '') {
          evalSrc = evalSrc + '\\n//# sourceURL=' + filename.replace(/[\\r\\n]/g, '_');
        }
        const scopeProxy = createVmScopeProxy(targetObj, lexicalsObj);
        const hostGlobal = typeof globalThis !== 'undefined' ? globalThis : self;
        const prevGlobalKeys = new Set(Object.getOwnPropertyNames(hostGlobal));
        try {
          return runVmIsolatedEval(scopeProxy, targetObj, lexicalsObj, evalSrc, decls.varNames, decls.lexNames);
        } finally {
          const curKeys = Object.getOwnPropertyNames(hostGlobal);
          for (let i = 0; i < curKeys.length; i++) {
            const k = curKeys[i];
            if (!prevGlobalKeys.has(k)) {
              targetObj[k] = hostGlobal[k];
              try { delete hostGlobal[k]; } catch (_delErr) {}
            }
          }
        }
      }

      class VmScript {
        constructor(code, options) {
          this._code = String(code === undefined ? '' : code);
          this._options = options;
          // Eagerly validate syntax like Node.js vm.Script
          new Function(this._code);
        }
        runInContext(contextifiedObject, options) {
          return vmMod.runInContext(this._code, contextifiedObject, options !== undefined ? options : this._options);
        }
        runInNewContext(contextObject, options) {
          return vmMod.runInNewContext(this._code, contextObject, options !== undefined ? options : this._options);
        }
        runInThisContext(options) {
          return vmMod.runInThisContext(this._code, options !== undefined ? options : this._options);
        }
        createCachedData() {
          return SandboxBuffer.alloc(0);
        }
      }

      const vmMod = {
        Script: VmScript,
        constants: {
          USE_MAIN_CONTEXT_DEFAULT_LOADER: Symbol('vm.USE_MAIN_CONTEXT_DEFAULT_LOADER')
        },
        createContext: function (contextObject) {
          const obj = contextObject === undefined ? {} : contextObject;
          if (obj === null || (typeof obj !== 'object' && typeof obj !== 'function')) {
            throw new TypeError('The "contextObject" argument must be of type object.');
          }
          vmContexts.add(obj);
          getVmLexicals(obj);
          return obj;
        },
        isContext: function (obj) {
          return Boolean(obj && (typeof obj === 'object' || typeof obj === 'function') && vmContexts.has(obj));
        },
        runInContext: function (code, contextifiedObject, options) {
          if (contextifiedObject === null || (typeof contextifiedObject !== 'object' && typeof contextifiedObject !== 'function')) {
            throw new TypeError('The "contextifiedObject" argument must be an vm.Context.');
          }
          return executeVmCodeInObject(code, contextifiedObject, options);
        },
        runInNewContext: function (code, contextObject, options) {
          const ctx = vmMod.createContext(contextObject === undefined ? {} : contextObject);
          return executeVmCodeInObject(code, ctx, options);
        },
        runInThisContext: function (code, options) {
          return executeVmCodeInObject(code, sharedGlobalShim, options);
        },
        compileFunction: function (code, params, options) {
          const argNames = Array.isArray(params) ? params.map((p) => String(p)) : [];
          const bodySrc = String(code === undefined ? '' : code);
          const opts = options && typeof options === 'object' ? options : {};
          const ctxObj = opts.parsingContext || sharedGlobalShim;
          const extensions = Array.isArray(opts.contextExtensions) ? opts.contextExtensions : [];
          let targetObj = ctxObj;
          if (extensions.length > 0) {
            targetObj = Object.assign(Object.create(ctxObj), ...extensions);
          }
          const scopeProxy = createVmScopeProxy(targetObj, getVmLexicals(ctxObj));
          const wrapped = new Function(
            '__vmScope',
            'return function(' + argNames.join(', ') + ') { with (__vmScope) {\\n' + bodySrc + '\\n} };'
          );
          return wrapped(scopeProxy);
        }
      };

      const builtinModules = {
        fs: fsMod,
        'fs/promises': fsPromises,
        path: pathMod,
        'path/posix': pathMod,
        os: osMod,
        util: utilMod,
        assert: assertMod,
        'assert/strict': assertMod,
        events: EventEmitter,
        crypto: cryptoMod,
        url: urlMod,
        querystring: qsMod,
        buffer: { Buffer: SandboxBuffer },
        vm: vmMod
      };

      const moduleCache = new Map();

      function resolveUserModuleFile(spec, fromDir) {
        const base = resolvePosix(fromDir, spec);
        const candidates = [base, base + '.js', base + '.cjs', base + '.mjs', base + '.json'];
        for (const c of candidates) {
          if (vfsFiles.has(c)) return c;
        }
        if (vfsDirs.has(base)) {
          const pkgJsonPath = base + '/package.json';
          if (vfsFiles.has(pkgJsonPath)) {
            try {
              const pkg = JSON.parse(new TextDecoder().decode(vfsFiles.get(pkgJsonPath)));
              if (pkg && typeof pkg.main === 'string') {
                const mainTarget = resolvePosix(base, pkg.main);
                if (vfsFiles.has(mainTarget)) return mainTarget;
                if (vfsFiles.has(mainTarget + '.js')) return mainTarget + '.js';
              }
            } catch (e) {}
          }
          if (vfsFiles.has(base + '/index.js')) return base + '/index.js';
          if (vfsFiles.has(base + '/index.json')) return base + '/index.json';
        }
        const err = new Error('Cannot find module ' + JSON.stringify(spec));
        err.code = 'MODULE_NOT_FOUND';
        throw err;
      }

      function makeRequire(fromDir) {
        const reqFn = function (id) {
          const rawId = String(id || '');
          const cleanId = rawId.startsWith('node:') ? rawId.substring(5) : rawId;
          if (Object.prototype.hasOwnProperty.call(builtinModules, cleanId)) {
            return builtinModules[cleanId];
          }
          if (!rawId.startsWith('./') && !rawId.startsWith('../') && !rawId.startsWith('/')) {
            // Also check /workspace/node_modules/<pkg> if user placed files there
            const nmCandidate = '/workspace/node_modules/' + rawId;
            if (!vfsFiles.has(nmCandidate) && !vfsFiles.has(nmCandidate + '.js') && !vfsDirs.has(nmCandidate)) {
              const err = new Error('Cannot find module ' + JSON.stringify(rawId));
              err.code = 'MODULE_NOT_FOUND';
              throw err;
            }
            return loadUserModule(resolveUserModuleFile(nmCandidate, '/workspace'));
          }
          const resolved = resolveUserModuleFile(rawId, fromDir);
          return loadUserModule(resolved);
        };
        reqFn.resolve = (id) => {
          const cleanId = String(id || '').replace(/^node:/, '');
          if (Object.prototype.hasOwnProperty.call(builtinModules, cleanId)) return cleanId;
          return resolveUserModuleFile(id, fromDir);
        };
        reqFn.cache = moduleCache;
        return reqFn;
      }

      function stripShebang(src) {
        return src.startsWith('#!') ? src.replace(/^#![^\\n]*\\n?/, '\\n') : src;
      }

      function loadUserModule(fullPath) {
        if (moduleCache.has(fullPath)) {
          return moduleCache.get(fullPath).exports;
        }
        const srcText = new TextDecoder('utf-8').decode(vfsFiles.get(fullPath));
        if (fullPath.endsWith('.json')) {
          const parsed = JSON.parse(srcText);
          moduleCache.set(fullPath, { exports: parsed, id: fullPath, filename: fullPath, loaded: true });
          return parsed;
        }
        const mod = { exports: {}, id: fullPath, filename: fullPath, loaded: false };
        moduleCache.set(fullPath, mod);
        const dir = pathMod.dirname(fullPath);
        const localReq = makeRequire(dir);
        const fn = new Function(
          'exports', 'require', 'module', '__filename', '__dirname', 'process', 'Buffer', 'console', 'global',
          stripShebang(srcText)
        );
        fn.call(mod.exports, mod.exports, localReq, mod, fullPath, dir, processObj, SandboxBuffer, sandboxConsole, sharedGlobalShim);
        mod.loaded = true;
        return mod.exports;
      }

      let sourceCode = String(payload.code || '');
      let entryFilename = '[eval]';
      let entryDir = currentCwd;

      if (payload.mode === 'file') {
        const resolvedEntry = resolveUserModuleFile(payload.entryFile, currentCwd);
        entryFilename = resolvedEntry;
        entryDir = pathMod.dirname(resolvedEntry);
        sourceCode = stripShebang(new TextDecoder('utf-8').decode(vfsFiles.get(resolvedEntry)));
      } else {
        sourceCode = stripShebang(sourceCode);
      }

      if (payload.mode === 'check') {
        new Function('exports', 'require', 'module', '__filename', '__dirname', sourceCode);
      } else {
        const entryMod = { exports: {}, id: entryFilename, filename: entryFilename, loaded: false };
        const entryReq = makeRequire(entryDir);

        try {
          if (payload.mode === 'print') {
            let fn;
            try {
              fn = new Function(
                'exports', 'require', 'module', '__filename', '__dirname', 'process', 'Buffer', 'console', 'global',
                'return (async () => (' + sourceCode + '\\n))();'
              );
            } catch (_syntaxErr) {
              fn = new Function(
                'exports', 'require', 'module', '__filename', '__dirname', 'process', 'Buffer', 'console', 'global',
                'return (async () => {\\n' + sourceCode + '\\n})();'
              );
            }
            const val = await fn(
              entryMod.exports, entryReq, entryMod, entryFilename, entryDir,
              processObj, SandboxBuffer, sandboxConsole, sharedGlobalShim
            );
            stdoutBuf += formatInspect(val, 0) + '\\n';
          } else {
            const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor;
            const fn = new AsyncFunction(
              'exports', 'require', 'module', '__filename', '__dirname', 'process', 'Buffer', 'console', 'global',
              sourceCode
            );
            await fn(
              entryMod.exports, entryReq, entryMod, entryFilename, entryDir,
              processObj, SandboxBuffer, sandboxConsole, sharedGlobalShim
            );
          }
        } catch (runErr) {
          if (runErr instanceof ProcessExitSignal) {
            result.exitCode = runErr.exitCode;
            result.ok = runErr.exitCode === 0;
          } else {
            throw runErr;
          }
        }
      }

      if (stdoutBuf !== '') result.stdout = [stdoutBuf];
      if (stderrBuf !== '') result.stderr = [stderrBuf];

      // Capture /workspace, /tmp, and /output files back to host
      const wsCaptured = [];
      const tmpCaptured = [];
      const artifacts = [];
      for (const [fullPath, bytes] of vfsFiles.entries()) {
        if (fullPath.startsWith('/workspace/')) {
          const rel = fullPath.substring(11);
          if (rel && wsCaptured.length < 64) {
            wsCaptured.push({ path: rel, content: bytesToB64(bytes), size: bytes.byteLength, encoding: 'base64' });
          }
        } else if (fullPath.startsWith('/tmp/')) {
          const rel = fullPath.substring(5);
          if (rel && tmpCaptured.length < 64) {
            tmpCaptured.push({ path: rel, content: bytesToB64(bytes), size: bytes.byteLength, encoding: 'base64' });
          }
        } else if (fullPath.startsWith('/output/') && bytes.byteLength > 0) {
          const rel = fullPath.substring(8);
          const meta = detectArtifactMime(bytes, rel);
          artifacts.push({
            kind: meta.kind,
            name: rel.replace(/\\//g, '_'),
            mimeType: meta.mimeType,
            size: bytes.byteLength,
            data: bytesToB64(bytes)
          });
        }
      }
      result.workspaceFiles = wsCaptured;
      result.workspaceCaptured = true;
      result.tmpFiles = tmpCaptured;
      result.tmpCaptured = true;
      result.artifacts = artifacts;
    } catch (e) {
      result.ok = false;
      result.exitCode = 1;
      const errText = e && e.stack ? String(e.stack) : (e && e.message ? e.message : String(e));
      result.error = errText;
      result.stderr = [errText + '\\n'];
    }

    hostPost({ type: 'result', controlToken: nodeToken, requestId: req.requestId, result: result });
  }

  self.addEventListener('message', (event) => {
    const msg = event.data || {};
    if (msg.type === 'initialize' && nodeToken === '') {
      nodeToken = String(msg.controlToken || '');
      return;
    }
    if (msg.controlToken !== nodeToken || nodeToken === '') return;
    if (msg.type === 'runNode') executeNodeRequest(msg);
  });
</script>
<script>
  const PYODIDE_CURRENT_INDEX_URL = '${PYODIDE_INDEX_URL}';
  const PYODIDE_COMPAT_INDEX_URL = '${PYODIDE_COMPAT_INDEX_URL}';
  const PYODIDE_COMPAT_SCRIPT_URL = PYODIDE_COMPAT_INDEX_URL + 'pyodide.js';
  let pythonWorker = null;
  let nodeWorker = null;
  let nodeControlToken = '';
  let workerGeneration = 0;
  let currentControlToken = '';
  let preferredWorkerMode = 'module';
  let compatibilityRuntimeSourcePromise = null;

  function waitForBridge() {
    return new Promise((resolve) => {
      if (window.PyodideBridge && window.PyodideBridge.onReady) {
        resolve();
        return;
      }
      const timer = setInterval(() => {
        if (window.PyodideBridge && window.PyodideBridge.onReady) {
          clearInterval(timer);
          resolve();
        }
      }, 50);
    });
  }

  function safeBridgeError(message) {
    try {
      if (window.PyodideBridge && window.PyodideBridge.onError) {
        window.PyodideBridge.onError(${generation}, String(message));
      }
    } catch (e) {}
  }

  function createControlToken() {
    if (window.crypto && typeof window.crypto.randomUUID === 'function') {
      return window.crypto.randomUUID();
    }
    return String(Date.now()) + '-' + String(Math.random()).substring(2);
  }

  function loadCompatibilityRuntimeSource() {
    if (compatibilityRuntimeSourcePromise === null) {
      compatibilityRuntimeSourcePromise = fetch(PYODIDE_COMPAT_SCRIPT_URL, {
        method: 'GET', cache: 'no-store'
      }).then(async (response) => {
        if (!response.ok) {
          let detail = '';
          try {
            detail = (await response.text()).trim().substring(0, 240);
          } catch (_e) {}
          throw new Error('下载兼容版 pyodide.js 失败，HTTP ' + String(response.status) +
            (detail !== '' ? '（' + detail + '）' : ''));
        }
        return response.text();
      }).catch((error) => {
        compatibilityRuntimeSourcePromise = null;
        throw error;
      });
    }
    return compatibilityRuntimeSourcePromise;
  }

  function configureWorker(worker, generation, mode) {
    worker.onmessage = (event) => {
      if (generation !== workerGeneration || worker !== pythonWorker) return;
      const message = event.data || {};
      if (message.controlToken !== currentControlToken) return;
      if (message.type === 'ready') {
        window.PyodideBridge.onReady(${generation});
      } else if (message.type === 'executionStarted') {
        window.PyodideBridge.onExecutionStart(String(message.requestId || ''));
      } else if (message.type === 'packageMessage') {
        const packageMessage = String(message.message || '');
        console.log('[pyhost] ' + packageMessage);
        window.PyodideBridge.onPackageProgress(
          String(message.requestId || ''), packageMessage);
      } else if (message.type === 'result') {
        window.PyodideBridge.onResult(String(message.requestId || ''), JSON.stringify(message.result));
      } else if (message.type === 'fatalError') {
        if (mode === 'module') {
          preferredWorkerMode = 'classic';
          startCompatibilityWorker(generation).catch((error) => {
            safeBridgeError('Pyodide 模块版和 ArkWeb 兼容版均加载失败: ' + String(error));
          });
        } else {
          safeBridgeError(String(message.message || 'Python Worker 初始化失败'));
        }
      }
    };
    worker.onerror = (event) => {
      if (generation !== workerGeneration || worker !== pythonWorker) return;
      const detail = event && event.message ? event.message :
        (mode === 'module' ? '模块脚本加载失败（ArkWeb 未提供详细信息）' :
          '兼容运行时脚本加载失败（ArkWeb 未提供详细信息）');
      if (mode === 'module') {
        if (event && typeof event.preventDefault === 'function') event.preventDefault();
        preferredWorkerMode = 'classic';
        startCompatibilityWorker(generation).catch((error) => {
          safeBridgeError('Pyodide 模块版和 ArkWeb 兼容版均加载失败: ' + detail + '; ' + String(error));
        });
      } else {
        safeBridgeError('Python Worker 错误: ' + detail);
      }
    };
  }

  async function startCompatibilityWorker(previousGeneration) {
    if (previousGeneration !== workerGeneration) return;
    if (pythonWorker !== null) {
      pythonWorker.terminate();
      pythonWorker = null;
    }
    workerGeneration += 1;
    const generation = workerGeneration;
    currentControlToken = createControlToken();
    let workerSource = document.getElementById('python-worker-source').textContent;
    const importEnd = workerSource.indexOf(';');
    if (importEnd < 0) throw new Error('无法生成 ArkWeb 兼容 Worker');
    workerSource = workerSource.substring(importEnd + 1)
      .split(PYODIDE_CURRENT_INDEX_URL).join(PYODIDE_COMPAT_INDEX_URL)
      .split('runtimeLoader').join('__xcubeRuntimeLoaderCompat');
    const runtimeSource = await loadCompatibilityRuntimeSource();
    if (generation !== workerGeneration) return;
    const classicSource = runtimeSource +
      '\\n;(function () {\\nconst __xcubeRuntimeLoaderCompat = self.loadPyodide;\\n' +
      workerSource + '\\n})();\\n';
    const workerUrl = URL.createObjectURL(new Blob([classicSource], { type: 'text/javascript' }));
    const worker = new Worker(workerUrl);
    URL.revokeObjectURL(workerUrl);
    pythonWorker = worker;
    configureWorker(worker, generation, 'classic');
    worker.postMessage({ type: 'initialize', controlToken: currentControlToken });
  }

  function startPythonWorker() {
    if (pythonWorker !== null) {
      pythonWorker.terminate();
      pythonWorker = null;
    }
    workerGeneration += 1;
    const generation = workerGeneration;
    currentControlToken = createControlToken();

    if (preferredWorkerMode === 'classic') {
      startCompatibilityWorker(generation).catch((error) => {
        safeBridgeError('ArkWeb 兼容版 Pyodide 加载失败: ' + String(error));
      });
      return;
    }

    const workerSource = document.getElementById('python-worker-source').textContent;
    const workerUrl = URL.createObjectURL(new Blob([workerSource], { type: 'text/javascript' }));
    // Pyodide 314.x uses an ES module runtime and explicitly rejects classic workers.
    const worker = new Worker(workerUrl, { type: 'module' });
    URL.revokeObjectURL(workerUrl);
    pythonWorker = worker;
    configureWorker(worker, generation, 'module');
    worker.postMessage({ type: 'initialize', controlToken: currentControlToken });
  }

  function ensureNodeWorker() {
    if (nodeWorker !== null) return nodeWorker;
    nodeControlToken = createControlToken();
    const src = document.getElementById('node-worker-source').textContent;
    const url = URL.createObjectURL(new Blob([src], { type: 'text/javascript' }));
    const worker = new Worker(url);
    URL.revokeObjectURL(url);
    const activeToken = nodeControlToken;
    worker.onmessage = (event) => {
      if (worker !== nodeWorker) return;
      const message = event.data || {};
      if (message.controlToken !== activeToken) return;
      if (message.type === 'executionStarted') {
        window.PyodideBridge.onExecutionStart(String(message.requestId || ''));
      } else if (message.type === 'result') {
        window.PyodideBridge.onResult(String(message.requestId || ''), JSON.stringify(message.result));
      }
    };
    worker.onerror = (event) => {
      if (worker !== nodeWorker) return;
      const msg = event && event.message ? event.message : 'Node Worker 执行异常';
      safeBridgeError(msg);
    };
    nodeWorker = worker;
    worker.postMessage({ type: 'initialize', controlToken: activeToken });
    return worker;
  }

  window.__runNodeB64 = function (requestId, payloadB64) {
    try {
      const worker = ensureNodeWorker();
      worker.postMessage({
        type: 'runNode',
        controlToken: nodeControlToken,
        requestId: requestId,
        payloadB64: payloadB64
      });
    } catch (err) {
      window.PyodideBridge.onResult(String(requestId || ''), JSON.stringify({
        ok: false,
        exitCode: 1,
        stdout: [],
        stderr: [String(err) + '\\n'],
        error: String(err),
        artifacts: [],
        workspaceFiles: [],
        workspaceCaptured: false
      }));
    }
  };

  window.__runPythonB64 = function (requestId, codeB64, varsB64, packagesB64, workspaceB64) {
    if (pythonWorker === null) {
      safeBridgeError('Python Worker 尚未就绪');
      return;
    }
    pythonWorker.postMessage({
      type: 'run',
      controlToken: currentControlToken,
      requestId: requestId,
      codeB64: codeB64,
      varsB64: varsB64,
      packagesB64: packagesB64,
      workspaceB64: workspaceB64
    });
  };

  window.addEventListener('error', (event) => {
    safeBridgeError('页面错误: ' + (event && event.message ? event.message : 'unknown'));
  });

  waitForBridge().then(() => {
    try {
      if (window.PyodideBridge && window.PyodideBridge.onNodeReady) {
        window.PyodideBridge.onNodeReady(${generation});
      }
      startPythonWorker();
    } catch (error) {
      safeBridgeError(String(error));
    }
  });
</script>
</body>
</html>`
}

export const PYODIDE_HOST_HTML: string = buildPyodideHostHtml(false, 0)
